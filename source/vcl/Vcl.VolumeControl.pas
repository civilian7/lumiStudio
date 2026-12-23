/// <summary>
///   오디오 볼륨 전용 조절기 — 스피커(뮤트 토글) + 트랙 + 값이 한 덩어리다.
/// </summary>
/// <remarks>
///   주의: <b>볼륨에 일반 슬라이더를 쓰지 않는다</b>. 일반 슬라이더는
///   「0~100 사이의 수」를 다루는 물건이라 볼륨이 하는 일 셋을 앱마다 다시 만들게 된다 —
///   ①<b>음소거</b>(별도 체크박스나 버튼으로 흩어진다) ②<b>지금 몇 %인지</b>(눈금·말풍선·
///   라벨 중 뭘 쓸지가 앱마다 갈린다) ③<b>소리 크기라는 뜻</b>(스피커 그림이 없으면 옆
///   라벨을 읽어야 안다). 셋을 한 컨트롤에 담으면 앱은 <c>Volume</c> 과 <c>Muted</c> 만 본다.
///   주의: <b>눈금을 두지 않는다.</b> 값이 오른쪽에 늘 떠 있으므로 눈금자가 할 일이 없고,
///     눈금 값 띠가 빠져 <b>한 줄에 들어간다</b>(33px 짜리가 24px 로 준다).
///   주의: <b>오디오 패키지가 아니라 컨트롤 패키지에 둔다.</b> 소리를 내지 않고 <b>수 하나와
///     껐다 켰다</b>만 다루는 순수 위젯이라, 오디오 쪽에 두면 쓰는 앱이 코덱·장치까지
///     통째로 물어야 한다(옛 <c>SCAudio.VolumeControl</c> 이 그 자리에 있었다).
/// </remarks>
unit Vcl.VolumeControl;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Windows,   { MulDiv · VK_* }
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.ControlEvents,
  Vcl.UIAProvider,
  Vcl.UIAutomation,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>스피커(뮤트) 그림을 어디에 둘지.</summary>
  TVolumeIconPos = (
    /// <summary>트랙 왼쪽(기본). 읽는 순서와 같다.</summary>
    vipLeft,
    /// <summary>그림 없음 — 트랙과 값만.</summary>
    vipNone
  );

  /// <summary>
  ///   오디오 볼륨 조절기. 스피커 그림을 누르면 음소거가 토글되고,
  ///   트랙을 끌거나 방향키로 크기를 바꿉니다.
  /// </summary>
  /// <remarks>
  ///   주의: <b>음소거는 볼륨을 0 으로 만들지 않는다</b> — 껐다 켜면 <b>쓰던 크기로 돌아와야</b>
  ///   한다. 두 값을 따로 두는 이유가 그것이고, 앱은 실제 출력에 곱할 때
  ///   <see cref="EffectiveVolume"/> 을 쓴다.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TVolumeControl = class(TCustomControl, IAccessibleControl)
  private
    FBackColor: TColor;
    FDragging: Boolean;
    FIconPos: TVolumeIconPos;
    FIconSize: Integer;       // 96DPI 논리 px — 그림 크기
    FIconWidth: Integer;      // 96DPI 논리 px — 영역(과녁) 폭
    FMuted: Boolean;
    FMuteHot: Boolean;
    FShowValue: Boolean;
    FThumbSize: Integer;      // 96DPI 논리 px
    /// <summary>값 글자 자리의 폭(디바이스 px). <c>Paint</c> 가 <b>재서</b> 채운다. 0 이면 아직.</summary>
    FValueW: Integer;
    FValueFormat: string;
    FVolume: Integer;

    FOnChange: TNotifyEvent;
    FOnMuteChange: TNotifyEvent;

    /// <summary>스피커 그림이 차지하는 자리(디바이스 px). 없으면 빈 사각형.</summary>
    function  IconRect: TRect;
    /// <summary>값 글자가 차지하는 자리(디바이스 px). 없으면 빈 사각형.</summary>
    function  ValueRect: TRect;
    /// <summary>그림·값을 뺀 <b>트랙 영역</b>. 그리기·히트테스트가 모두 이걸 쓴다.</summary>
    /// <remarks>
    ///   주의: <b>한 곳에서만 계산한다</b> — 그리는 자리와 잡히는 자리가 갈리면 「눌렀는데
    ///   엉뚱한 값이 된다」가 되고, 어긋남이 작아 한동안 안 보인다.
    /// </remarks>
    function  TrackRect: TRect;
    /// <summary>썸 반지름(디바이스 px).</summary>
    function  ThumbRadius: Integer;
    /// <summary>가로 좌표를 볼륨 값으로 옮깁니다.</summary>
    function  VolumeFromX(AX: Integer): Integer;
    /// <summary>현재 볼륨의 썸 중심 x(디바이스 px).</summary>
    function  ThumbCenterX: Integer;
    /// <summary>표시할 값 문자열(<see cref="ValueFormat"/> 적용).</summary>
    function  ValueText: string;
    procedure DrawSpeaker(const ARect: TRect; AColor: TColor);
    procedure SetBackColor(AValue: TColor);
    procedure SetIconPos(AValue: TVolumeIconPos);
    procedure SetIconSize(AValue: Integer);
    procedure SetIconWidth(AValue: Integer);
    procedure SetMuted(AValue: Boolean);
    procedure SetShowValue(AValue: Boolean);
    procedure SetThumbSize(AValue: Integer);
    procedure SetValueFormat(const AValue: string);
    procedure SetVolume(AValue: Integer);
    /// <summary>사용자 조작(끌기·키)으로 크기를 바꿉니다. 음소거 중이면 음소거를 풉니다.</summary>
    /// <remarks>
    ///   주의: <b>코드가 <c>Volume</c> 에 대입할 때는 풀지 않는다</b> — 설정을 복원하면서 크기와
    ///   음소거를 차례로 넣는 쪽이 있다(순서에 따라 음소거가 사라진다). 사람이 크기를 만졌을 때만
    ///   「소리를 듣겠다」는 뜻이다.
    /// </remarks>
    procedure SetVolumeByUser(AValue: Integer);
    function  IsValueFormatStored: Boolean;
  protected
    procedure DoChange; virtual;
    procedure DoMuteChange; virtual;
    procedure DoEnter; override;
    procedure DoExit; override;
    /// <summary>화살표 키를 <b>이 컨트롤이</b> 받는다.</summary>
    /// <remarks>
    ///   주의: <b>이것이 없으면 <c>KeyDown</c> 이 아예 불리지 않는다</b>.
    ///   <c>WM_GETDLGCODE</c> 에 아무 것도
    ///   싣지 않으면 폼의 <c>IsDialogMessage</c> 가 화살표를 <b>다음 컨트롤로 옮기는 키</b>
    ///   로 가져가 버린다 — 값 조절 코드는 멀쩡한데 <b>키가 거기까지 오지 않는다</b>.
    ///   주의: <c>DLGC_WANTALLKEYS</c> 는 쓰지 않는다 — Tab 까지 삼켜 <b>탭 이동이 막힌다</b>.
    ///     <c>Home</c>·<c>End</c>·<c>Space</c> 는 폼이 가로채지 않으므로 그대로 온다.
    /// </remarks>
    function  WantKeyDlgCode: Word; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CancelPointerTracking; override;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    { IAccessibleControl — 볼륨은 「범위 값」이고 음소거는 「토글」이라 둘 다 내준다. }
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    procedure UIAElementToggle(const AId: Integer);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>음소거를 켜고 끕니다.</summary>
    procedure ToggleMute;
    /// <summary>
    ///   실제 출력에 곱할 크기(0.0~1.0). 음소거면 <c>0</c> 입니다.
    /// </summary>
    /// <remarks>
    ///   주의: 앱은 <see cref="Volume"/> 이 아니라 <b>이 값</b>을 쓴다 — <c>Volume</c> 은 음소거
    ///   중에도 <b>쓰던 크기를 그대로 들고 있다</b>(껐다 켜면 돌아와야 하므로).
    /// </remarks>
    function  EffectiveVolume: Single;

  published
    /// <summary>배경색. 기본 <c>clDefault</c> — 스타일의 배경, 없으면 부모 색을 칠합니다.</summary>
    /// <remarks><c>clDefault</c>·<c>clNone</c> 이 아닌 색을 주면 스타일보다 이 색이 이깁니다.</remarks>
    property BackColor: TColor read FBackColor write SetBackColor default clDefault;
    /// <summary>볼륨(0~100). 기본 100.</summary>
    /// <remarks>
    ///   주의: <b>음소거와 별개다</b> — 음소거를 켜도 이 값은 안 변한다.
    ///   실제 출력 크기는 <see cref="EffectiveVolume"/> 이다.
    /// </remarks>
    property Volume: Integer read FVolume write SetVolume default 100;
    /// <summary>음소거 여부. 기본 <c>False</c>.</summary>
    property Muted: Boolean read FMuted write SetMuted default False;
    /// <summary>스피커 그림의 자리. 기본 <c>vipLeft</c>.</summary>
    property IconPos: TVolumeIconPos read FIconPos write SetIconPos default vipLeft;
    /// <summary>스피커 그림 영역의 폭(96DPI 논리 px). 기본 22.</summary>
    /// <remarks>주의: 이것은 <b>누르는 과녁</b>이다 — 그림 크기는 <see cref="IconSize"/> 다.</remarks>
    property IconWidth: Integer read FIconWidth write SetIconWidth default 22;
    /// <summary>스피커 <b>그림</b>의 크기(96DPI 논리 px). 기본 16.</summary>
    /// <remarks>
    ///   주의: <see cref="IconWidth"/>(과녁)와 따로 둔다 — 과녁을 넓혀도 그림은 그대로여야
    ///   옆의 트랙·값과 무게가 맞는다.
    ///   주의: 영역보다 크게 주면 영역에 맞춰 줄어든다(잘리지 않는다).
    /// </remarks>
    property IconSize: Integer read FIconSize write SetIconSize default 16;
    /// <summary>오른쪽에 값을 표시할지. 기본 <c>True</c>.</summary>
    /// <remarks>
    ///   주의: <b>끄면 지금 크기를 알 길이 없다</b> — 눈금이 없기 때문이다. 자리가 정말
    ///   모자랄 때만 끈다.
    /// </remarks>
    property ShowValue: Boolean read FShowValue write SetShowValue default True;
    /// <summary>값 표시 서식. 기본 <c>'%d%%'</c>.</summary>
    property ValueFormat: string read FValueFormat write SetValueFormat stored IsValueFormatStored;
    /// <summary>썸(손잡이) 지름(96DPI 논리 px). 기본 14.</summary>
    /// <remarks>
    ///   주의: <b>일반 슬라이더(<c>TSlider.ThumbSize</c>)보다 크게 잡았다</b> — 눈금이 없어
    ///   <b>썸이 유일한 손잡이</b>이고 트랙이 4px 뿐이라, 작으면 잡을 곳이 안 보인다.
    ///   주의: <b>트랙 여백이 여기에 딸려 온다</b> — 썸이 커지면 양 끝을 그만큼 더 비운다.
    ///     0 이하를 주면 기본값으로 돌아간다(자리 계산이 무너지지 않게).
    ///   주의: <b>컨트롤 높이가 이것보다 커야 한다</b>: 썸 + 포커스 링 2 × 2 가 들어갈 자리가
    ///     없으면 링이 잘린다(기본 14 는 높이 24 를 전제한다).
    /// </remarks>
    property ThumbSize: Integer read FThumbSize write SetThumbSize default 14;
    /// <summary>볼륨이 바뀔 때.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>음소거가 바뀔 때.</summary>
    property OnMuteChange: TNotifyEvent read FOnMuteChange write FOnMuteChange;

    property Align;
    property Anchors;
    property Constraints;
    property Enabled;
    property Font;
    property ParentFont;
    property ParentShowHint;
    property PopupMenu;
    property ShowHint;
    property TabOrder;
    property TabStop;
    { 주의: 그룹 상자 위에 얹히므로 투명이 필요하다 — 없으면 제 배경색으로 네모가 뜬다. }
    property Transparent;
    property Visible;
    property OnEnter;
    property OnExit;
    property OnKeyDown;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Vcl.Themes,
  Vcl.Style,
  Vcl.Canvas;   { DashStroke — 포커스 점선 }
{$ENDREGION}

const
  { 96DPI 논리 px. 쓸 때 현재 배율로 올린다. }
  VOL_TRACK_H   = 4;    { 트랙 두께 }
  { 썸 지름의 <b>기본값</b>(프로퍼티 <c>ThumbSize</c> 로 바꾼다).
    주의: <b>일반 슬라이더보다 크다</b>(그쪽은 10) — 눈금이 없어 <b>썸이 유일한 손잡이</b>이고,
      트랙이 4px 뿐이라 작으면 잡을 곳이 안 보인다.
    주의: 높이 24 안에 링까지 들어가야 한다: 14 + 링 2 × 2 = 18. }
  VOL_THUMB_D   = 14;
  VOL_RING_W    = 2;    { 썸 테두리·포커스 링 }
  VOL_GAP       = 6;    { 그림·트랙·값 사이 }
  { 스피커 그림의 <b>기본</b> 크기(프로퍼티 <c>IconSize</c> 로 바꾼다).
    주의: <b>영역(<c>IconWidth</c>)보다 작다</b> — 영역은 <b>누르는 과녁</b>이라 넉넉해야 하고,
      그림은 옆의 트랙·값과 무게가 맞아야 한다. 둘을 같은 값으로 묶으면 과녁을 넓히는
      순간 그림이 같이 커져 이 줄에서 혼자 큼직해진다. }
  VOL_GLYPH     = 16;
  VOL_VALUE_W   = 34;   { 값 글자 자리(「100%」가 들어갈 폭) }
  VOL_MIN_H     = 20;

  VOL_MIN = 0;
  VOL_MAX = 100;

{$REGION 'TVolumeControl'}

function TVolumeControl.IsValueFormatStored: Boolean;
begin
  Result := StoredUnlessDefault(Self, FValueFormat = '%d%%');
end;

constructor TVolumeControl.Create(AOwner: TComponent);
begin
  inherited;

  TabStop := True;
  FBackColor := clDefault;
  FVolume := 100;
  FIconPos := vipLeft;
  FIconWidth := 22;
  FIconSize := VOL_GLYPH;
  FShowValue := True;
  FValueFormat := '%d%%';
  FThumbSize := VOL_THUMB_D;

  Width := 200;
  Height := 24;
end;

function TVolumeControl.EffectiveVolume: Single;
begin
  if FMuted then
  begin
    Exit(0);
  end;

  Result := FVolume / VOL_MAX;
end;

procedure TVolumeControl.ToggleMute;
begin
  Muted := not FMuted;
end;

{$REGION '자리 계산'}

function TVolumeControl.IconRect: TRect;
begin
  if FIconPos = vipNone then
  begin
    Exit(TRect.Empty);
  end;

  var LW := MulDiv(FIconWidth, FCurrentPPI, 96);
  Result := Rect(0, 0, LW, Height);
end;

function TVolumeControl.ValueRect: TRect;
begin
  if not FShowValue then
  begin
    Exit(TRect.Empty);
  end;

  { 주의: <b>어림하지 말고 잰 값을 쓴다</b> — 상수 34px 로 두면 「100%」가 <b>「10…」로
    잘린다</b>. 글꼴·배율·서식(<c>ValueFormat</c>)이 다 다른데 한 숫자로
    맞을 리가 없다. 아직 한 번도 안 그렸으면 그 상수를 폴백으로 쓴다. }
  var LW := FValueW;
  if LW <= 0 then
  begin
    LW := MulDiv(VOL_VALUE_W, FCurrentPPI, 96);
  end;

  Result := Rect(Width - LW, 0, Width, Height);
end;

function TVolumeControl.ThumbRadius: Integer;
begin
  Result := MulDiv(FThumbSize, FCurrentPPI, 96) div 2;
end;

function TVolumeControl.TrackRect: TRect;
begin
  var LGap := MulDiv(VOL_GAP, FCurrentPPI, 96);

  var LLeft := 0;
  var LIcon := IconRect;
  if not LIcon.IsEmpty then
  begin
    LLeft := LIcon.Right + LGap;
  end;

  var LRight := Width;
  var LValue := ValueRect;
  if not LValue.IsEmpty then
  begin
    LRight := LValue.Left - LGap;
  end;

  { 주의: 썸이 양 끝에서 잘리지 않게 <b>반지름 + 링</b>만큼 비운다 — 비우지 않으면 0 과 100
    에서 노브의 절반이 컨트롤 밖으로 나간다(TSlider 가 같은 이유로 TrackMargin 을 둔다). }
  var LMargin := ThumbRadius + MulDiv(VOL_RING_W, FCurrentPPI, 96);
  Inc(LLeft, LMargin);
  Dec(LRight, LMargin);

  if LRight < LLeft then
  begin
    LRight := LLeft;
  end;

  var LH := MulDiv(VOL_TRACK_H, FCurrentPPI, 96);
  var LTop := (Height - LH) div 2;
  Result := Rect(LLeft, LTop, LRight, LTop + LH);
end;

function TVolumeControl.ThumbCenterX: Integer;
begin
  var LTrack := TrackRect;
  Result := LTrack.Left + MulDiv(FVolume - VOL_MIN, LTrack.Width, VOL_MAX - VOL_MIN);
end;

function TVolumeControl.VolumeFromX(AX: Integer): Integer;
begin
  var LTrack := TrackRect;
  if LTrack.Width <= 0 then
  begin
    Exit(FVolume);
  end;

  Result := EnsureRange(
    VOL_MIN + MulDiv(AX - LTrack.Left, VOL_MAX - VOL_MIN, LTrack.Width), VOL_MIN, VOL_MAX);
end;

function TVolumeControl.ValueText: string;
begin
  { 서식이 인자와 안 맞아도 컨트롤이 죽으면 안 된다 — 실패하면 기본 형태로 보여 준다. }
  try
    Result := Format(FValueFormat, [FVolume]);
  except
    Result := IntToStr(FVolume);
  end;
end;

{$ENDREGION}

{$REGION '프로퍼티'}

procedure TVolumeControl.SetVolume(AValue: Integer);
begin
  var LNew := EnsureRange(AValue, VOL_MIN, VOL_MAX);
  if FVolume <> LNew then
  begin
    var LOld := FVolume;
    FVolume := LNew;
    Invalidate;
    { 주의: 키·끌기로 바뀌어도 포커스는 그대로라, 알리지 않으면 스크린리더가 모른다. }
    NotifyUIAProperty(UIA_RangeValueValuePropertyId, LOld, FVolume);
    DoChange;
  end;
end;

procedure TVolumeControl.SetVolumeByUser(AValue: Integer);
begin
  Volume := AValue;
  if FMuted then
  begin
    Muted := False;
  end;
end;

procedure TVolumeControl.SetMuted(AValue: Boolean);
begin
  if FMuted <> AValue then
  begin
    var LOld := Ord(UIAToggleState);
    FMuted := AValue;
    Invalidate;
    NotifyUIAProperty(UIA_ToggleToggleStatePropertyId, LOld, Ord(UIAToggleState));
    DoMuteChange;
  end;
end;

procedure TVolumeControl.SetBackColor(AValue: TColor);
begin
  if FBackColor <> AValue then
  begin
    FBackColor := AValue;
    Invalidate;
  end;
end;

procedure TVolumeControl.SetIconPos(AValue: TVolumeIconPos);
begin
  if FIconPos <> AValue then
  begin
    FIconPos := AValue;
    Invalidate;
  end;
end;

procedure TVolumeControl.SetIconSize(AValue: Integer);
begin
  var LNew := AValue;
  if LNew <= 0 then
  begin
    LNew := VOL_GLYPH;
  end;

  if FIconSize <> LNew then
  begin
    FIconSize := LNew;
    Invalidate;
  end;
end;

procedure TVolumeControl.SetIconWidth(AValue: Integer);
begin
  if FIconWidth <> AValue then
  begin
    FIconWidth := AValue;
    Invalidate;
  end;
end;

procedure TVolumeControl.SetShowValue(AValue: Boolean);
begin
  if FShowValue <> AValue then
  begin
    FShowValue := AValue;
    Invalidate;
  end;
end;

procedure TVolumeControl.SetThumbSize(AValue: Integer);
begin
  var LNew := AValue;
  if LNew <= 0 then
  begin
    LNew := VOL_THUMB_D;
  end;

  if FThumbSize <> LNew then
  begin
    FThumbSize := LNew;
    Invalidate;
  end;
end;

procedure TVolumeControl.SetValueFormat(const AValue: string);
begin
  if FValueFormat <> AValue then
  begin
    FValueFormat := AValue;
    Invalidate;
  end;
end;

procedure TVolumeControl.DoChange;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TVolumeControl.DoMuteChange;
begin
  if Assigned(FOnMuteChange) then
  begin
    FOnMuteChange(Self);
  end;
end;

{$ENDREGION}

{$REGION '입력'}

procedure TVolumeControl.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if (AButton <> mbLeft) or not Enabled then
  begin
    Exit;
  end;

  if CanFocus and not Focused then
  begin
    SetFocus;
  end;

  { 스피커를 누르면 음소거다 — 트랙까지 가지 않는다. }
  if IconRect.Contains(Point(AX, AY)) then
  begin
    ToggleMute;

    Exit;
  end;

  FDragging := True;
  SetVolumeByUser(VolumeFromX(AX));
end;

procedure TVolumeControl.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if FDragging then
  begin
    Volume := VolumeFromX(AX);

    Exit;
  end;

  var LHot := IconRect.Contains(Point(AX, AY));
  if FMuteHot <> LHot then
  begin
    FMuteHot := LHot;
    Invalidate;
  end;
end;

procedure TVolumeControl.CancelPointerTracking;
begin
  inherited;

  { 주의: 끄는 중 캡처를 잃으면(Alt+Tab, 처리기가 띄운 대화상자) 떼기가 오지 않는다 — 두면 버튼 없이 지나가기만 해도
    볼륨이 커서를 따라 바뀌고 OnChange 가 이어진다. }
  if FDragging then
  begin
    FDragging := False;
    Invalidate;
  end;
end;

procedure TVolumeControl.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if FDragging then
  begin
    FDragging := False;
    Invalidate;
  end;

  inherited;
end;

procedure TVolumeControl.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FMuteHot then
  begin
    FMuteHot := False;
    Invalidate;
  end;
end;

function TVolumeControl.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TVolumeControl.KeyDown(var Key: Word; Shift: TShiftState);
begin
  inherited;

  case Key of
    VK_LEFT, VK_DOWN:
      begin
        SetVolumeByUser(FVolume - 1);
        Key := 0;
      end;

    VK_RIGHT, VK_UP:
      begin
        SetVolumeByUser(FVolume + 1);
        Key := 0;
      end;

    VK_PRIOR:
      begin
        SetVolumeByUser(FVolume + 10);
        Key := 0;
      end;

    VK_NEXT:
      begin
        SetVolumeByUser(FVolume - 10);
        Key := 0;
      end;

    VK_HOME:
      begin
        SetVolumeByUser(VOL_MIN);
        Key := 0;
      end;

    VK_END:
      begin
        SetVolumeByUser(VOL_MAX);
        Key := 0;
      end;

    { 주의: <b>Space 와 M 으로 음소거</b> — 키보드만 쓰는 사람에게도 스피커 그림을 누를 길이
      있어야 한다. M 은 미디어 플레이어들의 관행이다. }
    VK_SPACE, Ord('M'):
      begin
        ToggleMute;
        Key := 0;
      end;
  end;
end;

procedure TVolumeControl.DoEnter;
begin
  inherited;

  Invalidate;
end;

procedure TVolumeControl.DoExit;
begin
  inherited;

  Invalidate;
end;

{$ENDREGION}

{$REGION '그리기'}

{ 스피커 — 본체(사각+콘)와 음파 호. 음파 개수가 <b>지금 크기</b>를 말한다.

  주의: <b>글리프를 SVG 로 두지 않는다</b> — 레지스트리(<c>SvgIcons</c>)에 스피커가 없고,
    있더라도 음파 개수를 볼륨에 따라 바꿔야 해서 그림 하나로는 안 된다.
  주의: 좌표는 <b>16x16 기준</b>으로 잡고 실제 상자 크기에 비례시킨다. }
procedure TVolumeControl.DrawSpeaker(const ARect: TRect; AColor: TColor);
begin
  { 주의: <b>그림 크기는 영역이 아니라 <c>IconSize</c> 가 정한다</b> — 다만 영역을 넘지는
    않는다(넘치면 잘린다). }
  var LSize := Min(MulDiv(FIconSize, FCurrentPPI, 96), Min(ARect.Width, ARect.Height));
  if LSize <= 0 then
  begin
    Exit;
  end;

  var LCX := (ARect.Left + ARect.Right) div 2;
  var LCY := (ARect.Top + ARect.Bottom) div 2;

  { 16 기준 좌표를 실제 크기로 옮긴 값들. 주의: 중첩 함수로 두면 인라인 변수 뒤에 올 수 없어
    (선언부는 begin 앞이다) 미리 재어 둔다. }
  var LU1 := MulDiv(1, LSize, 16);
  var LU2 := MulDiv(2, LSize, 16);
  var LU4 := MulDiv(4, LSize, 16);
  var LU5 := MulDiv(5, LSize, 16);
  var LU7 := MulDiv(7, LSize, 16);

  { 본체 — 왼쪽 사각과 오른쪽 콘을 한 폴리곤으로 낸다(둘로 그리면 이음매가 보인다). }
  D2D.FillPolygon([
    TPoint.Create(LCX - LU7, LCY - LU2),
    TPoint.Create(LCX - LU4, LCY - LU2),
    TPoint.Create(LCX - LU1, LCY - LU5),
    TPoint.Create(LCX - LU1, LCY + LU5),
    TPoint.Create(LCX - LU4, LCY + LU2),
    TPoint.Create(LCX - LU7, LCY + LU2)], AColor);

  { 주의: <b>선을 얇게</b> 한다. 음파는 반지름이 4~10px 밖에 안 되는 호라, 두께가 2px 만
    돼도 호가 <b>제 굵기에 묻혀 닫힌 원처럼</b> 보인다. 그림 크기에 비례시켜 배율이 올라가도 같은 인상이 되게 한다. }
  var LW := Max(1.0, LSize / 14);

  if FMuted then
  begin
    { 음소거 — 음파 자리에 X. 주의: 음파를 <b>지우는</b> 것이 아니라 <b>가로막는</b> 그림이라야
      「소리가 안 난다」로 읽힌다. }
    var LX := LCX + LU2;
    var LR := MulDiv(3, LSize, 16);
    D2D.DrawLine(LX - LR, LCY - LR, LX + LR, LCY + LR, AColor, 1.0, LW);
    D2D.DrawLine(LX + LR, LCY - LR, LX - LR, LCY + LR, AColor, 1.0, LW);

    Exit;
  end;

  { 음파 — 볼륨이 클수록 호가 는다. 0 이면 하나도 없다(꺼진 것과 구분되게 X 는 안 그린다). }
  var LArcs := 0;
  if FVolume > 0 then
  begin
    LArcs := 1;
  end;

  if FVolume >= 34 then
  begin
    LArcs := 2;
  end;

  if FVolume >= 67 then
  begin
    LArcs := 3;
  end;

  { 콘 끝에서 오른쪽으로 퍼지는 호 — -55°~+55° 를 연다.
    주의: <b>사이를 넉넉히 벌린다</b>: 반지름 차이가 선 두께의 두 배는 돼야 세 겹이 세 겹으로
      보인다. 붙으면 그냥 두꺼운 호 하나가 된다. }
  for var I := 1 to LArcs do
  begin
    D2D.DrawArc(LCX - LU1, LCY, MulDiv(2 + I * 3, LSize, 16) / 1.0,
      -55, 110, AColor, 1.0, LW);
  end;
end;

procedure TVolumeControl.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end
  else
  if FDragging then
  begin
    LState := ssPressed;
  end
  else
  if Focused then
  begin
    LState := ssFocus;
  end;

  var LStyle := ResolvedStyle(LState);
  StyleApplyFont(LStyle);

  { 주의: 값 자리는 <b>가장 긴 값</b>으로 잡는다 — 지금 값으로 재면 99% → 100% 에서 자리가
    넓어지면서 <b>트랙이 그만큼 짧아져 썸이 뒤로 밀린다</b>. 끄는 중에 그러면 손을 안
    움직였는데 값이 되돌아가는 것처럼 보인다. }
  if FShowValue then
  begin
    { 서식이 인자와 안 맞으면 그릴 때마다 예외가 나 컨트롤이 통째로 빈다 — ValueText 와 같이 기본 형태로 물러선다. }
    var LLongest: string;
    try
      LLongest := Format(FValueFormat, [VOL_MAX]);
    except
      LLongest := IntToStr(VOL_MAX);
    end;

    var LNeed := D2D.TextWidth(LLongest) + MulDiv(2, FCurrentPPI, 96);
    if FValueW <> LNeed then
    begin
      FValueW := LNeed;
    end;
  end;

  { 배경 — BackColor 를 주었으면 그것, 아니면 스타일, 그것도 없으면 부모 색. }
  var LBg: TColor;
  if (FBackColor <> clDefault) and (FBackColor <> clNone) then
  begin
    D2D.FillRect(Rect(0, 0, Width, Height), FBackColor);
  end
  else
  if ResolveStyleColor(LStyle.Bg, clNone, LBg) then
  begin
    D2D.FillRect(Rect(0, 0, Width, Height), LBg);
  end
  else
  begin
    D2D.Clear(ParentBgColor);
  end;

  { 색 — 음소거·비활성이면 한 단계 죽인다. }
  var LAccent := Theme('accent');
  var LTrackCol := Theme('border');
  var LFg := Theme('text');

  if FMuted or not Enabled then
  begin
    LAccent := Theme('text.disabled');
    LFg := Theme('text.disabled');
  end;

  var LTrack := TrackRect;
  var LRadius := LTrack.Height div 2;

  { 트랙과 채움 }
  D2D.FillRoundRect(LTrack, LRadius, LTrackCol);

  var LCX := ThumbCenterX;
  if LCX > LTrack.Left then
  begin
    D2D.FillRoundRect(Rect(LTrack.Left, LTrack.Top, LCX, LTrack.Bottom), LRadius, LAccent);
  end;

  { 썸 — 채움 위에 얹는다. }
  var LR := ThumbRadius;
  var LCY := (LTrack.Top + LTrack.Bottom) div 2;
  var LRingW := MulDiv(VOL_RING_W, FCurrentPPI, 96);

  D2D.FillCircle(LCX, LCY, LR, LAccent);
  D2D.FillCircle(LCX, LCY, LR - Max(1, LRingW div 2), Theme('bg'));

  { 스피커 }
  var LIcon := IconRect;
  if not LIcon.IsEmpty then
  begin
    var LIconCol := LFg;
    if FMuteHot and Enabled then
    begin
      LIconCol := Theme('accent');
    end;

    DrawSpeaker(LIcon, LIconCol);
  end;

  { 값 }
  var LValue := ValueRect;
  if not LValue.IsEmpty then
  begin
    { 주의: <b>패딩 0 · 말줄임 끔.</b> <c>DrawTextRect</c> 의 <b>기본 패딩이 4</b> 인데 그것이
      <b>좌우 양쪽</b>에 먹어 8px 이 사라진다 — 자리를 재서 잡아 놓고도 「100%」가
      <b>「10…」로 잘린다</b>. 자리는 이미 우리가 <see cref="FValueW"/> 로
      정확히 잡았으므로 여기서 또 깎으면 안 된다. }
    D2D.DrawTextRect(LValue, ValueText, taRightJustify, LFg, 1.0, 0, False);
  end;

  { 주의: <b>포커스는 트랙+썸을 <u>두르는 점선</u>으로 알린다</b>.
    키보드만 쓰는 사람이 지금 어느 컨트롤에 서 있는지 보여야 한다.
    주의: <b>썸이 양 끝에 있을 때의 반원까지</b> 감싼다 — 좌우를 트랙 끝에서 썸 반지름만큼
      넓힌다. 위아래도 썸 반지름이라, 캡슐 모양이 트랙과 썸을 함께 두른다.
    주의: <b>맨 마지막에 그린다</b> — 트랙·채움·썸 위에 얹혀 무엇에도 가리지 않는다.
    주의: <b>값·아이콘은 감싸지 않는다</b> — 그것은 이 컨트롤의 표시일 뿐 조작 대상이 아니다. }
  if Focused and Enabled then
  begin
    var LPad := MulDiv(2, FCurrentPPI, 96);
    var LFocus := Rect(LTrack.Left - LR - LPad, LCY - LR - LPad,
      LTrack.Right + LR + LPad, LCY + LR + LPad);
    var LFR := (LFocus.Bottom - LFocus.Top) div 2;
    D2D.DrawRoundRectOutlineEx(LFocus, LFR, Theme('accent'), DashStroke([1, 1]), 0.9, 1.0);
  end;
end;

{$ENDREGION}

{$REGION 'IAccessibleControl'}

function TVolumeControl.UIARole: TUIARole;
begin
  Result := urSlider;
end;

function TVolumeControl.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := '볼륨';
  end;
end;

function TVolumeControl.UIAValue: string;
begin
  Result := ValueText;
  if FMuted then
  begin
    Result := Result + ' (음소거)';
  end;
end;

function TVolumeControl.UIAPatterns: TUIAPatterns;
begin
  Result := [upRangeValue, upToggle];
end;

function TVolumeControl.UIARange: TUIARange;
begin
  Result.Min := VOL_MIN;
  Result.Max := VOL_MAX;
  Result.Value := FVolume;
  Result.SmallChange := 1;
  Result.LargeChange := 10;
  Result.ReadOnly := not Enabled;
end;

procedure TVolumeControl.UIARangeSetValue(const AValue: Double);
begin
  Volume := Round(AValue);
end;

function TVolumeControl.UIAToggleState: TUIAToggle;
begin
  if FMuted then
  begin
    Result := utOn;

    Exit;
  end;

  Result := utOff;
end;

procedure TVolumeControl.UIAToggle;
begin
  ToggleMute;
end;

function TVolumeControl.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TVolumeControl.UIAInvoke;
begin
  // Invoke 패턴 미지원 — 무동작.
end;

function TVolumeControl.UIAReadOnly: Boolean;
begin
  Result := not Enabled;
end;

{ 「85%」처럼 읽은 문자열을 그대로 되쓰는 경로. 숫자만 뽑아 쓴다.

  주의: <b>알아들을 수 없으면 아무것도 하지 않는다</b> — 0 으로 떨어뜨리면 자동화가
    엉뚱한 값을 넣고도 성공한 줄 안다. }
procedure TVolumeControl.UIASetValue(const AValue: string);
begin
  var LDigits := '';
  for var I := 1 to Length(AValue) do
  begin
    if CharInSet(AValue[I], ['0'..'9']) then
    begin
      LDigits := LDigits + AValue[I];
    end;
  end;

  if LDigits = '' then
  begin
    Exit;
  end;

  Volume := StrToIntDef(LDigits, FVolume);
end;

function TVolumeControl.UIAElements: TUIAElements;
begin
  { 단일요소 — 스피커는 별도 프래그먼트로 내지 않는다. 음소거는 <b>Toggle 패턴</b>으로
    이미 컨트롤 자신이 내주므로, 요소를 하나 더 두면 같은 것을 두 번 읽게 된다. }
  Result := nil;
end;

procedure TVolumeControl.UIAElementInvoke(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TVolumeControl.UIAElementSelect(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

procedure TVolumeControl.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음.
end;

procedure TVolumeControl.UIAElementToggle(const AId: Integer);
begin
  // 단일요소 — 내부 요소 없음.
end;

function TVolumeControl.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TVolumeControl.UIASelectSelf;
begin
  // 선택 개념 없음.
end;

function TVolumeControl.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TVolumeControl.UIAExpandSelf(const AExpand: Boolean);
begin
  // 확장 개념 없음.
end;

{$ENDREGION}

{$ENDREGION}

end.
