unit AddressFrame;

{ A frame with a form file of its own, for ShellFrameTests. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Edit;
{$ENDREGION}

type
  TAddressFrame = class(TWinFrame)
    CityEdit: TEdit;
  end;

implementation

{$R *.form}

end.
