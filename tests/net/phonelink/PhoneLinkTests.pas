unit PhoneLinkTests;

{ TPhoneLink against raw sockets on 127.0.0.1, as a phone's browser and as somebody else in the network: what has the
  token gets in, what has not gets nothing and sends nothing; the limits, the names of what is saved, the end of the
  session, the port that stays. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  Net.SocketAPI,
  System.Barcode.Types,
  System.Barcode.Reader,
  Net.PhoneLink,
  BarcodePictures,
  TestChk;
{$ENDREGION}

type
  { the end of the session without waiting a minute for it }
  TShortLink = class(TPhoneLink)
  public
    procedure EndIn(AMilliseconds: Cardinal);
  end;

  TPhoneLinkTests = class(TTestCase)
  strict private
    FLink: TShortLink;
    FInbox: string;
    FPhotos: TArray<TPhonePhoto>;
    FTexts: TArray<string>;
    FPeers: TArray<string>;
    FChanges: Integer;
    FRefuse: Boolean;
    FReply: string;
    FStopInEvent: Boolean;
    FBarcodes: TArray<TPhoneBarcode>;
    procedure BarcodeCame(ASender: TObject; const ABarcode: TPhoneBarcode; var AAccept: Boolean; var AReply: string);
    procedure PhotoReceived(ASender: TObject; const APhoto: TPhonePhoto; var AAccept: Boolean; var AReply: string);
    procedure TextReceived(ASender: TObject; const AText, APeerAddress: string; var AAccept: Boolean;
      var AReply: string);
    procedure Connected(ASender: TObject; const APeerAddress: string);
    procedure Changed(ASender: TObject);
    { the answer to what was sent to the link's port, the main thread going on meanwhile; '' when nothing listens }
    function Ask(const ARequest: TBytes): string; overload;
    function Ask(const AHead: string): string; overload;
    function Get(const APath: string): string;
    function Post(const APath: string; const ABody: TBytes): string;
    function InboxFiles: TArray<string>;
    procedure Pump(AMilliseconds: Integer);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Start_OpensOneAddress;
    procedure Start_NotOnAllAddresses;
    procedure Addresses_ThisPcWhileTesting;
    procedure Page_OnlyWithTheToken;
    procedure Page_SaysWhatIsAllowed;
    procedure Photo_IsReceivedAndSaved;
    procedure Photos_ManyUntilTheLimit;
    procedure Photo_TooLargeIsNotReceived;
    procedure Photo_WithoutTokenIsNotReceived;
    procedure Photo_NotAPhoto;
    procedure Photo_KindsThatAreTaken;
    procedure Photo_KindThatIsNotTaken;
    procedure Photo_NameWithAPath;
    procedure Photo_Refused;
    procedure Text_IsReceived;
    procedure Text_TooLong;
    procedure Text_NotAllowed;
    procedure Offers_AreHandedOut;
    procedure Barcode_IsReadAndNotKept;
    procedure Barcode_SentAgainCountsOnce;
    procedure Barcode_NoneOnThePicture;
    procedure Barcode_OfSeveralThePhoneChooses;
    procedure Barcode_Refused;
    procedure Barcode_NobodyTakesIt;
    procedure Barcode_Typed;
    procedure Barcode_NotAskedFor;
    procedure Barcode_ManyAtOnce;
    procedure Session_Ends;
    procedure Session_EndsWithoutTheMainThread;
    procedure Port_IsKept;
    procedure Stop_Closes;
    procedure Stop_InAnEvent;
    procedure Listening_SettingsStay;
    procedure SentName_HasNoFolders;
  end;

implementation

{$REGION 'uses'}
uses
  Net.Winsock2;
{$ENDREGION}

function Jpeg(ASize: Integer): TBytes;
begin
  SetLength(Result, ASize);
  FillChar(Result[0], ASize, Ord('x'));
  Result[0] := $FF;
  Result[1] := $D8;
  Result[2] := $FF;
  Result[3] := $E0;
end;

{ one response from the port: all there is until its body is whole or the peer ends }
function Talk(APort: Integer; const ARequest: TBytes): string;
var
  Address: TSockAddrIn;
  Bytes, All: TBytes;
begin
  Result := '';
  var Socket := TSocketAPI.NewTcp;
  try
    FillChar(Address, SizeOf(Address), 0);
    Address.sin_family := AF_INET;
    Address.sin_addr.S_addr := htonl(INADDR_LOOPBACK);
    Address.sin_port := htons(Word(APort));
    if TSocketAPI.Connect(Socket, @Address, SizeOf(Address)) <> 0 then
      Exit;

    var Sent := 0;
    while Sent < Length(ARequest) do
    begin
      var Count := TSocketAPI.Send(Socket, ARequest[Sent], Length(ARequest) - Sent);
      if Count <= 0 then
        Break;
      Inc(Sent, Count);
    end;

    All := nil;
    SetLength(Bytes, 65536);
    while TSocketAPI.Readable(Socket, 10000) = 1 do
    begin
      var Count := TSocketAPI.Recv(Socket, Bytes[0], Length(Bytes));
      if Count <= 0 then
        Break;

      All := All + Copy(Bytes, 0, Count);
      var Text := TEncoding.ANSI.GetString(All);
      var HeadEnd := Pos(#13#10#13#10, Text);
      var LengthAt := Pos('content-length:', LowerCase(Text));
      if (HeadEnd > 0) and (LengthAt > 0) and (LengthAt < HeadEnd) then
      begin
        var Value := Copy(Text, LengthAt + 15, 12);
        Value := Trim(Copy(Value, 1, Pos(#13, Value) - 1));
        if Length(All) >= HeadEnd + 3 + StrToInt(Value) then
          Break;
      end;
    end;
    Result := TEncoding.UTF8.GetString(All);
  finally
    TSocketAPI.CloseSocket(Socket);
  end;
end;

{ barcodes one below the other, as a photo }
function PhotoOf(const ATexts: TArray<string>): TBytes;
begin
  var Page: TGray;
  Page.Fill(900, 60 + 300 * Length(ATexts));
  for var I := 0 to High(ATexts) do
    Page.Put(DrawnText(if Length(ATexts[I]) = 12 then bcsEan13 else bcsQrcode, ATexts[I]), 40, 40 + 300 * I);
  Result := JpegOf(Page.AsBgra, Page.Width, Page.Height);
end;

{ TShortLink }

procedure TShortLink.EndIn(AMilliseconds: Cardinal);
begin
  ShortenSession(AMilliseconds);
end;

{ TPhoneLinkTests }

procedure TPhoneLinkTests.SetUp;
begin
  FInbox := ExtractFilePath(ParamStr(0)) + 'inbox';
  for var Name in InboxFiles do
    System.SysUtils.DeleteFile(FInbox + '\' + Name);

  FPhotos := nil;
  FTexts := nil;
  FPeers := nil;
  FChanges := 0;
  FRefuse := False;
  FReply := '';
  FStopInEvent := False;
  FBarcodes := nil;

  FLink := TShortLink.Create(nil);
  FLink.Host := '127.0.0.1';
  FLink.OnPhotoReceived := PhotoReceived;
  FLink.OnTextReceived := TextReceived;
  FLink.OnConnected := Connected;
  FLink.OnBarcode := BarcodeCame;
  FLink.OnChange := Changed;
end;

procedure TPhoneLinkTests.TearDown;
begin
  FreeAndNil(FLink);
end;

procedure TPhoneLinkTests.PhotoReceived(ASender: TObject; const APhoto: TPhonePhoto; var AAccept: Boolean;
  var AReply: string);
begin
  FPhotos := FPhotos + [APhoto];
  AAccept := not FRefuse;
  AReply := FReply;
  if FStopInEvent then
    FLink.Stop;
end;

procedure TPhoneLinkTests.TextReceived(ASender: TObject; const AText, APeerAddress: string; var AAccept: Boolean;
  var AReply: string);
begin
  FTexts := FTexts + [AText];
  AAccept := not FRefuse;
  AReply := FReply;
end;

procedure TPhoneLinkTests.Connected(ASender: TObject; const APeerAddress: string);
begin
  FPeers := FPeers + [APeerAddress];
end;

procedure TPhoneLinkTests.Changed(ASender: TObject);
begin
  Inc(FChanges);
end;

function TPhoneLinkTests.Ask(const ARequest: TBytes): string;
var
  Answer: string;
  Port: Integer;
begin
  Port := FLink.ActivePort;
  if Port = 0 then
    Port := FLink.PreferredPort;

  var Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      Answer := Talk(Port, ARequest);
    end);
  Worker.FreeOnTerminate := False;
  Worker.Start;
  while not Worker.Finished do
    CheckSynchronize(5);
  Worker.Free;
  CheckSynchronize(0);
  Result := Answer;
end;

function TPhoneLinkTests.Ask(const AHead: string): string;
begin
  Result := Ask(TEncoding.ASCII.GetBytes(AHead));
end;

function TPhoneLinkTests.Get(const APath: string): string;
begin
  Result := Ask(Format('GET %s HTTP/1.1'#13#10'Host: 127.0.0.1:%d'#13#10'Connection: close'#13#10#13#10,
    [APath, FLink.PreferredPort]));
end;

function TPhoneLinkTests.Post(const APath: string; const ABody: TBytes): string;
begin
  Result := Ask(TEncoding.ASCII.GetBytes(Format('POST %s HTTP/1.1'#13#10'Host: 127.0.0.1:%d'#13#10
    + 'Content-Type: application/octet-stream'#13#10'Content-Length: %d'#13#10'Connection: close'#13#10#13#10,
    [APath, FLink.PreferredPort, Length(ABody)])) + ABody);
end;

function TPhoneLinkTests.InboxFiles: TArray<string>;
var
  Found: TSearchRec;
begin
  Result := nil;
  if FindFirst(FInbox + '\*', faAnyFile, Found) = 0 then
  begin
    repeat
      if Found.Attr and faDirectory = 0 then
        Result := Result + [Found.Name];
    until FindNext(Found) <> 0;
    System.SysUtils.FindClose(Found);
  end;
end;

procedure TPhoneLinkTests.Pump(AMilliseconds: Integer);
begin
  var Until_ := GetTickCount64 + UInt64(AMilliseconds);
  repeat
    CheckSynchronize(10);
  until GetTickCount64 >= Until_;
end;

procedure TPhoneLinkTests.Start_OpensOneAddress;
begin
  Chk.IsFalse(FLink.Active, 'off until Start');
  Chk.AreEqual('', FLink.Url, 'no address before');
  FLink.Start;
  Chk.IsTrue(FLink.Active, 'listening');
  Chk.IsTrue((FLink.ActivePort >= PhoneLinkFirstPort) and (FLink.ActivePort <= PhoneLinkLastPort),
    Format('a port of the range (%d)', [FLink.ActivePort]));
  Chk.AreEqual(32, Length(FLink.Token), '128 bits in hex');
  Chk.AreEqual(Format('http://127.0.0.1:%d/%s', [FLink.ActivePort, FLink.Token]), FLink.Url, 'the address');
  Chk.IsTrue(FChanges > 0, 'told that it changed');

  var First := FLink.Token;
  FLink.Stop;
  FLink.Start;
  Chk.AreNotEqual(First, FLink.Token, 'a new token each time');
end;

procedure TPhoneLinkTests.Start_NotOnAllAddresses;
begin
  FLink.Host := '0.0.0.0';
  Chk.WillRaise(
    procedure
    begin
      FLink.Start;
    end, EPhoneLinkError, 'all addresses');
  Chk.IsFalse(FLink.Active, 'not listening');
end;

procedure TPhoneLinkTests.Addresses_ThisPcWhileTesting;
begin
  Chk.AreEqual('127.0.0.1', string.Join(',', PhoneLinkAddresses), 'no address of the network');
end;

procedure TPhoneLinkTests.Page_OnlyWithTheToken;
begin
  FLink.Start;
  var Page := Get('/' + FLink.Token);
  Chk.Contains(Page, 'HTTP/1.1 200', 'with the token');
  Chk.Contains(Page, '<!DOCTYPE html>', 'the page');
  Chk.Contains(LowerCase(Page), 'content-security-policy:', 'what the page may load');
  Chk.AreEqual(1, Length(FPeers), 'a phone came');
  Chk.AreEqual('127.0.0.1', FPeers[0], 'its address');
  Chk.IsTrue(FLink.PhoneConnected, 'noted');

  Chk.Contains(Get('/'), 'HTTP/1.1 404', 'without a token');
  Chk.Contains(Get('/' + StringOfChar('0', 32)), 'HTTP/1.1 404', 'with another token');
  Chk.Contains(Get('/' + FLink.Token + 'x'), 'HTTP/1.1 404', 'with more than the token');
  Chk.Contains(Get('/' + Copy(FLink.Token, 1, 31)), 'HTTP/1.1 404', 'with less than the token');
  Chk.Contains(Get('/' + FLink.Token + '/other'), 'HTTP/1.1 404', 'a path that is not there');
  Chk.IsFalse(Pos('<!DOCTYPE', Get('/')) > 0, 'no page without the token');

  var Elsewhere := Ask(Format('GET /%s HTTP/1.1'#13#10'Host: phone.example:%d'#13#10#13#10,
    [FLink.Token, FLink.ActivePort]));
  Chk.Contains(Elsewhere, 'HTTP/1.1 404', 'under another name of the host');
  Chk.AreEqual(1, Length(FPeers), 'nobody else came');
end;

procedure TPhoneLinkTests.Page_SaysWhatIsAllowed;
begin
  FLink.Title := 'Receipts </script>';
  FLink.Accepts := [plaPhotos];
  FLink.PhotoMaxSide := 1600;
  FLink.Start;
  var Page := Get('/' + FLink.Token);
  Chk.Contains(Page, '"photos":true', 'photos');
  Chk.Contains(Page, '"text":false', 'no text');
  Chk.Contains(Page, '"maxSide":1600', 'the size');
  Chk.Contains(Page, '"title":"Receipts \u003C/script\u003E"', 'the title cannot end the script');
end;

procedure TPhoneLinkTests.Photo_IsReceivedAndSaved;
begin
  FLink.SaveFolder := FInbox;
  FReply := 'kept as no. 7';
  FLink.Start;
  var Sent := Jpeg(300000);
  var Answer := Post('/' + FLink.Token + '/photo', Sent);
  Chk.Contains(Answer, 'HTTP/1.1 200', 'status');
  Chk.Contains(Answer, '"code":"received"', 'the code');
  Chk.Contains(Answer, 'kept as no. 7', 'what the application says');

  Chk.AreEqual(1, Length(FPhotos), 'the event');
  Chk.AreEqual(300000, Length(FPhotos[0].Content), 'all of it');
  Chk.IsTrue(FPhotos[0].Format = ppfJpeg, 'what it is');
  Chk.AreEqual('.jpg', FPhotos[0].Extension, 'its extension');
  Chk.AreEqual('127.0.0.1', FPhotos[0].PeerAddress, 'who sent it');
  Chk.AreEqual(1, FLink.PhotosReceived, 'counted');

  var Files := InboxFiles;
  Chk.AreEqual(1, Length(Files), 'one file');
  Chk.AreEqual(FInbox + '\' + Files[0], FPhotos[0].FileName, 'where it is');
  Chk.IsTrue(Files[0].StartsWith('phone-') and Files[0].EndsWith('.jpg'), 'a name made here: ' + Files[0]);
end;

procedure TPhoneLinkTests.Photos_ManyUntilTheLimit;
begin
  FLink.SaveFolder := FInbox;
  FLink.MaxPhotos := 3;
  FLink.Start;
  for var I := 1 to 3 do
    Chk.Contains(Post('/' + FLink.Token + '/photo', Jpeg(1000 * I)), 'HTTP/1.1 200', Format('photo %d', [I]));
  Chk.AreEqual(3, Length(InboxFiles), 'three files');

  { the fourth says it is 5 MB and sends none of it: it is told before }
  var Answer := Ask(Format('POST /%s/photo HTTP/1.1'#13#10'Host: 127.0.0.1:%d'#13#10'Content-Length: 5000000'#13#10#13#10,
    [FLink.Token, FLink.ActivePort]));
  Chk.Contains(Answer, 'HTTP/1.1 429', 'one too many');
  Chk.Contains(Answer, 'limit', 'why');
  Chk.AreEqual(3, Length(FPhotos), 'no event for it');
  Chk.AreEqual(3, FLink.PhotosReceived, 'counted');
end;

procedure TPhoneLinkTests.Photo_TooLargeIsNotReceived;
begin
  FLink.MaxPhotoSize := 100000;
  FLink.Start;
  var Answer := Ask(Format('POST /%s/photo HTTP/1.1'#13#10'Host: 127.0.0.1:%d'#13#10'Content-Length: 100001'#13#10#13#10,
    [FLink.Token, FLink.ActivePort]));
  Chk.Contains(Answer, 'HTTP/1.1 413', 'refused by its length, before its body');
  Chk.Contains(Post('/' + FLink.Token + '/photo', Jpeg(100000)), 'HTTP/1.1 200', 'the largest that is allowed');

  var Chunked := Ask(Format('POST /%s/photo HTTP/1.1'#13#10'Host: 127.0.0.1:%d'#13#10'Transfer-Encoding: chunked'#13#10#13#10,
    [FLink.Token, FLink.ActivePort]));
  Chk.Contains(Chunked, 'HTTP/1.1 411', 'a body of no known length');
  Chk.AreEqual(1, Length(FPhotos), 'one event');
end;

procedure TPhoneLinkTests.Photo_WithoutTokenIsNotReceived;
begin
  FLink.SaveFolder := FInbox;
  FLink.Start;
  { the head alone: the answer comes without the 10 MB }
  var Answer := Ask(Format('POST /%s/photo HTTP/1.1'#13#10'Host: 127.0.0.1:%d'#13#10'Content-Length: 10000000'#13#10#13#10,
    [StringOfChar('a', 32), FLink.ActivePort]));
  Chk.Contains(Answer, 'HTTP/1.1 404', 'refused before the body');
  Chk.Contains(Post('/photo', Jpeg(1000)), 'HTTP/1.1 404', 'no token at all');
  Chk.Contains(Post('/' + FLink.Token, Jpeg(1000)), 'HTTP/1.1 404', 'sent to the page');
  Chk.AreEqual(0, Length(FPhotos), 'no event');
  Chk.AreEqual(0, Length(InboxFiles), 'no file');
end;

procedure TPhoneLinkTests.Photo_NotAPhoto;
begin
  FLink.SaveFolder := FInbox;
  FLink.Start;
  var Answer := Post('/' + FLink.Token + '/photo', TEncoding.ASCII.GetBytes('MZ this is a program'));
  Chk.Contains(Answer, 'HTTP/1.1 415', 'by its bytes');
  Chk.Contains(Answer, 'not-a-photo', 'why');
  Chk.AreEqual(0, Length(FPhotos), 'no event');
  Chk.AreEqual(0, Length(InboxFiles), 'no file');

  { a kind that is known but not wanted }
  FLink.Stop;
  FLink.PhotoFormats := [ppfPng];
  FLink.Start;
  Chk.Contains(Post('/' + FLink.Token + '/photo', Jpeg(1000)), 'HTTP/1.1 415', 'a JPEG when only PNG is taken');
end;

{ '#' and two hexadecimal digits are a byte, the rest its letters }
function Bytes(const AText: string): TBytes;
begin
  Result := nil;
  var I := 1;
  while I <= Length(AText) do
    if AText[I] = '#' then
    begin
      Result := Result + [Byte(StrToInt('$' + Copy(AText, I + 1, 2)))];
      Inc(I, 3);
    end
    else
    begin
      Result := Result + [Byte(Ord(AText[I]))];
      Inc(I);
    end;
end;

{ HEIF and AVIF are one kind of file to the decoder of Windows: both are taken, whichever brand comes first }
procedure TPhoneLinkTests.Photo_KindsThatAreTaken;
const
  Kinds: array[0..7] of array[0..1] of string = (
    ('.jpg', '#FF#D8#FF#E0#00#10JFIF#00'),
    ('.png', '#89PNG#0D#0A#1A#0A#00#00#00#0DIHDR'),
    ('.webp', 'RIFF#24#00#00#00WEBPVP8 '),
    ('.heic', '#00#00#00#18ftypheic#00#00#00#00mif1heic'),
    ('.heic', '#00#00#00#18ftypmif1#00#00#00#00mif1heic'),
    ('.heic', '#00#00#00#14ftypmsf1#00#00#00#00hevc'),
    ('.avif', '#00#00#00#18ftypmif1#00#00#00#00mif1avif'),
    ('.avif', '#00#00#00#18ftypavif#00#00#00#00mif1miaf'));
begin
  FLink.Start;
  for var I := 0 to High(Kinds) do
  begin
    Chk.Contains(Post('/' + FLink.Token + '/photo', Bytes(Kinds[I, 1])), 'HTTP/1.1 200', Kinds[I, 1]);
    Chk.AreEqual(I + 1, Length(FPhotos), 'the event');
    Chk.AreEqual(Kinds[I, 0], FPhotos[I].Extension, Kinds[I, 1]);
  end;
end;

{ a picture is not said to be none: the phone is told that it is the format }
procedure TPhoneLinkTests.Photo_KindThatIsNotTaken;
begin
  FLink.Start;
  var Answer := Post('/' + FLink.Token + '/photo', Bytes('GIF89a#01#00#01#00'));
  Chk.Contains(Answer, 'HTTP/1.1 415', 'a kind that phones do not make');
  Chk.Contains(Answer, 'photo-format', 'why');
  Chk.Contains(Get('/' + FLink.Token), '''photo-format'':', 'the page has words for it');

  FLink.Stop;
  FLink.PhotoFormats := [ppfJpeg, ppfPng];
  FLink.Start;
  Answer := Post('/' + FLink.Token + '/photo', Bytes('#00#00#00#18ftypheic#00#00#00#00mif1heic'));
  Chk.Contains(Answer, 'HTTP/1.1 415', 'a kind that is switched off');
  Chk.Contains(Answer, 'photo-format', 'why');
  Chk.AreEqual(0, Length(FPhotos), 'no event');
end;

procedure TPhoneLinkTests.Photo_NameWithAPath;
begin
  FLink.SaveFolder := FInbox;
  FLink.Start;
  var Answer := Post('/' + FLink.Token + '/photo?name=..%2F..%5C..%2Fevil.exe', Jpeg(1000));
  Chk.Contains(Answer, 'HTTP/1.1 200', 'taken');
  Chk.AreEqual(1, Length(FPhotos), 'the event');
  Chk.AreEqual('evil.exe', FPhotos[0].SentName, 'the name without its folders');

  var Files := InboxFiles;
  Chk.AreEqual(1, Length(Files), 'one file, in the folder');
  Chk.IsTrue(Files[0].StartsWith('phone-') and Files[0].EndsWith('.jpg'), 'under a name made here: ' + Files[0]);
  Chk.AreEqual(LowerCase(FInbox), LowerCase(ExcludeTrailingPathDelimiter(ExtractFilePath(FPhotos[0].FileName))),
    'nowhere else');
  Chk.IsFalse(FileExists(ExtractFilePath(ParamStr(0)) + 'evil.exe'), 'nothing beside the folder');
  Chk.IsFalse(FileExists(ExtractFilePath(ParamStr(0)) + '..\evil.exe'), 'nothing above it');
end;

procedure TPhoneLinkTests.Photo_Refused;
begin
  FLink.SaveFolder := FInbox;
  FLink.MaxPhotos := 1;
  FRefuse := True;
  FReply := 'not a receipt';
  FLink.Start;
  var Answer := Post('/' + FLink.Token + '/photo', Jpeg(1000));
  Chk.Contains(Answer, 'HTTP/1.1 422', 'the application refused it');
  Chk.Contains(Answer, 'not a receipt', 'its words');
  Chk.AreEqual(0, Length(InboxFiles), 'the file is gone');
  Chk.AreEqual(0, FLink.PhotosReceived, 'not counted');

  FRefuse := False;
  Chk.Contains(Post('/' + FLink.Token + '/photo', Jpeg(1000)), 'HTTP/1.1 200', 'its place is free again');
end;

procedure TPhoneLinkTests.Text_IsReceived;
begin
  FReply := '2건';
  FLink.Start;
  var Sent := 'card 12,000 won'#10'가맹점 한글';
  var Answer := Post('/' + FLink.Token + '/text', TEncoding.UTF8.GetBytes(Sent));
  Chk.Contains(Answer, 'HTTP/1.1 200', 'status');
  Chk.Contains(Answer, '2건', 'what the application says');
  Chk.AreEqual(1, Length(FTexts), 'the event');
  Chk.AreEqual(Sent, FTexts[0], 'the text');
  Chk.AreEqual(1, FLink.TextsReceived, 'counted');

  { sent as a form is sent, by a client that does not say what it is }
  Answer := Ask(TEncoding.ASCII.GetBytes(Format('POST /%s/text HTTP/1.1'#13#10'Host: 127.0.0.1:%d'#13#10
    + 'Content-Type: application/x-www-form-urlencoded'#13#10'Content-Length: 5'#13#10#13#10'hello',
    [FLink.Token, FLink.ActivePort])));
  Chk.Contains(Answer, 'HTTP/1.1 200', 'as a form');
  Chk.AreEqual('hello', FTexts[1], 'as it came');

  Chk.Contains(Post('/' + FLink.Token + '/text', nil), 'HTTP/1.1 415', 'nothing');
  Chk.Contains(Post('/' + FLink.Token + '/text', [65, 0, 66]), 'HTTP/1.1 415', 'not text');
end;

procedure TPhoneLinkTests.Text_TooLong;
begin
  FLink.MaxTextSize := 1000;
  FLink.MaxTexts := 2;
  FLink.Start;
  var Answer := Ask(Format('POST /%s/text HTTP/1.1'#13#10'Host: 127.0.0.1:%d'#13#10'Content-Length: 1001'#13#10#13#10,
    [FLink.Token, FLink.ActivePort]));
  Chk.Contains(Answer, 'HTTP/1.1 413', 'too long, before its body');
  Chk.AreEqual(0, Length(FTexts), 'no event');

  var Text := TEncoding.ASCII.GetBytes(StringOfChar('a', 1000));
  Chk.Contains(Post('/' + FLink.Token + '/text', Text), 'HTTP/1.1 200', 'the longest');
  Chk.Contains(Post('/' + FLink.Token + '/text', Text), 'HTTP/1.1 200', 'the second');
  Chk.Contains(Post('/' + FLink.Token + '/text', Text), 'HTTP/1.1 429', 'one too many');
end;

procedure TPhoneLinkTests.Text_NotAllowed;
begin
  FLink.Accepts := [plaPhotos];
  FLink.Start;
  Chk.Contains(Post('/' + FLink.Token + '/text', TEncoding.ASCII.GetBytes('hello')), 'HTTP/1.1 404', 'text is not taken');
  Chk.AreEqual(0, Length(FTexts), 'no event');
end;

procedure TPhoneLinkTests.Offers_AreHandedOut;
begin
  var FileName := ExtractFilePath(ParamStr(0)) + 'offered.bin';
  var Content := TFileStream.Create(FileName, fmCreate);
  try
    var Bytes := TEncoding.ASCII.GetBytes('the offered file');
    Content.WriteBuffer(Bytes[0], Length(Bytes));
  finally
    Content.Free;
  end;

  FLink.Start;
  Chk.Contains(Get('/' + FLink.Token + '/offers'), '[]', 'nothing is handed out by itself');

  var TextId := FLink.OfferText('account 123-45 <b>', 'Account');
  var FileId := FLink.OfferFile(FileName, 'report.pdf');
  var Listed := Get('/' + FLink.Token + '/offers');
  Chk.Contains(Listed, '"kind":"text","text":"account 123-45 \u003Cb\u003E"', 'the text');
  Chk.Contains(Listed, '"name":"report.pdf","kind":"file","size":16', 'the file under its name');
  Chk.IsFalse(Pos('offered.bin', Listed) > 0, 'not where it is on this PC');

  var Sent := Get(Format('/%s/file/%d', [FLink.Token, FileId]));
  Chk.Contains(Sent, 'HTTP/1.1 200', 'the file');
  Chk.Contains(Sent, 'the offered file', 'its content');
  Chk.Contains(Sent, 'report.pdf', 'its name');
  Chk.Contains(Get(Format('/%s/file/%d', [FLink.Token, TextId])), 'HTTP/1.1 404', 'a text is not a file');
  Chk.Contains(Get(Format('/%s/file/99', [FLink.Token])), 'HTTP/1.1 404', 'what was not offered');
  Chk.Contains(Get(Format('/%s/file/..%%2Foffered.bin', [FLink.Token])), 'HTTP/1.1 404', 'a file by its path');
  Chk.Contains(Get(Format('/%s/file/%d', [StringOfChar('0', 32), FileId])), 'HTTP/1.1 404', 'without the token');

  FLink.RemoveOffer(FileId);
  Chk.Contains(Get(Format('/%s/file/%d', [FLink.Token, FileId])), 'HTTP/1.1 404', 'taken back');
  System.SysUtils.DeleteFile(FileName);
end;

procedure TPhoneLinkTests.BarcodeCame(ASender: TObject; const ABarcode: TPhoneBarcode; var AAccept: Boolean;
  var AReply: string);
begin
  FBarcodes := FBarcodes + [ABarcode];
  AAccept := not FRefuse;
  AReply := FReply;
end;

const
  OneId = '0123456789abcdef0123456789abcdef';

procedure TPhoneLinkTests.Barcode_IsReadAndNotKept;
begin
  FLink.Accepts := [plaBarcodes];
  FLink.SaveFolder := FInbox;
  FLink.Start;
  Chk.Contains(Get('/' + FLink.Token), '"barcodes":true', 'the page asks for them');
  FReply := '삼다수 2L, 재고 24';
  var Answer := Post('/' + FLink.Token + '/barcode?id=' + OneId + '&phone=%EC%B0%BD%EA%B3%A0', PhotoOf(['880123456789']));
  Chk.Contains(Answer, 'HTTP/1.1 200', 'taken');
  Chk.Contains(Answer, '"barcode":"8801234567893"', 'what it was');
  Chk.Contains(Answer, '"text":"삼다수 2L, 재고 24"', 'what the program says');
  Chk.AreEqual(1, Length(FBarcodes), 'one');
  Chk.AreEqual('8801234567893', FBarcodes[0].Text, 'the text');
  Chk.IsTrue(FBarcodes[0].Kind = bkEan13, 'the kind');
  Chk.AreEqual('창고', FBarcodes[0].PhoneName, 'whose');
  Chk.AreEqual('127.0.0.1', FBarcodes[0].PeerAddress, 'from where');
  Chk.IsFalse(FBarcodes[0].IsTyped, 'read');
  Chk.AreEqual(1, FLink.BarcodesReceived, 'counted');
  Chk.AreEqual(0, FLink.PhotosReceived, 'no photo');
  Chk.AreEqual(0, Length(InboxFiles), 'and none is saved');
end;

procedure TPhoneLinkTests.Barcode_SentAgainCountsOnce;
begin
  FLink.Accepts := [plaBarcodes];
  FLink.Start;
  var Photo := PhotoOf(['880123456789']);
  var Path := '/' + FLink.Token + '/barcode?id=' + OneId;
  var First := Post(Path, Photo);
  FReply := 'another answer';
  Chk.AreEqual(First, Post(Path, Photo), 'the same answer');
  Chk.AreEqual(1, Length(FBarcodes), 'the network lost the answer, not the barcode');
  Post('/' + FLink.Token + '/barcode?id=' + StringReplace(OneId, '0', '1', []), Photo);
  Chk.AreEqual(2, Length(FBarcodes), 'scanned again it counts');
  Post('/' + FLink.Token + '/barcode', Photo);
  Post('/' + FLink.Token + '/barcode', Photo);
  Chk.AreEqual(4, Length(FBarcodes), 'without a number there is no telling');
end;

procedure TPhoneLinkTests.Barcode_NoneOnThePicture;
begin
  FLink.Accepts := [plaBarcodes];
  FLink.Start;
  var Path := '/' + FLink.Token + '/barcode';
  Chk.Contains(Post(Path, PhotoOf([])), '"code":"not-read"', 'nothing on it');
  Chk.Contains(Post(Path, Jpeg(1000)), '"code":"photo-format"', 'no picture at all');
  Chk.Contains(Post(Path, TEncoding.ASCII.GetBytes('hello')), '"code":"not-a-photo"', 'a text');
  Chk.AreEqual(0, Length(FBarcodes), 'nobody is told');
end;

procedure TPhoneLinkTests.Barcode_OfSeveralThePhoneChooses;
begin
  FLink.Accepts := [plaBarcodes];
  FLink.Start;
  var Answer := Post('/' + FLink.Token + '/barcode', PhotoOf(['880123456789', 'LOT "7"']));
  Chk.Contains(Answer, 'HTTP/1.1 409', 'not taken');
  Chk.Contains(Answer, '"code":"several"', 'the phone asks');
  Chk.Contains(Answer, '{"barcode":"8801234567893","kind":"EAN-13"}', 'the one');
  Chk.Contains(Answer, '{"barcode":"LOT \"7\"","kind":"QR', 'the other');
  Chk.AreEqual(0, Length(FBarcodes), 'none is guessed');
  Post('/' + FLink.Token + '/typed?kind=EAN-13', TEncoding.ASCII.GetBytes('8801234567893'));
  Chk.AreEqual(1, Length(FBarcodes), 'the chosen one');
  Chk.IsTrue(FBarcodes[0].Kind = bkEan13, 'with its kind');
  Chk.IsFalse(FBarcodes[0].IsTyped, 'which was read');

  Post('/' + FLink.Token + '/barcode', PhotoOf(['880123456789', '880123456789']));
  Chk.AreEqual(2, Length(FBarcodes), 'the same twice is no question');
end;

procedure TPhoneLinkTests.Barcode_Refused;
begin
  FLink.Accepts := [plaBarcodes];
  FLink.Start;
  FRefuse := True;
  FReply := '없는 상품입니다.';
  var Answer := Post('/' + FLink.Token + '/barcode', PhotoOf(['880123456789']));
  Chk.Contains(Answer, 'HTTP/1.1 422', 'refused');
  Chk.Contains(Answer, '"text":"없는 상품입니다."', 'and why');
  Chk.AreEqual(0, FLink.BarcodesReceived, 'not counted');
end;

procedure TPhoneLinkTests.Barcode_NobodyTakesIt;
begin
  FLink.Accepts := [plaBarcodes];
  FLink.OnBarcode := nil;
  FLink.Start;
  Chk.Contains(Post('/' + FLink.Token + '/barcode', PhotoOf(['880123456789'])), '"code":"nobody"', 'the phone is told');
end;

procedure TPhoneLinkTests.Barcode_Typed;
begin
  FLink.Accepts := [plaBarcodes];
  FLink.Start;
  var Path := '/' + FLink.Token + '/typed';
  Chk.Contains(Post(Path, TEncoding.ASCII.GetBytes(' 88012346 ')), 'HTTP/1.1 200', 'taken');
  Chk.AreEqual('88012346', FBarcodes[0].Text, 'without the blanks');
  Chk.IsTrue(FBarcodes[0].IsTyped, 'typed');
  Chk.Contains(Post(Path, TEncoding.ASCII.GetBytes('88'#10'01')), 'HTTP/1.1 415', 'no lines');
  Chk.Contains(Post(Path, TEncoding.ASCII.GetBytes('  ')), 'HTTP/1.1 415', 'nothing');
  Chk.Contains(Post(Path, Jpeg(5000)), 'HTTP/1.1 413', 'too long');
  Chk.AreEqual(1, Length(FBarcodes), 'one of them');
end;

procedure TPhoneLinkTests.Barcode_NotAskedFor;
begin
  FLink.Start;
  Chk.Contains(Get('/' + FLink.Token), '"barcodes":false', 'the page does not offer it');
  Chk.Contains(Post('/' + FLink.Token + '/barcode', PhotoOf(['880123456789'])), 'HTTP/1.1 404', 'a picture');
  Chk.Contains(Post('/' + FLink.Token + '/typed', TEncoding.ASCII.GetBytes('1')), 'HTTP/1.1 404', 'a number');
  Chk.Contains(Post('/0123456789abcdef/barcode', Jpeg(100)), 'HTTP/1.1 404', 'without the token');
  Chk.AreEqual(0, Length(FBarcodes), 'nobody is told');
end;

{ several people count together }
procedure TPhoneLinkTests.Barcode_ManyAtOnce;
var
  Workers: array[0..5] of TThread;
  Taken: Integer;

  function NewPhone(APort: Integer; const APath: string; const APhoto: TBytes): TThread;
  begin
    Result := TThread.CreateAnonymousThread(
      procedure
      begin
        for var Scan := 1 to 5 do
        begin
          var Request := TEncoding.ASCII.GetBytes(Format('POST %s%d HTTP/1.1'#13#10'Host: 127.0.0.1:%d'#13#10
            + 'Content-Type: application/octet-stream'#13#10'Content-Length: %d'#13#10'Connection: close'#13#10#13#10,
            [APath, Scan, APort, Length(APhoto)])) + APhoto;
          { as the page does }
          repeat
            var Answer := Talk(APort, Request);
            if Pos('"code":"received"', Answer) > 0 then
              AtomicIncrement(Taken);
            if Pos('"code":"reading"', Answer) = 0 then
              Break;
            Sleep(50);
          until False;
        end;
      end);
    Result.FreeOnTerminate := False;
    Result.Start;
  end;

begin
  FLink.Accepts := [plaBarcodes];
  FLink.Start;
  Taken := 0;
  var Photo := PhotoOf(['880123456789']);
  for var I := 0 to High(Workers) do
    Workers[I] := NewPhone(FLink.ActivePort, Format('/%s/barcode?phone=p%d&id=0123456789abcdef-%d-', [FLink.Token, I, I]),
      Photo);
  for var Worker in Workers do
  begin
    while not Worker.Finished do
      CheckSynchronize(5);
    Worker.Free;
  end;
  Chk.AreEqual(30, Taken, 'each was answered');
  Chk.AreEqual(30, Length(FBarcodes), 'and came once');
end;

procedure TPhoneLinkTests.Session_Ends;
begin
  FLink.SessionMinutes := 30;
  FLink.Start;
  Chk.IsTrue((FLink.SecondsLeft > 1790) and (FLink.SecondsLeft <= 1800), Format('half an hour left (%d)', [FLink.SecondsLeft]));
  var Token := FLink.Token;
  Chk.Contains(Get('/' + Token), 'HTTP/1.1 200', 'open');

  FLink.EndIn(300);
  Pump(1500);
  Chk.IsTrue(FLink.State = plsExpired, 'ended by itself');
  Chk.IsFalse(FLink.Active, 'not listening');
  Chk.AreEqual('', FLink.Url, 'no address');
  Chk.AreEqual('', Get('/' + Token), 'nothing answers there');

  FLink.Start;
  Chk.IsTrue(FLink.Active, 'opened again');
  Chk.AreNotEqual(Token, FLink.Token, 'under another address');
  Chk.Contains(Get('/' + Token), 'HTTP/1.1 404', 'the old one is of no use');
end;

procedure TPhoneLinkTests.Session_EndsWithoutTheMainThread;
begin
  FLink.EventsOnMainThread := False;
  FLink.Start;
  var Token := FLink.Token;
  Chk.Contains(Post('/' + Token + '/text', TEncoding.ASCII.GetBytes('hello')), 'HTTP/1.1 200', 'an event on its thread');
  Chk.AreEqual(1, Length(FTexts), 'the event');

  FLink.EndIn(300);
  { the main thread does nothing meanwhile }
  Sleep(1500);
  Chk.IsTrue(FLink.State = plsExpired, 'ended by itself');
  Chk.AreEqual('', Talk(FLink.PreferredPort, TEncoding.ASCII.GetBytes('GET /' + Token + ' HTTP/1.1'#13#10#13#10)),
    'nothing answers there');
  FLink.Stop;
  Chk.IsTrue(FLink.State = plsStopped, 'stopped');
end;

procedure TPhoneLinkTests.Port_IsKept;
begin
  FLink.Start;
  var Port := FLink.ActivePort;
  FLink.Stop;
  Chk.AreEqual(0, FLink.ActivePort, 'none when closed');
  FLink.Start;
  Chk.AreEqual(Port, FLink.ActivePort, 'the same port the next time');

  { somebody else has it: the next one }
  var Second := TPhoneLink.Create(nil);
  try
    Second.Host := '127.0.0.1';
    Second.PreferredPort := Port;
    Second.Start;
    Chk.AreNotEqual(Port, Second.ActivePort, 'another port when it is taken');
    Chk.IsTrue(Second.Active, 'and it listens');

    { a port that was asked for by number, and no other }
    Second.Stop;
    Second.Port := Port;
    Chk.WillRaise(
      procedure
      begin
        Second.Start;
      end, EPhoneLinkError, 'the port that was asked for is taken');
  finally
    Second.Free;
  end;

  { kept between runs by the application }
  FLink.Stop;
  var Third := TPhoneLink.Create(nil);
  try
    Third.Host := '127.0.0.1';
    Third.PreferredPort := PhoneLinkLastPort;
    Third.Start;
    Chk.AreEqual(PhoneLinkLastPort, Third.ActivePort, 'the port that was kept');
  finally
    Third.Free;
  end;
end;

procedure TPhoneLinkTests.Stop_Closes;
begin
  FLink.Start;
  var Token := FLink.Token;
  Chk.Contains(Get('/' + Token), 'HTTP/1.1 200', 'open');
  FLink.Stop;
  Chk.IsTrue(FLink.State = plsStopped, 'stopped');
  Chk.AreEqual('', FLink.Url, 'no address');
  Chk.AreEqual('', Get('/' + Token), 'nothing listens');

  FLink.KeepToken := True;
  FLink.Start;
  Chk.AreEqual(Token, FLink.Token, 'the token that is kept');
  Chk.Contains(Get('/' + Token), 'HTTP/1.1 200', 'open under it');
  FLink.Stop;
  FLink.Stop;
end;

procedure TPhoneLinkTests.Stop_InAnEvent;
begin
  FStopInEvent := True;
  FLink.Start;
  var Answer := Post('/' + FLink.Token + '/photo', Jpeg(1000));
  Chk.Contains(Answer, 'HTTP/1.1 200', 'the phone has its answer');
  Pump(300);
  Chk.IsTrue(FLink.State = plsStopped, 'and then it is closed');
  Chk.AreEqual(1, FLink.PhotosReceived, 'what was received stays counted');
end;

procedure TPhoneLinkTests.Listening_SettingsStay;
begin
  FLink.Start;
  Chk.WillRaise(
    procedure
    begin
      FLink.MaxPhotoSize := 1;
    end, EPhoneLinkError, 'a limit');
  Chk.WillRaise(
    procedure
    begin
      FLink.Host := '127.0.0.2';
    end, EPhoneLinkError, 'the address');
  Chk.WillRaise(
    procedure
    begin
      FLink.Token := StringOfChar('a', 32);
    end, EPhoneLinkError, 'the token');
  FLink.Stop;
  Chk.WillRaise(
    procedure
    begin
      FLink.Token := 'short';
    end, EPhoneLinkError, 'a token that is guessed');
  FLink.Token := StringOfChar('a', 32);
end;

procedure TPhoneLinkTests.SentName_HasNoFolders;
begin
  Chk.AreEqual('a.jpg', PhoneSentName('C:\Users\me\a.jpg'), 'a Windows path');
  Chk.AreEqual('a.jpg', PhoneSentName('/storage/emulated/0/DCIM/a.jpg'), 'a path of the phone');
  Chk.AreEqual('passwd', PhoneSentName('../../etc/passwd'), 'a path that climbs');
  Chk.AreEqual('', PhoneSentName('..'), 'only dots');
  Chk.AreEqual('ab.jpg', PhoneSentName('a'#0'b'#10'.jpg'), 'control characters');
  Chk.AreEqual('con.jpg', PhoneSentName('<con>.jpg'), 'what a name cannot have');
  Chk.AreEqual(100, Length(PhoneSentName(StringOfChar('n', 300))), 'not longer than is shown');
end;

initialization
  RegisterTest(TPhoneLinkTests);

end.
