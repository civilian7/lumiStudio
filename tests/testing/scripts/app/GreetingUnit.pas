unit GreetingUnit;

{ A form that needs more than Create(nil): RegisterScriptForm makes it. }

interface

uses
  System.Classes, Vcl.Controls, Vcl.Forms, Vcl.Labels;

type
  TGreetingForm = class(TForm)
    lblName: TLabel;
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
  public
    constructor CreateFor(const AName: string);
  end;

implementation

{$R *.form}

constructor TGreetingForm.CreateFor(const AName: string);
begin
  inherited Create(nil);
  lblName.Caption := AName;
end;

procedure TGreetingForm.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  Action := caFree;
end;

end.
