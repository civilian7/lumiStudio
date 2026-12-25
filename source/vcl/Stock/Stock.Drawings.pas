/// <summary>주식 차트의 그리기 도구 — 추세선, 채널, 피보나치, 갠, 글 등.</summary>
/// <remarks>도구는 자기 모양(선·면·글)을 만들 뿐이다. 그리기와 집기가 같은 모양을 쓰므로 보이는 대로 집힌다.</remarks>
unit Stock.Drawings;

interface

{$REGION 'uses'}
uses
  System.Types,
  System.UITypes,
  System.Classes,
  System.SysUtils,
  System.Generics.Collections,
  System.Json,
  Vcl.Canvas,
  Stock.Types,
  Stock.Bars,
  Stock.Map;
{$ENDREGION}

type
  TStockDrawingKind = (
    dkTrendLine, dkRay, dkExtendedLine, dkArrow, dkHorizontalLine, dkVerticalLine, dkCrossLine,
    dkParallelChannel, dkRegressionChannel, dkPitchfork, dkRectangle, dkEllipse,
    dkFibRetracement, dkFibExtension, dkFibFan, dkFibArc, dkFibTimeZone,
    dkGannFan, dkSpeedFan, dkCycle, dkThirds, dkQuarters, dkElliottWave,
    dkAnchoredVwap, dkFreehand, dkText, dkCallout, dkPriceLabel, dkMeasure);

  TStockDrawingKindHelper = record helper for TStockDrawingKind
    /// <summary>찍을 점의 수. 0 이면 누른 채 그어 만든다(손으로 긋는 선).</summary>
    function PointsNeeded: Integer;
    /// <summary>파일에 적는 이름.</summary>
    function Name: string;
    /// <summary>화면에 보일 이름.</summary>
    function Caption: string;
    /// <summary>글을 가지는 도구인가.</summary>
    function HasText: Boolean;
    class function TryParse(const AName: string; out AKind: TStockDrawingKind): Boolean; static;
  end;

  TStockDash = (sdSolid, sdDash, sdDot);

  TStockStroke = record
    Points: TArray<TPointF>;
    Dash: TStockDash;
    Opacity: Single;
  end;

  TStockFill = record
    Points: TArray<TPointF>;
    Opacity: Single;
  end;

  TStockLabel = record
    Text: string;
    /// <summary>글 상자의 기준점: 세로로는 가운데, 가로로는 Align 쪽 끝.</summary>
    At: TPointF;
    Align: TAlignment;
    /// <summary>색을 채운 상자에 적는다.</summary>
    IsBoxed: Boolean;
    /// <summary>그릴 때 정해지는 자리.</summary>
    Bounds: TRectF;
  end;

  /// <summary>도구 하나가 만든 모양.</summary>
  TStockShape = record
    Strokes: TArray<TStockStroke>;
    Fills: TArray<TStockFill>;
    Labels: TArray<TStockLabel>;
    procedure AddPath(const APoints: TArray<TPointF>; AOpacity: Single = 1; ADash: TStockDash = sdSolid);
    procedure AddLine(const AFrom, ATo: TPointF; AOpacity: Single = 1; ADash: TStockDash = sdSolid);
    procedure AddFill(const APoints: TArray<TPointF>; AOpacity: Single);
    procedure AddLabel(const AText: string; AX, AY: Single; AAlign: TAlignment = taLeftJustify; AIsBoxed: Boolean = False);
    /// <summary>자리가 선에 닿거나 글 상자 안인가.</summary>
    function IsAt(AX, AY, ATolerance: Single): Boolean;
    procedure Paint(const ACanvas: TCanvasBase; const AColor: TColorArgb; AWidth: Single; const AFontName: string;
      AFontSize: Single);
  end;

  /// <summary>차트에 그린 것 하나.</summary>
  TStockDrawing = class
  private
    FKind: TStockDrawingKind;
  public
    Points: TStockPoints;
    Color: TColor;
    LineWidth: Single;
    Dash: TStockDash;
    Text: string;
    Visible: Boolean;
    /// <summary>옮기거나 지우지 못하게.</summary>
    Locked: Boolean;
    constructor Create(AKind: TStockDrawingKind);
    /// <summary>모양. 점이 모자라면 있는 점까지의 선이다(찍는 동안).</summary>
    /// <param name="AMask">값을 적을 형식.</param>
    function ShapeOn(const AMap: TStockMap; const AMask: string): TStockShape;
    /// <summary>점 하나(APoint)나, -1 이면 전체를 AFrom 에서 ATo 만큼 옮긴다. AStart 는 옮기기 전의 점들.</summary>
    procedure Drag(const AMap: TStockMap; const AStart: TStockPoints; APoint: Integer; const AFrom, ATo: TPointF);
    function ToJson: TJsonObject;
    /// <summary>적힌 것을 읽는다. 모르는 도구이거나 점이 없으면 nil.</summary>
    class function FromJson(AJson: TJsonObject): TStockDrawing;
    property Kind: TStockDrawingKind read FKind;
  end;

  /// <summary>차트에 그린 것들. 뒤의 것이 위에 있다.</summary>
  TStockDrawings = class(TObjectList<TStockDrawing>)
  public
    function Add(AKind: TStockDrawingKind; const APoints: TStockPoints): TStockDrawing; overload;
    function ToJson: TJsonArray;
    procedure LoadJson(AJson: TJsonArray);
    /// <summary>TStockDrawing.FromJson 이 만든 것을 더한다. 그 뒤로는 목록의 것이다.</summary>
    procedure AddLoaded(ADrawing: TStockDrawing);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Lang;
{$ENDREGION}

resourcestring
  SStockTrendLine = '추세선';
  SStockRay = '반직선';
  SStockExtendedLine = '연장선';
  SStockArrow = '화살표';
  SStockHorizontalLine = '수평선';
  SStockVerticalLine = '수직선';
  SStockCrossLine = '십자선';
  SStockParallelChannel = '평행 채널';
  SStockRegressionChannel = '회귀 채널';
  SStockPitchfork = '피치포크';
  SStockRectangle = '사각형';
  SStockEllipse = '타원';
  SStockFibRetracement = '피보나치 되돌림';
  SStockFibExtension = '피보나치 확장';
  SStockFibFan = '피보나치 팬';
  SStockFibArc = '피보나치 호';
  SStockFibTimeZone = '피보나치 시간대';
  SStockGannFan = '갠 팬';
  SStockSpeedFan = '속도 저항 팬';
  SStockCycle = '주기선';
  SStockThirds = '삼등분선';
  SStockQuarters = '사등분선';
  SStockElliottWave = '엘리엇 파동';
  SStockAnchoredVwap = '기준점 VWAP';
  SStockFreehand = '연필';
  SStockText = '글';
  SStockCallout = '설명';
  SStockPriceLabel = '가격표';
  SStockMeasure = '측정';
  SStockMeasuredFmt = '%s (%s)' + #10 + '봉 %d개, %d일';

var
  DrawingsResStrings: array[0..29] of TResStringItem;

const
  KIND_NAMES: array[TStockDrawingKind] of string = (
    'trendLine', 'ray', 'extendedLine', 'arrow', 'horizontalLine', 'verticalLine', 'crossLine',
    'parallelChannel', 'regressionChannel', 'pitchfork', 'rectangle', 'ellipse',
    'fibRetracement', 'fibExtension', 'fibFan', 'fibArc', 'fibTimeZone',
    'gannFan', 'speedFan', 'cycle', 'thirds', 'quarters', 'elliottWave',
    'anchoredVwap', 'freehand', 'text', 'callout', 'priceLabel', 'measure');

  DASH_NAMES: array[TStockDash] of string = ('solid', 'dash', 'dot');

  LINE_HEIGHT = 15;

{$REGION 'TStockDrawingKindHelper'}
function TStockDrawingKindHelper.PointsNeeded: Integer;
begin
  case Self of
    dkHorizontalLine, dkVerticalLine, dkCrossLine, dkAnchoredVwap, dkText, dkPriceLabel:
      Result := 1;
    dkParallelChannel, dkPitchfork, dkFibExtension:
      Result := 3;
    dkElliottWave:
      Result := 6;
    dkFreehand:
      Result := 0;
  else
    Result := 2;
  end;
end;

function TStockDrawingKindHelper.Name: string;
begin
  Result := KIND_NAMES[Self];
end;

function TStockDrawingKindHelper.Caption: string;
begin
  case Self of
    dkTrendLine: Result := SStockTrendLine;
    dkRay: Result := SStockRay;
    dkExtendedLine: Result := SStockExtendedLine;
    dkArrow: Result := SStockArrow;
    dkHorizontalLine: Result := SStockHorizontalLine;
    dkVerticalLine: Result := SStockVerticalLine;
    dkCrossLine: Result := SStockCrossLine;
    dkParallelChannel: Result := SStockParallelChannel;
    dkRegressionChannel: Result := SStockRegressionChannel;
    dkPitchfork: Result := SStockPitchfork;
    dkRectangle: Result := SStockRectangle;
    dkEllipse: Result := SStockEllipse;
    dkFibRetracement: Result := SStockFibRetracement;
    dkFibExtension: Result := SStockFibExtension;
    dkFibFan: Result := SStockFibFan;
    dkFibArc: Result := SStockFibArc;
    dkFibTimeZone: Result := SStockFibTimeZone;
    dkGannFan: Result := SStockGannFan;
    dkSpeedFan: Result := SStockSpeedFan;
    dkCycle: Result := SStockCycle;
    dkThirds: Result := SStockThirds;
    dkQuarters: Result := SStockQuarters;
    dkElliottWave: Result := SStockElliottWave;
    dkAnchoredVwap: Result := SStockAnchoredVwap;
    dkFreehand: Result := SStockFreehand;
    dkText: Result := SStockText;
    dkCallout: Result := SStockCallout;
    dkPriceLabel: Result := SStockPriceLabel;
  else
    Result := SStockMeasure;
  end;
end;

function TStockDrawingKindHelper.HasText: Boolean;
begin
  Result := Self in [dkText, dkCallout];
end;

class function TStockDrawingKindHelper.TryParse(const AName: string; out AKind: TStockDrawingKind): Boolean;
begin
  for var LKind := Low(TStockDrawingKind) to High(TStockDrawingKind) do
  begin
    if SameText(KIND_NAMES[LKind], AName) then
    begin
      AKind := LKind;
      Exit(True);
    end;
  end;

  Result := False;
end;
{$ENDREGION}

{$REGION 'TStockShape'}
procedure TStockShape.AddPath(const APoints: TArray<TPointF>; AOpacity: Single; ADash: TStockDash);
begin
  var LStroke: TStockStroke;
  LStroke.Points := APoints;
  LStroke.Opacity := AOpacity;
  LStroke.Dash := ADash;
  Strokes := Strokes + [LStroke];
end;

procedure TStockShape.AddLine(const AFrom, ATo: TPointF; AOpacity: Single; ADash: TStockDash);
begin
  AddPath([AFrom, ATo], AOpacity, ADash);
end;

procedure TStockShape.AddFill(const APoints: TArray<TPointF>; AOpacity: Single);
begin
  var LFill: TStockFill;
  LFill.Points := APoints;
  LFill.Opacity := AOpacity;
  Fills := Fills + [LFill];
end;

procedure TStockShape.AddLabel(const AText: string; AX, AY: Single; AAlign: TAlignment; AIsBoxed: Boolean);
begin
  var LLabel := Default(TStockLabel);
  LLabel.Text := AText;
  LLabel.At := TPointF.Create(AX, AY);
  LLabel.Align := AAlign;
  LLabel.IsBoxed := AIsBoxed;
  Labels := Labels + [LLabel];
end;

function DistanceTo(const APoint, AFrom, ATo: TPointF): Double;
begin
  var LX: Double := ATo.X - AFrom.X;
  var LY: Double := ATo.Y - AFrom.Y;
  var LSquare := LX * LX + LY * LY;
  var LPart: Double := 0;
  if LSquare > 0 then
  begin
    LPart := EnsureRange(((APoint.X - AFrom.X) * LX + (APoint.Y - AFrom.Y) * LY) / LSquare, 0.0, 1.0);
  end;

  Result := Hypot(AFrom.X + LX * LPart - APoint.X, AFrom.Y + LY * LPart - APoint.Y);
end;

function TStockShape.IsAt(AX, AY, ATolerance: Single): Boolean;
begin
  var LPoint := TPointF.Create(AX, AY);
  for var LLabel in Labels do
  begin
    if LLabel.Bounds.Contains(LPoint) then
    begin
      Exit(True);
    end;
  end;

  for var LStroke in Strokes do
  begin
    for var I := 1 to High(LStroke.Points) do
    begin
      if DistanceTo(LPoint, LStroke.Points[I - 1], LStroke.Points[I]) <= ATolerance then
      begin
        Exit(True);
      end;
    end;
  end;

  Result := False;
end;

procedure TracePath(const ACanvas: TCanvasBase; const APoints: TArray<TPointF>);
begin
  ACanvas.BeginPath;
  for var I := 0 to High(APoints) do
  begin
    if I = 0 then
    begin
      ACanvas.MoveTo(APoints[I].X, APoints[I].Y);
    end
    else
    begin
      ACanvas.LineTo(APoints[I].X, APoints[I].Y);
    end;
  end;
end;

procedure TStockShape.Paint(const ACanvas: TCanvasBase; const AColor: TColorArgb; AWidth: Single;
  const AFontName: string; AFontSize: Single);
begin
  for var LFill in Fills do
  begin
    TracePath(ACanvas, LFill.Points);
    ACanvas.ClosePath;
    ACanvas.FillPath(AColor.WithAlphaF(LFill.Opacity));
  end;

  for var LStroke in Strokes do
  begin
    if Length(LStroke.Points) < 2 then
    begin
      Continue;
    end;

    TracePath(ACanvas, LStroke.Points);
    if LStroke.Dash = sdSolid then
    begin
      ACanvas.StrokePath(AColor.WithAlphaF(LStroke.Opacity), AWidth);
    end
    else
    begin
      ACanvas.StrokePathDashed(AColor.WithAlphaF(LStroke.Opacity), AWidth, LStroke.Dash = sdDot);
    end;
  end;

  ACanvas.SetFont(AFontName, AFontSize);
  for var I := 0 to High(Labels) do
  begin
    var LLabel := Labels[I];
    var LLines := LLabel.Text.Replace(#13, '').Split([#10]);
    var LWidth: Single := 0;
    var LHeight: Single := 0;
    for var LLine in LLines do
    begin
      var LSize := ACanvas.MeasureText(LLine);
      LWidth := Max(LWidth, LSize.Width);
      LHeight := Max(LHeight, LSize.Height);
    end;

    var LPad: Single := if LLabel.IsBoxed then 5 else 0;
    var LFull := LWidth + LPad * 2;
    var LLeft := LLabel.At.X;
    case LLabel.Align of
      taCenter: LLeft := LLeft - LFull / 2;
      taRightJustify: LLeft := LLeft - LFull;
    end;

    var LTall := LHeight * Length(LLines) + (if LLabel.IsBoxed then 4 else 0);
    Labels[I].Bounds := TRectF.Create(LLeft, LLabel.At.Y - LTall / 2, LLeft + LFull, LLabel.At.Y + LTall / 2);
    var LInk := AColor;
    if LLabel.IsBoxed then
    begin
      ACanvas.FillRect(Labels[I].Bounds, AColor);
      // 상자의 색 위에서 읽히는 쪽
      var LLight := 0.299 * AColor.RedF + 0.587 * AColor.GreenF + 0.114 * AColor.BlueF;
      LInk := if LLight > 0.6 then TColorArgb.Black else TColorArgb.White;
    end;

    var LY := LLabel.At.Y - LHeight * Length(LLines) / 2;
    for var LLine in LLines do
    begin
      ACanvas.DrawText(LLine, LLeft + LPad, LY, LInk);
      LY := LY + LHeight;
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TStockDrawing'}
constructor TStockDrawing.Create(AKind: TStockDrawingKind);
begin
  inherited Create;
  FKind := AKind;
  Color := TColor($E07D25);
  LineWidth := 1.5;
  Visible := True;
end;

{ ATo 를 지나 영역 밖까지 }
function Beyond(const AFrom, ATo: TPointF; const APlot: TRectF): TPointF;
begin
  var LX: Double := ATo.X - AFrom.X;
  var LY: Double := ATo.Y - AFrom.Y;
  var LLength := Hypot(LX, LY);
  if LLength < 0.01 then
  begin
    Exit(ATo);
  end;

  var LReach := (APlot.Width + APlot.Height + Abs(AFrom.X - APlot.Left) + Abs(AFrom.Y - APlot.Top)) / LLength;
  Result := TPointF.Create(AFrom.X + LX * LReach, AFrom.Y + LY * LReach);
end;

function Moved(const APoint: TPointF; AX, AY: Double): TPointF;
begin
  Result := TPointF.Create(APoint.X + AX, APoint.Y + AY);
end;

function Between(const AFrom, ATo: TPointF; APart: Double): TPointF;
begin
  Result := TPointF.Create(AFrom.X + (ATo.X - AFrom.X) * APart, AFrom.Y + (ATo.Y - AFrom.Y) * APart);
end;

function ArcPoints(const ACenter: TPointF; ARadiusX, ARadiusY, AFrom, ASweep: Double): TArray<TPointF>;
const
  STEPS = 64;
begin
  SetLength(Result, STEPS + 1);
  for var I := 0 to STEPS do
  begin
    var LAngle := AFrom + ASweep * I / STEPS;
    Result[I] := Moved(ACenter, Cos(LAngle) * ARadiusX, Sin(LAngle) * ARadiusY);
  end;
end;

{ 두 점 사이 봉들의 종가에 맞춘 직선과, 위아래로 표준편차 두 배 }
procedure AddRegression(var AShape: TStockShape; const AMap: TStockMap; AFrom, ATo: Double);
begin
  var LFirst := Max(0, Ceil(Min(AFrom, ATo)));
  var LLast := Min(AMap.Bars.Count - 1, Floor(Max(AFrom, ATo)));
  var LCount := LLast - LFirst + 1;
  if LCount < 3 then
  begin
    Exit;
  end;

  var LMeanX := (LCount - 1) / 2;
  var LMeanY: Double := 0;
  for var I := LFirst to LLast do
  begin
    LMeanY := LMeanY + AMap.Bars[I].Close / LCount;
  end;

  var LAcross: Double := 0;
  var LSquare: Double := 0;
  for var I := LFirst to LLast do
  begin
    var LX := I - LFirst - LMeanX;
    LAcross := LAcross + LX * (AMap.Bars[I].Close - LMeanY);
    LSquare := LSquare + LX * LX;
  end;

  var LSlope := LAcross / LSquare;
  var LStart := LMeanY - LSlope * LMeanX;
  var LSpread: Double := 0;
  for var I := LFirst to LLast do
  begin
    LSpread := LSpread + Sqr(AMap.Bars[I].Close - LStart - LSlope * (I - LFirst));
  end;

  LSpread := 2 * Sqrt(LSpread / LCount);
  var LEnd := LStart + LSlope * (LCount - 1);
  var LLeft := AMap.X(LFirst);
  var LRight := AMap.X(LLast);
  var LUpper: TArray<TPointF> := [TPointF.Create(LLeft, AMap.Y(LStart + LSpread)), TPointF.Create(LRight, AMap.Y(LEnd + LSpread))];
  var LLower: TArray<TPointF> := [TPointF.Create(LLeft, AMap.Y(LStart - LSpread)), TPointF.Create(LRight, AMap.Y(LEnd - LSpread))];
  AShape.AddFill([LUpper[0], LUpper[1], LLower[1], LLower[0]], 0.08);
  AShape.AddPath(LUpper);
  AShape.AddPath(LLower);
  AShape.AddLine(TPointF.Create(LLeft, AMap.Y(LStart)), TPointF.Create(LRight, AMap.Y(LEnd)), 0.8, sdDash);
end;

procedure AddVwap(var AShape: TStockShape; const AMap: TStockMap; AFrom: Double);
begin
  var LPaid: Double := 0;
  var LVolume: Double := 0;
  var LPoints: TArray<TPointF> := nil;
  for var I := Max(0, Round(AFrom)) to AMap.Bars.Count - 1 do
  begin
    var LBar := AMap.Bars[I];
    LPaid := LPaid + (LBar.High + LBar.Low + LBar.Close) / 3 * LBar.Volume;
    LVolume := LVolume + LBar.Volume;
    if I > AMap.Last + 1 then
    begin
      Break;
    end;

    if (LVolume > 0) and (I >= AMap.First - 1) then
    begin
      LPoints := LPoints + [TPointF.Create(AMap.X(I), AMap.Y(LPaid / LVolume))];
    end;
  end;

  AShape.AddPath(LPoints);
end;

function TStockDrawing.ShapeOn(const AMap: TStockMap; const AMask: string): TStockShape;
const
  RETRACED: array[0..6] of Double = (0, 0.236, 0.382, 0.5, 0.618, 0.786, 1);
  EXTENDED: array[0..6] of Double = (0, 0.618, 1, 1.272, 1.618, 2, 2.618);
  FAN: array[0..2] of Double = (0.382, 0.5, 0.618);
  ZONES: array[0..9] of Integer = (0, 1, 2, 3, 5, 8, 13, 21, 34, 55);
  GANN: array[0..8] of Double = (1 / 8, 1 / 4, 1 / 3, 1 / 2, 1, 2, 3, 4, 8);
  SPEEDS: array[0..2] of Double = (1 / 3, 2 / 3, 1);
begin
  Result := Default(TStockShape);
  var LPlot := AMap.Plot;
  var LAt: TArray<TPointF> := nil;
  for var LPoint in Points do
  begin
    LAt := LAt + [AMap.PointOf(LPoint)];
  end;

  if LAt = nil then
  begin
    Exit;
  end;

  if (Length(LAt) < FKind.PointsNeeded) or (FKind = dkFreehand) then
  begin
    Result.AddPath(LAt, 1, Dash);
    Exit;
  end;

  case FKind of
    dkTrendLine:
      Result.AddLine(LAt[0], LAt[1], 1, Dash);
    dkRay:
      Result.AddLine(LAt[0], Beyond(LAt[0], LAt[1], LPlot), 1, Dash);
    dkExtendedLine:
      Result.AddLine(Beyond(LAt[1], LAt[0], LPlot), Beyond(LAt[0], LAt[1], LPlot), 1, Dash);

    dkArrow, dkCallout:
      begin
        // 화살표는 뒤의 점에, 설명의 화살촉은 가리키는 앞의 점에
        var LTip := if FKind = dkArrow then LAt[1] else LAt[0];
        var LTail := if FKind = dkArrow then LAt[0] else LAt[1];
        Result.AddLine(LTail, LTip, 1, Dash);
        var LAngle := ArcTan2(LTail.Y - LTip.Y, LTail.X - LTip.X);
        Result.AddPath([Moved(LTip, Cos(LAngle - 0.45) * 10, Sin(LAngle - 0.45) * 10), LTip,
          Moved(LTip, Cos(LAngle + 0.45) * 10, Sin(LAngle + 0.45) * 10)]);
        if FKind = dkCallout then
        begin
          Result.AddLabel(Text, LTail.X, LTail.Y, taCenter, True);
        end;
      end;

    dkHorizontalLine, dkVerticalLine, dkCrossLine:
      begin
        if FKind <> dkVerticalLine then
        begin
          Result.AddLine(TPointF.Create(LPlot.Left, LAt[0].Y), TPointF.Create(LPlot.Right, LAt[0].Y), 1, Dash);
          Result.AddLabel(FormatFloat(AMask, Points[0].Price), LPlot.Left + 4, LAt[0].Y - LINE_HEIGHT / 2);
        end;

        if FKind <> dkHorizontalLine then
        begin
          Result.AddLine(TPointF.Create(LAt[0].X, LPlot.Top), TPointF.Create(LAt[0].X, LPlot.Bottom), 1, Dash);
        end;
      end;

    dkParallelChannel:
      begin
        // 셋째 점을 지나는 나란한 선까지의 세로 거리
        var LGap: Double := LAt[2].Y - LAt[0].Y;
        if Abs(LAt[1].X - LAt[0].X) > 0.01 then
        begin
          LGap := LAt[2].Y - Between(LAt[0], LAt[1], (LAt[2].X - LAt[0].X) / (LAt[1].X - LAt[0].X)).Y;
        end;

        Result.AddFill([LAt[0], LAt[1], Moved(LAt[1], 0, LGap), Moved(LAt[0], 0, LGap)], 0.08);
        Result.AddLine(LAt[0], LAt[1], 1, Dash);
        Result.AddLine(Moved(LAt[0], 0, LGap), Moved(LAt[1], 0, LGap), 1, Dash);
        Result.AddLine(Moved(LAt[0], 0, LGap / 2), Moved(LAt[1], 0, LGap / 2), 0.6, sdDash);
      end;

    dkRegressionChannel:
      AddRegression(Result, AMap, AMap.BarOf(Points[0]), AMap.BarOf(Points[1]));

    dkPitchfork:
      begin
        var LMiddle := Between(LAt[1], LAt[2], 0.5);
        var LFar := Beyond(LAt[0], LMiddle, LPlot);
        var LX: Double := LFar.X - LAt[0].X;
        var LY: Double := LFar.Y - LAt[0].Y;
        Result.AddLine(LAt[0], LFar, 1, Dash);
        Result.AddLine(LAt[1], Moved(LAt[1], LX, LY), 1, Dash);
        Result.AddLine(LAt[2], Moved(LAt[2], LX, LY), 1, Dash);
        Result.AddLine(LAt[1], LAt[2], 0.6);
      end;

    dkRectangle, dkMeasure:
      begin
        var LCorners: TArray<TPointF> := [LAt[0], TPointF.Create(LAt[1].X, LAt[0].Y), LAt[1],
          TPointF.Create(LAt[0].X, LAt[1].Y), LAt[0]];
        Result.AddFill(LCorners, 0.12);
        if FKind = dkRectangle then
        begin
          Result.AddPath(LCorners, 1, Dash);
          Exit;
        end;

        Result.AddPath(LCorners, 0.5, sdDash);
        Result.AddLine(LAt[0], LAt[1]);
        var LFrom := AMap.BarOf(Points[0]);
        var LTo := AMap.BarOf(Points[1]);
        var LChange := Points[1].Price - Points[0].Price;
        var LPercent := if Points[0].Price <> 0 then FormatFloat('+0.00%;-0.00%', LChange / Points[0].Price * 100) else '';
        var LDays := Round(StockDate(Points[1].Time) - StockDate(Points[0].Time));
        var LSigned := (if LChange > 0 then '+' else '') + FormatFloat(AMask, LChange);
        // 재는 쪽의 끝, 상자 밖에
        var LY := if LAt[1].Y < LAt[0].Y then LAt[1].Y - 24 else LAt[1].Y + 24;
        Result.AddLabel(Format(SStockMeasuredFmt, [LSigned, LPercent, Round(LTo - LFrom), LDays]),
          (LAt[0].X + LAt[1].X) / 2, EnsureRange(LY, LPlot.Top + 20, LPlot.Bottom - 20), taCenter, True);
      end;

    dkEllipse:
      begin
        var LRing := ArcPoints(Between(LAt[0], LAt[1], 0.5), Abs(LAt[1].X - LAt[0].X) / 2,
          Abs(LAt[1].Y - LAt[0].Y) / 2, 0, 2 * Pi);
        Result.AddFill(LRing, 0.12);
        Result.AddPath(LRing, 1, Dash);
      end;

    dkFibRetracement:
      for var LLevel in RETRACED do
      begin
        // 움직임의 끝에서 되돌아간 만큼
        var LPrice := Points[1].Price + (Points[0].Price - Points[1].Price) * LLevel;
        var LY := AMap.Y(LPrice);
        Result.AddLine(TPointF.Create(Min(LAt[0].X, LAt[1].X), LY), TPointF.Create(LPlot.Right, LY),
          if (LLevel = 0) or (LLevel = 1) then 1 else 0.7, Dash);
        Result.AddLabel(Format('%s  %s', [FormatFloat('0.###', LLevel), FormatFloat(AMask, LPrice)]), LPlot.Right - 4,
          LY - LINE_HEIGHT / 2, taRightJustify);
      end;

    dkFibExtension:
      begin
        Result.AddPath(LAt, 0.6, sdDash);
        for var LLevel in EXTENDED do
        begin
          var LPrice := Points[2].Price + (Points[1].Price - Points[0].Price) * LLevel;
          var LY := AMap.Y(LPrice);
          Result.AddLine(TPointF.Create(LAt[2].X, LY), TPointF.Create(LPlot.Right, LY), 0.8, Dash);
          Result.AddLabel(Format('%s  %s', [FormatFloat('0.###', LLevel), FormatFloat(AMask, LPrice)]), LPlot.Right - 4,
            LY - LINE_HEIGHT / 2, taRightJustify);
        end;
      end;

    dkFibFan:
      begin
        Result.AddLine(LAt[0], LAt[1], 0.6, sdDash);
        for var LLevel in FAN do
        begin
          var LThrough := TPointF.Create(LAt[1].X, LAt[1].Y + (LAt[0].Y - LAt[1].Y) * LLevel);
          Result.AddLine(LAt[0], Beyond(LAt[0], LThrough, LPlot), 1, Dash);
          Result.AddLabel(FormatFloat('0.###', LLevel), LThrough.X + 4, LThrough.Y);
        end;
      end;

    dkFibArc:
      begin
        Result.AddLine(LAt[0], LAt[1], 0.6, sdDash);
        var LRadius := Hypot(LAt[1].X - LAt[0].X, LAt[1].Y - LAt[0].Y);
        // 움직임이 온 쪽의 반원
        var LFrom := if LAt[0].Y > LAt[1].Y then 0 else Pi;
        for var LLevel in FAN do
        begin
          Result.AddPath(ArcPoints(LAt[1], LRadius * LLevel, LRadius * LLevel, LFrom, Pi), 1, Dash);
        end;
      end;

    dkFibTimeZone:
      for var LZone in ZONES do
      begin
        var LX := LAt[0].X + (LAt[1].X - LAt[0].X) * LZone;
        Result.AddLine(TPointF.Create(LX, LPlot.Top), TPointF.Create(LX, LPlot.Bottom), 0.8, Dash);
        Result.AddLabel(LZone.ToString, LX + 3, LPlot.Bottom - LINE_HEIGHT / 2);
      end;

    dkGannFan:
      for var LRatio in GANN do
      begin
        Result.AddLine(LAt[0], Beyond(LAt[0], TPointF.Create(LAt[1].X, LAt[0].Y + (LAt[1].Y - LAt[0].Y) * LRatio), LPlot),
          if LRatio = 1 then 1 else 0.7, Dash);
      end;

    dkSpeedFan:
      for var LRatio in SPEEDS do
      begin
        Result.AddLine(LAt[0], Beyond(LAt[0], TPointF.Create(LAt[1].X, LAt[0].Y + (LAt[1].Y - LAt[0].Y) * LRatio), LPlot),
          1, Dash);
      end;

    dkCycle:
      begin
        // 너무 촘촘하면 두 선만
        var LStep := Abs(LAt[1].X - LAt[0].X);
        var LX := Min(LAt[0].X, LAt[1].X);
        var LEnd := if LStep < 3 then LX + LStep else LPlot.Right;
        if (LStep >= 3) and (LX < LPlot.Left) then
        begin
          LX := LX + Floor((LPlot.Left - LX) / LStep) * LStep;
        end;

        while LX <= LEnd do
        begin
          Result.AddLine(TPointF.Create(LX, LPlot.Top), TPointF.Create(LX, LPlot.Bottom), 1, Dash);
          LX := LX + Max(LStep, 1);
        end;
      end;

    dkThirds, dkQuarters:
      begin
        var LParts := if FKind = dkThirds then 3 else 4;
        for var I := 0 to LParts do
        begin
          var LPrice := Points[0].Price + (Points[1].Price - Points[0].Price) * I / LParts;
          var LY := AMap.Y(LPrice);
          Result.AddLine(TPointF.Create(LAt[0].X, LY), TPointF.Create(LAt[1].X, LY), 1,
            if (I = 0) or (I = LParts) then Dash else sdDash);
          Result.AddLabel(FormatFloat(AMask, LPrice), Max(LAt[0].X, LAt[1].X) + 4, LY);
        end;
      end;

    dkElliottWave:
      begin
        Result.AddPath(LAt, 1, Dash);
        for var I := 1 to High(LAt) do
        begin
          // 꼭대기에서는 위에, 바닥에서는 아래에
          Result.AddLabel(I.ToString, LAt[I].X, LAt[I].Y + (if LAt[I].Y < LAt[I - 1].Y then -10 else 10), taCenter);
        end;
      end;

    dkAnchoredVwap:
      AddVwap(Result, AMap, AMap.BarOf(Points[0]));

    dkText:
      Result.AddLabel(Text, LAt[0].X + 8, LAt[0].Y);

    dkPriceLabel:
      Result.AddLabel(FormatFloat(AMask, Points[0].Price), LAt[0].X + 8, LAt[0].Y, taLeftJustify, True);
  end;
end;

procedure TStockDrawing.Drag(const AMap: TStockMap; const AStart: TStockPoints; APoint: Integer;
  const AFrom, ATo: TPointF);
begin
  if Locked then
  begin
    Exit;
  end;

  // 자리로 옮긴다: 로그 축에서도 모양이 그대로다
  var LPoints := Copy(AStart);
  for var I := 0 to High(LPoints) do
  begin
    if (APoint < 0) or (I = APoint) then
    begin
      var LAt := AMap.PointOf(AStart[I]);
      LPoints[I] := AMap.PointAt(LAt.X + ATo.X - AFrom.X, LAt.Y + ATo.Y - AFrom.Y, FKind = dkFreehand);
    end;
  end;

  Points := LPoints;
end;

function TStockDrawing.ToJson: TJsonObject;
begin
  Result := TJsonObject.Create;
  Result.S['kind'] := FKind.Name;
  Result.S['color'] := '#' + TColorArgb.FromColor(Color).ToHex.TrimLeft(['#']);
  Result.F['width'] := LineWidth;
  if Dash <> sdSolid then
  begin
    Result.S['dash'] := DASH_NAMES[Dash];
  end;

  if Text <> '' then
  begin
    Result.S['text'] := Text;
  end;

  if not Visible then
  begin
    Result.B['visible'] := False;
  end;

  if Locked then
  begin
    Result.B['locked'] := True;
  end;

  for var LPoint in Points do
  begin
    var LItem := Result.A['points'].AddObject;
    LItem.L['time'] := LPoint.Time;
    if LPoint.Offset <> 0 then
    begin
      LItem.F['offset'] := LPoint.Offset;
    end;

    LItem.F['price'] := LPoint.Price;
  end;
end;

class function TStockDrawing.FromJson(AJson: TJsonObject): TStockDrawing;
begin
  var LKind: TStockDrawingKind;
  if not TStockDrawingKind.TryParse(AJson.S['kind'], LKind) or not AJson.Contains('points') or
    (AJson.A['points'].Count < Max(1, LKind.PointsNeeded)) then
  begin
    Exit(nil);
  end;

  Result := TStockDrawing.Create(LKind);
  try
    if AJson.Contains('color') then
    begin
      Result.Color := TColorArgb.FromHex(AJson.S['color']).ToColor;
    end;

    if AJson.Contains('width') then
    begin
      Result.LineWidth := EnsureRange(AJson.F['width'], 0.5, 20);
    end;

    for var LDash := Low(TStockDash) to High(TStockDash) do
    begin
      if SameText(AJson.S['dash'], DASH_NAMES[LDash]) then
      begin
        Result.Dash := LDash;
      end;
    end;

    Result.Text := AJson.S['text'];
    Result.Visible := not AJson.Contains('visible') or AJson.B['visible'];
    Result.Locked := AJson.B['locked'];
    for var I := 0 to AJson.A['points'].Count - 1 do
    begin
      var LItem := AJson.A['points'].O[I];
      var LPoint := Default(TStockPoint);
      LPoint.Time := LItem.L['time'];
      LPoint.Offset := LItem.F['offset'];
      LPoint.Price := LItem.F['price'];
      Result.Points := Result.Points + [LPoint];
    end;
  except
    Result.Free;
    raise;
  end;
end;
{$ENDREGION}

{$REGION 'TStockDrawings'}
function TStockDrawings.Add(AKind: TStockDrawingKind; const APoints: TStockPoints): TStockDrawing;
begin
  Result := TStockDrawing.Create(AKind);
  Result.Points := Copy(APoints);
  inherited Add(Result);
end;

function TStockDrawings.ToJson: TJsonArray;
begin
  Result := TJsonArray.Create;
  for var LDrawing in Self do
  begin
    Result.Add(LDrawing.ToJson);
  end;
end;

procedure TStockDrawings.AddLoaded(ADrawing: TStockDrawing);
begin
  inherited Add(ADrawing);
end;

procedure TStockDrawings.LoadJson(AJson: TJsonArray);
begin
  Clear;
  for var I := 0 to AJson.Count - 1 do
  begin
    var LDrawing := TStockDrawing.FromJson(AJson.O[I]);
    if LDrawing <> nil then
    begin
      inherited Add(LDrawing);
    end;
  end;
end;
{$ENDREGION}

initialization
  DrawingsResStrings[0].Res := @SStockTrendLine; DrawingsResStrings[0].Name := 'SStockTrendLine';
  DrawingsResStrings[1].Res := @SStockRay; DrawingsResStrings[1].Name := 'SStockRay';
  DrawingsResStrings[2].Res := @SStockExtendedLine; DrawingsResStrings[2].Name := 'SStockExtendedLine';
  DrawingsResStrings[3].Res := @SStockArrow; DrawingsResStrings[3].Name := 'SStockArrow';
  DrawingsResStrings[4].Res := @SStockHorizontalLine; DrawingsResStrings[4].Name := 'SStockHorizontalLine';
  DrawingsResStrings[5].Res := @SStockVerticalLine; DrawingsResStrings[5].Name := 'SStockVerticalLine';
  DrawingsResStrings[6].Res := @SStockCrossLine; DrawingsResStrings[6].Name := 'SStockCrossLine';
  DrawingsResStrings[7].Res := @SStockParallelChannel; DrawingsResStrings[7].Name := 'SStockParallelChannel';
  DrawingsResStrings[8].Res := @SStockRegressionChannel; DrawingsResStrings[8].Name := 'SStockRegressionChannel';
  DrawingsResStrings[9].Res := @SStockPitchfork; DrawingsResStrings[9].Name := 'SStockPitchfork';
  DrawingsResStrings[10].Res := @SStockRectangle; DrawingsResStrings[10].Name := 'SStockRectangle';
  DrawingsResStrings[11].Res := @SStockEllipse; DrawingsResStrings[11].Name := 'SStockEllipse';
  DrawingsResStrings[12].Res := @SStockFibRetracement; DrawingsResStrings[12].Name := 'SStockFibRetracement';
  DrawingsResStrings[13].Res := @SStockFibExtension; DrawingsResStrings[13].Name := 'SStockFibExtension';
  DrawingsResStrings[14].Res := @SStockFibFan; DrawingsResStrings[14].Name := 'SStockFibFan';
  DrawingsResStrings[15].Res := @SStockFibArc; DrawingsResStrings[15].Name := 'SStockFibArc';
  DrawingsResStrings[16].Res := @SStockFibTimeZone; DrawingsResStrings[16].Name := 'SStockFibTimeZone';
  DrawingsResStrings[17].Res := @SStockGannFan; DrawingsResStrings[17].Name := 'SStockGannFan';
  DrawingsResStrings[18].Res := @SStockSpeedFan; DrawingsResStrings[18].Name := 'SStockSpeedFan';
  DrawingsResStrings[19].Res := @SStockCycle; DrawingsResStrings[19].Name := 'SStockCycle';
  DrawingsResStrings[20].Res := @SStockThirds; DrawingsResStrings[20].Name := 'SStockThirds';
  DrawingsResStrings[21].Res := @SStockQuarters; DrawingsResStrings[21].Name := 'SStockQuarters';
  DrawingsResStrings[22].Res := @SStockElliottWave; DrawingsResStrings[22].Name := 'SStockElliottWave';
  DrawingsResStrings[23].Res := @SStockAnchoredVwap; DrawingsResStrings[23].Name := 'SStockAnchoredVwap';
  DrawingsResStrings[24].Res := @SStockFreehand; DrawingsResStrings[24].Name := 'SStockFreehand';
  DrawingsResStrings[25].Res := @SStockText; DrawingsResStrings[25].Name := 'SStockText';
  DrawingsResStrings[26].Res := @SStockCallout; DrawingsResStrings[26].Name := 'SStockCallout';
  DrawingsResStrings[27].Res := @SStockPriceLabel; DrawingsResStrings[27].Name := 'SStockPriceLabel';
  DrawingsResStrings[28].Res := @SStockMeasure; DrawingsResStrings[28].Name := 'SStockMeasure';
  DrawingsResStrings[29].Res := @SStockMeasuredFmt; DrawingsResStrings[29].Name := 'SStockMeasuredFmt';
  RegisterLangStrings('Stock.Drawings', DrawingsResStrings);

finalization
  UnregisterLangStrings(DrawingsResStrings);

end.
