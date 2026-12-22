unit BaseUnit;

{ The form the others extend: its buttons and their text. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Forms,
  Vcl.Buttons;
{$ENDREGION}

type
  TBaseForm = class(TForm)
  published
    OkButton: TButton;
    CancelButton: TButton;
    procedure OkClick(ASender: TObject);
  end;

implementation

{$R *.form}

procedure TBaseForm.OkClick(ASender: TObject);
begin
  Close;
end;

end.
