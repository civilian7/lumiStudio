unit YesNoDialogUnit;

interface

uses
  System.Classes,
  Vcl.Forms,
  Vcl.Buttons;

type
  TYesNoDialog = class(TForm)
  published
    YesButton: TButton;
    NoButton: TButton;
  public
    { shows the dialog over AOwner; True when the answer is yes }
    class function Execute(AOwner: TComponent): Boolean;
  end;

implementation

uses
  System.UITypes;

{$R *.form}

class function TYesNoDialog.Execute(AOwner: TComponent): Boolean;
begin
  var Dialog := TYesNoDialog.Create(AOwner);
  try
    Dialog.Position := poOwnerFormCenter;
    Result := Dialog.ShowModal = mrYes;
  finally
    Dialog.Free;
  end;
end;

end.
