unit Vcl.Report.Chart;

{ The charts of a report, drawn by the platform's own (Charting.*): one picture at a printer's resolution, the same on
  the screen, on paper and in a file. In a program with Vcl.Report. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Reporting.Engine;
{$ENDREGION}

{ a PNG }
function DrawReportChart(const AChart: TReportChartData): TBytes;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.Math,
  Vcl.Canvas,
  Vcl.Direct2D,
  Reporting.Model,
  Charting.Types,
  Charting.Trace,
  Charting.Figure,
  Charting.Color,
  Charting.Pipeline,
  { their units register the renderers }
  Charting.Traces.Scatter,
  Charting.Traces.Bar,
  Charting.Traces.Area,
  Charting.Traces.Pie;
{$ENDREGION}

const
  UnitsPerMm = 96 / 25.4;
  { of the picture; a large one gets fewer }
  PrintDpi = 300;
  MaxDots = 24000000;

function DrawReportChart(const AChart: TReportChartData): TBytes;

  function ColorOf(APlace: Integer): TChartColor;
  begin
    Result := if (APlace < Length(AChart.Colors)) and (AChart.Colors[APlace] shr 24 <> 0) then
      TColorArgb.FromValue(AChart.Colors[APlace]) else ColorwayAt(APlace);
  end;

  { each on the sum of those before it; columns and bars apart by sign, areas would cross }
  function BasesOf: TArray<TArray<Double>>;
  begin
    SetLength(Result, Length(AChart.Series), Length(AChart.Categories));
    for var J := 0 to High(AChart.Categories) do
    begin
      var Above: Double := 0;
      var Below: Double := 0;
      for var I := 0 to High(AChart.Series) do
      begin
        var Value := AChart.Values[I, J];
        if IsNan(Value) then
          Value := 0;
        Result[I, J] := if (Value < 0) and (AChart.Kind <> ckArea) then Below else Above;
        if (Value < 0) and (AChart.Kind <> ckArea) then
          Below := Below + Value
        else
          Above := Above + Value;
      end;
    end;
  end;

  procedure SetAxis(AAxis: TChartAxisSpec; ACategories: Boolean; ATextColor: TChartColor);
  begin
    AAxis.LabelFontName := AChart.FontName;
    AAxis.LabelFontSize := AChart.FontSize;
    AAxis.LabelColor := ATextColor;
    if ACategories then
    begin
      AAxis.AxisType := cpatCategory;
      AAxis.Categories := AChart.Categories;
      AAxis.ShowGrid := False;
    end
    else
      AAxis.TickFormat := AChart.Format;
  end;

begin
  var Width: Single := AChart.Width * UnitsPerMm;
  var Height: Single := AChart.Height * UnitsPerMm;
  var TextColor := TColorArgb.FromValue(AChart.Color);
  var IsPie := AChart.Kind in [ckPie, ckDonut];
  var IsBar := AChart.Kind = ckBar;

  var Figure := TChartFigure.Create;
  try
    var Paper := TColorArgb.FromValue(if AChart.Fill shr 24 = 0 then $FFFFFFFF else AChart.Fill);
    Figure.Layout.PaperColor := Paper;
    Figure.Layout.PlotColor := Paper;
    Figure.Layout.LabelFontName := AChart.FontName;
    Figure.Layout.LabelColor := TextColor;
    Figure.Layout.Title := AChart.Title;
    Figure.Layout.TitleFontName := AChart.FontName;
    Figure.Layout.TitleFontSize := AChart.FontSize * 1.3;
    Figure.Layout.TitleColor := TextColor;
    Figure.Layout.TitleTop := 4;
    { the line around the plot; a pie has none }
    Figure.Layout.AxisColor := if IsPie then Paper else Figure.Layout.GridColor;
    Figure.Layout.LegendFontName := AChart.FontName;
    Figure.Layout.LegendFontSize := AChart.FontSize;
    Figure.Layout.LegendColor := TextColor;
    Figure.Layout.LegendBorderWidth := 0;
    Figure.Layout.LegendOrientation := cploHorizontal;
    { a pie names its slices beside them }
    Figure.Layout.ShowLegend := AChart.ShowLegend and not IsPie;

    if IsPie then
    begin
      var Slices: TArray<TChartColor>;
      SetLength(Slices, Length(AChart.Categories));
      for var I := 0 to High(Slices) do
        Slices[I] := ColorOf(I);
      Figure.Layout.Colorway := Slices;
      if Length(AChart.Values) > 0 then
      begin
        var Pie := Figure.AddPie(AChart.Values[0], AChart.Categories);
        Pie.Pie.LabelFontSize := AChart.FontSize;
        if AChart.Kind = ckDonut then
          Pie.Hole := 0.55;
      end;
    end
    else
    begin
      SetAxis(Figure.Layout.XAxis, not IsBar, TextColor);
      SetAxis(Figure.Layout.YAxis, IsBar, TextColor);
      { the first category on top, as in a table }
      Figure.Layout.YAxis.Inverse := IsBar;
      if IsBar then
      begin
        { half of the last number is past the plot }
        var Margin := Figure.Layout.MinMargin;
        Margin.Right := AChart.FontSize * 3;
        Figure.Layout.MinMargin := Margin;
      end;

      var Places: TArray<Double>;
      SetLength(Places, Length(AChart.Categories));
      for var I := 0 to High(Places) do
        Places[I] := I;
      var Bases := BasesOf;
      for var I := 0 to High(AChart.Series) do
      begin
        var Trace: TChartTrace;
        case AChart.Kind of
          ckLine:
            begin
              Trace := Figure.AddScatter(Places, AChart.Values[I], AChart.Series[I]);
              Trace.Mode := cptmLinesMarkers;
              Trace.Marker.Color := ColorOf(I);
              Trace.Marker.Size := 5;
              Trace.Line.Width := 2;
            end;

          ckArea:
            begin
              var Tops := Copy(AChart.Values[I]);
              if AChart.Stacked then
                for var J := 0 to High(Tops) do
                  Tops[J] := Bases[I, J] + (if IsNan(Tops[J]) then 0 else Tops[J]);
              Trace := Figure.AddArea(Places, Tops, AChart.Series[I]);
              if AChart.Stacked then
                Trace.Base := Bases[I];
              { those behind show through }
              var Fill := ColorOf(I);
              Trace.Fill.Color := TColorArgb.FromValue(Fill.Value and $00FFFFFF or (if AChart.Stacked then $D0000000 else
                $80000000));
            end;
        else
          Trace := if IsBar then Figure.AddBarH(Places, AChart.Values[I], AChart.Series[I]) else
            Figure.AddBar(Places, AChart.Values[I], AChart.Series[I]);
          Trace.Fill.Color := ColorOf(I);
          if AChart.Stacked then
            Trace.Base := Bases[I];
          Trace.Bar.ShowLabels := AChart.ShowValues;
          Trace.Bar.LabelMask := AChart.Format;
          Trace.Bar.LabelFontSize := AChart.FontSize;
        end;
        Trace.Line.Color := ColorOf(I);
      end;
    end;

    { no more dots than a page needs, each unit the same size }
    var Dpi: Double := PrintDpi;
    var Dots := Width * Height * Sqr(Dpi / 96);
    if Dots > MaxDots then
      Dpi := Dpi * Sqrt(MaxDots / Dots);
    var Canvas := TD2DBitmapCanvas.Create(Max(Round(Width * Dpi / 96), 1), Max(Round(Height * Dpi / 96), 1), Dpi);
    try
      Canvas.BeginDraw;
      try
        Canvas.FillRect(RectF(0, 0, Width + 1, Height + 1), Paper);
        TChartPipeline.Render(Figure, Canvas, Width, Height);
      finally
        Canvas.EndDraw;
      end;
      Result := Canvas.ToPngBytes;
    finally
      Canvas.Free;
    end;
  finally
    Figure.Free;
  end;
end;

initialization
  ReportChartDrawer := DrawReportChart;

finalization
  ReportChartDrawer := nil;

end.
