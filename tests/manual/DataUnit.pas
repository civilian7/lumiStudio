unit DataUnit;

{ What is not on a screen: the data, a menu another form opens. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  Data.DB,
  Data.Rest.Connection,
  Vcl.MemTable,
  Vcl.Bar,
  Vcl.Base.ExtCtrls;
{$ENDREGION}

type
  TDataUnitModule = class(TDataModule)
  published
    Backend: TRestConnection;
    Orders: TMemTable;
    OrderSource: TDataSource;
    GridMenu: TPopupMenu;
    procedure FirstClick(ASender: TObject);
  end;

var
  DataUnitModule: TDataUnitModule;

implementation

{$R *.form}

procedure TDataUnitModule.FirstClick(ASender: TObject);
begin
  Orders.First;
end;

end.
