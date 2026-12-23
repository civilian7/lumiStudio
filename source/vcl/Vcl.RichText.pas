/// <summary>
///   리치 텍스트(HTML) 렌더러 <b>계약</b>. 구현은 `html` 패키지가 등록한다.
/// </summary>
/// <remarks>
///   주의: 왜 인터페이스인가 — `FBHtml` 이 `FBControls` 를 <b>requires</b> 하므로 그 반대 방향
///   의존은 순환이 된다. 그래서 `FBControls` 쪽 컨트롤(인포바·토스트 등)이 HTML 을 그리려면
///   구현을 직접 부를 수 없다.
///
///   여기에 얇은 계약만 두고 `FBHtml` 이 자기 <c>initialization</c> 에서 구현을 등록한다.
///   <b>등록되지 않았으면(=html 패키지를 안 쓰는 앱)</b> <see cref="RichTextRenderer"/> 가 nil 을
///   돌려주므로 호출측은 평문으로 폴백한다 — 의존을 강요하지 않으면서 있을 때는 쓴다.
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
  /// <summary>「접지 말고 자연 크기로」를 뜻하는 폭. 실무에서 이보다 넓은 조각은 없다.</summary>
  RICHTEXT_UNBOUNDED = 1000000;

type
  /// <summary>
  ///   조각을 <b>재고 그릴 때 함께 주는</b> 바탕 — 태그가 지정하지 않은 부분이 이 값을 쓴다.
  /// </summary>
  /// <remarks>
  ///   주의: <b>재는 쪽과 그리는 쪽에 <u>같은 것</u>을 넘기라고 부탁하지 않으려고 묶었다.</b>
  ///   글꼴이 갈리면 잰 높이와 그린 높이가 어긋나 상자가 넘치거나 빈다 — 리포트 엔진이
  ///   같은 결함으로 문단 높이가 <b>1.52배</b> 어긋난 적이 있다
  ///   (<c>SCReport.HtmlLite</c> 주석). 인자를 따로 두고 「같은 값을 넘기시오」라고
  ///   적어 두는 방식은 이 저장소에서 이미 두 번 새어 나갔다(키 캡 세로 정렬).
  /// </remarks>
  TRichTextStyle = record
    /// <summary>태그가 색을 지정하지 않았을 때 쓸 기본 글자색.</summary>
    DefaultColor: TColor;
    /// <summary>기본 글꼴 이름.</summary>
    FontName: string;
    /// <summary>기본 글꼴 크기(pt).</summary>
    FontSize: Integer;
    /// <summary><c>&lt;code&gt;</c>·<c>&lt;kbd&gt;</c> 에 쓸 고정폭 글꼴. 비우면 엔진 기본값.</summary>
    /// <remarks>
    ///   주의: <b>비워 두면 엔진마다 다르게 나온다</b> — 경량 span 엔진은 <b>직전에 설정된</b> 글꼴을
    ///   그대로 쓰고(즉 고정폭이 아니다), litehtml 은 제 UA 스타일시트의 monospace 를 쓴다.
    ///   같아 보이려면 부르는 쪽이 값을 준다(<c>SLang('system.font.mono')</c>).
    /// </remarks>
    MonoFontName: string;
  end;

  /// <summary>
  ///   간단한 HTML 조각을 D2D 캔버스에 그리는 렌더러.
  /// </summary>
  /// <remarks>
  ///   문서 전체가 아니라 <b>한 줄~몇 줄짜리 조각</b>(굵게·색·링크 정도)을 대상으로 한다.
  ///   스크롤·선택이 필요한 본문은 <c>THtmlDocumentViewer</c> 를 직접 쓴다.
  /// </remarks>
  IRichTextRenderer = interface
    ['{2C7F1A64-8E3D-4B90-9F51-6A0D7C3E1B22}']
    /// <summary>주어진 폭 안에서 조각이 실제로 차지할 크기를 잰다.</summary>
    /// <param name="AD2D">측정에 쓸 캔버스.</param>
    /// <param name="AHtml">HTML 조각.</param>
    /// <param name="AMaxWidth">넘지 않을 폭(px).</param>
    /// <param name="AStyle">바탕 글꼴·글자색. <b><see cref="Draw"/> 에 넘길 것과 같아야 한다.</b></param>
    /// <returns>
    ///   실제 크기(px). <c>cx</c> 는 <b>내용의 폭</b>이지 <c>AMaxWidth</c> 가 아니다 —
    ///   한 낱말짜리 조각을 재면 그 낱말의 폭이 나온다.
    /// </returns>
    function  Measure(AD2D: TD2DCanvas; const AHtml: string; AMaxWidth: Integer;
      const AStyle: TRichTextStyle): TSize;
    /// <summary>조각을 사각형 안에 그린다.</summary>
    /// <param name="AD2D">캔버스.</param>
    /// <param name="AHtml">HTML 조각.</param>
    /// <param name="ARect">그릴 영역.</param>
    /// <param name="AStyle">바탕 글꼴·글자색. <b><see cref="Measure"/> 에 넘긴 것과 같아야 한다.</b></param>
    procedure Draw(AD2D: TD2DCanvas; const AHtml: string; const ARect: TRect;
      const AStyle: TRichTextStyle);
  end;

/// <summary>바탕 스타일을 한 줄로 만든다.</summary>
/// <param name="ADefaultColor">기본 글자색.</param>
/// <param name="AFontName">기본 글꼴 이름.</param>
/// <param name="AFontSize">기본 글꼴 크기(pt).</param>
/// <param name="AMonoFontName">고정폭 글꼴. 생략하면 엔진 기본값.</param>
/// <returns>채워진 <see cref="TRichTextStyle"/>.</returns>
function RichTextStyle(ADefaultColor: TColor; const AFontName: string;
  AFontSize: Integer; const AMonoFontName: string = ''): TRichTextStyle;

/// <summary>
///   <b>캔버스 없이</b> 조각 크기를 잽니다 — 배치·AutoSize 처럼 그리기 밖에서 부르는 자리용.
/// </summary>
/// <param name="AHtml">HTML 조각.</param>
/// <param name="AMaxWidth">넘지 않을 폭(px). <b>0 이면 접지 않고</b> 자연 크기를 잽니다.</param>
/// <param name="AStyle">바탕 글꼴·글자색. <b>그릴 때와 같은 것</b>을 넘겨야 합니다.</param>
/// <param name="APPI">호출자의 배율. 0 이면 주 모니터 배율.</param>
/// <returns>실제 크기(px). 렌더러가 없으면 (0, 0).</returns>
/// <remarks>
///   주의: <b>재는 엔진과 그리는 엔진이 갈리지 않게 하려고 둔다.</b> AutoSize 만 옛 함수로 재고
///   그리기는 계약으로 옮기면, 앱이 <c>FBHtml</c> 을 링크하는 순간 <b>상자와 내용이 어긋난다</b> —
///   리포트 엔진이 같은 모양으로 문단 높이가 1.52배 어긋난 적이 있다.
///   <para>주의: 측정 전용 캔버스는 렌더 타깃이 없어도 된다 — DirectWrite 레이아웃 메트릭만 쓴다.</para>
/// </remarks>
function RichTextSize(const AHtml: string; AMaxWidth: Integer;
  const AStyle: TRichTextStyle; APPI: Integer = 0): TSize;

/// <summary>
///   리치 텍스트 렌더러를 등록합니다. `html` 패키지가 자기 초기화에서 호출합니다.
/// </summary>
/// <remarks>
///   주의: <b>기본 구현보다 우선합니다</b> — 초기화 순서에 기대지 않으려고 자리를 둘로 나눴다.
///   여기에 등록된 것이 있으면 <see cref="RichTextRenderer"/> 가 그것을 돌려준다.
/// </remarks>
/// <param name="ARenderer">구현체. nil 을 넘기면 등록을 해제합니다.</param>
procedure RegisterRichTextRenderer(const ARenderer: IRichTextRenderer);

/// <summary>
///   <b>기본</b> 렌더러를 등록합니다. 이 유닛이 자기 초기화에서 경량 span 엔진을 넣습니다.
/// </summary>
/// <remarks>
///   주의: 엔진(FBHtml)이 없을 때 쓸 것이라, 밖에서 부를 일은 거의 없다. 더 나은 폴백을
///   가진 쪽이 갈아 끼우고 싶을 때를 위해 열어 둔다.
/// </remarks>
/// <param name="ARenderer">구현체. nil 을 넘기면 기본 자리를 비웁니다.</param>
procedure RegisterDefaultRichTextRenderer(const ARenderer: IRichTextRenderer);

/// <summary>
///   쓸 렌더러. 엔진이 등록돼 있으면 그것, 아니면 <b>내장 경량 span 엔진</b>입니다.
/// </summary>
/// <remarks>
///   주의: <b>사실상 nil 이 아니다.</b> 기본 구현(<c>Vcl.HtmlText</c> 의 span 엔진)이 깔려
///   있어, FBHtml 을 안 쓰는 앱에서도 굵게·색이 사라지지 않는다.
///   <para>주의: 그래도 <b>nil 검사는 남긴다</b> — 정적 링크 앱이 이 유닛을 통째로 걷어내는
///   경우가 이론상 남아 있다.</para>
/// </remarks>
/// <returns>렌더러. 기본 구현까지 없으면 nil.</returns>
function RichTextRenderer: IRichTextRenderer;

/// <summary>
///   문자열에 HTML 태그로 보이는 것이 있는지 대략 판단합니다.
/// </summary>
/// <remarks>
///   렌더러가 등록돼 있어도 평문에까지 파서를 태울 이유는 없다 — 흔한 경우를 싸게 거른다.
/// </remarks>
/// <param name="AText">검사할 문자열.</param>
/// <returns>태그가 있어 보이면 True.</returns>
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
