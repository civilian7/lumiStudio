unit Server.Tables;

{ What ARoutes.Table serves: the rows of one table, listed, read, added, changed and removed. The record says it all:

    TCustomer = record
      Id: Int64;                      the key, column id. A number is made by the database, a text comes with the row
      [VRequired] [VMaxLength(40)]
      Name: string;                   column name; the rules hold as for any input
      [VColumn('phone_no')]
      PhoneNumber: string;            phone_number without the attribute
      RowVersion: Int64;              when it is there: a change must carry the version it was read with, else 409
    end;

  Only the fields of the record come out, whatever else the table holds. A list is a page (offset, limit) in the order
  of the key. What needs more - a filter, a join, a rule over two fields - is a route written by hand. }

interface

{$REGION 'uses'}
uses
  System.TypInfo,
  Server.Contract;
{$ENDREGION}

type
  TTableRoute = (trList, trRead, trAdd, trChange, trRemove);

{ the work of a route over ATable, whose row is the record ARow; AAddress: the list's, for the address of the next page.
  EServiceSetup says what is wrong with the record or the table's name }
function TableWork(ARoute: TTableRoute; const ATable, ADatabase, AAddress: string; ARow: PTypeInfo): TRouteWork;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.DateUtils,
  System.Rtti,
  System.Json,
  System.JsonMapper,
  Data.DB,
  Data.Sql.Components,
  Data.Sql.Connection.Pool,
  Data.Sql.Provider,
  Server.Validation;
{$ENDREGION}

const
  KeyField = 'Id';
  VersionField = 'RowVersion';
  FirstVersion = 1;

type
  TTableColumn = record
    { the JSON's name and the table's }
    Key, Column: string;
    FieldType: PTypeInfo;
    IsKey, IsVersion: Boolean;
  end;

  ITableRows = interface
    function List(const ACall: TServiceCall): string;
    function Read(const ACall: TServiceCall): string;
    function Add(const ACall: TServiceCall; AInput: TJsonObject): string;
    function Change(const ACall: TServiceCall; AInput: TJsonObject): string;
    function Remove(const ACall: TServiceCall): string;
  end;

  TTableRows = class(TInterfacedObject, ITableRows)
  strict private
    FAddress, FDatabase, FTable: string;
    FColumns: TArray<TTableColumn>;
    FKey: TTableColumn;
    FVersion: TTableColumn;
    procedure AddColumn(AField: TRttiField);
    { the names of the columns, a comma between them }
    function ColumnList: string;
    function NewQuery(const ACall: TServiceCall; const ASql: string): TQuery;
    function InsertSql(const ADialect: string; const ANames, AValues: string): string;
    { the row of a key as the answer; 404 when there is none }
    function Load(const ACall: TServiceCall; const AKey: Variant): string;
    { the key in the address }
    function PathKey(const ACall: TServiceCall): Variant;
    procedure SetValue(AQuery: TQuery; const AColumn: TTableColumn; AInput: TJsonObject);
    procedure WriteRow(AQuery: TQuery; ARow: TJsonObject);
  public
    constructor Create(const ATable, ADatabase, AAddress: string; ARow: PTypeInfo);
    function List(const ACall: TServiceCall): string;
    function Read(const ACall: TServiceCall): string;
    function Add(const ACall: TServiceCall; AInput: TJsonObject): string;
    function Change(const ACall: TServiceCall; AInput: TJsonObject): string;
    function Remove(const ACall: TServiceCall): string;
  end;

{ CustomerName -> customer_name, VATRate -> vat_rate }
function ColumnOf(const AField: string): string;
begin
  Result := '';
  for var I := 1 to Length(AField) do
  begin
    var IsUpper := CharInSet(AField[I], ['A'..'Z']);
    var StartsWord := IsUpper and (I > 1) and (AField[I - 1] <> '_') and
      (not CharInSet(AField[I - 1], ['A'..'Z']) or ((I < Length(AField)) and CharInSet(AField[I + 1], ['a'..'z'])));
    Result := Result + (if StartsWord then '_' else '') + LowerCase(AField[I]);
  end;
end;

{ it goes into the SQL as it is: letters, digits and _ , a point between a schema and a table }
function IsSqlName(const AText: string; AWithSchema: Boolean): Boolean;
begin
  Result := AText <> '';
  for var Part in AText.Split(['.']) do
  begin
    Result := Result and (Part <> '') and not CharInSet(Part[1], ['0'..'9']);
    for var Character in Part do
      Result := Result and (CharInSet(Character, ['0'..'9', 'a'..'z', 'A'..'Z', '_']) or (Ord(Character) > 127));
  end;
  Result := Result and (AWithSchema or not AText.Contains('.'));
end;

constructor TTableRows.Create(const ATable, ADatabase, AAddress: string; ARow: PTypeInfo);
begin
  inherited Create;
  FTable := ATable;
  FDatabase := ADatabase;
  FAddress := AAddress;
  if not IsSqlName(ATable, True) then
    raise EServiceSetup.CreateFmt('"%s" is not the name of a table', [ATable]);

  var Context := TRttiContext.Create;
  for var Field in Context.GetType(ARow).GetFields do
    AddColumn(Field);
  if FKey.Key = '' then
    raise EServiceSetup.CreateFmt('table %s: %s has no field %s for the key', [ATable, ARow^.Name, KeyField]);
end;

procedure TTableRows.AddColumn(AField: TRttiField);
begin
  var Added := Default(TTableColumn);
  Added.Key := AField.Name;
  Added.Column := ColumnOf(AField.Name);
  Added.FieldType := AField.FieldType.Handle;
  Added.IsKey := SameText(AField.Name, KeyField);
  Added.IsVersion := SameText(AField.Name, VersionField);
  for var Attribute in AField.GetAttributes do
    if Attribute is JsonIgnoreAttribute then
      Exit
    else if Attribute is JsonNameAttribute then
      Added.Key := JsonNameAttribute(Attribute).Name
    else if Attribute is VColumnAttribute then
      Added.Column := VColumnAttribute(Attribute).Column;

  var Kind := Added.FieldType^.Kind;
  var Place := Format('table %s: the field %s ', [FTable, AField.Name]);
  if Kind in [tkRecord, tkDynArray] then
    raise EServiceSetup.Create(Place + 'is not a column''s: one value only');
  if Added.IsKey and not (Kind in [tkInteger, tkInt64, tkUString]) then
    raise EServiceSetup.Create(Place + 'is the key: a whole number or a text');
  if Added.IsVersion and not (Kind in [tkInteger, tkInt64]) then
    raise EServiceSetup.Create(Place + 'must be a whole number');
  if not IsSqlName(Added.Column, False) then
    raise EServiceSetup.CreateFmt('%shas "%s", which is not the name of a column', [Place, Added.Column]);

  FColumns := FColumns + [Added];
  if Added.IsKey then
    FKey := Added;
  if Added.IsVersion then
    FVersion := Added;
end;

function TTableRows.ColumnList: string;
begin
  Result := '';
  for var Column in FColumns do
    Result := Result + (if Result = '' then '' else ', ') + Column.Column;
end;

function TTableRows.NewQuery(const ACall: TServiceCall; const ASql: string): TQuery;
begin
  Result := TQuery.Create(nil);
  Result.Database := ACall.Database(FDatabase);
  Result.SQL.Text := ASql;
end;

function TTableRows.PathKey(const ACall: TServiceCall): Variant;
begin
  Result := if FKey.FieldType^.Kind = tkUString then Variant(ACall.PathText('id'))
    else Variant(ACall.PathInteger('id'));
end;

{ a date is told from a number by its type: the same three the mapper knows }
function IsDate(AType: PTypeInfo): Boolean;
begin
  Result := (AType = TypeInfo(TDateTime)) or (AType = TypeInfo(TDate)) or (AType = TypeInfo(TTime));
end;

procedure SetDate(AParam: TParam; AType: PTypeInfo; const AText: string);
begin
  var Moment: TDateTime := if AText = '' then 0 else ISO8601ToDate(AText, False);
  if Moment = 0 then
  begin
    AParam.DataType := ftDateTime;
    AParam.Clear;
  end
  else if AType = TypeInfo(TDate) then
    AParam.AsDate := DateOf(Moment)
  else if AType = TypeInfo(TTime) then
    AParam.AsTime := TimeOf(Moment)
  else
    AParam.AsDateTime := Moment;
end;

procedure TTableRows.SetValue(AQuery: TQuery; const AColumn: TTableColumn; AInput: TJsonObject);
begin
  { a field left out is its type's empty value, as in any input }
  var Param := AQuery.ParamByName(AColumn.Column);
  var IsGiven := AInput.Contains(AColumn.Key);
  if IsDate(AColumn.FieldType) then
    SetDate(Param, AColumn.FieldType, if IsGiven then AInput.S[AColumn.Key] else '')
  else
    case AColumn.FieldType^.Kind of
      tkInteger, tkInt64:
        Param.AsLargeInt := if IsGiven then AInput.L[AColumn.Key] else 0;
      tkFloat:
        if AColumn.FieldType = TypeInfo(Currency) then
          Param.AsCurrency := if IsGiven then AInput.F[AColumn.Key] else 0
        else
          Param.AsFloat := if IsGiven then AInput.F[AColumn.Key] else 0;
      tkBool:
        Param.AsBoolean := IsGiven and AInput.B[AColumn.Key];
      tkEnumeration:
        { by its name: a number would change its meaning with the type }
        Param.AsString := if IsGiven then AInput.S[AColumn.Key] else GetEnumName(AColumn.FieldType, 0);
    else
      Param.AsString := if IsGiven then AInput.S[AColumn.Key] else '';
    end;
end;

procedure TTableRows.WriteRow(AQuery: TQuery; ARow: TJsonObject);
begin
  for var Column in FColumns do
  begin
    var Field := AQuery.FieldByName(Column.Column);
    if IsDate(Column.FieldType) then
    begin
      if Field.IsNull then
        ARow.O[Column.Key] := nil
      else
        ARow.S[Column.Key] := DateToISO8601(Field.AsDateTime, False);
      Continue;
    end;

    case Column.FieldType^.Kind of
      tkInteger, tkInt64:
        ARow.L[Column.Key] := if Field.IsNull then 0 else Field.AsLargeInt;
      tkFloat:
        ARow.F[Column.Key] := if Field.IsNull then 0 else Field.AsFloat;
      tkBool:
        { a database without the type keeps 0 and 1 }
        ARow.B[Column.Key] := not Field.IsNull and
          (if Field.DataType = ftBoolean then Field.AsBoolean else Field.AsFloat <> 0);
      tkEnumeration:
        ARow.S[Column.Key] := if Field.AsString = '' then GetEnumName(Column.FieldType, 0) else Field.AsString;
    else
      ARow.S[Column.Key] := Field.AsString;
    end;
  end;
end;

function TTableRows.Load(const ACall: TServiceCall; const AKey: Variant): string;
begin
  var Query := autofree NewQuery(ACall, Format('select %s from %s where %s = :%2:s', [ColumnList, FTable,
    FKey.Column]));
  Query.ParamByName(FKey.Column).Value := AKey;
  Query.Open;
  if Query.Eof then
    raise EServiceError.Create(404, 'there is no such row');
  var Row := autofree TJsonObject.Create;
  WriteRow(Query, Row);
  Result := Row.ToJSON;
end;

function TTableRows.List(const ACall: TServiceCall): string;
begin
  var Page := ACall.Page;
  var Dialect := ACall.Database(FDatabase).Lease.Provider.Dialect;
  { one more than asked tells whether there is a next page }
  var Query := autofree NewQuery(ACall, Dialect.BuildSelectPage(Format('select %s from %s order by %s', [ColumnList,
    FTable, FKey.Column]), Page.Limit + 1, Page.Offset));
  Query.Open;

  var Answer := autofree TJsonObject.Create;
  var Items := Answer.A['Items'];
  Answer.S['Next'] := '';
  while not Query.Eof do
  begin
    if Items.Count = Page.Limit then
    begin
      Answer.S['Next'] := $'{FAddress}?offset={Page.Offset + Page.Limit}&limit={Page.Limit}';
      Break;
    end;
    WriteRow(Query, Items.AddObject);
    Query.Next;
  end;
  Result := Answer.ToJSON;
end;

function TTableRows.Read(const ACall: TServiceCall): string;
begin
  Result := Load(ACall, PathKey(ACall));
end;

{ the insert that gives the number the database made; '' where a question after it does }
function TTableRows.InsertSql(const ADialect: string; const ANames, AValues: string): string;
begin
  if ADialect = TDialects.MSSQL then
    Result := Format('insert into %s (%s) output inserted.%s values (%s)', [FTable, ANames, FKey.Column, AValues])
  else if (ADialect = TDialects.SQLite) or (ADialect = TDialects.PostgreSQL) then
    Result := Format('insert into %s (%s) values (%s) returning %s', [FTable, ANames, AValues, FKey.Column])
  else
    Result := '';
end;

function TTableRows.Add(const ACall: TServiceCall; AInput: TJsonObject): string;
begin
  var IsMade := FKey.FieldType^.Kind <> tkUString;
  if not IsMade and (Trim(AInput.S[FKey.Key]) = '') then
    raise EServiceError.Create(400, FKey.Key + ': required');
  var Names := '';
  var Values := '';
  for var Column in FColumns do
    if not (Column.IsKey and IsMade) then
    begin
      Names := Names + (if Names = '' then '' else ', ') + Column.Column;
      Values := Values + (if Values = '' then '' else ', ') + ':' + Column.Column;
    end;

  var Answer := '';
  ACall.InTransaction(FDatabase,
    procedure
    begin
      var Dialect := ACall.Database(FDatabase).Lease.Provider.Dialect;
      var GivingSql := if IsMade then InsertSql(Dialect.DialectName, Names, Values) else '';
      var NumberSql := if IsMade and (GivingSql = '') then Dialect.LastInsertIdSQL else '';
      if IsMade and (GivingSql = '') and (NumberSql = '') then
        raise EServiceSetup.CreateFmt('%s does not tell the number it made: write the POST by hand, or use a text key',
          [Dialect.DialectName]);

      var Query := autofree NewQuery(ACall, if GivingSql <> '' then GivingSql
        else Format('insert into %s (%s) values (%s)', [FTable, Names, Values]));
      for var Column in FColumns do
        if Column.IsVersion then
          Query.ParamByName(Column.Column).AsLargeInt := FirstVersion
        else if not (Column.IsKey and IsMade) then
          SetValue(Query, Column, AInput);

      var Key: Variant := AInput.S[FKey.Key];
      if GivingSql <> '' then
      begin
        Query.Open;
        Key := Query.Fields[0].AsLargeInt;
        Query.Close;
      end
      else
        Query.ExecSQL;
      if NumberSql <> '' then
      begin
        var Asked := autofree NewQuery(ACall, NumberSql);
        Asked.Open;
        Key := Asked.Fields[0].AsLargeInt;
      end;
      Answer := Load(ACall, Key);
    end);
  Result := Answer;
end;

function TTableRows.Change(const ACall: TServiceCall; AInput: TJsonObject): string;
begin
  var Key := PathKey(ACall);
  var IsVersioned := FVersion.Key <> '';
  { without it every change would be told that someone else was first }
  if IsVersioned and not AInput.Contains(FVersion.Key) then
    raise EServiceError.Create(400, FVersion.Key + ': required');

  var Changes := '';
  for var Column in FColumns do
    if not Column.IsKey then
      Changes := Changes + (if Changes = '' then '' else ', ') + Column.Column + ' = ' +
        (if Column.IsVersion then Column.Column + ' + 1' else ':' + Column.Column);
  if Changes = '' then
    Exit(Load(ACall, Key));

  var Query := autofree NewQuery(ACall, Format('update %s set %s where %s = :%2:s', [FTable, Changes, FKey.Column]) +
    (if IsVersioned then Format(' and %s = :%0:s', [FVersion.Column]) else ''));
  for var Column in FColumns do
    if not Column.IsKey then
      SetValue(Query, Column, AInput);
  Query.ParamByName(FKey.Column).Value := Key;
  Query.ExecSQL;

  { a 404 when the row is gone, else someone changed it }
  Result := Load(ACall, Key);
  if IsVersioned and (Query.RowsAffected = 0) then
    raise EServiceError.Create(409, 'the row was changed by someone else');
end;

function TTableRows.Remove(const ACall: TServiceCall): string;
begin
  var Query := autofree NewQuery(ACall, Format('delete from %s where %s = :%1:s', [FTable, FKey.Column]));
  Query.ParamByName(FKey.Column).Value := PathKey(ACall);
  Query.ExecSQL;
  if Query.RowsAffected = 0 then
    raise EServiceError.Create(404, 'there is no such row');
  Result := '';
end;

function TableWork(ARoute: TTableRoute; const ATable, ADatabase, AAddress: string; ARow: PTypeInfo): TRouteWork;
begin
  var Rows: ITableRows := TTableRows.Create(ATable, ADatabase, AAddress, ARow);
  Result :=
    function(const ACall: TServiceCall; AInput: TJsonObject): string
    begin
      Result := case ARoute of
        trList: Rows.List(ACall);
        trRead: Rows.Read(ACall);
        trAdd: Rows.Add(ACall, AInput);
        trChange: Rows.Change(ACall, AInput);
      else
        Rows.Remove(ACall);
    end;
end;

end.
