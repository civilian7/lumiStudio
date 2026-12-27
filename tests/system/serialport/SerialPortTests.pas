unit SerialPortTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  fpcunit,
  testregistry,
  TestChk,
  System.SerialPort,
  PipePort;
{$ENDREGION}

type
  TSerialPortTests = class(TTestCase)
  strict private
    FPort: TPipePort;
    FDevice: TPipeDevice;
    FLock: TCriticalSection;
    FReceived: RawByteString;
    FChanges: Integer;
    function  Received: RawByteString;
    procedure WaitForState(AState: TSerialPortState);
    procedure WaitForText(const AText: RawByteString);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Data_ComesAsItIs;
    procedure Missing_IsWaitedFor;
    procedure PulledOut_ComesBack;
    procedure Written_Arrives;
    procedure Closed_AtOnce;
    procedure Misuse_SaysSo;
    procedure Names_AreOfPorts;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

procedure TSerialPortTests.SetUp;
begin
  FLock := TCriticalSection.Create;
  FReceived := '';
  FChanges := 0;
  var Name := Format('lumi-serial-%d-%d', [GetCurrentProcessId, GetTickCount]);
  FDevice := TPipeDevice.Create(Name);
  FPort := TPipePort.Create;
  FPort.PortName := Name;
  FPort.OnReceive :=
    procedure(const AData: TBytes)
    begin
      var Text: RawByteString;
      SetString(Text, PAnsiChar(@AData[0]), Length(AData));
      FLock.Enter;
      FReceived := FReceived + Text;
      FLock.Leave;
    end;
  FPort.OnStateChange :=
    procedure
    begin
      AtomicIncrement(FChanges);
    end;
end;

procedure TSerialPortTests.TearDown;
begin
  FreeAndNil(FPort);
  FreeAndNil(FDevice);
  FreeAndNil(FLock);
end;

function TSerialPortTests.Received: RawByteString;
begin
  FLock.Enter;
  Result := FReceived;
  FLock.Leave;
end;

procedure TSerialPortTests.WaitForState(AState: TSerialPortState);
begin
  var Limit := GetTickCount64 + 10000;
  while (FPort.State <> AState) and (GetTickCount64 < Limit) do
    Sleep(5);
  Chk.IsTrue(FPort.State = AState, 'the state');
end;

procedure TSerialPortTests.WaitForText(const AText: RawByteString);
begin
  var Limit := GetTickCount64 + 10000;
  while (Length(Received) < Length(AText)) and (GetTickCount64 < Limit) do
    Sleep(5);
  Chk.IsTrue(Received = AText, 'received: ' + string(Received));
end;

procedure TSerialPortTests.Data_ComesAsItIs;
begin
  FDevice.Plug;
  FPort.Open;
  WaitForState(spsOpen);
  FDevice.Send('88012');
  FDevice.Send('34567893'#13#10);
  WaitForText('8801234567893'#13#10);
end;

procedure TSerialPortTests.Missing_IsWaitedFor;
begin
  FPort.Open;
  WaitForState(spsWaiting);
  Chk.IsTrue(FPort.StateText <> '', 'why');
  FDevice.Plug;
  WaitForState(spsOpen);
  Chk.AreEqual('', FPort.StateText, 'nothing to say');
  FDevice.Send('A'#13);
  WaitForText('A'#13);
  Chk.IsTrue(FChanges >= 2, 'told of');
end;

procedure TSerialPortTests.PulledOut_ComesBack;
begin
  FDevice.Plug;
  FPort.Open;
  WaitForState(spsOpen);
  FDevice.Unplug;
  WaitForState(spsWaiting);
  FDevice.Plug;
  WaitForState(spsOpen);
  FDevice.Send('again'#13);
  WaitForText('again'#13);
end;

procedure TSerialPortTests.Written_Arrives;
begin
  FDevice.Plug;
  FPort.Open;
  WaitForState(spsOpen);
  FPort.Write(TEncoding.ASCII.GetBytes('beep'));
  Chk.IsTrue(FDevice.Receive(4) = 'beep', 'what the device gets');
end;

{ a read that waits does not keep Close waiting }
procedure TSerialPortTests.Closed_AtOnce;
begin
  FDevice.Plug;
  FPort.Open;
  WaitForState(spsOpen);
  var Start := GetTickCount64;
  FPort.Close;
  Chk.IsTrue(GetTickCount64 - Start < 2000, 'at once');
  Chk.IsTrue(FPort.State = spsClosed, 'closed');
  Chk.IsFalse(FPort.Active, 'not active');
end;

procedure TSerialPortTests.Misuse_SaysSo;
begin
  var Failed := '';
  try
    FPort.Write([1]);
  except
    on E: ESerialPortError do
      Failed := E.Message;
  end;
  Chk.IsTrue(Failed <> '', 'writing to a closed port');

  FPort.Open;
  Failed := '';
  try
    FPort.BaudRate := 115200;
  except
    on E: ESerialPortError do
      Failed := E.Message;
  end;
  Chk.IsTrue(Failed <> '', 'settings while it is open');
  FPort.Close;
  FPort.BaudRate := 115200;

  FPort.PortName := '';
  Failed := '';
  try
    FPort.Open;
  except
    on E: ESerialPortError do
      Failed := E.Message;
  end;
  Chk.IsTrue(Failed <> '', 'no name');
end;

{ this PC may have none }
procedure TSerialPortTests.Names_AreOfPorts;
begin
  for var Name in TSerialPort.PortNames do
    Chk.IsTrue(Name <> '', 'a name');
end;

initialization
  RegisterTest(TSerialPortTests);

end.
