/// <summary>Delphi's names of the RTL that converted code qualifies: System.SysUtils.TBytes, Winapi.WinSock's, a property's id.</summary>
unit SystemNamesTests;

interface

{$REGION 'uses'}
uses
  Winapi.Windows,
  Winapi.ActiveX,
  Winapi.WinSock,
  System.SysUtils,
  System.Types,
  System.TypInfo,
  System.UITypes,
  Vcl.Graphics,
  Vcl.GraphUtil,
  Vcl.Color,
  Vcl.ImgList,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TSystemNamesTests = class(TTestCase)
  published
    procedure TBytes_OfSysUtilsIsSystems;
    procedure TBytes_OverloadsTakeEither;
    procedure WinSock_QualifiedByTheShortName;
    procedure WinSock_RecordsHaveTheirSizes;
    procedure WinSock_AnAddressIsAnInternetOne;
    procedure WinSock_SetsOfSelect;
    procedure WinSock_MessageMacros;
    procedure WinSock_DatagramToItself;
    procedure PropID_IsAPropertySetsId;
    procedure WebColorName_OrItsNumbers;
    procedure ImageList_GetBitmap;
  end;

implementation

function NamedOf(const AValue: System.SysUtils.TBytes): string; overload;
begin
  Result := 'bytes';
end;

function NamedOf(const AValue: string): string; overload;
begin
  Result := 'string';
end;

function NamedOf(const AValue: array of Word): string; overload;
begin
  Result := 'words';
end;

procedure Refill(var AValue: System.TBytes);
begin
  AValue := [7, 8];
end;

{ TSystemNamesTests }

procedure TSystemNamesTests.TBytes_OfSysUtilsIsSystems;
begin
  Chk.IsTrue(TypeInfo(System.SysUtils.TBytes) = TypeInfo(System.TBytes), 'one type information');
  Chk.IsTrue(TypeInfo(TBytes) = TypeInfo(System.TBytes), 'and the plain name');
  Chk.AreEqual('TBytes', string(PTypeInfo(TypeInfo(System.SysUtils.TBytes))^.Name), 'its name');

  { a var parameter takes the same type only }
  var Bytes: System.SysUtils.TBytes := [1];
  Refill(Bytes);
  Chk.AreEqual(2, Length(Bytes), 'given as a var parameter');
end;

procedure TSystemNamesTests.TBytes_OverloadsTakeEither;
begin
  var OfSystem: System.TBytes := [1, 2];
  var OfSysUtils: SysUtils.TBytes := OfSystem;
  Chk.AreEqual('bytes', NamedOf(OfSystem), 'System.TBytes');
  Chk.AreEqual('bytes', NamedOf(OfSysUtils), 'SysUtils.TBytes');
  Chk.AreEqual('AB', TEncoding.ASCII.GetString(System.SysUtils.TBytes.Create(65, 66)), 'its constructor');
end;

procedure TSystemNamesTests.WinSock_QualifiedByTheShortName;
begin
  Chk.AreEqual($5000, WinSock.htons(80), 'htons');
  Chk.AreEqual(80, WinSock.ntohs($5000), 'ntohs');

  var Address: WinSock.TInAddr;
  Address.S_addr := WinSock.inet_addr('127.0.0.1');
  Chk.AreEqual(127, Address.S_un_b.s_b1, 'the first byte');
  Chk.AreEqual(1, Address.S_un_b.s_b4, 'the last byte');
  Chk.IsTrue(WinSock.htonl(INADDR_LOOPBACK) = Address.S_addr, 'htonl');
  Chk.AreEqual('127.0.0.1', string(AnsiString(WinSock.inet_ntoa(Address))), 'inet_ntoa');
  Chk.IsTrue(inet_addr('not an address') = INADDR_NONE, 'INADDR_NONE');
end;

procedure TSystemNamesTests.WinSock_RecordsHaveTheirSizes;
begin
  Chk.AreEqual(4, SizeOf(TInAddr), 'in_addr');
  Chk.AreEqual(16, SizeOf(TSockAddrIn), 'sockaddr_in');
  Chk.AreEqual(16, SizeOf(TSockAddr), 'sockaddr');
  Chk.AreEqual(8, SizeOf(TSocket), 'a socket');
  Chk.AreEqual(520, SizeOf(TFDSet), 'fd_set');
  Chk.AreEqual(8, SizeOf(TTimeVal), 'timeval');
  Chk.AreEqual(4, SizeOf(TLinger), 'linger');
  Chk.AreEqual(32, SizeOf(THostEnt), 'hostent');
  Chk.AreEqual(32, SizeOf(TServEnt), 'servent');
  Chk.AreEqual(24, SizeOf(TProtoEnt), 'protoent');
  Chk.AreEqual(408, SizeOf(TWSAData), 'WSAData');
end;

procedure TSystemNamesTests.WinSock_AnAddressIsAnInternetOne;
begin
  var Address: TSockAddr;
  FillChar(Address, SizeOf(Address), 0);
  Address.sa_family := AF_INET;
  Address.sin_port := htons(8080);
  Chk.AreEqual(AF_INET, Address.sin_family, 'one family of two names');

  var Internet: PSockAddrIn := @Address;
  Chk.AreEqual(8080, ntohs(Internet^.sin_port), 'the port');
end;

procedure TSystemNamesTests.WinSock_SetsOfSelect;
begin
  var Sockets: TFDSet;
  FD_ZERO(Sockets);
  for var I := 1 to FD_SETSIZE + 1 do
    FD_SET(TSocket(I), Sockets);
  Chk.AreEqual(FD_SETSIZE, Integer(Sockets.fd_count), 'no more than it holds');

  FD_CLR(TSocket(2), Sockets);
  Chk.AreEqual(FD_SETSIZE - 1, Integer(Sockets.fd_count), 'one less');
  Chk.IsTrue(FD_ISSET(TSocket(1), Sockets), 'the first is in it');
  Chk.IsFalse(FD_ISSET(TSocket(2), Sockets), 'the cleared one is not');
  Chk.IsTrue(FD_ISSET(TSocket(FD_SETSIZE), Sockets), 'the last is');
end;

procedure TSystemNamesTests.WinSock_MessageMacros;
begin
  var Reply := WSAMakeSelectReply(FD_CLOSE, WSAECONNRESET);
  Chk.AreEqual(FD_CLOSE, WSAGetSelectEvent(Reply), 'the event');
  Chk.AreEqual(WSAECONNRESET, WSAGetSelectError(Reply), 'the error');
  Chk.AreEqual(ECONNRESET, WSAGetAsyncError(WSAMakeSyncReply(12, WSAECONNRESET)), 'of a lookup');
  Chk.AreEqual(12, WSAGetAsyncBuflen(WSAMakeSyncReply(12, WSAECONNRESET)), 'its length');
  { a reply of a negative Longint, as a message carries it }
  Chk.AreEqual($8001, WSAGetSelectError(LPARAM(WSAMakeSelectReply(1, $8001))), 'the top bit');
end;

procedure TSystemNamesTests.WinSock_DatagramToItself;
begin
  var Data: WinSock.TWSAData;
  Chk.AreEqual(0, WSAStartup($0101, Data), 'WSAStartup');
  try
    Chk.AreEqual($0101, Data.wVersion, 'the version asked for');

    var HostName: array[0..255] of AnsiChar;
    Chk.AreEqual(0, gethostname(HostName, SizeOf(HostName)), 'gethostname');
    Chk.IsTrue(HostName[0] <> #0, 'the computer has a name');

    var Host: PHostEnt := gethostbyname('localhost');
    Chk.IsTrue(Host <> nil, 'localhost');
    Chk.AreEqual(127, PInAddr(Host^.h_addr^)^.S_un_b.s_b1, 'its first address');

    var Mailbox := socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP);
    Chk.IsTrue(Mailbox <> INVALID_SOCKET, 'socket');
    try
      { on this computer only: the loopback address and a port Windows picks }
      var Address: TSockAddrIn;
      FillChar(Address, SizeOf(Address), 0);
      Address.sin_family := AF_INET;
      Address.sin_addr.S_addr := htonl(INADDR_LOOPBACK);
      Chk.AreEqual(0, bind(Mailbox, Address, SizeOf(Address)), 'bind');
      var AddressSize: Integer := SizeOf(Address);
      Chk.AreEqual(0, getsockname(Mailbox, Address, AddressSize), 'getsockname');

      { a pointer is a value like any other: its own bytes go, not what it points at }
      var Sent: Pointer := Pointer($1122334455667788);
      Chk.AreEqual(SizeOf(Sent), sendto(Mailbox, Sent, SizeOf(Sent), 0, Address, SizeOf(Address)), 'sendto');

      var Readable: TFDSet;
      FD_ZERO(Readable);
      FD_SET(Mailbox, Readable);
      var Patience: TTimeVal;
      Patience.tv_sec := 5;
      Patience.tv_usec := 0;
      Chk.AreEqual(1, select(0, @Readable, nil, nil, @Patience), 'select');

      var Waiting: u_long := 0;
      Chk.AreEqual(0, ioctlsocket(Mailbox, FIONREAD, Waiting), 'ioctlsocket');
      Chk.AreEqual(SizeOf(Sent), Integer(Waiting), 'what waits');
      var NonBlocking: Longint := 1;
      Chk.AreEqual(0, ioctlsocket(Mailbox, FIONBIO, NonBlocking), 'with a Longint');

      var Received: Pointer := nil;
      Chk.AreEqual(SizeOf(Received), recv(Mailbox, Received, SizeOf(Received), 0), 'recv');
      Chk.IsTrue(Received = Sent, 'the pointer itself came');
      Chk.AreEqual(SOCKET_ERROR, recv(Mailbox, Received, SizeOf(Received), 0), 'nothing more');
      Chk.AreEqual(EWOULDBLOCK, WSAGetLastError, 'and it does not wait');
    finally
      closesocket(Mailbox);
    end;
  finally
    WSACleanup;
  end;
end;

procedure TSystemNamesTests.PropID_IsAPropertySetsId;
begin
  var Specification: PROPSPEC;
  Specification.ulKind := PRSPEC_PROPID;
  var Title: TPropID := 2;
  var Given: PPropID := @Title;
  Specification.propid := Given^;
  Chk.AreEqual(2, Integer(Specification.propid), 'PIDSI_TITLE');
  Chk.IsTrue(TypeInfo(PROPID) = TypeInfo(Cardinal), 'a ULONG');
end;

procedure TSystemNamesTests.WebColorName_OrItsNumbers;
begin
  Chk.AreEqual('clWebSnow', ColorToWebColorName(clWebSnow), 'a name');
  Chk.AreEqual('clWebRed', ColorToWebColorName(clRed), 'the name of the same color');
  Chk.AreEqual('clWebCyan', ColorToWebColorName(clWebAqua), 'the first of two names');
  Chk.AreEqual('clWebMagenta', ColorToWebColorName(clFuchsia), 'and of the other two');
  Chk.AreEqual('#0A0B0C', ColorToWebColorName(TColor($0C0B0A)), 'red first');
  Chk.AreEqual(ColorToWebColorName(ColorToRGB(clWindow)), ColorToWebColorName(clWindow), 'a system color as it is now');
end;

procedure TSystemNamesTests.ImageList_GetBitmap;
begin
  var Images := TImageList.Create(nil);
  var Picture := TBitmap.Create;
  try
    Images.Size := 24;
    Images.Items.Add.SvgText := '<svg viewBox="0 0 24 24"><rect x="0" y="0" width="12" height="24" fill="#ff0000"/></svg>';
    { an item with no picture yet }
    Images.Items.Add;

    Picture.SetSize(24, 24);
    Picture.Canvas.Brush.Color := clLime;
    Picture.Canvas.FillRect(Rect(0, 0, 24, 24));
    Chk.IsTrue(Images.GetBitmap(0, Picture), 'a picture');
    Chk.AreEqual(Integer(clRed), Integer(Picture.Canvas.Pixels[5, 12]), 'what it draws');
    Chk.AreEqual(Integer(clLime), Integer(Picture.Canvas.Pixels[18, 12]), 'what was there where it draws nothing');

    Picture.SetSize(7, 9);
    Chk.IsFalse(Images.GetBitmap(-1, Picture), 'before the first');
    Chk.IsFalse(Images.GetBitmap(2, Picture), 'after the last');
    Chk.IsFalse(Images.GetBitmap(1, Picture), 'an empty item');
    Chk.IsFalse(Images.GetBitmap(0, nil), 'no bitmap');
    Chk.AreEqual(7, Picture.Width, 'the bitmap stays when there is none');
    Chk.AreEqual(9, Picture.Height, 'its height too');

    Chk.IsTrue(Images.GetBitmap(0, Picture), 'again');
    Chk.AreEqual(24, Picture.Width, 'the size of the list');
    Chk.AreEqual(24, Picture.Height, 'and its height');
  finally
    Picture.Free;
    Images.Free;
  end;
end;

initialization
  RegisterTest(TSystemNamesTests);

end.
