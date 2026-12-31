/// <summary>
///   Reads an HTTP response body split into lines and Server-Sent Events.
/// </summary>
/// <remarks>
///   <list type="bullet">
///     <item><c>TLineSplitter</c>: splits byte pieces into lines (LF, CRLF, CR, including lines and CRLF that straddle
///       piece boundaries).</item>
///     <item><c>TSseParser</c>: event stream interpretation of WHATWG HTML "Server-sent events".</item>
///     <item><c>THttpLinesSink</c>, <c>THttpSseSink</c>: connected to a <c>TClientRequest</c> with <c>Connect</c>, pass
///       lines and events as they arrive. Non-2xx bodies are not passed but collected.</item>
///   </list>
///   <para>Used by streaming responses of LLM providers (SSE <c>data:</c> lines, Ollama's NDJSON lines) and MCP
///   Streamable HTTP.</para>
/// </remarks>
unit Net.HttpSse;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,

  Net.Http.Headers,
  Net.Http.Client;
{$ENDREGION}

const
  /// <summary>Default limit of one line (bytes). Keeps a stream that never sends a line break from exhausting
/// memory.</summary>
  LINE_MAX_DEFAULT = 1 * 1024 * 1024;
  /// <summary>
  ///   Default limit (characters, UTF-16) of the <c>data</c> gathered for one SSE event. Keeps a stream of endless
  ///   <c>data:</c> lines without a blank line from exhausting memory.
  /// </summary>
  SSE_EVENT_MAX_DEFAULT = 8 * 1024 * 1024;

type
  /// <summary>Callback receiving one line. Line break characters are removed.</summary>
  THttpLineProc = reference to procedure(const ALine: string);

  /// <summary>One Server-Sent Events event.</summary>
  TSseEvent = record
    /// <summary>Event type. <c>message</c> if there is no <c>event:</c> field.</summary>
    EventType: string;
    /// <summary>
    ///   The <c>data:</c> lines joined with LF (one trailing LF removed).
    /// </summary>
    Data: string;
    /// <summary>The last event ID (<c>id:</c>) when this event was sent. Sent as <c>Last-Event-ID</c> on reconnect.</summary>
    LastEventId: string;
  end;

  /// <summary>Callback receiving one event.</summary>
  TSseEventProc = reference to procedure(const AEvent: TSseEvent);

  /// <summary>A stream that exceeded the line limit.</summary>
  ELineTooLong = class(Exception);

  /// <summary>A stream in which the <c>data</c> of one SSE event exceeded the limit.</summary>
  ESseEventTooLarge = class(ELineTooLong);

  /// <summary>
  ///   Splits byte pieces into UTF-8 lines.
  /// </summary>
  /// <remarks>
  ///   <para>Accepts all three line ends LF, CRLF and CR (WHATWG event stream rules). A CR at the end of a piece
  ///   followed by a piece starting with LF counts as one line end: no extra blank line appears.</para>
  ///   <para>Lines are collected as bytes and decoded at once at the end, so multi-byte characters straddling a piece
  ///   boundary are not broken.</para>
  ///   <para>Warning: not thread safe: the pieces of one response are put in by one thread in order.</para>
  /// </remarks>
  TLineSplitter = class
  strict private
    FBuf: TBytes;
    FLen: Integer;
    FMaxLine: Integer;
    FOnLine: THttpLineProc;
    FPendingCR: Boolean;
    procedure Append(const AData: PByte; ACount: Integer);
    procedure EmitLine;
  public
    /// <summary>Creates with a line callback and a line limit.</summary>
    /// <param name="AOnLine">Called for each line.</param>
    /// <param name="AMaxLine">Limit of one line (bytes). No limit if 0 or less.</param>
    constructor Create(const AOnLine: THttpLineProc; AMaxLine: Integer = LINE_MAX_DEFAULT);
    /// <summary>Puts in one piece. The callback is called for each finished line.</summary>
    /// <exception cref="ELineTooLong">A line exceeded the limit. What was accumulated is discarded.</exception>
    procedure Feed(const AData; ACount: Integer);
    /// <summary>End of stream: if a piece remains without a line break, passes it as the last line.</summary>
    procedure Flush;
    /// <summary>Discards what was accumulated and returns to the initial state.</summary>
    procedure Reset;
  end;

  /// <summary>
  ///   Event stream interpreter (WHATWG HTML "Server-sent events" 9.2.6).
  /// </summary>
  /// <remarks>
  ///   <para>Emits an event at a blank line. Lines starting with <c>:</c> are comments. One space after the <c>:</c>
  ///   following a field name is removed. <c>data</c> is joined with LF, and events without <c>data</c> are not emitted.
  ///   <c>id</c> is ignored if it contains NUL, and <c>retry</c> is accepted only if all digits. Unknown fields are
  ///   discarded.</para>
  ///   <para>Warning: if the stream ends without a blank line, the last event is not emitted (as the standard
  ///   says).</para>
  /// </remarks>
  TSseParser = class
  strict private
    FData: TStringBuilder;
    FEventType: string;
    FHasData: Boolean;
    FLastEventId: string;
    FIdBuffer: string;
    FMaxEventSize: Integer;
    FOnEvent: TSseEventProc;
    FRetryMs: Integer;
    FSeenFirstLine: Boolean;
    FSplitter: TLineSplitter;
    procedure DispatchEvent;
  public
    /// <summary>Creates with an event callback.</summary>
    constructor Create(const AOnEvent: TSseEventProc; AMaxLine: Integer = LINE_MAX_DEFAULT);
    destructor Destroy; override;
    /// <summary>Puts in a byte piece.</summary>
    procedure Feed(const AData; ACount: Integer);
    /// <summary>Puts in one line (without the line break characters).</summary>
    /// <exception cref="ESseEventTooLarge">The data of one event exceeded <see cref="MaxEventSize"/>. What was gathered is discarded.</exception>
    procedure FeedLine(const ALine: string);
    /// <summary>End of stream. An event not closed by a blank line is discarded.</summary>
    procedure Finish;
    /// <summary>Returns to the initial state (keeps the last event ID and the reconnect time).</summary>
    procedure Reset;
    /// <summary>The last event ID received so far.</summary>
    property LastEventId: string read FLastEventId;
    /// <summary>Limit of the data gathered for one event (characters, default <see cref="SSE_EVENT_MAX_DEFAULT"/>). No limit if 0 or less.</summary>
    property MaxEventSize: Integer read FMaxEventSize write FMaxEventSize;
    /// <summary>Reconnect wait (ms) received via <c>retry:</c>. -1 if never received.</summary>
    property RetryMs: Integer read FRetryMs;
  end;

  /// <summary>
  ///   Receives the head and body pieces of the final response. Intermediate responses of followed redirects do not
  ///   come.
  /// </summary>
  /// <remarks>
  ///   Must stay alive until the request ends. A response without a body ends without <c>ResponseStarted</c>, so calling
  ///   <see cref="ReplyEnded"/> at the end calls it once then.
  /// </remarks>
  THttpBodySink = class abstract
  strict private
    FStarted: Boolean;
  public
    /// <summary>Makes the request's response come here (takes over <c>OnHead</c> and <c>OnData</c>). There is no limit on body size.</summary>
    procedure Connect(var ARequest: TClientRequest);
    /// <summary>The response has ended. If no head was received because there was no body, it is received here.</summary>
    procedure ReplyEnded(const AReply: TClientReply);
    /// <summary>Head of the response. Once, before the body.</summary>
    procedure ResponseStarted(AStatusCode: Integer; const AHeaders: THttpHeaders); virtual; abstract;
    /// <summary>A body piece (decompressed). The bytes exist only during this call.</summary>
    procedure Receive(AData: PByte; ACount: Integer); virtual; abstract;
  end;

  /// <summary>
  ///   Passes the response body line by line as it arrives.
  /// </summary>
  /// <remarks>
  ///   <para>Only 2xx responses are passed as lines (with <see cref="RequireContentType"/>, only if of that media type).
  ///   The body of a response not passed is collected in <see cref="Body"/> (limit <see cref="MaxBufferedBody"/>), so
  ///   the JSON of an error response can be read.</para>
  ///   <para>Warning: callbacks are called on the network thread. To touch the screen, hand over with
  ///   <c>TThread.Queue</c>. Exceptions from a callback are swallowed and the pieces after that are discarded.</para>
  ///   <para>Warning: call <see cref="Finish"/> when the response ends so that a last line ending without a line break
  ///   is passed on.</para>
  /// </remarks>
  THttpLineSink = class(THttpBodySink)
  strict private
    FBody: TBytesStream;
    FCancelled: Integer;
    FContentType: string;
    FMaxBufferedBody: Integer;
    FReceived: Int64;
    FRequireContentType: string;
    FStatusCode: Integer;
    FStreaming: Boolean;
    function GetBody: TBytes;
  protected
    /// <summary>One piece received by streaming. Descendants split it into lines or events.</summary>
    procedure FeedBytes(const AData; ACount: Integer); virtual; abstract;
    /// <summary>Finishes descendant state at the end of the response.</summary>
    procedure FinishStream; virtual; abstract;
    /// <summary>Resets descendant state.</summary>
    procedure ResetStream; virtual; abstract;
  public
    constructor Create;
    destructor Destroy; override;
    procedure ResponseStarted(AStatusCode: Integer; const AHeaders: THttpHeaders); override;
    procedure Receive(AData: PByte; ACount: Integer); override;
    /// <summary>Receives no more. Later pieces are discarded (breaking the connection is up to the caller).</summary>
    procedure Cancel;
    /// <summary>The response has ended: passes on the remaining line.</summary>
    procedure Finish;
    /// <summary>Body not passed as lines (a response that is not 2xx or of another type).</summary>
    property Body: TBytes read GetBody;
    /// <summary>The response's Content-Type.</summary>
    property ContentType: string read FContentType;
    /// <summary>Limit of the body collected (bytes, default 1MB). The excess is discarded.</summary>
    property MaxBufferedBody: Integer read FMaxBufferedBody write FMaxBufferedBody;
    /// <summary>Number of body bytes received (after decompression).</summary>
    property Received: Int64 read FReceived;
    /// <summary>If not empty, passes as lines only when Content-Type is this media type (e.g. <c>text/event-stream</c>).</summary>
    property RequireContentType: string read FRequireContentType write FRequireContentType;
    /// <summary>Response status code. 0 before the body starts.</summary>
    property StatusCode: Integer read FStatusCode;
    /// <summary>True if this response is being passed as lines.</summary>
    property Streaming: Boolean read FStreaming;
  end;

  /// <summary>Passes a 2xx response body to a callback line by line (NDJSON, raw SSE lines).</summary>
  THttpLinesSink = class(THttpLineSink)
  strict private
    FSplitter: TLineSplitter;
  protected
    procedure FeedBytes(const AData; ACount: Integer); override;
    procedure FinishStream; override;
    procedure ResetStream; override;
  public
    /// <summary>Creates with a line callback.</summary>
    constructor Create(const AOnLine: THttpLineProc; AMaxLine: Integer = LINE_MAX_DEFAULT);
    destructor Destroy; override;
  end;

  /// <summary>Interprets a 2xx response body as Server-Sent Events and passes each event.</summary>
  THttpSseSink = class(THttpLineSink)
  strict private
    FParser: TSseParser;
    function GetLastEventId: string;
    function GetMaxEventSize: Integer;
    procedure SetMaxEventSize(const AValue: Integer);
  protected
    procedure FeedBytes(const AData; ACount: Integer); override;
    procedure FinishStream; override;
    procedure ResetStream; override;
  public
    /// <summary>Creates with an event callback.</summary>
    constructor Create(const AOnEvent: TSseEventProc; AMaxLine: Integer = LINE_MAX_DEFAULT);
    destructor Destroy; override;
    /// <summary>The last event ID received so far.</summary>
    property LastEventId: string read GetLastEventId;
    /// <summary>Limit of the data gathered for one event (characters). Beyond it nothing more is received (<see cref="THttpLineSink.Cancel"/>).</summary>
    property MaxEventSize: Integer read GetMaxEventSize write SetMaxEventSize;
  end;

/// <summary>Media type of a Content-Type value (lower case without parameters, e.g. <c>text/event-stream</c>).</summary>
function MediaTypeOf(const AContentType: string): string;

implementation

uses
  Net.TextDecode;

const
  BUFFERED_BODY_DEFAULT = 1 * 1024 * 1024;

function MediaTypeOf(const AContentType: string): string;
begin
  Result := AContentType;
  var LAt := Pos(';', Result);
  if (LAt > 0) then
  begin
    Result := Copy(Result, 1, LAt - 1);
  end;

  Result := LowerCase(Trim(Result));
end;

{$REGION 'TLineSplitter'}

constructor TLineSplitter.Create(const AOnLine: THttpLineProc; AMaxLine: Integer);
begin
  inherited Create;
  FOnLine := AOnLine;
  FMaxLine := AMaxLine;
end;

procedure TLineSplitter.Append(const AData: PByte; ACount: Integer);
begin
  if (ACount <= 0) then
  begin
    Exit;
  end;

  if (FMaxLine > 0) and (FLen + ACount > FMaxLine) then
  begin
    Reset;
    raise ELineTooLong.CreateFmt('Line exceeds %d bytes', [FMaxLine]);
  end;

  if (FLen + ACount > Length(FBuf)) then
  begin
    var LCap := Length(FBuf) * 2;
    if (LCap < FLen + ACount) then
    begin
      LCap := FLen + ACount;
    end;

    if (LCap < 256) then
    begin
      LCap := 256;
    end;

    SetLength(FBuf, LCap);
  end;

  Move(AData^, FBuf[FLen], ACount);
  Inc(FLen, ACount);
end;

procedure TLineSplitter.EmitLine;
begin
  // WHATWG 이벤트 스트림: UTF-8 로 풀되 잘못된 바이트는 U+FFFD 로 바꾼다.
  var LLine := Utf8Lenient(FBuf, 0, FLen);
  FLen := 0;
  if Assigned(FOnLine) then
  begin
    FOnLine(LLine);
  end;
end;

procedure TLineSplitter.Feed(const AData; ACount: Integer);
begin
  if (ACount <= 0) then
  begin
    Exit;
  end;

  var LPtr := PByte(@AData);
  var LEnd := LPtr + ACount;

  // 주의: 앞 조각이 CR 로 끝났으면 이 조각 첫 LF 는 그 줄 끝의 짝이다 — 빈 줄로 세면 SSE 이벤트가 둘로 쪼개진다.
  if FPendingCR then
  begin
    FPendingCR := False;
    if (LPtr^ = 10) then
    begin
      Inc(LPtr);
    end;
  end;

  var LStart := LPtr;
  while (LPtr < LEnd) do
  begin
    var LByte := LPtr^;
    if (LByte = 10) or (LByte = 13) then
    begin
      Append(LStart, LPtr - LStart);
      EmitLine;

      if (LByte = 13) then
      begin
        if (LPtr + 1 < LEnd) then
        begin
          if ((LPtr + 1)^ = 10) then
          begin
            Inc(LPtr);
          end;
        end
        else
        begin
          FPendingCR := True;
        end;
      end;

      Inc(LPtr);
      LStart := LPtr;
    end
    else
    begin
      Inc(LPtr);
    end;
  end;

  Append(LStart, LEnd - LStart);
end;

procedure TLineSplitter.Flush;
begin
  FPendingCR := False;
  if (FLen > 0) then
  begin
    EmitLine;
  end;
end;

procedure TLineSplitter.Reset;
begin
  FLen := 0;
  FPendingCR := False;
end;

{$ENDREGION}

{$REGION 'TSseParser'}

constructor TSseParser.Create(const AOnEvent: TSseEventProc; AMaxLine: Integer);
begin
  inherited Create;
  FOnEvent := AOnEvent;
  FRetryMs := -1;
  FMaxEventSize := SSE_EVENT_MAX_DEFAULT;
  FData := TStringBuilder.Create;
  FSplitter := TLineSplitter.Create(
    procedure(const ALine: string)
    begin
      FeedLine(ALine);
    end,
    AMaxLine);
end;

destructor TSseParser.Destroy;
begin
  FSplitter.Free;
  FData.Free;
  inherited;
end;

procedure TSseParser.DispatchEvent;
begin
  FLastEventId := FIdBuffer;

  if not FHasData then
  begin
    FEventType := '';
    Exit;
  end;

  var LEvent: TSseEvent;
  LEvent.Data := FData.ToString;
  if LEvent.Data.EndsWith(#10) then
  begin
    LEvent.Data := LEvent.Data.Substring(0, LEvent.Data.Length - 1);
  end;

  if (FEventType = '') then
  begin
    LEvent.EventType := 'message';
  end
  else
  begin
    LEvent.EventType := FEventType;
  end;

  LEvent.LastEventId := FLastEventId;

  FData.Clear;
  FHasData := False;
  FEventType := '';

  if Assigned(FOnEvent) then
  begin
    FOnEvent(LEvent);
  end;
end;

procedure TSseParser.Feed(const AData; ACount: Integer);
begin
  FSplitter.Feed(AData, ACount);
end;

procedure TSseParser.FeedLine(const ALine: string);
begin
  var LLine := ALine;

  // 스트림 맨 앞의 BOM 하나는 뗀다
  if not FSeenFirstLine then
  begin
    FSeenFirstLine := True;
    if LLine.StartsWith(#$FEFF) then
    begin
      LLine := LLine.Substring(1);
    end;
  end;

  if (LLine = '') then
  begin
    DispatchEvent;
    Exit;
  end;

  if (LLine[1] = ':') then
  begin
    Exit;
  end;

  var LField: string;
  var LValue: string;
  var LColon := Pos(':', LLine);
  if (LColon > 0) then
  begin
    LField := Copy(LLine, 1, LColon - 1);
    LValue := Copy(LLine, LColon + 1, MaxInt);
    if LValue.StartsWith(' ') then
    begin
      LValue := LValue.Substring(1);
    end;
  end
  else
  begin
    LField := LLine;
    LValue := '';
  end;

  if (LField = 'event') then
  begin
    FEventType := LValue;
  end
  else
  if (LField = 'data') then
  begin
    if (FMaxEventSize > 0) and (Int64(FData.Length) + LValue.Length + 1 > FMaxEventSize) then
    begin
      FData.Clear;
      FHasData := False;
      FEventType := '';
      raise ESseEventTooLarge.CreateFmt('SSE event data exceeds %d characters', [FMaxEventSize]);
    end;

    FData.Append(LValue).Append(#10);
    FHasData := True;
  end
  else
  if (LField = 'id') then
  begin
    if (Pos(#0, LValue) = 0) then
    begin
      FIdBuffer := LValue;
    end;
  end
  else
  if (LField = 'retry') then
  begin
    if (LValue <> '') and (LValue.Length <= 9) then
    begin
      var LDigits := True;
      for var LCh in LValue do
      begin
        if not CharInSet(LCh, ['0'..'9']) then
        begin
          LDigits := False;
          Break;
        end;
      end;

      if LDigits then
      begin
        FRetryMs := StrToInt(LValue);
      end;
    end;
  end;
end;

procedure TSseParser.Finish;
begin
  // 주의: Flush 가 넘긴 마지막 줄은 빈 줄이 아니므로 이벤트를 내보내지 않는다 — 빈 줄 없이 끝난 이벤트는 버린다.
  FSplitter.Flush;
  FData.Clear;
  FHasData := False;
  FEventType := '';
end;

procedure TSseParser.Reset;
begin
  FSplitter.Reset;
  FData.Clear;
  FHasData := False;
  FEventType := '';
  FSeenFirstLine := False;
end;

{$ENDREGION}

{$REGION 'THttpBodySink'}

procedure THttpBodySink.Connect(var ARequest: TClientRequest);
begin
  FStarted := False;
  ARequest.OnHead :=
    procedure(const AHead: TClientReply; var AUse: TBodyUse; var AMaxBytes: Int64)
    begin
      // 한 줄·한 이벤트의 상한이나 디스크가 받는 쪽이라 총량의 상한은 두지 않는다 — 오래 열린 스트림이 끊기지 않게.
      AMaxBytes := 0;
      AUse := buDeliver;
      FStarted := True;
      ResponseStarted(AHead.StatusCode, AHead.Headers);
    end;
  ARequest.OnData :=
    procedure(AData: PByte; ACount: Integer; var AStop: Boolean)
    begin
      Receive(AData, ACount);
    end;
end;

procedure THttpBodySink.ReplyEnded(const AReply: TClientReply);
begin
  if not FStarted and AReply.Failure.Ok then
  begin
    FStarted := True;
    ResponseStarted(AReply.StatusCode, AReply.Headers);
  end;
end;

{$ENDREGION}

{$REGION 'THttpLineSink'}

constructor THttpLineSink.Create;
begin
  inherited Create;
  FMaxBufferedBody := BUFFERED_BODY_DEFAULT;
  FBody := TBytesStream.Create;
end;

destructor THttpLineSink.Destroy;
begin
  FBody.Free;
  inherited;
end;

procedure THttpLineSink.Cancel;
begin
  AtomicExchange(FCancelled, 1);
end;

procedure THttpLineSink.Finish;
begin
  if FStreaming and (AtomicCmpExchange(FCancelled, 0, 0) = 0) then
  begin
    try
      FinishStream;
    except
      // 주의: 사용자 콜백의 예외는 여기서 끝낸다 — 부른 쪽의 완료 처리가 끊기지 않게.
    end;
  end;
end;

function THttpLineSink.GetBody: TBytes;
begin
  Result := Copy(FBody.Bytes, 0, FBody.Size);
end;

procedure THttpLineSink.ResponseStarted(AStatusCode: Integer; const AHeaders: THttpHeaders);
begin
  FStatusCode := AStatusCode;
  FContentType := AHeaders['Content-Type'];
  FReceived := 0;
  FBody.Size := 0;
  ResetStream;

  FStreaming := (AStatusCode >= 200) and (AStatusCode < 300);
  if FStreaming and (FRequireContentType <> '') then
  begin
    FStreaming := SameText(MediaTypeOf(FContentType), FRequireContentType);
  end;
end;

procedure THttpLineSink.Receive(AData: PByte; ACount: Integer);
begin
  if (ACount <= 0) or (AtomicCmpExchange(FCancelled, 0, 0) <> 0) then
  begin
    Exit;
  end;

  Inc(FReceived, ACount);
  if FStreaming then
  begin
    try
      FeedBytes(AData^, ACount);
    except
      // 주의: 줄 상한을 넘은 스트림이나 콜백 예외 — 더 받지 않는다. 응답은 끝까지 가고, 연결을 끊는 것은 부른 쪽의 몫이다.
      Cancel;
    end;

    Exit;
  end;

  var LRoom := Int64(FMaxBufferedBody) - FBody.Size;
  if (LRoom > 0) then
  begin
    if (ACount < LRoom) then
    begin
      LRoom := ACount;
    end;

    FBody.WriteBuffer(AData^, LRoom);
  end;
end;

{$ENDREGION}

{$REGION 'THttpLinesSink'}

constructor THttpLinesSink.Create(const AOnLine: THttpLineProc; AMaxLine: Integer);
begin
  inherited Create;
  FSplitter := TLineSplitter.Create(AOnLine, AMaxLine);
end;

destructor THttpLinesSink.Destroy;
begin
  FSplitter.Free;
  inherited;
end;

procedure THttpLinesSink.FeedBytes(const AData; ACount: Integer);
begin
  FSplitter.Feed(AData, ACount);
end;

procedure THttpLinesSink.FinishStream;
begin
  FSplitter.Flush;
end;

procedure THttpLinesSink.ResetStream;
begin
  FSplitter.Reset;
end;

{$ENDREGION}

{$REGION 'THttpSseSink'}

constructor THttpSseSink.Create(const AOnEvent: TSseEventProc; AMaxLine: Integer);
begin
  inherited Create;
  FParser := TSseParser.Create(AOnEvent, AMaxLine);
end;

destructor THttpSseSink.Destroy;
begin
  FParser.Free;
  inherited;
end;

procedure THttpSseSink.FeedBytes(const AData; ACount: Integer);
begin
  FParser.Feed(AData, ACount);
end;

procedure THttpSseSink.FinishStream;
begin
  FParser.Finish;
end;

function THttpSseSink.GetLastEventId: string;
begin
  Result := FParser.LastEventId;
end;

function THttpSseSink.GetMaxEventSize: Integer;
begin
  Result := FParser.MaxEventSize;
end;

procedure THttpSseSink.SetMaxEventSize(const AValue: Integer);
begin
  FParser.MaxEventSize := AValue;
end;

procedure THttpSseSink.ResetStream;
begin
  FParser.Reset;
end;

{$ENDREGION}

end.
