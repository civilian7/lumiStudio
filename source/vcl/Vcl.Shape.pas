/// <summary>
///   도형 컨트롤. TShape 대응 SC D2D 버전.
/// </summary>
unit Vcl.Shape;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.Controls,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>외곽선 선 종류.</summary>
  /// <remarks>
  ///   주의: <b>사각형·둥근사각형에만 적용된다.</b> 타원·다각형은 D2D 쪽에 파선 외곽선을
  ///   그리는 길이 없어 실선으로 그려진다 — 조용히 무시되는 것이 아니라 여기 적어 둔다.
  /// </remarks>
  TShapeLineStyle = (
    slsSolid,
    slsDash,
    slsDot
  );

  /// <summary>
  ///   도형 종류.
  /// </summary>
  TShapeKind = (
    sckRectangle,
    sckSquare,
    sckRoundRect,
    sckRoundSquare,
    sckEllipse,
    sckCircle,
    { 아래 5종은 전부 다각형이라 채움·외곽선이
      같은 꼭짓점 배열을 쓴다 — 한쪽만 고쳐 모양이 갈라질 일이 없다. }
    /// 위를 향한 정삼각형.
    sckTriangle,
    /// 마름모(다이아몬드).
    sckDiamond,
    /// 정육각형(납작한 방향 — 좌우가 뾰족).
    sckHexagon,
    /// 오각별.
    sckStar5,
    /// 오른쪽을 가리키는 화살표.
    sckArrowRight
  );

  /// <summary>
  ///   테마 지원 도형 컨트롤. VCL TShape 대응.
  ///   Fill+Stroke를 D2D로 렌더링합니다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TShape = class(TCustomControl, IAccessibleControl)
  private
    FShape: TShapeKind;
    FFillColor: TColor;
    FLineColor: TColor;
    FLineStyle: TShapeLineStyle;
    FLineWidth: Integer;
    FCornerRadius: Integer;

    /// <summary>
    ///   다각형 계열 도형의 꼭짓점. 채움과 외곽선이 <b>같은 배열</b>을 쓴다.
    /// </summary>
    /// <param name="ARect">도형이 들어갈 사각형.</param>
    /// <param name="AStrokeWidth">외곽선 굵기(획이 밖으로 나가지 않게 안으로 들이는 데 쓴다).</param>
    /// <returns>꼭짓점 배열. 다각형이 아닌 도형이면 빈 배열.</returns>
    function  PolygonOf(const ARect: TRect; AStrokeWidth: Single): TArray<TPoint>;
    procedure SetShape(AValue: TShapeKind);
    procedure SetFillColor(AValue: TColor);
    procedure SetLineColor(AValue: TColor);
    procedure SetLineStyle(AValue: TShapeLineStyle);
    procedure SetLineWidth(AValue: Integer);
    procedure SetCornerRadius(AValue: Integer);
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;

    // IAccessibleControl — UIA 장식용 Pane(도형은 상호작용 요소가 아님).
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
    { 상속 프로퍼티 재노출 — public 이 아니라 published 여야 오브젝트 인스펙터에 보이고
      .dfm 에 저장된다(프로퍼티 최대 노출 원칙). }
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
    /// <summary>도형 종류 (기본 sckRectangle).</summary>
    property Shape: TShapeKind read FShape write SetShape default sckRectangle;
    /// <summary>채우기 색상 (clDefault → Theme('bg.input')).</summary>
    property FillColor: TColor read FFillColor write SetFillColor default clDefault;
    /// <summary>외곽선 색상 (clDefault → Theme('border'), clNone → 생략).</summary>
    property LineColor: TColor read FLineColor write SetLineColor default clDefault;
    /// <summary>외곽선 선 종류(기본 실선). 자세한 것은 <see cref="TShapeLineStyle"/>.</summary>
    property LineStyle: TShapeLineStyle read FLineStyle write SetLineStyle default slsSolid;
    /// <summary>외곽선 두께 96DPI 논리값.</summary>
    property LineWidth: Integer read FLineWidth write SetLineWidth default 1;
    /// <summary>둥근 모서리 반경 96DPI 논리값 (RoundRect/RoundSquare 전용).</summary>
    property CornerRadius: Integer read FCornerRadius write SetCornerRadius default 8;
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  System.Math,
  Vcl.Style,
  Vcl.Themes;
{$ENDREGION}

{$REGION 'TShape'}

constructor TShape.Create(AOwner: TComponent);
begin
  inherited;

  FShape        := sckRectangle;
  FFillColor    := clDefault;
  FLineColor    := clDefault;
  FLineStyle    := slsSolid;
  FLineWidth    := 1;
  FCornerRadius := 8;

  Width  := 65;
  Height := 65;
end;

procedure TShape.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LFillColor: TColor;
  LLineColor: TColor;
begin
  { 배경 지우기 — 부모의 실제 색으로 지운다.
    Theme('bg') 로 지우면 부모 패널 색이 다를 때 라운드 모서리·타원의 AA 픽셀이
    엉뚱한 배경과 섞여 가장자리가 거칠고 후광처럼 보인다. }
  D2D.Clear(ParentBgColor);

  var LLW := MulDiv(FLineWidth, CurrentPPI, 96);
  var LHalf := LLW div 2;

  { 그리기 영역 — 선두께 절반만큼 inset해 선이 잘리지 않도록 }
  var LDraw := TRect.Create(
    ClientRect.Left   + LHalf,
    ClientRect.Top    + LHalf,
    ClientRect.Right  - LHalf,
    ClientRect.Bottom - LHalf);

  { Square/Circle/RoundSquare는 정사각으로 중앙 배치 }
  if FShape in [sckSquare, sckCircle, sckRoundSquare] then
  begin
    var LS := Min(LDraw.Width, LDraw.Height);
    var LCX := LDraw.Left + LDraw.Width div 2;
    var LCY := LDraw.Top  + LDraw.Height div 2;
    LDraw := TRect.Create(LCX - LS div 2, LCY - LS div 2, LCX + LS div 2, LCY + LS div 2);
  end;

  { 색 결정 — clDefault이면 테마 폴백, clNone이면 그리지 않음 }
  { 폴백 사슬: 컴포넌트 프로퍼티 > 스타일 시트 > 테마 토큰. 시트에 규칙이 없으면
    LSheet* 가 종전 테마값 그대로라 렌더가 바뀌지 않는다. }
  var LSheetFill: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg.input'), LSheetFill);
  var LSheetLine: TColor;
  ResolveStyleColor(ResolvedStyle(ssNormal).BorderColor, Theme('border'), LSheetLine);

  var LDoFill := ResolveStyleColor(FFillColor, LSheetFill, LFillColor);
  var LDoLine := ResolveStyleColor(FLineColor, LSheetLine, LLineColor);

  var LRadius := MulDiv(FCornerRadius, CurrentPPI, 96);

  { 다각형 계열은 꼭짓점을 한 번만 구해 채움·외곽선이 같은 배열을 쓰게 한다.
    주의: 외곽선은 획이 도형 경계 중앙에 놓이므로 폭의 절반만큼 안으로 들여 잡는다 —
    DrawRect/DrawEllipse 가 내부에서 하는 보정을 다각형은 직접 해야 한다. }
  var LPoly := PolygonOf(LDraw, LLW);

  { 채우기 }
  if LDoFill then
  begin
    case FShape of
      sckRectangle, sckSquare:
        D2D.FillRect(LDraw, LFillColor);
      sckRoundRect, sckRoundSquare:
        D2D.FillRoundRect(LDraw, LRadius, LFillColor);
      sckEllipse, sckCircle:
        D2D.FillEllipse(LDraw, LFillColor);
    else
      D2D.FillPolygon(LPoly, LFillColor);
    end;
  end;

  { 외곽선 }
  if LDoLine and (LLW > 0) then
  begin
    { 파선·점선은 사각형 계열만 — 그쪽에만 스트로크 스타일을 받는 Ex 판이 있다. }
    var LStroke := SolidStroke;
    case FLineStyle of
      slsDash:
        LStroke := DashStroke([3, 2]);
      slsDot:
        LStroke := DashStroke([1, 2]);
    end;

    case FShape of
      sckRectangle, sckSquare:
        if FLineStyle = slsSolid then
          D2D.DrawRect(LDraw, LLineColor, 1.0, LLW)
        else
          D2D.DrawRectEx(LDraw, LLineColor, LStroke, 1.0, LLW);
      sckRoundRect, sckRoundSquare:
        if FLineStyle = slsSolid then
          D2D.DrawRoundRectOutline(LDraw, LRadius, LLineColor, 1.0, LLW)
        else
          D2D.DrawRoundRectOutlineEx(LDraw, LRadius, LLineColor, LStroke, 1.0, LLW);
      sckEllipse, sckCircle:
        D2D.DrawEllipse(LDraw, LLineColor, 1.0, LLW);
    else
      D2D.DrawPolygon(LPoly, LLineColor, 1.0, LLW);
    end;
  end;
end;

function TShape.PolygonOf(const ARect: TRect; AStrokeWidth: Single): TArray<TPoint>;
begin
  Result := nil;

  { 획의 절반만큼 안으로 — 안 그러면 꼭짓점의 바깥 절반이 컨트롤 밖으로 나가 잘린다
    (DrawEllipse 에서 겪은 것과 같은 문제). }
  var LInset := Round(AStrokeWidth / 2);
  var LR := ARect;
  LR.Inflate(-LInset, -LInset);

  if (LR.Width <= 0) or (LR.Height <= 0) then
  begin
    Exit;
  end;

  var LCX := LR.Left + LR.Width div 2;
  var LCY := LR.Top + LR.Height div 2;

  case FShape of
    sckTriangle:
      Result := [Point(LCX, LR.Top), Point(LR.Right, LR.Bottom), Point(LR.Left, LR.Bottom)];

    sckDiamond:
      Result := [Point(LCX, LR.Top), Point(LR.Right, LCY),
                 Point(LCX, LR.Bottom), Point(LR.Left, LCY)];

    sckHexagon:
      begin
        { 좌우가 뾰족한 육각형 — 위아래 변이 수평이라 나란히 놓기 좋다. }
        var LQ := LR.Width div 4;
        Result := [
          Point(LR.Left, LCY),
          Point(LR.Left + LQ, LR.Top),
          Point(LR.Right - LQ, LR.Top),
          Point(LR.Right, LCY),
          Point(LR.Right - LQ, LR.Bottom),
          Point(LR.Left + LQ, LR.Bottom)];
      end;

    sckStar5:
      begin
        { 꼭짓점 5 + 안쪽 5 = 10점을 번갈아. 안쪽 반지름은 황금비 기반 0.382 —
          이 값이어야 별의 팔이 정오각별과 같은 각도로 떨어진다. }
        var LRx := LR.Width / 2;
        var LRy := LR.Height / 2;
        SetLength(Result, 10);
        for var I := 0 to 9 do
        begin
          var LRad := 1.0;
          if Odd(I) then
          begin
            LRad := 0.382;
          end;

          { -90도에서 시작해 위 꼭짓점이 정면에 오게 한다. }
          var LAng := -Pi / 2 + I * Pi / 5;
          Result[I] := Point(
            LCX + Round(Cos(LAng) * LRx * LRad),
            LCY + Round(Sin(LAng) * LRy * LRad));
        end;
      end;

    sckArrowRight:
      begin
        { 몸통 + 촉. 촉이 폭의 40%, 몸통 두께가 높이의 절반. }
        var LHeadX := LR.Left + Round(LR.Width * 0.6);
        var LBodyTop := LCY - LR.Height div 4;
        var LBodyBtm := LCY + LR.Height div 4;
        Result := [
          Point(LR.Left, LBodyTop),
          Point(LHeadX, LBodyTop),
          Point(LHeadX, LR.Top),
          Point(LR.Right, LCY),
          Point(LHeadX, LR.Bottom),
          Point(LHeadX, LBodyBtm),
          Point(LR.Left, LBodyBtm)];
      end;
  end;
end;

procedure TShape.SetShape(AValue: TShapeKind);
begin
  if FShape <> AValue then
  begin
    FShape := AValue;
    Invalidate;
  end;
end;

procedure TShape.SetFillColor(AValue: TColor);
begin
  if FFillColor <> AValue then
  begin
    FFillColor := AValue;
    Invalidate;
  end;
end;

procedure TShape.SetLineColor(AValue: TColor);
begin
  if FLineColor <> AValue then
  begin
    FLineColor := AValue;
    Invalidate;
  end;
end;

procedure TShape.SetLineStyle(AValue: TShapeLineStyle);
begin
  if FLineStyle <> AValue then
  begin
    FLineStyle := AValue;
    Invalidate;
  end;
end;

procedure TShape.SetLineWidth(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FLineWidth <> AValue then
  begin
    FLineWidth := AValue;
    Invalidate;
  end;
end;

procedure TShape.SetCornerRadius(AValue: Integer);
begin
  if AValue < 0 then
  begin
    AValue := 0;
  end;

  if FCornerRadius <> AValue then
  begin
    FCornerRadius := AValue;
    Invalidate;
  end;
end;

function TShape.UIARole: TUIARole;
begin
  Result := urPane;
end;

function TShape.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TShape.UIAValue: string;
begin
  Result := '';
end;

function TShape.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TShape.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TShape.UIAInvoke;
begin
  // 장식용 도형 — Invoke 패턴 미지원(무동작).
end;

function TShape.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TShape.UIAToggle;
begin
  // Toggle 패턴 미지원 — 무동작.
end;

function TShape.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TShape.UIASetValue(const AValue: string);
begin
  // Value 패턴 미지원 — 무동작.
end;

function TShape.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TShape.UIAElementInvoke(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TShape.UIAElementSelect(const AId: Integer);
begin
  // 내부 요소 없음(no-op).
end;

procedure TShape.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // 확장/축소 개념 없음(no-op).
end;

function TShape.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TShape.UIASelectSelf;
begin
  // 선택 항목형 컨트롤 아님(no-op).
end;

procedure TShape.UIAElementToggle(const AId: Integer);
begin
  // 토글 가능한 내부 요소 없음(no-op).
end;

function TShape.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TShape.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TShape.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TShape.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TShape]);

end.
