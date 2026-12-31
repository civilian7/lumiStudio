/// <summary>
///   Accordion control. Stacks vertically panels that collapse and expand by their headers.
/// </summary>
/// <remarks>
/// Each panel can hold content in two ways.
///  - Items: list of data items based on strings/icons (the accordion renders and handles clicks itself)
///  - Content: a windowed container (TAccordionSection) in which arbitrary VCL controls are placed by Parent
/// The expand mode switches at run time between amSingle (one at a time) and amMultiple.
/// With AutoHeight=True the control height is adjusted to fit all panel heights,
/// so if scrolling is needed, put it in a TScrollBox or similar.
/// Based on TCustomContainer: standardizes border/radius/ChangeScale DPI.
/// TAccordionSection: based on TContainerSection (shares BgColor/FallbackBg).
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
  ///   One panel definition authored at design time: an item of <see cref="TAccordion.PanelDefs"/>. If there are
  ///   definitions, the accordion creates the panels from them.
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
    /// <summary>Header title.</summary>
    property Title: string read FTitle write SetTitle;
    /// <summary>Header icon (platform icon name).</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>Whether it starts expanded.</summary>
    property Expanded: Boolean read FExpanded write SetExpanded default False;
    /// <summary>Body height (0 = by the number of items).</summary>
    property ContentHeight: Integer read FContentHeight write SetContentHeight default 0;
    /// <summary>Body items: one per line (text).</summary>
    property Items: TStrings read FItems write SetItems;
  end;

  /// <summary>Panel definition list: when changed, the accordion recreates the panels.</summary>
  TAccordionPanelDefs = class(TOwnedCollection)
  protected
    procedure Update(AItem: TCollectionItem); override;
  public
    /// <summary>Adds an empty panel definition at the end and returns it. The accordion recreates the panels.</summary>
    function Add: TAccordionPanelDef;
  end;

  /// <summary>
  ///   Accordion expand mode
  /// </summary>
  TAccordionMode = (
    amSingle,
    amMultiple
  );

  /// <summary>
  ///   Data item displayed in an accordion panel.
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
    ///   Display text
    /// </summary>
    property Caption: string read FCaption write FCaption;
    /// <summary>
    ///   Whether enabled. If False, shown dimmed and clicks are ignored.
    /// </summary>
    property Enabled: Boolean read FEnabled write FEnabled;
    /// <summary>
    ///   SVG icon name (no icon if empty). A valid ImageIndex takes precedence.
    /// </summary>
    property IconName: string read FIconName write FIconName;
    /// <summary>Icon index in TAccordion.Images. -1 (default) uses IconName.</summary>
    property ImageIndex: Integer read FImageIndex write FImageIndex;
    /// <summary>
    ///   User-defined tag
    /// </summary>
    property Tag: Integer read FTag write FTag;
  end;

  /// <summary>
  ///   Windowed container hosting arbitrary child controls in a panel body.
  ///   Based on TContainerSection: shares BgColor/FallbackBg/Paint.
  /// </summary>
  TAccordionSection = class(TContainerSection)
  private
    { Back reference to the owning panel (not owned, meant as weak): assigned directly in TAccordionPanel.Create within
      the same unit. UIAName/UIAExpanded/UIAExpandSelf use it to query and toggle the actual panel title and expanded
      state. }
    FPanel: TAccordionPanel;
  protected
    /// <summary>
    ///   Fallback color to return when BgColor is clNone. Follows the accordion theme bg.
    /// </summary>
    function  FallbackBg: TColor; override;

    // IAccessibleControl override: exposes the panel header title as Name and the expanded state as ExpandCollapse.
    // Inline expand/collapse by header click is not modal, so toggling directly on the UI thread is safe.
    function  UIAName: string; override;
    function  UIAPatterns: TUIAPatterns; override;
    function  UIAExpanded: Boolean; override;
    procedure UIAExpandSelf(const AExpand: Boolean); override;
  public
    property BgColor;
  end;

  /// <summary>
  ///   Accordion panel. Header + item list + windowed content area.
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
    FTop: Integer; { Layout cache: header top Y }

    function  GetExpanded: Boolean;
    procedure SetContentHeight(AValue: Integer);
    procedure SetExpanded(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure SetTitle(const AValue: string);
  public
    constructor Create(AAccordion: TAccordion);
    destructor Destroy; override;

    /// <summary>
    ///   Adds a data item.
    /// </summary>
    /// <param name="ACaption">Display text</param>
    /// <param name="AIconName">SVG icon name (optional)</param>
    /// <returns>The added item</returns>
    function  AddItem(const ACaption: string; const AIconName: string = ''): TAccordionItem;

    /// <summary>
    ///   Removes all items of this panel.
    /// </summary>
    procedure ClearItems;

    /// <summary>
    ///   Windowed content section where arbitrary child controls can be placed.
    ///   ContentHeight must be set greater than 0 for it to show when expanded.
    /// </summary>
    property Content: TAccordionSection read FContent;
    /// <summary>
    ///   Content section height (pixels). 0 does not show the content area.
    /// </summary>
    property ContentHeight: Integer read FContentHeight write SetContentHeight;
    /// <summary>
    ///   Expanded state. Setting True in amSingle mode collapses the other panels.
    /// </summary>
    property Expanded: Boolean read GetExpanded write SetExpanded;
    /// <summary>
    ///   Header SVG icon name
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   Data item list
    /// </summary>
    property Items: TObjectList<TAccordionItem> read FItems;
    /// <summary>
    ///   User-defined tag
    /// </summary>
    property Tag: Integer read FTag write FTag;
    /// <summary>
    ///   Header title
    /// </summary>
    property Title: string read FTitle write SetTitle;
  end;

  /// <summary>
  ///   Panel expand/collapse event
  /// </summary>
  TAccordionPanelEvent = procedure(ASender: TObject; APanel: TAccordionPanel) of object;

  /// <summary>
  ///   Item click event
  /// </summary>
  TAccordionItemEvent = procedure(ASender: TObject; APanel: TAccordionPanel; AItem: TAccordionItem) of object;

  /// <summary>
  ///   Accordion control. Stacks panels vertically that collapse and expand.
  ///   Based on TCustomContainer, standardizing border/radius/DPI.
  ///   FHeaderHeight/FItemHeight/FItemIndent are stored as physical pixels,
  ///   initialized with MulDiv in Create and recalculated in ChangeScale.
  /// </summary>
  /// <remarks>
  ///   Warning: how it differs from <see cref="TContentPanel"/> (structure review R2-1): this one has several
  ///   sections stacked vertically and several can be open at the same time. A collapsible with one header
  ///   and one body is <c>TContentPanel</c>. Setting the accordion to "one open only" makes the screen look similar,
  ///   but that is just a special setting of one side, not overlapping functionality.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TAccordion = class(TCustomContainer)
  private
    FAnimateCollapse: Boolean;
    FAnimPanel: TAccordionPanel;   { Panel currently tweening (nil if none): non-owning reference }
    FAnimProgress: Single;
    FAnimTarget: Single;
    FAutoHeight: Boolean;
    FFocusItem: Integer;    { Item of the keyboard cursor. -1 means the cursor is on the header }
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
    /// <summary>Converts a (panel, item) cursor into its position in the vertical list. -1 if none.</summary>
    function  FocusOrdinalOf(APanel: Integer; AItem: Integer): Integer;
    /// <summary>Number of places the cursor can stand (headers + items of expanded panels).</summary>
    function  FocusSpotCount: Integer;
    /// <summary>Turns the AOrdinal-th place in the vertical list back into (panel, item).</summary>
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
    ///   Starts the content height tween animation for collapse↔expand of the given panel
    ///   (called only when CanAnimateCollapse=True). If another panel is already tweening, it is settled at once
    ///   first.
    /// </summary>
    procedure StartPanelAnim(APanel: TAccordionPanel);
  protected
    /// <summary>Creates panels from the panel definitions when streaming ends.</summary>
    procedure Loaded; override;
    /// <summary>Header at design time → its panel definition.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>Clicking a header at design time toggles expansion (the definition's Expanded: kept in the DFM).</summary>
    procedure DesignItemClick(AItem: TPersistent); override;
    /// <summary>Executes one cursor place: toggle expansion on a header, OnItemClick on an item.</summary>
    /// <param name="APanel">Panel index. Nothing happens if out of range.</param>
    /// <param name="AItem">Item index. -1 is the header.</param>
    /// <remarks>Kept in this one place so mouse click and keyboard Enter go through the same path: if the paths
    /// split, later only one side gets fixed.</remarks>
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
    /// <summary>Receives arrow keys directly. Warning: DLGC_WANTALLKEYS is not used: it would swallow Tab too
    /// and block tab navigation.</summary>
    function  WantKeyDlgCode: Word; override;
  public
    /// <summary>False: not a value entry field, so skipped when moving between fields with Enter.</summary>
    function TakesEntry: Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Adds a new panel.
    /// </summary>
    /// <param name="ATitle">Header title</param>
    /// <param name="AIconName">Header SVG icon name (optional)</param>
    /// <returns>The added panel</returns>
    function  AddPanel(const ATitle: string; const AIconName: string = ''): TAccordionPanel;

    /// <summary>
    ///   Removes all panels.
    /// </summary>
    procedure Clear;

    /// <summary>
    ///   Sets the expanded state of the given panel. Expanding in amSingle mode collapses the other panels
    ///   automatically. Raises the panel events (OnExpand/OnCollapse).
    /// </summary>
    /// <param name="APanel">Target panel</param>
    /// <param name="AExpanded">Whether expanded</param>
    procedure SetPanelExpanded(APanel: TAccordionPanel; AExpanded: Boolean);

    /// <summary>
    ///   Recalculates layout after panels are added or removed or the expanded state changes.
    ///   Normally called automatically, so there is no need to call it directly.
    /// </summary>
    procedure UpdateLayout;

    /// <summary>
    ///   Panel list
    /// </summary>
    property Panels: TObjectList<TAccordionPanel> read FPanels;
    /// <summary>
    ///   Recreates panels from the panel definitions: does nothing if there are none (panels added in code with
    ///   AddPanel stay).
    /// </summary>
    procedure RebuildFromDefs;
  published
    /// <summary>SVG image list used to draw item icons by ImageIndex. If empty, the item's IconName is used.</summary>
    property Images: TImageList read GetImages write SetImages;
    /// <summary>
    ///   Panels authored at design time (title, icon, expanded, items): if there are definitions, panels are created
    ///   from them. To build in code, leave empty and use AddPanel.
    /// </summary>
    property PanelDefs: TAccordionPanelDefs read FPanelDefs write SetPanelDefs stored IsPanelDefsStored;
    /// <summary>The header is owner-drawn, so it must be a tab stop to be expanded by keyboard: default True.</summary>
    property TabStop default True;
    /// <summary>
    ///   Whether to switch panel collapse/expand with a content height tween animation (default True).
    ///   Switches immediately if False, while loading (DFM streaming), or if the control has no handle yet.
    /// </summary>
    property AnimateCollapse: Boolean read FAnimateCollapse write SetAnimateCollapse default True;
    /// <summary>
    ///   If True, the control Height is adjusted automatically to fit all panel heights (default True).
    /// </summary>
    property AutoHeight: Boolean read FAutoHeight write SetAutoHeight default True;
    /// <summary>
    ///   Header height (default 36 at 96 DPI, minimum 24). Stored in physical pixels.
    /// </summary>
    property HeaderHeight: Integer read FHeaderHeight write SetHeaderHeight default PANEL_HEADER_HEIGHT;
    /// <summary>
    ///   Item height (default 28 at 96 DPI, minimum 16). Stored in physical pixels.
    /// </summary>
    property ItemHeight: Integer read FItemHeight write SetItemHeight default 28;
    /// <summary>
    ///   Item indent (default 24 at 96 DPI). Stored in physical pixels.
    /// </summary>
    property ItemIndent: Integer read FItemIndent write SetItemIndent default 24;
    /// <summary>
    ///   Expand mode (single/multiple)
    /// </summary>
    property Mode: TAccordionMode read FMode write SetMode default amSingle;
    /// <summary>
    ///   Whether to show header/content divider lines (default True)
    /// </summary>
    property ShowDivider: Boolean read FShowDivider write SetShowDivider default True;

    /// <summary>
    ///   Raised when a panel collapses
    /// </summary>
    property OnCollapse: TAccordionPanelEvent read FOnCollapse write FOnCollapse;
    /// <summary>
    ///   Raised when a panel expands
    /// </summary>
    property OnExpand: TAccordionPanelEvent read FOnExpand write FOnExpand;
    /// <summary>
    ///   Raised when an item is clicked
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
