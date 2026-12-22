unit CustomerTests;

{ The customers service as its own tests would have it. }

interface

{$REGION 'uses'}
uses
  fpcunit,
  testregistry,
  Customers.Service,
  Server.TestHost;
{$ENDREGION}

type
  TCustomerTests = class(TTestCase)
  strict private
    FHost: TServiceTestHost;
    function InputOf(const AName: string; ARowVersion: Int64 = 0): TCustomerInput;
    function RowCount: Integer;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Create_AnswersTheStoredRow;
    procedure Create_ShortNameOnly_IsEnough;
    procedure Create_WithoutName_Is400WithTheField;
    procedure Create_LongName_Is400;
    procedure Create_BadEmail_Is400;
    procedure Get_MissingRow_Is404;
    procedure Get_NumberThatIsNone_Is400;
    procedure List_ComesInPages;
    procedure List_BadLimit_Is400;
    procedure Update_StaleVersion_Is409AndChangesNothing;
    procedure Update_MissingRow_Is404;
    procedure Delete_NeedsBothRoles;
    procedure NoToken_Is401;
    procedure NoRole_Is403;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Components,
  TestChk;
{$ENDREGION}

procedure TCustomerTests.SetUp;
begin
  FHost := TServiceTestHost.Create(TCustomerService, 'sqlite::memory:');
  FHost.UseDatabase(
    procedure(ADatabase: TDatabase)
    begin
      var Query := autofree TQuery.Create(nil);
      Query.Database := ADatabase;
      Query.SQL.Text := CustomersTable;
      Query.ExecSQL;
    end);
  FHost.LoginAs('kim', ['sales']);
end;

procedure TCustomerTests.TearDown;
begin
  FreeAndNil(FHost);
end;

function TCustomerTests.InputOf(const AName: string; ARowVersion: Int64): TCustomerInput;
begin
  Result.Name := AName;
  Result.Phone := '02-123-4567';
  Result.Email := 'office@example.com';
  Result.RowVersion := ARowVersion;
end;

function TCustomerTests.RowCount: Integer;
begin
  Result := Length(FHost.Get<TCustomerPage>('').Items);
end;

procedure TCustomerTests.Create_AnswersTheStoredRow;
begin
  var Added := FHost.Post<TCustomerInput, TCustomer>('', InputOf('한빛상사'));
  Chk.AreEqual(201, FHost.LastStatus, 'status');
  Chk.AreEqual('한빛상사', Added.Name, 'name');
  Chk.AreEqual(Int64(1), Added.RowVersion, 'version');

  var Stored := FHost.Get<TCustomer>($'/{Added.Id}');
  Chk.AreEqual('office@example.com', Stored.Email, 'email');
end;

procedure TCustomerTests.Create_ShortNameOnly_IsEnough;
begin
  Chk.AreEqual(201, FHost.Send('POST', '', '{"name":"A"}'), 'status');
end;

procedure TCustomerTests.Create_WithoutName_Is400WithTheField;
begin
  Chk.AreEqual(400, FHost.Send('POST', '', '{"Phone":"1"}'), 'status');
  Chk.Contains(FHost.LastBody, '"field":"Name"', 'the field');
  Chk.Contains(FHost.LastBody, '"rule":"required"', 'the rule');
  Chk.Contains(FHost.LastHeaders.Values['Content-Type'], 'application/problem+json', 'the type');
  Chk.AreEqual(0, RowCount, 'nothing was stored');
end;

procedure TCustomerTests.Create_LongName_Is400;
begin
  FHost.ExpectStatus(400).Post<TCustomerInput, TCustomer>('', InputOf(StringOfChar('x', 41)));
  Chk.Contains(FHost.LastBody, 'maxLength', 'the rule');
end;

procedure TCustomerTests.Create_BadEmail_Is400;
begin
  Chk.AreEqual(400, FHost.Send('POST', '', '{"Name":"a","Email":"nobody"}'), 'status');
end;

procedure TCustomerTests.Get_MissingRow_Is404;
begin
  FHost.ExpectStatus(404).Get<TCustomer>('/77');
end;

procedure TCustomerTests.Get_NumberThatIsNone_Is400;
begin
  FHost.ExpectStatus(400).Get<TCustomer>('/seven');
end;

procedure TCustomerTests.List_ComesInPages;
begin
  for var I := 1 to 5 do
    FHost.Post<TCustomerInput, TCustomer>('', InputOf('customer ' + IntToStr(I)));

  var First := FHost.Get<TCustomerPage>('?limit=2');
  Chk.AreEqual(2, Length(First.Items), 'first page');
  Chk.AreEqual('/customers?offset=2&limit=2', First.Next, 'where the next is');
  var Last := FHost.Get<TCustomerPage>('?offset=4&limit=2');
  Chk.AreEqual(1, Length(Last.Items), 'last page');
  Chk.AreEqual('', Last.Next, 'no next');
end;

procedure TCustomerTests.List_BadLimit_Is400;
begin
  Chk.AreEqual(400, FHost.Send('GET', '?limit=0'), 'none');
  Chk.AreEqual(400, FHost.Send('GET', '?limit=many'), 'not a number');
  Chk.AreEqual(400, FHost.Send('GET', '?offset=-1'), 'before the first');
  Chk.AreEqual(200, FHost.Send('GET', '?limit=100000'), 'more than the server gives is what it gives');
end;

procedure TCustomerTests.Update_StaleVersion_Is409AndChangesNothing;
begin
  var Added := FHost.Post<TCustomerInput, TCustomer>('', InputOf('first'));
  var Place := $'/{Added.Id}';
  var Second := FHost.Put<TCustomerInput, TCustomer>(Place, InputOf('second', Added.RowVersion));
  Chk.AreEqual(Int64(2), Second.RowVersion, 'version');

  FHost.ExpectStatus(409).Put<TCustomerInput, TCustomer>(Place, InputOf('stale', Added.RowVersion));
  Chk.AreEqual('second', FHost.Get<TCustomer>(Place).Name, 'the name');
end;

procedure TCustomerTests.Update_MissingRow_Is404;
begin
  FHost.ExpectStatus(404).Put<TCustomerInput, TCustomer>('/77', InputOf('nobody', 1));
end;

procedure TCustomerTests.Delete_NeedsBothRoles;
begin
  var Added := FHost.Post<TCustomerInput, TCustomer>('', InputOf('first'));
  FHost.ExpectStatus(403).Delete($'/{Added.Id}');
  FHost.LoginAs('lee', ['manager']);
  FHost.ExpectStatus(403).Delete($'/{Added.Id}');
  FHost.LoginAs('lee', ['Sales', 'manager']);
  FHost.Delete($'/{Added.Id}');
  Chk.AreEqual(204, FHost.LastStatus, 'status');
  Chk.AreEqual(0, RowCount, 'gone');
end;

procedure TCustomerTests.NoToken_Is401;
begin
  FHost.Logout;
  Chk.AreEqual(401, FHost.Send('GET', ''), 'status');
  Chk.AreEqual('Bearer', FHost.LastHeaders.Values['WWW-Authenticate'], 'how to sign in');
end;

procedure TCustomerTests.NoRole_Is403;
begin
  FHost.LoginAs('park', []);
  Chk.AreEqual(403, FHost.Send('GET', ''), 'status');
end;

initialization
  RegisterTest(TCustomerTests);

end.
