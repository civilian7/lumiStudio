unit GuardTests;

{ Net.HttpGuard, Net.HttpExceptionLogger, Net.HttpConfig and Net.SniVhost. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  testregistry,
  Net.HttpGuard,
  Net.HttpExceptionLogger,
  Net.HttpAccessLog,
  ServerCase;
{$ENDREGION}

type
  TGuardTests = class(TServerCase)
  strict private
    FGuard: THttpGuard;
    FLogger: THttpExceptionLogger;
    FAccessLog: THttpAccessLog;
    FLogged: string;
    procedure Hello;
  protected
    procedure TearDown; override;
  published
    procedure Guard_LimitsOneAddress;
    procedure Guard_ForgetsFailedHandshakes;
    procedure Guard_GracefulShutdown;
    procedure Logger_SeesFaultsAndAnswers;
    procedure Config_IsApplied;
    procedure Config_Tls;
    procedure Sni_NamesHaveTheirCertificates;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.IOUtils,
  Net.Types,
  Net.Tls,
  Net.Tls.Link,
  Net.Links,
  Net.Http.Exchange,
  Net.Http.Server,
  Net.Http.Client,
  Net.Http.Client.Tls,
  Net.HttpConfig,
  Net.SniVhost,
  ConfRawSocket,
  TestCertificates,
  TestChk;
{$ENDREGION}

function TrustTestAuthority: TClientTlsSettings;
begin
  Result := Default(TClientTlsSettings);
  Result.ExtraAuthorities := TestAuthority;
end;

function WaitFor(const ACondition: TFunc<Boolean>): Boolean;
begin
  for var I := 1 to 500 do
  begin
    if ACondition() then
      Exit(True);
    Sleep(10);
  end;
  Result := False;
end;

procedure TGuardTests.TearDown;
begin
  inherited;
  FreeAndNil(FGuard);
  FreeAndNil(FLogger);
  FreeAndNil(FAccessLog);
end;

procedure TGuardTests.Hello;
begin
  FServer.Router.Get('/hello',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Text('hello');
    end);
end;

procedure TGuardTests.Guard_LimitsOneAddress;
begin
  FGuard := THttpGuard.Create;
  FGuard.MaxConnectionsPerIp := 2;
  FGuard.AttachTo(FServer);
  Hello;
  Start;

  var First := TRawConnection.Dial(FServer.Port);
  var Second := TRawConnection.Dial(FServer.Port);
  Chk.IsTrue(WaitFor(function: Boolean begin Result := FServer.ConnectionCount = 2; end), 'two are in');
  Chk.AreEqual(2, FGuard.CountForIp('127.0.0.1'), 'counted');

  var Third := TRawConnection.Dial(FServer.Port);
  Chk.IsTrue(Third.ClosedWithin(3000), 'the third is closed');
  Chk.AreEqual(Int64(1), FGuard.BlockedCount, 'and counted');
  Third.Free;

  First.Free;
  Second.Free;
  Chk.IsTrue(WaitFor(function: Boolean begin Result := FGuard.IpCount = 0; end), 'forgotten when they are gone');
  Chk.AreEqual(200, Ask('GET', '/hello').StatusCode, 'room again');
end;

procedure TGuardTests.Guard_ForgetsFailedHandshakes;
begin
  FGuard := THttpGuard.Create;
  FGuard.MaxConnectionsPerIp := 2;
  { called by the guard when it has forgotten the attempt; the connection is closed before that }
  var Forgotten := 0;
  FServer.OnHandshakeFailed :=
    procedure(ALink: TNetLink; const AError: TNetError)
    begin
      AtomicIncrement(Forgotten);
    end;
  FGuard.AttachTo(FServer);
  var Tls := NewTestAcceptor;
  FServer.OnLowerProtocol := Tls.NewProtocol;
  Hello;
  Start;
  for var I := 1 to 5 do
  begin
    var Client := TRawConnection.Dial(FServer.Port);
    Client.SendText('this is not TLS'#13#10#13#10);
    Client.ClosedWithin(3000);
    Client.Free;
    Chk.IsTrue(WaitFor(function: Boolean begin Result := AtomicCmpExchange(Forgotten, 0, 0) = I; end),
      Format('attempt %d is forgotten', [I]));
  end;
  Chk.AreEqual(Int64(0), FGuard.BlockedCount, 'none was one too many');
  Chk.AreEqual(0, FGuard.IpCount, 'nobody is left');
  FreeAndNil(FServer);
  Tls.Free;
end;

procedure TGuardTests.Guard_GracefulShutdown;
begin
  FGuard := THttpGuard.Create;
  FGuard.AttachTo(FServer);
  FServer.Router.Get('/slow',
    procedure(AContext: THttpContext)
    begin
      Sleep(500);
      AContext.Reply.Text('slow done');
    end);
  { the client here does not answer the end of the connection }
  FServer.Options.LingerMs := 300;
  Start;
  var Client := TRawConnection.Dial(FServer.Port);
  Client.SendText('GET /slow HTTP/1.1'#13#10'Host: test'#13#10#13#10);
  Sleep(100);
  Chk.IsTrue(GracefulShutdown(FServer, FGuard, 5000), 'all ended by themselves');
  Chk.AreEqual('slow done', ReadRawResponse(Client).BodyText, 'the one under way is answered');
  Chk.IsFalse(FServer.Listening, 'nobody listens');
  Chk.AreEqual(0, FServer.ConnectionCount, 'nobody is left');
  Client.Free;
end;

procedure TGuardTests.Logger_SeesFaultsAndAnswers;
begin
  FLogger := THttpExceptionLogger.Create;
  FLogger.OnLog :=
    procedure(const ARequest: THttpRequest; const AException: Exception)
    begin
      FLogged := FLogged + ARequest.Path + ' ' + AException.Message + ';';
    end;
  FServer.Router.Get('/broken',
    procedure(AContext: THttpContext)
    begin
      raise Exception.Create('a secret');
    end);
  FServer.Router.Get('/missing',
    procedure(AContext: THttpContext)
    begin
      raise EHttpStatus.Create('no such order', 404);
    end);
  FLogger.AttachTo(FServer);
  Start;

  var Reply := Ask('GET', '/broken');
  Chk.AreEqual(500, Reply.StatusCode, 'its status');
  Chk.IsFalse(Reply.BodyText.Contains('secret'), 'not what went wrong');
  Reply := Ask('GET', '/missing');
  Chk.AreEqual(404, Reply.StatusCode, 'the status it names');
  Chk.Contains(Reply.BodyText, 'no such order', 'and its text');
  Chk.Contains(FLogged, '/broken a secret', 'the log has it');
end;

procedure TGuardTests.Config_IsApplied;
begin
  var Folder := TPath.Combine(ExtractFilePath(ParamStr(0)), 'config');
  TDirectory.CreateDirectory(Folder);
  TFile.WriteAllText(TPath.Combine(Folder, 'a.txt'), 'from the folder');
  var Config := THttpServerConfig.LoadFromJson('{"addr":"127.0.0.1","port":0,"max_connections":7,"max_post_data_size":10,'
    + '"guard":{"max_per_ip":5},"middleware":{"security_headers":true,"request_id":true},'
    + '"static":[{"url":"/files/:file(*)","dir":"' + Folder.Replace('\', '\\') + '"}]}');
  try
    Config.ApplyTo(FServer, FGuard, FAccessLog);
    Hello;
    var Started := FServer.Start(Config.Addr, Config.Port);
    Chk.IsTrue(Started.Ok, 'started: ' + Started.Text);
    Chk.AreEqual(7, FServer.Options.MaxConnections, 'a limit');
    Chk.IsNotNull(FGuard, 'the guard');
    var Reply := Ask('GET', '/hello');
    Chk.AreEqual('nosniff', Reply.Header('X-Content-Type-Options'), 'a filter');
    Chk.AreEqual('from the folder', Ask('GET', '/files/a.txt').BodyText, 'the folder');
    Chk.AreEqual(413, Ask('POST', '/hello', '', '12345678901').StatusCode, 'the limit of a body');
  finally
    Config.Free;
  end;
end;

procedure TGuardTests.Config_Tls;
begin
  var Folder := ExtractFilePath(ParamStr(0));
  TFile.WriteAllText(Folder + 'config-cert.pem', TestCertificate);
  TFile.WriteAllText(Folder + 'config-key.pem', TestPrivateKey);
  var Config := THttpServerConfig.LoadFromJson(Format('{"ssl":true,"cert_pem_file":"%s","key_pem_file":"%s"}',
    [(Folder + 'config-cert.pem').Replace('\', '\\'), (Folder + 'config-key.pem').Replace('\', '\\')]));
  var Tls := Config.NewTlsAcceptor;
  var Client := THttpClient.Create;
  try
    FServer.OnLowerProtocol := Tls.NewProtocol;
    Hello;
    Start;
    Client.TlsFactory := OpenSslTls;
    Client.Tls := TrustTestAuthority;
    var Reply := Client.Get(Format('https://localhost:%d/hello', [FServer.Port]));
    Chk.AreEqual('hello', Reply.Text + Reply.Failure.Text, 'over TLS');
  finally
    Client.Free;
    FreeAndNil(FServer);
    Tls.Free;
    Config.Free;
  end;
end;

procedure TGuardTests.Sni_NamesHaveTheirCertificates;
begin
  { the base has none: only the name that was added is answered }
  var Names := TSniVhostRouter.Create;
  var Base := TTlsServerOptions.Create;
  var Tls: TTlsAcceptor := nil;
  var Client := THttpClient.Create;
  try
    Names.Add('localhost', TTlsIdentity.FromText(TestCertificate, TestPrivateKey));
    Chk.AreEqual(1, Names.Count, 'one name');
    Tls := TTlsAcceptor.Create(Names.NewSettings(Base));
    FServer.OnLowerProtocol := Tls.NewProtocol;
    FServer.Router.Get('/who',
      procedure(AContext: THttpContext)
      begin
        AContext.Reply.Text(AContext.Request.Security.ServerName);
      end);
    Start;
    Client.TlsFactory := OpenSslTls;
    Client.Tls := TrustTestAuthority;
    var Reply := Client.Get(Format('https://localhost:%d/who', [FServer.Port]));
    Chk.AreEqual('localhost', Reply.Text + Reply.Failure.Text, 'the name that was asked for');
    Reply := Client.Get(Format('https://127.0.0.1:%d/who', [FServer.Port]));
    Chk.AreEqual(0, Reply.StatusCode, 'no certificate without a name');
  finally
    Client.Free;
    FreeAndNil(FServer);
    Tls.Free;
    Base.Free;
    Names.Free;
  end;
end;

initialization
  RegisterTest(TGuardTests);

end.
