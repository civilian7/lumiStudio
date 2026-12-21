/// <summary>The QuickJS units brought back into the script package (2026-12-21): the engine with its features, the
/// console, timers and the event loop, the web polyfills, the time limit and the source-level debugger.</summary>
unit EngineTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  TestChk,
  System.Script.QuickJS.Api,
  System.Script.QuickJS.Classes,
  System.Script.QuickJS.Engine,
  System.Script.QuickJS.Debugger;
{$ENDREGION}

type
  TEngineTests = class(TTestCase)
  private
    FEngine: TQuickJSEngine;
    FConsole: TStringList;
    FPausedAt: TArray<Integer>;
    FLocals: string;
    procedure Logged(ASender: TObject; const ALevel, AText: string);
    procedure Paused(ASender: TQJSDebugger; ALine: Integer; const AFileName: string);
    function Text(const AScript: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Eval_Values;
    procedure Eval_ErrorRaises;
    procedure Console_GoesToOnConsole;
    procedure Timers_RunInTheEventLoop;
    procedure Promise_Resolves;
    procedure Web_TextEncoder;
    procedure StandardRuntime_Polyfills;
    procedure Intl_FormatsNumbers;
    procedure TimeLimit_StopsEndlessLoop;
    procedure Debugger_StopsAtBreakpoint;
  end;

implementation

procedure TEngineTests.SetUp;
begin
  FConsole := TStringList.Create;
  FEngine := TQuickJSEngine.Create(TQuickJSOptions.Web);
  FEngine.OnConsole := Logged;
end;

procedure TEngineTests.TearDown;
begin
  FreeAndNil(FEngine);
  FreeAndNil(FConsole);
end;

procedure TEngineTests.Logged(ASender: TObject; const ALevel, AText: string);
begin
  FConsole.Add(ALevel + ': ' + AText);
end;

procedure TEngineTests.Paused(ASender: TQJSDebugger; ALine: Integer; const AFileName: string);
begin
  FPausedAt := FPausedAt + [ALine];
  FLocals := ASender.Locals;
  ASender.Resume;
end;

function TEngineTests.Text(const AScript: string): string;
begin
  var Value := FEngine.Eval(AScript);
  try
    Result := Value.AsString;
  finally
    Value.Free;
  end;
end;

procedure TEngineTests.Eval_Values;
begin
  var Value := FEngine.Eval('6 * 7');
  try
    Chk.AreEqual(42, Value.AsInteger, 'a number');
  finally
    Value.Free;
  end;
  Chk.AreEqual('ab', Text('"a" + "b"'), 'a string');
  Chk.AreEqual('3', Text('[1, 2, 3].length.toString()'), 'an array');
end;

procedure TEngineTests.Eval_ErrorRaises;
begin
  Chk.WillRaise(
    procedure
    begin
      FEngine.Eval('throw new Error("boom")').Free;
    end, EQuickJSException);
  Chk.AreEqual('2', Text('1 + 1'), 'the engine goes on after an error');
end;

procedure TEngineTests.Console_GoesToOnConsole;
begin
  FEngine.Eval('console.log("count", 3); console.warn("careful")').Free;
  Chk.AreEqual(2, FConsole.Count, 'two lines: ' + FConsole.Text);
  Chk.AreEqual('log: count 3', FConsole[0], 'log with its arguments');
  Chk.IsTrue(FConsole[1].StartsWith('warn') and FConsole[1].Contains('careful'), 'warn: ' + FConsole[1]);
end;

procedure TEngineTests.Timers_RunInTheEventLoop;
begin
  FEngine.Eval('globalThis.order = []; setTimeout(() => order.push("late"), 30); ' +
    'setTimeout(() => order.push("soon"), 5); order.push("now");').Free;
  Chk.AreEqual('now', Text('order.join(",")'), 'a timer waits for the event loop');
  FEngine.RunEventLoop(3000);
  Chk.AreEqual('now,soon,late', Text('order.join(",")'), 'the timers ran in their order');
end;

procedure TEngineTests.Promise_Resolves;
begin
  FEngine.Eval('globalThis.result = ""; Promise.resolve(5).then(v => { result = "got " + v; });').Free;
  FEngine.RunEventLoop(1000);
  Chk.AreEqual('got 5', Text('result'), 'the promise job ran');
end;

procedure TEngineTests.Web_TextEncoder;
begin
  Chk.AreEqual('3', Text('new TextEncoder().encode("한").length.toString()'), 'UTF-8 bytes');
  Chk.AreEqual('한', Text('new TextDecoder().decode(new Uint8Array([0xED, 0x95, 0x9C]))'), 'and back');
  Chk.AreEqual('2', Text('structuredClone({ a: [1, 2] }).a.length.toString()'), 'structuredClone');
end;

{ the engine installs the native features it is given; the standard runtime adds the web APIs written in JS
  (System.Script.QuickJS.Polyfills) over them }
procedure TEngineTests.StandardRuntime_Polyfills;
begin
  var Runtime: IQuickJSRuntime := TQuickJSRuntime.Create;
  var Context: IQuickJSContext := TQuickJSContext.Create(Runtime);
  Context.InstallStandardRuntime;
  var Value := Context.Eval('[new URL("http://example.test/a?d=1").searchParams.get("d"), btoa("ab"), ' +
    'typeof EventTarget, typeof fetch].join(" ")');
  try
    Chk.AreEqual('1 YWI= function function', Value.AsString, 'URL, btoa, EventTarget, fetch');
  finally
    Value.Free;
  end;
  System.Script.QuickJS.Api.QJS_Cleanup(Context.Handle);
  Context := nil;
  Runtime := nil;
end;

procedure TEngineTests.Intl_FormatsNumbers;
begin
  Chk.AreEqual('1,234,567', Text('new Intl.NumberFormat("en-US").format(1234567)'), 'grouping');
end;

procedure TEngineTests.TimeLimit_StopsEndlessLoop;
begin
  var Options := TQuickJSOptions.Web;
  Options.ExecutionTimeoutMs := 200;
  var Limited := TQuickJSEngine.Create(Options);
  try
    var Started := TThread.GetTickCount64;
    Chk.WillRaise(
      procedure
      begin
        Limited.Eval('while (true) {}').Free;
      end, EQuickJSException);
    Chk.IsTrue(TThread.GetTickCount64 - Started < 3000, 'stopped near the limit');
  finally
    Limited.Free;
  end;
end;

procedure TEngineTests.Debugger_StopsAtBreakpoint;
begin
  var Debugger := TQJSDebugger.Create(FEngine.Context);
  try
    Debugger.OnPause := Paused;
    Debugger.SetBreakpoint(3, True);
    var Source := Debugger.Instrument('function f(a) {' + #10 + '  var b = a + 1;' + #10 + '  return b * 10;' + #10 +
      '}' + #10 + 'f(1);', 'debug.js');
    Chk.AreEqual('20', Text(Source), 'the instrumented script runs as the source does');
    Chk.AreEqual(1, Length(FPausedAt), 'stopped once');
    if Length(FPausedAt) = 1 then
      Chk.AreEqual(3, FPausedAt[0], 'at the breakpoint''s line');
    Chk.IsTrue(FLocals.Contains('"b"') and FLocals.Contains('2'), 'the function''s locals at the stop: ' + FLocals);
  finally
    Debugger.Free;
  end;
end;

initialization
  RegisterTest(TEngineTests);

end.
