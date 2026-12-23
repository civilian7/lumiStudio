unit $(Name).Service;

{ The service $(LowerName): its rows are listed, read, added, changed and removed at /$(LowerName). }

interface

{$REGION 'uses'}
uses
  Data.Sql.Components,
  Server.Contract,
  Server.Validation;
{$ENDREGION}

type
  { a row of the table items: Id is its key, RowVersion keeps two changes apart }
  TItem = record
    Id: Int64;
    [VRequired]
    [VMaxLength(40)]
    Name: string;
    [VMaxLength(200)]
    Memo: string;
    [VMin(0)]
    Quantity: Integer;
    RowVersion: Int64;
  end;

  { what is after the ? of /$(LowerName)/find }
  TItemFilter = record
    [VMaxLength(40)]
    Name: string;
  end;

  T$(Name)Service = class(TLumiService)
  strict private
    function FindItems(const ACall: TServiceCall; const AInput: TItemFilter): TArray<TItem>;
  public
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

implementation

procedure T$(Name)Service.Routes(const ARoutes: TServiceRoutes);
begin
  ARoutes.RequireRole('user');
  ARoutes.Table<TItem>('items').Remove.RequireRole('manager');
  ARoutes.Get<TItemFilter, TArray<TItem>>('/find', FindItems).Describe('The items whose name begins with Name');
end;

function T$(Name)Service.FindItems(const ACall: TServiceCall; const AInput: TItemFilter): TArray<TItem>;
begin
  Result := nil;
  var Query := autofree TQuery.Create(nil);
  Query.Database := ACall.Database;
  Query.SQL.Text :=
    '''
    select id, name, memo, quantity, row_version from items
    where substr(name, 1, length(:name)) = :name
    order by name
    ''';
  Query.ParamByName('name').AsString := AInput.Name;
  Query.Open;
  while not Query.Eof and (Length(Result) < ACall.Page.Limit) do
  begin
    var Item: TItem;
    Item.Id := Query.FieldByName('id').AsLargeInt;
    Item.Name := Query.FieldByName('name').AsString;
    Item.Memo := Query.FieldByName('memo').AsString;
    Item.Quantity := Query.FieldByName('quantity').AsInteger;
    Item.RowVersion := Query.FieldByName('row_version').AsLargeInt;
    Result := Result + [Item];
    Query.Next;
  end;
end;

initialization
  RegisterService('$(LowerName)', T$(Name)Service);

end.
