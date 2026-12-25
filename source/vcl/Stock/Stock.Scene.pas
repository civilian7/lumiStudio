/// <summary>주식 차트의 그림 — 봉, 거래량, 지표를 위아래 영역으로 나누어 그린다. 컨트롤 없이도 쓴다(파일, 서버).</summary>
/// <remarks>축과 격자는 다른 차트와 같은 것이 그린다(Charting.Panes). 여기서는 그 안에 봉과 선을 그린다.</remarks>
unit Stock.Scene;

interface

{$REGION 'uses'}
uses
  System.Types,
  System.UITypes,
  System.SysUtils,
  System.Math,
  System.Generics.Collections,
  System.Json,
  Vcl.Graphics,
  Vcl.Canvas,
  Charting.Types,
  Charting.Figure,
  Charting.Pipeline,
  Stock.Types,
  Stock.Bars,
  Stock.Periods,
  Stock.Map,
  Stock.Indicators.Types,
  Stock.Indicators,
  Stock.Drawings,
  Stock.Alerts,
  Stock.Levels;
{$ENDREGION}

type
  /// <summary>봉을 그리는 모양. 렌코·삼선전환·카기·점수도는 시간을 버리고 봉을 새로 만든다 — 지표도 그 봉으로 센다.</summary>
  /// <remarks>
  ///   <para>sckEnvelope 굵은 종가선을 고가와 저가의 옅은 띠로 감싼 것. sckEquiVolume 고가에서 저가까지의 상자로, 폭이 거래량이다.
  ///   sckCandleVolume 봉과 함께 가격 영역의 아래에 거래량. sckFlow 봉마다 시가에서 종가로 비스듬한 선. sckScatter 종가마다 점.
  ///   sckMesh 고가·저가·시가·종가의 선 넷.</para>
  ///   <para>sckSwing 과 sckZigZag 는 SwingPercent 만큼 되돌 때마다 꺾어, 그 사이를 상자와 선으로 그린다. 마지막 것은 아직 가고
  ///   있는 흐름이라 새 봉이 오면 바뀔 수 있다.</para>
  /// </remarks>
  TStockChartKind = (sckCandle, sckBar, sckHlcBar, sckHeikinAshi, sckLine, sckArea, sckRenko, sckLineBreak, sckEnvelope,
    sckEquiVolume, sckCandleVolume, sckFlow, sckScatter, sckMesh, sckSwing, sckZigZag, sckKagi, sckPointFigure);

  /// <summary>봉에 붙이는 표시의 종류: 산 자리, 판 자리, 그 밖의 메모.</summary>
  TStockMarkKind = (smkBuy, smkSell, smkNote);

  /// <summary>봉에 붙이는 표시 — 매매한 자리나 공시 같은 일.</summary>
  TStockMark = record
    /// <summary>표시가 붙는 봉의 시각(yyyymmddhhnnss). 더 긴 기간으로 묶어 보면 그 시각이 든 봉에 붙는다.</summary>
    Time: Int64;
    Kind: TStockMarkKind;
    /// <summary>표시 옆에 적는 글. 비우면 표시만.</summary>
    Text: string;
    /// <summary>표시가 가리키는 값(매매가). NaN 이면 산 자리는 봉의 저가, 나머지는 고가.</summary>
    Price: Double;
  end;

  /// <summary>값 하나를 가로지르는 선 — 매입가, 목표가, 손절가 따위.</summary>
  TStockPriceLine = record
    Price: Double;
    /// <summary>선의 왼쪽 끝에 적는 이름.</summary>
    Text: string;
    /// <summary>clNone 이면 글자 색.</summary>
    Color: TColor;
  end;

  /// <summary>미니맵의 어디인지: 밖, 보이는 범위의 왼쪽 끝과 오른쪽 끝, 그 안, 그 밖의 자리.</summary>
  TStockMinimapPart = (smpNone, smpLeft, smpRight, smpInside, smpElsewhere);

  /// <summary>오늘 하루를 봉 하나로 본 것 — 마지막 봉과 같은 날의 봉들을 합친다.</summary>
  TStockTodayBar = record
    Open, High, Low, Close, Volume: Double;
    /// <summary>Volume 가운데 산 쪽으로 어림한 것: 종가가 시가 이상인 봉의 거래량. 체결마다의 방향이 아니다.</summary>
    BuyVolume: Double;
    /// <summary>고가와 저가가 처음 나온 봉의 시각(yyyymmddhhnnss).</summary>
    HighTime, LowTime: Int64;
    /// <summary>마지막 봉 바로 앞 봉의 종가. 앞에 봉이 없으면 NaN.</summary>
    PreviousClose: Double;
    /// <summary>그날의 첫 봉과 마지막 봉(그리는 봉의 번호).</summary>
    FirstIndex, LastIndex: Integer;
  end;

  /// <summary>봉을 눈에 띄게 하는 방법: 테두리, 채움, 봉 위의 동그란 표, 봉을 두른 고리.</summary>
  TStockHighlightEffect = (sheOutline, sheFill, sheMarker, sheRing);

  /// <summary>봉을 눈에 띄게 한 까닭: 저절로, 매매, 사용자, 검색, 신호, AI, 알림. 뒤의 것일수록 위에 그린다.</summary>
  TStockHighlightSource = (shsAuto, shsTrade, shsUser, shsSearch, shsSignal, shsAI, shsAlert);

  /// <summary>눈에 띄게 한 봉 하나 — 알림이나 신호가 난 봉 따위.</summary>
  TStockHighlight = record
    /// <summary>봉의 시각(yyyymmddhhnnss). 더 긴 기간으로 묶어 보면 그 시각이 든 봉이다.</summary>
    Time: Int64;
    Effect: TStockHighlightEffect;
    /// <summary>깜박이는지(1초에 한 번). 아니면 그대로 있다.</summary>
    Blinks: Boolean;
    Color: TColor;
    /// <summary>더한 때(ms, 부르는 쪽의 시계).</summary>
    StartAt: Int64;
    /// <summary>이만큼(ms) 지나면 5초에 걸쳐 흐려지다 없어진다. 0 이면 지울 때까지 있다.</summary>
    DurationMs: Integer;
    /// <summary>동그란 표 안의 글자. 비우면 ★.</summary>
    Glyph: string;
    Source: TStockHighlightSource;
  end;

  /// <summary>호가 한 단계: 값과 그 값에 걸린 잔량.</summary>
  TStockBookLevel = record
    Price, Volume: Double;
    class function Make(APrice, AVolume: Double): TStockBookLevel; static;
  end;

  TStockBookLevels = TArray<TStockBookLevel>;

  /// <summary>호가 잔량 막대 하나가 놓인 자리.</summary>
  TStockBookBar = record
    IsAsk: Boolean;
    Rect: TRectF;
    Level: TStockBookLevel;
  end;

  /// <summary>방금 들어온 체결 하나 — 수량이 마지막 봉 옆에서 떠오르며 사라진다.</summary>
  TStockTickEffect = record
    /// <summary>들어온 때(ms, 부르는 쪽의 시계).</summary>
    At: Int64;
    Volume: Double;
    /// <summary>앞 체결보다 값이 올랐는지(사는 쪽). 같으면 앞 체결의 쪽.</summary>
    IsUp: Boolean;
  end;

  /// <summary>체결 효과 하나가 지금 놓일 자리.</summary>
  TStockTickEffectPlace = record
    Text: string;
    /// <summary>글의 가로 가운데와 세로 가운데.</summary>
    X, Y: Single;
    /// <summary>봉에서 떨어진 거리(px).</summary>
    Rise: Single;
    /// <summary>0(사라짐) ~ 1.</summary>
    Alpha: Single;
    IsUp: Boolean;
  end;

  /// <summary>견주는 종목 하나 — 가격 위에 선으로 겹쳐 그린다.</summary>
  TStockCompare = record
    Name: string;
    /// <summary>그 종목의 봉. 시각의 순서대로이고, 기간은 보이는 기간(Frame)보다 짧거나 같다.</summary>
    Bars: TStockBarArray;
    /// <summary>clNone 이면 차례대로 고른다.</summary>
    Color: TColor;
    /// <summary>그리는 봉(Shown)마다 그 봉이 끝날 때까지의 마지막 종가. 아직 없으면 NaN. 장면이 채운다.</summary>
    Closes: TArray<Double>;
  end;

  /// <summary>위아래로 나눈 영역 하나.</summary>
  TStockPane = record
    /// <summary>0 가격, 1 거래량, 2 부터 지표.</summary>
    Id: Integer;
    Map: TStockMap;
  end;

  /// <summary>십자선이 있는 자리.</summary>
  TStockCross = record
    IsOn: Boolean;
    X, Y: Single;
  end;

  /// <summary>주식 차트의 그림과 그 상태(보이는 범위, 영역의 높이, 지표, 그린 것).</summary>
  /// <remarks>자리는 모두 96DPI 의 px 다.</remarks>
  TStockScene = class
  private
    FBars: TStockBars;
    FShown: TStockBars;
    FDrawings: TStockDrawings;
    FIndicators: TStockIndicatorManager;
    FKind: TStockChartKind;
    FFrame: TStockTimeFrame;
    FFrameCount: Integer;
    FIsLog: Boolean;
    FIsClear: Boolean;
    FShowVolume: Boolean;
    FBoxSize: Double;
    FReversalBoxes: Integer;
    FSwingPercent: Double;
    { 점수도의 칸, 스윙과 지그재그의 꺾인 자리: Refresh 가 센다 }
    FColumnBox: Double;
    FSwings: TArray<TStockPivot>;
    FColors: TStockColors;
    FBarStyle: TStockBarStyle;
    FPriceFormat: string;
    FFontSize: Single;
    FFirst, FVisible: Double;
    FIsPlaced: Boolean;
    FIsStale: Boolean;
    FSeenRevision: Int64;
    FHeights: TDictionary<Integer, Single>;
    FPanes: TArray<TStockPane>;
    FShapes: TDictionary<TStockDrawing, TStockShape>;
    FSelected: TStockDrawing;
    FCross: TStockCross;
    FHeikin: TStockBarArray;
    FShowExtremes: Boolean;
    FShowProfile: Boolean;
    FProfileRows: Integer;
    FMarks: TArray<TStockMark>;
    FPriceLines: TArray<TStockPriceLine>;
    FTickEffects: TArray<TStockTickEffect>;
    FShowTodayBar: Boolean;
    FShowTodayVolume: Boolean;
    { 오늘의 봉의 몸통 너비: 그릴 때 정해지고, 자리가 없으면 0 }
    FTodayBody: Integer;
    FUpperLimit, FLowerLimit: Double;
    FShowLimitGauge: Boolean;
    FAsks, FBids: TStockBookLevels;
    FHighlights: TArray<TStockHighlight>;
    FShowLastChange: Boolean;
    { 다시 보기: 보일 봉의 수(0 이면 끔), 되찾을 폭, 마지막으로 맞춘 폭 }
    FReplayCount: Integer;
    FReplaySpan, FReplaySet: Double;
    FShowMinimap: Boolean;
    { 미니맵의 자리. 그리지 않았으면 비어 있다 }
    FMinimap: TRectF;
    FLongerBars: string;
    FLongerPeriods: TArray<TStockPeriod>;
    FAlerts: TStockAlerts;
    { 지표 알림의 기준을 잡은 봉의 모양과 기간. 달라지면 다시 잡는다 }
    FAlertBasis: string;
    FShowAutoLevels: Boolean;
    FLevelParams: TStockLevelParams;
    FShowAutoTrends: Boolean;
    FSession: TStockSession;
    { 그리는 봉들에 시각이 있는지 }
    FIsIntraday: Boolean;
    FShowSessionShade: Boolean;
    FShowSessionPrices: Boolean;
    FTrendParams: TStockLevelParams;
    FShowBarTip: Boolean;
    FAskChange, FBidChange: Double;
    FTickEffectMs: Integer;
    FLastTickPrice: Double;
    FLastTickUp: Boolean;
    FOverAt: Int64;
    FCompares: TArray<TStockCompare>;
    function IsLater(ATime: Int64): Boolean;
    procedure PaintReplay(const ACanvas: TCanvasBase);
    function MinimapX(ABar: Double): Single;
    procedure PaintMinimap(const ACanvas: TCanvasBase; ATop: Single);
    procedure SetLongerBars(const AValue: string);
    procedure PaintLongerBars(const ACanvas: TCanvasBase);
    procedure BaseAlerts;
    function SeriesOf(const AIndicator, AOutput: string; out AValues: TArray<Double>): Boolean;
    function AlertMeets(AAlert: TStockAlert; out AIsKnown: Boolean): Boolean;
    procedure PaintAlerts(const ACanvas: TCanvasBase; const AArea: TRectF);
    procedure AlignCompares;
    function CompareBase(const ACompare: TStockCompare): Integer;
    function CompareColor(AIndex: Integer): TColor;
    procedure PaintCompares(const ACanvas: TCanvasBase; const AMap: TStockMap);
    procedure SetKind(AValue: TStockChartKind);
    procedure SetFrame(AValue: TStockTimeFrame);
    procedure SetFrameCount(AValue: Integer);
    procedure SetBoxSize(AValue: Double);
    procedure SetReversalBoxes(AValue: Integer);
    procedure SetSwingPercent(AValue: Double);
    procedure PaintLinesOf(const ACanvas: TCanvasBase; const AMap: TStockMap; AFrom, ATo: Integer);
    procedure PaintVolumeBars(const ACanvas: TCanvasBase; const AMap: TStockMap; AFrom, ATo: Integer);
    procedure PaintFlow(const ACanvas: TCanvasBase; const AMap: TStockMap; AFrom, ATo: Integer);
    procedure PaintSwings(const ACanvas: TCanvasBase; const AMap: TStockMap; AFrom, ATo: Integer);
    procedure PaintKagi(const ACanvas: TCanvasBase; const AMap: TStockMap; AFrom, ATo: Integer);
    procedure PaintPointFigure(const ACanvas: TCanvasBase; const AMap: TStockMap; AFrom, ATo: Integer);
    procedure SetFirst(AValue: Double);
    procedure SetVisible(AValue: Double);
    procedure Refresh;
    procedure KeepInside;
    function PaneIds: TArray<Integer>;
    function IndicatorsOf(APane: Integer): TArray<TStockIndicatorInstance>;
    function MaskOf: string;
    function MaskAt(APane: Integer): string;
    function BarAt(AIndex: Integer): TStockBar;
    procedure PaintTodayBar(const ACanvas: TCanvasBase; const AMap: TStockMap);
    procedure PaintTodaySides(const ACanvas: TCanvasBase);
    function BarsPlot(const APlot: TRectF): TRectF;
    function TodayWidth(ABody: Integer): Single;
    function SpanFor(AWidth: Single): Double;
    procedure PaintOrderBook(const ACanvas: TCanvasBase; const AMap: TStockMap);
    procedure PaintBarTip(const ACanvas: TCanvasBase);
    procedure PaintHighlights(const ACanvas: TCanvasBase; const AMap: TStockMap; ANow: Int64);
    function HasOrderBook: Boolean;
    /// 합계 글자 묶음의 첫 줄 가운데와 줄 수. 그쪽 막대가 없으면 줄 수가 -1, 글자가 없으면 0.
    procedure BookLabelPlaces(const ABars: TArray<TStockBookBar>; out AAskAt: Single; out AAskLines: Integer;
      out ABidAt: Single; out ABidLines: Integer);
    procedure FindRange(APane: Integer; out ALow, AHigh: Double);
    function TimeTicks(AWidth: Single): TArray<TChartTick>;
    function MakeFigure(APane: Integer; const ATimes: TArray<TChartTick>; AHeight: Single): TChartFigure;
    procedure PaintBars(const ACanvas: TCanvasBase; const AMap: TStockMap);
    procedure PaintVolume(const ACanvas: TCanvasBase; const AMap: TStockMap);
    procedure PaintSeries(const ACanvas: TCanvasBase; const AMap: TStockMap; const ASeries: TStockIndicatorSeries);
    procedure PaintLevels(const ACanvas: TCanvasBase; const AMap: TStockMap; APane: Integer);
    procedure PaintDrawings(const ACanvas: TCanvasBase);
    procedure PaintLegend(const ACanvas: TCanvasBase; const APane: TStockPane);
    procedure PaintLastPrice(const ACanvas: TCanvasBase; const AArea: TRectF);
    procedure PaintProfile(const ACanvas: TCanvasBase; const AMap: TStockMap);
    procedure PaintExtremes(const ACanvas: TCanvasBase; const AMap: TStockMap);
    procedure PaintMarks(const ACanvas: TCanvasBase; const AMap: TStockMap);
    procedure PaintPriceLine(const ACanvas: TCanvasBase; const AArea: TRectF; APrice: Double; const AText: string; const AInk: TColorArgb);
    procedure PaintPriceLines(const ACanvas: TCanvasBase; const AArea: TRectF);
    procedure PaintLimitGauge(const ACanvas: TCanvasBase);
    procedure PaintAutoLevels(const ACanvas: TCanvasBase);
    procedure PaintAutoTrends(const ACanvas: TCanvasBase);
    procedure PaintSession(const ACanvas: TCanvasBase);
    procedure SetSession(const AValue: TStockSession);
    function DayOf(AIndex: Integer): Integer;
    procedure PaintCross(const ACanvas: TCanvasBase; const AArea: TRectF);
    procedure PaintTag(const ACanvas: TCanvasBase; const AText: string; AX, AY: Single; AIsBelow: Boolean;
      const AArea: TRectF; const AColor: TColorArgb);
    function Ink(AColor: TColor; AOpacity: Single = 1): TColorArgb;
    function LineInk(AColor: TColor): TColorArgb;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>그림을 그린다. 배경도 칠한다. RenderGround 와 RenderOver 를 잇달아 부른 것과 같다.</summary>
    procedure Render(const ACanvas: TCanvasBase; const AArea: TRectF);
    /// <summary>십자선을 따라다니지 않는 것: 봉, 지표, 축, 그린 것. 십자선이 꺼져 있으면 영역의 이름과 값도 그린다.</summary>
    procedure RenderGround(const ACanvas: TCanvasBase; const AArea: TRectF);
    /// <summary>십자선과, 십자선이 가리키는 봉의 값. 바탕을 칠하지 않으므로 RenderGround 의 그림 위에 겹친다.</summary>
    /// <remarks>마지막 RenderGround 의 자리를 쓴다. 그 뒤에 자료가 바뀌었으면(NeedsGround) 아무것도 그리지 않는다.</remarks>
    procedure RenderOver(const ACanvas: TCanvasBase; const AArea: TRectF);
    /// <summary>자료나 지표가 바뀌어 RenderGround 를 다시 해야 하는지.</summary>
    function NeedsGround: Boolean;

    /// <summary>오늘 하루의 봉. 하루 안의 봉(분봉 따위)을 보고 있을 때만 있다 — 일봉 이상이거나 렌코·삼선전환이면 False.</summary>
    function TodayBar(out AToday: TStockTodayBar): Boolean;
    /// <summary>오늘의 봉이 그려지는 자리: 가격 영역의 오른쪽 끝. 그리지 않으면 False.</summary>
    /// <param name="ASlot">봉이 차지하는 띠 — 기간의 봉들은 이 왼쪽까지만 그린다.</param>
    /// <param name="ACenter">몸통의 가로 가운데.</param>
    /// <param name="ABodyWidth">몸통의 너비(9~21px, 홀수).</param>
    function TodayBarPlace(out ASlot: TRectF; out ACenter, ABodyWidth: Single): Boolean;
    /// <summary>하루 안의 봉을 볼 때 가격 영역의 오른쪽 끝에 오늘 하루를 큰 봉 하나로 그릴지(기본 끔). 고가와 저가에는
    ///   값과 그 값이 처음 나온 시각을 적고, 앞 봉의 종가에서 지금 값까지는 진한 색으로 덧칠한다.</summary>
    /// <remarks>주의: 값축의 범위가 오늘의 고가와 저가를 담도록 넓어진다.</remarks>
    property ShowTodayBar: Boolean read FShowTodayBar write FShowTodayBar;
    /// <summary>봉들이 그려지는 자리의 오른쪽 끝: 오늘의 봉이 있으면 그 띠의 왼쪽, 아니면 영역의 오른쪽 끝.</summary>
    function BarsRight: Single;
    /// <summary>오늘의 봉 왼쪽에 놓이는 봉마다의 거래량. 아래가 그날의 첫 봉, 위가 마지막 봉이고, 가장 많은 봉이 띠의 왼쪽 끝까지
    ///   닿는다. 한 줄(1px)에 여러 봉이 겹치면 가장 많은 것을 쓴다. 그리지 않으면 nil.</summary>
    function TodayVolumeRows: TArray<TRectF>;
    /// <summary>거래량 영역에서 오늘의 파는 쪽(위)과 사는 쪽(아래)의 막대. 그리지 않으면 False.</summary>
    /// <remarks>두 쪽은 봉의 방향으로 어림한 것이다(TStockTodayBar.BuyVolume).</remarks>
    function TodaySidePlaces(out ASell, ABuy: TRectF): Boolean;
    /// <summary>오늘의 봉에 거래량을 곁들일지(기본 켬): 봉 왼쪽에는 봉마다의 거래량, 거래량 영역에는 매도와 매수의 비율.</summary>
    /// <remarks>주의: ShowTodayBar 가 켜져 있을 때만 보인다.</remarks>
    property ShowTodayVolume: Boolean read FShowTodayVolume write FShowTodayVolume;
    /// <summary>마지막 값이 견주는 값: 하루 안의 봉이면 앞 날의 마지막 종가, 아니면 앞 봉의 종가. 앞에 봉이 없으면 NaN.</summary>
    function LastBase: Double;
    /// <summary>십자선이 봉 위에 있을 때의 그 봉의 번호(그리는 봉). 봉의 고가와 저가 사이(위아래 4px 더)가 아니면 -1.</summary>
    function BarUnderCross: Integer;
    /// <summary>현재가 꼬리표 옆에 등락률을 적을지(기본 끔). 오른 날은 꼬리표 아래, 내린 날은 위에 놓고, 자리가 없으면 반대쪽.
    ///   0.00% 는 적지 않는다.</summary>
    property ShowLastChange: Boolean read FShowLastChange write FShowLastChange;
    /// <summary>지금 그리는 봉에서 찾은 지지·저항선(값이 낮은 것부터). 켜져 있지 않아도 찾는다.</summary>
    function AutoLevels: TArray<TStockLevel>;
    /// <summary>지지·저항선을 스스로 찾아 그릴지(기본 끔): 여러 번 닿은 가격대에 점선을 긋고 '저항 값 ×횟수'처럼 적는다.
    ///   마지막 종가보다 위면 저항(오름 색), 아니면 지지(내림 색).</summary>
    property ShowAutoLevels: Boolean read FShowAutoLevels write FShowAutoLevels;
    /// <summary>지지·저항을 찾는 조건. 기본값은 일봉에 맞춘 것이다.</summary>
    property LevelParams: TStockLevelParams read FLevelParams write FLevelParams;
    /// <summary>정규장의 시간. 자정을 넘는 장이면 거래일도 장이 시작한 날로 센다. 정해 두면 등락률이 앞 날의 장중 마지막 종가에 견주어지고, 아래 두 가지를 그릴 수 있다.</summary>
    property Session: TStockSession read FSession write SetSession;
    /// <summary>장 밖의 봉 뒤를 옅게 칠할지(기본 끔). Session 이 정해져 있고 하루 안의 봉일 때만.</summary>
    property ShowSessionShade: Boolean read FShowSessionShade write FShowSessionShade;
    /// <summary>날마다 정규장의 시가와 종가에 가로선을 그을지(기본 끔): 시가는 긴 점선, 종가는 촘촘한 점선으로 장의 첫 봉에서
    ///   그날의 마지막 봉까지. 이름은 보이는 마지막 날에만 적는다. 종가는 장이 끝난 날에만 있다.</summary>
    property ShowSessionPrices: Boolean read FShowSessionPrices write FShowSessionPrices;
    /// <summary>지금 그리는 봉에서 찾은, 아직 뚫리지 않은 추세선(지지 하나, 저항 하나까지). 켜져 있지 않아도 찾는다.</summary>
    function AutoTrends: TArray<TStockTrendLine>;
    /// <summary>추세선을 스스로 찾아 그릴지(기본 끔): 저점끼리 이은 지지선(내림 색)과 고점끼리 이은 저항선(오름 색)을 첫 점에서
    ///   오른쪽 끝까지 긋고, 마지막 봉에서의 값과 닿은 횟수를 적는다.</summary>
    property ShowAutoTrends: Boolean read FShowAutoTrends write FShowAutoTrends;
    /// <summary>추세선을 찾는 조건. 기본값은 일봉에 맞춘 것이다.</summary>
    property TrendParams: TStockLevelParams read FTrendParams write FTrendParams;
    /// <summary>십자선이 봉 위에 있을 때 그 봉의 일시·시가·고가·저가·종가·등락·거래량을 상자로 보일지(기본 끔).</summary>
    property ShowBarTip: Boolean read FShowBarTip write FShowBarTip;
    /// <summary>봉 하나를 눈에 띄게 한다. 같은 봉에 같은 까닭과 방법이 이미 있으면 그것을 바꾸고 때도 다시 잡는다.</summary>
    /// <param name="AColor">clDefault 이면 까닭마다 정해진 색(STOCK_HIGHLIGHT_COLORS).</param>
    /// <param name="ADurationMs">이만큼 지나면 5초에 걸쳐 흐려지다 없어진다. 0 이면 지울 때까지.</param>
    /// <param name="ANow">지금(ms). RenderOver 에 주는 OverAt 과 같은 시계여야 한다.</param>
    /// <remarks>십자선과 같은 층(RenderOver)에 그린다. 한꺼번에 500개까지.</remarks>
    procedure AddHighlight(ATime: Int64; AEffect: TStockHighlightEffect; AColor: TColor; ANow: Int64;
      ABlinks: Boolean = False; ADurationMs: Integer = 0; const AGlyph: string = '';
      ASource: TStockHighlightSource = shsUser);
    /// <summary>그 봉의 것을 모두 지운다.</summary>
    procedure RemoveHighlights(ATime: Int64);
    procedure ClearHighlights; overload;
    /// <summary>그 까닭의 것만 모두 지운다.</summary>
    procedure ClearHighlights(ASource: TStockHighlightSource); overload;
    /// <summary>눈에 띄게 한 봉이 남아 있는지. 다 흐려진 것은 치운다.</summary>
    function HasHighlights(ANow: Int64): Boolean;
    /// <summary>깜박이거나 흐려질 것이 있어 계속 다시 그려야 하는지.</summary>
    function HighlightsMove: Boolean;
    /// <summary>지금의 또렷함(0~1): 흐려지는 정도에 깜박임을 곱한 것. 번호가 없으면 0.</summary>
    function HighlightAlpha(AIndex: Integer; ANow: Int64): Single;
    /// <summary>그리는 차례(까닭의 차례, 같으면 더한 차례)로.</summary>
    property Highlights: TArray<TStockHighlight> read FHighlights;
    /// <summary>
    ///   호가 잔량을 넘긴다. 오늘의 봉(ShowTodayBar) 오른쪽에 단계마다 가로 막대로 그린다 — 파는 쪽은 내림 색, 사는 쪽은
    ///   오름 색. 막대의 위아래에는 쪽마다의 합계와 앞서 넘긴 것에서 달라진 양을, 왼쪽에는 두 합계의 비율을 그린다.
    /// </summary>
    /// <param name="AAsks">파는 쪽. 낮은 값부터.</param>
    /// <param name="ABids">사는 쪽. 높은 값부터.</param>
    /// <remarks>주의: 오늘의 봉이 그려질 때만 보인다. 값축의 범위가 호가의 값을 담도록 넓어진다. 잔량이 0 이하이거나 수가
    ///   아닌 단계는 건너뛴다. 받아 오는 일은 부르는 쪽의 몫이다 — 새로 받을 때마다 다시 넘긴다.</remarks>
    procedure SetOrderBook(const AAsks, ABids: TStockBookLevels);
    procedure ClearOrderBook;
    /// <summary>오늘의 상한가와 하한가를 넘긴다. 0 이하이거나 NaN 이면 그쪽은 없는 것이다. 선은 그 값이 보일 때만 그려진다.</summary>
    procedure SetPriceLimits(AUpper, ALower: Double);
    procedure ClearPriceLimits;
    /// <summary>넘겨받은 상한가와 하한가. 없으면 0.</summary>
    property UpperLimit: Double read FUpperLimit;
    property LowerLimit: Double read FLowerLimit;
    /// <summary>상한가와 하한가 사이의 어디에 있는지를 가격 영역의 오른쪽 위에 작은 막대로 보일지. 두 값이 다 있어야 한다.</summary>
    property ShowLimitGauge: Boolean read FShowLimitGauge write FShowLimitGauge;
    /// <summary>호가 잔량 막대들이 놓인 자리. 그리지 않으면 비어 있다.</summary>
    function OrderBookBars: TArray<TStockBookBar>;
    /// <summary>앞서 넘긴 호가에서 달라진 합계 잔량. 달라지지 않았으면 마지막으로 달라진 값이 남는다.</summary>
    property AskChange: Double read FAskChange;
    property BidChange: Double read FBidChange;
    /// <summary>체결 하나를 효과로 적어 둔다. 수량이 0 이하이면 적지 않는다. 한꺼번에 12개까지이고 넘으면 오래된 것부터 버린다.</summary>
    /// <param name="ANow">지금(ms). RenderOver 에 주는 OverAt 과 같은 시계여야 한다.</param>
    procedure NoteTick(APrice, AVolume: Double; ANow: Int64);
    /// <summary>아직 사라지지 않은 체결 효과가 있는지. 다 사라진 것은 치운다.</summary>
    function HasTickEffects(ANow: Int64): Boolean;
    /// <summary>체결 효과들이 지금 놓일 자리. 마지막 봉이 보이지 않거나 렌코·삼선전환이면 없다.</summary>
    /// <remarks>오른 체결은 봉의 고가 위로, 내린 체결은 저가 아래로 22px 을 느려지며 가고(ease-out), 그동안 고르게 흐려진다.
    ///   같은 쪽의 것끼리는 12px 씩 떨어진다.</remarks>
    function TickEffectPlaces(ANow: Int64): TArray<TStockTickEffectPlace>;
    procedure ClearTickEffects;
    /// <summary>체결 효과 하나가 보이는 시간(ms). 기본 1200, 300~5000.</summary>
    property TickEffectMs: Integer read FTickEffectMs write FTickEffectMs;
    /// <summary>RenderOver 가 체결 효과를 그릴 때의 지금(ms).</summary>
    property OverAt: Int64 read FOverAt write FOverAt;

    /// <summary>마지막 봉 ACount 개를 보인다. 0 이면 모두.</summary>
    procedure ShowLast(ACount: Integer);
    /// <summary>자리 AX 의 봉을 붙잡고 넓히거나(AFactor 가 1 보다 작으면) 좁힌다.</summary>
    procedure Zoom(AX: Single; AFactor: Double);
    /// <summary>보이는 범위를 봉 ABars 개만큼 뒤로(음수면 앞으로).</summary>
    procedure Pan(ABars: Double);

    /// <summary>값을 축과 꼬리표에 적는 모양으로.</summary>
    function PriceText(APrice: Double): string;
    /// <summary>값을 적히는 자릿수로 맞춘 것.</summary>
    function RoundPrice(APrice: Double): Double;
    /// <summary>자리가 든 영역의 순서. 없으면 -1.</summary>
    function PaneAt(AX, AY: Single): Integer;
    /// <summary>자리에 있는 그린 것. 위의 것이 먼저다.</summary>
    /// <param name="APoint">집은 점의 번호. 점이 아니면 -1.</param>
    function DrawingAt(AX, AY: Single; out APoint: Integer): TStockDrawing;
    /// <summary>영역 경계의 번호(위쪽 영역). 없으면 -1.</summary>
    function SplitterAt(AX, AY: Single): Integer;
    /// <summary>경계를 AY 로 옮긴다.</summary>
    procedure DragSplitter(AUpper: Integer; AY: Single);

    /// <summary>봉에 표시를 붙인다. 값을 주지 않으면 봉의 저가(산 자리)나 고가에 붙는다.</summary>
    procedure AddMark(ATime: Int64; AKind: TStockMarkKind; const AText: string = ''; APrice: Double = NaN);
    procedure ClearMarks;
    /// <summary>값 하나를 가로지르는 선을 더한다. 값축의 범위는 선을 따라가지 않는다 — 보이는 봉 밖의 선은 안 보인다.</summary>
    procedure AddPriceLine(APrice: Double; const AText: string = ''; AColor: TColor = clNone);
    procedure ClearPriceLines;
    /// <summary>자리에 있는 가격선의 번호(PriceLines 의 순서). 나중에 더한 것이 먼저다. 없으면 -1.</summary>
    function PriceLineAt(AX, AY: Single): Integer;
    /// <summary>가격선을 다른 값으로 옮긴다. 번호가 없으면 아무 일도 없다.</summary>
    procedure MovePriceLine(AIndex: Integer; APrice: Double);
    procedure RemovePriceLine(AIndex: Integer);

    /// <summary>가격 알림을 건다. 체결가(마지막 봉의 종가)가 닿으면 한 번 울리고, RearmAlert 할 때까지 쉰다.</summary>
    /// <param name="AOp">saoAbove(이상)나 saoBelow(이하). 다른 것이면 EArgumentException.</param>
    function AddAlert(APrice: Double; AOp: TStockAlertOp; const AText: string = ''): TStockAlert;
    /// <summary>지표 알림을 건다. 조건에 맞는 봉마다 한 번 울린다. 걸 때 이미 맞아 있던 봉에서는 울리지 않는다.</summary>
    /// <param name="AIndicator">지표의 이름. 없는 이름이면 EArgumentException.</param>
    /// <param name="AOutput">지표의 어느 값인지. 비면 첫째 것. 차트에 그 지표가 있는데 이 값이 없으면 EArgumentException.</param>
    /// <param name="AOther">교차에서 AValue 대신 견줄 같은 지표의 다른 값.</param>
    /// <remarks>주의: 그 지표가 차트에 있어야 판정한다. 같은 지표가 여럿이면 첫째 것을 본다.</remarks>
    function AddIndicatorAlert(const AIndicator, AOutput: string; AOp: TStockAlertOp; AValue: Double; const AOther: string = '';
      const AText: string = ''): TStockAlert;
    /// <summary>울린 가격 알림을 다시 건다.</summary>
    procedure RearmAlert(AAlert: TStockAlert);
    /// <summary>자리에 있는 가격 알림. 없으면 nil.</summary>
    function AlertAt(AX, AY: Single): TStockAlert;
    /// <summary>알림의 조건을 사람이 읽는 글로.</summary>
    function AlertText(AAlert: TStockAlert): string;
    /// <summary>마지막 봉으로 판정해 이번에 울린 것을 돌려준다. 마지막 봉이 바뀔 때마다 부른다 — TStockChart 는 스스로 부른다.</summary>
    function CheckAlerts: TArray<TStockAlertHit>;
    /// <summary>봉을 통째로 바꾼 뒤에 부른다: 지금의 봉에서 이미 맞아 있는 것은 울리지 않게 기준을 다시 잡는다.</summary>
    procedure ResetAlerts;
    /// <summary>걸어 둔 알림. 지우려면 Remove 나 Clear.</summary>
    property Alerts: TStockAlerts read FAlerts;
    /// <summary>
    ///   견줄 종목을 더한다. 그 종가를 선으로 가격 위에 겹치는데, 보이는 첫 봉에서 두 종목의 값이 같도록 맞춘다 —
    ///   그래서 선이 봉보다 위에 있으면 그동안 더 올랐다는 뜻이다. 영역의 이름 줄에는 그 첫 봉부터의 등락률을 적는다.
    /// </summary>
    /// <remarks>주의: 맞추는 자리가 보이는 첫 봉이라, 옮기거나 넓히면 선의 높이가 달라진다. 봉은 ToJson 에 들지 않는다.</remarks>
    procedure AddCompare(const AName: string; const ABars: TStockBarArray; AColor: TColor = clNone);
    procedure ClearCompares;
    /// <summary>견주는 종목의 값을 가격축에 맞춘 것: 그리는 봉 AIndex 에서의 높이. 없으면 NaN.</summary>
    function CompareValue(ACompare, AIndex: Integer): Double;
    /// <summary>보이는 첫 봉부터 그리는 봉 AIndex 까지의 등락률(%). 없으면 NaN.</summary>
    function CompareChange(ACompare, AIndex: Integer): Double;

    /// <summary>그린 도구를 모두 지운다. 고른 것도 풀린다.</summary>
    procedure ClearDrawings;

    /// <summary>설정, 지표, 그린 것을 적는다. 봉은 적지 않는다.</summary>
    /// <remarks>화면 없이 그릴 때의 것이다. TStockChart 의 설정은 그쪽의 SettingsToJson 이 적고, 여기서 적은 것도 읽는다.</remarks>
    function ToJson: string;
    /// <summary>적은 것을 읽는다. JSON 이 아니면 EArgumentException.</summary>
    procedure LoadJson(const AText: string);
    /// <summary>지표를 더하거나 고친 뒤에 부른다 — 다음에 그릴 때 다시 센다.</summary>
    procedure Changed;

    /// <summary>받은 봉. 보이는 기간(Frame)보다 짧거나 같은 기간이다.</summary>
    property Bars: TStockBars read FBars;
    /// <summary>그리는 봉 — Frame 으로 묶고, 렌코와 삼선전환이면 그 봉으로 바꾼 것.</summary>
    property Shown: TStockBars read FShown;
    property Drawings: TStockDrawings read FDrawings;
    property Indicators: TStockIndicatorManager read FIndicators;
    /// <summary>마지막에 그린 영역들.</summary>
    property Panes: TArray<TStockPane> read FPanes;

    property Kind: TStockChartKind read FKind write SetKind;
    /// <summary>봉을 묶을 기간. stfTick(기본)이면 받은 봉 그대로.</summary>
    property Frame: TStockTimeFrame read FFrame write SetFrame;
    property FrameCount: Integer read FFrameCount write SetFrameCount;
    property IsLog: Boolean read FIsLog write FIsLog;
    /// <summary>배경을 칠하지 않는다 — 투명한 그림. Colors.Background 는 선과 글의 색을 고르는 데에 그대로 쓴다.</summary>
    property IsClear: Boolean read FIsClear write FIsClear;
    property ShowVolume: Boolean read FShowVolume write FShowVolume;
    /// <summary>렌코 벽돌과 점수도 칸의 크기, 카기가 꺾이는 되돌림. 0(기본)이면 렌코와 점수도는 봉의 평균 폭에서, 카기는 마지막
    ///   종가의 2%로 정한다.</summary>
    property BoxSize: Double read FBoxSize write SetBoxSize;
    /// <summary>점수도에서 다음 열로 가는 데 되돌아야 하는 칸의 수(1~20). 기본 3.</summary>
    property ReversalBoxes: Integer read FReversalBoxes write SetReversalBoxes;
    /// <summary>스윙과 지그재그가 꺾이는 되돌림(%, 0.1~50). 기본 5.</summary>
    property SwingPercent: Double read FSwingPercent write SetSwingPercent;
    property Colors: TStockColors read FColors write FColors;
    property BarStyle: TStockBarStyle read FBarStyle write FBarStyle;
    /// <summary>봉 뒤에 겹쳐 그릴 더 긴 기간의 봉. 쉼표로 나눈다(<c>5m, 1h</c>). 비면 없다.</summary>
    /// <remarks>읽지 못하면 EArgumentException. 지금 보는 봉보다 길지 않은 기간과 시간을 버린 봉에서는 그려지지 않는다.</remarks>
    property LongerBars: string read FLongerBars write SetLongerBars;
    /// <summary>값의 형식(<c>#,##0.00</c>). 비면(기본) 봉의 값에서 정한다.</summary>
    property PriceFormat: string read FPriceFormat write FPriceFormat;
    property FontSize: Single read FFontSize write FFontSize;
    /// <summary>왼쪽 끝의 봉 번호와 보이는 봉의 수.</summary>
    property First: Double read FFirst write SetFirst;
    property VisibleCount: Double read FVisible write SetVisible;
    property Selected: TStockDrawing read FSelected write FSelected;
    property Cross: TStockCross read FCross write FCross;
    /// <summary>보이는 봉 가운데 가장 높은 값과 가장 낮은 값에 이름표를 단다. 괄호 안은 그 값에서 마지막 종가까지의 등락.</summary>
    /// <summary>처음 ACount 개의 봉만 있는 것처럼 그린다(다시 보기). 0 이면 끝낸다. 흐르는 것은 TStockReplay 가 맡는다.</summary>
    /// <param name="AJumps">보던 자리와 상관없이 마지막 봉으로 간다. False 이면 마지막 봉을 보던 때에만 따라간다.</param>
    procedure SetReplay(ACount: Integer; AJumps: Boolean);
    /// <summary>다시 보기에서 보이는 봉의 수. 0 이면 다시 보는 중이 아니다.</summary>
    property ReplayCount: Integer read FReplayCount;
    /// <summary>맨 아래에 전체 기간을 작게 보이고, 그 가운데 보이는 범위를 표시할지(기본 끔). 높이가 240 보다 낮으면 그리지 않는다.</summary>
    property ShowMinimap: Boolean read FShowMinimap write FShowMinimap;
    /// <summary>자리가 미니맵의 어디인지. 미니맵이 없으면 smpNone.</summary>
    function MinimapAt(AX, AY: Single): TStockMinimapPart;
    /// <summary>미니맵의 가로 자리에 있는 봉 번호(소수).</summary>
    function MinimapBar(AX: Single): Double;
    /// <summary>보이는 범위를 한 번에 정한다. 봉 다섯보다 좁아지지 않는다.</summary>
    procedure SetView(AFirst, ACount: Double);
    property ShowExtremes: Boolean read FShowExtremes write FShowExtremes;
    /// <summary>매물대 — 보이는 봉의 거래량을 값의 구간별로 모아 가격 영역 왼쪽에 가로 막대로 그린다.</summary>
    property ShowProfile: Boolean read FShowProfile write FShowProfile;
    /// <summary>매물대의 구간 수(2~200, 기본 24).</summary>
    property ProfileRows: Integer read FProfileRows write FProfileRows;
    property Marks: TArray<TStockMark> read FMarks;
    /// <summary>사용자가 정한 영역의 높이. 키는 영역의 번호이고, 값은 서로의 비중이다.</summary>
    property PaneHeights: TDictionary<Integer, Single> read FHeights;
    property PriceLines: TArray<TStockPriceLine> read FPriceLines;
    property Compares: TArray<TStockCompare> read FCompares;
  end;

/// <summary>
///   봉 AFrom..ATo 의 거래량을 값의 구간 ARows 개에 나눠 담는다 — 매물대.
/// </summary>
/// <remarks>
///   봉 하나의 거래량은 그 봉의 저가~고가가 걸친 구간들에 걸친 길이만큼 나뉜다(고가와 저가가 같으면 한 구간에 다).
///   ALow, AHigh 는 그 봉들의 최저가와 최고가다. 봉이 없거나 값이 하나뿐이면 빈 배열이다.
/// </remarks>
function StockProfile(ABars: TStockBars; AFrom, ATo, ARows: Integer; out ALow, AHigh: Double): TArray<Double>;

const
  STOCK_CHART_KIND_NAMES: array[TStockChartKind] of string = (
    'candle', 'bar', 'hlcBar', 'heikinAshi', 'line', 'area', 'renko', 'lineBreak', 'envelope',
    'equiVolume', 'candleVolume', 'flow', 'scatter', 'mesh', 'swing', 'zigZag', 'kagi', 'pointFigure');
  /// <summary>시간을 버리고 봉을 새로 만드는 모양.</summary>
  { 알림의 색(주황) }
  STOCK_ALERT_COLOR = TColor($001A7FE0);
  { 봉을 눈에 띄게 한 까닭마다의 색 }
  STOCK_HIGHLIGHT_COLORS: array[TStockHighlightSource] of TColor = (TColor($00A0A0A0), TColor($00C0C040), TColor($00F68231),
    TColor($0030A0F0), TColor($0085BD2E), TColor($00F06080), STOCK_ALERT_COLOR);
  STOCK_TIMELESS_KINDS = [sckRenko, sckLineBreak, sckKagi, sckPointFigure];
  STOCK_MARK_KIND_NAMES: array[TStockMarkKind] of string = ('buy', 'sell', 'note');
  STOCK_FRAME_NAMES: array[TStockTimeFrame] of string = ('', 'second', 'minute', 'day', 'week', 'month', 'year');

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.ObjectJson,
  Charting.Panes,
  Charting.Candles,
  Stock.Settings;
{$ENDREGION}

resourcestring
  SStockVolume = '거래량';
  SStockBarFmt = '시 %s  고 %s  저 %s  종 %s';
  SStockHighest = '최고';
  SStockLowest = '최저';
  SStockTipOpen = '시가';
  SStockTipHigh = '고가';
  SStockTipLow = '저가';
  SStockTipClose = '종가';
  SStockTipChange = '등락';
  SStockSupport = '지지';
  SStockResistance = '저항';
  SStockTrend = '추세';
  SStockSessionOpen = '정규장 시가';
  SStockSessionClose = '정규장 종가';
  SStockUpperLimit = '상한가';
  SStockLowerLimit = '하한가';
  SStockReplay = '다시 보기';
  SStockAlert = '알림';
  SStockAlertAboveFmt = '%s 이상';
  SStockAlertBelowFmt = '%s 이하';
  SStockAlertCrossUpFmt = '%s 상향 교차';
  SStockAlertCrossDownFmt = '%s 하향 교차';

var
  SceneResStrings: array[0..21] of TResStringItem;

const
  PRICE_PANE = 0;
  VOLUME_PANE = 1;
  FEWEST_BARS = 5;
  { 마지막 봉과 값축 사이의 빈 봉 }
  ROOM_AFTER = 3;
  { 시간 이름 사이의 최소 거리(px) }
  TIME_GAP = 62;
  { 자료가 없을 때의 봉 수 }
  EMPTY_BARS = 100;
  { 두 값의 차가 값의 이 비율 아래면 같은 값으로 본다 }
  SAME_VALUE = 1e-9;
  { 미니맵의 높이, 시간축과의 사이, 이보다 낮은 차트에는 그리지 않는다 }
  MINIMAP_HEIGHT = 40;
  MINIMAP_GAP = 4;
  MINIMAP_LEAST = 240;
  { 값축에 놓는 눈금의 상한 }
  MOST_TICKS = 200;

{$REGION 'TStockScene'}
constructor TStockScene.Create;
begin
  inherited Create;
  FBars := TStockBars.Create;
  FShown := TStockBars.Create;
  FTickEffectMs := 1200;
  FLevelParams := TStockLevelParams.Default;
  FTrendParams := TStockLevelParams.TrendDefault;
  FLastTickPrice := NaN;
  FLastTickUp := True;
  FDrawings := TStockDrawings.Create;
  FAlerts := TStockAlerts.Create;
  FIndicators := TStockIndicatorManager.Create;
  FReversalBoxes := 3;
  FSwingPercent := 5;
  FHeights := TDictionary<Integer, Single>.Create;
  FShapes := TDictionary<TStockDrawing, TStockShape>.Create;
  FColors := TStockColors.DefaultLight;
  FBarStyle := TStockBarStyle.Default;
  FFrameCount := 1;
  FShowVolume := True;
  FShowTodayVolume := True;
  FProfileRows := 24;
  FFontSize := 9;
  FVisible := EMPTY_BARS;
  FIsStale := True;
end;

destructor TStockScene.Destroy;
begin
  FShapes.Free;
  FHeights.Free;
  FIndicators.Free;
  FAlerts.Free;
  FDrawings.Free;
  FShown.Free;
  FBars.Free;
  inherited;
end;

function TStockScene.Ink(AColor: TColor; AOpacity: Single): TColorArgb;
begin
  Result := ToArgb(AColor, AOpacity);
end;

function LuminanceOf(const AColor: TColorArgb): Double;
begin
  Result := 0.2126 * Power(AColor.RedF, 2.2) + 0.7152 * Power(AColor.GreenF, 2.2) + 0.0722 * Power(AColor.BlueF, 2.2);
end;

{ 지표의 색: 바탕에서 보이지 않으면 글의 색 쪽으로 옮긴다(WCAG 의 3:1) }
function TStockScene.LineInk(AColor: TColor): TColorArgb;
begin
  Result := Ink(AColor);
  var LBack := LuminanceOf(Ink(FColors.Background));
  var LText := Ink(FColors.TextColor);
  for var I := 1 to 5 do
  begin
    var LLight := LuminanceOf(Result);
    if (Max(LLight, LBack) + 0.05) / (Min(LLight, LBack) + 0.05) >= 3 then
    begin
      Break;
    end;

    Result := Result.Blend(LText, 0.25);
  end;
end;

procedure TStockScene.Changed;
begin
  FIsStale := True;
end;

procedure TStockScene.SetKind(AValue: TStockChartKind);
begin
  if AValue = FKind then
  begin
    Exit;
  end;

  // 봉의 수가 달라지는 모양을 오갈 때만 범위를 다시 잡는다
  if (AValue in STOCK_TIMELESS_KINDS) or (FKind in STOCK_TIMELESS_KINDS) then
  begin
    FIsPlaced := False;
  end;

  FKind := AValue;
  FIsStale := True;
end;

procedure TStockScene.SetFrame(AValue: TStockTimeFrame);
begin
  if AValue <> FFrame then
  begin
    FFrame := AValue;
    FIsStale := True;
    FIsPlaced := False;
  end;
end;

procedure TStockScene.SetFrameCount(AValue: Integer);
begin
  if Max(1, AValue) <> FFrameCount then
  begin
    FFrameCount := Max(1, AValue);
    FIsStale := True;
    FIsPlaced := False;
  end;
end;

procedure TStockScene.SetBoxSize(AValue: Double);
begin
  FBoxSize := Max(0, AValue);
  FIsStale := True;
end;

procedure TStockScene.SetReversalBoxes(AValue: Integer);
begin
  FReversalBoxes := EnsureRange(AValue, 1, 20);
  FIsStale := True;
end;

procedure TStockScene.SetSwingPercent(AValue: Double);
begin
  FSwingPercent := if IsNan(AValue) then 5 else EnsureRange(AValue, 0.1, 50.0);
  FIsStale := True;
end;

procedure TStockScene.SetFirst(AValue: Double);
begin
  Refresh;
  FFirst := AValue;
  KeepInside;
end;

procedure TStockScene.SetVisible(AValue: Double);
begin
  Refresh;
  FVisible := AValue;
  KeepInside;
end;

{ 받은 봉이 바뀌었으면 그릴 봉과 지표를 다시 만든다 }
procedure TStockScene.Refresh;
begin
  if not FIsStale and (FSeenRevision = FBars.Revision) then
  begin
    Exit;
  end;

  var LOldCount := FShown.Count;
  var LFollows := FIsPlaced and (LOldCount > 0) and (FFirst + FVisible > LOldCount - 0.5);
  var LOldStart: Int64 := if LOldCount > 0 then FShown[0].Time else 0;

  var LBars: TStockBarArray;
  SetLength(LBars, if FReplayCount > 0 then Min(FReplayCount, FBars.Count) else FBars.Count);
  for var I := 0 to High(LBars) do
  begin
    LBars[I] := FBars[I];
  end;

  LBars := TStockPeriods.Aggregate(LBars, FFrame, FFrameCount, FSession);
  case FKind of
    sckRenko:
      LBars := TStockPeriods.Renko(LBars, if FBoxSize > 0 then FBoxSize else TStockPeriods.BoxOf(LBars));
    sckLineBreak:
      LBars := TStockPeriods.LineBreak(LBars);
    sckKagi:
      LBars := TStockPeriods.Kagi(LBars, if FBoxSize > 0 then FBoxSize else TStockPeriods.ReversalOf(LBars));
    sckPointFigure:
      begin
        FColumnBox := if FBoxSize > 0 then FBoxSize else TStockPeriods.BoxOf(LBars);
        LBars := TStockPeriods.PointFigure(LBars, FColumnBox, FReversalBoxes);
      end;
  end;

  FShown.SetData(LBars);
  FIsIntraday := TStockPeriods.IsIntraday(LBars);
  FHeikin := if FKind = sckHeikinAshi then TStockPeriods.HeikinAshi(LBars) else nil;
  FSwings := if FKind in [sckSwing, sckZigZag] then TStockLevels.Pivots(FShown, 0, FSwingPercent) else nil;
  FIndicators.Recalculate(FShown);
  AlignCompares;
  FIsStale := False;
  FSeenRevision := FBars.Revision;

  if not FIsPlaced or (LOldCount = 0) then
  begin
    FIsPlaced := FShown.Count > 0;
    ShowLast(Round(EnsureRange(FVisible, FEWEST_BARS, Max(FEWEST_BARS, EMPTY_BARS))));
    Exit;
  end;

  // 앞에 더해진 봉만큼 옮기고, 마지막 봉을 보던 중이면 따라간다
  if (FShown.Count > 0) and (FShown[0].Time < LOldStart) then
  begin
    FFirst := FFirst + FShown.IndexOfTimeGE(LOldStart);
  end
  else if LFollows and (FShown.Count > LOldCount) then
  begin
    FFirst := FFirst + FShown.Count - LOldCount;
  end;

  KeepInside;
end;

procedure TStockScene.KeepInside;
begin
  var LCount := FShown.Count;
  FVisible := EnsureRange(FVisible, FEWEST_BARS, Max(FEWEST_BARS, LCount + ROOM_AFTER));
  // 어느 쪽으로 밀어도 봉이 몇 개는 남는다
  FFirst := EnsureRange(FFirst, FEWEST_BARS - FVisible, Max(FEWEST_BARS - FVisible, LCount - FEWEST_BARS));
end;

procedure TStockScene.ShowLast(ACount: Integer);
begin
  Refresh;
  FIsPlaced := FShown.Count > 0;
  var LCount := if ACount <= 0 then FShown.Count else Min(ACount, Max(FShown.Count, FEWEST_BARS));
  FVisible := Max(FEWEST_BARS, LCount + ROOM_AFTER);
  FFirst := FShown.Count + ROOM_AFTER - FVisible - 0.5;
  KeepInside;
end;

procedure TStockScene.Zoom(AX: Single; AFactor: Double);
begin
  Refresh;
  if (FPanes = nil) or not (AFactor > 0) then
  begin
    Exit;
  end;

  var LPlot := FPanes[0].Map.Plot;
  var LPart: Double := EnsureRange((AX - LPlot.Left) / Max(BarsPlot(LPlot).Width, 1), 0.0, 1.0);
  var LHeld := FFirst + FVisible * LPart;
  FVisible := EnsureRange(FVisible * AFactor, FEWEST_BARS, Max(FEWEST_BARS, FShown.Count + ROOM_AFTER));
  FFirst := LHeld - FVisible * LPart;
  KeepInside;
end;

procedure TStockScene.Pan(ABars: Double);
begin
  Refresh;
  FFirst := FFirst + ABars;
  KeepInside;
end;

function TStockScene.PaneIds: TArray<Integer>;
begin
  Result := [PRICE_PANE];
  if FShowVolume then
  begin
    Result := Result + [VOLUME_PANE];
  end;

  for var LIndicator in FIndicators.Instances do
  begin
    if LIndicator.Visible and (LIndicator.PanelIndex > VOLUME_PANE) and
      (TArray.IndexOf<Integer>(Result, LIndicator.PanelIndex) < 0) then
    begin
      Result := Result + [LIndicator.PanelIndex];
    end;
  end;
end;

function TStockScene.IndicatorsOf(APane: Integer): TArray<TStockIndicatorInstance>;
begin
  Result := nil;
  for var LIndicator in FIndicators.Instances do
  begin
    if LIndicator.Visible and (LIndicator.PanelIndex = APane) then
    begin
      Result := Result + [LIndicator];
    end;
  end;
end;

{ 마지막 봉들의 값이 쓰는 소수 자리만큼 }
function TStockScene.MaskOf: string;
begin
  if FPriceFormat <> '' then
  begin
    Exit(FPriceFormat);
  end;

  var LPlaces := 0;
  for var I := Max(0, FShown.Count - 50) to FShown.Count - 1 do
  begin
    while (LPlaces < 6) and (Abs(FShown[I].Close * Power(10, LPlaces) - Round(FShown[I].Close * Power(10, LPlaces))) > 0.001) do
    begin
      Inc(LPlaces);
    end;
  end;

  Result := '#,##0' + (if LPlaces > 0 then '.' + StringOfChar('0', LPlaces) else '');
end;

function TStockScene.PriceText(APrice: Double): string;
begin
  Result := FormatFloat(MaskOf, APrice);
end;

function TStockScene.RoundPrice(APrice: Double): Double;
begin
  var LMask := MaskOf.Split([';'])[0];
  var LPlaces := 0;
  for var I := LMask.IndexOf('.') + 1 to LMask.Length - 1 do
  begin
    if LMask.Contains('.') and CharInSet(LMask.Chars[I], ['0', '#']) then
    begin
      Inc(LPlaces);
    end;
  end;

  Result := SimpleRoundTo(APrice, -LPlaces);
end;

function TStockScene.MaskAt(APane: Integer): string;
begin
  case APane of
    PRICE_PANE: Result := MaskOf;
    VOLUME_PANE: Result := '#,##0';
  else
    Result := '#,##0.00';
  end;
end;

{ 그리는 값의 봉: 하이킨아시면 바꾼 것 }
function TStockScene.BarAt(AIndex: Integer): TStockBar;
begin
  Result := if FHeikin <> nil then FHeikin[AIndex] else FShown[AIndex];
end;

function IsNumber(AValue: Double): Boolean;
begin
  Result := not IsNan(AValue) and not IsInfinite(AValue);
end;

procedure TStockScene.FindRange(APane: Integer; out ALow, AHigh: Double);
begin
  var LLow := Infinity;
  var LHigh := NegInfinity;
  var LFrom := Max(0, Floor(FFirst));
  var LTo := Min(FShown.Count - 1, Ceil(FFirst + FVisible));
  for var I := LFrom to LTo do
  begin
    case APane of
      PRICE_PANE:
        begin
          var LBar := BarAt(I);
          LLow := Min(LLow, if FKind in [sckLine, sckArea, sckScatter] then LBar.Close else LBar.Low);
          LHigh := Max(LHigh, if FKind in [sckLine, sckArea, sckScatter] then LBar.Close else LBar.High);
        end;
      VOLUME_PANE:
        begin
          LLow := 0;
          LHigh := Max(LHigh, FShown[I].Volume);
        end;
    end;
  end;

  // 점수도의 끝 칸이 반쯤 잘리지 않게
  if (APane = PRICE_PANE) and (FKind = sckPointFigure) and (LHigh >= LLow) then
  begin
    LLow := LLow - FColumnBox / 2;
    LHigh := LHigh + FColumnBox / 2;
  end;

  var LToday: TStockTodayBar;
  if (APane = PRICE_PANE) and FShowTodayBar and TodayBar(LToday) then
  begin
    LLow := Min(LLow, LToday.Low);
    LHigh := Max(LHigh, LToday.High);
    for var LLevels in [FAsks, FBids] do
    begin
      for var LLevel in LLevels do
      begin
        if IsNumber(LLevel.Price) and IsNumber(LLevel.Volume) and (LLevel.Volume > 0) then
        begin
          LLow := Min(LLow, LLevel.Price);
          LHigh := Max(LHigh, LLevel.Price);
        end;
      end;
    end;
  end;

  if APane = PRICE_PANE then
  begin
    for var K := 0 to High(FCompares) do
    begin
      for var I := LFrom to LTo do
      begin
        var LValue := CompareValue(K, I);
        if IsNumber(LValue) then
        begin
          LLow := Min(LLow, LValue);
          LHigh := Max(LHigh, LValue);
        end;
      end;
    end;
  end;

  var LFixed := False;
  for var LIndicator in IndicatorsOf(APane) do
  begin
    var LDef: TStockIndicatorDef;
    if (APane > VOLUME_PANE) and FIndicators.TryGetDef(LIndicator.IndicatorType, LDef) and
      LDef.AxisHint.HasFixedRange then
    begin
      LLow := Min(LLow, LDef.AxisHint.FixedMin);
      LHigh := Max(LHigh, LDef.AxisHint.FixedMax);
      LFixed := True;
      Continue;
    end;

    for var LSeries in LIndicator.Series do
    begin
      if LSeries.Hidden then
      begin
        Continue;
      end;

      if LSeries.Kind = sisHistogram then
      begin
        LLow := Min(LLow, 0);
        LHigh := Max(LHigh, 0);
      end;

      for var LValues in [LSeries.Values, LSeries.Values2] do
      begin
        for var I := LFrom to Min(LTo, High(LValues)) do
        begin
          if IsNumber(LValues[I]) then
          begin
            LLow := Min(LLow, LValues[I]);
            LHigh := Max(LHigh, LValues[I]);
          end;
        end;
      end;
    end;
  end;

  if LLow > LHigh then
  begin
    LLow := 0;
    LHigh := 1;
  end;

  // 끝자리만 다른 값은 같은 값이다: 값이 멈춘 종목의 이동 평균은 가격과 1e-14 쯤 어긋나고,
  // 그 폭으로는 눈금을 셀 수 없다
  if LHigh - LLow <= Max(Abs(LHigh), Abs(LLow)) * SAME_VALUE then
  begin
    var LRoom := Max(Abs(LHigh) * 0.01, 0.01);
    LHigh := LHigh + LRoom;
    LLow := LLow - LRoom;
  end;

  if (APane = PRICE_PANE) and FIsLog and (LLow > 0) then
  begin
    var LRoom := Power(LHigh / LLow, 0.05);
    LLow := LLow / LRoom;
    LHigh := LHigh * LRoom;
  end
  else if not LFixed then
  begin
    // 위에는 영역의 이름과 값이 놓인다
    var LRoom := (LHigh - LLow) * 0.06;
    LHigh := LHigh + LRoom * (if APane = PRICE_PANE then 2 else 6);
    if APane <> VOLUME_PANE then
    begin
      LLow := LLow - LRoom;
    end;
  end;

  ALow := LLow;
  AHigh := LHigh;
end;

{ 앞의 봉과 갈라지는 가장 큰 단위: 해 5, 달 4, 날 3, 시 2, 분 1 }
function RankOf(ATime, APrevious: Int64): Integer;
begin
  Result := if ATime div 10000000000 <> APrevious div 10000000000 then 5
    else if ATime div 100000000 <> APrevious div 100000000 then 4
    else if ATime div 1000000 <> APrevious div 1000000 then 3
    else if ATime div 10000 <> APrevious div 10000 then 2
    else if ATime div 100 <> APrevious div 100 then 1
    else 0;
end;

{ 시간축의 이름: 해가 바뀌는 봉부터 놓고, 남는 자리에 달·날·시·분을 넣는다 }
function TStockScene.TimeTicks(AWidth: Single): TArray<TChartTick>;
const
  FORMS: array[1..5] of string = ('hh:nn', 'hh:nn', 'mm/dd', 'yyyy/mm', 'yyyy');
begin
  Result := nil;
  var LFrom := Max(0, Ceil(FFirst));
  var LTo := Min(FShown.Count - 1, Floor(FFirst + FVisible));
  if LTo < LFrom then
  begin
    Exit;
  end;

  // 봉으로 센 최소 거리
  var LGap := Max(1, Ceil(TIME_GAP * FVisible / Max(AWidth, 1)));
  var LChosen: TArray<Integer>;
  SetLength(LChosen, LTo - LFrom + 1);
  var LPlaced := 0;
  for var LRank := 5 downto 1 do
  begin
    // 축이 반쯤 찼으면 더 작은 단위를 섞지 않는다: 날짜들 사이에 시각 하나가 끼면 헷갈린다
    if LPlaced * 2 * LGap >= Length(LChosen) then
    begin
      Break;
    end;

    // 이미 놓인 것 가운데 오른쪽으로 가장 가까운 것
    var LNext: TArray<Integer>;
    SetLength(LNext, Length(LChosen));
    var LRight := MaxInt;
    for var I := High(LChosen) downto 0 do
    begin
      if LChosen[I] > 0 then
      begin
        LRight := I;
      end;

      LNext[I] := LRight;
    end;

    // 첫 이름이 왼쪽 끝에서 잘리지 않게 반만큼 띄운다
    var LLeft := -(LGap div 2);
    for var I := 0 to High(LChosen) do
    begin
      if LChosen[I] > 0 then
      begin
        LLeft := I;
        Continue;
      end;

      var LBar := LFrom + I;
      if (LBar > 0) and (RankOf(FShown[LBar].Time, FShown[LBar - 1].Time) = LRank) and (I - LLeft >= LGap) and
        (LNext[I] - I >= LGap) then
      begin
        LChosen[I] := LRank;
        Inc(LPlaced);
        LLeft := I;
      end;
    end;
  end;

  for var I := 0 to High(LChosen) do
  begin
    if LChosen[I] > 0 then
    begin
      var LTick := Default(TChartTick);
      LTick.Value := LFrom + I;
      LTick.Text := FormatDateTime(FORMS[LChosen[I]], StockDate(FShown[LFrom + I].Time));
      Result := Result + [LTick];
    end;
  end;
end;

{ 로그 축의 눈금: 십의 거듭제곱만으로는 가격의 폭이 좁아 하나도 없기 쉽다 }
function LogTicks(ALow, AHigh: Double; ACount: Integer; const AMask: string): TArray<TChartTick>;
begin
  Result := nil;
  var LRatio := Power(AHigh / ALow, 1 / Max(1, ACount));
  // 폭이 없으면 다음 눈금까지의 거리가 0 이라 셀 수 없다
  if not (LRatio > 1 + SAME_VALUE) then
  begin
    Exit;
  end;

  var LValue := ALow;
  while (LValue <= AHigh) and (Length(Result) < MOST_TICKS) do
  begin
    // 다음 자리까지의 폭에 맞는 1·2·5 의 배수
    var LStep := LValue * (LRatio - 1);
    var LTen := Power(10, Floor(Log10(LStep)));
    var LPart := LStep / LTen;
    LStep := LTen * (if LPart <= 1 then 1 else if LPart <= 2 then 2 else if LPart <= 5 then 5 else 10);
    var LNice := Ceil(LValue / LStep) * LStep;
    if LNice > AHigh then
    begin
      Break;
    end;

    var LTick := Default(TChartTick);
    LTick.Value := LNice;
    LTick.Text := FormatFloat(AMask, LNice);
    Result := Result + [LTick];
    LValue := LNice * LRatio;
  end;
end;

{ 축과 격자만 있는 figure }
function TStockScene.MakeFigure(APane: Integer; const ATimes: TArray<TChartTick>; AHeight: Single): TChartFigure;
begin
  var LLow, LHigh: Double;
  FindRange(APane, LLow, LHigh);
  Result := TChartFigure.Create;
  var LLayout := Result.Layout;
  LLayout.ShowLegend := False;
  var LPaper := Ink(FColors.Background, if FIsClear then 0 else 1);
  LLayout.PaperColor := LPaper;
  LLayout.PlotColor := LPaper;
  LLayout.AxisColor := Ink(FColors.GridColor);
  var LMargin := LLayout.OuterMargin;
  LMargin.Left := 2;
  LMargin.Top := 1;
  LMargin.Right := 2;
  LMargin.Bottom := 1;
  LLayout.OuterMargin := LMargin;
  for var LAxis in [LLayout.XAxis, LLayout.YAxis] do
  begin
    LAxis.LineColor := Ink(FColors.GridColor);
    LAxis.TickColor := Ink(FColors.GridColor);
    LAxis.GridColor := Ink(FColors.GridColor, 0.35);
    LAxis.LabelColor := Ink(FColors.TextColor);
    LAxis.LabelFontName := FColors.FontName;
    LAxis.LabelFontSize := FFontSize;
  end;

  LLayout.XAxis.SetRange(FFirst, FFirst + FVisible);
  if ATimes <> nil then
  begin
    LLayout.XAxis.Ticks := ATimes;
  end
  else
  begin
    LLayout.XAxis.ShowLabels := False;
    LLayout.XAxis.ShowTicks := False;
    LLayout.XAxis.ShowGrid := False;
  end;

  LLayout.YAxis.Position := cpapRight;
  // 영역이 맞붙어 있다: 끝의 이름이 이웃 영역으로 넘어가지 않게
  LLayout.YAxis.LabelsInside := True;
  LLayout.YAxis.SetRange(LLow, LHigh);
  if APane = PRICE_PANE then
  begin
    LLayout.YAxis.TickFormat := MaskOf;
    if FIsLog and (LLow > 0) then
    begin
      LLayout.YAxis.AxisType := cpatLog;
      LLayout.YAxis.Ticks := LogTicks(LLow, LHigh, Max(2, Round(AHeight / 45)), MaskOf);
    end;
  end
  else
  begin
    LLayout.YAxis.TickUnit := cptuAuto;
  end;
end;

{ 값들을 지나는 길. 봉이 px 보다 좁으면 한 px 에 든 값들의 낮은 것과 높은 것만 지난다 }
function LinePoints(const AMap: TStockMap; const AValues: TArray<Double>; AFrom, ATo: Integer): TArray<TPointF>;
begin
  var LStep := Max(1, Floor(1 / Max(AMap.Pitch, 0.0001)));
  SetLength(Result, 2 * ((ATo - AFrom) div LStep + 1));
  var LMade := 0;
  var LIndex := AFrom;
  while LIndex <= ATo do
  begin
    var LLow := AValues[LIndex];
    var LHigh := LLow;
    for var I := LIndex + 1 to Min(ATo, LIndex + LStep - 1) do
    begin
      LLow := Min(LLow, AValues[I]);
      LHigh := Max(LHigh, AValues[I]);
    end;

    Result[LMade] := TPointF.Create(AMap.X(LIndex), AMap.Y(LLow));
    Inc(LMade);
    if LHigh > LLow then
    begin
      Result[LMade] := TPointF.Create(AMap.X(LIndex), AMap.Y(LHigh));
      Inc(LMade);
    end;

    Inc(LIndex, LStep);
  end;

  SetLength(Result, LMade);
end;

procedure StrokeLine(const ACanvas: TCanvasBase; const APoints: TArray<TPointF>; const AInk: TColorArgb; AWidth: Single);
begin
  if Length(APoints) < 2 then
  begin
    Exit;
  end;

  ACanvas.BeginPath;
  ACanvas.MoveTo(APoints[0].X, APoints[0].Y);
  for var I := 1 to High(APoints) do
  begin
    ACanvas.LineTo(APoints[I].X, APoints[I].Y);
  end;

  ACanvas.StrokePath(AInk, AWidth);
end;

{ 봉 감싸기와 그물망: 시고저종을 선으로 }
procedure TStockScene.PaintLinesOf(const ACanvas: TCanvasBase; const AMap: TStockMap; AFrom, ATo: Integer);
begin
  var LOpens, LHighs, LLows, LCloses: TArray<Double>;
  SetLength(LOpens, ATo + 1);
  SetLength(LHighs, ATo + 1);
  SetLength(LLows, ATo + 1);
  SetLength(LCloses, ATo + 1);
  for var I := AFrom to ATo do
  begin
    var LBar := BarAt(I);
    LOpens[I] := LBar.Open;
    LHighs[I] := LBar.High;
    LLows[I] := LBar.Low;
    LCloses[I] := LBar.Close;
  end;

  var LTopLine := LinePoints(AMap, LHighs, AFrom, ATo);
  var LBottomLine := LinePoints(AMap, LLows, AFrom, ATo);
  if FKind = sckMesh then
  begin
    StrokeLine(ACanvas, LTopLine, Ink(FColors.UpColor, 0.9), 1.2);
    StrokeLine(ACanvas, LBottomLine, Ink(FColors.DownColor, 0.9), 1.2);
    StrokeLine(ACanvas, LinePoints(AMap, LOpens, AFrom, ATo), Ink(FColors.TextColor, 0.4), 1.2);
    StrokeLine(ACanvas, LinePoints(AMap, LCloses, AFrom, ATo), Ink(FColors.TextColor, 0.9), 1.2);
    Exit;
  end;

  // 색은 보이는 동안 올랐는지로 정한다
  var LColor := if LCloses[ATo] >= LCloses[AFrom] then FColors.UpColor else FColors.DownColor;
  ACanvas.BeginPath;
  ACanvas.MoveTo(LTopLine[0].X, LTopLine[0].Y);
  for var I := 1 to High(LTopLine) do
  begin
    ACanvas.LineTo(LTopLine[I].X, LTopLine[I].Y);
  end;

  for var I := High(LBottomLine) downto 0 do
  begin
    ACanvas.LineTo(LBottomLine[I].X, LBottomLine[I].Y);
  end;

  ACanvas.ClosePath;
  ACanvas.FillPath(Ink(LColor, 0.08));
  StrokeLine(ACanvas, LTopLine, Ink(LColor, 0.38), 1);
  StrokeLine(ACanvas, LBottomLine, Ink(LColor, 0.38), 1);
  StrokeLine(ACanvas, LinePoints(AMap, LCloses, AFrom, ATo), Ink(LColor), 2.2);
end;

{ 이퀴볼륨의 상자, 캔들볼륨의 바닥에 깔리는 거래량. 봉이 px 보다 넓을 때만 부른다 }
procedure TStockScene.PaintVolumeBars(const ACanvas: TCanvasBase; const AMap: TStockMap; AFrom, ATo: Integer);
begin
  var LMost: Double := 0;
  for var I := AFrom to ATo do
  begin
    LMost := Max(LMost, FShown[I].Volume);
  end;

  for var I := AFrom to ATo do
  begin
    var LBar := FShown[I];
    var LPart: Double := if LMost > 0 then Max(0, LBar.Volume) / LMost else 0;
    var LColor := if LBar.Close >= LBar.Open then FColors.UpColor else FColors.DownColor;
    var LX := AMap.X(I);
    if FKind = sckEquiVolume then
    begin
      // 거래가 없어도 상자는 보인다
      var LHalf: Single := Max(0.5, AMap.Pitch * (0.3 + 0.65 * LPart) / 2);
      var LTop := AMap.Y(LBar.High);
      ACanvas.FillRect(TRectF.Create(LX - LHalf, LTop, LX + LHalf, Max(LTop + 1, AMap.Y(LBar.Low))), Ink(LColor, 0.85));
    end
    else if LPart > 0 then
    begin
      var LHalf: Single := Max(0.5, AMap.Pitch * 0.36);
      ACanvas.FillRect(TRectF.Create(LX - LHalf, AMap.Plot.Bottom - AMap.Plot.Height * 0.2 * LPart, LX + LHalf, AMap.Plot.Bottom),
        Ink(LColor, 0.35));
    end;
  end;
end;

procedure TStockScene.PaintFlow(const ACanvas: TCanvasBase; const AMap: TStockMap; AFrom, ATo: Integer);
begin
  var LHalf: Single := Max(1, AMap.Pitch * 0.32);
  var LJoin := Ink(FColors.TextColor, 0.3);
  for var I := AFrom to ATo do
  begin
    var LBar := FShown[I];
    var LX := AMap.X(I);
    if I > AFrom then
    begin
      ACanvas.DrawLine(AMap.X(I - 1) + LHalf, AMap.Y(FShown[I - 1].Close), LX - LHalf, AMap.Y(LBar.Open), LJoin, 1);
    end;

    ACanvas.DrawLine(LX - LHalf, AMap.Y(LBar.Open), LX + LHalf, AMap.Y(LBar.Close),
      Ink(if LBar.Close >= LBar.Open then FColors.UpColor else FColors.DownColor), 2);
  end;
end;

procedure TStockScene.PaintSwings(const ACanvas: TCanvasBase; const AMap: TStockMap; AFrom, ATo: Integer);
begin
  for var I := 0 to High(FSwings) - 1 do
  begin
    var LStart := FSwings[I];
    var LEnd := FSwings[I + 1];
    if (LEnd.Bar < AFrom) or (LStart.Bar > ATo) then
    begin
      Continue;
    end;

    var LColor := if LEnd.Price >= LStart.Price then FColors.UpColor else FColors.DownColor;
    var LX1 := AMap.X(LStart.Bar);
    var LX2 := AMap.X(LEnd.Bar);
    var LY1 := AMap.Y(LStart.Price);
    var LY2 := AMap.Y(LEnd.Price);
    if FKind = sckSwing then
    begin
      var LBox := TRectF.Create(LX1, Min(LY1, LY2), LX2, Max(LY1, LY2));
      ACanvas.FillRect(LBox, Ink(LColor, 0.28));
      ACanvas.StrokeRect(LBox, Ink(LColor), 1.3);
    end
    else
    begin
      ACanvas.DrawLine(LX1, LY1, LX2, LY2, Ink(LColor), 1.8);
    end;
  end;

  if FKind = sckZigZag then
  begin
    for var LPivot in FSwings do
    begin
      if (LPivot.Bar >= AFrom) and (LPivot.Bar <= ATo) then
      begin
        ACanvas.FillCircle(AMap.X(LPivot.Bar), AMap.Y(LPivot.Price), 3, Ink(FColors.TextColor, 0.9));
      end;
    end;
  end;
end;

{ 앞의 어깨(꺾인 고점)를 넘으면 그 자리부터 굵은 선, 앞의 허리(꺾인 저점)를 깨면 가는 선 }
procedure TStockScene.PaintKagi(const ACanvas: TCanvasBase; const AMap: TStockMap; AFrom, ATo: Integer);
const
  THICK = 3;
  THIN = 1.2;
begin
  var LIsThick := FShown[0].Close >= FShown[0].Open;
  // 굵기는 앞에서부터 이어 오므로 보이지 않는 선도 센다
  for var I := 0 to ATo do
  begin
    var LLine := FShown[I];
    var LWasThick := LIsThick;
    var LTurnAt := LLine.Open;
    if I >= 2 then
    begin
      // 두 선 앞의 끝이 앞의 어깨나 허리다
      var LEdge := FShown[I - 2].Close;
      if (LLine.Close > LLine.Open) and (LLine.Close > LEdge) and not LIsThick then
      begin
        LIsThick := True;
        LTurnAt := LEdge;
      end
      else if (LLine.Close < LLine.Open) and (LLine.Close < LEdge) and LIsThick then
      begin
        LIsThick := False;
        LTurnAt := LEdge;
      end;
    end;

    if I < AFrom - 1 then
    begin
      Continue;
    end;

    var LX := AMap.X(I);
    var LWide := Ink(FColors.UpColor);
    var LNarrow := Ink(FColors.DownColor);
    if LWasThick <> LIsThick then
    begin
      ACanvas.DrawLine(LX, AMap.Y(LLine.Open), LX, AMap.Y(LTurnAt), if LWasThick then LWide else LNarrow,
        if LWasThick then THICK else THIN);
    end;

    ACanvas.DrawLine(LX, AMap.Y(LTurnAt), LX, AMap.Y(LLine.Close), if LIsThick then LWide else LNarrow,
      if LIsThick then THICK else THIN);
    if I < FShown.Count - 1 then
    begin
      var LY := AMap.Y(LLine.Close);
      ACanvas.DrawLine(LX, LY, AMap.X(I + 1), LY, if LIsThick then LWide else LNarrow, if LIsThick then THICK else THIN);
    end;
  end;
end;

procedure TStockScene.PaintPointFigure(const ACanvas: TCanvasBase; const AMap: TStockMap; AFrom, ATo: Integer);
const
  { 칸이 이보다 낮으면 ×와 ○ 대신 열을 막대로: 칸의 수가 끝없이 늘지 않는다 }
  SMALLEST = 4;
begin
  var LHalfX: Single := Max(0.5, AMap.Pitch * 0.4);
  for var I := AFrom to ATo do
  begin
    var LColumn := FShown[I];
    var LIsUp := LColumn.Close >= LColumn.Open;
    var LInk := Ink(if LIsUp then FColors.UpColor else FColors.DownColor);
    var LX := AMap.X(I);
    var LTop := AMap.Y(LColumn.High + FColumnBox / 2);
    var LBottom := AMap.Y(LColumn.Low - FColumnBox / 2);

    // 로그 축에서는 위의 칸이 더 낮다
    if (LHalfX < SMALLEST / 2) or (AMap.Y(LColumn.High - FColumnBox / 2) - LTop < SMALLEST) then
    begin
      ACanvas.FillRect(TRectF.Create(LX - LHalfX * 0.6, LTop, LX + LHalfX * 0.6, Max(LTop + 1, LBottom)), LInk);
      Continue;
    end;

    for var K := 0 to Round((LColumn.High - LColumn.Low) / FColumnBox) do
    begin
      var LPrice := LColumn.Low + K * FColumnBox;
      var LY := AMap.Y(LPrice);
      if (LY < AMap.Plot.Top - 50) or (LY > AMap.Plot.Bottom + 50) then
      begin
        Continue;
      end;

      var LHalfY := (AMap.Y(LPrice - FColumnBox / 2) - AMap.Y(LPrice + FColumnBox / 2)) * 0.42;
      var LReach := Min(LHalfX, LHalfY * 1.6);
      if LIsUp then
      begin
        ACanvas.DrawLine(LX - LReach, LY - LHalfY, LX + LReach, LY + LHalfY, LInk, 1.5);
        ACanvas.DrawLine(LX - LReach, LY + LHalfY, LX + LReach, LY - LHalfY, LInk, 1.5);
        Continue;
      end;

      ACanvas.BeginPath;
      ACanvas.MoveTo(LX + LReach, LY);
      for var LPart := 1 to 15 do
      begin
        ACanvas.LineTo(LX + LReach * Cos(LPart * Pi / 8), LY + LHalfY * Sin(LPart * Pi / 8));
      end;

      ACanvas.ClosePath;
      ACanvas.StrokePath(LInk, 1.5);
    end;
  end;
end;

procedure TStockScene.PaintBars(const ACanvas: TCanvasBase; const AMap: TStockMap);
begin
  var LFrom := Max(0, Floor(FFirst));
  var LTo := Min(FShown.Count - 1, Ceil(FFirst + FVisible));
  if LTo < LFrom then
  begin
    Exit;
  end;

  if FKind in [sckLine, sckArea] then
  begin
    var LColor := Ink(TStockMAPalette.ForTheme(FColors).ColorAt(5));
    var LCloses: TArray<Double>;
    SetLength(LCloses, LTo + 1);
    for var I := LFrom to LTo do
    begin
      LCloses[I] := BarAt(I).Close;
    end;

    var LPoints := LinePoints(AMap, LCloses, LFrom, LTo);
    if FKind = sckArea then
    begin
      ACanvas.BeginPath;
      ACanvas.MoveTo(LPoints[0].X, AMap.Plot.Bottom);
      for var LPoint in LPoints do
      begin
        ACanvas.LineTo(LPoint.X, LPoint.Y);
      end;

      ACanvas.LineTo(LPoints[High(LPoints)].X, AMap.Plot.Bottom);
      ACanvas.ClosePath;
      ACanvas.FillPathGradient(LColor.WithAlphaF(0.35), LColor.WithAlphaF(0.03), AMap.Plot);
    end;

    ACanvas.BeginPath;
    ACanvas.MoveTo(LPoints[0].X, LPoints[0].Y);
    for var I := 1 to High(LPoints) do
    begin
      ACanvas.LineTo(LPoints[I].X, LPoints[I].Y);
    end;

    ACanvas.StrokePath(LColor, 1.8);
    Exit;
  end;

  // 봉이 px 보다 좁으면 한 px 에 든 봉들을 세로선 하나로
  var LStep := Max(1, Floor(1 / Max(AMap.Pitch, 0.0001)));
  case FKind of
    sckEnvelope, sckMesh:
      begin
        PaintLinesOf(ACanvas, AMap, LFrom, LTo);
        Exit;
      end;
    sckSwing, sckZigZag:
      begin
        PaintSwings(ACanvas, AMap, LFrom, LTo);
        Exit;
      end;
    sckKagi:
      begin
        PaintKagi(ACanvas, AMap, LFrom, LTo);
        Exit;
      end;
    sckPointFigure:
      begin
        PaintPointFigure(ACanvas, AMap, LFrom, LTo);
        Exit;
      end;
    sckScatter:
      begin
        var LRadius: Single := EnsureRange(AMap.Pitch * 0.3, 1.5, 5);
        var LAt := LFrom;
        while LAt <= LTo do
        begin
          var LClose := FShown[LAt].Close;
          var LIsUp := (LAt = 0) or (LClose >= FShown[LAt - 1].Close);
          ACanvas.FillCircle(AMap.X(LAt), AMap.Y(LClose), LRadius, Ink(if LIsUp then FColors.UpColor else FColors.DownColor, 0.9));
          Inc(LAt, LStep);
        end;

        Exit;
      end;
  end;

  // 아래의 셋은 봉이 px 보다 좁아지면 봉과 같게 그린다
  if (LStep = 1) and (FKind = sckFlow) then
  begin
    PaintFlow(ACanvas, AMap, LFrom, LTo);
    Exit;
  end;

  if (LStep = 1) and (FKind in [sckEquiVolume, sckCandleVolume]) then
  begin
    PaintVolumeBars(ACanvas, AMap, LFrom, LTo);
    if FKind = sckEquiVolume then
    begin
      Exit;
    end;
  end;

  var LHalf: Single := Max(0.5, AMap.Pitch * 0.36);
  var LLook := Default(TChartCandleLook);
  LLook.Shape := if FKind = sckBar then ccsBar else if FKind = sckHlcBar then ccsHlcBar else ccsCandle;
  LLook.UpColor := Ink(FColors.UpColor);
  LLook.DownColor := Ink(FColors.DownColor);
  LLook.IsUpFilled := FBarStyle.FillUpBody;
  LLook.IsDownFilled := FBarStyle.FillDownBody;
  LLook.BorderWidth := FBarStyle.BorderWidth;
  LLook.WickWidth := FBarStyle.WickWidth;
  var LIndex := LFrom;
  while LIndex <= LTo do
  begin
    var LBar := BarAt(LIndex);
    for var I := LIndex + 1 to Min(LTo, LIndex + LStep - 1) do
    begin
      var LNext := BarAt(I);
      LBar.High := Max(LBar.High, LNext.High);
      LBar.Low := Min(LBar.Low, LNext.Low);
      LBar.Close := LNext.Close;
    end;

    // 한 px 에 봉이 여럿이면 세로선 하나다
    PaintCandle(ACanvas, LLook, AMap.X(LIndex), if LStep > 1 then 0 else LHalf, AMap.Y(LBar.Open), AMap.Y(LBar.High),
      AMap.Y(LBar.Low), AMap.Y(LBar.Close), LBar.Close >= LBar.Open);
    Inc(LIndex, LStep);
  end;
end;

procedure TStockScene.PaintVolume(const ACanvas: TCanvasBase; const AMap: TStockMap);
begin
  var LStep := Max(1, Floor(1 / Max(AMap.Pitch, 0.0001)));
  var LHalf: Single := Max(0.5, AMap.Pitch * 0.36);
  var LTo := Min(FShown.Count - 1, Ceil(FFirst + FVisible));
  var LIndex := Max(0, Floor(FFirst));
  while LIndex <= LTo do
  begin
    var LVolume: Double := 0;
    for var I := LIndex to Min(LTo, LIndex + LStep - 1) do
    begin
      LVolume := Max(LVolume, FShown[I].Volume);
    end;

    var LBar := FShown[LIndex];
    var LX := AMap.X(LIndex);
    if LVolume > 0 then
    begin
      ACanvas.FillRect(TRectF.Create(LX - LHalf, AMap.Y(LVolume), LX + LHalf, AMap.Plot.Bottom),
        Ink(if LBar.Close >= LBar.Open then FColors.VolumeUpColor else FColors.VolumeDownColor, 0.65));
    end;

    Inc(LIndex, LStep);
  end;
end;

procedure TStockScene.PaintSeries(const ACanvas: TCanvasBase; const AMap: TStockMap;
  const ASeries: TStockIndicatorSeries);
begin
  var LFrom := Max(0, Floor(FFirst) - 1);
  var LTo := Min(High(ASeries.Values), Ceil(FFirst + FVisible) + 1);
  var LColor := LineInk(ASeries.Color);
  if ASeries.Kind = sisHistogram then
  begin
    var LHalf: Single := Max(0.5, AMap.Pitch * 0.36);
    var LZero := AMap.Y(0);
    var LStep := Max(1, Floor(1 / Max(AMap.Pitch, 0.0001)));
    var LIndex := LFrom;
    while LIndex <= LTo do
    begin
      // 한 px 에 든 것 가운데 0 에서 가장 먼 것
      var LFar: Double := 0;
      for var I := LIndex to Min(LTo, LIndex + LStep - 1) do
      begin
        if IsNumber(ASeries.Values[I]) and (Abs(ASeries.Values[I]) > Abs(LFar)) then
        begin
          LFar := ASeries.Values[I];
        end;
      end;

      if LFar <> 0 then
      begin
        var LY := AMap.Y(LFar);
        ACanvas.FillRect(TRectF.Create(AMap.X(LIndex) - LHalf, Min(LY, LZero), AMap.X(LIndex) + LHalf, Max(LY, LZero)),
          LColor.WithAlphaF(0.75));
      end;

      Inc(LIndex, LStep);
    end;

    Exit;
  end;

  // 값이 있는 구간마다 선 하나
  var LStart := LFrom;
  while LStart <= LTo do
  begin
    if not IsNumber(ASeries.Values[LStart]) then
    begin
      Inc(LStart);
      Continue;
    end;

    var LEnd := LStart;
    while (LEnd < LTo) and IsNumber(ASeries.Values[LEnd + 1]) do
    begin
      Inc(LEnd);
    end;

    if ASeries.Kind in [sisArea, sisBand] then
    begin
      ACanvas.BeginPath;
      ACanvas.MoveTo(AMap.X(LStart), AMap.Y(ASeries.Values[LStart]));
      for var I := LStart + 1 to LEnd do
      begin
        ACanvas.LineTo(AMap.X(I), AMap.Y(ASeries.Values[I]));
      end;

      for var I := LEnd downto LStart do
      begin
        var LHasOther := (ASeries.Kind = sisBand) and (I <= High(ASeries.Values2)) and IsNumber(ASeries.Values2[I]);
        ACanvas.LineTo(AMap.X(I), if LHasOther then AMap.Y(ASeries.Values2[I]) else AMap.Plot.Bottom);
      end;

      ACanvas.ClosePath;
      ACanvas.FillPath(LColor.WithAlphaF(0.18));
    end;

    ACanvas.BeginPath;
    var LPoints := LinePoints(AMap, ASeries.Values, LStart, LEnd);
    ACanvas.MoveTo(LPoints[0].X, LPoints[0].Y);
    for var I := 1 to High(LPoints) do
    begin
      ACanvas.LineTo(LPoints[I].X, LPoints[I].Y);
    end;

    if ASeries.LineStyle in [psDash, psDot, psDashDot, psDashDotDot] then
    begin
      ACanvas.StrokePathDashed(LColor, Max(0.5, ASeries.Width), ASeries.LineStyle = psDot);
    end
    else
    begin
      ACanvas.StrokePath(LColor, Max(0.5, ASeries.Width));
    end;

    LStart := LEnd + 1;
  end;
end;

procedure TStockScene.PaintLevels(const ACanvas: TCanvasBase; const AMap: TStockMap; APane: Integer);
begin
  for var LIndicator in IndicatorsOf(APane) do
  begin
    var LDef: TStockIndicatorDef;
    if not FIndicators.TryGetDef(LIndicator.IndicatorType, LDef) then
    begin
      Continue;
    end;

    for var LLevel in LDef.AxisHint.Levels do
    begin
      if (LLevel > AMap.Low) and (LLevel < AMap.High) then
      begin
        ACanvas.BeginPath;
        ACanvas.MoveTo(AMap.Plot.Left, AMap.Y(LLevel));
        ACanvas.LineTo(AMap.Plot.Right, AMap.Y(LLevel));
        ACanvas.StrokePathDashed(Ink(FColors.TextColor, 0.45), 1, False);
      end;
    end;
  end;
end;

procedure TStockScene.PaintDrawings(const ACanvas: TCanvasBase);
begin
  FShapes.Clear;
  var LMap := FPanes[0].Map;
  for var LDrawing in FDrawings do
  begin
    if not LDrawing.Visible then
    begin
      Continue;
    end;

    var LIsLater := False;
    for var LPoint in LDrawing.Points do
    begin
      LIsLater := LIsLater or IsLater(LPoint.Time);
    end;

    if LIsLater then
    begin
      Continue;
    end;

    var LShape := LDrawing.ShapeOn(LMap, MaskOf);
    LShape.Paint(ACanvas, Ink(LDrawing.Color), Ink(FColors.UpColor), Ink(FColors.DownColor), LDrawing.LineWidth,
      FColors.FontName, FFontSize);
    FShapes.AddOrSetValue(LDrawing, LShape);
    if (LDrawing = FSelected) and (LDrawing.Kind <> dkFreehand) then
    begin
      for var LPoint in LDrawing.Points do
      begin
        var LAt := LMap.PointOf(LPoint);
        ACanvas.FillCircle(LAt.X, LAt.Y, 5, Ink(LDrawing.Color));
        ACanvas.FillCircle(LAt.X, LAt.Y, 3.5, Ink(FColors.Background));
      end;
    end;
  end;
end;

{ 영역의 왼쪽 위: 지표의 이름과, 십자선이 있는 봉(없으면 마지막 봉)의 값 }
procedure TStockScene.PaintLegend(const ACanvas: TCanvasBase; const APane: TStockPane);
begin
  var LIndex := FShown.Count - 1;
  if FCross.IsOn then
  begin
    LIndex := EnsureRange(Round(APane.Map.BarAt(Min(FCross.X, BarsRight))), 0, FShown.Count - 1);
  end;

  if LIndex < 0 then
  begin
    Exit;
  end;

  ACanvas.SetFont(FColors.FontName, FFontSize);
  var LX := APane.Map.Plot.Left + 6;
  var LY := APane.Map.Plot.Top + 3;
  var LLine := ACanvas.MeasureText('0').Height;
  var LPut: TProc<string, TColorArgb> := procedure(AText: string; AColor: TColorArgb)
    begin
      var LWidth := ACanvas.MeasureText(AText).Width;
      if LX + LWidth > APane.Map.Plot.Right then
      begin
        LX := APane.Map.Plot.Left + 6;
        LY := LY + LLine;
      end;

      // 뒤의 봉과 선을 옅게 가려 글이 읽히게
      ACanvas.FillRect(TRectF.Create(LX - 2, LY, LX + LWidth + 2, LY + LLine), Ink(FColors.Background, 0.7));
      ACanvas.DrawText(AText, LX, LY, AColor);
      LX := LX + LWidth + 8;
    end;

  if APane.Id = PRICE_PANE then
  begin
    var LBar := BarAt(LIndex);
    var LMask := MaskOf;
    var LText := Format(SStockBarFmt, [FormatFloat(LMask, LBar.Open), FormatFloat(LMask, LBar.High),
      FormatFloat(LMask, LBar.Low), FormatFloat(LMask, LBar.Close)]);
    LPut(LText, Ink(FColors.TextColor));
    if (LIndex > 0) and (BarAt(LIndex - 1).Close <> 0) then
    begin
      var LChange := (LBar.Close / BarAt(LIndex - 1).Close - 1) * 100;
      LPut(FormatFloat('+0.00%;-0.00%', LChange), LineInk(if LChange >= 0 then FColors.UpColor else FColors.DownColor));
    end;

    // 견주는 종목: 선의 색, 이름, 보이는 첫 봉부터의 등락
    for var K := 0 to High(FCompares) do
    begin
      var LGain := CompareChange(K, LIndex);
      var LNamed := FCompares[K].Name + ' ' + (if IsNumber(LGain) then FormatFloat('+0.00%;-0.00%', LGain) else '-');
      if LX + 14 + ACanvas.MeasureText(LNamed).Width > APane.Map.Plot.Right then
      begin
        LX := APane.Map.Plot.Left + 6;
        LY := LY + LLine;
      end;

      ACanvas.FillRect(TRectF.Create(LX - 6, LY, LX + 14, LY + LLine), Ink(FColors.Background, 0.7));
      ACanvas.FillRect(TRectF.Create(LX, LY + LLine / 2 - 1.5, LX + 11, LY + LLine / 2 + 1.5), LineInk(CompareColor(K)));
      LX := LX + 14;
      LPut(LNamed, Ink(FColors.TextColor));
    end;

    LX := APane.Map.Plot.Left + 6;
    LY := LY + LLine;
  end
  else if APane.Id = VOLUME_PANE then
  begin
    LPut(SStockVolume, Ink(FColors.TextColor));
    LPut(FormatFloat('#,##0', FShown[LIndex].Volume), Ink(FColors.TextColor));
  end;

  for var LIndicator in IndicatorsOf(APane.Id) do
  begin
    var LDef: TStockIndicatorDef;
    if not FIndicators.TryGetDef(LIndicator.IndicatorType, LDef) then
    begin
      Continue;
    end;

    var LNumbers := '';
    for var LParam in LDef.DefaultParams do
    begin
      LNumbers := LNumbers + (if LNumbers = '' then '' else ', ') +
        FormatFloat('0.####', LIndicator.GetParam(LParam.Key, LParam.Value));
    end;

    // 이동평균 묶음은 선마다 기간이 이름에 있다
    var LTitle := LDef.DisplayName + (if (LNumbers = '') or (LIndicator.IndicatorType = 'PriceMA') then ''
      else ' (' + LNumbers + ')');
    LPut(LTitle, Ink(FColors.TextColor));
    var LMask := MaskAt(APane.Id);
    for var LSeries in LIndicator.Series do
    begin
      if LSeries.Hidden or (LIndex > High(LSeries.Values)) then
      begin
        Continue;
      end;

      var LValue := LSeries.Values[LIndex];
      var LText := if IsNumber(LValue) then FormatFloat(LMask, LValue) else '-';
      // 글은 글의 색으로, 앞의 줄이 선의 색이다
      if LX + 14 + ACanvas.MeasureText(LSeries.Name + ' ' + LText).Width > APane.Map.Plot.Right then
      begin
        LX := APane.Map.Plot.Left + 6;
        LY := LY + LLine;
      end;

      ACanvas.FillRect(TRectF.Create(LX - 6, LY, LX + 14, LY + LLine), Ink(FColors.Background, 0.7));
      ACanvas.FillRect(TRectF.Create(LX, LY + LLine / 2 - 1.5, LX + 11, LY + LLine / 2 + 1.5), LineInk(LSeries.Color));
      LX := LX + 14;
      LPut(if Length(LIndicator.Series) = 1 then LText else LSeries.Name + ' ' + LText, Ink(FColors.TextColor));
    end;

    if APane.Id = PRICE_PANE then
    begin
      LX := APane.Map.Plot.Left + 6;
      LY := LY + LLine;
    end;
  end;
end;

{ 축 위의 이름표: 값축에는 오른쪽에, 시간축에는 아래에 }
procedure TStockScene.PaintTag(const ACanvas: TCanvasBase; const AText: string; AX, AY: Single; AIsBelow: Boolean;
  const AArea: TRectF; const AColor: TColorArgb);
begin
  ACanvas.SetFont(FColors.FontName, FFontSize);
  var LSize := ACanvas.MeasureText(AText);
  var LBox: TRectF;
  if AIsBelow then
  begin
    var LLeft := EnsureRange(AX - LSize.Width / 2 - 4, AArea.Left, Max(AArea.Left, AArea.Right - LSize.Width - 8));
    LBox := TRectF.Create(LLeft, AY + 2, LLeft + LSize.Width + 8, AY + 2 + LSize.Height);
  end
  else
  begin
    LBox := TRectF.Create(AX + 1, AY - LSize.Height / 2, Max(AArea.Right, AX + LSize.Width + 9), AY + LSize.Height / 2);
  end;

  ACanvas.FillRect(LBox, AColor);
  var LLight := 0.299 * AColor.RedF + 0.587 * AColor.GreenF + 0.114 * AColor.BlueF;
  ACanvas.DrawText(AText, LBox.Left + 4, LBox.Top, if LLight > 0.6 then TColorArgb.Black else TColorArgb.White);
end;

procedure TStockScene.PaintLastPrice(const ACanvas: TCanvasBase; const AArea: TRectF);
begin
  if FShown.Count = 0 then
  begin
    Exit;
  end;

  var LMap := FPanes[0].Map;
  var LBar := BarAt(FShown.Count - 1);
  var LY := LMap.Y(LBar.Close);
  if (LY < LMap.Plot.Top) or (LY > LMap.Plot.Bottom) then
  begin
    Exit;
  end;

  var LColor := Ink(if LBar.Close >= LBar.Open then FColors.UpColor else FColors.DownColor);
  ACanvas.BeginPath;
  ACanvas.MoveTo(LMap.Plot.Left, LY);
  ACanvas.LineTo(LMap.Plot.Right, LY);
  ACanvas.StrokePathDashed(LColor.WithAlphaF(0.6), 1, True);
  PaintTag(ACanvas, FormatFloat(MaskOf, LBar.Close), LMap.Plot.Right, LY, False, AArea, LColor);

  // 등락률: 오른 날은 값이 위쪽에 있기 쉬워 아래에, 내린 날은 위에
  var LBase := LastBase;
  if FShowLastChange and IsNumber(LBase) and (LBase > 0) then
  begin
    var LChange := (LBar.Close - LBase) / LBase * 100;
    var LText := FormatFloat('+0.00;-0.00', LChange) + '%';
    if Abs(LChange) >= 0.005 then
    begin
      ACanvas.SetFont(FColors.FontName, FFontSize);
      var LSize := ACanvas.MeasureText(LText);
      var LHalf := LSize.Height / 2;
      var LBelow := LY + LHalf + 2;
      var LAbove := LY - LHalf - 2 - LSize.Height;
      var LTop := if LChange >= 0 then LBelow else LAbove;
      if (LTop <= LMap.Plot.Top) or (LTop + LSize.Height >= LMap.Plot.Bottom) then
      begin
        LTop := if LChange >= 0 then LAbove else LBelow;
      end;

      if (LTop > LMap.Plot.Top) and (LTop + LSize.Height < LMap.Plot.Bottom) then
      begin
        var LInk := LineInk(if LChange >= 0 then FColors.UpColor else FColors.DownColor);
        var LBox := TRectF.Create(LMap.Plot.Right + 1, LTop, Max(AArea.Right - 1, LMap.Plot.Right + LSize.Width + 9),
          LTop + LSize.Height);
        ACanvas.FillRect(LBox, Ink(FColors.Background));
        ACanvas.StrokeRect(LBox, LInk, 1);
        ACanvas.DrawText(LText, LBox.Left + 4, LBox.Top, LInk);
      end;
    end;
  end;
end;

function TStockScene.LastBase: Double;
begin
  Result := NaN;
  var LLast := FShown.Count - 1;
  if LLast < 1 then
  begin
    Exit;
  end;

  // 하루 안의 봉이면 오늘의 첫 봉 앞까지 거슬러 간다
  var LBefore := LLast - 1;
  var LToday: TStockTodayBar;
  if TodayBar(LToday) then
  begin
    LBefore := LToday.FirstIndex - 1;
  end;

  if LBefore >= 0 then
  begin
    Result := FShown[LBefore].Close;

    // 장의 시간이 정해져 있으면 앞 날의 장중 마지막 종가(시간외의 종가가 아니다)
    if FSession.IsOn and (LBefore < LLast - 1) then
    begin
      var LDay := DayOf(LBefore);
      for var I := LBefore downto 0 do
      begin
        if DayOf(I) <> LDay then
        begin
          Break;
        end;

        if FSession.Holds(FShown[I].Time) then
        begin
          Result := FShown[I].Close;
          Break;
        end;
      end;
    end;
  end;
end;

{$REGION '다시 보기'}
procedure TStockScene.SetReplay(ACount: Integer; AJumps: Boolean);
begin
  Refresh;
  // 처음 시작할 때의 폭과, 다시 보는 동안 사용자가 바꾼 폭을 기억한다: 봉이 적을 때 좁아진 것은 봉이 늘면 되찾는다
  if (FReplayCount = 0) or (Abs(FVisible - FReplaySet) > 0.01) then
  begin
    FReplaySpan := FVisible;
  end;

  var LFollows := AJumps or (FFirst + FVisible > FShown.Count - 0.5);
  FReplayCount := EnsureRange(ACount, 0, FBars.Count);
  FIsStale := True;
  Refresh;
  if FReplayCount = 0 then
  begin
    // 그동안 지표가 달랐다: 지금의 봉으로 다시 잡는다
    for var LAlert in FAlerts do
    begin
      LAlert.IsBased := False;
    end;

    BaseAlerts;
  end;

  if LFollows then
  begin
    FVisible := EnsureRange(FReplaySpan, FEWEST_BARS, Max(FEWEST_BARS, FShown.Count + ROOM_AFTER));
    FFirst := FShown.Count + ROOM_AFTER - FVisible - 0.5;
    KeepInside;
  end;

  FReplaySet := FVisible;
end;

{ 다시 보는 중이라 아직 없는 시각인지 }
function TStockScene.IsLater(ATime: Int64): Boolean;
begin
  Result := (FReplayCount > 0) and (FReplayCount < FBars.Count) and (ATime >= FBars[FReplayCount].Time);
end;

{ 가격 영역의 오른쪽 아래(위에는 지표의 이름이 있다): 다시 보는 중이라는 것과 어디까지 왔는지. 지금의 시세로 잘못 읽지 않게 늘 보인다 }
procedure TStockScene.PaintReplay(const ACanvas: TCanvasBase);
begin
  if (FReplayCount = 0) or (Length(FPanes) = 0) then
  begin
    Exit;
  end;

  var LText := Format('%s %d / %d', [SStockReplay, FReplayCount, FBars.Count]);
  ACanvas.SetFont(FColors.FontName, FFontSize);
  var LSize := ACanvas.MeasureText(LText);
  var LPlot := FPanes[0].Map.Plot;
  var LBox := TRectF.Create(LPlot.Right - LSize.Width - 18, LPlot.Bottom - LSize.Height - 12, LPlot.Right - 6,
    LPlot.Bottom - 6);
  ACanvas.FillRect(LBox, Ink(FColors.TextColor, 0.85));
  ACanvas.DrawText(LText, LBox.Left + 6, LBox.Top + 3, Ink(FColors.Background));
end;
{$ENDREGION}

{$REGION '미니맵'}
function TStockScene.MinimapX(ABar: Double): Single;
begin
  Result := FMinimap.Left + (ABar + 0.5) / Max(1, FShown.Count) * FMinimap.Width;
end;

function TStockScene.MinimapBar(AX: Single): Double;
begin
  Result := if FMinimap.Width > 0 then (AX - FMinimap.Left) / FMinimap.Width * FShown.Count - 0.5 else 0;
end;

function TStockScene.MinimapAt(AX, AY: Single): TStockMinimapPart;
const
  REACH = 6;
begin
  var LLeft := Max(FMinimap.Left, MinimapX(FFirst));
  var LRight := Min(FMinimap.Right, MinimapX(FFirst + FVisible));
  // 끝을 잡을 자리는 테두리 밖으로도 조금 나간다
  if FMinimap.IsEmpty or (AY < FMinimap.Top) or (AY > FMinimap.Bottom) or (AX < FMinimap.Left - REACH) or
    (AX > FMinimap.Right + REACH) then
  begin
    Exit(smpNone);
  end;

  // 범위가 좁으면 가운데도 잡을 수 있게 끝의 몫을 줄인다
  var LReach := Min(REACH, (LRight - LLeft) / 4);
  if (AX >= LLeft + LReach) and (AX <= LRight - LReach) then
  begin
    Exit(smpInside);
  end;

  if Abs(AX - LLeft) <= REACH then
  begin
    Exit(smpLeft);
  end;

  Result := if Abs(AX - LRight) <= REACH then smpRight else smpElsewhere;
end;

procedure TStockScene.SetView(AFirst, ACount: Double);
begin
  Refresh;
  FFirst := AFirst;
  FVisible := ACount;
  KeepInside;
end;

{ 전체 기간의 종가를 가로 px 마다 하나씩, 보이는 범위에는 창을 }
procedure TStockScene.PaintMinimap(const ACanvas: TCanvasBase; ATop: Single);
begin
  if Length(FPanes) = 0 then
  begin
    Exit;
  end;

  var LPlot := FPanes[0].Map.Plot;
  FMinimap := TRectF.Create(LPlot.Left, ATop, LPlot.Right, ATop + MINIMAP_HEIGHT);
  var LLow := MaxDouble;
  var LHigh := -MaxDouble;
  for var I := 0 to FShown.Count - 1 do
  begin
    var LClose := FShown[I].Close;
    LLow := Min(LLow, LClose);
    LHigh := Max(LHigh, LClose);
  end;

  var LSpan := if LHigh > LLow then LHigh - LLow else 1;
  var LPoints: TArray<TPointF> := nil;
  SetLength(LPoints, Min(FShown.Count, Ceil(FMinimap.Width) + 2));
  var LCount := 0;
  for var I := 0 to FShown.Count - 1 do
  begin
    var LPoint := TPointF.Create(MinimapX(I), FMinimap.Bottom - 3 - (FShown[I].Close - LLow) / LSpan * (FMinimap.Height - 6));
    // 같은 px 에 든 봉은 뒤의 것이 갈음한다
    if (LCount > 0) and ((Floor(LPoint.X) = Floor(LPoints[LCount - 1].X)) or (LCount = Length(LPoints))) then
    begin
      LPoints[LCount - 1] := LPoint;
    end
    else
    begin
      LPoints[LCount] := LPoint;
      Inc(LCount);
    end;
  end;

  ACanvas.PushClip(FMinimap);
  try
    ACanvas.BeginPath;
    ACanvas.MoveTo(LPoints[0].X, FMinimap.Bottom);
    for var I := 0 to LCount - 1 do
    begin
      ACanvas.LineTo(LPoints[I].X, LPoints[I].Y);
    end;

    ACanvas.LineTo(LPoints[LCount - 1].X, FMinimap.Bottom);
    ACanvas.ClosePath;
    ACanvas.FillPath(Ink(FColors.TextColor, 0.12));

    ACanvas.BeginPath;
    ACanvas.MoveTo(LPoints[0].X, LPoints[0].Y);
    for var I := 1 to LCount - 1 do
    begin
      ACanvas.LineTo(LPoints[I].X, LPoints[I].Y);
    end;

    ACanvas.StrokePath(Ink(FColors.TextColor, 0.6), 1);

    var LInk := LineInk(TStockMAPalette.ForTheme(FColors).ColorAt(5));
    var LWindow := TRectF.Create(Max(FMinimap.Left, MinimapX(FFirst)), FMinimap.Top, Min(FMinimap.Right, MinimapX(FFirst + FVisible)),
      FMinimap.Bottom);
    // 봉이 아주 많아도 잡을 만한 폭은 보인다
    LWindow.Right := Max(LWindow.Right, LWindow.Left + 2);
    ACanvas.FillRect(LWindow, LInk.WithAlphaF(0.16));
    for var LEdge in [LWindow.Left + 1, LWindow.Right - 1] do
    begin
      ACanvas.FillRect(TRectF.Create(LEdge - 1, LWindow.Top, LEdge + 1, LWindow.Bottom), LInk.WithAlphaF(0.8));
    end;
  finally
    ACanvas.PopClip;
  end;

  ACanvas.StrokeRect(FMinimap, Ink(FColors.GridColor), 1);
end;
{$ENDREGION}

procedure TStockScene.SetLongerBars(const AValue: string);
begin
  FLongerPeriods := TStockPeriod.ParseList(AValue);
  FLongerBars := AValue;
end;

{ 더 긴 기간의 봉: 그 기간이 덮는 봉들의 폭만큼 넓은 봉을 뒤에 옅게. 몸통이 가장 긴 것부터 그려 짧은 것이 위에 온다 }
procedure TStockScene.PaintLongerBars(const ACanvas: TCanvasBase);
begin
  if (FLongerPeriods = nil) or (Length(FPanes) = 0) or (FPanes[0].Id <> PRICE_PANE) or (FShown.Count = 0) or
    (FKind in STOCK_TIMELESS_KINDS) then
  begin
    Exit;
  end;

  var LMap := FPanes[0].Map;
  var LFrom := Max(0, Floor(FFirst) - 1);
  var LTo := Min(FShown.Count - 1, Ceil(FFirst + FVisible) + 1);
  var LSession := if FIsIntraday then FSession else TStockSession.None;
  ACanvas.PushClip(BarsPlot(LMap.Plot));
  try
    for var LAt := High(FLongerPeriods) downto 0 do
    begin
      var LPeriod := FLongerPeriods[LAt];
      var LIndex := LFrom;
      if LIndex > LTo then
      begin
        Break;
      end;

      // 왼쪽 끝에 걸친 봉은 보이지 않는 데서 시작한다
      var LKey := TStockPeriods.StartOf(FShown[LIndex].Time, LPeriod.Frame, LPeriod.Count, LSession);
      while (LIndex > 0) and (TStockPeriods.StartOf(FShown[LIndex - 1].Time, LPeriod.Frame, LPeriod.Count, LSession) = LKey) do
      begin
        Dec(LIndex);
      end;

      while LIndex <= LTo do
      begin
        LKey := TStockPeriods.StartOf(FShown[LIndex].Time, LPeriod.Frame, LPeriod.Count, LSession);
        var LStart := LIndex;
        var LBar := FShown[LIndex];
        Inc(LIndex);
        while (LIndex < FShown.Count) and (TStockPeriods.StartOf(FShown[LIndex].Time, LPeriod.Frame, LPeriod.Count, LSession) = LKey) do
        begin
          LBar.High := Max(LBar.High, FShown[LIndex].High);
          LBar.Low := Min(LBar.Low, FShown[LIndex].Low);
          LBar.Close := FShown[LIndex].Close;
          Inc(LIndex);
        end;

        // 봉 하나뿐이면 앞의 봉과 같은 그림이다
        if LIndex - LStart < 2 then
        begin
          Continue;
        end;

        var LInk := LineInk(if LBar.Close >= LBar.Open then FColors.UpColor else FColors.DownColor);
        var LBody := TRectF.Create(LMap.X(LStart) - LMap.Pitch / 2 + 0.5, LMap.Y(Max(LBar.Open, LBar.Close)),
          LMap.X(LIndex - 1) + LMap.Pitch / 2 - 0.5, LMap.Y(Min(LBar.Open, LBar.Close)));
        if LBody.Height < 1 then
        begin
          LBody.Bottom := LBody.Top + 1;
        end;

        var LMiddle := (LBody.Left + LBody.Right) / 2;
        var LWick := EnsureRange(LBody.Width / 12, 1, 4) / 2;
        ACanvas.FillRect(TRectF.Create(LMiddle - LWick, LMap.Y(LBar.High), LMiddle + LWick, LBody.Top), LInk.WithAlphaF(0.35));
        ACanvas.FillRect(TRectF.Create(LMiddle - LWick, LBody.Bottom, LMiddle + LWick, LMap.Y(LBar.Low)), LInk.WithAlphaF(0.35));
        ACanvas.FillRect(LBody, LInk.WithAlphaF(0.13));
        ACanvas.StrokeRect(LBody, LInk.WithAlphaF(0.45), 1);
      end;
    end;
  finally
    ACanvas.PopClip;
  end;
end;

procedure TStockScene.SetSession(const AValue: TStockSession);
begin
  FSession := AValue;
  FIsStale := True;
end;

{ 봉이 드는 거래일(yyyymmdd) }
function TStockScene.DayOf(AIndex: Integer): Integer;
begin
  var LTime := FShown[AIndex].Time;
  Result := if FIsIntraday then FSession.DayOf(LTime) else LTime div 1000000;
end;

procedure TStockScene.PaintSession(const ACanvas: TCanvasBase);
begin
  if not FSession.IsOn or not (FShowSessionShade or FShowSessionPrices) or (Length(FPanes) = 0) or (FShown.Count = 0) or
    (FKind in STOCK_TIMELESS_KINDS) then
  begin
    Exit;
  end;

  var LMap := FPanes[0].Map;
  var LFrom := Max(0, Floor(FFirst) - 1);
  var LTo := Min(FShown.Count - 1, Ceil(FFirst + FVisible) + 1);
  var LHalf := LMap.Pitch / 2;

  // 장 밖: 이어진 봉들을 한 띠로
  if FShowSessionShade then
  begin
    var LInk := Ink(FColors.TextColor, 0.07);
    var LStart := -1;
    for var I := LFrom to LTo + 1 do
    begin
      var LIsOut := (I <= LTo) and FIsIntraday and not FSession.Holds(FShown[I].Time);
      if LIsOut and (LStart < 0) then
      begin
        LStart := I;
      end
      else if not LIsOut and (LStart >= 0) then
      begin
        for var LPane in FPanes do
        begin
          var LPlot := BarsPlot(LPane.Map.Plot);
          var LLeft := Max(LPlot.Left, LMap.X(LStart) - LHalf);
          var LRight := Min(LPlot.Right, LMap.X(I - 1) + LHalf);
          if LRight > LLeft then
          begin
            ACanvas.FillRect(TRectF.Create(LLeft, LPlot.Top, LRight, LPlot.Bottom), LInk);
          end;
        end;

        LStart := -1;
      end;
    end;
  end;

  if not FShowSessionPrices or (FPanes[0].Id <> PRICE_PANE) then
  begin
    Exit;
  end;

  // 날마다: 장의 첫 봉과 마지막 봉, 그날의 마지막 봉
  var LInkLine := Ink(FColors.TextColor, 0.55);
  var LPlot := BarsPlot(LMap.Plot);
  ACanvas.PushClip(LPlot);
  try
    ACanvas.SetFont(FColors.FontName, FFontSize - 1);
    var LIndex := LTo;
    var LIsLatest := True;
    while LIndex >= LFrom do
    begin
      var LDay := DayOf(LIndex);
      var LDayLast := LIndex;
      while (LDayLast < FShown.Count - 1) and (DayOf(LDayLast + 1) = LDay) do
      begin
        Inc(LDayLast);
      end;

      var LDayFirst := LIndex;
      while (LDayFirst > 0) and (DayOf(LDayFirst - 1) = LDay) do
      begin
        Dec(LDayFirst);
      end;

      var LOpenAt := -1;
      var LCloseAt := -1;
      for var I := LDayFirst to LDayLast do
      begin
        if FIsIntraday and FSession.Holds(FShown[I].Time) then
        begin
          if LOpenAt < 0 then
          begin
            LOpenAt := I;
          end;

          LCloseAt := I;
        end;
      end;

      // 종가는 장이 끝난 날에만: 뒤에 장 밖의 봉이나 다음 날의 봉이 있다
      var LIsClosed := (LCloseAt >= 0) and (LCloseAt < FShown.Count - 1);
      if LOpenAt >= 0 then
      begin
        var LLeft := Max(LPlot.Left, LMap.X(LOpenAt));
        var LRight := Min(LPlot.Right, LMap.X(LDayLast));
        if LRight - LLeft >= 4 then
        begin
          for var LIsClose := False to LIsClosed do
          begin
            var LPrice := if LIsClose then FShown[LCloseAt].Close else FShown[LOpenAt].Open;
            var LY := Round(LMap.Y(LPrice)) + 0.5;
            if (LY < LPlot.Top) or (LY > LPlot.Bottom) then
            begin
              Continue;
            end;

            ACanvas.BeginPath;
            ACanvas.MoveTo(LLeft, LY);
            ACanvas.LineTo(LRight, LY);
            ACanvas.StrokePathDashed(LInkLine, 1, LIsClose);
            if LIsLatest then
            begin
              // 이름은 선이 시작하는 자리에: 둘 가운데 값이 높은 쪽은 선 위, 낮은 쪽은 선 아래(서로 엇갈리지 않게)
              var LText := (if LIsClose then SStockSessionClose else SStockSessionOpen) + ' ' + FormatFloat(MaskOf, LPrice);
              var LSize := ACanvas.MeasureText(LText);
              var LTextLeft := Max(LPlot.Left + 2, Min(LLeft + 2, LPlot.Right - LSize.Width - 4));
              var LOther := if LIsClose then FShown[LOpenAt].Open else FShown[LCloseAt].Close;
              var LIsAbove := if LIsClosed then (LPrice > LOther) or ((LPrice = LOther) and not LIsClose) else True;
              var LTextTop := if LIsAbove then LY - LSize.Height - 1 else LY + 1;
              ACanvas.DrawText(LText, LTextLeft, LTextTop, Ink(FColors.TextColor, 0.8));
            end;
          end;
        end;

        LIsLatest := False;
      end;

      LIndex := LDayFirst - 1;
    end;
  finally
    ACanvas.PopClip;
  end;
end;

function TStockScene.BarUnderCross: Integer;
begin
  Result := -1;
  if not FCross.IsOn or (FShown.Count = 0) or (PaneAt(FCross.X, FCross.Y) <> 0) or
    (FPanes[0].Id <> PRICE_PANE) then
  begin
    Exit;
  end;

  var LMap := FPanes[0].Map;
  var LIndex := Round(LMap.BarAt(FCross.X));
  if (LIndex < 0) or (LIndex >= FShown.Count) or (FCross.X > BarsRight) then
  begin
    Exit;
  end;

  var LBar := BarAt(LIndex);
  if (FCross.Y >= LMap.Y(LBar.High) - 4) and (FCross.Y <= LMap.Y(LBar.Low) + 4) then
  begin
    Result := LIndex;
  end;
end;

procedure TStockScene.PaintBarTip(const ACanvas: TCanvasBase);
const
  PAD = 8;
  LINE = 17;
  GAP = 18;
  AWAY = 14;
begin
  var LIndex := BarUnderCross;
  if not FShowBarTip or (LIndex < 0) then
  begin
    Exit;
  end;

  var LBar := BarAt(LIndex);
  var LMask := MaskOf;
  var LNames: TArray<string> := [SStockTipOpen, SStockTipHigh, SStockTipLow, SStockTipClose];
  var LValues: TArray<string> := [FormatFloat(LMask, LBar.Open), FormatFloat(LMask, LBar.High), FormatFloat(LMask, LBar.Low),
    FormatFloat(LMask, LBar.Close)];
  var LChange := NaN;
  if (LIndex > 0) and (FShown[LIndex - 1].Close > 0) then
  begin
    LChange := (LBar.Close - FShown[LIndex - 1].Close) / FShown[LIndex - 1].Close * 100;
    LNames := LNames + [SStockTipChange];
    LValues := LValues + [FormatFloat('+0.00;-0.00;0.00', LChange) + '%'];
  end;

  if FShown[LIndex].Volume > 0 then
  begin
    LNames := LNames + [SStockVolume];
    LValues := LValues + [FormatFloat('#,##0.##', FShown[LIndex].Volume)];
  end;

  var LTime := FShown[LIndex].Time;
  var LHead := FormatDateTime(if LTime mod 1000000 = 0 then 'yyyy/mm/dd' else 'yyyy/mm/dd hh:nn', StockDate(LTime));
  ACanvas.SetFont(FColors.FontName, FFontSize);
  var LNameWidth: Single := 0;
  var LValueWidth: Single := 0;
  for var I := 0 to High(LNames) do
  begin
    LNameWidth := Max(LNameWidth, ACanvas.MeasureText(LNames[I]).Width);
    LValueWidth := Max(LValueWidth, ACanvas.MeasureText(LValues[I]).Width);
  end;

  var LWidth := Max(ACanvas.MeasureText(LHead).Width, LNameWidth + GAP + LValueWidth) + PAD * 2;
  var LHeight := PAD * 2 + LINE * (Length(LNames) + 1);

  // 십자선의 오른쪽 아래에. 넘치면 반대쪽으로 뒤집고 영역 안에 가둔다
  var LPlot := FPanes[0].Map.Plot;
  if (LWidth > LPlot.Width) or (LHeight > LPlot.Height) then
  begin
    Exit;
  end;

  var LLeft := FCross.X + AWAY;
  var LTop := FCross.Y + AWAY;
  if LLeft + LWidth > LPlot.Right then
  begin
    LLeft := FCross.X - AWAY - LWidth;
  end;

  if LTop + LHeight > LPlot.Bottom then
  begin
    LTop := FCross.Y - AWAY - LHeight;
  end;

  LLeft := EnsureRange(LLeft, LPlot.Left, LPlot.Right - LWidth);
  LTop := EnsureRange(LTop, LPlot.Top, LPlot.Bottom - LHeight);
  var LBox := TRectF.Create(Round(LLeft) + 0.5, Round(LTop) + 0.5, Round(LLeft) + 0.5 + LWidth, Round(LTop) + 0.5 + LHeight);
  ACanvas.FillRect(LBox, Ink(FColors.Background, 0.95));
  ACanvas.StrokeRect(LBox, Ink(FColors.CrosshairColor), 1);
  var LText := Ink(FColors.TextColor);
  var LSize := ACanvas.MeasureText(LHead);
  var LAt := LBox.Top + PAD;
  ACanvas.DrawText(LHead, LBox.Left + PAD, LAt + (LINE - LSize.Height) / 2, LText);
  for var I := 0 to High(LNames) do
  begin
    LAt := LAt + LINE;
    var LInk := LText;
    if (LNames[I] = SStockTipChange) and (Abs(LChange) >= 0.005) then
    begin
      LInk := LineInk(if LChange > 0 then FColors.UpColor else FColors.DownColor);
    end;

    ACanvas.DrawText(LNames[I], LBox.Left + PAD, LAt + (LINE - LSize.Height) / 2, LText);
    ACanvas.DrawText(LValues[I], LBox.Right - PAD - ACanvas.MeasureText(LValues[I]).Width, LAt + (LINE - LSize.Height) / 2, LInk);
  end;
end;

function StockProfile(ABars: TStockBars; AFrom, ATo, ARows: Integer; out ALow, AHigh: Double): TArray<Double>;
begin
  Result := nil;
  ALow := Infinity;
  AHigh := NegInfinity;
  AFrom := Max(0, AFrom);
  ATo := Min(ABars.Count - 1, ATo);
  for var I := AFrom to ATo do
  begin
    ALow := Min(ALow, ABars[I].Low);
    AHigh := Max(AHigh, ABars[I].High);
  end;

  if (ARows < 1) or not (AHigh > ALow) then
  begin
    Exit;
  end;

  SetLength(Result, ARows);
  var LStep := (AHigh - ALow) / ARows;
  for var I := AFrom to ATo do
  begin
    var LBar := ABars[I];
    if not (LBar.Volume > 0) then
    begin
      Continue;
    end;

    var LFirst := EnsureRange(Floor((LBar.Low - ALow) / LStep), 0, ARows - 1);
    var LLast := EnsureRange(Floor((LBar.High - ALow) / LStep), 0, ARows - 1);
    if not (LBar.High > LBar.Low) then
    begin
      Result[LFirst] := Result[LFirst] + LBar.Volume;
      Continue;
    end;

    for var LRow := LFirst to LLast do
    begin
      var LShared := Min(LBar.High, ALow + (LRow + 1) * LStep) - Max(LBar.Low, ALow + LRow * LStep);
      if LShared > 0 then
      begin
        Result[LRow] := Result[LRow] + LBar.Volume * LShared / (LBar.High - LBar.Low);
      end;
    end;
  end;
end;

procedure TStockScene.AddMark(ATime: Int64; AKind: TStockMarkKind; const AText: string; APrice: Double);
begin
  var LMark: TStockMark;
  LMark.Time := ATime;
  LMark.Kind := AKind;
  LMark.Text := AText;
  LMark.Price := APrice;
  FMarks := FMarks + [LMark];
  FIsStale := True;
end;

procedure TStockScene.ClearMarks;
begin
  FMarks := nil;
  FIsStale := True;
end;

procedure TStockScene.AddPriceLine(APrice: Double; const AText: string; AColor: TColor);
begin
  var LLine: TStockPriceLine;
  LLine.Price := APrice;
  LLine.Text := AText;
  LLine.Color := AColor;
  FPriceLines := FPriceLines + [LLine];
  FIsStale := True;
end;

procedure TStockScene.ClearPriceLines;
begin
  FPriceLines := nil;
  FIsStale := True;
end;

function TStockScene.PriceLineAt(AX, AY: Single): Integer;
const
  REACH = 4;
begin
  Result := -1;
  if (Length(FPanes) = 0) or not FPanes[0].Map.Plot.Contains(TPointF.Create(AX, AY)) then
  begin
    Exit;
  end;

  var LNearest: Single := REACH;
  for var I := High(FPriceLines) downto 0 do
  begin
    if IsNan(FPriceLines[I].Price) then
    begin
      Continue;
    end;

    var LAway := Abs(FPanes[0].Map.Y(FPriceLines[I].Price) - AY);
    if LAway < LNearest then
    begin
      LNearest := LAway;
      Result := I;
    end;
  end;
end;

procedure TStockScene.MovePriceLine(AIndex: Integer; APrice: Double);
begin
  if (AIndex >= 0) and (AIndex <= High(FPriceLines)) and not IsNan(APrice) then
  begin
    FPriceLines[AIndex].Price := APrice;
    FIsStale := True;
  end;
end;

procedure TStockScene.RemovePriceLine(AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex <= High(FPriceLines)) then
  begin
    Delete(FPriceLines, AIndex, 1);
    FIsStale := True;
  end;
end;

procedure TStockScene.AddCompare(const AName: string; const ABars: TStockBarArray; AColor: TColor);
begin
  var LCompare: TStockCompare;
  LCompare.Name := AName;
  LCompare.Bars := ABars;
  LCompare.Color := AColor;
  LCompare.Closes := nil;
  FCompares := FCompares + [LCompare];
  FIsStale := True;
end;

procedure TStockScene.ClearCompares;
begin
  FCompares := nil;
  FIsStale := True;
end;

{ 그리는 봉마다 그 봉이 끝나기 전의 마지막 종가: 봉의 시각은 그 기간의 처음이므로 다음 봉의 시각 앞까지다 }
procedure TStockScene.AlignCompares;
begin
  for var K := 0 to High(FCompares) do
  begin
    var LCloses: TArray<Double>;
    SetLength(LCloses, FShown.Count);
    var LNext := 0;
    var LLast: Double := NaN;
    for var I := 0 to FShown.Count - 1 do
    begin
      var LUntil: Int64 := if I < FShown.Count - 1 then FShown[I + 1].Time else High(Int64);
      // 다시 보는 중이면 다음 봉부터는 아직 없는 값이다
      if (I = FShown.Count - 1) and (FReplayCount > 0) and (FReplayCount < FBars.Count) then
      begin
        LUntil := FBars[FReplayCount].Time;
      end;

      while (LNext <= High(FCompares[K].Bars)) and (FCompares[K].Bars[LNext].Time < LUntil) do
      begin
        LLast := FCompares[K].Bars[LNext].Close;
        Inc(LNext);
      end;

      LCloses[I] := LLast;
    end;

    FCompares[K].Closes := LCloses;
  end;
end;

{ 두 종목의 값을 맞추는 봉: 보이는 봉 가운데 둘 다 값이 있는 첫 봉. 없으면 -1 }
function TStockScene.CompareBase(const ACompare: TStockCompare): Integer;
begin
  for var I := Max(0, Floor(FFirst)) to Min(FShown.Count, Length(ACompare.Closes)) - 1 do
  begin
    if IsNumber(ACompare.Closes[I]) and (ACompare.Closes[I] <> 0) and (FShown[I].Close <> 0) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TStockScene.CompareValue(ACompare, AIndex: Integer): Double;
begin
  Result := NaN;
  if (ACompare < 0) or (ACompare > High(FCompares)) or (AIndex < 0) or (AIndex > High(FCompares[ACompare].Closes)) then
  begin
    Exit;
  end;

  var LBase := CompareBase(FCompares[ACompare]);
  if (LBase >= 0) and IsNumber(FCompares[ACompare].Closes[AIndex]) then
  begin
    Result := FShown[LBase].Close * FCompares[ACompare].Closes[AIndex] / FCompares[ACompare].Closes[LBase];
  end;
end;

function TStockScene.CompareChange(ACompare, AIndex: Integer): Double;
begin
  Result := NaN;
  if (ACompare < 0) or (ACompare > High(FCompares)) or (AIndex < 0) or (AIndex > High(FCompares[ACompare].Closes)) then
  begin
    Exit;
  end;

  var LBase := CompareBase(FCompares[ACompare]);
  if (LBase >= 0) and IsNumber(FCompares[ACompare].Closes[AIndex]) then
  begin
    Result := (FCompares[ACompare].Closes[AIndex] / FCompares[ACompare].Closes[LBase] - 1) * 100;
  end;
end;

function TStockScene.CompareColor(AIndex: Integer): TColor;
const
  // 오르내림의 빨강·파랑과 헷갈리지 않는 색
  USUAL: array[0..3] of TColor = (TColor($00A06A00), TColor($00009C6B), TColor($00B0508C), TColor($00008CC8));
begin
  Result := FCompares[AIndex].Color;
  if Result = clNone then
  begin
    Result := USUAL[AIndex mod Length(USUAL)];
  end;
end;

procedure TStockScene.PaintCompares(const ACanvas: TCanvasBase; const AMap: TStockMap);
begin
  var LFrom := Max(0, Floor(FFirst) - 1);
  for var K := 0 to High(FCompares) do
  begin
    var LBase := CompareBase(FCompares[K]);
    if LBase < 0 then
    begin
      Continue;
    end;

    var LCloses := FCompares[K].Closes;
    var LScale := FShown[LBase].Close / LCloses[LBase];
    var LTo := Min(High(LCloses), Ceil(FFirst + FVisible) + 1);
    var LIsOpen := False;
    ACanvas.BeginPath;
    for var I := LFrom to LTo do
    begin
      if not IsNumber(LCloses[I]) then
      begin
        Continue;
      end;

      if LIsOpen then
      begin
        ACanvas.LineTo(AMap.X(I), AMap.Y(LCloses[I] * LScale));
      end
      else
      begin
        ACanvas.MoveTo(AMap.X(I), AMap.Y(LCloses[I] * LScale));
        LIsOpen := True;
      end;
    end;

    if LIsOpen then
    begin
      ACanvas.StrokePath(LineInk(CompareColor(K)), 1.5);
    end;
  end;
end;

{ 매물대: 봉 뒤에, 가격 영역의 왼쪽 삼분의 일까지 }
procedure TStockScene.PaintProfile(const ACanvas: TCanvasBase; const AMap: TStockMap);
begin
  var LLow, LHigh: Double;
  var LRows := StockProfile(FShown, Max(0, Floor(FFirst)), Min(FShown.Count - 1, Ceil(FFirst + FVisible)),
    EnsureRange(FProfileRows, 2, 200), LLow, LHigh);
  var LMost := MaxValue(LRows + [0]);
  if not (LMost > 0) then
  begin
    Exit;
  end;

  var LStep := (LHigh - LLow) / Length(LRows);
  for var I := 0 to High(LRows) do
  begin
    var LTop := AMap.Y(LLow + (I + 1) * LStep);
    var LBottom := AMap.Y(LLow + I * LStep);
    var LWidth := AMap.Plot.Width * 0.33 * LRows[I] / LMost;
    if LWidth < 0.5 then
    begin
      Continue;
    end;

    // 거래가 가장 많은 구간은 짙게
    ACanvas.FillRect(TRectF.Create(AMap.Plot.Left, LTop + 0.5, AMap.Plot.Left + LWidth, Max(LTop + 1, LBottom - 0.5)),
      Ink(FColors.TextColor, if LRows[I] = LMost then 0.3 else 0.13));
  end;
end;

{ 보이는 봉의 최고가와 최저가: 봉 옆에 값과, 거기서 마지막 종가까지의 등락 }
procedure TStockScene.PaintExtremes(const ACanvas: TCanvasBase; const AMap: TStockMap);
begin
  var LFrom := Max(0, Ceil(FFirst));
  var LTo := Min(FShown.Count - 1, Floor(FFirst + FVisible));
  if LTo < LFrom then
  begin
    Exit;
  end;

  var LHighest := LFrom;
  var LLowest := LFrom;
  for var I := LFrom + 1 to LTo do
  begin
    if BarAt(I).High > BarAt(LHighest).High then
    begin
      LHighest := I;
    end;

    if BarAt(I).Low < BarAt(LLowest).Low then
    begin
      LLowest := I;
    end;
  end;

  var LClose := BarAt(FShown.Count - 1).Close;
  var LRight := BarsRight;
  ACanvas.SetFont(FColors.FontName, FFontSize);
  var LPut :=
    procedure(AIndex: Integer; AValue: Double; const AName: string; AColor: TColor)
    begin
      var LText := AName + ' ' + FormatFloat(MaskOf, AValue);
      if AValue > 0 then
      begin
        LText := LText + Format(' (%s%%)', [FormatFloat('+0.00;-0.00;0.00', (LClose / AValue - 1) * 100)]);
      end;

      var LSize := ACanvas.MeasureText(LText);
      var LX := AMap.X(AIndex);
      var LY := AMap.Y(AValue);
      // 글은 봉의 오른쪽에, 자리가 없으면 왼쪽에, 값의 높이에 맞춰: 봉 위아래는 표시(AddMark)의 자리다
      var LIsLeft := LX + 14 + LSize.Width > LRight;
      var LTextX := if LIsLeft then LX - 14 - LSize.Width else LX + 14;
      var LTextY := EnsureRange(LY - LSize.Height / 2, AMap.Plot.Top, AMap.Plot.Bottom - LSize.Height);
      var LInk := LineInk(AColor);
      ACanvas.DrawLine(LX, LY, if LIsLeft then LX - 11 else LX + 11, LTextY + LSize.Height / 2, LInk, 1);
      ACanvas.DrawText(LText, LTextX, LTextY, LInk);
    end;

  LPut(LHighest, BarAt(LHighest).High, SStockHighest, FColors.ExtremeHighColor);
  LPut(LLowest, BarAt(LLowest).Low, SStockLowest, FColors.ExtremeLowColor);
end;

{ 봉에 붙인 표시: 산 자리는 아래에서 위로, 판 자리는 위에서 아래로 가리키는 세모, 메모는 고가 위의 점 }
procedure TStockScene.PaintMarks(const ACanvas: TCanvasBase; const AMap: TStockMap);
begin
  if FShown.Count = 0 then
  begin
    Exit;
  end;

  ACanvas.SetFont(FColors.FontName, FFontSize);
  for var LMark in FMarks do
  begin
    if IsLater(LMark.Time) then
    begin
      Continue;
    end;

    var LPoint := Default(TStockPoint);
    LPoint.Time := LMark.Time;
    var LIndex := Round(AMap.BarOf(LPoint));
    if (LIndex < 0) or (LIndex >= FShown.Count) or (LIndex < Floor(FFirst)) or (LIndex > Ceil(FFirst + FVisible)) then
    begin
      Continue;
    end;

    var LBar := BarAt(LIndex);
    var LIsBelow := LMark.Kind = smkBuy;
    var LValue := LMark.Price;
    if IsNan(LValue) then
    begin
      LValue := if LIsBelow then LBar.Low else LBar.High;
    end;

    var LX := AMap.X(LIndex);
    var LTip := AMap.Y(LValue) + (if LIsBelow then 3 else -3);
    var LAway: Single := if LIsBelow then 9 else -9;
    var LInk := LineInk(if LMark.Kind = smkBuy then FColors.UpColor else if LMark.Kind = smkSell then FColors.DownColor
      else FColors.TextColor);
    if LMark.Kind = smkNote then
    begin
      ACanvas.FillCircle(LX, LTip + LAway / 2, 3.5, LInk);
    end
    else
    begin
      ACanvas.BeginPath;
      ACanvas.MoveTo(LX, LTip);
      ACanvas.LineTo(LX - 5, LTip + LAway);
      ACanvas.LineTo(LX + 5, LTip + LAway);
      ACanvas.ClosePath;
      ACanvas.FillPath(LInk);
    end;

    if LMark.Text <> '' then
    begin
      var LSize := ACanvas.MeasureText(LMark.Text);
      var LTextX := EnsureRange(LX - LSize.Width / 2, AMap.Plot.Left, Max(AMap.Plot.Left, AMap.Plot.Right - LSize.Width));
      ACanvas.DrawText(LMark.Text, LTextX, if LIsBelow then LTip + LAway + 1 else LTip + LAway - LSize.Height - 1, LInk);
    end;
  end;
end;

{ 값을 가로지르는 선: 끊긴 선, 왼쪽에 이름, 값축에 값 }
procedure TStockScene.PaintPriceLine(const ACanvas: TCanvasBase; const AArea: TRectF; APrice: Double; const AText: string;
  const AInk: TColorArgb);
begin
  var LMap := FPanes[0].Map;
  var LY := LMap.Y(APrice);
  if IsNan(APrice) or (LY < LMap.Plot.Top) or (LY > LMap.Plot.Bottom) then
  begin
    Exit;
  end;

  ACanvas.BeginPath;
  ACanvas.MoveTo(LMap.Plot.Left, LY);
  ACanvas.LineTo(LMap.Plot.Right, LY);
  ACanvas.StrokePathDashed(AInk, 1, False);
  if AText <> '' then
  begin
    ACanvas.SetFont(FColors.FontName, FFontSize);
    var LSize := ACanvas.MeasureText(AText);
    // 영역의 맨 윗줄은 시고저종의 자리다: 거기 걸리면 선 아래에 적는다
    var LTextY := if LY - LSize.Height - 1 >= LMap.Plot.Top + LSize.Height + 6 then LY - LSize.Height - 1 else LY + 1;
    ACanvas.DrawText(AText, LMap.Plot.Left + 6, LTextY, AInk);
  end;

  PaintTag(ACanvas, FormatFloat(MaskOf, APrice), LMap.Plot.Right, LY, False, AArea, AInk);
end;

procedure TStockScene.PaintPriceLines(const ACanvas: TCanvasBase; const AArea: TRectF);
begin
  if Length(FPanes) = 0 then
  begin
    Exit;
  end;

  if (FUpperLimit > 0) and (FReplayCount = 0) then
  begin
    PaintPriceLine(ACanvas, AArea, FUpperLimit, SStockUpperLimit, LineInk(FColors.UpColor));
  end;

  if (FLowerLimit > 0) and (FReplayCount = 0) then
  begin
    PaintPriceLine(ACanvas, AArea, FLowerLimit, SStockLowerLimit, LineInk(FColors.DownColor));
  end;

  for var LLine in FPriceLines do
  begin
    PaintPriceLine(ACanvas, AArea, LLine.Price, LLine.Text, LineInk(if LLine.Color = clNone then FColors.TextColor else LLine.Color));
  end;
end;

{$REGION '알림'}
function TStockScene.AddAlert(APrice: Double; AOp: TStockAlertOp; const AText: string): TStockAlert;
begin
  if not (AOp in [saoAbove, saoBelow]) or IsNan(APrice) or IsInfinite(APrice) or (APrice <= 0) then
  begin
    raise EArgumentException.Create('TStockScene.AddAlert: a price above 0, and saoAbove or saoBelow');
  end;

  Result := TStockAlert.Create;
  Result.Value := APrice;
  Result.Op := AOp;
  Result.Text := AText;
  FAlerts.Add(Result);
  RearmAlert(Result);
end;

function TStockScene.AddIndicatorAlert(const AIndicator, AOutput: string; AOp: TStockAlertOp; AValue: Double;
  const AOther, AText: string): TStockAlert;
begin
  var LDef: TStockIndicatorDef;
  if not FIndicators.TryGetDef(AIndicator, LDef) then
  begin
    raise EArgumentException.CreateFmt('TStockScene.AddIndicatorAlert: unknown indicator "%s"', [AIndicator]);
  end;

  // 차트에 있는 지표이면 값의 이름도 본다: 틀린 이름은 영영 울리지 않는다
  Refresh;
  var LValues: TArray<Double>;
  if SeriesOf(AIndicator, '', LValues) then
  begin
    for var LName in [AOutput, AOther] do
    begin
      if not SeriesOf(AIndicator, LName, LValues) then
      begin
        raise EArgumentException.CreateFmt('TStockScene.AddIndicatorAlert: %s has no output "%s"', [AIndicator, LName]);
      end;
    end;
  end;

  Result := TStockAlert.Create;
  Result.Indicator := AIndicator;
  Result.Output := AOutput;
  Result.Other := AOther;
  Result.Op := AOp;
  Result.Value := AValue;
  Result.Text := AText;
  FAlerts.Add(Result);
  BaseAlerts;
end;

procedure TStockScene.RearmAlert(AAlert: TStockAlert);
begin
  AAlert.Triggered := False;
  AAlert.ArmedBar := if FBars.Count > 0 then FBars[FBars.Count - 1].Time else 0;
end;

function TStockScene.AlertAt(AX, AY: Single): TStockAlert;
const
  REACH = 4;
begin
  Result := nil;
  if (Length(FPanes) = 0) or not FPanes[0].Map.Plot.Contains(TPointF.Create(AX, AY)) then
  begin
    Exit;
  end;

  var LNearest: Single := REACH;
  for var LAlert in FAlerts do
  begin
    if LAlert.IsPrice and (Abs(FPanes[0].Map.Y(LAlert.Value) - AY) < LNearest) then
    begin
      LNearest := Abs(FPanes[0].Map.Y(LAlert.Value) - AY);
      Result := LAlert;
    end;
  end;
end;

function TStockScene.AlertText(AAlert: TStockAlert): string;
begin
  var LAgainst := if AAlert.IsPrice then PriceText(AAlert.Value)
    else if AAlert.Other <> '' then AAlert.Other else FormatFloat('0.######', AAlert.Value);
  case AAlert.Op of
    saoAbove: Result := Format(SStockAlertAboveFmt, [LAgainst]);
    saoBelow: Result := Format(SStockAlertBelowFmt, [LAgainst]);
    saoCrossUp: Result := Format(SStockAlertCrossUpFmt, [LAgainst]);
  else
    Result := Format(SStockAlertCrossDownFmt, [LAgainst]);
  end;

  if AAlert.IsPrice then
  begin
    Exit;
  end;

  var LSubject := AAlert.Indicator;
  if (AAlert.Output <> '') and not SameText(AAlert.Output, AAlert.Indicator) then
  begin
    LSubject := LSubject + ' ' + AAlert.Output;
  end;

  Result := LSubject + ' ' + Result;
end;

function TStockScene.SeriesOf(const AIndicator, AOutput: string; out AValues: TArray<Double>): Boolean;
begin
  AValues := nil;
  for var LIndicator in FIndicators.Instances do
  begin
    if not SameText(LIndicator.IndicatorType, AIndicator) then
    begin
      Continue;
    end;

    for var LSeries in LIndicator.Series do
    begin
      if (AOutput = '') or SameText(LSeries.Name, AOutput) then
      begin
        AValues := LSeries.Values;
        Exit(AValues <> nil);
      end;
    end;

    Exit(False);
  end;

  Result := False;
end;

function TStockScene.AlertMeets(AAlert: TStockAlert; out AIsKnown: Boolean): Boolean;
begin
  var LValues, LOthers: TArray<Double>;
  LOthers := nil;
  AIsKnown := (FShown.Count > 0) and SeriesOf(AAlert.Indicator, AAlert.Output, LValues) and
    ((AAlert.Other = '') or SeriesOf(AAlert.Indicator, AAlert.Other, LOthers));
  Result := AIsKnown and AAlert.Meets(LValues, LOthers, FShown.Count - 1);
end;

{ 아직 기준을 잡지 않은 지표 알림: 지금 맞아 있으면 이 봉에서는 이미 울린 것으로 친다 }
procedure TStockScene.BaseAlerts;
begin
  var LBasis := Format('%d/%d/%d', [Ord(FFrame), FFrameCount, Ord(FKind)]);
  var LIsOther := LBasis <> FAlertBasis;
  FAlertBasis := LBasis;
  for var LAlert in FAlerts do
  begin
    if LAlert.IsPrice or (LAlert.IsBased and not LIsOther) then
    begin
      Continue;
    end;

    Refresh;
    var LIsKnown: Boolean;
    LAlert.LastBar := if AlertMeets(LAlert, LIsKnown) then FShown[FShown.Count - 1].Time else 0;
    LAlert.IsBased := LIsKnown;
  end;
end;

procedure TStockScene.ResetAlerts;
begin
  for var LAlert in FAlerts do
  begin
    LAlert.IsBased := False;
    LAlert.ArmedBar := if FBars.Count > 0 then FBars[FBars.Count - 1].Time else 0;
  end;

  BaseAlerts;
end;

function TStockScene.CheckAlerts: TArray<TStockAlertHit>;

  procedure AddHit(AAlert: TStockAlert; ATime: Int64; APrice: Double);
  begin
    var LHit: TStockAlertHit;
    LHit.Alert := AAlert;
    LHit.Time := ATime;
    LHit.Price := APrice;
    LHit.Text := AlertText(AAlert);
    if AAlert.Text <> '' then
    begin
      LHit.Text := LHit.Text + ' — ' + AAlert.Text;
    end;

    Result := Result + [LHit];
  end;

begin
  Result := nil;
  if (FAlerts.Count = 0) or (FBars.Count = 0) or (FReplayCount > 0) then
  begin
    Exit;
  end;

  BaseAlerts;
  var LBar := FBars[FBars.Count - 1];
  for var LAlert in FAlerts do
  begin
    if not LAlert.Active then
    begin
      Continue;
    end;

    if not LAlert.IsPrice then
    begin
      Refresh;
      var LIsKnown: Boolean;
      if AlertMeets(LAlert, LIsKnown) and (LAlert.LastBar <> FShown[FShown.Count - 1].Time) then
      begin
        LAlert.LastBar := FShown[FShown.Count - 1].Time;
        AddHit(LAlert, LAlert.LastBar, LBar.Close);
      end;

      Continue;
    end;

    if LAlert.Triggered then
    begin
      Continue;
    end;

    // 건 뒤에 시작한 봉이면 고가와 저가도 본다: 체결을 하나씩 받지 않는 앱에서 봉 안에 스친 값을 놓치지 않는다
    var LSeen := LBar.Close;
    if LBar.Time > LAlert.ArmedBar then
    begin
      LSeen := if LAlert.Op = saoAbove then LBar.High else LBar.Low;
    end;

    if (LAlert.Op = saoAbove) and (LSeen >= LAlert.Value) or (LAlert.Op = saoBelow) and (LSeen <= LAlert.Value) then
    begin
      LAlert.Triggered := True;
      AddHit(LAlert, LBar.Time, LSeen);
    end;
  end;
end;

procedure TStockScene.PaintAlerts(const ACanvas: TCanvasBase; const AArea: TRectF);
begin
  if Length(FPanes) = 0 then
  begin
    Exit;
  end;

  for var LAlert in FAlerts do
  begin
    if not LAlert.IsPrice then
    begin
      Continue;
    end;

    // 울렸거나 꺼 둔 것은 바탕 쪽으로 흐리게
    var LInk := LineInk(STOCK_ALERT_COLOR);
    if LAlert.Triggered or not LAlert.Active then
    begin
      LInk := LInk.Blend(Ink(FColors.Background), 0.55);
    end;

    var LText := SStockAlert + ': ' + AlertText(LAlert);
    if LAlert.Text <> '' then
    begin
      LText := LText + ' — ' + LAlert.Text;
    end;

    PaintPriceLine(ACanvas, AArea, LAlert.Value, LText, LInk);
  end;
end;
{$ENDREGION}

procedure TStockScene.PaintLimitGauge(const ACanvas: TCanvasBase);
const
  PAD = 6;
  WIDEST = 80;
  NARROWEST = 36;
  { 막대의 두께의 반, 지금 값을 가리키는 마름모의 반 }
  BAR_HALF = 2;
  MARK_HALF = 5;
begin
  // 주봉 이상과 시간을 버린 봉에서는 앞 봉이 앞 날이 아니다
  if (FReplayCount > 0) or not FShowLimitGauge or (FLowerLimit <= 0) or (FUpperLimit <= FLowerLimit) or (FShown.Count = 0) or
    (Length(FPanes) = 0) or (FPanes[0].Id <> PRICE_PANE) or (FFrame in [stfWeek, stfMonth, stfYear]) or
    (FKind in STOCK_TIMELESS_KINDS) then
  begin
    Exit;
  end;

  // 오늘의 봉과 호가의 자리는 비켜 선다
  var LPlot := FPanes[0].Map.Plot;
  var LEdge := LPlot.Right;
  var LSlot: TRectF;
  var LCenter, LBody: Single;
  if TodayBarPlace(LSlot, LCenter, LBody) then
  begin
    LEdge := LSlot.Left;
  end;

  ACanvas.SetFont(FColors.FontName, FFontSize - 1);
  var LUpper := FormatFloat(MaskOf, FUpperLimit);
  var LLower := FormatFloat(MaskOf, FLowerLimit);
  var LUpperSize := ACanvas.MeasureText(LUpper);
  var LLowerSize := ACanvas.MeasureText(LLower);
  var LRow := LUpperSize.Height;
  var LTexts := LUpperSize.Width + LLowerSize.Width + 4 * PAD;
  var LTrack := Min(WIDEST, LEdge - LPlot.Left - 2 * PAD - LTexts);
  var LHeight := 2 * LRow + 8;
  if (LTrack < NARROWEST) or (LPlot.Height < LHeight + 26) then
  begin
    Exit;
  end;

  var LBox := TRectF.Create(LEdge - PAD - LTexts - LTrack, LPlot.Top + PAD, LEdge - PAD, LPlot.Top + PAD + LHeight);
  ACanvas.FillRect(LBox, Ink(FColors.Background, 0.94));
  ACanvas.StrokeRect(LBox, Ink(FColors.TextColor, 0.4), 1);

  // 왼쪽이 상한가, 오른쪽이 하한가
  var LUpInk := LineInk(FColors.UpColor);
  var LDownInk := LineInk(FColors.DownColor);
  var LTop := LBox.Top + 3;
  var LMiddle := LTop + LRow / 2;
  var LLeft := LBox.Left + PAD + LUpperSize.Width + PAD;
  var LRight := LLeft + LTrack;
  ACanvas.DrawText(LUpper, LBox.Left + PAD, LTop, LUpInk);
  ACanvas.DrawText(LLower, LRight + PAD, LTop, LDownInk);

  // 막대는 앞 날의 종가에서 색이 갈린다
  var LSpan := FUpperLimit - FLowerLimit;
  var LBase := LastBase;
  var LHasBase := IsNumber(LBase) and (LBase > 0);
  var LSplit := LRight;
  if LHasBase then
  begin
    LSplit := LLeft + LTrack * EnsureRange((FUpperLimit - LBase) / LSpan, 0, 1);
  end;

  ACanvas.FillRect(TRectF.Create(LLeft, LMiddle - BAR_HALF, LSplit, LMiddle + BAR_HALF), LUpInk.WithAlphaF(0.7));
  ACanvas.FillRect(TRectF.Create(LSplit, LMiddle - BAR_HALF, LRight, LMiddle + BAR_HALF), LDownInk.WithAlphaF(0.7));
  if LHasBase then
  begin
    ACanvas.FillRect(TRectF.Create(LSplit - 0.5, LMiddle - MARK_HALF, LSplit + 0.5, LMiddle + MARK_HALF), Ink(FColors.TextColor));
  end;

  // 지금 값: 범위를 벗어나면 끝에 붙는다
  var LPrice := FShown[FShown.Count - 1].Close;
  var LAt := LLeft + LTrack * EnsureRange((FUpperLimit - LPrice) / LSpan, 0, 1);
  var LInk := Ink(FColors.TextColor);
  var LText := FormatFloat(MaskOf, LPrice);
  if LHasBase then
  begin
    LText := LText + ' (' + FormatFloat('+0.00;-0.00;0.00', (LPrice - LBase) / LBase * 100) + '%)';
    if LPrice <> LBase then
    begin
      LInk := if LPrice > LBase then LUpInk else LDownInk;
    end;
  end;

  ACanvas.BeginPath;
  ACanvas.MoveTo(LAt, LMiddle - MARK_HALF);
  ACanvas.LineTo(LAt + MARK_HALF, LMiddle);
  ACanvas.LineTo(LAt, LMiddle + MARK_HALF);
  ACanvas.LineTo(LAt - MARK_HALF, LMiddle);
  ACanvas.ClosePath;
  ACanvas.FillPath(LInk);

  var LWidth := ACanvas.MeasureText(LText).Width;
  var LTextLeft := Max(LBox.Left + PAD, Min(LAt - LWidth / 2, LBox.Right - PAD - LWidth));
  ACanvas.DrawText(LText, LTextLeft, LTop + LRow + 2, LInk);
end;

function TStockScene.AutoTrends: TArray<TStockTrendLine>;
begin
  Result := TStockLevels.Trends(FShown, FTrendParams);
end;

procedure TStockScene.PaintAutoTrends(const ACanvas: TCanvasBase);
begin
  if not FShowAutoTrends or (Length(FPanes) = 0) or (FPanes[0].Id <> PRICE_PANE) or (FShown.Count = 0) then
  begin
    Exit;
  end;

  var LMap := FPanes[0].Map;
  var LLast := FShown.Count - 1;
  ACanvas.PushClip(LMap.Plot);
  try
    ACanvas.SetFont(FColors.FontName, FFontSize - 1);
    for var LLine in AutoTrends do
    begin
      var LInk := LineInk(if LLine.IsResistance then FColors.UpColor else FColors.DownColor);

      // 봉마다 이어 긋는다: 값으로는 곧은 선이라 로그 축에서는 휜다
      var LEnd := Max(LLast, Ceil(LMap.BarAt(LMap.Plot.Right)));
      var LIsOpen := False;
      ACanvas.BeginPath;
      for var I := Max(LLine.Bar1, Floor(LMap.BarAt(LMap.Plot.Left)) - 1) to LEnd do
      begin
        var LValue := LLine.ValueAt(I);
        if not (LValue > 0) then
        begin
          Break;
        end;

        if LIsOpen then
        begin
          ACanvas.LineTo(LMap.X(I), LMap.Y(LValue));
        end
        else
        begin
          ACanvas.MoveTo(LMap.X(I), LMap.Y(LValue));
          LIsOpen := True;
        end;
      end;

      if LIsOpen then
      begin
        ACanvas.StrokePath(LInk.WithAlphaF(0.9), 1.5);
      end;

      // 글자는 마지막 봉의 자리에: 저항은 선 위, 지지는 선 아래
      var LValueNow := LLine.ValueAt(LLast);
      var LY := LMap.Y(LValueNow);
      var LX := LMap.X(LLast);
      if not (LValueNow > 0) or (LY < LMap.Plot.Top + 8) or (LY > LMap.Plot.Bottom - 4) or (LX < LMap.Plot.Left) then
      begin
        Continue;
      end;

      var LText := Format('%s %s %s ×%d', [SStockTrend, if LLine.IsResistance then SStockResistance else SStockSupport,
        FormatFloat(MaskOf, LValueNow), LLine.Touches]);
      var LSize := ACanvas.MeasureText(LText);
      var LRight := EnsureRange(LX, LMap.Plot.Left + LSize.Width + 9, LMap.Plot.Right - 3);
      var LTop := if LLine.IsResistance then LY - LSize.Height - 3 else LY + 3;
      ACanvas.FillRect(TRectF.Create(LRight - LSize.Width - 6, LTop, LRight, LTop + LSize.Height), Ink(FColors.Background, 0.78));
      ACanvas.DrawText(LText, LRight - LSize.Width - 3, LTop, LInk);
    end;
  finally
    ACanvas.PopClip;
  end;
end;

function TStockScene.AutoLevels: TArray<TStockLevel>;
begin
  Result := TStockLevels.Find(FShown, FLevelParams);
end;

procedure TStockScene.PaintAutoLevels(const ACanvas: TCanvasBase);
const
  { 글자끼리 세로로 이보다 가까우면 약한 쪽의 글자는 적지 않는다(선은 모두 긋는다) }
  APART = 16;
begin
  if not FShowAutoLevels or (Length(FPanes) = 0) or (FPanes[0].Id <> PRICE_PANE) then
  begin
    Exit;
  end;

  var LMap := FPanes[0].Map;
  var LLevels := AutoLevels;

  // 강한 것부터 글자의 자리를 잡는다
  var LOrder: TArray<Integer> := nil;
  for var I := 0 to High(LLevels) do
  begin
    var LAt := Length(LOrder);
    for var K := 0 to High(LOrder) do
    begin
      var LOther := LLevels[LOrder[K]];
      if (LLevels[I].Touches > LOther.Touches) or
        ((LLevels[I].Touches = LOther.Touches) and (LLevels[I].Last > LOther.Last)) then
      begin
        LAt := K;
        Break;
      end;
    end;

    Insert(I, LOrder, LAt);
  end;

  var LTaken: TArray<Single> := nil;
  var LIsNamed: TArray<Boolean>;
  SetLength(LIsNamed, Length(LLevels));
  for var LEach in LOrder do
  begin
    var LY := LMap.Y(LLevels[LEach].Price);
    if (LY < LMap.Plot.Top) or (LY > LMap.Plot.Bottom) then
    begin
      Continue;
    end;

    LIsNamed[LEach] := True;
    for var LOther in LTaken do
    begin
      if Abs(LOther - LY) < APART then
      begin
        LIsNamed[LEach] := False;
      end;
    end;

    if LIsNamed[LEach] then
    begin
      LTaken := LTaken + [LY];
    end;
  end;

  ACanvas.PushClip(LMap.Plot);
  try
    ACanvas.SetFont(FColors.FontName, FFontSize - 1);
    for var I := 0 to High(LLevels) do
    begin
      var LLevel := LLevels[I];
      var LY := Round(LMap.Y(LLevel.Price)) + 0.5;
      if (LY < LMap.Plot.Top) or (LY > LMap.Plot.Bottom) then
      begin
        Continue;
      end;

      // 처음 닿은 봉에서 오른쪽 끝까지
      var LLeft := EnsureRange(LMap.X(LLevel.First), LMap.Plot.Left, LMap.Plot.Right);
      var LInk := LineInk(if LLevel.IsResistance then FColors.UpColor else FColors.DownColor);
      ACanvas.BeginPath;
      ACanvas.MoveTo(LLeft, LY);
      ACanvas.LineTo(LMap.Plot.Right, LY);
      ACanvas.StrokePathDashed(LInk.WithAlphaF(0.85), 1, False);
      if not LIsNamed[I] then
      begin
        Continue;
      end;

      // 글자는 선이 시작하는 왼쪽에, 선 위로 — 오른쪽은 현재가와 꼬리표로 붐빈다
      var LText := Format('%s %s ×%d', [if LLevel.IsResistance then SStockResistance else SStockSupport,
        FormatFloat(MaskOf, LLevel.Price), LLevel.Touches]);
      var LSize := ACanvas.MeasureText(LText);
      var LTextLeft := Max(LMap.Plot.Left + 2, Min(LLeft + 2, LMap.Plot.Right - LSize.Width - 8));
      var LTextTop := LY - LSize.Height - 1;
      if LTextTop < LMap.Plot.Top then
      begin
        LTextTop := LY + 1;
      end;

      ACanvas.FillRect(TRectF.Create(LTextLeft, LTextTop, LTextLeft + LSize.Width + 6, LTextTop + LSize.Height),
        Ink(FColors.Background, 0.78));
      ACanvas.DrawText(LText, LTextLeft + 3, LTextTop, LInk);
    end;
  finally
    ACanvas.PopClip;
  end;
end;

procedure TStockScene.PaintCross(const ACanvas: TCanvasBase; const AArea: TRectF);
begin
  var LPane := PaneAt(FCross.X, FCross.Y);
  if not FCross.IsOn or (LPane < 0) or (FShown.Count = 0) then
  begin
    Exit;
  end;

  var LColor := Ink(FColors.CrosshairColor);
  var LMap := FPanes[LPane].Map;
  var LRight := BarsRight;
  var LIndex := EnsureRange(Round(LMap.BarAt(Min(FCross.X, LRight))), 0, FShown.Count - 1);
  var LX := LMap.X(LIndex);
  if (LX >= LMap.Plot.Left) and (LX <= LRight) then
  begin
    for var LEach in FPanes do
    begin
      ACanvas.BeginPath;
      ACanvas.MoveTo(LX, LEach.Map.Plot.Top);
      ACanvas.LineTo(LX, LEach.Map.Plot.Bottom);
      ACanvas.StrokePathDashed(LColor, 1, False);
    end;

    var LTime := FShown[LIndex].Time;
    PaintTag(ACanvas, FormatDateTime(if LTime mod 1000000 = 0 then 'yyyy/mm/dd' else 'yyyy/mm/dd hh:nn', StockDate(LTime)),
      LX, FPanes[High(FPanes)].Map.Plot.Bottom, True, AArea, LColor);
  end;

  ACanvas.BeginPath;
  ACanvas.MoveTo(LMap.Plot.Left, FCross.Y);
  ACanvas.LineTo(LMap.Plot.Right, FCross.Y);
  ACanvas.StrokePathDashed(LColor, 1, False);
  PaintTag(ACanvas, FormatFloat(MaskAt(FPanes[LPane].Id), LMap.ValueAt(FCross.Y)), LMap.Plot.Right, FCross.Y, False,
    AArea, LColor);
  PaintBarTip(ACanvas);
end;

procedure TStockScene.Render(const ACanvas: TCanvasBase; const AArea: TRectF);
begin
  RenderGround(ACanvas, AArea);
  RenderOver(ACanvas, AArea);
end;

function TStockScene.NeedsGround: Boolean;
begin
  Result := FIsStale or (FSeenRevision <> FBars.Revision);
end;

procedure TStockScene.RenderOver(const ACanvas: TCanvasBase; const AArea: TRectF);
begin
  if NeedsGround then
  begin
    Exit;
  end;

  if (Length(FPanes) > 0) and (Length(FHighlights) > 0) then
  begin
    ACanvas.PushClip(BarsPlot(FPanes[0].Map.Plot));
    try
      PaintHighlights(ACanvas, FPanes[0].Map, FOverAt);
    finally
      ACanvas.PopClip;
    end;
  end;

  // 체결 효과: 떠오르며 흐려지는 수량
  var LPlaces := TickEffectPlaces(FOverAt);
  if (LPlaces <> nil) and (Length(FPanes) > 0) then
  begin
    ACanvas.PushClip(FPanes[0].Map.Plot);
    try
      ACanvas.SetFont(FColors.FontName, FFontSize);
      for var LPlace in LPlaces do
      begin
        var LSize := ACanvas.MeasureText(LPlace.Text);
        var LInk := Ink(if LPlace.IsUp then FColors.UpColor else FColors.DownColor).WithAlphaF(LPlace.Alpha);
        ACanvas.DrawText(LPlace.Text, LPlace.X - LSize.Width / 2, LPlace.Y - LSize.Height / 2, LInk);
      end;
    finally
      ACanvas.PopClip;
    end;
  end;

  if not FCross.IsOn then
  begin
    Exit;
  end;

  for var LPane in FPanes do
  begin
    ACanvas.PushClip(LPane.Map.Plot);
    try
      PaintLegend(ACanvas, LPane);
    finally
      ACanvas.PopClip;
    end;
  end;

  PaintCross(ACanvas, AArea);
end;

const
  { 호가 막대 왼쪽에 서는 비율 막대의 너비와, 막대와의 사이 }
  RATIO_WIDTH = 4;
  RATIO_GAP = 2;
  { 합계 글자의 줄 사이 }
  BOOK_LINE = 12;

class function TStockBookLevel.Make(APrice, AVolume: Double): TStockBookLevel;
begin
  Result.Price := APrice;
  Result.Volume := AVolume;
end;

function IsLevel(const ALevel: TStockBookLevel): Boolean;
begin
  Result := not IsNan(ALevel.Price) and not IsInfinite(ALevel.Price) and not IsNan(ALevel.Volume) and
    not IsInfinite(ALevel.Volume) and (ALevel.Volume > 0);
end;

function TotalOf(const ALevels: TStockBookLevels): Double;
begin
  Result := 0;
  for var LLevel in ALevels do
  begin
    if IsLevel(LLevel) then
    begin
      Result := Result + LLevel.Volume;
    end;
  end;
end;

/// 줄인 수량: 1,234.5M, 999.0K, 그 아래는 그대로
function ShortVolume(AVolume: Double): string;
begin
  if AVolume >= 1E6 then
  begin
    Result := FormatFloat('#,##0.0', AVolume / 1E6) + 'M';
  end
  else if AVolume >= 1E3 then
  begin
    Result := FormatFloat('#,##0.0', AVolume / 1E3) + 'K';
  end
  else
  begin
    Result := FormatFloat('#,##0.##', AVolume);
  end;
end;

function SignedVolume(AVolume: Double): string;
begin
  Result := if AVolume = 0 then '' else (if AVolume > 0 then '+' else '-') + ShortVolume(Abs(AVolume));
end;

procedure TStockScene.SetOrderBook(const AAsks, ABids: TStockBookLevels);
begin
  // 처음 넘긴 것은 견줄 것이 없다
  if (FAsks <> nil) or (FBids <> nil) then
  begin
    var LAsk := TotalOf(AAsks) - TotalOf(FAsks);
    var LBid := TotalOf(ABids) - TotalOf(FBids);
    if LAsk <> 0 then
    begin
      FAskChange := LAsk;
    end;

    if LBid <> 0 then
    begin
      FBidChange := LBid;
    end;
  end;

  FAsks := Copy(AAsks);
  FBids := Copy(ABids);
  FIsStale := True;
end;

procedure TStockScene.SetPriceLimits(AUpper, ALower: Double);
begin
  FUpperLimit := if IsNumber(AUpper) and (AUpper > 0) then AUpper else 0;
  FLowerLimit := if IsNumber(ALower) and (ALower > 0) then ALower else 0;
end;

procedure TStockScene.ClearPriceLimits;
begin
  FUpperLimit := 0;
  FLowerLimit := 0;
end;

procedure TStockScene.ClearOrderBook;
begin
  FAsks := nil;
  FBids := nil;
  FAskChange := 0;
  FBidChange := 0;
  FIsStale := True;
end;

function TStockScene.HasOrderBook: Boolean;
begin
  Result := (TotalOf(FAsks) > 0) or (TotalOf(FBids) > 0);
end;

function TStockScene.OrderBookBars: TArray<TStockBookBar>;
begin
  Result := nil;
  var LSlot: TRectF;
  var LCenter, LBodyWidth: Single;
  // 호가와 상·하한가는 지금의 것이다: 지난 날을 다시 볼 때는 맞지 않는다
  if (FReplayCount > 0) or not HasOrderBook or not TodayBarPlace(LSlot, LCenter, LBodyWidth) then
  begin
    Exit;
  end;

  var LMap := FPanes[0].Map;
  var LLeft := LCenter - Trunc(LBodyWidth) div 2 + LBodyWidth + 1 + RATIO_WIDTH + RATIO_GAP;
  var LRoom := LMap.Plot.Right - 1 - LLeft;
  var LMost: Double := 0;
  for var LLevels in [FAsks, FBids] do
  begin
    for var LLevel in LLevels do
    begin
      if IsLevel(LLevel) then
      begin
        LMost := Max(LMost, LLevel.Volume);
      end;
    end;
  end;

  if (LMost <= 0) or (LRoom < 1) then
  begin
    Exit;
  end;

  for var LIsAsk in [True, False] do
  begin
    var LLevels := if LIsAsk then FAsks else FBids;
    for var I := 0 to High(LLevels) do
    begin
      if not IsLevel(LLevels[I]) then
      begin
        Continue;
      end;

      // 높이는 이웃 단계까지의 거리에서 틈 1px 을 뺀 것
      var LY := LMap.Y(LLevels[I].Price);
      var LStep: Single := 4;
      if I < High(LLevels) then
      begin
        LStep := Abs(LMap.Y(LLevels[I + 1].Price) - LY);
      end
      else if I > 0 then
      begin
        LStep := Abs(LMap.Y(LLevels[I - 1].Price) - LY);
      end;

      var LHeight := Max(1, Floor(LStep) - 1);
      var LBar: TStockBookBar;
      LBar.IsAsk := LIsAsk;
      LBar.Level := LLevels[I];
      var LTop := Round(LY - LHeight / 2);
      LBar.Rect := TRectF.Create(LLeft, LTop, LLeft + Max(1, Round(LLevels[I].Volume / LMost * LRoom)), LTop + LHeight);
      Result := Result + [LBar];
    end;
  end;
end;

procedure TStockScene.BookLabelPlaces(const ABars: TArray<TStockBookBar>; out AAskAt: Single; out AAskLines: Integer;
  out ABidAt: Single; out ABidLines: Integer);
begin
  AAskLines := -1;
  ABidLines := -1;
  AAskAt := 0;
  ABidAt := 0;
  if Length(FPanes) = 0 then
  begin
    Exit;
  end;

  var LPlot := FPanes[0].Map.Plot;
  var LTop := Infinity;
  var LBottom := NegInfinity;
  for var LBar in ABars do
  begin
    if LBar.IsAsk then
    begin
      LTop := Min(LTop, LBar.Rect.Top);
    end
    else
    begin
      LBottom := Max(LBottom, LBar.Rect.Bottom);
    end;
  end;

  var LHighest := LPlot.Top + 8;
  var LLowest := LPlot.Bottom - 10;
  if not IsInfinite(LTop) then
  begin
    AAskLines := if TotalOf(FAsks) > 0 then (if FAskChange <> 0 then 2 else 1) else 0;
    // 마지막 줄이 막대 바로 위
    AAskAt := Min(LLowest - (AAskLines - 1) * BOOK_LINE, Max(LHighest, LTop - 8 - (AAskLines - 1) * BOOK_LINE));
    if AAskLines = 0 then
    begin
      AAskAt := LTop;
    end;
  end;

  if not IsInfinite(LBottom) then
  begin
    ABidLines := if TotalOf(FBids) > 0 then (if FBidChange <> 0 then 2 else 1) else 0;
    // 첫 줄이 막대 바로 아래
    ABidAt := Min(LLowest - (ABidLines - 1) * BOOK_LINE, Max(LHighest, LBottom + 9));
    if ABidLines = 0 then
    begin
      ABidAt := LBottom;
    end;
  end;
end;

procedure TStockScene.PaintOrderBook(const ACanvas: TCanvasBase; const AMap: TStockMap);
begin
  var LBars := OrderBookBars;
  if LBars = nil then
  begin
    Exit;
  end;

  var LAskInk := Ink(FColors.DownColor);
  var LBidInk := Ink(FColors.UpColor);
  var LTop := Infinity;
  var LBottom := NegInfinity;
  for var LBar in LBars do
  begin
    ACanvas.FillRect(LBar.Rect, (if LBar.IsAsk then LAskInk else LBidInk).WithAlphaF(0.5));
    LTop := Min(LTop, LBar.Rect.Top);
    LBottom := Max(LBottom, LBar.Rect.Bottom);
  end;

  // 두 합계의 비율: 위가 파는 쪽
  var LAsk := TotalOf(FAsks);
  var LBid := TotalOf(FBids);
  var LHeight := LBottom - LTop;
  if (LAsk + LBid > 0) and (LHeight >= 2) then
  begin
    var LAskHeight: Single := Round(LHeight * LAsk / (LAsk + LBid));
    if (LAsk > 0) and (LBid > 0) then
    begin
      LAskHeight := EnsureRange(LAskHeight, 1, LHeight - 1);
    end;

    var LLeft := LBars[0].Rect.Left - RATIO_GAP - RATIO_WIDTH;
    ACanvas.FillRect(TRectF.Create(LLeft, LTop, LLeft + RATIO_WIDTH, LTop + LAskHeight), LAskInk.WithAlphaF(0.9));
    ACanvas.FillRect(TRectF.Create(LLeft, LTop + LAskHeight, LLeft + RATIO_WIDTH, LBottom), LBidInk.WithAlphaF(0.9));
  end;

  // 합계와 달라진 양: 합계가 바깥쪽
  var LAskAt, LBidAt: Single;
  var LAskLines, LBidLines: Integer;
  BookLabelPlaces(LBars, LAskAt, LAskLines, LBidAt, LBidLines);
  ACanvas.SetFont(FColors.FontName, FFontSize - 1);
  var LPut :=
    procedure(const AText: string; AAt: Single; const AInk: TColorArgb)
    begin
      var LSize := ACanvas.MeasureText(AText);
      var LRight := AMap.Plot.Right - 3;
      ACanvas.FillRect(TRectF.Create(LRight - LSize.Width - 3, AAt - 6, LRight + 3, AAt + 7), Ink(FColors.Background, 0.8));
      ACanvas.DrawText(AText, LRight - LSize.Width, AAt - LSize.Height / 2, AInk);
    end;

  if LAskLines >= 1 then
  begin
    LPut(ShortVolume(LAsk), LAskAt, LineInk(FColors.DownColor));
    if LAskLines = 2 then
    begin
      LPut(SignedVolume(FAskChange), LAskAt + BOOK_LINE, LineInk(FColors.DownColor));
    end;
  end;

  if LBidLines >= 1 then
  begin
    if LBidLines = 2 then
    begin
      LPut(SignedVolume(FBidChange), LBidAt, LineInk(FColors.UpColor));
    end;

    LPut(ShortVolume(LBid), LBidAt + (LBidLines - 1) * BOOK_LINE, LineInk(FColors.UpColor));
  end;
end;

function TStockScene.TodayBar(out AToday: TStockTodayBar): Boolean;
const
  DAY = 1000000;
begin
  AToday := Default(TStockTodayBar);
  if (FShown.Count = 0) or (FKind in STOCK_TIMELESS_KINDS) then
  begin
    Exit(False);
  end;

  var LLast := FShown.Count - 1;
  var LDay := DayOf(LLast);
  var LFirst := LLast;
  while (LFirst > 0) and (DayOf(LFirst - 1) = LDay) do
  begin
    Dec(LFirst);
  end;

  // 하루에 봉이 하나이고 시각이 없으면 일봉이다
  if (LFirst = LLast) and (FShown[LLast].Time mod DAY = 0) then
  begin
    Exit(False);
  end;

  AToday.FirstIndex := LFirst;
  AToday.LastIndex := LLast;
  AToday.Open := FShown[LFirst].Open;
  AToday.Close := FShown[LLast].Close;
  AToday.High := FShown[LFirst].High;
  AToday.Low := FShown[LFirst].Low;
  AToday.HighTime := FShown[LFirst].Time;
  AToday.LowTime := FShown[LFirst].Time;
  for var I := LFirst to LLast do
  begin
    var LBar := FShown[I];
    if LBar.High > AToday.High then
    begin
      AToday.High := LBar.High;
      AToday.HighTime := LBar.Time;
    end;

    if LBar.Low < AToday.Low then
    begin
      AToday.Low := LBar.Low;
      AToday.LowTime := LBar.Time;
    end;

    AToday.Volume := AToday.Volume + LBar.Volume;
    if LBar.Close >= LBar.Open then
    begin
      AToday.BuyVolume := AToday.BuyVolume + LBar.Volume;
    end;
  end;

  AToday.PreviousClose := if LLast > 0 then FShown[LLast - 1].Close else NaN;
  Result := True;
end;

{ 오늘의 봉이 차지하는 띠의 너비 }
function TStockScene.TodayWidth(ABody: Integer): Single;
begin
  // 호가 막대의 자리: 몸통의 세 배에 비율 막대
  Result := Max(30, 6 * ABody) + (if HasOrderBook then 3 * ABody + RATIO_WIDTH + RATIO_GAP else 0);
end;

{ 영역의 너비가 덮는 봉의 수: 오늘의 봉이 있으면 보이는 봉들이 그 띠의 왼쪽에 다 들도록 그만큼 늘어난다. 몸통의 너비도 정한다 }
function TStockScene.SpanFor(AWidth: Single): Double;
const
  NARROWEST = 9;
  WIDEST = 21;
begin
  FTodayBody := 0;
  var LToday: TStockTodayBar;
  if not FShowTodayBar or not TodayBar(LToday) or (AWidth < TodayWidth(NARROWEST) * 2) then
  begin
    Exit(FVisible);
  end;

  // 봉의 너비의 70%, 홀수. 띠가 넓으면 봉이 좁아지므로 넓은 것부터 맞는지 본다
  var LBody := WIDEST;
  while (LBody > NARROWEST) and ((AWidth < TodayWidth(LBody) * 2) or
    ((AWidth - TodayWidth(LBody)) / FVisible * 0.7 < LBody - 1)) do
  begin
    Dec(LBody, 2);
  end;

  FTodayBody := LBody;
  Result := FVisible * AWidth / (AWidth - TodayWidth(LBody));
end;

function TStockScene.BarsRight: Single;
begin
  Result := if Length(FPanes) > 0 then BarsPlot(FPanes[0].Map.Plot).Right else 0;
end;

{ 영역에서 기간의 봉들이 그려지는 자리 }
function TStockScene.BarsPlot(const APlot: TRectF): TRectF;
begin
  Result := APlot;
  var LSlot: TRectF;
  var LCenter, LBodyWidth: Single;
  if TodayBarPlace(LSlot, LCenter, LBodyWidth) then
  begin
    Result.Right := LSlot.Left;
  end;
end;

function TStockScene.TodayBarPlace(out ASlot: TRectF; out ACenter, ABodyWidth: Single): Boolean;
begin
  ASlot := TRectF.Empty;
  ACenter := 0;
  ABodyWidth := 0;
  var LToday: TStockTodayBar;
  if not FShowTodayBar or (FTodayBody = 0) or (Length(FPanes) = 0) or not TodayBar(LToday) then
  begin
    Exit(False);
  end;

  var LPlot := FPanes[0].Map.Plot;
  var LWidth := TodayWidth(FTodayBody);
  ABodyWidth := FTodayBody;
  ASlot := TRectF.Create(LPlot.Right - LWidth, LPlot.Top, LPlot.Right, LPlot.Bottom);
  ACenter := ASlot.Left + Max(30, 6 * FTodayBody) - FTodayBody - FTodayBody div 2;
  Result := True;
end;

function TStockScene.TodayVolumeRows: TArray<TRectF>;
begin
  Result := nil;
  var LSlot: TRectF;
  var LCenter, LBodyWidth: Single;
  var LToday: TStockTodayBar;
  if not FShowTodayVolume or not TodayBarPlace(LSlot, LCenter, LBodyWidth) or not TodayBar(LToday) then
  begin
    Exit;
  end;

  var LMost: Double := 0;
  for var I := LToday.FirstIndex to LToday.LastIndex do
  begin
    if FShown[I].Volume > LMost then
    begin
      LMost := FShown[I].Volume;
    end;
  end;

  var LMap := FPanes[0].Map;
  var LTop := Round(LMap.Y(LToday.High));
  var LRows := Round(LMap.Y(LToday.Low)) - LTop;
  var LRight := LCenter - Trunc(LBodyWidth) div 2 - 1;
  var LRoom := LRight - LSlot.Left;
  if (LMost <= 0) or (LRows < 1) or (LRoom < 1) then
  begin
    Exit;
  end;

  // 줄마다 그 줄에 드는 봉들 가운데 가장 많은 것
  var LCount := LToday.LastIndex - LToday.FirstIndex + 1;
  for var I := 0 to LRows - 1 do
  begin
    var LFrom := Int64(I) * LCount div LRows;
    var LTo := Max(LFrom, Int64(I + 1) * LCount div LRows - 1);
    var LVolume: Double := 0;
    for var J := LFrom to LTo do
    begin
      if FShown[LToday.FirstIndex + J].Volume > LVolume then
      begin
        LVolume := FShown[LToday.FirstIndex + J].Volume;
      end;
    end;

    if LVolume > 0 then
    begin
      var LBottom := LTop + LRows - I;
      Result := Result + [TRectF.Create(LRight - Max(1, Round(LVolume / LMost * LRoom)), LBottom - 1, LRight, LBottom)];
    end;
  end;
end;

function TStockScene.TodaySidePlaces(out ASell, ABuy: TRectF): Boolean;
const
  { 위의 글 한 줄의 자리와, 두 막대가 보일 만한 높이 }
  HEAD = 18;
  SHORTEST = 12;
begin
  ASell := TRectF.Empty;
  ABuy := TRectF.Empty;
  var LSlot: TRectF;
  var LCenter, LBodyWidth: Single;
  var LToday: TStockTodayBar;
  if not FShowTodayVolume or not TodayBarPlace(LSlot, LCenter, LBodyWidth) or not TodayBar(LToday) or
    not (LToday.Volume > 0) then
  begin
    Exit(False);
  end;

  for var LPane in FPanes do
  begin
    if LPane.Id <> VOLUME_PANE then
    begin
      Continue;
    end;

    var LPlot := LPane.Map.Plot;
    var LTop := LPlot.Top + HEAD;
    if LPlot.Bottom - LTop < SHORTEST then
    begin
      Exit(False);
    end;

    var LLeft := LCenter - Trunc(LBodyWidth) div 2;
    var LSplit := LTop + Round((LToday.Volume - LToday.BuyVolume) / LToday.Volume * (LPlot.Bottom - LTop));
    ASell := TRectF.Create(LLeft, LTop, LLeft + LBodyWidth, LSplit);
    ABuy := TRectF.Create(LLeft, LSplit, LLeft + LBodyWidth, LPlot.Bottom);
    Exit(True);
  end;

  Result := False;
end;

procedure TStockScene.PaintTodaySides(const ACanvas: TCanvasBase);
begin
  var LSell, LBuy: TRectF;
  var LSlot: TRectF;
  var LCenter, LBodyWidth: Single;
  var LToday: TStockTodayBar;
  if not TodaySidePlaces(LSell, LBuy) or not TodayBarPlace(LSlot, LCenter, LBodyWidth) or not TodayBar(LToday) then
  begin
    Exit;
  end;

  // 띠 아래의 격자는 흐리게
  ACanvas.FillRect(TRectF.Create(LSlot.Left, LSell.Top - 18, LSlot.Right, LBuy.Bottom), Ink(FColors.Background, 0.8));
  ACanvas.FillRect(LSell, Ink(FColors.DownColor));
  ACanvas.FillRect(LBuy, Ink(FColors.UpColor));

  // 매도 : 매수
  var LPart := Round((LToday.Volume - LToday.BuyVolume) / LToday.Volume * 100);
  var LText := Format('%s (%d:%d)', [ShortVolume(LToday.Volume), LPart, 100 - LPart]);
  ACanvas.SetFont(FColors.FontName, FFontSize);
  var LSize := ACanvas.MeasureText(LText);
  var LLeft := LSlot.Right - 3 - LSize.Width;
  ACanvas.FillRect(TRectF.Create(LLeft - 2, LSell.Top - 17, LSlot.Right, LSell.Top - 1), Ink(FColors.Background, 0.7));
  ACanvas.DrawText(LText, LLeft, LSell.Top - 9 - LSize.Height / 2, Ink(FColors.TextColor));
end;

/// 같은 색조에서 채도를 끝까지 올리고 밝기를 낮춘 색: 검정과 섞으면 탁해진다
function Vivid(const AColor: TColorArgb): TColorArgb;
const
  DARKER = 0.78;
begin
  var LRed: Single := AColor.RedF;
  var LGreen: Single := AColor.GreenF;
  var LBlue: Single := AColor.BlueF;
  var LMost := Max(LRed, Max(LGreen, LBlue));
  var LLeast := Min(LRed, Min(LGreen, LBlue));
  var LSpread := LMost - LLeast;
  if LSpread <= 0 then
  begin
    Exit(AColor);
  end;

  var LHue: Single;
  if LMost = LRed then
  begin
    LHue := (LGreen - LBlue) / LSpread + (if LGreen < LBlue then 6 else 0);
  end
  else if LMost = LGreen then
  begin
    LHue := (LBlue - LRed) / LSpread + 2;
  end
  else
  begin
    LHue := (LRed - LGreen) / LSpread + 4;
  end;

  LHue := LHue / 6;
  var LLight := Min(1, (LMost + LLeast) / 2 * DARKER);
  var LUpper: Single := if LLight < 0.5 then LLight * 2 else 1;
  var LLower := 2 * LLight - LUpper;
  var LPart :=
    function(AAt: Single): Byte
    begin
      var LTurn := Frac(Frac(AAt) + 1);
      var LValue: Single;
      if LTurn < 1 / 6 then
      begin
        LValue := LLower + (LUpper - LLower) * 6 * LTurn;
      end
      else if LTurn < 1 / 2 then
      begin
        LValue := LUpper;
      end
      else if LTurn < 2 / 3 then
      begin
        LValue := LLower + (LUpper - LLower) * (2 / 3 - LTurn) * 6;
      end
      else
      begin
        LValue := LLower;
      end;

      Result := EnsureRange(Round(LValue * 255), 0, 255);
    end;

  Result := TColorArgb.FromRGB(LPart(LHue + 1 / 3), LPart(LHue), LPart(LHue - 1 / 3));
end;

procedure TStockScene.PaintTodayBar(const ACanvas: TCanvasBase; const AMap: TStockMap);
const
  { 이름 줄 사이의 가장 좁은 거리(가운데끼리) }
  APART = 15;
begin
  var LSlot: TRectF;
  var LCenter, LBodyWidth: Single;
  var LToday: TStockTodayBar;
  if not TodayBarPlace(LSlot, LCenter, LBodyWidth) or not TodayBar(LToday) then
  begin
    Exit;
  end;

  // 띠 아래의 격자는 흐리게
  ACanvas.FillRect(LSlot, Ink(FColors.Background, 0.8));
  for var LRow in TodayVolumeRows do
  begin
    ACanvas.FillRect(LRow, Ink(FColors.TextColor, 0.25));
  end;

  var LOpenY := Round(AMap.Y(LToday.Open));
  var LCloseY := Round(AMap.Y(LToday.Close));
  var LHighY := Round(AMap.Y(LToday.High));
  var LLowY := Round(AMap.Y(LToday.Low));
  var LColor := Ink(if LToday.Close >= LToday.Open then FColors.UpColor else FColors.DownColor);
  var LHalf := Trunc(LBodyWidth) div 2;
  ACanvas.DrawLine(LCenter + 0.5, LHighY, LCenter + 0.5, LLowY, LColor, 1);
  var LTop := Min(LOpenY, LCloseY);
  var LBottom := Max(Max(LOpenY, LCloseY), LTop + 1);
  ACanvas.FillRect(TRectF.Create(LCenter - LHalf, LTop, LCenter - LHalf + LBodyWidth, LBottom), LColor);

  // 앞 봉의 종가에서 지금 값까지: 방금 어느 쪽으로 갔는지
  if IsNumber(LToday.PreviousClose) and (LToday.Close <> LToday.PreviousClose) then
  begin
    var LPreviousY := Round(AMap.Y(LToday.PreviousClose));
    LTop := Min(LPreviousY, LCloseY);
    LBottom := Max(Max(LPreviousY, LCloseY), LTop + 1);
    ACanvas.FillRect(TRectF.Create(LCenter - LHalf, LTop, LCenter - LHalf + LBodyWidth, LBottom),
      Vivid(Ink(if LToday.Close > LToday.PreviousClose then FColors.UpColor else FColors.DownColor)));
  end;

  // 고가와 저가: 값과 처음 나온 시각. 서로 가까우면 위아래로 비킨다
  var LHighAt: Single := Max(LHighY, AMap.Plot.Top + 8);
  var LLowAt: Single := Max(LLowY, LHighAt + APART);
  if LLowAt > AMap.Plot.Bottom - 8 then
  begin
    LLowAt := AMap.Plot.Bottom - 8;
    LHighAt := Min(LHighAt, LLowAt - APART);
  end;

  ACanvas.SetFont(FColors.FontName, FFontSize);
  var LPut :=
    procedure(AValue: Double; ATime: Int64; AAt: Single; AColor: TColor)
    begin
      var LClock := (ATime div 100) mod 10000;
      var LText := Format('%s(%.2d:%.2d) →', [FormatFloat(MaskOf, AValue), LClock div 100, LClock mod 100]);
      var LSize := ACanvas.MeasureText(LText);
      var LLeft := LCenter - LHalf - 3 - LSize.Width;
      ACanvas.FillRect(TRectF.Create(LLeft - 2, AAt - LSize.Height / 2, LLeft + LSize.Width + 1, AAt + LSize.Height / 2),
        Ink(FColors.Background, 0.7));
      ACanvas.DrawText(LText, LLeft, AAt - LSize.Height / 2, LineInk(AColor));
    end;

  LPut(LToday.High, LToday.HighTime, LHighAt, FColors.UpColor);
  LPut(LToday.Low, LToday.LowTime, LLowAt, FColors.DownColor);
end;

const
  { 눈에 띄게 한 봉이 흐려지는 데 걸리는 시간과 깜박임의 한 주기(ms) }
  HIGHLIGHT_FADE = 5000;
  HIGHLIGHT_BLINK = 1000;
  MOST_HIGHLIGHTS = 500;

procedure TStockScene.AddHighlight(ATime: Int64; AEffect: TStockHighlightEffect; AColor: TColor; ANow: Int64;
  ABlinks: Boolean; ADurationMs: Integer; const AGlyph: string; ASource: TStockHighlightSource);
begin
  var LHighlight: TStockHighlight;
  LHighlight.Time := ATime;
  LHighlight.Effect := AEffect;
  LHighlight.Blinks := ABlinks;
  LHighlight.Color := if AColor = clDefault then STOCK_HIGHLIGHT_COLORS[ASource] else AColor;
  LHighlight.Source := ASource;
  LHighlight.StartAt := ANow;
  LHighlight.DurationMs := Max(ADurationMs, 0);
  LHighlight.Glyph := Copy(Trim(AGlyph), 1, 2);
  for var I := 0 to High(FHighlights) do
  begin
    if (FHighlights[I].Time = ATime) and (FHighlights[I].Effect = AEffect) and (FHighlights[I].Source = ASource) then
    begin
      FHighlights[I] := LHighlight;
      Exit;
    end;
  end;

  if Length(FHighlights) < MOST_HIGHLIGHTS then
  begin
    // 까닭의 차례대로: 뒤의 것이 위에 그려진다
    var LPlace := Length(FHighlights);
    while (LPlace > 0) and (FHighlights[LPlace - 1].Source > ASource) do
    begin
      Dec(LPlace);
    end;

    Insert(LHighlight, FHighlights, LPlace);
  end;
end;

procedure TStockScene.RemoveHighlights(ATime: Int64);
begin
  for var I := High(FHighlights) downto 0 do
  begin
    if FHighlights[I].Time = ATime then
    begin
      Delete(FHighlights, I, 1);
    end;
  end;
end;

procedure TStockScene.ClearHighlights;
begin
  FHighlights := nil;
end;

procedure TStockScene.ClearHighlights(ASource: TStockHighlightSource);
begin
  for var I := High(FHighlights) downto 0 do
  begin
    if FHighlights[I].Source = ASource then
    begin
      Delete(FHighlights, I, 1);
    end;
  end;
end;

function TStockScene.HasHighlights(ANow: Int64): Boolean;
begin
  for var I := High(FHighlights) downto 0 do
  begin
    if (FHighlights[I].DurationMs > 0) and (ANow - FHighlights[I].StartAt > FHighlights[I].DurationMs + HIGHLIGHT_FADE) then
    begin
      Delete(FHighlights, I, 1);
    end;
  end;

  Result := Length(FHighlights) > 0;
end;

function TStockScene.HighlightsMove: Boolean;
begin
  for var LHighlight in FHighlights do
  begin
    if LHighlight.Blinks or (LHighlight.DurationMs > 0) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TStockScene.HighlightAlpha(AIndex: Integer; ANow: Int64): Single;
begin
  if (AIndex < 0) or (AIndex > High(FHighlights)) then
  begin
    Exit(0);
  end;

  var LHighlight := FHighlights[AIndex];
  var LPassed := Max(0, ANow - LHighlight.StartAt);
  Result := 1;
  if (LHighlight.DurationMs > 0) and (LPassed > LHighlight.DurationMs) then
  begin
    Result := Max(0, 1 - (LPassed - LHighlight.DurationMs) / HIGHLIGHT_FADE);
  end;

  // 깜박임: 0.4 ~ 1.0
  if LHighlight.Blinks then
  begin
    Result := Result * (0.4 + 0.3 * (1 + Sin(2 * Pi * (LPassed mod HIGHLIGHT_BLINK) / HIGHLIGHT_BLINK)));
  end;
end;

procedure TStockScene.PaintHighlights(const ACanvas: TCanvasBase; const AMap: TStockMap; ANow: Int64);
begin
  for var I := 0 to High(FHighlights) do
  begin
    var LHighlight := FHighlights[I];
    if IsLater(LHighlight.Time) then
    begin
      Continue;
    end;

    var LPoint := Default(TStockPoint);
    LPoint.Time := LHighlight.Time;
    var LIndex := Round(AMap.BarOf(LPoint));
    if (LIndex < 0) or (LIndex >= FShown.Count) or (LIndex < Floor(FFirst)) or (LIndex > Ceil(FFirst + FVisible)) then
    begin
      Continue;
    end;

    var LAlpha := HighlightAlpha(I, ANow);
    if LAlpha < 0.05 then
    begin
      Continue;
    end;

    var LBar := BarAt(LIndex);
    var LX := Round(AMap.X(LIndex));
    var LWidth := Max(Round(AMap.Pitch * 0.7), 3);
    var LLeft := LX - LWidth div 2;
    var LTop := Round(AMap.Y(LBar.High));
    var LBottom := Round(AMap.Y(LBar.Low));
    var LInk := Ink(LHighlight.Color);
    case LHighlight.Effect of
      sheOutline:
        begin
          var LBox := TRectF.Create(LLeft - 3, LTop - 5, LLeft + LWidth + 3, LBottom + 5);
          ACanvas.FillRect(LBox, LInk.WithAlphaF(LAlpha * 0.18));
          ACanvas.StrokeRect(LBox, LInk.WithAlphaF(LAlpha), 3);
        end;
      sheFill:
        begin
          var LBox := TRectF.Create(LLeft - 2, LTop - 4, LLeft + LWidth + 2, LBottom + 4);
          ACanvas.FillRect(LBox, LInk.WithAlphaF(LAlpha * 0.55));
          ACanvas.StrokeRect(LBox, LInk.WithAlphaF(LAlpha), 1.5);
        end;
      sheRing:
        begin
          // 깜박이면 고리도 숨을 쉰다
          var LBeat: Single := if LHighlight.Blinks then
            0.4 + 0.3 * (1 + Sin(2 * Pi * (Max(0, ANow - LHighlight.StartAt) mod HIGHLIGHT_BLINK) / HIGHLIGHT_BLINK)) else 1;
          var LRadius := Round(LWidth * 1.5 + LBeat * 12);
          var LMiddle := (LTop + LBottom) / 2;
          ACanvas.BeginPath;
          for var K := 0 to 24 do
          begin
            var LAngle := K / 24 * 2 * Pi;
            if K = 0 then
            begin
              ACanvas.MoveTo(LX + Cos(LAngle) * LRadius, LMiddle + Sin(LAngle) * LRadius);
            end
            else
            begin
              ACanvas.LineTo(LX + Cos(LAngle) * LRadius, LMiddle + Sin(LAngle) * LRadius);
            end;
          end;

          ACanvas.StrokePath(LInk.WithAlphaF(LAlpha * 0.8), 5);
          ACanvas.StrokeRect(TRectF.Create(LLeft - 2, LTop - 4, LLeft + LWidth + 2, LBottom + 4), LInk.WithAlphaF(LAlpha), 2);
        end;
      sheMarker:
        begin
          var LAt := LTop - 16;
          ACanvas.FillCircle(LX, LAt, 11, LInk.WithAlphaF(LAlpha * 0.9));
          ACanvas.SetFont(FColors.FontName, FFontSize + 2, True);
          var LGlyph := if LHighlight.Glyph = '' then '★' else LHighlight.Glyph;
          var LSize := ACanvas.MeasureText(LGlyph);
          ACanvas.DrawText(LGlyph, LX - LSize.Width / 2, LAt - LSize.Height / 2, TColorArgb.White.WithAlphaF(LAlpha));
        end;
    end;
  end;
end;

procedure TStockScene.NoteTick(APrice, AVolume: Double; ANow: Int64);
const
  MOST = 12;
begin
  if IsNan(APrice) then
  begin
    Exit;
  end;

  // 쪽은 수량이 없는 체결도 잇는다
  if not IsNan(FLastTickPrice) and (APrice <> FLastTickPrice) then
  begin
    FLastTickUp := APrice > FLastTickPrice;
  end;

  FLastTickPrice := APrice;
  if IsNan(AVolume) or (AVolume <= 0) then
  begin
    Exit;
  end;

  if Length(FTickEffects) >= MOST then
  begin
    Delete(FTickEffects, 0, Length(FTickEffects) - MOST + 1);
  end;

  var LEffect: TStockTickEffect;
  LEffect.At := ANow;
  LEffect.Volume := AVolume;
  LEffect.IsUp := FLastTickUp;
  FTickEffects := FTickEffects + [LEffect];
end;

function TStockScene.HasTickEffects(ANow: Int64): Boolean;
begin
  var LSpan := EnsureRange(FTickEffectMs, 300, 5000);
  while (Length(FTickEffects) > 0) and (ANow - FTickEffects[0].At >= LSpan) do
  begin
    Delete(FTickEffects, 0, 1);
  end;

  Result := Length(FTickEffects) > 0;
end;

procedure TStockScene.ClearTickEffects;
begin
  FTickEffects := nil;
  FLastTickPrice := NaN;
end;

function TStockScene.TickEffectPlaces(ANow: Int64): TArray<TStockTickEffectPlace>;
const
  BASE = 8;
  TRAVEL = 22;
  APART = 12;
begin
  Result := nil;
  if (Length(FTickEffects) = 0) or (Length(FPanes) = 0) or (FShown.Count = 0) or (FKind in STOCK_TIMELESS_KINDS) then
  begin
    Exit;
  end;

  var LMap := FPanes[0].Map;
  var LLast := FShown.Count - 1;
  var LX := LMap.X(LLast);
  if (LX < LMap.Plot.Left) or (LX > LMap.Plot.Right) then
  begin
    Exit;
  end;

  var LBar := BarAt(LLast);
  var LAbove := LMap.Y(LBar.High);
  var LBelow := LMap.Y(LBar.Low);
  // 오늘의 봉이 있으면 그 몸통의 위아래에서 뜬다
  var LSlot: TRectF;
  var LCenter, LBodyWidth: Single;
  var LToday: TStockTodayBar;
  if TodayBarPlace(LSlot, LCenter, LBodyWidth) and TodayBar(LToday) then
  begin
    LX := LCenter;
    LAbove := LMap.Y(Max(LToday.Open, LToday.Close));
    LBelow := LMap.Y(Min(LToday.Open, LToday.Close));

    // 호가가 있으면 그 합계 글자의 바깥에서: 글자를 가리지 않는다
    var LBookBars := OrderBookBars;
    if LBookBars <> nil then
    begin
      var LAskAt, LBidAt: Single;
      var LAskLines, LBidLines: Integer;
      BookLabelPlaces(LBookBars, LAskAt, LAskLines, LBidAt, LBidLines);
      LX := (LBookBars[0].Rect.Left + LMap.Plot.Right) / 2;
      if LAskLines >= 0 then
      begin
        LAbove := if LAskLines = 0 then LAskAt else LAskAt - 7;
      end;

      if LBidLines >= 0 then
      begin
        LBelow := if LBidLines = 0 then LBidAt else LBidAt + (LBidLines - 1) * BOOK_LINE + 7;
      end;
    end;
  end;

  var LSpan := EnsureRange(FTickEffectMs, 300, 5000);
  // 새것이 봉에 가깝다: 같은 쪽의 앞엣것보다 APART 는 더 멀리
  var LPrevious: array[Boolean] of Single;
  LPrevious[False] := -APART;
  LPrevious[True] := -APART;
  for var I := High(FTickEffects) downto 0 do
  begin
    var LEffect := FTickEffects[I];
    var LPassed: Single := EnsureRange((ANow - LEffect.At) / LSpan, 0, 1);
    if LPassed >= 1 then
    begin
      Continue;
    end;

    var LPlace: TStockTickEffectPlace;
    LPlace.Rise := Max(BASE + TRAVEL * (1 - Sqr(1 - LPassed)), LPrevious[LEffect.IsUp] + APART);
    LPrevious[LEffect.IsUp] := LPlace.Rise;
    LPlace.Alpha := 1 - LPassed;
    LPlace.IsUp := LEffect.IsUp;
    LPlace.Text := FormatFloat('#,##0.########', LEffect.Volume);
    LPlace.X := LX;
    LPlace.Y := if LEffect.IsUp then LAbove - LPlace.Rise else LBelow + LPlace.Rise;
    Result := Result + [LPlace];
  end;
end;

procedure TStockScene.RenderGround(const ACanvas: TCanvasBase; const AArea: TRectF);
begin
  Refresh;
  FIndicators.ApplyPalette(TStockMAPalette.ForTheme(FColors));
  if not FIsClear then
  begin
    ACanvas.FillRect(AArea, Ink(FColors.Background));
  end;

  FMinimap := TRectF.Empty;
  var LArea := AArea;
  if FShowMinimap and (FShown.Count > 1) and (AArea.Height >= MINIMAP_LEAST) then
  begin
    LArea.Bottom := LArea.Bottom - MINIMAP_HEIGHT - MINIMAP_GAP;
  end;

  var LIds := PaneIds;
  var LFigures: TArray<TChartFigure> := nil;
  var LWeights: TArray<Single> := nil;
  try
    var LTimes := TimeTicks(LArea.Width);
    for var LId in LIds do
    begin
      LFigures := LFigures + [MakeFigure(LId, LTimes, LArea.Height / Length(LIds))];
      var LWeight: Single;
      if not FHeights.TryGetValue(LId, LWeight) then
      begin
        LWeight := if LId = PRICE_PANE then 4 else 1;
      end;

      LWeights := LWeights + [LWeight];
    end;

    // 오늘의 봉의 띠만큼 시간축이 뒤로 늘어난다. 영역의 너비는 값축의 이름에 달려 있어 먼저 재 본다
    var LWidth: Single := LArea.Width;
    if FShowTodayBar then
    begin
      for var LFigure in LFigures do
      begin
        LWidth := Min(LWidth, TChartPipeline.MeasureAt(LFigure, ACanvas, LArea).PlotRect.Width);
      end;
    end;

    var LSpan := SpanFor(LWidth);
    if FTodayBody > 0 then
    begin
      LTimes := TimeTicks(LArea.Width * FVisible / LSpan);
      for var LFigure in LFigures do
      begin
        LFigure.Layout.XAxis.SetRange(FFirst, FFirst + LSpan);
        if LTimes <> nil then
        begin
          LFigure.Layout.XAxis.Ticks := LTimes;
        end;
      end;
    end;

    var LInfos := TChartPanes.Render(LFigures, LWeights, ACanvas, LArea, 0);
    SetLength(FPanes, Length(LIds));
    for var I := 0 to High(LIds) do
    begin
      FPanes[I].Id := LIds[I];
      FPanes[I].Map.Bars := FShown;
      FPanes[I].Map.Plot := LInfos[I].PlotRect;
      FPanes[I].Map.First := FFirst;
      FPanes[I].Map.Last := FFirst + LSpan;
      FPanes[I].Map.Low := LInfos[I].YMin;
      FPanes[I].Map.High := LInfos[I].YMax;
      FPanes[I].Map.IsLog := LInfos[I].YAxisType = cpatLog;
    end;
  finally
    for var LFigure in LFigures do
    begin
      LFigure.Free;
    end;
  end;

  for var LPane in FPanes do
  begin
    ACanvas.PushClip(BarsPlot(LPane.Map.Plot));
    try
      if (LPane.Id = PRICE_PANE) and FShowProfile then
      begin
        PaintProfile(ACanvas, LPane.Map);
      end;

      case LPane.Id of
        PRICE_PANE: PaintBars(ACanvas, LPane.Map);
        VOLUME_PANE: PaintVolume(ACanvas, LPane.Map);
      else
        PaintLevels(ACanvas, LPane.Map, LPane.Id);
      end;

      for var LIndicator in IndicatorsOf(LPane.Id) do
      begin
        for var LSeries in LIndicator.Series do
        begin
          if not LSeries.Hidden then
          begin
            PaintSeries(ACanvas, LPane.Map, LSeries);
          end;
        end;
      end;

      if LPane.Id = PRICE_PANE then
      begin
        PaintCompares(ACanvas, LPane.Map);
        PaintDrawings(ACanvas);
        PaintMarks(ACanvas, LPane.Map);
        if FShowExtremes then
        begin
          PaintExtremes(ACanvas, LPane.Map);
        end;
      end;
    finally
      ACanvas.PopClip;
    end;

    ACanvas.PushClip(LPane.Map.Plot);
    try
      if LPane.Id = PRICE_PANE then
      begin
        PaintTodayBar(ACanvas, LPane.Map);
        PaintOrderBook(ACanvas, LPane.Map);
      end
      else if LPane.Id = VOLUME_PANE then
      begin
        PaintTodaySides(ACanvas);
      end;

      // 십자선이 켜져 있으면 값이 십자선을 따라다닌다: RenderOver 가 그린다
      if not FCross.IsOn then
      begin
        PaintLegend(ACanvas, LPane);
      end;
    finally
      ACanvas.PopClip;
    end;
  end;

  PaintSession(ACanvas);
  PaintLongerBars(ACanvas);
  PaintAutoLevels(ACanvas);
  PaintAutoTrends(ACanvas);
  PaintPriceLines(ACanvas, LArea);
  PaintAlerts(ACanvas, LArea);
  PaintLastPrice(ACanvas, LArea);
  PaintLimitGauge(ACanvas);
  PaintReplay(ACanvas);
  if LArea.Bottom < AArea.Bottom then
  begin
    PaintMinimap(ACanvas, LArea.Bottom + MINIMAP_GAP);
  end;
end;

function TStockScene.PaneAt(AX, AY: Single): Integer;
begin
  for var I := 0 to High(FPanes) do
  begin
    if FPanes[I].Map.Plot.Contains(TPointF.Create(AX, AY)) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TStockScene.DrawingAt(AX, AY: Single; out APoint: Integer): TStockDrawing;
begin
  APoint := -1;
  Result := nil;
  if (PaneAt(AX, AY) <> 0) or (AX > BarsRight) then
  begin
    Exit;
  end;

  // 고른 것의 점이 먼저다: 다른 선이 그 위를 지나도 집을 수 있어야 한다
  if (FSelected <> nil) and FShapes.ContainsKey(FSelected) and (FSelected.Kind <> dkFreehand) then
  begin
    for var I := 0 to High(FSelected.Points) do
    begin
      var LAt := FPanes[0].Map.PointOf(FSelected.Points[I]);
      if Hypot(LAt.X - AX, LAt.Y - AY) <= 7 then
      begin
        APoint := I;
        Exit(FSelected);
      end;
    end;
  end;

  for var I := FDrawings.Count - 1 downto 0 do
  begin
    var LShape: TStockShape;
    if FShapes.TryGetValue(FDrawings[I], LShape) and LShape.IsAt(AX, AY, 5) then
    begin
      Exit(FDrawings[I]);
    end;
  end;
end;

function PlotsOf(const APanes: TArray<TStockPane>): TArray<TRectF>;
begin
  SetLength(Result, Length(APanes));
  for var I := 0 to High(APanes) do
  begin
    Result[I] := APanes[I].Map.Plot;
  end;
end;

function TStockScene.SplitterAt(AX, AY: Single): Integer;
begin
  Result := TChartPanes.SplitterAt(PlotsOf(FPanes), AX, AY);
end;

procedure TStockScene.DragSplitter(AUpper: Integer; AY: Single);
begin
  // 지금의 높이가 비중이다
  var LPlots := PlotsOf(FPanes);
  var LWeights: TArray<Single>;
  SetLength(LWeights, Length(LPlots));
  for var I := 0 to High(LPlots) do
  begin
    LWeights[I] := LPlots[I].Height;
  end;

  LWeights := TChartPanes.DragSplitter(LPlots, LWeights, AUpper, AY);
  for var I := 0 to High(LWeights) do
  begin
    FHeights.AddOrSetValue(FPanes[I].Id, LWeights[I]);
  end;
end;

function TStockScene.ToJson: string;
begin
  var LJson := TJsonObject.Create;
  try
    LJson.S['kind'] := STOCK_CHART_KIND_NAMES[FKind];
    if FFrame <> stfTick then
    begin
      LJson.S['frame'] := STOCK_FRAME_NAMES[FFrame];
      LJson.I['frameCount'] := FFrameCount;
    end;

    LJson.B['log'] := FIsLog;
    LJson.B['volume'] := FShowVolume;
    if FBoxSize > 0 then
    begin
      LJson.F['boxSize'] := FBoxSize;
    end;

    if FReversalBoxes <> 3 then
    begin
      LJson.I['reversalBoxes'] := FReversalBoxes;
    end;

    if FSwingPercent <> 5 then
    begin
      LJson.F['swingPercent'] := FSwingPercent;
    end;

    if FShowExtremes then
    begin
      LJson.B['extremes'] := True;
    end;

    if FShowMinimap then
    begin
      LJson.B['minimap'] := True;
    end;

    if FLongerBars <> '' then
    begin
      LJson.S['longerBars'] := FLongerBars;
    end;

    if FShowTodayBar then
    begin
      LJson.B['todayBar'] := True;
    end;

    if not FShowTodayVolume then
    begin
      LJson.B['todayVolume'] := False;
    end;

    if FShowLastChange then
    begin
      LJson.B['lastChange'] := True;
    end;

    if FShowAutoLevels then
    begin
      LJson.B['autoLevels'] := True;
    end;

    if FShowAutoTrends then
    begin
      LJson.B['autoTrends'] := True;
    end;

    if FShowBarTip then
    begin
      LJson.B['barTip'] := True;
    end;

    if FShowLimitGauge then
    begin
      LJson.B['limitGauge'] := True;
    end;

    if FShowProfile then
    begin
      LJson.B['profile'] := True;
      LJson.I['profileRows'] := FProfileRows;
    end;

    TStockSettings.Save(Self, LJson, [ojSkipDefaults]);
    Result := LJson.ToJSON(False);
  finally
    LJson.Free;
  end;
end;

procedure TStockScene.ClearDrawings;
begin
  FSelected := nil;
  FShapes.Clear;
  FDrawings.Clear;
end;

procedure TStockScene.LoadJson(const AText: string);
begin
  var LParsed: TJsonBaseObject := nil;
  try
    LParsed := TJsonObject.Parse(AText);
  except
    on E: EJsonParserException do
      raise EArgumentException.Create(E.Message);
  end;

  try
    if not (LParsed is TJsonObject) then
    begin
      raise EArgumentException.Create('JSON');
    end;

    var LJson := TJsonObject(LParsed);
    for var LKind := Low(TStockChartKind) to High(TStockChartKind) do
    begin
      if SameText(LJson.S['kind'], STOCK_CHART_KIND_NAMES[LKind]) then
      begin
        Kind := LKind;
      end;
    end;

    var LFrame := stfTick;
    for var LEach := Low(TStockTimeFrame) to High(TStockTimeFrame) do
    begin
      if SameText(LJson.S['frame'], STOCK_FRAME_NAMES[LEach]) then
      begin
        LFrame := LEach;
      end;
    end;

    Frame := LFrame;
    FrameCount := LJson.I['frameCount'];
    FIsLog := LJson.B['log'];
    FShowVolume := not LJson.Contains('volume') or LJson.B['volume'];
    BoxSize := LJson.F['boxSize'];
    ReversalBoxes := if LJson.Contains('reversalBoxes') then LJson.I['reversalBoxes'] else 3;
    SwingPercent := if LJson.Contains('swingPercent') then LJson.F['swingPercent'] else 5;

    LongerBars := LJson.S['longerBars'];
    FShowMinimap := LJson.B['minimap'];
    FShowExtremes := LJson.B['extremes'];
    FShowTodayBar := LJson.B['todayBar'];
    FShowTodayVolume := not LJson.Contains('todayVolume') or LJson.B['todayVolume'];
    FShowLastChange := LJson.B['lastChange'];
    FShowAutoLevels := LJson.B['autoLevels'];
    FShowAutoTrends := LJson.B['autoTrends'];
    FShowBarTip := LJson.B['barTip'];
    FShowLimitGauge := LJson.B['limitGauge'];
    FShowProfile := LJson.B['profile'];
    FProfileRows := if LJson.Contains('profileRows') then EnsureRange(LJson.I['profileRows'], 2, 200) else 24;

    // 적히지 않은 것은 처음 상태다
    FIndicators.Clear;
    FHeights.Clear;
    FPriceLines := nil;
    FMarks := nil;
    FAlerts.Clear;
    ClearDrawings;
    FSession := TStockSession.None;
    FLevelParams := TStockLevelParams.Default;
    FTrendParams := TStockLevelParams.TrendDefault;
    var LProblems: TJsonProblems := nil;
    var LHandled: TArray<string> := nil;
    TStockSettings.Apply(Self, LJson, [], LProblems, LHandled);
  finally
    LParsed.Free;
  end;
end;
{$ENDREGION}

initialization
  SceneResStrings[0].Res := @SStockVolume; SceneResStrings[0].Name := 'SStockVolume';
  SceneResStrings[1].Res := @SStockBarFmt; SceneResStrings[1].Name := 'SStockBarFmt';
  SceneResStrings[2].Res := @SStockHighest; SceneResStrings[2].Name := 'SStockHighest';
  SceneResStrings[3].Res := @SStockLowest; SceneResStrings[3].Name := 'SStockLowest';
  SceneResStrings[4].Res := @SStockTipOpen; SceneResStrings[4].Name := 'SStockTipOpen';
  SceneResStrings[5].Res := @SStockTipHigh; SceneResStrings[5].Name := 'SStockTipHigh';
  SceneResStrings[6].Res := @SStockTipLow; SceneResStrings[6].Name := 'SStockTipLow';
  SceneResStrings[7].Res := @SStockTipClose; SceneResStrings[7].Name := 'SStockTipClose';
  SceneResStrings[8].Res := @SStockTipChange; SceneResStrings[8].Name := 'SStockTipChange';
  SceneResStrings[9].Res := @SStockSupport; SceneResStrings[9].Name := 'SStockSupport';
  SceneResStrings[10].Res := @SStockResistance; SceneResStrings[10].Name := 'SStockResistance';
  SceneResStrings[11].Res := @SStockTrend; SceneResStrings[11].Name := 'SStockTrend';
  SceneResStrings[12].Res := @SStockSessionOpen; SceneResStrings[12].Name := 'SStockSessionOpen';
  SceneResStrings[13].Res := @SStockSessionClose; SceneResStrings[13].Name := 'SStockSessionClose';
  SceneResStrings[14].Res := @SStockUpperLimit; SceneResStrings[14].Name := 'SStockUpperLimit';
  SceneResStrings[15].Res := @SStockLowerLimit; SceneResStrings[15].Name := 'SStockLowerLimit';
  SceneResStrings[16].Res := @SStockAlert; SceneResStrings[16].Name := 'SStockAlert';
  SceneResStrings[17].Res := @SStockAlertAboveFmt; SceneResStrings[17].Name := 'SStockAlertAboveFmt';
  SceneResStrings[18].Res := @SStockAlertBelowFmt; SceneResStrings[18].Name := 'SStockAlertBelowFmt';
  SceneResStrings[19].Res := @SStockAlertCrossUpFmt; SceneResStrings[19].Name := 'SStockAlertCrossUpFmt';
  SceneResStrings[20].Res := @SStockAlertCrossDownFmt; SceneResStrings[20].Name := 'SStockAlertCrossDownFmt';
  SceneResStrings[21].Res := @SStockReplay; SceneResStrings[21].Name := 'SStockReplay';
  RegisterLangStrings('Stock.Scene', SceneResStrings);

finalization
  UnregisterLangStrings(SceneResStrings);

end.
