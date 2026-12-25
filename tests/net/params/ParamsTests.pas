unit ParamsTests;

{ What the net layer reads out of header values: the name and the file name of a multipart part
  (Content-Disposition), the attributes of a Set-Cookie, and the routes that are matched with a regular
  expression (a method list, a parameter with its own pattern, a static folder). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  System.RegExExt,
  Net.SocketAPI,
  Net.HttpParams,
  Net.HttpClient,
  Net.HttpServer.Base,
  Net.HttpServer,
  TestChk;
{$ENDREGION}

type
  { TRegExExt: a search from a new object finds what is there }
  TRegExExtTests = class(TTestCase)
  published
    procedure Match_FindsTheFirst;
    procedure Match_StartPosition;
    procedure Match_NextAndGroups;
    procedure IsMatch_YesAndNo;
    procedure Matches_All;
    procedure Replace_TextAndEvaluator;
    procedure Split_Pieces;
    procedure Instance_IsUsedAgain;
  end;

  { the name and the file name of a multipart/form-data part }
  TMultipartNameTests = class(TTestCase)
  strict private
    FForm: THttpMultiPartFormData;
    function Parse(const ADisposition: string; AWithType: Boolean): TFormField;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Name_IsRead;
    procedure FieldIsFoundByName;
    procedure FileName_IsRead;
    procedure Quoted_Escapes;
    procedure Unquoted_Values;
    procedure ExtendedFileName_Wins;
    procedure ExtendedFileName_BadIsIgnored;
    procedure ParameterNames_AnyCase;
    procedure Korean_FileName;
    procedure Semicolon_InsideQuotes;
    procedure Name_InsideAnotherValueIsNotTaken;
    procedure FileName_FoldersAreDropped;
    procedure NoFileName_WithTypeGetsOne;
  end;

  { a Set-Cookie without its attributes has their defaults, whatever the memory held }
  TSetCookieTests = class(TTestCase)
  published
    procedure Defaults_AfterDirtyMemory;
    procedure NothingRead_AfterDirtyMemory;
    procedure Attributes_AreRead;
    procedure PlainCookie_IsKeptFromAPlainAnswer;
    procedure SecureCookie_IsNotKeptFromAPlainAnswer;
  end;

  { routes that go through the regular expression }
  TRegExRouteTests = class(TTestCase)
  strict private
    FServer: THttpServer;
    FServerRef: IHttpServer;
    FListener: TSocket;
    FPort: Word;
    FFolder: string;
    function Ask(const AMethod, APath: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Parameter_WithItsOwnPattern;
    procedure Method_List;
    procedure Static_Folder;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  Net.Winsock2;
{$ENDREGION}

const
  Boundary = 'XbX';
  Hangul = #$D55C#$AE00;   { two Korean syllables }

function ScratchFolder(const AName: string): string;
begin
  Result := TPath.Combine(ExtractFilePath(ParamStr(0)), AName);
  ForceDirectories(Result);
end;

{ fills the stack below the caller with $FF, so that what a later call leaves unset there is seen }
function DirtyStack: Integer;
var
  Fill: array[0..8191] of Byte;
begin
  FillChar(Fill, SizeOf(Fill), $FF);
  Result := Fill[0] + Fill[High(Fill)];
end;

{ in a frame of its own, which lies where DirtyStack wrote }
procedure ParseSetCookie(const AData, AHost: string; out AName: string; out AMaxAge: Integer;
  out AHttpOnly, ASecure: Boolean; out ASameSite: TSameSiteMode);
var
  Cookie: TResponseCookie;
begin
  Cookie := TResponseCookie.Create(AData, AHost);
  AName := Cookie.Name;
  AMaxAge := Cookie.MaxAge;
  AHttpOnly := Cookie.HttpOnly;
  ASecure := Cookie.Secure;
  ASameSite := Cookie.SameSite;
end;

procedure StoreSetCookie(AJar: THttpCookieJar; const AData, AHost: string);
var
  Cookie: TResponseCookie;
begin
  Cookie := TResponseCookie.Create(AData, AHost);
  AJar.SetCookie(AHost, '/', False, Cookie);
end;

{ TRegExExtTests }

procedure TRegExExtTests.Match_FindsTheFirst;
begin
  var Found := TRegExExt.Match('one two three', '\bt(\w+)');
  Chk.IsTrue(Found.Success, 'found');
  Chk.AreEqual('two', Found.Value, 'the first one');
  Chk.AreEqual(5, Found.Index, 'where, from 1');
  Chk.AreEqual(3, Found.Length, 'how long');
  Chk.AreEqual(2, Found.Groups.Count, 'the whole and one group');
  Chk.AreEqual('wo', Found.Groups[1].Value, 'the group');

  Found := TRegExExt.Match('one two three', 'four');
  Chk.IsFalse(Found.Success, 'not there');
  Chk.AreEqual('', Found.Value, 'nothing');
end;

procedure TRegExExtTests.Match_StartPosition;
begin
  var Found := TRegExExt.Match('one two three', '\bt(\w+)', 6);
  Chk.IsTrue(Found.Success, 'found after the start');
  Chk.AreEqual('three', Found.Value, 'the one after the start');
  Chk.AreEqual(9, Found.Index, 'where');

  Chk.IsFalse(TRegExExt.Match('ab', 'a', 2).Success, 'nothing after the start');
  Chk.IsTrue(TRegExExt.Match('AB', 'b', [roIgnoreCase]).Success, 'case ignored');
  Chk.IsFalse(TRegExExt.Match('AB', 'b', []).Success, 'case kept');
end;

procedure TRegExExtTests.Match_NextAndGroups;
begin
  var Found := TRegExExt.Match('a=1;b=2', '(?P<key>\w)=(\d)');
  Chk.IsTrue(Found.Success, 'the first');
  Chk.AreEqual('a', Found.Groups['key'].Value, 'a group by its name');
  Chk.AreEqual('1', Found.Groups[2].Value, 'a group by its number');

  Found := Found.NextMatch;
  Chk.IsTrue(Found.Success, 'the second');
  Chk.AreEqual('b=2', Found.Value, 'its text');
  Chk.IsFalse(Found.NextMatch.Success, 'no third');
end;

procedure TRegExExtTests.IsMatch_YesAndNo;
begin
  Chk.IsTrue(TRegExExt.IsMatch('hello', 'l+'), 'there');
  Chk.IsTrue(TRegExExt.IsMatch('HELLO', 'l+'), 'case is ignored when no options are given');
  Chk.IsFalse(TRegExExt.IsMatch('HELLO', 'l+', []), 'case kept');
  Chk.IsFalse(TRegExExt.IsMatch('hello', '^l'), 'not there');
  Chk.IsTrue(TRegExExt.IsMatch('hello', 'l', 4), 'from a start position');
  Chk.IsFalse(TRegExExt.IsMatch('hello', 'l', 5), 'nothing from a later one');
  Chk.IsTrue(TRegExExt.IsMatch('', '^$'), 'empty text, empty match');
end;

procedure TRegExExtTests.Matches_All;
begin
  var Found := TRegExExt.Matches('a1b22c333', '\d+');
  Chk.AreEqual(3, Found.Count, 'three numbers');
  Chk.AreEqual('1', Found[0].Value, 'first');
  Chk.AreEqual('22', Found[1].Value, 'second');
  Chk.AreEqual('333', Found[2].Value, 'third');
  Chk.AreEqual(0, TRegExExt.Matches('abc', '\d+').Count, 'none');
end;

procedure TRegExExtTests.Replace_TextAndEvaluator;
begin
  Chk.AreEqual('a-b-c', TRegExExt.Replace('a b c', '\s', '-'), 'all');
  Chk.AreEqual('a-b c', TRegExExt.Replace('a b c', '\s', '-', 1), 'a count');
  Chk.AreEqual('[a] [b]', TRegExExt.Replace('a b', '(\w)', '[$1]'), 'a group in the replacement');
  Chk.AreEqual('abc', TRegExExt.Replace('abc', '\d', '-'), 'nothing to replace');
  Chk.AreEqual('A b C',
    TRegExExt.Replace('a b c', '[ac]',
      function(const AMatch: TMatch): string
      begin
        Result := UpperCase(AMatch.Value);
      end), 'an evaluator');
end;

procedure TRegExExtTests.Split_Pieces;
begin
  var Pieces := TRegExExt.Split('a, b,c', ',\s*');
  Chk.AreEqual(3, Length(Pieces), 'three pieces');
  Chk.AreEqual('a', Pieces[0], 'first');
  Chk.AreEqual('b', Pieces[1], 'second');
  Chk.AreEqual('c', Pieces[2], 'third');

  Pieces := TRegExExt.Split('abc', ',');
  Chk.AreEqual(1, Length(Pieces), 'no separator: the whole');
  Chk.AreEqual('abc', Pieces[0], 'the whole text');
end;

procedure TRegExExtTests.Instance_IsUsedAgain;
var
  Expression: IRegEx;
begin
  Expression := TRegExExt.Create('^/item/(?P<id>\d+)$');
  Expression.Subject := '/item/42';
  Chk.IsTrue(Expression.Match, 'the first subject');
  Chk.AreEqual('42', Expression.Groups[Expression.GetGroupIndex('id')], 'its group');

  Expression.Subject := '/item/x';
  Chk.IsFalse(Expression.Match, 'a subject that does not match');

  Expression.Subject := '/item/7';
  Chk.IsTrue(Expression.Match, 'a match after a miss');
  Chk.IsTrue(Expression.Match, 'the same search again starts over');
  Chk.AreEqual('7', Expression.Groups[1], 'its group');

  Expression.Pattern := '^/other$';
  Expression.Subject := '/other';
  Chk.IsTrue(Expression.Match, 'another pattern');
end;

{ TMultipartNameTests }

procedure TMultipartNameTests.SetUp;
begin
  FForm := THttpMultiPartFormData.Create;
  FForm.StoragePath := ScratchFolder('upload');
end;

procedure TMultipartNameTests.TearDown;
begin
  FreeAndNil(FForm);
end;

{ one part with this Content-Disposition; with a Content-Type it is kept as a file }
function TMultipartNameTests.Parse(const ADisposition: string; AWithType: Boolean): TFormField;
begin
  var Body := '--' + Boundary + #13#10 + ADisposition + #13#10;
  if AWithType then
    Body := Body + 'Content-Type: text/plain'#13#10;
  Body := Body + #13#10 + 'data' + #13#10 + '--' + Boundary + '--'#13#10;

  var Bytes := TEncoding.UTF8.GetBytes(Body);
  FForm.Clear;
  FForm.InitWithBoundary(Boundary);
  Chk.IsTrue(FForm.Decode(@Bytes[0], Length(Bytes)) = frComplete, 'the body is read: ' + ADisposition);
  Chk.AreEqual(1, FForm.Count, 'one part');
  Result := FForm.Items[0];
end;

procedure TMultipartNameTests.Name_IsRead;
begin
  Chk.AreEqual('title', Parse('Content-Disposition: form-data; name="title"', False).Name, 'a name');
  Chk.AreEqual('', Parse('Content-Disposition: form-data; name=""', False).Name, 'an empty name');
  Chk.AreEqual('', Parse('Content-Disposition: form-data', False).Name, 'no name');
  Chk.AreEqual('a b', Parse('Content-Disposition: form-data;name="a b"', False).Name, 'no space after the semicolon');
  Chk.AreEqual('t', Parse('Content-Disposition: form-data ;  name = "t" ', False).Name, 'spaces around');
end;

procedure TMultipartNameTests.FieldIsFoundByName;
begin
  var Body := '--' + Boundary + #13#10
    + 'Content-Disposition: form-data; name="first"'#13#10#13#10 + 'one' + #13#10
    + '--' + Boundary + #13#10
    + 'Content-Disposition: form-data; name="second"'#13#10#13#10 + 'two' + #13#10
    + '--' + Boundary + '--'#13#10;
  var Bytes := TEncoding.UTF8.GetBytes(Body);
  FForm.InitWithBoundary(Boundary);
  Chk.IsTrue(FForm.Decode(@Bytes[0], Length(Bytes)) = frComplete, 'the body is read');
  Chk.AreEqual(2, FForm.Count, 'two parts');
  Chk.IsNotNull(FForm.Fields['second'], 'a field by its name');
  Chk.AreEqual('two', FForm.Fields['second'].AsString, 'its value');
  Chk.AreEqual('one', FForm.Fields['first'].AsString, 'the other one');
end;

procedure TMultipartNameTests.FileName_IsRead;
begin
  var Field := Parse('Content-Disposition: form-data; name="doc"; filename="a.txt"', True);
  Chk.AreEqual('doc', Field.Name, 'the name');
  Chk.AreEqual('a.txt', Field.FileName, 'the file name');
  Chk.AreEqual('.txt', ExtractFileExt(Field.FilePath), 'the kept file has its extension');
  Chk.AreEqual('data', Field.AsString, 'its data');

  Field := Parse('Content-Disposition: form-data; filename="b.txt"; name="doc2"', True);
  Chk.AreEqual('doc2', Field.Name, 'the name after the file name');
  Chk.AreEqual('b.txt', Field.FileName, 'the file name before the name');
end;

procedure TMultipartNameTests.Quoted_Escapes;
begin
  Chk.AreEqual('a"b', Parse('Content-Disposition: form-data; name="a\"b"', False).Name, 'an escaped quote');
  Chk.AreEqual('a\b', Parse('Content-Disposition: form-data; name="a\\b"', False).Name, 'an escaped backslash');
  Chk.AreEqual('a\b', Parse('Content-Disposition: form-data; name="a\b"', False).Name,
    'a backslash before another character is itself');
  Chk.AreEqual('q"; filename="x',
    Parse('Content-Disposition: form-data; name="q\"; filename=\"x"', False).Name, 'an escaped quote does not end the value');

  var Field := Parse('Content-Disposition: form-data; name="f"; filename="say \"hi\".txt"', True);
  Chk.AreEqual('say "hi".txt', Field.FileName, 'an escaped quote in a file name');
end;

procedure TMultipartNameTests.Unquoted_Values;
begin
  Chk.AreEqual('plain', Parse('Content-Disposition: form-data; name=plain', False).Name, 'a name without quotes');

  var Field := Parse('Content-Disposition: form-data; name=doc; filename=a.txt', True);
  Chk.AreEqual('doc', Field.Name, 'the name');
  Chk.AreEqual('a.txt', Field.FileName, 'a file name without quotes');
end;

procedure TMultipartNameTests.ExtendedFileName_Wins;
begin
  var Field := Parse('Content-Disposition: form-data; name="f"; filename="fallback.txt"; '
    + 'filename*=UTF-8''''%ED%95%9C%EA%B8%80%20a.txt', True);
  Chk.AreEqual(Hangul + ' a.txt', Field.FileName, 'filename* after filename');

  Field := Parse('Content-Disposition: form-data; name="f"; filename*=utf-8''ko''%ED%95%9C%EA%B8%80.txt; '
    + 'filename="fallback.txt"', True);
  Chk.AreEqual(Hangul + '.txt', Field.FileName, 'filename* before filename, with a language');

  Field := Parse('Content-Disposition: form-data; name="f"; filename*=UTF-8''''only.txt', True);
  Chk.AreEqual('only.txt', Field.FileName, 'filename* alone');

  Field := Parse('Content-Disposition: form-data; name="f"; filename*=ISO-8859-1''''caf%E9.txt', True);
  Chk.AreEqual('caf'#$E9'.txt', Field.FileName, 'Latin-1');

  Field := Parse('Content-Disposition: form-data; name="f"; filename*=UTF-8''''..%2F..%5Cup%2Fevil.txt', True);
  Chk.AreEqual('evil.txt', Field.FileName, 'folders in filename* are dropped as well');
end;

procedure TMultipartNameTests.ExtendedFileName_BadIsIgnored;
begin
  var Field := Parse('Content-Disposition: form-data; name="f"; filename="fallback.txt"; '
    + 'filename*=UTF-8''''bad%ZZ.txt', True);
  Chk.AreEqual('fallback.txt', Field.FileName, 'a bad percent escape');

  Field := Parse('Content-Disposition: form-data; name="f"; filename="fallback.txt"; filename*=nothing', True);
  Chk.AreEqual('fallback.txt', Field.FileName, 'no charset');

  Field := Parse('Content-Disposition: form-data; name="f"; filename="fallback.txt"; '
    + 'filename*=KLINGON''''x.txt', True);
  Chk.AreEqual('fallback.txt', Field.FileName, 'a charset that is not known');

  Field := Parse('Content-Disposition: form-data; name="f"; filename="fallback.txt"; '
    + 'filename*=UTF-8''''%FF%FE.txt', True);
  Chk.AreEqual('fallback.txt', Field.FileName, 'bytes that are not UTF-8');
end;

procedure TMultipartNameTests.ParameterNames_AnyCase;
begin
  var Field := Parse('content-disposition: FORM-DATA; NAME="Up"; FileName="Mixed.TXT"', True);
  Chk.AreEqual('Up', Field.Name, 'NAME');
  Chk.AreEqual('Mixed.TXT', Field.FileName, 'FileName; the value keeps its case');

  Field := Parse('CONTENT-DISPOSITION: form-data; Name=x; FILENAME*=utf-8''''y.txt', True);
  Chk.AreEqual('x', Field.Name, 'Name');
  Chk.AreEqual('y.txt', Field.FileName, 'FILENAME*');
end;

procedure TMultipartNameTests.Korean_FileName;
begin
  var Field := Parse('Content-Disposition: form-data; name="' + Hangul + '"; filename="' + Hangul + ' 1.txt"', True);
  Chk.AreEqual(Hangul, Field.Name, 'a Korean name');
  Chk.AreEqual(Hangul + ' 1.txt', Field.FileName, 'a Korean file name');
end;

procedure TMultipartNameTests.Semicolon_InsideQuotes;
begin
  Chk.AreEqual('a;b', Parse('Content-Disposition: form-data; name="a;b"', False).Name, 'a name with a semicolon');

  var Field := Parse('Content-Disposition: form-data; name="x;y=z"; filename="one;two.txt"', True);
  Chk.AreEqual('x;y=z', Field.Name, 'a name with a semicolon and an equals sign');
  Chk.AreEqual('one;two.txt', Field.FileName, 'a file name with a semicolon');
end;

procedure TMultipartNameTests.Name_InsideAnotherValueIsNotTaken;
begin
  var Field := Parse('Content-Disposition: form-data; filename="x; name=\"wrong\".txt"; name="right"', True);
  Chk.AreEqual('right', Field.Name, 'the name parameter, not the text in the file name');
  Chk.AreEqual('x; name="wrong".txt', Field.FileName, 'the file name whole');

  Field := Parse('Content-Disposition: form-data; name="n"; xfilename="no.txt"', True);
  Chk.AreEqual('n', Field.Name, 'the name');
  Chk.IsTrue(Field.FileName.EndsWith('.bin'), 'a parameter that only ends in filename is not the file name');

  Field := Parse('Content-Disposition: form-data; name="first"; name="second"', False);
  Chk.AreEqual('first', Field.Name, 'the first of two names');
end;

{ what is there now: only the last piece of a path is kept }
procedure TMultipartNameTests.FileName_FoldersAreDropped;
begin
  Chk.AreEqual('evil.txt',
    Parse('Content-Disposition: form-data; name="f"; filename="..\..\dir/evil.txt"', True).FileName, 'both slashes');
  Chk.AreEqual('a.txt',
    Parse('Content-Disposition: form-data; name="f"; filename="C:\Users\me\a.txt"', True).FileName, 'a Windows path');
  Chk.AreEqual('passwd',
    Parse('Content-Disposition: form-data; name="f"; filename="../../etc/passwd"', True).FileName, 'a Unix path');
  Chk.AreEqual('b.txt',
    Parse('Content-Disposition: form-data; name="f"; filename="\\server\share\b.txt"', True).FileName, 'a share');

  var Field := Parse('Content-Disposition: form-data; name="f"; filename="..\..\up.txt"', True);
  Chk.IsTrue(SameText(ExcludeTrailingPathDelimiter(FForm.StoragePath),
    ExcludeTrailingPathDelimiter(ExtractFilePath(Field.FilePath))), 'the file is kept in the storage folder');
end;

procedure TMultipartNameTests.NoFileName_WithTypeGetsOne;
begin
  var Field := Parse('Content-Disposition: form-data; name="blob"', True);
  Chk.AreEqual('blob', Field.Name, 'the name');
  Chk.IsTrue(Field.FileName.EndsWith('.bin'), 'a made-up file name');

  Field := Parse('Content-Disposition: form-data; name="text"; filename="ignored.txt"', False);
  Chk.AreEqual('', Field.FileName, 'without a Content-Type the part is a value, not a file');
  Chk.AreEqual('data', Field.AsString, 'its value');
end;

{ TSetCookieTests }

procedure TSetCookieTests.Defaults_AfterDirtyMemory;
var
  Name: string;
  MaxAge: Integer;
  HttpOnly, Secure: Boolean;
  SameSite: TSameSiteMode;
begin
  for var I := 1 to 3 do
  begin
    Chk.AreEqual(510, DirtyStack, 'the stack is filled');
    ParseSetCookie('k=v', 'host.test', Name, MaxAge, HttpOnly, Secure, SameSite);
    Chk.AreEqual('k', Name, 'name');
    Chk.AreEqual(0, MaxAge, 'no Max-Age: a session cookie');
    Chk.IsFalse(HttpOnly, 'no HttpOnly');
    Chk.IsFalse(Secure, 'no Secure');
    Chk.IsTrue(SameSite = ssmUnset, 'no SameSite');
  end;
end;

procedure TSetCookieTests.NothingRead_AfterDirtyMemory;
var
  Name: string;
  MaxAge: Integer;
  HttpOnly, Secure: Boolean;
  SameSite: TSameSiteMode;
begin
  for var Data in ['novalue', '', '=v'] do
  begin
    Chk.AreEqual(510, DirtyStack, 'the stack is filled');
    ParseSetCookie(Data, 'host.test', Name, MaxAge, HttpOnly, Secure, SameSite);
    Chk.AreEqual('', Name, 'no name is read: ' + Data);
    Chk.AreEqual(0, MaxAge, 'Max-Age: ' + Data);
    Chk.IsFalse(HttpOnly, 'HttpOnly: ' + Data);
    Chk.IsFalse(Secure, 'Secure: ' + Data);
    Chk.IsTrue(SameSite = ssmUnset, 'SameSite: ' + Data);
  end;
end;

procedure TSetCookieTests.Attributes_AreRead;
var
  Name: string;
  MaxAge: Integer;
  HttpOnly, Secure: Boolean;
  SameSite: TSameSiteMode;
begin
  ParseSetCookie('sid=abc; Path=/app; Max-Age=60; HttpOnly; Secure', 'host.test', Name, MaxAge, HttpOnly, Secure,
    SameSite);
  Chk.AreEqual('sid', Name, 'name');
  Chk.AreEqual(60, MaxAge, 'Max-Age');
  Chk.IsTrue(HttpOnly, 'HttpOnly');
  Chk.IsTrue(Secure, 'Secure');

  ParseSetCookie('sid=abc; httponly', 'host.test', Name, MaxAge, HttpOnly, Secure, SameSite);
  Chk.IsTrue(HttpOnly, 'HttpOnly alone');
  Chk.IsFalse(Secure, 'Secure is not set by HttpOnly');
  Chk.AreEqual(0, MaxAge, 'Max-Age is not set by HttpOnly');
end;

procedure TSetCookieTests.PlainCookie_IsKeptFromAPlainAnswer;
begin
  var Jar := THttpCookieJar.Create;
  try
    for var I := 1 to 3 do
    begin
      Jar.Clear;
      Chk.AreEqual(510, DirtyStack, 'the stack is filled');
      StoreSetCookie(Jar, 'sid=abc123; Path=/', 'host.test');
      Chk.AreEqual('sid=abc123', Jar.CookieHeader('host.test', '/', False), 'kept, and sent back over http');

      var Kept := Jar.All;
      Chk.AreEqual(1, Length(Kept), 'one cookie');
      Chk.IsFalse(Kept[0].Secure, 'not Secure');
      Chk.IsFalse(Kept[0].HttpOnly, 'not HttpOnly');
      Chk.IsTrue(Kept[0].IsSession, 'a session cookie');
    end;
  finally
    Jar.Free;
  end;
end;

procedure TSetCookieTests.SecureCookie_IsNotKeptFromAPlainAnswer;
begin
  var Jar := THttpCookieJar.Create;
  try
    StoreSetCookie(Jar, 'sid=abc123; Path=/; Secure', 'host.test');
    Chk.AreEqual(0, Length(Jar.All), 'a Secure cookie from a plain answer is refused');
  finally
    Jar.Free;
  end;
end;

{ TRegExRouteTests }

procedure TRegExRouteTests.SetUp;
var
  Address: TSockAddrIn;
begin
  FFolder := ScratchFolder('static');
  TFile.WriteAllText(TPath.Combine(FFolder, 'hello.txt'), 'static hello');

  FServer := THttpServer.Create(2, False);
  FServerRef := FServer;

  FServerRef.Get('/item/:id(\d+)',
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := True;
      AResponse.Send('item ' + ARequest.Params['id']);
    end);

  FServerRef.Get('/pair/:left(\w+)-:right(\w+)',
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := True;
      AResponse.Send(ARequest.Params['left'] + '+' + ARequest.Params['right']);
    end);

  FServerRef.Route('PUT|PATCH', '/thing',
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := True;
      AResponse.Send('changed by ' + ARequest.Method);
    end);

  FServerRef.&Static('/files', FFolder);

  FListener := TSocketAPI.NewTcp;
  FillChar(Address, SizeOf(Address), 0);
  Address.sin_family := AF_INET;
  Address.sin_addr.S_addr := htonl(INADDR_LOOPBACK);
  Chk.AreEqual(0, TSocketAPI.Bind(FListener, @Address, SizeOf(Address)), 'bind');
  Chk.AreEqual(0, TSocketAPI.Listen(FListener), 'listen');
  var Size: Integer := SizeOf(Address);
  TSocketAPI.GetSockName(FListener, @Address, Size);
  FPort := ntohs(Address.sin_port);
end;

procedure TRegExRouteTests.TearDown;
begin
  TSocketAPI.CloseSocket(FListener);
  FServer := nil;
  FServerRef := nil;
end;

{ one request on a connection of its own; the whole answer }
function TRegExRouteTests.Ask(const AMethod, APath: string): string;
var
  Address: TSockAddrIn;
  Bytes: TBytes;
begin
  var Client := TSocketAPI.NewTcp;
  FillChar(Address, SizeOf(Address), 0);
  Address.sin_family := AF_INET;
  Address.sin_addr.S_addr := htonl(INADDR_LOOPBACK);
  Address.sin_port := htons(FPort);
  Chk.AreEqual(0, TSocketAPI.Connect(Client, @Address, SizeOf(Address)), 'connect');
  Chk.AreEqual(1, TSocketAPI.Readable(FListener, 5000), 'a connection to accept');
  FServer.Adopt(TSocketAPI.Accept(FListener, nil, nil));

  var Request := TEncoding.ASCII.GetBytes(AMethod + ' ' + APath + ' HTTP/1.1'#13#10'Host: test'#13#10
    + 'Connection: close'#13#10'Content-Length: 0'#13#10#13#10);
  Chk.AreEqual(Length(Request), TSocketAPI.Send(Client, Request[0], Length(Request)), 'send');

  Result := '';
  SetLength(Bytes, 4096);
  while TSocketAPI.Readable(Client, 10000) = 1 do
  begin
    var Count := TSocketAPI.Recv(Client, Bytes[0], Length(Bytes));
    if Count <= 0 then
      Break;

    Result := Result + TEncoding.ASCII.GetString(Bytes, 0, Count);
  end;

  TSocketAPI.CloseSocket(Client);
end;

procedure TRegExRouteTests.Parameter_WithItsOwnPattern;
begin
  var Answer := Ask('GET', '/item/42');
  Chk.Contains(Answer, 'HTTP/1.1 200', 'digits match');
  Chk.Contains(Answer, 'item 42', 'the parameter');

  Chk.Contains(Ask('GET', '/item/abc'), 'HTTP/1.1 404', 'letters do not match the pattern');
  Chk.Contains(Ask('GET', '/item/42/more'), 'HTTP/1.1 404', 'nothing may follow');

  Answer := Ask('GET', '/pair/ab-cd');
  Chk.Contains(Answer, 'HTTP/1.1 200', 'two parameters in a piece');
  Chk.Contains(Answer, 'ab+cd', 'both parameters');
end;

procedure TRegExRouteTests.Method_List;
begin
  Chk.Contains(Ask('PUT', '/thing'), 'changed by PUT', 'the first of the list');
  Chk.Contains(Ask('PATCH', '/thing'), 'changed by PATCH', 'the second of the list');
  Chk.IsFalse(Ask('DELETE', '/thing').Contains('changed by'), 'a method that is not in the list');
end;

procedure TRegExRouteTests.Static_Folder;
begin
  var Answer := Ask('GET', '/files/hello.txt');
  Chk.Contains(Answer, 'HTTP/1.1 200', 'a file of the folder');
  Chk.Contains(Answer, 'static hello', 'what is in it');

  Answer := Ask('HEAD', '/files/hello.txt');
  Chk.Contains(Answer, 'HTTP/1.1 200', 'HEAD');
  Chk.IsFalse(Answer.Contains('static hello'), 'HEAD has no body');

  Chk.Contains(Ask('GET', '/files/none.txt'), 'HTTP/1.1 404', 'a file that is not there');
end;

initialization
  RegisterTest(TRegExExtTests);
  RegisterTest(TMultipartNameTests);
  RegisterTest(TSetCookieTests);
  RegisterTest(TRegExRouteTests);

end.
