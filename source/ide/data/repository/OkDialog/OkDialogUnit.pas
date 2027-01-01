unit OkDialogUnit;

interface

uses
  System.Classes,
  Vcl.Forms,
  Vcl.Buttons;

type
  TOkDialog = class(TForm)
  published
    OkButton: TButton;
  public
    { shows the dialog over AOwner until it is closed }
    class procedure Execute(AOwner: TComponent);
  end;

implementation

{$R *.form}

class procedure TOkDialog.Execute(AOwner: TComponent);
begin
  var Dialog := TOkDialog.Create(AOwner);
  try
    Dialog.Position := poOwnerFormCenter;
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

end.
