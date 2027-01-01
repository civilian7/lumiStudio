unit MainUnit;

interface

uses
  System.Classes,
  Vcl.Forms,
  Vcl.NavView,
  Vcl.Panel,
  Vcl.Labels;

type
  TMainForm = class(TForm)
    Navigation: TNavView;
    HomePage: TPanel;
    HomeTitle: TLabel;
    CustomersPage: TPanel;
    CustomersTitle: TLabel;
    SettingsPage: TPanel;
    SettingsTitle: TLabel;
    procedure FormCreate(Sender: TObject);
    procedure NavigationItemClick(ASender: TObject; AItem: TNavItem);
  public
    { the page of AKey ('home', 'customers', 'settings') is shown, the others hidden }
    procedure ShowPage(const AKey: string);
  end;

var
  MainForm: TMainForm;

implementation

{$R *.form}

procedure TMainForm.FormCreate(Sender: TObject);
begin
  Navigation.AddItem('home', '$(home)', 'home');
  Navigation.AddItem('customers', '$(customers)', 'list-bullet');
  Navigation.AddItem('settings', '$(settings)', 'settings');
  Navigation.SelectedKey := 'home';
end;

procedure TMainForm.NavigationItemClick(ASender: TObject; AItem: TNavItem);
begin
  ShowPage(AItem.Key);
end;

procedure TMainForm.ShowPage(const AKey: string);
begin
  HomePage.Visible := AKey = 'home';
  CustomersPage.Visible := AKey = 'customers';
  SettingsPage.Visible := AKey = 'settings';
end;

end.
