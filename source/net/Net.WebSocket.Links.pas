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
  /// <summary>Limits and time limits of one connection. Times are milliseconds and 0 is off. The limits of the send backlog
  ///   and of input waiting for handlers belong to the connection layer (TLinkOptions).</summary>
  TWebSocketOptions = record
    /// <summary>Limit of a received message. Applied to the decompressed size too. Beyond it closes with 1009.</summary>
    MaxMessageBytes: Int64;
    /// <summary>Uses permessage-deflate (server: accepts an offer, client: offers). Turning it on costs more memory per
/// connection.</summary>
    Compress: Boolean;
    /// <summary>Time limit to receive one fragmented message. Beyond it closes with 1008.</summary>
    AssemblyMs: Integer;
    /// <summary>From when closing starts until close frames are exchanged. Beyond it disconnects.</summary>
    CloseMs: Integer;
    /// <summary>Time to wait for the peer to end the TCP connection after the close frames are exchanged. The server ends
    /// first and the client waits for that (RFC 6455 7.1.1). When it passes, it ends alone. The code and reason of
    /// OnClosed stay. Default 1 second, 1 or more.</summary>
    EndMs: Integer;
    /// <summary>Sends a ping if nothing arrives for this long.</summary>
    PingAfterMs: Integer;
    /// <summary>Disconnects if quiet for this much longer after a ping. If 0, only pings are sent.</summary>
    AnswerMs: Integer;
    class function Default(ARole: TWebSocketRole): TWebSocketOptions; static;
    function ToSettings(ARole: TWebSocketRole; const ADeflate: TWebSocketDeflate;
      AGivePieces: Boolean): TWebSocketSettings;
  end;

  /// <summary>One received message. It is a value, so it may be taken out of the handler.</summary>
  TWebSocketMessage = record
    Kind: TWebSocketMessageKind;
    /// <summary>For text, UTF-8 (already checked). Not modified.</summary>
    Data: TBytes;
    function IsText: Boolean;
    /// <summary>Data read as UTF-8 text.</summary>
    function Text: string;
  end;

  /// <summary>One chunk of a received message. A text chunk may be cut in the middle of a character.</summary>
  TWebSocketPiece = record
    Kind: TWebSocketMessageKind;
    Data: TBytes;
    IsLast: Boolean;
  end;

  /// <summary>How a connection ended.</summary>
  TWebSocketEnd = record
    /// <summary>Close code the peer gave. 1005 for a close without a code, 1002 for an illegal close, 1006 if it ended without
/// a close frame.</summary>
    Code: Word;
    /// <summary>Reason the peer gave.</summary>
    Reason: string;
    /// <summary>Whether close frames were exchanged.</summary>
    Completed: Boolean;
    /// <summary>If not, the reason. If we closed for a protocol violation or a limit, Error.Code is the close code sent.</summary>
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

  /// <summary>One message sent in pieces. Until it is finished, other messages of this connection wait (ping and pong go out
  ///   in between). Copy it like a value and use it from any thread. If the last copy is gone without finishing, the
  ///   connection is cut: a half-sent message cannot be undone.</summary>
  TWebSocketPieces = record
  strict private
    FHold: IInterface;
  private
    class function Make(AShared: TWebSocketShared; AKind: TWebSocketMessageKind): TWebSocketPieces; static;
  public
    /// <summary>The next chunk. UTF-8 for a text message, and it may be cut in the middle of a character. srFull means it was
    ///   not taken: give the same one again after OnWritable. srClosed after finishing. Not compressed.</summary>
    function Send(const AData: TBytes; AIsLast: Boolean = False): TSendResult;
    /// <summary>Finishes the message.</summary>
    function Finish: TSendResult;
    /// <summary>Whether it can be finished: not yet finished and there is a connection.</summary>
    function IsOpen: Boolean;
  end;

  /// <summary>Handle of a WebSocket connection. Copy it like a value and use it from any thread. It does not hold the
  /// connection, and may be called after it ended.</summary>
  /// <remarks>Answer of a send: srQueued means "taken", not "gone". srFull means not taken, and OnWritable comes when
  /// there is room. srClosed means a connection that has started closing or ended.</remarks>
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
    /// <summary>A text message. An unpaired surrogate goes out as U+FFFD.</summary>
    function Send(const AText: string): TSendResult; overload;
    /// <summary>A binary message. The array is only held, not copied, so do not modify it after passing.</summary>
    function Send(const AData: TBytes): TSendResult; overload;
    /// <summary>Sends a received message as the same kind.</summary>
    function Send(const AMessage: TWebSocketMessage): TSendResult; overload;
    /// <summary>A text message already in UTF-8. ENetError if it is not UTF-8.</summary>
    function SendUtf8(const AData: TBytes): TSendResult;
    /// <summary>Opens a message to be sent in pieces, when the size is unknown or it is not all kept in memory.</summary>
    function OpenMessage(AKind: TWebSocketMessageKind = wmBinary): TWebSocketPieces;
    /// <summary>The body is up to 125 bytes; beyond it ENetError. With 32 pings not yet gone out, it is discarded.</summary>
    function Ping(const AData: TBytes): TSendResult; overload;
    function Ping: TSendResult; overload;
    /// <summary>Starts closing: the close frame goes out after the messages handed over, then it waits for the peer's answer.
    ///   Code 0 is a close without a code. ENetError for a code that cannot be sent. False if already closing or
    ///   ended.</summary>
    function Close(ACode: Integer = WsCloseNormal; const AReason: string = ''): Boolean;
    /// <summary>Disconnects at once without a close frame. False if already ended.</summary>
    function Abort: Boolean;
    /// <summary>Whether it can send. The answer at that moment.</summary>
    function IsOpen: Boolean;
    /// <summary>Whether it ended, and if so how.</summary>
    function Ended(out AEnd: TWebSocketEnd): Boolean;
    function Peer: TNetAddress;
    /// <summary>Whether the connection is over TLS (wss).</summary>
    function Secure: Boolean;
    /// <summary>What TLS established: version, cipher, name connected to, peer certificate. All empty if plain. Readable after
/// the end too.</summary>
    function Security: TNetSecurity;
    /// <summary>Bytes the caller gave that were taken and have not yet gone out.</summary>
    function PendingBytes: Integer;
    /// <summary>Unique within the process and never reused. 0 is an empty handle.</summary>
    property Id: Int64 read GetId;
    /// <summary>Path at the handshake (without the query). Readable after the end too.</summary>
    property Path: string read GetPath;
    /// <summary>The agreed subprotocol. Empty text if none.</summary>
    property Protocol: string read GetProtocol;
  end;

  TWebSocketEvent = reference to procedure(const ALink: TWebSocketLink);
  TWebSocketMessageEvent = reference to procedure(const ALink: TWebSocketLink; const AMessage: TWebSocketMessage);
  TWebSocketPieceEvent = reference to procedure(const ALink: TWebSocketLink; const APiece: TWebSocketPiece);
  TWebSocketControlEvent = reference to procedure(const ALink: TWebSocketLink; const AData: TBytes);
  TWebSocketEndEvent = reference to procedure(const ALink: TWebSocketLink; const AEnd: TWebSocketEnd);
  TWebSocketFaultEvent = reference to procedure(const ALink: TWebSocketLink; AFault: Exception);

  /// <summary>Set of handlers. Copied when a connection is made. Those of one connection run one at a time in the order
  ///   received, on pool threads. Those of different connections run concurrently. If handlers fall behind, reading stops,
  ///   so the sender slows down. If a handler raises, it closes with 1011, and after that only OnClosed comes on that
  ///   connection.</summary>
  TWebSocketHandlers = record
    OnOpened: TWebSocketEvent;
    OnMessage: TWebSocketMessageEvent;
    /// <summary>If set, messages are not collected but given in chunks as they arrive. OnMessage is not called.</summary>
    OnPiece: TWebSocketPieceEvent;
    /// <summary>A ping arrived. The pong goes out by itself.</summary>
    OnPing: TWebSocketControlEvent;
    OnPong: TWebSocketControlEvent;
    /// <summary>Room became available after srFull was received.</summary>
    OnWritable: TWebSocketEvent;
    /// <summary>Exactly once per connection, last.</summary>
    OnClosed: TWebSocketEndEvent;
    /// <summary>A handler raised. The place to log it.</summary>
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

  /// <summary>Protocol of a connection whose handshake is done. Swapped in after 101 (Become).</summary>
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
