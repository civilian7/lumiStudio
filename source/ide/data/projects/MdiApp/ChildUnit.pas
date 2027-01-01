unit ChildUnit;

interface

uses
  System.Classes,
  Vcl.Forms,
  Vcl.Memo;

type
  TChildForm = class(TForm)
    Editor: TMemo;
    procedure FormClose(Sender: TObject; var Action: TCloseAction);
  end;

var
  ChildForm: TChildForm;

implementation

{$R *.form}

procedure TChildForm.FormClose(Sender: TObject; var Action: TCloseAction);
begin
  { a closed document is freed (the default would only minimize it) }
  Action := caFree;
end;

end.
