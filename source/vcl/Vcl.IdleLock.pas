unit Vcl.IdleLock;

{ 자리를 비운 사이 앱을 잠그고, 미리 정해 둔 비밀번호나 Windows Hello 로 푼다.

  주의: <b>이것은 OS 잠금이 아니다.</b> 막는 것은 <b>이 앱에 대한 입력</b>이다 —
    키·마우스·단축키·메뉴·창 전환 전부. 시스템 전체 입력은 막지 않는다:
    ①<c>Ctrl+Alt+Del</c> 은 원리상 못 막고 ②저수준 후크로 삼키면 보안 제품이
    차단 대상으로 보며 ③우리 프로세스가 멎으면 <b>컴퓨터가 먹통이 된다</b>.
    자리를 완전히 잠그려면 <c>Win+L</c> 이다 — 그것을 대신하지 않는다.
    <b>그 한계를 문서와 화면에 적어 둔다.</b> 안 적으면 누군가 이것을 보안 통제로
    보고하고, 그 순간 이 컴포넌트가 지키지 못할 약속을 하게 된다.

  주의: <b>해제 수단은 <u>쓸 수 있는 것을 자동으로</u> 고른다</b>(OS 로그인 화면처럼).
    Hello(지문·얼굴·PIN)가 설정돼 있으면 그 단추가 나오고, 없으면 안 나온다.
    비밀번호는 앱이 미리 정해 두고 그 해시만 갖는다.

  주의: <b>비밀번호는 평문으로 갖지 않는다</b> — Argon2id 해시다(<c>TCrypt</c>).
    해시조차 파일에 그대로 두지 말고 앱이 DPAPI 로 한 번 더 감싸 두는 편이 낫다
    (<c>TCrypt.ProtectData</c>) — 파일을 빼가도 그 컴퓨터 밖에서는 못 쓴다.

  주의: <b>쓰는 것은 앱이 고른다.</b> <c>IdleSeconds</c> 가 0 이면 유휴를 보지 않는다 —
    그래도 <c>Lock</c> 은 된다(이석 단추만 쓰는 앱).

  주의: 이 유닛의 폼(<c>TIdleLockCover</c>)은 <c>CreateNew</c> 로 만드는 코드 폼이라
    <c>.dfm</c> 이 없다. 인코딩 훅이 경고해도 맞는 상태다. }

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
  { 덮개가 보인 뒤 OS 확인 창을 띄우라는 자기 메시지(TIdleLockCover.DoShow). }
  CM_SCLOCK_DEFERRED = WM_APP + $5C1;

type
  /// <summary>잠금 설정이 잘못됐을 때.</summary>
  EIdleLock = class(Exception);

  /// <summary>잠금을 풀 때 쓸 수 있는 수단.</summary>
  TUnlockMethod = (
    /// <summary>미리 정해 둔 비밀번호.</summary>
    umPassword,
    /// <summary>미리 정해 둔 숫자 PIN. 자릿수는 <c>PinDigits</c>.</summary>
    /// <remarks>
    ///   주의: <b>Windows Hello 의 PIN 과 다르다.</b> 이쪽은 <b>이 앱이 정해 둔</b> 숫자다 —
    ///   Hello 가 없는 컴퓨터에서도 쓰고, 비밀번호보다 빨리 친다(자리를 오래 비우지
    ///   않는 현장에서 이것만 쓰는 일이 흔하다).
    /// </remarks>
    umPin,
    /// <summary>Windows <b>계정</b> 비밀번호 — OS 가 창을 띄우고 우리는 검증만 한다.</summary>
    /// <remarks>
    ///   주의: <b>앱 비밀번호와 고르는 것이다.</b> 앱이 제 비밀번호를 두면 <b>또 하나
    ///   외울 것</b>이 늘고 보관 책임이 생긴다 — 계정으로 확인하면 그 둘이 없다.
    ///   대신 <b>매번 OS 창</b>이 뜨고, 도메인 계정이면 컨트롤러에 물어보느라
    ///   잠깐 멎을 수 있다.
    ///   <para>주의: <b>Hello 나 PIN 을 쓰려면 이쪽이 낫다</b> —
    ///   OS 창 하나가 <b>그 컴퓨터에 설정된 것을 다</b> 보여 준다(지문·얼굴·PIN·비밀번호).
    ///   그래서 <c>UseAccount</c> 는 <b>기본으로 켜져</b> 있다.</para>
    /// </remarks>
    umAccount,
    /// <summary>Windows Hello — 지문·얼굴·PIN.</summary>
    umHello
  );
  /// <summary>잠금 화면에 제공할 해제 수단을 담는 집합.</summary>
  TUnlockMethods = set of TUnlockMethod;

  /// <summary>잠그기 직전. <c>AAllow</c> 를 <c>False</c> 로 두면 잠그지 않는다.</summary>
  /// <remarks>
  ///   주의: <b>막을 기회를 준다</b> — 저장 중이거나 대화상자가 떠 있으면 그 위에 덮개를
  ///   씌우는 것이 사용자를 가둔다.
  /// </remarks>
  TIdleLockQueryEvent = procedure(ASender: TObject; var AAllow: Boolean) of object;

  /// <summary>덮개를 앱이 직접 그릴 때.</summary>
  TIdleLockPaintEvent = procedure(ASender: TObject; ACanvas: TCanvas;
    const ARect: TRect) of object;

  /// <summary>잠금이 풀린 뒤 — 무엇으로 풀었는지 알린다.</summary>
  TIdleLockUnlockEvent = procedure(ASender: TObject;
    AMethod: TUnlockMethod) of object;

  TIdleLock = class;

  /// <summary>앱 창을 덮는 창. <c>TIdleLock</c> 이 만든다 — 직접 만들지 않는다.</summary>
  TIdleLockCover = class(TWinForm)
  private
    { 덮개가 보이기 전에 고른 OS 확인 수단 — DoShow 가 띄운다. umPin 이면 없음. }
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
    /// <summary>지금 보여 줄 수단을 바꾼다 — 「로그인 옵션」 아이콘을 누르면.</summary>
    procedure ChooseMethod(AMethod: TUnlockMethod);
    /// <summary>지금 수단의 입력칸에 포커스. 창이 보일 때만 둔다.</summary>
    procedure FocusInput;
    procedure HelloClick(ASender: TObject);
    procedure Layout;
    procedure OptionClick(ASender: TObject);
    /// <summary>「로그인 옵션」을 눌렀을 때 — 아이콘 줄을 폈다 접는다.</summary>
    procedure OptionsLinkClick(ASender: TObject);
    procedure PasswordKeyPress(ASender: TObject; var AKey: Char);
    /// <summary>96DPI 논리값을 이 덮개의 현재 배율로 올린다.</summary>
    function  Px(AValue: Integer): Integer;
    /// <summary>틀렸다고 알리고 입력칸을 비운다.</summary>
    procedure Reject(const AText: string);
    /// <summary>지금 수단으로 풀어 본다.</summary>
    procedure Submit;
    /// <summary>PIN 칸이 다 채워지면 그 자리에서 제출한다.</summary>
    procedure PinComplete(ASender: TObject);
    procedure UnlockClick(ASender: TObject);
  protected
    procedure CMDeferredMethod(var AMsg: TMessage); message CM_SCLOCK_DEFERRED;
    { 인증이 끝나야만 닫힌다 — 아래 구현 참조. }
    function  CloseQuery: Boolean; override;
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure DoShow; override;
    procedure Paint; override;
    procedure Resize; override;
  public
    /// <summary>보이는 앱 창을 모두 가릴 덮개를 만들고, 쓸 수 있는 해제 수단을 준비한다.</summary>
    constructor CreateCover(AOwnerLock: TIdleLock); reintroduce;
    destructor Destroy; override;

    /// <summary>포커스를 줄 수 있을 때만 준다 — 받을 수 없는 상태면 조용히 넘어갑니다.</summary>
    /// <remarks>
    ///   주의: VCL <c>SetFocus</c> 는 숨김·비활성 상태에서 <c>EInvalidOperation</c> 을 던진다.
    ///   포커스는 편의 동작이라 실패가 예외일 이유가 없다.
    /// </remarks>
    procedure SetFocus; override;
  end;

  /// <summary>
  ///   자리를 비운 사이 앱을 잠근다. 미리 정해 둔 비밀번호나 Windows Hello 로 풀린다.
  /// </summary>
  /// <remarks>
  ///   주의: <b>폼에 얹는 컴포넌트다</b> — 폼 클래스에 넣지 않았다. <c>TMainForm</c> 을
  ///   안 쓰는 앱(대화상자 도구·트레이 앱)도 써야 하고, 상속 계층에 박히면
  ///   끄고 켜는 것이 프로퍼티 하나로 안 끝난다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TIdleLock = class(TComponent)
  private
    FCover: TIdleLockCover;
    FIdleSeconds: Integer;
    { 마지막으로 풀린 시각(GetTickCount) — 유휴는 이것과 시스템의 마지막 입력 중 나중 것부터 잰다. }
    FUnlockedTick: Cardinal;
    { 주의: 덮개가 무엇으로 풀었는지 넣어 둔다 — <c>OnUnlocked</c> 가 그것을 알린다. }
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

    /// <summary>마지막 입력 이후 흐른 초. 못 재면 <c>0</c>.</summary>
    function  IdleElapsed: Integer;
    procedure SetIdleSeconds(const AValue: Integer);
    procedure TimerTick(ASender: TObject);
    procedure SetPinHash(const AValue: string);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>이 컴퓨터·이 설정에서 <b>지금 쓸 수 있는</b> 해제 수단.</summary>
    /// <remarks>
    ///   주의: <b>OS 로그인 화면과 같은 규칙이다</b> — 설정된 것만 보여 준다.
    ///   Hello 가 없는 컴퓨터에서 그 단추를 띄우면 눌러도 아무 일이 없다.
    ///   주의: 비어 있으면 <see cref="Lock"/> 이 <b>잠그지 않는다</b> — 못 여는 자물쇠는
    ///     채우지 않는다.
    /// </remarks>
    function  AvailableMethods: TUnlockMethods;

    /// <summary>비밀번호가 맞는지.</summary>
    /// <remarks>주의: 해시 비교다 — 평문을 갖고 있지 않다.</remarks>
    function  CheckPassword(const APlain: string): Boolean;

    /// <summary>PIN 이 맞는지.</summary>
    function  CheckPin(const APlain: string): Boolean;

    /// <summary>지금 잠근다.</summary>
    /// <returns>잠갔으면 <c>True</c>. 이미 잠겼거나 막혔거나 풀 수단이 없으면 <c>False</c>.</returns>
    /// <remarks>
    ///   주의: <b>해제될 때까지 돌아오지 않는다</b> — 덮개가 모달이기 때문이다.
    ///   이석 단추에서 부르면 그 핸들러가 그 안에 머문다. <b>백그라운드 작업은
    ///   스레드라 계속 돈다</b>(합성·전송이 멎지 않는다).
    ///   <para>주의: <b>모달인 이유</b>: 메시지를 걸러 내는 방식은 빠뜨린 경로가 반드시
    ///   생긴다. <c>ShowModal</c> 은 앱의 다른 창을 통째로 비활성화한다.</para>
    /// </remarks>
    function  &Lock: Boolean;

    /// <summary>비밀번호를 정한다. 빈 문자열이면 비밀번호 해제를 끈다.</summary>
    /// <remarks>
    ///   주의: <b>평문을 보관하지 않는다</b> — Argon2id 해시만 <see cref="PasswordHash"/> 에
    ///   남는다. 그 값을 앱이 설정에 저장했다가 다음 실행에서 되돌려 놓는다.
    ///   주의: <b>해시도 그냥 두지 말 것</b> — <c>TCrypt.ProtectData</c>(DPAPI)로 한 번 더
    ///     감싸면 파일을 빼가도 그 컴퓨터 밖에서는 못 쓴다.
    /// </remarks>
    procedure SetPassword(const APlain: string);

    /// <summary>PIN 을 정한다. 빈 문자열이면 PIN 해제를 끈다.</summary>
    /// <remarks>
    ///   주의: <b>자릿수가 <see cref="PinDigits"/> 와 맞아야</b> 덮개의 칸 수와 어긋나지 않는다 —
    ///   안 맞으면 사용자가 다 채워도 영영 안 풀린다. 여기서 자릿수를 함께 맞춘다.
    ///   주의: 비밀번호와 같은 Argon2id 해시다 — 숫자 넷이라 해시가 약해 보이지만,
    ///     <b>느린 해시</b>라 오프라인 대입에도 시간이 든다.
    /// </remarks>
    procedure SetPin(const APlain: string);

    /// <summary>지금 잠겨 있는지. 트레이 메뉴 같은 <b>창 밖의 길</b>을 앱이 막을 때 본다.</summary>
    property Locked: Boolean read FLocked;

    /// <summary>비밀번호의 Argon2id 해시. 앱이 설정에 저장했다가 되돌려 놓는다.</summary>
    /// <remarks>주의: <c>published</c> 가 아니다 — <c>.dfm</c> 에 남으면 안 되는 값이다.</remarks>
    property PasswordHash: string read FPasswordHash write FPasswordHash;

    /// <summary>PIN 의 Argon2id 해시. 앱이 설정에 저장했다가 되돌려 놓는다.</summary>
    property PinHash: string read FPinHash write SetPinHash;
  published
    /// <summary>이만큼 입력이 없으면 잠근다(초). <c>0</c> 이면 유휴를 보지 않는다.</summary>
    /// <remarks>
    ///   주의: <b><c>0</c> 이어도 <see cref="Lock"/> 은 된다</b> — 이석 단추만 쓰는 앱이 있다.
    ///   그래서 <c>Enabled</c> 를 따로 두지 않았다(둘이 서로를 부정하는 상태를 만들지 않는다).
    ///   주의: <b>시스템 전역 유휴</b>를 본다(<c>GetLastInputInfo</c>) — 사용자가 <b>딴 앱을
    ///     쓰고 있으면 잠기지 않는다</b>. 우리 창에만 후크를 걸면 그때 잠긴다.
    /// </remarks>
    property IdleSeconds: Integer read FIdleSeconds write SetIdleSeconds default 0;

    /// <summary>덮개에 크게 나올 글. 비우면 앱 제목.</summary>
    property Title: string read FTitle write FTitle;

    /// <summary>덮개에 나올 안내문.</summary>
    property Message: string read FMessage write FMessage;

    /// <summary>PIN 칸 수. <see cref="SetPin"/> 이 이 값을 맞춰 준다.</summary>
    property PinDigits: Integer read FPinDigits write FPinDigits default 4;

    /// <summary>Windows <b>계정 비밀번호</b>를 해제 수단으로 내놓을지.</summary>
    /// <remarks>
    ///   주의: <b>앱 비밀번호와 함께 켤 수도 있다</b> — 둘 다 켜면 단추가 둘 나온다.
    ///   보통은 <b>하나만</b> 고른다: 앱이 제 비밀번호를 보관할지, OS 에 맡길지.
    ///   주의: 없는 컴퓨터에서는 이 값이 <c>True</c> 여도 단추가 안 나온다.
    /// </remarks>
    property UseAccount: Boolean read FUseAccount write FUseAccount default True;

    /// <summary>Windows Hello 를 <b>쓸 수 있으면</b> 해제 수단으로 내놓을지.</summary>
    /// <remarks>주의: 없는 컴퓨터에서는 이 값이 <c>True</c> 여도 단추가 안 나온다.</remarks>
    property UseHello: Boolean read FUseHello write FUseHello default True;

    /// <summary>잠그기 직전 — 막을 기회.</summary>
    property OnBeforeLock: TIdleLockQueryEvent read FOnBeforeLock write FOnBeforeLock;
    /// <summary>잠긴 뒤.</summary>
    property OnLocked: TNotifyEvent read FOnLocked write FOnLocked;
    /// <summary>덮개를 직접 그릴 때. 걸지 않으면 기본 모양.</summary>
    property OnPaintCover: TIdleLockPaintEvent read FOnPaintCover write FOnPaintCover;
    /// <summary>풀린 뒤 — 무엇으로 풀었는지 함께 온다.</summary>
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

  if not FD2D.BeginDraw(Canvas.Handle, ClientRect) then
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
