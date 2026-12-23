unit ShellSidebarTests;

// 사이드바 판 되돌리기 — 판이 워크벤치에서 정말 빠지고(판·도크 패널·명령), 그 판을 담은 옛 배치를 다시 읽어도 깨지지
// 않고, 같은 ID 로 다시 더할 수 있다. 워크벤치 RemovePanel 도 직접 본다.
//
// 주의: 이 유닛은 워크스페이스 유닛을 쓰지 않는다 — 셸 폼·사이드바 서비스만으로 되돌리기의 결과를 본다.
// 주의: 폼을 띄우지 않으므로 판의 「보임」은 묻지 않는다(도크 패널의 보임은 실제 창이 보여야 참이다).

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Panel,
  fpcunit,
  testregistry,
  ShellAssert,
  AppShell.Host;
{$ENDREGION}

type
  /// 시험용 셸 — 배치를 읽고 쓰지 않고 화면 밖에 둔다.
  TRemoveShell = class(TShellForm)
  protected
    procedure InitializeNewForm; override;
  end;

  TShellSidebarRemoveTests = class(TTestCase)
  private
    FShell: TRemoveShell;
    procedure ClearSection;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Revoke_RemovesPanel_AndOldLayoutReloads;
    procedure Workbench_RemovePanel_ThenReloadAndReAdd;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Commands,
  Vcl.CommandManager,
  System.Settings,
  Vcl.Workbench,
  AppShell.Api.Contrib,
  AppShell.Api.Services,
  AppShell.Api.Vcl;
{$ENDREGION}

const
  SECTION = 'test.shell.sidebarremove';

procedure TRemoveShell.InitializeNewForm;
begin
  inherited;
  ShellOptions.PersistLayout := False;
  Position := poDesigned;
  SetBounds(-20000, -20000, 1000, 700);
end;

procedure TShellSidebarRemoveTests.ClearSection;
begin
  TAppConfig.Default.Delete(SECTION);
end;

procedure TShellSidebarRemoveTests.SetUp;
begin
  ClearSection;
  FShell := TRemoveShell.CreateNew(nil);
  FShell.HandleNeeded;
end;

procedure TShellSidebarRemoveTests.TearDown;
begin
  FreeAndNil(FShell);
  ClearSection;
end;

procedure TShellSidebarRemoveTests.Revoke_RemovesPanel_AndOldLayoutReloads;
begin
  var LSidebar := FShell.ServiceHost.Sidebar;
  var LBench := FShell.Workbench;
  var LCount := LBench.PanelCount;
  var LToken := LSidebar.AddPage(TPageDef.Make('t.extra', 'Extra', 'list-bullet', spaLeft),
    TViewFactory.FromClass(TPanel));
  LSidebar.Show('t.extra');
  Assert.AreEqual(LCount + 1, LBench.PanelCount);

  // 판이 보이는 배치를 적어 둔다.
  LBench.SettingsSection := SECTION;
  LBench.SaveLayout;

  LToken.Revoke;
  Assert.IsNull(LBench.FindPanel('t.extra'), 'panel object is gone');
  Assert.AreEqual(LCount, LBench.PanelCount);
  Assert.IsNull(FShell.CommandScope.Get('view.panel.t.extra'), 'panel command is gone');
  for var LId in LSidebar.Pages do
  begin
    Assert.AreNotEqual('t.extra', LId);
  end;

  // 사라진 판을 담은 옛 배치를 읽어도 깨지지 않고, 판이 되살아나지 않는다.
  LBench.LoadLayout;
  Assert.IsNull(LBench.FindPanel('t.extra'));
  Assert.AreEqual(LCount, LBench.PanelCount);

  // 같은 ID 로 다시 더할 수 있다.
  LToken := LSidebar.AddPage(TPageDef.Make('t.extra', 'Extra 2', 'list-bullet', spaRight),
    TViewFactory.FromClass(TPanel));
  LSidebar.Show('t.extra');
  Assert.AreEqual('Extra 2', LBench.FindPanel('t.extra').Caption);
  LToken.Revoke;
  Assert.IsNull(LBench.FindPanel('t.extra'));
end;

procedure TShellSidebarRemoveTests.Workbench_RemovePanel_ThenReloadAndReAdd;
begin
  var LBench := FShell.Workbench;
  LBench.AddPanel('w.a', 'A', '', waLeft);
  LBench.AddPanel('w.b', 'B', '', waLeft);
  LBench.AddPanel('w.c', 'C', '', waRight);
  LBench.ResetLayout;
  LBench.ShowPanel('w.b');
  LBench.SettingsSection := SECTION;
  LBench.SaveLayout;
  var LCount := LBench.PanelCount;

  Assert.IsTrue(LBench.RemovePanel('w.b'));
  Assert.IsFalse(LBench.RemovePanel('w.b'));
  Assert.AreEqual(LCount - 1, LBench.PanelCount);
  Assert.IsNull(LBench.FindPanel('w.b'));

  LBench.LoadLayout;
  Assert.IsNull(LBench.FindPanel('w.b'));
  LBench.ShowPanel('w.a');

  var LPanel := LBench.AddPanel('w.b', 'B again', '', waRight);
  LBench.ShowPanel('w.b');
  Assert.AreSame(LPanel, LBench.FindPanel('w.b'));

  // 다시 더한 판을 담은 배치를 적은 뒤 빼도 되읽기가 깨지지 않는다.
  LBench.SaveLayout;
  Assert.IsTrue(LBench.RemovePanel('w.b'));
  LBench.LoadLayout;
  Assert.IsNull(LBench.FindPanel('w.b'));
end;

initialization
  RegisterTest(TShellSidebarRemoveTests);

end.
