/// <summary>
///   예외 컨텍스트에서 호출 스택의 반환 주소를 모읍니다. 심볼은 전혀 다루지 않습니다 —
///   주소를 유닛:라인으로 바꾸는 일은 <c>System.CrashReport</c> 가 합니다.
/// </summary>
/// <remarks>
///   주의: 이 유닛은 크래시 경로의 가장 안쪽입니다. <b>힙을 쓰지 않고</b>(문자열·동적배열·클래스
///   금지) <b>dbghelp 를 부르지 않으며</b> rtl 과 <c>Winapi.Windows</c> 외에는 아무것도
///   uses 하지 않습니다. 스택 오버플로·힙 손상 직후에 불려도 안전해야 하기 때문입니다.
/// </remarks>
unit System.StackWalk;

interface

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

const
  /// <summary>한 번에 수집하는 최대 프레임 수. 기존 WalkStack 기본값(60)보다 크게 잡는다.</summary>
  SC_MAX_STACK_FRAMES = 64;

  /// <summary>읽을 수 있는 페이지 보호 속성 묶음.</summary>
  SC_PAGE_READABLE = PAGE_READONLY or PAGE_READWRITE or PAGE_WRITECOPY or
    PAGE_EXECUTE_READ or PAGE_EXECUTE_READWRITE or PAGE_EXECUTE_WRITECOPY;

  /// <summary>실행 가능한 페이지 보호 속성 묶음.</summary>
  SC_PAGE_EXECUTABLE = PAGE_EXECUTE or PAGE_EXECUTE_READ or PAGE_EXECUTE_READWRITE or
    PAGE_EXECUTE_WRITECOPY;

type
  /// <summary>
  ///   프레임을 어떻게 얻었는지. 신뢰도가 달라 리포트 표시가 갈린다 —
  ///   <c>foContext</c>=예외 컨텍스트의 PC(가장 확실),
  ///   <c>foChain</c>=정식 언와인드/EBP 체인,
  ///   <c>foScan</c>=근거가 약한 추정 — 생산자가 둘이다: x86 스택 스캔(호출 순서 보장 없음)과
  ///   x64 leaf pop(순서는 보장되나 SCIsCodeAddress 한 겹만 통과한 추정). 소비자는 이 표시를
  ///   "확실하지 않음"으로만 읽어야 하며 두 생산자를 구별할 수 없다.
  /// </summary>
  TFrameOrigin = (
    foContext,
    foChain,
    foScan
  );

  /// <summary>수집 결과. 호출자의 스택에 잡아 넘긴다(힙 할당 없음).</summary>
  TStackWalkFrames = record
    Count: Integer;
    Addrs: array[0..SC_MAX_STACK_FRAMES - 1] of UInt64;
    Origins: array[0..SC_MAX_STACK_FRAMES - 1] of TFrameOrigin;
  end;

/// <summary>
///   예외 컨텍스트에서 반환 주소를 모읍니다. 힙을 쓰지 않고 dbghelp 도 부르지 않습니다.
/// </summary>
/// <param name="AContext">예외 컨텍스트. nil 이면 False.</param>
/// <param name="AFrames">수집 결과.</param>
/// <returns>한 프레임이라도 모았으면 True.</returns>
function SCCollectFrames(AContext: PContext; out AFrames: TStackWalkFrames): Boolean;

/// <summary>
///   그 주소가 실행 가능한 이미지(모듈) 페이지 안인지. 스택에서 주운 값이 코드 주소인지
///   가리는 데 씁니다.
/// </summary>
/// <param name="AAddr">검사할 주소.</param>
/// <returns>실행 가능한 MEM_IMAGE 페이지면 True.</returns>
function SCIsCodeAddress(AAddr: UInt64): Boolean;

/// <summary>크래시 핸들러가 받은 컨텍스트가 실제로 쓸 수 있는 것인지 판정합니다.</summary>
/// <remarks>
///   주의: Win32 RTL 은 UnhandledExceptionFilter 에 SEH 인자 슬롯을 캐스팅해 넘겨 ContextRecord
///   자리에 EstablisherFrame 이 온다(System.pas _ExceptionHandler). 그 가짜의 첫 dword 는
///   스택 주소라 CONTEXT_* 플래그 형태가 아니고 Eip 도 0 으로 읽힌다 — 두 검사로 사실상 전부 걸린다.
/// </remarks>
/// <param name="AContext">판정할 컨텍스트. nil 이면 False.</param>
/// <returns>ContextFlags 가 올바른 CONTEXT_* 형태이고 명령 포인터가 0 이 아니면 True.</returns>
function SCIsUsableContext(AContext: PContext): Boolean;

/// <summary>
///   x64 언와인드 API(<c>RtlLookupFunctionEntry</c>/<c>RtlVirtualUnwind</c>) 를 미리
///   해석해둡니다.
/// </summary>
/// <remarks>
///   주의: 크래시 시점의 최초 호출은 로더 락 데드락 위험이 있으므로 <c>InstallStage0</c> 에서
///   미리 불러야 한다 — <c>CollectThreadStacks</c> 는 다른 스레드들을 <c>SuspendThread</c>
///   한 채로 <c>SCCollectFrames</c> 를 호출하는데, 그 안에서 처음으로
///   <c>GetModuleHandle</c>/<c>GetProcAddress</c> 를 부르면 로더 락을 잡으려 든다. 서스펜드된
///   스레드가 이미 그 락을 쥐고 있으면(LoadPackage/DllMain 도중 다른 스레드가 크래시) 영구
///   블록된다. x86 빌드에서는 아무 일도 하지 않는다(언와인드 API 자체가 없다).
/// </remarks>
procedure SCStackWalkPreload;

/// <summary>
///   현재 스레드의 실행 컨텍스트(레지스터)를 캡처합니다(<c>ntdll.RtlCaptureContext</c>).
/// </summary>
/// <remarks>
///   주의: VEH 는 예외를 던진 콜 체인 위에서 실행된다 — 즉 이 함수가 불리는 시점의 EIP/ESP/EBP 는
///   곧 "raise 로 가는 길목"이다. Delphi raise 에서 <c>ExceptionInfo.ContextRecord</c> 로
///   <c>SCCollectFrames</c> 를 부르면 잘못된 결과가 나오는데(raise 기계가 조작한 컨텍스트라
///   실제 raise 지점과 무관), 이 함수로 얻은 "지금 이 순간"의 컨텍스트는 그 문제가 없다.
///   preload 는 <c>SCStackWalkPreload</c> 가 함께 담당한다(크래시 시점 최초
///   GetModuleHandle/GetProcAddress 호출의 로더 락 위험 회피 — 위 remarks 참조).
/// </remarks>
/// <param name="AContext">캡처 결과를 받을 컨텍스트.</param>
/// <returns>RtlCaptureContext 해석·호출에 성공하면 True.</returns>
function SCCaptureCurrentContext(out AContext: TContext): Boolean;

/// <summary>
///   호출 스택에서 프로그램이나 스레드를 <b>시작하기만 한</b> 바깥쪽 프레임을 뺀 개수입니다
///   (<c>RtlUserThreadStart</c>·<c>BaseThreadInitThunk</c>, 실행 파일의 진입점과 그것이 거치는 RTL 둘).
/// </summary>
/// <remarks>
///   주의: 이름이 아니라 모듈과 진입점 주소로 가린다 — 디버그 정보가 없는 프로그램에서도 같은 것을 빼야 한다.
///   모두 그런 프레임이면(기다리기만 하는 스레드) 원래 개수를 돌려준다.
/// </remarks>
/// <param name="AFrames">반환 주소들. 안쪽(부른 곳에 가까운 쪽)이 먼저다.</param>
/// <param name="ACount">프레임 수.</param>
/// <returns>앞에서부터 남길 개수.</returns>
function SCWithoutStartFrames(AFrames: PCodePointer; ACount: Integer): Integer;

implementation

{ 읽기 전에 그 주소가 커밋된 읽기 가능 페이지인지 확인한다. 손상된 스택에서 임의 주소를
  역참조하지 않기 위함이다.
  주의: 스택 경계를 TEB 의 StackBase/StackLimit 에서 얻지 않는다 — WalkStack 은 전체 스레드 스택
  수집에서 다른 스레드의 컨텍스트로도 불리고, 그때 NtCurrentTeb 은 호출한 스레드의 것이라
  경계가 통째로 어긋난다. VirtualQuery 는 주소 자체를 보고 판정하므로 이 함정이 없다. }
function IsReadablePage(AAddr: UInt64; out ARegionEnd: UInt64): Boolean;
var
  LInfo: TMemoryBasicInformation;
begin
  Result := False;
  ARegionEnd := 0;

  if AAddr = 0 then
  begin
    Exit;
  end;

  if VirtualQuery(Pointer(AAddr), LInfo, SizeOf(LInfo)) <> SizeOf(LInfo) then
  begin
    Exit;
  end;

  if LInfo.State <> MEM_COMMIT then
  begin
    Exit;
  end;

  { PAGE_GUARD/PAGE_NOACCESS 페이지를 건드리면 그 자리에서 또 죽는다. }
  if (LInfo.Protect and (PAGE_GUARD or PAGE_NOACCESS)) <> 0 then
  begin
    Exit;
  end;

  if (LInfo.Protect and SC_PAGE_READABLE) = 0 then
  begin
    Exit;
  end;

  ARegionEnd := UInt64(LInfo.BaseAddress) + LInfo.RegionSize;
  Result := True;
end;

function SCIsUsableContext(AContext: PContext): Boolean;
begin
  Result := False;

  if AContext = nil then
  begin
    Exit;
  end;

{$IFDEF CPUX64}
  if (AContext.ContextFlags and $FFFF0000) <> $00100000 then
  begin
    Exit;
  end;

  if AContext.Rip = 0 then
  begin
    Exit;
  end;
{$ELSE}
  if (AContext.ContextFlags and $FFFF0000) <> $00010000 then
  begin
    Exit;
  end;

  if AContext.Eip = 0 then
  begin
    Exit;
  end;
{$ENDIF}

  Result := True;
end;

function SCIsCodeAddress(AAddr: UInt64): Boolean;
var
  LInfo: TMemoryBasicInformation;
begin
  Result := False;

  if AAddr = 0 then
  begin
    Exit;
  end;

  if VirtualQuery(Pointer(AAddr), LInfo, SizeOf(LInfo)) <> SizeOf(LInfo) then
  begin
    Exit;
  end;

  if (LInfo.State <> MEM_COMMIT) or (LInfo.Type <> MEM_IMAGE) then
  begin
    Exit;
  end;

  Result := (LInfo.Protect and SC_PAGE_EXECUTABLE) <> 0;
end;

{ 스택 슬롯 하나를 안전하게 읽는다. }
function ReadStackWord(AAddr: UInt64; out AValue: UInt64): Boolean;
var
  LEnd: UInt64;
begin
  Result := False;
  AValue := 0;

  if not IsReadablePage(AAddr, LEnd) then
  begin
    Exit;
  end;

  if AAddr + SizeOf(Pointer) > LEnd then
  begin
    Exit;
  end;

{$IFDEF CPUX64}
  AValue := PUInt64(AAddr)^;
{$ELSE}
  AValue := PCardinal(AAddr)^;
{$ENDIF}
  Result := True;
end;

procedure AddFrame(var AFrames: TStackWalkFrames; AAddr: UInt64; AOrigin: TFrameOrigin);
begin
  if AFrames.Count >= SC_MAX_STACK_FRAMES then
  begin
    Exit;
  end;

  AFrames.Addrs[AFrames.Count] := AAddr;
  AFrames.Origins[AFrames.Count] := AOrigin;
  Inc(AFrames.Count);
end;

{ 그 주소가 call 명령 바로 다음인지 본다. 스택에서 주운 값이 우연히 코드 주소인 경우를
  걸러 낸다 — 반환 주소는 반드시 call 다음을 가리킨다.
  x86 call 인코딩: E8 rel32(5) · FF /2 또는 /3(2~7) · 9A ptr16:32(7). }
function LooksLikeCallSite(ARet: UInt64): Boolean;
var
  LEnd: UInt64;
begin
  Result := False;

  if ARet < 8 then
  begin
    Exit;
  end;

  { 앞 7바이트를 읽어야 하므로 그 시작이 읽을 수 있는 페이지여야 한다. }
  if not IsReadablePage(ARet - 8, LEnd) then
  begin
    Exit;
  end;

  if ARet > LEnd then
  begin
    Exit;
  end;

  { 주의: 주소 계산을 헷갈리지 않게 "ARet 에서 N 바이트 앞" 을 그대로 쓴다. }

  { E8 rel32 — 상대 호출(5바이트). 가장 흔하다. }
  if PByte(ARet - 5)^ = $E8 then
  begin
    Exit(True);
  end;

  { 9A ptr16:32 — far call(7바이트). }
  if PByte(ARet - 7)^ = $9A then
  begin
    Exit(True);
  end;

  { FF /2, FF /3 — 간접 호출(2~7바이트). ModRM 의 reg 필드(비트 5..3)가 2 또는 3 이어야 한다. }
  for var LBack := 2 to 7 do
  begin
    if PByte(ARet - LBack)^ = $FF then
    begin
      var LModRm := PByte(ARet - LBack + 1)^;
      var LReg := (LModRm shr 3) and $07;

      if (LReg = 2) or (LReg = 3) then
      begin
        Exit(True);
      end;
    end;
  end;
end;

{ RtlCaptureContext(ntdll) — x86/x64 공용. Delphi raise 폴백(VEHCaptureContext)이 "지금 이
  순간" 컨텍스트를 얻는 데 쓴다. 32/64비트 모두 존재하는 export 라 $IFDEF 분기 밖에 둔다. }
type
  TRtlCaptureContext = procedure(var ContextRecord: TContext); stdcall;

var
  GCaptureContextFn: TRtlCaptureContext = nil;
  GCaptureContextLoaded: Boolean = False;

procedure LoadCaptureContextApi;
begin
  if GCaptureContextLoaded then
  begin
    Exit;
  end;

  GCaptureContextLoaded := True;

  var LNtdll := GetModuleHandle('ntdll.dll');

  if LNtdll = 0 then
  begin
    Exit;
  end;

  @GCaptureContextFn := GetProcAddress(LNtdll, 'RtlCaptureContext');
end;

function SCCaptureCurrentContext(out AContext: TContext): Boolean;
begin
  FillChar(AContext, SizeOf(AContext), 0);
  Result := False;

  LoadCaptureContextApi;

  if not Assigned(GCaptureContextFn) then
  begin
    Exit;
  end;

  { 주의: x64 의 RtlCaptureContext 는 ContextFlags 와 무관하게 항상 전체 컨텍스트를 채운다(문서화된
    동작). x86 구현은 그 보장이 없어, EBP 체인 워킹에 필요한 CONTROL(Eip/Esp/Ebp)과
    INTEGER 를 호출 전에 명시한다 — 어느 쪽이든 해가 되지 않는다. }
  AContext.ContextFlags := CONTEXT_CONTROL or CONTEXT_INTEGER;
  GCaptureContextFn(AContext);

  Result := True;
end;

{$IFDEF CPUX64}

type
  TRtlLookupFunctionEntry = function(ControlPc: UInt64; var ImageBase: UInt64;
    HistoryTable: Pointer): Pointer; stdcall;
  TRtlVirtualUnwind = function(HandlerType: DWORD; ImageBase, ControlPc: UInt64;
    FunctionEntry: Pointer; var ContextRecord: TContext; var HandlerData: Pointer;
    var EstablisherFrame: UInt64; ContextPointers: Pointer): Pointer; stdcall;

var
  GLookupFn: TRtlLookupFunctionEntry = nil;
  GVirtualUnwind: TRtlVirtualUnwind = nil;
  GApiLoaded: Boolean = False;

procedure LoadUnwindApi;
begin
  if GApiLoaded then
  begin
    Exit;
  end;

  GApiLoaded := True;

  var LNtdll := GetModuleHandle('ntdll.dll');

  if LNtdll = 0 then
  begin
    Exit;
  end;

  @GLookupFn := GetProcAddress(LNtdll, 'RtlLookupFunctionEntry');
  @GVirtualUnwind := GetProcAddress(LNtdll, 'RtlVirtualUnwind');
end;

procedure SCStackWalkPreload;
begin
  LoadUnwindApi;
  LoadCaptureContextApi;
end;

function ModuleAt(AAddress: CodePointer): HMODULE;
begin
  Result := 0;
  if not GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS or GET_MODULE_HANDLE_EX_FLAG_UNCHANGED_REFCOUNT,
    PWideChar(AAddress), Result) then
    Result := 0;
end;

{ in the function the program's file names as its entry point }
function IsInEntryPoint(AAddress: CodePointer): Boolean;
begin
  Result := False;
  LoadUnwindApi;
  var Module := GetModuleHandle(nil);
  if not Assigned(GLookupFn) or (ModuleAt(AAddress) <> Module) then
    Exit;
  var ImageBase: UInt64 := 0;
  var FunctionEntry := GLookupFn(UInt64(AAddress) - 1, ImageBase, nil);
  if FunctionEntry = nil then
    Exit;
  { IMAGE_NT_HEADERS64: AddressOfEntryPoint is 16 bytes into the optional header, which follows 24 }
  var NtHeaders := PByte(Module) + PInteger(PByte(Module) + $3C)^;
  Result := PCardinal(FunctionEntry)^ = PCardinal(NtHeaders + 24 + 16)^;
end;

function SCWithoutStartFrames(AFrames: PCodePointer; ACount: Integer): Integer;
const
  { the entry point, Exe_entry and main_wrapper: the way to the program's own begin }
  ProgramStartFrames = 3;
begin
  Result := ACount;
  var Kernel := GetModuleHandle('kernel32.dll');
  var NtDll := GetModuleHandle('ntdll.dll');
  while Result > 0 do
  begin
    var Module := ModuleAt(AFrames[Result - 1]);
    if (Module = 0) or ((Module <> Kernel) and (Module <> NtDll)) then
      Break;
    Dec(Result);
  end;
  if (Result > ProgramStartFrames) and IsInEntryPoint(AFrames[Result - 1]) then
    Dec(Result, ProgramStartFrames);
  if Result = 0 then
    Result := ACount;
end;

function SCCollectFrames(AContext: PContext; out AFrames: TStackWalkFrames): Boolean;
const
  UNW_FLAG_NHANDLER = 0;
var
  LCtx: TContext;
  LImageBase: UInt64;
  LEstFrame: UInt64;
  LHandlerData: Pointer;
  LFuncEntry: Pointer;
  LRet: UInt64;
  LPrevRsp: UInt64;
  LWasLeafPop: Boolean;
begin
  FillChar(AFrames, SizeOf(AFrames), 0);
  Result := False;

  if AContext = nil then
  begin
    Exit;
  end;

  LoadUnwindApi;

  if not Assigned(GLookupFn) or not Assigned(GVirtualUnwind) then
  begin
    Exit;
  end;

  LCtx := AContext^;
  LPrevRsp := 0;
  LWasLeafPop := False;

  for var I := 0 to SC_MAX_STACK_FRAMES - 1 do
  begin
    if LCtx.Rip = 0 then
    begin
      Break;
    end;

    if I = 0 then
    begin
      AddFrame(AFrames, LCtx.Rip, foContext);
    end
    else
    if LWasLeafPop then
    begin
      { 주의: leaf pop 으로 얻은 RIP 는 SCIsCodeAddress 한 겹만 통과한 추정치다 — 정식
        RtlVirtualUnwind 체인 프레임(foChain)과 신뢰도가 다르므로 foScan 으로 표시한다. }
      AddFrame(AFrames, LCtx.Rip, foScan);
    end
    else
    begin
      AddFrame(AFrames, LCtx.Rip, foChain);
    end;

    LWasLeafPop := False;

    LImageBase := 0;
    LFuncEntry := GLookupFn(LCtx.Rip, LImageBase, nil);

    if LFuncEntry = nil then
    begin
      { 주의: unwind 정보가 없는 프레임이다 — 스택 끝이 아니다. 여기서 멈추면 스택이
        잘린다. leaf 규약대로 RSP 에서 반환 주소를 팝하고 계속한다. }
      if not ReadStackWord(LCtx.Rsp, LRet) then
      begin
        Break;
      end;

      if not SCIsCodeAddress(LRet) then
      begin
        Break;
      end;

      LCtx.Rip := LRet;
      Inc(LCtx.Rsp, SizeOf(Pointer));
      LWasLeafPop := True;

      { RSP 단조 증가 가드 — leaf pop 은 항상 +8 이라 여기 걸리지 않는다. }
      if LCtx.Rsp <= LPrevRsp then
      begin
        Break;
      end;

      LPrevRsp := LCtx.Rsp;

      Continue;
    end;

    { 주의: RtlVirtualUnwind 는 RSP 아래위의 저장 슬롯(비휘발 레지스터·반환 주소)을 검사 없이 읽는다 — 손상된 RSP 를
      그대로 넘기면 크래시 처리기 안에서 두 번째 AV 가 나 보고서를 잃는다. 읽을 수 있는 스택 페이지일 때만 넘긴다. }
    var LRspEnd: UInt64;
    if not IsReadablePage(LCtx.Rsp, LRspEnd) or (LCtx.Rsp + SizeOf(Pointer) > LRspEnd) then
    begin
      Break;
    end;

    LEstFrame := 0;
    LHandlerData := nil;
    GVirtualUnwind(UNW_FLAG_NHANDLER, LImageBase, LCtx.Rip, LFuncEntry, LCtx,
      LHandlerData, LEstFrame, nil);

    // 풀어 낸 반환 주소가 실행 페이지가 아니면 unwind 데이터나 스택이 깨진 것이다.
    if (LCtx.Rip <> 0) and not SCIsCodeAddress(LCtx.Rip) then
    begin
      Break;
    end;

    { 주의: RSP 단조 증가 가드: 손상된 unwind 데이터로 RtlVirtualUnwind 가 Rip/Rsp 를 안 바꾸면
      같은 주소가 캡(SC_MAX_STACK_FRAMES)까지 채워져 진짜 프레임이 밀려난다. x64 언와인드에서
      RSP 단조 증가는 불변식이므로, 어기면 스택이 손상됐다고 보고 멈춘다. }
    if LCtx.Rsp <= LPrevRsp then
    begin
      Break;
    end;

    LPrevRsp := LCtx.Rsp;
  end;

  Result := AFrames.Count > 0;
end;

{$ELSE}

procedure SCStackWalkPreload;
begin
  { x86 은 RtlLookupFunctionEntry/RtlVirtualUnwind 를 쓰지 않는다. RtlCaptureContext 는
    x86 Delphi raise 폴백(VEHCaptureContext)에 필요하므로 여기서 예열한다. }
  LoadCaptureContextApi;
end;

const
  { I1: EBP 를 못 믿어 스캔 구간을 스택 영역 끝까지 잡을 때의 고정 상한(슬롯 수). x86 포인터
    4바이트 기준 4096 슬롯 = 16KB — 손상된 스택에서 영역 전체(수백KB~수MB)를 훑지 않는다. }
  SC_X86_SCAN_MAX_SLOTS = 4096;

  { I2: 1단계(스캔)가 채워도 되는 프레임 개수 상한. SC_MAX_STACK_FRAMES 를 스캔이 다 채우면
    2단계(체인)가 한 프레임도 못 들어와, 신뢰도 높은 foChain 프레임이 밀려난다. }
  SC_X86_SCAN_MAX_FRAMES = SC_MAX_STACK_FRAMES div 4;

  { I3: 2단계(체인) 반복 횟수 상한. SCIsCodeAddress 가 계속 실패하면(반환주소가 아닌 값이 계속
    나오면) AFrames.Count 가 늘지 않아 프레임 캡이 못 막는다 — 그 경우를 대비한 별도 상한. }
  SC_X86_CHAIN_MAX_ITERS = 8192;

function SCCollectFrames(AContext: PContext; out AFrames: TStackWalkFrames): Boolean;
var
  LEsp: UInt64;
  LEbp: UInt64;
  LRet: UInt64;
  LNext: UInt64;
  LRegionEnd: UInt64;
begin
  FillChar(AFrames, SizeOf(AFrames), 0);
  Result := False;

  if AContext = nil then
  begin
    Exit;
  end;

  { C1: Eip 가 0 이면(가짜 컨텍스트) 컨텍스트 프레임을 추가하지 않는다 — x64 는 루프 맨 위에서
    Rip=0 이면 아예 Break 해 프레임을 하나도 안 담는데, x86 은 여기서 무조건 담아 0x0 프레임
    하나 + True 를 돌려주는 바람에 CaptureStackTrace 폴백이 막혔다. }
  if AContext^.Eip <> 0 then
  begin
    AddFrame(AFrames, AContext^.Eip, foContext);
  end;

  LEsp := AContext^.Esp;
  LEbp := AContext^.Ebp;

  { 1단계 — ESP 와 첫 EBP 사이를 훑는다.
    주의: 프레임을 만들지 않는 함수에서 죽으면 EBP 는 이미 호출자의 것이라, 직접 호출자가 체인에서
    통째로 빠진다. 그 반환 주소가 바로 이 구간에 있다. 주소가 커지는 순서 = 바깥으로 나가는
    순서라 정렬이 저절로 맞는다.
    주의: 전 스택을 무조건 훑지 않는다 — 그러면 오래된 호출의 잔재가 유령 프레임으로 섞인다.
    체인이 못 메우는 이 구간만 본다. }
  if IsReadablePage(LEsp, LRegionEnd) then
  begin
    var LScanEnd := LEbp;
    var LEbpTrusted := True;

    { EBP 가 못 믿을 값이면(0 이거나 ESP 아래거나 영역 밖) 구간을 스택 영역 끝으로 제한한다. }
    if (LScanEnd <= LEsp) or (LScanEnd > LRegionEnd) then
    begin
      LScanEnd := LRegionEnd;
      LEbpTrusted := False;
    end;

    { I1: EBP 를 못 믿어(LEbpTrusted=False) 구간이 스택 영역 끝(LRegionEnd)까지 잡힌
      경우에만 고정 상한(16KB)으로 추가로 자른다 — EBP 가 정상이면 애초에 ESP~EBP 폭이
      좁아 이 상한이 필요 없다. }
    if not LEbpTrusted then
    begin
      var LCappedEnd := LEsp + UInt64(SC_X86_SCAN_MAX_SLOTS) * SizeOf(Pointer);

      if LScanEnd > LCappedEnd then
      begin
        LScanEnd := LCappedEnd;
      end;
    end;

    { 주의: 아래 역참조는 EBP 신뢰 여부와 무관하게 항상 직접 역참조다(슬롯마다
      ReadStackWord→VirtualQuery 를 다시 부르지 않는다) — LScanEnd 가 신뢰 구간(LEbp)이든
      불신 구간(LRegionEnd 또는 위에서 자른 LCappedEnd)이든, 둘 다 위 IsReadablePage(LEsp,
      LRegionEnd) 한 번으로 이미 LEsp..LRegionEnd 전체가 커밋+읽기가능임을 확인했고
      LScanEnd 는 항상 그 이하이기 때문이다. }
    var LAddr := LEsp;
    while (LAddr + SizeOf(Pointer) <= LScanEnd) and (AFrames.Count < SC_X86_SCAN_MAX_FRAMES) do
    begin
      LRet := PCardinal(LAddr)^;

      if SCIsCodeAddress(LRet) and LooksLikeCallSite(LRet) then
      begin
        AddFrame(AFrames, LRet, foScan);
      end;

      Inc(LAddr, SizeOf(Pointer));
    end;
  end;

  { 2단계 — EBP 체인. [EBP] 가 다음 EBP, [EBP+4] 가 반환 주소다. }
  var LChainIters := 0;

  while (LEbp <> 0) and (AFrames.Count < SC_MAX_STACK_FRAMES) do
  begin
    Inc(LChainIters);

    { I3: SCIsCodeAddress 가 계속 실패하면 AFrames.Count 가 안 늘어 위 캡이 못 막는다 —
      반복 횟수 자체에 상한을 둔다. }
    if LChainIters > SC_X86_CHAIN_MAX_ITERS then
    begin
      Break;
    end;

    if not ReadStackWord(LEbp + SizeOf(Pointer), LRet) then
    begin
      Break;
    end;

    if not ReadStackWord(LEbp, LNext) then
    begin
      Break;
    end;

    if SCIsCodeAddress(LRet) then
    begin
      AddFrame(AFrames, LRet, foChain);
    end;

    { 주의: 체인은 반드시 주소가 커지는 쪽으로만 간다 — 아니면 손상된 것이고, 그대로 두면
      무한 루프가 된다. }
    if LNext <= LEbp then
    begin
      Break;
    end;

    LEbp := LNext;
  end;

  Result := AFrames.Count > 0;
end;

{$ENDIF}

end.
