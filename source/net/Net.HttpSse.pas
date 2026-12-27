/// <summary>
///   HTTP 응답 본문을 줄·Server-Sent Events 로 나눠 읽는다.
/// </summary>
/// <remarks>
///   <list type="bullet">
///     <item><c>TLineSplitter</c> — 바이트 조각을 줄로 가른다(LF·CRLF·CR, 조각 경계에 걸친 줄과 CRLF 포함).</item>
///     <item><c>TSseParser</c> — WHATWG HTML 「Server-sent events」의 이벤트 스트림 해석.</item>
///     <item><c>THttpLinesSink</c>·<c>THttpSseSink</c> — <c>TClientRequest</c> 에 <c>Connect</c> 로 이으면 받는 대로
///       줄·이벤트를 넘긴다. 2xx 가 아닌 본문은 넘기지 않고 모아 둔다.</item>
///   </list>
///   <para>LLM 공급자의 스트리밍 응답(SSE 의 <c>data:</c> 줄, Ollama 의 NDJSON 줄)과 MCP Streamable HTTP 가 쓴다.</para>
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
  /// <summary>한 줄의 기본 상한(바이트). 줄바꿈 없이 끝없이 오는 스트림이 메모리를 바닥내지 못하게 한다.</summary>
  LINE_MAX_DEFAULT = 1 * 1024 * 1024;
  /// <summary>
  ///   SSE 이벤트 하나에 모을 <c>data</c> 의 기본 상한(글자, UTF-16). 빈 줄 없이 <c>data:</c> 줄만 끝없이 오는
  ///   스트림이 메모리를 바닥내지 못하게 한다.
  /// </summary>
  SSE_EVENT_MAX_DEFAULT = 8 * 1024 * 1024;

type
  /// <summary>줄 하나를 받는 콜백. 줄바꿈 문자는 빠져 있다.</summary>
  THttpLineProc = reference to procedure(const ALine: string);

  /// <summary>Server-Sent Events 이벤트 하나.</summary>
  TSseEvent = record
    /// <summary>이벤트 종류. <c>event:</c> 필드가 없으면 <c>message</c>.</summary>
    EventType: string;
    /// <summary>
    ///   <c>data:</c> 줄들을 LF 로 이은 값(끝의 LF 하나는 뗀다).
    /// </summary>
    Data: string;
    /// <summary>이 이벤트를 보낼 때의 마지막 이벤트 ID(<c>id:</c>). 재연결할 때 <c>Last-Event-ID</c> 로 보낸다.</summary>
    LastEventId: string;
  end;

  /// <summary>이벤트 하나를 받는 콜백.</summary>
  TSseEventProc = reference to procedure(const AEvent: TSseEvent);

  /// <summary>줄 상한을 넘은 스트림.</summary>
  ELineTooLong = class(Exception);

  /// <summary>SSE 이벤트 하나의 <c>data</c> 가 상한을 넘은 스트림.</summary>
  ESseEventTooLarge = class(ELineTooLong);

  /// <summary>
  ///   바이트 조각을 UTF-8 줄로 가른다.
  /// </summary>
  /// <remarks>
  ///   <para>줄 끝은 LF·CRLF·CR 셋 다 받는다(WHATWG 이벤트 스트림 규칙). 조각 끝의 CR 다음 조각이 LF 로
  ///   시작하면 한 줄 끝으로 센다 — 빈 줄이 하나 더 생기지 않는다.</para>
  ///   <para>줄을 바이트로 모았다가 끝에서 한 번에 디코드하므로 여러 바이트 글자가 조각 경계에 걸려도 깨지지 않는다.</para>
  ///   <para>주의: 스레드 안전하지 않다 — 한 응답의 조각은 한 스레드가 차례로 넣는다.</para>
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
    /// <summary>줄 콜백과 줄 상한으로 만든다.</summary>
    /// <param name="AOnLine">줄마다 불린다.</param>
    /// <param name="AMaxLine">한 줄의 상한(바이트). 0 이하면 상한이 없다.</param>
    constructor Create(const AOnLine: THttpLineProc; AMaxLine: Integer = LINE_MAX_DEFAULT);
    /// <summary>조각 하나를 넣는다. 끝난 줄마다 콜백이 불린다.</summary>
    /// <exception cref="ELineTooLong">한 줄이 상한을 넘었다. 쌓인 것은 버린다.</exception>
    procedure Feed(const AData; ACount: Integer);
    /// <summary>스트림 끝 — 줄바꿈 없이 남은 조각이 있으면 마지막 줄로 넘긴다.</summary>
    procedure Flush;
    /// <summary>쌓인 것을 버리고 처음 상태로 돌린다.</summary>
    procedure Reset;
  end;

  /// <summary>
  ///   이벤트 스트림 해석기(WHATWG HTML 「Server-sent events」 9.2.6).
  /// </summary>
  /// <remarks>
  ///   <para>빈 줄에서 이벤트를 내보낸다. <c>:</c> 로 시작하는 줄은 주석이다. 필드 이름 뒤 <c>:</c> 다음의 공백
  ///   하나는 뗀다. <c>data</c> 는 LF 로 잇고, <c>data</c> 가 없는 이벤트는 내보내지 않는다.
  ///   <c>id</c> 는 NUL 을 품으면 무시하고, <c>retry</c> 는 숫자만일 때 받는다. 모르는 필드는 버린다.</para>
  ///   <para>주의: 스트림이 빈 줄 없이 끝나면 마지막 이벤트는 <b>내보내지 않는다</b>(표준 그대로).</para>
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
    /// <summary>이벤트 콜백으로 만든다.</summary>
    constructor Create(const AOnEvent: TSseEventProc; AMaxLine: Integer = LINE_MAX_DEFAULT);
    destructor Destroy; override;
    /// <summary>바이트 조각을 넣는다.</summary>
    procedure Feed(const AData; ACount: Integer);
    /// <summary>줄 하나를 넣는다(줄바꿈 문자는 뺀 것).</summary>
    /// <exception cref="ESseEventTooLarge">이벤트 하나의 data 가 <see cref="MaxEventSize"/> 를 넘었다. 모은 것은 버린다.</exception>
    procedure FeedLine(const ALine: string);
    /// <summary>스트림 끝. 빈 줄로 닫히지 않은 이벤트는 버린다.</summary>
    procedure Finish;
    /// <summary>처음 상태로 돌린다(마지막 이벤트 ID 와 재연결 시간은 남긴다).</summary>
    procedure Reset;
    /// <summary>지금까지 받은 마지막 이벤트 ID.</summary>
    property LastEventId: string read FLastEventId;
    /// <summary>이벤트 하나에 모을 data 의 상한(글자, 기본 <see cref="SSE_EVENT_MAX_DEFAULT"/>). 0 이하면 상한이 없다.</summary>
    property MaxEventSize: Integer read FMaxEventSize write FMaxEventSize;
    /// <summary><c>retry:</c> 로 받은 재연결 대기(ms). 받은 적 없으면 -1.</summary>
    property RetryMs: Integer read FRetryMs;
  end;

  /// <summary>
  ///   최종 응답의 머리와 본문 조각을 받는 것. 리다이렉트를 따라간 중간 응답은 오지 않는다.
  /// </summary>
  /// <remarks>
  ///   요청이 끝날 때까지 살아 있어야 한다. 본문이 없는 응답은 <c>ResponseStarted</c> 없이 끝나므로,
  ///   끝에서 <see cref="ReplyEnded"/> 를 부르면 그때 한 번 불린다.
  /// </remarks>
  THttpBodySink = class abstract
  strict private
    FStarted: Boolean;
  public
    /// <summary>요청의 응답이 여기로 오게 한다(<c>OnHead</c>·<c>OnData</c> 를 차지한다). 본문 크기의 상한은 없다.</summary>
    procedure Connect(var ARequest: TClientRequest);
    /// <summary>응답이 끝났다. 본문이 없어 머리를 받지 못했으면 여기서 받는다.</summary>
    procedure ReplyEnded(const AReply: TClientReply);
    /// <summary>응답의 머리. 본문보다 먼저 한 번.</summary>
    procedure ResponseStarted(AStatusCode: Integer; const AHeaders: THttpHeaders); virtual; abstract;
    /// <summary>본문 조각(압축을 푼 것). 바이트는 이 호출 동안만 있다.</summary>
    procedure Receive(AData: PByte; ACount: Integer); virtual; abstract;
  end;

  /// <summary>
  ///   응답 본문을 받는 대로 줄 단위로 넘긴다.
  /// </summary>
  /// <remarks>
  ///   <para>2xx 응답만 줄로 넘긴다(<see cref="RequireContentType"/> 를 주면 그 미디어 형식일 때만).
  ///   넘기지 않은 응답의 본문은 <see cref="Body"/> 에 모은다(상한 <see cref="MaxBufferedBody"/>) — 오류 응답의 JSON 을 읽을 수 있다.</para>
  ///   <para>주의: <b>콜백은 네트워크 스레드에서 불린다.</b> 화면을 만지려면 <c>TThread.Queue</c> 로 넘긴다.
  ///   콜백의 예외는 삼키고 그 뒤의 조각은 버린다.</para>
  ///   <para>주의: 응답이 끝나면 <see cref="Finish"/> 를 불러야 줄바꿈 없이 끝난 마지막 줄이 넘어간다.</para>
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
    /// <summary>스트리밍으로 받은 조각 하나. 파생이 줄·이벤트로 나눈다.</summary>
    procedure FeedBytes(const AData; ACount: Integer); virtual; abstract;
    /// <summary>응답 끝에 파생 상태를 정리한다.</summary>
    procedure FinishStream; virtual; abstract;
    /// <summary>파생 상태를 처음으로 돌린다.</summary>
    procedure ResetStream; virtual; abstract;
  public
    constructor Create;
    destructor Destroy; override;
    procedure ResponseStarted(AStatusCode: Integer; const AHeaders: THttpHeaders); override;
    procedure Receive(AData: PByte; ACount: Integer); override;
    /// <summary>더 받지 않는다. 이후 조각은 버린다(연결을 끊는 것은 부른 쪽의 몫).</summary>
    procedure Cancel;
    /// <summary>응답이 끝났다 — 남은 줄을 넘긴다.</summary>
    procedure Finish;
    /// <summary>줄로 넘기지 않은 본문(2xx 가 아니거나 형식이 다른 응답).</summary>
    property Body: TBytes read GetBody;
    /// <summary>응답의 Content-Type.</summary>
    property ContentType: string read FContentType;
    /// <summary>모아 둘 본문의 상한(바이트, 기본 1MB). 넘는 부분은 버린다.</summary>
    property MaxBufferedBody: Integer read FMaxBufferedBody write FMaxBufferedBody;
    /// <summary>받은 본문 바이트 수(압축을 푼 뒤).</summary>
    property Received: Int64 read FReceived;
    /// <summary>비어 있지 않으면 Content-Type 이 이 미디어 형식일 때만 줄로 넘긴다(예: <c>text/event-stream</c>).</summary>
    property RequireContentType: string read FRequireContentType write FRequireContentType;
    /// <summary>응답 상태 코드. 본문이 시작되기 전이면 0.</summary>
    property StatusCode: Integer read FStatusCode;
    /// <summary>이 응답을 줄로 넘기고 있으면 True.</summary>
    property Streaming: Boolean read FStreaming;
  end;

  /// <summary>2xx 응답 본문을 줄마다 콜백으로 넘긴다(NDJSON·원시 SSE 줄).</summary>
  THttpLinesSink = class(THttpLineSink)
  strict private
    FSplitter: TLineSplitter;
  protected
    procedure FeedBytes(const AData; ACount: Integer); override;
    procedure FinishStream; override;
    procedure ResetStream; override;
  public
    /// <summary>줄 콜백으로 만든다.</summary>
    constructor Create(const AOnLine: THttpLineProc; AMaxLine: Integer = LINE_MAX_DEFAULT);
    destructor Destroy; override;
  end;

  /// <summary>2xx 응답 본문을 Server-Sent Events 로 해석해 이벤트마다 넘긴다.</summary>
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
    /// <summary>이벤트 콜백으로 만든다.</summary>
    constructor Create(const AOnEvent: TSseEventProc; AMaxLine: Integer = LINE_MAX_DEFAULT);
    destructor Destroy; override;
    /// <summary>지금까지 받은 마지막 이벤트 ID.</summary>
    property LastEventId: string read GetLastEventId;
    /// <summary>이벤트 하나에 모을 data 의 상한(글자). 넘으면 더 받지 않는다(<see cref="THttpLineSink.Cancel"/>).</summary>
    property MaxEventSize: Integer read GetMaxEventSize write SetMaxEventSize;
  end;

/// <summary>Content-Type 값의 미디어 형식(매개변수를 뗀 소문자, 예: <c>text/event-stream</c>).</summary>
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
