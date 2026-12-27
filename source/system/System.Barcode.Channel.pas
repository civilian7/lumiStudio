unit System.Barcode.Channel;

{ The ways a scanner that is no keyboard reaches the PC: a serial port (also a virtual one of USB or Bluetooth), the
  network, and Windows' point of service scanners (System.Barcode.PosScanner). Each is listened to on a thread of its
  own; a device that is not there, or goes away, is no error but a state, and is met again by itself. TBarcodeScanner
  (Vcl.BarcodeScanner) uses these; a program without forms can do so itself. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  System.SerialPort,
  System.Barcode.Reader,
  System.Barcode.Scan,
  Winapi.Windows;
{$ENDREGION}

type
  { ccsClosed: not opened. ccsWaiting: the device is not there; StateText says why }
  TScanChannelState = (ccsClosed, ccsWaiting, ccsReady);

  { ADevice: which of several on one channel. AComplete: AData is a whole barcode, of AKind; otherwise it is as much as
    has come }
  TScanDataEvent = reference to procedure(const ADevice: string; const AData: TBytes; AComplete: Boolean;
    AKind: TBarcodeKind);

  { The events come on another thread, and none after Close }
  TScanChannel = class
  private
    FLock: TCriticalSection;
    FState: TScanChannelState;
    FStateText: string;
    FOnData: TScanDataEvent;
    FOnStateChange: TProc;
    function GetState: TScanChannelState;
    function GetStateText: string;
  protected
    procedure SetState(AState: TScanChannelState; const AText: string = '');
    procedure Arrived(const ADevice: string; const AData: TBytes; AComplete: Boolean = False;
      AKind: TBarcodeKind = bkUnknown);
  public
    constructor Create;
    destructor Destroy; override;
    { returns at once }
    procedure Open; virtual; abstract;
    procedure Close; virtual; abstract;
    property State: TScanChannelState read GetState;
    property StateText: string read GetStateText;
    property OnData: TScanDataEvent read FOnData write FOnData;
    property OnStateChange: TProc read FOnStateChange write FOnStateChange;
  end;

  { its thread }
  TThreadedChannel = class(TScanChannel)
  private
    FThread: TThread;
    FStop: THandle;
  protected
    procedure Listen; virtual; abstract;
    { True: Close was called }
    function  Stopped(AWaitMs: Cardinal = 0): Boolean;
    property  StopEvent: THandle read FStop;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Open; override;
    procedure Close; override;
  end;

  TSerialPortClass = class of TSerialPort;

  TSerialChannel = class(TScanChannel)
  private
    FPort: TSerialPort;
  public
    { APort is the channel's from now on }
    constructor Create(APort: TSerialPort);
    destructor Destroy; override;
    procedure Open; override;
    procedure Close; override;
  end;

  { '192.168.0.50:2005': a fixed scanner that waits to be connected to. AListens: scanners connect to this PC,
    ':5000' at any of its addresses }
  TNetworkChannel = class(TThreadedChannel)
  private
    FHost, FPort: string;
    FListens: Boolean;
    FBoundPort: Word;
    procedure Serve;
  protected
    procedure Listen; override;
  public
    { milliseconds between two tries }
    RetryDelay: Cardinal;
    constructor Create(const AAddress: string; AListens: Boolean);
    destructor Destroy; override;
    { of a listening one that was given port 0, for tests }
    property BoundPort: Word read FBoundPort;
  end;

  { Cuts what a device sends into barcodes. One ends with a carriage return, a line feed or ETX; what ends with none of
    them, after ScanSilence without a byte. STX before it is dropped }
  TScanLines = class
  private type
    TLine = class
      Bytes: TBytes;
      Time: Cardinal;
    end;
  private
    FLines: TObjectDictionary<string, TLine>;
  public
    constructor Create;
    destructor Destroy; override;
    function Add(const ADevice: string; const AData: TBytes; ANow: Cardinal): TArray<TBytes>;
    { a device whose silence was long enough, and its barcode. False: none }
    function Silent(ANow: Cardinal; out ADevice: string; out ALine: TBytes): Boolean;
    function Pending: Boolean;
  end;

const
  { milliseconds }
  ScanSilence = 250;
  { no barcode is so long: a device that sends without end is no scanner }
  MostScanBytes = 32768;

{ '192.168.0.50:2005', '[fe80::1]:2005', ':5000'. False: no port, or a host is missing where one is needed }
function ReadScannerAddress(const AAddress: string; AHostNeeded: Boolean; out AHost, APort: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Winapi.Winsock2;
{$ENDREGION}

{$REGION 'TScanChannel, TThreadedChannel'}

constructor TScanChannel.Create;
begin
  inherited;
  FLock := TCriticalSection.Create;
end;

destructor TScanChannel.Destroy;
begin
  FLock.Free;
  inherited;
end;

function TScanChannel.GetState: TScanChannelState;
begin
  FLock.Enter;
  Result := FState;
  FLock.Leave;
end;

function TScanChannel.GetStateText: string;
begin
  FLock.Enter;
  Result := FStateText;
  { another thread's copy may be let go meanwhile }
  UniqueString(Result);
  FLock.Leave;
end;

procedure TScanChannel.SetState(AState: TScanChannelState; const AText: string);
begin
  FLock.Enter;
  var Same := (FState = AState) and (FStateText = AText);
  FState := AState;
  FStateText := AText;
  FLock.Leave;
  if not Same and Assigned(FOnStateChange) then
    FOnStateChange();
end;

procedure TScanChannel.Arrived(const ADevice: string; const AData: TBytes; AComplete: Boolean; AKind: TBarcodeKind);
begin
  if Assigned(FOnData) then
    FOnData(ADevice, AData, AComplete, AKind);
end;

type
  TChannelThread = class(TThread)
  private
    FChannel: TThreadedChannel;
  protected
    procedure Execute; override;
  public
    constructor Create(AChannel: TThreadedChannel);
  end;

constructor TChannelThread.Create(AChannel: TThreadedChannel);
begin
  FChannel := AChannel;
  inherited Create(False);
end;

procedure TChannelThread.Execute;
begin
  FChannel.Listen;
end;

constructor TThreadedChannel.Create;
begin
  inherited;
  FStop := CreateEventW(nil, True, False, nil);
end;

destructor TThreadedChannel.Destroy;
begin
  Close;
  if FStop <> 0 then
    CloseHandle(FStop);
  inherited;
end;

procedure TThreadedChannel.Open;
begin
  if Assigned(FThread) then
    Exit;
  ResetEvent(FStop);
  FThread := TChannelThread.Create(Self);
end;

procedure TThreadedChannel.Close;
begin
  if not Assigned(FThread) then
    Exit;
  SetEvent(FStop);
  FThread.WaitFor;
  FreeAndNil(FThread);
  SetState(ccsClosed);
end;

function TThreadedChannel.Stopped(AWaitMs: Cardinal): Boolean;
begin
  Result := WaitForSingleObject(FStop, AWaitMs) = WAIT_OBJECT_0;
end;

{$ENDREGION}

{$REGION 'TSerialChannel'}

constructor TSerialChannel.Create(APort: TSerialPort);
begin
  inherited Create;
  FPort := APort;
  FPort.OnReceive :=
    procedure(const AData: TBytes)
    begin
      Arrived(FPort.PortName, AData);
    end;
  FPort.OnStateChange :=
    procedure
    const
      States: array[TSerialPortState] of TScanChannelState = (ccsClosed, ccsWaiting, ccsReady);
    begin
      SetState(States[FPort.State], FPort.StateText);
    end;
end;

destructor TSerialChannel.Destroy;
begin
  FPort.Free;
  inherited;
end;

procedure TSerialChannel.Open;
begin
  FPort.Open;
end;

procedure TSerialChannel.Close;
begin
  FPort.Close;
end;

{$ENDREGION}

{$REGION 'TNetworkChannel'}

function ReadScannerAddress(const AAddress: string; AHostNeeded: Boolean; out AHost, APort: string): Boolean;
begin
  var Address := AAddress.Trim;
  var Colon := Address.LastIndexOf(':');
  AHost := Address.Substring(0, Max(Colon, 0)).Trim;
  APort := Address.Substring(Colon + 1).Trim;
  if AHost.StartsWith('[') and AHost.EndsWith(']') then
    AHost := AHost.Substring(1, AHost.Length - 2)
  { a bare IPv6 address: its last part is no port }
  else if AHost.Contains(':') then
    Exit(False);
  var Number := StrToIntDef(APort, -1);
  Result := (Number >= Ord(AHostNeeded)) and (Number <= 65535) and ((AHost <> '') or not AHostNeeded);
end;

constructor TNetworkChannel.Create(const AAddress: string; AListens: Boolean);
begin
  inherited Create;
  RetryDelay := 2000;
  FListens := AListens;
  ReadScannerAddress(AAddress, not AListens, FHost, FPort);
  var Data := Default(WSADATA);
  WSAStartup($0202, Data);
end;

destructor TNetworkChannel.Destroy;
begin
  inherited;
  WSACleanup;
end;

procedure TNetworkChannel.Listen;
begin
  repeat
    Serve;
  until Stopped(RetryDelay);
end;

function PeerName(ASocket: TSocket): string;
begin
  var Peer := Default(SOCKADDR_STORAGE);
  var Size: Integer := SizeOf(Peer);
  var Host: array[0..63] of WideChar;
  if (getpeername(ASocket, PSOCKADDR(@Peer), @Size) = 0) and
    (GetNameInfoW(PSOCKADDR(@Peer), Size, @Host[0], Length(Host), nil, 0, NI_NUMERICHOST) = 0) then
    Result := PWideChar(@Host[0])
  else
    Result := '';
end;

{ a scanner whose cable was pulled says nothing: Windows asks after ten silent seconds }
procedure AskWhenSilent(ASocket: TSocket);
begin
  var Ask := Default(tcp_keepalive_);
  Ask.onoff := 1;
  Ask.keepalivetime := 10000;
  Ask.keepaliveinterval := 1000;
  var Count: Cardinal := 0;
  WSAIoctl(ASocket, SIO_KEEPALIVE_VALS, @Ask, SizeOf(Ask), nil, 0, Count, nil, nil);
end;

{ until the scanner is gone (listening: until the port is lost), or Close was called }
procedure TNetworkChannel.Serve;
const
  { more connect to one PC only by mistake }
  MostScanners = 64;
begin
  if not FListens and (FHost = '') then
  begin
    { ':5000' is an address to listen at }
    SetState(ccsWaiting, SysErrorMessage(Cardinal(WSAEDESTADDRREQ)));
    Exit;
  end;
  var Hints := Default(ADDRINFOW);
  Hints.ai_socktype := Integer(SOCK_STREAM);
  if FListens then
    Hints.ai_flags := AI_PASSIVE;
  { any address of this PC: of IPv4, as scanners have }
  if FListens and (FHost = '') then
    Hints.ai_family := Integer(AF_INET);
  var Found: PADDRINFOW := nil;
  var Error := GetAddrInfoW(if FHost = '' then nil else PWideChar(FHost), PWideChar(FPort), @Hints, @Found);
  if (Error <> 0) or not Assigned(Found) then
  begin
    SetState(ccsWaiting, SysErrorMessage(Error));
    Exit;
  end;

  var Sockets := TDictionary<TSocket, string>.Create;
  var Happened := WSACreateEvent;
  var Main := socket(Integer(Found^.ai_family), WINSOCK_SOCKET_TYPE(Found^.ai_socktype), Found^.ai_protocol);
  try
    var Fine := Main <> INVALID_SOCKET;
    if Fine and FListens then
    begin
      { another program must not listen at the same port and take the scans }
      var Alone: Integer := 1;
      setsockopt(Main, SOL_SOCKET, SO_EXCLUSIVEADDRUSE, PAnsiChar(@Alone), SizeOf(Alone));
      Fine := (WSAEventSelect(Main, Happened, FD_ACCEPT) = 0) and
        (bind(Main, PSOCKADDR(Found^.ai_addr), Found^.ai_addrlen) = 0) and (Winapi.Winsock2.listen(Main, 8) = 0);
      if Fine then
      begin
        var Bound := Default(SOCKADDR_STORAGE);
        var Size: Integer := SizeOf(Bound);
        getsockname(Main, PSOCKADDR(@Bound), @Size);
        { the port has the same place in IPv4's and IPv6's }
        FBoundPort := Swap(PWord(PByte(@Bound) + 2)^);
        SetState(ccsReady);
      end;
    end
    else if Fine then
    begin
      Fine := WSAEventSelect(Main, Happened, FD_CONNECT or FD_READ or FD_CLOSE) = 0;
      if Fine and (connect(Main, PSOCKADDR(Found^.ai_addr), Found^.ai_addrlen) <> 0) then
        Fine := Integer(WSAGetLastError) = Integer(WSAEWOULDBLOCK);
      Sockets.Add(Main, '');
    end;
    if not Fine then
    begin
      SetState(ccsWaiting, SysErrorMessage(Cardinal(WSAGetLastError)));
      Exit;
    end;

    var Buffer: array[0..4095] of Byte;
    var Waited: array[0..1] of THandle;
    Waited[0] := StopEvent;
    Waited[1] := THandle(Happened);
    while WaitForMultipleObjects(2, @Waited[0], False, INFINITE) = WAIT_OBJECT_0 + 1 do
    begin
      WSAResetEvent(Happened);
      var Events: WSANETWORKEVENTS;
      if FListens and (WSAEnumNetworkEvents(Main, 0, Events) = 0) and (Events.lNetworkEvents and FD_ACCEPT <> 0) then
      begin
        var Came := accept(Main);
        if Came <> INVALID_SOCKET then
          if Sockets.Count >= MostScanners then
            closesocket(Came)
          else
          begin
            AskWhenSilent(Came);
            WSAEventSelect(Came, Happened, FD_READ or FD_CLOSE);
            Sockets.Add(Came, PeerName(Came));
          end;
      end;

      for var Scanner in Sockets.Keys.ToArray do
      begin
        if WSAEnumNetworkEvents(Scanner, 0, Events) <> 0 then
          Continue;
        if Events.lNetworkEvents and FD_CONNECT <> 0 then
        begin
          if Events.iErrorCode[FD_CONNECT_BIT] <> 0 then
          begin
            SetState(ccsWaiting, SysErrorMessage(Cardinal(Events.iErrorCode[FD_CONNECT_BIT])));
            Exit;
          end;
          AskWhenSilent(Scanner);
          Sockets[Scanner] := FHost;
          SetState(ccsReady);
        end;
        if Events.lNetworkEvents and (FD_READ or FD_CLOSE) = 0 then
          Continue;

        { all there is: what comes before the end is still a scan }
        var Count := recv(Scanner, PAnsiChar(@Buffer[0]), SizeOf(Buffer), 0);
        while Count > 0 do
        begin
          var Data: TBytes;
          SetLength(Data, Count);
          Move(Buffer[0], Data[0], Count);
          Arrived(Sockets[Scanner], Data);
          if Stopped then
            Exit;
          Count := recv(Scanner, PAnsiChar(@Buffer[0]), SizeOf(Buffer), 0);
        end;
        var Reason := Integer(WSAGetLastError);
        if (Count < 0) and (Reason = Integer(WSAEWOULDBLOCK)) then
          Continue;

        { gone. A listening port waits for the next }
        if not FListens then
        begin
          SetState(ccsWaiting, SysErrorMessage(if Count = 0 then ERROR_GRACEFUL_DISCONNECT else Cardinal(Reason)));
          Exit;
        end;
        Sockets.Remove(Scanner);
        closesocket(Scanner);
      end;
    end;
  finally
    for var Scanner in Sockets.Keys do
      if Scanner <> Main then
        closesocket(Scanner);
    if Main <> INVALID_SOCKET then
      closesocket(Main);
    WSACloseEvent(Happened);
    Sockets.Free;
    FreeAddrInfoW(Found);
  end;
end;

{$ENDREGION}

{$REGION 'TScanLines'}

constructor TScanLines.Create;
begin
  inherited;
  FLines := TObjectDictionary<string, TLine>.Create([doOwnsValues]);
end;

destructor TScanLines.Destroy;
begin
  FLines.Free;
  inherited;
end;

function TScanLines.Pending: Boolean;
begin
  Result := FLines.Count > 0;
end;

function TScanLines.Add(const ADevice: string; const AData: TBytes; ANow: Cardinal): TArray<TBytes>;
const
  STX = 2;
  ETX = 3;
begin
  Result := nil;
  var Line: TLine;
  if not FLines.TryGetValue(ADevice, Line) then
  begin
    Line := TLine.Create;
    FLines.Add(ADevice, Line);
  end;
  Line.Time := ANow;
  for var Value in AData do
    if Value in [10, 13, ETX] then
    begin
      if Line.Bytes <> nil then
        Result := Result + [Line.Bytes];
      Line.Bytes := nil;
    end
    else if ((Value <> STX) or (Line.Bytes <> nil)) and (Length(Line.Bytes) < MostScanBytes) then
      Line.Bytes := Line.Bytes + [Value];
  if Line.Bytes = nil then
    FLines.Remove(ADevice);
end;

function TScanLines.Silent(ANow: Cardinal; out ADevice: string; out ALine: TBytes): Boolean;
begin
  for var Pair in FLines do
    if Integer(ANow - Pair.Value.Time) >= ScanSilence then
    begin
      ADevice := Pair.Key;
      ALine := Pair.Value.Bytes;
      FLines.Remove(ADevice);
      Exit(True);
    end;
  Result := False;
end;

{$ENDREGION}

end.
