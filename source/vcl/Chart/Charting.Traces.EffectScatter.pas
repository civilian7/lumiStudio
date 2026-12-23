/// <summary>effectscatter 트레이스 렌더러 — 리플(파문) 애니메이션 산점.
/// 각 점에 확장하는 링 여러 개(위상 차)를 그려 강조. 위상은 ACtx.AnimPhase(0..1 순환).
/// 정적 프레임에서도 서로 다른 확장 단계의 링이 동시에 보인다. 'effectscatter' 자가 등록.</summary>
unit Charting.Traces.EffectScatter;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>effectscatter 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartEffectScatterRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>각 점에 위상이 다른 확장 링 여러 개를 그린다. 위상은 ACtx.AnimPhase 로 정한다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Charting.Types,
  Charting.Traces.Common;
{$ENDREGION}

const
  CP_ES_RINGS = 3;     // 동시 표시 링 수
  CP_ES_MAXR = 18;     // 최대 확장 반경(px)

{$REGION 'TChartEffectScatterRenderer'}
procedure TChartEffectScatterRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LN := Min(Length(ATrace.X), Length(ATrace.Y));
  if LN = 0 then
  begin
    Exit;
  end;

  var LBase := ATrace.Marker.Color;
  var LRgb := LBase.Value and $00FFFFFF;
  var LR0 := ATrace.Marker.Size * 0.5;
  if LR0 < 3 then
  begin
    LR0 := 4;
  end;

  var LPhase := ACtx.AnimPhase;

  for var I := 0 to LN - 1 do
  begin
    if IsNan(ATrace.X[I]) or IsNan(ATrace.Y[I]) then
    begin
      Continue;
    end;

    var LPx := ACtx.XScale.Map(ATrace.X[I]);
    var LPy := ACtx.YScale.Map(ATrace.Y[I]);

    // 확장 링(위상 차) — 안쪽이 진하고 바깥이 옅게
    for var K := 0 to CP_ES_RINGS - 1 do
    begin
      var LFrac := Frac(LPhase + K / CP_ES_RINGS);
      var LRR := LR0 + LFrac * CP_ES_MAXR;
      var LAlpha := Round((1 - LFrac) * 180);
      var LRingColor := SCArgb((Cardinal(LAlpha) shl 24) or LRgb);
      CPStrokeCircle(ACanvas, LPx, LPy, LRR, LRingColor, 1.5);
    end;

    // 베이스 마커
    ACanvas.FillCircle(LPx, LPy, LR0, LBase);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('effectscatter', TChartEffectScatterRenderer.Create,
    [cptCycleAnimation]);

end.
