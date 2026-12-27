unit PhoneLinkViewTests;

{ TPhoneLinkView on a window that is shown: the QR code it draws is read back from the picture of the window and is
  the link's address; the lines under it follow what the link does. The pictures are in the folder of TestPictures;
  LUMI_KEEP_SHOTS keeps them. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  fpcunit,
  testregistry,
  TestChk,
  TestPictures,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Forms,
  Net.SocketAPI,
  System.Barcode.Reader,
  System.Barcode.Scan,
  Net.PhoneLink,
  Vcl.BarcodeScanner,
  Vcl.PhoneScanner,
  Vcl.PhoneLinkView;
{$ENDREGION}

type
  TShortLink = class(TPhoneLink)
  public
    procedure EndIn(AMilliseconds: Cardinal);
  end;

  TPhoneLinkViewTests = class(TTestCase)
  strict private
    FForm: TForm;
    FLink: TShortLink;
    FView: TPhoneLinkView;
    FScans: string;
    FLast: TBarcodeScan;
    procedure Scanned(ASender: TObject; const AScan: TBarcodeScan; var AAccept: Boolean; var AReply: string);
    { a number typed on the phone }
    function TypeOnPhone(const AText: string): string;
    procedure Pump(AMilliseconds: Integer);
    function Shoot(const AName: string): string;
    { what the QR code in the picture says; '' none that can be read }
    function CodeIn(const ABitmapFile: string): string;
    function Ask(const ARequest: TBytes): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Off_SaysSo;
    procedure Listening_TheCodeIsTheAddress;
    procedure Phone_ComesAndSends;
    procedure Session_EndsOnTheScreen;
    procedure Link_GoesFirst;
    procedure Scanner_TakesThePhonesBarcodes;
    procedure Scanner_OfTheFormInFront;
    procedure Scanner_NobodyListens;
    procedure Scanner_LinkIsSetUp;
  end;

implementation

{$REGION 'uses'}
uses
  System.Barcode.Api,
  Net.Winsock2;
{$ENDREGION}

function Talk(APort: Integer; const ARequest: TBytes): string;
var
  Address: TSockAddrIn;
  Bytes: TBytes;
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

    TSocketAPI.Send(Socket, ARequest[0], Length(ARequest));
    SetLength(Bytes, 65536);
    while TSocketAPI.Readable(Socket, 5000) = 1 do
    begin
      var Count := TSocketAPI.Recv(Socket, Bytes[0], Length(Bytes));
      if Count <= 0 then
        Break;
      Result := Result + TEncoding.ANSI.GetString(Bytes, 0, Count);
    end;
  finally
    TSocketAPI.CloseSocket(Socket);
  end;
end;

procedure TShortLink.EndIn(AMilliseconds: Cardinal);
begin
  ShortenSession(AMilliseconds);
end;

procedure TPhoneLinkViewTests.SetUp;
begin
  FForm := TForm.CreateNew(nil);
  FForm.Caption := 'TPhoneLinkView';
  FForm.ClientWidth := 320;
  FForm.ClientHeight := 400;
  FLink := TShortLink.Create(FForm);
  FLink.Host := '127.0.0.1';
  FView := TPhoneLinkView.Create(FForm);
  FView.Parent := FForm;
  FView.SetBounds(0, 0, 320, 400);
  FView.Link := FLink;
  FForm.Show;
  Pump(200);
end;

procedure TPhoneLinkViewTests.TearDown;
begin
  FreeAndNil(FForm);
end;

procedure TPhoneLinkViewTests.Pump(AMilliseconds: Integer);
begin
  var Until_ := GetTickCount64 + UInt64(AMilliseconds);
  repeat
    var Message: TMsg;
    while PeekMessage(Message, 0, 0, 0, PM_REMOVE) do
    begin
      TranslateMessage(Message);
      DispatchMessage(Message);
    end;
    CheckSynchronize(5);
  until GetTickCount64 >= Until_;
end;

function TPhoneLinkViewTests.Shoot(const AName: string): string;
begin
  Pump(300);
  Result := PictureFile('phonelink-' + AName + '.bmp');
  FForm.SaveScreenshot(Result);
end;

{ the picture is what SaveScreenshot writes: 32 bits, the lowest row first }
function TPhoneLinkViewTests.CodeIn(const ABitmapFile: string): string;
var
  Content, Gray: TBytes;
  Found: PBcReadResult;
  Problem: array[0..255] of AnsiChar;
begin
  Result := '';
  var Stream := TFileStream.Create(ABitmapFile, fmOpenRead);
  try
    SetLength(Content, Stream.Size);
    Stream.ReadBuffer(Content[0], Length(Content));
  finally
    Stream.Free;
  end;

  var Offset := PInteger(@Content[10])^;
  var Width := PInteger(@Content[18])^;
  var Height := PInteger(@Content[22])^;
  Chk.AreEqual(32, Integer(PWord(@Content[28])^), 'the picture''s bits');
  SetLength(Gray, Width * Height);
  for var Y := 0 to Height - 1 do
    for var X := 0 to Width - 1 do
    begin
      var At := Offset + ((Height - 1 - Y) * Width + X) * 4;
      Gray[Y * Width + X] := (Content[At] * 11 + Content[At + 1] * 59 + Content[At + 2] * 30) div 100;
    end;

  Chk.IsTrue(BarcodeApiAvailable and BarcodeReaderAvailable, 'the reader of lumibarcode.dll');
  Found := nil;
  FillChar(Problem, SizeOf(Problem), 0);
  Chk.AreEqual(0, lumi_bc_read(@Gray[0], Width, Height, Width, BC_SYM_QRCODE, BC_READ_TRY_HARDER, Found, @Problem[0],
    SizeOf(Problem)), 'reading: ' + string(AnsiString(PAnsiChar(@Problem[0]))));
  try
    if (Found <> nil) and (Found^.Count > 0) and (Found^.Symbols^.Ok <> 0) then
      Result := string(UTF8String(Found^.Symbols^.Text));
  finally
    lumi_bc_read_free(Found);
  end;
end;

function TPhoneLinkViewTests.Ask(const ARequest: TBytes): string;
var
  Answer: string;
  Port: Integer;
begin
  Port := FLink.ActivePort;
  var Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      Answer := Talk(Port, ARequest);
    end);
  Worker.FreeOnTerminate := False;
  Worker.Start;
  while not Worker.Finished do
    Pump(10);
  Worker.Free;
  Pump(50);
  Result := Answer;
end;

procedure TPhoneLinkViewTests.Off_SaysSo;
begin
  Chk.AreEqual('', FView.AddressText, 'no address');
  Chk.AreEqual('꺼져 있음', FView.StatusText, 'off');
  Chk.IsTrue(FView.CodeRect.IsEmpty, 'no code');
  Chk.AreEqual('', CodeIn(Shoot('off')), 'none in the picture');
end;

procedure TPhoneLinkViewTests.Listening_TheCodeIsTheAddress;
begin
  FLink.Start;
  Pump(100);
  Chk.AreEqual(FLink.Url, FView.AddressText, 'the address in letters');
  Chk.AreEqual('휴대폰을 기다리는 중', FView.StatusText, 'waiting');
  Chk.AreEqual('남은 시간 30분', FView.TimeText, 'the time');
  Chk.IsTrue(FView.CodeRect.Width >= 200, Format('a code of a size to read (%d)', [FView.CodeRect.Width]));
  Chk.AreEqual(FLink.Url, CodeIn(Shoot('listening')), 'the code in the picture is the address');

  { another address the next time: the code follows }
  var First := FLink.Url;
  FLink.Stop;
  FLink.Start;
  Chk.AreNotEqual(First, FLink.Url, 'a new address');
  Chk.AreEqual(FLink.Url, CodeIn(Shoot('again')), 'and its code');

  { small, the code is still whole }
  FForm.ClientWidth := 180;
  FForm.ClientHeight := 220;
  FView.SetBounds(0, 0, 180, 220);
  Chk.AreEqual(FLink.Url, CodeIn(Shoot('small')), 'in a small control');
end;

procedure TPhoneLinkViewTests.Phone_ComesAndSends;
begin
  FLink.SaveFolder := ExtractFilePath(ParamStr(0)) + 'view-inbox';
  FLink.Start;
  var Head := Format('Host: 127.0.0.1:%d'#13#10'Connection: close'#13#10, [FLink.ActivePort]);
  Ask(TEncoding.ASCII.GetBytes('GET /' + FLink.Token + ' HTTP/1.1'#13#10 + Head + #13#10));
  Chk.AreEqual('휴대폰이 연결됨', FView.StatusText, 'a phone came');

  var Photo: TBytes := [$FF, $D8, $FF, $E0, 1, 2, 3, 4];
  for var I := 1 to 2 do
    Ask(TEncoding.ASCII.GetBytes('POST /' + FLink.Token + '/photo HTTP/1.1'#13#10 + Head
      + Format('Content-Length: %d'#13#10#13#10, [Length(Photo)])) + Photo);
  Chk.AreEqual('휴대폰이 연결됨 · 사진 2장', FView.StatusText, 'what it sent');
  Chk.AreEqual(FLink.Url, CodeIn(Shoot('received')), 'the code stays');

  FLink.Stop;
  Chk.AreEqual('꺼져 있음', FView.StatusText, 'off again');
  Chk.AreEqual('', FView.TimeText, 'no time');
end;

procedure TPhoneLinkViewTests.Session_EndsOnTheScreen;
begin
  FLink.Start;
  FLink.EndIn(400);
  Pump(1500);
  Chk.AreEqual('연결 시간이 끝남', FView.StatusText, 'over');
  Chk.AreEqual('', FView.AddressText, 'no address');
  Chk.AreEqual('', CodeIn(Shoot('expired')), 'no code to read');
end;

procedure TPhoneLinkViewTests.Link_GoesFirst;
begin
  FLink.Start;
  Pump(50);
  FreeAndNil(FLink);
  Chk.IsNull(FView.Link, 'the view let go of it');
  Chk.AreEqual('꺼져 있음', FView.StatusText, 'off');
  Shoot('gone');
end;

procedure TPhoneLinkViewTests.Scanned(ASender: TObject; const AScan: TBarcodeScan; var AAccept: Boolean;
  var AReply: string);
begin
  FScans := FScans + TComponent(ASender).Name + '[' + AScan.Text + ']';
  FLast := AScan;
  AAccept := AScan.Text <> '0';
  AReply := 'reply to ' + AScan.Text;
end;

function TPhoneLinkViewTests.TypeOnPhone(const AText: string): string;
begin
  Result := Ask(TEncoding.ASCII.GetBytes(Format('POST /%s/typed?phone=Kim&kind=EAN-13 HTTP/1.1'#13#10
    + 'Host: 127.0.0.1:%d'#13#10'Connection: close'#13#10'Content-Length: %d'#13#10#13#10'%s',
    [FLink.Token, FLink.ActivePort, Length(AText), AText])));
end;

procedure TPhoneLinkViewTests.Scanner_TakesThePhonesBarcodes;
begin
  var Scanner := TPhoneScanner.Create(FForm);
  Scanner.Name := 'First';
  Scanner.OnScan := Scanned;
  Scanner.Link := FLink;
  FLink.Start;
  FScans := '';
  var Answer := TypeOnPhone('8801234567893');
  Chk.AreEqual('First[8801234567893]', FScans, 'as a scanner''s');
  Chk.IsTrue(FLast.Source = bssPhone, 'from where');
  Chk.AreEqual('Kim', FLast.Device, 'which phone');
  Chk.IsTrue(FLast.Kind = bkEan13, 'the kind');
  Chk.IsTrue(Pos('reply to 8801234567893', Answer) > 0, 'the phone shows the reply');
  Chk.IsTrue(Pos('HTTP/1.1 422', TypeOnPhone('0')) > 0, 'refused');
  Chk.AreEqual('휴대폰을 기다리는 중 · 바코드 1건', FView.StatusText, 'on the view');
end;

procedure TPhoneLinkViewTests.Scanner_OfTheFormInFront;
begin
  var Scanner := TPhoneScanner.Create(FForm);
  Scanner.Name := 'First';
  Scanner.OnScan := Scanned;
  Scanner.Link := FLink;
  var Other := TForm.CreateNew(nil);
  try
    Other.SetBounds(50, 50, 200, 200);
    var Second := TPhoneScanner.Create(Other);
    Second.Name := 'Second';
    Second.OnScan := Scanned;
    Second.Link := FLink;
    FLink.Start;
    Other.Show;
    Pump(200);
    FScans := '';
    TypeOnPhone('1');
    Chk.AreEqual('Second[1]', FScans, 'the form in front');
  finally
    Other.Free;
  end;
  Pump(100);
  TypeOnPhone('2');
  Chk.AreEqual('Second[1]First[2]', FScans, 'and without it the other');
end;

procedure TPhoneLinkViewTests.Scanner_NobodyListens;
begin
  var Scanner := TPhoneScanner.Create(FForm);
  Scanner.Name := 'First';
  Scanner.OnScan := Scanned;
  Scanner.Link := FLink;
  Scanner.Active := False;
  FLink.Start;
  FScans := '';
  Chk.IsTrue(Pos('"code":"nobody"', TypeOnPhone('1')) > 0, 'the phone is told');
  Chk.AreEqual('', FScans, 'nothing came');
  Scanner.Free;
  Chk.IsFalse(Assigned(FLink.BarcodeTaker), 'OnBarcode is there again');
end;

procedure TPhoneLinkViewTests.Scanner_LinkIsSetUp;
begin
  var Scanner := TPhoneScanner.Create(FForm);
  Scanner.Link := FLink;
  Chk.IsTrue(plaBarcodes in FLink.Accepts, 'the link asks for barcodes');
  Scanner.Link := nil;
  FLink.Accepts := [plaPhotos];
  FLink.Start;
  Chk.WillRaise(
    procedure
    begin
      Scanner.Link := FLink;
    end, EPhoneLinkError, 'too late: the phone has the page');
  Chk.IsNull(Scanner.Link, 'not set');
  FLink.Stop;
  Scanner.Link := FLink;
  FreeAndNil(FLink);
  Chk.IsNull(Scanner.Link, 'let go of it');
end;

initialization
  RegisterTest(TPhoneLinkViewTests);

end.
