unit Vcl.GridChangeTracker;

// TGrid 의 편집 변경 추적기.
// Vcl.Grid.pas 비대화 완화를 위해 분리 — 그리드를 전혀 참조하지 않는 자기완결 클래스라
// 단방향 분리(Vcl.Grid interface → 본 유닛)로 순환 참조가 없다.

interface

{$REGION 'uses'}
uses
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>행 상태 (편집 추적)</summary>
  TGridRowState = (
    rsNormal,
    rsInserted,
    rsDeleted
  );

  /// <summary>변경된 셀 정보</summary>
  TCellChange = record
    Col: Integer;
    Row: Integer;
    OldValue: string;
    NewValue: string;
  end;

/// <summary>열 하나를 <c>AFromIndex</c> 에서 <c>AToIndex</c> 로 옮길 때, 옮기기 전 번호가 <c>ACol</c> 인 열이 받는 새 번호.</summary>
/// <remarks>옮긴 열은 목적지로 가고, 그 사이에 있던 열들은 한 칸씩 밀린다. 그 밖의 열은 그대로다.</remarks>
/// <param name="ACol">옮기기 전의 열 번호.</param>
/// <param name="AFromIndex">옮긴 열의 원래 자리.</param>
/// <param name="AToIndex">옮긴 열의 새 자리.</param>
/// <returns>옮긴 뒤의 열 번호.</returns>
function MovedColumnIndex(ACol, AFromIndex, AToIndex: Integer): Integer;

type

  /// <summary>
  ///   변경 추적기. 편집 모드에서 셀/행 변경 이력을 관리합니다.
  /// </summary>
  TChangeTracker = class
  private
    FChanges: TDictionary<Int64, TCellChange>;
    FModifiedRows: TDictionary<Integer, Integer>;
    FRowStates: TDictionary<Integer, TGridRowState>;

    function CellKey(ACol, ARow: Integer): Int64;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   셀 값 변경을 추적합니다. OldValue = NewValue이면 변경 항목을 제거합니다.
    /// </summary>
    procedure TrackCellChange(ACol, ARow: Integer; const AOldValue, ANewValue: string);
    /// <summary>
    ///   칸이 바뀌었음을 <b>글이 같아도</b> 적는다. 칸에 보이는 글이 내용을 다 담지 못하는 값(첨부)에 쓴다 —
    ///   「(BLOB 3 bytes)」 는 내용이 달라져도 그대로다.
    /// </summary>
    /// <param name="ACol">열 번호.</param>
    /// <param name="ARow">데이터 행 번호.</param>
    /// <param name="AOldValue">바뀌기 전에 칸에 보이던 글.</param>
    /// <param name="ANewValue">바뀐 뒤에 칸에 보이는 글.</param>
    procedure TrackCellTouched(ACol, ARow: Integer; const AOldValue, ANewValue: string);
    /// <summary>지정한 행의 상태를 삽입(rsInserted)으로 기록한다.</summary>
    procedure TrackRowInserted(ARow: Integer);
    /// <summary>지정한 행의 상태를 삭제(rsDeleted)로 기록한다.</summary>
    procedure TrackRowDeleted(ARow: Integer);
    /// <summary>지정한 셀의 변경 기록이 있으면 AChange에 담고 True를 반환한다.</summary>
    function  GetCellChange(ACol, ARow: Integer; out AChange: TCellChange): Boolean;
    /// <summary>지정한 행의 삽입 또는 삭제 상태를 반환하며, 기록이 없으면 rsNormal을 반환한다.</summary>
    function  GetRowState(ARow: Integer): TGridRowState;
    /// <summary>셀 값 변경이나 행 삽입·삭제 기록이 하나라도 있으면 True를 반환한다.</summary>
    function  HasChanges: Boolean;
    /// <summary>지정한 셀에 값 변경 기록이 있으면 True를 반환한다.</summary>
    function  IsCellModified(ACol, ARow: Integer): Boolean;
    /// <summary>지정한 행에 값 변경이 기록된 셀이 하나라도 있으면 True를 반환한다.</summary>
    function  IsRowModified(ARow: Integer): Boolean;
    /// <summary>기록된 모든 셀 값 변경을 배열로 반환한다.</summary>
    function  GetAllChanges: TArray<TCellChange>;
    /// <summary>삭제 상태로 기록된 행 번호를 오름차순 배열로 반환한다.</summary>
    function  GetDeletedRows: TArray<Integer>;
    /// <summary>삽입 상태로 기록된 행 번호를 오름차순 배열로 반환한다.</summary>
    function  GetInsertedRows: TArray<Integer>;
    /// <summary>지정한 셀의 변경 기록을 지우고 해당 행의 수정 셀 수를 갱신한다. 셀 값은 호출자가 복원한다.</summary>
    procedure RevertCell(ACol, ARow: Integer);
    /// <summary>AFromRow 이상의 행 키(FChanges/FRowStates/FModifiedRows)를 ADelta 만큼 이동합니다(행 삽입/삭제 시프트).</summary>
    procedure ShiftRows(AFromRow, ADelta: Integer);
    /// <summary>열이 옮겨졌을 때 셀 변경의 열 번호를 따라 옮긴다.</summary>
    /// <remarks>주의: 이것을 부르지 않으면 「고친 셀」 표시와 저장할 변경 목록이 옛 자리의 다른 열을 가리킨다.</remarks>
    /// <param name="AFromIndex">옮긴 열의 원래 자리.</param>
    /// <param name="AToIndex">옮긴 열의 새 자리.</param>
    procedure MoveColumn(AFromIndex, AToIndex: Integer);
    /// <summary>열 하나가 지워질 때, 그 열의 변경을 버리고 뒤 열의 변경을 한 칸 당겨 적는다.</summary>
    /// <param name="ACol">지워지는 열.</param>
    /// <remarks>주의: 당겨 적지 않으면 「고친 셀」 표시가 옆 열에 붙어, 저장할 때 다른 컬럼으로 변경이 나간다.</remarks>
    procedure RemoveColumn(ACol: Integer);
    /// <summary>행 하나가 다른 자리로 갈 때, 행 번호로 적어 둔 변경·행 상태를 새 번호로 옮겨 적는다.</summary>
    /// <param name="AFromRow">옮기기 전 번호.</param>
    /// <param name="AToRow">옮긴 뒤 번호.</param>
    /// <remarks>주의: 옮겨 적지 않으면 「고친 행·새 행·지운 행」 표시가 다른 행에 붙어, 저장할 때 엉뚱한 행의 변경이 나간다.</remarks>
    procedure MoveRow(AFromRow, AToRow: Integer);
    /// <summary>ARow 행의 모든 추적 항목(셀변경/상태/수정카운트)을 제거합니다(행 물리 삭제 시).</summary>
    procedure DropRow(ARow: Integer);
    /// <summary>
    ///   여러 행을 한 번에 물리 삭제한 것처럼 반영합니다 — 그 행들의 항목을 지우고, 나머지 행 키를
    ///   그 아래에서 지워진 행 수만큼 당깁니다. 큰 행부터 <see cref="DropRow"/> +
    ///   <see cref="ShiftRows"/>(행+1, -1) 을 반복한 결과와 같지만 딕셔너리를 한 번씩만 다시 짓습니다.
    /// </summary>
    /// <param name="ASortedRows">오름차순·중복 없는 행 번호</param>
    procedure DropRows(const ASortedRows: TArray<Integer>);
    /// <summary>
    ///   여러 행을 한 번에 끼운 것처럼 반영합니다 — 기존 행 키를 그 앞에 끼워진 행 수만큼 밉니다.
    ///   작은 위치부터 <see cref="ShiftRows"/>(위치, 1) 을 반복한 결과와 같지만 딕셔너리를 한 번씩만 다시 짓습니다.
    /// </summary>
    /// <param name="ASortedRows">끼운 뒤의 행 번호. 오름차순·중복 없음.</param>
    procedure InsertRows(const ASortedRows: TArray<Integer>);
    /// <summary>AFromRow 이상 모든 행의 추적 항목을 1회 순회로 제거합니다(행 대량 축소 시).</summary>
    procedure DropRowsFrom(AFromRow: Integer);
    /// <summary>ARow 의 행 상태(rsInserted/rsDeleted)만 제거합니다(행 삭제 취소 등).</summary>
    procedure ClearRowState(ARow: Integer);
    /// <summary>모든 셀 변경 기록, 행별 수정 셀 수, 행 삽입·삭제 상태를 지운다.</summary>
    procedure Clear;
  end;

implementation

constructor TChangeTracker.Create;
begin
  inherited;

  FChanges := TDictionary<Int64, TCellChange>.Create;
  FModifiedRows := TDictionary<Integer, Integer>.Create;
  FRowStates := TDictionary<Integer, TGridRowState>.Create;
end;

destructor TChangeTracker.Destroy;
begin
  FChanges.Free;
  FModifiedRows.Free;
  FRowStates.Free;

  inherited;
end;

function MovedColumnIndex(ACol, AFromIndex, AToIndex: Integer): Integer;
begin
  if ACol = AFromIndex then
    Result := AToIndex
  else
  if (AFromIndex < AToIndex) and (ACol > AFromIndex) and (ACol <= AToIndex) then
    Result := ACol - 1
  else
  if (AFromIndex > AToIndex) and (ACol >= AToIndex) and (ACol < AFromIndex) then
    Result := ACol + 1
  else
    Result := ACol;
end;

procedure TChangeTracker.MoveRow(AFromRow, AToRow: Integer);
begin
  if AFromRow = AToRow then
  begin
    Exit;
  end;

  // 번호의 이동 규칙은 열을 옮길 때와 같다(옮긴 것은 목적지로, 사이에 있던 것은 한 칸씩 밀린다).
  if FChanges.Count > 0 then
  begin
    var LAll := FChanges.Values.ToArray;
    FChanges.Clear;
    for var LChange in LAll do
    begin
      var LMoved := LChange;
      LMoved.Row := MovedColumnIndex(LChange.Row, AFromRow, AToRow);
      FChanges.AddOrSetValue(CellKey(LMoved.Col, LMoved.Row), LMoved);
    end;
  end;

  if FRowStates.Count > 0 then
  begin
    var LStates := FRowStates.ToArray;
    FRowStates.Clear;
    for var LPair in LStates do
    begin
      FRowStates.AddOrSetValue(MovedColumnIndex(LPair.Key, AFromRow, AToRow), LPair.Value);
    end;
  end;

  if FModifiedRows.Count > 0 then
  begin
    var LModified := FModifiedRows.ToArray;
    FModifiedRows.Clear;
    for var LPair in LModified do
    begin
      FModifiedRows.AddOrSetValue(MovedColumnIndex(LPair.Key, AFromRow, AToRow), LPair.Value);
    end;
  end;
end;

procedure TChangeTracker.RemoveColumn(ACol: Integer);
begin
  if FChanges.Count = 0 then
  begin
    Exit;
  end;

  var LAll := FChanges.Values.ToArray;

  // 지워지는 열의 변경은 버린다(행의 수정 개수도 함께 줄인다).
  for var LChange in LAll do
  begin
    if LChange.Col = ACol then
    begin
      RevertCell(LChange.Col, LChange.Row);
    end;
  end;

  // 뒤 열의 변경은 한 칸 당긴다 — 열쇠가 (행, 열)이라 꺼내서 다시 넣는다.
  LAll := FChanges.Values.ToArray;
  FChanges.Clear;
  for var LChange in LAll do
  begin
    var LMoved := LChange;
    if LMoved.Col > ACol then
    begin
      Dec(LMoved.Col);
    end;

    FChanges.AddOrSetValue(CellKey(LMoved.Col, LMoved.Row), LMoved);
  end;
end;

procedure TChangeTracker.MoveColumn(AFromIndex, AToIndex: Integer);
begin
  if (AFromIndex = AToIndex) or (FChanges.Count = 0) then
  begin
    Exit;
  end;

  // 열쇠가 (행, 열)이라 제자리에서 고칠 수 없다 — 꺼내서 새 열쇠로 다시 넣는다.
  var LAll := FChanges.Values.ToArray;
  FChanges.Clear;
  for var LChange in LAll do
  begin
    var LMoved := LChange;
    LMoved.Col := MovedColumnIndex(LChange.Col, AFromIndex, AToIndex);
    FChanges.AddOrSetValue(CellKey(LMoved.Col, LMoved.Row), LMoved);
  end;
end;

function TChangeTracker.CellKey(ACol, ARow: Integer): Int64;
begin
  Result := (Int64(ARow) shl 32) or Int64(Cardinal(ACol));
end;

procedure TChangeTracker.Clear;
begin
  FChanges.Clear;
  FModifiedRows.Clear;
  FRowStates.Clear;
end;

function TChangeTracker.GetAllChanges: TArray<TCellChange>;
begin
  Result := FChanges.Values.ToArray;
end;

function TChangeTracker.GetCellChange(ACol, ARow: Integer; out AChange: TCellChange): Boolean;
begin
  Result := FChanges.TryGetValue(CellKey(ACol, ARow), AChange);
end;

function TChangeTracker.GetDeletedRows: TArray<Integer>;
begin
  var LList := TList<Integer>.Create;
  try
    for var LPair in FRowStates do
    begin
      if LPair.Value = rsDeleted then
        LList.Add(LPair.Key);
    end;

    LList.Sort;
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TChangeTracker.GetInsertedRows: TArray<Integer>;
begin
  var LList := TList<Integer>.Create;
  try
    for var LPair in FRowStates do
    begin
      if LPair.Value = rsInserted then
        LList.Add(LPair.Key);
    end;

    LList.Sort;
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TChangeTracker.GetRowState(ARow: Integer): TGridRowState;
begin
  if not FRowStates.TryGetValue(ARow, Result) then
    Result := rsNormal;
end;

function TChangeTracker.HasChanges: Boolean;
begin
  Result := (FChanges.Count > 0) or (FRowStates.Count > 0);
end;

function TChangeTracker.IsCellModified(ACol, ARow: Integer): Boolean;
begin
  Result := FChanges.ContainsKey(CellKey(ACol, ARow));
end;

function TChangeTracker.IsRowModified(ARow: Integer): Boolean;
begin
  Result := FModifiedRows.ContainsKey(ARow);
end;

procedure TChangeTracker.RevertCell(ACol, ARow: Integer);
begin
  if FChanges.ContainsKey(CellKey(ACol, ARow)) then
  begin
    FChanges.Remove(CellKey(ACol, ARow));
    var LCnt := 0;
    FModifiedRows.TryGetValue(ARow, LCnt);
    Dec(LCnt);
    if LCnt <= 0 then
      FModifiedRows.Remove(ARow)
    else
      FModifiedRows[ARow] := LCnt;
  end;
end;

procedure TChangeTracker.ShiftRows(AFromRow, ADelta: Integer);
begin
  if ADelta = 0 then
    Exit;

  { FChanges — Row >= AFromRow 인 셀변경의 Row 를 ADelta 이동하며 재키잉.
    단조 시프트라 키 충돌 없음(삭제 방향은 호출 전 DropRow 로 대상 행을 비워 충돌 방지). }
  var LNewChanges := TDictionary<Int64, TCellChange>.Create;
  try
    for var LPair in FChanges do
    begin
      var LChange := LPair.Value;
      if LChange.Row >= AFromRow then
        LChange.Row := LChange.Row + ADelta;

      LNewChanges.AddOrSetValue(CellKey(LChange.Col, LChange.Row), LChange);
    end;

    FChanges.Free;
    FChanges := LNewChanges;
  except
    LNewChanges.Free;
    raise;
  end;

  { FRowStates }
  var LNewStates := TDictionary<Integer, TGridRowState>.Create;
  try
    for var LPair in FRowStates do
    begin
      if LPair.Key >= AFromRow then
        LNewStates.AddOrSetValue(LPair.Key + ADelta, LPair.Value)
      else
        LNewStates.AddOrSetValue(LPair.Key, LPair.Value);
    end;

    FRowStates.Free;
    FRowStates := LNewStates;
  except
    LNewStates.Free;
    raise;
  end;

  { FModifiedRows — 기존 InsertEditableRow 인라인 시프트가 놓쳤던 딕셔너리(H2). }
  var LNewMod := TDictionary<Integer, Integer>.Create;
  try
    for var LPair in FModifiedRows do
    begin
      if LPair.Key >= AFromRow then
        LNewMod.AddOrSetValue(LPair.Key + ADelta, LPair.Value)
      else
        LNewMod.AddOrSetValue(LPair.Key, LPair.Value);
    end;

    FModifiedRows.Free;
    FModifiedRows := LNewMod;
  except
    LNewMod.Free;
    raise;
  end;
end;

procedure TChangeTracker.DropRow(ARow: Integer);
begin
  { 해당 행의 셀변경 전부 제거 후 상태·수정카운트 제거. }
  var LKeys := TList<Int64>.Create;
  try
    for var LPair in FChanges do
    begin
      if LPair.Value.Row = ARow then
        LKeys.Add(LPair.Key);
    end;

    for var LKey in LKeys do
      FChanges.Remove(LKey);
  finally
    LKeys.Free;
  end;

  FRowStates.Remove(ARow);
  FModifiedRows.Remove(ARow);
end;

procedure TChangeTracker.DropRows(const ASortedRows: TArray<Integer>);

  // 지워지면 -1, 아니면 새 행 번호. 아래쪽 삭제 수는 이진 탐색으로 센다.
  function NewRow(ARow: Integer): Integer;
  begin
    var LLo := 0;
    var LHi := Length(ASortedRows);
    while LLo < LHi do
    begin
      var LMid := (LLo + LHi) div 2;
      if ASortedRows[LMid] < ARow then
      begin
        LLo := LMid + 1;
      end
      else
      begin
        LHi := LMid;
      end;
    end;

    if (LLo < Length(ASortedRows)) and (ASortedRows[LLo] = ARow) then
    begin
      Exit(-1);
    end;

    Result := ARow - LLo;
  end;

begin
  if Length(ASortedRows) = 0 then
  begin
    Exit;
  end;

  var LNewChanges := TDictionary<Int64, TCellChange>.Create;
  try
    for var LPair in FChanges do
    begin
      var LChange := LPair.Value;
      var LRow := NewRow(LChange.Row);
      if LRow < 0 then
      begin
        Continue;
      end;

      LChange.Row := LRow;
      LNewChanges.AddOrSetValue(CellKey(LChange.Col, LChange.Row), LChange);
    end;

    FChanges.Free;
    FChanges := LNewChanges;
  except
    LNewChanges.Free;
    raise;
  end;

  var LNewStates := TDictionary<Integer, TGridRowState>.Create;
  try
    for var LPair in FRowStates do
    begin
      var LRow := NewRow(LPair.Key);
      if LRow >= 0 then
      begin
        LNewStates.AddOrSetValue(LRow, LPair.Value);
      end;
    end;

    FRowStates.Free;
    FRowStates := LNewStates;
  except
    LNewStates.Free;
    raise;
  end;

  var LNewMod := TDictionary<Integer, Integer>.Create;
  try
    for var LPair in FModifiedRows do
    begin
      var LRow := NewRow(LPair.Key);
      if LRow >= 0 then
      begin
        LNewMod.AddOrSetValue(LRow, LPair.Value);
      end;
    end;

    FModifiedRows.Free;
    FModifiedRows := LNewMod;
  except
    LNewMod.Free;
    raise;
  end;
end;

procedure TChangeTracker.InsertRows(const ASortedRows: TArray<Integer>);

  // 옛 행 번호 → 새 번호. i 번째 삽입 앞에 있던 옛 행 수(ASortedRows[i] - i)가 ARow 이하인 삽입 수만큼 민다.
  function NewRow(ARow: Integer): Integer;
  begin
    var LLo := 0;
    var LHi := Length(ASortedRows);
    while LLo < LHi do
    begin
      var LMid := (LLo + LHi) div 2;
      if ASortedRows[LMid] - LMid <= ARow then
      begin
        LLo := LMid + 1;
      end
      else
      begin
        LHi := LMid;
      end;
    end;

    Result := ARow + LLo;
  end;

begin
  if (Length(ASortedRows) = 0) or (not HasChanges) then
  begin
    Exit;
  end;

  var LNewChanges := TDictionary<Int64, TCellChange>.Create;
  try
    for var LPair in FChanges do
    begin
      var LChange := LPair.Value;
      LChange.Row := NewRow(LChange.Row);
      LNewChanges.AddOrSetValue(CellKey(LChange.Col, LChange.Row), LChange);
    end;

    FChanges.Free;
    FChanges := LNewChanges;
  except
    LNewChanges.Free;
    raise;
  end;

  var LNewStates := TDictionary<Integer, TGridRowState>.Create;
  try
    for var LPair in FRowStates do
    begin
      LNewStates.AddOrSetValue(NewRow(LPair.Key), LPair.Value);
    end;

    FRowStates.Free;
    FRowStates := LNewStates;
  except
    LNewStates.Free;
    raise;
  end;

  var LNewMod := TDictionary<Integer, Integer>.Create;
  try
    for var LPair in FModifiedRows do
    begin
      LNewMod.AddOrSetValue(NewRow(LPair.Key), LPair.Value);
    end;

    FModifiedRows.Free;
    FModifiedRows := LNewMod;
  except
    LNewMod.Free;
    raise;
  end;
end;

procedure TChangeTracker.DropRowsFrom(AFromRow: Integer);
begin
  { AFromRow 이상 행의 셀변경/상태/수정카운트를 각 딕셔너리 1회 순회로 제거(대량 축소 O(n) 유지). }
  var LKeys := TList<Int64>.Create;
  try
    for var LPair in FChanges do
    begin
      if LPair.Value.Row >= AFromRow then
        LKeys.Add(LPair.Key);
    end;

    for var LKey in LKeys do
      FChanges.Remove(LKey);
  finally
    LKeys.Free;
  end;

  var LRows := TList<Integer>.Create;
  try
    for var LPair in FRowStates do
    begin
      if LPair.Key >= AFromRow then
        LRows.Add(LPair.Key);
    end;

    for var LR in LRows do
      FRowStates.Remove(LR);
  finally
    LRows.Free;
  end;

  var LMods := TList<Integer>.Create;
  try
    for var LPair in FModifiedRows do
    begin
      if LPair.Key >= AFromRow then
        LMods.Add(LPair.Key);
    end;

    for var LM in LMods do
      FModifiedRows.Remove(LM);
  finally
    LMods.Free;
  end;
end;

procedure TChangeTracker.ClearRowState(ARow: Integer);
begin
  FRowStates.Remove(ARow);
end;

procedure TChangeTracker.TrackCellChange(ACol, ARow: Integer; const AOldValue, ANewValue: string);
var
  LKey: Int64;
  LChange: TCellChange;
  LExisting: TCellChange;
begin
  LKey := CellKey(ACol, ARow);

  { 기존 변경이 있으면 OldValue 보존 }
  if FChanges.TryGetValue(LKey, LExisting) then
  begin
    { 원래 값으로 되돌아갔으면 변경 항목 제거 }
    if LExisting.OldValue = ANewValue then
    begin
      FChanges.Remove(LKey);
      var LCnt := 0;
      if FModifiedRows.TryGetValue(ARow, LCnt) then
      begin
        Dec(LCnt);
        if LCnt <= 0 then
          FModifiedRows.Remove(ARow)
        else
          FModifiedRows[ARow] := LCnt;
      end;
      Exit;
    end;

    LChange.Col := ACol;
    LChange.Row := ARow;
    LChange.OldValue := LExisting.OldValue;
    LChange.NewValue := ANewValue;
    FChanges[LKey] := LChange;
  end
  else
  begin
    { 동일 값이면 추적하지 않음 }
    if AOldValue = ANewValue then
      Exit;

    LChange.Col := ACol;
    LChange.Row := ARow;
    LChange.OldValue := AOldValue;
    LChange.NewValue := ANewValue;
    FChanges.Add(LKey, LChange);
    var LPrev := 0;
    FModifiedRows.TryGetValue(ARow, LPrev);
    FModifiedRows.AddOrSetValue(ARow, LPrev + 1);
  end;
end;

procedure TChangeTracker.TrackCellTouched(ACol, ARow: Integer; const AOldValue, ANewValue: string);
begin
  var LKey := CellKey(ACol, ARow);
  var LChange: TCellChange;

  // 이미 적힌 변경이면 처음의 옛 값을 지키고 새 값만 바꾼다. 「원래대로 돌아갔다」는 판정은 하지 않는다.
  if FChanges.TryGetValue(LKey, LChange) then
  begin
    LChange.NewValue := ANewValue;
    FChanges[LKey] := LChange;

    Exit;
  end;

  LChange.Col := ACol;
  LChange.Row := ARow;
  LChange.OldValue := AOldValue;
  LChange.NewValue := ANewValue;
  FChanges.Add(LKey, LChange);

  var LPrev := 0;
  FModifiedRows.TryGetValue(ARow, LPrev);
  FModifiedRows.AddOrSetValue(ARow, LPrev + 1);
end;

procedure TChangeTracker.TrackRowDeleted(ARow: Integer);
begin
  FRowStates.AddOrSetValue(ARow, rsDeleted);
end;

procedure TChangeTracker.TrackRowInserted(ARow: Integer);
begin
  FRowStates.AddOrSetValue(ARow, rsInserted);
end;

end.
