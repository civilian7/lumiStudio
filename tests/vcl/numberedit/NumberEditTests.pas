{ TNumberEdit: what typing, pasting, stepping and leaving do to the text, the caret and the value. The field's own edit,
  TDBNumberEdit, beside the types of field it takes its rules from. }
unit NumberEditTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Decimals,
  System.Hangul,
  System.Math,
  System.UITypes,
  System.Variants,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.D2D1,
  Data.DB,
  Data.FmtBcd,
  Data.MemoryDataSet,
  fpcunit,
  testregistry,
  TestChk,
  OwnDesktop,
  Vcl.Graphics,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Buttons,
  Vcl.Calculator,
  Vcl.Direct2D,
  Vcl.Forms,
  Vcl.Edit,
  Vcl.Labels,
  Vcl.NumberEdit,
  Vcl.DataControls,
  Vcl.DbExtraCtrls,
  Vcl.DBGrids,
  Vcl.DbNumberEdit,
  Vcl.PopupControl,
  Vcl.Samples.Spin,
  Vcl.UIAProvider;
{$ENDREGION}

type
  { what a test may look at from inside }
  TOpenEdit = class(TNumberEdit)
  public
    property AllowEmpty;
    procedure Paste(const AText: string);
    function Copied: string;
    function Seen: string;
    { True: the box does not use the key, it is the form's }
    function LetsGo(AKey: Word; AShift: TShiftState = []): Boolean;
  end;

  TNumberEditTests = class(TTestCase)
  private
    FChanges: Integer;
    FEdit: TOpenEdit;
    FHost: TForm;
    FOther: TEdit;
    FSaved: TFormatSettings;
    procedure Changed(ASender: TObject);
    { the locale of the PC: the decimal point and the thousands separator }
    procedure Locale(APoint, AGroup: Char);
    procedure Press(AKey: Word);
    { each letter as a key would send it: '<' is Backspace }
    procedure Say(const AText: string);
    { Say into an empty edit, and what it shows: the caret is |, a selection is in [] }
    function  Typed(const AText: string): string;
    function  State: string;
    function  Pasted(const AText: string): string;
    procedure Leave;
    function  Reloaded(AEdit: TComponent): TNumberEdit;
  protected
    procedure SetUp; override;
    procedure RunBare; override;
    procedure TearDown; override;
  published
    procedure Whole_EveryInt64;
    procedure Whole_TooManyDigitsAreRefused;
    procedure Currency_TheEnds;
    procedure Decimal_ManyDigits;
    procedure Values_InAndOut;
    procedure Values_WhatDoesNotFit;
    procedure Hidden_DecimalsAreKeptAndTold;
    procedure Typing_CommasAndTheCaret;
    procedure Typing_DeletesOverACommaAndAPoint;
    procedure Typing_DecimalPlaces;
    procedure Typing_DigitsKeepTheirPlace;
    procedure Typing_CommasOfOnesOwn;
    procedure Typing_SignsBetweenDigits;
    procedure Fault_StaysUntilCorrected;
    procedure Fault_Undone;
    procedure Fault_Field;
    procedure Calculator_PlainNumberIsNotRounded;
    procedure Spin_DigitsKeepTheirPlace;
    procedure Spin_LookingChangesNothing;
    procedure Spin_Locale;
    procedure CalcEdit_DigitsKeepTheirPlace;
    procedure Typing_TheSign;
    procedure Typing_OverASelection;
    procedure Typing_Units;
    procedure Typing_FullWidth;
    procedure Typing_UndoAndRedo;
    procedure Locale_German;
    procedure Locale_French;
    procedure Locale_ChangedWhileShown;
    procedure Paste_WhatIsANumber;
    procedure Paste_WhatIsNotOne;
    procedure Paste_NeverRounds;
    procedure Paste_WhatIsRefusedIsTold;
    procedure Paste_InTheMiddle;
    procedure Copy_WithoutSeparators;
    procedure Leaving_PadsWithoutAChange;
    procedure Range_ShownAsAnError;
    procedure Range_Clamped;
    procedure Range_ZeroIsALimit;
    procedure Steps;
    procedure Steps_ArrowsOnlyWithTheButtons;
    procedure Steps_FromEmpty;
    procedure Expression_EnterMakesItTheValue;
    procedure Expression_ExactAndRounded;
    procedure Expression_ValueWaitsForTheEnd;
    procedure Expression_WrongOneStays;
    procedure Expression_LeavingAndEsc;
    procedure Expression_StartsOnlyAFreshEntry;
    procedure Expression_EditingItsText;
    procedure Expression_Locale;
    procedure Expression_RangeSignAndSize;
    procedure Expression_PasteAndCopy;
    procedure Expression_UndoAndRedo;
    procedure Expression_StepsAndCalculator;
    procedure Expression_FromCode;
    procedure Expression_SwitchedOff;
    procedure Expression_Field;
    procedure Calculator_TakesAndGives;
    procedure Calculator_WithoutItsButton;
    procedure Calculator_InAWindowOfItsOwn;
    procedure Calculator_KeysShowAllOfTheirCaption;
    procedure Shown_WhenLeft;
    procedure Empty_IsNotZero;
    procedure Form_KeepsTheValue;
    procedure Changes_AreTold;
    procedure Uia_ValueAndRange;
    procedure Reading_InKorean;
    procedure Field_RulesComeFromItsType;
    procedure Field_NullAndBcd;
    procedure Field_LeftAloneStays;
    procedure Field_LookingChangesNothing;
    procedure Field_Limits;
    procedure Field_DecimalLoss;
  end;

implementation

function TOpenEdit.Copied: string;
begin
  Result := ClipboardText;
end;

procedure TOpenEdit.Paste(const AText: string);
begin
  PasteText(AText);
end;

function TOpenEdit.LetsGo(AKey: Word; AShift: TShiftState): Boolean;
begin
  var Key := AKey;
  KeyDown(Key, AShift);
  Result := Key = AKey;
end;

function TOpenEdit.Seen: string;
begin
  Result := ShownText;
end;

procedure TNumberEditTests.RunBare;
const
  INPUT_TESTS = 'Whole_TooManyDigitsAreRefused,Currency_TheEnds,Hidden_DecimalsAreKeptAndTold,Typing_CommasAndTheCaret,' +
    'Typing_DeletesOverACommaAndAPoint,Typing_DecimalPlaces,Typing_TheSign,Typing_OverASelection,Typing_Units,' +
    'Typing_FullWidth,Typing_UndoAndRedo,Locale_German,Locale_French,Locale_ChangedWhileShown,Paste_WhatIsANumber,' +
    'Paste_WhatIsNotOne,Paste_NeverRounds,Paste_WhatIsRefusedIsTold,Typing_DigitsKeepTheirPlace,' +
    'Typing_CommasOfOnesOwn,Typing_SignsBetweenDigits,Fault_StaysUntilCorrected,Fault_Undone,Fault_Field,' +
    'Calculator_PlainNumberIsNotRounded,Spin_DigitsKeepTheirPlace,Spin_Locale,CalcEdit_DigitsKeepTheirPlace,Paste_InTheMiddle,Copy_WithoutSeparators,Leaving_PadsWithoutAChange,' +
    'Range_ShownAsAnError,Range_Clamped,Range_ZeroIsALimit,Steps,Steps_ArrowsOnlyWithTheButtons,Steps_FromEmpty,Calculator_TakesAndGives,Calculator_WithoutItsButton,Calculator_InAWindowOfItsOwn,Calculator_KeysShowAllOfTheirCaption,Shown_WhenLeft,' +
    'Expression_EnterMakesItTheValue,Expression_ExactAndRounded,Expression_ValueWaitsForTheEnd,Expression_WrongOneStays,' +
    'Expression_LeavingAndEsc,Expression_StartsOnlyAFreshEntry,Expression_EditingItsText,Expression_Locale,' +
    'Expression_RangeSignAndSize,Expression_PasteAndCopy,Expression_UndoAndRedo,Expression_StepsAndCalculator,' +
    'Expression_FromCode,Expression_SwitchedOff,Expression_Field,' +
    'Empty_IsNotZero,Changes_AreTold,Field_RulesComeFromItsType,Field_NullAndBcd,Field_LeftAloneStays,Field_Limits,Field_DecimalLoss';
begin
  if not RanOnOwnDesktop(Self, INPUT_TESTS) then
    inherited RunBare;
end;

procedure TNumberEditTests.SetUp;
begin
  FSaved := FormatSettings;
  Locale('.', ',');
  FormatSettings.CurrencyDecimals := 0;
  FormatSettings.CurrencyString := '₩';
  FormatSettings.CurrencyFormat := 0;

  Application.Unattended := True;
  FHost := TForm.CreateNew(nil);
  FHost.SetBounds(0, 0, 400, 300);
  FEdit := TOpenEdit.Create(FHost);
  FEdit.Parent := FHost;
  FEdit.SetBounds(0, 0, 220, 30);
  FOther := TEdit.Create(FHost);
  FOther.Parent := FHost;
  FOther.SetBounds(0, 200, 220, 30);
  FHost.Show;
  FEdit.SetFocus;
  Application.ProcessMessages;
  FEdit.OnChange := Changed;
  FChanges := 0;
end;

procedure TNumberEditTests.TearDown;
begin
  FreeAndNil(FHost);
  FormatSettings := FSaved;
end;

procedure TNumberEditTests.Changed(ASender: TObject);
begin
  Inc(FChanges);
end;

procedure TNumberEditTests.Locale(APoint, AGroup: Char);
begin
  FormatSettings.DecimalSeparator := APoint;
  FormatSettings.ThousandSeparator := AGroup;
end;

procedure TNumberEditTests.Press(AKey: Word);
begin
  SendMessage(FEdit.Handle, WM_KEYDOWN, AKey, 1);
end;

procedure TNumberEditTests.Say(const AText: string);
begin
  for var Letter in AText do
    SendMessage(FEdit.Handle, WM_CHAR, if Letter = '<' then 8 else Ord(Letter), 1);
end;

function TNumberEditTests.State: string;
begin
  Result := FEdit.Text;
  if FEdit.SelLength > 0 then
  begin
    Insert(']', Result, FEdit.SelStart + FEdit.SelLength + 1);
    Insert('[', Result, FEdit.SelStart + 1);
  end
  else
    Insert('|', Result, FEdit.SelStart + 1);
end;

function TNumberEditTests.Typed(const AText: string): string;
begin
  FEdit.ValueText := '';
  Say(AText);
  Result := State;
end;

function TNumberEditTests.Pasted(const AText: string): string;
begin
  FEdit.ValueText := '7';
  FEdit.SelectAll;
  FEdit.Paste(AText);
  Result := FEdit.ValueText;
end;

procedure TNumberEditTests.Leave;
begin
  FOther.SetFocus;
  Application.ProcessMessages;
end;

function TNumberEditTests.Reloaded(AEdit: TComponent): TNumberEdit;
begin
  var Stream := autofree TMemoryStream.Create;
  Stream.WriteComponent(AEdit);
  Stream.Position := 0;
  Result := TNumberEdit.Create(nil);
  Stream.ReadComponent(Result);
end;

procedure TNumberEditTests.Whole_EveryInt64;
begin
  FEdit.AsInteger := High(Int64);
  Chk.AreEqual('9,223,372,036,854,775,807', FEdit.Text);
  Chk.AreEqual(High(Int64), FEdit.AsInteger);
  FEdit.AsInteger := Low(Int64);
  Chk.AreEqual('-9,223,372,036,854,775,808', FEdit.Text);
  Chk.AreEqual(Low(Int64), FEdit.AsInteger);
  Chk.AreEqual('-9223372036854775808', FEdit.ValueText);
end;

procedure TNumberEditTests.Whole_TooManyDigitsAreRefused;
begin
  Chk.AreEqual('9,223,372,036,854,775,807|', Typed('9223372036854775807'));
  Chk.AreEqual('9,223,372,036,854,775,808|', Typed('9223372036854775808'), 'without its last digit it would be a tenth');
  Chk.AreNotEqual('', FEdit.ErrorText);
  Chk.IsFalse(FEdit.LeaveByKey);
  Chk.AreEqual('-9,223,372,036,854,775,808|', Typed('-9223372036854775808'));
end;

procedure TNumberEditTests.Currency_TheEnds;
begin
  FEdit.NumberKind := nkCurrency;
  var Most: Currency;
  PInt64(@Most)^ := High(Int64);
  FEdit.AsCurrency := Most;
  Chk.AreEqual('922,337,203,685,477.5807', FEdit.Text);
  Chk.IsTrue(FEdit.AsCurrency = Most);
  Chk.AreEqual('922,337,203,685,477.5808|', Typed('922337203685477.5808'));
  Chk.IsFalse(FEdit.LeaveByKey, 'too large');
  Chk.AreEqual('1.23456|', Typed('1.23456'));
  Chk.IsFalse(FEdit.LeaveByKey, 'four decimals');

  FormatSettings.CurrencyDecimals := 2;
  FEdit.Value := 5;
  Chk.AreEqual('5.00', FEdit.Text, 'as many decimals as the locale');
end;

procedure TNumberEditTests.Decimal_ManyDigits;
begin
  FEdit.NumberKind := nkDecimal;
  FEdit.ValueText := '12345678901234567890123.4567890123';
  Chk.AreEqual('12,345,678,901,234,567,890,123.4567890123', FEdit.Text);
  Chk.AreEqual('12345678901234567890123.4567890123', FEdit.ValueText);
  Chk.AreEqual('12345678901234567890123.4567890123', string(BCDToStr(FEdit.AsBcd, TFormatSettings.Invariant)));
  FEdit.AsBcd := StrToBCD('-0.00000000000000000001', TFormatSettings.Invariant);
  Chk.AreEqual('-0.00000000000000000001', FEdit.ValueText);
end;

procedure TNumberEditTests.Values_InAndOut;
begin
  FEdit.NumberKind := nkFloat;
  var Sum := FEdit.Value;
  for var I := 1 to 10 do
  begin
    FEdit.AsFloat := 0.1;
    Sum := Sum + FEdit.Value;
  end;
  Chk.IsTrue(Sum = 1, 'ten tenths');

  FEdit.Value := 1234.5;
  Chk.AreEqual('1,234.5', FEdit.Text);
  Chk.AreEqual(1234.5, FEdit.AsFloat, 0);
  Chk.AreEqual(Integer(varDouble), VarType(FEdit.AsVariant));
  FEdit.AsVariant := Null;
  Chk.IsTrue(FEdit.IsEmpty);
  Chk.IsTrue(VarIsNull(FEdit.AsVariant));
  Chk.IsTrue(FEdit.ValueOr(7) = 7);
  FEdit.AsVariant := '12.5';
  Chk.AreEqual('12.5', FEdit.ValueText);
  FEdit.AsVariant := 3;
  Chk.IsTrue(FEdit.ValueOr(7) = 3);

  FEdit.NumberKind := nkInteger;
  Chk.AreEqual(Integer(varInt64), VarType(FEdit.AsVariant));
  FEdit.Text := '1234';
  Chk.AreEqual('1,234', FEdit.Text, 'a text from code');
end;

procedure TNumberEditTests.Values_WhatDoesNotFit;
begin
  FEdit.Value := 5;
  Chk.WillRaise(procedure begin FEdit.Value := 1.5; end, ERangeError, 'a fraction in a whole number');
  Chk.WillRaise(procedure begin FEdit.ValueText := '9223372036854775808'; end, ERangeError);
  Chk.WillRaise(procedure begin FEdit.ValueText := 'abc'; end, EConvertError);
  Chk.WillRaise(procedure begin FEdit.Text := 'abc'; end, EConvertError);
  Chk.AreEqual('5', FEdit.Text, 'and nothing changed');

  FEdit.NumberKind := nkFloat;
  FEdit.Value := 2.5;
  Chk.WillRaise(procedure begin FEdit.AsInteger.ToString; end, ERangeError, 'read as a whole number');
  FEdit.NumberKind := nkCurrency;
  Chk.WillRaise(procedure begin FEdit.ValueText := '0.00001'; end, ERangeError);
  Chk.WillRaise(procedure begin FEdit.ValueText := '922337203685478'; end, ERangeError);
end;

procedure TNumberEditTests.Hidden_DecimalsAreKeptAndTold;
begin
  FEdit.NumberKind := nkFloat;
  FEdit.DecimalPlaces := 0;
  FEdit.Value := 1234.4;
  Chk.AreEqual('1,234', FEdit.Text);
  Chk.IsTrue(FEdit.HasHiddenDecimals);
  Chk.AreEqual('1234.4', FEdit.ValueText);

  { looked at, not touched }
  Leave;
  FEdit.SetFocus;
  Leave;
  Chk.AreEqual('1234.4', FEdit.ValueText);
  Chk.AreEqual(1, FChanges, 'only the assignment');

  { edited: the value is what is shown; taken back, it is the old one }
  FEdit.SetFocus;
  Press(VK_END);
  Say('5');
  Chk.AreEqual('12345', FEdit.ValueText);
  Chk.IsFalse(FEdit.HasHiddenDecimals);
  FEdit.Undo;
  Chk.AreEqual('1234.4', FEdit.ValueText);
  Say('5<');
  Chk.AreEqual('1234', FEdit.ValueText, 'typed back by hand');

  FEdit.Value := 1234.4;
  Chk.AreEqual('1234.4', FEdit.ValueText, 'over the same text');
  FEdit.DecimalPlaces := 1;
  Chk.AreEqual('1,234.4', FEdit.Text);
  Chk.IsFalse(FEdit.HasHiddenDecimals);
end;

procedure TNumberEditTests.Typing_CommasAndTheCaret;
begin
  Chk.AreEqual('1,234|', Typed('1234'));
  Chk.AreEqual('1,234,567|', Typed('1234567'));
  FEdit.SelStart := 3;
  Say('9');
  Chk.AreEqual('12,9|34,567', State, 'behind the same digit');
  FEdit.SelStart := 0;
  Say('8');
  Chk.AreEqual('8|12,934,567', State);

  Chk.AreEqual('7|', Typed('007'));
  Chk.AreEqual('0|', Typed('00'));

  FEdit.ThousandSeparator := False;
  Chk.AreEqual('1234567|', Typed('1234567'));
end;

procedure TNumberEditTests.Typing_DeletesOverACommaAndAPoint;
begin
  FEdit.NumberKind := nkFloat;
  Typed('1234567');
  FEdit.SelStart := 6;
  Say('<');
  Chk.AreEqual('123|,567', State, 'Backspace over the comma takes the digit before it');
  Typed('1234567');
  FEdit.SelStart := 1;
  Press(VK_DELETE);
  Chk.AreEqual('1|34,567', State, 'Delete takes the digit after it');

  Typed('12.34');
  FEdit.SelStart := 3;
  Say('<');
  Chk.AreEqual('12|.34', State, 'the point stays while there are decimals');
  Press(VK_DELETE);
  Chk.AreEqual('12.|34', State);
  Chk.AreEqual('12|', Typed('12.<'));

  FEdit.NumberKind := nkCurrency;
  FEdit.ValueText := '922337203685477.5807';
  FEdit.SelectRange(19, 20);
  Press(VK_DELETE);
  Chk.AreEqual('922337203685477.5807', FEdit.ValueText, 'without the point it would not fit');
end;

procedure TNumberEditTests.Typing_DecimalPlaces;
begin
  FEdit.NumberKind := nkFloat;
  FEdit.DecimalPlaces := 2;
  Chk.AreEqual('1,234.567|', Typed('1234.567'), 'not cut in silence');
  Chk.IsFalse(FEdit.LeaveByKey);
  Chk.AreEqual('0.5|', Typed('.5'));
  Chk.AreEqual('1.25|', Typed('1..25'), 'the point pressed twice');
  FEdit.SelStart := 1;
  Say('.');
  Chk.AreEqual('1.|25', State, 'over the point that is there');
  Chk.AreEqual('1,234,567.89|', Typed('1234567.89'), 'no commas in the decimals');
  Typed('123456');
  FEdit.SelStart := 2;
  Say('.');
  Chk.AreEqual('12.|3456', State, 'four decimals are too many');
  Chk.AreNotEqual('', FEdit.ErrorText);

  FEdit.DecimalPlaces := -1;
  Chk.AreEqual('123,456,789.012345|', Typed('123456789.012345'), 'fifteen digits in a real');
  Chk.IsTrue(FEdit.LeaveByKey);
  Chk.AreEqual('123,456,789.0123456|', Typed('123456789.0123456'));
  Chk.IsFalse(FEdit.LeaveByKey, 'sixteen');
end;

procedure TNumberEditTests.Typing_TheSign;
begin
  Chk.AreEqual('-5|', Typed('-5'));
  Chk.AreEqual('-5|', Typed('5-'));
  Chk.AreEqual('5|', Typed('5--'));
  Typed('1234');
  FEdit.SelStart := 2;
  Say('-');
  Chk.AreEqual('-1,|234', State);
  Say('-');
  Chk.AreEqual('1,|234', State);
  Typed('-5');
  FEdit.SelStart := 0;
  Say('3');
  Chk.AreEqual('-3|5', State, 'nothing goes before the sign');

  Typed('-');
  Chk.IsTrue(FEdit.IsEmpty);
  Leave;
  Chk.AreEqual('', FEdit.Text, 'a sign alone is no value');

  FEdit.SetFocus;
  FEdit.AllowNegative := False;
  Chk.AreEqual('5|', Typed('-5'));
  FEdit.Value := -3;
  Chk.AreEqual('-3', FEdit.ValueText, 'code still may');
end;

procedure TNumberEditTests.Typing_OverASelection;
begin
  FEdit.Value := 1234;
  Leave;
  FEdit.SetFocus;
  Chk.AreEqual('[1,234]', State, 'selected on entry');
  Say('9');
  Chk.AreEqual('9|', State);
  FEdit.SelectAll;
  Say('-');
  Chk.AreEqual('-|', State, 'starts anew');
  Typed('1234567');
  FEdit.SelectRange(2, 6);
  Say('0');
  Chk.AreEqual('10|,567', State);
end;

procedure TNumberEditTests.Typing_Units;
begin
  Chk.AreEqual('15|', Typed('15ka'));
  FEdit.UnitKeys := ukThousands;
  Chk.AreEqual('15,000|', Typed('15k'));
  Chk.AreEqual('2,000,000|', Typed('2m'));
  FEdit.UnitKeys := ukKorean;
  FEdit.NumberKind := nkCurrency;
  Chk.AreEqual('15,000|', Typed('1.5a'));
  Chk.AreEqual('300,000,000|', Typed('3d'));
  Chk.AreEqual('3,000|', Typed('3천'));
  Chk.AreEqual('92,233,720,368,500,000,000|', Typed('922337203685d'), 'more than fits');
  Chk.IsFalse(FEdit.LeaveByKey, 'not a value without its unit');
  FEdit.NumberKind := nkInteger;
  Chk.AreEqual('15,000|', Typed('1.5a'), 'a whole number too');
end;

procedure TNumberEditTests.Typing_FullWidth;
begin
  FEdit.NumberKind := nkFloat;
  Chk.AreEqual('-1,234.5|', Typed('－１２３４．５'));
end;

procedure TNumberEditTests.Typing_UndoAndRedo;
begin
  FEdit.Value := 100;
  FEdit.SelectAll;
  Say('2');
  Chk.AreEqual('2', FEdit.Text);
  FEdit.Undo;
  Chk.AreEqual('100', FEdit.Text);
  FEdit.Redo;
  Chk.AreEqual('2', FEdit.Text);
  FEdit.Clear;
  Chk.IsTrue(FEdit.IsEmpty);
  FEdit.Undo;
  Chk.AreEqual('2', FEdit.Text);
end;

procedure TNumberEditTests.Locale_German;
begin
  Locale(',', '.');
  FEdit.NumberKind := nkFloat;
  Chk.AreEqual('1.234,5|', Typed('1234,5'));
  Chk.AreEqual('1234.5', FEdit.ValueText);
  Chk.AreEqual('12.345|', Typed('12.345'), 'the point is the thousands separator there');
  Typed('12');
  Press(VK_DECIMAL);
  Say('.5');
  Chk.AreEqual('12,5|', State, 'but on the keypad it is the decimal point');
  Chk.AreEqual('1234.5', Pasted('1.234,5'));
  Chk.AreEqual('7', Pasted('1.5'), 'not 15');
end;

procedure TNumberEditTests.Locale_French;
begin
  Locale(',', #$00A0);
  FEdit.NumberKind := nkFloat;
  Chk.AreEqual('1'#$00A0'234,5|', Typed('1234.5'));
  Chk.AreEqual('1234567.25', Pasted('1 234'#$202F'567,25'));
  Chk.AreEqual('1234.5', Pasted('1'#$00A0'234,5'));
end;

procedure TNumberEditTests.Locale_ChangedWhileShown;
begin
  FEdit.NumberKind := nkFloat;
  FEdit.Value := 1234.5;
  Locale(',', '.');
  Chk.AreEqual('1234.5', FEdit.ValueText);
  Leave;
  Chk.AreEqual('1.234,5', FEdit.Text);
  Chk.AreEqual('1234.5', FEdit.ValueText);
end;

procedure TNumberEditTests.Paste_WhatIsANumber;
begin
  FEdit.NumberKind := nkFloat;
  Chk.AreEqual('1234500', Pasted('₩1,234,500원'));
  Chk.AreEqual('-1234.5', Pasted('(1,234.50)'));
  Chk.AreEqual('-1234.5', Pasted('(₩1,234.50)'));
  Chk.AreEqual('-1234', Pasted('-₩1,234'));
  Chk.AreEqual('-1234', Pasted('₩ -1,234'));
  Chk.AreEqual('-1234', Pasted('1,234-'));
  Chk.AreEqual('1234.5', Pasted(#9'  １，２３４．５ '#13#10));
  Chk.AreEqual('1234', Pasted('$1,234'));
  Chk.AreEqual('1234', Pasted('+1234'));
  Chk.AreEqual('-1234', Pasted(#$2212'1234'));
  Chk.AreEqual('120000', Pasted('1.2E+05'));
  FEdit.Suffix := '%';
  Chk.AreEqual('12.5', Pasted('12.5%'));
  FEdit.Suffix := 'kg';
  Chk.AreEqual('12.5', Pasted('12.5 KG'));
end;

procedure TNumberEditTests.Paste_WhatIsNotOne;
begin
  FEdit.NumberKind := nkFloat;
  for var Text in ['abc', '12abc', '1,5', '1.2.3', '12,34,567', '--5', '1-2', '()', '', '   ', '12%', '2026-01-02', '-', '₩'] do
    Chk.AreEqual('7', Pasted(Text), Text);
  FEdit.AllowNegative := False;
  Chk.AreEqual('7', Pasted('-1234'));
  Chk.AreEqual('7', Pasted('(1,234)'));
  FEdit.NumberKind := nkInteger;
  Chk.AreEqual('7', Pasted('9223372036854775808'));
end;

procedure TNumberEditTests.Paste_NeverRounds;
begin
  FEdit.NumberKind := nkCurrency;
  FEdit.DecimalPlaces := 1;
  Chk.AreEqual('7', Pasted('1.25'), 'the value waits');
  Chk.AreEqual('1.25|', State);
  Chk.AreNotEqual('', FEdit.ErrorText);
  Say('<');
  Chk.AreEqual('1.2', FEdit.ValueText);
  Chk.AreEqual('', FEdit.ErrorText);
  Chk.AreEqual('1.3', Pasted('1.300'), 'zeros at the end are no decimals');
  Chk.WillRaise(procedure begin FEdit.NumberKind := nkInteger; end, ERangeError, '1.3 is not a whole number');
  Chk.IsTrue(FEdit.NumberKind = nkCurrency);
  FEdit.Clear;
  FEdit.NumberKind := nkInteger;
  Chk.AreEqual('7', Pasted('1,234.50'), 'neither 123450 nor 1235');
  Chk.AreEqual('1,234.5|', State);
  Chk.IsFalse(FEdit.LeaveByKey);
  Chk.AreEqual('1234', Pasted('1,234.00'));
  Chk.IsTrue(FEdit.LeaveByKey);
  Chk.AreEqual('7', Pasted('1.234,50'), 'another country''s number');
  Chk.AreEqual('[7]', State);
end;

procedure TNumberEditTests.Paste_WhatIsRefusedIsTold;
begin
  { the commas in the middle of a number still have to be right }
  Typed('1,');
  FEdit.InsertText('56');
  Chk.AreEqual('1,56|', State);
  Chk.IsFalse(FEdit.LeaveByKey);
  Typed('1,');
  FEdit.InsertText('234');
  Chk.AreEqual('1234', FEdit.ValueText);
end;

procedure TNumberEditTests.Typing_DigitsKeepTheirPlace;
begin
  { a whole number }
  Chk.AreEqual('1,234.5|', Typed('1234.5'), 'not 12,345');
  Chk.AreEqual('1234', FEdit.ValueText, 'the last number that fitted');
  Chk.IsTrue(Pos('정수', FEdit.ErrorText) + Pos('whole', FEdit.ErrorText) > 0, FEdit.ErrorText);
  Chk.IsFalse(FEdit.LeaveByKey);
  Chk.AreEqual('1,234.5|', State);
  Say('6');
  Chk.AreEqual('1,234.56|', State, 'what follows does not join the whole part either');
  Say('<<');
  Chk.AreEqual('1,234.|', State);
  Chk.AreEqual('', FEdit.ErrorText);
  Chk.IsTrue(FEdit.FinishEdit);
  Chk.AreEqual('1,234', FEdit.Text);

  Chk.AreEqual('1,234.00|', Typed('1234.00'), 'the zeros of a won amount');
  Chk.IsTrue(FEdit.FinishEdit);
  Chk.AreEqual('1234', FEdit.ValueText);
  Chk.AreEqual('1,234', FEdit.Text);

  { a point in the middle }
  Typed('123456');
  FEdit.SelStart := 2;
  Say('.');
  Chk.AreEqual('12.|3456', State);
  Say('9');
  Chk.AreEqual('12.9|3456', State);
  Chk.IsFalse(FEdit.LeaveByKey);

  { a second point }
  FEdit.NumberKind := nkFloat;
  Chk.AreEqual('1.2.5|', Typed('1.2.5'), 'not 1.25');
  Chk.IsFalse(FEdit.LeaveByKey);
  Say('<<');
  Chk.AreEqual('1.2|', State);
  Chk.AreEqual('1.2', FEdit.ValueText);
  Chk.IsTrue(FEdit.LeaveByKey);

  { of an expression, what is no calculation }
  FEdit.ValueText := '';
  FEdit.NumberKind := nkInteger;
  Say('=1234.5');
  Chk.IsFalse(FEdit.LeaveByKey, 'a number only written');
  Say('*2');
  Chk.IsTrue(FEdit.LeaveByKey);
  Chk.AreEqual('2469', FEdit.ValueText);
end;

procedure TNumberEditTests.Typing_CommasOfOnesOwn;
begin
  Chk.AreEqual('1,234|', Typed('1,234'));
  Chk.AreEqual('1234', FEdit.ValueText);
  Chk.AreEqual('12,345,678|', Typed('12,345,678'));
  Chk.IsTrue(FEdit.LeaveByKey);
  Chk.AreEqual('1,5|', Typed('1,5'), 'not 15');
  Chk.AreEqual('1', FEdit.ValueText);
  Chk.AreEqual('', FEdit.ErrorText, 'two digits may still come');
  Chk.IsFalse(FEdit.LeaveByKey);
  Chk.AreNotEqual('', FEdit.ErrorText);
  Say('00');
  Chk.AreEqual('1500', FEdit.ValueText);
  Chk.AreEqual('', FEdit.ErrorText);
  Say('0');
  Chk.IsFalse(FEdit.LeaveByKey, '1,5000');

  Chk.AreEqual('1,234,|', Typed('1234,'));
  Chk.IsTrue(FEdit.FinishEdit, 'nothing after the comma');
  Chk.AreEqual('1,234', FEdit.Text);

  { corrected: our commas again }
  Typed('1,234');
  Say('<');
  Chk.AreEqual('123|', State);
  Say('56');
  Chk.AreEqual('12,356|', State);

  { over a comma that is there }
  FEdit.SelStart := 2;
  Say(',');
  Chk.AreEqual('12,|356', State);
  Say('9');
  Chk.AreEqual('129|,356', State);

  FEdit.ThousandSeparator := False;
  Typed('1,234');
  Chk.IsTrue(FEdit.FinishEdit);
  Chk.AreEqual('1234', FEdit.Text);

  Locale(',', '.');
  FEdit.ThousandSeparator := True;
  Chk.AreEqual('1.5|', Typed('1.5'), 'there the point is the comma');
  Chk.IsFalse(FEdit.LeaveByKey);
  Locale('.', '''');
  Chk.AreEqual('1''234,5|', Typed('1234,5'), 'a comma that means nothing');
  Chk.IsFalse(FEdit.LeaveByKey);
end;

procedure TNumberEditTests.Typing_SignsBetweenDigits;
begin
  for var Text in ['12-5', '12+5', '12*5', '12/5'] do
  begin
    Chk.AreEqual(Text + '|', Typed(Text));
    Chk.IsFalse(FEdit.LeaveByKey, Text);
    Chk.AreEqual('12', FEdit.ValueText.Replace('-', ''), Text);
  end;
  Chk.AreEqual('12|', Typed('12+'), 'alone it changes nothing');
  Chk.IsTrue(FEdit.LeaveByKey);
  Chk.AreEqual('-12|', Typed('12-'), 'the sign after the number');
  Chk.IsTrue(FEdit.LeaveByKey);
  Say('<3');
  Chk.AreEqual('-13|', State);
  Typed('12+');
  FEdit.SelectAll;
  Say('5');
  Chk.AreEqual('5|', State);
  Typed('1,2-5');
  Chk.AreEqual('1,2-5|', State);

  FEdit.AllowNegative := False;
  Chk.AreEqual('12-5|', Typed('12-5'));
  Chk.IsFalse(FEdit.LeaveByKey);
end;

procedure TNumberEditTests.Fault_StaysUntilCorrected;
begin
  FEdit.Value := 70;
  FEdit.SelectAll;
  Say('12.5');
  FChanges := 0;
  Leave;
  Chk.IsFalse(FEdit.Focused, 'the mouse is not held back');
  Chk.AreEqual('12.5', FEdit.Seen);
  Chk.AreNotEqual('', FEdit.ErrorText);
  Chk.AreEqual(0, FChanges);
  var Error: string;
  Chk.IsFalse(FEdit.ValidateInput(Error));
  Chk.AreEqual(FEdit.ErrorText, Error);
  Chk.IsFalse(FEdit.FinishEdit);
  FEdit.SelectAll;
  Chk.AreEqual('12.5', FEdit.Copied);

  FEdit.Value := 12;
  Chk.AreEqual('12', FEdit.Text, 'a value from code ends it, the same one too');
  Chk.AreEqual('', FEdit.ErrorText);
  Chk.IsTrue(FEdit.FinishEdit);

  FEdit.SetFocus;
  Typed('12.5');
  FEdit.Clear;
  Chk.AreEqual('', FEdit.Text);
  Chk.AreEqual('', FEdit.ErrorText);
  Typed('12.5');
  FEdit.NumberKind := nkFloat;
  Chk.AreEqual('12', FEdit.ValueText);
  Chk.AreEqual('', FEdit.ErrorText);
  Chk.IsTrue(FEdit.FinishEdit);
end;

procedure TNumberEditTests.Fault_Undone;
begin
  FEdit.Value := 70;
  FEdit.SelectAll;
  Say('1,5');
  FEdit.SelectAll;
  Say('8');
  Chk.AreEqual('8', FEdit.ValueText);
  FEdit.Undo;
  Chk.AreEqual('1,5', FEdit.Text, 'not 15');
  Chk.IsFalse(FEdit.LeaveByKey);
  Chk.IsTrue(FEdit.UndoEdit);
  Chk.AreEqual('[70]', State);
  Chk.AreEqual('', FEdit.ErrorText);
  Chk.IsTrue(FEdit.LeaveByKey);
end;

procedure TNumberEditTests.Fault_Field;
begin
  var Data := TMemoryDataSet.Create(FHost);
  Data.AddField('Amount', ftInteger, 0);
  Data.Open;
  Data.AppendRecord([70]);
  var Source := TDataSource.Create(FHost);
  Source.DataSet := Data;
  var Edit := TDBNumberEdit.Create(FHost);
  Edit.Parent := FHost;
  Edit.SetBounds(0, 60, 220, 30);
  Edit.DataSource := Source;
  Edit.DataField := 'Amount';
  Edit.SetFocus;
  Edit.SelectAll;
  for var Letter in '1234.5' do
    SendMessage(Edit.Handle, WM_CHAR, Ord(Letter), 1);
  Chk.AreEqual('1,234.5', Edit.Text);
  Chk.WillRaise(procedure begin Data.Post; end, EDatabaseError, 'neither 12345 nor 1234');
  Edit.UndoEdit;
  Data.Post;
  Chk.AreEqual(70, Data.Fields[0].AsInteger);

  var Spin := TDBSpinEdit.Create(FHost);
  Spin.DataSource := Source;
  Spin.DataField := 'Amount';
  var Calc := TDBCalcEdit.Create(FHost);
  Calc.DecimalPlaces := 0;
  Calc.DataSource := Source;
  Calc.DataField := 'Amount';
  for var Bound in TArray<TCustomEdit>([Spin, Calc]) do
  begin
    Bound.Parent := FHost;
    Bound.SetBounds(0, 100, 120, 30);
    Bound.SetFocus;
    Bound.SelectAll;
    for var Letter in '12.5' do
      SendMessage(Bound.Handle, WM_CHAR, Ord(Letter), 1);
    Chk.AreEqual('12.5', Bound.Text, Bound.ClassName);
    Chk.IsFalse(Bound.FinishEdit, Bound.ClassName);
    Chk.AreEqual(70, Data.Fields[0].AsInteger, Bound.ClassName);
    Bound.UndoEdit;
    Chk.IsTrue(Bound.FinishEdit, Bound.ClassName);
    Chk.AreEqual(70.0, StrToFloat(Bound.Text), 0.0, Bound.ClassName);
    Chk.AreEqual('', Bound.ErrorText, Bound.ClassName);
    Data.Cancel;
    Bound.Visible := False;
  end;
end;

procedure TNumberEditTests.Calculator_PlainNumberIsNotRounded;

  procedure Calculate(const AKeys: string);
  begin
    TThread.ForceQueue(nil,
      procedure
      begin
        Say(AKeys);
        if FEdit.CalculatorOpen then
          Press(VK_ESCAPE);
      end);
    Press(VK_F4);
  end;

begin
  FEdit.Value := 10;
  Calculate('1234.5=');
  Chk.AreEqual('1,234.5|', State, 'typed there as in the edit');
  Chk.AreEqual('10', FEdit.ValueText);
  Chk.IsFalse(FEdit.LeaveByKey);
  FEdit.Value := 10;
  Calculate('*1.25=');
  Chk.AreEqual('13', FEdit.ValueText, 'a result is rounded as Rounding says');
  FEdit.Value := 10;
  Calculate('5%=');
  Chk.AreEqual('0', FEdit.ValueText);
end;

type
  TOpenSpin = class(TSpinEdit);
  TOpenCalcEdit = class(TCalcEdit);

procedure TNumberEditTests.Spin_DigitsKeepTheirPlace;
begin
  var Spin := TOpenSpin.Create(FHost);
  Spin.Parent := FHost;
  Spin.SetBounds(0, 60, 120, 30);
  Spin.Max := 100000;
  Spin.SetFocus;

  var Put: TProc<string> := procedure(AText: string)
  begin
    Spin.Value := 7;
    Spin.SelectAll;
    for var Letter in AText do
      SendMessage(Spin.Handle, WM_CHAR, Ord(Letter), 1);
  end;

  for var Text in ['12.5', '12,5', '12-5', '12/5', '1.2.5'] do
  begin
    Put(Text);
    Chk.AreEqual(Text, Spin.Text);
    Chk.IsFalse(Spin.LeaveByKey, Text);
    Chk.AreNotEqual('', Spin.ErrorText, Text);
    Chk.IsFalse(Spin.FinishEdit, Text);
    var Error: string;
    Chk.IsFalse(Spin.ValidateInput(Error), Text);
    Chk.IsTrue(Spin.Value <= 12, Text);
  end;
  Leave;
  Chk.AreEqual('1.2.5', Spin.Text, 'left with the mouse');
  Spin.Value := Spin.Value;
  Chk.AreEqual('1', Spin.Text, 'a value from code ends it');
  Chk.AreEqual('', Spin.ErrorText);

  Spin.SetFocus;
  Put('1,234');
  Chk.IsTrue(Spin.FinishEdit);
  Chk.AreEqual('1234', Spin.Text);
  Put('12.0');
  Chk.IsTrue(Spin.FinishEdit);
  Chk.AreEqual('12', Spin.Text);
  Put('-5');
  Chk.AreEqual('5', Spin.Text, 'no minus where Min is 0');

  Spin.DecimalPlaces := 1;
  Put('1.25');
  Chk.IsFalse(Spin.LeaveByKey, 'neither 1.2 nor 1.3');
  SendMessage(Spin.Handle, WM_KEYDOWN, VK_UP, 1);
  Chk.AreEqual('1.25', Spin.Text, 'no step from what is no value');
  Put('1..2');
  Chk.IsTrue(Spin.FinishEdit);
  Chk.AreEqual('1.2', Spin.Text);
end;

procedure TNumberEditTests.Spin_LookingChangesNothing;
begin
  var Spin := TOpenSpin.Create(FHost);
  Spin.Parent := FHost;
  Spin.SetBounds(0, 60, 120, 30);
  Spin.Min := -100;
  Spin.Max := 100000;
  Spin.DecimalPlaces := 2;

  { the text has fewer digits than the value: it is not the value }
  for var Value in [1.005, -1.005, 9.995, 0.123456] do
  begin
    Spin.Value := Value;
    Spin.SetFocus;
    Leave;
    Chk.IsTrue(Spin.FinishEdit);
    Chk.AreEqual(Value, Spin.Value, 0.0, Spin.Text);
  end;
  Spin.Value := 1.005;
  Chk.AreEqual('1.01', Spin.Text);

  { what was typed is }
  Spin.SetFocus;
  Spin.SelectAll;
  for var Letter in '1.01' do
    SendMessage(Spin.Handle, WM_CHAR, Ord(Letter), 1);
  Leave;
  Chk.AreEqual(1.01, Spin.Value, 0.0);

  Spin.DecimalPlaces := 0;
  Spin.Value := 2.5;
  Chk.AreEqual('3', Spin.Text, 'a half goes up');
  Spin.SetFocus;
  Leave;
  Chk.AreEqual(2.5, Spin.Value, 0.0);
end;

procedure TNumberEditTests.Spin_Locale;
begin
  Locale(',', '.');
  var Spin := TOpenSpin.Create(FHost);
  Spin.Parent := FHost;
  Spin.SetBounds(0, 60, 120, 30);
  Spin.DecimalPlaces := 1;
  Spin.SetFocus;
  for var Text in ['1,5', '1.5'] do
  begin
    Spin.Value := 7;
    Spin.SelectAll;
    for var Letter in Text do
      SendMessage(Spin.Handle, WM_CHAR, Ord(Letter), 1);
    Chk.IsTrue(Spin.FinishEdit, Text);
    Chk.AreEqual('1,5', Spin.Text);
    Chk.IsTrue(Spin.Value = 1.5, Text);
  end;
end;

procedure TNumberEditTests.CalcEdit_DigitsKeepTheirPlace;
begin
  var Calc := TOpenCalcEdit.Create(FHost);
  Calc.Parent := FHost;
  Calc.SetBounds(0, 60, 160, 30);
  Calc.DecimalPlaces := 0;
  Calc.SetFocus;

  var Put: TProc<string> := procedure(AText: string)
  begin
    Calc.Value := 7;
    Calc.SelectAll;
    for var Letter in AText do
      SendMessage(Calc.Handle, WM_CHAR, Ord(Letter), 1);
  end;

  for var Text in ['1234.5', '1234,5', '12-5', '12*5', '1.2.5'] do
  begin
    Put(Text);
    Chk.AreEqual(Text, Calc.Text);
    Chk.IsFalse(Calc.LeaveByKey, Text);
    Chk.IsFalse(Calc.FinishEdit, Text);
    Leave;
    Chk.AreEqual(Text, Calc.Text, 'neither 0 nor rounded');
    Calc.SetFocus;
  end;
  Put('1,234.00');
  Chk.IsTrue(Calc.FinishEdit);
  Chk.AreEqual('1234', Calc.Text);
  Chk.AreEqual('', Calc.ErrorText);
end;

procedure TNumberEditTests.Paste_InTheMiddle;
begin
  FEdit.NumberKind := nkFloat;
  FEdit.ValueText := '1234';
  FEdit.SelStart := 3;
  FEdit.InsertText('99');
  Chk.AreEqual('129,9|34', State);
  FEdit.InsertText('-5');
  Chk.AreEqual('129934', FEdit.ValueText, 'a sign in the middle');
  FEdit.ValueText := '1.5';
  FEdit.SelStart := 0;
  FEdit.InsertText('2.5');
  Chk.AreEqual('1.5', FEdit.ValueText, 'two points');
end;

procedure TNumberEditTests.Copy_WithoutSeparators;
begin
  FEdit.NumberKind := nkFloat;
  FEdit.Prefix := '₩';
  FEdit.Value := -1234567.5;
  FEdit.SelectAll;
  Chk.AreEqual('-1234567.5', FEdit.Copied);
  FEdit.CopyFormat := ncAsShown;
  Chk.AreEqual('-1,234,567.5', FEdit.Copied);
end;

procedure TNumberEditTests.Leaving_PadsWithoutAChange;
begin
  FEdit.NumberKind := nkFloat;
  FEdit.DecimalPlaces := 2;
  FEdit.ValueText := '';
  FChanges := 0;
  Say('5');
  Chk.AreEqual(1, FChanges);
  Leave;
  Chk.AreEqual('5.00', FEdit.Text);
  Chk.AreEqual(1, FChanges, 'the value is the same');
  FEdit.SetFocus;
  FEdit.PadDecimals := False;
  Leave;
  Chk.AreEqual('5', FEdit.Text);
end;

procedure TNumberEditTests.Range_ShownAsAnError;
begin
  FEdit.SetRange(10, 100);
  Typed('5');
  Chk.AreEqual('', FEdit.ErrorText, 'not while typing');
  Leave;
  Chk.AreEqual('5', FEdit.ValueText, 'the value is not touched');
  Chk.IsTrue(FEdit.ErrorText <> '');
  Chk.Contains(FEdit.ErrorText, '10');
  Chk.Contains(FEdit.ErrorText, '100');
  var Why := '';
  Chk.IsFalse(FEdit.ValidateInput(Why));
  FEdit.SetFocus;
  Press(VK_END);
  Say('5');
  Chk.AreEqual('', FEdit.ErrorText, 'gone with the next key');
  Leave;
  Chk.AreEqual('', FEdit.ErrorText);

  { an error of the program's own stays }
  FEdit.ErrorText := 'taken';
  FEdit.SetFocus;
  Typed('5');
  Leave;
  Chk.AreEqual('taken', FEdit.ErrorText);
end;

procedure TNumberEditTests.Range_Clamped;
begin
  FEdit.RangeAction := raClamp;
  FEdit.SetRange(10, 100);
  Typed('5');
  Chk.AreEqual('5|', State, 'not while typing');
  Leave;
  Chk.AreEqual('10', FEdit.ValueText);
  Chk.AreEqual('', FEdit.ErrorText);
  FEdit.Value := 1000;
  Chk.AreEqual('100', FEdit.ValueText);
  FEdit.ClearRange;
  FEdit.Value := 1000;
  Chk.AreEqual('1000', FEdit.ValueText);
  Chk.WillRaise(procedure begin FEdit.SetRange(2, 1); end, EArgumentException);
end;

procedure TNumberEditTests.Range_ZeroIsALimit;
begin
  FEdit.MinValue := '0';
  Typed('-5');
  Leave;
  Chk.IsTrue(FEdit.ErrorText <> '');
  FEdit.MinValue := '';
  Chk.AreEqual('', FEdit.ErrorText);
  Chk.WillRaise(procedure begin FEdit.MaxValue := 'x'; end, EConvertError);
end;

procedure TNumberEditTests.Steps;
begin
  FEdit.ShowSpinButtons := True;
  FEdit.NumberKind := nkFloat;
  FEdit.Increment := 0.1;
  FEdit.ValueText := '';
  for var I := 1 to 10 do
    Press(VK_UP);
  Chk.AreEqual('1', FEdit.ValueText);
  Press(VK_DOWN);
  Chk.AreEqual('0.9', FEdit.ValueText);
  Press(VK_PRIOR);
  Chk.AreEqual('10.9', FEdit.ValueText);
  FEdit.MaxValue := '11';
  Press(VK_PRIOR);
  Chk.AreEqual('11', FEdit.ValueText, 'not past the end');

  FChanges := 0;
  FEdit.ReadOnly := True;
  Press(VK_DOWN);
  Chk.AreEqual('11', FEdit.ValueText);
  FEdit.ReadOnly := False;

  SendMessage(FEdit.Handle, WM_MOUSEWHEEL, MakeWParam(0, WHEEL_DELTA), 0);
  Chk.AreEqual('11', FEdit.ValueText, 'the wheel is off');
  FEdit.UseMouseWheel := True;
  SendMessage(FEdit.Handle, WM_MOUSEWHEEL, MakeWParam(0, Word(-WHEEL_DELTA)), 0);
  Chk.AreEqual('10.9', FEdit.ValueText);

  { the buttons }
  SendMessage(FHost.Handle, WM_LBUTTONDOWN, MK_LBUTTON, MakeLParam(214, 22));
  SendMessage(FHost.Handle, WM_LBUTTONUP, 0, MakeLParam(214, 22));
  Chk.AreEqual('10.8', FEdit.ValueText);
end;

procedure TNumberEditTests.Steps_ArrowsOnlyWithTheButtons;
begin
  { a hand on its way to the next box does not change the amount }
  FEdit.Value := 5;
  FChanges := 0;
  for var Key in TArray<Word>.Create(VK_UP, VK_DOWN, VK_PRIOR, VK_NEXT) do
  begin
    Chk.IsTrue(FEdit.LetsGo(Key), IntToStr(Key));
    Press(Key);
  end;
  Chk.AreEqual('5', FEdit.ValueText);
  FEdit.Clear;
  Press(VK_DOWN);
  Chk.IsTrue(FEdit.IsEmpty, 'an empty box stays empty');

  { Ctrl means it, with the buttons and without }
  FEdit.Value := 5;
  Chk.IsFalse(FEdit.LetsGo(VK_UP, [ssCtrl]));
  Chk.AreEqual('6', FEdit.ValueText);
  FEdit.ShowSpinButtons := True;
  Chk.IsFalse(FEdit.LetsGo(VK_DOWN, [ssCtrl]));
  Chk.IsFalse(FEdit.LetsGo(VK_DOWN));
  Chk.AreEqual('4', FEdit.ValueText);
  Chk.IsFalse(FEdit.LetsGo(VK_NEXT));
  Chk.AreEqual('-6', FEdit.ValueText);

  FEdit.Increment := 0;
  Chk.IsTrue(FEdit.LetsGo(VK_UP));
  Chk.IsTrue(FEdit.LetsGo(VK_UP, [ssCtrl]));
end;

procedure TNumberEditTests.Steps_FromEmpty;

  function First(AKey: Word): string;
  begin
    FEdit.Clear;
    FEdit.LetsGo(AKey, [ssCtrl]);
    Result := FEdit.ValueText;
  end;

begin
  { an empty box counts from 0 }
  Chk.AreEqual('1', First(VK_UP));
  Chk.AreEqual('-1', First(VK_DOWN));
  FEdit.AllowNegative := False;
  Chk.AreEqual('0', First(VK_DOWN));
  FEdit.SetRange(10, 100);
  Chk.AreEqual('10', First(VK_UP));
  Chk.AreEqual('10', First(VK_DOWN));
end;

type
  TKeyAccess = class(TButton);

procedure TNumberEditTests.Calculator_KeysShowAllOfTheirCaption;
var
  Key: TKeyAccess;

  { how much ink the caption is and how wide, the key drawn at a scale of APercent }
  procedure Measure(APercent: Integer; out AInk, AWide: Integer);
  begin
    var Wide := MulDiv(Key.Width, APercent, 100);
    var High := MulDiv(Key.Height, APercent, 100);
    var Shot := TBitmap.Create;
    var Frame := TD2DCanvas.Create;
    try
      Shot.PixelFormat := pf32bit;
      Shot.SetSize(Wide, High);
      Chk.IsTrue(Frame.BeginDraw(Shot.Canvas.Handle, Rect(0, 0, Wide, High)), 'a bitmap to draw on');
      { as the form lets a control draw into its frame }
      var Scale := TD2D1Matrix3x2F.Scale(APercent / 100, APercent / 100);
      Frame.SetTransform(Scale);
      Key.D2D.AttachSharedFrame(Frame.RenderTarget, Scale);
      Chk.IsTrue(Key.D2D.BeginDraw, 'the key draws');
      Key.DoPaintD2D(Key.D2D);
      Key.D2D.EndDraw;
      Key.D2D.DetachSharedFrame;
      Frame.EndDraw;
      AInk := 0;
      var First := Wide;
      var Last := -1;
      { without the border }
      var Ground := Shot.Canvas.Pixels[5, 5];
      for var X := 4 to Wide - 5 do
        for var Y := 4 to High - 5 do
        begin
          var Difference := Abs(GetGValue(Shot.Canvas.Pixels[X, Y]) - GetGValue(Ground));
          Inc(AInk, Difference);
          if Difference > 40 then
          begin
            First := Min(First, X);
            Last := X;
          end;
        end;
      AWide := Last - First + 1;
    finally
      Frame.Free;
      Shot.Free;
    end;
  end;

begin
  var Calculator := TCalculator.Create(FHost);
  Calculator.Parent := FHost;
  FHost.ClientHeight := 400;
  Application.ProcessMessages;
  FHost.Update;
  var Seen := 0;
  for var I := 0 to Calculator.ControlCount - 1 do
    if Calculator.Controls[I] is TButton then
    begin
      Key := TKeyAccess(Calculator.Controls[I]);
      Chk.IsTrue(Assigned(Key.D2D), 'drawn once');
      for var Percent in [100, 125, 150] do
      begin
        var Ink, Wide, RoomyInk, RoomyWide: Integer;
        Measure(Percent, Ink, Wide);
        Key.Width := Key.Width + 40;
        Measure(Percent, RoomyInk, RoomyWide);
        Key.Width := Key.Width - 40;
        Chk.IsTrue(RoomyInk > 0, Format('%s at %d%%: something is drawn', [Key.Caption, Integer(Percent)]));
        Chk.IsTrue((Abs(Wide - RoomyWide) <= 1) and (Abs(Ink - RoomyInk) * 10 <= RoomyInk),
          Format('%s at %d%%: %d wide, ink %d; with more room %d, %d', [Key.Caption, Integer(Percent), Wide, Ink, RoomyWide,
          RoomyInk]));
      end;
      Inc(Seen);
    end;
  Chk.AreEqual(20, Seen);

  { opened from the field: the same pad each time }
  var Widths := '';
  for var I := 1 to 2 do
  begin
    TThread.ForceQueue(nil,
      procedure
      begin
        for var J := 0 to FEdit.ComponentCount - 1 do
          if FEdit.Components[J] is TCalculator then
            Widths := Widths + IntToStr(TCalculator(FEdit.Components[J]).Width) + ';';
        Press(VK_ESCAPE);
      end);
    Press(VK_F4);
  end;
  Chk.AreEqual(Format('%0:d;%0:d;', [Calculator.Width]), Widths);
end;

procedure TNumberEditTests.Calculator_WithoutItsButton;
var
  Opened: Boolean;

  function Opens(AKey: Word; AShift: TShiftState): Boolean;
  begin
    Opened := False;
    TThread.ForceQueue(nil,
      procedure
      begin
        Opened := FEdit.CalculatorOpen;
        if Opened then
          Press(VK_ESCAPE);
      end);
    FEdit.LetsGo(AKey, AShift);
    Application.ProcessMessages;
    Result := Opened;
  end;

begin
  { a form of an app that is there already: no button }
  FEdit.ShowCalculator := False;
  Chk.IsTrue(Opens(VK_F4, []));
  Chk.IsTrue(Opens(VK_DOWN, [ssAlt]));

  FEdit.ShowCalculator := True;
  FEdit.AllowCalculator := False;
  Chk.IsFalse(Opens(VK_F4, []));
  Chk.IsTrue(FEdit.LetsGo(VK_F4), 'the key is the form''s');
  FEdit.OpenCalculator;
  Chk.IsFalse(FEdit.CalculatorOpen);
end;

procedure TNumberEditTests.Calculator_InAWindowOfItsOwn;
var
  Apart, Left: Boolean;

  { the keyboard stays in the box: what is typed on goes to the calculator from there }
  function Calculated(const AKeys: string; ALast: Word = 0): string;
  begin
    Apart := False;
    Left := False;
    TThread.ForceQueue(nil,
      procedure
      begin
        var Window := FEdit.Handle;
        Apart := FEdit.CalculatorOpen and not PopupControlsShownInside;
        for var Letter in AKeys do
          SendMessage(Window, WM_CHAR, Ord(Letter), 1);
        if ALast <> 0 then
          SendMessage(Window, WM_KEYDOWN, ALast, 1);
        Left := FEdit.CalculatorOpen;
        if Left then
          SendMessage(Window, WM_KEYDOWN, VK_ESCAPE, 1);
      end);
    Press(VK_F4);
    Result := FEdit.ValueText;
  end;

begin
  { no room for it in the form }
  FHost.SetBounds(0, 0, 260, 120);
  Application.ProcessMessages;
  FEdit.Value := 1200;
  Chk.AreEqual('1205', Calculated('+5='));
  Chk.IsTrue(Apart, 'a window of its own');
  Chk.IsFalse(Left, 'closed by =');
  Chk.AreEqual('1210', Calculated('+5'#13));
  Chk.IsFalse(Left, 'closed by Enter');
  Chk.AreEqual('1210', Calculated('+5', VK_F4));
  Chk.IsFalse(Left, 'closed by F4');
end;

procedure TNumberEditTests.Expression_EnterMakesItTheValue;
begin
  FEdit.Value := 7;
  FEdit.SelectAll;
  FChanges := 0;
  Say('=1200*3+500');
  Chk.AreEqual('=1200*3+500|', State);
  Chk.IsFalse(FEdit.LetsGo(VK_RETURN), 'not the default button yet');
  Chk.AreEqual('[4,100]', State);
  Chk.AreEqual(1, FChanges, 'told once');
  Chk.IsTrue(FEdit.LetsGo(VK_RETURN), 'the next Enter is the form''s');

  Say('=(1,200+300)*2');
  Press(VK_RETURN);
  Chk.AreEqual('3000', FEdit.ValueText, 'with commas as they are shown');
  Say('=1200+10%');
  Press(VK_RETURN);
  Chk.AreEqual('1320', FEdit.ValueText, 'as the calculator');
  Say('=round(1234;-1)');
  Press(VK_RETURN);
  Chk.AreEqual('1230', FEdit.ValueText);
  Say('＝１２×３');
  Press(VK_RETURN);
  Chk.AreEqual('36', FEdit.ValueText, 'full width');
end;

procedure TNumberEditTests.Expression_ExactAndRounded;
begin
  FEdit.NumberKind := nkDecimal;
  Typed('=0.1+0.2');
  Press(VK_RETURN);
  Chk.AreEqual('0.3', FEdit.ValueText);
  Typed('=1/3*3');
  Press(VK_RETURN);
  Chk.AreEqual('1', FEdit.ValueText);
  Typed('=1234567890123456789012345678901234567890123+1');
  Press(VK_RETURN);
  Chk.AreEqual('1234567890123456789012345678901234567890124', FEdit.ValueText, 'no digit lost');

  FEdit.Value := 0;
  FEdit.NumberKind := nkInteger;
  Typed('=9223372036854775807-1');
  Press(VK_RETURN);
  Chk.AreEqual('9223372036854775806', FEdit.ValueText);
  Typed('=5/2');
  Press(VK_RETURN);
  Chk.AreEqual('3', FEdit.ValueText, 'rounded to the places of the field');
  FEdit.Rounding := drDown;
  Typed('=5/2');
  Press(VK_RETURN);
  Chk.AreEqual('2', FEdit.ValueText, 'its way');

  FEdit.NumberKind := nkFloat;
  FEdit.DecimalPlaces := 2;
  FEdit.Rounding := drHalfUp;
  Typed('=10/3');
  Press(VK_RETURN);
  Chk.AreEqual('3.33', FEdit.ValueText);
end;

procedure TNumberEditTests.Expression_ValueWaitsForTheEnd;
begin
  FEdit.NumberKind := nkFloat;
  FEdit.DecimalPlaces := 0;
  FEdit.Value := 1234.4;
  FEdit.SelectAll;
  FChanges := 0;
  Say('=50*2');
  Chk.AreEqual('1234.4', FEdit.ValueText, 'the old value, hidden decimals too');
  Chk.IsFalse(FEdit.IsEmpty);
  Chk.AreEqual(0, FChanges);
  Press(VK_RETURN);
  Chk.AreEqual('100', FEdit.ValueText);

  FEdit.Value := 1234.4;
  FEdit.SelectAll;
  FChanges := 0;
  Say('=1234');
  Press(VK_RETURN);
  Chk.AreEqual('1234', FEdit.ValueText, 'the same text, another value');
  Chk.AreEqual(1, FChanges);
  Say('=1000+234');
  Press(VK_RETURN);
  Chk.AreEqual(1, FChanges, 'the same value');

  FEdit.ValueText := '';
  Say('=1+');
  Chk.IsTrue(FEdit.IsEmpty, 'nothing before it');
end;

procedure TNumberEditTests.Expression_WrongOneStays;
begin
  FEdit.Value := 70;
  FEdit.SelectAll;
  FChanges := 0;
  Say('=12*(3+)');
  Press(VK_RETURN);
  Chk.AreEqual('=12*(3+|)', State, 'the caret where it is wrong');
  Chk.AreEqual('70', FEdit.ValueText);
  Chk.AreEqual(0, FChanges);
  Chk.IsTrue(Pos('8', FEdit.ErrorText) > 0, FEdit.ErrorText + ': the place as it is seen');
  Say('1');
  Chk.AreEqual('', FEdit.ErrorText, 'typed on');
  Press(VK_RETURN);
  Chk.AreEqual('48', FEdit.ValueText);

  Say('=1/0');
  Press(VK_RETURN);
  Chk.AreNotEqual('', FEdit.ErrorText);
  Chk.AreEqual('48', FEdit.ValueText);
  Chk.IsFalse(FEdit.LeaveByKey, 'Tab stays');
  var Error: string;
  Chk.IsFalse(FEdit.ValidateInput(Error), 'a form that checks its fields');
  Chk.AreEqual(FEdit.ErrorText, Error);
  FEdit.Value := 5;
  Chk.AreEqual('5', FEdit.Text, 'a value from code ends it');
  Chk.AreEqual('', FEdit.ErrorText);
end;

procedure TNumberEditTests.Expression_LeavingAndEsc;
begin
  FEdit.Value := 70;
  FEdit.SelectAll;
  Say('=12*3');
  Leave;
  Chk.AreEqual('36', FEdit.Text, 'left with the mouse');

  FEdit.SetFocus;
  Say('=12*');
  Leave;
  Chk.IsFalse(FEdit.Focused, 'the mouse is not held back');
  Chk.AreEqual('=12*', FEdit.Seen, 'but what is wrong stays in sight');
  Chk.AreNotEqual('', FEdit.ErrorText);
  Chk.AreEqual('36', FEdit.ValueText);

  FEdit.SetFocus;
  Chk.IsFalse(FEdit.LetsGo(VK_ESCAPE), 'the expression''s, not the form''s');
  Chk.AreEqual('[36]', State);
  Chk.AreEqual('', FEdit.ErrorText);
  Chk.IsTrue(FEdit.LetsGo(VK_ESCAPE), 'the next Esc is');

  Say('=');
  Leave;
  Chk.AreEqual('36', FEdit.Text, '= alone is nothing');
  Chk.AreEqual('', FEdit.ErrorText);
end;

procedure TNumberEditTests.Expression_StartsOnlyAFreshEntry;
begin
  Chk.AreEqual('1,234|', Typed('12=34'), 'as before: not in the middle of a number');
  Chk.AreEqual('=12|', Typed('=12'));
  FEdit.Value := 12;
  FEdit.SelStart := 0;
  Say('=');
  Chk.AreEqual('=|12', State);
  Say('3*');
  Press(VK_RETURN);
  Chk.AreEqual('36', FEdit.ValueText);
  Say('=5');
  FEdit.SelectAll;
  Say('8');
  Chk.AreEqual('8|', State, 'typed over: a number again');
  Chk.AreEqual('8', FEdit.ValueText);
  Say('=');
  Chk.AreEqual('8|', State);
end;

procedure TNumberEditTests.Expression_EditingItsText;
begin
  FEdit.Value := 7;
  FEdit.SelectAll;
  Say('=12*3');
  FEdit.SelStart := 1;
  Say('<');
  Chk.AreEqual('=|12*3', State, 'without = it would be 123');
  FEdit.SelStart := 0;
  Say('4');
  Chk.AreEqual('=4|12*3', State, 'nothing goes before =');
  FEdit.SelectRange(0, 3);
  Say('2');
  Chk.AreEqual('=2|2*3', State);
  Press(VK_RETURN);
  Chk.AreEqual('66', FEdit.ValueText);

  Say('=1,234');
  FEdit.SelStart := 3;
  Say('<');
  Chk.AreEqual('=1|234', State, 'a comma is a letter of it');
  Press(VK_DELETE);
  Chk.AreEqual('=1|34', State);
  FEdit.SelStart := 1;
  Say('<');
  Chk.AreEqual('134', FEdit.ValueText, 'a plain number without =');
  FEdit.SelectAll;
  Say('=1<<');
  Chk.IsTrue(FEdit.IsEmpty, 'all taken away');
  FEdit.UnitKeys := ukThousands;
  Chk.AreEqual('=1k|', Typed('=1k'));
end;

procedure TNumberEditTests.Expression_Locale;
begin
  Locale(',', '.');
  FEdit.NumberKind := nkFloat;
  Typed('=1.000,5*2');
  Press(VK_RETURN);
  Chk.AreEqual('2001', FEdit.ValueText);
  Typed('=');
  SendMessage(FEdit.Handle, WM_KEYDOWN, VK_DECIMAL, 1);
  Say('.');
  Say('5*3');
  Chk.AreEqual('=,5*3|', State, 'the point of the keypad');
  Press(VK_RETURN);
  Chk.AreEqual('1.5', FEdit.ValueText);

  Typed('=1,5');
  Locale('.', ',');
  Leave;
  Chk.AreEqual('', FEdit.Text, 'typed with other marks: not read as 15');
end;

procedure TNumberEditTests.Expression_RangeSignAndSize;
begin
  FEdit.SetRange(0, 100);
  Typed('=50*3');
  Press(VK_RETURN);
  Chk.AreEqual('150', FEdit.ValueText);
  Leave;
  Chk.AreEqual('150', FEdit.ValueText, 'the range as for a typed number');
  Chk.AreNotEqual('', FEdit.ErrorText);
  FEdit.SetFocus;
  FEdit.RangeAction := raClamp;
  Typed('=50*3');
  Leave;
  Chk.AreEqual('100', FEdit.ValueText);

  FEdit.SetFocus;
  FEdit.ClearRange;
  FEdit.AllowNegative := False;
  Typed('=3-5');
  Press(VK_RETURN);
  Chk.IsTrue(FEdit.IsEmpty);
  Chk.AreNotEqual('', FEdit.ErrorText);
  FEdit.AllowNegative := True;
  Press(VK_RETURN);
  Chk.AreEqual('-2', FEdit.ValueText);
  Typed('=9223372036854775807+1');
  Press(VK_RETURN);
  Chk.IsTrue(FEdit.IsEmpty, 'does not fit');
  Chk.AreNotEqual('', FEdit.ErrorText);
end;

procedure TNumberEditTests.Expression_PasteAndCopy;
begin
  FEdit.Value := 7;
  FEdit.SelectAll;
  FEdit.Paste(' =12*3'#13#10);
  Chk.AreEqual('=12*3|', State, 'seen before it counts');
  Chk.AreEqual('7', FEdit.ValueText);
  FEdit.SelStart := 1;
  FEdit.Paste('(1+1)*');
  Chk.AreEqual('=(1+1)*|12*3', State);
  Press(VK_RETURN);
  Chk.AreEqual('72', FEdit.ValueText);
  Press(VK_END);
  FEdit.Paste('=1');
  Chk.AreEqual('72', FEdit.ValueText, 'not into a number');
  FEdit.SelectAll;
  Say('=max(1,000;2)');
  FEdit.SelectAll;
  Chk.AreEqual('=max(1,000;2)', FEdit.Copied);
  FEdit.Paste('₩1,234');
  Chk.AreEqual('1234', FEdit.ValueText, 'a number over it');
end;

procedure TNumberEditTests.Expression_UndoAndRedo;
begin
  FEdit.NumberKind := nkFloat;
  FEdit.DecimalPlaces := 0;
  FEdit.Value := 1234.4;
  FEdit.SelectAll;
  FChanges := 0;
  Say('=12*3');
  while FEdit.CanUndo do
    FEdit.Undo;
  Chk.AreEqual('1234.4', FEdit.ValueText);
  Chk.AreEqual(0, FChanges);
  while FEdit.CanRedo do
    FEdit.Redo;
  Chk.AreEqual('=12*3', FEdit.Text);
  Press(VK_RETURN);
  Chk.AreEqual('36', FEdit.ValueText);
  FEdit.Undo;
  Chk.AreEqual('=12*3', FEdit.Text, 'to be corrected');
  Chk.AreEqual('36', FEdit.ValueText);
  FEdit.Redo;
  Chk.AreEqual('36', FEdit.Text);
end;

procedure TNumberEditTests.Expression_StepsAndCalculator;
begin
  Typed('=12*3');
  FEdit.Step(1);
  Chk.AreEqual('37', FEdit.ValueText);
  Typed('=12*');
  FEdit.Step(1);
  Chk.AreEqual('=12*|', State);
  FEdit.OpenCalculator;
  Chk.IsFalse(FEdit.CalculatorOpen, 'not over a wrong one');
  Chk.AreEqual('=12*|', State);
end;

procedure TNumberEditTests.Expression_FromCode;
begin
  FEdit.Value := 7;
  Chk.WillRaise(procedure begin FEdit.Text := '=1+2'; end, EConvertError, 'a text from code is a number');
  FEdit.SelectAll;
  Say('=1+2');
  FEdit.Value := 7;
  Chk.AreEqual('7', FEdit.Text, 'the same value ends it too');
  FEdit.SelectAll;
  Say('=1+2');
  FEdit.Clear;
  Chk.IsTrue(FEdit.IsEmpty);
  Chk.AreEqual('', FEdit.Text);
end;

procedure TNumberEditTests.Expression_SwitchedOff;
begin
  FEdit.AllowExpression := False;
  Chk.AreEqual('12|', Typed('=12'));
  Chk.AreEqual('7', Pasted('=1+2'));
  Chk.IsTrue(FEdit.LetsGo(VK_RETURN));
  FEdit.AllowExpression := True;
  FEdit.SelectAll;
  Say('=1+2');
  FEdit.AllowExpression := False;
  Chk.AreEqual('7', FEdit.Text);
  var Copy := autofree Reloaded(FEdit);
  Chk.IsFalse(Copy.AllowExpression);
end;

procedure TNumberEditTests.Expression_Field;
begin
  var Data := TMemoryDataSet.Create(FHost);
  Data.AddField('Amount', ftCurrency, 0);
  Data.Open;
  Data.AppendRecord([70]);
  var Source := TDataSource.Create(FHost);
  Source.DataSet := Data;
  var Edit := TDBNumberEdit.Create(FHost);
  Edit.Parent := FHost;
  Edit.SetBounds(0, 60, 220, 30);
  Edit.DataSource := Source;
  Edit.DataField := 'Amount';
  Edit.SetFocus;
  Edit.SelectAll;
  for var Letter in '=12*3' do
    SendMessage(Edit.Handle, WM_CHAR, Ord(Letter), 1);
  Chk.IsTrue(Data.State = dsEdit, 'being edited');
  Data.Post;
  Chk.IsTrue(Data.Fields[0].AsCurrency = 36, 'saved without leaving the field');

  Edit.SelectAll;
  for var Letter in '=12*' do
    SendMessage(Edit.Handle, WM_CHAR, Ord(Letter), 1);
  Chk.WillRaise(procedure begin Data.Post; end, EDatabaseError, 'not the old value in silence');
  Chk.AreEqual('=12*', Edit.Text);
  Edit.UndoEdit;
  Data.Post;
  Chk.IsTrue(Data.Fields[0].AsCurrency = 36);
end;

procedure TNumberEditTests.Calculator_TakesAndGives;
var
  Closed: string;

  { opens it, lets the keys come while it is open, and says what the edit holds after }
  function Calculated(const AKeys: string; ALast: Word = 0): string;
  begin
    Closed := '';
    TThread.ForceQueue(nil,
      procedure
      begin
        Closed := BoolToStr(FEdit.CalculatorOpen, 'open', 'shut');
        Say(AKeys);
        if ALast <> 0 then
          Press(ALast);
        if FEdit.CalculatorOpen then
        begin
          Closed := Closed + ' still';
          Press(VK_ESCAPE);
        end;
      end);
    Press(VK_F4);
    Result := FEdit.ValueText;
  end;

begin
  FEdit.Value := 1200;
  Chk.AreEqual('1320', Calculated('+10%='));
  Chk.AreEqual('open', Closed);
  Chk.IsFalse(FEdit.CalculatorOpen);
  Chk.AreEqual('1320', Calculated('+5', VK_ESCAPE), 'Esc leaves the value');
  Chk.AreEqual('1325', Calculated('+5'#13), 'Enter is =');
  FEdit.AsInteger := High(Int64) - 1;
  Chk.AreEqual('9223372036854775807', Calculated('+1='), 'to the last digit');
  Chk.AreEqual('9223372036854775807', Calculated('+1='), 'what does not fit is not taken');
  Chk.AreEqual('open still', Closed);
  FEdit.Value := 10;
  Chk.AreEqual('3', Calculated('/3='), 'rounded into a whole number');
  FEdit.NumberKind := nkDecimal;
  Chk.AreEqual('1', Calculated('/3/3*3='));

end;

procedure TNumberEditTests.Shown_WhenLeft;
begin
  FEdit.NegativeStyle := nsParentheses;
  FEdit.Value := -1234;
  Chk.AreEqual('-1,234', FEdit.Seen, 'while editing');
  Leave;
  Chk.AreEqual('(1,234)', FEdit.Seen);
  Chk.AreEqual('-1,234', FEdit.Text);
  FEdit.Value := 0;
  FEdit.ZeroDisplay := zdDash;
  Chk.AreEqual('-', FEdit.Seen);
  FEdit.ZeroDisplay := zdBlank;
  Chk.AreEqual('', FEdit.Seen);
  Chk.IsFalse(FEdit.IsEmpty);
end;

procedure TNumberEditTests.Empty_IsNotZero;
begin
  Chk.IsTrue(FEdit.IsEmpty);
  FEdit.Value := 0;
  Chk.IsFalse(FEdit.IsEmpty);
  Chk.AreEqual('0', FEdit.Text);
  FEdit.Clear;
  Chk.IsTrue(FEdit.IsEmpty);

  FEdit.AllowEmpty := False;
  Chk.AreEqual('0', FEdit.Text);
  FEdit.SelectAll;
  Say('<');
  Chk.AreEqual('', FEdit.Text, 'while editing');
  Leave;
  Chk.AreEqual('0', FEdit.Text);

  FEdit.AllowEmpty := True;
  FEdit.Clear;
  FEdit.Required := True;
  var Why := '';
  Chk.IsFalse(FEdit.ValidateInput(Why));
  FEdit.SetFocus;
  Say('-');
  Chk.IsFalse(FEdit.ValidateInput(Why), 'a sign alone');
end;

procedure TNumberEditTests.Form_KeepsTheValue;
begin
  FEdit.Name := 'Price';
  FEdit.NumberKind := nkCurrency;
  FEdit.DecimalPlaces := 2;
  FEdit.MinValue := '-1.5';
  FEdit.Increment := 0.25;
  FEdit.ValueText := '-1234567.125';

  { written in one locale, read in another }
  var Stream := autofree TMemoryStream.Create;
  Stream.WriteComponent(FEdit);
  Locale(',', '.');
  Stream.Position := 0;
  var Copy := autofree TNumberEdit.Create(nil);
  Stream.ReadComponent(Copy);
  Chk.AreEqual('-1234567.125', Copy.ValueText);
  Chk.AreEqual('-1.234.567,13', Copy.Text);
  Chk.AreEqual('-1.5', Copy.MinValue);
  Chk.AreEqual('', Copy.MaxValue);
  Chk.AreEqual(0.25, Copy.Increment, 0);

  { an empty edit has nothing of its own in the file }
  var Plain := autofree TNumberEdit.Create(nil);
  var Text := autofree TStringStream.Create;
  var Binary := autofree TMemoryStream.Create;
  Binary.WriteComponent(Plain);
  Binary.Position := 0;
  ObjectBinaryToText(Binary, Text);
  for var Name in ['Value', 'Text', 'Increment', 'NumberKind', 'DecimalPlaces', 'Alignment', 'ImeMode', 'Calculator'] do
    Chk.IsFalse(Text.DataString.Contains(Name), Name + ': ' + Text.DataString);
end;

procedure TNumberEditTests.Changes_AreTold;
begin
  FEdit.Value := 5;
  Chk.AreEqual(1, FChanges);
  FEdit.Value := 5;
  Chk.AreEqual(1, FChanges, 'the same value');
  Chk.IsFalse(FEdit.Modified);
  FEdit.SelectAll;
  Say('12');
  Chk.AreEqual(3, FChanges);
  Chk.IsTrue(FEdit.Modified);
  Say('x');
  Chk.AreEqual(3, FChanges, 'a letter that is not taken');
  Leave;
  Chk.AreEqual(3, FChanges);
end;

procedure TNumberEditTests.Uia_ValueAndRange;
begin
  var Access: IAccessibleControl;
  Chk.IsTrue(Supports(FEdit, IAccessibleControl, Access));
  Chk.IsTrue([upValue, upRangeValue, upExpandCollapse] <= Access.UIAPatterns);
  FEdit.SetRange(0, 100);
  Access.UIASetValue('42');
  Chk.AreEqual('42', Access.UIAValue);
  Access.UIASetValue('x');
  Chk.AreEqual('42', Access.UIAValue);
  Access.UIARangeSetValue(50);
  Chk.AreEqual(50, Access.UIARange.Value, 0);
  Chk.AreEqual(100, Access.UIARange.Max, 0);
  FEdit.ShowCalculator := False;
  Chk.IsTrue(upExpandCollapse in Access.UIAPatterns, 'without the button too');
  FEdit.AllowCalculator := False;
  Chk.IsFalse(upExpandCollapse in Access.UIAPatterns);
  FEdit.ReadOnly := True;
  Access.UIARangeSetValue(60);
  Chk.AreEqual('50', Access.UIAValue);
end;

procedure TNumberEditTests.Reading_InKorean;
begin
  Chk.AreEqual('일백이십삼만 사천오백', HangulNumber('1234500'));
  Chk.AreEqual('영', HangulNumber('0'));
  Chk.AreEqual('일만', HangulNumber('10000'));
  Chk.AreEqual('일억 일', HangulNumber('100000001'));
  Chk.AreEqual('마이너스 일십', HangulNumber('-10'));
  Chk.AreEqual('영점오영일', HangulNumber('0.501'));
  Chk.AreEqual('구백이십이경 삼천삼백칠십이조 삼백육십팔억 오천사백칠십칠만 오천팔백칠', HangulNumber('9223372036854775807'));
  Chk.AreEqual('', HangulNumber('1,234'));
  Chk.AreEqual('', HangulNumber(''));

  var Below := TLabel.Create(FHost);
  Below.Parent := FHost;
  FEdit.ReadingLabel := Below;
  FEdit.Suffix := '원';
  FEdit.Value := 1234500;
  Chk.AreEqual('일백이십삼만 사천오백원', Below.Caption);
  FEdit.Clear;
  Chk.AreEqual('', Below.Caption);
  Below.Free;
  FEdit.Value := 1;
end;

{ a table of one row, all the kinds of number }
function Numbers(AOwner: TComponent): TMemoryDataSet;
begin
  Result := TMemoryDataSet.Create(AOwner);
  Result.AddField('Whole', ftInteger, 0);
  Result.AddField('Large', ftLargeint, 0);
  Result.AddField('Money', ftCurrency, 0);
  Result.AddField('Bcd', ftBCD, 2);
  Result.AddField('Long', ftFMTBcd, 8);
  Result.AddField('Real', ftFloat, 0);
  Result.Open;
  Result.Append;
  Result.Post;
end;

procedure TNumberEditTests.Field_RulesComeFromItsType;
begin
  var Table := Numbers(FHost);
  var Source := TDataSource.Create(FHost);
  Source.DataSet := Table;
  var Edit := TDBNumberEdit.Create(FHost);
  Edit.Parent := FHost;
  Edit.DataSource := Source;

  Edit.DataField := 'Large';
  Chk.IsTrue(Edit.NumberKind = nkInteger);
  Edit.DataField := 'Money';
  Chk.IsTrue(Edit.NumberKind = nkCurrency);
  Edit.DataField := 'Real';
  Chk.IsTrue(Edit.NumberKind = nkFloat);
  Edit.DataField := 'Long';
  Chk.IsTrue(Edit.NumberKind = nkDecimal);
  Edit.DataField := 'Bcd';
  Chk.IsTrue(Edit.NumberKind = nkCurrency);
  Edit.Value := 5;
  Chk.AreEqual('5.00', Edit.Text, 'the decimals of the field');
  Edit.DecimalPlaces := 1;
  Chk.AreEqual('5.0', Edit.Text, 'the edit''s own come first');
  Edit.NumberKind := nkInteger;
  Chk.AreEqual('5', Edit.Text);
end;

procedure TNumberEditTests.Field_NullAndBcd;
begin
  var Table := Numbers(FHost);
  var Source := TDataSource.Create(FHost);
  Source.DataSet := Table;
  var Edit := TDBNumberEdit.Create(FHost);
  Edit.Parent := FHost;
  Edit.DataSource := Source;
  Edit.DataField := 'Large';
  Chk.IsTrue(Edit.IsEmpty, 'NULL');

  { typed into the field, exactly }
  Edit.SetFocus;
  Edit.InsertText('9223372036854775807');
  Leave;
  Chk.IsTrue(Table.State = dsEdit);
  Chk.AreEqual(High(Int64), Table.FieldByName('Large').AsLargeInt);
  Edit.SetFocus;
  Edit.Clear;
  Leave;
  Chk.IsTrue(Table.FieldByName('Large').IsNull, 'empty is NULL');
  Table.Post;

  Edit.DataField := 'Long';
  Edit.SetFocus;
  Edit.InsertText('12345678901234567890.12345678');
  Leave;
  Chk.AreEqual('12345678901234567890.12345678',
    string(BCDToStr(Table.FieldByName('Long').AsBCD, TFormatSettings.Invariant)));
  Table.Post;
  Chk.AreEqual('12,345,678,901,234,567,890.12345678', Edit.Text, 'and back');

  Edit.DataField := 'Money';
  Edit.SetFocus;
  Edit.InsertText('-0.0001');
  Leave;
  Chk.IsTrue(Table.FieldByName('Money').AsCurrency = -0.0001);
end;

procedure TNumberEditTests.Field_LeftAloneStays;
begin
  var Table := Numbers(FHost);
  Table.Edit;
  Table.FieldByName('Real').AsFloat := 1234.4;
  Table.Post;
  var Source := TDataSource.Create(FHost);
  Source.DataSet := Table;
  var Edit := TDBNumberEdit.Create(FHost);
  Edit.Parent := FHost;
  Edit.DecimalPlaces := 0;
  Edit.DataSource := Source;
  Edit.DataField := 'Real';
  Chk.AreEqual('1,234', Edit.Text);
  Chk.IsTrue(Edit.HasHiddenDecimals);
  Edit.SetFocus;
  Leave;
  Chk.IsTrue(Table.State = dsBrowse, 'only passed through');
  Table.Edit;
  Edit.SetFocus;
  Leave;
  Table.Post;
  Chk.AreEqual(1234.4, Table.FieldByName('Real').AsFloat, 0);
end;

procedure TNumberEditTests.Field_LookingChangesNothing;
begin
  var Table := Numbers(FHost);
  var Field := Table.FieldByName('Real') as TFloatField;
  Field.DisplayFormat := '0.00';
  var Source := TDataSource.Create(FHost);
  Source.DataSet := Table;

  var Edit := TDBEdit.Create(FHost);
  Edit.Parent := FHost;
  Edit.DataSource := Source;
  Edit.DataField := 'Real';
  var Spin := TDBSpinEdit.Create(FHost);
  Spin.Parent := FHost;
  Spin.DecimalPlaces := 2;
  Spin.DataSource := Source;
  Spin.DataField := 'Real';
  var Grid := TDBGrid.Create(FHost);
  Grid.Parent := FHost;
  Grid.SetBounds(0, 100, 400, 120);
  Grid.DataSource := Source;
  Grid.Col := Field.Index;

  for var Value in [1.005, 0.285, 9.995, 50.894999999999996] do
  begin
    Table.Edit;
    Field.AsFloat := Value;
    Table.Post;
    Chk.AreEqual(FormatFloat('0.00', Value), Edit.Text);

    { the record is being edited, so that a text could be written }
    for var Control in TArray<TWinControl>.Create(Edit, Spin, Grid) do
    begin
      Table.Edit;
      Control.SetFocus;
      if Control = Grid then
      begin
        Grid.EditorMode := True;
        Chk.IsTrue(Grid.EditorMode, 'the cell is open');
        Application.ProcessMessages;
        Grid.EditorMode := False;
      end;
      Leave;
      if Table.State <> dsBrowse then
        Table.Post;
      Chk.AreEqual(Value, Field.AsFloat, 0.0, Control.ClassName);
    end;
  end;
end;

procedure TNumberEditTests.Field_Limits;
begin
  var Table := Numbers(FHost);
  var Source := TDataSource.Create(FHost);
  Source.DataSet := Table;
  var Edit := TDBNumberEdit.Create(FHost);
  Edit.Parent := FHost;
  Edit.DataSource := Source;
  Edit.DataField := 'Whole';
  (Table.FieldByName('Whole') as TLongintField).MaxValue := 100;
  Edit.Value := 101;
  var Why := '';
  Chk.IsFalse(Edit.ValidateInput(Why));
  Edit.MaxValue := '200';
  Chk.IsTrue(Edit.ValidateInput(Why), Why);
end;

{ RaiseOnDecimalLoss: the box keeps what was typed and the focus, and the record stays in edit }
procedure TNumberEditTests.Field_DecimalLoss;
begin
  var Table := Numbers(FHost);
  Table.RaiseOnDecimalLoss := True;
  { as TQuery sets it for a NUMERIC(12,2) }
  Table.FieldByName('Real').ColumnDecimals := 2;
  var Source := TDataSource.Create(FHost);
  Source.DataSet := Table;
  var Edit := TDBNumberEdit.Create(FHost);
  Edit.Parent := FHost;
  Edit.DataSource := Source;
  Edit.DataField := 'Real';
  Edit.SetFocus;
  Edit.InsertText('1.234');
  Chk.WillRaise(procedure begin Leave; end, EDecimalLoss);
  Application.ProcessMessages;
  Chk.IsTrue(Edit.Focused, 'the focus is back');
  Chk.AreEqual('1.234', Edit.Text);
  Chk.AreEqual(5, Edit.SelLength, 'selected');
  Chk.IsTrue(Table.State = dsEdit);
  Chk.IsTrue(Table.FieldByName('Real').IsNull, 'nothing was written');
  Chk.WillRaise(procedure begin Table.Post; end, EDecimalLoss, 'nor does a post pass it by');

  Edit.SelectAll;
  Edit.InsertText('1.23');
  Leave;
  Chk.AreEqual('1.23', Table.FieldByName('Real').AsDecimal.ToString);
  Table.Post;
end;

initialization
  RegisterTest(TNumberEditTests);

end.
