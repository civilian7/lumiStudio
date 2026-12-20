/// <summary>ECharts option 어댑터 — 오케스트레이터(ParseOption). 시리즈 타입별 처리는 대부분 레지스트리
/// (Cartesian·Hierarchy·Polar·Stat·Graph·Map 유닛)에 있다.
/// 주의: 극좌표 line/scatter·극좌표 bar, geo 좌표 산점·이펙트산점과 lines 오버레이는 좌표계 가드가
/// FindSeries 디스패치보다 먼저 와야 해서 여기 인라인으로 둔다 — 레지스트리로 옮기면 같은 LTy 를 먼저
/// 가져가는 Cartesian 핸들러에 걸려 동작이 바뀐다. splom 은 시리즈 배열이 아닌 루트 키라 역시 여기 있다.
/// geo/map/lines 가 공유하는 베이스 지도 트레이스는 TChartEChartsContext.GeoMapTrace 로 넘긴다.</summary>
unit Vcl.Chart.Adapter.ECharts;

interface

{$REGION 'uses'}
uses
  System.Json,
  Vcl.Chart.Core.Figure;
{$ENDREGION}

/// <summary>ECharts option(JSON) 을 파싱해 AFigure 에 반영한다.</summary>
procedure ParseOption(AFigure: TChartFigure; ARoot: TJsonObject);

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.StrUtils,
  System.Types,
  System.DateUtils,
  System.Math,
  System.Generics.Collections,
  System.Generics.Defaults,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Trace,
  Vcl.Canvas,
  Vcl.Chart.Core.Color,
  Vcl.Chart.Core.GeoJson,
  Vcl.Chart.Core.Json.Utils,
  Vcl.Chart.Adapter.ECharts.Data,
  Vcl.Chart.Adapter.ECharts.Context,
  Vcl.Chart.Adapter.ECharts.Registry,
  Vcl.Chart.Adapter.ECharts.Comp.Mark,
  Vcl.Chart.Adapter.ECharts.Comp.Decoration,
  Vcl.Chart.Adapter.ECharts.Comp.Layout,
  Vcl.Chart.Adapter.ECharts.Series.Cartesian,
  Vcl.Chart.Adapter.ECharts.Series.Hierarchy,
  Vcl.Chart.Adapter.ECharts.Series.Polar,
  Vcl.Chart.Adapter.ECharts.Series.Stat,
  Vcl.Chart.Adapter.ECharts.Series.Graph,
  Vcl.Chart.Adapter.ECharts.Series.Map,
  Vcl.Chart.Core.Json;
{$ENDREGION}

const
  // matrix 스파크라인 셀 하나의 점 수 상한.
  MATRIX_MAX_POINTS = 10000;

// dataset 공유 combo(ECharts "Share Dataset") — 하나의 dataset 을 파이(상단)+라인(하단) 서브플롯으로 분리.
// 라인은 seriesLayoutBy:'row'(각 행=시리즈, x=Header[1..]), 파이는 encode.value 열.
procedure BuildSharedDatasetCombo(AFigure: TChartFigure; ARoot: TJsonObject; ASeries: TJsonArray);
begin
  var LDs := ReadEChartsDataset(ARoot);
  if (Length(LDs.Header) < 2) or (Length(LDs.Rows) = 0) then
  begin
    Exit;
  end;

  AFigure.Layout.ShowLegend := True;

  // 라인 서브플롯(하단) — seriesLayoutBy:'row': line 시리즈 순서대로 dataset 행에 매핑.
  var LLineFig := TChartFigure.Create;
  LLineFig.PanelRect01 := TRectF.Create(0.0, 0.52, 1.0, 1.0);
  LLineFig.Layout.XAxis.AxisType := cpatCategory;
  var LYears := Copy(LDs.Header, 1, Length(LDs.Header) - 1);

  LLineFig.Layout.XAxis.Categories := LYears;

  var LNames := DatasetColStr(LDs.Rows, 0);
  var LRowIdx := 0;
  for var LSV in ASeries do
  begin
    if not (JIsObj(LSV)) then
    begin
      Continue;
    end;

    var LStype := LowerCase(JStrOrDef(LSV.ObjectValue, 'type', ''));
    if ((LStype = 'line') or (LStype = 'bar')) and (LRowIdx <= High(LDs.Rows)) then
    begin
      var LY := DatasetRowNum(LDs.Rows, LRowIdx, 1);
      var LX: TArray<Double>;
      SetLength(LX, Length(LY));
      for var LK := 0 to High(LY) do
      begin
        LX[LK] := LK;
      end;

      var LTr := LLineFig.AddScatter(LX, LY, LNames[LRowIdx]);
      LTr.Mode := cptmLinesMarkers;
      LTr.Line.Color := CPColorwayAt(LRowIdx);
      LTr.Marker.Color := CPColorwayAt(LRowIdx);
      LTr.Smooth := JBoolOrDef(LSV.ObjectValue, 'smooth', False);
      Inc(LRowIdx);
    end;
  end;

  AFigure.SubPlots.Add(LLineFig);

  // 파이 서브플롯(상단) — encode.value 열 → 값, encode.itemName(기본 0열) → 이름.
  var LPieFig := TChartFigure.Create;
  LPieFig.PanelRect01 := TRectF.Create(0.0, 0.0, 1.0, 0.5);
  LPieFig.Layout.ShowAxes := False;
  var LValCol := 1;
  var LNameCol := 0;
  for var LSV in ASeries do
  begin
    if (JIsObj(LSV)) and (LowerCase(JStrOrDef(LSV.ObjectValue, 'type', '')) = 'pie') then
    begin
      if JIsObj(LSV.ObjectValue.Values['encode']) then
      begin
        var LEnc := (LSV.ObjectValue.Values['encode']).ObjectValue;
        LValCol := DatasetDimIndex(LDs.Header, LEnc.Values['value'], 1);
        LNameCol := DatasetDimIndex(LDs.Header, LEnc.Values['itemName'], 0);
      end;

      Break;
    end;
  end;

  LPieFig.AddPie(DatasetColNum(LDs.Rows, LValCol), DatasetColStr(LDs.Rows, LNameCol));
  AFigure.SubPlots.Add(LPieFig);
end;

// 점(px,py)이 삼각형(a,b,c) 내부인가 — barycentric 부호.
function CPPointInTri(APx, APy, AAx, AAy, ABx, ABy, ACx, ACy: Double): Boolean;
begin
  var LD := (ABy - ACy) * (AAx - ACx) + (ACx - ABx) * (AAy - ACy);
  if Abs(LD) < 1e-12 then
  begin
    Exit(False);
  end;

  var LA := ((ABy - ACy) * (APx - ACx) + (ACx - ABx) * (APy - ACy)) / LD;
  var LB := ((ACy - AAy) * (APx - ACx) + (AAx - ACx) * (APy - ACy)) / LD;
  var LC := 1 - LA - LB;
  Result := (LA >= 0) and (LB >= 0) and (LC >= 0);
end;

// 링(단순 폴리곤, xy)을 ear clipping 으로 삼각분할 → 삼각형 정점 인덱스(0-based, 링 내) 트리플.
function CPTriangulateRing(const ARing: TArray<TPointF>; ACount: Integer): TArray<Integer>;
begin
  Result := nil;
  if ACount < 3 then
  begin
    Exit;
  end;

  // CCW 보장 — 시계방향이면 인덱스 역순.
  var LArea := 0.0;
  for var I := 0 to ACount - 1 do
  begin
    var J := (I + 1) mod ACount;
    LArea := LArea + (ARing[I].X * ARing[J].Y - ARing[J].X * ARing[I].Y);
  end;

  // 삼각형은 꼭 ACount-2 개 이하다 — 미리 잡아 두고 끝에서 자른다(루프 안 배열 연결은 n^2 복사).
  SetLength(Result, (ACount - 2) * 3);
  var LNr := 0;
  var LIdx := TList<Integer>.Create;
  try
    for var I := 0 to ACount - 1 do
    begin
      if LArea >= 0 then
      begin
        LIdx.Add(I);
      end
      else
      begin
        LIdx.Add(ACount - 1 - I);
      end;
    end;

    // 주의: Int64 로 곱한다 — 점이 46341 개를 넘으면 Integer 곱이 넘쳐 음수가 되고 루프가 한 번도 돌지 않는다.
    var LGuard: Int64 := 0;
    while (LIdx.Count > 3) and (LGuard < Int64(ACount) * ACount) do
    begin
      Inc(LGuard);
      var LEar := False;
      for var K := 0 to LIdx.Count - 1 do
      begin
        var Ia := LIdx[(K + LIdx.Count - 1) mod LIdx.Count];
        var Ib := LIdx[K];
        var Ic := LIdx[(K + 1) mod LIdx.Count];
        var LCross := (ARing[Ib].X - ARing[Ia].X) * (ARing[Ic].Y - ARing[Ia].Y)
          - (ARing[Ib].Y - ARing[Ia].Y) * (ARing[Ic].X - ARing[Ia].X);
        if LCross <= 0 then
        begin
          Continue;   // reflex/일직선
        end;

        var LInside := False;
        for var M := 0 to LIdx.Count - 1 do
        begin
          var Im := LIdx[M];
          if (Im = Ia) or (Im = Ib) or (Im = Ic) then
          begin
            Continue;
          end;

          if CPPointInTri(ARing[Im].X, ARing[Im].Y, ARing[Ia].X, ARing[Ia].Y,
            ARing[Ib].X, ARing[Ib].Y, ARing[Ic].X, ARing[Ic].Y) then
          begin
            LInside := True;
            Break;
          end;
        end;

        if LInside then
        begin
          Continue;
        end;

        Result[LNr] := Ia;
        Result[LNr + 1] := Ib;
        Result[LNr + 2] := Ic;
        Inc(LNr, 3);
        LIdx.Delete(K);
        LEar := True;
        Break;
      end;

      if not LEar then
      begin
        Break;   // 퇴화 — 중단
      end;
    end;

    if (LIdx.Count = 3) and (LNr + 3 <= Length(Result)) then
    begin
      Result[LNr] := LIdx[0];
      Result[LNr + 1] := LIdx[1];
      Result[LNr + 2] := LIdx[2];
      Inc(LNr, 3);
    end;
  finally
    LIdx.Free;
  end;

  SetLength(Result, LNr);
end;

// 투영된 링(xy)을 z=0..h 프리즘으로 압출 — mesh 정점/면 배열에 누적(윗면 삼각분할 + 측벽).
procedure CPExtrudeRing(const ARing: TArray<TPointF>; AHeight: Double;
  var AVX, AVY, AVZ, AFI, AFJ, AFK: TArray<Double>);
begin
  var LN := Length(ARing);
  // 닫힌 링 마지막 중복점 제거.
  if (LN > 1) and SameValue(ARing[0].X, ARing[LN - 1].X) and SameValue(ARing[0].Y, ARing[LN - 1].Y) then
  begin
    Dec(LN);
  end;

  if LN < 3 then
  begin
    Exit;
  end;

  // 링 하나에 한 번만 늘린다 — 점마다 배열을 연결하면 링 길이의 제곱만큼 복사한다.
  var LBase := Length(AVX);
  SetLength(AVX, LBase + 2 * LN);
  SetLength(AVY, LBase + 2 * LN);
  SetLength(AVZ, LBase + 2 * LN);
  // top(z=h) + bottom(z=0) 정점.
  for var I := 0 to LN - 1 do
  begin
    AVX[LBase + I] := ARing[I].X;
    AVY[LBase + I] := ARing[I].Y;
    AVZ[LBase + I] := AHeight;
    AVX[LBase + LN + I] := ARing[I].X;
    AVY[LBase + LN + I] := ARing[I].Y;
    AVZ[LBase + LN + I] := 0;
  end;

  // 윗면 삼각분할 + 측벽(엣지마다 2 삼각형).
  var LTris := CPTriangulateRing(ARing, LN);
  var LTriN := Length(LTris) div 3;
  var LF := Length(AFI);
  SetLength(AFI, LF + LTriN + 2 * LN);
  SetLength(AFJ, LF + LTriN + 2 * LN);
  SetLength(AFK, LF + LTriN + 2 * LN);
  for var T := 0 to LTriN - 1 do
  begin
    AFI[LF] := LBase + LTris[T * 3];
    AFJ[LF] := LBase + LTris[T * 3 + 1];
    AFK[LF] := LBase + LTris[T * 3 + 2];
    Inc(LF);
  end;

  for var I := 0 to LN - 1 do
  begin
    var J := (I + 1) mod LN;
    var LTi := LBase + I;
    var LTj := LBase + J;
    var LBi := LBase + LN + I;
    var LBj := LBase + LN + J;
    AFI[LF] := LTi;
    AFJ[LF] := LBi;
    AFK[LF] := LBj;
    AFI[LF + 1] := LTi;
    AFJ[LF + 1] := LBj;
    AFK[LF + 1] := LTj;
    Inc(LF, 2);
  end;
end;

// map3D — GeoJSON 지역을 값→높이/색 3D 프리즘으로 압출. 피처별 mesh3d 트레이스.
procedure BuildMap3D(AFigure: TChartFigure; const AGeoJson: string; AData: TJsonArray);
begin
  var LShapes := TChartGeoShapes.Create(AGeoJson);
  try
    if LShapes.Count = 0 then
    begin
      Exit;
    end;

    var LValMap := TDictionary<string, Double>.Create;
    try
      var LVMin := Infinity;
      var LVMax := NegInfinity;
      if AData <> nil then
      begin
        for var R := 0 to AData.Count - 1 do
        begin
          if JIsObj(AData.Values[R]) then
          begin
            var LNm := JStrOrDef(AData.Values[R].ObjectValue, 'name', '');
            var LVl := JNumOrDef(AData.Values[R].ObjectValue, 'value', NaN);
            if (LNm <> '') and (not IsNan(LVl)) then
            begin
              LValMap.AddOrSetValue(LNm, LVl);
              LVMin := Min(LVMin, LVl);
              LVMax := Max(LVMax, LVl);
            end;
          end;
        end;
      end;

      var LHasV := LVMax > LVMin;
      if not LHasV then
      begin
        LVMin := 0;
        LVMax := 1;
      end;

      // 등거리 투영(lon×cos(중위도)) + 높이 스케일(범위의 35%).
      var LMidLat := (LShapes.MinLat + LShapes.MaxLat) * 0.5;
      var LCos := Cos(DegToRad(LMidLat));
      if LCos < 0.2 then
      begin
        LCos := 0.2;
      end;

      var LSpanX := (LShapes.MaxLon - LShapes.MinLon) * LCos;
      var LSpanY := LShapes.MaxLat - LShapes.MinLat;
      var LHScale := 0.35 * Max(LSpanX, LSpanY);
      if LHScale <= 0 then
      begin
        LHScale := 1;
      end;

      for var Fi := 0 to LShapes.Count - 1 do
      begin
        var LFeat := LShapes.Features[Fi];
        var LVal: Double;
        var LHasThis := LValMap.TryGetValue(LFeat.Name, LVal);
        var LtNorm := 0.0;
        if LHasThis then
        begin
          LtNorm := (LVal - LVMin) / ((LVMax - LVMin) + 1e-12);
        end;

        var LColor := SCArgb($FFCCCCCC);
        var LH := 0.03 * LHScale;   // 값 없으면 얇은 바닥
        if LHasThis then
        begin
          LColor := CPColorscale('Viridis', LtNorm);
          LH := (0.05 + 0.95 * LtNorm) * LHScale;
        end;

        var LVX: TArray<Double>;
        var LVY: TArray<Double>;
        var LVZ: TArray<Double>;
        var LFcI: TArray<Double>;
        var LFcJ: TArray<Double>;
        var LFcK: TArray<Double>;
        for var Ri := 0 to High(LFeat.Rings) do
        begin
          var LRaw := LFeat.Rings[Ri];
          var LProj: TArray<TPointF>;
          SetLength(LProj, Length(LRaw));
          for var Pi := 0 to High(LRaw) do
          begin
            LProj[Pi] := PointF(LRaw[Pi].X * LCos, LRaw[Pi].Y);
          end;

          CPExtrudeRing(LProj, LH, LVX, LVY, LVZ, LFcI, LFcJ, LFcK);
        end;

        if Length(LVX) > 0 then
        begin
          AFigure.AddMesh3D(LVX, LVY, LVZ, LFcI, LFcJ, LFcK, LFeat.Name).Fill.Color := LColor;
        end;
      end;
    finally
      LValMap.Free;
    end;
  finally
    LShapes.Free;
  end;
end;

// geo3D 공통 — GeoJSON 지역을 평평한 회색으로 압출한 베이스 맵 + 등거리 투영 파라미터.
// x=lon*ACos, y=lat 투영을 bar3D/scatter3D/lines3D 오버레이가 공유한다.
// ACentroid(호출자 생성·해제)에 이름→투영중심을 채우고, ACos/AMaxSpan/AHScale 을 반환한다.
procedure BuildGeo3DBase(AFigure: TChartFigure; AShapes: TChartGeoShapes;
  ACentroid: TDictionary<string, TPointF>; out ACos, AMaxSpan, AHScale: Double);
begin
  var LMidLat := (AShapes.MinLat + AShapes.MaxLat) * 0.5;
  ACos := Cos(DegToRad(LMidLat));
  if ACos < 0.2 then
  begin
    ACos := 0.2;
  end;

  var LSpanX := (AShapes.MaxLon - AShapes.MinLon) * ACos;
  var LSpanY := AShapes.MaxLat - AShapes.MinLat;
  AMaxSpan := Max(LSpanX, LSpanY);
  if AMaxSpan <= 0 then
  begin
    AMaxSpan := 1;
  end;

  AHScale := 0.4 * AMaxSpan;

  for var Fi := 0 to AShapes.Count - 1 do
  begin
    var LFeat := AShapes.Features[Fi];
    var LBestRing: TArray<TPointF> := nil;
    var LBestLen := -1;
    for var Ri := 0 to High(LFeat.Rings) do
    begin
      if Length(LFeat.Rings[Ri]) > LBestLen then
      begin
        LBestLen := Length(LFeat.Rings[Ri]);
        LBestRing := LFeat.Rings[Ri];
      end;
    end;

    // 중심(가장 큰 링 평균)
    if (LBestLen > 0) and Assigned(ACentroid) then
    begin
      var Lcx := 0.0;
      var Lcy := 0.0;
      for var Pi := 0 to High(LBestRing) do
      begin
        Lcx := Lcx + LBestRing[Pi].X;
        Lcy := Lcy + LBestRing[Pi].Y;
      end;

      ACentroid.AddOrSetValue(LFeat.Name,
        PointF(Lcx / Length(LBestRing) * ACos, Lcy / Length(LBestRing)));
    end;

    // 베이스 맵(각 링을 아주 낮게 압출, 회색)
    var LBVX: TArray<Double>;
    var LBVY: TArray<Double>;
    var LBVZ: TArray<Double>;
    var LBFI: TArray<Double>;
    var LBFJ: TArray<Double>;
    var LBFK: TArray<Double>;
    for var Ri := 0 to High(LFeat.Rings) do
    begin
      var LRaw := LFeat.Rings[Ri];
      var LProj: TArray<TPointF>;
      SetLength(LProj, Length(LRaw));
      for var Pi := 0 to High(LRaw) do
      begin
        LProj[Pi] := PointF(LRaw[Pi].X * ACos, LRaw[Pi].Y);
      end;

      CPExtrudeRing(LProj, 0.015 * AMaxSpan, LBVX, LBVY, LBVZ, LBFI, LBFJ, LBFK);
    end;

    if Length(LBVX) > 0 then
    begin
      AFigure.AddMesh3D(LBVX, LBVY, LBVZ, LBFI, LBFJ, LBFK, LFeat.Name).Fill.Color := SCArgb($FFD8DCE0);
    end;
  end;
end;

// geo3D bar3D — GeoJSON 베이스 맵(평평한 회색) 위에 지역 중심(또는 lon/lat)마다 값→높이/색 3D 막대.
// data 항목은 {name,value}(지역 중심) 또는 [lon,lat,value].
procedure BuildGeo3DBar(AFigure: TChartFigure; const AGeoJson: string; AData: TJsonArray);
begin
  var LShapes := TChartGeoShapes.Create(AGeoJson);
  try
    if (LShapes.Count = 0) or (AData = nil) then
    begin
      Exit;
    end;

    // 이름→중심(투영 좌표) 맵 + 베이스 맵(평평한 회색 지역)
    var LCentroid := TDictionary<string, TPointF>.Create;
    try
      var LCos: Double;
      var LMaxSpan: Double;
      var LHScale: Double;
      BuildGeo3DBase(AFigure, LShapes, LCentroid, LCos, LMaxSpan, LHScale);
      var LCell := 0.012 * LMaxSpan;   // 막대 footprint 반폭

      // 값 범위(1패스)
      var LVMin := Infinity;
      var LVMax := NegInfinity;
      for var R := 0 to AData.Count - 1 do
      begin
        var Lv := NaN;
        if JIsObj(AData.Values[R]) then
        begin
          Lv := JNumOrDef(AData.Values[R].ObjectValue, 'value', NaN);
        end
        else
        if (AData.Values[R].Typ = jdtArray) and (AData.Values[R].ArrayValue.Count >= 3)
          and (AData.Values[R].ArrayValue.Values[2].Typ in CP_JSON_NUMERIC) then
        begin
          Lv := (AData.Values[R].ArrayValue.Values[2]).FloatValue;
        end;

        if not IsNan(Lv) then
        begin
          LVMin := Min(LVMin, Lv);
          LVMax := Max(LVMax, Lv);
        end;
      end;

      if not (LVMax > LVMin) then
      begin
        LVMin := 0;
        LVMax := 1;
      end;

      // 막대(2패스)
      for var R := 0 to AData.Count - 1 do
      begin
        var Lx := 0.0;
        var Ly := 0.0;
        var Lval := NaN;
        var LHasPos := False;
        if (AData.Values[R].Typ = jdtArray) and (AData.Values[R].ArrayValue.Count >= 3) then
        begin
          var LA := AData.Values[R].ArrayValue;
          if (LA.Values[0].Typ in CP_JSON_NUMERIC) and (LA.Values[1].Typ in CP_JSON_NUMERIC) and (LA.Values[2].Typ in CP_JSON_NUMERIC) then
          begin
            Lx := LA.Values[0].FloatValue * LCos;
            Ly := LA.Values[1].FloatValue;
            Lval := LA.Values[2].FloatValue;
            LHasPos := True;
          end;
        end
        else
        if JIsObj(AData.Values[R]) then
        begin
          var LNm := JStrOrDef(AData.Values[R].ObjectValue, 'name', '');
          var LPt: TPointF;
          if LCentroid.TryGetValue(LNm, LPt) then
          begin
            Lx := LPt.X;
            Ly := LPt.Y;
            Lval := JNumOrDef(AData.Values[R].ObjectValue, 'value', NaN);
            LHasPos := True;
          end;
        end;

        if LHasPos and (not IsNan(Lval)) then
        begin
          var LtNorm := (Lval - LVMin) / ((LVMax - LVMin) + 1e-12);
          var LH := (0.05 + 0.95 * LtNorm) * LHScale;
          // 사각 footprint 링을 압출한 큐브
          var LRing: TArray<TPointF> := [
            PointF(Lx - LCell, Ly - LCell),
            PointF(Lx + LCell, Ly - LCell),
            PointF(Lx + LCell, Ly + LCell),
            PointF(Lx - LCell, Ly + LCell)];
          var LCVX: TArray<Double>;
          var LCVY: TArray<Double>;
          var LCVZ: TArray<Double>;
          var LCFI: TArray<Double>;
          var LCFJ: TArray<Double>;
          var LCFK: TArray<Double>;
          CPExtrudeRing(LRing, LH, LCVX, LCVY, LCVZ, LCFI, LCFJ, LCFK);
          if Length(LCVX) > 0 then
          begin
            AFigure.AddMesh3D(LCVX, LCVY, LCVZ, LCFI, LCFJ, LCFK, '').Fill.Color := CPColorscale('Jet', LtNorm);
          end;
        end;
      end;
    finally
      LCentroid.Free;
    end;
  finally
    LShapes.Free;
  end;
end;

// lines3D/linesGL data → 세그먼트별 좌표를 NaN 구분자로 이어붙인 평면 배열.
// data 항목은 {coords:[[..],..]} 또는 [[..],..]. ADims=2(GL) 또는 3(3D).
// line3d/linesgl 렌더러가 NaN 에서 선을 끊으므로 여러 선을 한 트레이스로 표현.
procedure BuildLinesCoords(AData: TJsonArray; ADims: Integer;
  out AX, AY, AZ: TArray<Double>);
var
  LX: TArray<Double>;
  LY: TArray<Double>;
  LZ: TArray<Double>;
  LN: Integer;

  // 용량을 배로 늘리며 채운다 — 점마다 배열을 연결하면 점 수의 제곱만큼 복사한다.
  procedure Push(AXv, AYv, AZv: Double);
  begin
    if LN >= Length(LX) then
    begin
      SetLength(LX, Max(64, LN * 2));
      SetLength(LY, Length(LX));
      SetLength(LZ, Length(LX));
    end;

    LX[LN] := AXv;
    LY[LN] := AYv;
    LZ[LN] := AZv;
    Inc(LN);
  end;

begin
  LN := 0;
  if AData <> nil then
  begin
    for var I := 0 to AData.Count - 1 do
    begin
      var LCoords: TJsonArray := nil;
      if JIsObj(AData.Values[I]) then
      begin
        LCoords := JArrOrNil(AData.Values[I].ObjectValue, 'coords');
      end
      else
      if AData.Values[I].Typ = jdtArray then
      begin
        LCoords := AData.Values[I].ArrayValue;
      end;

      if (LCoords = nil) or (LCoords.Count = 0) then
      begin
        Continue;
      end;

      // 세그먼트 사이에 NaN 구분자(첫 세그먼트 제외)
      if LN > 0 then
      begin
        Push(NaN, NaN, NaN);
      end;

      for var K := 0 to LCoords.Count - 1 do
      begin
        if not (LCoords.Values[K].Typ = jdtArray) then
        begin
          Continue;
        end;

        var LPt := LCoords.Values[K].ArrayValue;
        if (LPt.Count < Max(2, ADims)) or not (LPt.Values[0].Typ in CP_JSON_NUMERIC)
          or not (LPt.Values[1].Typ in CP_JSON_NUMERIC) then
        begin
          Continue;
        end;

        var LZv := 0.0;
        if (ADims >= 3) and (LPt.Values[2].Typ in CP_JSON_NUMERIC) then
        begin
          LZv := LPt.Values[2].FloatValue;
        end;

        Push(LPt.Values[0].FloatValue, LPt.Values[1].FloatValue, LZv);
      end;
    end;
  end;

  SetLength(LX, LN);
  SetLength(LY, LN);
  SetLength(LZ, LN);
  AX := LX;
  AY := LY;
  AZ := LZ;
end;

// geo3D scatter3D — GeoJSON 베이스 맵 위에 도시/지역별 3D 점.
// data 항목은 {name,value}(지역 중심) · [lon,lat] · [lon,lat,value]. 값 있으면 높이·색(Jet)에 반영.
procedure BuildGeo3DScatter(AFigure: TChartFigure; const AGeoJson: string;
  AData: TJsonArray; ABaseColor: TChartColor);
begin
  var LShapes := TChartGeoShapes.Create(AGeoJson);
  try
    if (LShapes.Count = 0) or (AData = nil) then
    begin
      Exit;
    end;

    var LCentroid := TDictionary<string, TPointF>.Create;
    try
      var LCos: Double;
      var LMaxSpan: Double;
      var LHScale: Double;
      BuildGeo3DBase(AFigure, LShapes, LCentroid, LCos, LMaxSpan, LHScale);

      var LX: TArray<Double>;
      var LY: TArray<Double>;
      var LVals: TArray<Double>;   // 각 점의 값(없으면 NaN)
      var LHasAnyVal := False;
      var LVMin := Infinity;
      var LVMax := NegInfinity;
      SetLength(LX, AData.Count);
      SetLength(LY, AData.Count);
      SetLength(LVals, AData.Count);
      var LNp := 0;

      for var R := 0 to AData.Count - 1 do
      begin
        var LPx := 0.0;
        var LPy := 0.0;
        var Lval := NaN;
        var LHasPos := False;
        if (AData.Values[R].Typ = jdtArray) and (AData.Values[R].ArrayValue.Count >= 2) then
        begin
          var LA := AData.Values[R].ArrayValue;
          if (LA.Values[0].Typ in CP_JSON_NUMERIC) and (LA.Values[1].Typ in CP_JSON_NUMERIC) then
          begin
            LPx := LA.Values[0].FloatValue * LCos;
            LPy := LA.Values[1].FloatValue;
            LHasPos := True;
            if (LA.Count >= 3) and (LA.Values[2].Typ in CP_JSON_NUMERIC) then
            begin
              Lval := LA.Values[2].FloatValue;
            end;
          end;
        end
        else
        if JIsObj(AData.Values[R]) then
        begin
          var LNm := JStrOrDef(AData.Values[R].ObjectValue, 'name', '');
          var LPt: TPointF;
          if LCentroid.TryGetValue(LNm, LPt) then
          begin
            LPx := LPt.X;
            LPy := LPt.Y;
            LHasPos := True;
            Lval := JNumOrDef(AData.Values[R].ObjectValue, 'value', NaN);
          end;
        end;

        if LHasPos then
        begin
          LX[LNp] := LPx;
          LY[LNp] := LPy;
          LVals[LNp] := Lval;
          Inc(LNp);
          if not IsNan(Lval) then
          begin
            LHasAnyVal := True;
            LVMin := Min(LVMin, Lval);
            LVMax := Max(LVMax, Lval);
          end;
        end;
      end;

      SetLength(LX, LNp);
      SetLength(LY, LNp);
      SetLength(LVals, LNp);
      if LNp = 0 then
      begin
        Exit;
      end;

      if not (LVMax > LVMin) then
      begin
        LVMin := 0;
        LVMax := 1;
      end;

      // 높이 z: 값 있으면 정규화 값에 비례해 지도 위로 띄우고, 없으면 표면 바로 위.
      var LZ: TArray<Double>;
      SetLength(LZ, Length(LX));
      var LColors: TArray<TChartColor>;
      if LHasAnyVal then
      begin
        SetLength(LColors, Length(LX));
      end;

      for var I := 0 to High(LX) do
      begin
        if IsNan(LVals[I]) then
        begin
          LZ[I] := 0.05 * LHScale;
          if LHasAnyVal then
          begin
            LColors[I] := ABaseColor;   // 값 없는 점은 시리즈 기본색(투명 0 방지)
          end;
        end
        else
        begin
          var LtNorm := (LVals[I] - LVMin) / ((LVMax - LVMin) + 1e-12);
          LZ[I] := (0.08 + 0.7 * LtNorm) * LHScale;
          if LHasAnyVal then
          begin
            LColors[I] := CPColorscale('Jet', LtNorm);
          end;
        end;
      end;

      var LTr := AFigure.AddScatter3D(LX, LY, LZ, '');
      LTr.Marker.Color := ABaseColor;
      LTr.Marker.Size := 9;
      if LHasAnyVal then
      begin
        LTr.Marker.ColorArray := LColors;
      end;
    finally
      LCentroid.Free;
    end;
  finally
    LShapes.Free;
  end;
end;

// geo3D lines3D — GeoJSON 베이스 맵 위에 도시 간 이동선(호형 아크).
// data 항목은 {coords:[[lon,lat],..]} 또는 [[lon,lat],..]. 인접 좌표쌍을 K 스텝으로 보간해
// 중앙이 솟는 아크로 그린다(2점 경로도 아크가 보이도록 세분화). 경로 사이는 NaN 으로 끊는다.
procedure BuildGeo3DLines(AFigure: TChartFigure; const AGeoJson: string;
  AData: TJsonArray; ALineColor: TChartColor);
const
  ARC_STEPS = 24;   // 좌표쌍당 보간 스텝 수
begin
  var LShapes := TChartGeoShapes.Create(AGeoJson);
  try
    if (LShapes.Count = 0) or (AData = nil) then
    begin
      Exit;
    end;

    var LCos: Double;
    var LMaxSpan: Double;
    var LHScale: Double;
    BuildGeo3DBase(AFigure, LShapes, nil, LCos, LMaxSpan, LHScale);

    var LX: TArray<Double>;
    var LY: TArray<Double>;
    var LZ: TArray<Double>;
    var LN := 0;

    for var R := 0 to AData.Count - 1 do
    begin
      var LCoords: TJsonArray := nil;
      if JIsObj(AData.Values[R]) then
      begin
        LCoords := JArrOrNil(AData.Values[R].ObjectValue, 'coords');
      end
      else
      if AData.Values[R].Typ = jdtArray then
      begin
        LCoords := AData.Values[R].ArrayValue;
      end;

      if (LCoords = nil) or (LCoords.Count < 2) then
      begin
        Continue;
      end;

      // 경로 하나가 낼 수 있는 최대 점 수만큼 한 번에 늘린다(점마다 연결하면 점 수의 제곱 복사).
      var LNeed := LN + 1 + (LCoords.Count - 1) * (ARC_STEPS + 1);
      if LNeed > Length(LX) then
      begin
        SetLength(LX, Max(LNeed, 2 * Length(LX)));
        SetLength(LY, Length(LX));
        SetLength(LZ, Length(LX));
      end;

      // 경로 사이 NaN 구분(첫 경로 제외)
      if LN > 0 then
      begin
        LX[LN] := NaN;
        LY[LN] := NaN;
        LZ[LN] := NaN;
        Inc(LN);
      end;

      // 인접 좌표쌍마다 투영 좌표를 K 스텝 보간, 중앙이 솟는 sin 아크.
      for var Si := 0 to LCoords.Count - 2 do
      begin
        if not (LCoords.Values[Si].Typ = jdtArray) or not (LCoords.Values[Si + 1].Typ = jdtArray) then
        begin
          Continue;
        end;

        var LA := LCoords.Values[Si].ArrayValue;
        var LB := LCoords.Values[Si + 1].ArrayValue;
        // 주의: 숫자가 아닌 칸(문자열·null)에 FloatValue 를 쓰면 변환 예외다 — 그 구간은 건너뛴다.
        if (LA.Count < 2) or (LB.Count < 2)
          or not (LA.Values[0].Typ in CP_JSON_NUMERIC) or not (LA.Values[1].Typ in CP_JSON_NUMERIC)
          or not (LB.Values[0].Typ in CP_JSON_NUMERIC) or not (LB.Values[1].Typ in CP_JSON_NUMERIC) then
        begin
          Continue;
        end;

        var LAx := LA.Values[0].FloatValue * LCos;
        var LAy := LA.Values[1].FloatValue;
        var LBx := LB.Values[0].FloatValue * LCos;
        var LBy := LB.Values[1].FloatValue;
        var LChord := Sqrt(Sqr(LBx - LAx) + Sqr(LBy - LAy));
        var LArcH := 0.35 * LChord;
        if LArcH < 0.05 * LHScale then
        begin
          LArcH := 0.05 * LHScale;
        end;

        // 두 번째 이후 세그먼트는 시작점 중복 회피(이전 세그먼트 끝점과 동일).
        var LStart := 0;
        if Si > 0 then
        begin
          LStart := 1;
        end;

        for var K := LStart to ARC_STEPS do
        begin
          var Lt := K / ARC_STEPS;
          LX[LN] := LAx + (LBx - LAx) * Lt;
          LY[LN] := LAy + (LBy - LAy) * Lt;
          LZ[LN] := Sin(Pi * Lt) * LArcH + 0.02 * LHScale;
          Inc(LN);
        end;
      end;
    end;

    SetLength(LX, LN);
    SetLength(LY, LN);
    SetLength(LZ, LN);
    if LN > 0 then
    begin
      AFigure.AddLine3D(LX, LY, LZ, '').Line.Color := ALineColor;
    end;
  finally
    LShapes.Free;
  end;
end;

// geo3D 계열 공통 — series.geoJson(인라인) → root.geoJson → map 이름(series/geo3D.map)+리졸버 순으로 GeoJSON 해석.
function ResolveGeo3DJson(ASeries, ARoot: TJsonObject): string;
begin
  Result := JStrOrDef(ASeries, 'geoJson', JStrOrDef(ARoot, 'geoJson', ''));
  if (Result = '') and Assigned(GCPGeoJsonResolver) then
  begin
    var LName := JStrOrDef(ASeries, 'map', '');
    if LName = '' then
    begin
      var LGeo3D := ARoot.Values['geo3D'];
      if JIsObj(LGeo3D) then
      begin
        LName := JStrOrDef(LGeo3D.ObjectValue, 'map', '');
      end;
    end;

    if LName <> '' then
    begin
      Result := GCPGeoJsonResolver(LName);
    end;
  end;
end;

// ECharts-GL 3D 포인트 data([[x,y,z],...]) 를 유니크 정렬 x/y 격자로 재구성(surface/bar3D).
// AZ[iy][ix]=z(미지정 0), AX/AY=유니크 정렬 좌표. 빈 데이터면 모두 빈 배열.
// 평행 X/Y/Z 배열(각 점 (Xv[i],Yv[i],Zv[i]))을 유니크 x/y 정렬 격자로 재구성.
// bar3D/surface 의 JSON([[x,y,z]])·dataset(열 매핑) 공용.
procedure BuildGridFromXYZ(const AXv, AYv, AZv: TArray<Double>;
  out AZ: TArray<TArray<Double>>; out AX, AY: TArray<Double>);
begin
  AZ := nil;
  AX := nil;
  AY := nil;
  var LN := Min(Length(AXv), Min(Length(AYv), Length(AZv)));
  if LN = 0 then
  begin
    Exit;
  end;

  var LXSet := TList<Double>.Create;
  var LYSet := TList<Double>.Create;
  var LMap := TDictionary<string, Double>.Create;
  try
    for var I := 0 to LN - 1 do
    begin
      var Lx := AXv[I];
      var Ly := AYv[I];
      var Lz := AZv[I];
      if IsNan(Lx) or IsNan(Ly) then
      begin
        Continue;
      end;

      if not LXSet.Contains(Lx) then
      begin
        LXSet.Add(Lx);
      end;

      if not LYSet.Contains(Ly) then
      begin
        LYSet.Add(Ly);
      end;

      LMap.AddOrSetValue(Format('%g|%g', [Lx, Ly], TFormatSettings.Invariant), Lz);
    end;

    LXSet.Sort;
    LYSet.Sort;
    AX := LXSet.ToArray;
    AY := LYSet.ToArray;
    SetLength(AZ, Length(AY), Length(AX));
    for var Iy := 0 to Length(AY) - 1 do
    begin
      for var Ix := 0 to Length(AX) - 1 do
      begin
        var Lval: Double;
        if LMap.TryGetValue(Format('%g|%g', [AX[Ix], AY[Iy]], TFormatSettings.Invariant), Lval) then
        begin
          AZ[Iy][Ix] := Lval;
        end
        else
        begin
          AZ[Iy][Ix] := 0;
        end;
      end;
    end;
  finally
    LXSet.Free;
    LYSet.Free;
    LMap.Free;
  end;
end;

// ECharts-GL bar3D/surface data=[[x,y,z],...] → 유니크 x/y 격자.
procedure BuildXYZGrid(AData: TJsonArray; out AZ: TArray<TArray<Double>>;
  out AX, AY: TArray<Double>);
begin
  AZ := nil;
  AX := nil;
  AY := nil;
  if (AData = nil) or (AData.Count = 0) then
  begin
    Exit;
  end;

  var LXv: TArray<Double>;
  var LYv: TArray<Double>;
  var LZv: TArray<Double>;
  SetLength(LXv, AData.Count);
  SetLength(LYv, AData.Count);
  SetLength(LZv, AData.Count);
  var LN := 0;
  for var I := 0 to AData.Count - 1 do
  begin
    if not (AData.Values[I].Typ = jdtArray) then
    begin
      Continue;
    end;

    var LP := AData.Values[I].ArrayValue;
    if (LP.Count < 3) or not (LP.Values[0].Typ in CP_JSON_NUMERIC)
      or not (LP.Values[1].Typ in CP_JSON_NUMERIC) or not (LP.Values[2].Typ in CP_JSON_NUMERIC) then
    begin
      Continue;
    end;

    LXv[LN] := LP.Values[0].FloatValue;
    LYv[LN] := LP.Values[1].FloatValue;
    LZv[LN] := LP.Values[2].FloatValue;
    Inc(LN);
  end;

  SetLength(LXv, LN);
  SetLength(LYv, LN);
  SetLength(LZv, LN);
  BuildGridFromXYZ(LXv, LYv, LZv, AZ, AX, AY);
end;

// encode.<key>(숫자 인덱스 또는 헤더 이름) → dataset 열 인덱스. 없으면 ADefault.
function EChartsEncodeCol(const ADs: TChartDataset; AEncode: TJsonObject;
  const AKey: string; ADefault: Integer): Integer;
begin
  Result := ADefault;
  if AEncode = nil then
  begin
    Exit;
  end;

  var LV := AEncode.Values[AKey];
  if LV.Typ in CP_JSON_NUMERIC then
  begin
    Result := LV.IntValue;
  end
  else
  if LV.Typ = jdtString then
  begin
    // 헤더 이름으로 지정 시 열 인덱스 조회.
    var LName := LV.Value;
    for var C := 0 to High(ADs.Header) do
    begin
      if SameText(ADs.Header[C], LName) then
      begin
        Result := C;
        Break;
      end;
    end;
  end;
end;

// dataset.source 열 매핑(encode.x/y/z, 기본 0/1/2) → bar3D/surface 격자.
procedure BuildXYZGridFromDataset(const ADs: TChartDataset; AEncode: TJsonObject;
  out AZ: TArray<TArray<Double>>; out AX, AY: TArray<Double>);
begin
  AZ := nil;
  AX := nil;
  AY := nil;
  if Length(ADs.Rows) = 0 then
  begin
    Exit;
  end;

  var LXv := DatasetColNum(ADs.Rows, EChartsEncodeCol(ADs, AEncode, 'x', 0));
  var LYv := DatasetColNum(ADs.Rows, EChartsEncodeCol(ADs, AEncode, 'y', 1));
  var LZv := DatasetColNum(ADs.Rows, EChartsEncodeCol(ADs, AEncode, 'z', 2));
  BuildGridFromXYZ(LXv, LYv, LZv, AZ, AX, AY);
end;

// bar3D data 에 포인트별 itemStyle.color 가 있으면([x,y,z] 또는 {value:[x,y,z],itemStyle:{color}})
// Z 격자 + 셀별 색 격자를 함께 구성(이미지→막대). 색이 하나도 없으면 False(호출측이 값색 폴백).
function BuildXYZColorGrid(AData: TJsonArray; out AZ: TArray<TArray<Double>>;
  out AColors: TArray<TArray<TChartColor>>; out AX, AY: TArray<Double>): Boolean;
begin
  Result := False;
  AZ := nil;
  AColors := nil;
  AX := nil;
  AY := nil;
  if (AData = nil) or (AData.Count = 0) then
  begin
    Exit;
  end;

  var LXv: TArray<Double>;
  var LYv: TArray<Double>;
  var LZv: TArray<Double>;
  var LCv: TArray<TChartColor>;
  SetLength(LXv, AData.Count);
  SetLength(LYv, AData.Count);
  SetLength(LZv, AData.Count);
  SetLength(LCv, AData.Count);
  var LN := 0;
  for var I := 0 to AData.Count - 1 do
  begin
    var LItem := AData.Values[I];
    var LArr: TJsonArray := nil;
    var LColor := SCArgb(0);
    if LItem.Typ = jdtArray then
    begin
      LArr := LItem.ArrayValue;
    end
    else
    if JIsObj(LItem) then
    begin
      var LVal := LItem.ObjectValue.Values['value'];
      if LVal.Typ = jdtArray then
      begin
        LArr := LVal.ArrayValue;
      end;

      var LIS := LItem.ObjectValue.Values['itemStyle'];
      if JIsObj(LIS) then
      begin
        var LCS := JStrOrDef(LIS.ObjectValue, 'color', '');
        if LCS <> '' then
        begin
          LColor := CPParseColor(LCS, SCArgb(0));
          Result := True;
        end;
      end;
    end;

    if LArr = nil then
    begin
      Continue;
    end;

    if (LArr.Count < 3) or not (LArr.Values[0].Typ in CP_JSON_NUMERIC)
      or not (LArr.Values[1].Typ in CP_JSON_NUMERIC) or not (LArr.Values[2].Typ in CP_JSON_NUMERIC) then
    begin
      Continue;
    end;

    LXv[LN] := LArr.Values[0].FloatValue;
    LYv[LN] := LArr.Values[1].FloatValue;
    LZv[LN] := LArr.Values[2].FloatValue;
    LCv[LN] := LColor;
    Inc(LN);
  end;

  SetLength(LXv, LN);
  SetLength(LYv, LN);
  SetLength(LZv, LN);
  SetLength(LCv, LN);
  BuildGridFromXYZ(LXv, LYv, LZv, AZ, AX, AY);
  if not Result then
  begin
    Exit;   // 포인트 색 없음 — 호출측이 colorscale 등으로 처리.
  end;

  // (x,y)→색 맵으로 격자 정렬(BuildGridFromXYZ 와 동일 키 포맷).
  var LCMap := TDictionary<string, TChartColor>.Create;
  try
    for var I := 0 to LN - 1 do
    begin
      LCMap.AddOrSetValue(Format('%g|%g', [LXv[I], LYv[I]], TFormatSettings.Invariant), LCv[I]);
    end;

    SetLength(AColors, Length(AY), Length(AX));
    for var Iy := 0 to Length(AY) - 1 do
    begin
      for var Ix := 0 to Length(AX) - 1 do
      begin
        var LClr: TChartColor;
        if LCMap.TryGetValue(Format('%g|%g', [AX[Ix], AY[Iy]], TFormatSettings.Invariant), LClr) then
        begin
          AColors[Iy][Ix] := LClr;
        end
        else
        begin
          AColors[Iy][Ix] := SCArgb(0);
        end;
      end;
    end;
  finally
    LCMap.Free;
  end;
end;

// matrix 축 data(계층형 {value,children} 또는 문자열) 를 리프 라벨로 평탄화.
// ALeaves 에 리프를 순서대로 누적하고, ACover 에 모든 노드(리프+비리프) 라벨→커버 리프인덱스 매핑.
procedure FlattenMatrixDim(AData: TJsonArray; var ALeaves: TArray<string>;
  ACover: TDictionary<string, TArray<Integer>>);
begin
  if AData = nil then
  begin
    Exit;
  end;

  for var I := 0 to AData.Count - 1 do
  begin
    var LItem := AData.Values[I];
    if JIsObj(LItem) then
    begin
      var LObj := LItem.ObjectValue;
      var LLabel := JStrOrDef(LObj, 'value', '');
      var LChildren := LObj.Values['children'];
      if LChildren.Typ = jdtArray then
      begin
        var LStart := Length(ALeaves);
        FlattenMatrixDim(LChildren.ArrayValue, ALeaves, ACover);
        // 이 노드가 커버하는 리프 = 자식 재귀로 추가된 [LStart, 현재끝) 범위.
        var LIdx: TArray<Integer>;
        for var K := LStart to Length(ALeaves) - 1 do
        begin
          LIdx := LIdx + [K];
        end;

        if LLabel <> '' then
        begin
          ACover.AddOrSetValue(LLabel, LIdx);
        end;
      end
      else
      begin
        var LLeafIdx := Length(ALeaves);
        ALeaves := ALeaves + [LLabel];
        ACover.AddOrSetValue(LLabel, [LLeafIdx]);
      end;
    end
    else
    if not (LItem.Typ in [jdtArray, jdtObject]) then   // 주의: 배열 칸에 Value 는 캐스트 예외다
    begin
      var LLbl := LItem.Value;
      var LLeafIdx := Length(ALeaves);
      ALeaves := ALeaves + [LLbl];
      ACover.AddOrSetValue(LLbl, [LLeafIdx]);
    end;
  end;
end;

// matrix 스파크라인 — 표(열=일, 행=시간대)의 각 셀에 미니 라인차트. 셀 = 축 없는 라인 서브플롯,
// 데이터는 셀별 결정적 random-walk 로 생성(원본이 Math.random 이라 고정 시드 스냅샷).
procedure BuildMatrixSparkline(AFigure: TChartFigure; ARoot, AMx: TJsonObject);
begin
  var LCols := ReadStrArray(JArrOrNil(AMx, 'columns'));
  var LRows := ReadStrArray(JArrOrNil(AMx, 'rows'));
  var LC := Length(LCols);
  var LR := Length(LRows);
  if (LC = 0) or (LR = 0) then
  begin
    Exit;
  end;

  var LBreak := JIntOrDef(AMx, 'breakRow', -1);
  // 주의: 셀마다 이만큼 점을 만든다 — 바깥 값을 그대로 쓰면 음수는 SetLength 예외, 큰 값은 메모리를 다 먹는다.
  var LPts := EnsureRange(EChartsRoundOr(JNumOrDef(AMx, 'points', 80), 80), 2, MATRIX_MAX_POINTS);

  AFigure.Layout.MatrixMode := True;
  AFigure.Layout.MatrixCols := LCols;
  AFigure.Layout.MatrixRows := LRows;
  AFigure.Layout.MatrixCorner := JStrOrDef(AMx, 'corner', '');
  AFigure.Layout.MatrixBreakRow := LBreak;

  ParseEChartsDataZoom(AFigure, ARoot);

  const LABEL_COL = 0.115;   // 좌측 행 라벨 열 폭(정규화)
  const HEADER_ROW = 0.06;   // 상단 열 헤더 행 높이(정규화)
  var LCellW := (1.0 - LABEL_COL) / LC;
  var LCellH := (1.0 - HEADER_ROW) / LR;
  var LInset := 0.006;

  for var LRi := 0 to LR - 1 do
  begin
    if LRi = LBreak then
    begin
      Continue;
    end;

    for var LCi := 0 to LC - 1 do
    begin
      var LSub := TChartFigure.Create;
      LSub.Layout.ShowAxes := False;
      LSub.Layout.ShowLegend := False;

      var LX0 := LABEL_COL + LCi * LCellW + LInset;
      var LY0 := HEADER_ROW + LRi * LCellH + LInset;
      LSub.PanelRect01 := TRectF.Create(LX0, LY0, LX0 + LCellW - 2 * LInset, LY0 + LCellH - 2 * LInset);

      // 셀별 결정적 random-walk(고정 시드 LCG)
      var LState: Int64 := (Int64(LRi) * LC + LCi + 1) * Int64(2654435761);   { Int64 로 통일 — 섞으면 W1024 }
      LState := LState and $7FFFFFFF;
      if LState = 0 then
      begin
        LState := 1;
      end;

      var LX: TArray<Double>;
      var LY: TArray<Double>;
      SetLength(LX, LPts);
      SetLength(LY, LPts);
      var LVal: Double := 100 + (LState mod 300);
      for var LP := 0 to LPts - 1 do
      begin
        LState := (LState * 1103515245 + 12345) and $7FFFFFFF;
        var LRnd := LState / $7FFFFFFF;
        LVal := LVal + (LRnd - 0.48) * 45;
        if LVal < 0 then
        begin
          LVal := Abs(LVal) * 0.3;
        end;

        LX[LP] := LP;
        LY[LP] := LVal;
      end;

      var LTr := LSub.AddScatter(LX, LY);
      LTr.Mode := cptmLines;
      LTr.Line.Color := CPColorwayAt(LCi);
      AFigure.SubPlots.Add(LSub);
    end;
  end;
end;

// matrix 셀별 미니 파이 — 표(열×행)의 각 셀에 파이. 셀 = 파이 서브플롯.
// 데이터는 셀별 결정적 시드(원본이 Math.random 이라 고정 스냅샷).
procedure BuildMatrixPie(AFigure: TChartFigure; ARoot, AMx: TJsonObject);
begin
  var LCols := ReadStrArray(JArrOrNil(AMx, 'columns'));
  var LRows := ReadStrArray(JArrOrNil(AMx, 'rows'));
  var LC := Length(LCols);
  var LR := Length(LRows);
  if (LC = 0) or (LR = 0) then
  begin
    Exit;
  end;

  AFigure.Layout.MatrixMode := True;
  AFigure.Layout.MatrixCols := LCols;
  AFigure.Layout.MatrixRows := LRows;
  AFigure.Layout.MatrixCorner := JStrOrDef(AMx, 'corner', '');
  AFigure.Layout.MatrixBreakRow := -1;

  const LABEL_COL = 0.115;
  const HEADER_ROW = 0.06;
  var LCellW := (1.0 - LABEL_COL) / LC;
  var LCellH := (1.0 - HEADER_ROW) / LR;
  var LInset := 0.004;

  for var LRi := 0 to LR - 1 do
  begin
    for var LCi := 0 to LC - 1 do
    begin
      var LSub := TChartFigure.Create;
      LSub.Layout.ShowAxes := False;
      LSub.Layout.ShowLegend := False;

      var LX0 := LABEL_COL + LCi * LCellW + LInset;
      var LY0 := HEADER_ROW + LRi * LCellH + LInset;
      LSub.PanelRect01 := TRectF.Create(LX0, LY0, LX0 + LCellW - 2 * LInset, LY0 + LCellH - 2 * LInset);

      // 셀별 고정 시드 Male/Female(10~20).
      var LState: Int64 := (Int64(LRi) * LC + LCi + 1) * Int64(2654435761);   { Int64 로 통일 — 섞으면 W1024 }
      LState := LState and $7FFFFFFF;
      var LMale := 10 + (LState mod 11);
      LState := (LState * 1103515245 + 12345) and $7FFFFFFF;
      var LFemale := 10 + (LState mod 11);

      var LPieTr := LSub.AddPie([LMale, LFemale], ['Male', 'Female']);
      LPieTr.Pie.ShowLabels := False;
      LPieTr.Pie.RadiusOuter := 0.85;
      AFigure.SubPlots.Add(LSub);
    end;
  end;
end;

// box 값(숫자 또는 배열)을 TChartMargin 으로. 숫자=4변 동일, [v,h]=세로/가로, [t,r,b,l]=CSS 순서. 실패 시 False.
function ParseBoxToMargin(AVal: TJsonDataValueHelper; out AMargin: TChartMargin): Boolean;
begin
  Result := False;
  AMargin := Default(TChartMargin);

  if AVal.Typ in CP_JSON_NUMERIC then
  begin
    var LN := AVal.FloatValue;
    AMargin.Top := LN;
    AMargin.Right := LN;
    AMargin.Bottom := LN;
    AMargin.Left := LN;
    Exit(True);
  end;

  if AVal.Typ = jdtArray then
  begin
    var LVals: TArray<Double> := [];
    for var LE in AVal.ArrayValue do
    begin
      if LE.Typ in CP_JSON_NUMERIC then
      begin
        LVals := LVals + [LE.FloatValue];
      end;
    end;

    if Length(LVals) = 1 then
    begin
      AMargin.Top := LVals[0];
      AMargin.Right := LVals[0];
      AMargin.Bottom := LVals[0];
      AMargin.Left := LVals[0];
      Result := True;
    end
    else
    if Length(LVals) = 2 then
    begin
      AMargin.Top := LVals[0];
      AMargin.Bottom := LVals[0];
      AMargin.Right := LVals[1];
      AMargin.Left := LVals[1];
      Result := True;
    end
    else
    if Length(LVals) = 4 then
    begin
      AMargin.Top := LVals[0];
      AMargin.Right := LVals[1];
      AMargin.Bottom := LVals[2];
      AMargin.Left := LVals[3];
      Result := True;
    end;
  end;
end;

{ xAxis·yAxis 의 첫 축 객체 — 객체 하나 또는 배열의 첫 원소. 없으면 nil. }
function EChartsFirstAxis(ARoot: TJsonObject; const AKey: string): TJsonObject;
begin
  Result := nil;
  var LVal := ARoot.Values[AKey];
  if (LVal.Typ = jdtArray) and (LVal.ArrayValue.Count > 0) and JIsObj(LVal.ArrayValue.Values[0]) then
  begin
    Result := LVal.ArrayValue.Values[0].ObjectValue;
  end
  else
  if JIsObj(LVal) then
  begin
    Result := LVal.ObjectValue;
  end;
end;

{ ECharts 시각 값 하나 → TDateTime. 숫자는 epoch 밀리초(지역 시각으로), 문자열은 ISO 8601(적힌 시각 그대로). }
function EChartsTimeValue(const AVal: TJsonDataValueHelper; out ADate: TDateTime): Boolean;
const
  // TDateTime 의 최댓값(9999-12-31) — 이보다 크면 TDateTime 일 수가 없다.
  CMaxDateTime = 2958466.0;
  // 9999-12-31 의 epoch 밀리초.
  CMaxEpochMs = 253402300800000.0;
begin
  Result := False;
  if AVal.Typ in CP_JSON_NUMERIC then
  begin
    var LMs := AVal.FloatValue;
    { 주의: TDateTime 범위 안의 숫자는 <b>이미 날짜</b>로 보고 그대로 둔다 — 변환해 둔 option(일 단위 X)을
      밀리초로 다시 읽으면 모든 점이 1970-01-01 한 점에 겹친다. 1970-01-01 의 첫 49분만 epoch 밀리초로 못 쓴다. }
    if Abs(LMs) < CMaxDateTime then
    begin
      Exit;
    end;

    // 주의: 9999-12-31 을 넘는 밀리초(1e17 등)는 날짜가 아니다 — Floor 가 Integer 를 넘어 EInvalidOp 를 낸다.
    if Abs(LMs) > CMaxEpochMs then
    begin
      Exit;
    end;

    // 주의: Math.Floor 는 Integer 를 돌려준다 — 2^31 초를 넘는 시각(2038년 1월 뒤)은 EInvalidOp 다. Int64 로 내린다.
    var LSec: Int64 := Trunc(LMs / 1000);
    if LSec * 1000.0 > LMs then
    begin
      Dec(LSec);
    end;

    ADate := IncMilliSecond(UnixToDateTime(LSec, False), Round(LMs - LSec * 1000.0));
    Result := True;
  end
  else
  if AVal.Typ = jdtString then
  begin
    Result := TryISO8601ToDate(AVal.Value, ADate, True);
  end;
end;

{ data 의 X(행의 0번 칸 또는 value 의 0번 칸)를 TDateTime 숫자로 바꿔 쓴다. }
procedure EChartsTimeToDateTime(AData: TJsonArray);
begin
  if AData = nil then
  begin
    Exit;
  end;

  for var I := 0 to AData.Count - 1 do
  begin
    var LRow: TJsonArray := nil;
    if AData.Values[I].Typ = jdtArray then
    begin
      LRow := AData.Values[I].ArrayValue;
    end
    else
    if JIsObj(AData.Values[I]) then
    begin
      LRow := JArrOrNil(AData.Values[I].ObjectValue, 'value');
    end;

    var LDate: TDateTime;
    if (LRow <> nil) and (LRow.Count >= 2) and EChartsTimeValue(LRow.Values[0], LDate) then
    begin
      LRow.F[0] := LDate;
    end;
  end;
end;

procedure ParseOption(AFigure: TChartFigure; ARoot: TJsonObject);
begin
  // chart(컨테이너) — 배경색·외부마진·내부마진·테두리. Highcharts 스타일 편의 오브젝트.
  if JIsObj(ARoot.Values['chart']) then
  begin
    var LChart := JObjOrNil(ARoot, 'chart');

    // 배경색(별칭) → PaperColor
    var LBg := JStrOrDef(LChart, 'backgroundColor', '');
    if LBg <> '' then
    begin
      AFigure.Layout.PaperColor := CPParseColor(LBg, AFigure.Layout.PaperColor);
    end;

    // 외부마진 → OuterMargin
    var LOuter: TChartMargin;
    if ParseBoxToMargin(LChart.Values['margin'], LOuter) then
    begin
      AFigure.Layout.OuterMargin := LOuter;
    end;

    // 내부마진(별칭) → Layout.Margin (고정 여백)
    var LPad: TChartMargin;
    if ParseBoxToMargin(LChart.Values['padding'], LPad) then
    begin
      AFigure.Layout.Margin := LPad;
      AFigure.Layout.AutoMargin := False;
    end;

    // 테두리 — width/color 중 하나라도 있으면 표시
    var LBorderColor := JStrOrDef(LChart, 'borderColor', '');
    if LBorderColor <> '' then
    begin
      AFigure.Layout.BorderColor := CPParseColor(LBorderColor, AFigure.Layout.BorderColor);
      AFigure.Layout.ShowBorder := True;
    end;

    var LBorderW: Double;
    if JTryNum(LChart, 'borderWidth', LBorderW) then
    begin
      AFigure.Layout.BorderWidth := LBorderW;
      AFigure.Layout.ShowBorder := LBorderW > 0;
    end;
  end;

  // title.text / subtext / left → 차트 제목·부제.
  if JIsObj(ARoot.Values['title']) then
  begin
    var LTitleObj := JObjOrNil(ARoot, 'title');
    AFigure.Layout.Title := JStrOrDef(LTitleObj, 'text', '');
    AFigure.Layout.Subtitle := JStrOrDef(LTitleObj, 'subtext', '');
    var LLeft := LowerCase(JStrOrDef(LTitleObj, 'left', ''));
    var LHasRightKey := LTitleObj.Values['right'].Typ <> jdtNone;
    if (LLeft = 'left') or (LLeft = '0') then
    begin
      AFigure.Layout.TitleAlign := ctaLeft;
    end
    else
    if LLeft = 'right' then
    begin
      AFigure.Layout.TitleAlign := ctaRight;
    end
    else
    if (LLeft = '') and LHasRightKey then
    begin
      // left 미지정 + right 지정 → 우정렬(ECharts title.right)
      AFigure.Layout.TitleAlign := ctaRight;
    end
    else
    begin
      AFigure.Layout.TitleAlign := ctaCenter;
    end;

    // title.textStyle — 제목 색·크기·굵기 → Layout 제목 스타일 필드.
    if JIsObj(LTitleObj.Values['textStyle']) then
    begin
      var LTS := JObjOrNil(LTitleObj, 'textStyle');

      var LTColor := JStrOrDef(LTS, 'color', '');
      if LTColor <> '' then
      begin
        AFigure.Layout.TitleColor := CPParseColor(LTColor, AFigure.Layout.TitleColor);
      end;

      var LTSize: Double;
      if JTryNum(LTS, 'fontSize', LTSize) then
      begin
        AFigure.Layout.TitleFontSize := LTSize;
      end;

      // fontWeight 가 없으면 ECharts 기본(bolder)이라 레이아웃 기본값(굵게)을 그대로 둔다.
      var LTWeightNum: Double;
      if JTryNum(LTS, 'fontWeight', LTWeightNum) then
      begin
        AFigure.Layout.TitleBold := LTWeightNum >= 600;
      end
      else
      begin
        var LTWeight := LowerCase(JStrOrDef(LTS, 'fontWeight', ''));
        if LTWeight <> '' then
        begin
          AFigure.Layout.TitleBold := (LTWeight = 'bold') or (LTWeight = 'bolder');
        end;
      end;

      var LTFont := JStrOrDef(LTS, 'fontFamily', '');
      if LTFont <> '' then
      begin
        AFigure.Layout.TitleFontName := LTFont;
      end;
    end;

    // title.subtextStyle — 부제 색·크기 → Layout 부제 스타일 필드.
    if JIsObj(LTitleObj.Values['subtextStyle']) then
    begin
      var LSS := JObjOrNil(LTitleObj, 'subtextStyle');

      var LSColor := JStrOrDef(LSS, 'color', '');
      if LSColor <> '' then
      begin
        AFigure.Layout.SubtitleColor := CPParseColor(LSColor, AFigure.Layout.SubtitleColor);
      end;

      var LSSize: Double;
      if JTryNum(LSS, 'fontSize', LSSize) then
      begin
        AFigure.Layout.SubtitleFontSize := LSSize;
      end;

      var LSFont := JStrOrDef(LSS, 'fontFamily', '');
      if LSFont <> '' then
      begin
        AFigure.Layout.SubtitleFontName := LSFont;
      end;
    end;

    // title.top(숫자 px) → 제목 밴드 세로 오프셋. 문자열('middle'/'bottom'/'%')은 무시.
    var LTitleTop: Double;
    if JTryNum(LTitleObj, 'top', LTitleTop) then
    begin
      AFigure.Layout.TitleTop := LTitleTop;
    end;

    // title.itemGap → 제목-부제 간격.
    var LTitleGap: Double;
    if JTryNum(LTitleObj, 'itemGap', LTitleGap) then
    begin
      AFigure.Layout.TitleItemGap := LTitleGap;
    end;
  end;

  // grid(단일 객체) — left/right/top/bottom(px)·containLabel → Layout.Margin/AutoMargin.
  // % 문자열 여백은 파싱 시점에 캔버스 크기를 몰라 무시(자동 여백 유지). grid 배열(멀티그리드)은 아래에서 별도 처리.
  if JIsObj(ARoot.Values['grid']) then
  begin
    var LGrid := JObjOrNil(ARoot, 'grid');
    var LMargin := AFigure.Layout.Margin;
    var LApplied := False;

    var LGv: Double;
    if JTryNum(LGrid, 'left', LGv) then
    begin
      LMargin.Left := LGv;
      LApplied := True;
    end;

    if JTryNum(LGrid, 'top', LGv) then
    begin
      LMargin.Top := LGv;
      LApplied := True;
    end;

    if JTryNum(LGrid, 'right', LGv) then
    begin
      LMargin.Right := LGv;
      LApplied := True;
    end;

    if JTryNum(LGrid, 'bottom', LGv) then
    begin
      LMargin.Bottom := LGv;
      LApplied := True;
    end;

    if LApplied then
    begin
      AFigure.Layout.Margin := LMargin;
      AFigure.Layout.AutoMargin := False;
    end;

    // containLabel:true — 축 라벨을 여백에 포함(자동 여백). 명시 px 여백보다 우선.
    if JBoolOrDef(LGrid, 'containLabel', False) then
    begin
      AFigure.Layout.AutoMargin := True;
    end;
  end;

  // matrix 스파크라인 — 루트 matrixSparkline:{columns,rows,breakRow,...} → 셀별 미니 라인 서브플롯.
  if JIsObj(ARoot.Values['matrixSparkline']) then
  begin
    BuildMatrixSparkline(AFigure, ARoot, JObjOrNil(ARoot, 'matrixSparkline'));
    Exit;
  end;

  // matrix 셀 파이 — 루트 matrixPie:{columns,rows,corner} → 셀별 미니 파이 서브플롯.
  if JIsObj(ARoot.Values['matrixPie']) then
  begin
    BuildMatrixPie(AFigure, ARoot, JObjOrNil(ARoot, 'matrixPie'));
    Exit;
  end;

  // 멀티그리드(grid 배열 ≥2) → 서브플롯으로 분리 렌더 후 종료.
  if (ARoot.Values['grid'].Typ = jdtArray) and (JArrOrNil(ARoot, 'grid').Count >= 2) then
  begin
    ParseEChartsMultiGrid(AFigure, ARoot);
    Exit;
  end;

  // dataset 공유 combo(Share Dataset) — dataset + 파이 + 라인/막대 시리즈가 함께면
  // 파이(상단)+cartesian(하단) 두 영역으로 분리 렌더.
  if (JIsObj(ARoot.Values['dataset'])) and (ARoot.Values['series'].Typ = jdtArray) then
  begin
    var LSerArr := JArrOrNil(ARoot, 'series');
    var LComboPie := False;
    var LComboCart := False;
    for var LSV in LSerArr do
    begin
      if JIsObj(LSV) then
      begin
        var LCty := LowerCase(JStrOrDef(LSV.ObjectValue, 'type', ''));
        if LCty = 'pie' then
        begin
          LComboPie := True;
        end;

        if (LCty = 'line') or (LCty = 'bar') then
        begin
          LComboCart := True;
        end;
      end;
    end;

    if LComboPie and LComboCart then
    begin
      BuildSharedDatasetCombo(AFigure, ARoot, LSerArr);
      Exit;
    end;
  end;

  // splom(산점 행렬) — 루트 splom:{dimensions:[...], source:[[...]]} → D×D 차원 추출.
  if JIsObj(ARoot.Values['splom']) then
  begin
    var LSp := JObjOrNil(ARoot, 'splom');
    var LSpDims := ReadStrArray(JArrOrNil(LSp, 'dimensions'));
    var LSpSrc := JArrOrNil(LSp, 'source');
    if (Length(LSpDims) > 0) and (LSpSrc <> nil) then
    begin
      var LSpCols: TArray<TArray<Double>>;
      SetLength(LSpCols, Length(LSpDims), LSpSrc.Count);
      for var R := 0 to LSpSrc.Count - 1 do
      begin
        if LSpSrc.Values[R].Typ = jdtArray then
        begin
          var LSpRow := LSpSrc.Values[R].ArrayValue;
          for var C := 0 to High(LSpDims) do
          begin
            if (C < LSpRow.Count) and (LSpRow.Values[C].Typ in CP_JSON_NUMERIC) then
            begin
              LSpCols[C][R] := LSpRow.Values[C].FloatValue;
            end
            else
            begin
              LSpCols[C][R] := NaN;
            end;
          end;
        end;
      end;

      AFigure.AddSplom(LSpCols, LSpDims);
    end;

    Exit;
  end;

  // geo-svg — 루트 geosvg:'<name>' → SVG 리졸버로 XML 해석 후 rasterize.
  if (ARoot.Values['geosvg'].Typ = jdtString) and Assigned(GCPSvgResolver) then
  begin
    var LSvgName := ARoot.Values['geosvg'].Value;
    var LSvgXml := GCPSvgResolver(LSvgName);
    if LSvgXml <> '' then
    begin
      AFigure.AddGeoSvg(LSvgXml, LSvgName);
    end;

    Exit;
  end;

  // series 는 배열 또는 단일 객체 → 객체 배열로 정규화
  var LSeriesVal := ARoot.Values['series'];
  var LSeriesItems: TArray<TJsonObject>;
  if LSeriesVal.Typ = jdtArray then
  begin
    for var LSV in LSeriesVal.ArrayValue do
    begin
      if JIsObj(LSV) then
      begin
        LSeriesItems := LSeriesItems + [LSV.ObjectValue];
      end;
    end;
  end
  else
  if JIsObj(LSeriesVal) then
  begin
    LSeriesItems := [LSeriesVal.ObjectValue];
  end;

  if Length(LSeriesItems) = 0 then
  begin
    Exit;
  end;

  var LCats := EChartsCategories(ARoot);
  if Length(LCats) > 0 then
  begin
    AFigure.Layout.XAxis.AxisType := cpatCategory;
    AFigure.Layout.XAxis.Categories := LCats;
  end;

  // xAxis.breaks — 축 브레이크(비거래 시간 등 갭 경계) 표식. {start,end} 의 start 를 범주/값으로
  // 해석해 경계 위치(start 범주와 다음 범주 사이)에 지그재그 표식을 그린다.
  var LXaxRaw := ARoot.Values['xAxis'];
  var LXaxObj: TJsonObject := nil;
  if JIsObj(LXaxRaw) then
  begin
    LXaxObj := LXaxRaw.ObjectValue;
  end
  else
  if (LXaxRaw.Typ = jdtArray) and (LXaxRaw.ArrayValue.Count > 0)
    and (JIsObj(LXaxRaw.ArrayValue.Values[0])) then
  begin
    LXaxObj := LXaxRaw.ArrayValue.Values[0].ObjectValue;
  end;

  if (LXaxObj <> nil) and (LXaxObj.Values['breaks'].Typ = jdtArray) then
  begin
    var LBrkPos: TArray<Double> := nil;
    for var LBv in JArrOrNil(LXaxObj, 'breaks') do
    begin
      if JIsObj(LBv) then
      begin
        var LPos := ResolveXAxisIndex(LBv.ObjectValue.Values['start'], LCats);
        LBrkPos := LBrkPos + [LPos + 0.5];
      end;
    end;

    AFigure.Layout.XAxis.Breaks := LBrkPos;
  end;

  // 두 번째 xAxis(상단) — 이름/타입/범위. 시리즈가 xAxisIndex 로 선택. (우측 yAxis[1] 과 대칭 처리)
  var LXAxisRaw := ARoot.Values['xAxis'];
  if (LXAxisRaw.Typ = jdtArray) and (LXAxisRaw.ArrayValue.Count >= 2)
    and (JIsObj(LXAxisRaw.ArrayValue.Values[1])) then
  begin
    var LXTopObj := LXAxisRaw.ArrayValue.Values[1].ObjectValue;
    AFigure.Layout.XAxisTop.Title := JStrOrDef(LXTopObj, 'name', '');
    AFigure.Layout.XAxisTop.Inverse := JBoolOrDef(LXTopObj, 'inverse', False);

    var LXTopType := JStrOrDef(LXTopObj, 'type', '');
    if LXTopType = 'category' then
    begin
      AFigure.Layout.XAxisTop.AxisType := cpatCategory;
      AFigure.Layout.XAxisTop.Categories := ReadStrArray(JArrOrNil(LXTopObj, 'data'));
    end
    else
    if LXTopType = 'log' then
    begin
      AFigure.Layout.XAxisTop.AxisType := cpatLog;
    end;

    ApplyEChartsAxisBounds(AFigure.Layout.XAxisTop, LXTopObj);

    ApplyEChartsAxisStyle(AFigure.Layout.XAxisTop, LXTopObj);
  end;

  // dataset.source — series 에 data 없을 때 열 매핑으로 대체.
  { 주의: 범주 열은 <b>범주 축 쪽</b>의 encode 가 정한다(기본 0번 열). yAxis 가 범주면 가로(범주=encode.y,
    값=encode.x)이고, xAxis 가 value·time·log 면 X 를 범주로 바꾸지 않는다. }
  var LDs := ReadEChartsDataset(ARoot);
  var LDsHoriz := False;
  if (Length(LCats) = 0) and (Length(LDs.Rows) > 0) then
  begin
    var LDsEnc := JObjOrNil(LSeriesItems[0], 'encode');
    var LDsXType := JStrOrDef(EChartsFirstAxis(ARoot, 'xAxis'), 'type', '');
    var LDsYType := JStrOrDef(EChartsFirstAxis(ARoot, 'yAxis'), 'type', '');
    if (LDsYType = 'category') and (LDsXType <> 'category') then
    begin
      var LDsCol := 0;
      if LDsEnc <> nil then
      begin
        LDsCol := DatasetDimIndex(LDs.Header, LDsEnc.Values['y'], 0);
      end;

      var LYDsCats := DatasetColStr(LDs.Rows, LDsCol);
      if Length(LYDsCats) > 0 then
      begin
        AFigure.Layout.YAxis.AxisType := cpatCategory;
        AFigure.Layout.YAxis.Categories := LYDsCats;
        LDsHoriz := True;
      end;
    end
    else
    if (LDsXType = '') or (LDsXType = 'category') then
    begin
      var LDsCol := 0;
      if LDsEnc <> nil then
      begin
        LDsCol := DatasetDimIndex(LDs.Header, LDsEnc.Values['x'], 0);
      end;

      LCats := DatasetColStr(LDs.Rows, LDsCol);
      if Length(LCats) > 0 then
      begin
        AFigure.Layout.XAxis.AxisType := cpatCategory;
        AFigure.Layout.XAxis.Categories := LCats;
      end;
    end;
  end;

  // xAxis 가 category 인데 명시 범주도 dataset 도 없으면 → 첫 시리즈의 [라벨, 값] 쌍에서 범주 추출
  if Length(LCats) = 0 then
  begin
    var LXAxisVal := ARoot.Values['xAxis'];
    var LXObj: TJsonObject := nil;
    if LXAxisVal.Typ = jdtArray then
    begin
      if LXAxisVal.ArrayValue.Count > 0 then
      begin
        LXObj := LXAxisVal.ArrayValue.Values[0].ObjectValue;
      end;
    end
    else
    if JIsObj(LXAxisVal) then
    begin
      LXObj := LXAxisVal.ObjectValue;
    end;

    { 주의: 첫 원소는 <b>nil 만</b> 본다 — 배열 원소 타입이 이미 객체라 갈래 검사는 필요 없다. }
    if (LXObj <> nil) and (JStrOrDef(LXObj, 'type', '') = 'category')
      and (LSeriesItems[0] <> nil) then
    begin
      LCats := EChartsPairLabels(JArrOrNil(LSeriesItems[0], 'data'));
      if Length(LCats) > 0 then
      begin
        AFigure.Layout.XAxis.AxisType := cpatCategory;
        AFigure.Layout.XAxis.Categories := LCats;
      end;
    end;
  end;

  // yAxis type (log 등) — obj 또는 [obj]
  var LYAxis := ARoot.Values['yAxis'];
  var LYObj: TJsonObject := nil;
  if LYAxis.Typ = jdtArray then
  begin
    if LYAxis.ArrayValue.Count > 0 then
    begin
      LYObj := LYAxis.ArrayValue.Values[0].ObjectValue;
    end;
  end
  else
  if JIsObj(LYAxis) then
  begin
    LYObj := LYAxis.ObjectValue;
  end;

  if (LYObj <> nil) and (JStrOrDef(LYObj, 'type', '') = 'log') then
  begin
    AFigure.Layout.YAxis.AxisType := cpatLog;
  end;

  // 좌측 yAxis 이름/범위(name/max/min) + minor 격자
  if LYObj <> nil then
  begin
    ApplyEChartsAxisStyle(AFigure.Layout.YAxis, LYObj);
    ApplyEChartsAxisBounds(AFigure.Layout.YAxis, LYObj);
  end;

  // xAxis 이름 + minor 격자
  var LXMainRaw := ARoot.Values['xAxis'];
  var LXMainObj: TJsonObject := nil;
  if LXMainRaw.Typ = jdtArray then
  begin
    if LXMainRaw.ArrayValue.Count > 0 then
    begin
      LXMainObj := LXMainRaw.ArrayValue.Values[0].ObjectValue;
    end;
  end
  else
  if JIsObj(LXMainRaw) then
  begin
    LXMainObj := LXMainRaw.ObjectValue;
  end;

  ApplyEChartsAxisStyle(AFigure.Layout.XAxis, LXMainObj);

  // xAxis 범위(max/min) — yAxis 와 동일 규약(값축에 명시 범위 지정 시 autorange 대신 사용).
  ApplyEChartsAxisBounds(AFigure.Layout.XAxis, LXMainObj);

  // 양축 모두 show:false → 축 전체 숨김(flame graph 등 cartesian 무축 차트).
  if (LXMainObj <> nil) and (LYObj <> nil)
    and (not JBoolOrDef(LXMainObj, 'show', True))
    and (not JBoolOrDef(LYObj, 'show', True)) then
  begin
    AFigure.Layout.ShowAxes := False;
  end;

  // splitArea — 교대 세로 배경 밴드(xAxis.splitArea.show).
  if (LXMainObj <> nil) and (JIsObj(LXMainObj.Values['splitArea'])) then
  begin
    AFigure.Layout.SplitArea := JBoolOrDef(JObjOrNil(LXMainObj, 'splitArea'), 'show', False);
  end;

  // 두 번째 yAxis(우측) — 이름/반전(inverse)/범위. 시리즈가 yAxisIndex 로 선택.
  if (LYAxis.Typ = jdtArray) and (LYAxis.ArrayValue.Count >= 2)
    and (JIsObj(LYAxis.ArrayValue.Values[1])) then
  begin
    var LYObj2 := LYAxis.ArrayValue.Values[1].ObjectValue;
    AFigure.Layout.YAxisRight.Title := JStrOrDef(LYObj2, 'name', '');
    AFigure.Layout.YAxisRight.Inverse := JBoolOrDef(LYObj2, 'inverse', False);
    if JStrOrDef(LYObj2, 'type', '') = 'log' then
    begin
      AFigure.Layout.YAxisRight.AxisType := cpatLog;
    end;

    ApplyEChartsAxisBounds(AFigure.Layout.YAxisRight, LYObj2);
  end;

  ParseEChartsDataZoom(AFigure, ARoot);

  // toolbox.feature → 툴 아이콘 이름 목록(dataZoom/restore/saveAsImage/dataView/magicType)
  if JIsObj(ARoot.Values['toolbox']) then
  begin
    var LTbObj := JObjOrNil(ARoot, 'toolbox');
    if JIsObj(LTbObj.Values['feature']) then
    begin
      var LFeat := JObjOrNil(LTbObj, 'feature');
      var LTools: TArray<string> := nil;
      { 주의: System.Json 의 객체 열거는 <b>이름 색인</b>이다 — TJSONPair 열거자가 없다. }
      for var K := 0 to LFeat.Count - 1 do
      begin
        LTools := LTools + [LFeat.Names[K]];
      end;

      AFigure.Layout.ToolboxTools := LTools;
    end;
  end;

  // tooltip.trigger='axis' 또는 axisPointer 명시 → hover 크로스헤어 + X축 라벨 활성(상호작용 전용)
  if JIsObj(ARoot.Values['tooltip']) then
  begin
    var LTtObj := JObjOrNil(ARoot, 'tooltip');
    if (JStrOrDef(LTtObj, 'trigger', '') = 'axis') or (JIsObj(LTtObj.Values['axisPointer'])) then
    begin
      AFigure.Layout.AxisPointer := True;
    end;

    // axisPointer.type='shadow' → 범주 너비 회색 밴드(선 대신). bar 시리즈면 기본 shadow.
    var LApShadow := False;
    if JIsObj(LTtObj.Values['axisPointer']) then
    begin
      LApShadow := JStrOrDef(JObjOrNil(LTtObj, 'axisPointer'), 'type', '') = 'shadow';
    end;

    if not LApShadow then
    begin
      // 시리즈에 bar 가 있으면 ECharts 기본 axisPointer 는 shadow.
      if ARoot.Values['series'].Typ = jdtArray then
      begin
        for var LSv in JArrOrNil(ARoot, 'series') do
        begin
          if (JIsObj(LSv)) and (LowerCase(JStrOrDef(LSv.ObjectValue, 'type', '')) = 'bar') then
          begin
            LApShadow := True;
            Break;
          end;
        end;
      end;
    end;

    if LApShadow and AFigure.Layout.AxisPointer then
    begin
      AFigure.Layout.AxisPointerShadow := True;
    end;
  end;

  // yAxis type 'category' + xAxis 범주 없음 → 가로 막대(bar). dataset 이 Y 범주를 정했으면 이미 가로다.
  var LHorizBar := LDsHoriz;
  if (LYObj <> nil) and (JStrOrDef(LYObj, 'type', '') = 'category') and (Length(LCats) = 0) then
  begin
    var LYCats := ReadStrArray(JArrOrNil(LYObj, 'data'));
    if Length(LYCats) > 0 then
    begin
      AFigure.Layout.YAxis.AxisType := cpatCategory;
      AFigure.Layout.YAxis.Categories := LYCats;
      LHorizBar := True;
    end;
  end;

  // yAxis.data 만 있고(type 미지정) 아직 category 아니면 → 범주 라벨 축(custom timeline 등).
  // LHorizBar 는 건드리지 않는다(가로 막대 판정과 분리 — custom/산점 등의 Y 범주 라벨용).
  if (LYObj <> nil) and (AFigure.Layout.YAxis.AxisType <> cpatCategory)
    and (LYObj.Values['data'].Typ = jdtArray) then
  begin
    var LYDataCats := ReadStrArray(JArrOrNil(LYObj, 'data'));
    if Length(LYDataCats) > 0 then
    begin
      AFigure.Layout.YAxis.AxisType := cpatCategory;
      AFigure.Layout.YAxis.Categories := LYDataCats;
    end;
  end;

  // xAxis type 'time' → 날짜 축(값은 TDateTime). 범주(data)가 없을 때만
  if Length(LCats) = 0 then
  begin
    var LXAxis := ARoot.Values['xAxis'];
    var LXObj: TJsonObject := nil;
    if LXAxis.Typ = jdtArray then
    begin
      if LXAxis.ArrayValue.Count > 0 then
      begin
        LXObj := LXAxis.ArrayValue.Values[0].ObjectValue;
      end;
    end
    else
    if JIsObj(LXAxis) then
    begin
      LXObj := LXAxis.ObjectValue;
    end;

    if (LXObj <> nil) and (JStrOrDef(LXObj, 'type', '') = 'time') then
    begin
      AFigure.Layout.XAxis.AxisType := cpatDate;
      // 날짜 축은 TDateTime 을 받는다 — ECharts 의 epoch 밀리초·날짜 문자열을 바꿔 둔다.
      for var LTimeSeries in LSeriesItems do
      begin
        EChartsTimeToDateTime(JArrOrNil(LTimeSeries, 'data'));
      end;
    end;
  end;

  AFigure.Layout.ShowLegend := True;
  // 차트 배경(root backgroundColor) → PaperColor. 파이프라인이 전체를 이 색으로 Clear.
  if ARoot.Values['backgroundColor'].Typ = jdtString then
  begin
    AFigure.Layout.PaperColor := CPParseColor(ARoot.Values['backgroundColor'].Value, AFigure.Layout.PaperColor);
  end;

  // 로드 애니메이션(라인/영역 왼→오 reveal) — 기본 off, 차트가 "animation":true 로 명시할 때만 켠다.
  AFigure.Layout.Animation := JBoolOrDef(ARoot, 'animation', False);
  // 클릭으로 점 추가(펜) 모드 — root drawMode:true.
  AFigure.Layout.DrawMode := JBoolOrDef(ARoot, 'drawMode', False);

  // 데이터 점 드래그 모드 — root draggable:true.
  AFigure.Layout.Draggable := JBoolOrDef(ARoot, 'draggable', False);

  // graphic 컴포넌트(임의 위치 텍스트/리본)
  if ARoot.Values['graphic'].Typ <> jdtNone then
  begin
    ParseEChartsGraphic(AFigure, ARoot);
  end;
  // legend:{show:false} 면 범례 숨김.
  if (JIsObj(ARoot.Values['legend']))
    and not JBoolOrDef(JObjOrNil(ARoot, 'legend'), 'show', True) then
  begin
    AFigure.Layout.ShowLegend := False;
  end;

  // legend 방향(orient)·위치(top/bottom, left/right) 파싱.
  if JIsObj(ARoot.Values['legend']) then
  begin
    var LLeg := JObjOrNil(ARoot, 'legend');
    if SameText(JStrOrDef(LLeg, 'orient', ''), 'vertical') then
    begin
      AFigure.Layout.LegendOrientation := cploVertical;
    end
    else
    begin
      AFigure.Layout.LegendOrientation := cploHorizontal;
    end;

    var LLegBottom := SameText(JStrOrDef(LLeg, 'top', ''), 'bottom') or (LLeg.Values['bottom'].Typ <> jdtNone);
    var LLegRight := SameText(JStrOrDef(LLeg, 'left', ''), 'right') or SameText(JStrOrDef(LLeg, 'right', ''), '0');
    if LLegBottom then
    begin
      if LLegRight then
      begin
        AFigure.Layout.LegendPosition := cplpBottomRight;
      end
      else
      begin
        AFigure.Layout.LegendPosition := cplpBottomLeft;
      end;
    end
    else
    begin
      if LLegRight then
      begin
        AFigure.Layout.LegendPosition := cplpTopRight;
      end
      else
      begin
        AFigure.Layout.LegendPosition := cplpTopLeft;
      end;
    end;
  end;

  // 극좌표(polar) 여부 — root 에 polar/angleAxis/radiusAxis 가 있으면 활성
  var LPolarRoot := (ARoot.Values['polar'].Typ <> jdtNone) or (ARoot.Values['angleAxis'].Typ <> jdtNone)
    or (ARoot.Values['radiusAxis'].Typ <> jdtNone);
  if LPolarRoot then
  begin
    AFigure.Layout.ShowAxes := False;   // polar 렌더러가 방사 격자 자체 렌더
  end;

  // geo 컴포넌트(베이스 맵) — coordinateSystem='geo' 산점/라인 오버레이용
  var LGeoMapTrace: TChartTrace := nil;
  var LGeoComp := ARoot.Values['geo'];
  if (JIsObj(LGeoComp)) and Assigned(GCPGeoJsonResolver) then
  begin
    var LGeoMapName := JStrOrDef(LGeoComp.ObjectValue, 'map', '');
    if LGeoMapName <> '' then
    begin
      var LGeoJson := GCPGeoJsonResolver(LGeoMapName);
      if LGeoJson <> '' then
      begin
        LGeoMapTrace := AFigure.AddMap(LGeoJson, nil, nil, 'Viridis');
      end;
    end;
  end;

  // 시리즈 패밀리 핸들러가 공유하는 컨텍스트(누적기·전이 상태 보유)
  var LCtx := TChartEChartsContext.Create(AFigure, ARoot);
  LCtx.Categories := LCats;
  LCtx.Dataset := LDs;
  LCtx.Horizontal := LHorizBar;
  LCtx.GeoMapTrace := LGeoMapTrace;   // geo/map/lines 공유 트레이스 — 유닛 경계를 넘어 Context 로 브리지
  var LPolarStacks := TDictionary<string, TArray<Double>>.Create;   // 스택명 → 카테고리별 누적 반지름
  var LBar3DStacks := TDictionary<string, TArray<TArray<Double>>>.Create;   // bar3D 스택명 → 셀별 누적 바닥높이
  var LPolarColor := 0;
  var LPolarBarTraces := TList<TChartTrace>.Create;   // 후처리(공유 반경최대·축장식 primary)용

  // visualMap piecewise(dim0) → X 구간 색 밴드(대상 시리즈)
  var LXBandSeriesIdx: Integer;
  var LXBands := ParseVisualMapXBands(ARoot, LXBandSeriesIdx);
  // visualMap piecewise 우측 범례(있으면)
  AFigure.Layout.VisualMapPieces := ParseVisualMapLegend(ARoot);

  // grid3D.viewControl.projection = 'orthographic' → 3D 씬 정사영 투영.
  var LGrid3DVal := ARoot.Values['grid3D'];
  if JIsObj(LGrid3DVal) then
  begin
    var LViewCtrl := LGrid3DVal.ObjectValue.Values['viewControl'];
    if (JIsObj(LViewCtrl))
      and SameText(JStrOrDef(LViewCtrl.ObjectValue, 'projection', ''), 'orthographic') then
    begin
      var LSceneSpec := AFigure.Layout.Scene3D;
      LSceneSpec.Camera.Orthographic := True;
      AFigure.Layout.Scene3D := LSceneSpec;
    end;
  end;

  try
    // 수집(pie/scatter 는 즉시 처리)
    for var Si := 0 to High(LSeriesItems) do
    begin
      var LS := LSeriesItems[Si];

      // functionPlot — JS 식(x)/easing 을 구간 평가해 라인 데이터 생성(정적 data 대신).
      if JIsObj(LS.Values['functionPlot']) then
      begin
        var LFX: TArray<Double>;
        var LFY: TArray<Double>;
        if EvalFunctionPlotObj(JObjOrNil(LS, 'functionPlot'), LFX, LFY) then
        begin
          var LTF := AFigure.AddScatter(LFX, LFY, JStrOrDef(LS, 'name', ''));
          LTF.Mode := cptmLines;
          LTF.Line.Color := CPColorwayAt(Si);
          Continue;
        end;
      end;

      var LDataArr := JArrOrNil(LS, 'data');
      var LRec := ParseCommonSeries(LS, Si);

      // visualMap piecewise(dim0) → 이 시리즈에 X 구간 색 밴드 부여
      LRec.XBands := nil;
      if (Length(LXBands) > 0) and (Si = LXBandSeriesIdx) then
      begin
        LRec.XBands := LXBands;
      end;

      // visualMap(dim 미지정/1) → Y 값 기반 포인트별 선 색(라인/영역). X-밴드가 아닐 때만.
      LRec.SegColors := nil;
      if (Length(LRec.XBands) = 0) and (ARoot.Values['visualMap'].Typ <> jdtNone)
        and ((LRec.SType = 'line') or (LRec.IsArea)) and (LDataArr <> nil) then
      begin
        LRec.SegColors := ParseVisualMapColors(ARoot, LDataArr, EChartsNumData(LDataArr));
      end;

      // yAxis 범주 라인/영역 → 가로 방향(X=값, Y=범주 인덱스)
      LRec.Horizontal := LHorizBar;

      var LTy := LowerCase(LRec.SType);

      // dataset 열 매핑 — series 에 data 가 없고 dataset.source 가 있으면 열에서 유도
      var LDsY: TArray<Double>;
      var LDsX: TArray<Double>;
      var LDsUse := (LDataArr = nil) and (Length(LDs.Rows) > 0);
      if LDsUse then
      begin
        var LEncObj: TJsonObject := nil;
        if JIsObj(LS.Values['encode']) then
        begin
          LEncObj := JObjOrNil(LS, 'encode');
        end;

        if LTy = 'pie' then
        begin
          var LNameCol := 0;
          var LValCol := LCtx.DsSeriesN + 1;
          if LEncObj <> nil then
          begin
            LNameCol := DatasetDimIndex(LDs.Header, LEncObj.Values['itemName'], LNameCol);
            LValCol := DatasetDimIndex(LDs.Header, LEncObj.Values['value'], LValCol);
          end;

          AFigure.AddPie(DatasetColNum(LDs.Rows, LValCol), DatasetColStr(LDs.Rows, LNameCol)).Name := LRec.Name;
          Inc(LCtx.DsSeriesN);
          Continue;   // pie dataset 처리 완료
        end;

        // 값 열 — 가로(Y 가 범주)면 encode.x, 아니면 encode.y. X 열은 산점용(숫자 열이 아니면 순번).
        var LYCol := LCtx.DsSeriesN + 1;
        var LXCol := 0;
        if LEncObj <> nil then
        begin
          if LHorizBar then
          begin
            LYCol := DatasetDimIndex(LDs.Header, LEncObj.Values['x'], LYCol);
          end
          else
          begin
            LYCol := DatasetDimIndex(LDs.Header, LEncObj.Values['y'], LYCol);
            LXCol := DatasetDimIndex(LDs.Header, LEncObj.Values['x'], LXCol);
          end;
        end;

        LDsY := DatasetColNum(LDs.Rows, LYCol);
        LDsX := DatasetColNum(LDs.Rows, LXCol);
        var LXNumeric := False;
        for var LXv in LDsX do
        begin
          if not IsNan(LXv) then
          begin
            LXNumeric := True;
            Break;
          end;
        end;

        if not LXNumeric then
        begin
          for var K := 0 to High(LDsX) do
          begin
            LDsX[K] := K;
          end;
        end;

        Inc(LCtx.DsSeriesN);
      end;

      // 핸들러가 참조할 전이 상태(dataset 유도 Y)
      LCtx.DsUse := LDsUse;
      LCtx.DsY := LDsY;
      LCtx.DsX := LDsX;

      // markLine(기준선) — 시리즈 통계/고정값. 스칼라·[x,y] 모두 지원
      if LS.Values['markLine'].Typ <> jdtNone then
      begin
        var LMLVals: TArray<Double>;
        if EChartsIsPairData(LDataArr) then
        begin
          var LMLX: TArray<Double>;
          EChartsScatterData(LDataArr, LMLX, LMLVals);
        end
        else
        begin
          LMLVals := EChartsNumData(LDataArr);
        end;

        ParseEChartsMarkLine(AFigure, LS, LMLVals, LRec.Color, LCats);
      end;

      // markPoint(표시점) — max/min/명시 좌표에 핀 마커 + 값 라벨
      if LS.Values['markPoint'].Typ <> jdtNone then
      begin
        var LMPVals: TArray<Double>;
        var LMPX: TArray<Double>;
        if EChartsIsPairData(LDataArr) then
        begin
          EChartsScatterData(LDataArr, LMPX, LMPVals);
        end
        else
        begin
          LMPVals := EChartsNumData(LDataArr);
        end;

        ParseEChartsMarkPoint(AFigure, LS, LMPVals, LRec.Color, LMPX, LCats);
      end;

      // markArea(표시영역) — xAxis 구간 음영 + 라벨
      if LS.Values['markArea'].Typ <> jdtNone then
      begin
        ParseEChartsMarkArea(AFigure, LS, LCats);
      end;

      var LCoordSys := LowerCase(JStrOrDef(LS, 'coordinateSystem', ''));

      // matrix 좌표계 → 라벨 히트맵 근사(data [[xLabel,yLabel,value]])
      if (LCoordSys = 'matrix') and (JIsObj(ARoot.Values['matrix'])) then
      begin
        var LMx := JObjOrNil(ARoot, 'matrix');
        var LMxX: TArray<string>;
        var LMxY: TArray<string>;
        var LCoverX := TDictionary<string, TArray<Integer>>.Create;
        var LCoverY := TDictionary<string, TArray<Integer>>.Create;
        try
          // x/y 축 data 를 리프로 평탄화(계층형 {value,children} 지원). 비리프 라벨은 하위 리프 커버.
          if JIsObj(LMx.Values['x']) then
          begin
            FlattenMatrixDim(JArrOrNil(LMx, 'x.data'), LMxX, LCoverX);
          end;

          if JIsObj(LMx.Values['y']) then
          begin
            FlattenMatrixDim(JArrOrNil(LMx, 'y.data'), LMxY, LCoverY);
          end;

          if (Length(LMxX) > 0) and (Length(LMxY) > 0) and (LDataArr <> nil) then
          begin
            AFigure.Layout.XAxis.AxisType := cpatCategory;
            AFigure.Layout.XAxis.Categories := LMxX;
            AFigure.Layout.YAxis.AxisType := cpatCategory;
            AFigure.Layout.YAxis.Categories := LMxY;

            var LMz: TArray<TArray<Double>>;
            SetLength(LMz, Length(LMxY), Length(LMxX));
            // NaN 초기화 — 미지정 셀을 값 0(→ 색상 최소)과 구분(heatmap 이 빈 셀로 처리).
            for var Ry := 0 to Length(LMxY) - 1 do
            begin
              for var Cx := 0 to Length(LMxX) - 1 do
              begin
                LMz[Ry][Cx] := NaN;
              end;
            end;

            for var R := 0 to LDataArr.Count - 1 do
            begin
              if (LDataArr.Values[R].Typ = jdtArray) and (LDataArr.Values[R].ArrayValue.Count >= 3) then
              begin
                var LMt := LDataArr.Values[R].ArrayValue;
                var LXCols: TArray<Integer>;
                var LYRows: TArray<Integer>;
                // 리프/비리프 라벨 모두 커버 인덱스로 확장(비리프 = 하위 리프 전체).
                if LCoverX.TryGetValue(LMt.Values[0].Value, LXCols) and LCoverY.TryGetValue(LMt.Values[1].Value, LYRows)
                  and (LMt.Values[2].Typ in CP_JSON_NUMERIC) then
                begin
                  var LMVal := LMt.Values[2].FloatValue;
                  for var Cx in LXCols do
                  begin
                    for var Ry in LYRows do
                    begin
                      LMz[Ry][Cx] := LMVal;
                    end;
                  end;
                end;
              end;
            end;

            AFigure.AddHeatmap(LMz, 'Viridis', LRec.Name);
          end;
        finally
          LCoverX.Free;
          LCoverY.Free;
        end;

        Continue;
      end;

      // geo 좌표 산점 → 베이스 맵에 오버레이(동일 투영)
      if (LCoordSys = 'geo') and ((LTy = 'scatter') or (LTy = 'effectscatter'))
        and (LCtx.GeoMapTrace <> nil) and EChartsIsPairData(LDataArr) then
      begin
        LCtx.GeoMapTrace.Geo.PtLon := EChartsScatterCol(LDataArr, 0);
        LCtx.GeoMapTrace.Geo.PtLat := EChartsScatterCol(LDataArr, 1);
        LCtx.GeoMapTrace.Geo.PtVal := EChartsScatterCol(LDataArr, 2);
        Continue;
      end;

      // geo 좌표 선(비행경로) → 베이스 맵에 선분 오버레이
      if (LTy = 'lines') and (LCtx.GeoMapTrace <> nil) and (LDataArr <> nil) then
      begin
        // 세그먼트 수 상한(경로별 점수-1 합)으로 선할당 후 인덱스 기록 — 루프 내 배열
        // 연결(+4요소)은 세그먼트 수 제곱의 복사 비용(버스노선 수천 세그먼트에서 체감).
        var LSegCap := 0;
        for var R := 0 to LDataArr.Count - 1 do
        begin
          if JIsObj(LDataArr.Values[R]) then
          begin
            var LC := LDataArr.Values[R].ObjectValue.Values['coords'];
            if (LC.Typ = jdtArray) and (LC.ArrayValue.Count >= 2) then
            begin
              Inc(LSegCap, LC.ArrayValue.Count - 1);
            end;
          end;
        end;

        var LFlat: TArray<Double>;
        SetLength(LFlat, LSegCap * 4);
        var LFn := 0;
        for var R := 0 to LDataArr.Count - 1 do
        begin
          if not (JIsObj(LDataArr.Values[R])) then
          begin
            Continue;
          end;

          var LCoords := JArrOrNil(LDataArr.Values[R].ObjectValue, 'coords');
          if (LCoords <> nil) and (LCoords.Count >= 2) then
          begin
            for var P := 0 to LCoords.Count - 2 do
            begin
              if (LCoords.Values[P].Typ = jdtArray) and (LCoords.Values[P + 1].Typ = jdtArray) then
              begin
                var LP1 := LCoords.Values[P].ArrayValue;
                var LP2 := LCoords.Values[P + 1].ArrayValue;
                if (LP1.Count >= 2) and (LP2.Count >= 2)
                  and (LP1.Values[0].Typ in CP_JSON_NUMERIC) and (LP1.Values[1].Typ in CP_JSON_NUMERIC)
                  and (LP2.Values[0].Typ in CP_JSON_NUMERIC) and (LP2.Values[1].Typ in CP_JSON_NUMERIC) then
                begin
                  LFlat[LFn] := LP1.Values[0].FloatValue;
                  LFlat[LFn + 1] := LP1.Values[1].FloatValue;
                  LFlat[LFn + 2] := LP2.Values[0].FloatValue;
                  LFlat[LFn + 3] := LP2.Values[1].FloatValue;
                  Inc(LFn, 4);
                end;
              end;
            end;
          end;
        end;

        SetLength(LFlat, LFn);
        LCtx.GeoMapTrace.Geo.Lines := LFlat;
        Continue;
      end;

      var LIsPolar := LPolarRoot or (LCoordSys = 'polar');

      if ((LTy = 'line') or (LTy = 'scatter')) and LIsPolar and EChartsIsPairData(LDataArr) then
      begin
        // 극좌표 라인 — data [radius, angle°] → AddPolar(각도, 반지름)
        var LPR: TArray<Double>;    // dim0 = radius
        var LPTh: TArray<Double>;   // dim1 = angle
        EChartsScatterData(LDataArr, LPR, LPTh);
        var LTP := AFigure.AddPolar(LPTh, LPR, LRec.Name);
        LTP.Line.Color := LRec.Color;
        // 마커 표시(symbol:'none' 이 아니면). 채움은 하지 않음(라인 전용).
        if LRec.ShowSymbol and (LRec.SymbolShape <> cpssNone) then
        begin
          LTP.Mode := cptmLinesMarkers;
          if LRec.HasSymbolSize then
          begin
            LTP.Marker.Size := LRec.SymbolSize;
          end;
        end;

        Continue;
      end;

      // 극좌표 막대 — 각도축 카테고리마다 방사 막대(좌표계 변형, Cartesian 핸들러보다 먼저 처리)
      if ((LTy = 'bar') or (LTy = 'pictorialbar'))
        and (LowerCase(JStrOrDef(LS, 'coordinateSystem', '')) = 'polar') then
      begin
        // polar bar — 각도축 카테고리마다 방사 막대. 스택명별 누적.
        var LPBVals := EChartsNumData(LDataArr);
        var LStackName := JStrOrDef(LS, 'stack', '__nostack' + IntToStr(Si));
        var LPBBaseArr: TArray<Double>;
        if not LPolarStacks.TryGetValue(LStackName, LPBBaseArr) then
        begin
          LPBBaseArr := nil;
        end;

        SetLength(LPBBaseArr, Max(Length(LPBBaseArr), Length(LPBVals)));

        var LPBAng: TArray<Double>;
        var LPBTop: TArray<Double>;
        var LPBBase: TArray<Double>;
        SetLength(LPBAng, Length(LPBVals));
        SetLength(LPBTop, Length(LPBVals));
        SetLength(LPBBase, Length(LPBVals));
        var LPBn := 0;
        for var K := 0 to High(LPBVals) do
        begin
          if IsNan(LPBVals[K]) then
          begin
            Continue;
          end;

          LPBAng[LPBn] := K;
          LPBBase[LPBn] := LPBBaseArr[K];
          LPBTop[LPBn] := LPBBaseArr[K] + LPBVals[K];
          Inc(LPBn);
          LPBBaseArr[K] := LPBBaseArr[K] + LPBVals[K];
        end;

        SetLength(LPBAng, LPBn);
        SetLength(LPBTop, LPBn);
        SetLength(LPBBase, LPBn);

        LPolarStacks.AddOrSetValue(LStackName, LPBBaseArr);

        // itemStyle.color 'transparent' → 알파 0(스페이서, 렌더 스킵)
        var LPBColor := CPColorwayAt(LPolarColor);
        var LIS := LS.Values['itemStyle'];
        if (JIsObj(LIS)) and SameText(JStrOrDef(LIS.ObjectValue, 'color', ''), 'transparent') then
        begin
          LPBColor := SCArgb(0);
        end
        else
        begin
          Inc(LPolarColor);
        end;

        var LPBTr := AFigure.AddPolarBar(LPBAng, LPBTop, LPBBase, LPBColor, LRec.Name);
        LPolarBarTraces.Add(LPBTr);
        // angleAxis.data → Headers(둘레 카테고리 라벨용)
        if JIsObj(ARoot.Values['angleAxis']) then
        begin
          var LAngData := JValOf(ARoot, 'angleAxis.data');
          if LAngData.Typ = jdtArray then
          begin
            LPBTr.Headers := ReadStrArray(LAngData.ArrayValue);
          end;
        end;

        Continue;
      end;

      // 등록된 패밀리(Cartesian: line/area/bar/pictorialBar/scatter/candlestick, Hierarchy: pie/funnel/
      // treemap/sunburst/tree, Polar: gauge/radar, Stat: boxplot/heatmap) → 레지스트리 디스패치.
      // 레지스트리에 없는 타입(effectscatter/custom/themeriver 등)은 아래 인라인 분기로 폴스루하고,
      // 그마저 안 맞으면 최종 catch-all(line 폴백)로 떨어진다 — 의도된 하이브리드 구조(동작 무변경).
      var LHandler := TChartEChartsRegistry.FindSeries(LTy);
      if Assigned(LHandler) then
      begin
        LHandler(LCtx, LS, LRec, Si);
        Continue;
      end;

      if LTy = 'effectscatter' then
      begin
        var LSX: TArray<Double>;
        var LSY: TArray<Double>;
        EChartsScatterData(LDataArr, LSX, LSY);
        AFigure.AddEffectScatter(LSX, LSY, LRec.Name).Marker.Color := LRec.Color;
      end
      else
      if ((LTy = 'scatter3d') or (LTy = 'line3d')) and (LCoordSys <> 'geo3d') then
      begin
        // ECharts-GL scatter3D/line3D — data=[[x,y,z(,size)],...]. 4번째 값 있으면 버블.
        var L3X := EChartsScatterCol(LDataArr, 0);
        var L3Y := EChartsScatterCol(LDataArr, 1);
        var L3Z := EChartsScatterCol(LDataArr, 2);
        // series.data 없고 dataset 있으면 열 매핑(encode.x/y/z, 기본 0/1/2)으로 좌표 구성.
        if (Length(L3X) = 0) and (Length(LDs.Rows) > 0) then
        begin
          var L3DsEnc: TJsonObject := nil;
          if JIsObj(LS.Values['encode']) then
          begin
            L3DsEnc := JObjOrNil(LS, 'encode');
          end;

          L3X := DatasetColNum(LDs.Rows, EChartsEncodeCol(LDs, L3DsEnc, 'x', 0));
          L3Y := DatasetColNum(LDs.Rows, EChartsEncodeCol(LDs, L3DsEnc, 'y', 1));
          L3Z := DatasetColNum(LDs.Rows, EChartsEncodeCol(LDs, L3DsEnc, 'z', 2));
        end;

        if LTy = 'line3d' then
        begin
          AFigure.AddLine3D(L3X, L3Y, L3Z, LRec.Name).Line.Color := LRec.Color;
        end
        else
        begin
          // visualMap 있으면 포인트별 색(무지개) — 있을 땐 4번째 값을 버블 크기로 쓰지 않는다.
          var L3HasVM := ARoot.Values['visualMap'].Typ <> jdtNone;
          var L3S := EChartsScatterCol(LDataArr, 3);
          var L3Tr: TChartTrace;
          if (not L3HasVM) and (Length(L3S) = Length(L3X)) and (Length(L3S) > 0) then
          begin
            L3Tr := AFigure.AddBubble3D(L3X, L3Y, L3Z, L3S, LRec.Name);
          end
          else
          begin
            L3Tr := AFigure.AddScatter3D(L3X, L3Y, L3Z, LRec.Name);
          end;

          L3Tr.Marker.Color := LRec.Color;
          // 고정 symbolSize 숫자 → 균일 크기.
          if LS.Values['symbolSize'].Typ in CP_JSON_NUMERIC then
          begin
            L3Tr.Marker.Size := LS.Values['symbolSize'].FloatValue;
          end;

          if L3HasVM then
          begin
            // visualMap.dimension(기본 fallback=z) → colorscale 점별 색.
            L3Tr.Marker.ColorArray := ParseVisualMapColors(ARoot, LDataArr, L3Z);
            // 두 번째 visualMap(inRange.symbolSize) → 포인트별 크기(symbolSize 차원 매핑).
            var L3Sizes := ParseVisualMapSizes(ARoot, LDataArr, L3Z);
            if Length(L3Sizes) > 0 then
            begin
              L3Tr.Marker.SizeArray := L3Sizes;
            end;
          end;
        end;
      end
      else
      if (LTy = 'bar3d') and (LCoordSys = 'geo3d') then
      begin
        // ECharts-GL bar3D on geo3D — GeoJSON 지도 위 지역/좌표별 값 막대.
        var LGB3Geo := ResolveGeo3DJson(LS, ARoot);
        if LGB3Geo <> '' then
        begin
          BuildGeo3DBar(AFigure, LGB3Geo, LDataArr);
        end;
      end
      else
      if (LTy = 'scatter3d') and (LCoordSys = 'geo3d') then
      begin
        // ECharts-GL scatter3D on geo3D — GeoJSON 지도 위 도시/지역별 3D 점.
        var LGS3Geo := ResolveGeo3DJson(LS, ARoot);
        if LGS3Geo <> '' then
        begin
          BuildGeo3DScatter(AFigure, LGS3Geo, LDataArr, LRec.Color);
        end;
      end
      else
      if (LTy = 'lines3d') and (LCoordSys = 'geo3d') then
      begin
        // ECharts-GL lines3D on geo3D — GeoJSON 지도 위 도시 간 이동선(아크).
        var LGL3Geo := ResolveGeo3DJson(LS, ARoot);
        if LGL3Geo <> '' then
        begin
          BuildGeo3DLines(AFigure, LGL3Geo, LDataArr, LRec.Color);
        end;
      end
      else
      if (LTy = 'surface') or (LTy = 'bar3d') then
      begin
        // ECharts-GL surface/bar3D — data=[[x,y,z],...] → 유니크 x/y 격자 재구성.
        var L3Z: TArray<TArray<Double>>;
        var L3GX: TArray<Double>;
        var L3GY: TArray<Double>;
        BuildXYZGrid(LDataArr, L3Z, L3GX, L3GY);
        // 포인트 객체형({value:[x,y,z],itemStyle:{color}}) — BuildXYZGrid 는 배열만 파싱하므로
        // L3Z 가 비면 색 그리드 빌더로 재시도(이미지→막대 per-cell 색 포함). 색 유무=LHasCellColor.
        var LHasCellColor := False;
        var LCellColors: TArray<TArray<TChartColor>>;
        if Length(L3Z) = 0 then
        begin
          LHasCellColor := BuildXYZColorGrid(LDataArr, L3Z, LCellColors, L3GX, L3GY);
        end;

        // series.data 없고 dataset 있으면 열 매핑(encode.x/y/z, 기본 0/1/2)으로 격자 구성.
        if (Length(L3Z) = 0) and (Length(LDs.Rows) > 0) then
        begin
          var LDsEnc: TJsonObject := nil;
          if JIsObj(LS.Values['encode']) then
          begin
            LDsEnc := JObjOrNil(LS, 'encode');
          end;

          BuildXYZGridFromDataset(LDs, LDsEnc, L3Z, L3GX, L3GY);
        end;

        if Length(L3Z) > 0 then
        begin
          var L3Cs := 'Viridis';
          if ARoot.Values['visualMap'].Typ <> jdtNone then
          begin
            L3Cs := 'Jet';
          end;

          if LTy = 'bar3d' then
          begin
            var LBar3DTr: TChartTrace;
            if LRec.Stack <> '' then
            begin
              // Stacked Bar3D — 시리즈별 단색 층을 (x,y)별 바닥 누적 위에 쌓는다.
              var LStkBase: TArray<TArray<Double>>;
              if not LBar3DStacks.TryGetValue(LRec.Stack, LStkBase) then
              begin
                LStkBase := nil;   // 스택 첫 시리즈 → 바닥 0
              end;

              LBar3DTr := AFigure.AddBar3D(L3Z, LStkBase, LRec.Name);
              LBar3DTr.Fill.Color := LRec.Color;   // 층 단색(colorscale 미설정 → mesh3d 단색 음영)
              // 다음 층 바닥 = 현재 바닥 + 이 시리즈 높이(새 배열, 앨리어싱 회피).
              var LNewBase: TArray<TArray<Double>>;
              SetLength(LNewBase, Length(L3Z));
              for var Rr := 0 to High(L3Z) do
              begin
                SetLength(LNewBase[Rr], Length(L3Z[Rr]));
                for var Cc := 0 to High(L3Z[Rr]) do
                begin
                  var LOldBase := 0.0;
                  if (Rr <= High(LStkBase)) and (Cc <= High(LStkBase[Rr]))
                    and (not IsNan(LStkBase[Rr][Cc])) then
                  begin
                    LOldBase := LStkBase[Rr][Cc];
                  end;

                  var LHgt := L3Z[Rr][Cc];
                  if IsNan(LHgt) then
                  begin
                    LHgt := 0;
                  end;

                  LNewBase[Rr][Cc] := LOldBase + LHgt;
                end;
              end;

              LBar3DStacks.AddOrSetValue(LRec.Stack, LNewBase);
            end
            else
            if LHasCellColor then
            begin
              // 이미지→막대 — 셀별 itemStyle.color 로 개별 채색.
              LBar3DTr := AFigure.AddBar3D(L3Z, LCellColors, LRec.Name);
            end
            else
            begin
              // 비스택 — 값(높이)별 색(mesh3d 가 Colorscale 로 면 색칠).
              LBar3DTr := AFigure.AddBar3D(L3Z, LRec.Name);
              LBar3DTr.Colorscale := L3Cs;
            end;

            // itemStyle.opacity(0..1) → 면 알파(Transparent Bar3D). 스택/비스택 공통, 1=불투명.
            var LBar3DOpacity := 1.0;
            var LBar3DIS := LS.Values['itemStyle'];
            if JIsObj(LBar3DIS) then
            begin
              LBar3DOpacity := JNumOrDef(LBar3DIS.ObjectValue, 'opacity', 1.0);
            end;

            if LBar3DOpacity < 1.0 then
            begin
              var LBar3DA := Round(EnsureRange(LBar3DOpacity, 0, 1) * 255);
              LBar3DTr.Fill.Color := SCArgb((Cardinal(LBar3DA) shl 24)
                or (LBar3DTr.Fill.Color.Value and $00FFFFFF));
            end;
          end
          else
          begin
            AFigure.AddSurface3D(L3Z, L3GX, L3GY, L3Cs, LRec.Name);
          end;
        end;
      end
      else
      if LTy = 'lines3d' then
      begin
        // ECharts-GL lines3D — data=[{coords:[[x,y,z],..]},..]. NaN 구분 line3d 로.
        var LL3X: TArray<Double>;
        var LL3Y: TArray<Double>;
        var LL3Z: TArray<Double>;
        BuildLinesCoords(LDataArr, 3, LL3X, LL3Y, LL3Z);
        if Length(LL3X) > 0 then
        begin
          AFigure.AddLine3D(LL3X, LL3Y, LL3Z, LRec.Name).Line.Color := LRec.Color;
        end;
      end
      else
      if LTy = 'scattergl' then
      begin
        AFigure.AddScatterGL(EChartsScatterCol(LDataArr, 0), EChartsScatterCol(LDataArr, 1),
          LRec.Name).Marker.Color := LRec.Color;
      end
      else
      if LTy = 'linesgl' then
      begin
        // ECharts-GL linesGL — data=[{coords:[[x,y],..]},..]. NaN 구분 linesgl 로.
        var LGX: TArray<Double>;
        var LGY: TArray<Double>;
        var LGZ: TArray<Double>;
        BuildLinesCoords(LDataArr, 2, LGX, LGY, LGZ);
        if Length(LGX) > 0 then
        begin
          AFigure.AddLinesGL(LGX, LGY, LRec.Name).Line.Color := LRec.Color;
        end;
      end
      else
      if LTy = 'graphgl' then
      begin
        // ECharts-GL graphGL — 자체 force-directed 생성(데이터 불요).
        AFigure.AddGraphGL(LRec.Name);
      end
      else
      if LTy = 'map3d' then
      begin
        // ECharts-GL map3D — GeoJSON(인라인/맵이름 리졸버) 지역을 값→높이/색 압출 3D.
        var LM3Geo := JStrOrDef(LS, 'geoJson', '');
        if LM3Geo = '' then
        begin
          LM3Geo := JStrOrDef(ARoot, 'geoJson', '');
        end;

        if (LM3Geo = '') and Assigned(GCPGeoJsonResolver) then
        begin
          var LM3Name := JStrOrDef(LS, 'map', '');
          if LM3Name = '' then
          begin
            var LGeo3D := ARoot.Values['geo3D'];
            if JIsObj(LGeo3D) then
            begin
              LM3Name := JStrOrDef(LGeo3D.ObjectValue, 'map', '');
            end;
          end;

          if LM3Name <> '' then
          begin
            LM3Geo := GCPGeoJsonResolver(LM3Name);
          end;
        end;

        if LM3Geo <> '' then
        begin
          BuildMap3D(AFigure, LM3Geo, LDataArr);
        end;
      end
      else
      if LTy = 'gantt' then
      begin
        // data=[{y(행), start, end, mid?, label?}] 또는 배열 [y,start,end,mid?].
        var LGStart: TArray<Double>;
        var LGEnd: TArray<Double>;
        var LGRow: TArray<Double>;
        var LGMid: TArray<Double>;
        var LGLabel: TArray<string>;
        var LHasMid := False;
        if LDataArr <> nil then
        begin
          SetLength(LGStart, LDataArr.Count);
          SetLength(LGEnd, LDataArr.Count);
          SetLength(LGRow, LDataArr.Count);
          SetLength(LGMid, LDataArr.Count);
          SetLength(LGLabel, LDataArr.Count);
          for var R := 0 to LDataArr.Count - 1 do
          begin
            LGMid[R] := NaN;
            if JIsObj(LDataArr.Values[R]) then
            begin
              var LGo := LDataArr.Values[R].ObjectValue;
              LGRow[R] := JNumOrDef(LGo, 'y', R);
              LGStart[R] := JNumOrDef(LGo, 'start', 0);
              LGEnd[R] := JNumOrDef(LGo, 'end', 0);
              LGLabel[R] := JStrOrDef(LGo, 'label', '');
              if LGo.Values['mid'].Typ in CP_JSON_NUMERIC then
              begin
                LGMid[R] := LGo.Values['mid'].FloatValue;
                LHasMid := True;
              end;
            end
            else
            if LDataArr.Values[R].Typ = jdtArray then
            begin
              var LGa := ReadNumArray(LDataArr.Values[R].ArrayValue);
              if Length(LGa) >= 3 then
              begin
                LGRow[R] := LGa[0];
                LGStart[R] := LGa[1];
                LGEnd[R] := LGa[2];
                if Length(LGa) >= 4 then
                begin
                  LGMid[R] := LGa[3];
                  LHasMid := True;
                end;
              end;
            end;
          end;
        end;

        if not LHasMid then
        begin
          LGMid := nil;
        end;

        var LGT := AFigure.AddGantt(LGStart, LGEnd, LGRow, LRec.Name, LGLabel, LGMid);
        LGT.Fill.Color := LRec.Color;

        // yAxis.data → 행 라벨(범주)
        if JIsObj(ARoot.Values['yAxis']) then
        begin
          var LYData := JValOf(ARoot, 'yAxis.data');
          if LYData.Typ = jdtArray then
          begin
            AFigure.Layout.YAxis.AxisType := cpatCategory;
            AFigure.Layout.YAxis.Categories := ReadStrArray(LYData.ArrayValue);
          end;
        end;

        // 축 범위 — gantt JSON 스키마엔 범위가 없으므로 데이터에서 자동 계산.
        var LGMaxRow := 0.0;
        for var LV in LGRow do
        begin
          if (not IsNan(LV)) and (LV > LGMaxRow) then
          begin
            LGMaxRow := LV;
          end;
        end;

        AFigure.Layout.YAxis.SetRange(-0.5, LGMaxRow + 0.5);

        var LGMinX := Infinity;
        var LGMaxX := NegInfinity;
        for var LV in LGStart do
        begin
          if not IsNan(LV) then
          begin
            LGMinX := Min(LGMinX, LV);
          end;
        end;

        for var LV in LGEnd do
        begin
          if not IsNan(LV) then
          begin
            LGMaxX := Max(LGMaxX, LV);
          end;
        end;

        if (not IsInfinite(LGMinX)) and (LGMaxX > LGMinX) then
        begin
          var LGPad := (LGMaxX - LGMinX) * 0.02;
          AFigure.Layout.XAxis.SetRange(LGMinX - LGPad, LGMaxX + LGPad);
        end;
      end
      else
      if LTy = 'wordcloud' then
      begin
        // data=[{name,value},...] → 단어/가중치.
        var LWcWords: TArray<string>;
        var LWcWeights: TArray<Double>;
        if LDataArr <> nil then
        begin
          SetLength(LWcWords, LDataArr.Count);
          SetLength(LWcWeights, LDataArr.Count);
          for var R := 0 to LDataArr.Count - 1 do
          begin
            if JIsObj(LDataArr.Values[R]) then
            begin
              var LWo := LDataArr.Values[R].ObjectValue;
              LWcWords[R] := JStrOrDef(LWo, 'name', '');
              LWcWeights[R] := JNumOrDef(LWo, 'value', 1);
            end;
          end;
        end;

        AFigure.AddWordcloud(LWcWords, LWcWeights, LRec.Name);
      end
      else
      if LTy = 'trendline' then
      begin
        // 산점 data([[x,y],...])의 최소제곱 회귀 직선(파선).
        var LTlX: TArray<Double>;
        var LTlY: TArray<Double>;
        EChartsScatterData(LDataArr, LTlX, LTlY);
        var LTlT := AFigure.AddTrendline(LTlX, LTlY, LRec.Name);
        LTlT.Line.Color := LRec.Color;
      end
      else
      if LTy = 'bellcurve' then
      begin
        // 원본 데이터 → 정규분포 곡선(내부에서 μ/σ 계산).
        var LBcT := AFigure.AddBellCurve(EChartsNumData(LDataArr), LRec.Name);
        LBcT.Fill.Color := SCArgb((LRec.Color.Value and $00FFFFFF) or $66000000);
        LBcT.Line.Color := SCArgb((LRec.Color.Value and $00FFFFFF) or $FF000000);
      end
      else
      if LTy = 'pareto' then
      begin
        // 값 배열 + xAxis.data 라벨 → 내림차순 막대 + 누적% 라인(우측축).
        var LPT := AFigure.AddPareto(EChartsNumData(LDataArr), EChartsCategories(ARoot), LRec.Name);
        LPT.Fill.Color := LRec.Color;
      end
      else
      if LTy = 'gaugebullet' then
      begin
        // bullet 게이지 — measure(data[0]), target, min/max, bands([[stop,color],...]).
        var LBMeasure := 0.0;
        var LBData := EChartsNumData(LDataArr);
        if Length(LBData) > 0 then
        begin
          LBMeasure := LBData[0];
        end;

        var LBMin := JNumOrDef(LS, 'min', 0);
        var LBMax := JNumOrDef(LS, 'max', 100);
        var LBTarget := JNumOrDef(LS, 'target', LBMax * 0.8);
        var LBT := AFigure.AddBulletGauge(LBMeasure, LBTarget, LBMin, LBMax, LRec.Name);
        LBT.Gauge.HasItemColor := True;
        LBT.Gauge.ItemColor := LRec.Color;

        // bands — 누적 분율 정성 밴드
        var LBands := LS.Values['bands'];
        if LBands.Typ = jdtArray then
        begin
          var LSegs: TArray<TChartGaugeSegment>;
          var LBandArr := LBands.ArrayValue;
          SetLength(LSegs, LBandArr.Count);
          for var R := 0 to LBandArr.Count - 1 do
          begin
            if LBandArr.Values[R].Typ = jdtArray then
            begin
              var LB := LBandArr.Values[R].ArrayValue;
              if (LB.Count >= 2) and (LB.Values[0].Typ in CP_JSON_NUMERIC) then
              begin
                LSegs[R].Stop := LB.Values[0].FloatValue;
                LSegs[R].Color := CPParseColor(LB.Values[1].Value, SCArgb($FFDDDDDD));
              end;
            end;
          end;

          LBT.Gauge.Segments := LSegs;
        end;
      end
      else
      if (LTy = 'lollipop') or (LTy = 'equalizer') or (LTy = 'bump') then
      begin
        // x/y 단순 계열(RealChart 호환) — 범주축이면 인덱스 X, data=[값,...] 또는 [[x,y]]
        var LSY := EChartsNumData(LDataArr);
        var LSX: TArray<Double>;
        SetLength(LSX, Length(LSY));
        for var K := 0 to High(LSX) do
        begin
          LSX[K] := K;
        end;

        var LST: TChartTrace;
        if LTy = 'lollipop' then
        begin
          LST := AFigure.AddLollipop(LSX, LSY, LRec.Name);
        end
        else
        if LTy = 'equalizer' then
        begin
          LST := AFigure.AddEqualizer(LSX, LSY, LRec.Name);
        end
        else
        begin
          LST := AFigure.AddBump(LSX, LSY, LRec.Name);
        end;

        LST.Fill.Color := LRec.Color;
        LST.Line.Color := LRec.Color;
        LST.Smooth := LRec.Smooth;
        if LRec.HasMarkerColor then
        begin
          LST.Marker.Color := LRec.MarkerColor;
        end;

        var LSCats := EChartsCategories(ARoot);
        if Length(LSCats) > 0 then
        begin
          AFigure.Layout.XAxis.AxisType := cpatCategory;
          AFigure.Layout.XAxis.Categories := LSCats;
        end;
      end
      else
      if LTy = 'wing' then
      begin
        // 좌우 대칭 쌍막대 — data 원소 [left,right]. 범주는 xAxis.data(→ Y 위치).
        var LWLeft: TArray<Double>;
        var LWRight: TArray<Double>;
        var LWPos: TArray<Double>;
        if LDataArr <> nil then
        begin
          SetLength(LWLeft, LDataArr.Count);
          SetLength(LWRight, LDataArr.Count);
          SetLength(LWPos, LDataArr.Count);
          for var R := 0 to LDataArr.Count - 1 do
          begin
            LWPos[R] := R;
            LWLeft[R] := NaN;
            LWRight[R] := NaN;
            if LDataArr.Values[R].Typ = jdtArray then
            begin
              var LPair := ReadNumArray(LDataArr.Values[R].ArrayValue);
              if Length(LPair) >= 2 then
              begin
                LWLeft[R] := LPair[0];
                LWRight[R] := LPair[1];
              end;
            end;
          end;
        end;

        var LWT := AFigure.AddWing(LWPos, LWLeft, LWRight, LRec.Name);
        LWT.Fill.Color := LRec.Color;

        var LWCats := EChartsCategories(ARoot);
        if Length(LWCats) > 0 then
        begin
          AFigure.Layout.YAxis.AxisType := cpatCategory;
          AFigure.Layout.YAxis.Categories := LWCats;
        end;
      end
      else
      if (LTy = 'barrange') or (LTy = 'arearange') or (LTy = 'dumbbell') then
      begin
        // low/high 구간 계열(RealChart 호환 확장) — data 원소 [low,high] 또는 [x,low,high].
        var LRX: TArray<Double>;
        var LRLo: TArray<Double>;
        var LRHi: TArray<Double>;
        if LDataArr <> nil then
        begin
          SetLength(LRX, LDataArr.Count);
          SetLength(LRLo, LDataArr.Count);
          SetLength(LRHi, LDataArr.Count);
          for var R := 0 to LDataArr.Count - 1 do
          begin
            LRX[R] := R;
            LRLo[R] := NaN;
            LRHi[R] := NaN;
            if LDataArr.Values[R].Typ = jdtArray then
            begin
              var LPair := LDataArr.Values[R].ArrayValue;
              if LPair.Count >= 3 then
              begin
                LRX[R] := ReadNumArray(LPair)[0];
                LRLo[R] := ReadNumArray(LPair)[1];
                LRHi[R] := ReadNumArray(LPair)[2];
              end
              else
              if LPair.Count >= 2 then
              begin
                LRLo[R] := ReadNumArray(LPair)[0];
                LRHi[R] := ReadNumArray(LPair)[1];
              end;
            end;
          end;
        end;

        var LRT: TChartTrace;
        if LTy = 'barrange' then
        begin
          LRT := AFigure.AddBarRange(LRX, LRLo, LRHi, LRec.Name);
        end
        else
        if LTy = 'arearange' then
        begin
          LRT := AFigure.AddAreaRange(LRX, LRLo, LRHi, LRec.Name);
        end
        else
        begin
          LRT := AFigure.AddDumbbell(LRX, LRLo, LRHi, LRec.Name);
        end;

        LRT.Fill.Color := LRec.Color;
        LRT.Line.Color := LRec.Color;
        if LRec.HasMarkerColor then
        begin
          LRT.Marker.Color := LRec.MarkerColor;
        end;

        // 범주 라벨(xAxis.data) → X 축 범주
        var LRCats := EChartsCategories(ARoot);
        if Length(LRCats) > 0 then
        begin
          AFigure.Layout.XAxis.AxisType := cpatCategory;
          AFigure.Layout.XAxis.Categories := LRCats;
        end;
      end
      else
      if LTy = 'custom' then
      begin
        // custom series — renderItem(JS 문자열) + data 를 SCQuickJS 로 실행해 렌더.
        // renderItem 이 문자열로 보존돼 있어야 함(수집 시 함수 소스를 문자열로 저장).
        var LRI := '';
        if LS.Values['renderItem'].Typ = jdtString then
        begin
          LRI := LS.Values['renderItem'].Value;
        end;

        // preamble(헬퍼/데이터 생성 JS) — series 또는 root 레벨.
        var LPre := '';
        if LS.Values['renderItemPreamble'].Typ = jdtString then
        begin
          LPre := LS.Values['renderItemPreamble'].Value;
        end
        else
        if ARoot.Values['renderItemPreamble'].Typ = jdtString then
        begin
          LPre := ARoot.Values['renderItemPreamble'].Value;
        end;

        // data 표현식(preamble 변수명/리터럴) — 엔진이 평가.
        var LDataExpr := '[]';
        if LS.Values['renderItemDataExpr'].Typ = jdtString then
        begin
          LDataExpr := LS.Values['renderItemDataExpr'].Value;
        end;

        if LRI <> '' then
        begin
          var LDataJs := '[]';
          if LDataArr <> nil then
          begin
            LDataJs := LDataArr.ToJSON;
          end;

          // autorange 용 X=dim0, Y=dim1 추출(행=배열 또는 {value:[...]}). 데이터가 preamble 에서
          // 생성되는 경우 여기선 비고, 엔진(JS)이 도메인을 자동 계산한다.
          var LCuX: TArray<Double>;
          var LCuY: TArray<Double>;
          if LDataArr <> nil then
          begin
            SetLength(LCuX, LDataArr.Count);
            SetLength(LCuY, LDataArr.Count);
            var LCuNx := 0;
            var LCuNy := 0;
            for var R := 0 to LDataArr.Count - 1 do
            begin
              var LRow := LDataArr.Values[R];
              if JIsObj(LRow) then
              begin
                LRow := LRow.ObjectValue.Values['value'];
              end;

              if (LRow.Typ = jdtArray) and (LRow.ArrayValue.Count >= 2) then
              begin
                var LVArr := LRow.ArrayValue;
                if LVArr.Values[0].Typ in CP_JSON_NUMERIC then
                begin
                  LCuX[LCuNx] := LVArr.Values[0].FloatValue;
                  Inc(LCuNx);
                end;

                if LVArr.Values[1].Typ in CP_JSON_NUMERIC then
                begin
                  LCuY[LCuNy] := LVArr.Values[1].FloatValue;
                  Inc(LCuNy);
                end;
              end;
            end;

            SetLength(LCuX, LCuNx);
            SetLength(LCuY, LCuNy);
          end;

          var LCustomCoord := LowerCase(JStrOrDef(LS, 'coordinateSystem', ''));
          // coordinateSystem:'none' — 좌표축 없음(circle packing 등 픽셀 직접 배치). 축 숨김.
          if LCustomCoord = 'none' then
          begin
            AFigure.Layout.ShowAxes := False;
          end;

          var LCustomTr := AFigure.AddCustom(LCuX, LCuY, LRI, LDataJs, LPre, LDataExpr, LCustomCoord, LRec.Name);
          // encode(시리즈 지정) → params.encode 주입용.
          if JIsObj(LS.Values['encode']) then
          begin
            LCustomTr.Custom.Encode := JObjOrNil(LS, 'encode').ToJSON;
          end;

          // polar custom — angleAxis/radiusAxis 로 좌표 설정(startAngle/min/max/clockwise). 축 숨김.
          if LCustomCoord = 'polar' then
          begin
            AFigure.Layout.ShowAxes := False;

            var LAng := JObjOrNil(ARoot, 'angleAxis');
            var LRad := JObjOrNil(ARoot, 'radiusAxis');
            var LSa := 90.0;
            var LCw := 1;
            var LAMin := 0.0;
            var LAMax := -1.0;
            var LRMin := 0.0;
            var LRMax := -1.0;
            if Assigned(LAng) then
            begin
              LSa := JNumOrDef(LAng, 'startAngle', 90);
              if not JBoolOrDef(LAng, 'clockwise', True) then
              begin
                LCw := 0;
              end;

              LAMin := JNumOrDef(LAng, 'min', 0);
              if LAng.Values['max'].Typ in CP_JSON_NUMERIC then
              begin
                LAMax := LAng.Values['max'].FloatValue;
              end;
            end;

            if Assigned(LRad) then
            begin
              LRMin := JNumOrDef(LRad, 'min', 0);
              if LRad.Values['max'].Typ in CP_JSON_NUMERIC then
              begin
                LRMax := LRad.Values['max'].FloatValue;
              end;
            end;

            LCustomTr.Custom.PolarCfg := Format('{"sa":%g,"cw":%d,"amin":%g,"amax":%g,"rmin":%g,"rmax":%g}',
              [LSa, LCw, LAMin, LAMax, LRMin, LRMax], TFormatSettings.Invariant);
          end;

          // calendar custom — 상단 calendar 컴포넌트(range=연도, orient) 로 날짜→셀 좌표. 축 숨김.
          if LCustomCoord = 'calendar' then
          begin
            AFigure.Layout.ShowAxes := False;

            var LYear := 2017;
            var LOrient := 'horizontal';
            var LCalRaw := ARoot.Values['calendar'];
            var LCalObj: TJsonObject := nil;
            if LCalRaw.Typ = jdtArray then
            begin
              if (LCalRaw.ArrayValue.Count > 0) and (JIsObj(LCalRaw.ArrayValue.Values[0])) then
              begin
                LCalObj := LCalRaw.ArrayValue.Values[0].ObjectValue;
              end;
            end
            else
            if JIsObj(LCalRaw) then
            begin
              LCalObj := LCalRaw.ObjectValue;
            end;

            if Assigned(LCalObj) then
            begin
              LOrient := JStrOrDef(LCalObj, 'orient', 'horizontal');
              // range — '2017'(연도) 또는 배열 첫 값의 앞 4자리.
              var LRangeVal := LCalObj.Values['range'];
              var LRangeStr := '';
              if LRangeVal.Typ = jdtArray then
              begin
                if (LRangeVal.ArrayValue.Count > 0) and (LRangeVal.ArrayValue.Values[0].Typ = jdtString) then
                begin
                  LRangeStr := LRangeVal.ArrayValue.Values[0].Value;
                end;
              end
              else
              if LRangeVal.Typ = jdtString then
              begin
                LRangeStr := LRangeVal.Value;
              end;

              if Length(LRangeStr) >= 4 then
              begin
                LYear := StrToIntDef(Copy(LRangeStr, 1, 4), 2017);
              end;
            end;

            LCustomTr.Custom.CalendarCfg := Format('{"year":%d,"orient":"%s"}', [LYear, LOrient]);
          end;

          // visualMap → api.visual('color') 값→색 매핑(custom heatmap 등).
          var LVmRaw := ARoot.Values['visualMap'];
          var LVmObj: TJsonObject := nil;
          if JIsObj(LVmRaw) then
          begin
            LVmObj := LVmRaw.ObjectValue;
          end
          else
          if (LVmRaw.Typ = jdtArray) and (LVmRaw.ArrayValue.Count > 0)
            and (JIsObj(LVmRaw.ArrayValue.Values[0])) then
          begin
            LVmObj := LVmRaw.ArrayValue.Values[0].ObjectValue;
          end;

          if Assigned(LVmObj) then
          begin
            var LVmMin := JNumOrDef(LVmObj, 'min', 0);
            var LVmMax := -1.0;
            if LVmObj.Values['max'].Typ in CP_JSON_NUMERIC then
            begin
              LVmMax := LVmObj.Values['max'].FloatValue;
            end;

            var LVmDim := EChartsRoundOr(JNumOrDef(LVmObj, 'dimension', 2), 2);
            var LColorsJs := '["#313695","#74add1","#e0f3f8","#fee090","#f46d43","#a50026"]';
            var LInRange := JObjOrNil(LVmObj, 'inRange');
            if Assigned(LInRange) and (LInRange.Values['color'].Typ = jdtArray) then
            begin
              LColorsJs := JArrOrNil(LInRange, 'color').ToJSON;
            end;

            LCustomTr.Custom.VisualMap := Format('{"min":%g,"max":%g,"dim":%d,"colors":%s}',
              [LVmMin, LVmMax, LVmDim, LColorsJs], TFormatSettings.Invariant);
          end;
        end;
      end
      else
      if LTy = 'themeriver' then
      begin
        // data [[date, value, name],...] → 이름별 스트림, 시간축
        if (LDataArr <> nil) and (LDataArr.Count > 0) then
        begin
          var LNames := TList<string>.Create;
          var LTimes := TList<string>.Create;
          try
            for var R := 0 to LDataArr.Count - 1 do
            begin
              if (LDataArr.Values[R].Typ = jdtArray) and (LDataArr.Values[R].ArrayValue.Count >= 3) then
              begin
                var LTr := LDataArr.Values[R].ArrayValue;
                var LNm := LTr.Values[2].Value;
                var LTm := LTr.Values[0].Value;
                if LNames.IndexOf(LNm) < 0 then
                begin
                  LNames.Add(LNm);
                end;

                if LTimes.IndexOf(LTm) < 0 then
                begin
                  LTimes.Add(LTm);
                end;
              end;
            end;

            LTimes.Sort;
            var LNT := LTimes.Count;
            var LNS := LNames.Count;
            if (LNT > 0) and (LNS > 0) then
            begin
              // 이름/시점 → 인덱스 사전 — 채움 패스의 행마다 IndexOf(선형)면 행수 제곱 비용.
              var LNameIdx := TDictionary<string, Integer>.Create;
              var LTimeIdx := TDictionary<string, Integer>.Create;
              try
                for var K := 0 to LNS - 1 do
                begin
                  LNameIdx.AddOrSetValue(LNames[K], K);
                end;

                for var K := 0 to LNT - 1 do
                begin
                  LTimeIdx.AddOrSetValue(LTimes[K], K);
                end;

                var LSeries: TArray<TArray<Double>>;
                SetLength(LSeries, LNS, LNT);
                for var R := 0 to LDataArr.Count - 1 do
                begin
                  if (LDataArr.Values[R].Typ = jdtArray) and (LDataArr.Values[R].ArrayValue.Count >= 3) then
                  begin
                    var LTr := LDataArr.Values[R].ArrayValue;
                    var LSi: Integer;
                    var LTi: Integer;
                    if LNameIdx.TryGetValue(LTr.Values[2].Value, LSi)
                      and LTimeIdx.TryGetValue(LTr.Values[0].Value, LTi)
                      and (LTr.Values[1].Typ in CP_JSON_NUMERIC) then
                    begin
                      LSeries[LSi][LTi] := LTr.Values[1].FloatValue;
                    end;
                  end;
                end;

                var LXt: TArray<Double>;
                SetLength(LXt, LNT);
                for var K := 0 to LNT - 1 do
                begin
                  LXt[K] := K;
                end;

                AFigure.AddThemeRiver(LXt, LSeries, LNames.ToArray);
              finally
                LNameIdx.Free;
                LTimeIdx.Free;
              end;
            end;
          finally
            LNames.Free;
            LTimes.Free;
          end;
        end;
      end
      else
      begin
        // 미인식/미매칭 시리즈 타입 catch-all(원본 최종 else 복원) — FindSeries 가 못 찾고 위 인라인
        // 분기 어느 것도 매칭되지 않은 경우에만 도달. line 시리즈로 폴백 처리(HandleLine 과 동일 로직).
        // 무경고 폴백은 지원 착시를 만든다 — 파서 등록 누락/미지원 타입을 가시화.
        if (LTy <> '') and (LTy <> 'line') then
        begin
          CPWarn(Format('ECharts 미인식 시리즈 타입 ''%s'' — line 으로 폴백 렌더', [LTy]));
        end;

        if (LRec.Stack = '') and EChartsIsPairData(LDataArr) then
        begin
          // [x,y] 숫자쌍 라인/영역 (값축) — 인덱스 X 우회, 실제 X 사용
          var LPX: TArray<Double>;
          var LPY: TArray<Double>;
          EChartsScatterData(LDataArr, LPX, LPY);
          if LRec.IsArea then
          begin
            var LTA := AFigure.AddArea(LPX, LPY, LRec.Name);
            // areaStyle.opacity(기본 0.7) 를 채움 알파로. 선은 불투명.
            var LAlphaP := Round(EnsureRange(LRec.AreaOpacity, 0, 1) * 255);
            LTA.Fill.Color := SCArgb((LRec.Color.Value and $00FFFFFF) or (Cardinal(LAlphaP) shl 24));
            LTA.Line.Color := SCArgb((LRec.Color.Value and $00FFFFFF) or $FF000000);
            LTA.Smooth := LRec.Smooth;
            if LRec.Gradient then
            begin
              LTA.Fill.Gradient := True;
              LTA.Fill.Color := LRec.Color;
              LTA.Fill.Color2 := LRec.GradColor2;
            end;

            if LRec.VRight then
            begin
              LTA.VAxis := cvaRight;
            end;
          end
          else
          begin
            var LTL := AFigure.AddScatter(LPX, LPY, LRec.Name);
            LTL.Mode := cptmLines;
            LTL.Line.Color := LRec.Color;
            LTL.Smooth := LRec.Smooth;
            LTL.EndLabel := LRec.EndLabel;
            LTL.Line.Dash := LRec.LineDash;
            if LRec.HasLineWidth then
            begin
              LTL.Line.Width := LRec.LineWidth;
            end;

            // 마커(symbol/showSymbol/itemStyle) — 쌍 데이터 라인도 반영.
            if LRec.ShowSymbol and (LRec.SymbolShape <> cpssNone) then
            begin
              LTL.Mode := cptmLinesMarkers;
              LTL.Marker.Shape := LRec.SymbolShape;
              if LRec.HasSymbolSize then
              begin
                LTL.Marker.Size := LRec.SymbolSize;
              end
              else
              begin
                LTL.Marker.Size := 7;
              end;

              if LRec.HasMarkerColor then
              begin
                LTL.Marker.Color := LRec.MarkerColor;
              end
              else
              begin
                LTL.Marker.Color := LRec.Color;
              end;

              LTL.Marker.BorderColor := LRec.BorderColor;
              LTL.Marker.BorderWidth := LRec.BorderWidth;
            end;

            if LRec.VRight then
            begin
              LTL.VAxis := cvaRight;
            end;
          end;
        end
        else
        begin
          if LCtx.DsUse then
          begin
            LRec.Data := LCtx.DsY;
          end
          else
          begin
            LRec.Data := EChartsNumData(LDataArr);
          end;

          LCtx.BandGroups.Add(LRec);   // line/area 는 스택 처리 위해 지연
        end;
      end;
    end;

    // polar bar 후처리 — 전 시리즈 공유 반지름 최대(nice ceil)+축 장식 primary 지정.
    if LPolarBarTraces.Count > 0 then
    begin
      var LGMax: Double := 0;
      for var LPT in LPolarBarTraces do
      begin
        for var K := 0 to High(LPT.Y) do
        begin
          if (not IsNan(LPT.Y[K])) and (LPT.Y[K] > LGMax) then
          begin
            LGMax := LPT.Y[K];
          end;
        end;
      end;

      // nice-ceiling(1/2/5 × 10^n)
      var LNice := LGMax;
      if LGMax > 0 then
      begin
        var LMag := Power(10, Floor(Log10(LGMax)));
        var LNn := LGMax / LMag;
        var LStep: Double := 10;
        if LNn <= 1 then
        begin
          LStep := 1;
        end
        else
        if LNn <= 2 then
        begin
          LStep := 2;
        end
        else
        if LNn <= 5 then
        begin
          LStep := 5;
        end;

        LNice := LStep * LMag;
      end;

      for var LPT in LPolarBarTraces do
      begin
        LPT.Polar.RMax := LNice;
      end;

      LPolarBarTraces[0].Polar.Primary := True;
    end;

    // 루프 후 flush — 등록된 패밀리 finalizer(막대 그룹/스택·라인/영역 스택 누적·밴드) 실행
    for var LFin in TChartEChartsRegistry.Finalizers do
    begin
      LFin(LCtx);
    end;

    // min·max 중 하나만 준 축의 나머지 끝 — 트레이스가 다 나온 뒤에야 정할 수 있다.
    FinishEChartsAxisBounds(AFigure);
  finally
    LCtx.Free;
    LPolarStacks.Free;
    LBar3DStacks.Free;
    LPolarBarTraces.Free;
  end;
end;

// 루트 color 배열(문자열 색)을 파싱해 팔레트로 반환. 배열이 아니거나 유효 색이 없으면 빈 배열.
// (그라디언트 객체 등 비문자열 항목은 무시한다.)
function ParseColorArray(AValue: TJsonDataValueHelper): TArray<TChartColor>;
begin
  Result := [];
  if not (AValue.Typ = jdtArray) then
  begin
    Exit;
  end;

  for var LItem in AValue.ArrayValue do
  begin
    if LItem.Typ = jdtString then
    begin
      var LColorText := LItem.Value;
      if LColorText <> '' then
      begin
        Result := Result + [CPParseColor(LColorText, SCArgb($FF000000))];
      end;
    end;
  end;
end;

// Core.Json.FromJson 의 대체 스키마 훅 — ECharts option 스키마를 감지하면 ParseOption 에 위임.
// 감지: series 가 배열 또는 단일 객체(ECharts 허용)이고 Plotly 의 data 키가 없는 루트.
function EChartsOptionHook(AFigure: TChartFigure; ARoot: TJsonObject): Boolean;
begin
  var LSeriesVal := ARoot.Values['series'];
  Result := ((LSeriesVal.Typ = jdtArray) or (JIsObj(LSeriesVal)))
    and (ARoot.Values['data'].Typ = jdtNone);
  if Result then
  begin
    // 루트 color 팔레트 — 계열 색 굽기(파싱)와 범례·per-item 렌더(렌더 브래킷)에 일관 적용하기 위해
    // 파싱 전체를 colorway 오버라이드로 감싼다. 하위 빌더(멀티그리드/matrix 등)도 오버라이드를 상속.
    var LPalette := ParseColorArray(ARoot.Values['color']);
    AFigure.Layout.Colorway := LPalette;

    var LPrevColorway := CPGetColorwayOverride;
    if Length(LPalette) > 0 then
    begin
      CPSetColorwayOverride(LPalette);
    end;

    try
      ParseOption(AFigure, ARoot);
    finally
      CPSetColorwayOverride(LPrevColorway);
    end;
  end;
end;

// 배선은 파서 제공 유닛 자신의 initialization 에 — 본 유닛이 링크되면 훅도 반드시 설정된다.
initialization
  GCPOptionParser := EChartsOptionHook;

finalization
  GCPOptionParser := nil;

end.
