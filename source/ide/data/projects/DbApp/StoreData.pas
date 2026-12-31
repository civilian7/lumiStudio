unit StoreData;

{ The data of the program: the database, its tables and their data sources. The forms show what is here. }

interface

uses
  System.Classes,
  Data.DB,
  Data.Sql.Components,
  Data.Sql.SQLite.Database,
  Vcl.Base.ExtCtrls;

type
  TStoreModule = class(TDataModule)
  published
    Database: TDatabase;
    Customers: TTable;
    CustomerSource: TDataSource;
    procedure CustomersFilterRecord(ADataSet: TDataSet; var AAccept: Boolean);
  private
    FSearchText: string;
  public
    { opens the database in AFileName, made with its tables when it is not there }
    procedure OpenStore(const AFileName: string);
    { shows the customers whose name holds AText; '' shows all }
    procedure Search(const AText: string);
  end;

var
  StoreModule: TStoreModule;

implementation

uses
  System.SysUtils;

{$R *.form}

procedure TStoreModule.OpenStore(const AFileName: string);
begin
  ForceDirectories(ExtractFilePath(AFileName));
  Database.DatabaseName := AFileName;
  Database.Connected := True;
  Database.Connection.Execute('create table if not exists customers(' +
    'id integer primary key autoincrement, name varchar(30) not null, phone varchar(20), memo varchar(40))');
  Customers.Open;
end;

procedure TStoreModule.Search(const AText: string);
begin
  FSearchText := Trim(AText).ToLower;
  Customers.Filtered := False;
  Customers.Filtered := FSearchText <> '';
end;

procedure TStoreModule.CustomersFilterRecord(ADataSet: TDataSet; var AAccept: Boolean);
begin
  AAccept := ADataSet.FieldByName('name').AsString.ToLower.Contains(FSearchText);
end;

end.
