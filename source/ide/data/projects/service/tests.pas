unit $(Name).Service.Tests;

interface

{$REGION 'uses'}
uses
  fpcunit,
  testregistry,
  $(Name).Service,
  Server.Contract,
  Server.TestHost;
{$ENDREGION}

type
  T$(Name)Tests = class(TTestCase)
  strict private
    FHost: TServiceTestHost;
    function AddItem(const AName: string): TItem;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Add_AnswersTheStoredRow;
    procedure Add_WithoutName_Is400;
    procedure Change_StaleVersion_IsConflict;
    procedure Find_ByTheStartOfTheName;
    procedure Remove_NeedsTheManager;
    procedure WithoutTheRole_IsRefused;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Components;
{$ENDREGION}

procedure T$(Name)Tests.SetUp;
begin
  FHost := TServiceTestHost.Create(T$(Name)Service, 'sqlite::memory:');
  FHost.UseDatabase(
    procedure(ADatabase: TDatabase)
    begin
      var Query := autofree TQuery.Create(nil);
      Query.Database := ADatabase;
      Query.SQL.Text := 'create table items (id integer primary key, name text not null, memo text not null, ' +
        'quantity integer not null, row_version integer not null)';
      Query.ExecSQL;
    end);
  FHost.LoginAs('kim', ['user']);
end;

procedure T$(Name)Tests.TearDown;
begin
  FreeAndNil(FHost);
end;

function T$(Name)Tests.AddItem(const AName: string): TItem;
begin
  var Item := Default(TItem);
  Item.Name := AName;
  Item.Quantity := 3;
  Result := FHost.Post<TItem, TItem>('', Item);
end;

procedure T$(Name)Tests.Add_AnswersTheStoredRow;
begin
  var Added := AddItem('pencil');
  AssertEquals('pencil', FHost.Get<TItem>($'/{Added.Id}').Name);
  AssertEquals(1, Length(FHost.Get<TPage<TItem>>('').Items));
end;

procedure T$(Name)Tests.Add_WithoutName_Is400;
begin
  AssertEquals(400, FHost.Send('POST', '', '{"Quantity":1}'));
end;

procedure T$(Name)Tests.Change_StaleVersion_IsConflict;
begin
  var Item := AddItem('pencil');
  FHost.Put<TItem, TItem>($'/{Item.Id}', Item);
  { Item still has the version from before the change }
  FHost.ExpectStatus(409).Put<TItem, TItem>($'/{Item.Id}', Item);
end;

procedure T$(Name)Tests.Find_ByTheStartOfTheName;
begin
  AddItem('pencil');
  AddItem('pen');
  AddItem('eraser');
  AssertEquals(2, Length(FHost.Get<TArray<TItem>>('/find?name=pen')));
end;

procedure T$(Name)Tests.Remove_NeedsTheManager;
begin
  var Item := AddItem('pencil');
  FHost.ExpectStatus(403).Delete($'/{Item.Id}');
  FHost.LoginAs('lee', ['user', 'manager']);
  FHost.Delete($'/{Item.Id}');
  FHost.ExpectStatus(404).Get<TItem>($'/{Item.Id}');
end;

procedure T$(Name)Tests.WithoutTheRole_IsRefused;
begin
  FHost.LoginAs('park', []);
  FHost.ExpectStatus(403).Get<TPage<TItem>>('');
end;

initialization
  RegisterTest(T$(Name)Tests);

end.
