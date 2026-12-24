unit ChartBaseTests;

{ vclchartbase by itself: it draws prices over their volume, and the program does not load vclchart. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  fpcunit,
  testregistry,
  Winapi.Windows,
  Vcl.Canvas,
  Vcl.Svg,
  Charting.Types,
  Charting.Figure,
  Charting.Pipeline,
  Charting.Panes,
  { their units register the renderers }
  Charting.Traces.Scatter,
  Charting.Traces.Bar,
  Charting.Traces.Candlestick;
{$ENDREGION}

type
  TChartBaseTests = class(TTestCase)
  published
    procedure Prices_OverTheirVolume;
    procedure ChartPackage_IsNotLoaded;
  end;

implementation

procedure TChartBaseTests.Prices_OverTheirVolume;
begin
  var LPrices := TChartFigure.Create;
  var LVolumes := TChartFigure.Create;
  var LCanvas := TSvgCanvas.Create(640, 400);
  try
    LPrices.AddCandlestick([0, 1, 2], [10, 12, 11], [13, 14, 12], [9, 11, 8], [12, 11, 9]);
    LPrices.AddScatter([0, 1, 2], [11, 12, 10]);
    LVolumes.AddBar([0, 1, 2], [500, 900, 700]);
    LCanvas.BeginDraw;
    var LInfos := TChartPanes.Render([LPrices, LVolumes], [3, 1], LCanvas, TRectF.Create(20, 20, 620, 380));
    LCanvas.EndDraw;
    AssertEquals('two panes', 2, Length(LInfos));
    AssertTrue('the prices are in their range', (LInfos[0].YMin <= 8) and (LInfos[0].YMax >= 14));
    AssertTrue('the volume too', LInfos[1].YMax >= 900);
    AssertEquals('one under the other', LInfos[0].PlotRect.Left, LInfos[1].PlotRect.Left, 0.01);
  finally
    LCanvas.Free;
    LVolumes.Free;
    LPrices.Free;
  end;
end;

procedure TChartBaseTests.ChartPackage_IsNotLoaded;
begin
  AssertTrue('the shared part', GetModuleHandleW('vclchartbase.fpl') <> 0);
  AssertTrue('not the chart control', GetModuleHandleW('vclchart.fpl') = 0);
end;

initialization
  RegisterTest(TChartBaseTests);

end.
