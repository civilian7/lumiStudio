unit LumiTests;

(* The platform's unit tests. A test program (File > New > Test Project) is its test units and

    begin
      RunTests;
    end.

  A test unit uses LumiTests alone: the attributes and Test (Testing.Cases), Check (Testing.Checks) come with it.
  Tests of old - fpcunit's, DUnit's interface: TTestCase, published test methods, Check*, RegisterTest in the unit's
  initialization - run beside them.

  RunTests runs the registered tests and writes one JSON object a line - lumi tests and the IDE's Test Explorer read
  them:

    {"event":"started","class":"TCalcTests","method":"TestAdd","unit":"CalcTests"}
    {"event":"test","class":"TCalcTests","method":"TestAdd","unit":"CalcTests","status":"pass","ms":0,"asserts":2}
    {"event":"test",...,"status":"fail","message":"expected 3 but was 4","line":21,"lineUnit":"CalcTests",...}
    {"event":"done","run":12,"failed":1,"errors":0,"ignored":0}

  started: the test that runs now (whoever waits can tell which one hung or ended the program).
  status: pass, fail (a Check), error (an exception), ignored.
  asserts: how many checks it made. 0: it passed, but looked at nothing.
  of a test with attributes, those that apply: "title"; "base", "row" and "data" of a row of data (its method is
    "Discounts[2]", its base "Discounts").
  of one that failed: "failures":[{"message","line","unit","expected","actual","error","step","raisedIn"}], all of them
    ("text":true: the values are texts as they are).
  of a test a file describes (a script: Testing.Scripts): "file", its whole name, and "fileLine", the line it is at; a
    failure in such a file has "file" too, its "line" is there.
  of an ignored one whose expected value is ToDo: "notWritten":{"actual","text","line","unit"}.
  "steps":[{"name","status","ms","asserts"}]: its parts (Test.Run); each is told as it begins, {"event":"step","name"}.
  {"event":"leak","class","method","unit","blocks"}: after all of them, a test that leaves memory each time it runs. The
  ones that left some have run once more to tell (one with [MayLeak] does not).
  An exception that a form's message handler let out is the running test's error, not the application's error window.

  --list writes the tests without running them (event "found"). --only=TClass.Method,TClass (classes, tests, a test
  with all its rows or TClass.Method[2]) runs those alone; a name that is none of the tests' is an error. --shuffle or
  --shuffle=seed: another order, the classes' and the tests' in each; the seed is told ({"event":"shuffled","seed":7}).
  The exit code is 1 when a test failed, none ran or a name was not found. *)

interface

uses export
  Testing.Checks,
  Testing.Cases;

{ The body of a test program: runs all the tests of the classes registered with RegisterTests in initialization, and
  leaves a non-zero exit code if there are failures. A test unit only needs to use LumiTests to have both the
  attributes and Check.
  program PriceTest; uses LumiTests, PriceTests; begin RunTests; end.
  Run: lumi tests <project folder> }
procedure RunTests;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}Winapi.Windows,{$ENDIF} System.SysUtils, System.Classes, System.Generics.Collections, fpcunit, testregistry;
{$ENDREGION}

function JsonText(const AText: string): string;
begin
  var Builder := autofree TStringBuilder.Create;
  Builder.Append('"');
  for var Ch in AText do
    case Ch of
      '"': Builder.Append('\"');
      '\': Builder.Append('\\');
      #8: Builder.Append('\b');
      #9: Builder.Append('\t');
      #10: Builder.Append('\n');
      #12: Builder.Append('\f');
      #13: Builder.Append('\r');
      #0..#7, #11, #14..#31: Builder.Append('\u').Append(IntToHex(Ord(Ch), 4));
    else
      Builder.Append(Ch);
    end;
  Builder.Append('"');
  Result := Builder.ToString;
end;

procedure Emit(const ALine: string);
begin
  { what the test wrote before it stays before it }
  Flush(Output);
  { UTF-8, one line, at once (the IDE reads while it runs) }
  var Bytes := TEncoding.UTF8.GetBytes(ALine + #10);
  if Length(Bytes) > 0 then
    FileWrite(StdOutputHandle, Bytes[0], Length(Bytes));
end;

{ ---- a test's names: one with attributes has its class's, not its own }

function ClassOf(ATest: TTest): string;
begin
  Result := if ATest is TMethodTest then TMethodTest(ATest).Fixture.ClassTitle
    else if ATest is TSourceTest then TSourceTest(ATest).ClassTitle else string(ATest.ClassName);
end;

function UnitOf(ATest: TTest): string;
begin
  Result := if ATest is TMethodTest then TMethodTest(ATest).Fixture.UnitTitle
    else if ATest is TSourceTest then TSourceTest(ATest).UnitTitle else string(ATest.UnitName);
end;

{ the method, without the row }
function BaseOf(ATest: TTest): string;
begin
  Result := if (ATest is TMethodTest) and (TMethodTest(ATest).Row > 0) then string(TMethodTest(ATest).Method.Name)
    else ATest.TestName;
end;

function NamesOf(ATest: TTest): string;
begin
  Result := '"class":' + JsonText(ClassOf(ATest)) + ',"method":' + JsonText(ATest.TestName) + ',"unit":' + JsonText(UnitOf(ATest));
end;

{ what a test with attributes has besides }
function DetailsOf(ATest: TTest): string;
begin
  Result := '';
  if ATest is TSourceTest then
    Exit(',"file":' + JsonText(TSourceTest(ATest).SourceFile) + ',"fileLine":' + IntToStr(TSourceTest(ATest).SourceLine));
  if not (ATest is TMethodTest) then
    Exit;
  var Item := TMethodTest(ATest);
  if Item.Title <> '' then
    Result := ',"title":' + JsonText(Item.Title);
  if Item.Row > 0 then
    Result := Result + ',"base":' + JsonText(BaseOf(ATest)) + ',"row":' + IntToStr(Item.Row) + ',"data":' + JsonText(Item.Data);
end;

{ ---- the results ---- }

type
  { fpcunit's count of assertions }
  TAssertions = class(TAssert);

  TJsonListener = class(TInterfacedObject, ITestListener)
  private
    FStarted: QWord;
    FStatus, FPrefix, FIgnored: string;
    procedure Failed(AFailure: TTestFailure; const AStatus: string);
  public
    Run, FailedCount, Errors, Ignored: Integer;
    procedure AddFailure(ATest: TTest; AFailure: TTestFailure);
    procedure AddError(ATest: TTest; AError: TTestFailure);
    procedure StartTest(ATest: TTest);
    procedure EndTest(ATest: TTest);
    procedure StartTestSuite(ATestSuite: TTestSuite);
    procedure EndTestSuite(ATestSuite: TTestSuite);
  end;

var
  { an exception while no test ran }
  Outside: string;

{ called while the exception is handled }
procedure TJsonListener.Failed(AFailure: TTestFailure; const AStatus: string);
begin
  if AFailure.IsIgnoredTest then
  begin
    FStatus := 'ignored';
    FIgnored := AFailure.ExceptionMessage;
    Exit;
  end;
  FStatus := AStatus;
  if AFailure.TestLastStep = stSetUp then
    FPrefix := '[SETUP] '
  else if AFailure.TestLastStep = stTearDown then
    FPrefix := '[TEARDOWN] ';
  if ExceptObject is Exception then
    TTestNotes.AddException(Exception(ExceptObject), ExceptAddr, RaisedFrames);
end;

procedure TJsonListener.AddFailure(ATest: TTest; AFailure: TTestFailure);
begin
  Failed(AFailure, 'fail');
end;

procedure TJsonListener.AddError(ATest: TTest; AError: TTestFailure);
begin
  Failed(AError, 'error');
end;

procedure TJsonListener.StartTest(ATest: TTest);
begin
  FStatus := 'pass';
  FPrefix := '';
  FIgnored := '';
  ClearSteps;
  WantsErrorWindow := False;
  TAssertions.AssertCount := 0;
  TTestNotes.Start(UnitOf(ATest));
  Emit('{"event":"started",' + NamesOf(ATest) + DetailsOf(ATest) + '}');
  FStarted := GetTickCount64;
end;

function FailuresJson(const AFailures: TArray<TFailure>): string;
begin
  Result := '';
  for var Failure in AFailures do
  begin
    Result := Result + (if Result <> '' then ',' else '') + '{"message":' + JsonText(Failure.Text);
    if Failure.Line > 0 then
      Result := Result + ',"line":' + IntToStr(Failure.Line) + ',"unit":' + JsonText(Failure.UnitName);
    if Failure.FileName <> '' then
      Result := Result + ',"file":' + JsonText(Failure.FileName);
    if Failure.HasValues then
      Result := Result + ',"expected":' + JsonText(Failure.Expected) + ',"actual":' + JsonText(Failure.Actual);
    if Failure.IsText then
      Result := Result + ',"text":true';
    if Failure.IsError then
      Result := Result + ',"error":true';
    if Failure.Step <> '' then
      Result := Result + ',"step":' + JsonText(Failure.Step);
    if Failure.RaisedIn <> '' then
      Result := Result + ',"raisedIn":' + JsonText(Failure.RaisedIn);
    Result := Result + '}';
  end;
  Result := ',"failures":[' + Result + ']';
end;

procedure TJsonListener.EndTest(ATest: TTest);
begin
  var Milliseconds := GetTickCount64 - FStarted;
  TTestNotes.IsRunning := False;
  var Failures := TTestNotes.Failures;
  { a check failed, or a form's handler raised, and the test went on: failed all the same }
  var WasCaught := FStatus = 'pass';
  { in a part of the test (Test.Run), or caught: not passed all the same }
  if WasCaught and TTestNotes.NotWritten.IsSet then
  begin
    FStatus := 'ignored';
    FIgnored := 'not written yet';
  end;
  var Message := FIgnored;
  if Length(Failures) > 0 then
  begin
    FStatus := 'fail';
    Message := '';
    for var I := 0 to High(Failures) do
    begin
      if Failures[I].IsError then
        FStatus := 'error';
      if WasCaught and (Failures[I].Step = '') then
        Failures[I].Text := Failures[I].Text + (if Failures[I].IsError then ' (nothing handled it)' else
          ' (the test went on: something caught the exception of this check)');
      Message := Message + (if I > 0 then #10 else FPrefix) + (if Failures[I].Step <> '' then Failures[I].Step + ': ' else '') +
        Failures[I].Text;
    end;
  end;
  Inc(Run);
  if FStatus = 'fail' then
    Inc(FailedCount)
  else if FStatus = 'error' then
    Inc(Errors)
  else if FStatus = 'ignored' then
    Inc(Ignored);

  var Line := '{"event":"test",' + NamesOf(ATest) + ',"status":' + JsonText(FStatus) + ',"ms":' + IntToStr(Milliseconds);
  if Message <> '' then
    Line := Line + ',"message":' + JsonText(Message);
  if (Length(Failures) > 0) and (Failures[0].Line > 0) then
    Line := Line + ',"line":' + IntToStr(Failures[0].Line) + ',"lineUnit":' + JsonText(Failures[0].UnitName);
  Line := Line + ',"asserts":' + IntToStr(TAssertions.AssertCount + TTestNotes.Checks) + DetailsOf(ATest);
  if Length(Failures) > 0 then
    Line := Line + FailuresJson(Failures);
  if (FStatus = 'ignored') and TTestNotes.NotWritten.IsSet then
  begin
    var Item := TTestNotes.NotWritten;
    Line := Line + ',"notWritten":{' + (if Item.HasActual then '"actual":' + JsonText(Item.Actual) + (if Item.IsText then
      ',"text":true' else '') + ',' else '') + '"line":' + IntToStr(Item.Line) + ',"unit":' + JsonText(Item.UnitName) + '}';
  end;
  if Length(Steps) > 0 then
  begin
    var Parts := '';
    for var Item in Steps do
      Parts := Parts + (if Parts <> '' then ',' else '') + '{"name":' + JsonText(Item.Name) + ',"status":' + JsonText(Item.Status) +
        ',"ms":' + IntToStr(Item.Milliseconds) + ',"asserts":' + IntToStr(Item.Checks) + '}';
    Line := Line + ',"steps":[' + Parts + ']';
  end;
  Emit(Line + '}');
end;

procedure TJsonListener.StartTestSuite(ATestSuite: TTestSuite);
begin
end;

procedure TJsonListener.EndTestSuite(ATestSuite: TTestSuite);
begin
end;

procedure TellStep(const AName: string);
begin
  Emit('{"event":"step","name":' + JsonText(AName) + '}');
end;

{ what an application would show its error window for (System.Classes.ApplicationExceptionTaker) }
function TakeException(E: Exception; AAddress: CodePointer): Boolean;
begin
  if WantsErrorWindow then
    Exit(False);
  Result := True;
  if TTestNotes.IsRunning then
    TTestNotes.AddException(E, AAddress, RaisedFrames)
  else
  begin
    Outside := string(E.ClassName) + ': ' + E.Message;
    Emit('{"event":"unhandled","message":' + JsonText(Outside) + '}');
  end;
end;

{ ---- which tests, in which order ---- }

{ the test cases under a suite (suites of suites: the registry's paths) }
procedure CollectTests(ATest: TTest; AList: TList<TTest>);
begin
  if ATest is TTestSuite then
  begin
    for var Index := 0 to TTestSuite(ATest).ChildTestCount - 1 do
      CollectTests(TTestSuite(ATest).Test[Index], AList);
  end
  else if ATest is TTestCase then
    AList.Add(ATest);
end;

{ the tests AOnly names; AUnknown: the names in it that are no test's }
procedure KeepNamed(ATests: TList<TTest>; AOnly: TStrings; out AUnknown: string);
begin
  AUnknown := '';
  if AOnly.Count = 0 then
    Exit;
  var Found: TArray<Boolean>;
  SetLength(Found, AOnly.Count);
  for var I := ATests.Count - 1 downto 0 do
  begin
    var IsWanted := False;
    for var Name in [ClassOf(ATests[I]), ClassOf(ATests[I]) + '.' + ATests[I].TestName, ClassOf(ATests[I]) + '.' + BaseOf(ATests[I])] do
    begin
      var At := AOnly.IndexOf(Name);
      if At >= 0 then
      begin
        Found[At] := True;
        IsWanted := True;
      end;
    end;
    if not IsWanted then
      ATests.Delete(I);
  end;
  for var I := 0 to AOnly.Count - 1 do
    if not Found[I] and (AOnly.IndexOf(AOnly[I]) = I) then
      AUnknown := AUnknown + (if AUnknown <> '' then ', ' else '') + AOnly[I];
end;

{ the names in --only=. A script's test may have spaces and commas in its name: parts that are a test's name together are
  one name }
procedure ReadNames(const AText: string; ATests: TList<TTest>; AOnly: TStrings);
begin
  var Known := autofree TDictionary<string, Boolean>.Create;
  for var Item in ATests do
    if (Item is TSourceTest) and Item.TestName.Contains(',') then
      Known.AddOrSetValue((ClassOf(Item) + '.' + Item.TestName).ToLower, True);
  var Parts := AText.Split([',']);
  var At := 0;
  while At <= High(Parts) do
  begin
    var Last := At;
    var Whole := Parts[At];
    var Together := Whole;
    if Known.Count > 0 then
      for var I := At + 1 to High(Parts) do
      begin
        Together := Together + ',' + Parts[I];
        if Known.ContainsKey(Trim(Together).ToLower) then
        begin
          Whole := Together;
          Last := I;
        end;
      end;
    if Trim(Whole) <> '' then
      AOnly.Add(Trim(Whole));
    At := Last + 1;
  end;
end;

{ a sequence of its own (Knuth's), the same for the same seed; Random is the tests' }
function Next(var AState: Cardinal; ABelow: Integer): Integer;
begin
  AState := Cardinal((UInt64(AState) * 1664525 + 1013904223) and $FFFFFFFF);
  Result := Integer((UInt64(AState) * UInt64(ABelow)) shr 32);
end;

{ the classes in another order, and the tests in each: a class stays together (it is prepared once) }
procedure Shuffle(ATests: TList<TTest>; ASeed: Cardinal);
begin
  var State := ASeed;
  var Groups := autofree TObjectList<TList<TTest>>.Create(True);
  var Places := autofree TDictionary<string, TList<TTest>>.Create;
  for var Item in ATests do
  begin
    var Name := UnitOf(Item) + '.' + ClassOf(Item);
    var Group: TList<TTest>;
    if not Places.TryGetValue(Name, Group) then
    begin
      Group := TList<TTest>.Create;
      Groups.Add(Group);
      Places.Add(Name, Group);
    end;
    Group.Add(Item);
  end;
  for var I := Groups.Count - 1 downto 1 do
    Groups.Exchange(I, Next(State, I + 1));
  ATests.Clear;
  for var Group in Groups do
  begin
    for var I := Group.Count - 1 downto 1 do
      Group.Exchange(I, Next(State, I + 1));
    ATests.AddRange(Group);
  end;
end;

{$IFNDEF MSWINDOWS}
function setenv(AName, AValue: PAnsiChar; AOverwrite: Integer): Integer; cdecl; external 'c';

procedure SetEnvironmentVariable(const AName, AValue: string);
begin
  setenv(PAnsiChar(UTF8String(AName)), PAnsiChar(UTF8String(AValue)), 1);
end;
{$ENDIF}

procedure RunTests;
begin
  { a server started here, or by a program started here, listens on this PC only: listening on all addresses brings up
    the firewall's question, and the run waits for someone to answer. LUMI_LOCAL_ONLY=0 leaves it alone }
  if System.SysUtils.GetEnvironmentVariable('LUMI_LOCAL_ONLY') = '' then
    SetEnvironmentVariable('LUMI_LOCAL_ONLY', '1');

  { each line out as it is written: a test that hangs or dies has said what it said (lumi tests shows the last) }
  TTextRec(Output).FlushFunc := TTextRec(Output).InOutFunc;

  var Only := autofree TStringList.Create;
  var Tests := autofree TList<TTest>.Create;
  var Listener := TJsonListener.Create;
  var ListenerRef: ITestListener := Listener;
  var Results := autofree TTestResult.Create;
  Only.CaseSensitive := False;
  var ListOnly := False;
  var Asked := '';
  var IsShuffled := False;
  var Seed: Cardinal := 0;
  for var Index := 1 to ParamCount do
    if ParamStr(Index).StartsWith('--only=') then
      Asked := Copy(ParamStr(Index), 8, MaxInt)
    else if ParamStr(Index) = '--list' then
      ListOnly := True
    else if ParamStr(Index) = '--shuffle' then
    begin
      IsShuffled := True;
      Seed := Cardinal(GetTickCount64 mod 1000000) + 1;
    end
    else if ParamStr(Index).StartsWith('--shuffle=') then
    begin
      IsShuffled := True;
      Seed := Cardinal(StrToInt64(Copy(ParamStr(Index), Length('--shuffle=') + 1, MaxInt)) and $FFFFFFFF);
    end;

  CollectTests(GetTestRegistry, Tests);
  for var Fixture in Fixtures do
    for var Item in Fixture.Tests do
      Tests.Add(Item);
  for var Item in SourceTests do
    Tests.Add(Item);
  if ListOnly then
  begin
    for var Item in Tests do
      Emit('{"event":"found",' + NamesOf(Item) + DetailsOf(Item) + '}');
    Emit('{"event":"done","run":0,"failed":0,"errors":0,"ignored":0}');
    Exit;
  end;

  var Unknown: string;
  ReadNames(Asked, Tests, Only);
  if (Asked <> '') and (Only.Count = 0) then
    Only.Add(Asked);
  KeepNamed(Tests, Only, Unknown);
  if IsShuffled then
  begin
    Shuffle(Tests, Seed);
    Emit('{"event":"shuffled","seed":' + UIntToStr(Seed) + '}');
  end;
  for var Item in Tests do
    if Item is TMethodTest then
      Inc(TMethodTest(Item).Fixture.Remaining);

  OnStep := TellStep;
  Results.AddListener(ListenerRef);
  for var Item in Tests do
    Item.Run(Results);

  { the first time a test may make what is kept for good; what stays the second time too is a leak. After all of them:
    a test that runs again changes nothing for another }
  for var Item in Tests do
    if (Item is TMethodTest) and TMethodTest(Item).LeftMemory then
    begin
      Emit('{"event":"step","name":' + JsonText(ClassOf(Item) + '.' + Item.TestName + ' again, for its memory') + '}');
      var Blocks := TMethodTest(Item).LeakAgain;
      if Blocks > 0 then
        Emit('{"event":"leak",' + NamesOf(Item) + (if TMethodTest(Item).Row > 0 then ',"base":' + JsonText(BaseOf(Item)) else '') +
          ',"blocks":' + IntToStr(Blocks) + '}');
    end;

  var Problem := '';
  if Unknown <> '' then
    Problem := 'no test is named ' + Unknown + ' (--only takes TClass or TClass.Method)'
  else if Outside <> '' then
    Problem := 'an exception while no test ran: ' + Outside;
  var Done := Format('{"event":"done","run":%d,"failed":%d,"errors":%d,"ignored":%d', [Listener.Run, Listener.FailedCount,
    Listener.Errors, Listener.Ignored]);
  if Problem <> '' then
    Done := Done + ',"message":' + JsonText(Problem);
  Emit(Done + '}');
  if (Listener.FailedCount + Listener.Errors > 0) or (Listener.Run = 0) or (Problem <> '') then
    ExitCode := 1;
end;

initialization
  ApplicationExceptionTaker := TakeException;

finalization
  ApplicationExceptionTaker := nil;
end.
