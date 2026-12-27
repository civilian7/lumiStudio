unit PartsForm;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Forms,
  Vcl.Memo,
  Vcl.Base.StdCtrls,
  BaseForm,
  AddressFrame;
{$ENDREGION}

type
  TPartsForm = class(TBaseForm)
    PartsLogo: TImage;
    PartsNote: TMemo;
    Common: TMemo;
    Address: TAddressFrame;
  end;

implementation

{$R *.form}

end.
