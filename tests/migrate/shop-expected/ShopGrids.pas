unit ShopGrids;

interface

uses
  System.Classes, DelphiGrid;

type
  { a component of the shop's own }
  TShopGrid = class(TStringGrid)
  private
    FBanded: Boolean;
    FFilled: Integer;
    function GetFull: Boolean;
  public
    procedure AddRow(const AName: string; ACount: Integer);
    procedure SaveToExcel(const AFileName: string);
    property IsFull: Boolean read GetFull;
  published
    property Banded: Boolean read FBanded write FBanded default False;
  end;

implementation

uses
  System.SysUtils;

procedure TShopGrid.AddRow(const AName: string; ACount: Integer);
begin
  Inc(FFilled);
  if FFilled >= RowCount then
    RowCount := FFilled + 1;
  Cells[0, FFilled] := AName;
  Cells[1, FFilled] := IntToStr(ACount);
end;

function TShopGrid.GetFull: Boolean;
begin
  Result := FFilled > 1000;
end;

procedure TShopGrid.SaveToExcel(const AFileName: string);
var
  Lines: TStringList;
  I: Integer;
begin
  Lines := TStringList.Create;
  try
    for I := 0 to RowCount - 1 do
      Lines.Add(Rows[I].CommaText);
    Lines.SaveToFile(AFileName);
  finally
    Lines.Free;
  end;
end;

end.
