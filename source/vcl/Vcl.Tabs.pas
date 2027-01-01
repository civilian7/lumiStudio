/// <summary>
///   TTabSet — a tab selection control. Similar to TTabSet and can be placed in a toolbar or status bar.
/// </summary>
unit Vcl.Tabs;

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
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Items,
  Vcl.Svg,
  Vcl.TabStyleRenderer,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

const
  { Referenced by the default clauses of published properties, so kept in the interface. }
  CDefaultTabPadding = 10;
  /// <summary>Maximum width of one tab (96 DPI logical value). <c>0</c> means no limit.</summary>
  /// <remarks>
  ///   Warning: without a limit a single name eats the whole row. If the tab width simply follows the text width,
  ///   one long name pushes the other tabs away.
  ///   Warning: 160 is a little over eight Korean characters. A tab is something to tell apart, not to read, so
  ///   overflowing text is shortened with <c>…</c> and the hint carries the full text.
  /// </remarks>
  CDefaultMaxTabWidth = 160;

type
  TTabSetChangeEvent = procedure(Sender: TObject; ANewIndex: Integer; var AAllow: Boolean) of object;

  /// <summary>Before a tab is closed. Set <c>AAllow</c> to <c>False</c> to keep it.</summary>
  TTabSetBeforeCloseEvent = procedure(Sender: TObject; ATabIndex: Integer; var AAllow: Boolean) of object;
  /// <summary>A tab is being closed; it is still in <c>Items</c> at <c>ATabIndex</c>.</summary>
  TTabSetCloseEvent = procedure(Sender: TObject; ATabIndex: Integer) of object;

  /// <summary>Which edge the tab strip is attached to.</summary>
  TTabSetAlign = (
    tsaLeft,
    tsaRight
  );

  /// <summary>
  ///   Tab selection control. A lightweight tab set that can be placed in a toolbar, status bar and so on.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TTabSet = class(TBorderedControl, IAccessibleControl)
  private
    FActiveTabColor: TColor;
    FBaseLine: Boolean;
    FCloseStyle: TTabCloseStyle;
    { the tab whose close button the mouse is over, and the one it went down on; -1 none }
    FHotClose: Integer;
    FPressedClose: Integer;
    FHotBtn: Integer; { -1=none, 0=left, 1=right }
    FHotIndex: Integer;
    FInactiveTabColor: TColor;
    FItems: TItems;
    FPosition: TTabBarPosition;
    FScrollOffset: Integer;
    FShowFocusRect: Boolean;
    FShowLeftBtn: Boolean;
    FShowRightBtn: Boolean;
    FMaxTabWidth: Integer;
    FTabAlign: TTabSetAlign;
    FTabIndex: Integer;
    /// <summary>The index being changed to while OnChange is firing — otherwise -2 (a value equal to no index).</summary>
    FChangingTo: Integer;
    FTabStyle: TTabStyle;
    FTabIndent: Integer;
    FTabPadding: Integer;
    FTabWidths: TArray<Integer>;
    FTotalWidth: Integer;

    FOnBeforeTabClose: TTabSetBeforeCloseEvent;
    FOnChange: TTabSetChangeEvent;
    FOnTabClose: TTabSetCloseEvent;
    FOnTabClick: TNotifyEvent;

    procedure CalcTabWidths;
    /// <summary>Horizontal width where the tabs go (device px) — measured with <c>Width</c> if there is no window
/// yet.</summary>
    /// <remarks>Warning: <c>ClientWidth</c> creates the window — adding a tab in a screen built without a parent
    ///   (inside a constructor) dies with <c>EInvalidOperation: Control has no parent window</c>.
    ///   Layout calculation is also called before drawing, so it does not pass through the guard of
    ///   <c>BeginD2DPaint</c>.</remarks>
    function AvailWidth: Integer;
    { what the close button's place adds to the width of a tab (device px); 0 without close buttons }
    function CloseReserve: Integer;
    { the close button of a tab, in client coordinates; empty when it is not shown or is cut off by the scroll buttons }
    function CloseRect(AIndex: Integer): TRect;
    function HitTestClose(AX, AY: Integer): Integer;
    function ShowsClose(AIndex: Integer): Boolean;
    procedure SetTabCloseStyle(AValue: TTabCloseStyle);
    procedure UpdateHot(AX, AY: Integer);
    function GetBtnSize: Integer;
    function GetContentLeft: Integer;
    function GetContentRight: Integer;
    function GetTotalWidth: Integer;
    function HitTest(AX, AY: Integer): Integer;
    procedure ItemsChanged(Sender: TObject; AItem: TCollectionItem);
    procedure ScrollLeft;
    procedure ScrollRight;
    procedure SetActiveTabColor(AValue: TColor);
    procedure SetBaseLine(AValue: Boolean);
    procedure SetInactiveTabColor(AValue: TColor);
    procedure SetItems(AValue: TItems);
    procedure SetMaxTabWidth(AValue: Integer);
    procedure SetPosition(AValue: TTabBarPosition);
    procedure SetTabAlign(AValue: TTabSetAlign);
    procedure SetTabIndex(AValue: Integer);
    procedure SetTabIndent(AValue: Integer);
    procedure SetTabPadding(AValue: Integer);
    procedure SetShowFocusRect(AValue: Boolean);
    procedure SetTabStyle(AValue: TTabStyle);
    procedure ClampScroll;
    procedure EnsureTabVisible(AIndex: Integer);
    /// <summary>If the text of the pointed tab was shortened, sets the full text as the hint.</summary>
    /// <remarks>
    ///   Warning: shortening with <c>…</c> saves room; it does not erase the name.
    ///   Tabs that were not shortened get no hint — a balloon that repeats the visible text only gets in the way.
    /// </remarks>
    procedure UpdateHotHint;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    function  IsItemsStored: Boolean;
  protected
    procedure MetricsChanged; override;
    /// <summary>The tab at that point while designing.</summary>
    function  DesignItemAt(AX, AY: Integer): TPersistent; override;
    /// <summary>Clicking a tab during design switches to it.</summary>
    procedure DesignItemClick(AItem: TPersistent); override;
    /// <summary>Moves between tabs with the left/right arrows, Home and End.</summary>
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    /// <summary>Takes arrow keys directly instead of passing them to the dialog.</summary>
    function  WantKeyDlgCode: Word; override;
    /// <summary>Intercepted to redraw the focus indicator.</summary>
    procedure DoEnter; override;
    /// <summary>Intercepted to erase the focus indicator.</summary>
    procedure DoExit; override;

    // IAccessibleControl: UIA tab list (Selection FragmentRoot + tab item fragments).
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
    /// <summary>Rectangle of the given tab in client coordinates (at the current scroll offset). An empty rectangle if
/// out of range.</summary>
    function  TabClientRect(AIndex: Integer): TRect;

    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure Resize; override;
  public
    /// <summary>False: not a value entry field, so skipped when moving between fields with Enter.</summary>
    function TakesEntry: Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Closes the tab at <c>AIndex</c>: asks <see cref="OnBeforeTabClose"/>, tells
    ///   <see cref="OnTabClose"/>, then deletes the item. An index out of range does nothing.</summary>
    /// <remarks>
    ///   Works with any <see cref="TabCloseStyle"/>. Closing the selected tab selects the one before it, and
    ///   <see cref="OnChange"/> tells of it (-1 when no tab is left); its <c>AAllow</c> is ignored for -1.
    ///   Closing another tab keeps the selected one selected without <c>OnChange</c>; only its index may change.
    ///   Unlike <c>CloseTab</c>, <c>Items.Delete</c> asks nothing and leaves <see cref="TabIndex"/> as it is.
    /// </remarks>
    procedure CloseTab(AIndex: Integer);

    /// <summary>Width of all the tabs measured with the current font (px, current scale). The scroll buttons and
    ///   <see cref="TabIndent"/> are not included.</summary>
    /// <returns>0 if there are no tabs.</returns>
    /// <remarks>
    ///   Warning: meant for sizing this control to fit its captions exactly. If you hard-code the width when
    ///   attaching a tab strip to one side of a panel, a change of font, scale or translation leaves empty space or
    ///   pops up the scroll buttons — use this value instead of the constant
    ///   (<c>Width := TabSet.TotalWidth</c>).
    ///   Warning: the text is measured with D2D, so the right value comes out only after the handle is created
    ///   (after Parent is set).
    /// </remarks>
    property TotalWidth: Integer read GetTotalWidth;

  published
    /// <summary>Background color of the active tab. Default <c>clNone</c> — the color set by the tab style and style
/// sheet.</summary>
    /// <remarks>
    ///   Warning: the same meaning as <c>TPageControl.ActiveTabColor</c>. If the tab strip touches the body (an
    ///   editor), give it the body background color so that the active tab looks continued into the body — that is
    ///   the default in a page control, but this control has no pages and does not know what the body is, so the
    ///   app tells it. The app sets it again when the theme changes.
    /// </remarks>
    property ActiveTabColor: TColor read FActiveTabColor write SetActiveTabColor default clNone;
    /// <summary>Background color of inactive tabs. Default <c>clNone</c> — the color set by the tab style and style
/// sheet.</summary>
    /// <remarks>Warning: while the mouse is over a tab, the hover color wins (same as
    ///   <c>TPageControl.InactiveTabColor</c>). With the same color as the strip background, inactive tabs remain
    ///   only as dim text and only the active tab stands out.</remarks>
    property InactiveTabColor: TColor read FInactiveTabColor write SetInactiveTabColor default clNone;
    /// <summary>Whether to draw the horizontal line next to the tabs (baseline). Default <c>True</c>.</summary>
    /// <remarks>
    ///   Draws a horizontal line on the edge that touches the content (top for <c>tbpBottom</c>, bottom for
    ///   <c>tbpTop</c>), broken under the active tab so that the active tab continues into the content.
    ///   <para>Warning: without this line the active tab floats in the air. The renderer already draws only three
    ///   sides of the active tab, leaving the edge that touches the content open (<c>Vcl.TabStyleRenderer</c>),
    ///   and the line that the open edge joins is drawn here — the counterpart of
    ///   <c>TPageControl.TabOptions.BaseLine</c>.</para>
    ///   <para><c>tsLine</c> always draws this line regardless of this option, since it is the essence of that
    ///   style. It is not drawn for <c>tsFlat</c> and <c>tsUnderline</c>, which show the active state with the
    ///   background.</para>
    /// </remarks>
    property BaseLine: Boolean read FBaseLine write SetBaseLine default True;
    /// <summary>Tab items. Edited with the designer's collection editor.</summary>
    property Items: TItems read FItems write SetItems stored IsItemsStored;
    /// <summary>Selected tab index. -1 if none.</summary>
    property TabIndex: Integer read FTabIndex write SetTabIndex default -1;
    /// <summary>Whether to draw a dotted border on the selected tab when this control has focus. Default
/// <c>False</c>.</summary>
    /// <remarks>
    ///   Warning: even when off, tabs can be switched with the keyboard — this property decides only the drawing.
    ///   The left/right arrow, Home and End behavior and the UIA exposure stay the same.
    /// </remarks>
    property ShowFocusRect: Boolean read FShowFocusRect
      write SetShowFocusRect default False;
    /// <summary>
    ///   Tab shape. Uses the same set of styles as <c>Vcl.PageControl</c>.
    ///   The default is <c>tsCompact</c> — this control is a tab strip without pages, so the space-saving style
    ///   suits its use.
    /// </summary>
    property TabStyle: TTabStyle read FTabStyle write SetTabStyle default tsCompact;
    /// <summary>
    ///   Whether the tab strip is above or below the content. Decides whether the shape is flipped vertically.
    /// </summary>
    /// <remarks>
    ///   This control has no pages, so it does not move itself — when the app attaches it at the bottom, such as
    ///   above a status bar, set <c>tbpBottom</c> and the shoulder curves, trapezoid and accent bar are all flipped
    ///   to face the content.
    /// </remarks>
    property Position: TTabBarPosition read FPosition write SetPosition default tbpTop;
    /// <summary>Whether the tab strip is attached to the left or the right edge. Default <c>tsaLeft</c>.</summary>
    /// <remarks>
    ///   Warning: <c>Position</c> is top/bottom and this is left/right. The two are independent, so they can be
    ///   mixed, such as "bottom, right".
    ///   Warning: there is no center. A tab strip occupies one side of a container, and floating it in the middle
    ///   blurs which content it belongs to.
    ///   Warning: the meaning of <c>TabIndent</c> flips too — with <c>tsaRight</c> it is the margin from the right
    ///   edge.
    ///   Warning: if the tabs get wider than the space, they are drawn from the left (better than being cut off) —
    ///   then the scroll buttons appear, so the alignment loses its meaning.
    /// </remarks>
    property TabAlign: TTabSetAlign read FTabAlign write SetTabAlign default tsaLeft;
    /// <summary>When tabs show a close (x) button. Default <c>tcsNone</c>: tabs cannot be closed by the user.</summary>
    /// <remarks>
    ///   With another value a tab is also closed by a middle click, and the selected one by Delete while this
    ///   control has the focus. All of them go through <see cref="CloseTab"/>. A disabled tab has no button.
    ///   Unlike <c>TPageControl</c>, <c>tsCompact</c> shows the button too.
    ///   Unlike Delphi: its <c>TTabSet</c> has no close button.
    /// </remarks>
    property TabCloseStyle: TTabCloseStyle read FCloseStyle write SetTabCloseStyle default tcsNone;
    /// <summary>Space left empty at the outer edge of the tab row (px). Default 0.</summary>
    /// <remarks>
    ///   Warning: <see cref="TabAlign"/> decides which edge — with <c>tsaLeft</c> it is before the first tab, with
    ///   <c>tsaRight</c> after the last tab.
    ///   Warning: it differs from <c>TabPadding</c> — that is the margin left and right of the text and applies to
    ///   every tab, but this one is added only once at the end of the row. A tab stuck against a window corner
    ///   reads as part of the window border, not as a tab.
    ///   Warning: drawing, hit testing and layout all go through <c>GetContentLeft</c> — adding it there alone
    ///   makes all three follow (no mismatch from fixing only one place).
    /// </remarks>
    property TabIndent: Integer read FTabIndent write SetTabIndent default 0;
    /// <summary>Left and right padding of a tab item (default 10).</summary>
    property TabPadding: Integer read FTabPadding write SetTabPadding default CDefaultTabPadding;
    /// <summary>Maximum width of one tab (96 DPI logical value). <c>0</c> means no limit.</summary>
    /// <remarks>
    ///   Warning: overflowing text is shortened with <c>…</c> — it does not wrap. A tab is something to tell apart,
    ///   not to read, and if one item eats the whole row the others cannot be picked.
    ///   Warning: <c>0</c> gives the old behavior (the full text width), but even then it does not wrap —
    ///   line breaks are not part of how this control draws.
    /// </remarks>
    property MaxTabWidth: Integer read FMaxTabWidth write SetMaxTabWidth
      default CDefaultMaxTabWidth;

    /// <summary>
    ///   Border (color, width, style, corner radius). Republishes the one of the base <c>TBorderedControl</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: the ancestor already had it, but it shows in the designer only because this control republishes
    ///   it — <c>Border.Color := ...</c> works in code either way.
    /// </remarks>
    property Border;
    /// <summary>Sides on which to draw the border (a set). If empty, all four.</summary>
    property BorderEdges;
    property Align;
    property Anchors;
    property Font;
    property ShowHint;
    property Visible;

    /// <summary>Occurs before a tab is closed. Set <c>AAllow</c> to <c>False</c> to keep it (unsaved changes).</summary>
    property OnBeforeTabClose: TTabSetBeforeCloseEvent read FOnBeforeTabClose write FOnBeforeTabClose;
    /// <summary>Occurs when a tab is closed, just before its item is deleted: free what belongs to it here.</summary>
    /// <remarks>Warning: do not delete the item here; the control does, and moves the selection with it.</remarks>
    property OnTabClose: TTabSetCloseEvent read FOnTabClose write FOnTabClose;
    /// <summary>Occurs when the selected tab changes. The new index is passed as an argument.</summary>
    property OnChange: TTabSetChangeEvent read FOnChange write FOnChange;
    /// <summary>Occurs when a tab is clicked. It also fires when the already selected tab is clicked again.</summary>
    property OnTabClick: TNotifyEvent read FOnTabClick write FOnTabClick;
  end;

implementation

uses
  System.Lang,
  Vcl.WinForms,   { Application.CancelHint — 탭 사이를 옮길 때 힌트를 새로 띄운다 }
  Vcl.Style;

const
  CNavBtnWidth = 18;
  { the close button, 96 DPI: its size, the gap after the text, the margin to the tab's edge (as TPageControl) }
  CCloseSize = 16;
  CCloseGap = 4;
  CCloseMargin = 8;
  CCloseIdBase = 1000000; { UI Automation ids of the close buttons }

{$REGION 'TTabSet'}
function TTabSet.IsItemsStored: Boolean;
begin
  Result := Items.Count > 0;
end;

function TTabSet.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TTabSet.Create(AOwner: TComponent);
begin
  inherited;
  FItems := TItems.Create(Self, TItem);
  FItems.OnChange := ItemsChanged;
  FActiveTabColor := clNone;
  FInactiveTabColor := clNone;
  FBaseLine := True;
  FTabIndex := -1;
  FChangingTo := -2;
  FTabStyle := tsCompact;   { 공간 절약형 — 리뷰 233 }
  FHotIndex := -1;
  FHotBtn := -1;
  FHotClose := -1;
  FPressedClose := -1;
  FTabPadding := CDefaultTabPadding;
  FMaxTabWidth := CDefaultMaxTabWidth;
  Height := 22;
  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 폭이 0 이면 폼에서 보이지 않는다. }
  Width := 300;

  { 주의: 탭은 키보드로 갈 수 있어야 한다 — 켜지 않으면 마우스로만 바꿀 수 있고,
    스크린리더 사용자에게는 이 컨트롤이 없는 것과 같다. }
  TabStop := True;
end;

destructor TTabSet.Destroy;
begin
  FItems.Free;
  inherited;
end;

procedure TTabSet.ItemsChanged(Sender: TObject; AItem: TCollectionItem);
begin
  CalcTabWidths;
  Invalidate;
end;

procedure TTabSet.CalcTabWidths;
begin
  { 생성자 inherited 단계의 폰트 설정이 CM_FONTCHANGED → CalcTabWidths 를 유발하는데,
    FItems 는 inherited 이후에 생성되므로 이 시점엔 nil. (DPI 폰트 스케일 경로도 동일 방어) }
  if FItems = nil then
  begin
    Exit;
  end;

  SetLength(FTabWidths, FItems.Count);
  FTotalWidth := 0;

  { 주의: <b>상한을 여기서 건다.</b> 그리는 쪽이 아니라 <b>재는 쪽</b>이어야 한다 — 폭이
    글자를 따라 늘어난 뒤에 글자만 줄이면 탭은 여전히 줄 전체를 먹는다.
    주의: <c>MeasureTextWidth</c> 는 <b>디바이스 픽셀</b>을 돌려주므로 상한도 올려서 견준다. }
  var LMax := 0;
  if FMaxTabWidth > 0 then
  begin
    LMax := Sc(FMaxTabWidth);
  end;

  for var I := 0 to FItems.Count - 1 do
  begin
    { 주의: TabPadding 은 96DPI 논리값이다 — 글자 폭(px)과 더하려면 올려야 한다. }
    var LW := MeasureTextWidth(FItems[I].Caption) + Sc(FTabPadding) * 2 + CloseReserve;

    if (LMax > 0) and (LW > LMax) then
    begin
      LW := LMax;
    end;

    FTabWidths[I] := LW;
    FTotalWidth := FTotalWidth + LW;
  end;

  var LAvail := AvailWidth;
  FShowLeftBtn := FScrollOffset > 0;
  FShowRightBtn := FTotalWidth - FScrollOffset > LAvail;

  { 버튼 공간 고려 후 재평가 }
  if FShowLeftBtn or FShowRightBtn then
  begin
    var LBtnSpace := 0;
    if FShowLeftBtn then
    begin
      Inc(LBtnSpace, GetBtnSize);
    end;

    if FShowRightBtn then
    begin
      Inc(LBtnSpace, GetBtnSize);
    end;

    LAvail := AvailWidth - LBtnSpace;
    FShowLeftBtn := FScrollOffset > 0;
    FShowRightBtn := FTotalWidth - FScrollOffset > LAvail;
  end;
end;

function TTabSet.AvailWidth: Integer;
begin
  if HandleAllocated then
  begin
    Result := ClientWidth;
  end
  else
  begin
    Result := Width;
  end;
end;

function TTabSet.GetBtnSize: Integer;
begin
  { 주의: 그리기·클릭 판정·스크롤 한계가 전부 이 값을 쓴다 — 여기서 한 번 올리면 함께 맞는다. }
  Result := Sc(CNavBtnWidth);
end;

function TTabSet.GetContentLeft: Integer;
begin
  if FTabAlign = tsaRight then
  begin
    { 주의: 오른쪽 정렬은 <b>총 폭</b>을 알아야 시작 자리를 잡는다 — 아직 재지 않았으면 여기서
      잰다(<c>GetTotalWidth</c> 가 같은 이유로 그렇게 한다). 안 그러면 첫 배치에서 0 으로
      잡혀 탭이 오른쪽 끝에 붙었다가 다음 그리기에 제자리로 튄다. }
    CalcTabWidths;
  end;

  if FShowLeftBtn then
    Result := GetBtnSize
  else
    Result := 0;

  { 주의: 정렬도 여백도 여기 한 곳에서 정해진다 — 그리기·맞히기·자리 계산이 모두 이 함수를
    지나므로, 셋이 어긋날 길이 없다. }
  if FTabAlign = tsaRight then
  begin
    { 오른쪽 가장자리(스크롤 단추가 있으면 그 앞)에서 탭 폭과 여백만큼 물러난 자리.
      주의: 탭이 자리보다 넓으면 음수가 되므로 왼쪽 끝으로 되돌린다 — 그래야 첫 탭이
      잘려 나가지 않고, 넘치는 쪽은 스크롤 단추가 맡는다. }
    var LRight := GetContentRight - FTabIndent - FTotalWidth;
    if LRight > Result then
    begin
      Result := LRight;
    end;
  end
  else
  begin
    Inc(Result, FTabIndent);
  end;
end;

function TTabSet.GetContentRight: Integer;
begin
  if FShowRightBtn then
    Result := AvailWidth - GetBtnSize
  else
    Result := AvailWidth;
end;

function TTabSet.GetTotalWidth: Integer;
begin
  { 폭은 그릴 때 다시 재지만, 묻는 쪽은 <b>그리기 전에</b> 자리를 잡아야 한다 —
    여기서 한 번 재 두지 않으면 첫 배치에서 0 이 나온다. }
  CalcTabWidths;
  Result := FTotalWidth;
end;

function TTabSet.DesignItemAt(AX, AY: Integer): TPersistent;
begin
  Result := nil;

  var LIdx := HitTest(AX, AY);
  if (LIdx >= 0) and (LIdx < FItems.Count) then
  begin
    Result := FItems[LIdx];
  end;
end;

procedure TTabSet.DesignItemClick(AItem: TPersistent);
begin
  var LIdx := TCollectionItem(AItem).Index;
  if LIdx <> FTabIndex then
  begin
    TabIndex := LIdx;
    DesignModified(Self);
  end;
end;

function TTabSet.HitTest(AX, AY: Integer): Integer;
begin
  Result := -1;
  var LLeft := GetContentLeft;
  var LRight := GetContentRight;
  var LX := LLeft - FScrollOffset;

  for var I := 0 to FItems.Count - 1 do
  begin
    var LTabRight := LX + FTabWidths[I];
    if (AX >= Max(LX, LLeft)) and (AX < Min(LTabRight, LRight)) then
      Exit(I);
    LX := LTabRight;
  end;
end;

function TTabSet.CloseReserve: Integer;
begin
  Result := 0;
  if FCloseStyle <> tcsNone then
    Result := Max(0, Sc(CCloseGap) + Sc(CCloseSize) + Sc(CCloseMargin) - Sc(FTabPadding));
end;

function TTabSet.ShowsClose(AIndex: Integer): Boolean;
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) or not FItems[AIndex].Enabled then
    Exit(False);
  Result := case FCloseStyle of
    tcsAll: True;
    tcsActive: AIndex = FTabIndex;
    tcsActiveOrHover: (AIndex = FTabIndex) or (AIndex = FHotIndex);
    tcsHover: AIndex = FHotIndex;
  else
    False;
end;

function TTabSet.CloseRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if not ShowsClose(AIndex) then
    Exit;
  var Tab := TabClientRect(AIndex);
  var Size := Min(Sc(CCloseSize), ClientHeight);
  var Place := Bounds(Tab.Right - Sc(CCloseMargin) - Size, (ClientHeight - Size) div 2, Size, Size);
  if (Place.Left >= GetContentLeft) and (Place.Right <= GetContentRight) then
    Result := Place;
end;

function TTabSet.HitTestClose(AX, AY: Integer): Integer;
begin
  Result := HitTest(AX, AY);
  if (Result >= 0) and not CloseRect(Result).Contains(Point(AX, AY)) then
    Result := -1;
end;

procedure TTabSet.SetTabCloseStyle(AValue: TTabCloseStyle);
begin
  if FCloseStyle = AValue then
    Exit;
  FCloseStyle := AValue;
  FHotClose := -1;
  FPressedClose := -1;
  CalcTabWidths;
  ClampScroll;
  Invalidate;
end;

procedure TTabSet.CloseTab(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FItems.Count) then
    Exit;

  { the handlers may add, move or delete tabs (a question lets messages through): the item is what is closed }
  var Item := FItems[AIndex];
  var Find := function: Integer
    begin
      Result := FItems.Count - 1;
      while (Result >= 0) and (FItems[Result] <> Item) do
        Dec(Result);
    end;

  if Assigned(FOnBeforeTabClose) then
  begin
    var Allow := True;
    FOnBeforeTabClose(Self, AIndex, Allow);
    if not Allow then
      Exit;
    AIndex := Find();
    if AIndex < 0 then
      Exit;
  end;
  if Assigned(FOnTabClose) then
  begin
    FOnTabClose(Self, AIndex);
    AIndex := Find();
    if AIndex < 0 then
      Exit;
  end;

  var WasSelected := AIndex = FTabIndex;
  if WasSelected then
    FTabIndex := -1
  else if AIndex < FTabIndex then
    Dec(FTabIndex);
  FHotIndex := -1;
  FHotClose := -1;
  FPressedClose := -1;
  ChangeHotPart(NO_PART);
  FItems.Delete(AIndex);
  ClampScroll;
  CalcTabWidths;
  UpdateHotHint;
  Invalidate;

  if not WasSelected then
    Exit;
  if FItems.Count > 0 then
  begin
    TabIndex := Max(0, AIndex - 1);
    EnsureTabVisible(FTabIndex);
  end
  else if Assigned(FOnChange) then
  begin
    var Allow := True;
    FOnChange(Self, -1, Allow);
  end;
end;

procedure TTabSet.ScrollLeft;
begin
  if FScrollOffset > 0 then
  begin
    Dec(FScrollOffset, 40);
    ClampScroll;
    CalcTabWidths;
    Invalidate;
  end;
end;

procedure TTabSet.ScrollRight;
begin
  Inc(FScrollOffset, 40);
  ClampScroll;
  CalcTabWidths;
  Invalidate;
end;

procedure TTabSet.ClampScroll;
begin
  var LMaxScroll := FTotalWidth - AvailWidth;
  if FShowLeftBtn then
  begin
    Inc(LMaxScroll, GetBtnSize);
  end;

  if FShowRightBtn then
  begin
    Inc(LMaxScroll, GetBtnSize);
  end;

  if LMaxScroll < 0 then
  begin
    LMaxScroll := 0;
  end;

  if FScrollOffset > LMaxScroll then
  begin
    FScrollOffset := LMaxScroll;
  end;

  if FScrollOffset < 0 then
  begin
    FScrollOffset := 0;
  end;

end;

procedure TTabSet.EnsureTabVisible(AIndex: Integer);
begin
  { 주의: 키로 옮기면 화면 밖 탭이 골라질 수 있다 — 끌어다 보여 주지 않으면
    사용자는 아무 일도 안 일어난 줄 안다. }
  var LRect := TabClientRect(AIndex);
  if LRect.IsEmpty then
  begin
    Exit;
  end;

  var LLeft := GetContentLeft;
  var LRight := GetContentRight;

  if LRect.Left < LLeft then
  begin
    Dec(FScrollOffset, LLeft - LRect.Left);
  end
  else
  if LRect.Right > LRight then
  begin
    Inc(FScrollOffset, LRect.Right - LRight);
  end
  else
  begin
    Exit;
  end;

  ClampScroll;
  CalcTabWidths;
  Invalidate;
end;

function TTabSet.WantKeyDlgCode: Word;
begin
  Result := DLGC_WANTARROWS;
end;

procedure TTabSet.DoEnter;
begin
  inherited;

  Invalidate;
end;

procedure TTabSet.DoExit;
begin
  inherited;

  Invalidate;
end;

procedure TTabSet.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  if FItems.Count = 0 then
  begin
    Exit;
  end;

  var LNew: Integer;
  case Key of
    VK_LEFT:
      begin
        LNew := FTabIndex - 1;
        if LNew < 0 then
        begin
          LNew := 0;
        end;
      end;

    VK_RIGHT:
      begin
        LNew := FTabIndex + 1;
        if LNew > FItems.Count - 1 then
        begin
          LNew := FItems.Count - 1;
        end;
      end;

    VK_HOME:
      begin
        LNew := 0;
      end;

    VK_END:
      begin
        LNew := FItems.Count - 1;
      end;

    VK_DELETE:
      begin
        if (FCloseStyle = tcsNone) or (Shift * [ssShift, ssCtrl, ssAlt] <> []) or (FTabIndex < 0)
          or not FItems[FTabIndex].Enabled then
          Exit;
        Key := 0;
        CloseTab(FTabIndex);
        Exit;
      end;
  else
    Exit;
  end;

  Key := 0;
  TabIndex := LNew;

  { 주의: 설정한 값이 아니라 <b>실제로 정해진</b> FTabIndex 로 맞춘다 —
    OnChange 가 거부하면 옮겨지지 않는다. }
  EnsureTabVisible(FTabIndex);
end;

procedure TTabSet.SetActiveTabColor(AValue: TColor);
begin
  if FActiveTabColor <> AValue then
  begin
    FActiveTabColor := AValue;
    Invalidate;
  end;
end;

procedure TTabSet.SetBaseLine(AValue: Boolean);
begin
  if FBaseLine <> AValue then
  begin
    FBaseLine := AValue;
    { 자리 계산은 그대로 — 가로선은 장식이라 다시 그리기만 하면 된다. }
    Invalidate;
  end;
end;

procedure TTabSet.SetInactiveTabColor(AValue: TColor);
begin
  if FInactiveTabColor <> AValue then
  begin
    FInactiveTabColor := AValue;
    Invalidate;
  end;
end;

procedure TTabSet.SetItems(AValue: TItems);
begin
  FItems.Assign(AValue);
end;

procedure TTabSet.SetPosition(AValue: TTabBarPosition);
begin
  if FPosition = AValue then
  begin
    Exit;
  end;

  FPosition := AValue;
  Invalidate;
end;

procedure TTabSet.SetMaxTabWidth(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FMaxTabWidth = AValue then
  begin
    Exit;
  end;

  FMaxTabWidth := AValue;
  CalcTabWidths;
  Invalidate;
end;

procedure TTabSet.SetTabAlign(AValue: TTabSetAlign);
begin
  if FTabAlign = AValue then
  begin
    Exit;
  end;

  FTabAlign := AValue;
  { 폭은 그대로고 <b>시작 자리</b>만 바뀐다 — CalcTabWidths 는 부를 것이 없다. }
  Invalidate;
end;

procedure TTabSet.SetTabIndent(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FTabIndent = AValue then
  begin
    Exit;
  end;

  FTabIndent := AValue;
  CalcTabWidths;
  Invalidate;
end;

procedure TTabSet.SetTabPadding(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FTabPadding = AValue then
  begin
    Exit;
  end;

  FTabPadding := AValue;
  CalcTabWidths;
  Invalidate;
end;

procedure TTabSet.SetShowFocusRect(AValue: Boolean);
begin
  if FShowFocusRect = AValue then
  begin
    Exit;
  end;

  FShowFocusRect := AValue;
  Invalidate;
end;

procedure TTabSet.SetTabStyle(AValue: TTabStyle);
begin
  if FTabStyle = AValue then
  begin
    Exit;
  end;

  FTabStyle := AValue;
  Invalidate;
end;

procedure TTabSet.SetTabIndex(AValue: Integer);
begin
  if AValue < -1 then
  begin
    AValue := -1;
  end;

  if AValue >= FItems.Count then
  begin
    AValue := FItems.Count - 1;
  end;

  { 주의: <b>바꾸는 중인 번호로 다시 세우라는 요청은 버린다</b>(아니면 EStackOverflow).
    OnChange 는 FTabIndex 를 바꾸기 <b>전</b>에 쏘므로, 그 안에서 화면을 맞추는 처리가 「탭이 아직 옛 번호다」라며 같은
    번호를 다시 세우면 OnChange 가 끝없이 되돌아온다. 곧 그 번호가 되므로 할 일이 없다. }
  if FChangingTo = AValue then
  begin
    Exit;
  end;

  if FTabIndex <> AValue then
  begin
    var LAllow := True;
    var LOuter := FChangingTo;
    FChangingTo := AValue;
    try
      if Assigned(FOnChange) then
        FOnChange(Self, AValue, LAllow);
    finally
      FChangingTo := LOuter;
    end;

    if LAllow then
    begin
      FTabIndex := AValue;

      { 주의: <b>여기서 <c>EnsureTabVisible</c> 을 부르지 않는다</b>. 목록·트리와 달리 탭 띠는 <b>코드가 세우는 시점에 폭이 아직 정해지지 않은</b>
        경우가 흔하다: 그때 끌어오면 엉뚱한 자리로 굴러가 <b>탭이 잘리고 넘김 화살표가 생긴다</b>.
        주의: 글쇠로 옮기는 <c>KeyDown</c> 은 <b>폭이 정해진 뒤</b>라 그쪽에서 부르는 것이 맞다. }
      Invalidate;
      if Assigned(FOnTabClick) then
        FOnTabClick(Self);
    end;
  end;
end;

procedure TTabSet.MetricsChanged;
begin
  inherited;
  CalcTabWidths;
  Invalidate;
end;

procedure TTabSet.CMMouseLeave(var AMsg: TMessage);
begin
  if (FHotIndex >= 0) or (FHotBtn >= 0) then
  begin
    FHotIndex := -1;
    FHotClose := -1;
    FHotBtn := -1;
    ChangeHotPart(NO_PART);
    { 주의: 나가면 힌트도 거둔다 — 남겨 두면 다른 컨트롤 위에서 옛 탭 이름이 뜬다. }
    UpdateHotHint;
    Invalidate;
  end;
end;

procedure TTabSet.DoPaintD2D(ACanvas: TD2DCanvas);

  procedure PaintClose(AIndex: Integer; AColor: TColor);
  begin
    var Place := CloseRect(AIndex);
    if not Place.IsEmpty then
      D2D.DrawCloseButton((Place.Left + Place.Right) div 2, (Place.Top + Place.Bottom) div 2, Place.Width, Sc(6),
        AIndex = FHotClose, AColor);
  end;

begin
  CalcTabWidths;

  { 핫패스 — 활성/비활성 스타일은 루프 밖에서 각 1회만 해석(탭마다 Resolve 금지). }
  var LStyleNormal := ResolvedStyle(ssNormal);
  var LStyleSelected := ResolvedStyle(ssSelected);

  { 배경 box — 미지정 시 기존 Theme('tab.bar') 폴백 = 회귀 0 }
  var LCtrlBg: TColor;
  if ResolveStyleColor(LStyleNormal.Bg, Theme('tab.bar'), LCtrlBg) then
  begin
    D2D.FillRect(ClientRect, LCtrlBg);
  end;

  { 탭 영역 }
  var LContentLeft := GetContentLeft;
  var LContentRight := GetContentRight;

  D2D.SetFont(Font.Name, Font.Size);

  { 탭 그리기 }
  var LShape := TTabStyleRenderer.DefaultParams(FTabStyle, FPosition, Sc(1.0));

  { 주의: <b>배경은 차례를 나눠 그린다 — 보통 탭 → 마우스 올린 탭 → 활성 탭</b> — 탭이 겹쳐 보이게.
    둥근 탭은 어깨 곡선이 제 칸 밖으로 나가 이웃 위에 얹힌다. 번호 순서대로 그리면 오른쪽 이웃의 배경이 활성 탭의
    오른쪽 어깨를 덮는다. 글자는 배경을 다 그린 뒤에 찍는다 — 이웃의 어깨가 글자를 덮지 않게. }
  for var LPass := 0 to 2 do
  begin
    var LX := LContentLeft - FScrollOffset;
    for var I := 0 to FItems.Count - 1 do
    begin
      var LTabLeft := LX;
      var LTabRight := LX + FTabWidths[I];
      LX := LTabRight;

      var LTabPass := 0;
      if I = FTabIndex then
      begin
        LTabPass := 2;
      end
      else
      if I = FHotIndex then
      begin
        LTabPass := 1;
      end;

      if (LTabPass <> LPass) or (LTabRight <= LContentLeft) or (LTabLeft >= LContentRight) then
      begin
        Continue;
      end;

      var LRect := Rect(Max(LTabLeft, LContentLeft), 0, Min(LTabRight, LContentRight), ClientHeight);

      { 주의: 배경 모양은 Vcl.TabStyleRenderer 가 단일 출처다 — Vcl.PageControl 과 같은 스타일 집합을
        쓴다. }
      var LOverlay := HotPartStyle('tab', I, I = FTabIndex);

      { 프로퍼티로 준 색이 시트·테마보다 우선한다(TPageControl 과 같은 규칙). 비활성 색은 hover 중이 아닐 때만. }
      if (I = FTabIndex) and (FActiveTabColor <> clNone) then
      begin
        LOverlay.Bg := FActiveTabColor;
      end
      else
      if (I <> FTabIndex) and (I <> FHotIndex) and (FInactiveTabColor <> clNone) then
      begin
        LOverlay.Bg := FInactiveTabColor;
      end;

      { 배경색은 hover 진행률만큼 흐른다(모양은 즉시 바뀐다 — 반쯤 그려진 탭은 없다). }
      TTabStyleRenderer.PaintBackground(D2D, LRect, FTabStyle,
        I = FTabIndex, I = FHotIndex, LShape, LOverlay);
    end;
  end;

  var LX := LContentLeft - FScrollOffset;
  for var I := 0 to FItems.Count - 1 do
  begin
    var LTabLeft := LX;
    var LTabRight := LX + FTabWidths[I];

    { 보이는 영역 안인지 확인 }
    if (LTabRight > LContentLeft) and (LTabLeft < LContentRight) then
    begin
      var LRect := Rect(Max(LTabLeft, LContentLeft), 0, Min(LTabRight, LContentRight), ClientHeight);
      var LTextRect := LRect;
      LTextRect.Right := Max(LTextRect.Left, Min(LTextRect.Right, LTabRight - CloseReserve));

      if I = FTabIndex then
      begin
        { 활성 탭 텍스트 — ssSelected 스타일(미지정 시 테마 text 폴백) }
        var LSelFg: TColor;
        if not ResolveStyleColor(LStyleSelected.Fg, Theme('text'), LSelFg) then
        begin
          LSelFg := Theme('text');
        end;
        { 알약은 강조색 위에 글자가 놓인다. 기본 시트의 글자색(본문색)은 정한 색으로 보지 않는다. }
        if (FTabStyle = tsPill) and (LSelFg = Theme('text')) then
        begin
          var LPill: TColor;
          ResolveStyleColor(HotPartStyle('tab', I, True).Bg, Theme('accent'), LPill);
          LSelFg := TextColorOn(LPill);
        end;
        D2D.DrawTextRect(LTextRect, FItems[I].Caption, taCenter, LSelFg, 1.0, 0, True);
        PaintClose(I, LSelFg);

        { 활성 표시 — 플랫/도크는 바, 밑줄형은 밑줄. 배경으로 활성을 나타내는 스타일에서는
          렌더러가 아무것도 그리지 않으므로 여기서 분기하지 않는다.
          주의: 이 호출이 없으면 tsFlat/tsUnderline 에서 선택 탭이 글자색으로만 갈려 사실상
            표시되지 않는다. }
        var LAccent: TColor;
        ResolveStyleColor(LStyleSelected.BorderColor, Theme('accent'), LAccent);
        TTabStyleRenderer.PaintAccent(D2D, LRect, FTabStyle, LShape, LAccent, Sc(FTabPadding));

        { 켜 두면 키보드로 왔을 때 어느 탭에 있는지 점선으로 보여 준다. 기본은 끔
          (ShowFocusRect 참조). }
        if FShowFocusRect and Focused then
        begin
          var LFocusRect := LRect;
          LFocusRect.Inflate(-MulDiv(2, CurrentPPI, 96), -MulDiv(2, CurrentPPI, 96));
          D2D.DrawFocusRect(LFocusRect, LSelFg);
        end;
      end
      else
      begin
        { 비활성 탭 — ssNormal 텍스트색(미지정 시 기존 Theme('text') 폴백 = 회귀 0) }
        var LNormFg: TColor;
        if not ResolveStyleColor(LStyleNormal.Fg, Theme('text.secondary'), LNormFg) then
        begin
          LNormFg := Theme('text.secondary');
        end;
        D2D.DrawTextRect(LTextRect, FItems[I].Caption, taCenter, LNormFg, 1.0, 0, True);
        PaintClose(I, LNormFg);
      end;
    end;

    LX := LTabRight;
  end;

  { 탭 인접 가로선(baseline) — 활성 탭 구간만 끊어 활성 탭이 콘텐츠로 이어지게 한다.
    주의: <b>탭을 그린 <u>뒤</u>에 긋는다.</b> 먼저 그으면 활성 탭의 채우기가 그 선을 덮어
      끊긴 자리가 없어진다 — 「전부 긋고 활성 탭만 끊는다」가 성립하지 않는다.
    주의: 스크롤 단추는 이 뒤에 그린다 — 선이 단추 밑으로 지나가면 단추가 띠에서 떨어져 보인다. }
  if (FTabStyle = tsLine)
     or ((FTabStyle in [tsRounded, tsCompact, tsTrapezoid]) and FBaseLine) then
  begin
    var LBaseClr: TColor;
    ResolveStyleColor(LStyleNormal.BorderColor, Theme('border'), LBaseClr);

    { 콘텐츠와 맞닿는 변 — 띠가 아래에 있으면 위쪽이다. }
    var LBaseY := 0;
    if FPosition = tbpTop then
    begin
      LBaseY := ClientHeight - 1;
    end;

    var LActive := TabClientRect(FTabIndex);

    { 주의: 크롬 탭은 <b>어깨 끝까지</b> 끊는다 — 외곽선의 어깨는 본체에서 어깨 폭만큼 바깥으로 나가 거기서 이 선과
      만난다. 칸 폭만큼만 끊으면 선이 어깨 곡선 밑을 지나 탭 안으로 파고든다. }
    if (FTabStyle in [tsRounded, tsLine, tsCompact]) and not LActive.IsEmpty then
    begin
      var LFlare := LShape.Px(LShape.ShoulderWidth) - LShape.Px(LShape.Inset);
      Dec(LActive.Left, LFlare);
      Inc(LActive.Right, LFlare);
    end;

    { 스크롤로 활성 탭이 잘리면 잘린 자리에서 끊는다(탭 영역 밖까지 선을 지우지 않는다). }
    if LActive.Left < LContentLeft then
    begin
      LActive.Left := LContentLeft;
    end;

    if LActive.Right > LContentRight then
    begin
      LActive.Right := LContentRight;
    end;

    if LActive.Right > LActive.Left then
    begin
      if LActive.Left > 0 then
      begin
        D2D.DrawHLine(0, LActive.Left, LBaseY, LBaseClr);
      end;

      if LActive.Right < ClientWidth then
      begin
        D2D.DrawHLine(LActive.Right, ClientWidth, LBaseY, LBaseClr);
      end;
    end
    else
    begin
      D2D.DrawHLine(0, ClientWidth, LBaseY, LBaseClr);
    end;
  end;

  { 좌측 스크롤 버튼 }
  if FShowLeftBtn then
  begin
    var LBtnRect := Rect(0, 0, GetBtnSize, ClientHeight);
    D2D.FillRect(LBtnRect, Theme('tab.bar'));

    var LIconColor := Theme('text');
    if FHotBtn = 0 then
    begin
      var LHover: TColor;
      if IsDarkTheme then
      begin
        LHover := $4D4D4D;
      end
      else
      begin
        LHover := $D0D0D0;
      end;

      D2D.FillRect(LBtnRect, LHover, 0.7);
    end;

    SvgIcons.Draw('chevron-left', D2D,
      LBtnRect.Left + (LBtnRect.Width - 12) div 2,
      (ClientHeight - 12) div 2, 12, LIconColor);
  end;

  { 우측 스크롤 버튼 }
  if FShowRightBtn then
  begin
    var LBtnRect := Rect(ClientWidth - GetBtnSize, 0, ClientWidth, ClientHeight);
    D2D.FillRect(LBtnRect, Theme('tab.bar'));

    var LIconColor := Theme('text');
    if FHotBtn = 1 then
    begin
      var LHover: TColor;
      if IsDarkTheme then
      begin
        LHover := $4D4D4D;
      end
      else
      begin
        LHover := $D0D0D0;
      end;

      D2D.FillRect(LBtnRect, LHover, 0.7);
    end;

    SvgIcons.Draw('chevron-right', D2D,
      LBtnRect.Left + (LBtnRect.Width - 12) div 2,
      (ClientHeight - 12) div 2, 12, LIconColor);
  end;

  { 전체 테두리 + 개별 가장자리(A1 공통 규격). Border.Visible 기본 False 이고
    BorderEdges 기본 [] 라 설정하지 않으면 렌더 결과가 종전과 같다(회귀 0). }
  DrawBorder;
  DrawBorderEdges;
end;

procedure TTabSet.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  FPressedClose := -1;
  if (AButton = mbMiddle) and (FCloseStyle <> tcsNone) then
  begin
    var Index := HitTest(AX, AY);
    if (Index >= 0) and FItems[Index].Enabled then
    begin
      CloseTab(Index);
      UpdateHot(AX, AY);
    end;
    Exit;
  end;
  if AButton <> mbLeft then
    Exit;

  { 스크롤 버튼 클릭 }
  if FShowLeftBtn and (AX < GetBtnSize) then
  begin
    ScrollLeft;
    Exit;
  end;

  if FShowRightBtn and (AX >= ClientWidth - GetBtnSize) then
  begin
    ScrollRight;
    Exit;
  end;

  { the close button closes when the mouse comes up on it: pressing it does not select the tab }
  FPressedClose := HitTestClose(AX, AY);
  if FPressedClose >= 0 then
    Exit;

  { 탭 클릭 }
  var LIdx := HitTest(AX, AY);
  if (LIdx >= 0) and FItems[LIdx].Enabled then
    TabIndex := LIdx;
end;

procedure TTabSet.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  UpdateHot(AX, AY);
end;

procedure TTabSet.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton <> mbLeft then
    Exit;
  var Pressed := FPressedClose;
  FPressedClose := -1;
  if (Pressed >= 0) and (HitTestClose(AX, AY) = Pressed) then
  begin
    CloseTab(Pressed);
    UpdateHot(AX, AY);
  end;
end;

procedure TTabSet.UpdateHot(AX, AY: Integer);
begin
  var LNewHot := HitTest(AX, AY);
  var LNewBtn := -1;

  if FShowLeftBtn and (AX < GetBtnSize) then
    LNewBtn := 0
  else
  if FShowRightBtn and (AX >= ClientWidth - GetBtnSize) then
    LNewBtn := 1;

  if (LNewHot <> FHotIndex) or (LNewBtn <> FHotBtn) then
  begin
    FHotIndex := LNewHot;
    FHotBtn := LNewBtn;
    ChangeHotPart(LNewHot);   { 탭 인덱스가 곧 부분 ID — "없음"인 -1 이 NO_PART 와 맞는다 }
    UpdateHotHint;
    Invalidate;
  end;

  { after the tab: a button shown only under the mouse is there once its tab is the hot one }
  var NewClose := HitTestClose(AX, AY);
  if NewClose <> FHotClose then
  begin
    FHotClose := NewClose;
    Invalidate;
  end;
end;

procedure TTabSet.UpdateHotHint;
begin
  { 주의: <b>줄인 글자는 어딘가에서 온전히 읽혀야 한다.</b> <c>…</c> 로 줄이는 것은 자리를
    아끼는 일이지 <b>이름을 지우는</b> 일이 아니다 — 「원가족(외가 3대)」과 「원가족(친가
    3대)」이 둘 다 「원가족(외…」로 보이면 탭이 구별을 못 한다.
    주의: <b>줄어들지 않은 탭에는 힌트를 두지 않는다</b> — 보이는 글자를 그대로 되풀이하는
    말풍선은 가리기만 한다. }
  var LHint := '';

  if (FHotIndex >= 0) and (FHotIndex < FItems.Count)
    and (FHotIndex <= High(FTabWidths)) then
  begin
    var LCaption := FItems[FHotIndex].Caption;
    if MeasureTextWidth(LCaption) + Sc(FTabPadding) * 2 + CloseReserve > FTabWidths[FHotIndex] then
    begin
      LHint := LCaption;
    end;
  end;

  if Hint <> LHint then
  begin
    Hint := LHint;
    { 주의: 힌트를 <b>지금</b> 새로 띄우게 한다. 탭 사이를 옮겨 다닐 때 창이 이미 떠 있으면
      VCL 은 글만 바뀐 것을 알아채지 못하고 옛 글을 계속 보인다. }
    Application.CancelHint;
  end;

  { 주의: <c>ShowHint</c> 는 건드리지 않는다 — 여기서 끄면 <c>ParentShowHint</c> 연결이
    끊겨 그 뒤로 부모 설정을 따라가지 않는다. 힌트가 비면 VCL 이 알아서 안 띄운다. }
end;

function TTabSet.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  Result := True;
  if AWheelDelta > 0 then
    ScrollLeft
  else
    ScrollRight;
end;

procedure TTabSet.Resize;
begin
  inherited;
  ClampScroll;
  CalcTabWidths;

  // 주의: 통째로 다시 그린다 — Windows 는 넓어질 때 새로 드러난 띠만 무효화한다. 오른쪽 정렬 탭은 폭이 바뀌면 자리가
  //   통째로 옮겨 가므로, 옛 자리에 그려 둔 것(옆 판의 경계선 등)이 잔상으로 남는다.
  Invalidate;
end;

function TTabSet.TabClientRect(AIndex: Integer): TRect;
begin
  Result := TRect.Empty;
  if (AIndex < 0) or (AIndex >= FItems.Count) or (AIndex > High(FTabWidths)) then
  begin
    Exit;
  end;

  var LX := GetContentLeft - FScrollOffset;
  for var I := 0 to AIndex - 1 do
  begin
    LX := LX + FTabWidths[I];
  end;

  Result := Rect(LX, 0, LX + FTabWidths[AIndex], ClientHeight);
end;

function TTabSet.UIARole: TUIARole;
begin
  Result := urTab;
end;

function TTabSet.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TTabSet.UIAValue: string;
begin
  // 탭셋 자체는 단일 Value 를 갖지 않는다(선택된 탭 캡션은 항목 프래그먼트의 Name).
  Result := '';
end;

function TTabSet.UIASelectionKey: NativeInt;
begin
  Result := FTabIndex;
end;

function TTabSet.UIAPatterns: TUIAPatterns;
begin
  Result := [upSelection];
end;

function TTabSet.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TTabSet.UIAInvoke;
begin
  // 탭셋 루트는 Invoke 대상 아님(no-op).
end;

function TTabSet.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TTabSet.UIAToggle;
begin
  // no-op.
end;

function TTabSet.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TTabSet.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TTabSet.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
begin
  Result := nil;
  if FItems.Count = 0 then
  begin
    Exit;
  end;

  // CalcTabWidths 는 Paint/Resize/ItemsChanged 경로에서 이미 호출되지만, UIA 조회 시점에
  // 폭 배열이 비어있을 가능성(초기 표시 전)을 방어하기 위해 재계산한다.
  CalcTabWidths;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to FItems.Count - 1 do
    begin
      var LClientRect := TabClientRect(I);
      var LTopLeft := ClientToScreen(LClientRect.TopLeft);
      var LBotRight := ClientToScreen(LClientRect.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urTabItem;
      LElement.Name := FItems[I].Caption;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
      LElement.Patterns := [upSelectionItem, upInvoke];
      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := (I = FTabIndex);
      LElement.Enabled := FItems[I].Enabled;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);

      { a shown close button is a button inside its tab, as in TPageControl }
      var Place := CloseRect(I);
      if not Place.IsEmpty then
      begin
        var Button := Default(TUIAElement);
        Button.Id := CCloseIdBase + I;
        Button.Role := urButton;
        Button.Name := SLangDef('tab.close', '닫기');
        Button.Bounds := TRect.Create(ClientToScreen(Place.TopLeft), ClientToScreen(Place.BottomRight));
        Button.Patterns := [upInvoke];
        Button.Row := -1;
        Button.Col := -1;
        Button.Enabled := True;
        Button.Level := -1;
        Button.ParentId := I;
        LList.Add(Button);
      end;
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TTabSet.UIAElementInvoke(const AId: Integer);
begin
  if AId >= CCloseIdBase then
  begin
    if ShowsClose(AId - CCloseIdBase) then
      CloseTab(AId - CCloseIdBase);
    Exit;
  end;

  // 탭 활성화: 선택과 동일(탭은 클릭 즉시 전환).
  if (AId < 0) or (AId >= FItems.Count) or not FItems[AId].Enabled then
  begin
    Exit;
  end;

  TabIndex := AId;
end;

procedure TTabSet.UIAElementSelect(const AId: Integer);
begin
  if (AId < 0) or (AId >= FItems.Count) or not FItems[AId].Enabled then
  begin
    Exit;
  end;

  TabIndex := AId;
end;

procedure TTabSet.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 탭 항목은 확장/축소 개념 없음(no-op).
end;

function TTabSet.UIASelected: Boolean;
begin
  // 탭셋 루트는 선택 항목형 컨트롤 아님(Selection 컨테이너).
  Result := False;
end;

procedure TTabSet.UIASelectSelf;
begin
  // no-op.
end;

procedure TTabSet.UIAElementToggle(const AId: Integer);
begin
  // 탭 항목은 체크 토글 개념 없음(no-op).
end;

function TTabSet.UIARange: TUIARange;
begin
  // 탭셋은 RangeValue 패턴 미지원(Selection 패턴 사용) — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TTabSet.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TTabSet.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TTabSet.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
