{
    This file is part of the Free Pascal run time library.
    Copyright (c) 1999-2000 by Peter Vreman
    Copyright (c) 2006 by Jonas Maebe
    members of the Free Pascal development team.

    TThread on Linux, adapted from rtl/unix/tthread.inc and classes.pp
    (System.Classes includes it where the Windows thread code is)

    See the file COPYING.FPC, included in this distribution,
    for details about the copyright.

    This program is distributed in the hope that it will be useful,
    but WITHOUT ANY WARRANTY; without even the implied warranty of
    MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

 **********************************************************************}

{ A thread waits on FSuspendEvent until AfterConstruction resumes it. Suspend works only
  for the thread itself: POSIX cannot stop another thread safely. }

{$MACRO ON}
{$define WRITE_DEBUG := //}

const
  Priorities: array [TThreadPriority] of Integer =
   (-19,-10,-5,0,5,10,20);

function LinuxThreadCreateError(StackSize: SizeUInt): string;
var
  Status, Limits, Memory, Groups: string;

  function ReadKernelFile(const Name: string): string;
  var
    FD, Count: LongInt;
    Buffer: array[0..4095] of AnsiChar;
    Chunk: RawByteString;
  begin
    Result:='';
    FD:=FileOpen(Name,fmOpenRead or fmShareDenyNone);
    if FD<0 then exit;
    try
      repeat
        Count:=fpRead(FD,Buffer,SizeOf(Buffer));
        if Count<=0 then break;
        SetString(Chunk,PAnsiChar(@Buffer[0]),Count);
        Result:=Result+string(Chunk);
      until False;
      Result:=Trim(Result);
    finally
      FileClose(FD);
    end;
  end;

  function Field(const Text, Key: string): string;
  var
    P, E: SizeInt;
  begin
    P:=Pos(#10+Key,#10+Text);
    if P=0 then exit('?');
    Inc(P,Length(Key));
    E:=Pos(#10,Text,P);
    if E=0 then E:=Length(Text)+1;
    Result:=Trim(Copy(Text,P,E-P));
  end;

  function SoftLimit(const Key: string): string;
  begin
    Result:=Field(Limits,Key);
    Result:=Copy(Result,1,Pos(' ',Result+' ')-1);
  end;

  procedure AddLimits(const Root, Group: string; Unified: Boolean);
  var
    Dir, Values: string;

    procedure AddPair(const LabelText, MaxFile, CurrentFile: string);
    var Limit: string;
    begin
      Limit:=ReadKernelFile(Dir+'/'+MaxFile);
      if Limit='' then exit;
      Values:=Values+' '+LabelText+'='+ReadKernelFile(Dir+'/'+CurrentFile)+'/'+Limit;
      if MaxFile='pids.max' then
        Values:=Values+' max-events='+Field(ReadKernelFile(Dir+'/pids.events'),'max ');
    end;

  begin
    if (Group='') or (Group[1]<>'/') or (Pos('/../',Group+'/')<>0) then exit;
    Dir:=ExcludeTrailingPathDelimiter(Root+Group);
    if not DirectoryExists(Dir) then begin
      Result:=Result+' ['+Dir+' unavailable]';
      exit;
    end;
    repeat
      Values:='';
      AddPair('pids','pids.max','pids.current');
      if Unified then begin
        AddPair('memory','memory.max','memory.current');
        AddPair('swap','memory.swap.max','memory.swap.current');
      end else begin
        AddPair('memory','memory.limit_in_bytes','memory.usage_in_bytes');
        AddPair('memory+swap','memory.memsw.limit_in_bytes','memory.memsw.usage_in_bytes');
      end;
      if Values<>'' then Result:=Result+' ['+Dir+Values+']';
      if Dir=Root then break;
      Dir:=ExtractFileDir(Dir);
    until False;
  end;

const CGroupRoot = '/sys/fs/cgroup';
var
  Group, Controllers: string;
  Lines: TStringList;
  I, P: SizeInt;
begin
  Result:='Failed to create new thread';
  if PThreadCreateFailure.Operation<>nil then
    Result:=Result+Format(' (%s returned %d, stack=%d bytes)',
      [string(PThreadCreateFailure.Operation),PThreadCreateFailure.Code,StackSize]);
  { The original pthread error must survive unavailable diagnostics, including low memory. }
  try
    Status:=ReadKernelFile('/proc/self/status');
    Limits:=ReadKernelFile('/proc/self/limits');
    Memory:=ReadKernelFile('/proc/meminfo');
    Result:=Result+'; Threads='+Field(Status,'Threads:')+' VmSize='+Field(Status,'VmSize:')+
      ' RLIMIT_AS(bytes)='+SoftLimit('Max address space')+' RLIMIT_NPROC='+SoftLimit('Max processes')+
      '; MemAvailable='+Field(Memory,'MemAvailable:')+' SwapFree='+Field(Memory,'SwapFree:')+
      ' CommitLimit='+Field(Memory,'CommitLimit:')+' Committed_AS='+Field(Memory,'Committed_AS:');
    Groups:=ReadKernelFile('/proc/thread-self/cgroup');
    if Groups='' then Groups:=ReadKernelFile('/proc/self/cgroup');
    Lines:=TStringList.Create;
    try
      Lines.Text:=Groups;
      for I:=0 to Lines.Count-1 do begin
        Group:=Lines[I];
        Delete(Group,1,Pos(':',Group));
        P:=Pos(':',Group);
        Controllers:=Copy(Group,1,P-1);
        Delete(Group,1,P);
        if Controllers='' then AddLimits(CGroupRoot,Group,True)
        else begin
          if (Pos(',pids,',','+Controllers+',')<>0) or (Pos(',memory,',','+Controllers+',')<>0) then
            AddLimits(CGroupRoot+'/'+Controllers,Group,False);
        end;
      end;
    finally
      Lines.Free;
    end;
  except
  end;
end;

function ThreadFunc(parameter: Pointer): ptrint;
var
  LThread: TThread;
  LFreeOnTerminate: boolean;
{$ifdef DEBUG_MT}
  lErrorAddr, lErrorBase: Pointer;
{$endif}
begin
  WRITE_DEBUG('ThreadFunc is here...');
  LThread := TThread(parameter);
  WRITE_DEBUG('thread initing, parameter = ', ptruint(LThread));
  try
    // wait until AfterConstruction has been called, so we cannot
    // free ourselves before TThread.Create has finished
    // (since that one may check our VTM in case of $R+, and
    //  will call the AfterConstruction method in all cases)
//    LThread.Suspend;
    WRITE_DEBUG('AfterConstruction should have been called for ',ptruint(lthread));
    if LThread.FInitialSuspended then
      begin
        WRITE_DEBUG('thread ', ptruint(LThread), ' waiting for RTLEvent ', ptruint(LThread.FSuspendEvent));
        RtlEventWaitFor(LThread.FSuspendEvent);
        LThread.FStarted := True;
        if not(LThread.FTerminated) then
          begin
            if not LThread.FSuspended then
              begin
                LThread.FInitialSuspended := false;
                CurrentThreadVar := LThread;
                WRITE_DEBUG('going into LThread.Execute');
                LThread.Execute;
              end
            else
              WRITE_DEBUG('thread ', ptruint(LThread), ' initially created suspended, resumed, but still suspended?!');
          end
        else
          WRITE_DEBUG('initially created suspended, but already terminated');
      end
     else
       begin
         LThread.FSuspendedInternal := true;
         WRITE_DEBUG('waiting for SuspendedInternal - ', LThread.ClassName);
         RtlEventWaitFor(LThread.FSuspendEvent);
         LThread.FStarted := True;
         { Failed construction can cancel the thread before AfterConstruction. }
         if not LThread.FTerminated then
           begin
             CurrentThreadVar := LThread;
             WRITE_DEBUG('going into LThread.Execute - ', LThread.ClassName);
             LThread.Execute;
           end;
       end;
  except
    on e: exception do begin
      LThread.FFatalException := TObject(AcquireExceptionObject);
      if assigned(UnhandledThreadExceptionProc) then
        UnhandledThreadExceptionProc(LThread.FFatalException,ExceptAddr,ExceptFrameCount,ExceptFrames);
{$ifdef DEBUG_MT}
      lErrorAddr:=ExceptAddr;
      lErrorBase:=ExceptFrames^;
      writeln(stderr,'Exception caught in thread $',hexstr(LThread),
        ' at $',hexstr(lErrorAddr));
      writeln(stderr,BackTraceStrFunc(lErrorAddr));
      dump_stack(stderr,lErrorBase);
      writeln(stderr);
{$endif}
      // not sure if we should really do this...
      // but .Destroy was called, so why not try FreeOnTerminate?
      if e is EThreadDestroyCalled then LThread.FFreeOnTerminate := true;
    end;
  end;
  WRITE_DEBUG('thread done running');
  Result := LThread.FReturnValue;
  WRITE_DEBUG('Result is ',Result);
  LFreeOnTerminate := LThread.FreeOnTerminate;
  LThread.DoTerminate;
  LThread.FFinished := True;
  { Wake a main-thread WaitFor as well as pending Synchronize calls. }
  RtlEventSetEvent(SynchronizeTimeoutEvent);
  if LFreeOnTerminate then
    begin
      WRITE_DEBUG('Thread ',ptruint(lthread),' should be freed');
      LThread.Free;
      WRITE_DEBUG('Thread freed');
      WRITE_DEBUG('thread func calling EndThread');
      // we can never come here if the thread has already been joined, because
      // this function is the thread's main function (so it would have terminated
      // already in case it was joined)
      EndThread(Result);
    end;
end;

{ TThread }
procedure TThread.SysCreate(CreateSuspended: Boolean;
                            const StackSize: SizeUInt);
begin
  FSuspendEvent := RtlEventCreate;
  WRITE_DEBUG('thread ', ptruint(self), ' created RTLEvent ', ptruint(FSuspendEvent));
  FSuspended := CreateSuspended;
  FThreadReaped := false;
  FInitialSuspended := CreateSuspended;
  FFatalException := nil;
  FSuspendedInternal := not CreateSuspended;
  WRITE_DEBUG('creating thread, self = ',ptruint(self));
{$if defined(linux) and not defined(android)}
  PThreadCreateFailure.Operation:=nil; { a custom thread manager may return no native error }
{$endif}
  FHandle:= BeginThread(@ThreadFunc, Pointer(Self), FThreadID, StackSize);
  if FHandle = TThreadID(0) then
{$if defined(linux) and not defined(android)}
    raise EThread.Create(LinuxThreadCreateError(StackSize));
{$else}
    raise EThread.create('Failed to create new thread');
{$endif}
  WRITE_DEBUG('TThread.Create done, fhandle = ', ptruint(fhandle));
end;


procedure TThread.SysDestroy;
begin
  if not assigned(FSuspendEvent) then
    { exception in constructor }
    exit;
  if (FHandle = TThreadID(0)) then
  { another exception in constructor }
    begin
      RtlEventDestroy(FSuspendEvent);
      exit;
    end;
  if (FThreadID = GetCurrentThreadID) then
    begin
      if not(FFreeOnTerminate) and not FFinished then
        raise EThreadDestroyCalled.Create('A thread cannot destroy itself except by setting FreeOnTerminate and leaving!');
      FFreeOnTerminate := false;
    end
  else
    begin
      // if someone calls .Free on a thread with not(FreeOnTerminate), there
      // is no problem. Otherwise, FreeOnTerminate must be set to false so
      // when ThreadFunc exits the main runloop, it does not try to Free
      // itself again
      FFreeOnTerminate := false;
      { you can't join yourself, so only for FThreadID<>GetCurrentThreadID }
      { and you can't join twice -> make sure we didn't join already       }
      if not FThreadReaped then
        begin
          Terminate;
          if (FSuspendedInternal or FInitialSuspended) then
            Resume;
          WaitFor;
        end;
    end;
  RtlEventDestroy(FSuspendEvent);
  FFatalException.Free;
  FFatalException := nil;
  { threadvars have been released by cthreads.ThreadMain -> DoneThread, or  }
  { or will be released (in case of FFreeOnTerminate) after this destructor }
  { has exited by ThreadFunc->EndThread->cthreads.CEndThread->DoneThread)   }
end;

procedure TThread.SetSuspended(Value: Boolean);
begin
  if Value <> FSuspended then
    if Value then
      Suspend
    else
      Resume;
end;

procedure TThread.Suspend;
begin
  if FThreadID = GetCurrentThreadID then
    begin
      if not FSuspended and
         (InterLockedExchange(longint(FSuspended),longint(longbool(true))) = longint(longbool(false))) then
        RtlEventWaitFor(FSuspendEvent)
    end
  else
    begin
      Raise EThread.create('Suspending one thread from inside another one is unsupported (because it is unsafe and deadlock prone) by *nix and posix operating systems');
    end;
end;


procedure TThread.Resume;
begin
  if FSuspendedInternal and (InterLockedExchange(longint(FSuspendedInternal),ord(false)) = longint(longbool(true))) then
    begin
      WRITE_DEBUG('resuming thread after TThread construction',ptruint(self));
      RtlEventSetEvent(FSuspendEvent);
    end
  else
    begin
      if FSuspended and
         { don't compare with ord(true) or ord(longbool(true)), }
         { because a longbool's "true" value is anything <> false}
         (InterLockedExchange(longint(FSuspended),longint(false)) <> longint(longbool(false))) then
        begin
          WRITE_DEBUG('resuming ',ptruint(self));
          RtlEventSetEvent(FSuspendEvent);
        end
    end
end;


function TThread.WaitFor: Integer;
{$if defined(LINUX) and not defined(ANDROID)}
var
  Code: DWord;
  NativeError: LongInt;
  Manager: TThreadManager;
{$endif}
begin
  WRITE_DEBUG('waiting for thread ',ptruint(FHandle));
  { A joined pthread is gone and its id may already belong to a thread
    created since; a second pthread_join would then wait for that stranger
    (or is undefined).  Delphi lets WaitFor be called again on a finished
    thread, so answer the recorded result instead. }
  if FThreadReaped then
    exit(FReturnValue);
  If (MainThreadID=GetCurrentThreadID) then
    {
     FFinished is set after DoTerminate, which does a synchronize of OnTerminate,
     so make sure synchronize works (or indeed any other synchronize that may be
     in progress)
    }
    While not FFinished do
      CheckSynchronize(100);
{$if defined(LINUX) and not defined(ANDROID)}
  if WaitForThreadTerminateEx(FHandle,High(Cardinal),Code,NativeError)<>twrSignaled then
    begin
      { An old custom manager still owns its ordinary blocking wait. A present
        provider's error must never be mistaken for missing capability. }
      GetThreadManager(Manager);
      if Assigned(Manager.WaitForThreadTerminateEx) then
        raise EThread.CreateFmt('Native thread wait failed (error %d)',[NativeError]);
      Code:=WaitForThreadTerminate(FHandle,0);
    end;
  FReturnValue:=LongInt(Code);
  Result:=FReturnValue;
{$else}
  Result:=WaitForThreadTerminate(FHandle,0);
{$endif}
  FThreadReaped:=true;
  WRITE_DEBUG('thread terminated');
end;

procedure TThread.CallOnTerminate;
begin
  // no need to check if FOnTerminate <> nil, because
  // thats already done in DoTerminate
  FOnTerminate(self);
end;

procedure TThread.DoTerminate;
begin
  if Assigned(FOnTerminate) then
    Synchronize(@CallOnTerminate);
end;

function TThread.GetPriority: TThreadPriority;
var
  P: Integer;
  I: TThreadPriority;
begin
{$if defined(LINUX) and not defined(ANDROID)}
  if FThreadReaped then raise EThread.Create('Thread has already been joined');
  P := ThreadGetPriority(FThreadID);
  if P=High(Integer) then raise EThread.Create(SysErrorMessage(GetLastOSError));
  { External renice and inheritance may produce values between enum levels. }
  Result := Low(TThreadPriority);
  for I := Succ(Low(TThreadPriority)) to High(TThreadPriority) do
    if Abs(Priorities[I] - P) < Abs(Priorities[Result] - P) then Result := I;
{$else}
  P := ThreadGetPriority(FHandle);
  Result := tpNormal;
  for I := Low(TThreadPriority) to High(TThreadPriority) do
    if Priorities[I] = P then
      Result := I;
{$endif}
end;


procedure TThread.SetPriority(Value: TThreadPriority);
begin
{$if defined(LINUX) and not defined(ANDROID)}
  { Scheduling is best effort; a joined id may already belong to another thread. }
  if FThreadReaped then exit;
  ThreadSetPriority(FThreadID, Priorities[Value]);
{$else}
  ThreadSetPriority(FHandle, Priorities[Value]);
{$endif}
end;
