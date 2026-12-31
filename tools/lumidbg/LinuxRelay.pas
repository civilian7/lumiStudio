unit LinuxRelay;

{ The program debugged in a terminal (lumidbg --terminal <path> run ...): the debugger's own input and output are the
  terminal, which the program inherits, so its commands and events go through a socket. The other end is a second
  lumidbg (lumidbg --relay <path>) that the IDE starts on pipes: it copies its input to the socket and the socket to its
  output. Linux only: Windows' debugger has the IDE's named pipes. }

interface

{ the debugger's end: connects to the relay at APath, waiting for it at most 30 seconds; -1 when it did not come }
function ConnectToRelay(const APath: string): Integer;
{ The relay: makes the folder of APath (nobody else's: it fails when it is there), waits for the debugger at most
  30 seconds, then copies both ways until the debugger closes. The end of its input is passed on: the debugger stops.
  Returns the exit code }
function RunRelay(const APath: string): Integer;

implementation

uses
  SysUtils, BaseUnix, UnixType, InitC;

const
  StartLimit = 30000;
  AF_UNIX = 1;
  SOCK_STREAM = 1;
  SOCK_CLOEXEC = $80000;
  SHUT_WR = 1;
  POLLIN = 1;

type
  TSocketAddress = packed record
    Family: Word;
    Path: array[0..107] of AnsiChar;
  end;

  TPollEntry = record
    Handle: cint;
    Wanted, Got: SmallInt;
  end;

function socket(ADomain, AType, AProtocol: cint): cint; cdecl; external 'c' name 'socket';
function connect(ASocket: cint; AAddress: Pointer; ASize: cuint): cint; cdecl; external 'c' name 'connect';
function bind(ASocket: cint; AAddress: Pointer; ASize: cuint): cint; cdecl; external 'c' name 'bind';
function listen(ASocket, ACount: cint): cint; cdecl; external 'c' name 'listen';
function accept(ASocket: cint; AAddress, ASize: Pointer): cint; cdecl; external 'c' name 'accept';
function shutdown(ASocket, AHow: cint): cint; cdecl; external 'c' name 'shutdown';
function poll(AEntries: Pointer; ACount: culong; ATimeout: cint): cint; cdecl; external 'c' name 'poll';

function AddressOf(const APath: string; out AAddress: TSocketAddress): Boolean;
begin
  AAddress := Default(TSocketAddress);
  AAddress.Family := AF_UNIX;
  var Bytes: RawByteString := UTF8Encode(APath);
  Result := (Bytes <> '') and (Length(Bytes) < Length(AAddress.Path));
  if Result then
    Move(Bytes[1], AAddress.Path[0], Length(Bytes));
end;

function ConnectToRelay(const APath: string): Integer;
begin
  var Address: TSocketAddress;
  if not AddressOf(APath, Address) then
    Exit(-1);
  var Until_ := GetTickCount64 + StartLimit;
  repeat
    Result := socket(AF_UNIX, SOCK_STREAM or SOCK_CLOEXEC, 0);
    if (Result >= 0) and (connect(Result, @Address, SizeOf(Address)) = 0) then
      Exit;
    if Result >= 0 then
      FpClose(Result);
    Sleep(20);
  until GetTickCount64 > Until_;
  Result := -1;
end;

function WriteAll(AHandle: cint; AData: PByte; ASize: Integer): Boolean;
begin
  while ASize > 0 do
  begin
    { (the variable as it is would be the overload that writes the variable) }
    var Done := FpWrite(AHandle, PAnsiChar(AData), ASize);
    if Done < 0 then
    begin
      if fpgeterrno = ESysEINTR then
        Continue;
      Exit(False);
    end;
    Inc(AData, Done);
    Dec(ASize, Done);
  end;
  Result := True;
end;

{ what AFrom has now to ATo; False at its end }
function CopySome(AFrom, ATo: cint): Boolean;
begin
  var Buffer: array[0..8191] of Byte;
  var Count := FpRead(AFrom, @Buffer[0], SizeOf(Buffer));
  if Count < 0 then
    Exit(fpgeterrno = ESysEINTR);
  Result := (Count > 0) and WriteAll(ATo, @Buffer[0], Count);
end;

function RunRelay(const APath: string): Integer;
begin
  Result := 1;
  FpSignal(SIGPIPE, SignalHandler(SIG_IGN));
  var Address: TSocketAddress;
  var Folder: RawByteString := UTF8Encode(ExtractFileDir(APath));
  if not AddressOf(APath, Address) or (FpMkdir(PAnsiChar(Folder), &700) <> 0) then
    Exit;
  var Listener := socket(AF_UNIX, SOCK_STREAM or SOCK_CLOEXEC, 0);
  var Link: cint := -1;
  try
    if (Listener < 0) or (bind(Listener, @Address, SizeOf(Address)) <> 0) or (listen(Listener, 1) <> 0) then
      Exit;
    { the input is not read meanwhile, only its end is looked for: the IDE let go }
    var Until_ := GetTickCount64 + StartLimit;
    while (Link < 0) and (GetTickCount64 < Until_) do
    begin
      var Waited: array[0..1] of TPollEntry;
      Waited[0] := Default(TPollEntry);
      Waited[0].Handle := Listener;
      Waited[0].Wanted := POLLIN;
      Waited[1] := Default(TPollEntry);
      poll(@Waited[0], 2, 200);
      if (Waited[0].Got and POLLIN) <> 0 then
        Link := accept(Listener, nil, nil)
      else if (Waited[1].Got <> 0) then
        Exit;
    end;
  finally
    if Listener >= 0 then
      FpClose(Listener);
    FpUnlink(PAnsiChar(@Address.Path[0]));
    FpRmdir(PAnsiChar(Folder));
  end;
  if Link < 0 then
    Exit;
  var Ends: array[0..1] of TPollEntry;
  Ends[0] := Default(TPollEntry);
  Ends[0].Handle := Link;
  Ends[0].Wanted := POLLIN;
  Ends[1] := Default(TPollEntry);
  Ends[1].Wanted := POLLIN;
  repeat
    Ends[0].Got := 0;
    Ends[1].Got := 0;
    if poll(@Ends[0], 2, -1) < 0 then
      Continue;
    if (Ends[1].Got <> 0) and not CopySome(0, Link) then
    begin
      { a negative handle is passed over by poll }
      Ends[1].Handle := -1;
      shutdown(Link, SHUT_WR);
    end;
  until (Ends[0].Got <> 0) and not CopySome(Link, 1);
  FpClose(Link);
  Result := 0;
end;

end.
