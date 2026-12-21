/// <summary>System.Script.QuickJS.Bridge: a Delphi class made with new in a script, its methods and published
/// properties, and a Delphi object handed to a script.</summary>
unit BridgeTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  TestChk,
  System.Script.QuickJS.Api,
  System.Script.QuickJS.Bridge;
{$ENDREGION}

type
  {$RTTI EXPLICIT METHODS([vcPublic]) PROPERTIES([vcPublished])}
  TCounter = class
  private
    FValue: Integer;
    FName: string;
  public
    constructor Create;
    function Add(AAmount: Integer): Integer;
    function Greet(const AWho: string): string;
  published
    property Value: Integer read FValue write FValue;
    property Name: string read FName write FName;
  end;

  TBridgeTests = class(TTestCase)
  private
    FRuntime: PJSRuntime;
    FContext: PJSContext;
    function Eval(const AScript: string): string;
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure New_MethodsAndProperties;
    procedure CamelCaseAlias;
    procedure WrappedObject_SharedWithDelphi;
    procedure DelphiException_IsScriptError;
  end;

implementation

constructor TCounter.Create;
begin
  inherited Create;
  FName := 'counter';
end;

function TCounter.Add(AAmount: Integer): Integer;
begin
  if AAmount < 0 then
    raise EArgumentException.Create('negative');
  Inc(FValue, AAmount);
  Result := FValue;
end;

function TCounter.Greet(const AWho: string): string;
begin
  Result := '안녕 ' + AWho;
end;

procedure TBridgeTests.SetUp;
begin
  FRuntime := JS_NewRuntime;
  FContext := JS_NewContext(FRuntime);
  TQuickJSBridge.RegisterClass(FRuntime, TCounter);
  TQuickJSBridge.InstallClass(FContext, TCounter);
end;

procedure TBridgeTests.TearDown;
begin
  TQuickJSBridge.ForgetContext(FContext);
  JS_FreeContext(FContext);
  TQuickJSBridge.ForgetRuntime(FRuntime);
  JS_FreeRuntime(FRuntime);
end;

{ the script's value as text; an exception as 'error: ' and its message }
function TBridgeTests.Eval(const AScript: string): string;
begin
  var Utf8 := UTF8String(AScript);
  var Value := JS_Eval(FContext, PAnsiChar(Utf8), NativeUInt(Length(Utf8)), 'test.js', JS_EVAL_TYPE_GLOBAL);
  var Failed := JS_IsException_(Value);
  var Shown := Value;
  var Prefix := '';
  if Failed then
  begin
    Shown := JS_GetException(FContext);
    Prefix := 'error: ';
  end;
  try
    var Text := JS_ToCString(FContext, Shown);
    try
      Result := Prefix + string(UTF8String(Text));
    finally
      JS_FreeCString(FContext, Text);
    end;
  finally
    if Failed then
      JS_FreeValue(FContext, Shown);
    JS_FreeValue(FContext, Value);
  end;
end;

procedure TBridgeTests.New_MethodsAndProperties;
begin
  Chk.AreEqual('5', Eval('var c = new TCounter(); c.Add(2); c.Add(3)'), 'a public method');
  Chk.AreEqual('5', Eval('c.Value'), 'a published property');
  Chk.AreEqual('9', Eval('c.Value = 9; c.Value'), 'and written');
  Chk.AreEqual('counter', Eval('c.Name'), 'the constructor ran');
  Chk.AreEqual('안녕 세계', Eval('c.Greet("세계")'), 'strings both ways in UTF-8');
end;

procedure TBridgeTests.CamelCaseAlias;
begin
  Chk.AreEqual('4', Eval('var d = new TCounter(); d.add(4)'), 'add as well as Add');
end;

procedure TBridgeTests.WrappedObject_SharedWithDelphi;
begin
  var Counter := TCounter.Create;
  try
    Counter.Value := 10;
    var Global := JS_GetGlobalObject(FContext);
    JS_SetPropertyStr(FContext, Global, 'shared', TQuickJSBridge.WrapObject(FContext, Counter));
    JS_FreeValue(FContext, Global);
    Chk.AreEqual('11', Eval('shared.Add(1)'));
    Chk.AreEqual(11, Counter.Value, 'the script changed the Delphi object itself');
    TQuickJSBridge.InvalidateInstance(Counter);
    Chk.Contains(Eval('shared.Add(1)'), 'error: ', 'a freed object refuses instead of crashing');
  finally
    Counter.Free;
  end;
end;

procedure TBridgeTests.DelphiException_IsScriptError;
begin
  Chk.Contains(Eval('new TCounter().Add(-1)'), 'negative', 'a Delphi exception reaches the script as an error');
  Chk.AreEqual('caught', Eval('try { new TCounter().Add(-1); "no" } catch (e) { "caught" }'));
end;

initialization
  RegisterTest(TBridgeTests);

end.
