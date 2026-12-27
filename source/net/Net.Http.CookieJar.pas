unit Net.Http.CookieJar;

{ What a client remembers of Set-Cookie (RFC 6265, section 5): which cookies are taken, which go with a request, and
  when they are forgotten. Every method may be called from any thread; nothing else is called while the lock is held. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  Net.Url,
  Net.Http.Cookies;
{$ENDREGION}

type
  /// <summary>보관된 쿠키 하나.</summary>
  TStoredCookie = record
    Name: string;
    /// <summary>받은 그대로.</summary>
    Value: string;
    Domain: string;
    Path: string;
    HostOnly: Boolean;
    Secure: Boolean;
    HttpOnly: Boolean;
    /// <summary>끝나는 때(UTC). 0 이면 세션 쿠키다.</summary>
    ExpiresUtc: TDateTime;
  end;

  /// <summary>쿠키 보관함. 클라이언트마다 하나 있고, 아무 스레드에서나 부른다.</summary>
  TCookieJar = class
  strict private
    type
      TEntry = record
        Cookie: TStoredCookie;
        { the order of making, and of the last use }
        Made: Int64;
        Used: Int64;
      end;
    var
      FLock: TCriticalSection;
      FEntries: TList<TEntry>;
      FCounter: Int64;
      FSuffixes: TDictionary<string, Boolean>;
      FMaxTotal: Integer;
      FMaxPerDomain: Integer;
    procedure DropExpired(const ANowUtc: TDateTime);
    procedure DropOldest(const ADomain: string; AMost: Integer);
    procedure Place(const ACookie: TStoredCookie);
    function IsSuffix(const ADomain: string): Boolean;
    function Matching(const AUrl: TUrlParts; const ANowUtc: TDateTime; ATouch: Boolean): TArray<TStoredCookie>;
    function RemoveWhere(const ATest: TPredicate<TStoredCookie>): Integer;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>응답의 Set-Cookie 값 하나를 받아들인다. 규칙에 어긋나면 거짓. 지우라는 쿠키면 지우고 참.</summary>
    function Take(const AUrl: TUrlParts; const ASetCookie: string): Boolean; overload;
    function Take(const AUrl: TUrlParts; const ASetCookie: string; const ANowUtc: TDateTime): Boolean; overload;
    /// <summary>요청에 실을 Cookie 값. 없으면 빈 글.</summary>
    function HeaderFor(const AUrl: TUrlParts): string;
    /// <summary>요청에 실릴 쿠키들, 실리는 순서로.</summary>
    function CookiesFor(const AUrl: TUrlParts): TArray<TStoredCookie>; overload;
    function CookiesFor(const AUrl: TUrlParts; const ANowUtc: TDateTime): TArray<TStoredCookie>; overload;
    /// <summary>쿠키 하나를 검사 없이 넣는다. 같은 (도메인, 경로, 이름)이면 바꾼다.</summary>
    procedure Put(const ACookie: TStoredCookie);
    procedure Clear;
    /// <summary>세션 쿠키를 지운다. 지운 수.</summary>
    function ClearSession: Integer;
    function RemoveExpired: Integer;
    function Remove(const ADomain, APath, AName: string): Boolean;
    /// <summary>이 호스트에 실릴 수 있는 쿠키를 모두 지운다. 지운 수.</summary>
    function RemoveForHost(const AHost: string): Integer;
    function Count: Integer;
    function All: TArray<TStoredCookie>;
    /// <summary>끝나는 때가 있는 쿠키만 글로: '#' 줄 하나, 쿠키마다 탭으로 나눈 여덟 칸.</summary>
    function SaveToText: string;
    /// <summary>SaveToText 의 글을 더한다. 읽을 수 없거나 지난 줄은 건너뛴다.</summary>
    procedure LoadFromText(const AText: string);
    /// <summary>공개 접미사 목록(publicsuffix.org 의 파일 형식)을 들인다. 그 뒤로는 내장 규칙 대신 이것만 쓴다.</summary>
    procedure LoadSuffixList(const AText: string);
    /// <summary>전체 개수의 상한. 넘으면 오래 쓰이지 않은 것부터 지운다. 0 은 없음.</summary>
    property MaxTotal: Integer read FMaxTotal write FMaxTotal;
    property MaxPerDomain: Integer read FMaxPerDomain write FMaxPerDomain;
  end;

/// <summary>누구나 그 아래에 이름을 얻는 도메인인가. 내장 규칙은 흔한 것만 안다: 점 없는 이름, 나라 도메인의
/// 둘째 단계(co.kr, com.au), 알려진 호스팅 도메인. 전체 목록은 TCookieJar.LoadSuffixList 로 준다.</summary>
function IsCommonPublicSuffix(const ADomain: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Generics.Defaults,
  Net.Types,
  Net.Text;
{$ENDREGION}

const
  { second levels that registries of countries hand out names under }
  SecondLevels: array[0..29] of string = ('co', 'com', 'net', 'org', 'edu', 'gov', 'mil', 'ac', 'or', 'go', 'ne', 're',
    'pe', 'kg', 'es', 'ms', 'hs', 'sc', 'ltd', 'plc', 'me', 'nom', 'gob', 'gouv', 'info', 'biz', 'ad', 'ed', 'gr', 'lg');

  KoreanRegions: array[0..16] of string = ('seoul', 'busan', 'daegu', 'incheon', 'gwangju', 'daejeon', 'ulsan', 'sejong',
    'gyeonggi', 'gangwon', 'chungbuk', 'chungnam', 'jeonbuk', 'jeonnam', 'gyeongbuk', 'gyeongnam', 'jeju');

  { everybody gets a name below these }
  Hosts: array[0..29] of string = ('github.io', 'gitlab.io', 'pages.dev', 'workers.dev', 'vercel.app', 'netlify.app',
    'herokuapp.com', 'appspot.com', 'web.app', 'firebaseapp.com', 'run.app', 'cloudfunctions.net', 'azurewebsites.net',
    'cloudapp.net', 'azurestaticapps.net', 'cloudfront.net', 'elasticbeanstalk.com', 's3.amazonaws.com', 'amplifyapp.com',
    'blogspot.com', 'fly.dev', 'onrender.com', 'ngrok.io', 'ngrok-free.app', 'surge.sh', 'glitch.me', 'repl.co',
    'myshopify.com', 'readthedocs.io', 'ondigitalocean.app');

function IsOneOf(const AText: string; const AList: array of string): Boolean;
begin
  for var Item in AList do
    if Item = AText then
      Exit(True);
  Result := False;
end;

function IsCommonPublicSuffix(const ADomain: string): Boolean;
begin
  var Dot := Pos('.', ADomain);
  if Dot = 0 then
    Exit(True);

  var First := Copy(ADomain, 1, Dot - 1);
  var Rest := Copy(ADomain, Dot + 1, MaxInt);
  { a country's domain has two letters }
  if (Length(Rest) = 2) and (IsOneOf(First, SecondLevels) or ((Rest = 'kr') and IsOneOf(First, KoreanRegions))) then
    Exit(True);
  Result := IsOneOf(ADomain, Hosts);
end;

{ small letters, no brackets, no dot at the end }
function PlainHost(const AHost: string): string;
begin
  Result := AsciiLower(AHost);
  if (Length(Result) > 2) and (Result[1] = '[') then
    Result := Copy(Result, 2, Length(Result) - 2);
  while (Result <> '') and (Result[Length(Result)] = '.') do
    SetLength(Result, Length(Result) - 1);
end;

function IsAddress(const AHost: string): Boolean;
var
  Address: TNetAddress;
begin
  Result := TNetAddress.TryParse(AHost, 0, Address);
end;

function PathOf(const AUrl: TUrlParts): string;
begin
  Result := AUrl.Target;
  var Mark := Pos('?', Result);
  if Mark > 0 then
    SetLength(Result, Mark - 1);
  if Result = '' then
    Result := '/';
end;

{ TCookieJar }

constructor TCookieJar.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FEntries := TList<TEntry>.Create;
  FMaxTotal := 3000;
  FMaxPerDomain := 50;
end;

destructor TCookieJar.Destroy;
begin
  FSuffixes.Free;
  FEntries.Free;
  FLock.Free;
  inherited;
end;

function TCookieJar.IsSuffix(const ADomain: string): Boolean;
begin
  if FSuffixes = nil then
    Exit(IsCommonPublicSuffix(ADomain));

  { an exception beats a rule; without any rule the last label is one }
  if FSuffixes.ContainsKey('!' + ADomain) then
    Exit(False);
  var Dot := Pos('.', ADomain);
  Result := (Dot = 0) or FSuffixes.ContainsKey(ADomain) or FSuffixes.ContainsKey('*' + Copy(ADomain, Dot, MaxInt));
end;

procedure TCookieJar.LoadSuffixList(const AText: string);
begin
  var Rules := TDictionary<string, Boolean>.Create;
  for var Line in AText.Split([#10]) do
  begin
    { a rule goes up to the first white space }
    var Rule := Trim(Line);
    var Blank := Pos(' ', Rule);
    if Blank > 0 then
      SetLength(Rule, Blank - 1);
    if (Rule <> '') and (Copy(Rule, 1, 2) <> '//') then
      Rules.AddOrSetValue(AsciiLower(Rule), True);
  end;

  FLock.Enter;
  try
    FSuffixes.Free;
    FSuffixes := Rules;
  finally
    FLock.Leave;
  end;
end;

procedure TCookieJar.DropExpired(const ANowUtc: TDateTime);
begin
  for var I := FEntries.Count - 1 downto 0 do
    if (FEntries[I].Cookie.ExpiresUtc > 0) and (FEntries[I].Cookie.ExpiresUtc <= ANowUtc) then
      FEntries.Delete(I);
end;

{ an empty domain means all }
procedure TCookieJar.DropOldest(const ADomain: string; AMost: Integer);
begin
  if AMost <= 0 then
    Exit;

  while True do
  begin
    var Found := 0;
    var Oldest := -1;
    for var I := 0 to FEntries.Count - 1 do
      if (ADomain = '') or (FEntries[I].Cookie.Domain = ADomain) then
      begin
        Inc(Found);
        if (Oldest < 0) or (FEntries[I].Used < FEntries[Oldest].Used) then
          Oldest := I;
      end;
    if Found <= AMost then
      Exit;
    FEntries.Delete(Oldest);
  end;
end;

procedure TCookieJar.Place(const ACookie: TStoredCookie);
var
  Entry: TEntry;
begin
  Inc(FCounter);
  Entry.Cookie := ACookie;
  Entry.Made := FCounter;
  Entry.Used := FCounter;
  for var I := 0 to FEntries.Count - 1 do
  begin
    var Present := FEntries[I];
    if (Present.Cookie.Name = ACookie.Name) and (Present.Cookie.Domain = ACookie.Domain)
      and (Present.Cookie.Path = ACookie.Path) then
    begin
      { 5.3, 11: the time of making stays, and with it the place in the header }
      Entry.Made := Present.Made;
      FEntries[I] := Entry;
      Exit;
    end;
  end;
  FEntries.Add(Entry);
  DropOldest(ACookie.Domain, FMaxPerDomain);
  if (FMaxTotal > 0) and (FEntries.Count > FMaxTotal) then
    DropOldest('', FMaxTotal);
end;

function TCookieJar.Take(const AUrl: TUrlParts; const ASetCookie: string): Boolean;
begin
  Result := Take(AUrl, ASetCookie, NowUTC);
end;

function TCookieJar.Take(const AUrl: TUrlParts; const ASetCookie: string; const ANowUtc: TDateTime): Boolean;
var
  Received: TReceivedCookie;
  Cookie: TStoredCookie;
begin
  Result := False;
  var Host := PlainHost(AUrl.Host);
  if not TryParseSetCookie(ASetCookie, Host, ANowUtc, Received, DefaultCookiePath(PathOf(AUrl)))
    or (Received.Secure and not AUrl.IsSecure) then
    Exit;

  FLock.Enter;
  try
    var Domain := PlainHost(Received.Domain);
    if not Received.HostOnly then
      if IsAddress(Host) or IsSuffix(Domain) then
      begin
        { nothing is below an address or shares a public suffix; naming oneself is harmless (5.3, 5) }
        if Domain <> Host then
          Exit;
        Received.HostOnly := True;
      end
      else if not CookieDomainMatches(Host, Domain) then
        Exit;

    Cookie.Name := Received.Name;
    Cookie.Value := Received.Value;
    Cookie.Domain := Domain;
    Cookie.Path := Received.Path;
    Cookie.HostOnly := Received.HostOnly;
    Cookie.Secure := Received.Secure;
    Cookie.HttpOnly := Received.HttpOnly;
    Cookie.ExpiresUtc := 0;
    if Received.MaxAge > 0 then
      Cookie.ExpiresUtc := ANowUtc + Received.MaxAge / SecsPerDay;

    Result := True;
    DropExpired(ANowUtc);
    if Received.MaxAge >= 0 then
      Place(Cookie)
    else
      for var I := FEntries.Count - 1 downto 0 do
        if (FEntries[I].Cookie.Name = Cookie.Name) and (FEntries[I].Cookie.Domain = Domain)
          and (FEntries[I].Cookie.Path = Cookie.Path) then
          FEntries.Delete(I);
  finally
    FLock.Leave;
  end;
end;

function TCookieJar.Matching(const AUrl: TUrlParts; const ANowUtc: TDateTime; ATouch: Boolean): TArray<TStoredCookie>;
var
  Found: TList<TEntry>;
begin
  Result := nil;
  FLock.Enter;
  try
    if FEntries.Count = 0 then
      Exit;
    DropExpired(ANowUtc);
    var Host := PlainHost(AUrl.Host);
    var Path := PathOf(AUrl);
    Found := TList<TEntry>.Create;
    try
      for var I := 0 to FEntries.Count - 1 do
      begin
        var Entry := FEntries[I];
        if Entry.Cookie.Secure and not AUrl.IsSecure then
          Continue;
        if not ((Entry.Cookie.Domain = Host)
          or (not Entry.Cookie.HostOnly and CookieDomainMatches(Host, Entry.Cookie.Domain))) then
          Continue;
        if not CookiePathMatches(Path, Entry.Cookie.Path) then
          Continue;

        if ATouch then
        begin
          Inc(FCounter);
          Entry.Used := FCounter;
          FEntries[I] := Entry;
        end;
        Found.Add(Entry);
      end;

      { 5.4, 2: longer paths first, then the older }
      Found.Sort(TComparer<TEntry>.Construct(
        function(const ALeft, ARight: TEntry): Integer
        begin
          Result := Length(ARight.Cookie.Path) - Length(ALeft.Cookie.Path);
          if Result = 0 then
            Result := if ALeft.Made < ARight.Made then -1 else if ALeft.Made > ARight.Made then 1 else 0;
        end));
      SetLength(Result, Found.Count);
      for var I := 0 to Found.Count - 1 do
        Result[I] := Found[I].Cookie;
    finally
      Found.Free;
    end;
  finally
    FLock.Leave;
  end;
end;

function TCookieJar.HeaderFor(const AUrl: TUrlParts): string;
begin
  Result := '';
  for var Cookie in Matching(AUrl, NowUTC, True) do
  begin
    if Result <> '' then
      Result := Result + '; ';
    Result := Result + Cookie.Name + '=' + Cookie.Value;
  end;
end;

function TCookieJar.CookiesFor(const AUrl: TUrlParts): TArray<TStoredCookie>;
begin
  Result := Matching(AUrl, NowUTC, False);
end;

function TCookieJar.CookiesFor(const AUrl: TUrlParts; const ANowUtc: TDateTime): TArray<TStoredCookie>;
begin
  Result := Matching(AUrl, ANowUtc, False);
end;

procedure TCookieJar.Put(const ACookie: TStoredCookie);
begin
  FLock.Enter;
  try
    Place(ACookie);
  finally
    FLock.Leave;
  end;
end;

function TCookieJar.RemoveWhere(const ATest: TPredicate<TStoredCookie>): Integer;
begin
  Result := 0;
  FLock.Enter;
  try
    for var I := FEntries.Count - 1 downto 0 do
      if ATest(FEntries[I].Cookie) then
      begin
        FEntries.Delete(I);
        Inc(Result);
      end;
  finally
    FLock.Leave;
  end;
end;

procedure TCookieJar.Clear;
begin
  FLock.Enter;
  try
    FEntries.Clear;
  finally
    FLock.Leave;
  end;
end;

function TCookieJar.ClearSession: Integer;
begin
  Result := RemoveWhere(
    function(ACookie: TStoredCookie): Boolean
    begin
      Result := ACookie.ExpiresUtc = 0;
    end);
end;

function TCookieJar.RemoveExpired: Integer;
begin
  var Time := NowUTC;
  Result := RemoveWhere(
    function(ACookie: TStoredCookie): Boolean
    begin
      Result := (ACookie.ExpiresUtc > 0) and (ACookie.ExpiresUtc <= Time);
    end);
end;

function TCookieJar.Remove(const ADomain, APath, AName: string): Boolean;
begin
  var Domain := PlainHost(ADomain);
  var Path := APath;
  var Name := AName;
  Result := RemoveWhere(
    function(ACookie: TStoredCookie): Boolean
    begin
      Result := (ACookie.Domain = Domain) and (ACookie.Path = Path) and (ACookie.Name = Name);
    end) > 0;
end;

function TCookieJar.RemoveForHost(const AHost: string): Integer;
begin
  var Host := PlainHost(AHost);
  Result := RemoveWhere(
    function(ACookie: TStoredCookie): Boolean
    begin
      Result := (ACookie.Domain = Host) or (not ACookie.HostOnly and CookieDomainMatches(Host, ACookie.Domain));
    end);
end;

function TCookieJar.Count: Integer;
begin
  FLock.Enter;
  try
    Result := FEntries.Count;
  finally
    FLock.Leave;
  end;
end;

function TCookieJar.All: TArray<TStoredCookie>;
begin
  FLock.Enter;
  try
    SetLength(Result, FEntries.Count);
    for var I := 0 to FEntries.Count - 1 do
      Result[I] := FEntries[I].Cookie;
  finally
    FLock.Leave;
  end;
end;

const
  { of the clock the saved seconds count from: 1970-01-01 }
  UnixStart = 25569;

function TCookieJar.SaveToText: string;
begin
  Result := '# lumi cookies 1'#10;
  for var Cookie in All do
    if Cookie.ExpiresUtc > 0 then
      Result := Result + Cookie.Domain + #9 + IntToStr(Ord(Cookie.HostOnly)) + #9 + EncodeUrlTarget(Cookie.Path) + #9
        + IntToStr(Ord(Cookie.Secure)) + #9 + IntToStr(Ord(Cookie.HttpOnly)) + #9
        + IntToStr(Round((Cookie.ExpiresUtc - UnixStart) * SecsPerDay)) + #9 + EncodeUrlText(Cookie.Name) + #9
        + EncodeUrlText(Cookie.Value) + #10;
end;

procedure TCookieJar.LoadFromText(const AText: string);
var
  Cookie: TStoredCookie;
  Seconds: Int64;
begin
  var Time := NowUTC;
  for var Line in AText.Split([#10]) do
  begin
    var Text := Line;
    if (Text <> '') and (Text[Length(Text)] = #13) then
      SetLength(Text, Length(Text) - 1);
    if (Text = '') or (Text[1] = '#') then
      Continue;

    var Fields := Text.Split([#9]);
    if (Length(Fields) < 8) or (Fields[6] = '') or not TryStrToInt64(Fields[5], Seconds) then
      Continue;
    Cookie.Domain := AsciiLower(Fields[0]);
    Cookie.HostOnly := Fields[1] = '1';
    Cookie.Path := Fields[2];
    Cookie.Secure := Fields[3] = '1';
    Cookie.HttpOnly := Fields[4] = '1';
    Cookie.ExpiresUtc := UnixStart + Seconds / SecsPerDay;
    Cookie.Name := DecodeUrlText(Fields[6], False);
    Cookie.Value := DecodeUrlText(Fields[7], False);
    if Cookie.ExpiresUtc > Time then
      Put(Cookie);
  end;
end;

end.
