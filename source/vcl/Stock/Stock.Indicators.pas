/// <summary>
///   지표 매니저. 지표 정의 등록 + 인스턴스 생성/계산/렌더링 위임.
/// </summary>
unit Stock.Indicators;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.Math,
  System.Generics.Collections,
  Vcl.Graphics,
  Stock.Types,
  Stock.Bars,
  Stock.Managers,
  Stock.Indicators.Types,
  Stock.Indicators.Calc,
  Stock.Indicators.MA;
{$ENDREGION}

type
  /// <summary>지표 정의와 해당 지표의 계산 콜백을 함께 보관하는 레코드.</summary>
  TStockIndicatorRegistration = record
    Def: TStockIndicatorDef;
    Calc: TStockIndicatorCalcProc;
  end;

  /// <summary>지표 유형별 정의와 계산 콜백을 등록하고, 추가된 인스턴스의 수명과 재계산을 관리.</summary>
  TStockIndicatorManager = class(TStockManager<TStockIndicatorInstance>)
  private
    FRegistry: TDictionary<string, TStockIndicatorRegistration>;
    FInstSeq: Integer;
    function GetInstances: TObjectList<TStockIndicatorInstance>;
    procedure RegisterBuiltins;
    procedure RegisterKoreanVariants;
    procedure RegisterAdditionalSet;
    procedure RegisterAdvancedSet;
    procedure RegisterExtendedOverlap;
    procedure RegisterExtendedMomentum;
    procedure RegisterExtendedTrend;
    procedure RegisterExtendedVolume;
    procedure RegisterExtendedVolatility;
    procedure RegisterKoreanHTS;
  protected
    function GetItemId(AItem: TStockIndicatorInstance): string; override;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   활성 지표 인스턴스의 모든 시리즈 중 PaletteIndex>=0 인 것의 Color 를
    ///   현재 팔레트로 갱신. -1(커스텀)은 보존. 그리기 직전에 호출 — 테마 자동 동기화.
    /// </summary>
    procedure ApplyPalette(const APalette: TStockMAPalette);
    /// <summary>지표 유형명을 키로 정의와 계산 콜백을 등록. 같은 유형명이 있으면 덮어씀.</summary>
    procedure Register(const ADef: TStockIndicatorDef; ACalc: TStockIndicatorCalcProc);
    /// <summary>등록된 유형의 기본 파라미터로 인스턴스를 생성해 목록에 추가하고 반환. 미등록 유형은 예외 발생.</summary>
    function Add(const AType: string): TStockIndicatorInstance;
    /// <summary>인스턴스 ID로 목록을 검색해 일치하는 인스턴스를 반환. 없으면 nil.</summary>
    function Find(const AId: string): TStockIndicatorInstance;
    /// <summary>등록된 정의. 없는 유형이면 False.</summary>
    function TryGetDef(const AType: string; out ADef: TStockIndicatorDef): Boolean;
    /// <summary>등록된 계산 콜백에 바 저장소를 전달해 각 인스턴스의 시리즈를 재계산하고, 이름이 같은 시리즈의 사용자 스타일을 복원.</summary>
    procedure Recalculate(ABarStore: TStockBars);
    /// <summary>지정한 카테고리에 속하는 인스턴스를 목록 순서대로 배열에 담아 반환.</summary>
    function GetByCategory(ACategory: TStockIndicatorCategory): TArray<TStockIndicatorInstance>;
    /// <summary>등록된 모든 지표 정의를 배열로 반환.</summary>
    function ListDefs: TArray<TStockIndicatorDef>;

    /// <summary>매니저가 소유한 지표 인스턴스의 내부 목록.</summary>
    /// <remarks>주의: 목록을 직접 수정하면 매니저의 OnChange 알림이 발생하지 않음.</remarks>
    property Instances: TObjectList<TStockIndicatorInstance> read GetInstances;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

resourcestring
  SStockPriceMA = '가격 이동평균';
  SStockLcHc = 'LC/HC (저·고점 등락률 %)';
  SStockAbRatio = 'AB-ratio (한국)';
  SStockVolumeBars = '거래량';
  SStockVolumeUp = '거래량(상승)';
  SStockVolumeDown = '거래량(하락)';
  SStockDisparity = 'Disparity (이격도)';
  SStockPsychological = 'Psychological (투자심리)';
  SStockVolumeRatioVr = 'VR (상승/하락 거래량비)';
  SStockIchimoku = '일목균형표';
  SStockPriceLimit = '상하한가';
  SStockUpperLimit = '상한가';
  SStockLowerLimit = '하한가';
  SStockGuppy = 'Guppy MMA (단기 6 + 장기 6)';
  SStockHeikinLines = 'Heikin-Ashi OHLC 라인';
  SStockVolumePower = 'Volume Power (거래량파워)';
  SStockVolumePowerCci = '체결강도 CCI';
  SStockVolumePowerCciLine = '체결강도CCI';
  SStockVolumeRatio = '거래량비율(오늘÷평균)';
  SStockHighLowPosition = 'High-Low Position (52주 위치)';
  SStockMaAlignment = 'MA 정배열/역배열';
  SStockTimeDisparity = '시간이격도';

var
  IndicatorResStrings: array[0..21] of TResStringItem;

{ TStockIndicatorManager }

{$REGION 'TStockIndicatorManager'}
constructor TStockIndicatorManager.Create;
begin
  inherited Create('ind');
  FRegistry := TDictionary<string, TStockIndicatorRegistration>.Create;
  FInstSeq := 0;
  RegisterBuiltins;
end;

destructor TStockIndicatorManager.Destroy;
begin
  FRegistry.Free;
  inherited;
end;

function TStockIndicatorManager.GetItemId(AItem: TStockIndicatorInstance): string;
begin
  Result := AItem.Id;
end;

function TStockIndicatorManager.GetInstances: TObjectList<TStockIndicatorInstance>;
begin
  Result := Items;
end;

procedure TStockIndicatorManager.ApplyPalette(const APalette: TStockMAPalette);
begin
  // 활성 지표 인스턴스의 모든 시리즈를 enumerate.
  // PaletteIndex>=0 인 시리즈는 현재 팔레트 색으로 Color 덮어쓰기.
  // -1(커스텀, MakeSeries 기본값)은 보존 — 사용자 색이나 등록 시 명시 색 유지.
  for var I := 0 to GetInstances.Count - 1 do
  begin
    var LInst := GetInstances[I];
    for var J := 0 to High(LInst.Series) do
      if LInst.Series[J].PaletteIndex >= 0 then
        LInst.Series[J].Color := APalette.ColorAt(LInst.Series[J].PaletteIndex);
  end;
end;

procedure TStockIndicatorManager.Register(const ADef: TStockIndicatorDef; ACalc: TStockIndicatorCalcProc);
var
  LReg: TStockIndicatorRegistration;
begin
  LReg.Def := ADef;
  LReg.Calc := ACalc;
  FRegistry.AddOrSetValue(ADef.TypeName, LReg);
end;

function TStockIndicatorManager.Add(const AType: string): TStockIndicatorInstance;
var
  LReg: TStockIndicatorRegistration;
  LId: string;
begin
  if not FRegistry.TryGetValue(AType, LReg) then
    raise Exception.CreateFmt('Indicator type not registered: %s', [AType]);

  Inc(FInstSeq);
  LId := Format('%s_%d', [AType, FInstSeq]);
  Result := TStockIndicatorInstance.Create(LId, AType, LReg.Def.Category);
  // 가격 위에 겹치는 것이 아니면 제 영역(2 부터)
  if LReg.Def.Category <> sicOverlap then
  begin
    Result.PanelIndex := FInstSeq + 1;
  end;
  for var P in LReg.Def.DefaultParams do
    Result.SetParam(P.Key, P.Value);
  inherited Add(Result);
end;

function TStockIndicatorManager.TryGetDef(const AType: string; out ADef: TStockIndicatorDef): Boolean;
begin
  var LReg: TStockIndicatorRegistration;
  Result := FRegistry.TryGetValue(AType, LReg);
  if Result then
  begin
    ADef := LReg.Def;
  end;
end;

function TStockIndicatorManager.Find(const AId: string): TStockIndicatorInstance;
begin
  Result := FindById(AId);
end;

procedure TStockIndicatorManager.Recalculate(ABarStore: TStockBars);
var
  LReg: TStockIndicatorRegistration;
  LStyleSnapshot: TDictionary<string, TStockIndicatorSeries>;
begin
  for var Inst in Items do
  begin
    if not FRegistry.TryGetValue(Inst.IndicatorType, LReg) then
    begin
      Continue;
    end;

    // 사용자 스타일 보존 — 시리즈명 기준 Color/LineStyle/Width/Hidden 스냅샷
    LStyleSnapshot := TDictionary<string, TStockIndicatorSeries>.Create;
    try
      for var S in Inst.Series do
      begin
        LStyleSnapshot.AddOrSetValue(S.Name, S);
      end;

      // 봉이 없으면 셀 것도 없다: 계산들은 첫 값이 있다고 본다
      Inst.Series := nil;
      if Assigned(LReg.Calc) and (ABarStore.Count > 0) then
      begin
        LReg.Calc(ABarStore, Inst);
      end;

      // 동일 이름 시리즈에 사용자 스타일 복원
      var LRestored := Inst.Series;
      for var I := 0 to High(LRestored) do
      begin
        var LPrev: TStockIndicatorSeries;
        if LStyleSnapshot.TryGetValue(LRestored[I].Name, LPrev) then
        begin
          LRestored[I].Color := LPrev.Color;
          LRestored[I].LineStyle := LPrev.LineStyle;
          if LPrev.Width > 0 then
          begin
            LRestored[I].Width := LPrev.Width;
          end;

          LRestored[I].Hidden := LPrev.Hidden;
          // 사용자 커스텀 색 표시(PaletteIndex=-1)도 복원 — 재계산 후 ApplyPalette 가 사용자 색을 덮어쓰지 않도록.
          // (테마 추종 시리즈는 그대로 두어 테마 토글 동작 유지)
          if LPrev.PaletteIndex < 0 then
            LRestored[I].PaletteIndex := -1;
        end;
      end;
      Inst.Series := LRestored;
    finally
      LStyleSnapshot.Free;
    end;
  end;
end;

function TStockIndicatorManager.GetByCategory(ACategory: TStockIndicatorCategory): TArray<TStockIndicatorInstance>;
var
  LList: TList<TStockIndicatorInstance>;
begin
  LList := TList<TStockIndicatorInstance>.Create;
  try
    for var Inst in Items do
      if Inst.Category = ACategory then
      begin
        LList.Add(Inst);
      end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TStockIndicatorManager.ListDefs: TArray<TStockIndicatorDef>;
var
  LList: TList<TStockIndicatorDef>;
begin
  LList := TList<TStockIndicatorDef>.Create;
  try
    for var R in FRegistry.Values do
    begin
      LList.Add(R.Def);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

// ─── Helpers ───

function MakeSeries(const AName: string; AKind: TStockIndicatorSeriesKind;
  AColor: TColor; const AValues: TArray<Double>; AWidth: Single = 1.5): TStockIndicatorSeries;
begin
  Result := Default(TStockIndicatorSeries);
  Result.LineStyle := psSolid;
  Result.Name := AName;
  Result.Kind := AKind;
  Result.Color := AColor;
  Result.Width := AWidth;
  Result.Values := AValues;
  Result.PaletteIndex := -1;   // 커스텀 색 — ApplyPalette 가 건드리지 않음
end;

/// <summary>
///   팔레트 인덱스 기반 시리즈 생성. 다크 팔레트 색을 폴백 Color 로 기록.
///   테마 토글 시 ApplyPalette 가 PaletteIndex>=0 인 시리즈를 자동 갱신.
/// </summary>
function MakeSeriesIndexed(const AName: string; AKind: TStockIndicatorSeriesKind;
  APaletteIndex: Integer; const AValues: TArray<Double>; AWidth: Single = 1.5): TStockIndicatorSeries;
var
  LDarkPalette: TStockMAPalette;
begin
  Result := Default(TStockIndicatorSeries);
  Result.LineStyle := psSolid;
  Result.Name := AName;
  Result.Kind := AKind;
  Result.Width := AWidth;
  Result.Values := AValues;
  Result.PaletteIndex := APaletteIndex;
  LDarkPalette := TStockMAPalette.Dark;
  Result.Color := LDarkPalette.ColorAt(APaletteIndex);
end;

function Def(const ATypeName, ADisplayName: string; ACategory: TStockIndicatorCategory;
  const ADefaults: array of TPair<string, Double>): TStockIndicatorDef;
begin
  Result := Default(TStockIndicatorDef);
  Result.TypeName := ATypeName;
  Result.DisplayName := ADisplayName;
  Result.Category := ACategory;
  SetLength(Result.DefaultParams, Length(ADefaults));
  for var I := 0 to High(ADefaults) do
    Result.DefaultParams[I] := ADefaults[I];
  Result.AxisHint.HasFixedRange := False;
  Result.AxisHint.TickCount := 0;
  Result.AxisHint.Levels := nil;
end;

function DefH(const ATypeName, ADisplayName: string; ACategory: TStockIndicatorCategory;
  const ADefaults: array of TPair<string, Double>;
  AHint: TStockIndicatorAxisHint): TStockIndicatorDef;
begin
  Result := Def(ATypeName, ADisplayName, ACategory, ADefaults);
  Result.AxisHint := AHint;
end;

function Pair(const AKey: string; AValue: Double): TPair<string, Double>;
begin
  Result := TPair<string, Double>.Create(AKey, AValue);
end;

procedure TStockIndicatorManager.RegisterBuiltins;

  procedure RegisterCoreOverlap;
  begin
    // 가격 이동평균 — 5개 묶음 단일 지표. 메인 패널 오버레이.
    // method 0=SMA/1=EMA/2=WMA
    Register(Def('PriceMA', SStockPriceMA, sicOverlap,
      [Pair('p1', 5), Pair('p2', 10), Pair('p3', 20),
       Pair('p4', 60), Pair('p5', 120), Pair('method', 0)]),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      var
        LC: TArray<Double>;
        LSeries: TArray<TStockIndicatorSeries>;
        LMethod: Integer;

        function CalcMA(APeriod: Integer): TArray<Double>;
        begin
          case LMethod of
            1: Result := TStockMACalc.EMA(LC, APeriod);
            2: Result := TStockMACalc.WMA(LC, APeriod);
          else
            Result := TStockMACalc.SMA(LC, APeriod);
          end;
        end;

        procedure AddMA(APeriod, APalette: Integer);
        begin
          if APeriod <= 0 then
          begin
            Exit;
          end;

          LSeries := LSeries + [MakeSeriesIndexed('MA' + IntToStr(APeriod), sisLine,
            APalette, CalcMA(APeriod), 1.0)];
        end;

      begin
        LC := TStockIndicatorCalc.Closes(B);
        LMethod := Round(I.GetParam('method', 0));
        AddMA(Round(I.GetParam('p1', 5)), 0);
        AddMA(Round(I.GetParam('p2', 10)), 1);
        AddMA(Round(I.GetParam('p3', 20)), 2);
        AddMA(Round(I.GetParam('p4', 60)), 3);
        AddMA(Round(I.GetParam('p5', 120)), 4);
        I.Series := LSeries;
      end);

    // 오버레이 MA — 팔레트 인덱스 기반.
    Register(Def('SMA', 'Simple MA', sicOverlap, [Pair('period', 20)]),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      var V: TArray<Double>;
      begin
        V := TStockMACalc.SMA(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 20)));
        I.Series := [MakeSeriesIndexed('SMA', sisLine, 1, V)];   // MA20 슬롯
      end);

    Register(Def('EMA', 'Exponential MA', sicOverlap, [Pair('period', 20)]),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeriesIndexed('EMA', sisLine, 2,
          TStockMACalc.EMA(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 20))))];
      end);

    Register(Def('WMA', 'Weighted MA', sicOverlap, [Pair('period', 20)]),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeriesIndexed('WMA', sisLine, 3,
          TStockMACalc.WMA(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 20))))];
      end);

    Register(Def('DEMA', 'Double EMA', sicOverlap, [Pair('period', 20)]),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeriesIndexed('DEMA', sisLine, 4,
          TStockMACalc.DEMA(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 20))))];
      end);

    Register(Def('TEMA', 'Triple EMA', sicOverlap, [Pair('period', 20)]),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeriesIndexed('TEMA', sisLine, 5,
          TStockMACalc.TEMA(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 20))))];
      end);

    Register(Def('BollingerBands', 'Bollinger Bands', sicOverlap, [Pair('period', 20), Pair('stddev', 2)]),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      var U, M, L: TArray<Double>;
      begin
        TStockIndicatorCalc.BollingerBands(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 20)),
          I.GetParam('stddev', 2), U, M, L);
        I.Series := [
          MakeSeries('Upper', sisLine, TColor($00C0C0), U),
          MakeSeries('Mid', sisLine, TColor($808080), M),
          MakeSeries('Lower', sisLine, TColor($00C0C0), L)
        ];
      end);

    Register(Def('Envelope', 'Envelope', sicOverlap, [Pair('period', 20), Pair('pct', 0.05)]),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      var U, M, L: TArray<Double>;
      begin
        TStockIndicatorCalc.Envelope(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 20)),
          I.GetParam('pct', 0.05), U, M, L);
        I.Series := [
          MakeSeries('Upper', sisLine, TColor($00C040), U),
          MakeSeries('Mid', sisLine, TColor($808080), M),
          MakeSeries('Lower', sisLine, TColor($00C040), L)
        ];
      end);
  end;

  procedure RegisterCoreMomentum;
  begin
    Register(DefH('RSI', 'RSI', sicMomentum, [Pair('period', 14)],
      TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [30, 70])),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('RSI', sisLine, TColor($FF8040),
          TStockIndicatorCalc.RSI(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 14))))];
      end);

    Register(Def('MACD', 'MACD', sicMomentum,
      [Pair('fast', 12), Pair('slow', 26), Pair('signal', 9)]),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      var M, S, H: TArray<Double>;
      begin
        TStockIndicatorCalc.MACD(TStockIndicatorCalc.Closes(B), Round(I.GetParam('fast', 12)),
          Round(I.GetParam('slow', 26)), Round(I.GetParam('signal', 9)), M, S, H);
        I.Series := [
          MakeSeries('MACD', sisLine, TColor($FF8040), M),
          MakeSeries('Signal', sisLine, TColor($00FFFF), S),
          MakeSeries('Hist', sisHistogram, TColor($808080), H)
        ];
      end);

    Register(DefH('Stochastic', 'Stochastic', sicMomentum,
      [Pair('k', 14), Pair('d', 3)],
      TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [20, 80])),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      var K, D: TArray<Double>;
      begin
        TStockIndicatorCalc.Stochastic(B, Round(I.GetParam('k', 14)), Round(I.GetParam('d', 3)), K, D);
        I.Series := [
          MakeSeries('%K', sisLine, TColor($FF8040), K),
          MakeSeries('%D', sisLine, TColor($00FFFF), D)
        ];
      end);

    Register(DefH('CCI', 'CCI', sicMomentum, [Pair('period', 20)],
      TStockIndicatorAxisHint.MakeLevels([-100, 0, 100], 4)),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('CCI', sisLine, TColor($FF8040),
          TStockIndicatorCalc.CCI(B, Round(I.GetParam('period', 20))))];
      end);

    Register(DefH('WilliamsR', 'Williams %R', sicMomentum, [Pair('period', 14)],
      TStockIndicatorAxisHint.MakeFixed(-100, 0, 0, [-80, -20])),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('%R', sisLine, TColor($FF8040),
          TStockIndicatorCalc.WilliamsR(B, Round(I.GetParam('period', 14))))];
      end);

    Register(Def('ROC', 'ROC', sicMomentum, [Pair('period', 12)]),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('ROC', sisLine, TColor($FF8040),
          TStockIndicatorCalc.ROC(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 12))))];
      end);

    Register(DefH('CMO', 'CMO', sicMomentum, [Pair('period', 14)],
      TStockIndicatorAxisHint.MakeFixed(-100, 100, 0, [-50, 0, 50])),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('CMO', sisLine, TColor($FF8040),
          TStockIndicatorCalc.CMO(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 14))))];
      end);

    // 국내 HTS 의 지표
    Register(Def('Momentum', 'Momentum', sicMomentum, [Pair('period', 10)]),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('Momentum', sisLine, TColor($FF8040),
          TStockIndicatorCalc.Momentum(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 10))))];
      end);

    Register(DefH('RMI', 'Relative Momentum Index', sicMomentum,
      [Pair('rsiPeriod', 14), Pair('momPeriod', 5)],
      TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [30, 50, 70])),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('RMI', sisLine, TColor($FF8040),
          TStockIndicatorCalc.RMI(TStockIndicatorCalc.Closes(B),
            Round(I.GetParam('rsiPeriod', 14)),
            Round(I.GetParam('momPeriod', 5))))];
      end);

    Register(Def('PriceOscillator', 'Price Oscillator', sicMomentum,
      [Pair('short', 12), Pair('long', 26)]),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('PriceOsc', sisLine, TColor($FF8040),
          TStockIndicatorCalc.PriceOscillator(TStockIndicatorCalc.Closes(B),
            Round(I.GetParam('short', 12)),
            Round(I.GetParam('long', 26))))];
      end);

    // LC/HC 통합. 한 패널에 LC(양수)+HC(음수) 2 라인.
    // 0 기준선 = 신고가/신저가 진입점. 두 라인 거리 = 구간 변동폭.
    Register(DefH('LCHC', SStockLcHc, sicMomentum,
      [Pair('period', 60)],
      TStockIndicatorAxisHint.MakeLevels([0], 4)),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      var
        LPeriod: Integer;
      begin
        LPeriod := Round(I.GetParam('period', 60));
        I.Series := [
          MakeSeries('LC', sisLine, TColor($0040C0FF), TStockIndicatorCalc.LowChange(B, LPeriod)),
          MakeSeries('HC', sisLine, TColor($00FF6020), TStockIndicatorCalc.HighChange(B, LPeriod))
        ];
      end);

    Register(DefH('ABRatio', SStockAbRatio, sicKorean,
      [Pair('period', 26)],
      TStockIndicatorAxisHint.MakeLevels([50, 100, 150], 4)),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      var A, R: TStockDoubleArray;
      begin
        TStockIndicatorCalc.ABRatio(B, Round(I.GetParam('period', 26)), A, R);
        I.Series := [
          MakeSeries('A-ratio', sisLine, TColor($FF8040), A),
          MakeSeries('B-ratio', sisLine, TColor($4080FF), R)
        ];
      end);
  end;

  procedure RegisterCoreVolatilityTrend;
  begin
    Register(Def('ATR', 'ATR', sicVolatility, [Pair('period', 14)]),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('ATR', sisLine, TColor($00C0C0),
          TStockIndicatorCalc.ATR(B, Round(I.GetParam('period', 14))))];
      end);

    Register(DefH('ADX', 'ADX', sicTrend, [Pair('period', 14)],
      TStockIndicatorAxisHint.MakeLevels([20, 25, 50], 4)),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('ADX', sisLine, TColor($FF40FF),
          TStockIndicatorCalc.ADX(B, Round(I.GetParam('period', 14))))];
      end);
  end;

  procedure RegisterCoreVolume;
  begin
    // 거래량 — 보조지표. 상승봉/하락봉 거래량 분리 histogram + VA 4개.
    // 상승/하락 색은 IndicatorPainter 가 'Volume' 일 때 테마 UpColor/DownColor 로 덮음.
    // VA 기본값 5/10/20/60/120 (HTS 거래량 이동평균 표준, 기존 전용 패널과 동일).
    // colorMode 0=봉색(시가대비), 1=전일종가대비 — 거래량 막대 상승/하락 분리 기준.
    Register(Def('Volume', SStockVolumeBars, sicVolume,
      [Pair('ma1', 5), Pair('ma2', 10), Pair('ma3', 20),
       Pair('ma4', 60), Pair('ma5', 120), Pair('colorMode', 0)]),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      var
        LUp, LDn, LVol: TArray<Double>;
        LSeries: TArray<TStockIndicatorSeries>;
        LFirstVA: Boolean;

        procedure AddVA(APeriod: Integer; AColor: TColor; AWidth: Single);
        var LLabel: string;
        begin
          if APeriod <= 0 then
          begin
            Exit;
          end;

          // 첫 VA 만 '단순 N' (이동평균 방식 표기), 나머지는 기간 숫자만.
          if LFirstVA then LLabel := 'SMA ' + IntToStr(APeriod)
          else
          begin
            LLabel := IntToStr(APeriod);
          end;

          LFirstVA := False;
          LSeries := LSeries + [MakeSeries(LLabel, sisLine,
            AColor, TStockMACalc.SMA(LVol, APeriod), AWidth)];
        end;

      var
        LByPrev: Boolean;
      begin
        LByPrev := Round(I.GetParam('colorMode', 0)) = 1;
        SetLength(LUp, B.Count);
        SetLength(LDn, B.Count);
        SetLength(LVol, B.Count);
        for var K := 0 to B.Count - 1 do
        begin
          LVol[K] := B[K].Volume;
          var LIsUp: Boolean;
          if LByPrev then
            LIsUp := (K = 0) or (B[K].Close >= B[K - 1].Close)   // 전일 종가 대비
          else
            LIsUp := B[K].Close >= B[K].Open;                    // 봉 색 (시가 대비)
          if LIsUp then
          begin
            LUp[K] := B[K].Volume;
            LDn[K] := NaN;
          end
          else
          begin
            LDn[K] := B[K].Volume;
            LUp[K] := NaN;
          end;
        end;
        LSeries := [
          MakeSeries(SStockVolumeUp, sisHistogram, TColor($5050E0), LUp),
          MakeSeries(SStockVolumeDown, sisHistogram, TColor($E05050), LDn)
        ];
        // 색·두께 — 기존 전용 패널 거래량MA 와 동일 (분홍/빨강/주황(굵게)/녹/회).
        LFirstVA := True;
        AddVA(Round(I.GetParam('ma1', 5)),   TColor($FF00FF), 1.0);
        AddVA(Round(I.GetParam('ma2', 10)),  TColor($0000D8), 1.0);
        AddVA(Round(I.GetParam('ma3', 20)),  TColor($0080FF), 2.5);
        AddVA(Round(I.GetParam('ma4', 60)),  TColor($00A000), 1.0);
        AddVA(Round(I.GetParam('ma5', 120)), TColor($606080), 1.0);
        I.Series := LSeries;
      end);

    Register(Def('OBV', 'OBV', sicVolume, []),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('OBV', sisLine, TColor($00C040), TStockIndicatorCalc.OBV(B))];
      end);

    Register(DefH('MFI', 'MFI', sicVolume, [Pair('period', 14)],
      TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [20, 80])),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('MFI', sisLine, TColor($00C040),
          TStockIndicatorCalc.MFI(B, Round(I.GetParam('period', 14))))];
      end);

    Register(DefH('CMF', 'CMF', sicVolume, [Pair('period', 20)],
      TStockIndicatorAxisHint.MakeFixed(-1, 1, 0, [-0.25, 0, 0.25])),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('CMF', sisLine, TColor($00C040),
          TStockIndicatorCalc.CMF(B, Round(I.GetParam('period', 20))))];
      end);
  end;

  procedure RegisterCoreKorean;
  begin
    Register(DefH('Disparity', SStockDisparity, sicKorean, [Pair('period', 20)],
      TStockIndicatorAxisHint.MakeLevels([95, 100, 105], 4)),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('Disparity', sisLine, TColor($FF40C0),
          TStockIndicatorCalc.Disparity(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 20))))];
      end);

    Register(DefH('PsychLine', SStockPsychological, sicKorean, [Pair('period', 10)],
      TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [25, 75])),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('Psy', sisLine, TColor($FF40C0),
          TStockIndicatorCalc.PsychologicalLine(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 10))))];
      end);

    // VolumeRatio(20) 와 의미 다른 별개 지표 — 상승/하락 봉 거래량 비율 (한국 전통)
    Register(DefH('VR', SStockVolumeRatioVr, sicKorean, [Pair('period', 26)],
      TStockIndicatorAxisHint.MakeLevels([70, 150, 450], 4)),
      procedure(B: TStockBars; I: TStockIndicatorInstance)
      begin
        I.Series := [MakeSeries('VR', sisLine, TColor($FF40C0),
          TStockIndicatorCalc.VR(B, Round(I.GetParam('period', 26))))];
      end);
  end;

  procedure RegisterExtensions;
  begin
    RegisterExtendedOverlap;
    RegisterExtendedMomentum;
    RegisterExtendedTrend;
    RegisterExtendedVolume;
    RegisterExtendedVolatility;
    RegisterKoreanHTS;
    RegisterAdvancedSet;
    RegisterAdditionalSet;
    RegisterKoreanVariants;
  end;

begin
  RegisterCoreOverlap;
  RegisterCoreMomentum;
  RegisterCoreVolatilityTrend;
  RegisterCoreVolume;
  RegisterCoreKorean;
  RegisterExtensions;
end;

procedure TStockIndicatorManager.RegisterExtendedOverlap;
begin
  // === 추가 Overlap (외 — 모멘텀/추세/거래량/변동성/한국 HTS 통합 묶음) ===
  Register(Def('Ichimoku', SStockIchimoku, sicOverlap,
    [Pair('tenkan', 9), Pair('kijun', 26), Pair('senkouB', 52)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var Ten, Kij, SA, SB, Chi: TArray<Double>;
    begin
      TStockIndicatorCalc.Ichimoku(B,
        Round(I.GetParam('tenkan', 9)),
        Round(I.GetParam('kijun', 26)),
        Round(I.GetParam('senkouB', 52)),
        Ten, Kij, SA, SB, Chi);
      // 일목균형표 5선 — 팔레트 인덱스 0~4 로 각 라인 차별화
      I.Series := [
        MakeSeriesIndexed('Tenkan',  sisLine, 0, Ten),  // 전환선
        MakeSeriesIndexed('Kijun',   sisLine, 1, Kij),  // 기준선
        MakeSeriesIndexed('SenkouA', sisLine, 2, SA),   // 선행스팬1
        MakeSeriesIndexed('SenkouB', sisLine, 3, SB),   // 선행스팬2
        MakeSeriesIndexed('Chikou',  sisLine, 4, Chi)   // 후행스팬
      ];
    end);

  Register(Def('VWAP', 'VWAP', sicOverlap, [Pair('period', 0)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeriesIndexed('VWAP', sisLine, 5,
        TStockIndicatorCalc.VWAP(B, Round(I.GetParam('period', 0))))];
    end);

  Register(Def('PSAR', 'Parabolic SAR', sicOverlap,
    [Pair('accel', 0.02), Pair('maxAccel', 0.2)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeriesIndexed('PSAR', sisLine, 0,
        TStockIndicatorCalc.ParabolicSAR(B, I.GetParam('accel', 0.02), I.GetParam('maxAccel', 0.2)))];
    end);

  Register(DefH('Aroon', 'Aroon', sicTrend, [Pair('period', 25)],
    TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [30, 70])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var U, D: TArray<Double>;
    begin
      TStockIndicatorCalc.Aroon(B, Round(I.GetParam('period', 25)), U, D);
      I.Series := [
        MakeSeries('Up', sisLine, TColor($4040E0), U),
        MakeSeries('Down', sisLine, TColor($E04040), D)
      ];
    end);

  Register(Def('TSI', 'TSI', sicMomentum, [Pair('long', 25), Pair('short', 13)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('TSI', sisLine, TColor($FF8040),
        TStockIndicatorCalc.TSI(TStockIndicatorCalc.Closes(B),
          Round(I.GetParam('long', 25)), Round(I.GetParam('short', 13))))];
    end);

  Register(Def('Keltner', 'Keltner Channel', sicOverlap,
    [Pair('period', 20), Pair('atrPeriod', 10), Pair('mult', 2)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var U, M, L: TArray<Double>;
    begin
      TStockIndicatorCalc.KeltnerChannel(B,
        Round(I.GetParam('period', 20)),
        Round(I.GetParam('atrPeriod', 10)),
        I.GetParam('mult', 2), U, M, L);
      I.Series := [
        MakeSeries('Upper', sisLine, TColor($00C0C0), U),
        MakeSeries('Mid', sisLine, TColor($808080), M),
        MakeSeries('Lower', sisLine, TColor($00C0C0), L)
      ];
    end);

  Register(Def('Donchian', 'Donchian Channel', sicOverlap, [Pair('period', 20)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var U, M, L: TArray<Double>;
    begin
      TStockIndicatorCalc.DonchianChannel(B, Round(I.GetParam('period', 20)), U, M, L);
      I.Series := [
        MakeSeries('Upper', sisLine, TColor($00C040), U),
        MakeSeries('Mid', sisLine, TColor($808080), M),
        MakeSeries('Lower', sisLine, TColor($00C040), L)
      ];
    end);

  // 한국 일봉 가격제한 — 직전 종가 ±30% (상한가/하한가).
  Register(Def('PriceLimit', SStockPriceLimit, sicOverlap, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var U, L: TArray<Double>;
    begin
      TStockIndicatorCalc.PriceLimit(B, U, L);
      I.Series := [
        MakeSeries(SStockUpperLimit, sisLine, TColor($0000FF), U),
        MakeSeries(SStockLowerLimit, sisLine, TColor($FF0000), L)
      ];
    end);

  Register(Def('Supertrend', 'Supertrend', sicOverlap,
    [Pair('period', 10), Pair('mult', 3)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('ST', sisLine, TColor($00C040),
        TStockIndicatorCalc.Supertrend(B,
          Round(I.GetParam('period', 10)),
          I.GetParam('mult', 3)), 2.0)];
    end);

  Register(DefH('StochRSI', 'Stochastic RSI', sicMomentum,
    [Pair('rsi', 14), Pair('stoch', 14), Pair('k', 3), Pair('d', 3)],
    TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [20, 80])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var K, D: TArray<Double>;
    begin
      TStockIndicatorCalc.StochasticRSI(TStockIndicatorCalc.Closes(B),
        Round(I.GetParam('rsi', 14)),
        Round(I.GetParam('stoch', 14)),
        Round(I.GetParam('k', 3)),
        Round(I.GetParam('d', 3)), K, D);
      I.Series := [
        MakeSeries('%K', sisLine, TColor($FF8040), K),
        MakeSeries('%D', sisLine, TColor($00FFFF), D)
      ];
    end);

  Register(Def('TRIX', 'TRIX', sicMomentum, [Pair('period', 15)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('TRIX', sisLine, TColor($FFC040),
        TStockIndicatorCalc.TRIX(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 15))))];
    end);

  Register(Def('ADLine', 'A/D Line', sicVolume, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('A/D', sisLine, TColor($00C040), TStockIndicatorCalc.ADLine(B))];
    end);

  Register(Def('ZigZag', 'ZigZag', sicOverlap, [Pair('pct', 5)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('ZigZag', sisLine, TColor($FFFFFF),
        TStockIndicatorCalc.ZigZag(B, I.GetParam('pct', 5)), 1.5)];
    end);

  // MA 변형 시리즈 — 팔레트 인덱스로 테마 자동 갱신
  Register(Def('ZLEMA', 'Zero-Lag EMA', sicOverlap, [Pair('period', 20)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeriesIndexed('ZLEMA', sisLine, 6,
        TStockMACalc.ZLEMA(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 20))))];
    end);

  Register(Def('ALMA', 'Arnaud Legoux MA', sicOverlap,
    [Pair('period', 9), Pair('offset', 0.85), Pair('sigma', 6)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeriesIndexed('ALMA', sisLine, 7,
        TStockMACalc.ALMA(TStockIndicatorCalc.Closes(B),
          Round(I.GetParam('period', 9)),
          I.GetParam('offset', 0.85),
          I.GetParam('sigma', 6)))];
    end);

  Register(Def('T3', 'Tillson T3', sicOverlap,
    [Pair('period', 5), Pair('v', 0.7)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeriesIndexed('T3', sisLine, 3,
        TStockMACalc.T3(TStockIndicatorCalc.Closes(B),
          Round(I.GetParam('period', 5)),
          I.GetParam('v', 0.7)))];
    end);

  Register(Def('VIDYA', 'Variable Index Dynamic Avg', sicOverlap, [Pair('period', 14)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeriesIndexed('VIDYA', sisLine, 2,
        TStockMACalc.VIDYA(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 14))))];
    end);

  Register(Def('FRAMA', 'Fractal Adaptive MA', sicOverlap, [Pair('period', 16)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeriesIndexed('FRAMA', sisLine, 5,
        TStockMACalc.FRAMA(B, Round(I.GetParam('period', 16))))];
    end);

  Register(Def('TRIMA', 'Triangular MA', sicOverlap, [Pair('period', 20)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeriesIndexed('TRIMA', sisLine, 6,
        TStockMACalc.TRIMA(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 20))))];
    end);

  Register(Def('SWMA', 'Sine Weighted MA', sicOverlap, [Pair('period', 14)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeriesIndexed('SWMA', sisLine, 7,
        TStockMACalc.SWMA(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 14))))];
    end);

  Register(Def('SMMA', 'Smoothed MA (Wilder)', sicOverlap, [Pair('period', 14)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeriesIndexed('SMMA', sisLine, 1,
        TStockMACalc.SMMA(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 14))))];
    end);

  Register(Def('MAMA', 'Mesa Adaptive MA (MAMA+FAMA)', sicOverlap,
    [Pair('fastLimit', 0.5), Pair('slowLimit', 0.05)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var M, F: TArray<Double>;
    begin
      TStockMACalc.MAMA(B,
        I.GetParam('fastLimit', 0.5),
        I.GetParam('slowLimit', 0.05),
        M, F);
      I.Series := [
        MakeSeriesIndexed('MAMA', sisLine, 7, M, 1.5),   // 인덱스 7 (스카이/시안 계열)
        MakeSeriesIndexed('FAMA', sisLine, 2, F, 1.2)    // 인덱스 2 (마젠타 계열) — 차별
      ];
    end);

  Register(Def('GMMA', SStockGuppy, sicOverlap, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    const
      CShort: array[0..5] of Integer = (3, 5, 8, 10, 12, 15);
      CLong:  array[0..5] of Integer = (30, 35, 40, 45, 50, 60);
      CShortColors: array[0..5] of TColor = (
        TColor($0040FF), TColor($0060FF), TColor($0080FF),
        TColor($00A0FF), TColor($00C0FF), TColor($00E0FF));
      CLongColors: array[0..5] of TColor = (
        TColor($4040FF), TColor($6060FF), TColor($8080FF),
        TColor($A0A0FF), TColor($C0C0FF), TColor($E0E0FF));
    var
      LCloses: TArray<Double>;
      LSeries: TStockIndicatorSeriesArray;
    begin
      LCloses := TStockIndicatorCalc.Closes(B);
      SetLength(LSeries, 12);
      for var K := 0 to 5 do
      begin
        LSeries[K] := MakeSeries(
          Format('EMA%d', [CShort[K]]), sisLine, CShortColors[K],
          TStockMACalc.EMA(LCloses, CShort[K]));
        LSeries[K + 6] := MakeSeries(
          Format('EMA%d', [CLong[K]]), sisLine, CLongColors[K],
          TStockMACalc.EMA(LCloses, CLong[K]));
      end;
      I.Series := LSeries;
    end);
end;

procedure TStockIndicatorManager.RegisterExtendedMomentum;
begin
  // === 추가 모멘텀 ===
  Register(DefH('RVI', 'Relative Vigor Index', sicMomentum, [Pair('period', 10)],
    TStockIndicatorAxisHint.MakeLevels([-0.5, 0, 0.5], 4)),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var R, S: TArray<Double>;
    begin
      TStockIndicatorCalc.RVI(B, Round(I.GetParam('period', 10)), R, S);
      I.Series := [
        MakeSeries('RVI', sisLine, TColor($00C0FF), R),
        MakeSeries('Signal', sisLine, TColor($FF8040), S)
      ];
    end);

  Register(DefH('TII', 'Trend Intensity Index', sicMomentum,
    [Pair('major', 60), Pair('minor', 30)],
    TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [20, 50, 80])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('TII', sisLine, TColor($00FFC0),
        TStockIndicatorCalc.TII(TStockIndicatorCalc.Closes(B),
          Round(I.GetParam('major', 60)),
          Round(I.GetParam('minor', 30))))];
    end);

  Register(DefH('DeMarker', 'DeMarker Index', sicMomentum, [Pair('period', 14)],
    TStockIndicatorAxisHint.MakeFixed(0, 1, 0, [0.3, 0.5, 0.7])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('DeM', sisLine, TColor($FF80C0),
        TStockIndicatorCalc.DeMarker(B, Round(I.GetParam('period', 14))))];
    end);

  Register(Def('COG', 'Center of Gravity', sicMomentum, [Pair('period', 10)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('COG', sisLine, TColor($FFC0FF),
        TStockIndicatorCalc.CenterOfGravity(TStockIndicatorCalc.Closes(B),
          Round(I.GetParam('period', 10))))];
    end);

  Register(Def('CFO', 'Chande Forecast Osc', sicMomentum, [Pair('period', 14)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('CFO', sisLine, TColor($00FFC0),
        TStockIndicatorCalc.CFO(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 14))))];
    end);

  Register(Def('PGO', 'Pretty Good Oscillator', sicMomentum, [Pair('period', 14)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('PGO', sisLine, TColor($FFA040),
        TStockIndicatorCalc.PGO(B, Round(I.GetParam('period', 14))))];
    end);

  Register(Def('CyberCycle', 'Cyber Cycle (Ehlers)', sicMomentum, [Pair('alpha', 0.07)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('CyberCycle', sisLine, TColor($C0FF40),
        TStockIndicatorCalc.CyberCycle(TStockIndicatorCalc.Closes(B), I.GetParam('alpha', 0.07)))];
    end);

  Register(Def('VHF', 'Vertical Horizontal Filter', sicTrend, [Pair('period', 28)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('VHF', sisLine, TColor($C040FF),
        TStockIndicatorCalc.VHF(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 28))))];
    end);

  Register(Def('TVI', 'Trade Volume Index', sicVolume, [Pair('minTick', 0.5)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('TVI', sisLine, TColor($40C040),
        TStockIndicatorCalc.TVI(B, I.GetParam('minTick', 0.5)))];
    end);

  Register(DefH('TMF', 'Twiggs Money Flow', sicVolume, [Pair('period', 21)],
    TStockIndicatorAxisHint.MakeFixed(-1, 1, 0, [-0.25, 0, 0.25])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('TMF', sisLine, TColor($00FF80),
        TStockIndicatorCalc.TMF(B, Round(I.GetParam('period', 21))))];
    end);

  Register(Def('HASmoothed', SStockHeikinLines, sicOverlap, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var HO, HH, HL, HC: TArray<Double>;
    begin
      TStockIndicatorCalc.HeikinAshi(B, HO, HH, HL, HC);
      I.Series := [
        MakeSeries('HA-Open',  sisLine, TColor($808080), HO, 0.9),
        MakeSeries('HA-High',  sisLine, TColor($00C0C0), HH, 0.7),
        MakeSeries('HA-Low',   sisLine, TColor($00C0C0), HL, 0.7),
        MakeSeries('HA-Close', sisLine, TColor($FFFFFF), HC, 1.2)
      ];
    end);

  Register(Def('ChandeKrollStop', 'Chande Kroll Stop', sicOverlap,
    [Pair('period', 10), Pair('mult', 1), Pair('stopPeriod', 9)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var LS, SS: TArray<Double>;
    begin
      TStockIndicatorCalc.ChandeKrollStop(B,
        Round(I.GetParam('period', 10)),
        I.GetParam('mult', 1),
        Round(I.GetParam('stopPeriod', 9)),
        LS, SS);
      I.Series := [
        MakeSeries('LongStop',  sisLine, TColor($00C040), LS),
        MakeSeries('ShortStop', sisLine, TColor($4040E0), SS)
      ];
    end);

  Register(Def('AO', 'Awesome Oscillator', sicMomentum, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('AO', sisHistogram, TColor($00C0FF), TStockIndicatorCalc.AwesomeOscillator(B))];
    end);

  Register(DefH('UltimateOsc', 'Ultimate Oscillator', sicMomentum,
    [Pair('p1', 7), Pair('p2', 14), Pair('p3', 28)],
    TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [30, 70])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('UO', sisLine, TColor($FF8040),
        TStockIndicatorCalc.UltimateOscillator(B,
          Round(I.GetParam('p1', 7)), Round(I.GetParam('p2', 14)), Round(I.GetParam('p3', 28))))];
    end);

  Register(Def('Klinger', 'Klinger Oscillator', sicMomentum,
    [Pair('fast', 34), Pair('slow', 55)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('KO', sisLine, TColor($FF8040),
        TStockIndicatorCalc.KlingerOscillator(B,
          Round(I.GetParam('fast', 34)), Round(I.GetParam('slow', 55))))];
    end);

  Register(Def('ChaikinOsc', 'Chaikin Oscillator', sicMomentum,
    [Pair('fast', 3), Pair('slow', 10)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('CO', sisLine, TColor($00C040),
        TStockIndicatorCalc.ChaikinOscillator(B,
          Round(I.GetParam('fast', 3)), Round(I.GetParam('slow', 10))))];
    end);

  Register(Def('DPO', 'Detrended Price', sicMomentum, [Pair('period', 20)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('DPO', sisLine, TColor($FF8040),
        TStockIndicatorCalc.DPO(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 20))))];
    end);

  Register(Def('Coppock', 'Coppock Curve', sicMomentum, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('Coppock', sisLine, TColor($FF40FF),
        TStockIndicatorCalc.CoppockCurve(TStockIndicatorCalc.Closes(B)))];
    end);
end;

procedure TStockIndicatorManager.RegisterExtendedTrend;
begin
  // === 추가 추세 ===
  Register(Def('Vortex', 'Vortex', sicTrend, [Pair('period', 14)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var P, M: TArray<Double>;
    begin
      TStockIndicatorCalc.Vortex(B, Round(I.GetParam('period', 14)), P, M);
      I.Series := [
        MakeSeries('VI+', sisLine, TColor($4040E0), P),
        MakeSeries('VI-', sisLine, TColor($E04040), M)];
    end);

  Register(DefH('MassIndex', 'Mass Index', sicTrend,
    [Pair('ema', 9), Pair('sum', 25)],
    TStockIndicatorAxisHint.MakeLevels([26.5, 27], 4)),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('MI', sisLine, TColor($FF40FF),
        TStockIndicatorCalc.MassIndex(B,
          Round(I.GetParam('ema', 9)), Round(I.GetParam('sum', 25))))];
    end);

  Register(Def('DMI', 'DMI (+DI/-DI)', sicTrend, [Pair('period', 14)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var P, M: TArray<Double>;
    begin
      TStockIndicatorCalc.DMI(B, Round(I.GetParam('period', 14)), P, M);
      I.Series := [
        MakeSeries('+DI', sisLine, TColor($4040E0), P),
        MakeSeries('-DI', sisLine, TColor($E04040), M)];
    end);

  Register(Def('KAMA', 'Kaufman MA', sicOverlap, [Pair('period', 10)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('KAMA', sisLine, TColor($00C0FF),
        TStockIndicatorCalc.KAMA(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 10))))];
    end);

  Register(Def('HullMA', 'Hull MA', sicOverlap, [Pair('period', 16)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('HMA', sisLine, TColor($FFC040),
        TStockIndicatorCalc.HullMA(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 16))))];
    end);

  Register(Def('LinReg', 'Linear Regression', sicOverlap, [Pair('period', 14)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('LinReg', sisLine, TColor($00FFFF),
        TStockIndicatorCalc.LinearRegression(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 14))))];
    end);
end;

procedure TStockIndicatorManager.RegisterExtendedVolume;
begin
  // === 추가 거래량 ===
  Register(Def('VWMA', 'Volume Weighted MA', sicOverlap, [Pair('period', 20)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('VWMA', sisLine, TColor($00C0C0),
        TStockIndicatorCalc.VWMA(B, Round(I.GetParam('period', 20))))];
    end);

  Register(Def('ForceIndex', 'Force Index', sicVolume, [Pair('period', 13)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('FI', sisLine, TColor($00C040),
        TStockIndicatorCalc.ForceIndex(B, Round(I.GetParam('period', 13))))];
    end);

  Register(Def('EOM', 'Ease of Movement', sicVolume, [Pair('period', 14)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('EOM', sisLine, TColor($00C040),
        TStockIndicatorCalc.EaseOfMovement(B, Round(I.GetParam('period', 14))))];
    end);

  Register(Def('NVI', 'Negative Volume Index', sicVolume, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('NVI', sisLine, TColor($00C040), TStockIndicatorCalc.NVI(B))];
    end);

  Register(Def('PVI', 'Positive Volume Index', sicVolume, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('PVI', sisLine, TColor($00C040), TStockIndicatorCalc.PVI(B))];
    end);

  Register(Def('PVT', 'Price Volume Trend', sicVolume, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('PVT', sisLine, TColor($00C040), TStockIndicatorCalc.PVT(B))];
    end);
end;

procedure TStockIndicatorManager.RegisterExtendedVolatility;
begin
  // === 추가 변동성 ===
  Register(Def('HistVol', 'Historical Volatility', sicVolatility, [Pair('period', 20)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('HV', sisLine, TColor($00C0C0),
        TStockIndicatorCalc.HistoricalVolatility(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 20))))];
    end);

  Register(Def('NATR', 'Normalized ATR (%)', sicVolatility, [Pair('period', 14)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('NATR', sisLine, TColor($40C0FF),
        TStockIndicatorCalc.NATR(B, Round(I.GetParam('period', 14))))];
    end);

  Register(Def('ChaikinVol', 'Chaikin Volatility', sicVolatility,
    [Pair('period', 10), Pair('roc', 10)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('CV', sisLine, TColor($00C0C0),
        TStockIndicatorCalc.ChaikinVolatility(B,
          Round(I.GetParam('period', 10)), Round(I.GetParam('roc', 10))))];
    end);
end;

procedure TStockIndicatorManager.RegisterKoreanHTS;
begin
  // === 한국 HTS ===
  Register(DefH('KDJ', 'KDJ', sicMomentum,
    [Pair('k', 9), Pair('d', 3)],
    TStockIndicatorAxisHint.MakeFixed(-20, 120, 0, [20, 50, 80])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var K, D, J: TArray<Double>;
    begin
      TStockIndicatorCalc.Stochastic(B, Round(I.GetParam('k', 9)),
        Round(I.GetParam('d', 3)), K, D);
      SetLength(J, Length(K));
      for var Idx := 0 to High(K) do
        if IsNaN(K[Idx]) or IsNaN(D[Idx]) then J[Idx] := NaN
        else
        begin
          J[Idx] := 3 * K[Idx] - 2 * D[Idx];
        end;

      I.Series := [
        MakeSeries('K', sisLine, TColor($00C0FF), K),
        MakeSeries('D', sisLine, TColor($FF8040), D),
        MakeSeries('J', sisLine, TColor($FF40FF), J)
      ];
    end);

  Register(Def('PivotPoints', 'Pivot Points', sicOverlap, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var P, R1, R2, S1, S2: TArray<Double>;
    begin
      TStockIndicatorCalc.PivotPoints(B, P, R1, R2, S1, S2);
      I.Series := [
        MakeSeries('PP', sisLine, TColor($FFFFFF), P, 1.5),
        MakeSeries('R1', sisLine, TColor($4040E0), R1, 0.8),
        MakeSeries('R2', sisLine, TColor($4040E0), R2, 0.8),
        MakeSeries('S1', sisLine, TColor($E04040), S1, 0.8),
        MakeSeries('S2', sisLine, TColor($E04040), S2, 0.8)];
    end);

  Register(Def('ElderRay', 'Elder Ray', sicMomentum, [Pair('period', 13)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var P, M: TArray<Double>;
    begin
      P := TStockIndicatorCalc.ElderRayBull(B, Round(I.GetParam('period', 13)));
      M := TStockIndicatorCalc.ElderRayBear(B, Round(I.GetParam('period', 13)));
      I.Series := [
        MakeSeries('Bull', sisHistogram, TColor($4040E0), P),
        MakeSeries('Bear', sisHistogram, TColor($E04040), M)];
    end);

  Register(Def('Alligator', 'Williams Alligator', sicOverlap, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var J, T, L: TArray<Double>;
    begin
      TStockIndicatorCalc.WilliamsAlligator(B, J, T, L);
      I.Series := [
        MakeSeries('Jaw',   sisLine, TColor($4040E0), J),
        MakeSeries('Teeth', sisLine, TColor($E04040), T),
        MakeSeries('Lips',  sisLine, TColor($00C040), L)];
    end);

  Register(DefH('Choppiness', 'Choppiness Index', sicTrend, [Pair('period', 14)],
    TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [38.2, 61.8])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('CI', sisLine, TColor($FF40FF),
        TStockIndicatorCalc.ChoppinessIndex(B, Round(I.GetParam('period', 14))))];
    end);

  Register(Def('VolumePower', SStockVolumePower, sicKorean, [Pair('period', 20)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('VP', sisLine, TColor($FF40C0),
        TStockIndicatorCalc.VolumePower(B, Round(I.GetParam('period', 20))))];
    end);

  // 체결강도 CCI — 거래량파워(OHLC 추정 체결강도) 위에 CCI 적용. ±100 레벨.
  Register(DefH('VolumePowerCCI', SStockVolumePowerCci, sicKorean,
    [Pair('vp_period', 5), Pair('cci_period', 20)],
    TStockIndicatorAxisHint.MakeLevels([-100, 0, 100], 4)),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries(SStockVolumePowerCciLine, sisLine, TColor($FF8040),
        TStockIndicatorCalc.VolumePowerCCI(B,
          Round(I.GetParam('vp_period', 5)),
          Round(I.GetParam('cci_period', 20))))];
    end);
end;

procedure TStockIndicatorManager.RegisterAdvancedSet;
begin
  // === 고급 지표 ===
  Register(Def('Fisher', 'Fisher Transform', sicMomentum, [Pair('period', 9)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('Fisher', sisLine, TColor($FF8040),
        TStockIndicatorCalc.FisherTransform(B, Round(I.GetParam('period', 9))))];
    end);

  Register(DefH('WaveTrend', 'Wave Trend', sicMomentum, [Pair('n1', 10), Pair('n2', 21)],
    TStockIndicatorAxisHint.MakeLevels([-60, 0, 60], 4)),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var W1, W2: TArray<Double>;
    begin
      TStockIndicatorCalc.WaveTrend(B, Round(I.GetParam('n1', 10)), Round(I.GetParam('n2', 21)), W1, W2);
      I.Series := [
        MakeSeries('WT1', sisLine, TColor($00C0FF), W1),
        MakeSeries('WT2', sisLine, TColor($FF40FF), W2)];
    end);

  Register(DefH('SchaffTC', 'Schaff Trend Cycle', sicMomentum,
    [Pair('fast', 23), Pair('slow', 50), Pair('cycle', 10)],
    TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [25, 75])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('STC', sisLine, TColor($FF8040),
        TStockIndicatorCalc.SchaffTC(TStockIndicatorCalc.Closes(B),
          Round(I.GetParam('fast', 23)),
          Round(I.GetParam('slow', 50)),
          Round(I.GetParam('cycle', 10))))];
    end);

  Register(DefH('ConnorsRSI', 'Connors RSI', sicMomentum,
    [Pair('rsi', 3), Pair('streak', 2), Pair('rank', 100)],
    TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [30, 70])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('CRSI', sisLine, TColor($FF8040),
        TStockIndicatorCalc.ConnorsRSI(TStockIndicatorCalc.Closes(B),
          Round(I.GetParam('rsi', 3)),
          Round(I.GetParam('streak', 2)),
          Round(I.GetParam('rank', 100))))];
    end);

  Register(Def('Squeeze', 'Squeeze Momentum', sicMomentum,
    [Pair('bbPeriod', 20), Pair('bbStd', 2), Pair('kcPeriod', 20), Pair('kcMult', 1.5)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('SQZ', sisHistogram, TColor($00C0FF),
        TStockIndicatorCalc.SqueezeMomentum(B,
          Round(I.GetParam('bbPeriod', 20)), I.GetParam('bbStd', 2),
          Round(I.GetParam('kcPeriod', 20)), I.GetParam('kcMult', 1.5)))];
    end);

  Register(Def('ElderImpulse', 'Elder Impulse', sicTrend, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('Imp', sisHistogram, TColor($FF40FF), TStockIndicatorCalc.ElderImpulse(B))];
    end);

  Register(Def('PivotsCamarilla', 'Pivots Camarilla', sicOverlap, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var P, R1, R2, S1, S2: TArray<Double>;
    begin
      TStockIndicatorCalc.PivotPointsCamarilla(B, P, R1, R2, S1, S2);
      I.Series := [
        MakeSeries('PP', sisLine, TColor($FFFFFF), P, 1.5),
        MakeSeries('R1', sisLine, TColor($4040E0), R1, 0.8),
        MakeSeries('R2', sisLine, TColor($4040E0), R2, 0.8),
        MakeSeries('S1', sisLine, TColor($E04040), S1, 0.8),
        MakeSeries('S2', sisLine, TColor($E04040), S2, 0.8)];
    end);

  Register(Def('PivotsWoodie', 'Pivots Woodie', sicOverlap, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var P, R1, R2, S1, S2: TArray<Double>;
    begin
      TStockIndicatorCalc.PivotPointsWoodie(B, P, R1, R2, S1, S2);
      I.Series := [
        MakeSeries('PP', sisLine, TColor($FFFFFF), P, 1.5),
        MakeSeries('R1', sisLine, TColor($4040E0), R1, 0.8),
        MakeSeries('R2', sisLine, TColor($4040E0), R2, 0.8),
        MakeSeries('S1', sisLine, TColor($E04040), S1, 0.8),
        MakeSeries('S2', sisLine, TColor($E04040), S2, 0.8)];
    end);

  Register(Def('PivotsFib', 'Pivots Fibonacci', sicOverlap, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var P, R1, R2, S1, S2: TArray<Double>;
    begin
      TStockIndicatorCalc.PivotPointsFibonacci(B, P, R1, R2, S1, S2);
      I.Series := [
        MakeSeries('PP', sisLine, TColor($FFFFFF), P, 1.5),
        MakeSeries('R1 0.382', sisLine, TColor($4040E0), R1, 0.8),
        MakeSeries('R2 0.618', sisLine, TColor($4040E0), R2, 0.8),
        MakeSeries('S1 0.382', sisLine, TColor($E04040), S1, 0.8),
        MakeSeries('S2 0.618', sisLine, TColor($E04040), S2, 0.8)];
    end);

  Register(Def('McGinley', 'McGinley Dynamic', sicOverlap, [Pair('period', 14)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('MG', sisLine, TColor($00C0FF),
        TStockIndicatorCalc.McGinleyDynamic(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 14))))];
    end);
end;

procedure TStockIndicatorManager.RegisterAdditionalSet;
begin
  // === 추가 15종 ===
  Register(DefH('BBPctB', 'BB %B', sicMomentum, [Pair('period', 20), Pair('stddev', 2)],
    TStockIndicatorAxisHint.MakeLevels([0, 0.5, 1], 4)),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('%B', sisLine, TColor($FF8040),
        TStockIndicatorCalc.BollingerPctB(TStockIndicatorCalc.Closes(B),
          Round(I.GetParam('period', 20)), I.GetParam('stddev', 2)))];
    end);

  Register(Def('BBWidth', 'BB Bandwidth', sicVolatility,
    [Pair('period', 20), Pair('stddev', 2)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('BBW', sisLine, TColor($00C0C0),
        TStockIndicatorCalc.BollingerBandwidth(TStockIndicatorCalc.Closes(B),
          Round(I.GetParam('period', 20)), I.GetParam('stddev', 2)))];
    end);

  Register(DefH('AroonOsc', 'Aroon Oscillator', sicTrend, [Pair('period', 25)],
    TStockIndicatorAxisHint.MakeFixed(-100, 100, 0, [0])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('AroonOsc', sisHistogram, TColor($FF40FF),
        TStockIndicatorCalc.AroonOscillator(B, Round(I.GetParam('period', 25))))];
    end);

  Register(DefH('StochSlow', 'Stochastic Slow', sicMomentum,
    [Pair('k', 14), Pair('slow', 3), Pair('d', 3)],
    TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [20, 80])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var K, D: TArray<Double>;
    begin
      TStockIndicatorCalc.StochasticSlow(B,
        Round(I.GetParam('k', 14)), Round(I.GetParam('slow', 3)),
        Round(I.GetParam('d', 3)), K, D);
      I.Series := [
        MakeSeries('%K', sisLine, TColor($FF8040), K),
        MakeSeries('%D', sisLine, TColor($00FFFF), D)];
    end);

  Register(Def('PPO', 'Percentage Price Oscillator', sicMomentum,
    [Pair('fast', 12), Pair('slow', 26), Pair('signal', 9)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var P, S, H: TArray<Double>;
    begin
      TStockIndicatorCalc.PPO(TStockIndicatorCalc.Closes(B),
        Round(I.GetParam('fast', 12)), Round(I.GetParam('slow', 26)),
        Round(I.GetParam('signal', 9)), P, S, H);
      I.Series := [
        MakeSeries('PPO', sisLine, TColor($FF8040), P),
        MakeSeries('Signal', sisLine, TColor($00FFFF), S),
        MakeSeries('Hist', sisHistogram, TColor($808080), H)];
    end);

  Register(Def('VolumeOsc', 'Volume Oscillator', sicVolume,
    [Pair('fast', 5), Pair('slow', 20)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('VO', sisLine, TColor($00C040),
        TStockIndicatorCalc.VolumeOscillator(B,
          Round(I.GetParam('fast', 5)), Round(I.GetParam('slow', 20))))];
    end);

  Register(Def('PVO', 'Percentage Volume Osc', sicVolume,
    [Pair('fast', 12), Pair('slow', 26)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('PVO', sisLine, TColor($40FFC0),
        TStockIndicatorCalc.PVO(B,
          Round(I.GetParam('fast', 12)), Round(I.GetParam('slow', 26))))];
    end);

  Register(DefH('SMI', 'Stochastic Momentum Index', sicMomentum,
    [Pair('period', 14), Pair('smoothK', 3), Pair('smoothD', 3)],
    TStockIndicatorAxisHint.MakeLevels([-40, 0, 40], 4)),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('SMI', sisLine, TColor($FF8040),
        TStockIndicatorCalc.SMI(B,
          Round(I.GetParam('period', 14)),
          Round(I.GetParam('smoothK', 3)),
          Round(I.GetParam('smoothD', 3))))];
    end);

  Register(Def('UlcerIdx', 'Ulcer Index', sicVolatility, [Pair('period', 14)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('UI', sisLine, TColor($00C0C0),
        TStockIndicatorCalc.UlcerIndex(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 14))))];
    end);

  Register(Def('MedianPrice', 'Median Price', sicOverlap, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('Median', sisLine, TColor($00C0FF),
        TStockIndicatorCalc.MedianPrice(B))];
    end);

  Register(Def('TypicalPrice', 'Typical Price', sicOverlap, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('TP', sisLine, TColor($00C0FF),
        TStockIndicatorCalc.TypicalPrice(B))];
    end);

  Register(Def('WeightedClose', 'Weighted Close', sicOverlap, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('WC', sisLine, TColor($00C0FF),
        TStockIndicatorCalc.WeightedClose(B))];
    end);

  Register(Def('MACDHist', 'MACD Histogram', sicMomentum,
    [Pair('fast', 12), Pair('slow', 26), Pair('signal', 9)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('MACDHist', sisHistogram, TColor($808080),
        TStockIndicatorCalc.MACDHist(TStockIndicatorCalc.Closes(B),
          Round(I.GetParam('fast', 12)), Round(I.GetParam('slow', 26)),
          Round(I.GetParam('signal', 9))))];
    end);

  Register(Def('PriceChannel', 'Price Channel', sicOverlap, [Pair('period', 20)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var H, L: TArray<Double>;
    begin
      H := TStockIndicatorCalc.PriceChannelHigh(B, Round(I.GetParam('period', 20)));
      L := TStockIndicatorCalc.PriceChannelLow(B, Round(I.GetParam('period', 20)));
      I.Series := [
        MakeSeries('Upper', sisLine, TColor($4040E0), H),
        MakeSeries('Lower', sisLine, TColor($E04040), L)];
    end);

  // VR(26) 와 의미 다른 별개 지표 — 평균 대비 단순 비율
  Register(Def('VolumeRatio', SStockVolumeRatio, sicKorean, [Pair('period', 20)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('VR%', sisLine, TColor($FF40C0),
        TStockIndicatorCalc.VolumeRatio(B, Round(I.GetParam('period', 20))))];
    end);

  Register(DefH('HighLowPos', SStockHighLowPosition, sicMomentum, [Pair('period', 252)],
    TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [25, 50, 75])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('HL%', sisLine, TColor($FF40C0),
        TStockIndicatorCalc.HighLowPosition(B, Round(I.GetParam('period', 252))))];
    end);
end;

procedure TStockIndicatorManager.RegisterKoreanVariants;
begin
  // === 한국 HTS 변형 13종 ===
  Register(Def('PRR', 'Price Range Ratio', sicKorean, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('PRR', sisLine, TColor($FF40C0), TStockIndicatorCalc.PRR(B))];
    end);

  Register(DefH('DMIOsc', 'DMI Oscillator', sicTrend, [Pair('period', 14)],
    TStockIndicatorAxisHint.MakeFixed(-100, 100, 0, [0])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('DMI', sisHistogram, TColor($FF40FF),
        TStockIndicatorCalc.DMIOscillator(B, Round(I.GetParam('period', 14))))];
    end);

  Register(Def('DonchianWidth', 'Donchian Width', sicVolatility, [Pair('period', 20)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('DW', sisLine, TColor($00C0C0),
        TStockIndicatorCalc.DonchianWidth(B, Round(I.GetParam('period', 20))))];
    end);

  Register(DefH('RSICutler', 'RSI (Cutler)', sicMomentum, [Pair('period', 14)],
    TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [30, 70])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('RSI-C', sisLine, TColor($FF8040),
        TStockIndicatorCalc.RSICutler(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 14))))];
    end);

  Register(Def('MAAlignment', SStockMaAlignment, sicKorean,
    [Pair('p1', 5), Pair('p2', 20), Pair('p3', 60), Pair('p4', 120)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('Align', sisHistogram, TColor($FF40C0),
        TStockIndicatorCalc.MAAlignment(TStockIndicatorCalc.Closes(B),
          Round(I.GetParam('p1', 5)), Round(I.GetParam('p2', 20)),
          Round(I.GetParam('p3', 60)), Round(I.GetParam('p4', 120))))];
    end);

  Register(Def('BullVolume', 'Bull Volume', sicVolume, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('Bull', sisHistogram, TColor($4040E0), TStockIndicatorCalc.BullVolume(B))];
    end);

  Register(Def('BearVolume', 'Bear Volume', sicVolume, []),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('Bear', sisHistogram, TColor($E04040), TStockIndicatorCalc.BearVolume(B))];
    end);

  Register(Def('Granville', 'Granville Signal', sicKorean, [Pair('period', 200)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('Gran', sisHistogram, TColor($FF40C0),
        TStockIndicatorCalc.GranvilleSignal(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 200))))];
    end);

  Register(Def('OBVSignal', 'OBV + Signal', sicVolume, [Pair('period', 13)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    var O, S: TArray<Double>;
    begin
      TStockIndicatorCalc.OBVSignal(B, Round(I.GetParam('period', 13)), O, S);
      I.Series := [
        MakeSeries('OBV', sisLine, TColor($00C040), O),
        MakeSeries('Signal', sisLine, TColor($00FFFF), S)];
    end);

  Register(DefH('BBWPctile', 'BBW Percentile', sicVolatility,
    [Pair('lookback', 100), Pair('period', 20), Pair('stddev', 2)],
    TStockIndicatorAxisHint.MakeFixed(0, 100, 0, [20, 80])),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('BBW%ile', sisLine, TColor($00C0C0),
        TStockIndicatorCalc.BBWidthPercentile(TStockIndicatorCalc.Closes(B),
          Round(I.GetParam('lookback', 100)),
          Round(I.GetParam('period', 20)),
          I.GetParam('stddev', 2)))];
    end);

  Register(Def('TimeDisparity', SStockTimeDisparity, sicKorean,
    [Pair('short', 5), Pair('long', 20)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('TD', sisLine, TColor($FF40C0),
        TStockIndicatorCalc.TimeDisparity(TStockIndicatorCalc.Closes(B),
          Round(I.GetParam('short', 5)), Round(I.GetParam('long', 20))))];
    end);

  Register(Def('DisparityROC', 'Disparity ROC', sicKorean,
    [Pair('disp', 20), Pair('roc', 5)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('DispROC', sisLine, TColor($FF40C0),
        TStockIndicatorCalc.DisparityROC(TStockIndicatorCalc.Closes(B),
          Round(I.GetParam('disp', 20)), Round(I.GetParam('roc', 5))))];
    end);

  Register(Def('CCV', 'Close Change Velocity', sicMomentum, [Pair('period', 5)]),
    procedure(B: TStockBars; I: TStockIndicatorInstance)
    begin
      I.Series := [MakeSeries('CCV', sisLine, TColor($FF8040),
        TStockIndicatorCalc.CCV(TStockIndicatorCalc.Closes(B), Round(I.GetParam('period', 5))))];
    end);
end;

{$ENDREGION}

initialization
  IndicatorResStrings[0].Res := @SStockPriceMA; IndicatorResStrings[0].Name := 'SStockPriceMA';
  IndicatorResStrings[1].Res := @SStockLcHc; IndicatorResStrings[1].Name := 'SStockLcHc';
  IndicatorResStrings[2].Res := @SStockAbRatio; IndicatorResStrings[2].Name := 'SStockAbRatio';
  IndicatorResStrings[3].Res := @SStockVolumeBars; IndicatorResStrings[3].Name := 'SStockVolumeBars';
  IndicatorResStrings[4].Res := @SStockVolumeUp; IndicatorResStrings[4].Name := 'SStockVolumeUp';
  IndicatorResStrings[5].Res := @SStockVolumeDown; IndicatorResStrings[5].Name := 'SStockVolumeDown';
  IndicatorResStrings[6].Res := @SStockDisparity; IndicatorResStrings[6].Name := 'SStockDisparity';
  IndicatorResStrings[7].Res := @SStockPsychological; IndicatorResStrings[7].Name := 'SStockPsychological';
  IndicatorResStrings[8].Res := @SStockVolumeRatioVr; IndicatorResStrings[8].Name := 'SStockVolumeRatioVr';
  IndicatorResStrings[9].Res := @SStockIchimoku; IndicatorResStrings[9].Name := 'SStockIchimoku';
  IndicatorResStrings[10].Res := @SStockPriceLimit; IndicatorResStrings[10].Name := 'SStockPriceLimit';
  IndicatorResStrings[11].Res := @SStockUpperLimit; IndicatorResStrings[11].Name := 'SStockUpperLimit';
  IndicatorResStrings[12].Res := @SStockLowerLimit; IndicatorResStrings[12].Name := 'SStockLowerLimit';
  IndicatorResStrings[13].Res := @SStockGuppy; IndicatorResStrings[13].Name := 'SStockGuppy';
  IndicatorResStrings[14].Res := @SStockHeikinLines; IndicatorResStrings[14].Name := 'SStockHeikinLines';
  IndicatorResStrings[15].Res := @SStockVolumePower; IndicatorResStrings[15].Name := 'SStockVolumePower';
  IndicatorResStrings[16].Res := @SStockVolumePowerCci; IndicatorResStrings[16].Name := 'SStockVolumePowerCci';
  IndicatorResStrings[17].Res := @SStockVolumePowerCciLine; IndicatorResStrings[17].Name := 'SStockVolumePowerCciLine';
  IndicatorResStrings[18].Res := @SStockVolumeRatio; IndicatorResStrings[18].Name := 'SStockVolumeRatio';
  IndicatorResStrings[19].Res := @SStockHighLowPosition; IndicatorResStrings[19].Name := 'SStockHighLowPosition';
  IndicatorResStrings[20].Res := @SStockMaAlignment; IndicatorResStrings[20].Name := 'SStockMaAlignment';
  IndicatorResStrings[21].Res := @SStockTimeDisparity; IndicatorResStrings[21].Name := 'SStockTimeDisparity';
  RegisterLangStrings('Stock.Indicators', IndicatorResStrings);

finalization
  UnregisterLangStrings(IndicatorResStrings);

end.
