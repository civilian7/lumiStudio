/// <summary>pie/donut trace: sectors proportional to values at the center of the plot area. Scales are not used.
/// Clockwise from 12 o'clock. Slice colors cycle through the colorway. A donut if Hole>0.
/// Values are the Y array, labels Categories (optional). Self-registers 'pie'.</summary>
unit Charting.Traces.Pie;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>pie/donut trace renderer implementation.</summary>
  TChartPieRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Draws sectors proportional to values at the plot center, and leaves the middle empty if Hole is greater
/// than 0.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Types,
  Charting.Types,
  Charting.Color,
  Charting.Traces.Common;
{$ENDREGION}

const
  // 자리들이 이 크기에 맞춰져 있다 — 다른 크기에서는 비례한다.
  DEFAULT_LABEL_SIZE = 9;

type
  // 바깥 라벨 배치 정보(겹침 회피용)
  TChartPieLbl = record
    Mid: Double;      // 슬라이스 중앙 각도(라디안)
    SliceR: Double;   // 슬라이스 외경(로즈 반영)
    Y: Double;        // 배치 Y(겹침 해소 후 조정됨)
    Txt: string;
  end;
  TChartPieLblArray = TArray<TChartPieLbl>;

// Y 오름차순 정렬(삽입 정렬 — 슬라이스 수 적음) 후 최소 간격 AGap 으로 수직 분산.
// 위/아래 경계(ATop/ABottom)를 넘으면 반대 방향으로 되밀어 균형.
procedure ResolvePieLabels(var A: TChartPieLblArray; const ATop, ABottom, AGap: Double);
begin
  var LN := Length(A);
  if LN = 0 then
  begin
    Exit;
  end;

  // 삽입 정렬(Y 기준)
  for var I := 1 to LN - 1 do
  begin
    var LTmp := A[I];
    var J := I - 1;
    while (J >= 0) and (A[J].Y > LTmp.Y) do
    begin
      A[J + 1] := A[J];
      Dec(J);
    end;

    A[J + 1] := LTmp;
  end;

  // 위→아래 밀기(최소 간격 확보)
  if A[0].Y < ATop then
  begin
    A[0].Y := ATop;
  end;

  for var I := 1 to LN - 1 do
  begin
    if A[I].Y < A[I - 1].Y + AGap then
    begin
      A[I].Y := A[I - 1].Y + AGap;
    end;
  end;

  // 아래 경계를 넘치면 아래→위 되밀기
  if A[LN - 1].Y > ABottom then
  begin
    A[LN - 1].Y := ABottom;
    for var I := LN - 2 downto 0 do
    begin
      if A[I].Y > A[I + 1].Y - AGap then
      begin
        A[I].Y := A[I + 1].Y - AGap;
      end;
    end;
  end;
end;

// 조각이 될 값인지 — 0·음수·NaN·무한은 빠진다(무한 하나가 합계를 무한으로 만들어 모든 각도가 NaN 이 된다).
function IsSliceValue(AValue: Double): Boolean; inline;
begin
  Result := IsFinite(AValue) and (AValue > 0);
end;

// 조각의 각도 폭(반환)과 바깥 반지름(ASliceR). 채우기·안쪽 라벨·바깥 라벨이 모두 이것을 써야 라벨이 조각에 붙는다.
// 로즈(나이팅게일)는 각도를 균등히 나누고 반지름을 값에 매핑하며, 가장 작은 조각도 반지름의 35% 는 남긴다.
function PieSlice(AValue, ATotal, AMaxValue: Double; APosCount: Integer; ARose: TChartRoseType;
  AFullSweep, ARadius: Double; out ASliceR: Double): Double;
const
  CRoseFloor = 0.35;
begin
  if ARose = crtNone then
  begin
    ASliceR := ARadius;
    Exit((AValue / ATotal) * AFullSweep);   // 시계방향(화면 y 아래 +)
  end;

  var LFrac := AValue / AMaxValue;
  if ARose = crtArea then
  begin
    LFrac := Sqrt(LFrac);
  end;

  ASliceR := ARadius * (CRoseFloor + (1 - CRoseFloor) * LFrac);
  Result := AFullSweep / APosCount;
end;

// 바깥 라벨의 글 — 이름과 비율.
function OutsideLabel(const ATrace: TChartTrace; AIndex: Integer; ATotal: Double): string;
begin
  Result := '';
  if AIndex < Length(ATrace.Headers) then
  begin
    Result := ATrace.Headers[AIndex] + '  ' + FormatFloat('0.#', ATrace.Y[AIndex] / ATotal * 100) + '%';
  end;
end;

// 기본보다 큰 글자가 밀어내는 만큼 줄인 외경. 기본 크기에서도 넘치던 것까지 줄이지는 않는다.
function RadiusForLabels(const ATrace: TChartTrace; const ACtx: TChartRenderContext; const ACanvas: TCanvasBase;
  ATotal, ACenterX, ARadius, AColumnGap: Double): Double;
const
  CKeepRatio = 0.3;
begin
  Result := ARadius;
  if ATrace.Pie.LabelFontSize <= DEFAULT_LABEL_SIZE then
  begin
    Exit;
  end;

  var LWidest: array[0..1] of Double := [0, 0];
  for var LPass := 0 to 1 do
  begin
    ACanvas.SetFont(ACtx.FontName, if LPass = 0 then DEFAULT_LABEL_SIZE else ATrace.Pie.LabelFontSize);
    for var I := 0 to High(ATrace.Y) do
    begin
      if IsSliceValue(ATrace.Y[I]) then
      begin
        LWidest[LPass] := Max(LWidest[LPass], ACanvas.MeasureText(OutsideLabel(ATrace, I, ATotal)).cx);
      end;
    end;
  end;

  var LRoom := Min(ACenterX - ACtx.PlotRect.Left, ACtx.PlotRect.Right - ACenterX);
  var LOver := ARadius + AColumnGap + LWidest[1] - LRoom;
  if LOver > 0 then
  begin
    Result := Max(ARadius * CKeepRatio, ARadius - Min(LOver, LWidest[1] - LWidest[0]));
  end;
end;

{$REGION 'TChartPieRenderer'}
procedure TChartPieRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Length(ATrace.Y);
  if LCount = 0 then
  begin
    Exit;
  end;

  var LTotal: Double := 0;
  var LMaxY: Double := 0;
  var LPosCount := 0;
  for var I := 0 to LCount - 1 do
  begin
    if IsSliceValue(ATrace.Y[I]) then
    begin
      LTotal := LTotal + ATrace.Y[I];
      LMaxY := Max(LMaxY, ATrace.Y[I]);
      Inc(LPosCount);
    end;
  end;

  if LTotal <= 0 then
  begin
    Exit;
  end;

  var LRose := ATrace.Pie.RoseType;

  var LPlot := ACtx.PlotRect;
  var LCx := LPlot.Left + ATrace.Pie.CenterX01 * LPlot.Width;
  var LCy := LPlot.Top + ATrace.Pie.CenterY01 * LPlot.Height;
  var LHasLabels := (Length(ATrace.Headers) > 0) and ATrace.Pie.ShowLabels and (ATrace.Pie.LabelFontSize > 0);
  var LScale: Double := ATrace.Pie.LabelFontSize / DEFAULT_LABEL_SIZE;

  var LHalfMin := Min(LPlot.Width, LPlot.Height) * 0.5;
  // 외경 — ≤1 이면 (min/2) 비율, >1 이면 px. 라벨 있으면 바깥 공간 확보 위해 약간 축소.
  var LRadius: Double;
  if ATrace.Pie.RadiusOuter <= 1 then
  begin
    var LFrac := ATrace.Pie.RadiusOuter;
    if LHasLabels and (LFrac > 0.6) then
    begin
      LFrac := 0.6;
    end;

    LRadius := LHalfMin * LFrac;
    if LHasLabels and not ATrace.Pie.LabelInside then
    begin
      LRadius := RadiusForLabels(ATrace, ACtx, ACanvas, LTotal, LCx, LRadius, 28);
    end;
  end
  else
  begin
    LRadius := ATrace.Pie.RadiusOuter;
  end;

  // 내경(hole) — ≤1 이면 (min/2) 비율, >1 이면 px.
  var LHole: Double;
  if ATrace.Pie.RadiusInner <= 1 then
  begin
    LHole := LHalfMin * ATrace.Pie.RadiusInner;
  end
  else
  begin
    LHole := ATrace.Pie.RadiusInner;
  end;

  // 레거시 Hole(외경 대비 0..1 비율) 하위호환 — RadiusInner 미지정 시에만 적용
  // (AddPie(...).Hole := 0.45 경로. ECharts radius 는 RadiusInner 로 들어온다).
  if (LHole <= 0) and (ATrace.Hole > 0) then
  begin
    LHole := LRadius * ATrace.Hole;
  end;

  var LAngle := -DegToRad(ATrace.Pie.StartAngleDeg);   // ECharts startAngle(기본 90=12시), 시계방향
  var LFullSweep := DegToRad(ATrace.Pie.SweepDeg);      // 총 스윕(기본 2π). half-donut 등은 부분·음수
  for var I := 0 to LCount - 1 do
  begin
    if not IsSliceValue(ATrace.Y[I]) then
    begin
      Continue;
    end;

    var LSliceR: Double;
    var LSweep := PieSlice(ATrace.Y[I], LTotal, LMaxY, LPosCount, LRose, LFullSweep, LRadius, LSliceR);

    var LColor := ColorwayAt(I);

    // padAngle — 슬라이스를 양쪽에서 좁혀 간격(간격이 슬라이스보다 크면 무시).
    var LSignS: Double := 1;
    if LSweep < 0 then
    begin
      LSignS := -1;
    end;

    var LPad := DegToRad(ATrace.Pie.PadAngleDeg);
    var LDrawA0 := LAngle + LSignS * LPad * 0.5;
    var LDrawSweep := LSweep - LSignS * LPad;
    if Abs(LDrawSweep) < Abs(LSweep) * 0.15 then
    begin
      LDrawA0 := LAngle;
      LDrawSweep := LSweep;
    end;

    ACanvas.BeginPath;
    if LHole > 0 then
    begin
      // 도넛: 바깥 호 → 안쪽 호 역방향 (PathArc = 진짜 곡선, 폴리라인 근사 아님)
      ACanvas.PathArc(LCx, LCy, LSliceR, LDrawA0, LDrawSweep);
      ACanvas.PathArc(LCx, LCy, LHole, LDrawA0 + LDrawSweep, -LDrawSweep);
    end
    else
    begin
      ACanvas.MoveTo(LCx, LCy);
      ACanvas.PathArc(LCx, LCy, LSliceR, LDrawA0, LDrawSweep);
    end;

    ACanvas.ClosePath;
    ACanvas.FillPath(LColor);
    // 슬라이스 테두리(흰 경계 등) — borderWidth>0 이면 스트로크(슬라이스 간 간격 효과).
    if ATrace.Pie.BorderWidth > 0 then
    begin
      ACanvas.StrokePath(ATrace.Pie.BorderColor, ATrace.Pie.BorderWidth);
    end;

    LAngle := LAngle + LSweep;
  end;

  // 인입선(leader line) + 항목 이름 라벨
  if LHasLabels then
  begin
    ACanvas.SetFont(ACtx.FontName, ATrace.Pie.LabelFontSize);

    // 안쪽 라벨 — 슬라이스 중간 반경에 이름 중앙 표시(겹침 회피 불필요).
    if ATrace.Pie.LabelInside then
    begin
      var LA := -DegToRad(ATrace.Pie.StartAngleDeg);
      for var I := 0 to LCount - 1 do
      begin
        if not IsSliceValue(ATrace.Y[I]) then
        begin
          Continue;
        end;

        var LSliceR: Double;
        var LSweep := PieSlice(ATrace.Y[I], LTotal, LMaxY, LPosCount, LRose, LFullSweep, LRadius, LSliceR);

        var LMid := LA + LSweep * 0.5;
        var LInR := (LHole + LSliceR) * 0.5;
        if LHole <= 0 then
        begin
          LInR := LSliceR * 0.6;
        end;

        var LIx := LCx + Cos(LMid) * LInR;
        var LIy := LCy + Sin(LMid) * LInR;
        var LIname := '';
        if I < Length(ATrace.Headers) then
        begin
          LIname := ATrace.Headers[I];
        end;

        ACanvas.DrawText(LIname, LIx, LIy - 7 * LScale, Argb($FFFFFFFF), ctaCenter);
        LA := LA + LSweep;
      end;
    end
    else
    begin
      // 바깥 라벨 — 좌/우로 나눠 수집 후 수직 겹침 회피(ECharts 식 분산 + 꺾인 리더선).
      var LRightArr: TChartPieLblArray;
      var LLeftArr: TChartPieLblArray;
      var LA := -DegToRad(ATrace.Pie.StartAngleDeg);
      for var I := 0 to LCount - 1 do
      begin
        if not IsSliceValue(ATrace.Y[I]) then
        begin
          Continue;
        end;

        var LSliceR: Double;
        var LSweep := PieSlice(ATrace.Y[I], LTotal, LMaxY, LPosCount, LRose, LFullSweep, LRadius, LSliceR);

        var LMid := LA + LSweep * 0.5;
        LA := LA + LSweep;

        var LRec: TChartPieLbl;
        LRec.Mid := LMid;
        LRec.SliceR := LSliceR;
        LRec.Y := LCy + Sin(LMid) * (LSliceR + 10);
        LRec.Txt := OutsideLabel(ATrace, I, LTotal);

        if Cos(LMid) >= 0 then
        begin
          LRightArr := LRightArr + [LRec];
        end
        else
        begin
          LLeftArr := LLeftArr + [LRec];
        end;
      end;

      // 수직 겹침 해소(기본 글자에서 최소 간격 13px, plot 세로 범위 안).
      ResolvePieLabels(LRightArr, LPlot.Top + 4 * LScale, LPlot.Bottom - 4 * LScale, 13 * LScale);
      ResolvePieLabels(LLeftArr, LPlot.Top + 4 * LScale, LPlot.Bottom - 4 * LScale, 13 * LScale);

      // 라벨 컬럼 X(고정) — 좌/우 각각 반지름 바깥.
      var LColRX := LCx + LRadius + 24;
      var LColLX := LCx - LRadius - 24;

      // 오른쪽: 슬라이스 가장자리 → 꺾임점 → 컬럼 → 텍스트
      for var K := 0 to Length(LRightArr) - 1 do
      begin
        var LRec := LRightArr[K];
        var LEx := LCx + Cos(LRec.Mid) * LRec.SliceR;
        var LEy := LCy + Sin(LRec.Mid) * LRec.SliceR;
        var LBx := LCx + Cos(LRec.Mid) * (LRec.SliceR + 12);
        ACanvas.DrawLine(LEx, LEy, LBx, LRec.Y, ACtx.LabelColor, 1.0);
        ACanvas.DrawLine(LBx, LRec.Y, LColRX, LRec.Y, ACtx.LabelColor, 1.0);
        ACanvas.DrawText(LRec.Txt, LColRX + 4, LRec.Y - 7 * LScale, ACtx.LabelColor, ctaLeft);
      end;

      // 왼쪽
      for var K := 0 to Length(LLeftArr) - 1 do
      begin
        var LRec := LLeftArr[K];
        var LEx := LCx + Cos(LRec.Mid) * LRec.SliceR;
        var LEy := LCy + Sin(LRec.Mid) * LRec.SliceR;
        var LBx := LCx + Cos(LRec.Mid) * (LRec.SliceR + 12);
        ACanvas.DrawLine(LEx, LEy, LBx, LRec.Y, ACtx.LabelColor, 1.0);
        ACanvas.DrawLine(LBx, LRec.Y, LColLX, LRec.Y, ACtx.LabelColor, 1.0);
        ACanvas.DrawText(LRec.Txt, LColLX - 4, LRec.Y - 7 * LScale, ACtx.LabelColor, ctaRight);
      end;
    end;
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('pie', TChartPieRenderer.Create,
    [cptNonCartesian, cptItemLegend]);

end.
