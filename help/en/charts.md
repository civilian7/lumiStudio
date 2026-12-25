# Charts: programmer's guide

There are three chart controls. How a chart is worked on the screen is in [Charts: user's guide](charts-user.md).

| Control | Package | Unit | For |
|---|---|---|---|
| `TChart` | vclchart | `Vcl.Chart` | Lines, bars, pies, distributions, hierarchies, maps, gauges, 3D and the rest |
| `TStockChart` | vclstock | `Vcl.StockChart` | A stock chart: bars, volume, indicators and drawing tools |
| `TMapView` | vclchart | `Vcl.MapView` | A map whose regions are filled by colour |

All three are on the palette's Chart page. The `chartexplorer` sample in the samples repository has 150 examples; for each it shows how the data reaches the chart, and the source.

## Getting started

1. Put a `TChart` on the form from the palette's Chart page.
2. Add data to its `Figure` in code.

```pascal
uses
  Vcl.Chart, Charting.Types, Charting.Figure, Charting.Trace;

procedure TForm1.FormCreate(Sender: TObject);
begin
  Chart1.Figure.AddScatter([2020, 2021, 2022, 2023], [83.5, 83.6, 82.7, 83.5], 'Life expectancy');

  Chart1.Figure.Layout.Title := 'Life expectancy in Korea';
  Chart1.Figure.Layout.XAxis.TickFormat := '0';
  Chart1.Figure.Layout.YAxis.LabelFormat := '{value} years';
end;
```

A picture is one `Figure`. `Figure.Data` is the list of its traces, one set of data each; `Figure.Layout` is everything else: title, legend, axes, margins. An `Add…` function adds a trace and returns it, so that its looks can be changed.

To replace the whole picture, assign a new `TChartFigure`; the chart frees the one before. After changing values of a figure already drawn, call `Invalidate`.

```pascal
Chart1.Figure := TChartFigure.Create;
Chart1.Figure.AddBar([0, 1, 2], [12, 30, 21], 'Sales');
Chart1.Invalidate;
```

In the form designer, double-click the component to open its editor. It shows the figure's JSON beside a live chart, and OK writes it to `FigureJson`.

## Adding traces

`TChartFigure` has one `Add…` function for each kind of chart. Numbers are passed as `TArray<Double>`. For places with names (categories), pass 0, 1, 2… and write the names in the axis's `Categories`.

| Group | Functions |
|---|---|
| Lines and areas | `AddScatter`, `AddFastLine`, `AddArea`, `AddAreaH`, `AddAreaStacked`, `AddAreaStackedPercent`, `AddAreaRange`, `AddBump`, `AddThemeRiver`, `AddTrendline` |
| Bars | `AddBar`, `AddBarH`, `AddBarStacked`, `AddBarStackedPercent`, `AddBarRange`, `AddLollipop`, `AddDumbbell`, `AddWaterfall`, `AddWing`, `AddEqualizer`, `AddPareto`, `AddGantt` |
| Points and statistics | `AddBubble`, `AddEffectScatter`, `AddHistogram`, `AddBellCurve`, `AddBoxPlot`, `AddViolin`, `AddBeeswarm`, `AddErrorBars`, `AddDensity2D`, `AddSplom`, `AddArrows` |
| Prices | `AddCandlestick`, `AddOHLC`, `AddRenko`, `AddKagi`, `AddPointFigure`, `AddEquiVolume`, `AddDarvas` |
| Shares and relations | `AddPie`, `AddFunnel`, `AddTreemap`, `AddTreemapTree`, `AddSunburst`, `AddSunburstTree`, `AddIcicle`, `AddSankey`, `AddTree`, `AddGraph`, `AddParallelCoords`, `AddParallelCategories`, `AddWordcloud` |
| Grids and other coordinates | `AddHeatmap`, `AddContour`, `AddCalendar`, `AddImage`, `AddTable`, `AddPolar`, `AddPolarBar`, `AddRadar`, `AddTernary`, `AddSmith`, `AddCarpet`, `AddPolygon` |
| Maps | `AddMap`, `AddGeoSvg` |
| Gauges | `AddGauge`, `AddGaugeCircular`, `AddGaugeLinear`, `AddBulletGauge`, `AddRadialBar`, `AddSparkline`, `AddIndicator`, `AddIndicatorDelta` |
| Three dimensions | `AddSurface3D`, `AddScatter3D`, `AddLine3D`, `AddBubble3D`, `AddBar3D`, `AddMesh3D`, `AddCone3D` |
| Many points | `AddScatterGL`, `AddLinesGL`, `AddGraphGL` |

A line chart is made with `AddScatter`; `Mode` chooses lines, markers or both.

```pascal
var Trace := Chart1.Figure.AddScatter(Months, Temperatures, 'Mean temperature');
Trace.Mode := cptmLinesMarkers;       // cptmLines, cptmMarkers
Trace.Smooth := True;
Trace.Line.Width := 2;
Trace.Line.Color := ParseColor('#D62728', Trace.Line.Color);   // Charting.Color
Trace.Marker.Size := 6;
```

The properties of a trace used most:

| Property | Meaning |
|---|---|
| `Name` | The name in the legend and in the value box |
| `Visible` | Whether it is drawn |
| `Mode` | Lines, markers, or both |
| `Line` | The line's colour (`Color`), width (`Width`), dash (`Dash`), gradient |
| `Marker` | The markers' colour, size, shape (`Shape`), border. `ColorArray` and `SizeArray` set them point by point |
| `Fill` | The colour an area is filled with |
| `Bar` | The bars' width ratio, value labels, background, stack group |
| `Smooth`, `Step` | A smooth line, a stepped line |
| `EndLabel` | The name written at the line's end |
| `HAxis`, `VAxis` | The axes it uses; see "Four axes" below |

A trace with no colour of its own takes the next colour of `Layout.Colorway`.

## Axes

`Layout` has four axes: `XAxis` (bottom), `XAxisTop` (top), `YAxis` (left) and `YAxisRight` (right).

```pascal
var Axis := Chart1.Figure.Layout.XAxis;
Axis.AxisType := cpatCategory;                    // cpatLinear, cpatLog, cpatDate, cpatCategory
Axis.Categories := ['Jan', 'Feb', 'Mar'];
Axis.Title := 'Month';
Axis.LabelAngle := -45;

Chart1.Figure.Layout.YAxis.SetRange(0, 100);      // sets the range; AutoRange goes off
Chart1.Figure.Layout.YAxis.TickFormat := '#,##0';
```

| Property | Meaning |
|---|---|
| `AxisType` | Linear, logarithmic, date, category. Values on a date axis are `TDateTime` |
| `SetRange`, `AutoRange` | Set the range, or have it worked out from the data |
| `Inverse` | Turn it over |
| `Position` | Where the axis stands: `cpapBottom` or `cpapTop` across, `cpapLeft` or `cpapRight` upward |
| `TickFormat` | The format of tick numbers (`'0'`, `'#,##0'`, `'0.0'`) |
| `LabelFormat` | A pattern for the tick's text; the number goes in place of `{value}` (`'{value} years'`) |
| `TickUnit` | Shorten by thousands, millions or billions |
| `IntegerTicks`, `LabelInterval` | Whole ticks only; a label every so many |
| `Title`, `TitleFontName`, `TitleFontSize`, `TitleBold`, `TitleColor` | The axis title and its font |
| `LabelFontName`, `LabelFontSize`, `LabelBold`, `LabelColor`, `LabelAngle` | The font and angle of tick labels |
| `ShowLine`, `ShowTicks`, `ShowGrid`, `ShowLabels`, `ShowMinorTicks`, `ShowMinorGrid` | Whether the line, ticks, grid and labels are drawn |
| `Breaks` | Where the axis is broken |

### Four axes

Two sets of data in different units share a picture when one trace's `VAxis` is turned to the right. `HAxis` chooses the top axis.

```pascal
Chart1.Figure.AddBar(Positions, Rain, 'Rain');

var Trace := Chart1.Figure.AddScatter(Positions, Temperatures, 'Temperature');
Trace.VAxis := cvaRight;      // for the axis above: Trace.HAxis := chaTop

Chart1.Figure.Layout.YAxis.LabelFormat := '{value}mm';
Chart1.Figure.Layout.YAxisRight.LabelFormat := '{value}°C';
```

Zooming and dragging with the mouse moves all four together.

## Title, legend, marks

```pascal
var Layout := Chart1.Figure.Layout;
Layout.Title := 'Rain and temperature by month';
Layout.Subtitle := 'Seoul, 2025';
Layout.TitleAlign := ctaCenter;
Layout.TitleFontSize := 18;

Layout.ShowLegend := True;
Layout.LegendPosition := cplpTopRight;          // cplpTopLeft, cplpBottomLeft, cplpBottomRight
Layout.LegendOrientation := cploVertical;       // cploHorizontal wraps into rows when wider than the plot
```

The title, subtitle, legend, axis titles and tick labels each have a font, size and colour of their own.

Functions that mark something on the picture:

```pascal
Layout.AddMarkLine(cpmlHorizontal, 50, 'Target', LineColor);    // a line across or upward
Layout.AddMarkArea(2008, 2009, 'Financial crisis', AreaColor);  // a span of the axis across
Layout.AddMarkPoint(2021, 83.6, 'Highest', PointColor);         // one point
```

Other properties of `Layout`:

| Property | Meaning |
|---|---|
| `PaperColor`, `PlotColor` | The ground of the whole picture, and of the place the data is drawn |
| `Colorway` | The colours traces take in turn |
| `Margin`, `AutoMargin`, `OuterMargin` | Margins |
| `ShowBorder`, `BorderColor`, `BorderWidth` | The border |
| `ShowDataZoom`, `DataZoomStart`, `DataZoomEnd` | A range strip below; the values are percentages, 0 to 100 |
| `AxisPointer` | Guide lines of the axes at the mouse |
| `Animation` | Movement as the chart is drawn |
| `Draggable` | Lets the user drag points to change their values |
| `DrawMode` | Lets the user add points by clicking |

## Drawing from JSON

`FigureJson` takes a whole picture as JSON: a Plotly figure (`data` and `layout`) or an ECharts option. Once read it is a figure like one made in code, and `Figure` changes it further.

```pascal
Chart1.FigureJson.Text := TFile.ReadAllText('figure.json');
Chart1.Figure.Layout.XAxis.TickFormat := '0';
```

When the JSON cannot be read the figure before stays. This is also the property saved in the form.

`css` in the JSON's `layout` styles the parts of the picture; in code it is `Layout.Css`.

```css
.title { color: #5B3F57; font-size: 24px; font-weight: bold }
.paper { background-color: #FBF7F4 }
.plot  { background-color: #F3EAF1 }
```

The selectors are `.title`, `.subtitle`, `.paper`, `.plot`, `.legend`, `.axis-title`, `.axis-label`, `.x-axis-title`, `.y-axis-title`, `.x-axis-label` and `.y-axis-label`; the properties are `color`, `background-color`, `border-color`, `border-width`, `font-family`, `font-size` and `font-weight`.

## Colours and the theme

With `ThemeColors` on (the default) the ground, text, grid and legend take their colours from the program's theme, so they follow a light or a dark one. Turn it off to keep the colours written in the figure.

## Saving a picture

```pascal
Chart1.SaveToPng('C:\work\chart.png');         // the second argument is a scale: 2 doubles width and height
Chart1.SaveToSvg('C:\work\chart.svg');
Chart1.CopyToClipboard;
```

`TStockChart` has the same three.

## The user's actions

| Property or event | Meaning |
|---|---|
| `Interactive` | Whether the mouse zooms and moves the chart (on by default) |
| `ShowTooltip` | Whether the value at the mouse is shown (on by default) |
| `OnViewChanged` | After the user has changed the range in view |
| `ResetView` | Back to the first range |
| `SetViewRangeX`, `SetViewAutoX`, `ViewRangeX` | Set or read the range across |
| `OnPartClick` | A part of the picture was clicked (pressed and released without dragging) |
| `PartAt`, `PartRect` | The part at a point, and the place a part takes |
| `SelectedPart`, `SelectedTrace` | The part and the series that are picked |

### Picking a part by clicking

`TChartPart` names the parts that can be clicked: the paper (`chpPaper`), the title (`chpTitle`), the subtitle (`chpSubtitle`), the legend (`chpLegend`), the plot (`chpPlot`), the four axes (`chpXAxis`, `chpYAxis`, `chpXAxisTop`, `chpYAxisRight`) and a series (`chpTrace`). `OnPartClick` passes the part with the series and the number of the point. A series is found at its points, its line and the body of its bars; a click on an item of the legend keeps the part `chpLegend` and brings the series of that item with it.

Nothing is marked by itself: the event sets it. A series put in `SelectedTrace` stands out while the others fade, and any other part put in `SelectedPart` gets a dashed outline. The mark is on the screen only, never in an exported picture.

```pascal
procedure TForm1.ChartPartClick(ASender: TObject; APart: TChartPart; ATrace: TChartTrace; APoint: Integer);
begin
  if ATrace <> nil then
    Chart1.SelectedTrace := ATrace       // a series, or its item in the legend
  else
    Chart1.SelectedPart := APart;        // title, legend, an axis, the plot, the paper
end;
```

`chartexplorer` takes this event and opens the settings of the picked part at the top of its settings pane.

A chart is a target of the view commands (zoom in, zoom out, reset), of Copy, and of exporting to a file. Where the program has the standard actions, they reach the chart that has the focus.

## Panes

To stack several pictures that share the axis across and differ in the axis upward, use `TChartPanes` of `Charting.Panes`. Make one `TChartFigure` for each pane and pass them, with the weights of their heights, to `TChartPanes.Render` to draw them on a canvas. The ticks and title of the axis across are drawn in the lowest pane only; the caller gives every figure the same range across. `SplitterAt` and `DragSplitter` do the arithmetic of dragging a border. Pass 0 as the last argument of `Render` (`AGap`) and the panes touch with no room between them; with `LabelsInside` of the value axis on, a label at an end stays inside its own pane. The stock chart is drawn this way, and the cursor turns into an up-and-down arrow over a border.

`PanesView.pas` in `chartexplorer` wraps this in a control. For a stock screen with bars and indicators, `TStockChart` below already has panes.

## Stock charts

`TStockChart` takes bars (time, open, high, low, close, volume) and draws prices, volume and indicators in panes.

```pascal
uses
  Vcl.StockChart, Stock.Types, Stock.Scene, Stock.Csv;

StockChart1.Bars.SetData(TStockCsv.LoadFromFile('C:\work\prices.csv'));
StockChart1.IndicatorList.Text := 'PriceMA';
StockChart1.ShowLast(120);          // the last 120 bars in view
```

The CSV needs column names in its first line: `time`/`date`, `open`, `high`, `low`, `close`, `volume`, or the Korean names. The order of the rows does not matter.

Make bars yourself with `TStockBar.Make`; `StockTime(date)` gives the time.

```pascal
var Bars: TStockBarArray := [
  TStockBar.Make(StockTime(EncodeDate(2026, 12, 23)), 71000, 71900, 70600, 71500, 12500000),
  TStockBar.Make(StockTime(EncodeDate(2026, 12, 24)), 71500, 72300, 71200, 72100, 14100000)];
StockChart1.Bars.SetData(Bars);
```

| Property or function | Meaning |
|---|---|
| `Kind` | The shape of the bars (`Stock.Scene`): `sckCandle`, `sckBar`, `sckHlcBar`, `sckHeikinAshi`, `sckLine`, `sckArea`, `sckRenko`, `sckLineBreak`, `sckKagi`, `sckPointFigure`, `sckEnvelope` (the closes wrapped in a band from high to low), `sckEquiVolume` (boxes as wide as their volume), `sckCandleVolume` (the volume under the candles), `sckFlow` (a line from open to close), `sckScatter` (a dot at each close), `sckMesh` (four lines: open, high, low, close), `sckSwing` (boxes between the turns), `sckZigZag` (lines between the turns) |
| `Frame`, `FrameCount` | The period bars are gathered by: tick, second, minute, day, week, month, year, and how many (five-minute bars are `stfMinute` and 5) |
| `LogScale` | A logarithmic price axis |
| `ShowVolume` | The volume pane |
| `BoxSize` | The box size of Renko and point and figure, and the reversal of Kagi; 0 takes it from the bars. A point and figure column changes after `ReversalBoxes` boxes (3) |
| `SwingPercent` | How far back (%) the price goes before `sckSwing` and `sckZigZag` turn. The default of 5 is for daily bars; give minutes less |
| `PriceFormat` | The format of prices |
| `ShowCrosshair` | The crosshair and values at the mouse |
| `Colors`, `BarStyle` | The colours of rising and falling bars, the look of the bars |
| `ShowLast(count)` | Brings the last bars into view |
| `ShowTodayBar` | With bars inside a day (minutes), draws the whole day as one large bar at the right end of the prices. The high and the low carry their price and the time they first came, and the stretch from the close of the bar before to the price now is painted in a stronger colour. Trade volumes rise from the body of this bar. The bars of the period end at its left |
| `ShowTodayVolume` | Beside the day's bar, the volume of each bar of the day (the first at the bottom, the last at the top), and in the volume pane the proportion sold to bought. On by default, and seen only with `ShowTodayBar` on. The proportion is an estimate: bars that rose count as bought and bars that fell as sold, not the real side of each trade |
| `SetOrderBook(asks, bids)` | Draws the order book beside the day's bar, a bar across for each step. Above and below are the totals of each side and how much they moved since the book before; at the left, the proportion of the two. Seen only with `ShowTodayBar` on, and fetching the book is the application's part (`ClearOrderBook` removes it) |
| `ShowAutoLevels` | Finds support and resistance by itself: a dashed line at each price the highs and lows came back to several times, with the price and the number of touches. `LevelParams` holds the conditions (the turn in percent, how near counts as the same price, the touches needed, how many lines) and `AutoLevels` returns what was found. The defaults suit daily bars; give a smaller turn for minutes |
| `ShowAutoTrends` | Finds trend lines by itself: of the lines through two lows (support) and through two highs (resistance), the one of each that has not been broken and that the most turns lie on. `TrendParams` holds the conditions and `AutoTrends` returns what was found |
| `ShowMinimap` | The whole time in a strip at the bottom, with the part in sight marked. Drag the part to move, drag either end to widen or narrow it, click elsewhere to go there. Left out of charts lower than 240 and of saved pictures |
| `LongerBars` | Bars of longer periods drawn faintly behind the bars: `1w, 1mo` over days, `30m, 1h` over five minutes, separated by commas. The units are `s`, `m`, `h`, `d`, `w`, `mo` and `y`; days and longer come one at a time |
| `Session` | The hours of the market: `TStockSession.Korea` (09:00 to 15:30) or `TStockSession.Make(hour, minute, hour, minute)`. An end earlier than the start is a session over midnight (`Make(18, 0, 5, 0)`): the bars of the small hours count toward the day it opened, for the day's bar, the change, and days and longer periods. With it the change is taken against the close of the session the day before, and `AddTick` puts the closing auction into the last bar of the session. `ShowSessionShade` shades behind the bars outside the hours, `ShowSessionPrices` draws the open and the close of each day's session, and `RegularOnly` leaves out trades outside the hours |
| `ShowLastChange` | Writes the change in percent beside the tag of the last price: against the last close of the day before with bars inside a day, against the close of the bar before otherwise |
| `SetPriceLimits(upper, lower)` | Lines at the highest and lowest prices allowed today, drawn when they are in sight. With `ShowLimitGauge` a small bar at the top right shows where the price is between them, in sight or not. The app supplies the values; pass them again or call `ClearPriceLimits` when the stock or the day changes |
| `ShowBarTip` | With the mouse on a bar, shows its date, open, high, low, close, change and volume in a box (the crosshair has to be on) |
| `HighlightBar(time, way, colour, blinks, lasting ms, glyph, source)` | Makes a bar stand out, such as one an alert or a signal fired on. The ways are an outline (`sheOutline`), a fill (`sheFill`), a round mark over the bar (`sheMarker`) and a ring (`sheRing`). Once its time is over it fades for five seconds and goes; with 0 it stays until `RemoveHighlight` or `ClearHighlights`. With a source (`shsAlert`, `shsAI`, `shsSignal`, `shsSearch`, `shsUser`, `shsTrade`, `shsAuto`), several on one bar are drawn in that order from the top, the alert over the rest, and `clDefault` as the colour takes the one set for the source. `ClearHighlights(source)` removes only those |
| `AddTick(time, price, volume)` | Adds one trade as it happens; the last bar changes, or a new one begins. A late trade of a bar that has passed and a value that makes no sense (a price of 0 or less, a volume below 0) are left out; the result tells which (`strIgnored`, `strUpdated`, `strAppended`). The volume of the trade rises beside the last bar and fades: above it for a price higher than the trade before, below it for a lower one (`ShowTickEffect` turns it off, `TickEffectMs` sets how long) |
| `Bars.Append`, `Bars.UpdateLast`, `Bars.UpdateOrInsert` | Add or change a bar |
| `SettingsToJson`, `LoadSettings` | Save and restore the settings, indicators and drawings as JSON; the bars are not included. See "Settings as JSON" below |

### Settings as JSON

`LoadSettings` sets many settings at once. Only the keys in the JSON change; the rest stay as they are.

```pascal
StockChart1.LoadSettings('''
  {
    "Kind": "candle", "Frame": "minute", "FrameCount": 5,
    "LogScale": true, "ShowAutoLevels": true,
    "levelParams": { "swingPercent": 0.3 },
    "session": { "startMinute": 540, "endMinute": 930, "foldUntilMinute": 931 },
    "indicators": [ { "type": "RSI", "pane": 2, "params": { "period": 9 } } ],
    "priceLines": [ { "price": 52000, "text": "my price", "color": "#CC6633" } ]
  }
  ''');
```

A key is the property's name, in any case. What is not one property goes into `indicators`, `heights`, `priceLines`, `marks`, `drawings`, `session`, `levelParams`, `trendParams`, `colors` and `barStyle`. A list replaces the whole list.

`LoadSettings` returns the keys and values it could not read; the rest are set. `SettingsToJson` writes the defaults too, so reading it back restores the state that was saved. The bars, the compared stocks, the highlighted bars and the order book are not included. Values are written as described in [An object as JSON](object-json.md).

### Indicators

Write them in `IndicatorList`, one to a line, with arguments as `name=value` after the name. An indicator that lies on the prices goes in the price pane; the others get panes of their own below.

```pascal
StockChart1.IndicatorList.Add('BollingerBands period=20');
StockChart1.IndicatorList.Add('RSI period=14');
StockChart1.IndicatorList.Add('MACD');
```

Names used often: `PriceMA`, `SMA`, `EMA`, `BollingerBands`, `Envelope`, `Ichimoku`, `VWAP`, `PSAR`, `Supertrend`, `RSI`, `MACD`, `Stochastic`, `CCI`, `WilliamsR`, `ROC`, `Momentum`, `ATR`, `ADX`, `DMI`, `OBV`, `MFI`, `CMF`, `Disparity`, `PsychLine`, `VR`. There are more than a hundred in all; the whole list is where they are registered in `Stock.Indicators.pas`. In code, use `Indicators`.

### Volume profile, extremes, marks and price lines

```pascal
Stock.ShowVolumeProfile := True;   // the volume of the bars in sight, gathered by price
Stock.ProfileRows := 30;           // number of rows (24 by default)
Stock.ShowExtremes := True;        // labels at the highest and the lowest price in sight

Stock.AddMark(20251121000000, smkBuy, 'buy');             // a triangle pointing up, under the bar's low
Stock.AddMark(20251203000000, smkSell, 'sell', 93500);    // at the price, when one is given
Stock.AddPriceLine(84740, 'my price');
Stock.AddPriceLine(101688, 'target', clRed);
```

The profile and the extremes are counted from the bars in sight, so they change as the view is moved or zoomed. The percentage in an extreme's label is the change from that price to the last close. The kinds of marks are `smkBuy`, `smkSell` and `smkNote`, declared in `Stock.Scene`. A price line does not widen the price axis: a line outside the range of the bars in sight is not shown. `ClearMarks` and `ClearPriceLines` remove them, and all four are kept by `SettingsToJson`.

With `MovablePriceLines` on, the user drags a price line to another price. The cursor turns into an up-and-down arrow over a line, and `OnPriceLineMoved` fires with the number of the line once it is let go; the new price is in `Scene.PriceLines[number].Price`. In code, `Scene.PriceLineAt`, `MovePriceLine` and `RemovePriceLine` find, move and remove a line.

### Alerts

`AddAlert` sets an alert on a price. A price above the last close rings when the stock is at or above it, one below when it is at or below, and `OnAlert` fires. `AddIndicatorAlert` puts a condition on an indicator that is on the chart. The conditions are `saoAbove`, `saoBelow`, `saoCrossUp` and `saoCrossDown`, declared in `Stock.Alerts`.

```pascal
Stock.AddAlert(101688, 'target');
Stock.AddIndicatorAlert('RSI', '', saoCrossDown, 30);
Stock.AddIndicatorAlert('MACD', 'MACD', saoCrossUp, 0, 'Signal');
Stock.OnAlert := StockAlert;

procedure TMainForm.StockAlert(ASender: TObject; const AHit: TStockAlertHit);
begin
  StatusBar.SimpleText := AHit.Text;
end;
```

A price alert rings once; its line then fades, and it rests until `RearmAlert`. An indicator alert rings once for each bar that meets the condition, but not on a bar that met it already when the alert was set. A ring blinks around the bar for ten seconds; turn `HighlightAlerts` off to leave it out. Sounds and messages are up to the app, in `OnAlert`.

The alerts are checked when the last bar changes, by `AddTick`, `Bars.Append` or `Bars.UpdateLast`. Nothing rings when `Bars.SetData` replaces all the bars. The alerts are in `Alerts`, and `SettingsToJson` keeps them. The right-click menu also sets one at the price clicked.

### Replay

`Replay` shows past bars again, one at a time. The indicators and the lines found automatically are worked out from the bars shown so far, so the chart is what one would have seen then. Marks and drawings of later bars, and the later prices of a stock compared, are left out too.

```pascal
Stock.Replay.Start(100);          // the first 100 bars, paused
Stock.Replay.IntervalMs := 300;
Stock.Replay.Play;
```

`StartAt` begins at a date, `Step` moves a bar at a time, `MoveTo` goes there at once, and `Stop` ends it and shows all the bars. `OnReplay` fires at every change, and `Replay.Pause` there stops at a bar of your choice. On the screen, right-click a bar to begin, press Space to play or pause, and Left and Right to move by a bar.

Trades that come in meanwhile are added to the bars and show once the replay ends. No alert rings until then. Replacing the bars with `Bars.SetData` ends the replay.

### Against another stock

`AddCompare` takes the bars of another stock and draws its closes as a line over the prices. The two are brought to the same height at the first bar in sight, so a line above the bars means that the other one has gained more since. The legend of the pane tells its name and its change from that first bar.

```pascal
Stock.AddCompare('KOSPI', IndexBars);            // without a colour, one is taken in turn
Stock.AddCompare('rival', OtherBars, clOlive);
```

Pass the bars in the order of time. Their period may differ: seen in weeks, the last close of the week is used. Moving or zooming the view changes the bar where the two meet, and with it the height of the line; the numbers of the price axis are those of the first stock. `ClearCompares` removes them, and the bars are not kept by `SettingsToJson`. `Scene.CompareValue` and `Scene.CompareChange` tell the height on the axis and the change.

### Drawing tools

Call `StartDrawing` to have the user put down a tool. Once the user has clicked as many points as it needs, the tool is placed and `OnDrawn` fires.

```pascal
StockChart1.StartDrawing(dkTrendLine);      // kinds are in Stock.Drawings, points (TStockPoint) in Stock.Map
```

There are 42 tools (`TStockDrawingKind`): trend line, ray, horizontal and vertical lines, parallel channel, regression line and channel, pitchforks (Schiff and inside too), rectangle, ellipse, circle, arc, Fibonacci (retracement, extension, fan, arc, time zones), percent retracement, Gann (fan, box, angle), speed resistance (fan, arcs), Elliott wave, anchored VWAP, freehand, text, callout, price label, price change lines, measure, long and short positions and others.

A long or short position (`dkLongPosition`, `dkShortPosition`) takes three points in this order: entry, target, stop. It tells the change to the target and to the stop and the ratio of reward to risk, and paints the two boxes in the chart's up and down colours.

To place one in code, pass the kind and its points to `Drawings.Add`. A point is a bar's time and a price, so it stays in place when bars are added or the period changes.

```pascal
var First, Last: TStockPoint;
First := Default(TStockPoint);
First.Time := Bars[0].Time;
First.Price := Bars[0].Low;
Last := Default(TStockPoint);
Last.Time := Bars[High(Bars)].Time;
Last.Price := Bars[High(Bars)].Low;
StockChart1.Drawings.Add(dkTrendLine, [First, Last]);
```

`Selected` is the tool chosen, `DeleteSelected` removes it, and `CancelDrawing` gives up one half drawn.

### The right-click menu

A right click opens a menu that fits the place. On the prices it starts with a line at that price and highlighting the bar; on the pane of an indicator, with removing the indicator. The chart type, the drawing tools, the indicators, what to show, and copying or saving the picture follow. On a drawing it offers to duplicate, lock, reorder or delete it.

To add items of your own, set `PopupMenu` to a `TPopupMenu`: yours come first and the chart's follow after a separator. Turn `ChartMenu` off to leave the chart's out. A chart with `Interactive` off has none.

## Accessibility

A chart is known to a screen reader as an image, and gives its title and the make-up of its traces as its name and value. It does not give each point as an element.
