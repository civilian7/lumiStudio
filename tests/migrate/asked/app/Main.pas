unit Main;
interface
uses Windows, SysUtils, Classes, Graphics, Controls, Forms, StdCtrls, IdHTTP, VendorBase, VendorBox;
type
  TMainForm = class(TForm)
    Grid: TVendorGrid;
    Price: TVendorMoneyEdit;
    Sales: TChart;
    procedure GridAsk(Sender: TObject; var AText: string; AKind: TVendorKind);
  public
    procedure Tell;
  end;
var MainForm: TMainForm;
implementation
{$R *.dfm}
procedure TMainForm.GridAsk(Sender: TObject; var AText: string; AKind: TVendorKind);
begin if AKind = vkMoney then AText := AText + '!'; end;
procedure TMainForm.Tell;
var Lines: TStringList; Rows: TVendorRows; Made: TVendorGrid; Text: string;
begin
  Lines := TStringList.Create; Made := TVendorGrid.Create(Self);
  Grid.Load('tea', 2); Grid.Cells[1, 2] := 'x'; Grid[1, 2] := 'y'; Rows := Grid.Rows;
  Text := 'ask'; Grid.OnAsk(Grid, Text, vkMoney);
  Lines.Add(Text); Lines.Add(IntToStr(Grid.MaxLen)); Lines.Add(IntToStr(Made.MaxLen)); Lines.Add(IntToStr(Length(Rows)));
  Lines.Add(BoolToStr(vkDate in Grid.Kinds, True)); Lines.Add(CurrToStr(Price.Amount)); Lines.Add(IntToStr(Ord(Price.Kind)));
  Lines.Add(Grid.ClassParent.ClassName); Lines.Add(Price.Text);
  Lines.Add(BoolToStr(Sales.View3D, True)); Lines.Add(IntToStr(Sales.Look.Size)); Lines.Add(Sales.Look.Note);
  Lines.SaveToFile(ParamStr(1)); Lines.Free; Halt(0);
end;
end.
