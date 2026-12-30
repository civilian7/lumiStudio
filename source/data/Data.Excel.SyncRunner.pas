/// <summary>
///   Excel Smart Import — Phase 4: sync execution (UPSERT/DELETE).
///   Matches PKs based on the manifest and applies only the changes. Transaction + batch.
/// </summary>
unit Data.Excel.SyncRunner;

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
  ///   Sync mode.
  /// </summary>
  TSyncMode = (
    smInsertOnly,   // only adds new rows (ignores changes to existing ones, no deletes)
    smMerge,        // INSERT + UPDATE (no deletes)
    smFullSync      // INSERT + UPDATE + DELETE (DB = XLSX)
  );

  /// <summary>Holds the sync result. The failure reason is in Error, the changed row counts in Inserted, Updated
/// and Deleted.</summary>
  TSyncResult = record
    Success: Boolean;
    Error: string;
    Inserted: Integer;
    Updated: Integer;
    Deleted: Integer;
  end;

  TExcelSyncProgress = reference to procedure(const APhase: string; ATableIdx, ATableTotal, ARowIdx, ARowTotal: Integer);

  /// <summary>Manifest-based Excel→DB sync runner. Matches rows by PK.</summary>
  TExcelSyncRunner = class
  private
    class function ReadCellAsString(ASheet: HXlsxSheet; ARow, ACol: Integer): string; static;
    class function FormatLiteral(const AValue, ADbType: string; const ADialect: ISQLDialect): string; static;
    class procedure SyncSheet(AProvider: IDatabaseProvider; ABook: HXlsxBook; const AManTable: TManifestTable; AMode: TSyncMode; var AResult: TSyncResult); static;
  public
    /// <summary>Brings the DB in line with the item's XLSX according to AMode. Runs in one transaction; on failure
/// it rolls back and fills Error.</summary>
    class function Run(AProvider: IDatabaseProvider; const AEntry: TManifestEntry; AMode: TSyncMode; const AOnProgress: TExcelSyncProgress = nil): TSyncResult; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.StrUtils,
  Data.Sql.QueryResult,
  Data.Excel.Analyzer,
  Data.Excel.ImportRunner;
{$ENDREGION}

{$REGION 'TExcelSyncRunner'}

class function TExcelSyncRunner.ReadCellAsString(ASheet: HXlsxSheet; ARow, ACol: Integer): string;
begin
  { 주의: 긴 셀은 큰 버퍼로 다시 읽는다 — 4096자 버퍼만 쓰면 긴 셀이 빈 값이 되어 NULL 로 들어가거나, 키 셀이면 그 행이
    "엑셀에 없는 행"이 되어 지워졌다. }
  Result := TExcelAnalyzer.ReadCellAsString(ASheet, ARow, ACol);
end;

class function TExcelSyncRunner.FormatLiteral(const AValue, ADbType: string; const ADialect: ISQLDialect): string;
begin
  Result := TExcelImportRunner.SqlLiteral(AValue, ADbType, 0, ADialect);
end;

class procedure TExcelSyncRunner.SyncSheet(AProvider: IDatabaseProvider; ABook: HXlsxBook; const AManTable: TManifestTable; AMode: TSyncMode; var AResult: TSyncResult);
var
  LSheet: HXlsxSheet;
  LSheetIdx, LSheetCount: Integer;
  LNameBuf: array[0..255] of WideChar;
  LRowCount, LColCount: Integer;
  LDialect: ISQLDialect;
  LDbPks: TDictionary<string, Integer>;  // PK → DB 안 존재 마커
  LXlsxPks: TDictionary<string, Boolean>;
  LPkColIdx, LPKManIdx: Integer;
begin
  if AManTable.PKColumn = '' then
    Exit;

  { 시트 매칭 }
  LSheetIdx := -1;
  LSheetCount := XLSX_GetSheetCount(ABook);
  for var I := 0 to LSheetCount - 1 do
  begin
    if XLSX_GetSheetName(ABook, I, LNameBuf, Length(LNameBuf)) = XLSX_OK then
      if SameText(WideString(PWideChar(@LNameBuf[0])), AManTable.SheetName) then
      begin
        LSheetIdx := I;
        Break;
      end;
  end;

  if LSheetIdx < 0 then
    Exit;

  LSheet := XLSX_OpenSheet(ABook, LSheetIdx);
  if LSheet = nil then
    Exit;

  LDbPks := TDictionary<string, Integer>.Create;
  LXlsxPks := TDictionary<string, Boolean>.Create;
  try
    LDialect := AProvider.Dialect;
    var LTable := AManTable.WithActualNames(AProvider);

    { PK 컬럼 인덱스 }
    LPkColIdx := -1;
    LPKManIdx := -1;
    for var I := 0 to High(LTable.Columns) do
    begin
      if SameText(LTable.Columns[I].Name, LTable.PKColumn) then
      begin
        LPkColIdx := LTable.Columns[I].SourceColumnIndex + 1;
        LPKManIdx := I;
        Break;
      end;
    end;

    if LPkColIdx < 0 then
    begin
      XLSX_CloseSheet(LSheet);
      Exit;
    end;

    { 주의: 크기를 못 읽은 시트는 "행이 없는 시트"가 아니다 — 0 으로 두면 전체 동기화가 DB 의 행을 모두 지웠다. }
    if XLSX_GetSheetDimension(LSheet, LRowCount, LColCount) <> XLSX_OK then
      raise Exception.CreateFmt('Cannot read the size of sheet "%s"', [LTable.SheetName]);

    { 1) DB 의 PK 모두 수집 }
    var LSQL := 'SELECT ' + LDialect.QuoteIdentifier(LTable.PKColumn) +
      ' FROM ' + LTable.TableSql;
    var LRes := AProvider.Connection.QueryResult(LSQL);

    try
      { 주의: 읽지 못한 표는 빈 표가 아니다 }
      if not LRes.Success then
        raise Exception.Create(LRes.ErrorMessage);

      for var I := 0 to LRes.RowCount - 1 do
        LDbPks.AddOrSetValue(LRes.Rows[I][0].Trim, 1);
    finally
      LRes.Free;
    end;

    { 2) XLSX 행 순회 — INSERT 또는 UPDATE 결정 }
    for var R := LTable.HeaderRow + 1 to LRowCount do
    begin
      var LPk := ReadCellAsString(LSheet, R, LPkColIdx).Trim;
      if LPk = '' then
        Continue;

      LXlsxPks.AddOrSetValue(LPk, True);

      if LDbPks.ContainsKey(LPk) then
      begin
        { UPDATE — 모든 비-PK 컬럼 갱신 }
        if AMode = smInsertOnly then
          Continue;

        var LSetSB := TStringBuilder.Create;
        try
          var LFirst := True;
          for var I := 0 to High(LTable.Columns) do
          begin
            if I = LPKManIdx then
              Continue;

            if not LFirst then
              LSetSB.Append(', ');

            LFirst := False;
            LSetSB.Append(LDialect.QuoteIdentifier(LTable.Columns[I].Name));
            LSetSB.Append(' = ');
            var LValue := ReadCellAsString(LSheet, R, LTable.Columns[I].SourceColumnIndex + 1);

            LSetSB.Append(FormatLiteral(LValue, LTable.Columns[I].DbType, LDialect));
          end;

          var LUpdSql := 'UPDATE ' + LTable.TableSql +
            ' SET ' + LSetSB.ToString +
            ' WHERE ' + LDialect.QuoteIdentifier(LTable.PKColumn) + ' = ' +
            FormatLiteral(LPk, LTable.Columns[LPKManIdx].DbType, LDialect);

          AProvider.Connection.Execute(LUpdSql);
          Inc(AResult.Updated);
        finally
          LSetSB.Free;
        end;
      end
      else
      begin
        { INSERT }
        var LColSB := TStringBuilder.Create;
        var LValSB := TStringBuilder.Create;
        try
          var LFirst := True;
          for var I := 0 to High(LTable.Columns) do
          begin
            if not LFirst then begin LColSB.Append(', '); LValSB.Append(', '); end;
            LFirst := False;
            LColSB.Append(LDialect.QuoteIdentifier(LTable.Columns[I].Name));
            var LValue := ReadCellAsString(LSheet, R,
              LTable.Columns[I].SourceColumnIndex + 1);

            LValSB.Append(FormatLiteral(LValue, LTable.Columns[I].DbType, LDialect));
          end;

          var LInsSql := 'INSERT INTO ' + LTable.TableSql +
            ' (' + LColSB.ToString + ') VALUES (' + LValSB.ToString + ')';
          AProvider.Connection.Execute(LInsSql);
          Inc(AResult.Inserted);
        finally
          LColSB.Free; LValSB.Free;
        end;
      end;
    end;

    { 3) DELETE — XLSX 에 없는 DB 행 (FullSync 모드만) }
    if AMode = smFullSync then
    begin
      for var Pair in LDbPks do
        if not LXlsxPks.ContainsKey(Pair.Key) then
        begin
          var LDelSql := 'DELETE FROM ' + LTable.TableSql +
            ' WHERE ' + LDialect.QuoteIdentifier(LTable.PKColumn) + ' = ' +
            FormatLiteral(Pair.Key, LTable.Columns[LPKManIdx].DbType, LDialect);
          AProvider.Connection.Execute(LDelSql);
          Inc(AResult.Deleted);
        end;
    end;
  finally
    LDbPks.Free;
    LXlsxPks.Free;
    XLSX_CloseSheet(LSheet);
  end;
end;

class function TExcelSyncRunner.Run(AProvider: IDatabaseProvider;
  const AEntry: TManifestEntry; AMode: TSyncMode;
  const AOnProgress: TExcelSyncProgress): TSyncResult;
var
  LBook: HXlsxBook;
  LInTransaction: Boolean;
begin
  Result := Default(TSyncResult);
  LInTransaction := False;
  if not TFile.Exists(AEntry.FilePath) then
  begin
    Result.Error := 'File not found';
    Exit;
  end;
  if AProvider = nil then
  begin
    Result.Error := 'No active provider';
    Exit;
  end;

  LBook := XLSX_Open(PWideChar(AEntry.FilePath));
  if LBook = nil then
  begin
    Result.Error := 'Failed to open XLSX';
    Exit;
  end;
  try
    try
      AProvider.Connection.BeginTransaction;
      LInTransaction := True;
    except
    end;

    try
      for var I := 0 to High(AEntry.Tables) do
      begin
        if Assigned(AOnProgress) then
          AOnProgress('sync', I, Length(AEntry.Tables), 0, 0);
        SyncSheet(AProvider, LBook, AEntry.Tables[I], AMode, Result);
      end;

      { 커밋이 실패하면 실패다(아래 except 가 되돌리고 오류를 적는다) }
      AProvider.Connection.Commit;

      Result.Success := True;
    except
      on E: Exception do
      begin
        try
          AProvider.Connection.Rollback;
        except
        end;

        Result.Error := E.Message;
        Result.Success := False;
        { 되돌렸으니 반영된 행이 없다 }
        if LInTransaction then
        begin
          Result.Inserted := 0;
          Result.Updated := 0;
          Result.Deleted := 0;
        end;
      end;
    end;
  finally
    XLSX_Close(LBook);
  end;
end;

{$ENDREGION}

end.
