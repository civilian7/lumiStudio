unit BodyBeginTests;

{ THttpServerBase.DoOnBodyBegin against raw sockets: the server is asked before it receives a body, and what it refuses
  there is answered at once - the body is not kept, and the answer reaches a client that is still sending. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  Net.SocketAPI,
  Net.HttpServer.Base,
  Net.HttpServer,
  TestChk;
{$ENDREGION}

type
  { refuses a body sent to /upload without an Authorization header; notes what it was shown }
  TGateServer = class(THttpServer)
  strict private
    FAsked: Integer;
    FAskedMethod: string;
    FAskedPath: string;
    FAskedQuery: string;
    FAskedRequestId: string;
    FAskedLength: Int64;
    FAskedBodyThere: Boolean;
    FFailed: Integer;
    FFailedCode: Integer;
    FFailedPath: string;
    FFailedRequestId: string;
    FFailedBodyThere: Boolean;
    FHandled: Integer;
    FHandledBytes: Int64;
    FAskedMax: Int64;
    FAskedTimeout: Int64;
  protected
    procedure DoOnBodyBegin(const AConnection: IHttpConnection; var ADecision: THttpBodyDecision); override;
    procedure DoParseFailed(const AConnection: IHttpConnection; const AStatusCode: Integer;
      const AError: string); override;
  public
    procedure NoteHandled(ABytes: Int64);
    { the clean-up the server's timer runs every 5 seconds }
    procedure Sweep;
    property AskedMax: Int64 read FAskedMax;
    property AskedTimeout: Int64 read FAskedTimeout;
    property Asked: Integer read FAsked;
    property AskedMethod: string read FAskedMethod;
    property AskedPath: string read FAskedPath;
    property AskedQuery: string read FAskedQuery;
    property AskedRequestId: string read FAskedRequestId;
    property AskedLength: Int64 read FAskedLength;
    property AskedBodyThere: Boolean read FAskedBodyThere;
    property Failed: Integer read FFailed;
    property FailedCode: Integer read FFailedCode;
    property FailedPath: string read FFailedPath;
    property FailedRequestId: string read FFailedRequestId;
    property FailedBodyThere: Boolean read FFailedBodyThere;
    property Handled: Integer read FHandled;
    property HandledBytes: Int64 read FHandledBytes;
  end;

  TBodyBeginTests = class(TTestCase)
  strict private
    FServer: TGateServer;
    FServerRef: IHttpServer;
    FListener: TSocket;
    FPort: Word;
    function Dial: TSocket;
    function AcceptOne: TSocket;
    function DialAdopted: TSocket;
    procedure SendText(ASocket: TSocket; const AText: string);
    function ClosedWithin(ASocket: TSocket; ATimeoutMs: Integer): Boolean;
    procedure WaitConnections(ACount: Integer);
    procedure WaitAsked(ACount: Integer);
    procedure WaitFreed(ACount: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Accepted_IsAsBefore;
    procedure Asked_SeesTheRequest;
    procedure NoBody_IsNotAsked;
    procedure Refused_BigBodyGetsTheAnswer;
    procedure Refused_ManyBigBodiesAreNotKept;
    procedure Refused_ChunkedBody;
    procedure Refused_ExpectContinueGetsNo100;
    procedure Accepted_ExpectContinueGets100;
    procedure Refused_FailureSeesTheHeaders;
    procedure TooLarge_FailureSeesTheHeaders;
    procedure Raised_IsRefused;
    procedure Stream_TakesTheBodyAsItIs;
    procedure Stream_BigFileIsNotKeptInMemory;
    procedure Stream_FreedWhenThePeerLeaves;
    procedure Stream_FreedOnTimeout;
    procedure Stream_FreedWhenRefused;
    procedure Stream_WriteFailureIs500;
    procedure Stream_GetsACompressedBodyDecoded;
    procedure Timeout_LongerThanTheServers;
    procedure Limit_ContentLengthIsRefusedAtOnce;
    procedure Limit_ChunkedIsRefusedWhenOver;
    procedure Limit_AboveTheServersAndBackAgain;
    procedure Refused_ReadsNoMoreThanTheLimit;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  Winapi.Windows,
  Winapi.PsAPI,
  System.Hash,
  System.Compress,
  Net.Winsock2;
{$ENDREGION}

const
  MegaByte = 1024 * 1024;
  RefusedText = 'a token is needed';

type
  { a stream given for a body: counted when made and when freed }
  TNotedStream = class(TMemoryStream)
  public
    constructor Create;
    destructor Destroy; override;
  end;

  { a disk that is full after 100 000 bytes }
  TFailingStream = class(TNotedStream)
  public
    function Write(const ABuffer; ACount: LongInt): LongInt; override;
  end;

  { a temporary file that goes with its stream, as an upload kept on disk until it is handled }
  TTempFile = class(TFileStream)
  strict private
    FName: string;
  public
    constructor Create(const AName: string);
    destructor Destroy; override;
  end;

var
  StreamsMade: Integer;
  StreamsFreed: Integer;
  TempFileName: string;

constructor TNotedStream.Create;
begin
  inherited Create;
  AtomicIncrement(StreamsMade);
end;

destructor TNotedStream.Destroy;
begin
  AtomicIncrement(StreamsFreed);
  inherited;
end;

function TFailingStream.Write(const ABuffer; ACount: LongInt): LongInt;
begin
  if Size + ACount > 100000 then
    raise EInOutError.Create('no room in the secret folder');

  Result := inherited Write(ABuffer, ACount);
end;

constructor TTempFile.Create(const AName: string);
begin
  inherited Create(AName, fmCreate);
  FName := AName;
  AtomicIncrement(StreamsMade);
end;

destructor TTempFile.Destroy;
begin
  inherited;
  DeleteFile(FName);
  AtomicIncrement(StreamsFreed);
end;

function Md5Of(const ABytes: TBytes): string;
begin
  var Stream := TBytesStream.Create(ABytes);
  try
    Result := THashMD5.GetHashString(Stream);
  finally
    Stream.Free;
  end;
end;

{ head of a POST to /store; AExtra is whole header lines, each with its CRLF }
function StoreHead(const AExtra: string): string;
begin
  Result := 'POST /store HTTP/1.1'#13#10'Host: test'#13#10 + AExtra + #13#10;
end;

{ head of a POST to /upload; AExtra is whole header lines, each with its CRLF }
function UploadHead(const AExtra: string): string;
begin
  Result := 'POST /upload?kind=big HTTP/1.1'#13#10'Host: test'#13#10
    + 'Content-Type: application/octet-stream'#13#10 + AExtra + #13#10;
end;

function LengthLine(ALength: Int64): string;
begin
  Result := Format('Content-Length: %d'#13#10, [ALength]);
end;

{ one response, its body by Content-Length; all there is when the peer ends first }
function ReadAnswer(ASocket: TSocket): string;
var
  Bytes: TBytes;
begin
  Result := '';
  SetLength(Bytes, 4096);
  while TSocketAPI.Readable(ASocket, 10000) = 1 do
  begin
    var Count := TSocketAPI.Recv(ASocket, Bytes[0], Length(Bytes));
    if Count <= 0 then
      Exit;

    Result := Result + TEncoding.ASCII.GetString(Bytes, 0, Count);
    var HeadEnd := Pos(#13#10#13#10, Result);
    var LengthAt := Pos('content-length:', LowerCase(Result));
    if (HeadEnd > 0) and (LengthAt > 0) and (LengthAt < HeadEnd) then
    begin
      var Value := Copy(Result, LengthAt + 15, 12);
      Value := Trim(Copy(Value, 1, Pos(#13, Value) - 1));
      if Length(Result) >= HeadEnd + 3 + StrToInt(Value) then
        Exit;
    end;
  end;
end;

{ all of the bytes, as a client that does not look at the answer before it is done; the count that went }
function SendAll(ASocket: TSocket; const ABytes: TBytes; ACount: Int64): Int64;
const
  Piece = 64 * 1024;
begin
  Result := 0;
  while Result < ACount do
  begin
    var Size := Piece;
    if ACount - Result < Size then
      Size := Integer(ACount - Result);

    var Sent := TSocketAPI.Send(ASocket, ABytes[Result], Size);
    if Sent <= 0 then
      Exit;

    Inc(Result, Sent);
  end;
end;

function CommittedBytes(out APeak: Int64): Int64;
var
  Counters: PROCESS_MEMORY_COUNTERS;
begin
  FillChar(Counters, SizeOf(Counters), 0);
  Counters.cb := SizeOf(Counters);
  GetProcessMemoryInfo(GetCurrentProcess, Counters, SizeOf(Counters));
  APeak := Int64(Counters.PeakPagefileUsage);
  Result := Int64(Counters.PagefileUsage);
end;

{ TGateServer }

procedure TGateServer.DoOnBodyBegin(const AConnection: IHttpConnection; var ADecision: THttpBodyDecision);
begin
  var Request := AConnection.Request;
  TMonitor.Enter(Self);
  try
    Inc(FAsked);
    FAskedMethod := Request.Method;
    FAskedPath := Request.Path;
    FAskedQuery := Request.Query['kind'];
    FAskedRequestId := Request.Header['X-Request-Id'];
    FAskedLength := Request.ContentLength;
    FAskedBodyThere := Request.Body <> nil;
  finally
    TMonitor.Exit(Self);
  end;

  if Request.Path = '/store' then
  begin
    TMonitor.Enter(Self);
    try
      FAskedMax := ADecision.MaxBodySize;
      FAskedTimeout := ADecision.ReadTimeoutMs;
    finally
      TMonitor.Exit(Self);
    end;

    var Into := Request.Header['X-Into'];
    if Into = 'memory' then
      ADecision.ReceiveInto(TNotedStream.Create)
    else if Into = 'failing' then
      ADecision.ReceiveInto(TFailingStream.Create)
    else if Into = 'file' then
      ADecision.ReceiveInto(TTempFile.Create(TempFileName));

    if Request.Header['X-Max'] <> '' then
      ADecision.MaxBodySize := StrToInt64(Request.Header['X-Max']);
    if Request.Header['X-Timeout'] <> '' then
      ADecision.ReadTimeoutMs := StrToInt64(Request.Header['X-Timeout']);
    if Request.Header['X-Refuse'] <> '' then
      ADecision.Reject(403, 'not this one');
    Exit;
  end;

  if Request.Path = '/raise' then
    raise Exception.Create('a secret of the server');

  if Request.Path = '/teapot' then
    raise EHttpStatusException.Create('short and stout', 418);

  if Request.Header['Authorization'] = '' then
  begin
    AConnection.Response.Header['WWW-Authenticate'] := 'Bearer';
    ADecision.Reject(401, RefusedText);
  end;
end;

procedure TGateServer.DoParseFailed(const AConnection: IHttpConnection; const AStatusCode: Integer;
  const AError: string);
begin
  TMonitor.Enter(Self);
  try
    Inc(FFailed);
    FFailedCode := AStatusCode;
    FFailedPath := AConnection.Request.Path;
    FFailedRequestId := AConnection.Request.Header['X-Request-Id'];
    FFailedBodyThere := AConnection.Request.Body <> nil;
  finally
    TMonitor.Exit(Self);
  end;

  inherited;
end;

procedure TGateServer.Sweep;
begin
  SweepReadTimeouts;
end;

procedure TGateServer.NoteHandled(ABytes: Int64);
begin
  TMonitor.Enter(Self);
  try
    Inc(FHandled);
    Inc(FHandledBytes, ABytes);
  finally
    TMonitor.Exit(Self);
  end;
end;

{ TBodyBeginTests }

procedure TBodyBeginTests.SetUp;
var
  Address: TSockAddrIn;
begin
  FServer := TGateServer.Create(3, False);
  FServerRef := FServer;
  var Server := FServer;

  FServerRef.Post('/upload',
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := True;
      Server.NoteHandled(ARequest.PostDataSize);
      AResponse.Send(Format('got %d', [ARequest.PostDataSize]));
    end);

  FServerRef.Post('/store',
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    const
      Kinds: array[TBodyType] of string = ('none', 'urlencoded', 'multipart', 'binary');
    begin
      AHandled := True;
      Server.NoteHandled(ARequest.PostDataSize);
      var Shown := Format('stored %d %s %s', [ARequest.PostDataSize, ARequest.Body.ClassName, Kinds[ARequest.BodyType]]);
      if ARequest.Body is TStream then
      begin
        var Stream := TStream(ARequest.Body);
        Shown := Shown + Format(' at=%d size=%d', [Stream.Position, Stream.Size]);
        Shown := Shown + ' md5=' + THashMD5.GetHashString(Stream);
      end;
      AResponse.Send(Shown);
    end);

  StreamsMade := 0;
  StreamsFreed := 0;
  TempFileName := ExtractFilePath(ParamStr(0)) + 'bodybegin-upload.tmp';
  DeleteFile(TempFileName);

  FServerRef.Get('/hello',
    procedure(const ARequest: IHttpRequest; const AResponse: IHttpResponse; var AHandled: Boolean)
    begin
      AHandled := True;
      AResponse.Send('hello');
    end);

  FListener := TSocketAPI.NewTcp;
  FillChar(Address, SizeOf(Address), 0);
  Address.sin_family := AF_INET;
  Address.sin_addr.S_addr := htonl(INADDR_LOOPBACK);
  Chk.AreEqual(0, TSocketAPI.Bind(FListener, @Address, SizeOf(Address)), 'bind');
  Chk.AreEqual(0, TSocketAPI.Listen(FListener), 'listen');
  var Size: Integer := SizeOf(Address);
  TSocketAPI.GetSockName(FListener, @Address, Size);
  FPort := ntohs(Address.sin_port);
end;

procedure TBodyBeginTests.TearDown;
begin
  TSocketAPI.CloseSocket(FListener);
  FServer := nil;
  FServerRef := nil;
end;

function TBodyBeginTests.Dial: TSocket;
var
  Address: TSockAddrIn;
begin
  Result := TSocketAPI.NewTcp;
  FillChar(Address, SizeOf(Address), 0);
  Address.sin_family := AF_INET;
  Address.sin_addr.S_addr := htonl(INADDR_LOOPBACK);
  Address.sin_port := htons(FPort);
  Chk.AreEqual(0, TSocketAPI.Connect(Result, @Address, SizeOf(Address)), 'connect');
end;

function TBodyBeginTests.AcceptOne: TSocket;
begin
  Chk.AreEqual(1, TSocketAPI.Readable(FListener, 5000), 'a connection to accept');
  Result := TSocketAPI.Accept(FListener, nil, nil);
  Chk.IsTrue(Result <> INVALID_SOCKET, 'accept');
end;

function TBodyBeginTests.DialAdopted: TSocket;
begin
  Result := Dial;
  FServer.Adopt(AcceptOne);
end;

procedure TBodyBeginTests.SendText(ASocket: TSocket; const AText: string);
begin
  var Bytes := TEncoding.ASCII.GetBytes(AText);
  Chk.AreEqual(Length(Bytes), TSocketAPI.Send(ASocket, Bytes[0], Length(Bytes)), 'send');
end;

function TBodyBeginTests.ClosedWithin(ASocket: TSocket; ATimeoutMs: Integer): Boolean;
begin
  if TSocketAPI.Readable(ASocket, ATimeoutMs) <> 1 then
    Exit(False);

  var Data: Byte := 0;
  Result := TSocketAPI.Recv(ASocket, Data, 1) <= 0;
end;

procedure TBodyBeginTests.WaitConnections(ACount: Integer);
begin
  for var I := 1 to 500 do
  begin
    if FServer.ConnectionsCount = ACount then
      Exit;
    Sleep(10);
  end;
  Chk.AreEqual(ACount, FServer.ConnectionsCount, 'connections of the server');
end;

procedure TBodyBeginTests.WaitAsked(ACount: Integer);
begin
  for var I := 1 to 500 do
  begin
    if FServer.Asked >= ACount then
      Break;
    Sleep(10);
  end;
  Chk.AreEqual(ACount, FServer.Asked, 'asked');
end;

procedure TBodyBeginTests.WaitFreed(ACount: Integer);
begin
  for var I := 1 to 500 do
  begin
    if StreamsFreed >= ACount then
      Break;
    Sleep(10);
  end;
  Chk.AreEqual(ACount, StreamsFreed, 'streams freed');
  Chk.AreEqual(ACount, StreamsMade, 'of those made');
end;

{ a body that is let in arrives whole, and the connection goes on }
procedure TBodyBeginTests.Accepted_IsAsBefore;
var
  Body: TBytes;
begin
  SetLength(Body, 300000);
  var Client := DialAdopted;
  for var I := 1 to 2 do
  begin
    SendText(Client, UploadHead('Authorization: Bearer t'#13#10 + LengthLine(Length(Body))));
    Chk.AreEqual(Int64(Length(Body)), SendAll(Client, Body, Length(Body)), 'the body went');
    var Answer := ReadAnswer(Client);
    Chk.Contains(Answer, 'HTTP/1.1 200', 'status');
    Chk.Contains(Answer, 'got 300000', 'the handler had the body');
  end;
  Chk.AreEqual(2, FServer.Asked, 'asked once for a request');
  Chk.AreEqual(2, FServer.Handled, 'both handled');
  Chk.AreEqual(0, FServer.Failed, 'none failed');

  { chunked }
  SendText(Client, UploadHead('Authorization: Bearer t'#13#10'Transfer-Encoding: chunked'#13#10)
    + '5'#13#10'hello'#13#10'6'#13#10' world'#13#10'0'#13#10#13#10);
  Chk.Contains(ReadAnswer(Client), 'got 11', 'a chunked body');
  Chk.AreEqual(3, FServer.Asked, 'asked for the chunked one');
  Chk.AreEqual(Int64(-1), FServer.AskedLength, 'no length when chunked');

  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

procedure TBodyBeginTests.Asked_SeesTheRequest;
begin
  var Client := DialAdopted;
  SendText(Client, UploadHead('Authorization: Bearer t'#13#10'X-Request-Id: r-17'#13#10 + LengthLine(5)));
  { the body is not sent yet: what is seen is seen before it }
  for var I := 1 to 300 do
  begin
    if FServer.Asked > 0 then
      Break;
    Sleep(10);
  end;
  Chk.AreEqual(1, FServer.Asked, 'asked before the body came');
  Chk.AreEqual('POST', FServer.AskedMethod, 'method');
  Chk.AreEqual('/upload', FServer.AskedPath, 'path');
  Chk.AreEqual('big', FServer.AskedQuery, 'query');
  Chk.AreEqual('r-17', FServer.AskedRequestId, 'a header');
  Chk.AreEqual(Int64(5), FServer.AskedLength, 'Content-Length');
  Chk.IsFalse(FServer.AskedBodyThere, 'no body object yet');
  Chk.AreEqual(0, FServer.Handled, 'not handled yet');

  SendText(Client, 'hello');
  Chk.Contains(ReadAnswer(Client), 'got 5', 'handled when the body came');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

procedure TBodyBeginTests.NoBody_IsNotAsked;
begin
  var Client := DialAdopted;
  SendText(Client, 'GET /hello HTTP/1.1'#13#10'Host: test'#13#10#13#10);
  Chk.Contains(ReadAnswer(Client), 'hello', 'served');
  SendText(Client, 'POST /upload HTTP/1.1'#13#10'Host: test'#13#10'Content-Length: 0'#13#10#13#10);
  Chk.Contains(ReadAnswer(Client), 'got 0', 'an empty body is no body');
  Chk.AreEqual(0, FServer.Asked, 'not asked');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

{ The client sends all of its body before it reads. The answer is there at the end: the server went on reading (it did
  not reset the connection), and kept nothing of it. }
procedure TBodyBeginTests.Refused_BigBodyGetsTheAnswer;
const
  BodySize = 48 * MegaByte;
var
  Body: TBytes;
begin
  SetLength(Body, BodySize);
  FillChar(Body[0], BodySize, Ord('x'));

  for var Round := 1 to 3 do
  begin
    var Client := DialAdopted;
    SendText(Client, UploadHead('X-Request-Id: big'#13#10 + LengthLine(BodySize)));
    Chk.AreEqual(Int64(BodySize), SendAll(Client, Body, BodySize), 'the whole body was taken off the wire');
    var Answer := ReadAnswer(Client);
    Chk.Contains(Answer, 'HTTP/1.1 401', 'status');
    Chk.Contains(Answer, RefusedText, 'the text of the refusal');
    Chk.Contains(LowerCase(Answer), 'www-authenticate: bearer', 'a header set at the point');
    Chk.Contains(LowerCase(Answer), 'connection: close', 'the connection ends');
    Chk.IsTrue(ClosedWithin(Client, 3000), 'ended by the server');
    TSocketAPI.CloseSocket(Client);
    WaitConnections(0);
  end;

  Chk.AreEqual(3, FServer.Asked, 'asked');
  Chk.AreEqual(3, FServer.Failed, 'refused');
  Chk.IsFalse(FServer.FailedBodyThere, 'no body object for a refused request');
  Chk.AreEqual(0, FServer.Handled, 'no handler ran');
end;

{ eight at once, 32 MB each: the server's memory does not follow what is sent }
procedure TBodyBeginTests.Refused_ManyBigBodiesAreNotKept;
const
  BodySize = 32 * MegaByte;
  Count = 8;
var
  Body: TBytes;
  Clients: array[0..Count - 1] of TSocket;
  Senders: array[0..Count - 1] of TThread;
  Sent: array[0..Count - 1] of Int64;
  Answers: array[0..Count - 1] of string;
  Peak: Int64;

  function NewSender(ASlot: Integer; const AHead: TBytes): TThread;
  begin
    Result := TThread.CreateAnonymousThread(
      procedure
      begin
        if SendAll(Clients[ASlot], AHead, Length(AHead)) = Length(AHead) then
          Sent[ASlot] := SendAll(Clients[ASlot], Body, BodySize);
        Answers[ASlot] := ReadAnswer(Clients[ASlot]);
      end);
    Result.FreeOnTerminate := False;
  end;

begin
  SetLength(Body, BodySize);
  FillChar(Body[0], BodySize, Ord('x'));
  var Head := TEncoding.ASCII.GetBytes(UploadHead(LengthLine(BodySize)));

  for var I := 0 to Count - 1 do
  begin
    Clients[I] := DialAdopted;
    Sent[I] := 0;
    Senders[I] := NewSender(I, Head);
  end;

  var Before := CommittedBytes(Peak);
  for var I := 0 to Count - 1 do
    Senders[I].Start;
  for var I := 0 to Count - 1 do
  begin
    Senders[I].WaitFor;
    Senders[I].Free;
  end;
  CommittedBytes(Peak);

  for var I := 0 to Count - 1 do
  begin
    Chk.AreEqual(Int64(BodySize), Sent[I], Format('client %d: the whole body was taken off the wire', [I]));
    Chk.Contains(Answers[I], 'HTTP/1.1 401', Format('client %d: status', [I]));
    Chk.Contains(Answers[I], RefusedText, Format('client %d: the text of the refusal', [I]));
    TSocketAPI.CloseSocket(Clients[I]);
  end;

  { 256 MB were sent; kept, they would be 256 MB and more }
  Chk.IsTrue(Peak - Before < 48 * MegaByte,
    Format('the peak of committed memory rose by %d KB', [(Peak - Before) div 1024]));
  Chk.AreEqual(0, FServer.Handled, 'no handler ran');
  WaitConnections(0);
end;

procedure TBodyBeginTests.Refused_ChunkedBody;
const
  ChunkSize = 64 * 1024;
  Chunks = 256;
var
  Body: TBytes;
begin
  { 16 MB in chunks of 64 KB: "10000" CRLF data CRLF }
  var ChunkHead := TEncoding.ASCII.GetBytes(Format('%x'#13#10, [ChunkSize]));
  var ChunkLength := Length(ChunkHead) + ChunkSize + 2;
  SetLength(Body, Chunks * ChunkLength + 5);
  FillChar(Body[0], Length(Body), Ord('x'));
  for var I := 0 to Chunks - 1 do
  begin
    Move(ChunkHead[0], Body[I * ChunkLength], Length(ChunkHead));
    Body[(I + 1) * ChunkLength - 2] := 13;
    Body[(I + 1) * ChunkLength - 1] := 10;
  end;
  var Tail := TEncoding.ASCII.GetBytes('0'#13#10#13#10);
  Move(Tail[0], Body[Chunks * ChunkLength], 5);

  var Client := DialAdopted;
  SendText(Client, UploadHead('Transfer-Encoding: chunked'#13#10));
  Chk.AreEqual(Int64(Length(Body)), SendAll(Client, Body, Length(Body)), 'the whole body was taken off the wire');
  var Answer := ReadAnswer(Client);
  Chk.Contains(Answer, 'HTTP/1.1 401', 'status');
  Chk.Contains(Answer, RefusedText, 'the text of the refusal');
  Chk.AreEqual(Int64(-1), FServer.AskedLength, 'no length when chunked');
  Chk.AreEqual(0, FServer.Handled, 'no handler ran');
  Chk.IsTrue(ClosedWithin(Client, 3000), 'ended by the server');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

{ the client waits for 100 Continue and sends nothing: the refusal comes in its place }
procedure TBodyBeginTests.Refused_ExpectContinueGetsNo100;
begin
  var Client := DialAdopted;
  SendText(Client, UploadHead('Expect: 100-continue'#13#10 + LengthLine(32 * MegaByte)));
  var Answer := ReadAnswer(Client);
  Chk.Contains(Answer, 'HTTP/1.1 401', 'status');
  Chk.Contains(Answer, RefusedText, 'the text of the refusal');
  Chk.IsFalse(Pos('100 Continue', Answer) > 0, 'no 100 Continue');
  Chk.IsTrue(ClosedWithin(Client, 3000), 'ended by the server');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

procedure TBodyBeginTests.Accepted_ExpectContinueGets100;
var
  Bytes: TBytes;
begin
  var Client := DialAdopted;
  SendText(Client, UploadHead('Authorization: Bearer t'#13#10'Expect: 100-continue'#13#10 + LengthLine(5)));

  var Interim := '';
  SetLength(Bytes, 256);
  while (Pos(#13#10#13#10, Interim) = 0) and (TSocketAPI.Readable(Client, 5000) = 1) do
  begin
    var Count := TSocketAPI.Recv(Client, Bytes[0], Length(Bytes));
    if Count <= 0 then
      Break;
    Interim := Interim + TEncoding.ASCII.GetString(Bytes, 0, Count);
  end;
  Chk.AreEqual('HTTP/1.1 100 Continue'#13#10#13#10, Interim, 'the interim response');
  Chk.AreEqual(1, FServer.Asked, 'asked before it');

  SendText(Client, 'hello');
  var Answer := ReadAnswer(Client);
  Chk.Contains(Answer, 'HTTP/1.1 200', 'status');
  Chk.Contains(Answer, 'got 5', 'the body');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

procedure TBodyBeginTests.Refused_FailureSeesTheHeaders;
begin
  var Client := DialAdopted;
  SendText(Client, UploadHead('X-Request-Id: r-42'#13#10 + LengthLine(5)) + 'hello');
  Chk.Contains(ReadAnswer(Client), 'HTTP/1.1 401', 'status');
  Chk.AreEqual(1, FServer.Failed, 'DoParseFailed answered');
  Chk.AreEqual(401, FServer.FailedCode, 'its code');
  Chk.AreEqual('/upload', FServer.FailedPath, 'the path there');
  Chk.AreEqual('r-42', FServer.FailedRequestId, 'the header there');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

{ over the server's limit: asked (the limit could be raised there), refused when it was not, and the headers are there }
procedure TBodyBeginTests.TooLarge_FailureSeesTheHeaders;
begin
  FServer.MaxPostDataSize := 1000;
  var Client := DialAdopted;
  SendText(Client, UploadHead('Authorization: Bearer t'#13#10'X-Request-Id: r-43'#13#10 + LengthLine(5000)));
  Chk.Contains(ReadAnswer(Client), 'HTTP/1.1 413', 'status');
  Chk.AreEqual(1, FServer.Asked, 'asked');
  Chk.AreEqual(413, FServer.FailedCode, 'its code');
  Chk.AreEqual('r-43', FServer.FailedRequestId, 'the header there');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

procedure TBodyBeginTests.Raised_IsRefused;
begin
  var Client := DialAdopted;
  SendText(Client, 'POST /raise HTTP/1.1'#13#10'Host: test'#13#10'Content-Length: 5'#13#10#13#10'hello');
  var Answer := ReadAnswer(Client);
  Chk.Contains(Answer, 'HTTP/1.1 500', 'status');
  Chk.IsFalse(Pos('secret', Answer) > 0, 'the message of the exception is not shown');
  TSocketAPI.CloseSocket(Client);

  Client := DialAdopted;
  SendText(Client, 'POST /teapot HTTP/1.1'#13#10'Host: test'#13#10'Content-Length: 5'#13#10#13#10'hello');
  Answer := ReadAnswer(Client);
  Chk.Contains(Answer, 'HTTP/1.1 418', 'the status of the exception');
  Chk.Contains(Answer, 'short and stout', 'its text');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

{ whatever the Content-Type says, the bytes go into the stream as they came; the handler has it, at its start }
procedure TBodyBeginTests.Stream_TakesTheBodyAsItIs;
const
  Form = 'a=1&b=2';
  NoParts = 'not multipart';
begin
  var Client := DialAdopted;
  SendText(Client, StoreHead('Content-Type: application/x-www-form-urlencoded'#13#10'X-Into: memory'#13#10
    + LengthLine(Length(Form))) + Form);
  var Answer := ReadAnswer(Client);
  Chk.Contains(Answer, 'HTTP/1.1 200', 'status');
  Chk.Contains(Answer, 'stored 7 TNotedStream binary at=0 size=7', 'the stream, not a form');
  Chk.Contains(Answer, 'md5=' + Md5Of(TEncoding.ASCII.GetBytes(Form)), 'the bytes as they came');
  WaitFreed(1);

  SendText(Client, StoreHead('Content-Type: multipart/form-data; boundary=xyz'#13#10'X-Into: memory'#13#10
    + LengthLine(Length(NoParts))) + NoParts);
  Answer := ReadAnswer(Client);
  Chk.Contains(Answer, 'stored 13 TNotedStream binary at=0 size=13', 'not read as parts');
  WaitFreed(2);

  SendText(Client, StoreHead('Content-Type: application/json'#13#10'X-Into: memory'#13#10'Transfer-Encoding: chunked'#13#10)
    + '5'#13#10'{"a":'#13#10'2'#13#10'1}'#13#10'0'#13#10#13#10);
  Answer := ReadAnswer(Client);
  Chk.Contains(Answer, 'stored 7 TNotedStream binary at=0 size=7', 'chunked');
  Chk.Contains(Answer, 'md5=' + Md5Of(TEncoding.ASCII.GetBytes('{"a":1}')), 'the chunks joined');
  WaitFreed(3);

  { none given: as it ever was }
  SendText(Client, StoreHead('Content-Type: application/x-www-form-urlencoded'#13#10 + LengthLine(Length(Form))) + Form);
  Chk.Contains(ReadAnswer(Client), 'stored 7 THttpUrlParams urlencoded', 'a form again');
  Chk.AreEqual(3, StreamsMade, 'no stream for it');

  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

{ 64 MB into a file: the same bytes, the server's memory does not follow them, and the file goes with the request }
procedure TBodyBeginTests.Stream_BigFileIsNotKeptInMemory;
const
  BodySize = 64 * MegaByte;
var
  Body: TBytes;
  Peak: Int64;
begin
  SetLength(Body, BodySize);
  for var I := 0 to BodySize - 1 do
    Body[I] := Byte(I * 31 + (I shr 9));
  var Sum := Md5Of(Body);

  var Client := DialAdopted;
  var Before := CommittedBytes(Peak);
  SendText(Client, StoreHead('Content-Type: application/octet-stream'#13#10'X-Into: file'#13#10 + LengthLine(BodySize)));
  Chk.AreEqual(Int64(BodySize), SendAll(Client, Body, BodySize), 'the body went');
  var Answer := ReadAnswer(Client);
  CommittedBytes(Peak);

  Chk.Contains(Answer, 'HTTP/1.1 200', 'status');
  Chk.Contains(Answer, Format('stored %d TTempFile binary at=0 size=%d', [BodySize, BodySize]), 'all of it in the file');
  Chk.Contains(Answer, 'md5=' + Sum, 'the same bytes');
  Chk.IsTrue(Peak - Before < 24 * MegaByte,
    Format('the peak of committed memory rose by %d KB', [(Peak - Before) div 1024]));

  WaitFreed(1);
  Chk.IsFalse(FileExists(TempFileName), 'the file went with the request');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

procedure TBodyBeginTests.Stream_FreedWhenThePeerLeaves;
var
  Body: TBytes;
begin
  SetLength(Body, 300000);
  var Client := DialAdopted;
  SendText(Client, StoreHead('X-Into: file'#13#10 + LengthLine(1000000)));
  Chk.AreEqual(Int64(Length(Body)), SendAll(Client, Body, Length(Body)), 'a part of the body went');
  WaitAsked(1);
  Chk.IsTrue(FileExists(TempFileName), 'the file is there while the body comes');
  Chk.AreEqual(0, StreamsFreed, 'and its stream');

  TSocketAPI.CloseSocket(Client);
  WaitFreed(1);
  Chk.IsFalse(FileExists(TempFileName), 'the file went when the peer left');
  Chk.AreEqual(0, FServer.Handled, 'no handler ran');
  WaitConnections(0);
end;

{ the request's own time: the server's is off }
procedure TBodyBeginTests.Stream_FreedOnTimeout;
var
  Body: TBytes;
begin
  FServer.RequestReadTimeoutMs := 0;
  SetLength(Body, 300000);
  var Client := DialAdopted;
  SendText(Client, StoreHead('X-Into: file'#13#10'X-Timeout: 500'#13#10 + LengthLine(5000000)));
  Chk.AreEqual(Int64(Length(Body)), SendAll(Client, Body, Length(Body)), 'a part of the body went');
  WaitAsked(1);
  Chk.AreEqual(Int64(0), FServer.AskedTimeout, 'the server''s time is what the point is shown');

  FServer.Sweep;
  Chk.AreEqual(0, StreamsFreed, 'within its time');
  Sleep(700);
  FServer.Sweep;
  WaitFreed(1);
  Chk.IsFalse(FileExists(TempFileName), 'the file went when the time was over');
  Chk.IsTrue(ClosedWithin(Client, 3000), 'ended by the server');
  Chk.AreEqual(0, FServer.Handled, 'no handler ran');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

procedure TBodyBeginTests.Stream_FreedWhenRefused;
begin
  var Client := DialAdopted;
  SendText(Client, StoreHead('X-Into: memory'#13#10'X-Refuse: yes'#13#10 + LengthLine(5)) + 'hello');
  Chk.Contains(ReadAnswer(Client), 'HTTP/1.1 403', 'status');
  WaitFreed(1);
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

{ the stream raises in Write: answered with 500, nothing of the exception shown, the stream freed }
procedure TBodyBeginTests.Stream_WriteFailureIs500;
var
  Body: TBytes;
begin
  SetLength(Body, 2 * MegaByte);
  var Client := DialAdopted;
  SendText(Client, StoreHead('X-Into: failing'#13#10 + LengthLine(Length(Body))));
  Chk.AreEqual(Int64(Length(Body)), SendAll(Client, Body, Length(Body)), 'the whole body was taken off the wire');
  var Answer := ReadAnswer(Client);
  Chk.Contains(Answer, 'HTTP/1.1 500', 'status');
  Chk.IsFalse(Pos('secret', Answer) > 0, 'the message of the exception is not shown');
  Chk.AreEqual(500, FServer.FailedCode, 'through DoParseFailed');
  Chk.AreEqual(0, FServer.Handled, 'no handler ran');
  WaitFreed(1);
  Chk.IsTrue(ClosedWithin(Client, 3000), 'ended by the server');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);

  { the server works on }
  Client := DialAdopted;
  SendText(Client, StoreHead('X-Into: memory'#13#10 + LengthLine(5)) + 'hello');
  Chk.Contains(ReadAnswer(Client), 'stored 5 TNotedStream', 'the next request');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

{ Content-Encoding: gzip - what goes into the stream is the body decoded }
procedure TBodyBeginTests.Stream_GetsACompressedBodyDecoded;
var
  Plain: TBytes;
begin
  Chk.IsTrue(TCompress.Available(caGzip), 'gzip is there');
  SetLength(Plain, 200000);
  for var I := 0 to High(Plain) do
    Plain[I] := Byte(Ord('a') + (I div 7) mod 13);
  var Zipped := TCompress.CompressRaw(Plain, caGzip);
  Chk.IsTrue(Length(Zipped) < Length(Plain) div 2, 'compressed');

  var Client := DialAdopted;
  SendText(Client, StoreHead('Content-Encoding: gzip'#13#10'X-Into: memory'#13#10 + LengthLine(Length(Zipped))));
  Chk.AreEqual(Int64(Length(Zipped)), SendAll(Client, Zipped, Length(Zipped)), 'the body went');
  var Answer := ReadAnswer(Client);
  Chk.Contains(Answer, Format('stored %d TNotedStream binary at=0 size=%d', [Length(Plain), Length(Plain)]), 'the decoded size');
  Chk.Contains(Answer, 'md5=' + Md5Of(Plain), 'the decoded bytes');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

{ a longer time than the server's for one request; the next has the server's again }
procedure TBodyBeginTests.Timeout_LongerThanTheServers;
begin
  FServer.RequestReadTimeoutMs := 100;
  var Client := DialAdopted;
  SendText(Client, StoreHead('X-Timeout: 60000'#13#10 + LengthLine(10)) + 'hello');
  WaitAsked(1);
  Chk.AreEqual(Int64(100), FServer.AskedTimeout, 'the server''s time is what the point is shown');
  Sleep(250);
  FServer.Sweep;
  Chk.IsFalse(ClosedWithin(Client, 200), 'left: its own time is longer');
  SendText(Client, 'world');
  Chk.Contains(ReadAnswer(Client), 'stored 10', 'answered');

  SendText(Client, StoreHead(LengthLine(10)) + 'hello');
  WaitAsked(2);
  Sleep(250);
  FServer.Sweep;
  Chk.IsTrue(ClosedWithin(Client, 3000), 'the next request has the server''s time');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

{ a smaller limit than the server's: the Content-Length says enough, no body is waited for }
procedure TBodyBeginTests.Limit_ContentLengthIsRefusedAtOnce;
begin
  var Client := DialAdopted;
  SendText(Client, StoreHead('X-Max: 1000'#13#10'X-Into: memory'#13#10'X-Request-Id: r-51'#13#10 + LengthLine(5000)));
  var Answer := ReadAnswer(Client);
  Chk.Contains(Answer, 'HTTP/1.1 413', 'status');
  Chk.AreEqual(Int64(64 * MegaByte), FServer.AskedMax, 'the server''s limit is what the point is shown');
  Chk.AreEqual('r-51', FServer.FailedRequestId, 'through DoParseFailed');
  WaitFreed(1);
  TSocketAPI.CloseSocket(Client);

  { at the limit }
  Client := DialAdopted;
  SendText(Client, StoreHead('X-Max: 1000'#13#10 + LengthLine(1000)) + StringOfChar('x', 1000));
  Chk.Contains(ReadAnswer(Client), 'stored 1000', 'a body of the limit''s size');
  TSocketAPI.CloseSocket(Client);

  { with Expect: no 100 Continue before the refusal }
  Client := DialAdopted;
  SendText(Client, StoreHead('X-Max: 1000'#13#10'Expect: 100-continue'#13#10 + LengthLine(5000)));
  Answer := ReadAnswer(Client);
  Chk.Contains(Answer, 'HTTP/1.1 413', 'status');
  Chk.IsFalse(Pos('100 Continue', Answer) > 0, 'no 100 Continue');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

procedure TBodyBeginTests.Limit_ChunkedIsRefusedWhenOver;
begin
  var Chunk := '258'#13#10 + StringOfChar('x', 600) + #13#10;
  var Client := DialAdopted;
  SendText(Client, StoreHead('X-Max: 1000'#13#10'X-Into: memory'#13#10'Transfer-Encoding: chunked'#13#10)
    + Chunk + Chunk + Chunk + '0'#13#10#13#10);
  Chk.Contains(ReadAnswer(Client), 'HTTP/1.1 413', 'status');
  Chk.AreEqual(0, FServer.Handled, 'no handler ran');
  WaitFreed(1);
  TSocketAPI.CloseSocket(Client);

  { under it }
  Client := DialAdopted;
  SendText(Client, StoreHead('X-Max: 1000'#13#10'Transfer-Encoding: chunked'#13#10) + Chunk + '0'#13#10#13#10);
  Chk.Contains(ReadAnswer(Client), 'stored 600', 'a chunked body under the limit');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

{ a greater limit than the server's for one request; the next on the connection has the server's again }
procedure TBodyBeginTests.Limit_AboveTheServersAndBackAgain;
var
  Body: TBytes;
begin
  FServer.MaxPostDataSize := 1000;
  SetLength(Body, 50000);
  var Client := DialAdopted;
  SendText(Client, StoreHead('X-Max: 100000'#13#10 + LengthLine(Length(Body))));
  Chk.AreEqual(Int64(Length(Body)), SendAll(Client, Body, Length(Body)), 'the body went');
  Chk.Contains(ReadAnswer(Client), 'stored 50000', 'over the server''s limit, under its own');
  Chk.AreEqual(Int64(1000), FServer.AskedMax, 'the server''s limit is what the point is shown');

  SendText(Client, StoreHead('Transfer-Encoding: chunked'#13#10)
    + '258'#13#10 + StringOfChar('x', 600) + #13#10 + '258'#13#10 + StringOfChar('x', 600) + #13#10 + '0'#13#10#13#10);
  Chk.Contains(ReadAnswer(Client), 'HTTP/1.1 413', 'the next request has the server''s limit');
  TSocketAPI.CloseSocket(Client);

  Client := DialAdopted;
  SendText(Client, StoreHead('X-Max: 0'#13#10 + LengthLine(Length(Body))));
  Chk.AreEqual(Int64(Length(Body)), SendAll(Client, Body, Length(Body)), 'the body went');
  Chk.Contains(ReadAnswer(Client), 'stored 50000', 'no limit at all');
  TSocketAPI.CloseSocket(Client);
  WaitConnections(0);
end;

{ what is read and thrown away after a refusal has its limit: over it the connection is closed }
procedure TBodyBeginTests.Refused_ReadsNoMoreThanTheLimit;
const
  BodySize = 48 * MegaByte;
var
  Body: TBytes;
begin
  FServer.ResponseLingerMaxBytes := MegaByte;
  SetLength(Body, BodySize);
  var Client := DialAdopted;
  SendText(Client, UploadHead(LengthLine(BodySize)));
  var Sent := SendAll(Client, Body, BodySize);
  Chk.IsTrue(Sent < BodySize, Format('the sending was cut off: %d bytes went', [Sent]));
  WaitConnections(0);
  TSocketAPI.CloseSocket(Client);
end;

initialization
  RegisterTest(TBodyBeginTests);

end.
