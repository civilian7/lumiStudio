/// <summary>
///   Shared context: the "current values" the whole app sees together (patient, visit, department and so on). Change it
///   in one place and subscribed screens follow. Access it with <c>TShellContext.Current</c> (if there is an app shell,
///   the same instance as the shell's).
/// </summary>
/// <remarks>
///   <para><c>AppShell.EventBus</c> is for one-time events and <c>ContextRegistry</c> for looking up services
///   (interfaces). This unit holds <b>values</b> and announces changes.</para>
///   <para>Values are flat <c>IValue</c>: web screens, automation and BPLs exchange the same values. To handle them as
///   records, use the typed version of <see cref="TContextStore"/> (converted through JSON).</para>
///   <para>Warning: read and subscribe on the <b>main thread</b>. Writing (Put, Remove) may be done from another
///   thread, in which case it is handed to the main thread.</para>
/// </remarks>
unit AppShell.Context;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json,    // Warning: before System.Value: so that the enumeration value iscValue of System.Json does not hide IValue (the later unit wins)
  System.Value,
  AppShell.EventBus,
  System.JsonMapper;
{$ENDREGION}

type
  /// <summary>Shell contract violation (missing screen instance, undeclared command, no permission, bad range and so
/// on).</summary>
  EShellError = class(Exception);

  /// <summary>Scope of a context value.</summary>
  TContextScope = (
    /// <summary>The whole login session. Cleared on logout and role switch.</summary>
    csSession,
    /// <summary>One work window (multiple work windows). Cleared when the window is closed or on logout.</summary>
    csWindow);

  /// <summary>
  ///   Context key declaration. <b>The project</b> defines the key name, scope and whether it is personal information
  ///   (components do not know domain concepts such as patient or visit).
  /// </summary>
  TContextKey = record
    Name: string;
    Scope: TContextScope;
    /// <summary>Personal information (patient identification and so on). Masked when exported to logs, audit or AI
/// tools.</summary>
    Pii: Boolean;
    class function Create(const AName: string; AScope: TContextScope = csSession;
      APii: Boolean = False): TContextKey; static;
  end;

  /// <summary>Contents of a context change notification.</summary>
  TContextChange = record
    Key: string;
    Scope: TContextScope;
    /// <summary>The window ID for work window scope, 0 for session scope.</summary>
    WindowId: Integer;
    OldValue: IValue;
    /// <summary>nil if removed.</summary>
    NewValue: IValue;
    Pii: Boolean;
  end;

  TContextChangeProc = reference to procedure(const AChange: TContextChange);

  /// <summary>Check before changing. If False, it is not changed (when an unsaved screen blocks a patient
/// switch).</summary>
  TContextGuardFunc = reference to function(const AChange: TContextChange): Boolean;

  /// <summary><see cref="IShellContext.Watch"/> options.</summary>
  TContextOption = (
    /// <summary>Does not send the current value when subscribing.</summary>
    coNoReplay,
    /// <summary>
    ///   If the owner is not visible, defers and sends only the last value once when it becomes visible
    ///   (<see cref="IShellContext.Resume"/>): so that ten screens hidden behind a tab do not all reload at once.
    /// </summary>
    coWhenVisible);
  TContextOptions = set of TContextOption;

  /// <summary>
  ///   Shared state held by the shell (patient, visit, department and so on). Typed values (<c>IValue</c>), change
  ///   notification, scope (session or work window), automatic reset on logout.
  /// </summary>
  IShellContext = interface
    ['{9E7F92D8-CC91-42AD-BB6C-05BBD4B556CC}']
    /// <summary>Returns the value. nil if none. A work-window-scope key needs <c>AWindowId</c>.</summary>
    function  Get(const AKey: TContextKey; AWindowId: Integer = 0): IValue;
    /// <summary>True if there is a value. The AWindowId rule is as for Get.</summary>
    function  Has(const AKey: TContextKey; AWindowId: Integer = 0): Boolean;
    /// <summary>Puts a value. Goes through the guards, and if it changed, notifies subscribers. nil is the same as
/// <c>Remove</c>.</summary>
    /// <remarks>Use <see cref="TryPut"/> if you need to know whether it was blocked.</remarks>
    procedure Put(const AKey: TContextKey; const AValue: IValue; AWindowId: Integer = 0);
    /// <summary>Removes the value. The same as giving Put nil.</summary>
    procedure Remove(const AKey: TContextKey; AWindowId: Integer = 0);
    /// <summary>
    ///   Subscribes to changes. If <c>AKeyName</c> is empty, all keys. Releasing the token (or <c>Cancel</c>)
    ///   unsubscribes: a screen keeps the token in a field and releases it when closing. To tie it to a form, use
    ///   <see cref="Watch"/>.
    /// </summary>
    function  Subscribe(const AKeyName: string; const AHandler: TContextChangeProc): ISubscription;
    /// <summary>Removes all values of one work window (when the window is closed). Notifies for each removed
/// key.</summary>
    procedure ClearWindow(AWindowId: Integer);
    /// <summary>Removes all values (logout, role switch). Does not go through guards, and notifies for each removed
/// key.</summary>
    procedure ClearAll;
    /// <summary>Names of keys that have a value now (<c>name@windowID</c> for work window scope).</summary>
    function  Keys: TArray<string>;

    /// <summary>
    ///   Like <see cref="Put"/>, but returns False if a guard blocks. If the value is the same, no notification and
    ///   True. Called from another thread, it is handed to the main thread and returns True (does not wait for the
    ///   result).
    /// </summary>
    function  TryPut(const AKey: TContextKey; const AValue: IValue; AWindowId: Integer = 0): Boolean;
    /// <summary>
    ///   Subscription tied to a form. Released automatically when <paramref name="AOwner"/> is freed (no need to keep a
    ///   token). By default, if there is a current value it is sent once right away (<c>OldValue = nil</c>).
    /// </summary>
    function  Watch(AOwner: TComponent; const AKeyName: string; const AHandler: TContextChangeProc;
      AOptions: TContextOptions = []): ISubscription;
    /// <summary>Attaches a check before changing (all keys if the key name is empty). Released automatically when the
/// owner is freed.</summary>
    procedure Guard(AOwner: TComponent; const AKeyName: string; const AFunc: TContextGuardFunc);
    /// <summary>Releases all Watch and Guard this owner attached.</summary>
    procedure Unwatch(AOwner: TComponent);
    /// <summary>Sends once, with the current value, the notifications of this owner deferred by <c>coWhenVisible</c>. Call
/// when the screen becomes visible.</summary>
    procedure Resume(AOwner: TComponent);
  end;

  /// <summary>Notification when a subscriber raised an exception (for logging). If empty, only debug output.</summary>
  TShellErrorProc = reference to procedure(const AWhere: string; const AError: Exception);

  /// <summary>Shared value store of the shell. Values are divided by key and window ID, and subscribers are notified when
/// a value changes.</summary>
  TShellContext = class(TInterfacedObject, IShellContext)
  strict private
    type
      TSlot = record
        Key: TContextKey;
        WindowId: Integer;
        Value: IValue;
      end;
      TSub = class
        Id: Int64;
        KeyName: string;
        Handler: TContextChangeProc;
        Active: Boolean;
        Owner: TComponent;
        Options: TContextOptions;
        Deferred: Boolean;
        Token: ISubscription;   // The hub holds the Watch tokens, so that they are not released even if the receiver lets go
      end;
      TGuard = record
        KeyName: string;
        Func: TContextGuardFunc;
        Owner: TComponent;
      end;
      TNotifier = class(TComponent)
      protected
        procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
      public
        Context: TShellContext;
      end;
    var
      FSlots: TDictionary<string, TSlot>;
      FSubs: TObjectList<TSub>;
      FGuards: TList<TGuard>;
      FNotifier: TNotifier;
      FNextSubId: Int64;
      FDepth: Integer;
      FOnError: TShellErrorProc;
    class var
      FCurrent: IShellContext;
    class function GetCurrent: IShellContext; static;
    class procedure SetCurrent(const AValue: IShellContext); static;
    class function SlotKey(const AKeyName: string; AWindowId: Integer): string; static;
    class function SameValue(const A, B: IValue): Boolean; static;
    procedure CheckThread;
    function  ResolveWindow(const AKey: TContextKey; AWindowId: Integer): Integer;
    procedure Fire(const AChange: TContextChange);
    procedure FireOne(ASub: TSub; const AChange: TContextChange);
    procedure RemoveSlot(const ASlotKey: string);
    function  Allowed(const AChange: TContextChange): Boolean;
    function  AddSub(const AKeyName: string; const AHandler: TContextChangeProc; AOwner: TComponent;
      AOptions: TContextOptions): TSub;
    procedure Replay(ASub: TSub);
    procedure OwnerFreed(AOwner: TComponent);
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>Cancels the subscription. During a notification it is only marked and cleaned up after the notification
/// ends.</summary>
    procedure CancelSub(AId: Int64);
    { IShellContext }
    /// <summary>Gets the value of a key. Returns nil if none.</summary>
    function  Get(const AKey: TContextKey; AWindowId: Integer = 0): IValue;
    /// <summary>Checks whether the key has a value.</summary>
    function  Has(const AKey: TContextKey; AWindowId: Integer = 0): Boolean;
    /// <summary>Puts a value in a key. Goes through the guards, and if AValue is nil it is the same as Remove.</summary>
    procedure Put(const AKey: TContextKey; const AValue: IValue; AWindowId: Integer = 0);
    /// <summary>Removes the value of a key. Goes through the guards, and notifies subscribers only if there was a
/// value.</summary>
    procedure Remove(const AKey: TContextKey; AWindowId: Integer = 0);
    /// <summary>Subscribes to changes of a key name. Releasing the returned subscription ends it, and an exception is
/// raised if AHandler is nil.</summary>
    function  Subscribe(const AKeyName: string; const AHandler: TContextChangeProc): ISubscription;
    /// <summary>Removes all values belonging to one window. Window ID 0 is not a target.</summary>
    procedure ClearWindow(AWindowId: Integer);
    /// <summary>Removes all values. Announces a change for each value.</summary>
    procedure ClearAll;
    /// <summary>Returns the key names held, sorted.</summary>
    function  Keys: TArray<string>;
    /// <summary>Puts the value, but False if a guard blocks.</summary>
    function  TryPut(const AKey: TContextKey; const AValue: IValue; AWindowId: Integer = 0): Boolean;
    /// <summary>Subscription tied to an owner.</summary>
    function  Watch(AOwner: TComponent; const AKeyName: string; const AHandler: TContextChangeProc;
      AOptions: TContextOptions = []): ISubscription;
    /// <summary>Check before changing.</summary>
    procedure Guard(AOwner: TComponent; const AKeyName: string; const AFunc: TContextGuardFunc);
    /// <summary>Releases the owner's Watch and Guard.</summary>
    procedure Unwatch(AOwner: TComponent);
    /// <summary>Sends deferred notifications.</summary>
    procedure Resume(AOwner: TComponent);
    /// <summary>Callback called when a subscriber raised an exception. If empty, only debug output.</summary>
    property OnError: TShellErrorProc read FOnError write FOnError;
    /// <summary>Values the whole app sees together (e.g. the current customer). If there is an app shell it is the
/// shell's; otherwise it is created on first read.</summary>
    class property Current: IShellContext read GetCurrent write SetCurrent;
  end;

  /// <summary>
  ///   Version that handles records: values are converted through JSON to flat <c>IValue</c> (nested fields as JSON
  ///   strings). The target is <c>TShellContext.Current</c>.
  /// </summary>
  /// <example>
  ///   <code>
  ///   const KPatient: TContextKey = (Name: 'patient'; Scope: csSession; Pii: True);
  ///   TContextStore.Put&lt;TPatient&gt;(KPatient, LPatient);
  ///   TContextStore.Watch&lt;TPatient&gt;(Self, KPatient,
  ///     procedure(const APatient: TPatient; AHasValue: Boolean) begin ... end);
  ///   </code>
  /// </example>
  TContextStore = record
  public
    /// <summary>Puts a record as the value. False if a guard blocks.</summary>
    class function Put<T>(const AKey: TContextKey; const AValue: T; AWindowId: Integer = 0): Boolean; static;
    /// <summary>The current value as a record. If none, False and <c>Default(T)</c>.</summary>
    class function TryGet<T>(const AKey: TContextKey; out AValue: T; AWindowId: Integer = 0): Boolean; static;
    /// <summary>Receives as a record, tied to an owner. If the value is removed, <c>AHasValue = False</c> and
/// <c>Default(T)</c>.</summary>
    class function Watch<T>(AOwner: TComponent; const AKey: TContextKey;
      const AProc: TProc<T, Boolean>; AOptions: TContextOptions = []): ISubscription; static;
    /// <summary>Record to flat value.</summary>
    class function ToValue<T>(const AValue: T): IValue; static;
    /// <summary>Flat value to record. If nil, <c>Default(T)</c>.</summary>
    class function FromValue<T>(const AValue: IValue): T; static;
  end;

/// <summary>JSON object to flat value (nested objects and arrays as JSON strings). An empty value if nil.</summary>
function ValueFromJson(const AObj: TJsonObject): IValue;
/// <summary>Value to JSON object. An empty object if nil. The caller frees it.</summary>
function ValueToJson(const AValue: IValue): TJsonObject;

var
  /// <summary>
  ///   Hook asking whether the owner is visible on screen now (<c>coWhenVisible</c>). The app shell's workspace
  ///   attaches it. If empty, always considered visible.
  /// </summary>
  ContextOwnerVisibleHook: TFunc<TComponent, Boolean>;

resourcestring
  SShellContextThread = 'AppShell: 컨텍스트는 메인 스레드에서만 다룬다';
  SShellContextWindowKey = 'AppShell: 작업 창 범위 키 %s 에는 창 ID 가 필요하다';
  SShellContextHandlerNil = 'AppShell: 구독 핸들러가 비었다';
  SShellContextDepth = 'AppShell: 컨텍스트 통지 깊이 %d 초과(%s) — 통지 안에서 서로 바꾸는 순환이 의심된다';
  SShellContextHandlerFailed = 'AppShell: 컨텍스트 %s 구독자 예외: %s: %s';
  SShellContextKeyEmpty = 'AppShell: 컨텍스트 키 이름이 비었다';

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.Lang;
{$ENDREGION}

const
  MAX_NOTIFY_DEPTH = 16;

type
  TContextSubscription = class(TInterfacedObject, ISubscription)
  strict private
    FContext: IShellContext;   // 컨텍스트를 살려 둔다 — 토큰이 더 오래 살아도 안전
    FImpl: TShellContext;
    FId: Int64;
    FActive: Boolean;
  public
    constructor Create(AImpl: TShellContext; AId: Int64; AKeepContext: Boolean);
    destructor Destroy; override;
    procedure Cancel;
    function  IsActive: Boolean;
  end;

function IsMainThread: Boolean;
begin
  Result := TThread.CurrentThread.ThreadID = MainThreadID;
end;

function ValueFromJson(const AObj: TJsonObject): IValue;
begin
  Result := TValueObject.Create;
  if AObj = nil then
  begin
    Exit;
  end;

  for var I := 0 to AObj.Count - 1 do
  begin
    var N := AObj.Names[I];
    case AObj.Types[N] of
      jdtInt, jdtLong:
        Result.L[N] := AObj.L[N];
      jdtBool:
        Result.B[N] := AObj.B[N];
      jdtFloat:
        Result.E[N] := AObj.F[N];
      jdtObject:
        Result.S[N] := AObj.O[N].ToJSON(True);   // 중첩은 JSON 문자열로 — IValue 는 평평하다
      jdtArray:
        Result.S[N] := AObj.A[N].ToJSON(True);
    else
      Result.S[N] := AObj.S[N];
    end;
  end;
end;

function ValueToJson(const AValue: IValue): TJsonObject;
begin
  if AValue = nil then
  begin
    Result := TJsonObject.Create;
  end
  else
  begin
    Result := AValue.ToJSON;
  end;
end;

{$REGION 'TContextKey'}
class function TContextKey.Create(const AName: string; AScope: TContextScope; APii: Boolean): TContextKey;
begin
  if AName.Trim = '' then
  begin
    raise EShellError.Create(SRes(@SShellContextKeyEmpty));
  end;

  Result.Name := AName;
  Result.Scope := AScope;
  Result.Pii := APii;
end;
{$ENDREGION}

{$REGION 'TContextSubscription'}
constructor TContextSubscription.Create(AImpl: TShellContext; AId: Int64; AKeepContext: Boolean);
begin
  inherited Create;
  FImpl := AImpl;
  // 주의: Watch 토큰은 컨텍스트가 쥐고 있다 — 거꾸로 컨텍스트를 쥐면 서로 붙잡아 영영 해제되지 않는다.
  if AKeepContext then
  begin
    FContext := AImpl;
  end;

  FId := AId;
  FActive := True;
end;

destructor TContextSubscription.Destroy;
begin
  Cancel;
  inherited;
end;

procedure TContextSubscription.Cancel;
begin
  if FActive then
  begin
    FActive := False;
    FImpl.CancelSub(FId);
  end;
end;

function TContextSubscription.IsActive: Boolean;
begin
  Result := FActive;
end;
{$ENDREGION}

{$REGION 'TShellContext.TNotifier'}
procedure TShellContext.TNotifier.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and Assigned(Context) then
  begin
    Context.OwnerFreed(AComponent);
  end;
end;
{$ENDREGION}

{$REGION 'TShellContext'}
class function TShellContext.GetCurrent: IShellContext;
begin
  if not Assigned(FCurrent) then
  begin
    FCurrent := TShellContext.Create;
  end;

  Result := FCurrent;
end;

class procedure TShellContext.SetCurrent(const AValue: IShellContext);
begin
  FCurrent := AValue;
end;

constructor TShellContext.Create;
begin
  inherited Create;
  FSlots := TDictionary<string, TSlot>.Create;
  FSubs := TObjectList<TSub>.Create(True);
  FGuards := TList<TGuard>.Create;
  FNotifier := TNotifier.Create(nil);
  FNotifier.Context := Self;
end;

destructor TShellContext.Destroy;
begin
  FNotifier.Context := nil;
  FNotifier.Free;
  // Watch 토큰은 컨텍스트를 쥐지 않으므로 여기서 함께 정리된다 — 먼저 끊어 Cancel 이 되부르지 않게.
  for var LSub in FSubs do
  begin
    LSub.Active := False;
    LSub.Token := nil;
  end;

  FGuards.Free;
  FSubs.Free;
  FSlots.Free;
  inherited;
end;

class function TShellContext.SlotKey(const AKeyName: string; AWindowId: Integer): string;
begin
  Result := AKeyName.ToLower;
  if AWindowId <> 0 then
  begin
    Result := Result + '@' + AWindowId.ToString;
  end;
end;

class function TShellContext.SameValue(const A, B: IValue): Boolean;
begin
  if (A = nil) or (B = nil) then
  begin
    Exit(A = B);
  end;

  var LA := A.ToJSON;
  var LB := B.ToJSON;
  try
    Result := LA.ToJSON(True) = LB.ToJSON(True);
  finally
    LB.Free;
    LA.Free;
  end;
end;

procedure TShellContext.CheckThread;
begin
  if not IsMainThread then
  begin
    raise EShellError.Create(SRes(@SShellContextThread));
  end;
end;

function TShellContext.ResolveWindow(const AKey: TContextKey; AWindowId: Integer): Integer;
begin
  case AKey.Scope of
    csSession:
      Result := 0;
  else
    if AWindowId <= 0 then
    begin
      raise EShellError.CreateFmt(SRes(@SShellContextWindowKey), [AKey.Name]);
    end;

    Result := AWindowId;
  end;
end;

function TShellContext.Get(const AKey: TContextKey; AWindowId: Integer): IValue;
var
  LSlot: TSlot;
begin
  CheckThread;
  if FSlots.TryGetValue(SlotKey(AKey.Name, ResolveWindow(AKey, AWindowId)), LSlot) then
  begin
    Result := LSlot.Value;
  end
  else
  begin
    Result := nil;
  end;
end;

function TShellContext.Has(const AKey: TContextKey; AWindowId: Integer): Boolean;
begin
  Result := Get(AKey, AWindowId) <> nil;
end;

procedure TShellContext.Put(const AKey: TContextKey; const AValue: IValue; AWindowId: Integer);
begin
  TryPut(AKey, AValue, AWindowId);
end;

procedure TShellContext.Remove(const AKey: TContextKey; AWindowId: Integer);
begin
  TryPut(AKey, nil, AWindowId);
end;

function TShellContext.Allowed(const AChange: TContextChange): Boolean;
begin
  var LKey := AChange.Key.ToLower;
  for var LGuard in FGuards.ToArray do
  begin
    if (LGuard.KeyName <> '') and (LGuard.KeyName <> LKey) then
    begin
      Continue;
    end;

    if not LGuard.Func(AChange) then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;

function TShellContext.TryPut(const AKey: TContextKey; const AValue: IValue; AWindowId: Integer): Boolean;
var
  LSlot: TSlot;
  LChange: TContextChange;
begin
  // 다른 스레드의 쓰기는 메인 스레드로 넘긴다(가드는 거기서 돈다 — 확인 창을 띄울 수 있게).
  if not IsMainThread then
  begin
    var LKey := AKey;
    var LValue := AValue;
    var LWindowId := AWindowId;
    var LSelf: IShellContext := Self;
    TThread.Queue(nil,
      procedure
      begin
        LSelf.TryPut(LKey, LValue, LWindowId);
      end);
    Exit(True);
  end;

  var LWin := ResolveWindow(AKey, AWindowId);
  var LSlotKey := SlotKey(AKey.Name, LWin);
  LChange.OldValue := nil;
  if FSlots.TryGetValue(LSlotKey, LSlot) then
  begin
    LChange.OldValue := LSlot.Value;
  end;

  // 같은 값이면 알리지 않는다 — 툴바를 다시 눌러도 화면이 다시 읽지 않게.
  if SameValue(LChange.OldValue, AValue) then
  begin
    Exit(True);
  end;

  LChange.Key := AKey.Name;
  LChange.Scope := AKey.Scope;
  LChange.WindowId := LWin;
  LChange.NewValue := AValue;
  LChange.Pii := AKey.Pii;
  if not Allowed(LChange) then
  begin
    Exit(False);
  end;

  if AValue = nil then
  begin
    FSlots.Remove(LSlotKey);
  end
  else
  begin
    LSlot.Key := AKey;
    LSlot.WindowId := LWin;
    LSlot.Value := AValue;
    FSlots.AddOrSetValue(LSlotKey, LSlot);
  end;

  Fire(LChange);
  Result := True;
end;

procedure TShellContext.RemoveSlot(const ASlotKey: string);
var
  LSlot: TSlot;
  LChange: TContextChange;
begin
  if not FSlots.TryGetValue(ASlotKey, LSlot) then
  begin
    Exit;
  end;

  FSlots.Remove(ASlotKey);
  LChange.Key := LSlot.Key.Name;
  LChange.Scope := LSlot.Key.Scope;
  LChange.WindowId := LSlot.WindowId;
  LChange.OldValue := LSlot.Value;
  LChange.NewValue := nil;
  LChange.Pii := LSlot.Key.Pii;
  Fire(LChange);
end;

procedure TShellContext.ClearWindow(AWindowId: Integer);
begin
  CheckThread;
  for var LPair in FSlots.ToArray do
  begin
    if (LPair.Value.WindowId = AWindowId) and (AWindowId <> 0) then
    begin
      RemoveSlot(LPair.Key);
    end;
  end;
end;

procedure TShellContext.ClearAll;
begin
  CheckThread;
  for var LPair in FSlots.ToArray do
  begin
    RemoveSlot(LPair.Key);
  end;
end;

function TShellContext.Keys: TArray<string>;
begin
  CheckThread;
  Result := FSlots.Keys.ToArray;
  TArray.Sort<string>(Result);
end;

function TShellContext.AddSub(const AKeyName: string; const AHandler: TContextChangeProc; AOwner: TComponent;
  AOptions: TContextOptions): TSub;
begin
  CheckThread;
  if not Assigned(AHandler) then
  begin
    raise EShellError.Create(SRes(@SShellContextHandlerNil));
  end;

  Result := TSub.Create;
  Inc(FNextSubId);
  Result.Id := FNextSubId;
  Result.KeyName := AKeyName.ToLower;
  Result.Handler := AHandler;
  Result.Active := True;
  Result.Owner := AOwner;
  Result.Options := AOptions;
  FSubs.Add(Result);
end;

function TShellContext.Subscribe(const AKeyName: string; const AHandler: TContextChangeProc): ISubscription;
begin
  var LSub := AddSub(AKeyName, AHandler, nil, [coNoReplay]);
  Result := TContextSubscription.Create(Self, LSub.Id, True);
end;

function TShellContext.Watch(AOwner: TComponent; const AKeyName: string; const AHandler: TContextChangeProc;
  AOptions: TContextOptions): ISubscription;
begin
  var LSub := AddSub(AKeyName, AHandler, AOwner, AOptions);
  Result := TContextSubscription.Create(Self, LSub.Id, False);
  LSub.Token := Result;
  if Assigned(AOwner) then
  begin
    AOwner.FreeNotification(FNotifier);
  end;

  if not (coNoReplay in AOptions) then
  begin
    Replay(LSub);
  end;
end;

procedure TShellContext.Replay(ASub: TSub);
begin
  // 나중에 연 화면도 지금 값을 곧바로 받는다 — 키가 맞는 값마다(작업 창 범위면 창마다) 한 번.
  for var LPair in FSlots.ToArray do
  begin
    var LSlot := LPair.Value;
    if (ASub.KeyName <> '') and (ASub.KeyName <> LSlot.Key.Name.ToLower) then
    begin
      Continue;
    end;

    var LChange: TContextChange;
    LChange.Key := LSlot.Key.Name;
    LChange.Scope := LSlot.Key.Scope;
    LChange.WindowId := LSlot.WindowId;
    LChange.OldValue := nil;
    LChange.NewValue := LSlot.Value;
    LChange.Pii := LSlot.Key.Pii;
    FireOne(ASub, LChange);
  end;
end;

procedure TShellContext.Guard(AOwner: TComponent; const AKeyName: string; const AFunc: TContextGuardFunc);
begin
  CheckThread;
  if not Assigned(AFunc) then
  begin
    raise EShellError.Create(SRes(@SShellContextHandlerNil));
  end;

  var LGuard: TGuard;
  LGuard.KeyName := AKeyName.ToLower;
  LGuard.Func := AFunc;
  LGuard.Owner := AOwner;
  FGuards.Add(LGuard);
  if Assigned(AOwner) then
  begin
    AOwner.FreeNotification(FNotifier);
  end;
end;

procedure TShellContext.Unwatch(AOwner: TComponent);
begin
  if not Assigned(AOwner) then
  begin
    Exit;
  end;

  for var I := FGuards.Count - 1 downto 0 do
  begin
    if FGuards[I].Owner = AOwner then
    begin
      FGuards.Delete(I);
    end;
  end;

  for var LSub in FSubs.ToArray do
  begin
    if LSub.Owner = AOwner then
    begin
      var LToken := LSub.Token;
      LSub.Token := nil;
      if Assigned(LToken) then
      begin
        LToken.Cancel;
      end
      else
      begin
        CancelSub(LSub.Id);
      end;
    end;
  end;
end;

procedure TShellContext.OwnerFreed(AOwner: TComponent);
begin
  Unwatch(AOwner);
end;

procedure TShellContext.Resume(AOwner: TComponent);
begin
  if not Assigned(AOwner) then
  begin
    Exit;
  end;

  for var LSub in FSubs.ToArray do
  begin
    if (LSub.Owner = AOwner) and LSub.Active and LSub.Deferred then
    begin
      LSub.Deferred := False;
      Replay(LSub);
    end;
  end;
end;

procedure TShellContext.CancelSub(AId: Int64);
begin
  for var I := FSubs.Count - 1 downto 0 do
  begin
    if FSubs[I].Id = AId then
    begin
      FSubs[I].Active := False;
      if FDepth = 0 then
      begin
        FSubs.Delete(I);   // 통지 중이면 표시만 하고, 끝난 뒤 정리한다
      end;

      Exit;
    end;
  end;
end;

procedure TShellContext.FireOne(ASub: TSub; const AChange: TContextChange);
begin
  if not ASub.Active then
  begin
    Exit;
  end;

  if Assigned(ASub.Owner) and (csDestroying in ASub.Owner.ComponentState) then
  begin
    Exit;
  end;

  // 가려진 화면은 미뤘다가 보일 때 마지막 값만 받는다.
  if (coWhenVisible in ASub.Options) and Assigned(ASub.Owner) and Assigned(ContextOwnerVisibleHook) and
    not ContextOwnerVisibleHook(ASub.Owner) then
  begin
    ASub.Deferred := True;
    Exit;
  end;

  try
    ASub.Handler(AChange);
  except
    on E: Exception do
    begin
      if Assigned(FOnError) then
      begin
        FOnError('context:' + AChange.Key, E);
      end
      else
      begin
        OutputDebugString(PChar(Format(SRes(@SShellContextHandlerFailed), [AChange.Key, E.ClassName, E.Message])));
      end;
    end;
  end;
end;

procedure TShellContext.Fire(const AChange: TContextChange);
begin
  if FDepth >= MAX_NOTIFY_DEPTH then
  begin
    raise EShellError.CreateFmt(SRes(@SShellContextDepth), [MAX_NOTIFY_DEPTH, AChange.Key]);
  end;

  { 스냅샷 — 통지 중 구독·해지가 일어나도 목록이 흔들리지 않게. 해지된 것은 호출 직전에 다시 본다. }
  var LSnapshot := FSubs.ToArray;
  var LKey := AChange.Key.ToLower;
  Inc(FDepth);
  try
    for var LSub in LSnapshot do
    begin
      if (LSub.KeyName <> '') and (LSub.KeyName <> LKey) then
      begin
        Continue;
      end;

      FireOne(LSub, AChange);
    end;
  finally
    Dec(FDepth);
  end;

  if FDepth = 0 then
  begin
    for var I := FSubs.Count - 1 downto 0 do
    begin
      if not FSubs[I].Active then
      begin
        FSubs.Delete(I);
      end;
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TContextStore'}
class function TContextStore.ToValue<T>(const AValue: T): IValue;
begin
  var LObj := TJsonMapper.ToJson<T>(AValue);
  try
    Result := ValueFromJson(LObj);
  finally
    LObj.Free;
  end;
end;

class function TContextStore.FromValue<T>(const AValue: IValue): T;
begin
  if AValue = nil then
  begin
    Exit(Default(T));
  end;

  var LObj := ValueToJson(AValue);
  try
    Result := TJsonMapper.FromJson<T>(LObj);
  finally
    LObj.Free;
  end;
end;

class function TContextStore.Put<T>(const AKey: TContextKey; const AValue: T; AWindowId: Integer): Boolean;
begin
  Result := TShellContext.Current.TryPut(AKey, ToValue<T>(AValue), AWindowId);
end;

class function TContextStore.TryGet<T>(const AKey: TContextKey; out AValue: T; AWindowId: Integer): Boolean;
begin
  var LValue := TShellContext.Current.Get(AKey, AWindowId);
  Result := LValue <> nil;
  AValue := FromValue<T>(LValue);
end;

class function TContextStore.Watch<T>(AOwner: TComponent; const AKey: TContextKey; const AProc: TProc<T, Boolean>;
  AOptions: TContextOptions): ISubscription;
begin
  var LProc: TProc<T, Boolean> := AProc;
  Result := TShellContext.Current.Watch(AOwner, AKey.Name,
    procedure(const AChange: TContextChange)
    begin
      LProc(TContextStore.FromValue<T>(AChange.NewValue), AChange.NewValue <> nil);
    end, AOptions);
end;
{$ENDREGION}

var
  ContextResStrings: array[0..5] of TResStringItem;

initialization
  ContextResStrings[0].Res := @SShellContextThread; ContextResStrings[0].Name := 'SShellContextThread';
  ContextResStrings[1].Res := @SShellContextWindowKey; ContextResStrings[1].Name := 'SShellContextWindowKey';
  ContextResStrings[2].Res := @SShellContextHandlerNil; ContextResStrings[2].Name := 'SShellContextHandlerNil';
  ContextResStrings[3].Res := @SShellContextDepth; ContextResStrings[3].Name := 'SShellContextDepth';
  ContextResStrings[4].Res := @SShellContextHandlerFailed; ContextResStrings[4].Name := 'SShellContextHandlerFailed';
  ContextResStrings[5].Res := @SShellContextKeyEmpty; ContextResStrings[5].Name := 'SShellContextKeyEmpty';
  RegisterLangStrings('AppShell.Context', ContextResStrings);

finalization
  UnregisterLangStrings(ContextResStrings);

end.
