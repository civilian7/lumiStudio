unit ChartRenderTests;

{ What the chart pipelines draw, recorded call by call: ranges, axis labels, and where the marks land. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Math,
  System.Classes,
  fpcunit,
  testregistry,
  Vcl.Canvas,
  Vcl.Svg,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Core.Figure,
  Vcl.Chart.Traces.All,  { registers the renderers: without it nothing is drawn (LUMI0010 does not know) }
  Vcl.Chart.Render.Pipeline,
  Vcl.Chart.Render.Pipeline3D;
{$ENDREGION}

type
  TDrawnText = record
    Text: string;
    X: Single;
    Y: Single;
    Angle: Single;
    Size: TSizeF;
    function Bounds: TRectF;
  end;

  { an SVG canvas that remembers its calls }
  TProbeCanvas = class(TSvgCanvas)
  public
    Texts: TArray<TDrawnText>;
    Circles: TArray<TPointF>;
    Rects: TArray<TRectF>;
    procedure DrawText(const AText: string; AX, AY: Single; const AColor: TColorArgb; AAlign: TAlignment = taLeftJustify;
      AAngle: Single = 0); override;
    procedure FillCircle(ACX, ACY, AR: Single; const AColor: TColorArgb); override;
    procedure FillRect(const ARect: TRectF; const AColor: TColorArgb); override;
    function Find(const AText: string): Integer;
  end;

  TSuffixFormatter = class(TInterfacedObject, IChartValueFormatter)
  public
    function FormatValue(AValue: Double; AIndex: Integer; const ADefault: string): string;
  end;

  TChartRenderTests = class(TTestCase)
  strict private
    FFigure: TChartFigure;
    FCanvas: TProbeCanvas;
    FInfo: TChartPlotInfo;
    procedure Draw;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Waterfall_RangeFollowsTheRunningTotal;
    procedure Area_BaseIsAPosition;
    procedure Bar_BaseIsStillAdded;
    procedure SecondaryAxes_FormatTheirLabels;
    procedure Beeswarm_DotsDoNotOverlapNorDrift;
    procedure Sankey_EveryColumnFits;
    procedure RotatedLabels_StayBelowTheAxis;
    procedure Scene3D_DrawsTheTitle;
    procedure Toolbox_IconsDiffer;
  end;

implementation

const
  CANVAS_WIDTH = 640;
  CANVAS_HEIGHT = 400;

{$REGION 'TDrawnText'}
{ the box of a centered text turned about the middle of its top edge }
function TDrawnText.Bounds: TRectF;
begin
  Result := TRectF.Create(1e9, 1e9, -1e9, -1e9);
  var LSin := Sin(DegToRad(Angle));
  var LCos := Cos(DegToRad(Angle));
  for var I := 0 to 3 do
  begin
    var LDx := IfThen(Odd(I), 0.5, -0.5) * Size.cx;
    var LDy := IfThen(I >= 2, 1.0, 0.0) * Size.cy;
    var LX := X + LDx * LCos - LDy * LSin;
    var LY := Y + LDx * LSin + LDy * LCos;
    Result.Left := Min(Result.Left, LX);
    Result.Right := Max(Result.Right, LX);
    Result.Top := Min(Result.Top, LY);
    Result.Bottom := Max(Result.Bottom, LY);
  end;
end;
{$ENDREGION}

{$REGION 'TProbeCanvas'}
procedure TProbeCanvas.DrawText(const AText: string; AX, AY: Single; const AColor: TColorArgb; AAlign: TAlignment;
  AAngle: Single);
begin
  inherited DrawText(AText, AX, AY, AColor, AAlign, AAngle);
  var LDrawn := Default(TDrawnText);
  LDrawn.Text := AText;
  LDrawn.X := AX;
  LDrawn.Y := AY;
  LDrawn.Angle := AAngle;
  var LMeasured := MeasureText(AText);
  LDrawn.Size.cx := LMeasured.Width;
  LDrawn.Size.cy := LMeasured.Height;
  Texts := Texts + [LDrawn];
end;

procedure TProbeCanvas.FillCircle(ACX, ACY, AR: Single; const AColor: TColorArgb);
begin
  inherited FillCircle(ACX, ACY, AR, AColor);
  Circles := Circles + [PointF(ACX, ACY)];
end;

procedure TProbeCanvas.FillRect(const ARect: TRectF; const AColor: TColorArgb);
begin
  inherited FillRect(ARect, AColor);
  Rects := Rects + [ARect];
end;

function TProbeCanvas.Find(const AText: string): Integer;
begin
  for var I := 0 to High(Texts) do
  begin
    if Texts[I].Text = AText then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;
{$ENDREGION}

function TSuffixFormatter.FormatValue(AValue: Double; AIndex: Integer; const ADefault: string): string;
begin
  Result := Format('#%d=%g', [AIndex, AValue]);
end;

{$REGION 'TChartRenderTests'}
procedure TChartRenderTests.SetUp;
begin
  FFigure := TChartFigure.Create;
end;

procedure TChartRenderTests.TearDown;
begin
  FreeAndNil(FCanvas);
  FreeAndNil(FFigure);
end;

procedure TChartRenderTests.Draw;
begin
  FreeAndNil(FCanvas);
  FCanvas := TProbeCanvas.Create(CANVAS_WIDTH, CANVAS_HEIGHT);
  FCanvas.BeginDraw;
  try
    if TChartPipeline3D.HasSceneTraces(FFigure) then
    begin
      TChartPipeline3D.Render(FFigure, FCanvas, CANVAS_WIDTH, CANVAS_HEIGHT);
    end
    else
    begin
      FInfo := TChartPipeline.Render(FFigure, FCanvas, CANVAS_WIDTH, CANVAS_HEIGHT);
    end;
  finally
    FCanvas.EndDraw;
  end;
end;

procedure TChartRenderTests.Waterfall_RangeFollowsTheRunningTotal;
begin
  FFigure.AddWaterfall([0, 1, 2, 3], [100, 80, -30, 50]);
  Draw;
  AssertTrue('top ' + FloatToStr(FInfo.YMax), (FInfo.YMax >= 200) and (FInfo.YMax < 400));
  AssertEquals('bottom', 0.0, FInfo.YMin, 1e-9);
end;

procedure TChartRenderTests.Area_BaseIsAPosition;
begin
  FFigure.AddArea([0, 1, 2], [110, 120, 130]).Base := [100, 100, 100];
  Draw;
  AssertTrue('top ' + FloatToStr(FInfo.YMax), (FInfo.YMax >= 130) and (FInfo.YMax < 200));
  AssertTrue('bottom ' + FloatToStr(FInfo.YMin), FInfo.YMin <= 100);
end;

procedure TChartRenderTests.Bar_BaseIsStillAdded;
begin
  FFigure.AddBar([0, 1, 2], [110, 120, 130]).Base := [100, 100, 100];
  Draw;
  AssertTrue('top ' + FloatToStr(FInfo.YMax), FInfo.YMax >= 230);
end;

procedure TChartRenderTests.SecondaryAxes_FormatTheirLabels;
begin
  FFigure.AddScatter([0, 1, 2], [0, 5, 10]);
  var LSecond := FFigure.AddScatter([0, 1, 2], [0, 50, 100]);
  LSecond.VAxis := cvaRight;
  LSecond.HAxis := chaTop;
  FFigure.Layout.YAxisRight.SetRange(0, 100);
  FFigure.Layout.YAxisRight.LabelFormat := '{value} percent';
  FFigure.Layout.XAxisTop.SetRange(0, 2);
  FFigure.Layout.XAxisTop.LabelFormatter := TSuffixFormatter.Create;
  Draw;
  AssertTrue('right label', FCanvas.Find('100 percent') >= 0);
  AssertTrue('top label', FCanvas.Find('#0=0') >= 0);
  var LLabel := FCanvas.Texts[FCanvas.Find('100 percent')];
  AssertTrue('right label is inside the canvas', LLabel.X + LLabel.Size.cx <= CANVAS_WIDTH);
end;

procedure TChartRenderTests.Beeswarm_DotsDoNotOverlapNorDrift;
begin
  var LValues: TArray<Double> := nil;
  for var I := 0 to 119 do
  begin
    LValues := LValues + [I * 0.5];
  end;

  FFigure.AddBeeswarm([0, 1], [LValues, LValues]);
  Draw;
  AssertEquals('dots', 240, Length(FCanvas.Circles));
  var LCenter := FCanvas.Circles[0].X;
  for var I := 0 to 119 do
  begin
    var LDrift := Abs(FCanvas.Circles[I].X - LCenter);
    AssertTrue('dot ' + IntToStr(I) + ' is ' + FloatToStr(LDrift) + ' px away', LDrift < 40);
    for var J := 0 to I - 1 do
    begin
      var LDistance := Hypot(FCanvas.Circles[I].X - FCanvas.Circles[J].X, FCanvas.Circles[I].Y - FCanvas.Circles[J].Y);
      AssertTrue(Format('dots %d and %d are %.1f px apart', [J, I, LDistance]), LDistance >= 6);
    end;
  end;
end;

procedure TChartRenderTests.Sankey_EveryColumnFits;
begin
  // one source, forty targets; two of them are tiny
  var LSources: TArray<Double> := nil;
  var LTargets: TArray<Double> := nil;
  var LFlows: TArray<Double> := nil;
  for var I := 1 to 40 do
  begin
    LSources := LSources + [0];
    LTargets := LTargets + [I];
    LFlows := LFlows + [IfThen(I <= 2, 0.001, 10.0)];
  end;

  FFigure.AddSankey(LSources, LTargets, LFlows);
  Draw;
  var LNodes := 0;
  for var LRect in FCanvas.Rects do
  begin
    if Abs(LRect.Width - 14) < 0.01 then
    begin
      Inc(LNodes);
      AssertTrue('node bottom ' + FloatToStr(LRect.Bottom), LRect.Bottom <= FInfo.PlotRect.Bottom + 0.01);
      AssertTrue('node is visible', LRect.Height > 1);
    end;
  end;

  AssertEquals('nodes', 41, LNodes);
end;

procedure TChartRenderTests.RotatedLabels_StayBelowTheAxis;
const
  ANGLES: array[0..4] of Single = (0, 45, 90, -60, 180);
begin
  FFigure.AddScatter([0, 1, 2], [0, 5, 10]);
  FFigure.Layout.XAxis.SetRange(0, 2);
  FFigure.Layout.XAxis.LabelFormat := 'category {value}';
  FFigure.Layout.XAxis.Title := 'the title';
  for var I := 0 to High(ANGLES) do
  begin
    FFigure.Layout.XAxis.LabelAngle := ANGLES[I];
    Draw;
    var LTitle := FCanvas.Texts[FCanvas.Find('the title')].Bounds;
    var LLabels := 0;
    for var LDrawn in FCanvas.Texts do
    begin
      if LDrawn.Text.StartsWith('category') then
      begin
        Inc(LLabels);
        var LWhere := Format('%s at %g: ', [LDrawn.Text, ANGLES[I]]);
        AssertTrue(LWhere + 'over the plot', LDrawn.Bounds.Top >= FInfo.PlotRect.Bottom);
        AssertTrue(LWhere + 'over the title', LDrawn.Bounds.Bottom <= LTitle.Top + 0.5);
      end;
    end;

    AssertTrue('labels', LLabels >= 3);
    AssertTrue('title is inside the canvas', LTitle.Bottom <= CANVAS_HEIGHT);
  end;
end;

procedure TChartRenderTests.Scene3D_DrawsTheTitle;
begin
  FFigure.AddSurface3D([[0, 1], [2, 3]]);
  FFigure.Layout.Title := 'a surface';
  FFigure.Layout.Subtitle := 'and more';
  Draw;
  AssertTrue('title', FCanvas.Find('a surface') >= 0);
  AssertTrue('subtitle', FCanvas.Find('and more') >= 0);
end;

procedure TChartRenderTests.Toolbox_IconsDiffer;
const
  TOOLS: array[0..5] of string = ('saveAsImage', 'dataView', 'magicType', 'restore', 'dataZoom', 'brush');
begin
  FFigure.AddScatter([0, 1], [0, 1]);
  var LSeen := TStringList.Create;
  try
    for var LTool in TOOLS do
    begin
      FFigure.Layout.ToolboxTools := [LTool];
      Draw;
      var LSvg := FCanvas.AsSvg;
      AssertEquals(LTool + ' looks like another tool', -1, LSeen.IndexOf(LSvg));
      LSeen.Add(LSvg);
    end;
  finally
    LSeen.Free;
  end;
end;
{$ENDREGION}

initialization
  RegisterTest(TChartRenderTests);

end.
