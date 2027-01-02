(* Tests of a form written in JavaScript, in files that are the project's ("testScripts" in .lumiproj): what a person does
  on it and what is to come of it. A change in a script needs no build.

    // OrderForm.test.js
    useForm('TOrderForm');

    test('a line is added up', () => {
      edtQty.Text = '3';
      btnAdd.click();
      Check.Equal('3,000', lblSum.Caption);
      Eventually(() => lblState.Caption === 'saved');
    });

  The test program uses LumiTests and this unit; the forms of the project's folders ("paths") are found by their class
  name. Each test has a form made anew, shown, with its components there by name (TFormScript: Vcl.Script); the file is
  read again for each test, so its variables are new too. Outside test() there is no form.

  In a script: test(name, function) - without a function it is not written yet, told as ignored -, useForm(class name), Check.Equal, NotEqual, Near, IsTrue, IsFalse, Contains, Raises
  and Fail (the expected value first; a number is not a text: 3 is not '3'), Eventually(function, milliseconds = 5000,
  message) - true by then, while the application handles its messages - and console.log.

  A modal window is answered before the click that opens it (Testing.Modal says more):

    Modal.Answer('Delete the order?', 'yes');
    Modal.Answer('TCustomerDialog', dialog => { dialog.edtName.Text = 'Kim'; dialog.btnOk.click(); });
    Modal.AnswerFile('C:\\orders\\1.csv');
    btnImport.click();

  A window without an answer fails the test at once. *)
unit Testing.Scripts;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Vcl.Forms;
{$ENDREGION}

type
  { makes the form for one test; the test frees it }
  TScriptFormMaker = reference to function: TForm;

{ How the form of a class is made for a script, where Create(nil) is not enough: a data module first, a constructor with
  parameters. AClassName as in useForm. The last call for a class counts }
procedure RegisterScriptForm(const AClassName: string; const AMaker: TScriptFormMaker);

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  Winapi.Windows,
  Vcl.Base.Controls,
  Vcl.Script,
  fpcunit,
  Testing.Cases,
  Testing.Checks,
  Testing.Modal;
{$ENDREGION}

const
  { a script that does not end }
  TestLimit = 60000;

  { what a script has besides its form. Every check tells the line of the script it stands on, from the stack }
  Prelude =
    '(function (g) {'#10 +
    '  const tests = [];'#10 +
    '  const Failure = class extends Error {};'#10 +
    '  function lineOf(stack) {'#10 +
    '    for (const line of String(stack || "").split("\n")) {'#10 +
    '      const at = line.lastIndexOf(__side.fileName() + ":");'#10 +
    '      if (at >= 0) return parseInt(line.substring(at + __side.fileName().length + 1), 10) || 0;'#10 +
    '    }'#10 +
    '    return 0;'#10 +
    '  }'#10 +
    '  function here() { return lineOf(new Error().stack); }'#10 +
    '  function show(value) {'#10 +
    '    if (typeof value === "string") return JSON.stringify(value);'#10 +
    '    if (typeof value === "function") return "a function";'#10 +
    '    if (typeof value === "object" && value !== null) {'#10 +
    '      try { return JSON.stringify(value); } catch (e) { return String(value); }'#10 +
    '    }'#10 +
    '    return Object.is(value, -0) ? "0" : String(value);'#10 +
    '  }'#10 +
    '  function same(a, b) {'#10 +
    '    if (a === b || (a !== a && b !== b)) return true;'#10 +
    '    if (typeof a !== "object" || typeof b !== "object" || a === null || b === null) return false;'#10 +
    '    const plain = x => Array.isArray(x) || Object.getPrototypeOf(x) === Object.prototype;'#10 +
    '    if (!plain(a) || !plain(b) || Array.isArray(a) !== Array.isArray(b)) return false;'#10 +
    '    const keys = Object.keys(a);'#10 +
    '    return keys.length === Object.keys(b).length && keys.every(k => Object.hasOwn(b, k) && same(a[k], b[k]));'#10 +
    '  }'#10 +
    '  function fail(text, message) {'#10 +
    '    __side.failed(text, message === undefined ? "" : String(message), here());'#10 +
    '    throw new Failure(text);'#10 +
    '  }'#10 +
    '  function wrong(expected, actual, message) {'#10 +
    '    const texts = typeof expected === "string" && typeof actual === "string";'#10 +
    '    __side.differs(texts ? expected : show(expected), texts ? actual : show(actual), texts,'#10 +
    '      message === undefined ? "" : String(message), here());'#10 +
    '    throw new Failure("not equal");'#10 +
    '  }'#10 +
    '  g.Check = Object.freeze({'#10 +
    '    Equal(expected, actual, message) { __side.counted(); if (!same(expected, actual)) wrong(expected, actual, message); },'#10 +
    '    NotEqual(unexpected, actual, message) {'#10 +
    '      __side.counted(); if (same(unexpected, actual)) fail("both are " + show(actual), message);'#10 +
    '    },'#10 +
    '    Near(expected, actual, delta, message) {'#10 +
    '      __side.counted();'#10 +
    '      if (!(Math.abs(expected - actual) <= delta))'#10 +
    '        fail("expected " + show(expected) + " within " + show(delta) + " but was " + show(actual), message);'#10 +
    '    },'#10 +
    '    IsTrue(condition, message) { __side.counted(); if (condition !== true) fail("expected true but was " + show(condition), message); },'#10 +
    '    IsFalse(condition, message) { __side.counted(); if (condition !== false) fail("expected false but was " + show(condition), message); },'#10 +
    '    Contains(part, text, message) {'#10 +
    '      __side.counted(); if (!String(text).includes(part)) fail(show(part) + " is not in " + show(text), message);'#10 +
    '    },'#10 +
    '    Raises(action, part, message) {'#10 +
    '      __side.counted();'#10 +
    '      let raised;'#10 +
    '      try { action(); } catch (e) { if (e instanceof Failure) throw e; raised = e; }'#10 +
    '      if (raised === undefined) fail("no exception", message);'#10 +
    '      if (part !== undefined && !String(raised).includes(part)) fail("the exception is " + show(String(raised)) + ", without " + show(part), message);'#10 +
    '    },'#10 +
    '    Fail(message) { __side.counted(); fail(message === undefined ? "failed" : String(message)); }'#10 +
    '  });'#10 +
    '  g.Eventually = function (condition, milliseconds = 5000, message) {'#10 +
    '    __side.counted();'#10 +
    '    const end = __side.ticks() + milliseconds;'#10 +
    '    while (!condition()) {'#10 +
    '      if (__side.ticks() >= end) fail("not within " + milliseconds + " ms: " + condition, message);'#10 +
    '      __side.pump();'#10 +
    '      if (__side.modalFailed()) throw new Failure("a window");'#10 +
    '    }'#10 +
    '  };'#10 +
    '  function part(form) {'#10 +
    '    return new Proxy(form, {'#10 +
    '      get(target, name) {'#10 +
    '        const found = typeof name === "string" ? __side.part(target, name) : null;'#10 +
    '        if (found) return found;'#10 +
    '        if (!(name in target)) {'#10 +
    '          if (typeof name === "symbol" || name === "then" || name === "toJSON") return undefined;'#10 +
    '          throw new ReferenceError(name + " is not on the window");'#10 +
    '        }'#10 +
    '        const value = target[name];'#10 +
    '        return typeof value === "function" ? value.bind(target) : value;'#10 +
    '      },'#10 +
    '      set(target, name, value) {'#10 +
    '        if (!(name in target)) throw new ReferenceError(name + " is not on the window");'#10 +
    '        target[name] = value; return true;'#10 +
    '      }'#10 +
    '    });'#10 +
    '  }'#10 +
    '  const answers = [];'#10 +
    '  g.Modal = Object.freeze({'#10 +
    '    Answer(which, how) {'#10 +
    '      if (typeof how === "function") __side.answerBy(String(which), answers.push(how) - 1, here());'#10 +
    '      else if (!__side.answer(String(which), String(how), here()))'#10 +
    '        throw new TypeError("Modal.Answer: " + show(how) + " is no button: ok, cancel, yes, no, retry, abort, ignore, close, all, a number or a function");'#10 +
    '    },'#10 +
    '    AnswerFile(files) { __side.answerFile([].concat(files || []).join("\n"), here()); }'#10 +
    '  });'#10 +
    '  const told = e => { if (!(e instanceof Failure) && !__side.modalFailed()) __side.raised(String(e), lineOf(e && e.stack)); };'#10 +
    '  g.__answer = function (index, form) { try { answers[index](part(form)); } catch (e) { told(e); } };'#10 +
    '  g.__here = here;'#10 +
    '  g.useForm = function (name) { __side.useForm(String(name)); };'#10 +
    '  g.test = function (name, body) {'#10 +
    '    if (body !== undefined && typeof body !== "function") throw new TypeError("test(name, function): that is no function");'#10 +
    '    tests.push(body);'#10 +
    '    __side.found(String(name), here(), body === undefined);'#10 +
    '  };'#10 +
    '  g.__run = function (index) {'#10 +
    '    try {'#10 +
    '      const result = tests[index]();'#10 +
    '      if (result && typeof result.then === "function")'#10 +
    '        throw new TypeError("an async test is not waited for: use Eventually");'#10 +
    '    } catch (e) { told(e); }'#10 +
    '  };'#10 +
    '})(globalThis);';

type
  TScriptFile = class;

  TScriptTest = class(TSourceTest)
  private
    FFile: TScriptFile;
    FIndex: Integer;
    { why it cannot run; '' it can }
    FProblem: string;
    FIsToDo: Boolean;
  protected
    procedure RunBare; override;
  end;

  {$RTTI EXPLICIT METHODS([vcPublic])}
  { what the prelude calls: __side }
  TScriptSide = class
  private
    FFile: TScriptFile;
    { the tests are looked for, not run }
    FIsListing: Boolean;
    FScript: TFormScript;
    { a window had no answer, or a wrong one: told already, and what comes of it is not told again }
    FModalFailed: Boolean;
    { the line of the script's last answer }
    FAnswerLine: Integer;
    procedure TellModal(const AText: string);
    procedure Add(AFailure: TFailure; const AMessage: string; ALine: Integer);
  public
    constructor Create(AFile: TScriptFile; AIsListing: Boolean);
    function FileName: string;
    procedure Found(const AName: string; ALine: Integer; AIsToDo: Boolean);
    procedure UseForm(const AName: string);
    procedure Counted;
    procedure Failed(const AText, AMessage: string; ALine: Integer);
    procedure Differs(const AExpected, AActual: string; AAreTexts: Boolean; const AMessage: string; ALine: Integer);
    procedure Raised(const AText: string; ALine: Integer);
    function Ticks: Double;
    procedure Pump;
    { Modal's }
    function Answer(const AWhich, AResult: string; ALine: Integer): Boolean;
    procedure AnswerBy(const AWhich: string; AIndex, ALine: Integer);
    { one in a line; '' cancels }
    procedure AnswerFile(const AFiles: string; ALine: Integer);
    function ModalFailed: Boolean;
    { the component of AForm with exactly this name; nil none }
    function Part(AForm: TObject; const AName: string): TObject;
  end;
  {$RTTI INHERIT}

  TScriptFile = class
  private
    FPath, FFormName: string;
    FTests: TObjectList<TScriptTest>;
    procedure Log(Sender: TObject; const AText: string);
    function AddTest(const AName: string; ALine: Integer): TScriptTest;
    { reads the file into AScript, which has its form or none }
    procedure Load(AScript: TFormScript; ASide: TScriptSide);
    function NewForm: TForm;
    procedure Run(AIndex: Integer);
  public
    constructor Create(const APath: string);
    destructor Destroy; override;
  end;

var
  Files: TObjectList<TScriptFile>;
  Makers: TDictionary<string, TScriptFormMaker>;

procedure RegisterScriptForm(const AClassName: string; const AMaker: TScriptFormMaker);
begin
  if Makers = nil then
    Makers := TDictionary<string, TScriptFormMaker>.Create;
  Makers.AddOrSetValue(LowerCase(AClassName), AMaker);
end;

{ TScriptSide }

constructor TScriptSide.Create(AFile: TScriptFile; AIsListing: Boolean);
begin
  inherited Create;
  FFile := AFile;
  FIsListing := AIsListing;
end;

function TScriptSide.FileName: string;
begin
  Result := ExtractFileName(FFile.FPath);
end;

procedure TScriptSide.Found(const AName: string; ALine: Integer; AIsToDo: Boolean);
begin
  if not FIsListing then
    Exit;
  var Problem := '';
  if Trim(AName) = '' then
    Problem := 'the test has no name';
  for var Known in FFile.FTests do
    if SameText(Known.TestName, AName) then
      Problem := 'two tests of the file have this name';
  var Test := FFile.AddTest(AName, ALine);
  Test.FIndex := FFile.FTests.Count - 1;
  Test.FProblem := Problem;
  Test.FIsToDo := AIsToDo;
end;

procedure TScriptSide.UseForm(const AName: string);
begin
  FFile.FFormName := AName;
end;

procedure TScriptSide.Counted;
begin
  TTestNotes.CountCheck;
end;

procedure TScriptSide.Add(AFailure: TFailure; const AMessage: string; ALine: Integer);
begin
  if AMessage <> '' then
    AFailure.Text := AMessage + ': ' + AFailure.Text;
  AFailure.FileName := FFile.FPath;
  AFailure.Line := ALine;
  TTestNotes.Add(AFailure);
end;

procedure TScriptSide.Failed(const AText, AMessage: string; ALine: Integer);
begin
  var Failure := Default(TFailure);
  Failure.Text := AText;
  Add(Failure, AMessage, ALine);
end;

procedure TScriptSide.Differs(const AExpected, AActual: string; AAreTexts: Boolean; const AMessage: string; ALine: Integer);
begin
  var Failure := Default(TFailure);
  Failure.Expected := AExpected;
  Failure.Actual := AActual;
  Failure.HasValues := True;
  Failure.IsText := AAreTexts;
  Failure.Text := if AAreTexts then TextDifference(AExpected, AActual) else Format('expected %s but was %s', [AExpected, AActual]);
  Add(Failure, AMessage, ALine);
end;

procedure TScriptSide.Raised(const AText: string; ALine: Integer);
begin
  var Failure := Default(TFailure);
  Failure.Text := AText;
  Failure.IsError := True;
  Add(Failure, '', ALine);
end;

function TScriptSide.Ticks: Double;
begin
  Result := GetTickCount64;
end;

procedure TScriptSide.Pump;
begin
  Application.ProcessMessages;
  Sleep(10);
end;

procedure TScriptSide.TellModal(const AText: string);
begin
  FModalFailed := True;
  { the line that opened the window; when a timer did, or at the end of the test, the last answer's }
  var Line := StrToIntDef(FScript.Call('__here', []), 0);
  Failed(AText, '', if Line > 0 then Line else FAnswerLine);
end;

function TScriptSide.Answer(const AWhich, AResult: string; ALine: Integer): Boolean;
begin
  var Code: Integer;
  Result := ModalResultOfName(AResult, Code);
  if not Result then
    Exit;
  FAnswerLine := ALine;
  Modal.Answer(AWhich, Code);
end;

procedure TScriptSide.AnswerBy(const AWhich: string; AIndex, ALine: Integer);
begin
  FAnswerLine := ALine;
  Modal.Answer(AWhich,
    procedure(AForm: TControl)
    begin
      var Before := TTestNotes.Mark;
      FScript.Call('__answer', [AIndex, TObject(AForm)]);
      if TTestNotes.Mark > Before then
      begin
        { out of ShowModal: the window goes, and the script ends }
        FModalFailed := True;
        raise ECheckFailed.Create('the answer to a window failed');
      end;
    end);
end;

procedure TScriptSide.AnswerFile(const AFiles: string; ALine: Integer);
begin
  FAnswerLine := ALine;
  Modal.AnswerFile(if AFiles = '' then nil else AFiles.Split([#10]));
end;

function TScriptSide.ModalFailed: Boolean;
begin
  Result := FModalFailed;
end;

function TScriptSide.Part(AForm: TObject; const AName: string): TObject;
begin
  Result := nil;
  if AForm is TComponent then
  begin
    Result := TComponent(AForm).FindComponent(AName);
    if Assigned(Result) and (TComponent(Result).Name <> AName) then
      Result := nil;
  end;
end;

{ TScriptFile }

constructor TScriptFile.Create(const APath: string);
begin
  inherited Create;
  FPath := APath;
  FTests := TObjectList<TScriptTest>.Create(True);
  var Side := autofree TScriptSide.Create(Self, True);
  var Script := autofree TFormScript.Create(nil);
  try
    Load(Script, Side);
    if FTests.Count = 0 then
      AddTest('tests', 1).FProblem := 'the file has no test(name, function)';
  except
    on E: Exception do
    begin
      { what stands before the error would run without what stands after it }
      FTests.Clear;
      AddTest('tests', Script.LastErrorLine).FProblem := E.Message;
    end;
  end;
  Script.Reset;
end;

destructor TScriptFile.Destroy;
begin
  FTests.Free;
  inherited;
end;

function TScriptFile.AddTest(const AName: string; ALine: Integer): TScriptTest;
begin
  Result := TScriptTest.CreateWithName(AName);
  Result.FFile := Self;
  { 'OrderForm' of OrderForm.test.js. No dot: --only takes what is before the first one for the class }
  var Name := ExtractFileName(FPath);
  if Name.ToLower.EndsWith('.test.js') then
    Name := Copy(Name, 1, Length(Name) - Length('.test.js'));
  Result.ClassTitle := Name.Replace('.', '_').Replace(',', '_');
  Result.UnitTitle := ExtractFileName(FPath);
  Result.SourceFile := FPath;
  Result.SourceLine := ALine;
  FTests.Add(Result);
end;

procedure TScriptFile.Log(Sender: TObject; const AText: string);
begin
  Writeln(AText);
end;

procedure TScriptFile.Load(AScript: TFormScript; ASide: TScriptSide);
begin
  AScript.TimeLimit := TestLimit;
  AScript.OnLog := Log;
  AScript.AddObject('__side', ASide);
  AScript.Eval(Prelude);
  AScript.FileName := ASide.FileName;
  var Text := autofree TStringList.Create;
  Text.LoadFromFile(FPath, TEncoding.UTF8);
  AScript.Eval(Text.Text);
end;

function TScriptFile.NewForm: TForm;
begin
  if FFormName = '' then
    raise Exception.Create('the file says no form: useForm(''TOrderForm'')');
  var Maker: TScriptFormMaker;
  if Assigned(Makers) and Makers.TryGetValue(LowerCase(FFormName), Maker) then
    Exit(Maker());
  var FormClass := GetClass(FFormName);
  if (FormClass = nil) or not FormClass.InheritsFrom(TForm) then
    raise Exception.CreateFmt('the program has no form %s: its folder is to be in the test project''s "paths"', [FFormName]);
  Result := TFormClass(FormClass).Create(nil);
end;

procedure TScriptFile.Run(AIndex: Integer);
begin
  var Form := NewForm;
  { a form that goes by itself while the script runs (caFree) }
  var Watch := autofree TComponent.Create(nil);
  Watch.InsertComponent(Form);
  var Side := autofree TScriptSide.Create(Self, False);
  var Script := autofree TFormScript.Create(nil);
  Side.FScript := Script;
  Modal.Watch;
  Modal.OnFailure := Side.TellModal;
  try
    Form.Show;
    Application.ProcessMessages;
    Script.Target := Form;
    Load(Script, Side);
    Script.Call('__run', [AIndex]);
    { an answer that no window came for; not after a failure, which may be why }
    if Assigned(TTestNotes.Watch) and (Length(TTestNotes.Failures) = 0) then
      TTestNotes.Watch(True);
  finally
    Modal.OnFailure := nil;
    { the events it set go back while the form is there }
    Script.Reset;
    Watch.DestroyComponents;
  end;
end;

{ TScriptTest }

procedure TScriptTest.RunBare;
begin
  FLastStep := stRunTest;
  if FProblem <> '' then
  begin
    var Failure := Default(TFailure);
    Failure.Text := FProblem;
    Failure.FileName := SourceFile;
    Failure.Line := SourceLine;
    TTestNotes.Add(Failure);
    raise ECheckFailed.Create(FProblem);
  end;
  if FIsToDo then
    raise EIgnoredTest.Create('not written yet');
  FFile.Run(FIndex);
  { told where they happened already; here the test ends as failed }
  var Failures := TTestNotes.Failures;
  if Length(Failures) > 0 then
    raise ECheckFailed.Create(Failures[0].Text);
end;

{ ---- the files ---- }

{ The scripts of the project, from the list that lumi build writes beside the program }
function CollectScripts: TArray<TTest>;
begin
  Result := nil;
  var ListName := ChangeFileExt(ParamStr(0), ScriptListExtension);
  if not FileExists(ListName) then
    Exit;
  var Names := autofree TStringList.Create;
  Names.LoadFromFile(ListName, TEncoding.UTF8);
  if Files = nil then
    Files := TObjectList<TScriptFile>.Create(True);
  for var Name in Names do
    if Trim(Name) <> '' then
    begin
      var Item := TScriptFile.Create(Trim(Name));
      Files.Add(Item);
      for var Test in Item.FTests do
        Result := Result + [Test];
    end;
end;

initialization
  AddTestSource(CollectScripts);

finalization
  Files.Free;
  Makers.Free;

end.
