unit System.DllLoader;

{
  네이티브 sc_*.dll 을 <b>비트수에 맞는 폴더</b>에서 절대경로로 확보한다.

  이 저장소의 전역 규약은 "32/64 동일 파일명 + 폴더로 구분" 이다 —
  64비트는 <c>lib\dll\lumixxx.dll</c>, 32비트는 <c>lib\dll\win32\lumixxx.dll</c>.
  그런데 시스템 PATH 에는 64비트 폴더만 올라와 있어서, 32비트 프로세스가
  이름으로 DLL 을 찾으면 <b>64비트 파일을 찾아내고</b> 거기서 끝난다
  (오류 193 = %1 is not a valid Win32 application). 파일을 찾았으므로
  나머지 검색 경로는 더 보지 않는다.

  PATH 로는 이것을 고칠 수 없다 — PATH 는 비트수를 가리지 못하므로 32비트
  폴더를 앞에 두면 이번에는 64비트 프로세스가 같은 이유로 죽는다.
  그래서 <b>이름 조회가 실패한 뒤</b> 우리가 절대경로로 다시 잡아 준다.

  리눅스에서는 dlopen 이다. 이름은 파일 이름 그대로('libsales.so.2')이고 프로그램 폴더 → 시스템의 검색 → FB_DLL
  순서로 찾는다. PATH 는 보지 않는다. InstallFallback… 은 하는 일이 없다: 지연 임포트에 훅이 없고(FB_DLL 도 보지 않는다),
  비트수가 다른 사본을 집는 일도 없다.
}

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>비트수에 맞는 네이티브 DLL 을 절대경로로 확보하는 로더.</summary>
  /// <remarks>
  ///   두 가지 방식으로 쓴다.
  ///   <list type="bullet">
  ///     <item>자동 — <see cref="InstallFallback"/> 이 건 훅이 <c>delayed</c> 임포트의
  ///       이름 조회 실패를 받아 비트수에 맞는 파일로 대신 로드한다. 이 유닛의
  ///       <c>initialization</c> 이 자동으로 설치하므로 보통 아무 것도 하지 않아도 된다.</item>
  ///     <item>명시 — 기능 진입점에서 <see cref="Ensure"/> 를 불러 미리 확보하고
  ///       실패 사유를 그 자리에서 사용자에게 알린다.</item>
  ///   </list>
  ///
  ///   주의: <b>로드타임 <c>external</c> 에는 이 로더가 닿지 않는다.</b> 로드타임 임포트는
  ///   우리 코드가 한 줄도 돌기 전에 로더가 해석하므로, 실패하면 BPL 자체가 뜨지 않는다.
  ///   네이티브 DLL 을 무는 <c>external</c> 은 <b>반드시 <c>delayed</c></b> 로 선언할 것.
  /// </remarks>
  TDllLoader = class
  strict private
    class destructor Destroy;
  public
    /// <summary>DLL 을 비트수에 맞는 경로에서 로드해 둔다. 이미 로드돼 있으면 아무 것도 하지 않는다.</summary>
    /// <remarks>
    ///   먼저 절대경로로 로드해 두면 그 뒤의 <b>이름</b> 조회가 같은 모듈을 돌려준다 —
    ///   Windows 는 로드된 모듈을 base name 으로 매칭한다. 호출은 몇 번이든 안전하다.
    /// </remarks>
    /// <param name="ADllName">DLL 파일명 (예: <c>lumiimage.dll</c>).</param>
    /// <param name="AError">실패 사유(out). 성공이면 빈 문자열.</param>
    /// <returns>확보했으면 True.</returns>
    class function  Ensure(const ADllName: string; out AError: string): Boolean; static;
    /// <summary>Windows 의 DLL 이 이 Windows 에 있는지. 있으면 읽어 둔다.</summary>
    /// <remarks>
    ///   모든 Windows 에 있지는 않은 DLL(<c>wscapi.dll</c>, <c>wlanapi.dll</c>)의 함수는 <c>delayed</c> 로 선언되어 있어, 없으면
    ///   부를 때 예외가 난다. 그 앞에서 이것으로 물어 "이 Windows 에는 없음"으로 답한다. 시스템 폴더에서만 찾는다.
    /// </remarks>
    class function  HasSystemLibrary(const ADllName: string): Boolean; static;
    /// <summary>지연 로드 실패 폴백 훅을 설치한다. 이미 설치돼 있으면 아무 것도 하지 않는다.</summary>
    /// <remarks>
    ///   훅은 프로세스 전역이므로 <b>기존 훅을 보관했다가 그대로 위임</b>하고,
    ///   <see cref="UninstallFallback"/> 에서 복원한다. 실패했을 때만 개입하므로
    ///   이미 잘 뜨는 DLL 의 동작은 바뀌지 않는다.
    /// </remarks>
    class procedure InstallFallback; static;
    /// <summary>DLL 을 읽고 핸들을 돌려준다 — 이름으로 먼저, 실패하면 비트수에 맞는 절대경로로.</summary>
    /// <remarks>
    ///   이름만 넘기는 <c>LoadLibrary</c> 자리에 쓴다. 이름 조회가 앱 폴더 배포를 그대로 존중하고, 그것이 실패하면
    ///   <see cref="ResolvePath"/> 가 찾은 파일을 읽는다 — 32비트 프로세스는 PATH 의 64비트 사본을 만나 193 으로
    ///   실패하므로 두 번째 시도가 <c>&lt;dir&gt;\win32\</c> 사본을 읽는다.
    ///   참조수를 올린 핸들이므로 <c>LoadLibrary</c> 처럼 <c>FreeLibrary</c> 로 반납할 수 있다.
    ///   주의: 실패하면 0 이고 <c>GetLastError</c> 는 마지막 시도의 오류다(절대경로를 못 찾았으면 이름 조회의 오류).
    /// </remarks>
    /// <param name="ADllName">DLL 파일명 (예: <c>lumimath.dll</c>).</param>
    /// <returns>모듈 핸들. 못 읽으면 0.</returns>
    class function  Load(const ADllName: string): System.HMODULE; static;
    /// <summary>지정한 DLL 의 비트수에 맞는 절대경로를 찾는다.</summary>
    /// <remarks>
    ///   찾는 순서는 환경변수 <c>FB_DLL</c> → <c>PATH</c> 의 각 항목이며,
    ///   각 후보 디렉터리에서 32비트 프로세스는 <c>&lt;dir&gt;\win32\</c> 를,
    ///   64비트 프로세스는 <c>&lt;dir&gt;\</c> 를 본다.
    /// </remarks>
    /// <param name="ADllName">DLL 파일명.</param>
    /// <returns>찾은 전체 경로. 없으면 빈 문자열.</returns>
    class function  ResolvePath(const ADllName: string): string; static;
    /// <summary>폴백 훅을 제거하고 이전 훅을 복원한다.</summary>
    /// <remarks>BPL 언로드 전에 반드시 호출해야 한다 — 훅 포인터가 언로드된 코드를
    /// 가리킨 채 남으면 그 다음 지연 로드 실패에서 프로세스가 죽는다.</remarks>
    class procedure UninstallFallback; static;
    /// <summary>모듈 하나(EXE·BPL)의 지연 로드 실패 훅 자리에 폴백 훅을 건다.</summary>
    /// <remarks>
    ///   주의: 훅 자리는 <b>모듈마다 따로</b> 있다 — SysInit 은 패키지에 들지 않고 모듈마다 링크되므로, FBCore 가 건 훅은
    ///   FBCore 자신의 지연 임포트에만 듣는다. 런타임 패키지로 빌드한 앱·IDE 에서 다른 BPL 의 지연 임포트도 폴백을 받으려면
    ///   그 유닛이 자기 자리를 넘겨 건다: <c>TDllLoader.InstallFallbackAt(pfnDliFailureHook)</c>(initialization).
    ///   같은 자리를 여러 유닛이 걸면 횟수를 센다. 다른 훅이 이미 걸린 자리는 건드리지 않는다.
    /// </remarks>
    /// <param name="ASlot">호출한 모듈의 <c>pfnDliFailureHook</c>(SysInit) — 훅 변수의 주소다.</param>
    class procedure InstallFallbackAt(ASlot: Pointer); static;
    /// <summary><see cref="InstallFallbackAt"/> 의 짝 — finalization 에서 같은 자리로 부른다.</summary>
    /// <remarks>주의: 모듈이 내려가기 전에 반드시 부른다 — 기록해 둔 자리가 내려간 모듈의 메모리가 된다.</remarks>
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
