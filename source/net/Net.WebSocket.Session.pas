unit Net.WebSocket.Session;

{ The protocol state of one open WebSocket, the same for both ends apart from the role. It has no socket, clock, thread
  or lock: whoever drives it makes one call at a time and gives the time as milliseconds of a steady clock.

    Received   bytes that came             -> events
    Send ...   what the user wants to say  -> queued
    TakeOutput what may go out now         -> slices, control frames first
    Expired    the time of NextDeadline    -> events
    HangUp     whether the transport is to end the connection
    TransportEnded  the transport is gone  -> the last events

  Any call may leave output or change NextDeadline and HangUp: look at the three after each. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Types,
  Net.WebSocket.Wire;
{$ENDREGION}

const
  /// <summary>There is no next deadline.</summary>
  WsNoDeadline = High(Int64);

type
  /// <summary>State of the connection. There is only one, and it changes only by the transition table.</summary>
  TWebSocketState = (
    /// <summary>Open.</summary>
    wsOpen,
    /// <summary>Closing has started, and our close frame waits behind earlier messages.</summary>
    wsCloseQueued,
    /// <summary>Our close frame has gone out and we await the peer's.</summary>
    wsCloseSent,
    /// <summary>There is nothing more to receive from the peer (close frame received, or failed), and our close frame has not
/// gone out yet.</summary>
    wsCloseReceived,
    /// <summary>Nothing more to exchange. Just end the transport.</summary>
    wsClosed);

  /// <summary>What the transport should do. whAfterOutput: end after sending all output bytes. whNow: disconnect without
/// waiting.</summary>
  TWebSocketHangUp = (whStay, whAfterOutput, whNow);

  /// <summary>Settings of a session. Times are milliseconds and 0 is off.</summary>
  TWebSocketSettings = record
    Role: TWebSocketRole;
    Deflate: TWebSocketDeflate;
    MaxFrameBytes: Int64;
    MaxMessageBytes: Int64;
    GivePieces: Boolean;
    /// <summary>Splits outgoing messages into frames of this size. Control frames go out in between. If 0, not split.</summary>
    FragmentBytes: NativeInt;
    /// <summary>Time limit to receive one fragmented message.</summary>
    AssemblyLimitMs: Int64;
    /// <summary>Time limit from when closing starts until the transport ends.</summary>
    CloseLimitMs: Int64;
    /// <summary>Time the transport waits for the peer to end the TCP connection after close frames are exchanged. The session
/// itself does not use it.</summary>
    EndLimitMs: Int64;
    /// <summary>Sends a ping if nothing arrives for this long.</summary>
    PingAfterMs: Int64;
    /// <summary>Disconnects if quiet for this much longer after a ping.</summary>
    AnswerLimitMs: Int64;
    /// <summary>Number of pongs waiting that have not gone out. Beyond it the last one is replaced with the answer to the
/// newest ping.</summary>
    MaxWaitingPongs: Integer;
    class function Defaults(ARole: TWebSocketRole): TWebSocketSettings; static;
  end;

  /// <summary>Number of the message sent in pieces. 0 is none.</summary>
  TWebSocketStreamId = type Cardinal;

  /// <summary>One open WebSocket. Takes one call at a time (there is no lock).</summary>
  TWebSocketSession = class
  strict private type
    TInput = (siCloseAsked, siCloseWritten, siPeerClosed, siFailed, siCut);

    TPart = record
      Data: TBytes;
      Tag: UInt64;
      IsLast: Boolean;
    end;

    { a message on its way out }
    TOutgoing = record
      Kind: TWebSocketMessageKind;
      Compress: Boolean;
      Started: Boolean;
      Stream: TWebSocketStreamId;
      { the part under way; a stream that waits for its next part has none }
      HasPart: Boolean;
      Part: TPart;
      Offset: NativeInt;
      { the parts behind it: those from RestFirst up to RestEnd }
      Rest: TArray<TPart>;
      RestFirst: Integer;
      RestEnd: Integer;
    end;
    POutgoing = ^TOutgoing;

    TControl = record
      Opcode: Byte;
      Data: TBytes;
    end;
  strict private const
    MaxWaitingPings = 32;
    Transitions: array[TWebSocketState, TInput] of TWebSocketState = (
      { close asked,    close written,   peer closed,     failed,          cut }
      (wsCloseQueued,   wsOpen,          wsCloseReceived, wsCloseReceived, wsClosed),
      (wsCloseQueued,   wsCloseSent,     wsCloseReceived, wsClosed,        wsClosed),
      (wsCloseSent,     wsCloseSent,     wsClosed,        wsClosed,        wsClosed),
      (wsCloseReceived, wsClosed,        wsCloseReceived, wsCloseReceived, wsClosed),
      (wsClosed,        wsClosed,        wsClosed,        wsClosed,        wsClosed));
  strict private
    FSettings: TWebSocketSettings;
    FReader: TWebSocketReader;
    FWriter: TWebSocketWriter;
    FIncoming: TWebSocketEvents;
    FState: TWebSocketState;
    FCut: Boolean;
    FFailureTold: Boolean;
    FEndTold: Boolean;
    { the close frames of both sides }
    FClosePayload: TBytes;
    FPeerCode: Word;
    FPeerReason: string;
    FBothClosed: Boolean;
    { what waits to go out: a ring of messages, and the control frames that go before them }
    FQueue: TArray<TOutgoing>;
    FQueueFirst: Integer;
    FQueueCount: Integer;
    FPendingBytes: Int64;
    FLastStream: TWebSocketStreamId;
    FControls: TArray<TControl>;
    FControlCount: Integer;
    FPongCount: Integer;
    { deadlines }
    FCloseDeadline: Int64;
    FAssemblyDeadline: Int64;
    FAssemblySerial: Cardinal;
    FQuietDeadline: Int64;
    FAwaitingAnswer: Boolean;
    procedure Shift(AInput: TInput);
    procedure LeaveOpen(ANow: Int64);
    procedure Fail(ANow: Int64; AFailure: TNetFailure; ACode: Word; const AText: string;
      var AEvents: TWebSocketEvents);
    procedure Cut(AFailure: TNetFailure; const AText: string; var AEvents: TWebSocketEvents);
    procedure TellFailure(AFailure: TNetFailure; ACode: Word; const AText: string; var AEvents: TWebSocketEvents);
    procedure PeerClosed(ANow: Int64; const AEvent: TWebSocketEvent);
    procedure DropQueue(var AEvents: TWebSocketEvents);
    function QueueAt(APosition: Integer): POutgoing;
    function Enqueue: POutgoing;
    procedure AddControl(AOpcode: Byte; const AData: TBytes);
    procedure AnswerPing(const AData: TBytes);
    procedure WriteOneControl(var AOutput: TWebSocketOutput);
    function WriteOneFrame(var AOutput: TWebSocketOutput): Boolean;
  public
    /// <summary>Created when the handshake is done. ANow is milliseconds of a clock that never stops.</summary>
    constructor Create(const ASettings: TWebSocketSettings; ANow: Int64);
    destructor Destroy; override;

    /// <summary>Puts in received bytes. Answers a ping by itself, and a close frame with a close.</summary>
    procedure Received(ANow: Int64; ASource: PByte; ACount: NativeInt; var AEvents: TWebSocketEvents); overload;
    /// <summary>Puts in received bytes.</summary>
    procedure Received(ANow: Int64; const ABytes: TBytes; var AEvents: TWebSocketEvents); overload;

    /// <summary>Queues a message. For text AData is UTF-8. The array is not copied, so do not modify it. False if closing, and
    ///   then there is no event of ATag. If True, ATag comes once, carried on a chunk that went out or as
    ///   wekSendFailed.</summary>
    function Send(AKind: TWebSocketMessageKind; const AData: TBytes; ATag: UInt64 = 0): Boolean;
    /// <summary>Queues a text message.</summary>
    function SendText(const AText: string; ATag: UInt64 = 0): Boolean;
    /// <summary>Queues a message to be sent in pieces. Later messages wait until it ends. 0 if closing. Not compressed.</summary>
    function OpenStream(AKind: TWebSocketMessageKind): TWebSocketStreamId;
    /// <summary>The next piece of a message. A message already opened can be finished even after closing has started. False if
/// there is no such message.</summary>
    function SendPiece(AStream: TWebSocketStreamId; const AData: TBytes; AIsLast: Boolean; ATag: UInt64 = 0): Boolean;
    /// <summary>Sends a ping. The body is up to 125 bytes. False if closing or many pings are waiting.</summary>
    function Ping(const AData: TBytes = nil): Boolean;
    /// <summary>Starts closing. The close frame goes out after messages handed over earlier. Code 0 is a close without a code.
    ///   From the second time it returns False and nothing happens. ENetError for a code that cannot be sent.</summary>
    function Close(ANow: Int64; ACode: Integer = WsCloseNormal; const AReason: string = ''): Boolean;
    /// <summary>Disconnects without a close frame.</summary>
    procedure Abort(var AEvents: TWebSocketEvents);

    /// <summary>Gives out things to send until ABudget bytes are filled. Frames are not cut, so it may exceed by one. The more
    ///   often you take in small amounts, the sooner control frames go out. True if anything was given.</summary>
    function TakeOutput(ABudget: Int64; var AOutput: TWebSocketOutput): Boolean;
    /// <summary>Whether TakeOutput has something to give now.</summary>
    function HasOutput: Boolean;

    /// <summary>The next deadline. WsNoDeadline if none.</summary>
    function NextDeadline: Int64;
    /// <summary>Checks whether deadlines passed and does what is due. May be called early. AExcused: we may not have been
    ///   reading. Those time limits are measured again without blaming the peer's silence. The close time limit
    ///   stays.</summary>
    procedure Expired(ANow: Int64; var AEvents: TWebSocketEvents; AExcused: Boolean = False);

    /// <summary>The message at the head of the queue that awaits its next piece. All behind it wait for this. 0 if none.</summary>
    function WaitingStream: TWebSocketStreamId;

    /// <summary>Whether the transport should be ended.</summary>
    function HangUp: TWebSocketHangUp;
    /// <summary>The transport has ended. Raises the failures of remaining sends and wekEnded once.</summary>
    procedure TransportEnded(var AEvents: TWebSocketEvents);

    property State: TWebSocketState read FState;
    /// <summary>Close code the peer gave. 0 if no close frame was received.</summary>
    property PeerCode: Word read FPeerCode;
    property PeerReason: string read FPeerReason;
    /// <summary>Plain bytes the user gave that wait in the queue.</summary>
    property PendingBytes: Int64 read FPendingBytes;
    /// <summary>Number of pongs waiting.</summary>
    property WaitingPongs: Integer read FPongCount;
  end;

implementation

resourcestring
  SWsPingData = '핑의 본문은 125바이트까지: %d';
  SWsAssemblyLate = '조각난 메시지가 시한 안에 끝나지 않음';
  SWsCloseLate = '닫기가 시한 안에 끝나지 않음';
  SWsNoAnswer = '핑에 답이 없음';

function Later(ANow, ADelayMs: Int64): Int64;
begin
  if ADelayMs <= 0 then
    Exit(WsNoDeadline);
  Result := ANow + ADelayMs;
end;

{ TWebSocketSettings }

class function TWebSocketSettings.Defaults(ARole: TWebSocketRole): TWebSocketSettings;
begin
  Result.Role := ARole;
  Result.Deflate := TWebSocketDeflate.Off;
  Result.MaxFrameBytes := 0;
  Result.MaxMessageBytes := WsDefaultMessageLimit;
  Result.GivePieces := False;
  Result.FragmentBytes := WsDefaultFragmentBytes;
  Result.AssemblyLimitMs := 0;
  if ARole = wrServer then
    Result.AssemblyLimitMs := 60000;
  Result.CloseLimitMs := 3000;
  Result.EndLimitMs := 1000;
  Result.PingAfterMs := 0;
  Result.AnswerLimitMs := 10000;
  Result.MaxWaitingPongs := 32;
end;

{ TWebSocketSession }

constructor TWebSocketSession.Create(const ASettings: TWebSocketSettings; ANow: Int64);
begin
  inherited Create;
  FSettings := ASettings;
  if FSettings.MaxWaitingPongs < 1 then
    FSettings.MaxWaitingPongs := 1;

  var Reading := TWebSocketReadOptions.Defaults(ASettings.Role);
  Reading.Deflate := ASettings.Deflate.Enabled;
  Reading.MaxFrameBytes := ASettings.MaxFrameBytes;
  Reading.MaxMessageBytes := ASettings.MaxMessageBytes;
  Reading.GivePieces := ASettings.GivePieces;
  FReader := TWebSocketReader.Create(Reading);
  FWriter := TWebSocketWriter.Create(ASettings.Role, ASettings.Deflate, ASettings.FragmentBytes);

  FCloseDeadline := WsNoDeadline;
  FAssemblyDeadline := WsNoDeadline;
  FQuietDeadline := Later(ANow, FSettings.PingAfterMs);
end;

destructor TWebSocketSession.Destroy;
begin
  FReader.Free;
  FWriter.Free;
  inherited;
end;

{ state }

procedure TWebSocketSession.Shift(AInput: TInput);
begin
  FState := Transitions[FState, AInput];
end;

{ the limit runs from the first step of the closing, whoever took it }
procedure TWebSocketSession.LeaveOpen(ANow: Int64);
begin
  if FState = wsOpen then
    FCloseDeadline := Later(ANow, FSettings.CloseLimitMs);
  FQuietDeadline := WsNoDeadline;
end;

procedure TWebSocketSession.TellFailure(AFailure: TNetFailure; ACode: Word; const AText: string;
  var AEvents: TWebSocketEvents);
begin
  if FFailureTold then
    Exit;
  FFailureTold := True;
  AEvents.AddFailure(AFailure, ACode, AText);
end;

{ RFC 6455, 7.1.7. The peer broke the rules, so what waits for it is dropped and our close goes out next. }
procedure TWebSocketSession.Fail(ANow: Int64; AFailure: TNetFailure; ACode: Word; const AText: string;
  var AEvents: TWebSocketEvents);
begin
  FReader.Stop;
  FAssemblyDeadline := WsNoDeadline;
  { already closing: a second close frame may not go out, there is nothing left to say }
  if FState <> wsOpen then
  begin
    Cut(AFailure, AText, AEvents);
    Exit;
  end;

  LeaveOpen(ANow);
  Shift(siFailed);
  TellFailure(AFailure, ACode, AText, AEvents);
  DropQueue(AEvents);
  FControlCount := 0;
  FControls := nil;
  FPongCount := 0;
  FClosePayload := WebSocketBuildClose(ACode, '');
end;

procedure TWebSocketSession.Cut(AFailure: TNetFailure; const AText: string; var AEvents: TWebSocketEvents);
begin
  if FCut then
    Exit;
  FCut := True;
  Shift(siCut);
  FReader.Stop;
  FCloseDeadline := WsNoDeadline;
  FAssemblyDeadline := WsNoDeadline;
  FQuietDeadline := WsNoDeadline;
  if AFailure <> nfNone then
    TellFailure(AFailure, WsCloseAbnormal, AText, AEvents);
  DropQueue(AEvents);
  FControlCount := 0;
  FControls := nil;
  FPongCount := 0;
end;

procedure TWebSocketSession.PeerClosed(ANow: Int64; const AEvent: TWebSocketEvent);
begin
  FPeerCode := AEvent.Code;
  FPeerReason := AEvent.Text;
  FAssemblyDeadline := WsNoDeadline;
  { ours is out, or waits in the queue: then it is the answer }
  if FState = wsOpen then
  begin
    var Answer: Integer := AEvent.Code;
    if Answer = WsCloseNoCode then
      Answer := WsCloseNormal;
    FClosePayload := WebSocketBuildClose(Answer, '');
  end;
  if FState = wsCloseSent then
    FBothClosed := True;
  LeaveOpen(ANow);
  Shift(siPeerClosed);
end;

function TWebSocketSession.HangUp: TWebSocketHangUp;
begin
  if FCut then
    Result := whNow
  else if FState = wsClosed then
    Result := whAfterOutput
  else
    Result := whStay;
end;

procedure TWebSocketSession.TransportEnded(var AEvents: TWebSocketEvents);
begin
  if FEndTold then
    Exit;
  FEndTold := True;
  Cut(nfNone, '', AEvents);

  var Event := Default(TWebSocketEvent);
  Event.Kind := wekEnded;
  Event.Completed := FBothClosed;
  Event.Code := FPeerCode;
  if Event.Code = 0 then
    Event.Code := WsCloseAbnormal;
  Event.Text := FPeerReason;
  AEvents.Add(Event);
end;

procedure TWebSocketSession.Abort(var AEvents: TWebSocketEvents);
begin
  Cut(nfNone, '', AEvents);
end;

function TWebSocketSession.Close(ANow: Int64; ACode: Integer; const AReason: string): Boolean;
begin
  { a wrong code is told whatever the state: it is an error in the program }
  var Payload := WebSocketBuildClose(ACode, AReason);
  Result := FState = wsOpen;
  if not Result then
    Exit;
  FClosePayload := Payload;
  LeaveOpen(ANow);
  Shift(siCloseAsked);
end;

{ receiving }

procedure TWebSocketSession.Received(ANow: Int64; const ABytes: TBytes; var AEvents: TWebSocketEvents);
begin
  if ABytes <> nil then
    Received(ANow, @ABytes[0], Length(ABytes), AEvents);
end;

procedure TWebSocketSession.Received(ANow: Int64; ASource: PByte; ACount: NativeInt; var AEvents: TWebSocketEvents);
begin
  if (ACount <= 0) or FReader.Ended then
    Exit;

  { whatever comes is a sign of life, not only a pong }
  if FState = wsOpen then
  begin
    FAwaitingAnswer := False;
    FQuietDeadline := Later(ANow, FSettings.PingAfterMs);
  end;
  if FAssemblyDeadline <= ANow then
  begin
    Fail(ANow, nfTimeout, WsClosePolicy, SWsAssemblyLate, AEvents);
    Exit;
  end;

  FReader.Feed(ASource, ACount, FIncoming);
  for var I := 0 to FIncoming.Count - 1 do
    case FIncoming.Items[I].Kind of
      wekClose:
        PeerClosed(ANow, FIncoming.Items[I]);
      wekFailure:
        Fail(ANow, FIncoming.Items[I].Failure, FIncoming.Items[I].Code, FIncoming.Items[I].Text, AEvents);
      wekPing:
        begin
          AEvents.Add(FIncoming.Items[I]);
          AnswerPing(FIncoming.Items[I].Data);
        end;
    else
      AEvents.Add(FIncoming.Items[I]);
    end;
  FIncoming.Clear;

  if not FReader.Assembling then
    FAssemblyDeadline := WsNoDeadline
  else if FReader.AssemblySerial <> FAssemblySerial then
  begin
    FAssemblySerial := FReader.AssemblySerial;
    FAssemblyDeadline := Later(ANow, FSettings.AssemblyLimitMs);
  end;
end;

{ time }

function TWebSocketSession.NextDeadline: Int64;
begin
  Result := WsNoDeadline;
  if FEndTold then
    Exit;
  Result := FCloseDeadline;
  if FAssemblyDeadline < Result then
    Result := FAssemblyDeadline;
  if FQuietDeadline < Result then
    Result := FQuietDeadline;
end;

procedure TWebSocketSession.Expired(ANow: Int64; var AEvents: TWebSocketEvents; AExcused: Boolean);
begin
  if FEndTold then
    Exit;
  if FCloseDeadline <= ANow then
    Cut(nfTimeout, SWsCloseLate, AEvents);
  if AExcused then
  begin
    if FAssemblyDeadline <= ANow then
      FAssemblyDeadline := Later(ANow, FSettings.AssemblyLimitMs);
    if FAwaitingAnswer and (FQuietDeadline <= ANow) then
    begin
      FAwaitingAnswer := False;
      FQuietDeadline := Later(ANow, FSettings.PingAfterMs);
    end;
  end;
  if FAssemblyDeadline <= ANow then
    Fail(ANow, nfTimeout, WsClosePolicy, SWsAssemblyLate, AEvents);
  if FQuietDeadline > ANow then
    Exit;

  if FAwaitingAnswer then
  begin
    Cut(nfTimeout, SWsNoAnswer, AEvents);
    Exit;
  end;
  AddControl(WsOpPing, nil);
  if FSettings.AnswerLimitMs > 0 then
  begin
    FAwaitingAnswer := True;
    FQuietDeadline := Later(ANow, FSettings.AnswerLimitMs);
  end
  else
    FQuietDeadline := Later(ANow, FSettings.PingAfterMs);
end;

{ the queue of messages }

function TWebSocketSession.QueueAt(APosition: Integer): POutgoing;
begin
  Result := @FQueue[(FQueueFirst + APosition) and High(FQueue)];
end;

function TWebSocketSession.Enqueue: POutgoing;
begin
  if FQueueCount = Length(FQueue) then
  begin
    { the size stays a power of two: QueueAt wraps with a mask }
    var Larger: TArray<TOutgoing> := nil;
    var Size := FQueueCount * 2;
    if Size = 0 then
      Size := 4;
    SetLength(Larger, Size);
    for var I := 0 to FQueueCount - 1 do
      Larger[I] := QueueAt(I)^;
    FQueue := Larger;
    FQueueFirst := 0;
  end;
  Inc(FQueueCount);
  Result := QueueAt(FQueueCount - 1);
end;

function TWebSocketSession.Send(AKind: TWebSocketMessageKind; const AData: TBytes; ATag: UInt64): Boolean;
begin
  Result := FState = wsOpen;
  if not Result then
    Exit;

  var Outgoing := Enqueue;
  Outgoing^.Kind := AKind;
  Outgoing^.Compress := FSettings.Deflate.Enabled;
  Outgoing^.HasPart := True;
  Outgoing^.Part.Data := AData;
  Outgoing^.Part.Tag := ATag;
  Outgoing^.Part.IsLast := True;
  Inc(FPendingBytes, Length(AData));
end;

function TWebSocketSession.SendText(const AText: string; ATag: UInt64): Boolean;
begin
  if FState <> wsOpen then
    Exit(False);
  Result := Send(wmText, TEncoding.UTF8.GetBytes(AText), ATag);
end;

function TWebSocketSession.OpenStream(AKind: TWebSocketMessageKind): TWebSocketStreamId;
begin
  if FState <> wsOpen then
    Exit(0);

  Inc(FLastStream);
  if FLastStream = 0 then
    Inc(FLastStream);
  Result := FLastStream;
  var Outgoing := Enqueue;
  Outgoing^.Kind := AKind;
  Outgoing^.Stream := Result;
end;

function TWebSocketSession.SendPiece(AStream: TWebSocketStreamId; const AData: TBytes; AIsLast: Boolean;
  ATag: UInt64): Boolean;
begin
  Result := False;
  if AStream = 0 then
    Exit;

  for var I := 0 to FQueueCount - 1 do
  begin
    var Outgoing := QueueAt(I);
    if Outgoing^.Stream <> AStream then
      Continue;

    var Part: TPart;
    Part.Data := AData;
    Part.Tag := ATag;
    Part.IsLast := AIsLast;
    if not Outgoing^.HasPart then
    begin
      Outgoing^.Part := Part;
      Outgoing^.HasPart := True;
      Outgoing^.Offset := 0;
    end
    else
    begin
      var Newest := Outgoing^.Part.IsLast;
      if Outgoing^.RestEnd > Outgoing^.RestFirst then
        Newest := Outgoing^.Rest[Outgoing^.RestEnd - 1].IsLast;
      { the message has its end already }
      if Newest then
        Exit;
      if Outgoing^.RestEnd = Length(Outgoing^.Rest) then
        if Outgoing^.RestFirst > Outgoing^.RestEnd div 2 then
        begin
          for var J := Outgoing^.RestFirst to Outgoing^.RestEnd - 1 do
          begin
            Outgoing^.Rest[J - Outgoing^.RestFirst] := Outgoing^.Rest[J];
            Outgoing^.Rest[J].Data := nil;
          end;
          Dec(Outgoing^.RestEnd, Outgoing^.RestFirst);
          Outgoing^.RestFirst := 0;
        end
        else
          SetLength(Outgoing^.Rest, Outgoing^.RestEnd * 2 + 4);
      Outgoing^.Rest[Outgoing^.RestEnd] := Part;
      Inc(Outgoing^.RestEnd);
    end;
    Inc(FPendingBytes, Length(AData));
    Exit(True);
  end;
end;

procedure TWebSocketSession.DropQueue(var AEvents: TWebSocketEvents);

  procedure Tell(ATag: UInt64);
  begin
    if ATag = 0 then
      Exit;
    var Event := Default(TWebSocketEvent);
    Event.Kind := wekSendFailed;
    Event.Failure := nfClosed;
    Event.Tag := ATag;
    AEvents.Add(Event);
  end;

begin
  for var I := 0 to FQueueCount - 1 do
  begin
    var Outgoing := QueueAt(I);
    if Outgoing^.HasPart then
      Tell(Outgoing^.Part.Tag);
    for var J := Outgoing^.RestFirst to Outgoing^.RestEnd - 1 do
      Tell(Outgoing^.Rest[J].Tag);
  end;
  FQueue := nil;
  FQueueFirst := 0;
  FQueueCount := 0;
  FPendingBytes := 0;
end;

{ control frames }

procedure TWebSocketSession.AddControl(AOpcode: Byte; const AData: TBytes);
begin
  if FControlCount = Length(FControls) then
    SetLength(FControls, FControlCount * 2 + 2);
  FControls[FControlCount].Opcode := AOpcode;
  FControls[FControlCount].Data := AData;
  Inc(FControlCount);
  if AOpcode = WsOpPong then
    Inc(FPongCount);
end;

procedure TWebSocketSession.AnswerPing(const AData: TBytes);
begin
  { nothing goes out behind our close frame }
  if not (FState in [wsOpen, wsCloseQueued]) then
    Exit;
  if FPongCount < FSettings.MaxWaitingPongs then
  begin
    AddControl(WsOpPong, AData);
    Exit;
  end;

  { RFC 6455, 5.5.3 allows answering the most recent ping only }
  for var I := FControlCount - 1 downto 0 do
    if FControls[I].Opcode = WsOpPong then
    begin
      FControls[I].Data := AData;
      Break;
    end;
end;

function TWebSocketSession.Ping(const AData: TBytes): Boolean;
begin
  if Length(AData) > WsMaxControlBytes then
    raise ENetError.CreateFmt(SWsPingData, [Length(AData)]);
  Result := (FState = wsOpen) and (FControlCount - FPongCount < MaxWaitingPings);
  if Result then
    AddControl(WsOpPing, AData);
end;

{ sending }

procedure TWebSocketSession.WriteOneControl(var AOutput: TWebSocketOutput);
begin
  var Control := FControls[0];
  for var I := 1 to FControlCount - 1 do
    FControls[I - 1] := FControls[I];
  Dec(FControlCount);
  FControls[FControlCount].Data := nil;
  if Control.Opcode = WsOpPong then
    Dec(FPongCount);
  FWriter.WriteControl(Control.Opcode, Control.Data, AOutput);
end;

{ the next frame of the first message. False: it waits for its next part }
function TWebSocketSession.WriteOneFrame(var AOutput: TWebSocketOutput): Boolean;
begin
  var Outgoing := QueueAt(0);
  Result := Outgoing^.HasPart;
  if not Result then
    Exit;

  var Before := Outgoing^.Offset;
  var IsLast := Outgoing^.Part.IsLast;
  var PartDone := FWriter.WriteNext(Outgoing^.Kind, Outgoing^.Part.Data, Outgoing^.Offset, Outgoing^.Started, IsLast,
    Outgoing^.Compress, AOutput);
  var Credit := Outgoing^.Offset - Before;
  Dec(FPendingBytes, Credit);
  AOutput.Items[AOutput.Count - 1].Credit := Credit;
  if not PartDone then
    Exit;

  AOutput.Items[AOutput.Count - 1].Tag := Outgoing^.Part.Tag;
  if IsLast then
  begin
    Outgoing^ := Default(TOutgoing);
    FQueueFirst := (FQueueFirst + 1) and High(FQueue);
    Dec(FQueueCount);
    Exit;
  end;

  Outgoing^.Offset := 0;
  Outgoing^.HasPart := Outgoing^.RestEnd > Outgoing^.RestFirst;
  if Outgoing^.HasPart then
  begin
    Outgoing^.Part := Outgoing^.Rest[Outgoing^.RestFirst];
    Outgoing^.Rest[Outgoing^.RestFirst].Data := nil;
    Inc(Outgoing^.RestFirst);
  end
  else
    Outgoing^.Part.Data := nil;
end;

function TWebSocketSession.WaitingStream: TWebSocketStreamId;
begin
  Result := 0;
  if (FQueueCount > 0) and not QueueAt(0)^.HasPart then
    Result := QueueAt(0)^.Stream;
end;

function TWebSocketSession.HasOutput: Boolean;
begin
  if FState in [wsCloseSent, wsClosed] then
    Exit(False);
  if FControlCount > 0 then
    Exit(True);
  if FQueueCount > 0 then
    Exit(QueueAt(0)^.HasPart);
  Result := FState in [wsCloseQueued, wsCloseReceived];
end;

function TWebSocketSession.TakeOutput(ABudget: Int64; var AOutput: TWebSocketOutput): Boolean;
begin
  var Start := AOutput.Total;
  while (AOutput.Total - Start < ABudget) and not (FState in [wsCloseSent, wsClosed]) do
    if FControlCount > 0 then
      WriteOneControl(AOutput)
    else if FQueueCount > 0 then
    begin
      if not WriteOneFrame(AOutput) then
        Break;
    end
    else if FState in [wsCloseQueued, wsCloseReceived] then
    begin
      FWriter.WriteControl(WsOpClose, FClosePayload, AOutput);
      if FPeerCode <> 0 then
        FBothClosed := True;
      Shift(siCloseWritten);
    end
    else
      Break;
  Result := AOutput.Total > Start;
end;

end.
