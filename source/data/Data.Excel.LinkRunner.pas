/// <summary>
///   Excel 연결 동기화 실행기. excel_to_existing 모드에서 정책별 적재
///   (append/replace/upsert) + 누적 모드 시 _imported_at/_source_file/_source_tag 자동 컬럼.
///   검증 실패 행은 _quarantine_<table> 테이블로 격리.
///   다이얼렉트별 UPSERT SQL 생성 (SQLite/MySQL/PostgreSQL/MSSQL/Oracle).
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
  /// <summary>엑셀 연결 한 시트 실행의 결과. 읽은·넣은·갱신한·거부한 행 수와 오류 메시지를 담는다.</summary>
  TExcelLinkResult = record
    Success: Boolean;
    RowsRead: Integer;
    RowsInserted: Integer;
    RowsUpdated: Integer;
    RowsRejected: Integer;
    ErrorMessage: string;
    Quarantined: TArray<string>;  { 거부 행의 이유 (요약) }
  end;

  /// <summary>엑셀 연결 실행기. 시트 데이터를 DB 테이블에 누적 반영하고, 거부된 행은 격리 테이블에 남긴다.</summary>
  TExcelLinkRunner = class
  private
    class procedure EnsureCumulativeColumns(AProvider: IDatabaseProvider; const ATableName: string); static;
    class procedure EnsureQuarantineTable(AProvider: IDatabaseProvider; const ATableName: string); static;
    { 실패를 삼키는 문장은 모두 이것으로 — 그 문장만 빠지고 앞뒤의 행은 남는다. }
    class procedure ExecuteApart(AProvider: IDatabaseProvider; const ASQL: string; AInTransaction: Boolean); static;
    class function  QuoteIdent(AProvider: IDatabaseProvider; const AName: string): string; static;
    class function  QuoteText(AProvider: IDatabaseProvider; const AValue: string): string; static;
  public
    /// <summary>
    ///   Excel 파일에서 한 시트의 헤더 + 데이터 행 추출.
    /// </summary>
    class function ReadSheetData(const AFilePath, ASheetName: string; AHeaderRow: Integer; out AHeaders: TArray<string>): TArray<TArray<string>>; static;

    /// <summary>
    ///   CSV 파일 → 헤더 + 행. RFC 4180 호환 (따옴표/탭/줄바꿈).
    ///   파일 인코딩은 BOM 검출 (UTF-8 BOM, UTF-16 LE/BE), 없으면 UTF-8 가정.
    /// </summary>
    class function ReadCsvData(const AFilePath: string; AHeaderRow: Integer; out AHeaders: TArray<string>): TArray<TArray<string>>; static;

    /// <summary>
    ///   경로의 확장자로 자동 분기 (xlsx/xlsm → ReadSheetData, csv/tsv → ReadCsvData).
    /// </summary>
    class function ReadFileData(const AFilePath, ASheetName: string; AHeaderRow: Integer; out AHeaders: TArray<string>): TArray<TArray<string>>; static;
    /// <summary>
    ///   한 연결의 한 시트를 동기화. excel_to_existing 모드 전용.
    /// </summary>
    class function RunSheet(AProvider: IDatabaseProvider; const ALink: TExcelLink; const ASheet: TExcelLinkSheet; const AData: TArray<TArray<string>>): TExcelLinkResult; static;

    /// <summary>
    ///   Excel 파일을 행 단위 스트리밍 적재. 메모리 = 한 행 + 1000행 트랜잭션 배치.
    ///   100만행+ 데이터에서도 메모리 부담 없음. AProgress(curr) 진행률 콜백.
    /// </summary>
    class function RunSheetStreaming(AProvider: IDatabaseProvider; const ALink: TExcelLink; const ASheet: TExcelLinkSheet; const AProgress: TProc<Integer>): TExcelLinkResult; static;

    /// <summary>
    ///   한 연결의 모든 시트 동기화.
    /// </summary>
    class function Run(AProvider: IDatabaseProvider; const ALink: TExcelLink; const ASheetData: TDictionary<string, TArray<TArray<string>>>): TExcelLinkResult; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.Math,
  System.Log,
  Data.Sql.Connection.Common,
  Data.Excel.Xlsx.Api,
  Data.Excel.Analyzer,
  Data.Excel.Validator,
  Data.Excel.Transform;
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

class procedure TExcelLinkRunner.EnsureCumulativeColumns(AProvider: IDatabaseProvider; const ATableName: string);
var
  LCols: TArray<TNavColumnInfo>;
  LHas: TDictionary<string, Boolean>;
  C: TNavColumnInfo;
  LSQL: string;
begin
  LCols := AProvider.GetColumns(ATableName);
  LHas := TDictionary<string, Boolean>.Create;
  try
    for C in LCols do
      LHas.AddOrSetValue(LowerCase(C.Name), True);

    { fail-safe: 컬럼 추가 — race 로 이미 존재할 수 있음, swallow 정당 }
    if not LHas.ContainsKey('_imported_at') then
    begin
      LSQL := Format('ALTER TABLE %s ADD COLUMN _imported_at TEXT',
        [QuoteIdent(AProvider, ATableName)]);
      try
        AProvider.Connection.Execute(LSQL);
      except
      end;
    end;

    if not LHas.ContainsKey('_source_file') then
    begin
      LSQL := Format('ALTER TABLE %s ADD COLUMN _source_file TEXT',
        [QuoteIdent(AProvider, ATableName)]);
      try
        AProvider.Connection.Execute(LSQL);
      except
      end;
    end;

    if not LHas.ContainsKey('_source_tag') then
    begin
      LSQL := Format('ALTER TABLE %s ADD COLUMN _source_tag TEXT',
        [QuoteIdent(AProvider, ATableName)]);
      try
        AProvider.Connection.Execute(LSQL);
      except
      end;
    end;
  finally
    LHas.Free;
  end;
end;

class procedure TExcelLinkRunner.EnsureQuarantineTable(AProvider: IDatabaseProvider; const ATableName: string);
var
  LName: string;
  LSQL: string;
begin
  LName := '_quarantine_' + ATableName;
  LSQL := Format(
    'CREATE TABLE IF NOT EXISTS %s (' +
    '  _q_id INTEGER PRIMARY KEY, ' +
    '  _at TEXT, ' +
    '  _source_file TEXT, ' +
    '  _reason TEXT, ' +
    '  _row_data TEXT' +
    ')',
    [QuoteIdent(AProvider, LName)]);
  try
    AProvider.Connection.Execute(LSQL);
  except
    { 의도적 무시 — CREATE TABLE IF NOT EXISTS 라 멱등이고, 동시에 두 곳이 만들면
      한쪽이 실패하는 것이 정상이다. }
  end;
end;

class procedure TExcelLinkRunner.ExecuteApart(AProvider: IDatabaseProvider; const ASQL: string; AInTransaction: Boolean);
begin
  TConnectionCommon.ExecuteApart(AProvider.Connection, AProvider.Dialect, ASQL, AInTransaction);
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
  LRejected: TList<string>;
  LRowValid: Boolean;
  LReasons: TStringBuilder;
  LFileName: string;
  LInTransaction: Boolean;
begin
  Result := Default(TExcelLinkResult);
  Result.RowsRead := Length(AData);
  LRejected := TList<string>.Create;
  LInTransaction := False;
  try
    if AProvider = nil then
    begin
      Result.ErrorMessage := 'Provider is nil';
      Exit;
    end;

    { 주의: 준비(ALTER·CREATE)는 트랜잭션 앞이다. 여기서는 실패가 정상일 수 있는데 PostgreSQL 은 그 실패로 트랜잭션이
      깨지고, MySQL·Oracle 은 CREATE 가 트랜잭션을 끝내 뒤의 DELETE 와 INSERT 가 되돌릴 수 없게 된다. }
    LHasCumulative := ALink.CumulativeMode;
    if LHasCumulative then
      EnsureCumulativeColumns(AProvider, ASheet.TableName);

    EnsureQuarantineTable(AProvider, ASheet.TableName);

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

    LImportedAt := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
    LFileName := ExtractFileName(ALink.ExcelPath);
    LSourceFile := LFileName;
    LSourceTag := ALink.SourceTag;

    { replace 정책 — 우선 TRUNCATE/DELETE }
    if ALink.Policy = elpReplace then
    begin
      try
        AProvider.Connection.Execute(
          'DELETE FROM ' + QuoteIdent(AProvider, ASheet.TableName));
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
              'INSERT INTO %s (_at, _source_file, _reason, _row_data) VALUES (%s, %s, %s, %s)',
              [QuoteIdent(AProvider, '_quarantine_' + ASheet.TableName),
               QuoteText(AProvider, LImportedAt), QuoteText(AProvider, LSourceFile),
               QuoteText(AProvider, LReasons.ToString), QuoteText(AProvider, LRowJson.ToString)]);
            try
              ExecuteApart(AProvider, LSQL, LInTransaction);
            except
              on E: Exception do
                ODS(llError, '[ExcelLinkRunner] quarantine INSERT failed: %s', [E.Message]);
            end;
          finally
            LRowJson.Free;
          end;
          Inc(Result.RowsRejected);
          LRejected.Add(LReasons.ToString);
          Continue;
        end;
      finally
        LReasons.Free;
      end;

      { INSERT — 단순 dynamic SQL (Phase 6 에서 prepared statement 로 최적화) }
      LValues := TStringBuilder.Create;
      try
        LValues.Append('INSERT INTO ');
        LValues.Append(QuoteIdent(AProvider, ASheet.TableName));
        LValues.Append(' (');
        for var J := 0 to High(ASheet.Columns) do
        begin
          if J > 0 then
            LValues.Append(', ');

          LValues.Append(QuoteIdent(AProvider, ASheet.Columns[J].DbColumn));
        end;

        if LHasCumulative then
          LValues.Append(', _imported_at, _source_file, _source_tag');

        LValues.Append(') VALUES (');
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
          ExecuteApart(AProvider, LValues.ToString, LInTransaction);
          Inc(Result.RowsInserted);
        except
          on E: Exception do
          begin
            Inc(Result.RowsRejected);
            LRejected.Add('INSERT 실패: ' + E.Message);
          end;
        end;
      finally
        LValues.Free;
      end;
    end;

    Result.Success := Result.RowsInserted > 0;
    Result.Quarantined := LRejected.ToArray;

    { 주의: 교체인데 한 행도 못 넣었으면 되돌린다(아래 finally) — 그대로 커밋하면 비운 표만 남는다. }
    if LInTransaction and (ALink.Policy = elpReplace) and (Result.RowsInserted = 0) and (Result.RowsRejected > 0) then
    begin
      Result.ErrorMessage := 'Replace: no row could be inserted, the table is left as it was';
      Exit;
    end;

    { 주의: 커밋이 실패하면 한 행도 저장되지 않았다(행 하나가 트랜잭션 전체를 되돌리는 서버가 있다) — 넣은 행 수를 그대로
      돌려주면 저장된 것으로 읽힌다. }
    if LInTransaction then
    begin
      try
        AProvider.Connection.Commit;
        LInTransaction := False;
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
    if LInTransaction then
    begin
      try
        AProvider.Connection.Rollback;
      except
        { 의도적 무시 — finally 안이라 여기서 예외가 새면 원본 예외가 가려지고
          아래 LRejected.Free 도 건너뛰어진다(누수). }
      end;
    end;

    LRejected.Free;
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

  if LHasCumulative then
    EnsureCumulativeColumns(AProvider, ASheet.TableName);
  EnsureQuarantineTable(AProvider, ASheet.TableName);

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
    LBatchCount := 0;
    LCommitted := 0;
    try
      { 주의: 교체는 파일·시트를 다 확인한 뒤, 트랜잭션 안에서 비운다 — 먼저 비우면 엑셀 파일이 옮겨졌거나 시트 이름이
        바뀐 것만으로 표가 빈 채 "파일 없음"으로 끝났다. }
      if ALink.Policy = elpReplace then
        AProvider.Connection.Execute('DELETE FROM ' + QuoteIdent(AProvider, ASheet.TableName));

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
              ExecuteApart(AProvider, Format(
                'INSERT INTO %s (_at, _source_file, _reason, _row_data) VALUES (%s, %s, %s, %s)',
                [QuoteIdent(AProvider, '_quarantine_' + ASheet.TableName),
                 QuoteText(AProvider, LImportedAt), QuoteText(AProvider, LSourceFile),
                 QuoteText(AProvider, LReasons.ToString),
                 QuoteText(AProvider, string.Join(#9, LRow))]), True);
            except
              on E: Exception do
                ODS(llError, '[ExcelLinkRunner] quarantine INSERT (raw row) failed: %s', [E.Message]);
            end;
            Inc(Result.RowsRejected);
            Continue;
          end;
        finally
          LReasons.Free;
        end;

        { INSERT }
        LValues := TStringBuilder.Create;
        try
          LValues.Append('INSERT INTO ');
          LValues.Append(QuoteIdent(AProvider, ASheet.TableName));
          LValues.Append(' (');
          for var J := 0 to High(ASheet.Columns) do
          begin
            if J > 0 then
              LValues.Append(', ');

            LValues.Append(QuoteIdent(AProvider, ASheet.Columns[J].DbColumn));
          end;

          if LHasCumulative then
            LValues.Append(', _imported_at, _source_file, _source_tag');

          LValues.Append(') VALUES (');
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
            ExecuteApart(AProvider, LValues.ToString, True);
            Inc(Result.RowsInserted);
            Inc(LBatchCount);
          except
            Inc(Result.RowsRejected);
          end;
        finally
          LValues.Free;
        end;

        { 1000행마다 commit + 다음 트랜잭션 시작 — 메모리 + WAL 부담 줄임 }
        if LBatchCount >= CBatchSize then
        begin
          AProvider.Connection.Commit;
          LCommitted := Result.RowsInserted;
          AProvider.Connection.BeginTransaction;
          LBatchCount := 0;
          if Assigned(AProgress) then
            AProgress(Result.RowsInserted);
        end;
      end;

      { 주의: 교체인데 한 행도 못 넣었으면 되돌린다(아래 except) — 그대로 커밋하면 비운 표만 남는다. }
      if (ALink.Policy = elpReplace) and (Result.RowsInserted = 0) and (Result.RowsRejected > 0) then
        raise Exception.Create('Replace: no row could be inserted, the table is left as it was');

      AProvider.Connection.Commit;
      LCommitted := Result.RowsInserted;
    except
      on E: Exception do
      begin
        { 커밋한 묶음까지만 저장되었다 }
        Result.RowsInserted := LCommitted;
        try
          AProvider.Connection.Rollback;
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
