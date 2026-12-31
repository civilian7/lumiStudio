{ what TestSocket calls, over the C library of Linux. Its numbers stay Windows': they are translated here }

function LibSocket(AFamily, AKind, AProtocol: Integer): Integer; cdecl; external 'c' name 'socket';
function LibConnect(ASocket: Integer; AName: Pointer; ASize: Integer): Integer; cdecl; external 'c' name 'connect';
function LibSend(ASocket: Integer; AData: Pointer; ASize: NativeUInt; AFlags: Integer): NativeInt; cdecl; external 'c' name 'send';
function LibRecv(ASocket: Integer; AData: Pointer; ASize: NativeUInt; AFlags: Integer): NativeInt; cdecl; external 'c' name 'recv';
function LibPoll(AItems: Pointer; ACount: NativeUInt; ATimeoutMs: Integer): Integer; cdecl; external 'c' name 'poll';
function LibShutdown(ASocket, AHow: Integer): Integer; cdecl; external 'c' name 'shutdown';
function LibClose(ASocket: Integer): Integer; cdecl; external 'c' name 'close';
function LibSetOption(ASocket, ALevel, AOption: Integer; AValue: Pointer; ASize: Integer): Integer; cdecl; external 'c' name 'setsockopt';
function LibBind(ASocket: Integer; AName: Pointer; ASize: Integer): Integer; cdecl; external 'c' name 'bind';
function LibListen(ASocket, ACount: Integer): Integer; cdecl; external 'c' name 'listen';
function LibAccept(ASocket: Integer; AName, ASize: Pointer): Integer; cdecl; external 'c' name 'accept';
function LibName(ASocket: Integer; AName: Pointer; var ASize: Integer): Integer; cdecl; external 'c' name 'getsockname';

const
  WindowsInet6 = 23;
  LinuxInet6 = 10;

{ AF_INET6 has another number }
procedure TranslateName(AName: Pointer);
begin
  if PWord(AName)^ = WindowsInet6 then
    PWord(AName)^ := LinuxInet6;
end;

function t_socket(AFamily, AKind, AProtocol: Integer): NativeUInt;
begin
  if AFamily = WindowsInet6 then
    AFamily := LinuxInet6;
  { closed in the programs a test starts }
  Result := NativeUInt(NativeInt(LibSocket(AFamily, AKind or $80000, AProtocol)));
end;

function t_connect(ASocket: NativeUInt; AName: Pointer; ASize: Integer): Integer;
begin
  TranslateName(AName);
  Result := LibConnect(Integer(ASocket), AName, ASize);
end;

{ MSG_NOSIGNAL: a closed connection is an answer, not SIGPIPE }
function t_send(ASocket: NativeUInt; AData: Pointer; ASize, AFlags: Integer): Integer;
begin
  Result := Integer(LibSend(Integer(ASocket), AData, NativeUInt(ASize), AFlags or $4000));
end;

function t_recv(ASocket: NativeUInt; AData: Pointer; ASize, AFlags: Integer): Integer;
begin
  Result := Integer(LibRecv(Integer(ASocket), AData, NativeUInt(ASize), AFlags));
end;

type
  TPollItem = record
    Socket: Integer;
    Events, Answered: SmallInt;
  end;

{ one socket, for reading: all that is asked here }
function t_select(ACount: Integer; AReads, AWrites, AErrors, ATime: Pointer): Integer;
var
  Item: TPollItem;
type
  PSocketSet = ^TSocketSet;
  PWaitTime = ^TWaitTime;
begin
  Item.Socket := Integer(PSocketSet(AReads)^.Sockets[0]);
  Item.Events := 1;
  Item.Answered := 0;
  Result := LibPoll(@Item, 1, PWaitTime(ATime)^.Seconds * 1000 + PWaitTime(ATime)^.Micro div 1000);
end;

function t_shutdown(ASocket: NativeUInt; AHow: Integer): Integer;
begin
  Result := LibShutdown(Integer(ASocket), AHow);
end;

function t_close(ASocket: NativeUInt): Integer;
begin
  Result := LibClose(Integer(ASocket));
end;

function t_setopt(ASocket: NativeUInt; ALevel, AOption: Integer; AValue: Pointer; ASize: Integer): Integer;
type
  PLinger = ^TLinger;
begin
  { SO_LINGER: two Integers here. The other one asked for, SO_EXCLUSIVEADDRUSE, is what Linux does anyway }
  if AOption <> $80 then
    Exit(0);
  var Values: array[0..1] of Integer;
  Values[0] := PLinger(AValue)^.OnOff;
  Values[1] := PLinger(AValue)^.Seconds;
  Result := LibSetOption(Integer(ASocket), 1, 13, @Values, SizeOf(Values));
end;

function t_bind(ASocket: NativeUInt; AName: Pointer; ASize: Integer): Integer;
begin
  TranslateName(AName);
  Result := LibBind(Integer(ASocket), AName, ASize);
end;

function t_listen(ASocket: NativeUInt; ACount: Integer): Integer;
begin
  Result := LibListen(Integer(ASocket), ACount);
end;

function t_accept(ASocket: NativeUInt; AName, ASize: Pointer): NativeUInt;
begin
  Result := NativeUInt(NativeInt(LibAccept(Integer(ASocket), AName, ASize)));
end;

function t_name(ASocket: NativeUInt; AName: Pointer; var ASize: Integer): Integer;
begin
  Result := LibName(Integer(ASocket), AName, ASize);
end;

function t_error: Integer;
begin
  Result := GetLastOSError;
end;
