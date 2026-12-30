/// <summary>
///   Chip (tag) control. A rounded pill label with an optional icon and close (x) button.
/// </summary>
unit Vcl.Chip;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  Vcl.ActnList,     { TCustomAction: overriding ActionChange }
  System.Types,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   Themed chip/tag. Raises OnClose on the close button and OnClick on the body.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TChip = class(TCustomControl, IAccessibleControl)
  private
    FAutoSize: Boolean;
    { UpdateWidth is putting in the width: so that its SetBounds does not come back into UpdateWidth. }
    FUpdatingWidth: Boolean;
    FChipColor: TColor;
    FClosable: Boolean;
    FHotClose: Boolean;
    FIconName: string;
    FLangKey: string;

    FOnClose: TNotifyEvent;

    function  CloseRect: TRect;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure SetAutoSize(AValue: Boolean); reintroduce;
    procedure SetChipColor(AValue: TColor);
    procedure SetClosable(AValue: Boolean);
    procedure SetIconName(const AValue: string);
    procedure UpdateWidth;
  public
    /// <summary>
    ///   While designing, automatic width (<see cref="AutoSize"/>) is applied when the bounds change too: the width
    ///   the designer shows must equal the width when the <c>.dfm</c> is read again.
    /// </summary>
    /// <remarks>Warning: not done at runtime: the width the code set is respected until the next text change.
    /// </remarks>
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer); override;
  protected
    /// <summary>Moves the action's icon (ImageName) to IconName. Caption, enabled, hint and visibility are handled by
/// TControl.ActionChange.</summary>
    procedure ActionChange(Sender: TObject; CheckDefaults: Boolean); override;
    procedure ApplyLanguage; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Puts the text passed by <c>AddControl&lt;T&gt;</c> into its own caption.</summary>
    /// <param name="AValue">Text to show.</param>
    /// <returns>Always True.</returns>
    /// <remarks>
    ///   Warning: the ancestor <c>TCustomControl</c> answers that it takes no text; without the override,
    ///   <c>AddControl</c> raises <c>EControlError</c> saying it does not take text.
    /// </remarks>
    function  SetDisplayText(const AValue: string): Boolean; override;
    // IAccessibleControl: UIA button (body click: Invoke → Click/OnClick).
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
  published
    /// <summary>Standard action to link. It runs when pressed and the visibility follows the action.</summary>
    property Action;
    /// <summary>
    ///   If True, the width is adjusted automatically to the caption, icon and close button (default True).
    /// </summary>
    property AutoSize: Boolean read FAutoSize write SetAutoSize default True;
    /// <summary>
    ///   Chip text
    /// </summary>
    property Caption;
    /// <summary>
    ///   Chip background color. If clNone, the theme accent.subtle is used.
    /// </summary>
    property ChipColor: TColor read FChipColor write SetChipColor default clNone;
    /// <summary>
    ///   Whether to show the close (x) button
    /// </summary>
    property Closable: Boolean read FClosable write SetClosable default False;
    /// <summary>
    ///   Name of the SVG icon on the left
    /// </summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   Localization key. When set, ApplyLanguage updates the Caption.
    /// </summary>
    property LangKey: string read FLangKey write FLangKey;

    /// <summary>
    ///   Occurs when the close button is clicked
    /// </summary>
    property OnClose: TNotifyEvent read FOnClose write FOnClose;

    /// <summary>Warning: the default is True: this control sits on top of the background and is not the background.
    ///   Leaving the ancestor's default (False) leaves a differently colored square just where this control is
    ///   whenever the parent paints with a token other than <c>Theme('bg')</c>.</summary>
    property Transparent default True;  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Style,
  System.Lang,
  Vcl.Svg;
{$ENDREGION}

const
  { 주의: 전부 96DPI 논리값 — 폭 계산(UpdateWidth)·그리기·닫기 히트(CloseRect)가 같은 Sc() 로 올린다. }
  CPadH = 10;
  CIconSize = 14;
  CIconGap = 5;
  CCloseSize = 14;
  CCloseGap = 4;

  { hover 전환용 부분 ID — ChangeHotPart/PartHoverAlpha 참조. }
  CPartClose = 0;
  CPartBody = 1;

{$REGION 'TChip'}

constructor TChip.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 기본이 투명 — 선언부 Transparent 의 설명 참조. 필드는 조상의 private 이라 세터로 준다. }
  Transparent := True;

  FAutoSize := True;
  FChipColor := clNone;
  FClosable := False;
  Height := 24;
  Width := 80;
  MinHeight := 18;
  MinWidth := 24;
end;

procedure TChip.ActionChange(Sender: TObject; CheckDefaults: Boolean);
begin
  inherited;

  if not (Sender is TCustomAction) then
  begin
    Exit;
  end;

  var LAct := TCustomAction(Sender);
  if (LAct.ImageName <> '') and (not CheckDefaults or (IconName = '')) then
  begin
    IconName := LAct.ImageName;
  end;
end;

procedure TChip.ApplyLanguage;
begin
  if FLangKey <> '' then
  begin
    Caption := SLang(FLangKey);
  end;
end;

function TChip.CloseRect: TRect;
begin
  if not FClosable then
  begin
    Exit(TRect.Empty);
  end;

  var LY := (Height - Sc(CCloseSize)) div 2;
  Result := Rect(Width - Sc(CPadH) - Sc(CCloseSize), LY, Width - Sc(CPadH), LY + Sc(CCloseSize));
end;

procedure TChip.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;

  { 본체 호버도 함께 지운다 — 닫기 버튼 호버만 지우면 본체에서 빠져나갈 때 강조가 남는다. }
  FHotClose := False;
  ChangeHotPart(NO_PART);
  Invalidate;
end;

procedure TChip.SetAutoSize(AValue: Boolean);
begin
  if FAutoSize <> AValue then
  begin
    FAutoSize := AValue;
    UpdateWidth;
  end;
end;

function TChip.SetDisplayText(const AValue: string): Boolean;
begin
  Caption := AValue;
  Result := True;
end;

procedure TChip.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  UpdateWidth;
  Invalidate;
end;

procedure TChip.SetChipColor(AValue: TColor);
begin
  if FChipColor <> AValue then
  begin
    FChipColor := AValue;
    Invalidate;
  end;
end;

procedure TChip.SetClosable(AValue: Boolean);
begin
  if FClosable <> AValue then
  begin
    FClosable := AValue;
    UpdateWidth;
    Invalidate;
  end;
end;

procedure TChip.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    UpdateWidth;
    Invalidate;
  end;
end;

procedure TChip.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
begin
  inherited;

  if FAutoSize and not FUpdatingWidth and (Align = alNone) and (csDesigning in ComponentState) and
     not (csLoading in ComponentState) then
  begin
    UpdateWidth;
  end;
end;

procedure TChip.UpdateWidth;
begin
  if not FAutoSize or FUpdatingWidth then
  begin
    Exit;
  end;

  var LW := Sc(CPadH) * 2 + MeasureTextWidth(Caption);
  if FIconName <> '' then
    Inc(LW, Sc(CIconSize) + Sc(CIconGap));

  if FClosable then
    Inc(LW, Sc(CCloseSize) + Sc(CCloseGap));

  FUpdatingWidth := True;
  try
    Width := Max(MinWidth, LW);
  finally
    FUpdatingWidth := False;
  end;
end;

procedure TChip.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and FClosable and CloseRect.Contains(Point(AX, AY)) then
  begin
    if Assigned(FOnClose) then
      FOnClose(Self);

    Exit;
  end;

  inherited;
end;

procedure TChip.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  var LHot := FClosable and CloseRect.Contains(Point(AX, AY));
  if LHot <> FHotClose then
  begin
    FHotClose := LHot;
    Invalidate;
  end;

  { 본체와 닫기 X 는 <b>하는 일이 다른 두 과녁</b>이라 강조도 갈라야 한다 — 한 덩어리로
    묶으면 지금 손을 떼면 칩이 열리는지 지워지는지 알 수 없다. }
  if LHot then
  begin
    ChangeHotPart(CPartClose);
  end
  else
  begin
    ChangeHotPart(CPartBody);
  end;

  inherited;
end;

procedure TChip.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 둥근 모서리 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 네 귀퉁이에 직전 내용이 남는다. }
  D2D.Clear(ParentBgColor);

  { 상태 산정 — 비활성 > 일반 }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end;

  var LStyle := ResolvedStyle(LState);

  { backdrop — 둥근 모서리 바깥의 <b>호스트 배경</b>이다. 칩 색과 무관하므로 부모가 칠한 색을 쓴다
    (Transparent 기본 True — 그러지 않으면 칩 둘레에 색이 다른 네모가 남는다). }
  D2D.Clear(BackgroundColor(Theme('bg')));

  var LBg := FChipColor;
  if LBg = clNone then
    LBg := Theme('accent.subtle');

  { 칩 pill box — 스타일 Bg/Radius 지정 시 교체(미지정이면 기존 색/Height div 2) }
  var LRadius := PickInt(LStyle.Radius, Height div 2);
  var LChipBg: TColor;
  if ResolveStyleColor(LStyle.Bg, LBg, LChipBg) then
  begin
    D2D.FillRoundRect(ClientRect, LRadius, LChipBg);
  end;

  { 본체 호버 — 필 위를 아주 옅게 덮는다. 배경색을 갈아 끼우지 않으므로 ChipColor 를
    지정한 칩도 자기 색을 그대로 유지한다. }
  var LBodyAlpha := PartHoverAlpha(CPartBody) * 0.10;
  if LBodyAlpha > 0.001 then
  begin
    D2D.FillRoundRect(ClientRect, LRadius, Theme('text'), LBodyAlpha);
  end;

  var LFg := Theme('text');
  var LTextX := Sc(CPadH);

  { 아이콘 }
  if FIconName <> '' then
  begin
    var LIcon := SvgIcons.Get(FIconName);
    if LIcon <> nil then
    begin
      LIcon.Draw(D2D, LTextX, (Height - Sc(CIconSize)) div 2, Sc(CIconSize), LFg);
      Inc(LTextX, Sc(CIconSize) + Sc(CIconGap));
    end;
  end;

  { 텍스트 — 폰트/색 스타일 적용(미지정 시 기존 유지) }
  var LTextRight := Width - Sc(CPadH);
  if FClosable then
    LTextRight := Width - Sc(CPadH) - Sc(CCloseSize) - Sc(CCloseGap);

  StyleApplyFont(LStyle);

  var LTextDraw: Boolean;
  var LTextCol := StyleTextColor(LStyle, LFg, LTextDraw);
  if LTextDraw then
  begin
    D2D.DrawTextRect(Rect(LTextX, 0, LTextRight, Height), Caption, taLeftJustify, LTextCol, 1.0, 0);
  end;

  { 닫기 버튼 }
  if FClosable then
  begin
    var LCR := CloseRect;

    { hover 배경은 진행률만큼 차오르고 빠진다. }
    var LHotAlpha := PartHoverAlpha(CPartClose) * 0.15;
    if LHotAlpha > 0.001 then
    begin
      D2D.FillCircle(LCR.CenterPoint.X, LCR.CenterPoint.Y, Sc(CCloseSize) div 2,
        Theme('text').AdjustBrightness(0), LHotAlpha);
    end;

    var LClose := SvgIcons.Get('close');
    if LClose <> nil then
      LClose.Draw(D2D, LCR.Left, LCR.Top, Sc(CCloseSize), LFg);
  end;
end;

function TChip.UIARole: TUIARole;
begin
  Result := urButton;
end;

function TChip.UIAName: string;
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

function TChip.UIAValue: string;
begin
  Result := '';
end;

function TChip.UIAPatterns: TUIAPatterns;
begin
  Result := [upInvoke];
end;

function TChip.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TChip.UIAInvoke;
begin
  // 본체 클릭 시 OnClick 발생 — Click 은 TControl 이 OnClick 을 디스패치.
  Click;
end;

function TChip.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TChip.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TChip.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TChip.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — 무동작.
end;

function TChip.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TChip.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TChip.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TChip.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TChip.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TChip.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TChip.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TChip.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TChip.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TChip.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TChip.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
