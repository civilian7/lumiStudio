{ 화살표로 <b>글자 표를 그리는</b> 일의 속셈.

  주의: <b>글자를 「어느 쪽으로 이어지는가」로 되읽는 것</b>이 이 유닛의 전부다. <c>└</c> 는 위와
  오른쪽으로 이어지고 <c>┼</c> 는 넷 다다. 그렇게 풀어 두면 화살표로 지나갈 때 <b>있던 방향에
  가는 방향을 더해</b> 글자를 다시 고르기만 하면 된다 — 교차·합류에서 <c>┼</c>·<c>├</c> 가
  <b>저절로</b> 나온다. 경우를 손으로 나열하면 열한 글자 × 네 방향이 되고, 그 표를 사람이
  옳게 적을 수 없다.

  주의: <b>가는 선만 다룬다</b>(사용자 지시 2026-09-10). 굵은 선·두 줄을 섞으면 <c>━</c> 와 <c>─</c>
  가 만나는 자리의 글자까지 정해야 하는데, 유니코드에 그 조합이 다 있지도 않다.

  주의: <b>칸은 화면 칸이다 — 글자 수가 아니다.</b> 한글은 두 칸이라, 글자 수로 세면 세로줄이
  줄마다 다른 자리에 선다(이 저장소가 되풀이해 겪은 함정 — <see cref="TextEditor.BoxTable"/>). }
unit Vcl.TextEditor.BoxDraw;

interface

{$REGION 'uses'}
uses
  System.Classes;
{$ENDREGION}

type
  /// <summary>선이 이어지는 쪽.</summary>
  TLineDir = (
    sldLeft,
    sldRight,
    sldUp,
    sldDown
  );

  TLineDirs = set of TLineDir;

/// <summary>그 글자가 <b>어느 쪽으로 이어지는가</b>.</summary>
/// <param name="AChar">볼 글자.</param>
/// <returns>이어지는 쪽들. 선 글자가 아니면 빈 집합.</returns>
/// <remarks>주의: 공백도 빈 집합이다 — 「아무 데로도 안 이어짐」이 곧 「선이 없음」이다.</remarks>
function LineDirsOf(AChar: Char): TLineDirs;

/// <summary>그 방향들을 가진 <b>선 글자</b>.</summary>
/// <param name="ADirs">이어질 쪽들.</param>
/// <returns>맞는 글자. 빈 집합이면 공백.</returns>
/// <remarks>
///   주의: 한쪽으로만 이어지는 것은 <b>그 축의 줄</b>로 그린다 — 오른쪽 하나면 <c>─</c> 다.
///   막 그리기 시작한 칸이 그렇다.
/// </remarks>
function LineCharOf(ADirs: TLineDirs): Char;

/// <summary>맞은편 쪽.</summary>
function OppositeDir(ADir: TLineDir): TLineDir;

/// <summary>그 줄의 <b>화면 칸</b> <paramref name="ACol"/> 에 있는 글자.</summary>
/// <param name="ALine">볼 줄.</param>
/// <param name="ACol">화면 칸(0부터).</param>
/// <returns>그 칸의 글자. 줄이 짧거나 넓은 글자 한가운데면 공백.</returns>
function CharAtColumn(const ALine: string; ACol: Integer): Char;

/// <summary>그 줄의 화면 칸 <paramref name="ACol"/> 에 해당하는 <b>글자 자리</b>(1부터).</summary>
/// <param name="ALine">볼 줄.</param>
/// <param name="ACol">화면 칸(0부터).</param>
/// <returns>글자 자리. 줄이 더 짧으면 끝 다음 자리.</returns>
/// <remarks>주의: 캐럿을 옮길 때 쓴다 — 편집기의 <c>TextPosition.Char</c> 가 글자 자리이기 때문이다.</remarks>
function CharIndexAtColumn(const ALine: string; ACol: Integer): Integer;

/// <summary>그 줄의 화면 칸 <paramref name="ACol"/> 에 <paramref name="AChar"/> 를 <b>놓는다</b>.</summary>
/// <param name="ALine">고칠 줄.</param>
/// <param name="ACol">화면 칸(0부터).</param>
/// <param name="AChar">놓을 글자. 공백이면 지우는 것이다.</param>
/// <returns>고친 줄. 뒤쪽 공백은 털어 낸다.</returns>
/// <remarks>
///   주의: <b>끼워 넣지 않고 덮어쓴다</b> — 미는 순간 오른쪽 그림이 통째로 어긋난다.
///   주의: 줄이 짧으면 공백으로 늘린다.
///   주의: <b>넓은 글자 한가운데에 놓으면 그 글자를 공백 둘로 바꾼다.</b> 한글은 두 칸이라
///     반쪽에 선을 그을 수 없다. 통째로 비우면 <b>뒤따르는 칸이 그대로 있는다</b> —
///     한 칸만 지우면 그 줄부터 오른쪽이 전부 한 칸씩 당겨져 그림이 무너진다.
/// </remarks>
function PutAtColumn(const ALine: string; ACol: Integer; AChar: Char): string;

/// <summary><b>이웃이 받쳐 주는</b> 방향만 남긴다.</summary>
/// <param name="ADirs">지금 방향들.</param>
/// <param name="ALeft">왼쪽 이웃 글자.</param>
/// <param name="ARight">오른쪽 이웃 글자.</param>
/// <param name="AUp">위쪽 이웃 글자.</param>
/// <param name="ADown">아래쪽 이웃 글자.</param>
/// <returns>맞은편에서도 이쪽으로 이어진다고 말하는 방향들만.</returns>
/// <remarks>
///   주의: <b>이 걸음이 없으면 모서리가 서지 않는다.</b> <c>─</c> 는 「왼쪽·오른쪽 <u>둘 다</u>」로
///   되읽히므로 — 한쪽으로만 그은 칸을 나타낼 글자가 <b>유니코드에 없다</b> — 오른쪽으로 한 칸
///   긋고 아래로 꺾으면 <c>{좌,우,하}</c> 가 되어 <c>┬</c> 가 나온다. 왼쪽에 아무것도 없으면
///   그 방향을 털어 <c>┌</c> 로 세우는 것이 이 함수다(실측 2026-09-10).
///   주의: <b>지우기도 이것으로 완성된다</b> — 방향을 뺀 뒤 남은 것이 허공을 가리키면 함께 사라진다.
/// </remarks>
function SupportedDirs(ADirs: TLineDirs; ALeft, ARight, AUp, ADown: Char): TLineDirs;

/// <summary>그 줄에서 <b>글자 자리</b> <paramref name="AIndex"/> 가 몇째 화면 칸인가.</summary>
/// <param name="ALine">볼 줄.</param>
/// <param name="AIndex">글자 자리(1부터).</param>
/// <returns>화면 칸(0부터).</returns>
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
