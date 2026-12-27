unit Net.Http.Cookies;

{ Cookies (RFC 6265). The two directions have a type each because a value is treated differently: a server's value is
  percent-encoded on the way out and decoded when it comes back, a client keeps what it was given byte for byte. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Text;
{$ENDREGION}

type
  TCookieSameSite = (csUnset, csStrict, csLax, csNone);

  /// <summary>서버가 내보내는 쿠키. Value 는 평문이고 BuildSetCookie 가 인코딩한다.</summary>
  TReplyCookie = record
    Name: string;
    Value: string;
    Path: string;
    Domain: string;
    /// <summary>초. 0 은 세션 쿠키(쓰지 않는다), 음수는 지움.</summary>
    MaxAge: Integer;
    HttpOnly: Boolean;
    Secure: Boolean;
    SameSite: TCookieSameSite;
    /// <summary>속성 없는 쿠키.</summary>
    class function Make(const AName, AValue: string): TReplyCookie; static;
  end;

  /// <summary>클라이언트가 받은 쿠키. Value 는 받은 그대로다.</summary>
  TReceivedCookie = record
    Name: string;
    Value: string;
    Path: string;
    Domain: string;
    /// <summary>Domain 속성이 없었다: 이 호스트에만 보낸다.</summary>
    HostOnly: Boolean;
    /// <summary>남은 초. 0 은 세션 쿠키, 음수는 지금 지움.</summary>
    MaxAge: Integer;
    HttpOnly: Boolean;
    Secure: Boolean;
    SameSite: TCookieSameSite;
  end;

/// <summary>요청의 Cookie 값을 읽는다. 값은 퍼센트 디코딩한다.</summary>
function ParseCookieHeader(const AText: string): TNameValues;
/// <summary>요청의 Cookie 값을 만든다. 값은 준 그대로 쓴다(CR, LF, NUL, 세미콜론은 뺀다).</summary>
function BuildCookieHeader(const ACookies: TNameValues): string;

/// <summary>Set-Cookie 값 하나를 읽는다. 쿠키가 아니면 거짓이고 결과는 모두 비어 있다.</summary>
function TryParseSetCookie(const AText, ADefaultDomain: string; const ANowUtc: TDateTime; out ACookie: TReceivedCookie;
  const ADefaultPath: string = '/'): Boolean;
/// <summary>Set-Cookie 값을 만든다. 줄과 속성을 나누는 글자(CR, LF, NUL, 세미콜론)는 이름과 속성에서 뺀다.</summary>
function BuildSetCookie(const ACookie: TReplyCookie): string;

/// <summary>요청 경로에 이 쿠키를 싣는가(RFC 6265 5.1.4).</summary>
function CookiePathMatches(const ARequestPath, ACookiePath: string): Boolean;
/// <summary>호스트가 쿠키의 도메인이거나 그 아래인가(RFC 6265 5.1.3).</summary>
function CookieDomainMatches(const AHost, ACookieDomain: string): Boolean;
/// <summary>Path 속성이 없을 때의 경로(RFC 6265 5.1.4).</summary>
function DefaultCookiePath(const ARequestPath: string): string;

implementation

{$REGION 'uses'}
uses
  Net.Types,
  Net.Url,
  Net.Http.Headers;
{$ENDREGION}

const
  SameSiteNames: array[csStrict..csNone] of string = ('Strict', 'Lax', 'None');

class function TReplyCookie.Make(const AName, AValue: string): TReplyCookie;
begin
  Result := Default(TReplyCookie);
  Result.Name := AName;
  Result.Value := AValue;
end;

{ takes the next piece up to a semicolon and cuts it at its first "=" }
function NextPiece(const AText: string; var APosition: Integer; out AName, AValue: string; out AHasValue: Boolean): Boolean;
begin
  Result := APosition <= Length(AText);
  if not Result then
    Exit;

  var Stop := APosition;
  while (Stop <= Length(AText)) and (AText[Stop] <> ';') do
    Inc(Stop);
  var Piece := TrimBlanks(Copy(AText, APosition, Stop - APosition));
  APosition := Stop + 1;

  var Equal := Pos('=', Piece);
  AHasValue := Equal > 0;
  if AHasValue then
  begin
    AName := TrimBlanks(Copy(Piece, 1, Equal - 1));
    AValue := TrimBlanks(Copy(Piece, Equal + 1, MaxInt));
  end
  else
  begin
    AName := Piece;
    AValue := '';
  end;
end;

function ParseCookieHeader(const AText: string): TNameValues;
var
  Name, Value: string;
  HasValue: Boolean;
begin
  Result.Clear;
  var Position := 1;
  while NextPiece(AText, Position, Name, Value, HasValue) do
    if (Name <> '') or HasValue then
      Result.Add(Name, DecodeUrlText(Value, False));
end;

{ a semicolon inside a name or an attribute would begin another attribute }
function Cleaned(const AText: string): string;
begin
  Result := StringReplace(StripLineBreaks(AText), ';', '', [rfReplaceAll]);
end;

function BuildCookieHeader(const ACookies: TNameValues): string;
begin
  Result := '';
  for var I := 0 to ACookies.Count - 1 do
  begin
    var Cookie := ACookies.Items[I];
    if I > 0 then
      Result := Result + '; ';
    Result := Result + Cleaned(Cookie.Name) + '=' + Cleaned(Cookie.Value);
  end;
end;

{ RFC 6265 5.2.2: digits, a minus sign allowed first; anything else is no attribute }
function TryParseMaxAge(const AText: string; out ASeconds: Integer): Boolean;
begin
  ASeconds := 0;
  var Negative := (AText <> '') and (AText[1] = '-');
  var Digits := AText;
  if Negative then
    Digits := Copy(AText, 2, MaxInt);
  if Digits = '' then
    Exit(False);

  var Value: Int64 := 0;
  for var Digit in Digits do
  begin
    if (Digit < '0') or (Digit > '9') then
      Exit(False);
    { stops growing at the highest: a longer life than 68 years makes no difference }
    if Value < High(Integer) then
      Value := Value * 10 + Ord(Digit) - Ord('0');
  end;
  if Value > High(Integer) then
    Value := High(Integer);

  if Negative or (Value = 0) then
    ASeconds := -1
  else
    ASeconds := Integer(Value);
  Result := True;
end;

function SecondsUntil(const AUtc, ANowUtc: TDateTime): Integer;
begin
  var Seconds := (AUtc - ANowUtc) * SecsPerDay;
  if Seconds <= 0 then
    Result := -1
  else if Seconds >= High(Integer) then
    Result := High(Integer)
  else if Seconds < 1 then
    { zero would say "session cookie" }
    Result := 1
  else
    Result := Integer(Round(Seconds));
end;

function TryParseSetCookie(const AText, ADefaultDomain: string; const ANowUtc: TDateTime; out ACookie: TReceivedCookie;
  const ADefaultPath: string): Boolean;
var
  Name, Value: string;
  HasValue: Boolean;
  Seconds: Integer;
  Expires: TDateTime;
begin
  ACookie := Default(TReceivedCookie);
  Result := False;
  var Position := 1;
  if not NextPiece(AText, Position, Name, Value, HasValue) or not HasValue or (Name = '') then
    Exit;

  ACookie.Name := Name;
  ACookie.Value := Value;
  ACookie.Path := ADefaultPath;
  ACookie.Domain := ADefaultDomain;
  ACookie.HostOnly := True;
  Result := True;

  var AgeGiven := False;
  while NextPiece(AText, Position, Name, Value, HasValue) do
    if SameAsciiText(Name, 'Path') then
    begin
      { 5.2.4: what does not begin with a slash means the default }
      if (Value <> '') and (Value[1] = '/') then
        ACookie.Path := Value
      else
        ACookie.Path := ADefaultPath;
    end
    else if SameAsciiText(Name, 'Domain') then
    begin
      { 5.2.3: a dot first is an old way to write the same }
      if (Value <> '') and (Value[1] = '.') then
        Value := Copy(Value, 2, MaxInt);
      if Value <> '' then
      begin
        ACookie.Domain := AsciiLower(Value);
        ACookie.HostOnly := False;
      end;
    end
    else if SameAsciiText(Name, 'Max-Age') then
    begin
      if TryParseMaxAge(Value, Seconds) then
      begin
        ACookie.MaxAge := Seconds;
        AgeGiven := True;
      end;
    end
    else if SameAsciiText(Name, 'Expires') then
    begin
      { Max-Age wins, whichever comes first }
      if not AgeGiven and TryParseHttpDate(Value, ANowUtc, Expires) then
        ACookie.MaxAge := SecondsUntil(Expires, ANowUtc);
    end
    else if SameAsciiText(Name, 'HttpOnly') then
      ACookie.HttpOnly := True
    else if SameAsciiText(Name, 'Secure') then
      ACookie.Secure := True
    else if SameAsciiText(Name, 'SameSite') then
      for var Mode := csStrict to csNone do
        if SameAsciiText(Value, SameSiteNames[Mode]) then
          ACookie.SameSite := Mode;
end;

function BuildSetCookie(const ACookie: TReplyCookie): string;
begin
  Result := Cleaned(ACookie.Name) + '=' + EncodeUrlText(ACookie.Value);
  if ACookie.MaxAge <> 0 then
    Result := Result + '; Max-Age=' + IntToStr(ACookie.MaxAge);
  if ACookie.Path <> '' then
    Result := Result + '; Path=' + Cleaned(ACookie.Path);
  if ACookie.Domain <> '' then
    Result := Result + '; Domain=' + Cleaned(ACookie.Domain);
  if ACookie.HttpOnly then
    Result := Result + '; HttpOnly';
  if ACookie.Secure then
    Result := Result + '; Secure';
  if ACookie.SameSite <> csUnset then
    Result := Result + '; SameSite=' + SameSiteNames[ACookie.SameSite];
end;

function CookiePathMatches(const ARequestPath, ACookiePath: string): Boolean;
begin
  if ARequestPath = ACookiePath then
    Exit(True);
  if (ACookiePath = '') or (Copy(ARequestPath, 1, Length(ACookiePath)) <> ACookiePath) then
    Exit(False);
  { "/app" covers "/app/x" and not "/apple" }
  Result := (ACookiePath[Length(ACookiePath)] = '/') or (ARequestPath[Length(ACookiePath) + 1] = '/');
end;

function CookieDomainMatches(const AHost, ACookieDomain: string): Boolean;
var
  Address: TNetAddress;
begin
  if SameAsciiText(AHost, ACookieDomain) then
    Exit(True);

  var Before := Length(AHost) - Length(ACookieDomain);
  Result := (ACookieDomain <> '') and (Before > 0) and (AHost[Before] = '.')
    and SameAsciiText(Copy(AHost, Before + 1, MaxInt), ACookieDomain)
    { an address has no parent domain: 1.2.3.4 is not under 3.4 }
    and not TNetAddress.TryParse(AHost, 0, Address);
end;

function DefaultCookiePath(const ARequestPath: string): string;
begin
  var Last := Length(ARequestPath);
  while (Last > 0) and (ARequestPath[Last] <> '/') do
    Dec(Last);
  if (Last <= 1) or (ARequestPath[1] <> '/') then
    Result := '/'
  else
    Result := Copy(ARequestPath, 1, Last - 1);
end;

end.
