unit Vcl.TextEditor.D2DRenderer;

{$I Vcl.TextEditor.Defines.inc}

(*
  TextEditor.D2DRenderer: DirectWrite text renderer dedicated to the editor
  =========================================================================
  Does not create a render target itself. The DC render target owned by the SC canvas (TD2DCanvas) is injected with
  SetTarget on each paint and drawn on.

  Shapes and clipping (FillRect/DrawLine/FillRoundRect/PushClip) were moved to the SC canvas; this unit keeps only
  the text-only features that SC does not have:
    - drawing with per-character x coordinates (DrawGlyph) and per-run colors (DrawColoredText)
    - forcing a uniform baseline and line height on all layouts (unifies the Korean and English baselines)
    - ligature-aware character boundaries and hit testing (LineCharOffsets/XToCharIndex)
  The layout cache is not shared with SC also because of this uniform line spacing (SC layouts carry alignment,
  word wrap and ellipsis, so their meaning differs).

  Measuring (TextWidth and so on) works with a layout only, without a render target: see CanMeasure.
*)

{$REGION 'uses'}
interface

uses
  Winapi.Windows,
  Winapi.D2D1,
  Winapi.DXGIFormat,
  System.SysUtils,
  System.Types,
  System.Generics.Collections,
  Vcl.Graphics;
{$ENDREGION}

type
  /// <summary>A color run within one line (in characters), for token colors.</summary>
  TD2DColorRange = record
    StartChar: Integer;
    Length: Integer;
    Color: TColor;
    Style: TFontStyles;
    /// <summary>Of the styles given by the preceding run, those to remove in this run (removing the quote
    ///   italics of the live preview). Applied before <c>Style</c>.</summary>
    RemoveStyle: TFontStyles;
    class function Make(const AStart, ALength: Integer; const AColor: TColor;
      const AStyle: TFontStyles; const ARemoveStyle: TFontStyles = []): TD2DColorRange; static;
  end;

  /// <summary>Direct2D (HwndRenderTarget) renderer for the editor.</summary>
  TTextEditorD2DRenderer = class
  strict private
    FDWrite: IDWriteFactory;
    FRT: ID2D1RenderTarget;   // injected from outside (SC canvas DCRT). Not created here.
    FFontName: string;
    FFontSizeDip: Single;
    FFontStyle: TFontStyles;
    FLineHeight: Single;
    FBaseline: Single; // main font baseline (top→baseline). Applied UNIFORMLY to all glyph layouts to unify the Korean/English baselines
    { From the glyph box top to the bottom of the descender (px): filled by ComputeBaseline from the same
  measurement. }
    FInkBottom: Single;
    FFormat: IDWriteTextFormat;
    { Fallback format for drawing characters with the emoji mark (U+FE0F): see the EnsureEmojiFormat comment. }
    FEmojiFormat: IDWriteTextFormat;
    FBrushes: TDictionary<Cardinal, ID2D1SolidColorBrush>;
    FLayouts: TDictionary<string, IDWriteTextLayout>;
    function BrushKey(const AColor: TColor; const AAlpha: Single): Cardinal;
    function ColorF(const AColor: TColor; const AAlpha: Single): TD2D1ColorF;
    procedure EnsureFormat;
    procedure EnsureEmojiFormat;
    function ComputeBaseline: Single;
    function GetBrush(const AColor: TColor; const AAlpha: Single): ID2D1SolidColorBrush;
    function GetLayout(const AText: string): IDWriteTextLayout;
    function GetAvailable: Boolean;
    function GetCanMeasure: Boolean;
    function GetInkBottom: Single;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>Injects an external render target (platform canvas DCRT). When the RT changes, the RT-dependent brush cache
/// is invalidated.</summary>
    procedure SetTarget(const ART: ID2D1RenderTarget);
    /// <summary>Sets the font (size in DIP = 96dpi pixels). Keeps the cache if the same, invalidates only on
/// change.</summary>
    procedure SetFont(const AName: string; const ASizeDip: Single; const AStyle: TFontStyles);
    /// <summary>Sets the line height (px): centers the text vertically in the line box (matching GDI).</summary>
    procedure SetLineHeight(const AHeight: Single);
    /// <summary>Begins drawing. False if there is no target.</summary>
    function BeginDraw: Boolean;
    /// <summary>Ends drawing. False on device loss (recreated next frame).</summary>
    function EndDraw: Boolean;
    procedure Clear(const AColor: TColor);
    procedure DrawText(const AText: string; const AX, AY: Integer; const AColor: TColor);
    /// <summary>Draws a single character (or short string) with color and style at the given position (for GDI width
    ///   model cell placement).</summary>
    /// <param name="AText">The text to draw</param>
    /// <param name="AX">Start x (pixels)</param>
    /// <param name="AY">Start y (pixels)</param>
    /// <param name="AColor">Foreground color</param>
    /// <param name="AStyle">Font style (bold/italic/underline)</param>
    /// <param name="AScale">Glyph scale (1 = body size). Scales with (AX, AY) as the origin: the baseline moves
    ///   down by the same scale.</param>
    procedure DrawGlyph(const AText: string; const AX, AY: Integer; const AColor: TColor; const AStyle: TFontStyles;
      const AScale: Single = 1);
    /// <summary>From the glyph box top to the baseline (px), by the body font.</summary>
    function  Baseline: Single;
    /// <summary>Draws one line as a single layout with per-run colors (keeps monospace spacing plus token
    ///   colors).</summary>
    procedure DrawColoredText(const AText: string; const AX, AY: Integer;
      const ARanges: array of TD2DColorRange; const ADefaultColor: TColor);
    function TextWidth(const AText: string): Integer;
    /// <summary>Array of the x (px) of each character boundary of the line (ligature shaping applied, based on
    ///   HitTestTextPosition). Result[i] = width of the first i characters.</summary>
    function LineCharOffsets(const AText: string): TArray<Integer>;
    /// <summary>x (px) → character index (0-based, ligatures applied, based on HitTestPoint).</summary>
    function XToCharIndex(const AText: string; const AX: Integer): Integer;
    property Available: Boolean read GetAvailable;
    /// <summary>Whether text measuring (TextWidth/LineCharOffsets/XToCharIndex) is possible.
    ///   Measuring needs only a layout and no render target, so it can be True outside the paint cycle (caret
    ///   coordinate calculation, word wrap and so on) too. Differs from <see cref="Available"/>, which looks for a
    ///   render target.</summary>
    property CanMeasure: Boolean read GetCanMeasure;
    /// <summary>Distance from the glyph box top to the bottom of the descender (px).</summary>
    /// <returns>The natural line height of the current font (ascent+descent+lineGap).</returns>
    /// <remarks>
    ///   Warning: when placing something under the text, do not <u>estimate by the line height</u>. The line
    ///   height is the GDI <c>tmHeight</c> of <c>TTextEditorPaintHelper</c> while the text is drawn here by
    ///   DirectWrite: two rulers, so the values disagree. A wavy underline drawn 2px above the bottom of the line
    ///   box was drawn over the text. Ask with the ruler of the side that draws.
    /// </remarks>
    property InkBottom: Single read GetInkBottom;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.UITypes,
  Vcl.Direct2D; // [SC] TColors.SysNone
{$ENDREGION}

const
  CMaxLayouts = 1024;

  { 주의: <b>D2D1_DRAW_TEXT_OPTIONS_ENABLE_COLOR_FONT</b>. 이것이 없으면 컬러 폰트(Segoe UI Emoji)의
    컬러 글리프가 <b>아예 그려지지 않아 이모지 자리가 빈칸</b>이 된다 — 넣기는 넣었는데 화면에는
    없는 꼴이라, 원인을 편집기 밖에서 찾게 된다.
    주의: <c>Winapi.D2D1</c> 은 D2D 1.0 헤더라 이 상수를 정의하지 않는다($00000004).
    주의: 미지원 렌더타깃에서는 <b>조용히 무시</b>된다 — <c>DrawTextLayout</c> 은 HRESULT 를 내지 않으므로
    켜 두어 손해 볼 일이 없다. (같은 상수가 <c>Vcl.Direct2D</c> 구현부에도 있으나 그쪽은 공개돼 있지
    않아 여기서 따로 선언한다.) }
  CDrawTextColorFont: D2D1_DRAW_TEXT_OPTIONS = $00000004;

class function TD2DColorRange.Make(const AStart, ALength: Integer; const AColor: TColor;
  const AStyle: TFontStyles; const ARemoveStyle: TFontStyles): TD2DColorRange;
begin
  Result.StartChar := AStart;
  Result.Length := ALength;
  Result.Color := AColor;
  Result.Style := AStyle;
  Result.RemoveStyle := ARemoveStyle;
end;

constructor TTextEditorD2DRenderer.Create;
begin
  inherited Create;
  FBrushes := TDictionary<Cardinal, ID2D1SolidColorBrush>.Create;
  FLayouts := TDictionary<string, IDWriteTextLayout>.Create;
  FFontName := 'Consolas';
  FFontSizeDip := 14;

  // D2D 팩토리는 만들지 않는다 — 렌더타깃은 SC 캔버스가 소유하고 SetTarget 으로 주입받는다.
  // DirectWrite 는 SHARED 팩토리라 SC 캔버스와 동일 인스턴스를 돌려받는다(중복 아님).
  DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, IDWriteFactory, IUnknown(FDWrite));
end;

destructor TTextEditorD2DRenderer.Destroy;
begin
  FLayouts.Free;
  FBrushes.Free;
  inherited;
end;

function TTextEditorD2DRenderer.BrushKey(const AColor: TColor; const AAlpha: Single): Cardinal;
begin
  // 24bit 색 + 8bit 알파
  Result := (Cardinal(ColorToRGB(AColor)) and $00FFFFFF) or (Cardinal(Round(AAlpha * 255)) shl 24);
end;

function TTextEditorD2DRenderer.ColorF(const AColor: TColor; const AAlpha: Single): TD2D1ColorF;
begin
  var LRGB := ColorToRGB(AColor);
  Result.r := (LRGB and $FF) / 255;
  Result.g := ((LRGB shr 8) and $FF) / 255;
  Result.b := ((LRGB shr 16) and $FF) / 255;
  Result.a := AAlpha;
end;

procedure TTextEditorD2DRenderer.SetTarget(const ART: ID2D1RenderTarget);
begin
  if FRT <> ART then
  begin
    FRT := ART;
    FBrushes.Clear; // 브러시는 RT 종속 → RT 변경(또는 디바이스손실 재생성) 시 무효화
  end;
end;

procedure TTextEditorD2DRenderer.SetFont(const AName: string; const ASizeDip: Single; const AStyle: TFontStyles);
begin
  if (FFontName = AName) and (FFontSizeDip = ASizeDip) and (FFontStyle = AStyle) then
    Exit; // 동일 폰트 → 캐시/포맷 유지(매 프레임 클리어 방지)
  FFontName := AName;
  FFontSizeDip := ASizeDip;
  FFontStyle := AStyle;
  FFormat := nil;
  FEmojiFormat := nil;
  FBaseline := 0; // 폰트 변경 → 베이스라인 재계산
  FLayouts.Clear;
end;

procedure TTextEditorD2DRenderer.SetLineHeight(const AHeight: Single);
begin
  if FLineHeight <> AHeight then
  begin
    FLineHeight := AHeight;
    FLayouts.Clear; // 레이아웃 박스 높이 변경 → 재생성
  end;
end;

procedure TTextEditorD2DRenderer.EnsureFormat;
begin
  if FFormat <> nil then
    Exit;
  var LWeight := DWRITE_FONT_WEIGHT_NORMAL;
  if fsBold in FFontStyle then
    LWeight := DWRITE_FONT_WEIGHT_BOLD;
  var LStyle := DWRITE_FONT_STYLE_NORMAL;
  if fsItalic in FFontStyle then
    LStyle := DWRITE_FONT_STYLE_ITALIC;
  FDWrite.CreateTextFormat(PWideChar(FFontName), nil, LWeight, LStyle,
    DWRITE_FONT_STRETCH_NORMAL, FFontSizeDip, PWideChar(TextLocale), FFormat);
end;

function TTextEditorD2DRenderer.ComputeBaseline: Single;
var
  LRef: IDWriteTextLayout;
  LMetrics: DWRITE_LINE_METRICS;
  LCount: UINT32;
begin
  // 주 폰트의 자연 베이스라인(top→baseline). 이 값을 모든 글자 레이아웃에 강제(UNIFORM)해
  // 한글(폴백 폰트)과 영문이 동일 베이스라인을 갖게 함(GDI ExtTextOut 과 동일).
  Result := FFontSizeDip * 0.8; // fallback
  FInkBottom := FFontSizeDip;   // fallback — 같은 측정에서 채우므로 여기서 함께 둔다
  EnsureFormat;
  if FFormat = nil then
    Exit;
  FDWrite.CreateTextLayout('Ag', 2, FFormat, 100000, 1000, LRef);
  if LRef = nil then
    Exit;
  LCount := 0;
  LRef.GetLineMetrics(@LMetrics, 1, LCount);
  if LCount >= 1 then
  begin
    Result := LMetrics.baseline;
    { 주의: <c>height</c> 는 줄 간격을 건드리지 않은 <b>자연 줄 높이</b>(ascent+descent+lineGap)다.
      글자를 top 정렬로 그리므로 이 값이 곧 <b>디센더 밑</b>이 된다. }
    FInkBottom := LMetrics.height;
  end;
end;

function TTextEditorD2DRenderer.GetInkBottom: Single;
begin
  if FBaseline <= 0 then
  begin
    FBaseline := ComputeBaseline;
  end;

  Result := FInkBottom;
end;


function TTextEditorD2DRenderer.GetAvailable: Boolean;
begin
  Result := FRT <> nil;
end;

function TTextEditorD2DRenderer.GetCanMeasure: Boolean;
begin
  // 측정은 DirectWrite 팩토리와 폰트만 있으면 된다(렌더타깃 불필요).
  Result := (FDWrite <> nil) and (FFontName <> '');
end;

function TTextEditorD2DRenderer.GetBrush(const AColor: TColor; const AAlpha: Single): ID2D1SolidColorBrush;
begin
  var LKey := BrushKey(AColor, AAlpha);
  if FBrushes.TryGetValue(LKey, Result) then
    Exit;
  FRT.CreateSolidColorBrush(ColorF(AColor, AAlpha), nil, Result);
  if Result <> nil then
    FBrushes.AddOrSetValue(LKey, Result);
end;

procedure TTextEditorD2DRenderer.EnsureEmojiFormat;
begin
  if FEmojiFormat <> nil then
    Exit;

  { 주의: <b>이모지 표시(U+FE0F)가 붙은 글자는 <u>이모지 글꼴로 직접</u> 그린다.</b>
    코드 글꼴(Consolas)에는 그 글자가 없어 DirectWrite 가 대체 글꼴을 찾는데, 그때
    <b>그림용이 아니라 글자용</b>(Segoe UI Symbol)이 걸려 <c>⚠️</c> 가 작고 흑백인 세모로
    나온다 — 변형 선택자가 무시된다(실측 2026-09-10).
    주의: 굵기·기울임을 따라가지 않는다: 이모지에는 그런 변형이 없고, 넣으면 대체가 또 어긋난다. }
  FDWrite.CreateTextFormat('Segoe UI Emoji', nil, DWRITE_FONT_WEIGHT_NORMAL,
    DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL, FFontSizeDip, 'en-us', FEmojiFormat);
end;

{ 이 덩이를 <b>그림으로</b> 그려야 하는가 — 변형 선택자 U+FE0F 가 바로 그 뜻이다. }
function WantsEmojiFont(const AText: string): Boolean;
begin
  Result := False;

  for var LI := 1 to Length(AText) do
  begin
    var LCode := Ord(AText[LI]);

    { 주의: 키캡(U+20E3)도 함께 본다 — 바탕 숫자가 코드 글꼴에 있어 대체가 일어나지 않는다. }
    if (LCode = $FE0F) or (LCode = $20E3) then
    begin
      Exit(True);
    end;
  end;
end;

function TTextEditorD2DRenderer.GetLayout(const AText: string): IDWriteTextLayout;
begin
  if FLayouts.TryGetValue(AText, Result) then
    Exit;
  EnsureFormat;
  if FFormat = nil then
    Exit(nil);
  { 캐시 열쇠는 글자 그대로다 — 어느 서식을 쓸지가 <b>글자만 보고</b> 정해지므로 갈리지 않는다. }
  var LFormat := FFormat;
  if WantsEmojiFont(AText) then
  begin
    EnsureEmojiFormat;

    if FEmojiFormat <> nil then
    begin
      LFormat := FEmojiFormat;
    end;
  end;

  var LBoxH: Single := 1000;
  if FLineHeight > 0 then
    LBoxH := FLineHeight;
  FDWrite.CreateTextLayout(PWideChar(AText), Length(AText), LFormat, 100000, LBoxH, Result);
  if Result <> nil then
  begin
    // GDI 는 텍스트를 줄 상단에 그림 → 상단 정렬(NEAR)로 맞춰 OS IME 합성창(줄 상단)과 정렬
    Result.SetParagraphAlignment(DWRITE_PARAGRAPH_ALIGNMENT_NEAR);

    // UNIFORM 라인스페이싱 + 고정 베이스라인 → 한글/영문 등 폰트가 섞여도 베이스라인 통일(GDI 일치).
    if FLineHeight > 0 then
    begin
      if FBaseline <= 0 then
        FBaseline := ComputeBaseline;
      Result.SetLineSpacing(DWRITE_LINE_SPACING_METHOD_UNIFORM, FLineHeight, FBaseline);
    end;

    if FLayouts.Count >= CMaxLayouts then
      FLayouts.Clear;
    FLayouts.AddOrSetValue(AText, Result);
  end;
end;

function TTextEditorD2DRenderer.BeginDraw: Boolean;
begin
  // 실제 BeginDraw/EndDraw 와 디바이스 손실은 SC 캔버스가 소유. 여기선 클립 깊이만 초기화.
  // 지오메트리는 ALIASED(선 선명, GDI 일치) — 텍스트 AA(ClearType)는 캔버스가 설정.
  Result := FRT <> nil;
  if not Result then
    Exit;
  FRT.SetAntialiasMode(D2D1_ANTIALIAS_MODE_ALIASED);
end;

function TTextEditorD2DRenderer.EndDraw: Boolean;
begin
  // 클립 스택은 SC 캔버스(TD2DCanvas.PushClip/PopClip)가 소유·드레인한다.
  Result := FRT <> nil;
end;

procedure TTextEditorD2DRenderer.Clear(const AColor: TColor);
begin
  if FRT <> nil then
    FRT.Clear(ColorF(AColor, 1.0));
end;

procedure TTextEditorD2DRenderer.DrawText(const AText: string; const AX, AY: Integer; const AColor: TColor);
begin
  if (FRT = nil) or (AText = '') then
    Exit;
  var LBrush := GetBrush(AColor, 1.0);
  var LLayout := GetLayout(AText);
  if (LBrush <> nil) and (LLayout <> nil) then
    FRT.DrawTextLayout(D2D1PointF(AX, AY), LLayout, LBrush, CDrawTextColorFont);
end;

function TTextEditorD2DRenderer.Baseline: Single;
begin
  if FBaseline <= 0 then
  begin
    FBaseline := ComputeBaseline;
  end;

  Result := FBaseline;
end;

procedure TTextEditorD2DRenderer.DrawGlyph(const AText: string; const AX, AY: Integer;
  const AColor: TColor; const AStyle: TFontStyles; const AScale: Single);
begin
  if (FRT = nil) or (AText = '') then
    Exit;
  var LBrush := GetBrush(AColor, 1.0);
  var LLayout := GetLayout(AText);
  if (LBrush = nil) or (LLayout = nil) then
    Exit;

  // 레이아웃은 텍스트로 캐시됨 → 이전 스타일 잔상 방지 위해 전체 범위 리셋 후 적용
  var LRange: TDwriteTextRange;
  LRange.startPosition := 0;
  LRange.length := Length(AText);
  LLayout.SetUnderline(fsUnderline in AStyle, LRange);
  { [SC] 취소선은 그리기 쪽이 구간 단위로 긋는다(이음매가 없게). 여기서는 <b>끄기만</b> 한다 —
    레이아웃은 글로 캐시되어 DrawColoredText 가 켠 취소선이 남아 있을 수 있다. }
  LLayout.SetStrikethrough(False, LRange);

  var LWeight := DWRITE_FONT_WEIGHT_NORMAL;
  if fsBold in AStyle then
  begin
    LWeight := DWRITE_FONT_WEIGHT_BOLD;
  end;

  var LSlant := DWRITE_FONT_STYLE_NORMAL;
  if fsItalic in AStyle then
  begin
    LSlant := DWRITE_FONT_STYLE_ITALIC;
  end;

  LLayout.SetFontWeight(LWeight, LRange);
  LLayout.SetFontStyle(LSlant, LRange);

  if AScale = 1 then
  begin
    FRT.DrawTextLayout(D2D1PointF(AX, AY), LLayout, LBrush, CDrawTextColorFont);

    Exit;
  end;

  { [SC] 큰 글자(제목)는 레이아웃을 새로 만들지 않고 변환으로 키운다 — 레이아웃은 글로 캐시되고
    균일 줄 간격·베이스라인이 박혀 있어, 글꼴 크기를 바꾸면 그 캐시를 쓰는 다른 줄이 함께 커진다.
    주의: 편집기는 같은 배율로 글자 오프셋을 곱해 두었으므로 글자 폭과 칸이 맞는다. }
  var LOld: TD2D1Matrix3x2F;
  FRT.GetTransform(LOld);
  try
    FRT.SetTransform(TD2DMatrix3x2F.Scale(AScale, AScale, D2D1PointF(AX, AY)) * LOld);
    FRT.DrawTextLayout(D2D1PointF(AX, AY), LLayout, LBrush, CDrawTextColorFont);
  finally
    FRT.SetTransform(LOld);
  end;
end;

procedure TTextEditorD2DRenderer.DrawColoredText(const AText: string; const AX, AY: Integer;
  const ARanges: array of TD2DColorRange; const ADefaultColor: TColor);
begin
  if (FRT = nil) or (AText = '') then
    Exit;
  var LLayout := GetLayout(AText);
  if LLayout = nil then
    Exit;

  var LDefault := GetBrush(ADefaultColor, 1.0);

  // 레이아웃은 텍스트로 캐시됨 → 이전 호출의 per-range 효과(밑줄/볼드/색)가 남을 수 있으므로
  // 전체 범위를 기본값으로 리셋 후 다시 적용(밑줄 잔상 방지). 셰이핑은 캐시 유지로 비용 없음.
  var LFullRange: TDwriteTextRange;
  LFullRange.startPosition := 0;
  LFullRange.length := Length(AText);
  LLayout.SetDrawingEffect(LDefault, LFullRange);
  LLayout.SetUnderline(False, LFullRange);
  { 주의: 취소선도 함께 되돌린다 — 아래에서 켜므로 여기서 끄지 않으면 같은 글자의 다음 줄에
    잔상이 남는다(밑줄이 겪은 것과 같은 이유다). }
  LLayout.SetStrikethrough(False, LFullRange);
  LLayout.SetFontWeight(DWRITE_FONT_WEIGHT_NORMAL, LFullRange);
  LLayout.SetFontStyle(DWRITE_FONT_STYLE_NORMAL, LFullRange);

  // 구간별 색 — D2D 내장 텍스트 렌더러가 ID2D1Brush drawing effect 를 전경색으로 사용
  for var LI := 0 to High(ARanges) do
  begin
    var LRange: TDwriteTextRange;
    LRange.startPosition := ARanges[LI].StartChar;
    LRange.length := ARanges[LI].Length;

    // [SC] SysNone 은 「색은 그대로, 스타일만」 — 브러시를 바꾸지 않는다(OnLineSpans).
    if ARanges[LI].Color <> TColors.SysNone then
    begin
      var LBrush := GetBrush(ARanges[LI].Color, 1.0);
      if LBrush <> nil then
        LLayout.SetDrawingEffect(LBrush, LRange);
    end;

    // [SC] 빼기를 먼저 — 같은 구간에 더하기도 있으면 더하기가 이긴다.
    if fsBold in ARanges[LI].RemoveStyle then
      LLayout.SetFontWeight(DWRITE_FONT_WEIGHT_NORMAL, LRange);
    if fsItalic in ARanges[LI].RemoveStyle then
      LLayout.SetFontStyle(DWRITE_FONT_STYLE_NORMAL, LRange);
    if fsUnderline in ARanges[LI].RemoveStyle then
      LLayout.SetUnderline(False, LRange);
    if fsStrikeOut in ARanges[LI].RemoveStyle then
      LLayout.SetStrikethrough(False, LRange);

    if fsBold in ARanges[LI].Style then
      LLayout.SetFontWeight(DWRITE_FONT_WEIGHT_BOLD, LRange);
    if fsItalic in ARanges[LI].Style then
      LLayout.SetFontStyle(DWRITE_FONT_STYLE_ITALIC, LRange);
    if fsUnderline in ARanges[LI].Style then
      LLayout.SetUnderline(True, LRange);
    { 주의: <b>취소선은 오래 빠져 있었다</b>(2026-09-08). 넷 중 셋만 있어서, 강조 정의가
      <c>fsStrikeOut</c> 을 실어 보내도 <b>화면에는 아무 일도 일어나지 않았다</b> —
      마크다운의 <c>~~취소선~~</c> 이 색만 달라지고 줄이 그어지지 않던 원인이다. }
    if fsStrikeOut in ARanges[LI].Style then
      LLayout.SetStrikethrough(True, LRange);
  end;

  FRT.DrawTextLayout(D2D1PointF(AX, AY), LLayout, LDefault, CDrawTextColorFont);
end;

function TTextEditorD2DRenderer.TextWidth(const AText: string): Integer;
begin
  Result := 0;
  var LLayout := GetLayout(AText);
  if LLayout = nil then
    Exit;
  var LMetrics: TDwriteTextMetrics;
  LLayout.GetMetrics(LMetrics);
  Result := Ceil(LMetrics.widthIncludingTrailingWhitespace);
end;

function TTextEditorD2DRenderer.LineCharOffsets(const AText: string): TArray<Integer>;
begin
  SetLength(Result, Length(AText) + 1);
  Result[0] := 0;
  if AText = '' then
    Exit;
  var LLayout := GetLayout(AText);
  if LLayout = nil then
    Exit;
  for var LI := 1 to Length(AText) do
  begin
    var LX: Single := 0;
    var LY: Single := 0;
    var LM: TDwriteHitTestMetrics;
    if LLayout.HitTestTextPosition(LI, False, LX, LY, LM) = S_OK then
      Result[LI] := Round(LX)
    else
      Result[LI] := Result[LI - 1];
  end;
end;

function TTextEditorD2DRenderer.XToCharIndex(const AText: string; const AX: Integer): Integer;
begin
  Result := 0;
  if AText = '' then
    Exit;
  var LLayout := GetLayout(AText);
  if LLayout = nil then
    Exit;
  var LTrailing: LongBool := False;
  var LInside: LongBool := False;
  var LM: TDwriteHitTestMetrics;
  if LLayout.HitTestPoint(AX, 0, LTrailing, LInside, LM) = S_OK then
  begin
    Result := LM.textPosition;
    if LTrailing then
      Inc(Result, LM.length); // 글자 뒤쪽이면 다음 위치
  end;
end;

end.
