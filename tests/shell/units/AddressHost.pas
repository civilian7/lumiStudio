unit AddressHost;

{ A form with a frame placed on it in its form file, for ShellFrameTests. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Forms,
  AddressFrame;
{$ENDREGION}

type
  THostForm = class(TForm)
    HomeAddress: TAddressFrame;
  end;

implementation

{$R *.form}

initialization
  RegisterClass(TAddressFrame);

end.
