unit SalesForm;

interface

{$REGION 'uses'}
uses
  System.Classes,
  Vcl.Forms,
  Shop.Core;
{$ENDREGION}

type
  TSalesForm = class(TForm)
  public
    Core: TShopCore;
  end;

implementation

{$R *.form}

end.
