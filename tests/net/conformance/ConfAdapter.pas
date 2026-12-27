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
  Net.HttpUtils,
  Net.HttpParams,
  Net.HttpParser,
  Net.WebSocketParser,
  Net.Socket.Base,
  Net.HttpServer.Base,
  Net.HttpServer,
  Net.HttpClient,
  Net.HttpRequest;
{$ENDREGION}

function ConfKnownBugs: TConfKnownBugs;
begin
  Result := [kbTwoDigitYearIs20xx, kbAsctimeNotRead, kbFullDayNameNotRead, kbCookiePathGetsSlash, kbLeadingEmptyLineRejected];
end;

function Pairs(const AItems: array of string): TConfPairs;
begin
  SetLength(Result, Length(AItems) div 2);
  for var I := 0 to High(Result) do
  begin
    Result[I].Name := AItems[I * 2];
    Result[I].Value := AItems[I * 2 + 1];
  end;
end;

function PairValue(const APairs: TConfPairs; const AName: string): string;
begin
  Result := '';
  for var Pair in APairs do
    if SameText(Pair.Name, AName) then
      Exit(Pair.Value);
end;

function PairsOf(AParams: TBaseParams): TConfPairs;
begin
  SetLength(Result, AParams.Count);
  for var I := 0 to AParams.Count - 1 do
  begin
    Result[I].Name := AParams.Items[I].Name;
    Result[I].Value := AParams.Items[I].Value;
  end;
end;

function StreamBytes(AStream: TStream): TBytes;
begin
  Result := nil;
  if AStream = nil then
    Exit;

  SetLength(Result, AStream.Size);
  AStream.Position := 0;
  if Length(Result) > 0 then
    AStream.ReadBuffer(Result[0], Length(Result));
end;

{ TConfPair }

class function TConfPair.Of_(const AName, AValue: string): TConfPair;
begin
  Result.Name := AName;
  Result.Value := AValue;
end;

{ TConfParseLimits }

class function TConfParseLimits.None: TConfParseLimits;
begin
  Result := Default(TConfParseLimits);
end;

{$REGION 'pure functions'}

function ConfUrlEncode(const AText: string): string;
begin
  Result := THttpUtils.UrlEncode(AText);
end;

function ConfUrlDecode(const AText: string; APlusIsSpace: Boolean): string;
begin
  Result := THttpUtils.UrlDecode(AText, APlusIsSpace);
end;

function ConfSplitUrl(const AUrl: string; out AScheme, AHost: string; out APort: Integer;
  out APathAndQuery: string): Boolean;
var
  Port: Word;
begin
  Result := THttpUtils.ExtractUrl(AUrl, AScheme, AHost, Port, APathAndQuery);
  APort := Port;
end;

function ConfNormalizePath(const APath: string; out ANormal: string): Boolean;
begin
  Result := THttpUtils.NormalizeUrlPath(APath, ANormal);
end;

function ConfParseQuery(const AText: string): TConfPairs;
begin
  var Params := THttpUrlParams.Create;
  try
    Params.Decode(AText);
    Result := PairsOf(Params);
  finally
    Params.Free;
  end;
end;

function ConfBuildQuery(const APairs: TConfPairs): string;
begin
  var Params := THttpUrlParams.Create;
  try
    for var Pair in APairs do
      Params.Add(Pair.Name, Pair.Value, True);
    Result := Params.Encode;
  finally
    Params.Free;
  end;
end;

function ConfParseHeaderBlock(const AText: string): TConfPairs;
begin
  var Header := THttpHeader.Create;
  try
    Header.Decode(AText);
    Result := PairsOf(Header);
  finally
    Header.Free;
  end;
end;

function ConfBuildHeaderBlock(const APairs: TConfPairs): string;
begin
  var Header := THttpHeader.Create;
  try
    for var Pair in APairs do
      Header.Add(Pair.Name, Pair.Value, True);
    Result := Header.Encode;
  finally
    Header.Free;
  end;
end;

function ConfParseCookieHeader(const AText: string): TConfPairs;
begin
  var Cookies := TRequestCookies.Create;
  try
    Cookies.Decode(AText);
    Result := PairsOf(Cookies);
  finally
    Cookies.Free;
  end;
end;

function ConfParseSetCookie(const AText, ADefaultDomain: string): TConfSetCookie;
begin
  var Cookie := TResponseCookie.Create(AText, ADefaultDomain);
  Result := Default(TConfSetCookie);
  Result.Name := Cookie.Name;
  Result.Value := Cookie.Value;
  Result.Path := Cookie.Path;
  Result.Domain := Cookie.Domain;
  Result.MaxAge := Cookie.MaxAge;
  Result.HttpOnly := Cookie.HttpOnly;
  Result.Secure := Cookie.Secure;
  case Cookie.SameSite of
    ssmStrict:
      Result.SameSite := 'Strict';
    ssmLax:
      Result.SameSite := 'Lax';
    ssmNone:
      Result.SameSite := 'None';
  end;
end;

function SameSiteOf(const AText: string): TSameSiteMode;
begin
  if SameText(AText, 'Strict') then
    Result := ssmStrict
  else if SameText(AText, 'Lax') then
    Result := ssmLax
  else if SameText(AText, 'None') then
    Result := ssmNone
  else
    Result := ssmUnset;
end;

function ConfBuildSetCookie(const ACookie: TConfSetCookie): string;
begin
  var Cookie := TResponseCookie.Create(ACookie.Name, ACookie.Value, ACookie.MaxAge, ACookie.Path, ACookie.Domain,
    ACookie.HttpOnly, ACookie.Secure, SameSiteOf(ACookie.SameSite));
  Result := Cookie.Encode;
end;

function ConfHttpDate(const AUtc: TDateTime): string;
begin
  Result := THttpUtils.RFC1123_DateToStr(AUtc);
end;

function ConfParseHttpDate(const AText: string): TDateTime;
begin
  Result := THttpUtils.RFC1123_StrToDate(AText);
end;

function ConfMimeOfFile(const AFileName: string): string;
begin
  Result := THttpUtils.GetFileMIMEType(AFileName);
end;

function ConfStatusText(ACode: Integer): string;
begin
  Result := THttpUtils.GetHttpStatusText(ACode);
end;

function ConfHtmlEscape(const AText: string): string;
begin
  Result := THttpUtils.HtmlEncode(AText);
end;

function ConfHtmlUnescape(const AText: string): string;
begin
  Result := THttpUtils.HtmlDecode(AText);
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
  Result := THttpUtils.IsSafeFileRelPath(APath);
end;

{$ENDREGION}

{$REGION 'multipart'}

function ConfParseMultipart(const ABoundary: string; const ABody: TBytes; APieceSize: Integer;
  out AParts: TArray<TConfPart>): TConfMultipartOutcome;
begin
  AParts := nil;
  var Form := THttpMultiPartFormData.Create;
  try
    Form.StoragePath := '';
    Form.AutoDeleteFiles := True;
    try
      Form.InitWithBoundary(ABoundary);
    except
      Exit(cmFailed);
    end;

    var Piece := APieceSize;
    if Piece <= 0 then
      Piece := Length(ABody);

    var State := frContinue;
    var Offset := 0;
    while (Offset < Length(ABody)) and (State = frContinue) do
    begin
      var Count := Piece;
      if Count > Length(ABody) - Offset then
        Count := Length(ABody) - Offset;

      State := Form.Decode(@ABody[Offset], Count);
      Inc(Offset, Count);
    end;

    case State of
      frComplete:
        Result := cmComplete;
      frFailed:
        Result := cmFailed;
    else
      Result := cmIncomplete;
    end;

    SetLength(AParts, Form.Count);
    for var I := 0 to Form.Count - 1 do
    begin
      var Field := Form.Items[I];
      AParts[I].Name := Field.Name;
      AParts[I].FileName := Field.FileName;
      AParts[I].ContentType := Field.ContentType;
      AParts[I].Data := Field.AsBytes;
    end;
  finally
    Form.Free;
  end;
end;

function ConfBuildMultipart(const ABoundary: string; const AParts: TArray<TConfPart>): TBytes;
begin
  var Form := THttpMultiPartFormData.Create;
  Form.Boundary := ABoundary;
  for var Part in AParts do
  begin
    if Part.FileName <> '' then
    begin
      var Data := TBytesStream.Create(Part.Data);
      Form.AddFile(Part.Name, Part.FileName, Data, True);
    end
    else
      Form.AddField(Part.Name, Part.Data);
  end;

  var Stream := THttpMultiPartFormStream.Create(Form, True);
  try
    SetLength(Result, Stream.Size);
    Stream.Position := 0;
    if Length(Result) > 0 then
      Stream.ReadBuffer(Result[0], Length(Result));
  finally
    Stream.Free;
  end;
end;

{$ENDREGION}

{$REGION 'HTTP messages'}

type
  { what the parser asks of whoever drives it: the header block is read here, and the answers about it come from here }
  TParseDriver = class
  public
    Parser: THttpParser;
    Header: THttpHeader;
    Outcome: TConfParseResult;
    Head: string;
    Body: TBytesStream;
    IsResponse: Boolean;
    AnswersHead: Boolean;
    constructor Create;
    destructor Destroy; override;
    procedure OnBegin;
    procedure OnHeaderData(const ADataPtr: Pointer; const ADataSize: Integer);
    function OnGetHeaderValue(const AHeaderName: string; out AHeaderValue: string): Boolean;
    function OnHeaderCount(const AHeaderName: string): Integer;
    procedure OnBodyData(const ADataPtr: Pointer; const ADataSize: Integer);
    procedure OnSuccess;
    procedure OnFailed(const ACode: Integer; const AError: string);
  end;

constructor TParseDriver.Create;
begin
  inherited Create;
  Parser := THttpParser.Create;
  Header := THttpHeader.Create;
  Body := TBytesStream.Create;
  Parser.OnParseBegin := OnBegin;
  Parser.OnHeaderData := OnHeaderData;
  Parser.OnGetHeaderValue := OnGetHeaderValue;
  Parser.OnHeaderCount := OnHeaderCount;
  Parser.OnBodyData := OnBodyData;
  Parser.OnParseSuccess := OnSuccess;
  Parser.OnParseFailed := OnFailed;
end;

destructor TParseDriver.Destroy;
begin
  Parser.Free;
  Header.Free;
  Body.Free;
  inherited;
end;

procedure TParseDriver.OnBegin;
begin
  Head := '';
  Header.Clear;
  Body.Size := 0;
end;

procedure TParseDriver.OnHeaderData(const ADataPtr: Pointer; const ADataSize: Integer);
begin
  Head := THttpUtils.HeaderBytesToString(ADataPtr, ADataSize);
  var LineEnd := Pos(#13#10, Head);
  Header.Decode(Copy(Head, LineEnd + 2, MaxInt));
  if not IsResponse then
    Exit;

  { a response: its status says whether a body follows }
  var Parts := Copy(Head, 1, LineEnd - 1).Split([' ']);
  var Status := 0;
  if Length(Parts) >= 2 then
    Status := StrToIntDef(Parts[1], 0);

  if (Status >= 100) and (Status < 200) and (Status <> 101) then
    Parser.Interim := True
  else if AnswersHead or (Status = 204) or (Status = 304) or (Status = 101) then
    Parser.NoBody := True;
end;

function TParseDriver.OnGetHeaderValue(const AHeaderName: string; out AHeaderValue: string): Boolean;
begin
  Result := Header.ExistsParam(AHeaderName);
  AHeaderValue := Header[AHeaderName];
end;

function TParseDriver.OnHeaderCount(const AHeaderName: string): Integer;
begin
  Result := Header.CountParam(AHeaderName);
end;

procedure TParseDriver.OnBodyData(const ADataPtr: Pointer; const ADataSize: Integer);
begin
  if ADataSize > 0 then
    Body.WriteBuffer(ADataPtr^, ADataSize);
end;

procedure TParseDriver.OnSuccess;
begin
  var Index := Length(Outcome.Messages);
  SetLength(Outcome.Messages, Index + 1);
  Outcome.Messages[Index].Head := Head;
  Outcome.Messages[Index].Body := Copy(Body.Bytes, 0, Body.Size);
  Body.Size := 0;
end;

procedure TParseDriver.OnFailed(const ACode: Integer; const AError: string);
begin
  Outcome.Failed := True;
  Outcome.FailCode := ACode;
end;

function ConfParseHttp(AIsResponse: Boolean; const ABytes: TBytes; APieceSize: Integer;
  const ALimits: TConfParseLimits; AAnswersHead: Boolean; AClosedAtEnd: Boolean): TConfParseResult;
begin
  var Driver := TParseDriver.Create;
  try
    Driver.IsResponse := AIsResponse;
    Driver.AnswersHead := AAnswersHead;
    Driver.Parser.IsResponse := AIsResponse;
    Driver.Parser.MaxHeaderSize := ALimits.MaxHeadBytes;
    Driver.Parser.MaxHeaderCount := ALimits.MaxHeaderLines;
    Driver.Parser.MaxBodyDataSize := ALimits.MaxBodyBytes;

    var Piece := APieceSize;
    if Piece <= 0 then
      Piece := Length(ABytes);

    var Offset := 0;
    while (Offset < Length(ABytes)) and not Driver.Outcome.Failed do
    begin
      var Count := Piece;
      if Count > Length(ABytes) - Offset then
        Count := Length(ABytes) - Offset;

      var Buffer: Pointer := @ABytes[Offset];
      var Left := Count;
      while (Left > 0) and not Driver.Outcome.Failed do
      begin
        var Before := Left;
        Driver.Parser.Decode(Buffer, Left);
        if Left >= Before then
          Break;
      end;
      Inc(Offset, Count);
    end;

    if AClosedAtEnd and not Driver.Outcome.Failed then
      Driver.Outcome.EndedByClose := Driver.Parser.FinishOnClose;

    Driver.Outcome.Pending := (not Driver.Outcome.Failed) and not Driver.Parser.IsIdle;
    Result := Driver.Outcome;
  finally
    Driver.Free;
  end;
end;

{$ENDREGION}

{$REGION 'WebSocket'}

procedure AppendWsEvent(var AOutcome: TConfWsResult; AKind: TConfWsEventKind; const AData: TBytes);
begin
  var Index := Length(AOutcome.Events);
  SetLength(AOutcome.Events, Index + 1);
  AOutcome.Events[Index].Kind := AKind;
  AOutcome.Events[Index].Data := Copy(AData, 0, Length(AData));
end;

function ConfParseWsFrames(AServerSide: Boolean; const ABytes: TBytes; APieceSize: Integer;
  AMaxMessageBytes: Integer): TConfWsResult;
var
  Outcome: TConfWsResult;
  Parser: TWebSocketParser;
begin
  Outcome := Default(TConfWsResult);
  Parser := TWebSocketParser.Create(
    procedure(const AOpCode: Byte; const AData: TBytes)
    begin
      case AOpCode of
        WS_OP_CLOSE:
          AppendWsEvent(Outcome, weClose, AData);
        WS_OP_PING:
          AppendWsEvent(Outcome, wePing, AData);
        WS_OP_PONG:
          AppendWsEvent(Outcome, wePong, AData);
      end;
    end,
    procedure(const AType: TWsMessageType; const AData: TBytes)
    begin
      if AType = wtText then
        AppendWsEvent(Outcome, weText, AData)
      else
        AppendWsEvent(Outcome, weBinary, AData);
    end,
    procedure
    begin
      Outcome.Failed := True;
    end,
    AServerSide);
  try
    if AMaxMessageBytes > 0 then
      Parser.MaxMessageSize := AMaxMessageBytes;

    var Piece := APieceSize;
    if Piece <= 0 then
      Piece := Length(ABytes);

    var Offset := 0;
    while (Offset < Length(ABytes)) and not Outcome.Failed do
    begin
      var Count := Piece;
      if Count > Length(ABytes) - Offset then
        Count := Length(ABytes) - Offset;

      var Buffer: Pointer := @ABytes[Offset];
      var Left := Count;
      while (Left > 0) and not Outcome.Failed do
      begin
        var Before := Left;
        Parser.Decode(Buffer, Left);
        if Left >= Before then
          Break;
      end;
      Inc(Offset, Count);
    end;

    if Outcome.Failed or Parser.Failed then
    begin
      Outcome.Failed := True;
      Outcome.FailCloseCode := Parser.FailCode;
    end;
  finally
    Parser.Free;
  end;
  Result := Outcome;
end;

function ConfBuildWsFrame(AOpcode: Integer; AFin: Boolean; AMaskKey: Cardinal; const APayload: TBytes): TBytes;
begin
  Result := TWebSocketParser.MakeFrameData(Byte(AOpcode), AFin, AMaskKey, Pointer(APayload), Length(APayload));
end;

function ConfWsAcceptValue(const AKey: string): string;
begin
  Result := TWebSocketParser.MakeSecWebSocketAccept(AKey);
end;

function ConfBuildWsClosePayload(ACode: Integer; const AReason: string): TBytes;
begin
  Result := TWebSocketParser.MakeClosePayload(Word(ACode), AReason);
end;

function ConfIsValidWsCloseCode(ACode: Integer): Boolean;
begin
  Result := TWebSocketParser.IsValidReceivedCloseCode(Word(ACode));
end;

{$ENDREGION}

{$REGION 'server'}

function RequestOf(const ARequest: TConfRequest): IHttpRequest;
begin
  Result := ARequest.FRequest as IHttpRequest;
end;

function ResponseOf(const AResponse: TConfResponse): IHttpResponse;
begin
  Result := AResponse.FResponse as IHttpResponse;
end;

{ TConfEventStream }

procedure TConfEventStream.SendData(const AData: string);
begin
  (FStream as IHttpSSE).SendData(AData);
end;

procedure TConfEventStream.SendEvent(const AEvent, AData: string);
begin
  (FStream as IHttpSSE).SendEvent(AEvent, AData);
end;

procedure TConfEventStream.Close;
begin
  (FStream as IHttpSSE).Close;
end;

{ TConfRequest }

function TConfRequest.Method: string;
begin
  Result := RequestOf(Self).Method;
end;

function TConfRequest.Path: string;
begin
  Result := RequestOf(Self).Path;
end;

function TConfRequest.RawTarget: string;
begin
  Result := RequestOf(Self).RawPathAndParams;
end;

function TConfRequest.Version: string;
begin
  Result := RequestOf(Self).Version;
end;

function TConfRequest.Header(const AName: string): string;
begin
  Result := RequestOf(Self).Header[AName];
end;

function TConfRequest.Query(const AName: string): string;
begin
  Result := RequestOf(Self).Query[AName];
end;

function TConfRequest.Cookie(const AName: string): string;
begin
  Result := RequestOf(Self).Cookies[AName];
end;

function TConfRequest.PathParam(const AName: string): string;
begin
  Result := RequestOf(Self).Params[AName];
end;

function TConfRequest.HostName: string;
begin
  Result := RequestOf(Self).HostName;
end;

function TConfRequest.KeepAlive: Boolean;
begin
  Result := RequestOf(Self).KeepAlive;
end;

function TConfRequest.BodyBytes: TBytes;
begin
  var Request := RequestOf(Self);
  if Request.Body is TStream then
    Result := StreamBytes(TStream(Request.Body))
  else
    Result := Request.RawBody;
end;

function TConfRequest.BodyText: string;
begin
  Result := TEncoding.UTF8.GetString(BodyBytes);
end;

function TConfRequest.BodySize: Int64;
begin
  Result := RequestOf(Self).PostDataSize;
end;

function TConfRequest.FormField(const AName: string): string;
begin
  var Request := RequestOf(Self);
  if Request.Body is THttpUrlParams then
    Result := THttpUrlParams(Request.Body)[AName]
  else if Request.Body is THttpMultiPartFormData then
    Result := THttpMultiPartFormData(Request.Body).AsString(AName)
  else
    Result := '';
end;

function TConfRequest.PartCount: Integer;
begin
  var Request := RequestOf(Self);
  if Request.Body is THttpMultiPartFormData then
    Result := THttpMultiPartFormData(Request.Body).Count
  else
    Result := 0;
end;

function TConfRequest.PartFileName(const AName: string): string;
var
  Field: TFormField;
begin
  Result := '';
  var Request := RequestOf(Self);
  if (Request.Body is THttpMultiPartFormData)
    and THttpMultiPartFormData(Request.Body).FindField(AName, Field) then
    Result := Field.FileName;
end;

function TConfRequest.PartBytes(const AName: string): TBytes;
begin
  Result := nil;
  var Request := RequestOf(Self);
  if Request.Body is THttpMultiPartFormData then
    Result := THttpMultiPartFormData(Request.Body).AsBytes(AName);
end;

function TConfRequest.PeerAddress: string;
begin
  Result := RequestOf(Self).Connection.PeerAddr;
end;

function TConfRequest.ConnectionId: UInt64;
begin
  Result := RequestOf(Self).Connection.UID;
end;

{ TConfResponse }

procedure TConfResponse.SetStatus(ACode: Integer);
begin
  ResponseOf(Self).StatusCode := ACode;
end;

procedure TConfResponse.SetHeader(const AName, AValue: string);
begin
  ResponseOf(Self).Header[AName] := AValue;
end;

procedure TConfResponse.SetContentType(const AValue: string);
begin
  ResponseOf(Self).ContentType := AValue;
end;

procedure TConfResponse.AddCookie(const ACookie: TConfSetCookie);
begin
  ResponseOf(Self).Cookies.AddOrSet(ACookie.Name, ACookie.Value, ACookie.MaxAge, ACookie.Path, ACookie.Domain,
    ACookie.HttpOnly, ACookie.Secure, SameSiteOf(ACookie.SameSite));
end;

procedure TConfResponse.SendText(const AText: string);
begin
  ResponseOf(Self).Send(AText);
end;

procedure TConfResponse.SendBytes(const ABytes: TBytes);
begin
  ResponseOf(Self).Send(ABytes);
end;

procedure TConfResponse.SendStream(AStream: TStream);
begin
  var Stream := AStream;
  ResponseOf(Self).Send(Stream,
    procedure(const AConnection: IConnection; const ASuccess: Boolean)
    begin
      Stream.Free;
    end);
end;

procedure TConfResponse.SendFile(const AFileName: string);
begin
  ResponseOf(Self).SendFile(AFileName);
end;

procedure TConfResponse.SendStatus(ACode: Integer; const AText: string);
begin
  ResponseOf(Self).SendStatus(ACode, AText);
end;

procedure TConfResponse.Redirect(const AUrl: string);
begin
  ResponseOf(Self).Redirect(AUrl);
end;

function TConfResponse.OpenEventStream: TConfEventStream;
begin
  Result.FStream := ResponseOf(Self).OpenSSE;
end;

function TConfResponse.Sent: Boolean;
begin
  Result := ResponseOf(Self).Sent;
end;

{ TConfServer }

constructor TConfServer.Create;
begin
  inherited Create;
  var Server := THttpServer.Create(2, False);
  FServerObject := Server;
  FServer := Server as IHttpServer;
  { no surprises from the machine: uploads go to a folder a test names, or stay in memory }
  Server.StoragePath := '';
end;

destructor TConfServer.Destroy;
begin
  Stop;
  FServerObject := nil;
  FServer := nil;
  inherited;
end;

procedure TConfServer.Route(const AMethod, APath: string; const AHandler: TConfHandler);
begin
  (FServer as IHttpServer).Route(AMethod, APath,
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      Request: TConfRequest;
      Response: TConfResponse;
    begin
      AHandled := True;
      Request.FRequest := ARequest;
      Response.FResponse := AResponse;
      AHandler(Request, Response);
    end);
end;

procedure TConfServer.Use(const AMiddleware: TConfMiddleware);
begin
  (FServer as IHttpServer).Use(
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    var
      Request: TConfRequest;
      Response: TConfResponse;
    begin
      Request.FRequest := ARequest;
      Response.FResponse := AResponse;
      var Stop := False;
      AMiddleware(Request, Response, Stop);
      AHandled := Stop;
    end);
end;

procedure TConfServer.SetMaxHeadBytes(AValue: Integer);
begin
  THttpServer(FServerObject).MaxHeaderSize := AValue;
end;

procedure TConfServer.SetMaxHeaderLines(AValue: Integer);
begin
  THttpServer(FServerObject).MaxHeaderCount := AValue;
end;

procedure TConfServer.SetMaxBodyBytes(AValue: Int64);
begin
  THttpServer(FServerObject).MaxPostDataSize := AValue;
end;

procedure TConfServer.SetCompression(AEnabled: Boolean; AMinBytes: Integer);
begin
  THttpServer(FServerObject).Compressible := AEnabled;
  THttpServer(FServerObject).MinCompressSize := AMinBytes;
end;

procedure TConfServer.SetUploadFolder(const APath: string);
begin
  THttpServer(FServerObject).StoragePath := APath;
end;

procedure TConfServer.Start;
begin
  var Server := FServer as IHttpServer;
  Server.Addr := '127.0.0.1';
  Server.Port := 0;
  Server.Start;
  for var I := 1 to 500 do
  begin
    if Server.Active and (Server.Port <> 0) then
      Exit;
    Sleep(10);
  end;
  raise Exception.Create('the server did not start');
end;

procedure TConfServer.Stop;
begin
  if FServer <> nil then
    (FServer as IHttpServer).Stop;
end;

function TConfServer.Port: Word;
begin
  Result := (FServer as IHttpServer).Port;
end;

function TConfServer.ConnectionCount: Integer;
begin
  Result := THttpServer(FServerObject).ConnectionsCount;
end;

function TConfServer.WaitConnectionCount(ACount: Integer; ATimeoutMs: Integer): Boolean;
begin
  var Deadline := GetTickCount64 + UInt64(ATimeoutMs);
  repeat
    if ConnectionCount = ACount then
      Exit(True);
    Sleep(10);
  until GetTickCount64 >= Deadline;
  Result := ConnectionCount = ACount;
end;

{$ENDREGION}

{$REGION 'client'}

{ TConfReply }

function TConfReply.Header(const AName: string): string;
begin
  Result := PairValue(Headers, AName);
end;

function TConfReply.BodyText: string;
begin
  Result := TEncoding.UTF8.GetString(Body);
end;

{ TConfClient }

constructor TConfClient.Create;
begin
  inherited Create;
  var Client := THttpClient.Create(1);
  FClient := Client as IHttpClient;
  Client.TimeoutMs := 5000;
end;

procedure TConfClient.SetTimeoutMs(AValue: Integer);
begin
  ((FClient as IHttpClient) as THttpClient).TimeoutMs := AValue;
end;

procedure TConfClient.SetFollowRedirects(AEnabled: Boolean; AMaxCount: Integer);
begin
  (FClient as IHttpClient).FollowRedirects := AEnabled;
  (FClient as IHttpClient).MaxRedirects := AMaxCount;
end;

procedure TConfClient.SetCookies(AEnabled: Boolean);
begin
  (FClient as IHttpClient).UseCookies := AEnabled;
end;

procedure TConfClient.SetReuseConnections(AEnabled: Boolean);
begin
  (FClient as IHttpClient).ReUseConnection := AEnabled;
end;

function TConfClient.Send(const AMethod, AUrl: string; const AHeaders: TConfPairs; const ABody: TBytes): TConfReply;
begin
  var Builder := THttpRequest.New(AMethod, AUrl, FClient as IHttpClient);
  for var Pair in AHeaders do
    Builder.Header(Pair.Name, Pair.Value);

  if Length(ABody) > 0 then
    Builder.BodyBytes(ABody);

  var Reply := Builder.Send;
  Result := Default(TConfReply);
  Result.StatusCode := Reply.StatusCode;
  Result.StatusText := Reply.StatusText;
  Result.Error := Reply.Error;
  Result.Body := Reply.BodyBytes;
  if Reply.Headers <> nil then
    Result.Headers := PairsOf(Reply.Headers);
end;

function TConfClient.Get(const AUrl: string): TConfReply;
begin
  Result := Send('GET', AUrl, nil, nil);
end;

{$ENDREGION}

end.
