{ System.Barcode.Channel and System.Barcode.PosScanner. }
unit BarcodeChannelTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  fpcunit,
  testregistry,
  TestChk,
  TcpPeer,
  Winapi.Windows,
  System.Barcode.Reader,
  System.Barcode.Scan,
  System.Barcode.Channel,
  System.Barcode.PosScanner;
{$ENDREGION}

type
  TBarcodeChannelTests = class(TTestCase)
  private
    FLock: TCriticalSection;
    FGot: string;
    procedure Got(const ADevice: string; const AData: TBytes; AComplete: Boolean; AKind: TBarcodeKind);
    procedure WaitFor(const AWhat: string; const AIsSo: TFunc<Boolean>);
    procedure WaitGot(const AExpected: string);
    procedure WaitState(AChannel: TScanChannel; AState: TScanChannelState);
    function  NewNetwork(const AAddress: string; AListens: Boolean): TNetworkChannel;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Address_Read;
    procedure Lines_EndsAndFraming;
    procedure Lines_SilenceEndsOne;
    procedure Lines_TwoDevicesAtOnce;
    procedure Network_ConnectsAndMeetsAgain;
    procedure Network_ListensToSeveral;
    procedure Network_PortOfAnother;
    procedure Network_ClosesWhileWaiting;
    procedure Pos_Kinds;
    procedure Pos_DeliversWhole;
    procedure Pos_AsksWindows;
  end;

implementation

function Bytes(const AText: RawByteString): TBytes;
begin
  SetLength(Result, Length(AText));
  for var I := 1 to Length(AText) do
    Result[I - 1] := Byte(AText[I]);
end;

function Joined(const ALines: TArray<TBytes>): string;
begin
  Result := '';
  for var Line in ALines do
    Result := Result + '[' + BarcodeTextOf(Line) + ']';
end;

procedure TBarcodeChannelTests.SetUp;
begin
  FLock := TCriticalSection.Create;
  FGot := '';
end;

procedure TBarcodeChannelTests.TearDown;
begin
  FLock.Free;
end;

procedure TBarcodeChannelTests.Got(const ADevice: string; const AData: TBytes; AComplete: Boolean; AKind: TBarcodeKind);
begin
  FLock.Enter;
  FGot := FGot + BarcodeTextOf(AData);
  FLock.Leave;
end;

procedure TBarcodeChannelTests.WaitFor(const AWhat: string; const AIsSo: TFunc<Boolean>);
begin
  var EndTime := GetTickCount64 + 10000;
  while not AIsSo() do
  begin
    if GetTickCount64 > EndTime then
      Fail('did not come: ' + AWhat);
    Sleep(5);
  end;
end;

procedure TBarcodeChannelTests.WaitGot(const AExpected: string);
begin
  WaitFor(AExpected,
    function: Boolean
    begin
      FLock.Enter;
      Result := FGot = AExpected;
      FLock.Leave;
    end);
end;

procedure TBarcodeChannelTests.WaitState(AChannel: TScanChannel; AState: TScanChannelState);
begin
  WaitFor('state ' + IntToStr(Ord(AState)),
    function: Boolean
    begin
      Result := AChannel.State = AState;
    end);
end;

function TBarcodeChannelTests.NewNetwork(const AAddress: string; AListens: Boolean): TNetworkChannel;
begin
  Result := TNetworkChannel.Create(AAddress, AListens);
  Result.RetryDelay := 30;
  Result.OnData := Got;
  Result.Open;
end;

procedure TBarcodeChannelTests.Address_Read;
begin
  var Host, Port: string;
  Chk.IsTrue(ReadScannerAddress(' 192.168.0.50:2005 ', True, Host, Port), 'an address');
  Chk.AreEqual('192.168.0.50', Host);
  Chk.AreEqual('2005', Port);
  Chk.IsTrue(ReadScannerAddress('[fe80::1]:2005', True, Host, Port), 'IPv6');
  Chk.AreEqual('fe80::1', Host);
  Chk.IsTrue(ReadScannerAddress(':5000', False, Host, Port), 'a port alone, to listen');
  Chk.AreEqual('', Host);
  Chk.IsFalse(ReadScannerAddress(':5000', True, Host, Port), 'but not to connect');
  Chk.IsFalse(ReadScannerAddress('192.168.0.50', True, Host, Port), 'no port');
  Chk.IsFalse(ReadScannerAddress('fe80::1', True, Host, Port), 'IPv6 without a port');
  Chk.IsFalse(ReadScannerAddress('host:70000', True, Host, Port), 'no such port');
  Chk.IsFalse(ReadScannerAddress('host:x', True, Host, Port), 'no number');
end;

procedure TBarcodeChannelTests.Lines_EndsAndFraming;
begin
  var Lines := TScanLines.Create;
  try
    Chk.AreEqual('', Joined(Lines.Add('a', Bytes('880'), 1)), 'not yet');
    Chk.AreEqual('[880123]', Joined(Lines.Add('a', Bytes('123'#13), 1)), 'in pieces');
    Chk.AreEqual('[1][2][3]', Joined(Lines.Add('a', Bytes(#10'1'#13#10'2'#10#2'3'#3), 1)), 'CR LF, LF, STX and ETX');
    Chk.IsFalse(Lines.Pending, 'nothing is left');
    Chk.AreEqual('[A'#29'B]', Joined(Lines.Add('a', Bytes('A'#29'B'#13), 1)), 'GS is of the text');
  finally
    Lines.Free;
  end;
end;

procedure TBarcodeChannelTests.Lines_SilenceEndsOne;
begin
  var Lines := TScanLines.Create;
  try
    var Device: string;
    var Line: TBytes;
    Lines.Add('a', Bytes('88'), $FFFFFFF0);
    Lines.Add('a', Bytes('01'), 20);
    Chk.IsFalse(Lines.Silent(100, Device, Line), 'it may go on');
    Chk.IsTrue(Lines.Silent(300, Device, Line), 'silent');
    Chk.AreEqual('8801', BarcodeTextOf(Line), 'the barcode');
    Chk.IsFalse(Lines.Silent(9000, Device, Line), 'once');
  finally
    Lines.Free;
  end;
end;

procedure TBarcodeChannelTests.Lines_TwoDevicesAtOnce;
begin
  var Lines := TScanLines.Create;
  try
    Lines.Add('a', Bytes('11'), 1);
    Lines.Add('b', Bytes('22'), 1);
    Chk.AreEqual('[1133]', Joined(Lines.Add('a', Bytes('33'#13), 2)), 'the first');
    Chk.AreEqual('[2244]', Joined(Lines.Add('b', Bytes('44'#13), 2)), 'the second');
  finally
    Lines.Free;
  end;
end;

procedure TBarcodeChannelTests.Network_ConnectsAndMeetsAgain;
begin
  var Scanner := TTcpPeer.CreateListening;
  var Channel := NewNetwork('127.0.0.1:' + IntToStr(Scanner.Port), False);
  try
    Chk.IsTrue(Scanner.Met, 'connected');
    WaitState(Channel, ccsReady);
    Scanner.Send('123'#13);
    WaitGot('123'#13);
    { the last scan and the end at once }
    Scanner.Send('456'#13);
    Scanner.HangUp;
    WaitGot('123'#13'456'#13);
    Chk.IsTrue(Scanner.Met, 'connected again');
    Scanner.Send('789');
    WaitGot('123'#13'456'#13'789');

    { switched off }
    var Port := Scanner.Port;
    FreeAndNil(Scanner);
    WaitState(Channel, ccsWaiting);
    Chk.IsTrue(Channel.StateText <> '', 'says why');
    Scanner := TTcpPeer.CreateListening(Port);
    Chk.IsTrue(Scanner.Met, 'and on');
  finally
    Channel.Free;
    Scanner.Free;
  end;
end;

procedure TBarcodeChannelTests.Network_ListensToSeveral;
begin
  var Channel := NewNetwork('127.0.0.1:0', True);
  var First: TTcpPeer := nil;
  var Second: TTcpPeer := nil;
  try
    WaitState(Channel, ccsReady);
    First := TTcpPeer.CreateConnected(Channel.BoundPort);
    Second := TTcpPeer.CreateConnected(Channel.BoundPort);
    First.Send('1'#13);
    WaitGot('1'#13);
    Second.Send('2'#13);
    WaitGot('1'#13'2'#13);
    FreeAndNil(First);
    Second.Send('3'#13);
    WaitGot('1'#13'2'#13'3'#13);
    Chk.IsTrue(Channel.State = ccsReady, 'still there for others');
  finally
    First.Free;
    Second.Free;
    Channel.Free;
  end;
end;

procedure TBarcodeChannelTests.Network_PortOfAnother;
begin
  var First := NewNetwork('127.0.0.1:0', True);
  var Second: TNetworkChannel := nil;
  try
    WaitState(First, ccsReady);
    Second := NewNetwork('127.0.0.1:' + IntToStr(First.BoundPort), True);
    WaitState(Second, ccsWaiting);
    Chk.IsTrue(Second.StateText <> '', 'says why');
    FreeAndNil(First);
    WaitState(Second, ccsReady);
  finally
    First.Free;
    Second.Free;
  end;
end;

procedure TBarcodeChannelTests.Network_ClosesWhileWaiting;
begin
  { nobody is at this port }
  var Nobody := TTcpPeer.CreateListening;
  var Port := Nobody.Port;
  Nobody.Free;
  var Channel := TNetworkChannel.Create('127.0.0.1:' + IntToStr(Port), False);
  Channel.Open;
  Sleep(100);
  var Start := GetTickCount64;
  Channel.Close;
  Chk.IsTrue(GetTickCount64 - Start < 1000, 'at once');
  Chk.IsTrue(Channel.State = ccsClosed, 'closed');
  Channel.Free;

  Channel := NewNetwork(':5000', False);
  WaitState(Channel, ccsWaiting);
  Channel.Free;
end;

procedure TBarcodeChannelTests.Pos_Kinds;
begin
  Chk.IsTrue(KindOfSymbology(107) = bkEan13, 'EAN-13');
  Chk.IsTrue(KindOfSymbology(145) = bkCode128, 'GS1-128');
  Chk.IsTrue(KindOfSymbology(168) = bkQRCode, 'QR');
  Chk.IsTrue(KindOfSymbology(0) = bkUnknown, 'not told');
  Chk.IsTrue(KindOfSymbology(152) = bkUnknown, 'MSI, which has no name here');
end;

procedure TBarcodeChannelTests.Pos_DeliversWhole;
begin
  var Channel := TPosScannerChannel.Create;
  try
    var Whole := False;
    var Kind := bkUnknown;
    Channel.OnData :=
      procedure(const ADevice: string; const AData: TBytes; AComplete: Boolean; AKind: TBarcodeKind)
      begin
        Got(ADevice, AData, AComplete, AKind);
        Whole := AComplete;
        Kind := AKind;
      end;
    Channel.Deliver('scanner', Bytes('8801234567893'), 107);
    Chk.AreEqual('8801234567893', FGot, 'the text');
    Chk.IsTrue(Whole, 'a whole barcode');
    Chk.IsTrue(Kind = bkEan13, 'and its kind');
  finally
    Channel.Free;
  end;
end;

{ what a PC without a scanner can show: Windows' interfaces are there and answer }
procedure TBarcodeChannelTests.Pos_AsksWindows;
begin
  var Names := TPosScannerChannel.Scanners;
  for var Name in Names do
    Chk.IsTrue(Name.Id <> '', 'has an id');
  if Names <> nil then
    { somebody's scanner: not to be claimed by a test }
    Exit;
  var Channel := TPosScannerChannel.Create;
  try
    Channel.Open;
    WaitState(Channel, ccsWaiting);
    Chk.IsTrue(Channel.StateText.Contains('POS'), 'there is none: ' + Channel.StateText);
    var Start := GetTickCount64;
    Channel.Close;
    Chk.IsTrue(GetTickCount64 - Start < 1000, 'closes at once');
  finally
    Channel.Free;
  end;
end;

initialization
  RegisterTest(TBarcodeChannelTests);

end.
