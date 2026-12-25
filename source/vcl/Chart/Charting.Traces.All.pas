unit Charting.Traces.All;

// Chart 내장 트레이스 렌더러 일괄 링크(등록) 유닛.
//
// 각 Charting.Traces.* 유닛은 자신의 initialization 에서 TChartTraceRegistry 에 렌더러를 자가
// 등록한다. 따라서 소비자가 해당 유닛을 링크(uses)하지 않으면 렌더러가 등록되지 않고,
// 렌더 시 TChartTraceRegistry.Find 가 nil 을 반환해 트레이스(선/막대/파이 등)가 전혀 그려지지
// 않는다(축·격자·제목만 표시됨).
//
// 소비 애플리케이션은 개별 트레이스 유닛을 일일이 나열하는 대신 이 유닛 하나만 uses 하면
// 전체 표준 트레이스가 링크·등록된다.
//
// 주의: ScatterGL/LinesGL/GraphGL 은 이름과 달리 OpenGL 이 아니라 CPU 픽셀버퍼(Charting.PixelBuffer)로 그린다.

interface

{$REGION 'uses'}
uses
  Charting.Traces.Scatter,
  Charting.Traces.Bar,
  Charting.Traces.Area,
  Charting.Traces.Pie,
  Charting.Traces.Polar,
  Charting.Traces.PolarBar,
  Charting.Traces.Radar,
  Charting.Traces.Scatter3D,
  Charting.Traces.Surface3D,
  Charting.Traces.Mesh3D,
  Charting.Traces.Cone3D,
  Charting.Traces.ErrorBar,
  Charting.Traces.Arrow,
  Charting.Traces.Ternary,
  Charting.Traces.Icicle,
  Charting.Traces.Image,
  Charting.Traces.Calendar,
  Charting.Traces.Splom,
  Charting.Traces.Darvas,
  Charting.Traces.ParCats,
  Charting.Traces.ScatterGL,
  Charting.Traces.LinesGL,
  Charting.Traces.GraphGL,
  Charting.Traces.ParCoords,
  Charting.Traces.ThemeRiver,
  Charting.Traces.Table,
  Charting.Traces.Carpet,
  Charting.Traces.Treemap,
  Charting.Traces.Sunburst,
  Charting.Traces.Graph,
  Charting.Traces.Tree,
  Charting.Traces.Indicator,
  Charting.Traces.Polygon,
  Charting.Traces.Waterfall,
  Charting.Traces.Heatmap,
  Charting.Traces.Contour,
  Charting.Traces.Box,
  Charting.Traces.Violin,
  Charting.Traces.Beeswarm,
  Charting.Traces.EffectScatter,
  Charting.Traces.Funnel,
  Charting.Traces.RadialBar,
  Charting.Traces.Sankey,
  Charting.Traces.Candlestick,
  Charting.Traces.OHLC,
  Charting.Traces.EquiVolume,
  Charting.Traces.Kagi,
  Charting.Traces.Renko,
  Charting.Traces.PointFigure,
  Charting.Traces.GeoSvg,
  Charting.Traces.Map,
  Charting.Traces.Smith,
  Charting.Traces.BarRange,
  Charting.Traces.AreaRange,
  Charting.Traces.Dumbbell,
  Charting.Traces.Lollipop,
  Charting.Traces.Equalizer,
  Charting.Traces.Wing,
  Charting.Traces.Bump,
  Charting.Traces.Gauge,
  Charting.Traces.Wordcloud,
  Charting.Traces.Gantt;
{$ENDREGION}

implementation

end.
