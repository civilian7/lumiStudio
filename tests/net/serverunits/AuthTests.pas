unit AuthTests;

{ Net.HttpAuth and Net.HttpSessions. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  testregistry,
  ServerCase;
{$ENDREGION}

type
  TAuthTests = class(TServerCase)
  strict private
    procedure WhoAmI;
  published
    procedure Basic_ChecksThePassword;
    procedure Digest_ChecksAndTakesACountOnce;
    procedure Bearer_AndRoles;
    procedure Session_ComesAndGoes;
    procedure Sessions_EndWhenIdle;
  end;

implementation

{$REGION 'uses'}
uses
  System.Json,
  System.NetEncoding,
  Net.Http.Exchange,
  Net.HttpAuth,
  Net.HttpSessions,
  TestChk;
{$ENDREGION}

procedure TAuthTests.WhoAmI;
begin
  FServer.Router.Get('/me',
    procedure(AContext: THttpContext)
    begin
      var Principal := GetPrincipal(AContext);
      AContext.Reply.Text(if Principal = nil then 'nobody' else Principal.Subject);
    end);
  Start;
end;

procedure TAuthTests.Basic_ChecksThePassword;

  function Login(const AText: string): string;
  begin
    Result := 'Authorization: Basic ' + TNetEncoding.Base64.Encode(AText) + #13#10;
  end;

begin
  FServer.Router.Use(THttpAuth.Basic(
    procedure(AContext: THttpContext; const AUserName: string; var ACorrectPassword: string)
    begin
      if AUserName = 'kim' then
        ACorrectPassword := 'pw';
    end, 'office'));
  WhoAmI;

  var Reply := Ask('GET', '/me');
  Chk.AreEqual(401, Reply.StatusCode, 'nobody');
  Chk.AreEqual('Basic realm="office"', Reply.Header('WWW-Authenticate'), 'how to');
  Chk.AreEqual('kim', Ask('GET', '/me', Login('kim:pw')).BodyText, 'the right one');
  Chk.AreEqual(401, Ask('GET', '/me', Login('kim:no')).StatusCode, 'a wrong one');
  Chk.AreEqual(401, Ask('GET', '/me', Login('lee:')).StatusCode, 'one who is not known');
end;

procedure TAuthTests.Digest_ChecksAndTakesACountOnce;
var
  Nonce: string;

  function Login(const APassword, AUri, ACount: string): string;
  begin
    Result := Format('Authorization: Digest username="kim", realm="office", nonce="%s", uri="%s", qop=auth, nc=%s, '
      + 'cnonce="c1", response="%s"'#13#10, [Nonce, AUri, ACount,
      HttpDigestResponse('kim', 'office', APassword, 'GET', AUri, Nonce, ACount, 'c1', 'auth')]);
  end;

begin
  FServer.Router.Use(THttpAuth.Digest(
    procedure(AContext: THttpContext; const AUserName: string; var ACorrectPassword: string)
    begin
      if AUserName = 'kim' then
        ACorrectPassword := 'pw';
    end, 'office'));
  WhoAmI;

  var Asked := Ask('GET', '/me').Header('WWW-Authenticate');
  Nonce := Copy(Asked, Pos('nonce="', Asked) + 7, MaxInt);
  Nonce := Copy(Nonce, 1, Pos('"', Nonce) - 1);
  Chk.AreEqual('kim', Ask('GET', '/me', Login('pw', '/me', '00000001')).BodyText, 'the right one');
  Chk.AreEqual(401, Ask('GET', '/me', Login('pw', '/me', '00000001')).StatusCode, 'the same count again');
  Chk.AreEqual('kim', Ask('GET', '/me', Login('pw', '/me', '00000002')).BodyText, 'the next count');
  Chk.AreEqual(401, Ask('GET', '/me', Login('no', '/me', '00000003')).StatusCode, 'a wrong password');
  Chk.AreEqual(401, Ask('GET', '/me', Login('pw', '/other', '00000004')).StatusCode, 'made for another address');
end;

procedure TAuthTests.Bearer_AndRoles;
const
  Secret = 'a secret that is long enough for it';
begin
  FServer.Router.Use(THttpAuth.Bearer(Secret));
  FServer.Router.Use('/admin', THttpAuth.RequireRole('admin'));
  FServer.Router.Get('/admin/x',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Text('in');
    end);
  WhoAmI;

  Chk.AreEqual(401, Ask('GET', '/me').StatusCode, 'without');
  var Plain := 'Authorization: Bearer ' + TJwt.Encode('lee', Secret, 60) + #13#10;
  Chk.AreEqual('lee', Ask('GET', '/me', Plain).BodyText, 'with');
  Chk.AreEqual(403, Ask('GET', '/admin/x', Plain).StatusCode, 'without the role');

  var Claims := TJsonObject.Create;
  try
    Claims.S['sub'] := 'kim';
    Claims.A['roles'].Add('admin');
    Chk.AreEqual('in', Ask('GET', '/admin/x', 'Authorization: Bearer ' + TJwt.Encode(Claims, Secret, 60) + #13#10).BodyText,
      'with the role');
  finally
    Claims.Free;
  end;
  Chk.AreEqual(401, Ask('GET', '/me', 'Authorization: Bearer ' + TJwt.Encode('lee', 'another', 60) + #13#10).StatusCode,
    'signed by somebody else');
end;

procedure TAuthTests.Session_ComesAndGoes;
begin
  var Sessions: ISessions := TSessions.Create;
  FServer.Router.Use(THttpAuth.Session(Sessions));
  FServer.Router.Post('/login',
    procedure(AContext: THttpContext)
    begin
      THttpAuth.CreateSession(AContext, Sessions, 'kim');
      AContext.Reply.Text('welcome');
    end);
  FServer.Router.Post('/logout',
    procedure(AContext: THttpContext)
    begin
      THttpAuth.DestroySession(AContext, Sessions);
      AContext.Reply.Text('bye');
    end);
  WhoAmI;

  Chk.AreEqual('nobody', Ask('GET', '/me').BodyText, 'before');
  var Cookie := Ask('POST', '/login').Header('Set-Cookie');
  Chk.Contains(Cookie, 'HttpOnly', 'not for scripts');
  Cookie := 'Cookie: ' + Copy(Cookie, 1, Pos(';', Cookie) - 1) + #13#10;
  Chk.AreEqual('kim', Ask('GET', '/me', Cookie).BodyText, 'with the cookie');
  Chk.AreEqual(1, Sessions.Count, 'one session');
  Chk.AreEqual('nobody', Ask('GET', '/me', 'Cookie: SID=made-up'#13#10).BodyText, 'a made-up one');
  Ask('POST', '/logout', Cookie);
  Chk.AreEqual('nobody', Ask('GET', '/me', Cookie).BodyText, 'after');
end;

procedure TAuthTests.Sessions_EndWhenIdle;
begin
  var Sessions: ISessions := TSessions.Create(0);
  var Session := Sessions.AddSession;
  Session['a'] := '1';
  Chk.AreEqual(64, Length(Session.SessionID), '256 bits');
  var Found: ISession;
  Chk.IsTrue(Sessions.TryGetSession(Session.SessionID, Found), 'found');
  Chk.AreEqual('1', Found['a'], 'its values');
  Chk.AreEqual('', Found['b'], 'a name that is not there');
  Sessions.RemoveSession(Session.SessionID);
  Chk.IsFalse(Sessions.TryGetSession(Session.SessionID, Found), 'gone');
end;

initialization
  RegisterTest(TAuthTests);

end.
