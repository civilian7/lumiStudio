/// <summary>
///   아코디언 컨트롤. 헤더로 접고 펴는 패널을 세로로 쌓습니다.
/// </summary>
/// <remarks>
/// 각 패널은 두 가지 방식으로 콘텐츠를 담을 수 있습니다.
///  - Items: 문자열/아이콘 기반 데이터 아이템 목록 (아코디언이 직접 렌더링·클릭 처리)
///  - Content: 윈도우드 컨테이너(TAccordionSection)에 임의의 VCL 컨트롤을 Parent로 배치
/// 펼침 모드는 amSingle(한 번에 하나) / amMultiple(다중) 을 런타임에 전환합니다.
/// AutoHeight=True 면 전체 패널 높이에 맞춰 컨트롤 높이를 자동 조정하므로,
/// 스크롤이 필요하면 TScrollBox 등에 담아 사용합니다.
/// TCustomContainer 기반: 테두리/radius/ChangeScale DPI 표준화.
/// TAccordionSection: TContainerSection 기반(BgColor/FallbackBg 공통화).
/// </remarks>
unit Vcl.Accordion;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Math,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.AnimTypes,
  Vcl.Animate,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.ImgList,
  Vcl.Container,
  Vcl.UIAProvider,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

type
  TAccordion = class;
  TAccordionPanel = class;

  /// <summary>
  ///   디자인 중 짜는 패널 정의 하나 — <see cref="TAccordion.PanelDefs"/> 의 항목. 정의가 있으면 아코디언이 이것으로 패널을 만든다.
  /// </summary>
  TAccordionPanelDef = class(TCollectionItem)
  private
    FContentHeight: Integer;
    FExpanded: Boolean;
    FIconName: string;
    FItems: TStrings;
    FTitle: string;
    procedure SetContentHeight(AValue: Integer);
    procedure SetExpanded(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetItems(AValue: TStrings);
    procedure SetTitle(const AValue: string);
    procedure ItemsChanged(Sender: TObject);
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>머리글 제목.</summary>
    property Title: string read FTitle write SetTitle;
    /// <summary>머리글 아이콘(SC 아이콘 이름).</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>처음에 펼쳐 둘지.</summary>
    property Expanded: Boolean read FExpanded write SetExpanded default False;
    /// <summary>본문 높이(0 이면 항목 수로).</summary>
    property ContentHeight: Integer read FContentHeight write SetContentHeight default 0;
    /// <summary>본문 항목 — 한 줄에 하나(글).</summary>
    property Items: TStrings read FItems write SetItems;
  end;

  /// <summary>패널 정의 목록 — 바뀌면 아코디언이 패널을 다시 만든다.</summary>
  TAccordionPanelDefs = class(TOwnedCollection)
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>빈 패널 정의를 끝에 더하고 돌려준다. 아코디언은 패널을 다시 만든다.</summary>
    function Add: TAccordionPanelDef;
  end;

  /// <summary>
  ///   아코디언 펼침 모드
  /// </summary>
  TAccordionMode = (
    amSingle,
    amMultiple
  );

  /// <summary>
  ///   아코디언 패널에 표시되는 데이터 아이템.
  /// </summary>
  TAccordionItem = class
  private
    FCaption: string;
    FEnabled: Boolean;
    FIconName: string;
    FImageIndex: Integer;
    FTag: Integer;
  public
    constructor Create;

    /// <summary>
    ///   표시 텍스트
    /// </summary>
    property Caption: string read FCaption write FCaption;
    /// <summary>
    ///   활성 여부. False면 흐리게 표시되고 클릭이 무시됩니다.
    /// </summary>
    property Enabled: Boolean read FEnabled write FEnabled;
    /// <summary>
    ///   SVG 아이콘 이름 (빈 문자열이면 아이콘 없음). ImageIndex 가 유효하면 그쪽이 우선.
    /// </summary>
    property IconName: string read FIconName write FIconName;
    /// <summary>TAccordion.Images 의 아이콘 인덱스. -1(기본)이면 IconName 을 쓴다.</summary>
    property ImageIndex: Integer read FImageIndex write FImageIndex;
    /// <summary>
    ///   사용자 정의 태그
    /// </summary>
    property Tag: Integer read FTag write FTag;
  end;

  /// <summary>
  ///   패널 본문에 임의의 자식 컨트롤을 호스팅하는 윈도우드 컨테이너.
  ///   TContainerSection 기반: BgColor/FallbackBg/Paint 공통화.
  /// </summary>
  TAccordionSection = class(TContainerSection)
  private
    { 소유 패널 역참조(비소유, weak 취지) — TAccordionPanel.Create 에서 같은 유닛 내 직접 대입.
      UIAName/UIAExpanded/UIAExpandSelf 가 실제 패널 제목·펼침 상태를 조회/토글하는 데 사용한다. }
    FPanel: TAccordionPanel;
  protected
    /// <summary>
    ///   BgColor가 clNone일 때 반환할 폴백 색. 아코디언 테마 bg를 따릅니다.
    /// </summary>
    function  FallbackBg: TColor; override;

    // IAccessibleControl override — 패널 헤더 제목을 Name 으로, 펼침 상태를 ExpandCollapse 로 노출.
    // 헤더 클릭에 의한 인라인 펼침/축소는 모달이 아니므로 UI 스레드에서 직접 토글해도 안전하다.
    function  UIAName: string; override;
    function  UIAPatterns: TUIAPatterns; override;
    function  UIAExpanded: Boolean; override;
    procedure UIAExpandSelf(const AExpand: Boolean); override;
  public
    property BgColor;
  end;

  /// <summary>
  ///   아코디언 패널. 헤더 + 아이템 목록 + 윈도우드 콘텐츠 영역.
  /// </summary>
  TAccordionPanel = class
  private
    FAccordion: TAccordion;
    FContent: TAccordionSection;
    FContentHeight: Integer;
    FExpanded: Boolean;
    FIconName: string;
    FItems: TObjectList<TAccordionItem>;
    FTag: Integer;
    FTitle: string;
    FTop: Integer; { 레이아웃 캐시 — 헤더 상단 Y }

    function  GetExpanded: Boolean;
    procedure SetContentHeight(AValue: Integer);
    procedure SetExpanded(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetTitle(const AValue: string);
  public
    constructor Create(AAccordion: TAccordion);
    destructor Destroy; override;

    /// <summary>
    ///   데이터 아이템을 추가합니다.
    /// </summary>
    /// <param name="ACaption">표시 텍스트</param>
    /// <param name="AIconName">SVG 아이콘 이름 (선택)</param>
    /// <returns>추가된 아이템</returns>
    function  AddItem(const ACaption: string; const AIconName: string = ''): TAccordionItem;

    /// <summary>
    ///   이 패널의 모든 아이템을 제거합니다.
    /// </summary>
    procedure ClearItems;

    /// <summary>
    ///   임의의 자식 컨트롤을 배치할 수 있는 윈도우드 콘텐츠 섹션.
    ///   ContentHeight를 0보다 크게 설정해야 펼침 시 표시됩니다.
    /// </summary>
    property Content: TAccordionSection read FContent;
    /// <summary>
    ///   콘텐츠 섹션 높이(픽셀). 0이면 콘텐츠 영역을 표시하지 않습니다.
    /// </summary>
    property ContentHeight: Integer read FContentHeight write SetContentHeight;
    /// <summary>
    ///   펼침 상태. amSingle 모드에서 True로 설정하면 다른 패널은 접힙니다.
    /// </summary>
    property Expanded: Boolean read GetExpanded write SetExpanded;
    /// <summary>
    ///   헤더 SVG 아이콘 이름
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   데이터 아이템 목록
    /// </summary>
    property Items: TObjectList<TAccordionItem> read FItems;
    /// <summary>
    ///   사용자 정의 태그
    /// </summary>
    property Tag: Integer read FTag write FTag;
    /// <summary>
    ///   헤더 제목
    /// </summary>
    property Title: string read FTitle write SetTitle;
  end;

  /// <summary>
  ///   패널 펼침/접힘 이벤트
  /// </summary>
  TAccordionPanelEvent = procedure(ASender: TObject; APanel: TAccordionPanel) of object;

  /// <summary>
  ///   아이템 클릭 이벤트
  /// </summary>
  TAccordionItemEvent = procedure(ASender: TObject; APanel: TAccordionPanel; AItem: TAccordionItem) of object;

  /// <summary>
  ///   아코디언 컨트롤. 패널을 세로로 쌓아 접고 펼칩니다.
  ///   TCustomContainer 기반으로 테두리/radius/DPI를 표준화합니다.
  ///   FHeaderHeight/FItemHeight/FItemIndent 은 물리 픽셀로 보관하며
  ///   Create에서 MulDiv로 초기화하고 ChangeScale에서 재계산합니다.
  /// </summary>
  /// <remarks>
  ///   주의: <see cref="TContentPanel"/> 와의 구분(구조 검토 R2-1) — 이쪽은 <b>여러 섹션</b>이
  ///   세로로 쌓이고 <b>동시에 여러 개를 펼 수 있다</b>. 헤더 하나에 본문 하나짜리 접이식이면
  ///   <c>TContentPanel</c> 이다. 아코디언을 "하나만 펴기" 로 설정하면 화면이 비슷해 보이는데,
  ///   그것은 <b>한쪽의 특수 설정</b>일 뿐 기능이 겹치는 것이 아니다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TAccordion = class(TCustomContainer)
  private
    FAnimateCollapse: Boolean;
    FAnimPanel: TAccordionPanel;   { 현재 트윈 중인 패널(없으면 nil) — 비소유 참조 }
    FAnimProgress: Single;
    FAnimTarget: Single;
    FAutoHeight: Boolean;
    FFocusItem: Integer;    { 키보드 커서의 항목. -1 이면 커서가 헤더에 있다 }
    FFocusPanel: Integer;
    FHeaderHeight: Integer;
    FHoverItem: Integer;
    FHoverPanel: Integer;
    FImagesLink: TImageListLink;
    FItemHeight: Integer;
    FItemIndent: Integer;
    FLayouting: Boolean;
    FMode: TAccordionMode;
    FPanels: TObjectList<TAccordionPanel>;
    FPanelDefs: TAccordionPanelDefs;
    FShowDivider: Boolean;

    FOnCollapse: TAccordionPanelEvent;
    FOnExpand: TAccordionPanelEvent;
    FOnItemClick: TAccordionItemEvent;
    function  IsPanelDefsStored: Boolean;
    procedure SetPanelDefs(AValue: TAccordionPanelDefs);
    procedure SetItemIndent(AValue: Integer);

    function  CanAnimateCollapse: Boolean;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>(패널, 항목) 커서를 세로 목록의 몇 번째 자리인지로 바꾼다. 없으면 -1.</summary>
    function  FocusOrdinalOf(APanel: Integer; AItem: Integer): Integer;
    /// <summary>커서가 설 수 있는 자리의 개수(헤더 + 펼친 패널의 항목).</summary>
    function  FocusSpotCount: Integer;
    /// <summary>세로 목록의 AOrdinal 번째 자리를 (패널, 항목)으로 되돌린다.</summary>
    procedure FocusSpotAt(AOrdinal: Integer; out APanel: Integer; out AItem: Integer);
    function  GetImages: TImageList;
    procedure HitTest(AY: Integer; out APanel: Integer; out AItem: Integer);
    function  PanelBodyHeight(APanel: TAccordionPanel): Integer;
    function  PanelTotalHeight(APanel: TAccordionPanel): Integer;
    procedure SetAnimateCollapse(AValue: Boolean);
    procedure SetAutoHeight(AValue: Boolean);
    procedure SetImages(AValue: TImageList);
    procedure SetHeaderHeight(AValue: Integer);
    procedure SetItemHeight(AValue: Integer);
    procedure SetMode(AValue: TAccordionMode);
    procedure SetShowDivider(AValue: Boolean);
    /// <summary>
    ///   지정한 패널의 접힘↔펼침 콘텐츠 높이 트윈 애니메이션을 시작합니다
    ///   (CanAnimateCollapse=True 일 때만 호출). 다른 패널이 이미 트윈 중이면 즉시 확정 후 전환합니다.
    /// </summary>
    procedure StartPanelAnim(APanel: TAccordionPanel);
  protected
    /// <summary>스트리밍이 끝나면 패널 정의로 패널을 만든다.</summary>
    procedure Loaded; override;
    /// <summary>디자인 중 머리글 → 그 패널 정의.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>디자인 중 머리글을 누르면 펼침을 바꾼다(정의의 Expanded — DFM 에 남는다).</summary>
    procedure DesignItemClick(AItem: TPersistent); override;
    /// <summary>커서 자리 하나를 실행합니다 — 헤더면 펼침 토글, 항목이면 OnItemClick.</summary>
    /// <param name="APanel">패널 인덱스. 범위 밖이면 아무 일도 하지 않습니다.</param>
    /// <param name="AItem">항목 인덱스. -1 이면 헤더입니다.</param>
    /// <remarks>마우스 클릭과 키보드 Enter 가 <b>같은 경로</b>를 타도록 여기 한 곳에 둔다 —
    /// 경로가 갈리면 나중에 한쪽만 고쳐진다.</remarks>
    procedure ActivateSpot(APanel: Integer; AItem: Integer); virtual;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DoEnter; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    procedure ThemeChanged; override;
    /// <summary>화살표 키를 직접 받는다. 주의: DLGC_WANTALLKEYS 는 쓰지 않는다 — Tab 까지
    /// 삼켜 탭 이동이 막힌다.</summary>
    function  WantKeyDlgCode: Word; override;
  public
    /// <summary>False — 값을 넣는 칸이 아니라 Enter 로 칸을 옮길 때 지나친다.</summary>
    function TakesEntry: Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   새 패널을 추가합니다.
    /// </summary>
    /// <param name="ATitle">헤더 제목</param>
    /// <param name="AIconName">헤더 SVG 아이콘 이름 (선택)</param>
    /// <returns>추가된 패널</returns>
    function  AddPanel(const ATitle: string; const AIconName: string = ''): TAccordionPanel;

    /// <summary>
    ///   모든 패널을 제거합니다.
    /// </summary>
    procedure Clear;

    /// <summary>
    ///   지정한 패널의 펼침 상태를 설정합니다. amSingle 모드에서 펼치면
    ///   다른 패널은 자동으로 접힙니다. 패널 이벤트(OnExpand/OnCollapse)를 발생시킵니다.
    /// </summary>
    /// <param name="APanel">대상 패널</param>
    /// <param name="AExpanded">펼침 여부</param>
    procedure SetPanelExpanded(APanel: TAccordionPanel; AExpanded: Boolean);

    /// <summary>
    ///   패널 추가/제거나 펼침 상태 변경 후 레이아웃을 다시 계산합니다.
    ///   일반적으로 자동 호출되므로 직접 호출할 필요는 없습니다.
    /// </summary>
    procedure UpdateLayout;

    /// <summary>
    ///   패널 목록
    /// </summary>
    property Panels: TObjectList<TAccordionPanel> read FPanels;
    /// <summary>
    ///   패널 정의로 패널을 다시 만든다 — 정의가 없으면 아무것도 하지 않는다(코드로 AddPanel 한 패널은 그대로).
    /// </summary>
    procedure RebuildFromDefs;
  published
    /// <summary>항목 ImageIndex 로 아이콘을 그릴 SVG 이미지 리스트. 비우면 항목의 IconName 을 쓴다.</summary>
    property Images: TImageList read GetImages write SetImages;
    /// <summary>
    ///   디자인 중 짜는 패널(제목·아이콘·펼침·항목) — 정의가 있으면 이것으로 패널을 만든다. 코드로 짜려면 비워 두고 AddPanel.
    /// </summary>
    property PanelDefs: TAccordionPanelDefs read FPanelDefs write SetPanelDefs stored IsPanelDefsStored;
    /// <summary>헤더가 오너드로우라 키보드로 펼치려면 탭 정지점이어야 한다 — 기본 True.</summary>
    property TabStop default True;
    /// <summary>
    ///   패널 접기/펼치기를 콘텐츠 높이 트윈 애니메이션으로 전환할지 여부 (기본 True).
    ///   False 이거나, 로딩(DFM 스트리밍) 중이거나, 컨트롤 핸들이 아직 없으면 즉시 전환됩니다.
    /// </summary>
    property AnimateCollapse: Boolean read FAnimateCollapse write SetAnimateCollapse default True;
    /// <summary>
    ///   True면 전체 패널 높이에 맞춰 컨트롤 Height를 자동 조정합니다(기본 True).
    /// </summary>
    property AutoHeight: Boolean read FAutoHeight write SetAutoHeight default True;
    /// <summary>
    ///   헤더 높이 (96DPI 기준 기본 36, 최소 24). 물리 픽셀로 보관됩니다.
    /// </summary>
    property HeaderHeight: Integer read FHeaderHeight write SetHeaderHeight default PANEL_HEADER_HEIGHT;
    /// <summary>
    ///   아이템 높이 (96DPI 기준 기본 28, 최소 16). 물리 픽셀로 보관됩니다.
    /// </summary>
    property ItemHeight: Integer read FItemHeight write SetItemHeight default 28;
    /// <summary>
    ///   아이템 들여쓰기 (96DPI 기준 기본 24). 물리 픽셀로 보관됩니다.
    /// </summary>
    property ItemIndent: Integer read FItemIndent write SetItemIndent default 24;
    /// <summary>
    ///   펼침 모드 (단일/다중)
    /// </summary>
    property Mode: TAccordionMode read FMode write SetMode default amSingle;
    /// <summary>
    ///   헤더/콘텐츠 구분선 표시 여부 (기본 True)
    /// </summary>
    property ShowDivider: Boolean read FShowDivider write SetShowDivider default True;

    /// <summary>
    ///   패널이 접힐 때 발생
    /// </summary>
    property OnCollapse: TAccordionPanelEvent read FOnCollapse write FOnCollapse;
    /// <summary>
    ///   패널이 펼쳐질 때 발생
    /// </summary>
    property OnExpand: TAccordionPanelEvent read FOnExpand write FOnExpand;
    /// <summary>
    ///   아이템 클릭 시 발생
    /// </summary>
    property OnItemClick: TAccordionItemEvent read FOnItemClick write FOnItemClick;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  Vcl.Style,
  Vcl.Svg;
{$ENDREGION}

{ 96DPI 기준 논리 상수 — 렌더 시 at-use MulDiv }
const
  CPadH = 12;
  CIconSize = 16;
  CIconGap = 6;

  { hover 전환용 부분 ID 인코딩 — 여기서만 쓴다.
    주의: 이 컨트롤의 hover 대상은 (패널, 항목) 두 축이라 정수 하나로 접어야 한다.
      한 패널의 항목 수가 이 값을 넘으면 다른 패널과 ID 가 겹친다(현실적으로 없다). }
  CItemsPerPanel = 4096;

/// <summary>(패널, 항목) 좌표를 부분 ID 하나로 접는다. 둘 중 하나라도 없으면 NO_PART.</summary>
function ItemPartId(APanel, AItem: Integer): Integer;
begin
  if (APanel < 0) or (AItem < 0) then
  begin
    Exit(NO_PART);
  end;

  Result := APanel * CItemsPerPanel + AItem;
end;

{ 96DPI 기준 기본값 상수 — FHeaderHeight/FItemHeight/FItemIndent 초기화용 }
const
  CDefaultHeaderH = PANEL_HEADER_HEIGHT;   // 패널 제목 헤더 공용 표준(Vcl.Controls)
  CDefaultItemH   = 28;
  CDefaultIndent  = 24;

{$REGION 'TAccordionItem'}

constructor TAccordionItem.Create;
begin
  inherited;

  FEnabled := True;
  FImageIndex := -1;
end;

{$ENDREGION}

{$REGION 'TAccordionSection'}

function TAccordionSection.FallbackBg: TColor;
begin
  { 아코디언 섹션 폴백: 테마 bg }
  Result := Theme('bg');
end;

function TAccordionSection.UIAName: string;
begin
  if Assigned(FPanel) and (FPanel.Title <> '') then
  begin
    Exit(FPanel.Title);
  end;

  Result := inherited UIAName;
end;

function TAccordionSection.UIAPatterns: TUIAPatterns;
begin
  Result := [upExpandCollapse];
end;

function TAccordionSection.UIAExpanded: Boolean;
begin
  Result := Assigned(FPanel) and FPanel.Expanded;
end;

procedure TAccordionSection.UIAExpandSelf(const AExpand: Boolean);
begin
  { 헤더 클릭과 동일한 인라인 토글 — 모달이 아니므로 직접 호출 가능(SetPanelExpanded 경유). }
  if Assigned(FPanel) then
  begin
    FPanel.Expanded := AExpand;
  end;
end;

{$ENDREGION}

{$REGION 'TAccordionPanel'}

constructor TAccordionPanel.Create(AAccordion: TAccordion);
begin
  inherited Create;

  FAccordion := AAccordion;
  FExpanded := False;
  FContentHeight := 0;
  FItems := TObjectList<TAccordionItem>.Create(True);

  { Owner=nil — 수명은 패널이 직접 관리(Destroy에서 해제). Parent만 아코디언으로 지정. }
  FContent := TAccordionSection.Create(nil);
  FContent.Parent := FAccordion;
  FContent.Visible := False;
  FContent.FPanel := Self;   { UIA 역참조 — 같은 유닛 내 직접 대입(private 필드) }
end;

destructor TAccordionPanel.Destroy;
begin
  FItems.Free;
  FContent.Free;

  inherited;
end;

function TAccordionPanel.AddItem(const ACaption: string; const AIconName: string): TAccordionItem;
begin
  Result := TAccordionItem.Create;
  Result.Caption := ACaption;
  Result.IconName := AIconName;
  FItems.Add(Result);
  FAccordion.UpdateLayout;
end;

procedure TAccordionPanel.ClearItems;
begin
  FItems.Clear;
  FAccordion.UpdateLayout;
end;

function TAccordionPanel.GetExpanded: Boolean;
begin
  Result := FExpanded;
end;

procedure TAccordionPanel.SetContentHeight(AValue: Integer);
begin
  if AValue < 0 then
    AValue := 0;

  if FContentHeight <> AValue then
  begin
    FContentHeight := AValue;
    FAccordion.UpdateLayout;
  end;
end;

procedure TAccordionPanel.SetExpanded(AValue: Boolean);
begin
  FAccordion.SetPanelExpanded(Self, AValue);
end;

procedure TAccordionPanel.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    FAccordion.Invalidate;
  end;
end;

procedure TAccordionPanel.SetTitle(const AValue: string);
begin
  if FTitle <> AValue then
  begin
    FTitle := AValue;
    FAccordion.Invalidate;
  end;
end;

{$ENDREGION}

{$REGION 'TAccordion'}

procedure TAccordion.SetItemIndent(AValue: Integer);
begin
  if FItemIndent <> AValue then
  begin
    FItemIndent := AValue;

    { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리. }
    UpdateLayout;
  end;
end;

function TAccordion.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TAccordion.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csOpaque];
  GiveColor(Theme('bg'));
  Width := 320;
  Height := 200;

  { 헤더·항목이 오너드로우라 자식 컨트롤이 없다 — 켜지 않으면 키보드로 패널을 펼칠
    방법이 아예 없다. }
  TabStop := True;

  FAnimateCollapse := True;
  FAutoHeight := True;
  FFocusItem := -1;
  FFocusPanel := -1;

  { 사용자 설정 높이/들여쓰기 필드: 96DPI 논리 기본값을 현재 PPI 로 초기화 → 물리 픽셀 보관 }
  FHeaderHeight := MulDiv(CDefaultHeaderH, CurrentPPI, 96);
  FItemHeight   := MulDiv(CDefaultItemH, CurrentPPI, 96);
  FItemIndent   := MulDiv(CDefaultIndent, CurrentPPI, 96);

  FHoverItem := -1;
  FHoverPanel := -1;
  FMode := amSingle;
  FShowDivider := True;
  FPanels := TObjectList<TAccordionPanel>.Create(True);
  FPanelDefs := TAccordionPanelDefs.Create(Self, TAccordionPanelDef);
  FImagesLink := TImageListLink.Create(Self);
end;

function TAccordion.GetImages: TImageList;
begin
  Result := FImagesLink.Images;
end;

procedure TAccordion.SetImages(AValue: TImageList);
begin
  FImagesLink.Images := AValue;
end;

procedure TAccordion.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if Assigned(FImagesLink) then
  begin
    FImagesLink.HandleNotification(AComponent, AOperation);
  end;
end;

destructor TAccordion.Destroy;
begin
  { 진행 중인 애니메이션을 끊는다(엔진이 대상 파괴도 감시하지만 명시적으로). }
  TAnimate.Stop(Self);

  { 패널(→ 섹션)을 inherited 이전에 해제 — 아코디언이 유효할 때 자식 섹션을 정리. }
  FPanels.Free;
  FPanels := nil;
  FreeAndNil(FPanelDefs);
  FreeAndNil(FImagesLink);

  inherited;
end;

function TAccordion.CanAnimateCollapse: Boolean;
begin
  { AnimateCollapse=False, 로딩 중(DFM 스트리밍), 핸들 미할당(아직 화면에 붙지 않은 동적 컨트롤)
    이면 애니메이션 없이 즉시 전환한다. }
  Result := FAnimateCollapse and HandleAllocated and not (csLoading in ComponentState);
end;

procedure TAccordion.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { 물리 픽셀로 보관하는 레이아웃 필드를 새 배율에 맞게 재계산 }
  FHeaderHeight := MulDiv(FHeaderHeight, M, D);
  FItemHeight   := MulDiv(FItemHeight, M, D);
  FItemIndent   := MulDiv(FItemIndent, M, D);

  { 주의: ContentHeight 도 같은 물리 픽셀이다 — 헤더만 커지고 콘텐츠 섹션이 옛 배율로 남으면
    모니터를 옮길 때 섹션 안 자식이 잘린다. }
  for var LPanel in FPanels do
  begin
    LPanel.FContentHeight := MulDiv(LPanel.FContentHeight, M, D);
  end;

  inherited;
end;

{$REGION 'TAccordionPanelDef'}
constructor TAccordionPanelDef.Create(ACollection: TCollection);
begin
  FItems := TStringList.Create;
  TStringList(FItems).OnChange := ItemsChanged;
  inherited;
end;

destructor TAccordionPanelDef.Destroy;
begin
  inherited;
  FItems.Free;
end;

procedure TAccordionPanelDef.Assign(ASource: TPersistent);
begin
  if ASource is TAccordionPanelDef then
  begin
    var S := TAccordionPanelDef(ASource);
    FTitle := S.FTitle;
    FIconName := S.FIconName;
    FExpanded := S.FExpanded;
    FContentHeight := S.FContentHeight;
    FItems.Assign(S.FItems);
    Changed(False);
    Exit;
  end;

  inherited;
end;

function TAccordionPanelDef.GetDisplayName: string;
begin
  Result := FTitle;
  if Result = '' then
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure TAccordionPanelDef.ItemsChanged(Sender: TObject);
begin
  Changed(False);
end;

procedure TAccordionPanelDef.SetContentHeight(AValue: Integer);
begin
  if FContentHeight <> AValue then
  begin
    FContentHeight := AValue;
    Changed(False);
  end;
end;

procedure TAccordionPanelDef.SetExpanded(AValue: Boolean);
begin
  if FExpanded <> AValue then
  begin
    FExpanded := AValue;
    Changed(False);
  end;
end;

procedure TAccordionPanelDef.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Changed(False);
  end;
end;

procedure TAccordionPanelDef.SetItems(AValue: TStrings);
begin
  FItems.Assign(AValue);
end;

procedure TAccordionPanelDef.SetTitle(const AValue: string);
begin
  if FTitle <> AValue then
  begin
    FTitle := AValue;
    Changed(False);
  end;
end;

function TAccordionPanelDefs.Add: TAccordionPanelDef;
begin
  Result := TAccordionPanelDef(inherited Add);
end;

procedure TAccordionPanelDefs.Update(AItem: TCollectionItem);
begin
  inherited;
  if GetOwner is TAccordion then
  begin
    TAccordion(GetOwner).RebuildFromDefs;
  end;
end;
{$ENDREGION}

function TAccordion.IsPanelDefsStored: Boolean;
begin
  Result := FPanelDefs.Count > 0;
end;

procedure TAccordion.SetPanelDefs(AValue: TAccordionPanelDefs);
begin
  FPanelDefs.Assign(AValue);
end;

procedure TAccordion.Loaded;
begin
  inherited;
  RebuildFromDefs;
end;

procedure TAccordion.RebuildFromDefs;
begin
  if (csLoading in ComponentState) or (csDestroying in ComponentState) or not Assigned(FPanels) or
     not Assigned(FPanelDefs) or (FPanelDefs.Count = 0) then
  begin
    Exit;
  end;

  Clear;
  for var I := 0 to FPanelDefs.Count - 1 do
  begin
    var D := TAccordionPanelDef(FPanelDefs.Items[I]);
    var P := AddPanel(D.Title, D.IconName);
    for var S in D.Items do
    begin
      P.AddItem(S);
    end;

    if D.ContentHeight > 0 then
    begin
      P.ContentHeight := D.ContentHeight;
    end;

    if D.Expanded then
    begin
      P.Expanded := True;
    end;
  end;

  UpdateLayout;
  Invalidate;
end;

function TAccordion.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;
  if FPanels.Count <> FPanelDefs.Count then
  begin
    Exit;
  end;

  for var I := 0 to FPanels.Count - 1 do
  begin
    var LTop := FPanels[I].FTop;
    if (AY >= LTop) and (AY < LTop + FHeaderHeight) and (AX >= 0) and (AX < ClientWidth) then
    begin
      Exit(FPanelDefs.Items[I]);
    end;
  end;
end;

procedure TAccordion.DesignItemClick(AItem: TPersistent);
begin
  if AItem is TAccordionPanelDef then
  begin
    var D := TAccordionPanelDef(AItem);
    D.Expanded := not D.Expanded;
    DesignModified(Self);
  end;
end;

function TAccordion.AddPanel(const ATitle: string; const AIconName: string): TAccordionPanel;
begin
  Result := TAccordionPanel.Create(Self);
  Result.FTitle := ATitle;
  Result.FIconName := AIconName;
  FPanels.Add(Result);
  UpdateLayout;
end;

procedure TAccordion.Clear;
begin
  { 진행 중인 콜랩스 애니메이션을 멈추고 대상 참조를 끊는다 — FPanels.Clear(OwnsObjects) 가 패널을
    해제하면 FAnimPanel 이 댕글링이 되어 이후 틱/재사용 주소가 오인될 수 있다(Destroy 와 동일 방어). }
  TAnimate.Stop(Self);

  FAnimPanel := nil;

  FPanels.Clear;
  ChangeHotPart(NO_PART);
  FFocusPanel := -1;
  FFocusItem := -1;
  FHoverPanel := -1;
  FHoverItem := -1;
  UpdateLayout;
end;

procedure TAccordion.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if (FHoverPanel >= 0) or (FHoverItem >= 0) then
  begin
    FHoverPanel := -1;
    FHoverItem := -1;
    Invalidate;
  end;
end;

function TAccordion.FocusSpotCount: Integer;
begin
  Result := 0;

  for var I := 0 to FPanels.Count - 1 do
  begin
    Inc(Result);

    { 접힌 패널의 항목은 화면에 없다 — 맞히기(HitTest)와 같은 기준으로 건너뛴다. }
    if FPanels[I].FExpanded then
    begin
      Inc(Result, FPanels[I].FItems.Count);
    end;
  end;
end;

procedure TAccordion.FocusSpotAt(AOrdinal: Integer; out APanel: Integer; out AItem: Integer);
begin
  APanel := -1;
  AItem := -1;

  var LRest := AOrdinal;
  for var I := 0 to FPanels.Count - 1 do
  begin
    if LRest = 0 then
    begin
      APanel := I;

      Exit;
    end;

    Dec(LRest);

    if FPanels[I].FExpanded then
    begin
      if LRest < FPanels[I].FItems.Count then
      begin
        APanel := I;
        AItem := LRest;

        Exit;
      end;

      Dec(LRest, FPanels[I].FItems.Count);
    end;
  end;
end;

function TAccordion.FocusOrdinalOf(APanel: Integer; AItem: Integer): Integer;
begin
  Result := -1;
  if (APanel < 0) or (APanel >= FPanels.Count) then
  begin
    Exit;
  end;

  var LOrd := 0;
  for var I := 0 to APanel - 1 do
  begin
    Inc(LOrd);
    if FPanels[I].FExpanded then
    begin
      Inc(LOrd, FPanels[I].FItems.Count);
    end;
  end;

  if AItem < 0 then
  begin
    Exit(LOrd);
  end;

  { 접혀 있거나 지워진 항목을 가리키는 커서는 "없는 자리"다 — 다음 화살표에서 맨 위부터
    다시 출발한다. }
  if not FPanels[APanel].FExpanded or (AItem >= FPanels[APanel].FItems.Count) then
  begin
    Exit;
  end;

  Result := LOrd + 1 + AItem;
end;

procedure TAccordion.HitTest(AY: Integer; out APanel: Integer; out AItem: Integer);
begin
  APanel := -1;
  AItem := -1;

  for var I := 0 to FPanels.Count - 1 do
  begin
    var LPanel := FPanels[I];

    { 헤더 밴드 }
    if (AY >= LPanel.FTop) and (AY < LPanel.FTop + FHeaderHeight) then
    begin
      APanel := I;
      AItem := -1;

      Exit;
    end;

    { 아이템 밴드 (펼친 경우만) }
    if LPanel.FExpanded and (LPanel.FItems.Count > 0) then
    begin
      var LItemsTop := LPanel.FTop + FHeaderHeight;
      if (AY >= LItemsTop) and (AY < LItemsTop + LPanel.FItems.Count * FItemHeight) then
      begin
        APanel := I;
        AItem := (AY - LItemsTop) div FItemHeight;

        Exit;
      end;
    end;
  end;
end;

function TAccordion.PanelBodyHeight(APanel: TAccordionPanel): Integer;
begin
  { 애니메이션 중인 패널은 진행률로 보간한 높이를 쓴다 — FExpanded 는 토글 시점에 이미
    최종값으로 바뀌어 있으므로 이 분기가 없으면 트윈 도중에도 즉시 0/full 로 튄다. }
  if APanel = FAnimPanel then
  begin
    Result := Round(FAnimProgress * (APanel.FItems.Count * FItemHeight + APanel.FContentHeight));
    Exit;
  end;

  Result := 0;

  if not APanel.FExpanded then
  begin
    Exit;
  end;

  Result := APanel.FItems.Count * FItemHeight + APanel.FContentHeight;
end;

function TAccordion.PanelTotalHeight(APanel: TAccordionPanel): Integer;
begin
  Result := FHeaderHeight + PanelBodyHeight(APanel);
end;

procedure TAccordion.SetAutoHeight(AValue: Boolean);
begin
  if FAutoHeight <> AValue then
  begin
    FAutoHeight := AValue;
    UpdateLayout;
  end;
end;

procedure TAccordion.SetHeaderHeight(AValue: Integer);
begin
  if AValue < 24 then
    AValue := 24;

  if FHeaderHeight <> AValue then
  begin
    FHeaderHeight := AValue;
    UpdateLayout;
  end;
end;

procedure TAccordion.SetItemHeight(AValue: Integer);
begin
  if AValue < 16 then
    AValue := 16;

  if FItemHeight <> AValue then
  begin
    FItemHeight := AValue;
    UpdateLayout;
  end;
end;

procedure TAccordion.SetMode(AValue: TAccordionMode);
begin
  if FMode <> AValue then
  begin
    FMode := AValue;

    { 단일 모드로 전환 시 첫 펼친 패널만 남기고 모두 접는다. }
    if FMode = amSingle then
    begin
      var LSeen := False;
      for var I := 0 to FPanels.Count - 1 do
      begin
        if FPanels[I].FExpanded then
        begin
          if LSeen then
            FPanels[I].FExpanded := False
          else
            LSeen := True;
        end;
      end;
    end;

    UpdateLayout;
  end;
end;

procedure TAccordion.SetShowDivider(AValue: Boolean);
begin
  if FShowDivider <> AValue then
  begin
    FShowDivider := AValue;
    Invalidate;
  end;
end;

procedure TAccordion.SetAnimateCollapse(AValue: Boolean);
begin
  FAnimateCollapse := AValue;
end;

procedure TAccordion.StartPanelAnim(APanel: TAccordionPanel);
var
  LStartProgress: Single;
begin
  { 다른 패널이 이미 트윈 중이면 그 상태를 즉시 확정(FExpanded 는 이미 최종값)한 뒤 전환한다. }
  if (FAnimPanel <> nil) and (FAnimPanel <> APanel) then
  begin
    FAnimPanel := nil;
    UpdateLayout;
  end;

  if FAnimPanel = APanel then
  begin
    LStartProgress := FAnimProgress;
  end
  else
  if APanel.FExpanded then
  begin
    LStartProgress := 0;
  end
  else
  begin
    LStartProgress := 1;
  end;

  FAnimPanel := APanel;
  FAnimProgress := LStartProgress;

  if APanel.FExpanded then
    FAnimTarget := 1
  else
    FAnimTarget := 0;

  { 애니 시작 프레임(0)을 즉시 반영 — 강제로 접힌 형제 패널(단일 모드) 등 구조 변경도
    첫 타이머 틱을 기다리지 않고 바로 레이아웃(FTop 캐시)에 반영된다. }
  UpdateLayout;

  { 전역 엔진이 굴린다 — 컨트롤마다 타이머를 두지 않는다. }
  TAnimate.Run(Self, 160, ekOutCubic,
    procedure(AEased: Single)
    begin
      FAnimProgress := LStartProgress + AEased * (FAnimTarget - LStartProgress);
      UpdateLayout;
    end,
    procedure
    begin
      { 최종 상태 확정 — 정확한 콘텐츠 높이/Visible/패널 Y 위치. }
      FAnimPanel := nil;
      UpdateLayout;
    end);
end;

procedure TAccordion.SetPanelExpanded(APanel: TAccordionPanel; AExpanded: Boolean);
begin
  if APanel.FExpanded = AExpanded then
  begin
    Exit;
  end;

  { 단일 모드에서 펼치면 나머지 패널을 모두 접고 접힘 이벤트를 발생시킨다.
    범위 제한(단일 콘텐츠 애니만 지원) — 강제로 접히는 다른 패널은 즉시 전환한다. }
  if AExpanded and (FMode = amSingle) then
  begin
    for var I := 0 to FPanels.Count - 1 do
    begin
      if (FPanels[I] <> APanel) and FPanels[I].FExpanded then
      begin
        FPanels[I].FExpanded := False;
        if FPanels[I] = FAnimPanel then
          FAnimPanel := nil;
        if Assigned(FOnCollapse) then
          FOnCollapse(Self, FPanels[I]);
      end;
    end;
  end;

  APanel.FExpanded := AExpanded;

  if CanAnimateCollapse then
  begin
    StartPanelAnim(APanel);
  end
  else
  begin
    UpdateLayout;
  end;

  if AExpanded then
  begin
    if Assigned(FOnExpand) then
      FOnExpand(Self, APanel);
  end
  else
  begin
    if Assigned(FOnCollapse) then
      FOnCollapse(Self, APanel);
  end;
end;

procedure TAccordion.UpdateLayout;
begin
  if FLayouting then
  begin
    Exit;
  end;

  FLayouting := True;
  try
    var LY := 0;
    for var I := 0 to FPanels.Count - 1 do
    begin
      var LPanel := FPanels[I];
      LPanel.FTop := LY;

      { 윈도우드 콘텐츠 섹션 배치 — 펼침 + ContentHeight>0 일 때만 표시.
        애니메이션 중인 패널은 FExpanded 가 이미 최종값으로 바뀌어 있어도(접히는 중) 트윈이
        끝날 때(OnDone)까지 보이게 유지한다. }
      if (LPanel.FExpanded or (LPanel = FAnimPanel)) and (LPanel.FContentHeight > 0) then
      begin
        var LContentTop := LY + FHeaderHeight + LPanel.FItems.Count * FItemHeight;
        LPanel.FContent.SetBounds(0, LContentTop, ClientWidth, LPanel.FContentHeight);
        LPanel.FContent.Visible := True;
      end
      else
      begin
        LPanel.FContent.Visible := False;
      end;

      LY := LY + PanelTotalHeight(LPanel);
    end;

    { 주의: 디자이너에서 패널이 아직 없을 때는 높이를 0 으로 줄이지 않는다 — 떨어뜨린 자리에서
      보이지 않게 되어 다시 고를 수가 없다. }
    if FAutoHeight and (Align <> alClient)
      and ((FPanels.Count > 0) or not (csDesigning in ComponentState)) then
      Height := LY;
  finally
    FLayouting := False;
  end;

  Invalidate;
end;

procedure TAccordion.ActivateSpot(APanel: Integer; AItem: Integer);
begin
  if (APanel < 0) or (APanel >= FPanels.Count) then
  begin
    Exit;
  end;

  var LPanel := FPanels[APanel];

  if AItem < 0 then
  begin
    { 헤더 — 펼침 토글 }
    SetPanelExpanded(LPanel, not LPanel.FExpanded);

    Exit;
  end;

  if AItem >= LPanel.FItems.Count then
  begin
    Exit;
  end;

  var LItem := LPanel.FItems[AItem];
  if LItem.Enabled and Assigned(FOnItemClick) then
  begin
    FOnItemClick(Self, LPanel, LItem);
  end;
end;

procedure TAccordion.DoEnter;
begin
  inherited;

  { 포커스를 받은 순간 커서가 보여야 한다 — 화살표를 눌러야 나타나면 Enter 가 무엇을
    할지 알 수 없다. }
  if (FocusOrdinalOf(FFocusPanel, FFocusItem) < 0) and (FPanels.Count > 0) then
  begin
    FFocusPanel := 0;
    FFocusItem := -1;
  end;
end;

function TAccordion.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TAccordion.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if not Enabled or (FPanels.Count = 0) then
  begin
    Exit;
  end;

  if (AKey = VK_RETURN) or (AKey = VK_SPACE) then
  begin
    ActivateSpot(FFocusPanel, FFocusItem);
    AKey := 0;

    Exit;
  end;

  var LDelta: Integer;
  if AKey = VK_UP then
  begin
    LDelta := -1;
  end
  else
  if AKey = VK_DOWN then
  begin
    LDelta := 1;
  end
  else
  begin
    Exit;
  end;

  var LCount := FocusSpotCount;
  if LCount = 0 then
  begin
    Exit;
  end;

  { 커서가 아직 없거나(-1) 접힘으로 사라진 자리면 진행 방향의 첫 자리에서 출발한다. }
  var LOrd := FocusOrdinalOf(FFocusPanel, FFocusItem);
  if LOrd < 0 then
  begin
    LOrd := -LDelta;
  end;

  FocusSpotAt((LOrd + LDelta + LCount) mod LCount, FFocusPanel, FFocusItem);
  Invalidate;
  AKey := 0;
end;

procedure TAccordion.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
var
  LPanelIdx: Integer;
  LItemIdx: Integer;
begin
  if AButton = mbLeft then
  begin
    HitTest(AY, LPanelIdx, LItemIdx);

    if LPanelIdx >= 0 then
    begin
      { 마우스로 만진 자리가 곧 키보드 커서 — 이어서 화살표를 눌렀을 때 엉뚱한 데서
        출발하지 않는다. }
      FFocusPanel := LPanelIdx;
      FFocusItem := LItemIdx;
      ActivateSpot(LPanelIdx, LItemIdx);
    end;
  end;

  inherited;
end;

procedure TAccordion.MouseMove(AShift: TShiftState; AX, AY: Integer);
var
  LPanelIdx: Integer;
  LItemIdx: Integer;
begin
  HitTest(AY, LPanelIdx, LItemIdx);

  if (LPanelIdx <> FHoverPanel) or (LItemIdx <> FHoverItem) then
  begin
    FHoverPanel := LPanelIdx;
    FHoverItem := LItemIdx;
    ChangeHotPart(ItemPartId(LPanelIdx, LItemIdx));
    Invalidate;
  end;

  inherited;
end;

procedure TAccordion.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LDelta: Integer;
begin
  LDelta := IfThen(IsDarkTheme, 1, -1);


  { 컨테이너 배경 — base DrawContainerFrame 호출 }
  DrawContainerFrame(D2D);

  { 내부 논리 상수를 현재 PPI 로 at-use 스케일 }
  var LPadH     := MulDiv(CPadH, CurrentPPI, 96);
  var LIconSize := MulDiv(CIconSize, CurrentPPI, 96);
  var LIconGap  := MulDiv(CIconGap, CurrentPPI, 96);

  { 구분선 — 상태 없이 고정이라 패널 루프 밖에서 1회만 해석해 재사용
    (TContentPanel::separator 와 같은 개념 재사용). }
  var LSepStyle := ResolvedPartStyle('separator', ssNormal);
  var LSepColor: TColor;
  ResolveStyleColor(LSepStyle.BorderColor, Theme('border'), LSepColor);

  for var I := 0 to FPanels.Count - 1 do
  begin
    var LPanel := FPanels[I];
    var LHeaderTop := LPanel.FTop;

    { ---- 헤더 ---- }
    var LHeaderRect := Rect(0, LHeaderTop, ClientWidth, LHeaderTop + FHeaderHeight);

    { 헤더 배경 — 호버 시 밝기 조정(미지정 시 기존 리터럴 = 회귀 0) }
    var LHeaderState := ssNormal;
    if (I = FHoverPanel) and (FHoverItem < 0) then
    begin
      LHeaderState := ssHover;
    end;

    var LHeaderStyle := ResolvedPartStyle('header', LHeaderState);
    var LHeaderBgDefault := Theme('bg.secondary');
    if LHeaderState = ssHover then
    begin
      LHeaderBgDefault := LHeaderBgDefault.AdjustBrightness(10 * LDelta);
    end;

    var LHeaderBg: TColor;
    ResolveStyleColor(LHeaderStyle.Bg, LHeaderBgDefault, LHeaderBg);
    D2D.FillRect(LHeaderRect, LHeaderBg);

    { 헤더 공통 부분(아이콘+제목+화살표) — DrawSectionHeader 위임.
      굵은 제목을 위해 폰트를 Bold로 설정하고 호출 후 원래대로 복원. }
    D2D.SetFont(Font.Name, Font.Size, True);
    DrawSectionHeader(D2D, LHeaderRect, LPanel.FTitle, LPanel.FIconName,
      not LPanel.FExpanded, CurrentPPI);
    D2D.SetFont(Font.Name, Font.Size);

    { 키보드 커서 — 마우스 호버("가리키는 중")와 뜻이 다르다. 여기는 "Enter 를 누르면
      이것이 펼쳐진다" 이므로 Focused 일 때만 그린다.
      색은 DrawSectionHeader 가 제목에 쓰는 것과 같은 토큰이다. }
    if Focused and Enabled and (I = FFocusPanel) and (FFocusItem < 0) then
    begin
      var LPad := MulDiv(2, CurrentPPI, 96);
      D2D.DrawFocusRect(Rect(LHeaderRect.Left + LPad, LHeaderRect.Top + LPad,
        LHeaderRect.Right - LPad, LHeaderRect.Bottom - LPad), Theme('text'), 0.55);
    end;

    { 헤더 하단 구분선 }
    if FShowDivider then
      D2D.DrawHLine(0, ClientWidth, LHeaderTop + FHeaderHeight, LSepColor, 0.4);

    { ---- 아이템 ----
      애니메이션 중인 패널은 FExpanded 가 이미 최종값이어도(접히는 중) 트윈이 끝날 때까지
      그린다 — 윈도우드 콘텐츠 섹션(FContent) 가시성 처리(UpdateLayout)와 동일한 게이트. }
    if (LPanel.FExpanded or (LPanel = FAnimPanel)) and (LPanel.FItems.Count > 0) then
    begin
      var LItemsTop := LHeaderTop + FHeaderHeight;

      for var J := 0 to LPanel.FItems.Count - 1 do
      begin
        var LItem := LPanel.FItems[J];
        var LItemTop := LItemsTop + J * FItemHeight;
        var LItemRect := Rect(0, LItemTop, ClientWidth, LItemTop + FItemHeight);

        { 배경/글자 — 호버·비활성 상태별 파트(::item) 오버레이(미지정 시 기존 리터럴 = 회귀 0) }
        var LItemState := ssNormal;
        if not LItem.Enabled then
        begin
          LItemState := ssDisabled;
        end
        else
        if (I = FHoverPanel) and (J = FHoverItem) then
        begin
          LItemState := ssHover;
        end;

        var LItemStyle := ResolvedPartStyle('item', LItemState);

        { hover 배경은 진행률만큼 밝아졌다 돌아온다 — "지금 hover 인가"로 보면 마우스가
          이미 빠져나간 항목을 그릴 수 없어 빠지는 전환이 사라진다. }
        var LItemHoverT: Single := 0;
        if LItem.Enabled then
        begin
          LItemHoverT := PartHoverAlpha(ItemPartId(I, J));
        end;

        var LItemBgDefault := Theme('bg').AdjustBrightness(Round(12 * LDelta * LItemHoverT));

        var LItemBg: TColor;
        ResolveStyleColor(LItemStyle.Bg, LItemBgDefault, LItemBg);
        D2D.FillRect(LItemRect, LItemBg);

        var LFgDefault := Theme('text');
        if not LItem.Enabled then
        begin
          LFgDefault := Theme('text.secondary');
        end;

        var LFg: TColor;
        ResolveStyleColor(LItemStyle.Fg, LFgDefault, LFg);

        var LItemTextX := LPadH + FItemIndent;

        { 아이템 아이콘 — Images/ImageIndex 우선, 미지정 시 IconName(레지스트리) }
        var LIcon := ItemIcon(FImagesLink.Images, LItem.ImageIndex, LItem.IconName);
        if LIcon <> nil then
        begin
          LIcon.DrawState(D2D, LItemTextX, LItemTop + (FItemHeight - LIconSize) div 2,
            LIconSize, LFg, LItem.Enabled);
          Inc(LItemTextX, LIconSize + LIconGap);
        end;

        D2D.DrawTextRect(Rect(LItemTextX, LItemTop, ClientWidth - LPadH, LItemTop + FItemHeight),
          LItem.Caption, taLeftJustify, LFg);

        if Focused and Enabled and (I = FFocusPanel) and (J = FFocusItem) then
        begin
          var LItemPad := MulDiv(2, CurrentPPI, 96);
          D2D.DrawFocusRect(Rect(LItemRect.Left + LItemPad, LItemRect.Top + LItemPad,
            LItemRect.Right - LItemPad, LItemRect.Bottom - LItemPad), LFg, 0.55);
        end;
      end;

      { 콘텐츠 영역 상단 구분선 }
      if FShowDivider and (LPanel.FContentHeight > 0) then
      begin
        var LContentTop := LItemsTop + LPanel.FItems.Count * FItemHeight;
        D2D.DrawHLine(LPadH, ClientWidth - LPadH, LContentTop, LSepColor, 0.3);
      end;
    end;
  end;
end;

procedure TAccordion.Resize;
begin
  inherited;

  { 너비 변경 등으로 섹션 폭/배치 갱신. 자체 Height 설정(AutoHeight)은 FLayouting으로 재진입 방지. }
  if not FLayouting then
    UpdateLayout;
end;

procedure TAccordion.ThemeChanged;
begin
  GiveColor(Theme('bg'));

  inherited;
end;

{$ENDREGION}

end.
