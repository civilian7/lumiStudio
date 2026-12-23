/// <summary>
///   D2D 기반 타임라인 컨트롤 TTimeLine. 수직 이벤트 타임라인(3 스타일)과 대량 데이터
///   가상 렌더(수십만~백만 아이템)를 제공합니다. 스크롤 인프라(오버레이 스크롤바 + PPI 인식)는
///   TScrollControl 베이스가, 균일행 가상화·index↔Y 매핑은 Vcl.ListBox 패턴을 따릅니다.
///   <para>Phase 1 범위: 수직(toVertical) + 이벤트(tmEvent) 모드만 완전 렌더합니다.
///   Orientation/Mode 프로퍼티는 API 로 노출하되, 비-수직·비-이벤트 조합은 수직 이벤트 렌더로
///   폴백합니다(수평·시간축·간트는 Phase 2~4 예약).</para>
/// </summary>
unit Vcl.TimeLine;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.ScrollControl,
  Vcl.UIAProvider,
  System.Json,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>타임라인 아이템 종류. 시점(point) 또는 기간(range).</summary>
  TTimelineItemKind = (
    tikPoint,
    tikRange
  );

  /// <summary>
  ///   축 위 마커 도형.
  /// </summary>
  TTimeLineMarkerShape = (
    tmsCircle,   /// 원(기본, 기존 렌더)
    tmsSquare,   /// 정사각
    tmsDiamond,  /// 마름모
    tmsRing      /// 테두리만 있는 원(가운데가 비침)
  );

  /// <summary>
  ///   <b>아이템별</b> 마커 도형. 컨트롤 전체 기본값(<c>MarkerShape</c>)을 개별로 덮어씁니다.
  /// </summary>
  /// <remarks>
  ///   레코드를 0 으로 초기화하면 <c>tisDefault</c> 가 되도록 첫 값을 "기본 따름"으로 두었다 —
  ///   그래야 <c>Shape</c> 를 건드리지 않은 기존 코드가 그대로 동작한다.
  /// </remarks>
  TTimeLineItemShape = (
    tisDefault,   /// 컨트롤의 MarkerShape 를 따름(기본)
    tisCircle,
    tisSquare,
    tisDiamond,
    tisRing
  );

  /// <summary>타임라인 배치 방향. Phase 1 은 수직만 완전 렌더(수평은 Phase 2).</summary>
  TTimelineOrientation = (
    toVertical,
    toHorizontal
  );

  /// <summary>타임라인 모드. Phase 1 은 이벤트만 완전 렌더(시간축=Phase 3, 간트=Phase 4).</summary>
  TTimelineMode = (
    tmEvent,
    tmTimeAxis,
    tmGantt
  );

  /// <summary>수직 이벤트 렌더 스타일.</summary>
  TTimelineEventStyle = (
    tesOneSide,     // 편측: 축이 좌측 거터에 있고 콘텐츠는 오른쪽
    tesAlternate,   // 좌우 교대: 축이 중앙, 짝/홀 인덱스가 좌우로 번갈아 배치
    tesCompact      // 촘촘: 시간 열 | 마커 점 | 제목(한 줄)
  );

  /// <summary><see cref="TTimelineItemKind"/> → 문자열 변환 헬퍼.</summary>
  TTimelineItemKindHelper = record helper for TTimelineItemKind
    /// <summary>사람이 읽을 표시 문자열로 바꿉니다.</summary>
    /// <returns>이 값에 해당하는 짧은 이름.</returns>
    function ToString: string;
  end;

  /// <summary><see cref="TTimelineOrientation"/> → 문자열 변환 헬퍼.</summary>
  TTimelineOrientationHelper = record helper for TTimelineOrientation
    /// <summary>사람이 읽을 표시 문자열로 바꿉니다.</summary>
    /// <returns>이 값에 해당하는 짧은 이름.</returns>
    function ToString: string;
  end;

  /// <summary><see cref="TTimelineMode"/> → 문자열 변환 헬퍼.</summary>
  TTimelineModeHelper = record helper for TTimelineMode
    /// <summary>사람이 읽을 표시 문자열로 바꿉니다.</summary>
    /// <returns>이 값에 해당하는 짧은 이름.</returns>
    function ToString: string;
  end;

  /// <summary><see cref="TTimelineEventStyle"/> → 문자열 변환 헬퍼.</summary>
  TTimelineEventStyleHelper = record helper for TTimelineEventStyle
    /// <summary>사람이 읽을 표시 문자열로 바꿉니다.</summary>
    /// <returns>이 값에 해당하는 짧은 이름.</returns>
    function ToString: string;
  end;

  /// <summary>
  ///   타임라인 아이템(값 타입). 컬렉션 모드에서는 값으로 저장되고, 가상 모드에서는
  ///   OnGetItem 이 요청 시점에 채웁니다. UserData 는 소유하지 않으며 호출자가 수명을 관리합니다.
  /// </summary>
  TTimelineItem = record
    /// <summary>시점(또는 tikRange 의 시작 시각).</summary>
    Time: TDateTime;
    /// <summary>기간 끝(tikRange 전용). Phase 1 은 표시에만 참조.</summary>
    EndTime: TDateTime;
    /// <summary>아이템 종류(시점/기간).</summary>
    Kind: TTimelineItemKind;
    /// <summary>제목(굵게 렌더).</summary>
    Title: string;
    /// <summary>설명(보조색 렌더).</summary>
    Description: string;
    /// <summary>선택 아이콘 이름(Vcl.Svg 레지스트리 키). 빈 문자열이면 색 점만 그립니다.</summary>
    IconName: string;
    /// <summary>마커/막대 색. Value=0(기본)이면 테마 accent 로 해석합니다.</summary>
    Color: TColorArgb;
    /// <summary>
    ///   이 아이템의 마커 도형. <c>tisDefault</c>(기본)면 컨트롤의 <c>MarkerShape</c> 를 씁니다.
    /// </summary>
    Shape: TTimeLineItemShape;
    /// <summary>
    ///   마커·막대 불투명도(0~1). <c>0</c>(기본)이면 불투명(1.0)으로 봅니다.
    /// </summary>
    /// <remarks>지난 일정을 흐리게 두는 식으로 <b>같은 색을 유지한 채</b> 비중만 낮출 때 씁니다.</remarks>
    Alpha: Single;
    /// <summary>
    ///   이 아이템의 행 높이(96DPI 논리값). <c>0</c>(기본)이면 컨트롤의 <c>RowHeight</c>.
    /// </summary>
    /// <remarks>
    ///   주의: <b>가상 모드</b>(<c>VirtualCount</c>)에서는 무시된다 — 행마다 높이를 물으면 인덱스↔Y
    ///   매핑이 O(1) 이 아니게 되어 수십만 행 스크롤이 깨진다. 컬렉션 모드에서만 쓰인다.
    /// </remarks>
    Height: Integer;
    /// <summary>간트 레인 인덱스(Phase 4 전용). Phase 1 미사용.</summary>
    LaneIndex: Integer;
    /// <summary>사용자 태그.</summary>
    Tag: Integer;
    /// <summary>사용자 JSON 데이터(소유하지 않음 — 호출자 관리, Phase 1 은 참조만).</summary>
    UserData: TJsonObject;
  end;

  /// <summary>가상 아이템 공급 이벤트. 지정 인덱스의 아이템을 채웁니다.</summary>
  /// <param name="ASender">이벤트를 발생시킨 타임라인.</param>
  /// <param name="AIndex">요청 인덱스(0-based, 표시 순).</param>
  /// <param name="AItem">채울 아이템(호출 전 Default 로 초기화됨).</param>
  TTimelineGetItemEvent = procedure(ASender: TObject; AIndex: Integer; var AItem: TTimelineItem) of object;

  /// <summary>
  ///   아이템 한 행을 <b>직접 그리는</b> 이벤트(owner draw).
  /// </summary>
  /// <remarks>
  ///   <c>AHandled</c> 를 True 로 두면 기본 렌더(마커·축선·텍스트)를 <b>전부</b> 건너뛴다.
  ///   축선만 남기고 내용만 바꾸고 싶으면 False 로 두고 필요한 것만 덧그리면 된다 —
  ///   이 이벤트는 기본 렌더 <b>앞에</b> 불린다.
  /// </remarks>
  /// <param name="ASender">타임라인.</param>
  /// <param name="AD2D">그릴 캔버스(BeginDraw 상태).</param>
  /// <param name="AIndex">아이템 인덱스.</param>
  /// <param name="AItem">아이템 값.</param>
  /// <param name="ARect">이 행의 뷰포트 사각형.</param>
  /// <param name="ASelected">선택된 행이면 True.</param>
  /// <param name="AHover">마우스가 올라간 행이면 True.</param>
  /// <param name="AHandled">True 로 두면 기본 렌더를 하지 않습니다.</param>
  TTimelineDrawItemEvent = procedure(ASender: TObject; AD2D: TD2DCanvas; AIndex: Integer;
    const AItem: TTimelineItem; const ARect: TRect; ASelected, AHover: Boolean;
    var AHandled: Boolean) of object;

  /// <summary>아이템 상호작용(클릭/호버) 이벤트.</summary>
  /// <param name="ASender">이벤트를 발생시킨 타임라인.</param>
  /// <param name="AIndex">대상 아이템 인덱스. 대상이 없으면 -1.</param>
  TTimelineItemEvent = procedure(ASender: TObject; AIndex: Integer) of object;

  /// <summary>
  ///   디자인 중 짜는 타임라인 항목 하나 — <see cref="TTimelineItem"/> 의 필드를 published 로 옮긴 것.
  /// </summary>
  /// <remarks>
  ///   주의: <c>UserData</c> 는 없다 — 객체 참조는 <c>.dfm</c> 에 실을 수 없다. 코드에서
  ///   <see cref="TTimeLine.Items"/> 로 채운다.
  /// </remarks>
  TTimeLineEntry = class(TCollectionItem)
  private
    FAlpha: Single;
    FColor: TColor;
    FDescription: string;
    FEndTime: TDateTime;
    FHeight: Integer;
    FIconName: string;
    FKind: TTimelineItemKind;
    FLaneIndex: Integer;
    FShape: TTimeLineItemShape;
    FTag: Integer;
    FTime: TDateTime;
    FTitle: string;
    procedure SetTime(AValue: TDateTime);
    procedure SetEndTime(AValue: TDateTime);
    procedure SetKind(AValue: TTimelineItemKind);
    procedure SetTitle(const AValue: string);
    procedure SetDescription(const AValue: string);
    procedure SetIconName(const AValue: string);
    procedure SetColor(AValue: TColor);
    procedure SetShape(AValue: TTimeLineItemShape);
    function  IsAlphaStored: Boolean;
    procedure SetAlpha(AValue: Single);
    procedure SetHeight(AValue: Integer);
    procedure SetLaneIndex(AValue: Integer);
    procedure SetTag(AValue: Integer);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    /// <summary>같은 형의 항목이면 값을 모두 복사한다.</summary>
    /// <param name="ASource">원본.</param>
    procedure Assign(ASource: TPersistent); override;
    /// <summary>이 항목을 타임라인이 그리는 값 레코드로 바꾼다.</summary>
    /// <returns>채운 레코드. <c>UserData</c> 는 nil.</returns>
    function  ToItem: TTimelineItem;
  published
    /// <summary>시점(또는 기간의 시작 시각).</summary>
    property Time: TDateTime read FTime write SetTime;
    /// <summary>기간 끝(<c>tikRange</c> 전용).</summary>
    property EndTime: TDateTime read FEndTime write SetEndTime;
    /// <summary>시점/기간.</summary>
    property Kind: TTimelineItemKind read FKind write SetKind default tikPoint;
    /// <summary>제목(굵게).</summary>
    property Title: string read FTitle write SetTitle;
    /// <summary>설명(보조색).</summary>
    property Description: string read FDescription write SetDescription;
    /// <summary>아이콘 이름(SVG 레지스트리 키). 비우면 색 점만 그린다.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>마커·막대 색. <c>clNone</c>(기본)이면 테마 강조색.</summary>
    property Color: TColor read FColor write SetColor default clNone;
    /// <summary>마커 도형. <c>tisDefault</c> 면 컨트롤의 <c>MarkerShape</c>.</summary>
    property Shape: TTimeLineItemShape read FShape write SetShape default tisDefault;
    /// <summary>마커·막대 불투명도(0~1). 0(기본)이면 불투명.</summary>
    property Alpha: Single read FAlpha write SetAlpha stored IsAlphaStored;
    /// <summary>이 항목의 행 높이(96DPI 논리값). 0(기본)이면 컨트롤의 <c>RowHeight</c>.</summary>
    property Height: Integer read FHeight write SetHeight default 0;
    /// <summary>간트 레인 인덱스.</summary>
    property LaneIndex: Integer read FLaneIndex write SetLaneIndex default 0;
    /// <summary>사용자 태그.</summary>
    property Tag: Integer read FTag write SetTag default 0;
  end;

  /// <summary>타임라인의 디자인 항목 목록. 바뀌면 타임라인이 항목을 이것으로 다시 만든다.</summary>
  TTimeLineEntries = class(TOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TTimeLineEntry;
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>빈 항목을 끝에 더한다.</summary>
    /// <returns>더한 항목.</returns>
    function  Add: TTimeLineEntry;
    /// <summary>인덱스의 항목.</summary>
    property Items[AIndex: Integer]: TTimeLineEntry read GetItem; default;
  end;

  /// <summary>
  ///   수직 이벤트 타임라인 컨트롤. 균일행 가상화로 10만+ 아이템을 부드럽게 스크롤합니다.
  ///   데이터는 런타임 컬렉션(AddPoint/AddRange) 또는 가상 모드(VirtualCount + OnGetItem)로
  ///   공급합니다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TTimeLine = class(TScrollControl, IAccessibleControl)
  private
    { 96DPI 기준 논리 상수 — Create/Paint 에서 현재 PPI 로 스케일 }
    const CRowHeightLogical = 64;
    const CMarkerRadiusLogical = 6;
    const CAxisXLogical = 40;      // oneSide/compact 의 축 중심 x(좌측 기준)
    const CTextPadLogical = 12;
    const CTimeColLogical = 104;   // compact 의 시간 열 폭
    const CGapLogical = 10;        // 마커와 콘텐츠 사이 간격
  private
    FEntries: TTimeLineEntries;
    FEventStyle: TTimelineEventStyle;
    FHoverIndex: Integer;
    FItems: TList<TTimelineItem>;
    FAxisColor: TColor;           // 축 연결선 색(clNone=테마 border)
    FAxisWidth: Single;           // 축 연결선 굵기(px)
    FMarkerRadius: Integer;       // 물리 px — ChangeScale 에서 재계산
    FMarkerShape: TTimeLineMarkerShape;
    FMode: TTimelineMode;
    FOrientation: TTimelineOrientation;
    FRowHeight: Integer;          // 물리 px — ChangeScale 에서 재계산
    FSelectedIndex: Integer;
    FTimeFormat: string;
    FVirtualCount: Integer;

    FRowTops: TArray<Integer>;    // 아이템별 높이를 쓸 때의 누적 시작 y(길이=Count+1)
    FVarRowHeights: Boolean;      // 한 아이템이라도 Height 를 지정했는가

    FOnDrawItem: TTimelineDrawItemEvent;
    FOnGetItem: TTimelineGetItemEvent;
    FOnItemClick: TTimelineItemEvent;
    FOnItemHover: TTimelineItemEvent;

    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    function  GetCount: Integer;
    function  GetItem(AIndex: Integer): TTimelineItem;
    /// <summary>지정 도형·투명도로 축 위 마커 한 개를 그린다.</summary>
    procedure PaintMarker(ACX, ACY: Integer; AColor: TColor;
      AShape: TTimeLineItemShape = tisDefault; AAlpha: Single = 1.0);
    procedure SetAxisColor(AValue: TColor);
    procedure SetAxisWidth(AValue: Single);
    procedure SetMarkerShape(AValue: TTimeLineMarkerShape);
    function  MarkerColorOf(const AItem: TTimelineItem): TColor;
    procedure SetEntries(AValue: TTimeLineEntries);
    function  IsEntriesStored: Boolean;
    function  IsAxisWidthStored: Boolean;
    function  IsRowHeightStored: Boolean;
    function  IsTimeFormatStored: Boolean;
    procedure SetEventStyle(AValue: TTimelineEventStyle);
    procedure SetItem(AIndex: Integer; const AValue: TTimelineItem);
    procedure SetMode(AValue: TTimelineMode);
    procedure SetOrientation(AValue: TTimelineOrientation);
    procedure SetRowHeight(AValue: Integer);
    procedure SetSelectedIndex(AValue: Integer);
    procedure SetTimeFormat(const AValue: string);
    procedure SetVirtualCount(AValue: Integer);
    procedure UpdateContentSize;
    /// <summary>아이템별 높이가 쓰이는지 확인하고 누적 y 표를 다시 만든다.</summary>
    procedure RebuildRowTops;
    /// <summary>인덱스의 행 높이(물리 px).</summary>
    function  RowHeightOf(AIndex: Integer): Integer;
    /// <summary>인덱스의 콘텐츠 좌표 시작 y(물리 px).</summary>
    function  RowTop(AIndex: Integer): Integer;
    /// <summary>전체 콘텐츠 높이(물리 px).</summary>
    function  TotalHeight: Integer;
    /// <summary>콘텐츠 좌표 y 에 해당하는 인덱스. 범위 밖이면 −1.</summary>
    function  RowIndexAt(AContentY: Integer): Integer;
    /// <summary>축선/마커 x 좌표(물리 px). 스타일별 위치를 계산합니다.</summary>
    function  AxisX: Integer;
    /// <summary>한 행(인덱스 AIndex)을 뷰포트 좌표로 렌더합니다.</summary>
    procedure PaintRow(AIndex: Integer; ATop: Integer);
    procedure WMGetDlgCode(var AMsg: TWMGetDlgCode); message WM_GETDLGCODE;
  protected
    // IAccessibleControl — UIA 리스트(가시 아이템을 ListItem 프래그먼트로 노출).
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIASelectionKey: NativeInt; override;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer); virtual;
    procedure UIAElementSelect(const AId: Integer); virtual;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);

    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Loaded; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>화살표로 항목 사이를 옮기고 Enter/Space 로 고른다.</summary>
    /// <remarks>
    ///   주의: <c>TabStop</c> 이 켜져 있으므로 Tab 으로 들어온 뒤 할 일은 여기서 받는다.
    ///   <para>고르는 것과 <see cref="OnItemClick"/> 을 쏘는 것은 <b>가른다</b> —
    ///   화살표는 옮기기만 하고, 실행은 Enter/Space 다. 옮길 때마다 이벤트가 나가면
    ///   훑어보는 것과 고르는 것을 구별할 수 없다.</para>
    /// </remarks>
    /// <param name="AKey">눌린 가상 키 코드. 처리했으면 0 으로 지운다.</param>
    /// <param name="AShift">보조 키 상태.</param>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>모든(컬렉션) 아이템을 제거하고 상태를 초기화합니다. 가상 모드에는 영향 없습니다.</summary>
    procedure Clear;
    /// <summary>완전히 채운 아이템을 컬렉션에 추가합니다.</summary>
    /// <param name="AItem">추가할 아이템(값 복사).</param>
    /// <returns>추가된 아이템의 인덱스.</returns>
    function Add(const AItem: TTimelineItem): Integer;
    /// <summary>시점(point) 아이템을 추가합니다.</summary>
    /// <param name="ATime">시각.</param>
    /// <param name="ATitle">제목.</param>
    /// <param name="ADescription">설명(선택).</param>
    /// <returns>추가된 아이템의 인덱스.</returns>
    function AddPoint(const ATime: TDateTime; const ATitle: string; const ADescription: string = ''): Integer; overload;
    /// <summary>색·아이콘을 지정하여 시점(point) 아이템을 추가합니다.</summary>
    /// <param name="ATime">시각.</param>
    /// <param name="ATitle">제목.</param>
    /// <param name="ADescription">설명.</param>
    /// <param name="AColor">마커 색. Value=0 이면 테마 accent.</param>
    /// <param name="AIconName">아이콘 이름(선택).</param>
    /// <returns>추가된 아이템의 인덱스.</returns>
    function AddPoint(const ATime: TDateTime; const ATitle, ADescription: string; const AColor: TColorArgb; const AIconName: string = ''): Integer; overload;
    /// <summary>기간(range) 아이템을 추가합니다.</summary>
    /// <param name="AStartTime">시작 시각.</param>
    /// <param name="AEndTime">끝 시각.</param>
    /// <param name="ATitle">제목.</param>
    /// <param name="ADescription">설명(선택).</param>
    /// <returns>추가된 아이템의 인덱스.</returns>
    function AddRange(const AStartTime, AEndTime: TDateTime; const ATitle: string; const ADescription: string = ''): Integer;
    /// <summary>지정 인덱스의 아이템이 보이도록 스크롤합니다. 범위 밖이면 아무 동작도 하지 않습니다.</summary>
    /// <param name="AIndex">보이게 할 아이템 인덱스.</param>
    procedure EnsureVisible(AIndex: Integer);
    /// <summary>클라이언트 좌표에 해당하는 아이템 인덱스를 반환합니다. 영역 밖이면 -1.</summary>
    /// <param name="AX">클라이언트 X.</param>
    /// <param name="AY">클라이언트 Y.</param>
    /// <returns>아이템 인덱스 또는 -1.</returns>
    function ItemAtPos(AX, AY: Integer): Integer;
    /// <summary>항목을 <see cref="Entries"/> 로 다시 만든다. 코드로 더한 항목은 사라진다.</summary>
    procedure RebuildFromEntries;

    /// <summary>표시 중인 아이템 수(가상 모드면 VirtualCount, 아니면 컬렉션 개수).</summary>
    property Count: Integer read GetCount;
    /// <summary>지정 인덱스의 아이템(값). 쓰기는 컬렉션 모드에서만 유효(가상 모드는 무시).</summary>
    property Items[AIndex: Integer]: TTimelineItem read GetItem write SetItem;
  published
    /// <summary>
    ///   디자인 중 짜는 항목 — 고치면 항목을 이것으로 다시 만든다. 코드로 짜려면 비워 두고 <see cref="AddPoint"/>·<see cref="Add"/>.
    /// </summary>
    /// <remarks>
    ///   주의: 코드로 더한 항목(<see cref="Items"/>)은 여기에 나타나지 않는다 — 이것은 정의이고
    ///   화면의 항목은 그 사본이다. 정의를 고치는 순간 코드로 더한 항목은 사라진다.
    /// </remarks>
    property Entries: TTimeLineEntries read FEntries write SetEntries stored IsEntriesStored;
    /// <summary>배치 방향. Phase 1 은 수직만 완전 렌더(수평은 수직으로 폴백).</summary>
    property Orientation: TTimelineOrientation read FOrientation write SetOrientation default toVertical;
    /// <summary>타임라인 모드. Phase 1 은 이벤트만 완전 렌더(그 외는 이벤트로 폴백).</summary>
    property Mode: TTimelineMode read FMode write SetMode default tmEvent;
    /// <summary>수직 이벤트 렌더 스타일(편측/교대/촘촘).</summary>
    property EventStyle: TTimelineEventStyle read FEventStyle write SetEventStyle default tesOneSide;
    /// <summary>축 연결선 색. <c>clNone</c>(기본)이면 <c>Theme('border')</c>.</summary>
    property AxisColor: TColor read FAxisColor write SetAxisColor default clNone;
    /// <summary>축 연결선 굵기(px, 기본 1.0). 최소 0.5.</summary>
    property AxisWidth: Single read FAxisWidth write SetAxisWidth stored IsAxisWidthStored;
    /// <summary>
    ///   축 위 마커 도형(기본 원).
    /// </summary>
    property MarkerShape: TTimeLineMarkerShape read FMarkerShape write SetMarkerShape default tmsCircle;
    /// <summary>한 줄의 높이(96DPI 기준 논리 px). DPI 로 스케일됩니다.</summary>
    property RowHeight: Integer read FRowHeight write SetRowHeight stored IsRowHeightStored;
    /// <summary>선택 아이템 인덱스. 미선택은 -1.</summary>
    property SelectedIndex: Integer read FSelectedIndex write SetSelectedIndex default -1;
    /// <summary>시간 라벨 포맷(FormatDateTime 규약). 기본 'yyyy-mm-dd'.</summary>
    property TimeFormat: string read FTimeFormat write SetTimeFormat stored IsTimeFormatStored;
    /// <summary>가상 아이템 개수. 0(기본)이면 컬렉션 모드, &gt;0 이면 가상 모드(OnGetItem 필수).</summary>
    property VirtualCount: Integer read FVirtualCount write SetVirtualCount default 0;
    /// <summary>생성자가 힌트를 켜 둔다 — 그 값이면 <c>.dfm</c> 에 쓰지 않는다.</summary>
    property ParentShowHint default False;
    /// <summary>항목 힌트를 보일지. 기본 True.</summary>
    property ShowHint default True;
    /// <summary>화살표로 항목을 옮기므로 기본으로 탭 정지점이다.</summary>
    property TabStop default True;

    /// <summary>
    ///   행을 직접 그립니다(owner draw). <c>AHandled</c> 를 True 로 두면 기본 렌더를 건너뜁니다.
    /// </summary>
    property OnDrawItem: TTimelineDrawItemEvent read FOnDrawItem write FOnDrawItem;
    /// <summary>
    ///   그릴 항목을 <b>묻는</b> 콜백. 항목을 미리 담아 두지 않고 필요할 때 넘겨 줄 때 씁니다.
    /// </summary>
    property OnGetItem: TTimelineGetItemEvent read FOnGetItem write FOnGetItem;
    /// <summary>아이템 클릭 시 발생.</summary>
    property OnItemClick: TTimelineItemEvent read FOnItemClick write FOnItemClick;
    /// <summary>아이템 호버가 바뀔 때 발생.</summary>
    property OnItemHover: TTimelineItemEvent read FOnItemHover write FOnItemHover;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Themes,
  Vcl.Style,
  Vcl.ImgList,
  Vcl.Svg;
{$ENDREGION}

{$REGION 'TTimeLineEntry'}

constructor TTimeLineEntry.Create(ACollection: TCollection);
begin
  inherited;

  FColor := clNone;
end;

procedure TTimeLineEntry.Assign(ASource: TPersistent);
begin
  if ASource is TTimeLineEntry then
  begin
    var LSrc := TTimeLineEntry(ASource);
    FTime := LSrc.FTime;
    FEndTime := LSrc.FEndTime;
    FKind := LSrc.FKind;
    FTitle := LSrc.FTitle;
    FDescription := LSrc.FDescription;
    FIconName := LSrc.FIconName;
    FColor := LSrc.FColor;
    FShape := LSrc.FShape;
    FAlpha := LSrc.FAlpha;
    FHeight := LSrc.FHeight;
    FLaneIndex := LSrc.FLaneIndex;
    FTag := LSrc.FTag;
    Changed(False);
  end
  else
  begin
    inherited;
  end;
end;

function TTimeLineEntry.GetDisplayName: string;
begin
  Result := FTitle;
  if Result = '' then
  begin
    Result := inherited GetDisplayName;
  end;
end;

function TTimeLineEntry.IsAlphaStored: Boolean;
begin
  Result := FAlpha <> 0;
end;

function TTimeLineEntry.ToItem: TTimelineItem;
begin
  Result := Default(TTimelineItem);
  Result.Time := FTime;
  Result.EndTime := FEndTime;
  Result.Kind := FKind;
  Result.Title := FTitle;
  Result.Description := FDescription;
  Result.IconName := FIconName;
  if FColor <> clNone then
  begin
    Result.Color := TColorArgb.FromColor(FColor);
  end;

  Result.Shape := FShape;
  Result.Alpha := FAlpha;
  Result.Height := FHeight;
  Result.LaneIndex := FLaneIndex;
  Result.Tag := FTag;
end;

procedure TTimeLineEntry.SetTime(AValue: TDateTime);
begin
  FTime := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetEndTime(AValue: TDateTime);
begin
  FEndTime := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetKind(AValue: TTimelineItemKind);
begin
  FKind := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetTitle(const AValue: string);
begin
  FTitle := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetDescription(const AValue: string);
begin
  FDescription := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetIconName(const AValue: string);
begin
  FIconName := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetColor(AValue: TColor);
begin
  FColor := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetShape(AValue: TTimeLineItemShape);
begin
  FShape := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetAlpha(AValue: Single);
begin
  FAlpha := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetHeight(AValue: Integer);
begin
  FHeight := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetLaneIndex(AValue: Integer);
begin
  FLaneIndex := AValue;
  Changed(False);
end;

procedure TTimeLineEntry.SetTag(AValue: Integer);
begin
  FTag := AValue;
  Changed(False);
end;

{$ENDREGION}

{$REGION 'TTimeLineEntries'}

function TTimeLineEntries.Add: TTimeLineEntry;
begin
  Result := TTimeLineEntry(inherited Add);
end;

function TTimeLineEntries.GetItem(AIndex: Integer): TTimeLineEntry;
begin
  Result := TTimeLineEntry(inherited GetItem(AIndex));
end;

procedure TTimeLineEntries.Update(AItem: TCollectionItem);
begin
  inherited;

  { 폼을 읽는 동안에는 항목마다 다시 만들지 않는다 — Loaded 가 한 번에 만든다. }
  var LOwner := GetOwner;
  if (LOwner is TTimeLine) and not (csLoading in TTimeLine(LOwner).ComponentState)
    and not (csDestroying in TTimeLine(LOwner).ComponentState) then
  begin
    TTimeLine(LOwner).RebuildFromEntries;
  end;
end;

{$ENDREGION}

{$REGION 'enum helpers'}

function TTimelineItemKindHelper.ToString: string;
begin
  case Self of
    tikPoint:
      Result := 'Point';
    tikRange:
      Result := 'Range';
  else
    Result := '';
  end;
end;

function TTimelineOrientationHelper.ToString: string;
begin
  case Self of
    toVertical:
      Result := 'Vertical';
    toHorizontal:
      Result := 'Horizontal';
  else
    Result := '';
  end;
end;

function TTimelineModeHelper.ToString: string;
begin
  case Self of
    tmEvent:
      Result := 'Event';
    tmTimeAxis:
      Result := 'TimeAxis';
    tmGantt:
      Result := 'Gantt';
  else
    Result := '';
  end;
end;

function TTimelineEventStyleHelper.ToString: string;
begin
  case Self of
    tesOneSide:
      Result := 'OneSide';
    tesAlternate:
      Result := 'Alternate';
    tesCompact:
      Result := 'Compact';
  else
    Result := '';
  end;
end;

{$ENDREGION}

{$REGION 'TTimeLine'}

constructor TTimeLine.Create(AOwner: TComponent);
begin
  inherited;

  FItems := TList<TTimelineItem>.Create;
  FEntries := TTimeLineEntries.Create(Self, TTimeLineEntry);
  { FRowHeight / FMarkerRadius 는 물리 px 로 보관 — ChangeScale 에서 재계산 }
  FRowHeight := MulDiv(CRowHeightLogical, CurrentPPI, 96);
  FMarkerRadius := MulDiv(CMarkerRadiusLogical, CurrentPPI, 96);

  { 축·마커 기본값은 기존 렌더와 같게 둔다(회귀 0) — 축은 테마 border 1px, 마커는 원. }
  FAxisColor := clNone;
  FAxisWidth := 1.0;
  FMarkerShape := tmsCircle;
  FEventStyle := tesOneSide;
  FMode := tmEvent;
  FOrientation := toVertical;
  FHoverIndex := -1;
  FSelectedIndex := -1;
  FVirtualCount := 0;
  FTimeFormat := 'yyyy-mm-dd';
  ShowHint := True;
  TabStop := True;
  Width := 360;
  Height := 480;
end;

destructor TTimeLine.Destroy;
begin
  FreeAndNil(FEntries);
  FreeAndNil(FItems);

  inherited;
end;

function TTimeLine.GetCount: Integer;
begin
  if FVirtualCount > 0 then
  begin
    Result := FVirtualCount;
  end
  else
  begin
    Result := FItems.Count;
  end;
end;

function TTimeLine.GetItem(AIndex: Integer): TTimelineItem;
begin
  Result := Default(TTimelineItem);
  if (AIndex < 0) or (AIndex >= GetCount) then
  begin
    Exit;
  end;

  if FVirtualCount > 0 then
  begin
    { 가상 모드 — OnGetItem 이 채운다. 미할당이면 빈 아이템. }
    if Assigned(FOnGetItem) then
    begin
      FOnGetItem(Self, AIndex, Result);
    end;
  end
  else
  begin
    Result := FItems[AIndex];
  end;
end;

procedure TTimeLine.SetItem(AIndex: Integer; const AValue: TTimelineItem);
begin
  { 가상 모드에서는 저장소가 없으므로 무시한다. }
  if FVirtualCount > 0 then
  begin
    Exit;
  end;

  if (AIndex < 0) or (AIndex >= FItems.Count) then
  begin
    Exit;
  end;

  FItems[AIndex] := AValue;
  Invalidate;
end;

function TTimeLine.Add(const AItem: TTimelineItem): Integer;
begin
  Result := FItems.Add(AItem);
  UpdateContentSize;
end;

function TTimeLine.AddPoint(const ATime: TDateTime; const ATitle: string; const ADescription: string): Integer;
begin
  var LItem := Default(TTimelineItem);
  LItem.Kind := tikPoint;
  LItem.Time := ATime;
  LItem.Title := ATitle;
  LItem.Description := ADescription;
  Result := Add(LItem);
end;

function TTimeLine.AddPoint(const ATime: TDateTime; const ATitle, ADescription: string; const AColor: TColorArgb; const AIconName: string): Integer;
begin
  var LItem := Default(TTimelineItem);
  LItem.Kind := tikPoint;
  LItem.Time := ATime;
  LItem.Title := ATitle;
  LItem.Description := ADescription;
  LItem.Color := AColor;
  LItem.IconName := AIconName;
  Result := Add(LItem);
end;

function TTimeLine.AddRange(const AStartTime, AEndTime: TDateTime; const ATitle: string; const ADescription: string): Integer;
begin
  var LItem := Default(TTimelineItem);
  LItem.Kind := tikRange;
  LItem.Time := AStartTime;
  LItem.EndTime := AEndTime;
  LItem.Title := ATitle;
  LItem.Description := ADescription;
  Result := Add(LItem);
end;

function TTimeLine.IsEntriesStored: Boolean;
begin
  Result := FEntries.Count > 0;
end;

function TTimeLine.IsAxisWidthStored: Boolean;
begin
  Result := not SameValue(FAxisWidth, 1.0);
end;

function TTimeLine.IsRowHeightStored: Boolean;
begin
  Result := FRowHeight <> MulDiv(CRowHeightLogical, CurrentPPI, 96);
end;

function TTimeLine.IsTimeFormatStored: Boolean;
begin
  Result := FTimeFormat <> 'yyyy-mm-dd';
end;

procedure TTimeLine.SetEntries(AValue: TTimeLineEntries);
begin
  FEntries.Assign(AValue);
end;

procedure TTimeLine.Loaded;
begin
  inherited;

  if FEntries.Count > 0 then
  begin
    RebuildFromEntries;
  end;
end;

procedure TTimeLine.RebuildFromEntries;
begin
  FItems.Clear;
  for var I := 0 to FEntries.Count - 1 do
  begin
    FItems.Add(FEntries[I].ToItem);
  end;

  FHoverIndex := -1;
  if FSelectedIndex >= FItems.Count then
  begin
    FSelectedIndex := -1;
  end;

  UpdateContentSize;
  Invalidate;
end;

procedure TTimeLine.Clear;
begin
  FItems.Clear;
  FHoverIndex := -1;
  FSelectedIndex := -1;
  ScrollTop := 0;
  UpdateContentSize;
  Invalidate;
end;

procedure TTimeLine.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { 물리 px 로 보관하는 행 높이/마커 반경을 새 배율에 맞게 재계산 }
  FRowHeight := MulDiv(FRowHeight, M, D);
  FMarkerRadius := MulDiv(FMarkerRadius, M, D);
  inherited;
end;

procedure TTimeLine.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverIndex >= 0 then
  begin
    FHoverIndex := -1;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

procedure TTimeLine.EnsureVisible(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= GetCount) then
  begin
    Exit;
  end;

  var LTop := RowTop(AIndex);
  var LBottom := LTop + RowHeightOf(AIndex);
  if LTop < ScrollTop then
  begin
    ScrollTop := LTop;
  end
  else
  if LBottom > ScrollTop + ClientHeight then
  begin
    ScrollTop := LBottom - ClientHeight;
  end;
end;

function TTimeLine.ItemAtPos(AX, AY: Integer): Integer;
begin
  Result := RowIndexAt(ScrollTop + AY);
end;

function TTimeLine.AxisX: Integer;
begin
  case FEventStyle of
    tesAlternate:
      Result := ClientWidth div 2;
    tesCompact:
      Result := MulDiv(CTimeColLogical, CurrentPPI, 96) + MulDiv(CGapLogical, CurrentPPI, 96) + FMarkerRadius;
  else
    { tesOneSide (기본) }
    Result := MulDiv(CAxisXLogical, CurrentPPI, 96);
  end;
end;

procedure TTimeLine.PaintMarker(ACX, ACY: Integer; AColor: TColor;
  AShape: TTimeLineItemShape; AAlpha: Single);
begin
  var LR := FMarkerRadius;

  { 아이템이 도형을 지정하지 않았으면 컨트롤 기본값으로 내려간다. }
  var LShape := AShape;
  if LShape = tisDefault then
  begin
    case FMarkerShape of
      tmsSquare:
        begin
          LShape := tisSquare;
        end;

      tmsDiamond:
        begin
          LShape := tisDiamond;
        end;

      tmsRing:
        begin
          LShape := tisRing;
        end;
    else
      LShape := tisCircle;
    end;
  end;

  case LShape of
    tisSquare:
      begin
        D2D.FillRect(Rect(ACX - LR, ACY - LR, ACX + LR, ACY + LR), AColor, AAlpha);
      end;

    tisDiamond:
      begin
        { 마름모 — 네 꼭짓점 폴리곤. 선 두 개로 그리면 이음매가 벌어지므로 채운다. }
        D2D.FillPolygon([
          TPoint.Create(ACX, ACY - LR),
          TPoint.Create(ACX + LR, ACY),
          TPoint.Create(ACX, ACY + LR),
          TPoint.Create(ACX - LR, ACY)], AColor, AAlpha);
      end;

    tisRing:
      begin
        { 가운데가 비치는 링 — 바깥을 채우고 안쪽을 배경색으로 덮는다.
          DrawEllipse 스트로크는 굵기가 반경에 비례하지 않아 작은 마커에서 뭉개진다.
          주의: 안쪽을 덮는 원은 <b>투명도를 적용하지 않는다</b> — 반투명으로 덮으면 바깥 원이
            비쳐 링이 아니라 옅은 원이 된다. }
        D2D.FillCircle(ACX, ACY, LR, AColor, AAlpha);
        var LRingBg: TColor;
        ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LRingBg);
        D2D.FillCircle(ACX, ACY, LR - Max(1, LR div 2), LRingBg);
      end;
  else
    D2D.FillCircle(ACX, ACY, LR, AColor, AAlpha);
  end;
end;

procedure TTimeLine.SetAxisColor(AValue: TColor);
begin
  if FAxisColor <> AValue then
  begin
    FAxisColor := AValue;
    Invalidate;
  end;
end;

procedure TTimeLine.SetAxisWidth(AValue: Single);
begin
  if AValue < 0.5 then
  begin
    AValue := 0.5;
  end;

  if not SameValue(FAxisWidth, AValue) then
  begin
    FAxisWidth := AValue;
    Invalidate;
  end;
end;

procedure TTimeLine.SetMarkerShape(AValue: TTimeLineMarkerShape);
begin
  if FMarkerShape <> AValue then
  begin
    FMarkerShape := AValue;
    Invalidate;
  end;
end;

function TTimeLine.MarkerColorOf(const AItem: TTimelineItem): TColor;
begin
  { Color.Value=0 → 캐스케이드 ::chip(마커 점도 배지와 같은 개념) 우선, 미지정 시 테마 accent }
  if AItem.Color.Value = 0 then
  begin
    ResolveStyleColor(ResolvedPartStyle('chip', ssNormal).Bg, Theme('accent'), Result);
  end
  else
  begin
    Result := AItem.Color.ToColor;
  end;
end;

procedure TTimeLine.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  if Count > 0 then
  begin
    var LNew := FSelectedIndex;

    case AKey of
      VK_LEFT, VK_UP:    LNew := FSelectedIndex - 1;
      VK_RIGHT, VK_DOWN: LNew := FSelectedIndex + 1;
      VK_HOME:           LNew := 0;
      VK_END:            LNew := Count - 1;

      VK_RETURN, VK_SPACE:
      begin
        if (FSelectedIndex >= 0) and (FSelectedIndex < Count) then
        begin
          var LHandler := FOnItemClick;
          if Assigned(LHandler) then
          begin
            LHandler(Self, FSelectedIndex);
          end;
        end;

        AKey := 0;
        Exit;
      end;
    end;

    if LNew <> FSelectedIndex then
    begin
      if FSelectedIndex < 0 then
      begin
        LNew := 0;
      end;

      if (LNew >= 0) and (LNew < Count) then
      begin
        SelectedIndex := LNew;
      end;

      AKey := 0;
      Exit;
    end;
  end;

  inherited KeyDown(AKey, AShift);
end;

procedure TTimeLine.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  { 베이스가 스크롤바 드래그/히트를 소비했으면 아이템 선택 안 함 }
  if IsScrollDragging or IsScrollBarHit(AX, AY) then
  begin
    Exit;
  end;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if not Focused and CanFocus then
  begin
    SetFocus;
  end;

  var LIndex := ItemAtPos(AX, AY);
  if LIndex >= 0 then
  begin
    FSelectedIndex := LIndex;
    Invalidate;

    var LHandler := FOnItemClick;
    if Assigned(LHandler) then
    begin
      LHandler(Self, LIndex);
    end;
  end;
end;

procedure TTimeLine.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  { 스크롤바 드래그 중에는 아이템 호버 갱신 안 함 }
  if IsScrollDragging then
  begin
    Exit;
  end;

  var LNewHover := ItemAtPos(AX, AY);
  if LNewHover <> FHoverIndex then
  begin
    FHoverIndex := LNewHover;
    ChangeHotPart(LNewHover);   { 항목 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    Invalidate;

    var LHandler := FOnItemHover;
    if Assigned(LHandler) then
    begin
      LHandler(Self, LNewHover);
    end;
  end;
end;

procedure TTimeLine.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 콘텐츠 크기 갱신 — 베이스가 뷰포트/PPI 동기화 }
  RebuildRowTops;
  SetContentSize(ClientWidth, TotalHeight);

  { 콘텐츠 배경 — 스타일 Bg 우선, 미지정 시 Theme('bg') }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, STYLE_TRANSPARENT, LBgCol) then
  begin
    D2D.FillRect(ClientRect, LBgCol);
  end
  else
  begin
    D2D.Clear(Theme('bg'));
  end;

  { 균일행 가상화 — 가시 인덱스만 렌더(O(1) 매핑). Phase 1: 방향/모드는 수직 이벤트로 폴백. }
  if (FRowHeight > 0) and (GetCount > 0) then
  begin
    var LCount := GetCount;
    var LFirst := RowIndexAt(ScrollTop);
    if LFirst < 0 then
    begin
      LFirst := 0;
    end;

    var LLast := RowIndexAt(ScrollTop + ClientHeight);
    if LLast < 0 then
    begin
      LLast := LCount - 1;
    end;

    for var I := LFirst to LLast do
    begin
      var LTop := RowTop(I) - ScrollTop;
      PaintRow(I, LTop);
    end;
  end;

  { 테두리 — 본체 Bg 를 해석할 때 쓴 LStyle 을 재사용 }
  var LBorderCol: TColor;
  ResolveStyleColor(LStyle.BorderColor, Theme('border'), LBorderCol);
  D2D.DrawRect(ClientRect, LBorderCol, 0.6);

  { 오버레이 스크롤바 }
  PaintScrollBars(D2D);
end;

procedure TTimeLine.PaintRow(AIndex: Integer; ATop: Integer);
begin
  var LItem := GetItem(AIndex);
  var LRowH := RowHeightOf(AIndex);
  var LBottom := ATop + LRowH;
  var LCenterY := ATop + LRowH div 2;

  { owner draw — 기본 렌더 <b>앞에</b> 부른다. AHandled 를 세우면 아래를 통째로 건너뛴다. }
  if Assigned(FOnDrawItem) then
  begin
    var LHandled := False;
    FOnDrawItem(Self, D2D, AIndex, LItem, Rect(0, ATop, ClientWidth, LBottom),
      AIndex = FSelectedIndex, AIndex = FHoverIndex, LHandled);

    if LHandled then
    begin
      Exit;
    end;
  end;

  { 아이템 투명도 — 0 은 "지정 안 함" 이라 불투명으로 본다. }
  var LAlpha: Single := LItem.Alpha;
  if LAlpha <= 0 then
  begin
    LAlpha := 1.0;
  end
  else
  if LAlpha > 1 then
  begin
    LAlpha := 1.0;
  end;
  var LAxisX := AxisX;
  var LMarkerCol := MarkerColorOf(LItem);

  var LTextPad := MulDiv(CTextPadLogical, CurrentPPI, 96);
  var LGap := MulDiv(CGapLogical, CurrentPPI, 96);
  var LRight := ClientWidth - MulDiv(1, CurrentPPI, 96);

  { 제목/보조 텍스트 색 — 행마다 상태가 같으므로 1회씩만 해석해 재사용 }
  var LTitleFg: TColor;
  var LDescFg: TColor;
  ResolveStyleColor(ResolvedPartStyle('item', ssNormal).Fg, Theme('text'), LTitleFg);
  ResolveStyleColor(ResolvedPartStyle('accessory', ssNormal).Fg, Theme('text.secondary'), LDescFg);

  { 선택/호버 행 배경(옅게) }
  if AIndex = FSelectedIndex then
  begin
    var LSelBg: TColor;
    ResolveStyleColor(ResolvedPartStyle('item', ssSelected).Bg, Theme('accent'), LSelBg);

    { 주의: 포커스가 없으면 강조를 죽인다(Windows 표준) — 그대로 진하면 키보드가 지금 어디로
      가는지 알 수 없다. 지우지는 않는다(선택 자리는 여전히 읽혀야 한다). }
    var LSelAlpha: Single := 0.16;
    if not Focused then
    begin
      LSelAlpha := 0.07;
    end;

    D2D.FillRect(Rect(1, ATop, LRight, LBottom), LSelBg, LSelAlpha);

    { 키보드 커서 — 화살표가 옮기는 행을 점선으로 두른다. Focused 일 때만. }
    if Focused then
    begin
      D2D.DrawFocusRect(Rect(MulDiv(2, CurrentPPI, 96), ATop + 1, LRight - 1, LBottom - 1), LTitleFg, 0.55);
    end;
  end
  else
  begin
    { hover 배경은 진행률만큼 차오르고 빠진다. }
    var LHoverT := PartHoverAlpha(AIndex);
    if LHoverT > 0.001 then
    begin
      var LHoverBg: TColor;
      ResolveStyleColor(ResolvedPartStyle('item', ssHover).Bg, Theme('accent'), LHoverBg);
      D2D.FillRect(Rect(1, ATop, LRight, LBottom), LHoverBg, 0.08 * LHoverT);
    end;
  end;

  { 축 연결선(세로) — compact 는 얇은 안내선, 그 외는 마커 열을 관통.
    색·굵기는 프로퍼티로 제어한다(B 축). AxisColor=clNone 이면 테마 border. }
  var LAxisCol := FAxisColor;
  if LAxisCol = clNone then
  begin
    LAxisCol := Theme('border');
  end;

  D2D.DrawLine(LAxisX, ATop, LAxisX, LBottom, LAxisCol, 0.9, FAxisWidth);

  { 마커(색·모양). 아이콘이 있으면 위에 겹쳐 그린다. }
  PaintMarker(LAxisX, LCenterY, LMarkerCol, LItem.Shape, LAlpha);
  if LItem.IconName <> '' then
  begin
    var LIcon := ItemIcon(nil, -1, LItem.IconName);
    if LIcon <> nil then
    begin
      var LIconSz := FMarkerRadius * 2;
      LIcon.Draw(D2D, LAxisX - FMarkerRadius, LCenterY - FMarkerRadius, LIconSz, clWhite, 1.0);
    end;
  end;

  var LTimeText := '';
  if FTimeFormat <> '' then
  begin
    LTimeText := FormatDateTime(FTimeFormat, LItem.Time);
  end;

  { 스타일별 텍스트 배치 }
  case FEventStyle of
    tesCompact:
      begin
        { 시간 열(우측 정렬) | 마커 | 제목(한 줄) }
        var LTimeColW := MulDiv(CTimeColLogical, CurrentPPI, 96);
        D2D.DrawTextRect(Rect(0, ATop, LTimeColW, LBottom), LTimeText, taRightJustify,
          LDescFg);

        var LTitleLeft := LAxisX + FMarkerRadius + LGap;
        D2D.SetFont(Font.Name, Font.Size, True);
        D2D.DrawTextRect(Rect(LTitleLeft, ATop, LRight - LTextPad, LBottom), LItem.Title,
          taLeftJustify, LTitleFg);
        D2D.SetFont(Font.Name, Font.Size, False);
      end;
    tesAlternate:
      begin
        { 축 중앙, 짝수 인덱스는 오른쪽 / 홀수 인덱스는 왼쪽(우측 정렬) }
        var LTitleH := LRowH div 2;
        if (AIndex and 1) = 0 then
        begin
          var LContentLeft := LAxisX + FMarkerRadius + LGap;
          D2D.SetFont(Font.Name, Font.Size, True);
          D2D.DrawTextRect(Rect(LContentLeft, ATop, LRight - LTextPad, ATop + LTitleH),
            LItem.Title, taLeftJustify, LTitleFg);
          D2D.SetFont(Font.Name, Font.Size, False);
          D2D.DrawTextRect(Rect(LContentLeft, ATop + LTitleH, LRight - LTextPad, LBottom),
            LItem.Description, taLeftJustify, LDescFg);
        end
        else
        begin
          var LContentRight := LAxisX - FMarkerRadius - LGap;
          D2D.SetFont(Font.Name, Font.Size, True);
          D2D.DrawTextRect(Rect(LTextPad, ATop, LContentRight, ATop + LTitleH),
            LItem.Title, taRightJustify, LTitleFg);
          D2D.SetFont(Font.Name, Font.Size, False);
          D2D.DrawTextRect(Rect(LTextPad, ATop + LTitleH, LContentRight, LBottom),
            LItem.Description, taRightJustify, LDescFg);
        end;
      end;
  else
    begin
      { tesOneSide (기본): 축 좌측, 콘텐츠 우측(제목 + 설명 + 시간 라벨) }
      var LContentLeft := LAxisX + FMarkerRadius + LGap;
      var LTitleH := LRowH div 2;
      var LTimeW := MulDiv(96, CurrentPPI, 96);

      { 제목(굵게) — 우측 시간 라벨 공간 확보 }
      D2D.SetFont(Font.Name, Font.Size, True);
      D2D.DrawTextRect(Rect(LContentLeft, ATop, LRight - LTimeW - LTextPad, ATop + LTitleH),
        LItem.Title, taLeftJustify, LTitleFg);
      D2D.SetFont(Font.Name, Font.Size, False);

      { 시간 라벨(우측 상단, 보조색) }
      D2D.DrawTextRect(Rect(LRight - LTimeW - LTextPad, ATop, LRight - LTextPad, ATop + LTitleH),
        LTimeText, taRightJustify, LDescFg);

      { 설명(하단, 보조색) }
      D2D.DrawTextRect(Rect(LContentLeft, ATop + LTitleH, LRight - LTextPad, LBottom),
        LItem.Description, taLeftJustify, LDescFg);
    end;
  end;
end;

procedure TTimeLine.Resize;
begin
  inherited;

  UpdateContentSize;
end;

procedure TTimeLine.SetEventStyle(AValue: TTimelineEventStyle);
begin
  if FEventStyle = AValue then
  begin
    Exit;
  end;

  FEventStyle := AValue;
  Invalidate;
end;

procedure TTimeLine.SetMode(AValue: TTimelineMode);
begin
  { Phase 1: 이벤트만 완전 렌더. 그 외 모드는 저장만 하고 이벤트 렌더로 폴백한다. }
  if FMode = AValue then
  begin
    Exit;
  end;

  FMode := AValue;
  Invalidate;
end;

procedure TTimeLine.SetOrientation(AValue: TTimelineOrientation);
begin
  { Phase 1: 수직만 완전 렌더. 수평은 저장만 하고 수직 렌더로 폴백한다. }
  if FOrientation = AValue then
  begin
    Exit;
  end;

  FOrientation := AValue;
  Invalidate;
end;

procedure TTimeLine.SetRowHeight(AValue: Integer);
begin
  { RowHeight 는 물리 px. 최소값 보장. }
  if AValue < MulDiv(16, CurrentPPI, 96) then
  begin
    AValue := MulDiv(16, CurrentPPI, 96);
  end;

  if FRowHeight = AValue then
  begin
    Exit;
  end;

  FRowHeight := AValue;
  UpdateContentSize;
  Invalidate;
end;

procedure TTimeLine.SetSelectedIndex(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if FSelectedIndex = AValue then
  begin
    Exit;
  end;

  FSelectedIndex := AValue;

  { 주의: <b>고른 것은 보여야 한다 — 세터도 예외가 아니다.</b> 접근성 길
    (<c>UIAElementSelect</c>)은 처음부터 <see cref="EnsureVisible"/> 을 불렀는데 이 세터만
    빠져 있었다 — 코드가 선택을 옮기면 표시는 바뀌는데 눈금은 제자리에 남는다.
    주의: <c>csLoading</c> 에서는 건너뛴다: 스트리밍 도중에는 크기가 아직 정해지지 않았다. }
  if not (csLoading in ComponentState) then
  begin
    EnsureVisible(FSelectedIndex);
  end;

  Invalidate;
end;

procedure TTimeLine.SetTimeFormat(const AValue: string);
begin
  if FTimeFormat = AValue then
  begin
    Exit;
  end;

  FTimeFormat := AValue;
  Invalidate;
end;

procedure TTimeLine.SetVirtualCount(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FVirtualCount = AValue then
  begin
    Exit;
  end;

  FVirtualCount := AValue;
  FSelectedIndex := -1;
  FHoverIndex := -1;
  ScrollTop := 0;
  UpdateContentSize;
  Invalidate;
end;

procedure TTimeLine.UpdateContentSize;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 핸들 없을 때 ClientWidth 접근은 핸들을 강제 생성 → 부모 미설정 시 "no parent window".
    콘텐츠 폭은 Paint 에서 실제 ClientWidth 로 재설정되므로 핸들 없으면 0 으로 둔다. }
  var LWidth := 0;
  if HandleAllocated then
  begin
    LWidth := ClientWidth;
  end;

  RebuildRowTops;
  SetContentSize(LWidth, TotalHeight);
end;

procedure TTimeLine.RebuildRowTops;
begin
  FVarRowHeights := False;
  FRowTops := nil;

  { 가상 모드는 아이템별 높이를 쓰지 않는다 — 행마다 OnGetItem 을 불러 높이를 물으면
    수십만 행에서 인덱스↔Y 매핑이 O(1) 이 아니게 된다. }
  if (FVirtualCount > 0) or (FItems = nil) or (FItems.Count = 0) then
  begin
    Exit;
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    if FItems[I].Height > 0 then
    begin
      FVarRowHeights := True;
      Break;
    end;
  end;

  if not FVarRowHeights then
  begin
    Exit;   { 전부 기본 높이 — 곱셈 한 번이면 되므로 표를 만들지 않는다 }
  end;

  SetLength(FRowTops, FItems.Count + 1);
  FRowTops[0] := 0;
  for var I := 0 to FItems.Count - 1 do
  begin
    var LH := FRowHeight;
    if FItems[I].Height > 0 then
    begin
      LH := MulDiv(FItems[I].Height, CurrentPPI, 96);
    end;

    FRowTops[I + 1] := FRowTops[I] + LH;
  end;
end;

function TTimeLine.RowHeightOf(AIndex: Integer): Integer;
begin
  if FVarRowHeights and (AIndex >= 0) and (AIndex + 1 < Length(FRowTops)) then
  begin
    Result := FRowTops[AIndex + 1] - FRowTops[AIndex];
    Exit;
  end;

  Result := FRowHeight;
end;

function TTimeLine.RowTop(AIndex: Integer): Integer;
begin
  if FVarRowHeights and (AIndex >= 0) and (AIndex < Length(FRowTops)) then
  begin
    Result := FRowTops[AIndex];
    Exit;
  end;

  Result := AIndex * FRowHeight;
end;

function TTimeLine.TotalHeight: Integer;
begin
  if FVarRowHeights and (Length(FRowTops) > 0) then
  begin
    Result := FRowTops[High(FRowTops)];
    Exit;
  end;

  Result := GetCount * FRowHeight;
end;

function TTimeLine.RowIndexAt(AContentY: Integer): Integer;
begin
  Result := -1;
  if (AContentY < 0) or (GetCount = 0) then
  begin
    Exit;
  end;

  if not FVarRowHeights then
  begin
    if FRowHeight <= 0 then
    begin
      Exit;
    end;

    Result := AContentY div FRowHeight;
    if Result >= GetCount then
    begin
      Result := -1;
    end;

    Exit;
  end;

  { 누적 표에서 이분 탐색 — 행이 많아도 로그 시간이다. }
  var LLo := 0;
  var LHi := High(FRowTops) - 1;
  while LLo <= LHi do
  begin
    var LMid := (LLo + LHi) div 2;
    if AContentY < FRowTops[LMid] then
    begin
      LHi := LMid - 1;
    end
    else
    if AContentY >= FRowTops[LMid + 1] then
    begin
      LLo := LMid + 1;
    end
    else
    begin
      Result := LMid;
      Exit;
    end;
  end;
end;

procedure TTimeLine.WMGetDlgCode(var AMsg: TWMGetDlgCode);
begin
  AMsg.Result := DLGC_WANTARROWS or DLGC_WANTCHARS;
end;

function TTimeLine.UIARole: TUIARole;
begin
  Result := urList;
end;

function TTimeLine.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TTimeLine.UIAValue: string;
begin
  Result := '';
end;

function TTimeLine.UIASelectionKey: NativeInt;
begin
  Result := FSelectedIndex;
end;

function TTimeLine.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection, upScroll];
end;

function TTimeLine.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TTimeLine.UIAInvoke;
begin
  // 타임라인 루트는 Invoke 대상 아님(no-op).
end;

function TTimeLine.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TTimeLine.UIAToggle;
begin
  // no-op.
end;

function TTimeLine.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TTimeLine.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TTimeLine.UIAElements: TUIAElements;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 뷰포트에 걸친 가시 아이템만 노출한다.
  Result := nil;
  if (FRowHeight <= 0) or (GetCount = 0) then
  begin
    Exit;
  end;

  var LList := TList<TUIAElement>.Create;
  try
    var LCount := GetCount;

    { 주의: 항목이 적으면 전부 낸다 — 스크롤 밖을 빼면 같은 지시가 화면 상태에 따라
      다르게 동작하고, 선택 통지도 반쪽이 된다. }
    var LFirst := 0;
    var LLast := LCount - 1;
    if not UIAEmitAll(LCount) then
    begin
      LFirst := RowIndexAt(ScrollTop);
      if LFirst < 0 then
      begin
        LFirst := 0;
      end;

      LLast := RowIndexAt(ScrollTop + ClientHeight);
      if LLast < 0 then
      begin
        LLast := LCount - 1;
      end;

      if LLast >= LCount then
      begin
        LLast := LCount - 1;
      end;
    end;

    for var I := LFirst to LLast do
    begin
      var LItem := GetItem(I);
      var LTop := RowTop(I) - ScrollTop;
      var LClientRect := Rect(0, LTop, ClientWidth, LTop + RowHeightOf(I));
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urListItem;
      LElement.Name := LItem.Title;
      LElement.Value := LItem.Description;
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := (I = FSelectedIndex);
      LElement.Enabled := True;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TTimeLine.UIAElementInvoke(const AId: Integer);
begin
  UIAElementSelect(AId);
end;

procedure TTimeLine.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= GetCount) then
  begin
    Exit;
  end;

  FSelectedIndex := AId;
  EnsureVisible(AId);
  Invalidate;

  var LHandler := FOnItemClick;
  if Assigned(LHandler) then
  begin
    LHandler(Self, AId);
  end;
end;

procedure TTimeLine.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 타임라인 항목은 확장/축소 개념 없음(no-op).
end;

function TTimeLine.UIASelected: Boolean;
begin
  // 루트는 선택 항목형 컨트롤 아님(Selection 컨테이너).
  Result := False;
end;

procedure TTimeLine.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TTimeLine.UIAElementToggle(const AId: Integer);
begin
  // 타임라인 항목은 체크 토글 개념 없음(no-op).
end;

function TTimeLine.UIARange: TUIARange;
begin
  // RangeValue 패턴 미지원 — 기본값 반환.
  Result := Default(TUIARange);
end;

procedure TTimeLine.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TTimeLine.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원.
  Result := False;
end;

procedure TTimeLine.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
