unit DeskUnit;

{ A form whose buttons open modal windows of every kind, for the tests that answer them (tests/testing/scripts and modal). }

interface

uses
  System.SysUtils, System.Classes, System.UITypes, Vcl.Controls, Vcl.Forms, Vcl.Edit, Vcl.Buttons, Vcl.Labels, Vcl.Timers, Vcl.Panel,
  Vcl.Dialogs, Vcl.InlineDialog;

type
  TDeskForm = class(TForm)
    btnDelete: TButton;
    btnCustomer: TButton;
    btnInside: TButton;
    btnName: TButton;
    btnOpen: TButton;
    btnBox: TButton;
    btnInline: TButton;
    btnLate: TButton;
    lblState: TLabel;
    dlgPart: TInlineDialog;
    btnPart: TButton;
    tmrLate: TTimer;
    procedure btnDeleteClick(Sender: TObject);
    procedure btnCustomerClick(Sender: TObject);
    procedure btnNameClick(Sender: TObject);
    procedure btnOpenClick(Sender: TObject);
    procedure btnBoxClick(Sender: TObject);
    procedure btnInlineClick(Sender: TObject);
    procedure btnLateClick(Sender: TObject);
    procedure tmrLateTimer(Sender: TObject);
  end;

implementation

uses
  Winapi.Windows, Vcl.InputDialog, CustomerUnit;

{$R *.form}

procedure TDeskForm.btnDeleteClick(Sender: TObject);
begin
  if MessageDlg('Delete the order?', mtConfirmation, [mbYes, mbNo], 0) = mrYes then
    lblState.Caption := 'deleted'
  else
    lblState.Caption := 'kept';
end;

procedure TDeskForm.btnCustomerClick(Sender: TObject);
begin
  var Dialog := TCustomerDialog.Create(nil);
  try
    if Sender = btnInside then
      Dialog.ModalInside := miInside;
    if Dialog.ShowModal = mrOk then
      lblState.Caption := Dialog.edtName.Text
    else
      lblState.Caption := 'cancelled';
  finally
    Dialog.Free;
  end;
end;

procedure TDeskForm.btnNameClick(Sender: TObject);
begin
  var Name := 'Lee';
  if InputQuery('Rename', 'New name', Name) then
    lblState.Caption := Name
  else
    lblState.Caption := 'not renamed';
end;

procedure TDeskForm.btnOpenClick(Sender: TObject);
begin
  var Dialog := TOpenDialog.Create(Self);
  try
    if Dialog.Execute then
      lblState.Caption := Dialog.FileName + ' of ' + IntToStr(Dialog.Files.Count)
    else
      lblState.Caption := 'no file';
  finally
    Dialog.Free;
  end;
end;

procedure TDeskForm.btnBoxClick(Sender: TObject);
begin
  if Application.MessageBox('Try again?', 'Desk', MB_RETRYCANCEL) = IDRETRY then
    lblState.Caption := 'again'
  else
    lblState.Caption := 'given up';
end;

procedure TDeskForm.btnInlineClick(Sender: TObject);
begin
  lblState.Caption := 'inline ' + IntToStr(dlgPart.ShowModal);
end;

procedure TDeskForm.btnLateClick(Sender: TObject);
begin
  tmrLate.Enabled := True;
end;

procedure TDeskForm.tmrLateTimer(Sender: TObject);
begin
  tmrLate.Enabled := False;
  btnDelete.Click;
end;

end.
