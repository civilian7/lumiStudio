unit Vcl.TextBlock;

{ TTextBlock — general rich text block built on TD2DTextLayout (DirectWrite).
  Parses lightweight markup tags (<b> <i> <u> <strike> <sub> <sup> <font color size>) into plain text + format
  runs, and provides font, letter spacing, line spacing, word wrap, alignment, RTL, rotation and height-based line
  splitting queries (how many lines fit, the leading/overflowing substrings, the top of each line, the remaining
  height).
  Coordinates and sizes are 96 DPI logical px, font size is pt, character indexes are 0-based (same as
  TD2DTextLayout). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Vcl.Graphics,
  Vcl.Canvas,
  Vcl.Direct2D;
{$ENDREGION}

type
  /// <summary>Format run from tag parsing — format applied to the range [Start, Start+Length) of the plain
/// text.</summary>
  TTextBlockRun = record
    /// <summary>Start position in the plain text (0-based).</summary>
    Start: Integer;
    /// <summary>Length of the range (UTF-16 code units).</summary>
    Length: Integer;
    /// <summary>Bold (&lt;b&gt;).</summary>
    Bold: Boolean;
    /// <summary>Italic (&lt;i&gt;).</summary>
    Italic: Boolean;
    /// <summary>Underline (&lt;u&gt;).</summary>
    Underline: Boolean;
    /// <summary>Strikethrough (&lt;strike&gt;).</summary>
    Strikeout: Boolean;
    /// <summary>Subscript (&lt;sub&gt;).</summary>
    SubScript: Boolean;
    /// <summary>Superscript (&lt;sup&gt;).</summary>
    SuperScript: Boolean;
    /// <summary>Whether a color was set with &lt;font color&gt;.</summary>
    HasColor: Boolean;
    /// <summary>The color when HasColor=True.</summary>
    Color: TColor;
    /// <summary>Size (pt) set with &lt;font size&gt;. 0 means the default size.</summary>
    SizePt: Single;
  end;

  /// <summary>
  ///   General rich text block based on DirectWrite. It collects the text (+ optional tags) and format state,
  ///   builds a TD2DTextLayout lazily, and provides measuring, line splitting and drawing.
  ///   Shared by places that need "formatted paragraph text", such as report memos, grid cells and hints.
  /// </summary>
  /// <remarks>
  ///   <para>All Set methods and property changes only change state; the actual layout is built once at the time of
  ///   measuring or drawing (lazy build). Coordinates are 96 DPI logical px — zoom must be handled by the caller
  ///   with the canvas transform (PushTransform) so that measuring is stable regardless of scale.</para>
  ///   <para>Warning: first-line paragraph indentation is not provided.</para>
  ///   <para>If it becomes necessary there are two ways, and both change the structure of this class:
  ///   (1) inserting a placeholder character and giving it a width as an inline object — the character indexes
  ///   shift, so <see cref="RangeRects"/>, hit testing and selection all go wrong.
  ///   (2) making a separate layout per paragraph — measuring, drawing and hit testing all have to combine several
  ///   layouts. Either way it is better to pay the price when the need actually arises.</para>
  /// </remarks>
  TTextBlock = class
  private
    FAlignment: TLayoutAlign;
    FCharSpacing: Single;
    FDefaultBaseline: Single;
    FDefaultLineHeight: Single;
    FDirty: Boolean;
    FFontBold: Boolean;
    FFontColor: TColor;
    FFontItalic: Boolean;
    FFontName: string;
    FFontSizePt: Single;
    FFontStrikeout: Boolean;
    FFontUnderline: Boolean;
    FLayout: TD2DTextLayout;
    FLineMetricsCache: TArray<TTextLineMetrics>;
    FLineSpacing: Single;
    FMaxWidth: Single;
    FPlainText: string;
    FRTL: Boolean;
    FRuns: TArray<TTextBlockRun>;
    FSourceText: string;
    FTagsEnabled: Boolean;
    FWordWrap: Boolean;
    function  ContentHeight: Single;
    procedure EnsureLayout;
    function  GetPlainText: string;
    function  IsLayoutValid: Boolean;
    procedure MarkDirty;
    procedure SetAlignment(AValue: TLayoutAlign);
    procedure SetCharSpacing(AValue: Single);
    procedure SetLineSpacing(AValue: Single);
    procedure SetMaxWidth(AValue: Single);
    procedure SetRTL(AValue: Boolean);
    procedure SetTagsEnabled(AValue: Boolean);
    procedure SetText(const AValue: string);
    procedure SetWordWrap(AValue: Boolean);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Total height of the laid out text (px). 0 if there is no text.</summary>
    function  CalcHeight: Single;
    /// <summary>Ink width of the laid out text (px, the widest line). 0 if there is no text.</summary>
    function  CalcWidth: Single;
    /// <summary>Height of one line of the base font (px, without LineSpacing).</summary>
    function  DefaultLineHeight: Single;
    /// <summary>
    ///   Draws the block on the canvas. Horizontal alignment follows the Alignment property (relative to the layout
    ///   box); vertical alignment is computed directly as a y offset from AVAlign (consistent with the line
    ///   splitting calculation).
    /// </summary>
    /// <param name="ACanvas">Target D2D canvas. Must be called after BeginDraw.</param>
    /// <param name="ARect">Rectangle to draw in (logical px).</param>
    /// <param name="AVAlign">Vertical alignment.</param>
    /// <param name="ARotation">Rotation angle (0..359, clockwise). Rotates around the center of the rectangle;
    ///   90/270 swap the width and height of the layout box.</param>
    procedure DrawTo(ACanvas: TCanvasBase; const ARect: TRectF;
      AVAlign: TParaAlign = tpaNear; ARotation: Integer = 0);
    /// <summary>
    ///   Lays out in logical coordinates and zooms only when drawing. The layout is made at the size of
    ///   <c>AOriginalRect</c> (logical px) and placed onto <c>AScaledRect</c> with the canvas transform
    ///   (translation + scale).
    /// </summary>
    /// <param name="ACanvas">Target canvas. Must be called after BeginDraw.</param>
    /// <param name="AOriginalRect">Rectangle used for layout (logical px). Only the size is used.</param>
    /// <param name="AScaledRect">Rectangle actually drawn (device px). Used for the origin and clipping.</param>
    /// <param name="AScaleX">Horizontal scale. 0 or less counts as 1.</param>
    /// <param name="AScaleY">Vertical scale. 0 or less counts as 1.</param>
    /// <param name="AVAlign">Vertical alignment.</param>
    /// <param name="ARotation">Rotation angle (0..359, clockwise).</param>
    /// <param name="AClipped">If True, clips to <c>AScaledRect</c>.</param>
    /// <remarks>
    ///   Warning: the point is to separate the scale of measuring from that of drawing. Laying out in scaled
    ///   coordinates moves the line break positions slightly at every zoom, so the screen and the printout differ.
    ///   Laying out once in logical coordinates breaks at the same places at any magnification. It is also what
    ///   makes page splitting (<see cref="SplitOverflow"/>) work.
    /// </remarks>
    procedure DrawScaled(ACanvas: TCanvasBase; const AOriginalRect, AScaledRect: TRect;
      AScaleX, AScaleY: Single; AVAlign: TParaAlign = tpaNear; ARotation: Integer = 0;
      AClipped: Boolean = False);
    /// <summary>
    ///   Whether any line is broken inside a word. This is the state where the width is too small to hold a word
    ///   whole and it was cut forcibly.
    /// </summary>
    /// <remarks>
    ///   Warning: it is the stop condition of a search that grows the font size to fit the area. Looking only at the
    ///   height, a single short word never exceeds the height and the loop does not come out.
    ///   It is decided with line metrics — if a line that is not the last ends without a newline character and
    ///   neither side of the boundary is a space, it was cut inside a word (when DirectWrite breaks at a word
    ///   boundary it drops the trailing space).
    /// </remarks>
    function  ForcedWordBreak: Boolean;
    /// <summary>Number of lines that fit completely within height AHeight (px).</summary>
    function  FitLineCount(AHeight: Single): Integer;
    /// <summary>Number of laid out lines. 0 if there is no text.</summary>
    function  LineCount: Integer;
    /// <summary>Height of one line (px) = DefaultLineHeight + LineSpacing.</summary>
    function  LineHeight: Single;
    /// <summary>Per-line metrics (TD2DTextLayout.LineMetrics as is).</summary>
    function  LineMetrics: TArray<TTextLineMetrics>;
    /// <summary>Array of the top (px) of each line + the last element is the top "after the last line".</summary>
    function  LineTops: TArray<Single>;
    /// <summary>
    ///   Parses a tagged string into plain text + format runs. Supported tags:
    ///   &lt;b&gt; &lt;i&gt; &lt;u&gt; &lt;strike&gt; &lt;sub&gt; &lt;sup&gt;
    ///   &lt;font color="#RRGGBB"|color name size=N&gt; and their closing tags (case insensitive).
    ///   An unrecognized &lt;… stays as ordinary characters.
    /// </summary>
    /// <param name="ATagged">Source text with tags.</param>
    /// <param name="APlain">Plain text with the tags removed.</param>
    /// <returns>List of format runs for the ranges that differ from the base format.</returns>
    class function ParseTags(const ATagged: string; out APlain: string): TArray<TTextBlockRun>; static;
    /// <summary>Applies the font — Name, Size (pt), Style (fsBold→weight 700), Color.</summary>
    procedure SetFont(AFont: TFont);
    /// <summary>
    ///   Cuts the text at height AHeight (px). AHeadText = the leading part that fits (including newline
    ///   characters), ATailText = the overflowing rest. If everything fits, ATailText is an empty string.
    /// </summary>
    /// <param name="AHeight">Reference height (px).</param>
    /// <param name="AHeadText">The part that fits (plain text).</param>
    /// <param name="ATailText">The part that overflows (plain text).</param>
    /// <param name="ASplitInsideParagraph">True if the cut is in the middle of a paragraph (word wrap boundary),
    ///   False at an explicit line break boundary.</param>
    /// <returns>Number of lines that fit.</returns>
    function  SplitAtHeight(AHeight: Single; out AHeadText, ATailText: string;
      out ASplitInsideParagraph: Boolean): Integer;
    /// <summary>
    ///   Keeps in this block only the leading part that fits within height <c>AHeight</c> and returns the
    ///   overflowing rest. Used to flow into the next page or column.
    /// </summary>
    /// <param name="AHeight">Reference height (px).</param>
    /// <param name="AParaBreak">True if the cut is in the middle of a paragraph (word wrap boundary).</param>
    /// <returns>The overflowing text. If everything fits, an empty string and the block stays as it is.</returns>
    /// <remarks>
    ///   Warning: when cut at a word wrap boundary, one space at the start of the rest is removed — it would push the
    ///   first character of the next page by one cell.
    ///   Warning: in tag mode the cut is made on the plain text, so the format tags are lost.
    /// </remarks>
    function  SplitOverflow(AHeight: Single; out AParaBreak: Boolean): string;
    /// <summary>Returns the plain text with the tags removed (parsing only, independent of state).</summary>
    class function StripTags(const ATagged: string): string; static;
    /// <summary>Height (px) left after filling lines within height AHeight. 0 if not even one line fits.</summary>
    function  UnusedSpace(AHeight: Single): Single;
    /// <summary>Wrap result — the laid out lines joined with CRLF (the newline characters of the source are
/// excluded).</summary>
    function  WrappedText: string;

    /// <summary>Horizontal alignment. tlaJustify is justified.</summary>
    property Alignment: TLayoutAlign read FAlignment write SetAlignment;
    /// <summary>Letter spacing (px). Added after each character.</summary>
    property CharSpacing: Single read FCharSpacing write SetCharSpacing;
    /// <summary>Value added to the line spacing (px). Line height = font default line height + this value.</summary>
    property LineSpacing: Single read FLineSpacing write SetLineSpacing;
    /// <summary>Width for wrapping and alignment (px). 0 or less means unlimited (no wrapping).</summary>
    property MaxWidth: Single read FMaxWidth write SetMaxWidth;
    /// <summary>Plain text with tags removed (the source as is if TagsEnabled=False).</summary>
    property PlainText: string read GetPlainText;
    /// <summary>RTL (right to left) reading direction.</summary>
    property RTL: Boolean read FRTL write SetRTL;
    /// <summary>Whether to interpret tags. If False, the source is laid out as plain text.</summary>
    property TagsEnabled: Boolean read FTagsEnabled write SetTagsEnabled;
    /// <summary>Source text (may contain tags). Line breaks are CRLF.</summary>
    property Text: string read FSourceText write SetText;
    /// <summary>Whether to word wrap (effective only when MaxWidth &gt; 0).</summary>
    property WordWrap: Boolean read FWordWrap write SetWordWrap;
  end;

implementation

{$REGION 'uses'}
uses
  System.UITypes,
  System.Math,
  System.Log;
{$ENDREGION}

const
  // 96DPI 논리 px 기준 "사실상 무제한" 폭·높이 (DWrite maxWidth/maxHeight 로 사용)
  TB_UNBOUNDED = 1E6;
  // 줄 맞춤 판정 허용 오차(px) — 부동소수 누적 오차로 마지막 줄이 밀려나는 것을 막는다
  TB_FIT_EPSILON = 0.5;
  // sub/sup 크기 근사 배율
  TB_SUBSUP_SCALE = 0.7;

{$REGION 'TTextBlock'}
constructor TTextBlock.Create;
begin
  inherited Create;
  FFontName := 'Segoe UI';
  FFontSizePt := 9;
  FFontColor := clWindowText;
  FDirty := True;
end;

destructor TTextBlock.Destroy;
begin
  FreeAndNil(FLayout);
  inherited;
end;

function TTextBlock.CalcHeight: Single;
begin
  EnsureLayout;
  Result := 0;
  if (FPlainText = '') or not IsLayoutValid then
  begin
    Exit;
  end;

  // 레이아웃 전체 높이가 아니라 유효 줄 메트릭 기반 — 꼬리 줄바꿈이 만든 빈 줄을 세지 않는다
  Result := ContentHeight;
end;

function TTextBlock.ContentHeight: Single;
begin
  Result := 0;
  if Length(FLineMetricsCache) = 0 then
  begin
    Exit;
  end;

  var LLast := FLineMetricsCache[High(FLineMetricsCache)];
  Result := LLast.Top + LLast.Height;
end;

function TTextBlock.CalcWidth: Single;
begin
  EnsureLayout;
  Result := 0;
  if (FPlainText = '') or not IsLayoutValid then
  begin
    Exit;
  end;

  Result := FLayout.Size.cx;
end;

function TTextBlock.DefaultLineHeight: Single;
begin
  EnsureLayout;
  Result := FDefaultLineHeight;
end;

procedure TTextBlock.DrawScaled(ACanvas: TCanvasBase;
  const AOriginalRect, AScaledRect: TRect; AScaleX, AScaleY: Single;
  AVAlign: TParaAlign; ARotation: Integer; AClipped: Boolean);
begin
  if ACanvas = nil then
  begin
    Exit;
  end;

  var LScaleX := AScaleX;
  if LScaleX <= 0 then
  begin
    LScaleX := 1;
  end;

  var LScaleY := AScaleY;
  if LScaleY <= 0 then
  begin
    LScaleY := 1;
  end;

  if AClipped then
  begin
    ACanvas.PushClip(AScaledRect);
  end;

  try
    ACanvas.TranslateBy(AScaledRect.Left, AScaledRect.Top);
    try
      ACanvas.ScaleBy(LScaleX, LScaleY);
      try
        DrawTo(ACanvas, TRectF.Create(0, 0,
          AOriginalRect.Right - AOriginalRect.Left,
          AOriginalRect.Bottom - AOriginalRect.Top), AVAlign, ARotation);
      finally
        ACanvas.PopTransform;
      end;
    finally
      ACanvas.PopTransform;
    end;
  finally
    if AClipped then
    begin
      ACanvas.PopClip;
    end;
  end;
end;

procedure TTextBlock.DrawTo(ACanvas: TCanvasBase; const ARect: TRectF;
  AVAlign: TParaAlign; ARotation: Integer);
begin
  EnsureLayout;
  if (ACanvas = nil) or (FPlainText = '') or not IsLayoutValid then
  begin
    Exit;
  end;

  var LRot := ((ARotation mod 360) + 360) mod 360;
  var LSwap := (LRot = 90) or (LRot = 270);

  // 레이아웃 박스 크기 — 90/270 회전은 가로·세로를 스왑해 회전 후 사각형에 맞춘다
  var LBoxW := ARect.Width;
  var LBoxH := ARect.Height;
  if LSwap then
  begin
    LBoxW := ARect.Height;
    LBoxH := ARect.Width;
  end;

  // MaxWidth 미지정이면 그리는 동안만 박스 폭을 정렬 기준으로 준다(랩은 꺼져 있어 재랩 없음)
  var LTempBox := FMaxWidth <= 0;
  if LTempBox then
  begin
    FLayout.SetMaxSize(LBoxW, TB_UNBOUNDED);
  end;

  try
    // 세로 정렬 — SetParaAlignment 대신 y 오프셋 직접 계산(줄 분할 계산과 일관)
    var LOffsetY: Single := 0;
    var LContentH := ContentHeight;
    case AVAlign of
      tpaCenter:
      begin
        LOffsetY := (LBoxH - LContentH) / 2;
      end;

      tpaFar:
      begin
        LOffsetY := LBoxH - LContentH;
      end;
    end;

    var LColor := TColorArgb.FromColor(FFontColor);
    if LRot = 0 then
    begin
      FLayout.DrawTo(ACanvas, ARect.Left, ARect.Top + LOffsetY, LColor);
    end
    else
    begin
      // 사각형 중심 기준 회전 — 박스를 중심에 맞춰 놓고 돌린다(0/180 은 원래 자리와 일치)
      var LCX := (ARect.Left + ARect.Right) / 2;
      var LCY := (ARect.Top + ARect.Bottom) / 2;
      ACanvas.RotateAround(Round(LCX), Round(LCY), LRot);
      try
        FLayout.DrawTo(ACanvas, LCX - LBoxW / 2, LCY - LBoxH / 2 + LOffsetY, LColor);
      finally
        ACanvas.PopTransform;
      end;
    end;
  finally
    if LTempBox then
    begin
      FLayout.SetMaxSize(TB_UNBOUNDED, TB_UNBOUNDED);
    end;
  end;
end;

procedure TTextBlock.EnsureLayout;
begin
  if not FDirty then
  begin
    Exit;
  end;

  FDirty := False;
  FreeAndNil(FLayout);
  FLineMetricsCache := nil;
  FRuns := nil;

  if FTagsEnabled then
  begin
    FRuns := ParseTags(FSourceText, FPlainText);
  end
  else
  begin
    FPlainText := FSourceText;
  end;

  var LWeight := 400;
  if FFontBold then
  begin
    LWeight := 700;
  end;

  FLayout := TD2DTextLayout.Create(FPlainText, FFontName, FFontSizePt, LWeight, FFontItalic);
  if not FLayout.IsValid then
  begin
    if FPlainText <> '' then
    begin
      TLog.Instance.Warn(Format('TTextBlock: 레이아웃 생성 실패(%s %.1fpt, %d자)',
        [FFontName, FFontSizePt, Length(FPlainText)]), 'D2D');
    end;

    Exit;
  end;

  // 기본 폰트 한 줄 높이 프로브 — 행간 가산과 LineHeight 질의의 기준
  var LProbe := TD2DTextLayout.Create('Ag', FFontName, FFontSizePt, LWeight, FFontItalic);
  try
    var LProbeMetrics := LProbe.LineMetrics;
    if Length(LProbeMetrics) > 0 then
    begin
      FDefaultLineHeight := LProbeMetrics[0].Height;
      FDefaultBaseline := LProbeMetrics[0].Baseline;
    end
    else
    begin
      // DWrite 프로브 실패 시 폰트 크기 기반 근사
      FDefaultLineHeight := FFontSizePt * 96 / 72 * 1.2;
      FDefaultBaseline := FDefaultLineHeight * 0.8;
    end;
  finally
    LProbe.Free;
  end;

  // 기본 서식(전체 구간) — 밑줄·취소선
  if FFontUnderline then
  begin
    FLayout.SetRunUnderline(0, Length(FPlainText), True);
  end;

  if FFontStrikeout then
  begin
    FLayout.SetRunStrikeout(0, Length(FPlainText), True);
  end;

  // 태그 런 적용
  for var I := 0 to High(FRuns) do
  begin
    var LRun := FRuns[I];
    var LSizePt := FFontSizePt;
    if LRun.SizePt > 0 then
    begin
      LSizePt := LRun.SizePt;
    end;

    if LRun.SubScript or LRun.SuperScript then
    begin
      // TODO: 베이스라인 이동(위/아래 첨자 위치) 미구현 — 크기 축소로만 근사
      LSizePt := LSizePt * TB_SUBSUP_SCALE;
    end;

    var LRunWeight := LWeight;
    if LRun.Bold then
    begin
      LRunWeight := 700;
    end;

    var LRunItalic := FFontItalic or LRun.Italic;
    if (LSizePt <> FFontSizePt) or (LRunWeight <> LWeight) or (LRunItalic <> FFontItalic) then
    begin
      FLayout.SetRunFont(LRun.Start, LRun.Length, '', LSizePt, LRunWeight, LRunItalic);
    end;

    if LRun.Underline then
    begin
      FLayout.SetRunUnderline(LRun.Start, LRun.Length, True);
    end;

    if LRun.Strikeout then
    begin
      FLayout.SetRunStrikeout(LRun.Start, LRun.Length, True);
    end;

    if LRun.HasColor then
    begin
      FLayout.SetRunColor(LRun.Start, LRun.Length, TColorArgb.FromColor(LRun.Color));
    end;
  end;

  // 자간·행간
  if FCharSpacing <> 0 then
  begin
    FLayout.SetCharacterSpacing(0, FCharSpacing);
  end;

  if FLineSpacing <> 0 then
  begin
    FLayout.SetLineSpacing(Max(1, FDefaultLineHeight + FLineSpacing), FDefaultBaseline);
  end;

  // 박스·랩·정렬
  var LBoxW: Single := TB_UNBOUNDED;
  if FMaxWidth > 0 then
  begin
    LBoxW := FMaxWidth;
  end;

  FLayout.SetMaxSize(LBoxW, TB_UNBOUNDED);
  FLayout.SetWordWrap(FWordWrap and (FMaxWidth > 0));
  FLayout.SetAlignment(FAlignment);
  FLayout.SetRTL(FRTL);

  FLineMetricsCache := FLayout.LineMetrics;

  // 주의: 꼬리 줄바꿈(CRLF 로 끝나는 텍스트)이 DWrite 에 빈 마지막 줄을 만든다 — 기존 GDI 엔진의
  // 줄 목록에는 이 유령 줄이 없으므로, 길이 0 인 마지막 줄은 메트릭에서 걸러 계약을 맞춘다
  var LCount := Length(FLineMetricsCache);
  if (LCount > 1) and (FLineMetricsCache[LCount - 1].TextLength = 0) then
  begin
    SetLength(FLineMetricsCache, LCount - 1);
  end;
end;

function TTextBlock.ForcedWordBreak: Boolean;
begin
  Result := False;
  EnsureLayout;
  if not IsLayoutValid then
  begin
    Exit;
  end;

  var LLines := LineMetrics;
  for var I := 0 to High(LLines) - 1 do
  begin
    if LLines[I].NewlineLength > 0 then
    begin
      Continue;
    end;

    { 문자열은 1-based, TextStart 는 0-based 다. }
    var LEnd := LLines[I].TextStart + LLines[I].TextLength;
    if (LEnd < 1) or (LEnd >= Length(FPlainText) + 1) then
    begin
      Continue;
    end;

    var LLast := FPlainText[LEnd];
    var LNext := FPlainText[LEnd + 1];
    if (LLast > ' ') and (LNext > ' ') then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

function TTextBlock.FitLineCount(AHeight: Single): Integer;
begin
  EnsureLayout;
  Result := 0;
  if FPlainText = '' then
  begin
    Exit;
  end;

  for var I := 0 to High(FLineMetricsCache) do
  begin
    if FLineMetricsCache[I].Top + FLineMetricsCache[I].Height <= AHeight + TB_FIT_EPSILON then
    begin
      Inc(Result);
    end
    else
    begin
      Break;
    end;
  end;
end;

function TTextBlock.GetPlainText: string;
begin
  EnsureLayout;
  Result := FPlainText;
end;

function TTextBlock.IsLayoutValid: Boolean;
begin
  Result := Assigned(FLayout) and FLayout.IsValid;
end;

function TTextBlock.LineCount: Integer;
begin
  EnsureLayout;
  Result := 0;
  if FPlainText = '' then
  begin
    Exit;
  end;

  Result := Length(FLineMetricsCache);
end;

function TTextBlock.LineHeight: Single;
begin
  EnsureLayout;
  Result := FDefaultLineHeight + FLineSpacing;
end;

function TTextBlock.LineMetrics: TArray<TTextLineMetrics>;
begin
  EnsureLayout;
  Result := FLineMetricsCache;
end;

function TTextBlock.LineTops: TArray<Single>;
begin
  EnsureLayout;
  if (FPlainText = '') or (Length(FLineMetricsCache) = 0) then
  begin
    Result := [0];
    Exit;
  end;

  var LCount := Length(FLineMetricsCache);
  SetLength(Result, LCount + 1);
  for var I := 0 to LCount - 1 do
  begin
    Result[I] := FLineMetricsCache[I].Top;
  end;

  // 마지막 원소 — "마지막 줄 다음" 의 top
  Result[LCount] := FLineMetricsCache[LCount - 1].Top + FLineMetricsCache[LCount - 1].Height;
end;

procedure TTextBlock.MarkDirty;
begin
  FDirty := True;
end;

class function TTextBlock.ParseTags(const ATagged: string; out APlain: string): TArray<TTextBlockRun>;
type
  TTagState = record
    Bold: Boolean;
    Italic: Boolean;
    Underline: Boolean;
    Strikeout: Boolean;
    SubScript: Boolean;
    SuperScript: Boolean;
    HasColor: Boolean;
    Color: TColor;
    SizePt: Single;
  end;
  TFontFrame = record
    HasColor: Boolean;
    Color: TColor;
    SizePt: Single;
  end;
var
  // 중첩 루틴이 공유하는 상태 — 클로저가 아니라 중첩 스코프 접근이므로 var 블록으로 둔다
  LState: TTagState;
  LRuns: TArray<TTextBlockRun>;
  LPlain: TStringBuilder;
  LSegStart: Integer;
  LFontStack: TArray<TFontFrame>;

  function IsDefaultState: Boolean;
  begin
    Result := not (LState.Bold or LState.Italic or LState.Underline or LState.Strikeout or
      LState.SubScript or LState.SuperScript or LState.HasColor) and (LState.SizePt = 0);
  end;

  // 현재 서식 구간을 닫는다 — 기본 서식과 다를 때만 런으로 남긴다
  procedure Flush;
  begin
    if (LPlain.Length > LSegStart) and not IsDefaultState then
    begin
      var LRun: TTextBlockRun;
      LRun.Start := LSegStart;
      LRun.Length := LPlain.Length - LSegStart;
      LRun.Bold := LState.Bold;
      LRun.Italic := LState.Italic;
      LRun.Underline := LState.Underline;
      LRun.Strikeout := LState.Strikeout;
      LRun.SubScript := LState.SubScript;
      LRun.SuperScript := LState.SuperScript;
      LRun.HasColor := LState.HasColor;
      LRun.Color := LState.Color;
      LRun.SizePt := LState.SizePt;
      LRuns := LRuns + [LRun];
    end;

    LSegStart := LPlain.Length;
  end;

  // 'font color="#RRGGBB" size=12' 형태의 속성 파싱
  procedure ParseFontAttrs(const AInner: string);
  begin
    var LLower := LowerCase(AInner);

    var LPos := Pos('color', LLower);
    if LPos > 0 then
    begin
      var LIdx := LPos + 5;
      while (LIdx <= Length(AInner)) and CharInSet(AInner[LIdx], [' ', '=']) do
      begin
        Inc(LIdx);
      end;

      var LStart := LIdx;
      while (LIdx <= Length(AInner)) and not CharInSet(AInner[LIdx], [' ']) do
      begin
        Inc(LIdx);
      end;

      var LValue := Copy(AInner, LStart, LIdx - LStart);
      // 큰따옴표·작은따옴표 둘 다 HTML 의 따옴표다.
      if (Length(LValue) >= 2) and CharInSet(LValue[1], ['"', '''']) and (LValue[Length(LValue)] = LValue[1]) then
      begin
        LValue := Copy(LValue, 2, Length(LValue) - 2);
      end;

      if LValue <> '' then
      begin
        if LValue[1] = '#' then
        begin
          // HTML #RRGGBB → TColor($00BBGGRR). 짧은 표기 #RGB 는 자리마다 두 번 써서 늘린다(#F00 → #FF0000).
          var LHex := Copy(LValue, 2, MaxInt);
          if Length(LHex) = 3 then
          begin
            LHex := LHex[1] + LHex[1] + LHex[2] + LHex[2] + LHex[3] + LHex[3];
          end;

          var LRgb := -1;
          if Length(LHex) = 6 then
          begin
            LRgb := StrToIntDef('$' + LHex, -1);
          end;
          if LRgb >= 0 then
          begin
            LState.Color := TColor(((LRgb and $FF0000) shr 16) or (LRgb and $00FF00) or
              ((LRgb and $0000FF) shl 16));
            LState.HasColor := True;
          end;
        end
        else
        begin
          var LNamed: Integer;
          if IdentToColor('cl' + LValue, LNamed) then
          begin
            LState.Color := TColor(LNamed);
            LState.HasColor := True;
          end;
        end;
      end;
    end;

    LPos := Pos('size', LLower);
    if LPos > 0 then
    begin
      var LIdx := LPos + 4;
      while (LIdx <= Length(AInner)) and CharInSet(AInner[LIdx], [' ', '=', '"']) do
      begin
        Inc(LIdx);
      end;

      var LStart := LIdx;
      while (LIdx <= Length(AInner)) and CharInSet(AInner[LIdx], ['0'..'9', '.']) do
      begin
        Inc(LIdx);
      end;

      var LSize := StrToFloatDef(Copy(AInner, LStart, LIdx - LStart), 0,
        TFormatSettings.Invariant);
      if LSize > 0 then
      begin
        LState.SizePt := LSize;
      end;
    end;
  end;

begin
  Result := nil;
  APlain := '';
  LRuns := nil;
  LFontStack := nil;
  LSegStart := 0;
  FillChar(LState, SizeOf(LState), 0);

  LPlain := TStringBuilder.Create;
  try
    var LLen := Length(ATagged);
    var LIndex := 1;
    while LIndex <= LLen do
    begin
      if ATagged[LIndex] <> '<' then
      begin
        LPlain.Append(ATagged[LIndex]);
        Inc(LIndex);
        Continue;
      end;

      // '<' — 태그 후보. 닫는 '>' 를 찾아 본다
      var LClose := LIndex + 1;
      while (LClose <= LLen) and (ATagged[LClose] <> '>') do
      begin
        Inc(LClose);
      end;

      var LHandled := False;
      if LClose <= LLen then
      begin
        var LInner := Trim(Copy(ATagged, LIndex + 1, LClose - LIndex - 1));
        var LKey := LowerCase(LInner);
        LHandled := True;
        if LKey = 'b' then
        begin
          Flush;
          LState.Bold := True;
        end
        else
        if LKey = 'i' then
        begin
          Flush;
          LState.Italic := True;
        end
        else
        if LKey = 'u' then
        begin
          Flush;
          LState.Underline := True;
        end
        else
        if LKey = 'strike' then
        begin
          Flush;
          LState.Strikeout := True;
        end
        else
        if LKey = 'sub' then
        begin
          Flush;
          LState.SubScript := True;
          LState.SuperScript := False;
        end
        else
        if LKey = 'sup' then
        begin
          Flush;
          LState.SuperScript := True;
          LState.SubScript := False;
        end
        else
        if LKey = '/b' then
        begin
          Flush;
          LState.Bold := False;
        end
        else
        if LKey = '/i' then
        begin
          Flush;
          LState.Italic := False;
        end
        else
        if LKey = '/u' then
        begin
          Flush;
          LState.Underline := False;
        end
        else
        if LKey = '/strike' then
        begin
          Flush;
          LState.Strikeout := False;
        end
        else
        if (LKey = '/sub') or (LKey = '/sup') then
        begin
          Flush;
          LState.SubScript := False;
          LState.SuperScript := False;
        end
        else
        if (LKey = 'font') or (Pos('font ', LKey) = 1) then
        begin
          Flush;
          // 현재 색·크기를 쌓아 두고(</font> 에서 복원) 새 속성 적용
          var LFrame: TFontFrame;
          LFrame.HasColor := LState.HasColor;
          LFrame.Color := LState.Color;
          LFrame.SizePt := LState.SizePt;
          LFontStack := LFontStack + [LFrame];
          ParseFontAttrs(LInner);
        end
        else
        if LKey = '/font' then
        begin
          Flush;
          if Length(LFontStack) > 0 then
          begin
            var LTop := LFontStack[High(LFontStack)];
            LState.HasColor := LTop.HasColor;
            LState.Color := LTop.Color;
            LState.SizePt := LTop.SizePt;
            SetLength(LFontStack, Length(LFontStack) - 1);
          end
          else
          begin
            LState.HasColor := False;
            LState.SizePt := 0;
          end;
        end
        else
        begin
          LHandled := False;
        end;
      end;

      if LHandled then
      begin
        LIndex := LClose + 1;
      end
      else
      begin
        // 태그가 아니다 — '<' 를 일반 문자로 취급
        LPlain.Append('<');
        Inc(LIndex);
      end;
    end;

    Flush;
    APlain := LPlain.ToString;
  finally
    LPlain.Free;
  end;

  Result := LRuns;
end;

procedure TTextBlock.SetAlignment(AValue: TLayoutAlign);
begin
  if FAlignment <> AValue then
  begin
    FAlignment := AValue;
    MarkDirty;
  end;
end;

procedure TTextBlock.SetCharSpacing(AValue: Single);
begin
  if FCharSpacing <> AValue then
  begin
    FCharSpacing := AValue;
    MarkDirty;
  end;
end;

procedure TTextBlock.SetFont(AFont: TFont);
begin
  if AFont = nil then
  begin
    Exit;
  end;

  FFontName := AFont.Name;
  FFontSizePt := AFont.Size;
  FFontBold := fsBold in AFont.Style;
  FFontItalic := fsItalic in AFont.Style;
  FFontUnderline := fsUnderline in AFont.Style;
  FFontStrikeout := fsStrikeOut in AFont.Style;
  FFontColor := AFont.Color;
  MarkDirty;
end;

procedure TTextBlock.SetLineSpacing(AValue: Single);
begin
  if FLineSpacing <> AValue then
  begin
    FLineSpacing := AValue;
    MarkDirty;
  end;
end;

procedure TTextBlock.SetMaxWidth(AValue: Single);
begin
  if FMaxWidth <> AValue then
  begin
    FMaxWidth := AValue;
    MarkDirty;
  end;
end;

procedure TTextBlock.SetRTL(AValue: Boolean);
begin
  if FRTL <> AValue then
  begin
    FRTL := AValue;
    MarkDirty;
  end;
end;

procedure TTextBlock.SetTagsEnabled(AValue: Boolean);
begin
  if FTagsEnabled <> AValue then
  begin
    FTagsEnabled := AValue;
    MarkDirty;
  end;
end;

procedure TTextBlock.SetText(const AValue: string);
begin
  if FSourceText <> AValue then
  begin
    FSourceText := AValue;
    MarkDirty;
  end;
end;

procedure TTextBlock.SetWordWrap(AValue: Boolean);
begin
  if FWordWrap <> AValue then
  begin
    FWordWrap := AValue;
    MarkDirty;
  end;
end;

function TTextBlock.SplitAtHeight(AHeight: Single; out AHeadText, ATailText: string;
  out ASplitInsideParagraph: Boolean): Integer;
begin
  EnsureLayout;
  AHeadText := '';
  ATailText := '';
  ASplitInsideParagraph := False;
  Result := FitLineCount(AHeight);

  if FPlainText = '' then
  begin
    Exit;
  end;

  var LCount := Length(FLineMetricsCache);
  if Result >= LCount then
  begin
    AHeadText := FPlainText;
    Exit;
  end;

  if Result > 0 then
  begin
    var LLast := FLineMetricsCache[Result - 1];
    AHeadText := Copy(FPlainText, 1, LLast.TextStart + LLast.TextLength);
    // 잘린 줄이 명시적 줄바꿈으로 끝나지 않으면(워드랩 경계) 문단 중간 분할
    ASplitInsideParagraph := LLast.NewlineLength = 0;
  end;

  ATailText := Copy(FPlainText, FLineMetricsCache[Result].TextStart + 1, MaxInt);
end;

function TTextBlock.SplitOverflow(AHeight: Single; out AParaBreak: Boolean): string;
begin
  AParaBreak := False;
  Result := '';

  var LHead: string;
  var LTail: string;
  var LInside: Boolean;
  SplitAtHeight(AHeight, LHead, LTail, LInside);
  if LTail = '' then
  begin
    Exit;
  end;

  AParaBreak := LInside;
  Result := LTail;
  if AParaBreak and (Result <> '') and (Result[1] = ' ') then
  begin
    Delete(Result, 1, 1);
  end;

  { 이후의 측정·그리기는 들어가는 앞부분만 대상으로 한다. }
  Text := LHead;
end;

class function TTextBlock.StripTags(const ATagged: string): string;
begin
  ParseTags(ATagged, Result);
end;

function TTextBlock.UnusedSpace(AHeight: Single): Single;
begin
  EnsureLayout;
  Result := 0;
  var LFit := FitLineCount(AHeight);
  if LFit = 0 then
  begin
    Exit;
  end;

  var LLast := FLineMetricsCache[LFit - 1];
  Result := AHeight - (LLast.Top + LLast.Height);
  if Result <= 0 then
  begin
    Result := 1E-4;
  end;
end;

function TTextBlock.WrappedText: string;
begin
  EnsureLayout;
  Result := '';
  if FPlainText = '' then
  begin
    Exit;
  end;

  var LBuilder := TStringBuilder.Create;
  try
    for var I := 0 to High(FLineMetricsCache) do
    begin
      if I > 0 then
      begin
        LBuilder.Append(#13#10);
      end;

      var LMetric := FLineMetricsCache[I];
      LBuilder.Append(Copy(FPlainText, LMetric.TextStart + 1,
        LMetric.TextLength - LMetric.NewlineLength));
    end;

    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;
{$ENDREGION}

end.
