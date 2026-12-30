{ Linux: packages loaded while the program runs, and what needs Windows' modules and versions. }

const
  { Windows' language identifiers, as SysLocale has them (FormatDateTime's era formats) }
  LANG_CHINESE = $04;
  LANG_JAPANESE = $11;
  LANG_KOREAN = $12;
  SUBLANG_CHINESE_TRADITIONAL = 1;

procedure NotOnThisSystem(const AName: string);
begin
  raise ENotImplemented.CreateResFmt(@SNotOnThisSystem, [AName]);
end;


procedure WriteExitNote(const Text: string);
begin
  try
    if Assigned(ExitNoteProc) then
      ExitNoteProc(Text);
  except
    { the end of the program goes on }
  end;
  try
    { a service's standard error is its journal }
    WriteLn(StdErr, Text);
    Flush(StdErr);
  except
  end;
end;


{ A name without a folder is looked for as the loader does it: in the folder of the RTL package (its RUNPATH, $ORIGIN),
  then the system's. What the package requires is found beside it. }
function LoadPackage(const Name: string): HMODULE;
var
  FileName: RawByteString;
  Reason: string;
  Visited: TModuleList;
  J: SizeInt;
begin
  { a package brings the RTL package with it: a program that carries its own RTL would get a second one that nobody
    started }
  if FindHInstance(@ThreadvarPlaceProc) = 0 then
    raise EPackageError.CreateFmt('Could not load package %s: the program has its own copy of the run-time library. ' +
      'Build it with "runtimePackages": true', [Name]);
  if Name = '' then
    raise EPackageError.CreateFmt('Could not load package %s: %s', [Name, SysErrorMessage(ESysENOENT)]);
  FileName := ToSingleByteFileSystemEncodedFileName(UnicodeString(Name));
  dlerror();
  Result := HMODULE(dlopen(PAnsiChar(FileName), RTLD_NOW or RTLD_GLOBAL));
  if Result = 0 then
  begin
    Reason := LoaderError;
    raise EPackageError.CreateFmt('Could not load package %s: %s', [Name, Reason]);
  end;
  try
    Visited := nil;
    AddModule(Visited, Result);
    InitializeRequired(Result, Result, ImportedModules(0), Visited);
    InitializePackage(Result);
    { loaded by name, it is held by itself too (see UnloadPackage) }
    J := 0;
    while (J <= High(PkgRequired)) and (PkgRequired[J].Module <> Result) do
      Inc(J);
    if J > High(PkgRequired) then
    begin
      SetLength(PkgRequired, J + 1);
      PkgRequired[J].Module := Result;
      PkgRequired[J].Users := nil;
    end;
    AddModule(PkgRequired[J].Users, Result);
    Inc(LoadedPackages);
  except
    RunModuleExitProcs(Result);
    ReleaseRequired(Result);
    dlclose(Pointer(Result));
    raise;
  end;
end;


function GetModuleHandle(const ModuleName: string): HMODULE;
var
  FileName: RawByteString;
begin
  if ModuleName = '' then
    Exit(0);
  FileName := ToSingleByteFileSystemEncodedFileName(UnicodeString(ModuleName));
  Result := HMODULE(dlopen(PAnsiChar(FileName), RTLD_NOW or RTLD_NOLOAD));
  if Result <> 0 then
    dlclose(Pointer(Result));
end;


function FindHInstance(Address: Pointer): HMODULE;
var
  Own, Main: dl_info;
begin
  Result := 0;
  if (Address = nil) or (dladdr(Address, @Own) = 0) then
    Exit;
  { the program itself: 0, as HInstance is }
  if (dladdr(LinkMapOf(0)^.l_ld, @Main) <> 0) and (Own.dli_fbase = Main.dli_fbase) then
    Exit;
  Result := HMODULE(dlopen(Own.dli_fname, RTLD_NOW or RTLD_NOLOAD));
  if Result <> 0 then
    dlclose(Pointer(Result));
end;


function IsStaleModuleAddress(P: Pointer; Module: HMODULE): Boolean;
var
  Low, High: PByte;
begin
  if Module <> 0 then
  begin
    GetModuleImage(Module, Low, High);
    if (PByte(P) >= Low) and (PByte(P) < High) then
      Exit(True);
  end;
  { msync fails on a page that is not mapped }
  Result := msync(Pointer(PtrUInt(P) and not PtrUInt(4095)), 1, MS_ASYNC) <> 0;
end;


function CheckWin32Version(Major: Integer): Boolean;
begin
  Result := False;
  NotOnThisSystem('CheckWin32Version');
end;


function CheckWin32Version(Major, Minor: Integer): Boolean;
begin
  Result := False;
  NotOnThisSystem('CheckWin32Version');
end;


function GetFileVersion(const AFileName: Ansistring): Cardinal;
begin
  Result := 0;
  NotOnThisSystem('GetFileVersion');
end;


function GetFileVersion(const AFileName: UnicodeString): Cardinal;
begin
  Result := 0;
  NotOnThisSystem('GetFileVersion');
end;
