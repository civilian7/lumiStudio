// The place for the <lightweight> things that deal with Hangul. What is here can always be used.
//   ① Dubeolsik composition automaton: takes jamo and composes precomposed syllables without relying on the OS IME.
//   ② Picking particles (josa): picks between '이'/'가', '은'/'는', '을'/'를' and so on by the final consonant.
//
// Warning: the Korean features that are only worthwhile with a runtime are separate, in the <FBHangul package>:
//     System.Hangul.Text   numbers, symbols, phones, times, numerals as <spoken text>: '1,234억' -> '천이백삼십사억'
//                     (lumivoice.dll 0.5MB. Without it, the original text as is)
//     System.Hangul.G2P    pronunciation conversion: '대전역입니다' -> ['대전녁임니다']
//     SCKiwi          morphological analysis (kiwi_x64.dll 22MB + model 104MB. Backs off without it)
//   The dividing line is "is the app willing to ship that runtime".
unit System.Hangul;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>Kind of the final sound (final consonant) of a word. Used to pick particles.</summary>
  /// <remarks>
  ///   Warning: <c>jsRieul</c> (final 'ㄹ') is separate only because of "(으)로".
  ///   Other particles split by "has a final consonant or not", but "(으)로" alone counts a final 'ㄹ' as having none:
  ///   "서울로", not "서울으로".
  /// </remarks>
  TJongseong = (
    jsNone,
    jsRieul,
    jsOther,
    jsUnknown
  );

  /// <summary>Dubeolsik Hangul composition automaton.
  /// Takes compatibility jamo ('ㄱ'~'ㅎ', 'ㅏ'~'ㅣ') one at a time and composes precomposed syllables ('가'~'힣').
  /// Handles the dokkaebibul behavior (a final consonant moving to the initial of the next syllable), double final
  /// consonants ('ㄳ', 'ㄵ' etc.) and compound vowels ('ㅘ', 'ㅢ' etc.), and supports per-jamo backspace while
  /// composing.</summary>
  THangulComposer = class
  private
    FCho: Integer;
    FJong: Integer;
    FJung: Integer;
    function ComposeText: string;
    function GetIsComposing: Boolean;
  public
    constructor Create;

    /// <summary>Removes the last jamo from the character being composed.
    /// A double final consonant reverts to a single one, and a compound vowel to a simple vowel.</summary>
    /// <returns>True if composing and the backspace was consumed, False if not composing</returns>
    function Backspace: Boolean;

    /// <summary>Enters one jamo and advances the composition.</summary>
    /// <param name="AJamo">Input jamo (compatibility jamo: 'ㄱ'~'ㅎ', 'ㅏ'~'ㅣ')</param>
    /// <param name="ACommitted">Text committed (no longer changing) by this input. Empty string if none</param>
    /// <returns>Text currently being composed (show it on screen after ACommitted)</returns>
    function Feed(const AJamo: Char; out ACommitted: string): string;

    /// <summary>Resets the composition state. The text being composed is considered committed as is.</summary>
    procedure Reset;

    /// <summary>Text currently being composed (empty string if not composing).</summary>
    property Composing: string read ComposeText;
    /// <summary>True while a character is being composed.</summary>
    property IsComposing: Boolean read GetIsComposing;
  end;

/// <summary>Checks whether a character is a compatibility jamo (consonant or vowel) typeable on a Dubeolsik keyboard.</summary>
function IsHangulJamo(const AChar: Char): Boolean;

/// <summary>Judges the kind of the final sound (final consonant) of a word. The basis for picking particles.</summary>
/// <param name="AText">Word to judge. Trailing spaces and closing brackets and quotes are skipped.</param>
/// <returns>Kind of final consonant. <c>jsUnknown</c> if it cannot be judged</returns>
/// <remarks>
///   Besides Hangul syllables, digits and English letters are judged by how they are read: "3이" ('삼'),
///   "2가" ('이'), "HTML이" ('엘'), "API가" ('아이').
///   Warning: when it cannot judge, it returns <c>jsUnknown</c> without making something up. That is when the
///   text ends in a symbol or is empty; guessing a particle then is wrong half the time. The caller is better off
///   leaving it alone.
/// </remarks>
function JongseongOf(const AText: string): TJongseong;

/// <summary>Attaches the suitable particle after a word and returns it.</summary>
/// <param name="AWord">Preceding word</param>
/// <param name="AParticle">Particle to attach. Write either one of the pair (<c>'을'</c> or <c>'를'</c>).</param>
/// <returns>Preceding word + chosen particle</returns>
/// <example>
///   <code>
///   Josa('파일', '을')   // '파일을'
///   Josa('문서', '을')   // '문서를'
///   Josa('서울', '으로') // '서울로'  (a final 'ㄹ' differs only with '(으)로')
///   </code>
/// </example>
/// <remarks>
///   Warning: an unknown particle is attached as is. Only the pairs below are known:
///   '이/가' · '은/는' · '을/를' · '과/와' · '아/야' · '(이)여' · '(으)로' · '(으)로서' · '(으)로써' ·
///   '(으)로부터' · '(이)나' · '(이)란' · '(이)라' · '(이)랑' · '(이)며'.
/// </remarks>
function Josa(const AWord, AParticle: string): string;

/// <summary>Replaces notations such as "이(가)" or "{이|가}" in an existing sentence with the one suitable particle.</summary>
/// <param name="AText">Sentence with both forms written together, like "…이(가)…"</param>
/// <returns>Sentence with a single particle decided</returns>
/// <example>
///   <code>
///   // Leave the resourcestring as is and wrap it once just before output.
///   ConfirmYesNo(JosaFix(Format(SDeleteConfirm, [LName])));  // '%s을(를) 지울까요?' -> '파일을 지울까요?'
///   </code>
/// </example>
/// <remarks>
///   Unlike <c>Josa</c>, its value is that existing messages need not be changed.
///   Reversed forms like "가(이)" are accepted too.
///   Warning: a particle is written attached to the preceding word, so spaces in between are removed: even if
///   written as <c>'%s 을(를)'</c>, the result is "파일을".
///   Warning: if the preceding word cannot be judged (ends in a symbol or nothing precedes), that spot is left
///   alone. Leaving "이(가)" is better than a fifty-fifty guess: it is no worse than now.
/// </remarks>
function JosaFix(const AText: string): string;

/// <summary>Like <c>Format</c>, and matches the particle right after each inserted value to that value.</summary>
/// <param name="AFormat">Format. A particle is written with the with-final and without-final forms, like
///   <c>'%s{을|를}'</c>. <c>'%s을'</c>, <c>'%s를'</c> and <c>'%s을(를)'</c> are the same.</param>
/// <param name="AArgs">Values to insert</param>
/// <example>
///   <code>
///   JosaFormat('%s{을|를} 삭제하시겠습니까?', ['거래처'])  // '거래처를 삭제하시겠습니까?'
///   JosaFormat('없는 품목{이에요|예요}: %s', ['A1'])       // any pair works, not only particles
///   JosaFormat('"%s"은 %s로 옮겼습니다.', ['표', '서울'])  // '"표"는 서울로 옮겼습니다.'
///   </code>
/// </example>
/// <remarks>
///   With only one side written, only '이/가' · '은/는' · '을/를' · '과/와' · '(으)로' · '(으)로서' · '(으)로써' ·
///   '(으)로부터' attached directly to the value are known.
///   Warning: so "제%d과" (lesson unit) is also taken as a particle. For such text use <c>Format</c>.
///   If the final sound of the value cannot be judged, it is left as written.
/// </remarks>
function JosaFormat(const AFormat: string; const AArgs: array of const): string;

/// <summary>Puts values into <c>{name}</c> in a text and matches the following particle to the value.</summary>
/// <param name="AText">Text. Values are <c>{name}</c>, particles <c>'{을|를}'</c>. Literal braces are <c>{{</c>, <c>}}</c>.</param>
/// <param name="AValues">Pairs of name and value. Names are case-insensitive.</param>
/// <example>
///   <code>
///   JosaBind('{name}{을|를} {count}건 삭제하시겠습니까?', ['name', '거래처', 'count', 3])
///   // '거래처를 3건 삭제하시겠습니까?'
///   </code>
/// </example>
/// <remarks>
///   Values go in by name, not by order, so the order may change in translation, and numbers and text are not written
///   differently. The particle rules are those of <c>JosaFormat</c>. Not giving the value of a name in the text raises
///   <c>EArgumentException</c>.
/// </remarks>
function JosaBind(const AText: string; const AValues: array of const): string;

/// <summary>Whether a particle that changes with the preceding word starts at APos (one <c>JosaFormat</c> matches).
///   Closing brackets and quotes in between are skipped.</summary>
function JosaFollows(const AText: string; APos: Integer): Boolean;

/// <summary>Returns only the particle suitable for a word (when you assemble the text yourself).</summary>
/// <param name="AWord">Preceding word</param>
/// <param name="AParticle">Particle to pick. Write either one of the pair.</param>
/// <returns>Chosen particle. <c>AParticle</c> as is for an unknown particle or an unjudgeable word</returns>
function JosaOf(const AWord, AParticle: string): string;

/// <summary>A number read out in Korean: <c>1234500</c> is <c>'일백이십삼만 사천오백'</c>.</summary>
/// <param name="ANumber">Text of only digits, a leading <c>-</c> and a decimal point <c>.</c> (the form of
///   <c>TDecimal.ToString</c>).</param>
/// <returns>The reading. Spaced by units of ten thousand, decimals one digit at a time after <c>'점'</c>, negatives
///   prefixed with <c>'마이너스'</c>. Empty text if not a number or the integer part exceeds 52 digits (<c>'극'</c>).</returns>
function HangulNumber(const ANumber: string): string;

/// <summary>Initial consonant string: precomposed syllables ('가'~'힣') become their initial jamo, the rest stays.
///   Example: '처방 조회' → 'ㅊㅂ ㅈㅎ'.</summary>
function ChosungOf(const AText: string): string;

/// <summary>
///   Search mixing initial consonants: whether <c>AQuery</c> matches a contiguous part of <c>AText</c> (spaces
///   ignored, English case ignored).
/// </summary>
/// <remarks>
///   Consonant jamo ('ㄱ'~'ㅎ') in the query match syllable initials, precomposed syllables match the same syllable,
///   and everything else the same character.
///   Warning: the last syllable of the query is treated as being composed (<see cref="HangulCharMatch"/>): while
///   the IME composes, '처바' must match '처방' and '팡' ('파' + the 'ㅇ' of the next character) must match '파일' so
///   results do not break while typing.
///   Example: 'ㅊㅂ' · 'ㅊㅂㅈㅎ' · '처방ㅈ' · '처바' all match '처방 조회'. An empty query matches everything.
///   Text and queries decomposed into conjoining jamo (U+1100~) are composed into precomposed syllables first.
/// </remarks>
function HangulMatch(const AText, AQuery: string): Boolean;

type
  /// <summary>How well one query character matches one text character: closer toward the end.</summary>
  THangulCharMatch = (
    /// <summary>No match.</summary>
    hcmNone,
    /// <summary>A consonant jamo of the query matches the syllable initial ('ㅍ' matches '파').</summary>
    hcmInitial,
    /// <summary>The last syllable being composed matches the front part of a syllable ('파' matches '판', '갑' matches '값').</summary>
    hcmPartial,
    /// <summary>The same character.</summary>
    hcmExact
  );

/// <summary>Whether one query character matches one text character. The single-letter rule of initial-consonant search.</summary>
/// <param name="AText">Text character.</param>
/// <param name="AQuery">Query character. A compatibility jamo ('ㄱ'~'ㅎ') is treated as an initial consonant.</param>
/// <param name="ALast">Whether it is the last query character. If so, it is treated as a syllable being composed and
///   matches even with an incomplete final consonant.</param>
/// <returns>Degree of match.</returns>
/// <remarks>Warning: the caller handles case. Compose conjoining jamo first with <see cref="ComposeJamo"/>.</remarks>
function HangulCharMatch(AText, AQuery: Char; ALast: Boolean = False): THangulCharMatch;

/// <summary>Whether the text has any Hangul (syllables, compatibility jamo, conjoining jamo).</summary>
function ContainsHangul(const AText: string): Boolean;

/// <summary>
///   Composes conjoining jamo (U+1100~U+11FF) into precomposed syllables. Unpaired jamo become compatibility jamo
///   ('ㄱ', 'ㅏ').
/// </summary>
/// <param name="AText">Original text. Returned as is if it has no conjoining jamo.</param>
/// <returns>The composed text.</returns>
/// <remarks>Use it to find and compare text that arrives decomposed (NFD), such as file names. Non-Hangul is not
///   touched.</remarks>
function ComposeJamo(const AText: string): string; overload;
/// <summary>Composes conjoining jamo and also returns where in the original each composed character came from.</summary>
/// <param name="AText">Original text.</param>
/// <param name="AStarts">
///   Length is the result length + 1. <c>AStarts[I]</c> is the position in the original (from 1) where the
///   <c>I + 1</c>-th character of the result starts; the last slot is <c>Length(AText) + 1</c>.
/// </param>
/// <returns>The composed text.</returns>
function ComposeJamo(const AText: string; out AStarts: TArray<Integer>): string; overload;

const
  /// <summary>Score of <see cref="HangulFuzzyMatch"/>: one identical character.</summary>
  FUZZY_SCORE_EXACT = 10;
  /// <summary>One character matched as a syllable being composed.</summary>
  FUZZY_SCORE_PARTIAL = 9;
  /// <summary>One character matched by initial consonant: lower than an identical one, so literal matches come first.</summary>
  FUZZY_SCORE_INITIAL = 6;
  /// <summary>Score added for matching the first character of a word (start of text, after a space or dot).</summary>
  FUZZY_SCORE_WORD_START = 20;
  /// <summary>Score added for matching right after the previous character.</summary>
  FUZZY_SCORE_CONSECUTIVE = 15;

/// <summary>
///   Fuzzy search: whether the characters of <c>AQuery</c> are in <c>AText</c> in order. Hangul also matches by
///   initial consonant or syllable being composed.
/// </summary>
/// <param name="AText">Text to search (a command name etc.).</param>
/// <param name="AQuery">Characters typed by the user. English case is ignored. A space matches only a space.</param>
/// <param name="AScore">Degree of match: larger comes first (<c>FUZZY_SCORE_*</c>).</param>
/// <param name="APositions">
///   Positions of the matched characters in <c>AText</c> (from 1, ascending). A syllable matched by its initial gives
///   the whole syllable; a syllable made of decomposed jamo gives all its jamo.
/// </param>
/// <returns>True if all query characters matched. An empty query is True (score 0, no positions).</returns>
/// <remarks>
///   English behaves like the previous command palette ('fo' matches 'File Open'). For Hangul, 'ㅍㅇ' · 'ㅍㅇ열' ·
///   '파ㅇ' · '팡' (composing) all match '파일 열기'. With several matching spots in the same text, the highest
///   scoring one is chosen (the earlier on a tie).
///   Warning: literal match (10) > composing match (9) > initial match (6), so for the same spot the literal match
///   comes first.
/// </remarks>
function HangulFuzzyMatch(const AText, AQuery: string; out AScore: Integer; out APositions: TArray<Integer>): Boolean;

implementation

const
  // 초성 19자 (유니코드 완성형 조합 순서)
  CHOSEONG: array[0..18] of Char = (
    'ㄱ', 'ㄲ', 'ㄴ', 'ㄷ', 'ㄸ', 'ㄹ', 'ㅁ', 'ㅂ', 'ㅃ', 'ㅅ',
    'ㅆ', 'ㅇ', 'ㅈ', 'ㅉ', 'ㅊ', 'ㅋ', 'ㅌ', 'ㅍ', 'ㅎ'
  );

  // 중성 21자
  JUNGSEONG: array[0..20] of Char = (
    'ㅏ', 'ㅐ', 'ㅑ', 'ㅒ', 'ㅓ', 'ㅔ', 'ㅕ', 'ㅖ', 'ㅗ', 'ㅘ',
    'ㅙ', 'ㅚ', 'ㅛ', 'ㅜ', 'ㅝ', 'ㅞ', 'ㅟ', 'ㅠ', 'ㅡ', 'ㅢ', 'ㅣ'
  );

  // 종성 28자 (인덱스 0 = 받침 없음)
  JONGSEONG: array[0..27] of Char = (
    #0, 'ㄱ', 'ㄲ', 'ㄳ', 'ㄴ', 'ㄵ', 'ㄶ', 'ㄷ', 'ㄹ', 'ㄺ',
    'ㄻ', 'ㄼ', 'ㄽ', 'ㄾ', 'ㄿ', 'ㅀ', 'ㅁ', 'ㅂ', 'ㅄ', 'ㅅ',
    'ㅆ', 'ㅇ', 'ㅈ', 'ㅊ', 'ㅋ', 'ㅌ', 'ㅍ', 'ㅎ'
  );

  HANGUL_BASE = $AC00;   // '가'

function IsSyllable(C: Char): Boolean; inline;
begin
  Result := (Ord(C) >= HANGUL_BASE) and (Ord(C) <= $D7A3);
end;

function SyllableCho(C: Char): Char; inline;
begin
  Result := CHOSEONG[(Ord(C) - HANGUL_BASE) div 588];
end;

function IsChoJamo(C: Char): Boolean;
begin
  for var J in CHOSEONG do
    if J = C then
      Exit(True);
  Result := False;
end;

function ChosungOf(const AText: string): string;
begin
  Result := AText;
  for var I := 1 to Length(Result) do
    if IsSyllable(Result[I]) then
      Result[I] := SyllableCho(Result[I]);
end;

function ChoIndex(const AChar: Char): Integer;
begin
  Result := -1;

  for var I := Low(CHOSEONG) to High(CHOSEONG) do
  begin
    if CHOSEONG[I] = AChar then
    begin
      Result := I;
      Break;
    end;
  end;
end;

function JungIndex(const AChar: Char): Integer;
begin
  Result := -1;

  for var I := Low(JUNGSEONG) to High(JUNGSEONG) do
  begin
    if JUNGSEONG[I] = AChar then
    begin
      Result := I;
      Break;
    end;
  end;
end;

function JongIndex(const AChar: Char): Integer;
begin
  Result := -1;

  for var I := 1 to High(JONGSEONG) do
  begin
    if JONGSEONG[I] = AChar then
    begin
      Result := I;
      Break;
    end;
  end;
end;

// 복모음 결합: ㅗ+ㅏ=ㅘ 등. 결합 불가면 #0
function CombineJung(const AFirst, ASecond: Char): Char;
begin
  Result := #0;

  if AFirst = 'ㅗ' then
  begin
    case ASecond of
      'ㅏ': Result := 'ㅘ';
      'ㅐ': Result := 'ㅙ';
      'ㅣ': Result := 'ㅚ';
    end;
  end
  else
  if AFirst = 'ㅜ' then
  begin
    case ASecond of
      'ㅓ': Result := 'ㅝ';
      'ㅔ': Result := 'ㅞ';
      'ㅣ': Result := 'ㅟ';
    end;
  end
  else
  if AFirst = 'ㅡ' then
  begin
    if ASecond = 'ㅣ' then
    begin
      Result := 'ㅢ';
    end;
  end;
end;

// 복모음을 마지막 입력 이전 상태로 되돌림 (백스페이스용). 되돌릴 수 없으면 #0
function ReduceJung(const AJung: Char): Char;
begin
  case AJung of
    'ㅘ', 'ㅙ', 'ㅚ': Result := 'ㅗ';
    'ㅝ', 'ㅞ', 'ㅟ': Result := 'ㅜ';
    'ㅢ':             Result := 'ㅡ';
  else
    Result := #0;
  end;
end;

// 겹받침 결합: ㄱ+ㅅ=ㄳ 등. 결합 불가면 #0
function CombineJong(const AFirst, ASecond: Char): Char;
begin
  Result := #0;

  if AFirst = 'ㄱ' then
  begin
    if ASecond = 'ㅅ' then
    begin
      Result := 'ㄳ';
    end;
  end
  else
  if AFirst = 'ㄴ' then
  begin
    case ASecond of
      'ㅈ': Result := 'ㄵ';
      'ㅎ': Result := 'ㄶ';
    end;
  end
  else
  if AFirst = 'ㄹ' then
  begin
    case ASecond of
      'ㄱ': Result := 'ㄺ';
      'ㅁ': Result := 'ㄻ';
      'ㅂ': Result := 'ㄼ';
      'ㅅ': Result := 'ㄽ';
      'ㅌ': Result := 'ㄾ';
      'ㅍ': Result := 'ㄿ';
      'ㅎ': Result := 'ㅀ';
    end;
  end
  else
  if AFirst = 'ㅂ' then
  begin
    if ASecond = 'ㅅ' then
    begin
      Result := 'ㅄ';
    end;
  end;
end;

// 겹받침 분해: 도깨비불/백스페이스 공용. AJong이 겹받침이면 앞 받침과 뒤 자음을 돌려준다
function SplitJong(const AJong: Char; out AFirst, ASecond: Char): Boolean;
begin
  Result := True;
  AFirst := #0;
  ASecond := #0;

  case AJong of
    'ㄳ': begin AFirst := 'ㄱ'; ASecond := 'ㅅ'; end;
    'ㄵ': begin AFirst := 'ㄴ'; ASecond := 'ㅈ'; end;
    'ㄶ': begin AFirst := 'ㄴ'; ASecond := 'ㅎ'; end;
    'ㄺ': begin AFirst := 'ㄹ'; ASecond := 'ㄱ'; end;
    'ㄻ': begin AFirst := 'ㄹ'; ASecond := 'ㅁ'; end;
    'ㄼ': begin AFirst := 'ㄹ'; ASecond := 'ㅂ'; end;
    'ㄽ': begin AFirst := 'ㄹ'; ASecond := 'ㅅ'; end;
    'ㄾ': begin AFirst := 'ㄹ'; ASecond := 'ㅌ'; end;
    'ㄿ': begin AFirst := 'ㄹ'; ASecond := 'ㅍ'; end;
    'ㅀ': begin AFirst := 'ㄹ'; ASecond := 'ㅎ'; end;
    'ㅄ': begin AFirst := 'ㅂ'; ASecond := 'ㅅ'; end;
  else
    Result := False;
  end;
end;

{$REGION '초성 검색'}

const
  // 첫가끝 자모(풀어 쓴 꼴)의 구간
  CONJOINING_FIRST = $1100;
  CONJOINING_LAST = $11FF;
  LEAD_BASE = $1100;    // 초성 19자
  LEAD_COUNT = 19;
  VOWEL_BASE = $1161;   // 중성 21자
  VOWEL_COUNT = 21;
  TAIL_BASE = $11A7;    // 종성: TAIL_BASE + 1 이 첫 받침(JONGSEONG[1])
  TAIL_COUNT = 28;

function SyllableJong(C: Char): Integer; inline;
begin
  Result := (Ord(C) - HANGUL_BASE) mod 28;
end;

function ContainsHangul(const AText: string): Boolean;
begin
  for var C in AText do
  begin
    if IsSyllable(C) or ((Ord(C) >= $3131) and (Ord(C) <= $318E)) or
       ((Ord(C) >= CONJOINING_FIRST) and (Ord(C) <= CONJOINING_LAST)) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function ComposeJamo(const AText: string; out AStarts: TArray<Integer>): string;
begin
  var LTextLength := Length(AText);
  SetLength(Result, LTextLength);
  SetLength(AStarts, LTextLength + 1);

  var LCount := 0;
  var LSource := 1;
  while LSource <= LTextLength do
  begin
    var LCode := Ord(AText[LSource]);
    var LStart := LSource;
    var LOut := AText[LSource];
    Inc(LSource);

    if (LCode >= LEAD_BASE) and (LCode < LEAD_BASE + LEAD_COUNT) then
    begin
      // 초성 + 중성(+ 종성) 은 한 음절, 초성뿐이면 호환 자모
      LOut := CHOSEONG[LCode - LEAD_BASE];
      if (LSource <= LTextLength) and (Ord(AText[LSource]) >= VOWEL_BASE) and
         (Ord(AText[LSource]) < VOWEL_BASE + VOWEL_COUNT) then
      begin
        var LSyllable := HANGUL_BASE + ((LCode - LEAD_BASE) * 21 + (Ord(AText[LSource]) - VOWEL_BASE)) * 28;
        Inc(LSource);

        if (LSource <= LTextLength) and (Ord(AText[LSource]) > TAIL_BASE) and
           (Ord(AText[LSource]) < TAIL_BASE + TAIL_COUNT) then
        begin
          Inc(LSyllable, Ord(AText[LSource]) - TAIL_BASE);
          Inc(LSource);
        end;

        LOut := Char(LSyllable);
      end;
    end
    else
    if (LCode >= VOWEL_BASE) and (LCode < VOWEL_BASE + VOWEL_COUNT) then
    begin
      LOut := JUNGSEONG[LCode - VOWEL_BASE];
    end
    else
    if (LCode > TAIL_BASE) and (LCode < TAIL_BASE + TAIL_COUNT) then
    begin
      LOut := JONGSEONG[LCode - TAIL_BASE];
    end
    else
    if IsSyllable(AText[LStart]) and (SyllableJong(AText[LStart]) = 0) and (LSource <= LTextLength) and
       (Ord(AText[LSource]) > TAIL_BASE) and (Ord(AText[LSource]) < TAIL_BASE + TAIL_COUNT) then
    begin
      // 받침 없는 완성형 음절 뒤에 종성 자모가 따로 온 꼴
      LOut := Char(LCode + Ord(AText[LSource]) - TAIL_BASE);
      Inc(LSource);
    end;

    Inc(LCount);
    Result[LCount] := LOut;
    AStarts[LCount - 1] := LStart;
  end;

  SetLength(Result, LCount);
  AStarts[LCount] := LTextLength + 1;
  SetLength(AStarts, LCount + 1);
end;

function ComposeJamo(const AText: string): string;
begin
  for var C in AText do
  begin
    if (Ord(C) >= CONJOINING_FIRST) and (Ord(C) <= CONJOINING_LAST) then
    begin
      var LStarts: TArray<Integer>;
      Exit(ComposeJamo(AText, LStarts));
    end;
  end;

  Result := AText;
end;

function HangulCharMatch(AText, AQuery: Char; ALast: Boolean): THangulCharMatch;
begin
  if AText = AQuery then
  begin
    Exit(hcmExact);
  end;

  Result := hcmNone;
  if not IsSyllable(AText) then
  begin
    Exit;
  end;

  if IsChoJamo(AQuery) then
  begin
    if SyllableCho(AText) = AQuery then
    begin
      Result := hcmInitial;
    end;

    Exit;
  end;

  { 조합 중인 마지막 음절: 초성·중성이 같고 받침이 아직 덜 찬 것 — '파'는 '판'과, '갑'은 '값'과 맞는다. }
  if ALast and IsSyllable(AQuery) and
     ((Ord(AText) - HANGUL_BASE) div 28 = (Ord(AQuery) - HANGUL_BASE) div 28) then
  begin
    var LQueryJong := SyllableJong(AQuery);
    if LQueryJong = 0 then
    begin
      Exit(hcmPartial);
    end;

    var LFirst, LSecond: Char;
    if SplitJong(JONGSEONG[SyllableJong(AText)], LFirst, LSecond) and (LFirst = JONGSEONG[LQueryJong]) then
    begin
      Result := hcmPartial;
    end;
  end;
end;

{ 질의를 견줄 꼴로: 첫가끝 자모를 모으고, 소문자로, 겹자음 낱자(ㄳ)는 두 자음(ㄱㅅ)으로 푼다 —
  자음만 이어 쳐도 겹받침 낱자 하나로 묶어 주는 입력기가 있다. }
function NormalizeQuery(const AQuery: string): string;
begin
  Result := '';
  for var C in ComposeJamo(AQuery).ToLower do
  begin
    var LFirst, LSecond: Char;
    if SplitJong(C, LFirst, LSecond) then
    begin
      Result := Result + LFirst + LSecond;
    end
    else
    begin
      Result := Result + C;
    end;
  end;
end;

{ 도깨비불: 두벌식에서 '파일'을 치는 도중 '팡'이 된다(ㅇ 이 다음 글자의 초성이 되기 전). 마지막 음절의 받침(겹받침이면
  뒤쪽 자음)을 떼어 다음 글자의 초성으로 돌린 질의를 돌려준다 — '팡' → '파ㅇ', '갃' → '각ㅅ'. 해당 없으면 빈 문자열. }
function CarryLastJong(const AQuery: string): string;
begin
  Result := '';
  if (AQuery = '') or not IsSyllable(AQuery[Length(AQuery)]) then
  begin
    Exit;
  end;

  var LLast := AQuery[Length(AQuery)];
  var LJong := SyllableJong(LLast);
  if LJong = 0 then
  begin
    Exit;
  end;

  var LKept := 0;
  var LCarried := JONGSEONG[LJong];
  var LFirst, LSecond: Char;
  if SplitJong(LCarried, LFirst, LSecond) then
  begin
    LKept := JongIndex(LFirst);
    LCarried := LSecond;
  end;

  if not IsChoJamo(LCarried) then
  begin
    Exit;
  end;

  Result := Copy(AQuery, 1, Length(AQuery) - 1) + Char(Ord(LLast) - LJong + LKept) + LCarried;
end;

function HangulMatch(const AText, AQuery: string): Boolean;

  function Squeeze(const S: string): string;
  begin
    Result := '';
    for var C in S do
      if C > ' ' then   // 공백·제어 문자 무시
        Result := Result + C;
  end;

  function Found(const T, Q: string): Boolean;
  begin
    for var I := 0 to Length(T) - Length(Q) do
    begin
      var LOk := True;
      for var J := 1 to Length(Q) do
        if HangulCharMatch(T[I + J], Q[J], J = Length(Q)) = hcmNone then
        begin
          LOk := False;
          Break;
        end;
      if LOk then
        Exit(True);
    end;
    Result := False;
  end;

begin
  var Q := Squeeze(NormalizeQuery(AQuery));
  if Q = '' then
    Exit(True);

  var T := Squeeze(ComposeJamo(AText).ToLower);
  Result := Found(T, Q);
  if not Result then
  begin
    var LCarried := CarryLastJong(Q);
    Result := (LCarried <> '') and Found(T, LCarried);
  end;
end;

function HangulFuzzyMatch(const AText, AQuery: string; out AScore: Integer; out APositions: TArray<Integer>): Boolean;
var
  LText: string;
  LStarts: TArray<Integer>;
  LBestScore: Integer;
  LBestHits: TArray<Integer>;
  LFound: Boolean;

  { APattern 의 첫 글자를 꼭 AFrom 자리에 맞추고, 나머지는 그 뒤에서 가장 먼저 맞는 자리를 잡는다.
    ACarried 면 질의 끝의 두 글자가 조합 중인 한 글자에서 나온 것이다(CarryLastJong) — 음절은 조합 중으로 치고
    떼어 낸 자음에는 점수를 주지 않는다. 그래야 '팡'을 쳤을 때 '팡파르'가 '파일'보다 앞에 선다. }
  function RunFrom(const APattern: string; AFrom: Integer; ACarried: Boolean; out ARunScore: Integer;
    out AHits: TArray<Integer>): Boolean;
  begin
    ARunScore := 0;
    SetLength(AHits, Length(APattern));

    var LQueryAt := 1;
    var LTextAt := AFrom;
    while (LQueryAt <= Length(APattern)) and (LTextAt <= Length(LText)) do
    begin
      var LKind := HangulCharMatch(LText[LTextAt], APattern[LQueryAt], (LQueryAt = Length(APattern)) and not ACarried);
      if LKind <> hcmNone then
      begin
        var LCarriedPart := ACarried and (LQueryAt >= Length(APattern) - 1);
        var LGain := FUZZY_SCORE_EXACT;
        if LCarriedPart then
        begin
          LGain := FUZZY_SCORE_PARTIAL;
        end
        else
        if LKind = hcmPartial then
        begin
          LGain := FUZZY_SCORE_PARTIAL;
        end
        else
        if LKind = hcmInitial then
        begin
          LGain := FUZZY_SCORE_INITIAL;
        end;

        if (LTextAt = 1) or (LText[LTextAt - 1] = ' ') or (LText[LTextAt - 1] = '.') then
        begin
          Inc(LGain, FUZZY_SCORE_WORD_START);
        end;

        if (LQueryAt > 1) and (AHits[LQueryAt - 2] = LTextAt - 1) then
        begin
          Inc(LGain, FUZZY_SCORE_CONSECUTIVE);
        end;

        // 떼어 낸 자음(질의의 맨 끝)은 자리만 잡는다
        if not (ACarried and (LQueryAt = Length(APattern))) then
        begin
          Inc(ARunScore, LGain);
        end;

        AHits[LQueryAt - 1] := LTextAt;
        Inc(LQueryAt);
      end
      else
      if LQueryAt = 1 then
      begin
        Exit(False);
      end;

      Inc(LTextAt);
    end;

    Result := LQueryAt > Length(APattern);
  end;

  procedure Consider(const APattern: string; ACarried: Boolean);
  begin
    for var LFrom := 1 to Length(LText) - Length(APattern) + 1 do
    begin
      var LRunScore: Integer;
      var LHits: TArray<Integer>;
      if RunFrom(APattern, LFrom, ACarried, LRunScore, LHits) and (not LFound or (LRunScore > LBestScore)) then
      begin
        LFound := True;
        LBestScore := LRunScore;
        LBestHits := LHits;
      end;
    end;
  end;

begin
  AScore := 0;
  APositions := nil;

  var LQuery := NormalizeQuery(AQuery);
  if LQuery = '' then
  begin
    Exit(True);
  end;

  LText := ComposeJamo(AText, LStarts).ToLower;
  if Length(LText) <> Length(LStarts) - 1 then
  begin
    // 소문자로 바꾸며 길이가 달라지는 글자는 없지만, 그렇다면 위치를 믿을 수 없다 — 원래 대소문자로 견준다
    LText := ComposeJamo(AText, LStarts);
  end;

  LFound := False;
  LBestScore := 0;
  LBestHits := nil;
  Consider(LQuery, False);

  var LCarried := CarryLastJong(LQuery);
  if LCarried <> '' then
  begin
    Consider(LCarried, True);
  end;

  Result := LFound;
  if not Result then
  begin
    Exit;
  end;

  AScore := LBestScore;
  for var LHit in LBestHits do
  begin
    for var LSource := LStarts[LHit - 1] to LStarts[LHit] - 1 do
    begin
      APositions := APositions + [LSource];
    end;
  end;
end;

{$ENDREGION}

function IsHangulJamo(const AChar: Char): Boolean;
begin
  // 호환 자모 영역(ㄱ=U+3131 ~ ㅣ=U+3163)
  Result := (AChar >= #$3131) and (AChar <= #$3163);
end;

{$REGION '조사'}

type
  TJosaPair = record
    WithJong: string;      // 받침 있을 때
    NoJong: string;        // 받침 없을 때
    RieulTakesNo: Boolean; // ㄹ 받침이면 <받침 없음> 쪽을 쓴다 — (으)로 계열만 참
  end;

const
  // 주의: 긴 것이 앞이다. JosaFix 가 앞에서부터 맞혀 보므로 '으로'가 '으로서'를 가로채면 안 된다.
  JOSA_PAIRS: array[0..14] of TJosaPair = (
    (WithJong: '으로부터'; NoJong: '로부터'; RieulTakesNo: True),
    (WithJong: '으로서';   NoJong: '로서';   RieulTakesNo: True),
    (WithJong: '으로써';   NoJong: '로써';   RieulTakesNo: True),
    (WithJong: '으로';     NoJong: '로';     RieulTakesNo: True),
    (WithJong: '이여';     NoJong: '여';     RieulTakesNo: False),
    (WithJong: '이나';     NoJong: '나';     RieulTakesNo: False),
    (WithJong: '이란';     NoJong: '란';     RieulTakesNo: False),
    (WithJong: '이라';     NoJong: '라';     RieulTakesNo: False),
    (WithJong: '이랑';     NoJong: '랑';     RieulTakesNo: False),
    (WithJong: '이며';     NoJong: '며';     RieulTakesNo: False),
    (WithJong: '이';       NoJong: '가';     RieulTakesNo: False),
    (WithJong: '은';       NoJong: '는';     RieulTakesNo: False),
    (WithJong: '을';       NoJong: '를';     RieulTakesNo: False),
    (WithJong: '과';       NoJong: '와';     RieulTakesNo: False),
    (WithJong: '아';       NoJong: '야';     RieulTakesNo: False)
  );

  // 끝에서 건너뛸 글자 — '파일(문서)을' 에서 봐야 할 것은 ')' 가 아니라 '서'다.
  JOSA_SKIP: array[0..14] of Char = (
    ' ', #9, #$00A0, ')', ']', '}', '>', '"', '''', '』', '」', '》', '〉', '›', '»'
  );

// 낱말 끝에서 <판정에 쓸> 글자를 찾는다.
function LastMeaningfulChar(const AText: string; out AChar: Char): Boolean;
begin
  AChar := #0;
  for var I := High(AText) downto Low(AText) do
  begin
    var LSkip := False;
    for var J := Low(JOSA_SKIP) to High(JOSA_SKIP) do
    begin
      if AText[I] = JOSA_SKIP[J] then
      begin
        LSkip := True;
        Break;
      end;
    end;

    if not LSkip then
    begin
      AChar := AText[I];
      Exit(True);
    end;
  end;

  Result := False;
end;

function JongseongOf(const AText: string): TJongseong;
begin
  var LCh: Char;
  if not LastMeaningfulChar(AText, LCh) then
  begin
    Exit(jsUnknown);
  end;

  // 한글 음절 — 종성 인덱스는 28진. 8 이 ㄹ 이다(겹받침 ㄺ·ㄻ 따위는 ㄹ 로 치지 않는다).
  if (LCh >= #$AC00) and (LCh <= #$D7A3) then
  begin
    var LJong := (Ord(LCh) - $AC00) mod 28;
    if LJong = 0 then
    begin
      Exit(jsNone);
    end;

    if LJong = 8 then
    begin
      Exit(jsRieul);
    end;

    Exit(jsOther);
  end;

  // 주의: 숫자·영문은 <읽은 소리>로 판정한다. 일·칠·팔 과 엘·알 이 ㄹ 받침,
  //   삼·육·영 과 엠·엔 이 그 밖의 받침이다.
  case LCh of
    '1', '7', '8', 'l', 'L', 'r', 'R':
      begin
        Exit(jsRieul);
      end;
    '0', '3', '6', 'm', 'M', 'n', 'N':
      begin
        Exit(jsOther);
      end;
    '2', '4', '5', '9',
    'a'..'k', 'o'..'q', 's'..'z',
    'A'..'K', 'O'..'Q', 'S'..'Z':
      begin
        Exit(jsNone);
      end;
  end;

  Result := jsUnknown;
end;

// 이 조사가 아는 짝인가. 맞으면 짝 번호, 아니면 -1.
function FindJosaPair(const AParticle: string): Integer;
begin
  for var I := Low(JOSA_PAIRS) to High(JOSA_PAIRS) do
  begin
    if (AParticle = JOSA_PAIRS[I].WithJong) or (AParticle = JOSA_PAIRS[I].NoJong) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

// 받침 갈래로 짝의 한쪽을 고른다.
function PickJosa(const APair: TJosaPair; AJong: TJongseong): string;
begin
  if (AJong = jsNone) or ((AJong = jsRieul) and APair.RieulTakesNo) then
  begin
    Result := APair.NoJong;
  end
  else
  begin
    Result := APair.WithJong;
  end;
end;

function JosaOf(const AWord, AParticle: string): string;
begin
  Result := AParticle;

  var LPair := FindJosaPair(AParticle);
  if LPair < 0 then
  begin
    Exit;
  end;

  var LJong := JongseongOf(AWord);
  if LJong = jsUnknown then
  begin
    Exit;
  end;

  Result := PickJosa(JOSA_PAIRS[LPair], LJong);
end;

function Josa(const AWord, AParticle: string): string;
begin
  Result := AWord + JosaOf(AWord, AParticle);
end;

// APos 자리에서 '이(가)' 꼴 표기가 시작되는가. '가(이)' 처럼 뒤집어 적은 것도 받는다.
function MatchJosaNotation(const AText: string; APos: Integer; out APair, ALen: Integer): Boolean;
begin
  APair := -1;
  ALen := 0;
  for var I := Low(JOSA_PAIRS) to High(JOSA_PAIRS) do
  begin
    for var LSwapped := False to True do
    begin
      var LHead := JOSA_PAIRS[I].WithJong;
      var LTail := JOSA_PAIRS[I].NoJong;
      if LSwapped then
      begin
        LHead := JOSA_PAIRS[I].NoJong;
        LTail := JOSA_PAIRS[I].WithJong;
      end;

      var LPattern := LHead + '(' + LTail + ')';
      // '(으)로', '(이)나' — 받침 있는 쪽이 앞에 한 글자를 더 갖는 짝
      if LSwapped and JOSA_PAIRS[I].WithJong.EndsWith(JOSA_PAIRS[I].NoJong) then
      begin
        LPattern := '(' + JOSA_PAIRS[I].WithJong[1] + ')' + JOSA_PAIRS[I].NoJong;
      end;
      if Copy(AText, APos, Length(LPattern)) = LPattern then
      begin
        APair := I;
        ALen := Length(LPattern);
        Exit(True);
      end;
    end;
  end;

  Result := False;
end;

// APos 자리의 '{을|를}' — 받침이 있을 때와 없을 때의 글. 둘 다 한글일 때만이다.
function MatchJosaChoice(const AText: string; APos: Integer; out AChoice: TJosaPair; out ALen: Integer): Boolean;

  function IsHangulWord(const AWord: string): Boolean;
  begin
    Result := AWord <> '';
    for var LCh in AWord do
    begin
      Result := Result and (LCh >= #$AC00) and (LCh <= #$D7A3);
    end;
  end;

begin
  Result := False;
  if (APos > Length(AText)) or (AText[APos] <> '{') then
  begin
    Exit;
  end;

  var LClose := Pos('}', AText, APos);
  var LBar := Pos('|', AText, APos);
  if (LBar = 0) or (LClose < LBar) then
  begin
    Exit;
  end;

  AChoice.WithJong := Copy(AText, APos + 1, LBar - APos - 1);
  AChoice.NoJong := Copy(AText, LBar + 1, LClose - LBar - 1);
  AChoice.RieulTakesNo := False;
  if not IsHangulWord(AChoice.WithJong) or not IsHangulWord(AChoice.NoJong) then
  begin
    Exit;
  end;

  // 아는 짝이면 뒤집어 적었어도 맞다({를|을}). 모르는 짝은 적은 차례대로다({이에요|예요}).
  for var LPair in JOSA_PAIRS do
  begin
    if ((AChoice.WithJong = LPair.WithJong) and (AChoice.NoJong = LPair.NoJong)) or
      ((AChoice.WithJong = LPair.NoJong) and (AChoice.NoJong = LPair.WithJong)) then
    begin
      AChoice := LPair;
      Break;
    end;
  end;

  ALen := LClose - APos + 1;
  Result := True;
end;

function JosaFix(const AText: string): string;
begin
  if AText = '' then
  begin
    Exit('');
  end;

  var LBuilder := TStringBuilder.Create;
  try
    var I := Low(AText);
    while I <= High(AText) do
    begin
      var LPair := -1;
      var LLen := 0;
      var LChoice: TJosaPair;
      if MatchJosaNotation(AText, I, LPair, LLen) then
      begin
        LChoice := JOSA_PAIRS[LPair];
      end
      else
      if not MatchJosaChoice(AText, I, LChoice, LLen) then
      begin
        LBuilder.Append(AText[I]);
        Inc(I);
        Continue;
      end;

      var LJong := JongseongOf(LBuilder.ToString);
      if LJong = jsUnknown then
      begin
        // 판정할 수 없으면 적힌 그대로 둔다 — 찍어서 반을 틀리는 것보다 낫다.
        LBuilder.Append(Copy(AText, I, LLen));
        Inc(I, LLen);
        Continue;
      end;

      // 조사는 앞말에 붙여 쓴다 — '%s 을(를)' 로 적어 두었어도 빈칸은 거둔다.
      while (LBuilder.Length > 0) and CharInSet(LBuilder.Chars[LBuilder.Length - 1], [' ', #9]) do
      begin
        LBuilder.Length := LBuilder.Length - 1;
      end;

      LBuilder.Append(PickJosa(LChoice, LJong));
      Inc(I, LLen);
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

// APos 자리의 조사: 두 형태를 적은 것, 또는 한쪽만 적은 것(뒤에 한글이 이어지면 조사가 아니다).
function MatchJosa(const AText: string; APos: Integer; out APair: TJosaPair; out ALen: Integer; out ABare: Boolean): Boolean;
begin
  ABare := False;
  if MatchJosaChoice(AText, APos, APair, ALen) then
  begin
    Exit(True);
  end;

  var LIndex: Integer;
  if MatchJosaNotation(AText, APos, LIndex, ALen) then
  begin
    APair := JOSA_PAIRS[LIndex];
    Exit(True);
  end;

  for var I := Low(JOSA_PAIRS) to High(JOSA_PAIRS) do
  begin
    // 이여·이나·이란·이라·이랑·이며, 아/야 는 한쪽만 적으면 다른 말일 수 있다.
    if (I in [4..9]) or (I = 14) then
    begin
      Continue;
    end;

    for var LWord in [JOSA_PAIRS[I].WithJong, JOSA_PAIRS[I].NoJong] do
    begin
      if Copy(AText, APos, Length(LWord)) <> LWord then
      begin
        Continue;
      end;

      var LNext := APos + Length(LWord);
      if (LNext <= Length(AText)) and (AText[LNext] >= #$AC00) and (AText[LNext] <= #$D7A3) then
      begin
        Continue;
      end;

      APair := JOSA_PAIRS[I];
      ALen := Length(LWord);
      ABare := True;
      Exit(True);
    end;
  end;

  Result := False;
end;

function IsJosaCloser(AChar: Char): Boolean;
begin
  for var I := 3 to High(JOSA_SKIP) do
  begin
    if AChar = JOSA_SKIP[I] then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function JosaFollows(const AText: string; APos: Integer): Boolean;
begin
  var LPos := APos;
  while (LPos <= Length(AText)) and IsJosaCloser(AText[LPos]) do
  begin
    Inc(LPos);
  end;

  var LPair: TJosaPair;
  var LLen: Integer;
  var LBare: Boolean;
  Result := MatchJosa(AText, LPos, LPair, LLen, LBare);
end;

const
  // 값의 처음과 끝. 글에 쓰이지 않는 코드(비문자)다.
  VALUE_START = #$FDD1;
  VALUE_END = #$FDD0;

// 값마다 VALUE_START, VALUE_END 로 싼 글의 조사를 맞춘다. 값 안의 글은 그대로 둔다.
function FitJosa(const AText: string): string;
begin
  Result := '';
  var I := 1;
  while I <= Length(AText) do
  begin
    if AText[I] = VALUE_START then
    begin
      var LEnd := Pos(VALUE_END, AText, I);
      Result := Result + Copy(AText, I + 1, LEnd - I - 1);
      I := LEnd + 1;
      while (I <= Length(AText)) and IsJosaCloser(AText[I]) do
      begin
        Result := Result + AText[I];
        Inc(I);
      end;

      // 조사는 앞말에 붙여 쓴다 — '%s 을(를)' 의 빈칸은 거둔다. 한쪽만 적은 것은 붙어 있을 때만 조사다.
      var LAt := I;
      while (LAt <= Length(AText)) and (AText[LAt] = ' ') do
      begin
        Inc(LAt);
      end;

      var LPair: TJosaPair;
      var LLen: Integer;
      var LBare: Boolean;
      if MatchJosa(AText, LAt, LPair, LLen, LBare) and not (LBare and (LAt > I)) then
      begin
        var LJong := JongseongOf(Result);
        if LJong <> jsUnknown then
        begin
          Result := Result + PickJosa(LPair, LJong);
          I := LAt + LLen;
        end;
      end;
      Continue;
    end;

    // 값에 바로 붙지 않은 '%d건{을|를}' 도 앞 글에 맞춘다.
    var LChoice: TJosaPair;
    var LChoiceLen: Integer;
    if MatchJosaChoice(AText, I, LChoice, LChoiceLen) then
    begin
      var LBefore := JongseongOf(Result);
      Result := Result + (if LBefore = jsUnknown then Copy(AText, I, LChoiceLen) else PickJosa(LChoice, LBefore));
      Inc(I, LChoiceLen);
      Continue;
    end;

    Result := Result + AText[I];
    Inc(I);
  end;
end;

function JosaFormat(const AFormat: string; const AArgs: array of const): string;
begin
  var LFormat := '';
  var I := 1;
  while I <= Length(AFormat) do
  begin
    if (AFormat[I] <> '%') or (I = Length(AFormat)) then
    begin
      LFormat := LFormat + AFormat[I];
      Inc(I);
      Continue;
    end;

    if AFormat[I + 1] = '%' then
    begin
      LFormat := LFormat + '%%';
      Inc(I, 2);
      Continue;
    end;

    var LFirst := I;
    Inc(I);
    while (I < Length(AFormat)) and CharInSet(AFormat[I], ['0'..'9', '-', ':', '.', '*']) do
    begin
      Inc(I);
    end;

    LFormat := LFormat + VALUE_START + Copy(AFormat, LFirst, I - LFirst + 1) + VALUE_END;
    Inc(I);
  end;

  Result := FitJosa(Format(LFormat, AArgs));
end;

function BoundText(const AValue: TVarRec): string;
begin
  case AValue.VType of
    vtInteger: Result := IntToStr(AValue.VInteger);
    vtInt64: Result := IntToStr(AValue.VInt64^);
    vtQWord: Result := UIntToStr(AValue.VQWord^);
    vtExtended: Result := FloatToStr(AValue.VExtended^);
    vtCurrency: Result := CurrToStr(AValue.VCurrency^);
  else
    begin
      var LOne: array[0..0] of TVarRec;
      LOne[0] := AValue;
      Result := Format('%s', LOne);
    end;
  end;
end;

function JosaBind(const AText: string; const AValues: array of const): string;
begin
  if Odd(Length(AValues)) then
  begin
    raise EArgumentException.Create('JosaBind: a name without a value');
  end;

  var LText := '';
  var I := 1;
  while I <= Length(AText) do
  begin
    // '{{' 와 '}}' 는 중괄호 글자다
    if CharInSet(AText[I], ['{', '}']) and (Copy(AText, I + 1, 1) = AText[I]) then
    begin
      LText := LText + VALUE_START + AText[I] + VALUE_END;
      Inc(I, 2);
      Continue;
    end;

    var LClose := if AText[I] = '{' then Pos('}', AText, I) else 0;
    var LName := Copy(AText, I + 1, LClose - I - 1);
    if (LClose = 0) or LName.Contains('|') then
    begin
      LText := LText + AText[I];
      Inc(I);
      Continue;
    end;

    var LFound := False;
    for var J := 0 to Length(AValues) div 2 - 1 do
    begin
      if SameText(BoundText(AValues[J * 2]), LName) then
      begin
        LText := LText + VALUE_START + BoundText(AValues[J * 2 + 1]) + VALUE_END;
        LFound := True;
        Break;
      end;
    end;

    if not LFound then
    begin
      raise EArgumentException.CreateFmt('JosaBind: no value for {%s}', [LName]);
    end;

    I := LClose + 1;
  end;

  Result := FitJosa(LText);
end;

{$ENDREGION}

{$REGION 'THangulComposer'}

constructor THangulComposer.Create;
begin
  inherited Create;
  Reset;
end;

function THangulComposer.Backspace: Boolean;
begin
  Result := IsComposing;

  if not Result then
  begin
    Exit;
  end;

  if FJong > 0 then
  begin
    // 겹받침이면 홑받침으로, 홑받침이면 제거
    var LFirst: Char;
    var LSecond: Char;
    if SplitJong(JONGSEONG[FJong], LFirst, LSecond) then
    begin
      FJong := JongIndex(LFirst);
    end
    else
    begin
      FJong := 0;
    end;
  end
  else
  if FJung >= 0 then
  begin
    // 복모음이면 단모음으로, 단모음이면 제거
    var LReduced := ReduceJung(JUNGSEONG[FJung]);
    if LReduced <> #0 then
    begin
      FJung := JungIndex(LReduced);
    end
    else
    begin
      FJung := -1;
    end;
  end
  else
  begin
    FCho := -1;
  end;
end;

function THangulComposer.ComposeText: string;
begin
  if (FCho >= 0) and (FJung >= 0) then
  begin
    Result := Char(HANGUL_BASE + (FCho * 21 + FJung) * 28 + FJong);
  end
  else
  if FCho >= 0 then
  begin
    Result := CHOSEONG[FCho];
  end
  else
  if FJung >= 0 then
  begin
    Result := JUNGSEONG[FJung];
  end
  else
  begin
    Result := '';
  end;
end;

function THangulComposer.Feed(const AJamo: Char; out ACommitted: string): string;
begin
  ACommitted := '';

  var LChoIdx := ChoIndex(AJamo);
  var LJungIdx := JungIndex(AJamo);

  if LJungIdx >= 0 then
  begin
    // 모음 입력
    if FJong > 0 then
    begin
      // 도깨비불: 받침(겹받침이면 뒤 자음만)이 새 음절의 초성으로 넘어간다
      var LFirst: Char;
      var LSecond: Char;
      var LNewCho: Char;
      if SplitJong(JONGSEONG[FJong], LFirst, LSecond) then
      begin
        LNewCho := LSecond;
        FJong := JongIndex(LFirst);
      end
      else
      begin
        LNewCho := JONGSEONG[FJong];
        FJong := 0;
      end;

      ACommitted := ComposeText;
      FCho := ChoIndex(LNewCho);
      FJung := LJungIdx;
      FJong := 0;
    end
    else
    if FJung >= 0 then
    begin
      // 복모음 결합 시도 (초성 유무와 무관)
      var LCombined := CombineJung(JUNGSEONG[FJung], AJamo);
      if LCombined <> #0 then
      begin
        FJung := JungIndex(LCombined);
      end
      else
      begin
        ACommitted := ComposeText;
        FCho := -1;
        FJung := LJungIdx;
        FJong := 0;
      end;
    end
    else
    begin
      // 초성만 있거나 빈 상태
      FJung := LJungIdx;
    end;
  end
  else
  if LChoIdx >= 0 then
  begin
    // 자음 입력
    if (FCho >= 0) and (FJung >= 0) then
    begin
      if FJong > 0 then
      begin
        // 겹받침 결합 시도
        var LCombined := CombineJong(JONGSEONG[FJong], AJamo);
        if LCombined <> #0 then
        begin
          FJong := JongIndex(LCombined);
        end
        else
        begin
          ACommitted := ComposeText;
          FCho := LChoIdx;
          FJung := -1;
          FJong := 0;
        end;
      end
      else
      begin
        // 받침 시도 (ㄸ/ㅃ/ㅉ 는 받침 불가 → 새 음절)
        var LJongIdx := JongIndex(AJamo);
        if LJongIdx > 0 then
        begin
          FJong := LJongIdx;
        end
        else
        begin
          ACommitted := ComposeText;
          FCho := LChoIdx;
          FJung := -1;
          FJong := 0;
        end;
      end;
    end
    else
    begin
      // 빈 상태·초성만·모음만 → 기존 조합 확정 후 새 초성 시작
      ACommitted := ComposeText;
      FCho := LChoIdx;
      FJung := -1;
      FJong := 0;
    end;
  end
  else
  begin
    // 자모가 아닌 문자: 조합 확정 후 그대로 확정 텍스트에 덧붙임
    ACommitted := ComposeText + AJamo;
    Reset;
  end;

  Result := ComposeText;
end;

function THangulComposer.GetIsComposing: Boolean;
begin
  Result := (FCho >= 0) or (FJung >= 0);
end;

procedure THangulComposer.Reset;
begin
  FCho := -1;
  FJung := -1;
  FJong := 0;
end;

{$ENDREGION}

{$REGION '수 읽기'}

function HangulNumber(const ANumber: string): string;
const
  DIGITS = '영일이삼사오육칠팔구';
  PLACES: array[0..3] of string = ('', '십', '백', '천');
  GROUPS: array[0..12] of string = ('', '만', '억', '조', '경', '해', '자', '양', '구', '간', '정', '재', '극');
begin
  Result := '';

  var LText := ANumber;
  var LNegative := LText.StartsWith('-');
  if LNegative then
  begin
    Delete(LText, 1, 1);
  end;

  var LFraction := '';
  var LPoint := Pos('.', LText);
  if LPoint > 0 then
  begin
    LFraction := Copy(LText, LPoint + 1, MaxInt);
    SetLength(LText, LPoint - 1);
  end;

  for var LChar in LText + LFraction do
  begin
    if (LChar < '0') or (LChar > '9') then
    begin
      Exit;
    end;
  end;

  while (LText <> '') and (LText[1] = '0') do
  begin
    Delete(LText, 1, 1);
  end;

  if ((LText = '') and (LFraction = '') and (Pos('0', ANumber) = 0)) or (Length(LText) > Length(GROUPS) * 4) then
  begin
    Exit;
  end;

  { 네 자리씩 읽고 만, 억, 조를 붙인다 }
  var LGroupText := '';
  for var I := 1 to Length(LText) do
  begin
    var LRight := Length(LText) - I;
    var LDigit := Ord(LText[I]) - Ord('0');
    if LDigit > 0 then
    begin
      LGroupText := LGroupText + DIGITS[LDigit + 1] + PLACES[LRight mod 4];
    end;

    if (LRight mod 4 = 0) and (LGroupText <> '') then
    begin
      Result := Result + (if Result = '' then '' else ' ') + LGroupText + GROUPS[LRight div 4];
      LGroupText := '';
    end;
  end;

  if Result = '' then
  begin
    Result := '영';
  end;

  if LFraction <> '' then
  begin
    Result := Result + '점';
    for var LChar in LFraction do
    begin
      Result := Result + DIGITS[Ord(LChar) - Ord('0') + 1];
    end;
  end;

  if LNegative then
  begin
    Result := '마이너스 ' + Result;
  end;
end;

{$ENDREGION}

end.
