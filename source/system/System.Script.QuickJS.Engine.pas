unit System.Script.QuickJS.Engine;

/// <summary>
///   High-level engine that owns a QuickJS runtime and context as one unit
/// </summary>
/// <remarks>
///   Creates <c>TQuickJSRuntime</c>/<c>TQuickJSContext</c> as a pair and decides in one place which features to install
///   (<c>TQuickJSFeature</c>), which folder modules are based on and where console output goes. The destructor also
///   guarantees the release order (cleanup → context → runtime).
///
///   Warning: <c>TQuickJSContext.InstallStandardRuntime</c> is still there. This unit does not replace it; it is another
///   way for when you want to pick features.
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
  ///   One runtime feature to install into a context.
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
    /// <summary>require() and the ES module loader</summary>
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
    ///   Intl: <c>Intl.NumberFormat</c>, <c>Intl.Collator</c>, <c>Intl.getCanonicalLocales</c> and
    ///   <c>Number.prototype.toLocaleString</c>, <c>String.prototype.localeCompare</c>.
    /// </summary>
    jfIntl
  );

  /// <summary>
  ///   Set of features to install.
  /// </summary>
  TQuickJSFeatures = set of TQuickJSFeature;

  /// <summary>
  ///   Event passing console output to the host.
  /// </summary>
  /// <param name="ASender">Engine that produced the output</param>
  /// <param name="ALevel">'log', 'warn', 'error', 'info', 'debug'</param>
  /// <param name="AText">Output string (no line break)</param>
  TQuickJSConsoleEvent = procedure(ASender: TObject; const ALevel, AText: string) of object;

  /// <summary>
  ///   Creation options of <c>TQuickJSEngine</c>.
  /// </summary>
  /// <remarks>
  ///   The usual way is to start from the <c>Web</c>/<c>Full</c> preset and change only what is needed.
  /// </remarks>
  TQuickJSOptions = record
    /// <summary>Set of features to install</summary>
    Features: TQuickJSFeatures;
    /// <summary>Base folder for resolving modules and require. If empty, the process default (QJS_SetScriptDir).</summary>
    ScriptDir: string;
    /// <summary>Runtime memory limit (bytes). 0 means the QuickJS default.</summary>
    MemoryLimit: NativeUInt;
    /// <summary>Maximum stack size (bytes). 0 means the QuickJS default.</summary>
    MaxStackSize: NativeUInt;
    /// <summary>Execution time limit of one script run (ms). 0 means unlimited.</summary>
    ExecutionTimeoutMs: Cardinal;

    /// <summary>
    ///   Browser-like preset: gives no file system, process or external command execution.
    /// </summary>
    /// <returns>Options without <c>fs</c>, <c>child_process</c> and <c>process</c></returns>
    /// <remarks>
    ///   Warning: a starting point for running untrusted scripts. But <c>jfModules</c> is included, so files on disk can
    ///   be read with <c>import</c>/<c>require</c>: remove it too if you need complete isolation.
    /// </remarks>
    class function Web: TQuickJSOptions; static;

    /// <summary>
    ///   Preset with all features on. The same range as <c>QJS_InstallRuntime</c>.
    /// </summary>
    class function Full: TQuickJSOptions; static;
  end;

  /// <summary>
  ///   QuickJS engine owning both runtime and context.
  /// </summary>
  /// <remarks>
  ///   Warning: release order matters: the destructor guarantees <c>QJS_Cleanup</c> → <c>JS_FreeContext</c> →
  ///   <c>JS_FreeRuntime</c>. Out of order, remaining timers touch already freed JSValues.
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
    ///   Sends console output out as an event. Derived classes may override.
    /// </summary>
    procedure DoConsole(const ALevel, AText: string); virtual;
  public
    /// <summary>
    ///   Creates the runtime and context and installs the features chosen by the options.
    /// </summary>
    /// <param name="AOptions">Feature set, base folder, memory/stack/time limits</param>
    /// <exception cref="EQuickJSException">Creating the runtime or context or installing features failed</exception>
    constructor Create(const AOptions: TQuickJSOptions);
    destructor Destroy; override;

    /// <summary>
    ///   Marks a running <c>RunEventLoop</c> to stop. May be called from another thread.
    /// </summary>
    procedure Cancel;

    /// <summary>
    ///   Evaluates as a global script.
    /// </summary>
    /// <param name="AScript">JS code to run</param>
    /// <param name="AFileName">Name used in error messages</param>
    /// <returns>Evaluation result</returns>
    /// <exception cref="EQuickJSException">The script threw an exception</exception>
    function  Eval(const AScript: string; const AFileName: string = '<eval>'): TQuickJSValue;

    /// <summary>
    ///   Reads a file and evaluates it: as a module if it has module syntax, otherwise as a global script.
    /// </summary>
    /// <param name="AFileName">Script file path</param>
    /// <returns>Evaluation result</returns>
    /// <exception cref="EQuickJSException">The file does not exist or the script threw an exception</exception>
    /// <remarks>
    ///   Warning: the base folder for module resolution changes to the folder of that file: relative
    ///   <c>import</c> and <c>import.meta.dirname</c> are right only then.
    /// </remarks>
    function  EvalFile(const AFileName: string): TQuickJSValue;

    /// <summary>
    ///   Evaluates as an ES module (<c>import.meta.main</c> is True).
    /// </summary>
    /// <param name="AScript">JS module code to run</param>
    /// <param name="AFileName">Module name. Given a full path, that folder becomes the base of relative imports.</param>
    /// <returns>Module evaluation result (Promise)</returns>
    /// <exception cref="EQuickJSException">Compilation failed</exception>
    function  EvalModule(const AScript: string; const AFileName: string = '<module>'): TQuickJSValue;

    /// <summary>
    ///   Processes completed fetches and expired timers once (non-blocking).
    /// </summary>
    /// <returns>Number of remaining timers plus fetches in progress</returns>
    function  PollEvents: Integer;

    /// <summary>
    ///   Runs microtasks, timers and fetches until there is nothing more to do.
    /// </summary>
    /// <param name="ATimeoutMs">Time limit (ms). Negative means unlimited.</param>
    /// <param name="AProcessMessages">If True, pumps window messages while waiting (the UI does not freeze).</param>
    /// <returns><c>QJS_LOOP_IDLE</c>, <c>QJS_LOOP_TIMEOUT</c>, <c>QJS_LOOP_CANCELLED</c></returns>
    /// <remarks>
    ///   Warning: <c>AProcessMessages := True</c> invites re-entrancy: while the pump runs the user can press the same
    ///   button again. Guard the entry point.
    /// </remarks>
    function  RunEventLoop(ATimeoutMs: Integer = -1; AProcessMessages: Boolean = False): Integer;

    /// <summary>
    ///   Changes the base folder for modules and require of this context.
    /// </summary>
    /// <param name="ADir">Base folder. An empty string returns to the process default.</param>
    procedure SetScriptDir(const ADir: string);

    /// <summary>Context owned by the engine.</summary>
    property Context: IQuickJSContext read FContext;

    /// <summary>Raw handle of the context.</summary>
    property Handle: PJSContext read GetHandle;

    /// <summary>Options used at creation (read-only copy).</summary>
    property Options: TQuickJSOptions read FOptions;

    /// <summary>Runtime owned by the engine.</summary>
    property Runtime: IQuickJSRuntime read FRuntime;

    /// <summary>Raised when console output arrives.</summary>
    property OnConsole: TQuickJSConsoleEvent read FOnConsole write FOnConsole;
  end;

/// <summary>
///   Turns the feature set into the DLL <c>QJS_FEATURE_*</c> bit mask.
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
