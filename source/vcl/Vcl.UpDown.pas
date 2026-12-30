/// <summary>
///   VCL <c>TUpDown</c> 대응 — 다른 컨트롤에 붙어 값을 올리고 내리는 화살표 단추.
/// </summary>
/// <remarks>
///   주의: <see cref="TSpinEdit"/> 와 다르다. 그쪽은 입력칸과 화살표가 <b>한 몸</b>인 컨트롤이고,
///   이것은 <b>남의 컨트롤에 붙는</b> 별도 컨트롤이다(<see cref="TUpDown.Associate"/>).
///   VCL 폼을 옮길 때 <c>TEdit</c>+<c>TUpDown</c> 짝을 그대로 유지해야 하는 자리를 위해 있다.
/// </remarks>
unit Vcl.UpDown;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Types,
  System.UITypes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.ScrollController,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>눌린 단추 — VCL <c>TUDBtnType</c> 대응.</summary>
  TUpDownButton = (
    udbPrev,
    udbNext
  );

  /// <summary>화살표 배치 방향.</summary>
  TUpDownOrientation = (
    udoVertical,
    udoHorizontal
  );

  /// <summary>단추를 눌렀을 때 발생하는 이벤트.</summary>
  /// <param name="ASender">이 컨트롤.</param>
  /// <param name="AButton">눌린 단추(위/아래).</param>
  TUpDownClickEvent = procedure(ASender: TObject; AButton: TUpDownButton) of object;

  /// <summary>
  ///   값을 올리고 내리는 화살표 단추 쌍. 붙인 컨트롤(<see cref="Associate"/>)의
  ///   텍스트를 함께 갱신합니다.
  /// </summary>
  /// <remarks>
  ///   <para>주의: <b>붙인 컨트롤이 없어도 동작한다</b> — 그때는 <see cref="Position"/> 만 바뀌고
  ///   <see cref="OnClick"/> 이 온다. 값을 어디에 쓸지는 호출자가 정한다.</para>
  ///   <para>주의: 붙인 컨트롤이 먼저 파괴돼도 안전하다 — <c>FreeNotification</c> 으로 참조를 끊는다.</para>
  /// </remarks>
  TCustomUpDown = class(TCustomControl, IAccessibleControl)
  private
    FAssociate: TWinControl;
    FHotButton: TUpDownButton;
    FRepeater: TScrollRepeater;     // 누르고 있는 동안 되풀이
    FRepeatButton: TUpDownButton;
    FHot: Boolean;
    FIncrement: Integer;
    FMax: Integer;
    FMin: Integer;
    FOrientation: TUpDownOrientation;
    FPosition: Integer;
    FThousands: Boolean;
    FWrap: Boolean;

    FOnChanging: TNotifyEvent;
    FOnClick: TUpDownClickEvent;

    function  ButtonAt(AX, AY: Integer): TUpDownButton;
    function  NextRect: TRect;
    function  PrevRect: TRect;
    procedure PushAssociate;
    procedure RepeatStep(ASender: TObject);
    procedure SetAssociate(AValue: TWinControl);
    procedure SetMax(AValue: Integer);
    procedure SetMin(AValue: Integer);
    procedure SetOrientation(AValue: TUpDownOrientation);
    procedure SetPosition(AValue: Integer);
    function  GetPosition: Integer;
    { 연결된 칸에 쳐진 정수(범위로 자르지 않은 것). 정수가 아니면 False 이고 AValue 는 그대로다 }
    function  TypedNumber(var AValue: Integer): Boolean;
    { 연결된 칸이 쓰지 않은 ↑·↓ 는 값을 올리고 내린다 }
    procedure AssociateKey(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure SetThousands(AValue: Boolean);
    /// <summary>붙인 컨트롤에 적는 글.</summary>
    function  PositionText: string;
    /// <summary>Associate 유무로 탭 스톱을 정한다(<see cref="SetAssociate"/> 주석 참조).</summary>
    procedure UpdateTabStop;
  protected
    /// <summary><c>.dfm</c> 로드가 끝난 뒤 탭 스톱을 한 번에 정한다.</summary>
    /// <remarks>
    ///   주의: <b>세터에서 정하면 스트리밍 순서에 값이 좌우된다.</b> <c>TabStop</c> 은 조상
    ///   (<c>TCustomControl</c>)에, <c>Associate</c> 는 여기에 선언돼 있어 <c>.dfm</c> 에는
    ///   대개 <c>TabStop</c> 이 <b>먼저</b> 쓰인다 — 뒤이어 도는 <c>SetAssociate</c> 가
    ///   디자이너에서 지정한 값을 조용히 덮는다. 로드 중에는 계산을 미루고 여기서 한 번만
    ///   하면 프로퍼티가 어떤 순서로 들어오든 결과가 같다.
    /// </remarks>
    procedure Loaded; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>↑↓(가로면 ←→)·PgUp/PgDn 으로 값을 올리고 내린다. Home/End 는 양 끝으로 간다.</summary>
    /// <remarks>
    ///   주의: 마우스와 <b>같은 경로</b>(<see cref="Step"/>)를 탄다 — 키보드 전용 분기를 따로 두면
    ///   <c>OnClick</c> 이 한쪽에서만 오거나 <see cref="Wrap"/> 이 한쪽만 반영되는 날이 온다.
    /// </remarks>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    /// <summary>화살표 키를 폼에 뺏기지 않고 직접 받는다.</summary>
    /// <remarks>
    ///   주의: <c>DLGC_WANTALLKEYS</c> 는 쓰지 않는다 — Tab 까지 삼켜 탭 이동이 막힌다.
    /// </remarks>
    function  WantKeyDlgCode: Word; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>붙인 컨트롤이 파괴되면 참조를 끊는다(허상 포인터 방지).</summary>
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;

    { IAccessibleControl }
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    { 아래는 이 컨트롤에 해당 없음 — 인터페이스 계약을 채우기 위한 무동작 구현. }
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
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>값을 한 칸 올리거나 내립니다(범위·순환 규칙을 적용).</summary>
    /// <param name="AButton">올릴지 내릴지.</param>
    procedure Step(AButton: TUpDownButton);
  published
    /// <summary>
    ///   값을 함께 반영할 컨트롤. 텍스트를 가진 컨트롤이면 <see cref="Position"/> 을 씁니다.
    /// </summary>
    /// <remarks>
    ///   주의: VCL 은 이 자리에 <c>TWinControl</c> 을 받고 내부적으로 텍스트를 읽고 쓴다.
    ///   여기서도 같게 두어 <c>.dfm</c> 의 <c>Associate = edXxx</c> 가 그대로 읽힌다.
    /// </remarks>
    property Associate: TWinControl read FAssociate write SetAssociate;
    /// <summary>한 번에 더하고 뺄 양(기본 1).</summary>
    property Increment: Integer read FIncrement write FIncrement default 1;
    /// <summary>최댓값(기본 100).</summary>
    property Max: Integer read FMax write SetMax default 100;
    /// <summary>최솟값(기본 0).</summary>
    property Min: Integer read FMin write SetMin default 0;
    /// <summary>화살표 배치(세로/가로).</summary>
    property Orientation: TUpDownOrientation read FOrientation write SetOrientation default udoVertical;
    /// <summary>현재 값. 범위를 벗어나면 잘립니다.</summary>
    property Position: Integer read GetPosition write SetPosition default 0;
    /// <summary>붙인 컨트롤에 적는 값을 세 자리마다 끊을지(<c>1,234</c>). 기본 False.</summary>
    /// <remarks>
    ///   주의: 델파이의 기본은 True 다. 여기서는 정하지 않은 폼의 글이 달라지지 않게 False 다. 구분 기호는
    ///   <c>FormatSettings.ThousandSeparator</c> 이고, 칸의 글을 읽을 때는 이 값과 관계없이 받아들인다.
    /// </remarks>
    property Thousands: Boolean read FThousands write SetThousands default False;
    /// <summary>끝에서 반대쪽으로 넘어갈지(기본 False).</summary>
    property Wrap: Boolean read FWrap write FWrap default False;

    property Align;
    property Anchors;
    property Enabled;
    property TabOrder;
    property Visible;

    /// <summary>값이 바뀌기 직전 발생합니다.</summary>
    property OnChanging: TNotifyEvent read FOnChanging write FOnChanging;
    /// <summary>단추를 눌렀을 때 발생합니다.</summary>
    property OnClick: TUpDownClickEvent read FOnClick write FOnClick;
  end;

  [ComponentPlatforms(pfidWindows)]
  TUpDown = class(TCustomUpDown)
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.SysUtils,
  Winapi.Windows,   { VK_* · DLGC_WANTARROWS }
  Vcl.UIAutomation;   { UIA_RangeValueValuePropertyId }
{$ENDREGION}

{$REGION 'TUpDown'}

constructor TCustomUpDown.Create(AOwner: TComponent);
begin
  inherited;

  FIncrement := 1;
  FMax := 100;
  FMin := 0;
  FOrientation := udoVertical;
  FPosition := 0;
  FRepeater := TScrollRepeater.Create(Self);
  FRepeater.OnRepeat := RepeatStep;

  Width := 17;
  Height := 22;

  { 주의: 기본은 <b>탭 스톱</b>이다 — Associate 를 붙이지 않은 채로도 조작할 수 있어야 한다.
    Associate 가 지정되면 SetAssociate 가 다시 끈다(그쪽 주석 참조). }
  TabStop := True;
end;

function TCustomUpDown.PrevRect: TRect;
begin
  { VCL 과 같은 뜻으로 맞춘다 — 세로면 '아래' 단추가 감소, 가로면 '왼쪽'이 감소. }
  if FOrientation = udoVertical then
  begin
    Result := Rect(0, Height div 2, Width, Height);
  end
  else
  begin
    Result := Rect(0, 0, Width div 2, Height);
  end;
end;

function TCustomUpDown.NextRect: TRect;
begin
  if FOrientation = udoVertical then
  begin
    Result := Rect(0, 0, Width, Height div 2);
  end
  else
  begin
    Result := Rect(Width div 2, 0, Width, Height);
  end;
end;

function TCustomUpDown.ButtonAt(AX, AY: Integer): TUpDownButton;
begin
  if PtInRect(NextRect, Point(AX, AY)) then
  begin
    Result := udbNext;
  end
  else
  begin
    Result := udbPrev;
  end;
end;

procedure TCustomUpDown.SetAssociate(AValue: TWinControl);
begin
  if FAssociate = AValue then
  begin
    Exit;
  end;

  if Assigned(FAssociate) then
  begin
    FAssociate.LeftKeyTaker := nil;
  end;

  FAssociate := AValue;
  if Assigned(FAssociate) then
  begin
    FAssociate.LeftKeyTaker := AssociateKey;
  end;

  { 로드 중에는 미룬다 — Loaded 가 마지막에 한 번 정한다(그쪽 주석 참조). }
  if not (csLoading in ComponentState) then
  begin
    UpdateTabStop;
  end;

  { 주의: 파괴 알림을 받아 두지 않으면 붙인 컨트롤이 먼저 죽었을 때 허상 포인터가 남는다. }
  if FAssociate <> nil then
  begin
    FAssociate.FreeNotification(Self);
    PushAssociate;
  end;
end;

procedure TCustomUpDown.UpdateTabStop;
begin
  { 주의: <b>키보드 진입점이 둘이면 안 된다.</b> VCL TUpDown 관례대로 Associate 를 붙이면
    그 편집칸이 진입점이다 — 편집칸 다음에 스피너가 또 서면 Tab 이 한 번 더 걸린다.
    반대로 단독으로 놓으면 여기가 유일한 진입점이라 탭 스톱이어야 한다.
    그래서 붙었는지 여부로 가른다. }
  TabStop := not Assigned(FAssociate);
end;

procedure TCustomUpDown.Loaded;
begin
  inherited;

  // 읽는 동안 미뤄 둔 범위 맞춤을 여기서 한 번 한다(SetPosition 참조).
  FPosition := EnsureRange(FPosition, System.Math.Min(FMin, FMax), System.Math.Max(FMin, FMax));
  UpdateTabStop;
end;

procedure TCustomUpDown.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FAssociate) then
  begin
    { 세터를 거친다 — 참조만 끊고 말면 진입점이 사라진 채로 탭 스톱도 아닌 상태가 남는다. }
    SetAssociate(nil);
  end;
end;

procedure TCustomUpDown.PushAssociate;
begin
  if FAssociate = nil then
  begin
    Exit;
  end;

  { 텍스트를 가진 컨트롤이면 값을 그대로 적어 준다 — VCL TUpDown 과 같은 동작. }
  if FAssociate.GetTextLen >= 0 then
  begin
    var LText := PositionText;
    FAssociate.Perform(WM_SETTEXT, 0, NativeInt(PChar(LText)));
  end;
end;

function TCustomUpDown.PositionText: string;
begin
  Result := IntToStr(FPosition);
  if not FThousands or (FormatSettings.ThousandSeparator = #0) then
  begin
    Exit;
  end;

  var LFirst := if FPosition < 0 then 2 else 1;
  var LPlace := Length(Result) - 2;
  while LPlace > LFirst do
  begin
    Insert(FormatSettings.ThousandSeparator, Result, LPlace);
    Dec(LPlace, 3);
  end;
end;

procedure TCustomUpDown.SetThousands(AValue: Boolean);
begin
  if FThousands <> AValue then
  begin
    FThousands := AValue;
    { 읽는 동안에는 자리만 맞춘다: 칸의 글은 값이 정해진 뒤의 것이다 }
    if not (csLoading in ComponentState) then
    begin
      PushAssociate;
    end;
  end;
end;

function TCustomUpDown.TypedNumber(var AValue: Integer): Boolean;
begin
  Result := False;
  if not Assigned(FAssociate) or ([csLoading, csDesigning, csDestroying] * ComponentState <> []) then
  begin
    Exit;
  end;

  var LLen := FAssociate.GetTextLen;
  if LLen <= 0 then
  begin
    Exit;
  end;

  var LText := '';
  SetLength(LText, LLen + 1);
  SetLength(LText, FAssociate.GetTextBuf(PChar(LText), LLen + 1));
  if FormatSettings.ThousandSeparator <> #0 then
  begin
    LText := StringReplace(LText, FormatSettings.ThousandSeparator, '', [rfReplaceAll]);
  end;

  var LTyped: Integer;
  Result := TryStrToInt(Trim(LText), LTyped);
  if Result then
  begin
    AValue := LTyped;
  end;
end;

function TCustomUpDown.GetPosition: Integer;
begin
  Result := FPosition;
  if TypedNumber(Result) then
  begin
    Result := EnsureRange(Result, System.Math.Min(FMin, FMax), System.Math.Max(FMin, FMax));
  end;
end;

procedure TCustomUpDown.AssociateKey(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if not Enabled or (AShift <> []) or (FOrientation <> udoVertical) then
  begin
    Exit;
  end;

  case AKey of
    VK_UP:
      begin
        Step(udbNext);
        AKey := 0;
      end;

    VK_DOWN:
      begin
        Step(udbPrev);
        AKey := 0;
      end;
  end;
end;

procedure TCustomUpDown.SetPosition(AValue: Integer);
begin
  { 주의: .dfm 을 읽는 동안은 맞추지 않는다 — Min·Max·Position 이 어떤 차례로 오든 중간 상태(기본 0..100)로 잘려
    값이 바뀌고 변경 이벤트가 헛되이 돌았다. Loaded 가 한 번 맞춘다. }
  if csLoading in ComponentState then
  begin
    FPosition := AValue;
    Exit;
  end;

  // 하나씩 바꾸는 동안 Min > Max 일 수 있다 — 뒤집힌 범위를 EnsureRange 에 넘기지 않는다.
  AValue := EnsureRange(AValue, System.Math.Min(FMin, FMax), System.Math.Max(FMin, FMax));
  { 칸에 다른 수가 쳐져 있으면 같은 위치를 넣어도 칸의 글을 바꾼다 }
  TypedNumber(FPosition);
  if FPosition = AValue then
  begin
    Exit;
  end;

  if Assigned(FOnChanging) then
  begin
    FOnChanging(Self);
  end;

  var LUIAOld := FPosition;
  FPosition := AValue;
  NotifyUIAProperty(UIA_RangeValueValuePropertyId, LUIAOld, FPosition);
  PushAssociate;
  Invalidate;
end;

procedure TCustomUpDown.SetMin(AValue: Integer);
begin
  if FMin <> AValue then
  begin
    var LNow := FPosition;
    TypedNumber(LNow);
    FMin := AValue;
    SetPosition(LNow);
  end;
end;

procedure TCustomUpDown.SetMax(AValue: Integer);
begin
  if FMax <> AValue then
  begin
    var LNow := FPosition;
    TypedNumber(LNow);
    FMax := AValue;
    SetPosition(LNow);
  end;
end;

destructor TCustomUpDown.Destroy;
begin
  FreeAndNil(FRepeater);
  if Assigned(FAssociate) then
  begin
    FAssociate.LeftKeyTaker := nil;
  end;

  inherited;
end;

procedure TCustomUpDown.RepeatStep(ASender: TObject);
begin
  Step(FRepeatButton);
end;

procedure TCustomUpDown.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  { 커서가 밖으로 나간 뒤 떼도 멈춰야 하므로 좌표를 보지 않는다 }
  FRepeater.Stop;

  inherited;
end;

procedure TCustomUpDown.SetOrientation(AValue: TUpDownOrientation);
begin
  if FOrientation <> AValue then
  begin
    FOrientation := AValue;
    Invalidate;
  end;
end;

procedure TCustomUpDown.Step(AButton: TUpDownButton);
var
  LNew: Integer;
begin
  { 주의: 연결된 칸에 사람이 친 값에서 출발한다 — VCL TUpDown(UDS_SETBUDDYINT)과 같다. 위치만 보면 50 을 치고 ▲ 를
    눌렀을 때 11 이 되어 친 값이 사라졌다. }
  FPosition := GetPosition;

  if AButton = udbNext then
  begin
    LNew := FPosition + FIncrement;
  end
  else
  begin
    LNew := FPosition - FIncrement;
  end;

  { 순환은 범위를 벗어난 순간에만 — 벗어나지 않으면 평범하게 잘린다. }
  if FWrap then
  begin
    if LNew > FMax then
    begin
      LNew := FMin;
    end
    else
    if LNew < FMin then
    begin
      LNew := FMax;
    end;
  end;

  SetPosition(LNew);

  if Assigned(FOnClick) then
  begin
    FOnClick(Self, AButton);
  end;
end;

function TCustomUpDown.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TCustomUpDown.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if not Enabled then
  begin
    Exit;
  end;

  { 세로 배치의 ↑ 와 가로 배치의 → 가 같은 뜻이다(PrevRect/NextRect 의 배치와 맞춘다). }
  case AKey of
    VK_UP, VK_RIGHT, VK_PRIOR:
      begin
        Step(udbNext);
        AKey := 0;
      end;

    VK_DOWN, VK_LEFT, VK_NEXT:
      begin
        Step(udbPrev);
        AKey := 0;
      end;

    VK_HOME:
      begin
        SetPosition(FMin);
        AKey := 0;
      end;

    VK_END:
      begin
        SetPosition(FMax);
        AKey := 0;
      end;
  end;
end;

procedure TCustomUpDown.MouseDown(AButton: TMouseButton; AShift: TShiftState;
  AX, AY: Integer);
begin
  inherited;

  if (AButton <> mbLeft) or not Enabled then
  begin
    Exit;
  end;

  FRepeatButton := ButtonAt(AX, AY);
  Step(FRepeatButton);
  FRepeater.Start;
end;

procedure TCustomUpDown.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  var LBtn := ButtonAt(AX, AY);
  if (not FHot) or (LBtn <> FHotButton) then
  begin
    FHot := True;
    FHotButton := LBtn;
    Invalidate;
  end;
end;

procedure TCustomUpDown.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHot then
  begin
    FHot := False;
    Invalidate;
  end;
end;

procedure TCustomUpDown.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(Theme('bg.input'));

  var LColor := Theme('text');
  if not Enabled then
  begin
    LColor := Theme('text.secondary');
  end;

  { 세로 배치는 캔버스의 기성 스핀 단추를 그대로 쓴다 — 에디트의 화살표와 모양이 같아야 한다. }
  if FOrientation = udoVertical then
  begin
    D2D.DrawSpinButtons(Rect(0, 0, Width, Height), LColor, Theme('border'), CurrentPPI);
  end
  else
  begin
    var LPrev := PrevRect;
    var LNext := NextRect;
    D2D.DrawArrow((LPrev.Left + LPrev.Right) div 2, Height div 2, adLeft, LColor);
    D2D.DrawArrow((LNext.Left + LNext.Right) div 2, Height div 2, adRight, LColor);
    D2D.DrawVLine(Width div 2, MulDiv(2, CurrentPPI, 96), Height - MulDiv(2, CurrentPPI, 96), Theme('border'));
  end;

  { 마우스가 올라간 쪽을 옅게 덮어 어느 단추인지 알려 준다. }
  if FHot and Enabled then
  begin
    var LR := NextRect;
    if FHotButton = udbPrev then
    begin
      LR := PrevRect;
    end;

    D2D.FillRect(LR, Theme('accent'), 0.12);
  end;

  { 키보드 커서 — 여기서 ↑↓ 가 먹힌다는 표시다. 마우스 호버(위 옅은 덮기)와 뜻이 다르다. }
  if Focused and Enabled then
  begin
    D2D.DrawFocusRect(Rect(1, 1, Width - 1, Height - 1), LColor, 0.55);
  end;
end;

{$REGION 'IAccessibleControl'}

function TCustomUpDown.UIARole: TUIARole;
begin
  { 전용 역할이 없다 — 값을 올리고 내리는 성격이 가장 가까운 것은 슬라이더다. }
  Result := urSlider;
end;

function TCustomUpDown.UIAName: string;
begin
  Result := Name;
end;

function TCustomUpDown.UIAValue: string;
begin
  Result := IntToStr(FPosition);
end;

function TCustomUpDown.UIAPatterns: TUIAPatterns;
begin
  Result := [upRangeValue];
end;

function TCustomUpDown.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

function TCustomUpDown.UIARange: TUIARange;
begin
  Result.Min := FMin;
  Result.Max := FMax;
  Result.Value := FPosition;
  Result.SmallChange := FIncrement;
  Result.LargeChange := FIncrement;
  Result.ReadOnly := not Enabled;
end;

procedure TCustomUpDown.UIARangeSetValue(const AValue: Double);
begin
  SetPosition(Round(AValue));
end;

{ 아래는 이 컨트롤에 해당 없는 패턴 — 계약만 채운다. }

procedure TCustomUpDown.UIAInvoke;
begin
end;

function TCustomUpDown.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomUpDown.UIAToggle;
begin
end;

function TCustomUpDown.UIAReadOnly: Boolean;
begin
  Result := not Enabled;
end;

procedure TCustomUpDown.UIASetValue(const AValue: string);
begin
  var LValue := 0;
  if TryStrToInt(AValue, LValue) then
  begin
    SetPosition(LValue);
  end;
end;

function TCustomUpDown.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TCustomUpDown.UIAElementInvoke(const AId: Integer);
begin
end;

procedure TCustomUpDown.UIAElementSelect(const AId: Integer);
begin
end;

procedure TCustomUpDown.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
end;

function TCustomUpDown.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCustomUpDown.UIASelectSelf;
begin
end;

procedure TCustomUpDown.UIAElementToggle(const AId: Integer);
begin
end;

function TCustomUpDown.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCustomUpDown.UIAExpandSelf(const AExpand: Boolean);
begin
end;

{$ENDREGION}

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TUpDown]);

end.
