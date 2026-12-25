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
  protected
    procedure DoOnBodyBegin(const AConnection: IHttpConnection; var ADecision: THttpBodyDecision); override;
    procedure DoParseFailed(const AConnection: IHttpConnection; const AStatusCode: Integer;
      const AError: string); override;
  public
    procedure NoteHandled(ABytes: Int64);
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
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  Winapi.Windows,
  Winapi.PsAPI,
  Net.Winsock2;
{$ENDREGION}

const
  MegaByte = 1024 * 1024;
  RefusedText = 'a token is needed';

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

{ refused by the parser before the point: not asked, and the headers are there all the same }
procedure TBodyBeginTests.TooLarge_FailureSeesTheHeaders;
begin
  FServer.MaxPostDataSize := 1000;
  var Client := DialAdopted;
  SendText(Client, UploadHead('Authorization: Bearer t'#13#10'X-Request-Id: r-43'#13#10 + LengthLine(5000)));
  Chk.Contains(ReadAnswer(Client), 'HTTP/1.1 413', 'status');
  Chk.AreEqual(0, FServer.Asked, 'not asked');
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

initialization
  RegisterTest(TBodyBeginTests);

end.
