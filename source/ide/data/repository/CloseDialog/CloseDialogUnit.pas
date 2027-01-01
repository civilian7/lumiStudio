unit CloseDialogUnit;

interface

uses
  System.Classes,
  Vcl.Forms,
  Vcl.Buttons;

type
  TCloseDialog = class(TForm)
  published
    CloseButton: TButton;
  public
    { shows the dialog over AOwner until it is closed }
    class procedure Execute(AOwner: TComponent);
  end;

implementation

{$R *.form}

class procedure TCloseDialog.Execute(AOwner: TComponent);
begin
  var Dialog := TCloseDialog.Create(AOwner);
  try
    Dialog.Position := poOwnerFormCenter;
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

end.
