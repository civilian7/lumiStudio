/// <summary>System.MaskUtils: Delphi's edit-mask notation, the engine behind TMaskEdit and TField.EditMask.</summary>
unit MaskUtilsTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  TestChk,
  System.MaskUtils;
{$ENDREGION}

type
  TMaskUtilsTests = class(TTestCase)
  published
    procedure Fields_SaveAndBlank;
    procedure Separator_EscapedNotCounted;
    procedure Parse_PositionsAndRequired;
    procedure Parse_Directives_TakeNoPosition;
    procedure Parse_IntlLiterals;
    procedure Accept_ByKind;
    procedure Accept_CaseDirectives;
    procedure Template_BlankInInputs;
    procedure Format_InputOnly;
    procedure Format_WithLiterals;
    procedure Format_Reverse_FillsFromRight;
    procedure Format_RejectedCharLeavesBlank;
    procedure FormatMaskText_BlanksAsSpaces;
    procedure FormatMaskText_NoMask_ValueAsIs;
    procedure InputOf_TypedOnly;
    procedure MissingRequired_FirstEmpty;
    procedure ValueOf_OfWhatIsShown;
    procedure ShownOf_EveryWayAValueComes;
  end;

implementation

procedure TMaskUtilsTests.Fields_SaveAndBlank;
begin
  Chk.IsTrue(MaskGetMaskSave('000'), 'no fields: kept');
  Chk.IsTrue(MaskGetMaskSave('000;1;_'), '1: kept');
  Chk.IsFalse(MaskGetMaskSave('000;0;_'), '0: not kept');
  Chk.AreEqual('_', string(MaskGetMaskBlank('000')), 'default blank');
  Chk.AreEqual('*', string(MaskGetMaskBlank('000;0;*')), 'third field');
  Chk.AreEqual('_', string(MaskGetMaskBlank('000;0;')), 'empty third field');
end;

procedure TMaskUtilsTests.Separator_EscapedNotCounted;
begin
  Chk.AreEqual(-1, MaskGetFldSeparator('000'), 'none');
  Chk.AreEqual(4, MaskGetFldSeparator('000;0;_'), 'first');
  Chk.AreEqual(6, MaskGetFldSeparator('0\;00;0;_'), 'escaped one skipped');
  var Pattern := TEditMaskPattern.Parse('0\;0;0;_');
  Chk.AreEqual(3, Length(Pattern.Slots), 'the escaped ; is a literal position');
  Chk.AreEqual(';', string(Pattern.Slots[1].Literal), 'literal ;');
end;

procedure TMaskUtilsTests.Parse_PositionsAndRequired;
begin
  var Pattern := TEditMaskPattern.Parse('09#LlAaCc-');
  Chk.AreEqual(10, Length(Pattern.Slots), 'positions');
  Chk.IsTrue(Pattern.Slots[0].Required and not Pattern.Slots[1].Required and not Pattern.Slots[2].Required, '0 9 #');
  Chk.IsTrue(Pattern.Slots[3].Required and not Pattern.Slots[4].Required, 'L l');
  Chk.IsTrue(Pattern.Slots[5].Required and not Pattern.Slots[6].Required, 'A a');
  Chk.IsTrue(Pattern.Slots[7].Required and not Pattern.Slots[8].Required, 'C c');
  Chk.IsTrue(Pattern.Slots[9].Kind = mskLiteral, 'a literal');
  Chk.IsFalse(Pattern.IsInput(9), 'not an input');
  Chk.IsFalse(Pattern.IsInput(10), 'past the end');
end;

procedure TMaskUtilsTests.Parse_Directives_TakeNoPosition;
begin
  var Pattern := TEditMaskPattern.Parse('!>LL<>ll\0;0;_');
  Chk.IsTrue(Pattern.Reverse, '!');
  Chk.IsFalse(Pattern.SaveLiterals, 'not kept');
  Chk.AreEqual(5, Length(Pattern.Slots), 'directives take no position');
  Chk.IsTrue(Pattern.Slots[0].CharCase = mcsUpper, '>');
  Chk.IsTrue(Pattern.Slots[2].CharCase = mcsAsTyped, '<> turns case off');
  Chk.AreEqual('0', string(Pattern.Slots[4].Literal), '\0 is a literal');
end;

procedure TMaskUtilsTests.Parse_IntlLiterals;
begin
  var Pattern := TEditMaskPattern.Parse('00:00/_');
  Chk.AreEqual(string(FormatSettings.TimeSeparator), string(Pattern.Slots[2].Literal), ': time separator');
  Chk.AreEqual(string(FormatSettings.DateSeparator), string(Pattern.Slots[5].Literal), '/ date separator');
  Chk.AreEqual(' ', string(Pattern.Slots[6].Literal), '_ a space');
end;

procedure TMaskUtilsTests.Accept_ByKind;
begin
  var Pattern := TEditMaskPattern.Parse('0#LAC-');
  var Ch: Char := '5';
  Chk.IsTrue(Pattern.Accept(0, Ch), 'digit');
  Ch := 'x';
  Chk.IsFalse(Pattern.Accept(0, Ch), 'letter in a digit');
  Ch := '-';
  Chk.IsTrue(Pattern.Accept(1, Ch), 'sign in #');
  Ch := '한';
  Chk.IsTrue(Pattern.Accept(2, Ch), 'a Korean letter is a letter');
  Ch := '3';
  Chk.IsFalse(Pattern.Accept(2, Ch), 'digit in L');
  Chk.IsTrue(Pattern.Accept(3, Ch), 'digit in A');
  Ch := '@';
  Chk.IsFalse(Pattern.Accept(3, Ch), 'symbol in A');
  Chk.IsTrue(Pattern.Accept(4, Ch), 'symbol in C');
  Ch := '-';
  Chk.IsFalse(Pattern.Accept(5, Ch), 'nothing goes in a literal');
end;

procedure TMaskUtilsTests.Accept_CaseDirectives;
begin
  var Pattern := TEditMaskPattern.Parse('>L<L<>L');
  var Ch: Char := 'a';
  Pattern.Accept(0, Ch);
  Chk.AreEqual('A', string(Ch), 'upper');
  Ch := 'B';
  Pattern.Accept(1, Ch);
  Chk.AreEqual('b', string(Ch), 'lower');
  Ch := 'C';
  Pattern.Accept(2, Ch);
  Chk.AreEqual('C', string(Ch), 'as typed');
end;

procedure TMaskUtilsTests.Template_BlankInInputs;
begin
  var Pattern := TEditMaskPattern.Parse('(000)000-0000;0;*');
  Chk.AreEqual('(***)***-****', Pattern.Template(Pattern.Blank), 'template');
  Chk.AreEqual('', TEditMaskPattern.Parse('').Template('_'), 'no mask');
end;

procedure TMaskUtilsTests.Format_InputOnly;
begin
  Chk.AreEqual('(555)123-4567', MaskDoFormatText('(000)000-0000;0;_', '5551234567', '_'), 'all');
  Chk.AreEqual('(555)12_-____', MaskDoFormatText('(000)000-0000;0;_', '55512', '_'), 'short');
end;

procedure TMaskUtilsTests.Format_WithLiterals;
begin
  Chk.AreEqual('123-456', MaskDoFormatText('000-000;1;_', '123-456', '_'), 'literals matched');
  Chk.AreEqual('123-45_', MaskDoFormatText('000-000;1;_', '123-45', '_'), 'short');
end;

procedure TMaskUtilsTests.Format_Reverse_FillsFromRight;
begin
  Chk.AreEqual('__12', MaskDoFormatText('!9999;0;_', '12', '_'), 'from the right');
  Chk.AreEqual('12__', MaskDoFormatText('9999;0;_', '12', '_'), 'from the left');
end;

procedure TMaskUtilsTests.Format_RejectedCharLeavesBlank;
begin
  Chk.AreEqual('1_3', MaskDoFormatText('000;0;_', '1x3', '_'), 'x is not a digit');
  Chk.AreEqual('AB', MaskDoFormatText('>LL;0;_', 'ab', '_'), 'case applied');
end;

procedure TMaskUtilsTests.FormatMaskText_BlanksAsSpaces;
begin
  Chk.AreEqual('12 -  ', FormatMaskText('00#-00;0;_', '12'), 'spaces');
end;

procedure TMaskUtilsTests.FormatMaskText_NoMask_ValueAsIs;
begin
  Chk.AreEqual('abc', FormatMaskText('', 'abc'), 'no mask');
end;

procedure TMaskUtilsTests.InputOf_TypedOnly;
begin
  var Pattern := TEditMaskPattern.Parse('000-0000;0;_');
  Chk.AreEqual('1234', Pattern.InputOf('12_-34__'), 'typed characters');
  Chk.AreEqual('12', Pattern.InputOf('12'), 'shorter text');
end;

procedure TMaskUtilsTests.MissingRequired_FirstEmpty;
begin
  var Pattern := TEditMaskPattern.Parse('00-99;0;_');
  Chk.AreEqual(-1, Pattern.MissingRequired('12-__'), 'optional ones may be empty');
  Chk.AreEqual(1, Pattern.MissingRequired('1_-34'), 'second required');
  Chk.AreEqual(1, Pattern.MissingRequired('1'), 'past the text');
end;

procedure TMaskUtilsTests.ValueOf_OfWhatIsShown;

  function Value(const AMask, AShown: string): string;
  begin
    Result := '[' + TEditMaskPattern.Parse(AMask).ValueOf(AShown) + ']';
  end;

begin
  Chk.AreEqual('[]', Value('000-0000;1;_', '___-____'), 'nothing typed');
  Chk.AreEqual('[12 -    ]', Value('000-0000;1;_', '12_-____'));
  Chk.AreEqual('[123-4567]', Value('000-0000;1;_', '123-4567'));
  Chk.AreEqual('[12]', Value('000-0000;0;_', '12_-____'));
  Chk.AreEqual('[     67]', Value('000-0000;0;_', '___-__67'), 'the positions are kept');
  Chk.AreEqual('[67]', Value('!000-0000;0;_', '___-__67'), 'from the right');
  Chk.AreEqual('[]', Value('0000/00/00;1; ', '    -  -  '), 'a space as the blank');
end;

procedure TMaskUtilsTests.ShownOf_EveryWayAValueComes;

  function Shown(const AMask, AValue: string): string;
  begin
    Result := TEditMaskPattern.Parse(AMask).ShownOf(AValue);
  end;

begin
  for var Save in TArray<string>(['1', '0']) do
  begin
    var Mask := '000-0000;' + Save + ';_';
    Chk.AreEqual('___-____', Shown(Mask, ''), Save);
    Chk.AreEqual('123-4567', Shown(Mask, '1234567'), Save + ' without the literal');
    Chk.AreEqual('123-4567', Shown(Mask, '123-4567'), Save + ' with it');
    Chk.AreEqual('12_-____', Shown(Mask, '12 -    '), Save + ' spaces');
    Chk.AreEqual('12_-____', Shown(Mask, '12_-____'), Save + ' an underlined value saved before');
  end;
  Chk.AreEqual('12_-4567', Shown('000-0000;1;_', '12-4567'), 'a short part');
  Chk.AreEqual('123-4567', Shown('000-0000;1;_', '123-45678'), 'too long');
  Chk.AreEqual('___-__12', Shown('!000-0000;0;_', '12'), 'from the right');
  { what is shown comes back from its value }
  for var Mask in TArray<string>(['000-0000;1;_', '000-0000;0;_', '!999-9999;0;_', '(000) 000;1;_']) do
  begin
    var Pattern := TEditMaskPattern.Parse(Mask);
    for var Digits in TArray<string>(['', '1', ' 2', '123', '1 3 56', '123456']) do
    begin
      var Text := Pattern.ShownOf(Digits);
      Chk.AreEqual(Text, Pattern.ShownOf(Pattern.ValueOf(Text)), Mask + ' ' + Digits);
    end;
  end;
end;

initialization
  RegisterTest(TMaskUtilsTests);

end.
