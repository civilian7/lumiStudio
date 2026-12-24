program ShopApp;

{ the converted Shop.dfm with the unit Adapters lumi migrate made (tests/run_migrate.py puts them here): what the form
  file says is in the components }

uses
  System.SysUtils, Vcl.Forms, Shop, Adapters;

begin
  var Form := TShopForm.Create(nil);
  WriteLn(Form.Grid.Bands.Count, ' ', Form.Grid.Bands[1].Caption, ' ', Form.Grid.Bands[0].Title.Text, ' ', Form.NameEdit.MaxNum, ' ',
    Form.NameEdit.Hints.Count, ' ', Form.NameEdit.Skin = Form.Skin, ' ', Assigned(Form.NameEdit.OnValidate), ' ', Form.NameEdit.LabelFont.Height,
    ' ', Form.Host.Frame.Kind = fkFlat, ' ', feTop in Form.Host.Frame.Edges, ' ', Form.NameEdit.Parent = Form.Host);
  Form.Free;
end.
