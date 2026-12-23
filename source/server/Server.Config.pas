unit Server.Config;

(* The server's configuration: one JSON file, checked whole before anything starts. An unknown key, a missing one that
  is needed and a value of the wrong type are faults with their place (databases.main.maxPool); a secret written into
  the file is a warning.

    { "listen":    { "address": "127.0.0.1", "port": 8080 },
      "databases": { "main": { "uri": "postgresql://app@db/erp", "password": "env:ERP_DB_PASSWORD" } },
      "auth":      { "jwks": "https://login.example.com/jwks", "issuer": "erp", "audience": "erp-api" },
      "limits":    { "concurrentRequests": 48 },
      "services":  { "orders": { "package": "orders.fpl", "settings": { "allowBackorder": false } } } } *)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.TypInfo,
  System.Generics.Collections,
  System.Json,
  Server.Validation;
{$ENDREGION}

type
  EServerConfig = class(Exception);

  TListenConfig = record
    address: string;
    { 0: a free one, told in the log }
    [VMin(0)]
    [VMax(65535)]
    port: Integer;
  end;

  TDatabaseConfig = record
    [VRequired]
    uri: string;
    password: string;
    [VMin(1)]
    maxPool: Integer;
    { how long a request waits for a free connection before it is a 503 }
    [VMin(1)]
    waitSeconds: Integer;
    { run on each new connection }
    initSql: TArray<string>;
  end;

  { who signs the tokens: a key server's address (RS256), or a secret shared with the login (HS256) }
  TAuthConfig = record
    jwks: string;
    secret: string;
    issuer: string;
    audience: string;
    function IsSet: Boolean;
  end;

  TLimitConfig = record
    [VMin(1)]
    bodyBytes: Int64;
    [VMin(1024)]
    headerBytes: Int64;
    { more at a time are answered 503 }
    [VMin(1)]
    [VMax(1000)]
    concurrentRequests: Integer;
    { for a request to arrive whole }
    [VMin(1)]
    readSeconds: Integer;
    { for one database command, where the database can be told so }
    [VMin(1)]
    commandSeconds: Integer;
    { the most rows ACall.Page gives a list }
    [VMin(1)]
    pageRows: Integer;
    { for the requests under way when the server stops }
    [VMin(0)]
    drainSeconds: Integer;
  end;

  TCorsConfig = record
    { https://app.example.com; * is every one }
    origins: TArray<string>;
  end;

  TLogConfig = record
    { a relative one is beside the configuration; empty: the console only }
    folder: string;
  end;

  { the OpenAPI document of the services at /openapi.json, for whoever asks: it names every address and field }
  TOpenApiConfig = record
    serve: Boolean;
    title, version: string;
  end;

  TServerConfig = class
  strict private
    FAuth: TAuthConfig;
    FContentHash: string;
    FCors: TCorsConfig;
    FDatabases: TDictionary<string, TDatabaseConfig>;
    FDisabledServices: TArray<string>;
    FFolder: string;
    FLimits: TLimitConfig;
    FListen: TListenConfig;
    FLog: TLogConfig;
    FOpenApi: TOpenApiConfig;
    FPackages: TDictionary<string, string>;
    FRoot: TJsonObject;
    FServiceNames: TArray<string>;
    FWarnings: TArray<string>;
    procedure CheckKeys;
    procedure FindPlainSecrets(const APath: string; AJson: TJsonObject);
    procedure ReadAuth;
    procedure ReadDatabases;
    procedure ReadLimits;
    procedure ReadServices;
    { the object under AKey, an empty one when the file has none; made ready for the record AType }
    function Section(const AKey: string): TJsonObject;
    procedure CheckSection(const APath: string; AJson: TJsonObject; AType: PTypeInfo);
  public
    { the text of a configuration; AFolder: where its relative files are }
    constructor Create(const AText, AFolder: string);
    constructor CreateFromFile(const AFileName: string);
    destructor Destroy; override;

    { the "settings" of a service; nil when it has none }
    function ServiceSettings(const AName: string): TJsonObject;
    { the package a service is in; '' when it is linked into the program }
    function ServicePackage(const AName: string): string;

    property Listen: TListenConfig read FListen;
    property Databases: TDictionary<string, TDatabaseConfig> read FDatabases;
    property Auth: TAuthConfig read FAuth;
    property Limits: TLimitConfig read FLimits;
    property Cors: TCorsConfig read FCors;
    property Log: TLogConfig read FLog;
    property OpenApi: TOpenApiConfig read FOpenApi;
    property Folder: string read FFolder;
    { those to serve, in the order of the file }
    property ServiceNames: TArray<string> read FServiceNames;
    { those with "enabled": false: their packages are not loaded, their settings not looked at }
    property DisabledServices: TArray<string> read FDisabledServices;
    { of the text, SHA-256: tells whether the file is still the one that runs }
    property ContentHash: string read FContentHash;
    property Warnings: TArray<string> read FWarnings;
  end;

{ the password in scheme://user:password@host; '' when it has none }
function PasswordInUri(const AUri: string): string;

{ the limits a configuration that says nothing has }
function DefaultLimits: TLimitConfig;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.Hash,
  System.JsonMapper,
  Server.Secrets;
{$ENDREGION}

const
  RootKeys: array of string = ['listen', 'databases', 'auth', 'limits', 'cors', 'log', 'openapi', 'services'];
  { HS256 takes a key as long as its hash (RFC 7518, 3.2) }
  ShortestSigningSecret = 32;

function TAuthConfig.IsSet: Boolean;
begin
  Result := (jwks <> '') or (secret <> '');
end;

function DefaultLimits: TLimitConfig;
begin
  Result.bodyBytes := 4 * 1024 * 1024;
  Result.headerBytes := 64 * 1024;
  Result.concurrentRequests := 48;
  Result.readSeconds := 30;
  Result.commandSeconds := 30;
  Result.pageRows := 200;
  Result.drainSeconds := 30;
end;

function PasswordInUri(const AUri: string): string;
begin
  Result := '';
  var Start := AUri.IndexOf('://');
  if Start < 0 then
    Exit;

  var Authority := AUri.Substring(Start + 3);
  var Finish := Authority.IndexOf('/');
  if Finish >= 0 then
    Authority := Authority.Substring(0, Finish);
  var At := Authority.LastIndexOf('@');
  var Colon := Authority.IndexOf(':');
  if (Colon >= 0) and (Colon < At) then
    Result := Authority.Substring(Colon + 1, At - Colon - 1);
end;

constructor TServerConfig.CreateFromFile(const AFileName: string);
begin
  if not FileExists(AFileName) then
    raise EServerConfig.CreateFmt('the configuration %s is not there', [AFileName]);
  Create(TFile.ReadAllText(AFileName, TEncoding.UTF8), ExtractFilePath(ExpandFileName(AFileName)));
end;

constructor TServerConfig.Create(const AText, AFolder: string);
begin
  inherited Create;
  FFolder := AFolder;
  FContentHash := THashSHA2.GetHashString(AText).ToLower;
  FDatabases := TDictionary<string, TDatabaseConfig>.Create;
  FPackages := TDictionary<string, string>.Create;
  SetSecretFolder(AFolder);

  var Parsed: TJsonBaseObject := nil;
  try
    Parsed := TJsonBaseObject.Parse(AText);
  except
    on E: EJsonParserException do
      raise EServerConfig.CreateFmt('the configuration is not JSON: %s', [E.Message]);
  end;
  if not (Parsed is TJsonObject) then
  begin
    Parsed.Free;
    raise EServerConfig.Create('the configuration must be a JSON object');
  end;
  FRoot := TJsonObject(Parsed);

  try
    CheckKeys;
    FindPlainSecrets('', FRoot);

    var ListenJson := Section('listen');
    if not ListenJson.Contains('address') then
      ListenJson.S['address'] := '127.0.0.1';
    if not ListenJson.Contains('port') then
      ListenJson.I['port'] := 8080;
    CheckSection('listen', ListenJson, TypeInfo(TListenConfig));
    FListen := TJsonMapper.FromJson<TListenConfig>(ListenJson);

    ReadLimits;
    ReadAuth;
    CheckSection('cors', Section('cors'), TypeInfo(TCorsConfig));
    FCors := TJsonMapper.FromJson<TCorsConfig>(Section('cors'));
    CheckSection('log', Section('log'), TypeInfo(TLogConfig));
    FLog := TJsonMapper.FromJson<TLogConfig>(Section('log'));
    CheckSection('openapi', Section('openapi'), TypeInfo(TOpenApiConfig));
    FOpenApi := TJsonMapper.FromJson<TOpenApiConfig>(Section('openapi'));
    ReadDatabases;
    ReadServices;
  except
    on E: ESecretError do
      raise EServerConfig.Create(E.Message);
  end;
end;

destructor TServerConfig.Destroy;
begin
  FRoot.Free;
  FDatabases.Free;
  FPackages.Free;
  inherited Destroy;
end;

procedure TServerConfig.CheckKeys;
begin
  for var I := 0 to FRoot.Count - 1 do
  begin
    var Key := FRoot.Names[I];
    var IsKnown := False;
    for var RootKey in RootKeys do
      IsKnown := IsKnown or (RootKey = Key);
    if not IsKnown then
      raise EServerConfig.CreateFmt('%s: unknown key; there are %s', [Key, string.Join(', ', RootKeys)]);
    if (FRoot.Types[Key] <> jdtObject) or FRoot.IsNull(Key) then
      raise EServerConfig.CreateFmt('%s: must be an object', [Key]);
  end;
end;

function TServerConfig.Section(const AKey: string): TJsonObject;
begin
  { O[] makes the object when there is none }
  Result := FRoot.O[AKey];
end;

procedure TServerConfig.CheckSection(const APath: string; AJson: TJsonObject; AType: PTypeInfo);
begin
  var Faults := CheckInput(AJson, AType, True);
  if Length(Faults) = 0 then
    Exit;

  for var I := 0 to High(Faults) do
    Faults[I].Field := APath + '.' + Faults[I].Field;
  raise EServerConfig.Create(FaultsText(Faults));
end;

{ a warning for each secret that is in the file itself; it is kept out of the log all the same }
procedure TServerConfig.FindPlainSecrets(const APath: string; AJson: TJsonObject);
begin
  for var I := 0 to AJson.Count - 1 do
  begin
    var Key := AJson.Names[I];
    var Path := if APath = '' then Key else APath + '.' + Key;
    case AJson.Types[Key] of
      jdtObject:
        if not AJson.IsNull(Key) then
          FindPlainSecrets(Path, AJson.O[Key]);
      jdtString:
        begin
          var Text := AJson.S[Key];
          if (Text = '') or IsSecretReference(Text) then
            Continue;

          var Plain := PasswordInUri(Text);
          if IsSecretName(Key) then
            Plain := Text;
          if Plain <> '' then
          begin
            RememberSecret(Plain);
            FWarnings := FWarnings + [Path + ': a secret is written in the file; name where it is instead ' +
              '("env:NAME", "file:name" or "dpapi:name")'];
          end;
        end;
    else
      { no text }
    end;
  end;
end;

procedure TServerConfig.ReadLimits;
begin
  var Json := Section('limits');
  CheckSection('limits', Json, TypeInfo(TLimitConfig));
  var Given := TJsonMapper.FromJson<TLimitConfig>(Json);

  FLimits := DefaultLimits;
  if Json.Contains('bodyBytes') then
    FLimits.bodyBytes := Given.bodyBytes;
  if Json.Contains('headerBytes') then
    FLimits.headerBytes := Given.headerBytes;
  if Json.Contains('concurrentRequests') then
    FLimits.concurrentRequests := Given.concurrentRequests;
  if Json.Contains('readSeconds') then
    FLimits.readSeconds := Given.readSeconds;
  if Json.Contains('commandSeconds') then
    FLimits.commandSeconds := Given.commandSeconds;
  if Json.Contains('pageRows') then
    FLimits.pageRows := Given.pageRows;
  if Json.Contains('drainSeconds') then
    FLimits.drainSeconds := Given.drainSeconds;
end;

procedure TServerConfig.ReadAuth;
begin
  var Json := Section('auth');
  ResolveSecrets(Json);
  CheckSection('auth', Json, TypeInfo(TAuthConfig));
  FAuth := TJsonMapper.FromJson<TAuthConfig>(Json);
  if Json.Count = 0 then
    Exit;

  if (FAuth.jwks = '') = (FAuth.secret = '') then
    raise EServerConfig.Create('auth: give one of jwks and secret');
  if (FAuth.secret <> '') and (Length(TEncoding.UTF8.GetBytes(FAuth.secret)) < ShortestSigningSecret) then
    raise EServerConfig.CreateFmt('auth.secret: must be %d bytes or more', [ShortestSigningSecret]);
  if (FAuth.jwks <> '') and not FAuth.jwks.StartsWith('https://', True) then
    FWarnings := FWarnings + ['auth.jwks: not https; whoever is between can sign tokens'];
  { without them a token the same login made for another program opens this one }
  if (FAuth.issuer = '') or (FAuth.audience = '') then
    FWarnings := FWarnings + ['auth: without issuer and audience a token made for another program is taken'];
end;

procedure TServerConfig.ReadDatabases;
begin
  var All := Section('databases');
  for var I := 0 to All.Count - 1 do
  begin
    var Key := All.Names[I];
    var Path := 'databases.' + Key;
    if (All.Types[Key] <> jdtObject) or All.IsNull(Key) then
      raise EServerConfig.CreateFmt('%s: must be an object', [Path]);

    var Json := All.O[Key];
    try
      ResolveSecrets(Json);
    except
      on E: ESecretError do
        raise EServerConfig.Create(Path + '.' + E.Message);
    end;
    CheckSection(Path, Json, TypeInfo(TDatabaseConfig));
    var Database := TJsonMapper.FromJson<TDatabaseConfig>(Json);
    if Database.maxPool = 0 then
      Database.maxPool := 10;
    if Database.waitSeconds = 0 then
      Database.waitSeconds := 5;
    { an address that came from env: or file: }
    RememberSecret(PasswordInUri(Database.uri));
    RememberSecret(Database.password);
    if not FDatabases.TryAdd(LowerCase(Key), Database) then
      raise EServerConfig.CreateFmt('%s: there twice', [Path]);
  end;
end;

procedure TServerConfig.ReadServices;
begin
  var All := Section('services');
  for var I := 0 to All.Count - 1 do
  begin
    var Key := All.Names[I];
    var Path := 'services.' + Key;
    if (All.Types[Key] <> jdtObject) or All.IsNull(Key) then
      raise EServerConfig.CreateFmt('%s: must be an object', [Path]);

    var Json := All.O[Key];
    for var J := 0 to Json.Count - 1 do
    begin
      var Name := Json.Names[J];
      if (Name <> 'package') and (Name <> 'settings') and (Name <> 'enabled') then
        raise EServerConfig.CreateFmt('%s.%s: unknown key', [Path, Name]);
      if (Name = 'package') and ((Json.Types[Name] <> jdtString) or (Json.S[Name] = '')) then
        raise EServerConfig.CreateFmt('%s.package: must be a file name', [Path]);
      if (Name = 'settings') and ((Json.Types[Name] <> jdtObject) or Json.IsNull(Name)) then
        raise EServerConfig.CreateFmt('%s.settings: must be an object', [Path]);
      if (Name = 'enabled') and (Json.Types[Name] <> jdtBool) then
        raise EServerConfig.CreateFmt('%s.enabled: must be true or false', [Path]);
    end;

    if FPackages.ContainsKey(Key) then
      raise EServerConfig.CreateFmt('%s: there twice', [Path]);
    if Json.Contains('enabled') and not Json.B['enabled'] then
      FDisabledServices := FDisabledServices + [Key]
    else
      FServiceNames := FServiceNames + [Key];
    FPackages.Add(Key, if Json.Contains('package') then Json.S['package'] else '');
  end;
end;

function TServerConfig.ServiceSettings(const AName: string): TJsonObject;
begin
  Result := nil;
  if FPackages.ContainsKey(AName) and Section('services').O[AName].Contains('settings') then
    Result := Section('services').O[AName].O['settings'];
end;

function TServerConfig.ServicePackage(const AName: string): string;
begin
  if not FPackages.TryGetValue(AName, Result) then
    Result := '';
end;

end.
