/// <summary>System.Hangul's composer: the cases of the keyboard's design note (jamo in, syllables out).</summary>
unit HangulTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  fpcunit,
  testregistry,
  System.Hangul;
{$ENDREGION}

type
  THangulTests = class(TTestCase)
  published
    procedure Syllables;
    procedure States_OneJamoAtATime;
    procedure FinalMovesToTheNextSyllable;
    procedure DoubleFinals;
    procedure CompoundVowels;
    procedure NoFinalOfTheTenseOnes;
    procedure LoneJamo;
    procedure Backspace_ByJamo;
    procedure Backspace_OneKeyOneJamo;
    procedure OtherCharactersCommit;
    procedure Reset_Forgets;
    procedure IsJamo;
  end;

implementation

{ what is on the screen after AJamo: all that was committed, then what is being composed }
function Typed(AComposer: THangulComposer; const AJamo: string): string;
begin
  Result := '';
  for var Jamo in AJamo do
  begin
    var Committed := '';
    AComposer.Feed(Jamo, Committed);
    Result := Result + Committed;
  end;
  Result := Result + AComposer.Composing;
end;

function TypedAnew(const AJamo: string): string;
begin
  var Composer := THangulComposer.Create;
  try
    Result := Typed(Composer, AJamo);
  finally
    Composer.Free;
  end;
end;

procedure THangulTests.Syllables;
begin
  AssertEquals('안녕하세요', TypedAnew('ㅇㅏㄴㄴㅕㅇㅎㅏㅅㅔㅇㅛ'));
  AssertEquals('한글', TypedAnew('ㅎㅏㄴㄱㅡㄹ'));
  AssertEquals('값이', TypedAnew('ㄱㅏㅂㅅㅇㅣ'));
  AssertEquals('까치', TypedAnew('ㄲㅏㅊㅣ'));
  AssertEquals('nothing typed', '', TypedAnew(''));
end;

procedure THangulTests.States_OneJamoAtATime;
const
  Keys: array[0..5] of Char = ('ㄱ', 'ㅏ', 'ㅂ', 'ㅅ', 'ㅇ', 'ㅣ');
  Committed: array[0..5] of string = ('', '', '', '', '값', '');
  Composing: array[0..5] of string = ('ㄱ', '가', '갑', '값', 'ㅇ', '이');
begin
  var Composer := THangulComposer.Create;
  try
    AssertFalse('nothing is composed at first', Composer.IsComposing);
    for var I := 0 to High(Keys) do
    begin
      var Done := '?';
      AssertEquals('composing after ' + Keys[I], Composing[I], Composer.Feed(Keys[I], Done));
      AssertEquals('committed by ' + Keys[I], Committed[I], Done);
      AssertEquals(Composing[I], Composer.Composing);
      AssertTrue(Composer.IsComposing);
    end;
  finally
    Composer.Free;
  end;
end;

procedure THangulTests.FinalMovesToTheNextSyllable;
begin
  AssertEquals('a single final goes whole', '가가', TypedAnew('ㄱㅏㄱㅏ'));
  AssertEquals('of a double final the second goes', '갑사', TypedAnew('ㄱㅏㅂㅅㅏ'));
  AssertEquals('달기', TypedAnew('ㄷㅏㄹㄱㅣ'));
  AssertEquals('않아', TypedAnew('ㅇㅏㄴㅎㅇㅏ'));
  AssertEquals('아나', TypedAnew('ㅇㅏㄴㅏ'));

  var Composer := THangulComposer.Create;
  try
    Typed(Composer, 'ㄱㅏㅂㅅ');
    var Done := '';
    AssertEquals('사', Composer.Feed('ㅏ', Done));
    AssertEquals('the syllable is committed without the final that left', '갑', Done);
  finally
    Composer.Free;
  end;
end;

procedure THangulTests.DoubleFinals;
const
  Pairs: array[0..10] of string = ('ㄱㅅ', 'ㄴㅈ', 'ㄴㅎ', 'ㄹㄱ', 'ㄹㅁ', 'ㄹㅂ', 'ㄹㅅ', 'ㄹㅌ', 'ㄹㅍ', 'ㄹㅎ', 'ㅂㅅ');
  Syllables: array[0..10] of string = ('갃', '갅', '갆', '갉', '갊', '갋', '갌', '갍', '갎', '갏', '값');
begin
  for var I := 0 to High(Pairs) do
    AssertEquals(Pairs[I], Syllables[I], TypedAnew('ㄱㅏ' + Pairs[I]));

  AssertEquals('finals that do not join: the next syllable begins', '각ㄴ', TypedAnew('ㄱㅏㄱㄴ'));
  AssertEquals('a third final begins the next', '값ㅅ', TypedAnew('ㄱㅏㅂㅅㅅ'));
end;

procedure THangulTests.CompoundVowels;
const
  Pairs: array[0..6] of string = ('ㅗㅏ', 'ㅗㅐ', 'ㅗㅣ', 'ㅜㅓ', 'ㅜㅔ', 'ㅜㅣ', 'ㅡㅣ');
  Syllables: array[0..6] of string = ('와', '왜', '외', '워', '웨', '위', '의');
  Alone: array[0..6] of string = ('ㅘ', 'ㅙ', 'ㅚ', 'ㅝ', 'ㅞ', 'ㅟ', 'ㅢ');
begin
  for var I := 0 to High(Pairs) do
  begin
    AssertEquals(Pairs[I], Syllables[I], TypedAnew('ㅇ' + Pairs[I]));
    AssertEquals('without an initial ' + Pairs[I], Alone[I], TypedAnew(Pairs[I]));
  end;

  AssertEquals('과자', TypedAnew('ㄱㅗㅏㅈㅏ'));
  AssertEquals('vowels that do not join', '가ㅏ', TypedAnew('ㄱㅏㅏ'));
  AssertEquals('ㅏㅗ', TypedAnew('ㅏㅗ'));
  AssertEquals('three do not join', '와ㅣ', TypedAnew('ㅇㅗㅏㅣ'));
end;

procedure THangulTests.NoFinalOfTheTenseOnes;
begin
  AssertEquals('바ㅃ', TypedAnew('ㅂㅏㅃ'));
  AssertEquals('가ㄸ', TypedAnew('ㄱㅏㄸ'));
  AssertEquals('가ㅉ', TypedAnew('ㄱㅏㅉ'));
  AssertEquals('바빠', TypedAnew('ㅂㅏㅃㅏ'));
  AssertEquals('ㄲ and ㅆ are finals', '갔', TypedAnew('ㄱㅏㅆ'));
  AssertEquals('갂', TypedAnew('ㄱㅏㄲ'));
end;

procedure THangulTests.LoneJamo;
begin
  AssertEquals('initials do not join', 'ㄱㄷ', TypedAnew('ㄱㄷ'));
  AssertEquals('a vowel, then a consonant', 'ㅏㄱ', TypedAnew('ㅏㄱ'));
  AssertEquals('ㅋㅋㅋ', TypedAnew('ㅋㅋㅋ'));
  AssertEquals('ㅠㅠ', TypedAnew('ㅠㅠ'));
end;

procedure THangulTests.Backspace_ByJamo;
const
  Steps: array[0..3] of string = ('달', '다', 'ㄷ', '');
begin
  var Composer := THangulComposer.Create;
  try
    AssertFalse('nothing to take back', Composer.Backspace);

    AssertEquals('닭', Typed(Composer, 'ㄷㅏㄹㄱ'));
    for var I := 0 to High(Steps) do
    begin
      AssertTrue(Composer.Backspace);
      AssertEquals(Steps[I], Composer.Composing);
    end;
    AssertFalse(Composer.IsComposing);
    AssertFalse('empty: the caller deletes a character', Composer.Backspace);

    AssertEquals('과', Typed(Composer, 'ㄱㅗㅏ'));
    AssertTrue(Composer.Backspace);
    AssertEquals('a compound vowel becomes its first', '고', Composer.Composing);

    Composer.Reset;
    AssertEquals('ㅢ', Typed(Composer, 'ㅡㅣ'));
    Composer.Backspace;
    AssertEquals('ㅡ', Composer.Composing);
    Composer.Backspace;
    AssertEquals('', Composer.Composing);

    { what was committed is not come back to: only the syllable being composed is undone }
    Composer.Reset;
    AssertEquals('갑사', Typed(Composer, 'ㄱㅏㅂㅅㅏ'));
    Composer.Backspace;
    AssertEquals('ㅅ', Composer.Composing);
    Composer.Backspace;
    AssertFalse(Composer.IsComposing);

    { taken back and typed on }
    Composer.Reset;
    Typed(Composer, 'ㄱㅏㅂㅅ');
    Composer.Backspace;
    AssertEquals('갑', Composer.Composing);
    var Done := '';
    AssertEquals('바', Composer.Feed('ㅏ', Done));
    AssertEquals('가', Done);
  finally
    Composer.Free;
  end;
end;

procedure THangulTests.Backspace_OneKeyOneJamo;
begin
  var Composer := THangulComposer.Create;
  try
    AssertEquals('있', Typed(Composer, 'ㅇㅣㅆ'));
    Composer.Backspace;
    AssertEquals('ㅆ came with one key and goes with one', '이', Composer.Composing);

    Composer.Reset;
    AssertEquals('걔', Typed(Composer, 'ㄱㅒ'));
    Composer.Backspace;
    AssertEquals('ㄱ', Composer.Composing);
  finally
    Composer.Free;
  end;
end;

procedure THangulTests.OtherCharactersCommit;
begin
  var Composer := THangulComposer.Create;
  try
    Typed(Composer, 'ㄱㅏ');
    var Done := '';
    AssertEquals('', Composer.Feed('a', Done));
    AssertEquals('가a', Done);
    AssertFalse(Composer.IsComposing);

    AssertEquals('', Composer.Feed(' ', Done));
    AssertEquals('with nothing composed it is passed on', ' ', Done);
  finally
    Composer.Free;
  end;

  AssertEquals('가 나1', TypedAnew('ㄱㅏ ㄴㅏ1'));
end;

procedure THangulTests.Reset_Forgets;
begin
  var Composer := THangulComposer.Create;
  try
    Typed(Composer, 'ㄱㅏㄱ');
    Composer.Reset;
    AssertFalse(Composer.IsComposing);
    AssertEquals('', Composer.Composing);

    var Done := '?';
    AssertEquals('the final of before does not move to this vowel', 'ㅏ', Composer.Feed('ㅏ', Done));
    AssertEquals('', Done);
  finally
    Composer.Free;
  end;
end;

procedure THangulTests.IsJamo;
begin
  AssertTrue(IsHangulJamo('ㄱ'));
  AssertTrue(IsHangulJamo('ㅎ'));
  AssertTrue(IsHangulJamo('ㅏ'));
  AssertTrue(IsHangulJamo('ㅣ'));
  AssertTrue(IsHangulJamo('ㄳ'));
  AssertFalse(IsHangulJamo('가'));
  AssertFalse(IsHangulJamo('a'));
  AssertFalse(IsHangulJamo(' '));
end;

initialization
  RegisterTest(THangulTests);
end.
