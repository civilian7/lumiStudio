unit ParamsTests;

{ What the net layer reads out of header values: the name and the file name of a multipart part
  (Content-Disposition), the attributes of a Set-Cookie, and the routes: a method list, a parameter, a static
  folder. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  Net.Http.Multipart,
  Net.Http.Cookies,
  Net.Http.CookieJar,
  Net.Http.Server,
  TestChk;
{$ENDREGION}

type
  { the name and the file name of a multipart/form-data part }
  TMultipartNameTests = class(TTestCase)
  strict private
    { the parts of a body and what is in them }
    procedure Read(const ABody: string; out AParts: TArray<TMultipartPart>; out AContents: TArray<string>);
    function Parse(const ADisposition: string; AWithType: Boolean): TMultipartPart;
  published
    procedure Name_IsRead;
    procedure PartsKeepTheirOrder;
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
    procedure File_ByItsTypeOrItsName;
  end;

  { a Set-Cookie without its attributes has their defaults, whatever the memory held }
  TSetCookieTests = class(TTestCase)
  published
    procedure Defaults_AfterDirtyMemory;
    procedure NothingRead_IsRefused;
    procedure Attributes_AreRead;
    procedure PlainCookie_IsKeptFromAPlainAnswer;
    procedure SecureCookie_IsNotKeptFromAPlainAnswer;
  end;

  { routes }
  TRouteTests = class(TTestCase)
  strict private
    FServer: THttpServer;
    FFolder: string;
    function Ask(const AMethod, APath: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Parameter_IsOnePiece;
    procedure Method_List;
    procedure Static_Folder;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  Net.Url,
  Net.Http.Exchange,
  Net.Http.Files,
  ConfRawSocket;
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
function ParseSetCookie(const AData: string; out ACookie: TReceivedCookie): Boolean;
var
  Cookie: TReceivedCookie;
begin
  Result := TryParseSetCookie(AData, 'host.test', 46000, Cookie);
  ACookie := Cookie;
end;

function PlainUrl(const AUrl: string): TUrlParts;
begin
  Chk.IsTrue(TrySplitUrl(AUrl, Result), 'the address: ' + AUrl);
end;

{ TMultipartNameTests }

function Utf8OfBytes(AData: PByte; ACount: Integer): string;
var
  Bytes: TBytes;
begin
  SetLength(Bytes, ACount);
  if ACount > 0 then
    Move(AData^, Bytes[0], ACount);
  Result := TEncoding.UTF8.GetString(Bytes);
end;

procedure TMultipartNameTests.Read(const ABody: string; out AParts: TArray<TMultipartPart>;
  out AContents: TArray<string>);
begin
  AParts := nil;
  AContents := nil;
  var Bytes := TEncoding.UTF8.GetBytes(ABody);
  var Reader := TMultipartReader.Create(Boundary);
  try
    Reader.Feed(@Bytes[0], Length(Bytes));
    Chk.IsTrue(Reader.Complete and not Reader.Failed, 'the body is read: ' + ABody);
    for var I := 0 to Reader.EventCount - 1 do
    begin
      var Event := Reader.Events[I];
      case Event.Kind of
        mePartBegin:
          begin
            AParts := AParts + [Reader.Parts[Event.PartNo]];
            AContents := AContents + [''];
          end;
        meData:
          AContents[High(AContents)] := AContents[High(AContents)] + Utf8OfBytes(Event.Data, Event.Count);
      end;
    end;
  finally
    Reader.Free;
  end;
end;

{ one part with this Content-Disposition }
function TMultipartNameTests.Parse(const ADisposition: string; AWithType: Boolean): TMultipartPart;
var
  Parts: TArray<TMultipartPart>;
  Contents: TArray<string>;
begin
  var Body := '--' + Boundary + #13#10 + ADisposition + #13#10;
  if AWithType then
    Body := Body + 'Content-Type: text/plain'#13#10;
  Read(Body + #13#10 + 'data' + #13#10 + '--' + Boundary + '--'#13#10, Parts, Contents);
  Chk.AreEqual(1, Length(Parts), 'one part');
  Chk.AreEqual('data', Contents[0], 'its data');
  Result := Parts[0];
end;

procedure TMultipartNameTests.Name_IsRead;
begin
  Chk.AreEqual('title', Parse('Content-Disposition: form-data; name="title"', False).Name, 'a name');
  Chk.AreEqual('', Parse('Content-Disposition: form-data; name=""', False).Name, 'an empty name');
  Chk.AreEqual('', Parse('Content-Disposition: form-data', False).Name, 'no name');
  Chk.AreEqual('a b', Parse('Content-Disposition: form-data;name="a b"', False).Name, 'no space after the semicolon');
  Chk.AreEqual('t', Parse('Content-Disposition: form-data ;  name = "t" ', False).Name, 'spaces around');
end;

procedure TMultipartNameTests.PartsKeepTheirOrder;
var
  Parts: TArray<TMultipartPart>;
  Contents: TArray<string>;
begin
  Read('--' + Boundary + #13#10
    + 'Content-Disposition: form-data; name="first"'#13#10#13#10 + 'one' + #13#10
    + '--' + Boundary + #13#10
    + 'Content-Disposition: form-data; name="second"'#13#10#13#10 + 'two' + #13#10
    + '--' + Boundary + '--'#13#10, Parts, Contents);
  Chk.AreEqual(2, Length(Parts), 'two parts');
  Chk.AreEqual('first=one', Parts[0].Name + '=' + Contents[0], 'the one');
  Chk.AreEqual('second=two', Parts[1].Name + '=' + Contents[1], 'the other');
end;

procedure TMultipartNameTests.FileName_IsRead;
begin
  var Field := Parse('Content-Disposition: form-data; name="doc"; filename="a.txt"', True);
  Chk.AreEqual('doc', Field.Name, 'the name');
  Chk.AreEqual('a.txt', Field.FileName, 'the file name');
  Chk.IsTrue(Field.IsFile, 'a file');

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
  Chk.AreEqual('', Field.FileName, 'a parameter that only ends in filename is not the file name');

  Field := Parse('Content-Disposition: form-data; name="first"; name="second"', False);
  Chk.AreEqual('first', Field.Name, 'the first of two names');
end;

{ only the last piece of a path is kept }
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
end;

procedure TMultipartNameTests.File_ByItsTypeOrItsName;
begin
  var Field := Parse('Content-Disposition: form-data; name="blob"', True);
  Chk.AreEqual('blob', Field.Name, 'the name');
  Chk.AreEqual('', Field.FileName, 'no file name is made up');
  Chk.IsTrue(Field.IsFile, 'a file by its type');

  Field := Parse('Content-Disposition: form-data; name="text"; filename="notes.txt"', False);
  Chk.AreEqual('notes.txt', Field.FileName, 'the file name');
  Chk.IsTrue(Field.IsFile, 'a file by its name');

  Field := Parse('Content-Disposition: form-data; name="text"', False);
  Chk.IsFalse(Field.IsFile, 'a value');
end;

{ TSetCookieTests }

procedure TSetCookieTests.Defaults_AfterDirtyMemory;
var
  Cookie: TReceivedCookie;
begin
  for var I := 1 to 3 do
  begin
    Chk.AreEqual(510, DirtyStack, 'the stack is filled');
    Chk.IsTrue(ParseSetCookie('k=v', Cookie), 'read');
    Chk.AreEqual('k', Cookie.Name, 'name');
    Chk.AreEqual(0, Cookie.MaxAge, 'no Max-Age: a session cookie');
    Chk.IsFalse(Cookie.HttpOnly, 'no HttpOnly');
    Chk.IsFalse(Cookie.Secure, 'no Secure');
    Chk.IsTrue(Cookie.SameSite = csUnset, 'no SameSite');
  end;
end;

procedure TSetCookieTests.NothingRead_IsRefused;
var
  Cookie: TReceivedCookie;
begin
  for var Data in ['novalue', '', '=v'] do
  begin
    Chk.AreEqual(510, DirtyStack, 'the stack is filled');
    Chk.IsFalse(ParseSetCookie(Data, Cookie), 'no cookie: ' + Data);
  end;
end;

procedure TSetCookieTests.Attributes_AreRead;
var
  Cookie: TReceivedCookie;
begin
  Chk.IsTrue(ParseSetCookie('sid=abc; Path=/app; Max-Age=60; HttpOnly; Secure', Cookie), 'read');
  Chk.AreEqual('sid', Cookie.Name, 'name');
  Chk.AreEqual(60, Cookie.MaxAge, 'Max-Age');
  Chk.IsTrue(Cookie.HttpOnly, 'HttpOnly');
  Chk.IsTrue(Cookie.Secure, 'Secure');

  Chk.IsTrue(ParseSetCookie('sid=abc; httponly', Cookie), 'read');
  Chk.IsTrue(Cookie.HttpOnly, 'HttpOnly alone');
  Chk.IsFalse(Cookie.Secure, 'Secure is not set by HttpOnly');
  Chk.AreEqual(0, Cookie.MaxAge, 'Max-Age is not set by HttpOnly');
end;

procedure TSetCookieTests.PlainCookie_IsKeptFromAPlainAnswer;
begin
  var Jar := TCookieJar.Create;
  try
    for var I := 1 to 3 do
    begin
      Jar.Clear;
      Chk.AreEqual(510, DirtyStack, 'the stack is filled');
      Chk.IsTrue(Jar.Take(PlainUrl('http://host.test/'), 'sid=abc123; Path=/'), 'taken');
      Chk.AreEqual('sid=abc123', Jar.HeaderFor(PlainUrl('http://host.test/')), 'kept, and sent back over http');

      var Kept := Jar.All;
      Chk.AreEqual(1, Length(Kept), 'one cookie');
      Chk.IsFalse(Kept[0].Secure, 'not Secure');
      Chk.IsFalse(Kept[0].HttpOnly, 'not HttpOnly');
      Chk.IsTrue(Kept[0].ExpiresUtc = 0, 'a session cookie');
    end;
  finally
    Jar.Free;
  end;
end;

procedure TSetCookieTests.SecureCookie_IsNotKeptFromAPlainAnswer;
begin
  var Jar := TCookieJar.Create;
  try
    Chk.IsFalse(Jar.Take(PlainUrl('http://host.test/'), 'sid=abc123; Path=/; Secure'), 'refused');
    Chk.AreEqual(0, Length(Jar.All), 'a Secure cookie from a plain answer is refused');
  finally
    Jar.Free;
  end;
end;

{ TRouteTests }

procedure TRouteTests.SetUp;
begin
  FFolder := ScratchFolder('static');
  TFile.WriteAllText(TPath.Combine(FFolder, 'hello.txt'), 'static hello');

  FServer := THttpServer.Create;
  FServer.Router.Get('/item/:id',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Text('item ' + AContext.Path['id']);
    end);

  FServer.Router.Get('/pair/:left/:right',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Text(AContext.Path['left'] + '+' + AContext.Path['right']);
    end);

  FServer.Router.Add('PUT|PATCH', '/thing',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Text('changed by ' + AContext.Request.Method);
    end);

  ServeFolder(FServer.Router, '/files', FFolder);
  Chk.IsTrue(FServer.Start('127.0.0.1', 0).Ok, 'the server listens');
end;

procedure TRouteTests.TearDown;
begin
  FreeAndNil(FServer);
end;

{ one request on a connection of its own; the whole answer }
function TRouteTests.Ask(const AMethod, APath: string): string;
begin
  var Client := TRawConnection.Dial(FServer.Port);
  try
    Client.SendText(AMethod + ' ' + APath + ' HTTP/1.1'#13#10'Host: test'#13#10
      + 'Connection: close'#13#10'Content-Length: 0'#13#10#13#10);
    Result := Latin1Text(Client.ReadToEnd(10000));
  finally
    Client.Free;
  end;
end;

procedure TRouteTests.Parameter_IsOnePiece;
begin
  var Answer := Ask('GET', '/item/42');
  Chk.Contains(Answer, 'HTTP/1.1 200', 'a match');
  Chk.Contains(Answer, 'item 42', 'the parameter');
  Chk.Contains(Ask('GET', '/item/a%20b'), 'item a b', 'decoded');

  Chk.Contains(Ask('GET', '/item'), 'HTTP/1.1 404', 'there must be one');
  Chk.Contains(Ask('GET', '/item/42/more'), 'HTTP/1.1 404', 'nothing may follow');
  Chk.Contains(Ask('GET', '/pair/ab/cd'), 'ab+cd', 'both parameters');
end;

procedure TRouteTests.Method_List;
begin
  Chk.Contains(Ask('PUT', '/thing'), 'changed by PUT', 'the first of the list');
  Chk.Contains(Ask('PATCH', '/thing'), 'changed by PATCH', 'the second of the list');
  Chk.IsFalse(Ask('DELETE', '/thing').Contains('changed by'), 'a method that is not in the list');
end;

procedure TRouteTests.Static_Folder;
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
  RegisterTest(TMultipartNameTests);
  RegisterTest(TSetCookieTests);
  RegisterTest(TRouteTests);

end.
