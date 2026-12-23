{ 문서 훑기 — <b>목차</b>와 <b>문서 정보</b>가 함께 쓰는 한 벌.

  주의: <b>두 기능이 같은 유닛에 있는 이유</b>: 둘 다 원문을 <b>줄 단위로</b> 훑으면서 같은
  것 하나를 조심해야 한다 — <b>울타리 코드 블록</b>(``` 또는 ~~~). 그 안의 <c>#</c> 는
  제목이 아니고 그 안의 글자는 본문이 아니다. 훑는 코드가 둘이면 한쪽만 고치는 날이 온다.

  주의: <b>화면이 아니라 원문을 읽는다.</b> 편집기(페이지)에 물으면 더 정확하겠지만 비동기라
  「메뉴를 눌렀는데 잠시 뒤에 창이 뜨는」 모양이 되고, 목차는 <b>글자를 치는 동안</b>에도
  따라가야 해서 왕복이 잦다. 원문은 호스트가 이미 들고 있다. }
unit Vcl.TextEditor.MarkdownScan;

interface

{$REGION 'uses'}
uses
  System.Classes;
{$ENDREGION}

const
  /// <summary>제목이 아닌 덩이(코드 블록·표·앞맺음)의 접기 수준.</summary>
  /// <remarks>주의: 제목의 최대 단계(6)보다 크게 둔다 — 「제목 6까지 접기」에도 함께 접히도록.
  ///   덩이는 본문의 일부이지 <b>구역의 경계</b>가 아니므로 언제나 가장 안쪽이다.</remarks>
  MD_FOLD_LEVEL_BLOCK = 7;

type
  /// <summary>목차 한 줄 — 원문에서 찾은 제목 하나.</summary>
  TMdHeading = record
    /// <summary>제목 단계(1~6).</summary>
    Level: Integer;
    /// <summary>제목 글자(<c>#</c> 와 앞뒤 공백을 걷어낸 것).</summary>
    Title: string;
    /// <summary>원문에서 이 제목이 있는 줄(0부터).</summary>
    Line: Integer;
  end;

  TMdHeadings = TArray<TMdHeading>;

  /// <summary>접을 수 있는 구간 하나.</summary>
  /// <remarks>주의: 줄 번호는 <b>0부터</b>다 — 편집기의 <c>AddD2DFoldRange</c> 가 그 셈을 쓴다.
  ///   <para>주의: <c>ToLine</c> 은 <b>포함</b>이다. 접으면 <c>FromLine</c> 만 남고 그 아래가 숨는다.</para></remarks>
  TMdFoldRange = record
    /// <summary>구간의 첫 줄(접어도 이 줄은 보인다).</summary>
    FromLine: Integer;
    /// <summary>구간의 마지막 줄(포함).</summary>
    ToLine: Integer;
    /// <summary>제목이면 단계(1~6), 그 밖의 덩이는 <see cref="MD_FOLD_LEVEL_BLOCK"/>.</summary>
    Level: Integer;
  end;

  TMdFoldRanges = TArray<TMdFoldRange>;

  /// <summary>[SC] 울타리 코드 블록 안에서 그 줄이 맡은 자리.</summary>
  TMdFenceRole = (
    /// <summary>코드 블록 밖.</summary>
    mfrNone,
    /// <summary>여는 울타리 줄(정보 문자열이 붙을 수 있다).</summary>
    mfrOpen,
    /// <summary>블록 안의 내용 줄 — 울타리처럼 생겼으나 닫지 못하는 줄도 여기다.</summary>
    mfrInside,
    /// <summary>닫는 울타리 줄.</summary>
    mfrClose
  );

  /// <summary>문서 정보 창이 보여 줄 숫자 묶음.</summary>
  /// <remarks>주의: <b>「본문」 기준이 무엇인지가 이 레코드의 전부다</b> — 코드 블록 안의 글자는
  ///   낱말·글자 수에서 <b>뺀다</b>. 코드는 읽는 글이 아니라서, 넣으면 「읽는 시간」이
  ///   엉뚱하게 부풀고 사람이 셈한 값과 어긋난다.</remarks>
  TMdDocStats = record
    /// <summary>전체 줄 수(빈 줄 포함).</summary>
    Lines: Integer;
    /// <summary>본문 글자 수(공백 포함, 코드 블록 제외).</summary>
    Chars: Integer;
    /// <summary>본문 글자 수(공백 제외, 코드 블록 제외).</summary>
    CharsNoSpace: Integer;
    /// <summary>본문 낱말 수 — 공백으로 끊어 센다.</summary>
    Words: Integer;
    /// <summary>빈 줄로 갈린 본문 덩이 수.</summary>
    Paragraphs: Integer;
    /// <summary>제목 수(단계별). 인덱스 1~6 을 쓴다.</summary>
    Headings: array[0..6] of Integer;
    /// <summary>제목 전체 수.</summary>
    HeadingCount: Integer;
    /// <summary>울타리 코드 블록 수.</summary>
    CodeBlocks: Integer;
    /// <summary>코드 블록 안의 줄 수.</summary>
    CodeLines: Integer;
    /// <summary>표의 수(구분선 <c>|---|</c> 로 센다).</summary>
    Tables: Integer;
    /// <summary>그림(<c>![…](…)</c>)의 수.</summary>
    Images: Integer;
    /// <summary>링크(<c>[…](…)</c>)의 수. 그림은 빼고 센다.</summary>
    Links: Integer;
    /// <summary>목록 항목 수(글머리·번호·체크 모두).</summary>
    ListItems: Integer;
    /// <summary>인용 줄 수.</summary>
    QuoteLines: Integer;
  end;

/// <summary>원문에서 제목을 뽑아 목차를 만든다.</summary>
/// <param name="AText">문서 원문(마크다운).</param>
/// <returns>문서에 나온 차례 그대로의 제목 목록. 없으면 빈 배열.</returns>
/// <remarks>
///   주의: <c>#</c> 뒤에 공백이 없으면 제목이 아니다(<c>#태그</c>) — CommonMark 의 규칙이다.
///   주의: <b>밑줄식(Setext)도 센다</b>(사용자 지시 2026-09-09). 오래 「이 편집기가 저장할 때
///   쓰지 않는 표기라 세지 않는다」로 두었는데, <b>읽는 문서는 우리가 저장한 것만이 아니다</b> —
///   그리고 미리보기(CommonMark)는 그것을 제목으로 그린다. 세지 않으면 두 화면이 서로 다른
///   것을 말한다: 미리보기에서는 큰 제목인데 소스의 목차에는 없고, 화면을 오갈 때 자리를
///   잇는 짝짓기도 그 제목에서 실패한다(실측 2026-09-09: 구분선 <c>---</c> 바로 윗줄에 링크를
///   넣었더니 그 줄이 <c>h2</c> 가 됐는데 소스는 아무 표시도 하지 않았다).
///   <para>주의: <c>===</c> 는 1단계, <c>---</c> 는 2단계다. 밑줄 바로 위가 <b>비어 있지 않은
///   보통 글</b>일 때만이고, ATX 제목·울타리·목록 위에서는 밑줄이 아니다.</para>
/// </remarks>
function MdScanHeadings(const AText: string): TMdHeadings;

/// <summary>접을 수 있는 구간을 훑는다 — 제목 구역·울타리 코드 블록·표·앞맺음.</summary>
/// <param name="AText">문서 원문(마크다운).</param>
/// <returns>시작 줄 오름차순의 구간 목록. 접을 것이 없으면 빈 배열.</returns>
/// <remarks>
///   주의: <b>편집기의 접기 규칙으로는 마크다운을 접을 수 없다.</b> 그쪽(<c>CodeFolding.TextFolding</c>)은
///   들여쓰기로 구역을 세고 빈 줄에서 구역을 닫는데, 마크다운은 <b>들여쓰기가 뜻을 갖지 않고</b>
///   빈 줄이 문단 사이마다 있다 — 그대로 켜면 문단마다 접기 표시가 붙고 제목 구역은 잡히지 않는다.
///   토큰 짝(<c>FoldRegion</c>)도 <c>#</c> 의 <b>계층</b>을 적을 자리가 없다. 그래서 구간을
///   여기서 세어 <c>AddD2DFoldRange</c> 로 넘긴다.
///   <para>주의: <b>제목 구역</b>은 그 제목부터 <b>같은 수준 이하</b>의 다음 제목 직전까지다. 끝의 빈 줄은
///   뺀다 — 접었을 때 빈 줄만 남으면 구역 사이가 벌어져 보인다.</para>
///   <para>주의: 한 줄짜리는 내지 않는다(<c>ToLine &gt; FromLine</c>). 접어도 숨을 것이 없는데 표시만
///   생기면 거터가 지저분해진다.</para>
/// </remarks>
function MdScanFoldRanges(const AText: string): TMdFoldRanges;

/// <summary>밑줄식(Setext) 제목이 차지한 줄을 <b>줄 번호마다</b> 표시한다.</summary>
/// <param name="AText">문서 원문(마크다운).</param>
/// <returns>줄 수만큼의 배열. 제목 줄과 그 밑줄 줄에 <b>수준</b>(1 또는 2)이, 나머지는 0.</returns>
/// <remarks>
///   주의: <b>강조 정의로는 못 한다</b> — 그쪽은 줄 하나를 정규식으로 볼 뿐이라 <b>다음 줄</b>을
///   못 본다. 그래서 소스 화면은 오래 밑줄식 제목을 본문 색으로 그렸고, 미리보기는 큰 제목으로
///   그려 두 화면이 서로 다른 것을 말했다(사용자 신고 2026-09-09).
///   주의: 밑줄 줄에도 같은 값을 넣는다 — 두 줄이 <b>한 제목</b>이므로 색이 갈리면 오히려 이상하다.
/// </remarks>
function MdScanSetextLines(const AText: string): TArray<Byte>;

/// <summary>[SC] 문서 머리의 YAML 앞머리(<c>---</c> … <c>---</c> 또는 <c>...</c>)가 차지한 줄 수.</summary>
/// <param name="AText">문서 원문(마크다운).</param>
/// <returns>앞머리가 없으면 0. 있으면 닫는 줄까지 센 줄 수 — 곧 본문 첫 줄의 0-based 번호.</returns>
/// <remarks>주의: 닫는 줄이 없으면 앞머리가 아니다(0). 그때 첫 줄의 <c>---</c> 는 구분선이다.</remarks>
function MdFrontMatterEnd(const AText: string): Integer;

/// <summary>밑줄식(Setext) 제목의 <b>밑줄 줄</b>인가 — <c>===</c> 또는 <c>---</c>.</summary>
/// <param name="ALine">검사할 줄.</param>
/// <param name="ALevel">맞으면 1(<c>=</c>) 또는 2(<c>-</c>).</param>
/// <remarks>주의: <b>글자 하나만으로는 알 수 없다</b> — <c>---</c> 는 윗줄이 보통 글일 때만
///   밑줄이고, 그렇지 않으면 구분선이다. 윗줄 판정은 부르는 쪽의 몫이다.</remarks>
function MdIsSetextUnderline(const ALine: string; out ALevel: Integer): Boolean;

/// <summary>그 줄이 울타리(<c>```</c> 또는 <c>~~~</c>)인가.</summary>
/// <param name="ALine">검사할 줄.</param>
/// <remarks>주의: 앞 공백 세 칸까지는 허용된다(CommonMark). 여는 것인지 닫는 것인지는 <b>줄만
///   보아서는 알 수 없다</b> — 위에서부터 세어야 한다(<see cref="MdScanFenceLines"/>).</remarks>
function MdIsFenceLine(const ALine: string): Boolean;

/// <summary>울타리 코드 블록이 차지한 줄을 <b>줄 번호마다</b> 표시한다.</summary>
/// <param name="AText">문서 원문(마크다운).</param>
/// <returns>줄 수만큼의 배열. 그 줄이 코드 블록 안(여는·닫는 울타리 줄 포함)이면 True.</returns>
/// <remarks>
///   주의: <b>줄 단위로 답하는 까닭</b>은 소스 편집기가 그렇게 묻기 때문이다
///   (<c>OnCustomLineColors</c> 는 줄 번호 하나를 주고 색을 되받는다). 구간 목록으로 주면
///   부르는 쪽이 매 줄 이분 탐색을 해야 한다 — 그 판정은 <b>보이는 줄마다 매 프레임</b> 돈다.
///   주의: 닫히지 않은 울타리는 <b>문서 끝까지</b> 코드로 친다 — 편집 중에는 늘 그 상태가 된다
///   (열자마자 닫는 사람은 없다). CommonMark 도 같은 규칙이다.
/// </remarks>
function MdScanFenceLines(const AText: string): TArray<Boolean>;

/// <summary>[SC] 울타리 코드 블록이 차지한 줄마다 <b>여는 줄·내용·닫는 줄</b>을 표시한다.</summary>
/// <param name="AText">문서 원문(마크다운).</param>
/// <returns>줄 수만큼의 배열. <see cref="MdScanFenceLines"/> 가 True 인 줄은 <c>mfrNone</c> 이 아니다.</returns>
/// <remarks>주의: 실시간 미리보기가 울타리 줄을 감추고 블록에 테두리를 두르려면 여는 줄과 닫는 줄을 갈라야
///   한다 — 줄 모양만으로는 알 수 없다(<see cref="MdIsFenceLine"/>). 닫히지 않은 블록은 닫는 줄이 없다.</remarks>
function MdScanFenceRoles(const AText: string): TArray<TMdFenceRole>;

/// <summary>원문을 훑어 문서 정보를 낸다.</summary>
/// <param name="AText">문서 원문(마크다운).</param>
function MdScanStats(const AText: string): TMdDocStats;

/// <summary>읽는 데 걸릴 만한 시간(분). <b>0 이면 1분 미만</b>.</summary>
/// <param name="AStats">앞서 잰 값.</param>
/// <remarks>주의: 한글은 분당 500자쯤으로 잡는다 — 낱말로 세면 띄어쓰기가 적은 글이 실제보다
///   짧게 나온다. 어림값이라 창에도 「약」을 붙여 적는다.</remarks>
function MdReadingMinutes(const AStats: TMdDocStats): Integer;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.StrUtils;
{$ENDREGION}

const
  /// <summary>읽기 속도(분당 글자). 공백을 뺀 글자 기준.</summary>
  READ_CHARS_PER_MIN = 500;

type
  { 울타리 줄 하나를 상태에 먹인 결과. }
  TMdFenceStep = (
    /// <summary>울타리 줄이 아니다.</summary>
    mfsNone,
    /// <summary>울타리를 열었다.</summary>
    mfsOpen,
    /// <summary>울타리를 닫았다.</summary>
    mfsClose,
    /// <summary>울타리처럼 생겼으나 지금 것을 닫지 못한다 — <b>내용</b>이다.</summary>
    mfsInside
  );

  { 열려 있는 울타리. <c>Len = 0</c> 이면 울타리 밖이다. }
  TMdFenceState = record
    Marker: Char;
    Len: Integer;
  end;

{ 줄이 울타리(``` 또는 ~~~)인가 — 맞으면 글자·길이와 <b>정보 문자열이 붙었는지</b>를 낸다.
  주의: 앞 공백 세 칸까지는 허용된다(CommonMark). 네 칸이면 코드 들여쓰기다.
  주의: 백틱 울타리의 정보 문자열에는 백틱이 올 수 없다 — 그 규칙이 없으면 한 줄짜리 코드 조각
    (`` `a` `` 같은 줄)이 울타리로 오인된다. }
function ParseFence(const ALine: string; out AMarker: Char; out ALen: Integer;
  out AHasInfo: Boolean): Boolean;
begin
  Result := False;
  AMarker := #0;
  ALen := 0;
  AHasInfo := False;

  var LIndent := 0;

  while (LIndent < Length(ALine)) and (ALine[LIndent + 1] = ' ') do
  begin
    Inc(LIndent);
  end;

  if LIndent >= 4 then
  begin
    Exit;
  end;

  var LAt := LIndent + 1;

  if (LAt > Length(ALine)) or not CharInSet(ALine[LAt], ['`', '~']) then
  begin
    Exit;
  end;

  var LMarker := ALine[LAt];
  var LLen := 0;

  while (LAt + LLen <= Length(ALine)) and (ALine[LAt + LLen] = LMarker) do
  begin
    Inc(LLen);
  end;

  if LLen < 3 then
  begin
    Exit;
  end;

  { 주의: 정보 문자열을 <b>잘라 내지 않고</b> 글자로 훑는다 — 이 함수는 줄마다 불리는 자리
    (울타리 거슬러 찾기)가 있어 <c>Copy(…).Trim</c> 두 벌의 할당이 쌓였다(2026-09-23 LumiMD
    코드 검토). 답은 같다: <c>Trim</c> 은 공백 이하 글자만 걷고, 백틱은 그보다 크다. }
  var LHasInfo := False;

  for var I := LAt + LLen to Length(ALine) do
  begin
    if (LMarker = '`') and (ALine[I] = '`') then
    begin
      Exit;
    end;

    if ALine[I] > ' ' then
    begin
      LHasInfo := True;
    end;
  end;

  AMarker := LMarker;
  ALen := LLen;
  AHasInfo := LHasInfo;
  Result := True;
end;

{ 울타리 줄 하나를 상태에 먹인다.

  주의: <b>켰다 껐다로는 안 된다.</b> 오래 <c>LInFence := not LInFence</c> 였는데, 그러면
  <b>다른 글자·다른 길이의 울타리</b>가 남의 블록을 닫아 버린다. CommonMark 은 닫는 울타리가
  ①<b>같은 글자</b>이고 ②<b>여는 것보다 짧지 않고</b> ③<b>정보 문자열이 없어야</b> 한다고
  못박는다. 셋 중 하나라도 아니면 그 줄은 <b>내용</b>이다.

  주의: <b>증상이 고약했다</b>(실측 2026-09-13, <c>FenceCheck.dpr</c> 3/4 실패): 그 지점부터
  문서 끝까지 소스가 코드 색으로 칠해지고, 목차에서 제목이 통째로 사라지고, 접기 구간이
  무너진다. 그런데 <b>마크다운 문법을 설명하는 문서</b>가 정확히 이 모양이다 — 바깥은
  <c>~~~</c>, 안쪽은 <c>```</c>. 드문 문서가 아니다. }
function StepFence(const ALine: string; var AState: TMdFenceState): TMdFenceStep;
begin
  var LMarker: Char;
  var LLen: Integer;
  var LHasInfo: Boolean;

  if not ParseFence(ALine, LMarker, LLen, LHasInfo) then
  begin
    Exit(mfsNone);
  end;

  if AState.Len = 0 then
  begin
    AState.Marker := LMarker;
    AState.Len := LLen;

    Exit(mfsOpen);
  end;

  if (LMarker = AState.Marker) and (LLen >= AState.Len) and not LHasInfo then
  begin
    AState.Len := 0;

    Exit(mfsClose);
  end;

  Result := mfsInside;
end;

function MdIsFenceLine(const ALine: string): Boolean;
begin
  { 주의: <b>줄 모양만</b> 본다 — 여는 것인지 닫는 것인지는 위에서부터 세어야 알 수 있다
    (선언부 설명). 상태를 아는 자리에서는 <see cref="StepFence"/> 를 쓴다. }
  var LMarker: Char;
  var LLen: Integer;
  var LHasInfo: Boolean;

  Result := ParseFence(ALine, LMarker, LLen, LHasInfo);
end;

{ 앞맺음(front matter)이 끝난 <b>다음 줄</b>. 없으면 0.

  주의: <b>훑기를 여기서부터 시작해야 한다.</b> 앞맺음을 닫는 <c>---</c> 는 그 윗줄을
  <b>밑줄식 제목</b>으로 만든다 — 그래서 <c>note: …</c> 같은 YAML 한 줄이 목차에 <c>h2</c>
  로 올라앉는다(실측 2026-09-13, 골든 대조: 견본 문서 셋에서 「draft: false」·「note: 이
  앞머리는 본문에 나오면 안 된다」가 제목으로 잡혔다 — <b>그러면 안 된다고 적어 둔 바로
  그 줄</b>이다).
  주의: 문서 <b>맨 앞</b>의 것만 앞맺음이다. 가운데의 <c>---</c> 는 구분선이거나 밑줄이다. }
{ 인용 표시(<c>&gt;</c>)를 걷어 낸 줄.

  주의: <b>인용 안의 제목도 제목이다.</b> markdown-it 도 깃허브도 <c>&gt; ## 제목</c> 을
  <c>h2</c> 로 그린다 — 그런데 우리 훑개는 <c>&gt;</c> 로 시작하는 줄을 통째로 흘려보내
  <b>목차에서만 그 제목이 없었다</b>(실측 2026-09-13, 골든 대조: 「알림 상자와 인용」 문서에서
  우리 8개·페이지 9개). 화면과 목차가 다른 것을 말하는 자리는 남겨 두지 않는다.
  주의: <c>&gt;</c> 는 겹칠 수 있고(<c>&gt;&gt; 겹인용</c>) 각각 뒤에 공백 하나를 데리고 다닌다. }
function StripQuote(const ALine: string): string;
begin
  Result := ALine;

  while True do
  begin
    var LTrim := Result.TrimLeft;

    if not LTrim.StartsWith('>') then
    begin
      Exit;
    end;

    { 들여쓰기가 네 칸 이상이면 코드다 — 인용이 아니다. }
    if Result.Length - LTrim.Length >= 4 then
    begin
      Exit;
    end;

    Result := Copy(LTrim, 2, MaxInt);

    if Result.StartsWith(' ') then
    begin
      Result := Copy(Result, 2, MaxInt);
    end;
  end;
end;

function FrontMatterEnd(const ALines: TArray<string>): Integer;
begin
  Result := 0;

  if (Length(ALines) = 0) or (ALines[0].TrimRight <> '---') then
  begin
    Exit;
  end;

  for var I := 1 to High(ALines) do
  begin
    var LEnd := ALines[I].TrimRight;

    if (LEnd = '---') or (LEnd = '...') then
    begin
      Exit(I + 1);
    end;
  end;
end;

{ 표의 구분선인가 — <c>| --- | :--: |</c> 처럼 파이프·하이픈·콜론·공백만 있는 줄. }
function IsTableRule(const ALine: string): Boolean;
begin
  var LTrim := ALine.Trim;

  Result := False;

  if (LTrim = '') or (Pos('-', LTrim) = 0) then
  begin
    Exit;
  end;

  for var I := 1 to Length(LTrim) do
  begin
    if not CharInSet(LTrim[I], ['|', '-', ':', ' ']) then
    begin
      Exit;
    end;
  end;

  Result := True;
end;

{ 목록 항목의 시작인가 — <c>- </c>·<c>* </c>·<c>+ </c>·<c>1. </c>. }
function IsListItem(const ALine: string): Boolean;
begin
  var LTrim := ALine.TrimLeft;

  Result := False;

  if Length(LTrim) < 2 then
  begin
    Exit;
  end;

  if CharInSet(LTrim[1], ['-', '*', '+']) and (LTrim[2] = ' ') then
  begin
    Exit(True);
  end;

  { 번호 목록 — 숫자 뒤에 '.' 또는 ')' 그리고 공백. }
  var I := 1;

  while (I <= Length(LTrim)) and CharInSet(LTrim[I], ['0'..'9']) do
  begin
    Inc(I);
  end;

  if (I = 1) or (I + 1 > Length(LTrim)) then
  begin
    Exit;
  end;

  Result := CharInSet(LTrim[I], ['.', ')']) and (LTrim[I + 1] = ' ');
end;

{ 제목이면 단계와 글자를 돌려준다. 아니면 False. }
function ParseHeading(const ALine: string; out ALevel: Integer; out ATitle: string): Boolean;
begin
  Result := False;
  ALevel := 0;
  ATitle := '';

  var LTrim := ALine.TrimLeft;

  { 주의: 앞 공백이 네 칸 이상이면 코드 들여쓰기다 — 제목이 아니다. }
  if Length(ALine) - Length(LTrim) >= 4 then
  begin
    Exit;
  end;

  var LHash := 0;

  while (LHash < Length(LTrim)) and (LTrim[LHash + 1] = '#') do
  begin
    Inc(LHash);
  end;

  if (LHash < 1) or (LHash > 6) then
  begin
    Exit;
  end;

  { 주의: <c>#</c> 뒤에는 공백이 있어야 제목이다 — 없으면 <c>#해시태그</c> 같은 글이다.
    주의: 단, 줄이 <c>#</c> 만으로 끝나면 「빈 제목」으로 친다(CommonMark). }
  if Length(LTrim) > LHash then
  begin
    if LTrim[LHash + 1] <> ' ' then
    begin
      Exit;
    end;
  end;

  ALevel := LHash;

  { 뒤쪽 닫는 <c>#</c> 도 걷어낸다 — <c>## 제목 ##</c> 은 「제목」이다. }
  ATitle := LTrim.Substring(LHash).Trim.TrimRight(['#']).Trim;

  Result := True;
end;

function MdIsSetextUnderline(const ALine: string; out ALevel: Integer): Boolean;
begin
  Result := False;
  ALevel := 0;

  var LTrim := ALine.TrimLeft;

  { 주의: 네 칸 이상 들여쓰면 코드다 — 제목의 밑줄이 아니다(ATX 와 같은 규칙). }
  if Length(ALine) - Length(LTrim) >= 4 then
  begin
    Exit;
  end;

  LTrim := LTrim.TrimRight;

  if LTrim = '' then
  begin
    Exit;
  end;

  var LCh := LTrim[1];

  if (LCh <> '=') and (LCh <> '-') then
  begin
    Exit;
  end;

  { 같은 글자만 이어져야 한다 — <c>-=-</c> 나 <c>--- 글</c> 은 밑줄이 아니다. }
  for var I := 2 to Length(LTrim) do
  begin
    if LTrim[I] <> LCh then
    begin
      Exit;
    end;
  end;

  if LCh = '=' then
  begin
    ALevel := 1;
  end
  else
  begin
    ALevel := 2;
  end;

  Result := True;
end;

{ 밑줄이 걸릴 수 있는 「보통 글」인가. 비어 있거나 다른 블록의 표식이 붙었으면 아니다.
  주의: <b>이 목록이 곧 정확도의 한계</b>다 — CommonMark 의 판정은 문단이 열려 있는지를 보는데,
  그러려면 파서를 통째로 들여야 한다. 여기서 걸러야 하는 것은 <b>흔한 오답</b>뿐이다:
  구분선 아래에 또 구분선이 오는 문서(<c>---</c> 가 잇달아 나오면 둘 다 구분선이다),
  목록·인용·울타리 바로 아래의 줄. }
function CanTakeSetextUnderline(const ALine: string): Boolean;
begin
  var LTrim := ALine.Trim;

  if LTrim = '' then
  begin
    Exit(False);
  end;

  { 네 칸 들여쓰기는 코드다. }
  if Length(ALine) - Length(ALine.TrimLeft) >= 4 then
  begin
    Exit(False);
  end;

  var LLevel: Integer;
  var LTitle: string;

  if ParseHeading(ALine, LLevel, LTitle) then
  begin
    Exit(False);
  end;

  if MdIsSetextUnderline(ALine, LLevel) then
  begin
    Exit(False);
  end;

  if MdIsFenceLine(ALine) or IsListItem(ALine) or LTrim.StartsWith('>') then
  begin
    Exit(False);
  end;

  Result := True;
end;

{ 원문을 줄로 쪼갠다 — CRLF · CR · LF 를 모두 줄바꿈으로 본다.
  주의: <c>AText.Replace(#13#10, #10).Replace(#13, #10).Split([#10])</c> 과 <b>답이 같다</b> — 빈 글은
    줄 0개, 끝의 줄바꿈은 빈 끝줄 하나(2026-09-23, 길이 0~8 의 a/CR/LF 조합 9,841가지를 대조).
    다른 것은 값이다: 옛 길은 문서 사본을 두 벌 만든 뒤 쪼갰다 — 이 함수들은 유휴·타자 멈춤마다
    불린다(LumiMD 코드 검토). 한 번 세고 한 번 자른다. }
function SplitLines(const AText: string): TArray<string>;
begin
  if AText = '' then
  begin
    Exit(nil);
  end;

  var LCount := 1;

  for var I := 1 to Length(AText) do
  begin
    { CRLF 는 한 번만 센다 — LF 앞이 CR 이면 그 CR 에서 이미 셌다. }
    if (AText[I] = #13) or ((AText[I] = #10) and ((I = 1) or (AText[I - 1] <> #13))) then
    begin
      Inc(LCount);
    end;
  end;

  SetLength(Result, LCount);

  var LN := 0;
  var LStart := 1;
  var I := 1;

  while I <= Length(AText) do
  begin
    if (AText[I] = #13) or (AText[I] = #10) then
    begin
      Result[LN] := Copy(AText, LStart, I - LStart);
      Inc(LN);

      if (AText[I] = #13) and (I < Length(AText)) and (AText[I + 1] = #10) then
      begin
        Inc(I);
      end;

      LStart := I + 1;
    end;

    Inc(I);
  end;

  Result[LN] := Copy(AText, LStart, MaxInt);
end;

function MdScanFenceLines(const AText: string): TArray<Boolean>;
begin
  var LLines := SplitLines(AText);

  SetLength(Result, Length(LLines));

  var LFence := Default(TMdFenceState);

  for var I := 0 to High(LLines) do
  begin
    case StepFence(LLines[I], LFence) of
      { 주의: 울타리 줄 <b>자신도</b> 코드 블록이다 — 여는 줄만 밖으로 두면 배경이 한 줄 늦게
        시작해 블록이 위로 삐져 나온 것처럼 보인다. }
      mfsOpen, mfsClose, mfsInside: Result[I] := True;
    else
      Result[I] := LFence.Len > 0;
    end;
  end;
end;

// [SC] 실시간 미리보기 — MdScanFenceLines 와 같은 걸음에 갈래만 더 남긴다.
function MdScanFenceRoles(const AText: string): TArray<TMdFenceRole>;
begin
  var LLines := SplitLines(AText);

  SetLength(Result, Length(LLines));

  var LFence := Default(TMdFenceState);

  for var I := 0 to High(LLines) do
  begin
    case StepFence(LLines[I], LFence) of
      mfsOpen:
        Result[I] := mfrOpen;
      mfsClose:
        Result[I] := mfrClose;
      mfsInside:
        Result[I] := mfrInside;
    else
      if LFence.Len > 0 then
      begin
        Result[I] := mfrInside;
      end
      else
      begin
        Result[I] := mfrNone;
      end;
    end;
  end;
end;

function MdFrontMatterEnd(const AText: string): Integer;
begin
  Result := FrontMatterEnd(SplitLines(AText));
end;

{ 표의 <b>본문</b> 줄인가 — 칸 구분자가 있으면 그 표에 속한 줄로 본다. }
function IsTableBodyLine(const ALine: string): Boolean;
begin
  Result := ALine.Trim.Contains('|');
end;

{ 구간 하나를 담는다 — 한 줄짜리는 버린다(접어도 숨을 것이 없는데 표시만 생긴다). }
procedure AddFoldRange(var AList: TMdFoldRanges; var ACount: Integer;
  AFrom, ATo, ALevel, AMaxLine: Integer);
begin
  if (AFrom < 0) or (ATo <= AFrom) or (ATo > AMaxLine) then
  begin
    Exit;
  end;

  AList[ACount].FromLine := AFrom;
  AList[ACount].ToLine := ATo;
  AList[ACount].Level := ALevel;
  Inc(ACount);
end;

{ AFrom 다음부터 ABefore 직전까지에서 <b>글자가 있는 마지막 줄</b>. 끝의 빈 줄을 접어 넣지
  않는다 — 접었을 때 빈 줄만 남으면 구역 사이가 벌어져 보인다. }
function LastContentLine(const ALines: TArray<string>; AFrom, ABefore: Integer): Integer;
begin
  Result := ABefore - 1;

  while (Result > AFrom) and (ALines[Result].Trim = '') do
  begin
    Dec(Result);
  end;
end;

function MdScanFoldRanges(const AText: string): TMdFoldRanges;
var
  LOpenLine: TArray<Integer>;    { 아직 닫히지 않은 제목 구역의 시작 줄 }
  LOpenLevel: TArray<Integer>;   { 그 구역의 수준 }
  LResult: TMdFoldRanges;
  LCount: Integer;
begin
  var LLines := SplitLines(AText);

  if Length(LLines) < 2 then
  begin
    Exit(nil);
  end;

  var LMax := High(LLines);
  var LSetext := MdScanSetextLines(AText);

  LResult := nil;
  LCount := 0;
  SetLength(LResult, Length(LLines) + 1);

  { ── 앞맺음(front matter) — 문서 <b>맨 앞</b>의 --- … --- 만 해당한다 ── }
  var LScanFrom := 0;

  if LLines[0].TrimRight = '---' then
  begin
    for var I := 1 to LMax do
    begin
      var LEnd := LLines[I].TrimRight;

      if (LEnd = '---') or (LEnd = '...') then
      begin
        AddFoldRange(LResult, LCount, 0, I, MD_FOLD_LEVEL_BLOCK, LMax);
        LScanFrom := I + 1;

        Break;
      end;
    end;
  end;

  LOpenLine := nil;
  LOpenLevel := nil;

  var LFence := Default(TMdFenceState);
  var LFenceStart := -1;
  var LTableRule := -1;
  var LI := LScanFrom;

  while LI <= LMax do
  begin
    { ── 울타리 코드 블록 ── }
    var LStep := StepFence(LLines[LI], LFence);

    if LStep <> mfsNone then
    begin
      if LStep = mfsOpen then
      begin
        LFenceStart := LI;
        LTableRule := -1;
      end
      else
      if LStep = mfsClose then
      begin
        AddFoldRange(LResult, LCount, LFenceStart, LI, MD_FOLD_LEVEL_BLOCK, LMax);
        LFenceStart := -1;
        LTableRule := -1;
      end;

      { 주의: <c>mfsInside</c> 면 구간을 건드리지 않는다 — 그 줄은 지금 블록의 <b>내용</b>이다. }
      Inc(LI);

      Continue;
    end;

    { 울타리 안은 제목도 표도 아니다. }
    if LFenceStart >= 0 then
    begin
      Inc(LI);

      Continue;
    end;

    { ── 표 — 구분선이 시작점이다. 접으면 머릿글과 구분선은 남고 본문 행만 숨는다 ── }
    if IsTableRule(LLines[LI]) then
    begin
      LTableRule := LI;
      Inc(LI);

      Continue;
    end;

    if LTableRule >= 0 then
    begin
      if IsTableBodyLine(LLines[LI]) then
      begin
        Inc(LI);

        Continue;
      end;

      AddFoldRange(LResult, LCount, LTableRule, LI - 1, MD_FOLD_LEVEL_BLOCK, LMax);
      LTableRule := -1;
    end;

    { ── 제목 ── }
    var LLevel := 0;
    var LTitle: string;

    if not ParseHeading(LLines[LI], LLevel, LTitle) then
    begin
      LLevel := 0;

      { 주의: 밑줄식은 <b>두 줄</b>이 다 표시돼 있다 — 그중 <b>글이 있는 줄</b>이 제목이다.
        줄 자신이 밑줄인지로 가른다(앞뒤 값을 견주면 같은 수준의 제목이 잇달을 때 틀린다). }
      var LUnderline: Integer;

      if (LI <= High(LSetext)) and (LSetext[LI] > 0) and
        not MdIsSetextUnderline(LLines[LI], LUnderline) then
      begin
        LLevel := LSetext[LI];
      end;
    end;

    if LLevel > 0 then
    begin
      { 같은 수준 이하의 제목이 나오면 그 아래 구역들은 여기서 끝난다. }
      while (Length(LOpenLevel) > 0) and (LOpenLevel[High(LOpenLevel)] >= LLevel) do
      begin
        AddFoldRange(LResult, LCount, LOpenLine[High(LOpenLine)],
          LastContentLine(LLines, LOpenLine[High(LOpenLine)], LI),
          LOpenLevel[High(LOpenLevel)], LMax);

        SetLength(LOpenLine, Length(LOpenLine) - 1);
        SetLength(LOpenLevel, Length(LOpenLevel) - 1);
      end;

      LOpenLine := LOpenLine + [LI];
      LOpenLevel := LOpenLevel + [LLevel];
    end;

    Inc(LI);
  end;

  { ── 문서 끝에서 남은 것들을 닫는다 ── }
  if LTableRule >= 0 then
  begin
    AddFoldRange(LResult, LCount, LTableRule, LMax, MD_FOLD_LEVEL_BLOCK, LMax);
  end;

  { 주의: 닫히지 않은 울타리는 <b>문서 끝까지</b> 코드로 친다 — 글을 쓰는 동안에는 늘 그 상태다
    (MdScanFenceLines 와 같은 규칙). }
  if LFenceStart >= 0 then
  begin
    AddFoldRange(LResult, LCount, LFenceStart, LMax, MD_FOLD_LEVEL_BLOCK, LMax);
  end;

  while Length(LOpenLevel) > 0 do
  begin
    AddFoldRange(LResult, LCount, LOpenLine[High(LOpenLine)],
      LastContentLine(LLines, LOpenLine[High(LOpenLine)], Length(LLines)),
      LOpenLevel[High(LOpenLevel)], LMax);

    SetLength(LOpenLine, Length(LOpenLine) - 1);
    SetLength(LOpenLevel, Length(LOpenLevel) - 1);
  end;

  SetLength(LResult, LCount);

  Result := LResult;
end;

function MdScanSetextLines(const AText: string): TArray<Byte>;
begin
  var LLines := SplitLines(AText);

  SetLength(Result, Length(LLines));

  var LFence := Default(TMdFenceState);

  { 주의: 앞맺음을 건너뛴다 — 그러지 않으면 닫는 <c>---</c> 가 그 윗줄을 밑줄식 제목으로 칠한다. }
  for var I := FrontMatterEnd(LLines) to High(LLines) do
  begin
    if StepFence(LLines[I], LFence) <> mfsNone then
    begin
      Continue;
    end;

    if (LFence.Len > 0) or (I >= High(LLines)) then
    begin
      Continue;
    end;

    var LLevel: Integer;

    if CanTakeSetextUnderline(LLines[I]) and MdIsSetextUnderline(LLines[I + 1], LLevel) then
    begin
      Result[I] := LLevel;
      Result[I + 1] := LLevel;
    end;
  end;
end;

function MdScanHeadings(const AText: string): TMdHeadings;
begin
  var LLines := SplitLines(AText);
  var LResult: TMdHeadings := nil;
  var LCount := 0;

  SetLength(LResult, Length(LLines));

  var LFence := Default(TMdFenceState);

  for var I := FrontMatterEnd(LLines) to High(LLines) do
  begin
    if StepFence(LLines[I], LFence) <> mfsNone then
    begin
      Continue;
    end;

    { 주의: <b>울타리 안은 건너뛴다</b> — 코드에 든 <c># 주석</c> 이 목차에 오르면, 그 줄로
      뛰어도 제목이 없어 사용자는 목차가 고장 났다고 읽는다. }
    if LFence.Len > 0 then
    begin
      Continue;
    end;

    var LLevel: Integer;
    var LTitle: string;

    { 주의: 인용 표시를 걷고 본다 — <c>&gt; ## 제목</c> 도 화면에서는 제목이다(StripQuote 설명). }
    if ParseHeading(StripQuote(LLines[I]), LLevel, LTitle) then
    begin
      LResult[LCount].Level := LLevel;
      LResult[LCount].Title := LTitle;
      LResult[LCount].Line := I;
      Inc(LCount);

      Continue;
    end;

    { 주의: 밑줄식 — 제목은 <b>이 줄</b>이고 밑줄은 다음 줄이다. 그래서 <b>앞을 보는</b> 것이
      아니라 <b>뒤를 본다</b>: 목차가 가리켜야 하는 자리는 글이 있는 줄이지 밑줄이 아니다. }
    if (I < High(LLines)) and CanTakeSetextUnderline(LLines[I]) and
      MdIsSetextUnderline(LLines[I + 1], LLevel) then
    begin
      LResult[LCount].Level := LLevel;
      LResult[LCount].Title := LLines[I].Trim;
      LResult[LCount].Line := I;
      Inc(LCount);
    end;
  end;

  SetLength(LResult, LCount);

  Result := LResult;
end;

function MdScanStats(const AText: string): TMdDocStats;
begin
  Result := Default(TMdDocStats);

  var LLines := SplitLines(AText);
  Result.Lines := Length(LLines);

  var LFence := Default(TMdFenceState);
  var LInParagraph := False;

  { 주의: <b>앞맺음은 본문이 아니다</b> — 이 레코드의 기준이 「본문」이므로 낱말·글자·제목 어디에도
    들지 않는다(<c>Lines</c> 만은 파일의 전체 줄 수 그대로다). }
  for var I := FrontMatterEnd(LLines) to High(LLines) do
  begin
    var LLine := LLines[I];

    var LStep := StepFence(LLine, LFence);

    if LStep <> mfsNone then
    begin
      if LStep = mfsOpen then
      begin
        Inc(Result.CodeBlocks);
      end;

      { 주의: <c>mfsInside</c> — 남의 블록을 닫지 못하는 울타리 줄은 <b>코드 한 줄</b>이다. }
      if LStep = mfsInside then
      begin
        Inc(Result.CodeLines);
      end;

      LInParagraph := False;

      Continue;
    end;

    if LFence.Len > 0 then
    begin
      Inc(Result.CodeLines);

      Continue;
    end;

    var LTrim := LLine.Trim;

    if LTrim = '' then
    begin
      LInParagraph := False;

      Continue;
    end;

    if not LInParagraph then
    begin
      Inc(Result.Paragraphs);
      LInParagraph := True;
    end;

    var LLevel: Integer;
    var LTitle: string;

    if ParseHeading(LLine, LLevel, LTitle) then
    begin
      Inc(Result.Headings[LLevel]);
      Inc(Result.HeadingCount);
    end;

    if IsTableRule(LLine) then
    begin
      Inc(Result.Tables);
    end;

    if IsListItem(LLine) then
    begin
      Inc(Result.ListItems);
    end;

    if LTrim.StartsWith('>') then
    begin
      Inc(Result.QuoteLines);
    end;

    { 그림과 링크 — <c>![…](</c> 가 그림, 나머지 <c>](</c> 가 링크다.
      주의: 어림수다: 참조식 링크(<c>[글][표]</c>)와 코드 조각 안의 대괄호는 셈에서 갈리지 않는다.
      창에도 그렇게 쓰지 않는다 — 「몇 개쯤 있다」를 알리는 값이다. }
    var LPos := 1;

    while True do
    begin
      LPos := PosEx('](', LLine, LPos);

      if LPos = 0 then
      begin
        Break;
      end;

      var LOpen := LastDelimiter('[', Copy(LLine, 1, LPos));

      if (LOpen > 1) and (LLine[LOpen - 1] = '!') then
      begin
        Inc(Result.Images);
      end
      else
      begin
        Inc(Result.Links);
      end;

      Inc(LPos, 2);
    end;

    { 글자·낱말 — <b>본문만</b>(울타리 안은 위에서 이미 걸렀다). }
    Inc(Result.Chars, Length(LLine));

    var LInWord := False;

    for var C := 1 to Length(LLine) do
    begin
      if LLine[C] <= ' ' then
      begin
        LInWord := False;

        Continue;
      end;

      Inc(Result.CharsNoSpace);

      if not LInWord then
      begin
        Inc(Result.Words);
        LInWord := True;
      end;
    end;
  end;
end;

function MdReadingMinutes(const AStats: TMdDocStats): Integer;
begin
  Result := AStats.CharsNoSpace div READ_CHARS_PER_MIN;
end;

end.
