unit HomeScreenUnit;

interface

uses
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Labels;

type
  { a screen of the application: the shell makes it when it is opened }
  THomeScreen = class(TWinFrame)
    TitleLabel: TLabel;
  public
    constructor Create(AOwner: TComponent); override;
  end;

implementation

{$R *.form}

constructor THomeScreen.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  { the tab's title }
  Caption := '$(home)';
end;

end.
