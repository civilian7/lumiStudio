/// <summary>
///   Runner of Excel link sync. In excel_to_existing mode, loads by policy
///   (append/replace/upsert) + automatic _imported_at/_source_file/_source_tag columns in accumulation mode.
///   Rows that fail validation are isolated in the _quarantine_<table> table.
///   Generates UPSERT SQL per dialect (SQLite/MySQL/PostgreSQL/MSSQL/Oracle).
/// </summary>
unit Data.Excel.LinkRunner;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  System.Generics.Collections,
  Data.Sql.Provider,
  Data.Excel.LinkRegistry;
{$ENDREGION}

type
  /// <summary>Result of running one sheet of an Excel link. Holds the number of rows read, inserted, updated and
/// rejected, and the error message.</summary>
  TExcelLinkResult = record
    Success: Boolean;
    RowsRead: Integer;
    RowsInserted: Integer;
    RowsUpdated: Integer;
    RowsRejected: Integer;
    ErrorMessage: string;
    Quarantined: TArray<string>;  { reasons for rejected rows, up to the first 1000 rows. If not a single row was inserted, ErrorMessage also
  holds the first reason }
  end;

  /// <summary>Excel link runner. Applies sheet data cumulatively to a DB table and leaves rejected rows in the
/// quarantine table.</summary>
  TExcelLinkRunner = class
  private
    type
      { actual name in the database, quoted }
      TTarget = record
        Table: string;
        { column list of the INSERT — including the columns of accumulation mode }
        Columns: string;
        { quarantine table and its column list. Empty string if the table was not created because there was none }
        Quarantine: string;
      end;
    const
      CMaxReasons = 1000;
      CCumulativeColumns: array[0..2] of string = ('_imported_at', '_source_file', '_source_tag');
    { finds the actual names of the table and columns, and provides the accumulation columns and quarantine table.
  Raises an exception if a name is ambiguous. }
    class function PrepareTarget(AProvider: IDatabaseProvider; const ASheet: TExcelLinkSheet; ACumulative: Boolean): TTarget; static;
    { ATable: quoted }
    class procedure EnsureCumulativeColumns(AProvider: IDatabaseProvider; const ATable: string; const AKnown: TArray<string>); static;
    class function CanRead(AProvider: IDatabaseProvider; const ATable: string): Boolean; static;
    class function EnsureQuarantineTable(AProvider: IDatabaseProvider; const AParts: TArray<string>): string; static;
    class procedure Reject(var AResult: TExcelLinkResult; const AReason: string); static;
    { the text when rows were only rejected and none inserted }
    class function RejectedText(const AResult: TExcelLinkResult): string; static;
    class function  QuoteIdent(AProvider: IDatabaseProvider; const AName: string): string; static;
    class function  QuoteText(AProvider: IDatabaseProvider; const AValue: string): string; static;
  public
    /// <summary>
    ///   Extracts the header + data rows of one sheet from an Excel file.
    /// </summary>
    class function ReadSheetData(const AFilePath, ASheetName: string; AHeaderRow: Integer; out AHeaders: TArray<string>): TArray<TArray<string>>; static;

    /// <summary>
    ///   CSV file -> header + rows. RFC 4180 compatible (quotes/tabs/line breaks).
    ///   The file encoding is detected by BOM (UTF-8 BOM, UTF-16 LE/BE); without one, UTF-8 is assumed.
    /// </summary>
    class function ReadCsvData(const AFilePath: string; AHeaderRow: Integer; out AHeaders: TArray<string>): TArray<TArray<string>>; static;

    /// <summary>
    ///   Branches automatically on the path extension (xlsx/xlsm -> ReadSheetData, csv/tsv -> ReadCsvData).
    /// </summary>
    class function ReadFileData(const AFilePath, ASheetName: string; AHeaderRow: Integer; out AHeaders: TArray<string>): TArray<TArray<string>>; static;
    /// <summary>
    ///   Syncs one sheet of one link. For excel_to_existing mode only.
    /// </summary>
    class function RunSheet(AProvider: IDatabaseProvider; const ALink: TExcelLink; const ASheet: TExcelLinkSheet; const AData: TArray<TArray<string>>): TExcelLinkResult; static;

    /// <summary>
    ///   Loads an Excel file by streaming row by row. Memory = one row + 1000-row transaction batch.
    ///   No memory burden even with over a million rows of data. AProgress(curr) progress callback.
    /// </summary>
    class function RunSheetStreaming(AProvider: IDatabaseProvider; const ALink: TExcelLink; const ASheet: TExcelLinkSheet; const AProgress: TProc<Integer>): TExcelLinkResult; static;

    /// <summary>
    ///   Syncs all sheets of one link.
    /// </summary>
    class function Run(AProvider: IDatabaseProvider; const ALink: TExcelLink; const ASheetData: TDictionary<string, TArray<TArray<string>>>): TExcelLinkResult; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.Math,
  System.Log,
  Data.Sql.ActualNames,
  Data.Sql.Connection.Common,
  Data.Excel.Xlsx.Api,
  Data.Excel.Analyzer,
  Data.Excel.Validator,
  Data.Excel.Transform;
{$ENDREGION}

{$REGION 'TSheetTransaction'}
type
  TStatementKind = (skDelete, skQuarantine, skRow);

  { The transaction the rows of a sheet go into. On SQL Server some errors (a text for a number is one) roll the whole
    transaction back: the rows before the bad one are gone, and those after it would be saved one by one. When that
    happens, each further statement is tried in a transaction of its own that is undone again, those that do not end it
    are kept, and Replay runs them all at last in one new transaction. }
  TSheetTransaction = class
  strict private
    FProvider: IDatabaseProvider;
    FIsOpen, FKeeps, FTries: Boolean;
    FStatements: TList<string>;
    FKinds: TList<TStatementKind>;
    function IsLost: Boolean;
    procedure Keep(const ASql: string; AKind: TStatementKind);
    procedure Attempt(const ASql: string);
  public
    constructor Create(const AProvider: IDatabaseProvider; AInTransaction: Boolean);
    destructor Destroy; override;
    { an error is that of this statement alone, except for a transaction that cannot go on }
    procedure Execute(const ASql: string; AKind: TStatementKind);
    { before Commit: the reasons of the rows that were counted as inserted and are not }
    function Replay: TArray<string>;
    procedure Commit;
    procedure Restart;
    procedure Rollback;
  end;

constructor TSheetTransaction.Create(const AProvider: IDatabaseProvider; AInTransaction: Boolean);
begin
  inherited Create;
  FProvider := AProvider;
  FIsOpen := AInTransaction;
  FKeeps := AInTransaction and (TActualNames.DbmsOf(AProvider.Connection, AProvider.Dialect) = 'mssql');
  FStatements := TList<string>.Create;
  FKinds := TList<TStatementKind>.Create;
end;

destructor TSheetTransaction.Destroy;
begin
  FKinds.Free;
  FStatements.Free;
  inherited;
end;

{ the connection refuses every statement once the server has ended the transaction }
function TSheetTransaction.IsLost: Boolean;
begin
  var Answer := autofree FProvider.Connection.QueryResult('SELECT 1');
  Result := (Answer = nil) or not Answer.Success;
end;

procedure TSheetTransaction.Keep(const ASql: string; AKind: TStatementKind);
begin
  FStatements.Add(ASql);
  FKinds.Add(AKind);
end;

procedure TSheetTransaction.Attempt(const ASql: string);
begin
  FProvider.Connection.BeginTransaction;
  try
    { something in it: the connection opens a transaction that is ended while empty again, and tells nobody }
    FProvider.Connection.Execute('DECLARE @lumi_held INT');
    try
      FProvider.Connection.Execute(ASql);
    except
      { any other error may come from what the table holds now: Replay finds out }
      if IsLost then
        raise;
    end;
  finally
    FProvider.Connection.Rollback;
  end;
end;

procedure TSheetTransaction.Execute(const ASql: string; AKind: TStatementKind);
begin
  if not FTries then
    try
      TConnectionCommon.ExecuteApart(FProvider.Connection, FProvider.Dialect, ASql, FIsOpen);
      if FKeeps then
        Keep(ASql, AKind);
      Exit;
    except
      if not FKeeps or not IsLost then
        raise;
      FProvider.Connection.Rollback;
      FIsOpen := False;
      FTries := True;
    end;

  { once more for the statement that ended it: a deadlock does not come back }
  Attempt(ASql);
  Keep(ASql, AKind);
end;

function TSheetTransaction.Replay: TArray<string>;
begin
  Result := nil;
  if not FTries then
    Exit;
  FProvider.Connection.BeginTransaction;
  FIsOpen := True;
  FTries := False;
  var Kept: TArray<Integer> := nil;
  for var I := 0 to FStatements.Count - 1 do
    try
      FProvider.Connection.Execute(FStatements[I]);
      Kept := Kept + [I];
    except
      on E: Exception do
      begin
        if (FKinds[I] = skDelete) or IsLost then
          raise;
        if FKinds[I] = skRow then
          Result := Result + [E.Message];
      end;
    end;

  { those left out are not to run, nor to be told of, a second time }
  for var I := 0 to High(Kept) do
  begin
    FStatements[I] := FStatements[Kept[I]];
    FKinds[I] := FKinds[Kept[I]];
  end;
  while FStatements.Count > Length(Kept) do
  begin
    FStatements.Delete(FStatements.Count - 1);
    FKinds.Delete(FKinds.Count - 1);
  end;
end;

procedure TSheetTransaction.Commit;
begin
  if not FIsOpen then
    Exit;
  FProvider.Connection.Commit;
  FIsOpen := False;
end;

{ the next transaction, after Commit }
procedure TSheetTransaction.Restart;
begin
  FStatements.Clear;
  FKinds.Clear;
  FProvider.Connection.BeginTransaction;
  FIsOpen := True;
end;

procedure TSheetTransaction.Rollback;
begin
  if not FIsOpen then
    Exit;
  FIsOpen := False;
  FProvider.Connection.Rollback;
end;
{$ENDREGION}

{$REGION 'TExcelLinkRunner'}

class function TExcelLinkRunner.ReadSheetData(const AFilePath, ASheetName: string; AHeaderRow: Integer; out AHeaders: TArray<string>): TArray<TArray<string>>;
var
  LBook: HXlsxBook;
  LSheet: HXlsxSheet;
  LSheetCount: Integer;
  LSheetIdx: Integer;
  LRowCount: Integer;
  LColCount: Integer;
  LNameBuf: array[0..255] of WideChar;
  LHdr: string;
  LRowList: TList<TArray<string>>;
  LRow: TArray<string>;
begin
  Result := nil;
  AHeaders := nil;

  if not FileExists(AFilePath) then
    Exit;

  LBook := XLSX_Open(PWideChar(AFilePath));
  if LBook = nil then
    Exit;

  try
    LSheetCount := XLSX_GetSheetCount(LBook);
    LSheetIdx := -1;
    for var I := 0 to LSheetCount - 1 do
    begin
      if XLSX_GetSheetName(LBook, I, LNameBuf, Length(LNameBuf)) = XLSX_OK then
        if (ASheetName = '') or SameText(LNameBuf, ASheetName) then
        begin
          LSheetIdx := I;
          Break;
        end;
    end;

    if LSheetIdx < 0 then
      Exit;

    LSheet := XLSX_OpenSheet(LBook, LSheetIdx);
    if LSheet = nil then
      Exit;

    if XLSX_GetSheetDimension(LSheet, LRowCount, LColCount) <> XLSX_OK then
      Exit;

    if (LRowCount <= 0) or (LColCount <= 0) then
      Exit;

    if AHeaderRow <= 0 then
      AHeaderRow := 1;

    SetLength(AHeaders, LColCount);
    for var C := 0 to LColCount - 1 do
    begin
      LHdr := TExcelAnalyzer.ReadCellAsString(LSheet, AHeaderRow, C + 1);
      if LHdr = '' then
        LHdr := 'col' + IntToStr(C + 1);

      AHeaders[C] := LHdr;
    end;

    LRowList := TList<TArray<string>>.Create;
    try
      for var R := AHeaderRow + 1 to LRowCount do
      begin
        SetLength(LRow, LColCount);
        var LHasContent := False;
        for var C := 0 to LColCount - 1 do
        begin
          LRow[C] := TExcelAnalyzer.ReadCellAsString(LSheet, R, C + 1);
          if LRow[C] <> '' then
            LHasContent := True;
        end;

        if LHasContent then
          LRowList.Add(LRow);
      end;
      Result := LRowList.ToArray;
    finally
      LRowList.Free;
    end;
  finally
    XLSX_Close(LBook);
  end;
end;

class function TExcelLinkRunner.ReadCsvData(const AFilePath: string; AHeaderRow: Integer; out AHeaders: TArray<string>): TArray<TArray<string>>;
var
  LText: string;
  LLines: TArray<string>;
  LIsTab: Boolean;
  LDelim: Char;
  LRowList: TList<TArray<string>>;

  function ParseCsvLine(const ALine: string): TArray<string>;
  var
    LBuf: TStringBuilder;
    LSL: TStringList;
    LInQuote: Boolean;
    K: Integer;
  begin
    LSL := TStringList.Create;
    LBuf := TStringBuilder.Create;
    try
      LInQuote := False;
      K := 1;
      while K <= Length(ALine) do
      begin
        if LInQuote then
        begin
          if (ALine[K] = '"') and (K < Length(ALine)) and (ALine[K+1] = '"') then
          begin
            LBuf.Append('"');
            Inc(K, 2);
          end
          else
          if ALine[K] = '"' then
          begin
            LInQuote := False;
            Inc(K);
          end
          else
          begin
            LBuf.Append(ALine[K]);
            Inc(K);
          end;
        end
        else
        begin
          if ALine[K] = '"' then
          begin
            LInQuote := True;
            Inc(K);
          end
          else
          if ALine[K] = LDelim then
          begin
            LSL.Add(LBuf.ToString);
            LBuf.Clear;
            Inc(K);
          end
          else
          begin
            LBuf.Append(ALine[K]);
            Inc(K);
          end;
        end;
      end;

      LSL.Add(LBuf.ToString);
      Result := LSL.ToStringArray;
    finally
      LSL.Free;
      LBuf.Free;
    end;
  end;

begin
  Result := nil;
  AHeaders := nil;
  if not FileExists(AFilePath) then
    Exit;

  { TFile.ReadAllText 가 BOM 자동 처리 }
  LText := TFile.ReadAllText(AFilePath, TEncoding.UTF8);
  if LText = '' then
    Exit;

  LIsTab := SameText(ExtractFileExt(AFilePath), '.tsv');
  if LIsTab then
    LDelim := #9
  else
    LDelim := ',';

  LLines := LText.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
  while (Length(LLines) > 0) and (LLines[High(LLines)] = '') do
    SetLength(LLines, Length(LLines) - 1);

  if AHeaderRow <= 0 then
    AHeaderRow := 1;

  if AHeaderRow > Length(LLines) then
    Exit;

  AHeaders := ParseCsvLine(LLines[AHeaderRow - 1]);

  LRowList := TList<TArray<string>>.Create;
  try
    for var I := AHeaderRow to High(LLines) do
    begin
      var LRow := ParseCsvLine(LLines[I]);
      var LHas := False;
      for var J := 0 to High(LRow) do
      begin
        if LRow[J] <> '' then
        begin
          LHas := True;
          Break;
        end;
      end;

      if LHas then
        LRowList.Add(LRow);
    end;
    Result := LRowList.ToArray;
  finally
    LRowList.Free;
  end;
end;

class function TExcelLinkRunner.ReadFileData(const AFilePath, ASheetName: string; AHeaderRow: Integer; out AHeaders: TArray<string>): TArray<TArray<string>>;
var
  LExt: string;
begin
  LExt := LowerCase(ExtractFileExt(AFilePath));
  if (LExt = '.csv') or (LExt = '.tsv') then
    Result := ReadCsvData(AFilePath, AHeaderRow, AHeaders)
  else
    Result := ReadSheetData(AFilePath, ASheetName, AHeaderRow, AHeaders);
end;

class function TExcelLinkRunner.QuoteIdent(AProvider: IDatabaseProvider; const AName: string): string;
begin
  if AProvider <> nil then
    Result := AProvider.Dialect.QuoteIdentifier(AName)
  else
    Result := '"' + AName + '"';
end;

{ a text literal as the database reads one: QuotedStr only doubles the quote, and MySQL takes a backslash as an escape -
  a cell of the sheet ending in one closed the literal early }
class function TExcelLinkRunner.QuoteText(AProvider: IDatabaseProvider; const AValue: string): string;
begin
  if AProvider <> nil then
    Result := AProvider.Dialect.QuoteLiteral(AValue)
  else
    Result := QuotedStr(AValue);
end;

class function TExcelLinkRunner.PrepareTarget(AProvider: IDatabaseProvider; const ASheet: TExcelLinkSheet;
  ACumulative: Boolean): TTarget;
begin
  var LParts := TActualNames.Locate(AProvider, ASheet.TableName);
  Result.Table := TActualNames.Reference(AProvider.Dialect, LParts);
  { 표가 없으면 아무것도 만들지 않는다 — 까닭은 뒤의 DELETE 나 INSERT 가 서버의 말로 알린다 }
  Result.Quarantine := '';
  var LKnown := TActualNames.KnownColumns(AProvider, LParts);
  if (LKnown <> nil) or CanRead(AProvider, Result.Table) then
  begin
    if ACumulative then
      EnsureCumulativeColumns(AProvider, Result.Table, LKnown);
    Result.Quarantine := EnsureQuarantineTable(AProvider, LParts);
  end;

  var LNames: TArray<string> := nil;
  for var LColumn in ASheet.Columns do
    LNames := LNames + [LColumn.DbColumn];
  if ACumulative then
    for var LName in CCumulativeColumns do
      LNames := LNames + [LName];
  { 방금 더한 열은 사전에 없던 이름으로 다뤄지고, 그 이름이 곧 만들 때의 이름이다 }
  LNames := TActualNames.ColumnsAmong(AProvider, LKnown, LNames);
  for var I := 0 to High(LNames) do
    LNames[I] := QuoteIdent(AProvider, LNames[I]);
  Result.Columns := string.Join(', ', LNames);
end;

class procedure TExcelLinkRunner.EnsureCumulativeColumns(AProvider: IDatabaseProvider; const ATable: string; const AKnown: TArray<string>);
begin
  var LDialect := LowerCase(AProvider.Dialect.DialectName);
  var LAdd := if LDialect = 'oracle' then 'ADD %s VARCHAR2(4000)' else if LDialect = 'mssql' then 'ADD %s NVARCHAR(MAX)'
    else if LDialect = 'firebird' then 'ADD %s BLOB SUB_TYPE TEXT' else 'ADD COLUMN %s TEXT';
  for var LName in CCumulativeColumns do
    if TActualNames.Pick(LName, AKnown) = '' then
      { fail-safe: 컬럼 추가 — race 로 이미 존재할 수 있음, swallow 정당 }
      try
        AProvider.Connection.Execute('ALTER TABLE ' + ATable + ' ' +
          Format(LAdd, [QuoteIdent(AProvider, if (LDialect = 'oracle') or (LDialect = 'firebird') then UpperCase(LName) else LName)]));
      except
        on E: Exception do
          ODS(llError, '[ExcelLinkRunner] %s: %s', [LName, E.Message]);
      end;
end;

{ 사전에 열이 없는 이름(임시 표, 동의어)은 읽어 봐야 있는지 안다 }
class function TExcelLinkRunner.CanRead(AProvider: IDatabaseProvider; const ATable: string): Boolean;
begin
  var LAnswer := AProvider.Connection.QueryResult('SELECT 1 FROM ' + ATable + ' WHERE 1 = 0');
  try
    Result := (LAnswer <> nil) and LAnswer.Success;
  finally
    LAnswer.Free;
  end;
end;

{ 격리 테이블의 이름과 열 목록(INSERT INTO 뒤에 올 글)을 돌려준다. 표와 같은 스키마에 둔다. AParts: 표의 실제 이름 }
class function TExcelLinkRunner.EnsureQuarantineTable(AProvider: IDatabaseProvider; const AParts: TArray<string>): string;
const
  CColumns: array[0..3] of string = ('_at', '_source_file', '_reason', '_row_data');
begin
  var LName := '_quarantine_' + AParts[High(AParts)];
  var LIsThere := False;
  if Length(AParts) = 1 then
  begin
    var LFound := TActualNames.FindOwnTable(AProvider, LName);
    LIsThere := LFound <> '';
    if LIsThere then
      LName := LFound;
  end;
  var LTable := TActualNames.Reference(AProvider.Dialect, Copy(AParts, 0, High(AParts)) + [LName]);
  if Length(AParts) > 1 then
    LIsThere := CanRead(AProvider, LTable);
  Result := LTable + ' (';
  for var I := 0 to High(CColumns) do
    Result := Result + (if I > 0 then ', ' else '') + QuoteIdent(AProvider, CColumns[I]);
  Result := Result + ')';
  if LIsThere then
    Exit;

  { 번호는 서버가 매긴다 — SQLite 는 INTEGER PRIMARY KEY 가 그렇다 }
  var LDialect := LowerCase(AProvider.Dialect.DialectName);
  var LCreate := 'CREATE TABLE IF NOT EXISTS ';
  var LKey := 'INTEGER PRIMARY KEY';
  var LText := 'TEXT';
  if LDialect = 'oracle' then
  begin
    LCreate := 'CREATE TABLE ';
    LKey := 'NUMBER GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY';
    LText := 'VARCHAR2(4000)';
  end
  else
  if LDialect = 'firebird' then
  begin
    LCreate := 'CREATE TABLE ';
    LKey := 'BIGINT GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY';
    LText := 'BLOB SUB_TYPE TEXT';
  end
  else
  if LDialect = 'mssql' then
  begin
    LCreate := 'CREATE TABLE ';
    LKey := 'BIGINT IDENTITY PRIMARY KEY';
    LText := 'NVARCHAR(MAX)';
  end
  else
  if LDialect = 'postgresql' then
    LKey := 'BIGSERIAL PRIMARY KEY'
  else
  if (LDialect = 'mysql') or (LDialect = 'mariadb') then
    LKey := 'BIGINT AUTO_INCREMENT PRIMARY KEY';

  var LSQL := LCreate + LTable + ' (' + QuoteIdent(AProvider, '_q_id') + ' ' + LKey;
  for var LColumn in CColumns do
    LSQL := LSQL + ', ' + QuoteIdent(AProvider, LColumn) + ' ' + LText;
  try
    AProvider.Connection.Execute(LSQL + ')');
  except
    { 의도적 무시 — 동시에 두 곳이 만들면 한쪽이 실패하는 것이 정상이고, 격리 없이도 적재는 된다. }
    on E: Exception do
      ODS(llError, '[ExcelLinkRunner] %s: %s', [LName, E.Message]);
  end;
end;

class procedure TExcelLinkRunner.Reject(var AResult: TExcelLinkResult; const AReason: string);
begin
  Inc(AResult.RowsRejected);
  if Length(AResult.Quarantined) < CMaxReasons then
    AResult.Quarantined := AResult.Quarantined + [AReason];
end;

class function TExcelLinkRunner.RejectedText(const AResult: TExcelLinkResult): string;
begin
  Result := Format('%d행이 모두 거부되었습니다. 첫 행의 까닭: %s', [AResult.RowsRejected, AResult.Quarantined[0]]);
end;

class function TExcelLinkRunner.RunSheet(AProvider: IDatabaseProvider;
  const ALink: TExcelLink;
  const ASheet: TExcelLinkSheet;
  const AData: TArray<TArray<string>>): TExcelLinkResult;
var
  LCol: TExcelLinkColumn;
  LRow: TArray<string>;
  LValues: TStringBuilder;
  LSQL: string;
  LValid: TValidationResult;
  LRowJson: TStringBuilder;
  LImportedAt: string;
  LSourceFile: string;
  LSourceTag: string;
  LHasCumulative: Boolean;
  LRowValid: Boolean;
  LReasons: TStringBuilder;
  LFileName: string;
  LInTransaction: Boolean;
begin
  Result := Default(TExcelLinkResult);
  Result.RowsRead := Length(AData);
  LInTransaction := False;
  var LSaving: TSheetTransaction := nil;
  try
    if AProvider = nil then
    begin
      Result.ErrorMessage := 'Provider is nil';
      Exit;
    end;

    { 주의: 준비(ALTER·CREATE)는 트랜잭션 앞이다. 여기서는 실패가 정상일 수 있는데 PostgreSQL 은 그 실패로 트랜잭션이
      깨지고, MySQL·Oracle 은 CREATE 가 트랜잭션을 끝내 뒤의 DELETE 와 INSERT 가 되돌릴 수 없게 된다. }
    LHasCumulative := ALink.CumulativeMode;
    var LTarget: TTarget;
    try
      LTarget := PrepareTarget(AProvider, ASheet, LHasCumulative);
    except
      on E: Exception do
      begin
        Result.ErrorMessage := E.Message;
        Exit;
      end;
    end;

    { 시트 단위로 트랜잭션 wrap — Replace 정책의 DELETE 와 후속 INSERT 가 한
      원자 단위. 중간 예외 시 ROLLBACK 으로 부분 적용 (DELETE 만 됐는데 INSERT
      실패) 방지. row 별 try/except 는 의도된 swallow (한 행 실패가 전체
      import 차단하지 않음) — 트랜잭션 안에서도 같은 의미. }
    try
      AProvider.Connection.BeginTransaction;
      LInTransaction := True;
    except
      { BeginTransaction 실패 — autocommit 모드로 진행 (이전 동작 유지). }
    end;
    LSaving := TSheetTransaction.Create(AProvider, LInTransaction);

    LImportedAt := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
    LFileName := ExtractFileName(ALink.ExcelPath);
    LSourceFile := LFileName;
    LSourceTag := ALink.SourceTag;

    { replace 정책 — 우선 TRUNCATE/DELETE }
    if ALink.Policy = elpReplace then
    begin
      { without a transaction the emptied table could not be put back }
      if not LInTransaction then
      begin
        Result.ErrorMessage := 'Replace: no transaction could be started, the table is left as it was.';
        Exit;
      end;

      try
        LSaving.Execute('DELETE FROM ' + LTarget.Table, skDelete);
      except
        on E: Exception do
        begin
          Result.ErrorMessage := 'Replace 실패: ' + E.Message;
          Exit;
        end;
      end;
    end;

    { 행별 INSERT — 단순 형태로 시작 (배치는 후속) }
    for var I := 0 to High(AData) do
    begin
      LRow := AData[I];

      { 변환 규칙 적용 — 컬럼별 transform_rule 순회 }
      for var J := 0 to Min(High(LRow), High(ASheet.Columns)) do
      begin
        if ASheet.Columns[J].TransformRule <> '' then
          LRow[J] := TExcelTransform.Apply(LRow[J], ASheet.Columns[J].TransformRule);
      end;

      { 검증 }
      LRowValid := True;
      LReasons := TStringBuilder.Create;
      try
        for var J := 0 to Min(High(LRow), High(ASheet.Columns)) do
        begin
          LCol := ASheet.Columns[J];
          if LCol.ValidationRule = '' then
            Continue;

          LValid := TExcelValidator.ValidateChain(LRow[J], LCol.ValidationRule);
          if not LValid.Valid then
          begin
            if LReasons.Length > 0 then
            begin
              LReasons.Append('; ');
            end;

            LReasons.Append(LCol.DbColumn + ': ' + LValid.Reason);
            LRowValid := False;
          end;
        end;

        if not LRowValid then
        begin
          { 격리 — quarantine 테이블에 원본 + 사유 저장 }
          LRowJson := TStringBuilder.Create;
          try
            LRowJson.Append('{');
            for var J := 0 to High(LRow) do
            begin
              if J > 0 then LRowJson.Append(',');
              LRowJson.Append(QuotedStr('col' + IntToStr(J)) + ':' +
                QuotedStr(LRow[J]));
            end;

            LRowJson.Append('}');
            LSQL := Format(
              'INSERT INTO %s VALUES (%s, %s, %s, %s)',
              [LTarget.Quarantine,
               QuoteText(AProvider, LImportedAt), QuoteText(AProvider, LSourceFile),
               QuoteText(AProvider, LReasons.ToString), QuoteText(AProvider, LRowJson.ToString)]);
            try
              if LTarget.Quarantine <> '' then
                LSaving.Execute(LSQL, skQuarantine);
            except
              on E: Exception do
                ODS(llError, '[ExcelLinkRunner] quarantine INSERT failed: %s', [E.Message]);
            end;
          finally
            LRowJson.Free;
          end;
          Reject(Result, LReasons.ToString);
          Continue;
        end;
      finally
        LReasons.Free;
      end;

      { INSERT — 단순 dynamic SQL (Phase 6 에서 prepared statement 로 최적화) }
      LValues := TStringBuilder.Create;
      try
        LValues.Append('INSERT INTO ');
        LValues.Append(LTarget.Table + ' (' + LTarget.Columns + ') VALUES (');
        for var J := 0 to High(ASheet.Columns) do
        begin
          if J > 0 then
            LValues.Append(', ');

          if (J <= High(LRow)) and (LRow[J] <> '') then
            LValues.Append(QuoteText(AProvider, LRow[J]))
          else
            LValues.Append('NULL');
        end;

        if LHasCumulative then
        begin
          LValues.Append(', ');
          LValues.Append(QuoteText(AProvider, LImportedAt) + ', ');
          LValues.Append(QuoteText(AProvider, LSourceFile) + ', ');
          LValues.Append(QuoteText(AProvider, LSourceTag));
        end;

        LValues.Append(')');

        try
          LSaving.Execute(LValues.ToString, skRow);
          Inc(Result.RowsInserted);
        except
          on E: Exception do
            Reject(Result, 'INSERT 실패: ' + E.Message);
        end;
      finally
        LValues.Free;
      end;
    end;

    try
      for var LReason in LSaving.Replay do
      begin
        Dec(Result.RowsInserted);
        Reject(Result, 'INSERT 실패: ' + LReason);
      end;
    except
      on E: Exception do
      begin
        Result.RowsInserted := 0;
        Result.ErrorMessage := E.Message;
        Exit;
      end;
    end;

    Result.Success := Result.RowsInserted > 0;
    if (Result.RowsInserted = 0) and (Result.RowsRejected > 0) then
      Result.ErrorMessage := RejectedText(Result);

    { 주의: 교체인데 한 행도 못 넣었으면 되돌린다(아래 finally) — 그대로 커밋하면 비운 표만 남는다. }
    if LInTransaction and (ALink.Policy = elpReplace) and (Result.RowsInserted = 0) and (Result.RowsRejected > 0) then
    begin
      Result.ErrorMessage := 'Replace: no row could be inserted, the table is left as it was. ' + Result.ErrorMessage;
      Exit;
    end;

    { 주의: 커밋이 실패하면 한 행도 저장되지 않았다(행 하나가 트랜잭션 전체를 되돌리는 서버가 있다) — 넣은 행 수를 그대로
      돌려주면 저장된 것으로 읽힌다. }
    if LInTransaction then
    begin
      try
        LSaving.Commit;
      except
        on E: Exception do
        begin
          Result.Success := False;
          Result.RowsInserted := 0;
          Result.ErrorMessage := E.Message;
        end;
      end;
    end;
  finally
    { fail-safe: 예외로 도달 — Rollback 자체 실패해도 connection 상태 보호 }
    if LSaving <> nil then
    begin
      try
        LSaving.Rollback;
      except
        { 의도적 무시 — finally 안이라 여기서 예외가 새면 원본 예외가 가려진다. }
      end;
      LSaving.Free;
    end;
  end;
end;

class function TExcelLinkRunner.RunSheetStreaming(AProvider: IDatabaseProvider;
  const ALink: TExcelLink;
  const ASheet: TExcelLinkSheet;
  const AProgress: TProc<Integer>): TExcelLinkResult;
const
  CBatchSize = 1000;
var
  LBook: HXlsxBook;
  LSheet: HXlsxSheet;
  LSheetCount: Integer;
  LSheetIdx: Integer;
  LRowCount: Integer;
  LColCount: Integer;
  LNameBuf: array[0..255] of WideChar;
  LRow: TArray<string>;
  LImportedAt: string;
  LSourceFile: string;
  LSourceTag: string;
  LHasCumulative: Boolean;
  LHr: Integer;
  LValid: TValidationResult;
  LRowValid: Boolean;
  LReasons: TStringBuilder;
  LValues: TStringBuilder;
  LBatchCount: Integer;
  LCommitted: Integer;
  LCol: TExcelLinkColumn;
begin
  Result := Default(TExcelLinkResult);

  if AProvider = nil then
  begin
    Result.ErrorMessage := 'Provider is nil';
    Exit;
  end;

  LHasCumulative := ALink.CumulativeMode;
  LImportedAt := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
  LSourceFile := ExtractFileName(ALink.ExcelPath);
  LSourceTag := ALink.SourceTag;

  var LTarget: TTarget;
  try
    LTarget := PrepareTarget(AProvider, ASheet, LHasCumulative);
  except
    on E: Exception do
    begin
      Result.ErrorMessage := E.Message;
      Exit;
    end;
  end;

  if not FileExists(ALink.ExcelPath) then
  begin
    Result.ErrorMessage := '파일 없음: ' + ALink.ExcelPath;
    Exit;
  end;

  LBook := XLSX_Open(PWideChar(ALink.ExcelPath));
  if LBook = nil then
  begin
    Result.ErrorMessage := 'Excel 열기 실패';
    Exit;
  end;

  try
    LSheetCount := XLSX_GetSheetCount(LBook);
    LSheetIdx := -1;
    for var I := 0 to LSheetCount - 1 do
    begin
      if XLSX_GetSheetName(LBook, I, LNameBuf, Length(LNameBuf)) = XLSX_OK then
        if SameText(LNameBuf, ASheet.SheetName) then
        begin
          LSheetIdx := I;
          Break;
        end;
    end;

    if LSheetIdx < 0 then
    begin
      Result.ErrorMessage := '시트 없음: ' + ASheet.SheetName;
      Exit;
    end;

    LSheet := XLSX_OpenSheet(LBook, LSheetIdx);
    if LSheet = nil then
      Exit;

    if XLSX_GetSheetDimension(LSheet, LRowCount, LColCount) <> XLSX_OK then
      Exit;

    LHr := ASheet.HeaderRow;
    if LHr <= 0 then
      LHr := 1;

    Result.RowsRead := Max(0, LRowCount - LHr);

    AProvider.Connection.BeginTransaction;
    var LSaving := autofree TSheetTransaction.Create(AProvider, True);
    LBatchCount := 0;
    LCommitted := 0;
    try
      { 주의: 교체는 파일·시트를 다 확인한 뒤, 트랜잭션 안에서 비운다 — 먼저 비우면 엑셀 파일이 옮겨졌거나 시트 이름이
        바뀐 것만으로 표가 빈 채 "파일 없음"으로 끝났다. }
      if ALink.Policy = elpReplace then
        LSaving.Execute('DELETE FROM ' + LTarget.Table, skDelete);

      for var R := LHr + 1 to LRowCount do
      begin
        SetLength(LRow, LColCount);
        var LHasContent := False;
        for var C := 0 to LColCount - 1 do
        begin
          LRow[C] := TExcelAnalyzer.ReadCellAsString(LSheet, R, C + 1);
          if LRow[C] <> '' then
            LHasContent := True;
        end;

        if not LHasContent then
          Continue;

        { 변환 }
        for var J := 0 to Min(High(LRow), High(ASheet.Columns)) do
          if ASheet.Columns[J].TransformRule <> '' then
            LRow[J] := TExcelTransform.Apply(LRow[J], ASheet.Columns[J].TransformRule);

        { 검증 }
        LRowValid := True;
        LReasons := TStringBuilder.Create;
        try
          for var J := 0 to Min(High(LRow), High(ASheet.Columns)) do
          begin
            LCol := ASheet.Columns[J];
            if LCol.ValidationRule = '' then
              Continue;

            LValid := TExcelValidator.ValidateChain(LRow[J], LCol.ValidationRule);
            if not LValid.Valid then
            begin
              if LReasons.Length > 0 then
                LReasons.Append('; ');

              LReasons.Append(LCol.DbColumn + ': ' + LValid.Reason);
              LRowValid := False;
            end;
          end;

          if not LRowValid then
          begin
            { 격리 }
            try
              if LTarget.Quarantine <> '' then
                LSaving.Execute(Format(
                  'INSERT INTO %s VALUES (%s, %s, %s, %s)',
                  [LTarget.Quarantine,
                   QuoteText(AProvider, LImportedAt), QuoteText(AProvider, LSourceFile),
                   QuoteText(AProvider, LReasons.ToString),
                   QuoteText(AProvider, string.Join(#9, LRow))]), skQuarantine);
            except
              on E: Exception do
                ODS(llError, '[ExcelLinkRunner] quarantine INSERT (raw row) failed: %s', [E.Message]);
            end;
            Reject(Result, LReasons.ToString);
            Continue;
          end;
        finally
          LReasons.Free;
        end;

        { INSERT }
        LValues := TStringBuilder.Create;
        try
          LValues.Append('INSERT INTO ');
          LValues.Append(LTarget.Table + ' (' + LTarget.Columns + ') VALUES (');
          for var J := 0 to High(ASheet.Columns) do
          begin
            if J > 0 then
              LValues.Append(', ');

            if (J <= High(LRow)) and (LRow[J] <> '') then
              LValues.Append(QuoteText(AProvider, LRow[J]))
            else
              LValues.Append('NULL');
          end;

          if LHasCumulative then
            LValues.Append(', ' + QuoteText(AProvider, LImportedAt) + ', ' + QuoteText(AProvider, LSourceFile) + ', ' + QuoteText(AProvider, LSourceTag));

          LValues.Append(')');

          try
            LSaving.Execute(LValues.ToString, skRow);
            Inc(Result.RowsInserted);
            Inc(LBatchCount);
          except
            on E: Exception do
              Reject(Result, 'INSERT 실패: ' + E.Message);
          end;
        finally
          LValues.Free;
        end;

        { 1000행마다 commit + 다음 트랜잭션 시작 — 메모리 + WAL 부담 줄임 }
        if LBatchCount >= CBatchSize then
        begin
          for var LReason in LSaving.Replay do
          begin
            Dec(Result.RowsInserted);
            Reject(Result, 'INSERT 실패: ' + LReason);
          end;
          { a replacement goes on until there is a row to put in the place of the old ones }
          if (Result.RowsInserted = 0) and (ALink.Policy = elpReplace) then
          begin
            LBatchCount := 0;
            Continue;
          end;
          LSaving.Commit;
          LCommitted := Result.RowsInserted;
          LSaving.Restart;
          LBatchCount := 0;
          if Assigned(AProgress) then
            AProgress(Result.RowsInserted);
        end;
      end;

      for var LReason in LSaving.Replay do
      begin
        Dec(Result.RowsInserted);
        Reject(Result, 'INSERT 실패: ' + LReason);
      end;

      { 주의: 교체인데 한 행도 못 넣었으면 되돌린다(아래 except) — 그대로 커밋하면 비운 표만 남는다. }
      if (ALink.Policy = elpReplace) and (Result.RowsInserted = 0) and (Result.RowsRejected > 0) then
        raise Exception.Create('Replace: no row could be inserted, the table is left as it was. ' + RejectedText(Result));

      LSaving.Commit;
      LCommitted := Result.RowsInserted;
      if (Result.RowsInserted = 0) and (Result.RowsRejected > 0) then
        Result.ErrorMessage := RejectedText(Result);
    except
      on E: Exception do
      begin
        { 커밋한 묶음까지만 저장되었다 }
        Result.RowsInserted := LCommitted;
        try
          LSaving.Rollback;
        except
          on ERollback: Exception do
          begin
            { 주의: 롤백까지 실패하면 커넥션이 트랜잭션에 갇힌 채 풀로 돌아갈 수 있다 —
              다음 사용자에게 엉뚱한 증상으로 나타나므로 반드시 남긴다. }
            TLog.Instance.Error(Format('롤백 실패 — 커넥션 상태가 불확실합니다 (%s: %s)',
              [ERollback.ClassName, ERollback.Message]), 'Excel');
          end;
        end;

        Result.ErrorMessage := E.Message;
      end;
    end;

    if Assigned(AProgress) then
      AProgress(Result.RowsInserted);

    Result.Success := Result.ErrorMessage = '';
  finally
    XLSX_Close(LBook);
  end;
end;

class function TExcelLinkRunner.Run(AProvider: IDatabaseProvider;
  const ALink: TExcelLink;
  const ASheetData: TDictionary<string, TArray<TArray<string>>>): TExcelLinkResult;
var
  LSheet: TExcelLinkSheet;
  LData: TArray<TArray<string>>;
  LSubResult: TExcelLinkResult;
begin
  Result := Default(TExcelLinkResult);
  Result.Success := True;

  for LSheet in ALink.Sheets do
  begin
    if not ASheetData.TryGetValue(LSheet.SheetName, LData) then
      Continue;

    LSubResult := RunSheet(AProvider, ALink, LSheet, LData);
    Inc(Result.RowsRead, LSubResult.RowsRead);
    Inc(Result.RowsInserted, LSubResult.RowsInserted);
    Inc(Result.RowsUpdated, LSubResult.RowsUpdated);
    Inc(Result.RowsRejected, LSubResult.RowsRejected);
    Result.Quarantined := Result.Quarantined + LSubResult.Quarantined;
    if not LSubResult.Success then
    begin
      Result.Success := False;
      if Result.ErrorMessage <> '' then
        Result.ErrorMessage := Result.ErrorMessage + '; ';

      Result.ErrorMessage := Result.ErrorMessage + LSheet.SheetName + ': ' + LSubResult.ErrorMessage;
    end;
  end;
end;

{$ENDREGION}

end.
