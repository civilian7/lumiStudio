unit TestTextTests;

{ Insight.Tests: where a unit's tests are, a new test for a routine, rows of data }

interface

uses
  System.SysUtils, LumiTests, Insight.Outline, Insight.Tests;

type
  [Tests]
  TPlaceTests = class
  public
    [Test] procedure ClassesMethodsAndRows;
    [Test] procedure OldTestCases;
    [Test] procedure OtherClassesAreNone;
    [Test] procedure InactiveBranchIsNone;
  end;

  [Tests]
  TNewTestTests = class
  private
    function Routine(const AText: string; ALine: Integer): TTestedRoutine;
  public
    [Test] procedure ARoutineOfTheUnit;
    [Test] procedure AMethodOfAClass;
    [Test] procedure WithRowsOfData;
    [Test] procedure ASecondTestForTheSame;
    [Test] procedure OldTestCaseKeepsItsWay;
    [Test] procedure AProcedure;
    [Test] procedure HiddenOnesHaveNone;
    [Test] procedure NothingElseChanges;
  end;

  [Tests]
  TDataTests = class
  public
    [TestData('[TestData(1, ''a, b'', 3)]', 3)]
    [TestData('    [TestData(10)]', 1)]
    [TestData('    [TestData(1, 2', 0)]
    [TestData('  Check.Equal(1, 2);', 0)]
    procedure Cells(const ALine: string; AExpected: Integer);
    [Test] procedure Aligned;
    [TestData('9000', False, '9000')]
    [TestData('-1.5', False, '-1.5')]
    [TestData('True', False, 'True')]
    [TestData('clRed', False, 'clRed')]
    [TestData('[1, 2]', False, '')]
    [TestData('it''s', True, '''it''''s''')]
    [TestData('', True, '''''')]
    procedure Values(const AValue: string; AIsText: Boolean; const AExpected: string);
    [Test] procedure ControlLettersAsNumbers;
    [TestData('  Check.Equal(9000, Sum(1, 2));', '9000')]
    [TestData('  Check.Equal<TColor>(Pick(1, 2), Color);', 'Pick(1, 2)')]
    [TestData('  Check.Near(1.5, Rate, 0.1);', '1.5')]
    [TestData('  Check.IsTrue(Done);', '')]
    procedure Expected(const ALine, AExpected: string);
  end;

implementation

const
  NL = #13#10;
  Unit1 = 'unit Prices;' + NL +                                                  //  1
    'interface' + NL +                                                           //  2
    'type' + NL +                                                                //  3
    '  TPrice = class' + NL +                                                    //  4
    '  private' + NL +                                                           //  5
    '    function Hidden(A: Integer): Integer;' + NL +                           //  6
    '  public' + NL +                                                            //  7
    '    constructor Create(AStore: TStore; ARate: Double = 1);' + NL +          //  8
    '    function Apply(AAmount: Currency; APercent: Integer): Currency;' + NL + //  9
    '    procedure Clear;' + NL +                                                // 10
    '    class function Parse(const AText: string; out AValue: TPoint): TArray<string>;' + NL + // 11
    '  end;' + NL +                                                              // 12
    'function Twice(A: Integer): Integer;' + NL +                                // 13
    'implementation' + NL +                                                      // 14
    'function TPrice.Apply(AAmount: Currency; APercent: Integer): Currency;' + NL + // 15
    'begin' + NL +                                                               // 16
    '  Result := 0;' + NL +                                                      // 17
    'end;' + NL +                                                                // 18
    'function Twice(A: Integer): Integer;' + NL +                                // 19
    'begin' + NL +                                                               // 20
    '  Result := A * 2;' + NL +                                                  // 21
    'end;' + NL +                                                                // 22
    'function Unseen: Integer;' + NL +                                           // 23
    'begin' + NL +                                                               // 24
    '  Result := 1;' + NL +                                                      // 25
    'end;' + NL +                                                                // 26
    'end.' + NL;

function PlacesText(const AText: string): string;
begin
  Result := '';
  for var Place in TestPlacesOf(AText) do
    Result := Result + (if Result <> '' then ' ' else '') + IntToStr(Place.Line) + ':' + Place.FullName + (if Place.IsBody then '*' else '');
end;

procedure TPlaceTests.ClassesMethodsAndRows;
begin
  Check.Equal('5:TSums 6:TSums.Add 7:TSums.Row[1] 8:TSums.Row[2] 9:TSums.Row 13:TSums.Add* 16:TSums.Row*',
    PlacesText('unit Some;' + NL + 'interface' + NL + 'type' + NL + '  [Tests]' + NL + '  TSums = class' + NL +
    '    [Test(''adds'')] procedure Add;' + NL + '    [TestData(1, ''a;b'')]' + NL + '    [TestData(2, '']'')]' + NL +
    '    procedure Row(A: Integer; const B: string);' + NL + '    procedure Helper;' + NL + '  end;' + NL + 'implementation' + NL +
    'procedure TSums.Add;' + NL + 'begin' + NL + 'end;' + NL + 'procedure TSums.Row(A: Integer; const B: string);' + NL +
    'begin end;' + NL + 'procedure TSums.Helper;' + NL + 'begin end;' + NL + 'end.'));
end;

procedure TPlaceTests.OldTestCases;
begin
  Check.Equal('3:TOld 7:TOld.TestOne 9:TNewer 10:TNewer.TestTwo 13:TOld.TestOne*',
    PlacesText('unit Some;' + NL + 'interface type' + NL + '  TOld = class(TTestCase)' + NL + '  protected' + NL +
    '    procedure SetUp; override;' + NL + '  published' + NL + '    procedure TestOne;' + NL + '  end;' + NL + '  TNewer = class(TOld)' + NL +
    '    procedure TestTwo;' + NL + '  end;' + NL + 'implementation' + NL + 'procedure TOld.TestOne; begin end;' + NL + 'end.'));
end;

procedure TPlaceTests.OtherClassesAreNone;
begin
  Check.Equal('', PlacesText(Unit1));
  Check.Equal('', PlacesText('unit A; interface type [TestThing] TThing = class procedure Test; end; TKind = class of TThing; implementation end.'));
end;

procedure TPlaceTests.InactiveBranchIsNone;
begin
  Check.Equal('2:TSome 6:TSome.One', PlacesText('unit A; interface type [Tests]' + NL + 'TSome = class' + NL + '{$IFDEF NEVER_DEFINED}' + NL +
    '[Test] procedure Other;' + NL + '{$ENDIF}' + NL + '[Test] procedure One;' + NL + 'end; implementation end.'));
end;

function TNewTestTests.Routine(const AText: string; ALine: Integer): TTestedRoutine;
begin
  var Outline := autofree ParseOutline(AText);
  var IsHidden: Boolean;
  if not TestedRoutineAt(Outline, ALine, Result, IsHidden) then
    Check.Fail('no routine at line ' + IntToStr(ALine));
end;

{ the unit with the test in it; what is selected in it }
function Written(const AText: string; const ARoutine: TTestedRoutine; AWithData: Boolean; out ASelected: string): string;
begin
  var Made := NewTestFor(AText, ARoutine, AWithData);
  Result := WithInserts(AText, Made.Inserts).Replace(#13#10, #10);
  ASelected := if Made.Line > 0 then Copy(Result.Split([#10])[Made.Line - 1], Made.Column, Made.Length) else '';
end;

procedure TNewTestTests.ARoutineOfTheUnit;
begin
  var Selected: string;
  var Text := Written(TestUnitText('PricesTests'), Routine(Unit1, 20), False, Selected);
  Check.Equal(string.Join(#10, ['unit PricesTests;', '', 'interface', '', 'uses', '  System.SysUtils, LumiTests;', '',
    'type', '  [Tests]', '  TPricesTests = class', '    [Test]', '    procedure Twice;', '  end;', '',
    'implementation', '', 'procedure TPricesTests.Twice;', 'begin', '  Check.Equal(ToDo, Prices.Twice(0));', 'end;', '',
    'initialization', '  RegisterTests([TPricesTests]);', 'end.', '']), Text);
  Check.Equal('ToDo', Selected);
end;

procedure TNewTestTests.AMethodOfAClass;
begin
  var Selected: string;
  { the same from its body and from its declaration }
  for var Line in [9, 17] do
    Check.Contains('  var Tested := autofree TPrice.Create(Default(TStore));'#10'  Check.Equal(ToDo, Tested.Apply(0, 0));'#10,
      Written(TestUnitText('PricesTests'), Routine(Unit1, Line), False, Selected));
  Check.Contains('  var Value: TPoint := Default(TPoint);'#10'  Check.Equal<TArray<string>>(ToDo, TPrice.Parse('''', Value));'#10,
    Written(TestUnitText('PricesTests'), Routine(Unit1, 11), False, Selected));
end;

procedure TNewTestTests.WithRowsOfData;
begin
  var Selected: string;
  Check.IsTrue(Routine(Unit1, 9).IsSimple);
  Check.IsFalse(Routine(Unit1, 11).IsSimple);
  var Text := Written(TestUnitText('PricesTests'), Routine(Unit1, 9), True, Selected);
  Check.Contains('    [TestData(0, 0, ''ToDo'')]'#10'    procedure Apply(AAmount: Currency; APercent: Integer; AExpected: Currency);'#10, Text);
  Check.Contains('procedure TPriceTests.Apply(AAmount: Currency; APercent: Integer; AExpected: Currency);'#10, Text);
  Check.Contains('  Check.Equal(AExpected, Tested.Apply(AAmount, APercent));'#10, Text);
  Check.Equal('0', Selected);
end;

procedure TNewTestTests.ASecondTestForTheSame;
begin
  var Selected: string;
  var Once := Written(TestUnitText('PricesTests'), Routine(Unit1, 9), False, Selected);
  var Text := Written(Once, Routine(Unit1, 9), False, Selected);
  Check.Contains('    [Test]'#10'    procedure Apply;'#10'    [Test]'#10'    procedure Apply2;'#10'  end;'#10, Text);
  Check.Contains('end;'#10#10'procedure TPriceTests.Apply2;'#10, Text);
  Check.Equal('ToDo', Selected);
  Check.Equal(1, Length(Text.Split(['RegisterTests([TPriceTests])'])) - 1, 'registered once');
end;

procedure TNewTestTests.OldTestCaseKeepsItsWay;
begin
  var Selected: string;
  var Text := Written('unit PricesTests;' + NL + 'interface' + NL + 'uses LumiTests;' + NL + 'type' + NL + '  TPriceTest = class(TTestCase)' + NL +
    '  published' + NL + '    procedure TestOld;' + NL + '  end;' + NL + 'implementation' + NL + 'procedure TPriceTest.TestOld;' + NL + 'begin' + NL +
    'end;' + NL + 'initialization' + NL + '  RegisterTest(TPriceTest);' + NL + 'end.', Routine(Unit1, 9), True, Selected);
  Check.Contains('    procedure TestOld;'#10'    procedure TestApply;'#10'  end;', Text);
  Check.Contains('TCheck.Equal(ToDo, Tested.Apply(0, 0));', Text);
  Check.IsFalse(Text.Contains('[Test'));
end;

procedure TNewTestTests.AProcedure;
begin
  var Selected: string;
  Check.Contains('  Tested.Clear;'#10'  Test.NotWritten;'#10, Written(TestUnitText('PricesTests'), Routine(Unit1, 10), False, Selected));
  Check.Equal('Test.NotWritten;', Selected);
end;

procedure TNewTestTests.HiddenOnesHaveNone;
begin
  var Outline := autofree ParseOutline(Unit1);
  var Found: TTestedRoutine;
  var IsHidden: Boolean;
  for var Line in [6, 24] do
  begin
    Check.IsFalse(TestedRoutineAt(Outline, Line, Found, IsHidden), IntToStr(Line));
    Check.IsTrue(IsHidden, IntToStr(Line));
  end;
  Check.IsFalse(TestedRoutineAt(Outline, 3, Found, IsHidden));
  Check.IsFalse(IsHidden);
end;

procedure TNewTestTests.NothingElseChanges;
begin
  var Selected: string;
  var Before := 'unit PricesTests;'#10'interface'#10'uses LumiTests;'#10'const'#10'  Own = 1; { kept }'#10'implementation'#10 +
    'procedure Mine;'#10'begin'#10'end;'#10'initialization'#10'  Mine;'#10'finalization'#10'  Mine;'#10'end.'#10;
  var After := Written(Before, Routine(Unit1, 9), False, Selected).Split([#10]);
  var At := 0;
  for var Line in Before.Split([#10]) do
  begin
    while (At < Length(After)) and (After[At] <> Line) do
      Inc(At);
    Check.IsTrue(At < Length(After), 'gone: ' + Line);
    Inc(At);
  end;
  Check.Contains('  Mine;'#10'  RegisterTests([TPriceTests]);'#10#10'finalization'#10, string.Join(#10, After));
end;

procedure TDataTests.Cells(const ALine: string; AExpected: Integer);
begin
  Check.Equal(AExpected, Length(DataCellsOf(ALine)));
end;

procedure TDataTests.Aligned;
begin
  Check.Equal(string.Join('|', ['    [TestData(   1, ''a'',    True)]', '    [TestData(1200, ''long'', False)]', '    { word }']),
    string.Join('|', AlignedRows(['    [TestData(1, ''a'', True)]', '    [TestData(1200,''long'',  False )]', '    { word }'])));
end;

procedure TDataTests.Values(const AValue: string; AIsText: Boolean; const AExpected: string);
begin
  Check.Equal(AExpected, PascalValue(AValue, AIsText));
end;

procedure TDataTests.ControlLettersAsNumbers;
begin
  Check.Equal('''a''#13#10''b''', PascalValue('a'#13#10'b', True));
end;

procedure TDataTests.Expected(const ALine, AExpected: string);
begin
  var First, After: Integer;
  var Found := if ExpectedIn(ALine, First, After) then Copy(ALine, First, After - First) else '';
  Check.Equal(AExpected, Found);
end;

initialization
  RegisterTests([TPlaceTests, TNewTestTests, TDataTests]);
end.
