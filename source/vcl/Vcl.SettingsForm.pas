/// <summary>Native settings framework: the rendering component.
///   Takes a TSettingsSchema (declarative) and an ISettingsStore (storage) and builds the left category navigation,
///   per-section scroll forms and field widgets automatically. The app supplies only schema, store and custom
///   renderers.
///   General purpose; to be moved to COMPONENT (FBControls) later.</summary>
unit Vcl.SettingsForm;

{$REGION 'uses'}
interface

uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.Generics.Collections,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Forms,
  Vcl.NavView,
  Vcl.SettingsModel,
  Vcl.UIAProvider,
  Vcl.ScrollBarRenderer;
{$ENDREGION}

type
  /// <summary>Custom D2D vertical scroll container. It uses no Win32 scroll bar, so wheel scrolling does not flicker
  ///   (the content panel is moved), and when content overflows a narrow themed scroll bar is always shown.
  ///   Put child controls on Content and call RecalcContent after placing them.</summary>
  TVScrollBox = class(TCustomControl, IAccessibleControl)
  strict private
    const
      { Warning: the thickness and minimum thumb height are decided by the renderer (TScrollBarRenderer.BarThickness).
        Fixing pixels here would lose DPI scaling and make it thinner than other controls at high
        resolution. }
      /// Distance moved by one wheel notch or one arrow (96DPI logical value).
      CScrollStep = 50;
  strict private
    FContent: TWinControl;
    FContentClip: TRect;
    FContentHeight: Integer;
    FDragOffset: Integer;
    FDragging: Boolean;
    FFillHeight: Boolean;
    FHotArrow: TScrollBarPart;
    FScrollPos: Integer;
    FThumbHot: Boolean;

    procedure CMFocusChanged(var AMsg: TCMFocusChanged); message CM_FOCUSCHANGED;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure CMMouseWheel(var AMsg: TCMMouseWheel); message CM_MOUSEWHEEL;
    function  HasOverflow: Boolean;
    function  MaxScroll: Integer;
    procedure ScrollToControl(ACtrl: TWinControl);
    procedure SetFillHeight(AValue: Boolean);
    procedure SetScrollPos(AValue: Integer);
    { The single point making the state passed to the renderer: drawing and hit testing see the same values. }
    function  ScrollBarState: TScrollBarState;
    function  ThumbRect: TRect;
    procedure UpdateContentBounds;
    procedure UpdateContentClip;
  protected
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;

    // IAccessibleControl: the scroll area inside the settings form (urPane). Children are exposed automatically as a
// windowed host.
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Call after adding children: recomputes content height and updates layout.</summary>
    procedure RecalcContent;
    /// <summary>Inner panel on which to place child controls.</summary>
    property Content: TWinControl read FContent;
    /// <summary>If True, ties the content panel's height to the visible height: it does not scroll.</summary>
    /// <remarks>Warning: for sections where a table with its own scroll fills the remaining height. If the outside
    ///   scrolled too, one could not tell which side a wheel notch would roll. Let children follow the size with
    ///   <c>Align</c>.</remarks>
    property FillHeight: Boolean read FFillHeight write SetFillHeight;
  end;

  /// <summary>Custom section builder: the app composes its own UI on AParent (the scroll box content).</summary>
  TSettingsCustomBuild = reference to procedure(AParent: TWinControl;
    const AStore: ISettingsStore);
  /// <summary>Custom section saving: called on Apply (optional).</summary>
  TSettingsCustomCollect = reference to procedure(const AStore: ISettingsStore);

  /// <summary>How a hand-drawn section uses vertical space.</summary>
  TSettingsCustomLayout = (
    /// <summary>The section scrolls when content overflows (default).</summary>
    sclScroll,
    /// <summary>Fills the section height without scrolling: the builder places children with <c>Align</c>.</summary>
    sclFill
  );

  /// <summary>A set of measurements used to lay out the body: values with density and DPI already
/// applied.</summary>
  /// <remarks>Warning: do not call <c>Sc()</c> again at each place using a value. If one line is <c>Sc(CMargin)</c>
  ///   and another <c>CMargin</c>, at high DPI the left edges of label and input cell misalign. Making them in
  ///   one place and passing them leaves no room for that split.</remarks>
  TSettingsMetrics = record
    Margin: Integer;
    RowGap: Integer;
    CtrlH: Integer;
    LabelGap: Integer;
    SwitchRow: Integer;
    SwitchH: Integer;
    RadioItem: Integer;
    RadioPad: Integer;
  end;

  /// <summary>Horizontal position of one body row: label left edge, value cell start, right end.</summary>
  /// <remarks>Warning: schema items and hand-drawn cells (<see cref="TSettingsForm.RegisterCustom"/>) all use
  ///   only this. If each cell computed its margins separately, the right end of tabs in the same window would
  ///   split three ways (items in groups, items outside groups, hand-drawn cells).</remarks>
  TSettingsColumns = record
    /// <summary>Left edge of labels and full-width cells.</summary>
    Left: Integer;
    /// <summary>Width from the left edge to the right end.</summary>
    Width: Integer;
    /// <summary>Label width of a one-line item (label + value).</summary>
    LabelWidth: Integer;
    /// <summary>Left edge of a one-line item's value cell.</summary>
    ValueLeft: Integer;
    /// <summary>Right end: value cells, switches, full-width cells and row-end buttons all touch this line.</summary>
    function  Right: Integer;
    /// <summary>Width of the value cell (<c>Right - ValueLeft</c>).</summary>
    function  ValueWidth: Integer;
  end;

  /// <summary>Layout style of the settings window.</summary>
  /// <remarks>
  ///   Warning: the default is <c>slClassic</c>. Five apps share this window, so making the new layout the
  ///   default would change the screens of apps that never asked for it. Whoever wants it turns it on.
  /// </remarks>
  TSettingsLayout = (
    /// <summary>Shows group headers in the left list.</summary>
    slClassic,
    /// <summary>Shows the left list as one level, with no group headers.</summary>
    /// <remarks>
    ///   Warning: the body is the same in both layouts (one column). A two column grid is not used: leaving
    ///   descriptions in the body makes a column narrow and descriptions wrap to three or four lines, and widening
    ///   the window to avoid it makes the settings window as big as a document window.
    /// </remarks>
    slFlat
  );

  /// <summary>
  ///   Implemented by a frame that becomes one category of the settings window (<c>TSettingsForm.AddCategory</c>).
  ///   <c>LoadSettings</c> is called when the frame is first shown, and <c>SaveSettings</c> on "OK" (not on
  ///   "Cancel").
  /// </summary>
  /// <remarks>A category never opened is not created, so neither is called.</remarks>
  ISettingsPage = interface
    ['{B2D51C7E-4A0F-4E39-8C6D-5F1A93E0D7B4}']
    procedure LoadSettings;
    procedure SaveSettings;
  end;

  /// <summary>Optional: asked before saving on "OK". If False, that category is shown and the window is not
/// closed.</summary>
  /// <remarks>Telling what is wrong (message, focus) is up to the frame.</remarks>
  ISettingsPageValidation = interface
    ['{7E94A3C1-0B5D-4F82-A6E7-1C3D58F2B9A0}']
    function ValidateSettings: Boolean;
  end;

  /// <summary>Optional: called on the visible category when the "Defaults" button
/// (<c>TSettingsForm.DefaultsButton</c>) is pressed.</summary>
  ISettingsPageDefaults = interface
    ['{3C6F8E25-D1A4-4B7C-9E02-8A5B4D7F1C36}']
    procedure ResetToDefaults;
  end;

  /// <summary>Shows setting items by section according to the schema, and writes entered values to the store on
/// OK.</summary>
  TSettingsForm = class(TReadyDialog)
  private
    type
      TBound = record
        Field: TSettingField;
        Ctrl: TComponent;
      end;

      TCategory = record
        Kind: string;                    // the section's CustomRender value
        FrameClass: TCustomFrameClass;
        Frame: TCustomFrame;             // created when first shown
      end;
  private
    FApplied: Boolean;
    FBound: TList<TBound>;
    FCategories: TList<TCategory>;
    FCurrent: Integer;
    FDefaultsButton: Boolean;
    FCustomBuild: TDictionary<string, TSettingsCustomBuild>;
    FCustomCollect: TDictionary<string, TSettingsCustomCollect>;
    FCustomLayout: TDictionary<string, TSettingsCustomLayout>;
    FHosts: TArray<TWinControl>;
    FLayout: TSettingsLayout;
    FNav: TNavView;
    FSchema: TSettingsSchema;
    FStore: ISettingsStore;

    FOnApplied: TProc;
    procedure BuildFooter(AParent: TWinControl);
    procedure BuildNav(AParent: TWinControl);
    procedure BuildSections(AParent: TWinControl);
    function  CategoryOf(AIndex: Integer): Integer;
    procedure DoCancelClick(ASender: TObject);
    procedure DoDefaultsClick(ASender: TObject);
    procedure DoNavSelect(ASender: TObject; AItem: TNavItem);
    procedure DoOkClick(ASender: TObject);
    function  GetCtrlValue(const AField: TSettingField; ACtrl: TComponent): string;
    /// <summary>Makes the navigation item key for a section index (Id first, else the ordinal).</summary>
    function  NavKeyOf(AIndex: Integer): string;
    procedure RenderField(AParent: TWinControl; const AField: TSettingField; var AY: Integer);
    /// <summary>Builds the body of one section: groups are wrapped in dotted boxes.</summary>
    /// <param name="AParent">Content panel of the scroll box.</param>
    /// <param name="AFields">Items of the section (group headers mixed in).</param>
    /// <remarks>
    ///   Warning: put them <u>inside</u> the box, do not lay it behind. Leaving items on the panel and drawing
    ///   only a rectangle behind would make box and items strangers, needing heights matched by hand and
    ///   misaligning whenever density changes. As children, the box uses its own inner padding and items are placed
    ///   relative to the box width.
    ///   Warning: items not in a group (before a header) are placed directly on the panel: screens of apps not using
    ///   groups do not change.
    /// </remarks>
    procedure RenderFields(AParent: TWinControl; const AFields: TArray<TSettingField>);
    procedure SaveAll;
    procedure SetCtrlValue(const AField: TSettingField; ACtrl: TComponent; const AValue: string);
    procedure SetLayout(AValue: TSettingsLayout);
    procedure ShowSection(AIndex: Integer);
  protected
    procedure DoStartUp; override;
  public
    /// <summary>Measurements used for the current layout: values with density and DPI applied.</summary>
    /// <remarks>Warning: density is resolved with <c>ResolveDensity</c>; reading <c>Density</c> as is, at
    ///   <c>cdDefault</c> (the default value), would ignore the global setting and always draw as normal.
    ///   Warning: why it is public: hand-drawn cells made with <see cref="RegisterCustom"/> must use
    ///   the same measurements as cells drawn by the schema. If hidden, the app writes its own constants, and
    ///   at that moment two styles appear in one window (radio group heights differ per cell).</remarks>
    function  Metrics: TSettingsMetrics;

    /// <summary>Returns the horizontal position for body cells: the reference every tab aligns to on the same vertical
/// line.</summary>
    /// <param name="AParent">Parent to hold the cell: the section's content panel (which the <c>RegisterCustom</c>
    ///   builder receives) or a schema group box.</param>
    /// <returns>Left edge, width, label width and value cell start with density and DPI applied.</returns>
    /// <remarks>
    ///   The right margin equals the left: measured from the section box's outer edge. The content panel is
    ///   narrower by the scroll bar band, so that band (<c>TScrollBarRenderer.BarThickness</c>) goes into the
    ///   margin. A group box is already placed in this position, so inside it the box width is used as is.
    /// </remarks>
    function  ContentColumns(AParent: TWinControl): TSettingsColumns;

    /// <summary>Connects the schema and store and initializes the window size and title. The screen is composed in <see
/// cref="Execute"/>.</summary>
    constructor CreateForm(const ASchema: TSettingsSchema; const AStore: ISettingsStore); reintroduce;
    destructor Destroy; override;

    /// <summary>Registers a custom section renderer (by CustomRender key).</summary>
    /// <param name="AKind">The schema's <c>CustomRender</c> key.</param>
    /// <param name="ABuild">Builder of the section; receives the section's content panel.</param>
    /// <param name="ACollect">Callback collecting values on "OK" (optional). Not called on "Cancel".</param>
    /// <param name="ALayout">How vertical space is used. With <c>sclFill</c> the section does not scroll and the
    ///   content panel is always as high as what is visible: use it when a table with its own scroll fills the
    ///   remaining height.</param>
    procedure RegisterCustom(const AKind: string;
      const ABuild: TSettingsCustomBuild;
      const ACollect: TSettingsCustomCollect = nil;
      ALayout: TSettingsCustomLayout = sclScroll);

    /// <summary>Attaches a tooltip to an item: hovering shows the title (bold) and description.</summary>
    /// <param name="AControl">Control to get the tooltip. <c>ShowHint</c> is turned on too. A child control whose
    ///   own hint is empty inherits this tooltip (VCL walks up to the parent).</param>
    /// <param name="ATitle">First line of the tooltip, usually the item name. Markup is stripped.</param>
    /// <param name="AText">Description. An empty string removes the tooltip. Markup such as <c>&lt;b&gt;</c> is
    ///   stripped (the tooltip string is built by <c>HintText</c>, which escapes the text).</param>
    /// <remarks>
    ///   Warning: schema items get it automatically through <c>TSettingField.Hint</c>; this exists so that
    ///   hand-drawn sections (<see cref="RegisterCustom"/>) can attach the same kind of tooltip.
    ///   Warning: do not put a separate description label below the item: with a description on every item, the
    ///   names one wants to choose get buried. Put only warnings that must not be missed on the spot.
    /// </remarks>
    procedure SetItemHint(AControl: TControl; const ATitle, AText: string);

    /// <summary>Adds one frame as a category: choosing it in the left list shows the frame on the right.</summary>
    /// <param name="ACaption">Name shown in the list</param>
    /// <param name="AFrameClass">Class of a frame designed in .form</param>
    /// <param name="AGroup">Group header in the list (optional)</param>
    /// <param name="AIconName">Icon of the list item (optional)</param>
    /// <remarks>
    ///   Call it inside <c>ASetup</c> of <c>Execute</c>. It can be mixed with schema sections in one window, and
    ///   categories are placed after the schema in the order added. The frame is created when first chosen; its width
    ///   follows the window and its height stays as designed (scrolls if it overflows). Loading and collecting values
    ///   is done by the frame implementing <see cref="ISettingsPage"/>.
    /// </remarks>
    procedure AddCategory(const ACaption: string; AFrameClass: TCustomFrameClass;
      const AGroup: string = ''; const AIconName: string = ''); overload;
    /// <summary>Adds a category by a registered class name (<c>RegisterClass</c>).</summary>
    procedure AddCategory(const ACaption, AFrameClassName: string;
      const AGroup: string = ''; const AIconName: string = ''); overload;

    /// <summary>Shows modally. True = the user applied (OK/Apply).</summary>
    class function Execute(const ASchema: TSettingsSchema;
      const AStore: ISettingsStore; const AInitialSection: string = '';
      const ASetup: TProc<TSettingsForm> = nil): Boolean; overload; static;
    /// <summary>Shows a settings window made only of categories (frames), without a schema.</summary>
    /// <param name="ASetup">Fill here with <c>AddCategory</c>, and set <c>SetTitle</c>, <c>Width</c>, <c>Height</c>
    /// if needed.</param>
    class function Execute(const ASetup: TProc<TSettingsForm>): Boolean; overload; static;

    /// <summary>If True, puts a "Defaults" button on the left of the footer (set inside <c>ASetup</c>). Default
/// False.</summary>
    /// <remarks>Pressing it calls <see cref="ISettingsPageDefaults"/> on the frame of the visible
    /// category.</remarks>
    property DefaultsButton: Boolean read FDefaultsButton write FDefaultsButton default False;

    /// <summary>Layout style. Default <c>slClassic</c>.</summary>
    /// <remarks>
    ///   Warning: give it inside <c>ASetup</c> of <c>Execute</c>. That callback is called before
    ///   <c>BuildNav</c>, so the value set there is used to build the list. Changing it after building does nothing
    ///   (nothing is rebuilt).
    /// </remarks>
    property Layout: TSettingsLayout read FLayout write SetLayout default slClassic;

    /// <summary>Called right after saving by Apply/OK (for persisting and live application).</summary>
    property OnApplied: TProc read FOnApplied write FOnApplied;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Winapi.Windows,
  Vcl.WinForms,
  Vcl.ColorButton,
  Vcl.ComboBox,
  Vcl.Labels,
  Vcl.ButtonEdit,   { TDirectoryEdit — skFolder }
  Vcl.Edit,
  Vcl.Buttons,
  Vcl.CheckControls,
  Vcl.GroupTitleRenderer,   { gtsDivider — 캡션 + 상단선만 }
  Vcl.DialogFooter,
  Vcl.HtmlText,        { HtmlTextHasMarkup · HtmlTextToPlain — 안내문의 <b> 를 살린다 }
  Vcl.HintWindow,      { HintText — 항목 툴팁(제목 + 설명) }
  Vcl.Items,
  Vcl.KeyCaptureEdit,
  System.Lang,
  Vcl.Panel,
  Vcl.Samples.Spin,
  Vcl.Style,
  Vcl.WinXCtrls,
  Vcl.Themes,
  Vcl.Color,
  Vcl.ControlEvents;
{$ENDREGION}

const
  CNavWidth = 195;
  CFooterH = 50;
  CMargin = 28;
  CRowGap = 14;
  CCtrlH = 26;
  CRadioMax = 5;     { 선택 옵션이 이하면 콤보 대신 라디오 그룹 (UI 가이드 §2) }

  { 창 크기(96DPI 논리값). }
  CFormW = 640;
  CFormH = 600;

  { 묶음 머리 — 위 여백과 줄 높이. }
  CGroupTopGap = 18;
  CGroupTextH = 20;

  {
    주의: <b>본문의 여백·높이는 밀도마다 다르다.</b> 위의 상수 하나로만 두면
      <c>Density := cdCompact</c> 를 줘도 <b>아래 단추만</b> 작아지고 항목 간격은 그대로다
      (<c>BuildFooter</c> 의 설명과 같은 함정).
    주의: 차례는 <c>TDensity</c> 의 선언 순서다 — default · compact · normal · relaxed.
      <c>cdDefault</c> 는 <c>ResolveDensity</c> 가 전역 기본으로 풀어 주므로 이 자리에
      오지 않지만, 배열에 구멍을 남기지 않으려고 normal 과 같은 값을 적어 둔다.
    주의: 위의 <c>CMargin</c>·<c>CRowGap</c>·<c>CCtrlH</c> 는 normal 열과 <b>같은 값</b>이고,
      내비·푸터처럼 밀도를 타지 않는 자리가 계속 쓴다.
  }
  CMarginOf:    array[TDensity] of Integer = (28, 20, 28, 34);
  CRowGapOf:    array[TDensity] of Integer = (14,  8, 14, 20);
  CCtrlHOf:     array[TDensity] of Integer = (26, 22, 26, 32);
  { 라벨 한 줄이 차지하는 높이 — <b>라벨 다음 컨트롤까지의 간격</b>이다.
    주의: <b>라벨 자체가 <c>Sc(16)</c> 높이라, 이 값이 그보다 작으면 컨트롤이 라벨을 파고든다.</b>
    15 면 <b>1px 겹쳐</b> 화면에서는 「라벨과 입력칸이 붙어 있다」로 보인다.
    16 에 숨 쉴 자리를 더한 값이라야 한다. }
  CLabelGapOf:  array[TDensity] of Integer = (22, 20, 22, 26);
  { 토글 한 줄 전체의 높이와 스위치 자체의 높이. }
  CSwitchRowOf: array[TDensity] of Integer = (30, 24, 30, 36);
  CSwitchHOf:   array[TDensity] of Integer = (22, 18, 22, 26);
  { 라디오 그룹 — 항목 한 줄의 높이와 상자의 위아래 여백.
    주의: <b>줄 높이를 글자 높이에 바짝 붙이지 않는다</b>. 22(글자 상자 16 + 6)면
    항목들이 서로 붙어 <b>한 덩어리</b>로 읽힌다 — 고르는 줄은 눈이 하나씩 짚어야 하므로 줄 사이에 숨 쉴 자리가 있어야 한다.
    주의: 상자 여백도 함께 올린다 — 줄만 벌리면 첫 항목과 캡션, 끝 항목과 아랫변이 도로 붙는다. }
  CRadioItemOf: array[TDensity] of Integer = (28, 23, 28, 32);
  CRadioPadOf:  array[TDensity] of Integer = (38, 30, 38, 44);

function HexToColor(const AHex: string): TColor;
begin
  var LH := AHex.Trim;
  if LH.StartsWith('#') then
    LH := LH.Substring(1);

  if Length(LH) <> 6 then
    Exit(clNone);

  var LR := StrToIntDef('$' + LH.Substring(0, 2), 0);
  var LG := StrToIntDef('$' + LH.Substring(2, 2), 0);
  var LB := StrToIntDef('$' + LH.Substring(4, 2), 0);

  Result := RGB(LR, LG, LB);
end;

/// <summary>색을 <c>#rrggbb</c> 글자로 — <see cref="HexToColor"/> 의 짝.</summary>
/// <remarks>주의: <b><c>skColor</c> 는 저장소에 <u>이 글자</u>로 오간다</b> — 읽기·쓰기 모두.
///   쓰기만 <c>IntToStr(TColor)</c> 로 하면 <b>같은 키를 두 언어로</b> 쓰게 된다 — 앱의 저장소는
///   어느 한쪽만 이해하므로, 골라 놓은 색이 다음에 열면 기본값으로 돌아간다.</remarks>
{ Step 의 소수 자리 수(0.1 → 1, 0.25 → 2, 1 → 0). 6자리까지. }
function StepDecimals(AStep: Double): Integer;
begin
  Result := 0;
  var LStep := Abs(AStep);
  while (Result < 6) and not SameValue(Frac(LStep * IntPower(10, Result)), 0, 1E-9) and
    not SameValue(Frac(LStep * IntPower(10, Result)), 1, 1E-9) do
  begin
    Inc(Result);
  end;
end;

function ColorToHex(AColor: TColor): string;
begin
  var LRgb := ColorToRGB(AColor);

  Result := Format('#%.2x%.2x%.2x', [GetRValue(LRgb), GetGValue(LRgb), GetBValue(LRgb)]);
end;

{ TVScrollBox }

constructor TVScrollBox.Create(AOwner: TComponent);
begin
  inherited;

  { csAcceptsControls → CreateParams 가 WS_EX_CONTROLPARENT 를 붙여 Tab 이 자식
    컨트롤(FContent 내부)로 재귀하도록 한다. 없으면 키보드 포커스가 막힌다. }
  ControlStyle := ControlStyle + [csOpaque, csAcceptsControls];

  var LPanel := TPanel.Create(Self);
  LPanel.Parent := Self;
  LPanel.BorderEdges := [];
  LPanel.DoubleBuffered := True;

  FContent := LPanel;
end;

function TVScrollBox.HasOverflow: Boolean;
begin
  Result := FContentHeight > ClientHeight;
end;

function TVScrollBox.MaxScroll: Integer;
begin
  Result := System.Math.Max(0, FContentHeight - ClientHeight);
end;

procedure TVScrollBox.SetScrollPos(AValue: Integer);
begin
  AValue := System.Math.Max(0, System.Math.Min(AValue, MaxScroll));
  if AValue = FScrollPos then
  begin
    Exit;
  end;

  FScrollPos := AValue;

  if not HandleAllocated then
  begin
    UpdateContentBounds;

    Exit;
  end;

  // 주의: 창을 옮기면 Windows 가 옛 비트를 새 자리로 복사해 두고, 자식(각자 D2D 로 그린다)이 다시 그릴 때까지
  //   그 복사본이 남아 스크롤하는 동안 잔상이 된다. 옮기는 동안 그리기를 막고, 옮긴 뒤 자식까지 지금 다시 그린다.
  SendMessage(Handle, WM_SETREDRAW, 0, 0);
  try
    UpdateContentBounds;
  finally
    SendMessage(Handle, WM_SETREDRAW, 1, 0);
  end;

  RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ALLCHILDREN or RDW_UPDATENOW);
end;

procedure TVScrollBox.UpdateContentBounds;
begin
  if FContent = nil then
  begin
    Exit;
  end;

  var LW := ClientWidth - TScrollBarRenderer.BarThickness(CurrentPPI);
  if LW < 0 then
  begin
    LW := 0;
  end;

  FContent.SetBounds(0, -FScrollPos, LW, System.Math.Max(FContentHeight, ClientHeight));
  UpdateContentClip;
end;

procedure TVScrollBox.UpdateContentClip;
begin
  if (FContent = nil) or (not FContent.HandleAllocated) then
  begin
    Exit;
  end;

  { 주의: FContent 는 자식 창이라 이 컨트롤 표면에 그린 것은 그 밑에 가려진다. 확장된 띠(호버·끌기)가
    내용 위에 겹쳐 보이려면 그 동안만 FContent 의 <b>창 영역</b>에서 띠 자리를 덜어 낸다.
    폭을 줄이면 자식이 다시 배치되지만(리플로우) 창 영역은 배치를 건드리지 않는다. }
  var LClip := TRect.Empty;
  if HasOverflow then
  begin
    var LActive := TScrollBarRenderer.ActiveBounds(ScrollBarState);
    if LActive.Left < FContent.Width then
    begin
      LClip := Rect(0, 0, LActive.Left, FContent.Height);
    end;
  end;

  if LClip = FContentClip then
  begin
    Exit;
  end;

  FContentClip := LClip;
  if LClip.IsEmpty then
  begin
    SetWindowRgn(FContent.Handle, 0, True);
  end
  else
  begin
    // 영역 핸들은 SetWindowRgn 이 넘겨받아 해제한다 — 여기서 지우지 않는다.
    SetWindowRgn(FContent.Handle, CreateRectRgn(LClip.Left, LClip.Top, LClip.Right, LClip.Bottom), True);
  end;
end;

procedure TVScrollBox.SetFillHeight(AValue: Boolean);
begin
  if FFillHeight = AValue then
  begin
    Exit;
  end;

  FFillHeight := AValue;
  FScrollPos := 0;

  RecalcContent;
end;

procedure TVScrollBox.RecalcContent;
begin
  if FFillHeight then
  begin
    FContentHeight := ClientHeight;
    FScrollPos := 0;

    UpdateContentBounds;
    Invalidate;

    Exit;
  end;

  var LMax := 0;
  for var I := 0 to FContent.ControlCount - 1 do
  begin
    var LBottom := FContent.Controls[I].Top + FContent.Controls[I].Height;
    if LBottom > LMax then
    begin
      LMax := LBottom;
    end;
  end;

  FContentHeight := LMax + Sc(CRowGap);
  if FScrollPos > MaxScroll then
  begin
    FScrollPos := MaxScroll;
  end;

  UpdateContentBounds;
  Invalidate;
end;

procedure TVScrollBox.Resize;
begin
  inherited;

  if FFillHeight then
  begin
    FContentHeight := ClientHeight;
  end;

  if FScrollPos > MaxScroll then
  begin
    FScrollPos := MaxScroll;
  end;

  UpdateContentBounds;
  Invalidate;
end;

function TVScrollBox.ScrollBarState: TScrollBarState;
begin
  Result := Default(TScrollBarState);

  Result.Orientation := sboVertical;
  Result.Bounds := Rect(ClientWidth - TScrollBarRenderer.BarThickness(CurrentPPI), 0,
    ClientWidth, ClientHeight);
  Result.ContentSize := FContentHeight;
  Result.ViewSize := ClientHeight;
  Result.Offset := FScrollPos;
  Result.PPI := CurrentPPI;
  Result.Expanded := FThumbHot or FDragging;
  Result.ThumbHot := FThumbHot;
  Result.Dragging := FDragging;
  Result.HotArrow := FHotArrow;
  Result.ShowArrows := True;
end;

function TVScrollBox.ThumbRect: TRect;
begin
  if not HasOverflow then
  begin
    Exit(Rect(0, 0, 0, 0));
  end;

  { 주의: 썸 사각형을 <b>직접 계산하지 않는다</b> — 렌더러가 그리는 자리와 맞히는 자리가
    어긋나면 "눌리는데 안 눌린다" 가 된다(이 저장소에 이미 기록된 함정). }
  Result := TScrollBarRenderer.ThumbRect(ScrollBarState);
end;

procedure TVScrollBox.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 콘텐츠 배경 box — 미지정 시 기존 Theme('bg') = 회귀 0. 스크롤 썸 렌더는 무변경. }
  var LStyle := ResolvedStyle(ssNormal);
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, STYLE_TRANSPARENT, LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end
  else
  begin
    D2D.Clear(Theme('bg'));
  end;

  { 주의: 스크롤바는 <b>공용 렌더러</b>가 그린다 — 평소 흐리게, 가리키면 밝아지며 화살표가 나온다.
    여기서 직접 칠하면 같은 앱 안에서 스크롤바 모양이 컨트롤마다 달라 보인다. }
  if HasOverflow then
  begin
    TScrollBarRenderer.Paint(D2D, ScrollBarState, Self, nil);
  end;
end;

function TVScrollBox.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  SetScrollPos(FScrollPos - MulDiv(AWheelDelta, Sc(CScrollStep), 120));
  Result := True;
end;

procedure TVScrollBox.CMMouseWheel(var AMsg: TCMMouseWheel);
begin
  SetScrollPos(FScrollPos - MulDiv(AMsg.WheelDelta, Sc(CScrollStep), 120));
  AMsg.Result := 1;
end;

procedure TVScrollBox.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (AButton <> mbLeft) or (not HasOverflow) or
     (not TScrollBarRenderer.ActiveBounds(ScrollBarState).Contains(Point(AX, AY))) then
  begin
    Exit;
  end;

  { 주의: 부위 판정은 렌더러에 맡긴다 — 확장 단계에서 그려지는 화살표를 직접 재면 그리는 자리와
    어긋나, 화살표를 눌러도 한 화면씩 넘어가던 것이 이 자리였다. }
  case TScrollBarRenderer.HitTest(ScrollBarState, AX, AY) of
    sbpThumb:
      begin
        FDragging := True;
        FDragOffset := AY - ThumbRect.Top;
      end;

    sbpArrowLess:
      begin
        SetScrollPos(FScrollPos - Sc(CScrollStep));
      end;

    sbpArrowMore:
      begin
        SetScrollPos(FScrollPos + Sc(CScrollStep));
      end;

    sbpTrackBefore:
      begin
        SetScrollPos(FScrollPos - ClientHeight);
      end;

    sbpTrackAfter:
      begin
        SetScrollPos(FScrollPos + ClientHeight);
      end;
  end;
end;

procedure TVScrollBox.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FDragging then
  begin
    { 주의: 위치 환산도 렌더러에 맡긴다 — 썸 크기 계산이 두 벌이면 끌 때 손과 썸이 어긋난다. }
    SetScrollPos(TScrollBarRenderer.OffsetFromThumbPos(ScrollBarState, AY - FDragOffset));
  end
  else
  begin
    // 주의: 맞히는 폭은 그리는 폭과 같아야 한다 — 확장된 동안은 넓어진 띠로 재야, 넓어진 쪽으로
    //   옮기는 순간 다시 접히지 않는다.
    var LHot := HasOverflow and TScrollBarRenderer.ActiveBounds(ScrollBarState).Contains(Point(AX, AY));
    var LHotArrow := sbpNone;
    if LHot then
    begin
      LHotArrow := TScrollBarRenderer.HitTest(ScrollBarState, AX, AY);
      if not (LHotArrow in [sbpArrowLess, sbpArrowMore]) then
      begin
        LHotArrow := sbpNone;
      end;
    end;

    if (LHot <> FThumbHot) or (LHotArrow <> FHotArrow) then
    begin
      FThumbHot := LHot;
      FHotArrow := LHotArrow;
      UpdateContentClip;
      Invalidate;
    end;
  end;
end;

procedure TVScrollBox.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  FDragging := False;
  UpdateContentClip;
  Invalidate;
end;

procedure TVScrollBox.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FThumbHot then
  begin
    FThumbHot := False;
    FHotArrow := sbpNone;
    UpdateContentClip;
    Invalidate;
  end;
end;

procedure TVScrollBox.CMFocusChanged(var AMsg: TCMFocusChanged);
begin
  inherited;

  ScrollToControl(AMsg.Sender);
end;

procedure TVScrollBox.ScrollToControl(ACtrl: TWinControl);
begin
  if (ACtrl = nil) or (FContent = nil) then
  begin
    Exit;
  end;

  { 포커스 컨트롤의 FContent 기준 누적 Top (라디오 그룹 내부 등 손주 포함) }
  var LCtrl: TControl := ACtrl;
  var LTop := 0;
  while (LCtrl <> nil) and (LCtrl <> FContent) do
  begin
    LTop := LTop + LCtrl.Top;
    LCtrl := LCtrl.Parent;
  end;

  if LCtrl <> FContent then
  begin
    Exit;
  end;

  var LH := ACtrl.Height;
  if LTop - FScrollPos < 0 then
  begin
    SetScrollPos(LTop - Sc(8));
  end
  else
  if LTop + LH - FScrollPos > ClientHeight then
  begin
    SetScrollPos(LTop + LH - ClientHeight + Sc(8));
  end;
end;

function TVScrollBox.UIARole: TUIARole;
begin
  Result := urPane;
end;

function TVScrollBox.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TVScrollBox.UIAValue: string;
begin
  Result := '';
end;

function TVScrollBox.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TVScrollBox.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TVScrollBox.UIAInvoke;
begin
  // 범용 스크롤 영역 — Invoke 패턴 미지원(no-op).
end;

function TVScrollBox.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TVScrollBox.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function TVScrollBox.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TVScrollBox.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원(no-op).
end;

function TVScrollBox.UIAElements: TUIAElements;
begin
  // 자식은 windowed host(FContent 패널)로 자동 노출되므로 내부 요소 목록은 비운다.
  Result := nil;
end;

procedure TVScrollBox.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TVScrollBox.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TVScrollBox.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TVScrollBox.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TVScrollBox.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TVScrollBox.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TVScrollBox.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TVScrollBox.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원(no-op).
end;

function TVScrollBox.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TVScrollBox.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원(no-op).
end;

{ TSettingsColumns }

function TSettingsColumns.Right: Integer;
begin
  Result := Left + Width;
end;

function TSettingsColumns.ValueWidth: Integer;
begin
  Result := Right - ValueLeft;
end;

{ TSettingsForm }

constructor TSettingsForm.CreateForm(const ASchema: TSettingsSchema; const AStore: ISettingsStore);
begin
  inherited CreateNew(nil);

  FSchema := ASchema;
  FStore := AStore;
  FBound := TList<TBound>.Create;
  FCategories := TList<TCategory>.Create;
  FCurrent := -1;
  FCustomBuild := TDictionary<string, TSettingsCustomBuild>.Create;
  FCustomCollect := TDictionary<string, TSettingsCustomCollect>.Create;
  FCustomLayout := TDictionary<string, TSettingsCustomLayout>.Create;

  { 주의: 96DPI 기준 논리값이다. <c>CreateNew</c> 가 이미 DPI 를 맞춰 두었으므로
    여기서 올려 주지 않으면 150% 화면에서 <b>창만 3분의 2</b>로 남아 내용이 잘린다. }
  Width := ScaleValue(CFormW);
  Height := ScaleValue(CFormH);
  { ContentPadding(기본 8)은 정렬 자식을 사방 인셋 → 좌측 8px 는 nav 가 가리고
    우측 8px 만 필드 뒤 빈 공간으로 보여 좌우 여백 비대칭이 된다. 0 으로 두어
    nav 를 좌측 가장자리에 flush(표준 설정창) + 콘텐츠 우측 여백을 좌측과 대칭화.
    본문의 가로 여백은 ContentColumns 가 전담한다. }
  ContentPadding := 0;
  // 주의: Position 을 정하지 않는다 — TDialog 가 poDesigned 로 두고 ShowModal 에서 주인 창 가운데로
  //   옮긴다. 여기서 poMainFormCenter 를 주면 핸들이 이미 있어 VCL 이 창을 다시 만들고,
  //   띄울 때 주인이 아니라 메인 폼 가운데로 되돌려 놓는다.
  SetTitle(SLangDef('settings.title', '환경설정'));
end;

destructor TSettingsForm.Destroy;
begin
  FCustomLayout.Free;
  FCustomCollect.Free;
  FCustomBuild.Free;
  FCategories.Free;
  FBound.Free;
  inherited;

end;

procedure TSettingsForm.SetLayout(AValue: TSettingsLayout);
begin
  if FLayout = AValue then
  begin
    Exit;
  end;

  { 주의: 크기는 건드리지 않는다 — 두 배치가 같은 폭을 쓴다(본문이 한 열로 같다). }
  FLayout := AValue;
end;

procedure TSettingsForm.RegisterCustom(const AKind: string; const ABuild: TSettingsCustomBuild;
  const ACollect: TSettingsCustomCollect; ALayout: TSettingsCustomLayout);
begin
  FCustomBuild.AddOrSetValue(AKind, ABuild);
  if Assigned(ACollect) then
    FCustomCollect.AddOrSetValue(AKind, ACollect);
  FCustomLayout.AddOrSetValue(AKind, ALayout);
end;

procedure TSettingsForm.SetItemHint(AControl: TControl; const ATitle, AText: string);
begin
  if not Assigned(AControl) then
  begin
    Exit;
  end;

  if AText = '' then
  begin
    AControl.Hint := '';

    Exit;
  end;

  AControl.Hint := HintText(HtmlTextToPlain(ATitle), HtmlTextToPlain(AText));
  AControl.ShowHint := True;
end;

procedure TSettingsForm.AddCategory(const ACaption: string; AFrameClass: TCustomFrameClass;
  const AGroup, AIconName: string);
begin
  var LCategory: TCategory;
  LCategory.Kind := Format('frame#%d', [FCategories.Count]);
  LCategory.FrameClass := AFrameClass;
  LCategory.Frame := nil;
  FCategories.Add(LCategory);

  var LSection := Default(TSettingsSection);
  LSection.Id := LCategory.Kind;
  LSection.Caption := ACaption;
  LSection.Group := AGroup;
  LSection.IconName := AIconName;
  LSection.CustomRender := LCategory.Kind;
  FSchema := FSchema + [LSection];
end;

procedure TSettingsForm.AddCategory(const ACaption, AFrameClassName: string; const AGroup, AIconName: string);
begin
  var LClass := GetClass(AFrameClassName);

  if (LClass = nil) or not LClass.InheritsFrom(TCustomFrame) then
  begin
    raise EClassNotFound.CreateFmt('TSettingsForm.AddCategory: %s is not a registered frame class', [AFrameClassName]);
  end;

  AddCategory(ACaption, TCustomFrameClass(LClass), AGroup, AIconName);
end;

function TSettingsForm.CategoryOf(AIndex: Integer): Integer;
begin
  Result := -1;

  if (AIndex < 0) or (AIndex > High(FSchema)) or (FSchema[AIndex].CustomRender = '') then
  begin
    Exit;
  end;

  for var I := 0 to FCategories.Count - 1 do
  begin
    if FCategories[I].Kind = FSchema[AIndex].CustomRender then
    begin
      Exit(I);
    end;
  end;
end;

class function TSettingsForm.Execute(const ASetup: TProc<TSettingsForm>): Boolean;
begin
  Result := Execute(nil, nil, '', ASetup);
end;

class function TSettingsForm.Execute(const ASchema: TSettingsSchema;
  const AStore: ISettingsStore; const AInitialSection: string;
  const ASetup: TProc<TSettingsForm>): Boolean;
begin
  var LForm := TSettingsForm.CreateForm(ASchema, AStore);
  try
    if Assigned(ASetup) then
      ASetup(LForm);

    LForm.BuildFooter(LForm.ContentPanel);
    LForm.BuildNav(LForm.ContentPanel);
    LForm.BuildSections(LForm.ContentPanel);

    { 초기 섹션 }
    var LIdx := 0;
    if AInitialSection <> '' then
      for var I := 0 to High(LForm.FSchema) do
        if SameText(LForm.FSchema[I].Id, AInitialSection) then
        begin
          LIdx := I;
          Break;
        end;
    LForm.ShowSection(LIdx);

    LForm.ShowModal;
    Result := LForm.FApplied;
  finally
    LForm.Free;
  end;
end;

procedure TSettingsForm.DoStartUp;
begin
  inherited;

  { 처음 포커스는 카테고리 목록에 — 푸터가 먼저 만들어져 그 첫 단추(「기본값」이 있으면 그것)가 포커스를
    받았고, 그러면 Enter 가 설정을 되돌렸다.
    주의: 창이 뜬 뒤에 건다. 뜨기 전의 ActiveControl := 은 SetFocus 라 아무 일도 하지 않는다. }
  if (FNav <> nil) and FNav.CanFocus then
  begin
    FNav.SetFocus;
  end;
end;

procedure TSettingsForm.BuildFooter(AParent: TWinControl);
begin
  {
    주의: <b>푸터를 손으로 짓지 않는다.</b> <c>TPanel</c> 에 단추 둘을 92×30 으로
      박으면 폭·높이·간격·세로 가운데·윗변 선이 <b>전부 상수</b>가 된다 —
      <c>Density := cdCompact</c> 를 줘도 <b>아무 일도 일어나지 않고</b>,
      번역이 길어져도 같은 자리에서 잘린다.
    주의: 자리·폭·밀도는 푸터가 정한다. 여기서는 <b>무엇이 일어나는지</b>만 적는다.
  }
  var LFooter := TDialogFooter.Create(Self, [dbOK, dbCancel]);
  LFooter.Parent := AParent;
  LFooter.Density := Density;

  { 주의: 여백을 직접 정한다. 맡겨 두면 푸터가 「본문이 놓인 자리」를 재는데, 이 창의 본문은 내비 오른쪽에서
    시작하므로 그 폭(내비 폭)을 좌우 여백으로 삼아 확인·취소가 창 가운데쯤에 섰다. }
  LFooter.SideMargin := 12;

  LFooter.BtnOK.Caption := SLangDef('btn.ok', '확인(&O)');
  LFooter.BtnCancel.Caption := SLangDef('btn.cancel', '취소(&C)');

  { 「기본값」은 왼쪽 끝에 — 확인·취소와 떨어뜨려 실수로 누르지 않게 }
  if FDefaultsButton then
  begin
    var LDefaults := TButton.Create(Self);
    LDefaults.Parent := LFooter;
    LDefaults.Caption := SLangDef('settings.defaults', '기본값');
    { 자리는 푸터가 정한다(더한 자식은 왼쪽 줄에 선다) }
    LDefaults.OnClick := DoDefaultsClick;
  end;

  LFooter.OnClick := MapEvent(LFooter,
    procedure(AButton: TDialogButton)
    begin
      if AButton = dbOK then
      begin
        DoOkClick(Self);
      end
      else
      begin
        DoCancelClick(Self);
      end;
    end);
end;

function TSettingsForm.NavKeyOf(AIndex: Integer): string;
begin
  { 주의: TNavView 는 항목을 <b>키</b>로 식별한다(TCategoryView 의 인덱스 방식과 다르다).
    섹션 Id 를 키로 쓰면 그룹 헤더가 섞여도 인덱스 보정 테이블이 필요 없다.
    Id 가 비어 있는 스키마도 있으므로 그때는 순번으로 대체한다. }
  Result := FSchema[AIndex].Id;
  if Result = '' then
  begin
    Result := Format('section%d', [AIndex]);
  end;
end;

procedure TSettingsForm.BuildNav(AParent: TWinControl);
begin
  var LNav := TNavView.Create(Self);
  LNav.Parent := AParent;
  LNav.Align := alLeft;
  // 주의: CreateNew 가 이미 폼을 현재 DPI 로 올린 뒤라 맨손 값은 물리 px 로 굳는다.
  LNav.Width := Sc(CNavWidth);
  { 설정 다이얼로그의 사이드바는 목록만 필요하다 — 헤더·검색은 끈다. }
  LNav.ShowHeader := False;
  LNav.ShowSearch := False;
  { 주의: 폭 조절 그립(기본 켜짐, 오른쪽 6px)을 끈다 — 켜져 있으면 스크롤바가 그 그립 안쪽에 놓여
    다른 화면보다 오른쪽 끝 간격이 6px 넓었다. 폭은 저장하지도 않으므로 끌어 바꿀 까닭이 없다. }
  LNav.Resizable := False;
  LNav.OnItemSelected := DoNavSelect;
  FNav := LNav;

  var LLastGroup := '';
  for var I := 0 to High(FSchema) do
  begin
    { 주의: <c>slCompact</c> 는 <b>그룹 머리를 내지 않는다</b> — 목록이 한 층이 된다.
      항목이 예닐곱이면 머리 없이도 한눈에 들어오고, 머리가 섞이면 <b>같은 목록이 두 층</b>으로
      보여 어디를 눌러야 하는지 한 번 더 짚게 된다. 대신 <b>차례 자체가 갈래를 말하도록</b>
      스키마가 순서를 정한다(제노그램: 문서 → 도표·화면 → 편집 → 출력 → 앱).
      주의: <c>Group</c> 값은 지우지 않는다 — 고전 배치가 그대로 쓴다. }
    if (FLayout = slClassic) and (FSchema[I].Group <> '')
      and (FSchema[I].Group <> LLastGroup) then
    begin
      LNav.AddGroup(FSchema[I].Group);
      LLastGroup := FSchema[I].Group;
    end;

    var LItem := LNav.AddItem(NavKeyOf(I), FSchema[I].Caption);
    LItem.IconName := FSchema[I].IconName;   { 비어 있으면 나브가 글자만 그린다 }
    LItem.Tag := I;
  end;

  LNav.Rebuild;
end;

procedure TSettingsForm.BuildSections(AParent: TWinControl);
begin
  SetLength(FHosts, Length(FSchema));
  for var I := 0 to High(FSchema) do
  begin
    var LBox := TVScrollBox.Create(Self);
    LBox.Parent := AParent;
    LBox.Align := alClient;
    LBox.Visible := False;
    FHosts[I] := LBox;

    if FSchema[I].CustomRender <> '' then
    begin
      { 주의: 빌더 <b>앞에</b> 세운다 — 빌더가 내용 패널의 크기를 읽을 때 이미 보이는 높이에 묶여
        있어야 한다. 섹션이 처음 보일 때 정렬이 돌며 그 높이로 다시 맞춰진다. }
      var LLayout: TSettingsCustomLayout;
      if FCustomLayout.TryGetValue(FSchema[I].CustomRender, LLayout) then
        LBox.FillHeight := LLayout = sclFill;

      var LBuilder: TSettingsCustomBuild;
      if FCustomBuild.TryGetValue(FSchema[I].CustomRender, LBuilder) then
        LBuilder(LBox.Content, FStore);
    end
    else
    begin
      RenderFields(LBox.Content, FSchema[I].Fields);
    end;

    LBox.RecalcContent;
  end;
end;

function TSettingsForm.Metrics: TSettingsMetrics;
begin
  var LExplicit: Boolean;
  var LDensity := ResolveDensity(Self, LExplicit);

  Result.Margin := Sc(CMarginOf[LDensity]);
  Result.RowGap := Sc(CRowGapOf[LDensity]);
  Result.CtrlH := Sc(CCtrlHOf[LDensity]);
  Result.LabelGap := Sc(CLabelGapOf[LDensity]);
  Result.SwitchRow := Sc(CSwitchRowOf[LDensity]);
  Result.SwitchH := Sc(CSwitchHOf[LDensity]);
  Result.RadioItem := Sc(CRadioItemOf[LDensity]);
  Result.RadioPad := Sc(CRadioPadOf[LDensity]);
end;

function TSettingsForm.ContentColumns(AParent: TWinControl): TSettingsColumns;
begin
  var LM := Metrics;

  if AParent is TGroupBox then
  begin
    Result.Left := 0;
    Result.Width := AParent.ClientWidth;
  end
  else
  begin
    { 주의: 내용 패널은 스크롤바 띠만큼 좁다(UpdateContentBounds) — 띠를 오른쪽 여백 안에 넣어야
      오른쪽 여백이 왼쪽과 같아진다. 띠 폭을 상수로 적어 두었더니 띠가 10 → 8 로 바뀐 뒤
      오른쪽만 2px 씩 어긋났다. }
    var LBar := 0;

    if AParent.Parent is TVScrollBox then
    begin
      LBar := TScrollBarRenderer.BarThickness(AParent.Parent.CurrentPPI);
    end;

    Result.Left := LM.Margin;
    Result.Width := AParent.ClientWidth - LM.Margin * 2 + LBar;
  end;

  { 주의: 라벨 폭은 <b>비율</b>로 잡고 위아래로 자른다. 고정폭이면 좁은 창에서 값이 사라지고,
    넓은 창에서는 라벨과 값이 화면 양 끝으로 벌어져 짝으로 안 읽힌다. }
  Result.LabelWidth := EnsureRange(Trunc(Result.Width * 0.45), Sc(90), Sc(200));
  Result.ValueLeft := Result.Left + Result.LabelWidth + LM.RowGap;
end;

procedure TSettingsForm.RenderFields(AParent: TWinControl;
  const AFields: TArray<TSettingField>);
begin
  var LM := Metrics;
  var LCols := ContentColumns(AParent);

  { 지금 담고 있는 묶음 상자. 없으면(머리를 아직 못 만났으면) 패널에 바로 놓는다. }
  var LBox: TGroupBox := nil;

  { 패널 기준 Y 와 상자 안 Y — 상자에 들어가면 좌표계가 바뀌므로 따로 센다. }
  var LPanelY := LM.RowGap;
  var LBoxY := 0;

  for var LField in AFields do
  begin
    if LField.Kind = skGroupHeader then
    begin
      { 앞 묶음을 닫는다 — 안에 쌓인 높이로 상자 키를 확정한다.
        주의: <b>여백을 더 얹지 않는다</b> — 마지막 항목이 이미 제 아래에 <c>RowGap</c> 을 남겼다.
        상자 아래·상자 뒤에 <c>RowGap</c> 을 더 얹으면 묶음이 많은 칸에서 간격이 너무 벌어진다.
        묶음 사이는 항목 간격 하나 + <c>CGroupTopGap</c> 이다. }
      if Assigned(LBox) then
      begin
        LBox.Height := LBoxY;
        Inc(LPanelY, LBox.Height);
      end;

      Inc(LPanelY, Sc(CGroupTopGap));

      { 주의: <b>상단선만 긋는다</b> — <c>gtsDivider</c> 는 「캡션 + 가는
        선」이고 사각 테두리를 그리지 않는다. 상자로 감싸면 안에 든 라디오 상자와
        <b>선이 두 겹</b>이 되어, 어느 것이 묶음이고 어느 것이 항목인지 읽히지 않는다.
        주의: 그 방식은 <c>ContentPadding</c> 을 0 으로 두는 것이 보통이다(컴포넌트 설명).
        주의: 안쪽 항목은 들여 쓰지 않는다(<c>ContentColumns</c>) — 상자 안에서 여백을 한 번 더
        주면 묶음이 있는 탭만 오른쪽 끝이 안으로 들어와 탭마다 끝이 갈린다. }
      LBox := TGroupBox.Create(Self);
      LBox.Parent := AParent;
      LBox.Caption := LField.Caption;
      LBox.TitleStyle := gtsDivider;
      LBox.ContentPadding.SetBounds(0, 0, 0, 0);
      LBox.SetBounds(LCols.Left, LPanelY, LCols.Width, Sc(CGroupTextH));

      { 주의: <b>첫 줄은 캡션 <u>아래</u>에서 시작한다.</b> <c>AdjustClientRect</c> 는 <b>정렬된</b>
        자식에만 듣는다 — 좌표로 놓는 자식은 창 클라이언트 원점을 그대로 쓰므로, 0 에서
        시작하면 첫 항목이 제목을 파고든다. <c>CaptionHeight</c> 가 바로 그
        「이만큼 아래에서 시작하라」는 값이다. }
      LBoxY := LBox.CaptionHeight + LM.RowGap;

      Continue;
    end;

    if Assigned(LBox) then
    begin
      RenderField(LBox, LField, LBoxY);
    end
    else
    begin
      RenderField(AParent, LField, LPanelY);
    end;
  end;

  { 마지막 묶음도 닫는다 — 빠뜨리면 그 상자만 캡션 높이로 남아 안이 삐져나온다. }
  if Assigned(LBox) then
  begin
    LBox.Height := LBoxY + LM.RowGap;
  end;
end;

procedure TSettingsForm.RenderField(AParent: TWinControl; const AField: TSettingField;
  var AY: Integer);
var
  LCtrl: TComponent;
  LCaptionCtrl: TControl;
begin
  LCtrl := nil;
  { 항목 이름 라벨 — 이름에 마우스를 올려도 그 항목의 툴팁이 뜬다. }
  LCaptionCtrl := nil;

  { 주의: 치수는 <b>한 번만</b> 구해 쓴다 — 밀도 해석이 부모를 거슬러 올라가는 일이라,
    줄마다 다시 부르면 항목 하나에 열 번 넘게 돈다. }
  var LM := Metrics;

  var LCols := ContentColumns(AParent);
  var LLeft := LCols.Left;
  var LContentW := LCols.Width;

  { 묶음 머리는 상자로 그려진다 — 여기 올 일이 없다(RenderFields 가 먼저 가로챈다). }
  if AField.Kind = skGroupHeader then
  begin
    Exit;
  end;

  { 토글 스위치: 캡션(좌) + 스위치(우 정렬) }
  if AField.Kind = skCheckbox then
  begin
    var LSwitch := TSwitch.Create(Self);
    LSwitch.Parent := AParent;
    LSwitch.SetBounds(LLeft + LContentW - Sc(38), AY, Sc(38), LM.SwitchH);
    LSwitch.Anchors := [akTop, akRight];

    var LSwLabel := TLabel.Create(Self);
    LSwLabel.Parent := AParent;
    { 캡션도 마크업을 허용한다 — 힌트와 같은 규칙(있을 때만 켠다). }
    LSwLabel.UseHtml := HtmlTextHasMarkup(AField.Caption);
    LSwLabel.Caption := AField.Caption;

    LSwLabel.SetBounds(LLeft, AY + Sc(2), LContentW - Sc(38) - LM.RowGap, LM.LabelGap);

    LCaptionCtrl := LSwLabel;
    LCtrl := LSwitch;
    Inc(AY, LM.SwitchRow);
  end
  else
  begin
    if (AField.Kind in [skSelect, skRadio]) and (Length(AField.Options) <= CRadioMax) then
    begin
      { 라디오 그룹 (옵션 ≤5 → 캡션 박스, 별도 라벨 생략) }
      var LRadio := TRadioButtonGroup.Create(Self);
      LRadio.Parent := AParent;
      LRadio.Caption := AField.Caption;
      LRadio.Anchors := [akLeft, akTop, akRight];
      for var O in AField.Options do
        LRadio.Items.Add(O.Caption);

      { 캡션 띠 절반(≈12) + 위아래 안쪽 여백 + 항목 줄. 주의: 그룹 상자가 위쪽 여백을 통째로
        비우던 것을 고쳤으므로(Vcl.CheckControls.AdjustClientRect) 여기 상수도 함께 줄인다 —
        그대로 두면 항목 아래에 빈 띠가 남는다. }
      var LRH := LM.RadioPad + Length(AField.Options) * LM.RadioItem;
      LRadio.SetBounds(LLeft, AY, LContentW, LRH);
      LCtrl := LRadio;
      Inc(AY, LRH + LM.RowGap);
    end
    else
    begin
      { 주의: <b>라벨과 값을 <u>한 줄</u>에 놓는다</b>. 라벨 줄
        아래에 컨트롤 줄을 놓으면 항목 하나가 두 줄이라, 항목이 스물을 넘으면 그것만으로
        섹션마다 스크롤이 생기고 무엇이 무엇의 라벨인지도 눈이 한 번 더 짚어야 한다.
        토글(<c>skCheckbox</c>)을 포함해 <b>모든 항목</b>이 같은 모양이다. }

      var LLabelW := LCols.LabelWidth;
      var LCtrlX := LCols.ValueLeft;
      var LCtrlW := LCols.ValueWidth;

      var LLbl := TLabel.Create(Self);
      LLbl.Parent := AParent;
      LLbl.UseHtml := HtmlTextHasMarkup(AField.Caption);
      LLbl.Caption := AField.Caption;
      LCaptionCtrl := LLbl;

      { 주의: <b>넓은 칸은 라벨을 <u>위로</u> 올린다</b>(<c>TSettingField.Wide</c>) — 경로·URL 은
        45% 폭에서 끝만 보인다. 라벨이 제 줄을 쓰고 칸이 창 너비를 다 쓴다. }
      if AField.Wide then
      begin
        LLbl.SetBounds(LLeft, AY, LContentW, Sc(16));

        Inc(AY, Sc(16) + Sc(2));
        LCtrlX := LLeft;
        LCtrlW := LContentW;
      end
      else
      begin
        { 주의: 값 상자의 <b>세로 가운데</b>에 맞춘다 — 위에 붙이면 한 줄인데도 어긋나 보인다. }
        LLbl.SetBounds(LLeft, AY + (LM.CtrlH - Sc(16)) div 2, LLabelW, Sc(16));
      end;

      case AField.Kind of
        skFolder:
          begin
            { 주의: 폴더는 <b>고르게</b> 한다 — 경로를 손으로 치게 두면 길고 틀리기 쉽다.
              <c>TDirectoryEdit</c> 는 <c>TButtonEdit</c> 파생이라 값 읽고 쓰기는
              <c>TEdit</c> 와 같은 길을 쓴다. }
            var LDir := TDirectoryEdit.Create(Self);
            LDir.Parent := AParent;
            LDir.SetBounds(LCtrlX, AY, LCtrlW, LM.CtrlH);
            LDir.Anchors := [akLeft, akTop, akRight];
            LCtrl := LDir;
          end;
        skText, skSlider:
          begin
            var LEdit := TEdit.Create(Self);
            LEdit.Parent := AParent;
            LEdit.SetBounds(LCtrlX, AY, LCtrlW, LM.CtrlH);
            LEdit.Anchors := [akLeft, akTop, akRight];
            LCtrl := LEdit;
          end;
        skNumber:
          begin
            var LSpin := TSpinEdit.Create(Self);
            LSpin.Parent := AParent;
            { 주의: 실수 설정(Step 0.1 등)은 소수 자리까지 다룬다 — 정수로 반올림하면 1.5 를 읽지 못해 열고 확인만 해도
              최솟값으로 덮였다. 소수 자리 수는 Step 에서 정한다. }
            LSpin.DecimalPlaces := StepDecimals(AField.Step);
            LSpin.Min := AField.Min;
            LSpin.Max := AField.Max;
            if AField.Step > 0 then
            begin
              LSpin.Increment := AField.Step;
            end
            else
            begin
              LSpin.Increment := 1;
            end;
            LSpin.SetBounds(LCtrlX, AY, LCtrlW, LM.CtrlH);
            LSpin.Anchors := [akLeft, akTop, akRight];
            LCtrl := LSpin;
          end;
        skPassword:
          begin
            var LEdit := TEdit.Create(Self);
            LEdit.Parent := AParent;
            LEdit.PasswordChar := '*';
            LEdit.SetBounds(LCtrlX, AY, LCtrlW, LM.CtrlH);
            LEdit.Anchors := [akLeft, akTop, akRight];
            LCtrl := LEdit;
          end;
        skSelect, skRadio:
          begin
            var LCombo := TComboBox.Create(Self);
            LCombo.Parent := AParent;
            LCombo.SetBounds(LCtrlX, AY, LCtrlW, LM.CtrlH);
            LCombo.Anchors := [akLeft, akTop, akRight];
            for var O in AField.Options do
              LCombo.AddItem(O.Caption, O.Value);
            LCtrl := LCombo;
          end;
        skColor:
          begin
            { 주의: 색·단축키는 <b>넓어도 뜻이 없다</b> — 담을 글자가 짧다. 남는 자리는 비워 둔다.
              주의: 비우는 쪽은 <b>왼쪽</b>이다 — 스위치처럼 오른쪽 끝에 붙여야 다른 칸과 끝이 맞는다. }
            var LColorW := System.Math.Min(Sc(150), LCtrlW);
            var LColor := TColorButton.Create(Self);
            LColor.Parent := AParent;
            LColor.SetBounds(LCols.Right - LColorW, AY, LColorW, LM.CtrlH + Sc(2));
            LColor.Anchors := [akTop, akRight];
            LCtrl := LColor;
          end;
        skKeybinding:
          begin
            var LKeyW := System.Math.Min(Sc(220), LCtrlW);
            var LKey := TKeyCaptureEdit.Create(Self);
            LKey.Parent := AParent;
            LKey.PromptText := SLangDef('settings.editor.keymap.press', '키 조합을 입력하세요...');
            LKey.SetBounds(LCols.Right - LKeyW, AY, LKeyW, LM.CtrlH);
            LKey.Anchors := [akTop, akRight];
            LCtrl := LKey;
          end;
      end;

      Inc(AY, LM.CtrlH + Sc(4));
    end;
  end;

  { 주의: <b>설명은 툴팁으로 단다</b> —항목 이름과 입력 칸 어디에 마우스를
    올려도 뜬다. 항목 아래에 늘 그리는 것은 <c>HintInline</c>(놓치면 안 되는 경고)뿐이다. }
  if (AField.Hint <> '') and not AField.HintInline then
  begin
    SetItemHint(LCaptionCtrl, AField.Caption, AField.Hint);

    if LCtrl is TControl then
    begin
      SetItemHint(TControl(LCtrl), AField.Caption, AField.Hint);
    end;
  end;

  { 늘 보이는 경고 — 길면 여러 줄로 word-wrap (말줄임표 방지) }
  if (AField.Hint <> '') and AField.HintInline then
  begin
    var LHintW := LContentW;
    var LHint := TLabel.Create(Self);
    LHint.Parent := AParent;

    { 주의: <b><c>Font.Color</c> 가 아니라 <c>TextColor</c> 다.</b> <c>TLabel</c> 은 Font.Color 를
      <b>보지 않는다</b> — 오류도 경고도 없이 무시된다(<c>TLabel.TextColor</c> 주석).
      주의: 배경 쪽으로 섞어 흐리게 하지 않는다 — 이 자리에 남는 글은 <b>놓치면 안
      되는 경고</b>뿐이라, 흐리면 그 뜻이 사라진다. 이름보다는 한 단계 낮은 <c>text.secondary</c>. }
    LHint.TextColor := Theme('text.secondary');
    LHint.Font.Size := 8;
    LHint.WordWrap := True;
    { 주의: <b><c>AutoSize</c> 를 끄지 않으면 <c>WordWrap</c> 이 아무 일도 하지 않는다.</b>
      <c>TLabel.AutoSize</c> 는 표준 <c>TLabel</c> 과 같이 기본이 <c>True</c> 라, 아래에서
      폭을 정해 줘도 라벨이 <b>글자에 맞춰 한 줄로 도로 늘어난다</b> — 그러면 안내문이
      패널 밖으로 나가 오른쪽이 잘린 채 끝난다. }
    LHint.Anchors := [akLeft, akTop, akRight];

    { 주의: <b><c>TLabel.UseHtml</c> 기본값이 <c>False</c> 다</b> — 켜지 않으면 안내문의
      <c>&lt;b&gt;</c> 가 글자 그대로 나온다.
      주의: <b>마크업이 있을 때만 켠다</b> — 무조건 켜면 안내문에 적힌 진짜 부등호(예: 「값 &lt; 10」)가
      태그로 먹혀 <b>조용히 사라진다</b>. }
    LHint.UseHtml := HtmlTextHasMarkup(AField.Hint);

    { 주의: <b>높이를 여기서 재지 않는다</b>. <c>TD2DCanvas</c> 로 직접 재서
      <c>SetBounds</c> 에 박으면, 라벨이 <b>실제로 그리는 폭</b>(좌우 패딩을 뺀 값)과
      여기서 잰 폭이 어긋나 <b>마지막 줄이 잘린다</b>. 같은 값을 두 곳에서 재면 언젠가 갈린다.
      주의: <c>AutoSize</c> + <c>WordWrap</c> 이면 <c>TLabel</c> 이 <b>폭을 지키고 높이만</b>
      맞춘다 — 그 뒤 <c>Height</c> 를 읽어 다음 항목의 자리를 잡는다. }
    LHint.AutoSize := True;
    LHint.Caption := AField.Hint;
    LHint.SetBounds(LLeft, AY, LHintW, LM.LabelGap);

    Inc(AY, LHint.Height + Sc(2));
  end;

  Inc(AY, LM.RowGap);

  if LCtrl <> nil then
  begin
    SetCtrlValue(AField, LCtrl, FStore.GetValue(AField.EffectiveKey, AField.DefaultValue));
    var LB: TBound;
    LB.Field := AField;
    LB.Ctrl := LCtrl;
    FBound.Add(LB);
  end;
end;

procedure TSettingsForm.SetCtrlValue(const AField: TSettingField; ACtrl: TComponent; const AValue: string);
begin
  case AField.Kind of
    skText, skSlider, skPassword, skFolder:
      TEdit(ACtrl).Text := AValue;
    skNumber:
      // 저장 형식은 로캘과 무관하게 '.' 소수점이다(SettingFloatStr). 옛 값이 로캘 형식이면 그것도 받는다.
      TSpinEdit(ACtrl).Value := StrToFloatDef(AValue, StrToFloatDef(AValue, AField.Min), TFormatSettings.Invariant);
    skCheckbox:
      TSwitch(ACtrl).Checked := (AValue = '1') or SameText(AValue, 'true');
    skSelect, skRadio:
      if ACtrl is TRadioButtonGroup then
      begin
        for var I := 0 to High(AField.Options) do
        begin
          if AField.Options[I].Value = AValue then
          begin
            TRadioButtonGroup(ACtrl).ItemIndex := I;
            Break;
          end;
        end;
      end
      else
      begin
        { 주의: 목록에 없는 값이면 아무것도 고르지 않는다 — 첫 항목을 골라 두면 열고 확인만 해도 고른 적 없는 값이 저장됐다.
          고르지 않은 채 저장하면 원래 값을 그대로 둔다(GetCtrlValue). }
        if not TComboBox(ACtrl).SelectByValue(AValue) then
          TComboBox(ACtrl).ItemIndex := -1;
      end;
    skColor:
      begin
        { 주의: 저장소도 기본값도 <c>#rrggbb</c> 다 — 못 읽으면 기본값으로 물러난다. }
        var LColor := HexToColor(AValue);
        if LColor = clNone then
          LColor := HexToColor(AField.DefaultValue);

        { 주의: 둘 다 비었으면(「비우면 테마색」) 빈 칸으로 둔다 — 건너뛰면 버튼의 기본 빨강이 남아 확인만 해도 빨강이
          저장됐다. }
        TColorButton(ACtrl).Color := LColor;
      end;
    skKeybinding:
      TKeyCaptureEdit(ACtrl).Shortcut := AValue;
  end;
end;

function TSettingsForm.GetCtrlValue(const AField: TSettingField; ACtrl: TComponent): string;
begin
  Result := '';

  case AField.Kind of
    skText, skSlider, skPassword, skFolder:
      Result := TEdit(ACtrl).Text;
    skNumber:
      Result := SettingFloatStr(TSpinEdit(ACtrl).Value);
    skCheckbox:
      if TSwitch(ACtrl).Checked then
        Result := '1'
      else
        Result := '0';
    skSelect, skRadio:
      if ACtrl is TRadioButtonGroup then
      begin
        var LIdx := TRadioButtonGroup(ACtrl).ItemIndex;
        if (LIdx >= 0) and (LIdx <= High(AField.Options)) then
          Result := AField.Options[LIdx].Value;
      end
      else
      if TComboBox(ACtrl).ItemIndex < 0 then
        Result := FStore.GetValue(AField.EffectiveKey, AField.DefaultValue)   // 고르지 않았다 — 원래 값을 둔다
      else
        Result := TComboBox(ACtrl).SelectedValue;
    skColor:
      if TColorButton(ACtrl).Color = clNone then
        Result := ''
      else
        Result := ColorToHex(TColorButton(ACtrl).Color);
    skKeybinding:
      Result := TKeyCaptureEdit(ACtrl).Shortcut;
  end;
end;

procedure TSettingsForm.SaveAll;
begin
  for var LB in FBound do
    FStore.SetValue(LB.Field.EffectiveKey, GetCtrlValue(LB.Field, LB.Ctrl));

  { 프레임 카테고리 — 만들어진(열어 본) 것만 }
  for var LCategory in FCategories do
  begin
    var LPage: ISettingsPage;

    if (LCategory.Frame <> nil) and Supports(LCategory.Frame, ISettingsPage, LPage) then
    begin
      LPage.SaveSettings;
    end;
  end;

  { 커스텀 섹션 저장 }
  for var S in FSchema do
    if S.CustomRender <> '' then
    begin
      var LCollect: TSettingsCustomCollect;
      if FCustomCollect.TryGetValue(S.CustomRender, LCollect) then
        LCollect(FStore);
    end;

  FApplied := True;
  if Assigned(FOnApplied) then
    FOnApplied;
end;

procedure TSettingsForm.ShowSection(AIndex: Integer);
begin
  FCurrent := AIndex;

  { 프레임 카테고리는 처음 보일 때 만든다 — 폭은 창을 따르고 높이는 디자인한 그대로(넘치면 스크롤) }
  var LCategoryIndex := CategoryOf(AIndex);

  if (LCategoryIndex >= 0) and (FCategories[LCategoryIndex].Frame = nil) and (AIndex <= High(FHosts)) then
  begin
    var LCategory := FCategories[LCategoryIndex];
    var LHost := TVScrollBox(FHosts[AIndex]);

    LCategory.Frame := LCategory.FrameClass.Create(Self);
    LCategory.Frame.Parent := LHost.Content;
    LCategory.Frame.Align := alTop;
    FCategories[LCategoryIndex] := LCategory;
    LHost.RecalcContent;

    var LPage: ISettingsPage;

    if Supports(LCategory.Frame, ISettingsPage, LPage) then
    begin
      LPage.LoadSettings;
    end;
  end;

  for var I := 0 to High(FHosts) do
    FHosts[I].Visible := (I = AIndex);

  if (AIndex >= 0) and (AIndex <= High(FHosts)) then
    FHosts[AIndex].BringToFront;

  { 주의: 그룹 헤더도 Items 에 섞여 있고 Tag 기본값이 0 이라, Tag 로 항목을 되찾으면 섹션 0 이
    그룹 헤더와 충돌한다. 선택은 키로만 한다(SetSelectedKey 는 이벤트를 발생시키지 않으므로
    DoNavSelect 재진입 걱정도 없다). }
  if (FNav <> nil) and (AIndex >= 0) and (AIndex <= High(FSchema)) then
  begin
    FNav.SelectedKey := NavKeyOf(AIndex);
  end;
end;

procedure TSettingsForm.DoNavSelect(ASender: TObject; AItem: TNavItem);
begin
  if (AItem <> nil) and (AItem.Tag >= 0) and (AItem.Tag <= High(FHosts)) then
    ShowSection(AItem.Tag);
end;

procedure TSettingsForm.DoDefaultsClick(ASender: TObject);
begin
  var LCategoryIndex := CategoryOf(FCurrent);
  var LDefaults: ISettingsPageDefaults;

  if (LCategoryIndex >= 0) and (FCategories[LCategoryIndex].Frame <> nil)
    and Supports(FCategories[LCategoryIndex].Frame, ISettingsPageDefaults, LDefaults) then
  begin
    LDefaults.ResetToDefaults;
  end;
end;

procedure TSettingsForm.DoOkClick(ASender: TObject);
begin
  { 틀린 카테고리가 있으면 그것을 보이고 닫지 않는다 — 아무것도 저장하기 전에 }
  for var I := 0 to High(FSchema) do
  begin
    var LCategoryIndex := CategoryOf(I);
    var LValidation: ISettingsPageValidation;

    if (LCategoryIndex >= 0) and (FCategories[LCategoryIndex].Frame <> nil)
      and Supports(FCategories[LCategoryIndex].Frame, ISettingsPageValidation, LValidation)
      and not LValidation.ValidateSettings then
    begin
      ShowSection(I);
      { 확인 단추가 이미 세운 결과를 거둔다 — 그러지 않으면 창이 닫힌다 }
      ModalResult := mrNone;
      Exit;
    end;
  end;

  SaveAll;
  ModalResult := mrOk;
end;

procedure TSettingsForm.DoCancelClick(ASender: TObject);
begin
  ModalResult := mrCancel;
end;

end.
