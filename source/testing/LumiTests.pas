unit LumiTests;

(* The platform's test runner: a test program (File > New > Test Project) is its test units and

    begin
      RunTests;
    end.

  RunTests runs the registered tests (fpcunit's, DUnit's interface: TTestCase, published test methods, Check*,
  RegisterTest in the unit's initialization) and writes one JSON object a line - the IDE's Test Explorer reads them,
  people read the summary at the end:

    {"event":"started","class":"TCalcTests","method":"TestAdd","unit":"CalcTests"}
    {"event":"test","class":"TCalcTests","method":"TestAdd","unit":"CalcTests","status":"pass","ms":0}
    {"event":"test",...,"status":"fail","message":"expected 3 but was 4","line":21}
    {"event":"done","run":12,"failed":1,"errors":0,"ignored":0}

  started: the test that runs now (whoever waits can tell which one hung or ended the program).
  status: pass, fail (a Check), error (an exception), ignored. --list writes the tests without running them
  (event "found"); --only=TClass.Method,TClass (classes or tests) runs those alone. The exit code is 1 when a test
  failed. *)

interface

uses
  SysUtils, Classes, fpcunit, testregistry;

procedure RunTests;

implementation

function JsonText(const AText: string): string;
begin
  Result := '"';
  for var Ch in AText do
    case Ch of
      '"': Result := Result + '\"';
      '\': Result := Result + '\\';
      #8: Result := Result + '\b';
      #9: Result := Result + '\t';
      #10: Result := Result + '\n';
      #12: Result := Result + '\f';
      #13: Result := Result + '\r';
    else
      if Ord(Ch) < 32 then
        Result := Result + '\u' + IntToHex(Ord(Ch), 4)
      else
        Result := Result + Ch;
    end;
  Result := Result + '"';
end;

procedure Emit(const ALine: string);
begin
  { UTF-8, one line, at once (the IDE reads while it runs) }
  var Bytes := TEncoding.UTF8.GetBytes(ALine + #10);
  if Length(Bytes) > 0 then
    FileWrite(StdOutputHandle, Bytes[0], Length(Bytes));
end;

type
  TJsonListener = class(TInterfacedObject, ITestListener)
  private
    FStarted: QWord;
    FStatus, FMessage, FUnit: string;
    FLine: Integer;
    procedure Failed(ATest: TTest; AFailure: TTestFailure; const AStatus: string);
  public
    Run, FailedCount, Errors, Ignored: Integer;
    procedure AddFailure(ATest: TTest; AFailure: TTestFailure);
    procedure AddError(ATest: TTest; AError: TTestFailure);
    procedure StartTest(ATest: TTest);
    procedure EndTest(ATest: TTest);
    procedure StartTestSuite(ATestSuite: TTestSuite);
    procedure EndTestSuite(ATestSuite: TTestSuite);
  end;

function UnitOf(ATest: TTest): string;
begin
  Result := ATest.UnitName;
end;

procedure TJsonListener.Failed(ATest: TTest; AFailure: TTestFailure; const AStatus: string);
begin
  FStatus := if AFailure.IsIgnoredTest then 'ignored' else AStatus;
  FMessage := AFailure.ExceptionMessage;
  if (AStatus = 'error') and (AFailure.ExceptionClassName <> '') then
    FMessage := AFailure.ExceptionClassName + ': ' + FMessage;
  FLine := AFailure.LineNumber;
  if AFailure.SourceUnitName <> '' then
    FUnit := AFailure.SourceUnitName;
end;

procedure TJsonListener.AddFailure(ATest: TTest; AFailure: TTestFailure);
begin
  Failed(ATest, AFailure, 'fail');
end;

procedure TJsonListener.AddError(ATest: TTest; AError: TTestFailure);
begin
  Failed(ATest, AError, 'error');
end;

procedure TJsonListener.StartTest(ATest: TTest);
begin
  FStatus := 'pass';
  FMessage := '';
  FLine := 0;
  FUnit := UnitOf(ATest);
  Emit('{"event":"started","class":' + JsonText(ATest.ClassName) + ',"method":' + JsonText(ATest.TestName) +
    ',"unit":' + JsonText(FUnit) + '}');
  FStarted := GetTickCount64;
end;

procedure TJsonListener.EndTest(ATest: TTest);
begin
  Inc(Run);
  if FStatus = 'fail' then
    Inc(FailedCount)
  else if FStatus = 'error' then
    Inc(Errors)
  else if FStatus = 'ignored' then
    Inc(Ignored);
  var Line := '{"event":"test","class":' + JsonText(ATest.ClassName) + ',"method":' + JsonText(ATest.TestName) +
    ',"unit":' + JsonText(UnitOf(ATest)) + ',"status":' + JsonText(FStatus) + ',"ms":' + IntToStr(GetTickCount64 - FStarted);
  if FMessage <> '' then
    Line := Line + ',"message":' + JsonText(FMessage);
  if FLine > 0 then
    Line := Line + ',"line":' + IntToStr(FLine) + ',"lineUnit":' + JsonText(FUnit);
  Emit(Line + '}');
end;

procedure TJsonListener.StartTestSuite(ATestSuite: TTestSuite);
begin
end;

procedure TJsonListener.EndTestSuite(ATestSuite: TTestSuite);
begin
end;

{ the test cases under a suite (suites of suites: the registry's paths) }
procedure CollectTests(ATest: TTest; AList: TList);
begin
  if ATest is TTestSuite then
  begin
    for var Index := 0 to TTestSuite(ATest).ChildTestCount - 1 do
      CollectTests(TTestSuite(ATest).Test[Index], AList);
  end
  else if ATest is TTestCase then
    AList.Add(ATest);
end;

function Wanted(ATest: TTest; const AOnly: TStringList): Boolean;
begin
  Result := (AOnly.Count = 0) or (AOnly.IndexOf(ATest.ClassName) >= 0) or
    (AOnly.IndexOf(ATest.ClassName + '.' + ATest.TestName) >= 0);
end;

procedure RunTests;
begin
  var Only := TStringList.Create;
  var Tests := TList.Create;
  var Listener := TJsonListener.Create;
  var ListenerRef: ITestListener := Listener;
  var Results := TTestResult.Create;
  try
    Only.CaseSensitive := False;
    var ListOnly := False;
    for var Index := 1 to ParamCount do
      if ParamStr(Index).StartsWith('--only=') then
        Only.CommaText := Copy(ParamStr(Index), 8, MaxInt)
      else if ParamStr(Index) = '--list' then
        ListOnly := True;
    CollectTests(GetTestRegistry, Tests);
    if ListOnly then
    begin
      for var Index := 0 to Tests.Count - 1 do
        Emit('{"event":"found","class":' + JsonText(TTest(Tests[Index]).ClassName) + ',"method":' +
          JsonText(TTest(Tests[Index]).TestName) + ',"unit":' + JsonText(UnitOf(TTest(Tests[Index]))) + '}');
      Emit('{"event":"done","run":0,"failed":0,"errors":0,"ignored":0}');
      Exit;
    end;
    Results.AddListener(ListenerRef);
    for var Index := 0 to Tests.Count - 1 do
      if Wanted(TTest(Tests[Index]), Only) then
        TTest(Tests[Index]).Run(Results);
    Emit(Format('{"event":"done","run":%d,"failed":%d,"errors":%d,"ignored":%d}',
      [Listener.Run, Listener.FailedCount, Listener.Errors, Listener.Ignored]));
    if Listener.FailedCount + Listener.Errors > 0 then
      ExitCode := 1;
  finally
    Results.Free;
    ListenerRef := nil;
    Tests.Free;
    Only.Free;
  end;
end;

end.
