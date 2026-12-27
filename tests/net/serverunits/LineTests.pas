unit LineTests;

{ Net.LineClient against a server of raw sockets, and TLS on the way (STARTTLS) against the platform's own TLS. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  fpcunit,
  testregistry,
  Net.Types,
  Net.Protocol,
  Net.Links,
  Net.Listener,
  Net.Tls.Link,
  Net.LineClient;
{$ENDREGION}

type
  TLineTests = class(TTestCase)
  strict private
    FListener: TTcpListener;
    FTls: TTlsAcceptor;
    { says so much more in plain text after its answer to STARTTLS }
    FExtra: string;
    procedure Serve(AImplicit: Boolean = False);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Lines_ThereAndBack;
    procedure Lines_ToAHandler;
    procedure Lines_AfterTheEndAreRead;
    procedure Text_WithALineEndIsRefused;
    procedure Connect_ToNobody;
    procedure Implicit_Tls;
    procedure StartTls_Upgrades;
    procedure StartTls_ChecksTheCertificate;
    procedure StartTls_NothingPlainMayFollow;
    procedure LastReference_InItsOwnHandler;
  end;

implementation

{$REGION 'uses'}
uses
  TestSocket,
  TestCertificates,
  TestChk;
{$ENDREGION}

type
  { plain lines, until a send with a code asks for TLS }
  TServerLines = class(TNetProtocol)
  strict private
    FTls: TTlsAcceptor;
  public
    constructor Create(ATls: TTlsAcceptor);
    procedure Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput); override;
    procedure Sending(const AData: TBytes; ACode: Integer; var AOutput: TNetOutput); override;
  end;

constructor TServerLines.Create(ATls: TTlsAcceptor);
begin
  inherited Create;
  FTls := ATls;
end;

procedure TServerLines.Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput);
begin
  AOutput.PassUp(AData, ACount);
end;

procedure TServerLines.Sending(const AData: TBytes; ACode: Integer; var AOutput: TNetOutput);
begin
  AOutput.Send(AData);
  if ACode = 1 then
    AOutput.Become(FTls.NewProtocol(), nil, 0);
end;

procedure TLineTests.SetUp;
begin
  FExtra := '';
  FTls := NewTestAcceptor;
end;

procedure TLineTests.TearDown;
begin
  FreeAndNil(FListener);
  FreeAndNil(FTls);
end;

{ answers a line with it, STARTTLS with a yes and TLS, QUIT with a word and the end }
procedure TLineTests.Serve(AImplicit: Boolean);
begin
  FListener := TTcpListener.Create;
  var Tls := FTls;
  var Extra := FExtra;
  FListener.Links.OnProtocol :=
    function: TNetProtocol
    begin
      Result := if AImplicit then Tls.NewProtocol() else TServerLines.Create(Tls);
    end;
  FListener.Links.OnReceived :=
    procedure(ALink: TNetLink; const AData: TBytes)
    begin
      var Text := TEncoding.UTF8.GetString(AData).TrimRight;
      if Text = 'STARTTLS' then
        ALink.Send(TEncoding.UTF8.GetBytes('220 go'#13#10 + Extra), 1)
      else if Text = 'QUIT' then
      begin
        ALink.Send(TEncoding.UTF8.GetBytes('221 bye'#13#10'221 really'#13#10));
        ALink.Close;
      end
      else
        ALink.Send(TEncoding.UTF8.GetBytes('250 ' + Text + #13#10));
    end;
  Chk.IsTrue(FListener.Start('127.0.0.1', 0).Ok, 'the server listens');
end;

procedure TLineTests.Lines_ThereAndBack;
var
  Line: string;
begin
  Serve;
  var Client: ILineClient := TLineClient.Create;
  Chk.IsTrue(Client.ConnectSync('127.0.0.1', FListener.Port, 3000), 'connected: ' + Client.LastError.Text);
  for var I := 1 to 20 do
  begin
    Chk.IsTrue(Client.SendLineSync('줄 ' + IntToStr(I)), 'sent');
    Chk.IsTrue(Client.ReadLine(3000, Line), 'an answer');
    Chk.AreEqual('250 줄 ' + IntToStr(I), Line, 'the line');
  end;
  Chk.IsFalse(Client.ReadLine(50, Line), 'no more');
  Chk.IsTrue(Client.Connected, 'still connected');
end;

procedure TLineTests.Lines_ToAHandler;
begin
  Serve;
  var Came := TEvent.Create(nil, True, False, '');
  var Text := '';
  var Client: ILineClient := TLineClient.Create;
  Client.OnLine :=
    procedure(const ALine: string)
    begin
      Text := ALine;
      Came.SetEvent;
    end;
  Client.OnConnected :=
    procedure
    begin
      Client.SendLine('hi');
    end;
  Client.Connect('127.0.0.1', FListener.Port);
  Chk.IsTrue(Came.WaitFor(5000) = wrSignaled, 'a line came');
  Chk.AreEqual('250 hi', Text, 'the line');
  { the handler holds the client }
  Client.OnConnected := nil;
  Client := nil;
  Came.Free;
end;

procedure TLineTests.Lines_AfterTheEndAreRead;
var
  Line: string;
begin
  Serve;
  var Client: ILineClient := TLineClient.Create;
  Chk.IsTrue(Client.ConnectSync('127.0.0.1', FListener.Port, 3000), 'connected');
  Client.SendLine('QUIT');
  for var I := 1 to 300 do
  begin
    if not Client.Connected then
      Break;
    Sleep(10);
  end;
  Chk.IsFalse(Client.Connected, 'the server has closed');
  Chk.IsTrue(Client.ReadLine(1000, Line), 'read all the same');
  Chk.AreEqual('221 bye', Line, 'the first');
  Chk.IsTrue(Client.ReadLine(1000, Line), 'and');
  Chk.AreEqual('221 really', Line, 'the second');
  Chk.IsFalse(Client.ReadLine(1000, Line), 'and no more');
end;

procedure TLineTests.Text_WithALineEndIsRefused;
begin
  Serve;
  var Client: ILineClient := TLineClient.Create;
  Chk.IsTrue(Client.ConnectSync('127.0.0.1', FListener.Port, 3000), 'connected');
  Chk.WillRaise(
    procedure
    begin
      Client.SendLine('a'#13#10'DELETE');
    end, EArgumentException, 'one command more');
end;

procedure TLineTests.Connect_ToNobody;
begin
  var Port: Word;
  var Listener := TTestSocket.Listen(0);
  Port := Listener.LocalPort;
  Listener.Free;
  var Client: ILineClient := TLineClient.Create;
  Chk.IsFalse(Client.ConnectSync('127.0.0.1', Port, 5000), 'nobody there');
  Chk.IsFalse(Client.LastError.Ok, 'said why');
end;

procedure TLineTests.Implicit_Tls;
var
  Line: string;
begin
  Serve(True);
  var Client: ILineClient := TLineClient.Create(ltmImplicit);
  Client.TrustedCaPem := TestAuthority;
  Chk.IsTrue(Client.ConnectSync('localhost', FListener.Port, 5000), 'connected: ' + Client.LastError.Text);
  Client.SendLine('secret');
  Chk.IsTrue(Client.ReadLine(3000, Line), 'an answer');
  Chk.AreEqual('250 secret', Line, 'the line');
end;

procedure TLineTests.StartTls_Upgrades;
var
  Line: string;
begin
  Serve;
  var Connected := 0;
  var Client: ILineClient := TLineClient.Create(ltmStartTLS);
  Client.TrustedCaPem := TestAuthority;
  Client.OnConnected :=
    procedure
    begin
      AtomicIncrement(Connected);
    end;
  Chk.IsTrue(Client.ConnectSync('localhost', FListener.Port, 5000), 'connected');
  Client.SendLine('plain');
  Chk.IsTrue(Client.ReadLine(3000, Line), 'in plain text');
  Client.SendLine('STARTTLS');
  Chk.IsTrue(Client.ReadLine(3000, Line), 'the yes');
  Chk.AreEqual('220 go', Line, 'the yes');
  Chk.IsTrue(Client.UpgradeToTLS(5000), 'upgraded: ' + Client.LastError.Text);
  Client.SendLine('secret');
  Chk.IsTrue(Client.ReadLine(3000, Line), 'an answer over TLS');
  Chk.AreEqual('250 secret', Line, 'the line');
  Chk.IsFalse(Client.UpgradeToTLS(1000), 'not twice');
  Chk.AreEqual(1, Connected, 'told once');
end;

procedure TLineTests.StartTls_ChecksTheCertificate;
var
  Line: string;
begin
  Serve;
  var Client: ILineClient := TLineClient.Create(ltmStartTLS);
  Chk.IsTrue(Client.VerifyCert, 'checked unless told otherwise');
  Chk.IsTrue(Client.ConnectSync('localhost', FListener.Port, 5000), 'connected');
  Client.SendLine('STARTTLS');
  Client.ReadLine(3000, Line);
  Chk.IsFalse(Client.UpgradeToTLS(5000), 'an authority nobody knows');
  Chk.IsTrue(Client.LastError.Kind = nfTls, 'why: ' + Client.LastError.Text);

  Client.VerifyCert := False;
  Chk.IsTrue(Client.ConnectSync('localhost', FListener.Port, 5000), 'connected again');
  Client.SendLine('STARTTLS');
  Client.ReadLine(3000, Line);
  Chk.IsTrue(Client.UpgradeToTLS(5000), 'not checked: ' + Client.LastError.Text);
end;

{ a man in the middle adds commands' answers before the encryption begins }
procedure TLineTests.StartTls_NothingPlainMayFollow;
var
  Line: string;
begin
  FExtra := '250 injected'#13#10;
  Serve;
  var Client: ILineClient := TLineClient.Create(ltmStartTLS);
  Client.TrustedCaPem := TestAuthority;
  Chk.IsTrue(Client.ConnectSync('localhost', FListener.Port, 5000), 'connected');
  Client.SendLine('STARTTLS');
  Client.ReadLine(3000, Line);
  Sleep(100);
  Chk.IsFalse(Client.UpgradeToTLS(5000), 'refused');
  Chk.IsTrue(Client.LastError.Kind = nfProtocol, 'why: ' + Client.LastError.Text);
end;

procedure TLineTests.LastReference_InItsOwnHandler;
begin
  Serve;
  var Came := TEvent.Create(nil, True, False, '');
  var Client: ILineClient := TLineClient.Create;
  Client.OnLine :=
    procedure(const ALine: string)
    begin
      Client := nil;
      Came.SetEvent;
    end;
  Chk.IsTrue(Client.ConnectSync('127.0.0.1', FListener.Port, 3000), 'connected');
  Client.SendLine('x');
  Chk.IsTrue(Came.WaitFor(5000) = wrSignaled, 'came');
  Sleep(200);
  Came.Free;
end;

initialization
  RegisterTest(TLineTests);

end.
