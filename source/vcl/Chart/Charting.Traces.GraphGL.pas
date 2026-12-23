/// <summary>graphgl 트레이스 렌더러 — 대용량 네트워크(수천 노드/엣지). 데이터 불필요:
/// 내부에서 클러스터형 그래프를 결정적 생성(커뮤니티 구조), 엣지·노드를 CPU 픽셀버퍼 2장에
/// 누적해 DrawPixels 로 blit(엣지는 옅게, 노드는 진하게). O(N²) 레이아웃 없이 즉시 배치.
/// (ECharts graphGL 의 CPU 등가물). 'graphgl' 자가 등록.</summary>
unit Charting.Traces.GraphGL;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>graphgl 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartGraphGLRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>결정적으로 만든 클러스터 그래프를 엣지용·노드용 픽셀버퍼에 누적해 blit 한다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Types,
  Charting.Types,
  Charting.Color,
  Charting.PixelBuffer;
{$ENDREGION}

const
  CP_GGL_NODES = 2200;
  CP_GGL_CLUSTERS = 7;
  CP_GGL_EDGES = 4200;
  CP_GGL_EDGE_COLOR: TChartColor = (Value: $FF7090C0);

{$REGION 'TChartGraphGLRenderer'}
procedure TChartGraphGLRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
var
  LSeed: Cardinal;

  function NextF: Double;
  begin
    LSeed := LSeed xor (LSeed shl 13);
    LSeed := LSeed xor (LSeed shr 17);
    LSeed := LSeed xor (LSeed shl 5);
    Result := LSeed / 4294967295.0;
  end;

  function Gauss: Double;
  begin
    var LU1 := NextF;
    if LU1 < 1E-9 then
    begin
      LU1 := 1E-9;
    end;

    Result := Sqrt(-2 * Ln(LU1)) * Cos(2 * Pi * NextF);
  end;

begin
  var LPlot := ACtx.PlotRect;
  var LW := Round(LPlot.Width);
  var LH := Round(LPlot.Height);
  if (LW <= 0) or (LH <= 0) then
  begin
    Exit;
  end;

  LSeed := 88172645;

  // 클러스터 중심
  var LCx: TArray<Double>;
  var LCy: TArray<Double>;
  SetLength(LCx, CP_GGL_CLUSTERS);
  SetLength(LCy, CP_GGL_CLUSTERS);
  for var C := 0 to CP_GGL_CLUSTERS - 1 do
  begin
    LCx[C] := 0.12 + 0.76 * NextF;
    LCy[C] := 0.12 + 0.76 * NextF;
  end;

  // 노드 위치(클러스터별 가우시안) + 소속
  var LNx: TArray<Double>;
  var LNy: TArray<Double>;
  var LNc: TArray<Integer>;
  SetLength(LNx, CP_GGL_NODES);
  SetLength(LNy, CP_GGL_NODES);
  SetLength(LNc, CP_GGL_NODES);
  for var N := 0 to CP_GGL_NODES - 1 do
  begin
    var LC := N mod CP_GGL_CLUSTERS;
    LNc[N] := LC;
    LNx[N] := EnsureRange(LCx[LC] + Gauss * 0.06, 0.01, 0.99);
    LNy[N] := EnsureRange(LCy[LC] + Gauss * 0.06, 0.01, 0.99);
  end;

  var LEdgeBuf := TChartPixelBuffer.Create(LW, LH);
  var LNodeBuf := TChartPixelBuffer.Create(LW, LH);
  try
    // 엣지 — 대부분 같은 클러스터 내(커뮤니티), 가끔 클러스터 간
    for var E := 0 to CP_GGL_EDGES - 1 do
    begin
      var LA := Round(NextF * (CP_GGL_NODES - 1));
      var LB: Integer;
      if NextF < 0.85 then
      begin
        // 같은 클러스터의 다른 노드
        repeat
          LB := Round(NextF * (CP_GGL_NODES - 1));
        until LNc[LB] = LNc[LA];
      end
      else
      begin
        LB := Round(NextF * (CP_GGL_NODES - 1));
      end;

      LEdgeBuf.AddLine(LNx[LA] * LW, LNy[LA] * LH, LNx[LB] * LW, LNy[LB] * LH, 1);
    end;

    // 노드
    for var N := 0 to CP_GGL_NODES - 1 do
    begin
      LNodeBuf.AddPoint(LNx[N] * LW, LNy[N] * LH, 6);
    end;

    ACanvas.DrawPixels(LPlot, LEdgeBuf.ToRgba(CP_GGL_EDGE_COLOR, 28), LW, LH, False);
    ACanvas.DrawPixels(LPlot, LNodeBuf.ToRgba(ATrace.Marker.Color, 40), LW, LH, False);
  finally
    LNodeBuf.Free;
    LEdgeBuf.Free;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('graphgl', TChartGraphGLRenderer.Create, [cptNonCartesian]);

end.
