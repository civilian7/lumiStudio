/// <summary>
///   Counterpart of VCL <c>TUpDown</c> — arrow buttons attached to another control that raise and lower a value.
/// </summary>
/// <remarks>
///   Warning: different from <see cref="TSpinEdit"/>. That one is a control where the input box and arrows are one
///   body; this is a separate control attached to someone else's control (<see cref="TUpDown.Associate"/>).
///   It is there for places where a <c>TEdit</c>+<c>TUpDown</c> pair must be kept as is when moving VCL forms.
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
  /// <summary>Pressed button — counterpart of VCL <c>TUDBtnType</c>.</summary>
  TUpDownButton = (
    udbPrev,
    udbNext
  );

  /// <summary>Arrow arrangement direction.</summary>
  TUpDownOrientation = (
    udoVertical,
    udoHorizontal
  );

  /// <summary>Event that occurs when a button is pressed.</summary>
  /// <param name="ASender">This control.</param>
  /// <param name="AButton">Pressed button (up/down).</param>
  TUpDownClickEvent = procedure(ASender: TObject; AButton: TUpDownButton) of object;

  /// <summary>
  ///   Pair of arrow buttons that raise and lower a value. Also updates the text of the attached control
  ///   (<see cref="Associate"/>).
  /// </summary>
  /// <remarks>
  ///   <para>Warning: it works without an attached control — then only <see cref="Position"/> changes and
  ///   <see cref="OnClick"/> arrives. The caller decides where to use the value.</para>
  ///   <para>Warning: safe even if the attached control is destroyed first — the reference is cut with
  ///   <c>FreeNotification</c>.</para>
  /// </remarks>
  TCustomUpDown = class(TCustomControl, IAccessibleControl)
  private
    FAssociate: TWinControl;
    FHotButton: TUpDownButton;
    FRepeater: TScrollRepeater;     // repeats while held down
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
    { The integer typed in the connected box (not clamped to the range). False if not an integer, and AValue stays }
    function  TypedNumber(var AValue: Integer): Boolean;
    { ↑ and ↓ not used by the connected box raise and lower the value }
    procedure AssociateKey(ASender: TObject; var AKey: Word; AShift: TShiftState);
    procedure SetThousands(AValue: Boolean);
    /// <summary>Text written to the attached control.</summary>
    function  PositionText: string;
    /// <summary>Sets the tab stop according to whether there is an Associate (see the <see cref="SetAssociate"/>
/// comment).</summary>
    procedure UpdateTabStop;
  protected
    /// <summary>Sets the tab stop once after <c>.dfm</c> loading ends.</summary>
    /// <remarks>
    ///   Warning: setting it in the setter makes the value depend on the streaming order. <c>TabStop</c> is declared
    ///   in the ancestor (<c>TCustomControl</c>) and <c>Associate</c> here, so in a <c>.dfm</c> <c>TabStop</c> is
    ///   usually written first — the <c>SetAssociate</c> that runs afterwards silently overwrites the value set in
    ///   the designer. Postponing the computation during loading and doing it once here gives the same result
    ///   whatever order the properties come in.
    /// </remarks>
    procedure Loaded; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    /// <summary>↑↓ (←→ if horizontal) and PgUp/PgDn raise and lower the value. Home/End go to the two ends.</summary>
    /// <remarks>
    ///   Warning: takes the same path as the mouse (<see cref="Step"/>) — with a separate keyboard-only branch, the
    ///   day comes when <c>OnClick</c> arrives from only one side or <see cref="Wrap"/> is applied to only one.
    /// </remarks>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    /// <summary>Receives arrow keys itself without losing them to the form.</summary>
    /// <remarks>
    ///   Warning: <c>DLGC_WANTALLKEYS</c> is not used — it swallows even Tab and blocks tab movement.
    /// </remarks>
    function  WantKeyDlgCode: Word; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    /// <summary>Cuts the reference when the attached control is destroyed (prevents a dangling pointer).</summary>
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;

    { IAccessibleControl }
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    { The below does not apply to this control — no-op implementations to fill the interface contract. }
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

    /// <summary>Raises or lowers the value by one step (applying the range and wrap rules).</summary>
    /// <param name="AButton">Whether to raise or lower.</param>
    procedure Step(AButton: TUpDownButton);
  published
    /// <summary>
    ///   Control the value is also applied to. For a control with text, <see cref="Position"/> is written.
    /// </summary>
    /// <remarks>
    ///   Warning: VCL takes a <c>TWinControl</c> here and reads and writes the text internally.
    ///   It is kept the same here so that <c>Associate = edXxx</c> in a <c>.dfm</c> reads as is.
    /// </remarks>
    property Associate: TWinControl read FAssociate write SetAssociate;
    /// <summary>Amount added or subtracted at once (default 1).</summary>
    property Increment: Integer read FIncrement write FIncrement default 1;
    /// <summary>Maximum (default 100).</summary>
    property Max: Integer read FMax write SetMax default 100;
    /// <summary>Minimum (default 0).</summary>
    property Min: Integer read FMin write SetMin default 0;
    /// <summary>Arrow arrangement (vertical/horizontal).</summary>
    property Orientation: TUpDownOrientation read FOrientation write SetOrientation default udoVertical;
    /// <summary>Current value. Clamped if outside the range.</summary>
    property Position: Integer read GetPosition write SetPosition default 0;
    /// <summary>Whether to group the value written to the attached control by three digits (<c>1,234</c>). Default
/// False.</summary>
    /// <remarks>
    ///   Warning: Delphi's default is True. Here it is False so that the text of forms that do not set it does not
    ///   change. The separator is <c>FormatSettings.ThousandSeparator</c>, and when reading the box's text it is
    ///   accepted regardless of this value.
    /// </remarks>
    property Thousands: Boolean read FThousands write SetThousands default False;
    /// <summary>Whether to wrap from one end to the other (default False).</summary>
    property Wrap: Boolean read FWrap write FWrap default False;

    property Align;
    property Anchors;
    property Enabled;
    property TabOrder;
    property Visible;

    /// <summary>Occurs just before the value changes.</summary>
    property OnChanging: TNotifyEvent read FOnChanging write FOnChanging;
    /// <summary>Occurs when a button is pressed.</summary>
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
