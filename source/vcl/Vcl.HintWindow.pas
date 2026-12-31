/// <summary>
///   Theme-based hint window. Supports basic HTML tags.
/// </summary>
/// <remarks>
/// Hint text rules:
///   - Plain text: shown as is
///   - HTML: HTML mode if the text starts with '&lt;html&gt;'
///   - Supported tags: &lt;b&gt;, &lt;i&gt;, &lt;code&gt;, &lt;br&gt;, &lt;span style="color:#xxx"&gt;
/// </remarks>
unit Vcl.HintWindow;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  Vcl.WinControls,
  Vcl.WinForms,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.Direct2D,        { TD2DCanvas: it is the argument type of the DrawContent hook, so it must be in the interface section }
  Vcl.GhostWindow,     { layered surface: smooth corners and shadow with per-pixel alpha }
  Vcl.HtmlText,        { HtmlTextHasMarkup: the gate "is there a real tag" }
  System.Lang,
  Vcl.RichText,        { fragment render contract: measure and draw }
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>How far the tooltip goes.</summary>
  /// <remarks>
  ///   Warning: a value decided once as a policy, not "differently per button" within one app — if some buttons
  ///   in the same toolbar show a description and others do not, that alone reads as a defect. The app sets
  ///   <see cref="THintPolicy.Detail"/> once, and by default individual calls pass no value to
  ///   <see cref="HintText"/>.
  /// </remarks>
  THintDetail = (
    /// <summary>No tooltip: <see cref="HintText"/> returns an empty string.</summary>
    hdNone,
    /// <summary>Title only.</summary>
    hdTitle,
    /// <summary>Title + shortcut cap.</summary>
    hdShortcut,
    /// <summary>Title + shortcut cap + description. A dotted divider separates them only when there is a description.</summary>
    hdFull
  );

  /// <summary>Shape of the tooltip shadow.</summary>
  /// <remarks>
  ///   Warning: the window size changes — the window grows by the room the shadow takes and the body is drawn
  ///   inside it. A changed value applies from the next tooltip, not to one already up.
  /// </remarks>
  THintShadow = (
    /// <summary>No shadow. The window is the size of the body.</summary>
    hsNone,
    /// <summary>Bottom right only. The same look as the OS tooltip (<c>CS_DROPSHADOW</c>).</summary>
    hsBottomRight,
    /// <summary>Soft on all sides: no offset, only blur (a strong floating feel).</summary>
    hsSoft
  );

  /// <summary>Draws plain and HTML hints in a layered window in theme style.</summary>
  THintWindow = class(TCustomHintWindow)
  strict private
    class var FUseHtml: Boolean;

    class constructor Create;
  private
    FGhost: TGhostWindow;
    FWrapContent: Boolean;
    FContentMaxWidth: Integer;
    /// <summary>Canvas drawn on the form frame when shown as an in-form overlay.</summary>
    FOverlayCanvas: TD2DCanvas;
    function RichContent(const AHint: string): string;
    /// <summary>If the app set the hint color (<c>Application.HintColor</c>, <c>OnShowHint</c>), that color and a text color readable on it.</summary>
    function OwnColors(var ABack, AText: TColor): Boolean;
    /// <summary>Draws the current caption on the layered surface and puts it on screen.</summary>
    procedure RenderSurface;
    /// <summary>Draws shadow, body and content: shared by the layered surface (window) and the form frame (overlay).</summary>
    procedure DrawHint(AD2D: TD2DCanvas);
    procedure WMEraseBkgnd(var Msg: TWMEraseBkgnd); message WM_ERASEBKGND;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    /// <summary>When the window handle goes away: releases the ghost attached to that handle too.</summary>
    procedure DestroyWnd; override;
    procedure WMShowWindow(var AMessage: TWMShowWindow); message WM_SHOWWINDOW;
    procedure Paint; override;
    procedure OverlayHidden; override;

    /// <summary>Size of the hint content (excluding padding and shadow). Descendants override it.</summary>
    /// <param name="AHint">Text to measure.</param>
    /// <returns>Size the content takes (px).</returns>
    /// <remarks>
    ///   Warning: measuring and drawing are a pair — override this and <see cref="DrawContent"/>
    ///   <u>together</u>. Changing only one makes the box and content disagree.
    /// </remarks>
    function  MeasureContent(const AHint: string): TSize; virtual;

    /// <summary>Draws the hint content. Background, border and shadow are already drawn.</summary>
    /// <param name="AD2D">The open layered surface. The font is already set.</param>
    /// <param name="ABody">Rectangle of the rounded box (inside the shadow margin). A descendant may paint
    ///   its own background over it — the report hint lays a header band that way.</param>
    /// <param name="AFg">Resolved text color.</param>
    procedure DrawContent(AD2D: TD2DCanvas; const ABody: TRect; AFg: TColor); virtual;

    /// <summary>Outer margin the shadow takes (px at the current scale). The window grows by this much.</summary>
    /// <param name="ALeftTop">Left and top margin. 0 for <c>hsBottomRight</c>.</param>
    /// <param name="ARightBottom">Right and bottom margin.</param>
    /// <remarks>
    ///   Warning: the top left of the body is <c>(ALeftTop, ALeftTop)</c> — a descendant using window coordinates
    ///   directly must shift by that much (<c>TBaseHintWindow.SetupDrawText</c> does so).
    /// </remarks>
    procedure ShadowInsets(out ALeftTop, ARightBottom: Integer);

    /// <summary>Scales a real value at 96 DPI up to the current scale (for values handling 1-2px, such as shadows).</summary>
    function  ScaleF(AValue: Single): Single;
  public
    destructor Destroy; override;

    /// <summary>
    ///   Decides whether the given hint text is rendered through the HTML span path.
    ///   True only when the global <see cref="UseHtml"/> switch is on and the text actually contains markup.
    ///   Plain text without markup always keeps the existing plain path (word wrap, literal
    ///   '&lt;'/'&amp;'), guaranteeing no regression.
    /// </summary>
    /// <param name="AText">Hint text to judge</param>
    /// <returns>True if it must be rendered through the HTML path</returns>
    class function IsHtmlHint(const AText: string): Boolean;

    /// <summary>
    ///   Resolves the hint font from the style: called by both the measuring and drawing sides.
    /// </summary>
    /// <param name="AName">Font name. <c>SLang('system.font')</c> if the style leaves it empty.</param>
    /// <param name="ASize">Font size (pt). <see cref="HINT_FONT_SIZE"/> if the style leaves it empty.</param>
    /// <remarks>
    ///   Warning: the font is read from the style like colors — if it were fixed in several places, the theme could
    ///   not change tooltip text size, and fixing only one place would make the box and text disagree.
    /// </remarks>
    class procedure ResolveHintFont(out AName: string; out ASize: Integer); static;

    /// <summary>Adjusts the position for the shadow margin and monitor bounds, and shows the hint topmost without moving focus.</summary>
    procedure ActivateHint(ARect: TRect; const AHint: string); override;
    /// <summary>Measures the hint content and returns the window size, including padding and shadow margin, as an origin-based rectangle.</summary>
    function  CalcHintRect(AMaxWidth: Integer; const AHint: string; AData: TCustomData): TRect; override;
    /// <summary>Wraps the hint to the maximum width passed to CalcHintRect.</summary>
    property WrapContent: Boolean read FWrapContent write FWrapContent;

    /// <summary>
    ///   Global HTML hint switch (default <c>True</c>). If True, framework hints are rendered as HTML when they contain
    ///   recognizable markup (&lt;b&gt;, &lt;i&gt;, &lt;code&gt;, &lt;span color&gt; etc., or the '&lt;html&gt;'
    ///   prefix). Plain hints without markup use the plain path regardless of the switch. Set to False to always
    ///   render hints as plain text (HTML fully disabled).
    /// </summary>
    class property UseHtml: Boolean read FUseHtml write FUseHtml;
  end;

  /// <summary>
  ///   Global policy of hints. Applies display time and whether a click dismisses them to the whole app at once.
  /// </summary>
  /// <remarks>
  ///   Calling <see cref="Apply"/> after changing a value applies it to VCL's <c>Application.Hint*</c>.
  ///   The property setters call <c>Apply</c> automatically, so you usually need not call it.
  /// </remarks>
  THintPolicy = class
  strict private
    class var FDetail: THintDetail;
    class var FHidePause: Integer;
    class var FHideOnClick: Boolean;
    class var FShadow: THintShadow;
    class var FShadowSize: Single;
    class var FShowPause: Integer;

    class procedure SetHidePause(AValue: Integer); static;
    class procedure SetHideOnClick(AValue: Boolean); static;
    class procedure SetShowPause(AValue: Integer); static;
  public
    /// <summary>Applies the current policy to VCL global settings.</summary>
    class procedure Apply; static;

    /// <summary>
    ///   Time (ms) until a hint disappears by itself. 0 never hides it.
    ///   Default 5000.
    /// </summary>
    class property HidePause: Integer read FHidePause write SetHidePause;
    /// <summary>
    ///   Whether pressing a mouse button hides the hint immediately. Default True.
    ///   Used with <c>HidePause=0</c> (no hiding), it becomes "a hint that goes away only on click".
    /// </summary>
    class property HideOnClick: Boolean read FHideOnClick write SetHideOnClick;
    /// <summary>Delay (ms) before a hint appears. Default 500.</summary>
    class property ShowPause: Integer read FShowPause write SetShowPause;
    /// <summary>Shape of the tooltip shadow. Default <c>hsBottomRight</c> (same look as the OS tooltip).</summary>
    /// <remarks>
    ///   Warning: <c>Apply</c> is not needed — this value is read when a hint appears, so a change applies from
    ///   the next tooltip (it is not a value sent to <c>Application.Hint*</c>).
    /// </remarks>
    class property Shadow: THintShadow read FShadow write FShadow;
    /// <summary>
    ///   Shadow thickness (96 DPI logical px). Default <c>0.75</c>. No shadow if 0 or less.
    /// </summary>
    /// <remarks>
    ///   <para>Warning: in <c>hsBottomRight</c>, both offset and blur are this value —
    ///   they must be equal so that the top and left shares are hidden under the body and only bottom right remains.
    ///   So the window grows right and down by <c>ShadowSize × 2</c>.</para>
    ///
    ///   <para>Warning: it is a real number. It handles values around 1px, so as an integer the error would
    ///   double as is at 150% and 200%.</para>
    /// </remarks>
    class property ShadowSize: Single read FShadowSize write FShadowSize;
    /// <summary>
    ///   Detail level of tooltips made by <see cref="HintText"/>. Default <c>hdFull</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: not applied retroactively to hint strings already made — this value is read when
    ///   <c>HintText</c> builds the text. To change it after the app starts, rebuild and assign the hints.
    ///   Usually set it once at startup.
    /// </remarks>
    class property Detail: THintDetail read FDetail write FDetail;
  end;

/// <summary>
///   Makes a tooltip string of one title line + several description lines.
/// </summary>
/// <param name="ATitle">First line, shown bold. Name what it is in one word.</param>
/// <param name="ABody">
///   Description. If an empty string, only the title is returned.
///   <para>Warning: where to break lines is decided by the caller. If the text has line breaks (<c>#10</c>,
///   CRLF) it is split only there; otherwise it is split after periods so one sentence is one line.
///   Folding by width alone splits where the meaning breaks, as in "커서가 있는 / 줄을 제목 1로".</para>
///   <para><paramref name="AWrapWidth"/> is a safety net that runs only when a line is still too long
///   afterwards — it keeps the hint window, which does not wrap by itself, from becoming one line across the
///   screen.</para>
/// </param>
/// <param name="AWrapWidth">
///   Maximum width of a line (number of half-width characters). Hangul and Han characters count as two.
///   Default 60 (30 Hangul characters).
/// </param>
/// <returns>HTML hint string. <see cref="THintWindow"/> renders it.</returns>
/// <remarks>
///   Warning: the hint window does not wrap lines by itself — <see cref="THintWindow.CalcHintRect"/> does not
///   use <c>AMaxWidth</c> and the longest line decides the width. So a long description put in as is becomes a
///   tooltip of one line across the screen that cannot be read. Splitting is the job of whoever puts it in,
///   and this function gathers that job in one place.
///   Warning: <c>&amp;</c>, <c>&lt;</c> and <c>&gt;</c> are escaped — if a description contains inequality signs,
///   the HTML parser would read them as tags and the text would vanish entirely.
/// </remarks>
/// <example>
/// <code>
/// Combo.Hint := HintText('선 굵기', '지시선과 상자 테두리의 굵기입니다.');
/// </code>
/// </example>
function HintText(const ATitle, ABody: string; AWrapWidth: Integer = 60): string; overload;

/// <summary>
///   Makes a tooltip string of title + shortcut cap + description.
/// </summary>
/// <param name="ATitle">First line, shown bold.</param>
/// <param name="ABody">Description. If an empty string, only the title line is returned.</param>
/// <param name="AShortcut">
///   Shortcut (e.g. <c>'Ctrl+Shift+S'</c>). If an empty string, same as the two-argument version.
///   Wrapped in <c>&lt;kbd&gt;</c> it is drawn as a keyboard key and attached at
///   the right end of the title line.
/// </param>
/// <param name="AWrapWidth">Maximum width of a line (number of half-width characters). Default 60.</param>
/// <returns>HTML hint string.</returns>
/// <remarks>
///   Warning: do not put the shortcut in the title, as in <c>'저장 (Ctrl+S)'</c> — text in parentheses reads as
///   part of the name, making the title long, and when scanning several items the eye has to pick out where the key
///   begins. The keycap shape itself says "this is a key", so it is told apart without reading.
///   Warning: <c>&lt;kbd&gt;</c> rendering splits at <c>'+'</c> and draws a cap per piece
///   (<c>THtmlSpan.Kbd</c> of <c>Vcl.HtmlText</c>) — so <c>'Ctrl+Alt+1'</c> becomes three caps.
/// </remarks>
function HintText(const ATitle, ABody, AShortcut: string; AWrapWidth: Integer = 60): string; overload;

/// <summary>Whether the mouse hook set while a hint is up is installed now.</summary>
/// <returns>True if installed. Back to False when the hint hides or the window goes away.</returns>
function HintMouseHookActive: Boolean;

implementation

{$REGION 'uses'}
uses
  System.Math,   { Ceil — 그림자 여백은 올려서 잡는다(내리면 끝자락이 잘린다) }
  Winapi.D2D1,   { TD2D1Matrix3x2F — 오버레이로 뜰 때 폼 프레임의 원점 변환 }
  Vcl.Style;
{$ENDREGION}

{ HTML 힌트에 넣을 평문을 안전하게 만든다. 순서가 중요하다 — & 를 먼저 바꾸지 않으면
  뒤에 만든 &lt; 의 & 까지 다시 바뀌어 &amp;lt; 가 된다. }
function EscapeHintText(const AText: string): string;
begin
  Result := AText.Replace('&', '&amp;', [rfReplaceAll]);
  Result := Result.Replace('<', '&lt;', [rfReplaceAll]);
  Result := Result.Replace('>', '&gt;', [rfReplaceAll]);
end;

{ 한 글자가 차지하는 칸 수. 한글·한자·가나·전각기호는 두 칸이다 — 한 칸으로 세면
  한글 설명이 계산보다 두 배 길어져 줄바꿈이 아무 일도 하지 않는다. }
function HintCharCells(AChar: Char): Integer;
begin
  if (AChar >= #$1100) and (AChar <= #$FF60) then
  begin
    Result := 2;
  end
  else
  begin
    Result := 1;
  end;
end;

function HintText(const ATitle, ABody: string; AWrapWidth: Integer): string;
begin
  Result := HintText(ATitle, ABody, '', AWrapWidth);
end;

{ 툴팁 제목에서 꼬리의 말줄임표를 걷는다.
  주의: <b>「열기...」의 점 셋은 메뉴의 약속이다</b> — 「누르면 창이 하나 더 뜬다」는 뜻이고,
  그 약속은 <b>메뉴에서만</b> 통한다. 툴팁은 이미 아래 줄에서 무슨 일이 일어나는지 글로
  말하므로, 제목에 남은 점 셋은 뜻을 더하지 않고 이름만 늘어뜨린다.
  주의: 한 글자 말줄임표(…)와 마침표 셋(...) 둘 다 받는다 — 어느 쪽으로 적혀 있는지는 캡션을
  쓴 사람마다 다르다. }
function TrimHintEllipsis(const ATitle: string): string;
begin
  Result := ATitle.Trim;

  while Result.EndsWith('…') or Result.EndsWith('...') do
  begin
    if Result.EndsWith('…') then
    begin
      Result := Result.Substring(0, Result.Length - 1).TrimRight;
    end
    else
    begin
      Result := Result.Substring(0, Result.Length - 3).TrimRight;
    end;
  end;
end;

{ 글의 칸 수(반각 기준). }
function HintTextCells(const AText: string): Integer;
begin
  Result := 0;

  for var I := Low(string) to High(AText) do
  begin
    Inc(Result, HintCharCells(AText[I]));
  end;
end;

{ 한 토막을 폭에 맞춰 낱말 경계에서 접는다 — <b>마지막 안전장치</b>다.
  주의: 글쓴이가 개행도 마침표도 두지 않은 긴 글이 그대로 나가면 툴팁이 화면을 가로지르는 한
  줄이 된다(힌트 창은 스스로 접지 않는다). 그때만 이 규칙이 돈다. }
function WrapHintSegment(const AText: string; AWrapWidth: Integer): TArray<string>;
begin
  Result := [];

  var LLine := '';
  var LCells := 0;

  for var LWord in AText.Split([' '], TStringSplitOptions.ExcludeEmpty) do
  begin
    var LWordCells := HintTextCells(LWord);

    if (LLine <> '') and (LCells + 1 + LWordCells > AWrapWidth) then
    begin
      Result := Result + [LLine];
      LLine := LWord;
      LCells := LWordCells;

      Continue;
    end;

    if LLine = '' then
    begin
      LLine := LWord;
      LCells := LWordCells;
    end
    else
    begin
      LLine := LLine + ' ' + LWord;
      Inc(LCells, 1 + LWordCells);
    end;
  end;

  if LLine <> '' then
  begin
    Result := Result + [LLine];
  end;
end;

{ 설명을 줄로 나눈다.
  주의: <b>줄을 나눌 자리는 글쓴이가 정한다</b>. 폭만 보고 접으면
  「커서가 있는 / 줄을 제목 1로」처럼 <b>뜻이 끊긴 자리</b>에서 갈린다 — 툴팁은 훑어보는
  글이라 그 한 번의 어긋남이 읽는 속도를 그대로 깎는다.
  ①글에 개행이 있으면 <b>거기서만</b> 나눈다.
  ②없으면 <b>마침표 뒤</b>에서 나눈다 — 문장 하나가 한 줄이 된다.
  주의: 마침표 뒤에 공백이나 끝이 올 때만 나눈다. 그러지 않으면 「1.5」·「v1.0」 같은 것이
  숫자 한가운데서 갈린다. }
function SplitHintBody(const AText: string): TArray<string>;
begin
  var LText := AText.Replace(#13#10, #10).Replace(#13, #10);

  if LText.Contains(#10) then
  begin
    Result := [];

    for var LPart in LText.Split([#10]) do
    begin
      var LTrimmed := LPart.Trim;
      if LTrimmed <> '' then
      begin
        Result := Result + [LTrimmed];
      end;
    end;

    Exit;
  end;

  Result := [];

  var LStart := Low(string);

  for var I := Low(string) to High(LText) do
  begin
    if LText[I] <> '.' then
    begin
      Continue;
    end;

    { 마침표가 글의 끝이거나 뒤에 공백이 오는 자리에서만 끊는다. }
    if (I < High(LText)) and (LText[I + 1] <> ' ') then
    begin
      Continue;
    end;

    var LSentence := LText.Substring(LStart - Low(string), I - LStart + 1).Trim;
    if LSentence <> '' then
    begin
      Result := Result + [LSentence];
    end;

    LStart := I + 1;
  end;

  if LStart <= High(LText) then
  begin
    var LRest := LText.Substring(LStart - Low(string)).Trim;
    if LRest <> '' then
    begin
      Result := Result + [LRest];
    end;
  end;
end;

function HintText(const ATitle, ABody, AShortcut: string; AWrapWidth: Integer): string;
begin
  Result := '';

  if THintPolicy.Detail = hdNone then
  begin
    Exit;
  end;

  Result := '<b>' + EscapeHintText(TrimHintEllipsis(ATitle)) + '</b>';

  var LKey := '';
  if THintPolicy.Detail >= hdShortcut then
  begin
    LKey := AShortcut.Trim;
  end;

  if LKey <> '' then
  begin
    { 주의: 제목과 캡 사이에 빈칸을 둔다 — 설명이 짧아 상자가 좁아지면 <right> 가 캡을 오른쪽
      끝에 붙이는데, 사이가 없으면 제목 글자에 캡이 맞닿는다. }
    Result := Result + '  <right><kbd>' + EscapeHintText(LKey) + '</kbd></right>';
  end;

  if THintPolicy.Detail < hdFull then
  begin
    Exit;
  end;

  var LBody := ABody.Trim;
  if LBody = '' then
  begin
    Exit;
  end;

  if AWrapWidth < 10 then
  begin
    AWrapWidth := 10;
  end;

  { 주의: 제목과 설명 사이를 <b>점선</b>으로 가른다 — <b>설명이 있을 때만</b>이다(위에서 이미
    나갔다). 붙여 두면 제목이 설명의 첫 줄처럼 읽혀 「이름 + 풀이」라는 구조가 보이지 않는다.
    주의: 실선이 아니라 점선인 이유: 실선은 「여기서 내용이 갈린다」로 읽히는데, 제목과 설명은
    갈린 것이 아니라 <b>같은 것을 두 겹으로</b> 말하는 것이다. }
  Result := Result + '<hr dotted>';

  { 주의: 구분선 <b>바로 뒤</b>에는 <br> 을 넣지 않는다 — HRule 스팬이 스스로 한 줄을 차지하고
    다음 스팬을 새 줄에서 시작시킨다(Vcl.HtmlText 의 FlushLine·CalcSpansSize). 넣으면 설명이
    한 줄 아래로 더 밀려 툴팁 가운데가 텅 빈다. }
  var LFirst := True;

  for var LSegment in SplitHintBody(LBody) do
  begin
    var LLines: TArray<string>;

    { 글쓴이가 정한 자리를 먼저 지키고, 그래도 한 줄이 너무 길면 그때만 접는다. }
    if HintTextCells(LSegment) <= AWrapWidth then
    begin
      LLines := [LSegment];
    end
    else
    begin
      LLines := WrapHintSegment(LSegment, AWrapWidth);
    end;

    for var LLine in LLines do
    begin
      if not LFirst then
      begin
        Result := Result + '<br>';
      end;

      Result := Result + EscapeHintText(LLine);
      LFirst := False;
    end;
  end;
end;

var
  { 클릭 감지용 마우스 훅. 힌트가 떠 있는 동안에만 건다 — 상시 훅은 비용이 크다. }
  GMouseHook: HHOOK = 0;

{ 힌트가 떠 있는 동안 마우스 버튼 눌림을 감지해 힌트를 거둔다(리뷰 250).
  WH_MOUSE 는 <b>스레드 로컬</b> 훅이라 이 앱의 UI 스레드에만 걸린다. }
function HintMouseHookProc(ACode: Integer; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  if (ACode >= 0) and THintPolicy.HideOnClick then
  begin
    case AWParam of
      WM_LBUTTONDOWN, WM_RBUTTONDOWN, WM_MBUTTONDOWN,
      WM_NCLBUTTONDOWN, WM_NCRBUTTONDOWN, WM_NCMBUTTONDOWN:
        begin
          Application.CancelHint;
        end;
    end;
  end;

  Result := CallNextHookEx(GMouseHook, ACode, AWParam, ALParam);
end;

function HintMouseHookActive: Boolean;
begin
  Result := GMouseHook <> 0;
end;

procedure InstallHintMouseHook;
begin
  if (GMouseHook = 0) and THintPolicy.HideOnClick then
  begin
    GMouseHook := SetWindowsHookEx(WH_MOUSE, @HintMouseHookProc, 0, GetCurrentThreadId);
  end;
end;

procedure RemoveHintMouseHook;
begin
  if GMouseHook <> 0 then
  begin
    UnhookWindowsHookEx(GMouseHook);
    GMouseHook := 0;
  end;
end;

const
  { 주의: <b>창을 키우는 것은 둥글기가 아니라 여백이다.</b> 둥글기는 모서리를 깎을 뿐 크기를
    바꾸지 않는다 — 좌우 16 · 상하 10 이면 글자 폭에 32px, 높이에 20px 을 더해
    한 낱말짜리 툴팁이 제 글자보다 한참 크게 뜬다. 다만 모서리가 크게 둥글면 그만큼
    여백이 있어야 글자가 곡선에 닿지 않으므로, 둘은 함께 줄여야 뜻이 맞는다. }
  HINT_PAD_H = 10;    { 좌우 여백 }
  HINT_PAD_V = 6;     { 상하 여백 }
  HINT_RADIUS = 4;    { 모서리 둥글기 }
  { 스타일이 글꼴을 지정하지 않을 때의 크기(pt). 주의: <b>재는 쪽과 그리는 쪽이 같은 값을
    봐야 한다</b> — 여러 자리에 따로 박아 두면 한 곳만 고쳤을 때 상자가 글자보다 작게 잡힌다. }
  HINT_FONT_SIZE = 9;
  { 그림자 — 96DPI 논리 px.

    주의: <b>밀기가 번짐보다 작으면 그림자가 사방에 생긴다.</b> 번짐은 본문 가장자리에서
    <u>양쪽</u>으로 퍼지므로, 오른쪽·아래로 번짐만큼 밀어야 위·왼쪽 몫이 본문 밑에
    가려진다. <c>hsBottomRight</c> 는 둘을 같게 두어 우하에만 남긴다 — OS 툴팁
    (<c>CS_DROPSHADOW</c>)과 같은 모양이다.

    주의: <b>실수로 둔다</b> — 96DPI 에서 1px 안팎을 다루는 값이라 정수로 반올림해 두면 배율을
    올릴 때 오차가 그대로 배로 커진다. }
  HINT_SHADOW_SIZE = 0.75;
  { hsSoft 는 밀지 않고 번지기만 하므로 같은 굵기로도 옅어 보인다 — 조금 넓게 편다. }
  HINT_SOFT_FACTOR = 1.5;

{$REGION 'THintPolicy'}

class procedure THintPolicy.Apply;
begin
  if Application = nil then
  begin
    Exit;
  end;

  Application.HintPause := FShowPause;

  { 주의: VCL 은 HintHidePause 를 "이 시간이 지나면 감춘다"로 쓴다. 0 을 그대로 넣으면
    즉시 사라져 버리므로, "감추지 않음"은 아주 큰 값으로 표현한다. }
  if FHidePause <= 0 then
  begin
    Application.HintHidePause := MaxInt;
  end
  else
  begin
    Application.HintHidePause := FHidePause;
  end;
end;

class procedure THintPolicy.SetHidePause(AValue: Integer);
begin
  FHidePause := AValue;
  Apply;
end;

class procedure THintPolicy.SetHideOnClick(AValue: Boolean);
begin
  FHideOnClick := AValue;

  if not FHideOnClick then
  begin
    RemoveHintMouseHook;
  end;
end;

class procedure THintPolicy.SetShowPause(AValue: Integer);
begin
  FShowPause := AValue;
  Apply;
end;

{$ENDREGION}

{$REGION 'THintWindow'}

class constructor THintWindow.Create;
begin
  { 전역 기본값 — HTML 힌트 켜짐 }
  FUseHtml := True;
end;

class function THintWindow.IsHtmlHint(const AText: string): Boolean;
begin
  { UseHtml 이 켜져 있어도 실제 마크업이 없으면 평문 경로를 쓴다.
    → 평문 힌트(워드랩·리터럴 '<'/'&')는 무회귀. }
  Result := FUseHtml and HtmlTextHasMarkup(AText);
end;

class procedure THintWindow.ResolveHintFont(out AName: string; out ASize: Integer);
begin
  var LStyle := TStyleManager.Instance.Resolve(THintWindow, '', ssNormal, nil, 0, '');
  AName := PickStr(LStyle.FontName, SLang('system.font'));
  ASize := PickInt(LStyle.FontSize, HINT_FONT_SIZE);
end;

destructor THintWindow.Destroy;
begin
  { 주의: 핸들보다 먼저 놓는다 — 고스트가 이 창을 빌려 쓰고 있다(AttachTo). }
  FreeAndNil(FGhost);
  FreeAndNil(FOverlayCanvas);
  inherited;
end;

procedure THintWindow.DestroyWnd;
begin
  { 주의: <b>고스트는 이 창의 <u>핸들</u>에 붙어 있다</b>(<c>AttachTo(Handle)</c>) — 핸들이
    사라지면 함께 놓는다. 안 놓으면 핸들이 다시 만들어진 뒤에도 옛 고스트가 <b>죽은 창에
    합성</b>해, 창은 떴는데 <b>아무것도 안 보인다</b>.
    주의: <c>ReleaseHandle</c> 로 힌트를 거두는 쪽(VCL <c>Application.HideHint</c>·편집기의
    호버)이 있어서 실제로 일어난다 — 증상은 「한 번은 뜨고 그 뒤로 영영 안 뜬다」다. }
  FreeAndNil(FGhost);

  // 창이 사라지면 마우스 훅도 내린다(WMShowWindow 의 주의 참조).
  RemoveHintMouseHook;

  inherited;
end;

procedure THintWindow.WMShowWindow(var AMessage: TWMShowWindow);
begin
  inherited;

  { 주의: 마우스 훅은 힌트가 <b>떠 있는 동안만</b> 건다. 숨을 때 내리지 않으면 첫 힌트 뒤로 프로세스가 끝날 때까지
    모든 마우스 메시지가 훅을 거치고, 클릭할 때마다 힌트 취소가 불린다. }
  if not AMessage.Show then
  begin
    RemoveHintMouseHook;
  end;
end;

{ 주의: <b>VCL <c>TCustomHintWindow.CreateParams</c> 가 얹는 것 — 전수.</b>

    Style := WS_POPUP or WS_BORDER;                      <- WS_BORDER 를 뗀다(아래)
    WindowClass.Style or CS_SAVEBITS;                       레이어드에선 무의미(해롭진 않다)
    WindowClass.Style or CS_DROPSHADOW;                  <- 뗀다(아래)
    if NewStyleControls then ExStyle := WS_EX_TOOLWINDOW;   원하는 것 — 그대로 둔다
    AddBiDiModeExStyle(ExStyle);                            원하는 것

  여기에 <c>ActivateHint</c> 의 <c>AnimateWindow(AW_BLEND)</c> 페이드가 하나 더 있는데,
  그쪽은 <c>inherited</c> 를 건너뛰어 처리한다(페이드 중 테두리가 흐릿하게 깜빡였다).

  주의: <b>이 목록을 여기 두는 까닭</b> — <c>CS_DROPSHADOW</c> 를 눈으로 신고받고서야 알았다.
  「베이스가 얹는 것 중 무엇을 꺼야 하는가」가 코드에 흩어져 있으면 하나씩 발견하게 된다.
  VCL 을 올릴 때 이 목록과 실제를 대조할 것. }
procedure THintWindow.CreateParams(var Params: TCreateParams);
begin
  inherited;

  { 3D 테두리 제거 — 표면에 직접 그린다 }
  Params.Style := Params.Style and not WS_BORDER;
  Params.ExStyle := Params.ExStyle and not WS_EX_CLIENTEDGE;

  { 주의: <b>레이어드로 만든다</b> — 둥근 모서리를 <b>리전으로 자르지 않기</b> 위해서다.
    <c>SetWindowRgn</c> 은 하드 엣지라 안티에일리어싱이 없고, 더 나쁘게는 정성껏 그린
    외곽선의 <b>바깥 절반을 잘라</b> 곡선 구간만 선이 얇아 보였다. per-pixel alpha 면
    모서리가 매끈하고 <b>그림자</b>도 얹을 수 있다(툴팁은 내용 위에 뜨므로 필요하다). }
  Params.ExStyle := Params.ExStyle or WS_EX_LAYERED;

  { 주의: <b>OS 그림자를 끈다 — 안 끄면 그림자가 두 벌이다.</b>
    <c>TCustomHintWindow.CreateParams</c>(VCL)가 창 <b>클래스</b>에 <c>CS_DROPSHADOW</c> 를 붙인다.
    우리가 표면에 직접 그리므로 그것까지 남으면 겹쳐 보이고, 게다가 OS 쪽은 <b>사각형</b>
    그림자라 둥근 모서리와 어긋난다. }
  Params.WindowClass.Style := Params.WindowClass.Style and not CS_DROPSHADOW;
end;

procedure THintWindow.WMEraseBkgnd(var Msg: TWMEraseBkgnd);
begin
  { 레이어드 창은 표면을 UpdateLayeredWindow 로 직접 공급하므로 배경 erase 가 필요 없다. }
  Msg.Result := 1;
end;

procedure THintWindow.ActivateHint(ARect: TRect; const AHint: string);
var
  LMonitor: TMonitor;
  LBounds: TRect;
begin
  { inherited 는 AnimateWindow(AW_BLEND) 페이드 인을 호출 → 페이드 중 알파가 낮아
    보더가 흐릿한 깜빡임. 페이드만 생략하되, 베이스 TCustomHintWindow.ActivateHint 의
    핵심 동작 — 모니터 경계 보정 + SetWindowPos(HWND_TOPMOST) z-순서 재지정 —
    은 반드시 유지한다. 이를 빠뜨리면 다른 앱으로 포커스가 갔다 돌아온 뒤 힌트
    윈도우 z-순서가 메인 창 아래로 밀려, ShowWindow 만으로는 가려져 안 보인다. }
  { Vcl.Glyphs 와 같은 타입 단위 캐스케이드 조회(§7.2) — 인스턴스 캐시가 없지만 힌트가
    뜰 때마다 1회만 호출되므로(항목 루프 아님) 부담이 없다. 부분(part) 없이 타입 자체가 대상. }
  var LActivateStyle := TStyleManager.Instance.Resolve(THintWindow, '', ssNormal, nil, 0, '');
  var LActivateBg: TColor;
  ResolveStyleColor(LActivateStyle.Bg, Theme('bg'), LActivateBg);
  var LActivateFg: TColor := clNone;
  OwnColors(LActivateBg, LActivateFg);
  Color := LActivateBg;
  Caption := AHint;

  { 주의: <b>본문을 VCL 이 잡아 준 자리에 되돌린다.</b> 그림자가 왼쪽·위에도 먹는 모양
    (<c>hsSoft</c>)이면 본문이 그만큼 안쪽에서 시작하므로, 창을 같은 값만큼 당겨야
    본문 왼쪽 위가 원래 자리에 온다. <c>hsBottomRight</c>·<c>hsNone</c> 은 0 이라 그대로다.
    주의: 이 보정이 모니터 경계 보정보다 <b>먼저</b>여야 화면 끝에서도 어긋나지 않는다. }
  var LLeftTop: Integer;
  var LRightBottom: Integer;
  ShadowInsets(LLeftTop, LRightBottom);
  OffsetRect(ARect, -LLeftTop, -LLeftTop);

  { 폼 안에 들어가면 그 폼의 오버레이로 띄운다(GPUI 처럼 창 없이) — 창이 활성화를 가져가거나 z-순서에
    밀리는 일이 없다. 주의: 모니터 보정 <b>전</b>의 자리로 본다 — 창이 화면 밖이면(무인 실행) 보정이 폼 밖으로
    옮긴다. 폼 가장자리라 넘치면 아래처럼 제 창으로. }
  if ShowAsOverlay(ARect) then
  begin
    InstallHintMouseHook;
    Exit;
  end;

  { 힌트가 모니터 밖으로 나가지 않도록 경계 안으로 보정 }
  LMonitor := Screen.MonitorFromPoint(ARect.TopLeft);
  if LMonitor <> nil then
  begin
    LBounds := LMonitor.BoundsRect;
    if ARect.Right > LBounds.Right then
      OffsetRect(ARect, LBounds.Right - ARect.Right, 0);
    if ARect.Bottom > LBounds.Bottom then
      OffsetRect(ARect, 0, LBounds.Bottom - ARect.Bottom);
    if ARect.Left < LBounds.Left then
      OffsetRect(ARect, LBounds.Left - ARect.Left, 0);
    if ARect.Top < LBounds.Top then
      OffsetRect(ARect, 0, LBounds.Top - ARect.Top);
  end;

  BoundsRect := ARect;
  RenderSurface;

  { HWND_TOPMOST 재지정 — ShowWindow 만으로는 z-순서가 갱신되지 않아 포커스
    전환 후 메인 창 뒤로 가려진다. 매번 최상위로 끌어올린다. }
  SetWindowPos(Handle, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE or SWP_NOOWNERZORDER);
  ShowWindow(Handle, SW_SHOWNOACTIVATE);
  Invalidate;

  { 힌트가 떠 있는 동안에만 마우스 훅을 건다 — 클릭하면 즉시 거둔다(리뷰 250). }
  InstallHintMouseHook;
end;

{ 힌트 문자열을 줄로 나눈다 — <b>글자에 든 개행에서만</b>. CRLF/LF/CR 을 모두 받는다.
  주의: 폭에 맞춰 낱말을 접는 자동 줄바꿈은 하지 않는다. 툴바 힌트는 짧은 한 줄이 대부분인데,
  자동으로 접히면 '파일 저장' 이 '파일'/'저장' 으로 갈라지는 것처럼 뜻이 끊긴 자리에서
  줄이 바뀐다. 줄을 나눌 자리는 힌트를 쓴 사람이 정한다. }
function SplitHintLines(const AHint: string): TArray<string>;
begin
  var LText := AHint.Replace(#13#10, #10).Replace(#13, #10);
  Result := LText.Split([#10]);

  if Length(Result) = 0 then
  begin
    Result := [''];
  end;
end;

function THintWindow.ScaleF(AValue: Single): Single;
begin
  Result := AValue * CurrentPPI / 96;
end;

procedure THintWindow.ShadowInsets(out ALeftTop, ARightBottom: Integer);
begin
  ALeftTop := 0;
  ARightBottom := 0;

  var LSize := THintPolicy.ShadowSize;
  if LSize <= 0 then
  begin
    Exit;
  end;

  case THintPolicy.Shadow of
    hsBottomRight:
      { 밀기 = 번짐이라 위·왼쪽 몫이 본문 밑에 완전히 가려진다.
        주의: 올림이다 — 내리면 번짐의 끝자락이 창 밖으로 잘려 그림자가 <b>모서리에서</b>
        뚝 끊긴다. }
      ARightBottom := Ceil(ScaleF(LSize * 2));
    hsSoft:
      begin
        ALeftTop := Ceil(ScaleF(LSize * HINT_SOFT_FACTOR));
        ARightBottom := ALeftTop;
      end;
  end;
end;

function THintWindow.CalcHintRect(AMaxWidth: Integer; const AHint: string; AData: TCustomData): TRect;
var
  LLeftTop: Integer;
  LRightBottom: Integer;
begin
  ShadowInsets(LLeftTop, LRightBottom);
  FContentMaxWidth := 0;
  if FWrapContent and (AMaxWidth > 0) then
    FContentMaxWidth := Max(1, AMaxWidth - LLeftTop - LRightBottom - Round(ScaleF(HINT_PAD_H)) * 2);
  var LContent := MeasureContent(AHint);
  Result := Rect(0, 0, LContent.cx, LContent.cy);

  { 주의: 그림자가 먹을 자리를 창 크기에 더한다 — 레이어드 표면이라 창 밖으로는 못 그린다. }
  Inc(Result.Right, LLeftTop + LRightBottom);
  Inc(Result.Bottom, LLeftTop + LRightBottom);
end;

function THintWindow.RichContent(const AHint: string): string;
begin
  if IsHtmlHint(AHint) then
    Exit(AHint);
  Result := '';
  if FWrapContent and (AHint <> '') then
    Result := '<html>' + EscapeHintText(AHint).Replace(#13#10, #10).Replace(#13, #10).Replace(#10, '<br>');
end;

function THintWindow.MeasureContent(const AHint: string): TSize;
var
  LSize: TSize;
  LResult: TRect;
begin
  var LHtml := RichContent(AHint);
  if LHtml <> '' then
  begin
    { 렌더(Paint→DrawHtmlSpans)와 동일한 D2D(DirectWrite) 엔진으로 측정한다.
      과거 GDI 측정은 DirectWrite 대비 라인 높이가 작고 한글 폭을 좁게 재어, D2D
      렌더와 짝지으면 박스가 작게 잡혀 하단 여백 잠식·우측 잘림을 유발했다.
      계약(RichTextSize)은 그리는 엔진과 같은 것으로 재므로 HRule 높이도 반영한다
      (과거 1×1 DIBSection 측정이 HRule 을 놓쳐 1행으로 잘리던 회귀 b14f8a5 는
      해당 없음). }
    var LMeasureFg: TColor;
    ResolveStyleColor(TStyleManager.Instance.Resolve(THintWindow, '', ssNormal, nil, 0, '').Fg,
      Theme('text'), LMeasureFg);

    var LFontName: string;
    var LFontSize: Integer;
    ResolveHintFont(LFontName, LFontSize);

    var LStyle := RichTextStyle(LMeasureFg, LFontName, LFontSize, SLang('system.font.mono'));
    LSize := RichTextSize(LHtml, 0, LStyle, CurrentPPI);
    if (FContentMaxWidth > 0) and (LSize.cx > FContentMaxWidth) then
    begin
      LSize := RichTextSize(LHtml, FContentMaxWidth, LStyle, CurrentPPI);
      LSize.cx := FContentMaxWidth;
    end;
    LResult := Rect(0, 0, LSize.cx + Round(ScaleF(HINT_PAD_H)) * 2, LSize.cy + Round(ScaleF(HINT_PAD_V)) * 2);
  end
  else
  begin
    { 폭·높이 측정 — 렌더(Paint)와 같은 D2D(DirectWrite) 엔진으로 잰다. GDI 측정은
      DirectWrite 보다 한글 폭을 좁게 재어 박스가 작아지고 오른쪽이 잘렸다. }
    var LLines := SplitHintLines(AHint);
    var LD2D := TD2DCanvas.Create;
    LD2D.PPI := CurrentPPI;   { 주의: 재는 배율과 그리는 배율을 맞춘다 — 갈리면 상자가 글자보다 작게 잡힌다 }
    try
      var LFontName: string;
      var LFontSize: Integer;
      ResolveHintFont(LFontName, LFontSize);
      LD2D.SetFont(LFontName, LFontSize);

      var LMaxW := 0;
      for var LLine in LLines do
      begin
        var LW := LD2D.TextWidth(LLine);
        if LW > LMaxW then
        begin
          LMaxW := LW;
        end;
      end;

      var LLineH := LD2D.TextHeight('Ag');
      if LLineH <= 0 then
      begin
        LLineH := Round(ScaleF(16));   { 측정 실패 폴백 — 힌트가 한 줄로 뭉개지는 것보다 낫다 }
      end;

      LResult := Rect(0, 0, LMaxW, LLineH * Length(LLines));
    finally
      LD2D.Free;
    end;

    Inc(LResult.Right, Round(ScaleF(HINT_PAD_H)) * 2);
    Inc(LResult.Bottom, Round(ScaleF(HINT_PAD_V)) * 2);
  end;

  Result.cx := LResult.Right;
  Result.cy := LResult.Bottom;
end;

{ 주의: 레이어드 창이라 WM_PAINT 로는 아무것도 나가지 않는다 — 내용은 RenderSurface 가
  UpdateLayeredWindow 로 올린다. 비워 두는 것이 맞다(지우면 VCL 기본 Paint 가 돈다). }
procedure THintWindow.Paint;
begin
  { 창으로 뜰 때는 비워 둔다(위 주의). 오버레이로 뜰 때만 폼이 연 프레임에 얹어 그린다
    (TCustomControl.BeginD2DPaint 와 같은 방식). }
  if not InOverlay then
    Exit;
  var LTarget := PaintTarget;
  if (LTarget = nil) or (Width <= 0) or (Height <= 0) then
    Exit;
  if FOverlayCanvas = nil then
    FOverlayCanvas := TD2DCanvas.Create;
  var LBase: TD2D1Matrix3x2F;
  LTarget.GetTransform(LBase);
  FOverlayCanvas.AttachSharedFrame(LTarget, LBase);
  if not FOverlayCanvas.BeginDraw then
    Exit;
  try
    DrawHint(FOverlayCanvas);
  finally
    FOverlayCanvas.EndDraw;
  end;
end;

procedure THintWindow.OverlayHidden;
begin
  // 창이 숨을 때와 같다(WMShowWindow 의 주의 참조).
  RemoveHintMouseHook;
end;

procedure THintWindow.RenderSurface;
begin
  { 주의: <b>핸들이 없으면 <u>되살린다</u> — 그냥 물러나지 않는다.</b> 부르는 쪽
    (<c>ActivateHint</c>)이 곧이어 <c>ShowWindow(Handle)</c> 로 창을 <b>새로 만들어 띄우므로</b>,
    여기서 물러나면 표면을 한 번도 공급받지 못한 <b>레이어드 창</b>이 뜬다 — per-pixel
    alpha 가 0 이라 <b>아무것도 안 보인다</b>. 증상이 「한 번은 뜨고 그 뒤로 영영 안 뜬다」라
    힌트를 쓰는 쪽에서는 원인을 짐작할 수 없다. }
  HandleNeeded;

  if not HandleAllocated or (Width <= 0) or (Height <= 0) then
  begin
    Exit;
  end;

  if not Assigned(FGhost) then
  begin
    { 창은 VCL 이 만들고 띄운다 — 표면과 합성만 넘긴다.
      주의: 핸들이 다시 만들어지면 <c>DestroyWnd</c> 가 고스트를 놓으므로 여기서 새로 붙는다. }
    FGhost := TGhostWindow.AttachTo(Handle);
  end;

  FGhost.MoveTo(BoundsRect.TopLeft);
  FGhost.Render(Width, Height,
    procedure(AD2D: TD2DCanvas)
    begin
      DrawHint(AD2D);
    end);
end;

function THintWindow.OwnColors(var ABack, AText: TColor): Boolean;
begin
  Result := (BackColor <> clInfoBk) and (BackColor <> clNone) and (BackColor <> clDefault);
  if not Result then
  begin
    Exit;
  end;

  ABack := ColorToRGB(ThemedColor(BackColor));
  AText := if TColorArgb.FromColor(ABack).IsDark then clWhite else clBlack;
end;

procedure THintWindow.DrawHint(AD2D: TD2DCanvas);
var
  LBg: TColor;
  LBody: TRect;
  LBorder: TColor;
  LFg: TColor;
  LFontName: string;
  LFontSize: Integer;
  LPad: Integer;
  LShadow: THintShadow;
  LShadowSize: Single;
begin
  { 타입 단위 캐스케이드 조회(§7.2, Vcl.Glyphs 와 동일 관용구) — 뜰 때마다 1회. }
  var LStyle := TStyleManager.Instance.Resolve(THintWindow, '', ssNormal, nil, 0, '');
  ResolveStyleColor(LStyle.Bg, Theme('bg'), LBg);
  ResolveStyleColor(LStyle.BorderColor, Theme('border'), LBorder);
  ResolveStyleColor(LStyle.Fg, Theme('text'), LFg);
  OwnColors(LBg, LFg);
  ResolveHintFont(LFontName, LFontSize);

  var LRightBottom: Integer;
  ShadowInsets(LPad, LRightBottom);
  LBody := Rect(LPad, LPad, Width - LRightBottom, Height - LRightBottom);

  LShadow := THintPolicy.Shadow;
  LShadowSize := THintPolicy.ShadowSize;

  AD2D.PPI := CurrentPPI;   { 주의: 재는 배율과 그리는 배율을 맞춘다 }

  { 그림자 — 표면이 투명이라 바깥이 비친다. }
  if LShadowSize > 0 then
  begin
    case LShadow of
      hsBottomRight:
        AD2D.DrawShadow(LBody, Round(ScaleF(HINT_RADIUS)), ScaleF(LShadowSize),
          Round(ScaleF(LShadowSize)), Round(ScaleF(LShadowSize)),
          TColor($00202020), 0.30);
      hsSoft:
        AD2D.DrawShadow(LBody, Round(ScaleF(HINT_RADIUS)), ScaleF(LShadowSize * HINT_SOFT_FACTOR),
          0, 0, TColor($00202020), 0.22);
    end;
  end;

  { 본문 — 라운드로 <채운다>(사각으로 채우고 리전으로 자르지 않는다). }
  AD2D.FillRoundRect(LBody, Round(ScaleF(HINT_RADIUS)), LBg);
  AD2D.DrawRoundRectOutline(LBody, Round(ScaleF(HINT_RADIUS)), LBorder);

  AD2D.SetFont(LFontName, LFontSize);
  DrawContent(AD2D, LBody, LFg);
end;

procedure THintWindow.DrawContent(AD2D: TD2DCanvas; const ABody: TRect; AFg: TColor);
begin
  var LFontName: string;
  var LFontSize: Integer;
  ResolveHintFont(LFontName, LFontSize);

  // 주의: CalcHintRect 가 같은 식으로 여백을 더한다 — 한쪽만 올리면 글자가 상자 밖으로 밀린다.
  var LPadH := Round(ScaleF(HINT_PAD_H));
  var LPadV := Round(ScaleF(HINT_PAD_V));
  var LContent := Rect(ABody.Left + LPadH, ABody.Top + LPadV,
    ABody.Right - LPadH, ABody.Bottom - LPadV);

  var LHtml := RichContent(Caption);
  if LHtml <> '' then
  begin
    var LRich := RichTextRenderer;
    if LRich <> nil then
    begin
      LRich.Draw(AD2D, LHtml, LContent,
        RichTextStyle(AFg, LFontName, LFontSize, SLang('system.font.mono')));
    end;

    Exit;
  end;

  { 주의: DrawTextRect 를 쓰지 않는다 — 그쪽은 폭에 맞춰 낱말을 접거나(ATrimming=False)
    말줄임표를 붙이거나(True) 둘 중 하나다. 여기서는 <b>둘 다 원하지 않는다</b>:
    줄은 힌트에 든 개행에서만 나뉘고, 박스는 그 줄들에 맞춰 이미 넓혀 두었다. }
  var LLineH := AD2D.TextHeight('Ag');
  if LLineH <= 0 then
  begin
    LLineH := Round(ScaleF(16));
  end;

  var LY := LContent.Top;
  for var LLine in SplitHintLines(Caption) do
  begin
    AD2D.DrawText(LLine, LContent.Left, LY, AFg);
    Inc(LY, LLineH);
  end;
end;

{$ENDREGION}

initialization
  { 힌트 전역 정책 기본값 — VCL 기본(HintPause 500 / HintHidePause 2500)보다 조금 길게 잡아
    HTML 힌트처럼 내용이 있는 힌트를 읽을 시간을 준다. }
  THintPolicy.ShowPause := 500;
  THintPolicy.HideOnClick := True;
  THintPolicy.HidePause := 5000;

  { 주의: <b>여기서 반드시 세운다.</b> class var 의 초기값은 0 이고 그것은 <c>hdNone</c> 이라,
    적지 않으면 <c>HintText</c> 가 <b>빈 문자열</b>을 돌려주어 앱 전체의 툴팁이 조용히
    사라진다 — 어디를 봐도 오류가 없어 원인을 찾기 어렵다. }
  THintPolicy.Detail := hdFull;

  { 주의: 같은 이유로 여기서 세운다 — class var 의 초기값 0 은 <c>hsNone</c> 이라, 적지 않으면
    그림자가 <b>기본으로 꺼진다</b>. 기본은 OS 툴팁과 같은 모양이어야 한다. }
  THintPolicy.Shadow := hsBottomRight;
  THintPolicy.ShadowSize := HINT_SHADOW_SIZE;

  { 전역 힌트 윈도우 등록 — 이 유닛이 링크된 모든 앱(및 report 디자이너)의
    프레임워크 힌트가 테마·HTML 렌더 힌트로 표시된다. VCL 표준 TCustomHintWindow 인
    경우에만 대체하여, 다른 유닛이 이미 지정한 커스텀 힌트 클래스(예: chart 의
    TSeriesHintWindow)를 덮어쓰지 않는다. }
  if HintWindowClass = TCustomHintWindow then
  begin
    HintWindowClass := THintWindow;
  end;

finalization
  RemoveHintMouseHook;

end.
