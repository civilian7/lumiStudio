/// <summary>
///   Orchestration of the Excel ↔ DB two-way merge (elmTwoWay).
///   1) Load the base snapshot (nil if none -> treated as the first merge)
///   2) Read the current Excel file -> ExcelRows
///   3) SELECT the current DB table -> DbRows
///   4) 3-way classification with TExcelMerge.ComputeEntries
///   5) The caller takes the entries, shows the conflict dialog + the user chooses
///   6) Apply: TExcelMerge.ApplyToDB (apply to DB) + save a new base
///   Write-back to the Excel side is Phase 2 (mrkDbAdded/Changed/Deleted handling). For now only DB changes
///   are applied.
/// </summary>
unit Data.Excel.TwoWayRunner;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Data.Sql.Provider,
  Data.Sql.QueryResult,
  Data.Excel.LinkRegistry,
  Data.Excel.Merge;
{$ENDREGION}

type
  /// <summary>Result of the two-way sync 3-way analysis. Holds the sheet and table identifiers, the counts of
/// additions, updates, deletions and conflicts, and the error.</summary>
  TExcelTwoWayAnalysis = record
    SheetName: string;
    TableName: string;
    PKColumn: string;
    Columns: TArray<string>;
    Entries: TArray<TMergeEntry>;
    BaseRows: TObjectDictionary<string, TMergeRow>;
    ExcelRows: TObjectDictionary<string, TMergeRow>;
    DbRows: TObjectDictionary<string, TMergeRow>;
    Inserts, Updates, Deletes, Conflicts: Integer;
    Error: string;
    /// <summary>
    ///   After analysis, the dicts are freed outside — the caller's responsibility.
    /// </summary>
    procedure FreeData;
  end;

  /// <summary>Runner that compares an Excel sheet and a DB table 3-way.</summary>
  TExcelTwoWayRunner = class
  public
    /// <summary>
    ///   3-way diff analysis of one sheet. Keeps the base/excel/db row sets together — the caller must free the
    ///   returned BaseRows/ExcelRows/DbRows with FreeData.
    /// </summary>
    class function Analyze(AProvider: IDatabaseProvider;
      const ALink: TExcelLink;
      const ASheet: TExcelLinkSheet): TExcelTwoWayAnalysis; static;

    /// <summary>
    ///   Applies the resolved entries to the DB + saves the current Excel rows as the new base snapshot.
    ///   DB application is protected by a transaction — on failure the exception is propagated and the base
    ///   snapshot is not saved.
    /// </summary>
    /// <param name="AExcelWriteBackFailed">
    ///   Whether the Excel write-back partially failed — exposed so that the caller can warn the user.
    ///   The DB application itself has succeeded.
    /// </param>
    class function Apply(AProvider: IDatabaseProvider;
      const ALink: TExcelLink;
      const ASheet: TExcelLinkSheet;
      const AAnalysis: TExcelTwoWayAnalysis;
      out AAffected: Integer;
      out AExcelWriteBackFailed: Boolean): Boolean; static;

    /// <summary>
    ///   Applies the DB → Excel direction. mrkDbAdded (append) / mrkDbChanged (update cells) /
    ///   'db'-resolved BothChanged (update cells). mrkDbDeleted is skipped because of the complexity of row
    ///   shifting. XLSX only (calls for CSV etc. are ignored). The caller is advised to update the new base
    ///   snapshot after saving Excel.
    /// </summary>
    class function ApplyToExcel(const ALink: TExcelLink;
      const ASheet: TExcelLinkSheet;
      const AAnalysis: TExcelTwoWayAnalysis;
      out AWritten: Integer): Boolean; static;
  end;

implementation

{$REGION 'uses'}
uses
  Data.Excel.Analyzer,
  Data.Sql.ActualNames,
  Data.Excel.LinkRunner,
  Data.Excel.Snapshot,
  System.Log,
  Data.Excel.Xlsx.Api;
{$ENDREGION}

{$REGION 'TExcelTwoWayAnalysis'}
procedure TExcelTwoWayAnalysis.FreeData;
begin
  FreeAndNil(BaseRows);
  FreeAndNil(ExcelRows);
  FreeAndNil(DbRows);
end;

{ helpers }

function ColumnsOf(const ASheet: TExcelLinkSheet): TArray<string>;
begin
  SetLength(Result, Length(ASheet.Columns));
  for var I := 0 to High(ASheet.Columns) do
    Result[I] := ASheet.Columns[I].DbColumn;
end;

function FindPK(const ASheet: TExcelLinkSheet): string;
begin
  Result := '';
  for var LC in ASheet.Columns do
    if LC.IsPK then
    begin
      Exit(LC.DbColumn);
    end;

end;

function HeaderIndex(const AHeaders: TArray<string>; const AHeaderName: string): Integer;
begin
  for var I := 0 to High(AHeaders) do
    if SameText(AHeaders[I], AHeaderName) then
    begin
      Exit(I);
    end;

  Result := -1;
end;

function ReadExcelAsRows(const ALink: TExcelLink;
  const ASheet: TExcelLinkSheet;
  const APKColumn: string): TObjectDictionary<string, TMergeRow>;
var
  LHeaders: TArray<string>;
  LData: TArray<TArray<string>>;
  LHr: Integer;
  LPKHeader: string;
begin
  Result := TObjectDictionary<string, TMergeRow>.Create([doOwnsValues]);
  try
    LHr := ASheet.HeaderRow;
    if LHr <= 0 then
    begin
      LHr := 1;
    end;

    LData := TExcelLinkRunner.ReadFileData(
      ALink.ExcelPath, ASheet.SheetName, LHr, LHeaders);

    { PK 의 Excel 헤더 찾기 (DbColumn → ExcelHeader 매핑). }
    LPKHeader := '';
    for var LC in ASheet.Columns do
      if LC.IsPK then
      begin
        LPKHeader := LC.ExcelHeader;
        Break;
      end;
    if LPKHeader = '' then
    begin
      Exit;
    end;

    var LPKIdx := HeaderIndex(LHeaders, LPKHeader);
    if LPKIdx < 0 then
    begin
      Exit;
    end;

    for var LRow in LData do
    begin
      if LPKIdx > High(LRow) then
      begin
        Continue;
      end;

      var LPKValue := LRow[LPKIdx];
      if LPKValue = '' then
      begin
        Continue;
      end;

      var LMR := TMergeRow.Create;
      { Excel 헤더 → DbColumn 매핑으로 dict 채움. }
      for var LC in ASheet.Columns do
      begin
        var LIdx := HeaderIndex(LHeaders, LC.ExcelHeader);
        if (LIdx >= 0) and (LIdx <= High(LRow)) then
          LMR.AddOrSetValue(LC.DbColumn, LRow[LIdx])
        else
          LMR.AddOrSetValue(LC.DbColumn, '');
      end;
      Result.AddOrSetValue(LPKValue, LMR);
    end;
  except
    FreeAndNil(Result);
    raise;
  end;
end;

function ReadDbAsRows(AProvider: IDatabaseProvider;
  const ATable, APK: string;
  const AColumns: TArray<string>): TObjectDictionary<string, TMergeRow>;
var
  LSB: TStringBuilder;
  LResult: TQueryResult;
  LDialect: ISQLDialect;
  LConn: IDatabaseConnection;
  LTable: string;
  LActual: TArray<string>;
  LPKIdx, I, LR, LCi, LColCount: Integer;
  LRow: TArray<string>;
  LCachedCols: TArray<TResultColumn>;
  LPKVal, LName, LVal: string;
  LMR: TMergeRow;
begin
  Result := TObjectDictionary<string, TMergeRow>.Create([doOwnsValues]);
  if AProvider = nil then
  begin
    Exit;
  end;

  LConn := AProvider.Connection;
  LDialect := AProvider.Dialect;
  if (LConn = nil) or (LDialect = nil) then
  begin
    Exit;
  end;

  var LParts := TActualNames.Locate(AProvider, ATable);
  LTable := TActualNames.Reference(LDialect, LParts);
  LActual := TActualNames.ColumnsAmong(AProvider, TActualNames.KnownColumns(AProvider, LParts), AColumns);

  LSB := TStringBuilder.Create;
  try
    LSB.Append('SELECT ');
    for I := 0 to High(AColumns) do
    begin
      if I > 0 then
      begin
        LSB.Append(', ');
      end;

      LSB.Append(LDialect.QuoteIdentifier(LActual[I]));
    end;
    LSB.Append(' FROM ').Append(LTable);

    LResult := LConn.QueryResult(LSB.ToString);
    try
      { 주의: 읽지 못한 표는 빈 표가 아니다 — 빈 것으로 돌려주면 DB 에서 모두 지운 것으로 읽힌다. }
      if (LResult = nil) or not LResult.Success then
        raise Exception.Create(if LResult <> nil then LResult.ErrorMessage else 'No result');

      LPKIdx := -1;
      LCachedCols := LResult.Columns;
      LColCount := Length(LCachedCols);
      { 행의 키는 엑셀 쪽과 같게 연결 정의에 적힌 이름으로 }
      for I := 0 to LColCount - 1 do
        for LCi := 0 to High(LActual) do
          if LCachedCols[I].Name = LActual[LCi] then
          begin
            LCachedCols[I].Name := AColumns[LCi];
            Break;
          end;
      for I := 0 to LColCount - 1 do
        if SameText(LCachedCols[I].Name, APK) then
        begin
          LPKIdx := I;
          Break;
        end;
      if LPKIdx < 0 then
      begin
        Exit;
      end;

      for LR := 0 to LResult.Rows.Count - 1 do
      begin
        LRow := LResult.Rows[LR];
        if LPKIdx > High(LRow) then
        begin
          Continue;
        end;

        LPKVal := LRow[LPKIdx];
        if LPKVal = '' then
        begin
          Continue;
        end;

        LMR := TMergeRow.Create;
        for LCi := 0 to LColCount - 1 do
        begin
          if LCi > High(LRow) then
          begin
            Break;
          end;

          LName := LCachedCols[LCi].Name;
          LVal := LRow[LCi];
          LMR.AddOrSetValue(LName, LVal);
        end;
        Result.AddOrSetValue(LPKVal, LMR);
      end;
    finally
      LResult.Free;
    end;
  finally
    LSB.Free;
  end;
end;

{ TExcelTwoWayRunner }

{$ENDREGION}

{$REGION 'TExcelTwoWayRunner'}
class function TExcelTwoWayRunner.Analyze(AProvider: IDatabaseProvider;
  const ALink: TExcelLink;
  const ASheet: TExcelLinkSheet): TExcelTwoWayAnalysis;
var
  LCols: TArray<string>;
  LPK: string;
begin
  Result := Default(TExcelTwoWayAnalysis);
  Result.SheetName := ASheet.SheetName;
  Result.TableName := ASheet.TableName;

  if AProvider = nil then
  begin
    Result.Error := 'Provider 가 없습니다';
    Exit;
  end;
  LPK := FindPK(ASheet);
  if LPK = '' then
  begin
    Result.Error := '시트에 PK 컬럼이 지정되지 않았습니다';
    Exit;
  end;
  LCols := ColumnsOf(ASheet);
  if Length(LCols) = 0 then
  begin
    Result.Error := '컬럼 매핑이 없습니다';
    Exit;
  end;

  Result.PKColumn := LPK;
  Result.Columns := LCols;

  try
    Result.BaseRows := ExcelSnapshotMgr.LoadLatest(ALink.Id, ASheet.SheetName);
    Result.ExcelRows := ReadExcelAsRows(ALink, ASheet, LPK);
    Result.DbRows := ReadDbAsRows(AProvider, ASheet.TableName, LPK, LCols);
  except
    on E: Exception do
    begin
      Result.Error := 'Read 실패: ' + E.Message;
      Result.FreeData;
      Exit;
    end;
  end;

  Result.Entries := TExcelMerge.ComputeEntries(LPK,
    Result.BaseRows, Result.ExcelRows, Result.DbRows);
  TExcelMerge.CountByKind(Result.Entries,
    Result.Inserts, Result.Updates, Result.Deletes, Result.Conflicts);
end;

class function TExcelTwoWayRunner.Apply(AProvider: IDatabaseProvider;
  const ALink: TExcelLink;
  const ASheet: TExcelLinkSheet;
  const AAnalysis: TExcelTwoWayAnalysis;
  out AAffected: Integer;
  out AExcelWriteBackFailed: Boolean): Boolean;
begin
  AAffected := 0;
  AExcelWriteBackFailed := False;
  Result := False;
  if AProvider = nil then
  begin
    Exit;
  end;

  { ApplyToDB 는 내부에서 트랜잭션으로 보호 — 중간 실패 시 예외를 전파하며
    base 스냅샷은 저장되지 않으므로 다음 머지가 stale base 로 손상되지 않는다. }
  Result := TExcelMerge.ApplyToDB(AProvider, AAnalysis.TableName,
    AAnalysis.PKColumn, AAnalysis.Columns, AAnalysis.Entries, AAffected);

  { DB 적용(=commit 확정) 성공하면 Excel 측도 업데이트 (DbAdded/Changed + 'db' resolved). }
  if Result then
  begin
    var LWritten := 0;
    try
      ApplyToExcel(ALink, ASheet, AAnalysis, LWritten);
    except
      on E: Exception do
      begin
        { 부분 실패: Excel write-back 만 실패 — DB 적용은 commit 확정.
          호출자가 사용자에게 경고할 수 있도록 상태를 노출한다. }
        AExcelWriteBackFailed := True;
        TLog.Instance.Warn('Excel write-back failed: ' + E.Message, 'ExcelMerge');
      end;
    end;
  end;

  { 적용 후 새 base 스냅샷 — 현재 Excel 행 집합을 보관. 다음 머지 시 base 로 사용.
    DB commit 이 확정된 뒤에만 저장한다. }
  if Result and (AAnalysis.ExcelRows <> nil) then
    try
      ExcelSnapshotMgr.Save(ALink.Id, ASheet.SheetName,
        AAnalysis.PKColumn, AAnalysis.Columns, AAnalysis.ExcelRows);
    except
      on E: Exception do
        TLog.Instance.Warn('Base snapshot save failed: ' + E.Message, 'ExcelMerge');
    end;
end;

class function TExcelTwoWayRunner.ApplyToExcel(const ALink: TExcelLink;
  const ASheet: TExcelLinkSheet;
  const AAnalysis: TExcelTwoWayAnalysis;
  out AWritten: Integer): Boolean;
var
  LBook: HXlsxBook;
  LXSheet: HXlsxSheet;
  LRowCount, LColCount, LHr, I, LRowIdx, LDataStart: Integer;
  LExt: string;
  LHeaderToCol: TDictionary<string, Integer>;
  LPKHeader: string;
  LPKExcelCol: Integer;
  LPKToRow: TDictionary<string, Integer>;
  LPKValue: string;
  LBuf: array[0..1023] of WideChar;
  LResolvedRow: TMergeRow;
  LDbColToHeader: TDictionary<string, string>;
  LAppendRow: Integer;

  procedure WriteRow(ARow: Integer; ARowData: TMergeRow);
  var
    LDb, LHd: string;
    LCi: Integer;
  begin
    if ARowData = nil then
    begin
      Exit;
    end;

    for LDb in ARowData.Keys do
    begin
      if not LDbColToHeader.TryGetValue(LDb, LHd) then
      begin
        Continue;
      end;

      if not LHeaderToCol.TryGetValue(LHd, LCi) then
      begin
        Continue;
      end;

      XLSX_SetCellString(LXSheet, ARow, LCi, PWideChar(ARowData[LDb]));
    end;
  end;

begin
  AWritten := 0;
  Result := False;
  LExt := LowerCase(ExtractFileExt(ALink.ExcelPath));
  if (LExt <> '.xlsx') and (LExt <> '.xlsm') then
  begin
    Exit;  { CSV 등 미지원 }
  end;

  LBook := XLSX_Open(PWideChar(ALink.ExcelPath));
  if LBook = nil then
  begin
    Exit;
  end;

  LHeaderToCol := TDictionary<string, Integer>.Create;
  LPKToRow := TDictionary<string, Integer>.Create;
  LDbColToHeader := TDictionary<string, string>.Create;
  try
    { DbColumn → ExcelHeader 매핑 + PK 헤더 추출 }
    LPKHeader := '';
    for var LC in ASheet.Columns do
    begin
      LDbColToHeader.AddOrSetValue(LC.DbColumn, LC.ExcelHeader);
      if LC.IsPK then
      begin
        LPKHeader := LC.ExcelHeader;
      end;

    end;
    if LPKHeader = '' then
    begin
      Exit;
    end;

    LXSheet := XLSX_OpenSheetByName(LBook, PWideChar(ASheet.SheetName));
    if LXSheet = nil then
    begin
      Exit;  { try/finally 시작 전 nil 체크 — CloseSheet(nil) 회피 }
    end;

    try
      if XLSX_GetSheetDimension(LXSheet, LRowCount, LColCount) <> XLSX_OK then
        Exit;

      LHr := ASheet.HeaderRow;
      if LHr <= 0 then
      begin
        LHr := 1;
      end;

      LDataStart := LHr + 1;

      { 헤더 → 컬럼 인덱스 매핑 }
      LPKExcelCol := -1;
      for I := 1 to LColCount do
      begin
        if XLSX_GetCellAsString(LXSheet, LHr, I, @LBuf[0], Length(LBuf)) = XLSX_OK then
        begin
          var LHdr := LBuf;
          LHeaderToCol.AddOrSetValue(LHdr, I);
          if SameText(LHdr, LPKHeader) then
          begin
            LPKExcelCol := I;
          end;

        end;
      end;
      if LPKExcelCol < 0 then
      begin
        Exit;
      end;

      { PK 값 → 행 번호 매핑 (기존 데이터) }
      for I := LDataStart to LRowCount do
      begin
        { 분석할 때 읽은 것과 같은 글이어야 한다: 날짜인 키, 4096 자를 넘는 키 }
        LPKValue := TExcelAnalyzer.ReadCellAsString(LXSheet, I, LPKExcelCol);
        if LPKValue <> '' then
          LPKToRow.AddOrSetValue(LPKValue, I);
      end;

      LAppendRow := LRowCount + 1;

      { Entries 처리 }
      for var E in AAnalysis.Entries do
      begin
        case E.Kind of
          mrkDbAdded:
            begin
              { Excel 에 새 행 append }
              WriteRow(LAppendRow, E.DbRow);
              Inc(LAppendRow);
              Inc(AWritten);
            end;
          mrkDbChanged:
            begin
              if LPKToRow.TryGetValue(E.PKValue, LRowIdx) then
              begin
                WriteRow(LRowIdx, E.DbRow);
                Inc(AWritten);
              end;
            end;
          mrkBothChanged:
            begin
              if SameText(E.Resolution, 'db') then
                LResolvedRow := E.DbRow
              else
              if SameText(E.Resolution, 'manual') then
                LResolvedRow := E.ManualRow
              else
                LResolvedRow := nil;  { 'excel'/'skip'/'' 는 Excel 변경 불필요 }
              if LResolvedRow <> nil then
              begin
                if LPKToRow.TryGetValue(E.PKValue, LRowIdx) then
                begin
                  WriteRow(LRowIdx, LResolvedRow);
                end
                else
                begin
                  { Excel 이 지운 행을 DB 쪽으로 푼 삭제-변경 충돌 — 행을 되살린다. }
                  WriteRow(LAppendRow, LResolvedRow);
                  Inc(LAppendRow);
                end;

                Inc(AWritten);
              end;
            end;
          { mrkDbDeleted — 엑셀 행을 지우려면 아래 행을 당기고 수식·병합 참조를 고쳐야 해 하지 않는다. }
        end;
      end;

      if AWritten > 0 then
      begin
        if XLSX_Save(LBook) = XLSX_OK then
          Result := True;
      end
      else
        Result := True;
    finally
      XLSX_CloseSheet(LXSheet);
    end;
  finally
    LDbColToHeader.Free;
    LPKToRow.Free;
    LHeaderToCol.Free;
    XLSX_Close(LBook);
  end;

  { Excel 변경 후, 새 ExcelRows 를 다음 base 로 사용하려면 메모리 dict 도 갱신해야 하지만,
    호출자(Apply)가 SaveSnapshot 으로 반영하므로 여기서는 하지 않는다(호출자 책임).
    주의: AWritten 을 쓰지 않는 것은 그래서다 — 미사용 힌트를 가리려고 목적 없는 대입을 넣지 않는다. }
end;

{$ENDREGION}

end.
