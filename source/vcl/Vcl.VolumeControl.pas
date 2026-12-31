/// <summary>
///   Audio volume control — speaker (mute toggle) + track + value in one piece.
/// </summary>
/// <remarks>
///   Warning: do not use a general slider for volume. A general slider deals with "a number between 0 and 100", so
///   each app would remake three things volume does — (1) mute (scattered into a separate check box or button)
///   (2) what percent it is now (each app differs on ticks, balloon or label) (3) the meaning of loudness (without
///   a speaker picture one has to read the label beside it). With the three in one control the app looks only at
///   <c>Volume</c> and <c>Muted</c>.
///   Warning: no ticks. The value is always shown on the right, so a tick ruler has nothing to do, and dropping the
///     tick value band makes it fit on one line (a 33px one shrinks to 24px).
///   Warning: it is placed in the control package, not the audio package. It is a pure widget that makes no sound
///     and handles only one number and on/off, so placed on the audio side an app that uses it would have to take
///     in codecs and devices entirely (the old <c>SCAudio.VolumeControl</c> was in that place).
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
  /// <summary>Where to place the speaker (mute) picture.</summary>
  TVolumeIconPos = (
    /// <summary>Left of the track (default). Same as the reading order.</summary>
    vipLeft,
    /// <summary>No picture — track and value only.</summary>
    vipNone
  );

  /// <summary>
  ///   Audio volume control. Pressing the speaker picture toggles mute, and dragging the track or the arrow keys
  ///   changes the loudness.
  /// </summary>
  /// <remarks>
  ///   Warning: mute does not set the volume to 0 — turning it off and on must return to the loudness in use.
  ///   That is why the two values are separate, and the app uses <see cref="EffectiveVolume"/> when multiplying the
  ///   actual output.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TVolumeControl = class(TCustomControl, IAccessibleControl)
  private
    FBackColor: TColor;
    FDragging: Boolean;
    FIconPos: TVolumeIconPos;
    FIconSize: Integer;       // 96 DPI logical px — picture size
    FIconWidth: Integer;      // 96 DPI logical px — area (target) width
    FMuted: Boolean;
    FMuteHot: Boolean;
    FShowValue: Boolean;
    FThumbSize: Integer;      // 96 DPI logical px
    /// <summary>Width of the value text spot (device px). <c>Paint</c> measures and fills it. 0 means not
    /// yet.</summary>
    FValueW: Integer;
    FValueFormat: string;
    FVolume: Integer;

    FOnChange: TNotifyEvent;
    FOnMuteChange: TNotifyEvent;

    /// <summary>Spot the speaker picture takes (device px). An empty rectangle if none.</summary>
    function  IconRect: TRect;
    /// <summary>Spot the value text takes (device px). An empty rectangle if none.</summary>
    function  ValueRect: TRect;
    /// <summary>Track area excluding the picture and value. Both drawing and hit testing use it.</summary>
    /// <remarks>
    ///   Warning: computed in one place only — if the drawn spot and the grabbed spot diverge, it becomes "I
    ///   pressed and got the wrong value", and the offset is small so it goes unnoticed for a while.
    /// </remarks>
    function  TrackRect: TRect;
    /// <summary>Thumb radius (device px).</summary>
    function  ThumbRadius: Integer;
    /// <summary>Converts a horizontal coordinate to a volume value.</summary>
    function  VolumeFromX(AX: Integer): Integer;
    /// <summary>Thumb center x of the current volume (device px).</summary>
    function  ThumbCenterX: Integer;
    /// <summary>Value string to show (<see cref="ValueFormat"/> applied).</summary>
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
    /// <summary>Changes the loudness by user operation (dragging, keys). Unmutes if muted.</summary>
    /// <remarks>
    ///   Warning: it does not unmute when code assigns to <c>Volume</c> — some restore settings by putting in the
    ///   loudness and mute one after the other (mute would vanish depending on the order). Only when a person
    ///   touches the loudness does it mean "I want to hear sound".
    /// </remarks>
    procedure SetVolumeByUser(AValue: Integer);
    function  IsValueFormatStored: Boolean;
  protected
    procedure DoChange; virtual;
    procedure DoMuteChange; virtual;
    procedure DoEnter; override;
    procedure DoExit; override;
    /// <summary>This control receives the arrow keys.</summary>
    /// <remarks>
    ///   Warning: without this, <c>KeyDown</c> is not called at all.
    ///   If nothing is put in <c>WM_GETDLGCODE</c>, the form's <c>IsDialogMessage</c> takes the arrows as keys that
    ///   move to the next control — the value adjusting code is fine but the keys never reach it.
    ///   Warning: <c>DLGC_WANTALLKEYS</c> is not used — it swallows even Tab and blocks tab movement.
    ///     <c>Home</c>, <c>End</c> and <c>Space</c> are not intercepted by the form, so they arrive as is.
    /// </remarks>
    function  WantKeyDlgCode: Word; override;
    procedure KeyDown(var Key: Word; Shift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CancelPointerTracking; override;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    { IAccessibleControl — volume is a "range value" and mute is a "toggle", so both are given. }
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

    /// <summary>Turns mute on and off.</summary>
    procedure ToggleMute;
    /// <summary>
    ///   Loudness to multiply the actual output by (0.0 to 1.0). <c>0</c> if muted.
    /// </summary>
    /// <remarks>
    ///   Warning: the app uses this value, not <see cref="Volume"/> — <c>Volume</c> keeps holding the loudness in
    ///   use even while muted (because it must come back on turning off and on).
    /// </remarks>
    function  EffectiveVolume: Single;

  published
    /// <summary>Background color. Default <c>clDefault</c> — paints the style's background, or the parent color if
/// none.</summary>
    /// <remarks>A color other than <c>clDefault</c> or <c>clNone</c> wins over the style.</remarks>
    property BackColor: TColor read FBackColor write SetBackColor default clDefault;
    /// <summary>Volume (0 to 100). Default 100.</summary>
    /// <remarks>
    ///   Warning: separate from mute — turning mute on does not change this value.
    ///   The actual output loudness is <see cref="EffectiveVolume"/>.
    /// </remarks>
    property Volume: Integer read FVolume write SetVolume default 100;
    /// <summary>Whether muted. Default <c>False</c>.</summary>
    property Muted: Boolean read FMuted write SetMuted default False;
    /// <summary>Position of the speaker picture. Default <c>vipLeft</c>.</summary>
    property IconPos: TVolumeIconPos read FIconPos write SetIconPos default vipLeft;
    /// <summary>Width of the speaker picture area (96 DPI logical px). Default 22.</summary>
    /// <remarks>Warning: this is the target that is pressed — the picture size is <see cref="IconSize"/>.</remarks>
    property IconWidth: Integer read FIconWidth write SetIconWidth default 22;
    /// <summary>Size of the speaker picture (96 DPI logical px). Default 16.</summary>
    /// <remarks>
    ///   Warning: kept separate from <see cref="IconWidth"/> (the target) — widening the target must leave the
    ///   picture as is so that its weight matches the track and value beside it.
    ///   Warning: if given larger than the area, it shrinks to fit the area (not clipped).
    /// </remarks>
    property IconSize: Integer read FIconSize write SetIconSize default 16;
    /// <summary>Whether to show the value on the right. Default <c>True</c>.</summary>
    /// <remarks>
    ///   Warning: turned off, there is no way to know the current loudness — because there are no ticks. Turn it off
    ///   only when space is really short.
    /// </remarks>
    property ShowValue: Boolean read FShowValue write SetShowValue default True;
    /// <summary>Value display format. Default <c>'%d%%'</c>.</summary>
    property ValueFormat: string read FValueFormat write SetValueFormat stored IsValueFormatStored;
    /// <summary>Thumb (knob) diameter (96 DPI logical px). Default 14.</summary>
    /// <remarks>
    ///   Warning: set larger than a general slider (<c>TSlider.ThumbSize</c>) — there are no ticks, so the thumb is
    ///   the only knob and the track is just 4px, so if small there is no visible place to grab.
    ///   Warning: the track margin follows it — a larger thumb leaves both ends that much emptier.
    ///     0 or less returns to the default (so that the position calculation does not collapse).
    ///   Warning: the control height must be larger than this: without room for the thumb + focus ring 2 × 2 the
    ///     ring is clipped (the default 14 assumes height 24).
    /// </remarks>
    property ThumbSize: Integer read FThumbSize write SetThumbSize default 14;
    /// <summary>When the volume changes.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    /// <summary>When mute changes.</summary>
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
    { Warning: transparency is needed because it sits on group boxes — without it a square shows in its own background
  color. }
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
