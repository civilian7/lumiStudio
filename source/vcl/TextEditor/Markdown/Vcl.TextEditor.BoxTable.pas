{ Aligns the borders of box tables drawn with characters.

  Warning: why they go off (is it the file or the rendering?): it is the file. In a fixed-width font
  Korean takes two cells and Latin letters and digits one, so if whoever padded the columns counted
  characters (code points), each line with Korean is short by as many cells as it has Korean characters and the
  closing border is pushed right. A sound left border with only the right one ragged is the trace: were it a
  font problem, all lines would be off by a constant amount in the same direction instead of each differently.

  Warning: the border characters themselves are ambiguous too: <c>─│┌┘</c> (the U+2500 block) are classified
  by Unicode as "East Asian Ambiguous", one cell in Western fonts and two in CJK fonts. So files arise that line up in
  one viewer and not in another. This unit counts as this editor actually draws: a border is one cell.

  Warning: <u>all</u> vertical lines are aligned, not just the rightmost one. Moving only the end border left
  the other five off in a picture with three boxes side by side (six vertical lines on a line). Lines are now
  cut at the vertical lines, and the column where the k-th one stands is decided together within a group: any
  number of boxes, nested or not, follow the same rule.

  Warning: lines with the same number of vertical lines are grouped. The lines of "three boxes side by side"
  (six) and of a box standing alone below them (two) are not to be aligned with each other: aligning them together
  creates cells that did not exist. The width of the left margin is also part of the group key: different indentation
  means a different picture.

  Warning: the outer border is aligned separately: grouping by vertical line count does not reach it. In
  documents that surround one picture with a border (dashboards and the like), lines with two vertical lines
  (<c>│ … │</c>) and with twelve (<c>│ ┌─┐ ┌─┐ … │</c>) are mixed, and grouped by count the two are forever
  different groups, so their right ends stay different although they share the outer border. So after group
  alignment there is a second step that splits regions and gathers the closing borders.
  Warning: a region is "consecutive lines whose left end stands in the same column". The left vertical line
  does not drift from Korean widths (see above), so it is the sound side and can be used as an anchor. Two
  pictures with different indentation in one lump split into two regions that do not interfere.
  Warning: and it goes one level inward and repeats. Section boxes inside a dashboard (<c>┌[title]──┐</c> and
  the table lines under it) come to the same width only through this repetition: aligning only the outer layer leaves
  the inner boxes ragged.

  Warning: half of the pictures are not boxes: "lane diagrams". Flow charts like
  <c>"[근로자] │ … ├─ 신청 ──▶│"</c>, where the vertical lines are lanes, not box walls, are common in AI documents. Two things went
  wrong there.
  (1) A box that did not exist appears: the last line of a lane read as "the document ends below, so it floats
     in the air" and <c>└────┘</c> was drawn. Now if either above or below is attached to the picture, neither
     is closed (<c>IsHeldByPicture</c>). A neighbor line mixed with text is body, not a lid.
  (2) Sub-branches are dragged to the outer lane: because "vertical line count + left margin" are equal,
     <c>"│  ├─ 인력 확보"</c> (wall 10) and <c>"│    │  ├─ 소개서"</c> (wall 37) became one group and were pushed by 27
     cells. Now, before putting into a group, it checks whether the wall positions are within an explainable
     range (<c>SameWalls</c>): drift comes from counting padding by characters, so the number of full-width
     characters is the most it can be pushed. If everything before is blank and they are 27 cells apart, it is a
     different wall.
  Warning: and walls already standing in one column are not moved. The purpose of aligning is agreement,
  not minimum width: narrowing to the content would narrow only that group and put it out of line with other groups.

  Warning: groups share columns too: "lanes". Deciding each group separately leaves lines that use the same
  vertical line ragged by one cell only because they were split into groups. So after all groups are gathered,
  columns are decided from the largest, and a small group attaches to an earlier column just ahead
  (<c>LANE_SNAP</c>=2 cells) only in the widening direction: a position agreed by many lines is more reliable
  than one agreed by two or three.
  Warning: lanes are shared only within the same picture (when the line ranges overlap). Otherwise another
  box separated by a blank line would be dragged to the column of the picture above and widen for no reason.
  Warning: a lone line attaches to lanes too: with no partner the "already in one column" test is immediately
  true and it keeps its column, being dragged at most two cells from there.

  Warning: the left margin width is not a group key. Adding it split a quadrant chart: lines with text
  outside the box on the left (<c>"    구현    ├───┼───┤ 구현"</c>) have a margin of "blank + characters 12
  cells" instead of "11 blank cells", becoming another group by a difference of just one cell and splitting the border
  into two positions. The check of wall 0 in <c>SameWalls</c> does this job more accurately, tolerance included.

  Warning: a region where even one line with a border is left out is not a "frame". If the body of an inner box
  like <c>"│ ● 더존 … │ ← 급여 분개"</c> has a description on the right and does not end with a border, it drops out of
  the frame lines, and deciding the closing column from the remaining lid lines alone narrows the width to the
  title length, so the body sticks out of the box. Then what group alignment already set up is left as is.

  Warning: only box characters count as borders (the U+2500 block). <c>|</c> and <c>+</c> are left out on
  purpose: if <c>a + b</c> or <c>a || b</c> in code blocks were taken as borders, that line would be ruined.
  Saving them would require guessing "is this line a table", and the cost of guessing wrong is much higher. }
unit Vcl.TextEditor.BoxTable;

interface

{$REGION 'uses'}
uses
  System.Classes;
{$ENDREGION}

/// <summary>The number of cells the text takes on a fixed-width screen.</summary>
/// <param name="AText">Text to measure.</param>
/// <returns>Number of cells. Korean, Han characters, kana and full-width take two cells, others one.</returns>
/// <remarks>
///   Warning: not the character count: counting with <c>Length</c> takes lines with Korean as shorter than they
///   are.
///   Warning: a surrogate pair (emoji, CJK Extension B) counts as one character of two cells.
///   Warning: <c>─│┌┘</c> (the U+2500 block) are one cell: this editor draws them so (see the unit header).
/// </remarks>
function TextDisplayWidth(const AText: string): Integer;

/// <summary>Expands tabs into spaces up to the tab stops.</summary>
/// <param name="AText">Text to expand.</param>
/// <param name="ATabWidth">Tab stop interval (cells). If less than 1, the source is returned as is.</param>
/// <returns>The source as is if there is no tab, otherwise the text with tabs expanded into spaces.</returns>
/// <remarks>
///   Warning: be sure to expand before aligning. One tab character takes several cells on screen but the
///   measuring side counts one, so for a line with tabs the measured width itself is wrong. Aligning in that
///   state puts the border in an odd place.
///   Warning: tab stops are counted in cells (Korean two cells), just as this unit measures widths.
/// </remarks>
function ExpandTabs(const AText: string; ATabWidth: Integer): string;

/// <summary>Aligns the vertical borders of a box table column by column.</summary>
/// <param name="ALines">Lines to align (source as is, including indentation).</param>
/// <param name="AChanged">True if at least one line changed.</param>
/// <returns>The aligned lines. Lines with no partner to align with are returned as is.</returns>
/// <remarks>
///   Warning: lines with the same number of vertical lines and the same left margin width form a group, and
///   within it the column where the k-th border stands is decided together. Boxes side by side or nested follow
///   the same rule.
///   Warning: the reference column comes from the <u>content</u>: not where the border stands now, but the
///   segment's width with trailing padding removed. That is how too wide cells are narrowed too.
///   Warning: horizontal lines (<c>├───┤</c>) grow or shrink the fill character: putting spaces there would break the
///   line.
///   Warning: characters are not cut off: a cell wider than the reference is left, and the following cells are
///   pushed.
///   Warning: then consecutive lines whose left end stands in the same column are seen as one region and the
///   closing borders gathered, repeating one level inward (see the unit header).
/// </remarks>
function AlignBoxTableLines(const ALines: TArray<string>; out AChanged: Boolean): TArray<string>;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Character;
{$ENDREGION}

const
  { <b>열을 가르는</b> 문자 — 세로줄과 모든 모서리·삼거리·사거리.
    주의: <c>|</c>·<c>+</c> 는 일부러 뺐다(유닛 머리말 참조). }
  BORDER_CHARS =
    '│┃║╎╏┆┇┊┋' +                    // 세로줄
    '┌┐└┘├┤┬┴┼' +                    // 가는 모서리·삼거리·사거리
    '┏┓┗┛┣┫┳┻╋' +                    // 굵은 것
    '╔╗╚╝╠╣╦╩╬' +                    // 두 줄
    '╭╮╯╰';                          // 둥근 모서리

  { <b>옆벽</b>만 되는 문자 — 모서리·삼거리가 아닌 순수한 세로줄. }
  PLAIN_VERTICAL_CHARS = '│┃║╎╏┆┇┊┋';

  { <b>둘러싼 구역</b>임을 알리는 모서리 — 첫 줄이 오른쪽 위, 마지막 줄이 오른쪽 아래로
    닫혀 있어야 「이 구역은 테두리 하나로 둘러싸였다」고 볼 수 있다. }
  TOP_RIGHT_CHARS = '┐┓╗╮';
  BOTTOM_RIGHT_CHARS = '┘┛╝╯';

  { 줄의 <b>오른쪽 끝</b>에 설 수 있는 테두리 — 세로줄과 오른쪽 모서리·삼거리.
    주의: <c>┌</c>·<c>└</c> 로 끝나는 줄은 <b>닫히지 않은 상자</b>다. 그것을 바깥 테두리로 보고
      늘리면 열린 상자가 통째로 벌어진다. }
  RIGHT_EDGE_CHARS =
    '│┃║╎╏┆┇┊┋' +                    // 세로줄
    '┐┘┤┓┛┫╗╝╣╮╯';                   // 오른쪽 모서리·삼거리

  { 가로줄을 채우는 문자 — 이 문자로 끝나는 토막은 공백이 아니라 이것으로 늘린다. }
  RULE_CHARS = '─━═╌╍┄┅┈┉';

  { <b>이어짐 자리</b>가 될 수 있는 삼거리·사거리. }
  JUNCTION_CHARS = '┬┴┼┳┻╋╦╩╬';

  { 작은 묶음이 앞선 묶음의 칸으로 <b>끌려가는</b> 최대 거리(칸). }
  LANE_SNAP = 2;

type
  { 가로줄 <b>한가운데</b>에 앉은 삼거리 — 벽이 아니라 아래(위)로 이어지는 자리다. }
  TJunction = record
    Ch: Char;
    Col: Integer;   // 원래 서 있던 화면 칸
  end;

  { 앞선 묶음이 정해 둔 <b>차선</b>.
    주의: <b>줄 범위를 함께 들고 다닌다</b> — 차선은 <b>같은 그림 안에서만</b> 나눠 쓴다.
      범위를 보지 않았더니, 빈 줄로 떨어져 있는 <b>다른 상자</b>가 위 그림의 차선에 끌려가
      까닭 없이 한 칸 넓어졌다(실측 2026-09-11). 줄 범위가 겹치는 것이 「한 그림」의 표다. }
  TLane = record
    Col: Integer;
    First: Integer;
    Last: Integer;
  end;

{ 코드포인트 하나가 두 칸을 차지하는가.
  주의: East Asian Wide(W)·Fullwidth(F) 만 두 칸으로 친다. Ambiguous(A)는 한 칸이다 —
  거기에 <c>─│┌┘</c> 가 들어 있고, 이 편집기는 그것을 한 칸으로 그린다.

  주의: <b>원문자(<c>①</c>)를 두 칸으로 바꿔 봤다가 되돌렸다</b>(2026-09-16). 코딩 글꼴이
  그것을 <b>전각으로 그리므로</b>(D2Coding 실측: <c>①</c>=1.0em, <c>─</c>=0.5em) 한 칸으로
  세면 글리프가 다음 글자를 덮고 캐럿이 글자 한가운데 선다 — 그래서 두 칸이 「옳아」 보였다.
  그런데 <b>실제 문서가 한 칸으로 세어 정렬돼 있었다</b>. 바꾸는 순간 멀쩡하던 도식이
  전부 어긋났다(사용자 실측). 여기서 <b>무엇이 옳은가보다 무엇이 이미 쓰이고 있는가</b>가
  이긴다 — 이 자를 바꾸면 그 자로 맞춰 둔 <b>모든 문서</b>가 함께 틀려진다.
  주의: 남은 어긋남: 편집기에서 원문자의 캐럿이 글자 가운데 선다. 고치려면 <b>한 칸 자리에
  눌러 그리는</b> 렌더링이 필요하다(미리보기는 <c>scaleX</c> 로 그렇게 한다). }
function IsWideCodePoint(ACode: Integer): Boolean;
begin
  Result :=
    ((ACode >= $1100) and (ACode <= $115F)) or      // 한글 자모
    ((ACode >= $2E80) and (ACode <= $303E)) or      // 부수·강희부수·CJK 기호
    ((ACode >= $3041) and (ACode <= $33FF)) or      // 가나·한글 호환 자모·CJK 호환
    ((ACode >= $3400) and (ACode <= $4DBF)) or      // CJK 확장 A
    ((ACode >= $4E00) and (ACode <= $9FFF)) or      // CJK 기본
    ((ACode >= $A000) and (ACode <= $A4CF)) or      // 이 음절
    ((ACode >= $A960) and (ACode <= $A97F)) or      // 한글 자모 확장 A
    ((ACode >= $AC00) and (ACode <= $D7A3)) or      // 한글 음절
    ((ACode >= $F900) and (ACode <= $FAFF)) or      // CJK 호환 한자
    ((ACode >= $FE10) and (ACode <= $FE19)) or      // 세로쓰기 형태
    ((ACode >= $FE30) and (ACode <= $FE6F)) or      // CJK 호환 형태
    ((ACode >= $FF00) and (ACode <= $FF60)) or      // 전각
    ((ACode >= $FFE0) and (ACode <= $FFE6)) or      // 전각 기호
    ((ACode >= $1F300) and (ACode <= $1F64F)) or    // 그림문자
    ((ACode >= $1F900) and (ACode <= $1F9FF)) or
    ((ACode >= $20000) and (ACode <= $3FFFD));      // CJK 확장 B 이상
end;

function TextDisplayWidth(const AText: string): Integer;
begin
  Result := 0;

  var I := Low(string);

  while I <= High(AText) do
  begin
    var LCode := Ord(AText[I]);

    { 서로게이트 쌍 — 두 글자가 코드포인트 하나다. }
    if AText[I].IsHighSurrogate and (I < High(AText)) and AText[I + 1].IsLowSurrogate then
    begin
      LCode := Char.ConvertToUtf32(AText[I], AText[I + 1]);
      Inc(I);
    end;

    if IsWideCodePoint(LCode) then
    begin
      Inc(Result, 2);
    end
    else
    begin
      Inc(Result);
    end;

    Inc(I);
  end;
end;

function ExpandTabs(const AText: string; ATabWidth: Integer): string;
begin
  Result := AText;

  if (ATabWidth < 1) or (Pos(#9, AText) = 0) then
  begin
    Exit;
  end;

  Result := '';

  var LCol := 0;
  var I := Low(string);

  while I <= High(AText) do
  begin
    if AText[I] = #9 then
    begin
      var LStop := (LCol div ATabWidth + 1) * ATabWidth;

      Result := Result + StringOfChar(' ', LStop - LCol);
      LCol := LStop;
      Inc(I);

      Continue;
    end;

    var LLen := 1;

    if AText[I].IsHighSurrogate and (I < High(AText)) and AText[I + 1].IsLowSurrogate then
    begin
      LLen := 2;
    end;

    var LChunk := Copy(AText, I, LLen);

    Result := Result + LChunk;
    Inc(LCol, TextDisplayWidth(LChunk));
    Inc(I, LLen);
  end;
end;

{ 줄을 테두리 문자에서 토막 낸다.
  주의: <c>ASegments</c> 는 <c>ABorders</c> 보다 하나 많다 — 맨 앞의 여백과 맨 뒤의 꼬리까지 담는다. }
procedure SplitByBorders(const ALine: string; out ASegments: TArray<string>;
  out ABorders: TArray<Char>);
begin
  ASegments := nil;
  ABorders := nil;

  var LSeg := '';

  for var I := Low(string) to High(ALine) do
  begin
    if Pos(ALine[I], BORDER_CHARS) > 0 then
    begin
      ASegments := ASegments + [LSeg];
      ABorders := ABorders + [ALine[I]];
      LSeg := '';
    end
    else
    begin
      LSeg := LSeg + ALine[I];
    end;
  end;

  ASegments := ASegments + [LSeg];
end;

{ 가로줄 한가운데에 앉은 삼거리인가 — 양옆이 모두 가로줄이면 그렇다.
  주의: <c>└──────┬───────┘</c> 의 <c>┬</c> 는 상자를 가르는 벽이 아니라 <b>아래로 이어지는 자리</b>다.
    벽으로 세면 그 줄만 세로줄 개수가 달라 <b>혼자 남아 맞춰지지 않는다</b>(실측 2026-09-10:
    상자 셋의 아래 테두리만 두 칸 짧게 남았다). }
function IsEmbeddedJunction(const ALine: string; AIndex: Integer): Boolean;
begin
  Result := False;

  if (AIndex <= Low(string)) or (AIndex >= High(ALine)) then
  begin
    Exit;
  end;

  if Pos(ALine[AIndex], JUNCTION_CHARS) = 0 then
  begin
    Exit;
  end;

  Result := (Pos(ALine[AIndex - 1], RULE_CHARS) > 0) and (Pos(ALine[AIndex + 1], RULE_CHARS) > 0);
end;

{ 이어짐 자리를 <b>벽으로 세지 않고</b> 토막 낸다 — 그 자리와 칸은 따로 적어 둔다.
  주의: <c>AJunctions</c> 는 <c>ASegments</c> 와 길이가 같다 — <c>k</c>번 토막 <b>안에</b> 있는 것이다. }
procedure SplitSkippingJunctions(const ALine: string; out ASegments: TArray<string>;
  out ABorders: TArray<Char>; out AJunctions: TArray<TJunction>);
begin
  ASegments := nil;
  ABorders := nil;
  AJunctions := nil;

  var LSeg := '';
  var LCol := 0;
  var LJunc: TJunction;

  LJunc.Ch := #0;
  LJunc.Col := 0;

  for var I := Low(string) to High(ALine) do
  begin
    var LIsJunction := IsEmbeddedJunction(ALine, I);

    if (Pos(ALine[I], BORDER_CHARS) > 0) and not LIsJunction then
    begin
      ASegments := ASegments + [LSeg];
      ABorders := ABorders + [ALine[I]];
      AJunctions := AJunctions + [LJunc];

      LSeg := '';
      LJunc.Ch := #0;
    end
    else
    begin
      if LIsJunction then
      begin
        LJunc.Ch := ALine[I];
        LJunc.Col := LCol;
      end;

      LSeg := LSeg + ALine[I];
    end;

    Inc(LCol, TextDisplayWidth(ALine[I]));
  end;

  ASegments := ASegments + [LSeg];
  AJunctions := AJunctions + [LJunc];
end;

{ 본문을 채울 문자 — 가로줄로 끝나면 그 문자로, 아니면 공백으로 늘린다. }
function FillCharOf(const ABody: string): Char;
begin
  Result := ' ';

  if ABody = '' then
  begin
    Exit;
  end;

  var LLast := ABody[High(ABody)];

  if Pos(LLast, RULE_CHARS) > 0 then
  begin
    Result := LLast;
  end;
end;

{ 뒤쪽의 채움을 털어 낸 본문 — 기준 폭은 여기서 나온다. }
function TrimFill(const ABody: string): string;
begin
  Result := ABody;

  var LFill := FillCharOf(ABody);

  while (Result <> '') and (Result[High(Result)] = LFill) do
  begin
    Result := Result.Substring(0, Result.Length - 1);
  end;
end;

{ 토막 하나가 <b>제 테두리까지</b> 차지해야 하는 칸 수.
  주의: 첫 토막(왼쪽 여백)은 <b>그대로 지킨다</b> — 그것이 그림의 왼쪽 끝을 정하는 닻이다.
    털어 내면 들여쓰기가 통째로 사라진다.
  주의: 그 밖의 토막은 뒤쪽 채움을 털고 잰다. 글자로 끝나면 선에 달라붙지 않게 한 칸을 더한다.
  주의: 가로줄 토막은 <b>0</b> 이다 — 그 길이는 따라오는 값이지 내용이 아니다. }
function SegmentNeed(const ASegment: string; AIsFirst: Boolean): Integer;
begin
  if AIsFirst then
  begin
    Exit(TextDisplayWidth(ASegment));
  end;

  { 가로줄 토막 — 채움은 늘고 줄지만 <b>앞에 붙은 글자는 들어가야 한다</b>.
    주의: <c>─[금일 출퇴근 현황]────</c> 처럼 가로줄에 머리글을 얹은 그림이 흔하다. 여기서 0 을
      돌려주면 그 글자가 뒤 칸을 밀어 <b>그 줄만</b> 튀어나온다. }
  if FillCharOf(ASegment) <> ' ' then
  begin
    Exit(TextDisplayWidth(TrimFill(ASegment)));
  end;

  var LCore := TrimFill(ASegment);

  { 주의: <b>공백뿐인 토막은 「상자 사이의 틈」이다 — 그대로 지킨다.</b> 털어 내고 0 으로 두면
    상자들이 <b>서로 달라붙어</b> 세로줄이 <c>││││</c> 처럼 줄지어 선다(사용자 신고 2026-09-10:
    나란한 상자 여섯짜리 그림이 그렇게 뭉갰다). 틈도 <b>내용</b>이다. }
  if LCore = '' then
  begin
    Exit(TextDisplayWidth(ASegment));
  end;

  { 글자로 끝나는 토막 — 선에 달라붙지 않게 한 칸을 더한다. }
  Result := TextDisplayWidth(LCore) + 1;
end;

{ 이 줄이 어느 묶음에 들 <b>후보</b>인가 — 세로줄 개수만 본다. 자리는 <c>SameWalls</c> 가 본다.
  주의: <b>왼쪽 여백의 폭을 열쇠에 넣지 않는다.</b> 넣었더니 사분면 차트가 갈렸다 — 상자 <b>밖</b>
    왼쪽에 글이 있는 줄(<c>    구현    ├───┼───┤ 구현</c>)은 여백이 「공백 11칸」이 아니라
    「공백+글자 12칸」이라, 딱 한 칸 차이로 몸통 줄들과 다른 묶음이 되어 <b>테두리가 두 자리로
    갈려 섰다</b>(사용자 신고 2026-09-11). 들여쓰기가 다른 그림을 가르는 일은
    <c>SameWalls</c> 의 <c>K = 0</c> 검사가 <b>허용 오차까지 따져서</b> 더 정확히 한다 —
    0번 테두리가 선 칸이 곧 왼쪽 여백의 폭이기 때문이다. }
function GroupKeyOf(const ASegments: TArray<string>; ABorderCount: Integer): string;
begin
  Result := IntToStr(ABorderCount);
end;

{ 토막들로 되짚은 <b>k번째 테두리가 선 칸</b>.
  주의: <c>BorderColumns</c> 를 쓰지 않고 토막에서 되짚는다 — 이어짐 자리를 건너뛴 줄
    (<c>└──┬──┘</c>)은 원문을 다시 훑으면 테두리 개수가 달라진다. }
function BorderColOf(const ASegments: TArray<string>; AIndex: Integer): Integer;
begin
  { 앞선 테두리들이 한 칸씩 차지한다. }
  Result := AIndex;

  for var I := 0 to AIndex do
  begin
    Inc(Result, TextDisplayWidth(ASegments[I]));
  end;
end;

{ k번째 테두리 <b>앞</b>에 놓인 전각 글자 수 — 그 테두리가 밀려 있을 수 있는 <b>최대치</b>다.
  주의: <b>이 값이 「같은 벽인가」를 가르는 자</b>다. 어긋남은 여백을 <b>글자 수</b>로 세어 채운
    데서 나오므로(유닛 머리말), 전각 하나가 테두리를 많아야 한 칸 민다. 앞이 전부 공백인
    두 줄의 테두리가 스물몇 칸이나 떨어져 있다면 그것은 어긋난 같은 벽이 아니라 <b>서로 다른
    벽</b>이다 — 레인 그림의 하위 가지(<c>│  ├─ 항목</c>)가 바깥 레인으로 끌려가던 원인이다
    (사용자 신고 2026-09-11). }
function WideCountBefore(const ASegments: TArray<string>; AIndex: Integer): Integer;
begin
  Result := 0;

  for var S := 0 to AIndex do
  begin
    var LText := ASegments[S];
    var I := Low(string);

    while I <= High(LText) do
    begin
      var LCode := Ord(LText[I]);

      if LText[I].IsHighSurrogate and (I < High(LText)) and LText[I + 1].IsLowSurrogate then
      begin
        LCode := Char.ConvertToUtf32(LText[I], LText[I + 1]);
        Inc(I);
      end;

      if IsWideCodePoint(LCode) then
      begin
        Inc(Result);
      end;

      Inc(I);
    end;
  end;
end;

{ 두 줄의 테두리가 <b>같은 벽들</b>인가 — 칸 차이가 설명 가능한 범위 안인가.
  주의: 테두리 개수는 묶음 열쇠가 이미 맞춰 두었다. 여기서 보는 것은 <b>자리</b>다. }
function SameWalls(const ASegA, ASegB: TArray<string>; ABorderCount: Integer): Boolean;
begin
  Result := True;

  for var K := 0 to ABorderCount - 1 do
  begin
    var LGap := Abs(BorderColOf(ASegA, K) - BorderColOf(ASegB, K));
    var LSlack := WideCountBefore(ASegA, K);

    if WideCountBefore(ASegB, K) > LSlack then
    begin
      LSlack := WideCountBefore(ASegB, K);
    end;

    { 주의: 한 칸은 늘 봐준다 — 채운 쪽이 전각을 한 칸으로 세는 곳(<c>①▶</c> 같은 Ambiguous)에서
      오히려 <b>덜</b> 채워 넣는 일이 있어, 설명 가능량이 0 인 줄끼리도 한 칸은 어긋난다. }
    if LGap > LSlack + 1 then
    begin
      Exit(False);
    end;
  end;
end;

{ 테두리가 <b>몇째 칸</b>에 섰는지 — <c>SplitByBorders</c> 가 돌려주는 차례와 같은 순서다.
  주의: 서로게이트 쌍을 건너뛴다. 테두리 문자는 전부 BMP 라 반쪽이 테두리로 잡힐 일은 없지만,
    칸을 세는 쪽은 쌍을 한 글자로 봐야 한다. }
function BorderColumns(const ALine: string): TArray<Integer>;
begin
  Result := nil;

  var LCol := 0;
  var I := Low(string);

  while I <= High(ALine) do
  begin
    var LLen := 1;

    if ALine[I].IsHighSurrogate and (I < High(ALine)) and ALine[I + 1].IsLowSurrogate then
    begin
      LLen := 2;
    end;

    if (LLen = 1) and (Pos(ALine[I], BORDER_CHARS) > 0) then
    begin
      Result := Result + [LCol];
    end;

    Inc(LCol, TextDisplayWidth(Copy(ALine, I, LLen)));
    Inc(I, LLen);
  end;
end;

{ 이 줄이 <b>둘러싸는 줄</b>인가 — 테두리가 둘 이상이고, 마지막 테두리가 오른쪽 끝에 설 수
  있는 모양이며, 그 뒤에 글자가 남지 않은 줄.
  주의: 뒤에 글자가 남으면 그 테두리는 <b>가리키는 선</b>이지 상자의 오른쪽 벽이 아니다.
    <c>├── src</c> 같은 파일 나무가 여기서 걸러진다. }
function IsFrameLine(const ALine: string): Boolean;
begin
  var LSegments: TArray<string>;
  var LBorders: TArray<Char>;

  SplitByBorders(ALine, LSegments, LBorders);

  Result := (Length(LBorders) >= 2) and
    (Pos(LBorders[High(LBorders)], RIGHT_EDGE_CHARS) > 0) and
    (LSegments[High(LSegments)].Trim = '');
end;

{ 줄을 <b>바깥 테두리 한 쌍</b> 기준으로 셋으로 가른다 — 머리(여백+첫 테두리)·안쪽·닫는 테두리.
  주의: 안쪽은 첫 테두리와 마지막 테두리 <b>사이</b> 전부다. 마지막 테두리 뒤의 꼬리는 버린다
    (<c>IsFrameLine</c> 이 비어 있음을 이미 확인했다). }
procedure SplitFrame(const ALine: string; out AHead, AInner: string; out ATail: Char);
begin
  var LSegments: TArray<string>;
  var LBorders: TArray<Char>;

  SplitByBorders(ALine, LSegments, LBorders);

  AHead := LSegments[0] + LBorders[0];
  ATail := LBorders[High(LBorders)];
  AInner := LSegments[1];

  for var K := 1 to Length(LBorders) - 2 do
  begin
    AInner := AInner + LBorders[K] + LSegments[K + 1];
  end;
end;

{ <b>구역</b>마다 닫는 테두리를 한 칸으로 모으고, 한 겹 안으로 들어가 되풀이한다.
  묶음 맞추기(<c>AlignBoxTableLines</c> 의 ①②)가 끝난 뒤에 돈다.

  주의: <b>구역은 「왼쪽 끝이 같은 칸에 선 이어진 줄들」이다.</b> 세로줄 개수로 묶어서는
    <c>│ … │</c>(둘)과 <c>│ ┌─┐ ┌─┐ … │</c>(열둘)가 <b>영영 다른 묶음</b>이라, 같은 바깥
    테두리를 쓰면서도 오른쪽 끝이 제각각 남는다. 왼쪽 세로줄은 한글 폭 때문에 어긋나지
    않으므로(머리말 참조) <b>성한 쪽</b>이고, 그래서 구역을 가르는 닻으로 쓸 수 있다.
  주의: <b>안쪽을 먼저 맞춘다</b> — 안이 넓어지면 바깥이 설 칸도 달라진다. 순서를 뒤집으면
    한 번 돌 때마다 조금씩 넓어져 <b>멱등이 깨진다</b>.
  주의: 빈 줄은 구역을 끊지 않는다(상자 안의 여백이다). 테두리 없이 <b>글자만</b> 있는 줄은 끊는다.
  주의: 꼬리의 채움(공백·가로줄)은 털었다가 다시 채운다 — 그래야 <b>너무 긴</b> 줄도 되돌아온다.
    채움 문자는 <b>털기 전에</b> 알아 둔다. <c>──────</c> 를 털면 빈 글이 되어 공백으로
    채우게 되고, 그러면 <b>아래 테두리가 끊긴다</b>. }
procedure AlignFrames(var ALines: TArray<string>; ADepth: Integer);
begin
  { 그림이 이보다 깊게 겹치는 일은 없다 — 돌다 못 빠져나오는 것만 막는다. }
  if ADepth >= 4 then
  begin
    Exit;
  end;

  var LCount := Length(ALines);
  var I := 0;

  while I < LCount do
  begin
    var LCols := BorderColumns(ALines[I]);

    if Length(LCols) = 0 then
    begin
      Inc(I);

      Continue;
    end;

    { ① 구역의 끝을 찾는다. }
    var LAnchor := LCols[0];
    var LEnd := I;
    var LScan := I + 1;

    while LScan < LCount do
    begin
      var LNext := BorderColumns(ALines[LScan]);

      if Length(LNext) = 0 then
      begin
        if ALines[LScan].Trim <> '' then
        begin
          Break;
        end;
      end
      else
      begin
        if LNext[0] <> LAnchor then
        begin
          Break;
        end;

        LEnd := LScan;
      end;

      Inc(LScan);
    end;

    { ② 그 안에서 둘러싸는 줄만 모은다.
      주의: <b>함께 <u>빠진</u> 줄이 있는지도 센다</b> — 아래 <c>LFramed</c> 판정에 쓴다. }
    var LMembers: TArray<Integer> := nil;
    var LOutsiders := 0;

    for var J := I to LEnd do
    begin
      if IsFrameLine(ALines[J]) then
      begin
        LMembers := LMembers + [J];
      end
      else
      if Length(BorderColumns(ALines[J])) > 0 then
      begin
        Inc(LOutsiders);
      end;
    end;

    { 주의: <b>구역이 정말 <u>하나로 둘러싸였는지</u> 확인한다</b> — 왼쪽 끝이 같다는 것만으로는
      모자란다. 칸반처럼 상자가 <b>줄줄이 떨어져</b> 선 그림에서는 카드가 저마다 독립인데,
      그것을 한 구역으로 보면 홀로 선 카드가 <b>줄 폭 전체로 늘어난다</b>(실측 2026-09-10:
      <c>│ 조00 │</c> 가 두 카드 너비로 벌어졌다).
      주의: 믿을 만한 표시는 <b>첫 줄이 오른쪽 위 모서리로, 마지막 줄이 오른쪽 아래 모서리로</b>
      닫혀 있고, 그 두 줄의 <b>테두리가 각각 둘뿐</b>인 것이다 — 뚜껑이 <b>하나로 이어진</b>
      가로선이라는 뜻이다. 칸반의 <c>┌──┐  ┌────┐</c> 는 테두리가 넷이라 여기서 갈린다.
      주의: 이 「둘뿐」 검사가 없으면 <b>스스로 그은 뚜껑에 걸려</b> 두 번째로 돌 때 그림이
      늘어난다(실측 2026-09-10: 닫아 준 칸반을 다시 맞추면 카드가 줄 폭으로 벌어졌다). }
    var LFramed := False;

    { 주의: <b>테두리를 가진 줄이 하나라도 빠져 있으면 틀로 보지 않는다</b>(사용자 신고
      2026-09-11: 「박스안에 또 박스가 있는 이 케이스도 실패」). 안쪽 상자의 몸통이
      <c>│ ● 더존 … │ ← 급여 분개</c> 처럼 <b>오른쪽에 설명이 붙어</b> 테두리로 끝나지 않으면
      <c>IsFrameLine</c> 에서 빠지는데, 남은 뚜껑 줄만으로 닫는 칸을 정하면 그 폭이
      <b>제목 길이</b>로 좁아져 몸통이 상자 밖으로 삐져나온다.
      주의: 이때는 아무것도 하지 않는 것이 옳다 — 묶음 맞추기(①②)가 그 줄들을 <b>이미</b> 한
      칸에 세워 두었고, 여기서 다시 손대면 그것을 무너뜨릴 뿐이다. }
    if (Length(LMembers) >= 3) and (LOutsiders = 0) then
    begin
      var LTopSeg: TArray<string>;
      var LTopBrd: TArray<Char>;
      var LTopJun: TArray<TJunction>;
      var LBotSeg: TArray<string>;
      var LBotBrd: TArray<Char>;
      var LBotJun: TArray<TJunction>;

      { 주의: <b>이어짐 자리는 세지 않는다.</b> <c>└────────┼────────┘</c> 처럼 <b>연결선이 지나가는</b>
        테두리는 여전히 뚜껑 하나다 — 그것을 벽으로 세면 「테두리 둘」 검사에 걸려 <b>틀이 아예
        인식되지 않고</b>, 안쪽 상자가 틀 밖으로 삐져나온다(실측 2026-09-10: ERP 그림). }
      SplitSkippingJunctions(ALines[LMembers[0]], LTopSeg, LTopBrd, LTopJun);
      SplitSkippingJunctions(ALines[LMembers[High(LMembers)]], LBotSeg, LBotBrd, LBotJun);

      LFramed := (Length(LTopBrd) = 2) and (Length(LBotBrd) = 2) and
        (Pos(LTopBrd[High(LTopBrd)], TOP_RIGHT_CHARS) > 0) and
        (Pos(LBotBrd[High(LBotBrd)], BOTTOM_RIGHT_CHARS) > 0);
    end;

    if LFramed then
    begin
      var LHeads: TArray<string>;
      var LInner: TArray<string>;
      var LTails: TArray<Char>;

      SetLength(LHeads, Length(LMembers));
      SetLength(LInner, Length(LMembers));
      SetLength(LTails, Length(LMembers));

      for var M := 0 to High(LMembers) do
      begin
        SplitFrame(ALines[LMembers[M]], LHeads[M], LInner[M], LTails[M]);
      end;

      { ③ 안쪽을 먼저 맞춘다. }
      AlignFrames(LInner, ADepth + 1);

      { ④ 닫는 테두리가 설 칸 — 채움을 턴 폭 가운데 가장 넓은 것. }
      var LFills: TArray<Char>;
      SetLength(LFills, Length(LMembers));

      var LRight := 0;

      for var M := 0 to High(LMembers) do
      begin
        LFills[M] := FillCharOf(LInner[M]);
        LInner[M] := TrimFill(LInner[M]);

        var LWant := TextDisplayWidth(LHeads[M]) + TextDisplayWidth(LInner[M]);

        { 주의: 글자로 끝나는 안쪽에는 <b>한 칸</b>을 남긴다 — 털어 낸 공백을 그대로 두면
          <c>│ ERP 시스템│</c> 처럼 글자가 벽에 달라붙는다. 가로줄은 붙어도 된다. }
        if (LFills[M] = ' ') and (LInner[M] <> '') then
        begin
          Inc(LWant);
        end;

        if LWant > LRight then
        begin
          LRight := LWant;
        end;
      end;

      for var M := 0 to High(LMembers) do
      begin
        var LPad := LRight - (TextDisplayWidth(LHeads[M]) + TextDisplayWidth(LInner[M]));

        ALines[LMembers[M]] := LHeads[M] + LInner[M] + StringOfChar(LFills[M], LPad) + LTails[M];
      end;
    end;

    I := LEnd + 1;
  end;
end;

{ 세로줄만으로 이루어진 <b>몸통 줄</b>인가 — 상자의 옆벽만 있고 뚜껑이 없는 줄.
  주의: 모서리·삼거리(<c>┌├┬</c>…)가 하나라도 섞이면 아니다. 그런 줄은 이미 무언가를 닫고 있다.
  주의: 첫 테두리 앞에 <b>글자가 있으면</b> 아니다 — 그것은 상자의 왼쪽 벽이 아니라 글 사이에
    낀 세로줄이다(<c>├── src</c> 같은 파일 나무가 여기서도 걸러진다). }
function IsBoxBodyLine(const ALine: string; out ACols: TArray<Integer>): Boolean;
begin
  ACols := nil;
  Result := False;

  var LSegments: TArray<string>;
  var LBorders: TArray<Char>;

  SplitByBorders(ALine, LSegments, LBorders);

  if (Length(LBorders) < 2) or (LSegments[0].Trim <> '') then
  begin
    Exit;
  end;

  for var C in LBorders do
  begin
    if Pos(C, PLAIN_VERTICAL_CHARS) = 0 then
    begin
      Exit;
    end;
  end;

  ACols := BorderColumns(ALine);
  Result := True;
end;

{ 이웃 줄이 이 상자를 <b>붙들고 있는가</b> — 바깥 두 칸에 테두리가 있으면 그렇다.
  주의: 안쪽 칸까지 같을 필요는 없다. 대시보드의 <c>│ ┌[제목]───┐ │</c> 는 아래 표 줄들과
    안쪽이 전혀 다르지만 <b>같은 상자를 닫고 있다</b> — 여기에 선을 더 그으면 안 된다. }
function IsAnchoredBy(const ALine: string; AFirstCol, ALastCol: Integer): Boolean;
begin
  var LFound := 0;

  for var C in BorderColumns(ALine) do
  begin
    if (C = AFirstCol) or (C = ALastCol) then
    begin
      Inc(LFound);
    end;
  end;

  Result := LFound >= 2;
end;

{ 이 줄이 <b>뚜껑</b>인가 — 테두리와 채움 문자만으로 된 줄(<c>┌────┐</c>·<c>├──┼──┤</c>).
  주의: 글이 한 자라도 섞이면 뚜껑이 아니라 <b>그림의 몸통</b>이다. }
function IsRuleLine(const ALine: string): Boolean;
begin
  Result := False;

  for var C in ALine do
  begin
    if C = ' ' then
    begin
      Continue;
    end;

    { 주의: <c>Exit</c> 만 쓰면 앞서 세운 <c>True</c> 를 그대로 들고 나간다 — 값을 함께 적는다. }
    if (Pos(C, BORDER_CHARS) = 0) and (Pos(C, RULE_CHARS) = 0) then
    begin
      Exit(False);
    end;

    Result := True;
  end;
end;

{ 이웃 줄이 <b>그림의 일부로서</b> 이 줄을 붙들고 있는가.
  주의: <b>뚜껑이 붙들고 있는 것과는 다르다.</b> 위가 <c>┌────┐</c> 면 「뚜껑 있는 상자의 열린
    아래」이므로 닫아 주는 것이 맞다. 그러나 위가 <c>│◀── PDF 다운로드 ──┤</c> 처럼 <b>글이
    섞인 줄</b>이면 이것은 상자가 아니라 <b>레인 그림</b>이고, 아래를 닫으면 <b>없던 상자가
    생긴다</b>(사용자 신고 2026-09-11: 「아래가 뚫린 것인데 박는 박스가 생김」). }
function IsHeldByPicture(const ALine: string; AFirstCol, ALastCol: Integer): Boolean;
begin
  Result := (ALine.Trim <> '') and
    not IsRuleLine(ALine) and
    IsAnchoredBy(ALine, AFirstCol, ALastCol);
end;

{ 몸통 줄의 칸에 맞춘 <b>뚜껑</b>을 짓는다 — 한 줄에 상자가 여럿이면 그 여럿을 한 줄에 담는다.
  <c>ABoxOf</c> 는 칸마다 「몇 번째 상자인가」, <c>AWant</c> 는 상자마다 「이 뚜껑이 필요한가」다.
  주의: 필요 없는 상자 자리는 <b>공백</b>으로 둔다 — 이미 닫힌 상자에 뚜껑을 덧씌우지 않는다. }
function MakeRuleLine(const ACols: TArray<Integer>; const ABoxOf: TArray<Integer>;
  const AWant: TArray<Boolean>; ATop: Boolean; const AStyle: string): string;
begin
  { AStyle: 위 왼쪽·가운데·오른쪽 · 아래 왼쪽·가운데·오른쪽 · 채움 — 일곱 글자. }
  var LBase := 1;

  if not ATop then
  begin
    LBase := 4;
  end;

  Result := StringOfChar(' ', ACols[0]);

  for var K := 0 to High(ACols) do
  begin
    var LBox := ABoxOf[K];
    var LStart := (K = 0) or (ABoxOf[K - 1] <> LBox);
    var LEnd := (K = High(ACols)) or (ABoxOf[K + 1] <> LBox);

    if not AWant[LBox] then
    begin
      Result := Result + ' ';
    end
    else
    if LStart then
    begin
      Result := Result + AStyle[LBase];
    end
    else
    if LEnd then
    begin
      Result := Result + AStyle[LBase + 2];
    end
    else
    begin
      Result := Result + AStyle[LBase + 1];
    end;

    if K < High(ACols) then
    begin
      var LSpan := ACols[K + 1] - ACols[K] - 1;

      { 상자와 상자 <b>사이</b>는 선이 아니라 틈이다. }
      if (ABoxOf[K + 1] <> LBox) or not AWant[LBox] then
      begin
        Result := Result + StringOfChar(' ', LSpan);
      end
      else
      begin
        Result := Result + StringOfChar(AStyle[7], LSpan);
      end;
    end;
  end;

  Result := Result.TrimRight;
end;

{ 옆벽만 있는 상자에 <b>위아래 선을 그어 닫는다</b>(사용자 지시 2026-09-10).
  주의: <b>이웃이 붙들지 않은 것만</b> 닫는다. 「이어진 줄들이 같은 칸에 세로줄만 갖고 있고,
    위(아래) 줄이 그 바깥 칸을 붙들지 않는다」 — 그때가 공중에 뜬 상자다. 이 검사가 없으면
    표 안의 줄마다 선을 그어 문서를 망친다.
  주의: 두 번째로 돌면 방금 그은 선이 이웃이 되어 붙들므로 더 긋지 않는다(멱등). }
function CloseOpenBoxes(const ALines: TArray<string>): TArray<string>;
begin
  Result := nil;

  var LCount := Length(ALines);
  var I := 0;

  while I < LCount do
  begin
    var LCols: TArray<Integer>;

    if not IsBoxBodyLine(ALines[I], LCols) then
    begin
      Result := Result + [ALines[I]];
      Inc(I);

      Continue;
    end;

    { 칸이 <b>똑같은</b> 몸통 줄이 이어지는 만큼이 한 상자다. }
    var LEnd := I;

    while LEnd + 1 < LCount do
    begin
      var LNext: TArray<Integer>;

      if not IsBoxBodyLine(ALines[LEnd + 1], LNext) then
      begin
        Break;
      end;

      if Length(LNext) <> Length(LCols) then
      begin
        Break;
      end;

      var LSame := True;

      for var K := 0 to High(LCols) do
      begin
        if LNext[K] <> LCols[K] then
        begin
          LSame := False;
        end;
      end;

      if not LSame then
      begin
        Break;
      end;

      Inc(LEnd);
    end;

    { 주의: <b>한 줄에 상자가 여럿일 수 있다.</b> <c>│ 김00 │  │ 이00 │</c> 는 상자 하나가 아니라
      둘이다 — 통째로 뚜껑을 씌우면 틈에 <c>┬</c> 가 생겨 두 상자가 한 상자로 붙는다.
      주의: 가르는 자리는 「<b>묶음의 모든 줄에서</b> 공백뿐인 칸」이다. 한 줄만 비어 있으면 그것은
      빈 칸이지 틈이 아니다. 양쪽에 상자가 하나씩은 남아야 하므로 끝자락은 후보가 아니다. }
    var LBoxOf: TArray<Integer>;
    SetLength(LBoxOf, Length(LCols));

    var LBox := 0;

    for var K := 0 to High(LCols) do
    begin
      LBoxOf[K] := LBox;

      if (K < 1) or (K > Length(LCols) - 3) then
      begin
        Continue;
      end;

      var LAllSpace := True;

      for var J := I to LEnd do
      begin
        var LSeg: TArray<string>;
        var LBrd: TArray<Char>;

        SplitByBorders(ALines[J], LSeg, LBrd);

        if LSeg[K + 1].Trim <> '' then
        begin
          LAllSpace := False;
        end;
      end;

      if LAllSpace then
      begin
        Inc(LBox);
      end;
    end;

    { 옆벽의 굵기를 따라간다 — 가는 벽에 굵은 뚜껑을 씌우면 그것도 어긋난 그림이다. }
    var LSegments: TArray<string>;
    var LBorders: TArray<Char>;

    SplitByBorders(ALines[I], LSegments, LBorders);

    var LStyle := '┌┬┐└┴┘─';

    if LBorders[0] = '┃' then
    begin
      LStyle := '┏┳┓┗┻┛━';
    end
    else
    if LBorders[0] = '║' then
    begin
      LStyle := '╔╦╗╚╩╝═';
    end;

    { 상자마다 위·아래 뚜껑이 필요한지 따로 본다. }
    var LWantTop: TArray<Boolean>;
    var LWantBottom: TArray<Boolean>;

    SetLength(LWantTop, LBox + 1);
    SetLength(LWantBottom, LBox + 1);

    var LAnyTop := False;
    var LAnyBottom := False;

    for var B := 0 to LBox do
    begin
      var LFrom := -1;
      var LTo := -1;

      for var K := 0 to High(LCols) do
      begin
        if LBoxOf[K] = B then
        begin
          if LFrom < 0 then
          begin
            LFrom := K;
          end;

          LTo := K;
        end;
      end;

      { 주의: <b>속이 빈 상자는 그리지 않는다</b>(사용자 그림 2026-09-10). 칸을 맞추려고 세워 둔
        <b>빈 세로줄 짝</b>에까지 뚜껑을 씌우면, 아무것도 담기지 않은 작은 네모가 줄줄이
        생겨 그림이 오히려 어지러워진다. 담긴 것이 있어야 상자다. }
      var LHasContent := False;

      for var J := I to LEnd do
      begin
        var LSeg: TArray<string>;
        var LBrd: TArray<Char>;

        SplitByBorders(ALines[J], LSeg, LBrd);

        for var K := LFrom to LTo - 1 do
        begin
          if LSeg[K + 1].Trim <> '' then
          begin
            LHasContent := True;
          end;
        end;
      end;

      { 주의: <b>이웃이 빈 줄일 때만 닫는다.</b> 「붙들지 않는다」만으로는 모자랐다 — 이웃이
        글이 있는 줄인데 폭이 한 칸 어긋나 있으면 붙들지 않는 것으로 보여, <b>없던 가로선이
        그림 한가운데에 생긴다</b>(사용자 신고 2026-09-10: 칸반 머리글 아래에 선이 그어졌다).
        공중에 뜬 상자는 위아래가 <b>비어 있거나 글의 끝</b>이다. 그 자리만 닫는다. }
      { 주의: <b>한쪽이 그림에 매여 있으면 반대쪽도 닫지 않는다.</b> 위아래를 따로 판정하던
        동안에는, 레인 그림의 <b>마지막 줄</b>이 「아래가 문서 끝이니 떠 있다」로 읽혀
        <c>└────┘</c> 가 새로 그어졌다. 공중에 뜬 상자는 <b>위아래가 다 떠 있다</b>. }
      var LInPicture :=
        ((I > 0) and IsHeldByPicture(ALines[I - 1], LCols[LFrom], LCols[LTo])) or
        ((LEnd < LCount - 1) and IsHeldByPicture(ALines[LEnd + 1], LCols[LFrom], LCols[LTo]));

      LWantTop[B] := LHasContent and not LInPicture and
        ((I = 0) or (ALines[I - 1].Trim = '')) and
        ((I = 0) or not IsAnchoredBy(ALines[I - 1], LCols[LFrom], LCols[LTo]));
      LWantBottom[B] := LHasContent and not LInPicture and
        ((LEnd = LCount - 1) or (ALines[LEnd + 1].Trim = '')) and
        ((LEnd = LCount - 1) or not IsAnchoredBy(ALines[LEnd + 1], LCols[LFrom], LCols[LTo]));

      LAnyTop := LAnyTop or LWantTop[B];
      LAnyBottom := LAnyBottom or LWantBottom[B];
    end;

    if LAnyTop then
    begin
      Result := Result + [MakeRuleLine(LCols, LBoxOf, LWantTop, True, LStyle)];
    end;

    for var J := I to LEnd do
    begin
      Result := Result + [ALines[J]];
    end;

    if LAnyBottom then
    begin
      Result := Result + [MakeRuleLine(LCols, LBoxOf, LWantBottom, False, LStyle)];
    end;

    I := LEnd + 1;
  end;
end;

{ 칸 나누기가 통하지 않는 그림을 맞춘다 — 묶음과 구역까지.
  주의: <b>여기서 상자를 닫지 않는다.</b> 닫기는 <b>줄을 더하므로</b>, 칸마다 따로 돌면 칸별
    줄 수가 달라져 <b>다시 합칠 때 줄이 어긋난다</b> — 실측 2026-09-10: 그 어긋남으로
    <c>[생산]</c>·<c>조00</c> 줄이 통째로 사라졌다. 닫기는 <b>맨 바깥에서 한 번만</b> 돈다. }
function AlignPlain(const ALines: TArray<string>): TArray<string>;
begin
  { 주의: <c>Result := ALines</c> 로 두면 <b>같은 배열</b>을 가리켜 넘겨받은 것을 고쳐 버린다 —
    동적 배열은 대입해도 복사되지 않는다. }
  Result := Copy(ALines);

  var LLineCount := Length(ALines);

  if LLineCount = 0 then
  begin
    Exit;
  end;

  { ① 줄마다 테두리로 토막 내어 둔다. }
  var LSegments: TArray<TArray<string>>;
  var LBorders: TArray<TArray<Char>>;
  var LJunctions: TArray<TArray<TJunction>>;
  var LKeys: TArray<string>;

  SetLength(LSegments, LLineCount);
  SetLength(LBorders, LLineCount);
  SetLength(LJunctions, LLineCount);
  SetLength(LKeys, LLineCount);

  for var I := 0 to LLineCount - 1 do
  begin
    SplitByBorders(ALines[I], LSegments[I], LBorders[I]);
    SetLength(LJunctions[I], Length(LSegments[I]));

    if Length(LBorders[I]) = 0 then
    begin
      LKeys[I] := '';   { 테두리가 없는 줄 — 어느 묶음에도 들지 않는다 }

      Continue;
    end;

    LKeys[I] := GroupKeyOf(LSegments[I], Length(LBorders[I]));
  end;

  { 주의: <b>혼자 남은 줄은 「이어짐 자리」를 빼고 다시 세어 본다.</b> <c>└──────┬───────┘</c> 는
    <c>┬</c> 때문에 세로줄이 하나 더 잡혀 <b>어느 묶음에도 못 든다</b> — 그러면 그 줄만 맞춰지지
    않아 상자의 아래 테두리가 짧게 남는다. 빼고 세어 다른 줄들과 개수가 맞으면 그 묶음에 넣고,
    <c>┬</c> 는 <b>원래 칸에</b> 도로 세운다(아래로 내려가는 세로줄과 이어져 있어야 한다).
    주의: <b>혼자인 줄에만</b> 적용한다 — 격자 표의 <c>├──┼──┤</c> 는 내용 줄과 개수가 이미 같아
    여기 오지 않는다. 오게 두면 표의 <c>┼</c> 가 열에서 풀려 버린다. }
  for var I := 0 to LLineCount - 1 do
  begin
    if LKeys[I] = '' then
    begin
      Continue;
    end;

    var LAlone := True;

    for var J := 0 to LLineCount - 1 do
    begin
      if (J <> I) and (LKeys[J] = LKeys[I]) then
      begin
        LAlone := False;
      end;
    end;

    if not LAlone then
    begin
      Continue;
    end;

    var LSeg2: TArray<string>;
    var LBrd2: TArray<Char>;
    var LJun2: TArray<TJunction>;

    SplitSkippingJunctions(ALines[I], LSeg2, LBrd2, LJun2);

    if (Length(LBrd2) = Length(LBorders[I])) or (Length(LBrd2) < 2) then
    begin
      Continue;
    end;

    var LKey2 := GroupKeyOf(LSeg2, Length(LBrd2));
    var LFound := False;

    for var J := 0 to LLineCount - 1 do
    begin
      if (J <> I) and (LKeys[J] = LKey2) then
      begin
        LFound := True;
      end;
    end;

    if LFound then
    begin
      LSegments[I] := LSeg2;
      LBorders[I] := LBrd2;
      LJunctions[I] := LJun2;
      LKeys[I] := LKey2;
    end;
  end;

  { ② 묶음을 <b>모두 모은 뒤</b> 큰 것부터 칸을 정한다.
    주의: <b>묶음끼리도 칸을 나눠 써야 한다.</b> 묶음마다 따로 정하면, 같은 차선을 쓰는
      줄들이 묶음이 갈렸다는 이유로 <b>한 칸씩 어긋난 채</b> 남는다 — 흐름도에서 세로줄이
      줄마다 한 칸씩 들쭉날쭉해 보인 것이 이것이다(사용자 신고 2026-09-11).
      그래서 <b>큰 묶음이 칸을 정하고 작은 묶음이 따라간다</b> — 여러 줄이 동의한 자리가
      두세 줄이 동의한 자리보다 믿을 만하다. }
  var LDone: TArray<Boolean>;
  SetLength(LDone, LLineCount);

  var LGroups: TArray<TArray<Integer>> := nil;

  for var I := 0 to LLineCount - 1 do
  begin
    if LDone[I] or (LKeys[I] = '') then
    begin
      Continue;
    end;

    { 같은 열쇠를 가졌고 <b>벽 자리까지 맞는</b> 줄을 모은다.
      주의: 열쇠(세로줄 개수 + 왼쪽 여백)만으로는 모자랐다 — 레인 그림에서
        <c>│     ├─ 인력 확보 가능성   │   │</c>(4·10·38·75)와
        <c>│        │   ├─ 회사 소개서 │</c>(4·37·43·75)가 둘 다 「세로줄 4개, 여백 4」라
        한 묶음이 되어, 1번 벽 10 과 37 을 같은 벽으로 보고 <c>├</c> 를 27칸 밀어냈다
        (사용자 신고 2026-09-11: 「박스형이 아닌 것들이 주로 문제가 되고 있음」).
      주의: <b>못 든 줄은 <c>LDone</c> 을 세우지 않는다</b> — 바깥 되풀이가 그 줄을 다시 집어
        제 묶음의 첫 줄이 되게 둔다. }
    var LMembers: TArray<Integer> := [I];

    for var J := I + 1 to LLineCount - 1 do
    begin
      if LDone[J] or (LKeys[J] <> LKeys[I]) then
      begin
        Continue;
      end;

      if not SameWalls(LSegments[I], LSegments[J], Length(LBorders[I])) then
      begin
        Continue;
      end;

      LMembers := LMembers + [J];
      LDone[J] := True;
    end;

    LDone[I] := True;

    { 주의: <b>혼자인 줄도 넣는다 — 다만 <u>제 자리를 지킨 채</u> 차선에만 붙는다.</b> 짝이 없으면
      아래의 「이미 한자리에 선 벽」 판정이 곧바로 참이 되어 <b>지금 칸이 그대로 기준</b>이
      되고, 거기서 <c>LANE_SNAP</c> 만큼만 끌려간다. 빼 두면 흐름도의 마지막 가지처럼
      혼자 남은 줄이 <b>한 칸 어긋난 채</b> 남는다. }
    LGroups := LGroups + [LMembers];
  end;

  { <b>큰 묶음부터</b> 처리한다 — 삽입 정렬(묶음은 몇 개 되지 않는다).
    주의: 같은 크기면 <b>먼저 나온 것</b>이 앞이다(안정 정렬) — 그래야 결과가 문서 순서에 의존한다. }
  for var A := 1 to High(LGroups) do
  begin
    var LPick := LGroups[A];
    var B := A - 1;

    while (B >= 0) and (Length(LGroups[B]) < Length(LPick)) do
    begin
      LGroups[B + 1] := LGroups[B];
      Dec(B);
    end;

    LGroups[B + 1] := LPick;
  end;

  { 앞선 묶음이 정한 칸들 — 뒤에 오는 작은 묶음이 여기에 붙는다(<c>LANE_SNAP</c> 참조). }
  var LLanes: TArray<TLane> := nil;

  for var LG := 0 to High(LGroups) do
  begin
    var LMembers := LGroups[LG];
    var I := LMembers[0];
    var LLast := LMembers[High(LMembers)];
    var LBorderCount := Length(LBorders[I]);
    var LTarget: TArray<Integer>;
    SetLength(LTarget, LBorderCount);

    for var K := 0 to LBorderCount - 1 do
    begin
      LTarget[K] := 0;

      { 이 칸이 <b>어느 줄에서도</b> 내용을 담고 있지 않은가 — 순수 가로줄뿐인가. }
      var LAllRule := K > 0;

      for var LIdx in LMembers do
      begin
        var LSeg := LSegments[LIdx][K];
        var LWant := SegmentNeed(LSeg, K = 0);

        if K > 0 then
        begin
          if (FillCharOf(LSeg) = ' ') or (TrimFill(LSeg) <> '') then
          begin
            LAllRule := False;
          end;

          { 앞 테두리가 한 칸을 차지하고 그다음부터 이 토막이다. }
          LWant := LTarget[K - 1] + 1 + LWant;
        end;

        if LWant > LTarget[K] then
        begin
          LTarget[K] := LWant;
        end;
      end;

      { 주의: <b>줄일 근거가 없으면 지금 폭을 지킨다.</b> 가로줄 토막은 요구하는 칸이 0 이라,
        <b>묶음 전체가 가로줄뿐</b>이면 기준이 최소값으로 떨어져 <c>┌────┐</c> 가 <c>┌┐</c> 로
        뭉개진다(실측 2026-09-10: 스스로 그어 준 뚜껑끼리 한 묶음이 되면서 드러났다).
        내용이 든 줄이 하나라도 있으면 그쪽이 기준이 되므로 여기 걸리지 않는다 —
        너무 넓은 상자를 좁히는 일은 그대로 된다. }
      if LAllRule then
      begin
        for var LIdx in LMembers do
        begin
          var LNow := BorderColumns(ALines[LIdx]);

          if LNow[K] > LTarget[K] then
          begin
            LTarget[K] := LNow[K];
          end;
        end;
      end;

      { 주의: <b>이미 한자리에 선 벽은 옮기지 않는다.</b> 맞추기의 목적은 <b>일치</b>이지 최소
        폭이 아니다. 묶음 안에서 이미 같은 칸에 서 있다면 그 줄들끼리는 이미 맞은 것이고,
        내용에 맞춰 좁히면 <b>다른 묶음과 어긋난다</b> — 레인 그림에서 하위 가지 묶음이
        저희끼리 33칸으로 좁아져 바깥 레인(38칸)에서 떨어져 나갔다(실측 2026-09-11).
        주의: <b>넓히는 쪽은 그대로 둔다</b> — 내용이 더 넓으면 자리를 내주어야 한다. }
      var LCommon := BorderColOf(LSegments[LMembers[0]], K);
      var LAgreed := True;

      for var LIdx in LMembers do
      begin
        if BorderColOf(LSegments[LIdx], K) <> LCommon then
        begin
          LAgreed := False;
        end;
      end;

      if LAgreed and (LCommon > LTarget[K]) then
      begin
        LTarget[K] := LCommon;
      end;

      { 주의: <b>앞선(더 큰) 묶음이 코앞에 세워 둔 칸이 있으면 그리로 붙는다.</b> 어긋남이
        한두 칸일 때만이고, <b>넓히는 쪽으로만</b> 붙는다 — 좁히면 글자가 밀려 나온다.
        주의: <c>LANE_SNAP</c> 을 크게 잡으면 <b>서로 다른 벽이 붙어 버린다</b>. 2 는 「글자 수로
        세다 한두 칸 틀린 것」만 잡을 만큼의 폭이다. }
      for var LLane in LLanes do
      begin
        { 같은 그림인가 — 줄 범위가 겹쳐야 한다(<c>TLane</c> 설명). }
        if (LLane.First > LLast) or (I > LLane.Last) then
        begin
          Continue;
        end;

        if (LLane.Col >= LTarget[K]) and (LLane.Col - LTarget[K] <= LANE_SNAP) then
        begin
          LTarget[K] := LLane.Col;

          Break;
        end;
      end;

      var LNew: TLane;
      LNew.Col := LTarget[K];
      LNew.First := I;
      LNew.Last := LLast;

      LLanes := LLanes + [LNew];
    end;

    { ③ 다시 세운다. }
    for var LIdx in LMembers do
    begin
      var LOut := '';
      var LCol := 0;

      for var K := 0 to LBorderCount - 1 do
      begin
        var LSeg := LSegments[LIdx][K];
        var LFill: Char := ' ';

        if K > 0 then
        begin
          LFill := FillCharOf(LSeg);
          LSeg := TrimFill(LSeg);
        end;

        var LPad := LTarget[K] - (LCol + TextDisplayWidth(LSeg));

        { 주의: <b>줄이지 않는다</b> — 글자를 잘라 내는 것은 맞추기가 아니라 훼손이다.
          그 줄만 튀어나온 채로 두고 뒤따르는 칸이 그만큼 밀린다. }
        if LPad < 0 then
        begin
          LPad := 0;
        end;

        { 주의: <b>이어짐 자리는 원래 칸에 도로 세운다.</b> 상자가 넓어졌다고 <c>┬</c> 까지 밀면
          아래로 내려가던 세로줄과 <b>끊긴다</b> — 그 표시가 있는 까닭이 이어져 있음인데. }
        var LJunc := LJunctions[LIdx][K];

        { 주의: 가로줄과 그 삼거리<b>뿐인</b> 토막에만 쓴다 — 글자가 섞여 있으면 그 글자를 잃는다. }
        var LPureRule := LJunc.Ch <> #0;

        if LPureRule then
        begin
          for var C in LSegments[LIdx][K] do
          begin
            if (C <> LJunc.Ch) and (Pos(C, RULE_CHARS) = 0) then
            begin
              LPureRule := False;
            end;
          end;
        end;

        if (K > 0) and LPureRule then
        begin
          var LBefore := LJunc.Col - LCol;

          if LBefore < 0 then
          begin
            LBefore := 0;
          end;

          var LAfter := LTarget[K] - LCol - LBefore - 1;

          if LAfter < 0 then
          begin
            LAfter := 0;
          end;

          LOut := LOut + StringOfChar(LFill, LBefore) + LJunc.Ch + StringOfChar(LFill, LAfter) +
            LBorders[LIdx][K];
          LCol := LCol + LBefore + 1 + LAfter + 1;

          Continue;
        end;

        LOut := LOut + LSeg + StringOfChar(LFill, LPad) + LBorders[LIdx][K];
        LCol := LCol + TextDisplayWidth(LSeg) + LPad + 1;
      end;

      { 마지막 테두리 뒤의 꼬리 — 뒤쪽 공백은 털어 낸다. }
      LOut := LOut + LSegments[LIdx][LBorderCount].TrimRight;

      if LOut <> ALines[LIdx] then
      begin
        Result[LIdx] := LOut;
      end;
    end;
  end;

  { ③ 묶음으로는 닿지 않는 <b>둘러싼 테두리</b>를 구역별로 모은다(안쪽부터). }
  AlignFrames(Result, 0);

end;

{ 이 토막이 <b>맨 바깥 칸과 칸 사이의 틈</b>인가.
  주의: <b>앞선 테두리 수가 짝수라야 한다</b> — 열린 상자가 하나도 남아 있지 않다는 뜻이다.
    상자는 <c>│…│</c> 로 짝을 이루므로, 홀수 자리는 <b>상자 안</b>이다. 이 검사 하나로
    바깥 테두리에 둘러싸인 그림(대시보드)이 저절로 걸러진다 — 거기서는 맨 앞 세로줄
    하나가 셈을 홀수로 밀어 두어, 어느 자리도 「칸 사이」가 되지 못한다.
  주의: 틈은 <b>공백뿐</b>이거나 <b>두 칸 이하</b>다. 칸반의 <c>→</c> 처럼 화살표 하나가
    들어앉는 자리를 살리려는 것이다. 넓은 공백은 <b>빈 칸</b>일 수 있으나 그것은 홀수
    자리라 위 검사에서 이미 갈린다. }
function IsColumnGap(const ASegment: string; ABordersBefore: Integer; AHasMore: Boolean): Boolean;
begin
  Result := False;

  if not AHasMore or (ABordersBefore < 2) or Odd(ABordersBefore) then
  begin
    Exit;
  end;

  var LWidth := TextDisplayWidth(ASegment);

  if LWidth = 0 then
  begin
    Exit;
  end;

  Result := (ASegment.Trim = '') or (LWidth <= 2);
end;

{ 한 줄을 <b>맨 바깥 칸</b>들로 가른다. 칸이 둘 미만이면 False. }
function SplitColumns(const ALine: string; out AParts: TArray<string>; out AGaps: TArray<string>;
  out AIndent: string): Boolean;
begin
  AParts := nil;
  AGaps := nil;
  AIndent := '';

  var LSegments: TArray<string>;
  var LBorders: TArray<Char>;

  SplitByBorders(ALine, LSegments, LBorders);

  if Length(LBorders) < 2 then
  begin
    Exit(False);
  end;

  AIndent := LSegments[0];

  var LPart := '';

  for var K := 0 to High(LBorders) do
  begin
    LPart := LPart + LBorders[K];

    if K = High(LBorders) then
    begin
      Break;
    end;

    var LNext := LSegments[K + 1];

    if IsColumnGap(LNext, K + 1, True) then
    begin
      AParts := AParts + [LPart];
      AGaps := AGaps + [LNext];
      LPart := '';
    end
    else
    begin
      LPart := LPart + LNext;
    end;
  end;

  AParts := AParts + [LPart];

  Result := Length(AParts) >= 2;
end;

function AlignBlock(const ALines: TArray<string>; ADepth: Integer): TArray<string>; forward;

{ 그림이 <b>나란한 칸 여럿</b>이면 칸마다 따로 맞춘 뒤 다시 합친다.
  주의: <b>이것이 없으면 칸반이 맞지 않는다</b>(사용자 실측 2026-09-10). 머리글 줄(세로줄 12)과
    카드 줄(24)과 빈 칸 줄(14)은 세로줄 개수가 달라 서로 다른 묶음이 되고, 각자 제 폭으로
    맞춰져 <b>바깥 기둥이 어긋난다</b>(82·88·83). 칸으로 갈라 놓으면 한 칸 안에서는 개수가
    같은 것끼리 만나고, 칸의 폭은 <b>합칠 때</b> 맞춰지므로 기둥이 선다.
  주의: 칸 수가 줄마다 다르면 이 모델이 아니다 — 그때는 손대지 않고 원래 길로 보낸다. }
function TryColumnAlign(const ALines: TArray<string>; ADepth: Integer;
  out AResult: TArray<string>): Boolean;
begin
  AResult := nil;

  var LCount := Length(ALines);
  var LParts: TArray<TArray<string>>;
  var LGaps: TArray<TArray<string>>;
  var LIndents: TArray<string>;
  var LHas: TArray<Boolean>;

  SetLength(LParts, LCount);
  SetLength(LGaps, LCount);
  SetLength(LIndents, LCount);
  SetLength(LHas, LCount);

  var LColumns := 0;

  for var I := 0 to LCount - 1 do
  begin
    LHas[I] := SplitColumns(ALines[I], LParts[I], LGaps[I], LIndents[I]);

    if not LHas[I] then
    begin
      { 테두리가 있는데도 갈리지 않으면 이 모델이 아니다. }
      if Length(BorderColumns(ALines[I])) > 0 then
      begin
        Exit(False);
      end;

      Continue;
    end;

    if LColumns = 0 then
    begin
      LColumns := Length(LParts[I]);
    end
    else
    if Length(LParts[I]) <> LColumns then
    begin
      Exit(False);
    end;
  end;

  if LColumns < 2 then
  begin
    Exit(False);
  end;

  { 칸마다 따로 맞춘다. }
  var LDone: TArray<TArray<string>>;
  SetLength(LDone, LColumns);

  for var J := 0 to LColumns - 1 do
  begin
    var LSub: TArray<string>;
    SetLength(LSub, LCount);

    for var I := 0 to LCount - 1 do
    begin
      if LHas[I] then
      begin
        LSub[I] := LParts[I][J];
      end;
    end;

    LDone[J] := AlignBlock(LSub, ADepth + 1);
  end;

  { 칸의 폭과 틈의 폭 — 각각 가장 넓은 것에 맞춘다. }
  var LWidth: TArray<Integer>;
  SetLength(LWidth, LColumns);

  var LGapWidth: TArray<Integer>;
  SetLength(LGapWidth, LColumns - 1);

  var LIndentWidth := 0;

  for var I := 0 to LCount - 1 do
  begin
    if not LHas[I] then
    begin
      Continue;
    end;

    if TextDisplayWidth(LIndents[I]) > LIndentWidth then
    begin
      LIndentWidth := TextDisplayWidth(LIndents[I]);
    end;

    for var J := 0 to LColumns - 1 do
    begin
      if TextDisplayWidth(LDone[J][I]) > LWidth[J] then
      begin
        LWidth[J] := TextDisplayWidth(LDone[J][I]);
      end;
    end;

    for var J := 0 to LColumns - 2 do
    begin
      if TextDisplayWidth(LGaps[I][J]) > LGapWidth[J] then
      begin
        LGapWidth[J] := TextDisplayWidth(LGaps[I][J]);
      end;
    end;
  end;

  SetLength(AResult, LCount);

  for var I := 0 to LCount - 1 do
  begin
    if not LHas[I] then
    begin
      AResult[I] := ALines[I].TrimRight;

      Continue;
    end;

    var LOut := StringOfChar(' ', LIndentWidth);

    for var J := 0 to LColumns - 1 do
    begin
      var LText := LDone[J][I];

      LOut := LOut + LText + StringOfChar(' ', LWidth[J] - TextDisplayWidth(LText));

      if J < LColumns - 1 then
      begin
        var LGap := LGaps[I][J];

        LOut := LOut + LGap + StringOfChar(' ', LGapWidth[J] - TextDisplayWidth(LGap));
      end;
    end;

    AResult[I] := LOut.TrimRight;
  end;

  Result := True;
end;

function AlignBlock(const ALines: TArray<string>; ADepth: Integer): TArray<string>;
begin
  { 칸 속의 칸까지가 한계다 — 그보다 깊게 겹치는 그림은 없다. }
  if ADepth < 3 then
  begin
    if TryColumnAlign(ALines, ADepth, Result) then
    begin
      Exit;
    end;
  end;

  Result := AlignPlain(ALines);
end;

function AlignBoxTableLines(const ALines: TArray<string>; out AChanged: Boolean): TArray<string>;
begin
  AChanged := False;
  Result := Copy(ALines);

  if Length(ALines) = 0 then
  begin
    Exit;
  end;

  Result := AlignBlock(ALines, 0);

  { 옆벽만 있는 상자에 위아래 선을 그어 닫는다 — 줄이 늘 수 있어 <b>맨 마지막</b>이다. }
  Result := CloseOpenBoxes(Result);

  if Length(Result) <> Length(ALines) then
  begin
    AChanged := True;

    Exit;
  end;

  for var I := 0 to High(ALines) do
  begin
    if Result[I] <> ALines[I] then
    begin
      AChanged := True;
    end;
  end;
end;

end.
