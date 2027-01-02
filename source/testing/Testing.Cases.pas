unit Testing.Cases;

{ Tests as a plain class with attributes (uses LumiTests brings them):

    type
      [Tests]
      TPriceTests = class
      public
        [Setup]
        procedure Prepare;
        [Test('More than a hundred percent is refused')]
        procedure RefusesTooMuch;
        [TestData(10000, 10, 9000)]
        [TestData(10000, 0, 10000)]
        procedure Discounts(AAmount, ARate, AExpected: Integer);
      end;
    ...
    initialization
      RegisterTests([TPriceTests]);

  Each test runs on an object of its own: what one leaves in a field the next does not see. Each row of data is a test,
  Discounts[1], Discounts[2]. Whatever would keep a test from running - a row that does not fit the parameters, a class
  without tests, a method that cannot be called - is a test that fails, never one that is left out.

  They are fpcunit's TTestCase to the runner, so that they run beside the ones of old in one program. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Rtti, System.Generics.Collections, fpcunit, Testing.Checks;
{$ENDREGION}

type
  { [Tests]: marks a test class. Among its public methods, those with [Test] or [TestData] are tests. The class runs
    only if registered with RegisterTests([T...]) in the unit's initialization.
    [Tests] TPriceTests = class public [Test] procedure RefusesNegative; end; }
  TestsAttribute = class(TCustomAttribute);

  { a test; the title says what it is about, the method's name when there is none }
  TestAttribute = class(TCustomAttribute)
  strict private
    FTitle: string;
  public
    constructor Create; overload;
    constructor Create(const ATitle: string); overload;
    property Title: string read FTitle;
  end;

  { a row of data: the method runs with these values. A single text for a method of several parameters is the whole row:
    [TestData('10000, 10, "a, b", true')] }
  TestDataAttribute = class(TCustomAttribute)
  strict private
    FValues: TArray<TValue>;
  public
{$DEFINE TEST_DATA_INTERFACE}
{$I TestData.inc}
{$UNDEF TEST_DATA_INTERFACE}
    property Values: TArray<TValue> read FValues;
  end;

  { rows from a class function of the test class that gives a TArray<string>, each a row as in [TestData('1, 2')] }
  TestDataFromAttribute = class(TCustomAttribute)
  strict private
    FMethodName: string;
  public
    constructor Create(const AMethodName: string);
    property MethodName: string read FMethodName;
  end;

  { rows from a text file (UTF-8), one a line; empty lines and those that begin with # are none. The file is looked for
    in the current folder - the project's, for lumi tests - and in the program's folder and those above it }
  TestDataFileAttribute = class(TCustomAttribute)
  strict private
    FFileName: string;
  public
    constructor Create(const AFileName: string);
    property FileName: string read FFileName;
  end;

  { before and after each test. A base class's Setup runs before, its TearDown after }
  SetupAttribute = class(TCustomAttribute);
  TearDownAttribute = class(TCustomAttribute);
  { class procedures, once for the class: before its first test and after its last }
  SetupAllAttribute = class(TCustomAttribute);
  { [TearDownAll]: class procedure called once after the last test of the class }
  TearDownAllAttribute = class(TCustomAttribute);

  { a test, or a class of them, that does not run: told as ignored }
  IgnoreAttribute = class(TCustomAttribute)
  strict private
    FReason: string;
  public
    constructor Create(const AReason: string);
    property Reason: string read FReason;
  end;

  { memory that stays after the test is meant to: no leak }
  MayLeakAttribute = class(TCustomAttribute)
  public
    constructor Create(const AReason: string);
  end;

  { what a test asks of the runner while it runs }
  Test = class sealed
  public
    { a part of the test under a name of its own: one that fails is told by its name, and the test goes on with what
      comes after it }
    class procedure Run(const AName: string; const AAction: TProc); static;
    { the test ends here, ignored }
    class procedure Skip(const AReason: string); static;
    { the test ends here: what it is to check is not written yet. (Of a value that is expected: ToDo) }
    class procedure NotWritten; static;
    { this test shows the application's error window (and closes it): an exception nobody handled is not taken for the
      test's failure. For the test that runs }
    class procedure ExpectErrorWindow; static;
  end;

{ Registers the test classes to run. Call it in the test unit's initialization: RegisterTests([TPriceTests]); the unit
  must also be in the test program's uses }
procedure RegisterTests(const AClasses: array of TClass);

{ ---- for the runner (LumiTests) ---- }

type
  { a part of a test that ran }
  TStepResult = record
    Name, Status: string;
    Milliseconds: Int64;
    Checks: Integer;
  end;

  TFixture = class;

  { a test method, with one row of its data }
  TMethodTest = class(TTestCase)
  private
    FFixture: TFixture;
    FMethod: TRttiMethod;
    FCode: CodePointer;
    FArguments: TArray<TValue>;
    FRow: Integer;
    FTitle, FData, FProblem, FIgnored: string;
    FMayLeak, FLeftMemory: Boolean;
    { its row says ToDo for the last value }
    FIsOpen: Boolean;
    procedure RunOnce;
  protected
    procedure RunBare; override;
  public
    { from 1; 0: a test without data }
    property Row: Integer read FRow;
    property Data: string read FData;
    property Title: string read FTitle;
    property Fixture: TFixture read FFixture;
    property Method: TRttiMethod read FMethod;
    { it passed and memory stayed after it: a leak, or something made once and kept for good - a table, a font }
    property LeftMemory: Boolean read FLeftMemory;
    { it once more, class preparation and all: the blocks that stayed this time too. For when every test has run -
      what it does a second time is no other test's business }
    function LeakAgain: Integer;
  end;

  { a class of tests }
  TFixture = class
  private
    FClass: TClass;
    FType: TRttiType;
    FConstructor: TRttiMethod;
    FSetups, FTearDowns, FSetupAlls, FTearDownAlls: TArray<TRttiMethod>;
    { of the first two: see CodeOf }
    FSetupCodes, FTearDownCodes: TArray<CodePointer>;
    FProblem, FIgnored: string;
    FMayLeak, FIsPrepared: Boolean;
    FPrepareProblem: string;
    FTests: TObjectList<TMethodTest>;
    procedure Sort(AMethod: TRttiMethod);
    procedure AddTests(AMethod: TRttiMethod);
    function AddTest(const AName: string; AMethod: TRttiMethod): TMethodTest;
    procedure AddProblem(const AName, AProblem: string);
    procedure AddRow(AMethod: TRttiMethod; const ATitle: string; const AValues: TArray<TValue>);
    procedure Prepare;
    function Nearest(AMethod: TRttiMethod): TRttiMethod;
  public
    { its tests that are still to run }
    Remaining: Integer;
    constructor Create(AClass: TClass);
    destructor Destroy; override;
    function ClassTitle: string;
    function UnitTitle: string;
    property Tests: TObjectList<TMethodTest> read FTests;
  end;

  { a test that comes from no class: one a file describes (Testing.Scripts) }
  TSourceTest = class(TTestCase)
  public
    { what the runner tells for its class and its unit }
    ClassTitle, UnitTitle: string;
    { where it is written }
    SourceFile: string;
    SourceLine: Integer;
  end;

  { the tests of a source; it keeps them, to its unit's finalization }
  TTestSource = function: TArray<TTest>;

const
  { lumi build writes the project's "testScripts" beside the program, under its name with this extension: one whole
    file name a line }
  ScriptListExtension = '.testscripts';

{ The runner asks ASource for its tests when it begins. For a unit's initialization }
procedure AddTestSource(ASource: TTestSource);
{ the tests of all the sources; each is asked once }
function SourceTests: TArray<TTest>;

{ the classes registered, with their tests }
function Fixtures: TObjectList<TFixture>;

{ the parts of the test that runs, those that are done }
function Steps: TArray<TStepResult>;
procedure ClearSteps;

type
  TStepEvent = procedure(const AName: string);

var
  { a part begins: the runner tells it }
  OnStep: TStepEvent;
  { the test that runs shows the application's error window itself }
  WantsErrorWindow: Boolean;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.TypInfo, System.DateUtils, testregistry, Testing.Memory;
{$ENDREGION}

const
  NoTests = 'no public method has [Test] or [TestData]';

var
  { made by the first registration: a unit's initialization }
  Registered: TArray<TClass>;
  AllFixtures: TObjectList<TFixture>;
  StepResults: TArray<TStepResult>;
  { a second run, for the leak: what it says is not told }
  IsQuiet: Boolean;

{ ---- the attributes ---- }

{$I TestData.inc}

constructor TestAttribute.Create;
begin
end;

constructor TestAttribute.Create(const ATitle: string);
begin
  FTitle := ATitle;
end;

constructor TestDataFromAttribute.Create(const AMethodName: string);
begin
  FMethodName := AMethodName;
end;

constructor TestDataFileAttribute.Create(const AFileName: string);
begin
  FFileName := AFileName;
end;

constructor IgnoreAttribute.Create(const AReason: string);
begin
  FReason := AReason;
end;

constructor MayLeakAttribute.Create(const AReason: string);
begin
end;

function FindAttribute(const AAttributes: TArray<TCustomAttribute>; AClass: TClass): TCustomAttribute;
begin
  Result := nil;
  for var Item in AAttributes do
    if Item.InheritsFrom(AClass) then
      Exit(Item);
end;

function AttributesOf(AMember: TRttiObject): TArray<TCustomAttribute>;
begin
  Result := nil;
  for var Item in AMember.GetAttributes do
    Result := Result + [Item];
end;

function ReasonOf(const AAttributes: TArray<TCustomAttribute>): string;
begin
  var Found := FindAttribute(AAttributes, IgnoreAttribute);
  if Found = nil then
    Exit('');
  Result := IgnoreAttribute(Found).Reason;
  if Result = '' then
    Result := 'ignored';
end;

{ ---- a row of data ---- }

{ a row written as a text: cells between commas, one in double quotes as it is ("" is a quote). False: a quote is not
  closed }
function CellsOf(const ARow: string; out ACells: TArray<string>): Boolean;
begin
  ACells := nil;
  Result := True;
  var At := 1;
  while True do
  begin
    while (At <= Length(ARow)) and CharInSet(ARow[At], [' ', #9]) do
      Inc(At);
    var Cell := '';
    if (At <= Length(ARow)) and (ARow[At] = '"') then
    begin
      Inc(At);
      while True do
      begin
        if At > Length(ARow) then
          Exit(False);
        if ARow[At] <> '"' then
          Cell := Cell + ARow[At]
        else if (At < Length(ARow)) and (ARow[At + 1] = '"') then
        begin
          Cell := Cell + '"';
          Inc(At);
        end
        else
          Break;
        Inc(At);
      end;
      Inc(At);
      while (At <= Length(ARow)) and CharInSet(ARow[At], [' ', #9]) do
        Inc(At);
      { something after the closing quote }
      if (At <= Length(ARow)) and (ARow[At] <> ',') then
        Exit(False);
    end
    else
    begin
      while (At <= Length(ARow)) and (ARow[At] <> ',') do
      begin
        Cell := Cell + ARow[At];
        Inc(At);
      end;
      Cell := Cell.TrimRight;
    end;
    ACells := ACells + [Cell];
    if At > Length(ARow) then
      Exit;
    Inc(At);
  end;
end;

{ a date as a text: 2026-12-27, 2026-12-27 13:30, with a T between them too }
function TryDate(const AText: string; out ADate: TDateTime): Boolean;
begin
  var Settings := TFormatSettings.Invariant;
  Settings.ShortDateFormat := 'yyyy-mm-dd';
  Settings.DateSeparator := '-';
  Result := TryStrToDateTime(AText.Replace('T', ' '), ADate, Settings);
end;

{ AValue, a constant of the row, as the parameter's type takes it. '' or why not: nothing is made to fit - a number is
  no text, a fraction no whole number, 300 no Byte }
function Fit(const AValue: TValue; AType: TRttiType; out AFitted: TValue): string;
begin
  Result := '';
  var IsText := AValue.Kind in [tkUString, tkAString, tkWString, tkLString, tkString];
  var Text := if IsText then AValue.AsString else '';
  var Said := ValueText(AValue);
  var Info := AType.Handle;
  case AType.TypeKind of
    tkUString, tkAString, tkLString, tkWString, tkString:
      if IsText then
        AFitted := TValue.From<string>(Text).Cast(Info)
      else
        Result := Format('%s is not a text', [Said]);
    tkChar, tkWChar:
      if IsText and (Length(Text) = 1) then
        AFitted := if AType.TypeKind = tkWChar then TValue.From<WideChar>(Text[1]) else TValue.From<AnsiChar>(AnsiChar(Text[1]))
      else
        Result := Format('%s is not one character', [Said]);
    tkInteger, tkInt64, tkQWord:
      begin
        var Number: Int64 := 0;
        var Big: UInt64 := 0;
        if AValue.Kind = tkInt64 then
          Number := AValue.AsInt64
        else if IsText and TryStrToInt64(Text, Number) then
          { taken }
        else if IsText and (AType.TypeKind = tkQWord) and TryStrToUInt64(Text, Big) then
        begin
          TValue.Make(@Big, Info, AFitted);
          Exit;
        end
        else
          Exit(Format('%s is not a whole number', [Said]));
        if AType.TypeKind = tkInteger then
        begin
          var Ordinal := AType as TRttiOrdinalType;
          { a Cardinal's bounds come as Integers }
          var Low: Int64 := Ordinal.MinValue;
          var High: Int64 := Ordinal.MaxValue;
          if Ordinal.OrdType = otULong then
          begin
            Low := Cardinal(Low);
            High := Cardinal(High);
          end;
          if (Number < Low) or (Number > High) then
            Exit(Format('%s does not fit %s', [Said, string(AType.Name)]));
        end
        else if (AType.TypeKind = tkQWord) and (Number < 0) then
          Exit(Format('%s does not fit %s', [Said, string(AType.Name)]));
        AFitted := TValue.FromOrdinal(Info, Number);
      end;
    tkEnumeration, tkBool:
      if AValue.TypeInfo = Info then
        AFitted := AValue
      else if IsText then
      begin
        var Ordinal := GetEnumValue(Info, Text);
        if Ordinal < 0 then
          Exit(Format('%s is not a value of %s', [Said, string(AType.Name)]));
        AFitted := TValue.FromOrdinal(Info, Ordinal);
      end
      else
        Result := Format('%s is not a value of %s (write its name as a text)', [Said, string(AType.Name)]);
    tkFloat:
      if (Info = TypeInfo(TDateTime)) or (Info = TypeInfo(TDate)) or (Info = TypeInfo(TTime)) then
      begin
        var Moment: TDateTime := 0;
        if not IsText or not TryDate(Text, Moment) then
          Exit(Format('%s is not a date (''2026-12-27 13:30'')', [Said]));
        TValue.Make(@Moment, Info, AFitted);
      end
      else if Info = TypeInfo(Currency) then
      begin
        var Amount: Currency := 0;
        if AValue.Kind = tkInt64 then
          Amount := AValue.AsInt64
        else if AValue.Kind = tkFloat then
          Amount := AValue.AsExtended
        else if not IsText or not TryStrToCurr(Text, Amount, TFormatSettings.Invariant) then
          Exit(Format('%s is not a number', [Said]));
        AFitted := TValue.From<Currency>(Amount);
      end
      else
      begin
        var Number: Double := 0;
        if AValue.Kind = tkInt64 then
          Number := AValue.AsInt64
        else if AValue.Kind = tkFloat then
          Number := AValue.AsExtended
        else if not IsText or not TryStrToFloat(Text, Number, TFormatSettings.Invariant) then
          Exit(Format('%s is not a number', [Said]));
        AFitted := TValue.From<Double>(Number).Cast(Info);
      end;
    tkVariant:
      if IsText then
        AFitted := TValue.From<Variant>(Text)
      else if AValue.Kind = tkInt64 then
        AFitted := TValue.From<Variant>(AValue.AsInt64)
      else if AValue.Kind = tkFloat then
        AFitted := TValue.From<Variant>(AValue.AsExtended)
      else
        AFitted := TValue.From<Variant>(AValue.AsBoolean);
  else
    Result := Format('a parameter of type %s cannot be given by a row of data', [string(AType.Name)]);
  end;
end;

{ ---- a class of tests ---- }

constructor TFixture.Create(AClass: TClass);
begin
  inherited Create;
  FClass := AClass;
  FTests := TObjectList<TMethodTest>.Create(True);
  var Context := TRttiContext.Create;
  FType := Context.GetType(AClass);
  if FType = nil then
  begin
    AddProblem('NoTests', 'the class has no type information');
    Exit;
  end;
  var OfClass := AttributesOf(FType);
  FIgnored := ReasonOf(OfClass);
  FMayLeak := FindAttribute(OfClass, MayLeakAttribute) <> nil;

  { the class's own methods first, then its ancestors'. A method that is overridden is one test: by its nearest
    attribute }
  var Kinds: TArray<TRttiMethod> := nil;
  for var Method in FType.GetMethods do
  begin
    if Method.IsConstructor then
    begin
      { TObject's own: called straight }
      if (FConstructor = nil) and SameText(Method.Name, 'Create') and (Method.Parent.Handle <> TypeInfo(TObject)) then
        FConstructor := Method;
      Continue;
    end;
    if Method.Parent.Handle <> TypeInfo(TObject) then
      Kinds := Kinds + [Method];
  end;
  if (FConstructor <> nil) and (Length(FConstructor.GetParameters) > 0) then
  begin
    FConstructor := nil;
    FProblem := 'the constructor Create has parameters: the runner makes the object without any';
  end;
  for var Method in Kinds do
    Sort(Method);
  for var Method in Kinds do
    AddTests(Method);
  if FTests.Count = 0 then
    AddProblem('NoTests', NoTests);
end;

destructor TFixture.Destroy;
begin
  FTests.Free;
  inherited Destroy;
end;

function TFixture.ClassTitle: string;
begin
  Result := string(FClass.ClassName);
end;

function TFixture.UnitTitle: string;
begin
  Result := string(FClass.UnitName);
end;

{ what a call of AMethod on the class's object runs: a descendant may have overridden it, without its attributes }
function TFixture.Nearest(AMethod: TRttiMethod): TRttiMethod;
begin
  Result := AMethod;
  for var Method in FType.GetMethods do
    if not Method.IsConstructor and SameText(Method.Name, AMethod.Name) and
      (Length(Method.GetParameters) = Length(AMethod.GetParameters)) then
      Exit(Method);
end;

{ the methods that prepare and clean up }
procedure TFixture.Sort(AMethod: TRttiMethod);

  { an ancestor's before the class's own; one that is overridden once }
  procedure Take(var AList: TArray<TRttiMethod>; AAncestorFirst: Boolean);
  begin
    for var Known in AList do
      if SameText(Known.Name, AMethod.Name) then
        Exit;
    AList := if AAncestorFirst then [AMethod] + AList else AList + [AMethod];
  end;

begin
  var Attributes := AttributesOf(AMethod);
  var IsSetup := FindAttribute(Attributes, SetupAttribute) <> nil;
  var IsTearDown := FindAttribute(Attributes, TearDownAttribute) <> nil;
  var IsSetupAll := FindAttribute(Attributes, SetupAllAttribute) <> nil;
  var IsTearDownAll := FindAttribute(Attributes, TearDownAllAttribute) <> nil;
  if not (IsSetup or IsTearDown or IsSetupAll or IsTearDownAll) then
    Exit;
  AMethod := Nearest(AMethod);
  if Length(AMethod.GetParameters) > 0 then
    FProblem := Format('%s prepares or cleans up: it cannot have parameters', [string(AMethod.Name)])
  else if (IsSetupAll or IsTearDownAll) and not AMethod.IsClassMethod then
    FProblem := Format('%s runs once for the class: write it as a class procedure', [string(AMethod.Name)]);
  if IsSetup then
    Take(FSetups, True);
  if IsTearDown then
    Take(FTearDowns, False);
  if IsSetupAll then
    Take(FSetupAlls, True);
  if IsTearDownAll then
    Take(FTearDownAlls, False);
end;

function TFixture.AddTest(const AName: string; AMethod: TRttiMethod): TMethodTest;
begin
  Result := TMethodTest.CreateWith(AName, ClassTitle);
  Result.FFixture := Self;
  Result.FMethod := AMethod;
  Result.FProblem := FProblem;
  Result.FIgnored := FIgnored;
  Result.FMayLeak := FMayLeak;
  FTests.Add(Result);
end;

procedure TFixture.AddProblem(const AName, AProblem: string);
begin
  AddTest(AName, nil).FProblem := AProblem;
end;

procedure TFixture.AddRow(AMethod: TRttiMethod; const ATitle: string; const AValues: TArray<TValue>);
begin
  var Row := 1;
  for var Known in FTests do
    if Known.FMethod = AMethod then
      Inc(Row);
  var Item := AddTest(Format('%s[%d]', [string(AMethod.Name), Row]), AMethod);
  Item.FRow := Row;
  for var Value in AValues do
    Item.FData := Item.FData + (if Item.FData <> '' then ', ' else '') + ValueText(Value);
  Item.FTitle := Format('%s(%s)', [if ATitle <> '' then ATitle else string(AMethod.Name), Item.FData]);
  if Item.FProblem <> '' then
    Exit;

  var Values := AValues;
  var Parameters := AMethod.GetParameters;
  if Length(Values) <> Length(Parameters) then
  begin
    Item.FProblem := Format('the row has %d values, the method %d parameters', [Length(Values), Length(Parameters)]);
    Exit;
  end;
  for var I := 0 to High(Values) do
  begin
    var Parameter := Parameters[I];
    if (Parameter.ParamType = nil) or ([pfVar, pfOut, pfArray] * Parameter.Flags <> []) then
    begin
      Item.FProblem := Format('the parameter %s cannot be given by a row of data', [string(Parameter.Name)]);
      Exit;
    end;
    var Fitted: TValue;
    { the value that is expected is not written yet }
    if (I = High(Values)) and (Values[I].Kind = tkUString) and (Values[I].AsString = 'ToDo') then
    begin
      TValue.Make(nil, Parameter.ParamType.Handle, Fitted);
      Item.FArguments := Item.FArguments + [Fitted];
      Item.FIsOpen := True;
      Break;
    end;
    var Why := Fit(Values[I], Parameter.ParamType, Fitted);
    if Why <> '' then
    begin
      Item.FProblem := Format('value %d of the row, for %s: %s', [I + 1, string(Parameter.Name), Why]);
      Exit;
    end;
    Item.FArguments := Item.FArguments + [Fitted];
  end;
end;

{ the file of [TestDataFile]: '' there is none }
function FindDataFile(const AName: string): string;
begin
  if FileExists(AName) then
    Exit(ExpandFileName(AName));
  Result := '';
  { out\Program.exe in the project's folder; the platform's own tests build further away }
  var Folder := ExtractFilePath(ParamStr(0));
  for var I := 1 to 4 do
  begin
    if FileExists(Folder + AName) then
      Exit(Folder + AName);
    Folder := ExtractFilePath(ExcludeTrailingPathDelimiter(Folder));
  end;
end;

procedure TFixture.AddTests(AMethod: TRttiMethod);
begin
  var Attributes := AttributesOf(AMethod);
  var Title := '';
  var IsTest := False;
  var HasData := False;
  for var Item in Attributes do
    if Item is TestAttribute then
    begin
      IsTest := True;
      Title := TestAttribute(Item).Title;
    end
    else if (Item is TestDataAttribute) or (Item is TestDataFromAttribute) or (Item is TestDataFileAttribute) then
      HasData := True;
  if not IsTest and not HasData then
    Exit;

  var Name := string(AMethod.Name);
  for var Known in FTests do
    if Assigned(Known.FMethod) and SameText(string(Known.FMethod.Name), Name) then
    begin
      { an ancestor's, overridden here; two of one class: only one could be told from the other }
      if Known.FMethod.Parent = AMethod.Parent then
        AddProblem(Name + 'Again', Format('two tests of the class are named %s', [Name]));
      Exit;
    end;
  AMethod := Nearest(AMethod);
  var First := FTests.Count;

  if not HasData then
  begin
    var Item := AddTest(Name, AMethod);
    Item.FTitle := Title;
    if (Item.FProblem = '') and (Length(AMethod.GetParameters) > 0) then
      Item.FProblem := 'the test has parameters but no row of data ([TestData])';
  end
  else
  begin
    { a row written as one text }
    var AddTextRow := procedure(const ARow: string)
      begin
        var Cells: TArray<string>;
        if not CellsOf(ARow, Cells) then
        begin
          AddRow(AMethod, Title, [ARow]);
          FTests.Last.FProblem := 'a double quote is not closed, or something comes after it';
          Exit;
        end;
        var Values: TArray<TValue> := nil;
        for var Cell in Cells do
          Values := Values + [TValue.From<string>(Cell)];
        AddRow(AMethod, Title, Values);
      end;
    for var Item in Attributes do
      if Item is TestDataAttribute then
      begin
        var Values := TestDataAttribute(Item).Values;
        if (Length(Values) = 1) and (Values[0].Kind = tkUString) and (Length(AMethod.GetParameters) > 1) then
          AddTextRow(Values[0].AsString)
        else
          AddRow(AMethod, Title, Values);
      end
      else if (Item is TestDataFromAttribute) or (Item is TestDataFileAttribute) then
      begin
        var Rows: TArray<string> := nil;
        var Source := '';
        var Why := '';
        try
          if Item is TestDataFromAttribute then
          begin
            Source := TestDataFromAttribute(Item).MethodName;
            var Giver := FType.GetMethod(Source);
            if Giver = nil then
              Why := Format('there is no public class function %s', [Source])
            else if not Giver.IsClassMethod or (Length(Giver.GetParameters) > 0) or (Giver.ReturnType = nil) or
              (Giver.ReturnType.Handle <> TypeInfo(TArray<string>)) then
              Why := Format('%s is not a class function without parameters that gives a TArray<string>', [Source])
            else
              Rows := Giver.Invoke(FClass, []).AsType<TArray<string>>;
          end
          else
          begin
            Source := TestDataFileAttribute(Item).FileName;
            var FileName := FindDataFile(Source);
            if FileName = '' then
              Why := Format('there is no file %s', [Source])
            else
            begin
              var Lines := autofree TStringList.Create;
              Lines.LoadFromFile(FileName, TEncoding.UTF8);
              for var Line in Lines do
                if (Trim(Line) <> '') and not Trim(Line).StartsWith('#') then
                  Rows := Rows + [Line];
            end;
          end;
        except
          on E: Exception do
            Why := Format('%s: %s: %s', [Source, string(E.ClassName), E.Message]);
        end;
        if (Why = '') and (Length(Rows) = 0) then
          Why := Format('%s gives no row', [Source]);
        if Why <> '' then
        begin
          AddRow(AMethod, Title, []);
          FTests.Last.FProblem := Why;
        end
        else
          for var Row in Rows do
            AddTextRow(Row);
      end;
  end;

  var Ignored := ReasonOf(Attributes);
  var MayLeak := FindAttribute(Attributes, MayLeakAttribute) <> nil;
  for var I := First to FTests.Count - 1 do
  begin
    if Ignored <> '' then
      FTests[I].FIgnored := Ignored;
    if MayLeak then
      FTests[I].FMayLeak := True;
  end;
end;

{ what is wrong with a test before it runs: no line of the program's code is at fault, the test itself is }
procedure FailUnplaced(const AText: string);
begin
  var Failure := Default(TFailure);
  Failure.Text := AText;
  TTestNotes.Add(Failure);
  raise ECheckFailed.Create(AText);
end;

{ a method without parameters or result is called straight, which is ten times as fast as Invoke; nil: not such a one }
function CodeOf(AMethod: TRttiMethod): CodePointer;
begin
  Result := if (AMethod.ReturnType = nil) and (Length(AMethod.GetParameters) = 0) then AMethod.CodeAddress else nil;
end;

procedure TFixture.Prepare;
begin
  if not FIsPrepared then
  begin
    FIsPrepared := True;
    for var Method in FSetups do
      FSetupCodes := FSetupCodes + [CodeOf(Method)];
    for var Method in FTearDowns do
      FTearDownCodes := FTearDownCodes + [CodeOf(Method)];
    for var Item in FTests do
      if Assigned(Item.FMethod) then
        Item.FCode := CodeOf(Item.FMethod);
    try
      for var Method in FSetupAlls do
        Method.Invoke(FClass, []);
    except
      on E: Exception do
      begin
        FPrepareProblem := Format('%s: %s', [string(E.ClassName), E.Message]);
        raise;
      end;
    end;
  end
  else if FPrepareProblem <> '' then
    FailUnplaced('the class was not prepared ([SetupAll]): ' + FPrepareProblem);
end;

{ ---- a test ---- }

type
  TPlainMethod = procedure of object;

{ ACode: see CodeOf }
procedure Call(AMethod: TRttiMethod; ACode: CodePointer; AObject: TObject; const AArguments: TArray<TValue>);
begin
  if ACode <> nil then
  begin
    var Plain: TMethod;
    Plain.Code := ACode;
    Plain.Data := if AMethod.IsClassMethod then Pointer(AObject.ClassType) else Pointer(AObject);
    TPlainMethod(Plain)();
  end
  else if AMethod.IsClassMethod then
    AMethod.Invoke(AObject.ClassType, AArguments)
  else
    AMethod.Invoke(AObject, AArguments);
end;

{ the object made, prepared, tested, cleaned up and freed }
procedure TMethodTest.RunOnce;
begin
  FLastStep := stSetUp;
  var Item := if Assigned(FFixture.FConstructor) then FFixture.FConstructor.Invoke(FFixture.FClass, []).AsObject
    else FFixture.FClass.Create;
  { what the test raised is what is told: something that fails while cleaning up after it does not hide it }
  var IsFailing := True;
  try
    try
      for var I := 0 to High(FFixture.FSetups) do
        Call(FFixture.FSetups[I], FFixture.FSetupCodes[I], Item, []);
      FLastStep := stRunTest;
      Call(FMethod, FCode, Item, FArguments);
      if Assigned(TTestNotes.Watch) then
        TTestNotes.Watch(True);
      IsFailing := False;
    finally
      for var I := 0 to High(FFixture.FTearDowns) do
        try
          Call(FFixture.FTearDowns[I], FFixture.FTearDownCodes[I], Item, []);
        except
          on E: Exception do
          begin
            if not IsFailing then
            begin
              FLastStep := stTearDown;
              raise;
            end;
            TTestNotes.AddException(E, ExceptAddr, RaisedFrames);
          end;
        end;
    end;
  finally
    Item.Free;
  end;
  FLastStep := stNothing;
end;

function TMethodTest.LeakAgain: Integer;
begin
  Result := 0;
  TTestNotes.Start(FFixture.UnitTitle);
  IsQuiet := True;
  try
    try
      for var Method in FFixture.FSetupAlls do
        Method.Invoke(FFixture.FClass, []);
      try
        BeginBlocks;
        try
          RunOnce;
        finally
          Result := EndBlocks;
        end;
      finally
        for var Method in FFixture.FTearDownAlls do
          Method.Invoke(FFixture.FClass, []);
      end;
    except
      { it does not run twice: nothing to say about its memory }
      Result := 0;
    end;
    if (TTestNotes.Mark > 0) or (Result < 0) then
      Result := 0;
  finally
    IsQuiet := False;
    TTestNotes.IsRunning := False;
    ClearSteps;
  end;
end;

procedure TMethodTest.RunBare;
begin
  FLastStep := stRunTest;
  FLeftMemory := False;
  Dec(FFixture.Remaining);
  try
    if FProblem <> '' then
      FailUnplaced(FProblem);
    if FIgnored <> '' then
      raise EIgnoredTest.Create(FIgnored);
    FFixture.Prepare;
    TTestNotes.IsOpenRow := FIsOpen;
    CountMemory;
    BeginBlocks;
    var Stayed := 0;
    try
      RunOnce;
    finally
      Stayed := EndBlocks;
    end;
    FLeftMemory := (Stayed > 0) and not FMayLeak and (TTestNotes.Mark = 0);
    { no check said what it got }
    if FIsOpen and (TTestNotes.Mark = 0) then
      EndNotWritten;
  finally
    { the last test of the class cleans up after all }
    if (FFixture.Remaining = 0) and FFixture.FIsPrepared then
      for var Method in FFixture.FTearDownAlls do
        try
          Method.Invoke(FFixture.FClass, []);
        except
          on E: Exception do
            TTestNotes.AddException(E, ExceptAddr, RaisedFrames);
        end;
  end;
end;

{ ---- the registration ---- }

procedure RegisterTests(const AClasses: array of TClass);
begin
  for var Item in AClasses do
  begin
    if Item = nil then
      Continue;
    if Item.InheritsFrom(TTestCase) then
    begin
      testregistry.RegisterTest(TTestCaseClass(Item));
      Continue;
    end;
    var IsKnown := False;
    for var Known in Registered do
      IsKnown := IsKnown or (Known = Item);
    if not IsKnown then
      Registered := Registered + [Item];
  end;
end;

var
  Sources: TArray<TTestSource>;
  FoundInSources: TArray<TTest>;
  AreSourcesAsked: Boolean;

procedure AddTestSource(ASource: TTestSource);
begin
  Sources := Sources + [ASource];
end;

function SourceTests: TArray<TTest>;
begin
  if not AreSourcesAsked then
  begin
    AreSourcesAsked := True;
    for var Source in Sources do
      FoundInSources := FoundInSources + Source();
  end;
  Result := FoundInSources;
end;

function Fixtures: TObjectList<TFixture>;
begin
  if AllFixtures = nil then
  begin
    AllFixtures := TObjectList<TFixture>.Create(True);
    for var Item in Registered do
      AllFixtures.Add(TFixture.Create(Item));
  end;
  Result := AllFixtures;
end;

{ ---- Test ---- }

function Steps: TArray<TStepResult>;
begin
  Result := StepResults;
end;

procedure ClearSteps;
begin
  StepResults := nil;
end;

class procedure Test.Run(const AName: string; const AAction: TProc);
begin
  PauseBlocks;
  var Outer := TTestNotes.Step;
  TTestNotes.Step := if Outer <> '' then Outer + ' / ' + AName else AName;
  var Mark := TTestNotes.Mark;
  var ChecksBefore := TTestNotes.Checks;
  var Started := TThread.GetTickCount64;
  if Assigned(OnStep) and not IsQuiet then
    OnStep(TTestNotes.Step);

  var Item := Default(TStepResult);
  { a copy: the text the test made is the test's to free }
  Item.Name := TTestNotes.Step;
  UniqueString(Item.Name);
  Item.Status := 'pass';
  ResumeBlocks;
  try
    AAction();
  except
    on E: EIgnoredTest do
      Item.Status := 'ignored';
    on E: Exception do
      TTestNotes.AddException(E, ExceptAddr, RaisedFrames);
  end;
  PauseBlocks;
  var Failures := TTestNotes.Failures;
  for var I := Mark to High(Failures) do
    if Failures[I].IsError then
      Item.Status := 'error'
    else if Item.Status <> 'error' then
      Item.Status := 'fail';
  Item.Milliseconds := TThread.GetTickCount64 - Started;
  Item.Checks := TTestNotes.Checks - ChecksBefore;
  StepResults := StepResults + [Item];
  TTestNotes.Step := Outer;
  Failures := nil;
  ResumeBlocks;
end;

class procedure Test.Skip(const AReason: string);
begin
  raise EIgnoredTest.Create(AReason);
end;

class procedure Test.NotWritten;
begin
  EndNotWritten;
end;

class procedure Test.ExpectErrorWindow;
begin
  WantsErrorWindow := True;
end;

initialization

finalization
  AllFixtures.Free;
end.
