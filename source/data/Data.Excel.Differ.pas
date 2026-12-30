/// <summary>
///   Excel Smart Import — Phase 4: diff between new XLSX data and DB data.
///   Matches rows by PK and classifies them as INSERT/UPDATE/DELETE candidates.
///   The sync dialog presents the result to the user.
/// </summary>
unit Data.Excel.Differ;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Data.Sql.Provider,
  Data.Excel.ImportManifest,
  Data.Excel.Xlsx.Api;
{$ENDREGION}

type
  /// <summary>
  ///   Diff summary of one sheet.
  /// </summary>
  TSheetDiff = record
    SheetName: string;
    TableName: string;
    PKColumn: string;
    InsertCount: Integer;
    UpdateCount: Integer;
    DeleteCount: Integer;
    UnchangedCount: Integer;
    Error: string;
    { for preview — only the first few changed rows (to keep the UI light) }
    SampleInserts: TArray<string>;  // PK value
    SampleUpdates: TArray<string>;
    SampleDeletes: TArray<string>;
  end;

  /// <summary>
  ///   Diff of the whole workbook.
  /// </summary>
  TWorkbookDiff = record
    FilePath: string;
    Entry: TManifestEntry;
    Sheets: TArray<TSheetDiff>;
    Error: string;
    /// <summary>Total INSERT candidates of all sheets.</summary>
    function TotalInserts: Integer;
    /// <summary>Total UPDATE candidates of all sheets.</summary>
    function TotalUpdates: Integer;
    /// <summary>Total DELETE candidates of all sheets.</summary>
    function TotalDeletes: Integer;
  end;

  /// <summary>Compares an XLSX sheet with a DB table by PK.</summary>
  TExcelDiffer = class
  private
    const MAX_SAMPLE = 10;  // number of preview PK samples
    class function ReadCellAsString(ASheet: HXlsxSheet; ARow, ACol: Integer): string; static;
    class procedure DiffSheet(AProvider: IDatabaseProvider; ABook: HXlsxBook; const AManTable: TManifestTable; out ASheetDiff: TSheetDiff); static;
  public
    /// <summary>
    ///   Diff analysis from a manifest + XLSX file.
    /// </summary>
    class function Diff(AProvider: IDatabaseProvider; const AEntry: TManifestEntry): TWorkbookDiff; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.StrUtils,
  System.Math,
  Data.Sql.QueryResult,
  Data.Excel.Analyzer;
{$ENDREGION}

{$REGION 'TWorkbookDiff'}
function TWorkbookDiff.TotalInserts: Integer;
begin
  Result := 0;
  for var S in Sheets do
  begin
    Inc(Result, S.InsertCount);
  end;

end;

function TWorkbookDiff.TotalUpdates: Integer;
begin
  Result := 0;
  for var S in Sheets do
  begin
    Inc(Result, S.UpdateCount);
  end;

end;

function TWorkbookDiff.TotalDeletes: Integer;
begin
  Result := 0;
  for var S in Sheets do
  begin
    Inc(Result, S.DeleteCount);
  end;

end;

{ TExcelDiffer }

{$ENDREGION}

{$REGION 'TExcelDiffer'}
class function TExcelDiffer.ReadCellAsString(ASheet: HXlsxSheet;
  ARow, ACol: Integer): string;
begin
  Result := TExcelAnalyzer.ReadCellAsString(ASheet, ARow, ACol);
end;

class procedure TExcelDiffer.DiffSheet(AProvider: IDatabaseProvider;
  ABook: HXlsxBook; const AManTable: TManifestTable;
  out ASheetDiff: TSheetDiff);
var
  LSheet: HXlsxSheet;
  LSheetIdx: Integer;
  LSheetCount: Integer;
  LNameBuf: array[0..255] of WideChar;
  LRowCount, LColCount: Integer;
  LXlsxRows: TDictionary<string, string>;  // PK → 행 시그니처
  LDbRows: TDictionary<string, string>;
  LSig: TStringBuilder;
  LPkColIdx, LPKManIdx: Integer;
begin
  ASheetDiff := Default(TSheetDiff);
  ASheetDiff.SheetName := AManTable.SheetName;
  ASheetDiff.TableName := AManTable.TableName;
  ASheetDiff.PKColumn := AManTable.PKColumn;

  if AManTable.PKColumn = '' then
  begin
    ASheetDiff.Error := 'PK column not defined — cannot diff (재가져오기 시 전체 교체만 가능)';
    Exit;
  end;

  { 시트 인덱스 찾기 — 매니페스트의 sheet name 으로 매칭 }
  LSheetIdx := -1;
  LSheetCount := XLSX_GetSheetCount(ABook);
  for var I := 0 to LSheetCount - 1 do
  begin
    if XLSX_GetSheetName(ABook, I, LNameBuf, Length(LNameBuf)) = XLSX_OK then
    begin
      if SameText(WideString(PWideChar(@LNameBuf[0])), AManTable.SheetName) then
      begin
        LSheetIdx := I;
        Break;
      end;
    end;
  end;
  if LSheetIdx < 0 then
  begin
    ASheetDiff.Error := 'Sheet not found in workbook: ' + AManTable.SheetName;
    Exit;
  end;

  LSheet := XLSX_OpenSheet(ABook, LSheetIdx);
  if LSheet = nil then
  begin
    ASheetDiff.Error := 'Cannot open sheet';
    Exit;
  end;

  LXlsxRows := TDictionary<string, string>.Create;
  LDbRows := TDictionary<string, string>.Create;
  LSig := TStringBuilder.Create;
  try
    { PK 컬럼 인덱스 매핑 — 매니페스트 + XLSX }
    LPkColIdx := -1;
    LPKManIdx := -1;
    for var I := 0 to High(AManTable.Columns) do
      if SameText(AManTable.Columns[I].Name, AManTable.PKColumn) then
      begin
        LPkColIdx := AManTable.Columns[I].SourceColumnIndex + 1;  // 1-based
        LPKManIdx := I;
        Break;
      end;
    if LPkColIdx < 0 then
    begin
      ASheetDiff.Error := 'PK column not found in manifest columns';
      XLSX_CloseSheet(LSheet);
      Exit;
    end;

    if XLSX_GetSheetDimension(LSheet, LRowCount, LColCount) <> XLSX_OK then
      LRowCount := 0;

    { 1) XLSX 의 모든 데이터 행을 PK → 시그니처 로 수집 }
    for var R := AManTable.HeaderRow + 1 to LRowCount do
    begin
      var LPk := ReadCellAsString(LSheet, R, LPkColIdx).Trim;
      if LPk = '' then
      begin
        Continue;
      end;

      LSig.Clear;
      for var C in AManTable.Columns do
        LSig.Append('|').Append(ReadCellAsString(LSheet, R, C.SourceColumnIndex + 1));
      LXlsxRows.AddOrSetValue(LPk, LSig.ToString);
    end;

    { 2) DB 에서 모든 행 가져와 PK → 시그니처 로 수집 }
    var LDialect := AProvider.Dialect;
    var LTable: TManifestTable;
    try
      LTable := AManTable.WithActualNames(AProvider);
    except
      on E: Exception do
      begin
        ASheetDiff.Error := E.Message;
        Exit;
      end;
    end;

    var LSQL := 'SELECT ';
    var LFirst := True;
    for var C in LTable.Columns do
    begin
      if not LFirst then
      begin
        LSQL := LSQL + ', ';
      end;

      LFirst := False;
      LSQL := LSQL + LDialect.QuoteIdentifier(C.Name);
    end;
    LSQL := LSQL + ' FROM ' + LTable.TableSql;
    var LRes := AProvider.Connection.QueryResult(LSQL);
    try
      { 주의: 읽지 못한 표는 빈 표가 아니다 }
      if not LRes.Success then
      begin
        ASheetDiff.Error := LRes.ErrorMessage;
        Exit;
      end;

      for var I := 0 to LRes.RowCount - 1 do
      begin
        var LPk := LRes.Rows[I][LPKManIdx].Trim;
        if LPk = '' then
        begin
          Continue;
        end;

        LSig.Clear;
        for var J := 0 to High(AManTable.Columns) do
          LSig.Append('|').Append(LRes.Rows[I][J]);
        LDbRows.AddOrSetValue(LPk, LSig.ToString);
      end;
    finally
      LRes.Free;
    end;

    { 3) Diff 계산 }
    var LIns := TList<string>.Create;
    var LUpd := TList<string>.Create;
    var LDel := TList<string>.Create;
    try
      for var Pair in LXlsxRows do
      begin
        var LDbSig: string;
        if not LDbRows.TryGetValue(Pair.Key, LDbSig) then
        begin
          Inc(ASheetDiff.InsertCount);
          if LIns.Count < MAX_SAMPLE then
          begin
            LIns.Add(Pair.Key);
          end;

        end
        else
        if LDbSig <> Pair.Value then
        begin
          Inc(ASheetDiff.UpdateCount);
          if LUpd.Count < MAX_SAMPLE then
          begin
            LUpd.Add(Pair.Key);
          end;

        end
        else
          Inc(ASheetDiff.UnchangedCount);
      end;
      for var Pair in LDbRows do
        if not LXlsxRows.ContainsKey(Pair.Key) then
        begin
          Inc(ASheetDiff.DeleteCount);
          if LDel.Count < MAX_SAMPLE then
          begin
            LDel.Add(Pair.Key);
          end;

        end;
      ASheetDiff.SampleInserts := LIns.ToArray;
      ASheetDiff.SampleUpdates := LUpd.ToArray;
      ASheetDiff.SampleDeletes := LDel.ToArray;
    finally
      LIns.Free; LUpd.Free; LDel.Free;
    end;
  finally
    LSig.Free;
    LXlsxRows.Free;
    LDbRows.Free;
    XLSX_CloseSheet(LSheet);
  end;
end;

class function TExcelDiffer.Diff(AProvider: IDatabaseProvider;
  const AEntry: TManifestEntry): TWorkbookDiff;
var
  LBook: HXlsxBook;
begin
  Result := Default(TWorkbookDiff);
  Result.Entry := AEntry;
  Result.FilePath := AEntry.FilePath;

  if not TFile.Exists(AEntry.FilePath) then
  begin
    Result.Error := 'File not found: ' + AEntry.FilePath;
    Exit;
  end;
  if AProvider = nil then
  begin
    Result.Error := 'No active database provider';
    Exit;
  end;

  LBook := XLSX_Open(PWideChar(AEntry.FilePath));
  if LBook = nil then
  begin
    Result.Error := 'Failed to open XLSX file';
    Exit;
  end;
  try
    SetLength(Result.Sheets, Length(AEntry.Tables));
    for var I := 0 to High(AEntry.Tables) do
      DiffSheet(AProvider, LBook, AEntry.Tables[I], Result.Sheets[I]);
  finally
    XLSX_Close(LBook);
  end;
end;

{$ENDREGION}

end.
