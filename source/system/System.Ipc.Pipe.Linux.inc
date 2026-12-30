{ System.Ipc.Pipe on Linux: a socket of the file system (AF_UNIX) for each name.

  A stream, with each message's length in front of it (four bytes, lowest first): a socket that keeps the borders itself
  takes no message longer than its buffer. Who may connect is the file's mode, and the folder's.

  Beside the socket is a file with the server's lock (.lock): one server has a name, and what one that was killed left
  is taken away by the next. }

const
  INVALID_HANDLE_VALUE = THandle(-1);
  WAIT_OBJECT_0 = 0;

  AF_UNIX = 1;
  SOCK_STREAM = 1;
  SOCK_NONBLOCK = $800;
  SOCK_CLOEXEC = $80000;
  SOL_SOCKET = 1;
  SO_PEERCRED = 17;
  MSG_NOSIGNAL = $4000;
  SHUT_RDWR = 2;
  { how many may wait to be let in }
  WaitingClients = 128;
  { for a service that runs as a user of its own: the folder its clients look in too }
  FolderVariable = 'LUMI_RUNTIME_DIR';

type
  TSocketAddress = packed record
    Family: Word;
    { with #0 }
    Path: array[0..107] of AnsiChar;
  end;

  TPeer = record
    Process: cint;
    User, Group: Cardinal;
  end;

  { what the code of both systems has an event for, and nothing else of Windows' record }
  TOverlapped = record
    hEvent: THandle;
  end;

{ ---- events, under the names of Windows ---- }

function GetLastError: DWORD;
begin
  Result := DWORD(fpgeterrno);
end;

function CreateEvent(ASecurity: Pointer; AManual, AIsSet: Boolean; AName: Pointer): THandle;
begin
  Result := MakeSignal;
  if Result = INVALID_HANDLE_VALUE then
    RaiseLastOSError;
  if AIsSet then
    RaiseSignal(Result);
end;

procedure SetEvent(AEvent: THandle);
begin
  RaiseSignal(AEvent);
end;

procedure ResetEvent(AEvent: THandle);
begin
  ClearSignal(AEvent);
end;

procedure CloseHandle(AHandle: THandle);
begin
  CloseDescriptor(AHandle);
end;

function WaitForSingleObject(AEvent: THandle; ATimeoutMs: Cardinal): Integer;
begin
  Result := WaitIo(AEvent, POLLIN, -1, ATimeoutMs);
end;

function _ClaimHandle(var AHandle: THandle): THandle;
begin
  Result := AtomicExchange(AHandle, INVALID_HANDLE_VALUE);
end;

{ ---- names ---- }

const
  LockEnding = '.lock';

{ the folder of the names of this process' user: a service of root's has its in IPC_PIPE_PREFIX }
function OwnFolder: string;
begin
  Result := GetEnvironmentVariable(FolderVariable);
  if Result <> '' then
    Exit(IncludeTrailingPathDelimiter(Result));
  if fpGetEUid = 0 then
    Exit(IPC_PIPE_PREFIX);
  Result := UserRuntimeFolder;
end;

function IsFullName(const AName: string): Boolean;
begin
  Result := AName.StartsWith('/');
end;

procedure CheckName(const AName: string);
begin
  { ".." and a folder in a name would leave the folder }
  if (Pos(#0, AName) > 0) or (AName = '.') or (AName = '..') or (not IsFullName(AName) and (Pos('/', AName) > 0)) then
    raise EIpcPipe.CreateFmt('파이프 이름으로 쓸 수 없습니다: %s', [AName]);
end;

function AddressOf(const APath: string; out AAddress: TSocketAddress; out ALength: Integer): Boolean;
begin
  FillChar(AAddress, SizeOf(AAddress), 0);
  AAddress.Family := AF_UNIX;
  var Name := LinuxPath(APath);
  Result := Length(Name) < Length(AAddress.Path);
  if not Result then
  begin
    fpseterrno(ESysENAMETOOLONG);
    Exit;
  end;
  Move(PAnsiChar(Name)^, AAddress.Path[0], Length(Name));
  ALength := SizeOf(AAddress.Family) + Length(Name) + 1;
end;

function OpenSocket: THandle;
begin
  Result := AboveStandard(do_syscall(syscall_nr_socket, AF_UNIX, SOCK_STREAM or SOCK_NONBLOCK or SOCK_CLOEXEC, 0));
end;

function PeerOf(AHandle: THandle; out APeer: TPeer): Boolean;
begin
  var Size: cint := SizeOf(APeer);
  Result := (do_syscall(syscall_nr_getsockopt, AHandle, SOL_SOCKET, SO_PEERCRED, TSysParam(@APeer),
    TSysParam(@Size)) = 0) and (Size = SizeOf(APeer));
end;

{ ---- who may connect ---- }

{ the mode of the socket for an SDDL: everybody (0666), or only the server's user and root (0600). Read are entries that
  let in, for the system, the administrators and the owner (root and the server's user here, whom nothing keeps out)
  and for all users. What only a list of names could say is refused: it would let in others than those named.
  A label (S:) is about programs of one user with fewer rights than another of the same user, which Linux has not }
function ModeOf(const ASddl: string): TMode;

  procedure Refuse;
  begin
    raise ENotImplemented.CreateResFmt(@SNotOnThisSystem, ['TIpcPipeServer.SecuritySddl ' + ASddl]);
  end;

begin
  Result := &600;
  if ASddl = '' then
    Exit;
  if not ASddl.StartsWith('D:(') then
    Refuse;
  var Text := ASddl.Substring(2);
  var Label_ := Text.IndexOf('S:');
  if Label_ >= 0 then
    Text := Text.Substring(0, Label_);
  if not Text.EndsWith(')') then
    Refuse;
  for var Entry in Text.Substring(1, Text.Length - 2).Split([')(']) do
  begin
    var Parts := Entry.Split([';']);
    if (Length(Parts) <> 6) or (Parts[0] <> 'A') or (Parts[3] <> '') or (Parts[4] <> '') then
      Refuse;
    if (Parts[5] = 'AU') or (Parts[5] = 'WD') then
      Result := &666
    else if (Parts[5] <> 'SY') and (Parts[5] <> 'BA') and (Parts[5] <> 'OW') then
      Refuse;
  end;
end;

{ ---- messages ---- }

{ ACount bytes; ABuffer nil: read and dropped }
function _ReadExactly(const AHandle, AStopEvent: THandle; ABuffer: PByte; ACount: Integer): Integer;
var
  Dropped: array[0..4095] of Byte;
begin
  while ACount > 0 do
  begin
    var Wait := WaitIo(AHandle, POLLIN, AStopEvent, INFINITE);
    if Wait = WAIT_STOPPED then
      Exit(IPC_WAIT_STOP);
    var Got: TSsize;
    if ABuffer = nil then
      Got := fpRead(AHandle, @Dropped[0], if ACount < SizeOf(Dropped) then ACount else SizeOf(Dropped))
    else
      Got := fpRead(AHandle, PAnsiChar(ABuffer), ACount);
    if Got = 0 then
      Exit(IPC_WAIT_ERROR);
    if Got < 0 then
    begin
      if (fpgeterrno = ESysEAGAIN) or (fpgeterrno = ESysEINTR) then
        Continue;
      Exit(IPC_WAIT_ERROR);
    end;
    Dec(ACount, Got);
    if ABuffer <> nil then
      Inc(ABuffer, Got);
  end;
  Result := IPC_WAIT_OK;
end;

function _ReadMessage(const AHandle, AStopEvent: THandle; var AOverlapped: TOverlapped; var ABuffer: TBytes;
  const AMaxSize: Integer; out AData: TBytes): Integer;
var
  Header: array[0..3] of Byte;
begin
  AData := nil;
  Result := _ReadExactly(AHandle, AStopEvent, @Header[0], SizeOf(Header));
  if Result <> IPC_WAIT_OK then
    Exit;
  var Size := Header[0] or (Header[1] shl 8) or (Header[2] shl 16) or (Int64(Header[3]) shl 24);
  { no message is empty, and none is longer than an array can be: that is no peer of ours }
  if (Size = 0) or (Size > High(Integer)) then
    Exit(IPC_WAIT_ERROR);
  if Size > AMaxSize then
  begin
    Result := _ReadExactly(AHandle, AStopEvent, nil, Size);
    Exit(if Result = IPC_WAIT_OK then IPC_WAIT_TOOBIG else Result);
  end;
  { the memory comes with the bytes, not with what the peer says will come }
  var Total := 0;
  while Total < Size do
  begin
    var Step := if Total < IPC_BUFFER_SIZE then IPC_BUFFER_SIZE else Total;
    if Step > Size - Total then
      Step := Size - Total;
    SetLength(AData, Total + Step);
    Result := _ReadExactly(AHandle, AStopEvent, @AData[Total], Step);
    if Result <> IPC_WAIT_OK then
    begin
      AData := nil;
      Exit;
    end;
    Inc(Total, Step);
  end;
end;

function _WriteMessage(const AHandle, AStopEvent: THandle; const AData: TBytes; const ATimeoutMs: Cardinal;
  out AError: DWORD; out AText: string): Boolean;
var
  Header: array[0..3] of Byte;
  Start: UInt64;
  Sent: Int64;

  function Write(ABytes: PByte; ACount: Integer): Boolean;
  begin
    while ACount > 0 do
    begin
      var Put := do_syscall(syscall_nr_sendto, AHandle, TSysParam(ABytes), ACount, MSG_NOSIGNAL, 0, 0);
      if Put >= 0 then
      begin
        Inc(ABytes, Put);
        Dec(ACount, Put);
        Inc(Sent, Put);
        Continue;
      end;
      if fpgeterrno = ESysEINTR then
        Continue;
      if fpgeterrno <> ESysEAGAIN then
      begin
        AError := GetLastError;
        AText := '보내지 못했습니다.';
        Exit(False);
      end;
      var Left: Cardinal := INFINITE;
      if ATimeoutMs <> 0 then
      begin
        var Passed := GetTickCount64 - Start;
        Left := if Passed < ATimeoutMs then ATimeoutMs - Passed else 0;
      end;
      case WaitIo(AHandle, POLLOUT, AStopEvent, Left) of
        WAIT_STOPPED:
          begin
            AText := '정지 신호로 보내기가 취소되었습니다.';
            Exit(False);
          end;
        WAIT_LATE:
          begin
            AError := ESysETIMEDOUT;
            AText := Format('보내기가 시간이 초과되었습니다(상한 %dms).', [ATimeoutMs]);
            Exit(False);
          end;
      end;
    end;
    Result := True;
  end;

begin
  AError := 0;
  AText := '';
  Sent := 0;
  if Length(AData) = 0 then
  begin
    AText := '보낼 바이트열이 비었습니다.';
    Exit(False);
  end;
  if AHandle = INVALID_HANDLE_VALUE then
  begin
    AText := '파이프 핸들이 이미 닫혔습니다.';
    Exit(False);
  end;
  Start := GetTickCount64;
  for var I := 0 to 3 do
    Header[I] := Byte(Length(AData) shr (8 * I));
  Result := Write(@Header[0], SizeOf(Header)) and Write(@AData[0], Length(AData));
  { part of a message went: the peer would take the next one for the rest of it. This is the end of the connection }
  if not Result and (Sent > 0) then
    do_syscall(syscall_nr_shutdown, AHandle, SHUT_RDWR);
end;

{ ---- the server ---- }

procedure DisconnectNamedPipe(AHandle: THandle);
begin
  do_syscall(syscall_nr_shutdown, AHandle, SHUT_RDWR);
end;

{ the read that waits comes back at the end of the stream }
procedure CancelIoEx(AHandle: THandle; AOverlapped: Pointer);
begin
  DisconnectNamedPipe(AHandle);
end;

procedure TIpcPipeServer.SetupSecurity;
begin
  FSocketMode := ModeOf(FSecuritySddl);
end;

procedure TIpcPipeServer.ReleaseSecurity;
begin
end;

{ the socket others connect to. AError is errno; EADDRINUSE: another server has the name }
function TIpcPipeServer.OpenListener(out AError: DWORD): THandle;
var
  Address: TSocketAddress;
  Size: Integer;
begin
  Result := INVALID_HANDLE_VALUE;
  AError := 0;
  var Folder := ExtractFileDir(FFullName);
  if not IsFullName(FPipeName) and not MakeFolders(Folder, if Folder + '/' = IPC_PIPE_PREFIX then &755 else &700) then
  begin
    AError := GetLastError;
    Exit;
  end;
  { who may write there could put a socket of its own in our place }
  var Problem := FolderProblem(Folder, IsFullName(FPipeName));
  if Problem <> '' then
    raise EIpcPipe.CreateFmt('파이프 %s 생성 실패: %s', [FFullName, Problem]);
  if not AddressOf(FFullName, Address, Size) then
  begin
    AError := GetLastError;
    Exit;
  end;

  FNameLock := TakeFileLock(FFullName + LockEnding, False);
  if FNameLock = INVALID_HANDLE_VALUE then
  begin
    AError := if fpgeterrno = ESysEAGAIN then ESysEADDRINUSE else GetLastError;
    FNameLock := 0;
    Exit;
  end;

  var Handle := OpenSocket;
  if Handle <> INVALID_HANDLE_VALUE then
  begin
    { the name is ours: what is there was left by one that was killed }
    if (fpUnlink(PAnsiChar(LinuxPath(FFullName))) = 0) or (fpgeterrno = ESysENOENT) then
      { nobody can connect before listen, so nobody does with another mode than the one asked for }
      if (do_syscall(syscall_nr_bind, Handle, TSysParam(@Address), Size) = 0) and
        (fpChmod(PAnsiChar(@Address.Path[0]), FSocketMode) = 0) and
        (do_syscall(syscall_nr_listen, Handle, WaitingClients) = 0) then
        Exit(Handle);
  end;
  AError := GetLastError;
  if Handle <> INVALID_HANDLE_VALUE then
    fpClose(Handle);
  DropFileLock(FNameLock, FFullName + LockEnding);
end;

procedure TIpcPipeServer.CloseListener;
begin
  var Handle := _ClaimHandle(FFirstPipe);
  if Handle = INVALID_HANDLE_VALUE then
    Exit;
  fpUnlink(PAnsiChar(LinuxPath(FFullName)));
  fpClose(Handle);
  DropFileLock(FNameLock, FFullName + LockEnding);
end;

class procedure TIpcPipeServer.RemoveLeftovers(const ANameStart: string);
var
  Found: TSearchRec;
begin
  CheckName(ANameStart);
  if (ANameStart = '') or IsFullName(ANameStart) then
    raise EIpcPipe.CreateFmt('파이프 이름으로 쓸 수 없습니다: %s', [ANameStart]);
  var Folder := OwnFolder;
  if FolderProblem(ExcludeTrailingPathDelimiter(Folder)) <> '' then
    Exit;
  if FindFirst(Folder + ANameStart + '*' + LockEnding, faAnyFile, Found) <> 0 then
    Exit;
  try
    repeat
      var LockFile := Folder + Found.Name;
      var Lock: THandle := TakeFileLock(LockFile, False);
      { a server that runs has it }
      if Lock = INVALID_HANDLE_VALUE then
        Continue;
      fpUnlink(PAnsiChar(LinuxPath(LockFile.Substring(0, Length(LockFile) - Length(LockEnding)))));
      DropFileLock(Lock, LockFile);
    until FindNext(Found) <> 0;
  finally
    FindClose(Found);
  end;
end;

procedure TIpcPipeServer.DoAcceptLoop;
var
  Peer: TPeer;
  Failures: Integer;

  function BackOff: Boolean;
  begin
    Inc(Failures);
    if Failures >= IPC_ACCEPT_MAX_FAILS then
    begin
      ReportError('AcceptLoop', 0, Format('accept 가 연속 %d 회 실패해 멈춥니다.', [Failures]));
      Exit(False);
    end;
    Result := WaitForSingleObject(FStopEvent, IPC_ACCEPT_RETRY_MS) <> WAIT_OBJECT_0;
  end;

begin
  GIpcWorkerServer := Pointer(Self);
  try
    Failures := 0;
    while Active do
    begin
      if WaitIo(FFirstPipe, POLLIN, FStopEvent, INFINITE) = WAIT_STOPPED then
        Break;
      var Handle := AboveStandard(do_syscall(syscall_nr_accept4, FFirstPipe, 0, 0, SOCK_NONBLOCK or SOCK_CLOEXEC));
      if Handle = INVALID_HANDLE_VALUE then
      begin
        var Error := GetLastError;
        { it had left again }
        if (Error = ESysEAGAIN) or (Error = ESysEINTR) or (Error = ESysECONNABORTED) then
          Continue;
        ReportError('accept', Error);
        if not BackOff then
          Break;
        Continue;
      end;
      { root passes every mode; a mode is the file's only where the file system has modes }
      if (FSocketMode = &600) and
        (not PeerOf(Handle, Peer) or ((Peer.User <> 0) and (Peer.User <> fpGetEUid))) then
      begin
        ReportError('accept', ESysEACCES);
        fpClose(Handle);
        Continue;
      end;

      var Connection: TIpcPipeConnection := nil;
      var ConnectionId: UInt64 := 0;
      try
        FLock.Enter;
        try
          ConnectionId := FNextConnId;
          Inc(FNextConnId);
          Connection := TIpcPipeConnection.Create(ConnectionId, Handle);
          FConnections.Add(ConnectionId, Connection);
        finally
          FLock.Leave;
        end;
      except
        on E: Exception do
        begin
          ReportError('AcceptConnection', 0, Format('%s: %s', [E.ClassName, E.Message]));
          if Connection <> nil then
            Connection.Free
          else
            fpClose(Handle);
          if not BackOff then
            Break;
          Continue;
        end;
      end;
      Failures := 0;

      if Assigned(FOnConnection) then
        try
          FOnConnection(ConnectionId);
        except
          on E: Exception do
            ReportError('OnConnection', 0, Format('%s: %s', [E.ClassName, E.Message]));
        end;

      ReaderEntered;
      try
        TIpcReaderThread.Create(Self, Connection).Start;
      except
        on E: Exception do
        begin
          ReaderLeft;
          ReportError('CreateReaderThread', 0, Format('%s: %s', [E.ClassName, E.Message]));
          RemoveConnection(ConnectionId, False);
        end;
      end;
    end;
  finally
    { at once, not with Stop: nobody is let in any more }
    CloseListener;
    GIpcWorkerServer := nil;
  end;
end;

{ ---- the client ---- }

{ the places a name may be in: this user's, then the one of root's services. Never where a third user could have made it }
{ AErrorCode: errno; EPERM for a folder that is not to be trusted }
function OpenClient(const AName: string; out AFullName: string; out AError: string; out AErrorCode: Integer): THandle;
var
  Address: TSocketAddress;
  Size: Integer;
begin
  Result := INVALID_HANDLE_VALUE;
  AError := '';
  AErrorCode := 0;
  var Places: TArray<string>;
  if IsFullName(AName) then
    Places := [AName]
  else
  begin
    Places := [OwnFolder + AName];
    if OwnFolder <> IPC_PIPE_PREFIX then
      Places := Places + [IPC_PIPE_PREFIX + AName];
  end;
  for var Place in Places do
  begin
    var Folder := ExtractFileDir(Place);
    var Problem := FolderProblem(Folder, IsFullName(AName));
    var Code: Integer := ESysEPERM;
    if (Problem <> '') and (fpAccess(PAnsiChar(LinuxPath(Folder)), R_OK or X_OK) <> 0) then
      Code := fpgeterrno;
    if Problem = '' then
    begin
      Result := OpenSocket;
      if (Result <> INVALID_HANDLE_VALUE) and AddressOf(Place, Address, Size) and
        (do_syscall(syscall_nr_connect, Result, TSysParam(@Address), Size) = 0) then
      begin
        AFullName := Place;
        AError := '';
        AErrorCode := 0;
        Exit;
      end;
      Code := GetLastError;
      Problem := Format('%s (오류 %d)', [SysErrorMessage(Code), Code]);
      if Result <> INVALID_HANDLE_VALUE then
        fpClose(Result);
      Result := INVALID_HANDLE_VALUE;
    end;
    { of two the one about the place where there is something }
    if (AError = '') or FileExists(Place) or (AErrorCode = ESysENOENT) then
    begin
      AError := Format('파이프 %s 열기 실패: %s', [Place, Problem]);
      AErrorCode := Code;
    end;
  end;
end;

{ the user that had listen(2) called }
function TIpcPipeClient.ServerIsSameUser: Boolean;
var
  Peer: TPeer;
begin
  Result := (FHandle <> INVALID_HANDLE_VALUE) and PeerOf(FHandle, Peer) and (Peer.User = fpGetEUid);
end;
