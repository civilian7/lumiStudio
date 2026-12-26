/// <summary>
///   애니메이션 <b>엔진</b> — 하나의 틱이 모든 애니메이션을 굴립니다.
/// </summary>
/// <remarks>
///   <para>주의: <b>왜 전역 하나인가.</b> 애니메이션마다 <c>TTimer</c> 를 하나씩 두면
///   창에 열 개가 돌 때 <c>WM_TIMER</c> 가 열 개 오고, 그 메시지는 큐가 빌 때만 오는
///   저우선순위라 스크롤 중에 끊긴다. 틱을 하나로 모으면 메시지도 하나고, 프레임마다
///   "이번에 바뀐 컨트롤"을 모아 <b>다시 그리기를 한 번으로 묶을</b> 수 있다.</para>
///
///   <para>주의: <b>경과 시간은 QPC 로 잰다.</b> 타이머 주기(약 15.6ms)와 <c>GetTickCount</c> 의
///   해상도(같은 15.6ms)가 겹치면 프레임 간격이 눈에 띄게 튄다. 틱은 타이머가 주되,
///   <b>얼마나 지났는지는</b> 고해상도 카운터로 따로 잰다.</para>
///
///   <para>주의: <b>틱 소스는 갈아 끼울 수 있다</b>(<see cref="IAnimTickSource"/>). 지금은 타이머
///   기반이지만, DWM 수직동기에 맞추는 구현으로 바꾸면 엔진을 쓰는 모든 컨트롤이 한꺼번에
///   부드러워진다.</para>
///
///   <para>주의: <b>대상이 죽으면 알아서 멈춘다.</b> <c>FreeNotification</c> 으로 파괴를 통지받아
///   그 대상의 트랙을 지운다 — 콜백이 이미 해제된 컨트롤을 건드리는 사고를 막는 핵심이다.</para>
/// </remarks>
unit Vcl.AnimEngine;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Generics.Collections,
  Vcl.AnimTypes;
{$ENDREGION}

type
  /// <summary>애니메이션 손잡이. 0 은 "없음"(이미 끝났거나 만들어지지 않음)입니다.</summary>
  TAnimHandle = type Integer;

  /// <summary>매 프레임 진행률(이징 적용 후)을 받습니다.</summary>
  TAnimStepProc = reference to procedure(AProgress: Single);

  /// <summary>애니메이션이 끝났을 때 한 번 호출됩니다.</summary>
  TAnimDoneProc = reference to procedure;

  /// <summary>틱 발생 시 직전 틱으로부터 지난 시간(초)을 받습니다.</summary>
  TAnimTickProc = reference to procedure(ADeltaSec: Double);

  /// <summary>대상을 다시 그리게 하는 무효화 훅.</summary>
  /// <param name="AComponent">다시 그려야 할 대상. 실제 무효화 방법은 훅 구현이 결정합니다.</param>
  /// <remarks>
  ///   주의: 엔진(core, FBCore)은 <c>TComponent</c> 만 알 뿐 Vcl 을 모른다 — "다시 그리기"가
  ///   실제로 무엇을 뜻하는지(<c>TControl.Invalidate</c> 등)는 컨트롤 계층이 이 훅으로
  ///   주입한다(<see cref="GAnimInvalidateProc"/>). 훅이 없으면 무효화 요청은 조용히
  ///   무시된다 — 그 상황은 최초 1회만 <c>TLog</c> 로 경고한다.
  /// </remarks>
  TAnimInvalidateProc = reference to procedure(const AComponent: TComponent);

  /// <summary>
  ///   애니메이션 시작 옵션. <see cref="Default"/> 로 만든 뒤 필요한 것만 바꿉니다.
  /// </summary>
  /// <remarks>
  ///   인자를 계속 늘리는 대신 레코드로 모았다 — 반복·왕복처럼 자주 쓰지 않는 설정까지
  ///   기본 오버로드에 붙이면 호출부가 <c>Start(t, 200, ekLinear, s, nil, 0, True, False, False)</c>
  ///   처럼 읽기 어려워진다.
  /// </remarks>
  TAnimOptions = record
    /// <summary>시작을 늦출 시간(밀리초).</summary>
    DelayMs: Integer;
    /// <summary>매 프레임 대상을 다시 그릴지. 알파만 바꾸는 등 다시 그릴 필요가 없으면 끕니다.</summary>
    InvalidateTarget: Boolean;
    /// <summary>
    ///   끝나면 처음부터 다시 — 스스로 멈추지 않습니다(취소해야 끝나고 완료 콜백도 없습니다).
    /// </summary>
    Loop: Boolean;
    /// <summary>끝나면 거꾸로 한 번 더 돌아옵니다. Loop 과 함께 쓰면 왕복을 되풀이합니다.</summary>
    AutoReverse: Boolean;

    /// <summary>기본값(지연 없음 · 무효화 함 · 반복/왕복 없음).</summary>
    class function Default: TAnimOptions; static;
  end;

  /// <summary>
  ///   프레임을 만들어 주는 것. 엔진은 이 인터페이스만 알고, 실제 구현(타이머·수직동기)은 모릅니다.
  /// </summary>
  IAnimTickSource = interface
    ['{2C7A6F41-5E3B-4C8A-9D21-7E4F5A8B6C33}']
    /// <summary>틱을 받을 콜백을 지정합니다. 시작 전에 불러야 합니다.</summary>
    procedure SetOnTick(const AProc: TAnimTickProc);
    /// <summary>틱을 시작합니다. 이미 돌고 있으면 아무 일도 하지 않습니다.</summary>
    procedure Start;
    /// <summary>틱을 멈춥니다.</summary>
    procedure Stop;
    /// <summary>돌고 있는지.</summary>
    function  IsRunning: Boolean;
  end;

  /// <summary>애니메이션 하나의 상태.</summary>
  /// <remarks>엔진 내부용이지만, 진행 중 상태를 들여다볼 수 있도록 공개한다.</remarks>
  TAnimTrack = class
  private
    FAutoReverse: Boolean;
    FCancelled: Boolean;
    FDelaySec: Double;
    FDurationSec: Double;
    FEase: TEaseKind;
    FElapsedSec: Double;
    FHandle: TAnimHandle;
    FInvalidateTarget: Boolean;
    FLoop: Boolean;
    FReversing: Boolean;
    FTarget: TComponent;

    FOnDone: TAnimDoneProc;
    FOnStep: TAnimStepProc;
  public
    /// <summary>이 트랙의 손잡이.</summary>
    property Handle: TAnimHandle read FHandle;
    /// <summary>대상 컴포넌트(없을 수 있음). 파괴되면 트랙이 자동 취소됩니다.</summary>
    property Target: TComponent read FTarget;
    /// <summary>취소 표시. 순회 중 안전하게 지우기 위해 즉시 제거하지 않습니다.</summary>
    property Cancelled: Boolean read FCancelled;
  end;

  /// <summary>
  ///   애니메이션 엔진(싱글턴).
  /// </summary>
  /// <remarks>
  ///   모든 메서드는 <b>메인 스레드에서만</b> 부르십시오 — 콜백이 컨트롤을 건드리기 때문입니다.
  /// </remarks>
  TAnimEngine = class(TComponent)
  strict private
    class var FInstance: TAnimEngine;

    class constructor Create;
    class destructor Destroy;
  private
    FEnabled: Boolean;
    FNextHandle: Integer;
    FReducedMotion: Boolean;
    FReducedMotionKnown: Boolean;
    FTick: IAnimTickSource;
    FTicking: Boolean;
    { DoTick 이 이번 프레임에 다시 그릴 대상 — 도중에 해제된 대상을 Notification 이 여기서 뺀다. }
    FTickDirty: TList<TComponent>;
    FTracks: TObjectList<TAnimTrack>;

    /// <summary>진행이 끝난·취소된 트랙을 실제로 지운다(순회 밖에서만).</summary>
    procedure Sweep;
    /// <summary>트랙 하나를 진행시킨다. 끝났으면 True.</summary>
    function  StepTrack(ATrack: TAnimTrack; ADeltaSec: Double): Boolean;
    /// <summary>틱 처리. 모든 트랙을 진행시키고 다시 그리기를 한 번으로 묶는다.</summary>
    procedure DoTick(ADeltaSec: Double);
    /// <summary>트랙이 있으면 틱을 켜고, 없으면 끈다(놀 때 타이머를 돌리지 않는다).</summary>
    procedure UpdateTickState;
    function  GetReducedMotion: Boolean;
  protected
    /// <summary>대상 파괴 통지 — 그 대상의 트랙을 모두 취소한다.</summary>
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>엔진 인스턴스. 직접 만들지 마십시오.</summary>
    class function Instance: TAnimEngine;

    /// <summary>애니메이션을 시작합니다.</summary>
    /// <param name="ATarget">
    ///   대상 컴포넌트. 파괴되면 이 애니메이션은 자동으로 취소됩니다. nil 도 됩니다.
    /// </param>
    /// <param name="ADurationMs">진행 시간(밀리초). 0 이하이면 즉시 완료 처리합니다.</param>
    /// <param name="AEase">이징 곡선.</param>
    /// <param name="AOnStep">매 프레임 진행률(0..1, 이징 적용 후)을 받습니다.</param>
    /// <param name="AOnDone">끝났을 때 한 번 호출됩니다. 생략 가능.</param>
    /// <param name="ADelayMs">시작 전 대기(밀리초).</param>
    /// <param name="AInvalidateTarget">
    ///   True 면 프레임마다 대상을 다시 그립니다(여러 애니메이션이 같은 대상을 건드려도 한 번).
    /// </param>
    /// <returns>손잡이. 즉시 완료됐거나 만들지 않았으면 0.</returns>
    /// <remarks>
    ///   주의: <b>"동작 줄이기"를 존중한다</b> — Windows 에서 애니메이션 효과를 껐거나
    ///   <see cref="Enabled"/> 가 False 면, 트랙을 만들지 않고 <c>AOnStep(1.0)</c> 과
    ///   <c>AOnDone</c> 을 <b>그 자리에서</b> 부른다. 애니메이션만 사라지고 결과는 같아야 하기
    ///   때문이다(그리다 만 화면이 남으면 안 된다).
    /// </remarks>
    class function Start(ATarget: TComponent; ADurationMs: Integer; AEase: TEaseKind;
      const AOnStep: TAnimStepProc; const AOnDone: TAnimDoneProc = nil;
      ADelayMs: Integer = 0; AInvalidateTarget: Boolean = True): TAnimHandle; overload;

    /// <summary>
    ///   옵션 레코드로 시작합니다 — 반복·왕복처럼 인자가 더 필요할 때 씁니다.
    /// </summary>
    /// <param name="AOptions">지연·무효화·반복·왕복. <c>TAnimOptions.Default</c> 로 시작하세요.</param>
    /// <returns>손잡이. 즉시 완료됐거나 만들지 않았으면 0.</returns>
    /// <remarks>
    ///   주의: <b>반복(Loop)은 스스로 끝나지 않는다</b> — <see cref="Cancel"/> 이나
    ///   <see cref="CancelFor"/> 로 멈춰야 하며, <c>AOnDone</c> 도 불리지 않는다.
    ///   손잡이를 반드시 보관해 둘 것.
    ///
    ///   "동작 줄이기" 규칙은 위 오버로드와 같다 — 반복이라도 트랙을 만들지 않고
    ///   끝 상태를 한 번 적용한다.
    /// </remarks>
    class function Start(ATarget: TComponent; ADurationMs: Integer; AEase: TEaseKind;
      const AOnStep: TAnimStepProc; const AOnDone: TAnimDoneProc;
      const AOptions: TAnimOptions): TAnimHandle; overload;

    /// <summary>손잡이로 애니메이션을 취소합니다(콜백 없음).</summary>
    class procedure Cancel(AHandle: TAnimHandle);

    /// <summary>대상에 걸린 애니메이션을 모두 취소합니다(콜백 없음).</summary>
    class procedure CancelFor(ATarget: TComponent);

    /// <summary>대상에 걸린 애니메이션을 <b>끝 상태로 즉시 보내고</b> 정리합니다.</summary>
    /// <remarks>중간 모습으로 굳는 것을 막아야 할 때 씁니다(창을 닫기 직전 등).</remarks>
    class procedure FinishFor(ATarget: TComponent);

    /// <summary>대상에 진행 중인 애니메이션이 있는지.</summary>
    class function IsAnimating(ATarget: TComponent): Boolean;

    /// <summary>손잡이의 애니메이션이 아직 진행 중인지(끝났거나 취소됐으면 False).</summary>
    /// <param name="AHandle">Start 가 돌려준 손잡이. 0 이면 False.</param>
    /// <returns>진행 중이면 True.</returns>
    /// <remarks>
    ///   주의: 「내 애니메이션이 도는가」는 이것으로 묻는다 — <see cref="IsAnimating"/> 은 대상 단위라, 같은 대상에 다른
    ///   애니메이션이 돌면 이미 취소된 내 것까지 도는 것으로 보인다.
    /// </remarks>
    class function IsActive(AHandle: TAnimHandle): Boolean;

    /// <summary>진행 중인 애니메이션 개수(디버그·테스트용).</summary>
    class function ActiveCount: Integer;

    /// <summary>틱 소스를 갈아 끼웁니다(수직동기 구현 등).</summary>
    /// <remarks>진행 중인 애니메이션이 있으면 새 소스로 이어서 돕니다.</remarks>
    class procedure SetTickSource(const ASource: IAnimTickSource);

    /// <summary>시스템의 "동작 줄이기" 설정을 다시 읽습니다.</summary>
    /// <remarks>
    ///   값은 캐시한다 — 매번 <c>SystemParametersInfo</c> 를 부를 이유가 없다.
    ///   설정이 바뀌는 것은 드물고, 바뀌면 호스트가 <c>WM_SETTINGCHANGE</c> 에서 이걸 부르면 된다.
    /// </remarks>
    class procedure RefreshSystemSettings;

    /// <summary>
    ///   애니메이션 전체 스위치. False 면 모든 요청이 즉시 완료됩니다.
    /// </summary>
    class function  GetEnabled: Boolean; static;
    /// <summary>False 면 새 애니메이션을 즉시 완료하고, 진행 중인 애니메이션은 계속 실행한다.</summary>
    class procedure SetEnabled(AValue: Boolean); static;

    /// <summary>
    ///   시스템이 "동작 줄이기"를 요구하는지(Windows 설정 · 접근성).
    /// </summary>
    class function ReducedMotion: Boolean; static;
  end;

  /// <summary>
  ///   항목·탭처럼 여러 개가 나열되는 <b>부분</b>의 hover 전환 진행률을 관리하는 작은 상태 묶음.
  /// </summary>
  /// <remarks>
  ///   <para>주의: <b>마우스는 하나라서 동시에 hot 인 부분도 하나뿐이다</b> — 그래서 부분마다
  ///   진행률을 따로 두지 않고, (지금 부분·직전 부분·진행률 하나)로 충분하다. 들어오는
  ///   부분은 차오르고 나가는 부분은 같은 진행률만큼 빠진다.</para>
  ///
  ///   <para>같은 기능이 <c>TCustomControl</c> 에도 들어 있지만, 이 클래스는 상속 계층과
  ///   무관하다 — 팝업 <b>창</b>(TCustomForm 파생)처럼 그 컨트롤을 상속하지 않는 곳에서 쓴다.</para>
  ///
  ///   <para>"hot 인 부분 없음"은 -1 로 나타낸다(Vcl.Controls 의 <c>NO_PART</c> 와 같은 값).</para>
  /// </remarks>
  TPartTransition = class
  public
    /// <summary>"hot 인 부분이 없음"을 뜻하는 부분 ID.</summary>
    const NoPart = -1;
  private
    FAnim: TAnimHandle;
    FBlend: Single;
    FHotPart: Integer;
    FPrevHotPart: Integer;
    FTarget: TComponent;
  public
    /// <summary>전환 진행 중 다시 그릴 대상을 지정해 만듭니다.</summary>
    /// <param name="ATarget">진행률이 바뀔 때마다 무효화할 컨트롤(TControl 파생이어야 그려집니다).</param>
    constructor Create(ATarget: TComponent);
    destructor Destroy; override;

    /// <summary>hot 인 부분이 바뀌었음을 알립니다. 같은 값이면 아무 일도 하지 않습니다.</summary>
    /// <param name="APart">새로 hot 이 된 부분 ID. 없으면 -1.</param>
    /// <param name="ADurationMs">전환 시간(밀리초). 0 이하면 전환 없이 즉시 반영합니다.</param>
    /// <param name="AEase">이징.</param>
    procedure ChangeTo(APart: Integer; ADurationMs: Integer; AEase: TEaseKind = ekOutCubic);

    /// <summary>해당 부분의 hover 세기(0~1). 오버레이 알파나 색 혼합에 그대로 씁니다.</summary>
    function  AlphaOf(APart: Integer): Single;

    /// <summary>진행 중인 전환을 끊고 <b>끝 상태로 정착</b>시킵니다(hot 인 부분은 그대로).</summary>
    /// <remarks>
    ///   테마나 DPI 가 바뀌면 이전 상태의 색·치수가 더 이상 맞지 않는다 — 섞던 것을 멈추고
    ///   새 값으로 바로 가는 편이 낫다.
    /// </remarks>
    procedure Settle;

    /// <summary>지금 hot 인 부분 ID. 없으면 -1.</summary>
    property HotPart: Integer read FHotPart;
  end;

var
  /// <summary>
  ///   프레임 끝 무효화 훅. 기본은 nil — 컨트롤 계층(<c>controls/src/Vcl.Controls.pas</c> 의
  ///   <c>initialization</c>)이 <c>TControl.Invalidate</c> 구현을 걸어 준다.
  /// </summary>
  /// <remarks>
  ///   core(FBCore)에서 Vcl 을 없애기 위한 콜백 역전이다 — 무효화의 "실제 동작"은 항상
  ///   controls 쪽 책임이고, 엔진은 훅이 있으면 부르고 없으면 아무 것도 하지 않는다.
  /// </remarks>
  GAnimInvalidateProc: TAnimInvalidateProc = nil;

resourcestring
  SAnimEngineMainThreadOnlyAssert = 'TAnimEngine 은 메인 스레드에서만 쓸 수 있습니다 — TThread.Queue 로 넘기세요.';
  SAnimEngineFinishException = '애니메이션 마무리 중 예외 (%s: %s)';
  SAnimEngineStepException = '애니메이션 진행 중 예외 (%s: %s)';
  SAnimEngineInvalidateHookMissing = '무효화 훅(GAnimInvalidateProc)이 등록되지 않아 대상을 다시 그리지 못합니다';

implementation

{$REGION 'uses'}
uses
  Vcl.Base.Controls,   { ReduceMotion }
  System.Diagnostics,
  Winapi.Windows,
  Winapi.Messages,
  System.Log,
  System.Lang;
{$ENDREGION}

const
  { 틱 요청 간격(ms). 실제 간격은 이보다 거칠 수 있어 경과는 QPC 로 따로 잰다.
    0 이나 1 을 주면 시스템 타이머 해상도에 눌려 오히려 불규칙해진다. }
  TICK_INTERVAL_MS = 10;

  { 한 프레임에 반영할 최대 경과(초). 디버거에 멈췄다가 재개하면 몇 초가 한꺼번에
    들어와 애니메이션이 순간이동한다 — 그때는 차라리 느리게 이어지는 편이 낫다. }
  MAX_FRAME_SEC = 0.1;

  { SystemParametersInfo — 클라이언트 영역 애니메이션 사용 여부(접근성). }
  SPI_GETCLIENTAREAANIMATION_ = 4162;

var
  { GAnimInvalidateProc 미등록 경고를 프로세스 수명 중 1회로 제한한다. }
  GAnimInvalidateHookWarned: Boolean = False;

{$REGION 'TAnimTimerTickSource'}

type
  /// <summary>
  ///   기본 틱 소스 — 숨은 창의 <c>SetTimer</c> 로 프레임을 받고 경과는 QPC 로 잽니다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>TTimer</c> 를 쓰지 않는 이유는 의존을 줄이기 위해서다(이 유닛은 core 에 있다).
  ///   동작은 같다 — <c>TTimer</c> 도 내부에서 숨은 창 + <c>SetTimer</c> 를 쓴다.
  /// </remarks>
  TAnimTimerTickSource = class(TInterfacedObject, IAnimTickSource)
  private
    FHandle: HWND;
    FLast: Int64;
    FRunning: Boolean;
    FTimerId: UINT_PTR;
    FWatch: TStopwatch;

    FOnTick: TAnimTickProc;

    procedure WndProc(var AMsg: TMessage);
  public
    constructor Create;
    destructor Destroy; override;

    procedure SetOnTick(const AProc: TAnimTickProc);
    procedure Start;
    procedure Stop;
    function  IsRunning: Boolean;
  end;

constructor TAnimTimerTickSource.Create;
begin
  inherited Create;

  FHandle := AllocateHWnd(WndProc);
  FWatch := TStopwatch.StartNew;
end;

destructor TAnimTimerTickSource.Destroy;
begin
  Stop;

  if FHandle <> 0 then
  begin
    DeallocateHWnd(FHandle);
    FHandle := 0;
  end;

  inherited;
end;

function TAnimTimerTickSource.IsRunning: Boolean;
begin
  Result := FRunning;
end;

procedure TAnimTimerTickSource.SetOnTick(const AProc: TAnimTickProc);
begin
  FOnTick := AProc;
end;

procedure TAnimTimerTickSource.Start;
begin
  if FRunning or (FHandle = 0) then
  begin
    Exit;
  end;

  FLast := FWatch.ElapsedTicks;
  FTimerId := Winapi.Windows.SetTimer(FHandle, 1, TICK_INTERVAL_MS, nil);
  FRunning := FTimerId <> 0;
end;

procedure TAnimTimerTickSource.Stop;
begin
  if not FRunning then
  begin
    Exit;
  end;

  Winapi.Windows.KillTimer(FHandle, 1);
  FTimerId := 0;
  FRunning := False;
end;

procedure TAnimTimerTickSource.WndProc(var AMsg: TMessage);
begin
  if AMsg.Msg <> WM_TIMER then
  begin
    AMsg.Result := DefWindowProc(FHandle, AMsg.Msg, AMsg.WParam, AMsg.LParam);

    Exit;
  end;

  AMsg.Result := 0;

  if not Assigned(FOnTick) then
  begin
    Exit;
  end;

  { 주의: 타이머가 언제 왔는지가 아니라 <b>실제로 얼마나 지났는지</b>를 쓴다. }
  var LNow := FWatch.ElapsedTicks;
  var LDelta := (LNow - FLast) / TStopwatch.Frequency;
  FLast := LNow;

  if LDelta <= 0 then
  begin
    Exit;
  end;

  if LDelta > MAX_FRAME_SEC then
  begin
    LDelta := MAX_FRAME_SEC;
  end;

  FOnTick(LDelta);
end;

{$ENDREGION}

{$REGION 'TAnimEngine'}

class constructor TAnimEngine.Create;
begin
  FInstance := nil;
end;

class destructor TAnimEngine.Destroy;
begin
  FreeAndNil(FInstance);
end;

constructor TAnimEngine.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FEnabled := True;
  FNextHandle := 1;
  FTracks := TObjectList<TAnimTrack>.Create(True);

  FTick := TAnimTimerTickSource.Create;
  FTick.SetOnTick(
    procedure(ADeltaSec: Double)
    begin
      DoTick(ADeltaSec);
    end);
end;

destructor TAnimEngine.Destroy;
begin
  if Assigned(FTick) then
  begin
    FTick.Stop;
    FTick := nil;
  end;

  FreeAndNil(FTracks);

  inherited;
end;

class function TAnimEngine.Instance: TAnimEngine;
begin
  if FInstance = nil then
  begin
    FInstance := TAnimEngine.Create(nil);
  end;

  Result := FInstance;
end;

class function TAnimEngine.ActiveCount: Integer;
begin
  Result := 0;

  { no engine (none made yet, or freed at the end): no animation - asking does not make one }
  if FInstance = nil then
  begin
    Exit;
  end;

  for var LTrack in FInstance.FTracks do
  begin
    if not LTrack.Cancelled then
    begin
      Inc(Result);
    end;
  end;
end;

class function TAnimEngine.GetEnabled: Boolean;
begin
  Result := Instance.FEnabled;
end;

class procedure TAnimEngine.SetEnabled(AValue: Boolean);
begin
  Instance.FEnabled := AValue;
end;

function TAnimEngine.GetReducedMotion: Boolean;
begin
  if not FReducedMotionKnown then
  begin
    var LOn: BOOL := True;
    if SystemParametersInfo(SPI_GETCLIENTAREAANIMATION_, 0, @LOn, 0) then
    begin
      FReducedMotion := not LOn;
    end
    else
    begin
      { 물어보지 못했으면 애니메이션을 켜 둔다 — 기본 동작을 잃지 않는 쪽으로. }
      FReducedMotion := False;
    end;

    FReducedMotionKnown := True;
  end;

  { 앱이 스스로 끈 것(ReduceMotion — 무인 시험이 켠다)도 같은 뜻이다. }
  Result := FReducedMotion or Vcl.Base.Controls.ReduceMotion;
end;

class function TAnimEngine.ReducedMotion: Boolean;
begin
  Result := Instance.GetReducedMotion;
end;

class procedure TAnimEngine.RefreshSystemSettings;
begin
  Instance.FReducedMotionKnown := False;
end;

class procedure TAnimEngine.SetTickSource(const ASource: IAnimTickSource);
begin
  if ASource = nil then
  begin
    Exit;
  end;

  var LSelf := Instance;
  var LWasRunning := Assigned(LSelf.FTick) and LSelf.FTick.IsRunning;

  if Assigned(LSelf.FTick) then
  begin
    LSelf.FTick.Stop;
  end;

  LSelf.FTick := ASource;
  LSelf.FTick.SetOnTick(
    procedure(ADeltaSec: Double)
    begin
      LSelf.DoTick(ADeltaSec);
    end);

  if LWasRunning then
  begin
    LSelf.FTick.Start;
  end;
end;

procedure TAnimEngine.UpdateTickState;
begin
  if not Assigned(FTick) then
  begin
    Exit;
  end;

  var LHasWork := False;
  for var LTrack in FTracks do
  begin
    if not LTrack.Cancelled then
    begin
      LHasWork := True;

      Break;
    end;
  end;

  if LHasWork then
  begin
    FTick.Start;
  end
  else
  begin
    FTick.Stop;
  end;
end;

class function TAnimOptions.Default: TAnimOptions;
begin
  Result.DelayMs := 0;
  Result.InvalidateTarget := True;
  Result.Loop := False;
  Result.AutoReverse := False;
end;

class function TAnimEngine.Start(ATarget: TComponent; ADurationMs: Integer;
  AEase: TEaseKind; const AOnStep: TAnimStepProc; const AOnDone: TAnimDoneProc;
  ADelayMs: Integer; AInvalidateTarget: Boolean): TAnimHandle;
begin
  var LOptions := TAnimOptions.Default;
  LOptions.DelayMs := ADelayMs;
  LOptions.InvalidateTarget := AInvalidateTarget;

  Result := Start(ATarget, ADurationMs, AEase, AOnStep, AOnDone, LOptions);
end;

class function TAnimEngine.Start(ATarget: TComponent; ADurationMs: Integer;
  AEase: TEaseKind; const AOnStep: TAnimStepProc; const AOnDone: TAnimDoneProc;
  const AOptions: TAnimOptions): TAnimHandle;
begin
  { 주의: 엔진은 메인 스레드 전용이다 — 워커에서 부르면 트랙 목록을 동시에 고쳐 터진다.
    콜백도 UI 를 건드리므로 애초에 워커에서 시작할 이유가 없다. 워커에서 화면을 바꾸려면
    TThread.Queue 로 메인에 넘긴 뒤 거기서 시작한다.
    Assert 는 릴리스에서 사라지므로 개발 중에 잡는 용도다(런타임 비용 0). }
  Assert(GetCurrentThreadID = MainThreadID,
    SRes(@SAnimEngineMainThreadOnlyAssert));

  Result := 0;

  var LSelf := Instance;

  { 애니메이션을 하지 않기로 한 경우 — 결과는 같아야 하므로 끝 상태를 그 자리에서 적용한다. }
  if (ADurationMs <= 0) or not LSelf.FEnabled or LSelf.GetReducedMotion then
  begin
    if Assigned(AOnStep) then
    begin
      AOnStep(1.0);
    end;

    if Assigned(AOnDone) then
    begin
      AOnDone();
    end;

    Exit;
  end;

  var LTrack := TAnimTrack.Create;
  LTrack.FHandle := LSelf.FNextHandle;
  Inc(LSelf.FNextHandle);

  LTrack.FTarget := ATarget;
  LTrack.FDurationSec := ADurationMs / 1000;
  LTrack.FDelaySec := AOptions.DelayMs / 1000;
  LTrack.FEase := AEase;
  LTrack.FOnStep := AOnStep;
  LTrack.FOnDone := AOnDone;
  LTrack.FInvalidateTarget := AOptions.InvalidateTarget;
  LTrack.FLoop := AOptions.Loop;
  LTrack.FAutoReverse := AOptions.AutoReverse;

  { 주의: 파괴 통지를 받아야 콜백이 유령 컨트롤을 건드리지 않는다. }
  if Assigned(ATarget) then
  begin
    ATarget.FreeNotification(LSelf);
  end;

  LSelf.FTracks.Add(LTrack);
  LSelf.UpdateTickState;

  Result := LTrack.FHandle;
end;

class procedure TAnimEngine.Cancel(AHandle: TAnimHandle);
begin
  { 주의: 메인 스레드 전용 — Start 와 같은 이유다(트랙 목록 동시 수정). }
  Assert(GetCurrentThreadID = MainThreadID,
    SRes(@SAnimEngineMainThreadOnlyAssert));

  if AHandle = 0 then
  begin
    Exit;
  end;

  { no engine: nothing to stop - a control freed after the engine (the program's end) does not make one again
    that nothing frees }
  if FInstance = nil then
  begin
    Exit;
  end;

  var LSelf := FInstance;
  for var LTrack in LSelf.FTracks do
  begin
    if LTrack.FHandle = AHandle then
    begin
      LTrack.FCancelled := True;

      Break;
    end;
  end;

  if not LSelf.FTicking then
  begin
    LSelf.Sweep;
    LSelf.UpdateTickState;
  end;
end;

class procedure TAnimEngine.CancelFor(ATarget: TComponent);
begin
  { 주의: 메인 스레드 전용 — Start 와 같은 이유다. }
  Assert(GetCurrentThreadID = MainThreadID,
    SRes(@SAnimEngineMainThreadOnlyAssert));

  if ATarget = nil then
  begin
    Exit;
  end;

  { no engine: nothing to stop - a control freed after the engine (the program's end) does not make one again
    that nothing frees }
  if FInstance = nil then
  begin
    Exit;
  end;

  var LSelf := FInstance;
  for var LTrack in LSelf.FTracks do
  begin
    if LTrack.FTarget = ATarget then
    begin
      LTrack.FCancelled := True;
    end;
  end;

  if not LSelf.FTicking then
  begin
    LSelf.Sweep;
    LSelf.UpdateTickState;
  end;
end;

class procedure TAnimEngine.FinishFor(ATarget: TComponent);
begin
  { 주의: 메인 스레드 전용 — Start 와 같은 이유다. }
  Assert(GetCurrentThreadID = MainThreadID,
    SRes(@SAnimEngineMainThreadOnlyAssert));

  if ATarget = nil then
  begin
    Exit;
  end;

  { no engine: nothing to stop - a control freed after the engine (the program's end) does not make one again
    that nothing frees }
  if FInstance = nil then
  begin
    Exit;
  end;

  var LSelf := FInstance;

  { 끝 상태를 적용한 뒤 취소한다. 콜백 안에서 또 취소가 들어올 수 있으므로
    목록 사본을 만들어 순회한다.
    주의: 도는 동안 FTicking 을 세워 둔다 — 콜백이 부른 Cancel·CancelFor 가 그 자리에서 Sweep 하면 사본에 남은 트랙
    (지금 콜백을 돌리는 트랙까지)이 해제된 채 다음 반복에서 쓰인다. 거두는 일은 끝난 뒤 한 번만 한다. }
  var LWasTicking := LSelf.FTicking;
  LSelf.FTicking := True;
  var LSnapshot := TList<TAnimTrack>.Create;
  try
    for var LTrack in LSelf.FTracks do
    begin
      if (LTrack.FTarget = ATarget) and not LTrack.FCancelled then
      begin
        LSnapshot.Add(LTrack);
      end;
    end;

    for var LTrack in LSnapshot do
    begin
      { 앞 트랙의 콜백이 이미 취소한 트랙은 콜백 없이 끝낸다. }
      if LTrack.FCancelled then
      begin
        Continue;
      end;

      LTrack.FCancelled := True;

      try
        if Assigned(LTrack.FOnStep) then
        begin
          LTrack.FOnStep(1.0);
        end;

        if Assigned(LTrack.FOnDone) then
        begin
          LTrack.FOnDone();
        end;
      except
        on E: Exception do
        begin
          TLog.Instance.Error(SRes(@SAnimEngineFinishException, [E.ClassName, E.Message]), 'Anim');
        end;
      end;
    end;
  finally
    LSnapshot.Free;
    LSelf.FTicking := LWasTicking;
  end;

  if not LSelf.FTicking then
  begin
    LSelf.Sweep;
    LSelf.UpdateTickState;
  end;
end;

class function TAnimEngine.IsActive(AHandle: TAnimHandle): Boolean;
begin
  Result := False;
  if AHandle = 0 then
  begin
    Exit;
  end;

  { no engine (none made yet, or freed at the end): no animation - asking does not make one }
  if FInstance = nil then
  begin
    Exit;
  end;

  for var LTrack in FInstance.FTracks do
  begin
    if LTrack.FHandle = AHandle then
    begin
      Exit(not LTrack.FCancelled);
    end;
  end;
end;

class function TAnimEngine.IsAnimating(ATarget: TComponent): Boolean;
begin
  Result := False;
  if ATarget = nil then
  begin
    Exit;
  end;

  { no engine (none made yet, or freed at the end): no animation - asking does not make one }
  if FInstance = nil then
  begin
    Exit;
  end;

  for var LTrack in FInstance.FTracks do
  begin
    if (LTrack.FTarget = ATarget) and not LTrack.FCancelled then
    begin
      Exit(True);
    end;
  end;
end;

procedure TAnimEngine.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited Notification(AComponent, Operation);

  if Operation <> opRemove then
  begin
    Exit;
  end;

  if FTickDirty <> nil then
  begin
    FTickDirty.Remove(AComponent);
  end;

  { 주의: 대상이 사라졌다 — 이 트랙들의 콜백은 이제 위험하다. 콜백 없이 취소한다. }
  for var LTrack in FTracks do
  begin
    if LTrack.FTarget = AComponent then
    begin
      LTrack.FCancelled := True;
      LTrack.FTarget := nil;
      LTrack.FOnStep := nil;
      LTrack.FOnDone := nil;
    end;
  end;
end;

function TAnimEngine.StepTrack(ATrack: TAnimTrack; ADeltaSec: Double): Boolean;
begin
  Result := False;

  ATrack.FElapsedSec := ATrack.FElapsedSec + ADeltaSec;

  { 시작 전 대기 }
  if ATrack.FElapsedSec < ATrack.FDelaySec then
  begin
    Exit;
  end;

  var LRun := ATrack.FElapsedSec - ATrack.FDelaySec;
  var LFrac := LRun / ATrack.FDurationSec;

  var LDone := LFrac >= 1;
  if LDone then
  begin
    LFrac := 1;
  end;

  var LT := LFrac;
  if ATrack.FReversing then
  begin
    LT := 1 - LT;
  end;

  var LProgress := ApplyEase(ATrack.FEase, LT);

  if Assigned(ATrack.FOnStep) then
  begin
    ATrack.FOnStep(LProgress);
  end;

  if not LDone then
  begin
    Exit;
  end;

  { 왕복이면 한 번 더 돌아온다. }
  if ATrack.FAutoReverse and not ATrack.FReversing then
  begin
    ATrack.FReversing := True;
    ATrack.FElapsedSec := ATrack.FDelaySec;

    Exit;
  end;

  if ATrack.FLoop then
  begin
    ATrack.FReversing := False;
    ATrack.FElapsedSec := ATrack.FDelaySec;

    Exit;
  end;

  if Assigned(ATrack.FOnDone) then
  begin
    ATrack.FOnDone();
  end;

  Result := True;
end;

procedure TAnimEngine.DoTick(ADeltaSec: Double);
begin
  if FTicking then
  begin
    Exit;
  end;

  FTicking := True;
  try
    { 이번 프레임에 다시 그릴 컨트롤 — 여러 애니메이션이 같은 대상을 건드려도 한 번만 그린다. }
    var LDirty := TList<TComponent>.Create;
    FTickDirty := LDirty;
    try
      { 주의: 순회 중 콜백이 트랙을 추가·취소할 수 있으므로 인덱스로 돌고, 실제 제거는 뒤에 한다. }
      for var I := 0 to FTracks.Count - 1 do
      begin
        if I >= FTracks.Count then
        begin
          Break;
        end;

        var LTrack := FTracks[I];
        if LTrack.Cancelled then
        begin
          Continue;
        end;

        var LFinished := False;
        try
          LFinished := StepTrack(LTrack, ADeltaSec);
        except
          on E: Exception do
          begin
            { 한 애니메이션의 사고가 나머지를 멈추면 안 된다. }
            TLog.Instance.Error(SRes(@SAnimEngineStepException, [E.ClassName, E.Message]), 'Anim');
            LTrack.FCancelled := True;
          end;
        end;

        if LTrack.FInvalidateTarget and Assigned(LTrack.FTarget) and
           (LDirty.IndexOf(LTrack.FTarget) < 0) then
        begin
          LDirty.Add(LTrack.FTarget);
        end;

        if LFinished then
        begin
          LTrack.FCancelled := True;
        end;
      end;

      for var LComp in LDirty do
      begin
        if Assigned(GAnimInvalidateProc) then
        begin
          GAnimInvalidateProc(LComp);
        end
        else
        begin
          { 주의: 60fps 로 돌 수 있는 경로라 매 프레임 로그하면 그 자체가 폭주다 — 최초 1회만. }
          if not GAnimInvalidateHookWarned then
          begin
            GAnimInvalidateHookWarned := True;
            TLog.Instance.Warn(
              SRes(@SAnimEngineInvalidateHookMissing), 'Anim');
          end;
        end;
      end;
    finally
      FTickDirty := nil;
      LDirty.Free;
    end;
  finally
    FTicking := False;
  end;

  Sweep;
  UpdateTickState;
end;

procedure TAnimEngine.Sweep;
begin
  for var I := FTracks.Count - 1 downto 0 do
  begin
    if FTracks[I].Cancelled then
    begin
      FTracks.Delete(I);
    end;
  end;
end;

{$ENDREGION}

{$REGION 'TPartTransition'}

constructor TPartTransition.Create(ATarget: TComponent);
begin
  inherited Create;

  FTarget := ATarget;
  FHotPart := -1;
  FPrevHotPart := -1;
  FBlend := 1;
end;

destructor TPartTransition.Destroy;
begin
  { 진행 중인 전환을 끊는다 — 엔진이 대상 파괴도 감시하지만, 이 상태 묶음이 먼저 사라질
    수도 있으므로(대상보다 짧게 사는 경우) 명시적으로 정리한다. }
  TAnimEngine.Cancel(FAnim);

  inherited;
end;

function TPartTransition.AlphaOf(APart: Integer): Single;
begin
  if APart < 0 then
  begin
    Exit(0);
  end;

  { 들어오는 부분은 차오르고, 나가는 부분은 같은 진행률만큼 빠진다. }
  if APart = FHotPart then
  begin
    Exit(FBlend);
  end;

  if APart = FPrevHotPart then
  begin
    Exit(1 - FBlend);
  end;

  Result := 0;
end;

procedure TPartTransition.Settle;
begin
  TAnimEngine.Cancel(FAnim);
  FAnim := 0;

  { 직전 부분도 지운다 — 남겨 두면 AlphaOf 가 그 부분에 1-1=0 을 주긴 하지만,
    다음 전환에서 "직전"이 두 세대 전 값이 되어 헷갈린다. }
  FPrevHotPart := FHotPart;
  FBlend := 1;
end;

procedure TPartTransition.ChangeTo(APart: Integer; ADurationMs: Integer; AEase: TEaseKind);
var
  LSelf: TPartTransition;
begin
  if APart = FHotPart then
  begin
    Exit;
  end;

  FPrevHotPart := FHotPart;
  FHotPart := APart;

  if ADurationMs <= 0 then
  begin
    FBlend := 1;

    Exit;
  end;

  FBlend := 0;

  { 주의: 직전 전환이 아직 돌고 있으면 끊는다 — 두 트랙이 같은 진행률을 쓰면 값이 튄다.
    핸들로 이 트랙만 골라 끊어야 대상의 다른 애니메이션이 죽지 않는다. }
  TAnimEngine.Cancel(FAnim);

  LSelf := Self;
  FAnim := TAnimEngine.Start(FTarget, ADurationMs, AEase,
    procedure(AProgress: Single)
    begin
      LSelf.FBlend := AProgress;
    end);
end;

{$ENDREGION}

var
  AnimEngineResStrings: array[0..3] of TResStringItem;

initialization
  AnimEngineResStrings[0].Res := @SAnimEngineMainThreadOnlyAssert; AnimEngineResStrings[0].Name := 'SAnimEngineMainThreadOnlyAssert';
  AnimEngineResStrings[1].Res := @SAnimEngineFinishException; AnimEngineResStrings[1].Name := 'SAnimEngineFinishException';
  AnimEngineResStrings[2].Res := @SAnimEngineStepException; AnimEngineResStrings[2].Name := 'SAnimEngineStepException';
  AnimEngineResStrings[3].Res := @SAnimEngineInvalidateHookMissing; AnimEngineResStrings[3].Name := 'SAnimEngineInvalidateHookMissing';
  RegisterLangStrings('Vcl.AnimEngine', AnimEngineResStrings);

finalization
  UnregisterLangStrings(AnimEngineResStrings);

end.
