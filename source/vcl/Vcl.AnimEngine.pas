/// <summary>
///   Animation engine: one tick drives all animations.
/// </summary>
/// <remarks>
///   <para>Warning: why one global. With a <c>TTimer</c> per animation, ten running in a window send ten
///   <c>WM_TIMER</c> messages, and as that message is low priority and arrives only when the queue is empty, it
///   stutters during scrolling. Gathering the tick into one gives one message too, and per frame the "controls changed
///   this time" can be collected to bundle repainting into one.</para>
///
///   <para>Warning: elapsed time is measured with QPC. The timer period (about 15.6ms) overlapping with the
///   resolution of <c>GetTickCount</c> (the same 15.6ms) makes frame intervals jump noticeably. The timer gives the
///   tick, but how much has passed is measured separately with the high resolution counter.</para>
///
///   <para>Warning: the tick source can be swapped (<see cref="IAnimTickSource"/>). It is timer based now, but
///   replacing it with an implementation synced to DWM vsync would make every control using the engine smoother at
///   once.</para>
///
///   <para>Warning: it stops by itself when the target dies. It is notified of destruction through
///   <c>FreeNotification</c> and removes that target's tracks: this is the key to preventing callbacks from touching
///   an already freed control.</para>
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
  /// <summary>Animation handle. 0 means "none" (already finished or not created).</summary>
  TAnimHandle = type Integer;

  /// <summary>Receives the progress (after easing) every frame.</summary>
  TAnimStepProc = reference to procedure(AProgress: Single);

  /// <summary>Called once when the animation ends.</summary>
  TAnimDoneProc = reference to procedure;

  /// <summary>Receives the time (seconds) since the previous tick when a tick occurs.</summary>
  TAnimTickProc = reference to procedure(ADeltaSec: Double);

  /// <summary>Invalidation hook that makes the target repaint.</summary>
  /// <param name="AComponent">Target to repaint. The actual invalidation method is decided by the hook
  ///   implementation.</param>
  /// <remarks>
  ///   Warning: the engine (core, FBCore) knows only <c>TComponent</c> and not Vcl: what "repaint" actually means
  ///   (<c>TControl.Invalidate</c> and so on) is injected through this hook by the control layer
  ///   (<see cref="GAnimInvalidateProc"/>). Without a hook, invalidation requests are silently ignored: that
  ///   situation is warned with <c>TLog</c> only the first time.
  /// </remarks>
  TAnimInvalidateProc = reference to procedure(const AComponent: TComponent);

  /// <summary>
  ///   Animation start options. Make with <see cref="Default"/> and change only what is needed.
  /// </summary>
  /// <remarks>
  ///   Gathered into a record instead of growing arguments: attaching rarely used settings such as looping and
  ///   ping-pong to the basic overload would make call sites hard to read, like
  ///   <c>Start(t, 200, ekLinear, s, nil, 0, True, False, False)</c>.
  /// </remarks>
  TAnimOptions = record
    /// <summary>Time to delay the start (milliseconds).</summary>
    DelayMs: Integer;
    /// <summary>Whether to repaint the target every frame. Turn off if repainting is unnecessary, such as when only alpha
///   changes.</summary>
    InvalidateTarget: Boolean;
    /// <summary>
    ///   Starts over when finished: does not stop by itself (must be cancelled to end, and there is no completion
    ///   callback).
    /// </summary>
    Loop: Boolean;
    /// <summary>When finished, goes back once in reverse. Used with Loop, it repeats the round trip.</summary>
    AutoReverse: Boolean;

    /// <summary>Default values (no delay, invalidation on, no loop or ping-pong).</summary>
    class function Default: TAnimOptions; static;
  end;

  /// <summary>
  ///   What produces frames. The engine knows only this interface, not the actual implementation (timer or vsync).
  /// </summary>
  IAnimTickSource = interface
    ['{2C7A6F41-5E3B-4C8A-9D21-7E4F5A8B6C33}']
    /// <summary>Sets the callback that receives ticks. Must be called before starting.</summary>
    procedure SetOnTick(const AProc: TAnimTickProc);
    /// <summary>Starts ticking. Does nothing if already running.</summary>
    procedure Start;
    /// <summary>Stops ticking.</summary>
    procedure Stop;
    /// <summary>Whether it is running.</summary>
    function  IsRunning: Boolean;
  end;

  /// <summary>State of one animation.</summary>
  /// <remarks>For engine internals, but public so that the in-progress state can be inspected.</remarks>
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
    /// <summary>Handle of this track.</summary>
    property Handle: TAnimHandle read FHandle;
    /// <summary>Target component (may be absent). The track is cancelled automatically when it is destroyed.</summary>
    property Target: TComponent read FTarget;
    /// <summary>Cancel mark. Not removed immediately, so as to delete safely during iteration.</summary>
    property Cancelled: Boolean read FCancelled;
  end;

  /// <summary>
  ///   Animation engine (singleton).
  /// </summary>
  /// <remarks>
  ///   Call all methods only on the main thread: callbacks touch controls.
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
    { Targets DoTick is to repaint this frame: Notification removes from here any target freed in the middle. }
    FTickDirty: TList<TComponent>;
    FTracks: TObjectList<TAnimTrack>;

    /// <summary>Actually deletes finished and cancelled tracks (only outside iteration).</summary>
    procedure Sweep;
    /// <summary>Advances one track. True if it ended.</summary>
    function  StepTrack(ATrack: TAnimTrack; ADeltaSec: Double): Boolean;
    /// <summary>Tick handling. Advances all tracks and bundles repainting into one.</summary>
    procedure DoTick(ADeltaSec: Double);
    /// <summary>Turns the tick on if there are tracks, off otherwise (no timer running while idle).</summary>
    procedure UpdateTickState;
    function  GetReducedMotion: Boolean;
  protected
    /// <summary>Target destruction notification: cancels all tracks of that target.</summary>
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>Engine instance. Do not create one yourself.</summary>
    class function Instance: TAnimEngine;

    /// <summary>Starts an animation.</summary>
    /// <param name="ATarget">
    ///   Target component. This animation is cancelled automatically when it is destroyed. nil is allowed.
    /// </param>
    /// <param name="ADurationMs">Duration (milliseconds). 0 or less completes immediately.</param>
    /// <param name="AEase">Easing curve.</param>
    /// <param name="AOnStep">Receives the progress (0..1, after easing) every frame.</param>
    /// <param name="AOnDone">Called once when finished. Optional.</param>
    /// <param name="ADelayMs">Wait before starting (milliseconds).</param>
    /// <param name="AInvalidateTarget">
    ///   True repaints the target every frame (once even if several animations touch the same target).
    /// </param>
    /// <returns>Handle. 0 if completed immediately or not created.</returns>
    /// <remarks>
    ///   Warning: "reduce motion" is respected: if animation effects are off in Windows or
    ///   <see cref="Enabled"/> is False, no track is made and <c>AOnStep(1.0)</c> and <c>AOnDone</c> are called
    ///   right there. Because only the animation should disappear and the result should be the same (no
    ///   half-drawn screen should remain).
    /// </remarks>
    class function Start(ATarget: TComponent; ADurationMs: Integer; AEase: TEaseKind;
      const AOnStep: TAnimStepProc; const AOnDone: TAnimDoneProc = nil;
      ADelayMs: Integer = 0; AInvalidateTarget: Boolean = True): TAnimHandle; overload;

    /// <summary>
    ///   Starts with an options record: used when more arguments such as looping and ping-pong are needed.
    /// </summary>
    /// <param name="AOptions">Delay, invalidation, loop, ping-pong. Start from
    ///   <c>TAnimOptions.Default</c>.</param>
    /// <returns>Handle. 0 if completed immediately or not created.</returns>
    /// <remarks>
    ///   Warning: a loop does not end by itself: it must be stopped with <see cref="Cancel"/> or
    ///   <see cref="CancelFor"/>, and <c>AOnDone</c> is not called either. Be sure to keep the handle.
    ///
    ///   The "reduce motion" rule is the same as for the overload above: even for a loop no track is made and the end
    ///   state is applied once.
    /// </remarks>
    class function Start(ATarget: TComponent; ADurationMs: Integer; AEase: TEaseKind;
      const AOnStep: TAnimStepProc; const AOnDone: TAnimDoneProc;
      const AOptions: TAnimOptions): TAnimHandle; overload;

    /// <summary>Cancels an animation by handle (no callbacks).</summary>
    class procedure Cancel(AHandle: TAnimHandle);

    /// <summary>Cancels all animations on the target (no callbacks).</summary>
    class procedure CancelFor(ATarget: TComponent);

    /// <summary>Sends the animations on the target to their end state at once and cleans them up.</summary>
    /// <remarks>Used when freezing in an intermediate look must be avoided (right before closing a window and so
    ///   on).</remarks>
    class procedure FinishFor(ATarget: TComponent);

    /// <summary>Whether there is an animation in progress on the target.</summary>
    class function IsAnimating(ATarget: TComponent): Boolean;

    /// <summary>Whether the animation of the handle is still in progress (False if finished or cancelled).</summary>
    /// <param name="AHandle">Handle returned by Start. False if 0.</param>
    /// <returns>True if in progress.</returns>
    /// <remarks>
    ///   Warning: ask "is my animation running" with this: <see cref="IsAnimating"/> is per target, so if another
    ///   animation runs on the same target, even my already cancelled one appears to be running.
    /// </remarks>
    class function IsActive(AHandle: TAnimHandle): Boolean;

    /// <summary>Number of animations in progress (for debugging and tests).</summary>
    class function ActiveCount: Integer;

    /// <summary>Swaps the tick source (a vsync implementation and so on).</summary>
    /// <remarks>If there are animations in progress, they continue on the new source.</remarks>
    class procedure SetTickSource(const ASource: IAnimTickSource);

    /// <summary>Reads the system "reduce motion" setting again.</summary>
    /// <remarks>
    ///   The value is cached: no reason to call <c>SystemParametersInfo</c> every time. The setting rarely changes,
    ///   and when it does the host calls this from <c>WM_SETTINGCHANGE</c>.
    /// </remarks>
    class procedure RefreshSystemSettings;

    /// <summary>
    ///   Switch for all animation. If False, every request completes immediately.
    /// </summary>
    class function  GetEnabled: Boolean; static;
    /// <summary>If False, new animations complete immediately, and animations in progress keep running.</summary>
    class procedure SetEnabled(AValue: Boolean); static;

    /// <summary>
    ///   Whether the system asks to "reduce motion" (Windows settings, accessibility).
    /// </summary>
    class function ReducedMotion: Boolean; static;
  end;

  /// <summary>
  ///   Small state bundle that manages the hover transition progress of parts listed several at a time, such as
  ///   items and tabs.
  /// </summary>
  /// <remarks>
  ///   <para>Warning: there is one mouse, so only one part is hot at a time: so progress is not kept per part,
  ///   and (current part, previous part, one progress) is enough. The entering part fills and the leaving part drains
  ///   by the same progress.</para>
  ///
  ///   <para>The same feature is also in <c>TCustomControl</c>, but this class is independent of the inheritance
  ///   hierarchy: it is used where that control is not inherited, such as popup windows (TCustomForm
  ///   descendants).</para>
  ///
  ///   <para>"No hot part" is expressed as -1 (the same value as <c>NO_PART</c> of Vcl.Controls).</para>
  /// </remarks>
  TPartTransition = class
  public
    /// <summary>Part ID meaning "no part is hot".</summary>
    const NoPart = -1;
  private
    FAnim: TAnimHandle;
    FBlend: Single;
    FHotPart: Integer;
    FPrevHotPart: Integer;
    FTarget: TComponent;
  public
    /// <summary>Creates it, specifying the target to repaint while a transition runs.</summary>
    /// <param name="ATarget">Control to invalidate whenever the progress changes (it must be a TControl descendant to
    ///   be drawn).</param>
    constructor Create(ATarget: TComponent);
    destructor Destroy; override;

    /// <summary>Announces that the hot part changed. Nothing happens if it is the same value.</summary>
    /// <param name="APart">Newly hot part ID. -1 if none.</param>
    /// <param name="ADurationMs">Transition time (milliseconds). 0 or less applies at once without
    ///   transition.</param>
    /// <param name="AEase">Easing.</param>
    procedure ChangeTo(APart: Integer; ADurationMs: Integer; AEase: TEaseKind = ekOutCubic);

    /// <summary>Hover strength (0~1) of the part. Use directly as overlay alpha or color mix.</summary>
    function  AlphaOf(APart: Integer): Single;

    /// <summary>Cuts off the transition in progress and settles to the end state (the hot part is
///   unchanged).</summary>
    /// <remarks>
    ///   When the theme or DPI changes, the previous state's colors and sizes no longer fit: better to stop mixing and
    ///   go straight to the new values.
    /// </remarks>
    procedure Settle;

    /// <summary>Currently hot part ID. -1 if none.</summary>
    property HotPart: Integer read FHotPart;
  end;

var
  /// <summary>
  ///   End-of-frame invalidation hook. Default nil: the control layer (the <c>initialization</c> of
  ///   <c>controls/src/Vcl.Controls.pas</c>) installs the <c>TControl.Invalidate</c> implementation.
  /// </summary>
  /// <remarks>
  ///   Callback inversion to remove Vcl from core (FBCore): the "actual behavior" of invalidation is always the
  ///   controls side's responsibility, and the engine calls the hook if present and does nothing otherwise.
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
