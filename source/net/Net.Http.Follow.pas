unit Net.Http.Follow;

{ Where a client goes next: the request target as it is sent, a reference against the address it was found at
  (RFC 3986, section 5), and what a redirect does to the method, the body and the headers. Pure functions. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Url,
  Net.Http.Headers;
{$ENDREGION}

/// <summary>요청 대상을 보낼 모양으로: RFC 3986 의 경로·쿼리에 쓸 수 없는 바이트만 %XX 로. 이미 있는 %XX 는 둔다.</summary>
function EncodeRequestTarget(const ATarget: string): string;
/// <summary>ABase 에서 찾은 참조(Location)를 주소로 푼다. 프래그먼트는 버린다. http 와 https 가 아니면 거짓.</summary>
function TryResolveReference(const ABase: TUrlParts; const AReference: string; out AParts: TUrlParts): Boolean;
/// <summary>스킴, 호스트(대소문자 무시), 포트가 같은가.</summary>
function IsSameOrigin(const ALeft, ARight: TUrlParts): Boolean;
/// <summary>주소의 글. 기본 포트는 쓰지 않는다.</summary>
function UrlText(const AParts: TUrlParts): string;

/// <summary>따라가는 상태인가: 301, 302, 303, 307, 308.</summary>
function IsRedirectStatus(AStatusCode: Integer): Boolean;
/// <summary>다음 요청의 메서드. AKeepsBody 가 거짓이면 본문을 버린다. 301·302 는 POST 만, 303 은 HEAD 를 뺀 모두가
/// GET 이 된다(RFC 9110 15.4).</summary>
function RedirectMethod(AStatusCode: Integer; const AMethod: string; out AKeepsBody: Boolean): string;
/// <summary>다음 요청에 실을 헤더. 다른 출처면 Accept 무리와 User-Agent(본문이 있으면 Content-Type 도)만 남는다.</summary>
function RedirectHeaders(const AHeaders: THttpHeaders; ASameOrigin, AKeepsBody: Boolean): THttpHeaders;
/// <summary>두 번 보내도 한 번 보낸 것과 같은 메서드인가(RFC 9110 9.2.2).</summary>
function IsIdempotentMethod(const AMethod: string): Boolean;

implementation

{$REGION 'uses'}
uses
  Net.Text;
{$ENDREGION}

const
  HexDigits = '0123456789ABCDEF';

function IsTargetByte(AValue: Byte): Boolean; inline;
begin
  case AValue of
    { unreserved, sub-delims, ":" "@" "/" "?" }
    Ord('A')..Ord('Z'), Ord('a')..Ord('z'), Ord('0')..Ord('9'), Ord('-'), Ord('.'), Ord('_'), Ord('~'), Ord('!'),
    Ord('$'), Ord('&')..Ord(','), Ord(';'), Ord('='), Ord(':'), Ord('@'), Ord('/'), Ord('?'):
      Result := True;
  else
    Result := False;
  end;
end;

function IsHexLetter(ALetter: Char): Boolean; inline;
begin
  case ALetter of
    '0'..'9', 'A'..'F', 'a'..'f':
      Result := True;
  else
    Result := False;
  end;
end;

function IsEscape(const AText: string; APosition: Integer): Boolean;
begin
  Result := (AText[APosition] = '%') and (APosition + 2 <= Length(AText)) and IsHexLetter(AText[APosition + 1])
    and IsHexLetter(AText[APosition + 2]);
end;

function EncodeRequestTarget(const ATarget: string): string;
var
  Encoded: array[0..3] of Byte;
begin
  var Clean := True;
  for var I := 1 to Length(ATarget) do
    if (Ord(ATarget[I]) > 127) or not (IsTargetByte(Byte(Ord(ATarget[I]))) or IsEscape(ATarget, I)) then
    begin
      Clean := False;
      Break;
    end;
  if Clean then
    Exit(ATarget);

  SetLength(Result, Length(ATarget) * 9);
  var Used := 0;
  var Position := 1;
  while Position <= Length(ATarget) do
  begin
    if IsEscape(ATarget, Position) then
    begin
      Inc(Used);
      Result[Used] := '%';
      Inc(Position);
      Continue;
    end;

    var Count := PutUtf8(NextCodePoint(ATarget, Position), @Encoded[0]);
    for var J := 0 to Count - 1 do
      if IsTargetByte(Encoded[J]) then
      begin
        Inc(Used);
        Result[Used] := Char(Encoded[J]);
      end
      else
      begin
        Result[Used + 1] := '%';
        Result[Used + 2] := HexDigits[(Encoded[J] shr 4) + 1];
        Result[Used + 3] := HexDigits[(Encoded[J] and 15) + 1];
        Inc(Used, 3);
      end;
  end;
  SetLength(Result, Used);
end;

{ RFC 3986 5.2.4. APath begins with a slash. ".." at the root stays at the root }
function WithoutDots(const APath: string): string;
begin
  Result := '';
  var Position := 1;
  while Position <= Length(APath) do
  begin
    var Stop := Position + 1;
    while (Stop <= Length(APath)) and (APath[Stop] <> '/') do
      Inc(Stop);
    var Segment := Copy(APath, Position, Stop - Position);
    var IsLast := Stop > Length(APath);

    if Segment = '/.' then
    begin
      if IsLast then
        Result := Result + '/';
    end
    else if Segment = '/..' then
    begin
      var Cut := Length(Result);
      while (Cut > 0) and (Result[Cut] <> '/') do
        Dec(Cut);
      if Cut > 0 then
        SetLength(Result, Cut - 1);
      if IsLast then
        Result := Result + '/';
    end
    else
      Result := Result + Segment;
    Position := Stop;
  end;
end;

procedure SplitTarget(const ATarget: string; out APath, AQuery: string);
begin
  var Mark := Pos('?', ATarget);
  if Mark = 0 then
  begin
    APath := ATarget;
    AQuery := '';
  end
  else
  begin
    APath := Copy(ATarget, 1, Mark - 1);
    AQuery := Copy(ATarget, Mark, MaxInt);
  end;
end;

{ letters up to a colon that comes before any of "/?" }
function HasScheme(const AText: string): Boolean;
begin
  for var I := 1 to Length(AText) do
    case AText[I] of
      'A'..'Z', 'a'..'z': ;
      '0'..'9', '+', '-', '.':
        if I = 1 then
          Exit(False);
      ':':
        Exit(I > 1);
    else
      Exit(False);
    end;
  Result := False;
end;

function TryResolveReference(const ABase: TUrlParts; const AReference: string; out AParts: TUrlParts): Boolean;
var
  Path, Query, BasePath, BaseQuery: string;
begin
  { ABase may be the variable given for AParts }
  var Base := ABase;
  AParts := Default(TUrlParts);
  Result := False;
  var Reference := TrimBlanks(AReference);
  var Hash := Pos('#', Reference);
  if Hash > 0 then
    SetLength(Reference, Hash - 1);
  if not IsLineSafe(Reference) then
    Exit;

  if HasScheme(Reference) or (Copy(Reference, 1, 2) = '//') then
  begin
    if Copy(Reference, 1, 2) = '//' then
      Reference := Base.Scheme + ':' + Reference;
    if (Pos('://', Reference) <> Pos(':', Reference)) or not TrySplitUrl(Reference, AParts) then
      Exit;
  end
  else
  begin
    AParts := Base;
    if Reference <> '' then
    begin
      SplitTarget(Base.Target, BasePath, BaseQuery);
      if Reference[1] = '/' then
        AParts.Target := Reference
      else if Reference[1] = '?' then
        AParts.Target := BasePath + Reference
      else
      begin
        var Last := Length(BasePath);
        while (Last > 0) and (BasePath[Last] <> '/') do
          Dec(Last);
        AParts.Target := Copy(BasePath, 1, Last) + Reference;
      end;
    end;
  end;

  SplitTarget(AParts.Target, Path, Query);
  AParts.Target := WithoutDots(Path) + Query;
  if (AParts.Target = '') or (AParts.Target[1] <> '/') then
    AParts.Target := '/' + AParts.Target;
  Result := (AParts.Scheme = 'http') or (AParts.Scheme = 'https');
end;

function IsSameOrigin(const ALeft, ARight: TUrlParts): Boolean;
begin
  Result := (ALeft.Port = ARight.Port) and SameAsciiText(ALeft.Scheme, ARight.Scheme)
    and SameAsciiText(ALeft.Host, ARight.Host);
end;

function UrlText(const AParts: TUrlParts): string;
begin
  Result := AParts.Scheme + '://' + AParts.HostHeader + AParts.Target;
end;

function IsRedirectStatus(AStatusCode: Integer): Boolean;
begin
  case AStatusCode of
    301, 302, 303, 307, 308:
      Result := True;
  else
    Result := False;
  end;
end;

function RedirectMethod(AStatusCode: Integer; const AMethod: string; out AKeepsBody: Boolean): string;
begin
  AKeepsBody := not (((AStatusCode = 303) and (AMethod <> 'HEAD'))
    or (((AStatusCode = 301) or (AStatusCode = 302)) and (AMethod = 'POST')));
  Result := if AKeepsBody then AMethod else 'GET';
end;

function RedirectHeaders(const AHeaders: THttpHeaders; ASameOrigin, AKeepsBody: Boolean): THttpHeaders;
begin
  Result.Clear;
  for var I := 0 to AHeaders.Count - 1 do
  begin
    var Field := AHeaders.Items[I];
    var AboutBody := SameAsciiText(Copy(Field.Name, 1, 8), 'Content-');
    var Kept := if ASameOrigin then
      { Host names the origin itself, so within one it stays }
      not AboutBody or AKeepsBody
    else
      SameAsciiText(Field.Name, 'Accept') or SameAsciiText(Copy(Field.Name, 1, 7), 'Accept-')
        or SameAsciiText(Field.Name, 'User-Agent') or (AKeepsBody and SameAsciiText(Field.Name, 'Content-Type'));
    if Kept then
      Result.Add(Field.Name, Field.Value);
  end;
end;

function IsIdempotentMethod(const AMethod: string): Boolean;
begin
  Result := (AMethod = 'GET') or (AMethod = 'HEAD') or (AMethod = 'PUT') or (AMethod = 'DELETE')
    or (AMethod = 'OPTIONS') or (AMethod = 'TRACE');
end;

end.
