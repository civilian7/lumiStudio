{ System.CrashReport on Linux: what a Pascal exception leaves behind.

  The RTL makes exceptions of the signals of a fault (EAccessViolation, EDivByZero ...), and one nobody handles comes to
  ExceptProc, where the report is written. There is no filter of ours before that: a stack that is used up, abort() of
  a library and SIGKILL end the program without a report. For those there is the system's core dump (systemd-coredump). }

function InterlockedExchangePointer(var ATarget: Pointer; AValue: Pointer): Pointer;
begin
  Result := AtomicExchange(ATarget, AValue);
end;

{ file!symbol +$offset, or file!0xoffset for addr2line -e file }
class function TCrashReport.ResolveAddress(AAddr: UInt64): string;
var
  Info: dl_info;
begin
  var Address := Pointer(PtrUInt(AAddr));
  FillChar(Info, SizeOf(Info), 0);
  if (dladdr(Address, @Info) = 0) or (Info.dli_fname = nil) then
    Exit('0x' + IntToHex(AAddr, 16));
  var Module := ExtractFileName(string(UTF8String(AnsiString(Info.dli_fname))));
  if Module = '' then
    Module := ExtractFileName(ParamStr(0));
  Result := Module + '!0x' + IntToHex(AAddr - UInt64(PtrUInt(Info.dli_fbase)), 1);
  if (Info.dli_sname <> nil) and (Info.dli_saddr <> nil) then
    Result := Result + ' ' + string(AnsiString(Info.dli_sname)) + ' +$' +
      IntToHex(AAddr - UInt64(PtrUInt(Info.dli_saddr)), 1);
  var Line := ResolveLine(AAddr);
  if Line <> '' then
    Result := Result + ' (' + Line + ')';
end;

{ with the unit lnfodwrf in the program (-gl); '' without }
class function TCrashReport.ResolveLine(AAddr: UInt64): string;
begin
  Result := '';
  var Text := string(BackTraceStrFunc(CodePointer(PtrUInt(AAddr))));
  var LineAt := Text.IndexOf(' line ');
  if LineAt < 0 then
    Exit;
  Text := Text.Substring(LineAt + 6);
  var OfAt := Text.IndexOf(' of ');
  if OfAt > 0 then
    Result := Text.Substring(OfAt + 4).Trim + ':' + Text.Substring(0, OfAt).Trim;
end;

class procedure TCrashReport.SetUseDbgHelp(const AValue: Boolean);
begin
  if AValue then
    raise ENotImplemented.CreateResFmt(@SNotOnThisSystem, ['TCrashReport.UseDbgHelp']);
end;

function FramesText(AAddress: CodePointer; ACount: LongInt; AFrames: PCodePointer): string;
begin
  Result := '';
  if AAddress <> nil then
    Result := ' [ 0] ' + TCrashReport.ResolveAddress(PtrUInt(AAddress));
  for var I := 0 to ACount - 1 do
  begin
    if Result <> '' then
      Result := Result + sLineBreak;
    { the call is before the place it returns to }
    Result := Result + Format(' [%2d] %s', [I + 1, TCrashReport.ResolveAddress(PtrUInt(AFrames[I]) - 1)]);
  end;
end;

class function TCrashReport.CaptureStackTrace(ASkip: Integer; AMaxFrames: Integer): TArray<string>;
var
  Frames: array[0..63] of CodePointer;
begin
  Result := nil;
  if ASkip < 0 then
    ASkip := 0;
  if AMaxFrames > Length(Frames) then
    AMaxFrames := Length(Frames);
  if AMaxFrames <= 0 then
    Exit;
  { 0 would begin with this function, as on Windows }
  var Count := CaptureBacktrace(ASkip, AMaxFrames, PCodePointer(@Frames[0]));
  SetLength(Result, Count);
  for var I := 0 to Count - 1 do
    Result[I] := Format(' [%2d] %s', [I, ResolveAddress(PtrUInt(Frames[I]) - 1)]);
end;

{ the stack is there as long as the exception is being handled in this thread }
class function TCrashReport.StackTraceOf(E: Exception): string;
begin
  if (E = nil) or (ExceptObject <> E) then
    Exit('');
  Result := FramesText(ExceptAddr, ExceptFrameCount, ExceptFrames);
end;

class function TCrashReport.GetLastVEHStackTrace(AFilterUserOnly: Boolean): string;
begin
  Result := if ExceptObject is Exception then StackTraceOf(Exception(ExceptObject)) else '';
end;

class procedure TCrashReport.InstallExceptionStackTrace;
begin
  { nothing to install: StackTraceOf takes what the RTL keeps with the exception }
end;

{ without a dialog of the program's: standard error }
class procedure TCrashReport.ShowExceptionDialog(E: Exception);
begin
  RecordException(E);
  LogException('ShowExceptionDialog', E);
  if FShuttingDown then
    Exit;
  if Assigned(ExceptionDialogProc) then
  begin
    if ExceptionDialogProc(E.ClassName, E.Message, StackTraceOf(E)) = 3 {mrAbort} then
      Halt(1);
  end
  else
  begin
    WriteLn(ErrOutput, E.ClassName, ': ', E.Message);
    Flush(ErrOutput);
  end;
end;

class procedure TCrashReport.BeginShutdown;
begin
  FShuttingDown := True;
end;

var
  GPrevExceptProc: Pointer = nil;

procedure EngineExceptProc(AExceptObj: TObject; AExceptAddr: CodePointer; AFrameCount: LongInt; AFrames: PCodePointer);
begin
  TCrashReport.ReportUnhandledException(AExceptObj, AExceptAddr);
  if GPrevExceptProc <> nil then
    TExceptProc(GPrevExceptProc)(AExceptObj, AExceptAddr, AFrameCount, AFrames);
end;

class procedure TCrashReport.InstallStage0;
begin
  if FInitialized then
    Exit;
  FStartTick := GetTickCount64;
  FLogDir := TAppInfo.Paths.Logs;
  if FLogDir = '' then
    FLogDir := ExtractFilePath(ParamStr(0));
  if Assigned(GCrashOpenSessionProc) then
    GCrashOpenSessionProc();
  if Assigned(GCrashBreadcrumbProc) then
    GCrashBreadcrumbProc('CrashReport S0');
  var Previous: TExceptProc := System.ExceptProc;
  Move(Previous, GPrevExceptProc, SizeOf(Pointer));
  System.ExceptProc := EngineExceptProc;
  FInitialized := True;
end;

class procedure TCrashReport.InstallStage1;
begin
  if Assigned(GCrashBreadcrumbProc) then
    GCrashBreadcrumbProc('CrashReport S1');
end;

class procedure TCrashReport.InstallStage2;
begin
  if Assigned(GCrashBreadcrumbProc) then
    GCrashBreadcrumbProc('CrashReport S2');
end;

class procedure TCrashReport.Install;
begin
  InstallStage0;
  InstallStage1;
end;
