unit System.DllLoader;

{
  Secures the native sc_*.dll by absolute path from the folder matching the bitness.

  The global convention of this repository is "same file name for 32/64, distinguished by folder":
  64-bit is <c>lib\dll\lumixxx.dll</c>, 32-bit is <c>lib\dll\win32\lumixxx.dll</c>.
  But only the 64-bit folder is on the system PATH, so when a 32-bit process looks up a DLL by name it
  finds the 64-bit file and stops there
  (error 193 = %1 is not a valid Win32 application). Since a file was found,
  the rest of the search path is not looked at.

  PATH cannot fix this: PATH cannot distinguish bitness, so putting the 32-bit folder first would make
  64-bit processes die for the same reason.
  So after the lookup by name fails, we locate it again by absolute path.

  On Linux it is dlopen. The name is the file's own ('libsales.so.2'), looked for in the program's folder, then by the
  system, then in FB_DLL. PATH is not used. InstallFallback does nothing: delayed imports have no hook there (and do not
  look at FB_DLL), and there is no copy of another bitness to pick up.
}

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>Loader that secures the native DLL matching the bitness by absolute path.</summary>
  /// <remarks>
  ///   Used in two ways.
  ///   <list type="bullet">
  ///     <item>Automatic: the hook installed by <see cref="InstallFallback"/> catches the failed name lookup of a
  ///       <c>delayed</c> import and loads the file matching the bitness instead. The <c>initialization</c> of this
  ///       unit installs it automatically, so usually nothing needs to be done.</item>
  ///     <item>Explicit: call <see cref="Ensure"/> at a feature's entry point to secure it in advance and tell the
  ///       user the failure reason right there.</item>
  ///   </list>
  ///
  ///   Warning: this loader does not reach load-time <c>external</c>. The loader resolves load-time imports
  ///   before a single line of our code runs, so on failure the BPL itself does not load.
  ///   An <c>external</c> that binds a native DLL must be declared <c>delayed</c>.
  /// </remarks>
  TDllLoader = class
  strict private
    class destructor Destroy;
  public
    /// <summary>Loads the DLL from the path matching the bitness. Does nothing if it is already loaded.</summary>
    /// <remarks>
    ///   Loading it by absolute path first makes later lookups by name return the same module: Windows matches
    ///   loaded modules by base name. It is safe to call any number of times.
    /// </remarks>
    /// <param name="ADllName">DLL file name (e.g. <c>lumiimage.dll</c>).</param>
    /// <param name="AError">Failure reason (out). Empty string on success.</param>
    /// <returns>True if secured.</returns>
    class function  Ensure(const ADllName: string; out AError: string): Boolean; static;
    /// <summary>Whether a Windows DLL exists on this Windows. If it does, it is loaded.</summary>
    /// <remarks>
    ///   Functions of DLLs not present on every Windows (<c>wscapi.dll</c>, <c>wlanapi.dll</c>) are declared
    ///   <c>delayed</c>, so calling them when absent raises an exception. Ask this first and answer "not on this
    ///   Windows". Searches only the system folder.
    /// </remarks>
    class function  HasSystemLibrary(const ADllName: string): Boolean; static;
    /// <summary>Installs the delay-load failure fallback hook. Does nothing if already installed.</summary>
    /// <remarks>
    ///   The hook is process global, so it keeps the existing hook and delegates to it, and restores it in
    ///   <see cref="UninstallFallback"/>. It only steps in on failure, so the behavior of DLLs that already load well
    ///   does not change.
    /// </remarks>
    class procedure InstallFallback; static;
    /// <summary>Loads a DLL and returns the handle: by name first, then by the absolute path matching the bitness.</summary>
    /// <remarks>
    ///   Use it where <c>LoadLibrary</c> with only a name was used. The name lookup respects app-folder deployment as
    ///   is, and if it fails the file found by <see cref="ResolvePath"/> is loaded. A 32-bit process meets the 64-bit
    ///   copy on PATH and fails with 193, so the second attempt loads the <c>&lt;dir&gt;\win32\</c> copy.
    ///   The handle has its reference count raised, so it can be returned with <c>FreeLibrary</c> like
    ///   <c>LoadLibrary</c>.
    ///   Warning: on failure it is 0 and <c>GetLastError</c> is the error of the last attempt (the name lookup's error
    ///   if no absolute path was found).
    /// </remarks>
    /// <param name="ADllName">DLL file name (e.g. <c>lumimath.dll</c>).</param>
    /// <returns>Module handle. 0 if it cannot be loaded.</returns>
    class function  Load(const ADllName: string): System.HMODULE; static;
    /// <summary>Finds the absolute path of the given DLL matching the bitness.</summary>
    /// <remarks>
    ///   The search order is the environment variable <c>FB_DLL</c> → each entry of <c>PATH</c>, and in each candidate
    ///   directory a 32-bit process looks at <c>&lt;dir&gt;\win32\</c> and a 64-bit process at <c>&lt;dir&gt;\</c>.
    /// </remarks>
    /// <param name="ADllName">DLL file name.</param>
    /// <returns>Full path found. Empty string if none.</returns>
    class function  ResolvePath(const ADllName: string): string; static;
    /// <summary>Removes the fallback hook and restores the previous hook.</summary>
    /// <remarks>Must be called before the BPL is unloaded: if the hook pointer is left pointing at unloaded code, the
    /// process dies on the next delay-load failure.</remarks>
    class procedure UninstallFallback; static;
    /// <summary>Installs the fallback hook in the delay-load failure hook slot of one module (EXE or BPL).</summary>
    /// <remarks>
    ///   Warning: each module has its own hook slot. SysInit is not part of packages but linked into each module,
    ///   so a hook installed by FBCore only works for FBCore's own delayed imports. For another BPL's delayed imports
    ///   to get the fallback in apps or IDEs built with runtime packages, that unit passes its own slot:
    ///   <c>TDllLoader.InstallFallbackAt(pfnDliFailureHook)</c> (initialization).
    ///   If several units install into the same slot, they are counted. A slot with another hook already installed is
    ///   not touched.
    /// </remarks>
    /// <param name="ASlot">The calling module's <c>pfnDliFailureHook</c> (SysInit): the address of the hook variable.</param>
    class procedure InstallFallbackAt(ASlot: Pointer); static;
    /// <summary>Counterpart of <see cref="InstallFallbackAt"/>: call it from finalization with the same slot.</summary>
    /// <remarks>Warning: always call it before the module is unloaded; the recorded slot becomes memory of an unloaded
    /// module.</remarks>
    class procedure UninstallFallbackAt(ASlot: Pointer); static;
  end;

var
  { MoonCompiler: SysInit is linked into every module but not visible to its
    units as Delphi makes it, so these stand in for SysInit's delay-load
    failure hook: pfnDliFailureHook is the address of a hook slot, as in
    Delphi, and the units passing it to InstallFallbackAt compile unchanged.
    A hook stored here is not called. The platform is 64-bit only, where the
    hook's work (loading the win32\ copy of a DLL) does not arise;
    InstallFallback puts the FB_DLL folder on the DLL search path instead. }
  GModuleHookSlot: Pointer = nil;
  pfnDliFailureHook: Pointer = @GModuleHookSlot;

implementation

{ 지연 로드 훅 타입(TDelayedLoadHook·PDelayLoadInfo)과 pfnDliFailureHook 은 SysInit 에 있다.
  SysInit 은 모든 유닛에 암시적으로 포함되므로 uses 에 적으면 E2004(중복 선언)가 난다 —
  적지 않아도 그 인터페이스 심볼은 그대로 보인다. }
{$REGION 'uses'}
uses
{$IFDEF MSWINDOWS}
  System.IOUtils,
  System.StrUtils,
  Winapi.Windows;
{$ELSE}
  BaseUnix,
  dl;
{$ENDIF}
{$ENDREGION}

{$IFNDEF MSWINDOWS}
{$I System.DllLoader.Linux.inc}
{$ELSE}

{ SysInit's delay-load types, which Delphi makes visible implicitly }
type
  dliNotification = (dliStartProcessing, dliNotePreLoadLibrary, dliNotePreGetProcAddress, dliFailLoadLibrary,
    dliFailGetProcAddress, dliNoteEndProcessing);
  TDelayLoadInfo = record
    cb: LongWord;
    pidd: Pointer;
    ppfn: Pointer;
    szDll: PAnsiChar;
    dlp: record
      fImportByName: LongBool;
      szProcName: PAnsiChar;
    end;
    hmodCur: THandle;
    pfnCur: Pointer;
    dwLastError: LongWord;
  end;
  PDelayLoadInfo = ^TDelayLoadInfo;
  TDelayedLoadHook = function(dliNotify: dliNotification; pdli: PDelayLoadInfo): Pointer; stdcall;

const
  // 32비트 산출물이 담기는 하위 폴더 이름 (전역 규약: 동일 파일명 + 폴더로 구분)
  WIN32_SUBDIR = 'win32';
  // DLL 폴더를 직접 지정하는 환경변수. 있으면 PATH 보다 먼저 본다.
  DLL_DIR_ENV = 'FB_DLL';

{ 훅 상태는 유닛 전역으로 둔다 — 훅은 클래스 밖의 일반 함수라 strict private 클래스
  변수에는 닿지 못한다. 이 모듈(FBCore) 자신의 설치/해제는 유닛 초기화·종료에서만 일어난다. }
var
  GInstalled: Boolean = False;
  GPrevHook: Pointer = nil;
  { InstallFallbackAt 으로 건 다른 모듈의 훅 자리와 건 횟수 — GSlotLock 안에서만 만진다.
    주의: LoadPackage 로 올린 BPL 의 유닛 초기화는 LoadLibrary 가 돌아온 뒤(로더 잠금 밖)에 돈다 — 두 스레드가 동시에
    패키지를 올리거나 내리면 이 배열을 함께 고쳐 자리 기록을 잃었다. }
  GSlots: TArray<Pointer>;
  GSlotCounts: TArray<Integer>;
  GSlotLock: TRTLCriticalSection;

{ 후보 디렉터리 하나에서 비트수에 맞는 파일을 찾는다. 찾으면 전체 경로, 없으면 빈 문자열. }
function FindInDirUnsafe(const ADir, ADllName: string): string;
begin
  Result := '';

  // 주의: PATH 항목은 따옴표로 감싸여 올 수 있다("C:\Program Files\Foo") — 벗기지 않으면 TPath.Combine 이 잘못된
  //   글자로 보고 예외를 냈다.
  var LBase := ExcludeTrailingPathDelimiter(ADir.Trim.DeQuotedString('"').Trim);
  if LBase = '' then
  begin
    Exit;
  end;

  // 주의: 루트에서 시작하지 않는 항목('.', 'bin', 'C:foo')은 보지 않는다 — 현재 폴더 기준으로 풀려, 문서를 연 폴더에
  //   놓인 같은 이름의 DLL 을 읽게 된다.
  if (Length(LBase) = 2) and (LBase[2] = ':') then
  begin
    LBase := LBase + PathDelim;
  end;

  var LRooted := LBase.StartsWith('\\') or
    ((Length(LBase) >= 3) and (LBase[2] = ':') and CharInSet(LBase[3], ['\', '/']));
  if not LRooted then
  begin
    Exit;
  end;

  var LIsWin32Dir := SameText(ExtractFileName(LBase), WIN32_SUBDIR);

{$IFDEF WIN32}
  // 32비트: <dir>\win32\ 가 정답. 다만 지정된 폴더가 이미 win32 면 그 안을 그대로 본다.
  if not LIsWin32Dir then
  begin
    var LSub := TPath.Combine(TPath.Combine(LBase, WIN32_SUBDIR), ADllName);
    if TFile.Exists(LSub) then
    begin
      Exit(LSub);
    end;
  end;

  if LIsWin32Dir then
  begin
    var LDirect := TPath.Combine(LBase, ADllName);
    if TFile.Exists(LDirect) then
    begin
      Exit(LDirect);
    end;
  end;
{$ELSE}
  // 64비트: win32 폴더는 건너뛴다 — 거기 있는 것은 우리 것이 아니다.
  if LIsWin32Dir then
  begin
    Exit;
  end;

  var LDirect := TPath.Combine(LBase, ADllName);
  if TFile.Exists(LDirect) then
  begin
    Exit(LDirect);
  end;
{$ENDIF}
end;

{ FindInDirUnsafe 를 예외 없이 부른다 — 이상한 PATH 항목 하나 때문에 나머지 후보를 못 보면 안 된다. }
function FindInDir(const ADir, ADllName: string): string;
begin
  try
    Result := FindInDirUnsafe(ADir, ADllName);
  except
    Result := '';
  end;
end;

{ 이름 조회가 실패한 지연 임포트를 비트수에 맞는 파일로 대신 잡아 준다.
  nil 을 돌려주면 RTL 은 원래대로 진행한다(다음 훅 → 예외).

  주의: 로그를 남기지 않는다 — 이 훅은 BPL 로드 도중 어느 스레드에서든 불릴 수 있어
  다른 싱글톤이 아직 준비되지 않았을 수 있다. }
function DelayLoadFallbackHook(dliNotify: dliNotification; pdli: PDelayLoadInfo): Pointer; stdcall;
begin
  Result := nil;

  // 주의: 이 훅에서 예외가 나가면 __delayLoadHelper2 를 지나 지연 임포트를 부른 자리로 샌다 — 무엇이 나든 nil 로 접는다.
  try
    if (dliNotify = dliFailLoadLibrary) and Assigned(pdli) and Assigned(pdli^.szDll) then
    begin
      var LDll := string(AnsiString(pdli^.szDll));

      var LHandle := GetModuleHandle(PChar(LDll));
      if LHandle = 0 then
      begin
        var LPath := TDllLoader.ResolvePath(LDll);
        if LPath <> '' then
        begin
          // 주의: 절대 경로로 읽을 때 그 DLL 의 의존(libmariadb.dll 등)은 그 폴더에서 먼저 찾게 한다 — 기본 검색은 PATH 의
          //   다른 비트수 사본을 먼저 집어 193 으로 실패했다(이 훅이 막으려던 실패가 한 층 아래에서 되풀이됐다).
          LHandle := LoadLibraryEx(PChar(LPath), 0, LOAD_WITH_ALTERED_SEARCH_PATH);
        end;
      end;

      if LHandle <> 0 then
      begin
        Exit(Pointer(LHandle));
      end;
    end;

    // 우리가 해결하지 못했으면 원래 걸려 있던 훅의 판단을 존중한다.
    if Assigned(GPrevHook) then
    begin
      Result := TDelayedLoadHook(GPrevHook)(dliNotify, pdli);
    end;
  except
    Result := nil;
  end;
end;

{$REGION 'TDllLoader'}
class destructor TDllLoader.Destroy;
begin
  UninstallFallback;
end;

class function TDllLoader.Ensure(const ADllName: string; out AError: string): Boolean;
begin
  AError := '';

  // 같은 이름의 모듈이 이미 있으면 그것을 쓴다 — 그 뒤의 이름 조회도 같은 것을 만난다.
  if GetModuleHandle(PChar(ADllName)) <> 0 then
  begin
    Exit(True);
  end;

  var LPath := ResolvePath(ADllName);
  if LPath = '' then
  begin
    AError := Format('%s 를 찾을 수 없습니다. %s 환경변수나 PATH 에서 %d비트용 폴더를 확인하세요.',
      [ADllName, DLL_DIR_ENV, SizeOf(Pointer) * 8]);
    Exit(False);
  end;

  if LoadLibraryEx(PChar(LPath), 0, LOAD_WITH_ALTERED_SEARCH_PATH) = 0 then
  begin
    var LErr := GetLastError;
    AError := Format('%s 로드 실패(오류 %d: %s): %s',
      [ADllName, LErr, SysErrorMessage(LErr), LPath]);
    Exit(False);
  end;

  Result := True;
end;

class function TDllLoader.HasSystemLibrary(const ADllName: string): Boolean;
begin
  { 읽은 채로 둔다: 뒤에 지연 임포트가 이름으로 찾을 때 이 모듈을 만난다(프로그램 폴더나 PATH 의 같은 이름이 아니라) }
  Result := LoadLibraryEx(PChar(ADllName), 0, LOAD_LIBRARY_SEARCH_SYSTEM32) <> 0;
end;

class procedure TDllLoader.InstallFallback;
begin
  if GInstalled then
  begin
    Exit;
  end;

  { RTL 의 SetDliFailureHook2 는 쓰지 않는다 — 구현이 값 파라미터에 @ 를 붙여
    함수 주소가 아니라 스택 슬롯의 주소를 저장한다. 그러면 훅이 걸린 것처럼 보이지만
    실제로는 우리 함수가 불리지 않는다. 훅 변수에 직접 대입한다. }
  GPrevHook := PPointer(pfnDliFailureHook)^;
  PPointer(pfnDliFailureHook)^ := @DelayLoadFallbackHook;
  GInstalled := True;
  { the hook is not called here (see pfnDliFailureHook): the DLL folder the
    hook would look in goes on the search path instead }
  var LEnvDir := GetEnvironmentVariable(DLL_DIR_ENV);
  if (LEnvDir <> '') and System.SysUtils.DirectoryExists(LEnvDir) then
    SetDllDirectory(PChar(LEnvDir));
end;

class function TDllLoader.Load(const ADllName: string): System.HMODULE;
begin
  { 주의: 이름만으로 찾을 때 <b>현재 폴더</b>는 보지 않는다 — 파일 대화상자로 연 폴더 같은 곳에 같은 이름의 DLL 이
    있으면 그것이 올라온다. 따로 정한 DLL 폴더가 없을 때만 건드린다(있으면 이미 현재 폴더가 빠져 있다);
    프로그램 폴더·시스템 폴더·PATH 는 그대로 찾는다. }
  var LDllDir: array[0..1] of Char;
  if GetDllDirectory(Length(LDllDir), LDllDir) = 0 then
  begin
    SetDllDirectory('');
  end;

  Result := LoadLibrary(PChar(ADllName));
  if (Result <> 0) or (ADllName = '') then
  begin
    Exit;
  end;

  var LErr := GetLastError;
  var LPath := ResolvePath(ADllName);
  if LPath = '' then
  begin
    SetLastError(LErr);
    Exit;
  end;

  Result := LoadLibraryEx(PChar(LPath), 0, LOAD_WITH_ALTERED_SEARCH_PATH);
end;

class function TDllLoader.ResolvePath(const ADllName: string): string;
begin
  Result := '';

  if ADllName = '' then
  begin
    Exit;
  end;

  var LEnvDir := GetEnvironmentVariable(DLL_DIR_ENV);
  if LEnvDir <> '' then
  begin
    Result := FindInDir(LEnvDir, ADllName);
    if Result <> '' then
    begin
      Exit;
    end;
  end;

  for var LEntry in GetEnvironmentVariable('PATH').Split([';']) do
  begin
    Result := FindInDir(LEntry, ADllName);
    if Result <> '' then
    begin
      Exit;
    end;
  end;
end;

class procedure TDllLoader.InstallFallbackAt(ASlot: Pointer);
begin
  if (ASlot = nil) or (ASlot = pfnDliFailureHook) then
  begin
    // FBCore 자신의 자리는 InstallFallback 이 맡는다(정적 링크한 앱에서는 모든 유닛이 이 자리를 넘긴다).
    InstallFallback;
    Exit;
  end;

  EnterCriticalSection(GSlotLock);
  try
    for var I := 0 to High(GSlots) do
    begin
      if GSlots[I] = ASlot then
      begin
        Inc(GSlotCounts[I]);
        Exit;
      end;
    end;

    if PPointer(ASlot)^ <> nil then
    begin
      Exit;
    end;

    PPointer(ASlot)^ := @DelayLoadFallbackHook;
    GSlots := GSlots + [ASlot];
    GSlotCounts := GSlotCounts + [1];
  finally
    LeaveCriticalSection(GSlotLock);
  end;
end;

class procedure TDllLoader.UninstallFallbackAt(ASlot: Pointer);
begin
  EnterCriticalSection(GSlotLock);
  try
    for var I := 0 to High(GSlots) do
    begin
      if GSlots[I] <> ASlot then
      begin
        Continue;
      end;

      Dec(GSlotCounts[I]);
      if GSlotCounts[I] = 0 then
      begin
        if PPointer(ASlot)^ = @DelayLoadFallbackHook then
        begin
          PPointer(ASlot)^ := nil;
        end;

        Delete(GSlots, I, 1);
        Delete(GSlotCounts, I, 1);
      end;

      Exit;
    end;
  finally
    LeaveCriticalSection(GSlotLock);
  end;
end;

class procedure TDllLoader.UninstallFallback;
begin
  if not GInstalled then
  begin
    Exit;
  end;

  PPointer(pfnDliFailureHook)^ := GPrevHook;
  GPrevHook := nil;
  GInstalled := False;
end;
{$ENDREGION}

initialization
  InitializeCriticalSection(GSlotLock);
  TDllLoader.InstallFallback;

finalization
  TDllLoader.UninstallFallback;
  DeleteCriticalSection(GSlotLock);
{$ENDIF}

end.
