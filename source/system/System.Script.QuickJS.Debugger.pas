/// <summary>
///   QuickJS source level debugger: breakpoints, stepping, local variables at the stop point.
/// </summary>
/// <remarks>
///   <para>It works by source instrumentation. The native side returns source with <c>__dbg(line);</c> inserted
///   before each line (<see cref="Instrument"/>), and that <c>__dbg</c> checks breakpoints and step mode and calls this
///   unit's callback when needed.</para>
///
///   <para>Warning: the stop lasts while the callback does not return. The callback is called synchronously
///   on the JS thread, so unless it pumps messages inside, the UI freezes. The moment it returns, the script resumes:
///   that is, "continue/step" is expressed by setting the mode inside the callback and returning
///   (<see cref="Resume"/>, <see cref="StepInto"/> …).</para>
///
///   <para>Warning: <see cref="StepOver"/> and <see cref="StepOut"/> must be called while stopped: the native
///   side takes the call stack depth at the time of the call as the reference. Called outside a stop, a wrong depth
///   becomes the reference.</para>
///
///   <para>Warning: the state is global to the DLL (breakpoint table, step mode, current file name). Two
///   debuggers cannot run at once in one process: <see cref="Attach"/> raises an exception if an instance is already
///   attached.</para>
/// </remarks>
unit System.Script.QuickJS.Debugger;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Script.QuickJS.Api,
  System.Script.QuickJS.Classes;
{$ENDREGION}

type
  /// <summary>Debugger run mode.</summary>
  TQJSStepMode = (
    /// <summary>Run until a breakpoint.</summary>
    qsmRun,
    /// <summary>To the next line: does not go into called functions.</summary>
    qsmStepOver,
    /// <summary>To the next line: goes into called functions.</summary>
    qsmStepInto,
    /// <summary>Until leaving the current function.</summary>
    qsmStepOut
  );

  /// <summary>When source that the debugger cannot attach to is met.</summary>
  EQJSDebugError = class(Exception);

  TQJSDebugger = class;

  /// <summary>Raised when the script stops.</summary>
  /// <param name="ASender">The stopped debugger.</param>
  /// <param name="ALine">Line number where it stopped (1-based).</param>
  /// <param name="AFileName">File name given at instrumentation.</param>
  /// <remarks>
  ///   Warning: the script resumes when this handler returns. Wait here until the user picks the next action, and
  ///   pump messages while waiting so the UI stays alive. Choose the next action inside the handler with
  ///   <c>Resume</c>/<c>StepXxx</c>/<c>Abort</c>.
  /// </remarks>
  TQJSPauseEvent = procedure(ASender: TQJSDebugger; ALine: Integer;
    const AFileName: string) of object;

  /// <summary>Source level debugger attached to a QuickJS context.</summary>
  TQJSDebugger = class
  strict private
    class var FAttached: TQJSDebugger;
  private
    FAbortRequested: Boolean;
    FContext: IQuickJSContext;
    FCurrentFile: string;
    FCurrentLine: Integer;
    FPaused: Boolean;

    FOnPause: TQJSPauseEvent;
    function DoBreak(ALine: Integer; const AFileName: string): Integer;
  public
    /// <summary>Creates a debugger and installs <c>__dbg</c> into the context.</summary>
    /// <param name="AContext">Context to debug. A reference is held while alive.</param>
    /// <exception cref="EQJSDebugError">Another debugger is already attached.</exception>
    constructor Create(const AContext: IQuickJSContext);
    destructor Destroy; override;

    /// <summary>Checks whether instrumentation can be added to the source.</summary>
    /// <param name="ASource">Script text to check.</param>
    /// <param name="AReason">Human-readable reason when it cannot be added.</param>
    /// <returns>True if instrumenting is safe.</returns>
    /// <remarks>
    ///   Warning: it is currently always True: what is kept is the place. If syntax the instrumenter does not
    ///   recognize shows up again, block it here (callers already pass through this gate).
    ///
    ///   <c>/* */</c> block comments pass too: the native instrumenter tracks <c>in_block_comment</c> and does not
    ///   insert <c>__dbg(n);</c> inside comments. <c>QuickJSDebugSmoke</c> checks this with a block comment script.
    /// </remarks>
    class function CanInstrument(const ASource: string; out AReason: string): Boolean; static;

    /// <summary>Adds line-level instrumentation to the source and returns it.</summary>
    /// <param name="ASource">Original script.</param>
    /// <param name="AFileName">Name carried in stop notifications.</param>
    /// <returns>Instrumented source. Line numbers are the same as the original.</returns>
    /// <exception cref="EQJSDebugError">The source cannot be instrumented.</exception>
    function Instrument(const ASource, AFileName: string): string;

    /// <summary>Turns a breakpoint on or off.</summary>
    /// <param name="ALine">Line number (1-based).</param>
    /// <param name="AEnabled">True sets, False clears.</param>
    /// <remarks>Warning: the native table holds at most 256 and does not distinguish files (only line numbers
    /// are seen).</remarks>
    procedure SetBreakpoint(ALine: Integer; AEnabled: Boolean);

    /// <summary>Removes all breakpoints.</summary>
    procedure ClearBreakpoints;

    /// <summary>Call while stopped: keeps running until a breakpoint.</summary>
    procedure Resume;

    /// <summary>Call while stopped: runs to the next line (without going into functions).</summary>
    procedure StepOver;

    /// <summary>Call while stopped: runs to the next line (going into functions).</summary>
    procedure StepInto;

    /// <summary>Call while stopped: runs until leaving the current function.</summary>
    procedure StepOut;

    /// <summary>Call while stopped: aborts script execution with an exception.</summary>
    procedure AbortScript;

    /// <summary>Returns the arguments and local variables of the function at the stop point as JSON.</summary>
    /// <returns>JSON object string. The global scope if there is no script frame.</returns>
    /// <remarks>Warning: meaningful only while stopped (inside <see cref="OnPause"/>).</remarks>
    function Locals: string;

    /// <summary>Evaluates an expression in the scope of the stop point.</summary>
    /// <param name="AExpr">Expression to evaluate.</param>
    /// <param name="AText">Result text or error message.</param>
    /// <returns>True if evaluation succeeded.</returns>
    /// <remarks>
    ///   Warning: meaningful only while stopped. Returns False if not stopped.
    ///
    ///   Warning: it is evaluated in the scope of the stopped frame, not the global scope (<c>QJS_DebugEval</c>).
    ///   Evaluated globally, the local variables the user is looking at would show as <c>not defined</c>.
    ///
    ///   Warning: the expression is executed: an expression with side effects (<c>i++</c>, function calls)
    ///   actually changes the state of the script being debugged.
    /// </remarks>
    function Eval(const AExpr: string; out AText: string): Boolean;

    /// <summary>Whether the script is stopped now.</summary>
    property Paused: Boolean read FPaused;

    /// <summary>Line number where stopped (1-based). 0 if not stopped.</summary>
    property CurrentLine: Integer read FCurrentLine;

    /// <summary>File name where stopped.</summary>
    property CurrentFile: string read FCurrentFile;

    /// <summary>Raised when the script stops.</summary>
    property OnPause: TQJSPauseEvent read FOnPause write FOnPause;
  end;

implementation

{$REGION 'uses'}
uses
  System.AnsiStrings,
  System.Json,
  System.JsonHelpers,
  System.Lang;
{$ENDREGION}

resourcestring
  SDebuggerAlreadyAttached = 'QuickJS 디버거가 이미 다른 컨텍스트에 붙어 있습니다 — 상태가 DLL 전역이라 동시에 둘을 쓸 수 없습니다.';
  SDebuggerNoContext = '디버거에 컨텍스트가 없습니다.';

{ 네이티브가 부르는 브레이크 콜백. AUserData 로 인스턴스를 되받는다.
  주의: stdcall 전역 함수여야 한다 — 메서드 포인터는 ABI 가 다르다. }
function DebugBreakThunk(ALine: Integer; AFileName: PAnsiChar; AUserData: Pointer): Integer; stdcall;
begin
  Result := 0;
  if AUserData = nil then
  begin
    Exit;
  end;

  Result := TQJSDebugger(AUserData).DoBreak(ALine, string(System.AnsiStrings.StrPas(AFileName)));
end;

{ TQJSDebugger }

constructor TQJSDebugger.Create(const AContext: IQuickJSContext);
begin
  inherited Create;

  if FAttached <> nil then
  begin
    raise EQJSDebugError.Create(SRes(@SDebuggerAlreadyAttached));
  end;

  if AContext = nil then
  begin
    raise EQJSDebugError.Create(SRes(@SDebuggerNoContext));
  end;

  FContext := AContext;
  QJS_DebugInstall(FContext.GetHandle);
  QJS_DebugSetCallback(DebugBreakThunk, Self);
  QJS_DebugClearBreakpoints;
  QJS_DebugSetStepMode(Ord(qsmRun));
  FAttached := Self;
end;

destructor TQJSDebugger.Destroy;
begin
  if FAttached = Self then
  begin
    { 주의: 콜백을 먼저 끊는다 — 남겨 두면 해제된 인스턴스로 되돌아온다. }
    QJS_DebugSetCallback(nil, nil);
    QJS_DebugClearBreakpoints;
    QJS_DebugSetStepMode(Ord(qsmRun));
    FAttached := nil;
  end;

  FContext := nil;
  inherited Destroy;
end;

procedure TQJSDebugger.AbortScript;
begin
  FAbortRequested := True;
end;

class function TQJSDebugger.CanInstrument(const ASource: string; out AReason: string): Boolean;
begin
  AReason := '';
  Result := True;
end;

procedure TQJSDebugger.ClearBreakpoints;
begin
  QJS_DebugClearBreakpoints;
end;

function TQJSDebugger.DoBreak(ALine: Integer; const AFileName: string): Integer;
begin
  FAbortRequested := False;
  FCurrentLine := ALine;
  FCurrentFile := AFileName;
  FPaused := True;
  try
    { 주의: 핸들러가 리턴하면 스크립트가 재개된다. 다음 동작(Resume/StepXxx)은 핸들러가
      네이티브 스텝 모드로 남겨 두고, 여기서는 중단 여부만 돌려준다. }
    if Assigned(FOnPause) then
    begin
      FOnPause(Self, ALine, AFileName);
    end;
  finally
    FPaused := False;
    FCurrentLine := 0;
  end;

  if FAbortRequested then
  begin
    Result := 1;
  end
  else
  begin
    Result := 0;
  end;
end;

function TQJSDebugger.Instrument(const ASource, AFileName: string): string;
begin
  var LReason := '';
  if not CanInstrument(ASource, LReason) then
  begin
    raise EQJSDebugError.Create(LReason);
  end;

  var LSrc := UTF8Encode(ASource);
  var LFile := UTF8Encode(AFileName);
  var LOut := QJS_DebugInstrument(PAnsiChar(LSrc), PAnsiChar(LFile));
  if LOut = nil then
  begin
    Exit(ASource);
  end;

  try
    Result := UTF8ToString(RawByteString(LOut));
  finally
    QJS_DebugFreeString(LOut);
  end;
end;

function TQJSDebugger.Eval(const AExpr: string; out AText: string): Boolean;
begin
  Result := False;
  AText := '';

  if (FContext = nil) or not FPaused then
  begin
    AText := '멈춰 있을 때만 평가할 수 있습니다.';

    Exit;
  end;

  var LOut := QJS_DebugEval(FContext.GetHandle, PAnsiChar(UTF8Encode(AExpr)));
  if LOut = nil then
  begin
    AText := '평가에 실패했습니다.';

    Exit;
  end;

  var LJson: string;
  try
    LJson := UTF8ToString(RawByteString(LOut));
  finally
    QJS_DebugFreeString(LOut);
  end;

  // 네이티브는 ok(불리언) 과 text(문자열) 두 키를 가진 JSON 객체를 준다.
  // 주의: 중괄호 주석에 그 JSON 을 그대로 적지 말 것 — 안의 닫는 중괄호가 주석을 먼저 끝낸다.
  var LValue := TJsonHelper.TryParseObj(LJson);
  if LValue = nil then
  begin
    LValue.Free;
    AText := LJson;

    Exit;
  end;

  try
    Result := LValue.Bool('ok');
    AText := LValue.Str('text');
  finally
    LValue.Free;
  end;
end;

function TQJSDebugger.Locals: string;
begin
  Result := '{}';
  if FContext = nil then
  begin
    Exit;
  end;

  var LOut := QJS_DebugGetLocals(FContext.GetHandle);
  if LOut = nil then
  begin
    Exit;
  end;

  try
    Result := UTF8ToString(RawByteString(LOut));
  finally
    QJS_DebugFreeString(LOut);
  end;
end;

procedure TQJSDebugger.Resume;
begin
  QJS_DebugSetStepMode(Ord(qsmRun));
end;

procedure TQJSDebugger.SetBreakpoint(ALine: Integer; AEnabled: Boolean);
begin
  if AEnabled then
  begin
    QJS_DebugSetBreakpoint(ALine, 1);
  end
  else
  begin
    QJS_DebugSetBreakpoint(ALine, 0);
  end;
end;

procedure TQJSDebugger.StepInto;
begin
  QJS_DebugSetStepMode(Ord(qsmStepInto));
end;

procedure TQJSDebugger.StepOut;
begin
  QJS_DebugSetStepMode(Ord(qsmStepOut));
end;

procedure TQJSDebugger.StepOver;
begin
  QJS_DebugSetStepMode(Ord(qsmStepOver));
end;

end.
