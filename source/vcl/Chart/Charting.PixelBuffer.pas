/// <summary>대용량 포인트/라인 CPU 래스터라이저 — 강도(intensity) 누적 버퍼.
/// GL 계열(scatterGL/linesGL/graphGL)이 수십만 점을 픽셀 버퍼에 splat 후
/// premultiplied RGBA 로 변환해 TCanvasBase.DrawPixels 로 1회 blit 하는 데 쓴다.</summary>
unit Charting.PixelBuffer;

interface

{$REGION 'uses'}
uses
  Vcl.Canvas,
  Charting.Types;
{$ENDREGION}

type
  /// <summary>W×H 강도 버퍼. AddPoint/AddLine 으로 누적 후 ToRgba 로 색 변환.</summary>
  TChartPixelBuffer = class
  strict private
    FW: Integer;
    FH: Integer;
    FInten: TArray<Single>;
  public
    constructor Create(AWidth, AHeight: Integer);

    /// <summary>(AX,AY) 픽셀 좌표에 2×2 이중선형 splat(가중치 AWeight).</summary>
    procedure AddPoint(AX, AY: Single; AWeight: Single = 1);
    /// <summary>(AX1,AY1)-(AX2,AY2) 직선을 강도 누적(간이 DDA).</summary>
    procedure AddLine(AX1, AY1, AX2, AY2: Single; AWeight: Single = 1);
    /// <summary>강도 → premultiplied ABGR(=TChartColor) 배열. AGain: 강도 1당 알파.</summary>
    function ToRgba(ABaseColor: TChartColor; AGain: Single): TArray<TChartColor>;

    /// <summary>가로 픽셀 수(생성자 인자 AWidth).</summary>
    property Width: Integer read FW;
    /// <summary>세로 픽셀 수(생성자 인자 AHeight).</summary>
    property Height: Integer read FH;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Traces.Common;
{$ENDREGION}

{$REGION 'TChartPixelBuffer'}
constructor TChartPixelBuffer.Create(AWidth, AHeight: Integer);
begin
  inherited Create;
  FW := Max(1, AWidth);
  FH := Max(1, AHeight);
  SetLength(FInten, FW * FH);
end;

procedure TChartPixelBuffer.AddPoint(AX, AY: Single; AWeight: Single);
begin
  { 주의: 축 변환이 NaN(로그 축의 0 이하 값)이나 아주 먼 좌표를 낼 수 있다 — Floor 가 예외를 내거나
    정수 범위를 넘기 전에 버퍼 밖의 점은 버린다. }
  if not (CPIsFinite(AX) and CPIsFinite(AY)) or (AX < -2) or (AY < -2) or (AX > FW + 1) or (AY > FH + 1) then
  begin
    Exit;
  end;

  var LX0 := Floor(AX);
  var LY0 := Floor(AY);
  var LFx := AX - LX0;
  var LFy := AY - LY0;

  // 4 이웃에 이중선형 분배
  for var LDy := 0 to 1 do
  begin
    for var LDx := 0 to 1 do
    begin
      var LPxX := LX0 + LDx;
      var LPxY := LY0 + LDy;
      if (LPxX < 0) or (LPxY < 0) or (LPxX >= FW) or (LPxY >= FH) then
      begin
        Continue;
      end;

      var LWx := LFx;
      if LDx = 0 then
      begin
        LWx := 1 - LFx;
      end;

      var LWy := LFy;
      if LDy = 0 then
      begin
        LWy := 1 - LFy;
      end;

      FInten[LPxY * FW + LPxX] := FInten[LPxY * FW + LPxX] + AWeight * LWx * LWy;
    end;
  end;
end;

{ 선분(시작점 + t·방향, t∈[0,1])이 사각형 [AMinX,AMaxX]×[AMinY,AMaxY] 안에 드는 t 구간(Liang–Barsky).
  겹치지 않으면 False. }
function ClipSegment(AX1, AY1, ADx, ADy, AMinX, AMinY, AMaxX, AMaxY: Double;
  out AT0, AT1: Double): Boolean;

  function Edge(AP, AQ: Double): Boolean;
  begin
    Result := True;
    if AP = 0 then
    begin
      Result := AQ >= 0;
      Exit;
    end;

    var LR := AQ / AP;
    if AP < 0 then
    begin
      if LR > AT1 then
      begin
        Exit(False);
      end;

      if LR > AT0 then
      begin
        AT0 := LR;
      end;
    end
    else
    begin
      if LR < AT0 then
      begin
        Exit(False);
      end;

      if LR < AT1 then
      begin
        AT1 := LR;
      end;
    end;
  end;

begin
  AT0 := 0;
  AT1 := 1;
  Result := Edge(-ADx, AX1 - AMinX) and Edge(ADx, AMaxX - AX1)
    and Edge(-ADy, AY1 - AMinY) and Edge(ADy, AMaxY - AY1);
end;

procedure TChartPixelBuffer.AddLine(AX1, AY1, AX2, AY2: Single; AWeight: Single);
begin
  if not (CPIsFinite(AX1) and CPIsFinite(AY1) and CPIsFinite(AX2) and CPIsFinite(AY2)) then
  begin
    Exit;
  end;

  var LDx: Double := AX2 - AX1;
  var LDy: Double := AY2 - AY1;

  { 주의: 화면 밖으로 길게 뻗은 선분(확대한 linesGL)을 픽셀마다 밟으면 수십억 번을 돈다 — 버퍼(여유 한 칸)와
    겹치는 구간만 밟는다. 같은 표본점을 밟도록 걸음 번호로 자른다. }
  var LT0, LT1: Double;
  if not ClipSegment(AX1, AY1, LDx, LDy, -2, -2, FW + 1, FH + 1, LT0, LT1) then
  begin
    Exit;
  end;

  var LSteps: Int64 := Round(Max(Abs(LDx), Abs(LDy)));
  if LSteps <= 0 then
  begin
    AddPoint(AX1, AY1, AWeight);
    Exit;
  end;

  var LIncX := LDx / LSteps;
  var LIncY := LDy / LSteps;

  if (LT0 <= 0) and (LT1 >= 1) then
  begin
    var LX := AX1;
    var LY := AY1;
    for var I := 0 to LSteps do
    begin
      AddPoint(LX, LY, AWeight);
      LX := LX + LIncX;
      LY := LY + LIncY;
    end;

    Exit;
  end;

  { t 는 0 이상이라 Trunc 가 내림이다(Floor/Ceil 은 Integer 라 긴 선분에서 넘친다). }
  var LFirst: Int64 := Max(Int64(0), Trunc(LT0 * LSteps) - 1);
  var LLast: Int64 := Min(LSteps, Trunc(LT1 * LSteps) + 2);
  for var I := LFirst to LLast do
  begin
    AddPoint(AX1 + I * LIncX, AY1 + I * LIncY, AWeight);
  end;
end;

function TChartPixelBuffer.ToRgba(ABaseColor: TChartColor; AGain: Single): TArray<TChartColor>;
begin
  var LR := ABaseColor.R;
  var LG := ABaseColor.G;
  var LB := ABaseColor.B;

  SetLength(Result, FW * FH);
  for var I := 0 to High(FInten) do
  begin
    if FInten[I] <= 0 then
    begin
      { 주의: TChartColor 는 이제 <b>레코드</b>(TColorArgb)다 — 0 을 대입할 수 없다.
        '색 없음'은 이름 있는 상수로 적는다. }
      Result[I] := argbNone;

      Continue;
    end;

    // 주의: 강도×이득이 Int64 범위를 넘거나 NaN 이면 Round 가 Int64 최솟값을 내 알파가 0(투명)으로 뒤집힌다 —
    //   반올림 전에 255 로 자른다.
    var LScaled: Double := FInten[I] * AGain;
    var LA := 255;
    if LScaled < 255 then
    begin
      LA := Round(LScaled);
    end;

    if LA <= 0 then
    begin
      Result[I] := argbNone;
      Continue;
    end;

    // premultiplied
    var LPr := Cardinal(LR) * Cardinal(LA) div 255;
    var LPg := Cardinal(LG) * Cardinal(LA) div 255;
    var LPb := Cardinal(LB) * Cardinal(LA) div 255;
    Result[I] := SCArgb((Cardinal(LA) shl 24) or (LPr shl 16) or (LPg shl 8) or LPb);
  end;
end;
{$ENDREGION}

end.
