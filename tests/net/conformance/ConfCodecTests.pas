unit ConfCodecTests;

{ Conformance of the two codecs, without a socket: bytes are fed to the HTTP/1.1 message parser and to the WebSocket
  frame parser (whole, and split into small pieces), and what comes out is compared.
  docs\design\net-rewrite\20-http-codec.md and 70-websocket.md. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  TestChk,
  ConfRawSocket,
  ConfAdapter;
{$ENDREGION}

type
  TConfHttpRequestParseTests = class(TTestCase)
  strict private
    function Parse(const AText: string; APieceSize: Integer = 0): TConfParseResult;
    procedure CheckFails(const AText: string; ACode: Integer; const AWhat: string);
  published
    procedure Get_NoBody;
    procedure Post_ContentLength;
    procedure Post_Chunked;
    procedure Chunked_ExtensionsAndTrailersAreDropped;
    procedure Pipelined_TwoInOneBuffer;
    procedure AnyPieceSize_SameResult;
    procedure Incomplete_IsPending;
    procedure RequestLine_Malformed;
    procedure Version_Unsupported;
    procedure LineEndings_BareCrOrLfRejected;
    procedure LeadingEmptyLine_OneIsIgnored;
    procedure Host_MissingOrDuplicate;
    procedure HeaderLine_SpaceBeforeColonAndFolding;
    procedure Framing_SmugglingShapesRejected;
    procedure Chunked_Malformed;
    procedure Limits_HeadSizeCountAndBody;
    procedure AfterFailure_RestIsDiscarded;
  end;

  TConfHttpResponseParseTests = class(TTestCase)
  strict private
    function Parse(const AText: string; APieceSize: Integer = 0; AAnswersHead: Boolean = False;
      AClosed: Boolean = False): TConfParseResult;
  published
    procedure ContentLength_Body;
    procedure Chunked_Body;
    procedure NoLength_BodyRunsUntilClose;
    procedure NoBodyStatuses;
    procedure HeadAnswer_HasNoBody;
    procedure Interim_IsSkipped;
    procedure FoldedHeader_IsAccepted;
    procedure Limits_GiveInternalCode;
  end;

  TConfWsFrameTests = class(TTestCase)
  strict private
    function Masked(AFirstByte: Byte; const APayload: string; AKey: Cardinal = $11223344): TBytes;
    function Unmasked(AFirstByte: Byte; const APayload: string): TBytes;
    function Join(const AParts: array of TBytes): TBytes;
  published
    procedure Text_SingleFrame;
    procedure Binary_Lengths126And65536;
    procedure Fragmented_IsOneMessage;
    procedure Control_BetweenFragments;
    procedure AnyPieceSize_SameResult;
    procedure Mask_DirectionIsEnforced;
    procedure Control_TooLongOrFragmentedFails;
    procedure ReservedBitsAndOpcodesFail;
    procedure Continuation_WithoutStartFails;
    procedure Text_InvalidUtf8Fails1007;
    procedure TooBig_Fails1009;
    procedure Close_PayloadCodes;
    procedure Build_FrameLayout;
    procedure AcceptValue_Rfc6455Example;
  end;

implementation

function Bytes(const AText: string): TBytes;
begin
  Result := Latin1Bytes(AText);
end;

{ TConfHttpRequestParseTests }

function TConfHttpRequestParseTests.Parse(const AText: string; APieceSize: Integer): TConfParseResult;
begin
  Result := ConfParseHttp(False, Bytes(AText), APieceSize, TConfParseLimits.None);
end;

procedure TConfHttpRequestParseTests.CheckFails(const AText: string; ACode: Integer; const AWhat: string);
begin
  var Outcome := Parse(AText);
  Chk.IsTrue(Outcome.Failed, AWhat + ': fails');
  Chk.AreEqual(ACode, Outcome.FailCode, AWhat + ': code');
  Chk.AreEqual(0, Length(Outcome.Messages), AWhat + ': no message');
end;

procedure TConfHttpRequestParseTests.Get_NoBody;
begin
  var Outcome := Parse('GET /a?b=1 HTTP/1.1'#13#10'Host: x'#13#10#13#10);
  Chk.IsFalse(Outcome.Failed, 'ok');
  Chk.AreEqual(1, Length(Outcome.Messages), 'one message');
  Chk.AreEqual('GET /a?b=1 HTTP/1.1'#13#10'Host: x'#13#10#13#10, Outcome.Messages[0].Head, 'the head as it came');
  Chk.AreEqual(0, Length(Outcome.Messages[0].Body), 'a request without a length has no body');
  Chk.IsFalse(Outcome.Pending, 'between messages');

  Outcome := Parse('GET / HTTP/1.0'#13#10#13#10);
  Chk.AreEqual(1, Length(Outcome.Messages), 'HTTP/1.0 needs no Host');
end;

procedure TConfHttpRequestParseTests.Post_ContentLength;
begin
  var Outcome := Parse('POST /u HTTP/1.1'#13#10'Host: x'#13#10'Content-Length: 5'#13#10#13#10'hello');
  Chk.AreEqual(1, Length(Outcome.Messages), 'one message');
  Chk.AreEqual('hello', Latin1Text(Outcome.Messages[0].Body), 'the body');

  Outcome := Parse('POST /u HTTP/1.1'#13#10'Host: x'#13#10'Content-Length: 0'#13#10#13#10);
  Chk.AreEqual(1, Length(Outcome.Messages), 'a length of zero is complete at the head');
  Chk.AreEqual(0, Length(Outcome.Messages[0].Body), 'and empty');
end;

procedure TConfHttpRequestParseTests.Post_Chunked;
begin
  var Outcome := Parse('POST /u HTTP/1.1'#13#10'Host: x'#13#10'Transfer-Encoding: chunked'#13#10#13#10
    + '5'#13#10'hello'#13#10'6'#13#10' world'#13#10'0'#13#10#13#10);
  Chk.IsFalse(Outcome.Failed, 'ok');
  Chk.AreEqual(1, Length(Outcome.Messages), 'one message');
  Chk.AreEqual('hello world', Latin1Text(Outcome.Messages[0].Body), 'the chunks joined');

  Outcome := Parse('POST /u HTTP/1.1'#13#10'Host: x'#13#10'transfer-encoding: CHUNKED'#13#10#13#10'0'#13#10#13#10);
  Chk.AreEqual(1, Length(Outcome.Messages), 'the name and the token ignore case');
end;

procedure TConfHttpRequestParseTests.Chunked_ExtensionsAndTrailersAreDropped;
begin
  var Outcome := Parse('POST /u HTTP/1.1'#13#10'Host: x'#13#10'Transfer-Encoding: chunked'#13#10#13#10
    + '5;ext=1'#13#10'hello'#13#10'0'#13#10'X-Trailer: t'#13#10'Y: u'#13#10#13#10
    + 'GET /next HTTP/1.1'#13#10'Host: x'#13#10#13#10);
  Chk.IsFalse(Outcome.Failed, 'ok');
  Chk.AreEqual(2, Length(Outcome.Messages), 'the message after the trailers is read');
  Chk.AreEqual('hello', Latin1Text(Outcome.Messages[0].Body), 'the body');
  Chk.IsTrue(Outcome.Messages[1].Head.StartsWith('GET /next '), 'the next one');
end;

procedure TConfHttpRequestParseTests.Pipelined_TwoInOneBuffer;
begin
  var Outcome := Parse('POST /1 HTTP/1.1'#13#10'Host: x'#13#10'Content-Length: 3'#13#10#13#10'abc'
    + 'GET /2 HTTP/1.1'#13#10'Host: x'#13#10#13#10
    + 'GET /3 HTTP/1.1'#13#10'Host: x'#13#10#13#10);
  Chk.AreEqual(3, Length(Outcome.Messages), 'three messages');
  Chk.AreEqual('abc', Latin1Text(Outcome.Messages[0].Body), 'the first body');
  Chk.IsTrue(Outcome.Messages[2].Head.StartsWith('GET /3 '), 'in order');
end;

procedure TConfHttpRequestParseTests.AnyPieceSize_SameResult;
const
  Stream = 'POST /1 HTTP/1.1'#13#10'Host: x'#13#10'Transfer-Encoding: chunked'#13#10#13#10
    + 'a;x=y'#13#10'0123456789'#13#10'1'#13#10'Z'#13#10'0'#13#10'T: v'#13#10#13#10
    + 'POST /2 HTTP/1.1'#13#10'Host: x'#13#10'Content-Length: 4'#13#10#13#10'wxyz'
    + 'GET /3 HTTP/1.1'#13#10'Host: x'#13#10#13#10;
begin
  for var PieceSize in [1, 2, 3, 5, 17, 4096] do
  begin
    var Outcome := Parse(Stream, PieceSize);
    Chk.IsFalse(Outcome.Failed, Format('ok at %d', [PieceSize]));
    Chk.AreEqual(3, Length(Outcome.Messages), Format('messages at %d', [PieceSize]));
    Chk.AreEqual('0123456789Z', Latin1Text(Outcome.Messages[0].Body), Format('chunked body at %d', [PieceSize]));
    Chk.AreEqual('wxyz', Latin1Text(Outcome.Messages[1].Body), Format('sized body at %d', [PieceSize]));
    Chk.IsFalse(Outcome.Pending, Format('idle at %d', [PieceSize]));
  end;
end;

procedure TConfHttpRequestParseTests.Incomplete_IsPending;
begin
  var Outcome := Parse('GET / HTTP/1.1'#13#10'Host: x'#13#10);
  Chk.IsFalse(Outcome.Failed, 'a head that has not ended is not a failure');
  Chk.AreEqual(0, Length(Outcome.Messages), 'no message yet');
  Chk.IsTrue(Outcome.Pending, 'pending');

  Outcome := Parse('POST / HTTP/1.1'#13#10'Host: x'#13#10'Content-Length: 10'#13#10#13#10'12345');
  Chk.IsTrue(Outcome.Pending, 'a body that has not ended');
  Chk.AreEqual(0, Length(Outcome.Messages), 'no message yet');
end;

procedure TConfHttpRequestParseTests.RequestLine_Malformed;
begin
  CheckFails('GET /'#13#10'Host: x'#13#10#13#10, 400, 'no version');
  CheckFails('GET  / HTTP/1.1'#13#10'Host: x'#13#10#13#10, 400, 'two spaces');
  CheckFails('GET / a HTTP/1.1'#13#10'Host: x'#13#10#13#10, 400, 'a space in the target');
  CheckFails(' GET / HTTP/1.1'#13#10'Host: x'#13#10#13#10, 400, 'a space first');
  CheckFails('G(T / HTTP/1.1'#13#10'Host: x'#13#10#13#10, 400, 'a method that is not a token');
  CheckFails('GET / HTTP/1.1 '#13#10'Host: x'#13#10#13#10, 400, 'a space at the end');
  CheckFails('GET / http/1.1'#13#10'Host: x'#13#10#13#10, 400, 'the version is case-sensitive');
end;

procedure TConfHttpRequestParseTests.Version_Unsupported;
begin
  CheckFails('GET / HTTP/2.0'#13#10'Host: x'#13#10#13#10, 505, 'HTTP/2.0');
  CheckFails('GET / HTTP/1.2'#13#10'Host: x'#13#10#13#10, 505, 'HTTP/1.2');
  CheckFails('GET / HTTP/0.9'#13#10'Host: x'#13#10#13#10, 505, 'HTTP/0.9');
  CheckFails('GET / HTTX/1.1'#13#10'Host: x'#13#10#13#10, 400, 'not HTTP at all');
end;

procedure TConfHttpRequestParseTests.LineEndings_BareCrOrLfRejected;
begin
  CheckFails('GET / HTTP/1.1'#10'Host: x'#10#10, 400, 'LF only');
  CheckFails('GET / HTTP/1.1'#13#10'Host: x'#10#13#10, 400, 'one bare LF');
  CheckFails('GET / HTTP/1.1'#13#10'Host: x'#13'Y: z'#13#10#13#10, 400, 'a bare CR');
end;

procedure TConfHttpRequestParseTests.LeadingEmptyLine_OneIsIgnored;
begin
  { RFC 9112 2.2: a server should ignore one empty line before the request line }
  if not (kbLeadingEmptyLineRejected in ConfKnownBugs) then
  begin
    for var PieceSize in [0, 1] do
    begin
      var Outcome := ConfParseHttp(False, TEncoding.ASCII.GetBytes(#13#10'GET / HTTP/1.1'#13#10'Host: x'#13#10#13#10), PieceSize,
        Default(TConfParseLimits));
      Chk.IsFalse(Outcome.Failed, 'one empty line');
      Chk.AreEqual(1, Integer(Length(Outcome.Messages)), 'the request after it');
    end;
    CheckFails(#13#10#13#10#13#10'GET / HTTP/1.1'#13#10'Host: x'#13#10#13#10, 400, 'more empty lines');
    Exit;
  end;
  CheckFails(#13#10'GET / HTTP/1.1'#13#10'Host: x'#13#10#13#10, 400, 'an empty line first');
end;

procedure TConfHttpRequestParseTests.Host_MissingOrDuplicate;
begin
  CheckFails('GET / HTTP/1.1'#13#10'X: y'#13#10#13#10, 400, 'HTTP/1.1 without Host');
  CheckFails('GET / HTTP/1.1'#13#10'Host: a'#13#10'Host: b'#13#10#13#10, 400, 'two Host headers');
  CheckFails('GET / HTTP/1.0'#13#10'Host: a'#13#10'host: a'#13#10#13#10, 400, 'two even in HTTP/1.0');
end;

procedure TConfHttpRequestParseTests.HeaderLine_SpaceBeforeColonAndFolding;
begin
  CheckFails('GET / HTTP/1.1'#13#10'Host: x'#13#10'X-A : 1'#13#10#13#10, 400, 'a space before the colon');
  CheckFails('GET / HTTP/1.1'#13#10'Host: x'#13#10'X-A: 1'#13#10' folded'#13#10#13#10, 400, 'a folded line');
  CheckFails('GET / HTTP/1.1'#13#10'Host: x'#13#10'no colon here'#13#10#13#10, 400, 'a line without a colon');
  CheckFails('GET / HTTP/1.1'#13#10'Host: x'#13#10': v'#13#10#13#10, 400, 'an empty name');
end;

procedure TConfHttpRequestParseTests.Framing_SmugglingShapesRejected;
const
  Head = 'POST / HTTP/1.1'#13#10'Host: x'#13#10;
begin
  CheckFails(Head + 'Content-Length: 3'#13#10'Transfer-Encoding: chunked'#13#10#13#10'0'#13#10#13#10, 400, 'both');
  CheckFails(Head + 'Content-Length: 3'#13#10'Content-Length: 3'#13#10#13#10'abc', 400, 'two lengths, even equal');
  CheckFails(Head + 'Content-Length: +3'#13#10#13#10'abc', 400, 'a signed length');
  CheckFails(Head + 'Content-Length: 3, 3'#13#10#13#10'abc', 400, 'a list of lengths');
  CheckFails(Head + 'Content-Length: abc'#13#10#13#10, 400, 'not a number');
  CheckFails(Head + 'Transfer-Encoding: gzip, chunked'#13#10#13#10'0'#13#10#13#10, 400, 'more than chunked');
  CheckFails(Head + 'Transfer-Encoding: identity'#13#10#13#10, 400, 'not chunked');
  CheckFails(Head + 'Transfer-Encoding: chunked'#13#10'Transfer-Encoding: chunked'#13#10#13#10'0'#13#10#13#10, 400,
    'two Transfer-Encoding headers');
  CheckFails('POST / HTTP/1.0'#13#10'Transfer-Encoding: chunked'#13#10#13#10'0'#13#10#13#10, 400,
    'Transfer-Encoding in HTTP/1.0');
end;

procedure TConfHttpRequestParseTests.Chunked_Malformed;
const
  Head = 'POST / HTTP/1.1'#13#10'Host: x'#13#10'Transfer-Encoding: chunked'#13#10#13#10;
begin
  CheckFails(Head + 'zz'#13#10, 400, 'a size that is not hex');
  CheckFails(Head + '5'#10'hello'#13#10'0'#13#10#13#10, 400, 'LF after the size');
  CheckFails(Head + '5'#13#10'helloXX'#13#10'0'#13#10#13#10, 400, 'more data than the size says');
  CheckFails(Head + '5'#13#10'hello'#10'0'#13#10#13#10, 400, 'LF after the data');
  CheckFails(Head + '0x5'#13#10'hello'#13#10'0'#13#10#13#10, 400, '0x');
  CheckFails(Head + StringOfChar('0', 65) + #13#10, 400, 'a size line over 64 bytes');
  CheckFails(Head + '0'#13#10 + 'T: ' + StringOfChar('v', 8200) + #13#10#13#10, 400, 'trailers over 8192 bytes');
end;

procedure TConfHttpRequestParseTests.Limits_HeadSizeCountAndBody;
var
  Limits: TConfParseLimits;
begin
  Limits := TConfParseLimits.None;
  Limits.MaxHeadBytes := 100;
  var Outcome := ConfParseHttp(False, Bytes('GET / HTTP/1.1'#13#10'Host: x'#13#10'X: ' + StringOfChar('a', 200)
    + #13#10#13#10), 0, Limits);
  Chk.IsTrue(Outcome.Failed, 'a head over the limit');
  Chk.AreEqual(431, Outcome.FailCode, '431');

  Outcome := ConfParseHttp(False, Bytes('GET / HTTP/1.1'#13#10'Host: x'#13#10#13#10), 0, Limits);
  Chk.IsFalse(Outcome.Failed, 'a head under the limit');

  Limits := TConfParseLimits.None;
  Limits.MaxHeaderLines := 3;
  Outcome := ConfParseHttp(False, Bytes('GET / HTTP/1.1'#13#10'Host: x'#13#10'A: 1'#13#10'B: 2'#13#10#13#10), 0, Limits);
  Chk.IsFalse(Outcome.Failed, 'three header lines of three');
  Outcome := ConfParseHttp(False, Bytes('GET / HTTP/1.1'#13#10'Host: x'#13#10'A: 1'#13#10'B: 2'#13#10'C: 3'#13#10#13#10),
    0, Limits);
  Chk.IsTrue(Outcome.Failed, 'four of three');
  Chk.AreEqual(431, Outcome.FailCode, '431');

  Limits := TConfParseLimits.None;
  Limits.MaxBodyBytes := 10;
  Outcome := ConfParseHttp(False, Bytes('POST / HTTP/1.1'#13#10'Host: x'#13#10'Content-Length: 11'#13#10#13#10), 0, Limits);
  Chk.IsTrue(Outcome.Failed, 'a declared length over the limit fails at the head');
  Chk.AreEqual(413, Outcome.FailCode, '413');

  Outcome := ConfParseHttp(False, Bytes('POST / HTTP/1.1'#13#10'Host: x'#13#10'Content-Length: 10'#13#10#13#10'0123456789'),
    0, Limits);
  Chk.IsFalse(Outcome.Failed, 'a body of exactly the limit');

  Outcome := ConfParseHttp(False, Bytes('POST / HTTP/1.1'#13#10'Host: x'#13#10'Transfer-Encoding: chunked'#13#10#13#10
    + '8'#13#10'01234567'#13#10'8'#13#10'01234567'#13#10'0'#13#10#13#10), 0, Limits);
  Chk.IsTrue(Outcome.Failed, 'chunks that add up over the limit');
  Chk.AreEqual(413, Outcome.FailCode, '413');
end;

procedure TConfHttpRequestParseTests.AfterFailure_RestIsDiscarded;
begin
  var Outcome := Parse('BAD'#13#10#13#10'GET / HTTP/1.1'#13#10'Host: x'#13#10#13#10);
  Chk.IsTrue(Outcome.Failed, 'failed');
  Chk.AreEqual(0, Length(Outcome.Messages), 'what follows a failure is not read as a message');
end;

{ TConfHttpResponseParseTests }

function TConfHttpResponseParseTests.Parse(const AText: string; APieceSize: Integer; AAnswersHead: Boolean;
  AClosed: Boolean): TConfParseResult;
begin
  Result := ConfParseHttp(True, Bytes(AText), APieceSize, TConfParseLimits.None, AAnswersHead, AClosed);
end;

procedure TConfHttpResponseParseTests.ContentLength_Body;
begin
  var Outcome := Parse('HTTP/1.1 200 OK'#13#10'Content-Length: 5'#13#10#13#10'helloHTTP/1.1 404 Not Found'#13#10
    + 'Content-Length: 0'#13#10#13#10, 3);
  Chk.IsFalse(Outcome.Failed, 'ok');
  Chk.AreEqual(2, Length(Outcome.Messages), 'two responses');
  Chk.AreEqual('hello', Latin1Text(Outcome.Messages[0].Body), 'the body');
  Chk.IsTrue(Outcome.Messages[1].Head.StartsWith('HTTP/1.1 404 '), 'the second');
end;

procedure TConfHttpResponseParseTests.Chunked_Body;
begin
  for var PieceSize in [0, 1, 4] do
  begin
    var Outcome := Parse('HTTP/1.1 200 OK'#13#10'Transfer-Encoding: chunked'#13#10#13#10
      + '7'#13#10'Chunk 1'#13#10'6'#13#10'Chunk2'#13#10'0'#13#10#13#10, PieceSize);
    Chk.AreEqual(1, Length(Outcome.Messages), Format('one response at %d', [PieceSize]));
    Chk.AreEqual('Chunk 1Chunk2', Latin1Text(Outcome.Messages[0].Body), Format('body at %d', [PieceSize]));
  end;
end;

procedure TConfHttpResponseParseTests.NoLength_BodyRunsUntilClose;
begin
  var Outcome := Parse('HTTP/1.0 200 OK'#13#10'Content-Type: text/plain'#13#10#13#10'all of this', 4);
  Chk.IsFalse(Outcome.Failed, 'ok');
  Chk.AreEqual(0, Length(Outcome.Messages), 'not complete while the connection is open');
  Chk.IsTrue(Outcome.Pending, 'pending');

  Outcome := Parse('HTTP/1.0 200 OK'#13#10'Content-Type: text/plain'#13#10#13#10'all of this', 4, False, True);
  Chk.IsTrue(Outcome.EndedByClose, 'the close ends it');
  Chk.AreEqual(1, Length(Outcome.Messages), 'complete at the close');
  Chk.AreEqual('all of this', Latin1Text(Outcome.Messages[0].Body), 'the body');

  { a sized body cut by the close is not a success }
  Outcome := Parse('HTTP/1.1 200 OK'#13#10'Content-Length: 50'#13#10#13#10'short', 0, False, True);
  Chk.IsFalse(Outcome.EndedByClose, 'a close inside a sized body does not complete it');
  Chk.AreEqual(0, Length(Outcome.Messages), 'no message');
end;

procedure TConfHttpResponseParseTests.NoBodyStatuses;
begin
  var Outcome := Parse('HTTP/1.1 204 No Content'#13#10#13#10
    + 'HTTP/1.1 304 Not Modified'#13#10'Content-Length: 120'#13#10#13#10
    + 'HTTP/1.1 200 OK'#13#10'Content-Length: 2'#13#10#13#10'ok');
  Chk.IsFalse(Outcome.Failed, 'ok');
  Chk.AreEqual(3, Length(Outcome.Messages), '204 and 304 end at their head, whatever length they state');
  Chk.AreEqual(0, Length(Outcome.Messages[1].Body), '304 has no body');
  Chk.AreEqual('ok', Latin1Text(Outcome.Messages[2].Body), 'the response after them');
end;

procedure TConfHttpResponseParseTests.HeadAnswer_HasNoBody;
begin
  var Outcome := Parse('HTTP/1.1 200 OK'#13#10'Content-Length: 1000'#13#10#13#10, 0, True);
  Chk.AreEqual(1, Length(Outcome.Messages), 'the answer to HEAD ends at its head');
  Chk.IsFalse(Outcome.Pending, 'nothing is awaited');
end;

procedure TConfHttpResponseParseTests.Interim_IsSkipped;
begin
  var Outcome := Parse('HTTP/1.1 100 Continue'#13#10#13#10'HTTP/1.1 103 Early Hints'#13#10'Link: </a>'#13#10#13#10
    + 'HTTP/1.1 200 OK'#13#10'Content-Length: 2'#13#10#13#10'ok', 5);
  Chk.IsFalse(Outcome.Failed, 'ok');
  Chk.AreEqual(1, Length(Outcome.Messages), 'only the final response');
  Chk.IsTrue(Outcome.Messages[0].Head.StartsWith('HTTP/1.1 200 '), 'the 200');
  Chk.AreEqual('ok', Latin1Text(Outcome.Messages[0].Body), 'its body');
end;

procedure TConfHttpResponseParseTests.FoldedHeader_IsAccepted;
begin
  var Outcome := Parse('HTTP/1.1 200 OK'#13#10'X-Long: a'#13#10' b'#13#10'Content-Length: 0'#13#10#13#10);
  Chk.IsFalse(Outcome.Failed, 'a folded header in a response is read');
  Chk.AreEqual(1, Length(Outcome.Messages), 'one response');
end;

procedure TConfHttpResponseParseTests.Limits_GiveInternalCode;
var
  Limits: TConfParseLimits;
begin
  Limits := TConfParseLimits.None;
  Limits.MaxBodyBytes := 4;
  var Outcome := ConfParseHttp(True, Bytes('HTTP/1.1 200 OK'#13#10'Content-Length: 5'#13#10#13#10'hello'), 0, Limits);
  Chk.IsTrue(Outcome.Failed, 'a response body over the limit fails');

  Outcome := ConfParseHttp(True, Bytes('HTTP/1.1 200 OK'#10#10), 0, TConfParseLimits.None);
  Chk.IsTrue(Outcome.Failed, 'bare LF line ends fail in a response too');
end;

{ TConfWsFrameTests }

function TConfWsFrameTests.Join(const AParts: array of TBytes): TBytes;
begin
  Result := nil;
  for var Part in AParts do
    Result := Result + Part;
end;

function LengthBytes(ALength: Integer; AMaskBit: Byte): TBytes;
begin
  if ALength < 126 then
    Result := [AMaskBit or Byte(ALength)]
  else if ALength <= $FFFF then
    Result := [AMaskBit or 126, Byte(ALength shr 8), Byte(ALength)]
  else
    Result := [AMaskBit or 127, 0, 0, 0, 0, Byte(ALength shr 24), Byte(ALength shr 16), Byte(ALength shr 8),
      Byte(ALength)];
end;

function TConfWsFrameTests.Masked(AFirstByte: Byte; const APayload: string; AKey: Cardinal): TBytes;
var
  Key: array[0..3] of Byte;
begin
  Key[0] := Byte(AKey shr 24);
  Key[1] := Byte(AKey shr 16);
  Key[2] := Byte(AKey shr 8);
  Key[3] := Byte(AKey);
  var Data := Latin1Bytes(APayload);
  for var I := 0 to High(Data) do
    Data[I] := Data[I] xor Key[I mod 4];
  Result := [AFirstByte] + LengthBytes(Length(Data), $80) + [Key[0], Key[1], Key[2], Key[3]] + Data;
end;

function TConfWsFrameTests.Unmasked(AFirstByte: Byte; const APayload: string): TBytes;
begin
  var Data := Latin1Bytes(APayload);
  Result := [AFirstByte] + LengthBytes(Length(Data), 0) + Data;
end;

procedure TConfWsFrameTests.Text_SingleFrame;
begin
  { RFC 6455 5.7: a masked "Hello" }
  var Outcome := ConfParseWsFrames(True, [$81, $85, $37, $FA, $21, $3D, $7F, $9F, $4D, $51, $58], 0);
  Chk.IsFalse(Outcome.Failed, 'ok');
  Chk.AreEqual(1, Length(Outcome.Events), 'one message');
  Chk.IsTrue(Outcome.Events[0].Kind = weText, 'text');
  Chk.AreEqual('Hello', Latin1Text(Outcome.Events[0].Data), 'unmasked');

  { the same unmasked, as a client receives it }
  Outcome := ConfParseWsFrames(False, [$81, $05, $48, $65, $6C, $6C, $6F], 0);
  Chk.AreEqual('Hello', Latin1Text(Outcome.Events[0].Data), 'from a server');

  Outcome := ConfParseWsFrames(True, Masked($81, ''), 0);
  Chk.AreEqual(1, Length(Outcome.Events), 'an empty text message is a message');
  Chk.AreEqual(0, Length(Outcome.Events[0].Data), 'empty');
end;

procedure TConfWsFrameTests.Binary_Lengths126And65536;
begin
  for var Size in [125, 126, 127, 65535, 65536] do
  begin
    var Payload := StringOfChar(Char($A5), Size);
    var Outcome := ConfParseWsFrames(True, Masked($82, Payload), 0);
    Chk.IsFalse(Outcome.Failed, Format('ok at %d', [Size]));
    Chk.AreEqual(1, Length(Outcome.Events), Format('one message at %d', [Size]));
    Chk.IsTrue(Outcome.Events[0].Kind = weBinary, 'binary');
    Chk.AreEqual(Size, Length(Outcome.Events[0].Data), Format('length at %d', [Size]));
    Chk.AreEqual($A5, Integer(Outcome.Events[0].Data[Size - 1]), Format('the last byte at %d', [Size]));
  end;
end;

procedure TConfWsFrameTests.Fragmented_IsOneMessage;
begin
  var Outcome := ConfParseWsFrames(True, Join([Masked($01, 'Hel'), Masked($00, 'lo '), Masked($80, 'world')]), 0);
  Chk.IsFalse(Outcome.Failed, 'ok');
  Chk.AreEqual(1, Length(Outcome.Events), 'one message of three frames');
  Chk.IsTrue(Outcome.Events[0].Kind = weText, 'the kind of the first frame');
  Chk.AreEqual('Hello world', Latin1Text(Outcome.Events[0].Data), 'joined');
end;

procedure TConfWsFrameTests.Control_BetweenFragments;
begin
  var Outcome := ConfParseWsFrames(True,
    Join([Masked($02, 'ab'), Masked($89, 'ping!'), Masked($80, 'cd'), Masked($8A, 'pong!')]), 0);
  Chk.IsFalse(Outcome.Failed, 'ok');
  Chk.AreEqual(3, Length(Outcome.Events), 'ping, message, pong');
  Chk.IsTrue(Outcome.Events[0].Kind = wePing, 'the ping comes when it is read, before the message ends');
  Chk.AreEqual('ping!', Latin1Text(Outcome.Events[0].Data), 'its data');
  Chk.IsTrue(Outcome.Events[1].Kind = weBinary, 'the message');
  Chk.AreEqual('abcd', Latin1Text(Outcome.Events[1].Data), 'is not broken by the ping');
  Chk.IsTrue(Outcome.Events[2].Kind = wePong, 'the pong');
end;

procedure TConfWsFrameTests.AnyPieceSize_SameResult;
begin
  var Stream := Join([Masked($01, 'Hel'), Masked($89, 'p'), Masked($80, 'lo'), Masked($82, StringOfChar('x', 300)),
    Masked($88, #3#232'bye')]);
  for var PieceSize in [1, 2, 3, 7, 100] do
  begin
    var Outcome := ConfParseWsFrames(True, Stream, PieceSize);
    Chk.IsFalse(Outcome.Failed, Format('ok at %d', [PieceSize]));
    Chk.AreEqual(4, Length(Outcome.Events), Format('events at %d', [PieceSize]));
    Chk.AreEqual('Hello', Latin1Text(Outcome.Events[1].Data), Format('text at %d', [PieceSize]));
    Chk.AreEqual(300, Length(Outcome.Events[2].Data), Format('binary at %d', [PieceSize]));
    Chk.IsTrue(Outcome.Events[3].Kind = weClose, Format('close at %d', [PieceSize]));
    Chk.AreEqual(#3#232'bye', Latin1Text(Outcome.Events[3].Data), Format('close payload at %d', [PieceSize]));
  end;
end;

procedure TConfWsFrameTests.Mask_DirectionIsEnforced;
begin
  var Outcome := ConfParseWsFrames(True, Unmasked($81, 'Hello'), 0);
  Chk.IsTrue(Outcome.Failed, 'a server refuses an unmasked frame');
  Chk.AreEqual(1002, Outcome.FailCloseCode, '1002');
  Chk.AreEqual(0, Length(Outcome.Events), 'no message');

  Outcome := ConfParseWsFrames(False, Masked($81, 'Hello'), 0);
  Chk.IsTrue(Outcome.Failed, 'a client refuses a masked frame');
  Chk.AreEqual(1002, Outcome.FailCloseCode, '1002');
end;

procedure TConfWsFrameTests.Control_TooLongOrFragmentedFails;
begin
  var Outcome := ConfParseWsFrames(True, Masked($89, StringOfChar('p', 126)), 0);
  Chk.IsTrue(Outcome.Failed, 'a ping of 126 bytes');
  Chk.AreEqual(1002, Outcome.FailCloseCode, '1002');

  Outcome := ConfParseWsFrames(True, Masked($89, StringOfChar('p', 125)), 0);
  Chk.IsFalse(Outcome.Failed, 'a ping of 125 bytes');

  Outcome := ConfParseWsFrames(True, Masked($09, 'p'), 0);
  Chk.IsTrue(Outcome.Failed, 'a ping without FIN');
  Chk.AreEqual(1002, Outcome.FailCloseCode, '1002');
end;

procedure TConfWsFrameTests.ReservedBitsAndOpcodesFail;
begin
  for var First in [$C1, $A1, $91] do
  begin
    var Outcome := ConfParseWsFrames(True, Masked(Byte(First), 'x'), 0);
    Chk.IsTrue(Outcome.Failed, Format('a reserved bit without an extension (%x)', [First]));
    Chk.AreEqual(1002, Outcome.FailCloseCode, '1002');
  end;

  for var First in [$83, $87, $8B, $8F] do
  begin
    var Outcome := ConfParseWsFrames(True, Masked(Byte(First), 'x'), 0);
    Chk.IsTrue(Outcome.Failed, Format('a reserved opcode (%x)', [First]));
    Chk.AreEqual(1002, Outcome.FailCloseCode, '1002');
  end;
end;

procedure TConfWsFrameTests.Continuation_WithoutStartFails;
begin
  var Outcome := ConfParseWsFrames(True, Masked($80, 'x'), 0);
  Chk.IsTrue(Outcome.Failed, 'a continuation with nothing to continue');
  Chk.AreEqual(1002, Outcome.FailCloseCode, '1002');

  Outcome := ConfParseWsFrames(True, Join([Masked($01, 'a'), Masked($81, 'b')]), 0);
  Chk.IsTrue(Outcome.Failed, 'a new message inside a fragmented one');
  Chk.AreEqual(1002, Outcome.FailCloseCode, '1002');
end;

procedure TConfWsFrameTests.Text_InvalidUtf8Fails1007;
begin
  var Outcome := ConfParseWsFrames(True, Masked($81, #$C3#$28), 0);
  Chk.IsTrue(Outcome.Failed, 'invalid UTF-8 in a text message');
  Chk.AreEqual(1007, Outcome.FailCloseCode, '1007');

  Outcome := ConfParseWsFrames(True, Masked($81, #$ED#$A0#$80), 0);
  Chk.IsTrue(Outcome.Failed, 'a surrogate coded as UTF-8');

  Outcome := ConfParseWsFrames(True, Masked($82, #$C3#$28), 0);
  Chk.IsFalse(Outcome.Failed, 'the same bytes in a binary message');

  { a character split across two frames is whole in the message }
  Outcome := ConfParseWsFrames(True, Join([Masked($01, #$ED#$95), Masked($80, #$9C)]), 0);
  Chk.IsFalse(Outcome.Failed, 'a character split by fragmentation');
  Chk.AreEqual(#$ED#$95#$9C, Latin1Text(Outcome.Events[0].Data), 'the bytes');
end;

procedure TConfWsFrameTests.TooBig_Fails1009;
begin
  var Outcome := ConfParseWsFrames(True, Masked($82, StringOfChar('x', 1001)), 0, 1000);
  Chk.IsTrue(Outcome.Failed, 'a frame over the limit');
  Chk.AreEqual(1009, Outcome.FailCloseCode, '1009');

  Outcome := ConfParseWsFrames(True, Masked($82, StringOfChar('x', 1000)), 0, 1000);
  Chk.IsFalse(Outcome.Failed, 'a frame of exactly the limit');

  Outcome := ConfParseWsFrames(True, Join([Masked($02, StringOfChar('x', 600)), Masked($80, StringOfChar('x', 600))]),
    0, 1000);
  Chk.IsTrue(Outcome.Failed, 'fragments that add up over the limit');
  Chk.AreEqual(1009, Outcome.FailCloseCode, '1009');

  { the declared length alone is enough: the payload need not arrive }
  Outcome := ConfParseWsFrames(True, [$82, $FF, 0, 0, 0, 0, $7F, $FF, $FF, $FF, 1, 2, 3, 4], 0, 1000);
  Chk.IsTrue(Outcome.Failed, 'refused at the header');
  Chk.AreEqual(1009, Outcome.FailCloseCode, '1009');
end;

procedure TConfWsFrameTests.Close_PayloadCodes;
begin
  Chk.AreEqual(#3#232, Latin1Text(ConfBuildWsClosePayload(1000, '')), 'the code alone, big-endian');
  Chk.AreEqual(#3#233'bye', Latin1Text(ConfBuildWsClosePayload(1001, 'bye')), 'the code and the reason');
  Chk.IsTrue(Length(ConfBuildWsClosePayload(1000, StringOfChar('r', 500))) <= 125, 'a long reason is cut to fit');

  for var Code in [1000, 1001, 1002, 1003, 1007, 1008, 1009, 1010, 1011, 3000, 4999] do
    Chk.IsTrue(ConfIsValidWsCloseCode(Code), Format('%d may be received', [Code]));

  for var Code in [0, 999, 1004, 1005, 1006, 1015, 1016, 2999, 5000] do
    Chk.IsFalse(ConfIsValidWsCloseCode(Code), Format('%d may not be received', [Code]));
end;

procedure TConfWsFrameTests.Build_FrameLayout;
begin
  Chk.AreEqual(#$81#$05'Hello', Latin1Text(ConfBuildWsFrame(1, True, 0, Latin1Bytes('Hello'))), 'unmasked text');
  Chk.AreEqual(#$01#$03'Hel', Latin1Text(ConfBuildWsFrame(1, False, 0, Latin1Bytes('Hel'))), 'without FIN');
  Chk.AreEqual(#$89#$00, Latin1Text(ConfBuildWsFrame(9, True, 0, nil)), 'an empty ping');

  var Frame := ConfBuildWsFrame(2, True, 0, Latin1Bytes(StringOfChar('x', 126)));
  Chk.AreEqual(130, Length(Frame), 'a 16-bit length takes 4 bytes of header');
  Chk.AreEqual(#$82#$7E#$00#$7E, Latin1Text(Copy(Frame, 0, 4)), '126, big-endian');

  Frame := ConfBuildWsFrame(2, True, 0, Latin1Bytes(StringOfChar('x', 65536)));
  Chk.AreEqual(65546, Length(Frame), 'a 64-bit length takes 10 bytes of header');
  Chk.AreEqual(#$82#$7F#0#0#0#0#0#1#0#0, Latin1Text(Copy(Frame, 0, 10)), '65536, big-endian');

  { a masked frame is read back by a server-side parser }
  Frame := ConfBuildWsFrame(1, True, $A1B2C3D4, Latin1Bytes('Hello'));
  Chk.AreEqual(11, Length(Frame), '2 + 4 + 5');
  Chk.AreEqual($85, Integer(Frame[1]), 'the mask bit and the length');
  Chk.AreNotEqual('Hello', Latin1Text(Copy(Frame, 6, 5)), 'the payload is masked');
  var Outcome := ConfParseWsFrames(True, Frame, 0);
  Chk.IsFalse(Outcome.Failed, 'read back');
  Chk.AreEqual('Hello', Latin1Text(Outcome.Events[0].Data), 'the payload');
end;

procedure TConfWsFrameTests.AcceptValue_Rfc6455Example;
begin
  Chk.AreEqual('s3pPLMBiTxaQ9kYGzzhZRbK+xOo=', ConfWsAcceptValue('dGhlIHNhbXBsZSBub25jZQ=='), 'RFC 6455 1.3');
end;

initialization
  RegisterTest(TConfHttpRequestParseTests);
  RegisterTest(TConfHttpResponseParseTests);
  RegisterTest(TConfWsFrameTests);

end.
