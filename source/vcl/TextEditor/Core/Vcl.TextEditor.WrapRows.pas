unit Vcl.TextEditor.WrapRows;

// Word wrap: computing break positions and the row range table. Runs without a window or measuring: widths are
//   received as the same character offset array as drawing (the break position and drawing position must come from
//   the same measurement or they drift).

interface

type
  /// <summary>One screen row: which row of which line, and which section within the line.</summary>
  TWrapRow = record
    /// <summary>Text line (0-based).</summary>
    Line: Integer;
    /// <summary>Which row within that line (0 = first row).</summary>
    WrapIndex: Integer;
    /// <summary>Start character position within the line (0-based).</summary>
    Start: Integer;
    /// <summary>Number of characters.</summary>
    Length: Integer;
    /// <summary>Indent of continuation rows (px). 0 for the first row.</summary>
    IndentPx: Integer;
  end;

  /// <summary>Result of splitting one line: splitting the same text under the same measurement conditions (width,
///   font, tabs) always gives the same result, so it is used without measuring again.</summary>
  TWrapLineMeasure = record
    /// <summary>Start character (0-based) of each row from the second. nil = one row.</summary>
    Breaks: TArray<Integer>;
    /// <summary>Indent of continuation rows (px).</summary>
    Indent: Integer;
    /// <summary>Number of view columns per row (tabs expanded).</summary>
    ViewLengths: TArray<Integer>;
    /// <summary>Width per row (px).</summary>
    Widths: TArray<Integer>;
  end;

  /// <summary>The split result kept per line after building the table: the next rebuild recognizes the same line
  ///   without key hashing.</summary>
  /// <remarks>
  ///   The same text instance (string pointer) with the same scale gives the same result. This record holds
  ///   the text, so there are two or more references, and when the line text changes it becomes a new string with a
  ///   different pointer (copy on write).
  /// </remarks>
  PWrapLineSlot = ^TWrapLineSlot;
  TWrapLineSlot = record
    /// <summary>Line text at the time of splitting.</summary>
    Text: string;
    /// <summary>Line scale at the time of splitting.</summary>
    Scale: Single;
    /// <summary>Conceal fingerprint at the time of splitting: filled only when splitting by the width after concealing
///   (<c>TCustomTextEditor.WrapConcealed</c>).</summary>
    Conceal: string;
    /// <summary>Whether another rebuild may reuse the result (what was measured during painting or on a folded header
///   line is not).</summary>
    Reusable: Boolean;
    /// <summary>The split result.</summary>
    Measure: TWrapLineMeasure;
  end;

  /// <summary>Row range table of the whole document.</summary>
  TWrapRows = record
  private
    FFirstRow: TArray<Integer>;
    FRowCountOf: TArray<Integer>;
    FRows: TArray<TWrapRow>;
    procedure Reindex(const AFromLine: Integer);
  public
    /// <summary>Builds the table. The four arrays have as many entries as lines. Hidden (folded) lines have no
///   row.</summary>
    /// <param name="ALineLengths">Character count per line.</param>
    /// <param name="ABreaks">Result of <c>WrapBreaks</c> per line (nil = one row).</param>
    /// <param name="AIndents">Indent of continuation rows per line (px).</param>
    /// <param name="AHidden">Whether each line is hidden.</param>
    procedure Build(const ALineLengths: TArray<Integer>; const ABreaks: TArray<TArray<Integer>>;
      const AIndents: TArray<Integer>; const AHidden: TArray<Boolean>); overload;
    /// <summary>Builds the table from per-line records: line length is the record's text; breaks and indent are the
///   record's split result.</summary>
    /// <param name="ASlots">Record per line. Records of hidden lines are not read.</param>
    /// <param name="AHidden">Whether each line is hidden. Same length as ASlots.</param>
    /// <remarks>Building three arrays per line and passing them made those allocations and reference counts a large
    ///   share of the rebuild cost at 50,000 lines.</remarks>
    procedure Build(const ASlots: TArray<TWrapLineSlot>; const AHidden: TArray<Boolean>); overload;
    /// <summary>First row of a line. For a hidden line, the first row of the next visible line (RowCount if
///   none).</summary>
    function  FirstRowOf(const ALine: Integer): Integer;
    /// <summary>Number of lines the table knows. If lines were inserted or deleted and the table not rebuilt, it
///   differs from the text's line count.</summary>
    function  LineCount: Integer;
    /// <summary>Replaces one line with its new split result. Not called for hidden lines.</summary>
    /// <returns>Change in row count (new - old).</returns>
    function  ReplaceLine(const ALine, ALength: Integer; const ABreaks: TArray<Integer>; const AIndent: Integer): Integer;
    /// <summary>One row.</summary>
    function  Row(const ARow: Integer): TWrapRow;
    /// <summary>Row count of a line. 0 for a hidden line.</summary>
    function  RowCountOf(const ALine: Integer): Integer;
    /// <summary>A copy of the row counts per line (0 for hidden lines): it does not change when the table is
///   modified.</summary>
    function  RowCounts: TArray<Integer>;
    /// <summary>The row where a character position in the line lies. On a boundary (end of the preceding row = start of
    ///   the next), the preceding row if <paramref name="APreferEnd"/> is True, otherwise the next.</summary>
    function  RowOf(const ALine, AChar: Integer; const APreferEnd: Boolean): Integer;
    /// <summary>Number of rows.</summary>
    function  RowCount: Integer;
  end;

/// <summary>Computes the break positions of one line (start character of each row from the second, 0-based).</summary>
/// <param name="AText">Line text.</param>
/// <param name="AOffsets">Left X (px) of character i. Length = Length(AText)+1, last = line width.</param>
/// <param name="AMaxWidth">Width limit of the first row (px).</param>
/// <param name="AIndentPx">Indent of continuation rows (px): their limit is AMaxWidth - AIndentPx.</param>
/// <remarks>Breaks after spaces and between Han characters and kana; where there is no break point, by character.
///   Combining characters and surrogate pairs are not split. A row has at least one cluster.</remarks>
function WrapBreaks(const AText: string; const AOffsets: TArray<Integer>; const AMaxWidth, AIndentPx: Integer): TArray<Integer>;
/// <summary>Indent of continuation rows: the width of the leading spaces and tabs. 0 if it exceeds half of the
///   limit.</summary>
function WrapIndent(const AText: string; const AOffsets: TArray<Integer>; const AMaxWidth: Integer): Integer;
/// <summary>Fits the per-line records to the new line count: keeps the first <paramref name="APrefix"/> and the last
///   <paramref name="ASuffix"/> (moving the latter to the new end) and replaces what is between with empty
///   records.</summary>
/// <param name="ASlots">Per-line records. Length is the old line count.</param>
/// <param name="APrefix">Number of lines unchanged from the start.</param>
/// <param name="ASuffix">Number of lines unchanged from the end. APrefix + ASuffix does not exceed the old or new
///   line count.</param>
/// <param name="ANewCount">New line count.</param>
/// <remarks>The tail is moved bit by bit: references are not raised and lowered per record, so it is proportional
///   only to the bytes moved, not to the line count.</remarks>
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
