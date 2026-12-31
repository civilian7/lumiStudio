unit TestSocket;

{ Blocking raw sockets for the tests: the peer that knows nothing of the library. Loopback only. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  TTestSocket = class
  strict private
    FSocket: NativeUInt;
  public
    constructor Dial(APort: Word; AIpv6: Boolean = False);
    /// <summary>한 주소군의 루프백에서만 듣는다(배타). 포트 0 이면 고른다.</summary>
    constructor Listen(APort: Word; AIpv6: Boolean = False);
    /// <summary>어디에도 붙지 않은 소켓.</summary>
    constructor Loose(AUdp: Boolean);
    /// <summary>받아들인 소켓을 맡는다.</summary>
    constructor Take(ASocket: NativeUInt);
    /// <summary>받아들인 소켓. 부른 쪽의 것이다.</summary>
    function AcceptSocket: NativeUInt;
    /// <summary>소켓을 넘겨주고 이 객체는 비운다.</summary>
    function HandOver: NativeUInt;
    function LocalPort: Word;
    destructor Destroy; override;
    /// <summary>모두 보낸다. 끊기면 거짓.</summary>
    function SendAll(const AData: TBytes; AStart: Integer = 0; ACount: Integer = -1): Boolean;
    /// <summary>한 번 읽는다. 0 은 끝, -1 은 오류, -2 는 시한.</summary>
    function Read(var ABuffer: TBytes; ATimeoutMs: Integer = 5000): Integer;
    /// <summary>ACount 바이트. 못 채우면 받은 만큼.</summary>
    function ReadExact(ACount: Integer; ATimeoutMs: Integer = 5000): TBytes;
    /// <summary>끝까지. AEnded 는 FIN 을 보았는가(시한이나 RST 면 거짓).</summary>
    function ReadToEnd(out AEnded: Boolean; ATimeoutMs: Integer = 5000): TBytes;
    procedure FinishSending;
    /// <summary>RST 로 끊는다.</summary>
    procedure Reset;
    procedure CloseNow;
  end;

implementation

type
  { sockaddr_in6; the IPv4 one is its first 16 bytes with the address in Flow }
  TNameBlock = packed record
    Family: Word;
    Port: Word;
    Flow: array[0..3] of Byte;
    Address: array[0..15] of Byte;
    Scope: Cardinal;
  end;

  TSocketSet = record
    Count: Cardinal;
    Sockets: array[0..63] of NativeUInt;
  end;

  TWaitTime = record
    Seconds: Integer;
    Micro: Integer;
  end;

  TLinger = packed record
    OnOff: Word;
    Seconds: Word;
  end;

{$IFDEF MSWINDOWS}
function t_startup(AVersion: Word; AData: Pointer): Integer; stdcall; external 'ws2_32.dll' name 'WSAStartup';
function t_socket(AFamily, AKind, AProtocol: Integer): NativeUInt; stdcall; external 'ws2_32.dll' name 'socket';
function t_connect(ASocket: NativeUInt; AName: Pointer; ASize: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'connect';
function t_send(ASocket: NativeUInt; AData: Pointer; ASize, AFlags: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'send';
function t_recv(ASocket: NativeUInt; AData: Pointer; ASize, AFlags: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'recv';
function t_select(ACount: Integer; AReads, AWrites, AErrors, ATime: Pointer): Integer; stdcall;
  external 'ws2_32.dll' name 'select';
function t_shutdown(ASocket: NativeUInt; AHow: Integer): Integer; stdcall; external 'ws2_32.dll' name 'shutdown';
function t_close(ASocket: NativeUInt): Integer; stdcall; external 'ws2_32.dll' name 'closesocket';
function t_setopt(ASocket: NativeUInt; ALevel, AOption: Integer; AValue: Pointer; ASize: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'setsockopt';
function t_bind(ASocket: NativeUInt; AName: Pointer; ASize: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'bind';
function t_listen(ASocket: NativeUInt; ACount: Integer): Integer; stdcall; external 'ws2_32.dll' name 'listen';
function t_accept(ASocket: NativeUInt; AName, ASize: Pointer): NativeUInt; stdcall;
  external 'ws2_32.dll' name 'accept';
function t_name(ASocket: NativeUInt; AName: Pointer; var ASize: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'getsockname';
function t_error: Integer; stdcall; external 'ws2_32.dll' name 'WSAGetLastError';
{$ELSE}
{$I TestSocket.Linux.inc}
{$ENDIF}

const
  NoSocket = NativeUInt(-1);

function Loopback(APort: Word; AIpv6: Boolean; out ASize: Integer): TNameBlock;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Port := Word((APort shl 8) or (APort shr 8));
  if AIpv6 then
  begin
    Result.Family := 23;
    Result.Address[15] := 1;
    ASize := 28;
  end
  else
  begin
    Result.Family := 2;
    Result.Flow[0] := 127;
    Result.Flow[3] := 1;
    ASize := 16;
  end;
end;

function NewSocket(AIpv6: Boolean): NativeUInt;
begin
  if AIpv6 then
    Result := t_socket(23, 1, 6)
  else
    Result := t_socket(2, 1, 6);
  if Result = NoSocket then
    raise Exception.CreateFmt('test socket: %d', [t_error]);
end;

constructor TTestSocket.Dial(APort: Word; AIpv6: Boolean);
var
  Size: Integer;
begin
  inherited Create;
  FSocket := NewSocket(AIpv6);
  var Block := Loopback(APort, AIpv6, Size);
  if t_connect(FSocket, @Block, Size) <> 0 then
    raise Exception.CreateFmt('test connect to %d: %d', [APort, t_error]);
end;

constructor TTestSocket.Listen(APort: Word; AIpv6: Boolean);
var
  Size: Integer;
begin
  inherited Create;
  FSocket := NewSocket(AIpv6);
  var Exclusive: Integer := 1;
  t_setopt(FSocket, $FFFF, not 4, @Exclusive, SizeOf(Exclusive));
  var Block := Loopback(APort, AIpv6, Size);
  if (t_bind(FSocket, @Block, Size) <> 0) or (t_listen(FSocket, 200) <> 0) then
    raise Exception.CreateFmt('test listen on %d: %d', [APort, t_error]);
end;

constructor TTestSocket.Loose(AUdp: Boolean);
begin
  inherited Create;
  if AUdp then
    FSocket := t_socket(2, 2, 17)
  else
    FSocket := NewSocket(False);
end;

constructor TTestSocket.Take(ASocket: NativeUInt);
begin
  inherited Create;
  FSocket := ASocket;
end;

function TTestSocket.AcceptSocket: NativeUInt;
begin
  Result := t_accept(FSocket, nil, nil);
  if Result = NoSocket then
    raise Exception.CreateFmt('test accept: %d', [t_error]);
end;

function TTestSocket.HandOver: NativeUInt;
begin
  Result := FSocket;
  FSocket := NoSocket;
end;

function TTestSocket.LocalPort: Word;
var
  Block: TNameBlock;
begin
  var Size: Integer := SizeOf(Block);
  t_name(FSocket, @Block, Size);
  Result := Word((Block.Port shl 8) or (Block.Port shr 8));
end;

destructor TTestSocket.Destroy;
begin
  CloseNow;
  inherited;
end;

function TTestSocket.SendAll(const AData: TBytes; AStart, ACount: Integer): Boolean;
begin
  if ACount < 0 then
    ACount := Length(AData) - AStart;
  while ACount > 0 do
  begin
    var Sent := t_send(FSocket, @AData[AStart], ACount, 0);
    if Sent <= 0 then
      Exit(False);
    Inc(AStart, Sent);
    Dec(ACount, Sent);
  end;
  Result := True;
end;

function TTestSocket.Read(var ABuffer: TBytes; ATimeoutMs: Integer): Integer;
var
  Reads: TSocketSet;
  Time: TWaitTime;
begin
  Reads.Count := 1;
  Reads.Sockets[0] := FSocket;
  Time.Seconds := ATimeoutMs div 1000;
  Time.Micro := (ATimeoutMs mod 1000) * 1000;
  if t_select(0, @Reads, nil, nil, @Time) <> 1 then
    Exit(-2);
  Result := t_recv(FSocket, @ABuffer[0], Length(ABuffer), 0);
end;

function TTestSocket.ReadExact(ACount: Integer; ATimeoutMs: Integer): TBytes;
var
  Piece: TBytes;
begin
  Result := nil;
  var Until64 := GetTickCount64 + UInt64(ATimeoutMs);
  while Length(Result) < ACount do
  begin
    var Need := ACount - Length(Result);
    if Need > 65536 then
      Need := 65536;
    SetLength(Piece, Need);
    var Time := GetTickCount64;
    if Time >= Until64 then
      Exit;
    var Count := Read(Piece, Integer(Until64 - Time));
    if Count <= 0 then
      Exit;
    var Old := Length(Result);
    SetLength(Result, Old + Count);
    Move(Piece[0], Result[Old], Count);
  end;
end;

function TTestSocket.ReadToEnd(out AEnded: Boolean; ATimeoutMs: Integer): TBytes;
var
  Piece: TBytes;
begin
  Result := nil;
  SetLength(Piece, 65536);
  var Total := 0;
  while True do
  begin
    var Count := Read(Piece, ATimeoutMs);
    if Count <= 0 then
    begin
      AEnded := Count = 0;
      Break;
    end;
    if Total + Count > Length(Result) then
      SetLength(Result, (Total + Count) * 2);
    Move(Piece[0], Result[Total], Count);
    Inc(Total, Count);
  end;
  SetLength(Result, Total);
end;

procedure TTestSocket.FinishSending;
begin
  t_shutdown(FSocket, 1);
end;

procedure TTestSocket.Reset;
var
  Linger: TLinger;
begin
  Linger.OnOff := 1;
  Linger.Seconds := 0;
  t_setopt(FSocket, $FFFF, $80, @Linger, SizeOf(Linger));
  CloseNow;
end;

procedure TTestSocket.CloseNow;
begin
  if FSocket <> NoSocket then
    t_close(FSocket);
  FSocket := NoSocket;
end;

{$IFDEF MSWINDOWS}
var
  StartData: array[0..511] of Byte;

initialization
  t_startup($0202, @StartData[0]);
{$ENDIF}

end.
