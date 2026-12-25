unit Reporting.Script;

{ A template's script ("script", JavaScript) run by QuickJS. An application that uses this unit runs the scripts of
  its reports; one that does not has no script engine in it, and a template with a script does not print there.

  The script has the language and nothing of the machine: no files, no network, no timers, no modules. What it has of
  the report is value(), which evaluates a report expression: value("Amount"), value("SUM(Amount)"), value("Page").

  Its functions are called by name:
    from an expression   [grade(Score)]   - a function the expressions do not know is the script's
    onBand(name, kind)                     - before a band is printed; false leaves it out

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
  EReportScript = class(EReportEngine);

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
  System.Math;
{$ENDREGION}

resourcestring
  SReportScriptFailed = '리포트 스크립트: %s';

const
  { a TDateTime and a Date, by their parts: the machine's time zone moves nothing }
  DateHelpers =
    '({toDate: function (t) { var u = new Date(Math.round((t - 25569) * 86400000));' +
    ' return new Date(u.getUTCFullYear(), u.getUTCMonth(), u.getUTCDate(), u.getUTCHours(), u.getUTCMinutes(),' +
    ' u.getUTCSeconds(), u.getUTCMilliseconds()); },' +
    ' fromDate: function (v) { return v instanceof Date ? Date.UTC(v.getFullYear(), v.getMonth(), v.getDate(),' +
    ' v.getHours(), v.getMinutes(), v.getSeconds(), v.getMilliseconds()) / 86400000 + 25569 : undefined; }})';

type
  TQuickJSReportScript = class(TReportScript)
  private
    FRuntime: IQuickJSRuntime;
    FContext: IQuickJSContext;
    FValue: TReportScriptValue;
    FKnown: TDictionary<string, Boolean>;
    { calls inside one another share the first one's time }
    FDepth: Integer;
    FToDate: TQuickJSValue;
    FFromDate: TQuickJSValue;
    function TextOf(const AValue: JSValueConst): string;
    function FromScript(const AValue: JSValueConst): Variant;
    { the caller frees it }
    function ToScript(const AValue: Variant): JSValue;
  public
    constructor Create(const ASource: string; const AValue: TReportScriptValue);
    destructor Destroy; override;
    function HasFunction(const AName: string): Boolean; override;
    function Call(const AName: string; const AArguments: TArray<Variant>): Variant; override;
    function CallWith(const AName: string; const ANames: TArray<string>; var AValues: TArray<Variant>): Variant;
      override;
  end;

{ value(expression): no exception of ours may pass through the engine's frames, so it becomes the script's }
function ScriptValue(AContext: PJSContext; AThis: JSValueConst; ACount: Integer; AArguments: PJSValueConst): JSValue;
  cdecl;
begin
  var Script := TQuickJSReportScript(JS_GetContextOpaque(AContext));
  try
    if ACount < 1 then
      Exit(JS_UNDEFINED);
    Result := Script.ToScript(Script.FValue(Script.TextOf(AArguments^)));
  except
    on Error: Exception do
    begin
      Script.FContext.ThrowError(Error.Message);
      Result := JS_EXCEPTION;
    end;
  end;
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
      if Info.Kind <> fkTotal then
        Text.Append('var ').Append(Info.Name).Append(' = function () { return __report("').Append(Info.Name)
          .Append('", ...arguments); };');
    Result := Text.ToString;
  finally
    Text.Free;
  end;
end;

constructor TQuickJSReportScript.Create(const ASource: string; const AValue: TReportScriptValue);
begin
  inherited Create;
  FValue := AValue;
  FKnown := TDictionary<string, Boolean>.Create;

  FRuntime := TQuickJSRuntime.Create;
  if ReportScriptMemoryLimit > 0 then
    FRuntime.SetMemoryLimit(ReportScriptMemoryLimit);
  FRuntime.SetExecutionTimeout(ReportScriptTimeLimit);
  { the language's own objects alone: nothing of the runtime's (files, fetch, timers) is installed }
  FContext := TQuickJSContext.Create(FRuntime);
  JS_SetContextOpaque(FContext.Handle, Self);
  FContext.RegisterFunction('value', ScriptValue, 1);
  FContext.RegisterFunction('__report', ScriptFunction, 1);

  try
    var Helpers := FContext.Eval(DateHelpers, 'dates');
    FToDate := Helpers.GetProperty('toDate');
    FFromDate := Helpers.GetProperty('fromDate');
    FContext.Eval(FunctionsForScripts, 'functions').Free;
    Inc(FDepth);
    try
      FContext.Eval(ASource, 'script').Free;
    finally
      Dec(FDepth);
    end;
  except
    on Error: EQuickJSException do
      raise EReportScript.Create(SRes(@SReportScriptFailed, [Error.Message]));
  end;
end;

destructor TQuickJSReportScript.Destroy;
begin
  { the values before their context, the context before its runtime }
  FToDate.Free;
  FFromDate.Free;
  FContext := nil;
  FRuntime := nil;
  FKnown.Free;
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

function TQuickJSReportScript.HasFunction(const AName: string): Boolean;
begin
  if FKnown.TryGetValue(AName, Result) then
    Exit;

  var Context := FContext.Handle;
  var Utf8Name := UTF8String(AName);
  var Global := JS_GetGlobalObject(Context);
  var Named := JS_GetPropertyStr(Context, Global, PAnsiChar(Utf8Name));
  try
    Result := JS_IsFunction(Context, Named);
  finally
    JS_FreeValue(Context, Named);
    JS_FreeValue(Context, Global);
  end;
  FKnown.Add(AName, Result);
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

  var Utf8Name := UTF8String(AName);
  var Global := JS_GetGlobalObject(Context);
  var Named := JS_GetPropertyStr(Context, Global, PAnsiChar(Utf8Name));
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
    JS_FreeValue(Context, Named);
    JS_FreeValue(Context, Global);
  end;

  if JS_IsException_(Answer) then
    raise EReportScript.Create(SRes(@SReportScriptFailed, [AName + '(): ' + FContext.GetException]));
  try
    Result := FromScript(Answer);
  finally
    JS_FreeValue(Context, Answer);
  end;
end;

function TQuickJSReportScript.CallWith(const AName: string; const ANames: TArray<string>;
  var AValues: TArray<Variant>): Variant;
begin
  var Context := FContext.Handle;
  var Subject := JS_NewObject(Context);
  var Names: TArray<UTF8String>;
  SetLength(Names, Length(ANames));
  for var I := 0 to High(ANames) do
  begin
    Names[I] := UTF8String(ANames[I]);
    { the object takes the value }
    JS_SetPropertyStr(Context, Subject, PAnsiChar(Names[I]), ToScript(AValues[I]));
  end;

  var Utf8Name := UTF8String(AName);
  var Global := JS_GetGlobalObject(Context);
  var Named := JS_GetPropertyStr(Context, Global, PAnsiChar(Utf8Name));
  var Answer: JSValue;
  if FDepth = 0 then
    FRuntime.ResetDeadline;
  Inc(FDepth);
  try
    Answer := JS_Call(Context, Named, JS_UNDEFINED, 1, @Subject);
  finally
    Dec(FDepth);
    JS_FreeValue(Context, Named);
    JS_FreeValue(Context, Global);
  end;

  try
    if JS_IsException_(Answer) then
      raise EReportScript.Create(SRes(@SReportScriptFailed, [AName + '(): ' + FContext.GetException]));
    Result := FromScript(Answer);
    for var I := 0 to High(ANames) do
    begin
      var Left := JS_GetPropertyStr(Context, Subject, PAnsiChar(Names[I]));
      try
        AValues[I] := FromScript(Left);
      finally
        JS_FreeValue(Context, Left);
      end;
    end;
  finally
    JS_FreeValue(Context, Answer);
    JS_FreeValue(Context, Subject);
  end;
end;

function CheckReportScript(const ASource: string; out AMessage: string; out ALine, AColumn: Integer): Boolean;
const
  FileName: UTF8String = 'script';
var
  Handle: PJSContext;

  function TextOf(const AValue: JSValueConst): string;
  begin
    var Text := JS_ToCString(Handle, AValue);
    if Text = nil then
    begin
      JS_FreeValue(Handle, JS_GetException(Handle));
      Exit('');
    end;
    Result := string(UTF8String(Text));
    JS_FreeCString(Handle, Text);
  end;

  function NumberOf(const AError: JSValueConst; AName: PAnsiChar): Integer;
  begin
    Result := 0;
    var Named := JS_GetPropertyStr(Handle, AError, AName);
    if JS_IsException_(Named) then
      JS_FreeValue(Handle, JS_GetException(Handle))
    else if not JS_IsUndefined_(Named) then
    begin
      var Number: Int32 := 0;
      if JS_ToInt32(Handle, @Number, Named) = 0 then
        Result := Number;
    end;
    JS_FreeValue(Handle, Named);
  end;

begin
  AMessage := '';
  ALine := 0;
  AColumn := 0;
  var Runtime: IQuickJSRuntime := TQuickJSRuntime.Create;
  var Context: IQuickJSContext := TQuickJSContext.Create(Runtime);
  Handle := Context.Handle;

  var Source := UTF8String(ASource);
  var Compiled := JS_Eval(Handle, PAnsiChar(Source), NativeUInt(Length(Source)), PAnsiChar(FileName),
    JS_EVAL_TYPE_GLOBAL or JS_EVAL_FLAG_COMPILE_ONLY);
  Result := not JS_IsException_(Compiled);
  if Result then
  begin
    JS_FreeValue(Handle, Compiled);
    Exit;
  end;

  var Error := JS_GetException(Handle);
  try
    AMessage := TextOf(Error);
    if JS_IsObject_(Error) then
    begin
      ALine := NumberOf(Error, 'lineNumber');
      AColumn := NumberOf(Error, 'columnNumber');
      if ALine = 0 then
      begin
        { "    at script:3:14" }
        var Stack := JS_GetPropertyStr(Handle, Error, 'stack');
        var Text := if JS_IsException_(Stack) or JS_IsUndefined_(Stack) then '' else TextOf(Stack);
        JS_FreeValue(Handle, Stack);
        var Found := Pos(string(FileName) + ':', Text);
        if Found > 0 then
        begin
          var Parts := Text.Substring(Found + Length(FileName)).Split([':', ')', #10, ' ']);
          if Length(Parts) > 0 then
            ALine := StrToIntDef(Parts[0], 0);
          if Length(Parts) > 1 then
            AColumn := StrToIntDef(Parts[1], 0);
        end;
      end;
    end;
  finally
    JS_FreeValue(Handle, Error);
  end;
end;

function NewReportScript(const ASource: string; const AValue: TReportScriptValue): TReportScript;
begin
  Result := TQuickJSReportScript.Create(ASource, AValue);
end;

var
  ReportingScriptResStrings: array[0..0] of TResStringItem;

initialization
  ReportingScriptResStrings[0].Res := @SReportScriptFailed; ReportingScriptResStrings[0].Name := 'SReportScriptFailed';
  RegisterLangStrings('Reporting.Script', ReportingScriptResStrings);
  ReportScriptFactory := NewReportScript;

finalization
  ReportScriptFactory := nil;
  UnregisterLangStrings(ReportingScriptResStrings);

end.
