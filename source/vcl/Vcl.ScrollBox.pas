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

  /// <summary>
  ///   델파이 <c>TControlScrollBar</c> — 스크롤 상자의 한쪽 막대를 델파이 이름으로 다룬다
  ///   (<c>VertScrollBar.Position</c>). 값을 따로 들지 않고 상자의 스크롤 상태를 그대로 읽고 쓴다.
  /// </summary>
  /// <remarks>
  ///   상자 없이(<c>nil</c>) 만들면 값만 간직한다 — 폼의 <c>HorzScrollBar</c>·<c>VertScrollBar</c> 가 그렇다
  ///   (폼은 스스로 스크롤하지 않는다. 내용을 굴리려면 <c>TScrollBox</c> 를 얹는다).
  /// </remarks>
  TControlScrollBar = class(TPersistent)
  private
    FBox: TScrollBox;
    FVertical: Boolean;
    FTracking: Boolean;
    FSmooth: Boolean;
    FMinRange: Integer;
    FMargin: Integer;
    { 상자가 없을 때 간직하는 값 }
    FHeldPosition: Integer;
    FHeldVisible: Boolean;
    FHeldIncrement: Integer;
    function  GetPosition: Integer;
    procedure SetPosition(AValue: Integer);
    function  GetRange: Integer;
    procedure SetRange(AValue: Integer);
    function  GetVisible: Boolean;
    procedure SetVisible(AValue: Boolean);
    function  GetIncrement: Integer;
    procedure SetIncrement(AValue: Integer);
    procedure SetMargin(AValue: Integer);
  public
    constructor Create(ABox: TScrollBox; AVertical: Boolean);
    /// <summary>다른 막대의 값(범위·위치·보임·한 칸·Tracking·Smooth)을 가져온다.</summary>
    procedure Assign(Source: TPersistent); override;
    /// <summary>막대가 지금 보일 만큼 내용이 넘치는지.</summary>
    function IsScrollBarVisible: Boolean;
    /// <summary>스크롤 위치(px) — 상자의 <c>ScrollTop</c>·<c>ScrollLeft</c>.</summary>
    property Position: Integer read GetPosition write SetPosition;
    /// <summary>
    ///   내용의 크기(px). 읽으면 지금의 크기이고, 쓰면 그 값이 최소 크기가 된다 — 자식이 그보다 멀리 있으면
    ///   자식의 자리까지 넓어진다(델파이는 쓴 값 그대로다).
    /// </summary>
    property Range: Integer read GetRange write SetRange;
    /// <summary>이 방향의 막대를 쓸지 — 상자의 <c>ScrollBarVisible</c>.</summary>
    property Visible: Boolean read GetVisible write SetVisible;
    /// <summary>한 칸의 크기(px) — 상자의 <c>ScrollStep</c>(두 방향이 함께 쓴다).</summary>
    property Increment: Integer read GetIncrement write SetIncrement;
    /// <summary>
    ///   자식의 끝에 더하는 이 방향의 여백(px, 기본 0) — 끝까지 굴렸을 때와 <c>ScrollInView</c> 가 보인 컨트롤 옆에 남는
    ///   빈자리다. 폼의 막대에서는 효과가 없다(폼은 스스로 굴리지 않는다).
    /// </summary>
    /// <remarks>상자의 <c>ContentMargin</c> 은 두 방향에 함께 더하고, 둘을 다 정하면 더해진다.</remarks>
    property Margin: Integer read FMargin write SetMargin default 0;
    /// <summary>값만 보관한다 — 끄는 동안에도 늘 따라 움직인다.</summary>
    property Tracking: Boolean read FTracking write FTracking;
    property Smooth: Boolean read FSmooth write FSmooth;
  end;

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
    FLastOffsetX: Integer;
    FLastOffsetY: Integer;
    FHorzScrollBar: TControlScrollBar;
    FVertScrollBar: TControlScrollBar;
    FContentMargin: Integer;
    FAutoScroll: Boolean;
    FOnPaintContent: TScrollBoxPaintEvent;
    FUpdatingContent: Boolean;
    { 창이 생기기 전에 안쪽 칸이 포커스를 받았다 — 창이 생기면 그 칸을 보인다 }
    FRevealLater: Boolean;
    { 마지막으로 잰 자식들의 오른쪽·아래 끝(오프셋 0 기준, 여백 없이)과 그 끝을 정한 자식.
      주의: 자식 포인터는 <b>비교만</b> 한다 — 이미 해제됐을 수 있다. }
    FExtent: TSize;
    FRightmost: TObject;
    FLowest: TObject;

    procedure ApplyExtent;
    function  CountsAsContent(AChild: Vcl.Base.Controls.TControl): Boolean;
    function  FollowsChildren: Boolean;
    procedure DrawBackgroundImage;
    procedure RevealFocus;
    procedure SetContentMargin(AValue: Integer);
    procedure SetAutoScroll(AValue: Boolean);
    function  GetBorderStyle: TBorderStyle;
    procedure SetBgColor(AValue: TColor);
    procedure SetBgImage(const AValue: string);
    procedure SetBgMode(AValue: TScrollBgMode);
    procedure SetBorderStyle(AValue: TBorderStyle);
  protected
    procedure AdjustClientRect(var ARect: TRect); override;
    procedure AlignControls(AControl: TControl; var ARect: TRect); override;
    /// 정렬하지 않은 자식이 제 자리·크기를 바꾸면 내용 크기를 맞춘다(배치를 거치지 않는 길).
    procedure ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl); override;
    procedure ChildRemoved(AChild: Vcl.Base.Controls.TControl); override;
    procedure DoAfterCreateWnd; override;
    /// <summary>글쇠나 코드로 포커스가 보이지 않는 칸에 가면 따라가 보인다. 마우스로 누른 칸은 그 자리에 둔다.</summary>
    procedure FocusedInside(ATarget: Vcl.Base.Controls.TControl); override;
    procedure Loaded; override;
    /// <summary>자식을 모두 훑어 내용이 어디서 끝나는지 잰다. 자식 하나가 움직였다고 매번 부르지 않는다.</summary>
    procedure MeasureContent; virtual;
    function  PaintsChosenColor: Boolean; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Resize; override;
    /// 스크롤바 띠 배경 — 박스 배경색(clNone 이면 테마색)과 같게 칠한다.
    function  ScrollStripBgColor: TColor; override;
    /// 스크롤 시 자식 컨트롤을 오프셋 변화분만큼 재배치(TScrollControl 훅).
    procedure Scrolled; override;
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
    property ContentMargin: Integer read FContentMargin write SetContentMargin default 0;
    /// <summary>델파이 이름의 막대 — <c>VertScrollBar.Position</c> 은 <c>ScrollTop</c> 이다.</summary>
    property HorzScrollBar: TControlScrollBar read FHorzScrollBar;
    property VertScrollBar: TControlScrollBar read FVertScrollBar;
  published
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
    property AutoScroll: Boolean read FAutoScroll write SetAutoScroll default True;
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

constructor TControlScrollBar.Create(ABox: TScrollBox; AVertical: Boolean);
begin
  inherited Create;

  FBox := ABox;
  FVertical := AVertical;
  FTracking := True;
  FHeldVisible := True;
  FHeldIncrement := 8;
end;

procedure TControlScrollBar.Assign(Source: TPersistent);
begin
  if Source is TControlScrollBar then
  begin
    var LSource := TControlScrollBar(Source);

    Visible := LSource.Visible;
    Range := LSource.Range;
    Position := LSource.Position;
    Increment := LSource.Increment;
    Margin := LSource.Margin;
    FTracking := LSource.FTracking;
    FSmooth := LSource.FSmooth;
  end
  else
  begin
    inherited Assign(Source);
  end;
end;

function TControlScrollBar.GetPosition: Integer;
begin
  if not Assigned(FBox) then
  begin
    Exit(FHeldPosition);
  end;

  Result := if FVertical then FBox.ScrollTop else FBox.ScrollLeft;
end;

procedure TControlScrollBar.SetPosition(AValue: Integer);
begin
  if not Assigned(FBox) then
  begin
    { 범위 안에서만 — 범위가 0 이면 늘 0 이다(델파이도 굴릴 것이 없으면 0 에 머문다). }
    FHeldPosition := EnsureRange(AValue, 0, FMinRange);
    Exit;
  end;

  if FVertical then
  begin
    FBox.ScrollTop := AValue;
  end
  else
  begin
    FBox.ScrollLeft := AValue;
  end;
end;

function TControlScrollBar.GetRange: Integer;
begin
  if not Assigned(FBox) then
  begin
    Exit(FMinRange);
  end;

  Result := if FVertical then FBox.ContentHeight else FBox.ContentWidth;
end;

procedure TControlScrollBar.SetRange(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FMinRange <> AValue then
  begin
    FMinRange := AValue;
    if not Assigned(FBox) then
    begin
      FHeldPosition := Min(FHeldPosition, FMinRange);
    end
    else
    if not (csDestroying in FBox.ComponentState) then
    begin
      FBox.UpdateContentSize;
    end;
  end;
end;

function TControlScrollBar.GetVisible: Boolean;
begin
  if not Assigned(FBox) then
  begin
    Exit(FHeldVisible);
  end;

  var LShown := FBox.ScrollBarVisible;
  Result := (LShown = sbvBoth) or (FVertical and (LShown = sbvVertical)) or (not FVertical and (LShown = sbvHorizontal));
end;

procedure TControlScrollBar.SetVisible(AValue: Boolean);
begin
  if not Assigned(FBox) then
  begin
    FHeldVisible := AValue;
    Exit;
  end;

  if AValue = GetVisible then
  begin
    Exit;
  end;

  var LOtherShown := if FVertical then FBox.HorzScrollBar.Visible else FBox.VertScrollBar.Visible;
  var LVertical := if FVertical then AValue else LOtherShown;
  var LHorizontal := if FVertical then LOtherShown else AValue;

  if LVertical and LHorizontal then
  begin
    FBox.ScrollBarVisible := sbvBoth;
  end
  else
  if LVertical then
  begin
    FBox.ScrollBarVisible := sbvVertical;
  end
  else
  if LHorizontal then
  begin
    FBox.ScrollBarVisible := sbvHorizontal;
  end
  else
  begin
    FBox.ScrollBarVisible := sbvNone;
  end;
end;

function TControlScrollBar.GetIncrement: Integer;
begin
  if not Assigned(FBox) then
  begin
    Exit(FHeldIncrement);
  end;

  Result := FBox.ScrollStep;
end;

procedure TControlScrollBar.SetIncrement(AValue: Integer);
begin
  if not Assigned(FBox) then
  begin
    FHeldIncrement := AValue;
    Exit;
  end;

  FBox.ScrollStep := AValue;
end;

procedure TControlScrollBar.SetMargin(AValue: Integer);
begin
  AValue := Max(0, AValue);
  if FMargin <> AValue then
  begin
    FMargin := AValue;
    if Assigned(FBox) then
    begin
      FBox.UpdateContentSize;
    end;
  end;
end;

function TControlScrollBar.IsScrollBarVisible: Boolean;
begin
  if not Assigned(FBox) then
  begin
    { 값만 든 막대는 화면에 없다 }
    Exit(False);
  end;

  Result := GetVisible and (if FVertical then FBox.MaxScrollTop > 0 else FBox.MaxScrollLeft > 0);
end;

constructor TScrollBox.Create(AOwner: TComponent);
begin
  inherited;

  FHorzScrollBar := TControlScrollBar.Create(Self, False);
  FVertScrollBar := TControlScrollBar.Create(Self, True);

  { windowed 자식을 담는다 — csAcceptsControls 는 WS_EX_CONTROLPARENT 를 좌우한다
    (WS_CLIPCHILDREN 은 베이스 CreateParams 가 무조건 부여). }
  ControlStyle := ControlStyle + [csAcceptsControls];

  FAutoScroll := True;
  FBgColor := clNone;
  FBgMode := sbmNone;
  FLastOffsetX := 0;
  FLastOffsetY := 0;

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

procedure TScrollBox.AdjustClientRect(var ARect: TRect);
begin
  inherited AdjustClientRect(ARect);

  { 자식 배치 영역을 D2D 스크롤바 폭만큼 축소 — 자식이 바 영역을 덮지 않도록(오버레이 바 가시성 확보) }
  if HasVScroll then
  begin
    Dec(ARect.Right, EffectiveScrollBarWidth);
  end;

  if HasHScroll then
  begin
    Dec(ARect.Bottom, EffectiveScrollBarWidth);
  end;

  { 주의: <b>배치 원점을 스크롤 위치만큼 올린다.</b> 이것이 없으면 <c>alTop</c> 같은
    <b>정렬 자식은 스크롤되지 않는다</b> — Scrolled 가 Left/Top 을 밀어 놔도, 그 다음
    Realign 이 클라이언트 top(=0)으로 <b>도로 붙여</b> 버린다. 그래서 스크롤바는 움직이는데
    내용은 제자리이거나 튀는 모양이 된다.
    정렬 자식은 <b>좌표계가 움직여야</b> 따라온다. 이렇게 두면 Realign 이 내는 좌표가
    Scrolled 가 밀어 놓은 좌표와 <b>같아져서</b>, 둘이 싸우지 않고 콘텐츠 크기 계산
    (UpdateContentSize 의 Inc(..., ScrollTop))도 정렬/비정렬 자식에 똑같이 성립한다.
    오프셋 0 이면 아무 변화가 없다 — 스크롤하지 않는 화면에는 영향이 없다. }
  OffsetRect(ARect, -ScrollLeft, -ScrollTop);
end;

procedure TScrollBox.AlignControls(AControl: TControl; var ARect: TRect);
begin
  inherited;

  UpdateContentSize;
end;

function TScrollBox.CountsAsContent(AChild: Vcl.Base.Controls.TControl): Boolean;
begin
  { 스트립은 콘텐츠가 아니다. 포함시키면 오른쪽/아래 끝에 붙어 있는 스트립이 콘텐츠 크기를 매번 키워 스크롤 범위가
    계속 늘어난다. 감춘 자식도 자리를 차지하지 않는다(델파이와 같다 — 디자이너에서는 보이므로 센다). }
  Result := not (AChild is TScrollStrip) and (AChild.Visible or (csDesigning in ComponentState));
end;

function TScrollBox.FollowsChildren: Boolean;
begin
  { 배치를 멈춘 동안(DisableAlign, Scrolled 가 자식을 옮기는 동안)은 EnableAlign 이 부르는 배치가 한 번에 잰다.
    폼을 읽는 동안은 Loaded 가 잰다. }
  Result := (ComponentState * [csLoading, csDestroying] = []) and not FUpdatingContent and not AlignDisabled and
    HandleAllocated;
end;

procedure TScrollBox.ChildBoundsChanged(AChild: Vcl.Base.Controls.TControl);
begin
  inherited;

  if not FollowsChildren or not CountsAsContent(AChild) then
  begin
    Exit;
  end;

  { 자식이 수백 개일 때 하나 움직일 때마다 모두 훑지 않는다: 끝을 정하던 자식이 물러났을 때만 다시 잰다. }
  var LRight := Round(AChild.Left + AChild.Width) + FLastOffsetX;
  var LBottom := Round(AChild.Top + AChild.Height) + FLastOffsetY;
  if ((AChild = FRightmost) and (LRight < FExtent.cx)) or ((AChild = FLowest) and (LBottom < FExtent.cy)) then
  begin
    UpdateContentSize;
    Exit;
  end;

  if (LRight <= FExtent.cx) and (LBottom <= FExtent.cy) then
  begin
    Exit;
  end;

  if LRight > FExtent.cx then
  begin
    FExtent.cx := LRight;
    FRightmost := AChild;
  end;

  if LBottom > FExtent.cy then
  begin
    FExtent.cy := LBottom;
    FLowest := AChild;
  end;

  FUpdatingContent := True;
  try
    ApplyExtent;
  finally
    FUpdatingContent := False;
  end;
end;

procedure TScrollBox.ChildRemoved(AChild: Vcl.Base.Controls.TControl);
begin
  inherited;

  if ((AChild = FRightmost) or (AChild = FLowest)) and FollowsChildren then
  begin
    UpdateContentSize;
  end;
end;

procedure TScrollBox.DoAfterCreateWnd;
begin
  inherited;

  UpdateContentSize;
end;

procedure TScrollBox.FocusedInside(ATarget: Vcl.Base.Controls.TControl);
begin
  inherited;

  if PressedByMouse(ATarget) then
  begin
    Exit;
  end;

  if not HandleAllocated then
  begin
    { 내용의 크기를 아직 모른다 }
    FRevealLater := True;
    Exit;
  end;

  FRevealLater := False;
  RevealInside(ATarget);
end;

procedure TScrollBox.RevealFocus;
begin
  FRevealLater := False;

  var LWindow := WindowControl;
  if not Assigned(LWindow) or not Assigned(LWindow.FocusedControl) then
  begin
    Exit;
  end;

  { 안에 있는 칸인가 }
  var LTarget := LWindow.FocusedControl;
  var LAround := LTarget;
  while Assigned(LAround) and (LAround <> Self) do
  begin
    LAround := LAround.Parent;
  end;

  { 이 상자가 굴러 칸의 자리가 바뀌었으니 바깥 상자들도 다시 본다 }
  while Assigned(LAround) do
  begin
    if LAround is TScrollBox then
    begin
      TScrollBox(LAround).FocusedInside(LTarget);
    end;
    LAround := LAround.Parent;
  end;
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
var
  LDX: Integer;
  LDY: Integer;
begin
  LDX := FLastOffsetX - ScrollLeft;
  LDY := FLastOffsetY - ScrollTop;
  FLastOffsetX := ScrollLeft;
  FLastOffsetY := ScrollTop;

  if (LDX = 0) and (LDY = 0) then
  begin
    Exit;
  end;

  { 콘텐츠가 위로 올라가면 자식 Top 감소(오프셋 변화분을 반전 적용).
    DisableAlign 로 이동 중 재정렬/재진입을 막는다. }
  DisableAlign;
  try
    for var I := 0 to ControlCount - 1 do
    begin
      var LCtrl := Controls[I];
      { 스크롤바 스트립은 뷰포트에 고정된 크롬이다 — 콘텐츠와 함께 움직이면 안 된다. }
      if LCtrl is TScrollStrip then
      begin
        Continue;
      end;

      LCtrl.SetBounds(LCtrl.Left + LDX, LCtrl.Top + LDY, LCtrl.Width, LCtrl.Height);
    end;
  finally
    EnableAlign;
  end;
end;

procedure TScrollBox.SetContentMargin(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FContentMargin = AValue then
  begin
    Exit;
  end;

  FContentMargin := AValue;
  UpdateContentSize;
end;

procedure TScrollBox.SetAutoScroll(AValue: Boolean);
begin
  if FAutoScroll <> AValue then
  begin
    FAutoScroll := AValue;
    UpdateContentSize;
  end;
end;

procedure TScrollBox.ScrollInView(AControl: Vcl.Base.Controls.TControl);

  { 한 방향으로 굴릴 만큼 }
  function Delta(AStart, AEnd, AView: Integer): Integer;
  begin
    Result := if AStart < 0 then AStart else Min(AStart, Max(0, AEnd - AView));
  end;

begin
  if not Assigned(AControl) or (AControl = Self) then
  begin
    Exit;
  end;

  { 막 놓은 자식까지 재고, 위치를 그 범위에 맞춘다 }
  UpdateContentSize;

  var LLeft := AControl.Left;
  var LTop := AControl.Top;
  var LHolder := AControl.Parent;
  while Assigned(LHolder) and (LHolder <> Self) do
  begin
    LLeft := LLeft + LHolder.Left;
    LTop := LTop + LHolder.Top;
    LHolder := LHolder.Parent;
  end;

  if not Assigned(LHolder) then
  begin
    Exit;
  end;

  var LViewWidth := ClientWidth - (if HasVScroll then EffectiveScrollBarWidth else 0);
  var LViewHeight := ClientHeight - (if HasHScroll then EffectiveScrollBarWidth else 0);
  ScrollTop := ScrollTop + Delta(Floor(LTop) - FVertScrollBar.FMargin,
    Ceil(LTop + AControl.Height) + FVertScrollBar.FMargin, LViewHeight);
  ScrollLeft := ScrollLeft + Delta(Floor(LLeft) - FHorzScrollBar.FMargin,
    Ceil(LLeft + AControl.Width) + FHorzScrollBar.FMargin, LViewWidth);
end;

procedure TScrollBox.MeasureContent;
begin
  FExtent := Default(TSize);
  FRightmost := nil;
  FLowest := nil;

  for var I := 0 to ControlCount - 1 do
  begin
    var LCtrl: Vcl.Base.Controls.TControl := Controls[I];
    if not CountsAsContent(LCtrl) then
    begin
      Continue;
    end;

    { 자식은 스크롤 오프셋만큼 이동돼 있으므로 오프셋 0 의 자리로 되돌려 잰다.
      주의: 설계 계약: 자식의 자리는 델파이처럼 <b>지금 보이는 창 좌표</b>다 — 스크롤된 상태에서 자식을 (0, 0) 에 놓으면
      내용의 맨 위가 아니라 지금 보이는 자리의 맨 위에 놓인다. 맨 위에 두려면 -ScrollTop 을 준다. }
    var LRight := Round(LCtrl.Left + LCtrl.Width) + FLastOffsetX;
    var LBottom := Round(LCtrl.Top + LCtrl.Height) + FLastOffsetY;

    if LRight > FExtent.cx then
    begin
      FExtent.cx := LRight;
      FRightmost := LCtrl;
    end;

    if LBottom > FExtent.cy then
    begin
      FExtent.cy := LBottom;
      FLowest := LCtrl;
    end;
  end;
end;

procedure TScrollBox.UpdateContentSize;
begin
  if FUpdatingContent then
  begin
    Exit;
  end;

  if not HandleAllocated or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  FUpdatingContent := True;
  try
    { 뷰포트가 커지면 베이스가 오프셋만 말없이 당겨 놓았을 수 있다 — 자식을 그 자리로 먼저 옮기고 잰다. }
    Scrolled;
    MeasureContent;
    ApplyExtent;
  finally
    FUpdatingContent := False;
  end;

  if FRevealLater then
  begin
    RevealFocus;
  end;
end;

procedure TScrollBox.ApplyExtent;
begin
  var LContentW := FExtent.cx;
  var LContentH := FExtent.cy;

  { 주의: 자식 <b>바깥</b>으로 두를 여백. 콘텐츠 크기는 자식의 오른쪽·아래 끝에서 끝나므로,
    끝까지 스크롤하면 자식이 창 가장자리에 딱 붙는다 — 종이처럼 둘레 여백이 있어야
    하는 내용에서는 위·왼쪽에만 여백이 있고 아래·오른쪽에는 없는 모양이 된다. }
  if Assigned(FRightmost) or Assigned(FLowest) then
  begin
    var LMargin := MulDiv(FContentMargin, CurrentPPI, 96);
    Inc(LContentW, LMargin);
    Inc(LContentH, LMargin);

    if Assigned(FHorzScrollBar) and Assigned(FVertScrollBar) then
    begin
      Inc(LContentW, FHorzScrollBar.FMargin);
      Inc(LContentH, FVertScrollBar.FMargin);
    end;
  end;

  if not FAutoScroll then
  begin
    { 범위는 앱이 정한다(아래의 Range) }
    LContentW := 0;
    LContentH := 0;
  end;

  { 콘텐츠가 뷰포트보다 작으면 클라이언트 크기로 — 스크롤바 숨김 }
  LContentW := Max(LContentW, ClientWidth);
  LContentH := Max(LContentH, ClientHeight);

  { 델파이 이름으로 정한 범위(VertScrollBar.Range)는 내용의 최소 크기다 }
  if Assigned(FHorzScrollBar) and Assigned(FVertScrollBar) then
  begin
    LContentW := Max(LContentW, FHorzScrollBar.FMinRange);
    LContentH := Max(LContentH, FVertScrollBar.FMinRange);
  end;

  SetContentSize(LContentW, LContentH);

  { 콘텐츠 축소/리사이즈로 베이스가 스크롤 오프셋을 클램프했을 수 있다. Scrolled 를 호출해
    자식 위치와 FLastOffsetX/Y 를 클램프된 오프셋에 재조정한다(다음 스크롤 시 델타 어긋나 자식이
    튀는 것을 방지). 오프셋 변화가 없으면 Scrolled 는 즉시 Exit. }
  Scrolled;
  Invalidate;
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
