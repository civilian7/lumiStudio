/// <summary>
///   간단한 HTML 태그가 포함된 텍스트를 파싱하고 렌더링합니다.
/// </summary>
/// <remarks>
/// 지원 태그: &lt;b&gt;, &lt;i&gt;, &lt;code&gt;, &lt;br&gt;, &lt;span style="color:#RRGGBB"&gt;
/// 사용처: TLabel(UseHtml), THintWindow
/// </remarks>
unit Vcl.HtmlText;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Character,   { Char.ConvertFromUtf32 — 숫자 엔티티 }
  System.Types,
  System.UITypes,
  System.Classes,
  System.Generics.Collections,
  Winapi.D2D1,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   HTML 텍스트의 파싱된 스팬 단위
  /// </summary>
  THtmlSpan = record
    Text: string;
    Bold: Boolean;
    Italic: Boolean;
    Mono: Boolean;
    Kbd: Boolean;        { <kbd> 키 캡 렌더링 — Text 는 "Ctrl+S" 형태, '+' 로 split 후 박스화 }
    RightAlign: Boolean; { <right>...</right> 영역 — 현재 줄의 우측 끝에 정렬 }
    HRule: Boolean;      { <hr> 가로 구분선 — Text 무시, 줄 전체 가로선 그리고 줄바꿈 }
    { <hr dotted> — 같은 자리를 <b>점선</b>으로 긋는다. 실선은 「여기서 내용이 갈린다」로
      읽히고 점선은 「같은 덩어리 안의 칸막이」로 읽힌다 — 툴팁의 제목과 설명 사이처럼
      끊지 않고 나누기만 할 자리에 쓴다. }
    HRuleDotted: Boolean;
    Color: TColor;
    NewLine: Boolean;
  end;

/// <summary>
///   텍스트가 HTML 모드인지 판별합니다.
/// </summary>
/// <param name="AText">
///   '&lt;html&gt;' 접두어로 시작하면 HTML
/// </param>
function HtmlTextIsHtml(const AText: string): Boolean;

/// <summary>
///   텍스트에 렌더러가 인식하는 인라인 마크업이 실제로 들어있는지 보수적으로
///   판별합니다. '&lt;html&gt;' 접두어(<see cref="HtmlTextIsHtml"/>) 또는 알려진
///   태그(&lt;b&gt;·&lt;i&gt;·&lt;code&gt;·&lt;kbd&gt;·&lt;right&gt;·&lt;hr&gt;·&lt;br&gt;·&lt;span&gt;)가
///   완전한 형태로 존재할 때만 True 를 반환합니다.
/// </summary>
/// <remarks>
///   전역 HTML 힌트(<c>THintWindow.UseHtml</c>)에서 평문 힌트를 HTML 경로로
///   잘못 보내 무회귀(워드랩·리터럴 '&lt;'/'&amp;')를 깨뜨리지 않도록,
///   태그로 볼 수 없는 '&lt;'(예: <c>x &lt; y</c>, <c>TList&lt;T&gt;</c>)는 마크업으로
///   취급하지 않습니다. 알려진 태그명 뒤에 구분자('&gt;'·공백·'/')가 와야만 인정합니다.
/// </remarks>
/// <param name="AText">검사할 텍스트</param>
/// <returns>인식 가능한 마크업이 있으면 True</returns>
function HtmlTextHasMarkup(const AText: string): Boolean;

/// <summary>
///   HTML 태그가 포함된 텍스트를 스팬 배열로 파싱합니다.
/// </summary>
/// <param name="AText">
///   HTML 텍스트 ('&lt;html&gt;' 접두어 포함 가능)
/// </param>
/// <param name="ADefaultColor">
///   기본 텍스트 색상
/// </param>
function HtmlTextParse(const AText: string; ADefaultColor: TColor): TArray<THtmlSpan>;

/// <summary>
///   파싱된 스팬 배열의 전체 크기를 D2D(DirectWrite)로 계산합니다.
///   렌더(<c>DrawHtmlSpans</c>)와 동일한 엔진으로 측정하므로 라인 높이·글리프 폭이
///   실제 출력과 일치합니다. GDI 기반 <see cref="HtmlTextCalcSize"/> 는 DirectWrite
///   대비 라인 높이가 작고 한글 폭을 좁게 재어, D2D 렌더와 짝지으면 박스가 작게 잡혀
///   하단 여백 잠식·우측 잘림을 유발합니다. D2D 렌더 컨트롤은 이 함수를 사용하세요.
/// </summary>
/// <param name="ASpans">파싱된 스팬 배열</param>
/// <param name="AFont">기본 글꼴 이름</param>
/// <param name="AFontSize">글꼴 크기(pt)</param>
/// <param name="AMonoFont">모노스페이스 글꼴 이름</param>
/// <returns>워드랩 없는 스팬 레이아웃의 전체 크기(픽셀)</returns>
function HtmlTextCalcSizeD2D(const ASpans: TArray<THtmlSpan>; const AFont: string; AFontSize: Integer; const AMonoFont: string; APPI: Integer = 0): TSize;

{ ---- kbd 키 캡 ----
  주의: 여기에 kbd 전용 껍데기를 두지 않는다. 캡을 재고 그리려면 캔버스에 직접 물어라
    (TD2DCanvas.MeasureKbdCap·DrawKbdCap, 세로 가운데는 AD2D.KbdCapHeight).
    배경색 계산은 Vcl.Color 의 TColor.SubtleContrast 다. }

{ ============================================================================
  블록 문서 엔진 — 단순 마크다운 문서 수준의 HTML 렌더링
  (제목/문단/목록/코드블록/인용/hr + 굵게·기울임·인라인코드·링크·색, 워드랩, 엔티티)
  WebView/RTF 없이 D2D 로 스크롤 문서를 그리기 위한 확장. 컨트롤: THtmlViewer.
  ============================================================================ }
type
  /// <summary>파싱한 HTML 블록을 문단, 제목, 코드 블록, 인용, 목록 항목, 가로줄, 표, 이미지로 구분하는 열거형.</summary>
  THtmlBlockKind = (
    hbkPara,
    hbkHeading,
    hbkCode,
    hbkQuote,
    hbkList,
    hbkRule,
    hbkTable,
    hbkImage
  );

  /// <summary>
  ///   블록 내 인라인 텍스트 런 (서식 단위)
  /// </summary>
  THtmlRun = record
    Text: string;
    Bold: Boolean;
    Italic: Boolean;
    Mono: Boolean;
    Color: TColor;
    Href: string;        { <a href> — 비어있지 않으면 링크 }
    /// <summary><c>&lt;br&gt;</c> — 여기서 <b>줄을 바꾼다</b>(글자는 없다).</summary>
    /// <remarks>
    ///   주의: <b><c>&lt;br&gt;</c> 을 공백 하나로 바꾸면 안 된다.</b> 그러면 줄로 나눠 적은 글이
    ///   통째로 한 문단이 되어 워드랩만 걸린다 — 쓰는 쪽에서는 "줄바꿈이 안 먹는다" 로
    ///   보이고, 무엇을 잘못 적었는지 알 길이 없다. HTML 에서 <c>&lt;br&gt;</c> 은
    ///   줄바꿈이고, 그렇게 동작해야 한다.
    /// </remarks>
    LineBreak: Boolean;
  end;

  /// <summary>
  ///   표 셀
  /// </summary>
  THtmlCell = record
    IsHeader: Boolean;
    /// <summary><c>align</c> 속성이나 <c>text-align</c> 스타일. 한 줄에 들어가는 셀에만 적용한다.</summary>
    Alignment: TAlignment;
    Runs: TArray<THtmlRun>;
  end;

  /// <summary>
  ///   표 행
  /// </summary>
  THtmlRow = record
    Cells: TArray<THtmlCell>;
  end;

  /// <summary>
  ///   문서 블록
  /// </summary>
  THtmlBlock = record
    Kind: THtmlBlockKind;
    HeadLevel: Integer;        { hbkHeading: 1..6 }
    Ordered: Boolean;          { hbkList: ol }
    ListIndex: Integer;        { hbkList: 1-based 번호 }
    Indent: Integer;           { 중첩 들여쓰기 레벨 (0..) }
    Runs: TArray<THtmlRun>;
    CodeLines: TArray<string>; { hbkCode: 줄 단위 원문 }
    Rows: TArray<THtmlRow>;  { hbkTable }
    ImgSrc: string;            { hbkImage: 이미지 경로/URL }
    ImgAlt: string;            { hbkImage: 대체 텍스트 }
  end;

  /// <summary>
  ///   문서 렌더 색상 토큰 (테마에서 주입)
  /// </summary>
  THtmlDocColors = record
    Text: TColor;
    Secondary: TColor;
    Link: TColor;
    Code: TColor;
    CodeBg: TColor;
    QuoteBar: TColor;
    Rule: TColor;
  end;

  /// <summary>
  ///   렌더된 링크 한 조각이 차지한 <b>화면</b> 사각형과 그 주소.
  /// </summary>
  /// <remarks>
  ///   주의: <b>화면 좌표</b>다(스크롤이 이미 반영돼 있다) — 마우스 좌표와 바로 견줄 수
  ///   있게 하려는 것이다. 그래서 <b>스크롤할 때마다 다시 채워야</b> 하고, 렌더 없이
  ///   재사용하면 어긋난 자리를 가리킨다.
  ///   <para>한 링크가 여러 줄에 걸쳐 접히면 <b>조각마다 한 항목</b>이 생긴다 —
  ///   같은 <c>Href</c> 가 여러 번 나오는 것이 정상이다.</para>
  /// </remarks>
  THtmlLinkHit = record
    /// <summary>글자가 그려진 화면 사각형.</summary>
    Rect: TRect;
    /// <summary><c>&lt;a href&gt;</c> 주소.</summary>
    Href: string;
  end;

  /// <summary>그려진 <b>낱말 한 조각</b> — 글자를 긁어 고를 때 쓴다.</summary>
  /// <remarks>
  ///   주의: <b>링크 조각과 같은 자리에서 나온다.</b> 렌더러는 낱말마다 화면 사각형을 이미
  ///   알고 있었는데 <c>href</c> 가 있는 것만 내주고 있었다 — 그래서 링크는 누를 수
  ///   있는데 <b>글자는 고를 수 없었다</b>.
  ///   주의: <c>THtmlLinkHit</c> 와 같이 <b>화면 좌표</b>이고 <b>보이는 조각만</b> 담긴다.
  ///   주의: <c>Order</c> 는 스크롤 밖이 빠지므로 <b>연속하지 않는다</b> — 크기 비교로만 쓴다.
  /// </remarks>
  THtmlWordHit = record
    /// <summary>글자가 그려진 화면 사각형.</summary>
    Rect: TRect;
    /// <summary>그 조각의 글자.</summary>
    Text: string;
    /// <summary>문서 순서(0부터).</summary>
    Order: Integer;
    /// <summary>앞 조각과 <b>붙은 글자</b>다 — 사이에 공백도 줄바꿈도 없다(굵은 글자 뒤의 쉼표, 폭에서 끊긴 긴 낱말과 코드 줄).</summary>
    /// <remarks>주의: 이 조각이 다음 줄에 그려졌어도 글로는 이어진다 — 복사할 때 띄우지 않는다.</remarks>
    Joined: Boolean;
    /// <summary>
    ///   <b>글자 경계의 화면 X</b> — <c>Stops[i]</c> 는 앞에서 <c>i+1</c> 글자까지의 오른쪽 끝.
    ///   길이는 <c>Length(Text)</c> 와 같다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>여기서 재야만 맞는다.</b> 낱말마다 글꼴·크기·굵기가 다른데(제목·굵게·코드),
    ///   그리고 나서 밖에서 재려면 <b>그때 무슨 글꼴이었는지</b>를 따로 들고 다녀야 한다.
    ///   그리는 순간에는 이미 그 글꼴이 걸려 있다.
    ///   주의: <b>보이는 낱말만</b> 재므로 비용은 한 화면분이다. <c>TextWidth</c> 는 글꼴·문자열로
    ///   캐시되어 두 번째 그리기부터는 재지 않는다.
    /// </remarks>
    Stops: TArray<Integer>;
  end;

/// <summary>
///   HTML 엔티티 디코딩 (&amp;lt; &amp;gt; &amp;amp; &amp;quot; &amp;#39; &amp;nbsp;)
/// </summary>
function HtmlDecodeEntities(const AText: string): string;

/// <summary>
///   마크업을 걷어내고 <b>사람이 읽을 글자만</b> 남긴다.
/// </summary>
/// <param name="AText">평문이거나 HTML 힌트 문자열.</param>
/// <returns>태그가 제거된 한 줄 평문.</returns>
/// <remarks>
///   주의: <b>접근성 이름(UIA Name)에 쓴다.</b> 힌트는 <c>THintWindow</c> 가 HTML 로
///   렌더할 수 있어 <c>&lt;b&gt;</c>·<c>&lt;kbd&gt;</c>·<c>&lt;br&gt;</c> 같은 태그가
///   들어 있을 수 있는데, 그대로 UIA 로 넘기면 화면 리더가 <b>태그까지 읽는다</b>.
///   <para>마크업이 없으면 원본을 그대로 돌려주어 평문 경로는 비용이 들지 않는다.</para>
///   <para>주의: <b>엔티티는 디코딩하지 않는다</b> — 힌트를 그리는
///   <see cref="HtmlTextParse"/> 가 디코딩하지 않기 때문이다(디코딩은 블록 파서
///   <see cref="HtmlParseDoc"/> 만 한다). 이름은 <b>화면에 보이는 글자와 같아야</b>
///   하므로 여기서만 디코딩하면 둘이 어긋난다.
///   ※두 파서의 엔티티 처리가 다른 것은 이 함수와 무관한 기존 불일치다.</para>
/// </remarks>
function HtmlTextToPlain(const AText: string): string;

/// <summary>
///   단순 마크다운을 본 엔진이 이해하는 HTML 부분집합으로 변환합니다.
///   지원: # 제목, - * + / 1. 목록, ``` 코드펜스, &gt; 인용, --- hr,
///   **굵게** *기울임* `코드` [텍스트](URL), 빈 줄=문단 구분.
/// </summary>
function MarkdownToHtml(const AMarkdown: string): string;

/// <summary>
///   HTML(부분집합)을 문서 블록 배열로 파싱합니다.
/// </summary>
function HtmlParseDoc(const AHtml: string; const AColors: THtmlDocColors): TArray<THtmlBlock>;

type
  /// <summary>
  ///   HTML 스팬·문서 렌더러. 인스턴스를 만들지 않는다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>TD2DCanvas</c> 의 class helper 로 만들지 않는다. 델파이는 한 타입에 대해
  ///   <b>스코프에 헬퍼를 하나만</b> 인정하므로, 다른 헬퍼(<c>Vcl.Bar</c> 의 메뉴 렌더)를 쓰는
  ///   유닛에서 이쪽을 같이 부르면 나중에 uses 된 쪽이 이기고 진 쪽 메서드가 아예 안 보인다
  ///   (<c>E2003 Undeclared identifier</c>). 정적 클래스라 그 제약이 없다.
  /// </remarks>
  THtmlRenderer = class
  public
    /// <summary>스팬 목록을 주어진 폭에 맞춰 접는다 — 넘치는 자리에 줄바꿈 표식을 끼운다.</summary>
    /// <param name="AWidth">한 줄에 쓸 수 있는 폭(px). 0 이하면 접지 않고 그대로 돌려준다.</param>
    /// <returns>접힌 스팬 목록(원본은 건드리지 않는다).</returns>
    /// <remarks>
    ///   주의: <b>이것이 없으면 <c>&lt;b&gt;</c> 하나가 든 안내문이 통째로 잘린다</b> —
    ///   마크업이 하나라도 있으면 <c>DrawSpans</c> 로 넘어가므로 평문 경로의 <c>WordWrap</c> 이
    ///   닿지 않아 <b>한 줄로</b> 그려진다(「<c>&lt;b&gt;</c> 를 넣었더니 뒷문장이 사라진다」는
    ///   아무도 짐작 못 할 인과다).
    ///   <para>주의: <c>&lt;kbd&gt;</c>·<c>&lt;hr&gt;</c>·우측 정렬 스팬은 쪼개지 않는다 — 통째로
    ///   한 덩어리여야 뜻이 통한다.</para>
    ///   <para>주의: 한 낱말이 폭보다 길면 <b>글자 단위로</b> 끊는다(공백 없는 긴 URL·한글).
    ///   끊지 않으면 그 줄이 통째로 잘려 사라진다.</para>
    /// </remarks>
    class function WrapSpans(AD2D: TD2DCanvas; const ASpans: TArray<THtmlSpan>;
      AWidth: Integer; const AFont: string; AFontSize: Integer;
      const AMonoFont: string): TArray<THtmlSpan>; static;
    /// <summary>파싱된 스팬 목록을 이어 그린다(<see cref="WrapSpans"/> 로 폭에 맞춰 접은 뒤).</summary>
    class procedure DrawSpans(AD2D: TD2DCanvas; const ASpans: TArray<THtmlSpan>;
      const ARect: TRect; const AFont: string; AFontSize: Integer;
      const AMonoFont: string); static;
    /// <summary>스팬 목록이 차지할 크기를 잰다(렌더하지 않는다).</summary>
    class function  CalcSpansSize(AD2D: TD2DCanvas; const ASpans: TArray<THtmlSpan>;
      const AFont: string; AFontSize: Integer; const AMonoFont: string): TSize; static;
    /// <summary>블록 목록(문서)을 렌더하고 전체 높이를 반환한다. AMeasureOnly 면 측정만 한다.</summary>
    /// <param name="AMarginX">좌우 안쪽 여백(px). <c>-1</c> 이면 기본값 14.</param>
    /// <param name="AMarginY">위아래 안쪽 여백(px). <c>-1</c> 이면 기본값 14.</param>
    /// <param name="ALinks">
    ///   넘기면 그리는 동안 링크 조각의 화면 사각형을 <b>덧붙인다</b>(비우지 않는다 —
    ///   비우는 것은 부르는 쪽 몫이다). <c>nil</c> 이면 수집하지 않는다.
    /// </param>
    /// <remarks>
    ///   주의: 여백을 상수로 박아 두면 <b>좁은 칸에 끼워 쓰는 쪽</b>이 손을 쓸 수 없다 —
    ///   높이 130px 짜리 카드에서는 위아래 14px 씩이 본문 두 줄을 잡아먹는다.
    ///   기본값은 그대로라 기존 사용처의 모습은 바뀌지 않는다.
    ///   <para>주의: <c>ALinks</c> 는 <b>측정 패스에서는 채워지지 않는다</b>
    ///   (<c>AMeasureOnly</c>). 측정과 렌더를 잇달아 부르는 쪽이 두 번 담아 <b>같은
    ///   링크가 두 배로 쌓이는</b> 것을 막으려는 것이다.</para>
    ///   <para><c>AHitsOnly</c> 는 <c>AMeasureOnly = False</c> 와 함께 쓴다 — 낱말과 링크의 자리만 담고 <b>아무것도
    ///   그리지 않으므로</b> 그리기(BeginDraw) 밖에서 불러도 된다.</para>
    /// </remarks>
    class function  RenderDoc(AD2D: TD2DCanvas; const ABlocks: TArray<THtmlBlock>;
      const AContentRect: TRect; AScrollY: Integer; const AFont: string;
      AFontSize: Integer; const AMonoFont: string; const AColors: THtmlDocColors;
      AMeasureOnly: Boolean;
      const AGetImage: TFunc<string, ID2D1Bitmap> = nil;
      AMarginX: Integer = -1; AMarginY: Integer = -1;
      ALinks: TList<THtmlLinkHit> = nil;
      AWords: TList<THtmlWordHit> = nil;
      AHitsOnly: Boolean = False): Integer; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.StrUtils,
  System.Markdown,
  Winapi.Windows;
{$ENDREGION}

{ 글자 경계의 화면 X 를 잰다 — <c>Stops[i]</c> = 앞 <c>i+1</c> 글자의 오른쪽 끝.

  주의: <b>서로게이트 쌍을 반토막 내지 않는다.</b> 델파이 문자열은 UTF-16 이라 이모지·확장
    한자가 두 칸을 쓴다. 그 사이에 경계를 두면 짝 잃은 상위 서로게이트가 잘려 나가므로,
    상위 서로게이트 자리는 <b>다음 칸과 같은 값</b>으로 채워 그 사이가 <b>고를 수 없는
    자리</b>가 되게 한다.
  주의: 부르는 쪽이 이미 <c>Assigned(AWords)</c> 를 확인했다 — 고르지 않는 뷰어는 이 비용을
    한 번도 내지 않는다. }
function SCMeasureStops(AD2D: TD2DCanvas; const AText: string;
  ALeft: Integer): TArray<Integer>;
begin
  SetLength(Result, Length(AText));

  for var I := 1 to Length(AText) do
  begin
    Result[I - 1] := ALeft + AD2D.TextWidth(Copy(AText, 1, I));
  end;

  for var I := 1 to Length(AText) - 1 do
  begin
    if (AText[I] >= #$D800) and (AText[I] <= #$DBFF) then
    begin
      Result[I - 1] := Result[I];
    end;
  end;
end;

{$REGION 'Standalone (HTML 파서/렌더러 — parse→calc→draw 흐름 순서 유지)'}
const
  HTML_PREFIX = '<html>';

function HtmlTextIsHtml(const AText: string): Boolean;
begin
  Result := AText.StartsWith(HTML_PREFIX, True);
end;

function HtmlTextHasMarkup(const AText: string): Boolean;
const
  KNOWN_TAGS: array[0..7] of string = ('b', 'i', 'code', 'kbd', 'right', 'hr', 'br', 'span');
begin
  if HtmlTextIsHtml(AText) then
  begin
    Exit(True);
  end;

  var LLen := Length(AText);
  var LPos := 1;
  while LPos < LLen do
  begin
    if AText[LPos] = '<' then
    begin
      var LScan := LPos + 1;

      { 닫는 태그('/')는 건너뛰고 태그명을 읽는다 }
      if (LScan <= LLen) and (AText[LScan] = '/') then
      begin
        Inc(LScan);
      end;

      var LNameStart := LScan;
      while (LScan <= LLen) and CharInSet(AText[LScan], ['a'..'z', 'A'..'Z']) do
      begin
        Inc(LScan);
      end;

      { 태그명이 존재하고, 그 뒤가 유효한 구분자('>'·공백·'/')여야 태그로 인정.
        (예: 'x < y' 는 '<' 뒤가 공백이라 태그명 없음 → 스킵) }
      if LScan > LNameStart then
      begin
        if (LScan > LLen) or CharInSet(AText[LScan], ['>', ' ', '/']) then
        begin
          var LName := LowerCase(Copy(AText, LNameStart, LScan - LNameStart));
          for var LTag in KNOWN_TAGS do
          begin
            if LName = LTag then
            begin
              Exit(True);
            end;
          end;
        end;
      end;
    end;

    Inc(LPos);
  end;

  Result := False;
end;

function HtmlTextParse(const AText: string; ADefaultColor: TColor): TArray<THtmlSpan>;
var
  LList: TList<THtmlSpan>;
  LSpan: THtmlSpan;
  LPos, LLen: Integer;
  LBody: string;
  LBold, LItalic, LMono, LKbd, LRight: Boolean;
  LColor: TColor;
  LColorStack: TStack<TColor>;

  procedure FlushText(const AFlushText: string);
  begin
    if AFlushText = '' then
      Exit;

    { 주의: 날 개행은 공백으로 바꾼다 — HTML 에서 줄을 나누는 것은 <br> 뿐이다(진짜 HTML 도
      그렇다). 그대로 두면 두 가지가 어긋난다: 그리기(DrawText)는 개행에서 줄을 바꾸는데
      크기 계산(CalcHtmlSpansSize)은 한 줄로 재어 상자가 모자라고, 줄 나눔이 span 구조
      밖에서 일어나 정렬·우측정렬(RightAlign)·구분선 계산이 전부 어긋난다. }
    LSpan := Default(THtmlSpan);
    { 엔티티를 푼다 — 마크업 안에서 「<」 를 쓰려면 &lt; 로 적는데, 풀지 않으면 그 글자가 화면에 그대로 보인다. }
    LSpan.Text := HtmlDecodeEntities(AFlushText.Replace(#13#10, ' ').Replace(#13, ' ').Replace(#10, ' '));
    LSpan.Bold := LBold;
    LSpan.Italic := LItalic;
    LSpan.Mono := LMono;
    LSpan.Kbd := LKbd;
    LSpan.RightAlign := LRight;
    LSpan.Color := LColor;
    LList.Add(LSpan);
  end;

  procedure AddNewLine;
  begin
    LSpan := Default(THtmlSpan);
    LSpan.NewLine := True;
    LList.Add(LSpan);
  end;

begin
  LBody := AText;
  if LBody.StartsWith(HTML_PREFIX, True) then
    LBody := Copy(LBody, Length(HTML_PREFIX) + 1);

  LList := TList<THtmlSpan>.Create;
  LColorStack := TStack<TColor>.Create;
  try
    LBold := False;
    LItalic := False;
    LMono := False;
    LKbd := False;
    LRight := False;
    LColor := ADefaultColor;
    LPos := 1;
    LLen := Length(LBody);

    while LPos <= LLen do
    begin
      if LBody[LPos] = '<' then
      begin
        var LTagEnd := Pos('>', LBody, LPos);
        if LTagEnd = 0 then
        begin
          FlushText(Copy(LBody, LPos));
          Break;
        end;

        var LTag := Copy(LBody, LPos + 1, LTagEnd - LPos - 1).Trim.ToLower;
        LPos := LTagEnd + 1;

        if LTag = 'b' then
          LBold := True
        else
        if LTag = '/b' then
          LBold := False
        else
        if LTag = 'i' then
          LItalic := True
        else
        if LTag = '/i' then
          LItalic := False
        else
        if LTag = 'code' then
          LMono := True
        else
        if LTag = '/code' then
          LMono := False
        else
        if LTag = 'kbd' then
          LKbd := True
        else
        if LTag = '/kbd' then
          LKbd := False
        else
        if LTag = 'right' then
          LRight := True
        else
        if LTag = '/right' then
          LRight := False
        else
        if (LTag = 'hr') or LTag.StartsWith('hr ') then
        begin
          { HRule 스팬은 그 자체로 한 줄 — 앞 줄을 끝내고 자신의 줄을 차지한다.
            별도 NewLine 을 붙이지 않는다 (draw/calc 가 HRule 을 줄 단위로 처리). }
          LSpan := Default(THtmlSpan);
          LSpan.HRule := True;
          LSpan.HRuleDotted := LTag.Contains('dotted');
          LSpan.Color := LColor;
          LList.Add(LSpan);
        end
        else
        if (LTag = 'br') or (LTag = 'br/') or (LTag = 'br /') then
          AddNewLine
        else
        if LTag.StartsWith('span') then
        begin
          LColorStack.Push(LColor);
          var LStylePos := Pos('color:', LTag);
          if LStylePos > 0 then
          begin
            var LColorStr := Copy(LTag, LStylePos + 6);
            LColorStr := LColorStr.Replace('''', '').Replace('"', '')
              .Replace(';', '').Replace('>', '').Trim;
            if LColorStr.StartsWith('#') and (Length(LColorStr) >= 7) then
            begin
              var LR := StrToIntDef('$' + Copy(LColorStr, 2, 2), 0);
              var LG := StrToIntDef('$' + Copy(LColorStr, 4, 2), 0);
              var LB := StrToIntDef('$' + Copy(LColorStr, 6, 2), 0);
              LColor := TColor(RGB(LR, LG, LB));
            end;
          end;
        end
        else
        if LTag = '/span' then
        begin
          if LColorStack.Count > 0 then
            LColor := LColorStack.Pop;
        end;
      end
      else
      begin
        var LStart := LPos;
        while (LPos <= LLen) and (LBody[LPos] <> '<') do
          Inc(LPos);
        FlushText(Copy(LBody, LStart, LPos - LStart));
      end;
    end;

    Result := LList.ToArray;
  finally
    LColorStack.Free;
    LList.Free;
  end;
end;

{ ---- D2D ---- }

class function THtmlRenderer.CalcSpansSize(AD2D: TD2DCanvas; const ASpans: TArray<THtmlSpan>;
  const AFont: string; AFontSize: Integer; const AMonoFont: string): TSize;
var
  LX, LMaxX, LY, LLineH: Integer;
begin
  AD2D.SetFont(AFont, AFontSize);
  LX := 0;
  LY := 0;
  LMaxX := 0;
  LLineH := AD2D.TextHeight('Ag');

  for var I := 0 to High(ASpans) do
  begin
    if ASpans[I].NewLine or ASpans[I].HRule then
    begin
      if LX > LMaxX then
        LMaxX := LX;
      LX := 0;
      Inc(LY, LLineH + MulDiv(2, AD2D.PPI, 96));
      if ASpans[I].HRule then
        Inc(LY, LLineH + MulDiv(2, AD2D.PPI, 96));  { HRule 은 앞 줄을 끝내고 자신의 줄을 추가로 차지 }
      Continue;
    end;

    if ASpans[I].Kbd then
    begin
      Inc(LX, AD2D.MeasureKbdCap(ASpans[I].Text));
      if ASpans[I].RightAlign then
        Inc(LX, MulDiv(16, AD2D.PPI, 96));  { 좌측 텍스트와 시각적 갭 }
    end
    else
    begin
      if ASpans[I].Mono then
        AD2D.SetFont(AMonoFont, AFontSize, ASpans[I].Bold)
      else
        AD2D.SetFont(AFont, AFontSize, ASpans[I].Bold);
      Inc(LX, AD2D.TextWidth(ASpans[I].Text));
    end;
  end;

  if LX > LMaxX then
    LMaxX := LX;

  AD2D.SetFont(AFont, AFontSize);

  Result.cx := LMaxX;
  Result.cy := LY + LLineH;
end;

function HtmlTextCalcSizeD2D(const ASpans: TArray<THtmlSpan>; const AFont: string;
  AFontSize: Integer; const AMonoFont: string; APPI: Integer): TSize;
var
  LD2D: TD2DCanvas;
begin
  { CalcHtmlSpansSize 는 DirectWrite 레이아웃 메트릭만 사용하므로 렌더 타깃(BeginDraw)
    없이 측정 전용 캔버스로 호출할 수 있다. }
  LD2D := TD2DCanvas.Create;

  { 주의: 재는 배율과 그리는 배율이 같아야 한다 — 갈리면 고배율에서 상자가 글자보다 작게
    잡혀 글자가 잘린다. 여기는 컨트롤이 아니라 자유 함수라 배율을 알 수 없으므로
    호출자가 자기 CurrentPPI 를 넘긴다. 0 이면 캔버스 기본값(주 모니터 배율)을 쓴다. }
  if APPI > 0 then
  begin
    LD2D.PPI := APPI;
  end;

  try
    Result := THtmlRenderer.CalcSpansSize(LD2D, ASpans, AFont, AFontSize, AMonoFont);
  finally
    LD2D.Free;
  end;
end;

class function THtmlRenderer.WrapSpans(AD2D: TD2DCanvas; const ASpans: TArray<THtmlSpan>;
  AWidth: Integer; const AFont: string; AFontSize: Integer;
  const AMonoFont: string): TArray<THtmlSpan>;

  procedure UseFont(const ASpan: THtmlSpan);
  begin
    if ASpan.Mono then
    begin
      AD2D.SetFont(AMonoFont, AFontSize, ASpan.Bold);
    end
    else
    begin
      AD2D.SetFont(AFont, AFontSize, ASpan.Bold);
    end;
  end;

  { 남은 폭에 들어가는 가장 긴 앞부분의 길이. 하나도 못 넣으면 0. }
  function FitLength(const ASpan: THtmlSpan; const AText: string; AAvail: Integer): Integer;
  begin
    UseFont(ASpan);

    if AD2D.TextWidth(AText) <= AAvail then
    begin
      Exit(Length(AText));
    end;

    Result := 0;

    { 이분 탐색을 쓰지 않는다 — 안내문 한 줄 길이라 선형으로 충분하고, 폭이 글자 수에
      비례하지 않는(합자·커닝) 글꼴에서 이분 탐색은 경계에서 한 글자씩 어긋난다. }
    for var I := 1 to Length(AText) do
    begin
      if AD2D.TextWidth(Copy(AText, 1, I)) > AAvail then
      begin
        Break;
      end;

      Result := I;
    end;
  end;

  { 끊기 좋은 자리 — 마지막 공백 다음. 없으면 0(글자 단위로 끊는다). }
  function BreakAt(const AText: string; ALimit: Integer): Integer;
  begin
    Result := 0;

    for var I := ALimit downto 1 do
    begin
      if AText[I] = ' ' then
      begin
        Exit(I);
      end;
    end;
  end;

begin
  Result := ASpans;

  if (AWidth <= 0) or (Length(ASpans) = 0) then
  begin
    Exit;
  end;

  Result := nil;

  var LX := 0;

  for var I := 0 to High(ASpans) do
  begin
    var LSpan := ASpans[I];

    if LSpan.NewLine or LSpan.HRule then
    begin
      LX := 0;
    end;

    { 통째로 한 덩어리여야 뜻이 통하는 것들은 쪼개지 않는다. }
    if LSpan.HRule or LSpan.RightAlign or LSpan.Kbd or (LSpan.Text = '') then
    begin
      Result := Result + [LSpan];

      if not (LSpan.HRule or LSpan.NewLine) then
      begin
        if LSpan.Kbd then
        begin
          Inc(LX, AD2D.MeasureKbdCap(LSpan.Text));
        end;
      end;

      Continue;
    end;

    var LRest := LSpan.Text;

    while LRest <> '' do
    begin
      var LFit := FitLength(LSpan, LRest, AWidth - LX);

      { 이 줄에는 한 글자도 안 들어간다 — 줄을 바꾸고 다시 잰다.
        주의: 줄 첫머리에서도 안 들어가면 한 글자는 강제로 넣는다(안 그러면 무한 반복). }
      if LFit = 0 then
      begin
        if LX > 0 then
        begin
          var LBreak := Default(THtmlSpan);
          LBreak.NewLine := True;
          LBreak.Color := LSpan.Color;
          Result := Result + [LBreak];
          LX := 0;

          Continue;
        end;

        LFit := 1;
      end;

      if LFit < Length(LRest) then
      begin
        var LSpace := BreakAt(LRest, LFit);

        if LSpace > 0 then
        begin
          LFit := LSpace;
        end;
      end;

      var LPiece := LSpan;
      LPiece.Text := Copy(LRest, 1, LFit);
      LPiece.NewLine := False;
      Result := Result + [LPiece];

      UseFont(LSpan);
      Inc(LX, AD2D.TextWidth(LPiece.Text));

      LRest := Copy(LRest, LFit + 1, MaxInt);

      { 줄 첫머리의 공백은 지운다 — 접힌 자리에 빈칸이 남아 글이 밀려 보인다. }
      if (LRest <> '') and (LFit < Length(LSpan.Text)) then
      begin
        while (LRest <> '') and (LRest[1] = ' ') do
        begin
          LRest := Copy(LRest, 2, MaxInt);
        end;
      end;

      if LRest <> '' then
      begin
        var LBreak := Default(THtmlSpan);
        LBreak.NewLine := True;
        LBreak.Color := LSpan.Color;
        Result := Result + [LBreak];
        LX := 0;
      end;
    end;
  end;

  AD2D.SetFont(AFont, AFontSize);
end;

class procedure THtmlRenderer.DrawSpans(AD2D: TD2DCanvas; const ASpans: TArray<THtmlSpan>;
  const ARect: TRect; const AFont: string; AFontSize: Integer;
  const AMonoFont: string);
var
  LY, LLineH: Integer;
  { 폭에 맞춰 접은 사본 — 아래 중첩 함수들이 <b>이것</b>을 본다(원본이 아니다). }
  LSpans: TArray<THtmlSpan>;

  { 한 스팬의 너비 측정 (그리지 않음) }
  function MeasureSpan(const ASpan: THtmlSpan): Integer;
  begin
    if ASpan.Kbd then
      Result := AD2D.MeasureKbdCap(ASpan.Text)
    else
    begin
      if ASpan.Mono then
        AD2D.SetFont(AMonoFont, AFontSize, ASpan.Bold)
      else
        AD2D.SetFont(AFont, AFontSize, ASpan.Bold);
      Result := AD2D.TextWidth(ASpan.Text);
      AD2D.SetFont(AFont, AFontSize);
    end;
  end;

  { 한 스팬을 (AX, LY) 위치에 그린다. 그린 너비 반환. }
  function DrawSpan(const ASpan: THtmlSpan; AX: Integer): Integer;
  begin
    if ASpan.Kbd then
    begin
      { 주의: 캡 높이를 <캔버스에> 묻는다. 96DPI 상수 16 을 여기 적어 두면 배율이 안 걸린
        값과 견주게 되어 고DPI 에서 캡이 위로 치우친다. }
      var LKbdY := LY + (LLineH - AD2D.KbdCapHeight) div 2;
      var LCapBg := Theme('bg');
      Result := AD2D.DrawKbdCap(AX, LKbdY, ASpan.Text,
        Theme('text'), LCapBg.SubtleContrast, Theme('border'));
    end
    else
    begin
      if ASpan.Mono then
        AD2D.SetFont(AMonoFont, AFontSize, ASpan.Bold)
      else
        AD2D.SetFont(AFont, AFontSize, ASpan.Bold);
      AD2D.DrawText(ASpan.Text, AX, LY, ASpan.Color);
      Result := AD2D.TextWidth(ASpan.Text);
      AD2D.SetFont(AFont, AFontSize);
    end;
  end;

  { [AStart..AEnd] 범위의 스팬을 한 줄로 그린다 — RightAlign 우측 정렬, HRule 가로선. }
  procedure FlushLine(AStart, AEnd: Integer);
  var
    LRightWidth, LX: Integer;
  begin
    if LSpans[AStart].HRule then
    begin
      { 가로 구분선 — 행 높이 중간에 1px 라인 }
      var LMidY := LY + LLineH div 2;

      if LSpans[AStart].HRuleDotted then
      begin
        AD2D.DrawDashedHLine(ARect.Left, ARect.Right, LMidY, LSpans[AStart].Color, 1, 2, 0.45, 1.0);
      end
      else
      begin
        AD2D.DrawHLine(ARect.Left, ARect.Right, LMidY, LSpans[AStart].Color, 0.35, 1.0);
      end;

      Exit;
    end;

    { 1차 패스 — RightAlign 스팬 총 너비 }
    LRightWidth := 0;
    for var I := AStart to AEnd do
      if LSpans[I].RightAlign and not LSpans[I].HRule then
        Inc(LRightWidth, MeasureSpan(LSpans[I]));

    { 좌측 정렬 스팬 — 왼쪽부터 흐름 }
    LX := ARect.Left;
    for var I := AStart to AEnd do
      if (not LSpans[I].RightAlign) and (not LSpans[I].HRule) then
        Inc(LX, DrawSpan(LSpans[I], LX));

    { 우측 정렬 스팬 — 우측 끝에서 오른쪽 정렬 }
    if LRightWidth > 0 then
    begin
      LX := ARect.Right - LRightWidth;
      for var I := AStart to AEnd do
        if LSpans[I].RightAlign and not LSpans[I].HRule then
          Inc(LX, DrawSpan(LSpans[I], LX));
    end;
  end;

var
  LLineStart: Integer;
begin
  { 주의: <b>먼저 폭에 맞춰 접는다.</b> <c>&lt;br&gt;</c> 에서만 줄을 가르면 마크업이 든 긴 안내문이
    <b>한 줄로 그려지고 상자 밖이 잘린다</b>. }
  LSpans := WrapSpans(AD2D, ASpans, ARect.Width, AFont, AFontSize, AMonoFont);

  if Length(LSpans) = 0 then
  begin
    Exit;
  end;

  AD2D.SetFont(AFont, AFontSize);
  LLineH := AD2D.TextHeight('Ag');
  LY := ARect.Top + (ARect.Height - LLineH) div 2;

  { 복수 행인 경우 상단 정렬 — NewLine 또는 HRule 이 있으면 다중 행 }
  for var I := 0 to High(LSpans) do
  begin
    if LSpans[I].NewLine or LSpans[I].HRule then
    begin
      LY := ARect.Top;
      Break;
    end;
  end;

  LLineStart := 0;
  for var I := 0 to High(LSpans) do
  begin
    if LSpans[I].NewLine or LSpans[I].HRule then
    begin
      if I > LLineStart then
        FlushLine(LLineStart, I - 1);
      Inc(LY, LLineH + MulDiv(2, AD2D.PPI, 96));
      if LSpans[I].HRule then
      begin
        { HRule 은 앞 줄과 분리된 자신의 줄에 가로선을 그린다 }
        FlushLine(I, I);
        Inc(LY, LLineH + MulDiv(2, AD2D.PPI, 96));
      end;
      LLineStart := I + 1;
    end;
  end;
  if LLineStart <= High(LSpans) then
    FlushLine(LLineStart, High(LSpans));

  AD2D.SetFont(AFont, AFontSize);
end;
{$ENDREGION}

{$REGION '블록 문서 엔진'}
function HtmlTextToPlain(const AText: string): string;
begin
  { 마크업이 없으면 파서를 태울 이유가 없다 — 평문 경로는 그대로 통과. }
  if not HtmlTextHasMarkup(AText) then
  begin
    Exit(AText);
  end;

  var LSpans := HtmlTextParse(AText, clNone);
  var LSb := TStringBuilder.Create;
  try
    for var I := 0 to High(LSpans) do
    begin
      { <hr> 은 읽을 글자가 없다. }
      if LSpans[I].HRule then
      begin
        Continue;
      end;

      { 줄바꿈은 공백으로 바꾼다 — 안 그러면 앞뒤 낱말이 붙어 읽힌다. }
      if LSpans[I].NewLine and (LSb.Length > 0) then
      begin
        LSb.Append(' ');
      end;

      LSb.Append(LSpans[I].Text);
    end;

    Result := LSb.ToString.Trim;
  finally
    LSb.Free;
  end;
end;

function HtmlDecodeEntities(const AText: string): string;

  // 이름 있는 엔티티 하나. 모르는 이름이면 빈 글.
  function Named(const AName: string): string;
  begin
    if AName = 'lt' then
    begin
      Exit('<');
    end;

    if AName = 'gt' then
    begin
      Exit('>');
    end;

    if AName = 'amp' then
    begin
      Exit('&');
    end;

    if AName = 'quot' then
    begin
      Exit('"');
    end;

    if AName = 'apos' then
    begin
      Exit('''');
    end;

    if AName = 'nbsp' then
    begin
      Exit(' ');
    end;

    Result := '';
  end;

begin
  { 주의: 한 번 훑으며 푼다 — 이름마다 Replace 를 돌리면 「&amp;lt;」 처럼 이스케이프한 엔티티를 두 번 풀 위험이 순서에 달린다.
    숫자 엔티티(&#8226; · &#x2022;)도 푼다 — 글머리표·한글을 숫자로 적은 원문이 그대로 보였다. 모르는 것은 그대로 둔다. }
  if Pos('&', AText) = 0 then
  begin
    Exit(AText);
  end;

  var LSb := TStringBuilder.Create(Length(AText));
  try
    var I := 1;
    var LLen := Length(AText);
    while I <= LLen do
    begin
      if AText[I] <> '&' then
      begin
        LSb.Append(AText[I]);
        Inc(I);

        Continue;
      end;

      var LEnd := I + 1;
      while (LEnd <= LLen) and (LEnd - I <= 10) and (AText[LEnd] <> ';') and (AText[LEnd] <> '&') do
      begin
        Inc(LEnd);
      end;

      var LDecoded := '';
      if (LEnd <= LLen) and (AText[LEnd] = ';') then
      begin
        var LBody := Copy(AText, I + 1, LEnd - I - 1);
        if (Length(LBody) >= 2) and (LBody[1] = '#') then
        begin
          var LCode := 0;
          var LOk: Boolean;
          if (LBody[2] = 'x') or (LBody[2] = 'X') then
          begin
            LOk := TryStrToInt('$' + Copy(LBody, 3, MaxInt), LCode);
          end
          else
          begin
            LOk := TryStrToInt(Copy(LBody, 2, MaxInt), LCode);
          end;

          if LOk and (LCode > 0) and (LCode <= $10FFFF) then
          begin
            LDecoded := Char.ConvertFromUtf32(LCode);
          end;
        end
        else
        begin
          LDecoded := Named(LBody);
        end;
      end;

      if LDecoded <> '' then
      begin
        LSb.Append(LDecoded);
        I := LEnd + 1;
      end
      else
      begin
        LSb.Append('&');
        Inc(I);
      end;
    end;

    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

{ ---- 마크다운 → HTML ---- }

function MarkdownToHtml(const AMarkdown: string): string;
begin
  Result := System.Markdown.MarkdownToHtml(AMarkdown);
end;

{ ---- HTML(부분집합) → 블록 ---- }

type
  TOpenList = record
    Ordered: Boolean;
    Index: Integer;
  end;

function HtmlParseDoc(const AHtml: string;
  const AColors: THtmlDocColors): TArray<THtmlBlock>;
var
  LBlocks: TList<THtmlBlock>;
  LCur: THtmlBlock;
  LHasCur: Boolean;
  LBold, LItalic, LMono: Boolean;
  LColor: TColor;
  LHref: string;
  { 열린 목록들 — 안쪽 목록이 끝나면 바깥 목록의 번호가 이어진다. 깊이가 곧 들여쓰기다. }
  LLists: TArray<TOpenList>;
  LIndent, LQuotes: Integer;
  LInItem: Boolean;
  LPos, LLen: Integer;
  LRow: THtmlRow;
  LCell: THtmlCell;
  LInCell: Boolean;

  procedure NewBlock(AKind: THtmlBlockKind);
  begin
    LCur := Default(THtmlBlock);
    LCur.Kind := AKind;
    LCur.Indent := LIndent;
    { 항목 안의 둘째 문단·코드는 항목의 <b>글</b>에 맞춘다(항목은 글머리만큼 더 들어가 있다). }
    if LInItem and (AKind in [hbkPara, hbkCode]) then
    begin
      LCur.Indent := LIndent + 1;
    end;

    LHasCur := True;
  end;

  { 태그 이름 없는 글이 놓일 블록 — 인용 안에서는 인용이다. }
  procedure NewTextBlock;
  begin
    if LQuotes > 0 then
    begin
      NewBlock(hbkQuote);
    end
    else
    begin
      NewBlock(hbkPara);
    end;
  end;

  procedure OpenList(AOrdered: Boolean; AFirst: Integer);
  begin
    var LList: TOpenList;
    LList.Ordered := AOrdered;
    LList.Index := AFirst - 1;
    LLists := LLists + [LList];
    LIndent := Length(LLists);
    LInItem := False;
  end;

  procedure Flush;
  begin
    if LHasCur then
    begin
      LBlocks.Add(LCur);
      LHasCur := False;
    end;
  end;

  procedure AddRun(const AText: string);
  begin
    if AText = '' then
    begin
      Exit;
    end;

    var LRun := Default(THtmlRun);
    LRun.Text := HtmlDecodeEntities(AText);
    LRun.Bold := LBold;
    LRun.Italic := LItalic;
    LRun.Mono := LMono;
    LRun.Href := LHref;
    if LHref <> '' then
      LRun.Color := AColors.Link
    else
    if LMono then
      LRun.Color := AColors.Code
    else
      LRun.Color := LColor;
    if LInCell then
      LCell.Runs := LCell.Runs + [LRun]
    else
    begin
      if not LHasCur then
      begin
        NewTextBlock;
      end;

      LCur.Runs := LCur.Runs + [LRun];
    end;
  end;

  { <br> — 글자 없는 <b>줄바꿈 런</b>을 넣는다. }
  procedure AddLineBreak;
  begin
    var LRun := Default(THtmlRun);
    LRun.LineBreak := True;

    if LInCell then
    begin
      LCell.Runs := LCell.Runs + [LRun]
    end
    else
    begin
      { 주의: <b>문단이 아직 없으면 만든다</b> — 글 앞에 <c>&lt;br&gt;</c> 만 오는 경우가 있다.
        AddRun 과 같은 규칙이라야 둘의 결과가 갈리지 않는다. }
      if not LHasCur then
      begin
        NewTextBlock;
      end;

      LCur.Runs := LCur.Runs + [LRun];
    end;
  end;

begin
  LBlocks := TList<THtmlBlock>.Create;
  try
    LBold := False; LItalic := False; LMono := False;
    LColor := AColors.Text; LHref := '';
    LLists := nil; LIndent := 0; LQuotes := 0; LInItem := False;
    LHasCur := False; LInCell := False;
    LRow := Default(THtmlRow); LCell := Default(THtmlCell);
    LPos := 1; LLen := Length(AHtml);

    while LPos <= LLen do
    begin
      if AHtml[LPos] = '<' then
      begin
        var LTagEnd := Pos('>', AHtml, LPos);
        if LTagEnd = 0 then
        begin
          Break;
        end;

        var LRawTag := Copy(AHtml, LPos + 1, LTagEnd - LPos - 1).Trim;
        var LTag := LRawTag.ToLower;
        LPos := LTagEnd + 1;

        { 속성이 붙은 블록 태그(<td style=…>, <h2 id=…>)도 같은 태그다. }
        if not LTag.StartsWith('a') and not LTag.StartsWith('img') and not LTag.StartsWith('span') and
           (Pos(' ', LTag) > 0) then
        begin
          LTag := Copy(LTag, 1, Pos(' ', LTag) - 1);
        end;

        if (LTag = 'p') then
        begin
          { <li><p> — 항목의 첫 문단이다. 새 블록을 만들면 글머리만 남는다. }
          if not (LHasCur and (LCur.Kind = hbkList) and (Length(LCur.Runs) = 0)) then
          begin
            Flush;
            NewTextBlock;
          end;
        end
        else if (LTag = '/p') then Flush
        else
        if (Length(LTag) = 2) and (LTag[1] = 'h') and CharInSet(LTag[2], ['1'..'6']) then
          begin Flush; NewBlock(hbkHeading); LCur.HeadLevel := Ord(LTag[2]) - Ord('0'); end
        else
        if (Length(LTag) = 3) and (LTag[1] = '/') and (LTag[2] = 'h') and CharInSet(LTag[3], ['1'..'6']) then
          Flush
        else if (LTag = 'ul') then begin Flush; OpenList(False, 1); end
        else
        if (LTag = 'ol') then
        begin
          Flush;
          var LFirst := 1;
          var LStartPos := Pos('start="', LRawTag.ToLower);
          if LStartPos > 0 then
          begin
            LFirst := StrToIntDef(Copy(LRawTag, LStartPos + 7, PosEx('"', LRawTag, LStartPos + 7) - LStartPos - 7), 1);
          end;

          OpenList(True, LFirst);
        end
        else
        if (LTag = '/ul') or (LTag = '/ol') then
        begin
          Flush;
          if LLists <> nil then
          begin
            SetLength(LLists, High(LLists));
          end;

          { 안쪽 목록이 끝나면 다시 바깥 항목 안이다. }
          LIndent := Length(LLists);
          LInItem := LIndent > 0;
        end
        else
        if (LTag = 'li') then
        begin
          Flush;
          { <ul> 없이 온 항목 }
          if LLists = nil then
          begin
            OpenList(False, 1);
          end;

          Inc(LLists[High(LLists)].Index);
          NewBlock(hbkList);
          LCur.Ordered := LLists[High(LLists)].Ordered;
          LCur.ListIndex := LLists[High(LLists)].Index;
          LInItem := True;
        end
        else if (LTag = '/li') then begin Flush; LInItem := False; end
        else if (LTag = 'blockquote') then begin Flush; Inc(LQuotes); end
        else if (LTag = '/blockquote') then begin Flush; if LQuotes > 0 then Dec(LQuotes); end
        else if (LTag = 'hr') or (LTag = 'hr/') then begin Flush; NewBlock(hbkRule); Flush; end
        else if (LTag = 'br') or (LTag = 'br/') then AddLineBreak
        else
        if (LTag = 'pre') then
        begin
          Flush; NewBlock(hbkCode);
          var LEndPre := Pos('</pre>', LowerCase(AHtml), LPos);
          if LEndPre = 0 then
          begin
            LEndPre := LLen + 1;
          end;

          var LCode := Copy(AHtml, LPos, LEndPre - LPos);
          { <pre><code> — 안쪽 태그는 글이 아니다. }
          if LCode.StartsWith('<code', True) and (Pos('>', LCode) > 0) then
          begin
            LCode := Copy(LCode, Pos('>', LCode) + 1);
            if LCode.TrimRight.EndsWith('</code>', True) then
            begin
              LCode := LCode.TrimRight;
              LCode := Copy(LCode, 1, Length(LCode) - Length('</code>'));
            end;
          end;

          LCode := HtmlDecodeEntities(LCode);
          while LCode.EndsWith(#10) do
          begin
            LCode := Copy(LCode, 1, Length(LCode) - 1);
          end;

          while LCode.StartsWith(#10) do
          begin
            LCode := Copy(LCode, 2, MaxInt);
          end;

          LCur.CodeLines := LCode.Split([#10]);
          Flush;
          LPos := LEndPre + 6;
        end
        else if (LTag = 'table') then begin Flush; NewBlock(hbkTable); end
        else if (LTag = '/table') then Flush
        else if (LTag = 'tr') then LRow := Default(THtmlRow)
        else
        if (LTag = '/tr') then
        begin
          if LHasCur and (LCur.Kind = hbkTable) then
            LCur.Rows := LCur.Rows + [LRow];
        end
        else
        if (LTag = 'td') or (LTag = 'th') then
        begin
          LCell := Default(THtmlCell);
          LCell.IsHeader := (LTag = 'th');
          var LCellTag := LRawTag.ToLower.Replace(' ', '');
          if LCellTag.Contains('text-align:right') or LCellTag.Contains('align="right"') then
            LCell.Alignment := taRightJustify
          else if LCellTag.Contains('text-align:center') or LCellTag.Contains('align="center"') then
            LCell.Alignment := taCenter;
          LInCell := True;
        end
        else
        if (LTag = '/td') or (LTag = '/th') then
        begin
          LRow.Cells := LRow.Cells + [LCell];
          LInCell := False;
        end
        else
        if LTag.StartsWith('img') then
        begin
          Flush; NewBlock(hbkImage);
          var LSP := Pos('src="', LTag);
          if LSP > 0 then
          begin
            var LSQ := PosEx('"', LRawTag, LSP + 5);
            if LSQ > 0 then
            begin
              LCur.ImgSrc := HtmlDecodeEntities(Copy(LRawTag, LSP + 5, LSQ - LSP - 5));
            end;

          end;
          var LAP := Pos('alt="', LTag);
          if LAP > 0 then
          begin
            var LAQ := PosEx('"', LRawTag, LAP + 5);
            if LAQ > 0 then
            begin
              LCur.ImgAlt := HtmlDecodeEntities(Copy(LRawTag, LAP + 5, LAQ - LAP - 5));
            end;

          end;
          Flush;
        end
        else if (LTag = 'b') or (LTag = 'strong') then LBold := True
        else if (LTag = '/b') or (LTag = '/strong') then LBold := False
        else if (LTag = 'i') or (LTag = 'em') then LItalic := True
        else if (LTag = '/i') or (LTag = '/em') then LItalic := False
        else if (LTag = 'code') then LMono := True
        else if (LTag = '/code') then LMono := False
        else
        if LTag.StartsWith('a ') or (LTag = 'a') then
        begin
          var LHP := Pos('href', LTag);
          if LHP > 0 then
          begin
            var LQ1 := PosEx('"', LRawTag, LHP);
            if LQ1 > 0 then
            begin
              var LQ2 := PosEx('"', LRawTag, LQ1 + 1);
              if LQ2 > 0 then
              begin
                LHref := HtmlDecodeEntities(Copy(LRawTag, LQ1 + 1, LQ2 - LQ1 - 1));
              end;

            end;
          end;
        end
        else if (LTag = '/a') then LHref := ''
        else
        if LTag.StartsWith('span') then
        begin
          var LCP := Pos('color:', LTag);
          if LCP > 0 then
          begin
            var LCS := Copy(LTag, LCP + 6).Replace('"', '').Replace('''', '')
              .Replace(';', '').Replace('>', '').Trim;
            if LCS.StartsWith('#') and (Length(LCS) >= 7) then
              LColor := TColor(RGB(
                StrToIntDef('$' + Copy(LCS, 2, 2), 0),
                StrToIntDef('$' + Copy(LCS, 4, 2), 0),
                StrToIntDef('$' + Copy(LCS, 6, 2), 0)));
          end;
        end
        else if (LTag = '/span') then LColor := AColors.Text;
      end
      else
      begin
        var LStart := LPos;
        while (LPos <= LLen) and (AHtml[LPos] <> '<') do
        begin
          Inc(LPos);
        end;

        var LText := Copy(AHtml, LStart, LPos - LStart);
        { 블록 사이 공백/개행은 무시, 블록 내 텍스트만 }
        if LText.Trim <> '' then
          AddRun(LText.Replace(#13, '').Replace(#10, ' '))
        else
        if LHasCur and (Length(LCur.Runs) > 0) then
          AddRun(' ');
      end;
    end;
    Flush;
    Result := LBlocks.ToArray;
  finally
    LBlocks.Free;
  end;
end;

{ ---- 문서 렌더 (워드랩/스크롤) ---- }

class function THtmlRenderer.RenderDoc(AD2D: TD2DCanvas; const ABlocks: TArray<THtmlBlock>;
  const AContentRect: TRect; AScrollY: Integer; const AFont: string;
  AFontSize: Integer; const AMonoFont: string; const AColors: THtmlDocColors;
  AMeasureOnly: Boolean; const AGetImage: TFunc<string, ID2D1Bitmap>;
  AMarginX: Integer; AMarginY: Integer; ALinks: TList<THtmlLinkHit>;
  AWords: TList<THtmlWordHit>; AHitsOnly: Boolean): Integer;
const
  CMargin = 14; CParaGap = 10; CHeadGapTop = 16; CListIndent = 24;
  { 주의: 목록이 끝난 뒤의 간격. <b>문단 사이(10)보다 넓다</b> — 항목끼리는 붙어 있으므로
    같은 값을 주면 다음 문단이 <b>마지막 항목처럼</b> 보인다.
    한 줄 높이쯤 되어야 눈이 덩이를 가른다. }
  CListEndGap = 18;
  CQuoteIndent = 14; CCodePad = 8; CCodeGap = 10; CCellPad = 6; CTableGap = 10;
var
  LLeft, LRight, LCY: Integer;
  { 마지막 블록이 <b>끝에</b> 더한 간격. 다음 블록과의 사이를 띄는 값이므로
    마지막 뒤에는 뜻이 없다 — 그대로 두면 <b>아래 여백이 위보다 넓어</b> 글이 위로
    기울어 보인다(여백을 0 으로 둔 좀은 칸에서 바로 드러난다). }
  LTailGap: Integer;

  // 주의: 여기 치수(여백·간격·들여쓰기)는 96DPI 논리값이다 — 글자는 AD2D.PPI 로 커지므로 같은 배율로 올린다.
  function Px(AValue: Integer): Integer;
  begin
    Result := MulDiv(AValue, AD2D.PPI, 96);
  end;

  function HeadScale(ALevel: Integer): Integer;
  begin
    case ALevel of
      1: Result := Round(AFontSize * 1.9);
      2: Result := Round(AFontSize * 1.55);
      3: Result := Round(AFontSize * 1.3);
      4: Result := Round(AFontSize * 1.15);
      5: Result := AFontSize;
    else
    begin
      Result := Round(AFontSize * 0.95);
    end;

    end;
  end;

  { 폭에 안 들어가는 글을 <b>글자에서</b> 끊는다 — 공백 없는 긴 주소·코드 줄·붙여 쓴 글. 들어가면 그대로 한 조각이다.
    글꼴이 이미 맞춰져 있어야 한다. }
  function PiecesToFit(const AText: string; AWidth: Integer): TArray<string>;
  begin
    { 재지 않고도 들어갈 것이 분명한 글 — 한 글자는 가장 큰 제목에서도 글꼴 크기의 세 배를 넘지 않는다. }
    if (Length(AText) * Px(AFontSize) * 3 <= AWidth) or (AD2D.TextWidth(AText) <= AWidth) then
    begin
      Exit([AText]);
    end;

    Result := nil;
    var LRest := AText;
    while LRest <> '' do
    begin
      { 들어가는 가장 긴 앞부분 }
      var LFits := 1;
      var LTooLong := Length(LRest) + 1;
      while LTooLong - LFits > 1 do
      begin
        var LTry := (LFits + LTooLong) div 2;
        if AD2D.TextWidth(Copy(LRest, 1, LTry)) <= AWidth then
        begin
          LFits := LTry;
        end
        else
        begin
          LTooLong := LTry;
        end;
      end;

      { 주의: 서로게이트 쌍을 가르지 않는다. }
      if (LFits < Length(LRest)) and (LRest[LFits] >= #$D800) and (LRest[LFits] <= #$DBFF) then
      begin
        LFits := if LFits > 1 then LFits - 1 else 2;
      end;

      Result := Result + [Copy(LRest, 1, LFits)];
      Delete(LRest, 1, LFits);
    end;
  end;

  { <param name="AUnderFrom">밑줄을 <b>여기서부터</b> 긋는다(<c>-1</c> 이면 낱말 왼끝).
      주의: <b>낱말 사이 공백을 메우는 값</b>이다 — 아래 <c>FlowRuns</c> 주석 참조. }
  procedure DrawWordIfVisible(const AWord: string; AX, AContentY, ALineH: Integer;
    AColor: TColor; AUnderline: Boolean; const AHref: string = '';
    AUnderFrom: Integer = -1; AJoined: Boolean = False);
  begin
    if AMeasureOnly then
    begin
      Exit;
    end;

    var LScreenY := AContentRect.Top + AContentY - AScrollY;
    if (LScreenY + ALineH < AContentRect.Top) or (LScreenY > AContentRect.Bottom) then
      Exit;
    if not AHitsOnly then
      AD2D.DrawText(AWord, AX, LScreenY, AColor);

    var LW := AD2D.TextWidth(AWord);

    { 주의: <b>밑줄은 앞 낱말에서 <u>이어 온다</u></b>. 글은 낱말
      단위로 그리는데 밑줄까지 낱말 폭으로 끊으면 <b>공백마다 이가 빠져</b> 여러 낱말짜리
      링크가 점선처럼 보인다. <c>AUnderFrom</c> 이 앞 낱말의 오른끝이라 그 사이가 메워진다.
      주의: <b>줄이 바뀌면 이어지지 않는다</b> — 부르는 쪽이 같은 줄일 때만 값을 준다. }
    var LFrom := AX;
    if (AUnderFrom >= 0) and (AUnderFrom < AX) then
    begin
      LFrom := AUnderFrom;
    end;

    if AUnderline and not AHitsOnly then
    begin
      AD2D.DrawLine(LFrom, LScreenY + ALineH - Px(2), AX + LW,
        LScreenY + ALineH - Px(2), AColor, 0.7);
    end;

    // 주의: <b>보이는 조각만</b> 담는다 — 위에서 이미 걸러 나갔으므로 여기 온 것은 화면에
    //   있는 글자다. 안 보이는 것까지 담으면 스크롤 밖 좌표로 히트테스트가 맞아 버린다.
    if (AHref <> '') and Assigned(ALinks) then
    begin
      { 주의: <b>누를 자리도 밑줄과 같이 넓힌다</b> — 밑줄이 이어져 보이는데 그 위만
        안 눌리면 「가끔 안 열린다」가 된다. }
      var LHit: THtmlLinkHit;
      LHit.Rect := Rect(LFrom, LScreenY, AX + LW, LScreenY + ALineH);
      LHit.Href := AHref;
      ALinks.Add(LHit);
    end;

    { 낱말 조각 — 글자를 긁어 고르는 쪽이 쓴다. 링크 여부와 무관하게 전부 담는다. }
    if Assigned(AWords) then
    begin
      { 주의: 여기는 <b>넓히지 않는다</b> — 글자를 긁어 고르는 쪽이 쓰는 값이라, 공백까지
        낱말에 넣으면 선택 범위가 어긋난다. }
      var LWord: THtmlWordHit;
      LWord.Rect := Rect(AX, LScreenY, AX + LW, LScreenY + ALineH);
      LWord.Text := AWord;
      LWord.Order := AWords.Count;
      LWord.Joined := AJoined;
      LWord.Stops := SCMeasureStops(AD2D, AWord, AX);
      AWords.Add(LWord);
    end;
  end;

  { 런 배열을 [AL..AR] 폭으로 워드랩하며 그린다. ABaseSize/ABoldAll 적용. }
  procedure FlowRuns(const ARuns: TArray<THtmlRun>; AL, AR, ABaseSize: Integer;
    ABoldAll: Boolean; ADefColor: TColor);
  begin
    AD2D.SetFont(AFont, ABaseSize, ABoldAll);
    var LLineH := AD2D.TextHeight('Ag') + Px(2);
    var LX := AL;
    { 주의: 같은 줄에서 <b>이어지는 링크</b>의 앞 낱말 오른끝. 밑줄을 공백 위로 이어
      긋는 데 쓴다 — 줄이 바뀌거나 링크가 끊기면 <c>-1</c> 로 되돌린다. }
    var LPrevRight := -1;
    var LPrevY := -1;
    var LPrevHref := '';
    { 앞 조각에 공백 없이 이어지는가 — 굵은 글자 바로 뒤의 쉼표처럼 런이 바뀌는 자리다. }
    var LJoined := False;
    for var R := 0 to High(ARuns) do
    begin
      var LRun := ARuns[R];
      var LFam := AFont;
      if LRun.Mono then
      begin
        LFam := AMonoFont;
      end;

      AD2D.SetFont(LFam, ABaseSize, ABoldAll or LRun.Bold);
      var LCol := ADefColor;
      if LRun.Color <> 0 then
      begin
        LCol := LRun.Color;
      end;

      if LRun.Href <> '' then
      begin
        LCol := AColors.Link;
      end;

      { <br> — 글자 없이 줄만 바꾼다. }
      if LRun.LineBreak then
      begin
        LCY := LCY + LLineH;
        LX := AL;
        LJoined := False;

        Continue;
      end;

      var LWords := LRun.Text.Split([' ']);
      for var W := 0 to High(LWords) do
      begin
        if (W > 0) then
        begin
          { 단어 사이 공백 }
          var LSpaceW := AD2D.TextWidth(' ');
          LX := LX + LSpaceW;
          LJoined := False;
        end;
        if LWords[W] = '' then
        begin
          Continue;
        end;

        for var LPiece in PiecesToFit(LWords[W], AR - AL) do
        begin
          var LWW := AD2D.TextWidth(LPiece);
          if (LX + LWW > AR) and (LX > AL) then
          begin
            LCY := LCY + LLineH;
            LX := AL;
          end;

          { 앞 낱말과 <b>같은 줄·같은 링크</b>일 때만 그 사이를 메운다. }
          var LUnderFrom := -1;
          if (LRun.Href <> '') and (LPrevRight >= 0) and (LPrevY = LCY) and
             (LPrevHref = LRun.Href) then
          begin
            LUnderFrom := LPrevRight;
          end;

          DrawWordIfVisible(LPiece, LX, LCY, LLineH, LCol, LRun.Href <> '',
            LRun.Href, LUnderFrom, LJoined);
          LX := LX + LWW;
          LJoined := True;

          if LRun.Href <> '' then
          begin
            { 주의: <c>LX</c> 는 <b>이미</b> 낱말 끝이다 — 여기서 <c>LWW</c> 를 다시 더하면
              오른끕이 한 낱말만큼 밀려 <b>다음 낱말보다 뒤</b>가 되고, 그럼
              「앞 낱말이 왼쪽에 있다」는 검사가 거짓이 되어 <b>밑줄이 그대로 끕긴다</b>. }
            LPrevRight := LX;
            LPrevY := LCY;
            LPrevHref := LRun.Href;
          end
          else
          begin
            LPrevRight := -1;
            LPrevHref := '';
          end;
        end;
      end;
    end;
    LCY := LCY + LLineH;
  end;

  { 표 셀: [AL..AR] 폭으로 AStartCY 부터 워드랩. ADraw 시에만 그림. 셀 높이 반환. }
  function CellFlow(const ARuns: TArray<THtmlRun>; AL, AR, AStartCY: Integer;
    ADraw: Boolean): Integer;
  begin
    AD2D.SetFont(AFont, AFontSize, False);
    var LLineH := AD2D.TextHeight('Ag') + Px(2);
    var LX := AL;
    var LY := AStartCY;
    { 주의: 같은 줄에서 <b>이어지는 링크</b>의 앞 낱말 오른끝. 밑줄을 공백 위로 이어
      긋는 데 쓴다 — 줄이 바뀌거나 링크가 끊기면 <c>-1</c> 로 되돌린다. }
    var LPrevRight := -1;
    var LPrevY := -1;
    var LPrevHref := '';
    { 앞 조각에 공백 없이 이어지는가 — 굵은 글자 바로 뒤의 쉼표처럼 런이 바뀌는 자리다. }
    var LJoined := False;
    for var R := 0 to High(ARuns) do
    begin
      var LRun := ARuns[R];
      var LFam := AFont;
      if LRun.Mono then
      begin
        LFam := AMonoFont;
      end;

      AD2D.SetFont(LFam, AFontSize, LRun.Bold);
      var LCol := AColors.Text;
      if LRun.Color <> 0 then
      begin
        LCol := LRun.Color;
      end;

      if LRun.Href <> '' then
      begin
        LCol := AColors.Link;
      end;

      { <br> — 셀 안에서도 줄을 바꾼다. 주의: 문단 경로만 고치면 표 안에서만 조용히 옛 동작이
        남는다(같은 태그가 자리에 따라 다르게 동작하는 것이 가장 찾기 어려운 어긋남이다). }
      if LRun.LineBreak then
      begin
        LY := LY + LLineH;
        LX := AL;
        LJoined := False;

        Continue;
      end;

      var LWords := LRun.Text.Split([' ']);
      for var W := 0 to High(LWords) do
      begin
        if W > 0 then
        begin
          LX := LX + AD2D.TextWidth(' ');
          LJoined := False;
        end;

        if LWords[W] = '' then
        begin
          Continue;
        end;

        for var LPiece in PiecesToFit(LWords[W], AR - AL) do
        begin
          var LWW := AD2D.TextWidth(LPiece);
          if (LX + LWW > AR) and (LX > AL) then
          begin
            LY := LY + LLineH;
            LX := AL;
          end;

          { 앞 낱말과 <b>같은 줄·같은 링크</b>일 때만 그 사이를 메운다. }
          var LUnderFrom := -1;
          if (LRun.Href <> '') and (LPrevRight >= 0) and (LPrevY = LY) and
             (LPrevHref = LRun.Href) then
          begin
            LUnderFrom := LPrevRight;
          end;

          if ADraw then
          begin
            DrawWordIfVisible(LPiece, LX, LY, LLineH, LCol, LRun.Href <> '',
              LRun.Href, LUnderFrom, LJoined);
          end;

          LX := LX + LWW;
          LJoined := True;

          if LRun.Href <> '' then
          begin
            { 주의: <c>LX</c> 는 <b>이미</b> 낱말 끝이다 — 여기서 <c>LWW</c> 를 다시 더하면
              오른끕이 한 낱말만큼 밀려 <b>다음 낱말보다 뒤</b>가 되고, 그럼
              「앞 낱말이 왼쪽에 있다」는 검사가 거짓이 되어 <b>밑줄이 그대로 끕긴다</b>. }
            LPrevRight := LX;
            LPrevY := LY;
            LPrevHref := LRun.Href;
          end
          else
          begin
            LPrevRight := -1;
            LPrevHref := '';
          end;
        end;
      end;
    end;
    Result := (LY - AStartCY) + LLineH + Px(CCellPad);
  end;

  { 셀 하나를 <b>줄바꿈 없이</b> 늘어놓았을 때의 폭. 열 너비를 정하는 재료다. }
  function CellNaturalWidth(const ARuns: TArray<THtmlRun>): Integer;
  begin
    Result := 0;

    var LLine := 0;

    for var R := 0 to High(ARuns) do
    begin
      var LRun := ARuns[R];

      { <br> 는 셀 안에서 줄을 바꾼다 — 가장 긴 줄이 그 셀의 자연 폭이다. }
      if LRun.LineBreak then
      begin
        Result := Max(Result, LLine);
        LLine := 0;

        Continue;
      end;

      var LFam := AFont;
      if LRun.Mono then
      begin
        LFam := AMonoFont;
      end;

      AD2D.SetFont(LFam, AFontSize, LRun.Bold);
      LLine := LLine + AD2D.TextWidth(LRun.Text);
    end;

    Result := Max(Result, LLine);
  end;

  { 가운데, 오른쪽 맞춤인 셀의 글이 왼끝에서 얼마나 밀려나는가. 한 줄에 안 들어가면 0. }
  function CellShift(const ACell: THtmlCell; AWidth: Integer): Integer;
  begin
    if ACell.Alignment = taLeftJustify then
      Exit(0);

    { 낱말마다 따로 잰 폭을 더해 그리므로 한 번에 잰 폭보다 조금 넓을 수 있다. }
    Result := Max(0, AWidth - CellNaturalWidth(ACell.Runs) - Px(2));
    if ACell.Alignment = taCenter then
      Result := Result div 2;
  end;

  { 열 경계 x 좌표 <c>ACols + 1</c> 개를 낸다(<c>[0]=AL</c>, <c>[ACols]=AR</c>).

    주의: <b><c>(AR - AL) div ACols</c> 로 <u>균등 분할</u>하지 않는다</b> — 「항목 | 값」처럼
    한쪽이 낱말 하나이고 다른 쪽이 경로·문장인 표가 흔한데, 균등으로 나누면 <b>짧은 쪽은
    절반을 비워 두고 긴 쪽은 잘린다</b>. 열 너비를 지정할 프로퍼티가 없어 부르는 쪽에서
    손쓸 방법도 없다. 내용 폭에 맞춘다. }
  function TableColumnEdges(const ARows: TArray<THtmlRow>; ACols, AL, AR: Integer): TArray<Integer>;
  begin
    var LAvail := AR - AL;

    { 열 하나가 글자 한 자도 못 그릴 만큼 좁아지지 않게 하는 바닥값. }
    var LMin := AFontSize * 3;

    var LNat: TArray<Integer>;
    SetLength(LNat, ACols);

    for var C := 0 to ACols - 1 do
    begin
      var LW := LMin;

      for var RI := 0 to High(ARows) do
      begin
        if C <= High(ARows[RI].Cells) then
        begin
          LW := Max(LW, CellNaturalWidth(ARows[RI].Cells[C].Runs) + 2 * Px(CCellPad));
        end;
      end;

      LNat[C] := LW;
    end;

    var LSum := 0;

    for var C := 0 to ACols - 1 do
    begin
      LSum := LSum + LNat[C];
    end;

    var LWidth: TArray<Integer>;
    SetLength(LWidth, ACols);

    if LSum <= LAvail then
    begin
      { 다 들어간다 — 남는 자리를 <b>비례해서</b> 나눠 준다. 표가 본문 폭을 그대로 채우되
        열 사이 비율은 내용이 정한 그대로 남는다. }
      for var C := 0 to ACols - 1 do
      begin
        LWidth[C] := (LNat[C] * LAvail) div LSum;
      end;
    end
    else
    begin
      { 주의: 모자랄 때는 <b>넓은 열부터</b> 깎는다(max-min fair). 비례로 깎으면 「항목」처럼
        원래 좁은 열까지 함께 좁아져 낱말이 세로로 쌓인다 — 정작 자리가 필요한 것은
        경로가 든 긴 열인데, 좁은 열을 깎아 봐야 그쪽에는 몇 픽셀 못 준다.
        제 몫(<c>LFair</c>)보다 덜 쓰는 열을 자연 폭 그대로 확정하고, 남은 자리를 나머지가
        다시 나눈다 — 더 확정되는 열이 없을 때까지 되풀이한다. }
      var LFixed: TArray<Boolean>;
      SetLength(LFixed, ACols);

      var LRemain := LAvail;
      var LOpen := ACols;
      var LChanged := True;

      while LChanged and (LOpen > 0) do
      begin
        LChanged := False;

        var LFair := LRemain div LOpen;

        for var C := 0 to ACols - 1 do
        begin
          if (not LFixed[C]) and (LNat[C] <= LFair) then
          begin
            LFixed[C] := True;
            LWidth[C] := LNat[C];
            LRemain := LRemain - LNat[C];
            Dec(LOpen);
            LChanged := True;
          end;
        end;
      end;

      if LOpen > 0 then
      begin
        var LEach := LRemain div LOpen;

        for var C := 0 to ACols - 1 do
        begin
          if not LFixed[C] then
          begin
            LWidth[C] := LEach;
          end;
        end;
      end;
    end;

    SetLength(Result, ACols + 1);
    Result[0] := AL;

    for var C := 0 to ACols - 1 do
    begin
      Result[C + 1] := Result[C] + LWidth[C];
    end;

    { 주의: 마지막 경계는 <b>반올림 오차를 무시하고</b> AR 에 못박는다 — 안 그러면 표의 오른쪽
      테두리가 본문 폭과 한두 픽셀 어긋나 표마다 다른 자리에서 끝난다. }
    Result[ACols] := AR;
  end;

begin
  { 주의: <b><c>AMarginX</c>·<c>AMarginY</c> 를 실제로 쓴다</b> — 본문이 상수
    <c>CMargin</c>(14)을 박아 쓰면 <c>ContentMarginY := 0</c> 을 세워도 아무 일도
    일어나지 않는다. 부르는 쪽은 값을 넘겼으니 되는 줄 알고, 컴파일러는 인자가 안 쓰인
    것을 경고하지 않는다(H2077 은 <b>대입한 지역변수</b>에만 붙는다).
    주의: <c>-1</c> 이 「기본값」이다 — <c>0</c> 은 「여백 없음」이라는 <b>뜻 있는 값</b>이라
    구별해야 한다. }
  var LMarginX := Px(AMarginX);
  if LMarginX < 0 then
  begin
    LMarginX := Px(CMargin);
  end;

  var LMarginY := Px(AMarginY);
  if LMarginY < 0 then
  begin
    LMarginY := Px(CMargin);
  end;

  LTailGap := 0;
  LLeft := AContentRect.Left + LMarginX;
  LRight := AContentRect.Right - LMarginX;
  LCY := LMarginY;

  for var B := 0 to High(ABlocks) do
  begin
    var LBlk := ABlocks[B];
    var LIndentPx := LBlk.Indent * Px(CListIndent);

    case LBlk.Kind of
      hbkRule:
        begin
          LCY := LCY + Px(CParaGap) div 2;
          if not AMeasureOnly and not AHitsOnly then
          begin
            var LSy := AContentRect.Top + LCY - AScrollY;
            if (LSy >= AContentRect.Top - 2) and (LSy <= AContentRect.Bottom) then
              AD2D.DrawLine(LLeft, LSy, LRight, LSy, AColors.Rule, 0.5);
          end;
          LCY := LCY + Px(CParaGap);
          LTailGap := Px(CParaGap);
        end;

      hbkHeading:
        begin
          LCY := LCY + Px(CHeadGapTop);
          FlowRuns(LBlk.Runs, LLeft, LRight, HeadScale(LBlk.HeadLevel), True, AColors.Text);
          LCY := LCY + Px(CParaGap) div 2;
          LTailGap := Px(CParaGap) div 2;
        end;

      hbkCode:
        begin
          AD2D.SetFont(AMonoFont, AFontSize, False);
          var LLineH := AD2D.TextHeight('Ag') + Px(2);
          var LCodeLeft := LLeft + LIndentPx;
          var LCodeWidth := LRight - LCodeLeft - Px(CCodePad) * 2;

          { 폭을 넘는 줄은 접는다 — 가로로 굴릴 자리가 없어, 접지 않으면 잘린 뒤를 읽을 길이 없다. }
          var LCodeRows: TArray<TArray<string>>;
          SetLength(LCodeRows, Length(LBlk.CodeLines));
          var LRowCount := 0;
          for var L := 0 to High(LBlk.CodeLines) do
          begin
            LCodeRows[L] := PiecesToFit(LBlk.CodeLines[L], LCodeWidth);
            LRowCount := LRowCount + Length(LCodeRows[L]);
          end;

          var LBlockH := LRowCount * LLineH + Px(CCodePad) * 2;
          if not AMeasureOnly then
          begin
            var LSy := AContentRect.Top + LCY - AScrollY;
            if (LSy + LBlockH >= AContentRect.Top) and (LSy <= AContentRect.Bottom) then
            begin
              if not AHitsOnly then
                AD2D.FillRect(Rect(LCodeLeft, LSy, LRight, LSy + LBlockH), AColors.CodeBg);
              var LCodeY := LSy + Px(CCodePad);
              for var LPieces in LCodeRows do
              begin
                for var LPieceNo := 0 to High(LPieces) do
                begin
                  { 보이는 줄만 — 긴 코드에서 안 보이는 수백 줄까지 재고 그리지 않는다. }
                  if (LCodeY + LLineH >= AContentRect.Top) and (LCodeY <= AContentRect.Bottom) then
                  begin
                    if not AHitsOnly then
                      AD2D.DrawText(LPieces[LPieceNo], LCodeLeft + Px(CCodePad), LCodeY, AColors.Code);

                    { 주의: 코드 줄도 <b>고를 수 있어야 한다</b> — 오히려 여기가 가장 자주 복사되는
                      자리다. 낱말로 쪼개지 않고 <b>줄째로</b> 담는다(코드는 공백이 뜻이라
                      쪼갰다가 이어 붙이면 들여쓰기가 사라진다). }
                    if Assigned(AWords) then
                    begin
                      var LCodeHit: THtmlWordHit;
                      LCodeHit.Rect := Rect(LCodeLeft + Px(CCodePad), LCodeY,
                        LCodeLeft + Px(CCodePad) + AD2D.TextWidth(LPieces[LPieceNo]), LCodeY + LLineH);
                      LCodeHit.Text := LPieces[LPieceNo];
                      LCodeHit.Order := AWords.Count;
                      LCodeHit.Joined := LPieceNo > 0;
                      LCodeHit.Stops := SCMeasureStops(AD2D, LPieces[LPieceNo],
                        LCodeLeft + Px(CCodePad));
                      AWords.Add(LCodeHit);
                    end;
                  end;

                  LCodeY := LCodeY + LLineH;
                end;
              end;
            end;
          end;
          LCY := LCY + LBlockH + Px(CCodeGap);
          LTailGap := Px(CCodeGap);
        end;

      hbkQuote:
        begin
          var LStartY := LCY;
          FlowRuns(LBlk.Runs, LLeft + Px(CQuoteIndent) + LIndentPx, LRight,
            AFontSize, False, AColors.Secondary);
          if not AMeasureOnly and not AHitsOnly then
          begin
            var LSy := AContentRect.Top + LStartY - AScrollY;
            AD2D.FillRect(Rect(LLeft, LSy - Px(2), LLeft + Px(3), AContentRect.Top + LCY - AScrollY),
              AColors.QuoteBar);
          end;
          LCY := LCY + Px(CParaGap) div 2;
          LTailGap := Px(CParaGap) div 2;
        end;

      hbkList:
        begin
          var LBullet: string;
          if LBlk.Ordered then
          begin
            LBullet := IntToStr(LBlk.ListIndex) + '.';
          end
          else
          begin
            LBullet := '•';
          end;

          if not AMeasureOnly and not AHitsOnly then
          begin
            AD2D.SetFont(AFont, AFontSize, False);
            var LSy := AContentRect.Top + LCY - AScrollY;
            if (LSy >= AContentRect.Top - 20) and (LSy <= AContentRect.Bottom) then
              AD2D.DrawText(LBullet, LLeft + LIndentPx + Px(CListIndent) - Px(18), LSy, AColors.Secondary);
          end;
          FlowRuns(LBlk.Runs, LLeft + LIndentPx + Px(CListIndent), LRight, AFontSize,
            False, AColors.Text);

          { 주의: <b>목록이 끝나면 문단 간격을 준다.</b> 항목끼리는 붙어 있어야 한 덩이로
            읽히지만, 목록 <b>다음</b> 문단까지 붙으면 그 문단이 <b>마지막 항목처럼</b>
            보인다 — 들여쓰기가 달라도 눈은 간격으로 덩이를 가른다.
            주의: <b>빈 문단으로 때우지 않는다</b> — <c>&lt;p&gt;&lt;br&gt;&lt;/p&gt;</c> 는
              문단 간격을 <b>두 번</b> 내고 빈 줄까지 얹어 <b>석 줄</b>이 뜬다. }
          if (B >= High(ABlocks)) or (ABlocks[B + 1].Kind <> hbkList) then
          begin
            { 주의: <b>다음이 <u>제목</u>이면 더하지 않는다.</b> 제목은 제 앞 간격
              (<c>CHeadGapTop</c>)을 이미 갖고 있어, 여기서 또 주면 <b>둘이 겹쳐</b>
              한 줄 반이 뜬다(18 + 16 = 34). }
            if (B < High(ABlocks)) and (ABlocks[B + 1].Kind = hbkHeading) then
            begin
              LTailGap := 0;
            end
            else
            begin
              LCY := LCY + Px(CListEndGap);
              LTailGap := Px(CListEndGap);
            end;
          end
          else
          begin
            LTailGap := 0;
          end;
        end;

      hbkImage:
        begin
          var LImg: ID2D1Bitmap := nil;
          if Assigned(AGetImage) and (LBlk.ImgSrc <> '') then
            LImg := AGetImage(LBlk.ImgSrc);
          if LImg <> nil then
          begin
            var LSz := AD2D.BitmapSize(LImg);
            var LDrawW := LSz.cx;
            var LDrawH := LSz.cy;
            var LMaxW := LRight - LLeft;
            if (LDrawW > LMaxW) and (LDrawW > 0) then
            begin
              LDrawH := Round(LDrawH * LMaxW / LDrawW);
              LDrawW := LMaxW;
            end;
            if not AMeasureOnly and not AHitsOnly then
            begin
              var LSy := AContentRect.Top + LCY - AScrollY;
              if (LSy + LDrawH >= AContentRect.Top) and (LSy <= AContentRect.Bottom) then
                AD2D.DrawBitmap(LImg, Rect(LLeft, LSy, LLeft + LDrawW, LSy + LDrawH));
            end;
            LCY := LCY + LDrawH + Px(CParaGap);
          end
          else
          begin
            { 이미지 로드 실패 → 대체 텍스트 }
            var LAltRun := Default(THtmlRun);
            LAltRun.Text := '🖼 ' + LBlk.ImgAlt + ' (' + LBlk.ImgSrc + ')';
            LAltRun.Color := AColors.Secondary;
            FlowRuns([LAltRun], LLeft, LRight, AFontSize, False, AColors.Secondary);
            LCY := LCY + Px(CParaGap);
          end;
        end;

      hbkTable:
        begin
          var LNCols := 0;
          for var RI := 0 to High(LBlk.Rows) do
            LNCols := Max(LNCols, Length(LBlk.Rows[RI].Cells));
          if LNCols > 0 then
          begin
            { 주의: 열 너비는 내용이 정한다 — 균등 분할이 아니다(TableColumnEdges 설명 참조). }
            var LColX := TableColumnEdges(LBlk.Rows, LNCols, LLeft, LRight);

            for var RI := 0 to High(LBlk.Rows) do
            begin
              var LRow2 := LBlk.Rows[RI];
              var LRowTop := LCY;
              { 행 높이 측정 }
              var LRowH := 0;
              for var C := 0 to High(LRow2.Cells) do
              begin
                var LCH := CellFlow(LRow2.Cells[C].Runs,
                  LColX[C] + Px(CCellPad), LColX[C + 1] - Px(CCellPad),
                  LRowTop + Px(CCellPad), False) + Px(CCellPad);
                LRowH := Max(LRowH, LCH);
              end;
              if LRowH < AFontSize * 2 then
              begin
                LRowH := AFontSize * 2;
              end;

              if not AMeasureOnly then
              begin
                var LSy := AContentRect.Top + LRowTop - AScrollY;
                if (LSy + LRowH >= AContentRect.Top) and (LSy <= AContentRect.Bottom) then
                begin
                  var LHdr := (Length(LRow2.Cells) > 0) and LRow2.Cells[0].IsHeader;
                  if LHdr and not AHitsOnly then
                    AD2D.FillRect(Rect(LColX[0], LSy, LColX[LNCols], LSy + LRowH),
                      AColors.CodeBg);
                  for var C := 0 to LNCols - 1 do
                  begin
                    if not AHitsOnly then
                      AD2D.DrawRect(Rect(LColX[C], LSy,
                        LColX[C + 1], LSy + LRowH), AColors.Rule, 0.4);
                    if C <= High(LRow2.Cells) then
                      CellFlow(LRow2.Cells[C].Runs,
                        LColX[C] + Px(CCellPad) + CellShift(LRow2.Cells[C], LColX[C + 1] - LColX[C] - Px(CCellPad) * 2),
                        LColX[C + 1] - Px(CCellPad),
                        LRowTop + Px(CCellPad), True);
                  end;
                end;
              end;
              LCY := LRowTop + LRowH;
            end;
          end;
          LCY := LCY + Px(CTableGap);
          LTailGap := Px(CTableGap);
        end;
    else  { hbkPara }
      FlowRuns(LBlk.Runs, LLeft + LIndentPx, LRight, AFontSize, False, AColors.Text);
      LCY := LCY + Px(CParaGap);
      LTailGap := Px(CParaGap);
    end;
  end;

  { 주의: <b>마지막 블록이 더한 간격을 도로 뻐다</b>(<c>LTailGap</c> 설명 참조). 그러면
    위와 아래가 둘 다 <c>AMarginY</c> 로 같아진다. }
  Result := LCY - LTailGap + LMarginY;
end;
{$ENDREGION}

end.
