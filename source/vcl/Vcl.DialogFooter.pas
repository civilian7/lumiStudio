/// <summary>
///   Dialog bottom button panel. Handles common button combinations as options.
/// </summary>
/// <remarks>
///   Usage example:
///     FFooter := TDialogFooter.Create(Self, [dbOK, dbCancel, dbTest]);
///     FFooter.OnClick := MapEvent(FFooter, procedure(ABtn: TDialogButton)
///       begin
///         if ABtn = dbTest then DoTest;
///       end);
///
///   Warning: for OK, Cancel, Close, Yes and No the footer gives the <c>ModalResult</c> — do not set it by hand.
///   Repeating that case per dialog and missing one means pressing OK does not close the window (neither the compiler
///   nor gates catch it).
///   <c>dbApply</c>, <c>dbTest</c> and <c>dbSave</c> are buttons that work with the window left open, so none is
///   given.
///
///   Warning: if you need to validate then refuse, revert in the handler:
///     if not Valid then ModalResult := mrNone;
///   (<c>TButton.DoClick</c> sets it before <c>OnClick</c>, so the handler wins — the same order as VCL
///    <c>TCustomButton</c>.)
///
///   Warning: to report the reason and also focus that box, put the rule in the form's <c>OnValidate</c> — OK and
///   Yes pass through it before closing, and if it fails the window stays (<c>TCustomForm.ValidateAccept</c>). For a
///   single box's rule (<c>Required</c>, <c>Rule</c>), <c>BtnOK.Validates := True</c> is enough.
/// </remarks>
unit Vcl.DialogFooter;

interface

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.SysUtils,
  System.Classes,
  Winapi.Messages,   { CM_CONTROLLISTCHANGE — rearrange when children attach and detach }
  Vcl.Buttons,
  Vcl.Direct2D,
  Vcl.Labels,
  Vcl.Panel,
  Vcl.Themes,
  Vcl.WinControls;   { last: TAnchors is Vcl.Base.Controls' (System.UITypes has one too) }
{$ENDREGION}

type
  /// <summary>
  ///   Dialog button kind
  /// </summary>
  TDialogButton = (
    dbOK,         // OK (Default, right)
    dbCancel,     // Cancel (Cancel, far right)
    dbApply,      // Apply (Default, right)
    dbClose,      // Close (Cancel, far right)
    dbTest,       // Test (left)
    dbSave,       // Save (left)
    dbYes,        // Yes (Default, right)
    dbNo          // No (right)
  );

  /// <summary>
  ///   Set of dialog buttons
  /// </summary>
  TDialogButtons = set of TDialogButton;

  /// <summary>
  ///   Button click event. The kind of the pressed button comes as an argument.
  /// </summary>
  TDialogButtonClick = procedure(AButton: TDialogButton) of object;

  /// <summary>Anonymous method with the same arguments as <see cref="TDialogButtonClick"/> — attach with <see cref="MapEvent"/>.</summary>
  TDialogButtonClickProc = reference to procedure(AButton: TDialogButton);

  /// <summary>
  ///   Dialog bottom button panel
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TDialogFooter = class(TPanel)
  private
    FBtnApply: TButton;
    FBtnCancel: TButton;
    FBtnClose: TButton;
    FBtnNo: TButton;
    FBtnOK: TButton;
    FBtnSave: TButton;
    FBtnTest: TButton;
    FBtnYes: TButton;
    FButtons: TDialogButtons;
    FOnClick: TDialogButtonClick;
    FSideMargin: Integer;
    FSizeGrip: Boolean;
    FLayingOut: Boolean;

    { Remaining time of a self-closing dialog — after the left buttons. nil if never shown. }
    FLblCountdown: TLabel;
    { Room left between the left and right buttons at the last layout }
    FFreeLeft: Integer;
    FFreeRight: Integer;

    /// <summary>Puts the remaining time in the empty space.</summary>
    /// <returns>False if there is no room or it overlaps what the host placed.</returns>
    function  PlaceCountdown: Boolean;
    /// <summary>Sets the left and right margins — in order: given value > host body > density default.</summary>
    function  ResolveSideMargin(ADefault: Integer): Integer;
    /// <summary>Width the body controls are actually indented (this footer's coordinates, pixels). -1 if it cannot be measured.</summary>
    function  MeasuredContentInset: Integer;
    procedure SetSideMargin(AValue: Integer);
    procedure AssignTabOrder;
    /// <summary>After layout, renumbers the tab order by actual <c>Left</c> order.</summary>
    procedure AssignTabOrderByPosition;
    /// <summary>Whether inside the bottom-right grip (16px square at 96 DPI).</summary>
    function  IsInGripArea(AX, AY: Integer): Boolean;
    procedure SetSizeGrip(AValue: Boolean);
    procedure WMSetCursor(var AMsg: TWMSetCursor); message WM_SETCURSOR;
    /// <summary>Whether it is a default button the footer made itself (otherwise the host added it).</summary>
    function  IsStandardButton(AButton: TButton): Boolean;
    procedure CMControlListChange(var AMsg: TMessage); message CM_CONTROLLISTCHANGE;
    procedure BuildButtons;
    procedure HandleClick(Sender: TObject);
    /// Re-lays out the footer height and button sizes and places for the current density.
    procedure RelayoutForDensity;
    procedure DoRelayoutForDensity;
  protected
    /// <summary>
    ///   Lays out once more after the form file is fully read.
    /// </summary>
    /// <remarks>
    ///   Warning: buttons dragged on in the designer are streamed after the footer is created — laying out only at
    ///   creation would leave those buttons at their design coordinates.
    /// </remarks>
    procedure Loaded; override;

    /// <summary>Re-lays out the row when a button's size changes (e.g. widened by a caption change).</summary>
    /// <remarks>
    ///   Warning: hosts usually change captions after creating the footer. Buttons widen holding their left edge, so
    ///   without re-laying out the right button goes past the margin to the window edge and widths become uneven.
    /// </remarks>
    procedure ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl); override;

    /// <summary>
    ///   Re-lays out the button row whenever the width changes.
    /// </summary>
    /// <remarks>
    ///   Warning: leaving it to anchors eats the spacing ("확인" and "취소" stick together with no gap).
    ///    <c>BuildButtons</c> places them by the <c>ClientWidth</c> at that time and sets <c>akRight</c>, and if the
    ///    footer realigns with its parent while children are attached one by one, each button gets a different anchor
    ///    base width — then on widening the push differs and the gap shrinks (a 10px gap becomes 0px).
    ///   Warning: moreover <c>RelayoutForDensity</c> runs once, before the buttons are made, when <c>Density</c> is
    ///    given in the constructor (<c>Loaded</c> comes only when streamed from a form file). If not re-laid out
    ///    here, the code that makes widths uniform never runs.
    ///   Warning: it does not recurse, because assigning the same height again does not raise <c>Resize</c> again.
    /// </remarks>
    procedure Resize; override;

    /// <summary>
    ///   On attaching to the parent, takes back the bottom margin under it — the footer is a strip touching the
    ///   bottom.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>TDialog.ContentPadding</c> (default 8) applies on all sides and also remains under the footer at
    ///    the bottom. The footer's internal top and bottom margins are symmetric at 10/10, but without taking it back
    ///    the screen shows 10 above and 18 below — the buttons look shifted up.
    ///   Warning: left, right and top margins are not touched — the body uses them.
    /// </remarks>
    procedure SetParent(AParent: TWinControl); override;

    /// <summary>Pressing the grip hands off to the parent form's bottom-right resizing (<c>WM_SYSCOMMAND SC_SIZE</c>).</summary>
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    /// <summary>After painting the panel, draws the dot triangle at the bottom right if <c>SizeGrip</c>.</summary>
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    /// <summary>When density is set or changed, the footer narrows with it.</summary>
    /// <param name="ADensity">Resolved density.</param>
    /// <remarks>
    ///   Warning: values change only for <c>cdCompact</c>. Leaving existing dimensions as is for other densities is so
    ///   as not to touch the look of all dialogs already up — an unverifiable change is not spread across the app.
    /// </remarks>
    procedure ApplyDensity(ADensity: TDensity); override;
  public
    /// <param name="AOwner">
    ///   Owner (also set as Parent if it is a TWinControl)
    /// </param>
    constructor Create(AOwner: TComponent; AButtons: TDialogButtons); reintroduce;

    /// <summary>
    ///   Adds an arbitrary button on the left of the footer (auxiliary actions such as clear or revert).
    /// </summary>
    /// <param name="ACaption">Button text.</param>
    /// <param name="AOnClick">Handler to call when pressed.</param>
    /// <returns>The created button. Icons and the like can be adjusted afterwards.</returns>
    /// <remarks>
    ///   Warning: it goes on the left, not the right where OK/Cancel are — if buttons that close the window and
    ///   buttons that change content are in the same place, windows get closed by mistake.
    ///   <para>The footer sets width, height, spacing and vertical centering to match density. <c>SetBounds</c>
    ///   values set by the caller are overwritten — only so does it line up with the other buttons even when density
    ///   changes or translations grow.</para>
    ///   <para>Warning: dragging a button onto the footer in the form designer does the same — the footer chains all
    ///   of its child buttons other than the 8 defaults on the left. This method is just the way to do the same from
    ///   code.</para>
    /// </remarks>
    function AddLeftButton(const ACaption: string; AOnClick: TNotifyEvent): TButton; overload;

    /// <summary>Adds a named auxiliary button on the left.</summary>
    /// <param name="AName">Component name — becomes the UIA AutomationId (e.g. <c>'btnDelete'</c>).
    ///   The owner is the footer, so it must not clash with the footer's default button names (<c>btnOK</c>,
    ///   <c>btnSave</c> …).</param>
    /// <param name="ACaption">Button text.</param>
    /// <param name="AOnClick">Handler to call when pressed.</param>
    /// <returns>The created button.</returns>
    /// <exception cref="EComponentError">When the footer already has a component of the same name.</exception>
    function AddLeftButton(const AName, ACaption: string; AOnClick: TNotifyEvent): TButton; overload;

    /// <summary>Re-lays out the button places. Call after hiding or showing a button.</summary>
    /// <remarks>
    ///   Warning: the footer cannot know of changes to a child's <c>Visible</c>. VCL sends
    ///   <c>CM_VISIBLECHANGED</c> only to the control itself, and for an unaligned child the parent gets no rearrange
    ///   request. So after hiding, the host must call this so the remaining buttons fill the gap.
    ///   <para>Warning: on density, <c>.dfm</c> load and child addition the footer calls it itself — this method is
    ///   only for toggling <c>Visible</c>.</para>
    /// </remarks>
    procedure Relayout;

    /// <summary>Shows the remaining time of a self-closing dialog in the space after the left buttons (called by <c>TDialog.Timeout</c>).</summary>
    /// <param name="AText">Text to show. Empty erases it.</param>
    /// <returns>False if there was not enough room to show it — the caller shows it elsewhere.</returns>
    function ShowCountdown(const AText: string): Boolean;

    /// <summary>Left and right margin of the button row (at 96 DPI). <c>-1</c> matches the body.</summary>
    /// <remarks>
    ///   Warning: the default <c>-1</c> matches the host's <c>ContentPadding</c> if the host is a <c>TDialog</c>,
    ///   otherwise the density default (10/14/16) — so that the buttons do not look inset further than the body.
    ///   Warning: giving <c>0</c> or more wins.
    /// </remarks>
    property SideMargin: Integer read FSideMargin write SetSideMargin default -1;

    /// <summary>
    ///   Button references (direct access when needed)
    /// </summary>
    property BtnApply: TButton read FBtnApply;
    /// <summary>Cancel button. nil if <c>Buttons</c> has no <c>dbCancel</c>.</summary>
    /// <remarks>Warning: buttons are created according to <c>Buttons</c> — check with <c>Assigned</c> before use.</remarks>
    property BtnCancel: TButton read FBtnCancel;
    /// <summary>Close button. nil if <c>Buttons</c> has no <c>dbClose</c>.</summary>
    /// <remarks>Warning: buttons are created according to <c>Buttons</c> — check with <c>Assigned</c> before use.</remarks>
    property BtnClose: TButton read FBtnClose;
    /// <summary>No button. nil if <c>Buttons</c> has no <c>dbNo</c>.</summary>
    /// <remarks>Warning: buttons are created according to <c>Buttons</c> — check with <c>Assigned</c> before use.</remarks>
    property BtnNo: TButton read FBtnNo;
    /// <summary>OK button. nil if <c>Buttons</c> has no <c>dbOK</c>.</summary>
    /// <remarks>Warning: buttons are created according to <c>Buttons</c> — check with <c>Assigned</c> before use.</remarks>
    property BtnOK: TButton read FBtnOK;
    /// <summary>Save button. nil if <c>Buttons</c> has no <c>dbSave</c>.</summary>
    /// <remarks>Warning: buttons are created according to <c>Buttons</c> — check with <c>Assigned</c> before use.</remarks>
    property BtnSave: TButton read FBtnSave;
    /// <summary>Test button. nil if <c>Buttons</c> has no <c>dbTest</c>.</summary>
    /// <remarks>Warning: buttons are created according to <c>Buttons</c> — check with <c>Assigned</c> before use.</remarks>
    property BtnTest: TButton read FBtnTest;
    /// <summary>Yes button. nil if <c>Buttons</c> has no <c>dbYes</c>.</summary>
    /// <remarks>Warning: buttons are created according to <c>Buttons</c> — check with <c>Assigned</c> before use.</remarks>
    property BtnYes: TButton read FBtnYes;

    /// <summary>
    ///   Button click event. Tell which button by AButton.
    /// </summary>
  published
    { Btn* are read-only child component references, not streamed (kept public above).
      The only things worth setting in the designer are the click handler and the grip. }
    /// <summary>
    ///   True draws a resize grip (dot triangle) at the bottom right, and dragging it resizes the parent form. Default
    ///   False.
    /// </summary>
    /// <remarks>
    ///   Warning: opt-in — a grip on a fixed-size dialog (<c>bsDialog</c>) would lie. Turn it on only when the form is
    ///   <c>bsSizeable</c> and the content stretches. Same shape and behavior as the status bar
    ///   (<c>TStatusBar.SizeGrip</c>). The right buttons move inward by the grip's room.
    /// </remarks>
    property SizeGrip: Boolean read FSizeGrip write SetSizeGrip default False;
    /// <summary>
    ///   Reports which button was pressed. The kind of pressed button is passed as a handler argument.
    /// </summary>
    property OnClick: TDialogButtonClick read FOnClick write FOnClick;
  end;

resourcestring
  { Only words not in System.CommonStrings (including ones that cannot be merged with it because the spelling differs)
    are kept here.
    Warning: SDialogFooterBtnNo — System.CommonStrings.SCommonNo is spelled '아니요', which differs, so merging as is
    would change the Korean screens (violation of an invariant rule). }
  SDialogFooterBtnNo = '아니요(&N)';
  SDialogFooterBtnTest = '연결 테스트(&T)';
  { Warning: concatenating at run time like <c>SRes(@SCommonApply) + '(&A)'</c> leaves the Korean-style parenthesized
    accelerator after the translation (English "Apply"), giving "Apply(A)" — accelerator conventions differ per
    language (English uses the <c>&Apply</c> prefix form, Korean the '적용(&A)' suffix form), so a complete caption
    per language is kept as lang keys (common.apply/common.save), and this value is a fallback used only when that key
    is missing. }
  SDialogFooterBtnApply = '적용(&A)';
  SDialogFooterBtnSave = '저장(&S)';

/// <summary>Converts a lambda into a <see cref="TDialogButtonClick"/> (the footer's <c>OnClick</c>).</summary>
/// <param name="AOwner">Owner of the adapter holding the lambda — usually the footer itself. The lambda is released when the owner is freed.</param>
/// <param name="AProc">Lambda to call.</param>
/// <returns>Method pointer to assign to the event property.</returns>
function MapEvent(AOwner: TComponent; const AProc: TDialogButtonClickProc): TDialogButtonClick; overload;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.Generics.Defaults,
  System.Math,
  Winapi.Windows,
  Vcl.WinForms,
  System.CommonStrings,
  Vcl.Forms,
  System.Lang,
  Vcl.ControlEvents;
{$ENDREGION}

type
  { 람다 하나를 쥐고 TDialogButtonClick 로 내놓는 어댑터 — Vcl.ControlEvents.MapEvent 와 같은 짜임(주인과 함께 해제). }
  TDialogButtonClickAdapter = class(TComponent)
  public
    Proc: TDialogButtonClickProc;
    procedure Invoke(AButton: TDialogButton);
  end;

procedure TDialogButtonClickAdapter.Invoke(AButton: TDialogButton);
begin
  // 주의: 지역 변수로 붙잡고 부른다 — 람다가 주인을 해제해도 도는 클로저는 산다.
  var LProc := Proc;
  LProc(AButton);
end;

function MapEvent(AOwner: TComponent; const AProc: TDialogButtonClickProc): TDialogButtonClick;
begin
  Result := nil;
  if Assigned(AProc) then
  begin
    MapEventCheckOwner(AOwner);
    var LAdapter := TDialogButtonClickAdapter.Create(AOwner);
    LAdapter.Proc := AProc;
    Result := LAdapter.Invoke;
  end;
end;

const
  { 주의: 기본값은 <b>고밀도(compact)</b> 다 — 라이브러리 전역 기본(ControlDensity)과 같은 자리에
    서게 한다. 밀도가 해석되면 RelayoutForDensity 가 그 단계 값으로 다시 잡지만, 해석 전
    한 프레임 동안에도 넉넉한 모습이 보였다가 줄어드는 일이 없어야 한다.
    (normal 단계 값은 아래 case 문의 csMedium 에 있다.) }
  FOOTER_HEIGHT = 44;   { 단추 24 + 위아래 10 — RelayoutForDensity 의 고밀도 값과 같다 }
  BTN_WIDTH = 78;
  BTN_HEIGHT = 24;
  MARGIN = 10;
  { 주의: 단추 사이 간격은 10 이다 — 16 은 너무 벌어져 보인다. 좁히면 나란히 선 두 단추가 하나의 분할 버튼처럼 읽혀 누르려던 것과
    다른 쪽을 누르게 되므로 <b>바깥 여백(MARGIN)보다 좁게는 내리지 않는다</b>.
    아래 밀도별 값(LGp)도 함께 움직여야 한다 — 한쪽만 고치면 밀도가 해석되는
    순간 간격이 도로 바뀐다. }
  GAP = 10;
  { 사이즈 그립 — 상태바(TStatusBar)와 같은 값. 예약 폭은 오른쪽 단추를 안쪽으로 미는 양, 히트는 우하단 사각. }
  GRIP_RESERVE = 14;
  GRIP_HIT = 16;

{$REGION 'TDialogFooter'}

constructor TDialogFooter.Create(AOwner: TComponent; AButtons: TDialogButtons);
begin
  { 주의: -1 = 「본문에 맞춘다」. SideMargin 프로퍼티 주석 참조. }
  FSideMargin := -1;

  inherited Create(AOwner);
  KeepsPlace := True;

  if AOwner is TWinControl then
    Parent := TWinControl(AOwner);

  FButtons := AButtons;
  Align := alBottom;
  Height := FOOTER_HEIGHT;
  BorderEdges := [beTop];

  {
    주의: <b>푸터는 늘 고밀도다.</b> 밀도를 폼에서 물려받게 두면, 폼이 밀도를 지정하지 않은
      대화상자에서만 단추 줄이 헐렁해져 <b>같은 앱 안에서 창마다 다르게</b> 보였다.
      단추 줄은 내용이 아니라 <b>테두리</b>이므로 어느 창에서든 같은 두께여야 한다.
      더 넉넉하게 두고 싶으면 만든 뒤에 <c>Density</c> 를 직접 바꾼다.
  }
  Density := cdCompact;

  BuildButtons;
end;

procedure TDialogFooter.ApplyDensity(ADensity: TDensity);
begin
  inherited;
  RelayoutForDensity;
end;

function TDialogFooter.ResolveSideMargin(ADefault: Integer): Integer;
begin
  { 앱이 직접 정했으면 그것이 이긴다. }
  if FSideMargin >= 0 then
  begin
    Exit(MulDiv(FSideMargin, CurrentPPI, 96));
  end;

  Result := ADefault;

  { 주의: <b>본문이 실제로 놓인 자리를 먼저 잰다.</b> 대화상자 대부분은 <c>ContentPadding</c> 이 아니라 본문 안에서 제 상수로
    들여쓴다(글꼴 16, 예외·입력·설정 …). 아래의 짐작(ContentPadding·밀도 상수)만 쓰면 단추가 본문보다 바깥으로 나가
    오른쪽 여백이 본문보다 좁아 보였다. }
  var LMeasured := MeasuredContentInset;
  if LMeasured > 0 then
  begin
    Exit(LMeasured);
  end;

  var LForm := Vcl.WinForms.GetParentForm(Self);
  if not (LForm is TDialog) then
  begin
    Exit;
  end;

  var LPanel := TDialog(LForm).ContentPanel;
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  { 주의: <b><c>ContentPadding = 0</c> 은 「본문이 창 끝까지 간다」는 뜻이 아니다.</b>
    「여백은 내가 직접 넣겠다」는 뜻이고, 실제로 그런 다이얼로그가 여럿이다 — 예외·입력·
    설정·가져오기·웹뷰… 전부 <c>ContentPadding := 0</c> 으로 두고 본문 <b>안쪽</b>에서
    제 상수(<c>Sc(MARGIN)</c> 등)만큼 들여쓴다. 그 안쪽 여백은 여기서 <b>볼 수 없다</b>.
    주의: 그래서 그때 재면 0 이 나오고, 단추가 창 오른쪽 끝에 달라붙는다.
    모르는 값을 0 으로 단정하느니 밀도 기본값으로 두는 편이 낫다 — 맞추려다 <b>없애는</b>
    것이 가장 나쁜 결말이다. }
  if TDialog(LForm).ContentPadding <= 0 then
  begin
    Exit;
  end;

  { 주의: 본문의 <b>실제 왼쪽 자리</b>를 이 푸터의 좌표로 옮겨 온다. <c>ContentPanel</c> 이
    테두리(<c>DIALOG_BORDER</c>)만큼 안쪽에 있을 수 있으므로 상수를 더하지 않고
    <b>재서</b> 쓴다 — 그 값이 바뀌어도 따라간다. }
  var LContentLeft := LPanel.ClientToScreen(Point(0, 0)).X
    + TDialog(LForm).ContentPadding * CurrentPPI div 96;
  var LSelfLeft := ClientToScreen(Point(0, 0)).X;

  var LWanted := LContentLeft - LSelfLeft;

  { 0 이하이거나 터무니없이 큰 값은 배치가 아직 안 잡힌 것이다 — 그때는 기본값을 쓴다.
    주의: <b>0 을 받아들이지 않는다.</b> 여백 0 은 어떤 밀도에서도 뜻이 없고, 「아직 못 쟀다」와
    구분되지도 않는다(위 ContentPadding 주석과 같은 결함의 다른 얼굴). }
  if (LWanted > 0) and (LWanted < ClientWidth div 3) then
  begin
    Result := LWanted;
  end;
end;

function TDialogFooter.MeasuredContentInset: Integer;
var
  LSelfLeft: Integer;
  LBorder: Integer;
  LBest: Integer;

  { 보이는 컨트롤마다 왼쪽 끝을 재어 가장 작은 들여쓰기를 고른다. 창 끝에 붙은 것(정렬된 본문 판, 머리 띠)과 테두리만큼만 들어간
    것은 여백이 아니므로 건너뛴다. }
  procedure Walk(AParent: Vcl.Base.Controls.TControl);
  begin
    for var I := 0 to AParent.ControlCount - 1 do
    begin
      var LChild := AParent.Controls[I];
      if (LChild = Self) or not LChild.Visible then
      begin
        Continue;
      end;

      var LInset := AParent.ClientToScreen(Point(LChild.Left, LChild.Top)).X - LSelfLeft;
      if (LInset > LBorder) and ((LBest < 0) or (LInset < LBest)) then
      begin
        LBest := LInset;
      end;

      Walk(LChild);
    end;
  end;

begin
  Result := -1;

  var LForm := Vcl.WinForms.GetParentForm(Self);
  if not Assigned(LForm) then
  begin
    Exit;
  end;

  LSelfLeft := ClientToScreen(Point(0, 0)).X;
  LBorder := MulDiv(4, CurrentPPI, 96);
  LBest := -1;
  Walk(LForm);

  { 터무니없이 큰 값은 배치가 아직 안 잡힌 것이다 }
  if (LBest > 0) and (LBest < ClientWidth div 3) then
  begin
    Result := LBest;
  end;
end;

procedure TDialogFooter.SetSideMargin(AValue: Integer);
begin
  if FSideMargin = AValue then
  begin
    Exit;
  end;

  FSideMargin := AValue;
  RelayoutForDensity;
end;

procedure TDialogFooter.SetParent(AParent: TWinControl);
begin
  inherited SetParent(AParent);

  { 설계 의도는 선언부 주석 참조 }
  if Assigned(AParent) and (AParent.Padding.Bottom > 0) then
  begin
    AParent.Padding.Bottom := 0;
  end;
end;

procedure TDialogFooter.Loaded;
begin
  inherited;
  RelayoutForDensity;
end;

procedure TDialogFooter.Resize;
begin
  inherited;

  { 설계 의도는 선언부 주석 참조 }
  if not (csLoading in ComponentState) then
  begin
    RelayoutForDensity;
  end;
end;

procedure TDialogFooter.CMControlListChange(var AMsg: TMessage);
begin
  inherited;

  { 자식이 붙거나 떨어지면 왼쪽 줄을 다시 잇는다 — 런타임에 버튼을 더해도 같은 자리에 선다.
    주의: 읽는 중에는 건너뛴다. 자식이 하나씩 붙을 때마다 배치하면 헛일이고, Loaded 가 마지막에
      한 번 제대로 잡는다. }
  if csLoading in ComponentState then
  begin
    Exit;
  end;

  RelayoutForDensity;
end;

procedure TDialogFooter.ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl);
begin
  inherited;

  if not (AChild is TButton) or (ComponentState * [csLoading, csDestroying] <> []) then
  begin
    Exit;
  end;

  RelayoutForDensity;
end;

procedure TDialogFooter.RelayoutForDensity;
begin
  // 배치가 단추 자리를 옮기면 ChildBoundsChanged 로 다시 온다 — 그 되돌이는 건너뛴다.
  if FLayingOut then
  begin
    Exit;
  end;

  FLayingOut := True;
  try
    DoRelayoutForDensity;
  finally
    FLayingOut := False;
  end;
end;

procedure TDialogFooter.DoRelayoutForDensity;
begin
  { 주의: 밀도 <b>전 단계</b>를 여기서 처리한다 — compact 가 아닐 때 그냥 빠져나가면
    밀도를 올려도 푸터만 그대로라 본문과 리듬이 어긋난다. 버튼 높이는 밀도→크기 단계에서 오고, 나머지 치수는
    그 단계에 맞춰 함께 움직인다. }
  var LSize := DensityToSize(ResolvedDensity);
  var LBtnHeight := ControlHeightFor(LSize, ControlPPI);

  // 주의: 최소 폭은 넉넉히 잡는다. 글자는 PreferredWidth 가 지켜 주지만, 짧은 캡션에서
  // 버튼이 옹색해 보이지 않으려면 바닥이 필요하다.
  var LBtnW := 88;
  var LMar := 10;
  var LGp := 10;
  // 주의: 위아래 여백. 푸터 높이 = 단추 높이 + 이 값 × 2 다 — 단추가 띠에 꽉 차 보이면
  // 대화상자 바닥이 답답해진다(고밀도 36 → 44).
  var LPad := 10;

  case LSize of
    csMedium:
      begin
        LBtnW := 96;
        LMar := 14;
        LGp := 12;
        LPad := 13;
      end;

    csLarge:
      begin
        LBtnW := 96;
        LMar := 16;
        LGp := 14;
        LPad := 16;
      end;
  end;

  var LBtnWidth := MulDiv(LBtnW, CurrentPPI, 96);
  var LGap := MulDiv(LGp, CurrentPPI, 96);
  var LPadding := MulDiv(LPad, CurrentPPI, 96);

  { 주의: <b>좌우 여백은 <u>본문에 맞춘다</u>.</b> 여기 상수(10/14/16)와 본문의
    <c>TDialog.ContentPadding</c>(8)은 서로를 모르는 두 값이라, 상수를 쓰면 <b>단추가 본문보다
    안쪽으로 들어간다</b>.
    주의: 푸터의 부모는 <c>ContentPanel</c> 이 아니라 <b>폼</b>이라(형제다) 부모의 패딩이 닿지
    않는다 — 그래서 본문 자리를 <b>직접 물어봐야</b> 한다.
    주의: <see cref="SideMargin"/> 을 지정하면 그것이 이긴다. 호스트가 <c>TDialog</c> 가
    아니면(일반 폼에 얹은 경우) 밀도 상수를 쓴다. }
  var LMargin := ResolveSideMargin(MulDiv(LMar, CurrentPPI, 96));

  Height := LBtnHeight + 2 * LPadding;

  // 오른쪽부터 되짚어 놓는다 — 만들어진 순서(오른쪽 끝부터)와 같은 순서다.
  var LRightX := ClientWidth - LMargin;
  // 그립이 있으면 그 자리만큼 오른쪽 단추가 안쪽으로 — 겹치면 단추 모서리가 점을 가린다.
  if FSizeGrip then
  begin
    Dec(LRightX, MulDiv(GRIP_RESERVE, CurrentPPI, 96));
  end;

  var LLeftX := LMargin;
  var LTop := (ClientHeight - LBtnHeight) div 2;

  { 주의: <b>안 보이는 버튼은 자리를 잡지 않는다.</b> 감춘 버튼에도 자리를 배정하면
    <b>그 자리에 구멍이 남아</b> 화면에는 "왜 여기만 비었지" 로 보인다.
    주의: <c>Visible</c> 을 바꾼 뒤에는 <see cref="Relayout"/> 을 불러야
    한다(푸터는 자식의 그 변화를 통지받지 못한다). }
  { 주의: <b>나란히 놓이는 버튼은 폭이 같아야 한다.</b> 버튼마다 자기
    <c>PreferredWidth</c> 로 넓히면 '예'·'아니오'·'취소' 가 <b>글자 수만큼 들쭉날쭉</b>해진다 —
    같은 무게의 선택지인데 크기가 다르면 어느 쪽이 주된 동작인지 잘못 읽힌다.
    한 번 훑어 <b>가장 넓은 것</b>을 재고, 그 폭을 그 줄 전체에 준다.
    주의: 폭은 <b>버튼에게 물어본다</b> — 호출부가 어림하면 버튼의 여백·아이콘 규칙과 어긋나
    글자가 잘린다('확인(O)' 의 괄호가 잘린다). 밀도 상수는 짧은 글자에서 옹색해
    보이지 않게 하는 <b>최소값</b>으로만 쓴다.
    주의: <b>좌우를 한 폭으로 통일한다</b>. 왼쪽·오른쪽을 <b>따로</b> 맞추면 —
    네 단추가 <b>같은 줄</b>에 나란히 서기 때문에, 좌우가 101 대 113 처럼 조금 다른 것이
    「의도된 구분」이 아니라 <b>맞추다 만 것</b>으로 읽힌다.
    눈은 줄 전체를 하나로 본다 — 한 줄이면 한 폭이다. }
  var LRightW := LBtnWidth;
  for var LButton in [FBtnCancel, FBtnClose, FBtnNo, FBtnOK, FBtnYes, FBtnApply,
                      FBtnTest, FBtnSave] do
  begin
    if Assigned(LButton) and LButton.Visible then
    begin
      LRightW := Max(LRightW, LButton.PreferredWidth);
    end;
  end;

  { 앱이 더한 보조 버튼도 같은 줄에 선다 — 함께 재야 한 폭이 된다. }
  var LCount := 0;
  for var I := 0 to ControlCount - 1 do
  begin
    if (Controls[I] is TButton) and Controls[I].Visible then
    begin
      Inc(LCount);
      if not IsStandardButton(TButton(Controls[I])) then
      begin
        LRightW := Max(LRightW, TButton(Controls[I]).PreferredWidth);
      end;
    end;
  end;

  { 주의: <b>줄에 다 들어가는지 본다.</b> 폭을 하나로 통일한 뒤에는 버튼이 하나 늘 때마다
    필요한 자리가 <c>N × 폭</c> 으로 커진다 — 넘치면 오른쪽 묶음이 왼쪽 위로 겹쳐
    <b>글자 없는 상자</b>가 된다.
    넘칠 때는 공통 폭을 줄여 맞춘다. 글자가 잘리는 것보다 낫고, 그래도 모자라면
    최소 폭에서 멈춘다 — 그때는 호스트가 버튼을 줄여야 한다는 신호다. }
  if LCount > 1 then
  begin
    var LAvail := ClientWidth - LPadding * 2 - LGap * (LCount - 1);
    var LFit := LAvail div LCount;
    if (LFit > 0) and (LRightW > LFit) then
    begin
      LRightW := Max(LFit, MulDiv(BTN_WIDTH, CurrentPPI, 96));
    end;
  end;

  for var LButton in [FBtnCancel, FBtnClose, FBtnNo, FBtnOK, FBtnYes, FBtnApply] do
  begin
    if not Assigned(LButton) or not LButton.Visible then
    begin
      Continue;
    end;

    Dec(LRightX, LRightW);
    LButton.SetBounds(LRightX, LTop, LRightW, LBtnHeight);
    Dec(LRightX, LGap);
  end;

  { 왼쪽 묶음도 <b>같은 폭</b>을 쓴다 — 위에서 좌우를 함께 재 두었다. }
  var LLeftW := LRightW;

  for var LButton in [FBtnTest, FBtnSave] do
  begin
    if not Assigned(LButton) or not LButton.Visible then
    begin
      Continue;
    end;

    LButton.SetBounds(LLeftX, LTop, LLeftW, LBtnHeight);
    Inc(LLeftX, LLeftW + LGap);
  end;

  { 주의: 기본 8종이 아닌 <b>모든 자식 버튼</b>을 잇는다 — 코드로 더한 것이든 폼 디자이너에서
    끌어다 놓은 것이든 똑같이 배치된다. 자식을 훑는 이유가 이것이다: "코드로 더한 목록"만
    보면 디자이너로 놓은 버튼이 밀도·번역에 따라 자리가 어긋난 채 남는다.
    버튼이 아닌 자식(라벨 등)은 건드리지 않는다 — 호스트가 둔 자리를 그대로 둔다.

    주의: <b>창을 닫는 버튼은 오른쪽이다.</b> <c>ModalResult</c> 가 있는 버튼은 「확인/취소」와
    같은 무게의 선택지이므로 기본 버튼과 <b>같은 줄 오른쪽</b>에 세운다. 자기
    버튼이 아니면 무조건 왼쪽으로 보내면, 이미 확인·취소를 손으로 놓아 둔
    <b>레거시 대화상자를 푸터에 담을 길이 없다</b> — 담는 순간 확인/취소가 왼쪽으로
    가 버리기 때문이다.
    보조 동작(지우기·되돌리기 같은 <c>ModalResult</c> 없는 버튼)은 그대로 왼쪽이다. }
  var LAdoptedRight := TList<TButton>.Create;
  try
    for var I := 0 to ControlCount - 1 do
    begin
      if not (Controls[I] is TButton) then
      begin
        Continue;
      end;

      var LChild := TButton(Controls[I]);
      if IsStandardButton(LChild) or not LChild.Visible then
      begin
        Continue;
      end;

      if LChild.ModalResult <> mrNone then
      begin
        LAdoptedRight.Add(TButton(LChild));
        Continue;
      end;

      LChild.SetBounds(LLeftX, LTop, LLeftW, LBtnHeight);
      Inc(LLeftX, LLeftW + LGap);
    end;

    { 오른쪽 묶음도 폭을 하나로 맞춘다 — 나란히 선 것끼리 견주어 보이기 때문이다. }
    var LAdoptedW := LRightW;
    for var I := 0 to LAdoptedRight.Count - 1 do
    begin
      LAdoptedW := Max(LAdoptedW, LAdoptedRight[I].PreferredWidth);
    end;

    { 주의: 취소를 가장 오른쪽에 둔다(Windows 관례). 그 밖은 놓인 순서를 뒤집어 잇는다. }
    for var I := 0 to LAdoptedRight.Count - 1 do
    begin
      if LAdoptedRight[I].ModalResult = mrCancel then
      begin
        LAdoptedRight.Move(I, LAdoptedRight.Count - 1);
        Break;
      end;
    end;

    for var I := LAdoptedRight.Count - 1 downto 0 do
    begin
      Dec(LRightX, LAdoptedW);
      LAdoptedRight[I].SetBounds(LRightX, LTop, LAdoptedW, LBtnHeight);
      Dec(LRightX, LGap);
    end;
  finally
    LAdoptedRight.Free;
  end;

  FFreeLeft := LLeftX;
  FFreeRight := LRightX;
  if Assigned(FLblCountdown) and FLblCountdown.Visible and not PlaceCountdown then
  begin
    FLblCountdown.Visible := False;
  end;

  { 자리가 다 잡힌 뒤에 탭 순서를 눈에 보이는 순서로 맞춘다. }
  AssignTabOrderByPosition;
end;

function TDialogFooter.IsInGripArea(AX, AY: Integer): Boolean;
begin
  var LHit := MulDiv(GRIP_HIT, CurrentPPI, 96);
  Result := FSizeGrip and (AX >= ClientWidth - LHit) and (AY >= ClientHeight - LHit);
end;

procedure TDialogFooter.SetSizeGrip(AValue: Boolean);
begin
  if FSizeGrip <> AValue then
  begin
    FSizeGrip := AValue;
    RelayoutForDensity;   // 오른쪽 단추가 그립 자리만큼 움직인다
    Invalidate;
  end;
end;

procedure TDialogFooter.WMSetCursor(var AMsg: TWMSetCursor);
begin
  if FSizeGrip then
  begin
    var LPt := ScreenToClient(Mouse.CursorPos);
    if IsInGripArea(LPt.X, LPt.Y) then
    begin
      Winapi.Windows.SetCursor(LoadCursor(0, IDC_SIZENWSE));
      AMsg.Result := 1;
      Exit;
    end;
  end;

  inherited;
end;

procedure TDialogFooter.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  { 그립 → 부모 폼의 우하단 크기 조절. 상태바(TStatusBar)와 같은 길 — 캡처를 놓고 시스템 명령으로 넘긴다. }
  if (Button = mbLeft) and IsInGripArea(X, Y) then
  begin
    var LForm := Vcl.WinForms.GetParentForm(Self);
    if Assigned(LForm) and (LForm.WindowState = wsNormal) then
    begin
      ReleaseCapture;
      SendMessage(LForm.Handle, WM_SYSCOMMAND, SC_SIZE or 8 { WMSZ_BOTTOMRIGHT }, 0);
      Exit;
    end;
  end;

  inherited;
end;

procedure TDialogFooter.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 패널 그림 위에 같은 프레임에서 점만 얹는다. }
  inherited DoPaintD2D(ACanvas);

  if not FSizeGrip then
  begin
    Exit;
  end;

  var LColor := Theme('border');
  var LR := ClientWidth - 2;
  var LB := ClientHeight - 2;
  var LD := MulDiv(4, CurrentPPI, 96);
  var LDot := System.Math.Max(1, MulDiv(1, CurrentPPI, 96));
  { 3행: 1점, 2점, 3점 — 우하단에서 좌상으로(상태바와 같은 모양). }
  for var LRow := 0 to 2 do
  begin
    for var LCol := 0 to LRow do
    begin
      var LX := LR - (LRow - LCol) * LD;
      var LY := LB - LCol * LD;
      D2D.FillRect(Rect(LX - LDot, LY - LDot, LX + LDot, LY + LDot), LColor);
    end;
  end;
end;

procedure TDialogFooter.Relayout;
begin
  RelayoutForDensity;
end;

function TDialogFooter.PlaceCountdown: Boolean;
begin
  var LWidth := MeasureTextWidth(FLblCountdown.Caption) + MulDiv(8, CurrentPPI, 96);
  var LBounds := Rect(FFreeLeft, 1, FFreeLeft + LWidth, ClientHeight);
  Result := LBounds.Right <= FFreeRight;

  { 호스트가 손으로 둔 글(건수·안내)을 덮지 않는다 }
  for var I := 0 to ControlCount - 1 do
  begin
    var LChild := Controls[I];
    if Result and (LChild <> FLblCountdown) and LChild.Visible and LBounds.IntersectsWith(LChild.BoundsRect) then
    begin
      Result := False;
    end;
  end;

  if Result then
  begin
    FLblCountdown.SetBounds(LBounds.Left, LBounds.Top, LBounds.Width, LBounds.Height);
  end;
end;

function TDialogFooter.ShowCountdown(const AText: string): Boolean;
begin
  if AText = '' then
  begin
    if Assigned(FLblCountdown) then
    begin
      FLblCountdown.Visible := False;
    end;

    Exit(True);
  end;

  if not Assigned(FLblCountdown) then
  begin
    FLblCountdown := TLabel.Create(Self);
    FLblCountdown.Visible := False;
    FLblCountdown.AutoSize := False;
    FLblCountdown.Parent := Self;
    RelayoutForDensity;
  end;

  FLblCountdown.Caption := AText;
  Result := PlaceCountdown;
  FLblCountdown.Visible := Result;
end;

function TDialogFooter.IsStandardButton(AButton: TButton): Boolean;
begin
  Result := (AButton = FBtnOK) or (AButton = FBtnCancel) or (AButton = FBtnApply) or
    (AButton = FBtnClose) or (AButton = FBtnTest) or (AButton = FBtnSave) or
    (AButton = FBtnYes) or (AButton = FBtnNo);
end;

function TDialogFooter.AddLeftButton(const ACaption: string; AOnClick: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := Self;
  Result.Caption := ACaption;
  Result.OnClick := AOnClick;

  { 자리는 푸터가 잡는다 — 여기서 SetBounds 하면 밀도가 해석될 때 다시 잡히므로 두 번 일이다. }
  RelayoutForDensity;
end;

function TDialogFooter.AddLeftButton(const AName, ACaption: string; AOnClick: TNotifyEvent): TButton;
begin
  Result := AddLeftButton(ACaption, AOnClick);

  // 주의: 이름은 캡션 뒤에 준다 — 캡션이 빈 채로 Name 을 먼저 주면 VCL 이 캡션을 이름으로 채운다.
  Result.Name := AName;
end;

procedure TDialogFooter.BuildButtons;
var
  LRightX: Integer;
  LLeftX: Integer;

  { 주의: <b>창을 닫는 단추에는 <c>ModalResult</c> 를 기본으로 준다.</b> 대화상자마다
    <c>OnClick</c> 에 그 대입을 되풀이해 적다 빠뜨리면 <b>확인을 눌러도 창이 닫히지
    않는다</b> — 컴파일러도 게이트도 잡지 못한다.
    주의: <b>적용·테스트·저장은 주지 않는다</b>(<c>mrNone</c>) — 그것들은 <b>창을 열어 둔 채</b>
    일하는 단추다. 여기에 값을 주면 「적용」이 창을 닫아 버린다.
    주의: 거부가 필요하면 핸들러에서 <c>ModalResult := mrNone</c> 으로 되돌린다 —
    <c>TButton.DoClick</c> 이 <c>OnClick</c> <b>앞에</b> 세우므로 그것이 이긴다. }
  function ModalResultOf(AButton: TDialogButton): TModalResult;
  begin
    case AButton of
      dbOK:     Result := mrOk;
      dbYes:    Result := mrYes;
      dbNo:     Result := mrNo;
      dbCancel: Result := mrCancel;
      dbClose:  Result := mrCancel;
    else
      { 적용·테스트·저장 — 창을 열어 둔 채 일한다. }
      Result := mrNone;
    end;
  end;

  { 주의: 코드로 만든 단추라 <c>Name</c> 이 비어 있었다 — 그것이 UIA AutomationId 라
    자동화 스크립트가 「확인」·「취소」를 캡션(번역되면 바뀐다)으로밖에 지목할 수 없었다.
    소유자가 이 푸터이고 종류마다 한 번만 만들므로 같은 소유자 안에서 이름이 겹치지 않는다.
    주의: 호스트가 <c>AddLeftButton</c> 단추에 같은 이름(예: <c>btnSave</c>)을 주면 그때
    <c>EComponentError</c> 다 — 같은 종류의 기본 단추를 함께 쓰는 경우에만 난다. }
  function ButtonNameOf(AKind: TDialogButton): string;
  begin
    case AKind of
      dbOK:     Result := 'btnOK';
      dbCancel: Result := 'btnCancel';
      dbApply:  Result := 'btnApply';
      dbClose:  Result := 'btnClose';
      dbTest:   Result := 'btnTest';
      dbSave:   Result := 'btnSave';
      dbYes:    Result := 'btnYes';
      dbNo:     Result := 'btnNo';
    else
      Result := '';
    end;
  end;

  { 주의: SLang 이 아니라 SLangDef 를 쓴다. SLang 은 키가 없으면 '[common.ok]' 처럼 <b>키를
    그대로</b> 보여 준다(미번역 가시화가 그 함수의 계약이다). 그런데 이 푸터는 앱이
    .lang 을 준비하지 않아도 떠야 하는 컨트롤이라, 그 계약이 그대로 화면에 나왔다 —
    사용자가 '버튼의 언어키만 보임' 으로 지적한 그것이다.
    저수준 컨트롤은 SLangDef(키, 기본값) 로 기본값을 갖는다(docs/guides/i18n-guide.md 규칙 2). }
  function CreateBtn(AKind: TDialogButton; const ALangKey, ADefaultText: string;
    ADefault, ACancel: Boolean): TButton;
  begin
    Result := TButton.Create(Self);
    Result.Parent := Self;
    Result.Width := BTN_WIDTH;
    Result.Height := BTN_HEIGHT;
    Result.Top := (FOOTER_HEIGHT - BTN_HEIGHT) div 2;
    Result.Caption := SLangDef(ALangKey, ADefaultText);
    // 주의: 캡션 <b>뒤에</b> 이름을 준다 — 캡션이 이름과 같으면(둘 다 빈 값) VCL 이 캡션을 이름으로 바꾼다.
    Result.Name := ButtonNameOf(AKind);

    // 주의: 캡션을 넣은 **뒤에** 잰다. 글자가 넘치면 넓히기만 한다 — 번역·글꼴이 바뀌면
    // 상수 폭이 모자라고, 그때 조용히 잘린다. 줄이지는 않으므로 지금 잘 나오는
    // 대화상자는 그대로다.
    if Result.PreferredWidth > Result.Width then
    begin
      Result.Width := Result.PreferredWidth;
    end;

    Result.Default := ADefault;
    Result.Cancel := ACancel;
    Result.OnClick := HandleClick;

    { 종류를 Tag 에 싣고(핸들러가 그것으로 판별한다) 닫는 단추면 ModalResult 도 준다. }
    Result.Tag := Ord(AKind);
    Result.ModalResult := ModalResultOf(AKind);
  end;

  procedure PlaceRight(ABtn: TButton);
  begin
    // 상수가 아니라 **그 버튼의 실제 폭**으로 물러난다 — 넓어진 버튼을 상수로 배치하면
    // 옆 버튼과 겹친다.
    Dec(LRightX, ABtn.Width);
    ABtn.Left := LRightX;
    ABtn.Anchors := [akTop, akRight];
    Dec(LRightX, GAP);
  end;

  procedure PlaceLeft(ABtn: TButton);
  begin
    ABtn.Left := LLeftX;
    Inc(LLeftX, ABtn.Width + GAP);
  end;

begin
  LRightX := ClientWidth - MARGIN;
  LLeftX := MARGIN;

  { 우측 끝: Cancel 또는 Close }
  if dbCancel in FButtons then
  begin
    FBtnCancel := CreateBtn(dbCancel, 'common.cancel', SRes(@SCommonCancel) + '(&C)', False, True);
    PlaceRight(FBtnCancel);
  end
  else
  if dbClose in FButtons then
  begin
    {
      주의: <b>닫기는 <c>C</c> 다</b>. <c>L</c> 은 영어 <i>cLose</i> 에서 딴
       것인데, 한국어 Windows 의 관례는 <b>닫기(C)</b> 다 — 탐색기·설정·메시지 상자가
       전부 그렇다. 액셀러레이터는 손이 외우는 것이라 관례를 벗어나면 <b>매번 눈으로
       찾아야</b> 한다.
      주의: <c>취소(C)</c> 와 겹쳐 보이지만 <b>둘은 함께 서지 않는다</b> — 닫기는 취소가
       없는 창에서 그 자리를 대신하는 단추다(Windows 도 같은 글자를 쓴다).
    }
    FBtnClose := CreateBtn(dbClose, 'common.close', SRes(@SCommonClose) + '(&C)', False, True);
    PlaceRight(FBtnClose);
  end;

  { 우측: No }
  if dbNo in FButtons then
  begin
    FBtnNo := CreateBtn(dbNo, 'common.no', SRes(@SDialogFooterBtnNo), False, False);
    PlaceRight(FBtnNo);
  end;

  { 우측: OK 또는 Yes — 이 둘은 같은 자리를 두고 다투므로 하나만 나온다. }
  if dbOK in FButtons then
  begin
    FBtnOK := CreateBtn(dbOK, 'common.ok', SRes(@SCommonOK) + '(&O)', False, False);
    PlaceRight(FBtnOK);
  end
  else
  if dbYes in FButtons then
  begin
    FBtnYes := CreateBtn(dbYes, 'common.yes', SRes(@SCommonYes) + '(&Y)', False, False);
    PlaceRight(FBtnYes);
  end;

  { 우측 바깥: Apply.
    주의: <b>OK 와 배타가 아니다</b> — 설정 대화상자의 [적용][확인][취소] 가 가장 흔한 조합인데,
      OK 가 있어도 Apply 를 빼먹지 않는다. }
  if dbApply in FButtons then
  begin
    FBtnApply := CreateBtn(dbApply, 'common.apply', SRes(@SDialogFooterBtnApply), False, False);
    PlaceRight(FBtnApply);
  end;

  { 좌측: Test }
  if dbTest in FButtons then
  begin
    FBtnTest := CreateBtn(dbTest, 'adddb.test', SRes(@SDialogFooterBtnTest), False, False);
    PlaceLeft(FBtnTest);
  end;

  { 좌측: Save }
  if dbSave in FButtons then
  begin
    FBtnSave := CreateBtn(dbSave, 'common.save', SRes(@SDialogFooterBtnSave), False, False);
    PlaceLeft(FBtnSave);
  end;

  {
    주의: <b>기본 단추는 <u>부정</u> 쪽이다</b> — 「아니오」가 있으면 그것, 없으면 「취소」·
      「닫기」. 물음창에서 Enter·스페이스는 창이 뜬 줄도 모르고 눌리는 일이 흔한데,
      그 한 번이 지우기를 실행해서는 안 된다. 긍정을 기본으로 두려면 만든 뒤에
      <c>BtnOK.Default := True</c> 로 <b>명시</b>한다.
    주의: 라이브러리가 만들어 둔 대화상자(<c>TReadyDialog</c>)는 물음창이 아니라 고르거나 적는 창이다 — 거기서는
      <b>확인이 기본 단추다</b>. 창마다 켜게 두었더니 색·인쇄 같은 창에서 빠져, 다 고르고 누른 Enter 가 취소였다.
    주의: <b>「아니오」가 있을 때만 포커스까지 옮긴다.</b> 저장/취소짜리 편집 창에서 포커스를
      취소로 끌어오면 첫 입력칸에 바로 타이핑할 수가 없다 — 그쪽은 폼이 정할 일이다.
  }
  var LForm := Vcl.WinForms.GetParentForm(Self);
  if Assigned(FBtnNo) then
  begin
    FBtnNo.Default := True;

    {
      주의: <c>Default</c> 만으로는 모자란다 — Enter 는 기본 단추로 가지만 <b>스페이스</b>는
       포커스가 있는 단추를 누른다. 첫 포커스가 「예」면 「기본은 아니오」라고 정해 두고도
       스페이스 한 번에 예가 눌린다.
    }
    if Assigned(LForm) then
    begin
      LForm.ActiveControl := FBtnNo;
    end;
  end
  else
  if Assigned(FBtnOK) and (LForm is TReadyDialog) then
  begin
    FBtnOK.Default := True;
  end
  else
  if Assigned(FBtnCancel) then
  begin
    FBtnCancel.Default := True;
  end
  else
  if Assigned(FBtnClose) then
  begin
    FBtnClose.Default := True;
  end;

  { TAB 순서 — 시각 배치(좌→우)와 일치: 좌측(Test/Save) → 우측(Apply/OK/Yes) →
    No → 우측 끝(Cancel/Close). 버튼 생성 순서(우측 끝부터)와 달라 명시 부여한다. }
  AssignTabOrder;

  {
    주의: <b>여기서 한 번 더 잡는다.</b> 생성자가 <c>Density</c> 를 줄 때 도는
      <c>RelayoutForDensity</c> 는 <b>이 함수보다 앞</b>이라 단추가 하나도 없었다 —
      그래서 <b>폭을 하나로 맞추는 코드가 한 번도 실행되지 않았다</b>. 폭이 바뀌지 않는
      대화상자에서는 <c>Resize</c> 도 오지 않으므로 여기가 유일한 자리다.
  }
  RelayoutForDensity;
end;

procedure TDialogFooter.AssignTabOrder;
var
  LTab: Integer;

  procedure SetTab(AButton: TButton);
  begin
    if Assigned(AButton) then
    begin
      AButton.TabOrder := LTab;
      Inc(LTab);
    end;
  end;

begin
  LTab := 0;
  SetTab(FBtnTest);
  SetTab(FBtnSave);
  SetTab(FBtnApply);
  SetTab(FBtnOK);
  SetTab(FBtnYes);
  SetTab(FBtnNo);
  SetTab(FBtnCancel);
  SetTab(FBtnClose);
end;

procedure TDialogFooter.AssignTabOrderByPosition;
begin
  { 주의: <b>실제로 놓인 자리</b>로 탭 순서를 정한다. 위의 <see cref="AssignTabOrder"/> 는
    기본 8종만 알고 <b>생성자에서 한 번</b> 돈다 — 그 뒤에 <c>AddLeftButton</c> 으로 더한
    버튼은 순서를 받지 못해 <b>맨 끝</b>으로 밀린다(보이는 순서와 탭 순서가 갈린다).
    배치가 끝난 뒤 <c>Left</c> 로 줄 세우면 <b>누가 언제 더해졌든</b> 눈에 보이는 순서와
    같아진다. }
  var LList := TList<TButton>.Create;
  try
    for var I := 0 to ControlCount - 1 do
    begin
      if (Controls[I] is TButton) and Controls[I].Visible then
      begin
        LList.Add(TButton(Controls[I]));
      end;
    end;

    LList.Sort(TComparer<TButton>.Construct(
      function(const A, B: TButton): Integer
      begin
        Result := A.Left - B.Left;
      end));

    for var I := 0 to LList.Count - 1 do
    begin
      LList[I].TabOrder := I;
    end;
  finally
    LList.Free;
  end;
end;

procedure TDialogFooter.HandleClick(Sender: TObject);
begin
  var LForm := GetParentForm(Self, False);
  var LCloses: Cardinal := if Assigned(LForm) then LForm.CloseCount else 0;
  if Assigned(FOnClick) then
  begin
    { the handler may free the form, and this footer with it }
    HoldForEvent;
    try
      FOnClick(TDialogButton(TButton(Sender).Tag));
      if FreedInEvent then
      begin
        Exit;
      end;
    finally
      EventDone;
    end;
  end;

  { a window shown with Show does not end by its ModalResult: Cancel and Close close it, and so does the one button that is
    the cancel button too (an about box's OK). Not when the handler has set mrNone again, or has told it to close already:
    a form that OnCloseQuery keeps open, or that is freed a little later, would be asked twice. }
  LForm := GetParentForm(Self, False);
  if Assigned(LForm) and LForm.Visible and not (fsModal in LForm.FormState) and (LForm.ModalResult <> mrNone) and
    (TButton(Sender).Cancel or ((LForm.ModalResult = mrCancel) and (TDialogButton(TButton(Sender).Tag) in [dbCancel, dbClose]))) then
  begin
    LForm.ModalResult := mrNone;
    if LForm.CloseCount = LCloses then
    begin
      LForm.Close;
    end;
  end;
end;

{$ENDREGION}

var
  DialogFooterResStrings: array[0..3] of TResStringItem;

initialization
  DialogFooterResStrings[0].Res := @SDialogFooterBtnNo; DialogFooterResStrings[0].Name := 'SDialogFooterBtnNo';
  DialogFooterResStrings[1].Res := @SDialogFooterBtnTest; DialogFooterResStrings[1].Name := 'SDialogFooterBtnTest';
  DialogFooterResStrings[2].Res := @SDialogFooterBtnApply; DialogFooterResStrings[2].Name := 'SDialogFooterBtnApply';
  DialogFooterResStrings[3].Res := @SDialogFooterBtnSave; DialogFooterResStrings[3].Name := 'SDialogFooterBtnSave';
  RegisterLangStrings('Vcl.DialogFooter', DialogFooterResStrings);

finalization
  UnregisterLangStrings(DialogFooterResStrings);

end.
