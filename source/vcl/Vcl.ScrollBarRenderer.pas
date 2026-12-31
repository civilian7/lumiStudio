/// <summary>
///   The single source (SSOT) of scroll bar shape, geometry and hit testing.
///   A stateless renderer: the caller (scroll controller / standalone TScrollBar / controls such as the grid that
///   used to draw their own scrolling) fills a <see cref="TScrollBarState"/> and passes it, and both drawing and
///   coordinate computation are handled here.
/// </summary>
/// <remarks>
///   Implements the Windows 11 standard two-stage behavior as a single specification that all controls
///   follow.
///   <list type="number">
///     <item>Hidden: with the mouse outside the control and no focus, nothing is drawn.</item>
///     <item>Thin bar: with the mouse over the control or with focus, only the thumb is shown, thin.
///           Track and arrows are not drawn.</item>
///     <item>Thick bar: when the mouse comes over the scroll bar band, track + thick thumb + arrows.</item>
///   </list>
///
///   Warning: the band that takes space (<c>Bounds</c>) is fixed at the thin width (<c>Width</c>=8), and
///   when expanded it widens only inward to the expanded width (<c>WidthExpanded</c>=17), overlapping the
///   content (<see cref="TScrollBarRenderer.ActiveBounds"/>). The reserved width does not change, so content does
///   not reflow on every hover.
/// </remarks>
unit Vcl.ScrollBarRenderer;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Types,
  System.Math,
  Winapi.Windows,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Scroll bar orientation.</summary>
  TSBOrientation = (
    sboVertical,
    sboHorizontal
  );

  /// <summary>Scroll bar parts: hit test result.</summary>
  TScrollBarPart = (
    sbpNone,
    /// <summary>Thumb (drag handle).</summary>
    sbpThumb,
    /// <summary>Track before the thumb (page back).</summary>
    sbpTrackBefore,
    /// <summary>Track after the thumb (page forward).</summary>
    sbpTrackAfter,
    /// <summary>Start arrow (up/left).</summary>
    sbpArrowLess,
    /// <summary>End arrow (down/right).</summary>
    sbpArrowMore
  );

  /// <summary>
  ///   Lane in which a marker is placed. The track width (height for horizontal bars) is divided so markers
  ///   with different meanings do not overlap (e.g. left = search matches, right = errors).
  /// </summary>
  TScrollMarkLane = (
    smlFull,     // the whole track width
    smlNear,     // the start third (left for vertical bars, top for horizontal)
    smlCenter,   // the middle third
    smlFar       // the end third (right for vertical bars, bottom for horizontal)
  );

  /// <summary>Marker shape.</summary>
  TScrollMarkShape = (
    smsBar,      // filled rectangle (default)
    smsLine,     // 1px line: marks position only
    smsDot       // small circle
  );

  /// <summary>
  ///   Position marker drawn over the scroll bar track: an overview ruler coordinate system in which the
  ///   whole content maps to the whole track, the same concept as VS Code's search match and error marks.
  /// </summary>
  /// <remarks>
  ///   <c>StartPos</c>/<c>EndPos</c> are content coordinates (pixels on the scroll axis).
  ///   They are always placed as a ratio of the whole content regardless of the current scroll position, so the
  ///   caller need not recompute them on every scroll.
  /// </remarks>
  TScrollMark = record
    /// <summary>Start position (content coordinates).</summary>
    StartPos: Integer;
    /// <summary>End position (content coordinates). If equal to StartPos, drawn with minimum thickness.</summary>
    EndPos: Integer;
    /// <summary>Color.</summary>
    Color: TColor;
    /// <summary>Opacity (0 to 1).</summary>
    Alpha: Single;
    /// <summary>Lane.</summary>
    Lane: TScrollMarkLane;
    /// <summary>Shape.</summary>
    Shape: TScrollMarkShape;
  end;

  /// <summary>Marker array.</summary>
  TScrollMarks = TArray<TScrollMark>;

  /// <summary>Single source of scroll bar render metrics and alpha. Sizes are logical values at 96 DPI, so
  ///   scale with <c>MulDiv(value, PPI, 96)</c> at use.
  ///   Changing a value changes the look of every control using this renderer; do not copy to one side
  ///   only.</summary>
  TScrollBarMetrics = record
  public
    const
      { Warning: the figures below are measured, not eyeballed.
          · GetSystemMetrics(SM_CXVSCROLL) = 17, SM_CYVSCROLL = 17 (96 DPI)
          · Pixel dump of a Windows scroll bar screenshot (measure-scrollbar.ps1):

              y=22 ........##......    2
              y=23 .......####.....    4
              y=24 ......+####+....    4(+AA)
              y=25 .....+######+...    6(+AA)
              y=26 .....########...    8
              y=27 .....########...    8     -> base 8, height 6

              track band 16px, thumb 6px (centered, ratio 0.375)

          With the height set to 4 the triangle looks flat and unlike Windows. }

      /// <summary>Band width that takes space: layout always reserves this value.</summary>
      /// <remarks>
      ///   Warning: reserving 17 (Windows SM_CXVSCROLL) all the time would leave only a 4px thumb in a 17 band, so
      ///   the right 6 to 7px look empty. So normally it takes only thumb 4 + 2 each side, and widens to
      ///   <c>WidthExpanded</c> only on hover and drag, with the widened part overlapping the content (the
      ///   Windows 11 and VS Code way).
      /// </remarks>
      Width = 8;
      /// <summary>Band width in the expanded (hover, drag) stage: measured Windows SM_CXVSCROLL = 17.
      ///   The part beyond <c>Width</c> takes no space and is drawn over the content.</summary>
      WidthExpanded = 17;
      /// <summary>Thumb thickness actually drawn in the thin stage (overlay hint).</summary>
      ThumbThin = 4;
      /// <summary>Thumb thickness in the thick (expanded) stage: measured Windows 6px.
      ///   As a ratio 6/17 is about 0.35: it does not fill the track but sits thin in the middle.</summary>
      ThumbThick = 6;
      /// <summary>Minimum thumb length.</summary>
      MinThumb = 20;
      /// <summary>Minimum marker thickness along the axis (at 96 DPI), so a one-line marker does not
/// disappear.</summary>
      MarkMinExtent = 2;
      /// <summary>Margin at both ends along the thumb length: measured Windows 1px (track start 32 -> thumb start
/// 33).</summary>
      ThumbInset = 1;
      /// <summary>Distance between the arrow triangle's base and the button's track-side edge.
      ///   Measured Windows: within a button y15..31 (17px) the triangle is y22..27, with 7 above and 4 below, so it
      ///   is offset toward the track, not centered. This value (4) decides the triangle-thumb gap
      ///   (4 + ThumbInset 1 = 5 rows, matching the measured Windows gap).</summary>
      ArrowGlyphMargin = 4;
      /// <summary>Thumb corner radius in the thin stage (rounded as an overlay).</summary>
      ThumbRadiusThin = 2;
      /// <summary>Thumb corner radius in the thick (expanded) stage: half the thickness makes fully round ends, a pill
      ///   shape. Windows scroll bar thumbs have this shape.</summary>
      ThumbRadiusThick = ThumbThick div 2;
      /// <summary>Alias for compatibility with the old name (referenced by TextEditor). Same as the thin stage radius.
      ///   TextEditor still draws its own scroll bar, so it shares only this value.</summary>
      ThumbRadius = ThumbRadiusThin;
      /// <summary>Arrow button length (along the band): measured Windows SM_CYVSCROLL = 17 (square).
      ///   This area is reserved even when arrows are hidden.</summary>
      ArrowSize = WidthExpanded;
      /// <summary>Arrow triangle base: measured Windows 8px.</summary>
      ArrowGlyphW = 8;
      /// <summary>Arrow triangle height: measured Windows 6px (y 22..27).
      ///   Taking half the base (4) looks flat.</summary>
      ArrowGlyphH = 6;
      /// <summary>Width of the flat part at the arrow tip (96 DPI logical px).
      ///   The Windows glyph tip is not a single point but a 2px flat trapezoid (the top row is `##`), so the
      ///   AA on both sides lies symmetrically as `+####+`.
      ///   <para>
      ///   Warning: drawing a single-point triangle puts the tip on a pixel boundary, giving AA on one side only, and
      ///   the glyph looks tilted. Imitating bluntness with a stroke (ArrowGlyphSoften) had side effects (larger
      ///   size or odd width) and was dropped: the geometry itself is made a trapezoid.
      ///   </para></summary>
      ArrowGlyphTip = 2;
      /// <summary>
      ///   Opacity of the background (<c>scrollbar.track</c>) laid when the expanded band overlaps the
      ///   content.
      /// </summary>
      /// <remarks>
      ///   Warning: laid translucent, the text below shows through faintly and looks messy. Since the point of
      ///   overlapping is to hide what is below, it is opaque.
      /// </remarks>
      OverlayTrackAlpha = 1.0;
      /// <summary>Thumb opacity in the thin stage (an overlay on content, so slightly see-through).</summary>
      ThumbAlpha = 0.9;
      /// <summary>Thumb opacity in the thick (expanded) stage: solid.
      ///   The Windows thumb is not translucent but a solid mid gray (scrollbar token = #AEAEAE).
      ///   Fading with alpha blurs the distinction from the track.</summary>
      ThumbExpandedAlpha = 1.0;
      /// <summary>Opacity on thumb hover/drag (the color token changes to scrollbar.hover).</summary>
      ThumbActiveAlpha = 1.0;
  end;

  /// <summary>State snapshot of one scroll bar passed to the renderer.</summary>
  TScrollBarState = record
    /// <summary>Orientation.</summary>
    Orientation: TSBOrientation;
    /// <summary>Band area that takes space (client coordinates, at the control's right/bottom edge).
    ///   Its width/height is usually <see cref="TScrollBarRenderer.BarThickness"/>. When expanded the renderer
    ///   widens it inward (<see cref="TScrollBarRenderer.ActiveBounds"/>).</summary>
    Bounds: TRect;
    /// <summary>Total content length (scroll axis).</summary>
    ContentSize: Integer;
    /// <summary>Visible length (scroll axis).</summary>
    ViewSize: Integer;
    /// <summary>Current scroll offset.</summary>
    Offset: Integer;
    /// <summary>Current DPI.</summary>
    PPI: Integer;
    /// <summary>Whether in stage 2 (thick + track + arrows). Usually "hovering over the band or dragging".</summary>
    Expanded: Boolean;
    /// <summary>The thumb is highlighted (hover).</summary>
    ThumbHot: Boolean;
    /// <summary>The thumb is being dragged.</summary>
    Dragging: Boolean;
    /// <summary>Arrow to highlight now (sbpArrowLess/sbpArrowMore). Any other value means none.</summary>
    HotArrow: TScrollBarPart;
    /// <summary>Whether to draw arrows in the expanded stage. If False, only track + thumb.</summary>
    ShowArrows: Boolean;
    /// <summary>Position markers drawn over the track. Nothing is drawn if empty.</summary>
    Marks: TScrollMarks;
  end;

  /// <summary>Points at which custom drawing steps in.</summary>
  TScrollMarkStage = (
    /// <summary>After drawing track and markers, before the thumb. For backgrounds that may be covered by the
/// thumb.</summary>
    smgBeforeThumb,
    /// <summary>After thumb and arrows are drawn (topmost). For highlights and badges.</summary>
    smgAfterThumb
  );

  /// <summary>
  ///   Scroll bar custom drawing callback. All values needed for coordinates are in <c>AState</c>; convert content
  ///   coordinates to pixels with <see cref="TScrollBarRenderer.ContentToTrackPos"/>.
  /// </summary>
  /// <param name="ASender">The control that exposed the event.</param>
  /// <param name="AD2D">Canvas to draw on. Coordinates are relative to the host client.</param>
  /// <param name="AState">Current scroll bar state (geometry, offset, DPI).</param>
  /// <param name="AStage">Point of the call.</param>
  TScrollMarkDrawEvent = procedure(ASender: TObject; AD2D: TD2DCanvas;
    const AState: TScrollBarState; AStage: TScrollMarkStage) of object;

  /// <summary>Scroll bar renderer (stateless). All methods are class methods.</summary>
  TScrollBarRenderer = class
  public
    /// <summary>Band width that takes space (px): the width layout should reserve, regardless of expansion.</summary>
    /// <param name="APPI">Current DPI.</param>
    /// <returns>Band width scaled by DPI.</returns>
    class function BarThickness(APPI: Integer): Integer; static;
    /// <summary>Band width in the expanded stage (px). The part beyond <c>BarThickness</c> overlaps the content.
    ///   Callers with no room to overlap, such as a standalone scroll bar control, size <c>Bounds</c> to this
    ///   width.</summary>
    /// <param name="APPI">Current DPI.</param>
    /// <returns>Expanded band width scaled by DPI.</returns>
    class function ExpandedThickness(APPI: Integer): Integer; static;
    /// <summary>
    ///   Band area drawn and hit tested now. In the expanded stage, if <c>Bounds</c> is thinner than the expanded
    ///   width, the rectangle widened inward (left for vertical bars, top for horizontal); otherwise
    ///   <c>Bounds</c> as is.
    /// </summary>
    /// <remarks>
    ///   A caller deciding "is the mouse over the scroll bar" must use this, not <c>Bounds</c>: then expansion holds
    ///   until the mouse leaves the widened band, and clicks on the overlapping part do not leak to the content.
    /// </remarks>
    class function ActiveBounds(const AState: TScrollBarState): TRect; static;
    /// <summary>
    ///   Length taken by one arrow button (along the band, px). 0 only when ShowArrows is False.
    /// </summary>
    /// <remarks>
    ///   Warning: the same value regardless of expansion. As on Windows, that area is left empty even when arrows
    ///   are not drawn, and track and thumb are drawn only inside it.
    ///   This keeps the thumb position and length unchanged between the thin and thick stages (subtracting the
    ///   area only when expanded would make the thumb jump on every hover).
    /// </remarks>
    class function ArrowExtent(const AState: TScrollBarState): Integer; static;
    /// <summary>Whether arrows are actually drawn (expanded stage + ShowArrows).</summary>
    class function ArrowsVisible(const AState: TScrollBarState): Boolean; static;
    /// <summary>Arrow button area. Empty rectangle if there are no arrows.</summary>
    /// <param name="ALess">True for the start side (up/left), False for the end side (down/right).</param>
    class function ArrowRect(const AState: TScrollBarState; ALess: Boolean): TRect; static;
    /// <summary>Track area the thumb moves in (the span without the arrows).</summary>
    class function TrackRect(const AState: TScrollBarState): TRect; static;
    /// <summary>Thumb area for the current offset.</summary>
    class function ThumbRect(const AState: TScrollBarState): TRect; static;
    /// <summary>Determines which part the coordinates are in.</summary>
    class function HitTest(const AState: TScrollBarState; AX, AY: Integer): TScrollBarPart; static;
    /// <summary>Maximum scrollable offset.</summary>
    class function MaxOffset(const AState: TScrollBarState): Integer; static;
    /// <summary>Offset when the thumb is dragged to APos (coordinate along the band).</summary>
    class function OffsetFromThumbPos(const AState: TScrollBarState; APos: Integer): Integer; static;
    /// <summary>
    ///   Converts a content coordinate to a pixel coordinate on the track (overview coordinates: the whole content
    ///   maps to the whole track).
    /// </summary>
    /// <param name="AState">Current state.</param>
    /// <param name="APos">Content coordinate (scroll axis).</param>
    /// <returns>Y pixel for vertical bars, X for horizontal. Track start if there is no content.</returns>
    class function ContentToTrackPos(const AState: TScrollBarState; APos: Integer): Integer; static;
    /// <summary>Rectangle one marker takes.</summary>
    class function MarkRect(const AState: TScrollBarState; const AMark: TScrollMark): TRect; static;
    /// <summary>Draws all markers in the state. Called internally by <c>Paint</c>.</summary>
    class procedure PaintMarks(AD2D: TD2DCanvas; const AState: TScrollBarState); static;
    /// <summary>Draws the scroll bar according to the state.</summary>
    /// <param name="AD2D">Canvas.</param>
    /// <param name="AState">State.</param>
    /// <param name="ASender">Sender passed to the custom drawing callback. Ignored without a callback.</param>
    /// <param name="AOnDraw">Custom drawing callback. If nil the hook is not called.</param>
    class procedure Paint(AD2D: TD2DCanvas; const AState: TScrollBarState;
      ASender: TObject = nil; AOnDraw: TScrollMarkDrawEvent = nil); static;
  end;

implementation

{$REGION 'TScrollBarRenderer'}

class function TScrollBarRenderer.BarThickness(APPI: Integer): Integer;
begin
  Result := MulDiv(TScrollBarMetrics.Width, APPI, 96);
end;

class function TScrollBarRenderer.ExpandedThickness(APPI: Integer): Integer;
begin
  Result := MulDiv(TScrollBarMetrics.WidthExpanded, APPI, 96);
end;

class function TScrollBarRenderer.ActiveBounds(const AState: TScrollBarState): TRect;
begin
  Result := AState.Bounds;
  if (not AState.Expanded) or Result.IsEmpty then
  begin
    Exit;
  end;

  // 띠는 컨트롤의 오른쪽/아래 가장자리에 붙어 있으므로 바깥이 아니라 안쪽(내용 쪽)으로 넓힌다.
  var LWide := ExpandedThickness(AState.PPI);
  if AState.Orientation = sboVertical then
  begin
    if Result.Width < LWide then
    begin
      Result.Left := Result.Right - LWide;
    end;
  end
  else
  begin
    if Result.Height < LWide then
    begin
      Result.Top := Result.Bottom - LWide;
    end;
  end;
end;

class function TScrollBarRenderer.ArrowExtent(const AState: TScrollBarState): Integer;
begin
  Result := 0;
  if not AState.ShowArrows then
  begin
    Exit;
  end;

  // 주의: Expanded 를 보지 않는다 — 화살표를 감춰도 영역은 그대로 예약해야
  //   얇음↔굵음 전환에서 썸이 움직이지 않는다(Windows 동작과 동일).
  Result := MulDiv(TScrollBarMetrics.ArrowSize, AState.PPI, 96);

  { 너무 짧은 스크롤바에서는 화살표를 포기한다 — 양끝 화살표 + 최소 썸이 들어갈 길이가
    안 되면 트랙이 0 이 되어 썸이 아예 사라진다. Windows 도 짧아지면 화살표를 없앤다. }
  var LBarLen: Integer;
  if AState.Orientation = sboVertical then
  begin
    LBarLen := AState.Bounds.Height;
  end
  else
  begin
    LBarLen := AState.Bounds.Width;
  end;

  var LNeed := Result * 2 + MulDiv(TScrollBarMetrics.MinThumb, AState.PPI, 96);
  if LBarLen < LNeed then
  begin
    Result := 0;
  end;
end;

class function TScrollBarRenderer.ArrowsVisible(const AState: TScrollBarState): Boolean;
begin
  Result := AState.ShowArrows and AState.Expanded;
end;

class function TScrollBarRenderer.ArrowRect(const AState: TScrollBarState; ALess: Boolean): TRect;
begin
  Result := TRect.Empty;

  var LArrow := ArrowExtent(AState);
  if LArrow <= 0 then
  begin
    Exit;
  end;

  var LB := ActiveBounds(AState);
  if AState.Orientation = sboVertical then
  begin
    if ALess then
    begin
      Result := Rect(LB.Left, LB.Top, LB.Right, LB.Top + LArrow);
    end
    else
    begin
      Result := Rect(LB.Left, LB.Bottom - LArrow, LB.Right, LB.Bottom);
    end;
  end
  else
  begin
    if ALess then
    begin
      Result := Rect(LB.Left, LB.Top, LB.Left + LArrow, LB.Bottom);
    end
    else
    begin
      Result := Rect(LB.Right - LArrow, LB.Top, LB.Right, LB.Bottom);
    end;
  end;
end;

class function TScrollBarRenderer.TrackRect(const AState: TScrollBarState): TRect;
begin
  Result := ActiveBounds(AState);

  var LArrow := ArrowExtent(AState);
  if LArrow <= 0 then
  begin
    Exit;
  end;

  if AState.Orientation = sboVertical then
  begin
    Inc(Result.Top, LArrow);
    Dec(Result.Bottom, LArrow);
  end
  else
  begin
    Inc(Result.Left, LArrow);
    Dec(Result.Right, LArrow);
  end;
end;

class function TScrollBarRenderer.MaxOffset(const AState: TScrollBarState): Integer;
begin
  Result := Max(0, AState.ContentSize - AState.ViewSize);
end;

class function TScrollBarRenderer.ThumbRect(const AState: TScrollBarState): TRect;
begin
  Result := TRect.Empty;

  if (AState.ContentSize <= 0) or (AState.ViewSize <= 0) or (AState.ContentSize <= AState.ViewSize) then
  begin
    Exit;
  end;

  var LTrack := TrackRect(AState);
  var LInset := MulDiv(TScrollBarMetrics.ThumbInset, AState.PPI, 96);
  var LMinThumb := MulDiv(TScrollBarMetrics.MinThumb, AState.PPI, 96);

  // 두께는 단계에 따라 다르다 — 지금 띠(ActiveBounds) 중앙에 정렬해 그린다.
  var LThickLogical := TScrollBarMetrics.ThumbThin;
  if AState.Expanded then
  begin
    LThickLogical := TScrollBarMetrics.ThumbThick;
  end;

  var LThick := MulDiv(LThickLogical, AState.PPI, 96);

  { 띠 폭을 넘지 않도록 클램프 — 호출자가 Bounds 를 규격보다 좁게 준 경우
    (드롭다운 팝업 등) 썸이 밖으로 삐져나오는 것을 막는다. }
  var LBandThick: Integer;
  if AState.Orientation = sboVertical then
  begin
    LBandThick := LTrack.Width;
  end
  else
  begin
    LBandThick := LTrack.Height;
  end;

  if LThick > LBandThick then
  begin
    LThick := LBandThick;
  end;

  var LMax := MaxOffset(AState);

  if AState.Orientation = sboVertical then
  begin
    var LTrackLen := LTrack.Height - LInset * 2;
    if LTrackLen <= 0 then
    begin
      Exit;
    end;

    var LLen := Max(LMinThumb, MulDiv(LTrackLen, AState.ViewSize, AState.ContentSize));
    if LLen > LTrackLen then
    begin
      LLen := LTrackLen;
    end;

    var LPos := LTrack.Top + LInset;
    if LMax > 0 then
    begin
      LPos := LPos + MulDiv(LTrackLen - LLen, AState.Offset, LMax);
    end;

    { 띠 안에서 썸을 중앙에 놓는다 — 남는 여백을 반으로 나눈다.
      주의: 화살표 글리프와 <b>같은 중심</b>이 되어야 한다. 글리프는 밑변이
      [LCX − LW div 2, +LW] = 띠 17 / 폭 8 기준 [4,12] 로 중심 8.0 이다.
      썸도 [5,11] 로 중심 8.0 이 되도록 여백을 내림으로 나눈다(올림하면 [6,12]=9.0 로 어긋난다). }
    var LLead := (LTrack.Width - LThick) div 2;
    Result := Rect(LTrack.Left + LLead, LPos, LTrack.Left + LLead + LThick, LPos + LLen);
  end
  else
  begin
    var LTrackLen := LTrack.Width - LInset * 2;
    if LTrackLen <= 0 then
    begin
      Exit;
    end;

    var LLen := Max(LMinThumb, MulDiv(LTrackLen, AState.ViewSize, AState.ContentSize));
    if LLen > LTrackLen then
    begin
      LLen := LTrackLen;
    end;

    var LPos := LTrack.Left + LInset;
    if LMax > 0 then
    begin
      LPos := LPos + MulDiv(LTrackLen - LLen, AState.Offset, LMax);
    end;

    { 가로바도 동일 규칙(위 주석 참조). }
    var LLead := (LTrack.Height - LThick) div 2;
    Result := Rect(LPos, LTrack.Top + LLead, LPos + LLen, LTrack.Top + LLead + LThick);
  end;
end;

class function TScrollBarRenderer.OffsetFromThumbPos(const AState: TScrollBarState; APos: Integer): Integer;
begin
  Result := 0;

  var LMax := MaxOffset(AState);
  if LMax <= 0 then
  begin
    Exit;
  end;

  var LTrack := TrackRect(AState);
  var LInset := MulDiv(TScrollBarMetrics.ThumbInset, AState.PPI, 96);
  var LThumb := ThumbRect(AState);

  var LTrackLen: Integer;
  var LThumbLen: Integer;
  var LRel: Integer;

  if AState.Orientation = sboVertical then
  begin
    LTrackLen := LTrack.Height - LInset * 2;
    LThumbLen := LThumb.Height;
    LRel := APos - (LTrack.Top + LInset);
  end
  else
  begin
    LTrackLen := LTrack.Width - LInset * 2;
    LThumbLen := LThumb.Width;
    LRel := APos - (LTrack.Left + LInset);
  end;

  var LSpan := LTrackLen - LThumbLen;
  if LSpan <= 0 then
  begin
    Exit;
  end;

  Result := EnsureRange(MulDiv(LRel, LMax, LSpan), 0, LMax);
end;

class function TScrollBarRenderer.HitTest(const AState: TScrollBarState; AX, AY: Integer): TScrollBarPart;
begin
  Result := sbpNone;

  var LPt := Point(AX, AY);
  if not ActiveBounds(AState).Contains(LPt) then
  begin
    Exit;
  end;

  { 화살표는 '보일 때'만 클릭 대상이다 — 감춰진 상태에서 보이지 않는 버튼을 누르게 하면 안 된다.
    (영역 자체는 항상 예약돼 있지만, 그때는 아무 동작도 하지 않는다.) }
  if ArrowsVisible(AState) then
  begin
    if ArrowRect(AState, True).Contains(LPt) then
    begin
      Exit(sbpArrowLess);
    end;

    if ArrowRect(AState, False).Contains(LPt) then
    begin
      Exit(sbpArrowMore);
    end;
  end
  else
  begin
    { 감춰진 화살표 영역 — 트랙이 아니므로 페이지 스크롤도 하지 않는다. }
    if (not ArrowRect(AState, True).IsEmpty) and
       (ArrowRect(AState, True).Contains(LPt) or ArrowRect(AState, False).Contains(LPt)) then
    begin
      Exit(sbpNone);
    end;
  end;

  var LThumb := ThumbRect(AState);

  // 썸 히트는 띠 폭 전체로 넓힌다 — 얇게 그려진 상태에서도 잡기 쉬워야 한다.
  if AState.Orientation = sboVertical then
  begin
    if (not LThumb.IsEmpty) and (AY >= LThumb.Top) and (AY < LThumb.Bottom) then
    begin
      Exit(sbpThumb);
    end;

    if LThumb.IsEmpty or (AY < LThumb.Top) then
    begin
      Exit(sbpTrackBefore);
    end;

    Exit(sbpTrackAfter);
  end;

  if (not LThumb.IsEmpty) and (AX >= LThumb.Left) and (AX < LThumb.Right) then
  begin
    Exit(sbpThumb);
  end;

  if LThumb.IsEmpty or (AX < LThumb.Left) then
  begin
    Exit(sbpTrackBefore);
  end;

  Result := sbpTrackAfter;
end;

class function TScrollBarRenderer.ContentToTrackPos(const AState: TScrollBarState;
  APos: Integer): Integer;
begin
  var LTrack := TrackRect(AState);

  var LStart := LTrack.Top;
  var LLen := LTrack.Height;
  if AState.Orientation = sboHorizontal then
  begin
    LStart := LTrack.Left;
    LLen := LTrack.Width;
  end;

  if (AState.ContentSize <= 0) or (LLen <= 0) then
  begin
    Result := LStart;
    Exit;
  end;

  Result := LStart + Round(EnsureRange(APos / AState.ContentSize, 0, 1) * LLen);
end;

class function TScrollBarRenderer.MarkRect(const AState: TScrollBarState;
  const AMark: TScrollMark): TRect;
begin
  var LTrack := TrackRect(AState);
  var LFrom := ContentToTrackPos(AState, Min(AMark.StartPos, AMark.EndPos));
  var LTo := ContentToTrackPos(AState, Max(AMark.StartPos, AMark.EndPos));

  { 아주 짧은 구간도 보이도록 최소 두께를 준다 — 한 줄짜리 마커가 사라지는 것을 막는다. }
  var LMin := MulDiv(TScrollBarMetrics.MarkMinExtent, AState.PPI, 96);
  if LTo - LFrom < LMin then
  begin
    LTo := LFrom + LMin;
  end;

  { 레인 — 트랙의 <b>가로 방향</b>(가로바는 세로 방향)을 3등분한다. }
  var LCrossFrom := LTrack.Left;
  var LCrossTo := LTrack.Right;
  if AState.Orientation = sboHorizontal then
  begin
    LCrossFrom := LTrack.Top;
    LCrossTo := LTrack.Bottom;
  end;

  var LCross := LCrossTo - LCrossFrom;
  var LThird := LCross div 3;

  case AMark.Lane of
    smlNear:
      begin
        LCrossTo := LCrossFrom + LThird;
      end;

    smlCenter:
      begin
        LCrossFrom := LCrossFrom + LThird;
        LCrossTo := LCrossFrom + LThird;
      end;

    smlFar:
      begin
        LCrossFrom := LCrossTo - LThird;
      end;
  end;

  if AState.Orientation = sboHorizontal then
  begin
    Result := Rect(LFrom, LCrossFrom, LTo, LCrossTo);
  end
  else
  begin
    Result := Rect(LCrossFrom, LFrom, LCrossTo, LTo);
  end;
end;

class procedure TScrollBarRenderer.PaintMarks(AD2D: TD2DCanvas; const AState: TScrollBarState);
begin
  for var I := 0 to High(AState.Marks) do
  begin
    var LMark := AState.Marks[I];
    var LRect := MarkRect(AState, LMark);
    if LRect.IsEmpty then
    begin
      Continue;
    end;

    var LAlpha := LMark.Alpha;
    if LAlpha <= 0 then
    begin
      LAlpha := 1.0;   // 0 은 "지정 안 함"으로 본다 — 기본값 레코드가 안 보이는 사고를 막는다
    end;

    case LMark.Shape of
      smsLine:
        begin
          { 축 방향 1px 선 — 위치만 알리는 용도 }
          if AState.Orientation = sboHorizontal then
          begin
            LRect.Right := LRect.Left + Max(1, MulDiv(1, AState.PPI, 96));
          end
          else
          begin
            LRect.Bottom := LRect.Top + Max(1, MulDiv(1, AState.PPI, 96));
          end;

          AD2D.FillRect(LRect, LMark.Color, LAlpha);
        end;

      smsDot:
        begin
          var LD := Min(LRect.Width, LRect.Height);
          AD2D.FillRoundRect(Rect(LRect.Left, LRect.Top, LRect.Left + LD, LRect.Top + LD),
            LD div 2, LMark.Color, LAlpha);
        end;
    else
      begin
        AD2D.FillRect(LRect, LMark.Color, LAlpha);
      end;
    end;
  end;
end;

class procedure TScrollBarRenderer.Paint(AD2D: TD2DCanvas; const AState: TScrollBarState;
  ASender: TObject; AOnDraw: TScrollMarkDrawEvent);

  { 화살표 글리프 — Windows 스크롤바와 동일하게 <b>꼭짓점이 평평한 사다리꼴</b>.
    한 점짜리 삼각형은 꼭짓점이 픽셀 경계에 걸려 한쪽에만 AA 가 생겨 기울어 보인다.
    ADir: 0=위,1=아래,2=왼쪽,3=오른쪽 }
  procedure DrawArrow(const ARect: TRect; ADir: Integer; AColor: TColor);
  begin
    var LW := MulDiv(TScrollBarMetrics.ArrowGlyphW, AState.PPI, 96);
    var LH := MulDiv(TScrollBarMetrics.ArrowGlyphH, AState.PPI, 96);
    var LTip := MulDiv(TScrollBarMetrics.ArrowGlyphTip, AState.PPI, 96);
    var LMargin := MulDiv(TScrollBarMetrics.ArrowGlyphMargin, AState.PPI, 96);
    var LCX := (ARect.Left + ARect.Right) div 2;
    var LCY := (ARect.Top + ARect.Bottom) div 2;

    { 밑변은 시작점 + LW 로 정확한 폭을 만든다(±(LW div 2)는 홀수에서 1px 줄어든다).
      평평한 꼭짓점을 밑변과 같은 중심에 놓아 좌우 기울기를 대칭으로 만든다. }
    var LStart := LW div 2;
    var LTipOff := (LW - LTip) div 2;   // 밑변 시작점 기준 꼭짓점 시작 위치

    { 주의: 글리프는 버튼 중앙이 아니라 트랙 쪽 가장자리에서 LMargin 떨어진 곳에 밑변을 둔다
      (Windows 실측). 중앙 정렬하면 썸과의 간격이 실물보다 넓어진다. }
    case ADir of
      0:  // 위 — 밑변이 아래(트랙 쪽), 평평한 꼭짓점이 위
        begin
          var LBase := ARect.Bottom - LMargin;
          var LL := LCX - LStart;
          AD2D.FillPolygon([Point(LL + LTipOff, LBase - LH),
                            Point(LL + LTipOff + LTip, LBase - LH),
                            Point(LL + LW, LBase),
                            Point(LL, LBase)], AColor);
        end;
      1:  // 아래
        begin
          var LBase := ARect.Top + LMargin;
          var LL := LCX - LStart;
          AD2D.FillPolygon([Point(LL + LTipOff, LBase + LH),
                            Point(LL + LTipOff + LTip, LBase + LH),
                            Point(LL + LW, LBase),
                            Point(LL, LBase)], AColor);
        end;
      2:  // 왼쪽 — 가로 방향은 폭/높이 축을 바꿔 쓴다
        begin
          var LBase := ARect.Right - LMargin;
          var LT := LCY - LStart;
          AD2D.FillPolygon([Point(LBase - LH, LT + LTipOff),
                            Point(LBase - LH, LT + LTipOff + LTip),
                            Point(LBase, LT + LW),
                            Point(LBase, LT)], AColor);
        end;
    else  // 오른쪽
      begin
        var LBase := ARect.Left + LMargin;
        var LT := LCY - LStart;
        AD2D.FillPolygon([Point(LBase + LH, LT + LTipOff),
                          Point(LBase + LH, LT + LTipOff + LTip),
                          Point(LBase, LT + LW),
                          Point(LBase, LT)], AColor);
      end;
    end;
  end;

begin
  if AState.Bounds.IsEmpty then
  begin
    Exit;
  end;

  var LThumb := ThumbRect(AState);
  if LThumb.IsEmpty then
  begin
    Exit;   // 스크롤할 내용이 없음
  end;

  { 1단계(얇음)에서는 배경을 그리지 않는다 — 썸만 콘텐츠 위에 얹힌다.
    2단계에서는 띠 전체(Bounds)를 한 가지 색으로 칠한다.

    주의: 화살표 자리에 별도 배경을 칠하지 않는다 — Windows 실물(사용자 제공 스크린샷)에서
      화살표 뒤 배경과 트랙 배경이 같은 색이고, 버튼 경계선이 보이지 않는다.
      한때 scrollbar.button 으로 구분해 칠했으나 그게 "호버 시 모양이 다르다"의 원인이었다.
      (토큰 자체는 남겨 두어 원하는 테마가 덮어쓸 수 있게 한다.)
    썸이 움직이는 구간은 여전히 TrackRect(화살표 영역 제외)로 제한된다 — 배경 칠과 별개다. }
  { 주의: <b>호버해도 트랙 배경을 칠하지 않는다</b>.
    확장 단계에서 알려야 할 것은 <b>「지금 잡을 수 있다」</b>이고, 그것은 <b>굵어진 썸과
    위아래 화살표</b>가 이미 말한다. 띠를 통째로 덮으면 <b>내용 위에 색판이 얹혀</b>
    글이 흐려지고, 마우스가 스칠 때마다 <b>넓은 면적이 깜빡여</b> 시선을 뺏는다.
    주의: <b>색을 바꿔 칠하는 것도 답이 아니다.</b> <c>scrollbar.track</c>(밝은 색)은
      어두운 바탕에서 <b>밝은 띠</b>가 되고, 썸 색을 옅게 깔아도 색판은 남는다 —
      「어느 색으로 칠할까」가 아니라 <b>칠할 이유가 없다</b>.
    주의: <c>scrollbar.track</c> 토큰은 그대로 둔다 — 테마가 굳이 띠를 그리고 싶으면 쓸 수
      있게 남긴 자리다. 기본 경로는 읽지 않는다.
    주의: <b>예외 — 확장된 띠가 내용 위에 겹칠 때</b>(얇은 띠 + 호버 확장).
      그때는 굵은 썸과 화살표가 글자 <b>위에</b> 놓여 글자와 뒤섞이므로, 밑을 가리는
      불투명 배경을 깐다(Windows 11 오버레이 스크롤바와 같다). 겹치지 않는 경우
      (독립 스크롤바처럼 Bounds 가 이미 확장 폭)는 위 규칙대로 칠하지 않는다. }
  var LActive := ActiveBounds(AState);
  if (LActive.Width <> AState.Bounds.Width) or (LActive.Height <> AState.Bounds.Height) then
  begin
    AD2D.FillRect(LActive, Theme('scrollbar.track'), TScrollBarMetrics.OverlayTrackAlpha);
  end;

  { 위치 마커 — 트랙 위, 썸 아래. 개요(overview ruler) 좌표계라 스크롤 위치와 무관하다. }
  PaintMarks(AD2D, AState);

  if Assigned(AOnDraw) then
  begin
    AOnDraw(ASender, AD2D, AState, smgBeforeThumb);
  end;

  { 썸 — 단계별로 두께·반경·색이 다르다.
    얇은 단계는 오버레이 힌트라 진하게, 확장 단계는 Windows 처럼 트랙 폭을 채우는
    중간 회색 사각형으로 그린다(같은 진한 색을 넓게 칠하면 지나치게 무겁다). }
  var LRadiusLogical := TScrollBarMetrics.ThumbRadiusThin;
  var LColor := Theme('scrollbar.thumb');
  var LAlpha := TScrollBarMetrics.ThumbAlpha;

  { 확장 단계의 기본 색은 scrollbar.thumb.hover 다.
    Windows 실측(9.png)에서 확장된 스크롤바의 썸과 화살표가 <b>모두 #858585</b> 로 같고,
    우리 라이트 테마의 scrollbar.thumb.hover(#888888)가 이 값과 사실상 같다.
    기본 토큰 scrollbar.thumb(#AEAEAE)은 그보다 밝아 확장 상태에 쓰면 실물보다 흐리다. }
  if AState.Expanded then
  begin
    LRadiusLogical := TScrollBarMetrics.ThumbRadiusThick;
    LAlpha := TScrollBarMetrics.ThumbExpandedAlpha;
    LColor := Theme('scrollbar.thumb.hover');
  end;

  if AState.Dragging or AState.ThumbHot then
  begin
    LColor := Theme('scrollbar.thumb.hover');
    LAlpha := TScrollBarMetrics.ThumbActiveAlpha;
  end;

  { the ends of the thumb are square too in a flat look, not a pill }
  var LRadius := if GD2DSquareCorners then 0 else MulDiv(LRadiusLogical, AState.PPI, 96);
  if LRadius > 0 then
  begin
    AD2D.FillRoundRect(LThumb, LRadius, LColor, LAlpha);
  end
  else
  begin
    AD2D.FillRect(LThumb, LColor, LAlpha);
  end;

  { 화살표는 확장 단계에서만 그린다(영역은 항상 예약돼 있다).
    주의: 여기서 Exit 하지 않는다 — 아래 커스텀 드로잉 훅은 화살표 유무와 무관하게 불려야 한다. }
  if ArrowsVisible(AState) then
  begin
    { 화살표는 썸과 <b>같은 색</b>이다(Windows 실측: 둘 다 #858585).
      기본 토큰(#AEAEAE)을 쓰면 화살표만 썸보다 밝아진다.
      개별 화살표에 마우스가 올라가면 그것만 한 단계 강조한다. }
    var LArrowBase := Theme('scrollbar.thumb.hover');

    var LLessColor := LArrowBase;
    if AState.HotArrow = sbpArrowLess then
    begin
      LLessColor := Theme('scrollbar.thumb.pressed');
    end;

    var LMoreColor := LArrowBase;
    if AState.HotArrow = sbpArrowMore then
    begin
      LMoreColor := Theme('scrollbar.thumb.pressed');
    end;

    if AState.Orientation = sboVertical then
    begin
      DrawArrow(ArrowRect(AState, True), 0, LLessColor);
      DrawArrow(ArrowRect(AState, False), 1, LMoreColor);
    end
    else
    begin
      DrawArrow(ArrowRect(AState, True), 2, LLessColor);
      DrawArrow(ArrowRect(AState, False), 3, LMoreColor);
    end;
  end;

  if Assigned(AOnDraw) then
  begin
    AOnDraw(ASender, AD2D, AState, smgAfterThumb);
  end;
end;
{$ENDREGION}

end.
