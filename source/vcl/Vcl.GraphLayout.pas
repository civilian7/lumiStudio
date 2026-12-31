{ Data and layout of a node-link graph - knows nothing of the screen. <see cref="TGraphView"/> draws it.

  Warning: the layout is force directed (Fruchterman–Reingold) and is not finished at once. It runs a few steps at a
  time to show the points finding their places - solving hundreds at once would freeze the screen. The step size
  (temperature) shrinks with each step, and when it reaches the floor the layout is done. Dragging a point or changing
  points or lines raises the temperature again.
  Warning: the algorithm was moved from <c>SCChart.Traces.Graph</c> (to avoid pulling in the package). That one solves
  once on a unit square and normalizes at the end, but here the screen keeps following, so it is solved directly in
  logical coordinates (96 DPI pixels).
  Warning: randomness uses a fixed seed - reopening the same graph must give the same shape so you can find "that place
  from before". }
unit Vcl.GraphLayout;

interface

{$REGION 'uses'}
uses
  System.Types,
  System.SysUtils,
  System.UITypes,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>One point of the graph.</summary>
  TGraphNode = record
    /// <summary>Key identifying the point - case sensitive. The caller decides it.</summary>
    Id: string;
    /// <summary>Name shown next to the point.</summary>
    Caption: string;
    /// <summary>Color group. The same value gets the same color (the palette is used cyclically).</summary>
    Group: Integer;
    /// <summary>Whether to draw faintly (for example a document that does not exist yet).</summary>
    Dim: Boolean;
    /// <summary>If true, painted with <see cref="Color"/> instead of the group color.</summary>
    /// <remarks>Warning: <c>Default</c> is false, so every place that does not fill this field uses the group color as
    /// now.</remarks>
    UseColor: Boolean;
    /// <summary>Color of the point - used only when <see cref="UseColor"/> is true.</summary>
    Color: TColor;
  end;

  /// <summary>A point being laid out - data and position.</summary>
  TGraphPlaced = record
    Node: TGraphNode;
    X: Single;
    Y: Single;
    DX: Single;
    DY: Single;
    /// <summary>A point being dragged, which forces do not move.</summary>
    Pinned: Boolean;
    /// <summary>Not yet positioned - placed next to neighbors after all lines are in.</summary>
    Fresh: Boolean;
    /// <summary>Number of connected lines (incoming and outgoing together).</summary>
    Degree: Integer;
  end;

  /// <summary>One line - two point indexes (directed).</summary>
  TGraphEdge = record
    A: Integer;
    B: Integer;
  end;

  /// <summary>Graph data and layout.</summary>
  TGraphLayout = class
  private
    FBatch: Integer;
    FDirty: Boolean;
    FEdgeKeys: TDictionary<string, Boolean>;
    FEdgeIds: TList<TPair<string, string>>;
    FEdges: TArray<TGraphEdge>;
    FIndex: TDictionary<string, Integer>;
    FNodes: TArray<TGraphPlaced>;
    FRemoved: TDictionary<string, Boolean>;
    FSeed: Cardinal;
    FTemperature: Single;
    function  GetCount: Integer;
    function  GetEdgeCount: Integer;
    procedure Compact;
    function  NextRandom: Single;
    procedure RebuildEdges;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Starts changing points and lines all at once - the line array is not rebuilt until
/// <see cref="EndBatch"/>.</summary>
    /// <remarks>Warning: if deleting and reinserting lines per point is not batched, it slows quadratically (with 800
    ///   points and 3000 lines it freezes for seconds). Deletes inside a batch only mark, and the rebuild happens once
    ///   at the end.
    ///   <para>Warning: inside a batch the indexes of <see cref="Count"/> and <see cref="Node"/> are still the old
    ///   ones - read them after it ends.</para></remarks>
    procedure BeginBatch;
    /// <summary>Ends the batch - removes deleted points and rebuilds the lines at once.</summary>
    procedure EndBatch;
    /// <summary>Deletes only all lines - points and positions remain (when putting all lines in again).</summary>
    procedure ClearEdges;

    /// <summary>Adds a point. If the same <c>Id</c> exists, only name, group and faintness change and the position
/// stays.</summary>
    procedure AddNode(const ANode: TGraphNode);
    /// <summary>Adds a line. Unknown points, self loops and an existing line in the same direction are ignored.</summary>
    procedure AddEdge(const AFrom, ATo: string);
    /// <summary>Deletes everything.</summary>
    procedure Clear;
    /// <summary>Deletes all lines going out of that point - to put just one point's lines in again.</summary>
    procedure RemoveEdgesFrom(const AId: string);
    /// <summary>Deletes a point and the lines touching it.</summary>
    procedure RemoveNode(const AId: string);

    /// <summary>Places points without a position yet - next to the centroid of already placed neighbors, if any, else
/// around the middle.</summary>
    /// <remarks>Warning: call it after putting in all points and lines. At the moment a point is added its neighbors
    /// are not yet known.</remarks>
    procedure PlaceFresh;
    /// <summary>Reheats the layout - the following steps move that much more.</summary>
    /// <param name="ATemperature">Maximum movement per step (logical px). Left as is if lower than now.</param>
    procedure Heat(ATemperature: Single);
    /// <summary>Advances the layout.</summary>
    /// <param name="AIterations">Number of steps.</param>
    /// <returns>Sum of the distances points moved in the last step (logical px).</returns>
    function  Step(AIterations: Integer): Single;
    /// <summary>Whether the layout is finished (temperature at the floor).</summary>
    function  Settled: Boolean;

    /// <summary>Index of the point with that key. -1 if none.</summary>
    function  IndexOf(const AId: string): Integer;
    /// <summary>Moves a point's position (dragging).</summary>
    procedure MoveTo(AIndex: Integer; AX, AY: Single);
    /// <summary>Pins or unpins a point.</summary>
    procedure SetPinned(AIndex: Integer; AValue: Boolean);
    /// <summary>Rectangle surrounding all points (logical coordinates). Empty rectangle if there are no points.</summary>
    function  Bounds: TRectF;
    /// <summary>Reads by point index.</summary>
    function  Node(AIndex: Integer): TGraphPlaced;
    /// <summary>Reads by line index.</summary>
    function  Edge(AIndex: Integer): TGraphEdge;

    /// <summary>Number of points.</summary>
    property Count: Integer read GetCount;
    /// <summary>Number of lines.</summary>
    property EdgeCount: Integer read GetEdgeCount;
  end;

const
  /// <summary>Desired length of one line (logical px) - the yardstick of the forces.</summary>
  GRAPH_IDEAL = 70.0;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

const
  /// <summary>온도가 이 아래면 멈춘다(논리 px).</summary>
  SETTLED_TEMPERATURE = 0.4;
  /// <summary>걸음마다 온도에 곱한다.</summary>
  COOLING = 0.97;
  /// <summary>가운데로 끄는 힘 — 떨어진 무리가 화면 밖으로 흩어지지 않게.</summary>
  GRAVITY = 0.012;
  /// <summary>새로 데울 때의 온도(논리 px).</summary>
  HOT = GRAPH_IDEAL * 1.5;

function EdgeKey(const AFrom, ATo: string): string;
begin
  // 주의: #0 으로 이어 붙인다 — 열쇠에 들어올 수 없는 글자라 「a|b」+「c」와 「a」+「b|c」가 섞이지 않는다.
  Result := AFrom + #0 + ATo;
end;

constructor TGraphLayout.Create;
begin
  inherited Create;

  FEdgeKeys := TDictionary<string, Boolean>.Create;
  FEdgeIds := TList<TPair<string, string>>.Create;
  FIndex := TDictionary<string, Integer>.Create;
  FRemoved := TDictionary<string, Boolean>.Create;
  FSeed := 20261004;
end;

destructor TGraphLayout.Destroy;
begin
  FreeAndNil(FRemoved);
  FreeAndNil(FIndex);
  FreeAndNil(FEdgeIds);
  FreeAndNil(FEdgeKeys);

  inherited;
end;

procedure TGraphLayout.AddEdge(const AFrom, ATo: string);
begin
  if (AFrom = ATo) or not FIndex.ContainsKey(AFrom) or not FIndex.ContainsKey(ATo) then
  begin
    Exit;
  end;

  var LKey := EdgeKey(AFrom, ATo);
  if FEdgeKeys.ContainsKey(LKey) then
  begin
    Exit;
  end;

  FEdgeKeys.Add(LKey, True);
  FEdgeIds.Add(TPair<string, string>.Create(AFrom, ATo));
  Heat(HOT * 0.3);

  if FBatch > 0 then
  begin
    FDirty := True;

    Exit;
  end;

  var LEdge: TGraphEdge;
  LEdge.A := FIndex[AFrom];
  LEdge.B := FIndex[ATo];
  FEdges := FEdges + [LEdge];
  Inc(FNodes[LEdge.A].Degree);
  Inc(FNodes[LEdge.B].Degree);
end;

procedure TGraphLayout.AddNode(const ANode: TGraphNode);
begin
  var LIndex: Integer;
  if FIndex.TryGetValue(ANode.Id, LIndex) then
  begin
    // 같은 묶음 안에서 지웠다가 다시 넣었다 — 지우기를 무른다(자리를 지킨다).
    FRemoved.Remove(ANode.Id);
    FNodes[LIndex].Node := ANode;

    Exit;
  end;

  var LPlaced := Default(TGraphPlaced);
  LPlaced.Node := ANode;
  LPlaced.Fresh := True;
  FIndex.Add(ANode.Id, Length(FNodes));
  FNodes := FNodes + [LPlaced];

  Heat(HOT);
end;

function TGraphLayout.Bounds: TRectF;
begin
  if Length(FNodes) = 0 then
  begin
    Exit(TRectF.Empty);
  end;

  Result := TRectF.Create(FNodes[0].X, FNodes[0].Y, FNodes[0].X, FNodes[0].Y);
  for var I := 1 to High(FNodes) do
  begin
    Result.Left := Min(Result.Left, FNodes[I].X);
    Result.Top := Min(Result.Top, FNodes[I].Y);
    Result.Right := Max(Result.Right, FNodes[I].X);
    Result.Bottom := Max(Result.Bottom, FNodes[I].Y);
  end;
end;

procedure TGraphLayout.BeginBatch;
begin
  Inc(FBatch);
end;

procedure TGraphLayout.Clear;
begin
  FRemoved.Clear;
  FDirty := False;
  FNodes := nil;
  FEdges := nil;
  FIndex.Clear;
  FEdgeIds.Clear;
  FEdgeKeys.Clear;
  FTemperature := 0;
end;

procedure TGraphLayout.ClearEdges;
begin
  FEdgeIds.Clear;
  FEdgeKeys.Clear;
  FEdges := nil;

  for var I := 0 to High(FNodes) do
  begin
    FNodes[I].Degree := 0;
  end;

  Heat(HOT * 0.3);
end;

{ 묶음 안에서 지운 점을 한 번에 걷어 낸다. }
procedure TGraphLayout.Compact;
begin
  if FRemoved.Count = 0 then
  begin
    Exit;
  end;

  var LKept: TArray<TGraphPlaced>;
  SetLength(LKept, Length(FNodes));
  var LCount := 0;

  for var I := 0 to High(FNodes) do
  begin
    if not FRemoved.ContainsKey(FNodes[I].Node.Id) then
    begin
      LKept[LCount] := FNodes[I];
      Inc(LCount);
    end;
  end;

  SetLength(LKept, LCount);
  FNodes := LKept;
  FRemoved.Clear;
end;

function TGraphLayout.Edge(AIndex: Integer): TGraphEdge;
begin
  Result := FEdges[AIndex];
end;

function TGraphLayout.GetCount: Integer;
begin
  Result := Length(FNodes);
end;

function TGraphLayout.GetEdgeCount: Integer;
begin
  Result := Length(FEdges);
end;

procedure TGraphLayout.EndBatch;
begin
  if FBatch = 0 then
  begin
    Exit;
  end;

  Dec(FBatch);

  if (FBatch > 0) or not FDirty then
  begin
    Exit;
  end;

  FDirty := False;
  Compact;
  RebuildEdges;
end;

procedure TGraphLayout.Heat(ATemperature: Single);
begin
  if ATemperature > FTemperature then
  begin
    FTemperature := ATemperature;
  end;
end;

function TGraphLayout.IndexOf(const AId: string): Integer;
begin
  if not FIndex.TryGetValue(AId, Result) then
  begin
    Result := -1;
  end;
end;

procedure TGraphLayout.MoveTo(AIndex: Integer; AX, AY: Single);
begin
  FNodes[AIndex].X := AX;
  FNodes[AIndex].Y := AY;
  FNodes[AIndex].Fresh := False;
end;

{ 0 이상 1 미만 — 씨앗이 같으면 같은 수열(xorshift32). }
function TGraphLayout.NextRandom: Single;
begin
  FSeed := FSeed xor (FSeed shl 13);
  FSeed := FSeed xor (FSeed shr 17);
  FSeed := FSeed xor (FSeed shl 5);
  Result := (FSeed and $FFFFFF) / $1000000;
end;

function TGraphLayout.Node(AIndex: Integer): TGraphPlaced;
begin
  Result := FNodes[AIndex];
end;

procedure TGraphLayout.PlaceFresh;
begin
  var LSpread := GRAPH_IDEAL * Sqrt(Max(1, Length(FNodes))) * 0.5;

  for var I := 0 to High(FNodes) do
  begin
    if not FNodes[I].Fresh then
    begin
      Continue;
    end;

    var LSumX: Single := 0;
    var LSumY: Single := 0;
    var LCount := 0;

    for var LEdge in FEdges do
    begin
      var LOther := -1;
      if LEdge.A = I then
      begin
        LOther := LEdge.B;
      end
      else
      if LEdge.B = I then
      begin
        LOther := LEdge.A;
      end;

      if (LOther >= 0) and not FNodes[LOther].Fresh then
      begin
        LSumX := LSumX + FNodes[LOther].X;
        LSumY := LSumY + FNodes[LOther].Y;
        Inc(LCount);
      end;
    end;

    var LAngle := NextRandom * 2 * Pi;

    if LCount > 0 then
    begin
      // 이웃 곁에 — 부분 갱신 때 화면 전체가 흔들리지 않는다.
      var LRadius := GRAPH_IDEAL * (0.3 + 0.4 * NextRandom);
      FNodes[I].X := LSumX / LCount + LRadius * Cos(LAngle);
      FNodes[I].Y := LSumY / LCount + LRadius * Sin(LAngle);
    end
    else
    begin
      var LRadius := LSpread * Sqrt(NextRandom);
      FNodes[I].X := LRadius * Cos(LAngle);
      FNodes[I].Y := LRadius * Sin(LAngle);
    end;

    FNodes[I].Fresh := False;
  end;
end;

{ 선과 열쇠 목록에서 점 번호를 다시 매긴다 — 점을 지우면 번호가 당겨지므로. }
procedure TGraphLayout.RebuildEdges;
begin
  FIndex.Clear;
  for var I := 0 to High(FNodes) do
  begin
    FIndex.Add(FNodes[I].Node.Id, I);
    FNodes[I].Degree := 0;
  end;

  FEdgeKeys.Clear;

  // 주의: 한 번에 잡고 끝에서 줄인다 — 한 칸씩 덧붙이면 선 수의 제곱으로 복사한다.
  SetLength(FEdges, FEdgeIds.Count);
  var LCount := 0;

  var LKept := TList<TPair<string, string>>.Create;
  try
    LKept.Capacity := FEdgeIds.Count;

    for var LPair in FEdgeIds do
    begin
      var LA: Integer;
      var LB: Integer;
      if not FIndex.TryGetValue(LPair.Key, LA) or not FIndex.TryGetValue(LPair.Value, LB) then
      begin
        Continue;
      end;

      LKept.Add(LPair);
      FEdgeKeys.Add(EdgeKey(LPair.Key, LPair.Value), True);

      FEdges[LCount].A := LA;
      FEdges[LCount].B := LB;
      Inc(LCount);
      Inc(FNodes[LA].Degree);
      Inc(FNodes[LB].Degree);
    end;

    FEdgeIds.Clear;
    FEdgeIds.AddRange(LKept);
  finally
    LKept.Free;
  end;

  SetLength(FEdges, LCount);
end;

procedure TGraphLayout.RemoveEdgesFrom(const AId: string);
begin
  for var I := FEdgeIds.Count - 1 downto 0 do
  begin
    if FEdgeIds[I].Key = AId then
    begin
      FEdgeKeys.Remove(EdgeKey(FEdgeIds[I].Key, FEdgeIds[I].Value));
      FEdgeIds.Delete(I);
    end;
  end;

  Heat(HOT * 0.3);

  if FBatch > 0 then
  begin
    FDirty := True;

    Exit;
  end;

  RebuildEdges;
end;

procedure TGraphLayout.RemoveNode(const AId: string);
begin
  var LIndex := IndexOf(AId);
  if LIndex < 0 then
  begin
    Exit;
  end;

  if FBatch > 0 then
  begin
    FRemoved.AddOrSetValue(AId, True);
    FDirty := True;
    Heat(HOT * 0.3);

    Exit;
  end;

  Delete(FNodes, LIndex, 1);
  RebuildEdges;
  Heat(HOT * 0.3);
end;

procedure TGraphLayout.SetPinned(AIndex: Integer; AValue: Boolean);
begin
  FNodes[AIndex].Pinned := AValue;
end;

function TGraphLayout.Settled: Boolean;
begin
  Result := FTemperature < SETTLED_TEMPERATURE;
end;

function TGraphLayout.Step(AIterations: Integer): Single;
begin
  Result := 0;

  var LCount := Length(FNodes);
  if LCount = 0 then
  begin
    FTemperature := 0;

    Exit;
  end;

  var LK := GRAPH_IDEAL;
  var LK2 := LK * LK;

  for var LIter := 1 to AIterations do
  begin
    for var I := 0 to LCount - 1 do
    begin
      FNodes[I].DX := -GRAVITY * FNodes[I].X;
      FNodes[I].DY := -GRAVITY * FNodes[I].Y;
    end;

    // 밀어내기 — 모든 쌍(문서 수백 개 규모라 근사하지 않는다. 설계 §6).
    for var I := 0 to LCount - 2 do
    begin
      for var J := I + 1 to LCount - 1 do
      begin
        var LDX := FNodes[I].X - FNodes[J].X;
        var LDY := FNodes[I].Y - FNodes[J].Y;
        var LDist2 := LDX * LDX + LDY * LDY;

        // 겹친 두 점은 방향이 없다 — 살짝 비켜 세운다.
        if LDist2 < 0.01 then
        begin
          LDX := NextRandom - 0.5;
          LDY := NextRandom - 0.5;
          LDist2 := LDX * LDX + LDY * LDY + 0.01;
        end;

        var LForce := LK2 / LDist2;
        FNodes[I].DX := FNodes[I].DX + LDX * LForce;
        FNodes[I].DY := FNodes[I].DY + LDY * LForce;
        FNodes[J].DX := FNodes[J].DX - LDX * LForce;
        FNodes[J].DY := FNodes[J].DY - LDY * LForce;
      end;
    end;

    // 끌어당기기 — 선마다.
    for var LEdge in FEdges do
    begin
      var LDX := FNodes[LEdge.A].X - FNodes[LEdge.B].X;
      var LDY := FNodes[LEdge.A].Y - FNodes[LEdge.B].Y;
      var LDist := Sqrt(LDX * LDX + LDY * LDY) + 0.001;
      var LForce := LDist / LK;
      FNodes[LEdge.A].DX := FNodes[LEdge.A].DX - LDX * LForce;
      FNodes[LEdge.A].DY := FNodes[LEdge.A].DY - LDY * LForce;
      FNodes[LEdge.B].DX := FNodes[LEdge.B].DX + LDX * LForce;
      FNodes[LEdge.B].DY := FNodes[LEdge.B].DY + LDY * LForce;
    end;

    Result := 0;

    for var I := 0 to LCount - 1 do
    begin
      if FNodes[I].Pinned then
      begin
        Continue;
      end;

      var LLen := Sqrt(FNodes[I].DX * FNodes[I].DX + FNodes[I].DY * FNodes[I].DY);
      if LLen < 0.0001 then
      begin
        Continue;
      end;

      var LMove := Min(LLen, FTemperature);
      FNodes[I].X := FNodes[I].X + FNodes[I].DX / LLen * LMove;
      FNodes[I].Y := FNodes[I].Y + FNodes[I].DY / LLen * LMove;
      Result := Result + LMove;
    end;

    FTemperature := FTemperature * COOLING;
  end;
end;

end.
