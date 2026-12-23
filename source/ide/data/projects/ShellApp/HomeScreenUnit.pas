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
  end;

implementation

{$R *.form}

end.
