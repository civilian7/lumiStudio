unit StandardDialogUnit;

interface

uses
  System.Classes,
  Vcl.Forms,
  Vcl.Buttons;

type
  TStandardDialog = class(TForm)
  published
    OkButton: TButton;
    CancelButton: TButton;
  public
    { shows the dialog over AOwner; True when it is closed with OK }
    class function Execute(AOwner: TComponent): Boolean;
  end;

implementation

uses
  System.UITypes;

{$R *.form}

class function TStandardDialog.Execute(AOwner: TComponent): Boolean;
begin
  var Dialog := TStandardDialog.Create(AOwner);
  try
    Dialog.Position := poOwnerFormCenter;
    Result := Dialog.ShowModal = mrOk;
  finally
    Dialog.Free;
  end;
end;

end.
