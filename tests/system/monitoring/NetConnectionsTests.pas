unit NetConnectionsTests;

{ TNetConnections, on the ports of the loopback that the test opens itself }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.NetConnections,
  Winapi.Winsock2,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TNetConnectionsTests = class(TTestCase)
  private
    FSockets: TArray<TSocket>;
    { a socket on the loopback, on a port that Windows chooses }
    function Opened(AIPv6, ATcp: Boolean; out APort: Word): TSocket;
    procedure CheckPort(AIPv6, ATcp: Boolean);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Tcp4_Listening;
    procedure Tcp6_Listening;
    procedure Udp4;
    procedure Udp6;
    procedure Tcp4_BothEndsOfAConnection;
    procedure FindProcess_IsThisOne;
    procedure FindPort_FreeOne;
    procedure List_NamesOrSaysItHasNone;
    procedure Tables_AreChosen;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

type
  { SOCKADDR_IN and SOCKADDR_IN6 share the family and the port }
  TAnyAddress = packed record
    Family: Word;
    Port: Word;
    Data: array[0..23] of Byte;
  end;

procedure TNetConnectionsTests.SetUp;
begin
  inherited;
  var Data: TWSAData;
  WSAStartup($0202, Data);
end;

procedure TNetConnectionsTests.TearDown;
begin
  for var Socket in FSockets do
    closesocket(Socket);
  FSockets := nil;
  WSACleanup;
  inherited;
end;

function TNetConnectionsTests.Opened(AIPv6, ATcp: Boolean; out APort: Word): TSocket;
begin
  var Address := Default(TAnyAddress);
  var Size := 16;
  if AIPv6 then
  begin
    Size := 28;
    Address.Family := 23;
    { ::1 after the flow information }
    Address.Data[4 + 15] := 1;
  end
  else
  begin
    Address.Family := 2;
    Address.Data[0] := 127;
    Address.Data[3] := 1;
  end;

  Result := socket(Address.Family, if ATcp then 1 else 2, 0);
  FSockets := FSockets + [Result];
  Chk.AreEqual(0, bind(Result, @Address, Size), 'bind');
  if ATcp then
    Chk.AreEqual(0, listen(Result, 5), 'listen');
  Chk.AreEqual(0, getsockname(Result, @Address, @Size), 'getsockname');
  APort := Swap(Address.Port);
end;

procedure TNetConnectionsTests.CheckPort(AIPv6, ATcp: Boolean);
begin
  var Port: Word;
  Opened(AIPv6, ATcp, Port);

  var Found := False;
  for var Item in TNetConnections.FindPort(Port) do
  begin
    if (Item.IsIPv6 <> AIPv6) or (Item.IsTcp <> ATcp) then
      Continue;
    Found := True;
    Chk.AreEqual(if AIPv6 then '::1' else '127.0.0.1', Item.LocalAddress);
    Chk.IsTrue(Item.IsListening);
    Chk.AreEqual('', Item.RemoteAddress);
    Chk.AreEqual(if ATcp then 'LISTENING' else '', Item.StateText);
    Chk.IsTrue(Item.ProcessId = GetCurrentProcessId);
    Chk.IsTrue(Item.ProcessKnown);
    Chk.AreEqual(ExtractFileName(ParamStr(0)).ToLower, Item.ProcessName.ToLower);
  end;
  Chk.IsTrue(Found, Port.ToString);
end;

procedure TNetConnectionsTests.Tcp4_Listening;
begin
  CheckPort(False, True);
end;

procedure TNetConnectionsTests.Tcp6_Listening;
begin
  CheckPort(True, True);
end;

procedure TNetConnectionsTests.Udp4;
begin
  CheckPort(False, False);
end;

procedure TNetConnectionsTests.Udp6;
begin
  CheckPort(True, False);
end;

procedure TNetConnectionsTests.Tcp4_BothEndsOfAConnection;
begin
  var Port: Word;
  Opened(False, True, Port);

  var Address := Default(TAnyAddress);
  Address.Family := 2;
  Address.Port := Swap(Port);
  Address.Data[0] := 127;
  Address.Data[3] := 1;
  var Client := socket(2, 1, 0);
  FSockets := FSockets + [Client];
  Chk.AreEqual(0, connect(Client, @Address, 16));

  var AtServer := 0;
  var AtClient := 0;
  for var Item in TNetConnections.List([ntTcp4]) do
  begin
    if Item.State <> tsEstablished then
      Continue;
    if Item.LocalPort = Port then
    begin
      Inc(AtServer);
      Chk.AreEqual('127.0.0.1', Item.RemoteAddress);
    end;
    if Item.RemotePort = Port then
      Inc(AtClient);
  end;
  Chk.AreEqual(1, AtServer);
  Chk.AreEqual(1, AtClient);
end;

procedure TNetConnectionsTests.FindProcess_IsThisOne;
begin
  var Port: Word;
  Opened(False, True, Port);
  Opened(False, False, Port);
  Chk.AreEqual(2, Length(TNetConnections.FindProcess(GetCurrentProcessId, [ntTcp4, ntUdp4])));
end;

procedure TNetConnectionsTests.FindPort_FreeOne;
begin
  { port 0 is nobody's }
  for var Item in TNetConnections.Listening do
    Chk.IsTrue(Item.LocalPort <> 0);
end;

procedure TNetConnectionsTests.List_NamesOrSaysItHasNone;
begin
  for var Item in TNetConnections.List do
  begin
    Chk.AreEqual(Item.ProcessKnown, Item.ProcessName <> '');
    Chk.IsTrue(Item.ProcessText <> '');
    if Item.IsTcp then
      Chk.IsTrue(Item.State <> tsNone)
    else
      Chk.IsTrue(Item.State = tsNone);
  end;

  var Unknown := Default(TNetConnection);
  Unknown.ProcessId := 1234;
  Chk.Contains(Unknown.ProcessText, '1234');
end;

procedure TNetConnectionsTests.Tables_AreChosen;
begin
  for var Item in TNetConnections.List([ntUdp6]) do
    Chk.IsTrue(Item.Table = ntUdp6);
  Chk.AreEqual(0, Length(TNetConnections.List([])));
end;

initialization
  RegisterTest(TNetConnectionsTests);

end.
