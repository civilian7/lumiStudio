/// <summary>
///   Theme-aware panel control. A replacement for TPanel.
/// </summary>
unit Vcl.Panel;

interface

{$REGION 'uses'}
uses
  Vcl.Style,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Color,
  Vcl.Controls,
  Vcl.Container,
  Vcl.Direct2D,
  Vcl.UITypes;
{$ENDREGION}

{ Warning: there is only one edge enum, in Vcl.Controls. Putting <c>a separate enum with the same members</c> here
  would make beTop resolve to different types depending on the uses order of the consuming unit and cause E2010.
  Re-exporting with a type alias + member constants makes it the same type whichever path it comes in by. }
const
  beTop    = Vcl.Controls.beTop;
  beBottom = Vcl.Controls.beBottom;
  beLeft   = Vcl.Controls.beLeft;
  beRight  = Vcl.Controls.beRight;

type
  TPanelBorderEdge = Vcl.Controls.TBorderEdge;
  TPanelBorderEdges = Vcl.Controls.TBorderEdges;

  /// <summary>Event for the app to draw directly on the panel.</summary>
  /// <remarks>
  ///   To hang a lambda in code, wrap it with <c>MapEvent</c> (<c>Vcl.ControlEvents.TD2DPaintProc</c>) and assign it to
  ///   <c>OnPaint</c>.
  /// </remarks>
  TPanelPaintEvent = procedure(ASender: TObject; AD2D: TD2DCanvas) of object;

  /// <summary>Where the panel caption is drawn.</summary>
  TPanelCaptionLayout = (
    /// Top strip (title). Does not overlap child controls.
    pclTop,
    /// Middle of the client area. Overlaps children if there are any.
    pclCenter,
    /// Bottom strip. Corresponds to Delphi <c>VerticalAlignment = taAlignBottom</c>.
    pclBottom
  );

  /// <summary>
  ///   Theme panel inheriting TCustomContainer.
  ///   The border (ShowBorder/BorderColor/BorderEdges/CornerRadius) is managed by the base.
  ///   Caption/CaptionAlignment/UseThemeColor/OnPaint are kept as panel-specific features.
  ///   The BorderEdges property is re-exported with the TPanelBorderEdges type (backward compatibility).
  /// </summary>
  TCustomPanel = class(TCustomContainer)
  private
    FCaptionAlignment: TAlignment;
    FCaptionLayout: TPanelCaptionLayout;
    FUseThemeColor: Boolean;
    FShowCaption: Boolean;
    { Delphi compatibility: only stores the value (see the declaration comments) }
    FFullRepaint: Boolean;
    FLocked: Boolean;
    FDockManager: IDockManager;
    FOnAlignInsertBefore: TAlignInsertBeforeEvent;
    FOnAlignPosition: TAlignPositionEvent;

    FOnPaint: TPanelPaintEvent;

    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure SetCaptionAlignment(AValue: TAlignment);
    procedure SetCaptionLayout(AValue: TPanelCaptionLayout);
    procedure SetUseThemeColor(AValue: Boolean);
    procedure SetShowCaption(AValue: Boolean);
    function  GetVerticalAlignment: TVerticalAlignment;
    procedure SetVerticalAlignment(AValue: TVerticalAlignment);
    function  GetPanelColor: TColor;
    procedure SetPanelColor(AValue: TColor);
    function  IsParentColorStored: Boolean;
    function  IsColorStored: Boolean;
    function  IsDoubleBufferedStored: Boolean;
  private
    { Delphi's double bevel }
    FBevelOuter: TBevelCut;
    FBevelInner: TBevelCut;
    function  GetBevelOuter: TBevelCut;
    procedure SetBevelOuter(AValue: TBevelCut);
    procedure SetBevelInner(AValue: TBevelCut);
    function  IsBevelOuterStored: Boolean;
    /// <summary>Shading of a sunken face: dark lines on the top and left of the rectangle.</summary>
    procedure ShadeEdges(const ARect: TRect);
  strict protected
    procedure DrawBorder(AState: TControlStyleState = ssNormal); override;
    procedure AdjustClientRect(var Rect: TRect); override;
  protected
    procedure CreateParams(var Params: TCreateParams); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure ThemeChanged; override;
    { Once told to follow the parent color, drop the theme color: if left on, the next theme change covers the parent color }
    procedure SetParentColor(AValue: Boolean); override;
    function ColorGoesOverStyle: Boolean; override;
    function  ColorIsOwn: Boolean; override;

    // IAccessibleControl: exposes Caption as the UIA Name (override of base TCustomContainer).
    function UIAName: string; override;

    { ---- Delphi TPanel names: migrated code republishes them with <c>property X;</c> ---- }
    /// <summary>Horizontal alignment of the caption: Delphi name of <see cref="CaptionAlignment"/>.</summary>
    property Alignment: TAlignment read FCaptionAlignment write SetCaptionAlignment stored False;
    /// <summary>
    ///   Vertical position of the caption: Delphi name of <see cref="CaptionLayout"/>. <c>taAlignTop</c> is the top
    ///   strip, <c>taVerticalCenter</c> the middle, <c>taAlignBottom</c> the bottom strip.
    /// </summary>
    property VerticalAlignment: TVerticalAlignment read GetVerticalAlignment write SetVerticalAlignment stored False;
    /// <summary>If False, the caption is not drawn (Delphi <c>ShowCaption</c>). Default True.</summary>
    property ShowCaption: Boolean read FShowCaption write SetShowCaption default True;
    /// <summary>
    ///   Outer bevel: turns <c>Border</c> on and off. <c>bvNone</c> (default; Delphi's is <c>bvRaised</c>) is no border,
    ///   <c>bvRaised</c> a border, <c>bvLowered</c> a border dark on top and left, <c>bvSpace</c> only the room without
    ///   a line.
    /// </summary>
    /// <remarks>
    ///   <c>BorderStyle</c> also turns the same border on and off, so if both are set the later one wins. Color and
    ///   corners belong to <c>Border</c> and the stylesheet.
    /// </remarks>
    property BevelOuter: TBevelCut read GetBevelOuter write SetBevelOuter stored IsBevelOuterStored default bvNone;
    /// <summary>
    ///   Inner bevel: one more line <c>BorderWidth</c> inside the outer border. Default <c>bvNone</c>. Children are
    ///   placed inside it.
    /// </summary>
    property BevelInner: TBevelCut read FBevelInner write SetBevelInner default bvNone;
    /// <summary>Only stores the value: the panel is always redrawn whole (Direct2D).</summary>
    property FullRepaint: Boolean read FFullRepaint write FFullRepaint default True;
    /// <summary>Only stores the value: in Delphi it marks that room for toolbars is not given up on OLE in-place
/// activation (the platform has no such concept).</summary>
    property Locked: Boolean read FLocked write FLocked default False;
    /// <summary>Only stores the value: platform docking is done by <c>Vcl.Dock.*</c>, and no Delphi-style dock manager is
/// called.</summary>
    property DockManager: IDockManager read FDockManager write FDockManager;
    /// <summary>Only stores the value: child layout is done by the platform (<c>Align</c>, <c>Anchors</c>) and these events
/// are not called.</summary>
    property OnAlignInsertBefore: TAlignInsertBeforeEvent read FOnAlignInsertBefore write FOnAlignInsertBefore;
    property OnAlignPosition: TAlignPositionEvent read FOnAlignPosition write FOnAlignPosition;
    { BorderStyle is that of TBorderedControl (Border.Visible) }
  public
    constructor Create(AOwner: TComponent); override;
  published
    /// <summary>Draws directly on the panel (behind the background, before children). Can be set in the designer.</summary>
    /// <remarks>
    ///   Warning: while public it was <c>out of line with the documentation</c>: it did not appear in the designer nor
    ///   flow to the <c>.dfm</c>. It compiles and works when hung in code, so it shows as "not saved" only when you come
    ///   to set it on a form.
    /// </remarks>
    property OnPaint: TPanelPaintEvent read FOnPaint write FOnPaint;
    /// <summary>
    ///   Panel caption. When set, shows text inside the panel.
    /// </summary>
    property Caption;
    /// <summary>
    ///   Caption alignment (default taLeftJustify)
    /// </summary>
    property CaptionAlignment: TAlignment read FCaptionAlignment write SetCaptionAlignment default taLeftJustify;
    /// <summary>
    ///   Whether to draw the caption in the <c>top strip</c> (<c>pclTop</c>, default) or in the middle of the client
    ///   area (<c>pclCenter</c>).
    /// </summary>
    /// <remarks>
    ///   Warning: the default is top. Drawn vertically centered in the <c>whole</c> client, when the panel has child
    ///   controls the caption is stamped over them and <c>text looks doubled</c>.
    ///   The panel's caption is a title, so top is right. If the middle is needed, use <c>pclCenter</c>.
    /// </remarks>
    property CaptionLayout: TPanelCaptionLayout read FCaptionLayout write SetCaptionLayout default pclTop;
    /// <summary>
    ///   If True, applies the BG color of SCTheme automatically.
    /// </summary>
    property UseThemeColor: Boolean read FUseThemeColor write SetUseThemeColor default True;
    /// <summary>
    ///   Individual edge border display. Re-exported with the TPanelBorderEdges type (backward compatibility).
    ///   Internally delegates to base TCustomContainer.BorderEdges (TBorderEdges).
    /// </summary>
    { BorderEdges is published by TBorderedControl. }

    property Align;
    property AlignWithMargins;
    property Anchors;
    { Warning: <c>AutoSize</c> <c>already works</c>: <c>TWinControl.CanAutoSize</c> shrinks the size to the actual
      extent of the children (<c>GetControlExtents</c>). If not published,
      a form with <c>AutoSize = True</c> in the <c>.dfm</c> dies <c>the moment it starts</c> with
      <c>EReadError: Property AutoSize does not exist</c>: a trap that recurs where VCL panels were moved to SC
      panels. }
    property AutoSize;
    property BiDiMode;
    /// <summary>Inner margin between border and children (px). Used together with <c>Padding</c>.</summary>
    property BorderWidth;
    /// <summary>Background color. If <see cref="UseThemeColor"/> is on, the theme decides it, so it is not written to the
/// <c>.dfm</c>.</summary>
    /// <remarks>Setting a color turns <see cref="UseThemeColor"/> off: if left on, the next theme change would cover
    /// that color.</remarks>
    property Color: TColor read GetPanelColor write SetPanelColor stored IsColorStored;
    property Constraints;
    property DockSite;
    /// <summary>
    ///   Double buffering. Default False (D2D buffers itself): written to the <c>.dfm</c> only when turned on.
    /// </summary>
    property DoubleBuffered stored IsDoubleBufferedStored;
    property DragCursor;
    property DragKind;
    property DragMode;
    property Enabled;
    property Font;
    property Height;
    property Margins;
    property Padding;
    property ParentBiDiMode;
    /// <summary>
    ///   Uses the parent's color and follows when it changes. Default False: a panel is born with the theme color.
    ///   Turning it on turns <see cref="UseThemeColor"/> off, and setting <c>Color</c> turns this off.
    /// </summary>
    property ParentColor stored IsParentColorStored default False;
    property PopupMenu;
    property TabOrder;
    property TabStop;
    { Warning: <c>False</c> as the VCL default: a panel using docking sets it to True <c>in its constructor</c>.
      Republishing it here as `default True` would keep the <c>.dfm</c> from saving that value,
      so the actual field stays False and no dock manager is created (it died once by that trap). }
    property UseDockManager;
    property Visible;
    property Width;

    property OnCanResize;
    property OnClick;
    property OnConstrainedResize;
    property OnDblClick;
    property OnDockDrop;
    property OnDockOver;
    property OnDragDrop;
    property OnDragOver;
    property OnEndDock;
    property OnEndDrag;
    property OnGetSiteInfo;
    property OnMouseDown;
    property OnMouseEnter;
    property OnMouseLeave;
    property OnMouseMove;
    property OnMouseUp;
    property OnMouseWheel;
    property OnMouseWheelDown;
    property OnMouseWheelUp;
    property OnResize;
    property OnStartDock;
    property OnStartDrag;
    property OnUnDock;
  end;

  /// <summary>A box that holds other controls; place it with <c>Align</c>. Its background and border come from CSS or <c>StyleClass</c>.</summary>
  [ComponentPlatforms(pfidWindows)]
  TPanel = class(TCustomPanel)
  published
    property BevelInner;
    property BevelOuter;
    property ShowCaption;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Themes,
  Vcl.UIAProvider;
{$ENDREGION}

{$REGION 'TPanel'}

function TCustomPanel.ColorGoesOverStyle: Boolean;
begin
  Result := True;
end;

constructor TCustomPanel.Create(AOwner: TComponent);
begin
  inherited;

  { base(TCustomContainer)가 csAcceptsControls 를 이미 추가하므로
    여기서는 패널 고유 스타일만 추가 }
  ControlStyle := ControlStyle + [csCaptureMouse, csOpaque];
  FCaptionAlignment := taLeftJustify;
  FCaptionLayout := pclTop;
  FFullRepaint := True;
  FShowCaption := True;
  FBevelOuter := bvRaised;
  FBevelInner := bvNone;
  FUseThemeColor := True;
  GiveColor(Theme('bg'));
  Width := 185;
  Height := 41;
end;

function TCustomPanel.GetBevelOuter: TBevelCut;
begin
  { 테두리는 다른 이름으로도 꺼진다: Border.Visible, BorderStyle }
  Result := if Border.Visible then FBevelOuter else bvNone;
end;

procedure TCustomPanel.SetBevelOuter(AValue: TBevelCut);
begin
  if BevelOuter = AValue then
  begin
    Exit;
  end;

  if AValue <> bvNone then
  begin
    FBevelOuter := AValue;
  end;
  Border.Visible := AValue <> bvNone;
  Invalidate;
end;

function TCustomPanel.IsBevelOuterStored: Boolean;
begin
  { bvNone 과 bvRaised 는 Border.Visible 로 적힌다 }
  Result := Border.Visible and (FBevelOuter <> bvRaised);
end;

procedure TCustomPanel.SetBevelInner(AValue: TBevelCut);
begin
  if FBevelInner <> AValue then
  begin
    FBevelInner := AValue;
    Realign;
    Invalidate;
  end;
end;

procedure TCustomPanel.AdjustClientRect(var Rect: TRect);
begin
  inherited;

  if FBevelInner <> bvNone then
  begin
    Rect.Inflate(-1, -1);
  end;
end;

procedure TCustomPanel.ShadeEdges(const ARect: TRect);
begin
  var LShade := Theme('text.secondary');
  D2D.FillRect(System.Types.Rect(ARect.Left, ARect.Top, ARect.Right, ARect.Top + 1), LShade);
  D2D.FillRect(System.Types.Rect(ARect.Left, ARect.Top + 1, ARect.Left + 1, ARect.Bottom), LShade);
end;

procedure TCustomPanel.DrawBorder(AState: TControlStyleState);
begin
  if not Border.Visible or (FBevelOuter <> bvSpace) then
  begin
    inherited;
  end;

  if Border.Visible and (FBevelOuter = bvLowered) and (Border.Shape <> bscRounded) then
  begin
    ShadeEdges(ClientRect);
  end;

  if FBevelInner in [bvLowered, bvRaised] then
  begin
    var LInner := ClientRect;
    var LInset := BorderThickness + BorderWidth;
    LInner.Inflate(-LInset, -LInset);
    if (LInner.Width > 2) and (LInner.Height > 2) then
    begin
      D2D.DrawRect(LInner, if Border.Color <> clNone then Border.Color else Theme('border'));
      if FBevelInner = bvLowered then
      begin
        ShadeEdges(LInner);
      end;
    end;
  end;
end;

procedure TCustomPanel.CreateParams(var Params: TCreateParams);
begin
  inherited;

  { 자식 컨트롤 영역을 패널 페인트에서 제외 — D2D 패널 재페인트가 자식(메모/에디트 등)
    위를 덮어 자식이 제 스스로 다시 그릴 때까지 빈 화면으로 보이는 문제 방지.
    (예: 예외 다이얼로그 콜스택 메모가 호버 재페인트 후 안 보이고 긁어야 보이던 증상) }
  Params.Style := Params.Style or WS_CLIPCHILDREN;
end;

procedure TCustomPanel.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 배경 + 테두리 — base DrawContainerFrame 이 스타일시트 인식하여 처리 }
  DrawContainerFrame(D2D);

  { 캡션 텍스트 }
  if FShowCaption and (Caption <> '') then
  begin
    var LStyle := ResolvedStyle(ssNormal);

    { 폰트 — 스타일 지정 시 오버라이드, 미지정이면 기존 패널 폰트(굵게) 유지 }
    if (LStyle.FontName <> '') or (LStyle.FontSize >= 0) or LStyle.FontStyleSet then
    begin
      var LFontStyle := Font.Style;
      if LStyle.FontStyleSet then
      begin
        LFontStyle := LStyle.FontStyle;
      end;

      D2D.SetFont(
        PickStr(LStyle.FontName, Font.Name),
        PickInt(LStyle.FontSize, Font.Size),
        fsBold in LFontStyle,
        fsItalic in LFontStyle);
    end
    else
    begin
      D2D.SetFont(Font.Name, Font.Size, fsBold in Font.Style);
    end;

    { 패널의 Color 는 정했는데 글자색은 정하지 않은 자리 }
    KeepTextReadable(LStyle, PaintedBgColor);

    { 캡션 색 — transparent 면 미출력 }
    var LCaptionColor: TColor;
    if ResolveStyleColor(LStyle.Fg, Theme('text'), LCaptionColor) then
    begin
      { 캡션 X nudge — 96DPI 논리값 4를 현재 PPI 로 스케일 }
      var LPad := Padding.Left + MulDiv(4, CurrentPPI, 96);

      { 주의: DrawTextRect 는 준 사각형에 <b>수직 중앙</b>으로 그린다. ClientRect 를 통째로
        넘기면 캡션이 패널 한가운데에 찍혀 자식 컨트롤 위에 겹친다 — 글자가 두 벌로
        보이던 원인이다. 상단 띠(텍스트 높이 + 위아래 여백)로 좁혀 넘긴다. }
      var LTextRect := ClientRect;
      if FCaptionLayout in [pclTop, pclBottom] then
      begin
        var LBandPad := MulDiv(4, CurrentPPI, 96);
        var LBandH := D2D.TextHeight(Caption) + LBandPad * 2;

        if FCaptionLayout = pclTop then
        begin
          LTextRect.Bottom := LTextRect.Top + LBandH;
        end
        else
        begin
          LTextRect.Top := LTextRect.Bottom - LBandH;
        end;
      end;

      D2D.DrawTextRect(LTextRect, Caption, FCaptionAlignment, LCaptionColor, 1.0, LPad);
    end;
  end;

  if Assigned(FOnPaint) then
  begin
    FOnPaint(Self, D2D);
  end;
end;

procedure TCustomPanel.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  Invalidate;
end;

procedure TCustomPanel.SetShowCaption(AValue: Boolean);
begin
  if FShowCaption <> AValue then
  begin
    FShowCaption := AValue;
    if Caption <> '' then
    begin
      Invalidate;
    end;
  end;
end;

function TCustomPanel.GetVerticalAlignment: TVerticalAlignment;
begin
  case FCaptionLayout of
    pclCenter: Result := taVerticalCenter;
    pclBottom: Result := taAlignBottom;
  else
    Result := taAlignTop;
  end;
end;

procedure TCustomPanel.SetVerticalAlignment(AValue: TVerticalAlignment);
begin
  case AValue of
    taVerticalCenter: SetCaptionLayout(pclCenter);
    taAlignBottom: SetCaptionLayout(pclBottom);
  else
    SetCaptionLayout(pclTop);
  end;
end;

procedure TCustomPanel.SetCaptionLayout(AValue: TPanelCaptionLayout);
begin
  if FCaptionLayout <> AValue then
  begin
    FCaptionLayout := AValue;
    if Caption <> '' then
    begin
      Invalidate;
    end;
  end;
end;

procedure TCustomPanel.SetCaptionAlignment(AValue: TAlignment);
begin
  if FCaptionAlignment <> AValue then
  begin
    FCaptionAlignment := AValue;
    if Caption <> '' then
    begin
      Invalidate;
    end;
  end;
end;

function TCustomPanel.GetPanelColor: TColor;
begin
  Result := inherited Color;
end;

procedure TCustomPanel.SetPanelColor(AValue: TColor);
begin
  if AValue = clDefault then
  begin
    { 되돌린다 }
    FUseThemeColor := True;
    GiveColor(Theme('bg'));
    Exit;
  end;

  FUseThemeColor := False;
  inherited Color := AValue;
end;

function TCustomPanel.ColorIsOwn: Boolean;
begin
  { 테마가 채워 둔 바탕은 정한 것이 아니다 }
  Result := not ParentColor and (PlainColor <> Theme('bg')) and (PlainColor <> clNone) and (PlainColor <> clDefault);
end;

function TCustomPanel.IsColorStored: Boolean;
begin
  Result := not FUseThemeColor and not ParentColor;
end;

function TCustomPanel.IsParentColorStored: Boolean;
begin
  Result := not FUseThemeColor;
end;

procedure TCustomPanel.SetParentColor(AValue: Boolean);
begin
  if AValue then
  begin
    FUseThemeColor := False;
  end;

  inherited;
end;

function TCustomPanel.IsDoubleBufferedStored: Boolean;
begin
  Result := DoubleBuffered;
end;

procedure TCustomPanel.SetUseThemeColor(AValue: Boolean);
begin
  if FUseThemeColor <> AValue then
  begin
    FUseThemeColor := AValue;
    if FUseThemeColor then
    begin
      ThemeChanged;
    end;
  end;
end;

procedure TCustomPanel.ThemeChanged;
begin
  if FUseThemeColor then
  begin
    { Border.Color 는 스탬핑하지 않는다 — clNone 유지 시 base DrawBorder 의
      Theme('border') 폴백이 테마 추종을 보장하고, 사용자 지정 색도 보존된다 }
    GiveColor(Theme('bg'));
  end;

  inherited;
end;

function TCustomPanel.UIAName: string;
begin
  Result := UIACaptionName(Caption);
  if Result = '' then
  begin
    Result := Hint;
  end;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TPanel]);

end.
