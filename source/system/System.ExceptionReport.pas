unit System.ExceptionReport;

{ d7studio's exception report: a program's unhandled exception written to <program>.crash.txt beside it - the
  exception and where, the raising thread's stack (captured at the raise) and every other thread's, the exceptions
  raised before it, the modules and the system. The addresses become routines and source lines through the program's
  own line information (-gl: lnfodwrf), so no map file is needed. Off until EnableExceptionReport (the project
  option "reportExceptions" adds System.ExceptionReport.Enable, which calls it); the error window
  (Vcl.Base.Forms) and a console program's last handler call WriteExceptionReport. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Math;
{$ENDREGION}

{ the report on from now: the raises are remembered, a console program's unhandled exception reported }
procedure EnableExceptionReport;
function ExceptionReportEnabled: Boolean;
{ the report of an exception (its frames as they were when it was raised) written; its file, '' when the report is
  off or it could not be written }
function WriteExceptionReport(AObject: TObject; AAddress: CodePointer; AFrameCount: Integer; AFrames: PCodePointer): string;
{ the report's text (tests; the file has the same) }
function ExceptionReportText(AObject: TObject; AAddress: CodePointer; AFrameCount: Integer; AFrames: PCodePointer): string;
{ where the report goes: <program>.crash.txt }
function ExceptionReportFile: string;
{ the files of these addresses that none was found a line in: built without debug information. Windows' own are left
  out, and so are the frames that only start the program: they have no lines in any build }
function ModulesWithoutLines(const AAddresses: TArray<CodePointer>): TArray<string>;

implementation

{$REGION 'uses'}
uses
  System.Classes, Winapi.Windows, Winapi.TlHelp32, System.AppInfo, System.StackWalk;
{$ENDREGION}

const
  { the raises remembered (the latest ones) }
  RecentCount = 16;

type
  TRecentRaise = record
    ClassName, Message: string;
    Address: CodePointer;
    Thread: Cardinal;
    Time: TDateTime;
  end;

threadvar
  { a raise while one is remembered (its message's) is not remembered; the object remembered last on this thread }
  RaiseDepth: Integer;
  LastRemembered: Pointer;

var
  Enabled: Boolean;
  Recent: array[0..RecentCount - 1] of TRecentRaise;
  RecentNext, RecentTotal: Integer;
  RecentLock: TRTLCriticalSection;
  PreviousRaiseProc: TExceptProc;
  PreviousContextProc: TExceptionContextProc;
  PreviousExceptProc: TExceptProc;
  Reporting: Boolean;

{ a code address as its routine and line (the program's line information), else its module and offset }
function PlaceOf(AAddress: CodePointer): string;
begin
  Result := Trim(string(BackTraceStrFunc(AAddress)));
  if (Result <> '') and (Pos('line', Result) > 0) then
    Exit;
  var Module: HMODULE := 0;
  var Name: array[0..MAX_PATH] of WideChar;
  if GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS or GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
    PWideChar(AAddress), Module) and (GetModuleFileNameW(Module, Name, MAX_PATH) > 0) then
    Result := Format('$%p  %s+$%x', [AAddress, ExtractFileName(string(PWideChar(@Name[0]))),
      NativeUInt(AAddress) - NativeUInt(Module)])
  else if Result = '' then
    Result := Format('$%p', [AAddress]);
end;

function ModulesWithoutLines(const AAddresses: TArray<CodePointer>): TArray<string>;
begin
  Result := nil;
  var WindowsFolder: array[0..MAX_PATH] of WideChar;
  WindowsFolder[0] := #0;
  GetWindowsDirectoryW(WindowsFolder, MAX_PATH);
  var Windows := IncludeTrailingPathDelimiter(string(PWideChar(@WindowsFolder[0])));
  var Without := autofree TStringList.Create;
  var WithLines := autofree TStringList.Create;
  for var Index := 0 to WithoutStartFrames(PCodePointer(AAddresses), Length(AAddresses)) - 1 do
  begin
    var Module: HMODULE := 0;
    var Name: array[0..MAX_PATH] of WideChar;
    if not GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS or GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
      PWideChar(AAddresses[Index]), Module) or (GetModuleFileNameW(Module, Name, MAX_PATH) = 0) then
      Continue;
    var FileName := string(PWideChar(@Name[0]));
    if FileName.StartsWith(Windows, True) or (WithLines.IndexOf(FileName) >= 0) then
      Continue;
    if Pos(' line ', string(BackTraceStrFunc(AAddresses[Index]))) > 0 then
      WithLines.Add(FileName)
    else if Without.IndexOf(FileName) < 0 then
      Without.Add(FileName);
  end;
  for var FileName in Without do
    if WithLines.IndexOf(FileName) < 0 then
      Result := Result + [ExtractFileName(FileName)];
end;

{ "Name.dbg 1A2B3C4D" of what a .gnu_debuglink section holds: a name, zeros to a multiple of 4, the check; '' of others }
function DebugLinkText(const AData: TBytes): string;
begin
  Result := '';
  var Count := 0;
  while (Count < Length(AData)) and (AData[Count] <> 0) do
    Inc(Count);
  var CheckAt := (Count + 4) and not 3;
  var Name := TEncoding.UTF8.GetString(AData, 0, Count);
  if Name.EndsWith('.dbg', True) and (CheckAt + 4 <= Length(AData)) then
    Result := Format('%s %.8x', [Name, PCardinal(@AData[CheckAt])^]);
end;

{ "Name.dbg 1A2B3C4D": the program's debug file and its check (.gnu_debuglink), '' when it has none }
function DebugFileOf(const AProgram: string): string;
begin
  Result := '';
  try
    var Stream := autofree TFileStream.Create(AProgram, fmOpenRead or fmShareDenyNone);
    var Header := Default(IMAGE_DOS_HEADER);
    Stream.ReadBuffer(Header, SizeOf(Header));
    Stream.Position := Header.e_lfanew;
    var Image := Default(IMAGE_NT_HEADERS64);
    Stream.ReadBuffer(Image, SizeOf(Image));
    Stream.Position := Header.e_lfanew + 24 + Image.FileHeader.SizeOfOptionalHeader;
    var AfterSections: Int64 := 0;
    for var I := 1 to Image.FileHeader.NumberOfSections do
    begin
      var Section := Default(IMAGE_SECTION_HEADER);
      Stream.ReadBuffer(Section, SizeOf(Section));
      var Next := Stream.Position;
      if Section.SizeOfRawData > 0 then
        AfterSections := Max(AfterSections, Int64(Section.PointerToRawData) + Section.SizeOfRawData);
      { a small one: its name, zeros to a multiple of 4, the check. Its own name is in the string table ("/123") }
      if (Section.Name[0] = Ord('/')) and (Section.SizeOfRawData > 0) and (Section.SizeOfRawData <= 4096) then
      begin
        var Data: TBytes;
        SetLength(Data, Section.SizeOfRawData);
        Stream.Position := Section.PointerToRawData;
        Stream.ReadBuffer(Data[0], Length(Data));
        Result := DebugLinkText(Data);
        if Result <> '' then
          Exit;
      end;
      Stream.Position := Next;
    end;
    { a packed program ("compressProgram") keeps it after its sections (LumiUpx, System.Internal.ExeInfo) }
    if (AfterSections > 0) and (AfterSections < Stream.Size) then
    begin
      var Rest: TBytes;
      SetLength(Rest, Min(4096, Stream.Size - AfterSections));
      Stream.Position := AfterSections;
      Stream.ReadBuffer(Rest[0], Length(Rest));
      var Mark := TEncoding.ASCII.GetBytes('LUMIDBGLINK:');
      for var I := 0 to Length(Rest) - Length(Mark) - 1 do
        if CompareMem(@Rest[I], @Mark[0], Length(Mark)) then
          Exit(DebugLinkText(Copy(Rest, I + Length(Mark), MaxInt)));
    end;
  except
    { the report is written without it }
    on E: EStreamError do
      Result := '';
  end;
end;

{ a raise remembered once (a system that tells both RaiseProc and ExceptionContextProc: the same object twice) }
procedure Remember(AObject: TObject; AAddress: CodePointer);
begin
  if not Enabled or not Assigned(AObject) or (RaiseDepth > 0) or (Pointer(AObject) = LastRemembered) then
    Exit;
  Inc(RaiseDepth);
  try
    EnterCriticalSection(RecentLock);
    try
      var Item := Default(TRecentRaise);
      Item.ClassName := AObject.ClassName;
      if AObject is Exception then
        Item.Message := Exception(AObject).Message;
      Item.Address := ExceptionLineAddress(AObject, AAddress);
      Item.Thread := GetCurrentThreadId;
      Item.Time := Now;
      Recent[RecentNext] := Item;
      RecentNext := (RecentNext + 1) mod RecentCount;
      Inc(RecentTotal);
    finally
      LeaveCriticalSection(RecentLock);
    end;
    LastRemembered := Pointer(AObject);
  finally
    Dec(RaiseDepth);
  end;
end;

procedure RememberRaise(AObject: TObject; AAddress: CodePointer; AFrameCount: Longint; AFrames: PCodePointer);
begin
  Remember(AObject, AAddress);
  if Assigned(PreviousRaiseProc) then
    PreviousRaiseProc(AObject, AAddress, AFrameCount, AFrames);
end;

{ Win64's raises (SEH) tell ExceptionContextProc, not RaiseProc; a call without an object is the system's early one
  (nothing may be allocated in it) }
procedure RememberContext(AObject: TObject; AAddress: CodePointer; AFrame: Pointer; AFrameCount: Longint;
  AFrames: PCodePointer; AContext: Pointer; AHardware: Boolean);
begin
  if Assigned(AObject) then
    Remember(AObject, AAddress);
  if Assigned(PreviousContextProc) then
    PreviousContextProc(AObject, AAddress, AFrame, AFrameCount, AFrames, AContext, AHardware);
end;

procedure ReportUnhandled(AObject: TObject; AAddress: CodePointer; AFrameCount: Longint; AFrames: PCodePointer);
begin
  var Written := WriteExceptionReport(AObject, AAddress, AFrameCount, AFrames);
  if Written <> '' then
    try
      if IsConsole then
      begin
        Flush(Output);
        WriteLn(ErrOutput, 'Exception report: ' + Written);
        Flush(ErrOutput);
      end;
    except
      { no console to write to }
    end;
  if Assigned(PreviousExceptProc) then
    PreviousExceptProc(AObject, AAddress, AFrameCount, AFrames);
end;

procedure EnableExceptionReport;
begin
  if Enabled then
    Exit;
  Enabled := True;
  PreviousRaiseProc := RaiseProc;
  RaiseProc := @RememberRaise;
  PreviousContextProc := ExceptionContextProc;
  ExceptionContextProc := @RememberContext;
  PreviousExceptProc := ExceptProc;
  ExceptProc := @ReportUnhandled;
end;

function ExceptionReportEnabled: Boolean;
begin
  Result := Enabled;
end;

function ExceptionReportFile: string;
begin
  Result := ChangeFileExt(ParamStr(0), '') + '.crash.txt';
end;

{ every other thread of the process: stopped a moment, its stack walked from where it is }
procedure AddOtherThreads(ALines: TStrings);
begin
  var Snapshot := CreateToolhelp32Snapshot(TH32CS_SNAPTHREAD, 0);
  if Snapshot = INVALID_HANDLE_VALUE then
    Exit;
  try
    var Entry := Default(THREADENTRY32);
    Entry.dwSize := SizeOf(Entry);
    if not Thread32First(Snapshot, Entry) then
      Exit;
    { a context is 16-byte aligned for GetThreadContext }
    var Buffer: array[0..SizeOf(TContext) + 15] of Byte;
    var Context := PContext((NativeUInt(@Buffer[0]) + 15) and not NativeUInt(15));
    repeat
      if (Entry.th32OwnerProcessID = GetCurrentProcessId) and (Entry.th32ThreadID <> GetCurrentThreadId) then
      begin
        var Thread := OpenThread(THREAD_SUSPEND_RESUME or THREAD_GET_CONTEXT or THREAD_QUERY_INFORMATION, False,
          Entry.th32ThreadID);
        if Thread <> 0 then
          try
            { While it is stopped only its stack is walked, into what is on this stack already: the thread may hold the
              heap's lock or the symbol reader's, and a line added or a place looked up here would wait for it for ever
              (it never came to ResumeThread). The lines are written when it runs again. }
            var Frames: TStackWalkFrames;
            var HasContext := False;
            var HasFrames := False;
            if SuspendThread(Thread) <> DWORD(-1) then
              try
                FillChar(Context^, SizeOf(TContext), 0);
                Context^.ContextFlags := CONTEXT_FULL;
                HasContext := GetThreadContext(Thread, Context^);
                if HasContext then
                begin
                  HasFrames := CollectFrames(Context, Frames);
                end;
              finally
                ResumeThread(Thread);
              end;
            if HasContext then
            begin
              ALines.Add('');
              ALines.Add(Format('Thread %d:', [Entry.th32ThreadID]));
              if HasFrames then
                for var Index := 0 to Frames.Count - 1 do
                  ALines.Add('  ' + PlaceOf(CodePointer(Frames.Addrs[Index])))
              else
                ALines.Add('  ' + PlaceOf(CodePointer(Context^.Rip)));
            end;
          finally
            CloseHandle(Thread);
          end;
      end;
      Entry.dwSize := SizeOf(Entry);
    until not Thread32Next(Snapshot, Entry);
  finally
    CloseHandle(Snapshot);
  end;
end;

procedure AddModules(ALines: TStrings);
begin
  var Snapshot := CreateToolhelp32Snapshot(TH32CS_SNAPMODULE, GetCurrentProcessId);
  if Snapshot = INVALID_HANDLE_VALUE then
    Exit;
  try
    var Entry := Default(MODULEENTRY32W);
    Entry.dwSize := SizeOf(Entry);
    if not Module32FirstW(Snapshot, Entry) then
      Exit;
    repeat
      ALines.Add(Format('  $%p  %8d  %s', [Pointer(Entry.modBaseAddr), Entry.modBaseSize,
        string(PWideChar(@Entry.szExePath[0]))]));
      Entry.dwSize := SizeOf(Entry);
    until not Module32NextW(Snapshot, Entry);
  finally
    CloseHandle(Snapshot);
  end;
end;

function ExceptionReportText(AObject: TObject; AAddress: CodePointer; AFrameCount: Integer; AFrames: PCodePointer): string;
begin
  var Lines := TStringList.Create;
  try
    Lines.Add('Exception report: ' + ParamStr(0));
    Lines.Add('Time: ' + FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', Now));
    { which sources the lines below are of }
    if TAppInfo.Build.Commit <> '' then
      Lines.Add('Build: ' + TAppInfo.Build.ToString);
    { lumi dbg lines finds the lines in it, when it is of this build }
    var DebugFile := DebugFileOf(ParamStr(0));
    if DebugFile <> '' then
      Lines.Add('Debug file: ' + DebugFile);
    Lines.Add('');
    if Assigned(AObject) then
    begin
      Lines.Add('Exception: ' + AObject.ClassName);
      if AObject is Exception then
        Lines.Add('Message: ' + Exception(AObject).Message);
    end;
    Lines.Add('Address: ' + PlaceOf(AAddress));
    Lines.Add('');
    Lines.Add(Format('Thread %d (raised the exception):', [GetCurrentThreadId]));
    Lines.Add('  ' + PlaceOf(AAddress));
    var Addresses: TArray<CodePointer> := [AAddress];
    for var Index := 0 to WithoutStartFrames(AFrames, AFrameCount) - 1 do
    begin
      Lines.Add('  ' + PlaceOf(AFrames[Index]));
      Addresses := Addresses + [AFrames[Index]];
    end;
    for var FileName in ModulesWithoutLines(Addresses) do
      if (DebugFile <> '') and SameText(FileName, ExtractFileName(ParamStr(0))) then
        Lines.Add('  (' + FileName + ': its lines are in its .dbg - lumi dbg lines <this report> <the .dbg>)')
      else
        Lines.Add('  (' + FileName + ' was built without debug information: no lines)');
    AddOtherThreads(Lines);
    { the raises before it, the latest last (this one left out) }
    Lines.Add('');
    Lines.Add('Earlier exceptions:');
    EnterCriticalSection(RecentLock);
    try
      var Shown := 0;
      var Count := Min(RecentTotal, RecentCount);
      for var Step := Count downto 1 do
      begin
        var Item := Recent[(RecentNext - Step + RecentCount * 2) mod RecentCount];
        if (Item.Address = AAddress) and Assigned(AObject) and (Item.ClassName = AObject.ClassName) then
          Continue;
        Lines.Add(Format('  %s  thread %d  %s: %s  at %s', [FormatDateTime('hh:nn:ss.zzz', Item.Time), Item.Thread,
          Item.ClassName, Item.Message, PlaceOf(Item.Address)]));
        Inc(Shown);
      end;
      if Shown = 0 then
        Lines.Add('  (none)');
    finally
      LeaveCriticalSection(RecentLock);
    end;
    Lines.Add('');
    Lines.Add('Modules:');
    AddModules(Lines);
    Lines.Add('');
    Lines.Add('System:');
    Lines.Add('  ' + TOSVersion.ToString);
    var Memory := Default(MEMORYSTATUSEX);
    Memory.dwLength := SizeOf(Memory);
    if GlobalMemoryStatusEx(Memory) then
      Lines.Add(Format('  memory: %d MB of %d MB free (%d%% in use)', [Memory.ullAvailPhys div (1024 * 1024),
        Memory.ullTotalPhys div (1024 * 1024), Memory.dwMemoryLoad]));
    Lines.Add(Format('  processors: %d', [TThread.ProcessorCount]));
    Result := Lines.Text;
  finally
    Lines.Free;
  end;
end;

function WriteExceptionReport(AObject: TObject; AAddress: CodePointer; AFrameCount: Integer; AFrames: PCodePointer): string;
begin
  Result := '';
  { off, or a report failing while it is written }
  if not Enabled or Reporting then
    Exit;
  Reporting := True;
  try
    try
      var Text := ExceptionReportText(AObject, AAddress, AFrameCount, AFrames);
      var Stream := TFileStream.Create(ExceptionReportFile, fmCreate);
      try
        var Bytes := TEncoding.UTF8.GetBytes(Text);
        if Length(Bytes) > 0 then
          Stream.WriteBuffer(Bytes[0], Length(Bytes));
      finally
        Stream.Free;
      end;
      Result := ExceptionReportFile;
    except
      Result := '';
    end;
  finally
    Reporting := False;
  end;
end;

initialization
  InitCriticalSection(RecentLock);

finalization
  if Enabled then
  begin
    RaiseProc := PreviousRaiseProc;
    ExceptionContextProc := PreviousContextProc;
    ExceptProc := PreviousExceptProc;
  end;
  DoneCriticalSection(RecentLock);

end.
