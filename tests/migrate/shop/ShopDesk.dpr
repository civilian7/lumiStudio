program ShopDesk;

uses
  Forms,
  Main in 'Main.pas' {MainForm},
  Prices in 'Prices.pas';

{$R *.res}

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.
