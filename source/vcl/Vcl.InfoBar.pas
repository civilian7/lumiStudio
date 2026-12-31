/// <summary>
///   Info bar (inline notification banner) control. Shows colors and icons by severity, with optional action and close buttons.
/// </summary>
/// <remarks>
/// Unlike a Toast (transient notification), it is a banner that stays on screen to report form validation,
/// connection state, warnings and so on.
/// </remarks>
unit Vcl.InfoBar;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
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
  ///   Info bar severity
  /// </summary>
  TInfoBarSeverity = (
    isInfo,
    isSuccess,
    isWarning,
    isError
  );

  /// <summary>How to lay out title and body.</summary>
  TInfoBarTitlePlacement = (
    /// <summary>The body follows to the right of the title (one line). Default.</summary>
    ibtInline,

    /// <summary>The title is on the top line and the body is drawn wrapped below it.</summary>
    ibtAbove
  );

  /// <summary>
  ///   Themed inline banner. Severity color bar + icon + title/body + action/close.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TInfoBar = class(TCustomControl, IAccessibleControl)
  public
    /// <summary>False: not a value entry field, so skipped when moving between fields with Enter.</summary>
    function TakesEntry: Boolean; override;
  private
    FActionCaption: string;
    FClosable: Boolean;
    FFocusPart: Integer;
    FHotAction: Boolean;
    FHotClose: Boolean;
    FSeverity: TInfoBarSeverity;
    FTitle: string;
    FTitlePlacement: TInfoBarTitlePlacement;

    FOnAction: TNotifyEvent;
    FOnClose: TNotifyEvent;

    function  ActionRect: TRect;
    function  CloseRect: TRect;
    procedure CMMouseLeave(var AMsg: TMessage); message CM_MOUSELEAVE;
    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    /// <summary>Returns the parts the keyboard cursor can stop at, in left-to-right order.</summary>
    function  FocusParts: TArray<Integer>;
    function  SeverityColor: TColor;
    function  SeverityIcon: string;
    procedure SetActionCaption(const AValue: string);
    procedure SetClosable(AValue: Boolean);
    procedure SetSeverity(AValue: TInfoBarSeverity);
    procedure SetTitle(const AValue: string);
    procedure SetTitlePlacement(AValue: TInfoBarTitlePlacement);
  protected
    /// <summary>Executes one action or close part.</summary>
    /// <param name="APart">CPartAction or CPartClose.</param>
    /// <remarks>Kept in this one place so that mouse and keyboard take the same path — with a separate
    /// keyboard-only branch, only one side gets fixed later.</remarks>
    procedure ActivatePart(APart: Integer); virtual;
    /// <summary>Activates the close button. Delegates to OnClose if set, otherwise hides itself
    /// (common path for mouse click and UIA Invoke).</summary>
    procedure DoClose; virtual;
    procedure DoEnter; override;
    procedure KeyDown(var AKey: Word; AShift: TShiftState); override;
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    /// <summary>Receives arrow keys directly. Warning: DLGC_WANTALLKEYS is not used: it would swallow Tab too
    /// and block tab navigation.</summary>
    function  WantKeyDlgCode: Word; override;
    /// <summary>Draws the body (Text). Renders as HTML if there is markup, otherwise as plain text.</summary>
    /// <param name="ARect">Rectangle the body goes in.</param>
    /// <param name="AColor">Plain/default text color.</param>
    procedure DrawBody(const ARect: TRect; AColor: TColor);
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    // IAccessibleControl: UIA group container (title and body exposed as Name).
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
    /// <summary>
    ///   Text of the right action button. If empty, no action button is shown.
    /// </summary>
    property ActionCaption: string read FActionCaption write SetActionCaption;
    /// <summary>
    ///   Whether to show the close (x) button
    /// </summary>
    property Closable: Boolean read FClosable write SetClosable default True;
    /// <summary>
    ///   Severity (decides color and icon)
    /// </summary>
    property Severity: TInfoBarSeverity read FSeverity write SetSeverity default isInfo;
    /// <summary>
    ///   Body text
    /// </summary>
    property Text;
    /// <summary>
    ///   Title (bold). If empty, only the body is shown.
    /// </summary>
    property Title: string read FTitle write SetTitle;
    /// <summary>
    ///   Layout of title and body. Default <c>ibtInline</c> (the body follows to the right of the title).
    /// </summary>
    /// <remarks>
    ///   Warning: use <c>ibtAbove</c> for notices with long bodies. <c>ibtInline</c> shares one line
    ///   between title and body, so a long description is cut with <c>…</c> and the content you actually need to
    ///   read disappears.
    ///   <para>Warning: <c>ibtAbove</c> draws the body wrapped, so give ample height — with too little height
    ///   the bottom is cut off (the control does not grow by itself).</para>
    /// </remarks>
    property TitlePlacement: TInfoBarTitlePlacement read FTitlePlacement
      write SetTitlePlacement default ibtInline;

    /// <summary>
    ///   Fires when the action button is clicked
    /// </summary>
    property OnAction: TNotifyEvent read FOnAction write FOnAction;
    /// <summary>
    ///   Fires when the close button is clicked. By default hides the control (Visible := False).
    /// </summary>
    property OnClose: TNotifyEvent read FOnClose write FOnClose;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Winapi.Windows,
  Vcl.HtmlText,   // 본문 HTML 렌더 — 힌트 윈도우와 같은 엔진
  System.Lang,
  Vcl.RichText,   // 엔진 렌더러 계약(등록돼 있으면 litehtml, 없으면 위 span 렌더)
  Vcl.Style,
  Vcl.Svg;
{$ENDREGION}

const
  { 주의: <b>전부 96DPI 기준 논리값이다 — 쓰는 자리에서 <c>Sc()</c> 를 통과시킨다.</b>
    그대로 쓰면 배율이 올라갈 때 <b>글꼴만 커지고 여백·아이콘은 그대로</b>여서 설명이
    들어갈 높이가 모자라 <c>…</c> 로 잘린다(125% 에서 둘째 줄이 통째로 사라진다).
    주의: 96DPI 에서는 <c>Sc()</c> 가 항등이라 <b>드러나지 않는다</b>. }
  CBarW = 4;
  CPadH = 12;
  CIconSize = 18;
  CIconGap = 10;
  CCloseSize = 16;
  CActionPadH = 10;

  // ibtAbove 에서 위아래 여백과 제목-본문 사이(96DPI 기준 논리값).
  CTextPadV = 8;
  CTitleGapV = 4;

  { hover 전환용 부분 ID — ChangeHotPart/PartHoverAlpha 참조. }
  CPartAction = 0;
  CPartClose = 1;

{$REGION 'TInfoBar'}

function TInfoBar.TakesEntry: Boolean;
begin
  Result := False;
end;

constructor TInfoBar.Create(AOwner: TComponent);
begin
  inherited;

  { 액션·닫기가 커스텀 페인트 사각형이라 자식 컨트롤이 없다 — 여기를 켜지 않으면
    키보드로는 닫을 수도, 액션을 실행할 수도 없다. }
  TabStop := True;

  FClosable := True;
  FFocusPart := NO_PART;
  FSeverity := isInfo;
  FTitlePlacement := ibtInline;
  Width := 360;
  Height := 44;
end;

function TInfoBar.SeverityColor: TColor;
begin
  case FSeverity of
    isSuccess:
      Result := Theme('status.success');
    isWarning:
      Result := Theme('status.warning');
    isError:
      Result := Theme('status.danger');
  else
    Result := Theme('accent');
  end;
end;

function TInfoBar.SeverityIcon: string;
begin
  case FSeverity of
    isSuccess:
      Result := 'check';
    isWarning:
      Result := 'star';
    isError:
      Result := 'close';
  else
    Result := 'star';
  end;
end;

function TInfoBar.ActionRect: TRect;
begin
  if FActionCaption = '' then
  begin
    Exit(TRect.Empty);
  end;

  var LW := MeasureTextWidth(FActionCaption) + Sc(CActionPadH) * 2;
  var LRight := Width - Sc(CPadH);
  if FClosable then
    LRight := Width - Sc(CPadH) - Sc(CCloseSize) - Sc(CIconGap);

  var LH := Height - 12;
  Result := Rect(LRight - LW, (Height - LH) div 2, LRight, (Height - LH) div 2 + LH);
end;

function TInfoBar.CloseRect: TRect;
begin
  if not FClosable then
  begin
    Exit(TRect.Empty);
  end;

  var LY := (Height - Sc(CCloseSize)) div 2;
  Result := Rect(Width - Sc(CPadH) - Sc(CCloseSize), LY, Width - Sc(CPadH), LY + Sc(CCloseSize));
end;

procedure TInfoBar.CMMouseLeave(var AMsg: TMessage);
begin
  inherited;
  if FHotClose or FHotAction then
  begin
    FHotClose := False;
    FHotAction := False;
    ChangeHotPart(NO_PART);
    Invalidate;
  end;
end;

function TInfoBar.FocusParts: TArray<Integer>;
begin
  Result := nil;

  if FActionCaption <> '' then
  begin
    Result := Result + [CPartAction];
  end;

  if FClosable then
  begin
    Result := Result + [CPartClose];
  end;
end;

procedure TInfoBar.SetActionCaption(const AValue: string);
begin
  if FActionCaption <> AValue then
  begin
    FActionCaption := AValue;
    Invalidate;
  end;
end;

procedure TInfoBar.SetClosable(AValue: Boolean);
begin
  if FClosable <> AValue then
  begin
    FClosable := AValue;
    Invalidate;
  end;
end;

procedure TInfoBar.SetSeverity(AValue: TInfoBarSeverity);
begin
  if FSeverity <> AValue then
  begin
    FSeverity := AValue;
    Invalidate;
  end;
end;

procedure TInfoBar.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  Invalidate;
end;

procedure TInfoBar.SetTitlePlacement(AValue: TInfoBarTitlePlacement);
begin
  if FTitlePlacement <> AValue then
  begin
    FTitlePlacement := AValue;
    Invalidate;
  end;
end;

procedure TInfoBar.SetTitle(const AValue: string);
begin
  if FTitle <> AValue then
  begin
    FTitle := AValue;
    Invalidate;
  end;
end;

procedure TInfoBar.ActivatePart(APart: Integer);
begin
  if (APart = CPartClose) and FClosable then
  begin
    DoClose;

    Exit;
  end;

  if (APart = CPartAction) and (FActionCaption <> '') and Assigned(FOnAction) then
  begin
    FOnAction(Self);
  end;
end;

procedure TInfoBar.DoClose;
begin
  if Assigned(FOnClose) then
    FOnClose(Self)
  else
    Visible := False;
end;

procedure TInfoBar.DoEnter;
begin
  inherited;

  var LParts := FocusParts;
  if Length(LParts) = 0 then
  begin
    Exit;
  end;

  for var LPart in LParts do
  begin
    if LPart = FFocusPart then
    begin
      Exit;
    end;
  end;

  { 포커스를 받은 순간 커서가 보여야 한다 — 화살표를 눌러야 나타나면 Enter 가 무엇을
    실행할지 알 수 없다. }
  FFocusPart := LParts[0];
end;

function TInfoBar.WantKeyDlgCode: Word;
begin
  Result := inherited WantKeyDlgCode or DLGC_WANTARROWS;
end;

procedure TInfoBar.KeyDown(var AKey: Word; AShift: TShiftState);
begin
  inherited;

  if not Enabled then
  begin
    Exit;
  end;

  var LParts := FocusParts;
  if Length(LParts) = 0 then
  begin
    Exit;
  end;

  if (AKey = VK_RETURN) or (AKey = VK_SPACE) then
  begin
    if FFocusPart <> NO_PART then
    begin
      ActivatePart(FFocusPart);
    end;

    AKey := 0;

    Exit;
  end;

  var LDelta: Integer;
  if AKey = VK_LEFT then
  begin
    LDelta := -1;
  end
  else
  if AKey = VK_RIGHT then
  begin
    LDelta := 1;
  end
  else
  begin
    Exit;
  end;

  var LIdx := -1;
  for var I := 0 to High(LParts) do
  begin
    if LParts[I] = FFocusPart then
    begin
      LIdx := I;

      Break;
    end;
  end;

  { 커서가 아직 없으면 진행 방향의 첫 자리에서 출발한다. }
  if LIdx < 0 then
  begin
    LIdx := -LDelta;
  end;

  FFocusPart := LParts[(LIdx + LDelta + Length(LParts)) mod Length(LParts)];
  Invalidate;
  AKey := 0;
end;

procedure TInfoBar.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if AButton = mbLeft then
  begin
    { 주의: 액션·닫기에서 곧바로 Exit 하므로 inherited 의 포커스 진입(Vcl.Controls.MouseDown)이
      불리지 않는다 — 같은 조건을 여기서 직접 맞춘다. }
    if TabStop and not Focused and CanFocus then
    begin
      SetFocus;
    end;

    if FClosable and CloseRect.Contains(Point(AX, AY)) then
    begin
      { 마우스로 만진 자리가 곧 키보드 커서 — 이어서 화살표를 눌렀을 때 엉뚱한 데서
        출발하지 않는다. }
      FFocusPart := CPartClose;
      ActivatePart(CPartClose);

      Exit;
    end;

    if (FActionCaption <> '') and ActionRect.Contains(Point(AX, AY)) then
    begin
      FFocusPart := CPartAction;
      ActivatePart(CPartAction);

      Exit;
    end;
  end;

  inherited;
end;

procedure TInfoBar.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  var LHotClose := FClosable and CloseRect.Contains(Point(AX, AY));
  var LHotAction := (FActionCaption <> '') and ActionRect.Contains(Point(AX, AY));

  if (LHotClose <> FHotClose) or (LHotAction <> FHotAction) then
  begin
    FHotClose := LHotClose;
    FHotAction := LHotAction;

    if LHotClose then
    begin
      ChangeHotPart(CPartClose);
    end
    else
    if LHotAction then
    begin
      ChangeHotPart(CPartAction);
    end
    else
    begin
      ChangeHotPart(NO_PART);
    end;

    Invalidate;
  end;

  inherited;
end;

procedure TInfoBar.DrawBody(const ARect: TRect; AColor: TColor);
begin
  { 본문에 실제 마크업이 있으면 HTML 로 렌더한다.
    주의: 판정 규칙은 힌트 윈도우와 같다 — HtmlTextHasMarkup 이 False 면 평문 경로를 쓴다.
      "<" 가 들어간 평범한 문장(예: "a < b")까지 파서로 보내면 텍스트가 사라진다. }
  if HtmlTextHasMarkup(Text) then
  begin
    { 주의: 계약 하나만 부른다. 앱이 FBHtml 을 쓰면 litehtml 이, 아니면 Vcl.RichText 가 자기
      초기화에서 등록한 경량 span 엔진이 그린다 — <b>부르는 쪽은 어느 쪽인지 모른다</b>.
      (FBHtml 이 FBControls 를 requires 하므로 여기서 엔진을 직접 부르면 순환이다.)
      주의: span 엔진을 <b>직접 부르는 폴백</b>을 따로 두지 않는다 — 기본 구현과 같은 일을 하는
      코드가 두 벌이 된다. }
    var LRich := RichTextRenderer;
    if LRich <> nil then
    begin
      LRich.Draw(D2D, Text, ARect, RichTextStyle(AColor, Font.Name, Font.Size));
      Exit;
    end;
  end;

  { 주의: <b>말줄임을 끄면 <u>워드랩이 켜진다</u>.</b> <c>DrawTextRect</c> 는 두 가지를
    한 인자로 묶어 두었다 — <c>ATrimming</c>(기본 <c>True</c>)이면
    <c>DWRITE_WORD_WRAPPING_NO_WRAP</c> 이다(그리드 셀처럼 <b>한 줄</b>로 두는 것이
    본래 용도다). 안내바는 여러 줄로 접혀야 하는데 그 기본값을 그대로 받으면,
    설명이 길 때 <b>한 줄만 그리고 나머지를 <c>…</c> 로 버린다</b> — 상자 높이가
    넉넉해도 그렇다.
    주의: <b>배율 탓이 아니다.</b> 96DPI 에서도 문장이 길면 똑같이 잘린다 — 배율이 높을수록
    한 줄에 들어가는 글자가 줄어 먼저 드러날 뿐이다. }
  D2D.DrawTextRect(ARect, Text, taLeftJustify, AColor, 1.0, 0, False);
end;

procedure TInfoBar.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 둥근 모서리 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 네 귀퉁이에 직전 내용이 남는다. }
  D2D.Clear(ParentBgColor);

  var LSevColor := SeverityColor;

  { 상태 산정 — 컨테이너(일반/비활성) }
  var LState := ssNormal;
  if not Enabled then
  begin
    LState := ssDisabled;
  end;

  var LStyle := ResolvedStyle(LState);

  { 배경 box(radius 4) + 테두리 — 미지정 시 기존 Theme 폴백 = 회귀 0 }
  StyleFillBox(ClientRect, LStyle, Theme('bg.secondary'), 4);
  StyleDrawBorder(ClientRect, LStyle, STYLE_TRANSPARENT, 1.0, 4);

  { 좌측 심각도 막대(글리프 — 기존 유지) }
  D2D.FillRect(Rect(0, 0, Sc(CBarW), Height), LSevColor);

  var LTextX := Sc(CBarW) + Sc(CPadH);

  { 심각도 아이콘 }
  var LIcon := SvgIcons.Get(SeverityIcon);
  if LIcon <> nil then
  begin
    LIcon.Draw(D2D, LTextX, (Height - Sc(CIconSize)) div 2, Sc(CIconSize), LSevColor);
    Inc(LTextX, Sc(CIconSize) + Sc(CIconGap));
  end;

  { 우측 한계(닫기/액션 영역 앞까지) }
  var LTextRight := Width - Sc(CPadH);
  if FClosable then
    LTextRight := CloseRect.Left - Sc(CIconGap);

  if FActionCaption <> '' then
    LTextRight := ActionRect.Left - Sc(CIconGap);

  { 제목 + 본문 — 제목은 본체 Fg, 본문(부제)은 ::description(Button::description 과
    같은 개념) 재사용. 미지정 시 기존 리터럴 = 회귀 0. }
  var LTitleFg: TColor;
  ResolveStyleColor(LStyle.Fg, Theme('text'), LTitleFg);

  if FTitle <> '' then
  begin
    D2D.SetFont(Font.Name, Font.Size, True);

    if FTitlePlacement = ibtAbove then
    begin
      { 제목을 윗줄에 두고 본문을 그 아래에 접어 그린다.
        주의: 제목 줄 높이를 <b>재서</b> 쓴다 — 상수로 박으면 글꼴·DPI 가 바뀔 때 본문이
        제목을 덮거나 사이가 벌어진다. }
      var LTitleH := D2D.TextHeight(FTitle);
      D2D.DrawTextRect(Rect(LTextX, Sc(CTextPadV), LTextRight, Sc(CTextPadV) + LTitleH),
        FTitle, taLeftJustify, LTitleFg, 1.0, 0);
      D2D.SetFont(Font.Name, Font.Size);

      if Text <> '' then
      begin
        var LDescStyle := ResolvedPartStyle('description', LState);
        var LDescFg: TColor;
        ResolveStyleColor(LDescStyle.Fg, Theme('text.secondary'), LDescFg);

        { 주의: <c>Height</c> 까지 준다 — 남은 높이만큼 접힌다. 모자라면 아래가 잘리는데,
          그것은 부른 쪽이 높이를 넉넉히 줘서 풀 문제다(컨트롤이 스스로 늘지 않는다). }
        DrawBody(Rect(LTextX, Sc(CTextPadV) + LTitleH + Sc(CTitleGapV), LTextRight,
          Height - Sc(CTextPadV)), LDescFg);
      end;
    end
    else
    begin
      var LTitleW := D2D.TextWidth(FTitle);
      var LTitleRight := Min(LTextX + LTitleW, LTextRight);
      D2D.DrawTextRect(Rect(LTextX, 0, LTitleRight, Height), FTitle, taLeftJustify, LTitleFg, 1.0, 0);
      D2D.SetFont(Font.Name, Font.Size);

      if Text <> '' then
      begin
        var LDescStyle := ResolvedPartStyle('description', LState);
        var LDescFg: TColor;
        ResolveStyleColor(LDescStyle.Fg, Theme('text.secondary'), LDescFg);
        DrawBody(Rect(LTitleRight + Sc(8), 0, LTextRight, Height), LDescFg);
      end;
    end;
  end
  else
  begin
    DrawBody(Rect(LTextX, 0, LTextRight, Height), LTitleFg);
  end;

  { 액션 버튼 — ::button 파트 재사용 }
  if FActionCaption <> '' then
  begin
    var LAR := ActionRect;

    { normal/hover 양쪽 색을 다 구해 hover 진행률만큼 섞는다 — 상태를 골라 쓰면
      전환이 한 프레임에 끊긴다. }
    var LActT := PartHoverAlpha(CPartAction);
    var LNormalStyle := ResolvedPartStyle('button', ssNormal);
    var LHoverStyle := ResolvedPartStyle('button', ssHover);

    var LActBgN: TColor;
    ResolveStyleColor(LNormalStyle.Bg, Theme('button.bg'), LActBgN);
    var LActBgH: TColor;
    ResolveStyleColor(LHoverStyle.Bg, Theme('button.hover'), LActBgH);
    D2D.FillRoundRect(LAR, Sc(4), BlendPartColor(LActBgN, LActBgH, LActT));

    var LActBorderN: TColor;
    ResolveStyleColor(LNormalStyle.BorderColor, Theme('border'), LActBorderN);
    var LActBorderH: TColor;
    ResolveStyleColor(LHoverStyle.BorderColor, Theme('border'), LActBorderH);
    D2D.DrawRoundRectOutline(LAR, Sc(4), BlendPartColor(LActBorderN, LActBorderH, LActT), 0.5);

    var LActFgN: TColor;
    ResolveStyleColor(LNormalStyle.Fg, Theme('button.fg'), LActFgN);
    var LActFgH: TColor;
    ResolveStyleColor(LHoverStyle.Fg, Theme('button.fg'), LActFgH);
    var LActFg := BlendPartColor(LActFgN, LActFgH, LActT);
    D2D.DrawTextRect(LAR, FActionCaption, taCenter, LActFg);

    { 키보드 커서 — 호버("가리키는 중")와 뜻이 다르다. 여기는 "Enter 를 누르면 이것이
      실행된다" 이므로 Focused 일 때만 그린다. }
    if Focused and Enabled and (FFocusPart = CPartAction) then
    begin
      D2D.DrawFocusRect(Rect(LAR.Left + Sc(2), LAR.Top + Sc(2),
        LAR.Right - Sc(2), LAR.Bottom - Sc(2)), LActFg, 0.55);
    end;
  end;

  { 닫기 버튼 — ::button 파트 재사용 }
  if FClosable then
  begin
    var LCR := CloseRect;
    var LCloseNormal := ResolvedPartStyle('button', ssNormal);

    { hover 배경은 진행률만큼 차오르고 빠진다. }
    var LCloseAlpha := PartHoverAlpha(CPartClose) * 0.12;
    if LCloseAlpha > 0.001 then
    begin
      var LCloseHover := ResolvedPartStyle('button', ssHover);
      var LCloseHoverBg: TColor;
      ResolveStyleColor(LCloseHover.Bg, Theme('text'), LCloseHoverBg);
      D2D.FillCircle(LCR.CenterPoint.X, LCR.CenterPoint.Y, Sc(CCloseSize) div 2 + 1, LCloseHoverBg, LCloseAlpha);
    end;

    var LCloseFg: TColor;
    ResolveStyleColor(LCloseNormal.Fg, Theme('text.secondary'), LCloseFg);

    var LClose := SvgIcons.Get('close');
    if LClose <> nil then
    begin
      LClose.Draw(D2D, LCR.Left, LCR.Top, Sc(CCloseSize), LCloseFg);
    end;

    if Focused and Enabled and (FFocusPart = CPartClose) then
    begin
      D2D.DrawFocusRect(Rect(LCR.Left - Sc(2), LCR.Top - Sc(2),
        LCR.Right + Sc(2), LCR.Bottom + Sc(2)), LCloseFg, 0.55);
    end;
  end;
end;

function TInfoBar.UIARole: TUIARole;
begin
  Result := urGroup;
end;

function TInfoBar.UIAName: string;
begin
  Result := Title;
  if Result = '' then
  begin
    Result := Text;
  end;
  if Result = '' then
  begin
    Result := Hint;
  end;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TInfoBar.UIAValue: string;
begin
  Result := Text;
end;

function TInfoBar.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TInfoBar.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TInfoBar.UIAInvoke;
begin
  // 인포바 루트는 Invoke 대상 아님 — 닫기 버튼은 UIAElements 의 개별 요소(Id=0)로 노출.
end;

function TInfoBar.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TInfoBar.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TInfoBar.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TInfoBar.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — 무동작.
end;

function TInfoBar.UIAElements: TUIAElements;
begin
  // 닫기(x) 버튼은 실제 컨트롤이 아니라 커스텀 페인트 사각형(CloseRect)이라 UIA 로 액션이
  // 불가능했다 — Id=0 으로 노출해 스크린리더/자동화가 Invoke 할 수 있게 한다.
  Result := nil;
  if not FClosable then
  begin
    Exit;
  end;

  var LRect := CloseRect;
  var LTopLeft := ClientToScreen(LRect.TopLeft);
  var LBotRight := ClientToScreen(LRect.BottomRight);

  var LElement := Default(TUIAElement);
  LElement.Id := 0;
  LElement.Role := urButton;
  LElement.Name := SLangDef('common.close', '닫기');
  LElement.Value := '';
  LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);
  LElement.Patterns := [upInvoke];
  LElement.Row := -1;
  LElement.Col := -1;
  LElement.Selected := False;
  LElement.Enabled := Enabled;
  LElement.Level := -1;
  LElement.ParentId := -1;

  Result := [LElement];
end;

procedure TInfoBar.UIAElementInvoke(const AId: Integer);
begin
  // Id=0 = 닫기 버튼(UIAElements 참조). 실제 클릭 경로와 동일하게 DoClose 를 호출한다.
  if (AId = 0) and FClosable then
  begin
    DoClose;
  end;
end;

procedure TInfoBar.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TInfoBar.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TInfoBar.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TInfoBar.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TInfoBar.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TInfoBar.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TInfoBar.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TInfoBar.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TInfoBar.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

end.
