/// <summary>주식 차트 컨트롤 — 봉, 거래량, 지표와 그리기 도구. 그림은 Stock.Scene 이 그린다.</summary>
unit Vcl.StockChart;

interface

{$REGION 'uses'}
uses
  System.Types,
  System.Classes,
  System.SysUtils,
  System.Math,
  System.Json,
  System.ObjectJson,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Controls,
  Vcl.Graphics,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.ChartControl,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.EditTarget,
  Vcl.ActionTargets,
  Stock.Types,
  Stock.Bars,
  Stock.Map,
  Stock.Indicators,
  Stock.Drawings,
  Stock.Alerts,
  Stock.Scene,
  Stock.Replay,
  Stock.Levels;
{$ENDREGION}

type
  TStockDrawingEvent = procedure(ASender: TObject; ADrawing: TStockDrawing) of object;
  /// <summary>체결 하나가 어떻게 들어갔는지: 버림(잘못된 값, 이미 지난 봉의 늦은 체결), 마지막 봉에 더함, 새 봉을 시작함.</summary>
  TStockTickResult = (strIgnored, strUpdated, strAppended);
  /// <summary>가격선이 옮겨졌을 때. AIndex 는 Scene.PriceLines 의 번호.</summary>
  TStockPriceLineEvent = procedure(ASender: TObject; AIndex: Integer) of object;

  /// <summary>알림이 울렸을 때. 소리나 메시지는 여기서 낸다.</summary>
  TStockAlertEvent = procedure(ASender: TObject; const AHit: TStockAlertHit) of object;

  /// <summary>주식 차트. 휠로 넓히고 좁히며, 끌어서 옮긴다. 영역의 경계도 끈다.</summary>
  /// <remarks>글쇠: 왼쪽·오른쪽 옮기기, +·- 넓히고 좁히기, Home·End 처음과 끝, Delete 고른 도구 지우기, Esc 그만두기.</remarks>
  [ComponentPlatforms(pfidWindows)]
  TStockChart = class(TChartControl, IAccessibleControl, IViewTarget, IEditTarget, IExportTarget, IJsonExtras)
  private type
    TDragMode = (sdmNone, sdmPan, sdmSplitter, sdmDrawing, sdmPlacing, sdmPriceLine, sdmMinimap);
  private
    FScene: TStockScene;
    FIndicatorList: TStrings;
    FInteractive: Boolean;
    FChartMenu: Boolean;
    { PopupMenu 가 없을 때 띄우는 것(TPopupMenu) }
    FOwnMenu: TComponent;
    FShowCrosshair: Boolean;
    FThemeColors: Boolean;
    FMode: TDragMode;
    FDownAt, FLastAt: TPointF;
    FSplitter: Integer;
    FHeldPoint: Integer;
    FHeldStart: TStockPoints;
    FIsDrawing: Boolean;
    FDrawingKind: TStockDrawingKind;
    { 점을 찍는 중인 도구 }
    FPlacing: TStockDrawing;
    FOnDrawn: TStockDrawingEvent;
    FOnViewChanged: TNotifyEvent;
    FMovablePriceLines: Boolean;
    FShowTickEffect: Boolean;
    FTickAnimation: Integer;
    FTickFrameAt: Int64;
    FRegularOnly: Boolean;
    FHeldLine: Integer;
    { 바꿔 놓은 커서(crDefault 이면 바꾸지 않았다) }
    FOverCursor: TCursor;
    FMinimapPart: TStockMinimapPart;
    FHeldFirst, FHeldCount: Double;
    FPlainCursor: TCursor;
    FOnPriceLineMoved: TStockPriceLineEvent;
    FReplay: TStockReplay;
    FOnReplay: TNotifyEvent;
    FHighlightAlerts: Boolean;
    FOnAlert: TStockAlertEvent;
    procedure CheckAlerts;
    procedure ReplayChanged(ASender: TObject);
    function GetAlerts: TStockAlerts;
    function GetShowMinimap: Boolean;
    procedure SetShowMinimap(AValue: Boolean);
    procedure DragMinimap(AX: Single);
    function GetLongerBars: string;
    procedure SetLongerBars(const AValue: string);
    procedure TakeThemeColors;
    function GetTickEffectMs: Integer;
    procedure SetTickEffectMs(AValue: Integer);
    procedure AnimateTicks;
    procedure BarsChanged(ASender: TObject; AChange: TStockBarStoreChange; AFromIndex, AToIndex: Integer);
    procedure IndicatorListChanged(ASender: TObject);
    function GetBars: TStockBars;
    function GetIndicators: TStockIndicatorManager;
    function GetDrawings: TStockDrawings;
    function GetSelected: TStockDrawing;
    procedure SetSelected(AValue: TStockDrawing);
    function GetKind: TStockChartKind;
    procedure SetKind(AValue: TStockChartKind);
    function GetFrame: TStockTimeFrame;
    procedure SetFrame(AValue: TStockTimeFrame);
    function GetFrameCount: Integer;
    procedure SetFrameCount(AValue: Integer);
    function GetLogScale: Boolean;
    procedure SetLogScale(AValue: Boolean);
    function GetShowVolume: Boolean;
    procedure SetShowVolume(AValue: Boolean);
    function GetSession: TStockSession;
    procedure SetSession(const AValue: TStockSession);
    function GetShowSessionShade: Boolean;
    procedure SetShowSessionShade(AValue: Boolean);
    function GetShowSessionPrices: Boolean;
    procedure SetShowSessionPrices(AValue: Boolean);
    function GetShowLimitGauge: Boolean;
    procedure SetShowLimitGauge(AValue: Boolean);
    function GetShowAutoTrends: Boolean;
    procedure SetShowAutoTrends(AValue: Boolean);
    function GetTrendParams: TStockLevelParams;
    procedure SetTrendParams(const AValue: TStockLevelParams);
    function GetShowAutoLevels: Boolean;
    procedure SetShowAutoLevels(AValue: Boolean);
    function GetLevelParams: TStockLevelParams;
    procedure SetLevelParams(const AValue: TStockLevelParams);
    function GetShowLastChange: Boolean;
    procedure SetShowLastChange(AValue: Boolean);
    function GetShowBarTip: Boolean;
    procedure SetShowBarTip(AValue: Boolean);
    function GetShowTodayBar: Boolean;
    function GetShowTodayVolume: Boolean;
    procedure SetShowTodayBar(AValue: Boolean);
    procedure SetShowTodayVolume(AValue: Boolean);
    function GetShowExtremes: Boolean;
    procedure SetShowExtremes(AValue: Boolean);
    function GetShowVolumeProfile: Boolean;
    procedure SetShowVolumeProfile(AValue: Boolean);
    function GetProfileRows: Integer;
    procedure SetProfileRows(AValue: Integer);
    function GetBoxSize: Double;
    procedure SetBoxSize(AValue: Double);
    function IsBoxSizeStored: Boolean;
    function GetReversalBoxes: Integer;
    procedure SetReversalBoxes(AValue: Integer);
    function GetSwingPercent: Double;
    procedure SetSwingPercent(AValue: Double);
    function IsSwingPercentStored: Boolean;
    function GetPriceFormat: string;
    procedure SetPriceFormat(const AValue: string);
    function GetColors: TStockColors;
    procedure SetColors(const AValue: TStockColors);
    function GetBarStyle: TStockBarStyle;
    procedure SetBarStyle(const AValue: TStockBarStyle);
    procedure SetIndicatorList(AValue: TStrings);
    procedure SetShowCrosshair(AValue: Boolean);
    procedure SetThemeColors(AValue: Boolean);
    function LogicalOf(AX, AY: Integer): TPointF;
    procedure ShowCross(const AAt: TPointF; AIsOn: Boolean);
    procedure ViewChanged;
    procedure PlacePoint(const AAt: TPointF);
    procedure FinishDrawing;
    procedure PaintStill(const ACanvas: TCanvasBase);
    function StillBitmap(AScale: Single): TD2DBitmapCanvas;
    procedure WMEraseBkgnd(var AMessage: TWMEraseBkgnd); message WM_ERASEBKGND;
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
  protected
    procedure ThemeChanged; override;
    procedure ChangeScale(M, D: Integer; AIsDpiChange: Boolean); override;
    function UsesStyleFont: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure PaintGround(const ACanvas: TCanvasBase; AWidth, AHeight: Single); override;
    procedure PaintOver(const ACanvas: TCanvasBase; AWidth, AHeight: Single); override;
    function HasOver: Boolean; override;
    function NeedsGround: Boolean; override;
    function GroundColor: TColor; override;
    procedure Resize; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure DoContextPopup(AMousePos: TPoint; var AHandled: Boolean); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>체결 하나를 마지막 봉에 더하거나 새 봉을 시작한다.</summary>
    /// <returns>버렸는지, 마지막 봉에 더했는지, 새 봉을 시작했는지.</returns>
    /// <remarks>봉의 기간은 있는 봉들의 간격이다. 봉이 둘보다 적으면 1분.
    ///   <para>주의: 지난 봉은 고치지 않는다. 마지막 봉보다 이른 기간의 체결은 버린다 — 빠진 체결은 봉을 다시 받아
    ///   <c>Bars</c> 에 넣어 고친다. 가격이 0 이하이거나 수가 아니면, 거래량이 음수이면 버린다.</para></remarks>
    function AddTick(ATime: TDateTime; APrice: Double; AVolume: Double = 0): TStockTickResult;
    /// <summary>호가 잔량을 넘긴다. 오늘의 봉(ShowTodayBar) 오른쪽에 단계마다 가로 막대로 그려진다.</summary>
    /// <param name="AAsks">파는 쪽. 낮은 값부터.</param>
    /// <param name="ABids">사는 쪽. 높은 값부터.</param>
    /// <remarks>막대의 위아래에 쪽마다의 합계와 앞서 넘긴 것에서 달라진 양이, 왼쪽에 두 합계의 비율이 그려진다.
    ///   <para>주의: ShowTodayBar 가 켜져 있고 하루 안의 봉을 볼 때만 보인다. 받아 오는 일은 부르는 쪽의 몫이다.</para></remarks>
    procedure SetOrderBook(const AAsks, ABids: TStockBookLevels);
    procedure ClearOrderBook;
    /// <summary>오늘의 상한가와 하한가를 넘긴다. 그 값이 보이는 범위에 들면 선이 그어지고, ShowLimitGauge 를 켜면 범위 밖이어도
    ///   지금 값이 둘 사이의 어디인지 보인다.</summary>
    /// <param name="AUpper">상한가. 0 이하이거나 NaN 이면 없는 것이다.</param>
    /// <param name="ALower">하한가. 마찬가지.</param>
    /// <remarks>값은 종목과 날마다 다르므로 부르는 쪽이 받아 온 것을 넘긴다(차트가 어림하지 않는다). 설정 JSON 에는 들지 않는다.
    ///   <para>주의: 종목이나 날이 바뀌면 다시 넘기거나 ClearPriceLimits 로 지운다. 값축의 범위는 이 값에 맞춰 넓어지지 않는다.</para></remarks>
    procedure SetPriceLimits(AUpper, ALower: Double);
    procedure ClearPriceLimits;
    /// <summary>지금 그리는 봉에서 찾은 지지·저항선(값이 낮은 것부터). ShowAutoLevels 가 꺼져 있어도 찾는다.</summary>
    function AutoLevels: TArray<TStockLevel>;
    /// <summary>지지·저항을 찾는 조건: 꺾였다고 보는 되돌림, 같은 가격대로 묶는 거리, 닿아야 하는 횟수, 선의 수, 볼 봉의 수.</summary>
    /// <remarks>주의: 기본값(되돌림 3%)은 일봉에 맞춘 것이다. 분봉은 작게(0.3 안팎), 주봉·월봉은 크게 주지 않으면 선이 없거나
    ///   쏟아진다.</remarks>
    property LevelParams: TStockLevelParams read GetLevelParams write SetLevelParams;
    /// <summary>정규장의 시간(기본은 정해지지 않음). TStockSession.Korea 나 Make 로 준다. 정해 두면 ShowLastChange 가 앞 날의
    ///   장중 마지막 종가에 견주고, AddTick 이 종가 단일가 체결을 마지막 장중 봉에 합친다.</summary>
    /// <remarks>주의: 봉의 시각을 그대로 읽으므로 봉이 그 시장의 현지 시각이어야 한다. 끝이 시작보다 이르면 자정을
    ///   넘는 장이고(Make(18, 0, 5, 0)), 오늘의 봉·등락률·일봉 이상의 묶음이 장이 시작한 날을 하루로 센다.</remarks>
    property Session: TStockSession read GetSession write SetSession;
    /// <summary>지금 그리는 봉에서 찾은, 아직 뚫리지 않은 추세선(지지 하나, 저항 하나까지).</summary>
    function AutoTrends: TArray<TStockTrendLine>;
    /// <summary>추세선을 찾는 조건: 꺾였다고 보는 되돌림, 선에 닿았다고 보는 거리, 닿아야 하는 횟수, 볼 봉의 수.</summary>
    /// <remarks>주의: 기본값(되돌림 3%)은 일봉에 맞춘 것이다. MaxCount 와 RangePercent 는 쓰지 않는다.</remarks>
    property TrendParams: TStockLevelParams read GetTrendParams write SetTrendParams;
    /// <summary>봉 하나를 눈에 띄게 한다 — 알림이나 신호가 난 봉 따위. 테두리, 채움, 봉 위의 동그란 표, 봉을 두른 고리 가운데
    ///   하나로, 그대로 두거나 깜박이게 한다. 같은 봉에 같은 까닭과 방법이 이미 있으면 그것을 바꾼다.</summary>
    /// <param name="ATime">봉의 시각. 더 긴 기간으로 묶어 보면 그 시각이 든 봉이다.</param>
    /// <param name="ADurationMs">이만큼 지나면 5초에 걸쳐 흐려지다 없어진다. 0 이면 지울 때까지 있다.</param>
    /// <param name="AColor">clDefault 이면 까닭마다 정해진 색.</param>
    /// <param name="AGlyph">동그란 표(sheMarker) 안의 글자. 비우면 ★.</param>
    /// <param name="ASource">까닭. 한 봉에 여럿이면 알림이 맨 위에, AI·신호·검색·사용자·매매·저절로의 차례로 그 아래에 그린다.</param>
    /// <remarks>주의: Windows 의 애니메이션 효과가 꺼져 있으면 깜박이지 않고 그대로 보이며, 흐려지는 것은 다시 그려질 때만
    ///   나아간다. 그림 파일(SaveToPng·SaveToSvg)에는 들지 않는다.</remarks>
    procedure HighlightBar(ATime: TDateTime; AEffect: TStockHighlightEffect; AColor: TColor; ABlinks: Boolean = False;
      ADurationMs: Integer = 0; const AGlyph: string = ''; ASource: TStockHighlightSource = shsUser);
    /// <summary>그 봉을 눈에 띄게 한 것을 모두 지운다.</summary>
    procedure RemoveHighlight(ATime: TDateTime);
    procedure ClearHighlights; overload;
    /// <summary>그 까닭으로 눈에 띄게 한 것만 모두 지운다.</summary>
    procedure ClearHighlights(ASource: TStockHighlightSource); overload;
    /// <summary>마지막 봉 ACount 개를 보인다. 0 이면 모두.</summary>
    procedure ShowLast(ACount: Integer);

    /// <summary>도구를 그리기 시작한다 — 다음 누름부터 점을 찍는다.</summary>
    procedure StartDrawing(AKind: TStockDrawingKind);
    /// <summary>그리기를 그만둔다. 찍던 도구는 버린다.</summary>
    procedure CancelDrawing;
    /// <summary>고른 도구를 지운다. 잠근 것은 그대로다.</summary>
    procedure DeleteSelected;
    /// <summary>지표나 그린 것의 값을 고친 뒤에 부른다.</summary>
    procedure Changed;
    /// <summary>봉에 표시를 붙인다 — 산 자리(위를 가리키는 세모), 판 자리(아래를 가리키는 세모), 메모(점).</summary>
    /// <param name="ATime">봉의 시각(yyyymmddhhnnss).</param>
    /// <param name="APrice">표시가 가리키는 값. 주지 않으면 봉의 저가(산 자리)나 고가.</param>
    procedure AddMark(ATime: Int64; AKind: TStockMarkKind; const AText: string = ''; APrice: Double = NaN);
    procedure ClearMarks;
    /// <summary>값 하나를 가로지르는 선(매입가·목표가 따위)을 더한다. 이름은 왼쪽에, 값은 값축에 적힌다.</summary>
    procedure AddPriceLine(APrice: Double; const AText: string = ''; AColor: TColor = clNone);
    procedure ClearPriceLines;
    /// <summary>가격 알림을 건다. 마지막 종가보다 높은 값이면 그 이상, 낮은 값이면 그 이하가 될 때 OnAlert 가 한 번 난다.
    ///   쪽을 정하려면 Scene.AddAlert.</summary>
    /// <remarks>울린 알림은 흐려진 채 남고, RearmAlert 하면 다시 듣는다. Bars.SetData 로 봉을 통째로 바꾼 때에는 판정하지 않는다.</remarks>
    function AddAlert(APrice: Double; const AText: string = ''): TStockAlert;
    /// <summary>지표 알림을 건다: <c>AddIndicatorAlert('RSI', '', saoCrossDown, 30)</c>. 조건에 맞는 봉마다 한 번 난다.</summary>
    /// <param name="AOutput">지표의 어느 값인지(MACD 의 Signal 따위). 비면 첫째 것.</param>
    /// <param name="AOther">교차에서 AValue 대신 견줄 같은 지표의 다른 값.</param>
    /// <remarks>주의: 그 지표가 차트에 있어야 한다. 없는 지표나 값의 이름이면 EArgumentException.</remarks>
    function AddIndicatorAlert(const AIndicator, AOutput: string; AOp: TStockAlertOp; AValue: Double; const AOther: string = '';
      const AText: string = ''): TStockAlert;
    procedure RearmAlert(AAlert: TStockAlert);
    procedure RemoveAlert(AAlert: TStockAlert);
    procedure ClearAlerts;
    /// <summary>견줄 종목을 더한다 — 종가를 선으로 가격 위에 겹치고, 보이는 첫 봉부터의 등락률을 이름 옆에 적는다.</summary>
    procedure AddCompare(const AName: string; const ABars: TStockBarArray; AColor: TColor = clNone);
    procedure ClearCompares;

    /// <summary>설정, 지표, 그린 것을 JSON 으로. 키는 속성의 이름이다. 기본값인 것도 적으므로 읽으면 지금 상태로 돌아온다.</summary>
    /// <remarks>봉과 견주는 종목, 봉 강조, 호가는 들지 않는다. 컨트롤의 자리와 Visible·Enabled·Hint 처럼 차트의 것이 아닌
    ///   속성도 뺀다. 기본값과 다른 것만 적으려면 <c>TObjectJson.Save(Chart)</c>.</remarks>
    function SettingsToJson: string;
    /// <summary>JSON 에 적힌 설정만 바꾼다. 하나가 틀려도 나머지는 들어간다.</summary>
    /// <returns>읽지 못한 것(없는 키, 맞지 않는 값). 모두 들어갔으면 빈 배열.</returns>
    /// <remarks>JSON 객체가 아니면 EArgumentException 을 내고 아무것도 바꾸지 않는다. 예전 판이 적은 것(<c>kind</c>, <c>log</c>,
    ///   <c>volume</c> …)도 읽는다 — 그때는 적히지 않은 것을 기본값으로 되돌린다.</remarks>
    function LoadSettings(const AJson: string): TJsonProblems;
    { IJsonExtras: 속성 하나로 적히지 않는 것. 하는 일은 Stock.Settings 에 있다 }
    procedure SaveJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions);
    procedure ApplyJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions; var AProblems: TJsonProblems;
      var AHandledKeys: TArray<string>);

    /// <summary>십자선과 고른 표시 없이 PNG 로 적는다.</summary>
    procedure SaveToPng(const AFileName: string; AScale: Single = 1);
    procedure SaveToSvg(const AFileName: string);
    procedure CopyToClipboard(AScale: Single = 1);

    { IViewTarget }
    function CanView(ACommand: TViewCommand): Boolean;
    procedure ExecuteView(ACommand: TViewCommand);
    { IEditTarget }
    function CanCut: Boolean;
    function CanCopy: Boolean;
    function CanPaste: Boolean;
    function CanDelete: Boolean;
    function CanSelectAll: Boolean;
    procedure EditCut;
    procedure EditCopy;
    procedure EditPaste;
    procedure EditDelete;
    procedure EditSelectAll;
    { IExportTarget }
    function CanExport(AFormat: TExportFormat): Boolean;
    procedure ExportFile(AFormat: TExportFormat; const AFileName: string);
    { IAccessibleControl: 그림 하나, 값은 마지막 봉 }
    function UIARole: TUIARole;
    function UIAName: string;
    function UIAValue: string;
    function UIAPatterns: TUIAPatterns;
    function UIAEnabled: Boolean;
    procedure UIAInvoke;
    function UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);

    /// <summary>봉. 넣거나 고치면 다시 그린다.</summary>
    property Bars: TStockBars read GetBars;
    property Indicators: TStockIndicatorManager read GetIndicators;
    property Drawings: TStockDrawings read GetDrawings;
    /// <summary>다시 보기 — 지난 봉을 하나씩 다시 보인다: <c>Replay.Start(100); Replay.Play;</c>. 그동안 왼쪽·오른쪽 글쇠는
    ///   한 봉 앞뒤로, 사이띄개는 재생과 멈춤이다.</summary>
    property Replay: TStockReplay read FReplay;
    /// <summary>걸어 둔 알림. 값을 고쳤으면 Changed 를 부른다.</summary>
    property Alerts: TStockAlerts read GetAlerts;
    /// <summary>고른 도구. 없으면 nil.</summary>
    property Selected: TStockDrawing read GetSelected write SetSelected;
    property IsDrawing: Boolean read FIsDrawing;
    /// <summary>배색. 넣으면 ThemeColors 가 꺼진다.</summary>
    property Colors: TStockColors read GetColors write SetColors;
    property BarStyle: TStockBarStyle read GetBarStyle write SetBarStyle;
    property Scene: TStockScene read FScene;
  published
    property Kind: TStockChartKind read GetKind write SetKind default sckCandle;
    /// <summary>봉을 묶을 기간. stfTick 이면 넣은 봉 그대로.</summary>
    property Frame: TStockTimeFrame read GetFrame write SetFrame default stfTick;
    /// <summary>초와 분에서 묶을 수 — 5분봉은 5.</summary>
    property FrameCount: Integer read GetFrameCount write SetFrameCount default 1;
    /// <summary>봉 뒤에 옅게 겹쳐 그릴 더 긴 기간의 봉. 쉼표로 나눈다: 5분봉에 <c>30m, 1h</c>, 일봉에 <c>1w, 1mo</c>.</summary>
    /// <remarks>단위는 s 초, m 분, h 시간, d 일, w 주, mo 달, y 해이고 일 이상은 하나씩만 된다. 읽지 못하면 EArgumentException.
    ///   지금 보는 봉보다 길지 않은 기간과 렌코·삼선전환·카기·점수도에서는 그려지지 않는다.</remarks>
    property LongerBars: string read GetLongerBars write SetLongerBars;
    property LogScale: Boolean read GetLogScale write SetLogScale default False;
    property ShowVolume: Boolean read GetShowVolume write SetShowVolume default True;
    /// <summary>맨 아래에 전체 기간을 작게 보이는 띠를 둘지(기본 끔). 표시된 범위를 끌면 옮겨지고, 그 끝을 끌면 넓어지거나
    ///   좁아지며, 바깥을 누르면 그리로 간다.</summary>
    /// <remarks>주의: 차트의 높이가 240 보다 낮으면 보이지 않는다. 그림 파일(SaveToPng·SaveToSvg)과 복사에는 들지 않는다.</remarks>
    property ShowMinimap: Boolean read GetShowMinimap write SetShowMinimap default False;
    /// <summary>보이는 봉의 최고가와 최저가에 이름표를 단다.</summary>
    property ShowExtremes: Boolean read GetShowExtremes write SetShowExtremes default False;
    /// <summary>하루 안의 봉(분봉 따위)을 볼 때 가격 영역의 오른쪽 끝에 오늘 하루를 큰 봉 하나로 그릴지(기본 끔).
    ///   고가와 저가에는 값과 처음 나온 시각이 붙고, 앞 봉의 종가에서 지금 값까지는 진한 색으로 덧칠된다.</summary>
    /// <remarks>주의: 일봉 이상, 렌코·삼선전환·카기·점수도에서는 그려지지 않는다. 값축의 범위가 오늘의 고가와 저가를 담도록 넓어진다.
    ///   체결 효과(ShowTickEffect)는 이 봉의 몸통 위아래에서 뜬다.</remarks>
    property ShowTodayBar: Boolean read GetShowTodayBar write SetShowTodayBar default False;
    /// <summary>오늘의 봉 왼쪽에 봉마다의 거래량을, 거래량 영역에 매도와 매수의 비율을 곁들일지(기본 켬).</summary>
    /// <remarks>주의: 매도와 매수는 봉의 방향으로 어림한 것이다. ShowTodayBar 가 켜져 있을 때만 보인다.</remarks>
    property ShowTodayVolume: Boolean read GetShowTodayVolume write SetShowTodayVolume default True;
    /// <summary>현재가 꼬리표 옆에 등락률을 적을지(기본 끔). 하루 안의 봉이면 앞 날의 마지막 종가에, 아니면 앞 봉의 종가에
    ///   견준다. 오른 날은 꼬리표 아래, 내린 날은 위에 놓인다.</summary>
    property ShowLastChange: Boolean read GetShowLastChange write SetShowLastChange default False;
    /// <summary>지지·저항선을 스스로 찾아 그릴지(기본 끔). 고점과 저점이 여러 번 닿은 가격대에 점선을 긋고 값과 닿은 횟수를
    ///   적는다. 조건은 LevelParams.</summary>
    property ShowAutoLevels: Boolean read GetShowAutoLevels write SetShowAutoLevels default False;
    /// <summary>추세선을 스스로 찾아 그릴지(기본 끔). 저점끼리 이은 지지선과 고점끼리 이은 저항선 가운데 아직 뚫리지 않고 가장
    ///   많이 닿은 것을 하나씩 긋는다. 조건은 TrendParams.</summary>
    property ShowAutoTrends: Boolean read GetShowAutoTrends write SetShowAutoTrends default False;
    /// <summary>장 밖(시간외)의 봉 뒤를 옅게 칠할지(기본 끔). Session 이 정해져 있어야 한다.</summary>
    property ShowSessionShade: Boolean read GetShowSessionShade write SetShowSessionShade default False;
    /// <summary>날마다 정규장의 시가와 종가에 가로선을 그을지(기본 끔). Session 이 정해져 있어야 한다.</summary>
    property ShowSessionPrices: Boolean read GetShowSessionPrices write SetShowSessionPrices default False;
    /// <summary>지금 값이 상한가와 하한가 사이의 어디인지를 가격 영역의 오른쪽 위에 작은 막대로 보일지(기본 끔). 왼쪽 끝이
    ///   상한가, 오른쪽 끝이 하한가이고 눈금은 앞 날의 종가다.</summary>
    /// <remarks>주의: SetPriceLimits 로 두 값을 다 넘겨야 보인다. 주봉 이상으로 묶어 볼 때와 렌코·삼선전환·카기·점수도에서는 보이지 않는다.</remarks>
    property ShowLimitGauge: Boolean read GetShowLimitGauge write SetShowLimitGauge default False;
    /// <summary>AddTick 이 장 밖의 체결을 버릴지(기본 끔). Session 이 정해져 있어야 한다.</summary>
    property RegularOnly: Boolean read FRegularOnly write FRegularOnly default False;
    /// <summary>마우스가 봉 위에 있을 때 그 봉의 일시·시가·고가·저가·종가·등락·거래량을 상자로 보일지(기본 끔).</summary>
    /// <remarks>주의: 십자선(ShowCrosshair)이 켜져 있어야 보인다.</remarks>
    property ShowBarTip: Boolean read GetShowBarTip write SetShowBarTip default False;
    /// <summary>매물대 — 보이는 봉의 거래량을 값의 구간별로 모아 가격 영역 왼쪽에 그린다.</summary>
    property ShowVolumeProfile: Boolean read GetShowVolumeProfile write SetShowVolumeProfile default False;
    /// <summary>AddTick 으로 들어온 체결의 수량을 마지막 봉 옆에 띄울지(기본 켬). 오른 체결은 봉 위로, 내린 체결은 아래로
    ///   떠오르며 사라진다.</summary>
    /// <remarks>주의: Windows 의 애니메이션 효과가 꺼져 있으면 띄우지 않는다. 렌코·삼선전환·카기·점수도에는 없다.</remarks>
    property ShowTickEffect: Boolean read FShowTickEffect write FShowTickEffect default True;
    /// <summary>체결 효과 하나가 보이는 시간(ms). 기본 1200, 300~5000.</summary>
    property TickEffectMs: Integer read GetTickEffectMs write SetTickEffectMs default 1200;
    /// <summary>가격선을 마우스로 끌어 옮기게 할지(기본 끔). 옮기고 떼면 OnPriceLineMoved 가 난다.</summary>
    /// <remarks>주의: Interactive 가 꺼져 있으면 이것도 듣지 않는다. 선 위에서는 커서가 위아래 화살표로 바뀐다.</remarks>
    property MovablePriceLines: Boolean read FMovablePriceLines write FMovablePriceLines default False;
    /// <summary>매물대의 구간 수(2~200).</summary>
    property ProfileRows: Integer read GetProfileRows write SetProfileRows default 24;
    /// <summary>렌코 벽돌과 점수도 칸의 크기, 카기가 꺾이는 되돌림(값 그대로, % 아님). 0 이면 렌코와 점수도는 봉의 평균 폭에서,
    ///   카기는 마지막 종가의 2%로 정한다.</summary>
    property BoxSize: Double read GetBoxSize write SetBoxSize stored IsBoxSizeStored;
    /// <summary>점수도(sckPointFigure)에서 다음 열로 가는 데 되돌아야 하는 칸의 수. 기본 3, 1~20.</summary>
    property ReversalBoxes: Integer read GetReversalBoxes write SetReversalBoxes default 3;
    /// <summary>스윙과 지그재그(sckSwing, sckZigZag)가 꺾이는 되돌림(%). 기본 5, 0.1~50.</summary>
    /// <remarks>주의: 기본값은 일봉에 맞춘 것이다. 분봉에는 작게(0.3 안팎) 주지 않으면 꺾이지 않아 거의 그려지지 않는다.</remarks>
    property SwingPercent: Double read GetSwingPercent write SetSwingPercent stored IsSwingPercentStored;
    /// <summary>값의 형식. 비면 봉의 값에서 정한다.</summary>
    property PriceFormat: string read GetPriceFormat write SetPriceFormat;
    /// <summary>지표를 한 줄에 하나씩: <c>RSI period=9</c>. 모르는 이름은 건너뛴다.</summary>
    property IndicatorList: TStrings read FIndicatorList write SetIndicatorList;
    property ShowCrosshair: Boolean read FShowCrosshair write SetShowCrosshair default True;
    /// <summary>바탕, 격자, 글의 색을 테마에서 가져온다.</summary>
    property ThemeColors: Boolean read FThemeColors write SetThemeColors default True;
    /// <summary>마우스와 글쇠로 옮기고 그린다.</summary>
    property Interactive: Boolean read FInteractive write FInteractive default True;
    /// <summary>오른쪽 단추 메뉴에 차트의 항목(선 긋기, 봉 강조, 차트 종류, 그리기 도구, 지표, 표시, 그림 복사와 저장)을
    ///   넣을지. 기본 True.</summary>
    /// <remarks>PopupMenu 가 없으면 이 항목들만으로 뜨고, 있으면 그 메뉴의 끝에 구분선과 함께 덧붙는다. 앱의 항목이 먼저다.
    ///   PopupMenu 의 OnPopup 은 항목을 넣은 뒤에 나므로 거기서 걸러 낼 수 있다(이름이 TStockMenu.PREFIX 로 시작한다).
    ///   <para>주의: Interactive 가 꺼져 있으면 넣지 않는다. PopupMenu 가 없고 부모 쪽에 PopupMenu 나 OnContextPopup 이
    ///   있으면 그쪽에 맡긴다. OnContextPopup 에서 Handled 를 True 로 하면 아무것도 뜨지 않는다.</para></remarks>
    property ChartMenu: Boolean read FChartMenu write FChartMenu default True;

    /// <summary>알림이 울린 봉을 10초 동안 깜박이는 고리로 보일지(기본 켬). 하는 일이 더 필요하면 OnAlert 에서.</summary>
    property HighlightAlerts: Boolean read FHighlightAlerts write FHighlightAlerts default True;

    property Align;
    property Anchors;
    property Constraints;
    property Cursor;
    property Enabled;
    property Hint;
    property ParentShowHint;
    property PopupMenu;
    property ShowHint;
    property TabOrder;
    property TabStop default True;
    property Visible;

    /// <summary>도구를 다 그렸을 때. 글 도구이면 여기서 글을 받는다.</summary>
    property OnDrawn: TStockDrawingEvent read FOnDrawn write FOnDrawn;
    /// <summary>사용자가 가격선을 끌어 옮기고 뗐을 때. 새 값은 Scene.PriceLines[AIndex].Price.</summary>
    property OnPriceLineMoved: TStockPriceLineEvent read FOnPriceLineMoved write FOnPriceLineMoved;
    /// <summary>다시 보기에서 봉이 하나 더 보이거나 상태(Replay.State)가 바뀐 뒤. 여기서 Replay.Pause 로 멈출 수 있다.</summary>
    property OnReplay: TNotifyEvent read FOnReplay write FOnReplay;
    /// <summary>알림이 울렸을 때(AddTick 이나 Bars 를 고치는 호출 안에서 난다). 한 번에 여럿이면 하나씩 난다.</summary>
    /// <remarks>주의: 여기서 알림을 지우거나 더해도 된다. 봉을 고치면 그 안에서 다시 판정한다.</remarks>
    property OnAlert: TStockAlertEvent read FOnAlert write FOnAlert;
    /// <summary>보이는 범위가 바뀐 뒤.</summary>
    property OnViewChanged: TNotifyEvent read FOnViewChanged write FOnViewChanged;
    property OnClick;
    property OnContextPopup;
    property OnDblClick;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    property OnMouseWheel;
    property OnResize;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Generics.Collections,
  Vcl.AnimTypes,
  Vcl.AnimEngine,
  Vcl.Clipbrd,
  Vcl.Forms,
  Vcl.Bar,
  Stock.Menu,
  Vcl.Svg,
  Stock.Periods,
  Stock.Settings,
  Stock.Indicators.Types;
{$ENDREGION}

resourcestring
  SStockChartName = '주식 차트';
  SStockLastBarFmt = '%s 시가 %s, 고가 %s, 저가 %s, 종가 %s';

var
  StockChartResStrings: array[0..1] of TResStringItem;

const
  WHEEL_FACTOR = 0.85;

{$REGION 'TStockChart'}
constructor TStockChart.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csOpaque];
  Width := 480;
  Height := 360;
  TabStop := True;
  FInteractive := True;
  FChartMenu := True;
  FHighlightAlerts := True;
  FShowCrosshair := True;
  FShowTickEffect := True;
  FHeldLine := -1;
  FThemeColors := True;
  FScene := TStockScene.Create;
  FScene.Bars.OnChange := BarsChanged;
  FReplay := TStockReplay.Create(FScene, ReplayChanged);
  FIndicatorList := TStringList.Create;
  TStringList(FIndicatorList).OnChange := IndicatorListChanged;
  TakeThemeColors;
end;

destructor TStockChart.Destroy;
begin
  FreeAndNil(FOwnMenu);
  FreeAndNil(FIndicatorList);
  FreeAndNil(FReplay);
  FreeAndNil(FScene);
  inherited;
end;

procedure TStockChart.TakeThemeColors;
begin
  if not FThemeColors then
  begin
    Exit;
  end;

  // 오르내림의 색은 바탕의 밝기로 고르고, 나머지는 테마의 색이다
  var LBack := Theme('chart.paper.bg');
  var LTone := ToArgb(LBack);
  var LIsDark := 0.299 * LTone.RedF + 0.587 * LTone.GreenF + 0.114 * LTone.BlueF < 0.5;
  var LColors := if LIsDark then TStockColors.DefaultDark else TStockColors.DefaultLight;
  LColors.Background := LBack;
  LColors.GridColor := Theme('chart.grid');
  LColors.TextColor := Theme('chart.label');
  FScene.Colors := LColors;
end;

procedure TStockChart.ThemeChanged;
begin
  inherited;
  TakeThemeColors;
  Invalidate;
end;

procedure TStockChart.ChangeScale(M, D: Integer; AIsDpiChange: Boolean);
begin
  inherited;
  if AIsDpiChange then
  begin
    DropSurface;
    Invalidate;
  end;
end;

function TStockChart.UsesStyleFont: Boolean;
begin
  { 글꼴은 배색이 정한다 }
  Result := False;
end;

procedure TStockChart.Resize;
begin
  inherited;
  Invalidate;
end;

procedure TStockChart.WMEraseBkgnd(var AMessage: TWMEraseBkgnd);
begin
  AMessage.Result := 1;
end;

procedure TStockChart.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  inherited;
  AMessage.Result := AMessage.Result or DLGC_WANTARROWS;
end;

procedure TStockChart.BarsChanged(ASender: TObject; AChange: TStockBarStoreChange; AFromIndex, AToIndex: Integer);
begin
  // 다른 자료다: 앞 종목의 체결은 잊는다
  if AChange = sbcReset then
  begin
    FScene.ClearTickEffects;
    FScene.ClearOrderBook;
    FReplay.Stop;
    FScene.ResetAlerts;
  end
  else if (AToIndex = Bars.Count - 1) and (AChange in [sbcAppend, sbcUpdate]) then
  begin
    CheckAlerts;
  end;

  Invalidate;
end;

procedure TStockChart.ReplayChanged(ASender: TObject);
begin
  ViewChanged;
  if Assigned(FOnReplay) then
  begin
    FOnReplay(Self);
  end;
end;

procedure TStockChart.CheckAlerts;
begin
  for var LHit in FScene.CheckAlerts do
  begin
    // 앞의 처리기가 지운 알림이면 알리지 않는다
    if FScene.Alerts.IndexOf(LHit.Alert) < 0 then
    begin
      Continue;
    end;

    if FHighlightAlerts then
    begin
      HighlightBar(StockDate(LHit.Time), sheRing, STOCK_ALERT_COLOR, True, 10000, '', shsAlert);
    end;

    if Assigned(FOnAlert) then
    begin
      FOnAlert(Self, LHit);
    end;
  end;
end;

function TStockChart.GetShowMinimap: Boolean;
begin
  Result := FScene.ShowMinimap;
end;

procedure TStockChart.SetShowMinimap(AValue: Boolean);
begin
  FScene.ShowMinimap := AValue;
  Invalidate;
end;

{ 누른 때의 범위에서 다시 센다: 끝에 닿았다 돌아와도 잡은 자리가 어긋나지 않는다 }
procedure TStockChart.DragMinimap(AX: Single);
const
  FEWEST = 5;
begin
  var LMoved := FScene.MinimapBar(AX) - FScene.MinimapBar(FDownAt.X);
  case FMinimapPart of
    smpLeft:
      begin
        LMoved := Min(LMoved, FHeldCount - FEWEST);
        LMoved := Max(LMoved, -0.5 - FHeldFirst);
        FScene.SetView(FHeldFirst + LMoved, FHeldCount - LMoved);
      end;
    smpRight:
      FScene.SetView(FHeldFirst, Max(FEWEST, FHeldCount + LMoved));
  else
    FScene.SetView(FHeldFirst + LMoved, FHeldCount);
  end;

  ViewChanged;
end;

function TStockChart.GetLongerBars: string;
begin
  Result := FScene.LongerBars;
end;

procedure TStockChart.SetLongerBars(const AValue: string);
begin
  FScene.LongerBars := AValue;
  Invalidate;
end;

function TStockChart.GetAlerts: TStockAlerts;
begin
  Result := FScene.Alerts;
end;

function TStockChart.AddAlert(APrice: Double; const AText: string): TStockAlert;
begin
  var LIsBelow := (Bars.Count > 0) and (APrice < Bars[Bars.Count - 1].Close);
  Result := FScene.AddAlert(APrice, if LIsBelow then saoBelow else saoAbove, AText);
  Invalidate;
end;

function TStockChart.AddIndicatorAlert(const AIndicator, AOutput: string; AOp: TStockAlertOp; AValue: Double;
  const AOther, AText: string): TStockAlert;
begin
  Result := FScene.AddIndicatorAlert(AIndicator, AOutput, AOp, AValue, AOther, AText);
end;

procedure TStockChart.RearmAlert(AAlert: TStockAlert);
begin
  FScene.RearmAlert(AAlert);
  Invalidate;
end;

procedure TStockChart.RemoveAlert(AAlert: TStockAlert);
begin
  FScene.Alerts.Remove(AAlert);
  Invalidate;
end;

procedure TStockChart.ClearAlerts;
begin
  FScene.Alerts.Clear;
  Invalidate;
end;

procedure TStockChart.Changed;
begin
  FScene.Changed;
  Invalidate;
end;

procedure TStockChart.ViewChanged;
begin
  Invalidate;
  if Assigned(FOnViewChanged) then
  begin
    FOnViewChanged(Self);
  end;
end;

{ 디자이너에 보일 봉: 넣은 봉이 없을 때만. 난수가 아니라 늘 같은 그림이다 }
procedure FillSample(ABars: TStockBars);
const
  COUNT = 120;
begin
  var LBars: TStockBarArray;
  SetLength(LBars, COUNT);
  var LClose: Double := 52000;
  for var I := 0 to COUNT - 1 do
  begin
    var LOpen := LClose;
    LClose := Round((LOpen + Sin(I * 0.21) * 420 + Sin(I * 1.7) * 380 + 45) / 100) * 100;
    var LReach := 200 + Round(Abs(Sin(I * 2.3)) * 4) * 100;
    LBars[I] := TStockBar.Make(StockTime(EncodeDate(2026, 1, 2) + I), LOpen, Max(LOpen, LClose) + LReach,
      Min(LOpen, LClose) - LReach, LClose, 900000 + Round(Abs(Sin(I * 1.1)) * 700000));
  end;

  ABars.SetData(LBars);
end;

procedure TStockChart.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  if (csDesigning in ComponentState) and (Bars.Count = 0) then
  begin
    FillSample(Bars);
  end;

  inherited;
end;

procedure TStockChart.PaintGround(const ACanvas: TCanvasBase; AWidth, AHeight: Single);
begin
  FScene.RenderGround(ACanvas, TRectF.Create(0, 0, AWidth, AHeight));
end;

procedure TStockChart.PaintOver(const ACanvas: TCanvasBase; AWidth, AHeight: Single);
begin
  FScene.OverAt := GetTickCount64;
  FScene.RenderOver(ACanvas, TRectF.Create(0, 0, AWidth, AHeight));
end;

function TStockChart.HasOver: Boolean;
begin
  Result := FScene.Cross.IsOn or FScene.HasTickEffects(GetTickCount64) or FScene.HasHighlights(GetTickCount64);
end;

function TStockChart.GetTickEffectMs: Integer;
begin
  Result := FScene.TickEffectMs;
end;

procedure TStockChart.SetTickEffectMs(AValue: Integer);
begin
  FScene.TickEffectMs := EnsureRange(AValue, 300, 5000);
end;

procedure TStockChart.AnimateTicks;
const
  { 위층을 다시 그리는 간격(ms): 초당 30번이면 넉넉하다 }
  FRAME = 33;
begin
  // 움직일 것이 없거나 움직임을 줄였으면 돌지 않는다(그 자리에서 끝났다고 알려 와 되풀이된다)
  if (FTickAnimation <> 0) or TAnimEngine.ReducedMotion or not HandleAllocated then
  begin
    Exit;
  end;

  var LNow0 := GetTickCount64;
  if not FScene.HasTickEffects(LNow0) and not (FScene.HasHighlights(LNow0) and FScene.HighlightsMove) then
  begin
    Exit;
  end;

  // 한 토막씩 돌고, 끝날 때 아직 움직일 것이 있으면 또 돈다
  FTickAnimation := TAnimEngine.Start(Self, 500, ekLinear,
    procedure(AProgress: Single)
    begin
      var LNow := GetTickCount64;
      if LNow - FTickFrameAt >= FRAME then
      begin
        FTickFrameAt := LNow;
        InvalidateOver;
      end;
    end,
    procedure
    begin
      FTickAnimation := 0;
      InvalidateOver;
      AnimateTicks;
    end, 0, False);
end;

function TStockChart.NeedsGround: Boolean;
begin
  Result := FScene.NeedsGround;
end;

function TStockChart.GroundColor: TColor;
begin
  Result := FScene.Colors.Background;
end;

function TStockChart.AddTick(ATime: TDateTime; APrice, AVolume: Double): TStockTickResult;
begin
  Result := strIgnored;
  if IsNan(APrice) or IsInfinite(APrice) or IsNan(AVolume) or IsInfinite(AVolume) or (APrice <= 0) or (AVolume < 0) then
  begin
    Exit;
  end;

  var LFrame := stfMinute;
  var LCount := 1;
  var LBars := Bars;
  if LBars.Count >= 2 then
  begin
    // 끝의 봉들이면 간격을 읽기에 넉넉하다
    var LLatest: TStockBarArray;
    SetLength(LLatest, Min(LBars.Count, 60));
    for var I := 0 to High(LLatest) do
    begin
      LLatest[I] := LBars[LBars.Count - Length(LLatest) + I];
    end;

    TStockPeriods.Guess(LLatest, LFrame, LCount);
  end;

  // 장의 시간: 장 밖의 체결은 버릴 수 있고, 종가 단일가는 그날의 마지막 봉에 합친다
  var LSession := FScene.Session;
  var LTickTime := StockTime(ATime);
  var LIsIntraday := LFrame in [stfTick, stfSecond, stfMinute];
  if LSession.IsOn and LIsIntraday and FRegularOnly and not LSession.Holds(LTickTime) then
  begin
    Exit;
  end;

  var LStart := TStockPeriods.StartOf(LTickTime, LFrame, LCount, LSession);
  if LSession.IsOn and LIsIntraday and LSession.Folds(LTickTime) and (LBars.Count > 0) and
    (LSession.DayOf(LBars[LBars.Count - 1].Time) = LSession.DayOf(LTickTime)) and
    not LSession.Folds(LBars[LBars.Count - 1].Time) and LSession.Holds(LBars[LBars.Count - 1].Time) then
  begin
    LStart := TStockPeriods.StartOf(LBars[LBars.Count - 1].Time, LFrame, LCount);
  end;
  // 마지막 봉의 시각이 기간의 처음이 아닐 수 있다(주봉·월봉의 첫 거래일): 같은 잣대로 견준다
  var LLastStart := if LBars.Count > 0 then TStockPeriods.StartOf(LBars[LBars.Count - 1].Time, LFrame, LCount) else 0;
  if (LBars.Count > 0) and (LStart < LLastStart) then
  begin
    Exit;
  end;

  if (LBars.Count > 0) and (LStart = LLastStart) then
  begin
    Result := strUpdated;
    var LBar := LBars[LBars.Count - 1];
    LBar.High := Max(LBar.High, APrice);
    LBar.Low := Min(LBar.Low, APrice);
    LBar.Close := APrice;
    LBar.Volume := LBar.Volume + AVolume;
    LBars.UpdateLast(LBar);
  end
  else
  begin
    Result := strAppended;
    LBars.Append(TStockBar.Make(LStart, APrice, APrice, APrice, APrice, AVolume));
  end;

  if FShowTickEffect and (FReplay.State = srsOff) and HandleAllocated and not TAnimEngine.ReducedMotion then
  begin
    FScene.NoteTick(APrice, AVolume, GetTickCount64);
    InvalidateOver;
    AnimateTicks;
  end;
end;

procedure TStockChart.ShowLast(ACount: Integer);
begin
  FScene.ShowLast(ACount);
  ViewChanged;
end;

{ IndicatorList 의 줄을 지표로 }
procedure TStockChart.IndicatorListChanged(ASender: TObject);
begin
  var LIndicators := FScene.Indicators;
  LIndicators.Clear;
  for var LLine in FIndicatorList do
  begin
    var LParts := LLine.Trim.Split([' '], TStringSplitOptions.ExcludeEmpty);
    var LDef: TStockIndicatorDef;
    if (LParts = nil) or not LIndicators.TryGetDef(LParts[0], LDef) then
    begin
      Continue;
    end;

    var LIndicator := LIndicators.Add(LParts[0]);
    for var I := 1 to High(LParts) do
    begin
      var LPair := LParts[I].Split(['=']);
      var LValue: Double;
      if (Length(LPair) = 2) and TryStrToFloat(LPair[1], LValue, TFormatSettings.Invariant) then
      begin
        LIndicator.SetParam(LPair[0], LValue);
      end;
    end;
  end;

  Changed;
end;

{$REGION 'TStockChart — 마우스와 글쇠'}
function TStockChart.LogicalOf(AX, AY: Integer): TPointF;
begin
  Result := TPointF.Create(AX * 96 / CurrentPPI, AY * 96 / CurrentPPI);
end;

procedure TStockChart.ShowCross(const AAt: TPointF; AIsOn: Boolean);
begin
  var LCross := FScene.Cross;
  var LIsOn := AIsOn and FShowCrosshair;
  if not LIsOn and not LCross.IsOn then
  begin
    Exit;
  end;

  // 켜고 끌 때에는 그림도 바뀐다(영역의 값이 그림에서 십자선 쪽으로 옮겨 간다). 움직일 때에는 십자선뿐이다.
  var LIsToggled := LCross.IsOn <> LIsOn;
  LCross.IsOn := LIsOn;
  LCross.X := AAt.X;
  LCross.Y := AAt.Y;
  FScene.Cross := LCross;
  if LIsToggled then
  begin
    Invalidate;
  end
  else
  begin
    InvalidateOver;
  end;
end;

procedure TStockChart.StartDrawing(AKind: TStockDrawingKind);
begin
  CancelDrawing;
  FDrawingKind := AKind;
  FIsDrawing := True;
  FScene.Selected := nil;
  Invalidate;
end;

procedure TStockChart.CancelDrawing;
begin
  FIsDrawing := False;
  if FMode = sdmPlacing then
  begin
    FMode := sdmNone;
  end;

  if FPlacing <> nil then
  begin
    var LPlacing := FPlacing;
    FPlacing := nil;
    Drawings.Remove(LPlacing);
    Invalidate;
  end;
end;

procedure TStockChart.FinishDrawing;
begin
  var LDrawing := FPlacing;
  FPlacing := nil;
  FIsDrawing := False;
  FMode := sdmNone;
  if LDrawing.Kind.HasText and (LDrawing.Text = '') then
  begin
    // 빈 글은 보이지도 집히지도 않는다
    LDrawing.Text := LDrawing.Kind.Caption;
  end;

  FScene.Selected := LDrawing;
  Invalidate;
  if Assigned(FOnDrawn) then
  begin
    FOnDrawn(Self, LDrawing);
  end;
end;

{ 점 하나를 찍는다. 남은 점이 있으면 다음 점이 마우스를 따라다닌다 }
procedure TStockChart.PlacePoint(const AAt: TPointF);
begin
  var LMap := FScene.Panes[0].Map;
  var LPoint := LMap.PointAt(AAt.X, AAt.Y, FDrawingKind = dkFreehand);
  if FPlacing = nil then
  begin
    FPlacing := Drawings.Add(FDrawingKind, [LPoint]);
  end
  else
  begin
    FPlacing.Points[High(FPlacing.Points)] := LPoint;
  end;

  if (FDrawingKind <> dkFreehand) and (Length(FPlacing.Points) >= FDrawingKind.PointsNeeded) then
  begin
    FinishDrawing;
    Exit;
  end;

  FPlacing.Points := FPlacing.Points + [LPoint];
  Invalidate;
end;

procedure TStockChart.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if not FInteractive then
  begin
    Exit;
  end;

  if CanFocus then
  begin
    SetFocus;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  var LAt := LogicalOf(AX, AY);
  FDownAt := LAt;
  FLastAt := LAt;
  FMode := sdmNone;
  FMinimapPart := FScene.MinimapAt(LAt.X, LAt.Y);
  if FMinimapPart <> smpNone then
  begin
    FMode := sdmMinimap;
    FHeldCount := FScene.VisibleCount;
    FHeldFirst := if FMinimapPart = smpElsewhere then FScene.MinimapBar(LAt.X) - FHeldCount / 2 else FScene.First;
    // 바깥을 누르면 그리로 가고, 그대로 끌 수 있다
    if FMinimapPart = smpElsewhere then
    begin
      DragMinimap(LAt.X);
      FHeldFirst := FScene.First;
    end;

    Exit;
  end;

  if FIsDrawing then
  begin
    // 도구는 가격 영역에 놓는다
    if FScene.PaneAt(LAt.X, LAt.Y) = 0 then
    begin
      PlacePoint(LAt);
      if FIsDrawing then
      begin
        FMode := sdmPlacing;
      end;
    end;

    Exit;
  end;

  FSplitter := FScene.SplitterAt(LAt.X, LAt.Y);
  if FSplitter >= 0 then
  begin
    FMode := sdmSplitter;
    Exit;
  end;

  FScene.Selected := FScene.DrawingAt(LAt.X, LAt.Y, FHeldPoint);
  FHeldLine := if FMovablePriceLines and (FScene.Selected = nil) then FScene.PriceLineAt(LAt.X, LAt.Y) else -1;
  if FScene.Selected <> nil then
  begin
    FMode := sdmDrawing;
    FHeldStart := Copy(FScene.Selected.Points);
  end
  else if FHeldLine >= 0 then
  begin
    FMode := sdmPriceLine;
  end
  else if FScene.PaneAt(LAt.X, LAt.Y) >= 0 then
  begin
    FMode := sdmPan;
  end;

  Invalidate;
end;

procedure TStockChart.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if not FInteractive then
  begin
    Exit;
  end;

  var LAt := LogicalOf(AX, AY);
  ShowCross(LAt, True);
  case FMode of
    sdmPan:
      begin
        FScene.Pan((FLastAt.X - LAt.X) / Max(FScene.Panes[0].Map.Pitch, 0.0001));
        ViewChanged;
      end;
    sdmMinimap:
      DragMinimap(LAt.X);
    sdmSplitter:
      begin
        FScene.DragSplitter(FSplitter, LAt.Y);
        Invalidate;
      end;
    sdmPriceLine:
      if Abs(LAt.Y - FDownAt.Y) >= 2 then
      begin
        var LMap := FScene.Panes[0].Map;
        FScene.MovePriceLine(FHeldLine, LMap.ValueAt(EnsureRange(LAt.Y, LMap.Plot.Top, LMap.Plot.Bottom)));
        Invalidate;
      end;
    sdmDrawing:
      if (FScene.Selected <> nil) and (Hypot(LAt.X - FDownAt.X, LAt.Y - FDownAt.Y) >= 2) then
      begin
        FScene.Selected.Drag(FScene.Panes[0].Map, FHeldStart, FHeldPoint, FDownAt, LAt);
        Invalidate;
      end;
  else
    if FPlacing <> nil then
    begin
      var LPoint := FScene.Panes[0].Map.PointAt(LAt.X, LAt.Y, FDrawingKind = dkFreehand);
      if FDrawingKind <> dkFreehand then
      begin
        FPlacing.Points[High(FPlacing.Points)] := LPoint;
      end
      else if FMode = sdmPlacing then
      begin
        FPlacing.Points := FPlacing.Points + [LPoint];
      end;

      Invalidate;
    end;
  end;

  // 영역의 경계와 옮길 수 있는 선 위에서는 위아래, 미니맵에 표시된 범위의 끝에서는 양옆 화살표
  var LWanted: TCursor := crDefault;
  if (FMode in [sdmPriceLine, sdmSplitter]) or ((FMode = sdmNone) and not FIsDrawing and
    ((FScene.SplitterAt(LAt.X, LAt.Y) >= 0) or (FMovablePriceLines and (FScene.PriceLineAt(LAt.X, LAt.Y) >= 0)))) then
  begin
    LWanted := crSizeNS;
  end
  else if (FMode in [sdmNone, sdmMinimap]) and
    ((if FMode = sdmMinimap then FMinimapPart else FScene.MinimapAt(LAt.X, LAt.Y)) in [smpLeft, smpRight]) then
  begin
    LWanted := crSizeWE;
  end;

  if LWanted <> FOverCursor then
  begin
    if FOverCursor = crDefault then
    begin
      FPlainCursor := Cursor;
    end;

    Cursor := if LWanted = crDefault then FPlainCursor else LWanted;
    FOverCursor := LWanted;
  end;

  FLastAt := LAt;
end;

procedure TStockChart.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if (FMode = sdmPlacing) and (FPlacing <> nil) then
  begin
    var LAt := LogicalOf(AX, AY);
    if FDrawingKind = dkFreehand then
    begin
      FinishDrawing;
    end
    else if Hypot(LAt.X - FDownAt.X, LAt.Y - FDownAt.Y) > 5 then
    begin
      // 눌러 끌었으면 뗀 자리가 다음 점이다
      PlacePoint(LAt);
    end;
  end;

  var LMoved := (FMode = sdmPriceLine) and (Abs(LogicalOf(AX, AY).Y - FDownAt.Y) >= 2);
  var LLine := FHeldLine;
  FMode := sdmNone;
  FHeldLine := -1;
  // 끌기를 접은 뒤에 알린다
  if LMoved and Assigned(FOnPriceLineMoved) then
  begin
    FOnPriceLineMoved(Self, LLine);
  end;
end;

procedure TStockChart.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;
  ShowCross(FLastAt, False);
end;

function TStockChart.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
  if Result or not FInteractive or (Bars.Count = 0) then
  begin
    Exit;
  end;

  var LAt := ScreenToClient(AMousePos);
  if ssShift in AShift then
  begin
    FScene.Pan(-Sign(AWheelDelta) * FScene.VisibleCount / 10);
  end
  else
  begin
    FScene.Zoom(LogicalOf(LAt.X, LAt.Y).X, if AWheelDelta > 0 then WHEEL_FACTOR else 1 / WHEEL_FACTOR);
  end;

  ViewChanged;
  Result := True;
end;

procedure TStockChart.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;
  if not FInteractive then
  begin
    Exit;
  end;

  if (FReplay.State <> srsOff) and (AShift = []) and (AKey in [VK_LEFT, VK_RIGHT, VK_SPACE]) then
  begin
    case AKey of
      VK_LEFT: FReplay.Step(-1);
      VK_RIGHT: FReplay.Step;
    else
      if FReplay.State = srsPlaying then
      begin
        FReplay.Pause;
      end
      else
      begin
        FReplay.Play;
      end;
    end;

    AKey := 0;
    Exit;
  end;

  case AKey of
    VK_LEFT, VK_RIGHT:
      begin
        var LStep := if ssCtrl in AShift then FScene.VisibleCount / 2 else 1;
        FScene.Pan(if AKey = VK_LEFT then -LStep else LStep);
        ViewChanged;
      end;
    VK_ADD, VK_OEM_PLUS:
      ExecuteView(vwZoomIn);
    VK_SUBTRACT, VK_OEM_MINUS:
      ExecuteView(vwZoomOut);
    VK_HOME:
      begin
        FScene.First := -0.5;
        ViewChanged;
      end;
    VK_END:
      begin
        FScene.First := FScene.Shown.Count + 2.5 - FScene.VisibleCount;
        ViewChanged;
      end;
    VK_DELETE:
      DeleteSelected;
    VK_ESCAPE:
      begin
        // 그만둘 것이 없으면 폼의 것이다(취소 단추)
        if not FIsDrawing and (FScene.Selected = nil) then
        begin
          Exit;
        end;

        CancelDrawing;
        Selected := nil;
      end;
  else
    Exit;
  end;

  AKey := 0;
end;
{$ENDREGION}

type
  { PopupMenu 와 OnContextPopup 은 protected 다 }
  TParentAccess = class(TCustomWinControl);

{ 위쪽 컨트롤이 문맥 메뉴를 맡고 있는지 — 그러면 나서지 않는다. 먼저 띄우면 그 메뉴가 가려진다 }
function AncestorHasMenu(AControl: TControl): Boolean;
begin
  var LParent := AControl.Parent;
  while LParent <> nil do
  begin
    if (LParent is TCustomWinControl) and ((TParentAccess(LParent).PopupMenu <> nil) or
      Assigned(TParentAccess(LParent).OnContextPopup)) then
    begin
      Exit(True);
    end;

    if (LParent is TCustomWinForm) and Assigned(TCustomWinForm(LParent).OnContextPopup) then
    begin
      Exit(True);
    end;

    LParent := LParent.Parent;
  end;

  Result := False;
end;

procedure TStockChart.DoContextPopup(AMousePos: TPoint; var AHandled: Boolean);
begin
  var LOwn: TPopupMenu := nil;
  if not (csDesigning in ComponentState) then
  begin
    var LIsOn := FChartMenu and FInteractive;
    // 글쇠로 띄우면 (-1, -1)이다
    var LHasPlace := (AMousePos.X <> -1) or (AMousePos.Y <> -1);
    if PopupMenu is TPopupMenu then
    begin
      if LIsOn then
      begin
        TStockMenu.Fill(Self, TPopupMenu(PopupMenu), LogicalOf(AMousePos.X, AMousePos.Y), LHasPlace);
      end
      else
      begin
        TStockMenu.Clear(TPopupMenu(PopupMenu));
      end;
    end
    else if (PopupMenu = nil) and LIsOn and not AncestorHasMenu(Self) then
    begin
      if FOwnMenu = nil then
      begin
        FOwnMenu := TPopupMenu.Create(nil);
      end;

      LOwn := TPopupMenu(FOwnMenu);
      TStockMenu.Fill(Self, LOwn, LogicalOf(AMousePos.X, AMousePos.Y), LHasPlace);
    end;
  end;

  { OnContextPopup, 그리고 PopupMenu 가 있으면 그것 }
  inherited DoContextPopup(AMousePos, AHandled);
  if not AHandled and (LOwn <> nil) then
  begin
    AHandled := PopupContextMenu(Self, LOwn, AMousePos);
  end;
end;

procedure TStockChart.DeleteSelected;
begin
  var LDrawing := FScene.Selected;
  if (LDrawing = nil) or LDrawing.Locked then
  begin
    Exit;
  end;

  FScene.Selected := nil;
  FMode := sdmNone;
  Drawings.Remove(LDrawing);
  Invalidate;
end;

{$REGION 'TStockChart — 설정 JSON'}
function TStockChart.SettingsToJson: string;
const
  { 여기서 published 로 올렸지만 차트의 설정이 아닌 것. IndicatorList 는 indicators 가 영역과 보임까지 담아 대신한다 }
  LEFT_OUT: array[0..8] of string = (
    'Cursor', 'Enabled', 'Hint', 'ParentShowHint', 'PopupMenu', 'ShowHint', 'TabStop', 'Visible', 'IndicatorList');
begin
  var LJson := TObjectJson.Save(Self, [ojSkipLayout]);
  try
    // Tag, Font, Style 처럼 어느 컨트롤에나 있는 것
    for var LProperty in TObjectJson.Properties(TChartControl) do
    begin
      if LJson.Contains(LProperty.Key) then
      begin
        LJson.Remove(LProperty.Key);
      end;
    end;

    for var LName in LEFT_OUT do
    begin
      if LJson.Contains(LName) then
      begin
        LJson.Remove(LName);
      end;
    end;

    Result := LJson.ToJSON(False);
  finally
    LJson.Free;
  end;
end;

{ 예전 판은 기본값인 것을 적지 않았고, 읽을 때 적히지 않은 것을 기본값으로 되돌렸다. 그 뜻을 적어 넣는다 }
procedure FillOldSettings(AJson: TJsonObject);
const
  SWITCHES: array[0..6] of string = (
    'extremes', 'todayBar', 'lastChange', 'autoLevels', 'autoTrends', 'barTip', 'profile');
  LISTS: array[0..3] of string = ('indicators', 'priceLines', 'marks', 'drawings');
begin
  // 이 셋은 예전 판이 늘 적었다
  if not (AJson.Contains('kind') and AJson.Contains('log') and AJson.Contains('volume')) then
  begin
    Exit;
  end;

  if not AJson.Contains('frame') then
  begin
    AJson.S['frame'] := 'tick';
    AJson.I['frameCount'] := 1;
  end;

  if not AJson.Contains('boxSize') then
  begin
    AJson.F['boxSize'] := 0;
  end;

  if not AJson.Contains('profileRows') then
  begin
    AJson.I['profileRows'] := 24;
  end;

  for var LName in SWITCHES do
  begin
    if not AJson.Contains(LName) then
    begin
      AJson.B[LName] := False;
    end;
  end;

  // A[] 와 O[] 는 없으면 빈 것을 만든다
  for var LName in LISTS do
  begin
    if not AJson.Contains(LName) then
    begin
      AJson.A[LName].Clear;
    end;
  end;

  if not AJson.Contains('heights') then
  begin
    AJson.O['heights'].Clear;
  end;
end;

function TStockChart.LoadSettings(const AJson: string): TJsonProblems;
begin
  var LParsed: TJsonBaseObject := nil;
  try
    LParsed := TJsonObject.Parse(AJson);
  except
    on E: EJsonParserException do
    begin
      raise EArgumentException.Create(E.Message);
    end;
  end;

  try
    if not (LParsed is TJsonObject) then
    begin
      raise EArgumentException.Create('JSON');
    end;

    FillOldSettings(TJsonObject(LParsed));
    Result := TObjectJson.Apply(Self, TJsonObject(LParsed));
  finally
    LParsed.Free;
  end;
end;

procedure TStockChart.SaveJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions);
begin
  TStockSettings.Save(FScene, AJson, AOptions);
  // 테마의 색은 적지 않는다: 읽는 쪽의 테마를 따라야 한다
  if not FThemeColors then
  begin
    TStockSettings.SaveColors(Colors, AJson.O['colors']);
  end;

  var LStyle := BarStyle;
  var LPlain := TStockBarStyle.Default;
  var LIsPlain := (LStyle.FillUpBody = LPlain.FillUpBody) and (LStyle.FillDownBody = LPlain.FillDownBody) and
    (LStyle.BorderWidth = LPlain.BorderWidth) and (LStyle.WickWidth = LPlain.WickWidth);
  if not LIsPlain or not (ojSkipDefaults in AOptions) then
  begin
    TStockSettings.SaveBarStyle(LStyle, AJson.O['barStyle']);
  end;
end;

procedure TStockChart.ApplyJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions; var AProblems: TJsonProblems;
  var AHandledKeys: TArray<string>);
begin
  var LIsCheck := ojCheckOnly in AOptions;
  if not LIsCheck then
  begin
    // 찍던 도구와 끌던 것은 곧 없어질 수 있다
    CancelDrawing;
    FMode := sdmNone;
  end;

  TStockSettings.Apply(FScene, AJson, AOptions, AProblems, AHandledKeys);
  for var LKey in ['colors', 'barStyle'] do
  begin
    var LAt := TStockSettings.IndexOfKey(AJson, LKey);
    if LAt < 0 then
    begin
      Continue;
    end;

    var LName := AJson.Names[LAt];
    AHandledKeys := AHandledKeys + [LName];
    if AJson.Types[LName] <> jdtObject then
    begin
      TStockSettings.AddProblem(AProblems, LKey, jpBadValue, 'the wrong kind of value', 'an object');
      Continue;
    end;

    if LKey = 'colors' then
    begin
      var LColors := Colors;
      TStockSettings.ApplyColors(AJson.O[LName], LKey, LColors, AProblems);
      if not LIsCheck then
      begin
        Colors := LColors;
      end;
    end
    else
    begin
      var LStyle := BarStyle;
      TStockSettings.ApplyBarStyle(AJson.O[LName], LKey, LStyle, AProblems);
      if not LIsCheck then
      begin
        BarStyle := LStyle;
      end;
    end;
  end;

  if not LIsCheck then
  begin
    ViewChanged;
  end;
end;
{$ENDREGION}

{$REGION 'TStockChart — 속성'}
function TStockChart.GetBars: TStockBars;
begin
  Result := FScene.Bars;
end;

function TStockChart.GetIndicators: TStockIndicatorManager;
begin
  Result := FScene.Indicators;
end;

function TStockChart.GetDrawings: TStockDrawings;
begin
  Result := FScene.Drawings;
end;

function TStockChart.GetSelected: TStockDrawing;
begin
  Result := FScene.Selected;
end;

procedure TStockChart.SetSelected(AValue: TStockDrawing);
begin
  FScene.Selected := AValue;
  Invalidate;
end;

function TStockChart.GetKind: TStockChartKind;
begin
  Result := FScene.Kind;
end;

procedure TStockChart.SetKind(AValue: TStockChartKind);
begin
  FScene.Kind := AValue;
  ViewChanged;
end;

function TStockChart.GetFrame: TStockTimeFrame;
begin
  Result := FScene.Frame;
end;

procedure TStockChart.SetFrame(AValue: TStockTimeFrame);
begin
  FScene.Frame := AValue;
  ViewChanged;
end;

function TStockChart.GetFrameCount: Integer;
begin
  Result := FScene.FrameCount;
end;

procedure TStockChart.SetFrameCount(AValue: Integer);
begin
  FScene.FrameCount := AValue;
  ViewChanged;
end;

function TStockChart.GetLogScale: Boolean;
begin
  Result := FScene.IsLog;
end;

procedure TStockChart.SetLogScale(AValue: Boolean);
begin
  FScene.IsLog := AValue;
  Invalidate;
end;

function TStockChart.GetShowVolume: Boolean;
begin
  Result := FScene.ShowVolume;
end;

procedure TStockChart.SetShowVolume(AValue: Boolean);
begin
  FScene.ShowVolume := AValue;
  Invalidate;
end;

procedure TStockChart.HighlightBar(ATime: TDateTime; AEffect: TStockHighlightEffect; AColor: TColor; ABlinks: Boolean;
  ADurationMs: Integer; const AGlyph: string; ASource: TStockHighlightSource);
begin
  FScene.AddHighlight(StockTime(ATime), AEffect, AColor, GetTickCount64, ABlinks, ADurationMs, AGlyph, ASource);
  InvalidateOver;
  AnimateTicks;
end;

procedure TStockChart.RemoveHighlight(ATime: TDateTime);
begin
  FScene.RemoveHighlights(StockTime(ATime));
  InvalidateOver;
end;

procedure TStockChart.ClearHighlights;
begin
  FScene.ClearHighlights;
  InvalidateOver;
end;

procedure TStockChart.ClearHighlights(ASource: TStockHighlightSource);
begin
  FScene.ClearHighlights(ASource);
  InvalidateOver;
end;

procedure TStockChart.SetOrderBook(const AAsks, ABids: TStockBookLevels);
begin
  FScene.SetOrderBook(AAsks, ABids);
  Invalidate;
end;

procedure TStockChart.ClearOrderBook;
begin
  FScene.ClearOrderBook;
  Invalidate;
end;

function TStockChart.GetSession: TStockSession;
begin
  Result := FScene.Session;
end;

procedure TStockChart.SetSession(const AValue: TStockSession);
begin
  FScene.Session := AValue;
  Changed;
end;

function TStockChart.GetShowSessionShade: Boolean;
begin
  Result := FScene.ShowSessionShade;
end;

procedure TStockChart.SetShowSessionShade(AValue: Boolean);
begin
  FScene.ShowSessionShade := AValue;
  Changed;
end;

procedure TStockChart.SetPriceLimits(AUpper, ALower: Double);
begin
  FScene.SetPriceLimits(AUpper, ALower);
  Invalidate;
end;

procedure TStockChart.ClearPriceLimits;
begin
  FScene.ClearPriceLimits;
  Invalidate;
end;

function TStockChart.GetShowLimitGauge: Boolean;
begin
  Result := FScene.ShowLimitGauge;
end;

procedure TStockChart.SetShowLimitGauge(AValue: Boolean);
begin
  FScene.ShowLimitGauge := AValue;
  Invalidate;
end;

function TStockChart.GetShowSessionPrices: Boolean;
begin
  Result := FScene.ShowSessionPrices;
end;

procedure TStockChart.SetShowSessionPrices(AValue: Boolean);
begin
  FScene.ShowSessionPrices := AValue;
  Changed;
end;

function TStockChart.GetShowAutoTrends: Boolean;
begin
  Result := FScene.ShowAutoTrends;
end;

procedure TStockChart.SetShowAutoTrends(AValue: Boolean);
begin
  FScene.ShowAutoTrends := AValue;
  Changed;
end;

function TStockChart.GetTrendParams: TStockLevelParams;
begin
  Result := FScene.TrendParams;
end;

procedure TStockChart.SetTrendParams(const AValue: TStockLevelParams);
begin
  FScene.TrendParams := AValue;
  Changed;
end;

function TStockChart.AutoTrends: TArray<TStockTrendLine>;
begin
  Result := FScene.AutoTrends;
end;

function TStockChart.GetShowAutoLevels: Boolean;
begin
  Result := FScene.ShowAutoLevels;
end;

procedure TStockChart.SetShowAutoLevels(AValue: Boolean);
begin
  FScene.ShowAutoLevels := AValue;
  Changed;
end;

function TStockChart.GetLevelParams: TStockLevelParams;
begin
  Result := FScene.LevelParams;
end;

procedure TStockChart.SetLevelParams(const AValue: TStockLevelParams);
begin
  FScene.LevelParams := AValue;
  Changed;
end;

function TStockChart.AutoLevels: TArray<TStockLevel>;
begin
  Result := FScene.AutoLevels;
end;

function TStockChart.GetShowLastChange: Boolean;
begin
  Result := FScene.ShowLastChange;
end;

procedure TStockChart.SetShowLastChange(AValue: Boolean);
begin
  FScene.ShowLastChange := AValue;
  Changed;
end;

function TStockChart.GetShowBarTip: Boolean;
begin
  Result := FScene.ShowBarTip;
end;

procedure TStockChart.SetShowBarTip(AValue: Boolean);
begin
  FScene.ShowBarTip := AValue;
  InvalidateOver;
end;

function TStockChart.GetShowTodayBar: Boolean;
begin
  Result := FScene.ShowTodayBar;
end;

function TStockChart.GetShowTodayVolume: Boolean;
begin
  Result := FScene.ShowTodayVolume;
end;

procedure TStockChart.SetShowTodayVolume(AValue: Boolean);
begin
  FScene.ShowTodayVolume := AValue;
  Changed;
end;

procedure TStockChart.SetShowTodayBar(AValue: Boolean);
begin
  FScene.ShowTodayBar := AValue;
  Changed;
end;

function TStockChart.GetShowExtremes: Boolean;
begin
  Result := FScene.ShowExtremes;
end;

procedure TStockChart.SetShowExtremes(AValue: Boolean);
begin
  FScene.ShowExtremes := AValue;
  Changed;
end;

function TStockChart.GetShowVolumeProfile: Boolean;
begin
  Result := FScene.ShowProfile;
end;

procedure TStockChart.SetShowVolumeProfile(AValue: Boolean);
begin
  FScene.ShowProfile := AValue;
  Changed;
end;

function TStockChart.GetProfileRows: Integer;
begin
  Result := FScene.ProfileRows;
end;

procedure TStockChart.SetProfileRows(AValue: Integer);
begin
  FScene.ProfileRows := EnsureRange(AValue, 2, 200);
  Changed;
end;

procedure TStockChart.AddMark(ATime: Int64; AKind: TStockMarkKind; const AText: string; APrice: Double);
begin
  FScene.AddMark(ATime, AKind, AText, APrice);
  Invalidate;
end;

procedure TStockChart.ClearMarks;
begin
  FScene.ClearMarks;
  Invalidate;
end;

procedure TStockChart.AddPriceLine(APrice: Double; const AText: string; AColor: TColor);
begin
  FScene.AddPriceLine(APrice, AText, AColor);
  Invalidate;
end;

procedure TStockChart.ClearPriceLines;
begin
  FScene.ClearPriceLines;
  Invalidate;
end;

procedure TStockChart.AddCompare(const AName: string; const ABars: TStockBarArray; AColor: TColor);
begin
  FScene.AddCompare(AName, ABars, AColor);
  Invalidate;
end;

procedure TStockChart.ClearCompares;
begin
  FScene.ClearCompares;
  Invalidate;
end;

function TStockChart.GetBoxSize: Double;
begin
  Result := FScene.BoxSize;
end;

procedure TStockChart.SetBoxSize(AValue: Double);
begin
  FScene.BoxSize := AValue;
  Invalidate;
end;

function TStockChart.GetReversalBoxes: Integer;
begin
  Result := FScene.ReversalBoxes;
end;

procedure TStockChart.SetReversalBoxes(AValue: Integer);
begin
  FScene.ReversalBoxes := AValue;
  Invalidate;
end;

function TStockChart.GetSwingPercent: Double;
begin
  Result := FScene.SwingPercent;
end;

procedure TStockChart.SetSwingPercent(AValue: Double);
begin
  FScene.SwingPercent := AValue;
  Invalidate;
end;

function TStockChart.IsSwingPercentStored: Boolean;
begin
  Result := FScene.SwingPercent <> 5;
end;

function TStockChart.IsBoxSizeStored: Boolean;
begin
  Result := FScene.BoxSize > 0;
end;

function TStockChart.GetPriceFormat: string;
begin
  Result := FScene.PriceFormat;
end;

procedure TStockChart.SetPriceFormat(const AValue: string);
begin
  FScene.PriceFormat := AValue;
  Invalidate;
end;

function TStockChart.GetColors: TStockColors;
begin
  Result := FScene.Colors;
end;

procedure TStockChart.SetColors(const AValue: TStockColors);
begin
  FThemeColors := False;
  FScene.Colors := AValue;
  Invalidate;
end;

function TStockChart.GetBarStyle: TStockBarStyle;
begin
  Result := FScene.BarStyle;
end;

procedure TStockChart.SetBarStyle(const AValue: TStockBarStyle);
begin
  FScene.BarStyle := AValue;
  Invalidate;
end;

procedure TStockChart.SetIndicatorList(AValue: TStrings);
begin
  FIndicatorList.Assign(AValue);
end;

procedure TStockChart.SetShowCrosshair(AValue: Boolean);
begin
  FShowCrosshair := AValue;
  if not AValue then
  begin
    ShowCross(FLastAt, False);
  end;
end;

procedure TStockChart.SetThemeColors(AValue: Boolean);
begin
  FThemeColors := AValue;
  TakeThemeColors;
  Invalidate;
end;
{$ENDREGION}

{$REGION 'TStockChart — 파일과 클립보드'}
{ 십자선과 고른 표시 없이 그린다 }
procedure TStockChart.PaintStill(const ACanvas: TCanvasBase);
begin
  var LCross := FScene.Cross;
  var LSelected := FScene.Selected;
  var LHasMinimap := FScene.ShowMinimap;
  FScene.ShowMinimap := False;
  FScene.Cross := Default(TStockCross);
  FScene.Selected := nil;
  try
    FScene.Render(ACanvas, TRectF.Create(0, 0, ClientWidth * 96 / CurrentPPI, ClientHeight * 96 / CurrentPPI));
  finally
    FScene.Cross := LCross;
    FScene.Selected := LSelected;
    // 미니맵이 없는 배치로 그렸다: 화면의 자리로 되돌린다
    if LHasMinimap then
    begin
      FScene.ShowMinimap := True;
      Invalidate;
    end;
  end;
end;

function TStockChart.StillBitmap(AScale: Single): TD2DBitmapCanvas;
begin
  Result := TD2DBitmapCanvas.Create(Max(1, Round(ClientWidth * AScale)), Max(1, Round(ClientHeight * AScale)),
    CurrentPPI * AScale);
  try
    Result.BeginDraw;
    try
      PaintStill(Result);
    finally
      Result.EndDraw;
    end;
  except
    Result.Free;
    raise;
  end;
end;

procedure TStockChart.SaveToPng(const AFileName: string; AScale: Single);
begin
  var LBitmap := StillBitmap(AScale);
  try
    LBitmap.SaveToPng(AFileName);
  finally
    LBitmap.Free;
  end;
end;

procedure TStockChart.SaveToSvg(const AFileName: string);
begin
  var LSvg := TSvgCanvas.Create(MulDiv(ClientWidth, 96, CurrentPPI), MulDiv(ClientHeight, 96, CurrentPPI));
  try
    LSvg.BeginDraw;
    try
      PaintStill(LSvg);
    finally
      LSvg.EndDraw;
    end;

    LSvg.SaveToFile(AFileName);
  finally
    LSvg.Free;
  end;
end;

procedure TStockChart.CopyToClipboard(AScale: Single);
begin
  var LStill := StillBitmap(AScale);
  try
    var LBitmap := Vcl.Graphics.TBitmap.Create;
    try
      LBitmap.PixelFormat := pf32bit;
      LBitmap.SetSize(LStill.BitmapWidth, LStill.BitmapHeight);
      LStill.BlitToDC(LBitmap.Canvas.Handle);
      Vcl.Clipbrd.Clipboard.Assign(LBitmap);
    finally
      LBitmap.Free;
    end;
  finally
    LStill.Free;
  end;
end;

function TStockChart.CanExport(AFormat: TExportFormat): Boolean;
begin
  Result := (Bars.Count > 0) and (AFormat in [exPng, exSvg]);
end;

procedure TStockChart.ExportFile(AFormat: TExportFormat; const AFileName: string);
begin
  case AFormat of
    exPng: SaveToPng(AFileName);
    exSvg: SaveToSvg(AFileName);
  end;
end;
{$ENDREGION}

{$REGION 'TStockChart — 명령'}
function TStockChart.CanView(ACommand: TViewCommand): Boolean;
begin
  Result := (Bars.Count > 0) and (ACommand in [vwZoomIn, vwZoomOut, vwZoomReset, vwZoomFit]);
end;

procedure TStockChart.ExecuteView(ACommand: TViewCommand);
begin
  case ACommand of
    vwZoomIn, vwZoomOut:
      begin
        // 오른쪽 끝(최근)을 붙잡는다
        var LFactor := if ACommand = vwZoomIn then WHEEL_FACTOR else 1 / WHEEL_FACTOR;
        FScene.Zoom(MaxInt, LFactor);
      end;
    vwZoomReset:
      FScene.ShowLast(100);
    vwZoomFit:
      FScene.ShowLast(0);
  else
    Exit;
  end;

  ViewChanged;
end;

function TStockChart.CanCut: Boolean;
begin
  Result := False;
end;

function TStockChart.CanCopy: Boolean;
begin
  Result := Bars.Count > 0;
end;

function TStockChart.CanPaste: Boolean;
begin
  Result := False;
end;

function TStockChart.CanDelete: Boolean;
begin
  Result := (Selected <> nil) and not Selected.Locked;
end;

function TStockChart.CanSelectAll: Boolean;
begin
  Result := False;
end;

procedure TStockChart.EditCut;
begin
end;

procedure TStockChart.EditCopy;
begin
  CopyToClipboard;
end;

procedure TStockChart.EditPaste;
begin
end;

procedure TStockChart.EditDelete;
begin
  DeleteSelected;
end;

procedure TStockChart.EditSelectAll;
begin
end;
{$ENDREGION}

{$REGION 'TStockChart — IAccessibleControl'}
function TStockChart.UIARole: TUIARole;
begin
  Result := urImage;
end;

function TStockChart.UIAName: string;
begin
  Result := if Hint.Trim <> '' then Hint else SStockChartName;
end;

function TStockChart.UIAValue: string;
begin
  if Bars.Count = 0 then
  begin
    Exit('');
  end;

  var LBar := Bars[Bars.Count - 1];
  Result := Format(SStockLastBarFmt, [DateToStr(StockDate(LBar.Time)), FloatToStr(LBar.Open), FloatToStr(LBar.High),
    FloatToStr(LBar.Low), FloatToStr(LBar.Close)]);
end;

function TStockChart.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TStockChart.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TStockChart.UIAInvoke;
begin
end;

function TStockChart.UIAToggleState: TUIAToggle;
begin
  Result := Default(TUIAToggle);
end;

procedure TStockChart.UIAToggle;
begin
end;

function TStockChart.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TStockChart.UIASetValue(const AValue: string);
begin
end;

function TStockChart.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TStockChart.UIAElementInvoke(const AId: Integer);
begin
end;

procedure TStockChart.UIAElementSelect(const AId: Integer);
begin
end;

procedure TStockChart.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
end;

function TStockChart.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TStockChart.UIASelectSelf;
begin
end;

procedure TStockChart.UIAElementToggle(const AId: Integer);
begin
end;

function TStockChart.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TStockChart.UIARangeSetValue(const AValue: Double);
begin
end;

function TStockChart.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TStockChart.UIAExpandSelf(const AExpand: Boolean);
begin
end;
{$ENDREGION}
{$ENDREGION}

initialization
  StockChartResStrings[0].Res := @SStockChartName; StockChartResStrings[0].Name := 'SStockChartName';
  StockChartResStrings[1].Res := @SStockLastBarFmt; StockChartResStrings[1].Name := 'SStockLastBarFmt';
  RegisterLangStrings('Vcl.StockChart', StockChartResStrings);
  { 폼 파일의 클래스 이름으로 찾는다(GetClass) }
  RegisterClasses([TStockChart]);
  { 예전 판이 적은 키. 이름이 같은 kind, frame, frameCount, boxSize, profileRows 는 그대로 읽힌다 }
  TObjectJson.RegisterAlias(TStockChart, 'log', 'LogScale');
  TObjectJson.RegisterAlias(TStockChart, 'volume', 'ShowVolume');
  TObjectJson.RegisterAlias(TStockChart, 'extremes', 'ShowExtremes');
  TObjectJson.RegisterAlias(TStockChart, 'todayBar', 'ShowTodayBar');
  TObjectJson.RegisterAlias(TStockChart, 'todayVolume', 'ShowTodayVolume');
  TObjectJson.RegisterAlias(TStockChart, 'lastChange', 'ShowLastChange');
  TObjectJson.RegisterAlias(TStockChart, 'autoLevels', 'ShowAutoLevels');
  TObjectJson.RegisterAlias(TStockChart, 'autoTrends', 'ShowAutoTrends');
  TObjectJson.RegisterAlias(TStockChart, 'barTip', 'ShowBarTip');
  TObjectJson.RegisterAlias(TStockChart, 'limitGauge', 'ShowLimitGauge');
  TObjectJson.RegisterAlias(TStockChart, 'profile', 'ShowVolumeProfile');

finalization
  TObjectJson.Unregister(TStockChart);
  UnregisterLangStrings(StockChartResStrings);

end.
