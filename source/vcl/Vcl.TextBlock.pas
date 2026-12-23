unit Vcl.TextBlock;

{ TTextBlock — TD2DTextLayout(DirectWrite) 위에 얹는 범용 리치 텍스트 블록.
  경량 마크업 태그(<b> <i> <u> <strike> <sub> <sup> <font color size>)를 평문+서식 런으로
  파싱하고, 폰트·자간·행간·워드랩·정렬·RTL·회전과 높이 기준 줄 분할 질의(몇 줄이 들어가는지,
  앞부분/넘친 부분 문자열, 각 줄 top, 남는 높이)를 제공한다.
  좌표·크기는 96DPI 논리 px, 폰트 크기는 pt, 문자 인덱스는 0-based(TD2DTextLayout 과 동일). }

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
  /// <summary>태그 파싱 결과의 서식 런 — 평문 기준 [Start, Start+Length) 구간에 적용할 서식.</summary>
  TTextBlockRun = record
    /// <summary>평문 기준 시작 위치(0-based).</summary>
    Start: Integer;
    /// <summary>구간 길이(UTF-16 코드유닛).</summary>
    Length: Integer;
    /// <summary>굵게(&lt;b&gt;).</summary>
    Bold: Boolean;
    /// <summary>기울임(&lt;i&gt;).</summary>
    Italic: Boolean;
    /// <summary>밑줄(&lt;u&gt;).</summary>
    Underline: Boolean;
    /// <summary>취소선(&lt;strike&gt;).</summary>
    Strikeout: Boolean;
    /// <summary>아래 첨자(&lt;sub&gt;).</summary>
    SubScript: Boolean;
    /// <summary>위 첨자(&lt;sup&gt;).</summary>
    SuperScript: Boolean;
    /// <summary>&lt;font color&gt; 로 색이 지정됐는지.</summary>
    HasColor: Boolean;
    /// <summary>HasColor=True 일 때의 색.</summary>
    Color: TColor;
    /// <summary>&lt;font size&gt; 로 지정된 크기(pt). 0 이면 기본 크기.</summary>
    SizePt: Single;
  end;

  /// <summary>
  ///   DirectWrite 기반 범용 리치 텍스트 블록. 텍스트(+선택적 태그)와 서식 상태를 모아
  ///   지연 빌드로 TD2DTextLayout 을 만들고, 측정·줄 분할·그리기를 제공합니다.
  ///   리포트 메모·그리드 셀·힌트 등 "서식 있는 문단 텍스트" 가 필요한 자리 공용입니다.
  /// </summary>
  /// <remarks>
  ///   <para>모든 Set 계열/프로퍼티 변경은 상태만 바꾸고, 실제 레이아웃은 측정·그리기
  ///   시점에 한 번 빌드됩니다(지연 빌드). 좌표는 96DPI 논리 px — 확대는 호출측이
  ///   캔버스 변환(PushTransform)으로 처리해야 측정이 스케일 무관하게 안정됩니다.</para>
  ///   <para>주의: <b>문단 첫 줄 들여쓰기는 제공하지 않습니다.</b></para>
  ///   <para>필요해지면 두 길 중 하나인데 <b>둘 다 이 클래스의 구조를 바꿉니다</b>:
  ///   ①자리표시 문자를 넣고 인라인 객체로 폭을 주는 방법 — <b>문자 인덱스가 밀려</b>
  ///   <see cref="RangeRects"/>·히트테스트·선택이 전부 어긋납니다.
  ///   ②문단마다 레이아웃을 따로 만드는 방법 — 측정·그리기·히트테스트가 모두 여러 레이아웃을
  ///   합쳐야 합니다. 어느 쪽이든 <b>요구가 실제로 생겼을 때</b> 값을 치르는 편이 낫습니다.</para>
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

    /// <summary>배치된 텍스트 전체 높이(px). 텍스트가 없으면 0.</summary>
    function  CalcHeight: Single;
    /// <summary>배치된 텍스트의 잉크 폭(px, 가장 넓은 줄). 텍스트가 없으면 0.</summary>
    function  CalcWidth: Single;
    /// <summary>기본 폰트 한 줄의 높이(px, LineSpacing 미포함).</summary>
    function  DefaultLineHeight: Single;
    /// <summary>
    ///   블록을 캔버스에 그립니다. 가로 정렬은 Alignment 프로퍼티(레이아웃 박스 기준),
    ///   세로 정렬은 AVAlign 으로 y 오프셋을 직접 계산합니다(줄 분할 계산과 일관).
    /// </summary>
    /// <param name="ACanvas">대상 D2D 캔버스. BeginDraw 이후에 호출해야 합니다.</param>
    /// <param name="ARect">그릴 사각형(논리 px).</param>
    /// <param name="AVAlign">세로 정렬.</param>
    /// <param name="ARotation">회전 각도(0..359, 시계방향). 사각형 중심 기준으로 회전하며
    ///   90/270 은 레이아웃 박스의 가로·세로를 스왑합니다.</param>
    procedure DrawTo(ACanvas: TCanvasBase; const ARect: TRectF;
      AVAlign: TParaAlign = tpaNear; ARotation: Integer = 0);
    /// <summary>
    ///   <b>논리 좌표로 배치하고 그릴 때만 확대합니다.</b> 레이아웃은 <c>AOriginalRect</c>
    ///   크기(논리 px)로 만들고, 캔버스 변환(평행이동+스케일)으로 <c>AScaledRect</c> 에
    ///   올립니다.
    /// </summary>
    /// <param name="ACanvas">대상 캔버스. BeginDraw 이후에 호출해야 합니다.</param>
    /// <param name="AOriginalRect">배치 기준 사각형(논리 px). 크기만 씁니다.</param>
    /// <param name="AScaledRect">실제로 그려질 사각형(디바이스 px). 원점과 클립에 씁니다.</param>
    /// <param name="AScaleX">가로 배율. 0 이하면 1 로 봅니다.</param>
    /// <param name="AScaleY">세로 배율. 0 이하면 1 로 봅니다.</param>
    /// <param name="AVAlign">세로 정렬.</param>
    /// <param name="ARotation">회전 각도(0..359, <b>시계방향</b>).</param>
    /// <param name="AClipped">True 면 <c>AScaledRect</c> 로 클립합니다.</param>
    /// <remarks>
    ///   주의: <b>측정과 그리기의 배율을 나누는 것이 요점이다.</b> 배율을 먹인 좌표로
    ///   배치하면 확대할 때마다 줄바꿈 위치가 미세하게 달라져 <b>화면과 인쇄가
    ///   어긋난다</b>. 논리 좌표로 한 번 배치해 두면 몇 배로 그리든 같은 곳에서
    ///   끊긴다. 페이지 분할(<see cref="SplitOverflow"/>)이 성립하는 근거이기도 하다.
    /// </remarks>
    procedure DrawScaled(ACanvas: TCanvasBase; const AOriginalRect, AScaledRect: TRect;
      AScaleX, AScaleY: Single; AVAlign: TParaAlign = tpaNear; ARotation: Integer = 0;
      AClipped: Boolean = False);
    /// <summary>
    ///   <b>낱말 안에서 끊긴 줄이 하나라도 있는지.</b> 폭이 모자라 낱말을 통째로
    ///   넣지 못하고 강제로 자른 상태를 말합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>글꼴 크기를 넓이에 맞춰 키우는 탐색의 정지 조건</b>이다. 높이만 보면
    ///   짧은 한 낱말이 끝내 높이를 넘지 못해 루프가 돌아 나오지 못한다.
    ///   판정은 줄 메트릭으로 한다 — 마지막이 아닌 줄이 <b>줄바꿈 문자 없이</b>
    ///   끝났는데 그 경계 양쪽이 모두 공백이 아니면 낱말 안에서 끊긴 것이다
    ///   (DirectWrite 는 낱말 경계에서 끊을 때 꼬리 공백을 지운다).
    /// </remarks>
    function  ForcedWordBreak: Boolean;
    /// <summary>높이 AHeight(px) 안에 완전히 들어가는 줄 수.</summary>
    function  FitLineCount(AHeight: Single): Integer;
    /// <summary>배치된 줄 수. 텍스트가 없으면 0.</summary>
    function  LineCount: Integer;
    /// <summary>한 줄 높이(px) = DefaultLineHeight + LineSpacing.</summary>
    function  LineHeight: Single;
    /// <summary>줄 단위 메트릭(TD2DTextLayout.LineMetrics 그대로).</summary>
    function  LineMetrics: TArray<TTextLineMetrics>;
    /// <summary>각 줄의 top(px) 배열 + 마지막 원소는 "마지막 줄 다음" 의 top.</summary>
    function  LineTops: TArray<Single>;
    /// <summary>
    ///   태그 문자열을 평문+서식 런으로 파싱합니다. 지원 태그:
    ///   &lt;b&gt; &lt;i&gt; &lt;u&gt; &lt;strike&gt; &lt;sub&gt; &lt;sup&gt;
    ///   &lt;font color="#RRGGBB"|색이름 size=N&gt; 와 각 닫는 태그(대소문자 무시).
    ///   인식되지 않는 &lt;… 는 일반 문자로 남습니다.
    /// </summary>
    /// <param name="ATagged">태그 포함 원문.</param>
    /// <param name="APlain">태그를 제거한 평문.</param>
    /// <returns>기본 서식과 다른 구간의 서식 런 목록.</returns>
    class function ParseTags(const ATagged: string; out APlain: string): TArray<TTextBlockRun>; static;
    /// <summary>폰트를 반영합니다 — Name·Size(pt)·Style(fsBold→weight 700)·Color.</summary>
    procedure SetFont(AFont: TFont);
    /// <summary>
    ///   높이 AHeight(px)에서 텍스트를 자릅니다. AHeadText = 들어가는 앞부분(줄바꿈 문자 포함),
    ///   ATailText = 넘친 나머지. 전부 들어가면 ATailText 는 빈 문자열.
    /// </summary>
    /// <param name="AHeight">기준 높이(px).</param>
    /// <param name="AHeadText">들어가는 부분(평문).</param>
    /// <param name="ATailText">넘친 부분(평문).</param>
    /// <param name="ASplitInsideParagraph">잘린 지점이 문단 중간(워드랩 경계)이면 True,
    ///   명시적 줄바꿈 경계면 False.</param>
    /// <returns>들어간 줄 수.</returns>
    function  SplitAtHeight(AHeight: Single; out AHeadText, ATailText: string;
      out ASplitInsideParagraph: Boolean): Integer;
    /// <summary>
    ///   높이 <c>AHeight</c> 에 들어가는 앞부분만 <b>이 블록에 남기고</b>, 넘친 뒷부분을
    ///   돌려줍니다. 다음 쪽·다음 단으로 흘려보낼 때 씁니다.
    /// </summary>
    /// <param name="AHeight">기준 높이(px).</param>
    /// <param name="AParaBreak">잘린 지점이 문단 중간(워드랩 경계)이면 True.</param>
    /// <returns>넘친 텍스트. 전부 들어가면 빈 문자열이고 블록도 그대로다.</returns>
    /// <remarks>
    ///   주의: 워드랩 경계에서 잘리면 뒷부분 맨 앞의 <b>공백 하나를 뗀다</b> — 그것이
    ///   다음 쪽 첫 글자를 한 칸 밀어내기 때문이다.
    ///   주의: 태그 모드에서는 평문 기준으로 잘리므로 <b>서식 태그가 유실된다</b>.
    /// </remarks>
    function  SplitOverflow(AHeight: Single; out AParaBreak: Boolean): string;
    /// <summary>태그를 제거한 평문을 돌려줍니다(파싱만, 상태 무관).</summary>
    class function StripTags(const ATagged: string): string; static;
    /// <summary>높이 AHeight 에서 줄을 채우고 남는 높이(px). 한 줄도 못 들어가면 0.</summary>
    function  UnusedSpace(AHeight: Single): Single;
    /// <summary>랩 결과 — 배치된 줄들을 CRLF 로 이은 문자열(원문 줄바꿈 문자는 제외).</summary>
    function  WrappedText: string;

    /// <summary>가로 정렬. tlaJustify 는 양끝 정렬.</summary>
    property Alignment: TLayoutAlign read FAlignment write SetAlignment;
    /// <summary>자간(px). 각 문자 뒤에 더해집니다.</summary>
    property CharSpacing: Single read FCharSpacing write SetCharSpacing;
    /// <summary>행간 가산값(px). 줄 높이 = 폰트 기본 줄높이 + 이 값.</summary>
    property LineSpacing: Single read FLineSpacing write SetLineSpacing;
    /// <summary>랩·정렬 기준 폭(px). 0 이하면 무제한(랩 없음).</summary>
    property MaxWidth: Single read FMaxWidth write SetMaxWidth;
    /// <summary>태그를 제거한 평문(TagsEnabled=False 면 원문 그대로).</summary>
    property PlainText: string read GetPlainText;
    /// <summary>RTL(오른쪽→왼쪽) 읽기 방향.</summary>
    property RTL: Boolean read FRTL write SetRTL;
    /// <summary>태그 해석 여부. False 면 원문을 평문 그대로 배치합니다.</summary>
    property TagsEnabled: Boolean read FTagsEnabled write SetTagsEnabled;
    /// <summary>원문 텍스트(태그 포함 가능). 줄바꿈은 CRLF.</summary>
    property Text: string read FSourceText write SetText;
    /// <summary>워드랩 여부(MaxWidth &gt; 0 일 때만 유효).</summary>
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
