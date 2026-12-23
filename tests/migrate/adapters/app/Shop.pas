unit Shop;

interface

uses
  System.SysUtils, System.Classes, System.Types, Vcl.Graphics, Vcl.Forms, Vcl.Controls, Adapters;

type
  TShopForm = class(TForm)
  published
    Skin: TVendorSkinController;
    Host: TVendorShell;
    NameEdit: TVendorTextEdit;
    Grid: TVendorDataView;
    procedure NameEditValidate(Sender: TObject; var AValue: Variant; var Error: Boolean);
    procedure NameEditLeaveField(Sender: TObject);
    procedure GridDrawBand(Sender: TObject; ACanvas: TCanvas; ABand: Integer; const R: TRect; AState: TVendorState);
  end;

implementation

{$R *.form}

procedure TShopForm.NameEditValidate(Sender: TObject; var AValue: Variant; var Error: Boolean);
begin
end;

procedure TShopForm.NameEditLeaveField(Sender: TObject);
begin
end;

procedure TShopForm.GridDrawBand(Sender: TObject; ACanvas: TCanvas; ABand: Integer; const R: TRect; AState: TVendorState);
begin
end;

end.
