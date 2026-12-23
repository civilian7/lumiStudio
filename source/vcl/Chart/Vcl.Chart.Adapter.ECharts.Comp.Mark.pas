/// <summary>ECharts option 어댑터 — markLine/markPoint/markArea 파서.</summary>
unit Vcl.Chart.Adapter.ECharts.Comp.Mark;

interface

{$REGION 'uses'}
uses
  Vcl.Canvas,
  System.Json,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Figure;
{$ENDREGION}

/// <summary>시리즈 markLine 의 average/max/min 기준선을 AFigure 에 추가한다. 계산 기준은 AData(시리즈 값).</summary>
/// <param name="ACats">X 범주 라벨 — xAxis 에 범주 이름을 준 세로선을 인덱스로 푼다.</param>
procedure ParseEChartsMarkLine(AFigure: TChartFigure; ASeries: TJsonObject; const AData: TArray<Double>; AColor: TChartColor;
  const ACats: TArray<string>);
/// <summary>시리즈 markPoint 의 max/min 항목을 AData 에서 찾아 AFigure 에 점으로 추가한다.</summary>
/// <param name="AX">점마다의 X([x, y] 데이터). 비면 X 는 순번이다.</param>
/// <param name="ACats">X 범주 라벨 — coord·xAxis 의 범주 이름을 인덱스로 푼다.</param>
procedure ParseEChartsMarkPoint(AFigure: TChartFigure; ASeries: TJsonObject; const AData: TArray<Double>; AColor: TChartColor;
  const AX: TArray<Double>; const ACats: TArray<string>);
/// <summary>시리즈 markArea 구간을 ACats 로 X 축 인덱스에 풀어 AFigure 에 반투명 영역으로 추가한다.</summary>
procedure ParseEChartsMarkArea(AFigure: TChartFigure; ASeries: TJsonObject; const ACats: TArray<string>);

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Generics.Collections,
  Vcl.Chart.Core.Color,
  Vcl.Chart.Adapter.ECharts.Data,
  Vcl.Chart.Core.Json.Utils;
{$ENDREGION}

procedure ParseEChartsMarkLine(AFigure: TChartFigure; ASeries: TJsonObject; const AData: TArray<Double>; AColor: TChartColor;
  const ACats: TArray<string>);

  { AOwner 의 symbol(문자열 또는 [시작, 끝])에서 끝 기호를 읽어 화살표 유무를 정한다. }
  procedure ApplySymbol(var AMark: TChartMarkLine; AOwner: TJsonObject);
  begin
    var LSymbol := AOwner.Values['symbol'];
    var LEnd := '';
    if LSymbol.Typ = jdtString then
    begin
      LEnd := LSymbol.Value;
    end
    else
    if (LSymbol.Typ = jdtArray) and (LSymbol.ArrayValue.Count >= 2) then
    begin
      LEnd := LSymbol.ArrayValue.Values[1].Value;
    end;

    if LEnd <> '' then
    begin
      AMark.HasArrow := LEnd <> 'none';
    end;
  end;

  procedure ApplyLineStyle(var AMark: TChartMarkLine; AOwner: TJsonObject);
  begin
    if not JIsObj(AOwner.Values['lineStyle']) then
    begin
      Exit;
    end;

    var LStyle := JObjOrNil(AOwner, 'lineStyle');
    if LStyle.Values['color'].Typ = jdtString then
    begin
      AMark.Color := CPParseColor(LStyle.Values['color'].Value, AMark.Color);
    end;

    AMark.Width := JNumOrDef(LStyle, 'width', AMark.Width);
    if LStyle.Values['type'].Typ = jdtString then
    begin
      AMark.Dash := LineDashOf(LStyle.Values['type'].Value);
    end;
  end;

  { label 의 show·position·formatter. 적힌 것만 덮는다. }
  procedure ApplyLabel(var AMark: TChartMarkLine; AOwner: TJsonObject; var AShow: Boolean; var AFormatter: string);
  begin
    if not JIsObj(AOwner.Values['label']) then
    begin
      Exit;
    end;

    var LLabel := JObjOrNil(AOwner, 'label');
    AShow := JBoolOrDef(LLabel, 'show', AShow);
    if LLabel.Values['position'].Typ = jdtString then
    begin
      AMark.LabelPos := MarkLabelPos(LLabel.Values['position'].Value);
    end;

    if LLabel.Values['formatter'].Typ = jdtString then
    begin
      AFormatter := LLabel.Values['formatter'].Value;
    end;
  end;

  { 라벨에 적을 값 — 소수 둘째 자리까지, 범주 축의 세로선이면 범주 이름. }
  function ValueText(const AMark: TChartMarkLine): string;
  begin
    if (AMark.Dir = cpmlSegment) or IsNan(AMark.Value) or IsInfinite(AMark.Value) then
    begin
      Exit('');
    end;

    if (AMark.Dir = cpmlVertical) and (AMark.Value >= 0) and (AMark.Value < Length(ACats)) then
    begin
      Exit(ACats[Round(Int(AMark.Value))]);
    end;

    Result := FormatFloat('0.##', AMark.Value);
  end;

  { 방금 더한 기준선의 모양과 라벨 — markLine 의 것을 항목의 것이 덮는다.
    선분은 시작점 항목(AItem)이 끝점 항목(AEndItem)에 앞서되, 끝 기호는 끝점 항목의 것이다. }
  procedure StyleLast(AMarkLine, AItem, AEndItem: TJsonObject);
  begin
    var LLast := AFigure.Layout.MarkLines.Count - 1;
    var LMark := AFigure.Layout.MarkLines[LLast];
    var LShow := True;
    var LFormatter := '';
    ApplySymbol(LMark, AMarkLine);
    ApplyLineStyle(LMark, AMarkLine);
    ApplyLabel(LMark, AMarkLine, LShow, LFormatter);
    if AEndItem <> nil then
    begin
      ApplySymbol(LMark, AEndItem);
      ApplyLineStyle(LMark, AEndItem);
      ApplyLabel(LMark, AEndItem, LShow, LFormatter);
    end
    else
    begin
      ApplySymbol(LMark, AItem);
    end;

    ApplyLineStyle(LMark, AItem);
    ApplyLabel(LMark, AItem, LShow, LFormatter);

    if LFormatter <> '' then
    begin
      // {b}=이름, {c}=값(선분은 값이 없다)
      LMark.Text := LFormatter.Replace('{b}', LMark.Text).Replace('{c}', ValueText(LMark));
    end;

    if not LShow then
    begin
      LMark.Text := '';
    end;

    AFigure.Layout.MarkLines[LLast] := LMark;
  end;

begin
  var LML := ASeries.Values['markLine'];
  if not (JIsObj(LML)) then
  begin
    Exit;
  end;

  var LDataArr := JArrOrNil(LML.ObjectValue, 'data');
  if LDataArr = nil then
  begin
    Exit;
  end;

  for var I := 0 to LDataArr.Count - 1 do
  begin
    // 선분 markLine — [{coord/xAxis/yAxis, label}, {coord/xAxis/yAxis}] 쌍.
    if LDataArr.Values[I].Typ = jdtArray then
    begin
      var LPair := LDataArr.Values[I].ArrayValue;
      if (LPair.Count >= 2) and (JIsObj(LPair.Values[0])) and (JIsObj(LPair.Values[1])) then
      begin
        var LP0 := LPair.Values[0].ObjectValue;
        var LP1 := LPair.Values[1].ObjectValue;
        var LSX1: Double;
        var LSY1: Double;
        var LSX2: Double;
        var LSY2: Double;
        ResolveMarkCoord(LP0, AFigure.Layout.XAxis.Categories, LSX1, LSY1);
        ResolveMarkCoord(LP1, AFigure.Layout.XAxis.Categories, LSX2, LSY2);
        var LSName := JStrOrDef(LP0, 'name', '');
        AFigure.Layout.AddMarkSegment(LSX1, LSY1, LSX2, LSY2, LSName, AColor);
        StyleLast(LML.ObjectValue, LP0, LP1);
      end;

      Continue;
    end;

    if not (JIsObj(LDataArr.Values[I])) then
    begin
      Continue;
    end;

    var LItem := LDataArr.Values[I].ObjectValue;
    var LType := JStrOrDef(LItem, 'type', '');
    var LName := JStrOrDef(LItem, 'name', '');

    if LType = 'average' then
    begin
      var LSum := 0.0;
      var LCnt := 0;
      for var V in AData do
      begin
        if not IsNan(V) then
        begin
          LSum := LSum + V;
          Inc(LCnt);
        end;
      end;

      if LCnt > 0 then
      begin
        if LName = '' then
        begin
          LName := 'avg';
        end;

        AFigure.Layout.AddMarkLine(cpmlHorizontal, LSum / LCnt, LName, AColor);
        StyleLast(LML.ObjectValue, LItem, nil);
      end;
    end
    else
    if (LType = 'max') or (LType = 'min') then
    begin
      var LBest := NaN;
      for var V in AData do
      begin
        if IsNan(V) then
        begin
          Continue;
        end;

        if IsNan(LBest) then
        begin
          LBest := V;
        end
        else
        if LType = 'max' then
        begin
          LBest := System.Math.Max(LBest, V);
        end
        else
        begin
          LBest := System.Math.Min(LBest, V);
        end;
      end;

      if not IsNan(LBest) then
      begin
        if LName = '' then
        begin
          LName := LType;
        end;

        AFigure.Layout.AddMarkLine(cpmlHorizontal, LBest, LName, AColor);
        StyleLast(LML.ObjectValue, LItem, nil);
      end;
    end
    else
    if LItem.Values['yAxis'].Typ <> jdtNone then
    begin
      AFigure.Layout.AddMarkLine(cpmlHorizontal, JNumOrDef(LItem, 'yAxis', 0), LName, AColor);
      StyleLast(LML.ObjectValue, LItem, nil);
    end
    else
    if LItem.Values['xAxis'].Typ <> jdtNone then
    begin
      AFigure.Layout.AddMarkLine(cpmlVertical, ResolveXAxisIndex(LItem.Values['xAxis'], ACats), LName, AColor);
      StyleLast(LML.ObjectValue, LItem, nil);
    end;
  end;
end;


// series.markPoint.data → 표시점 핀(max/min/명시 좌표). 라벨은 값(value) 우선.
procedure ParseEChartsMarkPoint(AFigure: TChartFigure; ASeries: TJsonObject; const AData: TArray<Double>; AColor: TChartColor;
  const AX: TArray<Double>; const ACats: TArray<string>);
begin
  var LMP := ASeries.Values['markPoint'];
  if not (JIsObj(LMP)) then
  begin
    Exit;
  end;

  var LDataArr := JArrOrNil(LMP.ObjectValue, 'data');
  if LDataArr = nil then
  begin
    Exit;
  end;

  for var I := 0 to LDataArr.Count - 1 do
  begin
    if not (JIsObj(LDataArr.Values[I])) then
    begin
      Continue;
    end;

    var LItem := LDataArr.Values[I].ObjectValue;
    var LType := JStrOrDef(LItem, 'type', '');

    if (LType = 'max') or (LType = 'min') then
    begin
      // 최대/최소값의 인덱스를 찾아 그 위치에 핀
      var LBestIdx := -1;
      var LBest := NaN;
      for var K := 0 to High(AData) do
      begin
        if IsNan(AData[K]) then
        begin
          Continue;
        end;

        if (LBestIdx < 0)
          or ((LType = 'max') and (AData[K] > LBest))
          or ((LType = 'min') and (AData[K] < LBest)) then
        begin
          LBest := AData[K];
          LBestIdx := K;
        end;
      end;

      if LBestIdx >= 0 then
      begin
        // [x, y] 데이터면 그 점의 X, 아니면 순번(범주 축).
        var LPx: Double := LBestIdx;
        if LBestIdx <= High(AX) then
        begin
          LPx := AX[LBestIdx];
        end;

        AFigure.Layout.AddMarkPoint(LPx, LBest, FormatMarkValue(LBest), AColor);
      end;
    end
    else
    begin
      // 명시 좌표 — coord:[x, y] 또는 xAxis/yAxis. X 의 범주 이름은 인덱스로 푼다. 라벨은 value 있으면 값, 없으면 name.
      var LX: Double;
      var LY: Double;
      ResolveMarkCoord(LItem, ACats, LX, LY);
      var LTxt := '';
      if LItem.Values['value'].Typ <> jdtNone then
      begin
        LTxt := FormatMarkValue(JNumOrDef(LItem, 'value', 0));
      end
      else
      begin
        LTxt := JStrOrDef(LItem, 'name', '');
      end;

      AFigure.Layout.AddMarkPoint(LX, LY, LTxt, AColor);
    end;
  end;
end;

// series.markArea.data → 표시영역([{name,xAxis},{xAxis}] 쌍). 라벨은 범주면 인덱스로 해석.
procedure ParseEChartsMarkArea(AFigure: TChartFigure; ASeries: TJsonObject; const ACats: TArray<string>);
begin
  var LMA := ASeries.Values['markArea'];
  if not (JIsObj(LMA)) then
  begin
    Exit;
  end;

  var LColor := SCArgb($66FFADB1);   // 기본 반투명 분홍
  var LIS := LMA.ObjectValue.Values['itemStyle'];
  if JIsObj(LIS) then
  begin
    LColor := CPParseColor(JStrOrDef(LIS.ObjectValue, 'color', ''), LColor);
  end;

  var LDataArr := JArrOrNil(LMA.ObjectValue, 'data');
  if LDataArr = nil then
  begin
    Exit;
  end;

  for var I := 0 to LDataArr.Count - 1 do
  begin
    if not (LDataArr.Values[I].Typ = jdtArray) then
    begin
      Continue;
    end;

    var LPair := LDataArr.Values[I].ArrayValue;
    if (LPair.Count < 2) or not (JIsObj(LPair.Values[0])) or not (JIsObj(LPair.Values[1])) then
    begin
      Continue;
    end;

    var LStart := LPair.Values[0].ObjectValue;
    var LEnd := LPair.Values[1].ObjectValue;
    var LX0 := ResolveXAxisIndex(LStart.Values['xAxis'], ACats);
    var LX1 := ResolveXAxisIndex(LEnd.Values['xAxis'], ACats);
    var LName := JStrOrDef(LStart, 'name', '');
    if LName = '' then
    begin
      LName := JStrOrDef(LEnd, 'name', '');
    end;

    // 항목별 itemStyle.color 우선
    var LItemColor := LColor;
    if JIsObj(LStart.Values['itemStyle']) then
    begin
      LItemColor := CPParseColor(JStrOrDef(JObjOrNil(LStart, 'itemStyle'), 'color', ''), LColor);
    end;

    AFigure.Layout.AddMarkArea(LX0, LX1, LName, LItemColor);
  end;
end;

end.
