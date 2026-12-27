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
  Vcl.Graphics,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>외곽선 선 종류.</summary>
  /// <remarks><c>Pen.Style</c> 의 psSolid … psInsideFrame 과 하나씩 짝을 이룬다. 선은 늘 도형 안쪽에 그려지므로
  ///   <c>slsInsideFrame</c> 은 실선과 같게 보인다.</remarks>
  TShapeLineStyle = (
    slsSolid,
    slsDash,
    slsDot,
    slsDashDot,
    slsDashDotDot,
    slsInsideFrame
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
    { 색·무늬·선은 이 둘에만 있다. FillColor·LineColor … 는 같은 값을 부르는 다른 이름이다. }
    FBrush: TBrush;
    FPen: TPen;
    { 선을 감춘 동안(psClear) LineStyle 이 기억하는 값. 다시 보이면 이 모양으로 그린다. }
    FHiddenLineStyle: TShapeLineStyle;
    FCornerRadius: Integer;

    /// <summary>
    ///   다각형 계열 도형의 꼭짓점. 채움과 외곽선이 <b>같은 배열</b>을 쓴다.
    /// </summary>
    /// <param name="ARect">도형이 들어갈 사각형.</param>
    /// <param name="AStrokeWidth">외곽선 굵기(획이 밖으로 나가지 않게 안으로 들이는 데 쓴다).</param>
    /// <returns>꼭짓점 배열. 다각형이 아닌 도형이면 빈 배열.</returns>
    function  PolygonOf(const ARect: TRect; AStrokeWidth: Single): TArray<TPoint>;
    procedure SetShape(AValue: TShapeKind);
    function  GetFillColor: TColor;
    procedure SetFillColor(AValue: TColor);
    function  GetFillStyle: TBrushStyle;
    procedure SetFillStyle(AValue: TBrushStyle);
    function  IsFillStyleStored: Boolean;
    function  GetLineColor: TColor;
    procedure SetLineColor(AValue: TColor);
    function  GetLineStyle: TShapeLineStyle;
    procedure SetLineStyle(AValue: TShapeLineStyle);
    function  GetLineWidth: Integer;
    procedure SetLineWidth(AValue: Integer);
    procedure SetBrush(AValue: TBrush);
    procedure SetPen(AValue: TPen);

    /// <summary>타원의 경로를 캔버스에 쌓는다.</summary>
    procedure PathEllipse(const ARect: TRect; AInset: Single);
    /// <summary>다각형의 경로를 캔버스에 쌓는다.</summary>
    procedure PathPolygon(const APoints: TArray<TPoint>);
    /// <summary>브러시의 무늬(<c>bsCross</c> …)나 비트맵을 도형 안에 그린다. 무늬의 줄 사이는 비친다.</summary>
    procedure FillPattern(const ARect: TRect; ARadius: Integer; const APoints: TArray<TPoint>; AColor: TColor);
    procedure SetCornerRadius(AValue: Integer);
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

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
    /// <summary>Brush 나 Pen 이 바뀌었을 때 다시 그린다(델파이의 이름).</summary>
    procedure StyleChanged(Sender: TObject);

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
    /// <summary>채우기 색상 (clDefault → Theme('bg.input'), clNone → 채우지 않음). <c>Brush.Color</c> 와 같은 값이다.</summary>
    property FillColor: TColor read GetFillColor write SetFillColor default clDefault;
    /// <summary>채우는 무늬. <c>Brush.Style</c> 과 같은 값이다. 폼 파일에는 무늬만 적힌다(bsClear 는 FillColor = clNone).</summary>
    property FillStyle: TBrushStyle read GetFillStyle write SetFillStyle stored IsFillStyleStored default bsSolid;
    /// <summary>외곽선 색상 (clDefault → Theme('border'), clNone → 생략). <c>Pen.Color</c> 와 같은 값이다.</summary>
    property LineColor: TColor read GetLineColor write SetLineColor default clDefault;
    /// <summary>외곽선 선 종류(기본 실선). 자세한 것은 <see cref="TShapeLineStyle"/>.</summary>
    property LineStyle: TShapeLineStyle read GetLineStyle write SetLineStyle default slsSolid;
    /// <summary>외곽선 두께 96DPI 논리값. 0 이면 선이 없다. <c>Pen.Width</c> 와 같은 값이다.</summary>
    property LineWidth: Integer read GetLineWidth write SetLineWidth default 1;
    /// <summary>둥근 모서리 반경 96DPI 논리값 (RoundRect/RoundSquare 전용).</summary>
    property CornerRadius: Integer read FCornerRadius write SetCornerRadius default 8;
    /// <summary>델파이의 이름. <c>FillColor</c>·<c>FillStyle</c> 과 같은 값이라 폼 파일에는 그쪽 이름으로만 적힌다.</summary>
    /// <remarks>정하지 않은 <c>Brush.Color</c> 는 clDefault(테마 색)다. <c>Brush.Bitmap</c> 은 폼 파일에 적히지 않는다.</remarks>
    property Brush: TBrush read FBrush write SetBrush stored False;
    /// <summary>델파이의 이름. <c>LineColor</c>·<c>LineStyle</c>·<c>LineWidth</c> 와 같은 값이다.</summary>
    /// <remarks><c>Pen.Mode</c> 는 쓰이지 않는다. 도형은 바탕의 색과 섞지 않고 그린다.</remarks>
    property Pen: TPen read FPen write SetPen stored False;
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

const
  PenStyles: array[TShapeLineStyle] of TPenStyle = (psSolid, psDash, psDot, psDashDot, psDashDotDot, psInsideFrame);

constructor TShape.Create(AOwner: TComponent);
begin
  inherited;

  FShape        := sckRectangle;
  FBrush        := TBrush.Create;
  FBrush.Color  := clDefault;
  FBrush.OnChange := StyleChanged;
  FPen          := TPen.Create;
  FPen.Color    := clDefault;
  FPen.OnChange := StyleChanged;
  FCornerRadius := 8;

  Width  := 65;
  Height := 65;
end;

destructor TShape.Destroy;
begin
  FreeAndNil(FPen);
  FreeAndNil(FBrush);

  inherited;
end;

procedure TShape.StyleChanged(Sender: TObject);
begin
  if FPen.Style <> psClear then
    FHiddenLineStyle := LineStyle;

  Invalidate;
end;

procedure TShape.PathEllipse(const ARect: TRect; AInset: Single);
const
  { 사분원을 베지어 하나로 그릴 때 제어점의 거리 }
  Arc = 0.5522847;
begin
  var CenterX := (ARect.Left + ARect.Right) / 2;
  var CenterY := (ARect.Top + ARect.Bottom) / 2;
  var RadiusX := ARect.Width / 2 - AInset;
  var RadiusY := ARect.Height / 2 - AInset;

  D2D.BeginPath;
  if (RadiusX <= 0) or (RadiusY <= 0) then
    Exit;

  D2D.MoveTo(CenterX + RadiusX, CenterY);
  D2D.BezierTo(CenterX + RadiusX, CenterY + RadiusY * Arc, CenterX + RadiusX * Arc, CenterY + RadiusY, CenterX, CenterY + RadiusY);
  D2D.BezierTo(CenterX - RadiusX * Arc, CenterY + RadiusY, CenterX - RadiusX, CenterY + RadiusY * Arc, CenterX - RadiusX, CenterY);
  D2D.BezierTo(CenterX - RadiusX, CenterY - RadiusY * Arc, CenterX - RadiusX * Arc, CenterY - RadiusY, CenterX, CenterY - RadiusY);
  D2D.BezierTo(CenterX + RadiusX * Arc, CenterY - RadiusY, CenterX + RadiusX, CenterY - RadiusY * Arc, CenterX + RadiusX, CenterY);
  D2D.ClosePath;
end;

procedure TShape.PathPolygon(const APoints: TArray<TPoint>);
begin
  D2D.BeginPath;
  if Length(APoints) < 3 then
    Exit;

  D2D.MoveTo(APoints[0].X, APoints[0].Y);
  for var I := 1 to High(APoints) do
    D2D.LineTo(APoints[I].X, APoints[I].Y);
  D2D.ClosePath;
end;

procedure TShape.FillPattern(const ARect: TRect; ARadius: Integer; const APoints: TArray<TPoint>; AColor: TColor);
begin
  if ARect.IsEmpty then
    Exit;

  case FShape of
    sckRectangle, sckSquare:
      D2D.PushClip(ARect);
    sckRoundRect, sckRoundSquare:
      D2D.PushLayer(ARect, ARadius);
    sckEllipse, sckCircle:
      begin
        PathEllipse(ARect, 0);
        D2D.PushClipPath;
      end;
  else
    PathPolygon(APoints);
    D2D.PushClipPath;
  end;

  try
    if Assigned(FBrush.Bitmap) then
    begin
      var TileWidth := Max(1, MulDiv(FBrush.Bitmap.Width, CurrentPPI, 96));
      var TileHeight := Max(1, MulDiv(FBrush.Bitmap.Height, CurrentPPI, 96));
      for var I := 0 to (ARect.Height - 1) div TileHeight do
        for var J := 0 to (ARect.Width - 1) div TileWidth do
          D2D.DrawBitmap(FBrush.Bitmap, TRect.Create(TPoint.Create(ARect.Left + J * TileWidth, ARect.Top + I * TileHeight),
            TileWidth, TileHeight));
      Exit;
    end;

    { GDI 의 무늬처럼 8 픽셀마다 한 줄 }
    var Pitch := Max(2, MulDiv(8, CurrentPPI, 96));
    var LineWidth := Max(1, MulDiv(1, CurrentPPI, 96));
    var Middle := Pitch div 2;

    if FBrush.Style in [bsHorizontal, bsCross] then
      for var I := 0 to ARect.Height div Pitch do
        D2D.FillRect(TRect.Create(TPoint.Create(ARect.Left, ARect.Top + Middle + I * Pitch), ARect.Width, LineWidth), AColor);

    if FBrush.Style in [bsVertical, bsCross] then
      for var I := 0 to ARect.Width div Pitch do
        D2D.FillRect(TRect.Create(TPoint.Create(ARect.Left + Middle + I * Pitch, ARect.Top), LineWidth, ARect.Height), AColor);

    var Lines := (ARect.Width + ARect.Height) div Pitch;
    { \ }
    if FBrush.Style in [bsFDiagonal, bsDiagCross] then
      for var I := 0 to Lines do
      begin
        var FromX := ARect.Left - ARect.Height + I * Pitch;
        D2D.DrawLine(FromX, ARect.Top, FromX + ARect.Height, ARect.Bottom, AColor, 1.0, LineWidth);
      end;

    { / }
    if FBrush.Style in [bsBDiagonal, bsDiagCross] then
      for var I := 0 to Lines do
      begin
        var FromX := ARect.Left - ARect.Height + I * Pitch;
        D2D.DrawLine(FromX, ARect.Bottom, FromX + ARect.Height, ARect.Top, AColor, 1.0, LineWidth);
      end;
  finally
    D2D.PopClip;
  end;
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

  var LLW := MulDiv(FPen.Width, CurrentPPI, 96);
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

  { 주의: ResolveStyleColor 는 clNone 도 "정하지 않음"으로 보아 테마색을 준다. 비운 것은 여기서 먼저 가린다. }
  var LDoFill := ResolveStyleColor(FBrush.Color, LSheetFill, LFillColor) and (FBrush.Style <> bsClear);
  var LDoLine := ResolveStyleColor(FPen.Color, LSheetLine, LLineColor) and (FPen.Style <> psClear);

  var LRadius := MulDiv(FCornerRadius, CurrentPPI, 96);

  { 다각형 계열은 꼭짓점을 한 번만 구해 채움·외곽선이 같은 배열을 쓰게 한다.
    주의: 외곽선은 획이 도형 경계 중앙에 놓이므로 폭의 절반만큼 안으로 들여 잡는다 —
    DrawRect/DrawEllipse 가 내부에서 하는 보정을 다각형은 직접 해야 한다. }
  var LPoly := PolygonOf(LDraw, LLW);

  { 채우기 }
  if (FBrush.Style > bsClear) or (Assigned(FBrush.Bitmap) and not FBrush.Bitmap.Empty) then
  begin
    if LDoFill then
      FillPattern(LDraw, LRadius, LPoly, LFillColor);
  end
  else if LDoFill then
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
    var LStroke := SolidStroke;
    var LSolid := LineStyle in [slsSolid, slsInsideFrame];
    case LineStyle of
      slsDash:
        LStroke := DashStroke([3, 2]);
      slsDot:
        LStroke := DashStroke([1, 2]);
      slsDashDot:
        LStroke := DashStroke([3, 2, 1, 2]);
      slsDashDotDot:
        LStroke := DashStroke([3, 2, 1, 2, 1, 2]);
    end;

    case FShape of
      sckRectangle, sckSquare:
        if LSolid then
          D2D.DrawRect(LDraw, LLineColor, 1.0, LLW)
        else
          D2D.DrawRectEx(LDraw, LLineColor, LStroke, 1.0, LLW);
      sckRoundRect, sckRoundSquare:
        if LSolid then
          D2D.DrawRoundRectOutline(LDraw, LRadius, LLineColor, 1.0, LLW)
        else
          D2D.DrawRoundRectOutlineEx(LDraw, LRadius, LLineColor, LStroke, 1.0, LLW);
      sckEllipse, sckCircle:
        if LSolid then
          D2D.DrawEllipse(LDraw, LLineColor, 1.0, LLW)
        else
        begin
          PathEllipse(LDraw, LLW / 2);
          D2D.StrokePathEx(TColorArgb.FromColor(LLineColor), LLW, LStroke);
        end;
    else
      if LSolid then
        D2D.DrawPolygon(LPoly, LLineColor, 1.0, LLW)
      else
      begin
        PathPolygon(LPoly);
        D2D.StrokePathEx(TColorArgb.FromColor(LLineColor), LLW, LStroke);
      end;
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

procedure TShape.SetBrush(AValue: TBrush);
begin
  FBrush.Assign(AValue);
end;

procedure TShape.SetPen(AValue: TPen);
begin
  FPen.Assign(AValue);
end;

function TShape.GetFillColor: TColor;
begin
  Result := if FBrush.Style = bsClear then clNone else FBrush.Color;
end;

procedure TShape.SetFillColor(AValue: TColor);
begin
  if AValue = clNone then
    FBrush.Style := bsClear
  else
    FBrush.Color := AValue;
end;

function TShape.GetFillStyle: TBrushStyle;
begin
  Result := FBrush.Style;
end;

procedure TShape.SetFillStyle(AValue: TBrushStyle);
begin
  FBrush.Style := AValue;
end;

function TShape.IsFillStyleStored: Boolean;
begin
  Result := not (FBrush.Style in [bsSolid, bsClear]);
end;

function TShape.GetLineColor: TColor;
begin
  Result := if FPen.Style = psClear then clNone else FPen.Color;
end;

procedure TShape.SetLineColor(AValue: TColor);
begin
  if AValue = clNone then
  begin
    FPen.Style := psClear;
    Exit;
  end;

  FPen.Color := AValue;
  if FPen.Style = psClear then
    FPen.Style := PenStyles[FHiddenLineStyle];
end;

function TShape.GetLineStyle: TShapeLineStyle;
begin
  if FPen.Style = psClear then
    Exit(FHiddenLineStyle);

  Result := slsSolid;
  for var Style := Low(TShapeLineStyle) to High(TShapeLineStyle) do
    if PenStyles[Style] = FPen.Style then
      Result := Style;
end;

procedure TShape.SetLineStyle(AValue: TShapeLineStyle);
begin
  { 감춘 선은 모양을 정해도 감춘 채다 }
  FHiddenLineStyle := AValue;
  if FPen.Style <> psClear then
    FPen.Style := PenStyles[AValue];
end;

function TShape.GetLineWidth: Integer;
begin
  Result := FPen.Width;
end;

procedure TShape.SetLineWidth(AValue: Integer);
begin
  FPen.Width := Max(0, AValue);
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
