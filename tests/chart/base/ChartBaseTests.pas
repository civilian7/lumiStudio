unit ChartBaseTests;

{ vclchartbase by itself: it draws prices over their volume, and the program does not load vclchart. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Classes,
  fpcunit,
  testregistry,
  Winapi.Windows,
  Vcl.Canvas,
  Vcl.Svg,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.ChartControl,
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
    procedure Control_KeepsItsPicture;
  end;

  { a chart that counts its drawings: a red ground, and a blue square over it }
  TCountingChart = class(TChartControl)
  protected
    procedure PaintGround(const ACanvas: TCanvasBase; AWidth, AHeight: Single); override;
    procedure PaintOver(const ACanvas: TCanvasBase; AWidth, AHeight: Single); override;
    function HasOver: Boolean; override;
  public
    Grounds: Integer;
    Overs: Integer;
    IsOverOn: Boolean;
    procedure PaintOn(AScreen: TD2DBitmapCanvas);
    procedure OverChanged;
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

{$REGION 'TCountingChart'}
procedure TCountingChart.PaintGround(const ACanvas: TCanvasBase; AWidth, AHeight: Single);
begin
  Inc(Grounds);
  ACanvas.Clear(TColorArgb.FromArgb(255, 255, 0, 0));
end;

procedure TCountingChart.PaintOver(const ACanvas: TCanvasBase; AWidth, AHeight: Single);
begin
  Inc(Overs);
  ACanvas.FillRect(TRectF.Create(10, 10, 30, 30), TColorArgb.FromArgb(255, 0, 0, 255));
end;

function TCountingChart.HasOver: Boolean;
begin
  Result := IsOverOn;
end;

procedure TCountingChart.PaintOn(AScreen: TD2DBitmapCanvas);
begin
  AScreen.BeginDraw;
  try
    DoPaintD2D(AScreen);
  finally
    AScreen.EndDraw;
  end;
end;

procedure TCountingChart.OverChanged;
begin
  InvalidateOver;
end;
{$ENDREGION}

{ the picture is drawn once and kept: what follows the mouse is drawn over it }
procedure TChartBaseTests.Control_KeepsItsPicture;
const
  RED = $FFFF0000;
  BLUE = $FF0000FF;
begin
  var LChart := TCountingChart.Create(nil);
  var LScreen := TD2DBitmapCanvas.Create(200, 100);
  try
    LChart.SetBounds(0, 0, 200, 100);
    LChart.PaintOn(LScreen);
    LChart.PaintOn(LScreen);
    AssertEquals('drawn once', 1, LChart.Grounds);
    AssertEquals('nothing over it', 0, LChart.Overs);
    AssertEquals('the picture', IntToHex(RED, 8), IntToHex(LScreen.SnapshotPixel(20, 20), 8));

    LChart.IsOverOn := True;
    LChart.OverChanged;
    LChart.PaintOn(LScreen);
    LChart.OverChanged;
    LChart.PaintOn(LScreen);
    AssertEquals('the picture is kept', 1, LChart.Grounds);
    AssertEquals('what is over it is drawn each time', 2, LChart.Overs);
    AssertEquals('the square', IntToHex(BLUE, 8), IntToHex(LScreen.SnapshotPixel(20, 20), 8));
    AssertEquals('the picture beside it', IntToHex(RED, 8), IntToHex(LScreen.SnapshotPixel(100, 50), 8));

    LChart.IsOverOn := False;
    LChart.OverChanged;
    LChart.PaintOn(LScreen);
    AssertEquals('the square is gone', IntToHex(RED, 8), IntToHex(LScreen.SnapshotPixel(20, 20), 8));
    AssertEquals('and the picture was not drawn for it', 1, LChart.Grounds);

    LChart.Invalidate;
    LChart.PaintOn(LScreen);
    AssertEquals('drawn again when asked', 2, LChart.Grounds);

    LChart.SetBounds(0, 0, 160, 100);
    LChart.PaintOn(LScreen);
    AssertEquals('and for another size', 3, LChart.Grounds);
  finally
    LScreen.Free;
    LChart.Free;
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
