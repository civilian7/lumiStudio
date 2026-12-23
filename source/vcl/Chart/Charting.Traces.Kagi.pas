/// <summary>kagi 트레이스 — 종가(Y)를 BoxSize(반전폭) Kagi 선으로 변환해 계단형 선으로 그린다.
/// 양선(굵게)/음선(얇게) 구분. 'kagi' 자가 등록.</summary>
unit Charting.Traces.Kagi;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>kagi 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartKagiRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>KagiLines 로 만든 점열을 계단형 선으로 잇는다. 굵은 구간은 두께 3, 나머지는 1 로 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  Charting.Types,
  Charting.Finance;
{$ENDREGION}

const
  KAGI_COLOR: TChartColor = (Value: $FF333333);

{$REGION 'TChartKagiRenderer'}
procedure TChartKagiRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LPts := KagiLines(ATrace.Y, ATrace.Finance.BoxSize);
  if Length(LPts) < 2 then
  begin
    Exit;
  end;

  // 정점 i 를 x=i 에, 계단형(수직 이동 후 수평 이동)으로 연결
  for var I := 0 to High(LPts) - 1 do
  begin
    var LX0 := ACtx.XScale.Map(I);
    var LX1 := ACtx.XScale.Map(I + 1);
    var LY0 := ACtx.YScale.Map(LPts[I].Price);
    var LY1 := ACtx.YScale.Map(LPts[I + 1].Price);
    var LWidth: Single := 1;
    if LPts[I + 1].Thick then
    begin
      LWidth := 3;
    end;

    // 수직 (현재 x 에서 다음 가격까지) + 수평 (다음 x 로)
    ACanvas.DrawLine(LX0, LY0, LX0, LY1, KAGI_COLOR, LWidth);
    ACanvas.DrawLine(LX0, LY1, LX1, LY1, KAGI_COLOR, LWidth);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('kagi', TChartKagiRenderer.Create);

end.
