{ The calculation behind drawing tables of characters with the arrow keys.

  Warning: reading characters back as "which way they connect" is all of this unit. <c>└</c> connects up and
  right, and <c>┼</c> all four. Taken apart like that, passing with an arrow only needs adding the direction of
  travel to the existing ones and picking the character again: <c>┼</c> and <c>├</c> come out by
  themselves at crossings and joins. Listing the cases by hand would be eleven characters × four directions, and
  a person cannot write that table correctly.

  Warning: only thin lines are handled. Mixing thick and double lines would require deciding the characters
  where <c>━</c> and <c>─</c> meet, and Unicode does not even have all those combinations.

  Warning: a cell is a screen cell, not a character count. Korean takes two cells, so counting characters
  puts the vertical line in a different place on each line (a trap this repository has hit repeatedly: see
  <see cref="TextEditor.BoxTable"/>). }
unit Vcl.TextEditor.BoxDraw;

interface

{$REGION 'uses'}
uses
  System.Classes;
{$ENDREGION}

type
  /// <summary>Sides a line connects to.</summary>
  TLineDir = (
    sldLeft,
    sldRight,
    sldUp,
    sldDown
  );

  TLineDirs = set of TLineDir;

/// <summary>Which sides a character connects to.</summary>
/// <param name="AChar">Character to look at.</param>
/// <returns>The connected sides. An empty set if it is not a line character.</returns>
/// <remarks>Warning: a space is an empty set too: "connects to nothing" means "no line".</remarks>
function LineDirsOf(AChar: Char): TLineDirs;

/// <summary>The line character that has those directions.</summary>
/// <param name="ADirs">Sides to connect.</param>
/// <returns>The matching character. A space for an empty set.</returns>
/// <remarks>
///   Warning: one connecting to only one side is drawn as the line of that axis: right only gives <c>─</c>.
///   That is how a cell just started looks.
/// </remarks>
function LineCharOf(ADirs: TLineDirs): Char;

/// <summary>The opposite side.</summary>
function OppositeDir(ADir: TLineDir): TLineDir;

/// <summary>The character at screen cell <paramref name="ACol"/> of the line.</summary>
/// <param name="ALine">Line to look at.</param>
/// <param name="ACol">Screen cell (from 0).</param>
/// <returns>The character of that cell. A space if the line is short or it is the middle of a wide
///   character.</returns>
function CharAtColumn(const ALine: string; ACol: Integer): Char;

/// <summary>The character position (from 1) corresponding to screen cell <paramref name="ACol"/> of the
///   line.</summary>
/// <param name="ALine">Line to look at.</param>
/// <param name="ACol">Screen cell (from 0).</param>
/// <returns>Character position. The position after the end if the line is shorter.</returns>
/// <remarks>Warning: used when moving the caret, because the editor's <c>TextPosition.Char</c> is a character
///   position.</remarks>
function CharIndexAtColumn(const ALine: string; ACol: Integer): Integer;

/// <summary>Puts <paramref name="AChar"/> at screen cell <paramref name="ACol"/> of the line.</summary>
/// <param name="ALine">Line to change.</param>
/// <param name="ACol">Screen cell (from 0).</param>
/// <param name="AChar">Character to put. A space means erasing.</param>
/// <returns>The changed line. Trailing spaces are trimmed.</returns>
/// <remarks>
///   Warning: overwrites, does not insert: the moment it pushes, the whole drawing on the right is off.
///   Warning: a short line is padded with spaces.
///   Warning: putting into the middle of a wide character turns it into two spaces. Korean takes two cells, so
///     a line cannot be drawn on half of it. Emptying it whole keeps the following cells where they are:
///     erasing just one cell would pull everything to the right one cell from that line on and break the drawing.
/// </remarks>
function PutAtColumn(const ALine: string; ACol: Integer; AChar: Char): string;

/// <summary>Keeps only the directions that a neighbor supports.</summary>
/// <param name="ADirs">Current directions.</param>
/// <param name="ALeft">Left neighbor character.</param>
/// <param name="ARight">Right neighbor character.</param>
/// <param name="AUp">Upper neighbor character.</param>
/// <param name="ADown">Lower neighbor character.</param>
/// <returns>Only the directions that the opposite side also says connect this way.</returns>
/// <remarks>
///   Warning: without this step corners do not form. <c>─</c> reads back as "left and right <u>both</u>"
///   (Unicode has no character for a cell drawn to one side only), so drawing one cell to the right and
///   turning down gives <c>{left,right,down}</c> and <c>┬</c> comes out. This function drops that direction when
///   there is nothing on the left and makes it <c>┌</c>.
///   Warning: erasing is also completed by this: after removing a direction, what remains pointing into
///   nothing disappears with it.
/// </remarks>
function SupportedDirs(ADirs: TLineDirs; ALeft, ARight, AUp, ADown: Char): TLineDirs;

/// <summary>Which screen cell the character position <paramref name="AIndex"/> of the line is.</summary>
/// <param name="ALine">Line to look at.</param>
/// <param name="AIndex">Character position (from 1).</param>
/// <returns>Screen cell (from 0).</returns>
function ColumnOfCharIndex(const ALine: string; AIndex: Integer): Integer;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Vcl.TextEditor.BoxTable;   { TextDisplayWidth — 화면 칸을 재는 자 }
{$ENDREGION}

const
  { 그리는 글자 열하나 — 방향 집합과 <b>같은 차례</b>로 늘어놓는다.
    주의: 이 표와 <c>DIR_TABLE</c> 은 한 쌍이다. 하나만 고치면 조용히 어긋난다. }
  LINE_CHARS: array[0..10] of Char = (
    '─', '│', '┌', '┐', '└', '┘', '├', '┤', '┬', '┴', '┼'
  );

  DIR_TABLE: array[0..10] of TLineDirs = (
    [sldLeft, sldRight],                        // ─
    [sldUp, sldDown],                           // │
    [sldRight, sldDown],                        // ┌
    [sldLeft, sldDown],                         // ┐
    [sldRight, sldUp],                          // └
    [sldLeft, sldUp],                           // ┘
    [sldUp, sldDown, sldRight],                 // ├
    [sldUp, sldDown, sldLeft],                  // ┤
    [sldLeft, sldRight, sldDown],               // ┬
    [sldLeft, sldRight, sldUp],                 // ┴
    [sldLeft, sldRight, sldUp, sldDown]         // ┼
  );

function LineDirsOf(AChar: Char): TLineDirs;
begin
  Result := [];

  for var I := Low(LINE_CHARS) to High(LINE_CHARS) do
  begin
    if LINE_CHARS[I] = AChar then
    begin
      Exit(DIR_TABLE[I]);
    end;
  end;
end;

function LineCharOf(ADirs: TLineDirs): Char;
begin
  if ADirs = [] then
  begin
    Exit(' ');
  end;

  { 한쪽으로만 이어지는 것은 그 축의 줄이다 — 막 그리기 시작한 칸. }
  if ADirs = [sldLeft] then
  begin
    Exit('─');
  end;

  if ADirs = [sldRight] then
  begin
    Exit('─');
  end;

  if ADirs = [sldUp] then
  begin
    Exit('│');
  end;

  if ADirs = [sldDown] then
  begin
    Exit('│');
  end;

  for var I := Low(DIR_TABLE) to High(DIR_TABLE) do
  begin
    if DIR_TABLE[I] = ADirs then
    begin
      Exit(LINE_CHARS[I]);
    end;
  end;

  Result := ' ';
end;

function SupportedDirs(ADirs: TLineDirs; ALeft, ARight, AUp, ADown: Char): TLineDirs;
begin
  Result := ADirs;

  if not (sldRight in LineDirsOf(ALeft)) then
  begin
    Exclude(Result, sldLeft);
  end;

  if not (sldLeft in LineDirsOf(ARight)) then
  begin
    Exclude(Result, sldRight);
  end;

  if not (sldDown in LineDirsOf(AUp)) then
  begin
    Exclude(Result, sldUp);
  end;

  if not (sldUp in LineDirsOf(ADown)) then
  begin
    Exclude(Result, sldDown);
  end;
end;

function OppositeDir(ADir: TLineDir): TLineDir;
begin
  case ADir of
    sldLeft:
      Result := sldRight;
    sldRight:
      Result := sldLeft;
    sldUp:
      Result := sldDown;
  else
    Result := sldUp;
  end;
end;

function ColumnOfCharIndex(const ALine: string; AIndex: Integer): Integer;
begin
  Result := 0;

  var I := Low(string);

  while (I <= High(ALine)) and (I < AIndex) do
  begin
    Inc(Result, TextDisplayWidth(ALine[I]));
    Inc(I);
  end;

  { 줄보다 뒤를 물으면 그만큼 칸이 더 있는 것으로 친다(공백으로 늘릴 자리다). }
  if AIndex > High(ALine) + 1 then
  begin
    Inc(Result, AIndex - (High(ALine) + 1));
  end;
end;

{ 화면 칸 ACol 을 담고 있는 글자 자리(1부터)와 그 글자가 시작하는 칸을 찾는다.
  없으면 AStart 는 줄 전체 폭, 결과는 High+1. }
function FindCell(const ALine: string; ACol: Integer; out AStart: Integer): Integer;
begin
  var LCol := 0;

  Result := Low(string);
  AStart := 0;

  while Result <= High(ALine) do
  begin
    var LWidth := TextDisplayWidth(ALine[Result]);

    if (ACol >= LCol) and (ACol < LCol + LWidth) then
    begin
      AStart := LCol;

      Exit;
    end;

    Inc(LCol, LWidth);
    Inc(Result);
  end;

  AStart := LCol;
end;

function CharAtColumn(const ALine: string; ACol: Integer): Char;
begin
  Result := ' ';

  if ACol < 0 then
  begin
    Exit;
  end;

  var LStart := 0;
  var LIndex := FindCell(ALine, ACol, LStart);

  if (LIndex > High(ALine)) or (LStart <> ACol) then
  begin
    Exit;
  end;

  { 넓은 글자는 선 글자가 아니다 — 굳이 돌려줘도 방향이 나오지 않는다. }
  if TextDisplayWidth(ALine[LIndex]) <> 1 then
  begin
    Exit;
  end;

  Result := ALine[LIndex];
end;

function CharIndexAtColumn(const ALine: string; ACol: Integer): Integer;
begin
  if ACol <= 0 then
  begin
    Exit(Low(string));
  end;

  var LStart := 0;
  var LIndex := FindCell(ALine, ACol, LStart);

  if LIndex > High(ALine) then
  begin
    { 줄 끝 너머 — 늘어난 만큼 자리도 뒤로 간다. }
    Exit(LIndex + (ACol - LStart));
  end;

  Result := LIndex;
end;

function PutAtColumn(const ALine: string; ACol: Integer; AChar: Char): string;
begin
  Result := ALine;

  if ACol < 0 then
  begin
    Exit;
  end;

  var LStart := 0;
  var LIndex := FindCell(ALine, ACol, LStart);

  { 줄이 짧다 — 그 칸까지 공백으로 늘린 뒤 놓는다. }
  if LIndex > High(ALine) then
  begin
    Result := Result + StringOfChar(' ', ACol - LStart) + AChar;

    Exit(Result.TrimRight);
  end;

  { 넓은 글자에 걸렸다 — 통째로 공백 둘로 바꾸고 그 자리에 놓는다(뒤 칸이 그대로 있는다). }
  if TextDisplayWidth(ALine[LIndex]) <> 1 then
  begin
    var LPair := '  ';

    LPair[Low(string) + (ACol - LStart)] := AChar;

    Result := Copy(ALine, Low(string), LIndex - Low(string)) + LPair +
      Copy(ALine, LIndex + 1, MaxInt);

    Exit(Result.TrimRight);
  end;

  Result[LIndex] := AChar;
  Result := Result.TrimRight;
end;

end.
