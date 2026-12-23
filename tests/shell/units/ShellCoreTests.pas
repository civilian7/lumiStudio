unit ShellCoreTests;

// 셸 코어(AppShell.Core) 픽스처 — UI 없이 가짜 메인 UI·화면 생성기로 계약을 잰다.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Classes,
  System.Generics.Collections,
  System.Value,
  fpcunit,
  testregistry,
  ShellAssert,
  AppShell.EventBus,
  AppShell.Context,
  AppShell.Intf,
  AppShell.Core;
{$ENDREGION}

type
  /// <summary>타입 판 시험용 — RTTI 정규 이름이 있게 interface 절에 둔다.</summary>
  TTestPatient = record
    Id: string;
    Name: string;
  end;

  TAppShellTests = class(TTestCase)
  private
    FShell: TAppShell;
    FShellIntf: IAppShell;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    // 컨텍스트
    procedure Context_PutGet_NotifiesSubscriber;
    procedure Context_SameKeyFilter_OnlyMatchingNotified;
    procedure Context_TokenReleased_NoMoreNotifications;
    procedure Context_WindowScope_RequiresWindowAndIsolates;
    procedure Context_SubscriberRaises_OthersStillNotified;
    procedure Context_NotifyCycle_StopsWithError;
    procedure Context_FromWorkerThread_PutQueuedGetRaises;
    procedure Context_Global_IsShellContext;
    procedure Context_SamePut_NotNotified;
    procedure Context_Watch_ReplaysAndEndsWithOwner;
    procedure Context_Guard_BlocksPut;
    procedure Context_Watch_WhenVisible_DefersUntilResume;
    procedure Context_Typed_PutWatch;
    // 화면 인스턴스·요청(L-6·L-7)
    procedure OpenScreen_SameScreenTwice_DistinctInstances;
    procedure Request_AddressesExactInstance;
    procedure Request_UndeclaredCommand_Raises;
    procedure Request_ClosedInstance_Raises;
    procedure OpenScreen_Unauthorized_Raises;
    procedure CloseScreen_CanCloseFalse_StaysOpen;
    procedure ScreenClosedByUser_InstanceForgotten;
    // 작업 창·로그아웃
    procedure CloseWindow_ClosesItsScreensAndWindowContext;
    procedure Logout_ClosesAllAndClearsContext;
    procedure Logout_ScreenRefuses_NothingCleared;
    procedure Logout_AsksEachScreenOnce;
    procedure CloseWindow_AsksEachScreenOnce;

    procedure Fit_VisibleOnSecondMonitor_KeptAndClamped;
    procedure Fit_MonitorGone_MovedToPrimaryCenter;
    procedure MoveScreen_TransfersSameInstanceToTargetWindow;
    procedure MoveScreen_HostWithoutTransfer_Raises;
    procedure MoveScreen_UnknownWindow_Raises;
    procedure Layout_SaveRestore_RoundTripWithFitAndDeniedScreen;
  end;

implementation

type
  TFakeHost = class(TInterfacedObject, IScreenHost)
  public
    Win: Integer;
    Caption: string;
    Closed: Boolean;
    function  WindowId: Integer;
    procedure SetCaption(const ACaption: string);
    procedure Activate;
    procedure Close;
  end;

  TFakeMovableHost = class(TFakeHost, IScreenHostTransfer)
  public
    TransferredTo: IScreenHost;
    procedure TransferTo(const ATarget: IScreenHost);
  end;

  TFakeView = class(TInterfacedObject, IAppShellView, IAppShellViewLayout)
  public
    Movable: Boolean;
    Placements: TDictionary<Integer, TShellWindowPlacement>;
    Areas: TArray<TRect>;
    function  GetPlacement(AWindowId: Integer): TShellWindowPlacement;
    procedure SetPlacement(AWindowId: Integer; const APlacement: TShellWindowPlacement);
    function  MonitorWorkAreas: TArray<TRect>;
  public
    NextWin: Integer;
    Windows: TList<Integer>;
    Hosts: TList<TFakeHost>;
    LastNotice: string;
    constructor Create;
    destructor Destroy; override;
    function  CreateWindow: Integer;
    procedure CloseWindow(AWindowId: Integer);
    function  CreateScreenHost(AWindowId: Integer; const AScreenId: string): IScreenHost;
    procedure ShowNotification(const AText: string; AKind: TNotifyKind);
    procedure SetStatusText(AWindowId: Integer; const AText: string);
  end;

  TFakeScreen = class(TInterfacedObject, IShellScreen)
  public
    Name: string;
    AllowClose: Boolean;
    AskCount: Integer;
    function  DeclaredCommands: TArray<string>;
    procedure HandleCommand(const ACommand: string; const ARequest, AResponse: IValue);
    function  CanClose: Boolean;
    procedure ScreenAttached(const AShell: IAppShell; AInstanceId: Integer);
  public
    AttachedId: Integer;
  end;

  TFakeFactory = class(TInterfacedObject, IScreenFactory)
  public
    Created: TList<TFakeScreen>;
    constructor Create;
    destructor Destroy; override;
    function  CreateScreen(const AScreenId: string; const AHost: IScreenHost;
      const AParams: IValue): IShellScreen;
  end;

var
  GView: TFakeView;
  GFactory: TFakeFactory;

{ TFakeHost }
function TFakeHost.WindowId: Integer; begin Result := Win; end;
procedure TFakeHost.SetCaption(const ACaption: string); begin Caption := ACaption; end;
procedure TFakeHost.Activate; begin end;
procedure TFakeHost.Close; begin Closed := True; end;

procedure TFakeMovableHost.TransferTo(const ATarget: IScreenHost);
begin
  TransferredTo := ATarget;
  Close;
end;

function TFakeView.GetPlacement(AWindowId: Integer): TShellWindowPlacement;
begin
  if not Placements.TryGetValue(AWindowId, Result) then
    Result := TShellWindowPlacement.Make(0, 0, 800, 600);
end;

procedure TFakeView.SetPlacement(AWindowId: Integer; const APlacement: TShellWindowPlacement);
begin
  Placements.AddOrSetValue(AWindowId, APlacement);
end;

function TFakeView.MonitorWorkAreas: TArray<TRect>;
begin
  Result := Areas;
end;

{ TFakeView }
constructor TFakeView.Create;
begin
  inherited;
  Windows := TList<Integer>.Create;
  Hosts := TList<TFakeHost>.Create;
  Placements := TDictionary<Integer, TShellWindowPlacement>.Create;
  Areas := [TRect.Create(0, 0, 1920, 1040)];
end;

destructor TFakeView.Destroy;
begin
  Placements.Free;
  Hosts.Free;
  Windows.Free;
  inherited;
end;

function TFakeView.CreateWindow: Integer;
begin
  Inc(NextWin);
  Windows.Add(NextWin);
  Result := NextWin;
end;

procedure TFakeView.CloseWindow(AWindowId: Integer);
begin
  Windows.Remove(AWindowId);
end;

function TFakeView.CreateScreenHost(AWindowId: Integer; const AScreenId: string): IScreenHost;
begin
  var H: TFakeHost;
  if Movable then
    H := TFakeMovableHost.Create
  else
    H := TFakeHost.Create;
  H.Win := AWindowId;
  Hosts.Add(H);
  Result := H;
end;

procedure TFakeView.ShowNotification(const AText: string; AKind: TNotifyKind);
begin
  LastNotice := AText;
end;

procedure TFakeView.SetStatusText(AWindowId: Integer; const AText: string);
begin
end;

{ TFakeScreen }
function TFakeScreen.DeclaredCommands: TArray<string>;
begin
  Result := ['GetSelection', 'Refresh'];
end;

procedure TFakeScreen.HandleCommand(const ACommand: string; const ARequest, AResponse: IValue);
begin
  AResponse.S['from'] := Name;
  AResponse.S['cmd'] := ACommand;
end;

function TFakeScreen.CanClose: Boolean;
begin
  Inc(AskCount);
  Result := AllowClose;
end;

procedure TFakeScreen.ScreenAttached(const AShell: IAppShell; AInstanceId: Integer);
begin
  AttachedId := AInstanceId;   // 셸을 붙들지 않는다 — 시험에서 셸 수명을 바꾸지 않게
end;

{ TFakeFactory }
constructor TFakeFactory.Create;
begin
  inherited;
  Created := TList<TFakeScreen>.Create;
end;

destructor TFakeFactory.Destroy;
begin
  Created.Free;
  inherited;
end;

function TFakeFactory.CreateScreen(const AScreenId: string; const AHost: IScreenHost;
  const AParams: IValue): IShellScreen;
begin
  var S := TFakeScreen.Create;
  S.Name := AScreenId + '#' + (Created.Count + 1).ToString;
  S.AllowClose := True;
  Created.Add(S);
  Result := S;
end;

const
  KPatient: TContextKey = (Name: 'patient'; Scope: csSession; Pii: True);
  KDept: TContextKey = (Name: 'dept'; Scope: csSession; Pii: False);
  KSelection: TContextKey = (Name: 'selection'; Scope: csWindow; Pii: False);

function V(const S: string): IValue;
begin
  Result := TValueObject.Create;
  Result.S['v'] := S;
end;

{ TAppShellTests }

procedure TAppShellTests.SetUp;
begin
  GView := TFakeView.Create;
  GFactory := TFakeFactory.Create;
  FShell := TAppShell.Create(GView, GFactory);
  FShellIntf := FShell;
end;

procedure TAppShellTests.TearDown;
begin
  FShellIntf := nil;  // 셸 해제 → view·factory 참조도 놓인다
  FShell := nil;
end;

procedure TAppShellTests.Context_PutGet_NotifiesSubscriber;
var
  LChange: TContextChange;
  LCount: Integer;
begin
  LCount := 0;
  var Tok := FShell.Context.Subscribe('',
    procedure(const C: TContextChange)
    begin
      Inc(LCount);
      LChange := C;
    end);
  FShell.Context.Put(KPatient, V('P001'));
  Assert.AreEqual('P001', FShell.Context.Get(KPatient).S['v']);
  Assert.AreEqual(1, LCount);
  Assert.AreEqual('patient', LChange.Key);
  Assert.IsTrue(LChange.Pii, 'PII 표시가 통지에 실려야 한다');
  Assert.IsNull(LChange.OldValue);
end;

procedure TAppShellTests.Context_SameKeyFilter_OnlyMatchingNotified;
var
  LCount: Integer;
begin
  LCount := 0;
  var Tok := FShell.Context.Subscribe('PATIENT',
    procedure(const C: TContextChange) begin Inc(LCount); end);
  FShell.Context.Put(KDept, V('IM'));
  FShell.Context.Put(KPatient, V('P001'));
  Assert.AreEqual(1, LCount, '키 이름은 대소문자 무시로 거른다');
end;

procedure TAppShellTests.Context_TokenReleased_NoMoreNotifications;
var
  LCount: Integer;
begin
  LCount := 0;
  var Tok := FShell.Context.Subscribe('',
    procedure(const C: TContextChange) begin Inc(LCount); end);
  FShell.Context.Put(KDept, V('IM'));
  Tok := nil;  // 화면이 닫히며 토큰을 놓는다
  FShell.Context.Put(KDept, V('GS'));
  Assert.AreEqual(1, LCount);
end;

procedure TAppShellTests.Context_WindowScope_RequiresWindowAndIsolates;
begin
  Assert.WillRaise(procedure begin FShell.Context.Put(KSelection, V('x')); end, EShellError);
  var W2 := FShell.OpenWindow;
  var W1 := FShell.WindowIds[0];
  FShell.Context.Put(KSelection, V('a'), W1);
  FShell.Context.Put(KSelection, V('b'), W2);
  Assert.AreEqual('a', FShell.Context.Get(KSelection, W1).S['v']);
  Assert.AreEqual('b', FShell.Context.Get(KSelection, W2).S['v']);
end;

procedure TAppShellTests.Context_SubscriberRaises_OthersStillNotified;
var
  LCount, LErrors: Integer;
begin
  LCount := 0;
  LErrors := 0;
  FShell.ContextImpl.OnError := procedure(const W: string; const E: Exception) begin Inc(LErrors); end;
  var T1 := FShell.Context.Subscribe('', procedure(const C: TContextChange) begin raise Exception.Create('boom'); end);
  var T2 := FShell.Context.Subscribe('', procedure(const C: TContextChange) begin Inc(LCount); end);
  FShell.Context.Put(KDept, V('IM'));
  Assert.AreEqual(1, LCount);
  Assert.AreEqual(1, LErrors);
end;

procedure TAppShellTests.Context_NotifyCycle_StopsWithError;
var
  LErrors: Integer;
  LCtx: IShellContext;
begin
  LErrors := 0;
  LCtx := FShell.Context;
  FShell.ContextImpl.OnError := procedure(const W: string; const E: Exception) begin Inc(LErrors); end;
  var N := 0;
  var T := LCtx.Subscribe('dept',
    procedure(const C: TContextChange)
    begin
      Inc(N);
      LCtx.Put(KDept, V(N.ToString)); // 통지 안에서 같은 키를 다시 바꾼다 — 순환
    end);
  LCtx.Put(KDept, V('start'));
  Assert.IsTrue(N <= 17, '깊이 한도에서 멈춰야 한다');
  Assert.IsTrue(LErrors >= 1, '순환은 오류로 알려야 한다');
end;

procedure TAppShellTests.Context_FromWorkerThread_PutQueuedGetRaises;
var
  LRaised: Boolean;
  LCtx: IShellContext;
begin
  LRaised := False;
  LCtx := FShell.Context;
  var T := TThread.CreateAnonymousThread(
    procedure
    begin
      LCtx.Put(KDept, V('IM'));   // 쓰기는 메인 스레드로 넘긴다
      try
        LCtx.Get(KDept);           // 읽기는 메인 스레드에서만
      except
        on EShellError do LRaised := True;
      end;
    end);
  T.FreeOnTerminate := False;
  T.Start;
  T.WaitFor;
  T.Free;
  CheckSynchronize;
  Assert.IsTrue(LRaised, '다른 스레드의 읽기는 막는다');
  Assert.AreEqual('IM', LCtx.Get(KDept).S['v'], '다른 스레드의 쓰기는 메인 스레드에서 반영된다');
end;

procedure TAppShellTests.Context_Global_IsShellContext;
begin
  Assert.IsTrue(TShellContext.Current = FShell.Context, '셸이 서면 TShellContext.Current 가 셸의 것이다');
end;

procedure TAppShellTests.Context_SamePut_NotNotified;
begin
  var N := 0;
  var T := FShell.Context.Subscribe('dept',
    procedure(const C: TContextChange)
    begin
      Inc(N);
    end);
  FShell.Context.Put(KDept, V('IM'));
  FShell.Context.Put(KDept, V('IM'));
  Assert.AreEqual(1, N, '같은 값은 다시 알리지 않는다');
end;

procedure TAppShellTests.Context_Watch_ReplaysAndEndsWithOwner;
begin
  FShell.Context.Put(KDept, V('IM'));
  var LOwner := TComponent.Create(nil);
  var LSeen := '';
  FShell.Context.Watch(LOwner, 'dept',
    procedure(const C: TContextChange)
    begin
      if C.NewValue <> nil then
        LSeen := LSeen + C.NewValue.S['v'] + ';';
    end);
  Assert.AreEqual('IM;', LSeen, '나중에 구독해도 지금 값을 받는다(토큰을 들고 있지 않아도)');
  FShell.Context.Put(KDept, V('OS'));
  Assert.AreEqual('IM;OS;', LSeen);
  LOwner.Free;
  FShell.Context.Put(KDept, V('GS'));
  Assert.AreEqual('IM;OS;', LSeen, '주인이 해제되면 저절로 풀린다');
end;

procedure TAppShellTests.Context_Guard_BlocksPut;
begin
  FShell.Context.Put(KPatient, V('P1'));
  var LOwner := TComponent.Create(nil);
  try
    var LAsked := '';
    FShell.Context.Guard(LOwner, 'patient',
      function(const C: TContextChange): Boolean
      begin
        LAsked := C.NewValue.S['v'];
        Result := False;   // 저장하지 않은 화면
      end);
    Assert.IsFalse(FShell.Context.TryPut(KPatient, V('P2')), '가드가 막는다');
    Assert.AreEqual('P2', LAsked, '가드는 바뀔 값을 본다');
    Assert.AreEqual('P1', FShell.Context.Get(KPatient).S['v'], '값은 그대로');
    FShell.Context.ClearAll;
    Assert.IsFalse(FShell.Context.Has(KPatient), '로그아웃 비우기는 가드를 거치지 않는다');
  finally
    LOwner.Free;
  end;

  Assert.IsTrue(FShell.Context.TryPut(KPatient, V('P3')), '주인이 해제되면 가드도 풀린다');
end;

procedure TAppShellTests.Context_Watch_WhenVisible_DefersUntilResume;
begin
  var LVisible := False;
  var LSaved: TFunc<TComponent, Boolean> := ContextOwnerVisibleHook;
  ContextOwnerVisibleHook :=
    function(AOwner: TComponent): Boolean
    begin
      Result := LVisible;
    end;
  var LOwner := TComponent.Create(nil);
  try
    var LSeen := '';
    FShell.Context.Watch(LOwner, 'dept',
      procedure(const C: TContextChange)
      begin
        LSeen := LSeen + C.NewValue.S['v'] + ';';
      end, [coWhenVisible]);
    FShell.Context.Put(KDept, V('IM'));
    FShell.Context.Put(KDept, V('OS'));
    Assert.AreEqual('', LSeen, '가려져 있으면 미룬다');
    LVisible := True;
    FShell.Context.Resume(LOwner);
    Assert.AreEqual('OS;', LSeen, '보이면 마지막 값만 한 번');
    FShell.Context.Resume(LOwner);
    Assert.AreEqual('OS;', LSeen, '미룬 것이 없으면 보내지 않는다');
  finally
    LOwner.Free;
    ContextOwnerVisibleHook := LSaved;
  end;
end;

procedure TAppShellTests.Context_Typed_PutWatch;
begin
  var LOwner := TComponent.Create(nil);
  try
    var LGot := '';
    var LHas := True;
    TContextStore.Watch<TTestPatient>(LOwner, KPatient,
      procedure(APatient: TTestPatient; AHasValue: Boolean)
      begin
        LGot := APatient.Name;
        LHas := AHasValue;
      end, [coNoReplay]);
    var LPatient: TTestPatient;
    LPatient.Id := 'P1';
    LPatient.Name := '홍길동';
    Assert.IsTrue(TContextStore.Put<TTestPatient>(KPatient, LPatient));
    Assert.AreEqual('홍길동', LGot, '레코드로 받는다');
    Assert.AreEqual('P1', FShell.Context.Get(KPatient).S['Id'], '평평한 값으로도 보인다(웹 화면·자동화)');
    var LBack: TTestPatient;
    Assert.IsTrue(TContextStore.TryGet<TTestPatient>(KPatient, LBack));
    Assert.AreEqual('P1', LBack.Id);
    FShell.Context.Remove(KPatient);
    Assert.IsFalse(LHas, '지우면 AHasValue = False');
  finally
    LOwner.Free;
  end;
end;

procedure TAppShellTests.OpenScreen_SameScreenTwice_DistinctInstances;
begin
  var A := FShell.OpenScreen('PA0101');
  var B := FShell.OpenScreen('PA0101');
  Assert.AreNotEqual(A, B);
  Assert.AreEqual(B, GFactory.Created[1].AttachedId, '셸이 인스턴스 ID 를 화면에 알려야 한다');
  Assert.AreEqual(2, Integer(Length(FShell.FindScreens('pa0101'))));
  Assert.AreEqual('PA0101', FShell.ScreenIdOf(B));
end;

procedure TAppShellTests.Request_AddressesExactInstance;
begin
  var A := FShell.OpenScreen('PA0101');
  var B := FShell.OpenScreen('PA0101');
  var R := FShell.Request(A, 'getselection');
  Assert.AreEqual('PA0101#1', R.S['from'], '먼저 연 인스턴스로 가야 한다(L-6: 「가장 최근」 오배달 없음)');
  Assert.AreEqual('GETSELECTION', R.S['cmd']);
  Assert.AreEqual('PA0101#2', FShell.Request(B, 'Refresh').S['from']);
end;

procedure TAppShellTests.Request_UndeclaredCommand_Raises;
begin
  var A := FShell.OpenScreen('PA0101');
  var P: TProc := procedure begin FShell.Request(A, 'GetSelecton'); end;
  Assert.WillRaise(P, EShellError, '오타 명령은 조용히 지나가면 안 된다(L-7)');
end;

procedure TAppShellTests.Request_ClosedInstance_Raises;
begin
  var A := FShell.OpenScreen('PA0101');
  Assert.IsTrue(FShell.CloseScreen(A));
  var P: TProc := procedure begin FShell.Request(A, 'Refresh'); end;
  Assert.WillRaise(P, EShellError);
end;

procedure TAppShellTests.OpenScreen_Unauthorized_Raises;
begin
  FShell.Authorizer := function(const AId: string): Boolean begin Result := AId <> 'OR9999'; end;
  var P: TProc := procedure begin FShell.OpenScreen('OR9999'); end;
  Assert.WillRaise(P, EShellError);
  Assert.AreEqual(0, Integer(GView.Hosts.Count), '권한이 없으면 그릇도 만들지 않는다');
end;

procedure TAppShellTests.CloseScreen_CanCloseFalse_StaysOpen;
begin
  var A := FShell.OpenScreen('PA0101');
  GFactory.Created[0].AllowClose := False;
  Assert.IsFalse(FShell.CloseScreen(A));
  Assert.AreEqual(1, FShell.ScreenCount);
  Assert.IsFalse(GView.Hosts[0].Closed);
end;

procedure TAppShellTests.ScreenClosedByUser_InstanceForgotten;
begin
  var A := FShell.OpenScreen('PA0101');
  FShell.ScreenClosed(A);
  Assert.AreEqual(0, FShell.ScreenCount);
end;

procedure TAppShellTests.CloseWindow_ClosesItsScreensAndWindowContext;
begin
  var W2 := FShell.OpenWindow;
  var A := FShell.OpenScreen('PA0101');          // 주 창
  var B := FShell.OpenScreen('PA0102', nil, W2); // 둘째 창
  FShell.Context.Put(KSelection, V('b'), W2);
  Assert.IsTrue(FShell.CloseWindow(W2));
  Assert.AreEqual(1, FShell.ScreenCount);
  Assert.AreEqual('', FShell.ScreenIdOf(B));
  Assert.AreEqual('PA0101', FShell.ScreenIdOf(A));
  Assert.AreEqual(1, Integer(Length(FShell.WindowIds)));
  Assert.AreEqual(0, Integer(Length(FShell.Context.Keys)), '그 창 범위 값이 지워져야 한다');
end;

procedure TAppShellTests.Logout_ClosesAllAndClearsContext;
var
  LCleared: Integer;
begin
  LCleared := 0;
  FShell.OpenScreen('PA0101');
  FShell.OpenScreen('PA0102');
  FShell.Context.Put(KPatient, V('P001'));
  var Tok := FShell.Context.Subscribe('patient',
    procedure(const C: TContextChange) begin if C.NewValue = nil then Inc(LCleared); end);
  Assert.IsTrue(FShell.Logout);
  Assert.AreEqual(0, FShell.ScreenCount);
  Assert.IsFalse(FShell.Context.Has(KPatient), '앞 사용자의 환자가 남으면 안 된다');
  Assert.AreEqual(1, LCleared, '지운 것도 통지해야 화면·배너가 비운다');
end;

procedure TAppShellTests.Logout_ScreenRefuses_NothingCleared;
begin
  FShell.OpenScreen('PA0101');
  FShell.OpenScreen('PA0102');
  GFactory.Created[1].AllowClose := False;
  FShell.Context.Put(KPatient, V('P001'));
  Assert.IsFalse(FShell.Logout);
  Assert.AreEqual(2, FShell.ScreenCount, '하나라도 거부하면 아무것도 닫지 않는다');
  Assert.IsTrue(FShell.Context.Has(KPatient));
end;

procedure TAppShellTests.Logout_AsksEachScreenOnce;
begin
  // 저장 확인은 한 번만 — 먼저 모두에게 물은 뒤 닫을 때 다시 묻지 않는다.
  FShell.OpenScreen('PA0101');
  FShell.OpenScreen('PA0102');
  Assert.IsTrue(FShell.Logout);
  Assert.AreEqual(1, GFactory.Created[0].AskCount);
  Assert.AreEqual(1, GFactory.Created[1].AskCount);
end;

procedure TAppShellTests.CloseWindow_AsksEachScreenOnce;
begin
  var W2 := FShell.OpenWindow;
  FShell.OpenScreen('PA0101', nil, W2);
  Assert.IsTrue(FShell.CloseWindow(W2));
  Assert.AreEqual(1, GFactory.Created[0].AskCount);
end;

procedure TAppShellTests.Fit_VisibleOnSecondMonitor_KeptAndClamped;
begin
  var LAreas: TArray<TRect> := [TRect.Create(0, 0, 1920, 1040), TRect.Create(1920, 0, 3840, 1040)];
  { 둘째 모니터에서 오른쪽으로 삐져나간 창 — 그 모니터에 두고 안으로 당긴다. }
  var P := FitPlacement(TShellWindowPlacement.Make(3500, 100, 800, 600), LAreas);
  Assert.AreEqual(3840 - 800, P.Left);
  Assert.AreEqual(100, P.Top);
  { 모니터보다 큰 창 — 크기를 줄인다. }
  P := FitPlacement(TShellWindowPlacement.Make(2000, 0, 4000, 3000), LAreas);
  Assert.AreEqual(1920, P.Width);
  Assert.AreEqual(1040, P.Height);
  Assert.AreEqual(1920, P.Left);
end;

procedure TAppShellTests.Fit_MonitorGone_MovedToPrimaryCenter;
begin
  { 저장할 때 있던 왼쪽 모니터(-1920..0)가 빠졌다. }
  var P := FitPlacement(TShellWindowPlacement.Make(-1500, 200, 800, 600, True), [TRect.Create(0, 0, 1920, 1040)]);
  Assert.AreEqual((1920 - 800) div 2, P.Left);
  Assert.AreEqual((1040 - 600) div 2, P.Top);
  Assert.IsTrue(P.Maximized, '최대화 여부는 유지');
  { 제목 막대만 위로 숨은 창(잡을 수 없다)도 옮긴다. }
  P := FitPlacement(TShellWindowPlacement.Make(100, -500, 800, 600), [TRect.Create(0, 0, 1920, 1040)]);
  Assert.IsTrue(P.Top >= 0);
end;

procedure TAppShellTests.MoveScreen_TransfersSameInstanceToTargetWindow;
begin
  GView.Movable := True;
  var A := FShell.OpenScreen('OR0101');
  var LOld := GView.Hosts.Last as TFakeMovableHost;
  var LOldRef: IScreenHost := LOld;   // 가짜 그릇은 참조 카운트 — 셸이 놓아도 시험이 살펴볼 수 있게
  var W2 := FShell.OpenWindow;
  var LWins: IAppShellWindows := FShellIntf as IAppShellWindows;
  LWins.MoveScreen(A, W2);
  Assert.AreEqual(W2, LWins.WindowOf(A));
  Assert.IsTrue(LOld.Closed, '옛 그릇은 닫힌다');
  Assert.IsNotNull(LOld.TransferredTo);
  Assert.AreEqual(W2, LOld.TransferredTo.WindowId, '새 그릇은 대상 창에');
  Assert.AreEqual(1, Integer(Length(LWins.ScreensIn(W2))));
  Assert.AreEqual(0, Integer(Length(LWins.ScreensIn(FShell.WindowIds[0]))));
  Assert.AreEqual('OR0101#1', FShell.Request(A, 'Refresh').S['from'], '같은 화면 객체 — 다시 만들지 않았다');
  Assert.AreEqual(1, Integer(GFactory.Created.Count));
end;

procedure TAppShellTests.MoveScreen_HostWithoutTransfer_Raises;
begin
  var A := FShell.OpenScreen('OR0101');
  var W2 := FShell.OpenWindow;
  var P: TProc := procedure begin FShell.MoveScreen(A, W2); end;
  Assert.WillRaise(P, EShellError);
  Assert.AreEqual(FShell.WindowIds[0], FShell.WindowOf(A), '실패하면 제자리');
end;

procedure TAppShellTests.MoveScreen_UnknownWindow_Raises;
begin
  GView.Movable := True;
  var A := FShell.OpenScreen('OR0101');
  var P: TProc := procedure begin FShell.MoveScreen(A, 999); end;
  Assert.WillRaise(P, EShellError);
end;

procedure TAppShellTests.Layout_SaveRestore_RoundTripWithFitAndDeniedScreen;
begin
  FShell.OpenScreen('OR0101');
  var W2 := FShell.OpenWindow;
  FShell.OpenScreen('PA0101', nil, W2);
  FShell.OpenScreen('OR0102', nil, W2);
  GView.Placements.AddOrSetValue(W2, TShellWindowPlacement.Make(2100, 50, 1000, 700));   // 둘째 모니터
  var LJson := FShell.SaveLayout;
  Assert.IsFalse(LJson.Contains('P001'), '파라미터·컨텍스트는 저장하지 않는다');

  { 다음 로그인: 모니터 하나뿐, PA 화면 권한 없음. }
  FShellIntf := nil;
  GView := TFakeView.Create;
  GFactory := TFakeFactory.Create;
  FShell := TAppShell.Create(GView, GFactory);
  FShellIntf := FShell;
  FShell.Authorizer := function(const AId: string): Boolean begin Result := not AId.StartsWith('PA'); end;
  var LWarn := FShell.RestoreLayout(LJson);
  Assert.AreEqual(1, Integer(Length(LWarn)), string.Join('; ', LWarn));
  Assert.Contains(LWarn[0], 'PA0101');
  Assert.AreEqual(2, Integer(Length(FShell.WindowIds)));
  var R2 := FShell.WindowIds[1];
  Assert.AreEqual(1, Integer(Length(FShell.ScreensIn(R2))));
  Assert.AreEqual('OR0102', FShell.ScreenIdOf(FShell.ScreensIn(R2)[0]));
  var P := GView.Placements[R2];
  Assert.IsTrue(P.Left + P.Width <= 1920, '사라진 모니터의 창은 주 모니터로');
  Assert.AreEqual(1, Integer(Length(FShell.RestoreLayout('{"version":9}'))), '모르는 형식은 경고');
end;

initialization
  RegisterTest(TAppShellTests);

end.
