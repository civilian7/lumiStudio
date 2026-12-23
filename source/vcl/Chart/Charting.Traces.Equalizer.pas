/// <summary>equalizer 트레이스 — 세로 막대를 LED 세그먼트(칸)로 분할해 값 높이까지 채운다.
/// 오디오 이퀄라이저 룩. 세그먼트 높이·간격은 픽셀 고정. X=위치, Y=값. 'equalizer' 자가 등록.</summary>
unit Charting.Traces.Equalizer;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>equalizer 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartEqualizerRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>점마다 픽셀 고정 높이의 세그먼트를 쌓아 이퀄라이저 막대를 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.Math,
  Charting.Types,
  Charting.Traces.Common;
{$ENDREGION}

const
  CP_SEG_H = 11;    // 세그먼트(칸) 높이(px)
  CP_SEG_GAP = 3;   // 칸 사이 간격(px)

{$REGION 'TChartEqualizerRenderer'}
procedure TChartEqualizerRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Y));
  if LCount = 0 then
  begin
    Exit;
  end;

  var LHalfPx := CPBandPx(ACtx.XScale, ATrace.X, LCount) * 0.4;
  if LHalfPx < 1 then
  begin
    LHalfPx := 1;
  end;

  var LBaselinePx := ACtx.YScale.Map(0);

  for var I := 0 to LCount - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) then
    begin
      Continue;
    end;

    var LCx := ACtx.XScale.Map(ATrace.X[I]);
    var LTopPx := ACtx.YScale.Map(ATrace.Y[I]);
    if not (CPIsFinite(LCx) and CPIsFinite(LTopPx) and CPIsFinite(LBaselinePx)) then
    begin
      Continue;
    end;

    // 주의: 칸은 plot 안에서만 쌓는다 — 값이 축 범위를 크게 넘으면(1e9, 무한) 14px 씩 끝없이 FillRect 한다.
    LTopPx := Max(LTopPx, ACtx.PlotRect.Top);

    var LBarColor := ATrace.Fill.Color;
    if (I <= High(ATrace.Marker.ColorArray)) and (ATrace.Marker.ColorArray[I] <> SCArgb(0)) then
    begin
      LBarColor := ATrace.Marker.ColorArray[I];
    end;

    // 아래(baseline)에서 위(값)로 칸을 쌓는다. 값 높이를 넘는 칸은 그리지 않는다.
    var LSegTop := LBaselinePx - CP_SEG_H;
    if LSegTop > ACtx.PlotRect.Bottom then
    begin
      // 기준선이 plot 아래 멀리 있으면 보이지 않는 칸을 건너뛴다(칸 격자는 기준선에 맞춘 채로).
      LSegTop := LSegTop - Floor((LSegTop - ACtx.PlotRect.Bottom) / (CP_SEG_H + CP_SEG_GAP)) * (CP_SEG_H + CP_SEG_GAP);
    end;

    while LSegTop >= LTopPx do
    begin
      ACanvas.FillRect(TRectF.Create(LCx - LHalfPx, LSegTop, LCx + LHalfPx, LSegTop + CP_SEG_H),
        LBarColor);
      LSegTop := LSegTop - (CP_SEG_H + CP_SEG_GAP);
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('equalizer', TChartEqualizerRenderer.Create,
    [cptBarLike, cptFilledSwatch]);

end.
