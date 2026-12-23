unit DemoShell;

{ 표준 셸(TShellForm) 데모 — 부분은 .dfm 에 놓고 링크로 잇는다.

  - 메뉴바·툴바 밴드·워크벤치(왼쪽 탐색 판·오른쪽 속성 판)·상태바·명령 목록이 .dfm 의 실제 컴포넌트다.
  - 명령 둘(인사·세기)과 팔레트 공급자(최근 화면) 하나를 둔다.
  - 「확장 넣기/빼기」는 셸 서비스로 메뉴 항목·툴바 밴드·사이드바 판·상태 패널을 넣고, 다시 누르면 표식을
    되돌려 남김없이 걷는다 — 확장 BPL 이 하는 일을 한 화면에서 본다.

  주의: .dfm 에 화면 문구를 넣지 않는다 — 글자는 여기서 단다. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Bar,
  Vcl.BarContainer,
  Vcl.CommandList,
  Vcl.Labels,
  Vcl.NavView,
  Vcl.MainForm,
  Vcl.StatusBar,
  Vcl.Workbench,
  AppShell.Api,
  AppShell.Api.Contrib,
  AppShell.Api.Services,
  AppShell.Api.Session,
  AppShell.Api.Vcl,
  AppShell.Host,
  AppShell.Host.Services;
{$ENDREGION}

type
  TDemoForm = class(TShellForm)
    mbMain: TMenuBar;
    bcMain: TBarContainer;
    tbMain: TToolBar;
    wbMain: TWorkbench;
    wbpNav: TWorkbenchPanel;
    wbpProps: TWorkbenchPanel;
    sbMain: TStatusBar;
    clMain: TCommandList;
  private
    FAddOn: TList<IContribution>;
    FCount: Integer;
    FNav: TNavView;
    FProps: TLabel;
    procedure AddCommandItem(AParent: TMenuItem; AIndex: Integer; const ACommand: string);
    procedure Count;
    procedure NavItemClick(ASender: TObject; AItem: TNavItem);
    procedure OpenDemoScreen(const ACode: string);
    procedure ToggleAddOn;
  protected
    procedure BuildMenus; override;
    procedure BuildToolButtons; override;
    procedure ConfigureShellEx(const AShell: IShellBuilder2); override;
  public
    destructor Destroy; override;
    procedure AfterConstruction; override;
  end;

var
  DemoForm: TDemoForm;

resourcestring
  SDemoShellTitle = '표준 셸 데모';
  SDemoShellFile = '파일';
  SDemoShellExit = '끝내기';
  SDemoShellView = '보기';
  SDemoShellHelp = '도움말';
  SDemoShellHello = '인사';
  SDemoShellHelloText = '안녕하세요 — 셸 명령이 실행됐습니다';
  SDemoShellCount = '세기';
  SDemoShellCountText = '%d 번 셌습니다';
  SDemoShellAddOn = '확장 넣기/빼기';
  SDemoShellAddOnOn = '확장이 메뉴·툴바·판·상태 패널을 넣었습니다';
  SDemoShellAddOnOff = '확장의 기여를 모두 걷었습니다';
  SDemoShellNav = '탐색';
  SDemoShellProps = '속성';
  SDemoShellPropsText = '선택한 항목의 속성이 여기에 보입니다';
  SDemoShellAddOnPage = '확장 판';
  SDemoShellAddOnBand = '확장';
  SDemoShellAddOnPanel = '확장';
  SDemoShellRecent = '최근 화면';
  SDemoShellScreenOrder = '처방 입력';
  SDemoShellScreenVisit = '외래 접수';
  SDemoShellScreenBill = '수납';
  SDemoShellUser = '데모 사용자';
  SDemoShellServer = '오프라인';

implementation

{$R *.form}

uses
  Vcl.Commands,
  Vcl.CommandManager,
  System.Lang,
  Vcl.Panel,
  Vcl.ControlEvents;

const
  ADDON_ID = 'demo.addon';
  CMD_HELLO = 'demo.hello';
  CMD_COUNT = 'demo.count';
  CMD_ADDON = 'demo.addon.toggle';
  CMD_ADDON_PING = 'demo.addon.ping';

type
  { 팔레트 공급자 — 최근 화면. 검색어가 들어간 것만 낸다. }
  TRecentScreens = class(TInterfacedObject, IPaletteProvider)
  public
    function  Name: string;
    function  Search(const AQuery: string; AMaxCount: Integer): TArray<TPaletteItem>;
    procedure Invoke(const AItem: TPaletteItem);
  end;

  { 확장이 더하는 판의 뷰. }
  TAddOnView = class(TPanel)
  public
    constructor Create(AOwner: TComponent); override;
  end;

function TRecentScreens.Name: string;
begin
  Result := SRes(@SDemoShellRecent);
end;

function TRecentScreens.Search(const AQuery: string; AMaxCount: Integer): TArray<TPaletteItem>;
begin
  Result := nil;
  var LAll: TArray<TPaletteItem> := [TPaletteItem.Make('OR0100', SRes(@SDemoShellScreenOrder), 'OR0100', 'file'),
    TPaletteItem.Make('RC0100', SRes(@SDemoShellScreenVisit), 'RC0100', 'list-bullet'),
    TPaletteItem.Make('AC0100', SRes(@SDemoShellScreenBill), 'AC0100', 'list-bullet')];
  for var LItem in LAll do
  begin
    if (AQuery = '') or LItem.Caption.Contains(AQuery) or LItem.Detail.Contains(UpperCase(AQuery)) then
    begin
      Result := Result + [LItem];
    end;
  end;
end;

procedure TRecentScreens.Invoke(const AItem: TPaletteItem);
begin
  DemoForm.OpenDemoScreen(AItem.Id);
end;

constructor TAddOnView.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  var LLabel := TLabel.Create(Self);
  LLabel.Parent := Self;
  LLabel.Align := alTop;
  LLabel.Caption := SRes(@SDemoShellAddOnOn);
end;

{ TDemoForm }

procedure TDemoForm.ConfigureShellEx(const AShell: IShellBuilder2);
begin
  // 명령은 메뉴·툴바보다 먼저 선다 — 이 자리가 BuildFrame 맨 앞이다.
  var LSelf := Self;
  var LHello := CommandScope.Add(CMD_HELLO, 'Ctrl+H', 'smile',
    procedure
    begin
      TShell.Get<IStatusServices>.SetText(STATUS_MESSAGE, SRes(@SDemoShellHelloText));
    end);
  LHello.Caption := SRes(@SDemoShellHello);

  var LCount := CommandScope.Add(CMD_COUNT, '', 'add',
    procedure
    begin
      LSelf.Count;
    end);
  LCount.Caption := SRes(@SDemoShellCount);

  var LAddOn := CommandScope.Add(CMD_ADDON, '', 'plugin',
    procedure
    begin
      LSelf.ToggleAddOn;
    end);
  LAddOn.Caption := SRes(@SDemoShellAddOn);
  LAddOn.OnUpdate :=
    procedure(ACmd: TCommand)
    begin
      ACmd.Checked := LSelf.FAddOn.Count > 0;
    end;

  AShell.Status.Standard([sspMessage, sspUser, sspServer, sspProgress, sspZoom]);
  AShell.Commands.Palette('Ctrl+Shift+P');
end;

procedure TDemoForm.BuildMenus;
begin
  var LFile := MenuBar.AddMenu(SRes(@SDemoShellFile));
  LFile.Name := 'file';
  LFile.AddItem(SRes(@SDemoShellExit),
    procedure(ASender: TObject)
    begin
      Close;
    end);

  // 셸 명령(팔레트·사이드바·배치 초기화)은 BuildFrame 뒤에 서므로 AfterConstruction 에서 이 메뉴 앞에 넣는다.
  var LView := MenuBar.AddMenu(SRes(@SDemoShellView));
  LView.Name := 'view';
  LView.AddSeparator;
  LView.Items.Add.Name := 'plugin-slot';

  var LHelp := MenuBar.AddMenu(SRes(@SDemoShellHelp));
  LHelp.Name := 'help';
end;

procedure TDemoForm.BuildToolButtons;
begin
  ToolBar.AddCommandItem(CMD_HELLO);
  ToolBar.AddCommandItem(CMD_COUNT);
  ToolBar.AddSeparator;
  ToolBar.AddCommandItem(CMD_ADDON);
end;

procedure TDemoForm.AfterConstruction;
begin
  FAddOn := TList<IContribution>.Create;
  inherited;

  Caption := SRes(@SDemoShellTitle);
  wbpNav.Caption := SRes(@SDemoShellNav);
  wbpProps.Caption := SRes(@SDemoShellProps);

  FNav := TNavView.Create(Self);
  FNav.Parent := wbpNav;
  FNav.Align := alClient;
  FNav.ShowHeader := False;
  FNav.AddItem('OR0100', SRes(@SDemoShellScreenOrder), 'file');
  FNav.AddItem('RC0100', SRes(@SDemoShellScreenVisit), 'list-bullet');
  FNav.AddItem('AC0100', SRes(@SDemoShellScreenBill), 'list-bullet');
  FNav.OnItemClick := NavItemClick;

  FProps := TLabel.Create(Self);
  FProps.Parent := wbpProps;
  FProps.Align := alTop;
  FProps.Caption := SRes(@SDemoShellPropsText);

  var LView := MenuBar.Items[1];
  AddCommandItem(LView, 0, SHELL_CMD_PALETTE);
  AddCommandItem(LView, 1, SHELL_CMD_SIDEBAR_LEFT);
  AddCommandItem(LView, 2, SHELL_CMD_SIDEBAR_RIGHT);
  AddCommandItem(LView, 3, WB_CMD_LAYOUT_RESET);

  TShell.Get<IPaletteServices>.AddProvider(TRecentScreens.Create);
  TShell.Get<IStatusServices>.SetText(STATUS_USER, SRes(@SDemoShellUser));
  TShell.Get<IStatusServices>.SetText(STATUS_SERVER, SRes(@SDemoShellServer));
end;

destructor TDemoForm.Destroy;
begin
  inherited;
  FAddOn.Free;
end;

procedure TDemoForm.AddCommandItem(AParent: TMenuItem; AIndex: Integer; const ACommand: string);
begin
  // 주의: Command 만 묶으면 눌러도 아무 일이 없다 — 실행은 OnClick 이 한다.
  var LScope := CommandScope;
  var LName := ACommand;
  var LItem := AParent.Items.Insert(AIndex);
  LItem.Command := LScope.Get(LName);
  LItem.OnClick := MapEvent(Self,
    procedure(ASender: TObject)
    begin
      LScope.Execute(LName);
    end);
end;

procedure TDemoForm.Count;
begin
  Inc(FCount);
  TShell.Get<IStatusServices>.SetText(STATUS_MESSAGE, SRes(@SDemoShellCountText, [FCount]));
  TShell.Get<IStatusServices>.SetProgress(STATUS_PROGRESS, FCount mod 10, 10);
end;

procedure TDemoForm.NavItemClick(ASender: TObject; AItem: TNavItem);
begin
  OpenDemoScreen(AItem.Key);
end;

procedure TDemoForm.OpenDemoScreen(const ACode: string);
begin
  // 이미 열려 있으면 그 탭으로 간다.
  var LSpec := TLaunchSpec.ForScreen(ACode);
  LSpec.ActivateExisting := True;
  Workspace.Open(LSpec);
end;

procedure TDemoForm.ToggleAddOn;
begin
  var LStatus := TShell.Get<IStatusServices>;
  if FAddOn.Count > 0 then
  begin
    // 넣은 역순으로 되돌린다 — 확장을 내릴 때 셸이 하는 일과 같다.
    for var I := FAddOn.Count - 1 downto 0 do
    begin
      FAddOn[I].Revoke;
    end;

    FAddOn.Clear;
    LStatus.SetText(STATUS_MESSAGE, SRes(@SDemoShellAddOnOff));
    Exit;
  end;

  TAddOnScope.Enter(ADDON_ID);
  try
    FAddOn.Add(TShell.Get<ICommandServices>.Add(TCommandDef.Make(CMD_ADDON_PING, SRes(@SDemoShellHello), 'message'),
      TShellCommandHandler.Create(
        procedure
        begin
          TShell.Get<INotificationServices>.Toast(SRes(@SDemoShellHelloText));
        end)));
    FAddOn.Add(TShell.Get<IMenuServices>.AddItem('view/plugin-slot', TMenuContribution.ForCommand(CMD_ADDON_PING)));
    FAddOn.Add(TShell.Get<IToolbarServices>.AddBand(ADDON_ID, SRes(@SDemoShellAddOnBand)));
    // 첫 인자는 밴드 ID 다(아이콘이 아니다).
    var LBand := ADDON_ID;
    FAddOn.Add(TShell.Get<IToolbarServices>.AddButton(LBand, CMD_ADDON_PING, 0, True));
    FAddOn.Add(TShell.Get<ISidebarServices>.AddPage(TPageDef.Make('demo.addon.page',
      SRes(@SDemoShellAddOnPage), 'plugin', TPageArea.spaRight), TViewFactory.FromClass(TAddOnView)));
    FAddOn.Add(LStatus.AddPanel('demo.addon.panel', taCenter, 80, 60));
  finally
    TAddOnScope.Leave;
  end;

  LStatus.SetText('demo.addon.panel', SRes(@SDemoShellAddOnPanel));
  LStatus.SetText(STATUS_MESSAGE, SRes(@SDemoShellAddOnOn));
end;

end.
