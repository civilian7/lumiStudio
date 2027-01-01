/// <summary>
///   The TCP connection of the direct Firebird link: blocking, for one reader, with sends from any thread.
/// </summary>
unit Data.Sql.Firebird.Socket;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs;
{$ENDREGION}

type
  /// <summary>Encrypts or decrypts what goes one way of a connection: every byte once, in order.</summary>
  TFirebirdStream = class
  public
    procedure Process(AData: PByte; ACount: Integer); virtual; abstract;
  end;

  /// <summary>A failure of the network: the connection is of no more use.</summary>
  EFirebirdSocketError = class(Exception);

  /// <summary>A connection to a server. Every failure raises <c>EFirebirdSocketError</c> with the system's words, an empty text when the server closed it.</summary>
  /// <remarks>One thread reads. <c>Send</c> may be called from several; <c>Cut</c> from any, at any time.</remarks>
  TFirebirdSocket = class
  private
    FHandle: NativeUInt;
    FSendLock: TCriticalSection;
    FBuffer: TBytes;
    FPosition: Integer;
    FFilled: Integer;
    FReader: TFirebirdStream;
    FWriter: TFirebirdStream;
    procedure Fill;
  public
    /// <summary>Connects to the first address of the host that answers.</summary>
    /// <param name="ATimeoutMs">For each address, and for each read until <c>SetReadLimit</c> says otherwise.</param>
    constructor Create(const AHost: string; APort, ATimeoutMs: Integer);
    destructor Destroy; override;
    /// <summary>Sends all of it, in one piece with regard to other threads. AData is changed when the line is encrypted.</summary>
    procedure Send(var AData: TBytes; ACount: Integer);
    procedure Read(ATarget: PByte; ACount: Integer);
    /// <summary>How long a read may wait. 0: without end.</summary>
    procedure SetReadLimit(AMilliseconds: Integer);
    /// <summary>Encrypts from here on. The streams belong to the socket.</summary>
    procedure Encrypt(AReader, AWriter: TFirebirdStream);
    /// <summary>Ends the connection under a thread that reads or sends, which then fails.</summary>
    procedure Cut;
  end;

implementation

{$IFDEF MSWINDOWS}
{$REGION 'uses'}
uses
  Win32.Networking.WinSock;
{$ENDREGION}
{$ENDIF}

const
  BadHandle = NativeUInt(not NativeUInt(0));
  BufferSize = 65536;

type
  PAddressInfo = ^TAddressInfo;
  TAddressInfo = record
    Flags, Family, Kind, Protocol: Integer;
    { Windows has a size_t here and the name before the address }
    {$IFDEF MSWINDOWS}
    AddressSize: NativeUInt;
    CanonName: Pointer;
    Address: Pointer;
    {$ELSE}
    AddressSize: Cardinal;
    Address: Pointer;
    CanonName: Pointer;
    {$ENDIF}
    Next: PAddressInfo;
  end;

  { struct pollfd }
  TPollItem = record
    {$IFDEF MSWINDOWS}
    Handle: NativeUInt;
    {$ELSE}
    Handle: Integer;
    {$ENDIF}
    Events, Found: SmallInt;
  end;

{$IFDEF MSWINDOWS}
const
  ws2 = 'ws2_32.dll';
  PollWrite = $10;
  TcpLevel = 6;
  NoDelay = 1;
  SocketLevel = $FFFF;
  KeepAlive = 8;
  ReceiveLimit = $1006;
  LastError = $1007;
  NoSignal = 0;
  Interrupted = 10004;
  InProgress = 10035;
  TimedOut = 10060;

function c_getaddrinfo(ANode, AService: PWideChar; AHints: PAddressInfo; out AResult: PAddressInfo): Integer; stdcall; external ws2 name 'GetAddrInfoW';
procedure c_freeaddrinfo(AInfo: PAddressInfo); stdcall; external ws2 name 'FreeAddrInfoW';
function c_socket(AFamily, AKind, AProtocol: Integer): NativeUInt; stdcall; external ws2 name 'socket';
function c_connect(AHandle: NativeUInt; AAddress: Pointer; ASize: Integer): Integer; stdcall; external ws2 name 'connect';
function c_recv(AHandle: NativeUInt; AData: Pointer; ACount, AFlags: Integer): Integer; stdcall; external ws2 name 'recv';
function c_send(AHandle: NativeUInt; AData: Pointer; ACount, AFlags: Integer): Integer; stdcall; external ws2 name 'send';
function c_setsockopt(AHandle: NativeUInt; ALevel, AName: Integer; AValue: Pointer; ASize: Integer): Integer; stdcall; external ws2 name 'setsockopt';
function c_getsockopt(AHandle: NativeUInt; ALevel, AName: Integer; AValue, ASize: Pointer): Integer; stdcall; external ws2 name 'getsockopt';
function c_poll(AItems: Pointer; ACount: Cardinal; ATimeout: Integer): Integer; stdcall; external ws2 name 'WSAPoll';
function c_shutdown(AHandle: NativeUInt; AHow: Integer): Integer; stdcall; external ws2 name 'shutdown';
function c_close(AHandle: NativeUInt): Integer; stdcall; external ws2 name 'closesocket';
function c_ioctl(AHandle: NativeUInt; ACommand: Integer; AValue: PCardinal): Integer; stdcall; external ws2 name 'ioctlsocket';

function ErrorNumber: Integer;
begin
  Result := Ord(WSAGetLastError);
end;

procedure SetBlocking(AHandle: NativeUInt; AOn: Boolean);
begin
  var Value: Cardinal := Ord(not AOn);
  { FIONBIO }
  c_ioctl(AHandle, Integer($8004667E), @Value);
end;

var
  IsStarted: Boolean;

procedure StartNetwork;
begin
  if IsStarted then
    Exit;
  { Windows counts the calls: once more by another thread does no harm }
  var Data: WSADATA;
  WSAStartup($0202, Data);
  IsStarted := True;
end;

{$ELSE}
const
  PollWrite = 4;
  TcpLevel = 6;
  NoDelay = 1;
  SocketLevel = 1;
  KeepAlive = 9;
  ReceiveLimit = 20;
  LastError = 4;
  { MSG_NOSIGNAL: a send to a closed connection is an error, not the end of the program }
  NoSignal = $4000;
  Interrupted = 4;
  InProgress = 115;
  { EAGAIN: what a read past its limit gives }
  TimedOut = 11;

function c_getaddrinfo(ANode, AService: PAnsiChar; AHints: PAddressInfo; out AResult: PAddressInfo): Integer; cdecl; external 'c' name 'getaddrinfo';
procedure c_freeaddrinfo(AInfo: PAddressInfo); cdecl; external 'c' name 'freeaddrinfo';
function c_gai_strerror(ACode: Integer): PAnsiChar; cdecl; external 'c' name 'gai_strerror';
function c_socket(AFamily, AKind, AProtocol: Integer): Integer; cdecl; external 'c' name 'socket';
function c_connect(AHandle: Integer; AAddress: Pointer; ASize: Cardinal): Integer; cdecl; external 'c' name 'connect';
function c_recv(AHandle: Integer; AData: Pointer; ACount: NativeUInt; AFlags: Integer): NativeInt; cdecl; external 'c' name 'recv';
function c_send(AHandle: Integer; AData: Pointer; ACount: NativeUInt; AFlags: Integer): NativeInt; cdecl; external 'c' name 'send';
function c_setsockopt(AHandle, ALevel, AName: Integer; AValue: Pointer; ASize: Cardinal): Integer; cdecl; external 'c' name 'setsockopt';
function c_getsockopt(AHandle, ALevel, AName: Integer; AValue, ASize: Pointer): Integer; cdecl; external 'c' name 'getsockopt';
function c_poll(AItems: Pointer; ACount: NativeUInt; ATimeout: Integer): Integer; cdecl; external 'c' name 'poll';
function c_shutdown(AHandle, AHow: Integer): Integer; cdecl; external 'c' name 'shutdown';
function c_close(AHandle: Integer): Integer; cdecl; external 'c' name 'close';
function c_ioctl(AHandle: Integer; ACommand: NativeUInt; AValue: Pointer): Integer; cdecl; external 'c' name 'ioctl';
function c_errno: PInteger; cdecl; external 'c' name '__errno_location';

function ErrorNumber: Integer;
begin
  Result := c_errno^;
end;

procedure SetBlocking(AHandle: NativeUInt; AOn: Boolean);
begin
  var Value: Integer := Ord(not AOn);
  { FIONBIO }
  c_ioctl(Integer(AHandle), $5421, @Value);
end;

procedure StartNetwork;
begin
end;
{$ENDIF}

procedure Fail(AError: Integer);
begin
  raise EFirebirdSocketError.Create(SysErrorMessage(AError));
end;

{ tries one address; 0 or the error }
function Connected(AInfo: PAddressInfo; ATimeoutMs: Integer; out AHandle: NativeUInt): Integer;
begin
  Result := 0;
  {$IFDEF MSWINDOWS}
  AHandle := c_socket(AInfo.Family, AInfo.Kind, AInfo.Protocol);
  {$ELSE}
  AHandle := NativeUInt(NativeInt(c_socket(AInfo.Family, AInfo.Kind, AInfo.Protocol)));
  {$ENDIF}
  if AHandle = BadHandle then
    Exit(ErrorNumber);

  SetBlocking(AHandle, False);
  if c_connect(AHandle, AInfo.Address, AInfo.AddressSize) <> 0 then
  begin
    Result := ErrorNumber;
    if Result = InProgress then
    begin
      var Item := Default(TPollItem);
      Item.Handle := AHandle;
      Item.Events := PollWrite;
      Result := TimedOut;
      if c_poll(@Item, 1, ATimeoutMs) > 0 then
      begin
        var Size: Integer := SizeOf(Result);
        c_getsockopt(AHandle, SocketLevel, LastError, @Result, @Size);
      end;
      {$IFNDEF MSWINDOWS}
      { "connection timed out" says more than "try again" }
      if Result = TimedOut then
        Result := 110;
      {$ENDIF}
    end;
  end;
  if Result <> 0 then
  begin
    c_close(AHandle);
    AHandle := BadHandle;
    Exit;
  end;
  SetBlocking(AHandle, True);
end;

constructor TFirebirdSocket.Create(const AHost: string; APort, ATimeoutMs: Integer);
begin
  inherited Create;
  FHandle := BadHandle;
  FSendLock := TCriticalSection.Create;
  SetLength(FBuffer, BufferSize);
  StartNetwork;

  var Host := AHost;
  if Host.StartsWith('[') and Host.EndsWith(']') then
    Host := Copy(Host, 2, Length(Host) - 2);
  var Hints := Default(TAddressInfo);
  { SOCK_STREAM }
  Hints.Kind := 1;
  Hints.Protocol := TcpLevel;
  var First: PAddressInfo := nil;
  {$IFDEF MSWINDOWS}
  var Failure := c_getaddrinfo(PWideChar(Host), PWideChar(IntToStr(APort)), @Hints, First);
  if Failure <> 0 then
    Fail(Failure);
  {$ELSE}
  var Failure := c_getaddrinfo(PAnsiChar(UTF8Encode(Host)), PAnsiChar(UTF8Encode(IntToStr(APort))), @Hints, First);
  if Failure <> 0 then
    raise EFirebirdSocketError.Create(string(AnsiString(c_gai_strerror(Failure))));
  {$ENDIF}
  try
    var Each := First;
    while Each <> nil do
    begin
      Failure := Connected(Each, ATimeoutMs, FHandle);
      if Failure = 0 then
        Break;
      Each := Each.Next;
    end;
  finally
    c_freeaddrinfo(First);
  end;
  if Failure <> 0 then
    Fail(Failure);

  var One: Integer := 1;
  c_setsockopt(FHandle, TcpLevel, NoDelay, @One, SizeOf(One));
  { a server that vanished is noticed though nothing is sent }
  c_setsockopt(FHandle, SocketLevel, KeepAlive, @One, SizeOf(One));
  SetReadLimit(ATimeoutMs);
end;

destructor TFirebirdSocket.Destroy;
begin
  if FHandle <> BadHandle then
    c_close(FHandle);
  FReader.Free;
  FWriter.Free;
  FSendLock.Free;
  inherited;
end;

procedure TFirebirdSocket.SetReadLimit(AMilliseconds: Integer);
begin
  {$IFDEF MSWINDOWS}
  c_setsockopt(FHandle, SocketLevel, ReceiveLimit, @AMilliseconds, SizeOf(AMilliseconds));
  {$ELSE}
  { struct timeval }
  var Limit: array[0..1] of Int64 := [AMilliseconds div 1000, AMilliseconds mod 1000 * 1000];
  c_setsockopt(FHandle, SocketLevel, ReceiveLimit, @Limit, SizeOf(Limit));
  {$ENDIF}
end;

procedure TFirebirdSocket.Encrypt(AReader, AWriter: TFirebirdStream);
begin
  FSendLock.Enter;
  try
    FReader := AReader;
    FWriter := AWriter;
  finally
    FSendLock.Leave;
  end;
end;

procedure TFirebirdSocket.Send(var AData: TBytes; ACount: Integer);
begin
  FSendLock.Enter;
  try
    if FWriter <> nil then
      FWriter.Process(PByte(AData), ACount);
    var Done := 0;
    while Done < ACount do
    begin
      var Count := Integer(c_send(FHandle, @AData[Done], ACount - Done, NoSignal));
      if Count < 0 then
      begin
        var Error := ErrorNumber;
        if Error = Interrupted then
          Continue;
        Fail(Error);
      end;
      Inc(Done, Count);
    end;
  finally
    FSendLock.Leave;
  end;
end;

procedure TFirebirdSocket.Fill;
begin
  FPosition := 0;
  FFilled := 0;
  while True do
  begin
    var Count := Integer(c_recv(FHandle, PByte(FBuffer), BufferSize, 0));
    if Count > 0 then
    begin
      if FReader <> nil then
        FReader.Process(PByte(FBuffer), Count);
      FFilled := Count;
      Exit;
    end;
    if Count = 0 then
      raise EFirebirdSocketError.Create('');
    var Error := ErrorNumber;
    if Error <> Interrupted then
      Fail(Error);
  end;
end;

procedure TFirebirdSocket.Read(ATarget: PByte; ACount: Integer);
begin
  while ACount > 0 do
  begin
    if FPosition = FFilled then
      Fill;
    var Count := FFilled - FPosition;
    if Count > ACount then
      Count := ACount;
    Move(FBuffer[FPosition], ATarget^, Count);
    Inc(FPosition, Count);
    Inc(ATarget, Count);
    Dec(ACount, Count);
  end;
end;

procedure TFirebirdSocket.Cut;
begin
  { both ways; a read that waits comes back }
  c_shutdown(FHandle, 2);
end;

end.
