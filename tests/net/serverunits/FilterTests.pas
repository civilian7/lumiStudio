unit FilterTests;

{ Net.HttpFilters: what runs before the routes. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  testregistry,
  ServerCase;
{$ENDREGION}

type
  TFilterTests = class(TServerCase)
  strict private
    procedure Serve;
  published
    procedure Cors_AllOrigins;
    procedure Cors_AListOfOrigins;
    procedure Cors_CredentialsNeedAList;
    procedure SecurityHeaders_NoCache;
    procedure Hsts_OnlyOverTls;
    procedure RateLimit_RefusesAndSaysWhen;
    procedure RequestID_AndResponseTime;
    procedure ETag_AnswersNotModified;
    procedure Precompressed_IsPreferred;
    { the decoder given in the notes for moving to this server }
    procedure CompressedRequest_IsDecodedByTheHandler;
    procedure Codecs_ThereAndBack;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  Net.Types,
  Net.Http.Coding,
  Net.Http.Exchange,
  Net.Http.Files,
  ConfRawSocket,
  Net.HttpCompress,
  Net.HttpFilters,
  TestChk;
{$ENDREGION}

function DecodedBody(const ARequest: THttpRequest; AMostBytes: Int64): TBytes;
var
  Data: PByte;
  Count: Integer;
begin
  var Coding := ARequest.Header('Content-Encoding');
  if (Coding = '') or (ARequest.Body = nil) then
    Exit(ARequest.Body);
  if not TContentDecoder.Supports(Coding) then
    raise EHttpStatus.Create('Unsupported Content-Encoding', 415);

  Result := nil;
  var Decoder := TContentDecoder.Create(Coding, AMostBytes);
  try
    Decoder.Put(@ARequest.Body[0], Length(ARequest.Body));
    while Decoder.Next(Data, Count) do
    begin
      var Used := Length(Result);
      SetLength(Result, Used + Count);
      Move(Data^, Result[Used], Count);
    end;
    if Decoder.Failed or not Decoder.Finish then
      raise EHttpStatus.Create('Bad or too large compressed body', if Decoder.Error.Kind = nfTooLarge then 413 else 400);
  finally
    Decoder.Free;
  end;
end;

procedure TFilterTests.Serve;
begin
  FServer.Router.Get('/page',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Text('page ' + AContext.Items[RequestIdItem].ToString);
    end);
  Start;
end;

procedure TFilterTests.Cors_AllOrigins;
begin
  FServer.Router.Use(THttpFilters.Cors);
  Serve;

  var Reply := Ask('GET', '/page', 'Origin: https://a.example'#13#10);
  Chk.AreEqual(200, Reply.StatusCode, 'the page');
  Chk.AreEqual('*', Reply.Header('Access-Control-Allow-Origin'), 'anybody');

  Reply := Ask('OPTIONS', '/page', 'Origin: https://a.example'#13#10'Access-Control-Request-Method: PUT'#13#10
    + 'Access-Control-Request-Headers: X-One'#13#10);
  Chk.AreEqual(204, Reply.StatusCode, 'the question before is answered here');
  Chk.Contains(Reply.Header('Access-Control-Allow-Methods'), 'PUT', 'the methods');
  Chk.AreEqual('X-One', Reply.Header('Access-Control-Allow-Headers'), 'the headers asked for');
end;

procedure TFilterTests.Cors_AListOfOrigins;
begin
  var Rules := TCorsRules.Default;
  Rules.Origins := ['https://a.example'];
  Rules.AllowCredentials := True;
  FServer.Router.Use(THttpFilters.Cors(Rules));
  Serve;

  var Reply := Ask('GET', '/page', 'Origin: https://a.example'#13#10);
  Chk.AreEqual('https://a.example', Reply.Header('Access-Control-Allow-Origin'), 'the one of the list');
  Chk.AreEqual('true', Reply.Header('Access-Control-Allow-Credentials'), 'with cookies');
  Chk.Contains(Reply.Header('Vary'), 'Origin', 'caches keep them apart');

  Reply := Ask('GET', '/page', 'Origin: https://b.example'#13#10);
  Chk.AreEqual('', Reply.Header('Access-Control-Allow-Origin'), 'not another');
end;

procedure TFilterTests.Cors_CredentialsNeedAList;
begin
  Chk.WillRaise(
    procedure
    begin
      var Rules := TCorsRules.Default;
      Rules.AllowCredentials := True;
      THttpFilters.Cors(Rules);
    end, EArgumentException, 'cookies for everybody');
end;

procedure TFilterTests.SecurityHeaders_NoCache;
begin
  FServer.Router.Use(THttpFilters.SecurityHeaders);
  FServer.Router.Use(THttpFilters.NoCache);
  Serve;
  var Reply := Ask('GET', '/page');
  Chk.AreEqual('nosniff', Reply.Header('X-Content-Type-Options'), 'no guessing');
  Chk.AreNotEqual('', Reply.Header('X-Frame-Options'), 'frames');
  Chk.AreEqual('no-store', Reply.Header('Cache-Control'), 'not kept');
end;

procedure TFilterTests.Hsts_OnlyOverTls;
begin
  FServer.Router.Use(THttpFilters.Hsts);
  Serve;
  Chk.IsFalse(Ask('GET', '/page').HasHeader('Strict-Transport-Security'), 'not on a plain answer');
end;

procedure TFilterTests.RateLimit_RefusesAndSaysWhen;
begin
  FServer.Router.Use(THttpFilters.RateLimit(3, 60));
  Serve;
  for var I := 1 to 3 do
    Chk.AreEqual(200, Ask('GET', '/page').StatusCode, Format('request %d', [I]));
  var Reply := Ask('GET', '/page');
  Chk.AreEqual(429, Reply.StatusCode, 'one too many');
  var Wait := StrToIntDef(Reply.Header('Retry-After'), -1);
  Chk.IsTrue((Wait > 0) and (Wait <= 60), 'when to come again');
end;

procedure TFilterTests.RequestID_AndResponseTime;
begin
  FServer.Router.Use(THttpFilters.RequestID);
  FServer.Router.Use(THttpFilters.ResponseTime);
  Serve;
  var First := Ask('GET', '/page');
  Chk.AreNotEqual('', First.Header('X-Request-ID'), 'a number of its own');
  Chk.AreEqual('page ' + First.Header('X-Request-ID'), First.BodyText, 'the handler knows it');
  Chk.AreNotEqual(First.Header('X-Request-ID'), Ask('GET', '/page').Header('X-Request-ID'), 'another for the next');
  Chk.AreNotEqual('', First.Header('X-Response-Time'), 'the time');
end;

procedure TFilterTests.ETag_AnswersNotModified;
begin
  FServer.Router.Use(THttpFilters.ETag);
  Serve;
  var First := Ask('GET', '/page');
  Chk.AreNotEqual('', First.Header('ETag'), 'a tag');
  var Again := Ask('GET', '/page', 'If-None-Match: ' + First.Header('ETag') + #13#10);
  Chk.AreEqual(304, Again.StatusCode, 'nothing new');
  Chk.AreEqual(0, Length(Again.Body), 'without a body');
end;

procedure TFilterTests.Precompressed_IsPreferred;
begin
  var Folder := TPath.Combine(ExtractFilePath(ParamStr(0)), 'precompressed');
  TDirectory.CreateDirectory(Folder);
  TFile.WriteAllText(TPath.Combine(Folder, 'app.js'), 'plain');
  TFile.WriteAllText(TPath.Combine(Folder, 'app.js.br'), 'squeezed');
  FServer.Router.Use(THttpFilters.PrecompressedStatic('/static/', Folder));
  ServeFolder(FServer.Router, '/static', Folder);
  Start;

  var Reply := Ask('GET', '/static/app.js', 'Accept-Encoding: gzip, br'#13#10);
  Chk.AreEqual('squeezed', Reply.BodyText, 'the one made before');
  Chk.AreEqual('br', Reply.Header('Content-Encoding'), 'and what it is');
  Chk.Contains(Reply.Header('Content-Type'), 'javascript', 'the type of the file itself');
  Chk.AreEqual('plain', Ask('GET', '/static/app.js').BodyText, 'for who cannot read it');
  Chk.AreEqual(404, Ask('GET', '/static/none.js').StatusCode, 'not there');
end;

procedure TFilterTests.CompressedRequest_IsDecodedByTheHandler;

  function Post(const AText: string): string;
  begin
    var Zipped := EncodeContent(TEncoding.UTF8.GetBytes(AText), 'gzip');
    var Client := TRawConnection.Dial(FServer.Port);
    try
      Client.SendText('POST /zipped HTTP/1.1'#13#10'Host: test'#13#10'Content-Encoding: gzip'#13#10'Content-Length: '
        + IntToStr(Length(Zipped)) + #13#10#13#10);
      Client.SendBytes(Zipped);
      var Reply := ReadRawResponse(Client);
      Result := Format('%d %s', [Reply.StatusCode, Reply.BodyText]);
    finally
      Client.Free;
    end;
  end;

begin
  FServer.Router.Post('/zipped',
    procedure(AContext: THttpContext)
    begin
      AContext.Reply.Text(IntToStr(Length(DecodedBody(AContext.Request, 100000))));
    end);
  Start;
  Chk.AreEqual('200 50000', Post(StringOfChar('a', 50000)), 'decoded');
  Chk.Contains(Post(StringOfChar('a', 5000000)), '413', 'over the limit');
end;

procedure TFilterTests.Codecs_ThereAndBack;
var
  Plain, Squeezed, Back: TBytes;

  function NewSource: TContentChunkFunc;
  begin
    var Given := False;
    Result :=
      function(const AData: PPointer; const ACount: PNativeInt): Boolean
      begin
        Result := not Given;
        Given := True;
        AData^ := Pointer(Plain);
        ACount^ := Length(Plain);
      end;
  end;

  { in pieces of 100 bytes; ALeaveOut bytes of the end do not come }
  function Decode(const ACodec: IHttpContentCodec; ALimit: Int64; ALeaveOut: Integer = 0): TContentDecodeResult;
  begin
    Back := nil;
    var Take: TProc<Pointer, NativeInt> :=
      procedure(AData: Pointer; ACount: NativeInt)
      begin
        var Used := Length(Back);
        SetLength(Back, Used + ACount);
        Move(AData^, Back[Used], ACount);
      end;
    var Decoder := ACodec.CreateDecoder;
    Decoder.SetMaxOutput(ALimit);
    var At := 0;
    var Total := Length(Squeezed) - ALeaveOut;
    while At < Total do
    begin
      var Count := if Total - At > 100 then 100 else Total - At;
      Decoder.Decode(@Squeezed[At], Count, Take);
      Inc(At, Count);
    end;
    Result := Decoder.Finish(Take);
  end;

begin
  SetLength(Plain, 200000);
  for var I := 0 to High(Plain) do
    Plain[I] := Byte((I * I) shr 7);
  for var Name in THttpContentCodecs.AcceptEncoding.Split([', ']) do
  begin
    var Codec := THttpContentCodecs.Find(Name);
    var Encoder := Codec.CreateEncoder(NewSource());
    var Data: Pointer := nil;
    var Count: NativeInt := 0;
    Squeezed := nil;
    while Encoder.Read(@Data, @Count) do
    begin
      var Used := Length(Squeezed);
      SetLength(Squeezed, Used + Count);
      Move(Data^, Squeezed[Used], Count);
    end;
    Chk.IsTrue(Length(Squeezed) < Length(Plain), Name + ': smaller');
    Chk.IsTrue(Decode(Codec, 0) = cdrOk, Name + ': read');
    Chk.IsTrue((Length(Back) = Length(Plain)) and CompareMem(@Back[0], @Plain[0], Length(Plain)), Name + ': the same');
    Chk.IsTrue(Decode(Codec, 1000) = cdrTooLarge, Name + ': over the limit');
    Chk.IsTrue(Decode(Codec, 0, 20) = cdrCorrupt, Name + ': cut off');
  end;
  Chk.AreEqual('gzip', THttpContentCodecs.Negotiate('gzip;q=1.0, br;q=0.5').Encoding, 'what is wanted most');
end;

initialization
  RegisterTest(TFilterTests);

end.
