unit MainUnit;

interface

uses
  System.Classes,
  Vcl.Forms,
  Vcl.Panel,
  Vcl.Labels,
  Vcl.Chart,
  Vcl.ListView;

type
  TMainForm = class(TForm)
    SalesCard: TPanel;
    SalesName: TLabel;
    SalesValue: TLabel;
    OrdersCard: TPanel;
    OrdersName: TLabel;
    OrdersValue: TLabel;
    CustomersCard: TPanel;
    CustomersName: TLabel;
    CustomersValue: TLabel;
    StockCard: TPanel;
    StockName: TLabel;
    StockValue: TLabel;
    SalesChart: TChart;
    RecentList: TListView;
    procedure FormCreate(Sender: TObject);
  private
    procedure AddRecent(const ADate, ACustomer, AAmount: string);
  end;

var
  MainForm: TMainForm;

implementation

{$R *.form}

procedure TMainForm.FormCreate(Sender: TObject);
begin
  { sample figures: the application's own data goes here }
  SalesChart.FigureJson.Text := '{"data":[{"type":"bar","x":[1,2,3,4,5,6],' +
    '"y":[820,932,901,1034,1290,1248]}],"layout":{"title":{"text":"$(monthly)"}}}';
  AddRecent('01-15', 'A-101', '420,000');
  AddRecent('01-14', 'B-207', '1,150,000');
  AddRecent('01-12', 'C-033', '88,000');
end;

procedure TMainForm.AddRecent(const ADate, ACustomer, AAmount: string);
begin
  var Item := RecentList.Items.Add;
  Item.Caption := ADate;
  Item.SubItems.Add(ACustomer);
  Item.SubItems.Add(AAmount);
end;

end.
