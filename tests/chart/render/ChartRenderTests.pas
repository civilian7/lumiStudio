unit ChartRenderTests;

{ What the chart pipelines draw, recorded call by call: ranges, axis labels, and where the marks land. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Math,
  System.Classes,
  System.DateUtils,
  fpcunit,
  testregistry,
  Vcl.Canvas,
  Vcl.Svg,
  Vcl.Direct2D,
  Charting.Types,
  Charting.Trace,
  Charting.Figure,
  Charting.TimeScale,
  Charting.Json,
  Charting.Finance,
  Charting.Candles,
  Charting.Traces.Scatter,  { their units register the renderers }
  Charting.Traces.Bar,
  Charting.Traces.Area,
  Charting.Traces.BarRange,
  Charting.Traces.AreaRange,
  Charting.Traces.Candlestick,
  Charting.Traces.OHLC,
  Charting.Traces.Pie,
  Charting.Interaction,
  Charting.Pipeline,
  Charting.Panes,
  Charting.Pipeline3D;
{$ENDREGION}

type
  TDrawnText = record
    Text: string;
    X: Single;
    Y: Single;
    Angle: Single;
    Align: TAlignment;
    Size: TSizeF;
    function Bounds: TRectF;
  end;

  TDrawnLine = record
    FromPoint: TPointF;
    ToPoint: TPointF;
    Color: TColorArgb;
    Width: Single;
  end;

  { an SVG canvas that remembers its calls }
  TProbeCanvas = class(TSvgCanvas)
  public
    Texts: TArray<TDrawnText>;
    Circles: TArray<TPointF>;
    Rects: TArray<TRectF>;
    Lines: TArray<TDrawnLine>;
    Path: TArray<TPointF>;
    Paths: TArray<TArray<TPointF>>;
    Strokes: TArray<TArray<TPointF>>;
    procedure StrokePath(const AColor: TColorArgb; AWidth: Single); override;
    procedure DrawLine(AX1, AY1, AX2, AY2: Single; const AColor: TColorArgb; AWidth: Single); override;
    procedure BeginPath; override;
    procedure MoveTo(AX, AY: Single); override;
    procedure LineTo(AX, AY: Single); override;
    procedure BezierTo(AX1, AY1, AX2, AY2, AX3, AY3: Single); override;
    procedure FillPath(const AColor: TColorArgb); override;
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
    procedure Area_BaseIsAPosition;
    procedure Bar_BaseIsStillAdded;
    procedure SecondaryAxes_FormatTheirLabels;
    procedure RotatedLabels_StayBelowTheAxis;
    procedure RotatedLabels_BesideTheVerticalAxis;
    procedure RotatedLabels_KeepMoreCategories;
    procedure DataLabels_TakeTheirFont;
    procedure Toolbox_IconsDiffer;
    procedure DataZoom_WindowsEveryAxis;
    procedure PointFigure_ColumnsStartBesideTheLast;
    procedure Bar_WidthRatio;
    procedure Pie_LabelFontSize;
    procedure Scatter_TranslucentFillKeepsItsBorder;
    procedure DateTicks_ByTheWeek;
    procedure Svg_TextSitsOnItsBaseline;
    procedure HorizontalAxes_ChangeSides;
    procedure Legend_AboveTheAxisAtTheTop;
    procedure Panes_ShareTheirAcross;
    procedure Panes_TheirSplitter;
    procedure HitIndex_FindsWhatLookingAtAllFinds;
    procedure Line_ManyPointsAreThinnedByThePixel;
    procedure Line_ThatTurnsBackIsKept;
    procedure Bar_ManyBarsShareAPixel;
    procedure Bar_ManyBarsAcrossShareAPixel;
    procedure Candlestick_ManyCandlesShareAPixel;
    procedure Candle_OneHandDrawsEveryShape;
    procedure Renko_OneCountForBothCharts;
    procedure Stack_SharesOfAHundred;
    procedure Sparkline_NothingButTheLine;
    procedure Legend_TellsWhereItsItemsAre;
    procedure Legend_WrapsWhenTooNarrow;
    procedure Title_TellsWhereItIs;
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
  LDrawn.Align := AAlign;
  var LMeasured := MeasureText(AText);
  LDrawn.Size.cx := LMeasured.Width;
  LDrawn.Size.cy := LMeasured.Height;
  Texts := Texts + [LDrawn];
end;

procedure TProbeCanvas.FillCircle(ACX, ACY, AR: Single; const AColor: TColorArgb);
begin
  inherited FillCircle(ACX, ACY, AR, AColor);
  Circles := Circles + [TPointF.Create(ACX, ACY)];
end;

procedure TProbeCanvas.FillRect(const ARect: TRectF; const AColor: TColorArgb);
begin
  inherited FillRect(ARect, AColor);
  Rects := Rects + [ARect];
end;

procedure TProbeCanvas.DrawLine(AX1, AY1, AX2, AY2: Single; const AColor: TColorArgb; AWidth: Single);
begin
  inherited DrawLine(AX1, AY1, AX2, AY2, AColor, AWidth);
  var LDrawn: TDrawnLine;
  LDrawn.FromPoint := TPointF.Create(AX1, AY1);
  LDrawn.ToPoint := TPointF.Create(AX2, AY2);
  LDrawn.Color := AColor;
  LDrawn.Width := AWidth;
  Lines := Lines + [LDrawn];
end;

procedure TProbeCanvas.BeginPath;
begin
  inherited BeginPath;
  Path := nil;
end;

procedure TProbeCanvas.MoveTo(AX, AY: Single);
begin
  inherited MoveTo(AX, AY);
  Path := Path + [TPointF.Create(AX, AY)];
end;

procedure TProbeCanvas.LineTo(AX, AY: Single);
begin
  inherited LineTo(AX, AY);
  Path := Path + [TPointF.Create(AX, AY)];
end;

procedure TProbeCanvas.BezierTo(AX1, AY1, AX2, AY2, AX3, AY3: Single);
begin
  inherited BezierTo(AX1, AY1, AX2, AY2, AX3, AY3);
  Path := Path + [TPointF.Create(AX3, AY3)];
end;

procedure TProbeCanvas.FillPath(const AColor: TColorArgb);
begin
  inherited FillPath(AColor);
  Paths := Paths + [Path];
end;

procedure TProbeCanvas.StrokePath(const AColor: TColorArgb; AWidth: Single);
begin
  inherited StrokePath(AColor, AWidth);
  Strokes := Strokes + [Path];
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

{ the angle of a vertical axis was ignored, by the labels and by the room kept for them }
procedure TChartRenderTests.RotatedLabels_BesideTheVerticalAxis;
const
  ANGLES: array[0..4] of Single = (0, 45, 90, -60, 180);
begin
  FFigure.AddScatter([0, 1, 2], [0, 5, 10]);
  FFigure.AddScatter([0, 1, 2], [0, 5, 10]).VAxis := cvaRight;
  FFigure.Layout.YAxisRight.SetRange(0, 10);
  FFigure.Layout.YAxis.LabelFormat := 'left side {value}';
  FFigure.Layout.YAxisRight.LabelFormat := 'right side {value}';
  for var I := 0 to High(ANGLES) do
  begin
    FFigure.Layout.YAxis.LabelAngle := ANGLES[I];
    FFigure.Layout.YAxisRight.LabelAngle := ANGLES[I];
    Draw;
    var LLabels := 0;
    for var LDrawn in FCanvas.Texts do
    begin
      if (ANGLES[I] <> 0) and LDrawn.Text.Contains(' side ') then
      begin
        Inc(LLabels);
        var LWhere := Format('%s at %g: ', [LDrawn.Text, ANGLES[I]]);
        AssertEquals(LWhere + 'angle', ANGLES[I], LDrawn.Angle, 0.01);
        AssertTrue(LWhere + 'over the plot', (LDrawn.Bounds.Right <= FInfo.PlotRect.Left + 0.5) or
          (LDrawn.Bounds.Left >= FInfo.PlotRect.Right - 0.5));
        AssertTrue(LWhere + 'outside the canvas', (LDrawn.Bounds.Left >= 0) and (LDrawn.Bounds.Right <= CANVAS_WIDTH));
      end;
    end;

    AssertTrue('labels', (ANGLES[I] = 0) or (LLabels >= 4));
  end;
end;

{ as many names were left out as if they were not turned }
procedure TChartRenderTests.RotatedLabels_KeepMoreCategories;

  function Named(AAngle: Single): Integer;
  begin
    FFigure.Layout.XAxis.LabelAngle := AAngle;
    Draw;
    Result := 0;
    var LLast: Single := -1e9;
    for var LDrawn in FCanvas.Texts do
    begin
      if LDrawn.Text.StartsWith('a long name') then
      begin
        Inc(Result);
        if AAngle = -90 then
        begin
          AssertTrue('one over the other', LDrawn.Bounds.Left >= LLast - 0.5);
          LLast := LDrawn.Bounds.Right;
        end;
      end;
    end;
  end;

begin
  var LNames: TArray<string> := nil;
  var LPlaces: TArray<Double> := nil;
  var LValues: TArray<Double> := nil;
  for var I := 1 to 30 do
  begin
    LNames := LNames + ['a long name of a category ' + IntToStr(I)];
    LPlaces := LPlaces + [I - 1];
    LValues := LValues + [I];
  end;

  FFigure.AddBar(LPlaces, LValues);
  FFigure.Layout.XAxis.AxisType := cpatCategory;
  FFigure.Layout.XAxis.Categories := LNames;
  AssertTrue('level: only some fit', Named(0) < 10);
  AssertEquals('upright: every one', 30, Named(-90));
  AssertTrue('slanted: more than level', Named(45) >= 15);
end;

procedure TChartRenderTests.DataLabels_TakeTheirFont;
begin
  FFigure.AddPie([1, 2], ['a', 'b']);
  Draw;
  AssertFalse(FCanvas.AsSvg.Contains('Courier New'));
  FFigure.Layout.LabelFontName := 'Courier New';
  Draw;
  AssertTrue(FCanvas.AsSvg.Contains('Courier New'));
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

procedure TChartRenderTests.DataZoom_WindowsEveryAxis;
begin
  var LXs: TArray<Double> := nil;
  for var I := 0 to 100 do
  begin
    LXs := LXs + [45000 + I];
  end;

  FFigure.AddScatter(LXs, LXs);
  FFigure.Layout.ShowDataZoom := True;
  FFigure.Layout.DataZoomStart := 40;
  FFigure.Layout.DataZoomEnd := 80;
  for var LType in [cpatDate, cpatLinear] do
  begin
    FFigure.Layout.XAxis.AxisType := LType;
    { twice: the window is not taken of the window }
    for var I := 1 to 2 do
    begin
      Draw;
      AssertEquals('from', 45040.0, FInfo.XMin, 1e-6);
      AssertEquals('to', 45080.0, FInfo.XMax, 1e-6);
    end;

    AssertTrue('Y follows', (FInfo.YMin > 45020) and (FInfo.YMax < 45100));
    AssertTrue('the axis stays automatic', FFigure.Layout.XAxis.AutoRange);
  end;

  FFigure.Layout.XAxis.AxisType := cpatLog;
  FFigure.Data[0].X := [1, 10, 100, 1000, 10000];
  FFigure.Data[0].Y := [1, 2, 3, 4, 5];
  FFigure.Layout.DataZoomStart := 25;
  FFigure.Layout.DataZoomEnd := 75;
  Draw;
  AssertEquals('log from', 10.0, FInfo.XMin, 1e-6);
  AssertEquals('log to', 1000.0, FInfo.XMax, 1e-6);

  { a range set by hand, or by panning, is kept }
  FFigure.Layout.XAxis.AxisType := cpatLinear;
  FFigure.Layout.XAxis.SetRange(5, 50);
  Draw;
  AssertEquals('own from', 5.0, FInfo.XMin, 1e-6);
  AssertEquals('own to', 50.0, FInfo.XMax, 1e-6);
end;

procedure TChartRenderTests.PointFigure_ColumnsStartBesideTheLast;
begin
  { up to box 10, down to 6, up to 9 }
  var LColumns := PointFigureColumns([5.5, 10.5, 6.5, 9.5], 1);
  AssertEquals('columns', 3, Length(LColumns));
  AssertEquals('O top: a box below the X top', 10.0, LColumns[1].High, 1e-9);
  AssertEquals('O bottom', 6.0, LColumns[1].Low, 1e-9);
  AssertEquals('X bottom: a box above the O bottom', 7.0, LColumns[2].Low, 1e-9);
  AssertEquals('X top', 10.0, LColumns[2].High, 1e-9);
end;

procedure TChartRenderTests.Bar_WidthRatio;

  { the widest rectangle a bar at 1 and at 2 draws }
  function BarWidth(ARatio: Double): Single;
  begin
    FFigure.Free;
    FFigure := TChartFigure.Create;
    var LTrace := FFigure.AddBar([1, 2], [40, 50]);
    if ARatio > 0 then
    begin
      LTrace.Bar.WidthRatio := ARatio;
    end;
    Draw;
    Result := 0;
    for var LRect in FCanvas.Rects do
    begin
      if (LRect.Height > 12) and (LRect.Width < FInfo.PlotRect.Width - 1) then
      begin
        Result := Max(Result, LRect.Width);
      end;
    end;
  end;

begin
  var LDefault := BarWidth(0);
  AssertTrue('drawn', LDefault > 12);
  AssertEquals('the default is 0.8', LDefault, BarWidth(0.8), 0.1);
  AssertEquals('half the default', LDefault / 2, BarWidth(0.4), 0.5);
  AssertEquals('at most the whole band', BarWidth(1), BarWidth(3), 0.1);
end;

procedure TChartRenderTests.Pie_LabelFontSize;
var
  LLabels: TArray<TDrawnText>;

  { the labels of a pie with that size (0: none given) and a name as long }
  procedure DrawPie(ASize: Single; const AName: string; AInside: Boolean = False);
  begin
    FFigure.Free;
    FFigure := TChartFigure.Create;
    var LTrace := FFigure.AddPie([50, 2, 2, 2, 2, 2, 40], [AName, 'b', 'c', 'd', 'e', 'f', 'g']);
    LTrace.Pie.LabelInside := AInside;
    if ASize > 0 then
    begin
      LTrace.Pie.LabelFontSize := ASize;
    end;
    Draw;
    LLabels := nil;
    for var LText in FCanvas.Texts do
    begin
      if AInside or LText.Text.EndsWith('%') then
      begin
        LLabels := LLabels + [LText];
      end;
    end;
  end;

begin
  DrawPie(0, 'a');
  AssertEquals('every slice has a label', 7, Length(LLabels));
  var LDefault := LLabels;
  DrawPie(9, 'a');
  for var I := 0 to 6 do
  begin
    AssertEquals('the default is 9: x', LDefault[I].X, LLabels[I].X, 0.001);
    AssertEquals('the default is 9: y', LDefault[I].Y, LLabels[I].Y, 0.001);
  end;

  { twice as large: no label over another of its side, and its line at its middle }
  DrawPie(18, 'a');
  AssertEquals('twice the height', LDefault[0].Size.cy * 2, LLabels[0].Size.cy, 2);
  for var I := 0 to 6 do
  begin
    for var J := I + 1 to 6 do
    begin
      if LLabels[I].Align = LLabels[J].Align then
      begin
        AssertTrue(LLabels[I].Text + ' over ' + LLabels[J].Text, Abs(LLabels[I].Y - LLabels[J].Y) >= 13 * 2 - 0.01);
      end;
    end;
    var LMiddle := False;
    for var LLine in FCanvas.Lines do
    begin
      if Abs(LLine.ToPoint.Y - (LLabels[I].Y + 14)) < 0.01 then
      begin
        LMiddle := True;
      end;
    end;
    AssertTrue('its line at its middle: ' + LLabels[I].Text, LMiddle);
  end;

  { a long name in large letters: the pie makes room }
  DrawPie(16, 'a rather long name');
  AssertTrue('inside the plot', LLabels[0].X + LLabels[0].Size.cx <= FInfo.PlotRect.Right + 1);
  DrawPie(18, 'inside', True);
  AssertTrue('inside a slice, larger', LLabels[0].Size.cy > LDefault[0].Size.cy * 1.8);
end;

procedure TChartRenderTests.Scatter_TranslucentFillKeepsItsBorder;
begin
  var LTrace := FFigure.AddScatter([1, 2, 3], [1, 2, 3]);
  LTrace.Mode := cptmMarkers;
  LTrace.Marker.Size := 12;
  LTrace.Marker.BorderWidth := 2;
  LTrace.Marker.BorderColor := Argb($FF000000);
  LTrace.Marker.Color := Argb($FF1F77B4);
  Draw;
  AssertEquals('an opaque fill on the border''s disc', 6, Length(FCanvas.Circles));
  LTrace.Marker.Color := Argb($601F77B4);
  Draw;
  AssertEquals('a translucent one with nothing behind it', 3, Length(FCanvas.Circles));
end;

{ between two days and a month there are one and two weeks, from a Monday }
procedure TChartRenderTests.DateTicks_ByTheWeek;
const
  { days shown, ticks wanted, days between two ticks }
  CASES: array[0..2, 0..2] of Integer = ((90, 8, 14), (90, 13, 7), (60, 8, 7));
begin
  var LScale := TChartDateScale.Create;
  try
    for var K := 0 to High(CASES) do
    begin
      var LDays := CASES[K, 0];
      var LWanted := CASES[K, 1];
      var LStep := CASES[K, 2];
      { a Thursday, then the same span moved by a day }
      for var LShift := 0 to 1 do
      begin
        var LFirst := EncodeDate(2026, 1, 1) + LShift;
        LScale.SetDomain(LFirst, LFirst + LDays);
        var LTicks := LScale.Ticks(LWanted);
        var LName := Format('%d days, %d ticks wanted', [LDays, LWanted]);
        AssertTrue(LName + ': not crowded', (Length(LTicks) >= 4) and (Length(LTicks) <= LWanted * 2));
        for var I := 0 to High(LTicks) do
        begin
          AssertEquals(LName + ': a Monday', 1, DayOfTheWeek(LTicks[I].Value));
          if I > 0 then
          begin
            AssertEquals(LName + ': the step', LStep, LTicks[I].Value - LTicks[I - 1].Value, 1e-6);
          end;
        end;

        AssertTrue(LName + ': none left out at the start', LTicks[0].Value < LFirst + LStep);
      end;
    end;
  finally
    LScale.Free;
  end;
end;

{ Excel ignores dominant-baseline: y is the baseline itself, and a turned text still turns about its anchor }
procedure TChartRenderTests.Svg_TextSitsOnItsBaseline;
begin
  FCanvas := TProbeCanvas.Create(CANVAS_WIDTH, CANVAS_HEIGHT);
  FCanvas.BeginDraw;
  FCanvas.SetFont('Segoe UI', 12, False, False);
  FCanvas.DrawText('Total', 100, 50, TColorArgb.Black, taLeftJustify, 0);
  FCanvas.DrawText('Total', 100, 50, TColorArgb.Black, taLeftJustify, -45);
  FCanvas.EndDraw;

  var LHeight, LBaseline: Single;
  var LMeasurer := TD2DCanvas.Create;
  try
    LMeasurer.SetFont('Segoe UI', 12, False, False);
    LMeasurer.MeasureTextLine(LHeight, LBaseline, 'Total');
  finally
    LMeasurer.Free;
  end;

  AssertTrue('a baseline inside the line', (LBaseline > LHeight / 2) and (LBaseline < LHeight));
  var LSvg := FCanvas.AsSvg;
  AssertEquals('left to no attribute', 0, Pos('dominant-baseline', LSvg));
  AssertTrue('y is the baseline', Pos('x="100" y="' + SvgNum(50 + LBaseline) + '"', LSvg) > 0);
  AssertTrue('turned about its anchor', Pos('rotate(-45 100 50)', LSvg) > 0);
end;

{ the legend stands above the axis that is at the top, whichever of the two it is }
procedure TChartRenderTests.Legend_AboveTheAxisAtTheTop;
begin
  FFigure.AddScatter([0, 500], [1, 2], 'People');
  FFigure.Layout.XAxis.Position := cpapTop;
  Draw;

  var LName := FCanvas.Texts[FCanvas.Find('People')];
  var LNumber := FCanvas.Texts[FCanvas.Find('500')];
  AssertTrue('the number is above the plot', LNumber.Y < FInfo.PlotRect.Top);
  AssertTrue('the name is above the number', LName.Y + LName.Size.cy <= LNumber.Y);
end;

procedure TChartRenderTests.HorizontalAxes_ChangeSides;
begin
  for var LAtTop in [False, True] do
  begin
    FreeAndNil(FFigure);
    FFigure := TChartFigure.Create;
    FFigure.AddBarH([0, 1], [1, 2]);
    FFigure.AddBarH([0, 1], [100, 200]).HAxis := chaTop;
    FFigure.Layout.XAxis.Title := 'Main';
    FFigure.Layout.XAxisTop.Title := 'Other';
    if LAtTop then
      FFigure.Layout.XAxis.Position := cpapTop;
    Draw;

    var LPlot := FInfo.PlotRect;
    for var LName in ['Main', 'Other'] do
    begin
      var LText := FCanvas.Texts[FCanvas.Find(LName)];
      var LIsAbove := (LName = 'Main') = LAtTop;
      AssertEquals(LName + ' is above', LIsAbove, LText.Y < LPlot.Top);
      AssertTrue(LName + ' is outside the plot', (LText.Y + LText.Size.cy <= LPlot.Top) or (LText.Y >= LPlot.Bottom));
      AssertTrue(LName + ' is in the picture', (LText.Y >= 0) and (LText.Y + LText.Size.cy <= CANVAS_HEIGHT));
    end;
    AssertEquals('its numbers are with it', not LAtTop, FCanvas.Texts[FCanvas.Find('200')].Y < LPlot.Top);
  end;
end;

procedure TChartRenderTests.Panes_ShareTheirAcross;
begin
  var LPrices := TChartFigure.Create;
  var LVolumes := TChartFigure.Create;
  try
    LPrices.AddScatter([0, 1, 2], [1, 2, 3]);
    LVolumes.AddBar([0, 1, 2], [1000000, 2000000, 3000000]);
    LVolumes.AddScatter([0, 1, 2], [0.1, 0.2, 0.3]).VAxis := cvaRight;
    for var LFigure in [LPrices, LVolumes] do
    begin
      LFigure.Layout.XAxis.AxisType := cpatCategory;
      LFigure.Layout.XAxis.Categories := ['Mon', 'Tue', 'Wed'];
      LFigure.Layout.XAxis.Title := 'Day';
    end;

    for var LAtTop in [False, True] do
    begin
      if LAtTop then
      begin
        LPrices.Layout.XAxis.Position := cpapTop;
        LVolumes.Layout.XAxis.Position := cpapTop;
      end;
      FreeAndNil(FCanvas);
      FCanvas := TProbeCanvas.Create(CANVAS_WIDTH, CANVAS_HEIGHT);
      var LArea := TRectF.Create(20, 30, 600, 380);
      FCanvas.BeginDraw;
      var LInfos := TChartPanes.Render([LPrices, LVolumes], [3, 1], FCanvas, LArea);
      FCanvas.EndDraw;

      var LUpper := LInfos[0].PlotRect;
      var LLower := LInfos[1].PlotRect;
      AssertEquals('left', LUpper.Left, LLower.Left, 0.01);
      AssertEquals('right', LUpper.Right, LLower.Right, 0.01);
      AssertEquals('three to one', 3, LUpper.Height / LLower.Height, 0.01);
      AssertTrue('one below the other', LUpper.Bottom < LLower.Top);
      AssertTrue('in their area', (LUpper.Left > LArea.Left) and (LLower.Right < LArea.Right) and (LUpper.Top > LArea.Top)
        and (LLower.Bottom < LArea.Bottom));

      var LNames := 0;
      for var LText in FCanvas.Texts do
        if (LText.Text = 'Tue') or (LText.Text = 'Day') then
        begin
          Inc(LNames);
          AssertTrue('the names are at the outer edge', if LAtTop then LText.Y < LUpper.Top else LText.Y > LLower.Bottom);
        end;
      AssertEquals('the names are there once', 2, LNames);
      AssertTrue('as they were', LPrices.Layout.XAxis.ShowLabels and (LPrices.Layout.XAxis.Title = 'Day')
        and (LVolumes.Layout.MinMargin.Left = 0));
    end;
  finally
    LPrices.Free;
    LVolumes.Free;
  end;
end;

{ the longest line stroked }
function LongestStroke(ACanvas: TProbeCanvas): TArray<TPointF>;
begin
  Result := nil;
  for var LStroke in ACanvas.Strokes do
  begin
    if Length(LStroke) > Length(Result) then
    begin
      Result := LStroke;
    end;
  end;
end;

{ 200,000 points in some 550 px: four a px at most, and the highest and the lowest are still there }
procedure TChartRenderTests.Line_ManyPointsAreThinnedByThePixel;
const
  POINTS = 200000;
begin
  var LX, LY: TArray<Double>;
  SetLength(LX, POINTS);
  SetLength(LY, POINTS);
  for var I := 0 to POINTS - 1 do
  begin
    LX[I] := I;
    LY[I] := Sin(I * 0.001) * 50 + Sin(I * 1.3) * 5;
  end;

  LY[123456] := 400;
  LY[654] := -400;
  FFigure.AddScatter(LX, LY);
  Draw;
  var LLine := LongestStroke(FCanvas);
  AssertTrue('a line is drawn', Length(LLine) > FInfo.PlotRect.Width);
  AssertTrue('four points a px at most', Length(LLine) <= (FInfo.PlotRect.Width + 2) * 4);
  var LTop: Single := 1e9;
  var LBottom: Single := -1e9;
  for var LPoint in LLine do
  begin
    LTop := Min(LTop, LPoint.Y);
    LBottom := Max(LBottom, LPoint.Y);
  end;

  var LPerValue := FInfo.PlotRect.Height / (FInfo.YMax - FInfo.YMin);
  AssertEquals('the highest point', FInfo.PlotRect.Bottom - (400 - FInfo.YMin) * LPerValue, LTop, 0.5);
  AssertEquals('the lowest point', FInfo.PlotRect.Bottom - (-400 - FInfo.YMin) * LPerValue, LBottom, 0.5);
  var LPerStep := FInfo.PlotRect.Width / (FInfo.XMax - FInfo.XMin);
  AssertEquals('from the first point', FInfo.PlotRect.Left + (0 - FInfo.XMin) * LPerStep, LLine[0].X, 0.5);
  AssertEquals('to the last', FInfo.PlotRect.Left + (POINTS - 1 - FInfo.XMin) * LPerStep, LLine[High(LLine)].X, 0.5);
end;

{ a curve that goes back across is not a series over an axis: every point is drawn }
procedure TChartRenderTests.Line_ThatTurnsBackIsKept;
const
  POINTS = 20000;
begin
  var LX, LY: TArray<Double>;
  SetLength(LX, POINTS);
  SetLength(LY, POINTS);
  for var I := 0 to POINTS - 1 do
  begin
    LX[I] := Cos(I * 0.01) * I;
    LY[I] := Sin(I * 0.01) * I;
  end;

  FFigure.AddScatter(LX, LY);
  Draw;
  AssertEquals('every point', POINTS, Length(LongestStroke(FCanvas)));
end;

{ 50,000 bars in some 550 px: a rectangle a px, and the tallest bar is still as tall }
procedure TChartRenderTests.Bar_ManyBarsShareAPixel;
const
  BARS = 50000;
begin
  var LX, LY: TArray<Double>;
  SetLength(LX, BARS);
  SetLength(LY, BARS);
  for var I := 0 to BARS - 1 do
  begin
    LX[I] := I;
    LY[I] := 10 + Sin(I * 0.01) * 5;
  end;

  LY[30000] := 100;
  FFigure.AddBar(LX, LY);
  Draw;
  AssertTrue('some bars', Length(FCanvas.Rects) > FInfo.PlotRect.Width / 2);
  AssertTrue('a few a px', Length(FCanvas.Rects) < FInfo.PlotRect.Width * 3);
  var LTallest: Single := 0;
  for var LRect in FCanvas.Rects do
  begin
    if LRect.Width < 4 then
    begin
      LTallest := Max(LTallest, LRect.Height);
    end;
  end;

  AssertTrue('the tallest bar', LTallest > FInfo.PlotRect.Height * 0.8);
end;

{ the same across: bars that share a px of the height are one, as long as the longest of them }
procedure TChartRenderTests.Bar_ManyBarsAcrossShareAPixel;
const
  BARS = 50000;
begin
  var LPlaces, LValues: TArray<Double>;
  SetLength(LPlaces, BARS);
  SetLength(LValues, BARS);
  for var I := 0 to BARS - 1 do
  begin
    LPlaces[I] := I;
    LValues[I] := 10 + Sin(I * 0.01) * 5;
  end;

  LValues[30000] := 100;
  FFigure.AddBarH(LPlaces, LValues);
  Draw;
  AssertTrue('some bars', Length(FCanvas.Rects) > FInfo.PlotRect.Height / 2);
  AssertTrue('a few a px', Length(FCanvas.Rects) < FInfo.PlotRect.Height * 3);
  var LLongest: Single := 0;
  for var LRect in FCanvas.Rects do
  begin
    if LRect.Height < 4 then
    begin
      LLongest := Max(LLongest, LRect.Width);
    end;
  end;

  AssertTrue('the longest bar', LLongest > FInfo.PlotRect.Width * 0.8);
end;

{ 50,000 candles: one a px, from the first open to the last close, with the highest and the lowest }
procedure TChartRenderTests.Candlestick_ManyCandlesShareAPixel;
const
  CANDLES = 50000;
begin
  var LX, LOpen, LHigh, LLow, LClose: TArray<Double>;
  SetLength(LX, CANDLES);
  SetLength(LOpen, CANDLES);
  SetLength(LHigh, CANDLES);
  SetLength(LLow, CANDLES);
  SetLength(LClose, CANDLES);
  for var I := 0 to CANDLES - 1 do
  begin
    LX[I] := I;
    LOpen[I] := 100 + Sin(I * 0.001) * 20;
    LClose[I] := LOpen[I] + Sin(I * 1.1);
    LHigh[I] := Max(LOpen[I], LClose[I]) + 1;
    LLow[I] := Min(LOpen[I], LClose[I]) - 1;
  end;

  LHigh[20000] := 300;
  FFigure.AddCandlestick(LX, LOpen, LHigh, LLow, LClose);
  Draw;
  AssertTrue('some candles', Length(FCanvas.Lines) > FInfo.PlotRect.Width / 2);
  var LWicks := 0;
  var LLongest: Single := 0;
  for var LLine in FCanvas.Lines do
  begin
    if (LLine.FromPoint.X = LLine.ToPoint.X) and (LLine.FromPoint.X > FInfo.PlotRect.Left) and
      (LLine.FromPoint.X < FInfo.PlotRect.Right) then
    begin
      Inc(LWicks);
      LLongest := Max(LLongest, Abs(LLine.ToPoint.Y - LLine.FromPoint.Y));
    end;
  end;

  AssertTrue('a few a px', LWicks < FInfo.PlotRect.Width * 3);
  AssertTrue('the highest price', LLongest > FInfo.PlotRect.Height * 0.6);
end;

{ PaintCandle is what the candlestick and OHLC traces and the stock chart all draw with }
procedure TChartRenderTests.Candle_OneHandDrawsEveryShape;
var
  LLook: TChartCandleLook;

  procedure Paint(AHalf, AOpenY, AHighY, ALowY, ACloseY: Single; AIsRising: Boolean);
  begin
    FreeAndNil(FCanvas);
    FCanvas := TProbeCanvas.Create(CANVAS_WIDTH, CANVAS_HEIGHT);
    FCanvas.BeginDraw;
    PaintCandle(FCanvas, LLook, 100, AHalf, AOpenY, AHighY, ALowY, ACloseY, AIsRising);
    FCanvas.EndDraw;
  end;

begin
  LLook := TChartCandleLook.Filled(TColorArgb.FromArgb(255, 200, 0, 0), TColorArgb.FromArgb(255, 0, 0, 200));
  Paint(5, 80, 40, 120, 60, True);
  AssertEquals('a body', 1, Length(FCanvas.Rects));
  AssertEquals('from the close', 60, FCanvas.Rects[0].Top, 0.01);
  AssertEquals('to the open', 80, FCanvas.Rects[0].Bottom, 0.01);
  AssertEquals('ten wide', 10, FCanvas.Rects[0].Width, 0.01);
  AssertEquals('one wick from the high to the low, under the body', 1, Length(FCanvas.Lines));
  AssertEquals('from the high', 40, FCanvas.Lines[0].FromPoint.Y, 0.01);
  AssertEquals('to the low', 120, FCanvas.Lines[0].ToPoint.Y, 0.01);
  AssertEquals('the color of a rise', IntToHex(LLook.UpColor.Value, 8), IntToHex(FCanvas.Lines[0].Color.Value, 8));

  LLook.IsUpFilled := False;
  Paint(5, 80, 40, 120, 60, True);
  AssertEquals('a hollow body is not filled', 0, Length(FCanvas.Rects));
  AssertEquals('and its wicks stay out of it', 2, Length(FCanvas.Lines));
  AssertEquals('the upper wick stops at the body', 60, FCanvas.Lines[0].ToPoint.Y, 0.01);
  AssertEquals('the lower one starts at it', 80, FCanvas.Lines[1].FromPoint.Y, 0.01);

  Paint(5, 70, 70, 70, 70, False);
  AssertEquals('prices that did not move: a body one px tall', 1, FCanvas.Rects[0].Height, 0.01);
  AssertEquals('and no wick', 0, Length(FCanvas.Lines));

  { the value axis upside down: the high is below }
  Paint(5, 60, 120, 40, 80, True);
  AssertEquals('wicks both ways', 2, Length(FCanvas.Lines));
  AssertEquals('from the lowest px', 40, FCanvas.Lines[0].FromPoint.Y, 0.01);

  Paint(0.4, 80, 40, 120, 60, False);
  AssertEquals('narrower than a px: one line', 1, Length(FCanvas.Lines));
  AssertEquals('and no body', 0, Length(FCanvas.Rects));
  AssertEquals('from the high', 40, FCanvas.Lines[0].FromPoint.Y, 0.01);
  AssertEquals('to the low', 120, FCanvas.Lines[0].ToPoint.Y, 0.01);

  LLook.Shape := ccsBar;
  Paint(5, 80, 40, 120, 60, True);
  AssertEquals('a bar: the range, the open and the close', 3, Length(FCanvas.Lines));
  AssertEquals('the open at the left', 95, FCanvas.Lines[1].FromPoint.X, 0.01);
  AssertEquals('the close at the right', 105, FCanvas.Lines[2].ToPoint.X, 0.01);

  LLook.Shape := ccsHlcBar;
  Paint(5, 80, 40, 120, 60, True);
  AssertEquals('without the open', 2, Length(FCanvas.Lines));
end;

{ the chart's Renko turns at the last brick's edge; the stock chart's skips a brick. Both are counted in one place. }
procedure TChartRenderTests.Renko_OneCountForBothCharts;
begin
  var LPrices: TArray<Double> := [10, 13.5, NaN, 10.2];
  var LPlain := RenkoBricks(LPrices, 1);
  AssertEquals('three up and two down', 5, Length(LPlain));
  AssertTrue('up first', LPlain[0].Up and LPlain[2].Up and not LPlain[3].Up);
  AssertEquals('turns in the last brick''s place', 13, LPlain[3].Top, 0);
  AssertEquals('down to', 11, LPlain[4].Bottom, 0);
  AssertEquals('made by the second price', 1, LPlain[2].Source);
  AssertEquals('and by the fourth', 3, LPlain[4].Source);

  var LSkipping := RenkoBricks(LPrices, 1, 10, True, 1000);
  AssertEquals('one down only', 4, Length(LSkipping));
  AssertEquals('below the last brick', 12, LSkipping[3].Top, 0);
  AssertEquals('the same when asked that way', Length(LPlain), Length(RenkoBricks(LPrices, 1, NaN, False, 1000)));
  AssertEquals('no more than asked', 2, Length(RenkoBricks(LPrices, 1, 10, True, 2)));
  { from 9.5: four up to 13.5, three down to 10.5 }
  AssertEquals('from where it is told', 7, Length(RenkoBricks(LPrices, 1, 9.5, False, 1000)));
  AssertEquals('nowhere to stand', 0, Length(RenkoBricks(LPrices, 1, Infinity, True, 1000)));
end;

procedure TChartRenderTests.Stack_SharesOfAHundred;
begin
  { the second row is short, a negative and a NaN count as nothing, the third place has nothing to share }
  var LShares := StackPercents([[30, -5, 0, 1], [10, NaN, 0]]);
  AssertEquals('rows', 2, Length(LShares));
  AssertEquals('as long as the longest', 4, Length(LShares[1]));
  AssertEquals('three quarters', 75, LShares[0][0], 1E-9);
  AssertEquals('one quarter', 25, LShares[1][0], 1E-9);
  AssertEquals('a negative is nothing', 0, LShares[0][1], 0);
  AssertEquals('nothing to share', 0, LShares[0][2] + LShares[1][2], 0);
  AssertEquals('alone it is all', 100, LShares[0][3], 1E-9);

  var LFigure := TChartFigure.Create;
  try
    var LBars := LFigure.AddBarStackedPercent([0, 1], [[1, 3], [3, 1]], ['a', 'b']);
    AssertEquals('a trace to a row', 2, Length(LBars));
    AssertEquals('the value axis ends at a hundred', 100, LFigure.Layout.YAxis.RangeMax, 0);
    AssertEquals('shares, not amounts', 25, LBars[0].Y[0], 1E-9);
  finally
    LFigure.Free;
  end;

  LFigure := TChartFigure.Create;
  try
    var LAreas := LFigure.AddAreaStackedPercent([0, 1], [[1, 3], [3, 1]], ['a', 'b']);
    AssertEquals('the upper band ends at a hundred', 100, LAreas[1].Y[0], 1E-9);
    AssertEquals('and stands on the lower', 25, LAreas[1].Base[0], 1E-9);
    AssertEquals('as the lower band''s top', LAreas[0].Y[1], LAreas[1].Base[1], 1E-9);
  finally
    LFigure.Free;
  end;
end;

procedure TChartRenderTests.Sparkline_NothingButTheLine;
begin
  var LFigure := TChartFigure.Create;
  var LCanvas := TProbeCanvas.Create(120, 32);
  try
    var LTrace := LFigure.AddSparkline([3, 5, 4, 8]);
    AssertFalse('no axes', LFigure.Layout.ShowAxes);
    AssertFalse('no legend', LFigure.Layout.ShowLegend);
    AssertEquals('a dot on the last value only', 5, LTrace.Marker.SizeArray[3], 0);
    AssertEquals('none before', 0, LTrace.Marker.SizeArray[0] + LTrace.Marker.SizeArray[2], 0);

    TChartPipeline.Render(LFigure, LCanvas, 120, 32);
    AssertEquals('no text at all', 0, Length(LCanvas.Texts));
  finally
    LCanvas.Free;
    LFigure.Free;
  end;
end;

procedure TChartRenderTests.Legend_TellsWhereItsItemsAre;
begin
  var LFigure := TChartFigure.Create;
  var LCanvas := TProbeCanvas.Create(600, 400);
  try
    LFigure.AddBar([0, 1], [3, 4], 'first');
    LFigure.AddScatter([0, 1], [1, 2]);
    LFigure.AddBar([0, 1], [5, 6], 'third');
    var LInfo := TChartPipeline.Render(LFigure, LCanvas, 600, 400);
    AssertEquals('an item to a named series', 2, Length(LInfo.Legend));
    AssertEquals('the first', 0, LInfo.Legend[0].TraceIndex);
    AssertEquals('the unnamed one has none', 2, LInfo.Legend[1].TraceIndex);
    AssertEquals('a series, not a slice', -1, LInfo.Legend[0].ItemIndex);
    AssertTrue('side by side', LInfo.Legend[0].Rect.Right <= LInfo.Legend[1].Rect.Left + 0.01);
    AssertTrue('with a size', (LInfo.Legend[0].Rect.Width > 10) and (LInfo.Legend[0].Rect.Height > 5));
    AssertEquals('a place to every series', 3, Length(LInfo.BarSlots));
    AssertEquals('two bars share a place', 2, LInfo.BarSlotCounts[0]);
    AssertTrue('one beside the other', LInfo.BarSlots[0] <> LInfo.BarSlots[2]);

    LFigure.Layout.ShowLegend := False;
    LInfo := TChartPipeline.Render(LFigure, LCanvas, 600, 400);
    AssertEquals('no legend, no items', 0, Length(LInfo.Legend));
  finally
    LCanvas.Free;
    LFigure.Free;
  end;

  LFigure := TChartFigure.Create;
  LCanvas := TProbeCanvas.Create(600, 400);
  try
    LFigure.AddPie([1, 2, 3], ['a', 'b', 'c']);
    var LInfo := TChartPipeline.Render(LFigure, LCanvas, 600, 400);
    AssertEquals('an item to a slice', 3, Length(LInfo.Legend));
    AssertEquals('all of the one pie', 0, LInfo.Legend[2].TraceIndex);
    AssertEquals('the third slice', 2, LInfo.Legend[2].ItemIndex);
  finally
    LCanvas.Free;
    LFigure.Free;
  end;
end;

procedure TChartRenderTests.Legend_WrapsWhenTooNarrow;
begin
  var LFigure := TChartFigure.Create;
  var LCanvas := TProbeCanvas.Create(900, 400);
  try
    for var I := 1 to 8 do
    begin
      LFigure.AddScatter([0, 1], [I, I + 1], Format('a series %d', [I]));
    end;

    var LWide := TChartPipeline.Render(LFigure, LCanvas, 900, 400);
    AssertEquals('one row when there is room', LWide.Legend[0].Rect.Top, LWide.Legend[7].Rect.Top, 0.01);

    var LNarrow := TChartPipeline.Render(LFigure, LCanvas, 300, 400);
    AssertEquals('every item still', 8, Length(LNarrow.Legend));
    AssertTrue('the last on a row below', LNarrow.Legend[7].Rect.Top > LNarrow.Legend[0].Rect.Bottom - 0.01);
    AssertTrue('the plot makes room', LNarrow.PlotRect.Top > LWide.PlotRect.Top + 10);
    for var LSpot in LNarrow.Legend do
    begin
      AssertTrue('inside the plot width', (LSpot.Rect.Left >= LNarrow.PlotRect.Left) and
        (LSpot.Rect.Right <= LNarrow.PlotRect.Right + 0.01));
      AssertTrue('above the plot', LSpot.Rect.Bottom <= LNarrow.PlotRect.Top + 0.01);
    end;
  finally
    LCanvas.Free;
    LFigure.Free;
  end;
end;

procedure TChartRenderTests.Title_TellsWhereItIs;
begin
  var LFigure := TChartFigure.Create;
  var LCanvas := TProbeCanvas.Create(600, 400);
  try
    LFigure.AddScatter([0, 1], [1, 2]);
    var LInfo := TChartPipeline.Render(LFigure, LCanvas, 600, 400);
    AssertTrue('no title, no place', LInfo.TitleRect.IsEmpty and LInfo.SubtitleRect.IsEmpty);

    LFigure.Layout.Title := 'a title';
    LFigure.Layout.Subtitle := 'under it';
    LInfo := TChartPipeline.Render(LFigure, LCanvas, 600, 400);
    AssertTrue('a place', LInfo.TitleRect.Width > 10);
    AssertEquals('in the middle', 300, (LInfo.TitleRect.Left + LInfo.TitleRect.Right) * 0.5, 1);
    AssertTrue('the subtitle below', LInfo.SubtitleRect.Top >= LInfo.TitleRect.Bottom - 0.01);
    AssertTrue('both above the plot', LInfo.SubtitleRect.Bottom <= LInfo.PlotRect.Top);
  finally
    LCanvas.Free;
    LFigure.Free;
  end;
end;

procedure TChartRenderTests.Panes_TheirSplitter;
begin
  var LPlots: TArray<TRectF> := [TRectF.Create(50, 0, 500, 200), TRectF.Create(50, 210, 500, 310), TRectF.Create(50, 320, 500, 420)];
  AssertEquals('on the first', 0, TChartPanes.SplitterAt(LPlots, 100, 205));
  AssertEquals('on the second', 1, TChartPanes.SplitterAt(LPlots, 100, 315));
  AssertEquals('inside', -1, TChartPanes.SplitterAt(LPlots, 100, 100));
  AssertEquals('beside', -1, TChartPanes.SplitterAt(LPlots, 20, 205));

  var LWeights := TChartPanes.DragSplitter(LPlots, [2, 1, 1], 0, 155);
  AssertEquals('the upper one', 1.5, LWeights[0], 0.001);
  AssertEquals('the lower one', 1.5, LWeights[1], 0.001);
  AssertEquals('the others stay', 1, LWeights[2], 0.001);
  LWeights := TChartPanes.DragSplitter(LPlots, [2, 1, 1], 0, 1000);
  AssertEquals('no less than the least height', 0.3, LWeights[1], 0.001);
end;

{ lines in order, clouds, gaps, the same place twice, a log axis: the same point as looking at each one }
procedure TChartRenderTests.HitIndex_FindsWhatLookingAtAllFinds;
const
  WIDTH = 900;
  HEIGHT = 500;

  function Axis(AMin, AMax: Double; ABase, ASpan: Single; AIsLog: Boolean): TChartAxisXform;
  begin
    Result.IsLog := AIsLog;
    Result.Base := if AIsLog then Log10(AMin) else AMin;
    Result.InvSpan := 1 / (if AIsLog then Log10(AMax) - Log10(AMin) else AMax - AMin);
    Result.PxBase := ABase;
    Result.PxSpan := ASpan;
  end;

begin
  RandSeed := 11;
  var LFound := 0;
  for var LKind := 0 to 4 do
  begin
    var LX: TArray<Double>;
    var LY: TArray<Double>;
    SetLength(LX, 20000);
    SetLength(LY, 20000 - LKind);   { of two lengths the shorter }
    for var I := 0 to High(LX) do
    begin
      LX[I] := if LKind in [1, 3] then Random * 100 else I / 200;
      if I <= High(LY) then
      begin
        LY[I] := if LKind in [1, 3] then Random * 100 else 50 + 40 * Sin(I / 900);
        if (LKind >= 2) and (Random(50) = 0) then
        begin
          LY[I] := NaN;
        end;

        if (LKind = 3) and (I > 0) and (Random(3) = 0) then
        begin
          LX[I] := LX[I - 1];
          LY[I] := LY[I - 1];
        end;
      end;
    end;

    var LAcross := Axis(if LKind = 4 then 0.1 else 0, 100, 0, WIDTH, LKind = 4);
    var LUp := Axis(0, 100, HEIGHT, -HEIGHT, False);
    var LIndex := TChartHitIndex.Create(LX, LY);
    try
      AssertTrue('of these', LIndex.IsOf(LX, LY));
      AssertFalse('not of others', LIndex.IsOf(Copy(LX), LY));
      for var LTurn := 1 to 60 do
      begin
        var LAtX: Single := Random(WIDTH + 40) - 20;
        var LAtY: Single := Random(HEIGHT + 40) - 20;
        var LPoint := -1;
        var LLine := -1;
        var LColumn := -1;
        var LPointBest: Single := 144;
        var LLineBest: Single := 64;
        var LColumnBest: Single := 1E30;
        for var I := 0 to High(LY) do
        begin
          var LPx := LAcross.Apply(LX[I]);
          var LPy := LUp.Apply(LY[I]);
          var LAway: Single := Sqr(LPx - LAtX) + Sqr(LPy - LAtY);
          if LAway <= LPointBest then
          begin
            LPointBest := LAway;
            LPoint := I;
          end;

          if Abs(LPx - LAtX) < LColumnBest then
          begin
            LColumnBest := Abs(LPx - LAtX);
            LColumn := I;
          end;

          if (I = High(LY)) or IsNan(LPx) or IsNan(LPy) or IsNan(LUp.Apply(LY[I + 1])) then
          begin
            Continue;
          end;

          var LVx := LAcross.Apply(LX[I + 1]) - LPx;
          var LVy := LUp.Apply(LY[I + 1]) - LPy;
          var LSquare := LVx * LVx + LVy * LVy;
          var LAlong: Single := 0;
          if LSquare > 0 then
          begin
            LAlong := EnsureRange(((LAtX - LPx) * LVx + (LAtY - LPy) * LVy) / LSquare, 0.0, 1.0);
          end;

          LAway := Sqr(LPx + LAlong * LVx - LAtX) + Sqr(LPy + LAlong * LVy - LAtY);
          if LAway <= LLineBest then
          begin
            LLineBest := LAway;
            LLine := I;
          end;
        end;

        var LWhere := Format('kind %d at %.0f, %.0f', [LKind, LAtX, LAtY]);
        var LBest: Single := 144;
        AssertEquals('the point, ' + LWhere, LPoint, LIndex.FindPoint(LAcross, LUp, LAtX, LAtY, LBest));
        LBest := 64;
        AssertEquals('the line, ' + LWhere, LLine, LIndex.FindSegment(LAcross, LUp, LAtX, LAtY, LBest));
        LBest := 1E30;
        AssertEquals('the column, ' + LWhere, LColumn, LIndex.FindColumn(LAcross, LAtX, LBest));
        LFound := LFound + Ord(LPoint >= 0) + Ord(LLine >= 0);
      end;
    finally
      LIndex.Free;
    end;
  end;

  AssertTrue('some were near', LFound > 100);

  var LNone := TChartHitIndex.Create(nil, [1]);
  try
    var LBest: Single := 144;
    AssertEquals('of nothing', -1, LNone.FindPoint(Default(TChartAxisXform), Default(TChartAxisXform), 0, 0, LBest));
  finally
    LNone.Free;
  end;
end;
{$ENDREGION}

initialization
  RegisterTest(TChartRenderTests);

end.
