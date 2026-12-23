{ 노드-링크 그래프의 <b>자료와 배치</b> — 화면을 모른다. <see cref="TGraphView"/> 가 이것을 그린다.

  주의: <b>배치는 힘 기반(Fruchterman–Reingold)이고, 한 번에 끝내지 않는다.</b> 몇 걸음씩 나눠 돌려 점이
  자리를 찾아가는 모습을 보인다 — 수백 개를 한 번에 풀면 화면이 그동안 멈춘다. 걸음의 크기(온도)는 걸을수록
  줄고, 바닥에 닿으면 배치는 끝난 것이다. 점을 끌거나 점·선이 바뀌면 온도를 다시 올린다.
  주의: 알고리즘은 <c>SCChart.Traces.Graph</c> 의 것을 옮겨 왔다(패키지를 끌어오지 않으려고). 그쪽은 단위 정사각형에
  한 번 풀고 끝에 정규화하지만, 여기는 화면이 계속 따라오므로 <b>논리 좌표(96DPI 픽셀)</b>에서 바로 푼다.
  주의: <b>무작위는 고정 씨앗</b>이다 — 같은 그래프를 다시 열면 같은 모양이어야 「아까 그 자리」를 찾는다. }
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
  /// <summary>그래프의 점 하나.</summary>
  TGraphNode = record
    /// <summary>점을 가리키는 열쇠 — 대소문자를 가린다. 부르는 쪽이 정한다.</summary>
    Id: string;
    /// <summary>점 옆에 보일 이름.</summary>
    Caption: string;
    /// <summary>색 무리. 같은 값이면 같은 색이다(팔레트를 돌아가며 쓴다).</summary>
    Group: Integer;
    /// <summary>흐리게 그릴지(예: 아직 없는 문서).</summary>
    Dim: Boolean;
    /// <summary>참이면 무리 색 대신 <see cref="Color"/> 로 칠한다.</summary>
    /// <remarks>주의: <c>Default</c> 가 거짓이라 이 칸을 채우지 않는 모든 자리는 지금처럼 무리 색이다.</remarks>
    UseColor: Boolean;
    /// <summary>점의 색 — <see cref="UseColor"/> 가 참일 때만 쓴다.</summary>
    Color: TColor;
  end;

  /// <summary>배치 중인 점 — 자료와 자리.</summary>
  TGraphPlaced = record
    Node: TGraphNode;
    X: Single;
    Y: Single;
    DX: Single;
    DY: Single;
    /// <summary>끌고 있어 힘이 움직이지 않는 점.</summary>
    Pinned: Boolean;
    /// <summary>아직 자리를 받지 못했다 — 선이 다 들어온 뒤 이웃 곁에 놓는다.</summary>
    Fresh: Boolean;
    /// <summary>잇는 선 수(들고 나는 것 합).</summary>
    Degree: Integer;
  end;

  /// <summary>선 하나 — 점 번호 둘(방향 있음).</summary>
  TGraphEdge = record
    A: Integer;
    B: Integer;
  end;

  /// <summary>그래프 자료와 배치.</summary>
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

    /// <summary>점·선을 한꺼번에 바꾸기 시작한다 — <see cref="EndBatch"/> 까지 선 배열을 다시 짓지 않는다.</summary>
    /// <remarks>주의: <b>점마다 선을 지우고 다시 넣는 일을 묶지 않으면 제곱으로 느려진다</b>(점 800·선 3000 이면
    ///   수 초 멈춘다). 묶음 안의 지우기는 표시만 하고, 끝에서 한 번 짓는다.
    ///   <para>주의: 묶음 안에서는 <see cref="Count"/>·<see cref="Node"/> 의 번호가 아직 옛 것이다 — 끝난 뒤에 읽는다.</para></remarks>
    procedure BeginBatch;
    /// <summary>묶음을 끝낸다 — 지운 점을 걷어 내고 선을 한 번에 다시 짓는다.</summary>
    procedure EndBatch;
    /// <summary>선만 모두 지운다 — 점과 자리는 그대로(선을 통째로 다시 넣을 때).</summary>
    procedure ClearEdges;

    /// <summary>점을 더한다. 같은 <c>Id</c> 가 있으면 이름·무리·흐림만 바꾸고 자리는 그대로 둔다.</summary>
    procedure AddNode(const ANode: TGraphNode);
    /// <summary>선을 더한다. 모르는 점·자기 자신·이미 있는 같은 방향의 선은 무시한다.</summary>
    procedure AddEdge(const AFrom, ATo: string);
    /// <summary>모두 지운다.</summary>
    procedure Clear;
    /// <summary>그 점에서 <b>나가는</b> 선을 모두 지운다 — 한 점의 선만 다시 넣을 때.</summary>
    procedure RemoveEdgesFrom(const AId: string);
    /// <summary>점과 그 점에 닿은 선을 지운다.</summary>
    procedure RemoveNode(const AId: string);

    /// <summary>자리를 아직 받지 못한 점을 놓는다 — 이미 놓인 이웃이 있으면 그 무게중심 곁, 없으면 가운데 둘레.</summary>
    /// <remarks>주의: 점과 선을 <b>다 넣은 뒤</b> 부른다. 점을 넣는 순간에는 이웃을 아직 모른다.</remarks>
    procedure PlaceFresh;
    /// <summary>배치를 다시 데운다 — 다음 걸음들이 그만큼 크게 움직인다.</summary>
    /// <param name="ATemperature">한 걸음의 최대 이동(논리 px). 지금보다 낮으면 그대로 둔다.</param>
    procedure Heat(ATemperature: Single);
    /// <summary>배치를 걷는다.</summary>
    /// <param name="AIterations">걸음 수.</param>
    /// <returns>마지막 걸음에서 점들이 움직인 거리의 합(논리 px).</returns>
    function  Step(AIterations: Integer): Single;
    /// <summary>배치가 끝났는가(온도가 바닥).</summary>
    function  Settled: Boolean;

    /// <summary>그 열쇠의 점 번호. 없으면 -1.</summary>
    function  IndexOf(const AId: string): Integer;
    /// <summary>점의 자리를 옮긴다(끌기).</summary>
    procedure MoveTo(AIndex: Integer; AX, AY: Single);
    /// <summary>점을 고정하거나 푼다.</summary>
    procedure SetPinned(AIndex: Integer; AValue: Boolean);
    /// <summary>모든 점을 감싸는 사각형(논리 좌표). 점이 없으면 빈 사각형.</summary>
    function  Bounds: TRectF;
    /// <summary>점 번호로 읽는다.</summary>
    function  Node(AIndex: Integer): TGraphPlaced;
    /// <summary>선 번호로 읽는다.</summary>
    function  Edge(AIndex: Integer): TGraphEdge;

    /// <summary>점 수.</summary>
    property Count: Integer read GetCount;
    /// <summary>선 수.</summary>
    property EdgeCount: Integer read GetEdgeCount;
  end;

const
  /// <summary>선 하나의 바람직한 길이(논리 px) — 힘의 잣대.</summary>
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
