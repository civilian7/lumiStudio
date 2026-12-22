unit Customers.Service;

{ The tests' business service: customers in a table, a page at a time, changed against a row version. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sql.Components,
  Server.Contract,
  Server.Validation;
{$ENDREGION}

type
  TCustomerInput = record
    [VRequired]
    [VMaxLength(40)]
    Name: string;
    [VMaxLength(20)]
    Phone: string;
    [VEmail]
    Email: string;
    RowVersion: Int64;
  end;

  TCustomer = record
    Id: Int64;
    Name, Phone, Email: string;
    RowVersion: Int64;
  end;

  TCustomerPage = record
    Items: TArray<TCustomer>;
    { the address of the next page; empty at the last }
    Next: string;
  end;

  TCustomerService = class(TLumiService)
  strict private
    function CreateCustomer(const ACall: TServiceCall; const AInput: TCustomerInput): TCustomer;
    procedure DeleteCustomer(const ACall: TServiceCall);
    function GetCustomer(const ACall: TServiceCall; const AInput: TNoInput): TCustomer;
    function ListCustomers(const ACall: TServiceCall; const AInput: TNoInput): TCustomerPage;
    function LoadCustomer(const ACall: TServiceCall; AId: Int64): TCustomer;
    function UpdateCustomer(const ACall: TServiceCall; const AInput: TCustomerInput): TCustomer;
  public
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

const
  CustomersTable =
    '''
    create table customers (id integer primary key, name text not null, phone text not null, email text not null,
      row_version integer not null)
    ''';

implementation

procedure TCustomerService.Routes(const ARoutes: TServiceRoutes);
begin
  ARoutes.RequireRole('sales');
  ARoutes.Get<TCustomerPage>('', ListCustomers);
  ARoutes.Get<TCustomer>('/:id', GetCustomer);
  ARoutes.Post<TCustomerInput, TCustomer>('', CreateCustomer);
  ARoutes.Put<TCustomerInput, TCustomer>('/:id', UpdateCustomer);
  ARoutes.Delete('/:id', DeleteCustomer).RequireRole('manager');
end;

function ReadRow(AQuery: TQuery): TCustomer;
begin
  Result.Id := AQuery.FieldByName('id').AsLargeInt;
  Result.Name := AQuery.FieldByName('name').AsString;
  Result.Phone := AQuery.FieldByName('phone').AsString;
  Result.Email := AQuery.FieldByName('email').AsString;
  Result.RowVersion := AQuery.FieldByName('row_version').AsLargeInt;
end;

function TCustomerService.LoadCustomer(const ACall: TServiceCall; AId: Int64): TCustomer;
begin
  var Query := autofree TQuery.Create(nil);
  Query.Database := ACall.Database;
  Query.SQL.Text := 'select id, name, phone, email, row_version from customers where id = :id';
  Query.ParamByName('id').AsLargeInt := AId;
  Query.Open;
  if Query.Eof then
    raise EServiceError.Create(404, 'there is no such customer');
  Result := ReadRow(Query);
end;

function TCustomerService.GetCustomer(const ACall: TServiceCall; const AInput: TNoInput): TCustomer;
begin
  Result := LoadCustomer(ACall, ACall.PathInteger('id'));
end;

function TCustomerService.ListCustomers(const ACall: TServiceCall; const AInput: TNoInput): TCustomerPage;
begin
  Result.Items := nil;
  Result.Next := '';
  var Page := ACall.Page;
  var Query := autofree TQuery.Create(nil);
  Query.Database := ACall.Database;
  Query.SQL.Text :=
    'select id, name, phone, email, row_version from customers order by id limit :rows offset :first';
  { one more than asked tells whether there is a next page }
  Query.ParamByName('rows').AsInteger := Page.Limit + 1;
  Query.ParamByName('first').AsInteger := Page.Offset;
  Query.Open;
  while not Query.Eof do
  begin
    if Length(Result.Items) = Page.Limit then
    begin
      Result.Next := $'/customers?offset={Page.Offset + Page.Limit}&limit={Page.Limit}';
      Break;
    end;
    Result.Items := Result.Items + [ReadRow(Query)];
    Query.Next;
  end;
end;

function TCustomerService.CreateCustomer(const ACall: TServiceCall; const AInput: TCustomerInput): TCustomer;
begin
  var Query := autofree TQuery.Create(nil);
  Query.Database := ACall.Database;
  Query.SQL.Text :=
    '''
    insert into customers (name, phone, email, row_version) values (:name, :phone, :email, 1)
    returning id, name, phone, email, row_version
    ''';
  Query.ParamByName('name').AsString := AInput.Name;
  Query.ParamByName('phone').AsString := AInput.Phone;
  Query.ParamByName('email').AsString := AInput.Email;
  Query.Open;
  Result := ReadRow(Query);
end;

function TCustomerService.UpdateCustomer(const ACall: TServiceCall; const AInput: TCustomerInput): TCustomer;
begin
  var CustomerId := ACall.PathInteger('id');
  var Query := autofree TQuery.Create(nil);
  Query.Database := ACall.Database;
  Query.SQL.Text :=
    '''
    update customers set name = :name, phone = :phone, email = :email, row_version = row_version + 1
    where id = :id and row_version = :version
    ''';
  Query.ParamByName('name').AsString := AInput.Name;
  Query.ParamByName('phone').AsString := AInput.Phone;
  Query.ParamByName('email').AsString := AInput.Email;
  Query.ParamByName('id').AsLargeInt := CustomerId;
  Query.ParamByName('version').AsLargeInt := AInput.RowVersion;
  Query.ExecSQL;

  { a 404 when the row is gone, else someone changed it }
  Result := LoadCustomer(ACall, CustomerId);
  if Query.RowsAffected = 0 then
    raise EServiceError.Create(409, 'the customer was changed by someone else');
end;

procedure TCustomerService.DeleteCustomer(const ACall: TServiceCall);
begin
  var Query := autofree TQuery.Create(nil);
  Query.Database := ACall.Database;
  Query.SQL.Text := 'delete from customers where id = :id';
  Query.ParamByName('id').AsLargeInt := ACall.PathInteger('id');
  Query.ExecSQL;
  if Query.RowsAffected = 0 then
    raise EServiceError.Create(404, 'there is no such customer');
end;

initialization
  RegisterService('customers', TCustomerService);

end.
