unit Server.Auth;

{ Who calls, from the bearer token of a request: its signature (a key of the login's key server, RS256, or the shared
  secret, HS256), its time, its issuer and its audience. The roles are the token's "roles", an array or a text. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Server.Config,
  Server.Contract;
{$ENDREGION}

type
  TTokenReader = class
  public
    { the caller AToken stands for; nil when it is not to be trusted }
    function ReadUser(const AToken: string): TServiceUser; virtual; abstract;
    { False: the keys tokens are checked with have not come yet }
    function IsReady: Boolean; virtual;
  end;

{ the reader the configuration asks for; nil when it has no auth: every route that is not anonymous is a 401 then.
  AStart: False leaves the key server alone (lumiserver check) }
function CreateTokenReader(const AAuth: TAuthConfig; AStart: Boolean): TTokenReader;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Diagnostics,
  System.Json,
  System.Log,
  Net.TextDecode,
  Net.JwtRSA,
  Net.HttpAuth;
{$ENDREGION}

const
  { how often a key server's keys are read again }
  KeyRefreshSeconds = 3600;
  { and at the soonest: it did not answer, or a token names a key not known yet (the login changed its keys) }
  KeyRetrySeconds = 5;

type
  { keeps the keys of the key server; a server started before its login gets them when that is up }
  TKeyRefresher = class(TThread)
  strict private
    FIsAsked: Boolean;
    FKeys: TJwks;
    FUrl: string;
    function Load(AWasLoaded: Boolean): Boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(AKeys: TJwks; const AUrl: string);
    { reads the keys again soon }
    procedure Ask;
  end;

  TSignedTokenReader = class(TTokenReader)
  strict private
    FAuth: TAuthConfig;
    FKeys: TJwks;
    FRefresher: TKeyRefresher;
    function AudienceFits(AClaims: TJsonObject): Boolean;
    function ReadKeyId(const AToken: string; out AKeyId: string): Boolean;
    function UserOf(AClaims: TJsonObject): TServiceUser;
  public
    constructor Create(const AAuth: TAuthConfig; AStart: Boolean);
    destructor Destroy; override;
    function IsReady: Boolean; override;
    function ReadUser(const AToken: string): TServiceUser; override;
  end;

function TTokenReader.IsReady: Boolean;
begin
  Result := True;
end;

constructor TKeyRefresher.Create(AKeys: TJwks; const AUrl: string);
begin
  FKeys := AKeys;
  FUrl := AUrl;
  inherited Create(False);
end;

procedure TKeyRefresher.Ask;
begin
  FIsAsked := True;
end;

function TKeyRefresher.Load(AWasLoaded: Boolean): Boolean;
begin
  var Fault := 'its answer is not 200';
  Result := False;
  try
    Result := FKeys.LoadFromUrl(FUrl) and (FKeys.Count > 0);
  except
    on E: Exception do
      Fault := E.Message;
  end;
  { once, not every few seconds }
  if AWasLoaded and not Result then
    TLog.Instance.Warn(Format('the keys of %s did not come: %s', [FUrl, Fault]), 'server');
end;

procedure TKeyRefresher.Execute;
begin
  var IsLoaded := Load(True);
  var Watch := TStopwatch.StartNew;
  while not Terminated do
  begin
    Sleep(200);
    var Seconds := Watch.ElapsedMilliseconds div 1000;
    if (Seconds < KeyRetrySeconds) or (IsLoaded and not FIsAsked and (Seconds < KeyRefreshSeconds)) then
      Continue;

    FIsAsked := False;
    IsLoaded := Load(IsLoaded);
    Watch := TStopwatch.StartNew;
  end;
end;

constructor TSignedTokenReader.Create(const AAuth: TAuthConfig; AStart: Boolean);
begin
  inherited Create;
  FAuth := AAuth;
  if FAuth.jwks = '' then
    Exit;

  FKeys := TJwks.Create;
  if AStart then
    FRefresher := TKeyRefresher.Create(FKeys, FAuth.jwks);
end;

destructor TSignedTokenReader.Destroy;
begin
  { waits for its thread }
  FRefresher.Free;
  FKeys.Free;
  inherited Destroy;
end;

function TSignedTokenReader.IsReady: Boolean;
begin
  Result := (FKeys = nil) or (FKeys.Count > 0);
end;

{ the audience is one text or several }
function TSignedTokenReader.AudienceFits(AClaims: TJsonObject): Boolean;
begin
  if FAuth.audience = '' then
    Exit(True);

  Result := False;
  if not AClaims.Contains('aud') then
    Exit;
  if AClaims.Types['aud'] = jdtString then
    Exit(AClaims.S['aud'] = FAuth.audience);
  if AClaims.Types['aud'] <> jdtArray then
    Exit;

  for var I := 0 to AClaims.A['aud'].Count - 1 do
    if (AClaims.A['aud'].Types[I] = jdtString) and (AClaims.A['aud'].S[I] = FAuth.audience) then
      Exit(True);
end;

function TSignedTokenReader.ReadKeyId(const AToken: string; out AKeyId: string): Boolean;
begin
  AKeyId := '';
  Result := False;
  var HeaderText: string;
  if not TryUtf8Decode(B64UrlDecodeBytes(AToken.Split(['.'])[0]), HeaderText) then
    Exit;

  var Header := autofree TJsonBaseObject.Parse(HeaderText);
  if not (Header is TJsonObject) then
    Exit;
  AKeyId := TJsonObject(Header).S['kid'];
  Result := True;
end;

function TSignedTokenReader.UserOf(AClaims: TJsonObject): TServiceUser;
begin
  Result := nil;
  var UserName := if AClaims.Contains('sub') then AClaims.Values['sub'].Value else '';
  { without a name it would pass for no caller at all }
  if UserName = '' then
    Exit;

  var Roles: TArray<string> := nil;
  if AClaims.Contains('roles') then
    if AClaims.Types['roles'] = jdtArray then
    begin
      for var I := 0 to AClaims.A['roles'].Count - 1 do
        if AClaims.A['roles'].Types[I] = jdtString then
          Roles := Roles + [AClaims.A['roles'].S[I]];
    end
    else if AClaims.Types['roles'] = jdtString then
      for var Role in AClaims.S['roles'].Split([',', ' ']) do
        if Role <> '' then
          Roles := Roles + [Role];

  Result := TServiceUser.Create(UserName, Roles);
  for var I := 0 to AClaims.Count - 1 do
    if not (AClaims.Types[AClaims.Names[I]] in [jdtNone, jdtArray, jdtObject]) then
      Result.SetClaim(AClaims.Names[I], AClaims.Values[AClaims.Names[I]].Value);
end;

function TSignedTokenReader.ReadUser(const AToken: string): TServiceUser;
begin
  Result := nil;
  if Length(AToken.Split(['.'])) <> 3 then
    Exit;

  var Claims: TJsonObject := nil;
  try
    try
      { the way of signing is the configuration's, never the token's to choose }
      var IsSigned := False;
      if FKeys = nil then
        IsSigned := TJwt.TryDecode(AToken, FAuth.secret, Claims)
      else
      begin
        var KeyId: string;
        var Modulus, Exponent: TBytes;
        if ReadKeyId(AToken, KeyId) then
          if FKeys.TryGetKey(KeyId, Modulus, Exponent) then
            IsSigned := TryDecodeRS256(AToken, Modulus, Exponent, Claims)
          else if FRefresher <> nil then
            FRefresher.Ask;
      end;

      if IsSigned and ((FAuth.issuer = '') or (Claims.S['iss'] = FAuth.issuer)) and AudienceFits(Claims) then
        Result := UserOf(Claims);
    except
      { a token that cannot even be taken apart }
      on Exception do
        Result := nil;
    end;
  finally
    Claims.Free;
  end;
end;

function CreateTokenReader(const AAuth: TAuthConfig; AStart: Boolean): TTokenReader;
begin
  Result := if AAuth.IsSet then TSignedTokenReader.Create(AAuth, AStart) else nil;
end;

end.
