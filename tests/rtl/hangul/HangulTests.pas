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
    procedure Match_InitialsAndComposing;
    procedure CharMatch_Kinds;
    procedure ComposeJamo_SyllablesAndSources;
    procedure Fuzzy_InitialsMixedAndPositions;
    procedure Fuzzy_LatinAsBefore;
    procedure Fuzzy_BestPlaceInTheText;
    procedure Fuzzy_ExactBeforeInitials;
    procedure Fuzzy_ConjoiningJamo;
    procedure JosaFormat_ByTheValue;
    procedure JosaFormat_LeavesTheRest;
    procedure JosaFix_ShortNotation;
    procedure JosaBind_ByName;
    procedure JosaBind_WrongNames;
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

{ the matched places as '1,2,4' ('-' no match) }
function Places(const AText, AQuery: string): string;
begin
  var Score := 0;
  var Positions: TArray<Integer> := nil;
  if not HangulFuzzyMatch(AText, AQuery, Score, Positions) then
    Exit('-');
  Result := '';
  for var Position in Positions do
  begin
    if Result <> '' then
      Result := Result + ',';
    Result := Result + IntToStr(Position);
  end;
end;

function ScoreOf(const AText, AQuery: string): Integer;
begin
  var Positions: TArray<Integer> := nil;
  if not HangulFuzzyMatch(AText, AQuery, Result, Positions) then
    Result := -1;
end;

procedure THangulTests.Match_InitialsAndComposing;
begin
  AssertTrue('initials', HangulMatch('처방 조회', 'ㅊㅂ'));
  AssertTrue('initials over the blank', HangulMatch('처방 조회', 'ㅊㅂㅈㅎ'));
  AssertTrue('syllables then an initial', HangulMatch('처방 조회', '처방ㅈ'));
  AssertTrue('the last syllable without its final yet', HangulMatch('처방 조회', '처바'));
  AssertTrue('the last syllable holding the next one''s initial', HangulMatch('파일 열기', '팡'));
  AssertTrue('half of a double final', HangulMatch('값 조회', '갑'));
  AssertTrue('a double final whose second consonant starts the next syllable', HangulMatch('각서', '갃'));
  AssertTrue('two consonants an input method joined into one jamo', HangulMatch('감사', 'ㄳ'));
  AssertFalse('other initials', HangulMatch('처방 조회', 'ㅊㅈ'));
  AssertFalse('a syllable in the middle is whole', HangulMatch('처방 조회', '처바ㅈ'));
  AssertTrue('latin, any case', HangulMatch('Open File', 'file'));
  AssertTrue('empty finds all', HangulMatch('처방', ''));
  AssertTrue('text spelled in conjoining jamo', HangulMatch(#$1111#$1161#$110B#$1175#$11AF, 'ㅍㅇ'));
  AssertTrue('a query in conjoining jamo', HangulMatch('파일', #$1111#$110B));
end;

procedure THangulTests.CharMatch_Kinds;
begin
  AssertEquals('the same', Ord(hcmExact), Ord(HangulCharMatch('파', '파')));
  AssertEquals('an initial', Ord(hcmInitial), Ord(HangulCharMatch('파', 'ㅍ')));
  AssertEquals('another initial', Ord(hcmNone), Ord(HangulCharMatch('파', 'ㅂ')));
  AssertEquals('no final, not the last', Ord(hcmNone), Ord(HangulCharMatch('판', '파')));
  AssertEquals('no final, the last', Ord(hcmPartial), Ord(HangulCharMatch('판', '파', True)));
  AssertEquals('half the final, the last', Ord(hcmPartial), Ord(HangulCharMatch('값', '갑', True)));
  AssertEquals('another final', Ord(hcmNone), Ord(HangulCharMatch('판', '팔', True)));
  AssertEquals('a vowel alone is only itself', Ord(hcmNone), Ord(HangulCharMatch('파', 'ㅏ', True)));
  AssertEquals('a jamo in the text', Ord(hcmExact), Ord(HangulCharMatch('ㅍ', 'ㅍ')));
  AssertEquals('latin', Ord(hcmNone), Ord(HangulCharMatch('a', 'b')));
end;

procedure THangulTests.ComposeJamo_SyllablesAndSources;
begin
  AssertEquals('unchanged without conjoining jamo', '파일 a', ComposeJamo('파일 a'));
  var Starts: TArray<Integer> := nil;
  { a ᄑ ᅡ ᄋ ᅵ ᆯ ᄀ b: a, 파, 일, a lone initial, b }
  AssertEquals('a파일ㄱb', ComposeJamo('a'#$1111#$1161#$110B#$1175#$11AF#$1100'b', Starts));
  AssertEquals('a start for each and the end', 6, Integer(Length(Starts)));
  AssertEquals(1, Starts[0]);
  AssertEquals(2, Starts[1]);
  AssertEquals(4, Starts[2]);
  AssertEquals(7, Starts[3]);
  AssertEquals(8, Starts[4]);
  AssertEquals(9, Starts[5]);
  AssertEquals('a lone vowel and a lone final', 'ㅏㄹ', ComposeJamo(#$1161#$11AF));
  AssertEquals('a final after a whole syllable', '판', ComposeJamo('파'#$11AB));
  AssertTrue(ContainsHangul('a파'));
  AssertTrue(ContainsHangul('ㅍ'));
  AssertTrue(ContainsHangul(#$1111));
  AssertFalse(ContainsHangul('file 1'));
end;

procedure THangulTests.Fuzzy_InitialsMixedAndPositions;
begin
  AssertEquals('initials: the whole syllables', '1,2', Places('파일 열기', 'ㅍㅇ'));
  AssertEquals('initials then a syllable', '1,2,4', Places('파일 열기', 'ㅍㅇ열'));
  AssertEquals('a syllable then an initial', '1,2', Places('파일 열기', '파ㅇ'));
  AssertEquals('initials apart', '1,4', Places('설명 저장', 'ㅅㅈ'));
  AssertEquals('while composing: 파 and the next one''s initial', '1,2', Places('파일 열기', '팡'));
  AssertEquals('while composing: no final yet', '1,2', Places('설정', '설저'));
  AssertEquals('with latin', '1,2,4,5', Places('파일 PDF', 'ㅍㅇpd'));
  AssertEquals('other initials', '-', Places('편집', 'ㅍㅇ'));
  AssertEquals('out of order', '-', Places('파일 열기', 'ㅇㅍ'));
  AssertEquals('a vowel is no initial', '-', Places('파일', 'ㅏ'));
  AssertEquals('empty: found, nothing marked', '', Places('파일', ''));
end;

procedure THangulTests.Fuzzy_LatinAsBefore;
begin
  { the command palette's scores before: 10 a letter, 20 more at a word's start, 15 more next to the one before }
  AssertEquals('1,6', Places('File Open', 'fo'));
  AssertEquals(60, ScoreOf('File Open', 'fo'));
  AssertEquals('1,2,3', Places('File Open', 'FIL'));
  AssertEquals(10 + 20 + 10 + 15 + 10 + 15, ScoreOf('File Open', 'fil'));
  AssertEquals('scattered', '2,4', Places('File', 'ie'));
  AssertEquals(20, ScoreOf('File', 'ie'));
  AssertEquals('-', Places('File', 'x'));
  AssertEquals('a blank finds a blank', '4,5,6', Places('New File', ' fi'));
end;

procedure THangulTests.Fuzzy_BestPlaceInTheText;
begin
  { the first place found was 시 then 정; the word 설정 is the better one }
  AssertEquals('5,6', Places('시스템 설정', 'ㅅㅈ'));
  AssertEquals('4,5', Places('편집 파일', 'ㅍㅇ'));
  AssertEquals('the earlier of two alike', '1,2', Places('파일 파일', 'ㅍㅇ'));
  AssertEquals('latin too', '9,10', Places('Profile File', 'fi'));
end;

procedure THangulTests.Fuzzy_ExactBeforeInitials;
begin
  AssertTrue('the syllable typed before one it could become', ScoreOf('서버', '서') > ScoreOf('설정', '서'));
  AssertTrue('and that before none', ScoreOf('설정', '서') > 0);
  AssertTrue('a syllable before the same initial', ScoreOf('파일', '파ㅇ') > ScoreOf('파일', 'ㅍㅇ'));
  AssertTrue('the syllable as typed before its parts', ScoreOf('팡파르', '팡') > ScoreOf('파일', '팡'));
  AssertTrue('jamo written in the text before syllables of those initials', ScoreOf('ㅍㅇ 표', 'ㅍㅇ') > ScoreOf('파일', 'ㅍㅇ'));
  AssertTrue('initials next to each other before initials apart', ScoreOf('파일', 'ㅍㅇ') > ScoreOf('판매원', 'ㅍㅇ'));
  AssertEquals('initials: 6 each, the word''s start, next to each other', 6 + 20 + 6 + 15, ScoreOf('파일', 'ㅍㅇ'));
end;

procedure THangulTests.Fuzzy_ConjoiningJamo;
begin
  { 파일 spelled ᄑ ᅡ ᄋ ᅵ ᆯ: every code unit of a matched syllable is marked }
  AssertEquals('1,2,3,4,5', Places(#$1111#$1161#$110B#$1175#$11AF, 'ㅍㅇ'));
  AssertEquals('only the second syllable', '3,4,5', Places(#$1111#$1161#$110B#$1175#$11AF, '일'));
  AssertEquals('a query in conjoining initials', '1,2', Places('파일', #$1111#$110B));
  AssertEquals('a query spelled out', '1,2', Places('파일', #$1111#$1161#$110B#$1175#$11AF));
end;

procedure THangulTests.JosaFormat_ByTheValue;
begin
  for var Written in ['%s을 삭제', '%s를 삭제', '%s을(를) 삭제', '%s 을(를) 삭제', '%s{을|를} 삭제', '%s{를|을} 삭제'] do
  begin
    AssertEquals('거래처를 삭제', JosaFormat(Written, ['거래처']));
    AssertEquals('품목을 삭제', JosaFormat(Written, ['품목']));
  end;
  AssertEquals('재고가', JosaFormat('%s이', ['재고']));
  AssertEquals('상품이', JosaFormat('%s가', ['상품']));
  AssertEquals('전표는, 마감은', JosaFormat('%s은, %s는', ['전표', '마감']));
  AssertEquals('사과와 귤과 배', JosaFormat('%s과 %s와 %s', ['사과', '귤', '배']));
  AssertEquals('서울로 부산으로 대구로', JosaFormat('%s으로 %s로 %s으로', ['서울', '부산', '대구']));
  AssertEquals('서울로부터 부산으로부터', JosaFormat('%s으로부터 %s로부터', ['서울', '부산']));
  AssertEquals('"표"는 (주)한국을', JosaFormat('"%s"은 %s를', ['표', '(주)한국']));
  AssertEquals('본점(서울)을', JosaFormat('%s를', ['본점(서울)']));
  AssertEquals('digits as they are read', '1을 2를 10을 5를', JosaFormat('%d를 %d을 %d를 %d을', [1, 2, 10, 5]));
  AssertEquals('letters too', 'API를 HTML을', JosaFormat('%s을 %s를', ['API', 'HTML']));
  AssertEquals('any pair', '거래처예요 품목이에요', JosaFormat('%s{이에요|예요} %s{이에요|예요}', ['거래처', '품목']));
  AssertEquals('after more text', '3건을 서울로', JosaFormat('%d건{을|를} %s{으로|로}', [3, '서울']));
  AssertEquals('by an index', '나무를 책이', JosaFormat('%1:s을 %0:s가', ['책', '나무']));
end;

procedure THangulTests.JosaFormat_LeavesTheRest;
begin
  AssertEquals('another word', '서울은행 3이하', JosaFormat('%s은행 %d이하', ['서울', 3]));
  AssertEquals('a word of its own', '재고 이 파일', JosaFormat('%s 이 파일', ['재고']));
  AssertEquals('a unit''s particle is written with it', '2건을', JosaFormat('%d건을', [2]));
  AssertEquals('the value''s own text', '사과을 (를)을 삭제', JosaFormat('%s을 삭제', ['사과을 (를)']));
  AssertEquals('the value''s notation', '이(가) 표를', JosaFormat('%s를', ['이(가) 표']));
  AssertEquals('a choice in a value', '{을|를}은', JosaFormat('%s은', ['{을|를}']).Replace('는', '은'));
  AssertEquals('unknown: as written', '???을(를) !을', JosaFormat('%s을(를) %s을', ['???', '!']));
  AssertEquals('percent', '100% 재고를', JosaFormat('100%% %s을', ['재고']));
  AssertEquals('none', '', JosaFormat('', []));
end;

procedure THangulTests.JosaFix_ShortNotation;
begin
  AssertEquals('서울로 부산으로 책이나 표나', JosaFix('서울(으)로 부산(으)로 책(이)나 표(이)나'));
  AssertEquals('책을 표를', JosaFix('책을(를) 표를(을)'));
  AssertEquals('책을 표예요', JosaFix('책{을|를} 표{이에요|예요}'));
  AssertEquals('other braces', '책{a|b} {을} 표{을|}', JosaFix('책{a|b} {을} 표{을|}'));
end;

procedure THangulTests.JosaBind_ByName;
begin
  AssertEquals('거래처를 3건 삭제하시겠습니까?', JosaBind('{name}{을|를} {count}건 삭제하시겠습니까?', ['name', '거래처', 'count', 3]));
  AssertEquals('품목을 0건 삭제하시겠습니까?', JosaBind('{name}{을|를} {count}건 삭제하시겠습니까?', ['COUNT', 0, 'Name', '품목']));
  AssertEquals('Delete 3 of 품목?', JosaBind('Delete {count} of {name}?', ['name', '품목', 'count', 3]));
  AssertEquals('twice, written one way', '표와 표를', JosaBind('{a}과 {a}을', ['a', '표']));
  AssertEquals('numbers', '1.5를 9000000000을', JosaBind('{a}{을|를} {b}{을|를}', ['a', 1.5, 'b', Int64(9000000000)]));
  AssertEquals('braces', '{a} 표', JosaBind('{{a}} {a}', ['a', '표']));
  AssertEquals('a value is not read again', '{b}를', JosaBind('{a}를', ['a', '{b}', 'b', 'x']).Replace('을', '를'));
  AssertEquals('an empty value', ' 없음', JosaBind('{a} 없음', ['a', '']));
end;

procedure THangulTests.JosaBind_WrongNames;
begin
  for var Text in ['{other}', '{a} {}'] do
  begin
    var Raised := False;
    try
      JosaBind(Text, ['a', 1]);
    except
      on EArgumentException do
        Raised := True;
    end;
    AssertTrue(Text, Raised);
  end;
end;

initialization
  RegisterTest(THangulTests);
end.
