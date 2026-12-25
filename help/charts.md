# 차트: 프로그래머 안내서

차트 컨트롤은 셋입니다. 화면에서 차트를 다루는 방법은 [차트: 사용자 안내서](charts-user.md)에 있습니다.

| 컨트롤 | 패키지 | 유닛 | 쓰는 곳 |
|---|---|---|---|
| `TChart` | vclchart | `Vcl.Chart` | 선, 막대, 원, 분포, 계층, 지도, 계기, 3D 등 일반 차트 |
| `TStockChart` | vclstock | `Vcl.StockChart` | 봉, 거래량, 지표, 그리기 도구가 있는 주식 차트 |
| `TMapView` | vclchart | `Vcl.MapView` | 구역을 색으로 칠하는 지도 |

셋 다 팔레트의 Chart 페이지에 있습니다. 예제는 샘플 저장소의 `chartexplorer`에 150개가 있고 차트마다 자료를 넘기는 방법과 소스를 보여 줍니다.

## 시작하기

1. 팔레트의 Chart 페이지에서 `TChart`를 폼에 놓습니다.
2. 코드에서 `Figure`에 자료를 더합니다.

```pascal
uses
  Vcl.Chart, Charting.Types, Charting.Figure, Charting.Trace;

procedure TForm1.FormCreate(Sender: TObject);
begin
  Chart1.Figure.AddScatter([2020, 2021, 2022, 2023], [83.5, 83.6, 82.7, 83.5], '기대수명');

  Chart1.Figure.Layout.Title := '한국인의 기대수명';
  Chart1.Figure.Layout.XAxis.TickFormat := '0';
  Chart1.Figure.Layout.YAxis.LabelFormat := '{value}세';
end;
```

그림은 `Figure` 하나로 이루어집니다. `Figure.Data`는 자료 한 벌(트레이스)의 목록이고 `Figure.Layout`은 제목, 범례, 축, 여백 같은 나머지 모두입니다. `Add…` 함수는 트레이스를 더하고 그것을 돌려주므로, 받아서 모양을 고칩니다.

그림을 통째로 바꾸려면 새 `TChartFigure`를 넣습니다. 앞의 것은 차트가 해제합니다. 이미 그려진 그림의 값을 고쳤다면 `Invalidate`를 부릅니다.

```pascal
Chart1.Figure := TChartFigure.Create;
Chart1.Figure.AddBar([0, 1, 2], [12, 30, 21], '판매');
Chart1.Invalidate;
```

폼 디자이너에서는 컴포넌트를 두 번 눌러 편집 창을 엽니다. 그림의 JSON 을 고치면 옆에서 차트가 바로 그려지고 확인을 누르면 `FigureJson`에 저장됩니다.

## 트레이스 더하기

`TChartFigure`의 `Add…` 함수가 차트 종류마다 하나씩 있습니다. 숫자는 모두 `TArray<Double>`로 넘깁니다. 이름이 있는 자리(범주)는 0, 1, 2…를 넘기고 축의 `Categories`에 이름을 적습니다.

| 묶음 | 함수 |
|---|---|
| 선과 영역 | `AddScatter`, `AddFastLine`, `AddArea`, `AddAreaH`, `AddAreaStacked`, `AddAreaStackedPercent`, `AddAreaRange`, `AddBump`, `AddThemeRiver`, `AddTrendline` |
| 막대 | `AddBar`, `AddBarH`, `AddBarStacked`, `AddBarStackedPercent`, `AddBarRange`, `AddLollipop`, `AddDumbbell`, `AddWaterfall`, `AddWing`, `AddEqualizer`, `AddPareto`, `AddGantt` |
| 점과 통계 | `AddBubble`, `AddEffectScatter`, `AddHistogram`, `AddBellCurve`, `AddBoxPlot`, `AddViolin`, `AddBeeswarm`, `AddErrorBars`, `AddDensity2D`, `AddSplom`, `AddArrows` |
| 시세 | `AddCandlestick`, `AddOHLC`, `AddRenko`, `AddKagi`, `AddPointFigure`, `AddEquiVolume`, `AddDarvas` |
| 비율과 관계 | `AddPie`, `AddFunnel`, `AddTreemap`, `AddTreemapTree`, `AddSunburst`, `AddSunburstTree`, `AddIcicle`, `AddSankey`, `AddTree`, `AddGraph`, `AddParallelCoords`, `AddParallelCategories`, `AddWordcloud` |
| 격자와 특수 좌표 | `AddHeatmap`, `AddContour`, `AddCalendar`, `AddImage`, `AddTable`, `AddPolar`, `AddPolarBar`, `AddRadar`, `AddTernary`, `AddSmith`, `AddCarpet`, `AddPolygon` |
| 지도 | `AddMap`, `AddGeoSvg` |
| 계기 | `AddGauge`, `AddGaugeCircular`, `AddGaugeLinear`, `AddBulletGauge`, `AddRadialBar`, `AddSparkline`, `AddIndicator`, `AddIndicatorDelta` |
| 3차원 | `AddSurface3D`, `AddScatter3D`, `AddLine3D`, `AddBubble3D`, `AddBar3D`, `AddMesh3D`, `AddCone3D` |
| 많은 점 | `AddScatterGL`, `AddLinesGL`, `AddGraphGL` |

선 차트는 `AddScatter`로 만듭니다. 선만, 점만, 둘 다는 `Mode`로 고릅니다.

```pascal
var Trace := Chart1.Figure.AddScatter(Months, Temperatures, '평균 기온');
Trace.Mode := cptmLinesMarkers;       // cptmLines, cptmMarkers
Trace.Smooth := True;                 // 부드러운 선
Trace.Line.Width := 2;
Trace.Line.Color := ParseColor('#D62728', Trace.Line.Color);   // Charting.Color
Trace.Marker.Size := 6;
```

트레이스에서 자주 쓰는 속성입니다.

| 속성 | 뜻 |
|---|---|
| `Name` | 범례와 값 표시에 나오는 이름 |
| `Visible` | 그릴지 |
| `Mode` | 선, 점, 선과 점 |
| `Line` | 선의 색(`Color`), 굵기(`Width`), 모양(`Dash`), 그라디언트 |
| `Marker` | 점의 색, 크기, 모양(`Shape`), 테두리. `ColorArray`와 `SizeArray`로 점마다 다르게 |
| `Fill` | 영역을 채우는 색 |
| `Bar` | 막대의 너비 비율, 값 이름표, 바탕, 쌓는 묶음 |
| `Smooth`, `Step` | 부드러운 선, 계단 선 |
| `EndLabel` | 선 끝에 이름 쓰기 |
| `HAxis`, `VAxis` | 쓸 축. 아래 "축 네 개" 참고 |

색을 정하지 않으면 `Layout.Colorway`의 색이 트레이스 순서대로 쓰입니다.

## 축

`Layout`에 축이 넷 있습니다. `XAxis`(아래), `XAxisTop`(위), `YAxis`(왼쪽), `YAxisRight`(오른쪽)입니다.

```pascal
var Axis := Chart1.Figure.Layout.XAxis;
Axis.AxisType := cpatCategory;                    // cpatLinear, cpatLog, cpatDate, cpatCategory
Axis.Categories := ['1월', '2월', '3월'];
Axis.Title := '월';
Axis.LabelAngle := -45;

Chart1.Figure.Layout.YAxis.SetRange(0, 100);      // 범위를 직접 정한다. AutoRange 가 꺼진다
Chart1.Figure.Layout.YAxis.TickFormat := '#,##0';
```

| 속성 | 뜻 |
|---|---|
| `AxisType` | 숫자, 로그, 날짜, 범주. 날짜 축의 값은 `TDateTime`입니다 |
| `SetRange`, `AutoRange` | 범위를 정하거나 자료에서 구하기 |
| `Inverse` | 뒤집기 |
| `Position` | 축의 자리. 가로축은 `cpapBottom`·`cpapTop`, 세로축은 `cpapLeft`·`cpapRight` |
| `TickFormat` | 눈금 숫자의 서식(`'0'`, `'#,##0'`, `'0.0'`) |
| `LabelFormat` | 눈금 글의 틀. `{value}` 자리에 숫자가 들어갑니다(`'{value}세'`) |
| `TickUnit` | 천, 백만, 십억 단위로 줄여 쓰기 |
| `IntegerTicks`, `LabelInterval` | 정수 눈금만, 몇 개마다 이름표 |
| `Title`, `TitleFontName`, `TitleFontSize`, `TitleBold`, `TitleColor` | 축 제목과 글꼴 |
| `LabelFontName`, `LabelFontSize`, `LabelBold`, `LabelColor`, `LabelAngle` | 눈금 글의 글꼴과 각도 |
| `ShowLine`, `ShowTicks`, `ShowGrid`, `ShowLabels`, `ShowMinorTicks`, `ShowMinorGrid` | 축 선, 눈금, 격자, 글을 그릴지 |
| `Breaks` | 축을 끊는 자리 |

### 축 네 개

단위가 다른 두 자료는 트레이스의 `VAxis`를 오른쪽으로 돌려 한 그림에 그립니다. 위쪽 가로축은 `HAxis`로 고릅니다.

```pascal
Chart1.Figure.AddBar(Positions, Rain, '강수량');

var Trace := Chart1.Figure.AddScatter(Positions, Temperatures, '기온');
Trace.VAxis := cvaRight;      // 가로축을 위로 돌리려면 Trace.HAxis := chaTop

Chart1.Figure.Layout.YAxis.LabelFormat := '{value}mm';
Chart1.Figure.Layout.YAxisRight.LabelFormat := '{value}°C';
```

마우스로 확대하거나 끌면 네 축이 함께 움직입니다.

## 제목, 범례, 표시

```pascal
var Layout := Chart1.Figure.Layout;
Layout.Title := '월별 강수량과 기온';
Layout.Subtitle := '서울, 2025년';
Layout.TitleAlign := ctaCenter;
Layout.TitleFontSize := 18;

Layout.ShowLegend := True;
Layout.LegendPosition := cplpTopRight;          // cplpTopLeft, cplpBottomLeft, cplpBottomRight
Layout.LegendOrientation := cploVertical;       // cploHorizontal: plot 폭을 넘으면 여러 줄로 넘어간다
```

제목, 부제목, 범례, 축 제목, 눈금 글은 글꼴과 크기, 색을 저마다 정합니다.

그림 위에 기준을 표시하는 함수입니다.

```pascal
Layout.AddMarkLine(cpmlHorizontal, 50, '목표', LineColor);      // 가로 또는 세로 기준선
Layout.AddMarkArea(2008, 2009, '금융위기', AreaColor);          // 가로축의 구간
Layout.AddMarkPoint(2021, 83.6, '최고', PointColor);            // 한 점
```

그 밖의 `Layout` 속성입니다.

| 속성 | 뜻 |
|---|---|
| `PaperColor`, `PlotColor` | 그림 전체의 바탕과 자료가 그려지는 자리의 바탕 |
| `Colorway` | 트레이스에 차례로 쓰이는 색 |
| `Margin`, `AutoMargin`, `OuterMargin` | 여백 |
| `ShowBorder`, `BorderColor`, `BorderWidth` | 테두리 |
| `ShowDataZoom`, `DataZoomStart`, `DataZoomEnd` | 아래에 범위 막대를 두기. 값은 0~100의 백분율입니다 |
| `AxisPointer` | 마우스 자리에 축 안내선 |
| `Animation` | 그릴 때 움직임 |
| `Draggable` | 사용자가 점을 끌어 값을 고치게 하기 |
| `DrawMode` | 사용자가 눌러서 점을 더하게 하기 |

## JSON 으로 그리기

`FigureJson`에 그림 전체를 JSON 으로 넣을 수 있습니다. Plotly 의 figure(`data`와 `layout`)와 ECharts 의 option 을 읽습니다. 읽은 뒤에는 코드로 만든 그림과 같아서 `Figure`로 더 고칠 수 있습니다.

```pascal
Chart1.FigureJson.Text := TFile.ReadAllText('figure.json');
Chart1.Figure.Layout.XAxis.TickFormat := '0';
```

JSON 을 읽지 못하면 앞의 그림이 그대로 남습니다. 폼에 저장되는 것도 이 속성입니다.

JSON 의 `layout`에 `css`를 적으면 그림의 부분에 스타일을 줍니다. 코드에서는 `Layout.Css`입니다.

```css
.title { color: #5B3F57; font-size: 24px; font-weight: bold }
.paper { background-color: #FBF7F4 }
.plot  { background-color: #F3EAF1 }
```

선택자는 `.title`, `.subtitle`, `.paper`, `.plot`, `.legend`, `.axis-title`, `.axis-label`, `.x-axis-title`, `.y-axis-title`, `.x-axis-label`, `.y-axis-label`이고, 속성은 `color`, `background-color`, `border-color`, `border-width`, `font-family`, `font-size`, `font-weight`입니다.

## 색과 테마

`ThemeColors`가 켜져 있으면(기본) 바탕, 글, 격자, 범례의 색을 프로그램의 테마에서 가져오므로 밝은 테마와 어두운 테마에 맞춰 바뀝니다. 그림에 적은 색을 그대로 쓰려면 끕니다.

## 그림으로 내보내기

```pascal
Chart1.SaveToPng('C:\work\chart.png');         // 둘째 인자는 배율. 2 를 주면 가로세로 두 배
Chart1.SaveToSvg('C:\work\chart.svg');
Chart1.CopyToClipboard;
```

`TStockChart`에도 같은 세 함수가 있습니다.

## 사용자 조작 다루기

| 속성·이벤트 | 뜻 |
|---|---|
| `Interactive` | 마우스로 확대하고 옮기게 할지(기본 켬) |
| `ShowTooltip` | 마우스 자리의 값을 보여 줄지(기본 켬) |
| `OnViewChanged` | 사용자가 보는 범위를 바꾼 뒤 |
| `ResetView` | 범위를 처음으로 |
| `SetViewRangeX`, `SetViewAutoX`, `ViewRangeX` | 가로 범위를 정하거나 읽기 |
| `OnPartClick` | 그림의 한 부분을 눌렀을 때(끌지 않고 뗐을 때) |
| `PartAt`, `PartRect` | 그 자리에 있는 부분, 그 부분이 차지한 자리 |
| `SelectedPart`, `SelectedTrace` | 고른 부분과 고른 시리즈 |

### 부분을 눌러 고르기

그림에서 누를 수 있는 부분은 `TChartPart`로 나뉩니다: 바탕(`chpPaper`), 제목(`chpTitle`), 부제(`chpSubtitle`), 범례(`chpLegend`), plot 영역(`chpPlot`), 축 넷(`chpXAxis`, `chpYAxis`, `chpXAxisTop`, `chpYAxisRight`), 시리즈(`chpTrace`). `OnPartClick`은 누른 부분과 함께 시리즈와 점의 번호를 넘깁니다. 시리즈는 점과 선, 막대의 몸통에서 잡히고, 범례의 항목을 누르면 부분은 `chpLegend`인 채로 그 항목의 시리즈가 함께 옵니다.

고른 표시는 저절로 나타나지 않으므로 이벤트에서 직접 넣습니다. `SelectedTrace`에 시리즈를 넣으면 그 시리즈가 도드라지고 나머지는 흐려지며, `SelectedPart`에 다른 부분을 넣으면 그 둘레에 끊긴 테두리가 그려집니다. 이 표시는 화면에만 있고 내보낸 그림에는 없습니다.

```pascal
procedure TForm1.ChartPartClick(ASender: TObject; APart: TChartPart; ATrace: TChartTrace; APoint: Integer);
begin
  if ATrace <> nil then
    Chart1.SelectedTrace := ATrace       // 시리즈, 또는 범례에서 그 시리즈의 항목
  else
    Chart1.SelectedPart := APart;        // 제목, 범례, 축, plot, 바탕
end;
```

`chartexplorer`는 이 이벤트를 받아 고른 부분의 설정을 속성 창 맨 위에 펼칩니다.

차트는 보기 명령(확대, 축소, 원래대로)과 편집의 복사, 파일 내보내기의 대상이 됩니다. 프로그램에 표준 액션이 있으면 차트에 포커스가 있을 때 그 명령이 차트에 닿습니다.

## 영역 나누기

가로축은 같고 세로축은 다른 그림 여럿을 위아래로 쌓으려면 `Charting.Panes`의 `TChartPanes`를 씁니다. 그림(`TChartFigure`)을 영역마다 하나씩 만들고 높이의 비중과 함께 `TChartPanes.Render`에 넘겨 캔버스에 그립니다. 가로축의 눈금과 제목은 맨 아래 영역에만 그려지며 가로 범위는 부르는 쪽에서 모든 그림에 같게 정해 둡니다. 경계를 끌어 높이를 바꾸는 계산은 `SplitterAt`과 `DragSplitter`가 합니다. `Render`의 마지막 인자(`AGap`)에 0을 주면 영역이 틈 없이 맞붙고, 이때 값축의 `LabelsInside`를 켜면 끝에 걸린 이름이 이웃 영역으로 넘어가지 않습니다. 주식 차트는 이렇게 그리며, 경계 위에서 커서가 위아래 화살표로 바뀝니다.

이것을 컨트롤로 감싼 예가 `chartexplorer`의 `PanesView.pas`입니다. 봉과 지표를 나누는 주식 화면이라면 아래의 `TStockChart`가 이미 영역을 나눕니다.

## 주식 차트

`TStockChart`는 봉(시간, 시가, 고가, 저가, 종가, 거래량)을 받아 가격, 거래량, 지표를 영역으로 나누어 그립니다.

```pascal
uses
  Vcl.StockChart, Stock.Types, Stock.Scene, Stock.Csv;

StockChart1.Bars.SetData(TStockCsv.LoadFromFile('C:\work\prices.csv'));
StockChart1.IndicatorList.Text := 'PriceMA';
StockChart1.ShowLast(120);          // 마지막 120개 봉을 보여 준다
```

CSV 는 첫 줄이 열 이름이어야 하고, `time`/`date`, `open`, `high`, `low`, `close`, `volume`과 한국어 이름(일자, 시가, 고가, 저가, 종가, 거래량)을 알아봅니다. 줄의 순서는 상관없습니다.

봉을 직접 만들 때는 `TStockBar.Make`를 씁니다. 시간은 `StockTime(날짜)`로 바꿉니다.

```pascal
var Bars: TStockBarArray := [
  TStockBar.Make(StockTime(EncodeDate(2026, 12, 23)), 71000, 71900, 70600, 71500, 12500000),
  TStockBar.Make(StockTime(EncodeDate(2026, 12, 24)), 71500, 72300, 71200, 72100, 14100000)];
StockChart1.Bars.SetData(Bars);
```

| 속성·함수 | 뜻 |
|---|---|
| `Kind` | 봉의 모양(`Stock.Scene`): `sckCandle`, `sckBar`, `sckHlcBar`, `sckHeikinAshi`, `sckLine`, `sckArea`, `sckRenko`, `sckLineBreak`, `sckKagi`(카기), `sckPointFigure`(점수도), `sckEnvelope`(종가선을 고저 띠로 감싸기), `sckEquiVolume`(폭이 거래량인 상자), `sckCandleVolume`(봉 아래에 거래량), `sckFlow`(시가에서 종가로 잇는 선), `sckScatter`(종가마다 점), `sckMesh`(시고저종 선 넷), `sckSwing`(꺾인 자리 사이의 상자), `sckZigZag`(꺾인 자리를 잇는 선) |
| `Frame`, `FrameCount` | 봉을 모으는 주기: 틱, 초, 분, 일, 주, 월, 년과 그 개수(5분봉은 `stfMinute`와 5) |
| `LogScale` | 가격 축을 로그로 |
| `ShowVolume` | 거래량 영역 |
| `BoxSize` | 렌코와 점수도의 상자 크기, 카기가 꺾이는 되돌림. 0이면 봉에서 정합니다. 점수도의 열은 `ReversalBoxes`칸(기본 3)을 되돌면 바뀝니다 |
| `SwingPercent` | `sckSwing`과 `sckZigZag`가 꺾이는 되돌림(%). 기본 5는 일봉에 맞춘 값이라 분봉에는 작게 줍니다 |
| `PriceFormat` | 가격의 서식 |
| `ShowCrosshair` | 마우스 자리의 십자선과 값 |
| `Colors`, `BarStyle` | 오른 봉과 내린 봉의 색, 봉의 모양 |
| `ShowLast(개수)` | 마지막 봉들이 보이게 |
| `ShowTodayBar` | 분봉처럼 하루 안의 봉을 볼 때, 가격 영역의 오른쪽 끝에 오늘 하루를 큰 봉 하나로 그리기. 고가·저가에 값과 처음 나온 시각이 붙고, 앞 봉의 종가에서 지금 값까지는 진한 색으로 덧칠됩니다. 체결 효과는 이 봉의 몸통 위아래에서 뜹니다. 기간의 봉들은 이 봉의 왼쪽까지만 그려집니다 |
| `ShowTodayVolume` | 당일 봉 왼쪽에 봉마다의 거래량(아래가 그날의 첫 봉, 위가 마지막 봉)을, 거래량 영역에 매도:매수 비율을 곁들이기. 기본으로 켜져 있고 `ShowTodayBar`를 따라 보입니다. 비율은 오른 봉을 매수, 내린 봉을 매도로 어림한 값이라 실제 체결 방향과 다를 수 있습니다 |
| `SetOrderBook(매도 호가들, 매수 호가들)` | 호가 잔량을 당일 봉 오른쪽에 단계마다 가로 막대로 그리기. 위아래에 쪽마다의 합계와 앞서 넘긴 것에서 달라진 양이, 왼쪽에 매도:매수 비율이 붙습니다. `ShowTodayBar`가 켜져 있어야 보이며, 받아 오는 일은 앱의 몫입니다(`ClearOrderBook`으로 지움) |
| `ShowAutoLevels` | 지지·저항선을 스스로 찾아 그리기. 고점과 저점이 여러 번 닿은 가격대에 점선을 긋고 값과 닿은 횟수를 적습니다. 조건은 `LevelParams`(되돌림 %, 묶는 거리 %, 닿은 횟수, 선의 수)로 바꾸고, 찾은 선은 `AutoLevels`로 읽습니다. 기본 조건은 일봉에 맞춘 것이라 분봉에는 되돌림을 작게 줍니다 |
| `ShowAutoTrends` | 추세선을 스스로 찾아 그리기. 저점끼리 이은 지지선과 고점끼리 이은 저항선 가운데 아직 뚫리지 않고 가장 많이 닿은 것을 하나씩 긋습니다. 조건은 `TrendParams`, 찾은 선은 `AutoTrends` |
| `ShowMinimap` | 맨 아래에 전체 기간을 작게 보이고 지금 보는 범위를 표시합니다. 범위를 끌면 옮겨지고, 양 끝을 끌면 넓어지거나 좁아지며, 바깥을 누르면 그리로 갑니다. 높이가 240보다 낮은 차트와 저장한 그림에는 나오지 않습니다 |
| `LongerBars` | 봉 뒤에 옅게 겹쳐 그릴 더 긴 기간의 봉. 일봉에 `1w, 1mo`, 5분봉에 `30m, 1h`처럼 쉼표로 나눠 적습니다. 단위는 `s`, `m`, `h`, `d`, `w`, `mo`, `y`이고 일 이상은 하나씩만 됩니다 |
| `Session` | 정규장의 시간. `TStockSession.Korea`(09:00~15:30)나 `TStockSession.Make(시, 분, 시, 분)`으로 줍니다. 끝이 시작보다 이르면 자정을 넘는 장으로 보고(`Make(18, 0, 5, 0)`), 새벽의 봉을 장이 시작한 날에 넣어 당일 봉·등락률·일봉 이상의 묶음을 셉니다. 정해 두면 등락률이 전날 장중 종가에 견주어지고, `AddTick`이 종가 단일가 체결을 마지막 장중 봉에 합칩니다. `ShowSessionShade`는 장 밖 봉의 뒤를 옅게 칠하고, `ShowSessionPrices`는 날마다 정규장 시가·종가에 선을 긋고, `RegularOnly`는 장 밖 체결을 버립니다 |
| `ShowLastChange` | 현재가 꼬리표 옆에 등락률 적기. 분봉이면 전날 마지막 종가에, 일봉 이상이면 앞 봉의 종가에 견줍니다 |
| `SetPriceLimits(상한가, 하한가)` | 오늘의 상한가와 하한가에 선 긋기. 값이 보이는 범위에 들 때만 그려집니다. `ShowLimitGauge`를 켜면 범위 밖이어도 지금 값이 둘 사이의 어디인지를 가격 영역 오른쪽 위에 막대로 보입니다. 값은 앱이 받아 와 넘기고, 종목이나 날이 바뀌면 다시 넘기거나 `ClearPriceLimits`로 지웁니다 |
| `ShowBarTip` | 마우스가 봉 위에 있을 때 그 봉의 일시·시가·고가·저가·종가·등락·거래량을 상자로 보이기(십자선이 켜져 있어야 함) |
| `HighlightBar(시각, 방법, 색, 깜박임, 지속 ms, 글자, 까닭)` | 알림이나 신호가 난 봉을 눈에 띄게 하기. 방법은 테두리(`sheOutline`)·채움(`sheFill`)·봉 위의 동그란 표(`sheMarker`)·고리(`sheRing`). 지속 시간이 지나면 5초에 걸쳐 흐려지다 없어지고, 0이면 `RemoveHighlight`나 `ClearHighlights`로 지울 때까지 남습니다. 까닭(`shsAlert`·`shsAI`·`shsSignal`·`shsSearch`·`shsUser`·`shsTrade`·`shsAuto`)을 주면 한 봉에 여럿이 겹칠 때 알림부터 이 차례로 위에 그려지고, 색에 `clDefault`를 주면 까닭마다 정해진 색을 씁니다. `ClearHighlights(까닭)`은 그것만 지웁니다 |
| `AddTick(시간, 가격, 거래량)` | 실시간 체결 하나를 더하기. 마지막 봉이 바뀌거나 새 봉이 생깁니다. 이미 지난 봉의 늦은 체결과 잘못된 값(가격 0 이하, 음수 거래량)은 버리며, 결과(`strIgnored`·`strUpdated`·`strAppended`)를 돌려줍니다. 체결의 수량은 마지막 봉 옆에서 떠오르며 사라집니다 — 앞 체결보다 오른 값이면 봉 위로, 내린 값이면 아래로(`ShowTickEffect`로 끄고 `TickEffectMs`로 시간을 정함) |
| `Bars.Append`, `Bars.UpdateLast`, `Bars.UpdateOrInsert` | 봉을 더하거나 고치기 |
| `SettingsToJson`, `LoadSettings` | 지표와 그린 도구, 화면 설정을 JSON으로 저장하고 되살리기. 봉은 들지 않습니다. 아래 "설정을 JSON으로"를 보세요 |

### 설정을 JSON으로

`LoadSettings`로 여러 설정을 한 번에 넣습니다. 적힌 키만 바뀌고 나머지는 그대로입니다.

```pascal
StockChart1.LoadSettings('''
  {
    "Kind": "candle", "Frame": "minute", "FrameCount": 5,
    "LogScale": true, "ShowAutoLevels": true,
    "levelParams": { "swingPercent": 0.3 },
    "session": { "startMinute": 540, "endMinute": 930, "foldUntilMinute": 931 },
    "indicators": [ { "type": "RSI", "pane": 2, "params": { "period": 9 } } ],
    "priceLines": [ { "price": 52000, "text": "매입가", "color": "#CC6633" } ]
  }
  ''');
```

키는 속성 이름이고 대소문자를 가리지 않습니다. 속성 하나로 적히지 않는 것은 `indicators`, `heights`, `priceLines`, `marks`, `drawings`, `session`, `levelParams`, `trendParams`, `colors`, `barStyle`에 적습니다. 목록은 적힌 것으로 전체가 바뀝니다.

읽지 못한 키와 값은 `LoadSettings`가 목록으로 돌려주며, 나머지는 그대로 들어갑니다. `SettingsToJson`은 기본값까지 모두 적으므로 다시 읽으면 저장한 때의 상태로 돌아옵니다. 봉, 견주는 종목, 봉 강조, 호가 잔량은 들지 않습니다. 값의 표기는 [객체를 JSON으로](object-json.md)를 따릅니다.

### 지표

`IndicatorList`에 한 줄에 하나씩 적습니다. 이름 뒤에 `이름=값`으로 인자를 줍니다. 가격 위에 겹치는 지표는 가격 영역에, 그 밖의 것은 아래에 새 영역으로 들어갑니다.

```pascal
StockChart1.IndicatorList.Add('BollingerBands period=20');
StockChart1.IndicatorList.Add('RSI period=14');
StockChart1.IndicatorList.Add('MACD');
```

자주 쓰는 이름은 `PriceMA`, `SMA`, `EMA`, `BollingerBands`, `Envelope`, `Ichimoku`, `VWAP`, `PSAR`, `Supertrend`, `RSI`, `MACD`, `Stochastic`, `CCI`, `WilliamsR`, `ROC`, `Momentum`, `ATR`, `ADX`, `DMI`, `OBV`, `MFI`, `CMF`, `Disparity`, `PsychLine`, `VR`입니다. 이를 포함해 백여 가지가 있고, 전체는 `Stock.Indicators.pas`의 등록 목록에 있습니다. 코드로 다루려면 `Indicators`를 씁니다.

### 매물대, 최고·최저, 표시와 가격선

```pascal
Stock.ShowVolumeProfile := True;   // 매물대: 보이는 봉의 거래량을 가격 구간별로
Stock.ProfileRows := 30;           // 구간 수(기본 24)
Stock.ShowExtremes := True;        // 보이는 구간의 최고가와 최저가에 이름표

Stock.AddMark(20251121000000, smkBuy, '매수');            // 봉의 저가 아래에 위를 가리키는 세모
Stock.AddMark(20251203000000, smkSell, '매도', 93500);    // 값을 주면 그 값에
Stock.AddPriceLine(84740, '매입가');
Stock.AddPriceLine(101688, '목표가', clRed);
```

매물대와 최고·최저는 보이는 봉으로 셉니다. 화면을 옮기거나 키우면 함께 바뀝니다. 최고·최저 이름표의 괄호 안은 그 값에서 마지막 종가까지의 등락률입니다. 표시의 종류는 `smkBuy`, `smkSell`, `smkNote`이고 `Stock.Scene`에 있습니다. 가격선은 값축의 범위를 바꾸지 않으므로 보이는 봉의 범위를 벗어난 선은 나타나지 않습니다. `ClearMarks`와 `ClearPriceLines`로 지우며, 넷 다 `SettingsToJson`에 함께 담깁니다.

`MovablePriceLines`를 켜면 사용자가 가격선을 끌어 다른 값으로 옮길 수 있습니다. 선 위에서는 커서가 위아래 화살표로 바뀌고, 옮기고 떼면 `OnPriceLineMoved`가 선의 번호와 함께 납니다. 새 값은 `Scene.PriceLines[번호].Price`에 있습니다. 코드에서는 `Scene.PriceLineAt`, `MovePriceLine`, `RemovePriceLine`으로 찾고 옮기고 지웁니다.

### 알림

`AddAlert`는 가격 알림을 겁니다. 마지막 종가보다 높은 값이면 그 이상, 낮은 값이면 그 이하가 될 때 `OnAlert`가 납니다. `AddIndicatorAlert`는 차트에 있는 지표에 조건을 겁니다. 조건은 `saoAbove`, `saoBelow`, `saoCrossUp`, `saoCrossDown`이고 `Stock.Alerts`에 있습니다.

```pascal
Stock.AddAlert(101688, '목표가');
Stock.AddIndicatorAlert('RSI', '', saoCrossDown, 30);
Stock.AddIndicatorAlert('MACD', 'MACD', saoCrossUp, 0, 'Signal');
Stock.OnAlert := StockAlert;

procedure TMainForm.StockAlert(ASender: TObject; const AHit: TStockAlertHit);
begin
  StatusBar.SimpleText := AHit.Text;
end;
```

가격 알림은 한 번 울리면 선이 흐려지고 `RearmAlert`를 부를 때까지 쉽니다. 지표 알림은 조건에 맞는 봉마다 한 번 울리며, 걸 때 이미 맞아 있던 봉에서는 울리지 않습니다. 울린 봉에는 고리가 10초 동안 깜박입니다. `HighlightAlerts`를 끄면 고리가 없어집니다. 소리나 메시지는 `OnAlert`에서 앱이 냅니다.

판정은 `AddTick`, `Bars.Append`, `Bars.UpdateLast`로 마지막 봉이 바뀔 때 합니다. `Bars.SetData`로 봉을 통째로 바꿀 때에는 울리지 않습니다. 걸어 둔 알림은 `Alerts`에 있고 `SettingsToJson`에 함께 담깁니다. 오른쪽 단추 메뉴에서도 누른 값에 알림을 걸 수 있습니다.

### 다시 보기

`Replay`는 지난 봉을 하나씩 다시 보입니다. 지표와 자동으로 찾는 선은 보인 봉만으로 셈하므로 그때 보였을 모습 그대로입니다. 그 뒤에 붙인 표시와 그린 도구, 견주는 종목의 값도 나오지 않습니다.

```pascal
Stock.Replay.Start(100);          // 처음 100봉만 보이고 멈춘 채 시작
Stock.Replay.IntervalMs := 300;
Stock.Replay.Play;
```

`StartAt`은 날짜로 시작하고, `Step`은 한 봉씩, `MoveTo`는 한 번에 옮기며, `Stop`은 끝내고 모든 봉을 보입니다. 상태가 바뀔 때마다 `OnReplay`가 나므로 거기서 `Replay.Pause`로 원하는 봉에 멈출 수 있습니다. 화면에서는 봉을 오른쪽 단추로 눌러 시작하고, 사이띄개로 재생하거나 멈추고, 왼쪽과 오른쪽 글쇠로 한 봉씩 옮깁니다.

다시 보는 동안 들어온 체결은 봉에 쌓였다가 끝내면 보입니다. 그동안 알림은 울리지 않습니다. `Bars.SetData`로 봉을 통째로 바꾸면 다시 보기가 끝납니다.

### 다른 종목과 견주기

`AddCompare`는 다른 종목의 봉을 받아 그 종가를 가격 위에 선으로 겹칩니다. 보이는 첫 봉에서 두 종목의 높이를 맞추므로, 선이 봉보다 위에 있으면 그동안 그 종목이 더 올랐다는 뜻입니다. 영역의 이름 줄에는 종목 이름과 그 첫 봉부터의 등락률이 적힙니다.

```pascal
Stock.AddCompare('KOSPI', IndexBars);            // 색을 주지 않으면 차례대로 고른다
Stock.AddCompare('경쟁사', OtherBars, clOlive);
```

견주는 봉은 시각의 순서대로 넘깁니다. 기간이 달라도 됩니다. 주봉으로 보면 그 주의 마지막 종가를 씁니다. 화면을 옮기거나 키우면 맞추는 봉이 달라져 선의 높이도 함께 바뀌며, 값축의 숫자는 본 종목의 가격입니다. `ClearCompares`로 지우고, 봉은 `SettingsToJson`에 담기지 않습니다. 맞춘 높이와 등락률은 `Scene.CompareValue`와 `Scene.CompareChange`로 읽습니다.

### 그리기 도구

사용자가 도구를 놓게 하려면 `StartDrawing`을 부릅니다. 사용자가 필요한 수만큼 점을 누르면 도구가 놓이고 `OnDrawn`이 납니다.

```pascal
StockChart1.StartDrawing(dkTrendLine);      // 종류는 Stock.Drawings, 점(TStockPoint)은 Stock.Map
```

도구는 추세선, 반직선, 수평선, 수직선, 평행 채널, 회귀선과 회귀 채널, 피치포크(시프, 안쪽 포함), 사각형, 타원, 원, 호, 피보나치(되돌림, 확장, 팬, 호, 시간대), 백분율 되돌림, 갠(팬, 상자, 각도), 속도 저항(팬, 호), 엘리엇 파동, 고정 VWAP, 자유 곡선, 글, 말풍선, 가격 이름표, 가격 변화선, 재기, 매수·매도 포지션 등 42가지입니다(`TStockDrawingKind`).

매수·매도 포지션(`dkLongPosition`, `dkShortPosition`)은 들어간 값, 목표, 손절의 차례로 세 점을 받습니다. 목표와 손절까지의 등락률과 손익비를 적고, 이익과 손실의 상자를 차트의 오름색과 내림색으로 칠합니다.

코드로 놓으려면 `Drawings.Add`에 종류와 점을 넘깁니다. 점은 봉의 시간과 가격이어서 봉이 더해지거나 주기가 바뀌어도 제자리에 있습니다.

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

고른 도구는 `Selected`, 지우기는 `DeleteSelected`, 놓다가 그만두기는 `CancelDrawing`입니다.

### 오른쪽 단추 메뉴

차트를 오른쪽 단추로 누르면 누른 자리에 맞는 메뉴가 뜹니다. 가격 영역에서는 그 가격에 선 긋기와 봉 강조가, 지표 영역에서는 지표 지우기가 맨 앞에 옵니다. 그 뒤로 차트 종류, 그리기 도구, 지표, 표시, 그림 복사와 저장이 이어집니다. 그린 도구 위에서 누르면 복제, 잠금, 순서 바꾸기, 삭제가 나옵니다.

앱의 항목을 더하려면 `PopupMenu`에 `TPopupMenu`를 겁니다. 앱의 항목이 먼저 오고 차트의 항목이 구분선 뒤에 붙습니다. 차트의 항목이 필요 없으면 `ChartMenu`를 끕니다. `Interactive`를 끈 차트에는 나오지 않습니다.

## 접근성

차트는 화면 낭독기에 그림으로 알려지고 제목과 트레이스 구성을 이름과 값으로 내놓습니다. 점 하나하나를 따로 내놓지는 않습니다.
