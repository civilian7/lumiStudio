unit LogRelayTests;

{ The log relay's masking (System.Log.Relay): the sensitive values are stars before an entry leaves the program.
  mask-cases.tsv is the list every lumiLog client is tested with (lumiLog\clients\mask-cases.tsv): input, a tab,
  what is expected. }

interface

{$REGION 'uses'}
uses
  fpcunit,
  testregistry;
{$ENDREGION}

type
  TLogRelayMaskTests = class(TTestCase)
  published
    procedure Cases_OfEveryClient;
    { what is masked stays as it is when it is masked again }
    procedure Cases_MaskedTwiceAreTheSame;
    procedure Text_WithNothingToMaskIsTheSameString;
    procedure Rules_AtTheirEdges;
    { İ ı ſ and the Kelvin sign are letters to Python's re.I, and its \s is more than the ASCII blanks }
    procedure Rules_FoldAndSpaceAsTheReference;
    { a number's match does not take the character after it: the next one may start right there }
    procedure Rules_NumbersNextToEachOther;
    procedure Text_LongAndHostileTakesNoTime;
    procedure Switch_OfTheEnvironment;
  end;

  TLogRelayPathTests = class(TTestCase)
  protected
    procedure TearDown; override;
  published
    procedure Off_SendsWhatWasWritten;
    procedure On_MasksTextAndDetailButNotBytes;
    procedure Environment_TurnsItOn;
    { LUMI_LOG_RELAY replaces where it goes, not what the program asked for }
    procedure Environment_OfTheTargetKeepsTheMask;
    { a detail longer than a message is cut after it was masked: the half of a token that is left would not match }
    procedure On_MasksBeforeItCuts;
    { a datagram holds 64 KB, a Korean letter is three bytes: what did not fit went back to the front of the queue
      again and again, and nothing after it was sent }
    procedure Udp_TextBeyondADatagramDoesNotBlock;
    procedure Udp_CutTextIsMaskedFirst;
    procedure Udp_PortOutOfRangeIsTheDefault;
    procedure Uninstall_WithoutAViewerDoesNotWait;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.IOUtils,
{$IFDEF MSWINDOWS}
  Winapi.Windows,
  Winapi.Winsock2,
{$ELSE}
  Sockets,
  PosixNames,
{$ENDIF}
  System.NetEncoding,
  System.Json,
  System.Log,
  System.Ipc.Pipe,
  System.Log.Relay;
{$ENDREGION}

type
  TCase = record
    Line: Integer;
    Given: string;
    Expected: string;
  end;

  TSent = record
    Text: string;
    Detail: string;
    DetailType: string;
  end;

{ the folder of this test's sources: the executable is built under out\tests, somewhere below the checkout }
function CasesFile: string;
begin
  var Folder := ExcludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)));
  while Folder <> '' do
  begin
    Result := TPath.Combine(Folder, 'tests/rtl/logrelay/mask-cases.tsv');
    if TFile.Exists(Result) then
      Exit;

    var Above := ExtractFileDir(Folder);
    if Above = Folder then
      Break;

    Folder := Above;
  end;

  Result := '';
end;

function ReadCases: TArray<TCase>;
begin
  Result := nil;
  var FileName := CasesFile;
  if FileName = '' then
    TAssert.Fail('mask-cases.tsv was not found above ' + ParamStr(0));

  var Lines := TFile.ReadAllText(FileName, TEncoding.UTF8).Split([#10]);
  for var I := 0 to High(Lines) do
  begin
    var Line := Lines[I];
    if Line.EndsWith(#13) then
      SetLength(Line, Length(Line) - 1);

    if Line = '' then
      Continue;

    var Tab := Line.IndexOf(#9);
    if Tab < 0 then
      TAssert.Fail(Format('line %d has no tab', [I + 1]));

    var One: TCase;
    One.Line := I + 1;
    One.Given := Line.Substring(0, Tab);
    One.Expected := Line.Substring(Tab + 1);
    Result := Result + [One];
  end;
end;

{ TLogRelayMaskTests }

procedure TLogRelayMaskTests.Cases_OfEveryClient;
begin
  var Cases := ReadCases;
  AssertTrue('cases: ' + Length(Cases).ToString, Length(Cases) >= 28);
  var Wrong := '';
  for var One in Cases do
  begin
    var Got := TLogRelay.MaskText(One.Given);
    if Got <> One.Expected then
      Wrong := Wrong + Format('line %d: "%s" gave "%s", expected "%s"'#10, [One.Line, One.Given, Got, One.Expected]);
  end;

  AssertEquals('', Wrong);
end;

procedure TLogRelayMaskTests.Cases_MaskedTwiceAreTheSame;
begin
  for var One in ReadCases do
    AssertEquals('line ' + One.Line.ToString, One.Expected, TLogRelay.MaskText(One.Expected));
end;

procedure TLogRelayMaskTests.Text_WithNothingToMaskIsTheSameString;
begin
  AssertEquals('', TLogRelay.MaskText(''));
  var Plain := 'order ' + IntToStr(12345) + ' took 250 ms';
  var Got := TLogRelay.MaskText(Plain);
  AssertEquals(Plain, Got);
  AssertTrue('no copy was made', Pointer(Plain) = Pointer(Got));
end;

procedure TLogRelayMaskTests.Rules_AtTheirEdges;

  procedure Check(const AGiven, AExpected: string);
  begin
    AssertEquals(AGiven, AExpected, TLogRelay.MaskText(AGiven));
  end;

begin
  { a token has three parts of five or more }
  Check('eyJabcde.fghij.klmno', '****');
  Check('eyJabcd.fghij.klmno', 'eyJabcd.fghij.klmno');
  Check('eyJabcde.fghij.klmn', 'eyJabcde.fghij.klmn');
  Check('eyJeyJeyJabcde.fghij.klmno!', '****!');
  Check('xeyJabcde.fghij.klmno.more', 'x****.more');

  { the scheme is a word of its own, its value eight or more }
  Check('BEARER abcdefgh', 'BEARER ****');
  Check('bearer abcdefg', 'bearer abcdefg');
  Check('xbearer abcdefgh', 'xbearer abcdefgh');
  Check('(basic'#9#13#10'abc/def+gh==)', '(basic'#9#13#10'****)');
  Check('bearer abcdefgh basic abcdefgh', 'bearer **** basic ****');
  { = is of the value, and so is the word after it }
  Check('bearer abcdefgh=bearer abcdefgh', 'bearer **** abcdefgh');

  { the name may go on, the value may be quoted }
  Check('Password_Hash = abc', 'Password_Hash = ****');
  Check('mytokens:x y', 'mytokens:**** y');
  Check('api-key=1;apikey=2;api_key=3;api key=4', 'api-key=****;apikey=****;api_key=****;api key=4');
  Check('access-key: a, private_key: b, credentials=c}', 'access-key: ****, private_key: ****, credentials=****}');
  Check('"pwd" : "a""b"', '"pwd" : "****""b"');
  Check('pwd="unclosed', 'pwd="****');
  Check('pwd=""', 'pwd="****"');
  Check('pwd=''''', 'pwd=''****''');
  Check('pwd=', 'pwd=');
  Check('pwd=,x', 'pwd=,x');
  Check('pwdpwdpwd=1 secret', 'pwdpwdpwd=**** secret');
  Check('token'#10'='#10'"a'#10'b" token=''c d'' e', 'token'#10'='#10'"****" token=''****'' e');
  Check('passwd=한글 값', 'passwd=**** 값');

  { the first character of an address stays }
  Check('x@y.z', 'x***@y.z');
  Check('x@y', 'x@y');
  Check('x@y..z', 'x@y..z');
  Check('a.b+c%d@e-f.g.h.', 'a***@e-f.g.h.');
  Check('a@b@c.de', 'a@b***@c.de');
  Check('한a@b.c글', '한a***@b.c글');

  { numbers: not inside longer ones }
  Check('900101-1234567', '900101-1******');
  Check('900101-9234567', '900101-9234567');
  Check('900101-0234567', '900101-0234567');
  Check('1900101-1234567', '1900101-1234567');
  Check('900101-12345678', '900101-12345678');
  Check('1234 5678-9012 3456', '**** **** **** 3456');
  Check('1234-5678-9012-34567', '1234-5678-9012-34567');
  Check('010-123-4567', '010-****-4567');
  Check('0101234567', '010****4567');
  Check('010 1234 5678', '010 **** 5678');
  Check('012-1234-5678', '012-1234-5678');
  Check('019-12-5678', '019-12-5678');
  Check('a01612345678b', 'a016****5678b');
end;

procedure TLogRelayMaskTests.Rules_FoldAndSpaceAsTheReference;
begin
  { U+212A K, U+017F ſ, U+0130 İ, U+0131 ı }
  AssertEquals('to'#$212A'en=****', TLogRelay.MaskText('to'#$212A'en=abc'));
  AssertEquals('pa'#$017F#$017F'word=****', TLogRelay.MaskText('pa'#$017F#$017F'word=abc'));
  AssertEquals('ba'#$017F#$0131'c ****', TLogRelay.MaskText('ba'#$017F#$0131'c abcdefgh'));
  AssertEquals('ap'#$0130'key=****', TLogRelay.MaskText('ap'#$0130'key=abc'));
  { they are letters, so no word starts after them }
  AssertEquals(#$212A'bearer abcdefgh', TLogRelay.MaskText(#$212A'bearer abcdefgh'));
  { but not to the rules that are case sensitive }
  AssertEquals(#$212A'a***@b.c', TLogRelay.MaskText(#$212A'a@b.c'));

  { blanks: U+00A0, U+3000, U+2028, U+001F }
  AssertEquals('pwd'#$A0':'#$3000'**** x', TLogRelay.MaskText('pwd'#$A0':'#$3000'abc x'));
  AssertEquals('pwd=****'#$2028'x', TLogRelay.MaskText('pwd=abc'#$2028'x'));
  AssertEquals('bearer'#$1F'****', TLogRelay.MaskText('bearer'#$1F'abcdefgh'));
  { U+200B is none }
  AssertEquals('pwd'#$200B'=abc', TLogRelay.MaskText('pwd'#$200B'=abc'));
end;

procedure TLogRelayMaskTests.Rules_NumbersNextToEachOther;
begin
  AssertEquals('900101-1****** 900101-2******', TLogRelay.MaskText('900101-1234567 900101-2234567'));
  AssertEquals('010-****-2222,010-****-4444,010-****-6666',
    TLogRelay.MaskText('010-1111-2222,010-3333-4444,010-5555-6666'));
  AssertEquals('****-****-****-3456,****-****-****-4321', TLogRelay.MaskText('1234-5678-9012-3456,8765-4321-8765-4321'));
  { with a blank between them: the end of one and the start of the other are not a number of their own (they were,
    when a match took the character after it and the rules ran twice) }
  AssertEquals('****-****-****-3456 ****-****-****-4321', TLogRelay.MaskText('1234-5678-9012-3456 8765-4321-8765-4321'));
  AssertEquals('**** **** **** 3456 **** **** **** 4321', TLogRelay.MaskText('1234 5678 9012 3456 8765 4321 8765 4321'));
  { three in a row with one character between, in one pass }
  AssertEquals('900101-1******,900101-1******,900101-1******',
    TLogRelay.MaskText('900101-1234567,900101-1234567,900101-1234567'));
  { U+1F600, two of ours, between them: the number after it starts at once, and it is the first four groups }
  AssertEquals('****-****-****-8654'#$D83D#$DE00'****-****-****-9544-4675',
    TLogRelay.MaskText('5593-5722-1228-8654'#$D83D#$DE00'9241-9302-3275-9544-4675'));
end;

procedure TLogRelayMaskTests.Text_LongAndHostileTakesNoTime;

  function Repeated(const APiece: string; ALength: Integer): string;
  begin
    var Builder := TStringBuilder.Create(ALength + Length(APiece));
    try
      while Builder.Length < ALength do
        Builder.Append(APiece);

      Result := Builder.ToString;
    finally
      Builder.Free;
    end;
  end;

const
  { each would take minutes with a scan that starts again from every name }
  PIECES: array[0..7] of string = ('pwd', 'eyJ', 'a', 'bearer ', 'token_', 'a@', '0', 'password="x" 900101-1234567 ');
begin
  for var Piece in PIECES do
  begin
    var Long := Repeated(Piece, 1024 * 1024);
    var Started := GetTickCount64;
    var Got := TLogRelay.MaskText(Long);
    var Took := GetTickCount64 - Started;
    AssertTrue(Format('"%s": %d ms', [Piece, Took]), Took < 2000);
    AssertTrue('"' + Piece + '": something came back', Got <> '');
  end;
end;

procedure TLogRelayMaskTests.Switch_OfTheEnvironment;
const
  ON_VALUES: array[0..7] of string = ('1', 'true', 'on', 'yes', 'TRUE', 'On', 'YES', ' 1 ');
  OFF_VALUES: array[0..7] of string = ('', '0', 'false', 'off', 'no', '2', 'y', 'enable');
begin
  for var Value in ON_VALUES do
    AssertTrue('"' + Value + '"', TLogRelayOptions.IsMaskOn(Value));

  for var Value in OFF_VALUES do
    AssertFalse('"' + Value + '"', TLogRelayOptions.IsMaskOn(Value));

  AssertFalse('off by default', TLogRelayOptions.Default.Mask);
  var Parsed: TLogRelayOptions;
  AssertTrue(TLogRelayOptions.TryParse('udp://host:1', Parsed));
  AssertFalse('a target says nothing of it', Parsed.Mask);
end;

{ TLogRelayPathTests }

var
  PipeSerial: Integer;

{ a viewer of the test's own: what the relay really sends }
function Relayed(const AOptions: TLogRelayOptions; const APipeName: string; AEntries: Integer;
  const AWrite: TProc): TArray<TSent>;
var
  Gate: TCriticalSection;
  Got: TArray<TSent>;
begin
  Got := nil;
  Gate := TCriticalSection.Create;
  var Server := TIpcPipeServer.Create(APipeName);
  try
    Server.OnMessage := procedure(const AConnId: UInt64; const AData: TBytes)
      begin
        var Parsed := TJsonBaseObject.Parse(IpcBytesToText(AData));
        try
          var Batch := Parsed as TJsonObject;
          if Batch.S['type'] <> 'batch' then
            Exit;

          var Items := Batch.A['items'];
          Gate.Enter;
          try
            for var I := 0 to Items.Count - 1 do
            begin
              var One: TSent;
              One.Text := Items.O[I].S['text'];
              One.Detail := Items.O[I].S['detail'];
              One.DetailType := Items.O[I].S['detailType'];
              Got := Got + [One];
            end;
          finally
            Gate.Leave;
          end;
        finally
          Parsed.Free;
        end;
      end;
    Server.Start;

    TLogRelay.Install('LogRelayTest', AOptions);
    try
      AWrite();
      var Ends := GetTickCount64 + 10000;
      while GetTickCount64 < Ends do
      begin
        Gate.Enter;
        try
          if Length(Got) >= AEntries then
            Break;
        finally
          Gate.Leave;
        end;

        Sleep(20);
      end;
    finally
      TLogRelay.Uninstall;
    end;
  finally
    Server.Free;
    Gate.Free;
  end;

  Result := Got;
end;

function NewPipeName: string;
begin
  Inc(PipeSerial);
  Result := Format('lumi.test.logrelay.%d.%d', [GetCurrentProcessId, PipeSerial]);
end;

function OptionsFor(const APipeName: string; AMask: Boolean): TLogRelayOptions;
begin
  Result := TLogRelayOptions.Default;
  Result.PipeName := APipeName;
  Result.Mask := AMask;
end;

const
  { bytes whose base64 reads as a phone number }
  BYTES_AS_TEXT = 'a01012345678bcde';

procedure WriteThree;
begin
  TLog.Instance.Info('login password=hunter2 from kim@example.com', 'auth');
  TLog.Instance.LogDetail('request', '{"token":"abc.def","phone":"010-1234-5678"}', llInfo, 'http', 'json');
  TLog.Instance.LogBytes('bytes password=hunter2', TNetEncoding.Base64.DecodeStringToBytes(BYTES_AS_TEXT), llInfo, 'raw');
end;

procedure TLogRelayPathTests.TearDown;
begin
  TLogRelay.Uninstall;
  SetEnvironmentVariable('LUMI_LOG_MASK', nil);
  SetEnvironmentVariable('LUMI_LOG_RELAY', nil);
end;

procedure TLogRelayPathTests.Off_SendsWhatWasWritten;
begin
  var Name := NewPipeName;
  var Sent := Relayed(OptionsFor(Name, False), Name, 3, WriteThree);
  AssertEquals('entries', 3, Length(Sent));
  AssertEquals('login password=hunter2 from kim@example.com', Sent[0].Text);
  AssertEquals('{"token":"abc.def","phone":"010-1234-5678"}', Sent[1].Detail);
  AssertEquals('bytes password=hunter2', Sent[2].Text);
end;

procedure TLogRelayPathTests.On_MasksTextAndDetailButNotBytes;
begin
  var Name := NewPipeName;
  var Sent := Relayed(OptionsFor(Name, True), Name, 3, WriteThree);
  AssertEquals('entries', 3, Length(Sent));
  AssertEquals('login password=**** from k***@example.com', Sent[0].Text);
  AssertEquals('request', Sent[1].Text);
  AssertEquals('{"token":"****","phone":"010-****-5678"}', Sent[1].Detail);
  AssertEquals('json', Sent[1].DetailType);

  { the text of an entry with bytes is masked, the bytes (base64) are as they were }
  AssertEquals('bytes password=****', Sent[2].Text);
  AssertEquals('binary', Sent[2].DetailType);
  AssertEquals(BYTES_AS_TEXT, Sent[2].Detail);
  AssertEquals('a text of the same letters would be masked', 'a010****5678bcde', TLogRelay.MaskText(BYTES_AS_TEXT));
end;

procedure TLogRelayPathTests.Environment_TurnsItOn;
begin
  SetEnvironmentVariable('LUMI_LOG_MASK', 'Yes');
  var Name := NewPipeName;
  var Sent := Relayed(OptionsFor(Name, False), Name, 3, WriteThree);
  AssertEquals('entries', 3, Length(Sent));
  AssertEquals('login password=**** from k***@example.com', Sent[0].Text);

  { a value that does not say so leaves it off }
  SetEnvironmentVariable('LUMI_LOG_MASK', '0');
  Name := NewPipeName;
  Sent := Relayed(OptionsFor(Name, False), Name, 3, WriteThree);
  AssertEquals('entries', 3, Length(Sent));
  AssertEquals('login password=hunter2 from kim@example.com', Sent[0].Text);

  { and does not turn off what the program asked for }
  Name := NewPipeName;
  Sent := Relayed(OptionsFor(Name, True), Name, 3, WriteThree);
  AssertEquals('entries', 3, Length(Sent));
  AssertEquals('login password=**** from k***@example.com', Sent[0].Text);
end;

procedure TLogRelayPathTests.Environment_OfTheTargetKeepsTheMask;
begin
  var Name := NewPipeName;
  SetEnvironmentVariable('LUMI_LOG_RELAY', PChar('pipe://' + Name));
  var Sent := Relayed(OptionsFor('lumi.test.logrelay.nobody', True), Name, 3, WriteThree);
  AssertEquals('entries', 3, Length(Sent));
  AssertEquals('login password=**** from k***@example.com', Sent[0].Text);
end;

procedure TLogRelayPathTests.On_MasksBeforeItCuts;
begin
  { the token ends beyond what a message carries }
  var Long := 'x ' + StringOfChar('y', LOG_RELAY_BATCH_CHARS - 20) + ' eyJ' + StringOfChar('a', 40) + '.' +
    StringOfChar('b', 40) + '.' + StringOfChar('c', 40) + ' end';
  var Name := NewPipeName;
  var Sent := Relayed(OptionsFor(Name, True), Name, 1, procedure
    begin
      TLog.Instance.LogDetail('long', Long, llInfo, 'test', 'text');
    end);
  AssertEquals('entries', 1, Length(Sent));
  AssertTrue('the token is not in it', Pos('eyJ', Sent[0].Detail) = 0);
  AssertTrue('its stars are: ' + Copy(Sent[0].Detail, Length(Sent[0].Detail) - 20, 21), Sent[0].Detail.EndsWith(' **** end'));
end;

{$IFDEF MSWINDOWS}
type
  TViewer = TSocket;

{ a viewer on this PC, on a free port; it waits 200 ms for a datagram }
function OpenViewer(out APort: Word): TViewer;
var
  Data: TWSAData;
  Address: TSockAddrIn;
begin
  WSAStartup($0202, Data);
  Result := socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
  FillChar(Address, SizeOf(Address), 0);
  Address.sin_family := AF_INET;
  Address.sin_addr.S_addr := htonl(INADDR_LOOPBACK);
  if bind(Result, PSockAddr(@Address)^, SizeOf(Address)) <> 0 then
    raise Exception.Create('no port to listen on');
  var Size: Integer := SizeOf(Address);
  getsockname(Result, PSockAddr(@Address)^, Size);
  APort := ntohs(Address.sin_port);
  var Wait: Cardinal := 200;
  setsockopt(Result, SOL_SOCKET, SO_RCVTIMEO, PAnsiChar(@Wait), SizeOf(Wait));
end;

function Receive(AViewer: TViewer; const ABytes: TBytes): Integer;
begin
  Result := recv(AViewer, PAnsiChar(@ABytes[0]), Length(ABytes), 0);
end;

procedure CloseViewer(AViewer: TViewer);
begin
  closesocket(AViewer);
  WSACleanup;
end;
{$ELSE}
type
  TViewer = Integer;

function OpenViewer(out APort: Word): TViewer;
var
  Address: TInetSockAddr;
begin
  Result := fpSocket(AF_INET, SOCK_DGRAM, 0);
  FillChar(Address, SizeOf(Address), 0);
  Address.sin_family := AF_INET;
  Address.sin_addr.s_addr := htonl($7F000001);
  if fpBind(Result, @Address, SizeOf(Address)) <> 0 then
    raise Exception.Create('no port to listen on');
  var Size: TSockLen := SizeOf(Address);
  fpGetSockName(Result, @Address, @Size);
  APort := ntohs(Address.sin_port);
  var Wait: array[0..1] of Int64 := [0, 200000];
  fpSetSockOpt(Result, SOL_SOCKET, SO_RCVTIMEO, @Wait, SizeOf(Wait));
end;

function Receive(AViewer: TViewer; const ABytes: TBytes): Integer;
begin
  Result := fpRecv(AViewer, @ABytes[0], Length(ABytes), 0);
end;

procedure CloseViewer(AViewer: TViewer);
begin
  CloseSocket(AViewer);
end;
{$ENDIF}

{ the texts a UDP viewer on this PC gets, until one is ALast }
function RelayedByUdp(AMask: Boolean; const ALast: string; const AWrite: TProc): TArray<string>;
var
  Port: Word;
begin
  Result := nil;
  var Viewer := OpenViewer(Port);
  try
    var Options := TLogRelayOptions.Default;
    Options.Transport := lrtUdp;
    Options.UdpPort := Port;
    Options.Mask := AMask;
    TLogRelay.Install('LogRelayTest', Options);
    try
      AWrite();
      var Ends := GetTickCount64 + 5000;
      while GetTickCount64 < Ends do
      begin
        var Bytes: TBytes;
        SetLength(Bytes, 65536);
        var Got := Receive(Viewer, Bytes);
        if Got <= 0 then
          Continue;

        SetLength(Bytes, Got);
        var Parsed := TJsonBaseObject.Parse(TEncoding.UTF8.GetString(Bytes)) as TJsonObject;
        try
          if Parsed.S['type'] <> 'batch' then
            Continue;

          for var I := 0 to Parsed.A['items'].Count - 1 do
          begin
            Result := Result + [Parsed.A['items'].O[I].S['text']];
            if Result[High(Result)] = ALast then
              Exit;
          end;
        finally
          Parsed.Free;
        end;
      end;
    finally
      TLogRelay.Uninstall;
    end;
  finally
    CloseViewer(Viewer);
  end;
end;

procedure TLogRelayPathTests.Udp_TextBeyondADatagramDoesNotBlock;
begin
  var Sent := RelayedByUdp(False, 'after', procedure
    begin
      TLog.Instance.Info('before', 'test');
      TLog.Instance.Info(StringOfChar('가', 60000), 'test');
      TLog.Instance.Info('after', 'test');
    end);
  AssertEquals('entries', 3, Length(Sent));
  AssertEquals('before', Sent[0]);
  AssertTrue('cut', Sent[1].StartsWith('가가가') and Sent[1].EndsWith('…') and (Length(Sent[1]) < 60000));
  AssertEquals('after', Sent[2]);
end;

procedure TLogRelayPathTests.Udp_CutTextIsMaskedFirst;
begin
  { the cut falls into the token }
  var Token := 'eyJ' + StringOfChar('a', 40) + '.' + StringOfChar('b', 40) + '.' + StringOfChar('c', 40);
  var Sent := RelayedByUdp(True, 'after', procedure
    begin
      TLog.Instance.Info(StringOfChar('가', LOG_RELAY_UDP_CHARS div 4 - 21) + ' ' + Token + ' ' + StringOfChar('나', 60000), 'test');
      TLog.Instance.Info('after', 'test');
    end);
  AssertEquals('entries', 2, Length(Sent));
  AssertTrue('the token is not in it', Pos('eyJ', Sent[0]) = 0);
  AssertTrue('its stars are', Pos(' **** ', Sent[0]) > 0);
end;

procedure TLogRelayPathTests.Udp_PortOutOfRangeIsTheDefault;
begin
  var Parsed: TLogRelayOptions;
  AssertTrue(TLogRelayOptions.TryParse('udp://host:70000', Parsed));
  AssertEquals(LOG_RELAY_UDP_PORT, Integer(Parsed.UdpPort));
  AssertTrue(TLogRelayOptions.TryParse('udp://host:4464', Parsed));
  AssertEquals(4464, Integer(Parsed.UdpPort));
end;

{ the program's end waited a second for a queue nobody empties }
procedure TLogRelayPathTests.Uninstall_WithoutAViewerDoesNotWait;
begin
  TLogRelay.Install('LogRelayTest', OptionsFor(NewPipeName, False));
  TLog.Instance.Info('nobody reads this', 'test');
  Sleep(300);
  var Began := GetTickCount64;
  TLogRelay.Uninstall;
  AssertTrue(Format('%d ms', [GetTickCount64 - Began]), GetTickCount64 - Began < 500);
end;

initialization
  RegisterTest(TLogRelayMaskTests);
  RegisterTest(TLogRelayPathTests);

end.
