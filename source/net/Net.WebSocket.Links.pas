unit Net.WebSocket.Links;

{ An open WebSocket on a connection, the same for both ends. Three things:

    TWebSocketProtocol  in the protocol lane: a TWebSocketSession between the bytes of the connection and the notices
    TWebSocketCaller    in the notice lane: calls the user's handlers, in order, one at a time
    TWebSocketLink      what the user holds: a value with the connection's handle and a few facts that outlive it

  What the user sends goes down as bytes with a code that says what they are, like every other send of a connection, so
  the limit, srFull and the order are those of Net.Links.

  At most a slice of output is on its way at a time, taken frame by frame: a pong or a close frame waits for one slice
  and not for the message. Packing goes on in the pool's threads, not in the thread of whoever sends; the lane goes
  there with it, so nothing overtakes and the context is used in the order of the messages. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Types,
  Net.Text,
  Net.Protocol,
  Net.Links,
  Net.WebSocket.Wire,
  Net.WebSocket.Session,
  Net.WebSocket.Handshake;
{$ENDREGION}

type
  /// <summary>연결 하나의 한도와 시한. 시간은 밀리초이고 0 은 꺼짐이다. 밀린 송신과 처리기를 기다리는 입력의 한도는 연결 층의 것이다
  ///   (TLinkOptions).</summary>
  TWebSocketOptions = record
    /// <summary>받는 메시지의 상한. 압축을 푼 크기에도 건다. 넘으면 1009 로 닫는다.</summary>
    MaxMessageBytes: Int64;
    /// <summary>permessage-deflate 를 쓴다(서버: 제안을 받아들인다, 클라이언트: 제안한다). 켜면 연결마다 메모리가 더 든다.</summary>
    Compress: Boolean;
    /// <summary>조각난 메시지 하나를 받는 시한. 넘으면 1008 로 닫는다.</summary>
    AssemblyMs: Integer;
    /// <summary>닫기를 시작한 때부터 닫기를 주고받을 때까지. 넘으면 끊는다.</summary>
    CloseMs: Integer;
    /// <summary>닫기를 주고받은 뒤 상대가 TCP 연결을 끝내기를 기다리는 시간. 서버가 먼저 끝내고 클라이언트는 그것을
    /// 기다린다(RFC 6455 7.1.1). 지나면 혼자 끝낸다. OnClosed 의 코드와 이유는 그대로다. 기본 1초, 1 이상.</summary>
    EndMs: Integer;
    /// <summary>이만큼 아무것도 오지 않으면 핑을 보낸다.</summary>
    PingAfterMs: Integer;
    /// <summary>핑 뒤에 이만큼 더 조용하면 끊는다. 0 이면 핑만 보낸다.</summary>
    AnswerMs: Integer;
    class function Default(ARole: TWebSocketRole): TWebSocketOptions; static;
    function ToSettings(ARole: TWebSocketRole; const ADeflate: TWebSocketDeflate;
      AGivePieces: Boolean): TWebSocketSettings;
  end;

  /// <summary>받은 메시지 하나. 값이라 처리기 밖으로 꺼내 가도 된다.</summary>
  TWebSocketMessage = record
    Kind: TWebSocketMessageKind;
    /// <summary>글이면 UTF-8(검사를 마친 것). 고치지 않는다.</summary>
    Data: TBytes;
    function IsText: Boolean;
    /// <summary>Data 를 UTF-8 로 읽은 글.</summary>
    function Text: string;
  end;

  /// <summary>받는 메시지의 한 토막. 글의 토막은 문자의 가운데에서 끊길 수 있다.</summary>
  TWebSocketPiece = record
    Kind: TWebSocketMessageKind;
    Data: TBytes;
    IsLast: Boolean;
  end;

  /// <summary>연결이 끝난 모습.</summary>
  TWebSocketEnd = record
    /// <summary>상대가 준 닫기 코드. 코드 없는 닫기는 1005, 위법한 닫기는 1002, 닫기 프레임 없이 끝났으면 1006.</summary>
    Code: Word;
    /// <summary>상대가 준 사유.</summary>
    Reason: string;
    /// <summary>닫기 프레임을 서로 주고받았는가.</summary>
    Completed: Boolean;
    /// <summary>그렇지 않으면 까닭. 우리가 규약 위반이나 한도 때문에 닫았으면 Error.Code 가 보낸 닫기 코드다.</summary>
    Error: TNetError;
  end;

  { what the two lanes and the handles of one connection share. It holds nothing but values, so a handle that is kept
    keeps no connection }
  TWebSocketShared = class(TInterfacedObject)
  public
    const
      { of Phase, only ever upwards }
      phOpening = 0;
      phOpen = 1;
      phClosing = 2;
      phEnded = 3;
    var
      { written before the first handler runs }
      Link: TNetLink;
      Path: string;
      Protocol: string;
      { what a layer below has agreed; empty for plain text }
      Security: TArray<TNetSecurity>;
      Phase: Integer;
      { notices that are not handled yet }
      Owed: Integer;
      { the message at the head of the queue that waits for its next piece: a permit to send it whatever the limit }
      Permit: Integer;
      { a piece was refused since the last permit }
      PieceRefused: Integer;
      { complete when Phase says phEnded }
      Ended: TWebSocketEnd;
    procedure Enter(APhase: Integer);
    function Send(const AData: TBytes; ACode: Integer): TSendResult;
    function SendPiece(ANumber: Integer; const AData: TBytes; AIsLast: Boolean): TSendResult;
    function Close(ACode: Integer; const AReason: string): Boolean;
    { the last word: False when it was said before }
    procedure Finish(const AEnd: TWebSocketEnd);
  end;

  /// <summary>조각으로 보내는 메시지 하나. 끝낼 때까지 이 연결의 다른 메시지는 기다린다(핑과 퐁은 사이로 나간다). 값처럼 복사하고
  ///   아무 스레드에서나 쓴다. 끝내지 않은 채 마지막 사본이 없어지면 연결을 끊는다: 반쯤 나간 메시지는 되돌릴 수 없다.</summary>
  TWebSocketPieces = record
  strict private
    FHold: IInterface;
  private
    class function Make(AShared: TWebSocketShared; AKind: TWebSocketMessageKind): TWebSocketPieces; static;
  public
    /// <summary>다음 토막. 글 메시지면 UTF-8 이고 문자의 가운데에서 끊어도 된다. srFull 이면 맡지 않았다: OnWritable 뒤에 같은 것을
    ///   다시 준다. 끝낸 뒤에는 srClosed. 압축하지 않는다.</summary>
    function Send(const AData: TBytes; AIsLast: Boolean = False): TSendResult;
    /// <summary>메시지를 끝낸다.</summary>
    function Finish: TSendResult;
    /// <summary>끝낼 수 있는가: 아직 끝내지 않았고 연결이 있다.</summary>
    function IsOpen: Boolean;
  end;

  /// <summary>WebSocket 연결의 핸들. 값처럼 복사하고 아무 스레드에서나 쓴다. 연결을 붙잡지 않으며, 끝난 뒤에 불러도 된다.</summary>
  /// <remarks>보내기의 답: srQueued 는 «맡았다»이지 «갔다»가 아니다. srFull 이면 맡지 않았고, 자리가 나면 OnWritable 이 온다. srClosed
  /// 는 닫기를 시작했거나 끝난 연결이다.</remarks>
  TWebSocketLink = record
  strict private
    FHold: IInterface;
    FShared: TWebSocketShared;
    function GetId: Int64;
    function GetPath: string;
    function GetProtocol: string;
  private
    property Shared: TWebSocketShared read FShared;
  public
    { for the layer that makes the connection }
    class function Make(AShared: TWebSocketShared): TWebSocketLink; static;
    /// <summary>글 메시지. 짝 없는 서로게이트는 U+FFFD 로 나간다.</summary>
    function Send(const AText: string): TSendResult; overload;
    /// <summary>바이너리 메시지. 배열은 붙잡을 뿐 복사하지 않으므로 넘긴 뒤 고치지 않는다.</summary>
    function Send(const AData: TBytes): TSendResult; overload;
    /// <summary>받은 메시지를 같은 종류로 보낸다.</summary>
    function Send(const AMessage: TWebSocketMessage): TSendResult; overload;
    /// <summary>이미 UTF-8 인 글 메시지. UTF-8 이 아니면 ENetError.</summary>
    function SendUtf8(const AData: TBytes): TSendResult;
    /// <summary>조각으로 보낼 메시지를 연다. 크기를 모르거나 메모리에 다 두지 않을 때.</summary>
    function OpenMessage(AKind: TWebSocketMessageKind = wmBinary): TWebSocketPieces;
    /// <summary>본문은 125바이트까지이고 넘으면 ENetError. 나가지 못한 핑이 32개면 버린다.</summary>
    function Ping(const AData: TBytes): TSendResult; overload;
    function Ping: TSendResult; overload;
    /// <summary>닫기를 시작한다: 맡긴 메시지가 다 나간 뒤 닫기 프레임이 나가고, 상대의 답을 기다린다. 코드 0 은 코드 없는 닫기다. 보낼 수
    ///   없는 코드면 ENetError. 거짓이면 이미 닫는 중이거나 끝났다.</summary>
    function Close(ACode: Integer = WsCloseNormal; const AReason: string = ''): Boolean;
    /// <summary>닫기 프레임 없이 바로 끊는다. 거짓이면 이미 끝났다.</summary>
    function Abort: Boolean;
    /// <summary>보낼 수 있는가. 그 순간의 답이다.</summary>
    function IsOpen: Boolean;
    /// <summary>끝났는가, 끝났으면 그 모습.</summary>
    function Ended(out AEnd: TWebSocketEnd): Boolean;
    function Peer: TNetAddress;
    /// <summary>TLS 위의 연결인가(wss).</summary>
    function Secure: Boolean;
    /// <summary>TLS 가 맺은 것: 판, 암호, 접속한 이름, 상대의 인증서. 평문이면 모두 비어 있다. 끝난 뒤에도 읽는다.</summary>
    function Security: TNetSecurity;
    /// <summary>맡았고 아직 나가지 않은, 부른 쪽이 준 바이트.</summary>
    function PendingBytes: Integer;
    /// <summary>프로세스에서 겹치지 않고 다시 쓰이지 않는다. 0 은 빈 핸들이다.</summary>
    property Id: Int64 read GetId;
    /// <summary>핸드셰이크 때의 경로(쿼리 없이). 끝난 뒤에도 읽는다.</summary>
    property Path: string read GetPath;
    /// <summary>정해진 하위 프로토콜. 없으면 빈 글.</summary>
    property Protocol: string read GetProtocol;
  end;

  TWebSocketEvent = reference to procedure(const ALink: TWebSocketLink);
  TWebSocketMessageEvent = reference to procedure(const ALink: TWebSocketLink; const AMessage: TWebSocketMessage);
  TWebSocketPieceEvent = reference to procedure(const ALink: TWebSocketLink; const APiece: TWebSocketPiece);
  TWebSocketControlEvent = reference to procedure(const ALink: TWebSocketLink; const AData: TBytes);
  TWebSocketEndEvent = reference to procedure(const ALink: TWebSocketLink; const AEnd: TWebSocketEnd);
  TWebSocketFaultEvent = reference to procedure(const ALink: TWebSocketLink; AFault: Exception);

  /// <summary>처리기 묶음. 연결이 생길 때 복사된다. 한 연결의 것은 받은 순서대로 한 번에 하나씩, 묶음의 스레드에서 돈다. 다른 연결의 것은
  ///   동시에 돈다. 처리기가 밀리면 읽기를 멈추므로 보내는 쪽이 느려진다. 처리기가 예외를 던지면 1011 로 닫고, 그 연결에서는 그 뒤로
  ///   OnClosed 만 온다.</summary>
  TWebSocketHandlers = record
    OnOpened: TWebSocketEvent;
    OnMessage: TWebSocketMessageEvent;
    /// <summary>정하면 메시지를 모으지 않고 오는 대로 토막으로 준다. OnMessage 는 불리지 않는다.</summary>
    OnPiece: TWebSocketPieceEvent;
    /// <summary>핑이 왔다. 퐁은 스스로 나간다.</summary>
    OnPing: TWebSocketControlEvent;
    OnPong: TWebSocketControlEvent;
    /// <summary>srFull 을 받은 뒤 자리가 났다.</summary>
    OnWritable: TWebSocketEvent;
    /// <summary>연결마다 정확히 한 번, 마지막으로.</summary>
    OnClosed: TWebSocketEndEvent;
    /// <summary>처리기가 예외를 던졌다. 기록하는 자리다.</summary>
    OnFault: TWebSocketFaultEvent;
  end;

  TWebSocketNoticeKind = (wnOpened, wnMessage, wnPiece, wnPing, wnPong, wnWritable);

  TWebSocketNotice = class(TNetNotice)
  public
    What: TWebSocketNoticeKind;
    MessageKind: TWebSocketMessageKind;
    IsLast: Boolean;
    constructor Create(AWhat: TWebSocketNoticeKind; const AData: TBytes = nil);
  end;

  { the layer that makes the connection gives it the notices and the end }
  TWebSocketCaller = class
  strict private
    FLink: TWebSocketLink;
    FHandlers: TWebSocketHandlers;
    FOpened: Boolean;
    FFaulted: Boolean;
    procedure Fault(AFault: Exception);
    procedure Handle(ANotice: TWebSocketNotice);
  public
    constructor Create(const ALink: TWebSocketLink; const AHandlers: TWebSocketHandlers);
    procedure Noticed(ANotice: TNetNotice);
    procedure Writable;
    { once. AAlways: also for one that was never open }
    procedure Ended(const AEnd: TWebSocketEnd; AAlways: Boolean);
    property Link: TWebSocketLink read FLink;
    property Opened: Boolean read FOpened;
  end;

  /// <summary>핸드셰이크가 끝난 연결의 프로토콜. 101 뒤에 바꿔 끼운다(Become).</summary>
  TWebSocketProtocol = class(TNetProtocol)
  strict private
    const
      { what is written at a time. With one frame more it has to stay below 256 KiB, where the connection stops reading
        for a protocol's own bytes: two ends that only send would otherwise stop each other }
      SliceBytes = 128 * 1024;
      { and what is packed at a time, if it packs well }
      PlainBytes = 1024 * 1024;
      { a message from this size on is packed by the pool's threads only }
      PoolBytes = 8 * 1024;
    type
      TStream = record
        Number: Integer;
        Stream: TWebSocketStreamId;
      end;
    var
      FHold: IInterface;
      FShared: TWebSocketShared;
      FSettings: TWebSocketSettings;
      FTellsPings: Boolean;
      FTellsPongs: Boolean;
      FSession: TWebSocketSession;
      FEvents: TWebSocketEvents;
      FOutput: TWebSocketOutput;
      { messages that are sent in pieces and not finished }
      FStreams: TArray<TStream>;
      FWaiting: TWebSocketStreamId;
      { bytes written since the socket was last known to have taken all }
      FUnderway: Integer;
      { told when they have gone: nothing is written before }
      FAsked: Boolean;
      FDue: Int64;
      FFailure: TNetError;
      FPeerEnded: Boolean;
      FHungUp: Boolean;
      { a client, after the closing handshake: when it ends the connection itself, 0 while it need not }
      FEndDue: Int64;
      FAwaitsEnd: Boolean;
      { the system has all we said, so the time runs for the server }
      FAllOut: Boolean;
    procedure Tell(ANotice: TWebSocketNotice; var AOutput: TNetOutput);
    procedure TellEvents(var AOutput: TNetOutput);
    procedure TellPermit(var AOutput: TNetOutput);
    procedure Ask(var AOutput: TNetOutput);
    procedure Write(var AOutput: TNetOutput);
    procedure AwaitEnd(ANow: Int64; var AOutput: TNetOutput);
    procedure Follow(ANow: Int64; var AOutput: TNetOutput);
    procedure OpenStream(ANumber: Integer; AKind: TWebSocketMessageKind);
    procedure SendPiece(ANumber: Integer; const AData: TBytes; AIsLast: Boolean);
  public
    constructor Create(AShared: TWebSocketShared; const ASettings: TWebSocketSettings;
      const AHandlers: TWebSocketHandlers);
    destructor Destroy; override;
    procedure Started(var AOutput: TNetOutput); override;
    procedure Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput); override;
    procedure Sending(const AData: TBytes; ACode: Integer; var AOutput: TNetOutput); override;
    function Held: Integer; override;
    procedure Flushed(var AOutput: TNetOutput); override;
    procedure PeerFinished(var AOutput: TNetOutput); override;
    procedure Closing(var AOutput: TNetOutput); override;
    procedure Expired(var AOutput: TNetOutput); override;
    procedure Closed(const AError: TNetError); override;
  end;

function WebSocketFieldsOf(const AHeaders: TNameValues): TWebSocketFields;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.SyncObjs,
  Net.Deadlines;
{$ENDREGION}

resourcestring
  SWsNotUtf8 = 'UTF-8 이 아닌 글 메시지';
  SWsPingLong = '핑의 본문은 125바이트까지: %d';
  SWsNoClose = '닫기 프레임 없이 끊어짐';
  SWsOwnCut = '이쪽에서 끊음';

const
  { codes of the sends: a kind in the low four bits, above it the number of a message in pieces. Positive: the negative
    ones are those of HTTP, and one of them may still be on its way when the protocol is replaced }
  scText = 1;
  scBinary = 2;
  scOpenText = 3;
  scOpenBinary = 4;
  scPiece = 5;
  scLastPiece = 6;
  scPing = 7;
  scClose = 8;
  NumberMask = $7FFFFFF;

var
  { of messages in pieces, over all connections. Nobody has 2^27 of them open }
  LastNumber: Integer;

type
  { the obligation to finish a message }
  TPiecesTicket = class(TInterfacedObject)
  strict private
    FHold: IInterface;
    FShared: TWebSocketShared;
    FNumber: Integer;
    FFinished: Integer;
  public
    constructor Create(AShared: TWebSocketShared; AKind: TWebSocketMessageKind);
    destructor Destroy; override;
    function Send(const AData: TBytes; AIsLast: Boolean): TSendResult;
    function IsOpen: Boolean;
  end;

function WebSocketFieldsOf(const AHeaders: TNameValues): TWebSocketFields;
begin
  SetLength(Result, AHeaders.Count);
  for var I := 0 to High(Result) do
  begin
    var Field := AHeaders.Items[I];
    Result[I] := TWebSocketField.Make(Field.Name, Field.Value);
  end;
end;

{ TWebSocketOptions }

class function TWebSocketOptions.Default(ARole: TWebSocketRole): TWebSocketOptions;
begin
  var Settings := TWebSocketSettings.Defaults(ARole);
  Result.MaxMessageBytes := Settings.MaxMessageBytes;
  Result.Compress := False;
  Result.AssemblyMs := Integer(Settings.AssemblyLimitMs);
  Result.CloseMs := Integer(Settings.CloseLimitMs);
  Result.EndMs := Integer(Settings.EndLimitMs);
  Result.PingAfterMs := Integer(Settings.PingAfterMs);
  Result.AnswerMs := Integer(Settings.AnswerLimitMs);
end;

function TWebSocketOptions.ToSettings(ARole: TWebSocketRole; const ADeflate: TWebSocketDeflate;
  AGivePieces: Boolean): TWebSocketSettings;
begin
  Result := TWebSocketSettings.Defaults(ARole);
  Result.Deflate := ADeflate;
  Result.MaxMessageBytes := MaxMessageBytes;
  Result.GivePieces := AGivePieces;
  Result.AssemblyLimitMs := AssemblyMs;
  Result.CloseLimitMs := CloseMs;
  Result.EndLimitMs := Max(1, EndMs);
  Result.PingAfterMs := PingAfterMs;
  Result.AnswerLimitMs := AnswerMs;
end;

{ TWebSocketMessage }

function TWebSocketMessage.IsText: Boolean;
begin
  Result := Kind = wmText;
end;

function TWebSocketMessage.Text: string;
begin
  Result := Utf8ToText(Pointer(Data), Length(Data));
end;

{ TWebSocketShared }

procedure TWebSocketShared.Enter(APhase: Integer);
begin
  while True do
  begin
    var Seen := Phase;
    if (Seen >= APhase) or (TInterlocked.CompareExchange(Phase, APhase, Seen) = Seen) then
      Exit;
  end;
end;

function TWebSocketShared.Send(const AData: TBytes; ACode: Integer): TSendResult;
begin
  if Phase <> phOpen then
    Exit(srClosed);
  Result := Link.Send(AData, ACode);
end;

function TWebSocketShared.SendPiece(ANumber: Integer; const AData: TBytes; AIsLast: Boolean): TSendResult;
begin
  var Code := (ANumber shl 4) or (if AIsLast then scLastPiece else scPiece);
  Result := Link.Send(AData, Code);
  if Result <> srFull then
    Exit;

  { What fills the queue may stand behind this very message; then only the message itself can empty it, and it goes
    whatever the limit, a piece at a time. Say first that one was refused, then look: the protocol gives the permit
    first and then looks who was refused }
  TInterlocked.Exchange(PieceRefused, 1);
  if TInterlocked.CompareExchange(Permit, 0, ANumber) = ANumber then
  begin
    TInterlocked.Exchange(PieceRefused, 0);
    Result := if Link.SendOverLimit(AData, Code) then srQueued else srClosed;
  end;
end;

function TWebSocketShared.Close(ACode: Integer; const AReason: string): Boolean;
begin
  { a wrong code is told whatever the state: it is an error in the program }
  var Payload := WebSocketBuildClose(ACode, AReason);
  Result := (TInterlocked.CompareExchange(Phase, phClosing, phOpen) = phOpen)
    and Link.SendOverLimit(Payload, scClose);
end;

procedure TWebSocketShared.Finish(const AEnd: TWebSocketEnd);
begin
  if Phase = phEnded then
    Exit;
  Ended := AEnd;
  Enter(phEnded);
end;

{ TPiecesTicket }

constructor TPiecesTicket.Create(AShared: TWebSocketShared; AKind: TWebSocketMessageKind);
begin
  inherited Create;
  FHold := AShared;
  FShared := AShared;
  repeat
    FNumber := TInterlocked.Increment(LastNumber) and NumberMask;
  until FNumber <> 0;
  if AShared.Send(nil, (FNumber shl 4) or (if AKind = wmText then scOpenText else scOpenBinary)) <> srQueued then
    FFinished := 1;
end;

destructor TPiecesTicket.Destroy;
begin
  if (FShared <> nil) and (FFinished = 0) then
    FShared.Link.Abort;
  inherited;
end;

function TPiecesTicket.Send(const AData: TBytes; AIsLast: Boolean): TSendResult;
begin
  if FFinished <> 0 then
    Exit(srClosed);
  if not AIsLast and (Length(AData) = 0) then
    Exit(srQueued);

  Result := FShared.SendPiece(FNumber, AData, AIsLast);
  if (Result = srClosed) or (AIsLast and (Result = srQueued)) then
    TInterlocked.Exchange(FFinished, 1);
end;

function TPiecesTicket.IsOpen: Boolean;
begin
  Result := (FFinished = 0) and (FShared.Phase < TWebSocketShared.phEnded);
end;

{ TWebSocketPieces }

class function TWebSocketPieces.Make(AShared: TWebSocketShared; AKind: TWebSocketMessageKind): TWebSocketPieces;
begin
  Result.FHold := TPiecesTicket.Create(AShared, AKind);
end;

function TWebSocketPieces.Send(const AData: TBytes; AIsLast: Boolean): TSendResult;
begin
  if FHold = nil then
    Exit(srClosed);
  Result := TPiecesTicket(FHold as TObject).Send(AData, AIsLast);
end;

function TWebSocketPieces.Finish: TSendResult;
var
  Nothing: TBytes;
begin
  Nothing := nil;
  Result := Send(Nothing, True);
end;

function TWebSocketPieces.IsOpen: Boolean;
begin
  Result := (FHold <> nil) and TPiecesTicket(FHold as TObject).IsOpen;
end;

{ TWebSocketLink }

class function TWebSocketLink.Make(AShared: TWebSocketShared): TWebSocketLink;
begin
  Result.FHold := AShared;
  Result.FShared := AShared;
end;

function TWebSocketLink.Send(const AText: string): TSendResult;
begin
  { not converted for nothing }
  if not IsOpen then
    Exit(srClosed);
  Result := FShared.Send(TextToUtf8(AText), scText);
end;

function TWebSocketLink.Send(const AData: TBytes): TSendResult;
begin
  if FHold = nil then
    Exit(srClosed);
  Result := FShared.Send(AData, scBinary);
end;

function TWebSocketLink.Send(const AMessage: TWebSocketMessage): TSendResult;
begin
  if FHold = nil then
    Exit(srClosed);
  Result := FShared.Send(AMessage.Data, if AMessage.Kind = wmText then scText else scBinary);
end;

function TWebSocketLink.SendUtf8(const AData: TBytes): TSendResult;
var
  Checker: TUtf8Checker;
begin
  Checker.Reset;
  if (Length(AData) > 0) and not (Checker.Accept(@AData[0], Length(AData)) and Checker.AtBoundary) then
    raise ENetError.Create(SWsNotUtf8);
  if FHold = nil then
    Exit(srClosed);
  Result := FShared.Send(AData, scText);
end;

function TWebSocketLink.OpenMessage(AKind: TWebSocketMessageKind): TWebSocketPieces;
begin
  Result := Default(TWebSocketPieces);
  if FHold <> nil then
    Result := TWebSocketPieces.Make(FShared, AKind);
end;

function TWebSocketLink.Ping(const AData: TBytes): TSendResult;
begin
  if Length(AData) > WsMaxControlBytes then
    raise ENetError.CreateFmt(SWsPingLong, [Length(AData)]);
  if FHold = nil then
    Exit(srClosed);
  Result := FShared.Send(AData, scPing);
end;

function TWebSocketLink.Ping: TSendResult;
var
  Nothing: TBytes;
begin
  Nothing := nil;
  Result := Ping(Nothing);
end;

function TWebSocketLink.Close(ACode: Integer; const AReason: string): Boolean;
begin
  Result := (FHold <> nil) and FShared.Close(ACode, AReason);
end;

function TWebSocketLink.Abort: Boolean;
begin
  Result := (FHold <> nil) and FShared.Link.Abort;
end;

function TWebSocketLink.IsOpen: Boolean;
begin
  Result := (FHold <> nil) and (FShared.Phase = TWebSocketShared.phOpen);
end;

function TWebSocketLink.Ended(out AEnd: TWebSocketEnd): Boolean;
begin
  Result := (FHold <> nil) and (TInterlocked.CompareExchange(FShared.Phase, 0, 0) = TWebSocketShared.phEnded);
  if Result then
    AEnd := FShared.Ended
  else
    AEnd := Default(TWebSocketEnd);
end;

function TWebSocketLink.Peer: TNetAddress;
begin
  if FHold = nil then
    Exit(TNetAddress.Any(nfaNone, 0));
  Result := FShared.Link.Peer;
end;

function TWebSocketLink.PendingBytes: Integer;
begin
  Result := if FHold = nil then 0 else FShared.Link.PendingBytes;
end;

function TWebSocketLink.GetId: Int64;
begin
  Result := if FHold = nil then 0 else FShared.Link.Id;
end;

function TWebSocketLink.Secure: Boolean;
begin
  Result := (FHold <> nil) and (FShared.Security <> nil);
end;

function TWebSocketLink.Security: TNetSecurity;
begin
  Result := if Secure then FShared.Security[0] else Default(TNetSecurity);
end;

function TWebSocketLink.GetPath: string;
begin
  Result := if FHold = nil then '' else FShared.Path;
end;

function TWebSocketLink.GetProtocol: string;
begin
  Result := if FHold = nil then '' else FShared.Protocol;
end;

{ TWebSocketNotice }

constructor TWebSocketNotice.Create(AWhat: TWebSocketNoticeKind; const AData: TBytes);
begin
  inherited Create(nkProtocol, AData);
  What := AWhat;
end;

{ TWebSocketCaller }

constructor TWebSocketCaller.Create(const ALink: TWebSocketLink; const AHandlers: TWebSocketHandlers);
begin
  inherited Create;
  FLink := ALink;
  FHandlers := AHandlers;
end;

procedure TWebSocketCaller.Fault(AFault: Exception);
begin
  FFaulted := True;
  if Assigned(FHandlers.OnFault) then
    try
      FHandlers.OnFault(FLink, AFault);
    except
      { the hook's own fault: the peer still gets its close }
      on Exception do;
    end;
  FLink.Close(WsCloseInternalError);
end;

procedure TWebSocketCaller.Handle(ANotice: TWebSocketNotice);
var
  Came: TWebSocketMessage;
  Piece: TWebSocketPiece;
begin
  case ANotice.What of
    wnOpened:
      if Assigned(FHandlers.OnOpened) then
        FHandlers.OnOpened(FLink);
    wnMessage:
      if Assigned(FHandlers.OnMessage) then
      begin
        Came.Kind := ANotice.MessageKind;
        Came.Data := ANotice.Data;
        FHandlers.OnMessage(FLink, Came);
      end;
    wnPiece:
      begin
        Piece.Kind := ANotice.MessageKind;
        Piece.Data := ANotice.Data;
        Piece.IsLast := ANotice.IsLast;
        FHandlers.OnPiece(FLink, Piece);
      end;
    wnPing:
      FHandlers.OnPing(FLink, ANotice.Data);
    wnPong:
      FHandlers.OnPong(FLink, ANotice.Data);
    wnWritable:
      if Assigned(FHandlers.OnWritable) then
        FHandlers.OnWritable(FLink);
  end;
end;

procedure TWebSocketCaller.Noticed(ANotice: TNetNotice);
begin
  if not (ANotice is TWebSocketNotice) then
    Exit;
  if TWebSocketNotice(ANotice).What = wnOpened then
    FOpened := True;
  if not FFaulted then
    try
      Handle(TWebSocketNotice(ANotice));
    except
      on E: Exception do
        Fault(E);
    end;
  TInterlocked.Decrement(FLink.Shared.Owed);
end;

procedure TWebSocketCaller.Writable;
begin
  if FOpened and not FFaulted and Assigned(FHandlers.OnWritable) then
    try
      FHandlers.OnWritable(FLink);
    except
      on E: Exception do
        Fault(E);
    end;
end;

procedure TWebSocketCaller.Ended(const AEnd: TWebSocketEnd; AAlways: Boolean);
begin
  if (FOpened or AAlways) and Assigned(FHandlers.OnClosed) then
    try
      FHandlers.OnClosed(FLink, AEnd);
    except
      on E: Exception do
        Fault(E);
    end;
  { what they captured }
  FHandlers := Default(TWebSocketHandlers);
end;

{ TWebSocketProtocol }

constructor TWebSocketProtocol.Create(AShared: TWebSocketShared; const ASettings: TWebSocketSettings;
  const AHandlers: TWebSocketHandlers);
begin
  inherited Create;
  FHold := AShared;
  FShared := AShared;
  FSettings := ASettings;
  FTellsPings := Assigned(AHandlers.OnPing);
  FTellsPongs := Assigned(AHandlers.OnPong);
  FDue := WsNoDeadline;
end;

destructor TWebSocketProtocol.Destroy;
begin
  FSession.Free;
  inherited;
end;

function TWebSocketProtocol.Held: Integer;
begin
  Result := if FSession = nil then 0 else Integer(FSession.PendingBytes);
end;

procedure TWebSocketProtocol.Tell(ANotice: TWebSocketNotice; var AOutput: TNetOutput);
begin
  TInterlocked.Increment(FShared.Owed);
  AOutput.Emit(ANotice);
end;

{ what the session said last }
procedure TWebSocketProtocol.TellEvents(var AOutput: TNetOutput);
begin
  for var I := 0 to FEvents.Count - 1 do
  begin
    var Event: ^Net.WebSocket.Wire.TWebSocketEvent := @FEvents.Items[I];
    case Event.Kind of
      wekText, wekBinary, wekTextPiece, wekBinaryPiece:
        begin
          var Notice := TWebSocketNotice.Create(
            if Event.Kind in [wekText, wekBinary] then wnMessage else wnPiece, Event.Data);
          Notice.MessageKind := if Event.Kind in [wekText, wekTextPiece] then wmText else wmBinary;
          Notice.IsLast := Event.Completed;
          Tell(Notice, AOutput);
        end;
      wekPing:
        if FTellsPings then
          Tell(TWebSocketNotice.Create(wnPing, Event.Data), AOutput);
      wekPong:
        if FTellsPongs then
          Tell(TWebSocketNotice.Create(wnPong, Event.Data), AOutput);
      wekFailure:
        FFailure := TNetError.Make(Event.Failure, Event.Text, Event.Code);
    end;
  end;
  FEvents.Clear;
end;

{ the message at the head waits for its next piece, and everything behind it with it }
procedure TWebSocketProtocol.TellPermit(var AOutput: TNetOutput);
begin
  var Waiting := FSession.WaitingStream;
  { the same message again: its last permit was used, or it still has one }
  if (Waiting = FWaiting) and ((Waiting = 0) or (FShared.Permit <> 0)) then
    Exit;
  FWaiting := Waiting;
  var Number := 0;
  for var Open in FStreams do
    if Open.Stream = Waiting then
      Number := Open.Number;
  TInterlocked.Exchange(FShared.Permit, Number);
  if (Number <> 0) and (TInterlocked.Exchange(FShared.PieceRefused, 0) = 1) then
    Tell(TWebSocketNotice.Create(wnWritable), AOutput);
end;

procedure TWebSocketProtocol.Ask(var AOutput: TNetOutput);
begin
  FAsked := True;
  AOutput.AskFlushed(FSettings.Deflate.Enabled);
end;

{ as much as fits in a slice }
procedure TWebSocketProtocol.Write(var AOutput: TNetOutput);
begin
  var Plain := FSession.PendingBytes;
  while FSession.HasOutput do
  begin
    if (FUnderway >= SliceBytes) or (Plain - FSession.PendingBytes >= PlainBytes) then
    begin
      Ask(AOutput);
      Break;
    end;
    { one frame }
    var Before := FOutput.Total;
    FSession.TakeOutput(1, FOutput);
    Inc(FUnderway, Integer(FOutput.Total - Before));
  end;
  if FOutput.Count = 0 then
    Exit;

  if (FOutput.Count = 1) and (FOutput.Items[0].First = 0) and (FOutput.Items[0].Count = Length(FOutput.Items[0].Data)) then
    AOutput.Send(FOutput.Items[0].Data)
  else
    AOutput.Send(FOutput.Join);
  FOutput.Clear;
end;

{ the client leaves the end of the TCP connection to the server for a while }
procedure TWebSocketProtocol.AwaitEnd(ANow: Int64; var AOutput: TNetOutput);
begin
  if not FAwaitsEnd then
  begin
    FAwaitsEnd := True;
    { until our close frame is out this is still the closing handshake }
    if FSettings.CloseLimitMs > 0 then
      FEndDue := ANow + FSettings.CloseLimitMs;
  end;
  if not FAllOut and not FAsked then
    Ask(AOutput);
end;

{ after everything that was done with the session }
procedure TWebSocketProtocol.Follow(ANow: Int64; var AOutput: TNetOutput);
begin
  TellEvents(AOutput);
  if not FAsked then
    Write(AOutput);
  if (FWaiting <> 0) or (FStreams <> nil) then
    TellPermit(AOutput);
  if FSession.State <> wsOpen then
    FShared.Enter(TWebSocketShared.phClosing);

  case FSession.HangUp of
    whNow:
      begin
        AOutput.Fail(FFailure.Kind, FFailure.Text);
        AOutput.Error := FFailure;
        Exit;
      end;
    whAfterOutput:
      if (FSettings.Role = wrClient) and not FPeerEnded then
        AwaitEnd(ANow, AOutput)
      else if not FHungUp then
      begin
        FHungUp := True;
        FEndDue := 0;
        AOutput.Close(Integer(FSettings.EndLimitMs));
      end;
  end;

  var Due := FSession.NextDeadline;
  if FEndDue > 0 then
    Due := Min(Due, FEndDue);
  if Due = FDue then
    Exit;
  FDue := Due;
  if Due = WsNoDeadline then
    AOutput.SetDeadline(0)
  else
    AOutput.SetDeadline(Integer(Max(1, Min(Due - ANow, MaxInt))));
end;

procedure TWebSocketProtocol.Started(var AOutput: TNetOutput);
begin
  var Time := TDeadlineWheel.Now;
  FSession := TWebSocketSession.Create(FSettings, Time);
  { before the first handler, which may ask for it }
  var Lower := Below;
  while (Lower <> nil) and (FShared.Security = nil) do
  begin
    var Agreed: TNetSecurity;
    if Lower.DescribeSecurity(Agreed) then
      FShared.Security := [Agreed];
    Lower := Lower.Below;
  end;
  FShared.Enter(TWebSocketShared.phOpen);
  Tell(TWebSocketNotice.Create(wnOpened), AOutput);
  Follow(Time, AOutput);
end;

procedure TWebSocketProtocol.Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput);
begin
  var Time := TDeadlineWheel.Now;
  { bytes that lay in the socket while the handler had us waiting came in time }
  if (FDue <= Time) and (FShared.Owed > 0) then
    FSession.Expired(Time, FEvents, True);
  FSession.Received(Time, AData, ACount, FEvents);
  Follow(Time, AOutput);
end;

procedure TWebSocketProtocol.OpenStream(ANumber: Integer; AKind: TWebSocketMessageKind);
var
  Fresh: TStream;
begin
  Fresh.Number := ANumber;
  Fresh.Stream := FSession.OpenStream(AKind);
  if Fresh.Stream <> 0 then
    FStreams := FStreams + [Fresh];
end;

procedure TWebSocketProtocol.SendPiece(ANumber: Integer; const AData: TBytes; AIsLast: Boolean);
begin
  for var I := 0 to High(FStreams) do
    if FStreams[I].Number = ANumber then
    begin
      FSession.SendPiece(FStreams[I].Stream, AData, AIsLast);
      if AIsLast then
        Delete(FStreams, I, 1);
      Exit;
    end;
end;

procedure TWebSocketProtocol.Sending(const AData: TBytes; ACode: Integer; var AOutput: TNetOutput);
var
  Code: Word;
  Reason: string;
begin
  if (ACode <= 0) or (FSession = nil) then
    Exit;

  var Time := TDeadlineWheel.Now;
  var Number := ACode shr 4;
  case ACode and 15 of
    scText, scBinary:
      begin
        FSession.Send(if ACode = scText then wmText else wmBinary, AData);
        if FSettings.Deflate.Enabled and (Length(AData) >= PoolBytes) and not FAsked and (FSession.State = wsOpen) then
          Ask(AOutput);
      end;
    scOpenText:
      OpenStream(Number, wmText);
    scOpenBinary:
      OpenStream(Number, wmBinary);
    scPiece, scLastPiece:
      SendPiece(Number, AData, ACode and 15 = scLastPiece);
    scPing:
      FSession.Ping(AData);
    scClose:
      begin
        WebSocketPeekClose(AData, Code, Reason);
        FSession.Close(Time, if Code = WsCloseNoCode then 0 else Code, Reason);
      end;
  end;
  Follow(Time, AOutput);
end;

procedure TWebSocketProtocol.Flushed(var AOutput: TNetOutput);
begin
  FAsked := False;
  FUnderway := 0;
  var Time := TDeadlineWheel.Now;
  if FAwaitsEnd and not FAllOut and not FSession.HasOutput then
  begin
    FAllOut := True;
    FEndDue := Time + FSettings.EndLimitMs;
  end;
  Follow(Time, AOutput);
end;

procedure TWebSocketProtocol.PeerFinished(var AOutput: TNetOutput);
begin
  { without a close frame, or it would have been answered and the connection be closing. What the handlers still say
    may be read all the same: closing begins when they have run }
  FPeerEnded := True;
  if FAwaitsEnd then
    Follow(TDeadlineWheel.Now, AOutput)
  else
    AOutput.PassEnd;
end;

{ closed from outside this layer, and all messages are gone }
procedure TWebSocketProtocol.Closing(var AOutput: TNetOutput);
begin
  if FPeerEnded or (FSession = nil) or not (FSession.State in [wsOpen, wsCloseQueued, wsCloseReceived]) then
    Exit;
  FSession.Close(TDeadlineWheel.Now, WsCloseGoingAway);
  while FSession.HasOutput do
    FSession.TakeOutput(SliceBytes, FOutput);
  AOutput.Send(FOutput.Join);
  FOutput.Clear;
end;

procedure TWebSocketProtocol.Expired(var AOutput: TNetOutput);
begin
  var Time := TDeadlineWheel.Now;
  FDue := 0;
  if (FEndDue > 0) and (Time >= FEndDue) then
  begin
    { the end that is told is the one of the closing handshake, not this }
    AOutput.Fail(nfTimeout, 'websocket: the server did not end the connection');
    Exit;
  end;
  { with work left for the handlers it may be this side that does not read }
  FSession.Expired(Time, FEvents, FShared.Owed > 0);
  Follow(Time, AOutput);
end;

procedure TWebSocketProtocol.Closed(const AError: TNetError);
var
  Final: TWebSocketEnd;
begin
  if FSession = nil then
    Exit;
  FEvents.Clear;
  FSession.TransportEnded(FEvents);
  Final := Default(TWebSocketEnd);
  Final.Code := WsCloseAbnormal;
  for var I := 0 to FEvents.Count - 1 do
    if FEvents.Items[I].Kind = wekEnded then
    begin
      Final.Code := FEvents.Items[I].Code;
      Final.Reason := FEvents.Items[I].Text;
      Final.Completed := FEvents.Items[I].Completed;
    end;
  if not FFailure.Ok then
    Final.Error := FFailure
  else if not Final.Completed then
    Final.Error := if not AError.Ok then AError
      else if FPeerEnded then TNetError.Make(nfClosed, SWsNoClose)
      else TNetError.Make(nfCancelled, SWsOwnCut);
  FShared.Finish(Final);
end;

end.
