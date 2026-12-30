/// <summary>
///   Excel ↔ DB 양방향 3-way 머지 엔진.
///   base 스냅샷 + 현재 Excel + 현재 DB 의 행을 PK 매칭하여 충돌/추가/삭제/변경 분류.
///   양방향 적용 (DB→Excel, Excel→DB) 은 호출자가 EApply* 헬퍼로 수행.
///   snapshot 저장 위치: %LOCALAPPDATA%\DataChat\userdata\excel-snapshots\
///     {link_id}_{ts}.xlsx.gz  — 마지막 N=5 보존, 머지 후 새 base 저장.
///   본 유닛은 데이터 비교만 — UI 충돌 다이얼로그/스냅샷 압축은 별도.
/// </summary>
unit Data.Excel.Merge;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Data.Sql.Provider;
{$ENDREGION}

type
  /// <summary>
  ///   3-way 비교 결과의 단일 행 분류.
  /// </summary>
  TMergeRowKind = (
    mrkBaseOnly,        // base 에만 — 양쪽에서 삭제됨, 무시
    mrkExcelAdded,      // Excel 에 추가됨 (DB·base 없음) → INSERT 후보
    mrkDbAdded,         // DB 에 추가됨 (Excel·base 없음) → Excel 추가 후보
    mrkExcelDeleted,    // Excel 에서 삭제됨 (DB == base) → DB DELETE 후보
    mrkDbDeleted,       // DB 에서 삭제됨 (Excel == base) → Excel 삭제 후보
    mrkExcelChanged,    // Excel 만 변경 (DB == base) → UPDATE DB 후보
    mrkDbChanged,       // DB 만 변경 (Excel == base) → Excel 갱신 후보
    mrkBothChanged,     // 충돌 (수동 해결 필요) — 양쪽이 base 와 다르게 바뀜, 또는 한쪽 삭제 + 다른 쪽 변경
                        // (삭제한 쪽 Row 가 nil 이다. 'excel'/'db' 해결은 그 쪽 상태 — 삭제 포함 — 를 따른다)
    mrkUnchanged        // 모두 동일
  );

  /// <summary>
  ///   한 행의 키-값 모음. 컬럼명 → 문자열 값.
  /// </summary>
  TMergeRow = TDictionary<string, string>;

  /// <summary>
  ///   3-way 비교 결과의 행 단위 entry.
  /// </summary>
  TMergeEntry = record
    Kind: TMergeRowKind;
    PKValue: string;
    BaseRow: TMergeRow;
    ExcelRow: TMergeRow;
    DbRow: TMergeRow;
    /// <summary>
    ///   충돌(mrkBothChanged) 시 사용자 선택. 'excel'/'db'/'manual'/'' (미결).
    /// </summary>
    Resolution: string;
    /// <summary>
    ///   manual 해결 시 사용자가 입력한 컬럼별 값.
    /// </summary>
    ManualRow: TMergeRow;
  end;

  /// <summary>
  ///   한 시트(테이블)의 머지 결과.
  /// </summary>
  TMergeSheet = record
    SheetName: string;
    TableName: string;
    PKColumn: string;
    Columns: TArray<string>;
    Entries: TArray<TMergeEntry>;
    Error: string;
  end;

  /// <summary>
  ///   3-way 머지 분석 + 적용.
  /// </summary>
  TExcelMerge = class
  public
    /// <summary>
    ///   base/excel/db 행 집합으로 entries 생성. 각 row 는 PKValue → row dict.
    ///   호출자가 사전에 3 측 데이터를 구성 — XLSX 파서/Provider/스냅샷 디코더 분리.
    /// </summary>
    class function ComputeEntries(const APKColumn: string; const ABase, AExcel, ADb: TObjectDictionary<string, TMergeRow>): TArray<TMergeEntry>; static;
    /// <summary>
    ///   충돌 분류 카운트 — UI 요약 표시용.
    /// </summary>
    class procedure CountByKind(const AEntries: TArray<TMergeEntry>; out AInserts, AUpdates, ADeletes, AConflicts: Integer); static;
    /// <summary>
    ///   해결된 entries 를 DB 측에 적용 (INSERT/UPDATE/DELETE).
    ///   내부에서 BeginTransaction/Commit 으로 감싼다 — 중간 실패 시 Rollback 후 예외 전파.
    ///   부분 적용이 발생하지 않으므로 호출자는 별도 트랜잭션을 열 필요가 없다.
    /// </summary>
    class function ApplyToDB(AProvider: IDatabaseProvider; const ATableName, APKColumn: string; const AColumns: TArray<string>; const AEntries: TArray<TMergeEntry>; out AAffected: Integer): Boolean; static;

    /// <summary>
    ///   row 가 동일한지 비교 (모든 컬럼 case-sensitive).
    /// </summary>
    class function RowsEqual(A, B: TMergeRow): Boolean; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.StrUtils,
  Data.Sql.ActualNames;
{$ENDREGION}

{$REGION 'TExcelMerge'}
class function TExcelMerge.RowsEqual(A, B: TMergeRow): Boolean;
var
  LKey: string;
begin
  if (A = nil) and (B = nil) then
  begin
    Exit(True);
  end;

  if (A = nil) or (B = nil) then
  begin
    Exit(False);
  end;

  if A.Count <> B.Count then
  begin
    Exit(False);
  end;

  for LKey in A.Keys do
  begin
    if not B.ContainsKey(LKey) then
    begin
      Exit(False);
    end;

    if A[LKey] <> B[LKey] then
    begin
      Exit(False);
    end;

  end;
  Result := True;
end;

class function TExcelMerge.ComputeEntries(
  const APKColumn: string;
  const ABase, AExcel, ADb: TObjectDictionary<string, TMergeRow>):
  TArray<TMergeEntry>;
var
  LAllPks: TList<string>;
  LSeen: THashSet<string>;
  LEntries: TList<TMergeEntry>;
  LE: TMergeEntry;
  LPK: string;
  LBaseRow: TMergeRow;
  LExcelRow: TMergeRow;
  LDbRow: TMergeRow;
  LHasBase: Boolean;
  LHasExcel: Boolean;
  LHasDb: Boolean;
  LBaseEqExcel: Boolean;
  LBaseEqDb: Boolean;
begin
  LAllPks := TList<string>.Create;
  LSeen := THashSet<string>.Create;
  LEntries := TList<TMergeEntry>.Create;
  try
    if ABase <> nil then
      for LPK in ABase.Keys do
        if LSeen.Add(LPK) then
        begin
          LAllPks.Add(LPK);
        end;

    if AExcel <> nil then
      for LPK in AExcel.Keys do
        if LSeen.Add(LPK) then
        begin
          LAllPks.Add(LPK);
        end;

    if ADb <> nil then
      for LPK in ADb.Keys do
        if LSeen.Add(LPK) then
        begin
          LAllPks.Add(LPK);
        end;

    for LPK in LAllPks do
    begin
      LHasBase := (ABase <> nil) and ABase.TryGetValue(LPK, LBaseRow);
      LHasExcel := (AExcel <> nil) and AExcel.TryGetValue(LPK, LExcelRow);
      LHasDb := (ADb <> nil) and ADb.TryGetValue(LPK, LDbRow);

      LE := Default(TMergeEntry);
      LE.PKValue := LPK;
      if LHasBase then
        LE.BaseRow := LBaseRow;

      if LHasExcel then
        LE.ExcelRow := LExcelRow;

      if LHasDb then
        LE.DbRow := LDbRow;

      if LHasExcel and LHasDb and LHasBase then
      begin
        LBaseEqExcel := RowsEqual(LBaseRow, LExcelRow);
        LBaseEqDb := RowsEqual(LBaseRow, LDbRow);
        if LBaseEqExcel and LBaseEqDb then
          LE.Kind := mrkUnchanged
        else
        if LBaseEqDb and not LBaseEqExcel then
          LE.Kind := mrkExcelChanged
        else
        if LBaseEqExcel and not LBaseEqDb then
          LE.Kind := mrkDbChanged
        else
        if RowsEqual(LExcelRow, LDbRow) then
          LE.Kind := mrkUnchanged
        else
          LE.Kind := mrkBothChanged;
      end
      else
      if LHasExcel and LHasDb and not LHasBase then
      begin
        if RowsEqual(LExcelRow, LDbRow) then
          LE.Kind := mrkUnchanged
        else
          LE.Kind := mrkBothChanged;
      end
      else
      if LHasExcel and not LHasDb and not LHasBase then
        LE.Kind := mrkExcelAdded
      else
      if not LHasExcel and LHasDb and not LHasBase then
        LE.Kind := mrkDbAdded
      else
      { 주의: 한쪽이 지웠어도 다른 쪽이 base 이후 바꿨으면 그냥 지우지 않는다 — 삭제-변경 충돌이다.
        그대로 지우면 다른 쪽 수정이 소리 없이 사라진다. }
      if LHasBase and LHasDb and not LHasExcel then
      begin
        if RowsEqual(LBaseRow, LDbRow) then
          LE.Kind := mrkExcelDeleted
        else
          LE.Kind := mrkBothChanged;
      end
      else
      if LHasBase and LHasExcel and not LHasDb then
      begin
        if RowsEqual(LBaseRow, LExcelRow) then
          LE.Kind := mrkDbDeleted
        else
          LE.Kind := mrkBothChanged;
      end
      else
      if LHasBase and not LHasExcel and not LHasDb then
        LE.Kind := mrkBaseOnly
      else
        LE.Kind := mrkUnchanged;

      LEntries.Add(LE);
    end;
    Result := LEntries.ToArray;
  finally
    LSeen.Free;
    LAllPks.Free;
    LEntries.Free;
  end;
end;

class procedure TExcelMerge.CountByKind(const AEntries: TArray<TMergeEntry>; out AInserts, AUpdates, ADeletes, AConflicts: Integer);
begin
  AInserts := 0;
  AUpdates := 0;
  ADeletes := 0;
  AConflicts := 0;
  for var LE in AEntries do
  begin
    case LE.Kind of
      mrkExcelAdded:
        Inc(AInserts);
      mrkExcelChanged:
        Inc(AUpdates);
      mrkExcelDeleted:
        Inc(ADeletes);
      mrkBothChanged:
        Inc(AConflicts);
    end;
  end;
end;

class function TExcelMerge.ApplyToDB(AProvider: IDatabaseProvider;
  const ATableName, APKColumn: string;
  const AColumns: TArray<string>;
  const AEntries: TArray<TMergeEntry>;
  out AAffected: Integer): Boolean;
var
  LConn: IDatabaseConnection;
  LDialect: ISQLDialect;
  LSB: TStringBuilder;
  LResolved: TMergeRow;
  { 데이터베이스에 있는 실제 이름 — 행(TMergeRow)의 키는 받은 이름 그대로다 }
  LTable, LPKName: string;
  LColumns: TArray<string>;

  { 주의: QueryResult 는 실패를 예외로 알리지 않는다 — 넘기면 넣지 못한 행이 적용한 것으로 세어진다. }
  procedure Perform(const AParams: TArray<TParamValue>);
  begin
    var LResult := LConn.QueryResult(LSB.ToString, AParams);
    try
      if not LResult.Success then
        raise Exception.Create(LResult.ErrorMessage);
    finally
      LResult.Free;
    end;
  end;

  function DoInsert(ASrc: TMergeRow): Boolean;
  var
    LParams: TArray<TParamValue>;
  begin
    Result := False;
    if ASrc = nil then
      Exit;

    LSB.Clear;
    LSB
      .Append('INSERT INTO ')
      .Append(LTable)
      .Append(' (');

    for var I := 0 to High(AColumns) do
    begin
      if I > 0 then
        LSB.Append(', ');

      LSB.Append(LDialect.QuoteIdentifier(LColumns[I]));
    end;

    LSB.Append(') VALUES (');
    SetLength(LParams, Length(AColumns));
    for var I := 0 to High(AColumns) do
    begin
      if I > 0 then
        LSB.Append(', ');

      LSB.Append(':p').Append(I);
      if ASrc.ContainsKey(AColumns[I]) then
        LParams[I] := TParamValue.FromText('p' + IntToStr(I), ASrc[AColumns[I]])
      else
        LParams[I] := TParamValue.FromNull('p' + IntToStr(I));
    end;

    LSB.Append(')');
    Perform(LParams);
    Result := True;
  end;

  { 주의: SET 에는 해결된 행에 <b>있는</b> 컬럼만 넣는다 — 없는 컬럼을 NULL 로 묶으면 manual 해결(사용자가 고친
    컬럼만 든 행)이나 DB 보다 컬럼이 적은 시트에서 나머지 컬럼이 모두 지워진다. 남는 컬럼이 없으면 문을 내지 않는다. }
  function DoUpdate(ASrc: TMergeRow; const APK: string): Boolean;
  var
    LParams: TArray<TParamValue>;
  begin
    Result := False;
    if ASrc = nil then
      Exit;

    LSB.Clear;
    LSB
      .Append('UPDATE ')
      .Append(LTable)
      .Append(' SET ');

    var LP := 0;
    SetLength(LParams, Length(AColumns) + 1);
    for var I := 0 to High(AColumns) do
    begin
      if SameText(AColumns[I], APKColumn) or not ASrc.ContainsKey(AColumns[I]) then
        Continue;

      if LP > 0 then
        LSB.Append(', ');

      LSB
        .Append(LDialect.QuoteIdentifier(LColumns[I]))
        .Append(' = :p')
        .Append(LP);

      LParams[LP] := TParamValue.FromText('p' + IntToStr(LP), ASrc[AColumns[I]]);
      Inc(LP);
    end;

    if LP = 0 then
      Exit;

    LSB
      .Append(' WHERE ')
      .Append(LDialect.QuoteIdentifier(LPKName))
      .Append(' = :pk');

    LParams[LP] := TParamValue.FromText('pk', APK);
    SetLength(LParams, LP + 1);
    Perform(LParams);
    Result := True;
  end;

  procedure DoDelete(const APK: string);
  var
    LParams: TArray<TParamValue>;
  begin
    LSB.Clear;
    LSB
      .Append('DELETE FROM ')
      .Append(LTable)
      .Append(' WHERE ')
      .Append(LDialect.QuoteIdentifier(LPKName))
      .Append(' = :pk');

    SetLength(LParams, 1);
    LParams[0] := TParamValue.FromText('pk', APK);
    Perform(LParams);
  end;

  function ResolveRow(const E: TMergeEntry): TMergeRow;
  begin
    case E.Kind of
      mrkExcelAdded:
        Result := E.ExcelRow;
      mrkExcelChanged:
        Result := E.ExcelRow;
      mrkBothChanged:
        begin
          if SameText(E.Resolution, 'excel') then
            Result := E.ExcelRow
          else
          if SameText(E.Resolution, 'db') then
            Result := E.DbRow
          else
          if SameText(E.Resolution, 'manual') then
            Result := E.ManualRow
          else
            Result := nil;
        end;
    else
      Result := nil;
    end;
  end;

begin
  Result := False;
  AAffected := 0;
  if AProvider = nil then
    Exit;

  LConn := AProvider.Connection;
  LDialect := AProvider.Dialect;
  if (LConn = nil) or (LDialect = nil) then
    Exit;

  var LParts := TActualNames.Locate(AProvider, ATableName);
  LTable := TActualNames.Reference(LDialect, LParts);
  LColumns := TActualNames.ColumnsAmong(AProvider, TActualNames.KnownColumns(AProvider, LParts), AColumns + [APKColumn]);
  LPKName := LColumns[High(LColumns)];

  LSB := TStringBuilder.Create;
  try
    { 트랜잭션으로 entry 루프 전체를 감싼다 — 중간 실패 시 부분 적용 방지.
      Data.Excel.SyncRunner.Run 의 검증된 패턴을 그대로 따른다. }
    LConn.BeginTransaction;
    try
      for var E in AEntries do
      begin
        case E.Kind of
          mrkExcelAdded:
            if DoInsert(E.ExcelRow) then
              Inc(AAffected);
          mrkExcelChanged:
            if DoUpdate(E.ExcelRow, E.PKValue) then
              Inc(AAffected);
          mrkExcelDeleted:
            begin
              DoDelete(E.PKValue);
              Inc(AAffected);
            end;
          mrkBothChanged:
            begin
              { 'excel' 로 푼 삭제-변경 충돌(Excel 이 지움) → DB 에서도 지운다. }
              if SameText(E.Resolution, 'excel') and (E.ExcelRow = nil) then
              begin
                DoDelete(E.PKValue);
                Inc(AAffected);
                Continue;
              end;

              LResolved := ResolveRow(E);
              if LResolved = nil then
                Continue;  // 미해결 충돌 — skip

              { DB 쪽이 지운 행을 되살리는 해결이면 INSERT, 아니면 UPDATE. }
              if E.DbRow = nil then
              begin
                if DoInsert(LResolved) then
                  Inc(AAffected);
              end
              else
              if DoUpdate(LResolved, E.PKValue) then
                Inc(AAffected);
            end;
        end;
      end;

      LConn.Commit;
    except
      { cleanup: rollback 자체가 실패해도(이미 닫힌 트랜잭션 등) 원래 예외를 전파한다. }
      try
        LConn.Rollback;
      except
      end;

      raise;
    end;

    Result := True;
  finally
    LSB.Free;
  end;
end;

{$ENDREGION}

end.
