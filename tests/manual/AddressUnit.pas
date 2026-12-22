unit AddressUnit;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Frame,
  Vcl.Labels,
  Vcl.Edit;
{$ENDREGION}

type
  TAddressFrame = class(TFrame)
  published
    CityLabel: TLabel;
    CityEdit: TEdit;
    StreetEdit: TEdit;
  end;

implementation

{$R *.form}

end.
