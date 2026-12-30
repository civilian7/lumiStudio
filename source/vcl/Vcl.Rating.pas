/// <summary>
///   Star rating control. Shows and enters an integer rating with star icons.
/// </summary>
unit Vcl.Rating;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,   { VK_* · DLGC_WANTARROWS }
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>Rating icon shape.</summary>
  TRatingShape = (
    rshStar,
    rshHeart,
    rshCircle
  );

  /// <summary>
  ///   Themed star rating control. The rating is chosen with the mouse, with a hover preview.
  ///   Turning on <see cref="AllowHalf"/> allows entry in steps of 0.5.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TRating = class(TCustomControl, IAccessibleControl)
  private
    FActiveColor: TColor;
    FAllowHalf: Boolean;
    FCount: Integer;
    FHoverHalves: Integer;   // hover preview (in halves). 0 = no hover
    FIconSize: Integer;
    FReadOnly: Boolean;
    FShape: TRatingShape;
    FHalves: Integer;        // actual stored value (in halves, 0..FCount*2)

    FOnChange: TNotifyEvent;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure DrawShape(AX, AY, ASize: Integer; AColor: TColor);
    function  GetValue: Integer;
    function  GetValueF: Single;
    procedure SetActiveColor(AValue: TColor);
    procedure SetAllowHalf(AValue: Boolean);
    procedure SetCount(AValue: Integer);
    procedure SetHalves(AValue: Integer);
    procedure SetIconSize(AValue: Integer);
    procedure SetShape(AValue: TRatingShape);
    procedure SetValue(AValue: Integer);
    procedure WMGetDlgCode(var AMessage: TWMGetDlgCode); message WM_GETDLGCODE;
    procedure SetValueF(AValue: Single);
    procedure UpdateSize;
    /// <summary>The value (in halves) at an X coordinate. Only even numbers when AllowHalf is off.</summary>
    function  HalvesAtX(AX: Integer): Integer;
  protected
    /// <summary>The arrows raise and lower the score.</summary>
    /// <remarks>
    ///   Warning: a control that picks a value could not be changed from the keyboard: it is of the same
    ///   family as sliders and spinners but could only be rated with the mouse. Hitting exactly three of five stars
    ///   is not easy even with a mouse.
    ///   <para>Even when halves are used (<see cref="AllowHalf"/>), the arrows move one whole at a time;
    ///   halves are with Shift. If fine movement were the default, reaching the end would take twice the
    ///   effort.</para>
    /// </remarks>
    /// <param name="AKey">The virtual key code pressed. Cleared to 0 if handled.</param>
    /// <param name="AShift">Modifier key state.</param>
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure DoEnter; override;
    procedure DoExit; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    // IAccessibleControl: exposes the rating as a UIA RangeValue pattern (0..Count).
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

    /// <summary>
    ///   Rating in steps of 0.5. Rounded to an integer if <see cref="AllowHalf"/> is off.
    /// </summary>
    /// <remarks>
    ///   Warning: the actual storage is an integer in halves. <see cref="Value"/> is the number of fully
    ///   filled stars (rounded down), so at 2.5 <c>Value</c> is 2; counting a half-filled star as "filled" would
    ///   make sorting by rating in a list disagree with the screen.
    ///   <see cref="Value"/> is published and streamed to the form file; this property is runtime only (if both were
    ///   published they would overwrite each other in the form file).
    /// </remarks>
    property ValueF: Single read GetValueF write SetValueF;
  published
    /// <summary>
    ///   Color of filled stars. With clNone the theme accent is used.
    /// </summary>
    property ActiveColor: TColor read FActiveColor write SetActiveColor default clNone;
    /// <summary>
    ///   If True, entry and display are in halves (0.5). Default False (integers only).
    /// </summary>
    /// <remarks>
    ///   Warning: turning it off rounds the current value up to an integer. Lowering 2.5 to 2 would change
    ///   the user's rating downward, so preserving by rounding up is less surprising.
    /// </remarks>
    property AllowHalf: Boolean read FAllowHalf write SetAllowHalf default False;
    /// <summary>
    ///   Number of stars (default 5)
    /// </summary>
    property Count: Integer read FCount write SetCount default 5;
    /// <summary>
    ///   Icon shape (star, heart, circle). Star by default.
    /// </summary>
    property Shape: TRatingShape read FShape write SetShape default rshStar;
    /// <summary>
    ///   Size of a star icon (logical pixels at 96 DPI, default 18). Grows by the current scale on screen.
    /// </summary>
    property IconSize: Integer read FIconSize write SetIconSize default 18;
    /// <summary>
    ///   If True, no input (display only)
    /// </summary>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;
    /// <summary>
    ///   Current rating (0 to Count). With halves it is the number fully filled (rounded down);
    ///   use <see cref="ValueF"/> for the exact value.
    /// </summary>
    property Value: Integer read GetValue write SetValue default 0;

    /// <summary>
    ///   Occurs when the rating changes
    /// </summary>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;

    /// <summary>Warning: the default is True: this control is something laid on a background, not a
    ///   background. Keeping the ancestor's default (False) would leave a differently colored square only where
    ///   this control is whenever the parent paints with a token other than <c>Theme('bg')</c>.</summary>
    property Transparent default True;  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Style,
  Vcl.Svg,
  Vcl.UIAutomation;   { UIA_RangeValueValuePropertyId }
{$ENDREGION}

const
  CGap = 3;
  CPad = 2;

{$REGION 'TRating'}

constructor TRating.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 기본이 투명 — 선언부 Transparent 의 설명 참조. 필드는 조상의 private 이라 세터로 준다. }
  Transparent := True;

  { 값을 고르는 컨트롤이다 — 키보드로 닿을 수 있어야 한다. }
  TabStop := True;

  FActiveColor := clNone;
  FAllowHalf := False;
  FCount := 5;
  FHoverHalves := 0;
  FIconSize := 18;
  FReadOnly := False;
  FShape := rshStar;
  FHalves := 0;
  UpdateSize;
end;

procedure TRating.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  if FHoverHalves <> 0 then
  begin
    FHoverHalves := 0;
    Invalidate;
  end;
end;

function TRating.GetValue: Integer;
begin
  // 완전히 채워진 개수 — 반개는 세지 않는다(내림).
  Result := FHalves div 2;
end;

function TRating.GetValueF: Single;
begin
  Result := FHalves / 2;
end;

procedure TRating.SetValueF(AValue: Single);
begin
  // 0.5 단위로 반올림해 반개 정수로 환산한다.
  SetHalves(Round(AValue * 2));
end;

procedure TRating.SetHalves(AValue: Integer);
begin
  AValue := EnsureRange(AValue, 0, FCount * 2);

  // 반개를 허용하지 않으면 짝수(=정수 개)로 올림한다.
  if not FAllowHalf and Odd(AValue) then
  begin
    Inc(AValue);
  end;

  if FHalves = AValue then
  begin
    Exit;
  end;

  { 주의: UIARange.Value 가 FHalves / 2 다 — 보고와 통지가 갈리면 안 되므로 같은 식을 쓴다. }
  var LUIAOld := FHalves / 2;
  FHalves := AValue;
  Invalidate;
  NotifyUIAProperty(UIA_RangeValueValuePropertyId, LUIAOld, FHalves / 2);

  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

procedure TRating.SetAllowHalf(AValue: Boolean);
begin
  if FAllowHalf = AValue then
  begin
    Exit;
  end;

  FAllowHalf := AValue;

  { 주의: 끄는 순간 현재 값이 반개면 올려서 정수로 맞춘다. 내리면 사용자가 준 평가가
    낮아지는 쪽으로 바뀌어 더 놀랍다. }
  if not FAllowHalf and Odd(FHalves) then
  begin
    SetHalves(FHalves + 1);
  end;

  Invalidate;
end;

procedure TRating.SetShape(AValue: TRatingShape);
begin
  if FShape <> AValue then
  begin
    FShape := AValue;
    Invalidate;
  end;
end;

procedure TRating.SetActiveColor(AValue: TColor);
begin
  if FActiveColor <> AValue then
  begin
    FActiveColor := AValue;
    Invalidate;
  end;
end;

procedure TRating.SetCount(AValue: Integer);
begin
  AValue := Max(1, AValue);
  if FCount <> AValue then
  begin
    FCount := AValue;
    if FHalves > FCount * 2 then
      FHalves := FCount * 2;

    UpdateSize;
  end;
end;

procedure TRating.SetIconSize(AValue: Integer);
begin
  AValue := Max(8, AValue);
  if FIconSize <> AValue then
  begin
    FIconSize := AValue;
    UpdateSize;
  end;
end;

procedure TRating.SetValue(AValue: Integer);
begin
  SetHalves(EnsureRange(AValue, 0, FCount) * 2);
end;

procedure TRating.UpdateSize;
begin
  // 주의: IconSize·CPad·CGap 은 96DPI 논리값이다 — 그리기·히트 판정과 같은 Sc() 경로로 올린다.
  Width := Sc(CPad) * 2 + FCount * Sc(FIconSize) + (FCount - 1) * Sc(CGap);
  Height := Sc(CPad) * 2 + Sc(FIconSize);
  Invalidate;
end;

function TRating.HalvesAtX(AX: Integer): Integer;
begin
  var LPad := Sc(CPad);
  var LIcon := Sc(FIconSize);

  if AX < LPad then
  begin
    Exit(0);
  end;

  var LStep := LIcon + Sc(CGap);
  var LIndex := (AX - LPad) div LStep;          // 0-based 아이콘 인덱스
  var LWithin := (AX - LPad) - LIndex * LStep;  // 그 아이콘 안에서의 x

  // 주의: 히트 판정은 렌더와 같은 기하를 쓴다(CPad·FIconSize·CGap) — 따로 계산하면
  //   보이는 채움과 클릭 결과가 어긋난다.
  Result := (LIndex + 1) * 2;
  if FAllowHalf and (LWithin < LIcon div 2) then
  begin
    Dec(Result);   // 아이콘 왼쪽 절반 = 반개
  end;

  Result := EnsureRange(Result, 0, FCount * 2);
end;

procedure TRating.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and not FReadOnly then
  begin
    var LNew := HalvesAtX(AX);

    { 같은 값을 다시 누르면 해제(0). }
    if LNew = FHalves then
    begin
      SetHalves(0);
    end
    else
    begin
      SetHalves(LNew);
    end;
  end;

  inherited;
end;

procedure TRating.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  if not FReadOnly then
  begin
    var LHover := HalvesAtX(AX);
    if LHover <> FHoverHalves then
    begin
      FHoverHalves := LHover;
      Invalidate;
    end;
  end;

  inherited;
end;

procedure TRating.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 상태 산정 — 비활성 > 일반(별 글리프 자체는 기존 유지, box 배경만 스타일). }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end;

  var LStyle := ResolvedStyle(LState);

  { 배경 — 스타일 Bg 지정 시 교체(미지정이면 Theme('bg') = 회귀 0) }
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, BackgroundColor(Theme('bg')), LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  var LActive := FActiveColor;
  if LActive = clNone then
    LActive := Theme('accent');

  var LInactive := Theme('text.disabled');

  { 호버 중이면 호버 값까지, 아니면 현재 값까지 채운다(반개 단위). }
  var LFilled := FHalves;
  if FHoverHalves > 0 then
    LFilled := FHoverHalves;

  var LPad := Sc(CPad);
  var LIcon := Sc(FIconSize);
  var LGap := Sc(CGap);

  for var I := 0 to FCount - 1 do
  begin
    var LX := LPad + I * (LIcon + LGap);
    var LFullHalves := (I + 1) * 2;   // 이 아이콘이 꽉 차려면 필요한 반개 수

    if LFilled >= LFullHalves then
    begin
      DrawShape(LX, LPad, LIcon, LActive);
      Continue;
    end;

    if LFilled = LFullHalves - 1 then
    begin
      { 반개 — 비활성 전체를 깔고, <b>왼쪽 절반만 클립</b>해 활성색으로 덮는다.
        주의: 축정렬 클립이라 텍스트·글리프 품질에 영향이 없다(PushLayer 와 달리 알파 중간
        표면을 만들지 않는다 — 프로젝트 공통 교훈). }
      DrawShape(LX, LPad, LIcon, LInactive);

      D2D.PushClip(Rect(LX, LPad, LX + LIcon div 2, LPad + LIcon));
      try
        DrawShape(LX, LPad, LIcon, LActive);
      finally
        D2D.PopClip;
      end;

      Continue;
    end;

    DrawShape(LX, LPad, LIcon, LInactive);
  end;

  { 주의: 키보드로 들어와 있음을 알린다 — 값을 바꿀 수 있는 상태인지 보이지 않으면
    화살표를 눌러 볼 생각을 하지 못한다. }
  if Focused then
  begin
    D2D.DrawFocusRect(Rect(1, 1, Width - 1, Height - 1), Theme('accent'));
  end;
end;

{ 아이콘 한 개를 현재 Shape 로 그린다. }
procedure TRating.DrawShape(AX, AY, ASize: Integer; AColor: TColor);
begin
  case FShape of
    rshCircle:
      begin
        var LR := ASize div 2;
        D2D.FillCircle(AX + LR, AY + LR, LR - 1, AColor);
      end;

    rshHeart:
      begin
        { 주의: 하트는 폴리곤으로 채운다. 선 조합은 이음매가 벌어진다(TimeLine 마름모·
          체크 글리프에서 겪은 것과 같은 이유).
          매개변수 하트 곡선을 32스텝으로 샘플링해 18px 에서도 매끈하게 보이게 한다. }
        const CSteps = 32;
        var LPts: TArray<TPoint>;
        SetLength(LPts, CSteps);

        var LCx := AX + ASize / 2;
        var LCy := AY + ASize / 2;
        var LScale := ASize / 34;   // 곡선의 대략 폭 32 를 아이콘 크기에 맞춘다

        for var I := 0 to CSteps - 1 do
        begin
          var LT := 2 * Pi * I / CSteps;
          var LSin := Sin(LT);
          var LPx := 16 * LSin * LSin * LSin;
          var LPy := 13 * Cos(LT) - 5 * Cos(2 * LT) - 2 * Cos(3 * LT) - Cos(4 * LT);

          LPts[I].X := Round(LCx + LPx * LScale);
          LPts[I].Y := Round(LCy - LPy * LScale);   // 화면 y 는 아래로 증가 — 부호를 뒤집는다
        end;

        D2D.FillPolygon(LPts, AColor);
      end;
  else
    begin
      var LStar := SvgIcons.Get('star');
      if LStar <> nil then
      begin
        LStar.Draw(D2D, AX, AY, ASize, AColor);
      end;
    end;
  end;
end;

function TRating.UIARole: TUIARole;
begin
  Result := urSlider;
end;

function TRating.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TRating.UIAValue: string;
begin
  // Value 패턴 미지원(RangeValue 만 지원) — 무해.
  Result := '';
end;

function TRating.UIAPatterns: TUIAPatterns;
begin
  Result := [upRangeValue];
end;

function TRating.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TRating.UIAInvoke;
begin
  // 별점은 Invoke 패턴 미지원 — 무동작.
end;

function TRating.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TRating.UIAToggle;
begin
  // 별점은 Toggle 패턴 미지원 — 무동작.
end;

function TRating.UIAReadOnly: Boolean;
begin
  // 별점은 ReadOnly 프로퍼티가 켜졌을 때만 읽기 전용(UIARangeSetValue 도 FReadOnly 를 가드한다).
  Result := FReadOnly;
end;

procedure TRating.UIASetValue(const AValue: string);
begin
  // (문자열) Value 패턴 미지원 — RangeValue 의 SetValue(Double) 로 값을 바꾼다.
end;

function TRating.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TRating.UIAElementInvoke(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TRating.UIAElementSelect(const AId: Integer);
begin
  // 단일 요소 — 내부 요소 없음.
end;

procedure TRating.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 단일요소 — 확장/축소 개념 없음(no-op).
end;

function TRating.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TRating.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TRating.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TRating.UIARange: TUIARange;
begin
  Result.Value := FHalves / 2;
  Result.Min := 0;
  Result.Max := FCount;
  // 반개를 허용하면 보조 기술의 증감 단위도 0.5 여야 한다.
  if FAllowHalf then
  begin
    Result.SmallChange := 0.5;
  end
  else
  begin
    Result.SmallChange := 1;
  end;

  if FCount > 0 then
  begin
    Result.LargeChange := FCount / 10;
  end
  else
  begin
    Result.LargeChange := 0;
  end;
  Result.ReadOnly := FReadOnly;
end;

procedure TRating.UIARangeSetValue(const AValue: Double);
begin
  // SetValue 가 EnsureRange 로 0..FCount 클램프를 수행한다. ReadOnly 면 SetValue 가
  // 자체적으로 막지 않으므로(디자인상 마우스 입력만 FReadOnly 를 검사) 여기서 가드한다.
  if FReadOnly then
  begin
    Exit;
  end;

  ValueF := AValue;   // 0.5 단위로 반올림 후 클램프
end;

function TRating.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원(no-op).
  Result := False;
end;

procedure TRating.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}


{$REGION 'TRating (키보드)'}
procedure TRating.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  { 반개 단위를 허용해도 화살표는 한 개씩 — 잘게 움직이는 것이 기본이면 손이 두 배로 든다. }
  var LStep: Single := 1.0;
  if FAllowHalf and (ssShift in AShift) then
  begin
    LStep := 0.5;
  end;

  case AKey of
    VK_LEFT, VK_DOWN:
    begin
      ValueF := Max(0, ValueF - LStep);
      AKey := 0;
    end;

    VK_RIGHT, VK_UP:
    begin
      ValueF := Min(FCount, ValueF + LStep);
      AKey := 0;
    end;

    VK_HOME:
    begin
      ValueF := 0;
      AKey := 0;
    end;

    VK_END:
    begin
      ValueF := FCount;
      AKey := 0;
    end;

    VK_DELETE, VK_BACK:
    begin
      { 매긴 점수를 지운다 — 0 은 "매기지 않음" 이다. }
      ValueF := 0;
      AKey := 0;
    end;
  end;

  inherited KeyDown(AKey, AShift);
end;

procedure TRating.DoEnter;
begin
  inherited DoEnter;

  Invalidate;
end;

procedure TRating.DoExit;
begin
  Invalidate;

  inherited DoExit;
end;

procedure TRating.WMGetDlgCode(var AMessage: TWMGetDlgCode);
begin
  inherited;

  { 없으면 화살표가 KeyDown 에 닿지 않는다 — 대화상자 관리자가 먼저 가로챈다. }
  AMessage.Result := AMessage.Result or DLGC_WANTARROWS;
end;
{$ENDREGION}

end.
