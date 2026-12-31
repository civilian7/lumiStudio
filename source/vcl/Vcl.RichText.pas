/// <summary>
///   Rich text (HTML) renderer contract. The implementation is registered by the `html` package.
/// </summary>
/// <remarks>
///   Warning: why an interface: `FBHtml` requires `FBControls`, so a dependency the other way would be
///   circular. So controls on the `FBControls` side (info bar, toast etc.) cannot call the implementation directly
///   to draw HTML.
///
///   Only a thin contract is kept here and `FBHtml` registers the implementation in its own
///   <c>initialization</c>. If nothing is registered (an app that does not use the html package)
///   <see cref="RichTextRenderer"/> returns nil, so the caller falls back to plain text: the dependency is not
///   forced, but used when present.
/// </remarks>
unit Vcl.RichText;

interface

{$REGION 'uses'}
uses
  System.Types,
  System.UITypes,
  Vcl.Direct2D;
{$ENDREGION}

const
  /// <summary>Width meaning "do not wrap, natural size". No fragment in practice is wider than this.</summary>
  RICHTEXT_UNBOUNDED = 1000000;

type
  /// <summary>
  ///   The base passed both when measuring and drawing a fragment; parts the tags do not specify use these
  ///   values.
  /// </summary>
  /// <remarks>
  ///   Warning: bundled so as not to ask the measuring and drawing sides to pass <u>the same thing</u>.
  ///   If fonts differ, measured and drawn heights diverge and the box overflows or has blank space: the report
  ///   engine once had paragraph heights off by 1.52 times from the same defect (see the comment in
  ///   <c>SCReport.HtmlLite</c>). Keeping the arguments separate and writing "pass the same value" has already
  ///   leaked twice in this repository (vertical alignment of key caps).
  /// </remarks>
  TRichTextStyle = record
    /// <summary>Default text color used when tags do not specify one.</summary>
    DefaultColor: TColor;
    /// <summary>Default font name.</summary>
    FontName: string;
    /// <summary>Default font size (pt).</summary>
    FontSize: Integer;
    /// <summary>Monospace font for <c>&lt;code&gt;</c> and <c>&lt;kbd&gt;</c>. If empty, the engine's
/// default.</summary>
    /// <remarks>
    ///   Warning: left empty, engines differ: the lightweight span engine uses the previously set
    ///   font as is (that is, not monospace), and litehtml uses monospace from its UA style sheet.
    ///   To look alike, the caller supplies a value (<c>SLang('system.font.mono')</c>).
    /// </remarks>
    MonoFontName: string;
  end;

  /// <summary>
  ///   Renderer that draws simple HTML fragments on a D2D canvas.
  /// </summary>
  /// <remarks>
  ///   Aimed not at whole documents but at fragments of one to a few lines (bold, color, links).
  ///   For bodies needing scroll and selection, use <c>THtmlDocumentViewer</c> directly.
  /// </remarks>
  IRichTextRenderer = interface
    ['{2C7F1A64-8E3D-4B90-9F51-6A0D7C3E1B22}']
    /// <summary>Measures the size the fragment actually takes within a given width.</summary>
    /// <param name="AD2D">Canvas used for measuring.</param>
    /// <param name="AHtml">HTML fragment.</param>
    /// <param name="AMaxWidth">Width not to exceed (px).</param>
    /// <param name="AStyle">Base font and text color. Must be the same as that passed to
    /// <see cref="Draw"/>.</param>
    /// <returns>
    ///   Actual size (px). <c>cx</c> is the content width, not <c>AMaxWidth</c>: measuring a one-word
    ///   fragment gives the width of that word.
    /// </returns>
    function  Measure(AD2D: TD2DCanvas; const AHtml: string; AMaxWidth: Integer;
      const AStyle: TRichTextStyle): TSize;
    /// <summary>Draws the fragment in a rectangle.</summary>
    /// <param name="AD2D">Canvas.</param>
    /// <param name="AHtml">HTML fragment.</param>
    /// <param name="ARect">Area to draw.</param>
    /// <param name="AStyle">Base font and text color. Must be the same as that passed to
    /// <see cref="Measure"/>.</param>
    procedure Draw(AD2D: TD2DCanvas; const AHtml: string; const ARect: TRect;
      const AStyle: TRichTextStyle);
  end;

/// <summary>Builds the base style in one line.</summary>
/// <param name="ADefaultColor">Default text color.</param>
/// <param name="AFontName">Default font name.</param>
/// <param name="AFontSize">Default font size (pt).</param>
/// <param name="AMonoFontName">Monospace font. If omitted, the engine's default.</param>
/// <returns>A filled <see cref="TRichTextStyle"/>.</returns>
function RichTextStyle(ADefaultColor: TColor; const AFontName: string;
  AFontSize: Integer; const AMonoFontName: string = ''): TRichTextStyle;

/// <summary>
///   Measures a fragment size without a canvas, for places called outside painting such as layout and
///   AutoSize.
/// </summary>
/// <param name="AHtml">HTML fragment.</param>
/// <param name="AMaxWidth">Width not to exceed (px). If 0, no wrapping; the natural size is measured.</param>
/// <param name="AStyle">Base font and text color. Pass the same as when drawing.</param>
/// <param name="APPI">Caller's scale. If 0, the primary monitor scale.</param>
/// <returns>Actual size (px). (0, 0) if there is no renderer.</returns>
/// <remarks>
///   Warning: exists so that the measuring and drawing engines do not split. If only AutoSize measured with
///   an old function while drawing moved to the contract, the moment the app links <c>FBHtml</c> box and content
///   would disagree; the report engine once had paragraph heights off by 1.52 times in the same way.
///   <para>Warning: the measurement-only canvas needs no render target; only DirectWrite layout metrics are
///   used.</para>
/// </remarks>
function RichTextSize(const AHtml: string; AMaxWidth: Integer;
  const AStyle: TRichTextStyle; APPI: Integer = 0): TSize;

/// <summary>
///   Registers the rich text renderer. The `html` package calls it from its initialization.
/// </summary>
/// <remarks>
///   Warning: takes precedence over the default implementation; there are two slots so as not to depend on
///   initialization order. If something is registered here, <see cref="RichTextRenderer"/> returns it.
/// </remarks>
/// <param name="ARenderer">Implementation. Passing nil unregisters.</param>
procedure RegisterRichTextRenderer(const ARenderer: IRichTextRenderer);

/// <summary>
///   Registers the default renderer. This unit puts the lightweight span engine in from its initialization.
/// </summary>
/// <remarks>
///   Warning: it is for when there is no engine (FBHtml), so it is rarely called from outside. Open for someone
///   with a better fallback who wants to swap it in.
/// </remarks>
/// <param name="ARenderer">Implementation. Passing nil empties the default slot.</param>
procedure RegisterDefaultRichTextRenderer(const ARenderer: IRichTextRenderer);

/// <summary>
///   The renderer to use: the registered engine, otherwise the built-in lightweight span engine.
/// </summary>
/// <remarks>
///   Warning: practically never nil. The default implementation (the span engine of <c>Vcl.HtmlText</c>) is
///   in place, so bold and color do not disappear even in apps not using FBHtml.
///   <para>Warning: still keep the nil check; theoretically a statically linked app can strip this unit
///   entirely.</para>
/// </remarks>
/// <returns>The renderer. nil if not even the default exists.</returns>
function RichTextRenderer: IRichTextRenderer;

/// <summary>
///   Roughly judges whether a string contains something that looks like an HTML tag.
/// </summary>
/// <remarks>
///   Even with a renderer registered there is no reason to run a parser on plain text; this cheaply filters the
///   common case.
/// </remarks>
/// <param name="AText">String to check.</param>
/// <returns>True if it seems to contain tags.</returns>
function LooksLikeHtml(const AText: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections,
  Vcl.HtmlText;
{$ENDREGION}

type
  /// <summary>
  ///   <c>Vcl.HtmlText</c> 의 경량 span 엔진으로 조각을 재고 그리는 <b>기본</b> 렌더러.
  /// </summary>
  /// <remarks>
  ///   주의: <b>왜 계약과 같은 유닛에 있나</b> — 링크를 보장하려는 것이다. 따로 유닛을 두면
  ///   정적 링크 앱이 그 유닛을 <b>이름으로 부르지 않아</b> 링커가 걷어내고, 그러면
  ///   기본 구현이 조용히 사라진다(<c>Vcl.ExceptionDialog.Html</c> 이 그 함정을 적고 있다).
  ///   계약 안에 두면 <b>계약을 쓰는 것 자체가</b> 기본 구현을 끌고 온다.
  ///   <para>주의: 엔진(<c>FBHtml</c>)이 있으면 그쪽이 이긴다 — 이것은 <b>바닥</b>이다.</para>
  /// </remarks>
  TSpanRichTextRenderer = class(TInterfacedObject, IRichTextRenderer)
  private
    { (기본색, HTML) → 파싱된 span. 주의: 라벨·목록 설명은 같은 글을 그릴 때마다 다시 파싱했다 —
      글은 거의 바뀌지 않으므로 파싱 결과를 붙잡아 둔다. span 배열은 WrapSpans·DrawSpans 가
      읽기만 하므로(새 배열을 만든다) 여럿이 같은 것을 나눠 써도 된다. }
    FCache: TDictionary<string, TArray<THtmlSpan>>;
    function  ParseCached(const AHtml: string; ADefaultColor: TColor): TArray<THtmlSpan>;
  public
    constructor Create;
    destructor Destroy; override;
    function  Measure(AD2D: TD2DCanvas; const AHtml: string; AMaxWidth: Integer;
      const AStyle: TRichTextStyle): TSize;
    procedure Draw(AD2D: TD2DCanvas; const AHtml: string; const ARect: TRect;
      const AStyle: TRichTextStyle);
  end;

var
  GRichText: IRichTextRenderer = nil;
  GDefaultRichText: IRichTextRenderer = nil;

{$REGION 'TSpanRichTextRenderer'}

constructor TSpanRichTextRenderer.Create;
begin
  inherited Create;

  FCache := TDictionary<string, TArray<THtmlSpan>>.Create;
end;

destructor TSpanRichTextRenderer.Destroy;
begin
  FreeAndNil(FCache);

  inherited;
end;

function TSpanRichTextRenderer.ParseCached(const AHtml: string;
  ADefaultColor: TColor): TArray<THtmlSpan>;
const
  // 한 화면에 동시에 보이는 서로 다른 조각 수보다 넉넉하면 된다. 넘치면 통째로 비운다 —
  // LRU 장부를 두는 것보다 싸고, 다시 차는 비용은 파싱 한 번씩이다.
  CACHE_MAX = 512;
begin
  // 기본색이 span 의 Color 에 박히므로 키에 함께 넣는다.
  var LKey := IntToHex(Cardinal(ADefaultColor), 8) + AHtml;

  // 주의: 렌더러는 전역 하나다 — RichTextSize 가 그리기 밖에서도 부르므로 잠근다.
  TMonitor.Enter(FCache);
  try
    if FCache.TryGetValue(LKey, Result) then
    begin
      Exit;
    end;
  finally
    TMonitor.Exit(FCache);
  end;

  Result := HtmlTextParse(AHtml, ADefaultColor);

  TMonitor.Enter(FCache);
  try
    if FCache.Count >= CACHE_MAX then
    begin
      FCache.Clear;
    end;

    FCache.AddOrSetValue(LKey, Result);
  finally
    TMonitor.Exit(FCache);
  end;
end;

function TSpanRichTextRenderer.Measure(AD2D: TD2DCanvas; const AHtml: string;
  AMaxWidth: Integer; const AStyle: TRichTextStyle): TSize;
begin
  Result.cx := 0;
  Result.cy := 0;
  if (AD2D = nil) or (AHtml = '') then
  begin
    Exit;
  end;

  { 주의: <b>먼저 접고 잰다.</b> CalcSpansSize 는 폭을 모르므로 접지 않은 목록을 주면
    한 줄로 재어 <b>높이를 낮게</b> 돌려준다 — 그 값으로 상자를 잡으면 글이 넘친다. }
  var LSpans := ParseCached(AHtml, AStyle.DefaultColor);
  LSpans := THtmlRenderer.WrapSpans(AD2D, LSpans, AMaxWidth,
    AStyle.FontName, AStyle.FontSize, AStyle.MonoFontName);

  Result := THtmlRenderer.CalcSpansSize(AD2D, LSpans,
    AStyle.FontName, AStyle.FontSize, AStyle.MonoFontName);
end;

procedure TSpanRichTextRenderer.Draw(AD2D: TD2DCanvas; const AHtml: string;
  const ARect: TRect; const AStyle: TRichTextStyle);
begin
  if (AD2D = nil) or (AHtml = '') or (ARect.Width <= 0) then
  begin
    Exit;
  end;

  { DrawSpans 가 ARect.Width 로 스스로 접는다(Vcl.HtmlText:905) — 여기서 또 접지 않는다. }
  THtmlRenderer.DrawSpans(AD2D, ParseCached(AHtml, AStyle.DefaultColor), ARect,
    AStyle.FontName, AStyle.FontSize, AStyle.MonoFontName);
end;

{$ENDREGION}

function RichTextStyle(ADefaultColor: TColor; const AFontName: string;
  AFontSize: Integer; const AMonoFontName: string = ''): TRichTextStyle;
begin
  Result.DefaultColor := ADefaultColor;
  Result.FontName := AFontName;
  Result.FontSize := AFontSize;
  Result.MonoFontName := AMonoFontName;
end;

function RichTextSize(const AHtml: string; AMaxWidth: Integer;
  const AStyle: TRichTextStyle; APPI: Integer): TSize;
begin
  Result.cx := 0;
  Result.cy := 0;

  var LRich := RichTextRenderer;
  if (LRich = nil) or (AHtml = '') then
  begin
    Exit;
  end;

  { 힌트 창처럼 <b>내용이 폭을 정하는</b> 자리는 접으면 안 된다 — 아주 큰 값을 주어
    줄바꿈이 걸리지 않게 한다(두 엔진 모두 자연 폭을 돌려준다). }
  var LMax := AMaxWidth;
  if LMax <= 0 then
  begin
    LMax := RICHTEXT_UNBOUNDED;
  end;

  var LD2D := TD2DCanvas.Create;
  try
    { 주의: 재는 배율과 그리는 배율이 같아야 한다 — 갈리면 고배율에서 상자가 글자보다 작게
      잡혀 글자가 잘린다. 자유 함수라 배율을 알 수 없으므로 호출자가 자기 것을 넘긴다. }
    if APPI > 0 then
    begin
      LD2D.PPI := APPI;
    end;

    Result := LRich.Measure(LD2D, AHtml, LMax, AStyle);
  finally
    LD2D.Free;
  end;
end;

procedure RegisterRichTextRenderer(const ARenderer: IRichTextRenderer);
begin
  GRichText := ARenderer;
end;

procedure RegisterDefaultRichTextRenderer(const ARenderer: IRichTextRenderer);
begin
  GDefaultRichText := ARenderer;
end;

function RichTextRenderer: IRichTextRenderer;
begin
  { 주의: 초기화 순서를 믿지 않는다 — 자리가 둘이라 누가 먼저 등록하든 결과가 같다.
    한 자리에 둘이 등록하는 방식이면 링크 순서가 승자를 바꿔, 앱에 따라 다르게 그려진다. }
  Result := GRichText;
  if Result = nil then
  begin
    Result := GDefaultRichText;
  end;
end;

function LooksLikeHtml(const AText: string): Boolean;
begin
  { '<' 와 '>' 가 그 순서로 있으면 태그로 본다. 정확한 판정이 아니라 <b>싼 거름망</b>이다 —
    잘못 걸러도 렌더러가 평문을 그대로 그리므로 손해가 없다. }
  var LLt := Pos('<', AText);
  Result := (LLt > 0) and (Pos('>', AText, LLt + 1) > LLt);
end;

initialization
  RegisterDefaultRichTextRenderer(TSpanRichTextRenderer.Create);

finalization
  RegisterDefaultRichTextRenderer(nil);

end.
