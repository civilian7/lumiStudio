/// <summary>3D drawing primitive collector: all 3D traces gather triangles/markers/lines here, and they are sorted by
/// depth once and drawn. A unified painter sort across traces prevents overlap order errors.</summary>
unit Charting.Prim3D;

interface

{$REGION 'uses'}
uses
  System.Types,
  System.Generics.Collections,
  Charting.Types,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>Primitive kind: triangle (filled)/marker (circle)/line segment.</summary>
  TChartPrim3DKind = (
    p3Triangle,
    p3Marker,
    p3Line
  );

  /// <summary>A single primitive subject to depth sorting. The larger Depth, the closer to the camera.</summary>
  TChartPrim3D = record
    Kind: TChartPrim3DKind;
    P0: TPointF;
    P1: TPointF;
    P2: TPointF;
    Radius: Single;
    Width: Single;
    Color: TChartColor;
    Depth: Single;
  end;

  /// <summary>Primitive collector: gather with Add* and render all at once in depth order (farthest first) with
/// Flush.</summary>
  TChartPrim3DList = class
  private
    FItems: TList<TChartPrim3D>;
    FDepthCue: Single;
    function GetCount: Integer;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Adds a triangle primitive. ADepth is the depth used for sorting in Flush.</summary>
    procedure AddTriangle(const A, B, C: TPointF; ADepth: Single; AColor: TChartColor);
    /// <summary>Adds a marker of radius ARadius centered at ACenter.</summary>
    procedure AddMarker(const ACenter: TPointF; ARadius, ADepth: Single; AColor: TChartColor);
    /// <summary>Adds a line primitive of width AWidth from A to B.</summary>
    procedure AddLine(const A, B: TPointF; AWidth, ADepth: Single; AColor: TChartColor);
    /// <summary>Sorts in ascending depth (farthest first) and draws on the canvas.</summary>
    procedure Flush(const ACanvas: TCanvasBase);

    /// <summary>Number of collected primitives.</summary>
    property Count: Integer read GetCount;
    /// <summary>Depth cueing strength 0..1: 0 = off. Farther primitives are darkened down to (1-DepthCue)
/// times.</summary>
    property DepthCue: Single read FDepthCue write FDepthCue;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Generics.Defaults,
  Charting.Color;
{$ENDREGION}

{$REGION 'TChartPrim3DList'}
constructor TChartPrim3DList.Create;
begin
  inherited Create;
  FItems := TList<TChartPrim3D>.Create;
end;

destructor TChartPrim3DList.Destroy;
begin
  FItems.Free;
  inherited;
end;

function TChartPrim3DList.GetCount: Integer;
begin
  Result := FItems.Count;
end;

procedure TChartPrim3DList.AddTriangle(const A, B, C: TPointF; ADepth: Single; AColor: TChartColor);
begin
  var LP := Default(TChartPrim3D);
  LP.Kind := p3Triangle;
  LP.P0 := A;
  LP.P1 := B;
  LP.P2 := C;
  LP.Depth := ADepth;
  LP.Color := AColor;
  FItems.Add(LP);
end;

procedure TChartPrim3DList.AddMarker(const ACenter: TPointF; ARadius, ADepth: Single; AColor: TChartColor);
begin
  var LP := Default(TChartPrim3D);
  LP.Kind := p3Marker;
  LP.P0 := ACenter;
  LP.Radius := ARadius;
  LP.Depth := ADepth;
  LP.Color := AColor;
  FItems.Add(LP);
end;

procedure TChartPrim3DList.AddLine(const A, B: TPointF; AWidth, ADepth: Single; AColor: TChartColor);
begin
  var LP := Default(TChartPrim3D);
  LP.Kind := p3Line;
  LP.P0 := A;
  LP.P1 := B;
  LP.Width := AWidth;
  LP.Depth := ADepth;
  LP.Color := AColor;
  FItems.Add(LP);
end;

// 깊이 정렬 순위 — NaN 은 가장 먼 것, -∞ 그다음, 유한한 값, +∞ 가 가장 가까운 것.
function DepthRank(ADepth: Single): Integer;
begin
  if IsNan(ADepth) then
  begin
    Exit(0);
  end;

  if IsInfinite(ADepth) then
  begin
    if ADepth < 0 then
    begin
      Exit(1);
    end;

    Exit(3);
  end;

  Result := 2;
end;

// 주의: 비교자는 같은 값끼리 0 이어야 한다 — CompareValue 는 NaN 끼리, 무한대끼리 비교하면 1 을 내고,
//   그러면 퀵정렬의 분할 루프가 피벗을 지나쳐 배열 밖을 읽는다(AV). 유한한 값끼리만 CompareValue 에 맡긴다.
function CompareDepth(A, B: Single): Integer;
begin
  var LRa := DepthRank(A);
  var LRb := DepthRank(B);
  if (LRa = 2) and (LRb = 2) then
  begin
    Exit(CompareValue(A, B));
  end;

  Result := LRa - LRb;
end;

procedure TChartPrim3DList.Flush(const ACanvas: TCanvasBase);
begin
  // 페인터: 깊이 오름차순(먼 것=작은 깊이 먼저) — 트레이스 구분 없이 전역 정렬
  FItems.Sort(TComparer<TChartPrim3D>.Construct(
    function(const A, B: TChartPrim3D): Integer
    begin
      Result := CompareDepth(A.Depth, B.Depth);
    end));

  // 깊이 큐잉 범위 — 유한한 깊이의 최소/최대(NaN·무한대는 범위를 망가뜨리므로 뺀다)
  var LCue := EnsureRange(FDepthCue, 0, 1);
  var LDoCue := (LCue > 0) and (FItems.Count > 1);
  var LDMin: Single := 0;
  var LDSpan: Single := 1;
  if LDoCue then
  begin
    var LLo: Single := MaxSingle;
    var LHi: Single := -MaxSingle;
    for var LP in FItems do
    begin
      if DepthRank(LP.Depth) = 2 then
      begin
        LLo := Min(LLo, LP.Depth);
        LHi := Max(LHi, LP.Depth);
      end;
    end;

    LDMin := LLo;
    LDSpan := LHi - LLo;
    if not (LDSpan > 0) then
    begin
      LDoCue := False;
    end;
  end;

  for var LP in FItems do
  begin
    var LColor := LP.Color;
    if LDoCue then
    begin
      // 가까울수록(깊이 큼) 1, 멀수록 (1-LCue) 까지 어두워짐
      // 주의: 투영이 w≈0 에서 무한대·NaN 깊이를 낼 수 있다 — NaN 계수는 ScaleBrightness 의 Round 를 거쳐
      //   엉뚱한 색이 되므로 NaN 깊이는 어둡게 하지 않고, 무한대는 범위 끝으로 자른다.
      var LNorm := (LP.Depth - LDMin) / LDSpan;
      if not IsNan(LNorm) then
      begin
        LColor := ScaleBrightness(LColor, 1 - LCue * (1 - EnsureRange(LNorm, 0.0, 1.0)));
      end;
    end;

    case LP.Kind of
      p3Triangle:
        begin
          ACanvas.BeginPath;
          ACanvas.MoveTo(LP.P0.X, LP.P0.Y);
          ACanvas.LineTo(LP.P1.X, LP.P1.Y);
          ACanvas.LineTo(LP.P2.X, LP.P2.Y);
          ACanvas.ClosePath;
          ACanvas.FillPath(LColor);
        end;

      p3Marker:
        begin
          // 구(sphere) 음영 — ECharts-GL 처럼 입체감. 작은 점은 단일 채움(성능).
          var LMR := LP.Radius;
          if LMR < 2.8 then
          begin
            ACanvas.FillCircle(LP.P0.X, LP.P0.Y, LMR, LColor);
          end
          else
          begin
            // 좌상단 광원 가정: 림(어둡게, 하단 그림자) → 몸통(원색, 중심 보존) → 하이라이트(좌상, 밝게).
            var LMOff := LMR * 0.32;
            ACanvas.FillCircle(LP.P0.X, LP.P0.Y, LMR, ScaleBrightness(LColor, 0.6));
            ACanvas.FillCircle(LP.P0.X - LMOff * 0.5, LP.P0.Y - LMOff * 0.5, LMR * 0.80, LColor);
            ACanvas.FillCircle(LP.P0.X - LMOff, LP.P0.Y - LMOff, LMR * 0.42,
              ScaleBrightness(LColor, 1.45));
          end;
        end;

      p3Line:
        begin
          ACanvas.DrawLine(LP.P0.X, LP.P0.Y, LP.P1.X, LP.P1.Y, LColor, LP.Width);
        end;
    end;
  end;
end;
{$ENDREGION}

end.
