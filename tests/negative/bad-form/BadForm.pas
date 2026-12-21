unit BadForm;

interface

uses
  Classes, Vcl.Styles, Vcl.Base.Controls, Vcl.Base.Forms, Vcl.Base.StdCtrls, Vcl.Buttons, Vcl.Grid, Vcl.FormFile, Vcl.DBGrids;

type
  TBadForm = class(TForm)
  published
    Ok, Cancel: TButton;
    Grid: TDbGrid;
    { no component of this name in BadForm.form: LUMI1012 }
    Orphan: TButton;
    procedure OkClick(Sender: TObject);
  end;

var
  BadFormInstance: TBadForm;

implementation

{$R *.form}
{$embedstr BadFormCss 'BadForm.css'}

procedure TBadForm.OkClick(Sender: TObject);
begin
end;

initialization
  RegisterFormStyle(TBadForm, BadFormCss, 'BadForm.css');

end.
