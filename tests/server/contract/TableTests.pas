unit TableTests;

{ The values after the ? as a record, a table served by one line, the document of the routes. }

interface

{$REGION 'uses'}
uses
  fpcunit,
  testregistry,
  Server.Contract,
  Server.TestHost;
{$ENDREGION}

type
  TTableTests = class(TTestCase)
  strict private
    FHost: TServiceTestHost;
    procedure CheckRefused(AClass: TLumiServiceClass; const AText: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Query_ComesAsARecord;
    procedure Query_RulesAndTypesAreChecked;
    procedure Query_NestedRecordIsRefused;
    procedure Table_AddedRowComesBackWhole;
    procedure Table_EmptyValuesComeThrough;
    procedure Table_ListIsPaged;
    procedure Table_ChangeNeedsTheVersion;
    procedure Table_StaleChange_IsConflict;
    procedure Table_MissingRow_Is404;
    procedure Table_RulesHold;
    procedure Table_RemovedRowIsGone;
    procedure Table_RouteTakesItsOwnRole;
    procedure Table_TextKeyComesWithTheRow;
    procedure Table_WrongRecordsAreRefused;
    procedure OpenApi_SaysWhatTheRoutesSay;
    procedure OpenApi_SameNameInTwoServices;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Json,
  Data.Sql.Components,
  Server.OpenApi,
  Server.Validation,
  TestChk;
{$ENDREGION}

type
  TKind = (retail, wholesale);

  TPartner = record
    Id: Int64;
    [VRequired]
    [VMaxLength(40)]
    CompanyName: string;
    [VColumn('phone_no')]
    Phone: string;
    Kind: TKind;
    IsActive: Boolean;
    CreditLimit: Currency;
    Since: TDate;
    RowVersion: Int64;
  end;

  TUnit = record
    Id: string;
    Title: string;
  end;

  TFindPartner = record
    [VMaxLength(5)]
    Name: string;
    Kind: TKind;
    IsActive: Boolean;
    MinLimit: Currency;
    Since: TDate;
    [VMin(1)]
    Limit: Integer;
  end;

  TPartnerService = class(TLumiService)
  strict private
    function Find(const ACall: TServiceCall; const AInput: TFindPartner): TFindPartner;
    function GivenNames(const ACall: TServiceCall; const AInput: TFindPartner): TUnit;
  public
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

  TNested = record
    Id: Int64;
    Inner: TUnit;
  end;

  TNestedQueryService = class(TLumiService)
  strict private
    function Find(const ACall: TServiceCall; const AInput: TNested): TUnit;
  public
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

  TNestedTableService = class(TLumiService)
  public
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

  TNoKeyService = class(TLumiService)
  public
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

  TWrongNameService = class(TLumiService)
  public
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

  { another TPartner than the one above }
  TOtherService = class(TLumiService)
  public
    procedure Routes(const ARoutes: TServiceRoutes); override;
  end;

procedure TPartnerService.Routes(const ARoutes: TServiceRoutes);
begin
  ARoutes.RequireRole('sales');
  ARoutes.Get<TFindPartner, TFindPartner>('/find', Find).Describe('partners by what they are');
  ARoutes.Get<TFindPartner, TUnit>('/given', GivenNames).AllowAnonymous;
  ARoutes.Table<TPartner>('partners').Remove.RequireAnyRole(['manager', 'owner']);
  ARoutes.Table<TUnit>('units', '/units');
end;

function TPartnerService.Find(const ACall: TServiceCall; const AInput: TFindPartner): TFindPartner;
begin
  Result := AInput;
end;

function TPartnerService.GivenNames(const ACall: TServiceCall; const AInput: TFindPartner): TUnit;
begin
  Result.Id := '';
  Result.Title := (if ACall.HasInput('Name') then 'name ' else '') + (if ACall.HasInput('IsActive') then 'active' else '');
end;

function TNestedQueryService.Find(const ACall: TServiceCall; const AInput: TNested): TUnit;
begin
  Result := AInput.Inner;
end;

procedure TNestedQueryService.Routes(const ARoutes: TServiceRoutes);
begin
  ARoutes.Get<TNested, TUnit>('', Find);
end;

procedure TNestedTableService.Routes(const ARoutes: TServiceRoutes);
begin
  ARoutes.Table<TNested>('nested');
end;

procedure TNoKeyService.Routes(const ARoutes: TServiceRoutes);
begin
  ARoutes.Table<TFindPartner>('partners');
end;

procedure TWrongNameService.Routes(const ARoutes: TServiceRoutes);
begin
  ARoutes.Table<TUnit>('units; drop table units');
end;

procedure TOtherService.Routes(const ARoutes: TServiceRoutes);
type
  TPartner = record
    Id: Integer;
    Rating: Integer;
  end;
begin
  ARoutes.Table<TPartner>('ratings');
end;

procedure TTableTests.SetUp;
begin
  FHost := TServiceTestHost.Create(TPartnerService, 'sqlite::memory:');
  FHost.UseDatabase(
    procedure(ADatabase: TDatabase)
    begin
      for var Sql in ['create table partners (id integer primary key, company_name text not null, phone_no text, ' +
        'kind text, is_active boolean, credit_limit numeric(12,2), since date, row_version integer, secret_note text)',
        'create table units (id text primary key, title text)'] do
      begin
        var Query := autofree TQuery.Create(nil);
        Query.Database := ADatabase;
        Query.SQL.Text := Sql;
        Query.ExecSQL;
      end;
    end);
  FHost.LoginAs('kim', ['sales']);
end;

procedure TTableTests.TearDown;
begin
  FreeAndNil(FHost);
end;

procedure TTableTests.CheckRefused(AClass: TLumiServiceClass; const AText: string);
begin
  try
    TServiceTestHost.Create(AClass, 'sqlite::memory:').Free;
  except
    on E: EServiceSetup do
    begin
      Chk.Contains(E.Message, AText);
      Exit;
    end;
  end;
  Fail('not refused: ' + AText);
end;

function NewPartner(const AName: string): TPartner;
begin
  Result := Default(TPartner);
  Result.CompanyName := AName;
  Result.Phone := '02-123-4567';
  Result.Kind := wholesale;
  Result.IsActive := True;
  Result.CreditLimit := 1234567.89;
  Result.Since := EncodeDate(2026, 12, 23);
end;

procedure TTableTests.Query_ComesAsARecord;
begin
  var Found := FHost.Get<TFindPartner>('/find?name=%ED%95%9C%EB%B9%9B&kind=wholesale&isactive=true&minlimit=10.5' +
    '&since=2026-12-23&other=1');
  Chk.AreEqual('한빛', Found.Name);
  Chk.IsTrue(Found.Kind = wholesale, 'kind');
  Chk.IsTrue(Found.IsActive, 'active');
  Chk.IsTrue(Found.MinLimit = 10.5, 'limit');
  Chk.AreEqual('2026-12-23', FormatDateTime('yyyy-mm-dd', Found.Since));
  Chk.AreEqual(0, Found.Limit);
  { a text that looks like a number stays the text }
  Chk.AreEqual('007', FHost.Get<TFindPartner>('/find?name=007').Name);
  Chk.AreEqual('name ', FHost.Get<TUnit>('/given?name=').Title);
end;

procedure TTableTests.Query_RulesAndTypesAreChecked;
begin
  Chk.AreEqual(400, FHost.Send('GET', '/find?name=123456&kind=other&isactive=perhaps&minlimit=x&since=yesterday&limit=0'));
  for var Field in ['Name', 'Kind', 'IsActive', 'MinLimit', 'Since', 'Limit'] do
    Chk.Contains(FHost.LastBody, '"field":"' + Field + '"');
end;

procedure TTableTests.Query_NestedRecordIsRefused;
begin
  CheckRefused(TNestedQueryService, 'the address cannot carry Inner');
end;

procedure TTableTests.Table_AddedRowComesBackWhole;
begin
  var Added := FHost.Post<TPartner, TPartner>('', NewPartner('한빛상사'));
  Chk.AreEqual(201, FHost.LastStatus);
  Chk.IsTrue(Added.Id > 0, 'id');
  Chk.AreEqual(1, Added.RowVersion);

  var Read := FHost.Get<TPartner>($'/{Added.Id}');
  Chk.AreEqual('한빛상사', Read.CompanyName);
  Chk.AreEqual('02-123-4567', Read.Phone);
  Chk.IsTrue(Read.Kind = wholesale, 'kind');
  Chk.IsTrue(Read.IsActive, 'active');
  Chk.AreEqual(1234567.89, Read.CreditLimit, 0.001);
  Chk.AreEqual('2026-12-23', FormatDateTime('yyyy-mm-dd', Read.Since));
  { a column the record has not stays where it is }
  Chk.IsFalse(FHost.LastBody.ToLower.Contains('note'), 'only the record''s fields');
end;

procedure TTableTests.Table_EmptyValuesComeThrough;
begin
  Chk.AreEqual(201, FHost.Send('POST', '', '{"companyname":"A"}'));
  var Read := FHost.Get<TPartner>('/1');
  Chk.IsTrue(Read.Since = 0, 'no date');
  Chk.IsFalse(Read.IsActive, 'active');
  Chk.IsTrue(Read.Kind = retail, 'the first of the names');
  Chk.AreEqual('', Read.Phone);
end;

procedure TTableTests.Table_ListIsPaged;
begin
  for var I := 1 to 5 do
    FHost.Post<TPartner, TPartner>('', NewPartner('partner ' + IntToStr(I)));

  var Page := FHost.Get<TPage<TPartner>>('?limit=2');
  Chk.AreEqual(2, Length(Page.Items));
  Chk.AreEqual('/test?offset=2&limit=2', Page.Next);
  Page := FHost.Get<TPage<TPartner>>('?offset=4&limit=2');
  Chk.AreEqual(1, Length(Page.Items));
  Chk.AreEqual('partner 5', Page.Items[0].CompanyName);
  Chk.AreEqual('', Page.Next);
  Chk.AreEqual(400, FHost.Send('GET', '?limit=0'));
end;

procedure TTableTests.Table_ChangeNeedsTheVersion;
begin
  FHost.Post<TPartner, TPartner>('', NewPartner('first'));
  Chk.AreEqual(400, FHost.Send('PUT', '/1', '{"CompanyName":"second"}'));
  Chk.Contains(FHost.LastBody, 'RowVersion');
end;

procedure TTableTests.Table_StaleChange_IsConflict;
begin
  var Added := FHost.Post<TPartner, TPartner>('', NewPartner('first'));
  Added.CompanyName := 'second';
  var Changed := FHost.Put<TPartner, TPartner>('/1', Added);
  Chk.AreEqual('second', Changed.CompanyName);
  Chk.AreEqual(2, Changed.RowVersion);

  Added.CompanyName := 'stale';
  FHost.ExpectStatus(409).Put<TPartner, TPartner>('/1', Added);
  Chk.AreEqual('second', FHost.Get<TPartner>('/1').CompanyName);
end;

procedure TTableTests.Table_MissingRow_Is404;
begin
  FHost.ExpectStatus(404).Get<TPartner>('/99');
  FHost.ExpectStatus(404).Put<TPartner, TPartner>('/99', NewPartner('none'));
  FHost.ExpectStatus(400).Get<TPartner>('/first');
end;

procedure TTableTests.Table_RulesHold;
begin
  Chk.AreEqual(400, FHost.Send('POST', '', '{"Phone":"1"}'));
  Chk.Contains(FHost.LastBody, 'CompanyName');
end;

procedure TTableTests.Table_RemovedRowIsGone;
begin
  FHost.Post<TPartner, TPartner>('', NewPartner('first'));
  FHost.LoginAs('lee', ['sales', 'owner']);
  FHost.Delete('/1');
  Chk.AreEqual(204, FHost.LastStatus);
  FHost.ExpectStatus(404).Get<TPartner>('/1');
  FHost.ExpectStatus(404).Delete('/1');
end;

procedure TTableTests.Table_RouteTakesItsOwnRole;
begin
  FHost.Post<TPartner, TPartner>('', NewPartner('first'));
  FHost.ExpectStatus(403).Delete('/1');
end;

procedure TTableTests.Table_TextKeyComesWithTheRow;
begin
  Chk.AreEqual(400, FHost.Send('POST', '/units', '{"Title":"none"}'));
  var Box := Default(TUnit);
  Box.Id := 'box/1';
  Box.Title := 'a box';
  FHost.Post<TUnit, TUnit>('/units', Box);
  Chk.AreEqual('a box', FHost.Get<TUnit>('/units/box%2F1').Title);
  Box.Title := 'a crate';
  Chk.AreEqual('a crate', FHost.Put<TUnit, TUnit>('/units/box%2F1', Box).Title);
end;

procedure TTableTests.Table_WrongRecordsAreRefused;
begin
  CheckRefused(TNestedTableService, 'Inner is not a column');
  CheckRefused(TNoKeyService, 'no field Id');
  CheckRefused(TWrongNameService, 'not the name of a table');
end;

procedure TTableTests.OpenApi_SaysWhatTheRoutesSay;
begin
  var Document := autofree TOpenApi.Document(FHost.Pipeline, 'partners', '2.1');
  Chk.AreEqual('partners', Document.O['info'].S['title']);

  var Find := Document.O['paths'].O['/test/find'].O['get'];
  Chk.AreEqual('GetTestFind', Find.S['operationId']);
  Chk.AreEqual('partners by what they are', Find.S['summary']);
  Chk.AreEqual('Name', Find.A['parameters'].O[0].S['name']);
  Chk.AreEqual('query', Find.A['parameters'].O[0].S['in']);
  Chk.AreEqual(5, Find.A['parameters'].O[0].O['schema'].I['maxLength']);
  Chk.AreEqual('sales', Find.A['x-lumi-roles'].S[0]);

  var Remove := Document.O['paths'].O['/test/{id}'].O['delete'];
  Chk.AreEqual('manager|owner', Remove.A['x-lumi-roles'].S[1]);
  { found at the other routes of the address: this one has no record }
  Chk.AreEqual('int64', Remove.A['parameters'].O[0].O['schema'].S['format']);
  Chk.AreEqual('string', Document.O['paths'].O['/test/units/{id}'].O['get'].A['parameters'].O[0].O['schema'].S['type']);

  var Open := Document.O['paths'].O['/test/given'].O['get'];
  Chk.IsTrue(Open.Contains('security') and (Open.A['security'].Count = 0), 'anonymous');

  var Schemas := Document.O['components'].O['schemas'];
  Chk.AreEqual('CompanyName', Schemas.O['TPartner'].A['required'].S[0]);
  Chk.AreEqual('Currency', Schemas.O['TPartner'].O['properties'].O['CreditLimit'].S['x-lumi-type']);
  Chk.AreEqual('#/components/schemas/TPartner',
    Schemas.O['TPartnerPage'].O['properties'].O['Items'].O['items'].S['$ref']);
end;

procedure TTableTests.OpenApi_SameNameInTwoServices;
begin
  var Other: TServiceRegistration;
  Other.Name := 'other';
  Other.ServiceClass := TOtherService;
  Other.PackageName := '';
  Other.ContractVersion := ServiceContractVersion;
  FHost.Pipeline.AddService(Other, True);

  var Document := autofree TOpenApi.Document(FHost.Pipeline, '', '');
  var Schemas := Document.O['components'].O['schemas'];
  Chk.IsTrue(Schemas.O['TPartner'].O['properties'].Contains('CompanyName'), 'the first');
  Chk.IsTrue(Schemas.O['TPartnerOther'].O['properties'].Contains('Rating'), 'the other');
  Chk.AreEqual('#/components/schemas/TPartnerOther', Document.O['paths'].O['/other/{id}'].O['get'].O['responses']
    .O['200'].O['content'].O['application/json'].O['schema'].S['$ref']);
end;

initialization
  RegisterTest(TTableTests);

end.
