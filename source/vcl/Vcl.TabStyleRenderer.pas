/// <summary>
///   The single source of truth (SSOT) for tab shapes. The style enumeration and background rendering are defined
///   only here.
/// </summary>
/// <remarks>
///   <para>This unit draws only the background shape. Elements that differ per control, such as text, icons, the
///   close button and the pinned mark, are drawn by each control, so that what can be shared is not mixed with what
///   cannot.</para>
/// </remarks>
unit Vcl.TabStyleRenderer;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.Types,
  Winapi.D2D1,
  Vcl.Direct2D,
  Vcl.Style,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Tab shape.</summary>
  TTabStyle = (
    tsFlat,            /// Rectangle + accent bar at the bottom
    tsUnderline,       /// Only an underline below the text
    tsRounded,         /// Rounded top corners (Chrome style)
    tsCard,            /// Rounded rectangle card
    tsPill,            /// Capsule (pill)
    tsButton,          /// Button style (light background on the active tab, for output panels)
    tsNone,            /// Tab bar hidden (content only)
    tsTrapezoid,       /// Trapezoid (straight diagonal bevel) — an angular shape without curves
    tsLine,            /// Top line + outline of the active tab only (inactive tabs are text only)
    tsCompact,         /// Small and simple text tabs (like Code/Design at the bottom of a form editor)
    tsDock             /// For docked tool windows only — square tabs + the active tab joins the content
  );

  /// <summary>Where the tab bar sits. Decides whether the shape is flipped vertically.</summary>
  TTabBarPosition = (
    tbpTop,
    tbpBottom
  );

  /// <summary>Which edge of the control holds the tab row. Shared by <c>TPageControl</c> and <c>TTabControl</c>.</summary>
  /// <remarks>
  ///   Warning: do not change the order — left and right were appended at the end, so that settings stored as
  ///   ordinals are not read as another edge.
  ///   <para>Left and right are the top tab row rotated onto the side — left is −90 degrees (text reads bottom to
  ///   top), right is +90 degrees (text reads top to bottom). The open side of a tab always faces the content.</para>
  ///   <para>This is a different axis from the vertical flip of the shape (<see cref="TTabBarPosition"/>) — a
  ///   vertical strip is the top shape rotated, so it is passed to the renderer as <c>tbpTop</c>.</para>
  /// </remarks>
  TTabPosition = (
    /// <summary>Top (default).</summary>
    tpTop,
    /// <summary>Bottom.</summary>
    tpBottom,
    /// <summary>Left (a vertical strip with the tab row rotated −90 degrees).</summary>
    tpLeft,
    /// <summary>Right (a vertical strip with the tab row rotated +90 degrees).</summary>
    tpRight
  );

  /// <summary>When the tab close (x) button is shown. Shared by <c>TPageControl</c> and <c>TTabSet</c>.</summary>
  TTabCloseStyle = (
    tcsNone,           /// No close button
    tcsAll,            /// Always (shown on all tabs)
    tcsActive,         /// Shown only on the active tab
    tcsActiveOrHover,  /// Shown on the active tab or the mouse-hovered tab
    /// <summary>Shown only on the tab under the mouse (even the active tab hides it before hover).</summary>
    /// <remarks>
    ///   Warning: <c>put it at the very end</c>: inserting it in the middle shifts existing ordinals, and integer values
    ///   in saved settings and the form file are <c>silently read as another style</c>.
    /// </remarks>
    tcsHover
  );

  /// <summary>When the scroll buttons (‹ ›) of a tab row are shown. Shared by <c>TPageControl</c> and
  ///   <c>TTabControl</c>.</summary>
  TTabScrollButtonMode = (
    /// <summary>Always takes its place; the direction that cannot scroll is dimmed (existing behavior).</summary>
    tsbAlways,
    /// <summary>Draws only the buttons for directions that can scroll (others are not drawn).</summary>
    tsbAuto,
    /// <summary>Draws no scroll buttons at all.</summary>
    tsbNever
  );

  /// <summary>Asks before a tab closes. Set <c>AAllow</c> to <c>False</c> to keep it. Shared by <c>TPageControl</c> and
  ///   <c>TTabControl</c>.</summary>
  TBeforeTabCloseEvent = procedure(ASender: TObject; ATabIndex: Integer; var AAllow: Boolean) of object;

  /// <summary>Just before the user moves to another tab. Set <c>AAllowChange</c> to <c>False</c> to stay.</summary>
  TTabChangingEvent = procedure(ASender: TObject; var AAllowChange: Boolean) of object;

  /// <summary>
  ///   Metrics needed to draw the shape. Passed as a record because property names differ between controls.
  /// </summary>
  /// <remarks>
  ///   Warning: all length fields are logical values at 96 DPI, and the renderer scales them up by
  ///   <see cref="Scale"/>. Leaving scaling to each call site made the same tab shape draw at different sizes in
  ///   different controls.
  ///   Warning: create the record with <see cref="TTabStyleRenderer.DefaultParams"/> — if you just declare a local
  ///   record, <c>Scale</c> holds a garbage value.
  /// </remarks>
  TTabShapeParams = record
    /// <summary>Radius of the rounded corners (Chrome-style tab, 96 DPI).</summary>
    CornerRadius: Integer;
    /// <summary>Left and right inset of the tab body — the gap between adjacent tab bodies (96 DPI).</summary>
    Inset: Integer;
    /// <summary>Width of the shoulder curve (Chrome style) / width of the bevel (trapezoid) (96 DPI).</summary>
    ShoulderWidth: Integer;
    /// <summary>Position of the tab bar.</summary>
    Position: TTabBarPosition;
    /// <summary>Factor that scales 96 DPI values to screen px (current PPI/96 × app zoom). The control's
/// <c>Sc(1.0)</c>.</summary>
    Scale: Single;
    /// <summary>A 96 DPI logical value scaled by <see cref="Scale"/> to screen px.</summary>
    function Px(AValue: Integer): Integer; inline;
  end;

  /// <summary>Tab background renderer. No instances are created.</summary>
  TTabStyleRenderer = class
  public
    /// <summary>
    ///   Draws the tab background for the given style and state. The caller draws the text and icon.
    /// </summary>
    /// <param name="AD2D">Canvas.</param>
    /// <param name="ARect">Area occupied by one tab.</param>
    /// <param name="AStyle">Tab shape.</param>
    /// <param name="AActive">True for the active (selected) tab.</param>
    /// <param name="AHover">True for the tab under the mouse.</param>
    /// <param name="AParams">Shape metrics.</param>
    /// <param name="AOverlay">Style the caller resolved beforehand with <c>ResolvedPartStyle('tab', state)</c>.
    ///   If the style sheet does not specify the <c>::tab</c> part, this record is unset, and then the
    ///   <c>Theme(...)</c> literal of each branch below is used as is and renders the same as without an overlay
    ///   (overlay idiom — see ResolveStyleColor).</param>
    class procedure PaintBackground(AD2D: TD2DCanvas; const ARect: TRect;
      AStyle: TTabStyle; AActive, AHover: Boolean;
      const AParams: TTabShapeParams; const AOverlay: TResolvedStyle); static;

    /// <summary>
    ///   Makes the default shape metrics. The fitting values differ per style, so they are decided here only once.
    /// </summary>
    /// <param name="AStyle">Tab shape.</param>
    /// <param name="APosition">Position of the tab bar.</param>
    /// <param name="AScale">Factor from 96 DPI to screen px. In a control, pass <c>Sc(1.0)</c>.</param>
    /// <returns>The default metrics (lengths are 96 DPI logical values).</returns>
    class function DefaultParams(AStyle: TTabStyle;
      APosition: TTabBarPosition = tbpTop; AScale: Single = 1.0): TTabShapeParams; static;

    /// <summary>
    ///   Draws the accent mark of the active tab (the bar of flat/dock, the underline of the underline style).
    /// </summary>
    /// <remarks>
    ///   Warning: styles that show the active state with the background alone (<c>tsRounded</c>, <c>tsCard</c>,
    ///   <c>tsPill</c>, <c>tsButton</c>) draw nothing — the caller does not need to branch on the style.
    ///
    ///   The bar is always attached to the edge that touches the content. If the tab bar is at the bottom
    ///   (<c>tbpBottom</c>), the top edge is the content side, so it flips to the top.
    /// </remarks>
    /// <param name="AD2D">Canvas.</param>
    /// <param name="ARect">Area occupied by one tab (the full height of the tab bar).</param>
    /// <param name="AStyle">Tab shape.</param>
    /// <param name="AParams">Shape metrics (including the position).</param>
    /// <param name="AColor">Accent color.</param>
    /// <param name="APadding">Margin to cut from the left and right in the underline style (screen px — already
    ///   scaled by the caller).</param>
    class procedure PaintAccent(AD2D: TD2DCanvas; const ARect: TRect;
      AStyle: TTabStyle; const AParams: TTabShapeParams; AColor: TColor;
      APadding: Integer = 0); static;

    /// <summary>Tab bar height that fits the style (96 DPI logical value).</summary>
    /// <param name="AStyle">Tab shape.</param>
    /// <returns>Recommended height.</returns>
    class function DefaultBarHeight(AStyle: TTabStyle): Integer; static;

    /// <summary>
    ///   The transform that places tab row coordinates onto the surface. Identity for top and bottom.
    /// </summary>
    /// <remarks>
    ///   Tab row coordinates are the coordinate system of the top tab row — x(u) is the direction the tabs line up,
    ///   y(v) goes from outside (0) toward the content. A vertical strip does layout, hit testing and drawing all
    ///   in these coordinates, and only drawing is rotated onto the surface with this transform.
    ///   <para>Warning: left is a transpose (x=v, y=u) — with a pure −90 degree rotation u would grow upward and the
    ///   first tab would stand at the bottom. Each tab, which comes out mirrored, is flipped back in place with
    ///   <see cref="UnmirrorMatrix"/>, giving a −90 degree rotation. Right is a +90 degree rotation
    ///   (x=AAcross−v, y=u), so there is nothing to flip.</para>
    ///   <para>Since rotation is in 90 degree steps, integer coordinates map to integers and half pixels to half
    ///   pixels — the renderer's half-pixel correction keeps working.</para>
    /// </remarks>
    /// <param name="APosition">Position of the tab row.</param>
    /// <param name="AAcross">Horizontal width of the surface (px) — the right strip grows inward from the right
    ///   edge.</param>
    class function BarMatrix(APosition: TTabPosition; AAcross: Integer): TD2D1Matrix3x2F; static;
    /// <summary>Transform that flips the tab row x range <paramref name="ALeft"/> to <paramref name="ARight"/> in place
/// (for the left strip).</summary>
    class function UnmirrorMatrix(ALeft, ARight: Integer): TD2D1Matrix3x2F; static;
    /// <summary>Converts a client pixel to tab row coordinates. Pixel column x of the right strip is cell
/// v = AWidth−1−x.</summary>
    class function ClientToBar(APosition: TTabPosition; AWidth: Integer; const APoint: TPoint): TPoint; static;
    /// <summary>Converts a point in tab row coordinates (continuous) to client coordinates — for popup anchor
/// points.</summary>
    class function BarToClient(APosition: TTabPosition; AWidth: Integer; const APoint: TPoint): TPoint; static;
    /// <summary>Rectangle in tab line coordinates to a client rectangle.</summary>
    class function BarRectToClient(APosition: TTabPosition; AWidth: Integer; const ARect: TRect): TRect; static;
  end;

implementation

{$REGION 'TTabShapeParams'}

function TTabShapeParams.Px(AValue: Integer): Integer;
begin
  Result := Round(AValue * Scale);
end;

{$ENDREGION}

{$REGION 'TTabStyleRenderer'}

class function TTabStyleRenderer.DefaultParams(AStyle: TTabStyle;
  APosition: TTabBarPosition; AScale: Single): TTabShapeParams;
begin
  Result.Position := APosition;
  Result.Scale := AScale;

  case AStyle of
    tsCompact:
      begin
        { 공간 절약형 — 작은 반경. 인셋은 0(아래 기본 분기의 「탭이 겹쳐 보이게」 참조). }
        Result.CornerRadius := 4;
        Result.Inset := 0;
        Result.ShoulderWidth := 4;
      end;

    tsTrapezoid:
      begin
        Result.CornerRadius := 0;
        Result.Inset := 2;
        Result.ShoulderWidth := 10;   // 베벨 폭
      end;

    tsDock:
      begin
        { 도크 툴창 — 각진 사각 탭이고 탭끼리 붙어 있다(IDE 도크 관행).
          주의: tsDock 렌더는 FillRect 라 반경을 무시하지만, 값도 "각진 탭"에 맞춰 둔다 —
            else 의 둥근 값을 받으면 파생 컨트롤이 참조할 때 오해를 부른다. }
        Result.CornerRadius := 0;
        Result.Inset := 0;
        Result.ShoulderWidth := 0;
      end;
  else
    begin
      { 주의: 인셋 0 — 본체가 칸 끝까지 닿고 어깨 곡선이 이웃 위로 얹혀 탭이 <b>겹쳐</b> 보인다(크롬 인터록).
        인셋을 두면 탭 사이에 바탕이 드러나 낱장으로 떨어져 보인다.
        주의: 겹치므로 호출측은 활성 탭(과 마우스 올린 탭)을 나중에 그려야 한다. }
      Result.CornerRadius := 7;
      Result.Inset := 0;
      Result.ShoulderWidth := 9;
    end;
  end;
end;

class procedure TTabStyleRenderer.PaintAccent(AD2D: TD2DCanvas; const ARect: TRect;
  AStyle: TTabStyle; const AParams: TTabShapeParams; AColor: TColor;
  APadding: Integer);
begin
  if AD2D = nil then
  begin
    Exit;
  end;

  var LFlip := AParams.Position = tbpBottom;

  case AStyle of
    tsFlat, tsDock:
      begin
        { 탭 폭 전체를 가로지르는 2px 바. }
        if LFlip then
        begin
          AD2D.FillRect(Rect(ARect.Left, ARect.Top, ARect.Right, ARect.Top + AParams.Px(2)), AColor);
        end
        else
        begin
          AD2D.FillRect(Rect(ARect.Left, ARect.Bottom - AParams.Px(2), ARect.Right, ARect.Bottom), AColor);
        end;
      end;

    tsUnderline:
      begin
        { 텍스트 폭에 맞춰 좌우를 여백만큼 줄인 밑줄. 변에서 1px 띄워 떠 있는 느낌을 준다. }
        var LL := ARect.Left + APadding;
        var LR := ARect.Right - APadding;
        if LR <= LL then
        begin
          LL := ARect.Left;
          LR := ARect.Right;
        end;

        if LFlip then
        begin
          AD2D.FillRect(Rect(LL, ARect.Top + AParams.Px(1), LR, ARect.Top + AParams.Px(3)), AColor);
        end
        else
        begin
          AD2D.FillRect(Rect(LL, ARect.Bottom - AParams.Px(3), LR, ARect.Bottom - AParams.Px(1)), AColor);
        end;
      end;
  end;

  { tsRounded/tsLine/tsCompact/tsTrapezoid/tsCard/tsPill/tsButton — 배경 모양 자체가 활성
    표시라 액센트 바가 없다(있으면 이중 강조가 된다). }
end;

class function TTabStyleRenderer.BarMatrix(APosition: TTabPosition; AAcross: Integer): TD2D1Matrix3x2F;
begin
  { D2D 행벡터: x' = u·_11 + v·_21 + _31, y' = u·_12 + v·_22 + _32 }
  Result := TD2D1Matrix3x2F.Identity;
  case APosition of
    tpLeft:
      begin
        Result._11 := 0;
        Result._12 := 1;
        Result._21 := 1;
        Result._22 := 0;
      end;

    tpRight:
      begin
        Result._11 := 0;
        Result._12 := 1;
        Result._21 := -1;
        Result._22 := 0;
        Result._31 := AAcross;
      end;
  end;
end;

class function TTabStyleRenderer.UnmirrorMatrix(ALeft, ARight: Integer): TD2D1Matrix3x2F;
begin
  { u → (ALeft+ARight)−u. 구간은 제자리에 남고 그 안만 뒤집힌다. }
  Result := TD2D1Matrix3x2F.Identity;
  Result._11 := -1;
  Result._31 := ALeft + ARight;
end;

class function TTabStyleRenderer.ClientToBar(APosition: TTabPosition; AWidth: Integer;
  const APoint: TPoint): TPoint;
begin
  case APosition of
    tpLeft:
      begin
        Result := TPoint.Create(APoint.Y, APoint.X);
      end;

    tpRight:
      begin
        Result := TPoint.Create(APoint.Y, AWidth - 1 - APoint.X);
      end;
  else
    begin
      Result := APoint;
    end;
  end;
end;

class function TTabStyleRenderer.BarToClient(APosition: TTabPosition; AWidth: Integer;
  const APoint: TPoint): TPoint;
begin
  case APosition of
    tpLeft:
      begin
        Result := TPoint.Create(APoint.Y, APoint.X);
      end;

    tpRight:
      begin
        Result := TPoint.Create(AWidth - APoint.Y, APoint.X);
      end;
  else
    begin
      Result := APoint;
    end;
  end;
end;

class function TTabStyleRenderer.BarRectToClient(APosition: TTabPosition; AWidth: Integer;
  const ARect: TRect): TRect;
begin
  case APosition of
    tpLeft:
      begin
        Result := Rect(ARect.Top, ARect.Left, ARect.Bottom, ARect.Right);
      end;

    tpRight:
      begin
        Result := Rect(AWidth - ARect.Bottom, ARect.Left, AWidth - ARect.Top, ARect.Right);
      end;
  else
    begin
      Result := ARect;
    end;
  end;
end;

class function TTabStyleRenderer.DefaultBarHeight(AStyle: TTabStyle): Integer;
begin
  case AStyle of
    tsNone:
      begin
        Result := 0;
      end;

    tsCompact, tsDock:
      begin
        Result := 24;   // 공간 절약형
      end;

    tsPill, tsCard:
      begin
        Result := 34;
      end;
  else
    begin
      Result := 30;
    end;
  end;
end;

class procedure TTabStyleRenderer.PaintBackground(AD2D: TD2DCanvas; const ARect: TRect;
  AStyle: TTabStyle; AActive, AHover: Boolean; const AParams: TTabShapeParams;
  const AOverlay: TResolvedStyle);
begin
  case AStyle of
    tsFlat:
      begin
        if AActive then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.active'), LBg);
          AD2D.FillRect(ARect, LBg);
        end
        else
        if AHover then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.active'), LBg);
          AD2D.FillRect(ARect, LBg, 0.3);
        end;
      end;

    tsUnderline:
      begin
        { 배경 없음 — 밑줄만(호출자가 그린다) }
      end;

    tsRounded, tsLine, tsCompact:
      begin
        { 크롬 브라우저 스타일: 둥근 상단 모서리 + 하단 양옆이 바깥으로 벌어지는 오목 어깨곡선.
          본체 인셋(Inset)과 어깨 곡선 폭(ShoulderWidth)을 분리한다 — 인셋은 인접 탭 본체 간
          간격을, 어깨 폭은 아래쪽 모서리 둥글기를 결정한다. 어깨가 인셋보다 넓으면 슬롯 밖으로
          나가 인접 탭과 겹치므로(자연스러운 크롬 인터록) 호출자가 활성 탭을 마지막에 그린다.
          주의: 세 스타일은 탭 '형태'가 같다. 차이는 비활성 탭 채우기다 — tsRounded/tsCompact 는
          배경색으로 채워 블록으로 보이고, tsLine 은 채우지 않아 텍스트만 남긴다. }
        var LFlip := AParams.Position = tbpBottom;

        var LR: TRect;
        if LFlip then
        begin
          LR := Rect(ARect.Left + AParams.Px(AParams.Inset), ARect.Top,
            ARect.Right - AParams.Px(AParams.Inset), ARect.Bottom - AParams.Px(3));
        end
        else
        begin
          LR := Rect(ARect.Left + AParams.Px(AParams.Inset), ARect.Top + AParams.Px(3),
            ARect.Right - AParams.Px(AParams.Inset), ARect.Bottom);
        end;

        if AActive then
        begin
          { 선택된 탭: 밝은 색(tab.inactive)으로 채워 도드라지게 한다(기본색↔선택색 스왑). }
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.inactive'), LBg);
          AD2D.FillTabShape(LR, AParams.Px(AParams.CornerRadius), AParams.Px(AParams.ShoulderWidth), LBg, 1.0, LFlip);

          { 콘텐츠와 맞닿는 변만 열어 삼면만 그리는 외곽선 → 탭이 콘텐츠로 이어진다. }
          var LBorder: TColor;
          ResolveStyleColor(AOverlay.BorderColor, Theme('border'), LBorder);

          { 주의: <b>반 픽셀 옮겨 그린다</b>. 길은 정수 좌표라 1px
            선이 두 픽셀에 걸쳐 번지고, 어깨 끝이 탭 줄 가로선(픽셀 가운데에 긋는다 — 위 배치는 Bottom-1,
            아래 배치는 Top)과 반 픽셀 엇갈려 이음매에서 턱이 진다. 가로는 +0.5, 세로는 가로선이 있는
            쪽으로 0.5 — 그러면 세로변·윗변이 한 픽셀에 또렷이 서고 어깨 끝이 가로선에 그대로 닿는다. }
          var LDY: Single := -0.5;
          if LFlip then
          begin
            LDY := 0.5;
          end;

          AD2D.TranslateBy(0.5, LDY);
          try
            AD2D.DrawTabShapeOutline(LR, AParams.Px(AParams.CornerRadius), AParams.Px(AParams.ShoulderWidth),
              LBorder, 1.0, 1.0, False, LFlip);
          finally
            AD2D.PopTransform;
          end;
        end
        else
        if AHover then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.hover'), LBg);
          AD2D.FillTabShape(LR, AParams.Px(AParams.CornerRadius), AParams.Px(AParams.ShoulderWidth), LBg, 1.0, LFlip);
        end
        else
        if AStyle in [tsRounded, tsCompact] then
        begin
          { 기본(비활성) 탭: 콘텐츠 배경색으로 채워 뒤로 물러나게 한다. }
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('bg'), LBg);
          AD2D.FillTabShape(LR, AParams.Px(AParams.CornerRadius), AParams.Px(AParams.ShoulderWidth), LBg, 1.0, LFlip);
        end;
      end;

    tsTrapezoid:
      begin
        { 사다리꼴: 곡선 없이 직선 대각선 베벨로 좁아지는 모양. 콘텐츠와 맞닿는 변이 넓고,
          반대편(바깥쪽) 변은 사각형이다. ShoulderWidth 를 베벨 폭으로 재사용한다. }
        var LOpenTop := AParams.Position = tbpBottom;

        var LR: TRect;
        if LOpenTop then
        begin
          LR := Rect(ARect.Left + AParams.Px(2), ARect.Top, ARect.Right - AParams.Px(2), ARect.Bottom - AParams.Px(2));
        end
        else
        begin
          LR := Rect(ARect.Left + AParams.Px(2), ARect.Top + AParams.Px(2), ARect.Right - AParams.Px(2), ARect.Bottom);
        end;

        if AActive then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.inactive'), LBg);
          AD2D.FillTrapezoidTab(LR, AParams.Px(AParams.ShoulderWidth), LOpenTop, LBg);

          var LBorder: TColor;
          ResolveStyleColor(AOverlay.BorderColor, Theme('border'), LBorder);
          AD2D.DrawTrapezoidTabOutline(LR, AParams.Px(AParams.ShoulderWidth), LOpenTop,
            LBorder, 1.0, 1.0, False);
        end
        else
        if AHover then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.hover'), LBg);
          AD2D.FillTrapezoidTab(LR, AParams.Px(AParams.ShoulderWidth), LOpenTop, LBg);
        end
        else
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('bg'), LBg);
          AD2D.FillTrapezoidTab(LR, AParams.Px(AParams.ShoulderWidth), LOpenTop, LBg);
        end;
      end;

    tsCard:
      begin
        var LR := Rect(ARect.Left + AParams.Px(2), ARect.Top + AParams.Px(4), ARect.Right - AParams.Px(2), ARect.Bottom - AParams.Px(4));

        if AActive then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.active'), LBg);
          AD2D.FillRoundRect(LR, AParams.Px(4), LBg);

          var LBorder: TColor;
          ResolveStyleColor(AOverlay.BorderColor, Theme('border'), LBorder);
          AD2D.DrawRoundRectOutline(LR, AParams.Px(4), LBorder, 0.5);
        end
        else
        if AHover then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.active'), LBg);
          AD2D.FillRoundRect(LR, AParams.Px(4), LBg, 0.2);
        end;
      end;

    tsPill:
      begin
        var LR := Rect(ARect.Left + AParams.Px(4), ARect.Top + AParams.Px(5), ARect.Right - AParams.Px(4), ARect.Bottom - AParams.Px(5));

        if AActive then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('accent'), LBg);
          { 비치게 칠하지 않는다. 옅어지면 위의 흰 글자가 읽히지 않는다. }
          AD2D.FillRoundRect(LR, (LR.Bottom - LR.Top) div 2, LBg);
        end
        else
        if AHover then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.active'), LBg);
          AD2D.FillRoundRect(LR, (LR.Bottom - LR.Top) div 2, LBg, 0.3);
        end;
      end;

    tsButton:
      begin
        var LR := Rect(ARect.Left + AParams.Px(1), ARect.Top + AParams.Px(3), ARect.Right - AParams.Px(1), ARect.Bottom - AParams.Px(2));

        if AActive then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('control.bg'), LBg);
          AD2D.FillRoundRect(LR, AParams.Px(3), LBg);
        end
        else
        if AHover then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.hover'), LBg);
          AD2D.FillRoundRect(LR, AParams.Px(3), LBg);
        end;
      end;

    tsDock:
      begin
        { 도크 툴창 전용 — 각진 사각 탭. 활성 탭은 콘텐츠 배경색으로 채워 아래 콘텐츠와 이어지는
          느낌을 주고, 비활성은 옅게 채워 뒤로 물러난다. 탭 사이는 얇은 세로 구분선으로 나눈다
          (작고 밀집한 IDE 도크 탭). 액센트 바는 호출자가 그린다. }
        if AActive then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('control.bg'), LBg);
          AD2D.FillRect(ARect, LBg);
        end
        else
        if AHover then
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.hover'), LBg);
          AD2D.FillRect(ARect, LBg);
        end
        else
        begin
          var LBg: TColor;
          ResolveStyleColor(AOverlay.Bg, Theme('tab.active'), LBg);
          AD2D.FillRect(ARect, LBg, 0.35);
        end;

        if not AActive then
        begin
          var LBorder: TColor;
          ResolveStyleColor(AOverlay.BorderColor, Theme('border'), LBorder);
          AD2D.DrawLine(ARect.Right - 1, ARect.Top + AParams.Px(4),
            ARect.Right - 1, ARect.Bottom - AParams.Px(4), LBorder, 0.5, 1.0);
        end;
      end;
  end;
end;

{$ENDREGION}

end.
