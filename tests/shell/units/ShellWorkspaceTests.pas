unit ShellWorkspaceTests;

// 셸 워크스페이스(TShellWorkspace) — 배치 나무↔뷰 맞추기, 떼어내기 100회 왕복(인스턴스·상태·핸들·메모리), 닫기 정책,
// 합치기, 놓을 자리 판정(순수 함수), 배치 저장·복원(사라진 모니터·배율), 모달 화면 옮기기 거부, 창 명령, 서비스·알림,
// 대화상자 주인, 사이드바 판 빼기 뒤 배치 되읽기.
//
// 주의: 창은 활성화하지 않는다 — 셸 폼은 띄우지 않고, 떠 있는 창은 가짜 모니터(화면 밖)에 SW_SHOWNOACTIVATE 로 뜬다.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Panel,
  Vcl.Memo,
  Vcl.ScrollBox,
  fpcunit,
  testregistry,
  ShellAssert,
  System.Value,
  AppShell.Intf,
  AppShell.Api.Screens,
  AppShell.Api.Session,
  AppShell.Api.Workspace,
  AppShell.LayoutTree,
  AppShell.Host,
  AppShell.Workspace,
  AppShell.Workspace.Model;
{$ENDREGION}

type
  /// 글·선택·스크롤 상태를 가진 화면 — 옮겨도 그대로인지 본다.
  TStateScreen = class(TPanel, IShellScreen, IScreenState)
  public
    class var Veto: Boolean;
    Memo: TMemo;
    Box: TScrollBox;
    Inner: TPanel;
    InstanceId: Integer;
    Pinged: Integer;
    constructor Create(AOwner: TComponent); override;
    function  DeclaredCommands: TArray<string>;
    procedure HandleCommand(const ACommand: string; const ARequest, AResponse: IValue);
    function  CanClose: Boolean;
    procedure ScreenAttached(const AShell: IAppShell; AInstanceId: Integer);
    function  SaveState: string;
    procedure RestoreState(const AState: string);
  end;

  /// 해제된 뒤에 인터페이스를 놓으면 세는 화면.
  TLateScreen = class(TStateScreen, IShellScreen)
  public
    class var Gone: Boolean;
    class var LateReleases: Integer;
    function  _AddRef: Longint; stdcall;
    function  _Release: Longint; stdcall;
    procedure HandleCommand(const ACommand: string; const ARequest, AResponse: IValue);
    procedure FreeInstance; override;
  end;

  /// 상태 없는 화면.
  TPlainScreen = class(TPanel);

  /// 새 창의 기본 크기보다 넓게 그린 화면
  TWideScreen = class(TPanel)
  public
    constructor Create(AOwner: TComponent); override;
  end;

  /// 시험용 셸 — 배치를 읽고 쓰지 않고, 줄을 세우지 않고, 화면 밖에 둔다.
  TWsShell = class(TShellForm)
  protected
    procedure InitializeNewForm; override;
  end;

  TShellWorkspaceTests = class(TTestCase)
  private
    FRegistry: IScreenRegistry;
    FShell: TWsShell;
    FWs: TShellWorkspace;
    function  NewShell(const AMonitors: TArray<TWsMonitor>; const ARegistry: IScreenRegistry): TWsShell;
    function  ScreenOf(AInstanceId: Integer): TControl;
    procedure Pump;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Tree_ViewFollowsTree;
    procedure Reparent_100Times_KeepsInstanceAndState;
    procedure Close_ReturnsScreensToMain;
    procedure Close_WithScreens_CanCloseVetoKeepsHost;
    procedure Empty_FloatingHost_AutoCloses;
    procedure Looks_SheetTabsAndSearchBox;
    procedure Main_CloseQuery_AsksAllHosts;
    procedure Merge_WholeTreeIntoOtherHost;
    procedure Drop_Resolve_StripBodyEdgesOutside;
    procedure Drop_Resolve_SplitOffAndGuideZone;
    procedure Persist_LogicalRectsAndDpi;
    procedure Persist_ActiveTab_ComesBack;
    procedure Home_FirstAndFixed;
    procedure Tabs_DraggedOrderStays;
    procedure Tabs_MoveOff;
    procedure NewWindow_ShowsTheWholeScreen;
    procedure Home_WithSavedLayout;
    procedure Persist_RoundTrip_MissingMonitorAndFailedScreen;
    procedure Modal_Screen_RefusesMove;
    procedure Commands_RegisteredAndWork;
    procedure Service_RegisteredAndNotifies;
    procedure DialogOwner_FollowsActiveHost;
    procedure Routing_RequestReachesMovedScreen;
    procedure AddOnLink_ClosesModuleScreensInAllHosts;
    procedure Open_Standalone_SingleScreenWindow;
    procedure Open_Dialog_ClosesThroughModalPath;
    procedure Open_NamedHost_OnSubForm;
    procedure Open_UnknownHost_Refused;
    procedure Open_ActivateExisting_AcrossHosts;
    procedure TearOff_LoneScreen_LooksLikeNormalWindow;
    procedure Close_LetsGoOfTheScreenBeforeItIsFreed;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.JSON,
  Vcl.Commands,
  Vcl.CommandManager,
  Vcl.Forms,
  AppShell.Api,
  AppShell.Api.Contrib,
  AppShell.Workspace.Window,
  Vcl.Themes,
  Vcl.PageControl;
{$ENDREGION}

type
  TCountingNotifier = class(TInterfacedObject, IWorkspaceNotifier)
  public
    Created, Closed, Moved, Activated, Restored: Integer;
    procedure Destroyed;
    procedure HostCreated(const AHost: IWorkspaceHost);
    procedure HostClosing(const AHost: IWorkspaceHost; var ACanClose: Boolean);
    procedure HostClosed(AHostId: Integer);
    procedure ScreenMoved(AInstanceId, AFromHostId, AToHostId: Integer);
    procedure ScreenActivated(AInstanceId: Integer);
    procedure LayoutRestored;
  end;

procedure TCountingNotifier.Destroyed;
begin
end;

procedure TCountingNotifier.HostCreated(const AHost: IWorkspaceHost);
begin
  Inc(Created);
end;

procedure TCountingNotifier.HostClosing(const AHost: IWorkspaceHost; var ACanClose: Boolean);
begin
end;

procedure TCountingNotifier.HostClosed(AHostId: Integer);
begin
  Inc(Closed);
end;

procedure TCountingNotifier.ScreenMoved(AInstanceId, AFromHostId, AToHostId: Integer);
begin
  Inc(Moved);
end;

procedure TCountingNotifier.ScreenActivated(AInstanceId: Integer);
begin
  Inc(Activated);
end;

procedure TCountingNotifier.LayoutRestored;
begin
  Inc(Restored);
end;

const
  FAKE_A = '\\.\FAKE1';
  FAKE_B = '\\.\FAKE2';

function MonitorA(ADpi: Integer = 96): TWsMonitor;
begin
  Result := TWsMonitor.Make(FAKE_A, TRect.Create(-30000, -30000, -28080, -28920), ADpi, True);
end;

function MonitorB: TWsMonitor;
begin
  Result := TWsMonitor.Make(FAKE_B, TRect.Create(-26000, -30000, -23120, -28380), 144);
end;

function AllocatedBytes: Int64;
begin
  Result := Int64(GetFPCHeapStatus.CurrHeapUsed);
end;

{$REGION 'TStateScreen'}
constructor TWideScreen.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 1060;
  Height := 700;
end;

constructor TStateScreen.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Width := 600;
  Height := 400;
  Memo := TMemo.Create(Self);
  Memo.Parent := Self;
  Memo.Align := alTop;
  Memo.Height := 120;
  Box := TScrollBox.Create(Self);
  Box.Parent := Self;
  Box.Align := alClient;
  Inner := TPanel.Create(Self);
  Inner.Parent := Box;
  Inner.SetBounds(0, 0, 300, 3000);
end;

function TStateScreen.DeclaredCommands: TArray<string>;
begin
  Result := ['PING'];
end;

procedure TStateScreen.HandleCommand(const ACommand: string; const ARequest, AResponse: IValue);
begin
  Inc(Pinged);
end;

function TStateScreen.CanClose: Boolean;
begin
  Result := not Veto;
end;

procedure TStateScreen.ScreenAttached(const AShell: IAppShell; AInstanceId: Integer);
begin
  InstanceId := AInstanceId;
end;

function TStateScreen.SaveState: string;
begin
  Result := Memo.Text;
end;

procedure TStateScreen.RestoreState(const AState: string);
begin
  Memo.Text := AState;
end;
{$ENDREGION}

{$REGION 'TLateScreen'}
function TLateScreen._AddRef: Longint; stdcall;
begin
  Result := -1;
end;

function TLateScreen._Release: Longint; stdcall;
begin
  Result := -1;
  if Gone then
  begin
    Inc(LateReleases);
  end;
end;

procedure TLateScreen.HandleCommand(const ACommand: string; const ARequest, AResponse: IValue);
begin
end;

procedure TLateScreen.FreeInstance;
begin
  Gone := True;
  inherited;
end;
{$ENDREGION}

procedure TWsShell.InitializeNewForm;
begin
  inherited;
  ShellOptions.PersistLayout := False;
  ShellOptions.ActivityRail := False;
  Position := poDesigned;
  SetBounds(-20000, -20000, 1100, 760);
end;

{$REGION 'fixture'}
function TShellWorkspaceTests.NewShell(const AMonitors: TArray<TWsMonitor>;
  const ARegistry: IScreenRegistry): TWsShell;
begin
  Result := TWsShell.CreateNew(nil);
  var LMonitors := AMonitors;
  Result.Workspace.Registry := ARegistry;
  Result.Workspace.ShowNewHostsActive := False;
  Result.Workspace.MonitorSource :=
    function: TArray<TWsMonitor>
    begin
      Result := LMonitors;
    end;
  // 창 핸들까지 지어 둔다(배치·탭 자리가 실제 크기로 잡히게) — 띄우지는 않는다.
  Result.HandleNeeded;
end;

procedure TShellWorkspaceTests.SetUp;
begin
  TStateScreen.Veto := False;
  FRegistry := TScreenRegistry.CreateIsolated;
  FRegistry.RegisterNative('STATE', TStateScreen);
  FRegistry.RegisterNative('PLAIN', TPlainScreen);
  FShell := NewShell([MonitorA, MonitorB], FRegistry);
  FWs := FShell.Workspace;
end;

procedure TShellWorkspaceTests.TearDown;
begin
  TStateScreen.Veto := False;
  FreeAndNil(FShell);
  Pump;
  FRegistry := nil;
end;

procedure TShellWorkspaceTests.Pump;
begin
  // 미룬 일(창 풀기·닫기)을 마저 돌린다.
  for var I := 1 to 3 do
  begin
    CheckSynchronize;
    Application.ProcessMessages;
  end;
end;

function TShellWorkspaceTests.ScreenOf(AInstanceId: Integer): TControl;
begin
  Result := nil;
  var LView := FWs.ViewOf(FWs.HostOf(AInstanceId));
  if not Assigned(LView) then
  begin
    Exit;
  end;

  for var LSheet in LView.Sheets do
  begin
    if LSheet.InstanceId = AInstanceId then
    begin
      Exit(LSheet.Content);
    end;
  end;
end;
{$ENDREGION}

{$REGION 'tests'}
procedure TShellWorkspaceTests.Close_LetsGoOfTheScreenBeforeItIsFreed;
begin
  FRegistry.RegisterNative('LATE', TLateScreen);
  TLateScreen.LateReleases := 0;

  { 탭 하나 }
  TLateScreen.Gone := False;
  Assert.IsTrue(FWs.CloseScreen(FWs.OpenScreen('LATE')), 'closed');
  Assert.IsTrue(TLateScreen.Gone, 'one tab: freed');
  Assert.AreEqual(0, TLateScreen.LateReleases, 'one tab');

  { 셸 밖에서 해제한 화면 }
  TLateScreen.Gone := False;
  var LFreed := FWs.OpenScreen('LATE');
  ScreenOf(LFreed).Free;
  Pump;
  Assert.IsTrue(TLateScreen.Gone, 'freed elsewhere: freed');
  Assert.AreEqual(0, TLateScreen.LateReleases, 'freed elsewhere');

  { 떠 있는 창째로 }
  TLateScreen.Gone := False;
  FWs.OpenScreen('PLAIN');
  var LTorn := FWs.OpenScreen('LATE');
  FWs.MoveScreen(LTorn, 0, TDropSpec.NewHost(-1));
  FWs.CloseHost(FWs.HostOf(LTorn), False);
  Pump;
  FreeAndNil(FShell);
  Assert.IsTrue(TLateScreen.Gone, 'with its window: freed');
  Assert.AreEqual(0, TLateScreen.LateReleases, 'with its window');
end;

procedure TShellWorkspaceTests.Tree_ViewFollowsTree;
begin
  var A := FWs.OpenScreen('PLAIN');
  var B := FWs.OpenScreen('PLAIN');
  var C := FWs.OpenScreen('STATE');
  Assert.AreEqual(1, FWs.Tree.GroupCount);
  Assert.AreEqual(3, FWs.Group(FWs.Tree.GroupIds[0]).TabCount);

  // C 를 오른쪽으로 나눈다 → 그룹 둘, 탭 차례가 나무와 같다.
  var LGroup := FWs.Tree.GroupOf(FWs.ViewOf(FWs.HostId).Sheets[2].Key);
  FWs.MoveScreen(C, FWs.HostId, TDropSpec.SplitGroup(LGroup, slsRight));
  Assert.AreEqual(2, FWs.Tree.GroupCount);
  for var LId in FWs.Tree.GroupIds do
  begin
    var LTabs := FWs.Tree.Tabs(LId);
    var LControl := FWs.Group(LId);
    Assert.IsNotNull(LControl);
    Assert.AreEqual(Integer(Length(LTabs)), LControl.TabCount);
    for var I := 0 to High(LTabs) do
    begin
      Assert.AreEqual(LTabs[I], (LControl.Tabs[I] as TWorkspaceSheet).Key);
    end;
  end;

  // 나란히 섰다 — 두 그룹이 겹치지 않고, 맞히기 자료도 둘이다.
  var LIds := FWs.Tree.GroupIds;
  Assert.IsTrue(FWs.Group(LIds[0]).BoundsRect.Right <= FWs.Group(LIds[1]).BoundsRect.Left);
  Assert.AreEqual(2, Integer(Length(FWs.Geometry)));

  // 같은 호스트 안 그룹으로 되돌리면 빈 그룹이 걷힌다.
  FWs.MoveScreen(C, FWs.HostId, TDropSpec.IntoGroup(LIds[0], 0));
  Assert.AreEqual(1, FWs.Tree.GroupCount);
  Assert.AreEqual(3, FWs.Group(FWs.Tree.GroupIds[0]).TabCount);
  Assert.AreEqual(C, (FWs.Group(FWs.Tree.GroupIds[0]).Tabs[0] as TWorkspaceSheet).InstanceId);
  Assert.AreEqual(FWs.HostId, FWs.HostOf(A));
  Assert.AreEqual(FWs.HostId, FWs.HostOf(B));

  // 탭을 닫으면 나무에서도 빠진다.
  Assert.IsTrue(FWs.CloseScreen(B));
  Assert.AreEqual(2, FWs.Tree.TabCount);
  Assert.AreEqual(2, FWs.Group(FWs.Tree.GroupIds[0]).TabCount);
end;

procedure TShellWorkspaceTests.Reparent_100Times_KeepsInstanceAndState;
const
  TEXT = 'line one'#13#10'line two'#13#10'line three';
begin
  var LId := FWs.OpenScreen('STATE');
  var LScreen := ScreenOf(LId) as TStateScreen;
  LScreen.Memo.Text := TEXT;
  var LText := LScreen.Memo.Text;
  LScreen.Memo.SelStart := 5;
  LScreen.Memo.SelLength := 7;
  // 폼을 띄우지 않아 배치가 돌지 않았다 — 크기를 손으로 준다.
  LScreen.Box.HandleNeeded;
  LScreen.Box.SetBounds(0, 120, 600, 200);
  LScreen.Box.ScrollTop := 300;
  var LScroll := LScreen.Box.ScrollTop;
  Assert.IsTrue(LScroll > 0, 'scrolled');

  var LCycle: TProc :=
    procedure
    begin
      FWs.MoveScreen(LId, 0, TDropSpec.NewHost(-1));
      var LFirst := FWs.HostOf(LId);
      Assert.AreNotEqual(FWs.HostId, LFirst);
      FWs.MoveScreen(LId, 0, TDropSpec.NewHost(-1));
      var LSecond := FWs.HostOf(LId);
      Assert.AreNotEqual(LFirst, LSecond);
      // 비어 버린 첫 창은 닫혔다.
      Assert.IsNull(FWs.ViewOf(LFirst));
      FWs.MoveScreen(LId, FWs.HostId, TDropSpec.IntoGroup(0, -1));
      Assert.IsNull(FWs.ViewOf(LSecond));
      Pump;
    end;

  // 한 번 데운다 — 창 클래스 등록·캐시가 처음 한 번 자란다.
  for var I := 1 to 3 do
  begin
    LCycle();
  end;

  var LUser := GetGuiResources(GetCurrentProcess, 1);
  var LGdi := GetGuiResources(GetCurrentProcess, 0);
  var LBytes := AllocatedBytes;
  Assert.IsTrue(LBytes > 0, 'the memory manager counts');

  for var I := 1 to 100 do
  begin
    LCycle();
    Assert.AreSame(LScreen, ScreenOf(LId), 'same object');
  end;

  Assert.AreEqual(FWs.HostId, FWs.HostOf(LId));
  Assert.AreEqual(LId, LScreen.InstanceId);
  Assert.AreEqual(1, Integer(Length(FWs.AllScreens)));
  Assert.AreEqual(1, Integer(Length(FWs.HostIds)));
  Assert.AreEqual(LText, LScreen.Memo.Text);
  Assert.AreEqual(5, LScreen.Memo.SelStart);
  Assert.AreEqual(7, LScreen.Memo.SelLength);
  Assert.AreEqual(LScroll, LScreen.Box.ScrollTop);

  // 핸들·메모리가 왕복 횟수에 비례해 늘지 않는다.
  var LUserNow := Integer(GetGuiResources(GetCurrentProcess, 1));
  var LGdiNow := Integer(GetGuiResources(GetCurrentProcess, 0));
  Assert.IsTrue(LUserNow <= Integer(LUser) + 30, Format('USER %d -> %d', [LUser, LUserNow]));
  Assert.IsTrue(LGdiNow <= Integer(LGdi) + 30, Format('GDI %d -> %d', [LGdi, LGdiNow]));
  var LGrowth := AllocatedBytes - LBytes;
  Assert.IsTrue(LGrowth < 256 * 1024, Format('memory grew %d bytes', [LGrowth]));
end;

procedure TShellWorkspaceTests.Close_ReturnsScreensToMain;
begin
  var A := FWs.OpenScreen('STATE');
  var B := FWs.OpenScreen('PLAIN');
  FWs.MoveScreen(A, 0, TDropSpec.NewHost(-1));
  var LHost := FWs.HostOf(A);
  FWs.MoveScreen(B, LHost, TDropSpec.IntoGroup(0, -1));
  Assert.AreEqual(LHost, FWs.HostOf(B));
  var LObject := ScreenOf(A);

  Assert.IsTrue(FWs.FloatingCloseReturnsScreens);
  Assert.IsTrue(FWs.CloseHost(LHost));
  Pump;
  Assert.IsNull(FWs.ViewOf(LHost));
  Assert.AreEqual(FWs.HostId, FWs.HostOf(A));
  Assert.AreEqual(FWs.HostId, FWs.HostOf(B));
  Assert.AreSame(LObject, ScreenOf(A));
end;

procedure TShellWorkspaceTests.Close_WithScreens_CanCloseVetoKeepsHost;
begin
  var A := FWs.OpenScreen('STATE');
  FWs.MoveScreen(A, 0, TDropSpec.NewHost(-1));
  var LHost := FWs.HostOf(A);

  TStateScreen.Veto := True;
  Assert.IsFalse(FWs.CloseHost(LHost, False));
  Assert.IsNotNull(FWs.ViewOf(LHost));
  Assert.AreEqual(LHost, FWs.HostOf(A));

  TStateScreen.Veto := False;
  Assert.IsTrue(FWs.CloseHost(LHost, False));
  Pump;
  Assert.IsNull(FWs.ViewOf(LHost));
  Assert.AreEqual(0, FWs.HostOf(A));
  Assert.AreEqual(0, Integer(Length(FWs.AllScreens)));
end;

{ a sheet has the page control's colour, the tabs follow the workspace's options, and a window has a search box only for
  a command palette }
procedure TShellWorkspaceTests.Looks_SheetTabsAndSearchBox;
begin
  FWs.TabMarginStart := 0;
  var A := FWs.OpenScreen('STATE');
  var B := FWs.OpenScreen('PLAIN');
  var LGroup := FWs.Group(FWs.Tree.GroupIds[0]);
  Assert.IsNotNull(LGroup, '그룹');
  Assert.IsNotNull(LGroup.ActiveSheet, '시트');
  Assert.AreEqual(Integer(Theme('bg')), Integer(LGroup.ActiveSheet.Color), '시트의 바탕');
  Assert.AreEqual(0, LGroup.TabMarginStart);
  Assert.IsTrue(LGroup.ShowTabListButton and not LGroup.TabListOnOverflow, '열린 탭 목록 단추는 늘 있다');
  FWs.TabListButton := False;
  Assert.IsFalse(LGroup.ShowTabListButton, '이미 있는 그룹도 따른다');

  FWs.MoveScreen(B, 0, TDropSpec.NewHost(-1));
  var LWindow := FWs.WindowOf(FWs.HostOf(B));
  Assert.IsTrue(LWindow.CaptionBar.SearchBox.Visible, '팔레트가 있으면 검색 상자가 있다');
  LWindow.PaletteBox := False;
  LWindow.SingleScreen := False;
  Assert.IsFalse(LWindow.CaptionBar.SearchBox.Visible, '팔레트가 없으면 검색 상자도 없다');
  Assert.AreEqual(FWs.HostId, FWs.HostOf(A));
end;

procedure TShellWorkspaceTests.Empty_FloatingHost_AutoCloses;
begin
  var A := FWs.OpenScreen('PLAIN');
  FWs.MoveScreen(A, 0, TDropSpec.NewHost(-1));
  var LHost := FWs.HostOf(A);
  Assert.IsNotNull(FWs.WindowOf(LHost));

  // 마지막 화면을 닫아도 빈 창은 닫힌다.
  Assert.IsTrue(FWs.CloseScreen(A));
  Pump;
  Assert.IsNull(FWs.ViewOf(LHost));
  Assert.AreEqual(1, Integer(Length(FWs.HostIds)));
end;

procedure TShellWorkspaceTests.Main_CloseQuery_AsksAllHosts;
begin
  var A := FWs.OpenScreen('STATE');
  var B := FWs.OpenScreen('PLAIN');
  FWs.MoveScreen(A, 0, TDropSpec.NewHost(-1));

  TStateScreen.Veto := True;
  Assert.IsFalse(FShell.CloseQuery);
  Assert.AreEqual(2, Integer(Length(FWs.AllScreens)));
  Assert.AreNotEqual(0, FWs.HostOf(B));

  TStateScreen.Veto := False;
  Assert.IsTrue(FShell.CloseQuery);
  Assert.AreEqual(0, Integer(Length(FWs.AllScreens)));
end;

procedure TShellWorkspaceTests.Merge_WholeTreeIntoOtherHost;
begin
  var S1 := FWs.OpenScreen('STATE');
  var S2 := FWs.OpenScreen('PLAIN');
  var S3 := FWs.OpenScreen('PLAIN');
  FWs.MoveScreen(S1, 0, TDropSpec.NewHost(-1));
  var LHostA := FWs.HostOf(S1);
  var LViewA := FWs.ViewOf(LHostA);
  FWs.MoveScreen(S2, LHostA, TDropSpec.SplitGroup(LViewA.Tree.ActiveGroupId, slsRight));
  Assert.AreEqual(2, LViewA.Tree.GroupCount);
  FWs.MoveScreen(S3, 0, TDropSpec.NewHost(-1));
  var LHostB := FWs.HostOf(S3);
  var LObject := ScreenOf(S1);

  var LViewB := FWs.ViewOf(LHostB);
  Assert.IsTrue(FWs.MergeHost(LHostA, LHostB, LViewB.Tree.ActiveGroupId, sdzBottom));
  Pump;
  Assert.IsNull(FWs.ViewOf(LHostA));
  Assert.AreEqual(LHostB, FWs.HostOf(S1));
  Assert.AreEqual(LHostB, FWs.HostOf(S2));
  Assert.AreEqual(LHostB, FWs.HostOf(S3));
  Assert.AreSame(LObject, ScreenOf(S1));
  Assert.AreEqual(3, LViewB.Tree.GroupCount);
  Assert.AreEqual(3, Integer(Length(LViewB.Sheets)));
  Assert.AreEqual(3, LViewB.Tree.TabCount);
end;

procedure TShellWorkspaceTests.Drop_Resolve_StripBodyEdgesOutside;
begin
  // 그룹 둘: 1 은 왼쪽(0..400), 2 는 오른쪽(404..800). 탭 줄 높이 30.
  var LTabs1: TArray<TRect> := [TRect.Create(0, 0, 100, 30), TRect.Create(100, 0, 220, 30)];
  var LGroups: TArray<TWsGroupGeometry> := [
    TWsGroupGeometry.Make(1, TRect.Create(0, 30, 400, 600), TRect.Create(0, 0, 400, 30), LTabs1),
    TWsGroupGeometry.Make(2, TRect.Create(404, 30, 800, 600), TRect.Create(404, 0, 800, 30), nil)];
  var LAreas: TArray<TRect> := [TRect.Create(0, 0, 1920, 1040)];

  // 탭 줄 — 두 번째 탭 가운데(160) 앞이면 1, 뒤면 2. 표시선이 그 탭 왼쪽에 선다.
  var R := WorkspaceResolveDrop(7, LGroups, 1, Point(150, 10), sdzNone, True, 2, TSize.Create(400, 300), LAreas);
  Assert.AreEqual(7, R.HostId);
  Assert.AreEqual(Ord(sdkIntoGroup), Ord(R.Spec.Kind));
  Assert.AreEqual(1, R.Spec.GroupId);
  Assert.AreEqual(1, R.Spec.Index);
  Assert.AreEqual(99, R.Marker.Left);
  Assert.IsTrue(R.Preview.IsEmpty);
  R := WorkspaceResolveDrop(7, LGroups, 1, Point(210, 10), sdzNone, True, 2, TSize.Create(400, 300), LAreas);
  Assert.AreEqual(2, R.Spec.Index);
  Assert.AreEqual(219, R.Marker.Left);

  // 본문 가운데 → 탭으로, 가장자리 → 나누기(그쪽 절반 미리보기).
  R := WorkspaceResolveDrop(7, LGroups, 1, Point(200, 300), sdzNone, True, 2, TSize.Create(400, 300), LAreas);
  Assert.AreEqual(Ord(sdkIntoGroup), Ord(R.Spec.Kind));
  Assert.AreEqual(-1, R.Spec.Index);
  Assert.AreEqual(Ord(sdzCenter), Ord(R.Zone));
  Assert.IsTrue(R.Preview = TRect.Create(0, 30, 400, 600));
  R := WorkspaceResolveDrop(7, LGroups, 1, Point(780, 300), sdzNone, True, 2, TSize.Create(400, 300), LAreas);
  Assert.AreEqual(Ord(sdkSplitGroup), Ord(R.Spec.Kind));
  Assert.AreEqual(2, R.Spec.GroupId);
  Assert.AreEqual(Ord(slsRight), Ord(R.Spec.Side));
  Assert.IsTrue(R.Preview.Left > 404);
  R := WorkspaceResolveDrop(7, LGroups, 1, Point(200, 590), sdzNone, True, 2, TSize.Create(400, 300), LAreas);
  Assert.AreEqual(Ord(slsBottom), Ord(R.Spec.Side));

  // 그룹 사이(분할선 위) — 크롬 위로 보고 활성 그룹 끝에 넣는다.
  R := WorkspaceResolveDrop(7, LGroups, 2, Point(402, 300), sdzNone, True, 2, TSize.Create(400, 300), LAreas);
  Assert.AreEqual(Ord(sdkIntoGroup), Ord(R.Spec.Kind));
  Assert.AreEqual(2, R.Spec.GroupId);

  // 어느 호스트도 아니면 새 호스트 — 커서가 캡션을 잡은 자리, 작업 영역 안으로 보정.
  R := WorkspaceResolveDrop(0, nil, 0, Point(1900, 1000), sdzNone, True, 2, TSize.Create(400, 300), LAreas);
  Assert.AreEqual(0, R.HostId);
  Assert.AreEqual(Ord(sdkNewHost), Ord(R.Spec.Kind));
  Assert.AreEqual(0, R.Spec.Monitor);
  Assert.AreEqual(400, R.Spec.Bounds.Width);
  Assert.IsTrue(R.Spec.Bounds.Right <= 1920);
  Assert.IsTrue(R.Spec.Bounds.Bottom <= 1040);
end;

procedure TShellWorkspaceTests.Drop_Resolve_SplitOffAndGuideZone;
begin
  var LGroups: TArray<TWsGroupGeometry> := [
    TWsGroupGeometry.Make(3, TRect.Create(0, 30, 400, 600), TRect.Create(0, 0, 400, 30), nil)];

  // 나누기를 끈 방식(wsmTabs)에서는 가장자리도 가운데다.
  var R := WorkspaceResolveDrop(1, LGroups, 3, Point(5, 300), sdzNone, False, 2, TSize.Create(1, 1), nil);
  Assert.AreEqual(Ord(sdkIntoGroup), Ord(R.Spec.Kind));
  Assert.AreEqual(Ord(sdzCenter), Ord(R.Zone));

  // 다이아몬드 칸을 가리키면 그 칸이 이긴다(가운데에서 위 칸을 누름).
  R := WorkspaceResolveDrop(1, LGroups, 3, Point(200, 300), sdzTop, True, 2, TSize.Create(1, 1), nil);
  Assert.AreEqual(Ord(sdkSplitGroup), Ord(R.Spec.Kind));
  Assert.AreEqual(Ord(slsTop), Ord(R.Spec.Side));
  Assert.IsTrue(R.GuideBody = TRect.Create(0, 30, 400, 600));
end;

procedure TShellWorkspaceTests.Persist_LogicalRectsAndDpi;
begin
  // 144dpi 모니터의 물리 사각형 → 논리값(작업 영역 기준) → 120dpi 모니터에서 다시 키운다.
  var LB := MonitorB;
  var LLogical := WorkspaceToLogical(TRect.Create(LB.Work.Left + 150, LB.Work.Top + 300,
    LB.Work.Left + 150 + 1200, LB.Work.Top + 300 + 900), LB);
  Assert.IsTrue(LLogical = TRect.Create(100, 200, 800, 600));

  var LEntry := Default(TWsHostEntry);
  LEntry.Monitor := FAKE_B;
  LEntry.Rect := LLogical;
  var LPlace := WorkspacePlaceHost(LEntry, [MonitorA, LB]);
  Assert.AreEqual(LB.Work.Left + 150, LPlace.Left);
  Assert.AreEqual(1200, LPlace.Width);

  // 그 모니터가 사라졌다 — 주 모니터(120dpi)로, 크기는 그 배율로.
  LPlace := WorkspacePlaceHost(LEntry, [MonitorA(120)]);
  var LA := MonitorA;
  Assert.AreEqual(LA.Work.Left + 125, LPlace.Left);
  Assert.AreEqual(LA.Work.Top + 250, LPlace.Top);
  Assert.AreEqual(1000, LPlace.Width);
  Assert.AreEqual(750, LPlace.Height);
  Assert.IsTrue(LA.Work.Contains(LPlace.BoundsRect.TopLeft));
  Assert.IsTrue(LPlace.Top + LPlace.Height <= LA.Work.Bottom);

  // 문서 왕복 — 깨진 JSON 은 False, 새 판은 읽지 않는다.
  var LDoc := TWorkspaceDocument.Create;
  try
    Assert.IsFalse(LDoc.FromJson('{nope'));
    Assert.IsFalse(LDoc.FromJson('{"version":99,"hosts":[]}'));
    Assert.IsTrue(LDoc.FromJson('{"version":1,"hosts":[{"id":1,"main":true,"tree":{"group":["s:A#1"],"active":0}},' +
      '{"id":2,"tree":{"group":[]}}],"screens":{"s:A#1":{"code":"A","menuId":"m.a","state":"x"}}}'));
    Assert.AreEqual(1, Integer(LDoc.Hosts.Count), 'floating host without placement is skipped');
    Assert.AreEqual(1, Integer(LDoc.Screens.Count));
    Assert.AreEqual('m.a', LDoc.Screens[0].MenuId);
  finally
    LDoc.Free;
  end;
end;

type
  TGroupAccess = class(TWorkspaceGroup);

procedure DragTab(AGroup: TWorkspaceGroup; AFrom, ATo: Integer);
begin
  var LRects := AGroup.TabScreenRects;
  var LStart := AGroup.ScreenToClient(LRects[AFrom].CenterPoint);
  var LEnd := AGroup.ScreenToClient(LRects[ATo].CenterPoint);
  var LStep := if LEnd.X > LStart.X then 4 else -4;
  TGroupAccess(AGroup).MouseDown(mbLeft, [ssLeft], LStart.X, LStart.Y);
  var LX := LStart.X;
  while Abs(LEnd.X + 5 * LStep - LX) >= 4 do
  begin
    Inc(LX, LStep);
    TGroupAccess(AGroup).MouseMove([ssLeft], LX, LStart.Y);
  end;
  TGroupAccess(AGroup).MouseUp(mbLeft, [], LX, LStart.Y);
end;

{ the order lived on the strip alone: the next screen opened put the tabs back }
procedure TShellWorkspaceTests.Tabs_DraggedOrderStays;
begin
  var A := FWs.OpenScreen('STATE');
  FWs.OpenScreen('PLAIN');
  var LGroup := FWs.Group(FWs.Tree.GroupIds[0]);
  DragTab(LGroup, 0, 1);
  Assert.AreEqual(A, (LGroup.Tabs[1] as TWorkspaceSheet).InstanceId, 'dragged');
  Assert.AreEqual(A, FWs.Sheets[1].InstanceId, 'and in the layout');
  Assert.AreEqual(A, FWs.ActiveSheet.InstanceId, 'still in front');
  FWs.OpenScreen('PLAIN');
  Assert.AreEqual(A, (LGroup.Tabs[1] as TWorkspaceSheet).InstanceId, 'after another is opened');
end;

procedure TShellWorkspaceTests.Tabs_MoveOff;
begin
  Assert.IsTrue(FWs.TabMove and FWs.TearOff, 'both on by default');
  var A := FWs.OpenScreen('STATE');
  var B := FWs.OpenScreen('PLAIN');
  var LGroup := FWs.Group(FWs.Tree.GroupIds[0]);
  FWs.TabMove := False;
  DragTab(LGroup, 0, 1);
  Assert.AreEqual(A, (LGroup.Tabs[0] as TWorkspaceSheet).InstanceId, 'it stays');
  FWs.ExecuteCommand(WS_CMD_SPLIT_RIGHT);
  Assert.AreEqual(1, Integer(Length(FWs.Tree.GroupIds)), 'no split');

  { torn off still, by TearOff; without it no drag at all }
  var LSheet := LGroup.Tabs[1] as TWorkspaceSheet;
  Assert.IsTrue(FWs.BeginTabDrag(LGroup, LSheet, LGroup.BodyScreenRect.CenterPoint));
  FWs.TabDragCancel;
  FWs.TearOff := False;
  Assert.IsFalse(FWs.BeginTabDrag(LGroup, LSheet, LGroup.BodyScreenRect.CenterPoint));
  FWs.TearOff := True;
  FWs.ActivateScreen(B);
  FWs.ExecuteCommand(WS_CMD_MOVE_TO_NEW_WINDOW);
  Assert.AreNotEqual(FWs.HostId, FWs.HostOf(B));
  FWs.ExecuteCommand(WS_CMD_MOVE_TO_MAIN);
  Assert.AreEqual(FWs.HostId, FWs.HostOf(B), 'back to the main window');
end;

procedure TShellWorkspaceTests.NewWindow_ShowsTheWholeScreen;
begin
  FRegistry.RegisterNative('WIDE', TWideScreen);
  var A := FWs.OpenScreen('WIDE');
  FWs.OpenScreen('PLAIN');
  FWs.MoveScreen(A, 0, TDropSpec.NewHost(-1));
  var LSheet := ScreenOf(A);
  Assert.IsTrue((LSheet.Width >= 1060) and (LSheet.Height >= 700), Format('%dx%d', [LSheet.Width, LSheet.Height]));
end;

procedure TShellWorkspaceTests.Home_FirstAndFixed;
begin
  Assert.AreEqual(0, FWs.OpenHome, 'none registered');
  var LPlain := FWs.OpenScreen('PLAIN');
  FWs.RegisterHome(TStateScreen, 'Start');
  FWs.EnsureHome;
  Assert.AreEqual(2, FWs.Tree.TabCount);
  Assert.AreEqual(LPlain, FWs.ActiveSheet.InstanceId, 'the open screen stays in front');
  var LSheet := FWs.Sheets[0];
  Assert.IsTrue(LSheet.Home and LSheet.Pinned and (LSheet.Content is TStateScreen));
  Assert.AreEqual('Start', LSheet.Caption);

  var LHome := FWs.OpenHome;
  Assert.AreEqual(LSheet.InstanceId, LHome);
  Assert.AreEqual(LHome, FWs.ActiveSheet.InstanceId);
  FWs.ActivateScreen(LPlain);
  Assert.AreEqual(LHome, FWs.OpenScreen(WORKSPACE_HOME), 'by its code');
  Assert.AreEqual(LHome, FWs.Open(TLaunchSpec.ForScreen(WORKSPACE_HOME)));
  Assert.AreEqual(2, FWs.Tree.TabCount, 'only one');

  Assert.IsFalse(FWs.CloseScreen(LHome));
  FWs.ExecuteCommand(WS_CMD_CLOSE);
  Assert.AreEqual(LHome, FWs.OpenHome, 'still there');
  var LRefused := False;
  try
    FWs.MoveScreen(LHome, 0, TDropSpec.NewHost(-1));
  except
    on E: EShellError do
      LRefused := True;
  end;
  Assert.IsTrue(LRefused, 'it does not move');

  FWs.MoveScreen(LPlain, 0, TDropSpec.NewHost(-1));
  FWs.MoveScreen(LPlain, FWs.HostId, TDropSpec.IntoGroup(0, 0));
  Pump;
  Assert.IsTrue(FWs.Sheets[0].Home, 'a tab dropped before it comes after it');
  Assert.AreEqual(LPlain, FWs.ActiveSheet.InstanceId);
  Assert.IsTrue((FWs.Group(FWs.Tree.GroupIds[0]).Tabs[0] as TWorkspaceSheet).Home, 'and on the strip');

  FWs.OpenHome;
  FWs.ExecuteCommand(WS_CMD_CLOSE_OTHERS);
  Assert.AreEqual(1, FWs.Tree.TabCount);
  Assert.IsTrue(FWs.CloseQueryAll, 'the application can close');
end;

procedure TShellWorkspaceTests.Home_WithSavedLayout;
begin
  { saved before the application had a home tab: its home was a screen like the others }
  FRegistry.RegisterNative('home', TPlainScreen);
  FWs.OpenScreen('home');
  var LFront := FWs.OpenScreen('STATE');
  FWs.OpenScreen('PLAIN');
  FWs.ActivateScreen(LFront);
  var LOld := FWs.SaveLayout;

  var LJson := '';
  for var LRound := 1 to 2 do
  begin
    var LOther := NewShell([MonitorA], FRegistry);
    try
      var LWs := LOther.Workspace;
      LWs.RegisterHome(TPanel);
      LWs.EnsureHome;
      Assert.AreEqual(0, Integer(Length(LWs.RestoreLayout(if LRound = 1 then LOld else LJson))), 'no warnings');
      Assert.AreEqual(3, LWs.Tree.TabCount, 'round ' + IntToStr(LRound));
      Assert.AreEqual(1, Integer(Length(LWs.Tree.GroupIds)), 'no split');
      Assert.IsTrue(LWs.Sheets[0].Home);
      Assert.AreNotEqual('', LWs.Sheets[0].Caption);
      Assert.AreEqual('STATE', LWs.ActiveSheet.ScreenId);
      LJson := LWs.SaveLayout;
      Assert.IsFalse(LJson.Contains('h:home'), 'the home tab is not saved');
    finally
      LOther.Free;
      Pump;
    end;
  end;
end;

procedure TShellWorkspaceTests.Persist_ActiveTab_ComesBack;
begin
  FWs.OpenScreen('PLAIN');
  var LFront := FWs.OpenScreen('STATE');
  FWs.OpenScreen('PLAIN');
  FWs.ActivateScreen(LFront);
  var LJson := FWs.SaveLayout;

  var LOther := NewShell([MonitorA], FRegistry);
  try
    LOther.Workspace.RestoreLayout(LJson);
    var LTree := LOther.Workspace.Tree;
    Assert.AreEqual(3, LTree.TabCount);
    Assert.AreEqual(1, LTree.FindGroup(LTree.ActiveGroupId).ActiveIndex, 'the tab that was in front');
    Assert.AreEqual('STATE', LOther.Workspace.ActiveSheet.ScreenId);
  finally
    LOther.Free;
    Pump;
  end;
end;

procedure TShellWorkspaceTests.Persist_RoundTrip_MissingMonitorAndFailedScreen;
begin
  FRegistry.RegisterNative('GONE', TPlainScreen);
  var LMain := FWs.OpenScreen('PLAIN');
  var LGone := FWs.OpenScreen('GONE');
  var LState := FWs.OpenScreen('STATE');
  (ScreenOf(LState) as TStateScreen).Memo.Text := 'persist me';
  var LB := MonitorB;
  // 144dpi 모니터 B 에 떠 있는 창 — 900x600 물리.
  var LHost := FWs.NewHost(1, TRect.Create(LB.Work.Left + 150, LB.Work.Top + 150,
    LB.Work.Left + 150 + 900, LB.Work.Top + 150 + 600));
  FWs.MoveScreen(LState, LHost, TDropSpec.IntoGroup(0, -1));
  Assert.AreNotEqual(0, LMain);
  Assert.AreNotEqual(0, LGone);

  var LJson := FWs.SaveLayout;
  var LDoc := TWorkspaceDocument.Create;
  try
    Assert.IsTrue(LDoc.FromJson(LJson));
    Assert.AreEqual(2, Integer(LDoc.Hosts.Count));
    Assert.AreEqual(2, Integer(LDoc.Monitors.Count));
    Assert.AreEqual(FAKE_B, LDoc.Hosts[1].Monitor);
    var LRect := LDoc.Hosts[1].Rect;
    Assert.AreEqual('100,100,600,400', Format('%d,%d,%d,%d', [LRect.Left, LRect.Top, LRect.Right, LRect.Bottom]), 'logical rect');
    Assert.AreEqual(3, Integer(LDoc.Screens.Count));
  finally
    LDoc.Free;
  end;

  // 새 실행 — 모니터 B 가 없고 주 모니터는 120dpi, GONE 화면은 등록되지 않았다.
  var LRegistry := TScreenRegistry.CreateIsolated;
  LRegistry.RegisterNative('STATE', TStateScreen);
  LRegistry.RegisterNative('PLAIN', TPlainScreen);
  var LOther := NewShell([MonitorA(120)], LRegistry);
  try
    var LNotifier := TCountingNotifier.Create;
    var LKeep: IWorkspaceNotifier := LNotifier;
    LOther.Workspace.AddNotifier(LKeep);
    var LWarnings := LOther.Workspace.RestoreLayout(LJson);
    Assert.AreEqual(1, Integer(Length(LWarnings)), string.Join('|', LWarnings));
    Assert.IsTrue(Pos('GONE', LWarnings[0]) > 0);
    Assert.AreEqual(1, LNotifier.Restored);

    var LIds := LOther.Workspace.HostIds;
    Assert.AreEqual(2, Integer(Length(LIds)));
    Assert.AreEqual(1, LOther.Workspace.Tree.TabCount, 'failed screen left no tab');
    var LFloat := LOther.Workspace.ViewOf(LIds[1]);
    Assert.AreEqual(1, Integer(Length(LFloat.Sheets)));
    var LRestored := LFloat.Sheets[0].Content as TStateScreen;
    Assert.AreEqual('persist me', LRestored.Memo.Lines[0]);

    // 자리: 주 모니터로 옮겨 120dpi 로 키웠다(논리 100,100,600x400 → 125,125,750x500).
    var LPlace := LOther.Workspace.GetPlacement(LIds[1]);
    var LA := MonitorA;
    Assert.AreEqual(LA.Work.Left + 125, LPlace.Left);
    Assert.AreEqual(LA.Work.Top + 125, LPlace.Top);
    Assert.AreEqual(750, LPlace.Width);
    Assert.AreEqual(500, LPlace.Height);
  finally
    LOther.Free;
    Pump;
  end;
end;

procedure TShellWorkspaceTests.Modal_Screen_RefusesMove;
begin
  var A := FWs.OpenScreen('STATE');
  var LSheet := FWs.ViewOf(FWs.HostId).Sheets[0];
  Assert.IsFalse(FWs.ScreenHasModal(A));

  // 호스트가 주인인 모달 — 호스트 창이 꺼지고 그것이 주인인 창이 떠 있다(띄우되 활성화하지 않는다).
  var LDialog := TForm.CreateNew(nil);
  try
    LDialog.Position := poDesigned;
    LDialog.SetBounds(-21000, -21000, 200, 100);
    LDialog.PopupMode := pmExplicit;
    LDialog.PopupParent := FShell;
    LDialog.HandleNeeded;
    ShowWindow(LDialog.Handle, SW_SHOWNOACTIVATE);
    EnableWindow(FShell.Handle, False);
    try
      Assert.IsTrue(FWs.ScreenHasModal(A));
      var LMove: TProc :=
        procedure
        begin
          FWs.MoveScreen(A, 0, TDropSpec.NewHost(-1));
        end;
      Assert.WillRaise(LMove, EShellError);
      Assert.IsFalse(FWs.BeginTabDrag(FWs.Group(FWs.Tree.ActiveGroupId), LSheet, Point(-20000, -20000)));
      Assert.AreEqual(FWs.HostId, FWs.HostOf(A));
      Assert.AreEqual(1, Integer(Length(FWs.HostIds)), 'no host was created');
    finally
      EnableWindow(FShell.Handle, True);
    end;
  finally
    LDialog.Free;
  end;

  Assert.IsFalse(FWs.ScreenHasModal(A));
  FWs.MoveScreen(A, 0, TDropSpec.NewHost(-1));
  Assert.AreNotEqual(FWs.HostId, FWs.HostOf(A));
end;

procedure TShellWorkspaceTests.Commands_RegisteredAndWork;
begin
  var LScope := (FShell as ICommandScope).CommandScope;
  for var LName in [WS_CMD_MOVE_TO_NEW_WINDOW, WS_CMD_MOVE_TO_MAIN, WS_CMD_MOVE_TO_NEXT_WINDOW,
    WS_CMD_FOCUS_NEXT_WINDOW, WS_CMD_FOCUS_MAIN, WS_CMD_SPLIT_RIGHT, WS_CMD_SPLIT_DOWN,
    WS_CMD_FOCUS_GROUP_LEFT, WS_CMD_FOCUS_GROUP_RIGHT, WS_CMD_FOCUS_GROUP_UP, WS_CMD_FOCUS_GROUP_DOWN,
    WS_CMD_MERGE_ALL, WS_CMD_CLOSE, WS_CMD_CLOSE_OTHERS, WS_CMD_NEXT, WS_CMD_PREV] do
  begin
    var LCmd := LScope.Get(LName);
    Assert.IsNotNull(LCmd, LName);
    Assert.AreNotEqual('', LCmd.Caption, LName + ' has a palette caption');
  end;

  Assert.AreEqual('Ctrl+Shift+N', LScope.Get(WS_CMD_MOVE_TO_NEW_WINDOW).Shortcut);
  Assert.AreEqual('Ctrl+Shift+M', LScope.Get(WS_CMD_MOVE_TO_MAIN).Shortcut);

  var A := FWs.OpenScreen('PLAIN');
  var B := FWs.OpenScreen('PLAIN');
  var C := FWs.OpenScreen('STATE');
  Assert.AreEqual(C, FWs.ActiveInstance);

  // 다음·이전 화면 — 모든 호스트를 차례로 돈다.
  Assert.IsTrue(FWs.ExecuteCommand(WS_CMD_NEXT));
  Assert.AreEqual(A, FWs.ActiveInstance);
  Assert.IsTrue(FWs.ExecuteCommand(WS_CMD_PREV));
  Assert.AreEqual(C, FWs.ActiveInstance);

  // 나누기 → 그룹 둘.
  LScope.Execute(WS_CMD_SPLIT_RIGHT);
  Assert.AreEqual(2, FWs.Tree.GroupCount);

  // 새 창으로 → 메인으로.
  Assert.IsTrue(FWs.ExecuteCommand(WS_CMD_MOVE_TO_NEW_WINDOW));
  var LHost := FWs.HostOf(C);
  Assert.AreNotEqual(FWs.HostId, LHost);
  Assert.AreEqual(LHost, FWs.ActiveHostId);
  Assert.IsTrue(FWs.ExecuteCommand(WS_CMD_MOVE_TO_MAIN));
  Pump;
  Assert.AreEqual(FWs.HostId, FWs.HostOf(C));
  Assert.IsNull(FWs.ViewOf(LHost));

  // 모두 합치기.
  FWs.MoveScreen(A, 0, TDropSpec.NewHost(-1));
  FWs.MoveScreen(B, 0, TDropSpec.NewHost(-1));
  Assert.AreEqual(3, Integer(Length(FWs.HostIds)));
  Assert.IsTrue(FWs.ExecuteCommand(WS_CMD_MERGE_ALL));
  Pump;
  Assert.AreEqual(1, Integer(Length(FWs.HostIds)));
  Assert.AreEqual(3, Integer(Length(FWs.AllScreens)));

  // 다른 화면 닫기.
  FWs.ActivateScreen(B);
  Assert.IsTrue(FWs.ExecuteCommand(WS_CMD_CLOSE_OTHERS));
  Assert.AreEqual(1, Integer(Length(FWs.AllScreens)));
  Assert.AreEqual(FWs.HostId, FWs.HostOf(B));
  Assert.IsFalse(FWs.ExecuteCommand('window.nope'));
end;

procedure TShellWorkspaceTests.Service_RegisteredAndNotifies;
var
  LService: IWorkspaceServices;
begin
  Assert.IsTrue(FShell.Services.Supports(IWorkspaceServices, LService));
  var LNotifier := TCountingNotifier.Create;
  var LKeep: IWorkspaceNotifier := LNotifier;
  var LIndex := LService.AddNotifier(LKeep);

  var A := LService.Open(TLaunchSpec.ForScreen('STATE'));
  Assert.AreNotEqual(0, A);
  Assert.AreEqual(A, LService.ActiveScreen);
  var LHost := LService.NewHost(0, TRect.Empty);
  Assert.AreEqual(2, LService.HostCount);
  Assert.IsFalse(LHost.IsMain);
  LService.MoveScreen(A, LHost, TDropSpec.IntoGroup(0, -1));
  Assert.AreEqual(LHost.Id, LService.HostOf(A).Id);
  Assert.AreEqual(1, Integer(Length(LHost.Screens)));
  Assert.AreEqual(1, Integer(Length(LService.Screens(True))));

  Assert.AreEqual(1, LNotifier.Created);
  Assert.AreEqual(1, LNotifier.Moved);
  Assert.IsTrue(LNotifier.Activated >= 1);

  Assert.IsTrue(LHost.Close);
  Pump;
  Assert.AreEqual(1, LNotifier.Closed);
  Assert.AreEqual(1, LService.HostCount);
  Assert.IsTrue(LService.GetHost(0).IsMain);
  // 인스턴스 수는 모든 호스트를 센다(패키지 교체가 쓴다).
  Assert.AreEqual(1, FWs.CountScreens('STATE'));
  LService.RemoveNotifier(LIndex);
end;

procedure TShellWorkspaceTests.DialogOwner_FollowsActiveHost;
begin
  var A := FWs.OpenScreen('PLAIN');
  FWs.MoveScreen(A, 0, TDropSpec.NewHost(-1));
  var LHost := FWs.HostOf(A);
  FWs.ActivateHost(LHost);
  Assert.AreSame(TObject(FWs.WindowOf(LHost)), TObject(ActiveHostWindow()));
end;

procedure TShellWorkspaceTests.Routing_RequestReachesMovedScreen;
begin
  var A := FWs.OpenScreen('STATE');
  FWs.MoveScreen(A, 0, TDropSpec.NewHost(-1));
  FWs.Shell.Request(A, 'PING');
  Assert.AreEqual(1, (ScreenOf(A) as TStateScreen).Pinged);
  Assert.AreEqual(FWs.HostOf(A), FWs.Shell.WindowOf(A), 'core window = workspace host');
end;
procedure TShellWorkspaceTests.AddOnLink_ClosesModuleScreensInAllHosts;
begin
  var A := FWs.OpenScreen('STATE');
  var B := FWs.OpenScreen('PLAIN');
  FWs.MoveScreen(A, 0, TDropSpec.NewHost(-1));
  var LHost := FWs.HostOf(A);
  Assert.AreEqual(2, FWs.CountModuleScreens(HInstance));
  Assert.AreEqual(0, FWs.CountModuleScreens(HInstance + 1));

  // 잔여물 검사의 뿌리 — 메인과 떠 있는 창.
  var LRoots := FWs.AddOnLink.HostRoots;
  Assert.AreEqual(2, Integer(Length(LRoots)));
  Assert.AreSame(TObject(FShell), TObject(LRoots[0]));
  Assert.AreSame(TObject(FWs.WindowOf(LHost)), TObject(LRoots[1]));

  // 하나라도 거부하면 아무것도 닫지 않는다.
  TStateScreen.Veto := True;
  Assert.IsFalse(FWs.AddOnLink.CloseModuleScreens(HInstance, 'test'));
  Assert.AreEqual(2, Integer(Length(FWs.AllScreens)));

  TStateScreen.Veto := False;
  Assert.IsTrue(FWs.AddOnLink.CloseModuleScreens(HInstance, 'test'));
  Pump;
  Assert.AreEqual(0, Integer(Length(FWs.AllScreens)));
  Assert.AreEqual(0, FWs.HostOf(B));
  Assert.IsNull(FWs.ViewOf(LHost), 'emptied floating host closed');
end;
{$ENDREGION}

{$REGION 'open modes'}
procedure TShellWorkspaceTests.Open_Standalone_SingleScreenWindow;
begin
  var LSpec := TLaunchSpec.ForScreen('STATE');
  LSpec.OpenMode := somStandalone;
  var A := FWs.Open(LSpec);
  Assert.IsTrue(A > 0, '열렸다');
  var LHost := FWs.HostOf(A);
  Assert.AreNotEqual(FWs.HostId, LHost, '메인이 아니라 따로 선 창');
  var LView := FWs.ViewOf(LHost);
  Assert.IsTrue(LView.SingleScreen, '화면 하나만 담는 호스트');
  Assert.IsTrue(FWs.WindowOf(LHost).SingleScreen, '창도 일반 창 모양');
  for var LSheet in LView.Sheets do
  begin
    Assert.IsTrue((LSheet.Owner is TWorkspaceGroup) or (LSheet.Parent is TWorkspaceGroup), '시트는 그룹 안');
    Assert.IsTrue(TWorkspaceGroup(LSheet.Parent).TabStyle = tsNone, '탭 줄이 없다');
  end;

  // 닫으면 화면도 닫힌다 — 메인으로 돌려보내지 않는다.
  Assert.IsTrue(FWs.CloseHost(LHost));
  Pump;
  Assert.IsNull(FWs.ViewOf(LHost));
  Assert.AreEqual(0, FWs.HostOf(A), '화면이 닫혔다');
end;

procedure TShellWorkspaceTests.Open_Dialog_ClosesThroughModalPath;
var
  LSeen: TWorkspaceWindow;
begin
  LSeen := nil;
  FWs.ModalRunner :=
    procedure(AWindow: TWorkspaceWindow)
    begin
      LSeen := AWindow;
      // 모달 고리 안에서 사용자가 창을 닫은 것과 같은 길.
      FWs.CloseHost(AWindow.HostId);
    end;
  try
    var LSpec := TLaunchSpec.ForScreen('PLAIN');
    LSpec.OpenMode := somDialog;
    var A := FWs.Open(LSpec);
    Assert.IsTrue(A > 0, '열렸다');
    Assert.IsNotNull(LSeen, '모달로 띄웠다');
    Assert.AreEqual(0, FWs.HostOf(A), '닫히고 나서 돌아온다');
    Assert.AreEqual(1, Integer(Length(FWs.HostIds)), '모달 창은 남지 않는다');
  finally
    FWs.ModalRunner := nil;
  end;
end;

procedure TShellWorkspaceTests.Open_NamedHost_OnSubForm;
begin
  var LSub := TForm.CreateNew(nil);
  try
    var LView := TWorkspaceHostView.Create(LSub);
    LView.Parent := LSub;
    LView.Align := alClient;
    LView.HostName := 'desk';
    Assert.IsTrue(FWs.RegisterHostView(LView) > 0, '서브 폼의 호스트가 이어진다');

    var LSpec := TLaunchSpec.ForScreen('STATE');
    LSpec.Host := 'desk';
    var A := FWs.Open(LSpec);
    Assert.AreEqual(LView.HostId, FWs.HostOf(A), '이름으로 그 호스트에 얹는다');
    Assert.AreSame(TObject(LSub), TObject(FWs.HostFormOf(LView.HostId)), '호스트 폼은 서브 폼');
    var LObject := ScreenOf(A);
    var LDeskId := LView.HostId;

    FreeAndNil(LSub);
    Pump;
    Assert.IsNull(FWs.ViewOf(LDeskId), '폼이 풀리면 호스트가 떨어진다');
    Assert.AreEqual(FWs.HostId, FWs.HostOf(A), '화면은 메인으로 돌아온다');
    Assert.AreSame(LObject, ScreenOf(A), '다시 만들지 않는다');
  finally
    LSub.Free;
  end;
end;

procedure TShellWorkspaceTests.Open_UnknownHost_Refused;
begin
  var LSpec := TLaunchSpec.ForScreen('STATE');
  LSpec.Host := 'nowhere';
  Assert.AreEqual(0, FWs.Open(LSpec), '없는 호스트 이름은 열지 않는다');
  LSpec.Host := 'main';
  var A := FWs.Open(LSpec);
  Assert.AreEqual(FWs.HostId, FWs.HostOf(A), 'main 은 메인 창');
end;

procedure TShellWorkspaceTests.TearOff_LoneScreen_LooksLikeNormalWindow;

  function StyleOf(AInstance: Integer): TTabStyle;
  begin
    var LView := FWs.ViewOf(FWs.HostOf(AInstance));
    for var LSheet in LView.Sheets do
    begin
      if LSheet.InstanceId = AInstance then
      begin
        Exit(TWorkspaceGroup(LSheet.Parent).TabStyle);
      end;
    end;

    Result := tsLine;
  end;

begin
  var A := FWs.OpenScreen('STATE');
  var B := FWs.OpenScreen('PLAIN');
  Assert.IsTrue(StyleOf(A) <> tsNone, '메인은 탭 줄이 있다');

  var LForeground := GetForegroundWindow;
  FWs.MoveScreen(A, 0, TDropSpec.NewHost(-1));
  var LHost := FWs.HostOf(A);
  Pump;
  Assert.AreEqual(NativeUInt(LForeground), NativeUInt(GetForegroundWindow), '떼어 낸 창이 포커스를 빼앗지 않는다');
  Assert.IsTrue(StyleOf(A) = tsNone, '떼어 낸 화면 하나 — 탭 줄 없이 일반 폼처럼');
  var LContent := ScreenOf(A) as TWinControl;
  var LSheetDiag := LContent.Parent;
  var LGroupDiag := LSheetDiag.Parent as TWorkspaceGroup;
  var LWinDiag := FWs.WindowOf(LHost);
  Assert.IsTrue(LContent.Showing, Format('내용이 보인다 — win.visible=%s win.showing=%s group.visible=%s group.showing=%s sheet.visible=%s sheet.showing=%s active=%s content.visible=%s rect=%d,%d,%d,%d',
    [BoolToStr(LWinDiag.Visible, True), BoolToStr(LWinDiag.Showing, True), BoolToStr(LGroupDiag.Visible, True), BoolToStr(LGroupDiag.Showing, True),
    BoolToStr(LSheetDiag.Visible, True), BoolToStr(LSheetDiag.Showing, True), BoolToStr(LGroupDiag.ActivePage = LSheetDiag, True),
    BoolToStr(LContent.Visible, True), LContent.Left, LContent.Top, LContent.Width, LContent.Height]));
  Assert.IsTrue((LContent.Width > 0) and (LContent.Height > 0), '내용에 크기가 있다');

  FWs.MoveScreen(B, LHost, TDropSpec.IntoGroup(0, -1));
  Pump;
  Assert.IsTrue(StyleOf(A) <> tsNone, '둘이 되면 탭 줄이 돌아온다');

  FWs.MoveScreen(B, FWs.HostId, TDropSpec.IntoGroup(0, -1));
  Pump;
  Assert.IsTrue(StyleOf(A) = tsNone, '다시 하나면 감춘다');
end;

procedure TShellWorkspaceTests.Open_ActivateExisting_AcrossHosts;
begin
  var A := FWs.OpenScreen('STATE');
  FWs.MoveScreen(A, 0, TDropSpec.NewHost(-1));
  var LSpec := TLaunchSpec.ForScreen('STATE');
  LSpec.ActivateExisting := True;
  Assert.AreEqual(A, FWs.Open(LSpec), '떠 있는 창의 같은 화면을 앞으로');
  LSpec.ActivateExisting := False;
  Assert.AreNotEqual(A, FWs.Open(LSpec), '끄면 새로 연다');
end;
{$ENDREGION}

initialization
  RegisterTest(TShellWorkspaceTests);

end.
