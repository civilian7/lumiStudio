/// <summary>
///   SQLite query execution. Prepared Statement based.
/// </summary>
unit Data.Sql.SQLite.Query;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Diagnostics,
  System.Generics.Collections,
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  {$ENDIF}
  Data.Sql.Provider,
  Data.Sql.QueryResult,
  Data.Sql.SQLite.Api,
  Data.Sql.SQLite.Types;
{$ENDREGION}

type
  /// <summary>
  ///   SQLite query executor
  /// </summary>
  TSQLiteQuery = class
  public
    /// <summary>
    ///   Executes an SQL statement and returns the result.
    /// </summary>
    class function Execute(ADB: HSQLiteDB; const ASQL: string): TQueryResult; overload;

    /// <summary>
    ///   Binds parameters and executes SQL.
    /// </summary>
    class function Execute(ADB: HSQLiteDB; const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult; overload;

    /// <summary>
    ///   Executes several semicolon-separated SQL statements sequentially and returns an array of results.
    /// </summary>
    class function ExecuteMulti(ADB: HSQLiteDB; const ASQL: string): TArray<TQueryResult>;

    /// <summary>Number of rows directly changed by the statement just finished. 0 if it changed no rows.</summary>
    /// <param name="ADB">Connection that executed the statement</param>
    /// <param name="ATotalBefore"><c>LumiSqlite_TotalChanges</c> read before preparing the statement</param>
    /// <returns>Number of changed rows (rows changed by triggers are not counted)</returns>
    /// <remarks>
    ///   Warning: looking only at <c>LumiSqlite_Changes</c>, a SELECT or DDL inherits the count of the previous
    ///   statement (UPDATE etc.) — that value is updated only when a row-changing statement ends. If the cumulative
    ///   value is unchanged, this statement changed no rows.
    /// </remarks>
    class function StatementChanges(ADB: HSQLiteDB; ATotalBefore: Int64): Integer; static;
  end;

implementation

{$REGION 'uses'}
uses
  Data.Sql.BlobLazy,
  System.Decimals,
  System.Utils;
{$ENDREGION}

{ TSQLiteQuery }

{$REGION 'TSQLiteQuery'}
class function TSQLiteQuery.StatementChanges(ADB: HSQLiteDB; ATotalBefore: Int64): Integer;
begin
  if LumiSqlite_TotalChanges(ADB) = ATotalBefore then
  begin
    Exit(0);
  end;

  Result := LumiSqlite_Changes(ADB);
end;

{ Whether the table has a column that is called rowid: then the name means that column and not the place of the row, and its value
  is the place of another row. What cannot be asked is taken for yes: the bytes are kept. }
function HasOwnRowId(ADB: HSQLiteDB; const ATable: string): Boolean;
begin
  Result := True;
  var Statement: HSQLiteStmt := nil;
  if LumiSqlite_PreparePrimary(ADB, 'SELECT 1 FROM pragma_table_xinfo(?) WHERE name = ''rowid'' COLLATE NOCASE', Statement, nil) <>
    LumiSqlite_OK then
    Exit;
  try
    LumiSqlite_BindText(Statement, 1, PWideChar(ATable));
    Result := LumiSqlite_Step(Statement) <> LumiSqlite_DONE;
  finally
    LumiSqlite_Finalize(Statement);
  end;
end;

{ SQLite has no decimal: an amount goes as a Double. A whole number the Double would change (9999999999999999 becomes
  10000000000000000) goes as an Int64 instead, which is how a NUMERIC column keeps whole numbers anyway: SQLite compares,
  sorts and adds the two together exactly. It cannot go as a text: a text is greater than any number where no column gives
  it a type (having sum(x) > :p). }
function IsWholeBeyondDouble(const AParam: TParamValue; out AWhole: Int64): Boolean;
const
  { up to here every whole number is a Double }
  LastWhole = 9007199254740992.0;
  Int64Limit = 9223372036854775808.0;
var
  Number: TDecimal;
begin
  Result := AParam.IsDecimal and (Abs(AParam.FloatValue) >= LastWhole) and (Abs(AParam.FloatValue) <= Int64Limit) and
    TDecimal.TryParse(AParam.Value, Number) and Number.TryToInt64(AWhole) and
    ((Abs(AParam.FloatValue) = Int64Limit) or (Trunc(AParam.FloatValue) <> AWhole));
end;

class function TSQLiteQuery.Execute(ADB: HSQLiteDB; const ASQL: string): TQueryResult;
var
  LStmt: HSQLiteStmt;
  LRC: Integer;
  LSW: TStopwatch;
  LColCount: Integer;
  LRow: TArray<string>;
  LColType: Integer;
  LText: PWideChar;
  LSourceTable, LFinalSQL: string;
  LRowIdColIdx: Integer;
begin
  Result := TQueryResult.Create;
  LSW := TStopwatch.StartNew;
  var LTotalBefore := LumiSqlite_TotalChanges(ADB);

  { BLOB Lazy 로드 인프라 — 단일 테이블 SELECT 면 rowid 컬럼 자동 부가.
    실패 시 RowIdColIdx = -1 (Lazy 불가, 안전 폴백). }
  LSourceTable := '';
  LRowIdColIdx := -1;
  var IsPlaceChecked := False;
  if IsSingleTableSelect(ASQL, LSourceTable) then
    LFinalSQL := InjectColumnAfterSelect(ASQL, 'rowid', ROWID_HIDDEN_COL)
  else
    LFinalSQL := ASQL;

  try
    LRC := LumiSqlite_PreparePrimary(ADB, PWideChar(LFinalSQL), LStmt, nil);
    if LRC <> LumiSqlite_OK then
    begin
      { rowid 부가 변환이 SQL 파서를 깨뜨릴 가능성 — 원본 SQL 로 재시도. }
      if LFinalSQL <> ASQL then
      begin
        LFinalSQL := ASQL;
        LSourceTable := '';
        LRC := LumiSqlite_PreparePrimary(ADB, PWideChar(LFinalSQL), LStmt, nil);
      end;
    end;

    if LRC <> LumiSqlite_OK then
    begin
      Result.ErrorMessage := LumiSqlite_GetErrorMessage(ADB);
      Exit;
    end;

    try
      LColCount := LumiSqlite_ColumnCount(LStmt);

      { 컬럼 정보 수집 }
      var LCols: TArray<TResultColumn>;
      SetLength(LCols, LColCount);
      for var I := 0 to LColCount - 1 do
      begin
        LText := LumiSqlite_ColumnName(LStmt, I);
        if LText <> nil then
          LCols[I].Name := LText
        else
          LCols[I].Name := Format('col%d', [I]);

        LText := LumiSqlite_ColumnDeclType(LStmt, I);
        if LText <> nil then
          LCols[I].DeclType := LText
        else
          LCols[I].DeclType := '';
      end;
      Result.Columns := LCols;
      Result.IsSelect := LColCount > 0;

      { rowid 컬럼 인덱스 — InjectRowIdColumn 가 변환했으면 컬럼 [0] 일 가능성 높지만
        혹시 모를 변환 실패 대비 이름 매칭. }
      { the last one: it stands behind the columns of the statement, which may have one of this name }
      for var I := LColCount - 1 downto 0 do
        if SameText(LCols[I].Name, ROWID_HIDDEN_COL) then
        begin
          LRowIdColIdx := I;
          Break;
        end;

      if LRowIdColIdx < 0 then
      begin
        LSourceTable := '';  { rowid 컬럼 없으면 Lazy 불가 }
      end;

      var Sources := SourceColumns(ASQL, LCols, LRowIdColIdx, ncKept);

      { 행 데이터 페치 }
      while True do
      begin
        LRC := LumiSqlite_Step(LStmt);
        if LRC = LumiSqlite_DONE then
          Break;

        if LRC <> LumiSqlite_ROW then
        begin
          Result.ErrorMessage := LumiSqlite_GetErrorMessage(ADB);
          Exit;
        end;

        SetLength(LRow, LColCount);
        for var I := 0 to LColCount - 1 do
        begin
          LColType := LumiSqlite_ColumnType(LStmt, I);
          if LColType = LumiSqlite_NULL then
            LRow[I] := NULL_MARKER
          else
          if LColType = LumiSqlite_BLOB then
          begin
            { 실제 저장 타입(LColType)만으로 분기. SQLite 의 동적 타입 특성상
              DeclType 가 'BLOB' 이어도 실제 값은 TEXT/INT 일 수 있으므로
              DeclType 기반 추가 조건은 두지 않는다(비-BLOB 값을 '(BLOB)' 로 가림 방지).
              파라미터 버전과 동일한 분기. }
            var LBlobPtr := LumiSqlite_ColumnBlob(LStmt, I);
            var LBlobSize := LumiSqlite_ColumnBytes(LStmt, I);
            if (LBlobPtr <> nil) and (LBlobSize > 0) then
            begin
              LRow[I] := Format('(BLOB %s)', [FormatHumanBytes(LBlobSize)]);
              var LBlob := Default(TSqlBlobData);
              LBlob.Row := Result.Rows.Count;
              LBlob.Col := I;
              LBlob.Size := LBlobSize;
              if (LRowIdColIdx >= 0) and (LSourceTable <> '') and not IsPlaceChecked then
              begin
                IsPlaceChecked := True;
                if HasOwnRowId(ADB, LSourceTable) then
                  LSourceTable := '';
              end;
              if (LSourceTable <> '') and (Sources[I] <> '') and (LumiSqlite_ColumnType(LStmt, LRowIdColIdx) = LumiSqlite_INTEGER) then
                LBlob.RowKey := IntToStr(LumiSqlite_ColumnInt64(LStmt, LRowIdColIdx));
              LBlob.SourceTable := LSourceTable;
              LBlob.SourceColumn := Sources[I];

              if KeepsBlobBytes(LBlobSize, LBlob.RowKey) then
              begin
                { 작은 BLOB — 즉시 캐싱 }
                SetLength(LBlob.Data, LBlobSize);
                Move(LBlobPtr^, LBlob.Data[0], LBlobSize);
              end;
              { 임계값 초과 — Data 빈 채로. 더블클릭 시 Provider.ReadBlobChunk 로 lazy 조회. }
              Result.BlobList.Add(LBlob);
            end
            else
              LRow[I] := '(BLOB)';
          end
          else
          begin
            LText := LumiSqlite_ColumnText(LStmt, I);
            if LText <> nil then
              LRow[I] := LText
            else
              LRow[I] := '';
          end;
        end;

        Result.Rows.Add(LRow);
      end;

      Result.Changes := StatementChanges(ADB, LTotalBefore);
      Result.Success := True;
    finally
      LumiSqlite_Finalize(LStmt);
    end;
  finally
    LSW.Stop;
    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;
  end;
end;

class function TSQLiteQuery.Execute(ADB: HSQLiteDB; const ASQL: string; const AParams: TArray<TParamValue>): TQueryResult;
var
  LStmt: HSQLiteStmt;
  LRC, LParamIdx: Integer;
  LSourceTable, LFinalSQL: string;
  LRowIdColIdx: Integer;
begin
  Result := TQueryResult.Create;
  var LSW := TStopwatch.StartNew;
  var LTotalBefore := LumiSqlite_TotalChanges(ADB);

  { BLOB Lazy 인프라 — 단일 테이블 SELECT 면 rowid 컬럼 자동 부가. }
  LSourceTable := '';
  LRowIdColIdx := -1;
  var IsPlaceChecked := False;
  if IsSingleTableSelect(ASQL, LSourceTable) then
    LFinalSQL := InjectColumnAfterSelect(ASQL, 'rowid', ROWID_HIDDEN_COL)
  else
    LFinalSQL := ASQL;

  try
    LRC := LumiSqlite_PreparePrimary(ADB, PWideChar(LFinalSQL), LStmt, nil);
    if LRC <> LumiSqlite_OK then
    begin
      if LFinalSQL <> ASQL then
      begin
        LFinalSQL := ASQL;
        LSourceTable := '';
        LRC := LumiSqlite_PreparePrimary(ADB, PWideChar(LFinalSQL), LStmt, nil);
      end;
    end;

    if LRC <> LumiSqlite_OK then
    begin
      Result.ErrorMessage := LumiSqlite_GetErrorMessage(ADB);
      Exit;
    end;

    try
      { 파라미터 개수 검증 — AParams 길이가 statement 의 플레이스홀더 개수와
        다르면 인덱스 범위 초과/누락 바인딩으로 조용히 잘못된 데이터가 실행된다. }
      if Length(AParams) <> LumiSqlite_BindParamCount(LStmt) then
      begin
        Result.ErrorMessage := Format(
          '파라미터 개수 불일치: 전달 %d개, 필요 %d개',
          [Length(AParams), LumiSqlite_BindParamCount(LStmt)]);
        Exit;
      end;

      { 파라미터 바인딩 — Kind 별 디스패치. pkText 가 기본이며 빈 문자열은 빈 텍스트.
        명시적 NULL 은 FromNull 로 Kind=pkNull. BLOB/Int/Float/DateTime 은 native 바인딩.
        각 Bind 의 RC 를 검사해 실패 시(LumiSqlite_RANGE/LumiSqlite_NOMEM 등) 즉시 중단한다 —
        검사하지 않으면 NULL/이전값으로 잘못된 쿼리가 성공으로 은폐된다. }
      for var I := 0 to High(AParams) do
      begin
        LParamIdx := I + 1;
        case AParams[I].Kind of
          pkNull:
            LRC := LumiSqlite_BindNull(LStmt, LParamIdx);
          pkInteger, pkBoolean:
            LRC := LumiSqlite_BindInt64(LStmt, LParamIdx, AParams[I].IntValue);
          pkFloat:
            begin
              var LWhole: Int64;
              if IsWholeBeyondDouble(AParams[I], LWhole) then
                LRC := LumiSqlite_BindInt64(LStmt, LParamIdx, LWhole)
              else
                LRC := LumiSqlite_BindDouble(LStmt, LParamIdx, AParams[I].FloatValue);
            end;
          pkBlob:
            // 주의: 빈 바이트는 NULL 이 아니라 길이 0 인 BLOB 이다(NULL 은 pkNull).
            if Length(AParams[I].BlobData) > 0 then
              LRC := LumiSqlite_BindBlob(LStmt, LParamIdx, @AParams[I].BlobData[0], Length(AParams[I].BlobData))
            else
              LRC := LumiSqlite_BindBlob(LStmt, LParamIdx, nil, 0);
          pkDateTime, pkText:
            LRC := LumiSqlite_BindText(LStmt, LParamIdx, PWideChar(AParams[I].Value));
        else
          LRC := LumiSqlite_OK;
        end;

        if LRC <> LumiSqlite_OK then
        begin
          Result.ErrorMessage := Format('파라미터 %d 바인딩 실패 (RC=%d): %s',
            [LParamIdx, LRC, LumiSqlite_GetErrorMessage(ADB)]);
          Exit;
        end;
      end;

      var LColCount := LumiSqlite_ColumnCount(LStmt);

      { 컬럼 정보 }
      var LCols: TArray<TResultColumn>;
      SetLength(LCols, LColCount);
      for var I := 0 to LColCount - 1 do
      begin
        var LName := LumiSqlite_ColumnName(LStmt, I);
        if LName <> nil then
          LCols[I].Name := LName
        else
          LCols[I].Name := Format('col%d', [I]);

        var LDeclType := LumiSqlite_ColumnDeclType(LStmt, I);
        if LDeclType <> nil then
          LCols[I].DeclType := LDeclType
        else
          LCols[I].DeclType := '';
      end;
      Result.Columns := LCols;
      Result.IsSelect := LColCount > 0;

      { rowid 컬럼 인덱스 추적 (단일 버전과 동일 패턴) }
      { the last one: it stands behind the columns of the statement, which may have one of this name }
      for var I := LColCount - 1 downto 0 do
        if SameText(LCols[I].Name, ROWID_HIDDEN_COL) then
        begin
          LRowIdColIdx := I;
          Break;
        end;
      if LRowIdColIdx < 0 then
      begin
        LSourceTable := '';
      end;

      var Sources := SourceColumns(ASQL, LCols, LRowIdColIdx, ncKept);

      { 행 데이터 }
      while True do
      begin
        LRC := LumiSqlite_Step(LStmt);
        if LRC = LumiSqlite_DONE then
        begin
          Break;
        end;

        if LRC <> LumiSqlite_ROW then
        begin
          { Step 오류 — 파라미터 없는 버전과 동일하게 Exit 하여
            아래의 Result.Success := True 대입을 건너뛴다.
            finally 가 Finalize 처리. }
          Result.ErrorMessage := LumiSqlite_GetErrorMessage(ADB);
          Exit;
        end;

        var LRow: TArray<string>;
        SetLength(LRow, LColCount);
        for var I := 0 to LColCount - 1 do
        begin
          var LColType := LumiSqlite_ColumnType(LStmt, I);
          if LColType = LumiSqlite_NULL then
            LRow[I] := NULL_MARKER
          else
          if LColType = LumiSqlite_BLOB then
          begin
            var LBlobPtr := LumiSqlite_ColumnBlob(LStmt, I);
            var LBlobSize := LumiSqlite_ColumnBytes(LStmt, I);
            if (LBlobPtr <> nil) and (LBlobSize > 0) then
            begin
              LRow[I] := Format('(BLOB %s)', [FormatHumanBytes(LBlobSize)]);
              var LBlob := Default(TSqlBlobData);
              LBlob.Row := Result.Rows.Count;
              LBlob.Col := I;
              LBlob.Size := LBlobSize;
              if (LRowIdColIdx >= 0) and (LSourceTable <> '') and not IsPlaceChecked then
              begin
                IsPlaceChecked := True;
                if HasOwnRowId(ADB, LSourceTable) then
                  LSourceTable := '';
              end;
              if (LSourceTable <> '') and (Sources[I] <> '') and (LumiSqlite_ColumnType(LStmt, LRowIdColIdx) = LumiSqlite_INTEGER) then
                LBlob.RowKey := IntToStr(LumiSqlite_ColumnInt64(LStmt, LRowIdColIdx));
              LBlob.SourceTable := LSourceTable;
              LBlob.SourceColumn := Sources[I];

              if KeepsBlobBytes(LBlobSize, LBlob.RowKey) then
              begin
                SetLength(LBlob.Data, LBlobSize);
                Move(LBlobPtr^, LBlob.Data[0], LBlobSize);
              end;
              Result.BlobList.Add(LBlob);
            end
            else
              LRow[I] := '(BLOB)';
          end
          else
          begin
            var LText := LumiSqlite_ColumnText(LStmt, I);
            if LText <> nil then
              LRow[I] := LText
            else
              LRow[I] := '';
          end;
        end;
        Result.Rows.Add(LRow);
      end;

      Result.Changes := StatementChanges(ADB, LTotalBefore);
      Result.Success := True;
    finally
      LumiSqlite_Finalize(LStmt);
    end;
  finally
    LSW.Stop;
    Result.ElapsedMs := LSW.Elapsed.TotalMilliseconds;
  end;
end;

class function TSQLiteQuery.ExecuteMulti(ADB: HSQLiteDB; const ASQL: string): TArray<TQueryResult>;
var
  LResults: TList<TQueryResult>;
  LLine: string;
begin
  LResults := TList<TQueryResult>.Create;
  try
    try
      { 토크나이저 기반 분리 — naive ; 분리는 문자열 리터럴이나
        CREATE TRIGGER ... BEGIN ...; END; 본문을 조각내 DDL 을 깨뜨린다. }
      var LStmts := SplitSQLStatements(ASQL);
      for var I := 0 to High(LStmts) do
      begin
        LLine := LStmts[I].Trim;
        if LLine = '' then
          Continue;

        var LResult := Execute(ADB, LLine);
        LResults.Add(LResult);

        if not LResult.Success then
          Break;
      end;

      Result := LResults.ToArray;
    except
      { 예외 — 이미 누적된 결과 객체를 해제(호출자가 받지 못함) 후 재전파. }
      for var R in LResults do
        R.Free;
      raise;
    end;
  finally
    LResults.Free;
  end;
end;

{$ENDREGION}

end.
