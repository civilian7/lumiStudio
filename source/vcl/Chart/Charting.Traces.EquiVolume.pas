/// <summary>equivolume 트레이스 — 캔들 박스 폭이 거래량(Volume)에 비례.
/// O/H/L/C + Volume 입력. 상승/하락 색. X 위치는 누적 폭으로 배치. 'equivolume' 자가 등록.</summary>
unit Charting.Traces.EquiVolume;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>equivolume 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartEquiVolumeRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>OHLC 봉을 상승·하락 색으로 그린다. X 위치는 누적 폭으로 배치한다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  Charting.Types,
  Charting.Color;
{$ENDREGION}


{$REGION 'TChartEquiVolumeRenderer'}
procedure TChartEquiVolumeRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LN := Min(Length(ATrace.Finance.Open), Min(Length(ATrace.Finance.Close), Length(ATrace.Finance.Volume)));
  LN := Min(LN, Min(Length(ATrace.Finance.High), Length(ATrace.Finance.Low)));
  if LN = 0 then
  begin
    Exit;
  end;

  // NaN 거래량은 합산·폭 계산 모두에서 0 취급 — Max(0, NaN)=NaN 이라 합계 전체가 오염된다.
  var LTotalVol: Double := 0;
  for var I := 0 to LN - 1 do
  begin
    if not IsNan(ATrace.Finance.Volume[I]) then
    begin
      LTotalVol := LTotalVol + Max(0, ATrace.Finance.Volume[I]);
    end;
  end;

  if LTotalVol <= 0 then
  begin
    Exit;
  end;

  var LPlot := ACtx.PlotRect;
  var LPenX := LPlot.Left;
  for var I := 0 to LN - 1 do
  begin
    var LVol := ATrace.Finance.Volume[I];
    if IsNan(LVol) or (LVol < 0) then
    begin
      LVol := 0;
    end;

    var LW := LPlot.Width * (LVol / LTotalVol);
    var LUp := ATrace.Finance.Close[I] >= ATrace.Finance.Open[I];
    var LColor := CP_DOWN_COLOR;
    if LUp then
    begin
      LColor := CP_UP_COLOR;
    end;

    // 박스: 고저(H~L) 세로, 폭은 거래량 비례
    var LTop := ACtx.YScale.Map(ATrace.Finance.High[I]);
    var LBot := ACtx.YScale.Map(ATrace.Finance.Low[I]);
    ACanvas.FillRect(TRectF.Create(LPenX + 1, LTop, LPenX + LW - 1, LBot), LColor);
    LPenX := LPenX + LW;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('equivolume', TChartEquiVolumeRenderer.Create,
    [cptHighLowDomain]);

end.
