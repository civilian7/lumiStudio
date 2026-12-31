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

/// <summary>Puts a request target in the form to send: only bytes not usable in the path and query of RFC 3986 become
/// %XX. Existing %XX are left.</summary>
function EncodeRequestTarget(const ATarget: string): string;
/// <summary>Resolves a reference (Location) found in ABase into an address. The fragment is discarded. False if it is
/// not http or https.</summary>
function TryResolveReference(const ABase: TUrlParts; const AReference: string; out AParts: TUrlParts): Boolean;
/// <summary>Whether scheme, host (case-insensitive) and port are the same.</summary>
function IsSameOrigin(const ALeft, ARight: TUrlParts): Boolean;
/// <summary>Text of the address. The default port is not written.</summary>
function UrlText(const AParts: TUrlParts): string;

/// <summary>Whether it is a status to follow: 301, 302, 303, 307, 308.</summary>
function IsRedirectStatus(AStatusCode: Integer): Boolean;
/// <summary>Method of the next request. If AKeepsBody is False the body is dropped. For 301 and 302 only POST, and for
/// 303 everything except HEAD, becomes GET (RFC 9110 15.4).</summary>
function RedirectMethod(AStatusCode: Integer; const AMethod: string; out AKeepsBody: Boolean): string;
/// <summary>Headers to carry on the next request. For another origin only the Accept group and User-Agent (also
/// Content-Type if there is a body) remain.</summary>
function RedirectHeaders(const AHeaders: THttpHeaders; ASameOrigin, AKeepsBody: Boolean): THttpHeaders;
/// <summary>Whether it is a method for which sending twice is the same as sending once (RFC 9110 9.2.2).</summary>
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
