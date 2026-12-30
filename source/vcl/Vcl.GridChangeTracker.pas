unit Vcl.GridChangeTracker;

// Edit change tracker of TGrid.
// Split out to relieve bloat of Vcl.Grid.pas - a self-contained class that does not reference the grid at all, so
// with a one way split (Vcl.Grid interface to this unit) there is no circular reference.

interface

{$REGION 'uses'}
uses
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>Row state (edit tracking)</summary>
  TGridRowState = (
    rsNormal,
    rsInserted,
    rsDeleted
  );

  /// <summary>Information of a changed cell</summary>
  TCellChange = record
    Col: Integer;
    Row: Integer;
    OldValue: string;
    NewValue: string;
  end;

/// <summary>When one column moves from <c>AFromIndex</c> to <c>AToIndex</c>, the new number the column whose number
/// before the move was <c>ACol</c> gets.</summary>
/// <remarks>The moved column goes to the destination, and the columns in between shift by one. Other columns stay.</remarks>
/// <param name="ACol">Column number before the move.</param>
/// <param name="AFromIndex">Original place of the moved column.</param>
/// <param name="AToIndex">New place of the moved column.</param>
/// <returns>Column number after the move.</returns>
function MovedColumnIndex(ACol, AFromIndex, AToIndex: Integer): Integer;

type

  /// <summary>
  ///   Change tracker. Manages the cell and row change history in edit mode.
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
    ///   Tracks a cell value change. Removes the change entry if OldValue = NewValue.
    /// </summary>
    procedure TrackCellChange(ACol, ARow: Integer; const AOldValue, ANewValue: string);
    /// <summary>
    ///   Records that a cell changed even if the text is the same. Used for values whose cell text does not hold all
    ///   the content (attachments) - "(BLOB 3 bytes)" stays the same even when the content differs.
    /// </summary>
    /// <param name="ACol">Column number.</param>
    /// <param name="ARow">Data row number.</param>
    /// <param name="AOldValue">Text shown in the cell before the change.</param>
    /// <param name="ANewValue">Text shown in the cell after the change.</param>
    procedure TrackCellTouched(ACol, ARow: Integer; const AOldValue, ANewValue: string);
    /// <summary>Records the state of the specified row as inserted (rsInserted).</summary>
    procedure TrackRowInserted(ARow: Integer);
    /// <summary>Records the state of the specified row as deleted (rsDeleted).</summary>
    procedure TrackRowDeleted(ARow: Integer);
    /// <summary>If there is a change record of the specified cell, puts it in AChange and returns True.</summary>
    function  GetCellChange(ACol, ARow: Integer; out AChange: TCellChange): Boolean;
    /// <summary>Returns the inserted or deleted state of the specified row, rsNormal if there is no record.</summary>
    function  GetRowState(ARow: Integer): TGridRowState;
    /// <summary>Returns True if there is any cell value change or row insert/delete record.</summary>
    function  HasChanges: Boolean;
    /// <summary>Returns True if the specified cell has a value change record.</summary>
    function  IsCellModified(ACol, ARow: Integer): Boolean;
    /// <summary>Returns True if the specified row has at least one cell with a recorded value change.</summary>
    function  IsRowModified(ARow: Integer): Boolean;
    /// <summary>Returns all recorded cell value changes as an array.</summary>
    function  GetAllChanges: TArray<TCellChange>;
    /// <summary>Returns the row numbers recorded as deleted in an ascending array.</summary>
    function  GetDeletedRows: TArray<Integer>;
    /// <summary>Returns the row numbers recorded as inserted in an ascending array.</summary>
    function  GetInsertedRows: TArray<Integer>;
    /// <summary>Clears the change record of the specified cell and updates that row's modified cell count. The caller
/// restores the cell value.</summary>
    procedure RevertCell(ACol, ARow: Integer);
    /// <summary>Moves row keys (FChanges/FRowStates/FModifiedRows) at or above AFromRow by ADelta (row insert/delete
/// shift).</summary>
    procedure ShiftRows(AFromRow, ADelta: Integer);
    /// <summary>When a column has moved, moves the column numbers of cell changes along.</summary>
    /// <remarks>Warning: without calling this, the "edited cell" marks and the change list to save point to a different
    ///   column at the old place.</remarks>
    /// <param name="AFromIndex">Original place of the moved column.</param>
    /// <param name="AToIndex">New place of the moved column.</param>
    procedure MoveColumn(AFromIndex, AToIndex: Integer);
    /// <summary>When a column is deleted, discards that column's changes and rewrites later columns' changes shifted by
/// one.</summary>
    /// <param name="ACol">Column being deleted.</param>
    /// <remarks>Warning: without shifting, "edited cell" marks stick to the neighboring column and on save the change
    ///   goes out to a different column.</remarks>
    procedure RemoveColumn(ACol: Integer);
    /// <summary>When one row goes to another place, rewrites changes and row states recorded by row number to the new
/// numbers.</summary>
    /// <param name="AFromRow">Number before the move.</param>
    /// <param name="AToRow">Number after the move.</param>
    /// <remarks>Warning: without rewriting, "edited row, new row, deleted row" marks stick to other rows and on save
    ///   the wrong row's changes go out.</remarks>
    procedure MoveRow(AFromRow, AToRow: Integer);
    /// <summary>Removes all tracking entries of row ARow (cell changes, state, modified count) (on physical row
/// delete).</summary>
    procedure DropRow(ARow: Integer);
    /// <summary>
    ///   Reflects as if several rows were physically deleted at once - removes those rows' entries and shifts the
    ///   remaining row keys by the number of rows deleted below them. The same result as repeating
    ///   <see cref="DropRow"/> + <see cref="ShiftRows"/>(row+1, -1) from the largest row, but the dictionaries are
    ///   rebuilt only once each.
    /// </summary>
    /// <param name="ASortedRows">Ascending row numbers without duplicates</param>
    procedure DropRows(const ASortedRows: TArray<Integer>);
    /// <summary>
    ///   Reflects as if several rows were inserted at once - pushes existing row keys by the number of rows inserted
    ///   before them. The same result as repeating <see cref="ShiftRows"/>(position, 1) from the smallest position,
    ///   but the dictionaries are rebuilt only once each.
    /// </summary>
    /// <param name="ASortedRows">Row numbers after insertion. Ascending, without duplicates.</param>
    procedure InsertRows(const ASortedRows: TArray<Integer>);
    /// <summary>Removes the tracking entries of all rows at or above AFromRow in one pass (on bulk row shrink).</summary>
    procedure DropRowsFrom(AFromRow: Integer);
    /// <summary>Removes only the row state (rsInserted/rsDeleted) of ARow (cancel row delete and so on).</summary>
    procedure ClearRowState(ARow: Integer);
    /// <summary>Clears all cell change records, per row modified cell counts and row insert/delete states.</summary>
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
