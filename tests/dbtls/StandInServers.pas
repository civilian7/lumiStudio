unit StandInServers;

{ Servers a test runs itself, on a local port: the start of MySQL's and of SQL Server's protocol, without TLS. For DbTlsTest
  and DbDesignTest. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

type
  TSocketHandle = NativeUInt;

  TSocketAddress = packed record
    Family: Word;
    Port: Word;
    Address: Cardinal;
    Zero: array[0..7] of Byte;
  end;

  TSocketStartup = record
    Data: array[0..511] of Byte;
  end;

const
  Winsock = 'ws2_32.dll';
  InvalidSocket = TSocketHandle(not NativeUInt(0));
  { 127.0.0.1 in network byte order }
  LoopbackAddress = $0100007F;

const
  { CLIENT_SSL among a greeting's capabilities, and in the client's answer }
  ClientSsl = $0800;

type
  { what the server says first }
  TGreeting = (
    { no CLIENT_SSL: a server with TLS off (MariaDB 10.6 and 10.11 as installed) }
    grPlain,
    { CLIENT_SSL: a server that encrypts }
    grOffersTls,
    { the same two, sent in two pieces with a pause between }
    grPlainInPieces,
    grOffersTlsInPieces,
    { an error instead of a greeting, as a full server answers ("Too many connections") }
    grRefusal,
    { protocol 9, of before MySQL 4.1: nothing in it says TLS }
    grOldProtocol);

  TStandInServer = class;

  TStandInSession = class(TThread)
  private
    FServer: TStandInServer;
    FSocket: TSocketHandle;
    function ReadExactly(ABuffer: Pointer; ACount: Integer): Boolean;
    procedure SendBytes(const ABytes: TBytes);
    procedure Serve;
  protected
    procedure Execute; override;
  public
    constructor Create(AServer: TStandInServer; ASocket: TSocketHandle);
  end;

  TStandInServer = class(TThread)
  private
    FListener: TSocketHandle;
    FPort: Integer;
    FGreeting: TGreeting;
    FSessions: TArray<TStandInSession>;
    FAccepted: Integer;
    FOpenSessions: Integer;
    FBytesReceived: Integer;
    FPlainLogins: Integer;
    FTlsRequests: Integer;
    FTlsRequestsWithFlag: Integer;
  protected
    procedure Execute; override;
  public
    { ALastByte: the server listens at 127.0.0.<that> }
    constructor Create(AGreeting: TGreeting; ALastByte: Byte = 1);
    destructor Destroy; override;
    { waits until every accepted connection has ended }
    procedure Settle;
    property Port: Integer read FPort;
    { connections accepted }
    property Accepted: Integer read FAccepted;
    { bytes the clients sent, all connections together }
    property BytesReceived: Integer read FBytesReceived;
    { logins that arrived in the clear (account name and password answer readable on the wire) }
    property PlainLogins: Integer read FPlainLogins;
    { requests to switch to TLS (SSLRequest: the 32-byte packet that comes before the TLS handshake) }
    property TlsRequests: Integer read FTlsRequests;
    { those of them that carry CLIENT_SSL }
    property TlsRequestsWithFlag: Integer read FTlsRequestsWithFlag;
  end;

  { a SQL Server that does not encrypt, as far as the pre-login: notes what the client asked for and whether its login
    came in the clear, then hangs up }
  TTdsServer = class(TThread)
  private
    FListener: TSocketHandle;
    FPort: Integer;
    FAsked: Integer;
    FPlainLogin: Boolean;
    function ReadMessage(ASocket: TSocketHandle; out AKind: Byte): TBytes;
  protected
    procedure Execute; override;
  public
    constructor Create;
    destructor Destroy; override;
    property Port: Integer read FPort;
    { the pre-login's ENCRYPTION: 0 off (the login alone), 1 on, 2 not supported; -1 when none came }
    property Asked: Integer read FAsked;
    property PlainLogin: Boolean read FPlainLogin;
  end;

{ Windows' sockets, before the first server }
procedure StartSockets;

implementation

{$REGION 'sockets'}
function WSAStartup(AVersion: Word; var AData: TSocketStartup): Integer; stdcall; external Winsock;
function socket(AFamily, AKind, AProtocol: Integer): TSocketHandle; stdcall; external Winsock;
function bind(ASocket: TSocketHandle; var AAddress: TSocketAddress; ALength: Integer): Integer; stdcall; external Winsock;
function listen(ASocket: TSocketHandle; ABacklog: Integer): Integer; stdcall; external Winsock;
function accept(ASocket: TSocketHandle; AAddress: Pointer; ALength: Pointer): TSocketHandle; stdcall; external Winsock;
function getsockname(ASocket: TSocketHandle; var AAddress: TSocketAddress; var ALength: Integer): Integer; stdcall; external Winsock;
function recv(ASocket: TSocketHandle; ABuffer: Pointer; ALength, AFlags: Integer): Integer; stdcall; external Winsock;
function send(ASocket: TSocketHandle; ABuffer: Pointer; ALength, AFlags: Integer): Integer; stdcall; external Winsock;
function closesocket(ASocket: TSocketHandle): Integer; stdcall; external Winsock;
function shutdown(ASocket: TSocketHandle; AHow: Integer): Integer; stdcall; external Winsock;
function ntohs(AValue: Word): Word; stdcall; external Winsock;
{$ENDREGION}

procedure StartSockets;
var
  Startup: TSocketStartup;
begin
  WSAStartup($0202, Startup);
end;

{$REGION 'MySQL'}
{ one MySQL packet: 3-byte length, sequence number, body }
function MySqlPacket(ASequence: Byte; const ABody: TBytes): TBytes;
begin
  Result := [Byte(Length(ABody)), Byte(Length(ABody) shr 8), Byte(Length(ABody) shr 16), ASequence] + ABody;
end;

{ the greeting (HandshakeV10) }
function GreetingPacket(AOffersTls: Boolean): TBytes;
const
  { CLIENT_LONG_PASSWORD, CONNECT_WITH_DB, PROTOCOL_41, TRANSACTIONS, SECURE_CONNECTION; MULTI_STATEMENTS,
    MULTI_RESULTS, PLUGIN_AUTH }
  CapabilitiesLow = $A209;
  CapabilitiesHigh = $000B;
begin
  var Low := CapabilitiesLow;
  if AOffersTls then
    Low := Low or ClientSsl;

  Result := MySqlPacket(0,
    [10] + TEncoding.ASCII.GetBytes('8.0.0-standin'#0) +
    [1, 0, 0, 0] +
    [1, 2, 3, 4, 5, 6, 7, 8, 0] +
    [Low and $FF, Low shr 8] +
    [45, 2, 0] +
    [CapabilitiesHigh and $FF, CapabilitiesHigh shr 8] +
    [21, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0] +
    [9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 0] +
    TEncoding.ASCII.GetBytes('mysql_native_password'#0));
end;

constructor TStandInSession.Create(AServer: TStandInServer; ASocket: TSocketHandle);
begin
  FServer := AServer;
  FSocket := ASocket;
  inherited Create(False);
end;

function TStandInSession.ReadExactly(ABuffer: Pointer; ACount: Integer): Boolean;
begin
  var Position := 0;
  while Position < ACount do
  begin
    var Received := recv(FSocket, PByte(ABuffer) + Position, ACount - Position, 0);
    if Received <= 0 then
      Exit(False);
    AtomicIncrement(FServer.FBytesReceived, Received);
    Inc(Position, Received);
  end;
  Result := True;
end;

procedure TStandInSession.SendBytes(const ABytes: TBytes);
begin
  if Length(ABytes) > 0 then
    send(FSocket, @ABytes[0], Length(ABytes), 0);
end;

procedure TStandInSession.Execute;
begin
  try
    Serve;
  finally
    { the client sees the end; the number stays taken until the server closes it, so nobody shuts down another's }
    shutdown(FSocket, 2);
    AtomicDecrement(FServer.FOpenSessions);
  end;
end;

procedure TStandInSession.Serve;
const
  OkPacket: array[0..6] of Byte = (0, 0, 0, 2, 0, 0, 0);
var
  Header: array[0..3] of Byte;
  Body: TBytes;
begin
  case FServer.FGreeting of
    grPlain, grOffersTls:
      SendBytes(GreetingPacket(FServer.FGreeting = grOffersTls));
    grPlainInPieces, grOffersTlsInPieces:
      begin
        { the cut falls inside the server's version, before the capabilities }
        var Whole := GreetingPacket(FServer.FGreeting = grOffersTlsInPieces);
        SendBytes(Copy(Whole, 0, 9));
        Sleep(300);
        SendBytes(Copy(Whole, 9, MaxInt));
      end;
    grRefusal:
      begin
        SendBytes(MySqlPacket(0, [$FF, $10, $04] + TEncoding.ASCII.GetBytes('Too many connections')));
        { whatever the client says after that is counted }
        ReadExactly(@Header[0], 4);
        Exit;
      end;
    grOldProtocol:
      SendBytes(MySqlPacket(0, [9] + TEncoding.ASCII.GetBytes('3.23.0-standin'#0) + [1, 0, 0, 0] +
        [1, 2, 3, 4, 5, 6, 7, 8, 0]));
  end;

  var LoggedIn := False;
  while True do
  begin
    if not ReadExactly(@Header[0], 4) then
      Exit;
    var Size := Integer(Header[0]) or (Integer(Header[1]) shl 8) or (Integer(Header[2]) shl 16);
    SetLength(Body, Size);
    if (Size > 0) and not ReadExactly(@Body[0], Size) then
      Exit;

    var Answer: TBytes;
    SetLength(Answer, Length(OkPacket));
    Move(OkPacket[0], Answer[0], Length(OkPacket));

    if not LoggedIn then
    begin
      { SSLRequest: capabilities, packet size, character set and 23 zeros, and no account name after them. This
        server cannot do the TLS handshake that follows: it reads the start of it and hangs up. }
      if Size = 32 then
      begin
        AtomicIncrement(FServer.FTlsRequests);
        if (Body[0] or (Integer(Body[1]) shl 8)) and ClientSsl <> 0 then
          AtomicIncrement(FServer.FTlsRequestsWithFlag);
        ReadExactly(@Header[0], 4);
        Exit;
      end;

      { the login, in the clear: whatever it says, OK }
      AtomicIncrement(FServer.FPlainLogins);
      LoggedIn := True;
      SendBytes(MySqlPacket(Header[3] + 1, Answer));
      Continue;
    end;

    { COM_QUIT }
    if (Size > 0) and (Body[0] = 1) then
      Exit;

    { COM_STMT_PREPARE: refused (error 1295) - the client asks for the server's version this way when it connects and
      goes on without it }
    if (Size > 0) and (Body[0] = $16) then
      SendBytes(MySqlPacket(1, [$FF, $0F, $05, Ord('#')] + TEncoding.ASCII.GetBytes('HY000no prepared statements here')))
    else
      SendBytes(MySqlPacket(1, Answer));
  end;
end;

constructor TStandInServer.Create(AGreeting: TGreeting; ALastByte: Byte);
var
  Address: TSocketAddress;
begin
  FGreeting := AGreeting;
  FListener := socket(2, 1, 6);
  if FListener = InvalidSocket then
    raise Exception.Create('socket failed');

  Address := Default(TSocketAddress);
  Address.Family := 2;
  Address.Address := (LoopbackAddress and $00FFFFFF) or (Cardinal(ALastByte) shl 24);
  var Size: Integer := SizeOf(Address);
  if (bind(FListener, Address, Size) <> 0) or (listen(FListener, 16) <> 0) or
    (getsockname(FListener, Address, Size) <> 0) then
    raise Exception.Create('The stand-in server could not listen');

  FPort := ntohs(Address.Port);
  inherited Create(False);
end;

destructor TStandInServer.Destroy;
begin
  Terminate;
  closesocket(FListener);
  { no session is made after the accepting thread has ended }
  WaitFor;
  for var Session in FSessions do
  begin
    shutdown(Session.FSocket, 2);
    Session.WaitFor;
    closesocket(Session.FSocket);
    Session.Free;
  end;
  inherited;
end;

procedure TStandInServer.Execute;
begin
  while not Terminated do
  begin
    var Client := accept(FListener, nil, nil);
    if Client = InvalidSocket then
      Break;

    AtomicIncrement(FOpenSessions);
    AtomicIncrement(FAccepted);
    FSessions := FSessions + [TStandInSession.Create(Self, Client)];
  end;
end;

procedure TStandInServer.Settle;
begin
  { a connection the client has just made may not be accepted yet }
  Sleep(50);
  for var I := 1 to 500 do
  begin
    if FOpenSessions = 0 then
      Exit;
    Sleep(10);
  end;
end;
{$ENDREGION}

{$REGION 'SQL Server'}
constructor TTdsServer.Create;
var
  Address: TSocketAddress;
begin
  FAsked := -1;
  FListener := socket(2, 1, 6);
  Address := Default(TSocketAddress);
  Address.Family := 2;
  Address.Address := LoopbackAddress;
  var Size: Integer := SizeOf(Address);
  if (FListener = InvalidSocket) or (bind(FListener, Address, Size) <> 0) or (listen(FListener, 16) <> 0) or
    (getsockname(FListener, Address, Size) <> 0) then
    raise Exception.Create('The stand-in SQL Server could not listen');

  FPort := ntohs(Address.Port);
  inherited Create(False);
end;

destructor TTdsServer.Destroy;
begin
  Terminate;
  closesocket(FListener);
  WaitFor;
  inherited;
end;

{ one TDS packet's body; empty when the client has gone }
function TTdsServer.ReadMessage(ASocket: TSocketHandle; out AKind: Byte): TBytes;

  function ReadExactly(ABuffer: PByte; ACount: Integer): Boolean;
  begin
    while ACount > 0 do
    begin
      var Received := recv(ASocket, ABuffer, ACount, 0);
      if Received <= 0 then
        Exit(False);
      Inc(ABuffer, Received);
      Dec(ACount, Received);
    end;
    Result := True;
  end;

var
  Header: array[0..7] of Byte;
begin
  Result := nil;
  AKind := 0;
  if not ReadExactly(@Header[0], 8) then
    Exit;

  AKind := Header[0];
  var Size := (Integer(Header[2]) shl 8 or Header[3]) - 8;
  if Size <= 0 then
    Exit;
  SetLength(Result, Size);
  if not ReadExactly(@Result[0], Size) then
    Result := nil;
end;

procedure TTdsServer.Execute;
var
  Kind: Byte;
begin
  while not Terminated do
  begin
    var Client := accept(FListener, nil, nil);
    if Client = InvalidSocket then
      Break;

    { the options: a token, the offset and the length of its value (big-endian), $FF ends them }
    var Body := ReadMessage(Client, Kind);
    var Position := 0;
    while (Kind = $12) and (Position + 4 < Length(Body)) and (Body[Position] <> $FF) do
    begin
      var Offset := Integer(Body[Position + 1]) shl 8 or Body[Position + 2];
      if (Body[Position] = 1) and (Offset < Length(Body)) then
        FAsked := Body[Offset];
      Inc(Position, 5);
    end;

    { version 15.0.2000, encryption not supported (2) }
    var Answer: TBytes := [4, 1, 0, 26, 0, 0, 1, 0, 0, 0, 11, 0, 6, 1, 0, 17, 0, 1, $FF, 15, 0, 7, 208, 0, 0, 2];
    send(Client, @Answer[0], Length(Answer), 0);
    ReadMessage(Client, Kind);
    if Kind = $10 then
      FPlainLogin := True;
    closesocket(Client);
  end;
end;
{$ENDREGION}

end.
