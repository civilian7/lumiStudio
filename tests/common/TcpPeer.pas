{ The other end of a TCP connection on 127.0.0.1: a fixed scanner in tests. }
unit TcpPeer;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.Windows,
  Winapi.Winsock2;
{$ENDREGION}

type
  TTcpPeer = class
  private
    FListening, FSocket: TSocket;
    FPort: Word;
  public
    { a scanner that waits to be connected to, at Port }
    constructor CreateListening(APort: Word = 0);
    { a scanner that connects }
    constructor CreateConnected(APort: Word);
    destructor Destroy; override;
    { the program has connected }
    function  Met(ATimeoutMs: Cardinal = 5000): Boolean;
    procedure Send(const AText: RawByteString);
    { the connection ends, the port stays }
    procedure HangUp;
    property Port: Word read FPort;
  end;

implementation

function LocalAddress(APort: Word): SOCKADDR_IN;
begin
  Result := Default(SOCKADDR_IN);
  Result.sin_family := AF_INET;
  Result.sin_port := htons(APort);
  Result.sin_addr.S_un.S_addr := htonl($7F000001);
end;

procedure Check(AFine: Boolean);
begin
  if not AFine then
    raise EOSError.Create(SysErrorMessage(Cardinal(WSAGetLastError)));
end;

constructor TTcpPeer.CreateListening(APort: Word);
begin
  inherited Create;
  var Data := Default(WSADATA);
  WSAStartup($0202, Data);
  FSocket := INVALID_SOCKET;
  FListening := socket(Integer(AF_INET), SOCK_STREAM, 0);
  var Address := LocalAddress(APort);
  Check(bind(FListening, PSOCKADDR(@Address), SizeOf(Address)) = 0);
  Check(listen(FListening, 5) = 0);
  var Size: Integer := SizeOf(Address);
  getsockname(FListening, PSOCKADDR(@Address), @Size);
  FPort := htons(Address.sin_port);
end;

constructor TTcpPeer.CreateConnected(APort: Word);
begin
  inherited Create;
  var Data := Default(WSADATA);
  WSAStartup($0202, Data);
  FListening := INVALID_SOCKET;
  FPort := APort;
  FSocket := socket(Integer(AF_INET), SOCK_STREAM, 0);
  var Address := LocalAddress(APort);
  Check(connect(FSocket, PSOCKADDR(@Address), SizeOf(Address)) = 0);
end;

destructor TTcpPeer.Destroy;
begin
  HangUp;
  if FListening <> INVALID_SOCKET then
    closesocket(FListening);
  WSACleanup;
  inherited;
end;

function TTcpPeer.Met(ATimeoutMs: Cardinal): Boolean;
begin
  { accept does not wait }
  var Now: Cardinal := 1;
  ioctlsocket(FListening, Integer(FIONBIO), @Now);
  var EndTime := GetTickCount64 + ATimeoutMs;
  repeat
    FSocket := accept(FListening);
    if FSocket <> INVALID_SOCKET then
      Exit(True);
    Sleep(5);
  until GetTickCount64 > EndTime;
  Result := False;
end;

procedure TTcpPeer.Send(const AText: RawByteString);
begin
  Check(Winapi.Winsock2.send(FSocket, PAnsiChar(AText), Length(AText), 0) = Length(AText));
end;

procedure TTcpPeer.HangUp;
begin
  if FSocket <> INVALID_SOCKET then
    closesocket(FSocket);
  FSocket := INVALID_SOCKET;
end;

end.
