unit BadForm;

interface

uses
  Classes, System.UITypes, Vcl.Styles, Vcl.Base.Controls, Vcl.Base.Forms, Vcl.Base.StdCtrls, Vcl.Buttons, Vcl.Panel, Vcl.Grid, Vcl.FormFile, Vcl.DBGrids;

type
  TBadForm = class(TForm)
  published
    Ok, Cancel: TButton;
    Grid: TDbGrid;
    Typed: TPanel;
    { no component of this name in BadForm.form: LUMI1012 }
    Orphan: TButton;
    procedure OkClick(Sender: TObject);
    { OnMouseDown gives Integers: LUMI1021 }
    procedure OkMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
  end;

var
  BadFormInstance: TBadForm;

implementation

{$R *.form}
{$embedstr BadFormCss 'BadForm.css'}

procedure TBadForm.OkClick(Sender: TObject);
begin
end;

procedure TBadForm.OkMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Single);
begin
end;

initialization
  RegisterFormStyle(TBadForm, BadFormCss, 'BadForm.css');

end.
