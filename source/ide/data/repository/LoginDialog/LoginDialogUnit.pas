unit LoginDialogUnit;

interface

uses
  System.Classes,
  Vcl.Base.Forms,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.Buttons;

type
  TLoginDialog = class(TForm)
  published
    UserLabel: TLabel;
    UserEdit: TEdit;
    PasswordLabel: TLabel;
    PasswordEdit: TEdit;
    OkButton: TButton;
    CancelButton: TButton;
    procedure InputChange(Sender: TObject);
  end;

{ asks for the name (AUserName its start) and the password; False when canceled }
function AskLogin(var AUserName: string; out APassword: string): Boolean;

implementation

uses
  System.SysUtils,
  System.UITypes;

{$R *.form}

function AskLogin(var AUserName: string; out APassword: string): Boolean;
begin
  APassword := '';
  var Dialog := TLoginDialog.Create(nil);
  try
    Dialog.UserEdit.Text := AUserName;
    Dialog.InputChange(nil);
    Result := Dialog.ShowModal = mrOk;
    if Result then
    begin
      AUserName := Trim(Dialog.UserEdit.Text);
      APassword := Dialog.PasswordEdit.Text;
    end;
  finally
    Dialog.Free;
  end;
end;

procedure TLoginDialog.InputChange(Sender: TObject);
begin
  OkButton.Enabled := (Trim(UserEdit.Text) <> '') and (PasswordEdit.Text <> '');
end;

end.
