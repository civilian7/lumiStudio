/// <summary>트레이스 렌더러들이 함께 쓰는 입력 정리·계층 구성 도우미.
/// 렌더러마다 같은 방어 코드(NaN·무한 걸러내기, 번호 값의 정수 변환, 부모 번호로 트리 만들기)를
/// 따로 베끼면 어느 날 한쪽만 고쳐지므로 여기 한 곳에 둔다.</summary>
unit Charting.Traces.Common;

interface

{$REGION 'uses'}
uses
  Charting.Types,
  Charting.Scale,
  Vcl.Canvas;
{$ENDREGION}

const
  /// <summary>번호 값(노드·범주 번호)으로 개수를 추론할 때의 상한.
  /// 주의: 입력은 JSON 에서 오므로 엉뚱하게 큰 번호 하나가 거대한 배열 할당을 부르지 않게 이보다 큰 번호는 버린다.</summary>
  CP_MAX_INDEX_COUNT = 10000;

/// <summary>NaN 도 무한도 아니면 True.</summary>
function CPIsFinite(AValue: Double): Boolean; inline;

/// <summary>번호로 쓰는 실수 값을 정수로 바꾼다. NaN·무한·Integer 범위 밖이면 -1.</summary>
/// <remarks>주의: Round 는 NaN·무한·범위 밖 값에 EInvalidOp 를 낸다 — 번호 값은 반드시 이것으로 바꾼다.</remarks>
function CPIndexOf(AValue: Double): Integer;

/// <summary>NaN·무한을 뺀 값만 순서대로 돌려준다.</summary>
/// <remarks>정렬·분위수·KDE 처럼 NaN 하나가 결과 전체를 흐리는 계산 앞에 쓴다.</remarks>
function CPFiniteValues(const AValues: TArray<Double>): TArray<Double>;

/// <summary>앞 ACount 개(음수면 전체) 중 유한한 값의 최소·최대. 유한한 값이 하나도 없으면 False.</summary>
function CPFiniteRange(const AValues: TArray<Double>; ACount: Integer; out AMin, AMax: Double): Boolean;

/// <summary>부모 번호 배열(X)을 정수 부모 배열로 바꾼다. 자기 자신·[0, N) 밖·NaN 이면 -1(루트).</summary>
function CPParentIndices(const AParents: TArray<Double>): TArray<Integer>;

/// <summary>부모 배열에서 노드별 자식 목록을 만든다. 자식은 번호 오름차순이다.</summary>
/// <remarks>개수를 먼저 세고 한 번에 할당한다 — 자식을 하나씩 덧붙이면 자식이 많은 부모에서 제곱 복사가 된다.</remarks>
function CPChildLists(const AParents: TArray<Integer>): TArray<TArray<Integer>>;

/// <summary>루트(부모 -1)들에서 너비 우선으로 닿는 노드를 위→아래 순서로 돌려준다.</summary>
/// <remarks>고리에 든 노드는 어느 루트에서도 닿지 않으므로 빠진다. 뒤에서부터 돌면 자식이 부모보다 먼저 온다.</remarks>
function CPTreeOrder(const AParents: TArray<Integer>; const AChildren: TArray<TArray<Integer>>): TArray<Integer>;

/// <summary>Z 격자의 열 수 — 모든 행에 있는 열만 센다(들쭉날쭉한 행이면 가장 짧은 행의 길이).</summary>
function CPGridColumns(const AZ: TArray<TArray<Double>>): Integer;

/// <summary>격자 한 축(열이면 X, 행이면 Y)이 데이터 좌표에서 차지하는 범위. ALo 는 첫 칸(인덱스 0) 쪽 끝이다 —
/// 좌표가 내림차순이면 ALo 가 AHi 보다 크다.</summary>
/// <param name="ACoords">축 좌표(X 또는 Y). 쓰는 좌표에 NaN·무한이 있으면 좌표가 없는 것으로 본다.</param>
/// <param name="ACount">그 축의 칸(또는 격자점) 수.</param>
/// <param name="ACells">True 면 heatmap 처럼 칸을 칠한다 — Plotly 규칙대로 좌표가 ACount 개면 칸 중심,
/// ACount+1 개면 칸 경계. 중심이면 바깥 칸을 이웃 간격의 반만큼 넓히고, 좌표가 없으면 인덱스가 중심이다([-0.5, N-0.5]).
/// False 면 contour 처럼 좌표가 격자점 자체다([C0, C(N-1)], 좌표가 없으면 [0, N-1]).</param>
/// <remarks>주의: 렌더러와 파이프라인의 자동 범위가 반드시 이것 하나를 쓴다 — 둘이 따로 재면 칸이 반 칸 어긋나거나 잘린다.</remarks>
procedure CPGridAxisExtent(const ACoords: TArray<Double>; ACount: Integer; ACells: Boolean; out ALo, AHi: Double);

/// <summary>위치 배열의 인접 최소 간격이 화면에서 몇 px 인지 — 막대·봉 폭의 기준. 잴 수 없으면 0.</summary>
/// <remarks>주의: 로그 축에서는 Map(0) 이 NaN 이라 「Map(간격) - Map(0)」으로 잴 수 없다.
/// 그때는 이웃한 위치의 화면 간격 중 가장 작은 것을 쓴다.</remarks>
function CPBandPx(const AScale: TChartScale; const APositions: TArray<Double>; ACount: Integer): Single;

/// <summary>기준값 ABase 의 화면 좌표. 로그 축처럼 ABase 를 그릴 수 없으면(0·음수) 축 시작 위치.</summary>
function CPBaselinePx(const AScale: TChartScale; ABase: Double): Single;

/// <summary>반지름 AR 의 원 둘레를 선으로 그린다(호 경로라 다각형 근사가 아니다).</summary>
procedure CPStrokeCircle(const ACanvas: TCanvasBase; ACx, ACy, AR: Single; AColor: TChartColor; AWidth: Single);

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Stats;
{$ENDREGION}

function CPIsFinite(AValue: Double): Boolean;
begin
  Result := not (IsNan(AValue) or IsInfinite(AValue));
end;

function CPIndexOf(AValue: Double): Integer;
begin
  if (not CPIsFinite(AValue)) or (Abs(AValue) > MaxInt) then
  begin
    Exit(-1);
  end;

  Result := Round(AValue);
end;

function CPFiniteValues(const AValues: TArray<Double>): TArray<Double>;
begin
  SetLength(Result, Length(AValues));
  var LN := 0;
  for var LV in AValues do
  begin
    if CPIsFinite(LV) then
    begin
      Result[LN] := LV;
      Inc(LN);
    end;
  end;

  SetLength(Result, LN);
end;

function CPFiniteRange(const AValues: TArray<Double>; ACount: Integer; out AMin, AMax: Double): Boolean;
begin
  var LN := ACount;
  if (LN < 0) or (LN > Length(AValues)) then
  begin
    LN := Length(AValues);
  end;

  AMin := Infinity;
  AMax := NegInfinity;
  Result := False;
  for var I := 0 to LN - 1 do
  begin
    var LV := AValues[I];
    if CPIsFinite(LV) then
    begin
      AMin := Min(AMin, LV);
      AMax := Max(AMax, LV);
      Result := True;
    end;
  end;

  if not Result then
  begin
    AMin := 0;
    AMax := 0;
  end;
end;

function CPParentIndices(const AParents: TArray<Double>): TArray<Integer>;
begin
  var LN := Length(AParents);
  SetLength(Result, LN);
  for var I := 0 to LN - 1 do
  begin
    var LP := CPIndexOf(AParents[I]);
    if (LP < 0) or (LP >= LN) or (LP = I) then
    begin
      LP := -1;
    end;

    Result[I] := LP;
  end;
end;

function CPChildLists(const AParents: TArray<Integer>): TArray<TArray<Integer>>;
begin
  var LN := Length(AParents);
  SetLength(Result, LN);
  var LCount: TArray<Integer>;
  SetLength(LCount, LN);
  for var I := 0 to LN - 1 do
  begin
    var LP := AParents[I];
    if (LP >= 0) and (LP < LN) then
    begin
      Inc(LCount[LP]);
    end;
  end;

  for var I := 0 to LN - 1 do
  begin
    SetLength(Result[I], LCount[I]);
    LCount[I] := 0;
  end;

  for var I := 0 to LN - 1 do
  begin
    var LP := AParents[I];
    if (LP >= 0) and (LP < LN) then
    begin
      Result[LP][LCount[LP]] := I;
      Inc(LCount[LP]);
    end;
  end;
end;

function CPTreeOrder(const AParents: TArray<Integer>; const AChildren: TArray<TArray<Integer>>): TArray<Integer>;
begin
  var LN := Length(AParents);
  SetLength(Result, LN);
  var LTail := 0;
  for var I := 0 to LN - 1 do
  begin
    if AParents[I] < 0 then
    begin
      Result[LTail] := I;
      Inc(LTail);
    end;
  end;

  // 고리가 없으면 각 노드는 부모에게서 한 번만 들어오므로 LTail 은 LN 을 넘지 않는다.
  var LHead := 0;
  while LHead < LTail do
  begin
    for var LKid in AChildren[Result[LHead]] do
    begin
      Result[LTail] := LKid;
      Inc(LTail);
    end;

    Inc(LHead);
  end;

  SetLength(Result, LTail);
end;

function CPGridColumns(const AZ: TArray<TArray<Double>>): Integer;
begin
  if Length(AZ) = 0 then
  begin
    Exit(0);
  end;

  Result := Length(AZ[0]);
  for var R := 1 to High(AZ) do
  begin
    Result := Min(Result, Length(AZ[R]));
  end;
end;

procedure CPGridAxisExtent(const ACoords: TArray<Double>; ACount: Integer; ACells: Boolean; out ALo, AHi: Double);

  // 앞 AN 개 좌표가 모두 유한한지.
  function AllFinite(AN: Integer): Boolean;
  begin
    for var I := 0 to AN - 1 do
    begin
      if not CPIsFinite(ACoords[I]) then
      begin
        Exit(False);
      end;
    end;

    Result := True;
  end;

begin
  var LN := Max(ACount, 0);
  if not ACells then
  begin
    if (LN > 0) and (Length(ACoords) >= LN) and AllFinite(LN) then
    begin
      ALo := ACoords[0];
      AHi := ACoords[LN - 1];
    end
    else
    begin
      ALo := 0;
      AHi := Max(LN - 1, 0);
    end;

    Exit;
  end;

  if (LN > 0) and (Length(ACoords) = LN + 1) and AllFinite(LN + 1) then
  begin
    ALo := ACoords[0];
    AHi := ACoords[LN];
    Exit;
  end;

  if (LN > 0) and (Length(ACoords) >= LN) and AllFinite(LN) then
  begin
    if LN = 1 then
    begin
      ALo := ACoords[0] - 0.5;
      AHi := ACoords[0] + 0.5;
    end
    else
    begin
      ALo := ACoords[0] - (ACoords[1] - ACoords[0]) * 0.5;
      AHi := ACoords[LN - 1] + (ACoords[LN - 1] - ACoords[LN - 2]) * 0.5;
    end;

    Exit;
  end;

  ALo := -0.5;
  AHi := LN - 0.5;
end;

function CPBandPx(const AScale: TChartScale; const APositions: TArray<Double>; ACount: Integer): Single;
begin
  var LN := ACount;
  if (LN < 0) or (LN > Length(APositions)) then
  begin
    LN := Length(APositions);
  end;

  Result := Abs(AScale.Map(CPMinAdjacentSpacing(APositions, LN)) - AScale.Map(0));
  if CPIsFinite(Result) then
  begin
    Exit;
  end;

  Result := 0;
  var LPrev: Single := NaN;
  for var I := 0 to LN - 1 do
  begin
    var LPx := AScale.Map(APositions[I]);
    if not CPIsFinite(LPx) then
    begin
      Continue;
    end;

    var LDelta := Abs(LPx - LPrev);
    if CPIsFinite(LDelta) and (LDelta > 0) and ((Result = 0) or (LDelta < Result)) then
    begin
      Result := LDelta;
    end;

    LPrev := LPx;
  end;
end;

function CPBaselinePx(const AScale: TChartScale; ABase: Double): Single;
begin
  Result := AScale.Map(ABase);
  if not CPIsFinite(Result) then
  begin
    Result := AScale.Map(AScale.DomainMin);
  end;
end;

procedure CPStrokeCircle(const ACanvas: TCanvasBase; ACx, ACy, AR: Single; AColor: TChartColor; AWidth: Single);
begin
  ACanvas.BeginPath;
  ACanvas.PathArc(ACx, ACy, AR, 0, 2 * Pi);
  ACanvas.StrokePath(AColor, AWidth);
end;

end.
