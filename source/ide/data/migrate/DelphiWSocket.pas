unit DelphiWSocket;

{ TWSocket for a converted project that used the ICS library: a TCP socket whose events come as window messages, on the
  thread that made it, in the order that library has them. lumi migrate puts the unit into the project; it is the
  project's from then on. Written anew for lumi: none of the library's code is in it.

  - Connect does not wait. OnSessionConnected says how it ended; one that failed is closed, and OnSessionClosed follows.
  - OnDataAvailable comes while there is something to read; what is not read then is thrown away when it says False.
  - Send keeps what the network does not take at once; OnDataSent comes when all of it is out.
  - A socket given to Dup (or HSocket), as Accept returns it, is this one's from then on.

  Not here: UDP, SOCKS and HTTP proxies, TLS, LineMode, multicast, sockets on threads of their own, TWSocketServer. New
  code has Net.TcpClient and Net.Socket. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows, Winapi.Messages, export Winapi.WinSock, System.Classes, System.SysUtils, System.Generics.Collections;
{$ENDREGION}

type
  ESocketException = class(Exception)
  public
    ErrorCode: Integer;
  end;

  TSocketState = (wsInvalidState, wsOpened, wsBound, wsConnecting, wsSocksConnected, wsConnected, wsAccepting, wsListening, wsClosed);
  TSocketLingerOnOff = (wsLingerOff, wsLingerOn, wsLingerNoSet);
  TSocketKeepAliveOnOff = (wsKeepAliveOff, wsKeepAliveOnCustom, wsKeepAliveOnSystem);
  TWSocketOption = (wsoNoReceiveLoop, wsoTcpNoDelay, wsoSIO_RCVALL, wsoNoHttp10Tunnel);
  TWSocketOptions = set of TWSocketOption;

  TDataAvailable = procedure(Sender: TObject; ErrCode: Word) of object;
  TDataSent = procedure(Sender: TObject; ErrCode: Word) of object;
  TSessionClosed = procedure(Sender: TObject; ErrCode: Word) of object;
  TSessionAvailable = procedure(Sender: TObject; ErrCode: Word) of object;
  TSessionConnected = procedure(Sender: TObject; ErrCode: Word) of object;
  TChangeState = procedure(Sender: TObject; OldState, NewState: TSocketState) of object;
  TIcsBgExceptionEvent = procedure(Sender: TObject; E: Exception; var CanClose: Boolean) of object;
  TBgExceptionEvent = TIcsBgExceptionEvent;

  TIcsWndControl = class;

  { hands out the numbers of a control's messages }
  TIcsWndHandler = class
  private
    FLast: UINT;
  public
    function AllocateMsgHandler(AControl: TIcsWndControl): UINT;
    procedure UnregisterMessage(var AMessage: UINT);
  end;

  { a component with a window nobody sees, for its messages }
  TIcsWndControl = class(TComponent)
  private
    FHandle: HWND;
    FOnBgException: TIcsBgExceptionEvent;
    FReleaseMessage: UINT;
    function GetHandle: HWND;
  protected
    FWndHandler: TIcsWndHandler;
    procedure AbortComponent; virtual;
    { a descendant with messages of its own: these three and WndProc }
    procedure AllocateMsgHandlers; virtual;
    procedure FreeMsgHandlers; virtual;
    function MsgHandlersCount: Integer; virtual;
    procedure HandleBackGroundException(E: Exception); virtual;
    procedure WndProc(var MsgRec: TMessage); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { frees the component when the message it is in has ended }
    procedure Release; virtual;
    property Handle: HWND read GetHandle;
    property WndHandler: TIcsWndHandler read FWndHandler;
    { an exception out of an event; without it the application shows it. CanClose: the connection is given up }
    property OnBgException: TIcsBgExceptionEvent read FOnBgException write FOnBgException;
  end;

  TCustomWSocket = class(TIcsWndControl)
  private
    FSocket: TSocket;
    FState: TSocketState;
    FAddr, FPort, FProto: string;
    FComponentOptions: TWSocketOptions;
    FKeepAliveOnOff: TSocketKeepAliveOnOff;
    FKeepAliveTime, FKeepAliveInterval: Integer;
    FLingerOnOff: TSocketLingerOnOff;
    FLingerTimeout, FListenBacklog, FLastError: Integer;
    FSocketMessage, FCloseMessage: UINT;
    FIsCloseTold, FHasRead: Boolean;
    { what is still to be sent; the first one from FSent on }
    FUnsent: TQueue<TBytes>;
    FSent: Integer;
    FOnChangeState: TChangeState;
    FOnDataAvailable: TDataAvailable;
    FOnDataSent: TDataSent;
    FOnError: TNotifyEvent;
    FOnSessionAvailable: TSessionAvailable;
    FOnSessionClosed: TSessionClosed;
    FOnSessionConnected: TSessionConnected;
    procedure ChangeState(ANew: TSocketState);
    procedure SocketFailed(const AWhat: string; AError: Integer);
    { the socket goes, and nothing is told }
    procedure DropSocket;
    procedure OpenSocket;
    function AddressOf(const AHost, APort: string): TSockAddr;
    procedure ApplyOptions;
    procedure WatchFor(AEvents: Integer);
    procedure CloseSocketNow(AIsGraceful: Boolean; AError: Word);
    procedure ReadAvailable(AIsLoop: Boolean);
    procedure SendWaiting;
    procedure HandleSocketMessage(AEvent, AError: Word);
    procedure SetSocket(ASocket: TSocket);
    function GetAllSent: Boolean;
  protected
    procedure AbortComponent; override;
    procedure AllocateMsgHandlers; override;
    procedure FreeMsgHandlers; override;
    function MsgHandlersCount: Integer; override;
    procedure WndProc(var MsgRec: TMessage); override;
    { False: nobody read, what there is may go }
    function TriggerDataAvailable(ErrCode: Word): Boolean; virtual;
    procedure TriggerDataSent(ErrCode: Word); virtual;
    procedure TriggerSessionAvailable(ErrCode: Word); virtual;
    procedure TriggerSessionClosed(ErrCode: Word); virtual;
    procedure TriggerSessionConnected(ErrCode: Word); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Connect; virtual;
    procedure Listen; virtual;
    function Accept: TSocket; virtual;
    procedure Dup(ASocket: TSocket); virtual;
    procedure Close; virtual;
    { Close after the message that is being handled }
    procedure CloseDelayed; virtual;
    procedure Abort; virtual;
    procedure Shutdown(AHow: Integer); virtual;
    { -1 when there is nothing to read }
    function Receive(ABuffer: Pointer; ASize: Integer): Integer; virtual;
    function ReceiveStrA: AnsiString; virtual;
    function ReceiveStr: string; virtual;
    function Send(AData: Pointer; ALength: Integer): Integer; overload; virtual;
    function Send(const AData: TBytes): Integer; overload;
    function SendStr(const AText: RawByteString): Integer; overload; virtual;
    function SendStr(const AText: string): Integer; overload; virtual;
    function GetPeerAddr: string; virtual;
    function GetPeerPort: string; virtual;
    { the port this end has }
    function GetXPort: string; virtual;
    property HSocket: TSocket read FSocket write SetSocket;
    property State: TSocketState read FState;
    property LastError: Integer read FLastError;
    property PeerAddr: string read GetPeerAddr;
    property PeerPort: string read GetPeerPort;
    property AllSent: Boolean read GetAllSent;
    property Addr: string read FAddr write FAddr;
    property Port: string read FPort write FPort;
    property Proto: string read FProto write FProto;
    property ComponentOptions: TWSocketOptions read FComponentOptions write FComponentOptions default [];
    property KeepAliveOnOff: TSocketKeepAliveOnOff read FKeepAliveOnOff write FKeepAliveOnOff default wsKeepAliveOff;
    { milliseconds, for wsKeepAliveOnCustom }
    property KeepAliveTime: Integer read FKeepAliveTime write FKeepAliveTime default 0;
    property KeepAliveInterval: Integer read FKeepAliveInterval write FKeepAliveInterval default 0;
    { on with a timeout of 0, as that library has it: Close does not wait, and what is not sent is lost }
    property LingerOnOff: TSocketLingerOnOff read FLingerOnOff write FLingerOnOff default wsLingerOn;
    property LingerTimeout: Integer read FLingerTimeout write FLingerTimeout default 0;
    property ListenBacklog: Integer read FListenBacklog write FListenBacklog default 5;
    property OnChangeState: TChangeState read FOnChangeState write FOnChangeState;
    property OnDataAvailable: TDataAvailable read FOnDataAvailable write FOnDataAvailable;
    property OnDataSent: TDataSent read FOnDataSent write FOnDataSent;
    { in place of an ESocketException; LastError says what }
    property OnError: TNotifyEvent read FOnError write FOnError;
    property OnSessionAvailable: TSessionAvailable read FOnSessionAvailable write FOnSessionAvailable;
    property OnSessionClosed: TSessionClosed read FOnSessionClosed write FOnSessionClosed;
    property OnSessionConnected: TSessionConnected read FOnSessionConnected write FOnSessionConnected;
  end;

  TWSocket = class(TCustomWSocket)
  published
    property Addr;
    property Port;
    property Proto;
    property ComponentOptions;
    property KeepAliveOnOff;
    property KeepAliveTime;
    property KeepAliveInterval;
    property LingerOnOff;
    property LingerTimeout;
    property ListenBacklog;
    property OnBgException;
    property OnChangeState;
    property OnDataAvailable;
    property OnDataSent;
    property OnError;
    property OnSessionAvailable;
    property OnSessionClosed;
    property OnSessionConnected;
  end;

function WSocket_closesocket(ASocket: TSocket): Integer;
function WSocketErrorDesc(AError: Integer): string;
function _IntToStr(AValue: Integer): string;

implementation

var
  IsStarted: Boolean = False;

procedure StartSockets;
begin
  if IsStarted then
    Exit;
  var Data: TWSAData;
  var Error := WSAStartup($0202, Data);
  if Error <> 0 then
    raise ESocketException.Create('WSAStartup: ' + WSocketErrorDesc(Error));
  IsStarted := True;
end;

function WSocket_closesocket(ASocket: TSocket): Integer;
begin
  Result := closesocket(ASocket);
end;

function WSocketErrorDesc(AError: Integer): string;
begin
  Result := if AError = 0 then 'No Error' else SysErrorMessage(AError);
end;

function _IntToStr(AValue: Integer): string;
begin
  Result := IntToStr(AValue);
end;

{ TIcsWndHandler }

function TIcsWndHandler.AllocateMsgHandler(AControl: TIcsWndControl): UINT;
begin
  if FLast = 0 then
    FLast := WM_USER;
  Inc(FLast);
  Result := FLast;
end;

procedure TIcsWndHandler.UnregisterMessage(var AMessage: UINT);
begin
  AMessage := WM_NULL;
end;

{ TIcsWndControl }

constructor TIcsWndControl.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FWndHandler := TIcsWndHandler.Create;
  AllocateMsgHandlers;
end;

destructor TIcsWndControl.Destroy;
begin
  if FHandle <> 0 then
    DeallocateHWnd(FHandle);
  FHandle := 0;
  if Assigned(FWndHandler) then
    FreeMsgHandlers;
  FreeAndNil(FWndHandler);
  inherited;
end;

function TIcsWndControl.GetHandle: HWND;
begin
  if (FHandle = 0) and not (csDestroying in ComponentState) then
    FHandle := AllocateHWnd(WndProc);
  Result := FHandle;
end;

procedure TIcsWndControl.AbortComponent;
begin
end;

procedure TIcsWndControl.AllocateMsgHandlers;
begin
  FReleaseMessage := FWndHandler.AllocateMsgHandler(Self);
end;

procedure TIcsWndControl.FreeMsgHandlers;
begin
  FWndHandler.UnregisterMessage(FReleaseMessage);
end;

function TIcsWndControl.MsgHandlersCount: Integer;
begin
  Result := 1;
end;

procedure TIcsWndControl.HandleBackGroundException(E: Exception);
begin
  var CanClose := True;
  if Assigned(FOnBgException) then
    FOnBgException(Self, E, CanClose)
  else if Assigned(ApplicationHandleException) then
    ApplicationHandleException(Self);
  if CanClose then
    AbortComponent;
end;

procedure TIcsWndControl.Release;
begin
  PostMessage(Handle, FReleaseMessage, 0, 0);
end;

procedure TIcsWndControl.WndProc(var MsgRec: TMessage);
begin
  if (MsgRec.Msg = FReleaseMessage) and (MsgRec.Msg <> WM_NULL) then
    Free
  else
    MsgRec.Result := DefWindowProc(FHandle, MsgRec.Msg, MsgRec.WParam, MsgRec.LParam);
end;

{ TCustomWSocket }

constructor TCustomWSocket.Create(AOwner: TComponent);
begin
  FSocket := INVALID_SOCKET;
  FState := wsClosed;
  FUnsent := TQueue<TBytes>.Create;
  FProto := 'tcp';
  FLingerOnOff := wsLingerOn;
  FListenBacklog := 5;
  inherited Create(AOwner);
end;

destructor TCustomWSocket.Destroy;
begin
  DropSocket;
  FreeAndNil(FUnsent);
  inherited;
end;

procedure TCustomWSocket.AbortComponent;
begin
  Abort;
end;

procedure TCustomWSocket.AllocateMsgHandlers;
begin
  inherited;
  FSocketMessage := FWndHandler.AllocateMsgHandler(Self);
  FCloseMessage := FWndHandler.AllocateMsgHandler(Self);
end;

procedure TCustomWSocket.FreeMsgHandlers;
begin
  FWndHandler.UnregisterMessage(FSocketMessage);
  FWndHandler.UnregisterMessage(FCloseMessage);
  inherited;
end;

function TCustomWSocket.MsgHandlersCount: Integer;
begin
  Result := inherited MsgHandlersCount + 2;
end;

procedure TCustomWSocket.ChangeState(ANew: TSocketState);
begin
  var Old := FState;
  if Old = ANew then
    Exit;
  FState := ANew;
  if Assigned(FOnChangeState) and not (csDestroying in ComponentState) then
    FOnChangeState(Self, Old, ANew);
end;

procedure TCustomWSocket.SocketFailed(const AWhat: string; AError: Integer);
begin
  FLastError := AError;
  if Assigned(FOnError) then
  begin
    FOnError(Self);
    Exit;
  end;
  var Error := ESocketException.CreateFmt('%s: %s (%d)', [AWhat, WSocketErrorDesc(AError), AError]);
  Error.ErrorCode := AError;
  raise Error;
end;

procedure TCustomWSocket.DropSocket;
begin
  if FSocket <> INVALID_SOCKET then
    closesocket(FSocket);
  FSocket := INVALID_SOCKET;
  if Assigned(FUnsent) then
    FUnsent.Clear;
  FSent := 0;
end;

procedure TCustomWSocket.OpenSocket;
begin
  if FState <> wsClosed then
    raise ESocketException.Create('The socket is in use: close it first');
  if not SameText(FProto, 'tcp') and (FProto <> '6') then
    raise ESocketException.CreateFmt('DelphiWSocket has TCP only, not "%s"', [FProto]);
  StartSockets;
  DropSocket;
  FIsCloseTold := False;
  FLastError := 0;
  FSocket := socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if FSocket = INVALID_SOCKET then
  begin
    SocketFailed('socket', WSAGetLastError);
    System.SysUtils.Abort;
  end;
  ChangeState(wsOpened);
end;

{ a name is looked up while the program waits, as that library does it }
function TCustomWSocket.AddressOf(const AHost, APort: string): TSockAddr;
begin
  Result := Default(TSockAddr);
  Result.sin_family := AF_INET;
  var Number := 0;
  if TryStrToInt(Trim(APort), Number) then
    Result.sin_port := htons(Word(Number))
  else
  begin
    var Service := getservbyname(PAnsiChar(AnsiString(Trim(APort))), 'tcp');
    if Service = nil then
      raise ESocketException.CreateFmt('No such port: "%s"', [APort]);
    Result.sin_port := Word(Service.s_port);
  end;
  var Host := AnsiString(Trim(AHost));
  if Host = '' then
    raise ESocketException.Create('Addr is empty');
  Result.sin_addr.S_addr := inet_addr(PAnsiChar(Host));
  if (Result.sin_addr.S_addr <> INADDR_NONE) or (Host = '255.255.255.255') then
    Exit;
  var Found := gethostbyname(PAnsiChar(Host));
  if (Found = nil) or (Found.h_addr = nil) or (Found.h_addr^ = nil) then
  begin
    var Error := ESocketException.CreateFmt('No address for "%s": %s', [AHost, WSocketErrorDesc(WSAGetLastError)]);
    Error.ErrorCode := WSAGetLastError;
    raise Error;
  end;
  Move(Found.h_addr^^, Result.sin_addr, SizeOf(Result.sin_addr));
end;

procedure TCustomWSocket.ApplyOptions;
type
  TKeepAlive = packed record
    IsOn, Time, Interval: Cardinal;
  end;
  TLingerValue = packed record
    IsOn, Seconds: Word;
  end;
begin
  if wsoTcpNoDelay in FComponentOptions then
  begin
    var IsOn: Integer := 1;
    setsockopt(FSocket, IPPROTO_TCP, TCP_NODELAY, PAnsiChar(@IsOn), SizeOf(IsOn));
  end;
  if FLingerOnOff <> wsLingerNoSet then
  begin
    var Linger := Default(TLingerValue);
    Linger.IsOn := Ord(FLingerOnOff = wsLingerOn);
    Linger.Seconds := Word(FLingerTimeout);
    setsockopt(FSocket, SOL_SOCKET, SO_LINGER, PAnsiChar(@Linger), SizeOf(Linger));
  end;
  if FKeepAliveOnOff <> wsKeepAliveOff then
  begin
    var IsOn: Integer := 1;
    setsockopt(FSocket, SOL_SOCKET, SO_KEEPALIVE, PAnsiChar(@IsOn), SizeOf(IsOn));
  end;
  if FKeepAliveOnOff = wsKeepAliveOnCustom then
  begin
    var Values := Default(TKeepAlive);
    Values.IsOn := 1;
    Values.Time := Cardinal(FKeepAliveTime);
    Values.Interval := Cardinal(FKeepAliveInterval);
    var Got: Cardinal := 0;
    { SIO_KEEPALIVE_VALS }
    WSAIoctl(FSocket, $98000004, @Values, SizeOf(Values), nil, 0, @Got, nil, nil);
  end;
end;

procedure TCustomWSocket.WatchFor(AEvents: Integer);
begin
  if WSAAsyncSelect(FSocket, Handle, FSocketMessage, AEvents) <> 0 then
    SocketFailed('WSAAsyncSelect', WSAGetLastError);
end;

procedure TCustomWSocket.Connect;
begin
  OpenSocket;
  try
    var Target := AddressOf(FAddr, FPort);
    ApplyOptions;
    WatchFor(FD_READ or FD_WRITE or FD_CLOSE or FD_CONNECT);
    ChangeState(wsConnecting);
    if Winapi.WinSock.connect(FSocket, Target, SizeOf(Target)) <> 0 then
    begin
      var Error := WSAGetLastError;
      if Error <> WSAEWOULDBLOCK then
        SocketFailed('connect', Error);
    end;
  except
    DropSocket;
    ChangeState(wsClosed);
    raise;
  end;
end;

procedure TCustomWSocket.Listen;
begin
  OpenSocket;
  try
    var Target := AddressOf(FAddr, FPort);
    if bind(FSocket, Target, SizeOf(Target)) <> 0 then
    begin
      SocketFailed('bind', WSAGetLastError);
      System.SysUtils.Abort;
    end;
    ChangeState(wsBound);
    WatchFor(FD_ACCEPT or FD_CLOSE);
    if Winapi.WinSock.listen(FSocket, FListenBacklog) <> 0 then
    begin
      SocketFailed('listen', WSAGetLastError);
      System.SysUtils.Abort;
    end;
    ChangeState(wsListening);
  except
    on E: Exception do
    begin
      DropSocket;
      ChangeState(wsClosed);
      { OnError has been told }
      if not (E is EAbort) then
        raise;
    end;
  end;
end;

function TCustomWSocket.Accept: TSocket;
begin
  Result := INVALID_SOCKET;
  if FState <> wsListening then
  begin
    SocketFailed('accept: not listening', WSAEINVAL);
    Exit;
  end;
  var Peer := Default(TSockAddr);
  var Size: Integer := SizeOf(Peer);
  Result := Win32.Networking.WinSock.accept(FSocket, @Peer, @Size);
  if Result = INVALID_SOCKET then
    SocketFailed('accept', WSAGetLastError);
end;

procedure TCustomWSocket.Dup(ASocket: TSocket);
begin
  if (ASocket = 0) or (ASocket = INVALID_SOCKET) then
  begin
    SocketFailed('Dup', WSAEINVAL);
    Exit;
  end;
  StartSockets;
  DropSocket;
  ChangeState(wsClosed);
  FIsCloseTold := False;
  FSocket := ASocket;
  ApplyOptions;
  WatchFor(FD_READ or FD_WRITE or FD_CLOSE);
  ChangeState(wsConnected);
end;

procedure TCustomWSocket.SetSocket(ASocket: TSocket);
begin
  Dup(ASocket);
end;

function TCustomWSocket.GetAllSent: Boolean;
begin
  Result := FUnsent.Count = 0;
end;

procedure TCustomWSocket.CloseSocketNow(AIsGraceful: Boolean; AError: Word);
begin
  if FState = wsClosed then
    Exit;
  if AIsGraceful and (FSocket <> INVALID_SOCKET) then
    Winapi.WinSock.shutdown(FSocket, 1);
  DropSocket;
  ChangeState(wsClosed);
  if not FIsCloseTold and not (csDestroying in ComponentState) then
  begin
    FIsCloseTold := True;
    TriggerSessionClosed(AError);
  end;
end;

procedure TCustomWSocket.Close;
begin
  CloseSocketNow(True, 0);
end;

procedure TCustomWSocket.CloseDelayed;
begin
  PostMessage(Handle, FCloseMessage, 0, 0);
end;

procedure TCustomWSocket.Abort;
begin
  if (FState = wsConnected) and (FSocket <> INVALID_SOCKET) then
  begin
    { the system goes on with what it has taken already }
    var Linger: Cardinal := 0;
    setsockopt(FSocket, SOL_SOCKET, SO_LINGER, PAnsiChar(@Linger), SizeOf(Linger));
  end;
  CloseSocketNow(False, 0);
end;

procedure TCustomWSocket.Shutdown(AHow: Integer);
begin
  if FSocket <> INVALID_SOCKET then
    Winapi.WinSock.shutdown(FSocket, AHow);
end;

function TCustomWSocket.Receive(ABuffer: Pointer; ASize: Integer): Integer;
begin
  Result := -1;
  if (FSocket = INVALID_SOCKET) or (ASize <= 0) then
    Exit;
  FHasRead := True;
  Result := Winapi.WinSock.recv(FSocket, ABuffer^, ASize, 0);
  if Result < 0 then
    FLastError := WSAGetLastError;
end;

function TCustomWSocket.ReceiveStrA: AnsiString;
begin
  Result := '';
  var Count: u_long := 0;
  if (FSocket = INVALID_SOCKET) or (ioctlsocket(FSocket, Integer(FIONREAD), Count) <> 0) or (Count = 0) then
    Exit;
  SetLength(Result, Count);
  var Got := Receive(Pointer(Result), Integer(Count));
  SetLength(Result, if Got > 0 then Got else 0);
end;

function TCustomWSocket.ReceiveStr: string;
begin
  Result := string(ReceiveStrA);
end;

procedure TCustomWSocket.ReadAvailable(AIsLoop: Boolean);
begin
  while (FSocket <> INVALID_SOCKET) and (FState = wsConnected) do
  begin
    FHasRead := False;
    if not TriggerDataAvailable(0) then
    begin
      var Waste: array[0..8191] of Byte;
      if Receive(@Waste, SizeOf(Waste)) <= 0 then
        Exit;
    end;
    var Count: u_long := 0;
    { an event that reads nothing is not asked again before more comes }
    if not AIsLoop or not FHasRead or (FSocket = INVALID_SOCKET) or (ioctlsocket(FSocket, Integer(FIONREAD), Count) <> 0) or (Count = 0) then
      Exit;
  end;
end;

function TCustomWSocket.Send(AData: Pointer; ALength: Integer): Integer;
begin
  Result := -1;
  if FState <> wsConnected then
  begin
    SocketFailed('send', WSAENOTCONN);
    Exit;
  end;
  if ALength <= 0 then
    Exit(0);
  var Piece: TBytes;
  SetLength(Piece, ALength);
  Move(AData^, Piece[0], ALength);
  FUnsent.Enqueue(Piece);
  Result := ALength;
  { behind others: FD_WRITE sends it }
  if FUnsent.Count = 1 then
    SendWaiting;
end;

function TCustomWSocket.Send(const AData: TBytes): Integer;
begin
  Result := Send(Pointer(AData), Length(AData));
end;

function TCustomWSocket.SendStr(const AText: RawByteString): Integer;
begin
  Result := Send(Pointer(AText), Length(AText));
end;

function TCustomWSocket.SendStr(const AText: string): Integer;
begin
  Result := SendStr(RawByteString(AnsiString(AText)));
end;

procedure TCustomWSocket.SendWaiting;
begin
  if FUnsent.Count = 0 then
    Exit;
  while (FUnsent.Count > 0) and (FSocket <> INVALID_SOCKET) do
  begin
    var Piece := FUnsent.Peek;
    var Count := Winapi.WinSock.send(FSocket, Piece[FSent], Length(Piece) - FSent, 0);
    if Count < 0 then
    begin
      FLastError := WSAGetLastError;
      { the rest goes with the next FD_WRITE; another error ends in an FD_CLOSE }
      Exit;
    end;
    Inc(FSent, Count);
    if FSent >= Length(Piece) then
    begin
      FUnsent.Dequeue;
      FSent := 0;
    end;
  end;
  { not from within Send: the event may well send again }
  if (FUnsent.Count = 0) and (FSocket <> INVALID_SOCKET) then
    PostMessage(Handle, FSocketMessage, FSocket, 0);
end;

procedure TCustomWSocket.HandleSocketMessage(AEvent, AError: Word);
begin
  case AEvent of
    0:
      if (FUnsent.Count = 0) and (FState = wsConnected) then
        TriggerDataSent(0);
    FD_CONNECT, FD_READ, FD_WRITE:
      begin
        { what has come may be told before the connection is }
        if FState = wsConnecting then
        begin
          ChangeState(wsConnected);
          TriggerSessionConnected(AError);
          if (AError <> 0) and (FState <> wsClosed) then
            Close;
        end;
        if AError <> 0 then
          Exit;
        if AEvent = FD_READ then
          ReadAvailable(not (wsoNoReceiveLoop in FComponentOptions))
        else if AEvent = FD_WRITE then
          SendWaiting;
      end;
    FD_ACCEPT:
      TriggerSessionAvailable(AError);
    FD_CLOSE:
      if FState = wsConnected then
      begin
        { what came before the end }
        var Count: u_long := 0;
        if (ioctlsocket(FSocket, Integer(FIONREAD), Count) = 0) and (Count > 0) then
          ReadAvailable(True);
        CloseSocketNow(True, AError);
      end;
  end;
end;

procedure TCustomWSocket.WndProc(var MsgRec: TMessage);
begin
  try
    if MsgRec.Msg = WM_NULL then
      inherited
    else if MsgRec.Msg = FSocketMessage then
    begin
      { one of a socket that has gone since }
      if (FSocket <> INVALID_SOCKET) and (TSocket(MsgRec.WParam) = FSocket) then
        HandleSocketMessage(LoWord(Cardinal(MsgRec.LParam)), HiWord(Cardinal(MsgRec.LParam)));
    end
    else if MsgRec.Msg = FCloseMessage then
      Close
    else
      inherited;
  except
    on E: Exception do
      HandleBackGroundException(E);
  end;
end;

function TCustomWSocket.TriggerDataAvailable(ErrCode: Word): Boolean;
begin
  Result := Assigned(FOnDataAvailable);
  if Result then
    FOnDataAvailable(Self, ErrCode);
end;

procedure TCustomWSocket.TriggerDataSent(ErrCode: Word);
begin
  if Assigned(FOnDataSent) then
    FOnDataSent(Self, ErrCode);
end;

procedure TCustomWSocket.TriggerSessionAvailable(ErrCode: Word);
begin
  if Assigned(FOnSessionAvailable) then
    FOnSessionAvailable(Self, ErrCode);
end;

procedure TCustomWSocket.TriggerSessionClosed(ErrCode: Word);
begin
  if Assigned(FOnSessionClosed) then
    FOnSessionClosed(Self, ErrCode);
end;

procedure TCustomWSocket.TriggerSessionConnected(ErrCode: Word);
begin
  if Assigned(FOnSessionConnected) then
    FOnSessionConnected(Self, ErrCode);
end;

function TCustomWSocket.GetPeerAddr: string;
begin
  Result := '';
  var Peer := Default(TSockAddr);
  var Size: Integer := SizeOf(Peer);
  if (FSocket <> INVALID_SOCKET) and (getpeername(FSocket, Peer, Size) = 0) then
    Result := string(AnsiString(inet_ntoa(Peer.sin_addr)));
end;

function TCustomWSocket.GetPeerPort: string;
begin
  Result := '';
  var Peer := Default(TSockAddr);
  var Size: Integer := SizeOf(Peer);
  if (FSocket <> INVALID_SOCKET) and (getpeername(FSocket, Peer, Size) = 0) then
    Result := IntToStr(ntohs(Peer.sin_port));
end;

function TCustomWSocket.GetXPort: string;
begin
  Result := '';
  var Own := Default(TSockAddr);
  var Size: Integer := SizeOf(Own);
  if (FSocket <> INVALID_SOCKET) and (getsockname(FSocket, Own, Size) = 0) then
    Result := IntToStr(ntohs(Own.sin_port));
end;

end.
