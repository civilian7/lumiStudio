{ the socket functions the stand-in servers take from ws2_32, over the C library of Linux. The unit that includes this has
  TSocketHandle, TSocketAddress and InvalidSocket; its Winsock declarations are for Windows only }

function LibSocket(AFamily, AKind, AProtocol: Integer): Integer; cdecl; external 'c' name 'socket';
function LibBind(ASocket: Integer; AAddress: Pointer; ALength: Integer): Integer; cdecl; external 'c' name 'bind';
function LibListen(ASocket, ABacklog: Integer): Integer; cdecl; external 'c' name 'listen';
function LibAccept(ASocket: Integer; AAddress, ALength: Pointer): Integer; cdecl; external 'c' name 'accept';
function LibName(ASocket: Integer; AAddress: Pointer; var ALength: Integer): Integer; cdecl; external 'c' name 'getsockname';
function LibRecv(ASocket: Integer; ABuffer: Pointer; ALength: NativeUInt; AFlags: Integer): NativeInt; cdecl; external 'c' name 'recv';
function LibSend(ASocket: Integer; ABuffer: Pointer; ALength: NativeUInt; AFlags: Integer): NativeInt; cdecl; external 'c' name 'send';
function LibClose(ASocket: Integer): Integer; cdecl; external 'c' name 'close';
function LibShutdown(ASocket, AHow: Integer): Integer; cdecl; external 'c' name 'shutdown';
function LibControl(ASocket: Integer; ACommand: NativeUInt; var AValue: Cardinal): Integer; cdecl; external 'c' name 'ioctl';

function socket(AFamily, AKind, AProtocol: Integer): TSocketHandle;
begin
  { SOCK_CLOEXEC }
  Result := TSocketHandle(NativeInt(LibSocket(AFamily, AKind or $80000, AProtocol)));
end;

function bind(ASocket: TSocketHandle; var AAddress: TSocketAddress; ALength: Integer): Integer;
begin
  Result := LibBind(Integer(ASocket), @AAddress, ALength);
end;

function listen(ASocket: TSocketHandle; ABacklog: Integer): Integer;
begin
  Result := LibListen(Integer(ASocket), ABacklog);
end;

function accept(ASocket: TSocketHandle; AAddress: Pointer; ALength: Pointer): TSocketHandle;
begin
  Result := TSocketHandle(NativeInt(LibAccept(Integer(ASocket), AAddress, ALength)));
end;

function getsockname(ASocket: TSocketHandle; var AAddress: TSocketAddress; var ALength: Integer): Integer;
begin
  Result := LibName(Integer(ASocket), @AAddress, ALength);
end;

function recv(ASocket: TSocketHandle; ABuffer: Pointer; ALength, AFlags: Integer): Integer;
begin
  Result := Integer(LibRecv(Integer(ASocket), ABuffer, NativeUInt(ALength), AFlags));
end;

{ MSG_NOSIGNAL: a closed connection is an answer, not SIGPIPE }
function send(ASocket: TSocketHandle; ABuffer: Pointer; ALength, AFlags: Integer): Integer;
begin
  Result := Integer(LibSend(Integer(ASocket), ABuffer, NativeUInt(ALength), AFlags or $4000));
end;

{ a thread waiting in accept or recv is woken here by shutdown only; on Windows closing does it }
function closesocket(ASocket: TSocketHandle): Integer;
begin
  LibShutdown(Integer(ASocket), 2);
  Result := LibClose(Integer(ASocket));
end;

function shutdown(ASocket: TSocketHandle; AHow: Integer): Integer;
begin
  Result := LibShutdown(Integer(ASocket), AHow);
end;

function ntohs(AValue: Word): Word;
begin
  Result := Swap(AValue);
end;

{ FIONREAD has another number; it is the only command asked for }
function ioctlsocket(ASocket: TSocketHandle; ACommand: Integer; var AValue: Cardinal): Integer;
begin
  Result := LibControl(Integer(ASocket), $541B, AValue);
end;
