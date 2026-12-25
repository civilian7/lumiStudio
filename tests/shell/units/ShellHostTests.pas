unit ShellHostTests;

// 표준 셸 폼(TShellForm) — 코드·.dfm 으로 짓기, 서비스 등록·해제, 기여의 출입, 배치 왕복, F6 차례, 표준 상태 패널,
// 팔레트 공급자, DPI.

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Vcl.WinControls,
  Vcl.WinForms,
  fpcunit,
  testregistry,
  ShellAssert,
  Vcl.Bar,
  Vcl.Workbench,
  AppShell.Api,
  AppShell.Api.Contrib,
  AppShell.Api.Services,
  AppShell.Api.Vcl,
  AppShell.Host,
  AppShell.Host.Services;
{$ENDREGION}

type
  /// 시험용 셸 — 배치 절·저장 여부를 클래스 변수로 받고, 메뉴에 슬롯을 두고, 좌·우 판을 하나씩 둔다.
  TProbeShell = class(TShellForm)
  protected
    procedure BuildMenus; override;
    procedure ConfigureShellEx(const AShell: IShellBuilder2); override;
    procedure InitializeNewForm; override;
  public
    class var Persist: Boolean;
    class var Section: string;
    class var Standard: TShellStandardPanels;
    class var UseStandard: Boolean;
    class var WithPages: Boolean;
    class var NoPalette: Boolean;
  end;

  /// .dfm 글을 읽어 짓는 셸 — 생성자 안에서 읽으므로 AfterConstruction 의 BuildFrame 이 읽은 부분을 잇는다.
  TDfmShell = class(TShellForm)
  public
    constructor Create(AOwner: TComponent); override;
  end;

  TShellHostTests = class(TTestCase)
  private
    FShell: TShellForm;
    procedure ClearSection(const ASection: string);
    function  NewProbe(APersist: Boolean = False; APages: Boolean = True): TProbeShell;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Code_BuildsAllParts;
    procedure WindowPosition_NothingSaved_IsTheForms;
    procedure BuildFrame_SecondCall_DoesNothing;
    procedure Dfm_LinkedPartsAreUsed;
    procedure Services_RegisteredThenUnregistered;
    procedure Contributions_AppearAndVanishOnRevoke;
    procedure Contributions_RevokeOwner_OnlyThatAddOn;
    procedure Commands_SameIdStacks_AppCommandNotOverridden;
    procedure Layout_RoundTrip_ExtentRailCollapsedBars;
    procedure Layout_PersistOff_NoReadNoWrite;
    procedure Layout_Reset_RestoresDefaults;
    procedure F6_CyclesPartsInOrder;
    procedure F6_SkipsCollapsedArea;
    procedure SidebarCommand_TogglesAndChecks;
    procedure Status_StandardPanels;
    procedure Status_BuilderNarrowsStandardPanels;
    procedure Palette_ProviderItems;
    procedure Palette_Off_NoBoxNoCommand;
    procedure Palette_FirstCharAtOnce_RestDebounced;
    procedure Dpi_SidebarWidthStaysLogical;
    procedure Theme_NotifierFires;
    procedure Settings_AddOnSection;
    procedure InfoBar_AppearsAndVanishes;
    procedure Caption_SetLater_ShowsInCaptionBar;
    procedure Workspace_TabOptions;
    procedure Palette_CategoryDetailAndInitials;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  AppShell.Intf,
  Vcl.Edit,
  Vcl.WinXCtrls,
  Vcl.BarContainer,
  Vcl.Commands,
  Vcl.CommandManager,
  Vcl.CommandList,
  Vcl.CommandView,
  System.Json,
  System.JsonHelpers,
  Vcl.Panel,
  System.Settings,
  Vcl.StatusBar,
  Vcl.Themes,
  System.Value,
  AppShell.Host.Layout,
  AppShell.Host.Rail;
{$ENDREGION}

const
  TEST_SECTION = 'test.shellhost';
  ADDON_ID = 'test.addon';

  DFM_TEXT =
    'object DfmShell: TDfmShell'#13#10 +
    '  Left = -20000'#13#10 +
    '  Top = -20000'#13#10 +
    '  Height = 600'#13#10 +
    '  Width = 900'#13#10 +
    '  Commands = clMain'#13#10 +
    '  MenuBar = mbMain'#13#10 +
    '  ShellOptions.LayoutSection = ''test.shellhost.dfm'''#13#10 +
    '  ShellOptions.PersistLayout = False'#13#10 +
    '  StatusBar = sbMain'#13#10 +
    '  ToolBars = bcMain'#13#10 +
    '  Workbench = wbMain'#13#10 +
    '  object mbMain: TMenuBar'#13#10 +
    '    Left = 0'#13#10 +
    '    Top = 0'#13#10 +
    '    Width = 300'#13#10 +
    '    Height = 24'#13#10 +
    '    TabOrder = 0'#13#10 +
    '  end'#13#10 +
    '  object bcMain: TBarContainer'#13#10 +
    '    Left = 0'#13#10 +
    '    Top = 0'#13#10 +
    '    Width = 900'#13#10 +
    '    Height = 34'#13#10 +
    '    Bands = <'#13#10 +
    '      item'#13#10 +
    '        Bar = tbFile'#13#10 +
    '      end>'#13#10 +
    '    TabOrder = 1'#13#10 +
    '    object tbFile: TToolBar'#13#10 +
    '      Left = 0'#13#10 +
    '      Top = 0'#13#10 +
    '      Width = 200'#13#10 +
    '      Height = 30'#13#10 +
    '      TabOrder = 0'#13#10 +
    '    end'#13#10 +
    '  end'#13#10 +
    '  object wbMain: TWorkbench'#13#10 +
    '    Left = 0'#13#10 +
    '    Top = 34'#13#10 +
    '    Width = 900'#13#10 +
    '    Height = 500'#13#10 +
    '    Align = alClient'#13#10 +
    '    TabOrder = 2'#13#10 +
    '    object wbpNav: TWorkbenchPanel'#13#10 +
    '      IconName = ''list-bullet'''#13#10 +
    '      PanelId = ''nav'''#13#10 +
    '    end'#13#10 +
    '    object wbpProps: TWorkbenchPanel'#13#10 +
    '      DefaultArea = waRight'#13#10 +
    '      PanelId = ''props'''#13#10 +
    '    end'#13#10 +
    '  end'#13#10 +
    '  object sbMain: TStatusBar'#13#10 +
    '    Left = 0'#13#10 +
    '    Top = 576'#13#10 +
    '    Width = 900'#13#10 +
    '    Height = 24'#13#10 +
    '  end'#13#10 +
    '  object clMain: TCommandList'#13#10 +
    '    Left = 8'#13#10 +
    '    Top = 8'#13#10 +
    '  end'#13#10 +
    'end'#13#10;

type
  TTestPanelView = class(TPanel);

  TTestProvider = class(TInterfacedObject, IPaletteProvider)
  public
    Invoked: string;
    function  Name: string;
    function  Search(const AQuery: string; AMaxCount: Integer): TArray<TPaletteItem>;
    procedure Invoke(const AItem: TPaletteItem);
  end;

  { 받은 검색어를 차례로 적는 공급자 — 팔레트가 글자마다 검색하는지 센다. }
  TCountingProvider = class(TInterfacedObject, IPaletteProvider)
  public
    Queries: TList<string>;
    constructor Create;
    destructor Destroy; override;
    function  Name: string;
    function  Search(const AQuery: string; AMaxCount: Integer): TArray<TPaletteItem>;
    procedure Invoke(const AItem: TPaletteItem);
    function  NonEmpty: TArray<string>;
  end;

  { 한글 이름·설명을 가진 항목을 내는 공급자. }
  TKoreanProvider = class(TInterfacedObject, IPaletteProvider)
  public
    function  Name: string;
    function  Search(const AQuery: string; AMaxCount: Integer): TArray<TPaletteItem>;
    procedure Invoke(const AItem: TPaletteItem);
  end;

  TTestThemeNotifier = class(TInterfacedObject, IThemeNotifier)
  public
    Calls: Integer;
    LastName: string;
    procedure Destroyed;
    procedure ThemeChanged(const AThemeName: string);
  end;

function TKoreanProvider.Name: string;
begin
  Result := '화면';
end;

function TKoreanProvider.Search(const AQuery: string; AMaxCount: Integer): TArray<TPaletteItem>;
begin
  // 이름에 점이 든 ID — 대리 명령의 이름에서 분류를 따면 이것이 화면에 나온다.
  Result := [TPaletteItem.Make('sales.SA0100', '판매 입력', '영업 > SA0100'), TPaletteItem.Make('base.BA0100', '거래처 조회')];
end;

procedure TKoreanProvider.Invoke(const AItem: TPaletteItem);
begin
  // 시험에서는 할 일이 없다.
end;

function TTestProvider.Name: string;
begin
  Result := 'Recent';
end;

function TTestProvider.Search(const AQuery: string; AMaxCount: Integer): TArray<TPaletteItem>;
begin
  Result := [TPaletteItem.Make('a', 'Alpha screen'), TPaletteItem.Make('b', 'Beta screen')];
end;

procedure TTestProvider.Invoke(const AItem: TPaletteItem);
begin
  Invoked := AItem.Id;
end;

constructor TCountingProvider.Create;
begin
  inherited Create;
  Queries := TList<string>.Create;
end;

destructor TCountingProvider.Destroy;
begin
  Queries.Free;
  inherited;
end;

function TCountingProvider.Name: string;
begin
  Result := 'Count';
end;

function TCountingProvider.Search(const AQuery: string; AMaxCount: Integer): TArray<TPaletteItem>;
begin
  Queries.Add(AQuery);
  Result := nil;
end;

procedure TCountingProvider.Invoke(const AItem: TPaletteItem);
begin
  // 시험에서는 할 일이 없다.
end;

function TCountingProvider.NonEmpty: TArray<string>;
begin
  Result := nil;
  for var LQuery in Queries do
  begin
    if LQuery <> '' then
    begin
      Result := Result + [LQuery];
    end;
  end;
end;

procedure TTestThemeNotifier.Destroyed;
begin
  // 시험에서는 할 일이 없다.
end;

procedure TTestThemeNotifier.ThemeChanged(const AThemeName: string);
begin
  Inc(Calls);
  LastName := AThemeName;
end;

function ReadInto(AForm: TComponent; const AText: string): TComponent;
begin
  var LText := TStringStream.Create(AText, TEncoding.UTF8);
  var LBin := TMemoryStream.Create;
  try
    ObjectTextToBinary(LText, LBin);
    LBin.Position := 0;
    Result := LBin.ReadComponent(AForm);
  finally
    LBin.Free;
    LText.Free;
  end;
end;

// 폼이 소유한 것부터 소유 사슬을 따라 그 클래스의 컴포넌트를 센다.
function CountOwned(ARoot: TComponent; AClass: TComponentClass): Integer;
begin
  Result := 0;
  for var I := 0 to ARoot.ComponentCount - 1 do
  begin
    var LComp := ARoot.Components[I];
    if LComp is AClass then
    begin
      Inc(Result);
    end;

    Inc(Result, CountOwned(LComp, AClass));
  end;
end;

function HasName(const ANames: TArray<string>; const AName: string): Boolean;
begin
  for var LName in ANames do
  begin
    if SameText(LName, AName) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

{$REGION 'TProbeShell'}
procedure TProbeShell.InitializeNewForm;
begin
  inherited;
  ShellOptions.PersistLayout := Persist;
  ShellOptions.LayoutSection := Section;
  ShellOptions.CommandPalette := not NoPalette;
end;

procedure TProbeShell.BuildMenus;
begin
  var LFile := MenuBar.AddMenu('File');
  LFile.Name := 'file';
  LFile.AddItem('Exit');
  var LView := MenuBar.AddMenu('View');
  LView.Name := 'view';
  LView.AddItem('Zoom');
  LView.Items.Add.Name := 'plugin-slot';
end;

procedure TProbeShell.ConfigureShellEx(const AShell: IShellBuilder2);
begin
  if WithPages then
  begin
    AShell.Sidebar(waLeft).Rail(True).Page('nav', 'Navigation', 'list-bullet', TTestPanelView);
    AShell.Sidebar(waRight).Page('props', 'Properties', 'settings', TTestPanelView);
  end;

  if UseStandard then
  begin
    AShell.Status.Standard(Standard);
  end;
end;
{$ENDREGION}

{$REGION 'TDfmShell'}
constructor TDfmShell.Create(AOwner: TComponent);
begin
  // TForm.Create 가 리소스에서 .dfm 을 읽는 자리를 글로 대신한다 — 생성자 사슬 안이라 AfterConstruction 이 읽은 뒤에 돈다.
  inherited CreateNew(AOwner);
  ReadInto(Self, DFM_TEXT);
end;
{$ENDREGION}

{$REGION 'TShellHostTests'}
procedure TShellHostTests.SetUp;
begin
  RegisterClasses([TDfmShell, TMenuBar, TBarContainer, TToolBar, TWorkbench, TWorkbenchPanel,
    TStatusBar, TCommandList]);
  TProbeShell.Persist := False;
  TProbeShell.Section := TEST_SECTION;
  TProbeShell.UseStandard := False;
  TProbeShell.WithPages := True;
  TProbeShell.NoPalette := False;
  ClearSection(TEST_SECTION);
  FShell := nil;
end;

procedure TShellHostTests.TearDown;
begin
  FreeAndNil(FShell);
  ClearSection(TEST_SECTION);
end;

procedure TShellHostTests.ClearSection(const ASection: string);
begin
  TAppConfig.Default.Delete(ASection);
end;

function TShellHostTests.NewProbe(APersist, APages: Boolean): TProbeShell;
begin
  TProbeShell.Persist := APersist;
  TProbeShell.WithPages := APages;
  Result := TProbeShell.CreateNew(nil);
  // 창 자리를 읽지 않게 — 화면에 띄우지 않으므로 자리는 무관하지만 다른 시험의 창 자리 저장본을 건드리지 않는다.
  Result.PositionKey := '';
end;

procedure TShellHostTests.WindowPosition_NothingSaved_IsTheForms;
begin
  FShell := NewProbe;
  FShell.PositionKey := 'test.nothing.saved';
  try
    FShell.SetBounds(0, 0, 900, 600);
    FShell.LoadWindowPosition;
    Assert.AreEqual(900, Integer(Round(FShell.Width)), '폼의 폭');
    Assert.AreEqual(600, Integer(Round(FShell.Height)), '폼의 높이');
  finally
    // 닫으면서 저장하지 않게
    FShell.PositionKey := '';
  end;
end;

procedure TShellHostTests.Code_BuildsAllParts;
begin
  FShell := NewProbe;
  Assert.IsTrue(FShell.Built, '지었다');
  Assert.IsTrue(Assigned(FShell.MenuBar), '메뉴바');
  Assert.AreSame(FShell.CaptionBar, FShell.MenuBar.Parent, '메뉴바는 캡션바에');
  Assert.IsTrue(Assigned(FShell.ToolBars), '밴드 그릇');
  Assert.AreEqual(1, FShell.ToolBars.Bands.Count, '밴드 main 하나');
  Assert.AreEqual(SHELL_MAIN_BAND, FShell.ToolBars.Bands[0].Key, '밴드 Key 는 툴바 이름');
  Assert.AreSame(FShell.ToolBars.Bands[0].Bar, FShell.ToolBar, '주 툴바는 main 밴드');
  Assert.IsTrue(Assigned(FShell.Workbench), '워크벤치');
  Assert.AreSame(FShell.ContentPanel, FShell.Workbench.Parent, '워크벤치는 본문에');
  Assert.IsTrue(Assigned(FShell.StatusBar), '상태바');
  Assert.AreSame(FShell.Workbench.DocumentArea, FShell.WorkspaceHost.Parent, '워크스페이스 자리는 문서 영역에');
  Assert.AreEqual(2, FShell.Workbench.PanelCount, '빌더의 판 둘');
  Assert.IsTrue(Assigned(FShell.Rails[waLeft]) and FShell.Rails[waLeft].Visible, '왼쪽 줄');
  Assert.IsTrue(Assigned(FShell.Rails[waRight]) and FShell.Rails[waRight].Visible, '오른쪽 줄');
  Assert.IsFalse(Assigned(FShell.Rails[waBottom]), '아래 줄은 기본으로 없다');
  Assert.AreEqual(1, Integer(Length(FShell.Rails[waLeft].Items)), '왼쪽 줄 아이콘 하나');
  Assert.AreEqual('nav', FShell.Rails[waLeft].Items[0].PanelId);
  Assert.IsTrue(FShell.KeyMenuActivatesMenuBar, 'F10 은 메뉴바(기본)');
  Assert.IsTrue(Assigned(FShell.CommandScope.Get(SHELL_CMD_PALETTE)), '표준 명령');
  Assert.AreEqual(Ord(waLeft), Ord(FShell.Workbench.AreaOfForTest('nav')));
  Assert.AreEqual(Ord(waRight), Ord(FShell.Workbench.AreaOfForTest('props')));
end;

procedure TShellHostTests.Palette_Off_NoBoxNoCommand;
begin
  TProbeShell.NoPalette := True;
  FShell := NewProbe;
  Assert.IsFalse(Assigned(FShell.CommandScope.Get(SHELL_CMD_PALETTE)), '팔레트 명령(단축키 포함)이 없다');
  Assert.IsFalse(FShell.CaptionBar.SearchBox.Visible, '캡션바 검색 상자가 없다');
end;

procedure TShellHostTests.BuildFrame_SecondCall_DoesNothing;
begin
  FShell := NewProbe;
  var LMenu := FShell.MenuBar;
  var LBars := CountOwned(FShell, TBarContainer);
  var LPanels := FShell.Workbench.PanelCount;
  FShell.BuildFrame;
  Assert.AreSame(LMenu, FShell.MenuBar, '메뉴바 그대로');
  Assert.AreEqual(LBars, CountOwned(FShell, TBarContainer), '그릇이 늘지 않는다');
  Assert.AreEqual(LPanels, FShell.Workbench.PanelCount, '판이 늘지 않는다');
  Assert.AreEqual(1, CountOwned(FShell, TMenuBar), '메뉴바 하나');
end;

procedure TShellHostTests.Dfm_LinkedPartsAreUsed;
begin
  FShell := TDfmShell.Create(nil);
  Assert.IsTrue(FShell.Built, '지었다');
  Assert.AreSame(FShell.FindComponent('mbMain'), FShell.MenuBar, '메뉴바 링크');
  Assert.AreSame(FShell.CaptionBar, FShell.MenuBar.Parent, '캡션바로 옮겼다');
  Assert.AreSame(FShell.FindComponent('bcMain'), FShell.ToolBars, '밴드 그릇 링크');
  Assert.AreSame(FShell.FindComponent('tbFile'), FShell.ToolBar, '첫 밴드가 주 툴바');
  Assert.AreSame(FShell.FindComponent('wbMain'), FShell.Workbench, '워크벤치 링크');
  Assert.AreSame(FShell.ContentPanel, FShell.Workbench.Parent, '본문으로 옮겼다');
  Assert.AreSame(FShell.FindComponent('sbMain'), FShell.StatusBar, '상태바 링크');
  Assert.AreSame(FShell.FindComponent('clMain'), FShell.Commands, '명령 목록 링크');
  Assert.AreEqual(1, CountOwned(FShell, TMenuBar), '메뉴바를 따로 만들지 않았다');
  Assert.AreEqual(1, CountOwned(FShell, TBarContainer), '그릇을 따로 만들지 않았다');
  Assert.AreEqual(1, CountOwned(FShell, TWorkbench), '워크벤치를 따로 만들지 않았다');
  Assert.AreEqual(1, CountOwned(FShell, TStatusBar), '상태바를 따로 만들지 않았다');
  Assert.AreEqual(2, FShell.Workbench.PanelCount, '.dfm 판 둘');
  Assert.AreEqual(Ord(waRight), Ord(FShell.Workbench.AreaOfForTest('props')));
  Assert.IsTrue(Assigned(FShell.Rails[waLeft]) and FShell.Rails[waLeft].Visible, '.dfm 판에도 줄이 선다');
  Assert.IsFalse(FShell.ShellOptions.PersistLayout, '.dfm 옵션을 읽었다');
  Assert.AreEqual('test.shellhost.dfm', FShell.Layout.Section);
  Assert.IsTrue(Assigned(FShell.StatusBar.Panels.Find(STATUS_USER)), '연결한 상태바에도 표준 패널');
end;

procedure TShellHostTests.Services_RegisteredThenUnregistered;
var
  LRoot: IShellServices;
  LCommands: ICommandServices;
begin
  FShell := NewProbe;
  Assert.IsTrue(TryShellServices(LRoot), '등록됐다');
  Assert.IsTrue(LRoot = FShell.Services, '셸 폼의 뿌리');
  LRoot := nil;
  Assert.IsTrue(TShell.TryGet<ICommandServices>(LCommands), '명령 서비스');
  LCommands := nil;
  var LGuids: TArray<TGUID> := [IMenuServices, IToolbarServices, ISidebarServices, IStatusServices,
    IPaletteServices, ISettingsServices, IThemeServices, INotificationServices];
  for var LGuid in LGuids do
  begin
    var LSvc: IInterface;
    Assert.IsTrue(ShellServices.Supports(LGuid, LSvc), GUIDToString(LGuid));
  end;

  FreeAndNil(FShell);
  Assert.IsFalse(TryShellServices(LRoot), '셸을 닫으면 등록이 풀린다');
end;

procedure TShellHostTests.Contributions_AppearAndVanishOnRevoke;
var
  LList: TList<IContribution>;
begin
  FShell := NewProbe;
  var LView := FShell.MenuBar.Items[1];
  var LMenuBefore := LView.Items.Count;
  var LBandsBefore := FShell.ToolBars.Bands.Count;
  var LToolBarsBefore := CountOwned(FShell, TToolBar);
  var LPagesBefore: Integer := Length(TShell.Get<ISidebarServices>.Pages);
  var LStatusBefore := FShell.StatusBar.Panels.Count;
  var LRailBefore := Integer(Length(FShell.Rails[waLeft].Items));

  LList := TList<IContribution>.Create;
  try
    TAddOnScope.Enter(ADDON_ID);
    try
      LList.Add(TShell.Get<ICommandServices>.Add(TCommandDef.Make('test.hello', 'Hello', 'smile'),
        TShellCommandHandler.Create(nil)));
      LList.Add(TShell.Get<IMenuServices>.AddItem('view/plugin-slot',
        TMenuContribution.ForCommand('test.hello', 0, 'a')));
      LList.Add(TShell.Get<IMenuServices>.AddItem('view/plugin-slot',
        TMenuContribution.ForCommand('test.hello', 1, 'b')));
      LList.Add(TShell.Get<IToolbarServices>.AddBand('test.band', 'Test'));
      var LBandId := 'test.band';
      LList.Add(TShell.Get<IToolbarServices>.AddButton(LBandId, 'test.hello'));
      LList.Add(TShell.Get<ISidebarServices>.AddPage(TPageDef.Make('test.page', 'Page', 'list-bullet', TPageArea.spaLeft),
        TViewFactory.FromClass(TTestPanelView)));
      LList.Add(TShell.Get<IStatusServices>.AddPanel('test.count', taRightJustify, 80, 50));
    finally
      TAddOnScope.Leave;
    end;

    for var LItem in LList do
    begin
      Assert.AreEqual(ADDON_ID, LItem.OwnerId, '확장 문맥이 붙었다');
    end;

    Assert.IsTrue(Assigned(FShell.CommandScope.Get('test.hello')), '명령이 들어왔다');
    Assert.AreEqual(LMenuBefore + 3, LView.Items.Count, '메뉴 항목 둘 + 그룹 구분선');
    Assert.IsTrue(Assigned(LView.FindByName('test.hello')), '슬롯 뒤에 들어왔다');
    Assert.AreEqual(LBandsBefore + 1, FShell.ToolBars.Bands.Count, '밴드가 들어왔다');
    Assert.AreEqual(1, FShell.ToolBars.Bands[LBandsBefore].Bar.Items.Count, '단추 하나');
    Assert.AreEqual('band_test_band', FShell.ToolBars.Bands[LBandsBefore].Key, '밴드 Key 는 ID 에서 지은 이름');
    Assert.AreEqual(LPagesBefore + 1, Integer(Length(TShell.Get<ISidebarServices>.Pages)), '판이 들어왔다');
    var LFirstOpen := FShell.Workbench.IsPanelOpenForTest('test.page');
    Assert.IsTrue(Assigned(FShell.CommandScope.Get(WB_CMD_PANEL_PREFIX + 'test.page')), '판 명령');
    Assert.AreEqual(LRailBefore + 1, Integer(Length(FShell.Rails[waLeft].Items)), '줄에 아이콘이 늘었다');
    Assert.IsTrue(Assigned(FShell.StatusBar.Panels.Find('test.count')), '상태 패널이 들어왔다');
    Assert.AreEqual(7, FShell.Context.Contributions.CountOf(ADDON_ID));

    for var I := LList.Count - 1 downto 0 do
    begin
      LList[I].Revoke;
    end;

    Assert.IsFalse(Assigned(FShell.CommandScope.Get('test.hello')), '명령이 빠졌다');
    Assert.AreEqual(LMenuBefore, LView.Items.Count, '메뉴 항목·구분선이 빠졌다');
    Assert.AreEqual(LBandsBefore, FShell.ToolBars.Bands.Count, '밴드가 빠졌다');
    Assert.AreEqual(LToolBarsBefore, CountOwned(FShell, TToolBar), '툴바가 풀렸다');
    Assert.AreEqual(LPagesBefore, Integer(Length(TShell.Get<ISidebarServices>.Pages)), '판이 빠졌다');
    Assert.IsFalse(HasName(TShell.Get<ISidebarServices>.Pages, 'test.page'));
    Assert.IsNull(FShell.Workbench.FindPanel('test.page'), '판이 워크벤치에서 빠졌다(뷰도 함께 풀렸다)');
    Assert.IsFalse(Assigned(FShell.CommandScope.Get(WB_CMD_PANEL_PREFIX + 'test.page')), '판 명령도 빠졌다');
    Assert.AreEqual(LRailBefore, Integer(Length(FShell.Rails[waLeft].Items)), '줄 아이콘이 빠졌다');
    Assert.AreEqual(LStatusBefore, FShell.StatusBar.Panels.Count, '상태 패널이 빠졌다');
    Assert.AreEqual(0, FShell.Context.Contributions.CountOf(ADDON_ID));

    // 같은 ID 로 다시 더할 수 있다(명령·줄 아이콘까지).
    var LAgain := TShell.Get<ISidebarServices>.AddPage(TPageDef.Make('test.page', 'Again', 'list-bullet',
      TPageArea.spaLeft), nil);
    Assert.IsTrue(HasName(TShell.Get<ISidebarServices>.Pages, 'test.page'), '다시 더했다');
    Assert.IsTrue(Assigned(FShell.CommandScope.Get(WB_CMD_PANEL_PREFIX + 'test.page')), '판 명령도');
    Assert.AreEqual('Again', FShell.Workbench.FindPanel('test.page').Caption);
    Assert.AreEqual(LFirstOpen, FShell.Workbench.IsPanelOpenForTest('test.page'), '처음 더한 것과 같은 자리');
    LAgain.Revoke;
    Assert.IsFalse(HasName(TShell.Get<ISidebarServices>.Pages, 'test.page'));
  finally
    LList.Free;
  end;
end;

procedure TShellHostTests.Contributions_RevokeOwner_OnlyThatAddOn;
begin
  FShell := NewProbe;
  TAddOnScope.Enter('other');
  try
    TShell.Get<IStatusServices>.AddPanel('other.panel', taLeftJustify, 40);
  finally
    TAddOnScope.Leave;
  end;

  TAddOnScope.Enter(ADDON_ID);
  try
    TShell.Get<IStatusServices>.AddPanel('mine.panel', taLeftJustify, 40);
    TShell.Get<ICommandServices>.Add(TCommandDef.Make('mine.cmd', 'Mine'), TShellCommandHandler.Create(nil));
  finally
    TAddOnScope.Leave;
  end;

  Assert.AreEqual(2, FShell.Context.Contributions.RevokeOwner(ADDON_ID), '그 확장의 둘');
  Assert.IsFalse(Assigned(FShell.StatusBar.Panels.Find('mine.panel')));
  Assert.IsFalse(Assigned(FShell.CommandScope.Get('mine.cmd')));
  Assert.IsTrue(Assigned(FShell.StatusBar.Panels.Find('other.panel')), '다른 확장의 것은 남는다');
end;

procedure TShellHostTests.Commands_SameIdStacks_AppCommandNotOverridden;
var
  LCalls: Integer;
begin
  FShell := NewProbe;
  var LSvc := TShell.Get<ICommandServices>;
  LCalls := 0;
  var LFirst := LSvc.Add(TCommandDef.Make('stack.cmd', 'First'), TShellCommandHandler.Create(
    procedure
    begin
      Inc(LCalls);
    end));
  var LSecond := LSvc.Add(TCommandDef.Make('stack.cmd', 'Second'), TShellCommandHandler.Create(
    procedure
    begin
      Inc(LCalls, 10);
    end));

  Assert.AreEqual('Second', FShell.CommandScope.Get('stack.cmd').Caption, '나중 것이 이긴다');
  Assert.IsTrue(LSvc.Execute('stack.cmd'));
  Assert.AreEqual(10, LCalls);
  LSecond.Revoke;
  Assert.AreEqual('First', FShell.CommandScope.Get('stack.cmd').Caption, '되돌리면 앞의 것');
  Assert.IsTrue(LSvc.Execute('stack.cmd'));
  Assert.AreEqual(11, LCalls);
  LFirst.Revoke;
  Assert.IsFalse(Assigned(FShell.CommandScope.Get('stack.cmd')), '다 되돌리면 사라진다');
  Assert.IsFalse(LSvc.Execute('stack.cmd'));

  // 앱이 가진 명령은 덮지 않는다.
  var LApp := FShell.CommandScope.Get(SHELL_CMD_PART_NEXT);
  var LNoop := LSvc.Add(TCommandDef.Make(SHELL_CMD_PART_NEXT, 'Hijack'), TShellCommandHandler.Create(nil));
  Assert.AreSame(LApp, FShell.CommandScope.Get(SHELL_CMD_PART_NEXT), '앱 명령 그대로');
  Assert.AreNotEqual('Hijack', LApp.Caption);
  LNoop.Revoke;
  Assert.IsTrue(Assigned(FShell.CommandScope.Get(SHELL_CMD_PART_NEXT)), '빈 표식을 되돌려도 앱 명령은 남는다');
end;

procedure TShellHostTests.Layout_RoundTrip_ExtentRailCollapsedBars;
begin
  FShell := NewProbe(True);
  FShell.Workbench.AreaExtent[waLeft] := 300;
  FShell.Rails[waRight].Collapsed := True;
  FShell.ToolBars.Bands[0].Row := 0;
  TShell.Get<IToolbarServices>.AddBand('extra', 'Extra');
  FShell.ToolBars.Bands[1].Row := 1;
  var LBars := FShell.ToolBars.SaveLayout;
  FShell.Layout.Save;
  FreeAndNil(FShell);

  Assert.IsTrue(TAppConfig.Default.ReadString(TEST_SECTION + '.' + SHELL_LAYOUT_ANON, '') <> '', '문서 하나를 적었다');
  Assert.AreEqual('', TAppConfig.Default.ReadString(TEST_SECTION + '.scratch' + '.' + 'workbench', ''), '빌린 절은 비운다');

  FShell := NewProbe(True);
  Assert.AreEqual(300, FShell.Workbench.AreaExtent[waLeft], '왼쪽 폭(논리값)');
  Assert.IsTrue(FShell.Rails[waRight].Collapsed, '오른쪽 줄 접힘');
  Assert.IsFalse(FShell.Workbench.AreaVisible[waRight], '접힌 영역은 감춰져 있다');
  Assert.IsFalse(FShell.AreaExpanded(waRight));
  Assert.IsFalse(FShell.Rails[waLeft].Collapsed, '왼쪽은 그대로');

  var LDoc := TJsonHelper.TryParseObj(TAppConfig.Default.ReadString(TEST_SECTION + '.' + SHELL_LAYOUT_ANON, ''));
  try
    Assert.AreEqual(SHELL_LAYOUT_VERSION, LDoc.I['version'], '판');
    Assert.AreEqual(LBars, LDoc.S['bars'], '바 배치를 함께 적었다');
    Assert.IsTrue(LDoc.O['areas'].O['right'].B['collapsed'], '접힘은 셸 문서에');
    Assert.IsFalse(LDoc.S['workbench'].Contains('collapsed'), '워크벤치 JSON 에는 접힘을 넣지 않는다');
  finally
    LDoc.Free;
  end;
end;

procedure TShellHostTests.Layout_PersistOff_NoReadNoWrite;
begin
  // 저장본을 하나 남겨 둔다.
  FShell := NewProbe(True);
  FShell.Workbench.AreaExtent[waLeft] := 333;
  FShell.Rails[waLeft].Collapsed := True;
  FShell.Layout.Save;
  FreeAndNil(FShell);
  var LSaved := TAppConfig.Default.ReadString(TEST_SECTION + '.' + SHELL_LAYOUT_ANON, '');
  Assert.IsTrue(LSaved <> '');

  FShell := NewProbe(False);
  Assert.AreEqual(WB_DEFAULT_LEFT, FShell.Workbench.AreaExtent[waLeft], '저장본을 읽지 않는다');
  Assert.IsFalse(FShell.Rails[waLeft].Collapsed, '접힘도 읽지 않는다');
  Assert.IsFalse(FShell.Layout.Load, 'Load 는 아무것도 하지 않는다');
  FShell.Workbench.AreaExtent[waLeft] := 280;
  FShell.Layout.Save;
  FShell.Close;
  FreeAndNil(FShell);
  Assert.AreEqual(LSaved, TAppConfig.Default.ReadString(TEST_SECTION + '.' + SHELL_LAYOUT_ANON, ''), '쓰지도 않는다');
end;

procedure TShellHostTests.Layout_Reset_RestoresDefaults;
begin
  FShell := NewProbe(True);
  FShell.Workbench.AreaExtent[waLeft] := 310;
  FShell.Rails[waLeft].Collapsed := True;
  FShell.CommandScope.Execute(WB_CMD_LAYOUT_RESET);
  Assert.AreEqual(WB_DEFAULT_LEFT, FShell.Workbench.AreaExtent[waLeft], '기본 폭');
  Assert.IsFalse(FShell.Rails[waLeft].Collapsed, '접힘 풀림');
  Assert.IsTrue(FShell.Workbench.AreaVisible[waLeft]);
end;

procedure TShellHostTests.F6_CyclesPartsInOrder;
begin
  FShell := NewProbe;
  var LExpected: TArray<TShellPart> := [sptToolBars, sptLeft, sptWorkspace, sptRight, sptStatusBar, sptMenuBar];
  var LPart := sptMenuBar;
  for var LNext in LExpected do
  begin
    LPart := FShell.NextPart(LPart, True);
    Assert.AreEqual(Ord(LNext), Ord(LPart), '앞으로');
  end;

  LPart := sptMenuBar;
  for var I := High(LExpected) - 1 downto 0 do
  begin
    LPart := FShell.NextPart(LPart, False);
    Assert.AreEqual(Ord(LExpected[I]), Ord(LPart), '뒤로');
  end;

  // 명령(F6)으로 돌린다 — 화면에 띄우지 않으므로 포커스는 못 주지만 차례는 옮긴다.
  Assert.AreEqual(Ord(sptMenuBar), Ord(FShell.CurrentPart));
  for var LNext in LExpected do
  begin
    FShell.CommandScope.Execute(SHELL_CMD_PART_NEXT);
    Assert.AreEqual(Ord(LNext), Ord(FShell.CurrentPart), 'F6');
  end;

  FShell.CommandScope.Execute(SHELL_CMD_PART_PREV);
  Assert.AreEqual(Ord(sptStatusBar), Ord(FShell.CurrentPart), 'Shift+F6');
  Assert.AreEqual('F6', FShell.CommandScope.Get(SHELL_CMD_PART_NEXT).Shortcut);
  Assert.AreEqual('Shift+F6', FShell.CommandScope.Get(SHELL_CMD_PART_PREV).Shortcut);
end;

procedure TShellHostTests.F6_SkipsCollapsedArea;
begin
  FShell := NewProbe;
  FShell.Rails[waRight].Collapsed := True;
  Assert.IsFalse(FShell.PartAvailable(sptRight));
  Assert.AreEqual(Ord(sptStatusBar), Ord(FShell.NextPart(sptWorkspace, True)), '접힌 오른쪽을 건너뛴다');
  Assert.IsFalse(FShell.PartAvailable(sptBottom), '판 없는 아래');
end;

procedure TShellHostTests.SidebarCommand_TogglesAndChecks;
begin
  FShell := NewProbe;
  var LCmd := FShell.CommandScope.Get(SHELL_CMD_SIDEBAR_LEFT);
  LCmd.DoUpdate;
  Assert.IsTrue(LCmd.Checked, '펼쳐져 있다');
  FShell.CommandScope.Execute(SHELL_CMD_SIDEBAR_LEFT);
  LCmd.DoUpdate;
  Assert.IsFalse(LCmd.Checked, '접었다');
  Assert.IsTrue(FShell.Rails[waLeft].Collapsed, '줄이 접힘을 든다');
  Assert.IsFalse(FShell.Workbench.AreaVisible[waLeft]);
  FShell.CommandScope.Execute(SHELL_CMD_SIDEBAR_LEFT);
  LCmd.DoUpdate;
  Assert.IsTrue(LCmd.Checked, '다시 폈다');
  Assert.IsTrue(FShell.Workbench.AreaVisible[waLeft]);

  // 줄에서 접힌 영역의 아이콘을 누르면 펼친다.
  FShell.Rails[waLeft].Collapsed := True;
  FShell.Rails[waLeft].ActivateItem('nav');
  Assert.IsFalse(FShell.Rails[waLeft].Collapsed, '아이콘이 펼친다');
end;

procedure TShellHostTests.Status_StandardPanels;
begin
  FShell := NewProbe;
  var LSvc := TShell.Get<IStatusServices>;
  var LPanels := LSvc.Panels;
  for var LName in [STATUS_MESSAGE, STATUS_USER, STATUS_SERVER, STATUS_PROGRESS, STATUS_ZOOM] do
  begin
    Assert.IsTrue(HasName(LPanels, LName), LName);
  end;

  var LUser := FShell.StatusBar.Panels.Find(STATUS_USER);
  Assert.IsFalse(LUser.Visible, '빈 사용자 칸은 감춘다');
  LSvc.SetText(STATUS_USER, 'kim');
  Assert.IsTrue(LUser.Visible);
  Assert.AreEqual('kim', LUser.Text);
  LSvc.SetText(STATUS_USER, '');
  Assert.IsFalse(LUser.Visible);

  var LProgress := FShell.StatusBar.Panels.Find(STATUS_PROGRESS);
  LSvc.SetProgress(STATUS_PROGRESS, 3, 4);
  Assert.IsTrue(LProgress.Visible);
  Assert.AreEqual(75, LProgress.Progress.Position);
  LSvc.SetProgress(STATUS_PROGRESS, 0, 0);
  Assert.IsFalse(LProgress.Visible, '끝나면 감춘다');

  var LZoom := FShell.StatusBar.Panels.Find(STATUS_ZOOM);
  Assert.IsTrue(Assigned(LZoom.Zoom), '줌 슬라이더');
  Assert.AreEqual(FShell.ZoomPercent, LZoom.Zoom.Position);

  // 확장 패널은 표준 오른쪽 패널보다 안쪽에 선다.
  LSvc.AddPanel('ext', taCenter, 50);
  Assert.IsTrue(FShell.StatusBar.Panels.Find('ext').Index < LUser.Index);
  LSvc.SetText('missing', 'x');
  Assert.IsFalse(Assigned(FShell.StatusBar.Panels.Find('missing')), '없는 패널은 만들지 않는다');
end;

procedure TShellHostTests.Status_BuilderNarrowsStandardPanels;
begin
  TProbeShell.UseStandard := True;
  TProbeShell.Standard := [sspMessage, sspUser];
  FShell := NewProbe;
  Assert.IsTrue(Assigned(FShell.StatusBar.Panels.Find(STATUS_MESSAGE)));
  Assert.IsTrue(Assigned(FShell.StatusBar.Panels.Find(STATUS_USER)));
  Assert.IsFalse(Assigned(FShell.StatusBar.Panels.Find(STATUS_ZOOM)));
  Assert.IsFalse(Assigned(FShell.StatusBar.Panels.Find(STATUS_PROGRESS)));
end;

procedure TShellHostTests.Palette_FirstCharAtOnce_RestDebounced;

  procedure PumpFor(AMs: Cardinal);
  begin
    var LStart := GetTickCount64;
    repeat
      Application.ProcessMessages;
      Sleep(5);
    until GetTickCount64 - LStart >= AMs;
  end;

begin
  FShell := NewProbe;
  var LProvider := TCountingProvider.Create;
  var LRef: IPaletteProvider := LProvider;
  var LToken := TShell.Get<IPaletteServices>.AddProvider(LRef);
  var LBox := TSearchBox.Create(FShell);
  LBox.Parent := FShell;
  FShell.ServiceHost.PaletteImpl.AttachBox(LBox, 'search');
  try
    Assert.AreEqual(120, LBox.ChangeDelay, '팔레트 상자는 기본(200)보다 짧게 기다린다');
    Assert.IsTrue(LBox.ImmediateFirstChange, '첫 글자는 바로');
    var LEdit: TEdit := nil;
    for var I := 0 to LBox.ControlCount - 1 do
    begin
      if LBox.Controls[I] is TEdit then
      begin
        LEdit := TEdit(LBox.Controls[I]);
      end;
    end;

    Assert.IsNotNull(LEdit, '상자 안의 편집칸');
    LEdit.InsertText('a');
    Assert.AreEqual(1, Integer(Length(LProvider.NonEmpty)), '첫 글자는 기다리지 않고 검색한다');
    Assert.AreEqual('a', LProvider.NonEmpty[0]);

    LEdit.InsertText('b');
    LEdit.InsertText('c');
    Assert.AreEqual(1, Integer(Length(LProvider.NonEmpty)), '이어 친 글자는 바로 검색하지 않는다');
    PumpFor(400);
    Assert.AreEqual(2, Integer(Length(LProvider.NonEmpty)), '멈춘 뒤 한 번만 — 중간 글(ab)은 건너뛴다');
    Assert.AreEqual('abc', LProvider.NonEmpty[1]);
  finally
    FShell.ServiceHost.PaletteImpl.DetachBox(LBox);
    LToken.Revoke;
  end;
end;

procedure TShellHostTests.Palette_ProviderItems;
begin
  FShell := NewProbe;
  var LProvider := TTestProvider.Create;
  var LRef: IPaletteProvider := LProvider;
  var LToken := TShell.Get<IPaletteServices>.AddProvider(LRef);
  var LPalette := FShell.ServiceHost.PaletteImpl;
  LPalette.Refresh('be');

  var LNames := LPalette.Manager.Names;
  Assert.IsTrue(HasName(LNames, SHELL_CMD_SIDEBAR_LEFT), '셸 명령');
  var LItem: TCommand := nil;
  for var LName in LNames do
  begin
    var LCmd := LPalette.Manager.Get(LName);
    if LCmd.Caption = 'Beta screen' then
    begin
      LItem := LCmd;
    end;
  end;

  Assert.IsTrue(Assigned(LItem), '공급자 항목');
  Assert.AreEqual('Recent', LItem.Category, '공급자 이름이 갈래');
  LItem.Execute;
  Assert.AreEqual('b', LProvider.Invoked, '고르면 공급자가 받는다');

  LToken.Revoke;
  var LLeft := 0;
  for var LName in LPalette.Manager.Names do
  begin
    if LName.StartsWith('palette:') then
    begin
      Inc(LLeft);
    end;
  end;

  Assert.AreEqual(0, LLeft, '되돌리면 실린 항목도 빠진다');
end;

procedure TShellHostTests.Dpi_SidebarWidthStaysLogical;
begin
  FShell := NewProbe;
  var LPPI := FShell.Workbench.CurrentPPI;
  FShell.Workbench.AreaExtent[waLeft] := 300;
  Assert.AreEqual(300, FShell.Workbench.AreaExtent[waLeft], '논리값으로 읽는다');
  Assert.AreEqual(MulDiv(300, LPPI, 96), FShell.Workbench.HostForTest(waLeft).Width, '현재 배율의 px 로 그린다');
  Assert.AreEqual(MulDiv(SHELL_RAIL_SIZE, FShell.CurrentPPI, 96), FShell.Rails[waLeft].Width, '줄 폭은 배율을 탄다');

  // 배치 문서에는 배율과 무관한 논리값이 들어간다.
  var LDoc := TJsonHelper.TryParseObj(FShell.Layout.ToJson);
  try
    var LBench := TJsonHelper.TryParseObj(LDoc.S['workbench']);
    try
      Assert.AreEqual(300, LBench.O['areas'].O['left'].I['extent'], '문서에는 논리값');
    finally
      LBench.Free;
    end;
  finally
    LDoc.Free;
  end;
end;

procedure TShellHostTests.Theme_NotifierFires;
begin
  FShell := NewProbe;
  var LNotifier := TTestThemeNotifier.Create;
  var LRef: IThemeNotifier := LNotifier;
  var LSvc := TShell.Get<IThemeServices>;
  var LIndex := LSvc.AddNotifier(LRef);
  var LOld := LSvc.ThemeName;
  var LOther := '';
  for var LName in AvailableThemes do
  begin
    if not SameText(LName, LOld) then
    begin
      LOther := LName;
      Break;
    end;
  end;

  Assert.IsTrue(LOther <> '', '다른 테마가 있다');
  SetThemeByName(LOther);
  try
    Assert.IsTrue(LNotifier.Calls >= 1, '알림을 받았다');
    Assert.AreEqual(LSvc.ThemeName, LNotifier.LastName);
  finally
    SetThemeByName(LOld);
    LSvc.RemoveNotifier(LIndex);
  end;
end;
procedure TShellHostTests.Settings_AddOnSection;
begin
  FShell := NewProbe;
  var LSvc := TShell.Get<ISettingsServices>;
  var LSection := LSvc.SectionFor('hello');
  Assert.AreEqual('addon.hello', LSection, '확장 절');
  try
    LSvc.WriteString(LSection, 'name', 'kim');
    LSvc.WriteInteger(LSection, 'count', 7);
    LSvc.WriteBool(LSection, 'on', True);
    Assert.AreEqual('kim', LSvc.ReadString(LSection, 'name'));
    Assert.AreEqual(7, LSvc.ReadInteger(LSection, 'count'));
    Assert.IsTrue(LSvc.ReadBool(LSection, 'on'));
    Assert.AreEqual('dflt', LSvc.ReadString(LSection, 'missing', 'dflt'), '없으면 기본값');
  finally
    ClearSection(LSection);
  end;
end;

procedure TShellHostTests.InfoBar_AppearsAndVanishes;
begin
  FShell := NewProbe;
  var LBefore := FShell.WorkspaceHost.ControlCount;
  var LBar := TShell.Get<INotificationServices>.InfoBar(0, 'Update ready', nkInfo, 'Reopen',
    SHELL_CMD_PART_NEXT);
  Assert.AreEqual(LBefore + 1, FShell.WorkspaceHost.ControlCount, '워크스페이스 위에 정보 막대');
  LBar.Revoke;
  Assert.AreEqual(LBefore, FShell.WorkspaceHost.ControlCount, '되돌리면 사라진다');
end;

{ the caption bar draws the form's Caption: one set after the frame was built was not shown }
procedure TShellHostTests.Caption_SetLater_ShowsInCaptionBar;
begin
  FShell := NewProbe;
  FShell.Caption := 'Another title';
  Assert.AreEqual('Another title', FShell.CaptionBar.Title);
end;

procedure TShellHostTests.Workspace_TabOptions;
begin
  FShell := NewProbe;
  Assert.IsTrue(FShell.Workspace.TabListButton, '목록 단추는 기본으로 있다');
  Assert.AreEqual(8, FShell.Workspace.TabMarginStart);
  var LCopy := TShellOptions.Create;
  try
    FShell.ShellOptions.TabListButton := False;
    FShell.ShellOptions.TabMarginStart := 0;
    LCopy.Assign(FShell.ShellOptions);
    Assert.IsFalse(LCopy.TabListButton);
    Assert.AreEqual(0, LCopy.TabMarginStart);
  finally
    LCopy.Free;
  end;
end;

{ 팔레트의 오른쪽 분류는 명령의 Category(앱이 준 글)이고, 공급자 항목의 Detail 이 뷰까지 닿으며, 초성으로 찾는다.
  전에는 분류 자리에 명령 이름의 조각(window, workspace.split)이 나왔고 Detail 은 그려지지 않았다(2026-12-26). }
procedure TShellHostTests.Palette_CategoryDetailAndInitials;

  function ItemOf(AView: TCommandView; const ACaption: string): Integer;
  begin
    for var I := 0 to AView.ItemCount - 1 do
    begin
      if AView.Items[I].Command.Caption = ACaption then
      begin
        Exit(I);
      end;
    end;

    Result := -1;
  end;

begin
  FShell := NewProbe;
  var LClose := FShell.CommandScope.Add('probe.close', '', '', procedure begin end);
  LClose.Caption := '시험 창 닫기';
  LClose.Category := '창';
  var LSplit := FShell.CommandScope.Add('probe.split.right', '', '', procedure begin end);
  LSplit.Caption := '시험 나누기';
  FShell.MenuBar.AddMenu('창').AddItem('모두 닫기', procedure(ASender: TObject) begin end);

  var LProvider: IPaletteProvider := TKoreanProvider.Create;
  var LToken := TShell.Get<IPaletteServices>.AddProvider(LProvider);
  var LPalette := FShell.ServiceHost.PaletteImpl;
  var LView := LPalette.View;
  Assert.IsTrue(Assigned(LView), '캡션바 검색 상자의 뷰');
  Assert.IsFalse(LView.CategoryFromName, '대리 명령의 이름에서 분류를 따지 않는다');
  Assert.IsTrue(LView.ShowDetail, '설명을 보인다');

  LPalette.Refresh('');
  LView.FilterCommands('');
  var LAt := ItemOf(LView, '시험 창 닫기');
  Assert.IsTrue(LAt >= 0, '셸 명령');
  Assert.AreEqual('창', LView.Items[LAt].Category, '명령의 분류 그대로');
  LAt := ItemOf(LView, '시험 나누기');
  Assert.AreEqual('probe.split', LView.Items[LAt].Category, '분류가 없을 때만 이름의 앞머리');

  LAt := ItemOf(LView, '판매 입력');
  Assert.IsTrue(LAt >= 0, '공급자 항목');
  Assert.AreEqual('화면', LView.Items[LAt].Category, '공급자 이름이 분류 — 항목 ID 의 조각이 아니다');
  Assert.AreEqual('영업 > SA0100', LView.Items[LAt].Detail, '공급자 항목의 설명');
  LAt := ItemOf(LView, '거래처 조회');
  Assert.AreEqual('', LView.Items[LAt].Detail, '설명이 없는 항목');
  Assert.AreEqual('화면', LView.Items[LAt].Category);

  // 초성 — 셸 명령도 공급자 항목도
  LPalette.Refresh('ㅅㅎㅊㄷ');
  LView.FilterCommands('ㅅㅎㅊㄷ');
  Assert.AreEqual(1, LView.ItemCount, 'ㅅㅎㅊㄷ 은 시험 창 닫기 하나');
  Assert.AreEqual('시험 창 닫기', LView.Items[0].Command.Caption);
  LPalette.Refresh('ㅍㅁ');
  LView.FilterCommands('ㅍㅁ');
  Assert.AreEqual(1, LView.ItemCount, 'ㅍㅁ 은 판매 입력 하나');
  Assert.AreEqual('판매 입력', LView.Items[0].Command.Caption);
  Assert.AreEqual('영업 > SA0100', LView.Items[0].Detail);

  // 메뉴 모드 — 대리 이름(palette.menu:0)의 조각이 분류로 나오지 않는다. 띄우지 않은 창이라 모드만 선다.
  LPalette.ShowIn(nil, '', True);
  try
    LPalette.Refresh('');
    LView.FilterCommands('');
    LAt := ItemOf(LView, '창 > 모두 닫기');
    Assert.IsTrue(LAt >= 0, '메뉴 항목');
    Assert.AreEqual('', LView.Items[LAt].Category, '메뉴 항목에는 분류가 없다');
  finally
    LPalette.ShowIn(nil, '', False);
    LToken.Revoke;
  end;
end;
{$ENDREGION}

initialization
  RegisterTest(TShellHostTests);

end.
