/// <summary>The formats of FormatFloat for decimal numbers: <c>FormatBCD</c>, <c>TDecimal.Format</c> and <c>FormatCurr</c>; and the
///   decimal number a Double stands for.</summary>
unit NumberFormatTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Variants,
  System.Decimals,
  Data.DB,
  Data.FmtBcd,
  Data.MemoryDataSet,
  Vcl.Grid,
  Vcl.WinForms,
  fpcunit,
  testregistry,
  TestChk;
{$ENDREGION}

type
  TNumberFormatTests = class(TTestCase)
  private
    procedure Writes(const AExpected, AFormat, AValue: string);
  published
    procedure Literals;
    procedure Sections;
    procedure Digits;
    procedure Exponents;
    procedure NoFormat;
    procedure RoundedToNothing;
    procedure Halves;
    procedure LongNumbers;
    procedure Separators;
    procedure AsFormatFloat;
    procedure FormatFloat_EmptySections;
    procedure Fields;
    procedure Grid_LongNumber;
    procedure Double_IsTheNumberShown;
  end;

implementation

procedure TNumberFormatTests.Writes(const AExpected, AFormat, AValue: string);
begin
  var What := AFormat + ' of ' + AValue;
  Chk.AreEqual(AExpected, FormatBCD(AFormat, StrToBCD(AValue, TFormatSettings.Invariant)), What);
  Chk.AreEqual(AExpected, TDecimal.Parse(AValue).Format(AFormat), 'TDecimal: ' + What);
end;

procedure TNumberFormatTests.Literals;
begin
  Writes('일금 1,234,568 원', '"일금" #,##0 "원"', '1234567.895');
  Writes('-₩1,235', '₩#,##0', '-1234.5');
  Writes('-\1,235', '\#,##0', '-1234.5');
  Writes('12.50%', '0.00%', '12.5');
  Writes('123-4568', '000-0000', '1234567.895');
  Writes('a;b 5', '"a;b" 0', '5');
  Writes('abc', '"abc"', '5');
  Writes('5 개', '0'' 개', '5');
  Writes('it''s 5', '"it''s" 0', '5');
end;

procedure TNumberFormatTests.Sections;
begin
  Writes('-', '#,##0;(#,##0);-', '0');
  Writes('(1,235)', '#,##0;(#,##0);-', '-1234.5');
  Writes('1,235', '#,##0;(#,##0);-', '1234.5');
  Writes('0', '#,##0;(#,##0)', '0');
  Writes('neg', '#;neg', '-5');
  { an empty section is as none }
  Writes('-1,235', '#,##0;;Z', '-1234.5');
  Writes('Z', '#,##0;;Z', '0');
  Writes('-1,235', '#,##0;', '-1234.5');
  Writes('0', '#,##0;-#,##0;', '0');
  Writes('Z', '0;-0;Z;more', '0');
end;

procedure TNumberFormatTests.Digits;
begin
  Writes('1,234,567.9', '#,##0.0#', '1234567.895');
  Writes('1,234,567.895', '#,##0.0###', '1234567.895');
  Writes('.5', '#.##', '0.5');
  Writes('', '#.##', '0');
  Writes('0.5', '0.##', '0.5');
  Writes('5', '0.##', '5');
  Writes('00005', '00000', '5');
  Writes('0,005', '0,000', '5');
  Writes('1,234,568', '#,', '1234567.895');
  Writes('1,000,000', '#,##0', '999999.5');
  Writes('.04', '#.##', '0.04');
end;

procedure TNumberFormatTests.Exponents;
begin
  Writes('1.23E+06', '0.00E+00', '1234567.895');
  Writes('1.23E06', '0.00E-00', '1234567.895');
  Writes('-4.00E-03', '0.00E+00', '-0.004');
  Writes('0.00E+00', '0.00E+00', '0');
  Writes('1.2e+6', '0.0e+0', '1234567.895');
  Writes('123.5E+04', '##0.0E+00', '1234567.895');
  Writes('1.00E+03', '0.00E+00', '999.995');
  { no exponent }
  Writes('5E0', '0E0', '5');
end;

procedure TNumberFormatTests.NoFormat;
begin
  Writes('1234567.895', '', '1234567.895');
  Writes('-0.004', '', '-0.004');
  Writes('0', '', '0');
  Writes('100', '', '100');
  Writes('12345678901234567890.123456789', '', '12345678901234567890.123456789');
  Writes('0.0000000001', '', '0.0000000001');
end;

procedure TNumberFormatTests.RoundedToNothing;
begin
  Writes('0', '0', '-0.4');
  Writes('0.00', '#,##0.00', '-0.004');
  Writes('$0', '$0', '-0.4');
  { the section is that of the number itself }
  Writes('(0.00)', '0.00;(0.00);-', '-0.004');
  Writes('0.00', '0.00;(0.00);-', '0.004');
  Chk.AreEqual('0.00', FormatFloat('0.00', -0.004));
  Chk.AreEqual('(0.00)', FormatFloat('0.00;(0.00);-', -0.004));
  Chk.AreEqual('0', FormatCurr('0', -0.4));
end;

procedure TNumberFormatTests.Halves;
begin
  Writes('1.01', '0.00', '1.005');
  Writes('-1.01', '0.00', '-1.005');
  Writes('3', '0', '2.5');
  Writes('-3', '0', '-2.5');
  Writes('1.00', '0.00', '1.0049999999999999999');
  Chk.AreEqual('1.01', FormatCurr('0.00', 1.005));
end;

procedure TNumberFormatTests.LongNumbers;
begin
  Writes('12,345,678,901,234,567,890.12', '#,##0.00', '12345678901234567890.123456789');
  Writes('1.23456789012345678901E+19', '0.00000000000000000000E+00', '12345678901234567890.123');
  Writes(StringOfChar('9', 63), '0', StringOfChar('9', 63));
  Writes('1' + StringOfChar('0', 63), '0', StringOfChar('9', 62) + '9.5');
  Chk.AreEqual('922,337,203,685,477.5807', FormatCurr('#,##0.0000', High(Currency)));
  Chk.AreEqual('-922,337,203,685,477.5808', FormatCurr('#,##0.0000', Low(Currency)));
end;

procedure TNumberFormatTests.Separators;
begin
  var German := TFormatSettings.Invariant;
  German.DecimalSeparator := ',';
  German.ThousandSeparator := '.';
  Chk.AreEqual('1.234.567,90', TDecimal.Parse('1234567.895').Format('#,##0.00', German));
  German.ThousandSeparator := #0;
  Chk.AreEqual('1234567,90', TDecimal.Parse('1234567.895').Format('#,##0.00', German));
end;

{ formats and numbers of all kinds: to the letter what FormatFloat writes. It may differ where a number lies exactly between
  two: a Double is a little above or below }
procedure TNumberFormatTests.AsFormatFloat;
const
  Pieces: array[0..15] of string = ('0', '#', '0', '#', '0', '#,##0', '.', '.0', '.0#', ',', ' ', '"a.0"', '$', '%', 'x', '''q''');
  Ends: array[0..7] of string = ('', '', '', '', 'E+0', 'E-00', 'e+000', 'E0');
  Rounds = 200000;

  function Section: string;
  begin
    Result := '';
    for var I := 1 to 1 + Random(5) do
      Result := Result + Pieces[Random(Length(Pieces))];
    Result := Result + Ends[Random(Length(Ends))];
  end;

begin
  RandSeed := 20261228;
  var Between := 0;
  var Compared := 0;
  for var I := 1 to Rounds do
  begin
    var Mask := Section;
    for var J := 1 to Random(4) do
      Mask := Mask + ';' + (if Random(5) = 0 then '' else Section);

    var Digits := 1 + Random(12);
    var Text := '';
    for var J := 1 to Digits do
      Text := Text + Char(Ord('0') + (if Random(4) = 0 then 9 else Random(10)));
    if Random(3) > 0 then
      Insert('.', Text, 1 + Random(Digits));
    if Text[1] = '.' then
      Text := '0' + Text;
    if Random(12) = 0 then
      Text := '0';
    if Random(2) = 0 then
      Text := '-' + Text;

    var Exact := TDecimal.Parse(Text);
    var Real := StrToFloat(Text, TFormatSettings.Invariant);
    { without a format a Double has an exponent, from 15 digits and below 0.0001 }
    if Mask.Split([';'])[0] = '' then
      Continue;
    { nor are more than its 15 digits those of the number }
    var Places := 0;
    for var Part in Mask.Split([';']) do
      Places := Max(Places, Part.CountChar('0') + Part.CountChar('#'));
    if Places + Exact.IntegerDigits > 15 then
      Continue;
    Inc(Compared);
    var Expected := FormatFloat(Mask, Real);
    var Written := Exact.Format(Mask);
    if Written = Expected then
      Continue;

    Inc(Between);
    var Less := if Exact.IsNegative then Exact + TDecimal.Parse('0.0000000000000000001')
      else Exact - TDecimal.Parse('0.0000000000000000001');
    Chk.AreEqual(Expected, Less.Format(Mask), Mask + ' of ' + Text + ' was ' + Written);
  end;
  Chk.IsTrue(Compared > Rounds div 2, Compared.ToString + ' compared');
  Chk.IsTrue(Between < Rounds div 50, Between.ToString + ' between two');
end;

procedure TNumberFormatTests.FormatFloat_EmptySections;
begin
  Chk.AreEqual('-1,235', FormatFloat('#,##0;', -1234.5));
  Chk.AreEqual('-1235', FormatFloat('0;;Z', -1234.5));
  Chk.AreEqual('Z', FormatFloat('0;;Z', 0));
  Chk.AreEqual('0', FormatFloat('0;-0;', 0));
  Chk.AreEqual('Z', FormatFloat('0;-0;Z;more', 0));
end;

procedure TNumberFormatTests.Fields;
begin
  var Table := TMemoryDataSet.Create(nil);
  try
    Table.AddField('Long', ftFMTBcd, 4);
    Table.AddField('Money', ftBCD, 4);
    Table.Open;
    Table.Append;
    Table.FieldByName('Long').AsString := '-12345678901234567890.1250';
    Table.FieldByName('Money').AsCurrency := 922337203685477.5807;
    for var Field in Table.Fields do
      (Field as TNumericField).DisplayFormat := '"₩" #,##0.00#;(#,##0.00)';
    Chk.AreEqual('(12,345,678,901,234,567,890.13)', Table.FieldByName('Long').DisplayText);
    Chk.AreEqual('₩ 922,337,203,685,477.581', Table.FieldByName('Money').DisplayText);

    { no noise of the Double }
    Table.FieldByName('Long').AsFloat := 0.1;
    Chk.AreEqual('0.1', Table.FieldByName('Long').AsString);
  finally
    Table.Free;
  end;
end;

procedure TNumberFormatTests.Grid_LongNumber;
begin
  var Form := TForm.Create(nil);
  try
    var Grid := TGrid.Create(Form);
    Grid.Parent := Form;
    var Column := Grid.Columns.AddColumn('Amount', 100);
    Column.ColumnType := ctNumber;
    Column.DisplayFormat := '#,##0.00';
    Grid.RowCount := 2;
    Grid.Cells[0, 0] := '12345678901234567890.123';
    Grid.Cells[0, 1] := '1234.5';
    { what is found is what is shown }
    Grid.FindText := '12,345,678,901,234,567,890.12';
    Chk.IsTrue(Grid.IsFindMatch(0, 0), 'long');
    Grid.FindText := '1,234.50';
    Chk.IsTrue(Grid.IsFindMatch(0, 1), 'short');
  finally
    Form.Free;
  end;
end;

procedure TNumberFormatTests.Double_IsTheNumberShown;

  procedure Stands(const AExpected: string; AValue: Double);
  begin
    Chk.AreEqual(AExpected, string(BCDToStr(DoubleToBCD(AValue), TFormatSettings.Invariant)));
    Chk.AreEqual(AExpected, string(BCDToStr(VarToBCD(AValue), TFormatSettings.Invariant)), 'Variant');
    Chk.AreEqual(AExpected, FloatToDecimal(AValue).ToString, 'TDecimal');
  end;

begin
  Stands('1.1', 1.1);
  Stands('-0.1', -0.1);
  Stands('0', 0);
  { the additions of Doubles, written out: a constant would be folded }
  var Tenth: Double := 0.1;
  var Fifth: Double := 0.2;
  Stands('0.3', Tenth + Fifth);
  Stands('0.333333333333333', 1 / 3);
  Stands('9007199254740991', 9007199254740991);
  Stands('922337203685.4775', 922337203685.4775);
  Stands('0.00000000000000000001', 1E-20);
  Stands('10000000000000000000000', 1E22);

  var Quotient: Variant := VarFMTBcdCreate(StrToBCD('12345678901234567.89', TFormatSettings.Invariant));
  var ByReal := VarToBCD(Quotient) / Double(1.1);
  var ByText := VarToBCD(Quotient) / StrToBCD('1.1', TFormatSettings.Invariant);
  Chk.AreEqual(string(BCDToStr(ByText)), string(BCDToStr(ByReal)));
end;

initialization
  RegisterTest(TNumberFormatTests);
end.
