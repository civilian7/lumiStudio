/// <summary>ECharts option 어댑터 — JSON DOM 추출기 + 공유 타입(TChartESeries/TChartDataset) + 공통 시리즈 파서.
/// figure 방출 헬퍼(Emit*)도 여기 있다. 마크라인 등 컴포넌트 파서는 Comp.* 유닛에 있다.</summary>
unit Vcl.Chart.Adapter.ECharts.Data;

interface

{$REGION 'uses'}
uses
  Vcl.Canvas,
  System.Json,
  System.Generics.Collections,
  Vcl.Chart.Core.Types,
  Vcl.Chart.Core.Trace,
  Vcl.Chart.Core.Figure;
{$ENDREGION}

type
  /// <summary>ECharts 시리즈 1개를 파싱한 결과. 공통 속성과 종류별 옵션을 담는다.</summary>
  TChartESeries = record
    Name: string;
    SType: string;
    Data: TArray<Double>;
    Stack: string;
    IsArea: Boolean;
    HideLine: Boolean;      // lineStyle.opacity=0 (밴드 투명 base)
    VRight: Boolean;        // yAxisIndex>=1 (보조 우측 y축)
    Transparent: Boolean;   // itemStyle.color='transparent' (waterfall placeholder)
    HTop: Boolean;          // xAxisIndex>=1 (상단 X축 사용)
    Smooth: Boolean;        // smooth=true (부드러운 곡선)
    ShowSymbol: Boolean;    // 라인 포인트 마커 표시(기본 true, showSymbol:false 면 숨김)
    AreaOpacity: Double;    // areaStyle.opacity (0..1, 기본 0.7)
    Gradient: Boolean;      // areaStyle.color 가 선형 그라디언트
    GradColor2: TChartColor;   // 그라디언트 하단 색
    XBands: TArray<TChartXBand>;  // visualMap piecewise(dim0) → X 구간 색
    LineGradient: Boolean;     // lineStyle.color 가 선형 그라디언트
    LineGradColor2: TChartColor;  // 라인 그라디언트 끝 색(Color=시작)
    LineGradHorizontal: Boolean;  // 라인 그라디언트 방향 True=가로/False=세로
    SegColors: TArray<TChartColor>;  // visualMap 이 Y 값으로 매핑한 포인트별 선 색
    EndLabel: Boolean;            // series.endLabel.show — 라인 끝 'Name: 값' 라벨
    SymbolShape: TChartSymbolShape;  // series.symbol
    SymbolSize: Double;           // series.symbolSize(단일)
    HasSymbolSize: Boolean;
    MarkerColor: TChartColor;        // itemStyle.color(마커 채움)
    HasMarkerColor: Boolean;
    BorderColor: TChartColor;        // itemStyle.borderColor
    BorderWidth: Double;          // itemStyle.borderWidth
    LineWidth: Double;            // lineStyle.width
    HasLineWidth: Boolean;
    LineDash: TChartLineDash;        // lineStyle.type
    Step: TChartStepMode;            // series.step
    Horizontal: Boolean;          // yAxis category(라인) → X=값, Y=범주인덱스로 swap
    ShowBackground: Boolean;      // series.showBackground — 막대 뒤 축 전체 배경 트랙
    BackgroundColor: TChartColor;    // backgroundStyle.color
    PointColors: TArray<TChartColor>;  // 데이터 포인트별 itemStyle.color(막대 개별 색). nil/0=시리즈 기본색.
    Color: TChartColor;
    ShowLabels: Boolean;          // label.show — 막대에 값을 적는다
    LabelPosition: TChartBarLabelPos;  // label.position
    LabelFormat: string;          // label.formatter({a}·{b}·{c}). 함수는 무시
    LabelColor: TChartColor;         // label.color. 0=자동
    LabelFontSize: Double;        // label.fontSize. 0=기본
  end;

  // 셀은 원본 DOM 을 참조(소유하지 않음). 배열 행·객체 행 모두 헤더 순서로 정규화.
  /// <summary>dataset.source 의 헤더와 행. 주의: 셀은 원본 JSON 을 참조만 하므로 원본 DOM 이 살아 있는 동안만 쓴다.</summary>
  TChartDataset = record
    Header: TArray<string>;
    Rows: TArray<TArray<TJsonDataValueHelper>>;
  end;

/// <summary>data 를 숫자 배열로 바꾼다. 원소는 숫자 또는 value 키를 가진 객체다.</summary>
function EChartsNumData(AArr: TJsonArray): TArray<Double>;
/// <summary>data 포인트별 itemStyle.color 배열을 돌려준다. 개별 색이 하나도 없으면 nil.</summary>
function EChartsPointColors(AArr: TJsonArray): TArray<TChartColor>;
/// <summary>pie data [value·name 객체] 를 값 배열과 이름 배열로 나눈다.</summary>
procedure EChartsPieData(AArr: TJsonArray; out AValues: TArray<Double>; out ALabels: TArray<string>);
/// <summary>scatter data [[x, y], ...] 를 X 배열과 Y 배열로 나눈다.</summary>
procedure EChartsScatterData(AArr: TJsonArray; out AX, AY: TArray<Double>);
/// <summary>scatter 점 배열에서 ACol 번째 성분을 숫자 배열로 뽑는다. 값이 없으면 NaN.</summary>
function EChartsScatterCol(AArr: TJsonArray; ACol: Integer): TArray<Double>;
/// <summary>마크 라벨용 값 문자열을 만든다. 정수면 소수부 없이, 아니면 소수 둘째 자리까지 쓴다.</summary>
function FormatMarkValue(AValue: Double): string;
/// <summary>JSON 숫자를 반올림한 정수로 바꾼다. NaN·Inf·Integer 범위 밖이면 ADefault.</summary>
/// <remarks>주의: 옵션의 숫자는 바깥에서 오므로 Round 를 바로 부르지 않는다 — 1e30 같은 값에 EInvalidOp 가
/// 나고, FromJson 의 관용 except 가 그것을 삼켜 <b>차트 전체가 빈 figure</b> 가 된다.</remarks>
function EChartsRoundOr(AValue: Double; ADefault: Integer): Integer;
/// <summary>버블 값을 sqrt 로 정규화해 지름 6..40 px 배열로 만든다. 값이 없으면 nil.</summary>
function EChartsBubbleSizes(const AZ: TArray<Double>): TArray<Double>;
/// <summary>data 가 [[x, y], ...] 숫자쌍 형식(값축 라인)인지 판정한다.</summary>
function EChartsIsPairData(AArr: TJsonArray): Boolean;
/// <summary>xAxis.data 의 범주 라벨 배열을 돌려준다. xAxis 는 객체 또는 객체 배열이다.</summary>
function EChartsCategories(ARoot: TJsonObject): TArray<string>;
/// <summary>[라벨, 값] 쌍 데이터의 첫 원소를 범주 라벨로 뽑는다. 모든 항목이 배열이 아니면 nil.</summary>
function EChartsPairLabels(AArr: TJsonArray): TArray<string>;
/// <summary>candlestick data [[open, close, low, high], ...] 를 O·H·L·C 배열로 나눈다.</summary>
procedure EChartsOHLC(AArr: TJsonArray; out AO, AH, AL, AC: TArray<Double>);
/// <summary>treemap·sunburst data 의 최상위 value 배열을 돌려준다.</summary>
function EChartsTopValues(AArr: TJsonArray): TArray<Double>;
/// <summary>radar 지표 라벨(root.radar.indicator)과 첫 data 의 값을 돌려준다.</summary>
procedure EChartsRadar(ARoot, ASeries: TJsonObject; out AValues: TArray<Double>; out ALabels: TArray<string>);
/// <summary>radar 시리즈의 모든 data 엔트리를 값셋·이름·지표 라벨로 나눈다.</summary>
procedure EChartsRadarSets(ARoot, ASeries: TJsonObject;
  out AValueSets: TArray<TArray<Double>>; out ANames: TArray<string>; out ALabels: TArray<string>);
/// <summary>링크의 source·target 값(이름 또는 인덱스)을 노드 인덱스로 바꾼다.</summary>
function ResolveNode(AVal: TJsonDataValueHelper; ADict: TDictionary<string, Integer>; ACount: Integer): Integer;
/// <summary>graph·sankey 의 노드 배열 — data, 없으면 그 별칭 nodes. 둘 다 없으면 nil.</summary>
function EChartsGraphNodes(ASeries: TJsonObject): TJsonArray;
/// <summary>
///   radar 지표의 min·max(root.radar.indicator). 지표가 모두 max 를 가질 때만 True —
///   하나라도 없으면 ECharts 가 그 축을 데이터로 정하므로 값을 정규화하지 않는다.
/// </summary>
function EChartsRadarBounds(ARoot: TJsonObject; out AMin, AMax: TArray<Double>): Boolean;
/// <summary>sankey·graph 의 노드와 링크를 소스·타깃 인덱스, 값, 라벨 배열로 바꾼다.</summary>
procedure EChartsNodeLinks(ASeries: TJsonObject; out ASrc, ATgt, AVal: TArray<Double>; out ALabels: TArray<string>);

/// <summary>dataset.source 를 헤더와 데이터 행으로 읽는다.</summary>
function ReadEChartsDataset(ARoot: TJsonObject): TChartDataset;
/// <summary>dimension 이름 또는 인덱스를 열 인덱스로 바꾼다. 해석하지 못하면 ADefault 를 돌려준다.</summary>
function DatasetDimIndex(const AHeader: TArray<string>; AVal: TJsonDataValueHelper; ADefault: Integer): Integer;
/// <summary>데이터셋 열 ACol 을 숫자 배열로 뽑는다.</summary>
function DatasetColNum(const ARows: TArray<TArray<TJsonDataValueHelper>>; ACol: Integer): TArray<Double>;
/// <summary>데이터셋 열 ACol 을 문자열 배열로 뽑는다.</summary>
function DatasetColStr(const ARows: TArray<TArray<TJsonDataValueHelper>>; ACol: Integer): TArray<string>;
/// <summary>데이터셋 행 ARowIdx 의 AStartCol 부터 값을 숫자 배열로 뽑는다. seriesLayoutBy: 'row' 용.</summary>
function DatasetRowNum(const ARows: TArray<TArray<TJsonDataValueHelper>>; ARowIdx, AStartCol: Integer): TArray<Double>;

/// <summary>xAxis 값(범주 라벨 또는 인덱스)을 도메인 X 인덱스로 바꾼다.</summary>
function ResolveXAxisIndex(AVal: TJsonDataValueHelper; const ACats: TArray<string>): Double;
/// <summary>markLine 좌표(coord 또는 xAxis·yAxis)를 도메인 (X, Y) 로 바꾼다. 범주 라벨은 ACats 로 해석한다.</summary>
procedure ResolveMarkCoord(AObj: TJsonObject; const ACats: TArray<string>; out AX, AY: Double);
/// <summary>series.symbol 문자열을 TChartSymbolShape 로 바꾼다.</summary>
function SymbolShape(const S: string): TChartSymbolShape;
/// <summary>lineStyle.type 문자열을 TChartLineDash 로 바꾼다.</summary>
function LineDashOf(const S: string): TChartLineDash;
/// <summary>series.step 값(start·middle·end 문자열 또는 true)을 TChartStepMode 로 바꾼다.</summary>
function StepModeOf(AVal: TJsonDataValueHelper): TChartStepMode;
/// <summary>markLine label.position 문자열을 TChartMarkLabelPos 로 바꾼다.</summary>
function MarkLabelPos(const S: string): TChartMarkLabelPos;

/// <summary>AObj[AKey] 가 'NN%' 문자열이면 0..1 비율로 AVal 에 넣고 True 를 돌려준다. 그 밖(AObj 가 nil 포함)이면 False.</summary>
function GridPct(AObj: TJsonObject; const AKey: string; out AVal: Double): Boolean;
/// <summary>xAxis·yAxis 값(객체 또는 객체 배열)을 객체 배열로 바꾼다.</summary>
function AxisObjArray(AVal: TJsonDataValueHelper): TArray<TJsonObject>;
/// <summary>graphic 위치 값(%·center·middle·px)을 0..1 로 정규화한다. AOpposite 면 1-비율로 뒤집는다.</summary>
function GraphicPos01(AVal: TJsonDataValueHelper; AOpposite: Boolean; ANominal, AFallback: Double): Double;

/// <summary>series 1개의 공통 속성을 TChartESeries 로 파싱한다. Data·XBands·SegColors·Horizontal 은 호출자가 채운다.</summary>
function ParseCommonSeries(ASeries: TJsonObject; ASeriesIndex: Integer): TChartESeries;

/// <summary>시리즈 1개를 line·area 트레이스로 Figure 에 추가한다. AY 는 누적된 값이다.</summary>
procedure EmitEChartsSeries(AFigure: TChartFigure; const ARec: TChartESeries; const AY: TArray<Double>);
/// <summary>면적 밴드를 ABase(하단)에서 ATop(상단) 사이로 Figure 에 추가한다.</summary>
procedure EmitEChartsBand(AFigure: TChartFigure; const ARec: TChartESeries; const ATop, ABase: TArray<Double>);
/// <summary>bar 시리즈를 Figure 에 추가한다. 비스택은 그룹으로 묶고, 같은 stack 은 Base 를 누적한다.</summary>
procedure EmitEChartsBars(AFigure: TChartFigure; ABars: TList<TChartESeries>; AHoriz: Boolean);

/// <summary>tree 계층 name·children 객체 을 DFS 로 펼쳐 부모 인덱스와 라벨 배열에 채운다.</summary>
procedure FlattenTreeNode(ANode: TJsonObject; AParent: Integer; var AParents: TArray<Double>; var ALabels: TArray<string>);
/// <summary>sunburst·treemap 의 루트 배열(name·value·children 객체)을 DFS 로 펼쳐 부모 인덱스(루트는 -1),
/// 값, 라벨 배열로 돌려준다. 객체가 아닌 원소는 건너뛴다.</summary>
procedure FlattenSunburstRoots(ARoots: TJsonArray; out AParents, AValues: TArray<Double>; out ALabels: TArray<string>);

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Vcl.Chart.Core.Color,
  Vcl.Chart.Core.Json.Utils;
{$ENDREGION}

function EChartsNumData(AArr: TJsonArray): TArray<Double>;
begin
  Result := nil;
  if AArr = nil then
  begin
    Exit;
  end;

  SetLength(Result, AArr.Count);
  for var I := 0 to AArr.Count - 1 do
  begin
    var LItem := AArr.Values[I];
    if LItem.Typ in CP_JSON_NUMERIC then
    begin
      Result[I] := LItem.FloatValue;
    end
    else
    if JIsObj(LItem) then
    begin
      var LV := LItem.ObjectValue.Values['value'];
      if LV.Typ in CP_JSON_NUMERIC then
      begin
        Result[I] := LV.FloatValue;
      end
      else
      begin
        Result[I] := NaN;
      end;
    end
    else
    if LItem.Typ = jdtArray then
    begin
      // [라벨, 값] 또는 [x, y] 쌍 — 값(2번째 원소)이 숫자면 사용(category/time 축 라인)
      var LPair := LItem.ArrayValue;
      if (LPair.Count >= 2) and (LPair.Values[1].Typ in CP_JSON_NUMERIC) then
      begin
        Result[I] := LPair.Values[1].FloatValue;
      end
      else
      begin
        Result[I] := NaN;
      end;
    end
    else
    begin
      Result[I] := NaN;
    end;
  end;
end;

function EChartsPointColors(AArr: TJsonArray): TArray<TChartColor>;
begin
  Result := nil;
  if AArr = nil then
  begin
    Exit;
  end;

  var LAny := False;
  SetLength(Result, AArr.Count);
  for var I := 0 to AArr.Count - 1 do
  begin
    Result[I] := SCArgb(0);
    if JIsObj(AArr.Values[I]) then
    begin
      var LIS := AArr.Values[I].ObjectValue.Values['itemStyle'];
      if JIsObj(LIS) then
      begin
        var LC := JStrOrDef(LIS.ObjectValue, 'color', '');
        if (LC <> '') and not SameText(LC, 'transparent') then
        begin
          Result[I] := CPParseColor(LC, SCArgb(0));
          if Result[I] <> SCArgb(0) then
          begin
            LAny := True;
          end;
        end;
      end;
    end;
  end;

  // 개별 색이 하나도 없으면 nil(시리즈 기본색 사용)
  if not LAny then
  begin
    Result := nil;
  end;
end;

procedure EChartsPieData(AArr: TJsonArray; out AValues: TArray<Double>; out ALabels: TArray<string>);
begin
  AValues := nil;
  ALabels := nil;
  if AArr = nil then
  begin
    Exit;
  end;

  SetLength(AValues, AArr.Count);
  SetLength(ALabels, AArr.Count);
  for var I := 0 to AArr.Count - 1 do
  begin
    var LItem := AArr.Values[I];
    if JIsObj(LItem) then
    begin
      AValues[I] := JNumOrDef(LItem.ObjectValue, 'value', 0);
      ALabels[I] := JStrOrDef(LItem.ObjectValue, 'name', '');
    end
    else
    if LItem.Typ in CP_JSON_NUMERIC then
    begin
      AValues[I] := LItem.FloatValue;
    end;
  end;
end;

procedure EChartsScatterData(AArr: TJsonArray; out AX, AY: TArray<Double>);
begin
  AX := nil;
  AY := nil;
  if AArr = nil then
  begin
    Exit;
  end;

  SetLength(AX, AArr.Count);
  SetLength(AY, AArr.Count);
  for var I := 0 to AArr.Count - 1 do
  begin
    AX[I] := NaN;
    AY[I] := NaN;
    // 원소 꼴: [x, y] · {value: [x, y]} · 스칼라 v · {value: v} — 스칼라는 X 가 순번(범주 축)이다.
    var LItem := AArr.Values[I];
    if JIsObj(LItem) then
    begin
      LItem := JValOf(LItem.ObjectValue, 'value');
    end;

    if LItem.Typ in CP_JSON_NUMERIC then
    begin
      AX[I] := I;
      AY[I] := LItem.FloatValue;
    end
    else
    if (LItem.Typ = jdtArray) and (LItem.ArrayValue.Count >= 2) then
    begin
      var LPair := LItem.ArrayValue;
      if LPair.Values[0].Typ in CP_JSON_NUMERIC then
      begin
        AX[I] := LPair.Values[0].FloatValue;
      end;

      if LPair.Values[1].Typ in CP_JSON_NUMERIC then
      begin
        AY[I] := LPair.Values[1].FloatValue;
      end;
    end;
  end;
end;

function EChartsScatterCol(AArr: TJsonArray; ACol: Integer): TArray<Double>;
begin
  Result := nil;
  if AArr = nil then
  begin
    Exit;
  end;

  SetLength(Result, AArr.Count);
  for var I := 0 to AArr.Count - 1 do
  begin
    Result[I] := NaN;
    if AArr.Values[I].Typ = jdtArray then
    begin
      var LP := AArr.Values[I].ArrayValue;
      if (ACol >= 0) and (ACol < LP.Count) and (LP.Values[ACol].Typ in CP_JSON_NUMERIC) then
      begin
        Result[I] := LP.Values[ACol].FloatValue;
      end;
    end;
  end;
end;

function EChartsRoundOr(AValue: Double; ADefault: Integer): Integer;
begin
  if IsNan(AValue) or (AValue < -MaxInt) or (AValue > MaxInt) then
  begin
    Exit(ADefault);
  end;

  Result := Round(AValue);
end;

function FormatMarkValue(AValue: Double): string;
begin
  // 주의: Trunc 는 Int64 밖(1e19 이상·Inf)에서 EInvalidOp 다 — 그런 값은 정수 꼴로 찍지 않는다.
  if (Abs(AValue) < 1e15) and SameValue(AValue, Int(AValue)) then
  begin
    Result := IntToStr(Trunc(AValue));
  end
  else
  begin
    Result := Format('%.2f', [AValue], TFormatSettings.Invariant);
  end;
end;

function EChartsBubbleSizes(const AZ: TArray<Double>): TArray<Double>;
begin
  Result := nil;
  var LMin := Infinity;
  var LMax := -Infinity;
  var LAny := False;
  for var V in AZ do
  begin
    if not IsNan(V) then
    begin
      LAny := True;
      LMin := Min(LMin, V);
      LMax := Max(LMax, V);
    end;
  end;

  if not LAny then
  begin
    Exit;
  end;

  SetLength(Result, Length(AZ));
  for var I := 0 to High(AZ) do
  begin
    Result[I] := 6;
    if IsNan(AZ[I]) then
    begin
      Continue;
    end;

    var LT := 0.0;
    if LMax > LMin then
    begin
      LT := Sqrt((AZ[I] - LMin) / (LMax - LMin));
    end;

    Result[I] := 6 + LT * 34;   // 6..40 px
  end;
end;

function EChartsIsPairData(AArr: TJsonArray): Boolean;
begin
  Result := False;
  if (AArr = nil) or (AArr.Count = 0) then
  begin
    Exit;
  end;

  if (AArr.Values[0].Typ = jdtArray) and (AArr.Values[0].ArrayValue.Count >= 2)
    and (AArr.Values[0].ArrayValue.Values[0].Typ in CP_JSON_NUMERIC)
    and (AArr.Values[0].ArrayValue.Values[1].Typ in CP_JSON_NUMERIC) then
  begin
    Result := True;
  end;
end;

function EChartsCategories(ARoot: TJsonObject): TArray<string>;
begin
  Result := nil;
  var LAxis := ARoot.Values['xAxis'];
  var LObj: TJsonObject := nil;
  if LAxis.Typ = jdtArray then
  begin
    if LAxis.ArrayValue.Count > 0 then
    begin
      LObj := LAxis.ArrayValue.Values[0].ObjectValue;
    end;
  end
  else
  if JIsObj(LAxis) then
  begin
    LObj := LAxis.ObjectValue;
  end;

  if LObj <> nil then
  begin
    Result := ReadStrArray(JArrOrNil(LObj, 'data'));
  end;
end;

function EChartsPairLabels(AArr: TJsonArray): TArray<string>;
begin
  Result := nil;
  if (AArr = nil) or (AArr.Count = 0) then
  begin
    Exit;
  end;

  SetLength(Result, AArr.Count);
  for var I := 0 to AArr.Count - 1 do
  begin
    if not ((AArr.Values[I].Typ = jdtArray) and (AArr.Values[I].ArrayValue.Count >= 1)) then
    begin
      Exit(nil);   // 쌍 데이터가 아니면 범주 라벨 없음
    end;

    // 주의: 배열·객체 칸에 Value 를 쓰면 캐스트 예외다 — 스칼라만 라벨로 읽는다.
    var LFirst := AArr.Values[I].ArrayValue.Values[0];
    if not (LFirst.Typ in [jdtNone, jdtArray, jdtObject]) then
    begin
      Result[I] := LFirst.Value;
    end;
  end;
end;

procedure EChartsOHLC(AArr: TJsonArray; out AO, AH, AL, AC: TArray<Double>);
begin
  var LN := 0;
  if AArr <> nil then
  begin
    LN := AArr.Count;
  end;

  SetLength(AO, LN);
  SetLength(AH, LN);
  SetLength(AL, LN);
  SetLength(AC, LN);
  for var I := 0 to LN - 1 do
  begin
    // 빈 값('-'·null·짧은 행)은 0 이 아니라 NaN — 0 이면 0 까지 내려가는 봉이 그려진다.
    AO[I] := NaN;
    AH[I] := NaN;
    AL[I] := NaN;
    AC[I] := NaN;
    if (AArr.Values[I].Typ = jdtArray) and (AArr.Values[I].ArrayValue.Count >= 4) then
    begin
      var LD := AArr.Values[I].ArrayValue;
      { 주의: [o,c,l,h] 와 [date,o,c,l,h] 는 <b>원소 수</b>로만 가른다 — 선두가 숫자가 아니라고 밀면
        ['-','-','-','-'] 같은 빈 봉에서 5번째 칸을 읽어 예외가 나고, 관용 파싱이 그것을 삼켜 차트가 통째로 빈다. }
      var LOff := 0;
      if LD.Count >= 5 then
      begin
        LOff := 1;
      end;

      if LD.Values[LOff].Typ in CP_JSON_NUMERIC then
      begin
        AO[I] := LD.Values[LOff].FloatValue;
      end;

      if LD.Values[LOff + 1].Typ in CP_JSON_NUMERIC then
      begin
        AC[I] := LD.Values[LOff + 1].FloatValue;
      end;

      if LD.Values[LOff + 2].Typ in CP_JSON_NUMERIC then
      begin
        AL[I] := LD.Values[LOff + 2].FloatValue;
      end;

      if LD.Values[LOff + 3].Typ in CP_JSON_NUMERIC then
      begin
        AH[I] := LD.Values[LOff + 3].FloatValue;
      end;
    end;
  end;
end;

function EChartsTopValues(AArr: TJsonArray): TArray<Double>;
begin
  Result := nil;
  if AArr = nil then
  begin
    Exit;
  end;

  SetLength(Result, AArr.Count);
  for var I := 0 to AArr.Count - 1 do
  begin
    if JIsObj(AArr.Values[I]) then
    begin
      Result[I] := JNumOrDef(AArr.Values[I].ObjectValue, 'value', 0);
    end
    else
    if AArr.Values[I].Typ in CP_JSON_NUMERIC then
    begin
      Result[I] := AArr.Values[I].FloatValue;
    end;
  end;
end;

procedure EChartsRadar(ARoot, ASeries: TJsonObject; out AValues: TArray<Double>; out ALabels: TArray<string>);
begin
  AValues := nil;
  ALabels := nil;

  var LRadar := ARoot.Values['radar'];
  var LRObj: TJsonObject := nil;
  if LRadar.Typ = jdtArray then
  begin
    if LRadar.ArrayValue.Count > 0 then
    begin
      LRObj := LRadar.ArrayValue.Values[0].ObjectValue;
    end;
  end
  else
  if JIsObj(LRadar) then
  begin
    LRObj := LRadar.ObjectValue;
  end;

  if LRObj <> nil then
  begin
    var LInd := JArrOrNil(LRObj, 'indicator');
    if LInd <> nil then
    begin
      SetLength(ALabels, LInd.Count);
      for var I := 0 to LInd.Count - 1 do
      begin
        if JIsObj(LInd.Values[I]) then
        begin
          var LNm := JStrOrDef(LInd.Values[I].ObjectValue, 'name', '');
          if LNm = '' then
          begin
            LNm := JStrOrDef(LInd.Values[I].ObjectValue, 'text', '');
          end;

          ALabels[I] := LNm;
        end;
      end;
    end;
  end;

  var LData := JArrOrNil(ASeries, 'data');
  if (LData <> nil) and (LData.Count > 0) and (JIsObj(LData.Values[0])) then
  begin
    AValues := ReadNumArray(JArrOrNil(LData.Values[0].ObjectValue, 'value'));
  end;
end;

procedure EChartsRadarSets(ARoot, ASeries: TJsonObject;
  out AValueSets: TArray<TArray<Double>>; out ANames: TArray<string>; out ALabels: TArray<string>);
begin
  AValueSets := nil;
  ANames := nil;
  var LDummy: TArray<Double>;
  EChartsRadar(ARoot, ASeries, LDummy, ALabels);   // 라벨(지표) 재사용

  var LData := JArrOrNil(ASeries, 'data');
  if LData = nil then
  begin
    Exit;
  end;

  for var I := 0 to LData.Count - 1 do
  begin
    if not (JIsObj(LData.Values[I])) then
    begin
      Continue;
    end;

    var LEntry := LData.Values[I].ObjectValue;
    var LVals := ReadNumArray(JArrOrNil(LEntry, 'value'));
    if Length(LVals) > 0 then
    begin
      AValueSets := AValueSets + [LVals];
      ANames := ANames + [JStrOrDef(LEntry, 'name', '')];
    end;
  end;
end;

function ResolveNode(AVal: TJsonDataValueHelper; ADict: TDictionary<string, Integer>; ACount: Integer): Integer;
begin
  Result := -1;
  if AVal.Typ in CP_JSON_NUMERIC then
  begin
    // 노드 수 밖의 인덱스는 없는 노드다 — 렌더러가 그 인덱스로 노드 배열을 읽는다.
    var LIdx := EChartsRoundOr(AVal.FloatValue, -1);
    if (LIdx >= 0) and (LIdx < ACount) then
    begin
      Result := LIdx;
    end;
  end
  else
  if AVal.Typ = jdtString then
  begin
    var LI: Integer;
    if ADict.TryGetValue(AVal.Value, LI) then
    begin
      Result := LI;
    end;
  end;
end;

function EChartsGraphNodes(ASeries: TJsonObject): TJsonArray;
begin
  Result := JArrOrNil(ASeries, 'data');
  if Result = nil then
  begin
    Result := JArrOrNil(ASeries, 'nodes');
  end;
end;

function EChartsRadarBounds(ARoot: TJsonObject; out AMin, AMax: TArray<Double>): Boolean;
begin
  AMin := nil;
  AMax := nil;
  Result := False;

  var LRadar := ARoot.Values['radar'];
  var LRObj: TJsonObject := nil;
  if (LRadar.Typ = jdtArray) and (LRadar.ArrayValue.Count > 0) and JIsObj(LRadar.ArrayValue.Values[0]) then
  begin
    LRObj := LRadar.ArrayValue.Values[0].ObjectValue;
  end
  else
  if JIsObj(LRadar) then
  begin
    LRObj := LRadar.ObjectValue;
  end;

  var LInd := JArrOrNil(LRObj, 'indicator');
  if (LInd = nil) or (LInd.Count = 0) then
  begin
    Exit;
  end;

  SetLength(AMin, LInd.Count);
  SetLength(AMax, LInd.Count);
  for var I := 0 to LInd.Count - 1 do
  begin
    if not JIsObj(LInd.Values[I]) then
    begin
      Exit;
    end;

    var LO := LInd.Values[I].ObjectValue;
    if not (LO.Values['max'].Typ in CP_JSON_NUMERIC) then
    begin
      Exit;
    end;

    AMax[I] := LO.Values['max'].FloatValue;
    AMin[I] := JNumOrDef(LO, 'min', 0);
    if AMax[I] <= AMin[I] then
    begin
      Exit;
    end;
  end;

  Result := True;
end;

procedure EChartsNodeLinks(ASeries: TJsonObject; out ASrc, ATgt, AVal: TArray<Double>; out ALabels: TArray<string>);
begin
  ASrc := nil;
  ATgt := nil;
  AVal := nil;
  ALabels := nil;

  var LDict := TDictionary<string, Integer>.Create;
  try
    var LNodes := EChartsGraphNodes(ASeries);
    if LNodes <> nil then
    begin
      SetLength(ALabels, LNodes.Count);
      for var I := 0 to LNodes.Count - 1 do
      begin
        var LNm := IntToStr(I);
        if JIsObj(LNodes.Values[I]) then
        begin
          var LN := JStrOrDef(LNodes.Values[I].ObjectValue, 'name', '');
          if LN <> '' then
          begin
            LNm := LN;
          end;
        end;

        ALabels[I] := LNm;
        LDict.AddOrSetValue(LNm, I);
      end;
    end;

    var LLinks := JArrOrNil(ASeries, 'links');
    if LLinks = nil then
    begin
      LLinks := JArrOrNil(ASeries, 'edges');   // ECharts 별칭
    end;

    if LLinks <> nil then
    begin
      SetLength(ASrc, LLinks.Count);
      SetLength(ATgt, LLinks.Count);
      SetLength(AVal, LLinks.Count);
      var LN := 0;
      for var I := 0 to LLinks.Count - 1 do
      begin
        if not (JIsObj(LLinks.Values[I])) then
        begin
          Continue;
        end;

        var LLk := LLinks.Values[I].ObjectValue;
        var LSi := ResolveNode(LLk.Values['source'], LDict, Length(ALabels));
        var LTi := ResolveNode(LLk.Values['target'], LDict, Length(ALabels));
        if (LSi >= 0) and (LTi >= 0) then
        begin
          ASrc[LN] := LSi;
          ATgt[LN] := LTi;
          AVal[LN] := JNumOrDef(LLk, 'value', 1);
          Inc(LN);
        end;
      end;

      SetLength(ASrc, LN);
      SetLength(ATgt, LN);
      SetLength(AVal, LN);
    end;
  finally
    LDict.Free;
  end;
end;

function ReadEChartsDataset(ARoot: TJsonObject): TChartDataset;
begin
  Result.Header := nil;
  Result.Rows := nil;
  var LDsVal := ARoot.Values['dataset'];
  var LDsObj: TJsonObject := nil;
  if JIsObj(LDsVal) then
  begin
    LDsObj := LDsVal.ObjectValue;
  end
  else
  if (LDsVal.Typ = jdtArray) and (LDsVal.ArrayValue.Count > 0)
    and (JIsObj(LDsVal.ArrayValue.Values[0])) then
  begin
    LDsObj := LDsVal.ArrayValue.Values[0].ObjectValue;   // 변환 없는 원본 dataset
  end;

  if LDsObj = nil then
  begin
    Exit;
  end;

  var LSrc := JArrOrNil(LDsObj, 'source');
  if LSrc = nil then
  begin
    Exit;
  end;

  // dataset.dimensions(명시적 차원 선언) — 객체 행의 열 순서 결정에 사용. 원소는 이름 문자열 또는 {name, type}.
  var LDims := JArrOrNil(LDsObj, 'dimensions');
  if LDims <> nil then
  begin
    SetLength(Result.Header, LDims.Count);
    for var D := 0 to LDims.Count - 1 do
    begin
      if JIsObj(LDims.Values[D]) then
      begin
        Result.Header[D] := JStrOrDef(LDims.Values[D].ObjectValue, 'name', '');
      end
      else
      if LDims.Values[D].Typ = jdtString then
      begin
        Result.Header[D] := LDims.Values[D].Value;
      end;
    end;
  end;

  { 주의: 배열 행의 첫 행이 헤더인지는 sourceHeader 가 정한다. 없으면 ECharts 처럼 <b>첫 행에 숫자가
    아닌 칸이 있을 때만</b> 헤더로 본다 — 무조건 헤더로 삼으면 [[1,5],[2,7]] 의 첫 점이 사라진다. }
  var LHeaderRow := Length(Result.Header) = 0;
  var LSrcHeader := LDsObj.Values['sourceHeader'];
  if LSrcHeader.Typ = jdtBool then
  begin
    LHeaderRow := LHeaderRow and LSrcHeader.BoolValue;
  end
  else
  if LHeaderRow and (LSrc.Count > 0) and (LSrc.Values[0].Typ = jdtArray) then
  begin
    var LFirst := LSrc.Values[0].ArrayValue;
    LHeaderRow := False;
    for var C := 0 to LFirst.Count - 1 do
    begin
      if LFirst.Values[C].Typ = jdtString then
      begin
        LHeaderRow := True;
        Break;
      end;
    end;
  end;

  // 행 수 상한으로 선할당 후 인덱스 기록(루프 내 배열 연결은 O(n²)), 마지막에 실개수로 절단.
  SetLength(Result.Rows, LSrc.Count);
  var LRowN := 0;
  for var I := 0 to LSrc.Count - 1 do
  begin
    // 배열 행 — 헤더 행이면 이름만 읽는다
    if LSrc.Values[I].Typ = jdtArray then
    begin
      var LArr := LSrc.Values[I].ArrayValue;
      if LHeaderRow then
      begin
        Result.Header := ReadStrArray(LArr);
        LHeaderRow := False;
      end
      else
      begin
        var LCells: TArray<TJsonDataValueHelper>;
        SetLength(LCells, LArr.Count);
        for var C := 0 to LArr.Count - 1 do
        begin
          LCells[C] := LArr.Values[C];
        end;

        Result.Rows[LRowN] := LCells;
        Inc(LRowN);
      end;
    end
    else
    // 객체 행 {dim: value} — 헤더가 없으면 첫 객체의 키를 헤더로
    if JIsObj(LSrc.Values[I]) then
    begin
      var LObj := LSrc.Values[I].ObjectValue;
      if Length(Result.Header) = 0 then
      begin
        { 주의: System.Json 의 객체 열거는 <b>이름 색인</b>이다(RTL 의 TJSONPair 열거자가 없다).
          Names[] 는 넣은 차례를 지키므로 헤더가 원본 순서대로 나온다. }
        SetLength(Result.Header, LObj.Count);
        for var K := 0 to LObj.Count - 1 do
        begin
          Result.Header[K] := LObj.Names[K];
        end;
      end;

      var LCells: TArray<TJsonDataValueHelper>;
      SetLength(LCells, Length(Result.Header));
      for var C := 0 to High(Result.Header) do
      begin
        LCells[C] := LObj.Values[Result.Header[C]];
      end;

      Result.Rows[LRowN] := LCells;
      Inc(LRowN);
    end;
  end;

  SetLength(Result.Rows, LRowN);
end;

function DatasetDimIndex(const AHeader: TArray<string>; AVal: TJsonDataValueHelper; ADefault: Integer): Integer;
begin
  Result := ADefault;
  if AVal.Typ in CP_JSON_NUMERIC then
  begin
    Result := EChartsRoundOr(AVal.FloatValue, ADefault);
  end
  else
  if AVal.Typ = jdtString then
  begin
    for var I := 0 to High(AHeader) do
    begin
      if SameText(AHeader[I], AVal.Value) then
      begin
        Result := I;
        Exit;
      end;
    end;
  end;
end;

function DatasetColNum(const ARows: TArray<TArray<TJsonDataValueHelper>>; ACol: Integer): TArray<Double>;
begin
  SetLength(Result, Length(ARows));
  for var I := 0 to High(ARows) do
  begin
    Result[I] := NaN;
    if (ACol >= 0) and (ACol < Length(ARows[I])) and (ARows[I][ACol].Typ in CP_JSON_NUMERIC) then
    begin
      Result[I] := (ARows[I][ACol]).FloatValue;
    end;
  end;
end;

function DatasetColStr(const ARows: TArray<TArray<TJsonDataValueHelper>>; ACol: Integer): TArray<string>;
begin
  SetLength(Result, Length(ARows));
  for var I := 0 to High(ARows) do
  begin
    Result[I] := '';
    { 주의: 칸이 있는지는 nil 이 아니라 갈래(Typ)로 본다 — 홑값이 레코드라 nil 로는 가릴 수 없고,
      배열·객체 칸에 Value 를 쓰면 캐스트 예외가 난다. }
    if (ACol >= 0) and (ACol < Length(ARows[I]))
      and not (ARows[I][ACol].Typ in [jdtNone, jdtArray, jdtObject]) then
    begin
      Result[I] := ARows[I][ACol].Value;
    end;
  end;
end;

function DatasetRowNum(const ARows: TArray<TArray<TJsonDataValueHelper>>; ARowIdx, AStartCol: Integer): TArray<Double>;
begin
  Result := nil;
  if (ARowIdx < 0) or (ARowIdx > High(ARows)) then
  begin
    Exit;
  end;

  var LRow := ARows[ARowIdx];
  var LStart := Max(0, AStartCol);
  SetLength(Result, Max(0, Length(LRow) - LStart));
  for var C := LStart to High(LRow) do
  begin
    Result[C - LStart] := NaN;
    if LRow[C].Typ in CP_JSON_NUMERIC then
    begin
      Result[C - LStart] := LRow[C].FloatValue;
    end;
  end;
end;

function ResolveXAxisIndex(AVal: TJsonDataValueHelper; const ACats: TArray<string>): Double;
begin
  Result := 0;
  if AVal.Typ in CP_JSON_NUMERIC then
  begin
    Result := AVal.FloatValue;
    Exit;
  end;

  if AVal.Typ = jdtString then
  begin
    var LS := AVal.Value;
    for var I := 0 to High(ACats) do
    begin
      if ACats[I] = LS then
      begin
        Exit(I);
      end;
    end;

    var LD: Double;
    if TryStrToFloat(LS, LD, TFormatSettings.Invariant) then
    begin
      Result := LD;
    end;
  end;
end;

procedure ResolveMarkCoord(AObj: TJsonObject; const ACats: TArray<string>; out AX, AY: Double);
begin
  AX := 0;
  AY := 0;
  if AObj.Values['coord'].Typ = jdtArray then
  begin
    var LC := JArrOrNil(AObj, 'coord');
    if LC.Count >= 1 then
    begin
      AX := ResolveXAxisIndex(LC.Values[0], ACats);
    end;

    if (LC.Count >= 2) and (LC.Values[1].Typ in CP_JSON_NUMERIC) then
    begin
      AY := LC.Values[1].FloatValue;
    end;
  end
  else
  begin
    if AObj.Values['xAxis'].Typ <> jdtNone then
    begin
      AX := ResolveXAxisIndex(AObj.Values['xAxis'], ACats);
    end;

    AY := JNumOrDef(AObj, 'yAxis', 0);
  end;
end;

function SymbolShape(const S: string): TChartSymbolShape;
begin
  if S = 'rect' then
  begin
    Exit(cpssRect);
  end;

  if S = 'roundRect' then
  begin
    Exit(cpssRoundRect);
  end;

  if S = 'triangle' then
  begin
    Exit(cpssTriangle);
  end;

  if S = 'diamond' then
  begin
    Exit(cpssDiamond);
  end;

  if S = 'pin' then
  begin
    Exit(cpssPin);
  end;

  if S = 'arrow' then
  begin
    Exit(cpssArrow);
  end;

  if S = 'none' then
  begin
    Exit(cpssNone);
  end;

  Result := cpssCircle;
end;

function LineDashOf(const S: string): TChartLineDash;
begin
  if S = 'dashed' then
  begin
    Exit(cpldDashed);
  end;

  if S = 'dotted' then
  begin
    Exit(cpldDotted);
  end;

  Result := cpldSolid;
end;

{ 모르는 이름과 [x, y] 꼴은 막대 안 가운데(ECharts 의 막대 기본). 모서리 이름은 위·아래로 본다. }
function BarLabelPos(const S: string): TChartBarLabelPos;
begin
  case S of
    'insideTop', 'insideTopLeft', 'insideTopRight': Result := blpInsideTop;
    'insideBottom', 'insideBottomLeft', 'insideBottomRight': Result := blpInsideBottom;
    'insideLeft': Result := blpInsideLeft;
    'insideRight': Result := blpInsideRight;
    'top': Result := blpTop;
    'bottom': Result := blpBottom;
    'left': Result := blpLeft;
    'right': Result := blpRight;
    'outside': Result := blpOutside;
  else
    Result := blpInside;
  end;
end;

function StepModeOf(AVal: TJsonDataValueHelper): TChartStepMode;
begin
  Result := cpsmNone;
  if AVal.Typ = jdtString then
  begin
    var LS := AVal.Value;
    if LS = 'start' then
    begin
      Exit(cpsmStart);
    end;

    if LS = 'middle' then
    begin
      Exit(cpsmMiddle);
    end;

    if LS = 'end' then
    begin
      Exit(cpsmEnd);
    end;

  end
  else
  if (AVal.Typ = jdtBool) and AVal.BoolValue then
  begin
    Result := cpsmStart;   // step:true → start
  end;
end;

function MarkLabelPos(const S: string): TChartMarkLabelPos;
begin
  if S = 'start' then
  begin
    Exit(mlpStart);
  end;

  if S = 'middle' then
  begin
    Exit(mlpMiddle);
  end;

  if S = 'end' then
  begin
    Exit(mlpEnd);
  end;

  if S = 'insideStart' then
  begin
    Exit(mlpInsideStart);
  end;

  if S = 'insideStartTop' then
  begin
    Exit(mlpInsideStartTop);
  end;

  if S = 'insideStartBottom' then
  begin
    Exit(mlpInsideStartBottom);
  end;

  if S = 'insideMiddle' then
  begin
    Exit(mlpInsideMiddle);
  end;

  if S = 'insideMiddleTop' then
  begin
    Exit(mlpInsideMiddleTop);
  end;

  if S = 'insideMiddleBottom' then
  begin
    Exit(mlpInsideMiddleBottom);
  end;

  if S = 'insideEnd' then
  begin
    Exit(mlpInsideEnd);
  end;

  if S = 'insideEndTop' then
  begin
    Exit(mlpInsideEndTop);
  end;

  if S = 'insideEndBottom' then
  begin
    Exit(mlpInsideEndBottom);
  end;

  Result := mlpEnd;
end;

function GridPct(AObj: TJsonObject; const AKey: string; out AVal: Double): Boolean;
begin
  Result := False;
  if AObj = nil then
  begin
    Exit;
  end;

  var LV := AObj.Values[AKey];
  if LV.Typ = jdtString then
  begin
    var LS := LV.Value;
    if LS.EndsWith('%') then
    begin
      var LD: Double;
      if TryStrToFloat(LS.Substring(0, LS.Length - 1), LD, TFormatSettings.Invariant) then
      begin
        AVal := LD / 100;
        Result := True;
      end;
    end;
  end;
end;

function AxisObjArray(AVal: TJsonDataValueHelper): TArray<TJsonObject>;
begin
  Result := nil;
  if AVal.Typ = jdtArray then
  begin
    for var I := 0 to AVal.ArrayValue.Count - 1 do
    begin
      if JIsObj(AVal.ArrayValue.Values[I]) then
      begin
        Result := Result + [AVal.ArrayValue.Values[I].ObjectValue];
      end;
    end;
  end
  else
  if JIsObj(AVal) then
  begin
    Result := [AVal.ObjectValue];
  end;
end;

function GraphicPos01(AVal: TJsonDataValueHelper; AOpposite: Boolean; ANominal, AFallback: Double): Double;
begin
  Result := AFallback;
  if AVal.Typ = jdtString then
  begin
    var LS := AVal.Value;
    if (LS = 'center') or (LS = 'middle') then
    begin
      Exit(0.5);
    end;

    if LS.EndsWith('%') then
    begin
      var LD: Double;
      if TryStrToFloat(LS.Substring(0, LS.Length - 1), LD, TFormatSettings.Invariant) then
      begin
        Result := LD / 100;
      end;
    end;
  end
  else
  if AVal.Typ in CP_JSON_NUMERIC then
  begin
    Result := AVal.FloatValue / ANominal;
  end
  else
  begin
    Exit(AFallback);
  end;

  if AOpposite then
  begin
    Result := 1 - Result;
  end;
end;

function ParseCommonSeries(ASeries: TJsonObject; ASeriesIndex: Integer): TChartESeries;
begin
  // 비관리 필드(ShowBackground/BorderColor 등) 스택 가비지 방지 — 전체 0 초기화 후 채운다.
  Result := Default(TChartESeries);
  Result.SType := JStrOrDef(ASeries, 'type', 'line');
  Result.Name := JStrOrDef(ASeries, 'name', '');
  Result.Stack := JStrOrDef(ASeries, 'stack', '');
  Result.IsArea := ASeries.Values['areaStyle'].Typ <> jdtNone;
  Result.Gradient := False;
  // areaStyle.opacity (ECharts 기본 0.7) — 채움 투명도.
  Result.AreaOpacity := 0.7;
  if JIsObj(ASeries.Values['areaStyle']) then
  begin
    var LOpVal := JValOf(ASeries, 'areaStyle.opacity');
    if LOpVal.Typ in CP_JSON_NUMERIC then
    begin
      Result.AreaOpacity := LOpVal.FloatValue;
    end;
  end;

  // 라인 포인트 마커 — 기본 표시(ECharts 기본). showSymbol:false 면 숨김.
  Result.ShowSymbol := True;
  if ASeries.Values['showSymbol'].Typ = jdtBool then
  begin
    Result.ShowSymbol := ASeries.Values['showSymbol'].BoolValue;
  end;
  // smooth — true(boolean) 또는 0..1(number). 존재하고 0 이 아니면 곡선.
  Result.Smooth := False;
  var LSmoothVal := ASeries.Values['smooth'];
  if LSmoothVal.Typ = jdtBool then
  begin
    Result.Smooth := LSmoothVal.BoolValue;
  end
  else
  if LSmoothVal.Typ in CP_JSON_NUMERIC then
  begin
    Result.Smooth := not SameValue(LSmoothVal.FloatValue, 0);
  end;

  Result.HideLine := False;
  if JIsObj(ASeries.Values['lineStyle']) then
  begin
    Result.HideLine := SameValue(JNumOrDef(JObjOrNil(ASeries, 'lineStyle'), 'opacity', 1), 0);
  end;

  Result.VRight := JIntOrDef(ASeries, 'yAxisIndex', 0) >= 1;
  Result.HTop := JIntOrDef(ASeries, 'xAxisIndex', 0) >= 1;
  Result.EndLabel := (JIsObj(ASeries.Values['endLabel']))
    and JBoolOrDef(JObjOrNil(ASeries, 'endLabel'), 'show', False);
  Result.Transparent := False;
  if JIsObj(ASeries.Values['itemStyle']) then
  begin
    Result.Transparent := JStrOrDef(JObjOrNil(ASeries, 'itemStyle'), 'color', '') = 'transparent';
  end;

  Result.Color := CPColorwayAt(ASeriesIndex);

  // itemStyle.color 선형 그라디언트(막대) — {colorStops:[{color:A},...,{color:B}]}
  if JIsObj(ASeries.Values['itemStyle']) then
  begin
    var LItemColor := JValOf(ASeries, 'itemStyle.color');
    if JIsObj(LItemColor) then
    begin
      var LIStops := JArrOrNil(LItemColor.ObjectValue, 'colorStops');
      if (LIStops <> nil) and (LIStops.Count >= 2) then
      begin
        var LIC0 := JStrOrDef((LIStops.Values[0].ObjectValue), 'color', '');
        var LIC1 := JStrOrDef((LIStops.Values[LIStops.Count - 1].ObjectValue), 'color', '');
        if (LIC0 <> '') and (LIC1 <> '') then
        begin
          Result.Gradient := True;
          Result.Color := CPParseColor(LIC0, Result.Color);
          Result.GradColor2 := CPParseColor(LIC1, Result.Color);
        end;
      end;
    end
    else
    if (LItemColor.Typ = jdtString) and (LItemColor.Value <> 'transparent') then
    begin
      // itemStyle.color 단색 문자열(예: '#e6a817') — 시리즈 대표색으로.
      Result.Color := CPParseColor(LItemColor.Value, Result.Color);
    end;
  end;

  // areaStyle.color 선형 그라디언트 감지 — {colorStops:[{color:A},...,{color:B}]}
  if JIsObj(ASeries.Values['areaStyle']) then
  begin
    var LAreaColor := JValOf(ASeries, 'areaStyle.color');
    if JIsObj(LAreaColor) then
    begin
      var LStops := JArrOrNil(LAreaColor.ObjectValue, 'colorStops');
      if (LStops <> nil) and (LStops.Count >= 2) then
      begin
        var LC0 := JStrOrDef((LStops.Values[0].ObjectValue), 'color', '');
        var LC1 := JStrOrDef((LStops.Values[LStops.Count - 1].ObjectValue), 'color', '');
        if (LC0 <> '') and (LC1 <> '') then
        begin
          Result.Gradient := True;
          Result.Color := CPParseColor(LC0, Result.Color);
          Result.GradColor2 := CPParseColor(LC1, Result.Color);
        end;
      end;
    end;
  end;

  // lineStyle.color — 단색 문자열 또는 선형 그라디언트(가로/세로).
  Result.LineGradient := False;
  if JIsObj(ASeries.Values['lineStyle']) then
  begin
    var LLineColor := JValOf(ASeries, 'lineStyle.color');
    if JIsObj(LLineColor) then
    begin
      var LGObj := LLineColor.ObjectValue;
      var LStops := JArrOrNil(LGObj, 'colorStops');
      if (LStops <> nil) and (LStops.Count >= 2) then
      begin
        var LC0 := JStrOrDef((LStops.Values[0].ObjectValue), 'color', '');
        var LC1 := JStrOrDef((LStops.Values[LStops.Count - 1].ObjectValue), 'color', '');
        if (LC0 <> '') and (LC1 <> '') then
        begin
          Result.LineGradient := True;
          Result.Color := CPParseColor(LC0, Result.Color);
          Result.LineGradColor2 := CPParseColor(LC1, Result.Color);
          // 방향: |x2-x| > |y2-y| 면 가로(x축), 아니면 세로(y축).
          var LGx := JNumOrDef(LGObj, 'x', 0);
          var LGx2 := JNumOrDef(LGObj, 'x2', 0);
          var LGy := JNumOrDef(LGObj, 'y', 0);
          var LGy2 := JNumOrDef(LGObj, 'y2', 1);
          Result.LineGradHorizontal := Abs(LGx2 - LGx) > Abs(LGy2 - LGy);
        end;
      end;
    end
    else
    if LLineColor.Typ = jdtString then
    begin
      Result.Color := CPParseColor(LLineColor.Value, Result.Color);
    end;
  end;

  // lineStyle.width / type(파선)
  Result.HasLineWidth := False;
  Result.LineDash := cpldSolid;
  if JIsObj(ASeries.Values['lineStyle']) then
  begin
    var LLS := JObjOrNil(ASeries, 'lineStyle');
    if LLS.Values['width'].Typ in CP_JSON_NUMERIC then
    begin
      Result.LineWidth := LLS.Values['width'].FloatValue;
      Result.HasLineWidth := True;
    end;

    Result.LineDash := LineDashOf(JStrOrDef(LLS, 'type', ''));
  end;

  // label — 값 표시(막대)
  Result.ShowLabels := False;
  Result.LabelPosition := blpInside;
  Result.LabelFormat := '';
  Result.LabelColor := SCArgb(0);
  Result.LabelFontSize := 0;
  if JIsObj(ASeries.Values['label']) then
  begin
    var LLabel := JObjOrNil(ASeries, 'label');
    Result.ShowLabels := JBoolOrDef(LLabel, 'show', False);
    Result.LabelPosition := BarLabelPos(JStrOrDef(LLabel, 'position', ''));
    if LLabel.Values['formatter'].Typ = jdtString then
    begin
      Result.LabelFormat := LLabel.Values['formatter'].Value;
    end;

    Result.LabelColor := CPParseColor(JStrOrDef(LLabel, 'color', ''), SCArgb(0));
    Result.LabelFontSize := JNumOrDef(LLabel, 'fontSize', 0);
  end;

  // step(계단식 라인)
  Result.Step := StepModeOf(ASeries.Values['step']);

  // symbol / symbolSize / itemStyle(마커 채움·테두리)
  Result.SymbolShape := SymbolShape(JStrOrDef(ASeries, 'symbol', ''));
  Result.HasSymbolSize := False;
  if ASeries.Values['symbolSize'].Typ in CP_JSON_NUMERIC then
  begin
    Result.SymbolSize := ASeries.Values['symbolSize'].FloatValue;
    Result.HasSymbolSize := True;
  end;

  Result.HasMarkerColor := False;
  Result.BorderWidth := 0;
  if JIsObj(ASeries.Values['itemStyle']) then
  begin
    var LItS := JObjOrNil(ASeries, 'itemStyle');
    var LICol := JStrOrDef(LItS, 'color', '');
    if (LICol <> '') and (LICol <> 'transparent') then
    begin
      Result.MarkerColor := CPParseColor(LICol, Result.Color);
      Result.HasMarkerColor := True;
    end;

    if LItS.Values['borderWidth'].Typ in CP_JSON_NUMERIC then
    begin
      Result.BorderWidth := LItS.Values['borderWidth'].FloatValue;
    end;

    Result.BorderColor := CPParseColor(JStrOrDef(LItS, 'borderColor', ''), Result.Color);
  end;
end;

// 시리즈 1개를 line/area 트레이스로 방출 (AY 는 (누적)값)
procedure EmitEChartsSeries(AFigure: TChartFigure; const ARec: TChartESeries; const AY: TArray<Double>);
begin
  var LIdx: TArray<Double>;
  SetLength(LIdx, Length(AY));
  for var I := 0 to High(AY) do
  begin
    LIdx[I] := I;
  end;

  // 기본: X=인덱스, Y=값. 가로(yAxis 범주 라인): X=값, Y=범주 인덱스.
  var LX := LIdx;
  var LYv := AY;
  if ARec.Horizontal then
  begin
    LX := AY;
    LYv := LIdx;
  end;

  if ARec.IsArea then
  begin
    var LT := AFigure.AddArea(LX, LYv, ARec.Name);
    // areaStyle.opacity 를 채움 알파로(기본 0.7 반투명). 선은 불투명.
    var LAlpha := Round(EnsureRange(ARec.AreaOpacity, 0, 1) * 255);
    LT.Fill.Color := SCArgb((ARec.Color.Value and $00FFFFFF) or (Cardinal(LAlpha) shl 24));
    LT.Line.Color := SCArgb((ARec.Color.Value and $00FFFFFF) or $FF000000);
    LT.Smooth := ARec.Smooth;
    if ARec.LineGradient then
    begin
      LT.Line.Gradient := True;
      LT.Line.Color := ARec.Color;
      LT.Line.Color2 := ARec.LineGradColor2;
      LT.Line.GradientHorizontal := ARec.LineGradHorizontal;
    end;
    if ARec.Gradient then
    begin
      LT.Fill.Gradient := True;
      LT.Fill.Color := ARec.Color;         // 상단(상단 stop, 알파 포함 가능)
      LT.Fill.Color2 := ARec.GradColor2;   // 하단(하단 stop)
    end;
    LT.XBands := ARec.XBands;
    LT.SegColors := ARec.SegColors;
    if ARec.VRight then
    begin
      LT.VAxis := cvaRight;
    end;

    if ARec.HTop then
    begin
      LT.HAxis := chaTop;
    end;
  end
  else
  begin
    var LT := AFigure.AddScatter(LX, LYv, ARec.Name);
    // 포인트 마커 — symbol/showSymbol/itemStyle 반영. symbol:'none' 또는 showSymbol:false 면 선만.
    if ARec.ShowSymbol and (ARec.SymbolShape <> cpssNone) then
    begin
      LT.Mode := cptmLinesMarkers;
      LT.Marker.Shape := ARec.SymbolShape;
      if ARec.HasSymbolSize then
      begin
        LT.Marker.Size := ARec.SymbolSize;
      end
      else
      begin
        LT.Marker.Size := 7;
      end;

      if ARec.HasMarkerColor then
      begin
        LT.Marker.Color := ARec.MarkerColor;
      end
      else
      begin
        LT.Marker.Color := ARec.Color;
      end;

      LT.Marker.BorderColor := ARec.BorderColor;
      LT.Marker.BorderWidth := ARec.BorderWidth;
    end
    else
    begin
      LT.Mode := cptmLines;
    end;

    LT.Line.Color := ARec.Color;
    if ARec.HasLineWidth then
    begin
      LT.Line.Width := ARec.LineWidth;
    end;

    LT.Line.Dash := ARec.LineDash;
    LT.Step := ARec.Step;
    LT.Smooth := ARec.Smooth;
    LT.XBands := ARec.XBands;
    LT.SegColors := ARec.SegColors;
    LT.EndLabel := ARec.EndLabel;
    if ARec.LineGradient then
    begin
      LT.Line.Gradient := True;
      LT.Line.Color2 := ARec.LineGradColor2;
      LT.Line.GradientHorizontal := ARec.LineGradHorizontal;
    end;
    if ARec.VRight then
    begin
      LT.VAxis := cvaRight;
    end;

    if ARec.HTop then
    begin
      LT.HAxis := chaTop;
    end;
  end;
end;

// 면적 밴드 방출 — ARec 를 ABase(하단)~ATop(상단) 사이 밴드로.
// 투명 base(HideLine + not area)는 렌더 안 하되 autorange 포함 위해 투명 라인.
procedure EmitEChartsBand(AFigure: TChartFigure; const ARec: TChartESeries; const ATop, ABase: TArray<Double>);
begin
  var LX: TArray<Double>;
  SetLength(LX, Length(ATop));
  for var I := 0 to High(ATop) do
  begin
    LX[I] := I;
  end;

  if ARec.IsArea then
  begin
    var LT := AFigure.AddArea(LX, ATop, ARec.Name);
    LT.Base := Copy(ABase);
    LT.Fill.Color := SCArgb((ARec.Color.Value and $00FFFFFF) or $C0000000);   // 반투명 밴드
    if ARec.HideLine then
    begin
      LT.Line.Color := SCArgb(ARec.Color.Value and $00FFFFFF);   // 윤곽 투명
    end
    else
    begin
      LT.Line.Color := ARec.Color;
    end;
  end
  else
  begin
    // 투명 base 라인 — alpha 0(안 보이나 autorange 반영)
    var LT := AFigure.AddScatter(LX, ATop, ARec.Name);
    LT.Mode := cptmLines;
    LT.Line.Color := SCArgb(ARec.Color.Value and $00FFFFFF);
  end;
end;

// bar 방출 — 비스택은 그룹, 동일 stack 은 Base 누적(세로). 렌더러는 Base(하단)+Y(증분).
procedure EmitEChartsBars(AFigure: TChartFigure; ABars: TList<TChartESeries>; AHoriz: Boolean);

  procedure SetLabels(ATrace: TChartTrace; const ARec: TChartESeries);
  begin
    if not ARec.ShowLabels then
    begin
      Exit;
    end;

    ATrace.Bar.ShowLabels := True;
    ATrace.Bar.LabelPosition := ARec.LabelPosition;
    ATrace.Bar.LabelFormat := ARec.LabelFormat;
    ATrace.Bar.LabelColor := ARec.LabelColor;
    if ARec.LabelFontSize > 0 then
    begin
      ATrace.Bar.LabelFontSize := ARec.LabelFontSize;
    end;
  end;

begin
  var LDone: TArray<Boolean>;
  SetLength(LDone, ABars.Count);
  for var I := 0 to ABars.Count - 1 do
  begin
    if LDone[I] then
    begin
      Continue;
    end;

    var LX: TArray<Double>;
    SetLength(LX, Length(ABars[I].Data));
    for var K := 0 to High(ABars[I].Data) do
    begin
      LX[K] := K;
    end;

    // 비스택 → 그룹 막대(파이프라인이 나란히 배치)
    if ABars[I].Stack = '' then
    begin
      if AHoriz then
      begin
        var LBH := AFigure.AddBarH(LX, ABars[I].Data, ABars[I].Name);
        LBH.Fill.Color := ABars[I].Color;
        SetLabels(LBH, ABars[I]);
        LBH.Marker.ColorArray := ABars[I].PointColors;   // 데이터별 itemStyle.color(개별 막대 색)
        if ABars[I].ShowBackground then
        begin
          LBH.Bar.ShowBackground := True;
          LBH.Bar.BackgroundColor := ABars[I].BackgroundColor;
        end;
      end
      else
      begin
        var LB := AFigure.AddBar(LX, ABars[I].Data, ABars[I].Name);
        LB.Fill.Color := ABars[I].Color;
        SetLabels(LB, ABars[I]);
        LB.Marker.ColorArray := ABars[I].PointColors;    // 데이터별 itemStyle.color(개별 막대 색)
        if ABars[I].Gradient then
        begin
          LB.Fill.Gradient := True;
          LB.Fill.Color2 := ABars[I].GradColor2;
        end;

        if ABars[I].ShowBackground then
        begin
          LB.Bar.ShowBackground := True;
          LB.Bar.BackgroundColor := ABars[I].BackgroundColor;
        end;

        if ABars[I].VRight then
        begin
          LB.VAxis := cvaRight;
        end;
      end;

      LDone[I] := True;
      Continue;
    end;

    // 동일 stack 그룹 수집(순서 유지)
    var LGroup: TArray<Integer>;
    for var J := I to ABars.Count - 1 do
    begin
      if (not LDone[J]) and (ABars[J].Stack = ABars[I].Stack) then
      begin
        LGroup := LGroup + [J];
      end;
    end;

    var LN := Length(ABars[LGroup[0]].Data);
    { 주의: 양수와 음수는 <b>따로</b> 쌓는다(ECharts stackStrategy 'samesign') — 한 누적에 섞으면
      A=10, B=-5 에서 B 가 0..-5 가 아니라 10..5 에 그려진다. }
    var LPos: TArray<Double>;
    var LNeg: TArray<Double>;
    SetLength(LPos, LN);
    SetLength(LNeg, LN);
    for var G := 0 to High(LGroup) do
    begin
      var LRec := ABars[LGroup[G]];
      var LBase: TArray<Double>;
      SetLength(LBase, LN);
      var LDelta: TArray<Double>;
      SetLength(LDelta, LN);
      for var K := 0 to LN - 1 do
      begin
        var LV := 0.0;
        if (K < Length(LRec.Data)) and (not IsNan(LRec.Data[K])) then
        begin
          LV := LRec.Data[K];
        end;

        LDelta[K] := LV;             // Y = 증분(값)
        if LV < 0 then
        begin
          LBase[K] := LNeg[K];
          LNeg[K] := LNeg[K] + LV;
        end
        else
        begin
          LBase[K] := LPos[K];
          LPos[K] := LPos[K] + LV;
        end;
      end;

      var LB: TChartTrace;
      if AHoriz then
      begin
        LB := AFigure.AddBarH(LX, LDelta, LRec.Name);   // 가로 스택
      end
      else
      begin
        LB := AFigure.AddBar(LX, LDelta, LRec.Name);
      end;

      LB.Base := LBase;              // 하단(가로면 좌측) = 이전 누적
      SetLabels(LB, LRec);
      if LRec.ShowLabels then
      begin
        LB.Bar.LabelValues := Copy(LRec.Data);   // 막대는 결측을 0 으로 쌓지만 0 이라고 적지는 않는다
      end;

      if LRec.Transparent then
      begin
        LB.Fill.Color := SCArgb(LRec.Color.Value and $00FFFFFF);   // 투명(waterfall placeholder)
      end
      else
      begin
        LB.Fill.Color := LRec.Color;
        if LRec.Gradient then
        begin
          LB.Fill.Gradient := True;
          LB.Fill.Color2 := LRec.GradColor2;
        end;
      end;

      if LRec.VRight then
      begin
        LB.VAxis := cvaRight;
      end;

      LDone[LGroup[G]] := True;
    end;
  end;
end;

// 펼치기 누적 — 용량을 배로 늘려 노드마다 배열을 통째로 복사하지 않는다(노드 수의 제곱). 끝에서 ACount 로 자른다.
procedure FlattenTreeRec(ANode: TJsonObject; AParent: Integer; var AParents: TArray<Double>;
  var ALabels: TArray<string>; var ACount: Integer);
begin
  if ACount >= Length(AParents) then
  begin
    SetLength(AParents, Max(16, ACount * 2));
    SetLength(ALabels, Length(AParents));
  end;

  var LIdx := ACount;
  AParents[LIdx] := AParent;
  ALabels[LIdx] := JStrOrDef(ANode, 'name', '');
  Inc(ACount);
  var LChildren := JArrOrNil(ANode, 'children');
  if LChildren <> nil then
  begin
    for var I := 0 to LChildren.Count - 1 do
    begin
      if JIsObj(LChildren.Values[I]) then
      begin
        FlattenTreeRec(LChildren.Values[I].ObjectValue, LIdx, AParents, ALabels, ACount);
      end;
    end;
  end;
end;

procedure FlattenTreeNode(ANode: TJsonObject; AParent: Integer; var AParents: TArray<Double>; var ALabels: TArray<string>);
begin
  var LCount: Integer := Length(AParents);
  SetLength(ALabels, LCount);
  FlattenTreeRec(ANode, AParent, AParents, ALabels, LCount);
  SetLength(AParents, LCount);
  SetLength(ALabels, LCount);
end;

procedure FlattenSunburstRec(ANode: TJsonObject; AParent: Integer;
  var AParents, AValues: TArray<Double>; var ALabels: TArray<string>; var ACount: Integer);
begin
  if ACount >= Length(AParents) then
  begin
    SetLength(AParents, Max(16, ACount * 2));
    SetLength(AValues, Length(AParents));
    SetLength(ALabels, Length(AParents));
  end;

  var LIdx := ACount;
  AParents[LIdx] := AParent;

  // value 는 스칼라 또는 [값, ...] 배열(첫 숫자 사용) 모두 허용
  var LVal := 0.0;
  var LValNode := ANode.Values['value'];
  if LValNode.Typ in CP_JSON_NUMERIC then
  begin
    LVal := LValNode.FloatValue;
  end
  else
  if LValNode.Typ = jdtArray then
  begin
    var LVArr := LValNode.ArrayValue;
    if (LVArr.Count > 0) and (LVArr.Values[0].Typ in CP_JSON_NUMERIC) then
    begin
      LVal := LVArr.Values[0].FloatValue;
    end;
  end;

  AValues[LIdx] := LVal;
  ALabels[LIdx] := JStrOrDef(ANode, 'name', '');
  Inc(ACount);
  var LChildren := JArrOrNil(ANode, 'children');
  if LChildren <> nil then
  begin
    for var I := 0 to LChildren.Count - 1 do
    begin
      if JIsObj(LChildren.Values[I]) then
      begin
        FlattenSunburstRec(LChildren.Values[I].ObjectValue, LIdx, AParents, AValues, ALabels, ACount);
      end;
    end;
  end;
end;

procedure FlattenSunburstRoots(ARoots: TJsonArray; out AParents, AValues: TArray<Double>; out ALabels: TArray<string>);
begin
  AParents := nil;
  AValues := nil;
  ALabels := nil;
  var LCount := 0;
  if ARoots <> nil then
  begin
    for var R := 0 to ARoots.Count - 1 do
    begin
      if JIsObj(ARoots.Values[R]) then
      begin
        FlattenSunburstRec(ARoots.Values[R].ObjectValue, -1, AParents, AValues, ALabels, LCount);
      end;
    end;
  end;

  SetLength(AParents, LCount);
  SetLength(AValues, LCount);
  SetLength(ALabels, LCount);
end;

end.
