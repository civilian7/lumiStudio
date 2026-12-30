/// <summary>
///   테마 지원 스크롤박스. 자식 컨트롤을 스크롤 가능한 영역에 배치합니다.
///   D2D 오버레이 스크롤바(VS Code식 호버 표시)를 사용하며 시스템 스크롤바 깜빡임이 없습니다.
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
  Vcl.WinForms,        // TBorderStyle (VCL TScrollBox 호환 프로퍼티용)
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

  /// <summary>스크롤 상자 배경 위에 무엇을 얹을 때 부르는 콜백.</summary>
  /// <param name="ASender">그리는 스크롤 상자.</param>
  /// <param name="AD2D">그릴 캔버스. 이미 프레임이 열려 있다.</param>
  /// <remarks>
  ///   주의: 자식 컨트롤은 <b>제 창</b>을 가지므로 여기서 그린 것을 덮는다 — 자식 위에 얹는
  ///   용도가 아니라 자식 <b>둘레</b>를 꾸미는 용도다(종이 그림자·눈금자 따위).
  /// </remarks>
  /// <summary>스크롤 내용 위에 앱이 직접 그리는 이벤트.</summary>
  /// <remarks>
  ///   코드로 람다를 걸 때는 <c>MapEvent</c>(<c>Vcl.ControlEvents.TD2DPaintProc</c>)로 감싸 <c>OnPaintContent</c> 에 건다.
  /// </remarks>
  TScrollBoxPaintEvent = procedure(ASender: TObject; AD2D: TD2DCanvas) of object;

  /// <summary>스크롤박스 배경 이미지 표시 모드.</summary>
  TScrollBgMode = (
    sbmNone,      // 이미지 없음 — 배경색만
    sbmTile,      // 원본 크기로 반복(타일)
    sbmStretch,   // 클라이언트 영역 꽉 채움(비율 무시)
    sbmCenter,    // 원본 크기, 중앙 배치(스케일 없음)
    sbmFit,       // 비율 유지, 영역 안에 전부 보이게
    sbmCover      // 비율 유지, 영역 채움(넘침 크롭)
  );

  /// <summary>스크롤박스 배경 색·이미지·표시모드 그룹 프로퍼티. 값은 소유 박스의 필드/세터에 위임한다.</summary>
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
    /// <summary>배경색. clNone(기본)이면 테마색(Theme('bg'))을 사용합니다.</summary>
    property Color: TColor read GetColor write SetColor;
    /// <summary>배경 이미지 파일 경로(PNG/JPG/BMP/GIF). 빈 문자열이면 이미지 없음.</summary>
    property Image: string read GetImage write SetImage;
    /// <summary>배경 이미지 표시 모드.</summary>
    property Mode: TScrollBgMode read GetMode write SetMode;
  end;

  TControlScrollBar = Vcl.ScrollContent.TControlScrollBar;

  /// <summary>
  ///   테마/다국어 지원 스크롤박스. TScrollControl(D2D) 을 상속하여 windowed 자식 컨트롤을
  ///   담고, 스크롤 시 자식을 오프셋만큼 재배치합니다. 스크롤바는 D2D 오버레이입니다.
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
    /// 스크롤바 띠 배경 — 박스 배경색(clNone 이면 테마색)과 같게 칠한다.
    function  ScrollStripBgColor: TColor; override;
    /// 스크롤 시 자식 컨트롤을 오프셋 변화분만큼 재배치(TScrollControl 훅).
    procedure Scrolled; override;
    { 보이는 곳은 막대를 뺀 자리다 — 끝까지 굴리면 내용의 끝이 막대 옆에 온다 }
    function  ScrollViewportRect: TRect; override;
    function  ScrollBarBoundsRect: TRect; override;
    /// 테마 전환 시 배경 재도색(TCustomControl 훅).
    procedure ThemeChanged; override;
    /// <summary>실제로 칠하는 배경색. <c>Color</c> 가 아니라 BgColor(또는 테마 bg)를 칠하므로
    ///   자식(둥근 모서리 컨트롤)이 코너를 메울 때 이 값을 봐야 한다.</summary>
    function  PaintedBgColor: TColor; override;

    // IAccessibleControl — 범용 스크롤 컨테이너(urPane). 자식은 windowed host 로 자동 노출된다.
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
    /// <summary>자식 컨트롤의 경계로 스크롤 범위를 다시 계산한다. 자식을 배치·이동·추가·제거하거나
    ///   감추고 보이면 스스로 불리므로 따로 부를 일은 거의 없다.</summary>
    procedure UpdateContentSize;
    destructor Destroy; override;
    /// <summary>
    ///   <paramref name="AControl"/>(안쪽 어디에 있든)이 보이게 꼭 필요한 만큼만 굴립니다. 막대의 <c>Margin</c> 만큼 떨어뜨리고,
    ///   보이는 자리보다 큰 컨트롤은 위쪽(왼쪽)을 보입니다. 이 상자 안의 것이 아니면 아무 일도 하지 않습니다.
    /// </summary>
    procedure ScrollInView(AControl: Vcl.Base.Controls.TControl);
  public
    /// <summary>
    ///   자식 <b>바깥</b>으로 두르는 콘텐츠 여백(96DPI 논리 px). 기본 0.
    /// </summary>
    /// <remarks>
    ///   주의: 콘텐츠 크기는 자식의 오른쪽·아래 끝에서 끝난다 — 끝까지 스크롤하면 자식이 창
    ///   가장자리에 딱 붙어, 위·왼쪽에만 여백이 있고 아래·오른쪽에는 없는 모양이 된다.
    ///   종이·캔버스처럼 <b>둘레가 고르게</b> 비어야 하는 내용에서 이 값을 준다.
    /// </remarks>
    property ContentMargin: Integer read GetContentMargin write SetContentMargin default 0;
    /// <summary>델파이 이름의 막대 — <c>VertScrollBar.Position</c> 은 <c>ScrollTop</c> 이다.</summary>
    property HorzScrollBar: TControlScrollBar read FHorzScrollBar;
    property VertScrollBar: TControlScrollBar read FVertScrollBar;
  published
    /// <summary>바탕색. 정하지 않으면 테마의 것이고 폼 파일에 적히지 않는다. <c>clDefault</c> 는 되돌린다.</summary>
    /// <remarks><c>Style</c>·CSS 와의 차례는 <see cref="TCustomControl.ChosenBackground"/> 에 있다.</remarks>
    property Color;
    { 델파이 모양의 휠 이벤트 — 올리지 않으면 폼 파일이 바닥(TControl)의 OnMouseWheel 을 찾는다.
      OnMouseWheel 이 처리하지 않은 한 칸마다 OnMouseWheelDown·OnMouseWheelUp 이 오고, 거기서도 처리하지 않으면 굴린다. }
    property OnMouseWheel;
    property OnMouseWheelDown;
    property OnMouseWheelUp;
    /// <summary>
    ///   배경을 칠한 뒤·자식을 그리기 전에 부르는 콜백. 디자이너에서 지정할 수 있습니다.
    /// </summary>
    /// <remarks>
    ///   주의: 자식이 제 창으로 덮으므로 자식 <b>둘레</b>를 꾸미는 데 쓴다.
    ///   주의: public 에 있어 <b>문서와 어긋나 있었습니다</b> — 디자이너에 나오지도,
    ///   <c>.dfm</c> 으로 흐르지도 않았습니다.
    /// </remarks>
    property OnPaintContent: TScrollBoxPaintEvent read FOnPaintContent write FOnPaintContent;
    /// <summary>
    ///   자식의 자리로 스크롤 범위를 스스로 정할지. 기본 True. False 면 넘치는 자식이 있어도 굴리지 않고,
    ///   <c>VertScrollBar.Range</c>·<c>HorzScrollBar.Range</c> 로 정한 범위만 굴린다.
    /// </summary>
    /// <remarks>델파이는 <c>Range</c> 를 코드로 쓰면 이 값을 끄지만 여기서는 그대로 둔다 — 자식이 닿지 않는 자리에 남지 않게.</remarks>
    property AutoScroll: Boolean read GetAutoScroll write SetAutoScroll default True;
    /// <summary>배경 색·이미지·표시모드 그룹.</summary>
    property Background: TScrollBackground read FBackground;
    /// <summary>
    ///   VCL <c>TScrollBox</c> 호환 테두리 속성 — <c>Border.Visible</c> 에 매핑됩니다.
    ///   bsNone = 테두리 없음, bsSingle = 표시.
    /// </summary>
    /// <remarks>
    ///   VCL TScrollBox 를 쓰던 폼/프레임을 TScrollBox 로 <b>그대로 교체</b>할 수 있도록
    ///   같은 이름·같은 타입으로 제공합니다(그 DFM 들이 BorderStyle 을 스트리밍한다).
    ///   세부 제어는 <c>Border</c>(색·두께·모서리)를 쓰십시오.
    /// </remarks>
    property BorderStyle: TBorderStyle read GetBorderStyle write SetBorderStyle default bsNone;
    /// <summary>테두리(표시/색/두께/모양/모서리). TBorderedControl 제공.</summary>
    property Border;
    /// <summary>
    ///   True(기본)면 포커스를 가졌거나 트랙 위에 마우스가 있을 때만 스크롤바를 보입니다.
    ///   False 면 내용이 넘칠 때 항상 보입니다.
    /// </summary>
    /// <remarks>
    ///   주의: base 에서는 protected 라 <b>스크롤박스 사용자가 만질 수 없었다</b> — 기본 동작을
    ///   바꿀 방법이 없었다는 뜻이다. 컨테이너인 이 컨트롤에서는 옵션으로 열어 둔다.
    /// </remarks>
    property ScrollBarAutoHide default True;
    /// <summary>
    ///   True 면 스크롤바가 <b>자기 창</b>을 갖고 자리를 차지합니다(자식 컨트롤이 그 위를
    ///   덮지 않습니다). False 면 콘텐츠 위에 오버레이로 그립니다.
    /// </summary>
    /// <remarks>
    ///   자식 컨트롤을 담는 컨테이너의 기본값은 True 입니다 — 자식 창은 부모가 그린 픽셀
    ///   위에 무조건 덧그려지므로, 오버레이 스크롤바는 자식에 가려 보이지 않습니다.
    /// </remarks>
    property ScrollBarWindowed default True;
    /// <summary>어느 축의 스크롤바를 쓸지(없음/세로/가로/양쪽). 기본 세로.</summary>
    property ScrollBarVisible default sbvVertical;
  end;

/// <summary>
///   배경 이미지의 dest 사각형을 계산합니다(Stretch/Center/Fit/Cover).
///   Tile/None 은 호출하지 않습니다. 0폭/0높이 이미지는 빈 사각형을 반환합니다.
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
