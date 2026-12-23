// 한글을 다루는 것들 중 <무게 없는 것>의 자리. 여기 있는 것은 늘 쓸 수 있다.
//   ① 두벌식 조합 오토마타: OS IME에 의존하지 않고 자모를 받아 완성형 음절로 조합한다.
//   ② 조사 고르기: 받침을 보고 이/가·은/는·을/를 따위를 고른다.
//
// 주의: 런타임이 있어야 제값을 하는 한국어는 <FBHangul 패키지>에 따로 있다:
//     System.Hangul.Text   숫자·기호·전화·시각·수사를 <읽는 글>로 — '1,234억' -> '천이백삼십사억'
//                     (lumivoice.dll 0.5MB. 없으면 원문 그대로)
//     System.Hangul.G2P    발음 변환 — '대전역입니다' -> [대전녁임니다]
//     SCKiwi          형태소 분석 (kiwi_x64.dll 22MB + 모델 104MB. 없으면 물러선다)
//   가르는 선은 「앱이 그 런타임을 배포할 의사가 있는가」다.
unit System.Hangul;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>낱말 끝소리(받침) 갈래. 조사를 고르는 데 씁니다.</summary>
  /// <remarks>
  ///   주의: <c>jsRieul</c>(ㄹ 받침)을 따로 두는 까닭은 <b>「(으)로」 하나 때문</b>입니다.
  ///   다른 조사는 「받침이 있나 없나」 둘로 갈리는데 「(으)로」만 ㄹ 받침을 받침 없는 쪽으로
  ///   칩니다 — 「서울<b>로</b>」이지 「서울으로」가 아닙니다.
  /// </remarks>
  TJongseong = (
    jsNone,
    jsRieul,
    jsOther,
    jsUnknown
  );

  /// <summary>두벌식 한글 조합 오토마타.
  /// 호환 자모(ㄱ~ㅎ, ㅏ~ㅣ)를 한 글자씩 입력받아 완성형 음절(가~힣)로 조합합니다.
  /// 도깨비불 현상(받침이 다음 음절 초성으로 넘어가는 규칙), 겹받침(ㄳ, ㄵ 등),
  /// 복모음(ㅘ, ㅢ 등) 결합을 모두 처리하며, 조합 중 자모 단위 백스페이스를 지원합니다.</summary>
  THangulComposer = class
  private
    FCho: Integer;
    FJong: Integer;
    FJung: Integer;
    function ComposeText: string;
    function GetIsComposing: Boolean;
  public
    constructor Create;

    /// <summary>조합 중인 글자에서 마지막 자모 하나를 제거합니다.
    /// 겹받침은 홑받침으로, 복모음은 단모음으로 되돌립니다.</summary>
    /// <returns>조합 중이어서 백스페이스를 소비했으면 True, 조합 중이 아니면 False</returns>
    function Backspace: Boolean;

    /// <summary>자모 하나를 입력해 조합을 진행합니다.</summary>
    /// <param name="AJamo">입력 자모 (호환 자모: ㄱ~ㅎ, ㅏ~ㅣ)</param>
    /// <param name="ACommitted">이번 입력으로 확정(더 이상 변하지 않음)된 텍스트. 없으면 빈 문자열</param>
    /// <returns>현재 조합 중인 텍스트 (화면에서 ACommitted 뒤에 이어 표시)</returns>
    function Feed(const AJamo: Char; out ACommitted: string): string;

    /// <summary>조합 상태를 초기화합니다. 조합 중이던 텍스트는 그대로 확정된 것으로 간주합니다.</summary>
    procedure Reset;

    /// <summary>현재 조합 중인 텍스트 (조합 중이 아니면 빈 문자열).</summary>
    property Composing: string read ComposeText;
    /// <summary>현재 글자를 조합 중이면 True.</summary>
    property IsComposing: Boolean read GetIsComposing;
  end;

/// <summary>문자가 두벌식 자판에서 입력 가능한 호환 자모(자음/모음)인지 확인합니다.</summary>
function IsHangulJamo(const AChar: Char): Boolean;

/// <summary>낱말의 끝소리(받침) 갈래를 판정합니다. 조사를 고르는 근거입니다.</summary>
/// <param name="AText">판정할 낱말. 끝의 빈칸과 닫는 괄호·따옴표는 건너뛰고 그 앞 글자를 봅니다.</param>
/// <returns>받침 갈래. 판정할 수 없으면 <c>jsUnknown</c></returns>
/// <remarks>
///   한글 음절 말고도 숫자와 영문 낱자를 <b>읽은 소리</b>로 판정합니다 — 「3<b>이</b>」(삼),
///   「2<b>가</b>」(이), 「HTML<b>이</b>」(엘), 「API<b>가</b>」(아이).
///   주의: 판정할 수 없으면 <b>지어내지 않고</b> <c>jsUnknown</c> 을 돌려줍니다. 기호로 끝나거나
///   빈 문자열인 경우인데, 이때 조사를 찍으면 반은 틀립니다. 부르는 쪽이 손대지 않는 편이 낫습니다.
/// </remarks>
function JongseongOf(const AText: string): TJongseong;

/// <summary>낱말 뒤에 알맞은 조사를 붙여 돌려줍니다.</summary>
/// <param name="AWord">앞말</param>
/// <param name="AParticle">붙일 조사. 짝 중 <b>아무 쪽이나</b> 적으면 됩니다(<c>'을'</c>이든 <c>'를'</c>이든).</param>
/// <returns>앞말 + 고른 조사</returns>
/// <example>
///   <code>
///   Josa('파일', '을')   // '파일을'
///   Josa('문서', '을')   // '문서를'
///   Josa('서울', '으로') // '서울로'  — ㄹ 받침은 (으)로 에서만 다르게 간다
///   </code>
/// </example>
/// <remarks>
///   주의: 모르는 조사를 주면 <b>그대로 붙입니다</b>. 아래 짝만 압니다 —
///   이/가 · 은/는 · 을/를 · 과/와 · 아/야 · (이)여 · (으)로 · (으)로서 · (으)로써 ·
///   (으)로부터 · (이)나 · (이)란 · (이)라 · (이)랑 · (이)며.
/// </remarks>
function Josa(const AWord, AParticle: string): string;

/// <summary>이미 만들어진 문장의 «이(가)» 꼴 표기를 알맞은 조사 하나로 바꿉니다.</summary>
/// <param name="AText">«…이(가)…» 처럼 두 형태를 함께 적어 둔 문장</param>
/// <returns>조사가 하나로 정해진 문장</returns>
/// <example>
///   <code>
///   // resourcestring 은 그대로 두고 <b>내보내기 직전에</b> 한 번 감싼다.
///   ConfirmYesNo(JosaFix(Format(SDeleteConfirm, [LName])));  // '%s을(를) 지울까요?' -> '파일을 지울까요?'
///   </code>
/// </example>
/// <remarks>
///   <c>Josa</c> 와 달리 <b>이미 있는 메시지를 고치지 않아도 되는</b> 것이 값입니다.
///   «가(이)» 처럼 뒤집어 적은 것도 받습니다.
///   주의: 조사는 앞말에 붙여 쓰므로 <b>사이의 빈칸은 거둡니다</b> — <c>'%s 을(를)'</c> 로 적어 두어도
///   결과는 「파일을」입니다.
///   주의: 앞말을 판정할 수 없으면(기호로 끝나거나 앞이 비었으면) <b>그 자리는 손대지 않습니다</b>.
///   반반 확률로 찍는 것보다 «이(가)» 를 남기는 편이 낫습니다 — 지금보다 나빠지지 않습니다.
/// </remarks>
function JosaFix(const AText: string): string;

/// <summary>낱말에 알맞은 조사만 돌려줍니다(앞말을 직접 조립할 때).</summary>
/// <param name="AWord">앞말</param>
/// <param name="AParticle">고를 조사. 짝 중 아무 쪽이나 적으면 됩니다.</param>
/// <returns>고른 조사. 모르는 조사이거나 앞말을 판정할 수 없으면 <c>AParticle</c> 그대로</returns>
function JosaOf(const AWord, AParticle: string): string;

/// <summary>초성 문자열 — 완성형 음절(가~힣)은 그 초성 자모로, 나머지는 그대로 둡니다. 예: '처방 조회' → 'ㅊㅂ ㅈㅎ'.</summary>
function ChosungOf(const AText: string): string;

/// <summary>
///   초성 섞어 찾기 — <c>AQuery</c> 가 <c>AText</c> 의 이어진 한 부분과 맞는가(공백 무시, 영문 대소문자 무시).
/// </summary>
/// <remarks>
///   질의의 자음 자모(ㄱ~ㅎ)는 음절의 초성과, 완성형 음절은 같은 음절과, 그 밖은 같은 글자와 맞습니다.
///   주의: 질의 <b>마지막</b> 음절이 받침 없이 끝나면 받침 있는 음절과도 맞습니다 — 입력기가 조합 중인 '처바'가
///   '처방'과 맞아야 타이핑 중에도 결과가 끊기지 않습니다.
///   예: 'ㅊㅂ' · 'ㅊㅂㅈㅎ' · '처방ㅈ' · '처바' 는 모두 '처방 조회'와 맞습니다. 빈 질의는 모두와 맞습니다.
/// </remarks>
function HangulMatch(const AText, AQuery: string): Boolean;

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

function HangulMatch(const AText, AQuery: string): Boolean;

  function Squeeze(const S: string): string;
  begin
    Result := '';
    for var C in S.ToLower do
      if C > ' ' then   // 공백·제어 문자 무시
        Result := Result + C;
  end;

  function CharMatch(T, Q: Char; ALast: Boolean): Boolean;
  begin
    if T = Q then
      Exit(True);
    if IsChoJamo(Q) then
      Exit(IsSyllable(T) and (SyllableCho(T) = Q));
    { 조합 중인 마지막 음절: 받침 없는 질의 음절은 초성·중성이 같은 음절과 맞는다. }
    if ALast and IsSyllable(Q) and IsSyllable(T) and ((Ord(Q) - HANGUL_BASE) mod 28 = 0) then
      Exit((Ord(T) - HANGUL_BASE) div 28 = (Ord(Q) - HANGUL_BASE) div 28);
    Result := False;
  end;

begin
  var T := Squeeze(AText);
  var Q := Squeeze(AQuery);
  if Q = '' then
    Exit(True);
  for var I := 0 to Length(T) - Length(Q) do
  begin
    var LOk := True;
    for var J := 1 to Length(Q) do
      if not CharMatch(T[I + J], Q[J], J = Length(Q)) then
      begin
        LOk := False;
        Break;
      end;
    if LOk then
      Exit(True);
  end;
  Result := False;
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
function PickJosa(APairIndex: Integer; AJong: TJongseong): string;
begin
  if (AJong = jsNone) or ((AJong = jsRieul) and JOSA_PAIRS[APairIndex].RieulTakesNo) then
  begin
    Result := JOSA_PAIRS[APairIndex].NoJong;
  end
  else
  begin
    Result := JOSA_PAIRS[APairIndex].WithJong;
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

  Result := PickJosa(LPair, LJong);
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
      if not MatchJosaNotation(AText, I, LPair, LLen) then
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

      LBuilder.Append(PickJosa(LPair, LJong));
      Inc(I, LLen);
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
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

end.
