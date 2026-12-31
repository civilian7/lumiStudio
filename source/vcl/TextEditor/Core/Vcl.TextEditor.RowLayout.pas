unit Vcl.TextEditor.RowLayout;

{$I Vcl.TextEditor.Defines.inc}

(*
  TextEditor.SCRowLayout: vertical layout of view rows (pure, UI independent)
  ==========================================================================
  Accumulates the top pixel of each view row (with folding and word wrap applied) and resolves pixel → row by
  binary search. A view zone (a blank area that is not text) goes between the top of the row it is attached to and
  the text.
  Warning: in the editor the screen Y of a line comes only from this record: do not add view zone heights by hand.
  Warning: row heights are uniform (LineHeight) by default; when per-row heights are given only those rows differ
    (the heading sizes of the live preview). Ask for the row height here only too (RowHeight): guessing it from the
    line height makes the caret and painting drift on large rows.
*)

interface

type
  /// <summary>One view zone attached above a row (height already computed in px).</summary>
  TRowZone = record
    Row: Integer;
    Height: Integer;
    ZoneIndex: Integer;
  end;
  TRowZones = TArray<TRowZone>;

  /// <summary>Scroll anchor: the text line the top row belongs to and the wrapped row number within that
  ///   line.</summary>
  /// <remarks>When the layout is rebuilt, it returns by this rather than by view row: if something above is folded,
  ///   view row numbers shift wholesale and the same row number points to another line.</remarks>
  TScrollAnchor = record
    TextLine: Integer;   // 1-based text line
    WrapRow: Integer;    // which row counting from the first row of that line (0-based)
  end;

  /// <summary>Vertical layout of view rows. Create with <see cref="Build"/> and then query.</summary>
  TRowLayout = record
  private
    FRowCount: Integer;
    FLineHeight: Integer;
    FPastEnd: Integer;
    FHeights: TArray<Integer>;     // text row height per row. Uniform (FLineHeight) if empty
    FTops: TArray<Integer>;        // length RowCount+1. [r] = top of row r including its view zone, [RowCount] = top of the end view zone
    FZoneAbove: TArray<Integer>;   // length RowCount+1. Sum of view zone heights above row r
    FZones: TRowZones;           // ascending Row; same Row in the order added (stable sort)
    function  ClampRow(const ARow: Integer): Integer;
  public
    /// <summary>Builds the layout.</summary>
    /// <param name="ARowCount">Number of view rows (0 or more)</param>
    /// <param name="ALineHeight">Row height px (1 if less than 1)</param>
    /// <param name="AZones">View zones. Row is clamped to 0..ARowCount</param>
    /// <param name="APastEnd">Margin past the end of the document px</param>
    /// <param name="ARowHeights">Text row height per row, px. If empty (default) every row is <c>ALineHeight</c>.
    ///   Rows beyond the array and values less than 1 count as <c>ALineHeight</c>.</param>
    procedure Build(const ARowCount, ALineHeight: Integer; const AZones: TRowZones; const APastEnd: Integer;
      const ARowHeights: TArray<Integer> = nil);
    /// <summary>Whether it was built with per-row heights (whether any row differs from the default height).</summary>
    function  HasRowHeights: Boolean;
    /// <summary>Text row height of row r in px (excluding view zones). The default height if out of range.</summary>
    function  RowHeight(const ARow: Integer): Integer;
    /// <summary>Top px of row r including the view zone above it. r is clamped to 0..RowCount.</summary>
    function  RowTop(const ARow: Integer): Integer;
    /// <summary>Text top px of row r.</summary>
    function  RowTextTop(const ARow: Integer): Integer;
    /// <summary>Sum of view zone heights above row r.</summary>
    function  ZoneHeightAbove(const ARow: Integer): Integer;
    /// <summary>The row that content Y falls on. Inside a view zone, the row the zone is attached to; past the end, the
///   last row.</summary>
    function  RowAtY(const AY: Integer): Integer;
    /// <summary>The view zones above row r (in the order added).</summary>
    function  ZonesAt(const ARow: Integer): TRowZones;
    /// <summary>Total height = rows + all view zones + margin past the end of the document.</summary>
    function  ContentHeight: Integer;
    function  RowCount: Integer;
    function  LineHeight: Integer;
    /// <summary>Gets the text line anchor that a view row belongs to.</summary>
    /// <param name="ACache">Line number cache. [v] (1-based view row) = 1-based text line; [0] is not used. If
    ///   empty, row = text line.</param>
    /// <param name="ARow">0-based view row.</param>
    /// <returns>The text line and the wrapped row number within it.</returns>
    class function AnchorAt(const ACache: array of Integer; const ARow: Integer): TScrollAnchor; static;
    /// <summary>Gets the 0-based view row where the anchor lies.</summary>
    /// <param name="ACache">Line number cache (same shape as for <c>AnchorAt</c>). The line numbers must be in
    ///   non-decreasing order.</param>
    /// <param name="ARowCount">Number of view rows.</param>
    /// <param name="AAnchor">The anchor to return to.</param>
    /// <returns>The wrapped row of that line (the last row of the line if it has shrunk). If the line is hidden, the
    ///   first row of the preceding visible line; if past the end of the document, the first row of the last
    ///   line.</returns>
    class function RowOfAnchor(const ACache: array of Integer; const ARowCount: Integer;
      const AAnchor: TScrollAnchor): Integer; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

class function TRowLayout.AnchorAt(const ACache: array of Integer; const ARow: Integer): TScrollAnchor;
begin
  var LView := Max(ARow, 0) + 1;
  if LView >= Length(ACache) then
  begin
    Result.TextLine := LView;
    Result.WrapRow := 0;
    Exit;
  end;

  Result.TextLine := ACache[LView];
  var LFirst := LView;
  while (LFirst > 1) and (ACache[LFirst - 1] = Result.TextLine) do
  begin
    Dec(LFirst);
  end;

  Result.WrapRow := LView - LFirst;
end;

procedure TRowLayout.Build(const ARowCount, ALineHeight: Integer; const AZones: TRowZones; const APastEnd: Integer;
  const ARowHeights: TArray<Integer>);
begin
  FRowCount := Max(ARowCount, 0);
  FLineHeight := Max(ALineHeight, 1);
  FPastEnd := Max(APastEnd, 0);

  // 주의: 모든 행이 기본 높이면 배열을 들지 않는다 — 균일 배치가 기본 경로이고, 조회도 그쪽이 빠르다.
  FHeights := nil;
  for var I := 0 to Min(High(ARowHeights), FRowCount - 1) do
  begin
    if (ARowHeights[I] >= 1) and (ARowHeights[I] <> FLineHeight) then
    begin
      SetLength(FHeights, FRowCount);
      for var J := 0 to FRowCount - 1 do
      begin
        FHeights[J] := FLineHeight;
        if (J <= High(ARowHeights)) and (ARowHeights[J] >= 1) then
        begin
          FHeights[J] := ARowHeights[J];
        end;

      end;

      Break;
    end;

  end;

  SetLength(FTops, FRowCount + 1);
  SetLength(FZoneAbove, FRowCount + 1);
  for var I := 0 to FRowCount do
  begin
    FZoneAbove[I] := 0;
  end;

  // 안정 정렬 — 같은 행의 뷰 존은 추가 순서대로 그려야 코드렌즈 단추 순서가 흔들리지 않는다.
  // 주의: 행별 계수 정렬(O(RowCount + S))이다. 삽입 정렬은 뷰 존 수의 제곱이라, 추가마다 다시 짓는
  //   호출자(SQL 문장 재스캔·비교 화면의 빗금 수백 개)에서 세제곱으로 불어났다.
  var LStart: TArray<Integer>;
  SetLength(LStart, FRowCount + 2);
  for var I := 0 to High(LStart) do
  begin
    LStart[I] := 0;
  end;

  for var LZone in AZones do
  begin
    Inc(LStart[ClampRow(LZone.Row) + 1]);
  end;

  for var I := 1 to High(LStart) do
  begin
    Inc(LStart[I], LStart[I - 1]);
  end;

  SetLength(FZones, Length(AZones));
  for var LZone in AZones do
  begin
    var LCopy := LZone;
    LCopy.Row := ClampRow(LZone.Row);
    LCopy.Height := Max(LZone.Height, 0);
    FZones[LStart[LCopy.Row]] := LCopy;
    Inc(LStart[LCopy.Row]);
    Inc(FZoneAbove[LCopy.Row], LCopy.Height);
  end;

  var LY := 0;
  for var I := 0 to FRowCount - 1 do
  begin
    FTops[I] := LY;
    Inc(LY, FZoneAbove[I] + RowHeight(I));
  end;

  FTops[FRowCount] := LY;
end;

function TRowLayout.ClampRow(const ARow: Integer): Integer;
begin
  Result := EnsureRange(ARow, 0, FRowCount);
end;

function TRowLayout.ContentHeight: Integer;
begin
  if Length(FTops) = 0 then
  begin
    Exit(0);
  end;

  Result := FTops[FRowCount] + FZoneAbove[FRowCount] + FPastEnd;
end;

function TRowLayout.HasRowHeights: Boolean;
begin
  Result := Length(FHeights) > 0;
end;

function TRowLayout.LineHeight: Integer;
begin
  Result := FLineHeight;
end;

function TRowLayout.RowHeight(const ARow: Integer): Integer;
begin
  if (ARow >= 0) and (ARow < Length(FHeights)) then
  begin
    Exit(FHeights[ARow]);
  end;

  Result := Max(FLineHeight, 1);
end;

function TRowLayout.RowAtY(const AY: Integer): Integer;
begin
  if FRowCount = 0 then
  begin
    Exit(0);
  end;

  // FTops[r] <= AY 인 가장 큰 r(0..RowCount-1)
  var LLow := 0;
  var LHigh := FRowCount - 1;
  Result := 0;
  while LLow <= LHigh do
  begin
    var LMid := (LLow + LHigh) shr 1;
    if FTops[LMid] <= AY then
    begin
      Result := LMid;
      LLow := LMid + 1;
    end
    else
    begin
      LHigh := LMid - 1;
    end;
  end;
end;

function TRowLayout.RowCount: Integer;
begin
  Result := FRowCount;
end;

class function TRowLayout.RowOfAnchor(const ACache: array of Integer; const ARowCount: Integer;
  const AAnchor: TScrollAnchor): Integer;
begin
  if ARowCount <= 0 then
  begin
    Exit(0);
  end;

  var LAnchor := Max(AAnchor.TextLine, 1);
  var LLast := Min(ARowCount, High(ACache));
  if LLast < 1 then
  begin
    Exit(EnsureRange(LAnchor - 1 + Max(AAnchor.WrapRow, 0), 0, ARowCount - 1));
  end;

  // ACache[v] >= LAnchor 인 가장 작은 v(1..LLast). 없으면 LLast + 1.
  var LLow := 1;
  var LHigh := LLast;
  var LFound := LLast + 1;
  while LLow <= LHigh do
  begin
    var LMid := (LLow + LHigh) shr 1;
    if ACache[LMid] >= LAnchor then
    begin
      LFound := LMid;
      LHigh := LMid - 1;
    end
    else
    begin
      LLow := LMid + 1;
    end;
  end;

  if (LFound <= LLast) and (ACache[LFound] = LAnchor) then
  begin
    // 줄 바꿈이 줄어 그 행이 없으면 글줄의 마지막 행에 멈춘다
    var LView := LFound;
    var LWrap := AAnchor.WrapRow;
    while (LWrap > 0) and (LView < LLast) and (ACache[LView + 1] = LAnchor) do
    begin
      Inc(LView);
      Dec(LWrap);
    end;

    Exit(LView - 1);
  end;

  if LFound <= 1 then
  begin
    Exit(0);
  end;

  // 앵커 글줄이 숨었거나(접힘) 문서 끝을 넘었다 — 앞의 보이는 글줄의 첫 행으로 간다
  var LPrev := LFound - 1;
  var LText := ACache[LPrev];
  while (LPrev > 1) and (ACache[LPrev - 1] = LText) do
  begin
    Dec(LPrev);
  end;

  Result := LPrev - 1;
end;

function TRowLayout.RowTextTop(const ARow: Integer): Integer;
begin
  if Length(FTops) = 0 then
  begin
    Exit(0);
  end;

  var LRow := ClampRow(ARow);
  Result := RowTop(LRow) + FZoneAbove[LRow];
end;

function TRowLayout.RowTop(const ARow: Integer): Integer;
begin
  if Length(FTops) = 0 then
  begin
    Exit(0);
  end;

  Result := FTops[ClampRow(ARow)];
end;

function TRowLayout.ZoneHeightAbove(const ARow: Integer): Integer;
begin
  if Length(FZoneAbove) = 0 then
  begin
    Exit(0);
  end;

  Result := FZoneAbove[ClampRow(ARow)];
end;

function TRowLayout.ZonesAt(const ARow: Integer): TRowZones;
begin
  // FZones 는 Row 오름차순이다 — 그 행의 첫 칸을 이진 탐색으로 찾고 그 구간만 복사한다.
  //   그리기가 보이는 행마다 부르므로 전체 순회는 뷰 존 수만큼 매 프레임 곱해진다.
  var LLow := 0;
  var LHigh := High(FZones);
  var LFirst := Length(FZones);
  while LLow <= LHigh do
  begin
    var LMid := (LLow + LHigh) shr 1;
    if FZones[LMid].Row >= ARow then
    begin
      LFirst := LMid;
      LHigh := LMid - 1;
    end
    else
    begin
      LLow := LMid + 1;
    end;
  end;

  var LLast := LFirst;
  while (LLast < Length(FZones)) and (FZones[LLast].Row = ARow) do
  begin
    Inc(LLast);
  end;

  Result := Copy(FZones, LFirst, LLast - LFirst);
end;

end.
