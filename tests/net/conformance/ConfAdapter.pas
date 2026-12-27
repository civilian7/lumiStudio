unit ConfAdapter;

{ The one unit of the conformance tests that knows the network library's own types. The tests see only what is
  declared here (plain records, bytes and strings), so when the library is rewritten this unit alone is written
  again - the tests stay as they are and must pass before and after.

  What is here is a capability each: "parse a query string", "feed bytes to the HTTP message parser and say what
  came out", "a server that calls a handler with a request and a response". See docs\design\net-rewrite\tests.md. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections;
{$ENDREGION}

type
  TConfPair = record
    Name: string;
    Value: string;
    class function Of_(const AName, AValue: string): TConfPair; static;
  end;

  TConfPairs = TArray<TConfPair>;

  { ---- pure functions ---- }

  TConfSetCookie = record
    Name: string;
    Value: string;
    Path: string;
    Domain: string;
    /// <summary>0 = 세션 쿠키(속성 없음), 음수 = 지금 지움, 양수 = 초.</summary>
    MaxAge: Integer;
    HttpOnly: Boolean;
    Secure: Boolean;
    /// <summary>'' · 'Strict' · 'Lax' · 'None'</summary>
    SameSite: string;
  end;

  TConfPart = record
    Name: string;
    FileName: string;
    ContentType: string;
    Data: TBytes;
  end;

  TConfMultipartOutcome = (cmComplete, cmIncomplete, cmFailed);

  { ---- HTTP/1.1 message parsing ---- }

  TConfMessage = record
    /// <summary>시작 줄과 헤더 줄(끝의 빈 줄 포함), Latin-1.</summary>
    Head: string;
    Body: TBytes;
  end;

  TConfParseLimits = record
    /// <summary>0 = 한도 없음</summary>
    MaxHeadBytes: Integer;
    MaxHeaderLines: Integer;
    MaxBodyBytes: Int64;
    class function None: TConfParseLimits; static;
  end;

  TConfParseResult = record
    /// <summary>끝까지 읽은 메시지(차례대로).</summary>
    Messages: TArray<TConfMessage>;
    Failed: Boolean;
    /// <summary>실패했을 때 상대에게 답할 상태 코드(요청), 응답 파싱은 내부 코드.</summary>
    FailCode: Integer;
    /// <summary>메시지 도중에 입력이 끝났는가.</summary>
    Pending: Boolean;
    /// <summary>「닫힘까지가 본문」인 응답을 닫힘으로 끝맺었는가.</summary>
    EndedByClose: Boolean;
  end;

  { ---- WebSocket frames ---- }

  TConfWsEventKind = (weText, weBinary, weClose, wePing, wePong);

  TConfWsEvent = record
    Kind: TConfWsEventKind;
    Data: TBytes;
  end;

  TConfWsResult = record
    Events: TArray<TConfWsEvent>;
    Failed: Boolean;
    /// <summary>실패했을 때 닫기 코드(1002·1007·1009).</summary>
    FailCloseCode: Integer;
  end;

  { ---- HTTP server ---- }

  TConfEventStream = record
  private
    FStream: IInterface;
  public
    procedure SendData(const AData: string);
    procedure SendEvent(const AEvent, AData: string);
    procedure Close;
  end;

  TConfRequest = record
  private
    FRequest: IInterface;
  public
    function Method: string;
    function Path: string;
    function RawTarget: string;
    function Version: string;
    function Header(const AName: string): string;
    function Query(const AName: string): string;
    function Cookie(const AName: string): string;
    function PathParam(const AName: string): string;
    function HostName: string;
    function KeepAlive: Boolean;
    function BodyBytes: TBytes;
    function BodyText: string;
    function BodySize: Int64;
    function FormField(const AName: string): string;
    function PartCount: Integer;
    function PartFileName(const AName: string): string;
    function PartBytes(const AName: string): TBytes;
    function PeerAddress: string;
    function ConnectionId: UInt64;
  end;

  TConfResponse = record
  private
    FResponse: IInterface;
  public
    procedure SetStatus(ACode: Integer);
    procedure SetHeader(const AName, AValue: string);
    procedure SetContentType(const AValue: string);
    procedure AddCookie(const ACookie: TConfSetCookie);
    procedure SendText(const AText: string);
    procedure SendBytes(const ABytes: TBytes);
    /// <summary>스트림을 보내고, 다 보내면(또는 실패하면) 해제한다.</summary>
    procedure SendStream(AStream: TStream);
    procedure SendFile(const AFileName: string);
    procedure SendStatus(ACode: Integer; const AText: string);
    procedure Redirect(const AUrl: string);
    function OpenEventStream: TConfEventStream;
    function Sent: Boolean;
  end;

  TConfHandler = reference to procedure(const ARequest: TConfRequest; const AResponse: TConfResponse);
  /// <summary>미들웨어. AStop 을 True 로 하면 뒤의 처리기를 부르지 않는다.</summary>
  TConfMiddleware = reference to procedure(const ARequest: TConfRequest; const AResponse: TConfResponse;
    var AStop: Boolean);

  TConfServer = class
  strict private
    FServer: IInterface;
    FServerObject: TObject;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Route(const AMethod, APath: string; const AHandler: TConfHandler);
    procedure Use(const AMiddleware: TConfMiddleware);
    procedure SetMaxHeadBytes(AValue: Integer);
    procedure SetMaxHeaderLines(AValue: Integer);
    procedure SetMaxBodyBytes(AValue: Int64);
    procedure SetCompression(AEnabled: Boolean; AMinBytes: Integer);
    procedure SetUploadFolder(const APath: string);
    /// <summary>127.0.0.1 의 빈 포트에서 듣기 시작한다.</summary>
    procedure Start;
    procedure Stop;
    function Port: Word;
    function ConnectionCount: Integer;
    /// <summary>연결 수가 ACount 가 될 때까지 기다린다(시한 안에 되면 True).</summary>
    function WaitConnectionCount(ACount: Integer; ATimeoutMs: Integer = 5000): Boolean;
  end;

  { ---- HTTP client ---- }

  TConfReply = record
    StatusCode: Integer;
    StatusText: string;
    Headers: TConfPairs;
    Body: TBytes;
    /// <summary>전송 수준에서 실패했으면 그 사유(이때 StatusCode 는 0).</summary>
    Error: string;
    function Header(const AName: string): string;
    function BodyText: string;
  end;

  TConfClient = class
  strict private
    FClient: IInterface;
  public
    constructor Create;
    procedure SetTimeoutMs(AValue: Integer);
    procedure SetFollowRedirects(AEnabled: Boolean; AMaxCount: Integer = 10);
    procedure SetCookies(AEnabled: Boolean);
    procedure SetReuseConnections(AEnabled: Boolean);
    function Send(const AMethod, AUrl: string; const AHeaders: TConfPairs; const ABody: TBytes): TConfReply;
    function Get(const AUrl: string): TConfReply;
  end;

{ pure functions }
function ConfUrlEncode(const AText: string): string;
function ConfUrlDecode(const AText: string; APlusIsSpace: Boolean): string;
function ConfSplitUrl(const AUrl: string; out AScheme, AHost: string; out APort: Integer;
  out APathAndQuery: string): Boolean;
function ConfNormalizePath(const APath: string; out ANormal: string): Boolean;
function ConfParseQuery(const AText: string): TConfPairs;
function ConfBuildQuery(const APairs: TConfPairs): string;
function ConfParseHeaderBlock(const AText: string): TConfPairs;
function ConfBuildHeaderBlock(const APairs: TConfPairs): string;
function ConfParseCookieHeader(const AText: string): TConfPairs;
function ConfParseSetCookie(const AText, ADefaultDomain: string): TConfSetCookie;
function ConfBuildSetCookie(const ACookie: TConfSetCookie): string;
function ConfHttpDate(const AUtc: TDateTime): string;
/// <summary>HTTP 날짜를 읽는다(UTC). 읽지 못하면 0.</summary>
function ConfParseHttpDate(const AText: string): TDateTime;
function ConfMimeOfFile(const AFileName: string): string;
function ConfStatusText(ACode: Integer): string;
function ConfHtmlEscape(const AText: string): string;
function ConfHtmlUnescape(const AText: string): string;
function ConfParseContentLength(const AText: string; out ALength: Int64): Boolean;
function ConfParseChunkSizeLine(const ALine: string; out ASize: Integer): Boolean;
function ConfIsSafeRelativeFilePath(const APath: string): Boolean;

{ multipart/form-data }
function ConfParseMultipart(const ABoundary: string; const ABody: TBytes; APieceSize: Integer;
  out AParts: TArray<TConfPart>): TConfMultipartOutcome;
function ConfBuildMultipart(const ABoundary: string; const AParts: TArray<TConfPart>): TBytes;

{ HTTP/1.1 messages: the bytes are fed APieceSize at a time (0 = all at once) }
function ConfParseHttp(AIsResponse: Boolean; const ABytes: TBytes; APieceSize: Integer;
  const ALimits: TConfParseLimits; AAnswersHead: Boolean = False; AClosedAtEnd: Boolean = False): TConfParseResult;

{ WebSocket }
function ConfParseWsFrames(AServerSide: Boolean; const ABytes: TBytes; APieceSize: Integer;
  AMaxMessageBytes: Integer = 0): TConfWsResult;
/// <summary>프레임 하나를 만든다. AMaskKey 가 0 이면 마스크하지 않는다.</summary>
function ConfBuildWsFrame(AOpcode: Integer; AFin: Boolean; AMaskKey: Cardinal; const APayload: TBytes): TBytes;
function ConfWsAcceptValue(const AKey: string): string;
function ConfBuildWsClosePayload(ACode: Integer; const AReason: string): TBytes;
function ConfIsValidWsCloseCode(ACode: Integer): Boolean;

type
  /// <summary>지금 구현의 알려진 버그. 시험은 이 집합에 든 것만 «현재 동작»으로 받아들인다. 새 구현의 어댑터는
  ///   빈 집합을 돌려준다 - docs\design\net-rewrite\tests.md.</summary>
  TConfKnownBug = (
    /// <summary>multipart 파트의 이름과 파일 이름을 읽지 못한다(이름은 빈 글, 파일 이름은 임의 이름).</summary>
    kbMultipartNamesNotRead,
    /// <summary>Set-Cookie 에 없는 속성(Max-Age·HttpOnly·Secure)과, 읽지 못한 쿠키의 모든 값이 정해지지 않는다
    ///   (초기화하지 않은 메모리).</summary>
    kbSetCookieDefaultsUnset,
    /// <summary>두 자리 연도를 늘 20xx 로 읽는다. RFC 9110 5.6.7: 50년 넘게 앞날이면 지난 세기다.</summary>
    kbTwoDigitYearIs20xx,
    /// <summary>asctime 날짜(RFC 9110 5.6.7 의 셋째 모양)를 읽지 못한다.</summary>
    kbAsctimeNotRead,
    /// <summary>요일을 다 적은 날짜(RFC 9110 5.6.7 의 둘째 모양, RFC 850)를 읽지 못한다.</summary>
    kbFullDayNameNotRead,
    /// <summary>Set-Cookie 의 Path 끝에 '/' 를 붙인다. RFC 6265 5.2.4: 적힌 그대로다.</summary>
    kbCookiePathGetsSlash,
    /// <summary>요청 줄 앞의 빈 줄을 400 으로 거절한다. RFC 9112 2.2: 하나는 무시한다.</summary>
    kbLeadingEmptyLineRejected);
  TConfKnownBugs = set of TConfKnownBug;

function ConfKnownBugs: TConfKnownBugs;

function Pairs(const AItems: array of string): TConfPairs;
function PairValue(const APairs: TConfPairs; const AName: string): string;

implementation

{$REGION 'uses'}
uses
  Net.Types,
  Net.Text,
  Net.Url,
  Net.Http.Headers,
  Net.Http.Cookies,
  Net.Http.Multipart,
  Net.Http.Wire,
  Net.Http.Client,
  Net.Http.Exchange,
  Net.Http.Files,
  Net.Http.Server,
  Net.WebSocket.Wire,
  Net.WebSocket.Handshake;
{$ENDREGION}

function NotYet: Exception;
begin
  Result := ENotSupportedException.Create('this part of the network layer is not written yet');
end;

{ pairs }

class function TConfPair.Of_(const AName, AValue: string): TConfPair;
begin
  Result.Name := AName;
  Result.Value := AValue;
end;

function Pairs(const AItems: array of string): TConfPairs;
begin
  Result := nil;
  SetLength(Result, Length(AItems) div 2);
  for var I := 0 to High(Result) do
    Result[I] := TConfPair.Of_(AItems[I * 2], AItems[I * 2 + 1]);
end;

function PairValue(const APairs: TConfPairs; const AName: string): string;
begin
  for var Pair in APairs do
    if SameAsciiText(Pair.Name, AName) then
      Exit(Pair.Value);
  Result := '';
end;

function FromValues(const AValues: TNameValues): TConfPairs;
begin
  Result := nil;
  SetLength(Result, AValues.Count);
  for var I := 0 to High(Result) do
    Result[I] := TConfPair.Of_(AValues.Items[I].Name, AValues.Items[I].Value);
end;

function ToValues(const APairs: TConfPairs): TNameValues;
begin
  Result.Clear;
  for var Pair in APairs do
    Result.Add(Pair.Name, Pair.Value);
end;

function ConfKnownBugs: TConfKnownBugs;
begin
  Result := [];
end;

{ pure functions }

function ConfUrlEncode(const AText: string): string;
begin
  Result := EncodeUrlText(AText);
end;

function ConfUrlDecode(const AText: string; APlusIsSpace: Boolean): string;
begin
  Result := DecodeUrlText(AText, APlusIsSpace);
end;

function ConfSplitUrl(const AUrl: string; out AScheme, AHost: string; out APort: Integer;
  out APathAndQuery: string): Boolean;
var
  Parts: TUrlParts;
begin
  Result := TrySplitUrl(AUrl, Parts);
  AScheme := Parts.Scheme;
  AHost := Parts.Host;
  APort := Parts.Port;
  APathAndQuery := Parts.Target;
end;

function ConfNormalizePath(const APath: string; out ANormal: string): Boolean;
begin
  Result := TryNormalizePath(APath, ANormal);
end;

function ConfParseQuery(const AText: string): TConfPairs;
begin
  Result := FromValues(ParseQuery(AText));
end;

function ConfBuildQuery(const APairs: TConfPairs): string;
begin
  Result := BuildQuery(ToValues(APairs));
end;

function ConfParseHeaderBlock(const AText: string): TConfPairs;
begin
  Result := FromValues(ParseHeaderBlock(AText));
end;

function ConfBuildHeaderBlock(const APairs: TConfPairs): string;
begin
  Result := BuildHeaderBlock(ToValues(APairs));
end;

function ConfParseCookieHeader(const AText: string): TConfPairs;
begin
  Result := FromValues(ParseCookieHeader(AText));
end;

const
  SameSiteTexts: array[TCookieSameSite] of string = ('', 'Strict', 'Lax', 'None');

function ConfParseSetCookie(const AText, ADefaultDomain: string): TConfSetCookie;
var
  Cookie: TReceivedCookie;
begin
  TryParseSetCookie(AText, ADefaultDomain, NowUTC, Cookie);
  Result.Name := Cookie.Name;
  Result.Value := Cookie.Value;
  Result.Path := Cookie.Path;
  Result.Domain := Cookie.Domain;
  Result.MaxAge := Cookie.MaxAge;
  Result.HttpOnly := Cookie.HttpOnly;
  Result.Secure := Cookie.Secure;
  Result.SameSite := SameSiteTexts[Cookie.SameSite];
end;

function ConfBuildSetCookie(const ACookie: TConfSetCookie): string;
begin
  var Cookie := TReplyCookie.Make(ACookie.Name, ACookie.Value);
  Cookie.Path := ACookie.Path;
  Cookie.Domain := ACookie.Domain;
  Cookie.MaxAge := ACookie.MaxAge;
  Cookie.HttpOnly := ACookie.HttpOnly;
  Cookie.Secure := ACookie.Secure;
  for var Mode := Low(TCookieSameSite) to High(TCookieSameSite) do
    if SameSiteTexts[Mode] = ACookie.SameSite then
      Cookie.SameSite := Mode;
  Result := BuildSetCookie(Cookie);
end;

function ConfHttpDate(const AUtc: TDateTime): string;
begin
  Result := HttpDateText(AUtc);
end;

function ConfParseHttpDate(const AText: string): TDateTime;
begin
  TryParseHttpDate(AText, NowUTC, Result);
end;

function ConfMimeOfFile(const AFileName: string): string;
begin
  Result := MediaTypeOfFile(AFileName);
end;

function ConfStatusText(ACode: Integer): string;
begin
  Result := StatusPhrase(ACode);
end;

function ConfHtmlEscape(const AText: string): string;
begin
  Result := EscapeHtml(AText);
end;

function ConfHtmlUnescape(const AText: string): string;
begin
  Result := UnescapeHtml(AText);
end;

function ConfParseContentLength(const AText: string; out ALength: Int64): Boolean;
begin
  Result := TryParseContentLength(AText, ALength);
end;

function ConfParseChunkSizeLine(const ALine: string; out ASize: Integer): Boolean;
begin
  Result := TryParseChunkSize(ALine, ASize);
end;

function ConfIsSafeRelativeFilePath(const APath: string): Boolean;
begin
  Result := IsSafeRelativeFilePath(APath);
end;

{ pieces of data put together }

procedure AppendBytes(var ATarget: TBytes; AData: PByte; ACount: Integer);
begin
  if ACount = 0 then
    Exit;
  var Used := Length(ATarget);
  SetLength(ATarget, Used + ACount);
  Move(AData^, ATarget[Used], ACount);
end;

{ multipart/form-data }

function ConfParseMultipart(const ABoundary: string; const ABody: TBytes; APieceSize: Integer;
  out AParts: TArray<TConfPart>): TConfMultipartOutcome;
begin
  AParts := nil;
  var Reader := TMultipartReader.Create(ABoundary);
  try
    var Position := 0;
    while Position < Length(ABody) do
    begin
      var Count := Length(ABody) - Position;
      if (APieceSize > 0) and (Count > APieceSize) then
        Count := APieceSize;
      Reader.Feed(@ABody[Position], Count);
      Inc(Position, Count);

      for var I := 0 to Reader.EventCount - 1 do
      begin
        var Event := Reader.Events[I];
        case Event.Kind of
          mePartBegin:
            begin
              var Part := Reader.Parts[Event.PartNo];
              SetLength(AParts, Length(AParts) + 1);
              AParts[High(AParts)].Name := Part.Name;
              AParts[High(AParts)].FileName := Part.FileName;
              AParts[High(AParts)].ContentType := Part.ContentType;
            end;
          meData:
            AppendBytes(AParts[High(AParts)].Data, Event.Data, Event.Count);
        end;
      end;
    end;

    if Reader.Failed then
      Result := cmFailed
    else if Reader.Complete then
      Result := cmComplete
    else
      Result := cmIncomplete;
  finally
    Reader.Free;
  end;
end;

function ConfBuildMultipart(const ABoundary: string; const AParts: TArray<TConfPart>): TBytes;
begin
  Result := nil;
  var Stream := TMultipartStream.Create(ABoundary);
  try
    for var Part in AParts do
      if Part.FileName <> '' then
        Stream.AddBytes(Part.Name, Part.FileName, Part.ContentType, Part.Data)
      else
        Stream.AddField(Part.Name, TEncoding.UTF8.GetString(Part.Data));
    SetLength(Result, Stream.Size);
    Stream.ReadBuffer(Result[0], Length(Result));
  finally
    Stream.Free;
  end;
end;

{ HTTP/1.1 messages }

class function TConfParseLimits.None: TConfParseLimits;
begin
  Result.MaxHeadBytes := 0;
  Result.MaxHeaderLines := 0;
  Result.MaxBodyBytes := 0;
end;

function ConfParseHttp(AIsResponse: Boolean; const ABytes: TBytes; APieceSize: Integer;
  const ALimits: TConfParseLimits; AAnswersHead: Boolean; AClosedAtEnd: Boolean): TConfParseResult;
var
  Outcome: TConfParseResult;
  Current: TConfMessage;

  procedure TakeEvents(AReader: TWireReader);
  begin
    for var I := 0 to AReader.EventCount - 1 do
    begin
      var Event := AReader.Events[I];
      case Event.Kind of
        weHead:
          begin
            var Raw := AReader.Heads[Event.HeadNo].Raw;
            Current.Head := Latin1ToText(@Raw[0], Length(Raw));
            Current.Body := nil;
          end;
        weBody:
          AppendBytes(Current.Body, Event.Data, Event.Count);
        weEnd:
          begin
            SetLength(Outcome.Messages, Length(Outcome.Messages) + 1);
            Outcome.Messages[High(Outcome.Messages)] := Current;
          end;
        weFailed:
          begin
            Outcome.Failed := True;
            Outcome.FailCode := AReader.Failure.StatusCode;
          end;
      end;
    end;
  end;

begin
  Outcome := Default(TConfParseResult);
  Current := Default(TConfMessage);
  var Limits := TWireLimits.Standard;
  Limits.MaxHeadBytes := ALimits.MaxHeadBytes;
  Limits.MaxHeaderLines := ALimits.MaxHeaderLines;
  Limits.MaxBodyBytes := ALimits.MaxBodyBytes;

  var Reader := TWireReader.Create(if AIsResponse then wsResponses else wsRequests, Limits);
  try
    Reader.KeepRawHead := True;
    if AAnswersHead then
      Reader.ExpectAnswerTo('HEAD');

    var Position := 0;
    while Position < Length(ABytes) do
    begin
      var Count := Length(ABytes) - Position;
      if (APieceSize > 0) and (Count > APieceSize) then
        Count := APieceSize;
      Reader.Feed(@ABytes[Position], Count);
      Inc(Position, Count);
      TakeEvents(Reader);
    end;

    if AClosedAtEnd then
    begin
      Outcome.EndedByClose := Reader.Closed = wcCompleted;
      TakeEvents(Reader);
    end;
    Outcome.Pending := not Reader.Failed and not Reader.Idle;
  finally
    Reader.Free;
  end;
  Result := Outcome;
end;

{ the rest is written by others }

function ConfParseWsFrames(AServerSide: Boolean; const ABytes: TBytes; APieceSize: Integer;
  AMaxMessageBytes: Integer): TConfWsResult;
var
  Events: TWebSocketEvents;
begin
  Result := Default(TConfWsResult);
  var Options := TWebSocketReadOptions.Defaults(wrClient);
  if AServerSide then
    Options.Role := wrServer;
  if AMaxMessageBytes > 0 then
    Options.MaxMessageBytes := AMaxMessageBytes;

  var Reader := TWebSocketReader.Create(Options);
  try
    var Step := APieceSize;
    if Step <= 0 then
      Step := Length(ABytes);
    var Position := 0;
    while Position < Length(ABytes) do
    begin
      Reader.Feed(Copy(ABytes, Position, Step), Events);
      Inc(Position, Step);
    end;
  finally
    Reader.Free;
  end;

  for var I := 0 to Events.Count - 1 do
  begin
    var Event: TConfWsEvent;
    Event.Data := Events.Items[I].Data;
    case Events.Items[I].Kind of
      wekText:
        Event.Kind := weText;
      wekBinary:
        Event.Kind := weBinary;
      wekPing:
        Event.Kind := wePing;
      wekPong:
        Event.Kind := wePong;
      wekClose:
        Event.Kind := weClose;
    else
      Result.Failed := True;
      Result.FailCloseCode := Events.Items[I].Code;
      Continue;
    end;
    Result.Events := Result.Events + [Event];
  end;
end;

function ConfBuildWsFrame(AOpcode: Integer; AFin: Boolean; AMaskKey: Cardinal; const APayload: TBytes): TBytes;
begin
  { the test writes the key in the order of the wire, the highest byte first }
  Result := WebSocketBuildFrame(Byte(AOpcode), AFin, False, AMaskKey <> 0, SwapEndian(AMaskKey), APayload);
end;

function ConfWsAcceptValue(const AKey: string): string;
begin
  Result := WebSocketAccept(AKey);
end;

function ConfBuildWsClosePayload(ACode: Integer; const AReason: string): TBytes;
begin
  Result := WebSocketBuildClose(ACode, AReason);
end;

function ConfIsValidWsCloseCode(ACode: Integer): Boolean;
begin
  Result := WebSocketIsCloseCode(ACode);
end;

{ ---- server ---- }

type
  IConfStream = interface
    ['{0B0E5D29-3E5B-4B22-9B53-0E1B6D3C7A01}']
    function Stream: TEventStream;
  end;

  IConfRequest = interface
    ['{0B0E5D29-3E5B-4B22-9B53-0E1B6D3C7A02}']
    function Request: THttpRequest;
    function Path: TNameValues;
  end;

  IConfResponse = interface
    ['{0B0E5D29-3E5B-4B22-9B53-0E1B6D3C7A03}']
    function Reply: THttpReply;
  end;

  TConfStreamHolder = class(TInterfacedObject, IConfStream)
  strict private
    FStream: TEventStream;
  public
    constructor Create(const AStream: TEventStream);
    function Stream: TEventStream;
  end;

  { the request is a value, so a test may keep it as long as it likes }
  TConfRequestHolder = class(TInterfacedObject, IConfRequest)
  strict private
    FRequest: THttpRequest;
    FPath: TNameValues;
  public
    constructor Create(AContext: THttpContext);
    function Request: THttpRequest;
    function Path: TNameValues;
  end;

  { the tests may answer after the handler and from another thread without saying so before: a route's response holds a
    ticket from the start. A middleware's does not, or no handler would come after it }
  TConfResponseHolder = class(TInterfacedObject, IConfResponse)
  strict private
    FTicket: TDeferredReply;
    FReply: THttpReply;
  public
    constructor Create(AContext: THttpContext; ADeferred: Boolean);
    function Reply: THttpReply;
  end;

constructor TConfStreamHolder.Create(const AStream: TEventStream);
begin
  inherited Create;
  FStream := AStream;
end;

function TConfStreamHolder.Stream: TEventStream;
begin
  Result := FStream;
end;

constructor TConfRequestHolder.Create(AContext: THttpContext);
begin
  inherited Create;
  FRequest := AContext.Request;
  FPath := AContext.Path;
end;

function TConfRequestHolder.Request: THttpRequest;
begin
  Result := FRequest;
end;

function TConfRequestHolder.Path: TNameValues;
begin
  Result := FPath;
end;

constructor TConfResponseHolder.Create(AContext: THttpContext; ADeferred: Boolean);
begin
  inherited Create;
  if ADeferred then
    FTicket := AContext.Defer;
  FReply := AContext.Reply;
end;

function TConfResponseHolder.Reply: THttpReply;
begin
  Result := FReply;
end;

{ TConfEventStream }

procedure TConfEventStream.SendData(const AData: string);
begin
  (FStream as IConfStream).Stream.SendData(AData);
end;

procedure TConfEventStream.SendEvent(const AEvent, AData: string);
begin
  (FStream as IConfStream).Stream.SendEvent(AEvent, AData);
end;

procedure TConfEventStream.Close;
begin
  (FStream as IConfStream).Stream.Close;
end;

{ TConfRequest }

function TConfRequest.Method: string;
begin
  Result := (FRequest as IConfRequest).Request.Method;
end;

function TConfRequest.Path: string;
begin
  Result := (FRequest as IConfRequest).Request.Path;
end;

function TConfRequest.RawTarget: string;
begin
  Result := (FRequest as IConfRequest).Request.Target;
end;

function TConfRequest.Version: string;
begin
  Result := (FRequest as IConfRequest).Request.Version;
end;

function TConfRequest.Header(const AName: string): string;
begin
  Result := (FRequest as IConfRequest).Request.Header(AName);
end;

function TConfRequest.Query(const AName: string): string;
begin
  Result := (FRequest as IConfRequest).Request.Query[AName];
end;

function TConfRequest.Cookie(const AName: string): string;
begin
  Result := (FRequest as IConfRequest).Request.Cookies[AName];
end;

function TConfRequest.PathParam(const AName: string): string;
begin
  Result := (FRequest as IConfRequest).Path[AName];
end;

function TConfRequest.HostName: string;
begin
  Result := (FRequest as IConfRequest).Request.HostName;
end;

function TConfRequest.KeepAlive: Boolean;
begin
  Result := (FRequest as IConfRequest).Request.KeepAlive;
end;

function TConfRequest.BodyBytes: TBytes;
begin
  Result := (FRequest as IConfRequest).Request.Body;
end;

function TConfRequest.BodyText: string;
begin
  Result := (FRequest as IConfRequest).Request.BodyText;
end;

function TConfRequest.BodySize: Int64;
begin
  Result := (FRequest as IConfRequest).Request.BodySize;
end;

function TConfRequest.FormField(const AName: string): string;
begin
  Result := (FRequest as IConfRequest).Request.Form[AName];
end;

function TConfRequest.PartCount: Integer;
begin
  Result := Length((FRequest as IConfRequest).Request.Parts);
end;

function TConfRequest.PartFileName(const AName: string): string;
var
  Part: THttpPart;
begin
  (FRequest as IConfRequest).Request.FindPart(AName, Part);
  Result := Part.FileName;
end;

function TConfRequest.PartBytes(const AName: string): TBytes;
var
  Part: THttpPart;
begin
  (FRequest as IConfRequest).Request.FindPart(AName, Part);
  Result := Part.Bytes;
end;

function TConfRequest.PeerAddress: string;
begin
  Result := (FRequest as IConfRequest).Request.Peer.HostText;
end;

function TConfRequest.ConnectionId: UInt64;
begin
  Result := UInt64((FRequest as IConfRequest).Request.ConnectionId);
end;

function ReplyCookieOf(const ACookie: TConfSetCookie): TReplyCookie;
begin
  Result := TReplyCookie.Make(ACookie.Name, ACookie.Value);
  Result.Path := ACookie.Path;
  Result.Domain := ACookie.Domain;
  Result.MaxAge := ACookie.MaxAge;
  Result.HttpOnly := ACookie.HttpOnly;
  Result.Secure := ACookie.Secure;
  for var Mode := Low(TCookieSameSite) to High(TCookieSameSite) do
    if SameSiteTexts[Mode] = ACookie.SameSite then
      Result.SameSite := Mode;
end;

{ TConfResponse }

procedure TConfResponse.SetStatus(ACode: Integer);
begin
  var Reply := (FResponse as IConfResponse).Reply;
  Reply.Status := ACode;
end;

procedure TConfResponse.SetHeader(const AName, AValue: string);
begin
  var Reply := (FResponse as IConfResponse).Reply;
  Reply.Headers[AName] := AValue;
end;

procedure TConfResponse.SetContentType(const AValue: string);
begin
  var Reply := (FResponse as IConfResponse).Reply;
  Reply.ContentType := AValue;
end;

procedure TConfResponse.AddCookie(const ACookie: TConfSetCookie);
begin
  (FResponse as IConfResponse).Reply.SetCookie(ReplyCookieOf(ACookie));
end;

procedure TConfResponse.SendText(const AText: string);
begin
  (FResponse as IConfResponse).Reply.Text(AText);
end;

procedure TConfResponse.SendBytes(const ABytes: TBytes);
begin
  (FResponse as IConfResponse).Reply.Bytes(ABytes);
end;

procedure TConfResponse.SendStream(AStream: TStream);
begin
  (FResponse as IConfResponse).Reply.Stream(AStream);
end;

procedure TConfResponse.SendFile(const AFileName: string);
begin
  ReplyFile((FResponse as IConfResponse).Reply, AFileName);
end;

procedure TConfResponse.SendStatus(ACode: Integer; const AText: string);
begin
  (FResponse as IConfResponse).Reply.SendStatus(ACode, AText);
end;

procedure TConfResponse.Redirect(const AUrl: string);
begin
  (FResponse as IConfResponse).Reply.Redirect(AUrl);
end;

function TConfResponse.OpenEventStream: TConfEventStream;
begin
  Result.FStream := TConfStreamHolder.Create((FResponse as IConfResponse).Reply.EventStream);
end;

function TConfResponse.Sent: Boolean;
begin
  Result := (FResponse as IConfResponse).Reply.Sent;
end;

{ TConfServer }

{ here, so that a route in a loop does not share the variables of the loop }
function RouteHandler(const AHandler: TConfHandler): THttpHandler;
begin
  Result :=
    procedure(AContext: THttpContext)
    var
      Request: TConfRequest;
      Response: TConfResponse;
    begin
      Request.FRequest := TConfRequestHolder.Create(AContext);
      Response.FResponse := TConfResponseHolder.Create(AContext, True);
      AHandler(Request, Response);
    end;
end;

function MiddlewareHandler(const AMiddleware: TConfMiddleware): THttpHandler;
begin
  Result :=
    procedure(AContext: THttpContext)
    var
      Request: TConfRequest;
      Response: TConfResponse;
      IsLast: Boolean;
    begin
      Request.FRequest := TConfRequestHolder.Create(AContext);
      Response.FResponse := TConfResponseHolder.Create(AContext, False);
      IsLast := False;
      AMiddleware(Request, Response, IsLast);
      if IsLast and not AContext.Handled then
        AContext.Reply.SendStatus(404);
    end;
end;

constructor TConfServer.Create;
begin
  inherited Create;
  FServerObject := THttpServer.Create;
end;

destructor TConfServer.Destroy;
begin
  FServerObject.Free;
  inherited;
end;

procedure TConfServer.Route(const AMethod, APath: string; const AHandler: TConfHandler);
begin
  THttpServer(FServerObject).Router.Add(AMethod, APath, RouteHandler(AHandler));
end;

procedure TConfServer.Use(const AMiddleware: TConfMiddleware);
begin
  THttpServer(FServerObject).Router.Use(MiddlewareHandler(AMiddleware));
end;

procedure TConfServer.SetMaxHeadBytes(AValue: Integer);
begin
  THttpServer(FServerObject).Options.MaxHeadBytes := AValue;
end;

procedure TConfServer.SetMaxHeaderLines(AValue: Integer);
begin
  THttpServer(FServerObject).Options.MaxHeaderLines := AValue;
end;

procedure TConfServer.SetMaxBodyBytes(AValue: Int64);
begin
  THttpServer(FServerObject).Options.MaxBodyBytes := AValue;
end;

procedure TConfServer.SetCompression(AEnabled: Boolean; AMinBytes: Integer);
begin
  THttpServer(FServerObject).Options.Compress := AEnabled;
  THttpServer(FServerObject).Options.CompressMinBytes := AMinBytes;
end;

procedure TConfServer.SetUploadFolder(const APath: string);
begin
  THttpServer(FServerObject).Options.UploadFolder := APath;
end;

procedure TConfServer.Start;
begin
  var Failure := THttpServer(FServerObject).Start('127.0.0.1', 0);
  if not Failure.Ok then
    raise ENetError.Create(Failure.Text);
end;

procedure TConfServer.Stop;
begin
  THttpServer(FServerObject).Stop;
end;

function TConfServer.Port: Word;
begin
  Result := THttpServer(FServerObject).Port;
end;

function TConfServer.ConnectionCount: Integer;
begin
  Result := THttpServer(FServerObject).ConnectionCount;
end;

function TConfServer.WaitConnectionCount(ACount: Integer; ATimeoutMs: Integer): Boolean;
begin
  var Limit := GetTickCount64 + UInt64(ATimeoutMs);
  while (ConnectionCount <> ACount) and (GetTickCount64 < Limit) do
    Sleep(2);
  Result := ConnectionCount = ACount;
end;

{ TConfReply }

function TConfReply.Header(const AName: string): string;
begin
  Result := PairValue(Headers, AName);
end;

function TConfReply.BodyText: string;
begin
  Result := if Body = nil then '' else Utf8ToText(@Body[0], Length(Body));
end;

{ TConfClient }

type
  IClientHolder = interface
    ['{7E0C6B0A-3B7B-4B57-9A2E-5D1B8F0C61A4}']
    function Client: THttpClient;
  end;

  { frees the client with the adapter's field }
  TClientHolder = class(TInterfacedObject, IClientHolder)
  strict private
    FClient: THttpClient;
  public
    constructor Create;
    destructor Destroy; override;
    function Client: THttpClient;
  end;

constructor TClientHolder.Create;
begin
  inherited Create;
  FClient := THttpClient.Create;
end;

destructor TClientHolder.Destroy;
begin
  FClient.Free;
  inherited;
end;

function TClientHolder.Client: THttpClient;
begin
  Result := FClient;
end;

constructor TConfClient.Create;
begin
  inherited Create;
  FClient := TClientHolder.Create as IClientHolder;
end;

procedure TConfClient.SetTimeoutMs(AValue: Integer);
begin
  (FClient as IClientHolder).Client.QuietMs := AValue;
end;

procedure TConfClient.SetFollowRedirects(AEnabled: Boolean; AMaxCount: Integer);
begin
  var Client := (FClient as IClientHolder).Client;
  Client.FollowRedirects := AEnabled;
  Client.MaxRedirects := AMaxCount;
end;

procedure TConfClient.SetCookies(AEnabled: Boolean);
begin
  (FClient as IClientHolder).Client.UseCookies := AEnabled;
end;

procedure TConfClient.SetReuseConnections(AEnabled: Boolean);
begin
  (FClient as IClientHolder).Client.ReuseConnections := AEnabled;
end;

function TConfClient.Send(const AMethod, AUrl: string; const AHeaders: TConfPairs; const ABody: TBytes): TConfReply;
begin
  var Request := TClientRequest.Make(AMethod, AUrl);
  Request.Headers := ToValues(AHeaders);
  if ABody <> nil then
    Request.SetBytes(ABody);
  var Reply := (FClient as IClientHolder).Client.Send(Request);
  Result.StatusCode := Reply.StatusCode;
  Result.StatusText := Reply.Reason;
  Result.Headers := FromValues(Reply.Headers);
  Result.Body := Reply.Body;
  Result.Error := Reply.Failure.Text;
end;

function TConfClient.Get(const AUrl: string): TConfReply;
begin
  Result := Send('GET', AUrl, nil, nil);
end;

end.
