unit BodyBeginTests;

{ THttpServer.OnJudge against raw sockets: the server is asked before it receives a body, and what it refuses there is
  answered at once - the body is not kept, and the answer reaches a client that is still sending. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,
  fpcunit,
  testregistry,
  Net.Http.Exchange,
  Net.Http.Server,
  ConfRawSocket,
  TestChk;
{$ENDREGION}

type
  TBodyBeginTests = class(TTestCase)
  strict private
    FServer: THttpServer;
    FLock: TCriticalSection;
    FAsked: Integer;
    { what the point was shown last }
    FSeen: THttpRequest;
    FSeenLimit: Int64;
    FSeenBody: Boolean;
    FRefusals: Integer;
    FRefused: THttpRefusal;
    FRefusedRequest: THttpRequest;
    FHandled: Integer;
    { an upload kept on disk: where it is while its handler runs }
    FTempFile: string;
    { refuses a body sent to /upload without an Authorization header }
    procedure Judge(AContext: THttpContext; var AJudgement: THttpJudgement);
    procedure NoteRefusal(AContext: THttpContext; const ARefusal: THttpRefusal);
    procedure NewServer;
    procedure Start;
    function Dial: TRawConnection;
    { the whole answer as text }
    function Answer(AClient: TRawConnection): string;
    procedure WaitConnections(ACount: Integer);
    procedure WaitAsked(ACount: Integer);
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
    procedure Refused_EventSeesTheHeaders;
    procedure TooLarge_EventSeesTheHeaders;
    procedure Raised_IsRefused;
    procedure File_IsNotKeptInMemory;
    procedure File_GoesWhenThePeerLeaves;
    procedure Quiet_BodyIsCut;
    procedure Compressed_BodyIsGivenAsItCame;
    procedure Limit_ContentLengthIsRefusedAtOnce;
    procedure Limit_ChunkedIsRefusedWhenOver;
    procedure Limit_AboveTheOthersAndBackAgain;
    procedure Limit_OfARouteHoldsWithOnRequest;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.IOUtils,
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  Winapi.PsAPI,
  {$ENDIF}
  System.Hash,
  System.Compress;
{$ENDREGION}

const
  MegaByte = 1024 * 1024;
  RefusedText = 'a token is needed';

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

{$IFDEF LINUX}
function CommittedBytes(out APeak: Int64): Int64;
begin
  { in KB: "VmRSS:     1234 kB", what is in memory, and the most there was }
  Result := 0;
  APeak := 0;
  for var Line in TFile.ReadAllLines('/proc/self/status') do
    if Line.StartsWith('VmRSS:') then
      Result := StrToInt64(Line.Split([' ', #9], TStringSplitOptions.ExcludeEmpty)[1]) * 1024
    else if Line.StartsWith('VmHWM:') then
      APeak := StrToInt64(Line.Split([' ', #9], TStringSplitOptions.ExcludeEmpty)[1]) * 1024;
end;
{$ELSE}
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
{$ENDIF}

{ TBodyBeginTests }

procedure TBodyBeginTests.Judge(AContext: THttpContext; var AJudgement: THttpJudgement);
begin
  var Request := AContext.Request;
  FLock.Enter;
  try
    Inc(FAsked);
    FSeen := Request;
    FSeenLimit := AJudgement.MaxBodyBytes;
    FSeenBody := (Request.Body <> nil) or (Request.Parts <> nil);
  finally
    FLock.Leave;
  end;

  if Request.Path = '/raise' then
    raise Exception.Create('a secret of the server');

  if Request.Path = '/teapot' then
    raise EHttpStatus.Create('short and stout', 418);

  if Request.Path = '/store' then
  begin
    if Request.Header('X-Max') <> '' then
      AJudgement.MaxBodyBytes := StrToInt64(Request.Header('X-Max'));
    Exit;
  end;

  if Request.Header('Authorization') = '' then
  begin
    AContext.Reply.Headers['WWW-Authenticate'] := 'Bearer';
    AJudgement.Refuse(401, RefusedText);
  end;
end;

procedure TBodyBeginTests.NoteRefusal(AContext: THttpContext; const ARefusal: THttpRefusal);
begin
  FLock.Enter;
  try
    Inc(FRefusals);
    FRefused := ARefusal;
    FRefusedRequest := AContext.Request;
  finally
    FLock.Leave;
  end;
end;

procedure TBodyBeginTests.NewServer;
begin
  FreeAndNil(FServer);
  FServer := THttpServer.Create;
  FServer.OnJudge := Judge;
  FServer.OnRefused := NoteRefusal;

  FServer.Router.Post('/upload',
    procedure(AContext: THttpContext)
    begin
      AtomicIncrement(FHandled);
      AContext.Reply.Text(Format('got %d', [AContext.Request.BodySize]));
    end);

  FServer.Router.Post('/store',
    procedure(AContext: THttpContext)
    const
      Kinds: array[THttpBodyKind] of string = ('none', 'bytes', 'form', 'parts');
    begin
      AtomicIncrement(FHandled);
      var Request := AContext.Request;
      var Shown := Format('stored %d %s', [Request.BodySize, Kinds[Request.BodyKind]]);
      if Request.Parts = nil then
        Shown := Shown + ' md5=' + Md5Of(Request.Body)
      else
      begin
        FTempFile := Request.Parts[0].TempFile;
        if FTempFile <> '' then
          Shown := Shown + ' file=' + BoolToStr(TFile.Exists(FTempFile), True) + ' md5=' +
            THashMD5.GetHashStringFromFile(FTempFile);
      end;
      AContext.Reply.Text(Shown);
    end);

  FServer.Router.Get('/hello',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Text('hello');
    end);
end;

procedure TBodyBeginTests.Start;
begin
  Chk.IsTrue(FServer.Start('127.0.0.1', 0).Ok, 'the server listens');
end;

procedure TBodyBeginTests.SetUp;
begin
  FLock := TCriticalSection.Create;
  FAsked := 0;
  FRefusals := 0;
  FHandled := 0;
  FTempFile := '';
  FSeen := Default(THttpRequest);
  FRefusedRequest := Default(THttpRequest);
  NewServer;
end;

procedure TBodyBeginTests.TearDown;
begin
  FreeAndNil(FServer);
  FreeAndNil(FLock);
end;

function TBodyBeginTests.Dial: TRawConnection;
begin
  Result := TRawConnection.Dial(FServer.Port);
end;

function TBodyBeginTests.Answer(AClient: TRawConnection): string;
begin
  var Response := ReadRawResponse(AClient, False, 10000);
  Result := Response.StatusLine + #13#10 + Response.HeaderText + #13#10#13#10 + Response.BodyText;
end;

procedure TBodyBeginTests.WaitConnections(ACount: Integer);
begin
  for var I := 1 to 500 do
  begin
    if FServer.ConnectionCount = ACount then
      Exit;
    Sleep(10);
  end;
  Chk.AreEqual(ACount, FServer.ConnectionCount, 'connections of the server');
end;

procedure TBodyBeginTests.WaitAsked(ACount: Integer);
begin
  for var I := 1 to 500 do
  begin
    if FAsked >= ACount then
      Break;
    Sleep(10);
  end;
  Chk.AreEqual(ACount, FAsked, 'asked');
end;

{ a body that is let in arrives whole, and the connection goes on }
procedure TBodyBeginTests.Accepted_IsAsBefore;
var
  Body: TBytes;
begin
  Start;
  SetLength(Body, 300000);
  var Client := Dial;
  for var I := 1 to 2 do
  begin
    Client.SendText(UploadHead('Authorization: Bearer t'#13#10 + LengthLine(Length(Body))));
    Chk.AreEqual(Length(Body), Client.SendBytes(Body), 'the body went');
    var Text := Answer(Client);
    Chk.Contains(Text, 'HTTP/1.1 200', 'status');
    Chk.Contains(Text, 'got 300000', 'the handler had the body');
  end;
  Chk.AreEqual(2, FAsked, 'asked once for a request');
  Chk.AreEqual(2, FHandled, 'both handled');
  Chk.AreEqual(0, FRefusals, 'none refused');

  Client.SendText(UploadHead('Authorization: Bearer t'#13#10'Transfer-Encoding: chunked'#13#10)
    + '5'#13#10'hello'#13#10'6'#13#10' world'#13#10'0'#13#10#13#10);
  Chk.Contains(Answer(Client), 'got 11', 'a chunked body');
  Chk.AreEqual(3, FAsked, 'asked for the chunked one');
  Chk.AreEqual(Int64(-1), FSeen.ContentLength, 'no length when chunked');

  Client.Free;
  WaitConnections(0);
end;

procedure TBodyBeginTests.Asked_SeesTheRequest;
begin
  Start;
  var Client := Dial;
  Client.SendText(UploadHead('Authorization: Bearer t'#13#10'X-Request-Id: r-17'#13#10 + LengthLine(5)));
  { the body is not sent yet: what is seen is seen before it }
  WaitAsked(1);
  Chk.AreEqual('POST', FSeen.Method, 'method');
  Chk.AreEqual('/upload', FSeen.Path, 'path');
  Chk.AreEqual('big', FSeen.Query['kind'], 'query');
  Chk.AreEqual('r-17', FSeen.Header('X-Request-Id'), 'a header');
  Chk.AreEqual(Int64(5), FSeen.ContentLength, 'Content-Length');
  Chk.AreEqual('127.0.0.1', FSeen.Peer.HostText, 'who asks');
  Chk.IsFalse(FSeenBody, 'no body yet');
  Chk.AreEqual(0, FHandled, 'not handled yet');

  Client.SendText('hello');
  Chk.Contains(Answer(Client), 'got 5', 'handled when the body came');
  Client.Free;
  WaitConnections(0);
end;

procedure TBodyBeginTests.NoBody_IsNotAsked;
begin
  Start;
  var Client := Dial;
  Client.SendText('GET /hello HTTP/1.1'#13#10'Host: test'#13#10#13#10);
  Chk.Contains(Answer(Client), 'hello', 'served');
  Client.SendText('POST /upload HTTP/1.1'#13#10'Host: test'#13#10'Content-Length: 0'#13#10#13#10);
  Chk.Contains(Answer(Client), 'got 0', 'an empty body is no body');
  Chk.AreEqual(0, FAsked, 'not asked');
  Client.Free;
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
  Start;
  SetLength(Body, BodySize);
  FillChar(Body[0], BodySize, Ord('x'));

  { where a body ends is known, so its connection takes the next request }
  var Client := Dial;
  for var Round := 1 to 3 do
  begin
    Client.SendText(UploadHead('X-Request-Id: big'#13#10 + LengthLine(BodySize)));
    Chk.AreEqual(BodySize, Client.SendBytes(Body), 'the whole body was taken off the wire');
    var Text := Answer(Client);
    Chk.Contains(Text, 'HTTP/1.1 401', 'status');
    Chk.Contains(Text, RefusedText, 'the text of the refusal');
    Chk.Contains(LowerCase(Text), 'www-authenticate: bearer', 'a header set at the point');
    Chk.Contains(LowerCase(Text), 'connection: keep-alive', 'the connection stays');
  end;
  Client.SendText('GET /hello HTTP/1.1'#13#10'Host: test'#13#10#13#10);
  Chk.Contains(Answer(Client), 'hello', 'a request after them');
  Client.Free;
  WaitConnections(0);

  Chk.AreEqual(3, FAsked, 'asked');
  Chk.AreEqual(3, FRefusals, 'refused');
  Chk.IsTrue(FRefusedRequest.Body = nil, 'nothing of the body');
  Chk.AreEqual(0, FHandled, 'no handler ran');
end;

{ eight at once, 32 MB each: the server's memory does not follow what is sent }
procedure TBodyBeginTests.Refused_ManyBigBodiesAreNotKept;
const
  BodySize = 32 * MegaByte;
  Count = 8;
var
  Body: TBytes;
  Clients: array[0..Count - 1] of TRawConnection;
  Senders: array[0..Count - 1] of TThread;
  Sent: array[0..Count - 1] of Integer;
  Answers: array[0..Count - 1] of string;
  Peak: Int64;

  function NewSender(ASlot: Integer; const AHead: string): TThread;
  begin
    Result := TThread.CreateAnonymousThread(
      procedure
      begin
        Clients[ASlot].SendText(AHead);
        Sent[ASlot] := Clients[ASlot].SendBytes(Body);
        Answers[ASlot] := Answer(Clients[ASlot]);
      end);
    Result.FreeOnTerminate := False;
  end;

begin
  Start;
  SetLength(Body, BodySize);
  FillChar(Body[0], BodySize, Ord('x'));

  for var I := 0 to Count - 1 do
  begin
    Clients[I] := Dial;
    Sent[I] := 0;
    Senders[I] := NewSender(I, UploadHead(LengthLine(BodySize)));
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
    Chk.AreEqual(BodySize, Sent[I], Format('client %d: the whole body was taken off the wire', [I]));
    Chk.Contains(Answers[I], 'HTTP/1.1 401', Format('client %d: status', [I]));
    Chk.Contains(Answers[I], RefusedText, Format('client %d: the text of the refusal', [I]));
    Clients[I].Free;
  end;

  { 256 MB were sent; kept, they would be 256 MB and more }
  Chk.IsTrue(Peak - Before < 48 * MegaByte,
    Format('the peak of committed memory rose by %d KB', [(Peak - Before) div 1024]));
  Chk.AreEqual(Count, FRefusals, 'each was refused');
  Chk.AreEqual(0, FHandled, 'no handler ran');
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
  Start;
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

  var Client := Dial;
  Client.SendText(UploadHead('Transfer-Encoding: chunked'#13#10));
  Chk.AreEqual(Length(Body), Client.SendBytes(Body), 'the whole body was taken off the wire');
  var Text := Answer(Client);
  Chk.Contains(Text, 'HTTP/1.1 401', 'status');
  Chk.Contains(Text, RefusedText, 'the text of the refusal');
  Chk.AreEqual(Int64(-1), FSeen.ContentLength, 'no length when chunked');
  Chk.AreEqual(0, FHandled, 'no handler ran');
  Client.SendText('GET /hello HTTP/1.1'#13#10'Host: test'#13#10#13#10);
  Chk.Contains(Answer(Client), 'hello', 'a request after it');
  Client.Free;
  WaitConnections(0);
end;

{ the client waits for 100 Continue and sends nothing: the refusal comes in its place }
procedure TBodyBeginTests.Refused_ExpectContinueGetsNo100;
begin
  Start;
  var Client := Dial;
  Client.SendText(UploadHead('Expect: 100-continue'#13#10 + LengthLine(32 * MegaByte)));
  var Text := Answer(Client);
  Chk.Contains(Text, 'HTTP/1.1 401', 'status, and no 100 Continue before it');
  Chk.Contains(Text, RefusedText, 'the text of the refusal');
  Chk.IsTrue(Client.ClosedWithin(3000), 'ended by the server');
  Client.Free;
  WaitConnections(0);
end;

procedure TBodyBeginTests.Accepted_ExpectContinueGets100;
begin
  Start;
  var Client := Dial;
  Client.SendText(UploadHead('Authorization: Bearer t'#13#10'Expect: 100-continue'#13#10 + LengthLine(5)));
  Chk.AreEqual('HTTP/1.1 100 Continue'#13#10#13#10, Client.ReadUntil(#13#10#13#10), 'the interim response');
  Chk.AreEqual(1, FAsked, 'asked before it');

  Client.SendText('hello');
  var Text := Answer(Client);
  Chk.Contains(Text, 'HTTP/1.1 200', 'status');
  Chk.Contains(Text, 'got 5', 'the body');
  Client.Free;
  WaitConnections(0);
end;

procedure TBodyBeginTests.Refused_EventSeesTheHeaders;
begin
  Start;
  var Client := Dial;
  Client.SendText(UploadHead('X-Request-Id: r-42'#13#10 + LengthLine(5)) + 'hello');
  Chk.Contains(Answer(Client), 'HTTP/1.1 401', 'status');
  Chk.AreEqual(1, FRefusals, 'told');
  Chk.AreEqual(401, FRefused.Status, 'its code');
  Chk.IsTrue(FRefused.ByApp, 'the program refused it');
  Chk.AreEqual('/upload', FRefusedRequest.Path, 'the path there');
  Chk.AreEqual('r-42', FRefusedRequest.Header('X-Request-Id'), 'the header there');
  Client.Free;
  WaitConnections(0);
end;

{ over the server's limit: the program is asked, because it may raise the limit; it does not, and the headers are there }
procedure TBodyBeginTests.TooLarge_EventSeesTheHeaders;
begin
  FServer.Options.MaxBodyBytes := 1000;
  Start;
  var Client := Dial;
  Client.SendText(UploadHead('Authorization: Bearer t'#13#10'X-Request-Id: r-43'#13#10 + LengthLine(5000)));
  Chk.Contains(Answer(Client), 'HTTP/1.1 413', 'status');
  Chk.AreEqual(1, FAsked, 'asked');
  Chk.AreEqual(413, FRefused.Status, 'its code');
  Chk.IsFalse(FRefused.ByApp, 'the server''s own refusal');
  Chk.AreEqual('r-43', FRefusedRequest.Header('X-Request-Id'), 'the header there');
  Client.Free;
  WaitConnections(0);
end;

procedure TBodyBeginTests.Raised_IsRefused;
begin
  Start;
  var Client := Dial;
  Client.SendText('POST /raise HTTP/1.1'#13#10'Host: test'#13#10'Content-Length: 5'#13#10#13#10'hello');
  var Text := Answer(Client);
  Chk.Contains(Text, 'HTTP/1.1 500', 'status');
  Chk.IsFalse(Pos('secret', Text) > 0, 'the message of the exception is not shown');
  Client.Free;

  Client := Dial;
  Client.SendText('POST /teapot HTTP/1.1'#13#10'Host: test'#13#10'Content-Length: 5'#13#10#13#10'hello');
  Text := Answer(Client);
  Chk.Contains(Text, 'HTTP/1.1 418', 'the status of the exception');
  Chk.Contains(Text, 'short and stout', 'its text');
  Client.Free;
  WaitConnections(0);
end;

{ 48 MB in a part of a form: into a file, the same bytes, and the file goes with the request }
procedure TBodyBeginTests.File_IsNotKeptInMemory;
const
  BodySize = 48 * MegaByte;
var
  Body: TBytes;
  Peak: Int64;
begin
  Start;
  SetLength(Body, BodySize);
  for var I := 0 to BodySize - 1 do
    Body[I] := Byte(I * 31 + (I shr 9));
  var Sum := Md5Of(Body);
  var PartHead := '--xyz'#13#10'Content-Disposition: form-data; name="f"; filename="big.bin"'#13#10#13#10;
  var PartTail := #13#10'--xyz--'#13#10;

  var Client := Dial;
  var Before := CommittedBytes(Peak);
  Client.SendText(StoreHead('Content-Type: multipart/form-data; boundary=xyz'#13#10
    + LengthLine(Length(PartHead) + BodySize + Length(PartTail))) + PartHead);
  Chk.AreEqual(BodySize, Client.SendBytes(Body), 'the body went');
  Client.SendText(PartTail);
  var Text := Answer(Client);
  CommittedBytes(Peak);

  Chk.Contains(Text, 'HTTP/1.1 200', 'status');
  Chk.Contains(Text, Format('stored %d parts file=True md5=%s', [BodySize, Sum]), 'the same bytes, in the file');
  Chk.IsTrue(Peak - Before < 24 * MegaByte,
    Format('the peak of committed memory rose by %d KB', [(Peak - Before) div 1024]));

  Client.Free;
  WaitConnections(0);
  Chk.IsFalse(TFile.Exists(FTempFile), 'the file went with the request');
end;

procedure TBodyBeginTests.File_GoesWhenThePeerLeaves;
var
  Body: TBytes;
begin
  var Folder := ExtractFilePath(ParamStr(0)) + 'bodybegin-uploads';
  if TDirectory.Exists(Folder) then
    TDirectory.Delete(Folder, True);
  TDirectory.CreateDirectory(Folder);
  FServer.Options.UploadFolder := Folder;
  FServer.Options.UploadMemoryBytes := 1000;
  Start;

  SetLength(Body, 300000);
  var Client := Dial;
  Client.SendText(StoreHead('Content-Type: multipart/form-data; boundary=xyz'#13#10 + LengthLine(1000000))
    + '--xyz'#13#10'Content-Disposition: form-data; name="f"; filename="big.bin"'#13#10#13#10);
  Chk.AreEqual(Length(Body), Client.SendBytes(Body), 'a part of the body went');
  WaitAsked(1);
  var Seen := False;
  for var I := 1 to 300 do
  begin
    Seen := TDirectory.GetFiles(Folder) <> nil;
    if Seen then
      Break;
    Sleep(10);
  end;
  Chk.IsTrue(Seen, 'the file is there while the body comes');

  Client.Free;
  WaitConnections(0);
  for var I := 1 to 300 do
  begin
    Seen := TDirectory.GetFiles(Folder) <> nil;
    if not Seen then
      Break;
    Sleep(10);
  end;
  Chk.IsFalse(Seen, 'the file went when the peer left');
  Chk.AreEqual(0, FHandled, 'no handler ran');
  TDirectory.Delete(Folder, True);
end;

procedure TBodyBeginTests.Quiet_BodyIsCut;
begin
  FServer.Options.BodyMs := 400;
  Start;
  var Client := Dial;
  Client.SendText(StoreHead(LengthLine(15)) + 'hello');
  { each piece begins the time anew }
  Sleep(200);
  Client.SendText('world');
  Sleep(300);
  Client.SendText('again');
  Chk.Contains(Answer(Client), 'stored 15', 'slow, but never quiet for the whole time');

  Client.SendText(StoreHead(LengthLine(10)) + 'hello');
  Chk.IsTrue(Client.ClosedWithin(5000), 'ended by the server');
  Chk.AreEqual(1, FHandled, 'no handler for it');
  Client.Free;
  WaitConnections(0);
end;

{ a compressed request is not decoded: the handler sees what it is and has the bytes that came }
procedure TBodyBeginTests.Compressed_BodyIsGivenAsItCame;
var
  Plain: TBytes;
begin
  Start;
  Chk.IsTrue(TCompress.Available(caGzip), 'gzip is there');
  SetLength(Plain, 200000);
  for var I := 0 to High(Plain) do
    Plain[I] := Byte(Ord('a') + (I div 7) mod 13);
  var Zipped := TCompress.CompressRaw(Plain, caGzip);
  Chk.IsTrue(Length(Zipped) < Length(Plain) div 2, 'compressed');

  var Client := Dial;
  Client.SendText(StoreHead('Content-Encoding: gzip'#13#10 + LengthLine(Length(Zipped))));
  Chk.AreEqual(Length(Zipped), Client.SendBytes(Zipped), 'the body went');
  WaitAsked(1);
  Chk.AreEqual('gzip', FSeen.Header('Content-Encoding'), 'what it is');
  Chk.Contains(Answer(Client), Format('stored %d bytes md5=%s', [Length(Zipped), Md5Of(Zipped)]), 'the bytes that came');
  Client.Free;
  WaitConnections(0);
end;

{ a smaller limit than the server's: the Content-Length says enough, no body is waited for }
procedure TBodyBeginTests.Limit_ContentLengthIsRefusedAtOnce;
begin
  Start;
  var Client := Dial;
  Client.SendText(StoreHead('X-Max: 1000'#13#10'X-Request-Id: r-51'#13#10 + LengthLine(5000)));
  Chk.Contains(Answer(Client), 'HTTP/1.1 413', 'status');
  Chk.AreEqual(FServer.Options.MaxBodyBytes, FSeenLimit, 'the server''s limit is what the point is shown');
  Chk.AreEqual('r-51', FRefusedRequest.Header('X-Request-Id'), 'told');
  Client.Free;

  { at the limit }
  Client := Dial;
  Client.SendText(StoreHead('X-Max: 1000'#13#10 + LengthLine(1000)) + StringOfChar('x', 1000));
  Chk.Contains(Answer(Client), 'stored 1000', 'a body of the limit''s size');
  Client.Free;

  { with Expect: no 100 Continue before the refusal }
  Client := Dial;
  Client.SendText(StoreHead('X-Max: 1000'#13#10'Expect: 100-continue'#13#10 + LengthLine(5000)));
  Chk.Contains(Answer(Client), 'HTTP/1.1 413', 'status');
  Client.Free;
  WaitConnections(0);
end;

procedure TBodyBeginTests.Limit_ChunkedIsRefusedWhenOver;
begin
  Start;
  var Chunk := '258'#13#10 + StringOfChar('x', 600) + #13#10;
  var Client := Dial;
  Client.SendText(StoreHead('X-Max: 1000'#13#10'Transfer-Encoding: chunked'#13#10)
    + Chunk + Chunk + Chunk + '0'#13#10#13#10);
  Chk.Contains(Answer(Client), 'HTTP/1.1 413', 'status');
  Chk.AreEqual(0, FHandled, 'no handler ran');
  Client.Free;

  { under it }
  Client := Dial;
  Client.SendText(StoreHead('X-Max: 1000'#13#10'Transfer-Encoding: chunked'#13#10) + Chunk + '0'#13#10#13#10);
  Chk.Contains(Answer(Client), 'stored 600', 'a chunked body under the limit');
  Client.Free;
  WaitConnections(0);
end;

{ a greater limit than the server's for one route: the next request on the connection has the server's again }
procedure TBodyBeginTests.Limit_AboveTheOthersAndBackAgain;
var
  Body: TBytes;
begin
  FServer.Options.MaxBodyBytes := 1000;
  FServer.Router.Post('/large',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Text(Format('large %d', [AContext.Request.BodySize]));
    end).MaxBodyBytes := 100000;
  Start;
  SetLength(Body, 50000);
  var Client := Dial;
  Client.SendText('POST /large HTTP/1.1'#13#10'Host: test'#13#10'Authorization: t'#13#10 + LengthLine(Length(Body)) + #13#10);
  Chk.AreEqual(Length(Body), Client.SendBytes(Body), 'the body went');
  Chk.Contains(Answer(Client), 'large 50000', 'over the server''s limit, under its own');
  Chk.AreEqual(Int64(100000), FSeenLimit, 'the route''s limit is what the point is shown');

  Client.SendText(StoreHead(LengthLine(2000)));
  Chk.Contains(Answer(Client), 'HTTP/1.1 413', 'the next request has the server''s limit');
  Client.Free;
  WaitConnections(0);

  { none for all, one by one at the point }
  NewServer;
  FServer.Options.MaxBodyBytes := 0;
  Start;
  Client := Dial;
  Client.SendText(StoreHead(LengthLine(Length(Body))));
  Chk.AreEqual(Length(Body), Client.SendBytes(Body), 'the body went');
  Chk.Contains(Answer(Client), 'stored 50000', 'no limit at all');
  Client.SendText(StoreHead('X-Max: 1000'#13#10 + LengthLine(2000)));
  Chk.Contains(Answer(Client), 'HTTP/1.1 413', 'the point''s limit');
  Client.Free;
  WaitConnections(0);
end;

{ a program that takes every request itself and hands it to the router: the limits of the routes hold }
procedure TBodyBeginTests.Limit_OfARouteHoldsWithOnRequest;
begin
  FServer.Options.MaxBodyBytes := 10000;
  FServer.Router.Post('/small',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Text(Format('small %d', [AContext.Request.BodySize]));
    end).MaxBodyBytes := 1000;
  FServer.OnRequest := procedure(AContext: THttpContext)
    begin
      FServer.Router.Handle(AContext);
    end;
  Start;
  var Head := 'POST /small HTTP/1.1'#13#10'Host: test'#13#10'Authorization: t'#13#10;
  var Client := Dial;
  Client.SendText(Head + LengthLine(5000) + #13#10);
  Chk.Contains(Answer(Client), 'HTTP/1.1 413', 'over the route''s limit, no body sent');
  Client.Free;

  Client := Dial;
  Client.SendText(Head + LengthLine(1000) + #13#10 + StringOfChar('x', 1000));
  Chk.Contains(Answer(Client), 'small 1000', 'a body of the route''s limit');
  Client.SendText(StoreHead(LengthLine(5000)) + StringOfChar('x', 5000));
  Chk.Contains(Answer(Client), 'stored 5000', 'another route has the server''s limit');
  Client.Free;
  WaitConnections(0);
end;

initialization
  RegisterTest(TBodyBeginTests);

end.
