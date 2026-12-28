{ A TValue that holds a character read as text: the answers are those of Delphi 13. }
unit RttiCharTests;

interface

uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  fpcunit,
  testregistry,
  TestChk;

type
  TRttiCharTests = class(TTestCase)
  published
    procedure Property_OfCharAsString;
    procedure Char_AsStringIsTheCharacter;
    procedure AnsiChar_AsStringIsTheCharacter;
    procedure Char_IsAStringToo;
    procedure Char_CastsToEveryStringType;
    procedure AnsiChar_CastsToEveryStringType;
    procedure ShortText_LongerThanTheTypeIsRefused;
    procedure Char_IsNotAnotherKindOfCharacter;
    procedure String_PropertyTakesAChar;
    procedure Number_IsStillNoString;
    procedure Same_CharsCompare;
    procedure Same_IntegerWithAFraction;
  end;

implementation

type
  TOneByte = string[1];
  TFiveBytes = string[5];

  TCharHolder = class(TPersistent)
  private
    FWide: Char;
    FNarrow: AnsiChar;
    FText: string;
  published
    property Wide: Char read FWide write FWide;
    property Narrow: AnsiChar read FNarrow write FNarrow;
    property Text: string read FText write FText;
  end;

procedure TRttiCharTests.Property_OfCharAsString;
begin
  var Holder := TCharHolder.Create;
  var Context := TRttiContext.Create;
  try
    Holder.Wide := '한';
    Holder.Narrow := 'N';
    var Info := Context.GetType(TCharHolder);
    Chk.AreEqual('한', Info.GetProperty('Wide').GetValue(Holder).AsString, 'Char');
    Chk.AreEqual('한', Info.GetProperty('Wide').GetValue(Holder).ToString, 'its ToString');
    Chk.AreEqual('N', Info.GetProperty('Narrow').GetValue(Holder).AsString, 'AnsiChar');
  finally
    Context.Free;
    Holder.Free;
  end;
end;

procedure TRttiCharTests.Char_AsStringIsTheCharacter;
begin
  { half a pair alone and #0 are characters like the others: neither lost nor changed }
  for var Code in TArray<Word>.Create($0041, $20AC, $D55C, $D83D, 0) do
  begin
    var Value: TValue := TValue.From<Char>(Char(Code));
    var Text: string := Value.AsString;
    Chk.AreEqual(1, Length(Text), IntToHex(Code, 4) + ' length');
    Chk.AreEqual(Integer(Code), Ord(Text[1]), IntToHex(Code, 4));
    Text := Value.ToString;
    Chk.AreEqual(1, Length(Text), IntToHex(Code, 4) + ' ToString length');
    Chk.AreEqual(Integer(Code), Ord(Text[1]), IntToHex(Code, 4) + ' ToString');
  end;
end;

procedure TRttiCharTests.AnsiChar_AsStringIsTheCharacter;
begin
  Chk.AreEqual('A', TValue.From<AnsiChar>('A').AsString);
  Chk.AreEqual('A', TValue.From<AnsiChar>('A').ToString);
  Chk.AreEqual(1, Length(TValue.From<AnsiChar>(#0).AsString), '#0');
end;

procedure TRttiCharTests.Char_IsAStringToo;
begin
  Chk.IsTrue(TValue.From<Char>('A').IsType<string>, 'Char');
  Chk.IsTrue(TValue.From<AnsiChar>('A').IsType<string>, 'AnsiChar');
  Chk.IsTrue(TValue.From<Char>('A').IsType<Char>, 'itself');
  Chk.IsFalse(TValue.From<Integer>(65).IsType<string>, 'a number');
end;

procedure TRttiCharTests.Char_CastsToEveryStringType;
begin
  var Value: TValue := TValue.From<Char>('한');
  var Text: string := '?';
  Chk.IsTrue(Value.TryAsType<string>(Text), 'string');
  Chk.AreEqual('한', Text);
  Chk.AreEqual('한', Value.Cast<string>.AsString, 'Cast');
  var Wide: WideString := '?';
  Chk.IsTrue(Value.TryAsType<WideString>(Wide), 'WideString');
  Chk.AreEqual('한', string(Wide));
  var Utf8: UTF8String := '?';
  Chk.IsTrue(Value.TryAsType<UTF8String>(Utf8), 'UTF8String');
  Chk.AreEqual(3, Length(Utf8), 'UTF-8 bytes');
  Chk.AreEqual('한', string(Utf8));
  var Ansi: AnsiString := '?';
  Chk.IsTrue(TValue.From<Char>('A').TryAsType<AnsiString>(Ansi), 'AnsiString');
  Chk.AreEqual('A', string(Ansi));
  { what the code page has, as the assignment converts it: not the low byte }
  Chk.IsTrue(Value.TryAsType<AnsiString>(Ansi), 'AnsiString, Hangul');
  Chk.AreEqual(string(AnsiString(string('한'))), string(Ansi));
  var Short: ShortString := '?';
  Chk.IsTrue(TValue.From<Char>('A').TryAsType<ShortString>(Short), 'ShortString');
  Chk.AreEqual('A', string(Short));
end;

procedure TRttiCharTests.AnsiChar_CastsToEveryStringType;
begin
  var Value: TValue := TValue.From<AnsiChar>('N');
  var Text: string := '?';
  Chk.IsTrue(Value.TryAsType<string>(Text), 'string');
  Chk.AreEqual('N', Text);
  var Wide: WideString := '?';
  Chk.IsTrue(Value.TryAsType<WideString>(Wide), 'WideString');
  Chk.AreEqual('N', string(Wide));
  var Utf8: UTF8String := '?';
  Chk.IsTrue(Value.TryAsType<UTF8String>(Utf8), 'UTF8String');
  Chk.AreEqual('N', string(Utf8));
  var Ansi: AnsiString := '?';
  Chk.IsTrue(Value.TryAsType<AnsiString>(Ansi), 'AnsiString');
  Chk.AreEqual('N', string(Ansi));
  var Short: ShortString := '?';
  Chk.IsTrue(Value.TryAsType<ShortString>(Short), 'ShortString');
  Chk.AreEqual('N', string(Short));
end;

{ Delphi writes past the end of a string[5] here; what does not fit is refused, as from a string }
procedure TRttiCharTests.ShortText_LongerThanTheTypeIsRefused;
begin
  var Five: TFiveBytes := '?';
  Chk.IsTrue(TValue.From<Char>('A').TryAsType<TFiveBytes>(Five), 'fits');
  Chk.AreEqual('A', string(Five));
  var One: TOneByte := '?';
  if Length(AnsiString(string('한'))) > 1 then
    Chk.IsFalse(TValue.From<Char>('한').TryAsType<TOneByte>(One), 'two bytes in one');
end;

procedure TRttiCharTests.Char_IsNotAnotherKindOfCharacter;
begin
  var Narrow: AnsiChar := '?';
  Chk.IsFalse(TValue.From<Char>('A').TryAsType<AnsiChar>(Narrow), 'Char to AnsiChar');
  var Wide: Char := '?';
  Chk.IsFalse(TValue.From<AnsiChar>('A').TryAsType<Char>(Wide), 'AnsiChar to Char');
end;

procedure TRttiCharTests.String_PropertyTakesAChar;
begin
  var Holder := TCharHolder.Create;
  var Context := TRttiContext.Create;
  try
    Context.GetType(TCharHolder).GetProperty('Text').SetValue(Holder, TValue.From<Char>('글'));
    Chk.AreEqual('글', Holder.Text);
  finally
    Context.Free;
    Holder.Free;
  end;
end;

procedure TRttiCharTests.Number_IsStillNoString;
begin
  Chk.WillRaise(procedure begin TValue.From<Integer>(65).AsString; end, EInvalidCast, 'AsString of a number');
  var Text: string := '?';
  Chk.IsFalse(TValue.From<Integer>(65).TryAsType<string>(Text), 'TryAsType');
end;

{ past 2^24 a Single has no place left for the fraction }
procedure TRttiCharTests.Same_IntegerWithAFraction;
begin
  var Whole := TValue.From<Integer>(16777217);
  Chk.IsFalse(TValue.SameValue(Whole, TValue.From<Double>(16777217.75)), 'an integer and more than it');
  Chk.IsFalse(TValue.SameValue(TValue.From<Double>(16777217.75), Whole), 'the other way round');
  Chk.IsFalse(TValue.SameValue(Whole, TValue.From<Single>(16777216)), 'a Single one less');
  Chk.IsTrue(TValue.SameValue(Whole, TValue.From<Double>(16777217)), 'the same');
end;

procedure TRttiCharTests.Same_CharsCompare;
begin
  Chk.IsTrue(TValue.SameValue(TValue.From<Char>('A'), TValue.From<string>('A')), 'a character and a text of it');
  Chk.IsFalse(TValue.SameValue(TValue.From<Char>('A'), TValue.From<string>('AB')), 'another text');
end;

initialization
  RegisterTest(TRttiCharTests);

end.
