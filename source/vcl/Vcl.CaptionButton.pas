/// <summary>
///   캡션바용 커스텀 버튼 컨트롤. 최소/최대/닫기/테마 등 다양한 용도로 사용.
/// </summary>
unit Vcl.CaptionButton;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  Vcl.WinControls,
  Vcl.WinForms,
  Winapi.D2D1,      // ID2D1Bitmap — 앱 아이콘 캐시
  Winapi.Messages,
  Winapi.Windows,
  Vcl.AnimTypes,
  Vcl.Controls,
  Vcl.Direct2D,
  System.Lang,
  Vcl.Themes,
  Vcl.Svg,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   캡션 버튼 종류
  /// </summary>
  TCaptionBarButtonKind = (
    cbkMinimize,   /// 최소화
    cbkMaximize,   /// 최대화/복원
    cbkClose,      /// 닫기
    cbkTheme,      /// 테마 토글
    cbkMenu,       /// 햄버거 메뉴
    cbkAppIcon,    /// 프로그램 아이콘 (SVG)
    cbkCustom      /// 사용자 정의
  );

  /// <summary>
  ///   캡션바 버튼. SVG 아이콘 또는 커스텀 드로잉을 지원합니다.
  /// </summary>
  TCaptionBarButton = class(TCustomControl, IAccessibleControl)
  private
    FAppIconBmp: ID2D1Bitmap;
    FAppIconHandle: HICON;
    FAppIconSize: Integer;
    { 주의: <c>Caption</c> 의 캐시 — 주인은 <c>TControl.Caption</c>, 갱신은 <c>CMTextChanged</c> 뿐. }
    FCaption: string;
    FDragging: Boolean;
    FDropdown: Boolean;
    FHover: Boolean;
    FInactive: Boolean;
    FKind: TCaptionBarButtonKind;
    FLastDeviceGen: Cardinal;
    FMouseDownPos: TPoint;
    FPressed: Boolean;
    FSvgIcon: string;

    FOnAction: TProc;
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;

    /// <summary>폼/애플리케이션 아이콘을 그린다. 아이콘이 없거나 변환에 실패하면 False.</summary>
    function  DrawAppIcon: Boolean;
    function  FindParentForm: TWinForm;
    function  GetCloseHoverColor: TColor;
    function  GetEffectiveIcon: string;
    function  GetHoverColor: TColor;
    function  GetIconColor: TColor;
    procedure SetKind(AValue: TCaptionBarButtonKind);
    procedure SetSvgIcon(const AValue: string);
  protected
    procedure CMMouseEnter(var AMessage: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var AMessage: TMessage); message CM_MOUSELEAVE;
    procedure Click; override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    // IAccessibleControl — 폼 캡션 버튼(최소/최대/닫기/커스텀)을 UIA Button + Invoke 로 노출.
    // 이름은 종류별 힌트(최소화/최대화/닫기 등) 또는 캡션. 각 버튼이 자체 HWND 컨트롤이므로
    // 캡션바 트리에 개별 요소로 자동 노출된다.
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

    /// <summary>
    ///   버튼 캡션. 설정하면 텍스트를 렌더링합니다.
    /// </summary>
    property Caption;
    /// <summary>
    ///   True이면 우측에 드롭다운 화살표를 표시합니다.
    /// </summary>
    property Dropdown: Boolean read FDropdown write FDropdown;
    /// <summary>
    ///   비활성 상태. True이면 아이콘이 흐리게 표시됩니다.
    /// </summary>
    property Inactive: Boolean read FInactive write FInactive;
    /// <summary>
    ///   버튼 종류. 내장 아이콘과 호버 색상이 자동 결정됩니다.
    /// </summary>
    property Kind: TCaptionBarButtonKind read FKind write SetKind;
    /// <summary>
    ///   SVG 아이콘 레지스트리 이름. 비어있으면 내장 드로잉을 사용합니다.
    /// </summary>
    property SvgIcon: string read FSvgIcon write SetSvgIcon;

    /// <summary>
    ///   클로저 기반 클릭 핸들러. OnClick보다 우선 실행됩니다.
    /// </summary>
    property OnAction: TProc read FOnAction write FOnAction;
    property OnClick;
  end;

implementation

uses
  Vcl.ButtonRender,   { DrawDropChevronAt — 드롭다운 꺾쇠 공용 글리프 }
  Vcl.Style;

const
  CLR_CLOSE_HOVER      = $2311E8;
  CLR_CLOSE_HOVER_TEXT = $FFFFFF;
  CLR_BTN_HOVER_DARK   = $3E3E3E;
  CLR_BTN_HOVER_LIGHT  = $D8D8D8;

{$REGION 'TCaptionBarButton'}

procedure TCaptionBarButton.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  FCaption := Caption;

  { 글자가 곧 폭이다 — 다시 그린다. }
  Invalidate;
end;

constructor TCaptionBarButton.Create(AOwner: TComponent);
begin
  inherited;

  FKind := cbkCustom;
  FHover := False;
  FPressed := False;
  FSvgIcon := '';
  Color := Theme('caption.bg');
  ShowHint := True;
  Width := 46;
  Height := 30;
end;

procedure TCaptionBarButton.Click;
begin
  if Assigned(FOnAction) then
    FOnAction
  else
    inherited;
end;

procedure TCaptionBarButton.CMMouseEnter(var AMessage: TMessage);
begin
  inherited;

  FHover := True;
  ChangeVisualState(ssHover);
  Invalidate;
end;

procedure TCaptionBarButton.CMMouseLeave(var AMessage: TMessage);
begin
  inherited;

  FHover := False;
  FPressed := False;
  ChangeVisualState(ssNormal);
  Invalidate;
end;

function TCaptionBarButton.FindParentForm: TWinForm;
begin
  var LCtrl := Self.Parent;
  while LCtrl <> nil do
  begin
    if LCtrl is TWinForm then
      Exit(TWinForm(LCtrl));
    LCtrl := LCtrl.Parent;
  end;

  Result := nil;
end;

function TCaptionBarButton.GetCloseHoverColor: TColor;
begin
  Result := CLR_CLOSE_HOVER;
end;

function TCaptionBarButton.GetEffectiveIcon: string;
var
  LForm: TWinForm;
begin
  if FSvgIcon <> '' then
    Exit(FSvgIcon);

  case FKind of
  cbkMinimize:
    Result := 'window-minimize';
  cbkClose:
    Result := 'window-close';
  cbkMenu:
    Result := 'menu';
  cbkAppIcon:
    Result := 'database';
  cbkMaximize:
    begin
      LForm := FindParentForm;
      if (LForm <> nil) and LForm.HandleAllocated and IsZoomed(LForm.Handle) then
      begin
        Result := 'window-restore';
        Hint := SLangDef('caption.restore', '이전 크기로 복원');
      end
      else
      begin
        Result := 'window-maximize';
        Hint := SLangDef('caption.maximize', '최대화');
      end;
    end;
  cbkTheme:
    begin
      if IsDarkTheme then
        Result := 'theme-light'
      else
        Result := 'theme-dark';
    end;
  else
    Result := '';
  end;
end;

function TCaptionBarButton.GetHoverColor: TColor;
begin
  if FKind = cbkClose then
    Result := GetCloseHoverColor
  else
  if IsDarkTheme then
    Result := CLR_BTN_HOVER_DARK
  else
    Result := CLR_BTN_HOVER_LIGHT;
end;

function TCaptionBarButton.GetIconColor: TColor;
begin
  if FHover and (FKind = cbkClose) then
    Result := CLR_CLOSE_HOVER_TEXT
  else
  if FHover then
  begin
    if IsDarkTheme then
      Result := $FFFFFF
    else
      Result := $000000;
  end
  else
  if FInactive then
    Result := Theme('text.disabled')
  else
    Result := Theme('text');
end;

procedure TCaptionBarButton.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;

  if AButton = mbLeft then
  begin
    FPressed := True;
    FDragging := False;
    FMouseDownPos := Point(AX, AY);
    Invalidate;
  end;
end;

procedure TCaptionBarButton.MouseMove(AShift: TShiftState; AX, AY: Integer);
const
  DRAG_THRESHOLD = 4;
begin
  inherited;

  if FPressed and (FKind = cbkMenu) and not FDragging then
  begin
    if (Abs(AX - FMouseDownPos.X) > Sc(DRAG_THRESHOLD)) or
       (Abs(AY - FMouseDownPos.Y) > Sc(DRAG_THRESHOLD)) then
    begin
      FDragging := True;
      FPressed := False;
      Invalidate;
      var LForm := FindParentForm;
      if LForm <> nil then
      begin
        ReleaseCapture;
        LForm.Perform(WM_NCLBUTTONDOWN, HTCAPTION, 0);
      end;
    end;
  end;
end;

procedure TCaptionBarButton.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if (AButton = mbLeft) and FPressed then
  begin
    FPressed := False;
    FDragging := False;
    Invalidate;
  end;

  inherited;
end;

procedure TCaptionBarButton.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LIconSize: Integer;
  LIconX, LIconY: Integer;
  LIconName: string;
begin
  { 상태 산정 — 호버 > 일반 }
  var LState := ssNormal;
  if FHover and (FKind <> cbkAppIcon) then
  begin
    LState := ssHover;
  end;

  var LStyle := ResolvedStyle(LState);

  { 배경 box — 미지정 시 기존 Color 폴백 = 회귀 0 }
  var LBgCol: TColor;
  if ResolveStyleColor(LStyle.Bg, Color, LBgCol) then
  begin
    D2D.Clear(LBgCol);
  end;

  { hover 오버레이 — 주의: 세기를 전환 진행률로 흐르게 한다. 값을 단계로 두면 뚝 나타났다
    사라져 전환이 반쯤만 된 느낌이 난다. }
  var LHoverAlpha: Single := 0;
  if FHover and (FKind <> cbkAppIcon) then
  begin
    LHoverAlpha := 0.5;
  end;

  if StateBlend < 1 then
  begin
    var LPrevAlpha: Single := 0;
    if (PrevVisualState = ssHover) and (FKind <> cbkAppIcon) then
    begin
      LPrevAlpha := 0.5;
    end;

    LHoverAlpha := LerpSingle(LPrevAlpha, LHoverAlpha, StateBlend);
  end;

  if LHoverAlpha > 0.01 then
  begin
    D2D.FillRect(ClientRect, GetHoverColor, LHoverAlpha);
  end;

  if FCaption <> '' then
  begin
    D2D.SetFont(Font.Name, 9);
    var LTextW := D2D.TextWidth(FCaption);
    var LTotalW := LTextW;
    if FDropdown then
      Inc(LTotalW, MulDiv(12, CurrentPPI, 96));   { 아래 꺾쇠 자리(5+7)와 같은 배율 }
    LIconX := (Width - LTotalW) div 2;
    LIconY := (Height - D2D.TextHeight(FCaption)) div 2;
    D2D.DrawText(FCaption, LIconX, LIconY, GetIconColor);

    if FDropdown then
    begin
      { 드롭다운 표시 — 공용 꺾쇠 글리프(DPI 스케일된다). }
      var LArrX := LIconX + LTextW + MulDiv(5, CurrentPPI, 96) + MulDiv(7, CurrentPPI, 96);
      DrawDropChevronAt(D2D, LArrX, Height div 2, GetIconColor, CurrentPPI);
    end;
  end
  else
  if (FKind = cbkAppIcon) and (FSvgIcon = '') and DrawAppIcon then
  begin
    { 실제 앱/폼 아이콘을 그렸다 — SVG 폴백으로 내려가지 않는다. }
  end
  else
  begin
    LIconName := GetEffectiveIcon;
    if (LIconName <> '') and SvgIcons.Contains(LIconName) then
    begin
      LIconSize := Height div 2;
      if LIconSize < 10 then
        LIconSize := 10;
      LIconX := (Width - LIconSize) div 2;
      LIconY := (Height - LIconSize) div 2;
      SvgIcons.Draw(LIconName, D2D, LIconX, LIconY, LIconSize, GetIconColor);
    end;
  end;
end;

function TCaptionBarButton.DrawAppIcon: Boolean;
begin
  Result := False;

  { 폼 아이콘 → 없으면 애플리케이션 아이콘 순으로 고른다.
    (리뷰 263 — 캡션의 첫 버튼이 늘 햄버거였고, cbkAppIcon 조차 'database' SVG 를 그렸다) }
  var LIcon: HICON := 0;

  var LForm := FindParentForm;
  if Assigned(LForm) and not LForm.Icon.Empty then
  begin
    LIcon := LForm.Icon.Handle;
  end;

  if (LIcon = 0) and Assigned(Application) and not Application.Icon.Empty then
  begin
    LIcon := Application.Icon.Handle;
  end;

  if LIcon = 0 then
  begin
    Exit;
  end;

  { 주의: 크기는 <b>작은 아이콘 표준(SM_CXSMICON)</b>을 따른다. 버튼 높이의 절반(15px) 같은
    임의 크기로 줄이면, Windows 는 ICO 안에서 16px 엔트리를 골라 <b>원본 그대로</b> 그리는
    작업표시줄/바탕화면 아이콘과 모양이 미묘하게 달라 보인다. }
  { 주의: GetSystemMetrics 는 DPI 인식 프로세스에서 <b>이미 시스템 배율로 올린</b> 값을 준다 —
    거기에 CurrentPPI 를 또 곱하면 주 모니터가 150% 일 때 아이콘이 두 번 커진다. }
  var LSize := GetSystemMetricsForDpi(SM_CXSMICON, CurrentPPI);
  if LSize > Height - 2 then
  begin
    LSize := Height - 2;
  end;

  if LSize < 8 then
  begin
    Exit;
  end;

  { HICON → D2D 비트맵은 WIC 변환이 필요해 비싸다. 원본 핸들·목표 크기가 그대로면 재사용한다.
    주의: 디바이스 로스로 렌더타깃이 재생성되면(DeviceGeneration 변화) 이전 타깃이 만든 비트맵은
      무효다 — 핸들·크기가 그대로여도 다시 만들어야 한다. 이 조건이 없으면 GPU 리셋·드라이버
      갱신·원격 데스크톱 전환 뒤에 죽은 비트맵을 계속 그린다.
      RenderTarget 은 in-place 재생성되어 D2D 포인터는 불변이므로 DeviceGeneration 으로 감지한다. }
  if (FAppIconBmp = nil) or (FAppIconHandle <> LIcon) or (FAppIconSize <> LSize) or
     (D2D.DeviceGeneration <> FLastDeviceGen) then
  begin
    { 주의: CopyImage + LR_COPYFROMRESOURCE — 원본 리소스에서 <b>목표 크기에 가장 맞는 엔트리</b>를
      고르게 한다. 이것 없이 그냥 축소하면 32px 도안을 늘려 줄인 흐릿한 그림이 된다. }
    var LSized := CopyImage(LIcon, IMAGE_ICON, LSize, LSize, LR_COPYFROMRESOURCE);
    if LSized = 0 then
    begin
      LSized := CopyImage(LIcon, IMAGE_ICON, LSize, LSize, 0);
    end;

    try
      if LSized <> 0 then
      begin
        FAppIconBmp := D2D.CreateBitmapFromHIcon(LSized);
      end
      else
      begin
        FAppIconBmp := D2D.CreateBitmapFromHIcon(LIcon);
      end;
    finally
      if LSized <> 0 then
      begin
        DestroyIcon(LSized);
      end;
    end;

    FAppIconHandle := LIcon;
    FAppIconSize := LSize;
    FLastDeviceGen := D2D.DeviceGeneration;
  end;

  if FAppIconBmp = nil then
  begin
    Exit;
  end;

  var LX := (Width - LSize) div 2;
  var LY := (Height - LSize) div 2;
  D2D.DrawBitmap(FAppIconBmp, Rect(LX, LY, LX + LSize, LY + LSize));

  Result := True;
end;

procedure TCaptionBarButton.SetKind(AValue: TCaptionBarButtonKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    FSvgIcon := '';
    case FKind of
      cbkMinimize: Hint := SLangDef('caption.minimize', '최소화');
      cbkMaximize: Hint := SLangDef('caption.maximize', '최대화');
      cbkClose:    Hint := SLangDef('caption.close', '닫기');
      cbkTheme:    Hint := SLangDef('caption.theme', '테마 변경');
      cbkMenu:     Hint := SLangDef('caption.menu', '메뉴');
      cbkAppIcon:
      begin
        Hint := '';
        ShowHint := False;
      end;
    else
      begin
        Hint := '';
        ShowHint := False;
      end;
    end;
    Invalidate;
  end;
end;

procedure TCaptionBarButton.SetSvgIcon(const AValue: string);
begin
  if FSvgIcon <> AValue then
  begin
    FSvgIcon := AValue;
    Invalidate;
  end;
end;

function TCaptionBarButton.UIARole: TUIARole;
begin
  Result := urButton;
end;

function TCaptionBarButton.UIAName: string;
begin
  // 캡션 우선, 없으면 종류별 힌트(최소화/최대화/닫기/테마/메뉴), 마지막으로 컴포넌트 이름.
  Result := UIACaptionName(FCaption);
  if Result = '' then
  begin
    Result := Hint;
  end;

  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCaptionBarButton.UIAValue: string;
begin
  Result := '';
end;

function TCaptionBarButton.UIAPatterns: TUIAPatterns;
begin
  Result := [upInvoke];
end;

function TCaptionBarButton.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCaptionBarButton.UIAInvoke;
begin
  // 실제 클릭 동작 실행(OnAction 우선, 없으면 OnClick).
  Click;
end;

function TCaptionBarButton.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCaptionBarButton.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TCaptionBarButton.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCaptionBarButton.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — 무동작.
end;

function TCaptionBarButton.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TCaptionBarButton.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TCaptionBarButton.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TCaptionBarButton.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TCaptionBarButton.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCaptionBarButton.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TCaptionBarButton.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TCaptionBarButton.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TCaptionBarButton.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCaptionBarButton.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCaptionBarButton.UIAExpandSelf(const AExpand: Boolean);
begin
  // ExpandCollapse 패턴 미지원 — 무동작.
end;

{$ENDREGION}

end.
