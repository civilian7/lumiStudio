unit Server.Contract;

{ What a service is to the server that runs it. A service declares its routes with typed calls, so the compiler
  checks that a handler takes the input and gives the answer its route says:

    procedure TOrderService.Routes(const ARoutes: TServiceRoutes);
    begin
      ARoutes.RequireRole('sales');
      ARoutes.Get<TOrder>('/:id', GetOrder);
      ARoutes.Post<TOrderInput, TOrder>('', CreateOrder);
    end;

    initialization
      RegisterService('orders', TOrderService);

  Registering in the initialization is all a service does to be found: the same unit works in a package the server
  loads and linked into a program. Nothing of the HTTP layer is in here - a service does not see it.

  One service object answers every request, several at a time: a field a handler changes needs a lock. What belongs
  to one request (the caller, the database, the values of the path) comes with its TServiceCall. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.TypInfo,
  System.Generics.Collections,
  System.Json,
  System.JsonMapper,
  Data.Sql.Components,
  Server.Validation;
{$ENDREGION}

const
  { raised when a service built for the older contract would no longer work; a service carries the one it was built with }
  ServiceContractVersion = 1;
  { the name ACall.Database takes }
  DefaultDatabaseName = 'main';

type
  { ends the request with this status; the text goes to the caller. Any other exception is a 500 whose text stays
    in the server's log }
  EServiceError = class(Exception)
  strict private
    FStatus: Integer;
  public
    constructor Create(AStatus: Integer; const AText: string);
    property Status: Integer read FStatus;
  end;

  { a service that cannot start: a wrong route, a wrong setting }
  EServiceSetup = class(Exception);

  { the input of a route that takes no body }
  TNoInput = record
  end;

  { who calls, from the token }
  TServiceUser = class
  strict private
    FClaims: TStringList;
    FName: string;
    FRoles: TArray<string>;
  public
    constructor Create(const AName: string; const ARoles: TArray<string>);
    destructor Destroy; override;
    { a caller without a token, on a route that allows it }
    function IsAnonymous: Boolean;
    function HasRole(const ARole: string): Boolean;
    { another value of the token (the company's number ...); '' when it has none of the name }
    function Claim(const AClaim: string): string;
    procedure SetClaim(const AClaim, AValue: string);
    property Name: string read FName;
    property Roles: TArray<string> read FRoles;
  end;

  { the part of a list a caller asks for: ?offset=40&limit=20, the limit within the server's own }
  TPageRequest = record
    Offset, Limit: Integer;
  end;

  { what lends the databases of the configuration }
  TDatabaseSource = class
  public
    { an open database on a connection of the pool AName; freeing it gives the connection back }
    function Borrow(const AName: string): TDatabase; virtual; abstract;
  end;

  { one request as its handler sees it; lives until the answer is made }
  TServiceCall = class
  strict private
    FBorrowed: TObjectDictionary<string, TDatabase>;
    FInputNames: TArray<string>;
    FPath, FQuery: TStringList;
    FRequestId: string;
    FSource: TDatabaseSource;
    FPageLimit: Integer;
    FUser: TServiceUser;
  public
    { the server's: APath and AQuery are name=value lists the call keeps, AUser is the caller's to free }
    constructor Create(const ARequestId: string; AUser: TServiceUser; APath, AQuery: TStringList;
      ASource: TDatabaseSource; APageLimit: Integer);
    destructor Destroy; override;
    { the server's: the names the body had }
    procedure SetInputNames(const ANames: TArray<string>);

    { the value of a :name of the route's path }
    function PathText(const AName: string): string;
    { the same as a whole number; 400 when it is not one }
    function PathInteger(const AName: string): Int64;
    { a value of the address after the ? }
    function QueryText(const AName: string; const ADefault: string = ''): string;
    function QueryInteger(const AName: string; ADefault: Int64 = 0): Int64;
    function Page: TPageRequest;
    { the body had the field: tells a field left out from one that is empty (PATCH) }
    function HasInput(const AField: string): Boolean;

    { the database of the configuration, borrowed at the first use and given back when the request ends; a transaction
      not committed by then is rolled back }
    function Database: TDatabase; overload;
    function Database(const AName: string): TDatabase; overload;
    { AWork in a transaction: committed when it returns, rolled back when it raises }
    procedure InTransaction(const AWork: TProc); overload;
    procedure InTransaction(const ADatabase: string; const AWork: TProc); overload;

    property User: TServiceUser read FUser;
    { the number the answer and the log carry }
    property RequestId: string read FRequestId;
  end;

  TCallHandler<TInput, TAnswer> = reference to function(const ACall: TServiceCall; const AInput: TInput): TAnswer;
  TCallAction = reference to procedure(const ACall: TServiceCall);
  { a handler with its types behind it: the checked body in, the answer's JSON out }
  TRouteWork = reference to function(const ACall: TServiceCall; AInput: TJsonObject): string;

  { one route; its methods say who may call it and give the route back }
  TServiceRoute = class
  strict private
    FAnonymous: Boolean;
    FAnswer, FInput, FQuery: PTypeInfo;
    FDescription: string;
    FMethod, FPath: string;
    FRoles: TArray<string>;
    FStatus: Integer;
    FWork: TRouteWork;
  public
    constructor Create(const AMethod, APath: string; AInput, AQuery, AAnswer: PTypeInfo; AStatus: Integer;
      const AWork: TRouteWork);
    { what the route is for, in a line: for its document and its client }
    function Describe(const AText: string): TServiceRoute;
    { without a token as well; the service's roles do not count for it }
    function AllowAnonymous: TServiceRoute;
    { this role, and every other one asked for }
    function RequireRole(const ARole: string): TServiceRoute;
    { one of these roles is enough }
    function RequireAnyRole(const ARoles: array of string): TServiceRoute;

    property Method: string read FMethod;
    { under the service's name: /:id }
    property Path: string read FPath;
    { nil: takes no body }
    property Input: PTypeInfo read FInput;
    { the record of the values after the ? of the address; nil: the route declares none }
    property Query: PTypeInfo read FQuery;
    { nil: answers without a body }
    property Answer: PTypeInfo read FAnswer;
    { the status of an answer that went well }
    property Status: Integer read FStatus;
    property Description: string read FDescription;
    property Anonymous: Boolean read FAnonymous;
    { each must be met; one with | in it by any of its roles }
    property Roles: TArray<string> read FRoles;
    property Work: TRouteWork read FWork;
  end;

  { the server's, for the generic methods: the mapper writes records, an answer that is an array goes in one }
  TArrayHolder<T> = record
    Items: T;
  end;

  { a page of a table's rows }
  TPage<T> = record
    Items: TArray<T>;
    { the address of the next page; empty at the last }
    Next: string;
  end;

  { the page a table's list is asked for, as ACall.Page reads it }
  TPageQuery = record
    [VMin(0)]
    Offset: Integer;
    [VMin(1)]
    Limit: Integer;
  end;

  { the routes ARoutes.Table made, to say more of one: Table<TCustomer>('customers').Remove.RequireRole('manager') }
  TTableRoutes = record
    List, Read, Add, Change, Remove: TServiceRoute;
  end;

  TServiceRoutes = class
  strict private
    FDatabases: TArray<string>;
    FItems: TObjectList<TServiceRoute>;
    FRoles: TArray<string>;
    FServiceName: string;
    function AddRoute(const AMethod, APath: string; AInput, AAnswer: PTypeInfo; AStatus: Integer;
      const AWork: TRouteWork): TServiceRoute;
    function AddTable(const ATable, APath, ADatabase: string; ARow, APage: PTypeInfo): TTableRoutes;
    function AddTyped<TInput, TAnswer>(const AMethod, APath: string; AStatus: Integer;
      const AHandler: TCallHandler<TInput, TAnswer>): TServiceRoute;
  public
    constructor Create(const AServiceName: string = '');
    destructor Destroy; override;

    { the path starts with / or is empty (the service's own); :name in it is a value the call gives }
    function Get<TAnswer>(const APath: string; const AHandler: TCallHandler<TNoInput, TAnswer>): TServiceRoute; overload;
    { with the values after the ? of the address as the record TQuery, checked by its rules: a field for each, none a
      record or an array. ACall.HasInput tells those the caller gave }
    function Get<TQuery, TAnswer>(const APath: string; const AHandler: TCallHandler<TQuery, TAnswer>): TServiceRoute;
      overload;
    { answers 201 }
    function Post<TInput, TAnswer>(const APath: string; const AHandler: TCallHandler<TInput, TAnswer>): TServiceRoute;
    function Put<TInput, TAnswer>(const APath: string; const AHandler: TCallHandler<TInput, TAnswer>): TServiceRoute;
    { ACall.HasInput tells the fields the caller sent }
    function Patch<TInput, TAnswer>(const APath: string; const AHandler: TCallHandler<TInput, TAnswer>): TServiceRoute;
    { answers 204, without a body }
    function Delete(const APath: string; const AAction: TCallAction): TServiceRoute;
    { the rows of ATable listed, read, added, changed and removed, each a TRow: the field Id is the key, RowVersion (when
      it is there) keeps two changes apart, CustomerName is the column customer_name. See Server.Tables }
    function Table<TRow>(const ATable: string; const APath: string = '';
      const ADatabase: string = DefaultDatabaseName): TTableRoutes;

    { for every route of the service but the anonymous ones, in whatever order they are written }
    procedure RequireRole(const ARole: string);
    procedure RequireAnyRole(const ARoles: array of string);
    { says that calls ask for ACall.Database(AName): a configuration without it then stops the start instead of failing
      those calls, and the server's administration knows who needs it. Nothing has to be said }
    procedure UsesDatabase(const AName: string = DefaultDatabaseName);

    property Databases: TArray<string> read FDatabases;
    property Items: TObjectList<TServiceRoute> read FItems;
    property Roles: TArray<string> read FRoles;
  end;

  { what the server gives a service when it starts }
  TServiceHost = class
  strict private
    FChecking: Boolean;
    FDescribing: Boolean;
    FServiceName: string;
    FSettings: TJsonObject;
    FSettingsType: PTypeInfo;
    function GetSettingsRead: Boolean;
    function CheckedSettings(AType: PTypeInfo): TJsonObject;
  public
    { ASettings stays the caller's; nil: the configuration has none. ADescribing: there is no configuration, the
      service gets empty settings and is asked for its shape only }
    constructor Create(const AServiceName: string; ASettings: TJsonObject; AChecking: Boolean;
      ADescribing: Boolean = False);
    { the service's "settings" of the configuration as a record; an unknown key, a missing [VRequired] one or a wrong
      type stops the server's start. A value may name a secret as the server's own do ("env:NAME", "file:name", "dpapi:name") }
    function Settings<T>: T;
    property ServiceName: string read FServiceName;
    { lumiserver check: the service is started to have its settings checked and never gets a request - leave out
      what reaches outside (a connection, a thread) }
    property Checking: Boolean read FChecking;
    property SettingsRead: Boolean read GetSettingsRead;
    { the record the service read its settings into; nil: none yet }
    property SettingsType: PTypeInfo read FSettingsType;
  end;

  TLumiService = class
  public
    constructor Create; virtual;
    { before the first request, once }
    procedure Start(const AHost: TServiceHost); virtual;
    procedure Routes(const ARoutes: TServiceRoutes); virtual; abstract;
  end;
  TLumiServiceClass = class of TLumiService;

  { a service as it registered itself }
  TServiceRegistration = record
    Name: string;
    ServiceClass: TLumiServiceClass;
    { the package it came in; '' when it is linked into the program }
    PackageName: string;
    ContractVersion: Integer;
  end;

{ In a service unit's initialization. AName is the first part of its addresses: /orders. Leave AContractVersion
  out: it is the contract the unit was compiled with. }
procedure RegisterService(const AName: string; AClass: TLumiServiceClass;
  AContractVersion: Integer = ServiceContractVersion);
function RegisteredServices: TArray<TServiceRegistration>;
{ the server's: the package whose units register from here on; '' for the program's own }
procedure SetRegisteringPackage(const APackageName: string);

{ the server's, for the generic methods: an answer's array taken out of the record the mapper needs }
function ArrayText(AHolder: TJsonObject): string;

implementation

{$REGION 'uses'}
uses
  Server.Secrets,
  Server.Tables;
{$ENDREGION}

var
  Registrations: TArray<TServiceRegistration>;
  RegisteringPackage: string;

constructor EServiceError.Create(AStatus: Integer; const AText: string);
begin
  inherited Create(AText);
  FStatus := AStatus;
end;

{ TServiceUser }

constructor TServiceUser.Create(const AName: string; const ARoles: TArray<string>);
begin
  inherited Create;
  FName := AName;
  FRoles := ARoles;
  FClaims := TStringList.Create;
end;

destructor TServiceUser.Destroy;
begin
  FClaims.Free;
  inherited Destroy;
end;

function TServiceUser.IsAnonymous: Boolean;
begin
  Result := FName = '';
end;

function TServiceUser.HasRole(const ARole: string): Boolean;
begin
  Result := False;
  for var Role in FRoles do
    if SameText(Role, ARole) then
      Exit(True);
end;

function TServiceUser.Claim(const AClaim: string): string;
begin
  Result := FClaims.Values[AClaim];
end;

procedure TServiceUser.SetClaim(const AClaim, AValue: string);
begin
  FClaims.Values[AClaim] := AValue;
end;

{ TServiceCall }

constructor TServiceCall.Create(const ARequestId: string; AUser: TServiceUser; APath, AQuery: TStringList;
  ASource: TDatabaseSource; APageLimit: Integer);
begin
  inherited Create;
  FRequestId := ARequestId;
  FUser := AUser;
  FPath := APath;
  FQuery := AQuery;
  FSource := ASource;
  FPageLimit := APageLimit;
  FBorrowed := TObjectDictionary<string, TDatabase>.Create([doOwnsValues]);
end;

destructor TServiceCall.Destroy;
begin
  { a database freed in a transaction rolls it back and gives its connection to the pool }
  FBorrowed.Free;
  FPath.Free;
  FQuery.Free;
  inherited Destroy;
end;

procedure TServiceCall.SetInputNames(const ANames: TArray<string>);
begin
  FInputNames := ANames;
end;

function TServiceCall.PathText(const AName: string): string;
begin
  if FPath.IndexOfName(AName) < 0 then
    raise EArgumentException.CreateFmt('the route has no :%s', [AName]);
  Result := FPath.Values[AName];
end;

function TServiceCall.PathInteger(const AName: string): Int64;
begin
  if not TryStrToInt64(PathText(AName), Result) then
    raise EServiceError.Create(400, AName + ' in the address must be a whole number');
end;

function TServiceCall.QueryText(const AName, ADefault: string): string;
begin
  Result := if FQuery.IndexOfName(AName) < 0 then ADefault else FQuery.Values[AName];
end;

function TServiceCall.QueryInteger(const AName: string; ADefault: Int64): Int64;
begin
  var Text := QueryText(AName);
  if Text = '' then
    Exit(ADefault);
  if not TryStrToInt64(Text, Result) then
    raise EServiceError.Create(400, AName + ' in the address must be a whole number');
end;

function TServiceCall.Page: TPageRequest;
begin
  var Offset := QueryInteger('offset', 0);
  var Limit := QueryInteger('limit', FPageLimit);
  if (Offset < 0) or (Offset > MaxInt) or (Limit < 1) then
    raise EServiceError.Create(400, 'offset must be 0 or more and limit 1 or more');

  Result.Offset := Offset;
  Result.Limit := if Limit > FPageLimit then FPageLimit else Limit;
end;

function TServiceCall.HasInput(const AField: string): Boolean;
begin
  Result := False;
  for var Name in FInputNames do
    if SameText(Name, AField) then
      Exit(True);
end;

function TServiceCall.Database: TDatabase;
begin
  Result := Database(DefaultDatabaseName);
end;

function TServiceCall.Database(const AName: string): TDatabase;
begin
  var Key := LowerCase(AName);
  if FBorrowed.TryGetValue(Key, Result) then
    Exit;
  if FSource = nil then
    raise EServiceSetup.Create('no database is configured');

  Result := FSource.Borrow(AName);
  FBorrowed.Add(Key, Result);
end;

procedure TServiceCall.InTransaction(const AWork: TProc);
begin
  InTransaction(DefaultDatabaseName, AWork);
end;

procedure TServiceCall.InTransaction(const ADatabase: string; const AWork: TProc);
begin
  var Target := Database(ADatabase);
  Target.StartTransaction;
  try
    AWork();
    Target.Commit;
  except
    if Target.InTransaction then
      Target.Rollback;
    raise;
  end;
end;

{ TServiceRoute }

constructor TServiceRoute.Create(const AMethod, APath: string; AInput, AQuery, AAnswer: PTypeInfo; AStatus: Integer;
  const AWork: TRouteWork);
begin
  inherited Create;
  FMethod := AMethod;
  FPath := APath;
  FInput := AInput;
  FQuery := AQuery;
  FAnswer := AAnswer;
  FStatus := AStatus;
  FWork := AWork;
end;

function TServiceRoute.Describe(const AText: string): TServiceRoute;
begin
  FDescription := AText;
  Result := Self;
end;

function TServiceRoute.AllowAnonymous: TServiceRoute;
begin
  FAnonymous := True;
  Result := Self;
end;

{ roles kept as "sales" or "sales|manager": a name with | in it, or none, would open the route wider than it reads }
function RoleText(const ARoles: array of string): string;
begin
  if Length(ARoles) = 0 then
    raise EServiceSetup.Create('a list of roles is empty');
  Result := '';
  for var Role in ARoles do
  begin
    if (Trim(Role) = '') or Role.Contains('|') then
      raise EServiceSetup.CreateFmt('"%s" is not the name of a role', [Role]);
    Result := Result + (if Result = '' then '' else '|') + Role;
  end;
end;

function TServiceRoute.RequireRole(const ARole: string): TServiceRoute;
begin
  Result := RequireAnyRole([ARole]);
end;

function TServiceRoute.RequireAnyRole(const ARoles: array of string): TServiceRoute;
begin
  FRoles := FRoles + [RoleText(ARoles)];
  Result := Self;
end;

{ TServiceRoutes }

constructor TServiceRoutes.Create(const AServiceName: string);
begin
  inherited Create;
  FServiceName := AServiceName;
  FItems := TObjectList<TServiceRoute>.Create(True);
end;

destructor TServiceRoutes.Destroy;
begin
  FItems.Free;
  inherited Destroy;
end;

function TServiceRoutes.AddRoute(const AMethod, APath: string; AInput, AAnswer: PTypeInfo; AStatus: Integer;
  const AWork: TRouteWork): TServiceRoute;
begin
  var Place := AMethod + ' "' + APath + '": ';
  if (APath <> '') and not APath.StartsWith('/') then
    raise EServiceSetup.Create(Place + 'the path must start with /');

  if AInput = TypeInfo(TNoInput) then
    AInput := nil;
  var Query: PTypeInfo := nil;
  if (AMethod = 'GET') and (AInput <> nil) then
  begin
    { a GET has no body: its input is in the address }
    var Unfit := UnfitQueryField(AInput);
    if Unfit <> '' then
      raise EServiceSetup.CreateFmt('%sthe address cannot carry %s: a text, a number, a date, a Boolean or a choice only',
        [Place, Unfit]);
    Query := AInput;
    AInput := nil;
  end;
  if AInput <> nil then
  begin
    if AInput^.Kind <> tkRecord then
      raise EServiceSetup.Create(Place + 'the input must be a record');
    var Unfit := UnfitField(AInput);
    if Unfit <> '' then
      raise EServiceSetup.CreateFmt('%sthe input''s %s has a type JSON cannot carry', [Place, Unfit]);
  end;

  if AAnswer <> nil then
  begin
    if not (AAnswer^.Kind in [tkRecord, tkDynArray]) then
      raise EServiceSetup.Create(Place + 'the answer must be a record or an array of records');
    var Unfit := UnfitField(AAnswer);
    if Unfit <> '' then
      raise EServiceSetup.CreateFmt('%sthe answer''s %s has a type JSON cannot carry', [Place, Unfit]);
  end;

  Result := TServiceRoute.Create(AMethod, APath, AInput, Query, AAnswer, AStatus, AWork);
  FItems.Add(Result);
end;

{ This body is compiled into the service's package for each pair of types: JSON to a record and back is all it does. }
function TServiceRoutes.AddTyped<TInput, TAnswer>(const AMethod, APath: string; AStatus: Integer;
  const AHandler: TCallHandler<TInput, TAnswer>): TServiceRoute;
begin
  Result := AddRoute(AMethod, APath, TypeInfo(TInput), TypeInfo(TAnswer), AStatus,
    function(const ACall: TServiceCall; AInput: TJsonObject): string
    begin
      var Input := Default(TInput);
      if AInput <> nil then
        Input := TJsonMapper.FromJson<TInput>(AInput);

      var Answer := AHandler(ACall, Input);
      if PTypeInfo(TypeInfo(TAnswer))^.Kind = tkDynArray then
      begin
        var Holder: TArrayHolder<TAnswer>;
        Holder.Items := Answer;
        Result := ArrayText(TJsonMapper.ToJson<TArrayHolder<TAnswer>>(Holder));
      end
      else
        Result := TJsonMapper.ToJsonString<TAnswer>(Answer);
    end);
end;

function TServiceRoutes.Get<TAnswer>(const APath: string;
  const AHandler: TCallHandler<TNoInput, TAnswer>): TServiceRoute;
begin
  Result := AddTyped<TNoInput, TAnswer>('GET', APath, 200, AHandler);
end;

function TServiceRoutes.Get<TQuery, TAnswer>(const APath: string;
  const AHandler: TCallHandler<TQuery, TAnswer>): TServiceRoute;
begin
  Result := AddTyped<TQuery, TAnswer>('GET', APath, 200, AHandler);
end;

function TServiceRoutes.Table<TRow>(const ATable, APath, ADatabase: string): TTableRoutes;
begin
  Result := AddTable(ATable, APath, ADatabase, TypeInfo(TRow), TypeInfo(TPage<TRow>));
end;

function TServiceRoutes.AddTable(const ATable, APath, ADatabase: string; ARow, APage: PTypeInfo): TTableRoutes;
begin
  if ARow^.Kind <> tkRecord then
    raise EServiceSetup.CreateFmt('table %s: its row must be a record', [ATable]);
  UsesDatabase(ADatabase);
  var Address := '/' + FServiceName + APath;
  var RowPath := APath + '/:id';
  Result.List := AddRoute('GET', APath, TypeInfo(TPageQuery), APage, 200,
    TableWork(trList, ATable, ADatabase, Address, ARow));
  Result.Read := AddRoute('GET', RowPath, nil, ARow, 200, TableWork(trRead, ATable, ADatabase, Address, ARow));
  Result.Add := AddRoute('POST', APath, ARow, ARow, 201, TableWork(trAdd, ATable, ADatabase, Address, ARow));
  Result.Change := AddRoute('PUT', RowPath, ARow, ARow, 200, TableWork(trChange, ATable, ADatabase, Address, ARow));
  Result.Remove := AddRoute('DELETE', RowPath, nil, nil, 204, TableWork(trRemove, ATable, ADatabase, Address, ARow));
end;

function TServiceRoutes.Post<TInput, TAnswer>(const APath: string;
  const AHandler: TCallHandler<TInput, TAnswer>): TServiceRoute;
begin
  Result := AddTyped<TInput, TAnswer>('POST', APath, 201, AHandler);
end;

function TServiceRoutes.Put<TInput, TAnswer>(const APath: string;
  const AHandler: TCallHandler<TInput, TAnswer>): TServiceRoute;
begin
  Result := AddTyped<TInput, TAnswer>('PUT', APath, 200, AHandler);
end;

function TServiceRoutes.Patch<TInput, TAnswer>(const APath: string;
  const AHandler: TCallHandler<TInput, TAnswer>): TServiceRoute;
begin
  Result := AddTyped<TInput, TAnswer>('PATCH', APath, 200, AHandler);
end;

function TServiceRoutes.Delete(const APath: string; const AAction: TCallAction): TServiceRoute;
begin
  Result := AddRoute('DELETE', APath, nil, nil, 204,
    function(const ACall: TServiceCall; AInput: TJsonObject): string
    begin
      AAction(ACall);
      Result := '';
    end);
end;

procedure TServiceRoutes.RequireRole(const ARole: string);
begin
  RequireAnyRole([ARole]);
end;

procedure TServiceRoutes.RequireAnyRole(const ARoles: array of string);
begin
  FRoles := FRoles + [RoleText(ARoles)];
end;

procedure TServiceRoutes.UsesDatabase(const AName: string);
begin
  if Trim(AName) = '' then
    raise EServiceSetup.Create('UsesDatabase needs the name of a database');
  FDatabases := FDatabases + [LowerCase(AName)];
end;

{ TServiceHost }

constructor TServiceHost.Create(const AServiceName: string; ASettings: TJsonObject; AChecking, ADescribing: Boolean);
begin
  inherited Create;
  FServiceName := AServiceName;
  FSettings := ASettings;
  FChecking := AChecking or ADescribing;
  FDescribing := ADescribing;
end;

function TServiceHost.GetSettingsRead: Boolean;
begin
  Result := FSettingsType <> nil;
end;

function TServiceHost.CheckedSettings(AType: PTypeInfo): TJsonObject;
begin
  FSettingsType := AType;
  if FDescribing then
    Exit(TJsonObject.Create);

  Result := if FSettings = nil then TJsonObject.Create else FSettings.Clone;
  try
    ResolveSecrets(Result);
    var Faults := CheckInput(Result, AType, True);
    if Length(Faults) > 0 then
      raise EServiceSetup.Create('settings: ' + FaultsText(Faults));
  except
    Result.Free;
    raise;
  end;
end;

function TServiceHost.Settings<T>: T;
begin
  var Json := CheckedSettings(TypeInfo(T));
  try
    Result := TJsonMapper.FromJson<T>(Json);
  finally
    Json.Free;
  end;
end;

{ TLumiService }

constructor TLumiService.Create;
begin
  inherited Create;
end;

procedure TLumiService.Start(const AHost: TServiceHost);
begin
end;

{ the registrations }

procedure RegisterService(const AName: string; AClass: TLumiServiceClass; AContractVersion: Integer);
begin
  var Registration: TServiceRegistration;
  Registration.Name := AName;
  Registration.ServiceClass := AClass;
  Registration.PackageName := RegisteringPackage;
  Registration.ContractVersion := AContractVersion;
  Registrations := Registrations + [Registration];
end;

function RegisteredServices: TArray<TServiceRegistration>;
begin
  Result := Registrations;
end;

procedure SetRegisteringPackage(const APackageName: string);
begin
  RegisteringPackage := APackageName;
end;

function ArrayText(AHolder: TJsonObject): string;
begin
  try
    Result := AHolder.A['Items'].ToJSON;
  finally
    AHolder.Free;
  end;
end;

end.
