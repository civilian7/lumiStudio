/// <summary>
///   그리드 실행취소 스택. 셀 값 변경을 <b>묶음</b> 단위로 쌓는다.
/// </summary>
/// <remarks>
///   묶음이 핵심이다. 채우기 한 번이 200칸을 바꿔도 되돌리기는 한 번이어야 한다.
///   변경 하나하나를 쌓으면 Ctrl+Z 를 200번 눌러야 한다.
///
///   VCL 에 의존하지 않는 순수 로직이라 <c>Vcl.Grid</c> 에서 떼어 두었다.
/// </remarks>
unit Vcl.GridUndo;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>셀 하나의 값 변경. 되돌리기와 다시하기 양쪽에 쓰려고 앞뒤 값을 모두 담는다.</summary>
  TGridCellEdit = record
    Col: Integer;
    Row: Integer;
    OldValue: string;
    NewValue: string;
    /// <summary>바이너리 칸의 변경이다 — 글자와 함께 <c>OldBlob</c>/<c>NewBlob</c> 도 되돌린다.</summary>
    HasBlob: Boolean;
    OldBlob: TBytes;
    NewBlob: TBytes;
  end;

  /// <summary>한 번의 조작으로 묶이는 셀 변경들.</summary>
  TGridUndoBatch = TArray<TGridCellEdit>;

  /// <summary>되돌릴 조작의 종류.</summary>
  /// <remarks>
  ///   주의: <b>셀 값 변경만</b> 쌓으면 실수로 지운 행이 Ctrl+Z 로 돌아오지 않고, 더 나쁘게는
  ///   <b>그 이전의 엉뚱한 셀 편집</b>이 되돌아간다 — 되돌리기가 있는 그리드에서 그 동작은
  ///   사용자 기대를 정면으로 깬다. 그래서 행 조작도 쌓는다.
  /// </remarks>
  TGridUndoKind = (
    gukCells,
    gukRowsDeleted,
    gukRowsInserted,
    gukRowMoved,
    { 주의: 새 항목은 끝에 붙인다 — 서수에 기대는 코드가 있으면 가운데 끼울 때 조용히 어긋난다. }
    gukCompound
  );

  /// <summary>행 하나를 통째로 담은 스냅샷. 지운 행을 되살리는 데 쓴다.</summary>
  TGridRowSnapshot = record
    /// <summary>데이터 행 위치(뷰 좌표가 아니다).</summary>
    Index: Integer;
    /// <summary>셀 값 전부.</summary>
    Cells: TArray<string>;
    /// <summary>셀에 딸린 바이너리(없으면 길이 0). 칸은 열 순서대로다.</summary>
    Blobs: TArray<TBytes>;
    /// <summary>행별 높이(0 이면 기본 높이).</summary>
    RowHeight: Integer;
    /// <summary>화면 순서에서의 위치. 모르면 -1.</summary>
    /// <remarks>
    ///   주의: 데이터 위치만으로는 되살린 행이 <b>화면 맨 아래</b>로 간다 — 표시 순서 목록은 데이터
    ///   위치와 따로 움직이기 때문이다. 지운 자리에 그대로 돌려놓으려면 이 값이 필요하다.
    /// </remarks>
    ViewIndex: Integer;
    /// <summary>변경 추적기가 이 행을 「삽입된 행」으로 표시하고 있었는지.</summary>
    /// <remarks>
    ///   주의: 되살릴 때 이 표시를 잃으면 행은 화면에 있는데 저장할 때 INSERT 가 빠진다.
    /// </remarks>
    TrackedInsert: Boolean;
  end;

  /// <summary>
  ///   되돌릴 조작 하나. 종류에 따라 쓰는 칸이 다르다.
  /// </summary>
  /// <remarks>
  ///   <c>gukCells</c> 는 <c>Cells</c>, 행 삭제·삽입은 <c>Rows</c>,
  ///   행 이동은 <c>FromIndex</c>/<c>ToIndex</c>, 여러 조작을 한 걸음으로 묶은
  ///   <c>gukCompound</c> 는 <c>Steps</c> 를 쓴다(일어난 순서대로 담긴다).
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
  ///   실행취소·다시하기 스택.
  /// </summary>
  /// <remarks>
  ///   주의: 새 묶음을 쌓으면 다시하기 스택을 비운다. 되돌린 뒤 다른 편집을 하면 원래 있던
  ///   다시하기 경로는 더 이상 유효하지 않다.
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

    /// <summary>실행취소·다시하기 기록을 모두 지운다.</summary>
    procedure Clear;

    /// <summary>열이 옮겨졌을 때 기록 속의 열 번호와 행 스냅숏의 칸 순서를 따라 옮긴다.</summary>
    /// <remarks>주의: 이것을 부르지 않으면 열을 옮긴 뒤의 Ctrl+Z 가 옛 자리의 다른 열에 값을 되돌려 쓴다.</remarks>
    /// <param name="AFromIndex">옮긴 열의 원래 자리.</param>
    /// <param name="AToIndex">옮긴 열의 새 자리.</param>
    procedure MoveColumn(AFromIndex, AToIndex: Integer);

    /// <summary>셀 변경 묶음 하나를 쌓는다. 빈 묶음은 무시한다.</summary>
    /// <param name="ABatch">쌓을 셀 변경들.</param>
    procedure Push(const ABatch: TGridUndoBatch); overload;

    /// <summary>조작 하나를 쌓는다. 내용이 없는 것은 무시한다.</summary>
    /// <param name="AEntry">쌓을 조작.</param>
    procedure Push(const AEntry: TGridUndoEntry); overload;

    /// <summary>가장 최근 조작을 꺼내 다시하기 쪽으로 옮긴다.</summary>
    /// <param name="AEntry">꺼낸 조작.</param>
    /// <returns>꺼낼 것이 있었으면 True.</returns>
    function PopUndo(out AEntry: TGridUndoEntry): Boolean;

    /// <summary>가장 최근에 되돌린 조작을 꺼내 실행취소 쪽으로 되돌린다.</summary>
    /// <param name="AEntry">꺼낸 조작.</param>
    /// <returns>꺼낼 것이 있었으면 True.</returns>
    function PopRedo(out AEntry: TGridUndoEntry): Boolean;

    /// <summary>되돌릴 것이 남아 있는지.</summary>
    property CanUndo: Boolean read GetCanUndo;

    /// <summary>다시할 것이 남아 있는지.</summary>
    property CanRedo: Boolean read GetCanRedo;

    /// <summary>쌓여 있는 묶음 수.</summary>
    property UndoCount: Integer read GetUndoCount;

    /// <summary>보관할 묶음 수의 상한. 넘으면 오래된 것부터 버린다. 0 이하면 무제한.</summary>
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
