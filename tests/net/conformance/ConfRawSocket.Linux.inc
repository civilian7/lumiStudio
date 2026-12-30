{ what ConfRawSocket calls, over the C library of Linux }

function LibSocket(AFamily, AKind, AProtocol: Integer): Integer; cdecl; external 'c' name 'socket';
function LibBind(ASocket: Integer; var AAddr: TRawSockAddrIn; ALen: Integer): Integer; cdecl; external 'c' name 'bind';
function LibListen(ASocket, ABacklog: Integer): Integer; cdecl; external 'c' name 'listen';
function LibAccept(ASocket: Integer; AAddr, ALen: Pointer): Integer; cdecl; external 'c' name 'accept';
function LibConnect(ASocket: Integer; var AAddr: TRawSockAddrIn; ALen: Integer): Integer; cdecl; external 'c' name 'connect';
function LibSend(ASocket: Integer; ABuf: Pointer; ALen: NativeUInt; AFlags: Integer): NativeInt; cdecl; external 'c' name 'send';
function LibRecv(ASocket: Integer; ABuf: Pointer; ALen: NativeUInt; AFlags: Integer): NativeInt; cdecl; external 'c' name 'recv';
function LibPoll(AItems: Pointer; ACount: NativeUInt; ATimeoutMs: Integer): Integer; cdecl; external 'c' name 'poll';
function LibShutdown(ASocket, AHow: Integer): Integer; cdecl; external 'c' name 'shutdown';
function LibSetOption(ASocket, ALevel, AName: Integer; AValue: Pointer; ASize: Integer): Integer; cdecl; external 'c' name 'setsockopt';
function LibClose(ASocket: Integer): Integer; cdecl; external 'c' name 'close';
function LibGetSockName(ASocket: Integer; var AAddr: TRawSockAddrIn; var ALen: Integer): Integer; cdecl; external 'c' name 'getsockname';

{ -1 becomes RawInvalidSocket; closed in the programs a test starts }
function WsSocket(AFamily, AKind, AProtocol: Integer): TRawSocket;
begin
  Result := TRawSocket(NativeInt(LibSocket(AFamily, AKind or $80000, AProtocol)));
end;

function WsBind(ASocket: TRawSocket; var AAddr: TRawSockAddrIn; ALen: Integer): Integer;
begin
  Result := LibBind(Integer(ASocket), AAddr, ALen);
end;

function WsListen(ASocket: TRawSocket; ABacklog: Integer): Integer;
begin
  Result := LibListen(Integer(ASocket), ABacklog);
end;

function WsAccept(ASocket: TRawSocket; AAddr, ALen: Pointer): TRawSocket;
begin
  Result := TRawSocket(NativeInt(LibAccept(Integer(ASocket), AAddr, ALen)));
end;

function WsConnect(ASocket: TRawSocket; var AAddr: TRawSockAddrIn; ALen: Integer): Integer;
begin
  Result := LibConnect(Integer(ASocket), AAddr, ALen);
end;

{ MSG_NOSIGNAL: a closed connection is an answer, not SIGPIPE }
function WsSend(ASocket: TRawSocket; ABuf: Pointer; ALen, AFlags: Integer): Integer;
begin
  Result := Integer(LibSend(Integer(ASocket), ABuf, NativeUInt(ALen), AFlags or $4000));
end;

function WsRecv(ASocket: TRawSocket; ABuf: Pointer; ALen, AFlags: Integer): Integer;
begin
  Result := Integer(LibRecv(Integer(ASocket), ABuf, NativeUInt(ALen), AFlags));
end;

function WsShutdown(ASocket: TRawSocket; AHow: Integer): Integer;
begin
  Result := LibShutdown(Integer(ASocket), AHow);
end;

function WsSetOption(ASocket: TRawSocket; ALevel, AName: Integer; AValue: Pointer; ASize: Integer): Integer;
begin
  Result := LibSetOption(Integer(ASocket), ALevel, AName, AValue, ASize);
end;

function WsCloseSocket(ASocket: TRawSocket): Integer;
begin
  Result := LibClose(Integer(ASocket));
end;

function WsGetSockName(ASocket: TRawSocket; var AAddr: TRawSockAddrIn; var ALen: Integer): Integer;
begin
  Result := LibGetSockName(Integer(ASocket), AAddr, ALen);
end;

function WsHtons(AValue: Word): Word;
begin
  Result := Swap(AValue);
end;

function WsNtohs(AValue: Word): Word;
begin
  Result := Swap(AValue);
end;

type
  TRawPoll = record
    Socket: Integer;
    Events, Answered: SmallInt;
  end;

function Readable(ASocket: TRawSocket; ATimeoutMs: Integer): Boolean;
var
  Item: TRawPoll;
begin
  Item.Socket := Integer(ASocket);
  Item.Events := 1;
  Item.Answered := 0;
  Result := LibPoll(@Item, 1, ATimeoutMs) = 1;
end;
