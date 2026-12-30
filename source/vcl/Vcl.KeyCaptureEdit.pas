/// <summary>Shortcut capture input control: on click or focus it enters capture mode, intercepts the next key
///   combination and shows it as a "Ctrl+Shift+Alt+Key" string. ESC = cancel, Backspace = clear.
///   Compatible with the existing keymap (Vcl.CommandManager/Keymaps) string format. Used in places such as the key
///   binding tab of a settings dialog.
///   General-purpose control: to be moved to COMPONENT (FBControls) later.</summary>
unit Vcl.KeyCaptureEdit;

{$REGION 'uses'}
interface

uses
  System.UITypes,
  System.Classes,
  Winapi.Messages,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>The registration state of the shortcut: shown as a badge in the empty space at the right.</summary>
  /// <remarks>
  ///   Warning: the control <u>cannot know</u> whether it was registered. The app calls <c>RegisterHotKey</c>,
  ///   which fails if someone else already holds the combination — the app puts that result here.
  ///   With the global hotkey component (<c>TGlobalHotKeys</c>), the item's <c>ApplyFrom</c> registers and puts the
  ///   result.
  ///   Warning: with the default <c>ksNone</c> nothing is drawn. This value is itself the feature switch —
  ///   a separate on/off value would add one more place for "I turned it on but it does not show".
  /// </remarks>
  TKeyStatus = (
    ksNone,
    ksRegistered,
    ksUnregistered
  );

  /// <summary>One combination that is not accepted.</summary>
  TRejectedKey = class(TCollectionItem)
  private
    FShortcut: string;
    procedure SetShortcut(const AValue: string);
  protected
    function  GetDisplayName: string; override;
  published
    /// <summary>Combination to refuse (<c>'Tab'</c>, <c>'Ctrl+Alt+Del'</c>). Case is ignored.</summary>
    /// <remarks>
    ///   Warning: must be the <u>same notation</u> the control produces — modifiers in the order
    ///   <c>Ctrl+Shift+Alt</c>, key names like <c>Pause</c>, <c>ScrollLock</c>, <c>PageDown</c> as
    ///   <see cref="TKeyCaptureEdit.Shortcut"/> gives them.
    ///   Warning: a wrong notation silently blocks nothing — after adding, actually press it to check.
    /// </remarks>
    property Shortcut: string read FShortcut write SetShortcut;
  end;

  /// <summary>List of combinations that are not accepted.</summary>
  TRejectedKeys = class(TOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TRejectedKey;
    procedure SetItem(AIndex: Integer; AValue: TRejectedKey);
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>Adds one combination.</summary>
    function  Add(const AShortcut: string): TRejectedKey; reintroduce;
    /// <summary>Whether the combination is in the list (case-insensitive).</summary>
    function  Contains(const AShortcut: string): Boolean;

    /// <summary>The combination at that place. Assigning copies the contents (<c>Assign</c>).</summary>
    property Items[AIndex: Integer]: TRejectedKey read GetItem write SetItem; default;
  end;

  /// <summary>Input control that captures a shortcut combination and shows it as a string.</summary>
  [ComponentPlatforms(pfidWindows)]
  TKeyCaptureEdit = class(TCustomControl, IAccessibleControl)
  private
    FBorderLine: TBorderLineStyle;   // outline style (default blsSolid)
    FLineBefore: TBorderLineStyle;   // what BorderStyle := bsNone removed
    { Place of the clear button. Warning: decided when drawing and used when pressing — the width varies with
      density, DPI and badge presence, so recomputing on the press side would make the two diverge. }
    FClearRect: TRect;
    FClearHot: Boolean;
    FShowClear: Boolean;
    { Previous value for the UIA value change notification: the baseline for not sending the same value again. }
    FUIAValueLast: string;
    FCapturing: Boolean;
    FEmptyText: string;
    { Combinations not accepted. Default <c>Tab</c> and <c>Shift+Tab</c>. }
    FRejected: TRejectedKeys;
    FHot: Boolean;
    FPrevShortcut: string;
    FPromptText: string;
    FRegisteredText: string;
    FShortcut: string;
    FStatus: TKeyStatus;
    FUnregisteredText: string;

    FOnChange: TNotifyEvent;
    procedure CMMouseEnter(var AMsg: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    { Warning: <c>TWMGetDlgCode</c> is <c>TWMNoParams</c>, so which key it is cannot be known —
      receive it as a raw message and look at <c>PMsg</c> of <c>lParam</c>. }
    procedure WMGetDlgCode(var AMsg: TMessage); message WM_GETDLGCODE;
    { While capturing, keys with modifiers are received before the form's shortcuts (see CNKeyDown). }
    procedure CNKeyDown(var AMsg: TWMKeyDown); message CN_KEYDOWN;
    procedure CNSysKeyDown(var AMsg: TWMKeyDown); message CN_SYSKEYDOWN;
    procedure WMSysChar(var AMsg: TWMSysChar); message WM_SYSCHAR;
    function  CaptureFirst(var AMsg: TWMKeyDown): Boolean;
    function  BuildShortcut(AKey: Word; AShift: TShiftState): string;
    procedure DoChange;
    procedure SetBorderLine(const AValue: TBorderLineStyle);
    function  GetBorderStyle: TBorderStyle;
    procedure SetBorderStyle(const AValue: TBorderStyle);
    procedure SetEmptyText(const AValue: string);
    procedure SetRejectedKeys(AValue: TRejectedKeys);
    { A value from the constructor is not written to the form file: the text is screen text, the list is the Tab, Shift+Tab default. }
    function  IsEmptyTextStored: Boolean;
    function  IsRejectedKeysStored: Boolean;
    function  IsStatusTextStored(AIndex: Integer): Boolean;
    { Should Tab be let through as navigation, not a shortcut? }
    function  TabIsFree: Boolean;
    procedure SetShortcut(const AValue: string);
    procedure SetShowClear(const AValue: Boolean);
    procedure SetStatus(const AValue: TKeyStatus);
    procedure SetStatusText(AIndex: Integer; const AValue: string);
    procedure StartCapture;
    function  StatusCaption: string;
    procedure StopCapture(ACommit: Boolean);
  protected
    procedure ApplyDensity(ADensity: TDensity); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // IAccessibleControl: shortcut capture input (Value = Shortcut string).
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

    /// <summary>Whether it is in capture mode now (waiting for key input).</summary>
    property Capturing: Boolean read FCapturing;
    /// <summary>Prompt text shown in capture mode (the app sets it with SLang).</summary>
    property PromptText: string read FPromptText write FPromptText;
    /// <summary>The current shortcut string (e.g. 'Ctrl+Shift+K'). An empty string means unassigned.</summary>
    property Shortcut: string read FShortcut write SetShortcut;
  published
    /// <summary>Raised when the shortcut is changed by user input.</summary>
    /// <remarks>
    ///   Warning: it connects in the designer only as <c>published</c>. In <c>public</c> the form file cannot
    ///   carry <c>OnChange = …</c>, so a form using this control would have to move only the layout to the
    ///   form file and leave the event in code.
    /// </remarks>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>
    ///   Outline style (default blsSolid). With blsSolid it renders pixel-identical to the existing outline
    ///   (alpha 0.8 normally, alpha 1.0 while capturing, width 1.0), and with blsUnderline/blsFocusAccent etc. the
    ///   shared renderer handles that style.
    /// </summary>
    property BorderLine: TBorderLineStyle read FBorderLine write SetBorderLine default blsSolid;
    /// <summary>
    ///   Delphi's <c>BorderStyle</c> - whether there is an outline (<c>bsSingle</c>, <c>bsNone</c>). It is another
    ///   face of <see cref="BorderLine"/>, so only that one is written to the form file. <c>bsNone</c> becomes
    ///   <c>blsNone</c>, and <c>bsSingle</c> returns to the line there was before.
    /// </summary>
    property BorderStyle: TBorderStyle read GetBorderStyle write SetBorderStyle stored False;

    /// <summary>
    ///   Shows the registration state of the shortcut as a badge in the empty space at the right.
    ///   With the default <see cref="ksNone"/> nothing is drawn.
    /// </summary>
    /// <remarks>
    ///   Warning: the app puts it in — the control cannot know the result of <c>RegisterHotKey</c>
    ///   (<c>TGlobalHotKeyItem.ApplyFrom</c> and <c>ShowIn</c> put it in instead).
    ///   Warning: the badge reduces the room for the shortcut text. It is a short string so room usually
    ///   remains, but in very narrow cells the text may be cut to <c>…</c>.
    /// </remarks>
    property Status: TKeyStatus read FStatus write SetStatus default ksNone;
    /// <summary>Text of the registered badge. If empty, the badge is not drawn.</summary>
    /// <remarks>Warning: the app puts in the translation — the same convention as <see cref="PromptText"/>.</remarks>
    property RegisteredText: string index 0 read FRegisteredText write SetStatusText stored IsStatusTextStored;
    /// <summary>Text of the could-not-register badge. If empty, the badge is not drawn.</summary>
    property UnregisteredText: string index 1 read FUnregisteredText write SetStatusText stored IsStatusTextStored;

    /// <summary>
    ///   When there is a shortcut, puts clear (×) at the right end (default <c>True</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: nobody finds it with <c>Backspace</c> alone. Even with a clear function, if there is no
    ///   trace on screen it reads as "there is no way to clear".
    ///   Warning: not drawn when empty — a × with nothing to clear does not tell what would be cleared. So with
    ///   it on, existing screens change only in cells that have a value.
    ///   Warning: kept while waiting for input too — clicking the cell starts capture, and if the × disappeared
    ///   then, it could not be pressed (going to press it is what removes it).
    /// </remarks>
    property ShowClearButton: Boolean read FShowClear write SetShowClear default True;

    /// <summary>Text shown instead when there is no shortcut (default <c>'(none)'</c>).</summary>
    /// <remarks>
    ///   Warning: "none" is a state too. Drawing just an em dash looks like the text did not come out, so
    ///   you cannot tell whether it was cleared or not yet drawn.
    ///   Warning: the color is fixed to <c>status.warning</c> — in the same color as a real shortcut it would
    ///   look like a shortcut called <c>(none)</c> had been assigned.
    ///   Warning: the app puts in the translation — the same convention as <see cref="PromptText"/>.
    /// </remarks>
    property EmptyText: string read FEmptyText write SetEmptyText stored IsEmptyTextStored;

    /// <summary>
    ///   List of combinations not accepted, one per line (<c>'Tab'</c>, <c>'Ctrl+Alt+Del'</c>).
    ///   The default is the two, <c>Tab</c> and <c>Shift+Tab</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: blocking <c>Tab</c> by default is not a matter of taste. If it were captured, you could not
    ///   leave this cell by keyboard — someone without a mouse would be trapped. Blocking navigation of the whole
    ///   window to gain one shortcut is not a sound trade.
    ///   Warning: when <c>Tab</c> and <c>Shift+Tab</c> are in the list, this control does not request those keys at
    ///   all (it does not set <c>DLGC_WANTTAB</c>) — only then does the dialog move focus. Both must be
    ///   removed to receive Tab as a combination.
    ///   Warning: ones with modifiers such as <c>Ctrl+Tab</c> are received as usual unless in the list.
    ///   Warning: worth adding by the user side: combinations the system already takes, so registration always
    ///   fails (<c>Ctrl+Alt+Del</c>, <c>Win+L</c>). This blocks on screen in advance why it cannot work,
    ///   which is better than trying and failing.
    /// </remarks>
    property RejectedKeys: TRejectedKeys read FRejected write SetRejectedKeys stored IsRejectedKeysStored;
  end;

/// <summary>Converts the text of <c>TKeyCaptureEdit.Shortcut</c> (<c>'Ctrl+Shift+PageDown'</c>) into a <c>TShortCut</c>.</summary>
/// <remarks>Also accepts the <c>ShortCutToText</c> notation (<c>'PgDn'</c>). Modifier order and case do not matter.</remarks>
/// <returns>0 for an unknown key.</returns>
function KeyTextToShortCut(const AText: string): TShortCut;

/// <summary>Converts a <c>TShortCut</c> into the <c>TKeyCaptureEdit.Shortcut</c> notation. Empty string if there is no key.</summary>
function ShortCutToKeyText(AShortCut: TShortCut): string;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Vcl.ShortCuts,      { scCtrl, TextToShortCut }
  Vcl.Style,
  Vcl.UIAutomation,
  Vcl.Color;   { UIA_ValueValuePropertyId }
{$ENDREGION}

const
  { 생성자가 세우는 값 — stored 판정과 같은 자리에서 읽어 한쪽만 바뀌지 않게 한다. }
  CDefaultEmptyText = '(none)';
  CDefaultRegisteredText = 'registered';
  CDefaultUnregisteredText = 'not registered';
  CDefaultRejected0 = 'Tab';
  CDefaultRejected1 = 'Shift+Tab';

{ 가상키 → 표시 이름 (기존 JS 캡처 로직과 동일 정규화).
  변환 불가한 키는 빈 문자열 → 단축키로 채택하지 않음. }
function KeyName(AKey: Word): string;
begin
  case AKey of
    VK_TAB:
      Result := 'Tab';
    VK_RETURN:
      Result := 'Enter';
    VK_SPACE:
      Result := 'Space';
    VK_PRIOR:
      Result := 'PageUp';
    VK_NEXT:
      Result := 'PageDown';
    VK_END:
      Result := 'End';
    VK_HOME:
      Result := 'Home';
    VK_LEFT:
      Result := 'Left';
    VK_UP:
      Result := 'Up';
    VK_RIGHT:
      Result := 'Right';
    VK_DOWN:
      Result := 'Down';
    VK_INSERT:
      Result := 'Ins';
    VK_DELETE:
      Result := 'Del';

    { 주의: <b>전역 핫키에 가장 안전한 두 키다.</b> 어느 앱도 이 둘을 쓰지 않아
      <b>수식자 없이 단독으로</b> 채도 남의 앱을 방해하지 않는다 — 세 키를 동시에
      누르기 어려운 사용자에게 「한 손 한 키」를 줄 수 있는 거의 유일한 자리.
      돌려주는 이름이 없으면 <c>BuildShortcut</c> 이 <c>''</c> 로 떨어뜨려
      <b>캡처 자체가 안 된다</b>. }
    VK_PAUSE:
      Result := 'Pause';
    VK_SCROLL:
      Result := 'ScrollLock';

    { 주의: <b>편집기 글쇠를 잡으려면 이것들이 있어야 한다</b>. 이름을 못 붙이면
      <c>BuildShortcut</c> 이 <c>''</c> 를 돌려주어 <b>캡처 자체가 조용히 실패한다</b> — 눌러도
      칸이 그대로라 「이 키는 안 되는구나」로 읽힌다. 예:
        · <c>Ctrl+/</c>      젯브레인의 줄 주석
        · <c>Ctrl+]</c>      비주얼 스튜디오의 짝 괄호로 이동
        · <c>Ctrl+Num-</c>   젯브레인의 접기
        · <c>Backspace</c>·<c>Esc</c>  편집기의 기본 글쇠
      주의: <b>구두점 글쇠 이름은 미국 자판 기준이다.</b> <c>VK_OEM_*</c> 는 자판 배열마다 새겨진
        글자가 다른데(독일 자판의 <c>VK_OEM_1</c> 은 <c>ü</c> 다), 한국 자판은 미국 배열과
        같으므로 그대로 쓴다. 다른 배열에서는 <b>보이는 글자와 다르게</b> 적힐 수 있다. }
    VK_BACK:
      Result := 'Backspace';
    VK_ESCAPE:
      Result := 'Esc';
    VK_ADD:
      Result := 'Num+';
    VK_SUBTRACT:
      Result := 'Num-';
    VK_MULTIPLY:
      Result := 'Num*';
    VK_DIVIDE:
      Result := 'Num/';
    VK_OEM_1:
      Result := ';';
    VK_OEM_2:
      Result := '/';
    VK_OEM_3:
      Result := '`';
    VK_OEM_4:
      Result := '[';
    VK_OEM_5:
      Result := '\';
    VK_OEM_6:
      Result := ']';
    VK_OEM_7:
      Result := '''';
    VK_OEM_PLUS:
      Result := '=';
    VK_OEM_MINUS:
      Result := '-';
    VK_OEM_COMMA:
      Result := ',';
    VK_OEM_PERIOD:
      Result := '.';

    VK_F1 .. VK_F12:
      Result := 'F' + IntToStr(AKey - VK_F1 + 1);
    Ord('0') .. Ord('9'):
      Result := Chr(AKey);
    Ord('A') .. Ord('Z'):
      Result := Chr(AKey);
  else
    Result := '';
  end;
end;

function KeyTextToShortCut(const AText: string): TShortCut;
begin
  var LRest := AText.Trim;
  var LModifiers: TShortCut := 0;

  while True do
  begin
    if LRest.StartsWith('Ctrl+', True) then
    begin
      LModifiers := LModifiers or scCtrl;
      LRest := LRest.Substring(5);
    end
    else if LRest.StartsWith('Shift+', True) then
    begin
      LModifiers := LModifiers or scShift;
      LRest := LRest.Substring(6);
    end
    else if LRest.StartsWith('Alt+', True) then
    begin
      LModifiers := LModifiers or scAlt;
      LRest := LRest.Substring(4);
    end
    else
      Break;
  end;

  if LRest = '' then
    Exit(0);

  for var I := 1 to 255 do
  begin
    if SameText(KeyName(Word(I)), LRest) then
      Exit(TShortCut(I) or LModifiers);
  end;

  { 이 컨트롤이 잡지 않는 키(F13, 숫자판)와 메뉴의 표기 }
  Result := TextToShortCut(LRest);
  if Result <> 0 then
    Result := Result or LModifiers;
end;

function ShortCutToKeyText(AShortCut: TShortCut): string;
begin
  var LKey: Word := AShortCut and $FF;
  var LName := KeyName(LKey);
  if LName = '' then
    LName := ShortCutToText(LKey);

  if LName = '' then
    Exit('');

  Result := '';
  if AShortCut and scCtrl <> 0 then
    Result := Result + 'Ctrl+';
  if AShortCut and scShift <> 0 then
    Result := Result + 'Shift+';
  if AShortCut and scAlt <> 0 then
    Result := Result + 'Alt+';

  Result := Result + LName;
end;

constructor TKeyCaptureEdit.Create(AOwner: TComponent);
begin
  inherited;

  FBorderLine := blsSolid;
  FLineBefore := blsSolid;
  FPromptText := 'Press a key combination...';
  { 주의: 기본 글은 영어다 — 이 컨트롤은 라이브러리라 한국어를 전제할 수 없다.
    쓰는 앱이 <c>RegisteredText</c>/<c>UnregisteredText</c> 로 갈아 끼운다. }
  FShowClear := True;
  FEmptyText := CDefaultEmptyText;

  { 주의: <b>이동을 막지 않는 것이 기본값이다</b> — 위 <c>RejectedKeys</c> 주석 참조. }
  FRejected := TRejectedKeys.Create(Self);
  FRejected.Add(CDefaultRejected0);
  FRejected.Add(CDefaultRejected1);
  FRegisteredText := CDefaultRegisteredText;
  FUnregisteredText := CDefaultUnregisteredText;
  Width := 160;
  Height := ControlHeightFor(csMedium, ControlPPI);
  TabStop := True;
end;

{$REGION 'TRejectedKey / TRejectedKeys'}

procedure TRejectedKey.SetShortcut(const AValue: string);
begin
  if FShortcut <> AValue then
  begin
    FShortcut := AValue;
    Changed(False);
  end;
end;

function TRejectedKey.GetDisplayName: string;
begin
  { 주의: 디자이너 목록에 <b>조합 그대로</b> 보인다 — 「0 - TRejectedKey」 보다 낫다. }
  Result := FShortcut;
  if Result = '' then
  begin
    Result := inherited GetDisplayName;
  end;
end;

constructor TRejectedKeys.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TRejectedKey);
end;

function TRejectedKeys.GetItem(AIndex: Integer): TRejectedKey;
begin
  Result := TRejectedKey(inherited Items[AIndex]);
end;

procedure TRejectedKeys.SetItem(AIndex: Integer; AValue: TRejectedKey);
begin
  inherited Items[AIndex] := AValue;
end;

function TRejectedKeys.Add(const AShortcut: string): TRejectedKey;
begin
  Result := TRejectedKey(inherited Add);
  Result.Shortcut := AShortcut;
end;

function TRejectedKeys.Contains(const AShortcut: string): Boolean;
begin
  Result := False;

  if AShortcut = '' then
  begin
    Exit;
  end;

  for var I := 0 to Count - 1 do
  begin
    if SameText(GetItem(I).Shortcut.Trim, AShortcut) then
    begin
      Exit(True);
    end;
  end;
end;

{$ENDREGION}

destructor TKeyCaptureEdit.Destroy;
begin
  FRejected.Free;

  inherited;
end;

procedure TKeyCaptureEdit.CMMouseEnter(var AMsg: TMessage);
begin
  inherited;

  FHot := True;
  ChangeVisualState(ssHover);
  Invalidate;
end;

procedure TKeyCaptureEdit.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  FHot := False;
  ChangeVisualState(ssNormal);
  Invalidate;
end;

procedure TKeyCaptureEdit.WMGetDlgCode(var AMsg: TMessage);
begin
  inherited;

  if not FCapturing then
  begin
    Exit;
  end;

  { 캡처 중에는 방향키·Enter 까지 전부 컨트롤이 받도록 요청한다.

    주의: <b>Tab 만은 다르다.</b> <c>DLGC_WANTTAB</c> 을 걸면 이 칸에서 <b>키보드로 나갈
      수가 없다</b> — 마우스 없이 쓰는 사람은 갇힌다. <c>lParam</c> 이 <b>지금 온 키</b>를
      알려 주므로, 그것이 Tab 이면 아무것도 요청하지 않고 대화상자에 넘긴다.
    주의: <c>Msg</c> 는 <b>nil 일 수 있다</b>(키 입력이 아닌 조회) — 그때는 평소대로 답한다. }
  var LPending := PMsg(AMsg.LParam);
  if TabIsFree and (LPending <> nil) and (LPending^.wParam = VK_TAB) then
  begin
    Exit;
  end;

  AMsg.Result := AMsg.Result or DLGC_WANTALLKEYS or DLGC_WANTARROWS;
  if not TabIsFree then
  begin
    AMsg.Result := AMsg.Result or DLGC_WANTTAB;
  end;
end;

function TKeyCaptureEdit.BuildShortcut(AKey: Word; AShift: TShiftState): string;
begin
  var LName := KeyName(AKey);
  if LName = '' then
  begin
    Exit('');
  end;

  Result := '';
  if ssCtrl in AShift then
    Result := Result + 'Ctrl+';

  if ssShift in AShift then
    Result := Result + 'Shift+';

  if ssAlt in AShift then
    Result := Result + 'Alt+';

  Result := Result + LName;
end;

procedure TKeyCaptureEdit.DoChange;
begin
  { 주의: 단축키를 새로 잡아도 포커스는 이 컨트롤에 그대로 있다. }
  NotifyUIAProperty(UIA_ValueValuePropertyId, FUIAValueLast, UIAValue);
  FUIAValueLast := UIAValue;

  if Assigned(FOnChange) then
    FOnChange(Self);
end;

procedure TKeyCaptureEdit.SetBorderLine(const AValue: TBorderLineStyle);
begin
  if FBorderLine <> AValue then
  begin
    if FBorderLine <> blsNone then
      FLineBefore := FBorderLine;
    FBorderLine := AValue;
    Invalidate;
  end;
end;

function TKeyCaptureEdit.GetBorderStyle: TBorderStyle;
begin
  Result := if FBorderLine = blsNone then bsNone else bsSingle;
end;

procedure TKeyCaptureEdit.SetBorderStyle(const AValue: TBorderStyle);
begin
  if AValue <> GetBorderStyle then
    BorderLine := if AValue = bsNone then blsNone else FLineBefore;
end;

function TKeyCaptureEdit.IsEmptyTextStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FEmptyText = CDefaultEmptyText);
end;

function TKeyCaptureEdit.IsStatusTextStored(AIndex: Integer): Boolean;
begin
  if AIndex = 0 then
  begin
    Result := StoredUnlessDefault(Self, FRegisteredText = CDefaultRegisteredText);
  end
  else
  begin
    Result := StoredUnlessDefault(Self, FUnregisteredText = CDefaultUnregisteredText);
  end;
end;

function TKeyCaptureEdit.IsRejectedKeysStored: Boolean;
begin
  { 주의: 다 비운 목록은 기본값이 아니다 — 써야 다시 읽을 때 생성자의 Tab·Shift+Tab 이 지워진다. }
  var LDefault := (FRejected.Count = 2) and SameText(FRejected[0].Shortcut, CDefaultRejected0) and
    SameText(FRejected[1].Shortcut, CDefaultRejected1);
  Result := StoredUnlessDefault(Self, LDefault);
end;

procedure TKeyCaptureEdit.SetRejectedKeys(AValue: TRejectedKeys);
begin
  FRejected.Assign(AValue);
end;

{ 주의: <b>Tab 을 이동으로 넘길 것인가.</b> 둘 중 하나라도 거부 목록에 있으면 이 컨트롤은
  Tab 을 <b>아예 요청하지 않는다</b> — 요청해 놓고 골라 받을 수가 없기 때문이다
  (<c>WM_GETDLGCODE</c> 는 키 하나가 아니라 <b>부류</b>로 답한다). }
function TKeyCaptureEdit.TabIsFree: Boolean;
begin
  Result := FRejected.Contains('Tab') or FRejected.Contains('Shift+Tab');
end;

procedure TKeyCaptureEdit.SetEmptyText(const AValue: string);
begin
  if FEmptyText = AValue then
  begin
    Exit;
  end;

  FEmptyText := AValue;
  if FShortcut = '' then
  begin
    Invalidate;
  end;
end;

procedure TKeyCaptureEdit.SetShowClear(const AValue: Boolean);
begin
  if FShowClear <> AValue then
  begin
    FShowClear := AValue;
    FClearRect := TRect.Empty;
    Invalidate;
  end;
end;

procedure TKeyCaptureEdit.SetStatus(const AValue: TKeyStatus);
begin
  if FStatus <> AValue then
  begin
    FStatus := AValue;
    Invalidate;
  end;
end;

{ <c>index</c> 로 두 프로퍼티가 한 세터를 쓴다 — 하는 일이 같다. }
procedure TKeyCaptureEdit.SetStatusText(AIndex: Integer; const AValue: string);
begin
  if AIndex = 0 then
  begin
    if FRegisteredText = AValue then
    begin
      Exit;
    end;

    FRegisteredText := AValue;
  end
  else
  begin
    if FUnregisteredText = AValue then
    begin
      Exit;
    end;

    FUnregisteredText := AValue;
  end;

  if FStatus <> ksNone then
  begin
    Invalidate;
  end;
end;

function TKeyCaptureEdit.StatusCaption: string;
begin
  case FStatus of
    ksRegistered:   Result := FRegisteredText;
    ksUnregistered: Result := FUnregisteredText;
  else
    Result := '';
  end;
end;

procedure TKeyCaptureEdit.SetShortcut(const AValue: string);
begin
  if FShortcut <> AValue then
  begin
    FShortcut := AValue;
    Invalidate;
  end;
end;

procedure TKeyCaptureEdit.StartCapture;
begin
  if FCapturing then
  begin
    Exit;
  end;

  FPrevShortcut := FShortcut;
  FCapturing := True;
  Invalidate;
end;

procedure TKeyCaptureEdit.StopCapture(ACommit: Boolean);
begin
  if not FCapturing then
  begin
    Exit;
  end;

  FCapturing := False;
  if not ACommit then
    FShortcut := FPrevShortcut;

  Invalidate;
end;

procedure TKeyCaptureEdit.ApplyDensity(ADensity: TDensity);
begin
  inherited;

  var LSize := DensityToSize(ADensity);
  Height := ControlHeightFor(LSize, ControlPPI);

  { 주의: 현재 크기가 라이브러리가 정한 값과 다르면 개발자가 손댄 것이다. 비켜준다. }
  if Font.Size <> BaseFontSize then
  begin
    Exit;
  end;

  { compact 는 caption(12px=9pt), 나머지는 body(14px=10pt). 되돌릴 수도 있어야 하므로
    normal/relaxed 에서도 대입한다 — 기준값을 같이 갱신하므로 불변식은 유지된다. }
  var LScale := tsBody;
  if LSize = csSmall then
  begin
    LScale := tsCaption;
  end;

  { 토큰은 px, VCL Font.Size 는 pt. 96DPI 기준으로 환산한다(DPI 스케일은 VCL 몫). }
  { 주의: 줌만 곱한다 — pt→px 는 캔버스가 PPI 로 하므로 DPI 를 여기서 또 곱하면 두 배다.
    이 곱을 빠뜨리면 ApplyDensity 가 줌으로 커진 글꼴을 <b>원래 크기로 되돌린다</b>. }
  var LPt := Round(MulDiv(TypeScaleSize(LScale, 96), 72, 96) * ZoomFactor);
  if Font.Size <> LPt then
  begin
    GiveFontSize(LPt);
    AdoptFontSizeAsDefault;
  end;
end;

procedure TKeyCaptureEdit.DoEnter;
begin
  inherited;
  StartCapture;
end;

procedure TKeyCaptureEdit.DoExit;
begin
  inherited;
  StopCapture(False);
end;

function TKeyCaptureEdit.CaptureFirst(var AMsg: TWMKeyDown): Boolean;
begin
  Result := False;
  if not FCapturing then
  begin
    Exit;
  end;

  var LShift := KeyDataToShiftState(AMsg.KeyData);
  if LShift * [ssCtrl, ssAlt] = [] then
  begin
    Exit;
  end;

  var LKey: Word := AMsg.CharCode;
  KeyDown(LKey, LShift);
  AMsg.Result := 1;
  Result := True;
end;

procedure TKeyCaptureEdit.CNKeyDown(var AMsg: TWMKeyDown);
begin
  { 주의: VCL 은 KeyDown 보다 먼저(CN_KEYDOWN 의 IsMenuKey) 폼의 단축키를 찾는다 — 그대로 두면 앱에 이미 걸린 조합(Ctrl+S)을
    잡으려는 순간 그 명령이 실행되고 캡처는 일어나지 않는다. 잡는 중에는 Ctrl·Alt 조합을 여기서 받아 끝낸다. }
  if not CaptureFirst(AMsg) then
  begin
    inherited;
  end;
end;

procedure TKeyCaptureEdit.CNSysKeyDown(var AMsg: TWMKeyDown);
begin
  if not CaptureFirst(AMsg) then
  begin
    inherited;
  end;
end;

procedure TKeyCaptureEdit.WMSysChar(var AMsg: TWMSysChar);
begin
  // 잡는 중의 Alt+글자는 메뉴 가속키 찾기·경고음으로 이어지지 않게 삼킨다.
  if FCapturing then
  begin
    AMsg.Result := 0;
    Exit;
  end;

  inherited;
end;

procedure TKeyCaptureEdit.KeyDown(var Key: Word; Shift: TShiftState);
begin
  if not FCapturing then
  begin
    inherited;
    Exit;
  end;

  { 단독 수정자 키는 무시 }
  if (Key = VK_CONTROL) or (Key = VK_SHIFT) or (Key = VK_MENU) or
     (Key = VK_LWIN) or (Key = VK_RWIN) then
  begin
    Key := 0;
    Exit;
  end;

  { 주의: <b>Tab 은 단축키가 아니라 <u>이동</u>이다.</b> 여기서 잡으면 캡처가 끝나지 않은 채
    <b>다음 칸으로 갈 수 없다</b>. 캡처를 <b>되돌리고</b>(값을 바꾸지 않는다) 키를 그대로
    흘려보내 VCL 이 포커스를 옮기게 한다.
    주의: <c>Ctrl</c>·<c>Alt</c> 가 붙은 Tab 은 이동이 아니므로 아래에서 조합으로 받는다. }
  if TabIsFree and (Key = VK_TAB) and (Shift * [ssCtrl, ssAlt] = []) then
  begin
    StopCapture(False);
    Exit;
  end;

  { ESC = 취소 (이전 값 복원) }
  if Key = VK_ESCAPE then
  begin
    StopCapture(False);
    Key := 0;
    Exit;
  end;

  { Backspace (수정자 없음) = 단축키 지우기 }
  if (Key = VK_BACK) and (Shift * [ssCtrl, ssShift, ssAlt] = []) then
  begin
    FShortcut := '';
    StopCapture(True);
    DoChange;
    Key := 0;
    Exit;
  end;

  { 조합 생성 후 커밋 }
  var LCombo := BuildShortcut(Key, Shift);

  { 주의: <b>거부된 조합은 <u>조용히 무시</u>한다.</b> 캡처는 그대로 두어 다음 키를 기다린다 —
    「안 된다」고 값을 지워 버리면 <b>쓰던 단축키까지 잃는다</b>. 사용자는 다른 키를
    누르거나 <c>Esc</c> 로 나가면 된다. }
  if FRejected.Contains(LCombo) then
  begin
    Key := 0;
    Exit;
  end;

  if LCombo <> '' then
  begin
    FShortcut := LCombo;
    StopCapture(True);
    DoChange;
  end;

  Key := 0;
end;

procedure TKeyCaptureEdit.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LHot := (not FClearRect.IsEmpty) and FClearRect.Contains(Point(AX, AY));
  if LHot <> FClearHot then
  begin
    FClearHot := LHot;
    Invalidate;
  end;
end;

procedure TKeyCaptureEdit.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  { 주의: <b>지우기가 캡처보다 먼저다.</b> 뒤에 두면 ×를 누르는 순간 <c>StartCapture</c> 가
    먼저 걸려 <b>다음 키 입력을 기다리는 상태</b>가 되고, 지워진 것이 그 자리에서
    다시 덮인다. }
  if (AButton = mbLeft) and (not FClearRect.IsEmpty) and
     FClearRect.Contains(Point(AX, AY)) then
  begin
    StopCapture(True);
    Shortcut := '';
    DoChange;
    Exit;
  end;

  if AButton = mbLeft then
  begin
    if not Focused then
    begin
      SetFocus;   { DoEnter → StartCapture }
    end
    else
    begin
      StartCapture;
    end;
  end;
end;

procedure TKeyCaptureEdit.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 상태 산정 — 비활성 > 캡처(포커스) > 호버 > 일반 }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if FCapturing then
  begin
    LState := ssFocus;
  end
  else
  if FHot then
  begin
    LState := ssHover;
  end;

  var LStyle := BlendedStyle(LState);
  { backdrop — 둥근 모서리 바깥 호스트 배경. 주의: 본체(main) Bg 규칙을 일부러 두지 않았다 —
    아래 box 배경(같은 LStyle.Bg 필드)과 의미가 달라, 규칙을 걸면 여기가 box 색으로
    오염된다(Vcl.StyleDefaults.pas 상단 주석과 같은 함정). box 는 대신 부분(::box) 으로
    분리했다. 여기는 항상 미설정 폴백(Theme('bg') = 회귀 0)만 탄다. }
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, Theme('bg'), LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  { 외곽선 색·불투명도(alpha) — 기존 4-arg DrawRoundRectOutline 은 4번째 인자를 alpha 에
    바인딩했다(width 는 항상 기본 1.0). 그 동작을 명시적 alpha 로 재현: 평시 0.8 / 캡처 중 1.0. }
  var LBorder := Theme('border');
  var LAlpha: Single := 0.8;
  if FCapturing then
  begin
    LBorder := Theme('accent');
    LAlpha := 1.0;
  end
  else
  if FHot then
  begin
    LBorder := Theme('text.secondary');
  end;

  { box 배경 — 코너 반지름은 전역 설정(radius.md)을 따른다(모든 에디터 동일). device px.
    부분(part) 스타일 'box' — 위 backdrop 과 같은 필드를 공유하지 않도록 분리했다. }
  var LRadius := ControlRadius(LStyle.Radius, CurrentPPI);
  { 주의: 이 색이 아래 <b>키 캡의 바닥</b>이 된다 — 캡 배경을 여기서 뽑아야 스타일이 box 색을
    바꿔도 대비가 따라온다. 칠하지 않는(투명) 경우엔 <c>ResolveStyleColor</c> 가 센티넬을
    돌려주므로 그 값을 쓰면 안 되고, 폴백을 그대로 둔다. }
  var LCapBase := Theme('control.bg');
  var LBoxBg: TColor;
  if ResolveStyleColor(ResolvedPartStyle('box', LState).Bg, Theme('control.bg'), LBoxBg) then
  begin
    D2D.FillRoundRect(ClientRect, LRadius, LBoxBg);
    LCapBase := LBoxBg;
  end;

  { 테두리 — 스타일 BorderColor 지정 시 교체(미지정이면 상태색) }
  var LBorderStyled: TColor;
  if ResolveStyleColor(LStyle.BorderColor, LBorder, LBorderStyled) then
  begin
    RenderBorderStyle(D2D, ClientRect, FBorderLine, LBorderStyled, 1.0, LRadius,
      CurrentPPI, FCapturing, LAlpha);
  end;

  { 문자열 색 — 주의: 캐스케이드로 옮기지 않았다. "값 없음(em dash)" 분기는 상태가 아니라
    데이터(FShortcut='')라 상태 셀렉터로 표현할 수 없다 — 여기에 본체 fg 규칙을 걸면
    캐스케이드가 이 데이터 의존 분기보다 항상 우선해 em dash 가 진한 색으로 보이는
    회귀가 난다(리포트 참조). }
  var LText := FShortcut;
  var LColor := Theme('text');
  if FCapturing then
  begin
    LText := FPromptText;
    LColor := Theme('text.secondary');
  end
  else
  if FShortcut = '' then
  begin
    { 주의: <b>「없음」도 하나의 상태다.</b> em dash 하나는 <b>글자가 안 나온 것</b>처럼 보여
      「지워졌다」인지 「아직 안 그려졌다」인지 알 수 없다 — 그래서 글로 적는다.
      주의: <b>본문 색을 쓰지 않는다.</b> 진짜 단축키와 같은 색이면 <c>[없음]</c> 이라는
      <b>단축키를 지정한 것처럼</b> 보인다. 「지금 아무 일도 안 한다」는 뜻이 색으로
      먼저 읽혀야 한다. }
    LText := FEmptyText;
    LColor := Theme('status.warning');
  end;

  { 텍스트 — 폰트/색 스타일 적용(미지정 시 기존 유지) }
  StyleApplyFont(LStyle);

  { 좌우 여백은 밀도를 따른다(ControlPadding 은 이미 device px 를 반환하므로 다시 스케일하지 않는다). }
  var LPad := ControlPadding(DensityToSize(ResolvedDensity), CurrentPPI);

  { ── 단축키는 <b>키 캡</b>으로 그린다 ──────────────────────────────────────
    주의: <b>메뉴가 단축키를 보여 주는 방식과 같게</b> 한다 — 같은 것을 두 군데서 다르게
      그리면 「이 칸의 Ctrl+S」와 「메뉴의 Ctrl+S」가 같은 것으로 읽히지 않는다.
      그리는 구현은 <c>Vcl.Direct2D.DrawKbdCap</c> <b>한 곳</b>이다.
    주의: <b>캡으로 그리는 것은 실제 단축키뿐이다.</b> 입력 대기 문구와 「없음」은 <b>글</b>이지
      키가 아니다 — 캡에 넣으면 그것까지 눌러야 할 키로 읽힌다. }
  var LAsCaps := (not FCapturing) and (FShortcut <> '');

  { 주의: <b>본문 폭을 배지보다 <u>먼저</u> 잰다.</b> 배지가 먼저 자리를 차지하면 긴 조합이
    <c>…</c> 로 줄어든다. 이 칸의 본문은 단축키이고 배지는 곁들이라, 자리가 모자라면
    <b>곁들이를 뺀다</b> — 키 이름은 줄이지 않는다. }
  var LContentW: Integer;
  if LAsCaps then
  begin
    LContentW := D2D.MeasureKbdCap(LText);
  end
  else
  begin
    LContentW := D2D.TextWidth(LText);
  end;

  { ── 상태 배지 ──────────────────────────────────────────────────────────
    주의: 수치는 96DPI 논리값을 <c>MulDiv</c> 로 올린다(<c>ControlPadding</c> 은 이미
      device px 라 다시 스케일하지 않는다 — 섞지 말 것). }
  var LRight := Width - LPad;

  { ── 지우기 (×) ────────────────────────────────────────────────────────
    주의: <b>가장 바깥(오른쪽 끝)</b>이다 — 편집기의 지우기가 늘 그 자리에 있어 손이 먼저
      간다. 배지는 그 안쪽으로 밀린다.
    주의: <b>값이 있을 때만</b> 그린다. 지울 것이 없는데 ×가 있으면 무엇이 지워질지 알 수 없다.
    주의: <b>입력 대기 중에도 그린다</b> — 칸을 누르면 캡처가 시작되므로, 그때 사라지면
      누르러 가는 동작이 곧 그것을 없애 <b>영영 못 누른다</b>. }
  FClearRect := TRect.Empty;
  if FShowClear and (FShortcut <> '') and Enabled then
  begin
    var LBox := MulDiv(18, CurrentPPI, 96);
    FClearRect := Rect(LRight - LBox, (Height - LBox) div 2, LRight,
      (Height - LBox) div 2 + LBox);

    if FClearHot then
    begin
      D2D.FillRoundRect(FClearRect, ControlRadius(LStyle.Radius, CurrentPPI) div 2,
        Theme('text.secondary'), 0.15);
    end;

    var LGlyph := Theme('text.secondary');
    if FClearHot then
    begin
      LGlyph := Theme('text');
    end;

    D2D.DrawClose(FClearRect.CenterPoint.X, FClearRect.CenterPoint.Y,
      MulDiv(8, CurrentPPI, 96), LGlyph);

    LRight := FClearRect.Left - MulDiv(4, CurrentPPI, 96);
  end;

  var LBadge := StatusCaption;
  if (FStatus <> ksNone) and (LBadge <> '') and Enabled then
  begin
    { 주의: <b>본문보다 두 호 작게</b>. 배지는 <b>곁들이</b>라 단축키와 크기가 비슷하면 둘이 맞서 보이고, 정작 읽어야 할 단축키가
      뒤로 밀린다. 다 그린 뒤 <b>반드시 되돌린다</b>(아래) — 안 그러면 단축키까지 작아진다. }
    var LBadgeSize := Font.Size - 2;
    if LBadgeSize < 7 then
    begin
      LBadgeSize := 7;
    end;

    D2D.SetFont(Font.Name, LBadgeSize);

    { 주의: <b>칩 크기를 <u>글자를 재서</u> 잡는다.</b> 높이를 상수로 박으면 글줄이 겨우 들어가
      <b>글자가 위아래로 눌려 보이고</b>, DPI 를 올릴수록 심해진다 — 글자는 글꼴 크기를 따라
      커지는데 상자는 96DPI 상수를 스케일한 값이라 같은 비율로 자라지 않는다. 그래서
      <c>TextHeight</c> 에 여백을 더해 <b>글자가 상자를 정한다</b>. }
    var LChipPad := MulDiv(5, CurrentPPI, 96);
    var LChipVPad := MulDiv(1, CurrentPPI, 96);
    var LChipTh := D2D.TextHeight(LBadge);
    var LChipH := LChipTh + LChipVPad * 2;
    var LChipW := D2D.TextWidth(LBadge) + LChipPad * 2;
    var LChip := Rect(LRight - LChipW, (Height - LChipH) div 2,
      LRight, (Height - LChipH) div 2 + LChipH);

    { 주의: 칸이 좁으면 <b>배지를 포기한다</b> — 글자를 밀어내면서까지 보일 것이 아니다.
      단축키가 본문이고 배지는 곁들이다.
      주의: 기준은 <b>「단축키가 통째로 들어가고도 남는가」</b>다. 고정 폭과 견주면 짧은 키에서만
        맞고, 조합이 길어지면 배지가 남아 본문을 자른다. }
    if LChip.Left >= LPad + LContentW + MulDiv(8, CurrentPPI, 96) then
    begin
      { 주의: <b>잘 된 것은 조용히, 안 된 것만 눈에.</b> 등록됨은 <b>정상 상태</b>라 알릴 것이 없다 —
        초록으로 칠하면 <b>문제 상태와 같은 무게</b>로 읽혀, 화면을 훑을 때마다 눈이
        그리로 끌린다. 사람이 알아야 하는 것은 <b>못 잡았을 때</b>뿐이다.
        주의: 그래서 정상은 <c>text.secondary</c> 다 — 「지금 이렇다」를 말하되 앞에 나서지 않는다.
        주의: <c>status.danger</c> 는 그대로 둔다 — 그건 <b>봐야 하는</b> 상태다. }
      var LTone := Theme('text.secondary');
      var LFill := 0.10;
      var LEdge := 0.25;

      if FStatus = ksUnregistered then
      begin
        LTone := Theme('status.danger');
        LFill := 0.12;
        LEdge := 0.45;
      end;

      var LChipR := ControlRadius(LStyle.Radius, CurrentPPI) div 2;
      { 주의: <b>배경은 같은 색을 옅게</b> 깐다 — 별도 토큰을 만들면 테마마다 손봐야 한다. }
      D2D.FillRoundRect(LChip, LChipR, LTone, LFill);
      D2D.DrawRoundRectOutline(LChip, LChipR, LTone, LEdge);

      { 주의: <c>DrawTextRect</c> 를 쓰지 않는다 — 그쪽은 좌우 <b>양쪽</b>에 패딩을 먹이고
        넘치면 <c>…</c> 로 줄인다. 칩은 글자에 딱 맞게 잰 상자라 그 두 가지가 모두
        <b>글자를 눌러 보이게</b> 만든다. 잰 값으로 자리를 잡아 그냥 그린다. }
      D2D.DrawText(LBadge, LChip.Left + LChipPad, LChip.Top + LChipVPad, LTone);

      LRight := LChip.Left - LChipPad;
    end;

    { 주의: 글꼴을 되돌린다 — 아래 단축키가 배지 크기로 그려지면 안 된다. }
    StyleApplyFont(LStyle);
  end;

  var LTextDraw: Boolean;
  var LTextCol := StyleTextColor(LStyle, LColor, LTextDraw);
  if LTextDraw then
  begin
    if LAsCaps then
    begin
      { 주의: 캡 바닥은 <b>칸 자신의 색</b>이다 — 색을 뽑는 식은 <c>DrawShortcutText</c> 한
        곳에 있다(메뉴도 같은 것을 쓴다).
        주의: 높이는 캔버스에 묻는다 — 캡은 고정 pt 라 배율을 손으로 계산하면 어긋난다. }
      DrawShortcutText(D2D, LPad, (Height - D2D.KbdCapHeight) div 2, LText,
        LCapBase, LTextCol);
    end
    else
    begin
      D2D.DrawTextRect(Rect(LPad, 0, LRight, Height), LText, taLeftJustify, LTextCol);
    end;
  end;
end;

function TKeyCaptureEdit.UIARole: TUIARole;
begin
  Result := urEdit;
end;

function TKeyCaptureEdit.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TKeyCaptureEdit.UIAValue: string;
begin
  Result := FShortcut;

  { 주의: <b>배지도 값에 넣는다.</b> 눈에는 보이는데 스크린리더에는 없는 상태가 되면,
    화면을 못 보는 사용자는 <b>단축키가 먹지 않는 이유를 알 길이 없다</b>.
    주의: <c>UIASetValue</c> 는 여전히 단축키만 받는다 — 여기는 읽기 전용 서술이다. }
  var LBadge := StatusCaption;
  if (FStatus <> ksNone) and (LBadge <> '') then
  begin
    if Result = '' then
    begin
      Result := LBadge;
    end
    else
    begin
      Result := Result + ', ' + LBadge;
    end;
  end;
end;

function TKeyCaptureEdit.UIAPatterns: TUIAPatterns;
begin
  Result := [upValue];
end;

function TKeyCaptureEdit.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TKeyCaptureEdit.UIAInvoke;
begin
  // Invoke 패턴 미지원(Value 로 노출) — 무동작.
end;

function TKeyCaptureEdit.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TKeyCaptureEdit.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function TKeyCaptureEdit.UIAReadOnly: Boolean;
begin
  Result := False;
end;

procedure TKeyCaptureEdit.UIASetValue(const AValue: string);
begin
  // 실제 캡처 커밋 경로(KeyDown)와 동일하게 값 변경 후 DoChange 를 호출해 OnChange 를 통지한다
  // (Shortcut 대입만으로는 SetShortcut 이 Invalidate 만 수행 — OnChange 미발생 결함 수정).
  Shortcut := AValue;
  DoChange;
end;

function TKeyCaptureEdit.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TKeyCaptureEdit.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TKeyCaptureEdit.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TKeyCaptureEdit.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TKeyCaptureEdit.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TKeyCaptureEdit.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TKeyCaptureEdit.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TKeyCaptureEdit.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TKeyCaptureEdit.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TKeyCaptureEdit.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TKeyCaptureEdit.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

end.
