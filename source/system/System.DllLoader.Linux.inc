{ System.DllLoader on Linux. A library is named as its file is ('libsales.so.2'). The order is the one of Windows: the
  program's own folder, the system's search (the run path, LD_LIBRARY_PATH, ld.so.cache), then the folder in FB_DLL.
  A name that depends on the current folder is not taken. }

const
  DLL_DIR_ENV = 'FB_DLL';

{ no folder in it, or from the root on }
function IsPlainOrFull(const AName: string): Boolean;
begin
  Result := (AName <> '') and (Pos(#0, AName) = 0) and (AName.StartsWith('/') or (Pos('/', AName) = 0));
end;

{ '' when there is none }
function FindInDir(const ADir, ADllName: string): string;
begin
  Result := '';
  if not ADir.StartsWith('/') then
    Exit;
  Result := IncludeTrailingPathDelimiter(ADir) + ADllName;
  if not FileExists(Result) then
    Result := '';
end;

function OpenLibrary(const AFile: string): System.HMODULE;
begin
  Result := System.HMODULE(dlopen(PAnsiChar(UTF8Encode(AFile)), RTLD_NOW));
end;

{ the reason of the last one that failed }
function OpenError: string;
begin
  Result := string(UTF8String(AnsiString(dlerror())));
end;

class destructor TDllLoader.Destroy;
begin
  UninstallFallback;
end;

class function TDllLoader.Ensure(const ADllName: string; out AError: string): Boolean;
begin
  AError := '';
  { stays loaded: a later search by its name finds this one }
  Result := Load(ADllName) <> 0;
  if not Result then
    AError := if IsPlainOrFull(ADllName) then OpenError else ADllName + ': ' + SysErrorMessage(ESysEINVAL);
end;

class function TDllLoader.HasSystemLibrary(const ADllName: string): Boolean;
begin
  Result := (ADllName <> '') and (Pos('/', ADllName) = 0) and (OpenLibrary(ADllName) <> 0);
end;

class function TDllLoader.Load(const ADllName: string): System.HMODULE;
begin
  Result := 0;
  if not IsPlainOrFull(ADllName) then
    Exit;
  if not ADllName.StartsWith('/') then
  begin
    var Own := FindInDir(ExtractFileDir(ParamStr(0)), ADllName);
    if Own <> '' then
      Result := OpenLibrary(Own);
  end;
  if Result = 0 then
    Result := OpenLibrary(ADllName);
  if (Result = 0) and not ADllName.StartsWith('/') then
  begin
    var Path := FindInDir(GetEnvironmentVariable(DLL_DIR_ENV), ADllName);
    if Path <> '' then
      Result := OpenLibrary(Path);
  end;
end;

{ FB_DLL's folder, then the program's; what the system's search finds has no path before it is loaded }
class function TDllLoader.ResolvePath(const ADllName: string): string;
begin
  Result := '';
  if (ADllName = '') or (Pos('/', ADllName) > 0) or (Pos(#0, ADllName) > 0) then
    Exit;
  Result := FindInDir(GetEnvironmentVariable(DLL_DIR_ENV), ADllName);
  if Result = '' then
    Result := FindInDir(ExtractFileDir(ParamStr(0)), ADllName);
end;

{ The hook is for the copies of two widths that Windows' search confuses; a delayed import here asks dlopen and has no
  hook to put anything in. The units that call these at their start do so on every system. }
class procedure TDllLoader.InstallFallback;
begin
end;

class procedure TDllLoader.UninstallFallback;
begin
end;

class procedure TDllLoader.InstallFallbackAt(ASlot: Pointer);
begin
end;

class procedure TDllLoader.UninstallFallbackAt(ASlot: Pointer);
begin
end;
