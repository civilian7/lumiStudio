unit MainUnit;

interface

uses
  System.SysUtils,
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Bar,
  Vcl.BarContainer,
  Vcl.NavView,
  Vcl.StatusBar,
  Vcl.Workbench,
  AppShell.Api.Services,
  AppShell.Host,
  AppShell.Host.Services;

type
  TMainWindow = class(TShellForm)
    MainMenuBar: TMenuBar;
    MainBars: TBarContainer;
    MainToolBar: TToolBar;
    MainWorkbench: TWorkbench;
    NavPanel: TWorkbenchPanel;
    NavView: TNavView;
    MainStatusBar: TStatusBar;
    procedure NavViewItemClick(ASender: TObject; AItem: TNavItem);
  protected
    procedure BuildMenus; override;
    procedure ConfigureShellEx(const AShell: IShellBuilder2); override;
  public
    procedure AfterConstruction; override;
    { opens the screen in a tab, or goes to the tab it is open in }
    procedure ShowScreen(const ACode: string);
  end;

var
  MainWindow: TMainWindow;

implementation

uses
  AppShell.Api.Screens,
  AppShell.Api.Session,
  HomeScreenUnit;

{$R *.form}

procedure TMainWindow.ConfigureShellEx(const AShell: IShellBuilder2);
begin
  { the home tab: first in the workspace, never closed; opening the screen 'home' goes to it }
  AShell.Workspace.Home(THomeScreen, '$(home)');
  { the other screens, by code, a frame or form class each:
    TScreenRegistry.RegisterNative('orders', TOrdersScreen); }
  AShell.Status.Standard([sspMessage, sspProgress]);
  AShell.Commands.Palette('Ctrl+Shift+P');
end;

procedure TMainWindow.BuildMenus;
begin
  MenuBar.AddMenu('$(file)').AddItem('$(exit)',
    procedure(ASender: TObject)
    begin
      Close;
    end);
end;

procedure TMainWindow.AfterConstruction;
begin
  inherited;
  NavPanel.Caption := '$(navigation)';
  NavView.AddItem('home', '$(home)', 'list-bullet');
end;

procedure TMainWindow.NavViewItemClick(ASender: TObject; AItem: TNavItem);
begin
  ShowScreen(AItem.Key);
end;

procedure TMainWindow.ShowScreen(const ACode: string);
begin
  var Launch := TLaunchSpec.ForScreen(ACode);
  Launch.ActivateExisting := True;
  Workspace.Open(Launch);
end;

end.
