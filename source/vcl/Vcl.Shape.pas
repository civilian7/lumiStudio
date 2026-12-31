/// <summary>
///   Shape control. Platform D2D version corresponding to TShape.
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
  /// <summary>Outline line style.</summary>
  /// <remarks>Pairs one to one with psSolid … psInsideFrame of <c>Pen.Style</c>. The line is always drawn inside the
  ///   shape, so <c>slsInsideFrame</c> looks the same as solid.</remarks>
  TShapeLineStyle = (
    slsSolid,
    slsDash,
    slsDot,
    slsDashDot,
    slsDashDotDot,
    slsInsideFrame
  );

  /// <summary>
  ///   Shape kind.
  /// </summary>
  TShapeKind = (
    sckRectangle,
    sckSquare,
    sckRoundRect,
    sckRoundSquare,
    sckEllipse,
    sckCircle,
    { The five below are all polygons, so fill and outline use the same vertex array: changing only one side cannot
      make the shapes diverge. }
    /// Upward equilateral triangle.
    sckTriangle,
    /// Rhombus (diamond).
    sckDiamond,
    /// Regular hexagon (flat orientation: pointed left and right).
    sckHexagon,
    /// Five-pointed star.
    sckStar5,
    /// Arrow pointing right.
    sckArrowRight
  );

  /// <summary>
  ///   Theme-aware shape control. Corresponds to VCL TShape.
  ///   Renders Fill+Stroke with D2D.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TShape = class(TCustomControl, IAccessibleControl)
  private
    FShape: TShapeKind;
    { Color, pattern and line exist only in these two. FillColor, LineColor … are other names for the same values. }
    FBrush: TBrush;
    FPen: TPen;
    { The value LineStyle remembers while the line is hidden (psClear). Shown again, it is drawn in this style. }
    FHiddenLineStyle: TShapeLineStyle;
    FCornerRadius: Integer;

    /// <summary>
    ///   Vertices of polygon-type shapes. Fill and outline use the same array.
    /// </summary>
    /// <param name="ARect">Rectangle the shape goes into.</param>
    /// <param name="AStrokeWidth">Outline thickness (used to inset so the stroke does not stick out).</param>
    /// <returns>Vertex array. Empty for non-polygon shapes.</returns>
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

    /// <summary>Builds the ellipse path on the canvas.</summary>
    procedure PathEllipse(const ARect: TRect; AInset: Single);
    /// <summary>Builds the polygon path on the canvas.</summary>
    procedure PathPolygon(const APoints: TArray<TPoint>);
    /// <summary>Draws the brush pattern (<c>bsCross</c> …) or bitmap inside the shape. The gaps between pattern lines
/// are transparent.</summary>
    procedure FillPattern(const ARect: TRect; ARadius: Integer; const APoints: TArray<TPoint>; AColor: TColor);
    procedure SetCornerRadius(AValue: Integer);
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    // IAccessibleControl: UIA decorative Pane (a shape is not an interaction element).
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
    /// <summary>Redraws when Brush or Pen changes (Delphi's name).</summary>
    procedure StyleChanged(Sender: TObject);

    { Re-exposed inherited properties: they must be published, not public, to show in the object inspector and be saved
      in .dfm (principle of maximum property exposure). }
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
    /// <summary>Shape kind (default sckRectangle).</summary>
    property Shape: TShapeKind read FShape write SetShape default sckRectangle;
    /// <summary>Fill color (clDefault → Theme('bg.input'), clNone → not filled). The same value as
/// <c>Brush.Color</c>.</summary>
    property FillColor: TColor read GetFillColor write SetFillColor default clDefault;
    /// <summary>Fill pattern. The same value as <c>Brush.Style</c>. Only the pattern is written to the form file
/// (bsClear is FillColor = clNone).</summary>
    property FillStyle: TBrushStyle read GetFillStyle write SetFillStyle stored IsFillStyleStored default bsSolid;
    /// <summary>Outline color (clDefault → Theme('border'), clNone → omitted). The same value as
/// <c>Pen.Color</c>.</summary>
    property LineColor: TColor read GetLineColor write SetLineColor default clDefault;
    /// <summary>Outline line style (solid by default). See <see cref="TShapeLineStyle"/>.</summary>
    property LineStyle: TShapeLineStyle read GetLineStyle write SetLineStyle default slsSolid;
    /// <summary>Outline thickness, 96DPI logical value. 0 means no line. The same value as <c>Pen.Width</c>.</summary>
    property LineWidth: Integer read GetLineWidth write SetLineWidth default 1;
    /// <summary>Rounded corner radius, 96DPI logical value (RoundRect/RoundSquare only).</summary>
    property CornerRadius: Integer read FCornerRadius write SetCornerRadius default 8;
    /// <summary>Delphi's name. The same value as <c>FillColor</c>, <c>FillStyle</c>, so it is written to the form file
/// only under those names.</summary>
    /// <remarks>An unset <c>Brush.Color</c> is clDefault (theme color). <c>Brush.Bitmap</c> is not written to the
    /// form file.</remarks>
    property Brush: TBrush read FBrush write SetBrush stored False;
    /// <summary>Delphi's name. The same value as <c>LineColor</c>, <c>LineStyle</c>, <c>LineWidth</c>.</summary>
    /// <remarks><c>Pen.Mode</c> is not used. A shape is drawn without mixing with the background color.</remarks>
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
