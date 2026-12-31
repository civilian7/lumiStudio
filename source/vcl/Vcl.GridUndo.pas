/// <summary>
///   Grid undo stack. Stacks cell value changes in batches.
/// </summary>
/// <remarks>
///   The batch is the key. Even if one fill changes 200 cells, undo must be one step.
///   Stacking each change would need Ctrl+Z pressed 200 times.
///
///   It is pure logic with no VCL dependency, so it was taken out of <c>Vcl.Grid</c>.
/// </remarks>
unit Vcl.GridUndo;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>Value change of one cell. Holds both before and after values, for undo and redo.</summary>
  TGridCellEdit = record
    Col: Integer;
    Row: Integer;
    OldValue: string;
    NewValue: string;
    /// <summary>A change to a binary cell: undoes <c>OldBlob</c>/<c>NewBlob</c> along with the text.</summary>
    HasBlob: Boolean;
    OldBlob: TBytes;
    NewBlob: TBytes;
  end;

  /// <summary>Cell changes grouped by one operation.</summary>
  TGridUndoBatch = TArray<TGridCellEdit>;

  /// <summary>Kind of operation to undo.</summary>
  /// <remarks>
  ///   Warning: stacking only cell value changes would mean a row deleted by mistake does not come back with
  ///   Ctrl+Z, and worse, an unrelated earlier cell edit gets undone — in a grid with undo that squarely breaks
  ///   user expectation. So row operations are stacked too.
  /// </remarks>
  TGridUndoKind = (
    gukCells,
    gukRowsDeleted,
    gukRowsInserted,
    gukRowMoved,
    { Warning: add new items at the end: if code relies on the ordinals, inserting in the middle silently misaligns it. }
    gukCompound
  );

  /// <summary>Snapshot holding one whole row. Used to revive a deleted row.</summary>
  TGridRowSnapshot = record
    /// <summary>Data row position (not view coordinates).</summary>
    Index: Integer;
    /// <summary>All cell values.</summary>
    Cells: TArray<string>;
    /// <summary>Binary data attached to cells (length 0 if none). Cells are in column order.</summary>
    Blobs: TArray<TBytes>;
    /// <summary>Per-row height (0 means the default height).</summary>
    RowHeight: Integer;
    /// <summary>Position in screen order. -1 if unknown.</summary>
    /// <remarks>
    ///   Warning: with the data position only, a revived row goes to the bottom of the screen — the display
    ///   order list moves separately from data positions. This value is needed to put it back where it was deleted.
    /// </remarks>
    ViewIndex: Integer;
    /// <summary>Whether the change tracker had marked this row as an "inserted row".</summary>
    /// <remarks>
    ///   Warning: if this mark is lost on revival, the row is on screen but the INSERT is missing when saving.
    /// </remarks>
    TrackedInsert: Boolean;
  end;

  /// <summary>
  ///   One operation to undo. Which fields are used depends on the kind.
  /// </summary>
  /// <remarks>
  ///   <c>gukCells</c> uses <c>Cells</c>, row delete and insert use <c>Rows</c>,
  ///   row move uses <c>FromIndex</c>/<c>ToIndex</c>, and <c>gukCompound</c>, which groups several operations into one
  ///   step, uses <c>Steps</c> (held in the order they happened).
  /// </remarks>
  TGridUndoEntry = record
    Kind: TGridUndoKind;
    Cells: TGridUndoBatch;
    Rows: TArray<TGridRowSnapshot>;
    FromIndex: Integer;
    ToIndex: Integer;
    Steps: TArray<TGridUndoEntry>;
  end;

  /// <summary>
  ///   Undo and redo stacks.
  /// </summary>
  /// <remarks>
  ///   Warning: stacking a new batch empties the redo stack. After undoing and making a different edit, the previous
  ///   redo path is no longer valid.
  /// </remarks>
  TGridUndoStack = class
  private
    FUndo: TList<TGridUndoEntry>;
    FRedo: TList<TGridUndoEntry>;
    FLimit: Integer;
    function  GetCanRedo: Boolean;
    function  GetCanUndo: Boolean;
    function  GetUndoCount: Integer;
    procedure SetLimit(AValue: Integer);
    procedure TrimToLimit;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Clears all undo and redo history.</summary>
    procedure Clear;

    /// <summary>When a column has moved, shifts the column numbers in the history and the cell order of row snapshots to follow.</summary>
    /// <remarks>Warning: without calling this, a Ctrl+Z after moving a column writes the value back into a different column at the old position.</remarks>
    /// <param name="AFromIndex">Original position of the moved column.</param>
    /// <param name="AToIndex">New position of the moved column.</param>
    procedure MoveColumn(AFromIndex, AToIndex: Integer);

    /// <summary>Stacks one batch of cell changes. An empty batch is ignored.</summary>
    /// <param name="ABatch">Cell changes to stack.</param>
    procedure Push(const ABatch: TGridUndoBatch); overload;

    /// <summary>Stacks one operation. One with no content is ignored.</summary>
    /// <param name="AEntry">Operation to stack.</param>
    procedure Push(const AEntry: TGridUndoEntry); overload;

    /// <summary>Takes out the most recent operation and moves it to the redo side.</summary>
    /// <param name="AEntry">The operation taken out.</param>
    /// <returns>True if there was something to take out.</returns>
    function PopUndo(out AEntry: TGridUndoEntry): Boolean;

    /// <summary>Takes out the most recently undone operation and returns it to the undo side.</summary>
    /// <param name="AEntry">The operation taken out.</param>
    /// <returns>True if there was something to take out.</returns>
    function PopRedo(out AEntry: TGridUndoEntry): Boolean;

    /// <summary>Whether there is anything left to undo.</summary>
    property CanUndo: Boolean read GetCanUndo;

    /// <summary>Whether there is anything left to redo.</summary>
    property CanRedo: Boolean read GetCanRedo;

    /// <summary>Number of batches stacked.</summary>
    property UndoCount: Integer read GetUndoCount;

    /// <summary>Upper limit of batches kept. When exceeded, the oldest are dropped first. 0 or less means unlimited.</summary>
    property Limit: Integer read FLimit write SetLimit;
  end;

implementation

uses
  Vcl.GridChangeTracker;

/// 조작 하나(묶음이면 안쪽 걸음까지)의 열 번호와 행 스냅숏의 칸 순서를 옮긴다.
function GreaterOf(A, B: Integer): Integer;
begin
  if A > B then
  begin
    Result := A;
  end
  else
  begin
    Result := B;
  end;
end;

procedure MoveEntryColumn(var AEntry: TGridUndoEntry; AFromIndex, AToIndex: Integer);
begin
  for var I := 0 to High(AEntry.Cells) do
  begin
    AEntry.Cells[I].Col := MovedColumnIndex(AEntry.Cells[I].Col, AFromIndex, AToIndex);
  end;

  for var I := 0 to High(AEntry.Rows) do
  begin
    { 스냅숏의 칸은 열 순서대로 놓여 있다 — 옮긴 열의 값을 빼서 새 자리에 끼운다.
      주의: 칸 수가 모자란 스냅숏(열이 늘기 전에 뜬 것)은 그리드처럼 늘린 뒤 옮긴다 — 건너뛰면 열을 끝으로 옮긴 뒤 지운 행을
      되살릴 때 값이 한 칸씩 다른 열에 들어갔다. 두 자리가 다 칸 밖이면 둘 다 빈 값이라 할 일이 없다. }
    var LCount := Length(AEntry.Rows[I].Cells);
    if (LCount > 0) and ((AFromIndex < LCount) or (AToIndex < LCount)) and
      (GreaterOf(AFromIndex, AToIndex) >= LCount) then
    begin
      SetLength(AEntry.Rows[I].Cells, GreaterOf(AFromIndex, AToIndex) + 1);
      LCount := Length(AEntry.Rows[I].Cells);
    end;

    if (AFromIndex < LCount) and (AToIndex < LCount) then
    begin
      var LValue := AEntry.Rows[I].Cells[AFromIndex];
      if AFromIndex < AToIndex then
      begin
        for var J := AFromIndex to AToIndex - 1 do
          AEntry.Rows[I].Cells[J] := AEntry.Rows[I].Cells[J + 1];
      end
      else
      begin
        for var J := AFromIndex downto AToIndex + 1 do
          AEntry.Rows[I].Cells[J] := AEntry.Rows[I].Cells[J - 1];
      end;
      AEntry.Rows[I].Cells[AToIndex] := LValue;
    end;

    var LBlobCount := Length(AEntry.Rows[I].Blobs);
    if (LBlobCount > 0) and ((AFromIndex < LBlobCount) or (AToIndex < LBlobCount)) and
      (GreaterOf(AFromIndex, AToIndex) >= LBlobCount) then
    begin
      SetLength(AEntry.Rows[I].Blobs, GreaterOf(AFromIndex, AToIndex) + 1);
      LBlobCount := Length(AEntry.Rows[I].Blobs);
    end;

    if (AFromIndex < LBlobCount) and (AToIndex < LBlobCount) then
    begin
      var LBlob := AEntry.Rows[I].Blobs[AFromIndex];
      if AFromIndex < AToIndex then
      begin
        for var J := AFromIndex to AToIndex - 1 do
          AEntry.Rows[I].Blobs[J] := AEntry.Rows[I].Blobs[J + 1];
      end
      else
      begin
        for var J := AFromIndex downto AToIndex + 1 do
          AEntry.Rows[I].Blobs[J] := AEntry.Rows[I].Blobs[J - 1];
      end;
      AEntry.Rows[I].Blobs[AToIndex] := LBlob;
    end;
  end;

  for var I := 0 to High(AEntry.Steps) do
  begin
    MoveEntryColumn(AEntry.Steps[I], AFromIndex, AToIndex);
  end;
end;

{$REGION 'TGridUndoStack'}

constructor TGridUndoStack.Create;
begin
  inherited Create;

  FUndo := TList<TGridUndoEntry>.Create;
  FRedo := TList<TGridUndoEntry>.Create;
  FLimit := 100;
end;

destructor TGridUndoStack.Destroy;
begin
  FRedo.Free;
  FUndo.Free;

  inherited Destroy;
end;

procedure TGridUndoStack.Clear;
begin
  FUndo.Clear;
  FRedo.Clear;
end;

procedure TGridUndoStack.MoveColumn(AFromIndex, AToIndex: Integer);

  procedure MoveAll(AList: TList<TGridUndoEntry>);
  begin
    for var I := 0 to AList.Count - 1 do
    begin
      // 주의: 레코드를 꺼내도 그 안의 동적 배열은 목록의 것과 같은 메모리다 — 제자리에서 고치면
      //   다른 사본까지 바뀐다. 배열을 먼저 제 것으로 만든 뒤 고친다.
      var LEntry := AList[I];
      LEntry.Cells := Copy(LEntry.Cells);
      LEntry.Rows := Copy(LEntry.Rows);
      for var R := 0 to High(LEntry.Rows) do
      begin
        LEntry.Rows[R].Cells := Copy(LEntry.Rows[R].Cells);
        LEntry.Rows[R].Blobs := Copy(LEntry.Rows[R].Blobs);
      end;
      LEntry.Steps := Copy(LEntry.Steps);
      MoveEntryColumn(LEntry, AFromIndex, AToIndex);
      AList[I] := LEntry;
    end;
  end;

begin
  if AFromIndex = AToIndex then
  begin
    Exit;
  end;

  MoveAll(FUndo);
  MoveAll(FRedo);
end;

function TGridUndoStack.GetCanRedo: Boolean;
begin
  Result := FRedo.Count > 0;
end;

function TGridUndoStack.GetCanUndo: Boolean;
begin
  Result := FUndo.Count > 0;
end;

function TGridUndoStack.GetUndoCount: Integer;
begin
  Result := FUndo.Count;
end;

function TGridUndoStack.PopRedo(out AEntry: TGridUndoEntry): Boolean;
begin
  if FRedo.Count = 0 then
  begin
    AEntry := Default(TGridUndoEntry);

    Exit(False);
  end;

  AEntry := FRedo[FRedo.Count - 1];
  FRedo.Delete(FRedo.Count - 1);
  FUndo.Add(AEntry);

  Result := True;
end;

function TGridUndoStack.PopUndo(out AEntry: TGridUndoEntry): Boolean;
begin
  if FUndo.Count = 0 then
  begin
    AEntry := Default(TGridUndoEntry);

    Exit(False);
  end;

  AEntry := FUndo[FUndo.Count - 1];
  FUndo.Delete(FUndo.Count - 1);
  FRedo.Add(AEntry);

  Result := True;
end;

procedure TGridUndoStack.Push(const ABatch: TGridUndoBatch);
begin
  var LEntry := Default(TGridUndoEntry);
  LEntry.Kind := gukCells;
  LEntry.Cells := ABatch;
  Push(LEntry);
end;

procedure TGridUndoStack.Push(const AEntry: TGridUndoEntry);
begin
  { 내용이 없는 것은 쌓지 않는다 — 그것까지 쌓으면 Ctrl+Z 가 아무 일도 하지 않는
    빈 걸음을 만든다. }
  case AEntry.Kind of
    gukCells:
      begin
        if Length(AEntry.Cells) = 0 then
        begin
          Exit;
        end;
      end;
    gukRowsDeleted, gukRowsInserted:
      begin
        if Length(AEntry.Rows) = 0 then
        begin
          Exit;
        end;
      end;
    gukRowMoved:
      begin
        if AEntry.FromIndex = AEntry.ToIndex then
        begin
          Exit;
        end;
      end;
    gukCompound:
      begin
        if Length(AEntry.Steps) = 0 then
        begin
          Exit;
        end;
      end;
  end;

  FUndo.Add(AEntry);

  { 주의: 새 편집이 들어오면 다시하기 경로는 무효다. }
  FRedo.Clear;

  TrimToLimit;
end;

procedure TGridUndoStack.SetLimit(AValue: Integer);
begin
  if FLimit <> AValue then
  begin
    FLimit := AValue;
    TrimToLimit;
  end;
end;

procedure TGridUndoStack.TrimToLimit;
begin
  if FLimit <= 0 then
  begin
    Exit;
  end;

  while FUndo.Count > FLimit do
  begin
    FUndo.Delete(0);
  end;
end;

{$ENDREGION}

end.
