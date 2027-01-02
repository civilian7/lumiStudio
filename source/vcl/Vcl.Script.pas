/// <summary>
///   TFormScript - JavaScript (QuickJS, the script package) over its form: the form is <c>form</c> and every
///   component of the form is there by its name, with its published properties, its public methods and its events.
/// </summary>
/// <remarks>
///   <code lang="javascript">
///   edtName.Text = '홍길동';
///   btnSave.Enabled = edtName.Text !== '';
///   btnSave.OnClick = function (sender) {
///     if (host.confirm(edtName.Text + ' 저장할까요?'))
///       lblStatus.Caption = '저장함';
///   };
///   form.Caption = '주문';
///   console.log('ready', form.Width);
///   </code>
///   <para>Names are Delphi's: <c>Caption</c>, <c>Text</c>, <c>OnClick</c>; a method answers to its first letter in
///   lower case as well (<c>btnSave.click()</c>). <c>host</c> gives <c>log</c>, <c>showMessage</c> and
///   <c>confirm</c>; <c>console.log</c>/<c>warn</c>/<c>error</c> go to <c>host.log</c> (OnLog).</para>
///   <para>Note: the script's state lives until <see cref="TFormScript.Reset"/> (or the component goes): an
///   event a script set keeps calling its function, and <see cref="TFormScript.Eval"/> and
///   <see cref="TFormScript.Call"/> run in the same globals. Reset gives the events back as they were before.</para>
///   <para>Note: the components are the ones the form holds when the script starts; one made later is not there by
///   name. A component that goes while the script lives is let go of: a script that still reaches for it gets an
///   error, not a crash.</para>
///   <para>Note: it runs on the main thread, as the form does. <see cref="TFormScript.TimeLimit"/> stops Run, Eval and
///   Call, and each call of a function the script set on an event, so a loop that does not end does not hang the
///   program; an event fired inside Run, Eval or Call has what is left of that one's time.</para>
/// </remarks>
unit Vcl.Script;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  System.Script.QuickJS.Api;
{$ENDREGION}

type
  /// <summary>Raised when a script fails and no <see cref="TFormScript.OnError"/> takes it.</summary>
  EFormScriptError = class(Exception);

  TFormScriptMessageEvent = procedure(Sender: TObject; const AText: string) of object;

  TFormScript = class;

  {$RTTI EXPLICIT METHODS([vcPublic]) PROPERTIES([vcPublished])}
  /// <summary>The script's <c>host</c>: what a form script may do beyond its form.</summary>
  TFormScriptHost = class
  private
    FScript: TFormScript;
  public
    constructor Create(AScript: TFormScript);
    /// <summary>Hands AText to OnLog.</summary>
    procedure Log(const AText: string);
    procedure ShowMessage(const AText: string);
    /// <summary>Asks yes or no.</summary>
    function Confirm(const AText: string): Boolean;
  end;

  /// <summary>Runs JavaScript over the form that owns it (unit remarks).</summary>
  TFormScript = class(TComponent)
  private
    FScript: TStrings;
    FAutoRun: Boolean;
    FTimeLimit: Cardinal;
    FMemoryLimit: Cardinal;
    FRuntime: PJSRuntime;
    FContext: PJSContext;
    FHost: TFormScriptHost;
    FDeadline: UInt64;
    FLastError: string;
    FLastErrorLine: Integer;
    FFileName: string;
    FTarget: TComponent;
    FObjects: TStringList;
    FOnError: TFormScriptMessageEvent;
    FOnLog: TFormScriptMessageEvent;
    function GetRunning: Boolean;
    procedure SetScript(const AValue: TStrings);
    procedure Open;
    procedure Expose(const AName: string; AInstance: TObject);
    function Evaluate(const ACode, AFileName: string): string;
    function Finish(AValue: JSValue): string;
    procedure Fail(const AMessage: string);
    procedure SetTarget(AValue: TComponent);
    { what an exception's stack says: the line of the script's own file it came from; 0 none }
    function LineInStack(AThrown: JSValue): Integer;
  protected
    procedure Loaded; override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>Runs Script in new globals (Reset first).</summary>
    procedure Run;
    /// <summary>Runs ACode in the script's globals (starting them if there are none) and gives its value as text
    /// ('' for undefined).</summary>
    function Eval(const ACode: string): string;
    /// <summary>Calls the script's global function AFunction with AArgs and gives its value as text.</summary>
    function Call(const AFunction: string; const AArgs: array of TValue): string;
    /// <summary>Lets go of the script's globals: the events it set are given back as they were.</summary>
    procedure Reset;
    { Puts AInstance into the script's globals as AName, its public methods and published properties there; the caller
      frees it, after Reset. For a script that is not running yet: raises once its globals are there }
    procedure AddObject(const AName: string; AInstance: TObject);
    { The form (or frame, data module) the script runs over; the owner when none was set. Setting it resets the script }
    property Target: TComponent read FTarget write SetTarget;
    { The name the script's code has in its errors (an Error's stack); '' the component's name and .js }
    property FileName: string read FFileName write FFileName;
    { The line of FileName that LastError came from; 0 when it is not known }
    property LastErrorLine: Integer read FLastErrorLine;
    /// <summary>The script's globals are there (Run, Eval or Call made them; Reset ends them).</summary>
    property Running: Boolean read GetRunning;
    /// <summary>The last failure's message; '' after one that succeeded.</summary>
    property LastError: string read FLastError;
  published
    /// <summary>The script Run runs.</summary>
    property Script: TStrings read FScript write SetScript;
    /// <summary>Run when the form has loaded (not in the designer).</summary>
    property AutoRun: Boolean read FAutoRun write FAutoRun default False;
    /// <summary>Milliseconds one Run, Eval or Call may take; 0 for no limit. Not the functions the script set on
    /// events: those run when the event comes, past this component.</summary>
    property TimeLimit: Cardinal read FTimeLimit write FTimeLimit default 5000;
    /// <summary>Megabytes the script may hold; 0 for no limit.</summary>
    property MemoryLimit: Cardinal read FMemoryLimit write FMemoryLimit default 64;
    /// <summary>A script failed; without it the failure raises EFormScriptError.</summary>
    property OnError: TFormScriptMessageEvent read FOnError write FOnError;
    /// <summary>host.log and console.log.</summary>
    property OnLog: TFormScriptMessageEvent read FOnLog write FOnLog;
  end;

implementation

{$REGION 'uses'}
uses
  System.UITypes,
  System.Lang,
  Vcl.Dialogs,
  System.Script.QuickJS.Bridge,
  System.Script.QuickJS.Events;
{$ENDREGION}

resourcestring
  SFormScriptRuntimeFailed = '자바스크립트 런타임을 만들지 못했습니다 (lumiquickjs.dll 확인)';
  SFormScriptContextFailed = '자바스크립트 컨텍스트를 만들지 못했습니다';
  SFormScriptNoFunction = '스크립트에 함수 %s 가 없습니다';
  SFormScriptUnknownError = '스크립트 실행 중 알 수 없는 오류';
  SFormScriptIsRunning = '스크립트가 실행 중일 때는 더할 수 없습니다: %s';

var
  GResStrings: array[0..4] of TResStringItem;

const
  { console over host.log: the arguments joined as console.log does }
  CPrelude =
    'globalThis.console = (function () {' +
    '  function line(args) { return Array.prototype.map.call(args, function (a) {' +
    '    return typeof a === "object" && a !== null ? JSON.stringify(a) : String(a); }).join(" "); }' +
    '  return { log: function () { host.log(line(arguments)); },' +
    '    info: function () { host.log(line(arguments)); },' +
    '    warn: function () { host.log("warn: " + line(arguments)); },' +
    '    error: function () { host.log("error: " + line(arguments)); } };' +
    '})();';

{ the runtime's interrupt check: past the deadline (0: none set, TimeLimit 0) the script stops with an exception }
function DeadlineHandler(ACtx: PJSContext; AOpaque: Pointer): Integer; cdecl;
begin
  var Deadline := PUInt64(AOpaque)^;
  if (Deadline <> 0) and (TThread.GetTickCount64 >= Deadline) then
    Result := 1
  else
    Result := 0;
end;

{ TFormScriptHost }

constructor TFormScriptHost.Create(AScript: TFormScript);
begin
  inherited Create;
  FScript := AScript;
end;

procedure TFormScriptHost.Log(const AText: string);
begin
  if Assigned(FScript.FOnLog) then
    FScript.FOnLog(FScript, AText);
end;

procedure TFormScriptHost.ShowMessage(const AText: string);
begin
  Vcl.Dialogs.ShowMessage(AText);
end;

function TFormScriptHost.Confirm(const AText: string): Boolean;
begin
  Result := MessageDlg(AText, mtConfirmation, [mbYes, mbNo], 0) = mrYes;
end;

{ TFormScript }

constructor TFormScript.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FScript := TStringList.Create;
  FObjects := TStringList.Create;
  FTarget := AOwner;
  FTimeLimit := 5000;
  FMemoryLimit := 64;
  FHost := TFormScriptHost.Create(Self);
end;

destructor TFormScript.Destroy;
begin
  Reset;
  FHost.Free;
  FObjects.Free;
  FScript.Free;
  inherited Destroy;
end;

function TFormScript.GetRunning: Boolean;
begin
  Result := FContext <> nil;
end;

procedure TFormScript.SetScript(const AValue: TStrings);
begin
  FScript.Assign(AValue);
end;

procedure TFormScript.Loaded;
begin
  inherited Loaded;
  if FAutoRun and not (csDesigning in ComponentState) then
    Run;
end;

procedure TFormScript.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited Notification(AComponent, AOperation);
  { a component of the form goes while the script lives: its wrapper refuses from now on }
  if (AOperation = opRemove) and (FContext <> nil) then
    TQuickJSBridge.InvalidateInstance(AComponent);
  if (AOperation = opRemove) and (AComponent = FTarget) then
    FTarget := nil;
end;

procedure TFormScript.SetTarget(AValue: TComponent);
begin
  if AValue = FTarget then
    Exit;
  Reset;
  if Assigned(FTarget) and (FTarget <> Owner) then
    FTarget.RemoveFreeNotification(Self);
  FTarget := AValue;
  if Assigned(FTarget) and (FTarget <> Owner) then
    FTarget.FreeNotification(Self);
end;

procedure TFormScript.AddObject(const AName: string; AInstance: TObject);
begin
  if FContext <> nil then
    raise EFormScriptError.Create(SRes(@SFormScriptIsRunning, [AName]));
  FObjects.AddObject(AName, AInstance);
end;

procedure TFormScript.Expose(const AName: string; AInstance: TObject);
begin
  var Global := JS_GetGlobalObject(FContext);
  try
    { a name the language has already (a component called JSON or Math) is left to the language }
    var Utf8Name := UTF8String(AName);
    var Existing := JS_GetPropertyStr(FContext, Global, PAnsiChar(Utf8Name));
    var Taken := not JS_IsUndefined_(Existing);
    JS_FreeValue(FContext, Existing);
    if not Taken then
      JS_SetPropertyStr(FContext, Global, PAnsiChar(Utf8Name), TQuickJSBridge.WrapObject(FContext, AInstance));
  finally
    JS_FreeValue(FContext, Global);
  end;
end;

procedure TFormScript.Open;
begin
  if FContext <> nil then
    Exit;
  FRuntime := JS_NewRuntime;
  if FRuntime = nil then
    raise EFormScriptError.Create(SRes(@SFormScriptRuntimeFailed));
  JS_SetInterruptHandler(FRuntime, DeadlineHandler, @FDeadline);
  if FMemoryLimit > 0 then
    JS_SetMemoryLimit(FRuntime, NativeUInt(FMemoryLimit) * 1024 * 1024);
  FContext := JS_NewContext(FRuntime);
  if FContext = nil then
  begin
    JS_FreeRuntime(FRuntime);
    FRuntime := nil;
    raise EFormScriptError.Create(SRes(@SFormScriptContextFailed));
  end;

  { an event's function runs when the control fires it, outside Run, Eval and Call: its own deadline, unless one runs }
  var Script := Self;
  TQuickJSEventManager.SetCallRunner(FContext,
    procedure(const ACall: TProc)
    begin
      var Outer := Script.FDeadline;
      if (Outer = 0) and (Script.FTimeLimit > 0) then
        Script.FDeadline := TThread.GetTickCount64 + Script.FTimeLimit;
      try
        ACall();
      finally
        Script.FDeadline := Outer;
      end;
    end);

  Expose('host', FHost);
  for var I := 0 to FObjects.Count - 1 do
    Expose(FObjects[I], FObjects.Objects[I]);
  if FTarget <> nil then
  begin
    Expose('form', FTarget);
    if FTarget.Name <> '' then
      Expose(FTarget.Name, FTarget);
    for var I := 0 to FTarget.ComponentCount - 1 do
    begin
      var Component := FTarget.Components[I];
      if (Component = Self) or (Component.Name = '') then
        Continue;
      Expose(Component.Name, Component);
      { the owner tells of its own }
      if FTarget <> Owner then
        Component.FreeNotification(Self);
    end;
  end;
  Evaluate(CPrelude, 'prelude.js');
end;

procedure TFormScript.Reset;
begin
  if FContext = nil then
    Exit;
  { the events the script set go back before the context they call into does }
  TQuickJSBridge.ForgetContext(FContext);
  JS_FreeContext(FContext);
  FContext := nil;
  TQuickJSBridge.ForgetRuntime(FRuntime);
  JS_FreeRuntime(FRuntime);
  FRuntime := nil;
end;

procedure TFormScript.Fail(const AMessage: string);
begin
  FLastError := AMessage;
  if Assigned(FOnError) then
    FOnError(Self, AMessage)
  else
    raise EFormScriptError.Create(AMessage);
end;

function TFormScript.LineInStack(AThrown: JSValue): Integer;
begin
  Result := 0;
  if not JS_IsObject_(AThrown) then
    Exit;
  var Value := JS_GetPropertyStr(FContext, AThrown, 'stack');
  try
    if not JS_IsString(Value) then
      Exit;
    var Text := JS_ToCString(FContext, Value);
    if Text = nil then
      Exit;
    var Stack := '';
    try
      Stack := string(UTF8String(Text));
    finally
      JS_FreeCString(FContext, Text);
    end;
    { "    at add (order.js:12:7)", the innermost first }
    var Mark := (if FFileName <> '' then FFileName else Name + '.js') + ':';
    var At := Pos(Mark, Stack);
    if At = 0 then
      Exit;
    Inc(At, Length(Mark));
    while (At <= Length(Stack)) and CharInSet(Stack[At], ['0'..'9']) do
    begin
      Result := Result * 10 + Ord(Stack[At]) - Ord('0');
      Inc(At);
    end;
  finally
    JS_FreeValue(FContext, Value);
  end;
end;

{ AValue's text, freed; an exception's message raised as EFormScriptError. Promise jobs the run queued run here. }
function TFormScript.Finish(AValue: JSValue): string;
begin
  try
    if JS_IsException_(AValue) then
    begin
      var Thrown := JS_GetException(FContext);
      try
        var Text := JS_ToCString(FContext, Thrown);
        var MessageText := SRes(@SFormScriptUnknownError);
        if Text <> nil then
        try
          MessageText := string(UTF8String(Text));
        finally
          JS_FreeCString(FContext, Text);
        end;
        FLastErrorLine := LineInStack(Thrown);
        raise EFormScriptError.Create(MessageText);
      finally
        JS_FreeValue(FContext, Thrown);
      end;
    end;
    Result := '';
    if not JS_IsUndefined_(AValue) then
    begin
      var Text := JS_ToCString(FContext, AValue);
      if Text <> nil then
      try
        Result := string(UTF8String(Text));
      finally
        JS_FreeCString(FContext, Text);
      end;
    end;
  finally
    JS_FreeValue(FContext, AValue);
  end;
  var JobContext: PJSContext;
  while JS_ExecutePendingJob(FRuntime, @JobContext) > 0 do;
end;

function TFormScript.Evaluate(const ACode, AFileName: string): string;
begin
  var Utf8 := UTF8String(ACode);
  var Utf8File := UTF8String(AFileName);
  { one inside another has what is left of the outer one's time }
  var Outer := FDeadline;
  if (Outer = 0) and (FTimeLimit > 0) then
    FDeadline := TThread.GetTickCount64 + FTimeLimit;
  try
    Result := Finish(JS_Eval(FContext, PAnsiChar(Utf8), NativeUInt(Length(Utf8)), PAnsiChar(Utf8File),
      JS_EVAL_TYPE_GLOBAL));
  finally
    FDeadline := Outer;
  end;
end;

procedure TFormScript.Run;
begin
  Reset;
  Eval(FScript.Text);
end;

function TFormScript.Eval(const ACode: string): string;
begin
  Result := '';
  FLastErrorLine := 0;
  try
    Open;
    Result := Evaluate(ACode, if FFileName <> '' then FFileName else Name + '.js');
    FLastError := '';
  except
    on E: EFormScriptError do
      Fail(E.Message);
  end;
end;

function TFormScript.Call(const AFunction: string; const AArgs: array of TValue): string;
begin
  Result := '';
  FLastErrorLine := 0;
  try
    Open;
    var Global := JS_GetGlobalObject(FContext);
    try
      var Utf8Name := UTF8String(AFunction);
      var Func := JS_GetPropertyStr(FContext, Global, PAnsiChar(Utf8Name));
      try
        if not JS_IsFunction(FContext, Func) then
          raise EFormScriptError.Create(SRes(@SFormScriptNoFunction, [AFunction]));
        var Args: TArray<JSValue>;
        SetLength(Args, Length(AArgs));
        for var I := 0 to High(AArgs) do
          Args[I] := TQuickJSBridge.DelphiToJS(FContext, AArgs[I]);
        try
          var Outer := FDeadline;
          if (Outer = 0) and (FTimeLimit > 0) then
            FDeadline := TThread.GetTickCount64 + FTimeLimit;
          try
            if Length(Args) = 0 then
              Result := Finish(JS_Call(FContext, Func, Global, 0, nil))
            else
              Result := Finish(JS_Call(FContext, Func, Global, Length(Args), @Args[0]));
          finally
            FDeadline := Outer;
          end;
        finally
          for var Arg in Args do
            JS_FreeValue(FContext, Arg);
        end;
      finally
        JS_FreeValue(FContext, Func);
      end;
    finally
      JS_FreeValue(FContext, Global);
    end;
    FLastError := '';
  except
    on E: EFormScriptError do
      Fail(E.Message);
  end;
end;

initialization
  GResStrings[0].Res := @SFormScriptRuntimeFailed; GResStrings[0].Name := 'SFormScriptRuntimeFailed';
  GResStrings[1].Res := @SFormScriptContextFailed; GResStrings[1].Name := 'SFormScriptContextFailed';
  GResStrings[2].Res := @SFormScriptNoFunction; GResStrings[2].Name := 'SFormScriptNoFunction';
  GResStrings[3].Res := @SFormScriptUnknownError; GResStrings[3].Name := 'SFormScriptUnknownError';
  GResStrings[4].Res := @SFormScriptIsRunning; GResStrings[4].Name := 'SFormScriptIsRunning';
  RegisterLangStrings('Vcl.Script', GResStrings);

finalization
  UnregisterLangStrings(GResStrings);

end.
