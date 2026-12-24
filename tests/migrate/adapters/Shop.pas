unit Shop;
interface
uses Windows, Classes, Forms, VendorEdits;
type
  TShopForm = class(TForm)
    procedure NameEditValidate(Sender: TObject; var AValue: Variant; var Error: Boolean);
    procedure NameEditLeaveField(Sender: TObject);
    procedure GridDrawBand(Sender: TObject; ACanvas: TCanvas;
      ABand: Integer; const R: TRect; AState: TVendorState);
  end;
implementation
end.
