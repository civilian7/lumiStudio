{ The socket calls of ScriptedServer on Linux, by the C library, under Winsock's names. }

const
  AF_INET = 2;
  SOCK_STREAM = 1;
  SD_SEND = 1;
  INVALID_SOCKET = -1;
  { a peer that is gone is told by the result, not by a signal that ends the program }
  MSG_NOSIGNAL = $4000;

type
  SOCKADDR_IN = packed record
    sin_family: Word;
    sin_port: Word;
    sin_addr: array[0..3] of Byte;
    Zero: array[0..7] of Byte;
  end;

function LibSocket(AFamily, AKind, AProtocol: Integer): Integer; cdecl; external 'c' name 'socket';
function LibBind(ASocket: Integer; AName: Pointer; ASize: Integer): Integer; cdecl; external 'c' name 'bind';
function LibListen(ASocket, ACount: Integer): Integer; cdecl; external 'c' name 'listen';
function LibAccept(ASocket: Integer; AName, ASize: Pointer): Integer; cdecl; external 'c' name 'accept';
function LibName(ASocket: Integer; AName: Pointer; ASize: PInteger): Integer; cdecl; external 'c' name 'getsockname';
function LibSend(ASocket: Integer; AData: Pointer; ASize: NativeUInt; AFlags: Integer): NativeInt; cdecl; external 'c' name 'send';
function LibRecv(ASocket: Integer; AData: Pointer; ASize: NativeUInt; AFlags: Integer): NativeInt; cdecl; external 'c' name 'recv';
function LibShutdown(ASocket, AHow: Integer): Integer; cdecl; external 'c' name 'shutdown';
function LibClose(ASocket: Integer): Integer; cdecl; external 'c' name 'close';

function accept(ASocket: NativeUInt; AName, ASize: Pointer): Integer;
begin
  Result := LibAccept(Integer(ASocket), AName, ASize);
end;

function send(ASocket: NativeUInt; AData: Pointer; ASize, AFlags: Integer): Integer;
begin
  Result := LibSend(Integer(ASocket), AData, ASize, AFlags or MSG_NOSIGNAL);
end;

function recv(ASocket: NativeUInt; AData: Pointer; ASize, AFlags: Integer): Integer;
begin
  Result := LibRecv(Integer(ASocket), AData, ASize, AFlags);
end;

function shutdown(ASocket: NativeUInt; AHow: Integer): Integer;
begin
  Result := LibShutdown(Integer(ASocket), AHow);
end;

function closesocket(ASocket: NativeUInt): Integer;
begin
  { close alone does not wake a thread that waits in accept }
  LibShutdown(Integer(ASocket), 2);
  Result := LibClose(Integer(ASocket));
end;

{ a socket that listens at a free port of 127.0.0.1 }
function ListenHere(out APort: Word): NativeUInt;
begin
  Result := NativeUInt(LibSocket(AF_INET, SOCK_STREAM, 0));
  var Address := Default(SOCKADDR_IN);
  Address.sin_family := AF_INET;
  Address.sin_addr[0] := 127;
  Address.sin_addr[3] := 1;
  LibBind(Integer(Result), @Address, SizeOf(Address));
  LibListen(Integer(Result), 16);
  var Size: Integer := SizeOf(Address);
  LibName(Integer(Result), @Address, @Size);
  APort := Swap(Address.sin_port);
end;
