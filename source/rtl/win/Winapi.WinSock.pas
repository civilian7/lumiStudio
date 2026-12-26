unit Winapi.WinSock;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

{ Delphi's Winapi.WinSock: Windows Sockets 1.1's names on the generated Win32.* units (tools\win32gen). The types and
  most functions are passed on; what Delphi's unit declares in another form than Winapi.Winsock2 is declared here:
  an address is a sockaddr_in, a buffer is an untyped parameter. The functions are ws2_32.dll's (Delphi's are
  wsock32.dll's), so the IP_* socket options have Windows Sockets 2's numbers: the 1.1 numbers mean other options there.
  Nothing calls WSAStartup: a program does, as with Delphi's. }

interface

uses
  Winapi.Windows,
  export Win32.Networking.WinSock,
  export Win32.Delphi;

type
  { the metadata's SOCKET is SOCKET_: the function socket has the name }
  TSocket = SOCKET_;
  { winsock.h's integer names, the same types as Winapi.Winsock2's. Delphi's WinSock has a signed u_long: an address
    compared with -1 is not equal here (the compiler warns), compared with INADDR_NONE it is }
  u_char = Byte;
  u_short = Word;
  u_int = Cardinal;
  u_long = Cardinal;

  { an address as bytes and as words (in_addr's S_un_b and S_un_w) }
  SunB = IN_ADDR_S_un_e__Union_S_un_b_e__Struct;
  SunW = IN_ADDR_S_un_e__Union_S_un_w_e__Struct;

  { Delphi's WinSock: every address is an Internet one }
  TSockAddr = SOCKADDR_IN;
  PSockAddr = ^TSockAddr;

  { sockaddr's name of the family, which Delphi's sockaddr_in has beside its own }
  TSockAddrInHelper = record helper for SOCKADDR_IN
  private
    function GetFamily: u_short;
    procedure SetFamily(AFamily: u_short);
  public
    property sa_family: u_short read GetFamily write SetFamily;
  end;

  { winsock.h's macro h_addr as Delphi's hostent has it: the list itself, so h_addr^ is the first address }
  THostEntHelper = record helper for HOSTENT
  private
    function GetAddressList: PPAnsiChar;
  public
    property h_addr: PPAnsiChar read GetAddressList;
  end;

const
  PF_UNSPEC = AF_UNSPEC;
  PF_INET = AF_INET;

  WSANO_ADDRESS = WSANO_DATA;
  HOST_NOT_FOUND = WSAHOST_NOT_FOUND;
  TRY_AGAIN = WSATRY_AGAIN;
  NO_RECOVERY = WSANO_RECOVERY;
  NO_DATA = WSANO_DATA;
  NO_ADDRESS = WSANO_ADDRESS;

  { the Berkeley names of the errors }
  EWOULDBLOCK = WSAEWOULDBLOCK;
  EINPROGRESS = WSAEINPROGRESS;
  EALREADY = WSAEALREADY;
  ENOTSOCK = WSAENOTSOCK;
  EDESTADDRREQ = WSAEDESTADDRREQ;
  EMSGSIZE = WSAEMSGSIZE;
  EPROTOTYPE = WSAEPROTOTYPE;
  ENOPROTOOPT = WSAENOPROTOOPT;
  EPROTONOSUPPORT = WSAEPROTONOSUPPORT;
  ESOCKTNOSUPPORT = WSAESOCKTNOSUPPORT;
  EOPNOTSUPP = WSAEOPNOTSUPP;
  EPFNOSUPPORT = WSAEPFNOSUPPORT;
  EAFNOSUPPORT = WSAEAFNOSUPPORT;
  EADDRINUSE = WSAEADDRINUSE;
  EADDRNOTAVAIL = WSAEADDRNOTAVAIL;
  ENETDOWN = WSAENETDOWN;
  ENETUNREACH = WSAENETUNREACH;
  ENETRESET = WSAENETRESET;
  ECONNABORTED = WSAECONNABORTED;
  ECONNRESET = WSAECONNRESET;
  ENOBUFS = WSAENOBUFS;
  EISCONN = WSAEISCONN;
  ENOTCONN = WSAENOTCONN;
  ESHUTDOWN = WSAESHUTDOWN;
  ETOOMANYREFS = WSAETOOMANYREFS;
  ETIMEDOUT = WSAETIMEDOUT;
  ECONNREFUSED = WSAECONNREFUSED;
  ELOOP = WSAELOOP;
  ENAMETOOLONG = WSAENAMETOOLONG;
  EHOSTDOWN = WSAEHOSTDOWN;
  EHOSTUNREACH = WSAEHOSTUNREACH;
  ENOTEMPTY = WSAENOTEMPTY;
  EPROCLIM = WSAEPROCLIM;
  EUSERS = WSAEUSERS;
  EDQUOT = WSAEDQUOT;
  ESTALE = WSAESTALE;
  EREMOTE = WSAEREMOTE;

{ Without "overload": the generated forms are not candidates beside these. A pointer variable given as Buf must mean the
  variable, as in Delphi, and not be taken for the generated PAnsiChar. }
function accept(s: TSocket; addr: PSockAddr; addrlen: PInteger): TSocket; stdcall;
  external 'ws2_32.dll' name 'accept';
function bind(s: TSocket; var addr: TSockAddr; namelen: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'bind';
function connect(s: TSocket; var name: TSockAddr; namelen: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'connect';
function getpeername(s: TSocket; var name: TSockAddr; var namelen: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'getpeername';
function getsockname(s: TSocket; var name: TSockAddr; var namelen: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'getsockname';
function getsockopt(s: TSocket; level, optname: Integer; optval: PAnsiChar; var optlen: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'getsockopt';
function recv(s: TSocket; var Buf; len, flags: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'recv';
function recvfrom(s: TSocket; var Buf; len, flags: Integer; var from: TSockAddr; var fromlen: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'recvfrom';
function send(s: TSocket; const Buf; len, flags: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'send';
function sendto(s: TSocket; const Buf; len, flags: Integer; var addrto: TSockAddr; tolen: Integer): Integer; stdcall;
  external 'ws2_32.dll' name 'sendto';
function gethostbyaddr(addr: Pointer; len, addrtype: Integer): PHOSTENT; stdcall;
  external 'ws2_32.dll' name 'gethostbyaddr';
function WSARecvEx(s: TSocket; var buf; len: Integer; var flags: Integer): Integer; stdcall;
  external 'mswsock.dll' name 'WSARecvEx';
function __WSAFDIsSet(s: TSocket; var FDSet: TFDSet): BOOL; stdcall;
  external 'ws2_32.dll' name '__WSAFDIsSet';
function AcceptEx(sListenSocket, sAcceptSocket: TSocket; lpOutputBuffer: Pointer;
  dwReceiveDataLength, dwLocalAddressLength, dwRemoteAddressLength: DWORD; var lpdwBytesReceived: DWORD;
  lpOverlapped: POverlapped): BOOL; stdcall;
  external 'mswsock.dll' name 'AcceptEx';
procedure GetAcceptExSockaddrs(lpOutputBuffer: Pointer;
  dwReceiveDataLength, dwLocalAddressLength, dwRemoteAddressLength: DWORD;
  var LocalSockaddr: PSockAddr; var LocalSockaddrLength: Integer;
  var RemoteSockaddr: PSockAddr; var RemoteSockaddrLength: Integer); stdcall;
  external 'mswsock.dll' name 'GetAcceptExSockaddrs';

{ The argument is 32 bits whichever sign the variable has: Delphi's u_long is a Longint, and code names either }
function ioctlsocket(s: TSocket; cmd: Integer; var arg: u_long): Integer; overload; stdcall;
  external 'ws2_32.dll' name 'ioctlsocket';
function ioctlsocket(s: TSocket; cmd: Integer; var arg: Longint): Integer; overload; stdcall;
  external 'ws2_32.dll' name 'ioctlsocket';

{ winsock.h's macros for the messages of the WSAAsync functions (LPARAM is 64 bits: a message's goes in as it is) }
function WSAMakeSyncReply(Buflen, Error: Word): Longint;
function WSAMakeSelectReply(Event, Error: Word): Longint;
function WSAGetAsyncBuflen(Param: LPARAM): Word;
function WSAGetAsyncError(Param: LPARAM): Word;
function WSAGetSelectEvent(Param: LPARAM): Word;
function WSAGetSelectError(Param: LPARAM): Word;

{ winsock.h's macros for the sets of select. FD_SET hides the type of the name: that is TFDSet }
procedure FD_CLR(Socket: TSocket; var FDSet: TFDSet);
function FD_ISSET(Socket: TSocket; var FDSet: TFDSet): Boolean;
procedure FD_SET(Socket: TSocket; var FDSet: TFDSet);
procedure FD_ZERO(var FDSet: TFDSet);

implementation

function TSockAddrInHelper.GetFamily: u_short;
begin
  Result := Self.sin_family;
end;

procedure TSockAddrInHelper.SetFamily(AFamily: u_short);
begin
  Self.sin_family := AFamily;
end;

function THostEntHelper.GetAddressList: PPAnsiChar;
begin
  Result := Self.h_addr_list;
end;

function WSAMakeSyncReply(Buflen, Error: Word): Longint;
begin
  Result := Longint(Buflen or (Cardinal(Error) shl 16));
end;

function WSAMakeSelectReply(Event, Error: Word): Longint;
begin
  Result := Longint(Event or (Cardinal(Error) shl 16));
end;

function WSAGetAsyncBuflen(Param: LPARAM): Word;
begin
  Result := Word(Param and $FFFF);
end;

function WSAGetAsyncError(Param: LPARAM): Word;
begin
  Result := Word((Param shr 16) and $FFFF);
end;

function WSAGetSelectEvent(Param: LPARAM): Word;
begin
  Result := Word(Param and $FFFF);
end;

function WSAGetSelectError(Param: LPARAM): Word;
begin
  Result := Word((Param shr 16) and $FFFF);
end;

procedure FD_CLR(Socket: TSocket; var FDSet: TFDSet);
begin
  var Kept: Cardinal := 0;
  var Position: Cardinal := 0;

  while Position < FDSet.fd_count do
  begin
    if FDSet.fd_array[Position] <> Socket then
    begin
      FDSet.fd_array[Kept] := FDSet.fd_array[Position];
      Inc(Kept);
    end;
    Inc(Position);
  end;

  FDSet.fd_count := Kept;
end;

function FD_ISSET(Socket: TSocket; var FDSet: TFDSet): Boolean;
begin
  Result := __WSAFDIsSet(Socket, FDSet);
end;

procedure FD_SET(Socket: TSocket; var FDSet: TFDSet);
begin
  { a full set stays as it is, as with the macro: select would read past the array }
  if FDSet.fd_count < Cardinal(Length(FDSet.fd_array)) then
  begin
    FDSet.fd_array[FDSet.fd_count] := Socket;
    Inc(FDSet.fd_count);
  end;
end;

procedure FD_ZERO(var FDSet: TFDSet);
begin
  FDSet.fd_count := 0;
end;

end.
