unit System.Script.QuickJS.Console;

/// <summary>
///   Installs a Node.js compatible console object into a JS context
/// </summary>
/// <remarks>
///   Supports log, info, warn, error, debug, assert, clear, dir, dirxml, trace, group, groupCollapsed, groupEnd, table,
///   time, timeEnd, timeLog, count, countReset.
///   warn and error output to stderr.
///
///   Warning: this implementation is an "output sink": formatting is done by the JS layer. After installing, call
///   <c>System.Script.QuickJS.Polyfills.InstallConsoleFormatting</c> to lay a util.inspect based formatting layer over
///   this console (%s/%d/%o, Map/Set/Error, circular references, group indentation, tables). That layer turns
///   several arguments into one string and passes it to the functions below, so the <c>GOnConsoleLog</c> path
///   stays alive. Without the polyfill (util) the formatting layer does nothing and this implementation works alone.
/// </remarks>

interface

{$REGION 'uses'}
uses
  System.Script.QuickJS.Api;
{$ENDREGION}

type
  /// <summary>
  ///   console output callback. ALevel: 'log'|'info'|'warn'|'error'|'debug'
  /// </summary>
  TConsoleLogProc = reference to procedure(const ALevel, AText: string);

var
  /// <summary>
  ///   If not nil, console output is redirected to this callback.
  /// </summary>
  GOnConsoleLog: TConsoleLogProc;

/// <summary>
///   Installs a console object into a context
/// </summary>
/// <param name="ACtx">
///   Target QuickJS context
/// </param>
procedure InstallConsole(ACtx: PJSContext);

{$R-} // Allows index access outside the PJSValueArray[0..0] range

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  System.Diagnostics,
  Winapi.Windows,
  System.Script.QuickJS.Polyfills;
{$ENDREGION}

var
  { 주의: 프로세스 하나에 하나다 — 여러 스레드의 엔진이 함께 쓰므로 각 사전을 TMonitor 로 잠근다. }
  GTimers: TDictionary<string, Int64>;
  GCounters: TDictionary<string, Integer>;

{ 출력 싱크. 주의: 이 유닛의 함수는 전부 cdecl 콜백이라 델파이 예외가 quickjs.c 프레임을 넘어가면
  런타임의 스택 기록이 복구되지 않아 그 컨텍스트가 망가진다 — 그래서 여기서 예외를 삼킨다.
  콘솔이 없는 GUI 프로세스에서는 Writeln 이 I/O 오류 105 를 내므로 OutputDebugString 으로 보낸다. }
procedure Emit(const ALevel, AText: string);
begin
  try
    if Assigned(GOnConsoleLog) then
    begin
      GOnConsoleLog(ALevel, AText);
      Exit;
    end;

    if not IsConsole then
    begin
      OutputDebugString(PChar(AText));
      Exit;
    end;

    if (ALevel = 'warn') or (ALevel = 'error') then
    begin
      Writeln(ErrOutput, AText);
    end
    else
    begin
      Writeln(AText);
    end;
  except
    on Exception do
    begin
      { 출력 실패가 스크립트를 멈추게 두지 않는다. }
    end;
  end;
end;

{ 주의: 길이를 받아 자른다 — PAnsiChar 로 읽으면 첫 NUL 에서 끊긴다. 변환이 던지면 그 예외를 걷어 내고
  False — console 은 출력만 하므로 남은 예외가 다음 호출에 엉뚱하게 나타나지 않게 한다. }
function TryToText(ACtx: PJSContext; AVal: JSValueConst; out AText: string): Boolean;
var
  LStr: PAnsiChar;
  LLen: NativeUInt;
  LUtf8: UTF8String;
begin
  LStr := JS_ToCStringLen(ACtx, @LLen, AVal);
  if LStr = nil then
  begin
    JS_FreeValue(ACtx, JS_GetException(ACtx));
    AText := '';
    Exit(False);
  end;

  try
    SetString(LUtf8, LStr, LLen);
    AText := UTF8ToString(LUtf8);
  finally
    JS_FreeCString(ACtx, LStr);
  end;

  Result := True;
end;

// ---------------------------------------------------------------------------
//  내부 헬퍼
// ---------------------------------------------------------------------------

function FormatOneValue(ACtx: PJSContext; AVal: JSValue): string;
var
  LJson, LUndef: JSValue;
begin
  { null }
  if JS_IsNull_(AVal) then
  begin
    Result := 'null';
    Exit;
  end;

  { undefined }
  if JS_IsUndefined_(AVal) then
  begin
    Result := 'undefined';
    Exit;
  end;

  { 객체/배열 → JSON.stringify }
  if JS_IsObject_(AVal) then
  begin
    LUndef := JS_UNDEFINED;
    LJson := JS_JSONStringify(ACtx, AVal, LUndef, LUndef);
    if not JS_IsException_(LJson) then
    begin
      { 주의: 함수처럼 JSON 으로 못 적는 값은 stringify 가 undefined 를 돌려준다 — 그때는 아래 ToString 으로. }
      if not JS_IsUndefined_(LJson) and TryToText(ACtx, LJson, Result) then
      begin
        JS_FreeValue(ACtx, LJson);
        Exit;
      end;

      JS_FreeValue(ACtx, LJson);
    end
    else
    begin
      { stringify 실패 (순환 참조 등) — 예외 소비 후 폴백 }
      JS_FreeValue(ACtx, JS_GetException(ACtx));
    end;
  end;

  { 기본: ToString }
  if not TryToText(ACtx, AVal, Result) then
    Result := '[object]';
end;

function FormatArgs(ACtx: PJSContext; AArgc: Integer; AArgv: PJSValueConst): string;
begin
  Result := '';
  for var I := 0 to AArgc - 1 do
  begin
    if I > 0 then
      Result := Result + ' ';
    Result := Result + FormatOneValue(ACtx, PJSValueArray(AArgv)^[I]);
  end;
end;

function ExtractLabel(ACtx: PJSContext; AArgc: Integer; AArgv: PJSValueConst): string;
begin
  { console.time(undefined) 도 인자 없음과 같다(WHATWG Console: label 의 기본값 'default'). }
  if (AArgc > 0) and not JS_IsUndefined_(PJSValueArray(AArgv)^[0])
    and TryToText(ACtx, PJSValueArray(AArgv)^[0], Result) then
  begin
    Exit;
  end;

  Result := 'default';
end;

// ---------------------------------------------------------------------------
//  console.log / info / debug  (stdout)
// ---------------------------------------------------------------------------

function ConsoleLog(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
begin
  Emit('log', FormatArgs(ctx, argc, argv));

  Result := JS_UNDEFINED;
end;

function ConsoleInfo(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
begin
  Emit('info', FormatArgs(ctx, argc, argv));

  Result := JS_UNDEFINED;
end;

function ConsoleDebug(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
begin
  Emit('debug', FormatArgs(ctx, argc, argv));

  Result := JS_UNDEFINED;
end;

// ---------------------------------------------------------------------------
//  console.warn / error  (stderr)
// ---------------------------------------------------------------------------

function ConsoleWarn(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
begin
  Emit('warn', FormatArgs(ctx, argc, argv));

  Result := JS_UNDEFINED;
end;

function ConsoleError(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
begin
  Emit('error', FormatArgs(ctx, argc, argv));
  Result := JS_UNDEFINED;
end;

// ---------------------------------------------------------------------------
//  console.assert
// ---------------------------------------------------------------------------

function ConsoleAssert(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
var
  LMsg: string;
begin
  if (argc > 0) and (JS_ToBool(ctx, PJSValueArray(argv)^[0]) > 0) then
  begin
    Result := JS_UNDEFINED;
    Exit;
  end;

  if argc > 1 then
    LMsg := 'Assertion failed: ' + FormatArgs(ctx, argc - 1, PJSValueConst(PByte(argv) + SizeOf(JSValue)))
  else
    LMsg := 'Assertion failed';

  Emit('error', LMsg);

  Result := JS_UNDEFINED;
end;

// ---------------------------------------------------------------------------
//  console.clear
// ---------------------------------------------------------------------------

function ConsoleClear(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
begin
  Result := JS_UNDEFINED;
end;

// ---------------------------------------------------------------------------
//  console.group / groupCollapsed / groupEnd / dir / dirxml / trace / table
//  — 서식 계층(InstallConsoleFormatting)이 이 자리를 덧씌운다. 여기 구현은
//    폴리필 없이 InstallConsole 만 쓴 경우에도 표준 메서드가 비지 않게 하는 바닥이다.
// ---------------------------------------------------------------------------

function ConsoleGroup(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
begin
  if argc > 0 then
  begin
    Emit('log', FormatArgs(ctx, argc, argv));
  end;

  Result := JS_UNDEFINED;
end;

function ConsoleGroupEnd(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
begin
  Result := JS_UNDEFINED;
end;

function ConsoleTrace(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
var
  LMsg: string;
begin
  LMsg := 'Trace';
  if argc > 0 then
    LMsg := LMsg + ': ' + FormatArgs(ctx, argc, argv);

  Emit('error', LMsg);

  Result := JS_UNDEFINED;
end;

// ---------------------------------------------------------------------------
//  console.time / timeEnd / timeLog
// ---------------------------------------------------------------------------

function ConsoleTime(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
begin
  var LLabel := ExtractLabel(ctx, argc, argv);
  TMonitor.Enter(GTimers);
  try
    GTimers.AddOrSetValue(LLabel, TStopwatch.GetTimeStamp);
  finally
    TMonitor.Exit(GTimers);
  end;

  Result := JS_UNDEFINED;
end;

{ 타이머 시작 시각을 잠근 채 읽고, ARemove 면 지운다. }
function TakeTimer(const ALabel: string; ARemove: Boolean; out AStart: Int64): Boolean;
begin
  TMonitor.Enter(GTimers);
  try
    Result := GTimers.TryGetValue(ALabel, AStart);
    if Result and ARemove then
      GTimers.Remove(ALabel);
  finally
    TMonitor.Exit(GTimers);
  end;
end;

function ConsoleTimeEnd(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
var
  LLabel: string;
  LStart: Int64;
  LElapsed: Double;
begin
  LLabel := ExtractLabel(ctx, argc, argv);
  if TakeTimer(LLabel, True, LStart) then
  begin
    LElapsed := (TStopwatch.GetTimeStamp - LStart) / TStopwatch.Frequency * 1000;
    var LMsg := Format('%s: %.3fms', [LLabel, LElapsed]);
    Emit('log', LMsg);
  end
  else
  begin
    var LErr := Format('Timer ''%s'' does not exist', [LLabel]);
    Emit('error', LErr);
  end;

  Result := JS_UNDEFINED;
end;

function ConsoleTimeLog(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
var
  LLabel: string;
  LStart: Int64;
  LElapsed: Double;
begin
  LLabel := ExtractLabel(ctx, argc, argv);
  if TakeTimer(LLabel, False, LStart) then
  begin
    LElapsed := (TStopwatch.GetTimeStamp - LStart) / TStopwatch.Frequency * 1000;
    var LMsg: string;
    if argc > 1 then
      LMsg := Format('%s: %.3fms %s', [LLabel, LElapsed, FormatArgs(ctx, argc - 1, PJSValueConst(PByte(argv) + SizeOf(JSValue)))])
    else
      LMsg := Format('%s: %.3fms', [LLabel, LElapsed]);

    Emit('log', LMsg);
  end
  else
  begin
    var LErr := Format('Timer ''%s'' does not exist', [LLabel]);
    Emit('error', LErr);
  end;

  Result := JS_UNDEFINED;
end;

// ---------------------------------------------------------------------------
//  console.count / countReset
// ---------------------------------------------------------------------------

function ConsoleCount(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
var
  LLabel: string;
  LCount: Integer;
begin
  LLabel := ExtractLabel(ctx, argc, argv);
  TMonitor.Enter(GCounters);
  try
    if not GCounters.TryGetValue(LLabel, LCount) then
      LCount := 0;

    Inc(LCount);
    GCounters.AddOrSetValue(LLabel, LCount);
  finally
    TMonitor.Exit(GCounters);
  end;

  var LMsg := Format('%s: %d', [LLabel, LCount]);
  Emit('log', LMsg);

  Result := JS_UNDEFINED;
end;

function ConsoleCountReset(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
begin
  var LLabel := ExtractLabel(ctx, argc, argv);
  TMonitor.Enter(GCounters);
  try
    GCounters.AddOrSetValue(LLabel, 0);
  finally
    TMonitor.Exit(GCounters);
  end;

  Result := JS_UNDEFINED;
end;

// ---------------------------------------------------------------------------
//  InstallConsole
// ---------------------------------------------------------------------------

procedure InstallConsole(ACtx: PJSContext);
var
  LConsole, LGlobal: JSValue;
begin
  LConsole := JS_NewObject(ACtx);

  JS_SetPropertyStr(ACtx, LConsole, 'log', JS_NewCFunction(ACtx, @ConsoleLog, 'log', 1));
  JS_SetPropertyStr(ACtx, LConsole, 'info', JS_NewCFunction(ACtx, @ConsoleInfo, 'info', 1));
  JS_SetPropertyStr(ACtx, LConsole, 'warn', JS_NewCFunction(ACtx, @ConsoleWarn, 'warn', 1));
  JS_SetPropertyStr(ACtx, LConsole, 'error', JS_NewCFunction(ACtx, @ConsoleError, 'error', 1));
  JS_SetPropertyStr(ACtx, LConsole, 'debug', JS_NewCFunction(ACtx, @ConsoleDebug, 'debug', 1));
  JS_SetPropertyStr(ACtx, LConsole, 'assert', JS_NewCFunction(ACtx, @ConsoleAssert, 'assert', 2));
  JS_SetPropertyStr(ACtx, LConsole, 'clear', JS_NewCFunction(ACtx, @ConsoleClear, 'clear', 0));
  JS_SetPropertyStr(ACtx, LConsole, 'time', JS_NewCFunction(ACtx, @ConsoleTime, 'time', 0));
  JS_SetPropertyStr(ACtx, LConsole, 'timeEnd', JS_NewCFunction(ACtx, @ConsoleTimeEnd, 'timeEnd', 0));
  JS_SetPropertyStr(ACtx, LConsole, 'timeLog', JS_NewCFunction(ACtx, @ConsoleTimeLog, 'timeLog', 0));
  JS_SetPropertyStr(ACtx, LConsole, 'count', JS_NewCFunction(ACtx, @ConsoleCount, 'count', 0));
  JS_SetPropertyStr(ACtx, LConsole, 'countReset', JS_NewCFunction(ACtx, @ConsoleCountReset, 'countReset', 0));
  JS_SetPropertyStr(ACtx, LConsole, 'dir', JS_NewCFunction(ACtx, @ConsoleLog, 'dir', 1));
  JS_SetPropertyStr(ACtx, LConsole, 'dirxml', JS_NewCFunction(ACtx, @ConsoleLog, 'dirxml', 1));
  JS_SetPropertyStr(ACtx, LConsole, 'table', JS_NewCFunction(ACtx, @ConsoleLog, 'table', 1));
  JS_SetPropertyStr(ACtx, LConsole, 'trace', JS_NewCFunction(ACtx, @ConsoleTrace, 'trace', 0));
  JS_SetPropertyStr(ACtx, LConsole, 'group', JS_NewCFunction(ACtx, @ConsoleGroup, 'group', 0));
  JS_SetPropertyStr(ACtx, LConsole, 'groupCollapsed', JS_NewCFunction(ACtx, @ConsoleGroup, 'groupCollapsed', 0));
  JS_SetPropertyStr(ACtx, LConsole, 'groupEnd', JS_NewCFunction(ACtx, @ConsoleGroupEnd, 'groupEnd', 0));

  LGlobal := JS_GetGlobalObject(ACtx);
  JS_SetPropertyStr(ACtx, LGlobal, 'console', LConsole);
  JS_FreeValue(ACtx, LGlobal);

  { 주의: console 객체를 통째로 갈아 끼웠으므로 서식 계층이 사라졌다 — 다시 얹는다.
    안 하면 폴리필을 설치한 뒤 InstallConsole 을 부르는 순간 %s·inspect 서식이
    조용히 없어진다(출력은 계속 나오므로 알아채기 어렵다). }
  InstallConsoleFormatting(ACtx);
end;

// ---------------------------------------------------------------------------
//  initialization / finalization
// ---------------------------------------------------------------------------

initialization
  GTimers := TDictionary<string, Int64>.Create;
  GCounters := TDictionary<string, Integer>.Create;

finalization
  FreeAndNil(GCounters);
  FreeAndNil(GTimers);

end.
