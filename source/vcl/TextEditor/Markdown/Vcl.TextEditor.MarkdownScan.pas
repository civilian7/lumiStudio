{ Document scanning: the one copy shared by the table of contents and document information.

  Warning: why the two features are in the same unit: both scan the source line by line and have to be
  careful about one thing: fenced code blocks (``` or ~~~). A <c>#</c> inside is not a heading and the
  characters inside are not body. With two scanning codes, some day only one gets fixed.

  Warning: it reads the source, not the screen. Asking the editor (page) would be more accurate, but it is
  asynchronous, giving "you click the menu and the window appears a moment later", and the table of contents must
  follow while typing, with frequent round trips. The host already has the source. }
unit Vcl.TextEditor.MarkdownScan;

interface

{$REGION 'uses'}
uses
  System.Classes;
{$ENDREGION}

const
  /// <summary>Fold level of blocks that are not headings (code block, table, front matter).</summary>
  /// <remarks>Warning: set larger than the maximum heading level (6), so that "fold down to heading 6" folds them too.
  ///   A block is part of the body, not a section boundary, so it is always innermost.</remarks>
  MD_FOLD_LEVEL_BLOCK = 7;

type
  /// <summary>One line of the table of contents: one heading found in the source.</summary>
  TMdHeading = record
    /// <summary>Heading level (1~6).</summary>
    Level: Integer;
    /// <summary>Heading text (<c>#</c> and leading and trailing spaces removed).</summary>
    Title: string;
    /// <summary>Line of this heading in the source (from 0).</summary>
    Line: Integer;
  end;

  TMdHeadings = TArray<TMdHeading>;

  /// <summary>One foldable section.</summary>
  /// <remarks>Warning: line numbers are from 0: the editor's <c>AddD2DFoldRange</c> counts that way.
  ///   <para>Warning: <c>ToLine</c> is inclusive. Folding leaves only <c>FromLine</c> and hides what is
  ///   below.</para></remarks>
  TMdFoldRange = record
    /// <summary>First line of the section (visible even when folded).</summary>
    FromLine: Integer;
    /// <summary>Last line of the section (inclusive).</summary>
    ToLine: Integer;
    /// <summary>The level (1~6) for a heading; other blocks are <see cref="MD_FOLD_LEVEL_BLOCK"/>.</summary>
    Level: Integer;
  end;

  TMdFoldRanges = TArray<TMdFoldRange>;

  /// <summary>[SC] The role of a line within a fenced code block.</summary>
  TMdFenceRole = (
    /// <summary>Outside a code block.</summary>
    mfrNone,
    /// <summary>Opening fence line (may carry an info string).</summary>
    mfrOpen,
    /// <summary>A content line inside the block: lines that look like a fence but cannot close are here too.</summary>
    mfrInside,
    /// <summary>Closing fence line.</summary>
    mfrClose
  );

  /// <summary>The set of numbers shown by the document information window.</summary>
  /// <remarks>Warning: what counts as "body" is all of this record: characters inside code blocks are
  ///   excluded from word and character counts. Code is not reading text, and including it would inflate the
  ///   "reading time" and disagree with a count made by a person.</remarks>
  TMdDocStats = record
    /// <summary>Total line count (including blank lines).</summary>
    Lines: Integer;
    /// <summary>Body character count (including spaces, excluding code blocks).</summary>
    Chars: Integer;
    /// <summary>Body character count (excluding spaces and code blocks).</summary>
    CharsNoSpace: Integer;
    /// <summary>Body word count: split by spaces.</summary>
    Words: Integer;
    /// <summary>Number of body blocks separated by blank lines.</summary>
    Paragraphs: Integer;
    /// <summary>Heading count (per level). Indices 1~6 are used.</summary>
    Headings: array[0..6] of Integer;
    /// <summary>Total heading count.</summary>
    HeadingCount: Integer;
    /// <summary>Number of fenced code blocks.</summary>
    CodeBlocks: Integer;
    /// <summary>Number of lines inside code blocks.</summary>
    CodeLines: Integer;
    /// <summary>Number of tables (counted by the separator <c>|---|</c>).</summary>
    Tables: Integer;
    /// <summary>Number of images (<c>![…](…)</c>).</summary>
    Images: Integer;
    /// <summary>Number of links (<c>[…](…)</c>). Images are not counted.</summary>
    Links: Integer;
    /// <summary>Number of list items (bullets, numbers and checks).</summary>
    ListItems: Integer;
    /// <summary>Number of quote lines.</summary>
    QuoteLines: Integer;
  end;

/// <summary>Extracts headings from the source to build a table of contents.</summary>
/// <param name="AText">Document source (Markdown).</param>
/// <returns>Heading list in the order of appearance. An empty array if none.</returns>
/// <remarks>
///   Warning: without a space after <c>#</c> it is not a heading (<c>"#태그"</c>): the CommonMark rule.
///   Warning: underline (Setext) headings count too. The documents read are not only those we saved, and
///   the preview (CommonMark) draws them as headings. Not counting them would make the two screens say different
///   things: a large heading in the preview but absent from the source table of contents, and the matching that keeps
///   the position when switching screens fails at that heading.
///   <para>Warning: <c>===</c> is level 1, <c>---</c> level 2. Only when the line right above the underline is
///   non-empty ordinary text; above an ATX heading, fence or list it is not an underline.</para>
/// </remarks>
function MdScanHeadings(const AText: string): TMdHeadings;

/// <summary>Scans foldable sections: heading sections, fenced code blocks, tables, front matter.</summary>
/// <param name="AText">Document source (Markdown).</param>
/// <returns>Section list in ascending start line order. An empty array if there is nothing to fold.</returns>
/// <remarks>
///   Warning: Markdown cannot be folded with the editor's folding rules. Those (<c>CodeFolding.TextFolding</c>)
///   count sections by indentation and close them at blank lines, whereas in Markdown indentation has no
///   meaning and there is a blank line between paragraphs: turned on as is, every paragraph gets a fold mark and
///   heading sections are not caught. Token pairs (<c>FoldRegion</c>) have no place to write the hierarchy of
///   <c>#</c> either. So the sections are counted here and passed to <c>AddD2DFoldRange</c>.
///   <para>Warning: a heading section runs from the heading to just before the next heading of the same or
///   a lower level number. Trailing blank lines are left out: if only blank lines remained when folded, the gap
///   between sections would look wide.</para>
///   <para>Warning: one-line sections are not given (<c>ToLine &gt; FromLine</c>). A mark with nothing to hide when
///   folded would only clutter the gutter.</para>
/// </remarks>
function MdScanFoldRanges(const AText: string): TMdFoldRanges;

/// <summary>Marks per line number the lines occupied by underline (Setext) headings.</summary>
/// <param name="AText">Document source (Markdown).</param>
/// <returns>An array as long as the line count. The level (1 or 2) on the heading line and its underline line,
///   0 elsewhere.</returns>
/// <remarks>
///   Warning: highlight definitions cannot do this: they only test one line with a regular expression and
///   cannot see the next line. So the source screen drew underline headings in body color while the preview
///   drew them as large headings, and the two screens said different things.
///   Warning: the underline line gets the same value too: the two lines are one heading, so different colors
///   would be odd.
/// </remarks>
function MdScanSetextLines(const AText: string): TArray<Byte>;

/// <summary>[SC] Number of lines occupied by the YAML front matter at the head of the document (<c>---</c> …
///   <c>---</c> or <c>...</c>).</summary>
/// <param name="AText">Document source (Markdown).</param>
/// <returns>0 if there is no front matter. Otherwise the line count including the closing line, that is, the 0-based
///   number of the first body line.</returns>
/// <remarks>Warning: without a closing line it is not front matter (0). Then the <c>---</c> of the first line is a
///   separator.</remarks>
function MdFrontMatterEnd(const AText: string): Integer;

/// <summary>Whether it is the underline line of an underline (Setext) heading: <c>===</c> or
///   <c>---</c>.</summary>
/// <param name="ALine">Line to test.</param>
/// <param name="ALevel">If so, 1 (<c>=</c>) or 2 (<c>-</c>).</param>
/// <remarks>Warning: it cannot be known from the line alone: <c>---</c> is an underline only when the line above
///   is ordinary text, otherwise a separator. Judging the line above is the caller's job.</remarks>
function MdIsSetextUnderline(const ALine: string; out ALevel: Integer): Boolean;

/// <summary>Whether the line is a fence (<c>```</c> or <c>~~~</c>).</summary>
/// <param name="ALine">Line to test.</param>
/// <remarks>Warning: up to three leading spaces are allowed (CommonMark). Whether it opens or closes cannot be
///   told from the line alone: count from the top (<see cref="MdScanFenceLines"/>).</remarks>
function MdIsFenceLine(const ALine: string): Boolean;

/// <summary>Marks per line number the lines occupied by fenced code blocks.</summary>
/// <param name="AText">Document source (Markdown).</param>
/// <returns>An array as long as the line count. True if the line is inside a code block (including the opening and
///   closing fence lines).</returns>
/// <remarks>
///   Warning: why it answers per line: the source editor asks that way (<c>OnCustomLineColors</c> gives one
///   line number and receives colors). Given as a range list, the caller would have to binary search for every line,
///   and that test runs for every visible line on every frame.
///   Warning: an unclosed fence counts as code to the end of the document: while editing it is always in that
///   state (nobody closes right after opening). CommonMark has the same rule.
/// </remarks>
function MdScanFenceLines(const AText: string): TArray<Boolean>;

/// <summary>[SC] Marks, for each line occupied by a fenced code block, opening line, content or closing
///   line.</summary>
/// <param name="AText">Document source (Markdown).</param>
/// <returns>An array as long as the line count. Lines that <see cref="MdScanFenceLines"/> gives True are not
///   <c>mfrNone</c>.</returns>
/// <remarks>Warning: for the live preview to hide fence lines and border the block, opening and closing lines must be
///   told apart: the line shape alone does not tell (<see cref="MdIsFenceLine"/>). An unclosed block has no closing
///   line.</remarks>
function MdScanFenceRoles(const AText: string): TArray<TMdFenceRole>;

/// <summary>Scans the source and produces the document information.</summary>
/// <param name="AText">Document source (Markdown).</param>
function MdScanStats(const AText: string): TMdDocStats;

/// <summary>Estimated reading time (minutes). 0 means under 1 minute.</summary>
/// <param name="AStats">Values measured earlier.</param>
/// <remarks>Warning: Korean is taken as about 500 characters per minute: counting words would give texts with little
///   spacing a shorter time than they take. It is an estimate, so the window prefixes it with "약" too.</remarks>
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
