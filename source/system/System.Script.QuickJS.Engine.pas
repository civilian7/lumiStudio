unit System.Script.QuickJS.Engine;

/// <summary>
///   QuickJS 런타임+컨텍스트를 한 덩어리로 소유하는 고수준 엔진
/// </summary>
/// <remarks>
///   <c>TQuickJSRuntime</c>/<c>TQuickJSContext</c> 를 짝으로 만들고, 어떤 기능을
///   설치할지(<c>TQuickJSFeature</c>)·어디를 모듈 기준 폴더로 볼지·console 출력을
///   어디로 보낼지를 한 자리에서 정합니다. 해제 순서(정리 → 컨텍스트 → 런타임)도
///   소멸자가 보장합니다.
///
///   주의: <c>TQuickJSContext.InstallStandardRuntime</c> 는 그대로 살아 있습니다.
///   이 유닛은 그것을 대체하지 않고, 기능을 고르고 싶을 때 쓰는 다른 길입니다.
/// </remarks>

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.IOUtils,
  Winapi.Windows,
  Winapi.Messages,
  System.Script.QuickJS.Api,
  System.Script.QuickJS.Classes;
{$ENDREGION}

resourcestring
  SQuickJSEngineInstallFailed = 'QJS_InstallRuntimeEx 실패 — 요청한 기능을 설치할 수 없습니다';
  SQuickJSEngineFileNotFound = '스크립트 파일이 없습니다: %s';

type
  /// <summary>
  ///   컨텍스트에 설치할 런타임 기능 하나.
  /// </summary>
  TQuickJSFeature = (
    /// <summary>TextEncoder · TextDecoder · crypto · structuredClone</summary>
    jfWeb,
    /// <summary>setTimeout · setInterval · clearTimeout · clearInterval · sleep</summary>
    jfTimers,
    /// <summary>fetch()</summary>
    jfFetch,
    /// <summary>console.*</summary>
    jfConsole,
    /// <summary>require() 와 ES 모듈 로더</summary>
    jfModules,
    /// <summary>path · os</summary>
    jfNodeCompat,
    /// <summary>fs</summary>
    jfFileSystem,
    /// <summary>process</summary>
    jfProcess,
    /// <summary>child_process</summary>
    jfChildProcess,
    /// <summary>
    ///   Intl — <c>Intl.NumberFormat</c> · <c>Intl.Collator</c> ·
    ///   <c>Intl.getCanonicalLocales</c> 와 <c>Number.prototype.toLocaleString</c> ·
    ///   <c>String.prototype.localeCompare</c>.
    /// </summary>
    jfIntl
  );

  /// <summary>
  ///   설치할 기능들의 집합.
  /// </summary>
  TQuickJSFeatures = set of TQuickJSFeature;

  /// <summary>
  ///   console 출력을 호스트로 넘기는 이벤트.
  /// </summary>
  /// <param name="ASender">출력을 낸 엔진</param>
  /// <param name="ALevel">'log' · 'warn' · 'error' · 'info' · 'debug'</param>
  /// <param name="AText">출력 문자열(줄바꿈 없음)</param>
  TQuickJSConsoleEvent = procedure(ASender: TObject; const ALevel, AText: string) of object;

  /// <summary>
  ///   <c>TQuickJSEngine</c> 생성 옵션.
  /// </summary>
  /// <remarks>
  ///   <c>Web</c>/<c>Full</c> 프리셋으로 시작해 필요한 항목만 고쳐 쓰는 것이 보통입니다.
  /// </remarks>
  TQuickJSOptions = record
    /// <summary>설치할 기능 집합</summary>
    Features: TQuickJSFeatures;
    /// <summary>모듈·require 해석의 기준 폴더. 비우면 프로세스 기본값(QJS_SetScriptDir).</summary>
    ScriptDir: string;
    /// <summary>런타임 메모리 상한(바이트). 0이면 QuickJS 기본값.</summary>
    MemoryLimit: NativeUInt;
    /// <summary>최대 스택 크기(바이트). 0이면 QuickJS 기본값.</summary>
    MaxStackSize: NativeUInt;
    /// <summary>스크립트 한 번의 실행 제한 시간(ms). 0이면 무제한.</summary>
    ExecutionTimeoutMs: Cardinal;

    /// <summary>
    ///   브라우저에 가까운 프리셋 — 파일 시스템·프로세스·외부 명령 실행을 주지 않습니다.
    /// </summary>
    /// <returns><c>fs</c> · <c>child_process</c> · <c>process</c> 가 빠진 옵션</returns>
    /// <remarks>
    ///   주의: 믿을 수 없는 스크립트를 돌릴 때의 출발점입니다. 다만 <c>jfModules</c> 는
    ///   들어 있어 <c>import</c>/<c>require</c> 로 디스크의 파일을 읽을 수 있습니다 —
    ///   완전한 격리가 필요하면 그것까지 빼십시오.
    /// </remarks>
    class function Web: TQuickJSOptions; static;

    /// <summary>
    ///   모든 기능을 켠 프리셋. <c>QJS_InstallRuntime</c> 과 같은 범위입니다.
    /// </summary>
    class function Full: TQuickJSOptions; static;
  end;

  /// <summary>
  ///   런타임과 컨텍스트를 함께 소유하는 QuickJS 엔진.
  /// </summary>
  /// <remarks>
  ///   주의: 해제 순서가 중요합니다 — 소멸자가 <c>QJS_Cleanup</c> → <c>JS_FreeContext</c> →
  ///   <c>JS_FreeRuntime</c> 순으로 보장합니다. 순서가 어긋나면 남아 있는 타이머가
  ///   이미 해제된 JSValue 를 건드립니다.
  /// </remarks>
  TQuickJSEngine = class
  private
    FCancelFlag: Integer;
    FContext: IQuickJSContext;
    FOptions: TQuickJSOptions;
    FRuntime: IQuickJSRuntime;

    FOnConsole: TQuickJSConsoleEvent;
    function  GetHandle: PJSContext;
  protected
    /// <summary>
    ///   console 출력을 이벤트로 흘립니다. 파생 클래스가 재정의할 수 있습니다.
    /// </summary>
    procedure DoConsole(const ALevel, AText: string); virtual;
  public
    /// <summary>
    ///   런타임과 컨텍스트를 만들고 옵션이 고른 기능을 설치합니다.
    /// </summary>
    /// <param name="AOptions">기능 집합·기준 폴더·메모리/스택/시간 상한</param>
    /// <exception cref="EQuickJSException">런타임·컨텍스트 생성 또는 기능 설치에 실패한 경우</exception>
    constructor Create(const AOptions: TQuickJSOptions);
    destructor Destroy; override;

    /// <summary>
    ///   진행 중인 <c>RunEventLoop</c> 를 멈추라고 표시합니다. 다른 스레드에서 불러도 됩니다.
    /// </summary>
    procedure Cancel;

    /// <summary>
    ///   전역 스크립트로 평가합니다.
    /// </summary>
    /// <param name="AScript">실행할 JS 코드</param>
    /// <param name="AFileName">오류 메시지에 쓰일 이름</param>
    /// <returns>평가 결과</returns>
    /// <exception cref="EQuickJSException">스크립트가 예외를 던진 경우</exception>
    function  Eval(const AScript: string; const AFileName: string = '<eval>'): TQuickJSValue;

    /// <summary>
    ///   파일을 읽어 평가합니다. 모듈 구문이 있으면 모듈로, 없으면 전역 스크립트로 돕니다.
    /// </summary>
    /// <param name="AFileName">스크립트 파일 경로</param>
    /// <returns>평가 결과</returns>
    /// <exception cref="EQuickJSException">파일이 없거나 스크립트가 예외를 던진 경우</exception>
    /// <remarks>
    ///   주의: 모듈 해석의 기준 폴더가 <b>그 파일이 있는 폴더</b>로 바뀝니다 — 상대 <c>import</c>
    ///   와 <c>import.meta.dirname</c> 이 그래야 맞습니다.
    /// </remarks>
    function  EvalFile(const AFileName: string): TQuickJSValue;

    /// <summary>
    ///   ES 모듈로 평가합니다(<c>import.meta.main</c> 은 True).
    /// </summary>
    /// <param name="AScript">실행할 JS 모듈 코드</param>
    /// <param name="AFileName">모듈 이름. 전체 경로를 주면 그 폴더가 상대 import 의 기준이 됩니다.</param>
    /// <returns>모듈 평가 결과(Promise)</returns>
    /// <exception cref="EQuickJSException">컴파일에 실패한 경우</exception>
    function  EvalModule(const AScript: string; const AFileName: string = '<module>'): TQuickJSValue;

    /// <summary>
    ///   완료된 fetch 와 기한이 지난 타이머를 한 번 처리합니다(비차단).
    /// </summary>
    /// <returns>남아 있는 타이머 + 진행 중 fetch 수</returns>
    function  PollEvents: Integer;

    /// <summary>
    ///   마이크로태스크·타이머·fetch 를 더 할 일이 없을 때까지 돌립니다.
    /// </summary>
    /// <param name="ATimeoutMs">제한 시간(ms). 음수면 무제한.</param>
    /// <param name="AProcessMessages">True 면 대기 중에 윈도 메시지를 펌프합니다(UI 가 멈추지 않습니다).</param>
    /// <returns><c>QJS_LOOP_IDLE</c> · <c>QJS_LOOP_TIMEOUT</c> · <c>QJS_LOOP_CANCELLED</c></returns>
    /// <remarks>
    ///   주의: <c>AProcessMessages := True</c> 는 재진입을 부릅니다 — 펌프가 도는 동안
    ///   사용자가 같은 버튼을 다시 누를 수 있습니다. 진입점을 막아 두십시오.
    /// </remarks>
    function  RunEventLoop(ATimeoutMs: Integer = -1; AProcessMessages: Boolean = False): Integer;

    /// <summary>
    ///   이 컨텍스트의 모듈·require 기준 폴더를 바꿉니다.
    /// </summary>
    /// <param name="ADir">기준 폴더. 빈 문자열이면 프로세스 기본값으로 되돌립니다.</param>
    procedure SetScriptDir(const ADir: string);

    /// <summary>엔진이 소유한 컨텍스트.</summary>
    property Context: IQuickJSContext read FContext;

    /// <summary>컨텍스트의 원시 핸들.</summary>
    property Handle: PJSContext read GetHandle;

    /// <summary>생성에 쓰인 옵션(읽기 전용 사본).</summary>
    property Options: TQuickJSOptions read FOptions;

    /// <summary>엔진이 소유한 런타임.</summary>
    property Runtime: IQuickJSRuntime read FRuntime;

    /// <summary>console 출력이 도착할 때 발생합니다.</summary>
    property OnConsole: TQuickJSConsoleEvent read FOnConsole write FOnConsole;
  end;

/// <summary>
///   기능 집합을 DLL 의 <c>QJS_FEATURE_*</c> 비트마스크로 바꿉니다.
/// </summary>
function QuickJSFeatureMask(const AFeatures: TQuickJSFeatures): UInt32;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

const
  // TQuickJSFeature 멤버 순서와 1:1 로 맞물린다 — 멤버를 끼워 넣으면 여기도 함께 고친다.
  FEATURE_BITS: array[TQuickJSFeature] of UInt32 = (
    QJS_FEATURE_WEB,
    QJS_FEATURE_TIMERS,
    QJS_FEATURE_FETCH,
    QJS_FEATURE_CONSOLE,
    QJS_FEATURE_MODULES,
    QJS_FEATURE_NODE_COMPAT,
    QJS_FEATURE_FS,
    QJS_FEATURE_PROCESS,
    QJS_FEATURE_CHILD_PROCESS,
    QJS_FEATURE_INTL
  );

function QuickJSFeatureMask(const AFeatures: TQuickJSFeatures): UInt32;
begin
  Result := 0;
  for var LFeature := Low(TQuickJSFeature) to High(TQuickJSFeature) do
  begin
    if LFeature in AFeatures then
      Result := Result or FEATURE_BITS[LFeature];
  end;
end;

// DLL 이 부르는 stdcall 트램펄린. AUserData 는 엔진 인스턴스다.
procedure EngineConsoleCallback(ALevel: PWideChar; AText: PWideChar; AUserData: Pointer); stdcall;
begin
  if AUserData = nil then
    Exit;

  var LLevel := '';
  if ALevel <> nil then
    LLevel := string(ALevel);

  var LText := '';
  if AText <> nil then
    LText := string(AText);

  TQuickJSEngine(AUserData).DoConsole(LLevel, LText);
end;

// 대기 중 윈도 메시지 펌프. VCL 에 기대지 않는다 — FBScript 는 VCL 을 요구하지 않는다.
procedure EnginePumpCallback(AUserData: Pointer); stdcall;
var
  LMsg: TMsg;
begin
  while PeekMessage(LMsg, 0, 0, 0, PM_REMOVE) do
  begin
    if LMsg.message = WM_QUIT then
    begin
      // 주의: WM_QUIT 을 삼키면 앱이 종료되지 않는다 — 다시 큐에 넣고 물러난다.
      // 주의: 물러나기만 하면 이벤트 루프가 다음 펌프에서 같은 WM_QUIT 을 또 꺼냈다 넣으며
      //   끝없이 돈다(타이머가 남은 스크립트는 앱이 종료되지 않는다). 루프도 함께 멈춘다.
      PostQuitMessage(Integer(LMsg.wParam));
      if AUserData <> nil then
        AtomicExchange(TQuickJSEngine(AUserData).FCancelFlag, 1);
      Break;
    end;

    TranslateMessage(LMsg);
    DispatchMessage(LMsg);
  end;
end;

{$REGION 'TQuickJSOptions'}

class function TQuickJSOptions.Full: TQuickJSOptions;
begin
  Result := Default(TQuickJSOptions);
  Result.Features := [Low(TQuickJSFeature)..High(TQuickJSFeature)];
end;

class function TQuickJSOptions.Web: TQuickJSOptions;
begin
  Result := Default(TQuickJSOptions);
  // 주의: jfIntl 은 브라우저 프리셋에 들어간다 — 브라우저에 Intl 이 있고, 라이브러리들이
  //   `typeof Intl` 로 갈래를 탄다. 파일·프로세스 권한과 무관한 기능이다.
  Result.Features := [jfWeb, jfTimers, jfFetch, jfConsole, jfModules, jfNodeCompat, jfIntl];
end;

{$ENDREGION}

{$REGION 'TQuickJSEngine'}

constructor TQuickJSEngine.Create(const AOptions: TQuickJSOptions);
var
  LDir: string;
  LNative: TQJSOptions;
begin
  inherited Create;

  FOptions := AOptions;
  FRuntime := TQuickJSRuntime.Create;

  if FOptions.MemoryLimit > 0 then
    FRuntime.SetMemoryLimit(FOptions.MemoryLimit);

  if FOptions.MaxStackSize > 0 then
    FRuntime.SetMaxStackSize(FOptions.MaxStackSize);

  if FOptions.ExecutionTimeoutMs > 0 then
    FRuntime.SetExecutionTimeout(FOptions.ExecutionTimeoutMs);

  FContext := TQuickJSContext.Create(FRuntime);

  LDir := FOptions.ScriptDir;
  LNative := Default(TQJSOptions);
  LNative.Size := SizeOf(TQJSOptions);
  LNative.Features := QuickJSFeatureMask(FOptions.Features);
  if LDir <> '' then
    LNative.ScriptDir := PWideChar(LDir);
  LNative.ConsoleCallback := EngineConsoleCallback;
  LNative.UserData := Self;

  if System.Script.QuickJS.Api.QJS_InstallRuntimeEx(FContext.Handle, @LNative) <> 0 then
    raise EQuickJSException.Create(SRes(@SQuickJSEngineInstallFailed));
end;

destructor TQuickJSEngine.Destroy;
begin
  if FContext <> nil then
  begin
    // 주의: 먼저 콜백을 끊는다 — 정리 도중 도착하는 출력이 이미 해제 중인 Self 를 붙잡지 않게.
    System.Script.QuickJS.Api.QJS_SetContextConsoleCallback(FContext.Handle, nil, nil);
    System.Script.QuickJS.Api.QJS_Cleanup(FContext.Handle);
  end;

  FContext := nil;   // JS_FreeContext
  FRuntime := nil;   // JS_FreeRuntime — 반드시 컨텍스트 뒤다

  inherited;
end;

procedure TQuickJSEngine.Cancel;
begin
  FCancelFlag := 1;
end;

procedure TQuickJSEngine.DoConsole(const ALevel, AText: string);
begin
  if Assigned(FOnConsole) then
    FOnConsole(Self, ALevel, AText);
end;

function TQuickJSEngine.Eval(const AScript, AFileName: string): TQuickJSValue;
begin
  Result := FContext.Eval(AScript, AFileName);
end;

function TQuickJSEngine.EvalFile(const AFileName: string): TQuickJSValue;
begin
  if not TFile.Exists(AFileName) then
    raise EQuickJSException.Create(SRes(@SQuickJSEngineFileNotFound, [AFileName]));

  var LFull := TPath.GetFullPath(AFileName);
  var LSource := TFile.ReadAllText(LFull, TEncoding.UTF8);

  // 기준 폴더는 그 파일이 있는 폴더다 — 상대 import 와 __dirname 이 여기에 걸린다.
  SetScriptDir(TPath.GetDirectoryName(LFull));

  var LUtf8 := UTF8String(LSource);
  var LIsModule := System.Script.QuickJS.Api.QJS_DetectModuleSyntax(PAnsiChar(LUtf8), NativeUInt(Length(LUtf8))) <> 0;

  // .mjs 는 구문이 없어도 모듈로 본다(확장자가 곧 선언이다).
  if not LIsModule then
    LIsModule := SameText(TPath.GetExtension(LFull), '.mjs');

  if LIsModule then
  begin
    Result := FContext.EvalModule(LSource, LFull, True);
  end
  else
  begin
    Result := FContext.Eval(LSource, LFull);
  end;
end;

function TQuickJSEngine.EvalModule(const AScript, AFileName: string): TQuickJSValue;
begin
  Result := FContext.EvalModule(AScript, AFileName, True);
end;

function TQuickJSEngine.GetHandle: PJSContext;
begin
  if FContext = nil then
  begin
    Result := nil;
  end
  else
  begin
    Result := FContext.Handle;
  end;
end;

function TQuickJSEngine.PollEvents: Integer;
begin
  Result := System.Script.QuickJS.Api.QJS_PollEvents(Handle);
end;

function TQuickJSEngine.RunEventLoop(ATimeoutMs: Integer; AProcessMessages: Boolean): Integer;
begin
  FCancelFlag := 0;
  FRuntime.ResetDeadline;

  if AProcessMessages then
  begin
    Result := System.Script.QuickJS.Api.QJS_RunEventLoopEx(Handle, ATimeoutMs, EnginePumpCallback, Self, @FCancelFlag);
  end
  else
  begin
    Result := System.Script.QuickJS.Api.QJS_RunEventLoopEx(Handle, ATimeoutMs, nil, nil, @FCancelFlag);
  end;
end;

procedure TQuickJSEngine.SetScriptDir(const ADir: string);
begin
  FOptions.ScriptDir := ADir;
  if ADir = '' then
  begin
    System.Script.QuickJS.Api.QJS_SetContextScriptDir(Handle, nil);
  end
  else
  begin
    System.Script.QuickJS.Api.QJS_SetContextScriptDir(Handle, PWideChar(ADir));
  end;
end;

{$ENDREGION}

end.
