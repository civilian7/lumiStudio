unit Vcl.TextEditor.WrapRows;

// 줄 바꿈 — 끊김 위치 계산과 행 구간 표. 창·측정 없이 돈다: 폭은 그리기와 같은 글자 오프셋 배열로 받는다
//   (끊는 자리와 그리는 자리가 같은 측정에서 나와야 어긋나지 않는다).

interface

type
  /// <summary>화면 행 하나 — 어느 줄의 몇 번째 행이며 줄 안의 어느 구간인가.</summary>
  TWrapRow = record
    /// <summary>텍스트 줄(0 기반).</summary>
    Line: Integer;
    /// <summary>그 줄 안에서 몇 번째 행인가(0 = 첫 행).</summary>
    WrapIndex: Integer;
    /// <summary>줄 안 시작 글자 위치(0 기반).</summary>
    Start: Integer;
    /// <summary>글자 수.</summary>
    Length: Integer;
    /// <summary>이어지는 행의 들여쓰기(px). 첫 행은 0.</summary>
    IndentPx: Integer;
  end;

  /// <summary>줄 하나를 나눈 결과 — 같은 글을 같은 측정 조건(폭·글꼴·탭)으로 나누면 늘 같으므로 다시 재지 않고 쓴다.</summary>
  TWrapLineMeasure = record
    /// <summary>둘째 행부터 각 행의 시작 글자(0 기반). nil = 한 행.</summary>
    Breaks: TArray<Integer>;
    /// <summary>이어지는 행 들여쓰기(px).</summary>
    Indent: Integer;
    /// <summary>행마다 뷰 열 수(탭 펼침).</summary>
    ViewLengths: TArray<Integer>;
    /// <summary>행마다 폭(px).</summary>
    Widths: TArray<Integer>;
  end;

  /// <summary>표를 지은 뒤 줄마다 남겨 두는 나눈 결과 — 다음 재구축이 같은 줄을 열쇠 해시 없이 알아본다.</summary>
  /// <remarks>
  ///   같은 글 <b>인스턴스</b>(문자열 포인터)이고 배율이 같으면 같은 결과다. 이 기록이 글을 붙잡고 있어 참조가
  ///   둘 이상이므로, 줄 글이 바뀌면 새 문자열이 되어 포인터가 달라진다(쓰기 시 복사).
  /// </remarks>
  PWrapLineSlot = ^TWrapLineSlot;
  TWrapLineSlot = record
    /// <summary>나눌 때의 줄 글.</summary>
    Text: string;
    /// <summary>나눌 때의 줄 배율.</summary>
    Scale: Single;
    /// <summary>나눌 때의 감춤 지문 — 감춘 뒤의 폭으로 나눌 때만 찬다(<c>TCustomTextEditor.WrapConcealed</c>).</summary>
    Conceal: string;
    /// <summary>다른 재구축이 다시 써도 되는 결과인가(그리기 도중·접힌 머리 줄에서 잰 것은 아니다).</summary>
    Reusable: Boolean;
    /// <summary>나눈 결과.</summary>
    Measure: TWrapLineMeasure;
  end;

  /// <summary>문서 전체의 행 구간 표.</summary>
  TWrapRows = record
  private
    FFirstRow: TArray<Integer>;
    FRowCountOf: TArray<Integer>;
    FRows: TArray<TWrapRow>;
    procedure Reindex(const AFromLine: Integer);
  public
    /// <summary>표를 짓는다. 배열 넷은 줄 수만큼. 숨은 줄(접힘)은 행이 없다.</summary>
    /// <param name="ALineLengths">줄마다 글자 수.</param>
    /// <param name="ABreaks">줄마다 <c>WrapBreaks</c> 결과(nil = 한 행).</param>
    /// <param name="AIndents">줄마다 이어지는 행 들여쓰기(px).</param>
    /// <param name="AHidden">줄마다 숨김 여부.</param>
    procedure Build(const ALineLengths: TArray<Integer>; const ABreaks: TArray<TArray<Integer>>;
      const AIndents: TArray<Integer>; const AHidden: TArray<Boolean>); overload;
    /// <summary>줄별 기록에서 표를 짓는다 — 줄 길이는 기록의 글, 끊김·들여쓰기는 기록의 나눈 결과다.</summary>
    /// <param name="ASlots">줄마다 기록. 숨은 줄의 기록은 읽지 않는다.</param>
    /// <param name="AHidden">줄마다 숨김 여부. 길이는 ASlots 와 같다.</param>
    /// <remarks>줄마다 배열 셋을 따로 만들어 넘기면 그 할당·참조 세기가 5만 줄에서 재구축 비용의 큰 몫이었다.</remarks>
    procedure Build(const ASlots: TArray<TWrapLineSlot>; const AHidden: TArray<Boolean>); overload;
    /// <summary>줄의 첫 행. 숨은 줄이면 다음 보이는 줄의 첫 행(없으면 RowCount).</summary>
    function  FirstRowOf(const ALine: Integer): Integer;
    /// <summary>표가 아는 줄 수. 줄을 넣거나 지운 뒤 표를 다시 짓지 않았으면 글의 줄 수와 다르다.</summary>
    function  LineCount: Integer;
    /// <summary>줄 하나를 다시 나눈 결과로 바꾼다. 숨은 줄에는 부르지 않는다.</summary>
    /// <returns>행 수 변화량(새 - 옛).</returns>
    function  ReplaceLine(const ALine, ALength: Integer; const ABreaks: TArray<Integer>; const AIndent: Integer): Integer;
    /// <summary>행 하나.</summary>
    function  Row(const ARow: Integer): TWrapRow;
    /// <summary>줄의 행 수. 숨은 줄은 0.</summary>
    function  RowCountOf(const ALine: Integer): Integer;
    /// <summary>줄마다 행 수(숨은 줄 0)의 복사본 — 표를 고쳐도 바뀌지 않는다.</summary>
    function  RowCounts: TArray<Integer>;
    /// <summary>줄 안 글자 위치가 놓이는 행. 경계(앞 행 끝 = 다음 행 처음)는 <paramref name="APreferEnd"/> 가
    ///   True 면 앞 행, 아니면 다음 행.</summary>
    function  RowOf(const ALine, AChar: Integer; const APreferEnd: Boolean): Integer;
    /// <summary>행 수.</summary>
    function  RowCount: Integer;
  end;

/// <summary>줄 하나의 끊김 위치(둘째 행부터 각 행의 시작 글자, 0 기반)를 구한다.</summary>
/// <param name="AText">줄 글.</param>
/// <param name="AOffsets">글자 i 의 왼쪽 X(px). 길이 = Length(AText)+1, 마지막 = 줄 폭.</param>
/// <param name="AMaxWidth">첫 행 폭 한도(px).</param>
/// <param name="AIndentPx">이어지는 행 들여쓰기(px) — 그 행 한도는 AMaxWidth - AIndentPx.</param>
/// <remarks>공백 뒤·한자/가나 사이에서 끊고, 끊을 자리가 없으면 글자 단위. 결합 문자·서로게이트 쌍은 쪼개지
///   않는다. 한 행에는 최소 한 클러스터.</remarks>
function WrapBreaks(const AText: string; const AOffsets: TArray<Integer>; const AMaxWidth, AIndentPx: Integer): TArray<Integer>;
/// <summary>이어지는 행 들여쓰기 — 앞 공백·탭의 폭. 한도의 절반을 넘으면 0.</summary>
function WrapIndent(const AText: string; const AOffsets: TArray<Integer>; const AMaxWidth: Integer): Integer;
/// <summary>줄별 기록을 새 줄 수에 맞춘다 — 앞 <paramref name="APrefix"/> 개와 뒤 <paramref name="ASuffix"/> 개는
///   그대로 두고(뒤쪽은 새 끝으로 옮긴다) 그 사이는 빈 기록으로 바꾼다.</summary>
/// <param name="ASlots">줄별 기록. 길이는 옛 줄 수.</param>
/// <param name="APrefix">앞에서부터 그대로인 줄 수.</param>
/// <param name="ASuffix">뒤에서부터 그대로인 줄 수. APrefix + ASuffix 는 옛·새 줄 수를 넘지 않는다.</param>
/// <param name="ANewCount">새 줄 수.</param>
/// <remarks>뒤쪽은 비트째 옮긴다 — 기록마다 참조를 늘렸다 줄이지 않으므로 줄 수가 아니라 옮기는 바이트에만 비례한다.</remarks>
procedure SpliceWrapSlots(var ASlots: TArray<TWrapLineSlot>; const APrefix, ASuffix, ANewCount: Integer);

implementation

{$REGION 'uses'}
uses
  System.Character,
  System.Math;
{$ENDREGION}

// 글자 i(0 기반)에서 끊어도 되는가 — 클러스터 한가운데가 아닌가.
function IsClusterStart(const AText: string; const AIndex: Integer): Boolean;
begin
  if (AIndex <= 0) or (AIndex >= Length(AText)) then
  begin
    Exit(True);
  end;

  var LChar := AText[AIndex + 1];
  if LChar.IsLowSurrogate then
  begin
    Exit(False);
  end;

  Result := not (LChar.GetUnicodeCategory in [TUnicodeCategory.ucNonSpacingMark,
    TUnicodeCategory.ucCombiningMark, TUnicodeCategory.ucEnclosingMark]);
end;

function IsCjk(const AChar: Char): Boolean;
begin
  Result := ((AChar >= #$3040) and (AChar <= #$30FF)) or ((AChar >= #$3400) and (AChar <= #$9FFF));
end;

// 글자 i 앞에서 끊을 기회가 있는가 — 앞이 공백이거나 양쪽이 한자/가나.
function IsBreakOpportunity(const AText: string; const AIndex: Integer): Boolean;
begin
  if (AIndex <= 0) or (AIndex >= Length(AText)) then
  begin
    Exit(False);
  end;

  var LPrev := AText[AIndex];
  var LNext := AText[AIndex + 1];
  Result := ((LPrev = ' ') or (LPrev = #9)) and (LNext <> ' ') and (LNext <> #9);
  if not Result then
  begin
    Result := IsCjk(LPrev) or IsCjk(LNext);
  end;

  Result := Result and IsClusterStart(AText, AIndex);
end;

function WrapBreaks(const AText: string; const AOffsets: TArray<Integer>; const AMaxWidth, AIndentPx: Integer): TArray<Integer>;
begin
  Result := nil;
  var LLength := Length(AText);
  // 줄 앞 들여쓰기 안에서는 끊지 않는다 — 공백만 남은 첫 행이 생긴다.
  var LLead := 0;
  while (LLead < LLength) and ((AText[LLead + 1] = ' ') or (AText[LLead + 1] = #9)) do
  begin
    Inc(LLead);
  end;

  var LStart := 0;
  var LLimit := AMaxWidth;
  while AOffsets[LLength] - AOffsets[LStart] > LLimit do
  begin
    // 한도 안에 드는 가장 먼 끝
    var LEnd := LStart;
    while (LEnd < LLength) and (AOffsets[LEnd + 1] - AOffsets[LStart] <= LLimit) do
    begin
      Inc(LEnd);
    end;

    // 한도 바로 뒤가 공백이면 공백은 한도를 넘어도 앞 행에 매달린다(hanging) — 공백 앞에서 글자를 끊지 않는다.
    while (LEnd < LLength) and ((AText[LEnd + 1] = ' ') or (AText[LEnd + 1] = #9)) do
    begin
      Inc(LEnd);
    end;

    // 매달린 공백이 줄 끝까지 이어지면 남은 글이 모두 이 행에 든다 — 역탐색하면 마지막 낱말이 밀린다.
    if LEnd >= LLength then
    begin
      Break;
    end;

    // 끊을 기회를 뒤에서부터 — 공백은 앞 행에 남기므로 공백 바로 뒤(LEnd)도 기회다
    var LFloor := Max(LStart, LLead);
    var LBreak := LEnd;
    while (LBreak > LFloor) and not IsBreakOpportunity(AText, LBreak) do
    begin
      Dec(LBreak);
    end;

    if LBreak <= LFloor then
    begin
      // 기회가 없다 — 글자 단위. 클러스터 한가운데면 앞으로 물리고, 그래도 0 이면 클러스터 하나를 통째로
      LBreak := LEnd;
      while (LBreak > LStart) and not IsClusterStart(AText, LBreak) do
      begin
        Dec(LBreak);
      end;

      if LBreak <= LStart then
      begin
        LBreak := LStart + 1;
        while (LBreak < LLength) and not IsClusterStart(AText, LBreak) do
        begin
          Inc(LBreak);
        end;

      end;

    end;

    if LBreak >= LLength then
    begin
      Break;
    end;

    Result := Result + [LBreak];
    LStart := LBreak;
    LLimit := Max(AMaxWidth - AIndentPx, 1);
  end;
end;

function WrapIndent(const AText: string; const AOffsets: TArray<Integer>; const AMaxWidth: Integer): Integer;
begin
  var LCount := 0;
  while (LCount < Length(AText)) and ((AText[LCount + 1] = ' ') or (AText[LCount + 1] = #9)) do
  begin
    Inc(LCount);
  end;

  Result := AOffsets[LCount];
  if Result > AMaxWidth div 2 then
  begin
    Result := 0;
  end;
end;

procedure SpliceWrapSlots(var ASlots: TArray<TWrapLineSlot>; const APrefix, ASuffix, ANewCount: Integer);
begin
  var LOldCount := Length(ASlots);
  for var I := APrefix to LOldCount - ASuffix - 1 do
  begin
    ASlots[I] := Default(TWrapLineSlot);
  end;

  if ANewCount = LOldCount then
  begin
    Exit;
  end;

  var LSize := SizeOf(TWrapLineSlot);
  if ANewCount > LOldCount then
  begin
    SetLength(ASlots, ANewCount);
    if ASuffix > 0 then
    begin
      Move(ASlots[LOldCount - ASuffix], ASlots[ANewCount - ASuffix], ASuffix * LSize);
    end;

    // 주의: 옮기고 남은 옛 자리의 비트는 옮겨 간 기록과 같은 참조다 — 해제하면 두 번 해제가 된다. 지우기만 한다.
    if ANewCount - ASuffix > APrefix then
    begin
      FillChar(ASlots[APrefix], (ANewCount - ASuffix - APrefix) * LSize, 0);
    end;

  end
  else
  begin
    if ASuffix > 0 then
    begin
      Move(ASlots[LOldCount - ASuffix], ASlots[ANewCount - ASuffix], ASuffix * LSize);
    end;

    // 잘려 나갈 끝도 옮겨 간 기록의 사본이다 — SetLength 가 해제하지 않게 먼저 지운다.
    FillChar(ASlots[ANewCount], (LOldCount - ANewCount) * LSize, 0);
    SetLength(ASlots, ANewCount);
  end;
end;

{$REGION 'TWrapRows'}
procedure TWrapRows.Build(const ALineLengths: TArray<Integer>; const ABreaks: TArray<TArray<Integer>>;
  const AIndents: TArray<Integer>; const AHidden: TArray<Boolean>);
begin
  var LLineCount := Length(ALineLengths);
  SetLength(FRowCountOf, LLineCount);
  SetLength(FFirstRow, LLineCount);
  var LTotal := 0;
  for var I := 0 to LLineCount - 1 do
  begin
    if AHidden[I] then
    begin
      FRowCountOf[I] := 0;
    end
    else
    begin
      FRowCountOf[I] := Length(ABreaks[I]) + 1;
    end;

    Inc(LTotal, FRowCountOf[I]);
  end;

  SetLength(FRows, LTotal);
  var LRow := 0;
  for var I := 0 to LLineCount - 1 do
  begin
    FFirstRow[I] := LRow;
    if FRowCountOf[I] = 0 then
    begin
      Continue;
    end;

    var LStart := 0;
    for var W := 0 to FRowCountOf[I] - 1 do
    begin
      var LEnd := ALineLengths[I];
      if W < Length(ABreaks[I]) then
      begin
        LEnd := ABreaks[I][W];
      end;

      FRows[LRow].Line := I;
      FRows[LRow].WrapIndex := W;
      FRows[LRow].Start := LStart;
      FRows[LRow].Length := LEnd - LStart;
      FRows[LRow].IndentPx := 0;
      if W > 0 then
      begin
        FRows[LRow].IndentPx := AIndents[I];
      end;

      LStart := LEnd;
      Inc(LRow);
    end;

  end;
end;

procedure TWrapRows.Build(const ASlots: TArray<TWrapLineSlot>; const AHidden: TArray<Boolean>);
begin
  var LLineCount := Length(ASlots);
  SetLength(FRowCountOf, LLineCount);
  SetLength(FFirstRow, LLineCount);
  var LTotal := 0;
  for var I := 0 to LLineCount - 1 do
  begin
    if AHidden[I] then
    begin
      FRowCountOf[I] := 0;
    end
    else
    begin
      FRowCountOf[I] := Length(ASlots[I].Measure.Breaks) + 1;
    end;

    Inc(LTotal, FRowCountOf[I]);
  end;

  SetLength(FRows, LTotal);
  var LRow := 0;
  for var I := 0 to LLineCount - 1 do
  begin
    FFirstRow[I] := LRow;
    var LRowCount := FRowCountOf[I];
    if LRowCount = 0 then
    begin
      Continue;
    end;

    var LSlot: PWrapLineSlot := @ASlots[I];
    var LTarget: ^TWrapRow := @FRows[LRow];
    var LStart := 0;
    for var W := 0 to LRowCount - 1 do
    begin
      var LEnd := Length(LSlot.Text);
      if W < LRowCount - 1 then
      begin
        LEnd := LSlot.Measure.Breaks[W];
      end;

      LTarget.Line := I;
      LTarget.WrapIndex := W;
      LTarget.Start := LStart;
      LTarget.Length := LEnd - LStart;
      LTarget.IndentPx := 0;
      if W > 0 then
      begin
        LTarget.IndentPx := LSlot.Measure.Indent;
      end;

      LStart := LEnd;
      Inc(LTarget);
    end;

    Inc(LRow, LRowCount);
  end;
end;

function TWrapRows.FirstRowOf(const ALine: Integer): Integer;
begin
  if (ALine < 0) or (ALine >= Length(FFirstRow)) then
  begin
    Exit(RowCount);
  end;

  Result := FFirstRow[ALine];
end;

function TWrapRows.LineCount: Integer;
begin
  Result := Length(FRowCountOf);
end;

procedure TWrapRows.Reindex(const AFromLine: Integer);
begin
  var LRow := 0;
  if AFromLine > 0 then
  begin
    LRow := FFirstRow[AFromLine - 1] + FRowCountOf[AFromLine - 1];
  end;

  for var I := AFromLine to High(FFirstRow) do
  begin
    FFirstRow[I] := LRow;
    Inc(LRow, FRowCountOf[I]);
  end;
end;

function TWrapRows.ReplaceLine(const ALine, ALength: Integer; const ABreaks: TArray<Integer>; const AIndent: Integer): Integer;
begin
  var LOldCount := FRowCountOf[ALine];
  var LNewCount := Length(ABreaks) + 1;
  Result := LNewCount - LOldCount;
  var LFirst := FFirstRow[ALine];
  var LNew: TArray<TWrapRow>;
  SetLength(LNew, LNewCount);
  var LStart := 0;
  for var W := 0 to LNewCount - 1 do
  begin
    var LEnd := ALength;
    if W < Length(ABreaks) then
    begin
      LEnd := ABreaks[W];
    end;

    LNew[W].Line := ALine;
    LNew[W].WrapIndex := W;
    LNew[W].Start := LStart;
    LNew[W].Length := LEnd - LStart;
    LNew[W].IndentPx := 0;
    if W > 0 then
    begin
      LNew[W].IndentPx := AIndent;
    end;

    LStart := LEnd;
  end;

  Delete(FRows, LFirst, LOldCount);
  Insert(LNew, FRows, LFirst);
  FRowCountOf[ALine] := LNewCount;
  Reindex(ALine);
end;

function TWrapRows.Row(const ARow: Integer): TWrapRow;
begin
  Result := FRows[ARow];
end;

function TWrapRows.RowCount: Integer;
begin
  Result := Length(FRows);
end;

function TWrapRows.RowCountOf(const ALine: Integer): Integer;
begin
  if (ALine < 0) or (ALine >= Length(FRowCountOf)) then
  begin
    Exit(0);
  end;

  Result := FRowCountOf[ALine];
end;

function TWrapRows.RowCounts: TArray<Integer>;
begin
  // 주의: 참조를 그대로 넘기면 ReplaceLine 이 원소를 고칠 때 받은 쪽 배열도 함께 바뀐다(동적 배열은 원소 대입에 복사하지 않는다).
  Result := Copy(FRowCountOf);
end;

function TWrapRows.RowOf(const ALine, AChar: Integer; const APreferEnd: Boolean): Integer;
begin
  var LFirst := FFirstRow[ALine];
  var LCount := FRowCountOf[ALine];
  Result := LFirst;
  for var W := 0 to LCount - 1 do
  begin
    var LRow := FRows[LFirst + W];
    var LEnd := LRow.Start + LRow.Length;
    var LIsLast := W = LCount - 1;
    if (AChar < LEnd) or LIsLast or (APreferEnd and (AChar = LEnd)) then
    begin
      Exit(LFirst + W);
    end;

  end;
end;
{$ENDREGION}

end.
