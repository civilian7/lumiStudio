/// <summary>
///   TScrollText: marquee text control. Scrolls in 4 directions, with customizable speed and color.
/// </summary>
unit Vcl.ScrollText;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.UITypes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.AnimEngine,   { TAnimHandle }
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

const
  { Referenced by the default clauses of published properties, so kept in the interface. }
  SCROLLTEXT_DEFAULT_SPEED = 60;   { logical pixels per second at 96 DPI }
  SCROLLTEXT_DEFAULT_GAP = 40;     { logical pixels at 96 DPI }

type
  /// <summary>Direction the text flows.</summary>
  TScrollTextDirection = (
    /// <summary>Left to right.</summary>
    sdLeftToRight,
    /// <summary>Right to left. The default direction of a marquee.</summary>
    sdRightToLeft,
    /// <summary>Top to bottom.</summary>
    sdTopToBottom,
    /// <summary>Bottom to top.</summary>
    sdBottomToTop
  );

  /// <summary>
  ///   Marquee text control flowing in one direction. Supports four directions (left to right, right to left, top to
  ///   bottom, bottom to top), with freely settable speed, gap and color.
  /// </summary>
  /// <remarks>
  ///   <para>The animation runs on a single Loop track of the global <c>TAnimEngine</c>; it has no
  ///   <c>TTimer</c> of its own. The progress (0..1, linear easing) times the length of one round of content (the
  ///   period) gives the pixel offset, and two copies are drawn side by side at that offset so it continues
  ///   seamlessly (at the offset and one period ahead of it).</para>
  ///
  ///   <para>Warning: the period (pixels) is independent of the control size: horizontally it is the actual
  ///   width of the joined text + <see cref="Gap"/>, vertically line count × line height + <see cref="Gap"/>. So
  ///   resizing alone does not break or restart the flow (only the clipping rectangle is recomputed every frame).
  ///   Conversely, changing <see cref="Direction"/>, <see cref="Speed"/>, <see cref="Lines"/>, <see cref="Gap"/>,
  ///   font or DPI scale actually changes period and speed, so the animation is restarted from the beginning.</para>
  ///
  ///   <para>Warning: cases drawn stationary: <see cref="Active"/>=False, <see cref="Speed"/> 0 or less,
  ///   design time (<c>csDesigning</c>), or no content (period 0 or less) do not call the engine at all and render
  ///   still at offset 0 (no exception is raised). With "reduce motion" (<c>TAnimEngine.ReducedMotion</c>) or the
  ///   engine's global switch off, the engine returns progress 1.0 at once, and because this control draws two
  ///   copies, the pixel placement at progress 1.0 (one full period) equals that at progress 0, so it naturally
  ///   looks stationary without intercepting this case.</para>
  ///
  ///   <para>Warning: the period is recomputed only inside Paint: the change points of
  ///   <see cref="Direction"/>, <see cref="Speed"/>, <see cref="Lines"/>, <see cref="Gap"/>, font and DPI only leave
  ///   a "period is stale" mark without computing (<c>RequestRestart</c>), and the next <c>Paint</c> measures and
  ///   starts the animation only after <c>BeginD2DPaint</c> guarantees <c>D2D</c> is valid
  ///   (<c>RestartAnimation</c>). Even during the constructor the <c>CM_FONTCHANGED</c> synthesized by the
  ///   base class can call the setting change path, when <c>FLines</c> and <c>D2D</c> may not be ready, and
  ///   computing at once would crash on a nil dereference; so it only marks and defers computing.</para>
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TScrollText = class(TCustomControl, IAccessibleControl)
  private
    FActive: Boolean;
    FAnimHandle: TAnimHandle;
    FBgColor: TColor;
    FDirection: TScrollTextDirection;
    FGap: Integer;
    FLines: TStringList;
    FOffset: Single;
    FPeriod: Single;
    FPeriodDirty: Boolean;
    FRunning: Boolean;
    FSpeed: Integer;
    FTextColor: TColor;

    /// <summary>For horizontal directions: one line with all lines joined by one space.</summary>
    function  BuildHorizontalText: string;
    /// <summary>A font change changes content width and line height, so the animation is restarted.</summary>
  protected
    procedure MetricsChanged; override;
    procedure Resize; override;
  private
    /// <summary>Computes the length of one round (px) for the current font and DPI. 0 if there is no
/// content.</summary>
    function  ComputeScaledPeriod: Single;
    /// <summary>Draws one copy of the vertical block (all lines) at the given Y offset.</summary>
    procedure DrawVerticalBlock(AOffsetY: Integer; ALineHeight: Single; ATextColor: TColor);
    /// <summary>Escapes '&amp;' so it is not read as an accelerator (arbitrary display text has no accelerator
/// concept).</summary>
    function  EscapeAmp(const AText: string): string;
    function  GetLines: TStrings;
    /// <summary>Whether the direction is horizontal (left to right / right to left).</summary>
    function  IsHorizontal: Boolean;
    procedure LinesChanged(ASender: TObject);
    /// <summary>Horizontal rendering: draws two copies of the joined line.</summary>
    procedure PaintHorizontal(ATextColor: TColor);
    /// <summary>Vertical rendering: draws two copies of the stacked line block.</summary>
    procedure PaintVertical(ATextColor: TColor);
    /// <summary>
    ///   Cancels the running animation track and only marks the period stale (<see cref="FPeriodDirty"/>).
    ///   Called from the change points of Direction, Speed, Lines, Gap, font and DPI (all call only this method
    ///   instead of <see cref="RestartAnimation"/>).
    /// </summary>
    /// <remarks>
    ///   Warning: why the period is not measured here: this method can be called during the constructor.
    ///   The base class constructor (<c>inherited</c>) synthesizes and sends <c>CM_FONTCHANGED</c> internally, when
    ///   the descendant constructor's <c>FLines := TStringList.Create</c> has not run yet, so <c>FLines</c> is nil,
    ///   and <c>D2D</c> may not be ready either (before the first <c>Paint</c>). The actual measurement (the call to
    ///   <see cref="ComputeScaledPeriod"/>) is done only by <see cref="RestartAnimation"/> inside <c>Paint</c> after
    ///   <c>BeginD2DPaint</c>.
    /// </remarks>
    procedure RequestRestart;
    /// <summary>
    ///   If <see cref="FPeriodDirty"/> is set, recomputes period and duration with the current settings and restarts
    ///   the animation. Call it only inside Paint, after BeginD2DPaint (when D2D and FLines are both
    ///   valid).
    /// </summary>
    procedure RestartAnimation;
    procedure SetActive(AValue: Boolean);
    procedure SetBgColor(AValue: TColor);
    procedure SetDirection(AValue: TScrollTextDirection);
    procedure SetGap(AValue: Integer);
    procedure SetLines(const AValue: TStrings);
    procedure SetSpeed(AValue: Integer);
    procedure SetTextColor(AValue: TColor);
  protected
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // IAccessibleControl: UIA text (role urText, no pattern).
    // Same contract as a label: an element that is 'read', not operated, so the operation methods below
    // are all no-ops. UIAName/UIAValue return the whole text regardless of the scroll position.
    function  UIARole: TUIARole;
    /// <summary>UIA Name: the text joining all lines (or Hint, then the component Name, if none).</summary>
    function  UIAName: string;
    /// <summary>UIA Value: same as UIAName (read-only).</summary>
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);

    /// <summary>Whether the animation is actually running (read-only). If False, it is drawn stationary.</summary>
    property Running: Boolean read FRunning;
  published
    /// <summary>Flow on/off. If False, it stays still at the start position (offset 0).</summary>
    /// <remarks>Turning it off cancels the running animation track at once, leaving no ghost track in the
    /// engine.</remarks>
    property Active: Boolean read FActive write SetActive default True;

    /// <summary>Background color. With <c>clNone</c> (default) the theme token 'bg' is used.</summary>
    property BgColor: TColor read FBgColor write SetBgColor default clNone;

    /// <summary>Direction the text flows. Default is the usual marquee direction, right to left.</summary>
    /// <remarks>Changing it changes the movement axis and the meaning of the period, so the animation restarts from
    /// the beginning.</remarks>
    property Direction: TScrollTextDirection read FDirection write SetDirection default sdRightToLeft;

    /// <summary>Gap between repetitions (logical pixels at 96 DPI). 0 makes the text flow joined.</summary>
    property Gap: Integer read FGap write SetGap default SCROLLTEXT_DEFAULT_GAP;

    /// <summary>
    ///   Text lines to flow. In horizontal directions (<see cref="sdLeftToRight"/> / <see cref="sdRightToLeft"/>)
    ///   all lines are joined by one space into one line (multiple lines make no sense in a horizontal
    ///   marquee). In vertical directions (<see cref="sdTopToBottom"/> / <see cref="sdBottomToTop"/>) the lines are
    ///   stacked and the whole block flows, like end credits.
    /// </summary>
    /// <remarks>
    ///   Warning: a published <c>TStrings</c> must have a setter, or DFM streaming raises <c>EReadError</c>.
    ///   <see cref="SetLines"/> takes it into the internal list with <c>Assign</c>.
    /// </remarks>
    property Lines: TStrings read GetLines write SetLines;

    /// <summary>Flow speed (logical pixels per second at 96 DPI). Default 60. 0 or less draws it
/// stationary.</summary>
    property Speed: Integer read FSpeed write SetSpeed default SCROLLTEXT_DEFAULT_SPEED;

    /// <summary>Text color. With <c>clNone</c> (default) the theme token 'text' is used.</summary>
    /// <remarks>
    ///   The font itself (name, size, weight, italic) uses the inherited <c>Font</c>. The color, however,
    ///   ignores <c>Font.Color</c>: if set, <see cref="TextColor"/> takes precedence, and if not (<c>clNone</c>) it
    ///   falls back not to <c>Font.Color</c> but to the theme 'text' token (the same idiom as other platform controls in
    ///   this repository, e.g. TVirtualKeyboard.KeyTextColor).
    /// </remarks>
    property TextColor: TColor read FTextColor write SetTextColor default clNone;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Winapi.Windows,   { MulDiv }
  Vcl.AnimTypes,      { ekLinear }
  Vcl.Style,          { ResolveStyleColor }
  Vcl.Themes;          { Theme }
{$ENDREGION}

{$REGION 'TScrollText'}

constructor TScrollText.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle - [csAcceptsControls];   { 자식을 담지 않는 리프 컨트롤 }
  TabStop := False;
  Width := 300;
  Height := 24;

  FActive := True;
  FBgColor := clNone;
  FDirection := sdRightToLeft;
  FGap := SCROLLTEXT_DEFAULT_GAP;
  FLines := TStringList.Create;
  FLines.OnChange := LinesChanged;
  FPeriodDirty := True;   { 첫 Paint 에서 반드시 한 번은 주기를 재도록 명시적으로 켠다. }
  FSpeed := SCROLLTEXT_DEFAULT_SPEED;
  FTextColor := clNone;
end;

destructor TScrollText.Destroy;
begin
  { 주의: 엔진에 유령 트랙을 남기지 않는다 — Self 가 해제된 뒤 콜백이 도는 사고를 막는다. }
  TAnimEngine.CancelFor(Self);

  FreeAndNil(FLines);

  inherited;
end;

function TScrollText.BuildHorizontalText: string;
begin
  { 줄 사이는 공백 하나로 — 가로 마퀴는 한 줄로 흘러야 의미가 있다. }
  Result := StringReplace(FLines.Text, sLineBreak, ' ', [rfReplaceAll]);
  Result := Result.Trim;
end;

procedure TScrollText.MetricsChanged;
begin
  inherited;

  RequestRestart;
end;

procedure TScrollText.Resize;
begin
  inherited;

  // 주기가 컨트롤 크기에 기댄다(ComputeScaledPeriod) — 크기가 바뀌면 다시 잰다.
  RequestRestart;
end;

function TScrollText.ComputeScaledPeriod: Single;
begin
  Result := 0;
  if FLines.Count = 0 then
  begin
    Exit;
  end;

  InitD2D;
  if D2D = nil then
  begin
    Exit;
  end;

  D2D.SetFont(Font.Name, Font.Size);

  var LScaledGap := MulDiv(FGap, CurrentPPI, 96);

  if IsHorizontal then
  begin
    var LText := BuildHorizontalText;
    if LText = '' then
    begin
      Exit;
    end;

    { 주의: 주기는 적어도 컨트롤 폭이다 — 「글 폭 + 간격」 이 폭보다 짧으면 두 벌로는 폭을 채우지 못해, 글이 가장자리에서 들어오지
      않고 가운데에서 툭 나타났다. 짧은 글은 한 벌이 폭을 다 지나간 뒤 다음 벌이 가장자리에서 들어온다. }
    Result := Max(D2D.TextWidth(LText) + LScaledGap, ClientWidth);
    Exit;
  end;

  var LLineHeight := D2D.GetFontMetrics.LineHeight;
  if LLineHeight <= 0 then
  begin
    Exit;
  end;

  // 세로도 같다 — 적어도 컨트롤 높이.
  Result := Max(FLines.Count * LLineHeight + LScaledGap, ClientHeight);
end;

procedure TScrollText.DrawVerticalBlock(AOffsetY: Integer; ALineHeight: Single; ATextColor: TColor);
begin
  for var I := 0 to FLines.Count - 1 do
  begin
    var LLine := FLines[I];
    if LLine = '' then
    begin
      Continue;
    end;

    var LY := AOffsetY + Round(I * ALineHeight);

    { 화면 밖 줄은 측정·그리기를 생략한다. }
    if (LY + Round(ALineHeight) < 0) or (LY > ClientHeight) then
    begin
      Continue;
    end;

    var LW := D2D.TextWidth(LLine);
    var LX := (ClientWidth - LW) div 2;

    D2D.DrawText(EscapeAmp(LLine), LX, LY, ATextColor);
  end;
end;

function TScrollText.EscapeAmp(const AText: string): string;
begin
  Result := StringReplace(AText, '&', '&&', [rfReplaceAll]);
end;

function TScrollText.GetLines: TStrings;
begin
  Result := FLines;
end;

function TScrollText.IsHorizontal: Boolean;
begin
  Result := FDirection in [sdLeftToRight, sdRightToLeft];
end;

procedure TScrollText.LinesChanged(ASender: TObject);
begin
  RequestRestart;
end;

procedure TScrollText.PaintHorizontal(ATextColor: TColor);
begin
  var LText := BuildHorizontalText;
  if LText = '' then
  begin
    Exit;
  end;

  var LTextH := D2D.TextHeight(LText);
  var LY := (ClientHeight - LTextH) div 2;

  var LSign := 1;
  if FDirection = sdRightToLeft then
  begin
    LSign := -1;
  end;

  var LPos1 := Round(FOffset) * LSign;
  var LPos2 := Round(LPos1 - FPeriod * LSign);

  var LEscaped := EscapeAmp(LText);
  D2D.DrawText(LEscaped, LPos1, LY, ATextColor);
  D2D.DrawText(LEscaped, LPos2, LY, ATextColor);
end;

procedure TScrollText.PaintVertical(ATextColor: TColor);
begin
  var LLineHeight := D2D.GetFontMetrics.LineHeight;
  if LLineHeight <= 0 then
  begin
    Exit;
  end;

  var LSign := 1;
  if FDirection = sdBottomToTop then
  begin
    LSign := -1;
  end;

  var LPos1 := Round(FOffset) * LSign;
  var LPos2 := Round(LPos1 - FPeriod * LSign);

  DrawVerticalBlock(LPos1, LLineHeight, ATextColor);
  DrawVerticalBlock(LPos2, LLineHeight, ATextColor);
end;

procedure TScrollText.RequestRestart;
begin
  TAnimEngine.Cancel(FAnimHandle);
  FAnimHandle := 0;
  FRunning := False;
  FOffset := 0;
  FPeriodDirty := True;

  { 주의: 여기서 ComputeScaledPeriod 를 부르지 않는다 — FLines/D2D 가 아직 준비되지 않았을 수
    있다(RequestRestart 선언부 remarks 참조). 실제 계산은 다음 Paint 로 미룬다. }
  Invalidate;
end;

procedure TScrollText.RestartAnimation;
begin
  if not FPeriodDirty then
  begin
    Exit;
  end;

  FPeriodDirty := False;
  FPeriod := ComputeScaledPeriod;

  { 정지 상태로 그려야 하는 경우 — 엔진을 아예 부르지 않는다(디자인타임은 엔진이 모른다). }
  if (csDesigning in ComponentState) or not FActive or (FSpeed <= 0) or (FPeriod <= 0) then
  begin
    Exit;
  end;

  var LScaledSpeed := MulDiv(FSpeed, CurrentPPI, 96);
  if LScaledSpeed < 1 then
  begin
    LScaledSpeed := 1;
  end;

  var LDurationMs := Round(FPeriod / LScaledSpeed * 1000);
  if LDurationMs < 1 then
  begin
    LDurationMs := 1;
  end;

  var LOptions := TAnimOptions.Default;
  LOptions.Loop := True;

  var LSelf := Self;
  FAnimHandle := TAnimEngine.Start(Self, LDurationMs, ekLinear,
    procedure(AProgress: Single)
    begin
      LSelf.FOffset := AProgress * LSelf.FPeriod;
    end, nil, LOptions);

  FRunning := FAnimHandle <> 0;
end;

procedure TScrollText.SetActive(AValue: Boolean);
begin
  if FActive <> AValue then
  begin
    FActive := AValue;
    RequestRestart;
  end;
end;

procedure TScrollText.SetBgColor(AValue: TColor);
begin
  if FBgColor <> AValue then
  begin
    FBgColor := AValue;
    Invalidate;
  end;
end;

procedure TScrollText.SetDirection(AValue: TScrollTextDirection);
begin
  if FDirection <> AValue then
  begin
    FDirection := AValue;
    RequestRestart;
  end;
end;

procedure TScrollText.SetGap(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FGap <> AValue then
  begin
    FGap := AValue;
    RequestRestart;
  end;
end;

procedure TScrollText.SetLines(const AValue: TStrings);
begin
  { Assign 이 내부적으로 OnChange(LinesChanged)를 발화 → RequestRestart 까지 이어진다. }
  FLines.Assign(AValue);
end;

procedure TScrollText.SetSpeed(AValue: Integer);
begin
  if FSpeed <> AValue then
  begin
    FSpeed := AValue;
    RequestRestart;
  end;
end;

procedure TScrollText.SetTextColor(AValue: TColor);
begin
  if FTextColor <> AValue then
  begin
    FTextColor := AValue;
    Invalidate;
  end;
end;

procedure TScrollText.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  { 주의: Gap·Speed 는 96DPI 논리값을 매번 MulDiv 로 스케일해 쓰므로 캐시된 px 메트릭은
    없다 — 다만 주기(px)·지속시간(ms)은 새 DPI 기준으로 다시 계산해야 한다. }
  RequestRestart;
end;

procedure TScrollText.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 주의: 주기 재계산은 D2D 가 확실히 유효한(BeginD2DPaint 성공) 이 시점에만 한다 — FPeriodDirty
    가 서 있지 않으면 RestartAnimation 은 즉시 반환하는 무동작이다. }
  RestartAnimation;

  var LBgColor: TColor;
  ResolveStyleColor(FBgColor, Theme('bg'), LBgColor);
  D2D.Clear(LBgColor);

  if FLines.Count = 0 then
  begin
    Exit;
  end;

  var LTextColor: TColor;
  ResolveStyleColor(FTextColor, Theme('text'), LTextColor);

  { 주의: 분면(축정렬) 클립만 쓴다 — PushLayer 는 중간 알파 표면이라 안의 ClearType 텍스트가
    바래진다(이 저장소가 이미 겪은 문제). }
  D2D.PushClip(ClientRect);
  try
    if IsHorizontal then
    begin
      PaintHorizontal(LTextColor);
    end
    else
    begin
      PaintVertical(LTextColor);
    end;
  finally
    D2D.PopClip;
  end;
end;

function TScrollText.UIARole: TUIARole;
begin
  Result := urText;
end;

function TScrollText.UIAName: string;
begin
  Result := TrimRight(FLines.Text);

  if Result = '' then
  begin
    Result := Hint;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TScrollText.UIAValue: string;
begin
  Result := UIAName;
end;

function TScrollText.UIAPatterns: TUIAPatterns;
begin
  // 패턴 없음 — 흐르는 텍스트는 조작 대상이 아니다. Name/Value 로 전체 내용을 읽는다.
  Result := [];
end;

function TScrollText.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TScrollText.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TScrollText.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TScrollText.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TScrollText.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TScrollText.UIASetValue(const AValue: string);
begin
  // Value 패턴 쓰기 미지원 — 무동작.
end;

function TScrollText.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TScrollText.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음 — 무동작.
end;

procedure TScrollText.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음 — 무동작.
end;

procedure TScrollText.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 내부 요소 없음 — 무동작.
end;

function TScrollText.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TScrollText.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님 — 무동작.
end;

procedure TScrollText.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음 — 무동작.
end;

function TScrollText.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
  Result.ReadOnly := True;
end;

procedure TScrollText.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TScrollText.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TScrollText.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;

{$ENDREGION}

end.
