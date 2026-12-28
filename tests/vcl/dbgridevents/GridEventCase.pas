{ A data grid on a table of four records, on a form that is never shown. The mouse is the grid's own methods: nothing is
  sent to a window. }
unit GridEventCase;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Data.DB,
  fpcunit,
  Vcl.Graphics,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Grid,
  Vcl.MemTable,
  Vcl.DBGrids;
{$ENDREGION}

type
  TGridAccess = class(TDBGrid)
  protected
    { a menu would wait for a person }
    procedure DoHeaderContextMenu(ACol: Integer; const AScreenPt: TPoint); override;
    procedure DoDataContextMenu(ARow: Integer; const AScreenPt: TPoint); override;
  end;

  TGridEventCase = class(TTestCase)
  protected
    Form: TForm;
    Table: TMemTable;
    Source: TDataSource;
    Grid: TGridAccess;
    procedure SetUp; override;
    procedure TearDown; override;
    procedure AddColumn(const AField, ATitle: string);
    { the middle of a cell; the row is the grid's }
    function  CellPoint(ACol, ARow: Integer): TPoint;
    function  TitleRect(ACol: Integer): TRect;
    function  TitlePoint(ACol: Integer): TPoint;
    procedure ScrollTo(ALeft: Integer);
    procedure Key(AKey: Word);
    procedure Design(ADesigning: Boolean);
    procedure Press(const APoint: TPoint; AButton: TMouseButton = mbLeft);
    procedure MoveTo(const APoint: TPoint);
    procedure Release(const APoint: TPoint; AButton: TMouseButton = mbLeft);
    procedure Click(const APoint: TPoint; AButton: TMouseButton = mbLeft);
  end;

implementation

procedure TGridAccess.DoHeaderContextMenu(ACol: Integer; const AScreenPt: TPoint);
begin
end;

procedure TGridAccess.DoDataContextMenu(ARow: Integer; const AScreenPt: TPoint);
begin
end;

procedure TGridEventCase.SetUp;
begin
  Form := TForm.CreateNew(nil);
  Form.SetBounds(0, 0, 640, 480);
  Table := TMemTable.Create(Form);
  Table.FieldDefs.Add('ID', ftInteger);
  Table.FieldDefs.Add('NAME', ftWideString, 20);
  Table.FieldDefs.Add('AMOUNT', ftInteger);
  Table.FieldDefs.Add('PAID', ftBoolean);
  Table.CreateDataSet;
  for var I := 1 to 4 do
    Table.AppendRecord([I, 'name' + IntToStr(I), I * 100, Odd(I)]);
  Table.First;
  Source := TDataSource.Create(Form);
  Source.DataSet := Table;
  Grid := TGridAccess.Create(Form);
  Grid.Parent := Form;
  Grid.SetBounds(0, 0, 600, 400);
  AddColumn('ID', 'No');
  AddColumn('NAME', 'Name');
  AddColumn('AMOUNT', 'Amount');
  Grid.DataSource := Source;
  Form.HandleNeeded;
end;

procedure TGridEventCase.TearDown;
begin
  FreeAndNil(Form);
end;

procedure TGridEventCase.AddColumn(const AField, ATitle: string);
begin
  var Column := Grid.Columns.Add;
  Column.DataField := AField;
  Column.Title := ATitle;
  Column.Width := 100;
end;

function TGridEventCase.CellPoint(ACol, ARow: Integer): TPoint;
begin
  Result := Grid.CellRect(ACol, ARow).CenterPoint;
end;

function TGridEventCase.TitleRect(ACol: Integer): TRect;
begin
  Result := Grid.HeaderColRect(ACol);
end;

function TGridEventCase.TitlePoint(ACol: Integer): TPoint;
begin
  Result := TitleRect(ACol).CenterPoint;
end;

procedure TGridEventCase.ScrollTo(ALeft: Integer);
begin
  Grid.ScrollLeft := ALeft;
end;

procedure TGridEventCase.Design(ADesigning: Boolean);
begin
  Grid.SetDesigning(ADesigning);
end;

procedure TGridEventCase.Key(AKey: Word);
begin
  Grid.KeyDown(AKey, []);
end;

procedure TGridEventCase.Press(const APoint: TPoint; AButton: TMouseButton);
begin
  Grid.MouseDown(AButton, if AButton = mbLeft then [ssLeft] else [ssRight], APoint.X, APoint.Y);
end;

procedure TGridEventCase.MoveTo(const APoint: TPoint);
begin
  Grid.MouseMove([ssLeft], APoint.X, APoint.Y);
end;

procedure TGridEventCase.Release(const APoint: TPoint; AButton: TMouseButton);
begin
  Grid.MouseUp(AButton, [], APoint.X, APoint.Y);
end;

procedure TGridEventCase.Click(const APoint: TPoint; AButton: TMouseButton);
begin
  Press(APoint, AButton);
  Release(APoint, AButton);
end;

end.
