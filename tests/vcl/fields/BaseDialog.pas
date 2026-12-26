unit BaseDialog;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Forms,
  Vcl.Panel,
  Vcl.Buttons;
{$ENDREGION}

type
  TBaseDialog = class(TForm)
  published
    Footer: TPanel;
    CancelButton: TButton;
    OkButton: TButton;
  end;

implementation

{$R *.form}

end.
