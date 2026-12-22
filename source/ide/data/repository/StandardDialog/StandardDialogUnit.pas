unit StandardDialogUnit;

interface

uses
  System.Classes,
  Vcl.Base.Forms,
  Vcl.Buttons;

type
  TStandardDialog = class(TForm)
  published
    OkButton: TButton;
    CancelButton: TButton;
  end;

implementation

{$R *.form}


end.
