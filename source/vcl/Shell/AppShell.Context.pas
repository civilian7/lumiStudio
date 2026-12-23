/// <summary>
///   공유 컨텍스트 — 앱 전체가 함께 보는 「현재 값」(환자·내원·부서 등). 한 곳에서 바꾸면 구독한 화면이
///   따라간다. 접근은 <c>TShellContext.Current</c>(앱 셸이 있으면 셸의 것과 같은 인스턴스).
/// </summary>
/// <remarks>
///   <para><c>AppShell.EventBus</c> 는 일회성 사건, <c>ContextRegistry</c> 는 서비스(인터페이스) 조회다.
///   이 유닛은 <b>값</b>을 들고 있다가 바뀜을 알린다.</para>
///   <para>값은 평평한 <c>IValue</c> 다 — 웹 화면·자동화·BPL 이 같은 값을 주고받는다. 레코드로 다루려면
///   <see cref="TContextStore"/> 의 타입 판을 쓴다(JSON 을 거쳐 옮긴다).</para>
///   <para>주의: 읽기·구독은 <b>메인 스레드</b>에서 한다. 쓰기(Put·Remove)는 다른 스레드에서 해도 되고,
///   그때는 메인 스레드로 넘겨 처리한다.</para>
/// </remarks>
unit AppShell.Context;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Json,    // 주의: System.Value 앞 — System.Json 의 열거값 iscValue 가 IValue 를 가리지 않게(뒤에 온 유닛이 이긴다)
  System.Value,
  AppShell.EventBus,
  System.JsonMapper;
{$ENDREGION}

type
  /// <summary>셸 계약 위반(없는 화면 인스턴스, 선언되지 않은 명령, 권한 없음, 잘못된 범위 등).</summary>
  EShellError = class(Exception);

  /// <summary>컨텍스트 값의 범위.</summary>
  TContextScope = (
    /// <summary>로그인 세션 전체. 로그아웃·역할 전환 때 비워진다.</summary>
    csSession,
    /// <summary>작업 창 하나(다중 작업 창). 창이 닫히거나 로그아웃 때 비워진다.</summary>
    csWindow);

  /// <summary>
  ///   컨텍스트 키 선언. 키 이름·범위·개인정보 여부를 <b>프로젝트가</b> 정의한다
  ///   (component 는 환자·내원 같은 도메인 개념을 모른다).
  /// </summary>
  TContextKey = record
    Name: string;
    Scope: TContextScope;
    /// <summary>개인정보(환자 식별 등). 로그·감사·AI 도구로 내보낼 때 가린다.</summary>
    Pii: Boolean;
    class function Create(const AName: string; AScope: TContextScope = csSession;
      APii: Boolean = False): TContextKey; static;
  end;

  /// <summary>컨텍스트 변경 통지 내용.</summary>
  TContextChange = record
    Key: string;
    Scope: TContextScope;
    /// <summary>작업 창 범위면 그 창 ID, 세션 범위면 0.</summary>
    WindowId: Integer;
    OldValue: IValue;
    /// <summary>지워졌으면 nil.</summary>
    NewValue: IValue;
    Pii: Boolean;
  end;

  TContextChangeProc = reference to procedure(const AChange: TContextChange);

  /// <summary>바꾸기 전 확인. False 면 바꾸지 않는다(저장하지 않은 화면이 환자 전환을 막을 때).</summary>
  TContextGuardFunc = reference to function(const AChange: TContextChange): Boolean;

  /// <summary><see cref="IShellContext.Watch"/> 옵션.</summary>
  TContextOption = (
    /// <summary>구독할 때 지금 값을 보내지 않는다.</summary>
    coNoReplay,
    /// <summary>
    ///   주인이 안 보이면 미뤘다가 보일 때(<see cref="IShellContext.Resume"/>) 마지막 값만 한 번 보낸다 —
    ///   탭 뒤에 가려진 화면 열 개가 한꺼번에 다시 읽지 않게.
    /// </summary>
    coWhenVisible);
  TContextOptions = set of TContextOption;

  /// <summary>
  ///   셸이 들고 있는 공유 상태(환자·내원·부서 등). 형식이 있는 값(<c>IValue</c>), 변경 통지,
  ///   범위(세션·작업 창), 로그아웃 때 자동 초기화.
  /// </summary>
  IShellContext = interface
    ['{9E7F92D8-CC91-42AD-BB6C-05BBD4B556CC}']
    /// <summary>값을 돌려준다. 없으면 nil. 작업 창 범위 키면 <c>AWindowId</c> 가 필요하다.</summary>
    function  Get(const AKey: TContextKey; AWindowId: Integer = 0): IValue;
    /// <summary>값이 있으면 True. AWindowId 규칙은 Get 과 같다.</summary>
    function  Has(const AKey: TContextKey; AWindowId: Integer = 0): Boolean;
    /// <summary>값을 둔다. 가드를 거치고, 바뀌었으면 구독자에게 알린다. nil 이면 <c>Remove</c> 와 같다.</summary>
    /// <remarks>막혔는지 알아야 하면 <see cref="TryPut"/>.</remarks>
    procedure Put(const AKey: TContextKey; const AValue: IValue; AWindowId: Integer = 0);
    /// <summary>값을 지운다. Put 에 nil 을 준 것과 같다.</summary>
    procedure Remove(const AKey: TContextKey; AWindowId: Integer = 0);
    /// <summary>
    ///   변경 구독. <c>AKeyName</c> 이 비면 모든 키. 토큰을 놓으면(또는 <c>Cancel</c>) 해지된다 —
    ///   화면은 토큰을 필드로 들고 있다가 닫힐 때 놓는다. 폼에 묶으려면 <see cref="Watch"/>.
    /// </summary>
    function  Subscribe(const AKeyName: string; const AHandler: TContextChangeProc): ISubscription;
    /// <summary>작업 창 하나의 값을 모두 지운다(그 창이 닫힐 때). 지운 키마다 통지한다.</summary>
    procedure ClearWindow(AWindowId: Integer);
    /// <summary>모든 값을 지운다(로그아웃·역할 전환). 가드를 거치지 않고, 지운 키마다 통지한다.</summary>
    procedure ClearAll;
    /// <summary>지금 값이 있는 키 이름(작업 창 범위는 <c>이름@창ID</c>).</summary>
    function  Keys: TArray<string>;

    /// <summary>
    ///   <see cref="Put"/> 과 같되 가드가 막으면 False 를 돌려준다. 값이 같으면 알리지 않고 True.
    ///   다른 스레드에서 부르면 메인 스레드로 넘기고 True(결과를 기다리지 않는다).
    /// </summary>
    function  TryPut(const AKey: TContextKey; const AValue: IValue; AWindowId: Integer = 0): Boolean;
    /// <summary>
    ///   폼에 묶인 구독. <paramref name="AOwner"/> 가 해제되면 저절로 풀린다(토큰을 들고 있지 않아도 된다).
    ///   기본은 지금 값이 있으면 곧바로 한 번 보낸다(<c>OldValue = nil</c>).
    /// </summary>
    function  Watch(AOwner: TComponent; const AKeyName: string; const AHandler: TContextChangeProc;
      AOptions: TContextOptions = []): ISubscription;
    /// <summary>바꾸기 전 확인을 건다(키 이름이 비면 모든 키). 주인이 해제되면 저절로 풀린다.</summary>
    procedure Guard(AOwner: TComponent; const AKeyName: string; const AFunc: TContextGuardFunc);
    /// <summary>이 주인이 건 Watch·Guard 를 모두 푼다.</summary>
    procedure Unwatch(AOwner: TComponent);
    /// <summary><c>coWhenVisible</c> 로 미뤄 둔 이 주인의 알림을 지금 값으로 한 번 보낸다. 화면이 보일 때 부른다.</summary>
    procedure Resume(AOwner: TComponent);
  end;

  /// <summary>구독자가 예외를 냈을 때 알림(로그용). 비어 있으면 디버그 출력만.</summary>
  TShellErrorProc = reference to procedure(const AWhere: string; const AError: Exception);

  /// <summary>셸 공용 값 저장소. 키와 창 ID 로 값을 나눠 두고, 값이 바뀌면 구독자에게 알린다.</summary>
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
        Token: ISubscription;   // Watch 는 허브가 토큰을 쥔다 — 받은 쪽이 놓아도 풀리지 않게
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
    /// <summary>구독을 취소한다. 알림 중이면 표시만 해 두고 알림이 끝난 뒤 정리한다.</summary>
    procedure CancelSub(AId: Int64);
    { IShellContext }
    /// <summary>키의 값을 얻는다. 없으면 nil 을 돌려준다.</summary>
    function  Get(const AKey: TContextKey; AWindowId: Integer = 0): IValue;
    /// <summary>키의 값이 있는지 확인한다.</summary>
    function  Has(const AKey: TContextKey; AWindowId: Integer = 0): Boolean;
    /// <summary>키에 값을 넣는다. 가드를 거치고, AValue 가 nil 이면 Remove 와 같다.</summary>
    procedure Put(const AKey: TContextKey; const AValue: IValue; AWindowId: Integer = 0);
    /// <summary>키의 값을 지운다. 가드를 거치고, 값이 있었을 때만 구독자에게 알린다.</summary>
    procedure Remove(const AKey: TContextKey; AWindowId: Integer = 0);
    /// <summary>키 이름의 변경을 구독한다. 반환된 구독을 해제하면 구독이 끝나며, AHandler 가 nil 이면 예외를 낸다.</summary>
    function  Subscribe(const AKeyName: string; const AHandler: TContextChangeProc): ISubscription;
    /// <summary>창 하나에 속한 값을 모두 지운다. 창 ID 0 은 대상이 아니다.</summary>
    procedure ClearWindow(AWindowId: Integer);
    /// <summary>모든 값을 지운다. 값마다 변경을 알린다.</summary>
    procedure ClearAll;
    /// <summary>보관 중인 키 이름을 정렬해 돌려준다.</summary>
    function  Keys: TArray<string>;
    /// <summary>값을 넣되 가드가 막으면 False.</summary>
    function  TryPut(const AKey: TContextKey; const AValue: IValue; AWindowId: Integer = 0): Boolean;
    /// <summary>주인에 묶인 구독.</summary>
    function  Watch(AOwner: TComponent; const AKeyName: string; const AHandler: TContextChangeProc;
      AOptions: TContextOptions = []): ISubscription;
    /// <summary>바꾸기 전 확인.</summary>
    procedure Guard(AOwner: TComponent; const AKeyName: string; const AFunc: TContextGuardFunc);
    /// <summary>주인의 Watch·Guard 해제.</summary>
    procedure Unwatch(AOwner: TComponent);
    /// <summary>미뤄 둔 알림 보내기.</summary>
    procedure Resume(AOwner: TComponent);
    /// <summary>구독자가 예외를 냈을 때 불리는 콜백. 비어 있으면 디버그 출력만 한다.</summary>
    property OnError: TShellErrorProc read FOnError write FOnError;
    /// <summary>앱 전체가 함께 보는 값(예: 지금 거래처). 앱 셸이 있으면 셸의 것이고, 없으면 처음 읽을 때 만든다.</summary>
    class property Current: IShellContext read GetCurrent write SetCurrent;
  end;

  /// <summary>
  ///   레코드로 다루는 판 — 값은 JSON 을 거쳐 평평한 <c>IValue</c> 로 옮긴다(중첩 필드는 JSON 문자열).
  ///   대상은 <c>TShellContext.Current</c>.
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
    /// <summary>레코드를 값으로 둔다. 가드가 막으면 False.</summary>
    class function Put<T>(const AKey: TContextKey; const AValue: T; AWindowId: Integer = 0): Boolean; static;
    /// <summary>지금 값을 레코드로. 없으면 False 와 <c>Default(T)</c>.</summary>
    class function TryGet<T>(const AKey: TContextKey; out AValue: T; AWindowId: Integer = 0): Boolean; static;
    /// <summary>주인에 묶어 레코드로 받는다. 값이 지워지면 <c>AHasValue = False</c> 와 <c>Default(T)</c>.</summary>
    class function Watch<T>(AOwner: TComponent; const AKey: TContextKey;
      const AProc: TProc<T, Boolean>; AOptions: TContextOptions = []): ISubscription; static;
    /// <summary>레코드를 평평한 값으로.</summary>
    class function ToValue<T>(const AValue: T): IValue; static;
    /// <summary>평평한 값을 레코드로. nil 이면 <c>Default(T)</c>.</summary>
    class function FromValue<T>(const AValue: IValue): T; static;
  end;

/// <summary>JSON 객체를 평평한 값으로(중첩 객체·배열은 JSON 문자열로). nil 이면 빈 값.</summary>
function ValueFromJson(const AObj: TJsonObject): IValue;
/// <summary>값을 JSON 객체로. nil 이면 빈 객체. 호출자가 해제한다.</summary>
function ValueToJson(const AValue: IValue): TJsonObject;

var
  /// <summary>
  ///   주인이 지금 화면에 보이는지 묻는 훅(<c>coWhenVisible</c>). 앱 셸의 워크스페이스가 건다. 비면 늘 보인다고 본다.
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
