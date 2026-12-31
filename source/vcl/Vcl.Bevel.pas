/// <summary>
///   Sunken/raised separator line control. Platform D2D version matching VCL TBevel.
/// </summary>
unit Vcl.Bevel;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.ExtCtrls,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>
  ///   Kind of bevel shape.
  /// </summary>
  TBevelKind = (
    bkBox,
    bkFrame,
    bkTopLine,
    bkBottomLine,
    bkLeftLine,
    bkRightLine,
    bkSpacer
  );

  /// <summary>
  ///   Themed sunken/raised separator line control. Matches VCL TBevel.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TBevel = class(TCustomControl, IAccessibleControl)
  private
    FLineStyle: TBorderLineStyle;
    FLineWidth: Integer;
    FShape: TBevelKind;
    FStyle: TBevelStyle;

    procedure SetLineStyle(AValue: TBorderLineStyle);
    procedure SetLineWidth(AValue: Integer);
    procedure SetShape(AValue: TBevelKind);
    procedure SetStyle(AValue: TBevelStyle);
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    // IAccessibleControl: a decorative UIA Pane (a separator is not an interactive element).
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
    { Re-exposes inherited properties: they must be published, not public, to show in the Object Inspector and be saved
      in the .dfm. }
    /// <summary>
    ///   Line thickness (96 DPI logical px, default 1).
    /// </summary>
    /// <remarks>
    ///   The two-tone spacing of the 3D shapes (bkBox, bkTopLine and so on) follows this value too.
    /// </remarks>
    property LineWidth: Integer read FLineWidth write SetLineWidth default 1;
    /// <summary>
    ///   Line shape. Besides <c>blsSolid</c> (default), the 11 kinds of <see cref="TBorderLineStyle"/>, such as
    ///   dashed and dotted, can be used.
    /// </summary>
    /// <remarks>
    ///   Warning: it applies only to <c>bkFrame</c> (rectangular border). The 3D sunken/raised shapes make depth
    ///   with a pair of two-tone lines, so mixing in dashes would break the depth; those are drawn solid.
    ///   Rendering goes through the common <c>RenderBorderStyle</c>, so the shape does not differ from the borders
    ///   of other controls.
    /// </remarks>
    property LineStyle: TBorderLineStyle read FLineStyle write SetLineStyle default blsSolid;

    property Align;
    property AlignWithMargins;
    property Anchors;
    property Constraints;
    property Enabled;
    property Hint;
    property ParentShowHint;
    property ShowHint;
    property Visible;
    property Width;
    property Height;
    property OnClick;
    property OnMouseDown;
    property OnMouseMove;
    property OnMouseUp;
    /// <summary>Bevel shape (default bkBox).</summary>
    property Shape: TBevelKind read FShape write SetShape default bkBox;
    /// <summary>Bevel style: bsLowered is sunken, bsRaised is raised.</summary>
    property Style: TBevelStyle read FStyle write SetStyle default bsLowered;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Style,
  Vcl.Themes;
{$ENDREGION}

{$REGION 'TBevel'}

procedure TBevel.SetLineStyle(AValue: TBorderLineStyle);
begin
  if FLineStyle <> AValue then
  begin
    FLineStyle := AValue;
    Invalidate;
  end;
end;

procedure TBevel.SetLineWidth(AValue: Integer);
begin
  if AValue < 1 then
  begin
    AValue := 1;
  end;

  if FLineWidth <> AValue then
  begin
    FLineWidth := AValue;
    Invalidate;
  end;
end;

constructor TBevel.Create(AOwner: TComponent);
begin
  inherited;

  FShape := bkBox;
  FStyle := bsLowered;
  FLineStyle := blsSolid;
  FLineWidth := 1;   { 기본값 1px — 고전 TBevel 과 같은 외형 }

  Width  := 50;
  Height := 50;
end;

procedure TBevel.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 시트가 값을 주면 그것을, 없으면 기존 테마 토큰 그대로(무회귀). }
  var LBg: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), LBg);
  D2D.Clear(LBg);

  if FShape = bkSpacer then
  begin
    Exit;
  end;

  { 2톤 색상 — 음각: 상/좌=Shadow 하/우=High. 양각: 반대 }
  var LShadow: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).BorderColor, Theme('border'), LShadow);
  var LHigh   := Theme('bg.input');

  var LTopLeft: TColor;
  var LBotRight: TColor;

  if FStyle = bsLowered then
  begin
    LTopLeft  := LShadow;
    LBotRight := LHigh;
  end
  else
  begin
    LTopLeft  := LHigh;
    LBotRight := LShadow;
  end;

  { 선 굵기는 프로퍼티다(96DPI 논리값). 3D 모양의 두 톤 간격도 같은 값을 쓴다 —
    간격만 1px 로 두면 굵은 선에서 두 톤이 겹쳐 입체가 사라진다. }
  var LPx := System.Math.Max(1, MulDiv(FLineWidth, CurrentPPI, 96));
  var LW: Single := LPx;

  var CR := ClientRect;

  case FShape of
    bkBox:
    begin
      { 바깥 4변 (LTopLeft) }
      D2D.DrawHLine(CR.Left,        CR.Right,          CR.Top,            LTopLeft,  1.0, LW);
      D2D.DrawVLine(CR.Left,        CR.Top,            CR.Bottom,          LTopLeft,  1.0, LW);
      D2D.DrawHLine(CR.Left,        CR.Right,          CR.Bottom - LPx,    LBotRight, 1.0, LW);
      D2D.DrawVLine(CR.Right - LPx, CR.Top,            CR.Bottom,          LBotRight, 1.0, LW);
      { 안쪽 4변 (LBotRight 상/좌, LTopLeft 하/우) }
      D2D.DrawHLine(CR.Left + LPx,      CR.Right - LPx,       CR.Top + LPx,           LBotRight, 1.0, LW);
      D2D.DrawVLine(CR.Left + LPx,      CR.Top + LPx,         CR.Bottom - LPx,         LBotRight, 1.0, LW);
      D2D.DrawHLine(CR.Left + LPx,      CR.Right - LPx,       CR.Bottom - LPx * 2,     LTopLeft,  1.0, LW);
      D2D.DrawVLine(CR.Right - LPx * 2, CR.Top + LPx,         CR.Bottom - LPx,         LTopLeft,  1.0, LW);
    end;

    bkFrame:
    begin
      { 공용 렌더러를 거친다 — 다른 컨트롤의 테두리와 같은 모양(파선 간격 등)이 된다. }
      RenderBorderStyle(D2D, CR, FLineStyle, LTopLeft, LW, 0, CurrentPPI, False);
    end;

    bkTopLine:
    begin
      D2D.DrawHLine(CR.Left, CR.Right, CR.Top,          LTopLeft,  1.0, LW);
      D2D.DrawHLine(CR.Left, CR.Right, CR.Top + LPx,    LBotRight, 1.0, LW);
    end;

    bkBottomLine:
    begin
      D2D.DrawHLine(CR.Left, CR.Right, CR.Bottom - LPx * 2, LTopLeft,  1.0, LW);
      D2D.DrawHLine(CR.Left, CR.Right, CR.Bottom - LPx,     LBotRight, 1.0, LW);
    end;

    bkLeftLine:
    begin
      D2D.DrawVLine(CR.Left,          CR.Top, CR.Bottom, LTopLeft,  1.0, LW);
      D2D.DrawVLine(CR.Left + LPx,    CR.Top, CR.Bottom, LBotRight, 1.0, LW);
    end;

    bkRightLine:
    begin
      D2D.DrawVLine(CR.Right - LPx * 2, CR.Top, CR.Bottom, LTopLeft,  1.0, LW);
      D2D.DrawVLine(CR.Right - LPx,     CR.Top, CR.Bottom, LBotRight, 1.0, LW);
    end;
  end;
end;

procedure TBevel.SetShape(AValue: TBevelKind);
begin
  if FShape <> AValue then
  begin
    FShape := AValue;
    Invalidate;
  end;
end;

procedure TBevel.SetStyle(AValue: TBevelStyle);
begin
  if FStyle <> AValue then
  begin
    FStyle := AValue;
    Invalidate;
  end;
end;

function TBevel.UIARole: TUIARole;
begin
  { 주의: 테두리는 순수 장식이다 — urSeparator 를 주면 프로바이더가 IsControlElement 를
    False 로 답해 훑기에서 빠진다. urPane 이면 <b>의미 없는 칸</b>으로 트리에 남는다. }
  Result := urSeparator;
end;

function TBevel.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TBevel.UIAValue: string;
begin
  Result := '';
end;

function TBevel.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TBevel.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TBevel.UIAInvoke;
begin
  // 장식용 구분선 — Invoke 패턴 미지원(무동작).
end;

function TBevel.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TBevel.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TBevel.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TBevel.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — 무동작.
end;

function TBevel.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TBevel.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TBevel.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TBevel.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TBevel.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TBevel.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TBevel.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TBevel.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TBevel.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TBevel.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TBevel.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TBevel]);

end.
