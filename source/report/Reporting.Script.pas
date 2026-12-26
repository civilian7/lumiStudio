unit Reporting.Script;

{ A template's script ("script", JavaScript) run by QuickJS. An application that uses this unit runs the scripts of
  its reports; one that does not has no script engine in it, and a template with a script does not print there.

  The script has the language and nothing of the machine: no files, no network, no timers, no modules. What it has of
  the report:
    value("SUM(Amount)")   a report expression
    row.Amount             a field of the row under way; row["Unit price"]
    params.Closing         a parameter
    rows("sales")          every row of a table, as an array of objects; read-only
    log(a, b)              a line for who writes the report (TReportEngine.OnScriptLog)
    escapeHtml(text)       a text among the tags of an HTML item
  A name the report does not have is an error, not null. The script runs in strict mode, and an event's object takes no
  property it does not have: item.colour = ... is an error, with its line.

  Its functions are called by name:
    from an expression   [grade(Score)]   - a function the expressions do not know is the script's
    onBand(name, kind)                     - before a band is printed; false leaves it out
    the events of the template             - onStart, onStartPage, onBeforePrint, onAfterPrint: with one object

  A date is a Date on the script's side, the wall clock on both. A call may take ReportScriptTimeLimit. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Generics.Collections,
  System.Script.QuickJS.Api,
  System.Script.QuickJS.Classes,
  Reporting.Expressions,
  Reporting.Engine;
{$ENDREGION}

type
  { the script does not compile, a function of it raised, or it took too long }
  EReportScript = Reporting.Engine.EReportScript;

var
  { one call into a script: milliseconds (0: as long as it takes) and bytes (0: as much as it takes) }
  ReportScriptTimeLimit: Cardinal = 5000;
  ReportScriptMemoryLimit: NativeUInt = 64 * 1024 * 1024;

{ The script compiled and not run (an editor's check as it is written): False with what is wrong and where, counted
  from 1; 0: the place is not known. May be called from a thread of its own }
function CheckReportScript(const ASource: string; out AMessage: string; out ALine, AColumn: Integer): Boolean;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Math,
  Reporting.Html,
  Reporting.Model,
  Reporting.ScriptDebug;
{$ENDREGION}

resourcestring
  SReportScriptNoTable = '표가 없습니다: %s';
  SReportScriptNoField = '필드가 없습니다: %s';
  SReportScriptNoParameter = '매개변수가 없습니다: %s';
  SReportScriptNoReport = '리포트 밖에서 실행하는 함수는 리포트의 값을 읽을 수 없습니다';
  SReportScriptStopped = '스크립트 실행을 중지했습니다';
  SReportScriptOutside = '함수 밖에서는 리포트의 값을 읽을 수 없습니다';

const
  { a TDateTime and a Date, by their parts: the machine's time zone moves nothing }
  DateHelpers =
    '({toDate: function (t) { var u = new Date(Math.round((t - 25569) * 86400000));' +
    ' return new Date(u.getUTCFullYear(), u.getUTCMonth(), u.getUTCDate(), u.getUTCHours(), u.getUTCMinutes(),' +
    ' u.getUTCSeconds(), u.getUTCMilliseconds()); },' +
    ' fromDate: function (v) { return v instanceof Date ? Date.UTC(v.getFullYear(), v.getMonth(), v.getDate(),' +
    ' v.getHours(), v.getMinutes(), v.getSeconds(), v.getMilliseconds()) / 86400000 + 25569 : undefined; }})';

  { a report whose pages are walked twice (TotalPages) says the same both times }
  SeededRandom =
    'Math.random = (function (s) { return function () { s = s + 0x6D2B79F5 | 0;' +
    ' var t = Math.imul(s ^ s >>> 15, 1 | s); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t;' +
    ' return ((t ^ t >>> 14) >>> 0) / 4294967296; }; })(%d);';

  { what a row of rows() is made from: the names every object has, and an error for the rest. A field written in
    another case is found, as an expression finds it }
  RowBase =
    '(function () { return new Proxy({}, { get: function (target, key, row) {' +
    ' if (typeof key === "symbol" || key === "toJSON" || key in Object.prototype) return Object.prototype[key];' +
    ' var lower = key.toLowerCase(), names = Object.keys(row);' +
    ' for (var i = 0; i < names.length; i++) if (names[i].toLowerCase() === lower) return row[names[i]];' +
    ' throw new Error("%s" + key); } }); })()';

  { the file name of a library's function: library:GRADE }
  LibraryPrefix = 'library:';
  { row, params and log of the natives beside them, which are taken away: properties that can be redefined, so a script
    may have a row of its own }
  ReportNames =
    '(function () { var field = __field, parameter = __parameter, write = __log;' +
    ' var named = function (name, read) {' +
    ' var fixed = function (target, key) { throw new TypeError(name + "." + String(key) + " is read-only"); };' +
    ' return new Proxy({}, { get: function (target, key) {' +
    ' return typeof key === "symbol" || key === "toJSON" ? undefined : read(key); },' +
    ' set: fixed, defineProperty: fixed, deleteProperty: fixed }); };' +
    ' var give = function (name, value) {' +
    ' Object.defineProperty(globalThis, name, { value: value, writable: true, configurable: true }); };' +
    ' give("row", named("row", field)); give("params", named("params", parameter));' +
    ' give("log", function () { write(Array.prototype.map.call(arguments, function (one) {' +
    ' return typeof one === "object" && one !== null && !(one instanceof Date) ? JSON.stringify(one) : String(one);' +
    ' }).join(" ")); });' +
    ' delete globalThis.__field; delete globalThis.__parameter; delete globalThis.__log; })();';

type
  TQuickJSReportScript = class(TReportScript)
  private
    FRuntime: IQuickJSRuntime;
    FContext: IQuickJSContext;
    FHost: TReportScriptHost;
    { nil: it runs as it is written }
    FDebugger: TReportScriptDebugger;
    { the script itself runs, before any page: there is no row and no total yet }
    FIsLoading: Boolean;
    { rows("sales"), once made: by the lower-case name }
    FTables: TDictionary<string, JSValue>;
    { the script's functions by name; undefined: it has none of that name }
    FFunctions: TDictionary<string, JSValue>;
    { calls inside one another share the first one's time }
    FDepth: Integer;
    FToDate: TQuickJSValue;
    FFromDate: TQuickJSValue;
    function TextOf(const AValue: JSValueConst): string;
    function FromScript(const AValue: JSValueConst): Variant;
    { the exception the context holds, as one of ours }
    procedure RaiseException(const AFunction: string);
    { a function of a library, as a global one the template may write over }
    procedure AddFunction(const AFunction: TReportScriptFunction);
    function RowsOf(const AName: string): JSValue;
    { the script as it is run: with the debugger's marks when it compiles with them }
    function SourceToRun(const ASource: string): UTF8String;
    { an error no "catch" of the script holds }
    function ThrowStopped: JSValue;
    { not to be freed }
    function FunctionOf(const AName: string): JSValue;
    { the caller frees it }
    function ToScript(const AValue: Variant): JSValue;
  public
    constructor Create(const ASource: string; AHost: TReportScriptHost; ASeed, ATimeLimit: Cardinal;
      ADebugger: TReportScriptDebugger = nil);
    destructor Destroy; override;
    function HasFunction(const AName: string): Boolean; override;
    function Call(const AName: string; const AArguments: TArray<Variant>): Variant; override;
    function CallWith(const AName: string; const ANames: TArray<string>; AFixed: Integer;
      var AValues: TArray<Variant>): Variant; override;
  end;

{ What a native function of ours answers. No exception of ours may pass through the engine's frames, so it becomes the
  script's }
type
  TNativeAnswer = reference to function(AScript: TQuickJSReportScript; const AText: string): JSValue;

function AnswerWith(AContext: PJSContext; ACount: Integer; AArguments: PJSValueConst; const AAnswer: TNativeAnswer):
  JSValue;
begin
  var Script := TQuickJSReportScript(JS_GetContextOpaque(AContext));
  try
    if ACount < 1 then
      Exit(JS_UNDEFINED);
    Result := AAnswer(Script, Script.TextOf(AArguments^));
  except
    on Error: Exception do
    begin
      if (Script.FDebugger <> nil) and Script.FDebugger.IsStopped then
        Exit(Script.ThrowStopped);
      Script.FContext.ThrowError(Error.Message);
      Result := JS_EXCEPTION;
    end;
  end;
end;

{ the debugger's marks: the statement of a line is next }
function ScriptReached(AContext: PJSContext; AThis: JSValueConst; ACount: Integer; AArguments: PJSValueConst): JSValue;
  cdecl;
begin
  Result := JS_UNDEFINED;
  var Script := TQuickJSReportScript(JS_GetContextOpaque(AContext));
  var Line: Int32 := 0;
  if (Script.FDebugger = nil) or (ACount < 1) or (JS_ToInt32(AContext, @Line, AArguments^) <> 0) then
    Exit;
  try
    if not Script.FDebugger.Reached(AContext, Line, Script.FRuntime.ResetDeadline) then
      Result := Script.ThrowStopped;
  except
    on Error: Exception do
    begin
      Script.FContext.ThrowError(Error.Message);
      Result := JS_EXCEPTION;
    end;
  end;
end;

function ScriptField(AContext: PJSContext; AThis: JSValueConst; ACount: Integer; AArguments: PJSValueConst): JSValue;
  cdecl;
begin
  Result := AnswerWith(AContext, ACount, AArguments,
    function(AScript: TQuickJSReportScript; const AText: string): JSValue
    begin
      if AScript.FIsLoading then
        raise EReportEngine.Create(SRes(@SReportScriptOutside));
      var Value: Variant;
      if not AScript.FHost.FindField(AText, Value) then
        raise EReportEngine.Create(SRes(@SReportScriptNoField, [AText]));
      Result := AScript.ToScript(Value);
    end);
end;

function ScriptRows(AContext: PJSContext; AThis: JSValueConst; ACount: Integer; AArguments: PJSValueConst): JSValue;
  cdecl;
begin
  Result := AnswerWith(AContext, ACount, AArguments,
    function(AScript: TQuickJSReportScript; const AText: string): JSValue
    begin
      if AScript.FIsLoading then
        raise EReportEngine.Create(SRes(@SReportScriptOutside));
      Result := AScript.RowsOf(AText);
    end);
end;

function ScriptParameter(AContext: PJSContext; AThis: JSValueConst; ACount: Integer; AArguments: PJSValueConst): JSValue;
  cdecl;
begin
  Result := AnswerWith(AContext, ACount, AArguments,
    function(AScript: TQuickJSReportScript; const AText: string): JSValue
    begin
      var Value: Variant;
      if not AScript.FHost.FindParameter(AText, Value) then
        raise EReportEngine.Create(SRes(@SReportScriptNoParameter, [AText]));
      Result := AScript.ToScript(Value);
    end);
end;

function ScriptLog(AContext: PJSContext; AThis: JSValueConst; ACount: Integer; AArguments: PJSValueConst): JSValue;
  cdecl;
begin
  Result := AnswerWith(AContext, ACount, AArguments,
    function(AScript: TQuickJSReportScript; const AText: string): JSValue
    begin
      AScript.FHost.Log(AText);
      Result := JS_UNDEFINED;
    end);
end;

function ScriptEscapeHtml(AContext: PJSContext; AThis: JSValueConst; ACount: Integer; AArguments: PJSValueConst):
  JSValue; cdecl;
begin
  Result := AnswerWith(AContext, ACount, AArguments,
    function(AScript: TQuickJSReportScript; const AText: string): JSValue
    begin
      Result := AScript.ToScript(ReportHtmlEscape(AText));
    end);
end;

function ScriptValue(AContext: PJSContext; AThis: JSValueConst; ACount: Integer; AArguments: PJSValueConst): JSValue;
  cdecl;
begin
  Result := AnswerWith(AContext, ACount, AArguments,
    function(AScript: TQuickJSReportScript; const AText: string): JSValue
    begin
      if AScript.FIsLoading then
        raise EReportEngine.Create(SRes(@SReportScriptOutside));
      Result := AScript.ToScript(AScript.FHost.Value(AText));
    end);
end;

{ The functions of expressions, for a script: ROUND(amount, 2), KOREANMONEY(total). One entry of the engine's takes the
  name first; the script's own functions of those names are written over it (FunctionsForScripts) }
function ScriptFunction(AContext: PJSContext; AThis: JSValueConst; ACount: Integer; AArguments: PJSValueConst): JSValue;
  cdecl;
begin
  var Script := TQuickJSReportScript(JS_GetContextOpaque(AContext));
  try
    if ACount < 1 then
      Exit(JS_UNDEFINED);
    var Values: TArray<Variant>;
    SetLength(Values, ACount - 1);
    var Argument := AArguments;
    var Name := Script.TextOf(Argument^);
    for var I := 0 to ACount - 2 do
    begin
      Inc(Argument);
      Values[I] := Script.FromScript(Argument^);
    end;
    Result := Script.ToScript(CallReportFunction(Name, Values));
  except
    on Error: Exception do
    begin
      Script.FContext.ThrowError(Error.Message);
      Result := JS_EXCEPTION;
    end;
  end;
end;

(* var ROUND = function () { return __report("ROUND", ...arguments); }; ... - var, so that a script may have its own *)
function FunctionsForScripts: string;
begin
  var Text := TStringBuilder.Create;
  try
    for var Info in ReportFunctions do
      if (Info.Kind <> fkTotal) and not Info.IsScript then
        Text.Append('var ').Append(Info.Name).Append(' = function () { return __report("').Append(Info.Name)
          .Append('", ...arguments); };');
    Result := Text.ToString;
  finally
    Text.Free;
  end;
end;

function TQuickJSReportScript.ThrowStopped: JSValue;
begin
  var Stopped := JS_NewError(FContext.Handle);
  JS_SetUncatchableError(FContext.Handle, Stopped);
  Result := JS_Throw(FContext.Handle, Stopped);
end;

function TQuickJSReportScript.SourceToRun(const ASource: string): UTF8String;
begin
  Result := UTF8String(ASource);
  if FDebugger = nil then
    Exit;
  var Marked := UTF8String(FDebugger.Marked);
  var Compiled := JS_Eval(FContext.Handle, PAnsiChar(Marked), NativeUInt(Length(Marked)), 'script',
    JS_EVAL_TYPE_GLOBAL or JS_EVAL_FLAG_STRICT or JS_EVAL_FLAG_COMPILE_ONLY);
  if JS_IsException_(Compiled) then
  begin
    JS_FreeValue(FContext.Handle, JS_GetException(FContext.Handle));
    FDebugger.IsUsable := False;
    FDebugger := nil;
    Exit;
  end;
  JS_FreeValue(FContext.Handle, Compiled);
  FContext.RegisterFunction('__dbg', ScriptReached, 1);
  Result := Marked;
end;

constructor TQuickJSReportScript.Create(const ASource: string; AHost: TReportScriptHost; ASeed, ATimeLimit: Cardinal;
  ADebugger: TReportScriptDebugger);
begin
  inherited Create;
  FDebugger := ADebugger;
  FHost := AHost;
  FFunctions := TDictionary<string, JSValue>.Create;
  FTables := TDictionary<string, JSValue>.Create;

  FRuntime := TQuickJSRuntime.Create;
  if ReportScriptMemoryLimit > 0 then
    FRuntime.SetMemoryLimit(ReportScriptMemoryLimit);
  FRuntime.SetExecutionTimeout(ATimeLimit);
  { the language's own objects alone: nothing of the runtime's (files, fetch, timers) is installed }
  FContext := TQuickJSContext.Create(FRuntime);
  JS_SetContextOpaque(FContext.Handle, Self);
  FContext.RegisterFunction('value', ScriptValue, 1);
  FContext.RegisterFunction('__report', ScriptFunction, 1);
  FContext.RegisterFunction('__field', ScriptField, 1);
  FContext.RegisterFunction('__parameter', ScriptParameter, 1);
  FContext.RegisterFunction('__log', ScriptLog, 1);
  FContext.RegisterFunction('rows', ScriptRows, 1);
  FContext.RegisterFunction('escapeHtml', ScriptEscapeHtml, 1);

  try
    var Helpers := FContext.Eval(DateHelpers, 'dates');
    FToDate := Helpers.GetProperty('toDate');
    FFromDate := Helpers.GetProperty('fromDate');
    FContext.Eval(Format(SeededRandom, [Int64(ASeed)]), 'random').Free;
    FContext.Eval(FunctionsForScripts, 'functions').Free;
    FContext.Eval(ReportNames, 'names').Free;
    for var Shared in ReportScriptFunctions do
      AddFunction(Shared);
  except
    on Error: EQuickJSException do
      raise EReportScript.Create('', Error.Message);
  end;

  { strict: a variable that is not declared, a property an event's object does not have }
  var Source := SourceToRun(ASource);
  FRuntime.ResetDeadline;
  FIsLoading := True;
  Inc(FDepth);
  var Loaded := JS_Eval(FContext.Handle, PAnsiChar(Source), NativeUInt(Length(Source)), 'script',
    JS_EVAL_TYPE_GLOBAL or JS_EVAL_FLAG_STRICT);
  Dec(FDepth);
  FIsLoading := False;
  if JS_IsException_(Loaded) then
    RaiseException('');
  JS_FreeValue(FContext.Handle, Loaded);
end;

destructor TQuickJSReportScript.Destroy;
begin
  { the values before their context, the context before its runtime }
  if FContext <> nil then
  begin
    for var Named in FFunctions.Values do
      JS_FreeValue(FContext.Handle, Named);
    for var Table in FTables.Values do
      JS_FreeValue(FContext.Handle, Table);
  end;
  FToDate.Free;
  FFromDate.Free;
  FContext := nil;
  FRuntime := nil;
  FFunctions.Free;
  FTables.Free;
  FHost.Free;
  inherited;
end;

function TQuickJSReportScript.TextOf(const AValue: JSValueConst): string;
begin
  var Context := FContext.Handle;
  var Text := JS_ToCString(Context, AValue);
  if Text = nil then
  begin
    { a value that cannot say itself (a Symbol): its exception is not left for the next call }
    JS_FreeValue(Context, JS_GetException(Context));
    Exit('');
  end;
  try
    Result := string(UTF8String(Text));
  finally
    JS_FreeCString(Context, Text);
  end;
end;

function TQuickJSReportScript.FromScript(const AValue: JSValueConst): Variant;
begin
  var Context := FContext.Handle;
  if JS_IsUndefined_(AValue) or JS_IsNull_(AValue) then
    Exit(Null);
  if JS_IsBool(AValue) then
    Exit(JS_ToBool(Context, AValue) <> 0);
  if JS_IsString(AValue) then
    Exit(TextOf(AValue));

  var Number: Double := 0;
  if JS_IsNumber(AValue) then
  begin
    JS_ToFloat64(Context, @Number, AValue);
    if IsNan(Number) or IsInfinite(Number) then
      Exit(Null);
    { a whole number is one for a format and a comparison too }
    if (Frac(Number) = 0) and (Abs(Number) < 9007199254740992) then
      Exit(Int64(Trunc(Number)));
    Exit(Number);
  end;

  var Argument := AValue;
  var Day := JS_Call(Context, FFromDate.RawValue, JS_UNDEFINED, 1, @Argument);
  try
    if JS_IsNumber(Day) then
    begin
      JS_ToFloat64(Context, @Number, Day);
      if IsNan(Number) then
        Exit(Null);
      Exit(VarFromDateTime(Number));
    end;
  finally
    JS_FreeValue(Context, Day);
  end;

  { an object, an array: as the script would write it }
  Result := TextOf(AValue);
end;

function TQuickJSReportScript.ToScript(const AValue: Variant): JSValue;
begin
  var Context := FContext.Handle;
  if ReportValueIsNull(AValue) then
    Exit(JS_NULL);
  if VarType(AValue) = varBoolean then
    Exit(JS_NewBool(Context, Boolean(AValue)));

  if VarType(AValue) = varDate then
  begin
    var Day := JS_NewFloat64_(Context, Double(VarToDateTime(AValue)));
    Exit(JS_Call(Context, FToDate.RawValue, JS_UNDEFINED, 1, @Day));
  end;

  if VarIsNumeric(AValue) then
    Exit(JS_NewFloat64_(Context, Double(AValue)));

  var Text := UTF8String(VarToStr(AValue));
  Result := JS_NewStringLen(Context, PAnsiChar(Text), NativeUInt(Length(Text)));
end;

{ By its name in the script, not as a property of the global object: const grade = (n) => ... is no property }
function TQuickJSReportScript.FunctionOf(const AName: string): JSValue;
begin
  if FFunctions.TryGetValue(AName, Result) then
    Exit;

  Result := JS_UNDEFINED;
  var IsName := (AName <> '') and not CharInSet(AName[1], ['0'..'9']);
  for var Letter in AName do
    IsName := IsName and (CharInSet(Letter, ['A'..'Z', 'a'..'z', '0'..'9', '_', '$']) or (Letter > #127));
  if IsName then
  begin
    var Context := FContext.Handle;
    var Source := UTF8String('typeof ' + AName + ' === "function" ? ' + AName + ' : undefined');
    if FDepth = 0 then
      FRuntime.ResetDeadline;
    Result := JS_Eval(Context, PAnsiChar(Source), NativeUInt(Length(Source)), 'name', JS_EVAL_TYPE_GLOBAL);
    { a word of the language }
    if JS_IsException_(Result) then
    begin
      JS_FreeValue(Context, JS_GetException(Context));
      Result := JS_UNDEFINED;
    end;
  end;
  FFunctions.Add(AName, Result);
end;

function TQuickJSReportScript.HasFunction(const AName: string): Boolean;
begin
  Result := not JS_IsUndefined_(FunctionOf(AName));
end;

function TQuickJSReportScript.Call(const AName: string; const AArguments: TArray<Variant>): Variant;
begin
  var Context := FContext.Handle;
  var Arguments: TArray<JSValue>;
  SetLength(Arguments, Length(AArguments));
  for var I := 0 to High(AArguments) do
    Arguments[I] := ToScript(AArguments[I]);
  var First: PJSValueConst := nil;
  if Arguments <> nil then
    First := @Arguments[0];

  var Named := FunctionOf(AName);
  var Answer: JSValue;
  if FDepth = 0 then
    FRuntime.ResetDeadline;
  Inc(FDepth);
  try
    Answer := JS_Call(Context, Named, JS_UNDEFINED, Length(Arguments), First);
  finally
    Dec(FDepth);
    for var Argument in Arguments do
      JS_FreeValue(Context, Argument);
  end;

  if JS_IsException_(Answer) then
    RaiseException(AName);
  try
    Result := FromScript(Answer);
  finally
    JS_FreeValue(Context, Answer);
  end;
end;

function TQuickJSReportScript.CallWith(const AName: string; const ANames: TArray<string>; AFixed: Integer;
  var AValues: TArray<Variant>): Variant;
begin
  var Context := FContext.Handle;
  var Subject := JS_NewObject(Context);
  var Names: TArray<UTF8String>;
  SetLength(Names, Length(ANames));
  { as they went in: what the function left alone keeps its own type and every digit }
  var Given: TArray<JSValue>;
  SetLength(Given, Length(ANames));
  for var I := 0 to High(ANames) do
  begin
    Names[I] := UTF8String(ANames[I]);
    Given[I] := ToScript(AValues[I]);
    { the object takes the value }
    JS_DefinePropertyValueStr(Context, Subject, PAnsiChar(Names[I]), JS_DupValue(Context, Given[I]),
      if I < AFixed then JS_PROP_ENUMERABLE else JS_PROP_ENUMERABLE or JS_PROP_WRITABLE);
  end;
  JS_PreventExtensions(Context, Subject);

  var Named := FunctionOf(AName);
  var Answer: JSValue;
  if FDepth = 0 then
    FRuntime.ResetDeadline;
  Inc(FDepth);
  try
    Answer := JS_Call(Context, Named, JS_UNDEFINED, 1, @Subject);
  finally
    Dec(FDepth);
  end;

  try
    if JS_IsException_(Answer) then
      RaiseException(AName);
    Result := FromScript(Answer);
    for var I := AFixed to High(ANames) do
    begin
      var Left := JS_GetPropertyStr(Context, Subject, PAnsiChar(Names[I]));
      try
        if not JS_IsStrictEqual(Context, Left, Given[I]) then
          AValues[I] := FromScript(Left)
        else if JS_IsObject_(Left) then
        begin
          { the same Date, which the function may have moved }
          var Moved := FromScript(Left);
          if (VarType(Moved) <> varDate) or (VarType(AValues[I]) <> varDate) or
            not SameValue(Double(VarToDateTime(Moved)), Double(VarToDateTime(AValues[I])), 1 / 86400000) then
            AValues[I] := Moved;
        end;
      finally
        JS_FreeValue(Context, Left);
      end;
    end;
  finally
    for var Value in Given do
      JS_FreeValue(Context, Value);
    JS_FreeValue(Context, Answer);
    JS_FreeValue(Context, Subject);
  end;
end;

{ what an error of the engine's says, and where in the script: 0, 0 when that is not known }
procedure ReadError(AContext: PJSContext; const AError: JSValueConst; out AMessage: string; out ALine, AColumn: Integer);

  function TextOf(const AValue: JSValueConst): string;
  begin
    var Text := JS_ToCString(AContext, AValue);
    if Text = nil then
    begin
      JS_FreeValue(AContext, JS_GetException(AContext));
      Exit('');
    end;
    Result := string(UTF8String(Text));
    JS_FreeCString(AContext, Text);
  end;

  function NumberOf(AName: PAnsiChar): Integer;
  begin
    Result := 0;
    var Named := JS_GetPropertyStr(AContext, AError, AName);
    if JS_IsException_(Named) then
      JS_FreeValue(AContext, JS_GetException(AContext))
    else if not JS_IsUndefined_(Named) then
    begin
      var Number: Int32 := 0;
      if JS_ToInt32(AContext, @Number, Named) = 0 then
        Result := Number;
    end;
    JS_FreeValue(AContext, Named);
  end;

begin
  ALine := 0;
  AColumn := 0;
  AMessage := TextOf(AError);
  if not JS_IsObject_(AError) then
    Exit;
  ALine := NumberOf('lineNumber');
  AColumn := NumberOf('columnNumber');
  if ALine > 0 then
    Exit;

  { "    at amountBeforePrint (script:3:14)": the innermost of the script's own }
  var Stack := JS_GetPropertyStr(AContext, AError, 'stack');
  var Text := if JS_IsException_(Stack) or JS_IsUndefined_(Stack) then '' else TextOf(Stack);
  JS_FreeValue(AContext, Stack);
  { in a function of a library: its name and line, then the script's line that called it }
  var InLibrary := Pos(LibraryPrefix, Text);
  var Found := Pos('script:', Text);
  if (InLibrary > 0) and ((Found = 0) or (InLibrary < Found)) then
  begin
    var Place := Text.Substring(InLibrary + Length(LibraryPrefix) - 1).Split([':', ')', #10]);
    var Inside := if Length(Place) > 1 then StrToIntDef(Place[1], 0) else 0;
    { the heading is the first line }
    if Inside > 1 then
      AMessage := Format('%s:%d: %s', [Place[0], Inside - 1, AMessage]);
  end;
  if Found = 0 then
    Exit;
  var Parts := Text.Substring(Found + Length('script:') - 1).Split([':', ')', #10, ' ']);
  if Length(Parts) > 0 then
    ALine := StrToIntDef(Parts[0], 0);
  if Length(Parts) > 1 then
    AColumn := StrToIntDef(Parts[1], 0);
end;

{ A frozen array of objects that cannot be written. A field that is not there is looked for in what the object is made
  from, and that one raises }
function TQuickJSReportScript.RowsOf(const AName: string): JSValue;
begin
  var Context := FContext.Handle;
  var Key := LowerCase(AName);
  if FTables.TryGetValue(Key, Result) then
    Exit(JS_DupValue(Context, Result));

  var Table := FHost.FindRows(AName);
  if Table = nil then
    raise EReportEngine.Create(SRes(@SReportScriptNoTable, [AName]));
  var Names: TArray<UTF8String>;
  SetLength(Names, Table.Columns.Count);
  for var I := 0 to High(Names) do
    Names[I] := UTF8String(Table.Columns[I]);

  var Base := FContext.Eval(Format(RowBase, [SRes(@SReportScriptNoField, [''])]), 'rows');
  Result := JS_NewArray(Context);
  try
    try
      for var I := 0 to Table.RowCount - 1 do
      begin
        var Row := JS_NewObjectProto(Context, Base.RawValue);
        if JS_IsException_(Row) then
          raise EReportEngine.Create(FContext.GetException);
        for var J := 0 to High(Names) do
          if JS_DefinePropertyValueStr(Context, Row, PAnsiChar(Names[J]), ToScript(Table[I, J]),
            JS_PROP_ENUMERABLE) < 0 then
          begin
            JS_FreeValue(Context, Row);
            raise EReportEngine.Create(FContext.GetException);
          end;
        JS_PreventExtensions(Context, Row);
        { the array takes the row }
        if JS_SetPropertyUint32(Context, Result, UInt32(I), Row) < 0 then
          raise EReportEngine.Create(FContext.GetException);
      end;
      JS_FreezeObject(Context, Result);
    except
      JS_FreeValue(Context, Result);
      raise;
    end;
  finally
    Base.Free;
  end;
  FTables.Add(Key, JS_DupValue(Context, Result));
end;

procedure TQuickJSReportScript.AddFunction(const AFunction: TReportScriptFunction);
begin
  { an argument left out is null, as in an expression }
  var Heading := '';
  for var Parameter in AFunction.Parameters do
    Heading := Heading + (if Heading = '' then '' else ', ') + Parameter + ' = null';
  var Source := UTF8String('(function ' + AFunction.Name + '(' + Heading + ') {' + #10 + AFunction.Body + #10 + '})');
  var FileName := UTF8String(LibraryPrefix + AFunction.Name);
  var Made := JS_Eval(FContext.Handle, PAnsiChar(Source), NativeUInt(Length(Source)), PAnsiChar(FileName),
    JS_EVAL_TYPE_GLOBAL or JS_EVAL_FLAG_STRICT);
  if JS_IsException_(Made) then
    RaiseException(AFunction.Name);

  var World := JS_GetGlobalObject(FContext.Handle);
  var Name := UTF8String(AFunction.Name);
  JS_DefinePropertyValueStr(FContext.Handle, World, PAnsiChar(Name), Made, JS_PROP_CONFIGURABLE or JS_PROP_WRITABLE);
  JS_FreeValue(FContext.Handle, World);
end;

procedure TQuickJSReportScript.RaiseException(const AFunction: string);
begin
  var Problem: string;
  var Line, Column: Integer;
  var Error := JS_GetException(FContext.Handle);
  ReadError(FContext.Handle, Error, Problem, Line, Column);
  JS_FreeValue(FContext.Handle, Error);
  if FDebugger <> nil then
  begin
    if FDebugger.IsStopped then
      raise EReportCancelled.Create(SRes(@SReportScriptStopped));
    Column := FDebugger.ColumnOf(Line, Column);
  end;
  raise EReportScript.Create(AFunction, Problem, Line, Column);
end;

function CheckReportScript(const ASource: string; out AMessage: string; out ALine, AColumn: Integer): Boolean;
begin
  AMessage := '';
  ALine := 0;
  AColumn := 0;
  var Runtime: IQuickJSRuntime := TQuickJSRuntime.Create;
  var Context: IQuickJSContext := TQuickJSContext.Create(Runtime);

  var Source := UTF8String(ASource);
  var Compiled := JS_Eval(Context.Handle, PAnsiChar(Source), NativeUInt(Length(Source)), 'script',
    JS_EVAL_TYPE_GLOBAL or JS_EVAL_FLAG_STRICT or JS_EVAL_FLAG_COMPILE_ONLY);
  Result := not JS_IsException_(Compiled);
  if Result then
  begin
    JS_FreeValue(Context.Handle, Compiled);
    Exit;
  end;

  var Error := JS_GetException(Context.Handle);
  ReadError(Context.Handle, Error, AMessage, ALine, AColumn);
  JS_FreeValue(Context.Handle, Error);
end;

function NewReportScript(const ASource: string; AHost: TReportScriptHost; ASeed: Cardinal): TReportScript;
begin
  var Debugger := ReportScriptDebugger;
  if (Debugger <> nil) and not Debugger.Wants(ASource) then
    Debugger := nil;
  Result := TQuickJSReportScript.Create(ASource, AHost, ASeed, ReportScriptTimeLimit, Debugger);
end;

type
  { a script that is loaded to be looked at: no report behind it }
  TProbeHost = class(TReportScriptHost)
  public
    function Value(const AExpression: string): Variant; override;
    function FindField(const AName: string; out AValue: Variant): Boolean; override;
    function FindParameter(const AName: string; out AValue: Variant): Boolean; override;
    procedure Log(const AText: string); override;
  end;

function TProbeHost.Value(const AExpression: string): Variant;
begin
  Result := Null;
end;

function TProbeHost.FindField(const AName: string; out AValue: Variant): Boolean;
begin
  AValue := Null;
  Result := True;
end;

function TProbeHost.FindParameter(const AName: string; out AValue: Variant): Boolean;
begin
  AValue := Null;
  Result := True;
end;

procedure TProbeHost.Log(const AText: string);
begin
end;

type
  { a function tried by itself }
  TLoneHost = class(TProbeHost)
  public
    function Value(const AExpression: string): Variant; override;
    function FindField(const AName: string; out AValue: Variant): Boolean; override;
    function FindParameter(const AName: string; out AValue: Variant): Boolean; override;
  end;

function TLoneHost.Value(const AExpression: string): Variant;
begin
  raise EReportEngine.Create(SRes(@SReportScriptNoReport));
end;

function TLoneHost.FindField(const AName: string; out AValue: Variant): Boolean;
begin
  raise EReportEngine.Create(SRes(@SReportScriptNoReport));
end;

function TLoneHost.FindParameter(const AName: string; out AValue: Variant): Boolean;
begin
  raise EReportEngine.Create(SRes(@SReportScriptNoReport));
end;

function CallScriptFunction(const AFunction: TReportScriptFunction; const AArguments: TArray<Variant>): Variant;
begin
  var Script := TQuickJSReportScript.Create('', TLoneHost.Create, 0, ReportScriptTimeLimit);
  try
    { it may not be registered yet, or be another one than is }
    Script.AddFunction(AFunction);
    Result := Script.Call(AFunction.Name, AArguments);
  finally
    Script.Free;
  end;
end;

function ScriptFunctionProblem(const AFunction: TReportScriptFunction): string;
begin
  Result := '';
  var Script := TQuickJSReportScript.Create('', TLoneHost.Create, 0, ReportScriptTimeLimit);
  try
    try
      Script.AddFunction(AFunction);
    except
      on Error: EReportScript do
        Result := if Error.Line > 1 then Format('%d: %s', [Error.Line - 1, Error.Problem]) else Error.Problem;
    end;
  finally
    Script.Free;
  end;
end;

function NewScriptProbe(const ASource: string; out AMessage: string; out ALine: Integer): TReportScriptProbe;
const
  { what runs outside the functions should be next to nothing }
  LoadLimit = 1000;
begin
  AMessage := '';
  ALine := 0;
  try
    Result := TQuickJSReportScript.Create(ASource, TProbeHost.Create, 0, LoadLimit);
  except
    on Error: EReportScript do
    begin
      AMessage := Error.Problem;
      ALine := Error.Line;
      Result := nil;
    end;
  end;
end;

var
  ReportingScriptResStrings: array[0..5] of TResStringItem;

initialization
  ReportingScriptResStrings[0].Res := @SReportScriptNoField; ReportingScriptResStrings[0].Name := 'SReportScriptNoField';
  ReportingScriptResStrings[1].Res := @SReportScriptNoParameter; ReportingScriptResStrings[1].Name := 'SReportScriptNoParameter';
  ReportingScriptResStrings[2].Res := @SReportScriptOutside; ReportingScriptResStrings[2].Name := 'SReportScriptOutside';
  ReportingScriptResStrings[3].Res := @SReportScriptNoReport; ReportingScriptResStrings[3].Name := 'SReportScriptNoReport';
  ReportingScriptResStrings[4].Res := @SReportScriptNoTable; ReportingScriptResStrings[4].Name := 'SReportScriptNoTable';
  ReportingScriptResStrings[5].Res := @SReportScriptStopped; ReportingScriptResStrings[5].Name := 'SReportScriptStopped';
  RegisterLangStrings('Reporting.Script', ReportingScriptResStrings);
  ReportScriptFactory := NewReportScript;
  ReportScriptProbeFactory := NewScriptProbe;
  ReportScriptFunctionCall := CallScriptFunction;
  ReportScriptFunctionProblem := ScriptFunctionProblem;

finalization
  ReportScriptFunctionProblem := nil;
  ReportScriptFunctionCall := nil;
  ReportScriptProbeFactory := nil;
  ReportScriptFactory := nil;
  UnregisterLangStrings(ReportingScriptResStrings);

end.
