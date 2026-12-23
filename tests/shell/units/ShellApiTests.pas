unit ShellApiTests;

{ AppShell.Api 픽스처 — 셸 서비스 찾기·판 협상·기여 표식·알림 목록·화면 레지스트리·확장 등록, 그리고
  이 계약만 링크한 실행 파일에 VCL 유닛이 없는가.

  주의: 실행 파일의 PACKAGEINFO 리소스가 링크된 유닛 목록이다. uses 를 거쳐 간접으로 끌려온 유닛까지 잡힌다. }

interface

{$REGION 'uses'}
uses
  fpcunit,
  testregistry,
  ShellAssert;
{$ENDREGION}

type
  TShellApiTests = class(TTestCase)
  protected
    procedure TearDown; override;
  published

    procedure Services_LookupByGuid;
    procedure Services_UnknownIidIsFalse;
    procedure Services_MissingRootRaises;
    procedure Services_UnregisterKeepsOtherHost;
    procedure ApiVersion_Negotiation;

    procedure Contribution_RevokeOwnerInReverseOrder;
    procedure Contribution_RevokeOnceAndNotOnRelease;
    procedure Contribution_ScopeNests;

    procedure Notifier_ExceptionIsIsolated;
    procedure Notifier_RemoveDuringNotify;
    procedure Notifier_AddDuringNotifyWaitsNextRound;
    procedure Notifier_DestroyAllTellsEveryone;

    procedure Screens_ResolveBuiltIn;
    procedure Screens_ModuleTaggedAutoRemoval;
    procedure Screens_WebAndExternal;
    procedure Screens_UnknownAndCatalog;
    procedure Screens_RevokeRestoresEarlier;
    procedure Screens_FactoryModuleFromObject;

    procedure AddOns_RegistrationList;

  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Value,
  AppShell.Screens,
  AppShell.Intf,
  AppShell.Api,
  AppShell.Api.Contrib,
  AppShell.Api.Services,
  AppShell.Api.Screens,
  AppShell.Api.Session,
  AppShell.Api.AddOn;
{$ENDREGION}

type
  ITestFoo = interface
    ['{5C0B5D5E-4C0E-4B2B-9B59-0E2E6B1B8A11}']
    function Answer: Integer;
  end;

  ITestBar = interface
    ['{0B2C7E44-6A6F-4C68-8E39-6D9B1C0B5E22}']
  end;

  TTestFoo = class(TInterfacedObject, ITestFoo)
  public
    function Answer: Integer;
  end;

  ITestNotifier = interface(INotifier)
    ['{7E0F6A1B-3F4D-4E1A-9C2B-1A2B3C4D5E66}']
    procedure Ping;
  end;

  TTestNotifier = class(TInterfacedObject, ITestNotifier)
  public
    Name: string;
    Log: TStrings;
    OnPing: TProc;
    constructor Create(const AName: string; ALog: TStrings);
    procedure Ping;
    procedure Destroyed;
  end;

  TTestScreen = class(TComponent);

  TTestFactory = class(TInterfacedObject, INativeScreenFactory)
  public
    function CreateInstance(const ACode: string; const AParams: IValue): IScreenInstance;
  end;

  TTestCatalog = class(TInterfacedObject, IScreenCatalog)
  public
    function PackageOf(const ACode: string; out APackageId: string): Boolean;
  end;

  TTestAddOn = class(TAddOn)
  public
    function Id: string; override;
  end;

function TTestFoo.Answer: Integer;
begin
  Result := 42;
end;

constructor TTestNotifier.Create(const AName: string; ALog: TStrings);
begin
  inherited Create;
  Name := AName;
  Log := ALog;
end;

procedure TTestNotifier.Ping;
begin
  Log.Add(Name);
  if Assigned(OnPing) then
  begin
    OnPing();
  end;
end;

procedure TTestNotifier.Destroyed;
begin
  Log.Add(Name + ':destroyed');
end;

function TTestFactory.CreateInstance(const ACode: string; const AParams: IValue): IScreenInstance;
begin
  Result := TScreenInstance.Create(ACode, nil);
end;

function TTestCatalog.PackageOf(const ACode: string; out APackageId: string): Boolean;
begin
  Result := SameText(ACode, 'TST.CATALOG');
  APackageId := '';
  if Result then
  begin
    APackageId := 'HIS.Test.Package';
  end;
end;

function TTestAddOn.Id: string;
begin
  Result := 'test.addon';
end;

function HasCode(const ACodes: TArray<string>; const ACode: string): Boolean;
begin
  Result := False;
  for var LCode in ACodes do
  begin
    if LCode = ACode then
    begin
      Exit(True);
    end;
  end;
end;

function PingAll(AList: TNotifierList<ITestNotifier>): Integer;
begin
  AList.Notify(
    procedure(const N: ITestNotifier)
    begin
      N.Ping;
    end);
  Result := AList.Count;
end;

{ TShellApiTests }

procedure TShellApiTests.TearDown;
begin
  var LRoot: IShellServices;
  while TryShellServices(LRoot) do
  begin
    UnregisterShellServices(LRoot);
  end;
end;

procedure TShellApiTests.Services_LookupByGuid;
begin
  var LTable := TShellServiceTable.Create('9.9');
  var LRoot: IShellServices := LTable;
  LTable.Add(ITestFoo, TTestFoo.Create);
  RegisterShellServices(LRoot);

  Assert.IsTrue(TShell.Available, '등록한 뒤에는 뿌리가 보인다');
  Assert.AreEqual(42, TShell.Get<ITestFoo>.Answer, 'GUID 로 찾은 서비스를 부른다');

  var LFoo: ITestFoo;
  Assert.IsTrue(ShellServices.Supports(ITestFoo, LFoo), 'Supports 가 GUID 로 찾는다');
  Assert.AreEqual(42, LFoo.Answer);
  Assert.AreEqual('9.9', ShellServices.HostVersion);
end;

procedure TShellApiTests.Services_UnknownIidIsFalse;
begin
  var LTable := TShellServiceTable.Create('1');
  var LRoot: IShellServices := LTable;
  LTable.Add(ITestFoo, TTestFoo.Create);
  RegisterShellServices(LRoot);

  var LBar: ITestBar;
  Assert.IsFalse(LRoot.Supports(ITestBar, LBar), '모르는 GUID 는 False');
  Assert.IsNull(LBar, '실패하면 out 값은 nil');
  Assert.IsFalse(TShell.TryGet<ITestBar>(LBar), 'TryGet 도 False');
  Assert.WillRaise(
    procedure
    begin
      TShell.Get<ITestBar>;
    end, EShellError, '없는 서비스를 Get 하면 EShellError');

  // 표에 넣었지만 그 인터페이스를 구현하지 않는 객체는 「없음」이다.
  LTable.Add(ITestBar, TTestFoo.Create);
  Assert.IsFalse(LRoot.Supports(ITestBar, LBar), '구현하지 않는 서비스는 False');
end;

procedure TShellApiTests.Services_MissingRootRaises;
begin
  Assert.IsFalse(TShell.Available, '등록 전에는 뿌리가 없다');
  var LFoo: ITestFoo;
  Assert.IsFalse(TShell.TryGet<ITestFoo>(LFoo));
  Assert.WillRaise(
    procedure
    begin
      ShellServices;
    end, EShellError);
end;

procedure TShellApiTests.Services_UnregisterKeepsOtherHost;
begin
  var LFirst: IShellServices := TShellServiceTable.Create('first');
  var LSecond: IShellServices := TShellServiceTable.Create('second');
  RegisterShellServices(LFirst);
  RegisterShellServices(LSecond);
  UnregisterShellServices(LFirst);

  Assert.AreEqual('second', ShellServices.HostVersion, '덮어쓴 쪽의 등록은 옛 호스트가 풀지 못한다');
  UnregisterShellServices(LSecond);
  Assert.IsFalse(TShell.Available);
end;

procedure TShellApiTests.ApiVersion_Negotiation;
begin
  Assert.IsTrue(ShellApiCompatible(1, 1));
  Assert.IsTrue(ShellApiCompatible(1, 3), '낮은 판을 요구하면 받는다');
  Assert.IsFalse(ShellApiCompatible(2, 1), '호스트보다 높은 판은 거절한다');
  Assert.IsFalse(ShellApiCompatible(0, 1), '0 판은 없다');
  Assert.IsTrue(SHELL_API_VERSION >= 1);

  var LRoot: IShellServices := TShellServiceTable.Create('h', 2);
  RegisterShellServices(LRoot);
  TShell.RequireApi(2);
  Assert.WillRaise(
    procedure
    begin
      TShell.RequireApi(3);
    end, EShellError, '호스트 판이 모자라면 RequireApi 가 막는다');
end;

function Track(ALog: TStrings; const AName: string): IContribution;
var
  LLog: TStrings;
  LName: string;
  LProc: TProc;
begin
  LLog := ALog;
  LName := AName;
  LProc :=
    procedure
    begin
      LLog.Add(LName);
    end;
  Result := TContribution.Create(LProc);
end;

procedure TShellApiTests.Contribution_RevokeOwnerInReverseOrder;
var
  LLog: TStringList;
begin
  LLog := TStringList.Create;
  var LList := TContributionList.Create;
  try
    TAddOnScope.Enter('addon.a');
    try
      LList.Add(Track(LLog, 'a1'));
      LList.Add(Track(LLog, 'a2'));
      LList.Add(Track(LLog, 'a3'));
    finally
      TAddOnScope.Leave;
    end;

    TAddOnScope.Enter('addon.b');
    try
      LList.Add(Track(LLog, 'b1'));
    finally
      TAddOnScope.Leave;
    end;

    var LHost := LList.Add(Track(LLog, 'host'));
    Assert.AreEqual('', LHost.OwnerId, '문맥 밖에서 넣은 것은 셸·앱 것이다');

    Assert.AreEqual(3, LList.CountOf('ADDON.A'), '주인 ID 는 대소문자를 가리지 않는다');
    Assert.AreEqual(3, LList.RevokeOwner('addon.a'));
    Assert.AreEqual('a3,a2,a1', LLog.CommaText, '넣은 역순으로 되돌린다');
    Assert.AreEqual(2, LList.Count, '다른 확장·호스트의 것은 남는다');

    LLog.Clear;
    Assert.AreEqual(2, LList.RevokeAll);
    Assert.AreEqual('host,b1', LLog.CommaText);
  finally
    LList.Free;
    LLog.Free;
  end;
end;

procedure TShellApiTests.Contribution_RevokeOnceAndNotOnRelease;
var
  LCount: Integer;
  LProc: TProc;
begin
  LCount := 0;
  LProc :=
    procedure
    begin
      Inc(LCount);
    end;
  var LItem: IContribution := TContribution.Create('x', LProc);
  LItem := nil;
  Assert.AreEqual(0, LCount, '표식을 놓아도 되돌리지 않는다');

  LItem := TContribution.Create('x', LProc);
  LItem.Revoke;
  LItem.Revoke;
  Assert.AreEqual(1, LCount, 'Revoke 는 한 번만 돈다');
  Assert.IsTrue(LItem.Revoked);

  // 스스로 되돌린 표식은 목록이 다시 되돌리지 않는다.
  var LList := TContributionList.Create;
  try
    LList.Add(LItem);
    Assert.AreEqual(0, LList.Count);
    Assert.AreEqual(0, LList.RevokeAll);
  finally
    LList.Free;
  end;

  Assert.AreEqual(1, LCount);
end;

procedure TShellApiTests.Contribution_ScopeNests;
begin
  Assert.AreEqual('', TAddOnScope.Current);
  TAddOnScope.Enter('outer');
  try
    TAddOnScope.Enter('inner');
    try
      Assert.AreEqual('inner', TAddOnScope.Current);
      Assert.AreEqual(2, TAddOnScope.Depth);
      var LItem: IContribution := TContribution.Create(nil);
      Assert.AreEqual('inner', LItem.OwnerId, '가장 안쪽 확장이 주인이 된다');
    finally
      TAddOnScope.Leave;
    end;

    Assert.AreEqual('outer', TAddOnScope.Current);
  finally
    TAddOnScope.Leave;
  end;

  TAddOnScope.Leave;
  Assert.AreEqual(0, TAddOnScope.Depth, '문맥 밖에서 Leave 해도 깨지지 않는다');
end;

procedure TShellApiTests.Notifier_ExceptionIsIsolated;
var
  LErrors: TStringList;
begin
  var LLog := TStringList.Create;
  LErrors := TStringList.Create;
  var LList := TNotifierList<ITestNotifier>.Create;
  try
    LList.OnError :=
      procedure(E: Exception)
      begin
        LErrors.Add(E.Message);
      end;

    LList.Add(TTestNotifier.Create('n1', LLog));
    var LBad := TTestNotifier.Create('bad', LLog);
    LBad.OnPing :=
      procedure
      begin
        raise Exception.Create('boom');
      end;
    LList.Add(LBad);
    LList.Add(TTestNotifier.Create('n3', LLog));

    PingAll(LList);

    Assert.AreEqual('n1,bad,n3', LLog.CommaText, '예외를 낸 구독자 뒤도 알림을 받는다');
    Assert.AreEqual('boom', LErrors.CommaText, '예외는 처리기로 간다');
    Assert.AreEqual(1, LList.ErrorCount);
  finally
    LList.Free;
    LErrors.Free;
    LLog.Free;
  end;
end;

procedure TShellApiTests.Notifier_RemoveDuringNotify;
var
  LList: TNotifierList<ITestNotifier>;
  LSecond, LFirst: Integer;
begin
  var LLog := TStringList.Create;
  LList := TNotifierList<ITestNotifier>.Create;
  try
    var LN1 := TTestNotifier.Create('n1', LLog);
    LFirst := LList.Add(LN1);
    LSecond := LList.Add(TTestNotifier.Create('n2', LLog));
    LList.Add(TTestNotifier.Create('n3', LLog));
    // n1 이 알림 도중에 n2 와 자기 자신을 뺀다.
    LN1.OnPing :=
      procedure
      begin
        LList.Remove(LSecond);
        LList.Remove(LFirst);
      end;

    Assert.AreEqual(1, PingAll(LList), '뺀 둘은 세지 않는다');
    Assert.AreEqual('n1,n3', LLog.CommaText, '도중에 뺀 구독자는 그 회차에도 받지 않는다');

    LLog.Clear;
    PingAll(LList);
    Assert.AreEqual('n3', LLog.CommaText);

    var LNext := LList.Add(TTestNotifier.Create('n4', LLog));
    Assert.AreEqual(3, LNext, '번호는 다시 쓰지 않는다');
    LList.Remove(LSecond);
    Assert.AreEqual(2, LList.Count, '뺀 번호를 또 빼도 남의 구독이 빠지지 않는다');
  finally
    LList.Free;
    LLog.Free;
  end;
end;

procedure TShellApiTests.Notifier_AddDuringNotifyWaitsNextRound;
var
  LList: TNotifierList<ITestNotifier>;
  LLog: TStringList;
begin
  LLog := TStringList.Create;
  LList := TNotifierList<ITestNotifier>.Create;
  try
    var LN1 := TTestNotifier.Create('n1', LLog);
    LList.Add(LN1);
    LN1.OnPing :=
      procedure
      begin
        if LList.Count = 1 then
        begin
          LList.Add(TTestNotifier.Create('late', LLog));
        end;
      end;

    PingAll(LList);
    Assert.AreEqual('n1', LLog.CommaText, '도중에 넣은 구독자는 이번 회차에 받지 않는다');
    LLog.Clear;
    PingAll(LList);
    Assert.AreEqual('n1,late', LLog.CommaText);
  finally
    LList.Free;
    LLog.Free;
  end;
end;

procedure TShellApiTests.Notifier_DestroyAllTellsEveryone;
begin
  var LLog := TStringList.Create;
  var LList := TNotifierList<ITestNotifier>.Create;
  try
    LList.Add(TTestNotifier.Create('n1', LLog));
    LList.Add(TTestNotifier.Create('n2', LLog));
    LList.DestroyAll;
    Assert.AreEqual('n1:destroyed,n2:destroyed', LLog.CommaText);
    Assert.AreEqual(0, LList.Count);
  finally
    LList.Free;
    LLog.Free;
  end;
end;

procedure TShellApiTests.Screens_ResolveBuiltIn;
begin
  RegisterScreen('TST.BUILTIN', TTestScreen);
  var LReg := TScreenRegistry.CreateIsolated;

  var LSource := LReg.Resolve('tst.builtin');
  Assert.AreEqual(Ord(sskNative), Ord(LSource.Kind), '내장 등록도 네이티브로 찾는다');
  Assert.IsTrue(LSource.BuiltIn);
  Assert.AreEqual('TST.BUILTIN', LSource.Code, '코드는 정규화한 값으로 돌려준다');

  var LInstance := LSource.Factory.CreateInstance(LSource.Code, nil);
  try
    Assert.IsTrue(LInstance.Instance is TTestScreen, '내장 팩토리로 만든다');
  finally
    LInstance.Instance.Free;
  end;

  Assert.IsTrue(HasCode(LReg.Codes, 'TST.BUILTIN'), 'Codes 에 내장 코드도 든다');
end;

procedure TShellApiTests.Screens_ModuleTaggedAutoRemoval;
begin
  var LReg := TScreenRegistry.CreateIsolated;
  LReg.RegisterWeb(TWebScreenDef.Make('TST.MOD', 'https://web.test/a', ['https://web.test']));
  LReg.RegisterNative('tst.mod', TTestScreen);

  var LSource := LReg.Resolve('TST.MOD');
  Assert.AreEqual(Ord(sskNative), Ord(LSource.Kind), '나중 등록이 이긴다');
  Assert.IsTrue(LSource.Module = HInstance, '클래스 등록은 그 클래스의 모듈로 태그된다');

  // 모듈을 내린 것처럼 — 그 모듈의 등록만 빠지고 모듈과 무관한 앞 등록이 다시 보인다.
  Assert.AreEqual(1, LReg.PurgeModule(HInstance));
  LSource := LReg.Resolve('TST.MOD');
  Assert.AreEqual(Ord(sskWeb), Ord(LSource.Kind), '모듈과 무관한 웹 등록은 남는다');
  Assert.AreEqual(0, LReg.PurgeModule(0), '0 모듈은 아무것도 빼지 않는다');
end;

procedure TShellApiTests.Screens_WebAndExternal;
var
  LReg: IScreenRegistry;
begin
  LReg := TScreenRegistry.CreateIsolated;
  var LDef := TWebScreenDef.Make('BI0001', 'https://bi.test/dash?d={user.dept}', ['https://bi.test'], '대시보드');
  LReg.RegisterWeb(LDef, HInstance);
  LReg.RegisterExternal(TExternalScreenDef.Make('TOOL.PACS', 'pacs', ['--patient', '{ctx.patientId}']));

  var LWeb := LReg.Resolve('bi0001');
  Assert.AreEqual(Ord(sskWeb), Ord(LWeb.Kind));
  Assert.AreEqual('https://bi.test/dash?d={user.dept}', LWeb.Web.Url);
  Assert.AreEqual(Ord(swsTicket), Ord(LWeb.Web.Sso), '기본 SSO 는 티켓');
  Assert.IsTrue(LWeb.Web.Bridge);

  var LExt := LReg.Resolve('TOOL.PACS');
  Assert.AreEqual(Ord(sskExternal), Ord(LExt.Kind));
  Assert.AreEqual('pacs', LExt.External.App);
  Assert.AreEqual(2, Integer(Length(LExt.External.Args)));

  Assert.WillRaise(
    procedure
    begin
      LReg.RegisterWeb(TWebScreenDef.Make('', 'https://x', []));
    end, EArgumentException, '코드 없는 웹 화면은 받지 않는다');

  Assert.AreEqual(1, LReg.PurgeModule(HInstance), 'HInstance 를 준 웹 등록은 모듈로 걷힌다');
  Assert.AreEqual(Ord(sskExternal), Ord(LReg.Resolve('TOOL.PACS').Kind));
end;

procedure TShellApiTests.Screens_UnknownAndCatalog;
begin
  var LReg := TScreenRegistry.CreateIsolated;
  var LSource := LReg.Resolve('TST.NOBODY');
  Assert.AreEqual(Ord(sskUnknown), Ord(LSource.Kind));
  Assert.IsFalse(LSource.IsKnown);
  Assert.IsFalse(LReg.Resolve('').IsKnown, '빈 코드는 모른다');

  LReg.SetCatalog(TTestCatalog.Create);
  LSource := LReg.Resolve('tst.catalog');
  Assert.AreEqual(Ord(sskPackageUnloaded), Ord(LSource.Kind), '카탈로그가 아는 코드는 패키지를 실어야 한다');
  Assert.AreEqual('HIS.Test.Package', LSource.PackageId);
  Assert.AreEqual(Ord(sskUnknown), Ord(LReg.Resolve('TST.NOBODY').Kind));

  // 카탈로그를 이 실행 파일이 구현했으므로 이 모듈을 내리면 카탈로그도 놓는다.
  LReg.PurgeModule(HInstance);
  Assert.AreEqual(Ord(sskUnknown), Ord(LReg.Resolve('tst.catalog').Kind));
end;

procedure TShellApiTests.Screens_RevokeRestoresEarlier;
begin
  var LReg := TScreenRegistry.CreateIsolated;
  LReg.RegisterExternal(TExternalScreenDef.Make('TST.REV', 'first', []));
  var LLater := LReg.RegisterExternal(TExternalScreenDef.Make('TST.REV', 'second', []));
  Assert.AreEqual('second', LReg.Resolve('TST.REV').External.App);

  LLater.Revoke;
  Assert.AreEqual('first', LReg.Resolve('TST.REV').External.App, '되돌리면 자기 등록만 빠진다');

  LReg.Unregister('tst.rev');
  Assert.IsFalse(LReg.Resolve('TST.REV').IsKnown);
  LLater.Revoke;
end;

procedure TShellApiTests.Screens_FactoryModuleFromObject;
begin
  var LReg := TScreenRegistry.CreateIsolated;
  LReg.RegisterNative('TST.FACT', TTestFactory.Create);
  Assert.IsTrue(LReg.Resolve('TST.FACT').Module = HInstance, '팩토리 등록은 팩토리 객체의 모듈로 태그된다');

  LReg.RegisterNative('TST.FACT2', TTestFactory.Create, 12345);
  Assert.IsTrue(LReg.Resolve('TST.FACT2').Module = 12345, '모듈을 주면 그것을 쓴다');
end;

procedure TShellApiTests.AddOns_RegistrationList;
begin
  var LBefore := TAddOns.Count;
  TAddOns.Register(TTestAddOn);
  TAddOns.Register(TTestAddOn);
  try
    Assert.AreEqual(LBefore + 1, TAddOns.Count, '같은 클래스는 한 번만 든다');

    var LFound := TAddOns.FindByModule(HInstance);
    Assert.AreEqual(1, Integer(Length(LFound)));
    Assert.IsTrue(LFound[0] = TTestAddOn);

    var LReg := TAddOns.Registrations;
    Assert.IsTrue(LReg[High(LReg)].Module = HInstance, '등록은 클래스의 모듈로 태그된다');

    var LAddOn: IAddOn := LFound[0].Create;
    Assert.AreEqual('test.addon', LAddOn.Id, '가상 생성자로 클래스 참조만으로 만든다');
  finally
    TAddOns.Unregister(TTestAddOn);
  end;

  Assert.AreEqual(LBefore, TAddOns.Count);
  Assert.AreEqual(0, Integer(Length(TAddOns.FindByModule(HInstance))));

  TAddOns.Register(TTestAddOn);
  Assert.AreEqual(1, TAddOns.PurgeModule(HInstance), '모듈을 내리면 그 등록이 빠진다');
end;

initialization
  RegisterTest(TShellApiTests);

end.
