/// <summary>
///   숫자 증감 컨트롤 <c>TStepper</c>. 왼쪽 <b>−</b> 버튼 · 가운데 숫자 · 오른쪽 <b>+</b> 버튼
///   한 덩어리로, 숫자는 <b>읽기 전용</b>이고 버튼(또는 키보드·휠)으로만 바뀝니다.
/// </summary>
/// <remarks>
///   <see cref="TSpinEdit"/> 와의 구분 — 스핀에디트는 <b>타이핑도 되는 입력 필드</b>다.
///   이쪽은 값을 <b>보여주고 버튼으로만 바꾸는</b> 표시형 컨트롤이라, 잘못된 문자열을 걸러낼
///   일이 없고 항상 유효한 값만 갖는다(수량 선택·확대 배율 등).
///
///   모양은 <see cref="TSegmentedButton"/> 관용구를 따른다 — 바깥 양끝만 둥글고 가운데
///   경계는 각지다. 반지름은 스타일(캐스케이드)에서 오고 높이 절반으로 잘라 캡슐까지만 허용한다.
/// </remarks>
unit Vcl.Stepper;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Math,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>스테퍼의 어느 부분인지.</summary>
  TStepperPart = (
    sspNone,
    sspDown,    /// 왼쪽 − 버튼
    sspValue,   /// 가운데 숫자 영역
    sspUp       /// 오른쪽 + 버튼
  );

  /// <summary>
  ///   숫자 증감 컨트롤. 값은 읽기 전용이며 버튼·키보드·휠로만 바뀝니다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TStepper = class(TCustomControl, IAccessibleControl)
  private
    { 96DPI 기준 논리 상수 }
    const CDefaultHeight = 32;
    const CDefaultWidth = 140;
    const CGlyphSize = 9;        // ＋/− 글리프 한 변
    const CRepeatDelay = 400;    // 첫 반복까지(ms)
    const CRepeatRate = 60;      // 이후 반복 간격(ms)
    const CTimerId = 1;
    function  IsIncrementStored: Boolean;
    function  IsMaxStored: Boolean;
  private
    FButtonWidth: Integer;       // 96DPI 논리값. 0 = 자동(높이와 같게)
    FDecimals: Integer;
    FHot: TStepperPart;
    FIncrement: Double;
    FMax: Double;
    FMin: Double;
    FPressed: TStepperPart;
    FRepeating: Boolean;
    FShowValueBorder: Boolean;
    FValue: Double;
    FValueFormat: string;

    FOnChange: TNotifyEvent;

    /// <summary>96DPI 논리값을 현재 PPI 로 스케일한다.</summary>
    function  Scaled(AValue: Integer): Integer;
    /// <summary>버튼 한 개의 실제 폭(물리 px).</summary>
    function  ButtonWidthPx: Integer;
    /// <summary>바깥 모서리 반지름(물리 px). 높이 절반을 넘지 않는다.</summary>
    function  CornerRadius: Integer;
    /// <summary>지정 부분의 사각형.</summary>
    function  PartRect(APart: TStepperPart): TRect;
    /// <summary>좌표가 어느 부분인지.</summary>
    function  PartAt(AX, AY: Integer): TStepperPart;
    /// <summary>한쪽 끝만 둥근 채움(가운데 경계는 각지게).</summary>
    procedure FillEnd(const ARect: TRect; AColor: TColor; AAlpha: Single; ALeftRound: Boolean);
    /// <summary>반복 타이머를 켠다(첫 지연 후 빠른 반복).</summary>
    procedure StartRepeat;
    /// <summary>반복 타이머를 끈다.</summary>
    procedure StopRepeat;
    { 한 단계 옮긴 값(1 = 올림, -1 = 내림) — 반올림으로 제자리에 머무르지 않게 한다. }
    function  StepTarget(ADirection: Integer): Double;
    procedure SetButtonWidth(AValue: Integer);
    procedure SetDecimals(AValue: Integer);
    procedure SetIncrement(const AValue: Double);
    procedure SetMax(const AValue: Double);
    procedure SetMin(const AValue: Double);
    procedure SetShowValueBorder(AValue: Boolean);
    procedure SetValue(const AValue: Double);
    procedure SetValueFormat(const AValue: string);
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    procedure WMTimer(var AMessage: TWMTimer); message WM_TIMER;
  protected
    /// <summary>값을 범위 안으로 자르고 소수 자리수에 맞춰 반올림한다.</summary>
    function  Normalize(const AValue: Double): Double;
    /// <summary>변경 이벤트를 발생시킨다(가상 — 파생이 후처리할 수 있게).</summary>
    procedure DoChange; virtual;
    procedure ApplyDensity(ADensity: TDensity); override;
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure CreateParams(var AParams: TCreateParams); override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CancelPointerTracking; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    function  WantKeyDlgCode: Word; override;

    // IAccessibleControl — 값 범위를 가진 컨트롤이라 RangeValue 패턴으로 노출한다.
    /// <summary>UIA 역할 — 전용 spinner 역할이 없어 범위 값 컨트롤인 urSlider 로 노출한다.</summary>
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
    /// <summary>False — 값을 넣는 칸이 아니라 Enter 로 칸을 옮길 때 지나친다.</summary>
    function TakesEntry: Boolean; override;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>값을 <see cref="Increment"/> 만큼 올립니다(최대에서 멈춥니다).</summary>
    procedure StepUp;
    /// <summary>값을 <see cref="Increment"/> 만큼 내립니다(최소에서 멈춥니다).</summary>
    procedure StepDown;
    /// <summary>현재 값의 표시 문자열(형식·소수 자리수 적용).</summary>
    function  DisplayText: string;
  published
    /// <summary>
    ///   버튼 한 개의 폭(96DPI 논리값). <c>0</c>(기본)이면 높이와 같게 잡아 정사각 버튼이 됩니다.
    /// </summary>
    property ButtonWidth: Integer read FButtonWidth write SetButtonWidth default 0;

    /// <summary>
    ///   표시·반올림에 쓰는 소수 자리수. <c>0</c>(기본)이면 정수로 다룹니다.
    /// </summary>
    /// <remarks>
    ///   주의: 값은 항상 이 자리수로 <b>반올림해 보관</b>한다. 0.1 씩 열 번 더해 0.9999… 가 남는
    ///   부동소수 오차를 컨트롤 안에서 끝내기 위해서다(표시만 자르면 Value 는 계속 어긋난다).
    /// </remarks>
    property Decimals: Integer read FDecimals write SetDecimals default 0;

    /// <summary>버튼 한 번에 더하거나 빼는 양. 기본 1.</summary>
    property Increment: Double read FIncrement write SetIncrement stored IsIncrementStored;

    /// <summary>최댓값. 기본 100.</summary>
    property Max: Double read FMax write SetMax stored IsMaxStored;

    /// <summary>최솟값. 기본 0.</summary>
    property Min: Double read FMin write SetMin;

    /// <summary>
    ///   숫자 영역 좌우에 경계선을 그릴지. 기본 True(버튼과 값이 구분된다).
    /// </summary>
    property ShowValueBorder: Boolean read FShowValueBorder write SetShowValueBorder default True;

    /// <summary>현재 값. 범위를 벗어나면 잘리고 <see cref="Decimals"/> 로 반올림됩니다.</summary>
    property Value: Double read FValue write SetValue;

    /// <summary>
    ///   표시 형식(<c>FormatFloat</c> 서식). 비우면(기본) <see cref="Decimals"/> 로 만듭니다.
    /// </summary>
    /// <remarks>예: <c>'#,##0.0"%"'</c> — 천단위 구분과 단위까지 붙일 수 있습니다.</remarks>
    property ValueFormat: string read FValueFormat write SetValueFormat;

    /// <summary>값이 바뀔 때 발생합니다.</summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;

    property Align;
    property Anchors;
    property Constraints;
    property Enabled;
    property Font;
    property Hint;
    property ParentFont;
    property ParentShowHint;
    property PopupMenu;
    property ShowHint;
    property TabOrder;
    property TabStop default True;
    property Visible;
    property OnEnter;
    property OnExit;
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.Glyphs,
  Vcl.Style,
  Vcl.UIAutomation;   { UIA_RangeValueValuePropertyId }
{$ENDREGION}

{$REGION 'TStepper'}

function TStepper.IsMaxStored: Boolean;
begin
  Result := Abs(FMax - 100) > 1E-9;
end;

function TStepper.IsIncrementStored: Boolean;
begin
  Result := Abs(FIncrement - 1) > 1E-9;
end;

function TStepper.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TStepper.Create(AOwner: TComponent);
begin
  inherited;

  { csOpaque — 배경을 우리가 전면 페인트한다. csCaptureMouse — 누른 채 벗어나도 추적. }
  ControlStyle := ControlStyle + [csOpaque, csCaptureMouse] - [csAcceptsControls];

  FButtonWidth := 0;
  FDecimals := 0;
  FHot := sspNone;
  FIncrement := 1;
  FMax := 100;
  FMin := 0;
  FPressed := sspNone;
  FShowValueBorder := True;
  FValue := 0;

  TabStop := True;
  Width := Scaled(CDefaultWidth);
  Height := ControlHeightFor(csMedium, ControlPPI);
end;

destructor TStepper.Destroy;
begin
  { 핸들이 살아 있을 때 타이머를 거둔다 — 파괴 후 WM_TIMER 가 오면 죽은 Self 를 만진다. }
  StopRepeat;
  inherited;
end;

procedure TStepper.CreateParams(var AParams: TCreateParams);
begin
  inherited;

  { 값 표시만 하는 컨트롤이라 자식이 없다 — 클리핑 스타일을 줄여 두면 렌더가 단순해진다. }
  AParams.Style := AParams.Style or WS_CLIPCHILDREN;
end;

function TStepper.Scaled(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, CurrentPPI, 96);
end;

function TStepper.ButtonWidthPx: Integer;
begin
  if FButtonWidth > 0 then
  begin
    Result := Scaled(FButtonWidth);
  end
  else
  begin
    { 자동 — 정사각 버튼. 폭의 1/3 을 넘지 않게 잘라 숫자 자리를 남긴다. }
    Result := Height;
  end;

  var LLimit := Width div 3;
  if (LLimit > 0) and (Result > LLimit) then
  begin
    Result := LLimit;
  end;

  if Result < 1 then
  begin
    Result := 1;
  end;
end;

function TStepper.CornerRadius: Integer;
begin
  Result := ControlRadius(ResolvedStyle(ssNormal).Radius, CurrentPPI);

  { 캡슐이 한계다 — 더 키우면 D2D 라운드 사각형이 뭉개진다(세그먼티드에서 실측). }
  var LMax := Height div 2;
  if Result > LMax then
  begin
    Result := LMax;
  end;

  if Result < 0 then
  begin
    Result := 0;
  end;
end;

function TStepper.PartRect(APart: TStepperPart): TRect;
begin
  var LBtn := ButtonWidthPx;

  case APart of
    sspDown:
      begin
        Result := Rect(0, 0, LBtn, Height);
      end;

    sspUp:
      begin
        Result := Rect(Width - LBtn, 0, Width, Height);
      end;

    sspValue:
      begin
        Result := Rect(LBtn, 0, Width - LBtn, Height);
      end;
  else
    Result := TRect.Empty;
  end;
end;

function TStepper.PartAt(AX, AY: Integer): TStepperPart;
begin
  Result := sspNone;
  if (AY < 0) or (AY >= Height) then
  begin
    Exit;
  end;

  if PartRect(sspDown).Contains(Point(AX, AY)) then
  begin
    Exit(sspDown);
  end;

  if PartRect(sspUp).Contains(Point(AX, AY)) then
  begin
    Exit(sspUp);
  end;

  if PartRect(sspValue).Contains(Point(AX, AY)) then
  begin
    Exit(sspValue);
  end;
end;

procedure TStepper.FillEnd(const ARect: TRect; AColor: TColor; AAlpha: Single;
  ALeftRound: Boolean);
begin
  var LRadius := CornerRadius;
  if LRadius = 0 then
  begin
    D2D.FillRect(ARect, AColor, AAlpha);
    Exit;
  end;

  { 한쪽만 둥글게 — 둥근 사각형을 반대쪽으로 넘겨 그린 뒤 클립으로 잘라낸다.
    주의: 넘기는 폭은 반지름에 비례해야 한다. 고정값이면 큰 반지름에서 반대편 곡선이 되살아난다
      (세그먼티드 버튼에서 같은 실수를 했다). }
  var LSpill := LRadius + 2;

  D2D.PushClip(ARect);
  if ALeftRound then
  begin
    D2D.FillRoundRect(Rect(ARect.Left, ARect.Top, ARect.Right + LSpill, ARect.Bottom),
      LRadius, AColor, AAlpha);
  end
  else
  begin
    D2D.FillRoundRect(Rect(ARect.Left - LSpill, ARect.Top, ARect.Right, ARect.Bottom),
      LRadius, AColor, AAlpha);
  end;

  D2D.PopClip;
end;

function TStepper.Normalize(const AValue: Double): Double;
begin
  Result := AValue;

  if FMax >= FMin then
  begin
    if Result < FMin then
    begin
      Result := FMin;
    end;

    if Result > FMax then
    begin
      Result := FMax;
    end;
  end;

  { 자리수로 반올림해 보관한다 — 부동소수 오차를 여기서 끝낸다(Decimals 주석 참조).
    주의: RoundTo 는 은행원 반올림(2.5 → 2)이라 화면에서 예상과 다르게 읽힌다 — 절반은 올린다(SimpleRoundTo). }
  if FDecimals >= 0 then
  begin
    Result := SimpleRoundTo(Result, -FDecimals);
  end;
end;

function TStepper.DisplayText: string;
begin
  if FValueFormat <> '' then
  begin
    Result := FormatFloat(FValueFormat, FValue);
    Exit;
  end;

  if FDecimals <= 0 then
  begin
    Result := FormatFloat('0', FValue);
    Exit;
  end;

  Result := FormatFloat('0.' + StringOfChar('0', FDecimals), FValue);
end;

procedure TStepper.StepUp;
begin
  Value := StepTarget(1);
end;

procedure TStepper.StepDown;
begin
  Value := StepTarget(-1);
end;

function TStepper.StepTarget(ADirection: Integer): Double;
begin
  Result := Normalize(FValue + ADirection * FIncrement);

  { 주의: 증분이 표시 자리의 절반 이하면(Decimals=0 에 0.5, Decimals=1 에 0.05) 반올림이 그것을 지워 값이 영영 움직이지 않는다 —
    그때는 표시 자리 한 칸만큼 옮긴다. }
  if (Result = FValue) and (FIncrement > 0) and (FDecimals >= 0) then
  begin
    Result := Normalize(FValue + ADirection * Power(10, -FDecimals));
  end;
end;

procedure TStepper.DoChange;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TStepper.StartRepeat;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  FRepeating := False;
  Winapi.Windows.SetTimer(Handle, CTimerId, CRepeatDelay, nil);
end;

procedure TStepper.StopRepeat;
begin
  // 타이머는 창에 걸려 있다 — 창이 없으면 끌 타이머도 없지만, 반복 상태는 내린다.
  FRepeating := False;

  if HandleAllocated then
  begin
    Winapi.Windows.KillTimer(Handle, CTimerId);
  end;
end;

procedure TStepper.WMTimer(var AMessage: TWMTimer);
begin
  inherited;

  if AMessage.TimerID <> CTimerId then
  begin
    Exit;
  end;

  { 첫 발화는 지연(400ms) 뒤다 — 그 다음부터 짧은 간격으로 바꿔 "눌러 두면 빨라진다". }
  if not FRepeating then
  begin
    FRepeating := True;
    Winapi.Windows.SetTimer(Handle, CTimerId, CRepeatRate, nil);
  end;

  case FPressed of
    sspDown:
      begin
        StepDown;
      end;

    sspUp:
      begin
        StepUp;
      end;
  else
    { 버튼에서 손이 떠났거나 값 영역이다 — 반복을 멈춘다. }
    StopRepeat;
  end;
end;

procedure TStepper.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton <> mbLeft then
  begin
    Exit;
  end;

  if TabStop and CanFocus then
  begin
    SetFocus;
  end;

  var LPart := PartAt(AX, AY);
  if not (LPart in [sspDown, sspUp]) then
  begin
    Exit;   { 값 영역은 읽기 전용 — 누르는 의미가 없다 }
  end;

  FPressed := LPart;
  Invalidate;

  { 누른 즉시 한 번, 그 뒤 누른 채로 있으면 반복 — 스핀 버튼 관행이다. }
  if LPart = sspDown then
  begin
    StepDown;
  end
  else
  begin
    StepUp;
  end;

  StartRepeat;
end;

procedure TStepper.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LPart := PartAt(AX, AY);

  { 누른 채로 버튼 밖으로 나가면 반복을 멈춘다(버튼 위로 돌아오면 다시 시작). }
  if FPressed <> sspNone then
  begin
    if LPart <> FPressed then
    begin
      StopRepeat;
    end
    else
    if not FRepeating then
    begin
      StartRepeat;
    end;
  end;

  if LPart <> FHot then
  begin
    FHot := LPart;
    Invalidate;
  end;
end;

procedure TStepper.CancelPointerTracking;
begin
  inherited;

  { 주의: 끌거나 누른 채 캡처를 잃으면(Alt+Tab, 처리기가 띄운 대화상자) 버튼 떼기가 오지 않는다. 그대로 두면 버튼 없이 마우스만 움직여도 반복 타이머가 값을 끝까지 올리고, 다시 들어오면 누르지 않았는데 반복이 시작된다 — 상태를 내린다. }
  StopRepeat;

  if FPressed <> sspNone then
  begin
    FPressed := sspNone;
    Invalidate;
  end;
end;

procedure TStepper.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  StopRepeat;

  if FPressed <> sspNone then
  begin
    FPressed := sspNone;
    Invalidate;
  end;
end;

procedure TStepper.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  StopRepeat;

  if (FHot <> sspNone) or (FPressed <> sspNone) then
  begin
    FHot := sspNone;
    FPressed := sspNone;
    Invalidate;
  end;
end;

function TStepper.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer;
  AMousePos: TPoint): Boolean;
begin
  { 주의: <b>포커스가 있을 때만 값을 바꾼다</b> — 커서만 얹고 굴렸는데 값이 바뀌면 사고다.
    <c>TComboBox</c>·<c>TSpinEdit</c> 와 같은 규칙이다. }
  if not Focused or not Enabled then
  begin
    Exit(inherited DoMouseWheel(AShift, AWheelDelta, AMousePos));
  end;

  Result := True;

  if AWheelDelta > 0 then
  begin
    StepUp;
  end
  else
  begin
    StepDown;
  end;
end;

function TStepper.WantKeyDlgCode: Word;
begin
  { 화살표·Home/End 를 우리가 받는다 — 안 그러면 다이얼로그가 포커스 이동으로 먹는다. }
  Result := DLGC_WANTARROWS;
end;

procedure TStepper.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  case AKey of
    VK_LEFT, VK_DOWN:
      begin
        StepDown;
        AKey := 0;
      end;

    VK_RIGHT, VK_UP:
      begin
        StepUp;
        AKey := 0;
      end;

    VK_PRIOR:
      begin
        Value := FValue + FIncrement * 10;
        AKey := 0;
      end;

    VK_NEXT:
      begin
        Value := FValue - FIncrement * 10;
        AKey := 0;
      end;

    VK_HOME:
      begin
        Value := FMin;
        AKey := 0;
      end;

    VK_END:
      begin
        Value := FMax;
        AKey := 0;
      end;
  end;
end;

procedure TStepper.ApplyDensity(ADensity: TDensity);
begin
  inherited;

  { 입력 컨트롤과 같은 높이 램프를 쓴다 — 한 줄에 나란히 놓았을 때 어긋나지 않는다. }
  Height := ControlHeightFor(DensityToSize(ADensity), ControlPPI);
end;

procedure TStepper.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  inherited;

  { FButtonWidth 는 96DPI 논리값으로 보관하므로 여기서 손대지 않는다(그리기에서 스케일). }
  Invalidate;
end;

procedure TStepper.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 상태별 스타일은 루프 밖에서 한 번씩만 해석한다(부분 3개 × 상태 3개를 매번 조회하지 않는다). }
  var LNormal := ResolvedStyle(ssNormal);
  var LBtnNormal := ResolvedPartStyle('button', ssNormal);
  var LBtnHover := ResolvedPartStyle('button', ssHover);
  var LBtnPressed := ResolvedPartStyle('button', ssPressed);
  var LBtnDisabled := ResolvedPartStyle('button', ssDisabled);

  var LRadius := CornerRadius;

  { 배경 — 값 영역 색. 미지정이면 입력 배경 토큰. }
  var LBg: TColor;
  ResolveStyleColor(LNormal.Bg, Theme('bg.input'), LBg);
  D2D.Clear(ParentBgColor);

  if LRadius > 0 then
  begin
    D2D.FillRoundRect(ClientRect, LRadius, LBg);
  end
  else
  begin
    D2D.FillRect(ClientRect, LBg);
  end;

  D2D.SetFont(Font.Name, Font.Size);
  StyleApplyFont(LNormal);

  var LBorder: TColor;
  ResolveStyleColor(LNormal.BorderColor, Theme('border'), LBorder);

  { 버튼 두 개 — 바깥쪽 끝만 둥글다. }
  var LGlyph := Scaled(CGlyphSize);

  for var LPart := sspDown to sspUp do
  begin
    if LPart = sspValue then
    begin
      Continue;
    end;

    var LRect := PartRect(LPart);
    if LRect.IsEmpty then
    begin
      Continue;
    end;

    var LStyle := LBtnNormal;
    var LFallback := Theme('control.bg');
    var LAlpha: Single := 1.0;

    if not Enabled then
    begin
      LStyle := LBtnDisabled;
      LFallback := Theme('bg.disabled');
    end
    else
    if FPressed = LPart then
    begin
      LStyle := LBtnPressed;
      LFallback := Theme('accent');
      LAlpha := 0.35;
    end
    else
    if FHot = LPart then
    begin
      LStyle := LBtnHover;
      LFallback := Theme('accent');
      LAlpha := 0.18;
    end;

    var LFill: TColor;
    if ResolveStyleColor(LStyle.Bg, LFallback, LFill) then
    begin
      FillEnd(LRect, LFill, LAlpha, LPart = sspDown);
    end;

    { 글리프 색 — 한계(최소·최대)에 닿은 버튼은 흐리게 해 더 못 감을 알린다. }
    var LGlyphColor: TColor;
    ResolveStyleColor(LStyle.Fg, Theme('text'), LGlyphColor);

    var LGlyphAlpha: Single := 1.0;
    if not Enabled then
    begin
      LGlyphAlpha := 0.4;
    end
    else
    if ((LPart = sspDown) and (FValue <= FMin)) or
       ((LPart = sspUp) and (FValue >= FMax)) then
    begin
      LGlyphAlpha := 0.35;
    end;

    var LCX := (LRect.Left + LRect.Right) div 2;
    var LCY := Height div 2;

    if LPart = sspDown then
    begin
      D2D.DrawMinus(LCX, LCY, LGlyph, LGlyphColor, LGlyphAlpha, STROKE_THICK);
    end
    else
    begin
      D2D.DrawPlus(LCX, LCY, LGlyph, LGlyphColor, LGlyphAlpha, STROKE_THICK);
    end;
  end;

  { 값 — 가운데 정렬. 읽기 전용이라 캐럿·선택 표시가 없다. }
  var LValueRect := PartRect(sspValue);
  var LTextDraw: Boolean;
  var LTextColor := StyleTextColor(LNormal, Theme('text'), LTextDraw);
  if not Enabled then
  begin
    LTextColor := Theme('text.disabled');
  end;

  if LTextDraw or not Enabled then
  begin
    D2D.DrawTextRect(LValueRect, DisplayText, taCenter, LTextColor);
  end;

  { 값 영역 경계선 — 버튼과 숫자를 나눈다. }
  if FShowValueBorder and not LValueRect.IsEmpty then
  begin
    D2D.DrawVLine(LValueRect.Left, 0, Height, LBorder, 0.5);
    D2D.DrawVLine(LValueRect.Right, 0, Height, LBorder, 0.5);
  end;

  { 외곽선 — 마지막에 그려 채움이 덮지 않게. }
  if LRadius > 0 then
  begin
    D2D.DrawRoundRectOutline(ClientRect, LRadius, LBorder, 0.7);
  end
  else
  begin
    D2D.DrawRect(ClientRect, LBorder, 0.7);
  end;

  { 포커스 표시 — 키보드로 값을 바꿀 수 있다는 신호. }
  if Focused then
  begin
    var LAccent: TColor;
    ResolveStyleColor(ResolvedStyle(ssFocus).BorderColor, Theme('accent'), LAccent);
    if LRadius > 0 then
    begin
      D2D.DrawRoundRectOutline(ClientRect, LRadius, LAccent, 1.0, STROKE_THICK);
    end
    else
    begin
      D2D.DrawRect(ClientRect, LAccent, 1.0, STROKE_THICK);
    end;
  end;
end;

procedure TStepper.SetButtonWidth(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FButtonWidth = AValue then
  begin
    Exit;
  end;

  FButtonWidth := AValue;
  Invalidate;
end;

procedure TStepper.SetDecimals(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FDecimals = AValue then
  begin
    Exit;
  end;

  FDecimals := AValue;

  { 자리수가 줄면 보관 값도 그 자리수로 맞춘다 — 표시와 값이 어긋나지 않게. }
  var LNew := Normalize(FValue);
  if not SameValue(LNew, FValue) then
  begin
    FValue := LNew;
    DoChange;
  end;

  Invalidate;
end;

procedure TStepper.SetIncrement(const AValue: Double);
begin
  var LNew := AValue;
  if LNew <= 0 then
  begin
    LNew := 1;   { 0 이면 버튼이 아무 일도 하지 않는다 — 의미 없는 상태를 만들지 않는다 }
  end;

  if SameValue(FIncrement, LNew) then
  begin
    Exit;
  end;

  FIncrement := LNew;
end;

procedure TStepper.SetMax(const AValue: Double);
begin
  if SameValue(FMax, AValue) then
  begin
    Exit;
  end;

  FMax := AValue;
  Value := FValue;   { 범위 밖이면 잘린다 }
  Invalidate;
end;

procedure TStepper.SetMin(const AValue: Double);
begin
  if SameValue(FMin, AValue) then
  begin
    Exit;
  end;

  FMin := AValue;
  Value := FValue;
  Invalidate;
end;

procedure TStepper.SetShowValueBorder(AValue: Boolean);
begin
  if FShowValueBorder = AValue then
  begin
    Exit;
  end;

  FShowValueBorder := AValue;
  Invalidate;
end;

procedure TStepper.SetValue(const AValue: Double);
begin
  var LNew := Normalize(AValue);
  if SameValue(FValue, LNew) then
  begin
    Invalidate;   { 한계에 닿아 값이 안 바뀌어도 버튼 흐림 상태는 갱신한다 }
    Exit;
  end;

  var LUIAOld := FValue;
  FValue := LNew;
  Invalidate;
  { 주의: 버튼·휠·키로 값이 바뀌어도 포커스는 그대로다 — 보내지 않으면
    스크린리더가 바뀐 값을 읽지 못한다. }
  NotifyUIAProperty(UIA_RangeValueValuePropertyId, LUIAOld, FValue);
  DoChange;
end;

procedure TStepper.SetValueFormat(const AValue: string);
begin
  if FValueFormat = AValue then
  begin
    Exit;
  end;

  FValueFormat := AValue;
  Invalidate;
end;

function TStepper.UIARole: TUIARole;
begin
  { 전용 spinner 역할이 없다 — 범위 값을 가진 컨트롤이라 urSlider 가 가장 가깝다. }
  Result := urSlider;
end;

function TStepper.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TStepper.UIAValue: string;
begin
  Result := DisplayText;
end;

function TStepper.UIAPatterns: TUIAPatterns;
begin
  { 주의: RangeValue 만 내면 값을 읽지 못하는 소비자가 많다 — 스크린 리더 일부와 UIA 자동화의
    GetValue 경로는 ValuePattern 만 본다. TSlider 도 같은 이유로 둘을 함께 노출한다. }
  Result := [upRangeValue, upValue];
end;

function TStepper.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TStepper.UIAInvoke;
begin
  // 값 컨트롤이라 Invoke 대상이 아니다(no-op).
end;

function TStepper.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TStepper.UIAToggle;
begin
  // no-op.
end;

function TStepper.UIAReadOnly: Boolean;
begin
  { 타이핑은 못 하지만 RangeValue 로는 설정할 수 있다 — 자동화가 값을 넣을 수 있어야 한다. }
  Result := not Enabled;
end;

procedure TStepper.UIASetValue(const AValue: string);
begin
  var LNum: Double;
  if TryStrToFloat(AValue, LNum) then
  begin
    Value := LNum;
  end;
end;

function TStepper.UIAElements: TUIAElements;
begin
  { 버튼을 별도 프래그먼트로 내지 않는다 — RangeValue 로 값을 직접 바꿀 수 있으므로
    자동화가 버튼을 찾을 필요가 없고, 죽은 요소를 늘리지 않는다. }
  Result := nil;
end;

procedure TStepper.UIAElementInvoke(const AId: Integer);
begin
  // no-op.
end;

procedure TStepper.UIAElementSelect(const AId: Integer);
begin
  // no-op.
end;

procedure TStepper.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // no-op.
end;

function TStepper.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TStepper.UIASelectSelf;
begin
  // no-op.
end;

procedure TStepper.UIAElementToggle(const AId: Integer);
begin
  // no-op.
end;

function TStepper.UIARange: TUIARange;
begin
  Result.Value := FValue;
  Result.Min := FMin;
  Result.Max := FMax;
  Result.SmallChange := FIncrement;
  Result.LargeChange := FIncrement * 10;
  Result.ReadOnly := not Enabled;
end;

procedure TStepper.UIARangeSetValue(const AValue: Double);
begin
  Value := AValue;
end;

function TStepper.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TStepper.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
