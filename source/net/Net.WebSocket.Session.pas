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
  /// <summary>다음 기한이 없다.</summary>
  WsNoDeadline = High(Int64);

type
  /// <summary>연결의 상태. 하나뿐이고 전이표로만 바뀐다.</summary>
  TWebSocketState = (
    /// <summary>열려 있다.</summary>
    wsOpen,
    /// <summary>닫기를 시작했고, 우리 닫기 프레임이 앞선 메시지 뒤에서 기다린다.</summary>
    wsCloseQueued,
    /// <summary>우리 닫기 프레임이 나갔고 상대의 것을 기다린다.</summary>
    wsCloseSent,
    /// <summary>상대에게서 더 받을 것이 없고(닫기 프레임을 받았거나 실패했다) 우리 닫기 프레임이 아직 나가지 않았다.</summary>
    wsCloseReceived,
    /// <summary>더 주고받을 것이 없다. 전송을 끝내면 된다.</summary>
    wsClosed);

  /// <summary>전송이 할 일. whAfterOutput: 내놓은 바이트를 다 보낸 뒤 끝낸다. whNow: 기다리지 않고 끊는다.</summary>
  TWebSocketHangUp = (whStay, whAfterOutput, whNow);

  /// <summary>세션의 설정. 시간은 밀리초이고 0 이면 꺼짐이다.</summary>
  TWebSocketSettings = record
    Role: TWebSocketRole;
    Deflate: TWebSocketDeflate;
    MaxFrameBytes: Int64;
    MaxMessageBytes: Int64;
    GivePieces: Boolean;
    /// <summary>보내는 메시지를 이 크기의 프레임으로 나눈다. 그 사이로 제어 프레임이 나간다. 0 이면 나누지 않는다.</summary>
    FragmentBytes: NativeInt;
    /// <summary>조각난 메시지 하나를 받는 시한.</summary>
    AssemblyLimitMs: Int64;
    /// <summary>닫기를 시작한 때부터 전송이 끝날 때까지의 시한.</summary>
    CloseLimitMs: Int64;
    /// <summary>닫기를 주고받은 뒤 상대가 TCP 연결을 끝내기를 전송이 기다리는 시간. 세션 자신은 쓰지 않는다.</summary>
    EndLimitMs: Int64;
    /// <summary>이만큼 아무것도 오지 않으면 핑을 보낸다.</summary>
    PingAfterMs: Int64;
    /// <summary>핑 뒤에 이만큼 더 조용하면 끊는다.</summary>
    AnswerLimitMs: Int64;
    /// <summary>나가지 못하고 기다리는 퐁의 수. 넘치면 마지막 것을 가장 새 핑의 답으로 바꾼다.</summary>
    MaxWaitingPongs: Integer;
    class function Defaults(ARole: TWebSocketRole): TWebSocketSettings; static;
  end;

  /// <summary>조각으로 보내는 메시지의 번호. 0 은 없음이다.</summary>
  TWebSocketStreamId = type Cardinal;

  /// <summary>열린 WebSocket 하나. 한 번에 한 호출만 받는다(잠금이 없다).</summary>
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
    /// <summary>핸드셰이크가 끝난 때에 만든다. ANow 는 멈추지 않는 시계의 밀리초다.</summary>
    constructor Create(const ASettings: TWebSocketSettings; ANow: Int64);
    destructor Destroy; override;

    /// <summary>받은 바이트를 넣는다. 핑에는 스스로 답하고, 닫기 프레임에는 닫기로 답한다.</summary>
    procedure Received(ANow: Int64; ASource: PByte; ACount: NativeInt; var AEvents: TWebSocketEvents); overload;
    /// <summary>받은 바이트를 넣는다.</summary>
    procedure Received(ANow: Int64; const ABytes: TBytes; var AEvents: TWebSocketEvents); overload;

    /// <summary>메시지를 줄에 세운다. 글이면 AData 는 UTF-8 이다. 배열은 복사하지 않으므로 고치지 않는다. 닫는 중이면 거짓이고,
    ///   그때는 ATag 의 사건이 없다. 참이면 ATag 는 한 번, 나간 토막에 실리거나 wekSendFailed 로 온다.</summary>
    function Send(AKind: TWebSocketMessageKind; const AData: TBytes; ATag: UInt64 = 0): Boolean;
    /// <summary>글 메시지를 줄에 세운다.</summary>
    function SendText(const AText: string; ATag: UInt64 = 0): Boolean;
    /// <summary>조각으로 보낼 메시지를 줄에 세운다. 끝날 때까지 뒤의 메시지는 기다린다. 닫는 중이면 0. 압축하지 않는다.</summary>
    function OpenStream(AKind: TWebSocketMessageKind): TWebSocketStreamId;
    /// <summary>메시지의 다음 조각. 닫기를 시작한 뒤에도 이미 연 메시지는 끝낼 수 있다. 없는 메시지면 거짓.</summary>
    function SendPiece(AStream: TWebSocketStreamId; const AData: TBytes; AIsLast: Boolean; ATag: UInt64 = 0): Boolean;
    /// <summary>핑을 보낸다. 본문은 125바이트까지다. 닫는 중이거나 기다리는 핑이 많으면 거짓.</summary>
    function Ping(const AData: TBytes = nil): Boolean;
    /// <summary>닫기를 시작한다. 닫기 프레임은 앞서 맡긴 메시지 뒤에 나간다. 코드 0 은 코드 없는 닫기다. 두 번째부터는 거짓이고 아무
    ///   일도 없다. 보낼 수 없는 코드면 ENetError.</summary>
    function Close(ANow: Int64; ACode: Integer = WsCloseNormal; const AReason: string = ''): Boolean;
    /// <summary>닫기 프레임 없이 끊는다.</summary>
    procedure Abort(var AEvents: TWebSocketEvents);

    /// <summary>보낼 것을 ABudget 바이트가 찰 때까지 내놓는다. 프레임은 자르지 않으므로 하나만큼 넘을 수 있다. 조금씩 자주 받아 갈수록
    ///   제어 프레임이 빨리 나간다. 하나라도 내놓았으면 참.</summary>
    function TakeOutput(ABudget: Int64; var AOutput: TWebSocketOutput): Boolean;
    /// <summary>TakeOutput 이 지금 내놓을 것이 있는가.</summary>
    function HasOutput: Boolean;

    /// <summary>다음 기한. 없으면 WsNoDeadline.</summary>
    function NextDeadline: Int64;
    /// <summary>기한이 지났는지 보고 할 일을 한다. 일찍 불러도 된다. AExcused: 우리가 읽지 않고 있었을 수 있다. 상대의 침묵을
    ///   묻지 않고 그 시한들을 다시 잰다. 닫기의 시한은 그대로다.</summary>
    procedure Expired(ANow: Int64; var AEvents: TWebSocketEvents; AExcused: Boolean = False);

    /// <summary>줄의 맨 앞에서 다음 조각을 기다리는 메시지. 뒤의 것이 모두 이것을 기다린다. 없으면 0.</summary>
    function WaitingStream: TWebSocketStreamId;

    /// <summary>전송을 끝내야 하는가.</summary>
    function HangUp: TWebSocketHangUp;
    /// <summary>전송이 끝났다. 남은 보내기의 실패와 wekEnded 를 한 번 낸다.</summary>
    procedure TransportEnded(var AEvents: TWebSocketEvents);

    property State: TWebSocketState read FState;
    /// <summary>상대가 준 닫기 코드. 닫기 프레임을 받지 않았으면 0.</summary>
    property PeerCode: Word read FPeerCode;
    property PeerReason: string read FPeerReason;
    /// <summary>줄에서 기다리는, 사용자가 준 평문 바이트.</summary>
    property PendingBytes: Int64 read FPendingBytes;
    /// <summary>기다리는 퐁의 수.</summary>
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
