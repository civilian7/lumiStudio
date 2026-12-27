unit ConfPureTests;

{ Conformance of the pure functions: URL coding and splitting, path normalization, query strings, header blocks,
  cookies, HTTP dates, media types, status texts, multipart/form-data. Nothing here opens a socket.
  Each case states an input and what must come out - docs\design\net-rewrite\10-pure-functions.md. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.DateUtils,
  fpcunit,
  testregistry,
  TestChk,
  ConfRawSocket,
  ConfAdapter;
{$ENDREGION}

type
  TConfUrlTests = class(TTestCase)
  published
    procedure Encode_KeepsUnreservedOnly;
    procedure Encode_NonAsciiAsUtf8;
    procedure Decode_PercentAndPlus;
    procedure Decode_BadPercentStaysLiteral;
    procedure Decode_InvalidUtf8BecomesReplacement;
    procedure Decode_RawNonAsciiIsKept;
    procedure Split_SchemeHostPortPath;
    procedure Split_Defaults;
    procedure Split_Ipv6Literal;
    procedure Split_BadPortFails;
    procedure Normalize_RemovesDotSegments;
    procedure Normalize_RejectsEscapes;
    procedure SafeRelativePath_RejectsDeviceNamesAndDots;
  end;

  TConfQueryTests = class(TTestCase)
  published
    procedure Parse_PairsInOrder;
    procedure Parse_FirstEqualsSplits;
    procedure Parse_EmptyPiecesAreSkipped;
    procedure Parse_DuplicatesAreKept;
    procedure Build_EncodesNamesAndValues;
  end;

  TConfHeaderTests = class(TTestCase)
  published
    procedure Parse_NamesValuesAndWhitespace;
    procedure Parse_DuplicatesAreKeptFirstWins;
    procedure Parse_ValueMayStartWithColon;
    procedure Parse_LineWithoutColonIsDropped;
    procedure Parse_FoldedLineJoinsWithOneSpace;
    procedure Parse_BareLfEndsAValue;
    procedure Build_StripsCrLf;
    procedure ContentLength_DigitsOnly;
    procedure ChunkSizeLine_HexAndExtension;
  end;

  TConfCookieTests = class(TTestCase)
  published
    procedure RequestCookies_Parse;
    procedure SetCookie_ParseAttributes;
    procedure SetCookie_MaxAgeWinsOverExpires;
    procedure SetCookie_ValueIsNotDecoded;
    procedure SetCookie_Build;
    procedure SetCookie_BuildStripsCrLf;
  end;

  TConfDateMimeStatusTests = class(TTestCase)
  published
    procedure Date_Format;
    procedure Date_ParseThreeForms;
    procedure Date_ParseBadIsZero;
    procedure Date_ParseAsctime;
    procedure Mime_ByExtension;
    procedure Status_KnownAndUnknown;
    procedure Html_EscapeAndBack;
  end;

  TConfMultipartTests = class(TTestCase)
  strict private
    function Sample: TBytes;
  published
    procedure Parse_FieldsAndFile;
    procedure Parse_ByteAtATimeIsTheSame;
    procedure Parse_PreambleAndEpilogueAreIgnored;
    procedure Parse_FileNameIsLastSegmentOnly;
    procedure Parse_MissingClosingBoundaryIsIncomplete;
    procedure Parse_PartWithoutDispositionFails;
    procedure Parse_BadBoundaryFails;
    procedure Parse_PartialBoundaryInDataIsData;
    procedure Build_RoundTrips;
  end;

implementation

function Text(const ABytes: TBytes): string;
begin
  Result := Latin1Text(ABytes);
end;

{ TConfUrlTests }

procedure TConfUrlTests.Encode_KeepsUnreservedOnly;
begin
  Chk.AreEqual('AZaz09-_.~', ConfUrlEncode('AZaz09-_.~'), 'unreserved');
  Chk.AreEqual('a%20b%2Bc%26d%3De%2Ff%3Fg%23h%25', ConfUrlEncode('a b+c&d=e/f?g#h%'), 'reserved, upper hex');
  Chk.AreEqual('', ConfUrlEncode(''), 'empty');
end;

procedure TConfUrlTests.Encode_NonAsciiAsUtf8;
begin
  Chk.AreEqual('%ED%95%9C', ConfUrlEncode(#$D55C), 'U+D55C');
  Chk.AreEqual('%F0%9F%98%80', ConfUrlEncode(#$D83D#$DE00), 'a surrogate pair is one code point');
end;

procedure TConfUrlTests.Decode_PercentAndPlus;
begin
  Chk.AreEqual('a b c', ConfUrlDecode('a+b%20c', True), 'plus is a space in a form');
  Chk.AreEqual('a+b c', ConfUrlDecode('a+b%20c', False), 'plus is a plus in a path');
  Chk.AreEqual(#$D55C, ConfUrlDecode('%ED%95%9C', True), 'UTF-8');
  Chk.AreEqual(#$D55C, ConfUrlDecode('%ed%95%9c', True), 'lower hex');
  Chk.AreEqual('A', ConfUrlDecode('%41', True), 'a percent triplet at the very end');
end;

procedure TConfUrlTests.Decode_BadPercentStaysLiteral;
begin
  Chk.AreEqual('a%zzb', ConfUrlDecode('a%zzb', True), 'not hex');
  Chk.AreEqual('a%4', ConfUrlDecode('a%4', True), 'cut short');
  Chk.AreEqual('100%', ConfUrlDecode('100%', True), 'alone at the end');
end;

procedure TConfUrlTests.Decode_InvalidUtf8BecomesReplacement;
begin
  Chk.AreEqual('a' + #$FFFD + 'b', ConfUrlDecode('a%FFb', True), 'a byte that is never UTF-8');
  Chk.AreEqual(#$FFFD + 'A', ConfUrlDecode('%E4%41', True), 'a sequence cut by an ASCII byte: the byte is kept');
  Chk.AreEqual(#$FFFD, ConfUrlDecode('%ED%95', True), 'a sequence cut by the end');
end;

procedure TConfUrlTests.Decode_RawNonAsciiIsKept;
begin
  Chk.AreEqual(#$D55C + ' ' + #$AE00, ConfUrlDecode(#$D55C + '+' + #$AE00, True), 'raw non-ASCII letters pass');
end;

procedure TConfUrlTests.Split_SchemeHostPortPath;
var
  Scheme, Host, Target: string;
  Port: Integer;
begin
  Chk.IsTrue(ConfSplitUrl('https://www.test.com:8443/a/b?x=1&y=2', Scheme, Host, Port, Target), 'ok');
  Chk.AreEqual('https', Scheme, 'scheme');
  Chk.AreEqual('www.test.com', Host, 'host');
  Chk.AreEqual(8443, Port, 'port');
  Chk.AreEqual('/a/b?x=1&y=2', Target, 'path and query');

  Chk.IsTrue(ConfSplitUrl('http://h/p?u=http://x:9/y', Scheme, Host, Port, Target), 'a colon in the query');
  Chk.AreEqual('h', Host, 'host');
  Chk.AreEqual(80, Port, 'a colon after the path is not a port');
end;

procedure TConfUrlTests.Split_Defaults;
var
  Scheme, Host, Target: string;
  Port: Integer;
begin
  Chk.IsTrue(ConfSplitUrl('www.test.com', Scheme, Host, Port, Target), 'a bare host');
  Chk.AreEqual('http', Scheme, 'http when there is no scheme');
  Chk.AreEqual(80, Port, 'port 80');
  Chk.AreEqual('/', Target, 'path /');

  ConfSplitUrl('https://h', Scheme, Host, Port, Target);
  Chk.AreEqual(443, Port, 'https');
  ConfSplitUrl('wss://h/chat', Scheme, Host, Port, Target);
  Chk.AreEqual(443, Port, 'wss');
  ConfSplitUrl('ws://h/chat', Scheme, Host, Port, Target);
  Chk.AreEqual(80, Port, 'ws');

  Chk.IsTrue(ConfSplitUrl('http://h?x=1', Scheme, Host, Port, Target), 'a query without a path');
  Chk.AreEqual('h', Host, 'host stops at ?');
  Chk.AreEqual('/?x=1', Target, 'the path is /');

  Chk.IsFalse(ConfSplitUrl('http:///p', Scheme, Host, Port, Target), 'no host');
end;

procedure TConfUrlTests.Split_Ipv6Literal;
var
  Scheme, Host, Target: string;
  Port: Integer;
begin
  Chk.IsTrue(ConfSplitUrl('http://[aabb::20:80:5:2]:8080/abc', Scheme, Host, Port, Target), 'ok');
  Chk.AreEqual('[aabb::20:80:5:2]', Host, 'the brackets stay');
  Chk.AreEqual(8080, Port, 'port');
  Chk.AreEqual('/abc', Target, 'path');

  ConfSplitUrl('[::1]', Scheme, Host, Port, Target);
  Chk.AreEqual('[::1]', Host, 'bare literal');
  Chk.AreEqual(80, Port, 'default port');
end;

procedure TConfUrlTests.Split_BadPortFails;
var
  Scheme, Host, Target: string;
  Port: Integer;
begin
  Chk.IsFalse(ConfSplitUrl('http://h:abc/p', Scheme, Host, Port, Target), 'letters');
  Chk.IsFalse(ConfSplitUrl('http://h:/p', Scheme, Host, Port, Target), 'empty');
  Chk.IsFalse(ConfSplitUrl('http://h:0/p', Scheme, Host, Port, Target), 'zero');
  Chk.IsFalse(ConfSplitUrl('http://h:65536/p', Scheme, Host, Port, Target), 'above 65535');
  Chk.IsTrue(ConfSplitUrl('http://h:65535/p', Scheme, Host, Port, Target), '65535');
  Chk.AreEqual(65535, Port, 'the highest port');
end;

procedure TConfUrlTests.Normalize_RemovesDotSegments;
var
  Normal: string;
begin
  Chk.IsTrue(ConfNormalizePath('/a/b/c', Normal), 'plain');
  Chk.AreEqual('/a/b/c', Normal, 'as it was');
  Chk.IsTrue(ConfNormalizePath('/a/./b/../c', Normal), 'dots');
  Chk.AreEqual('/a/c', Normal, 'removed');
  Chk.IsTrue(ConfNormalizePath('//a///b', Normal), 'empty segments');
  Chk.AreEqual('/a/b', Normal, 'collapsed');
  Chk.IsTrue(ConfNormalizePath('/a/b/', Normal), 'a slash at the end');
  Chk.AreEqual('/a/b/', Normal, 'kept');
  Chk.IsTrue(ConfNormalizePath('/a/b/..', Normal), 'dot-dot at the end');
  Chk.AreEqual('/a/', Normal, 'leaves the folder');
  Chk.IsTrue(ConfNormalizePath('/', Normal), 'root');
  Chk.AreEqual('/', Normal, 'root');
  Chk.IsTrue(ConfNormalizePath('/..a/.b', Normal), 'names that begin with dots');
  Chk.AreEqual('/..a/.b', Normal, 'are names');
  Chk.IsTrue(ConfNormalizePath('*', Normal), 'not a path that begins with /');
  Chk.AreEqual('*', Normal, 'passes as it is');
end;

procedure TConfUrlTests.Normalize_RejectsEscapes;
var
  Normal: string;
begin
  Chk.IsFalse(ConfNormalizePath('/../a', Normal), 'above the root');
  Chk.IsFalse(ConfNormalizePath('/a/../../b', Normal), 'above the root later');
  Chk.IsFalse(ConfNormalizePath('/a\b', Normal), 'a backslash');
  Chk.IsFalse(ConfNormalizePath('/a'#0'b', Normal), 'a NUL');
end;

procedure TConfUrlTests.SafeRelativePath_RejectsDeviceNamesAndDots;
begin
  Chk.IsTrue(ConfIsSafeRelativeFilePath('css/site.css'), 'plain');
  Chk.IsTrue(ConfIsSafeRelativeFilePath('a/b.c.d'), 'dots inside a name');
  Chk.IsFalse(ConfIsSafeRelativeFilePath('a/../b'), 'dot-dot');
  Chk.IsFalse(ConfIsSafeRelativeFilePath('a/./b'), 'dot');
  Chk.IsFalse(ConfIsSafeRelativeFilePath('a/con'), 'a device');
  Chk.IsFalse(ConfIsSafeRelativeFilePath('a/NUL.txt'), 'a device with an extension');
  Chk.IsFalse(ConfIsSafeRelativeFilePath('a/b.'), 'a dot at the end');
  Chk.IsFalse(ConfIsSafeRelativeFilePath('a/b '), 'a space at the end');
  Chk.IsFalse(ConfIsSafeRelativeFilePath('a/b:stream'), 'a colon');
  Chk.IsFalse(ConfIsSafeRelativeFilePath('PROGRA~1/x'), 'a short name');
end;

{ TConfQueryTests }

procedure TConfQueryTests.Parse_PairsInOrder;
begin
  var Items := ConfParseQuery('b=2&a=1&c=%ED%95%9C+x');
  Chk.AreEqual(3, Length(Items), 'count');
  Chk.AreEqual('b', Items[0].Name, 'order is kept');
  Chk.AreEqual('2', Items[0].Value, 'value');
  Chk.AreEqual('a', Items[1].Name, 'second');
  Chk.AreEqual(#$D55C + ' x', Items[2].Value, 'decoded, plus is a space');
end;

procedure TConfQueryTests.Parse_FirstEqualsSplits;
begin
  var Items := ConfParseQuery('a==b&c=d=e&f&g=');
  Chk.AreEqual(4, Length(Items), 'count');
  Chk.AreEqual('=b', Items[0].Value, 'the value begins with =');
  Chk.AreEqual('d=e', Items[1].Value, 'a = inside the value');
  Chk.AreEqual('f', Items[2].Name, 'a name alone');
  Chk.AreEqual('', Items[2].Value, 'has an empty value');
  Chk.AreEqual('', Items[3].Value, 'an empty value');
end;

procedure TConfQueryTests.Parse_EmptyPiecesAreSkipped;
begin
  Chk.AreEqual(2, Length(ConfParseQuery('&&a=1&&&b=2&')), 'empty pieces');
  Chk.AreEqual(0, Length(ConfParseQuery('')), 'empty text');
  Chk.AreEqual(0, Length(ConfParseQuery('&&&')), 'only separators');
  var Items := ConfParseQuery('=v');
  Chk.AreEqual(1, Length(Items), 'an empty name with a value is an item');
  Chk.AreEqual('', Items[0].Name, 'the empty name');
  Chk.AreEqual('v', Items[0].Value, 'its value');
end;

procedure TConfQueryTests.Parse_DuplicatesAreKept;
begin
  var Items := ConfParseQuery('a=1&A=2&a=3');
  Chk.AreEqual(3, Length(Items), 'all three');
  Chk.AreEqual('1', PairValue(Items, 'a'), 'the first is found by name, case is ignored');
end;

procedure TConfQueryTests.Build_EncodesNamesAndValues;
begin
  Chk.AreEqual('a=1&b%26c=d%3De&e=%ED%95%9C', ConfBuildQuery(Pairs(['a', '1', 'b&c', 'd=e', 'e', #$D55C])), 'encoded');
  Chk.AreEqual('k=a%20b', ConfBuildQuery(Pairs(['k', 'a b'])), 'a space is %20');
  Chk.AreEqual('', ConfBuildQuery(nil), 'nothing');
end;

{ TConfHeaderTests }

procedure TConfHeaderTests.Parse_NamesValuesAndWhitespace;
begin
  var Items := ConfParseHeaderBlock('Host: example.com'#13#10'X-A:no-space'#13#10'X-B: '#9' padded '#9' '#13#10#13#10);
  Chk.AreEqual(3, Length(Items), 'count');
  Chk.AreEqual('Host', Items[0].Name, 'the name as written');
  Chk.AreEqual('example.com', Items[0].Value, 'value');
  Chk.AreEqual('no-space', Items[1].Value, 'no space after the colon');
  Chk.AreEqual('padded', Items[2].Value, 'spaces and tabs around a value are not the value');
  Chk.AreEqual('example.com', PairValue(Items, 'hOST'), 'found whatever the case');
end;

procedure TConfHeaderTests.Parse_DuplicatesAreKeptFirstWins;
begin
  var Items := ConfParseHeaderBlock('Set-Cookie: a=1'#13#10'Set-Cookie: b=2'#13#10);
  Chk.AreEqual(2, Length(Items), 'both');
  Chk.AreEqual('a=1', PairValue(Items, 'Set-Cookie'), 'by name: the first');
end;

procedure TConfHeaderTests.Parse_ValueMayStartWithColon;
begin
  var Items := ConfParseHeaderBlock('X: :a:b'#13#10);
  Chk.AreEqual(':a:b', Items[0].Value, 'only the first colon separates');
end;

procedure TConfHeaderTests.Parse_LineWithoutColonIsDropped;
begin
  var Items := ConfParseHeaderBlock('A: 1'#13#10'garbage line'#13#10'B: 2'#13#10);
  Chk.AreEqual(2, Length(Items), 'the line is not a header');
  Chk.AreEqual('B', Items[1].Name, 'what follows is read');
end;

procedure TConfHeaderTests.Parse_FoldedLineJoinsWithOneSpace;
begin
  var Items := ConfParseHeaderBlock('X: one'#13#10'  two'#13#10#9'three'#13#10'Y: z'#13#10);
  Chk.AreEqual(2, Length(Items), 'the folded lines belong to X');
  Chk.AreEqual('one two three', Items[0].Value, 'joined with one space each');
end;

procedure TConfHeaderTests.Parse_BareLfEndsAValue;
begin
  var Items := ConfParseHeaderBlock('X: a'#10'Content-Length: 5'#13#10);
  Chk.AreEqual(2, Length(Items), 'a header after a bare LF is seen');
  Chk.AreEqual('a', Items[0].Value, 'the value stops at the LF');
  Chk.AreEqual('5', PairValue(Items, 'Content-Length'), 'not hidden in the value before it');
end;

procedure TConfHeaderTests.Build_StripsCrLf;
begin
  Chk.AreEqual('A: 1'#13#10'B: 2'#13#10#13#10, ConfBuildHeaderBlock(Pairs(['A', '1', 'B', '2'])), 'lines and the empty line');
  Chk.AreEqual('A: 1X: evil'#13#10#13#10, ConfBuildHeaderBlock(Pairs(['A', '1'#13#10'X: evil'])),
    'CR and LF are taken out of a value');
  Chk.AreEqual(#13#10, ConfBuildHeaderBlock(nil), 'no headers: the empty line alone');
end;

procedure TConfHeaderTests.ContentLength_DigitsOnly;
var
  Value: Int64;
begin
  Chk.IsTrue(ConfParseContentLength('0', Value), 'zero');
  Chk.IsTrue(ConfParseContentLength('9223372036854775807', Value), 'the highest');
  Chk.AreEqual(High(Int64), Value, 'value');
  Chk.IsFalse(ConfParseContentLength('9223372036854775808', Value), 'one more overflows');
  Chk.IsFalse(ConfParseContentLength('', Value), 'empty');
  Chk.IsFalse(ConfParseContentLength('+5', Value), 'a sign');
  Chk.IsFalse(ConfParseContentLength('-1', Value), 'negative');
  Chk.IsFalse(ConfParseContentLength('0x10', Value), 'hex');
  Chk.IsFalse(ConfParseContentLength('$10', Value), 'Pascal hex');
  Chk.IsFalse(ConfParseContentLength('5 ', Value), 'a space');
  Chk.IsFalse(ConfParseContentLength('10, 10', Value), 'a list');
end;

procedure TConfHeaderTests.ChunkSizeLine_HexAndExtension;
var
  Size: Integer;
begin
  Chk.IsTrue(ConfParseChunkSizeLine('1A', Size), 'hex');
  Chk.AreEqual(26, Size, 'value');
  Chk.IsTrue(ConfParseChunkSizeLine('ff;name=value', Size), 'an extension');
  Chk.AreEqual(255, Size, 'value');
  Chk.IsTrue(ConfParseChunkSizeLine('0', Size), 'the last chunk');
  Chk.IsTrue(ConfParseChunkSizeLine('5 ;x', Size), 'whitespace before the extension');
  Chk.IsTrue(ConfParseChunkSizeLine('7FFFFFFF', Size), 'the highest');
  Chk.IsFalse(ConfParseChunkSizeLine('80000000', Size), 'one more overflows');
  Chk.IsFalse(ConfParseChunkSizeLine('', Size), 'empty');
  Chk.IsFalse(ConfParseChunkSizeLine(' 5', Size), 'a space first');
  Chk.IsFalse(ConfParseChunkSizeLine('0x5', Size), '0x');
  Chk.IsFalse(ConfParseChunkSizeLine('-5', Size), 'a sign');
  Chk.IsFalse(ConfParseChunkSizeLine('5 x', Size), 'something that is not an extension');
  Chk.IsFalse(ConfParseChunkSizeLine('5;a'#1'b', Size), 'a control character in the extension');
end;

{ TConfCookieTests }

procedure TConfCookieTests.RequestCookies_Parse;
begin
  var Items := ConfParseCookieHeader('a=1; b=x=y;c=%ED%95%9C;  d');
  Chk.AreEqual(4, Length(Items), 'count');
  Chk.AreEqual('1', PairValue(Items, 'a'), 'a');
  Chk.AreEqual('x=y', PairValue(Items, 'b'), 'a value may hold =');
  Chk.AreEqual(#$D55C, PairValue(Items, 'c'), 'the value is percent-decoded');
  Chk.AreEqual('d', Items[3].Name, 'a name alone');
  Chk.AreEqual(0, Length(ConfParseCookieHeader('; ;')), 'only separators');
end;

procedure TConfCookieTests.SetCookie_ParseAttributes;
begin
  var Cookie := ConfParseSetCookie('sid=abc; Path=/app; Domain=example.com; Max-Age=60; HttpOnly; Secure', 'host.test');
  Chk.AreEqual('sid', Cookie.Name, 'name');
  Chk.AreEqual('abc', Cookie.Value, 'value');
  Chk.AreEqual(if kbCookiePathGetsSlash in ConfKnownBugs then '/app/' else '/app', Cookie.Path, 'the path as written');
  Chk.AreEqual('example.com', Cookie.Domain, 'domain');
  Chk.AreEqual(60, Cookie.MaxAge, 'max-age');
  Chk.IsTrue(Cookie.HttpOnly, 'HttpOnly');
  Chk.IsTrue(Cookie.Secure, 'Secure');

  Cookie := ConfParseSetCookie('k=v', 'host.test');
  Chk.AreEqual('/', Cookie.Path, 'the default path');
  Chk.AreEqual('host.test', Cookie.Domain, 'the default domain is the one given');
  if not (kbSetCookieDefaultsUnset in ConfKnownBugs) then
  begin
    Chk.AreEqual(0, Cookie.MaxAge, 'a session cookie');
    Chk.IsFalse(Cookie.HttpOnly, 'not HttpOnly');
    Chk.IsFalse(Cookie.Secure, 'not Secure');
  end;

  Cookie := ConfParseSetCookie('k=v; max-age=0', '');
  Chk.AreEqual(-1, Cookie.MaxAge, 'Max-Age of zero or less means delete now');
  Cookie := ConfParseSetCookie('novalue', '');
  if not (kbSetCookieDefaultsUnset in ConfKnownBugs) then
    Chk.AreEqual('', Cookie.Name, 'no = in the first piece: nothing is read');
end;

procedure TConfCookieTests.SetCookie_MaxAgeWinsOverExpires;
begin
  var Cookie := ConfParseSetCookie('k=v; Expires=Wed, 21 Oct 2015 07:28:00 GMT', '');
  Chk.AreEqual(-1, Cookie.MaxAge, 'an Expires in the past means delete now');
  Cookie := ConfParseSetCookie('k=v; Expires=Wed, 21 Oct 2015 07:28:00 GMT; Max-Age=100', '');
  Chk.AreEqual(100, Cookie.MaxAge, 'Max-Age after Expires');
  Cookie := ConfParseSetCookie('k=v; Max-Age=100; Expires=Wed, 21 Oct 2015 07:28:00 GMT', '');
  Chk.AreEqual(100, Cookie.MaxAge, 'Max-Age before Expires');
end;

procedure TConfCookieTests.SetCookie_ValueIsNotDecoded;
begin
  var Cookie := ConfParseSetCookie('k=a%2Bb+c', '');
  Chk.AreEqual('a%2Bb+c', Cookie.Value, 'a received value is kept as it came');
end;

procedure TConfCookieTests.SetCookie_Build;
var
  Cookie: TConfSetCookie;
begin
  Cookie := Default(TConfSetCookie);
  Cookie.Name := 'sid';
  Cookie.Value := 'a b';
  Chk.AreEqual('sid=a%20b', ConfBuildSetCookie(Cookie), 'the value is percent-encoded; no attributes');

  Cookie.MaxAge := 3600;
  Cookie.Path := '/';
  Cookie.Domain := 'example.com';
  Cookie.HttpOnly := True;
  Cookie.Secure := True;
  Cookie.SameSite := 'Lax';
  Chk.AreEqual('sid=a%20b; Max-Age=3600; Path=/; Domain=example.com; HttpOnly; Secure; SameSite=Lax',
    ConfBuildSetCookie(Cookie), 'attributes in this order');

  Cookie := Default(TConfSetCookie);
  Cookie.Name := 'sid';
  Cookie.MaxAge := -1;
  Chk.AreEqual('sid=; Max-Age=-1', ConfBuildSetCookie(Cookie), 'a negative Max-Age is written (delete)');
end;

procedure TConfCookieTests.SetCookie_BuildStripsCrLf;
var
  Cookie: TConfSetCookie;
begin
  Cookie := Default(TConfSetCookie);
  Cookie.Name := 'a'#13#10'b';
  Cookie.Value := 'v';
  Cookie.Path := '/x'#13#10'Set-Cookie: evil=1';
  Chk.AreEqual('ab=v; Path=/xSet-Cookie: evil=1', ConfBuildSetCookie(Cookie), 'no CR or LF comes out');
end;

{ TConfDateMimeStatusTests }

procedure TConfDateMimeStatusTests.Date_Format;
begin
  Chk.AreEqual('Sun, 06 Nov 1994 08:49:37 GMT', ConfHttpDate(EncodeDateTime(1994, 11, 6, 8, 49, 37, 0)), 'IMF-fixdate');
  Chk.AreEqual('Thu, 01 Jan 2026 00:00:00 GMT', ConfHttpDate(EncodeDateTime(2026, 1, 1, 0, 0, 0, 0)), 'padded');
end;

procedure TConfDateMimeStatusTests.Date_ParseThreeForms;
begin
  var Expected := EncodeDateTime(1994, 11, 6, 8, 49, 37, 0);
  Chk.AreEqual(Expected, ConfParseHttpDate('Sun, 06 Nov 1994 08:49:37 GMT'), 0.000001, 'IMF-fixdate');
  { RFC 9110 5.6.7: a two-digit year more than 50 years ahead is one of the last century }
  if kbTwoDigitYearIs20xx in ConfKnownBugs then
    Expected := EncodeDateTime(2094, 11, 6, 8, 49, 37, 0);
  Chk.AreEqual(if kbFullDayNameNotRead in ConfKnownBugs then 0.0 else Expected, ConfParseHttpDate('Sunday, 06-Nov-94 08:49:37 GMT'), 0.000001, 'RFC 850: the full name of the day');
  Chk.AreEqual(Expected, ConfParseHttpDate('Sun, 06-Nov-94 08:49:37 GMT'), 0.000001, 'the short name with dashes (cookies)');
  Chk.AreEqual(EncodeDateTime(2024, 7, 30, 10, 10, 35, 0), ConfParseHttpDate('Tue, 30 Jul 24 10:10:35 GMT'), 0.000001,
    'a two-digit year with spaces');
end;

procedure TConfDateMimeStatusTests.Date_ParseBadIsZero;
begin
  Chk.AreEqual(0.0, ConfParseHttpDate(''), 0.0, 'empty');
  Chk.AreEqual(0.0, ConfParseHttpDate('yesterday'), 0.0, 'not a date');
  Chk.AreEqual(0.0, ConfParseHttpDate('Sun, 32 Nov 1994 08:49:37 GMT'), 0.0, 'day 32');
  Chk.AreEqual(0.0, ConfParseHttpDate('Sun, 06 Xxx 1994 08:49:37 GMT'), 0.0, 'no such month');
end;

procedure TConfDateMimeStatusTests.Date_ParseAsctime;
begin
  if kbAsctimeNotRead in ConfKnownBugs then
  begin
    Chk.AreEqual(0.0, ConfParseHttpDate('Sun Nov  6 08:49:37 1994'), 0.0, 'not read');
    Exit;
  end;
  Chk.AreEqual(EncodeDateTime(1994, 11, 6, 8, 49, 37, 0), ConfParseHttpDate('Sun Nov  6 08:49:37 1994'), 0.000001, 'one digit');
  Chk.AreEqual(EncodeDateTime(1994, 11, 16, 8, 49, 37, 0), ConfParseHttpDate('Wed Nov 16 08:49:37 1994'), 0.000001, 'two digits');
end;

procedure TConfDateMimeStatusTests.Mime_ByExtension;
begin
  Chk.AreEqual('text/html', ConfMimeOfFile('index.html'), 'html');
  Chk.AreEqual('text/css', ConfMimeOfFile('C:\site\a.CSS'), 'the case of the extension does not matter');
  Chk.AreEqual('application/json', ConfMimeOfFile('a.json'), 'json');
  Chk.AreEqual('image/png', ConfMimeOfFile('a.b.png'), 'the last extension');
  Chk.AreEqual('application/octet-stream', ConfMimeOfFile('a.unknownext'), 'unknown');
  Chk.AreEqual('application/octet-stream', ConfMimeOfFile('noext'), 'none');
end;

procedure TConfDateMimeStatusTests.Status_KnownAndUnknown;
begin
  Chk.AreEqual('OK', ConfStatusText(200), '200');
  Chk.AreEqual('Not Found', ConfStatusText(404), '404');
  Chk.AreEqual('Internal Server Error', ConfStatusText(500), '500');
  Chk.AreEqual('Switching Protocols', ConfStatusText(101), '101');
  Chk.AreEqual('799', ConfStatusText(799), 'an unknown code is its number');
end;

procedure TConfDateMimeStatusTests.Html_EscapeAndBack;
begin
  Chk.AreEqual('&lt;a href=&quot;x&quot;&gt;T&amp;C&lt;/a&gt;', ConfHtmlEscape('<a href="x">T&C</a>'), 'the four characters');
  Chk.AreEqual('it''s', ConfHtmlEscape('it''s'), 'an apostrophe is left');
  Chk.AreEqual('<a href="x">T&C</a>', ConfHtmlUnescape('&lt;a href=&quot;x&quot;&gt;T&amp;C&lt;/a&gt;'), 'back');
end;

{ TConfMultipartTests }

const
  Boundary = 'XbOuNdArY42';

function TConfMultipartTests.Sample: TBytes;
begin
  Result := Latin1Bytes(
    '--' + Boundary + #13#10
    + 'Content-Disposition: form-data; name="title"'#13#10#13#10
    + 'hello world'#13#10
    + '--' + Boundary + #13#10
    + 'Content-Disposition: form-data; name="doc"; filename="a.bin"'#13#10
    + 'Content-Type: application/octet-stream'#13#10#13#10
    + #0#1#2#13#10#255'--not-the-boundary'#13#10
    + '--' + Boundary + #13#10
    + 'Content-Disposition: form-data; name="empty"'#13#10#13#10
    + #13#10
    + '--' + Boundary + '--'#13#10);
end;

procedure TConfMultipartTests.Parse_FieldsAndFile;
var
  Parts: TArray<TConfPart>;
begin
  Chk.IsTrue(ConfParseMultipart(Boundary, Sample, 0, Parts) = cmComplete, 'complete');
  Chk.AreEqual(3, Length(Parts), 'three parts');
  if kbMultipartNamesNotRead in ConfKnownBugs then
  begin
    Chk.AreEqual('', Parts[0].Name, 'known bug: the name is not read');
    Chk.AreEqual('hello world', Text(Parts[0].Data), 'a text field');
    Chk.AreEqual('application/octet-stream', Parts[1].ContentType, 'its type');
    Chk.AreEqual(#0#1#2#13#10#255'--not-the-boundary', Text(Parts[1].Data), 'binary data, byte for byte');
    Chk.AreEqual(0, Length(Parts[2].Data), 'has no data');
    Exit;
  end;

  Chk.AreEqual('title', Parts[0].Name, 'name');
  Chk.AreEqual('hello world', Text(Parts[0].Data), 'a text field');
  Chk.AreEqual('', Parts[0].FileName, 'no file name');
  Chk.AreEqual('doc', Parts[1].Name, 'the file part');
  Chk.AreEqual('a.bin', Parts[1].FileName, 'its file name');
  Chk.AreEqual('application/octet-stream', Parts[1].ContentType, 'its type');
  Chk.AreEqual(#0#1#2#13#10#255'--not-the-boundary', Text(Parts[1].Data), 'binary data, byte for byte');
  Chk.AreEqual('empty', Parts[2].Name, 'the empty field');
  Chk.AreEqual(0, Length(Parts[2].Data), 'has no data');
end;

procedure TConfMultipartTests.Parse_ByteAtATimeIsTheSame;
var
  Whole, Pieces: TArray<TConfPart>;
begin
  ConfParseMultipart(Boundary, Sample, 0, Whole);
  for var PieceSize in [1, 2, 3, 7, 64] do
  begin
    Chk.IsTrue(ConfParseMultipart(Boundary, Sample, PieceSize, Pieces) = cmComplete,
      Format('complete at %d', [PieceSize]));
    Chk.AreEqual(Length(Whole), Length(Pieces), Format('parts at %d', [PieceSize]));
    for var I := 0 to High(Whole) do
    begin
      Chk.AreEqual(Whole[I].Name, Pieces[I].Name, Format('name %d at %d', [I, PieceSize]));
      Chk.AreEqual(Text(Whole[I].Data), Text(Pieces[I].Data), Format('data %d at %d', [I, PieceSize]));
    end;
  end;
end;

procedure TConfMultipartTests.Parse_PreambleAndEpilogueAreIgnored;
var
  Parts: TArray<TConfPart>;
begin
  var Body := Latin1Bytes(
    'this is a preamble'#13#10
    + '--' + Boundary + #13#10
    + 'Content-Disposition: form-data; name="a"'#13#10#13#10
    + '1'#13#10
    + '--' + Boundary + '--'#13#10
    + 'an epilogue'#13#10);
  Chk.IsTrue(ConfParseMultipart(Boundary, Body, 5, Parts) = cmComplete, 'complete');
  Chk.AreEqual(1, Length(Parts), 'one part');
  Chk.AreEqual('1', Text(Parts[0].Data), 'its data');
end;

procedure TConfMultipartTests.Parse_FileNameIsLastSegmentOnly;
var
  Parts: TArray<TConfPart>;
begin
  var Body := Latin1Bytes(
    '--' + Boundary + #13#10
    + 'Content-Disposition: form-data; name="f"; filename="..\..\dir/evil.txt"'#13#10
    + 'Content-Type: text/plain'#13#10#13#10
    + 'x'#13#10
    + '--' + Boundary + '--'#13#10);
  Chk.IsTrue(ConfParseMultipart(Boundary, Body, 0, Parts) = cmComplete, 'complete');
  if kbMultipartNamesNotRead in ConfKnownBugs then
  begin
    Chk.IsTrue(Parts[0].FileName.EndsWith('.bin'), 'known bug: a made-up name');
    Exit;
  end;

  Chk.AreEqual('evil.txt', Parts[0].FileName, 'folders in a file name are dropped');
end;

procedure TConfMultipartTests.Parse_MissingClosingBoundaryIsIncomplete;
var
  Parts: TArray<TConfPart>;
begin
  var Body := Latin1Bytes(
    '--' + Boundary + #13#10
    + 'Content-Disposition: form-data; name="a"'#13#10#13#10
    + 'cut off here');
  Chk.IsTrue(ConfParseMultipart(Boundary, Body, 0, Parts) = cmIncomplete, 'not complete, not failed');
end;

procedure TConfMultipartTests.Parse_PartWithoutDispositionFails;
var
  Parts: TArray<TConfPart>;
begin
  var Body := Latin1Bytes(
    '--' + Boundary + #13#10
    + 'Content-Type: text/plain'#13#10#13#10
    + 'x'#13#10
    + '--' + Boundary + '--'#13#10);
  Chk.IsTrue(ConfParseMultipart(Boundary, Body, 0, Parts) = cmFailed, 'failed');
end;

procedure TConfMultipartTests.Parse_BadBoundaryFails;
var
  Parts: TArray<TConfPart>;
begin
  Chk.IsTrue(ConfParseMultipart('', Sample, 0, Parts) = cmFailed, 'an empty boundary');
  Chk.IsTrue(ConfParseMultipart('a'#13#10'b', Sample, 0, Parts) = cmFailed, 'CR LF in a boundary');
  Chk.IsTrue(ConfParseMultipart(StringOfChar('b', 71), Sample, 0, Parts) = cmFailed, 'longer than 70');

  { after the boundary only CRLF or -- may come }
  var Body := Latin1Bytes(
    '--' + Boundary + 'X'#13#10
    + 'Content-Disposition: form-data; name="a"'#13#10#13#10
    + '1'#13#10
    + '--' + Boundary + '--'#13#10);
  Chk.IsFalse(ConfParseMultipart(Boundary, Body, 0, Parts) = cmComplete, 'a longer boundary is not ours');
end;

procedure TConfMultipartTests.Parse_PartialBoundaryInDataIsData;
var
  Parts: TArray<TConfPart>;
begin
  var Data := 'a'#13#10'--' + Copy(Boundary, 1, 5) + 'zz'#13#10'-'#13'-'#13#13#10;
  var Body := Latin1Bytes(
    '--' + Boundary + #13#10
    + 'Content-Disposition: form-data; name="a"'#13#10#13#10
    + Data + #13#10
    + '--' + Boundary + '--'#13#10);
  for var PieceSize in [0, 1, 3, 11] do
  begin
    Chk.IsTrue(ConfParseMultipart(Boundary, Body, PieceSize, Parts) = cmComplete, Format('complete at %d', [PieceSize]));
    Chk.AreEqual(Data, Text(Parts[0].Data), Format('a partial boundary is data at %d', [PieceSize]));
  end;
end;

procedure TConfMultipartTests.Build_RoundTrips;
var
  Parts, Back: TArray<TConfPart>;
begin
  SetLength(Parts, 2);
  Parts[0].Name := 'title';
  Parts[0].Data := TEncoding.UTF8.GetBytes('hello ' + #$D55C);
  Parts[1].Name := 'doc';
  Parts[1].FileName := 'a.bin';
  Parts[1].Data := Latin1Bytes(#0#1#2#13#10'--x');

  var Body := ConfBuildMultipart(Boundary, Parts);
  var BodyText := Latin1Text(Body);
  Chk.IsTrue(BodyText.StartsWith('--' + Boundary + #13#10), 'begins with the boundary');
  Chk.IsTrue(BodyText.EndsWith('--' + Boundary + '--'#13#10), 'ends with the closing boundary');
  Chk.Contains(BodyText, 'Content-Disposition: form-data; name="title"', 'the field head');
  Chk.Contains(BodyText, 'filename="a.bin"', 'the file name');

  Chk.IsTrue(ConfParseMultipart(Boundary, Body, 0, Back) = cmComplete, 'what was built is read back');
  Chk.AreEqual(2, Length(Back), 'two parts');
  Chk.AreEqual(Text(Parts[0].Data), Text(Back[0].Data), 'the field');
  if not (kbMultipartNamesNotRead in ConfKnownBugs) then
    Chk.AreEqual('a.bin', Back[1].FileName, 'the file name');
  Chk.AreEqual(Text(Parts[1].Data), Text(Back[1].Data), 'the file data');
end;

initialization
  RegisterTest(TConfUrlTests);
  RegisterTest(TConfQueryTests);
  RegisterTest(TConfHeaderTests);
  RegisterTest(TConfCookieTests);
  RegisterTest(TConfDateMimeStatusTests);
  RegisterTest(TConfMultipartTests);

end.
