/// <summary>
///   PDB-based symbol resolver (thin wrapper over dbghelp.dll).
///   Drops the old `.dbg` format, `map2dbg` and the custom parser, and uses the standard API,
///   `dbghelp.SymFromAddrW` + `SymGetLineFromAddrW64`. `SymInitializeW(invade=True)` registers the PDBs of
///   the EXE and all loaded DLLs automatically (Build ID GUID matching).
///   PoC result: `docs/design/format/pdb-poc-report.md`.
///   Pipeline specification: `docs/design/format/pdb-pipeline.md`.
/// </summary>
unit System.SymbolResolver;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.Windows;
{$ENDREGION}

type
  /// <summary>Holds the function name and offset, source file and line number, module name and lookup status obtained
/// by resolving an address.</summary>
  TSymbolLocation = record
    FunctionName: string;
    FileName: string;
    Line: Integer;
    Module: string;
    Offset: UInt64;
    FnOk: Boolean;
    LineOk: Boolean;
    /// <summary>
    ///   Whether the name was guessed from the export table (<c>SYMFLAG_EXPORT</c>). If True it is not the real
    ///   symbol but the "nearest export", so it may be the name of a different function.
    /// </summary>
    /// <remarks>
    ///   Warning: system DLLs without a PDB (ntdll, kernel32 and so on) are the typical case: dbghelp looks only at
    ///   exports and returns the nearest one, so it answers <c>RtlUserThreadStart</c> with a wrong name such as
    ///   <c>RtlInitializeExceptionChain +$6A</c>.
    ///   A plausible but wrong name is worse than none, so when this value is True it is more honest for the consumer
    ///   to fall back to <c>module!0xaddress</c>.
    /// </remarks>
    FnFromExport: Boolean;
  end;

  /// <summary>Resolves runtime addresses of the current process with DbgHelp and formats them as location
/// strings.</summary>
  TSymbolResolver = class
  strict private
    class var FAvailable: Boolean;
    class var FEnabled: Boolean;
    class var FInitialized: Boolean;
    class var FLock: TRTLCriticalSection;
    class var FSearchPath: string;   { dbghelp keeps it internally, so keep it for the lifetime of the process }

    class constructor Create;
    class destructor Destroy;

    class function  EnsureLoaded: Boolean; static;
  public
    /// <summary>
    ///   Whether to use dbghelp.dll. True by default. <c>TCrashReport.UseDbgHelp</c> manages this value (its setter
    ///   keeps it in sync); change it here directly only in exceptional cases such as tests.
    /// </summary>
    /// <remarks>
    ///   Warning: it must be set before <see cref="Initialize"/> to have an effect, including the self-initialization
    ///   through <c>Resolve</c>/<c>EnsureLoaded</c> (at the first address resolution).
    ///   If False, <c>Initialize</c> does not load dbghelp.dll at all and just completes with
    ///   <c>FAvailable=False</c>.
    /// </remarks>
    class property Enabled: Boolean read FEnabled write FEnabled;

    /// <summary>
    ///   SymCleanup. For finalization and tests.
    /// </summary>
    class procedure Finalize;

    /// <summary>
    ///   Simple format: "Unit.Function +$offset (file.pas:line)".
    /// </summary>
    /// <param name="AAddr">Runtime address to format. If no symbol is found, this value is output as it is</param>
    /// <returns>Human-readable location string</returns>
    class function  FormatAddress(AAddr: UInt64): string; overload;

    /// <summary>
    ///   Only formats, using an already resolved <see cref="TSymbolLocation"/>. Use it when the caller has decided
    ///   whether to adopt the <see cref="Resolve"/> result and passes that value on as it is.
    /// </summary>
    /// <param name="AAddr">Original address used for resolving. Used in the output when there is no symbol</param>
    /// <param name="AInfo">Resolution result obtained with the same address</param>
    /// <returns>Human-readable location string</returns>
    /// <remarks>
    ///   Warning: this overload exists so that the crash report path does not resolve the same address twice.
    ///   One <c>Resolve</c> makes three calls, <c>SymFromAddrW</c>, <c>SymGetLineFromAddrW64</c> and
    ///   <c>SymGetModuleInfoW64</c>, inside a global lock. The <see cref="FormatAddress"/> without it calls
    ///   <c>Resolve</c> again internally, so a caller that already called <c>Resolve</c> to decide whether to adopt
    ///   it would double the round trips for every frame by using that one.
    ///   <c>AInfo</c> must have been obtained with <c>AAddr</c>: passing the result of another address silently prints
    ///   a wrong location.
    /// </remarks>
    class function  FormatAddress(AAddr: UInt64; const AInfo: TSymbolLocation): string; overload;

    /// <summary>
    ///   Loads dbghelp + SymInitializeW(invade=True). If <see cref="Enabled"/> is False, completes immediately with
    ///   <c>FAvailable=False</c> without loading dbghelp.dll.
    ///   Failure is tolerated: in that case every Resolve returns an empty TSymbolLocation.
    /// </summary>
    class procedure Initialize;

    /// <summary>
    ///   Whether symbol resolution is available.
    /// </summary>
    class function  IsAvailable: Boolean; static; inline;

    /// <summary>
    ///   Explicitly loads an additional PDB path (when a DLL was loaded later with LoadLibrary).
    /// </summary>
    class function  LoadModule(const AImagePath: string): UInt64;

    /// <summary>
    ///   Address → symbol information. FnOk=False if dbghelp is not loaded.
    /// </summary>
    class function  Resolve(AAddr: UInt64): TSymbolLocation;
  end;

implementation

{$REGION 'dbghelp API (런타임 바인딩)'}
type
  PSymbolInfoW = ^TSymbolInfoW;
  TSymbolInfoW = record
    SizeOfStruct: ULONG;
    TypeIndex: ULONG;
    Reserved: array[0..1] of UInt64;
    Index: ULONG;
    Size: ULONG;
    ModBase: UInt64;
    Flags: ULONG;
    Value: UInt64;
    Address: UInt64;
    Register: ULONG;
    Scope: ULONG;
    Tag: ULONG;
    NameLen: ULONG;
    MaxNameLen: ULONG;
    Name: array[0..255] of WideChar;
  end;

  PImagehlpLineW64 = ^TImagehlpLineW64;
  TImagehlpLineW64 = record
    SizeOfStruct: DWORD;
    Key: Pointer;
    LineNumber: DWORD;
    FileName: PWideChar;
    Address: UInt64;
  end;

  PImagehlpModuleW64 = ^TImagehlpModuleW64;
  TImagehlpModuleW64 = record
    SizeOfStruct: DWORD;
    BaseOfImage: UInt64;
    ImageSize: DWORD;
    TimeDateStamp: DWORD;
    CheckSum: DWORD;
    NumSyms: DWORD;
    SymType: DWORD;
    ModuleName: array[0..31] of WideChar;
    ImageName: array[0..255] of WideChar;
    LoadedImageName: array[0..255] of WideChar;
    LoadedPdbName: array[0..255] of WideChar;
    CVSig: DWORD;
    CVData: array[0..MAX_PATH*3 - 1] of WideChar;
    PdbSig: DWORD;
    PdbSig70: TGUID;
    PdbAge: DWORD;
    PdbUnmatched: BOOL;
    DbgUnmatched: BOOL;
    LineNumbers: BOOL;
    GlobalSymbols: BOOL;
    TypeInfo: BOOL;
    SourceIndexed: BOOL;
    Publics: BOOL;
    MachineType: DWORD;
    Reserved: DWORD;
  end;

  TSymInitializeW = function(hProcess: THandle; UserSearchPath: PWideChar; InvadeProcess: BOOL): BOOL; stdcall;
  TSymCleanup = function(hProcess: THandle): BOOL; stdcall;
  TSymSetOptions = function(SymOptions: DWORD): DWORD; stdcall;
  TSymLoadModuleExW = function(hProcess: THandle; hFile: THandle; ImageName: PWideChar; ModuleName: PWideChar; BaseOfDll: UInt64; DllSize: DWORD; Data: Pointer; Flags: DWORD): UInt64; stdcall;
  TSymFromAddrW = function(hProcess: THandle; Address: UInt64; Displacement: PUInt64; Symbol: PSymbolInfoW): BOOL; stdcall;
  TSymGetLineFromAddrW64 = function(hProcess: THandle; dwAddr: UInt64; pdwDisplacement: PDWORD; Line: PImagehlpLineW64): BOOL; stdcall;
  TSymGetModuleInfoW64 = function(hProcess: THandle; qwAddr: UInt64; ModuleInfo: PImagehlpModuleW64): BOOL; stdcall;

const
  /// <summary>SYMBOL_INFO.Flags — 이 심볼은 export 테이블에서 얻은 것(실제 심볼 아님).</summary>
  SYMFLAG_EXPORT               = $00000200;

  SYMOPT_CASE_INSENSITIVE      = $00000001;
  SYMOPT_UNDNAME               = $00000002;
  SYMOPT_DEFERRED_LOADS        = $00000004;
  SYMOPT_LOAD_LINES            = $00000010;
  SYMOPT_OMAP_FIND_NEAREST     = $00000020;
  SYMOPT_FAIL_CRITICAL_ERRORS  = $00000200;

var
  _SymInitializeW: TSymInitializeW;
  _SymCleanup: TSymCleanup;
  _SymSetOptions: TSymSetOptions;
  _SymLoadModuleExW: TSymLoadModuleExW;
  _SymFromAddrW: TSymFromAddrW;
  _SymGetLineFromAddrW64: TSymGetLineFromAddrW64;
  _SymGetModuleInfoW64: TSymGetModuleInfoW64;
  _SymRefreshModuleList: function(hProcess: THandle): BOOL; stdcall;
  _DbgHelp: HMODULE;

function LoadDbgHelp: Boolean;
begin
  if _DbgHelp <> 0 then
    Exit(Assigned(_SymInitializeW));

  _DbgHelp := LoadLibrary('dbghelp.dll');
  if _DbgHelp = 0 then
    Exit(False);

  @_SymInitializeW        := GetProcAddress(_DbgHelp, 'SymInitializeW');
  @_SymCleanup            := GetProcAddress(_DbgHelp, 'SymCleanup');
  @_SymSetOptions         := GetProcAddress(_DbgHelp, 'SymSetOptions');
  @_SymLoadModuleExW      := GetProcAddress(_DbgHelp, 'SymLoadModuleExW');
  @_SymFromAddrW          := GetProcAddress(_DbgHelp, 'SymFromAddrW');
  @_SymGetLineFromAddrW64 := GetProcAddress(_DbgHelp, 'SymGetLineFromAddrW64');
  @_SymGetModuleInfoW64   := GetProcAddress(_DbgHelp, 'SymGetModuleInfoW64');
  @_SymRefreshModuleList  := GetProcAddress(_DbgHelp, 'SymRefreshModuleList');

  Result := Assigned(_SymInitializeW) and Assigned(_SymFromAddrW);
end;
{$ENDREGION}

{$REGION 'TSymbolResolver'}
class constructor TSymbolResolver.Create;
begin
  { 임계영역은 어떤 EnsureLoaded/Resolve 보다 먼저 존재해야 하므로 클래스 생성자에서 1회 생성.
    Initialize 가 직접 생성하면 FInitialized=True 를 본 동시 호출자가 미초기화 CS 에
    진입하는 경합이 발생할 수 있다. }
  InitializeCriticalSection(FLock);

  { class var 는 0/False 로 시작하므로 명시 — 기본은 dbghelp 사용. }
  FEnabled := True;
end;

class destructor TSymbolResolver.Destroy;
begin
  DeleteCriticalSection(FLock);
end;

class function TSymbolResolver.EnsureLoaded: Boolean;
begin
  if FInitialized then
    Exit(FAvailable);

  Initialize;
  Result := FAvailable;
end;

class procedure TSymbolResolver.Finalize;
begin
  if not FInitialized then
    Exit;

  if FAvailable and Assigned(_SymCleanup) then
    _SymCleanup(GetCurrentProcess);

  { CS 는 클래스 소멸자에서 해제 — 여기서 삭제하면 재초기화 시 미초기화 CS 진입 위험. }
  FInitialized := False;
  FAvailable := False;
end;

class function TSymbolResolver.FormatAddress(AAddr: UInt64): string;
begin
  Result := FormatAddress(AAddr, Resolve(AAddr));
end;

{ 델파이 64비트 패키지의 export 이름(Itanium 꼴 「_ZN6System4Math5RoundE…」)을 「System.Math.Round」로 푼다.
  꼴이 아니면 빈 문자열. 매개변수 부분(E 뒤)은 버린다 — 콜스택에서는 어디인지만 알면 된다. }
function DemangleDelphiExport(const AName: string): string;
begin
  Result := '';
  var P := 1;
  if AName.StartsWith('_') then
  begin
    Inc(P);
  end;

  if Copy(AName, P, 1) <> 'Z' then
  begin
    Exit;
  end;

  Inc(P);
  var LNested := Copy(AName, P, 1) = 'N';
  if LNested then
  begin
    Inc(P);
    // const·volatile 한정자
    while (P <= Length(AName)) and CharInSet(AName[P], ['K', 'V', 'r']) do
    begin
      Inc(P);
    end;
  end;

  while (P <= Length(AName)) and CharInSet(AName[P], ['0'..'9']) do
  begin
    var LLen := 0;
    while (P <= Length(AName)) and CharInSet(AName[P], ['0'..'9']) do
    begin
      LLen := LLen * 10 + Ord(AName[P]) - Ord('0');
      Inc(P);
    end;

    if (LLen <= 0) or (P + LLen - 1 > Length(AName)) then
    begin
      Exit('');
    end;

    if Result <> '' then
    begin
      Result := Result + '.';
    end;

    Result := Result + Copy(AName, P, LLen);
    Inc(P, LLen);
    if not LNested then
    begin
      Break;
    end;
  end;
end;

{ 그 주소가 델파이 패키지(.bpl) 안인가 — 그러면 그 모듈 파일 이름, 아니면 빈 문자열. }
function PackageModuleOf(AAddr: UInt64): string;
var
  LInfo: TMemoryBasicInformation;
  LPath: array[0..MAX_PATH] of Char;
begin
  Result := '';
  // 이미지의 할당 바탕이 곧 모듈 핸들이다(참조 수를 건드리지 않는다).
  if (VirtualQuery(Pointer(AAddr), LInfo, SizeOf(LInfo)) = 0) or (LInfo.AllocationBase = nil) then
  begin
    Exit;
  end;

  if GetModuleFileName(HMODULE(LInfo.AllocationBase), LPath, Length(LPath)) = 0 then
  begin
    Exit;
  end;

  Result := ExtractFileName(LPath);
  if not SameText(ExtractFileExt(Result), '.bpl') then
  begin
    Result := '';
  end;
end;

class function TSymbolResolver.FormatAddress(AAddr: UInt64; const AInfo: TSymbolLocation): string;
begin
  { 주의: 델파이 패키지(.bpl)는 interface 의 루틴을 <b>모두</b> 내보낸다 — export 이름이 곧 그 루틴이다.
    시스템 DLL 의 「가장 가까운 export」 와 달리 믿을 만하므로 '~' 를 달지 않고 「유닛.클래스.메서드」 로
    풀어 모듈 이름을 붙인다. 달아 두면 콜스택 필터가 시스템 프레임으로 보고 지워, .dbg 없는 BPL 에서 난
    예외의 스택이 RTL 한 줄만 남는다. (implementation 루틴은 내보내지 않으므로 앞 export 로 잡히는데,
    그 경우 오프셋이 커서 ResolveAddress 가 먼저 걸러 낸다.) }
  if AInfo.FnOk and AInfo.FnFromExport then
  begin
    var LPackage := PackageModuleOf(AAddr);
    var LName := DemangleDelphiExport(AInfo.FunctionName);
    if (LPackage <> '') and (LName <> '') then
    begin
      Result := Format('%s +$%x <%s>', [LName, AInfo.Offset, LPackage]);
      Exit;
    end;
  end;

  if AInfo.FnOk then
  begin
    if AInfo.Offset > 0 then
      Result := Format('%s +$%x', [AInfo.FunctionName, AInfo.Offset])
    else
      Result := AInfo.FunctionName;

    { 주의: export 에서 추정한 이름은 '~' 를 앞에 붙여 확실한 심볼과 구별한다. PDB 없는 시스템
      DLL 은 dbghelp 가 "가장 가까운 export" 를 돌려주므로 이름이 엉뚱할 수 있다(실측:
      RtlUserThreadStart 자리에 RtlInitializeExceptionChain +$6A). 이름을 버리면 맞는
      것까지 잃으므로 버리지 않고 신뢰도를 표시한다 — 스캔 프레임의 '?' 와 같은 원칙. }
    if AInfo.FnFromExport then
      Result := '~' + Result;

    if AInfo.LineOk then
      Result := Format('%s (%s:%d)', [Result, ExtractFileName(AInfo.FileName), AInfo.Line]);
  end
  else
  if AInfo.Module <> '' then
    Result := Format('%s +$%x', [AInfo.Module, AAddr])
  else
    Result := Format('0x%.16x', [AAddr]);
end;

class procedure TSymbolResolver.Initialize;
begin
  if FInitialized then
    Exit;

  { check-then-act 를 락으로 직렬화 — 두 스레드가 동시에 진입해 _SymInitializeW 를 중복 호출하는
    레이스를 막는다. 락 획득 후 재확인(그 사이 다른 스레드가 초기화를 끝냈을 수 있음). }
  EnterCriticalSection(FLock);
  try
    if FInitialized then
      Exit;

    FAvailable := False;

    { 주의: C1(리뷰) — TCrashReport.UseDbgHelp=False 게이트가 여기서 최종적으로 먹혀야 한다.
      EnsureLoaded/Resolve 를 통한 자가 초기화(첫 주소 해석 시점)까지 포함해 이 클래스로
      들어오는 모든 경로가 결국 Initialize 를 거치므로, "로드 자체를 막는다" 계약을
      지키는 유일한 자리가 여기다. }
    if not FEnabled then
    begin
      FInitialized := True;
      Exit;
    end;

    if not LoadDbgHelp then
    begin
      { dbghelp 로드 실패도 1회 시도로 간주 — 매 호출 재시도 방지를 위해 초기화 완료 표시. }
      FInitialized := True;
      Exit;
    end;

    { 옵션: 대소문자 무시, undecorated name, 지연 로드 + 라인 정보, 근접 매칭, 실패 허용 }
    _SymSetOptions(SYMOPT_CASE_INSENSITIVE or SYMOPT_UNDNAME or
                   SYMOPT_DEFERRED_LOADS or SYMOPT_LOAD_LINES or
                   SYMOPT_OMAP_FIND_NEAREST or SYMOPT_FAIL_CRITICAL_ERRORS);

    { 심볼 검색 경로: EXE 옆 + bin/pdb/. 사내 심볼 서버는 추후 CR-7에서 확장.
      dbghelp가 이 문자열의 PWideChar를 내부 보관하므로 **클래스 필드에 저장**하여
      프로세스 수명 동안 메모리 유지 (로컬 string 이면 함수 리턴 후 dangling). }
    FSearchPath := ExtractFilePath(ParamStr(0)) + ';' +
                   ExtractFilePath(ParamStr(0)) + 'pdb';

    { invade=True → 로드된 모든 모듈(EXE + DLL) PDB 자동 매핑 (GUID 매칭) }
    if _SymInitializeW(GetCurrentProcess, PWideChar(FSearchPath), True) then
      FAvailable := True;

    { 모든 설정이 끝난 뒤 마지막에 초기화 완료를 표시 — 동시 호출자가 미완료 상태를 보지 않게 한다. }
    FInitialized := True;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

class function TSymbolResolver.IsAvailable: Boolean;
begin
  Result := FAvailable;
end;

class function TSymbolResolver.LoadModule(const AImagePath: string): UInt64;
begin
  Result := 0;
  if not EnsureLoaded then
    Exit;

  if not Assigned(_SymLoadModuleExW) then
    Exit;

  EnterCriticalSection(FLock);
  try
    Result := _SymLoadModuleExW(GetCurrentProcess, 0,
      PWideChar(AImagePath), nil, 0, 0, nil, 0);
  finally
    LeaveCriticalSection(FLock);
  end;
end;

class function TSymbolResolver.Resolve(AAddr: UInt64): TSymbolLocation;
var
  LSym: TSymbolInfoW;
  LLine: TImagehlpLineW64;
  LMod: TImagehlpModuleW64;
  LDisp: UInt64;
  LLineDisp: DWORD;
begin
  FillChar(Result, SizeOf(Result), 0);
  if not EnsureLoaded then
    Exit;

  EnterCriticalSection(FLock);
  try
    { 함수명 }
    FillChar(LSym, SizeOf(LSym), 0);
    LSym.SizeOfStruct := SizeOf(LSym) - SizeOf(LSym.Name);  { Windows 계약: Name 필드 제외 }
    LSym.MaxNameLen := Length(LSym.Name) - 1;  { 널 종결자 여유 }

    { 주의: 초기화 뒤에 올라온 모듈(지연 적재 sc_*.dll·플러그인 BPL·액션 DLL)은 dbghelp 가 모른다 — 못 찾으면 모듈 목록을
      한 번 새로 고치고 다시 묻는다. 그러지 않으면 그 프레임이 모듈 이름도 없는 0x… 로 찍혔다. }
    var LFound := _SymFromAddrW(GetCurrentProcess, AAddr, @LDisp, @LSym);
    if not LFound and Assigned(_SymRefreshModuleList) and _SymRefreshModuleList(GetCurrentProcess) then
    begin
      LFound := _SymFromAddrW(GetCurrentProcess, AAddr, @LDisp, @LSym);
    end;

    if LFound then
    begin
      Result.FunctionName := LSym.Name;
      Result.Offset := LDisp;
      Result.FnOk := True;
      { 주의: SYMFLAG_EXPORT = 이 이름은 실제 심볼이 아니라 export 테이블에서 고른 "가장 가까운
        것"이다. PDB 없는 시스템 DLL 이 전부 여기 해당하고, 그 이름은 대개 엉뚱하다. }
      Result.FnFromExport := (LSym.Flags and SYMFLAG_EXPORT) <> 0;
    end;

    { 라인 }
    if Assigned(_SymGetLineFromAddrW64) then
    begin
      FillChar(LLine, SizeOf(LLine), 0);
      LLine.SizeOfStruct := SizeOf(LLine);
      if _SymGetLineFromAddrW64(GetCurrentProcess, AAddr, @LLineDisp, @LLine) then
      begin
        if LLine.FileName <> nil then
          Result.FileName := LLine.FileName;

        Result.Line := LLine.LineNumber;
        Result.LineOk := Result.Line > 0;
      end;
    end;

    { 모듈 }
    if Assigned(_SymGetModuleInfoW64) then
    begin
      FillChar(LMod, SizeOf(LMod), 0);
      LMod.SizeOfStruct := SizeOf(LMod);
      if _SymGetModuleInfoW64(GetCurrentProcess, AAddr, @LMod) then
        Result.Module := LMod.ModuleName;
    end;
  finally
    LeaveCriticalSection(FLock);
  end;
end;
{$ENDREGION}

initialization

finalization
  TSymbolResolver.Finalize;

end.
