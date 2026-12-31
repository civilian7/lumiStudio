/// <summary>
///   Common base of containers. Defines TCustomContainer (border/radius/DPI), TContainerSection (section
///   background) and DrawSectionHeader (icon + title + arrow).
///   TPanel/TContentPanel/TAccordion and others inherit from this base.
/// </summary>
unit Vcl.Container;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.Svg,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

{ Re-exposes the edge enumeration members: so that consumers using only Vcl.Container can use [beTop] as is.
  Warning: the const block goes before the type section: putting it in the middle of the type section breaks forward
  declarations. }
const
  beTop    = Vcl.Controls.beTop;
  beBottom = Vcl.Controls.beBottom;
  beLeft   = Vcl.Controls.beLeft;
  beRight  = Vcl.Controls.beRight;

type
  /// <summary>
  ///   Container border edge
  /// </summary>
  { Warning: the edge type is in Vcl.Controls (TBorderedControl), because controls that are not containers (toolbar
    and so on) also need "only the chosen ones of top, bottom, left, right".
    So that consumers using only Vcl.Container can also write set literals like [beTop], the type and enumeration
    members are re-exposed here. }
  TBorderEdge = Vcl.WinControls.TBorderEdge;
  TBorderEdges = Vcl.WinControls.TBorderEdges;

  /// <summary>
  ///   Common base class of all platform container controls.
  ///   Standardizes rounded corners, optional border and DPI scaling.
  /// </summary>
  TCustomContainer = class(TBorderedControl, IAccessibleControl)
  private
    procedure ReadBorderColor(Reader: TReader);
    procedure ReadCornerRadius(Reader: TReader);
    procedure ReadShowBorder(Reader: TReader);
  protected
    /// <summary>
    ///   Read-only backward compatibility that moves the old published ShowBorder/BorderColor/CornerRadius into the
    ///   base Border: prevents EReadError when loading legacy .dfm files.
    /// </summary>
    procedure DefineProperties(Filer: TFiler); override;
    /// <summary>
    ///   Renders the container background + border with D2D.
    ///   Subclasses can override it to add decorations.
    ///   The whole border is drawn with the base Border (visibility/shape/color/corners + style sheet and theme
    ///   cascade) and individual edges with BorderEdges, and all numbers are scaled by CurrentPPI.
    /// </summary>
    /// <param name="AD2D">D2D canvas used for rendering</param>
    procedure DrawContainerFrame(AD2D: TD2DCanvas); virtual;
    /// <summary>Color painted when the style says nothing about the background. A system color is replaced by the theme
/// color of the same meaning.</summary>
    function  PaintedBgColor: TColor; override;
    /// <summary>True if the app set <c>Color</c>: it comes before the app's CSS. False by default (<c>Color</c> is the
/// background when there is no CSS).</summary>
    function  ColorIsOwn: Boolean; virtual;
    /// <summary>
    ///   A container does not clip its corners with a window region.
    /// </summary>
    /// <remarks>
    ///   Warning: <see cref="DrawContainerFrame"/> first lays the parent color with <c>Clear(ParentBgColor)</c> and
    ///   paints the rounded background on top, so there is nothing to cut off. Cutting again with a region shaves the
    ///   corner pixels that D2D made smooth with a 1-bit mask, giving steps (straight borders are crisp at 1px but
    ///   only the corners get rough).
    /// </remarks>
    function  UseRoundRegion: Boolean; override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    // IAccessibleControl: common default implementation for containers (urGroup). Subclasses with a caption property
    // override UIAName to expose the actual caption source (for example TPanel.Caption).
    function  UIARole: TUIARole; virtual;
    function  UIAName: string; virtual;
    function  UIAValue: string; virtual;
    function  UIAPatterns: TUIAPatterns; virtual;
    function  UIAEnabled: Boolean; virtual;
    procedure UIAInvoke; virtual;
    function  UIAToggleState: TUIAToggle; virtual;
    procedure UIAToggle; virtual;
    function  UIAReadOnly: Boolean; virtual;
    procedure UIASetValue(const AValue: string); virtual;
    function  UIAElements: TUIAElements; virtual;
    procedure UIAElementInvoke(const AId: Integer); virtual;
    procedure UIAElementSelect(const AId: Integer); virtual;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean); virtual;
    function  UIASelected: Boolean; virtual;
    procedure UIASelectSelf; virtual;
    procedure UIAElementToggle(const AId: Integer); virtual;
    function  UIARange: TUIARange; virtual;
    procedure UIARangeSetValue(const AValue: Double); virtual;
    function  UIAExpanded: Boolean; virtual;
    procedure UIAExpandSelf(const AExpand: Boolean); virtual;
  public
    constructor Create(AOwner: TComponent); override;

  published
    { BorderEdges is provided as published by TBorderedControl: it is not declared again here. }

    /// <summary>
    ///   Four-sided padding applied when placing child controls.
    ///   Warning: it exposes what the VCL already has: <c>TWinControl.AdjustClientRect</c> subtracts Padding, and all
    ///   the overrides of platform containers call <c>inherited</c>.
    ///   It accumulates with the border inset (<see cref="TBorderedControl.Border"/>), and the VCL scales it
    ///   automatically on DPI change.
    /// </summary>
    property Padding;
  end;

  /// <summary>
  ///   Common base of sections inside a container (header/body/footer and so on).
  ///   Standardizes background color resolution + csAcceptsControls.
  /// </summary>
  TContainerSection = class(TCustomControl, IAccessibleControl)
  private
    FBgColor: TColor;

    procedure SetBgColor(AValue: TColor);
  protected
    /// <summary>
    ///   Fallback background color used when BgColor is clNone. Theme('bg') by default.
    ///   Subclasses can override it to change to the parent color and so on.
    /// </summary>
    function  FallbackBg: TColor; virtual;
    { The color painted is the color children ask for: style sheet > BgColor > Color set by the app > FallbackBg }
    function  PaintedBgColor: TColor; override;
    function  ColorForChildren: System.UITypes.TColor; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    // IAccessibleControl: common default implementation for sections (urGroup). Subclasses with a caption (for example
    // TAccordionSection) override UIAName/UIAPatterns/UIAExpanded/UIAExpandSelf to expose the actual state.
    function  UIARole: TUIARole; virtual;
    function  UIAName: string; virtual;
    function  UIAValue: string; virtual;
    function  UIAPatterns: TUIAPatterns; virtual;
    function  UIAEnabled: Boolean; virtual;
    procedure UIAInvoke; virtual;
    function  UIAToggleState: TUIAToggle; virtual;
    procedure UIAToggle; virtual;
    function  UIAReadOnly: Boolean; virtual;
    procedure UIASetValue(const AValue: string); virtual;
    function  UIAElements: TUIAElements; virtual;
    procedure UIAElementInvoke(const AId: Integer); virtual;
    procedure UIAElementSelect(const AId: Integer); virtual;
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean); virtual;
    function  UIASelected: Boolean; virtual;
    procedure UIASelectSelf; virtual;
    procedure UIAElementToggle(const AId: Integer); virtual;
    function  UIARange: TUIARange; virtual;
    procedure UIARangeSetValue(const AValue: Double); virtual;
    function  UIAExpanded: Boolean; virtual;
    procedure UIAExpandSelf(const AExpand: Boolean); virtual;
  public
    constructor Create(AOwner: TComponent); override;

  published
    /// <summary>
    ///   Section background color. If clNone, the FallbackBg value is used.
    /// </summary>
    property BgColor: TColor read FBgColor write SetBgColor default clNone;
  end;

/// <summary>
///   Renders icon (left) + title + collapse arrow (right) with D2D.
///   The common Card/Accordion header pattern. All numbers are scaled by ACurrentPPI.
/// </summary>
/// <param name="AD2D">D2D canvas used for rendering</param>
/// <param name="ARect">Header rectangle (the whole header row)</param>
/// <param name="ACaption">Header title text</param>
/// <param name="AIconName">SVG icon name. The icon is omitted if an empty string</param>
/// <param name="ACollapsed">If True the arrow is drawn pointing right (collapsed), if False down (expanded)</param>
/// <param name="ACurrentPPI">Current monitor DPI (96=100%)</param>
procedure DrawSectionHeader(AD2D: TD2DCanvas; const ARect: TRect; const ACaption, AIconName: string; ACollapsed: Boolean; ACurrentPPI: Integer);

/// <summary>Draws the expand/collapse indicator, a chevron in a circle. Collapsed=chevron-right(&gt;),
/// expanded=chevron-down(V).</summary>
/// <param name="AD2D">D2D canvas used for rendering.</param>
/// <param name="ARect">Square area of the indicator (device px, current PPI).</param>
/// <param name="AExpanded">True=expanded (down), False=collapsed (right).</param>
/// <param name="AHover">If True, the circle background is filled.</param>
/// <param name="ACurrentPPI">Current monitor DPI (96=100%).</param>
/// <param name="AColor">Chevron color. If clDefault, the toggle.fg theme color is used.</param>
procedure DrawExpandToggle(AD2D: TD2DCanvas; const ARect: TRect; AExpanded, AHover: Boolean; ACurrentPPI: Integer; AColor: TColor = clDefault);

implementation

{$REGION 'uses'}
uses
  Vcl.Glyphs,   // 펼치기/접기 글리프의 단일 출처
  Vcl.Style;
{$ENDREGION}

{ 96DPI 기준 논리 상수 }
const
  C_ICON_SIZE   = 16;  // 아이콘 크기 (논리 px, 96DPI 기준)
  C_PAD_H       = 12;  // 좌우 패딩 (논리 px, 96DPI 기준)
  C_ICON_GAP    = 6;   // 아이콘과 텍스트 사이 간격 (논리 px, 96DPI 기준)
  C_TOGGLE_SIZE = 20;  // 펼치기/접기 토글 원 지름 (논리 px, 96DPI 기준)

{$REGION 'TCustomContainer'}

constructor TCustomContainer.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csAcceptsControls];
end;

procedure TCustomContainer.DefineProperties(Filer: TFiler);
begin
  inherited DefineProperties(Filer);

  { 구 published ShowBorder/BorderColor/CornerRadius — 레거시 .dfm 판독 전용(저장 안 함) }
  Filer.DefineProperty('ShowBorder', ReadShowBorder, nil, False);
  Filer.DefineProperty('BorderColor', ReadBorderColor, nil, False);
  Filer.DefineProperty('CornerRadius', ReadCornerRadius, nil, False);
end;

procedure TCustomContainer.ReadBorderColor(Reader: TReader);
begin
  { TColor 는 dfm 에 색 이름(ident) 또는 정수 둘 다로 저장될 수 있다 }
  if Reader.NextValue = vaIdent then
  begin
    Border.Color := StringToColor(Reader.ReadIdent);
  end
  else
  begin
    Border.Color := TColor(Reader.ReadInteger);
  end;
end;

procedure TCustomContainer.ReadCornerRadius(Reader: TReader);
begin
  var LRadius := Reader.ReadInteger;
  Border.CornerRadius := LRadius;
  if LRadius > 0 then
  begin
    Border.Shape := bscRounded;
  end;
end;

procedure TCustomContainer.ReadShowBorder(Reader: TReader);
begin
  Border.Visible := Reader.ReadBoolean;
end;

procedure TCustomContainer.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { 서브클래스가 자체 px 필드를 MulDiv(F,M,D)로 재계산한 뒤 inherited 호출.
    여기서는 화면 갱신만 요청. }
  Invalidate;
  inherited;
end;

procedure TCustomContainer.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  DrawContainerFrame(D2D);
end;

function TCustomContainer.UseRoundRegion: Boolean;
begin
  Result := False;
end;

function TCustomContainer.ColorIsOwn: Boolean;
begin
  Result := False;
end;

function TCustomContainer.PaintedBgColor: TColor;
begin
  { 정하지 않은 Color 는 clBtnFace 다 — 그대로 칠하면 어두운 테마에서도 밝은 회색이다 }
  Result := ThemedColor(PlainColor);
end;

procedure TCustomContainer.DrawContainerFrame(AD2D: TD2DCanvas);
begin
  { 스타일 시트 해석 — Vcl.Panel.Paint와 동일한 패턴 }
  var LStyle := ResolvedStyle(ssNormal);
  if not LStyle.BgOverChosen and ColorIsOwn then
  begin
    LStyle.Bg := PlainColor;
  end;

  { 배경 — transparent 스타일이면 채우지 않음(미설정이면 Color 폴백 = 회귀 0) }
  var LBg: TColor;
  if ResolveStyleColor(LStyle.Bg, ThemedColor(PlainColor), LBg) then
  begin
    { 라운드 테두리면 배경도 라운드로 채운다. 사각으로 채우면 반지름 바깥의
      모서리 삼각형까지 배경색이 덮어, 부모색이 다를 때 모서리가 각져 보이고
      둥근 테두리가 지워진 것처럼 된다.
      StyleFillBox 와 동일하게 부모색으로 먼저 지운 뒤 라운드 사각을 채운다. }
    var LRadius := 0;
    if Assigned(Border) and Border.Visible and (Border.Shape = bscRounded) then
    begin
      LRadius := MulDiv(Border.CornerRadius, CurrentPPI, 96);
    end;

    if LRadius > 0 then
    begin
      AD2D.Clear(ParentBgColor);
      AD2D.FillRoundRect(ClientRect, LRadius, LBg);
    end
    else
    begin
      AD2D.Clear(LBg);
    end;
  end;

  { 전체 테두리 — base Border(표시/모양/색/모서리) + 스타일시트·테마 캐스케이드 }
  DrawBorder(ssNormal);

  { 개별 가장자리 선 — 기하는 TBorderedControl.DrawBorderEdgeLines 가 담당하고,
    여기서는 컨테이너의 스타일시트 캐스케이드로 해석한 색·두께만 넘긴다. }
  if BorderEdges <> [] then
  begin
    var LFallback := Border.Color;
    if LFallback = clNone then
    begin
      LFallback := Theme('border');
    end;

    var LBorderCol: TColor;
    if ResolveStyleColor(LStyle.BorderColor, LFallback, LBorderCol) then
    begin
      DrawBorderEdgeLines(LBorderCol,
        PickFloat(LStyle.BorderWidth, MulDiv(Border.Width, CurrentPPI, 96)));
    end;
  end;
end;

function TCustomContainer.UIARole: TUIARole;
begin
  Result := urGroup;
end;

function TCustomContainer.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomContainer.UIAValue: string;
begin
  Result := '';
end;

function TCustomContainer.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TCustomContainer.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomContainer.UIAInvoke;
begin
  // 그룹 컨테이너는 Invoke 패턴 미지원 — 무동작.
end;

function TCustomContainer.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomContainer.UIAToggle;
begin
  // 그룹 컨테이너는 Toggle 패턴 미지원 — 무동작.
end;

function TCustomContainer.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCustomContainer.UIASetValue(const AValue: string);
begin
  // 그룹 컨테이너는 Value 패턴 미지원 — 무동작.
end;

function TCustomContainer.UIAElements: TUIAElements;
begin
  // 자식은 TWinControl-parented VCL host 로 자동 노출되므로 내부 요소 목록은 비운다.
  Result := nil;
end;

procedure TCustomContainer.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TCustomContainer.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TCustomContainer.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TCustomContainer.UIASelected: Boolean;
begin
  // 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TCustomContainer.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCustomContainer.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TCustomContainer.UIARange: TUIARange;
begin
  // RangeValue 패턴 미지원 — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TCustomContainer.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCustomContainer.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TCustomContainer.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TContainerSection'}

constructor TContainerSection.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csAcceptsControls];
  FBgColor := clNone;
end;

function TContainerSection.FallbackBg: TColor;
begin
  Result := Theme('bg');
end;

function TContainerSection.PaintedBgColor: TColor;
begin
  var LBg := FBgColor;
  if (LBg = clNone) and not ChosenColor(LBg) then
  begin
    LBg := FallbackBg;
  end;

  { transparent 스타일이면 칠하지 않는다 — 부모가 칠한 것이 보인다 }
  if not ResolveStyleColor(ResolvedStyle(ssNormal).Bg, LBg, Result) then
  begin
    Result := ParentBgColor;
  end;
end;

function TContainerSection.ColorForChildren: System.UITypes.TColor;
begin
  Result := PaintedBgColor;
  if Result = clNone then
  begin
    Result := inherited ColorForChildren;
  end;
end;

procedure TContainerSection.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LBg: TColor;
  if ResolveStyleColor(ResolvedStyle(ssNormal).Bg, clBlack, LBg) then
  begin
    D2D.Clear(PaintedBgColor);
  end;
end;

procedure TContainerSection.SetBgColor(AValue: TColor);
begin
  if FBgColor <> AValue then
  begin
    FBgColor := AValue;
    Invalidate;
  end;
end;

function TContainerSection.UIARole: TUIARole;
begin
  Result := urGroup;
end;

function TContainerSection.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TContainerSection.UIAValue: string;
begin
  Result := '';
end;

function TContainerSection.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TContainerSection.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TContainerSection.UIAInvoke;
begin
  // 그룹 섹션은 Invoke 패턴 미지원 — 무동작.
end;

function TContainerSection.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TContainerSection.UIAToggle;
begin
  // 그룹 섹션은 Toggle 패턴 미지원 — 무동작.
end;

function TContainerSection.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TContainerSection.UIASetValue(const AValue: string);
begin
  // 그룹 섹션은 Value 패턴 미지원 — 무동작.
end;

function TContainerSection.UIAElements: TUIAElements;
begin
  // 자식은 TWinControl-parented VCL host 로 자동 노출되므로 내부 요소 목록은 비운다.
  Result := nil;
end;

procedure TContainerSection.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TContainerSection.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TContainerSection.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 기본 구현은 확장/축소 개념 없음(no-op). TAccordionSection 이 override 한다.
end;

function TContainerSection.UIASelected: Boolean;
begin
  // 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TContainerSection.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TContainerSection.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TContainerSection.UIARange: TUIARange;
begin
  // RangeValue 패턴 미지원 — 기본값(전부 0) 반환.
  Result := Default(TUIARange);
end;

procedure TContainerSection.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TContainerSection.UIAExpanded: Boolean;
begin
  // 기본 구현은 ExpandCollapse 패턴 미지원. TAccordionSection 이 override 한다.
  Result := False;
end;

procedure TContainerSection.UIAExpandSelf(const AExpand: Boolean);
begin
  // 기본 구현은 no-op. TAccordionSection 이 override 한다.
end;

{$ENDREGION}

{$REGION 'DrawSectionHeader'}

procedure DrawSectionHeader(AD2D: TD2DCanvas; const ARect: TRect;
  const ACaption, AIconName: string; ACollapsed: Boolean; ACurrentPPI: Integer);
begin
  { 96DPI 논리 상수를 현재 PPI로 스케일 }
  var LIconSize   := MulDiv(C_ICON_SIZE, ACurrentPPI, 96);
  var LPadH       := MulDiv(C_PAD_H, ACurrentPPI, 96);
  var LIconGap    := MulDiv(C_ICON_GAP, ACurrentPPI, 96);
  var LToggleSize := MulDiv(C_TOGGLE_SIZE, ACurrentPPI, 96);

  var LRectH := ARect.Height;
  var LTextX := ARect.Left + LPadH;

  { 아이콘 그리기 (지정된 경우) }
  if AIconName <> '' then
  begin
    var LIcon := SvgIcons.Get(AIconName);
    if LIcon <> nil then
    begin
      var LIconY := ARect.Top + (LRectH - LIconSize) div 2;
      LIcon.Draw(AD2D, LTextX, LIconY, LIconSize, Theme('text'));
      Inc(LTextX, LIconSize + LIconGap);
    end;
  end;

  { 제목 텍스트 (굵게) — 토글 공간(CPadH + 토글 지름)을 우측에서 뺀다 }
  if ACaption <> '' then
  begin
    var LToggleReserve := LPadH + LToggleSize;
    var LTitleRect := Rect(
      LTextX,
      ARect.Top,
      ARect.Right - LToggleReserve,
      ARect.Bottom
    );
    AD2D.DrawTextRect(LTitleRect, ACaption, taLeftJustify, Theme('text'));
  end;

  { 펼침/접힘 토글 — 우측 패딩 안쪽, 원형 chevron 공유 헬퍼(DrawExpandToggle)로 통일 }
  var LToggleRect := Rect(
    ARect.Right - LPadH - LToggleSize,
    ARect.Top + (LRectH - LToggleSize) div 2,
    ARect.Right - LPadH,
    ARect.Top + (LRectH - LToggleSize) div 2 + LToggleSize
  );
  DrawExpandToggle(AD2D, LToggleRect, not ACollapsed, False, ACurrentPPI);
end;

{$ENDREGION}

{$REGION 'DrawExpandToggle'}

procedure DrawExpandToggle(AD2D: TD2DCanvas; const ARect: TRect;
  AExpanded, AHover: Boolean; ACurrentPPI: Integer; AColor: TColor);
begin
  { 주의: 모양은 Vcl.Glyphs 가 단일 출처다 — 여기서 직접 그리지 않는다.
    이 함수를 쓰는 모든 컨트롤이 TGlyphs.DefaultExpandGlyph(전역 정책)를 자동으로 따른다
    (리뷰 19-20: 컴포넌트마다 적용하지 않고 전역 설정으로 한 번에). }
  TGlyphs.DrawExpand(AD2D, ARect, AExpanded, AHover, ACurrentPPI, egkDefault, AColor);
end;

{$ENDREGION}

end.
