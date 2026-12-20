/// <summary>ECharts option 어댑터 — visualMap(색/구간/범례)·graphic·dataZoom 파서.</summary>
unit Vcl.Chart.Adapter.ECharts.Comp.Decoration;

interface

{$REGION 'uses'}
uses
  System.Json,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Core.Figure;
{$ENDREGION}

/// <summary>두 색을 T 비율로 채널별 선형 보간한다. T 는 0..1 로 클램프된다.</summary>
function CPLerpColor(A, B: TChartColor; T: Double): TChartColor;
/// <summary>visualMap 에서 포인트별 색을 만든다. visualMap 이 없거나 실패하면 nil.</summary>
function ParseVisualMapColors(ARoot: TJsonObject; ADataArr: TJsonArray; const AFallback: TArray<Double>): TArray<TChartColor>;
/// <summary>visualMap inRange.symbolSize 에서 포인트별 마커 지름을 만든다. 없으면 nil.</summary>
function ParseVisualMapSizes(ARoot: TJsonObject; ADataArr: TJsonArray; const AFallback: TArray<Double>): TArray<Double>;
/// <summary>visualMap pieces 에서 X 구간 색 밴드를 만든다. ASeriesIndex 는 대상 시리즈 인덱스이며 없으면 -1.</summary>
function ParseVisualMapXBands(ARoot: TJsonObject; out ASeriesIndex: Integer): TArray<TChartXBand>;
/// <summary>visualMap pieces 를 범례 항목 목록으로 변환한다. 없으면 nil.</summary>
function ParseVisualMapLegend(ARoot: TJsonObject): TArray<TChartVisualMapPiece>;
/// <summary>ECharts graphic 옵션을 파싱해 AFigure 에 반영한다.</summary>
procedure ParseEChartsGraphic(AFigure: TChartFigure; ARoot: TJsonObject);
/// <summary>dataZoom 중 slider(기본) 타입을 AFigure 에 반영한다. inside 는 위젯이 없어 건너뛴다.</summary>
procedure ParseEChartsDataZoom(AFigure: TChartFigure; ARoot: TJsonObject);

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Generics.Collections,
  Vcl.Canvas,
  Vcl.Chart.Core.Color,
  Vcl.Chart.Adapter.ECharts.Data,
  Vcl.Chart.Core.Json.Utils;
{$ENDREGION}

{ visualMap piece 의 경계 — gte 가 없으면 min, lte 가 없으면 max(ECharts 는 둘을 같은 뜻으로 받는다). }
function PieceBound(APiece: TJsonObject; const AKey: string): TJsonDataValueHelper;
begin
  Result := APiece.Values[AKey];
  if Result.Typ in CP_JSON_NUMERIC then
  begin
    Exit;
  end;

  if AKey = 'gte' then
  begin
    Result := APiece.Values['min'];
  end
  else
  if AKey = 'lte' then
  begin
    Result := APiece.Values['max'];
  end;
end;

function CPLerpColor(A, B: TChartColor; T: Double): TChartColor;
begin
  var LT := Max(0.0, Min(1.0, T));
  var LA := A;
  var LB := B;
  var LAlpha := Round(LA.A + (Integer(LB.A) - Integer(LA.A)) * LT);
  var LR := Round(LA.R + (Integer(LB.R) - Integer(LA.R)) * LT);
  var LG := Round(LA.G + (Integer(LB.G) - Integer(LA.G)) * LT);
  var LBl := Round(LA.B + (Integer(LB.B) - Integer(LA.B)) * LT);
  Result := SCArgb((Cardinal(LAlpha) shl 24) or (Cardinal(LR) shl 16) or (Cardinal(LG) shl 8) or Cardinal(LBl));
end;

// visualMap(piecewise/continuous) → 포인트별 색. 실패/미존재 시 nil.
function ParseVisualMapColors(ARoot: TJsonObject; ADataArr: TJsonArray; const AFallback: TArray<Double>): TArray<TChartColor>;
begin
  Result := nil;
  var LVMVal := ARoot.Values['visualMap'];
  var LVM: TJsonObject := nil;
  if JIsObj(LVMVal) then
  begin
    LVM := LVMVal.ObjectValue;
  end
  else
  if (LVMVal.Typ = jdtArray) and (LVMVal.ArrayValue.Count > 0) and (JIsObj(LVMVal.ArrayValue.Values[0])) then
  begin
    LVM := LVMVal.ArrayValue.Values[0].ObjectValue;
  end;

  if LVM = nil then
  begin
    Exit;
  end;

  // 대상 값: visualMap.dimension 열, 없으면 fallback(보통 y)
  var LValues := AFallback;
  var LDimVal := LVM.Values['dimension'];
  if LDimVal.Typ in CP_JSON_NUMERIC then
  begin
    var LCol := EChartsScatterCol(ADataArr, EChartsRoundOr(LDimVal.FloatValue, -1));
    var LAny := False;
    for var V in LCol do
    begin
      if not IsNan(V) then
      begin
        LAny := True;
        Break;
      end;
    end;

    if LAny then
    begin
      LValues := LCol;
    end;
  end;

  if Length(LValues) = 0 then
  begin
    Exit;
  end;

  SetLength(Result, Length(LValues));

  // piecewise(pieces) 우선
  var LPieces := JArrOrNil(LVM, 'pieces');
  if LPieces <> nil then
  begin
    var LOut := CPParseColor(JStrOrDef(LVM, 'outOfRange.color', '#999999'), SCArgb($FF999999));
    for var I := 0 to High(LValues) do
    begin
      Result[I] := LOut;
      if IsNan(LValues[I]) then
      begin
        Continue;
      end;

      for var P := 0 to LPieces.Count - 1 do
      begin
        if not (JIsObj(LPieces.Values[P])) then
        begin
          Continue;
        end;

        var LPc := LPieces.Values[P].ObjectValue;
        var LOk := True;
        if (LPc.Values['gt'].Typ in CP_JSON_NUMERIC) and (LValues[I] <= LPc.Values['gt'].FloatValue) then
        begin
          LOk := False;
        end;

        if (PieceBound(LPc, 'gte').Typ in CP_JSON_NUMERIC) and (LValues[I] < PieceBound(LPc, 'gte').FloatValue) then
        begin
          LOk := False;
        end;

        if (PieceBound(LPc, 'lte').Typ in CP_JSON_NUMERIC) and (LValues[I] > PieceBound(LPc, 'lte').FloatValue) then
        begin
          LOk := False;
        end;

        if (LPc.Values['lt'].Typ in CP_JSON_NUMERIC) and (LValues[I] >= LPc.Values['lt'].FloatValue) then
        begin
          LOk := False;
        end;

        if (LPc.Values['value'].Typ in CP_JSON_NUMERIC) and (LValues[I] <> LPc.Values['value'].FloatValue) then
        begin
          LOk := False;
        end;

        if LOk then
        begin
          Result[I] := CPParseColor(JStrOrDef(LPc, 'color', '#5470c6'), SCArgb($FF5470C6));
          Break;
        end;
      end;
    end;

    Exit;
  end;

  // continuous: min/max + inRange.color[] 보간
  var LMin := JNumOrDef(LVM, 'min', 0);
  var LMax := JNumOrDef(LVM, 'max', 100);
  var LColors: TArray<TChartColor>;
  var LInRange := LVM.Values['inRange'];
  if JIsObj(LInRange) then
  begin
    var LColArr := JArrOrNil(LInRange.ObjectValue, 'color');
    if LColArr <> nil then
    begin
      // 주의: 배열·객체 칸(그라디언트 등)에 Value 를 쓰면 캐스트 예외다 — 스칼라 칸만 색으로 읽는다.
      SetLength(LColors, LColArr.Count);
      var LNc := 0;
      for var C := 0 to LColArr.Count - 1 do
      begin
        if not (LColArr.Values[C].Typ in [jdtArray, jdtObject]) then
        begin
          LColors[LNc] := CPParseColor(LColArr.Values[C].Value, SCArgb($FF5470C6));
          Inc(LNc);
        end;
      end;

      SetLength(LColors, LNc);
    end;
  end;

  if Length(LColors) = 0 then
  begin
    LColors := [SCArgb($FF313695), SCArgb($FFA50026)];   // 기본 파랑→빨강
  end;

  if Length(LColors) = 1 then
  begin
    LColors := LColors + [LColors[0]];
  end;

  for var I := 0 to High(LValues) do
  begin
    Result[I] := LColors[0];
    if IsNan(LValues[I]) or (LMax <= LMin) then
    begin
      Continue;
    end;

    // 주의: 끝 값은 나누기 전에 가른다 — 폭이 Double 을 넘치면(-1e308..1e308) 나눗셈이 Inf/Inf = NaN 이고,
    // Min·Max 는 NaN 을 그대로 흘려 보간 색이 쓰레기가 된다.
    var LT: Double;
    if LValues[I] >= LMax then
    begin
      LT := 1;
    end
    else
    if LValues[I] <= LMin then
    begin
      LT := 0;
    end
    else
    begin
      LT := (LValues[I] - LMin) / (LMax - LMin);
      if IsNan(LT) then
      begin
        Continue;
      end;

      LT := Max(0.0, Min(1.0, LT));
    end;

    var LPos := LT * (Length(LColors) - 1);
    var LIdx := Trunc(LPos);
    if LIdx >= Length(LColors) - 1 then
    begin
      Result[I] := LColors[High(LColors)];
    end
    else
    begin
      Result[I] := CPLerpColor(LColors[LIdx], LColors[LIdx + 1], LPos - LIdx);
    end;
  end;
end;

// visualMap 배열/객체에서 inRange.symbolSize 를 가진 항목 → 해당 dimension 값을 픽셀 크기로 매핑.
// scatter3D 등 포인트별 크기(symbolSize by dimension). 없으면 nil.
function ParseVisualMapSizes(ARoot: TJsonObject; ADataArr: TJsonArray; const AFallback: TArray<Double>): TArray<Double>;
begin
  Result := nil;
  var LVMVal := ARoot.Values['visualMap'];
  var LVM: TJsonObject := nil;

  // inRange.symbolSize 를 가진 visualMap 항목 탐색(배열이면 순회, 객체면 자신).
  if JIsObj(LVMVal) then
  begin
    if (JIsObj(LVMVal.ObjectValue.Values['inRange']))
      and ((LVMVal.ObjectValue.Values['inRange']).ObjectValue.Values['symbolSize'].Typ <> jdtNone) then
    begin
      LVM := LVMVal.ObjectValue;
    end;
  end
  else
  if LVMVal.Typ = jdtArray then
  begin
    for var I := 0 to LVMVal.ArrayValue.Count - 1 do
    begin
      var LItem := LVMVal.ArrayValue.Values[I];
      if (JIsObj(LItem)) and (JIsObj(LItem.ObjectValue.Values['inRange']))
        and ((LItem.ObjectValue.Values['inRange']).ObjectValue.Values['symbolSize'].Typ <> jdtNone) then
      begin
        LVM := LItem.ObjectValue;
        Break;
      end;
    end;
  end;

  if LVM = nil then
  begin
    Exit;
  end;

  // 대상 값: dimension 열, 없으면 fallback.
  var LValues := AFallback;
  var LDimVal := LVM.Values['dimension'];
  if LDimVal.Typ in CP_JSON_NUMERIC then
  begin
    var LCol := EChartsScatterCol(ADataArr, EChartsRoundOr(LDimVal.FloatValue, -1));
    if Length(LCol) > 0 then
    begin
      LValues := LCol;
    end;
  end;

  if Length(LValues) = 0 then
  begin
    Exit;
  end;

  // 크기 범위 inRange.symbolSize = [min, max] 픽셀(지름).
  var LSzMin := 4.0;
  var LSzMax := 30.0;
  var LSzArr := JArrOrNil(LVM, 'inRange.symbolSize');
  if (LSzArr <> nil) and (LSzArr.Count >= 2)
    and (LSzArr.Values[0].Typ in CP_JSON_NUMERIC) and (LSzArr.Values[1].Typ in CP_JSON_NUMERIC) then
  begin
    LSzMin := LSzArr.Values[0].FloatValue;
    LSzMax := LSzArr.Values[1].FloatValue;
  end;

  // 값 범위 min/max(visualMap 명시 우선, 없으면 데이터 범위).
  var LMin := JNumOrDef(LVM, 'min', NaN);
  var LMax := JNumOrDef(LVM, 'max', NaN);
  if IsNan(LMin) or IsNan(LMax) then
  begin
    var LDMin := Infinity;
    var LDMax := NegInfinity;
    for var V in LValues do
    begin
      if IsNan(V) then
      begin
        Continue;
      end;

      if V < LDMin then
      begin
        LDMin := V;
      end;

      if V > LDMax then
      begin
        LDMax := V;
      end;
    end;

    if IsNan(LMin) then
    begin
      LMin := LDMin;
    end;

    if IsNan(LMax) then
    begin
      LMax := LDMax;
    end;
  end;

  SetLength(Result, Length(LValues));
  for var I := 0 to High(LValues) do
  begin
    var LT := 0.5;
    if (not IsNan(LValues[I])) and (LMax > LMin) then
    begin
      LT := (LValues[I] - LMin) / (LMax - LMin);
      LT := Max(0.0, Min(1.0, LT));
    end;

    Result[I] := LSzMin + LT * (LSzMax - LSzMin);
  end;
end;

// visualMap(piecewise, dimension:0) → X 구간 색 밴드. 대상 seriesIndex 를 out 으로.
// dimension 이 0(X)이 아니거나 pieces 가 없으면 빈 결과.
function ParseVisualMapXBands(ARoot: TJsonObject; out ASeriesIndex: Integer): TArray<TChartXBand>;
begin
  Result := nil;
  ASeriesIndex := -1;

  var LVMVal := ARoot.Values['visualMap'];
  var LVM: TJsonObject := nil;
  if JIsObj(LVMVal) then
  begin
    LVM := LVMVal.ObjectValue;
  end
  else
  if (LVMVal.Typ = jdtArray) and (LVMVal.ArrayValue.Count > 0) and (JIsObj(LVMVal.ArrayValue.Values[0])) then
  begin
    LVM := LVMVal.ArrayValue.Values[0].ObjectValue;
  end;

  if LVM = nil then
  begin
    Exit;
  end;

  // 명시적 dimension 0(X)만 X-밴드로 처리. dimension 미지정/1 은 Y 값 색상 경로.
  if not (LVM.Values['dimension'].Typ in CP_JSON_NUMERIC)
    or (EChartsRoundOr(LVM.Values['dimension'].FloatValue, -1) <> 0) then
  begin
    Exit;
  end;

  var LPieces := JArrOrNil(LVM, 'pieces');
  if LPieces = nil then
  begin
    Exit;
  end;

  ASeriesIndex := JIntOrDef(LVM, 'seriesIndex', 0);

  for var P := 0 to LPieces.Count - 1 do
  begin
    if not (JIsObj(LPieces.Values[P])) then
    begin
      Continue;
    end;

    var LPc := LPieces.Values[P].ObjectValue;
    var LBand: TChartXBand;
    LBand.XMin := -1.0e30;
    LBand.XMax := 1.0e30;
    if LPc.Values['gt'].Typ in CP_JSON_NUMERIC then
    begin
      LBand.XMin := LPc.Values['gt'].FloatValue;
    end;

    if PieceBound(LPc, 'gte').Typ in CP_JSON_NUMERIC then
    begin
      LBand.XMin := PieceBound(LPc, 'gte').FloatValue;
    end;

    if LPc.Values['lt'].Typ in CP_JSON_NUMERIC then
    begin
      LBand.XMax := LPc.Values['lt'].FloatValue;
    end;

    if PieceBound(LPc, 'lte').Typ in CP_JSON_NUMERIC then
    begin
      LBand.XMax := PieceBound(LPc, 'lte').FloatValue;
    end;

    if LPc.Values['value'].Typ in CP_JSON_NUMERIC then
    begin
      var LV := LPc.Values['value'].FloatValue;
      LBand.XMin := LV - 0.5;
      LBand.XMax := LV + 0.5;
    end;

    LBand.Color := CPParseColor(JStrOrDef(LPc, 'color', '#5470c6'), SCArgb($FF5470C6));
    Result := Result + [LBand];
  end;
end;

// visualMap piecewise pieces → 우측 범례 항목(색+라벨). 높은 구간이 위(역순). pieces 없으면 nil.
function ParseVisualMapLegend(ARoot: TJsonObject): TArray<TChartVisualMapPiece>;
begin
  Result := nil;
  var LVMVal := ARoot.Values['visualMap'];
  var LVM: TJsonObject := nil;
  if JIsObj(LVMVal) then
  begin
    LVM := LVMVal.ObjectValue;
  end
  else
  if (LVMVal.Typ = jdtArray) and (LVMVal.ArrayValue.Count > 0) and (JIsObj(LVMVal.ArrayValue.Values[0])) then
  begin
    LVM := LVMVal.ArrayValue.Values[0].ObjectValue;
  end;

  if LVM = nil then
  begin
    Exit;
  end;

  // show:false 면 범례 숨김(색상 매핑만).
  if not JBoolOrDef(LVM, 'show', True) then
  begin
    Exit;
  end;

  var LPieces := JArrOrNil(LVM, 'pieces');
  if LPieces = nil then
  begin
    Exit;
  end;

  // 역순(높은 값이 위)으로 라벨 생성
  for var P := LPieces.Count - 1 downto 0 do
  begin
    if not (JIsObj(LPieces.Values[P])) then
    begin
      Continue;
    end;

    var LPc := LPieces.Values[P].ObjectValue;
    var LGt := LPc.Values['gt'];
    var LGte := PieceBound(LPc, 'gte');
    var LLt := LPc.Values['lt'];
    var LLte := PieceBound(LPc, 'lte');
    var LLo := '';
    var LHi := '';
    if LGt.Typ in CP_JSON_NUMERIC then
    begin
      LLo := FormatMarkValue(LGt.FloatValue);
    end
    else
    if LGte.Typ in CP_JSON_NUMERIC then
    begin
      LLo := FormatMarkValue(LGte.FloatValue);
    end;

    if LLt.Typ in CP_JSON_NUMERIC then
    begin
      LHi := FormatMarkValue(LLt.FloatValue);
    end
    else
    if LLte.Typ in CP_JSON_NUMERIC then
    begin
      LHi := FormatMarkValue(LLte.FloatValue);
    end;

    var LText := '';
    if (LLo <> '') and (LHi <> '') then
    begin
      LText := LLo + ' - ' + LHi;
    end
    else
    if LLo <> '' then
    begin
      LText := '> ' + LLo;
    end
    else
    if LHi <> '' then
    begin
      LText := '< ' + LHi;
    end
    else
    if LPc.Values['label'].Typ = jdtString then
    begin
      LText := LPc.Values['label'].Value;
    end;

    var LPiece: TChartVisualMapPiece;
    LPiece.Color := CPParseColor(JStrOrDef(LPc, 'color', '#5470c6'), SCArgb($FF5470C6));
    LPiece.Text := LText;
    Result := Result + [LPiece];
  end;
end;


// graphic 컴포넌트 → 텍스트 블록/리본. text 요소 및 group(회전+text child) 지원.
procedure ParseEChartsGraphic(AFigure: TChartFigure; ARoot: TJsonObject);
begin
  var LItems := AxisObjArray(ARoot.Values['graphic']);
  var LResult: TArray<TChartGraphic>;
  for var LItem in LItems do
  begin
    var LType := JStrOrDef(LItem, 'type', '');
    var LStyle: TJsonObject := nil;
    var LRot: Double := 0;

    if LType = 'group' then
    begin
      // 그룹 회전 + 첫 text child 를 회전 텍스트로.
      if LItem.Values['rotation'].Typ in CP_JSON_NUMERIC then
      begin
        LRot := LItem.Values['rotation'].FloatValue * 180 / Pi;
      end;

      var LChildren := JArrOrNil(LItem, 'children');
      if LChildren <> nil then
      begin
        for var C := 0 to LChildren.Count - 1 do
        begin
          if (JIsObj(LChildren.Values[C]))
            and (JStrOrDef(LChildren.Values[C].ObjectValue, 'type', '') = 'text') then
          begin
            LStyle := JObjOrNil(LChildren.Values[C].ObjectValue, 'style');
            Break;
          end;
        end;
      end;
    end
    else
    if LType = 'text' then
    begin
      LStyle := JObjOrNil(LItem, 'style');
    end;

    if (LStyle = nil) or (JStrOrDef(LStyle, 'text', '') = '') then
    begin
      Continue;
    end;

    var LG: TChartGraphic;
    LG.Text := JStrOrDef(LStyle, 'text', '');
    LG.RotationDeg := LRot;
    LG.FontSize := JNumOrDef(LStyle, 'fontSize', 12);
    LG.FontBold := JStrOrDef(LStyle, 'fontWeight', '') = 'bold';
    LG.Color := CPParseColor(JStrOrDef(LStyle, 'fill', '#333333'), SCArgb($FF333333));
    // 불투명도 — style.opacity(또는 요소 opacity), 기본 1.
    LG.Opacity := JNumOrDef(LStyle, 'opacity', JNumOrDef(LItem, 'opacity', 1));

    // 위치 — left/right/top/bottom. 앵커 + 정렬.
    LG.HAlign := ctaLeft;
    if LItem.Values['right'].Typ <> jdtNone then
    begin
      LG.X01 := GraphicPos01(LItem.Values['right'], True, 760, 0.9);
      LG.HAlign := ctaRight;
    end
    else
    begin
      LG.X01 := GraphicPos01(LItem.Values['left'], False, 760, 0.1);
      if (LItem.Values['left'].Typ = jdtString) and (LItem.Values['left'].Value = 'center') then
      begin
        LG.HAlign := ctaCenter;
      end;
    end;

    if LItem.Values['bottom'].Typ <> jdtNone then
    begin
      LG.Y01 := GraphicPos01(LItem.Values['bottom'], True, 520, 0.9);
    end
    else
    begin
      LG.Y01 := GraphicPos01(LItem.Values['top'], False, 520, 0.5);
    end;

    // 배경/테두리 — group(리본)은 채움, text 블록은 연한 배경.
    LG.HasBg := False;
    if LType = 'group' then
    begin
      LG.HasBg := True;
      LG.BgColor := SCArgb($FFBDBDBD);   // 회색 리본
      LG.BorderColor := SCArgb($00000000);
      LG.Color := SCArgb($FFFFFFFF);
    end
    else
    begin
      LG.HasBg := True;
      LG.BgColor := SCArgb($F5FFFFFF);   // 반투명 흰 배경
      LG.BorderColor := SCArgb($FFCCCCCC);
    end;

    LResult := LResult + [LG];
  end;

  AFigure.Layout.Graphics := LResult;
end;

// dataZoom → 하단 슬라이더 표시 + 선택 창(start/end). slider 타입(또는 show:true)만.
procedure ParseEChartsDataZoom(AFigure: TChartFigure; ARoot: TJsonObject);
begin
  var LDZ := ARoot.Values['dataZoom'];
  var LItems := AxisObjArray(LDZ);
  for var I := 0 to High(LItems) do
  begin
    var LObj := LItems[I];
    var LType := JStrOrDef(LObj, 'type', 'slider');
    // inside 타입은 위젯이 없음(휠/드래그) → 스킵. slider(기본)만 표시.
    if LType = 'inside' then
    begin
      Continue;
    end;

    if not JBoolOrDef(LObj, 'show', True) then
    begin
      Continue;
    end;

    AFigure.Layout.ShowDataZoom := True;
    AFigure.Layout.DataZoomStart := JNumOrDef(LObj, 'start', 0);
    AFigure.Layout.DataZoomEnd := JNumOrDef(LObj, 'end', 100);
    Break;
  end;
end;

end.
