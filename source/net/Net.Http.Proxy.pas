unit Net.Http.Proxy;

{ HTTP proxies: which one, for which hosts, where the setting comes from, and the tunnel (RFC 9110, 9.3.6) as a
  protocol that lies below TLS. Reading the setting of the system is the one place here that asks the OS. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Types,
  Net.Protocol,
  Net.Http.Wire;
{$ENDREGION}

type
  /// <summary>One proxy and the places that bypass it. No proxy if Host is empty.</summary>
  TProxySettings = record
    /// <summary>IPv6 with brackets.</summary>
    Host: string;
    Port: Word;
    User: string;
    Password: string;
    /// <summary>Items separated by ';', ',' or spaces: '*' all, '&lt;local&gt;' names without a dot, '*suffix' names ending
    /// with it, anything else the same name.</summary>
    Bypass: string;
    class function None: TProxySettings; static;
    class function Make(const AHost: string; APort: Word; const ABypass: string = ''): TProxySettings; static;
    /// <summary>Reads "[scheme://][user[:password]@]host[:port][/...]". Port 80 if absent.</summary>
    class function TryParse(const AText: string; out AProxy: TProxySettings): Boolean; static;
    /// <summary>In the order HTTPS_PROXY, HTTP_PROXY, ALL_PROXY (also the lower-case names of each) and NO_PROXY. False if
/// none.</summary>
    class function FromEnvironment(out AProxy: TProxySettings): Boolean; static;
    /// <summary>Windows: this user's Internet settings (False if turned off; automatic configuration scripts are not read).
    /// Linux: the same as FromEnvironment.</summary>
    class function FromSystem(out AProxy: TProxySettings): Boolean; static;
    /// <summary>Reads the two texts of the Windows settings (ProxyServer, ProxyOverride).</summary>
    class function TryParseSystem(const AServer, AOverride: string; out AProxy: TProxySettings): Boolean; static;
    /// <summary>Whether it is used when going to this host. This computer (localhost, 127.x, ::1) is never proxied.</summary>
    function AppliesTo(const AHost: string): Boolean;
    /// <summary>Value of Proxy-Authorization. Empty text if there is no account.</summary>
    function Authorization: string;
    function IsSame(const AOther: TProxySettings): Boolean;
  end;

  /// <summary>Sends CONNECT to the proxy and, on 2xx, carries bytes as they are. Laid under TLS.</summary>
  TConnectTunnel = class(TNetProtocol)
  strict private
    FAuthority: string;
    FAuthorization: string;
    FReader: TWireReader;
    FOpen: Boolean;
  public
    /// <param name="AAuthority">host:port. IPv6 with brackets.</param>
    constructor Create(const AAuthority, AAuthorization: string);
    destructor Destroy; override;
    procedure Started(var AOutput: TNetOutput); override;
    function IsReady: Boolean; override;
    procedure Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput); override;
    procedure PeerFinished(var AOutput: TNetOutput); override;
  end;

/// <summary>::1 from [::1]. Unchanged if there are no brackets.</summary>
function WithoutBrackets(const AHost: string): string;
/// <summary>Value for Basic authentication (RFC 7617, UTF-8).</summary>
function BasicAuthorization(const AUser, APassword: string): string;

implementation

{$REGION 'uses'}
uses
  System.NetEncoding,
  Net.Text,
  Net.Url,
  Net.Http.Headers;
{$ENDREGION}

const
  MaxAnswerHead = 65536;

function BasicAuthorization(const AUser, APassword: string): string;
begin
  Result := 'Basic ' + TNetEncoding.Base64String.EncodeBytesToString(TextToUtf8(AUser + ':' + APassword));
end;

function WithoutBrackets(const AHost: string): string;
begin
  Result := AHost;
  if (Length(Result) > 2) and (Result[1] = '[') and (Result[Length(Result)] = ']') then
    Result := Copy(Result, 2, Length(Result) - 2);
end;

{ TProxySettings }

class function TProxySettings.None: TProxySettings;
begin
  Result := Default(TProxySettings);
end;

class function TProxySettings.Make(const AHost: string; APort: Word; const ABypass: string): TProxySettings;
begin
  Result := Default(TProxySettings);
  Result.Host := AHost;
  Result.Port := APort;
  Result.Bypass := ABypass;
end;

class function TProxySettings.TryParse(const AText: string; out AProxy: TProxySettings): Boolean;
var
  Parts: TUrlParts;
begin
  AProxy := Default(TProxySettings);
  var Text := TrimBlanks(AText);
  var Mark := Pos('://', Text);
  if Mark > 0 then
    Text := Copy(Text, Mark + 3, MaxInt);
  var Stop := Pos('/', Text);
  if Stop > 0 then
    SetLength(Text, Stop - 1);

  { the last one: a password may hold an "@" that nobody encoded }
  var At := Text.LastIndexOf('@') + 1;
  if At > 0 then
  begin
    var Account := Copy(Text, 1, At - 1);
    Text := Copy(Text, At + 1, MaxInt);
    var Colon := Pos(':', Account);
    if Colon > 0 then
    begin
      AProxy.Password := DecodeUrlText(Copy(Account, Colon + 1, MaxInt), False);
      SetLength(Account, Colon - 1);
    end;
    AProxy.User := DecodeUrlText(Account, False);
  end;

  Result := TrySplitUrl('http://' + Text, Parts);
  if Result then
  begin
    AProxy.Host := Parts.Host;
    AProxy.Port := Parts.Port;
  end
  else
    AProxy := Default(TProxySettings);
end;

function Variable(const AName: string): string;
begin
  Result := GetEnvironmentVariable(AName);
  if Result = '' then
    Result := GetEnvironmentVariable(AsciiLower(AName));
end;

class function TProxySettings.FromEnvironment(out AProxy: TProxySettings): Boolean;
const
  Names: array[0..2] of string = ('HTTPS_PROXY', 'HTTP_PROXY', 'ALL_PROXY');
begin
  AProxy := Default(TProxySettings);
  var Address := '';
  for var Name in Names do
    if Address = '' then
      Address := Variable(Name);
  if (Address = '') or not TryParse(Address, AProxy) then
    Exit(False);

  var Bypass := '';
  for var Item in Variable('NO_PROXY').Split([',', ';', ' ']) do
  begin
    var Entry := TrimBlanks(Item);
    if Entry = '' then
      Continue;
    if Entry = '*' then
    begin
      AProxy := Default(TProxySettings);
      Exit(False);
    end;
    { ".domain" means the domain itself and all below }
    if Entry[1] = '.' then
      Entry := '*' + Entry + ';' + Copy(Entry, 2, MaxInt);
    if Bypass <> '' then
      Bypass := Bypass + ';';
    Bypass := Bypass + Entry;
  end;
  AProxy.Bypass := Bypass;
  Result := True;
end;

class function TProxySettings.TryParseSystem(const AServer, AOverride: string; out AProxy: TProxySettings): Boolean;
begin
  AProxy := Default(TProxySettings);
  var Address := TrimBlanks(AServer);
  if Pos('=', Address) > 0 then
  begin
    { one for each scheme: "http=a:80;https=b:81" }
    var ForPlain := '';
    var ForSecure := '';
    for var Item in Address.Split([';', ' ']) do
    begin
      var Equal := Pos('=', Item);
      var Scheme := TrimBlanks(Copy(Item, 1, Equal - 1));
      if SameAsciiText(Scheme, 'https') then
        ForSecure := Copy(Item, Equal + 1, MaxInt)
      else if SameAsciiText(Scheme, 'http') then
        ForPlain := Copy(Item, Equal + 1, MaxInt);
    end;
    Address := if ForSecure <> '' then ForSecure else ForPlain;
  end;
  Result := (Address <> '') and TryParse(Address, AProxy);
  if Result then
    AProxy.Bypass := AOverride;
end;

{$IFDEF MSWINDOWS}
const
  CurrentUserKey = NativeUInt(NativeInt(Integer($80000001)));
  { RRF_RT_REG_SZ and RRF_RT_REG_DWORD }
  WantText = $2;
  WantNumber = $10;
  InternetKey = 'Software\Microsoft\Windows\CurrentVersion\Internet Settings';

function p_RegGetValue(AKey: NativeUInt; ASubKey, AValue: PWideChar; AFlags: Cardinal; AKind, AData: Pointer;
  var ASize: Cardinal): Integer; stdcall; external 'advapi32.dll' name 'RegGetValueW';

function InternetText(const AName: string): string;
var
  Size: Cardinal;
begin
  Result := '';
  Size := 0;
  if (p_RegGetValue(CurrentUserKey, InternetKey, PWideChar(AName), WantText, nil, nil, Size) <> 0) or (Size < 4) then
    Exit;
  { room for a value that grew in between is not worth a loop: the second call then fails }
  var Letters: TArray<Char>;
  SetLength(Letters, Size div 2 + 1);
  if p_RegGetValue(CurrentUserKey, InternetKey, PWideChar(AName), WantText, nil, @Letters[0], Size) = 0 then
    Result := PChar(@Letters[0]);
end;

class function TProxySettings.FromSystem(out AProxy: TProxySettings): Boolean;
var
  Enabled: Cardinal;
  Size: Cardinal;
begin
  AProxy := Default(TProxySettings);
  Enabled := 0;
  Size := SizeOf(Enabled);
  Result := (p_RegGetValue(CurrentUserKey, InternetKey, 'ProxyEnable', WantNumber, nil, @Enabled, Size) = 0)
    and (Enabled <> 0) and TryParseSystem(InternetText('ProxyServer'), InternetText('ProxyOverride'), AProxy);
end;
{$ELSE}
{ there is no setting of the system to ask: the variables are what programs go by here }
class function TProxySettings.FromSystem(out AProxy: TProxySettings): Boolean;
begin
  Result := FromEnvironment(AProxy);
end;
{$ENDIF}

function TProxySettings.AppliesTo(const AHost: string): Boolean;
var
  Address: TNetAddress;
begin
  if Host = '' then
    Exit(False);

  var Name := AsciiLower(WithoutBrackets(AHost));
  if (Name = 'localhost') or (TNetAddress.TryParse(Name, 0, Address) and Address.IsLoopback) then
    Exit(False);

  for var Item in Bypass.Split([';', ',', ' ']) do
  begin
    var Entry := AsciiLower(WithoutBrackets(TrimBlanks(Item)));
    if Entry = '' then
      Continue;
    if (Entry = '*') or (Entry = Name) then
      Exit(False);
    if Entry = '<local>' then
    begin
      if (Pos('.', Name) = 0) and (Pos(':', Name) = 0) then
        Exit(False);
    end
    else if (Entry[1] = '*') and Name.EndsWith(Copy(Entry, 2, MaxInt)) then
      Exit(False);
  end;
  Result := True;
end;

function TProxySettings.Authorization: string;
begin
  Result := if (User = '') and (Password = '') then '' else BasicAuthorization(User, Password);
end;

function TProxySettings.IsSame(const AOther: TProxySettings): Boolean;
begin
  Result := (Host = AOther.Host) and (Port = AOther.Port) and (User = AOther.User) and (Password = AOther.Password)
    and (Bypass = AOther.Bypass);
end;

{ TConnectTunnel }

constructor TConnectTunnel.Create(const AAuthority, AAuthorization: string);
begin
  inherited Create;
  FAuthority := AAuthority;
  FAuthorization := AAuthorization;
  var Limits := TWireLimits.Standard;
  Limits.MaxHeadBytes := MaxAnswerHead;
  FReader := TWireReader.Create(wsResponses, Limits);
  FReader.ExpectAnswerTo('CONNECT');
  { the body of a refusal is not read }
  FReader.PauseBeforeBody := True;
end;

destructor TConnectTunnel.Destroy;
begin
  FReader.Free;
  inherited;
end;

procedure TConnectTunnel.Started(var AOutput: TNetOutput);
var
  Headers: THttpHeaders;
begin
  Headers.Clear;
  Headers.Add('Host', FAuthority);
  Headers.Add('Proxy-Connection', 'keep-alive');
  if FAuthorization <> '' then
    Headers.Add('Proxy-Authorization', FAuthorization);
  AOutput.Send(BuildRequestHead('CONNECT', FAuthority, Headers));
end;

function TConnectTunnel.IsReady: Boolean;
begin
  Result := FOpen;
end;

procedure TConnectTunnel.Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput);
begin
  if FOpen then
  begin
    AOutput.PassUp(AData, ACount);
    Exit;
  end;

  FReader.Feed(AData, ACount);
  for var I := 0 to FReader.EventCount - 1 do
  begin
    var Event := FReader.Events[I];
    if Event.Kind = weFailed then
    begin
      AOutput.Fail(nfProxy, 'the answer of the proxy cannot be read: ' + FReader.Failure.Text);
      Exit;
    end;
    if Event.Kind <> weHead then
      Continue;

    var Head := FReader.Heads[Event.HeadNo];
    if Head.Interim then
      Continue;
    if Head.StatusCode div 100 <> 2 then
    begin
      AOutput.Fail(nfProxy, Format('the proxy refused the tunnel to %s: %d %s',
        [FAuthority, Head.StatusCode, Head.Reason]));
      AOutput.Error.Code := Head.StatusCode;
      Exit;
    end;
    FOpen := True;
    var Rest := FReader.TakeRest;
    AOutput.PassUp(Rest);
    Exit;
  end;
end;

procedure TConnectTunnel.PeerFinished(var AOutput: TNetOutput);
begin
  if FOpen then
    AOutput.PassEnd
  else
    AOutput.Fail(nfProxy, 'the proxy closed the connection before it answered');
end;

end.
