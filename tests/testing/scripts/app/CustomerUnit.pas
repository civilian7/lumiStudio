unit CustomerUnit;

{ A dialog that refuses an empty name, and asks before it loses one. }

interface

uses
  System.SysUtils, System.Classes, System.UITypes, Vcl.Controls, Vcl.Forms, Vcl.Edit, Vcl.Buttons, Vcl.Dialogs;

type
  TCustomerDialog = class(TForm)
    edtName: TEdit;
    btnOk: TButton;
    btnCancel: TButton;
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
  end;

implementation

{$R *.form}

procedure TCustomerDialog.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if ModalResult = mrOk then
    CanClose := edtName.Text <> ''
  else if edtName.Text <> '' then
    CanClose := MessageDlg('Discard ' + edtName.Text + '?', mtConfirmation, [mbYes, mbNo], 0) = mrYes;
end;

end.
