unit Vcl.IdleLock;

{ Locks the app while you are away, and unlocks it with a preset password or Windows Hello.

  Warning: this is not an OS lock. What it blocks is input to this app:
    keys, mouse, shortcuts, menus, window switching, all of it. It does not block system-wide input:
    (1) <c>Ctrl+Alt+Del</c> cannot be blocked in principle, (2) swallowing with a low-level hook makes security
    products treat it as a block target, and (3) if our process hangs, the computer becomes unresponsive.
    To lock the seat completely use <c>Win+L</c>: this does not replace it.
    Write that limit in the documentation and on screen. Otherwise someone will report this as a security
    control, and at that moment this component makes a promise it cannot keep.

  Warning: the unlock means are <u>picked automatically from what is usable</u> (like the OS login screen).
    If Hello (fingerprint, face, PIN) is set up, its button appears; otherwise it does not.
    The password is set by the app in advance and only its hash is held.

  Warning: the password is not held in plain text: it is an Argon2id hash (<c>TCrypt</c>).
    Do not even leave the hash as is in a file; the app had better wrap it once more with DPAPI
    (<c>TCrypt.ProtectData</c>), so that even if the file is taken it cannot be used outside that computer.

  Warning: the app chooses what to use. With <c>IdleSeconds</c> 0, idle time is not watched:
    <c>Lock</c> still works (an app that uses only a "step away" button).

  Warning: the form of this unit (<c>TIdleLockCover</c>) is a code form made with <c>CreateNew</c>,
    so there is no <c>.dfm</c>. It is correct even if the encoding hook warns. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.Messages,
  System.Classes,
  System.SysUtils,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.ExtCtrls,
  Vcl.Graphics,
  Vcl.ButtonEdit,
  Vcl.Buttons,
  Vcl.Direct2D,
  Vcl.Labels,
  Vcl.OtpInput;
{$ENDREGION}

const
  { Self message telling to show the OS confirmation window after the cover is visible (TIdleLockCover.DoShow). }
  CM_SCLOCK_DEFERRED = WM_APP + $5C1;

type
  /// <summary>When the lock settings are wrong.</summary>
  EIdleLock = class(Exception);

  /// <summary>Means usable to unlock.</summary>
  TUnlockMethod = (
    /// <summary>A preset password.</summary>
    umPassword,
    /// <summary>A preset numeric PIN. The number of digits is <c>PinDigits</c>.</summary>
    /// <remarks>
    ///   Warning: different from the Windows Hello PIN. This is a number set by this app —
    ///   it is used even on computers without Hello and is typed faster than a password (on sites where people are not
    ///   away long, using only this is common).
    /// </remarks>
    umPin,
    /// <summary>Windows account password: the OS shows the window and we only verify.</summary>
    /// <remarks>
    ///   Warning: chosen instead of an app password. An app keeping its own password adds one more thing to
    ///   remember and a responsibility to store it — verifying with the account has neither.
    ///   Instead, an OS window appears every time, and with a domain account it may pause briefly while asking
    ///   the controller.
    ///   <para>Warning: to use Hello or PIN this is better —
    ///   one OS window shows everything set up on that computer (fingerprint, face, PIN, password).
    ///   So <c>UseAccount</c> is on by default.</para>
    /// </remarks>
    umAccount,
    /// <summary>Windows Hello: fingerprint, face, PIN.</summary>
    umHello
  );
  /// <summary>Set of unlock means to offer on the lock screen.</summary>
  TUnlockMethods = set of TUnlockMethod;

  /// <summary>Just before locking. Setting <c>AAllow</c> to <c>False</c> prevents the lock.</summary>
  /// <remarks>
  ///   Warning: gives a chance to prevent it — while saving or with a dialog open, putting a cover over it
  ///   traps the user.
  /// </remarks>
  TIdleLockQueryEvent = procedure(ASender: TObject; var AAllow: Boolean) of object;

  /// <summary>When the app draws the cover itself.</summary>
  TIdleLockPaintEvent = procedure(ASender: TObject; ACanvas: TCanvas;
    const ARect: TRect) of object;

  /// <summary>After the lock is released: tells what unlocked it.</summary>
  TIdleLockUnlockEvent = procedure(ASender: TObject;
    AMethod: TUnlockMethod) of object;

  TIdleLock = class;

  /// <summary>Window that covers the app windows. Made by <c>TIdleLock</c>: do not create it yourself.</summary>
  TIdleLockCover = class(TWinForm)
  private
    { The OS confirmation means picked before the cover is shown: DoShow brings it up. None if umPin. }
    FDeferredMethod: TUnlockMethod;
    FAvailable: TUnlockMethods;
    FCurrent: TUnlockMethod;
    FD2D: TD2DCanvas;
    FEdit: TButtonEdit;
    FMsg: TLabel;
    FOptionBtns: array[TUnlockMethod] of TImageButton;
    FOptionsLink: TLinkLabel;
    FPin: TOtpInput;
    FOptionsShown: Boolean;
    FOwnerLock: TIdleLock;
    FUserName: string;

    procedure AccountClick(ASender: TObject);
    /// <summary>Switches the means shown now: on pressing the "sign-in options" icon.</summary>
    procedure ChooseMethod(AMethod: TUnlockMethod);
    /// <summary>Focus on the input box of the current means. Only when the window is visible.</summary>
    procedure FocusInput;
    procedure HelloClick(ASender: TObject);
    procedure Layout;
    procedure OptionClick(ASender: TObject);
    /// <summary>When "sign-in options" is pressed: unfolds or folds the icon row.</summary>
    procedure OptionsLinkClick(ASender: TObject);
    procedure PasswordKeyPress(ASender: TObject; var AKey: Char);
    /// <summary>Scales a 96 DPI logical value to this cover's current scale.</summary>
    function  Px(AValue: Integer): Integer;
    /// <summary>Says it is wrong and empties the input box.</summary>
    procedure Reject(const AText: string);
    /// <summary>Tries to unlock with the current means.</summary>
    procedure Submit;
    /// <summary>Submits right away when the PIN cells are all filled.</summary>
    procedure PinComplete(ASender: TObject);
    procedure UnlockClick(ASender: TObject);
  protected
    procedure CMDeferredMethod(var AMsg: TMessage); message CM_SCLOCK_DEFERRED;
    { Closes only once authentication is done: see the implementation below. }
    function  CloseQuery: Boolean; override;
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure DoShow; override;
    procedure Paint; override;
    procedure Resize; override;
  public
    /// <summary>Creates covers to hide all visible app windows and prepares the usable unlock means.</summary>
    constructor CreateCover(AOwnerLock: TIdleLock); reintroduce;
    destructor Destroy; override;

    /// <summary>Gives focus only when it can: silently passes if it cannot receive it.</summary>
    /// <remarks>
    ///   Warning: VCL <c>SetFocus</c> throws <c>EInvalidOperation</c> when hidden or disabled.
    ///   Focus is a convenience, so failure has no reason to be an exception.
    /// </remarks>
    procedure SetFocus; override;
  end;

  /// <summary>
  ///   Locks the app while you are away. Unlocked with a preset password or Windows Hello.
  /// </summary>
  /// <remarks>
  ///   Warning: it is a component placed on a form — not built into the form class. Apps not using
  ///   <c>TMainForm</c> (dialog tools, tray apps) must be able to use it too, and if it were fixed in the class
  ///   hierarchy, turning it off and on would not be a matter of one property.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TIdleLock = class(TComponent)
  private
    FCover: TIdleLockCover;
    FIdleSeconds: Integer;
    { Time it was last unlocked (GetTickCount): idle is measured from the later of this and the system's last input. }
    FUnlockedTick: Cardinal;
    { Warning: the cover puts in what unlocked it: <c>OnUnlocked</c> reports it. }
    FLastMethod: TUnlockMethod;
    FLocked: Boolean;
    FMessage: string;
    FPasswordHash: string;
    FPinDigits: Integer;
    FPinHash: string;
    FTimer: TTimer;
    FTitle: string;
    FUseAccount: Boolean;
    FUseHello: Boolean;

    FOnBeforeLock: TIdleLockQueryEvent;
    FOnLocked: TNotifyEvent;
    FOnPaintCover: TIdleLockPaintEvent;
    FOnUnlocked: TIdleLockUnlockEvent;

    /// <summary>Seconds since the last input. <c>0</c> if it cannot be measured.</summary>
    function  IdleElapsed: Integer;
    procedure SetIdleSeconds(const AValue: Integer);
    procedure TimerTick(ASender: TObject);
    procedure SetPinHash(const AValue: string);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Unlock means usable now on this computer with these settings.</summary>
    /// <remarks>
    ///   Warning: the same rule as the OS login screen — only what is set up is shown.
    ///   Showing the button on a computer without Hello does nothing when pressed.
    ///   Warning: if empty, <see cref="Lock"/> does not lock — a lock that cannot be opened is not fastened.
    /// </remarks>
    function  AvailableMethods: TUnlockMethods;

    /// <summary>Whether the password is correct.</summary>
    /// <remarks>Warning: a hash comparison — plain text is not held.</remarks>
    function  CheckPassword(const APlain: string): Boolean;

    /// <summary>Whether the PIN is correct.</summary>
    function  CheckPin(const APlain: string): Boolean;

    /// <summary>Locks now.</summary>
    /// <returns><c>True</c> if locked. <c>False</c> if already locked, prevented, or there is no unlock means.</returns>
    /// <remarks>
    ///   Warning: does not return until unlocked — because the cover is modal.
    ///   Called from a "step away" button, its handler stays inside it. Background work runs on threads, so it
    ///   continues (synthesis and transfer do not stop).
    ///   <para>Warning: why modal: filtering messages always leaves some path missed.
    ///   <c>ShowModal</c> disables all other windows of the app.</para>
    /// </remarks>
    function  &Lock: Boolean;

    /// <summary>Sets the password. An empty string turns password unlock off.</summary>
    /// <remarks>
    ///   Warning: plain text is not stored — only the Argon2id hash remains in <see cref="PasswordHash"/>.
    ///   The app saves that value in settings and puts it back on the next run.
    ///   Warning: do not leave the hash bare either — wrapping it once more with <c>TCrypt.ProtectData</c>
    ///     (DPAPI) makes it unusable outside that computer even if the file is taken.
    /// </remarks>
    procedure SetPassword(const APlain: string);

    /// <summary>Sets the PIN. An empty string turns PIN unlock off.</summary>
    /// <remarks>
    ///   Warning: the digit count must match <see cref="PinDigits"/> so it agrees with the cover's cell count —
    ///   if not, the user can fill them all and it never unlocks. The digit count is matched here too.
    ///   Warning: the same Argon2id hash as the password — four digits make the hash look weak, but it is a
    ///     slow hash, so offline guessing takes time too.
    /// </remarks>
    procedure SetPin(const APlain: string);

    /// <summary>Whether it is locked now. Looked at when the app blocks paths outside the window, such as a tray menu.</summary>
    property Locked: Boolean read FLocked;

    /// <summary>Argon2id hash of the password. The app saves it in settings and puts it back.</summary>
    /// <remarks>Warning: not <c>published</c> — a value that must not remain in the <c>.dfm</c>.</remarks>
    property PasswordHash: string read FPasswordHash write FPasswordHash;

    /// <summary>Argon2id hash of the PIN. The app saves it in settings and puts it back.</summary>
    property PinHash: string read FPinHash write SetPinHash;
  published
    /// <summary>Locks after this long without input (seconds). <c>0</c> does not watch idle time.</summary>
    /// <remarks>
    ///   Warning: <see cref="Lock"/> works even at <c>0</c> — some apps use only a "step away" button.
    ///   So there is no separate <c>Enabled</c> (no state where the two contradict each other).
    ///   Warning: it watches system-wide idle (<c>GetLastInputInfo</c>) — while the user is using another
    ///     app it does not lock. Hooking only our window would lock then.
    /// </remarks>
    property IdleSeconds: Integer read FIdleSeconds write SetIdleSeconds default 0;

    /// <summary>Text shown large on the cover. The app title if empty.</summary>
    property Title: string read FTitle write FTitle;

    /// <summary>Notice shown on the cover.</summary>
    property Message: string read FMessage write FMessage;

    /// <summary>Number of PIN cells. <see cref="SetPin"/> sets this value to match.</summary>
    property PinDigits: Integer read FPinDigits write FPinDigits default 4;

    /// <summary>Whether to offer the Windows account password as an unlock means.</summary>
    /// <remarks>
    ///   Warning: can be on together with the app password — with both on, two buttons appear.
    ///   Usually pick only one: whether the app keeps its own password or leaves it to the OS.
    ///   Warning: on a computer without it, no button appears even if this is <c>True</c>.
    /// </remarks>
    property UseAccount: Boolean read FUseAccount write FUseAccount default True;

    /// <summary>Whether to offer Windows Hello as an unlock means if usable.</summary>
    /// <remarks>Warning: on a computer without it, no button appears even if this is <c>True</c>.</remarks>
    property UseHello: Boolean read FUseHello write FUseHello default True;

    /// <summary>Just before locking: a chance to prevent it.</summary>
    property OnBeforeLock: TIdleLockQueryEvent read FOnBeforeLock write FOnBeforeLock;
    /// <summary>After locking.</summary>
    property OnLocked: TNotifyEvent read FOnLocked write FOnLocked;
    /// <summary>When drawing the cover yourself. The default look if not hooked.</summary>
    property OnPaintCover: TIdleLockPaintEvent read FOnPaintCover write FOnPaintCover;
    /// <summary>After unlocking: comes with what unlocked it.</summary>
    property OnUnlocked: TIdleLockUnlockEvent read FOnUnlocked write FOnUnlocked;
  end;

implementation

{$REGION 'uses'}
uses
  System.Crypt,
  Vcl.UIAProvider,
  System.UserConsent,
  System.WinCred;
{$ENDREGION}

{$REGION 'TIdleLockCover'}

const
  { 「로그인 옵션」 아이콘 줄. SvgIcons 에 실재하는 이름만 쓴다. }
  METHOD_ICON: array[TUnlockMethod] of string =
    ('field-password', 'key', 'users', 'shield');
  METHOD_HINT: array[TUnlockMethod] of string =
    ('비밀번호', 'PIN', 'Windows 계정', 'Windows Hello');

  { 입력칸 안내 글 — OS 도 「PIN」·「암호」라고만 적는다. }
  METHOD_PLACEHOLDER: array[TUnlockMethod] of string =
    ('비밀번호', 'PIN', '', '');

  AVATAR_R = 44;      { 아바타 반지름 }
  GAP_NAME = 24;      { 아바타 아래 이름까지 }
  GAP_INPUT = 30;     { 이름 아래 입력칸까지 }
  EDIT_W = 280;
  EDIT_H = 34;

constructor TIdleLockCover.CreateCover(AOwnerLock: TIdleLock);
begin
  inherited CreateNew(nil);

  FOwnerLock := AOwnerLock;

  BorderStyle := bsNone;
  Position := poDesigned;
  Color := $00201A16;
  KeyPreview := True;

  { 주의: <b>앱 창을 모두 덮는다.</b> 모달이라 조작은 이미 막히지만, 덮개는 <b>화면을
    가리는</b> 몫이다 — 자리를 비운 사이 어깨너머로 보이는 것을 막는 것이 이 기능의
    실제 값어치다.
    주의: 창이 여럿이면 그 합집합을 덮는다. 사이가 벌어져 있으면 그 빈 자리도 덮이는데,
      가리는 쪽으로 틀리는 편이 안전하다. }
  var LRect := TRect.Empty;
  for var I := 0 to Screen.WinFormCount - 1 do
  begin
    var LForm := Screen.WinForms[I];

    { 주의: 최소화한 창은 뺀다 — 그 BoundsRect 는 화면 밖(-32000)이라 합집합이 화면 밖으로 가, 덮개와 입력칸이 보이지 않은
      채 모달에 막혀 앱이 멈춘 것처럼 보였다. }
    if LForm.Visible and (LForm <> Self) and (LForm.WindowState <> wsMinimized) and not IsIconic(LForm.Handle) then
    begin
      if LRect.IsEmpty then
      begin
        LRect := LForm.BoundsRect;
      end
      else
      begin
        LRect.Union(LForm.BoundsRect);
      end;
    end;
  end;

  if LRect.IsEmpty then
  begin
    LRect := Screen.WorkAreaRect;
  end;

  { 주의: 입력칸은 덮개 가운데에 놓인다 — 창들이 여러 모니터에 걸치면 그 가운데가 모니터 경계나 화면 밖에 놓일 수 있다.
    덮을 자리는 그 합집합 그대로 두되, 가운데가 어느 모니터에도 없으면 주 창이 있는 모니터의 작업 영역으로 줄인다. }
  if Screen.MonitorFromPoint(LRect.CenterPoint, mdNull) = nil then
  begin
    var LMain := Application.MainForm;
    if Assigned(LMain) then
    begin
      LRect := Screen.MonitorFromWindow(LMain.Handle).WorkareaRect;
    end
    else
    begin
      LRect := Screen.WorkAreaRect;
    end;
  end;

  // 주의: TWinForm.CreateNew 는 DPI 를 맞추지 않아 CurrentPPI 가 96 에 머문다 — 그대로 두면 Layout 의
  //   Px() 와 자식 컨트롤이 150% 화면에서도 1배로 남는다. 덮을 자리의 모니터 배율로 한 번 맞춘다.
  //   BoundsRect 보다 먼저여야 한다 — 뒤에 하면 이미 화면 좌표인 창 크기까지 불어난다.
  var LMonitor := Screen.MonitorFromRect(LRect);
  if Assigned(LMonitor) and (LMonitor.PixelsPerInch <> CurrentPPI) then
  begin
    ScaleForPPI(LMonitor.PixelsPerInch);
  end;

  BoundsRect := LRect;

  FAvailable := [];
  if Assigned(FOwnerLock) then
  begin
    FAvailable := FOwnerLock.AvailableMethods;
  end;

  { 주의: 윈도 잠금 화면처럼 <b>사용자 이름</b>을 보인다 — 누구로 잠갔는지가 보여야
    공용 PC 에서 「내가 풀 수 있는 화면인가」를 알 수 있다. }
  var LBuf: array[0..255] of Char;
  var LLen: DWORD := Length(LBuf);
  if GetUserName(LBuf, LLen) then
  begin
    FUserName := LBuf;
  end;

  { 주의: <b>PIN 은 전용 컨트롤이다</b>(<c>TOtpInput</c>) — 자릿수가 정해져 있어
    칸을 나누면 <b>몇 자리를 쳐야 하는지</b>가 그대로 보이고, 다 채우면 스스로
    제출된다. 비밀번호는 길이를 모르니 한 칸이 맞다 — <b>수단마다 맞는 컨트롤</b>이
    따로 있다. }
  if umPin in FAvailable then
  begin
    FPin := TOtpInput.Create(Self);
    FPin.Parent := Self;
    FPin.Digits := FOwnerLock.PinDigits;
    FPin.PasswordChar := '●';
    FPin.OnComplete := PinComplete;
  end;

  if umPassword in FAvailable then
  begin
    { 주의: <b><c>TPasswordEdit</c> 을 안 쓴다.</b> 그것은 버튼이 <b>하나뿐이라고
      가정</b>해 <c>DrawButton</c> 이 <b>모든 버튼을 눈으로</b> 그린다 — 화살표를 더하면
      그것까지 눈이 된다.
      주의: 그리고 <b>「보기」 단추는 잠금 화면에 있으면 안 된다</b> — 어깨너머로 보는
      것을 막자는 화면인데 단추 하나로 평문을 보여 준다. OS 잠금 화면에도 없다.
      → <c>TButtonEdit</c> 에 <c>PasswordChar</c> 를 직접 준다(그 속성은 <c>TEdit</c> 에 있다). }
    FEdit := TButtonEdit.Create(Self);
    FEdit.Parent := Self;
    FEdit.PasswordChar := '●';
    FEdit.ShowClearButton := False;   { OS 는 화살표 하나만 둔다 }
    FEdit.OnKeyPress := PasswordKeyPress;

    var LGo := FEdit.Buttons.Add('chevron-right');
    LGo.Hint := '확인';
    LGo.OnClick := UnlockClick;
  end;

  FMsg := TLabel.Create(Self);
  FMsg.Parent := Self;
  FMsg.Font.Color := $008080FF;   { 오류는 붉은빛 — 어두운 바탕에서 읽힐 만큼만 }
  FMsg.AutoSize := True;

  { 주의: 「로그인 옵션」은 <b>글자 링크</b>다(OS 와 같다) — 누르면 아래에 아이콘 줄이
    편다. 처음부터 아이콘을 다 보이면 「무엇을 치라는 것인지」가 흐려진다. }
  FOptionsLink := TLinkLabel.Create(Self);
  FOptionsLink.Parent := Self;
  FOptionsLink.Caption := '로그인 옵션';
  FOptionsLink.OnClick := OptionsLinkClick;

  for var LM := Low(TUnlockMethod) to High(TUnlockMethod) do
  begin
    if not (LM in FAvailable) then
    begin
      Continue;
    end;

    { 주의: <c>TImageButton</c> 이다 — <c>TButton</c> 에는 <c>IconSize</c> 가 없어
      44px 칸에 16px 아이콘이 넘치게 작게 들어앉는다. }
    var LBtn := TImageButton.Create(Self);
    LBtn.Parent := Self;
    LBtn.Tag := Ord(LM);
    LBtn.OnClick := OptionClick;
    LBtn.Hint := METHOD_HINT[LM];
    LBtn.ShowHint := True;
    LBtn.IconName := METHOD_ICON[LM];
    LBtn.IconSize := 22;
    LBtn.Visible := False;
    FOptionBtns[LM] := LBtn;
  end;

  { 주의: <b>첫 수단은 가장 빠른 것</b>으로 연다 — PIN 은 다 치면 그대로 풀리고,
    Hello 는 손가락만 대면 된다. 계정 창은 단계가 하나 더 있다. }
  if umPin in FAvailable then
  begin
    ChooseMethod(umPin);
  end
  else
  if umPassword in FAvailable then
  begin
    ChooseMethod(umPassword);
  end
  else
  if umHello in FAvailable then
  begin
    ChooseMethod(umHello);
  end
  else
  if umAccount in FAvailable then
  begin
    ChooseMethod(umAccount);
  end;
end;

destructor TIdleLockCover.Destroy;
begin
  FreeAndNil(FD2D);

  inherited Destroy;
end;

procedure TIdleLockCover.SetFocus;
begin
  if not CanTakeFocus(Self) then
  begin
    Exit;
  end;

  inherited SetFocus;
end;

procedure TIdleLockCover.CreateParams(var AParams: TCreateParams);
begin
  inherited CreateParams(AParams);

  { 주의: <c>WS_EX_TOPMOST</c> — 덮개가 앱의 다른 창 위에 있어야 가리는 뜻이 산다. }
  AParams.ExStyle := AParams.ExStyle or WS_EX_TOPMOST;
end;

procedure TIdleLockCover.DoShow;
begin
  inherited DoShow;

  FocusInput;

  { 생성자에서 고른 수단이 OS 확인 창이면 덮개가 보인 뒤 띄운다(ChooseMethod 참조). 주의: 자기 창에 메시지로 미룬다 — 모달이
    자리 잡은 뒤에 돌고, 그 전에 덮개가 사라지면 메시지도 함께 사라진다(큐에 넣은 익명 함수는 해제된 덮개를 읽는다). }
  if (FDeferredMethod in [umAccount, umHello]) and HandleAllocated then
  begin
    PostMessage(Handle, CM_SCLOCK_DEFERRED, 0, 0);
  end;
end;

procedure TIdleLockCover.CMDeferredMethod(var AMsg: TMessage);
begin
  var LMethod := FDeferredMethod;
  FDeferredMethod := umPin;
  if Showing and (LMethod in [umAccount, umHello]) then
  begin
    ChooseMethod(LMethod);
  end;
end;

{ 지금 수단의 입력칸에 포커스를 준다.

  주의: <b>창이 보이기 전에는 주지 않는다</b> — 생성자에서 부르면 「Cannot focus a
    disabled or invisible window」로 그 자리에서 죽는다.
    <c>CanFocus</c> 검사로도 못 막는다. }
procedure TIdleLockCover.FocusInput;
begin
  if not Showing then
  begin
    Exit;
  end;

  if Assigned(FPin) and FPin.Visible and FPin.CanFocus then
  begin
    FPin.SetFocus;

    Exit;
  end;

  if Assigned(FEdit) and FEdit.Visible and FEdit.CanFocus then
  begin
    FEdit.SetFocus;
  end;
end;

{ 지금 보여 줄 수단을 바꾼다.

  주의: <b>PIN 과 비밀번호는 같은 칸을 쓴다</b> — 바뀌는 것은 안내 글과 <b>무엇으로
    검사하느냐</b>뿐이다(OS 와 같다).
  주의: <b>계정·Hello 는 칸이 없다</b> — 아이콘을 누르면 그 자리에서 OS 창이 뜬다. }
procedure TIdleLockCover.ChooseMethod(AMethod: TUnlockMethod);
begin
  FCurrent := AMethod;
  FMsg.Caption := '';

  if Assigned(FPin) then
  begin
    FPin.Visible := AMethod = umPin;

    if FPin.Visible then
    begin
      FPin.Text := '';
      FPin.ShowError := False;
    end;
  end;

  if Assigned(FEdit) then
  begin
    FEdit.Visible := AMethod = umPassword;

    if FEdit.Visible then
    begin
      FEdit.Text := '';
      FEdit.Placeholder := METHOD_PLACEHOLDER[AMethod];
    end;
  end;

  Layout;
  Invalidate;
  FocusInput;

  { 주의: <b>고르는 즉시 띄운다</b> — 계정·Hello 는 우리 칸이 없으므로, 아이콘을 누른
    것이 곧 「그것으로 풀겠다」는 뜻이다.
    주의: 덮개가 보이기 전(생성자에서 첫 수단을 고를 때)에는 띄우지 않고 보인 뒤로 미룬다 — 그때 띄우면 OS 확인 창이 덮개보다
    먼저 떠 앱 화면이 그대로 보이고 조작도 되며, 거기서 성공해도 ShowModal 이 ModalResult 를 0 으로 되돌려 한 번 더
    인증해야 했다. }
  if not Showing then
  begin
    FDeferredMethod := AMethod;

    Exit;
  end;

  case AMethod of
    umAccount:
      AccountClick(nil);

    umHello:
      HelloClick(nil);
  end;
end;

procedure TIdleLockCover.OptionClick(ASender: TObject);
begin
  ChooseMethod(TUnlockMethod((ASender as TImageButton).Tag));
end;

{ 「로그인 옵션」 — 아이콘 줄을 폈다 접는다. }
procedure TIdleLockCover.OptionsLinkClick(ASender: TObject);
begin
  FOptionsShown := not FOptionsShown;
  Layout;
end;

procedure TIdleLockCover.Resize;
begin
  inherited Resize;

  Layout;
end;

{ 가운데 세로로 쌓는다 — 아바타 · 이름 · 입력칸 · 오류 · 「로그인 옵션」.

  주의: 자리 값은 <c>Paint</c> 와 <b>같은 상수</b>를 봐야 글자와 칸이 어긋나지 않는다. }
function TIdleLockCover.Px(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, CurrentPPI, 96);
end;

procedure TIdleLockCover.Layout;
begin
  var LCx := ClientWidth div 2;
  var LCy := ClientHeight div 2;

  // 주의: 상수는 96DPI 논리값이다 — Paint 와 같은 식으로 올려야 글자와 칸이 어긋나지 않는다.
  var LTop := LCy - Px(AVATAR_R) - Px(80);
  var LY := LTop + Px(AVATAR_R) * 2 + Px(GAP_NAME) + Px(26) + Px(GAP_INPUT);

  if Assigned(FPin) and FPin.Visible then
  begin
    { 주의: 칸 수 × (폭 + 간격) 을 재서 가운데 맞춘다. }
    // BoxWidth·BoxGap·BoxHeight 는 96DPI 논리값이다.
    var LPinW := FPin.Digits * Px(FPin.BoxWidth) + (FPin.Digits - 1) * Px(FPin.BoxGap);
    FPin.SetBounds(LCx - LPinW div 2, LY, LPinW, Px(FPin.BoxHeight));
    LY := LY + Px(FPin.BoxHeight) + Px(12);
  end;

  if Assigned(FEdit) and FEdit.Visible then
  begin
    FEdit.SetBounds(LCx - Px(EDIT_W) div 2, LY, Px(EDIT_W), Px(EDIT_H));
    LY := LY + Px(EDIT_H) + Px(12);
  end;

  if Assigned(FMsg) then
  begin
    FMsg.Left := LCx - FMsg.Width div 2;
    FMsg.Top := LY;
  end;

  { 주의: 「로그인 옵션」은 <b>맨 아래에 고정</b>한다 — 수단을 바꿔 위쪽 높이가 달라져도
    이 줄이 따라 움직이면 누르려던 것이 손 밑에서 옮겨 간다. }
  var LCount := 0;
  for var LM := Low(TUnlockMethod) to High(TUnlockMethod) do
  begin
    if Assigned(FOptionBtns[LM]) then
    begin
      Inc(LCount);
    end;
  end;

  var LLinkY := LCy + Px(110);

  if Assigned(FOptionsLink) then
  begin
    { 주의: 수단이 하나뿐이면 고를 것이 없어 링크를 감춘다. }
    FOptionsLink.Visible := LCount > 1;
    FOptionsLink.Left := LCx - FOptionsLink.Width div 2;
    FOptionsLink.Top := LLinkY;
  end;

  const OPT_W = 44;
  const OPT_GAP = 10;
  var LRowW := LCount * Px(OPT_W) + (LCount - 1) * Px(OPT_GAP);
  var LOptX := LCx - LRowW div 2;

  for var LM := Low(TUnlockMethod) to High(TUnlockMethod) do
  begin
    if not Assigned(FOptionBtns[LM]) then
    begin
      Continue;
    end;

    FOptionBtns[LM].Visible := FOptionsShown and (LCount > 1);
    FOptionBtns[LM].SetBounds(LOptX, LLinkY + Px(30), Px(OPT_W), Px(36));
    LOptX := LOptX + Px(OPT_W) + Px(OPT_GAP);
  end;
end;

{ 배경 · 아바타 · 이름 · 안내 · 한계.

  주의: <b>D2D 로 그린다</b> — GDI 로는 원이 계단지고 그라데이션이 거칠다. 잠금 화면은
    사용자가 <b>가만히 보는</b> 화면이라 그 차이가 그대로 보인다. }
procedure TIdleLockCover.Paint;
begin
  if Assigned(FOwnerLock) and Assigned(FOwnerLock.OnPaintCover) then
  begin
    FOwnerLock.OnPaintCover(FOwnerLock, Canvas, ClientRect);

    Exit;
  end;

  if not Assigned(FD2D) then
  begin
    FD2D := TD2DCanvas.Create;
  end;

  // 주의: 매번 맞춘다 — 덮개가 다른 배율의 모니터로 옮겨 가면 처음 값이 틀린다.
  FD2D.PPI := CurrentPPI;

  if not FD2D.BeginDraw(Canvas, ClientRect) then
  begin
    Exit;
  end;

  try
    { 주의: 위에서 아래로 아주 옅은 그라데이션 — 단색이면 넓은 면이 죽어 보인다. }
    FD2D.FillGradientRect(ClientRect, $00281F1A, $00160F0C, True);

    var LCx := ClientWidth div 2;
    var LCy := ClientHeight div 2;
    var LTop := LCy - Px(AVATAR_R) - Px(80);

    { 아바타 — 사진이 없으면 이니셜 원(윈도도 그렇게 한다). }
    FD2D.FillCircle(LCx, LTop + Px(AVATAR_R), Px(AVATAR_R), $00584A40);

    { 주의: 타입을 적는다 — <c>'?'</c> 만 주면 <c>Char</c> 로 추론돼 <c>UpperCase</c> 결과를 못 받는다. }
    var LInitial: string := '?';
    if FUserName <> '' then
    begin
      LInitial := UpperCase(Copy(FUserName, 1, 1));
    end;

    FD2D.SetFont(Font.Name, 30, True);
    var LIw := FD2D.TextWidth(LInitial);
    var LIh := FD2D.TextHeight(LInitial);
    FD2D.DrawText(LInitial, LCx - LIw div 2, LTop + Px(AVATAR_R) - LIh div 2, clWhite);

    { 사용자 이름 }
    var LName := FUserName;
    if LName = '' then
    begin
      LName := Application.Title;
    end;

    FD2D.SetFont(Font.Name, 17);
    var LW := FD2D.TextWidth(LName);
    FD2D.DrawText(LName, LCx - LW div 2, LTop + Px(AVATAR_R) * 2 + Px(GAP_NAME), clWhite);

    { 안내문 — 왜 잠겼는지 }
    var LMsg := '';
    if Assigned(FOwnerLock) then
    begin
      LMsg := FOwnerLock.Message;
    end;

    if LMsg = '' then
    begin
      LMsg := '자리를 비운 사이 화면을 가렸습니다.';
    end;

    FD2D.SetFont(Font.Name, 10);
    LW := FD2D.TextWidth(LMsg);
    FD2D.DrawText(LMsg, LCx - LW div 2, LTop + Px(AVATAR_R) * 2 + Px(GAP_NAME) + Px(28),
      $00A09890);

    { 주의: <b>한계를 화면에 적는다.</b> 이것이 OS 잠금이 아니라는 것을 여기서 말하지
      않으면, 쓰는 사람은 <c>Win+L</c> 만큼 안전하다고 믿는다. }
    const LIMIT_TEXT = '이 화면은 앱만 잠급니다 — 자리를 완전히 잠그려면 Win+L 을 쓰십시오.';
    FD2D.SetFont(Font.Name, 9);
    LW := FD2D.TextWidth(LIMIT_TEXT);
    FD2D.DrawText(LIMIT_TEXT, LCx - LW div 2, ClientHeight - Px(44), $00706860);
  finally
    FD2D.EndDraw;
  end;
end;

procedure TIdleLockCover.Reject(const AText: string);
begin
  if Assigned(FMsg) then
  begin
    FMsg.Caption := AText;
    Layout;
  end;

  if Assigned(FPin) and FPin.Visible then
  begin
    FPin.ShowError := True;
    FPin.Text := '';
    FPin.SetFocus;

    Exit;
  end;

  if Assigned(FEdit) and FEdit.Visible then
  begin
    FEdit.Text := '';
    FEdit.SetFocus;
  end;
end;

{ PIN 칸이 다 채워지면 그 자리에서 제출한다.

  주의: <b>비밀번호는 그러지 않는다</b> — 길이가 정해져 있지 않아 언제 다 쳤는지 알 수 없다.
    그래서 그쪽은 Enter 나 화살표로 낸다. }
procedure TIdleLockCover.PinComplete(ASender: TObject);
begin
  Submit;
end;

procedure TIdleLockCover.PasswordKeyPress(ASender: TObject; var AKey: Char);
begin
  { 주의: <b>Enter 로도 푼다</b> — 비밀번호를 치고 나면 손이 그리로 간다. }
  if AKey = #13 then
  begin
    AKey := #0;
    Submit;

    Exit;
  end;

  { 주의: PIN 의 숫자 제한은 <c>TOtpInput</c> 이 스스로 한다 — 여기서 또 막지 않는다. }
end;

procedure TIdleLockCover.UnlockClick(ASender: TObject);
begin
  Submit;
end;

{ 지금 수단으로 풀어 본다. }
procedure TIdleLockCover.Submit;
begin
  if not Assigned(FOwnerLock) then
  begin
    Exit;
  end;

  var LOk := False;

  case FCurrent of
    umPin:
      LOk := Assigned(FPin) and FOwnerLock.CheckPin(FPin.Text);

    umPassword:
      LOk := Assigned(FEdit) and FOwnerLock.CheckPassword(FEdit.Text);
  end;

  if LOk then
  begin
    { 주의: <b>지운다</b> — 컨트롤에 남겨 두면 그 뒤로도 메모리에 있다. }
    if Assigned(FPin) then
    begin
      FPin.Text := '';
    end;

    if Assigned(FEdit) then
    begin
      FEdit.Text := '';
    end;
    FOwnerLock.FLastMethod := FCurrent;
    ModalResult := mrOk;

    Exit;
  end;

  if FCurrent = umPin then
  begin
    Reject('PIN 이 맞지 않습니다.');
  end
  else
  begin
    Reject('비밀번호가 맞지 않습니다.');
  end;
end;

{ 주의: <b>창은 OS 가 띄운다</b> — 우리는 결과만 받는다. 그 창이 PIN·지문도 함께
  받으므로, Hello 를 따로 안 켜도 이 길로 그것들을 쓸 수 있다. }
function TIdleLockCover.CloseQuery: Boolean;
begin
  { 주의: 인증에 성공한 길만 mrOk 로 닫는다. 그 밖의 닫기(Alt+F4·SC_CLOSE·작업 관리자의 창 닫기)는 거부한다 — 막지 않으면
    모달이 mrCancel 로 끝나 Lock 이 그대로 풀려, 아무 인증 없이 잠금이 해제됐다. }
  Result := (ModalResult = mrOk) and inherited CloseQuery;
end;

procedure TIdleLockCover.AccountClick(ASender: TObject);
begin
  if not Assigned(FOwnerLock) then
  begin
    Exit;
  end;

  if TWinCred.VerifyCurrentUser('잠금 해제',
    '계정 비밀번호 또는 PIN 을 입력하십시오.', Handle) then
  begin
    FOwnerLock.FLastMethod := umAccount;
    ModalResult := mrOk;

    Exit;
  end;

  { 주의: <b>취소와 불일치를 가르지 않는다</b> — OS 창이 어느 쪽인지 알려 주지 않고,
    가려 봐야 사용자가 할 일은 같다(다시 누르기). }
  Reject('계정 확인에 실패했습니다.');
end;

procedure TIdleLockCover.HelloClick(ASender: TObject);
begin
  if not Assigned(FOwnerLock) then
  begin
    Exit;
  end;

  var LRes := TUserConsent.Verify('잠금을 풀려면 본인 확인이 필요합니다.', Handle);

  if LRes.IsVerified then
  begin
    FOwnerLock.FLastMethod := umHello;
    ModalResult := mrOk;

    Exit;
  end;

  { 주의: <b>취소는 잘못이 아니다</b> — 사유를 띄우지 않는다. 지문이 안 읽혀 다시
    누르려는 것뿐일 수 있다. }
  if LRes <> ucrCanceled then
  begin
    Reject('본인 확인에 실패했습니다: ' + LRes.ToString);
  end;
end;
{$ENDREGION}

{$REGION 'TIdleLock'}

constructor TIdleLock.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FIdleSeconds := 0;
  FPinDigits := 4;
  FUseAccount := True;
  FUseHello := True;

  FTimer := TTimer.Create(Self);
  { 주의: 1초면 충분하다 — 유휴는 분 단위로 세는 값이라 더 자주 볼 이유가 없다. }
  FTimer.Interval := 1000;
  FTimer.OnTimer := TimerTick;
  FTimer.Enabled := False;
end;

destructor TIdleLock.Destroy;
begin
  if Assigned(FTimer) then
  begin
    FTimer.Enabled := False;
  end;

  inherited Destroy;
end;

{ 마지막 입력 이후 흐른 초.

  주의: <c>GetLastInputInfo</c> 는 <b>시스템 전역</b> 값이다 — 사용자가 딴 앱을 쓰고
    있으면 유휴가 아니다. 이게 맞는 동작이다: 우리 창에만 후크를 걸면 사용자가
    다른 창에서 일하는 중에 우리만 잠긴다. }
function TIdleLock.IdleElapsed: Integer;
begin
  Result := 0;

  var LInfo: TLastInputInfo;
  LInfo.cbSize := SizeOf(LInfo);

  if not GetLastInputInfo(LInfo) then
  begin
    Exit;
  end;

  { 주의: <c>GetTickCount</c> 는 49.7일마다 돈다. 뺄셈을 <c>Cardinal</c> 로 두면 감싸는
    구간에서도 맞는다 — 중간에 <c>Integer</c> 로 바꿔 빼면 그때 음수가 나온다. }
  var LSince := LInfo.dwTime;
  if (FUnlockedTick <> 0) and (Integer(FUnlockedTick - LSince) > 0) then
  begin
    LSince := FUnlockedTick;
  end;

  var LElapsed: Cardinal := GetTickCount - LSince;
  Result := LElapsed div 1000;
end;

procedure TIdleLock.SetIdleSeconds(const AValue: Integer);
begin
  if FIdleSeconds = AValue then
  begin
    Exit;
  end;

  FIdleSeconds := AValue;

  if Assigned(FTimer) then
  begin
    FTimer.Enabled := (FIdleSeconds > 0) and not (csDesigning in ComponentState);
  end;
end;

procedure TIdleLock.TimerTick(ASender: TObject);
begin
  if FLocked or (FIdleSeconds <= 0) then
  begin
    Exit;
  end;

  if IdleElapsed >= FIdleSeconds then
  begin
    &Lock;
  end;
end;

function TIdleLock.AvailableMethods: TUnlockMethods;
begin
  Result := [];

  if FPinHash <> '' then
  begin
    Include(Result, umPin);
  end;

  if FPasswordHash <> '' then
  begin
    Include(Result, umPassword);
  end;

  if FUseAccount and TWinCred.IsAvailable then
  begin
    Include(Result, umAccount);
  end;

  if FUseHello and TUserConsent.IsAvailable then
  begin
    Include(Result, umHello);
  end;
end;

procedure TIdleLock.SetPassword(const APlain: string);
begin
  if APlain = '' then
  begin
    FPasswordHash := '';

    Exit;
  end;

  FPasswordHash := TCrypt.PasswordHash(APlain);
end;

procedure TIdleLock.SetPin(const APlain: string);
begin
  if APlain = '' then
  begin
    FPinHash := '';

    Exit;
  end;

  { 주의: <b>숫자만 받는다</b> — <c>PIN</c> 이라는 이름이 이미 그렇게 약속하고,
    덮개가 숫자 외에는 입력을 막는다. 글자가 섞인 PIN 을 정하면 <b>영영 못 친다</b> —
    조용히 버리지 않고 그 자리에서 알린다. }
  for var I := 1 to Length(APlain) do
  begin
    if not CharInSet(APlain[I], ['0'..'9']) then
    begin
      raise EIdleLock.Create('PIN 은 숫자만 쓸 수 있습니다.');
    end;
  end;

  { 주의: <b>자릿수를 함께 맞춘다</b> — 덮개가 「다 쳤다」를 그 수로 판정해 스스로
    제출하므로, 둘이 어긋나면 다 쳐도 제출이 안 되거나 덜 치고 제출된다.
    두 값을 따로 두면 그 어긋남이 조용히 생긴다. }
  FPinDigits := Length(APlain);
  { 주의: 자릿수를 해시 앞에 함께 적는다(「6|<해시>」) — 문서대로 PinHash 만 저장했다가 되돌리면 PinDigits 는 기본값 4 로
    돌아와, 6자리 PIN 이 4자리에서 스스로 제출되어 늘 틀렸다. 덮개는 인증 없이 닫히지 않으므로 그대로면 앱이 갇힌다. }
  FPinHash := IntToStr(FPinDigits) + '|' + TCrypt.PasswordHash(APlain);
end;

procedure TIdleLock.SetPinHash(const AValue: string);
begin
  FPinHash := AValue;

  // 자릿수가 함께 적힌 값이면 되살린다(SetPin 참조). 접두어가 없는 값은 PinDigits 를 그대로 둔다.
  var LBar := Pos('|', AValue);
  var LDigits: Integer;
  if (LBar > 1) and (LBar <= 3) and TryStrToInt(Copy(AValue, 1, LBar - 1), LDigits) and (LDigits > 0) then
  begin
    FPinDigits := LDigits;
  end;
end;

function TIdleLock.CheckPin(const APlain: string): Boolean;
begin
  if FPinHash = '' then
  begin
    Exit(False);
  end;

  var LHash := FPinHash;
  var LBar := Pos('|', LHash);
  var LDigits: Integer;
  if (LBar > 1) and (LBar <= 3) and TryStrToInt(Copy(LHash, 1, LBar - 1), LDigits) then
  begin
    LHash := Copy(LHash, LBar + 1, MaxInt);
  end;

  Result := TCrypt.PasswordVerify(LHash, APlain);
end;

function TIdleLock.CheckPassword(const APlain: string): Boolean;
begin
  Result := (FPasswordHash <> '') and
    TCrypt.PasswordVerify(FPasswordHash, APlain);
end;

function TIdleLock.Lock: Boolean;
begin
  Result := False;

  if FLocked or (csDesigning in ComponentState) then
  begin
    Exit;
  end;

  { 주의: <b>못 여는 자물쇠는 채우지 않는다.</b> 비밀번호를 안 정했고 Hello 도 없으면
    잠근 뒤 풀 길이 없다 — 사용자를 가둔다. }
  if AvailableMethods = [] then
  begin
    Exit;
  end;

  var LAllow := True;
  if Assigned(FOnBeforeLock) then
  begin
    FOnBeforeLock(Self, LAllow);
  end;

  if not LAllow then
  begin
    Exit;
  end;

  FLocked := True;
  try
    if Assigned(FOnLocked) then
    begin
      FOnLocked(Self);
    end;

    FCover := TIdleLockCover.CreateCover(Self);
    try
      { 주의: <b>모달이다</b> — 앱의 다른 창이 통째로 비활성화된다. 메시지를 걸러 내는
        방식은 빠뜨린 경로가 반드시 생긴다. }
      Result := FCover.ShowModal = mrOk;
    finally
      FreeAndNil(FCover);
    end;

    { 주의: 유휴 기준을 지금으로 다시 잡는다 — 입력 없이 풀린 경우(얼굴 인식 등) 시스템의 마지막 입력 시각이 그대로라 다음 틱에
      곧바로 다시 잠겼다. }
    FUnlockedTick := GetTickCount;
  finally
    FLocked := False;

    if Assigned(FOnUnlocked) then
    begin
      FOnUnlocked(Self, FLastMethod);
    end;
  end;
end;
{$ENDREGION}

end.
