/// <summary>
///   Theme-aware scroll box. Places child controls in a scrollable area.
///   Uses D2D overlay scroll bars (VS Code style hover display), without system scroll bar flicker.
/// </summary>
unit Vcl.ScrollBox;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Math,
  System.Types,
  Winapi.D2D1,
  Winapi.Windows,
  Vcl.WinControls,
  Vcl.WinForms,        // TBorderStyle (for the VCL TScrollBox compatible property)
  Vcl.Controls,
  Vcl.Direct2D,
  System.Lang,
  Vcl.PropertyTypes,
  Vcl.ScrollContent,
  Vcl.ScrollControl,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  TScrollBox = class;

  /// <summary>Callback called to put something on the scroll box background.</summary>
  /// <param name="ASender">The scroll box being painted.</param>
  /// <param name="AD2D">Canvas to draw on. A frame is already open.</param>
  /// <remarks>
  ///   Warning: child controls have their own windows and cover what is drawn here: it is not for laying
  ///   things over children but for decorating around them (paper shadows, rulers and the like).
  /// </remarks>
  /// <summary>Event in which the app draws directly over the scrolled content.</summary>
  /// <remarks>
  ///   To attach a lambda from code, wrap it with <c>MapEvent</c> (<c>Vcl.ControlEvents.TD2DPaintProc</c>) and attach
  ///   it to <c>OnPaintContent</c>.
  /// </remarks>
  TScrollBoxPaintEvent = procedure(ASender: TObject; AD2D: TD2DCanvas) of object;

  /// <summary>Scroll box background image display mode.</summary>
  TScrollBgMode = (
    sbmNone,      // no image: background color only
    sbmTile,      // repeated (tiled) at original size
    sbmStretch,   // fills the client area (ignoring aspect ratio)
    sbmCenter,    // original size, centered (no scaling)
    sbmFit,       // keeps aspect ratio, entirely visible within the area
    sbmCover      // keeps aspect ratio, fills the area (overflow cropped)
  );

  /// <summary>Group property of the scroll box background color, image and display mode. Values are delegated to
/// the owner box's fields/setters.</summary>
  TScrollBackground = class(TProperty)
  private
    FBox: TScrollBox;
    function  GetColor: TColor;
    function  GetImage: string;
    function  GetMode: TScrollBgMode;
    procedure SetColor(const AValue: TColor);
    procedure SetImage(const AValue: string);
    procedure SetMode(const AValue: TScrollBgMode);
  public
    constructor Create(ABox: TScrollBox); reintroduce;
  published
    /// <summary>Background color. With clNone (default) the theme color (Theme('bg')) is used.</summary>
    property Color: TColor read GetColor write SetColor;
    /// <summary>Background image file path (PNG/JPG/BMP/GIF). Empty string means no image.</summary>
    property Image: string read GetImage write SetImage;
    /// <summary>Background image display mode.</summary>
    property Mode: TScrollBgMode read GetMode write SetMode;
  end;

  TControlScrollBar = Vcl.ScrollContent.TControlScrollBar;

  /// <summary>
  ///   Theme and multilingual scroll box. Inherits TScrollControl (D2D), holds windowed child controls and
  ///   repositions them by the offset when scrolling. The scroll bars are D2D overlays.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TScrollBox = class(TScrollControl, IAccessibleControl)
  private
    FBackground: TScrollBackground;
    FBgBitmap: ID2D1Bitmap;
    FBgColor: TColor;
    FBgImage: string;
    FBgMode: TScrollBgMode;
    FLastDeviceGen: Cardinal;
    FContent: TScrollContent;
    FHorzScrollBar: TControlScrollBar;
    FVertScrollBar: TControlScrollBar;
    FOnPaintContent: TScrollBoxPaintEvent;

    procedure DrawBackgroundImage;
    function  GetContentMargin: Integer;
    procedure SetContentMargin(AValue: Integer);
    function  GetAutoScroll: Boolean;
    procedure SetAutoScroll(AValue: Boolean);
    function  GetBorderStyle: TBorderStyle;
    procedure SetBgColor(AValue: TColor);
    procedure SetBgImage(const AValue: string);
    procedure SetBgMode(AValue: TScrollBgMode);
    procedure SetBorderStyle(AValue: TBorderStyle);
  protected
    procedure DoAfterCreateWnd; override;
    procedure Loaded; override;
    function  PaintsChosenColor: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    /// Scroll bar band background: painted the same as the box background color (theme color if clNone).
    function  ScrollStripBgColor: TColor; override;
    /// Repositions child controls by the offset change when scrolling (TScrollControl hook).
    procedure Scrolled; override;
    { The visible area is what remains after the bars: scrolled to the end, the content's end comes beside the bar }
    function  ScrollViewportRect: TRect; override;
    function  ScrollBarBoundsRect: TRect; override;
    /// Repaints the background on a theme change (TCustomControl hook).
    procedure ThemeChanged; override;
    /// <summary>The background color actually painted. BgColor (or the theme bg) is painted, not <c>Color</c>, so a
    ///   child (rounded corner control) must look at this when filling its corners.</summary>
    function  PaintedBgColor: TColor; override;

    // IAccessibleControl: a general scroll container (urPane). Children are exposed automatically through windowed hosts.
    function  UIARole: TUIARole;
    function  UIAName: string;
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
  public
    constructor Create(AOwner: TComponent); override;
    /// <summary>Recalculates the scroll range from the child control bounds. It is called by itself when children are
    ///   placed, moved, added, removed, hidden or shown, so it rarely needs calling.</summary>
    procedure UpdateContentSize;
    destructor Destroy; override;
    /// <summary>
    ///   Scrolls just as much as needed to make <paramref name="AControl"/> (however deeply nested) visible. Keeps
    ///   the bar's <c>Margin</c> of space, and for a control larger than the visible area shows its top (left). Does
    ///   nothing if it is not inside this box.
    /// </summary>
    procedure ScrollInView(AControl: Vcl.Base.Controls.TControl);
  public
    /// <summary>
    ///   Content margin placed outside the children (96 DPI logical px). Default 0.
    /// </summary>
    /// <remarks>
    ///   Warning: the content size ends at the children's right and bottom edges: scrolled to the end, a child sits
    ///   flush against the window edge, with margin at top and left but none at bottom and right.
    ///   Give this value for content that needs even space around, such as paper or a canvas.
    /// </remarks>
    property ContentMargin: Integer read GetContentMargin write SetContentMargin default 0;
    /// <summary>The bar under the Delphi name: <c>VertScrollBar.Position</c> is <c>ScrollTop</c>.</summary>
    property HorzScrollBar: TControlScrollBar read FHorzScrollBar;
    property VertScrollBar: TControlScrollBar read FVertScrollBar;
  published
    /// <summary>Background color. If not set, it is the theme's and is not written to the form file. <c>clDefault</c> resets it.</summary>
    /// <remarks>The order relative to <c>Style</c> and CSS is in <see cref="TCustomControl.ChosenBackground"/>.</remarks>
    property Color;
    { Delphi shaped wheel events - if not published, the form file looks for the floor (TControl) OnMouseWheel.
      For each notch not handled by OnMouseWheel, OnMouseWheelDown and OnMouseWheelUp come, and if not handled there
      either, it scrolls. }
    property OnMouseWheel;
    property OnMouseWheelDown;
    property OnMouseWheelUp;
    /// <summary>
    ///   Callback called after painting the background and before drawing children. Can be set in the designer.
    /// </summary>
    /// <remarks>
    ///   Warning: children cover it with their own windows, so use it to decorate around children.
    ///   Warning: while it was public it disagreed with the documentation: it neither appeared in the designer
    ///   nor streamed to <c>.dfm</c>.
    /// </remarks>
    property OnPaintContent: TScrollBoxPaintEvent read FOnPaintContent write FOnPaintContent;
    /// <summary>
    ///   Whether the scroll range is decided automatically from the children's positions. Default True. If False,
    ///   overflowing children are not scrolled to; only the range set by <c>VertScrollBar.Range</c>/
    ///   <c>HorzScrollBar.Range</c> scrolls.
    /// </summary>
    /// <remarks>Delphi turns this off when <c>Range</c> is written from code, but here it stays, so children are
    ///   not left in an unreachable spot.</remarks>
    property AutoScroll: Boolean read GetAutoScroll write SetAutoScroll default True;
    /// <summary>Background color, image and display mode group.</summary>
    property Background: TScrollBackground read FBackground;
    /// <summary>
    ///   Border property compatible with VCL <c>TScrollBox</c>: mapped to <c>Border.Visible</c>.
    ///   bsNone = no border, bsSingle = shown.
    /// </summary>
    /// <remarks>
    ///   Provided with the same name and type so forms or frames that used the VCL TScrollBox can be replaced as
    ///   is with TScrollBox (their DFMs stream BorderStyle).
    ///   For detailed control use <c>Border</c> (color, thickness, corners).
    /// </remarks>
    property BorderStyle: TBorderStyle read GetBorderStyle write SetBorderStyle default bsNone;
    /// <summary>Border (visibility/color/thickness/shape/corners). Provided by TBorderedControl.</summary>
    property Border;
    /// <summary>
    ///   If True (default), scroll bars show only when focused or the mouse is over the track.
    ///   If False, they always show when content overflows.
    /// </summary>
    /// <remarks>
    ///   Warning: it is protected in the base, so scroll box users could not touch it, meaning there was no
    ///   way to change the default behavior. In this container control it is opened as an option.
    /// </remarks>
    property ScrollBarAutoHide default True;
    /// <summary>
    ///   If True, the scroll bar has its own window and takes space (child controls do not cover it). If
    ///   False, it is drawn as an overlay over the content.
    /// </summary>
    /// <remarks>
    ///   The default for a container of child controls is True: a child window is always painted over pixels the
    ///   parent drew, so an overlay scroll bar would be hidden by children.
    /// </remarks>
    property ScrollBarWindowed default True;
    /// <summary>Which axis scroll bars to use (none/vertical/horizontal/both). Default vertical.</summary>
    property ScrollBarVisible default sbvVertical;
  end;

/// <summary>
///   Computes the destination rectangle of the background image (Stretch/Center/Fit/Cover).
///   Not called for Tile/None. A 0-width or 0-height image returns an empty rectangle.
/// </summary>
function CalcBgDestRect(AMode: TScrollBgMode; AImgW, AImgH, AClientW, AClientH: Integer): TRect;

implementation

{$REGION 'uses'}
uses
  Vcl.Style;
{$ENDREGION}

function CalcBgDestRect(AMode: TScrollBgMode; AImgW, AImgH, AClientW, AClientH: Integer): TRect;
var
  LScale: Double;
  LDW: Integer;
  LDH: Integer;
  LX: Integer;
  LY: Integer;
begin
  if (AImgW <= 0) or (AImgH <= 0) then
  begin
    Result := Rect(0, 0, 0, 0);
    Exit;
  end;

  case AMode of
    sbmStretch:
    begin
      Result := Rect(0, 0, AClientW, AClientH);
    end;

    sbmCenter:
    begin
      LX := (AClientW - AImgW) div 2;
      LY := (AClientH - AImgH) div 2;
      Result := Rect(LX, LY, LX + AImgW, LY + AImgH);
    end;

    sbmFit:
    begin
      LScale := Min(AClientW / AImgW, AClientH / AImgH);
      LDW := Round(AImgW * LScale);
      LDH := Round(AImgH * LScale);
      LX := (AClientW - LDW) div 2;
      LY := (AClientH - LDH) div 2;
      Result := Rect(LX, LY, LX + LDW, LY + LDH);
    end;

    sbmCover:
    begin
      LScale := Max(AClientW / AImgW, AClientH / AImgH);
      LDW := Round(AImgW * LScale);
      LDH := Round(AImgH * LScale);
      LX := (AClientW - LDW) div 2;
      LY := (AClientH - LDH) div 2;
      Result := Rect(LX, LY, LX + LDW, LY + LDH);
    end;
  else
    Result := Rect(0, 0, 0, 0);
  end;
end;

{$REGION 'TScrollBackground'}
constructor TScrollBackground.Create(ABox: TScrollBox);
begin
  inherited Create(ABox);
  FBox := ABox;
end;

function TScrollBackground.GetColor: TColor;
begin
  Result := FBox.FBgColor;
end;

function TScrollBackground.GetImage: string;
begin
  Result := FBox.FBgImage;
end;

function TScrollBackground.GetMode: TScrollBgMode;
begin
  Result := FBox.FBgMode;
end;

procedure TScrollBackground.SetColor(const AValue: TColor);
begin
  FBox.SetBgColor(AValue);
end;

procedure TScrollBackground.SetImage(const AValue: string);
begin
  FBox.SetBgImage(AValue);
end;

procedure TScrollBackground.SetMode(const AValue: TScrollBgMode);
begin
  FBox.SetBgMode(AValue);
end;
{$ENDREGION}

{$REGION 'TScrollBox'}

type
  { 두 방향의 한 칸은 상자의 ScrollStep 하나다 }
  TScrollBoxContent = class(TScrollContent)
  protected
    function  GetIncrement: Integer; override;
    procedure SetIncrement(AValue: Integer); override;
  end;

function TScrollBoxContent.GetIncrement: Integer;
begin
  Result := TScrollBox(Owner).ScrollStep;
end;

procedure TScrollBoxContent.SetIncrement(AValue: Integer);
begin
  TScrollBox(Owner).ScrollStep := AValue;
end;

constructor TScrollBox.Create(AOwner: TComponent);
begin
  inherited;

  FContent := TScrollBoxContent.Create(Self, ScrollBars);
  FHorzScrollBar := TControlScrollBar.Create(FContent, False);
  FVertScrollBar := TControlScrollBar.Create(FContent, True);
  FContent.Attach(FHorzScrollBar, FVertScrollBar);
  ContentScroll := FContent;

  { windowed 자식을 담는다 — csAcceptsControls 는 WS_EX_CONTROLPARENT 를 좌우한다
    (WS_CLIPCHILDREN 은 베이스 CreateParams 가 무조건 부여). }
  ControlStyle := ControlStyle + [csAcceptsControls];

  FBgColor := clNone;
  FBgMode := sbmNone;

  { 배경 그룹 서브객체 — F* 필드 초기화 뒤 생성(값은 박스 필드에 위임). }
  FBackground := TScrollBackground.Create(Self);

  { 스크롤바를 전용 자식 윈도우로 올린다 — 이 컨트롤은 windowed 자식을 담으므로
    호스트 표면에 오버레이로 그리면 띠에 걸친 자식이 스크롤바를 덮어 버린다. }
  ScrollBarWindowed := True;

  ScrollBarVisible := sbvVertical;   // 기존 동작: 세로 스크롤

  Font.Name := SLang('system.font');
  Font.Size := 9;

  { 팔레트에서 끌지 않고 눌러 놓으면 생성자의 크기가 그대로 쓰인다 — 0×0 이면 폼에서 보이지 않는다. }
  Width := 240;
  Height := 180;
end;

destructor TScrollBox.Destroy;
begin
  ContentScroll := nil;
  FreeAndNil(FContent);
  FreeAndNil(FBackground);
  FreeAndNil(FHorzScrollBar);
  FreeAndNil(FVertScrollBar);

  inherited;
end;

function TScrollBox.GetBorderStyle: TBorderStyle;
begin
  if Border.Visible then
  begin
    Result := bsSingle;
  end
  else
  begin
    Result := bsNone;
  end;
end;

procedure TScrollBox.SetBorderStyle(AValue: TBorderStyle);
begin
  Border.Visible := AValue = bsSingle;
end;

procedure TScrollBox.SetBgColor(AValue: TColor);
begin
  if FBgColor <> AValue then
  begin
    FBgColor := AValue;
    Invalidate;
  end;
end;

procedure TScrollBox.SetBgImage(const AValue: string);
begin
  if FBgImage <> AValue then
  begin
    FBgImage := AValue;
    FBgBitmap := nil;
    Invalidate;
  end;
end;

procedure TScrollBox.SetBgMode(AValue: TScrollBgMode);
begin
  if FBgMode <> AValue then
  begin
    FBgMode := AValue;
    Invalidate;
  end;
end;

function TScrollBox.PaintedBgColor: TColor;
begin
  { Paint 가 칠하는 것과 <b>같은 규칙</b> — FBgColor 미지정이면 테마 bg. }
  Result := ScrollStripBgColor;
end;

function TScrollBox.ScrollStripBgColor: TColor;
begin
  { 우선순위: 앱이 지정한 BgColor > 스타일 시트 > 테마 토큰. }
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), Result);
  if FBgColor <> clNone then
  begin
    Result := FBgColor;
  end;
end;

procedure TScrollBox.ThemeChanged;
begin
  inherited;

  Invalidate;
end;

procedure TScrollBox.DoAfterCreateWnd;
begin
  inherited;

  UpdateContentSize;
end;

procedure TScrollBox.Loaded;
begin
  inherited;

  UpdateContentSize;
end;

procedure TScrollBox.Resize;
begin
  inherited;

  { 크기 변경 시 렌더 타깃이 재생성될 수 있어 캐시 비트맵을 버린다(다음 Paint 에서 재로드) }
  FBgBitmap := nil;
  UpdateContentSize;
end;

procedure TScrollBox.Scrolled;
begin
  { inherited Create 도중과 소멸 중에는 없다 }
  if Assigned(FContent) then
  begin
    FContent.Shift;
  end;
end;

function TScrollBox.ScrollBarBoundsRect: TRect;
begin
  Result := ClientRect;
end;

function TScrollBox.ScrollViewportRect: TRect;
begin
  Result := ClientRect;
  if not ScrollBarWindowed or not Assigned(FContent) then
  begin
    Exit;
  end;

  { 막대 하나가 생기면 그만큼 좁아져 다른 하나도 필요해질 수 있다 }
  var LController := ScrollBars.Controller;
  var LBar := LController.EffectiveScrollBarWidth;
  var LMayV := ScrollBarVisible in [sbvVertical, sbvBoth];
  var LMayH := ScrollBarVisible in [sbvHorizontal, sbvBoth];
  var LVertical := LMayV and (LController.ContentHeight > Result.Height);
  var LHorizontal := LMayH and (LController.ContentWidth > Result.Width - (if LVertical then LBar else 0));
  if LHorizontal and not LVertical then
  begin
    LVertical := LMayV and (LController.ContentHeight > Result.Height - LBar);
  end;

  if LVertical then
  begin
    Result.Right := Max(Result.Left, Result.Right - LBar);
  end;
  if LHorizontal then
  begin
    Result.Bottom := Max(Result.Top, Result.Bottom - LBar);
  end;
end;

function TScrollBox.GetContentMargin: Integer;
begin
  Result := FContent.ContentMargin;
end;

procedure TScrollBox.SetContentMargin(AValue: Integer);
begin
  FContent.ContentMargin := AValue;
end;

function TScrollBox.GetAutoScroll: Boolean;
begin
  Result := FContent.AutoScroll;
end;

procedure TScrollBox.SetAutoScroll(AValue: Boolean);
begin
  FContent.AutoScroll := AValue;
end;

procedure TScrollBox.ScrollInView(AControl: Vcl.Base.Controls.TControl);
begin
  FContent.ScrollInView(AControl);
end;

procedure TScrollBox.UpdateContentSize;
begin
  if Assigned(FContent) then
  begin
    FContent.Update;
  end;
end;

procedure TScrollBox.DrawBackgroundImage;
var
  LSize: TSize;
  LDest: TRect;
  LX: Integer;
  LY: Integer;
begin
  LSize := D2D.BitmapSize(FBgBitmap);
  if (LSize.cx <= 0) or (LSize.cy <= 0) then
  begin
    Exit;
  end;

  if FBgMode = sbmTile then
  begin
    LY := 0;
    while LY < ClientHeight do
    begin
      LX := 0;
      while LX < ClientWidth do
      begin
        D2D.DrawBitmap(FBgBitmap, Rect(LX, LY, LX + LSize.cx, LY + LSize.cy));
        Inc(LX, LSize.cx);
      end;

      Inc(LY, LSize.cy);
    end;

    Exit;
  end;

  LDest := CalcBgDestRect(FBgMode, LSize.cx, LSize.cy, ClientWidth, ClientHeight);

  if FBgMode = sbmCover then
  begin
    { Cover 는 영역을 넘치므로 ClientRect 로 클리핑 }
    D2D.PushClip(ClientRect);
    try
      D2D.DrawBitmap(FBgBitmap, LDest);
    finally
      D2D.PopClip;
    end;
  end
  else
  begin
    D2D.DrawBitmap(FBgBitmap, LDest);
  end;
end;

function TScrollBox.PaintsChosenColor: Boolean;
begin
  Result := True;
end;

procedure TScrollBox.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LBg: TColor;
begin
  { 배경 — 자식이 덮지 않는 영역(WS_CLIPCHILDREN 로 자식 영역은 제외) }
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  if FBgColor <> clNone then
  begin
    LBg := FBgColor;
  end;

  D2D.FillRect(ClientRect, LBg);

  { 주의: 배경 위·자식 아래에 얹는 자리. 자식은 <b>제 창</b>이라 여기서 그린 것을 덮으므로,
    자식 <b>둘레</b>에 무엇을 두르는 데 쓴다(종이 그림자처럼). }
  if Assigned(FOnPaintContent) then
  begin
    FOnPaintContent(Self, D2D);
  end;

  if (FBgImage <> '') and (FBgMode <> sbmNone) then
  begin
    { 주의: 디바이스 로스 감지 — 렌더타깃이 재생성되면 이전 타깃이 만든 비트맵은 무효다.
      Resize 경로의 무효화만으로는 부족하다: GPU 리셋·드라이버 갱신·원격 데스크톱 전환은
      크기 변경 없이 일어난다. RenderTarget 은 in-place 재생성되어 D2D 포인터는 불변이므로
      DeviceGeneration 으로 감지한다. }
    if D2D.DeviceGeneration <> FLastDeviceGen then
    begin
      FBgBitmap := nil;
      FLastDeviceGen := D2D.DeviceGeneration;
    end;

    { 비트맵 lazy 로드 + 캐시(디코드 실패 시 nil → 배경색만) }
    if FBgBitmap = nil then
    begin
      FBgBitmap := D2D.CreateBitmapFromFile(FBgImage);
    end;

    if FBgBitmap <> nil then
    begin
      DrawBackgroundImage;
    end;
  end;

  { 스크롤바 오버레이 — 예약된 가장자리 strip 에 그려져 자식 위에 보인다 }
  PaintScrollBars(D2D);

  { 테두리 — BorderStyle/Border 로 켰을 때만. Visible 기본값 False 라 평소엔 무동작. }
  DrawBorder;

  { 스타일시트의 border — 시트가 색을 줄 때만 그린다(투명이 기본이라 평소엔 무동작). }
  StyleDrawBorder(ClientRect, ResolvedStyle(ssNormal), STYLE_TRANSPARENT, 1.0, 0);
end;

function TScrollBox.UIARole: TUIARole;
begin
  Result := urPane;
end;

function TScrollBox.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TScrollBox.UIAValue: string;
begin
  Result := '';
end;

function TScrollBox.UIAPatterns: TUIAPatterns;
begin
  Result := [upScroll];
end;

function TScrollBox.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TScrollBox.UIAInvoke;
begin
  // 범용 컨테이너 — Invoke 패턴 미지원(no-op).
end;

function TScrollBox.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TScrollBox.UIAToggle;
begin
  // Toggle 패턴 미지원(no-op).
end;

function TScrollBox.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TScrollBox.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원(no-op).
end;

function TScrollBox.UIAElements: TUIAElements;
begin
  // 자식은 windowed host 로 자동 노출되므로 내부 요소 목록은 비운다.
  Result := nil;
end;

procedure TScrollBox.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TScrollBox.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TScrollBox.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TScrollBox.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TScrollBox.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TScrollBox.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TScrollBox.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TScrollBox.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원(no-op).
end;

function TScrollBox.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TScrollBox.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원(no-op).
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TScrollBox]);

end.
