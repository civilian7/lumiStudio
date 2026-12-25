/// <summary>자동 지지·저항선 — 꺾인 자리(스윙의 고점과 저점)를 가까운 값끼리 묶어, 여러 번 닿은 가격대를 찾는다.</summary>
unit Stock.Levels;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  System.Generics.Collections,
  System.Generics.Defaults,
  Stock.Types,
  Stock.Bars;
{$ENDREGION}

type
  /// <summary>꺾인 자리 하나.</summary>
  TStockPivot = record
    /// <summary>봉의 번호.</summary>
    Bar: Integer;
    Price: Double;
    /// <summary>고점인지. 아니면 저점이다.</summary>
    IsPeak: Boolean;
  end;

  /// <summary>지지·저항을 찾는 조건.</summary>
  TStockLevelParams = record
    /// <summary>꺾였다고 보는 되돌림(%). 일봉에 맞춘 값이라 분봉에는 작게, 주봉·월봉에는 크게 준다.</summary>
    SwingPercent: Double;
    /// <summary>같은 가격대로 묶는 거리(%): 이웃한 값의 차가 이보다 작으면 한 묶음이다.</summary>
    TolerancePercent: Double;
    /// <summary>적어도 닿아야 하는 횟수. 2보다 작게 주어도 2다.</summary>
    MinTouches: Integer;
    /// <summary>낼 선의 수(강한 것부터).</summary>
    MaxCount: Integer;
    /// <summary>뒤에서 몇 봉을 볼지. 0 이면 모두.</summary>
    Lookback: Integer;
    /// <summary>마지막 종가에서 이만큼(%) 넘게 떨어진 가격대는 뺀다. 0 이면 가리지 않는다.</summary>
    RangePercent: Double;
    /// <summary>되돌림 3%, 묶는 거리 0.8%, 세 번 이상, 여섯 개까지, 뒤의 250봉.</summary>
    class function Default: TStockLevelParams; static;
    /// <summary>추세선의 기본 조건: 되돌림 3%, 선에서 0.5% 안이면 닿은 것, 세 번 이상, 뒤의 250봉.</summary>
    class function TrendDefault: TStockLevelParams; static;
  end;

  /// <summary>지지선이나 저항선 하나.</summary>
  TStockLevel = record
    /// <summary>가격대의 대푯값(묶음의 평균).</summary>
    Price: Double;
    /// <summary>닿은 횟수.</summary>
    Touches: Integer;
    /// <summary>처음과 마지막으로 닿은 봉의 번호.</summary>
    First, Last: Integer;
    /// <summary>마지막 종가보다 위에 있어 저항인지. 아니면(같아도) 지지다.</summary>
    IsResistance: Boolean;
  end;

  /// <summary>스스로 찾은 추세선 하나 — 저점끼리(지지)나 고점끼리(저항) 이은 곧은 선.</summary>
  TStockTrendLine = record
    /// <summary>고점을 이은 저항선인지. 아니면 저점을 이은 지지선이다.</summary>
    IsResistance: Boolean;
    /// <summary>선을 정한 두 점(봉의 번호와 값). 앞의 것이 먼저다.</summary>
    Bar1, Bar2: Integer;
    Price1, Price2: Double;
    /// <summary>봉 하나에 값이 바뀌는 크기.</summary>
    Slope: Double;
    /// <summary>선에 닿은 꺾인 자리의 수(정한 두 점도 센다).</summary>
    Touches: Integer;
    /// <summary>그 봉에서의 선의 값.</summary>
    function ValueAt(ABar: Integer): Double;
  end;

  TStockLevels = class
  public
    /// <summary>꺾인 자리들: 고점에서 APercent 넘게 내리면 그 고점이, 저점에서 그만큼 오르면 그 저점이 굳는다.</summary>
    /// <remarks>마지막 것은 아직 가고 있는 흐름의 끝이라 뒤에 바뀔 수 있다.</remarks>
    class function Pivots(ABars: TStockBars; AFrom: Integer; APercent: Double): TArray<TStockPivot>; static;
    /// <summary>지지·저항선을 값이 낮은 것부터 낸다. 고점과 저점을 섞어 묶으므로, 뚫린 저항이 지지가 되어도 한 선이다.</summary>
    /// <remarks>굳은 자리만 쓴다 — 아직 가고 있는 마지막 흐름의 끝은 뺀다.</remarks>
    class function Find(ABars: TStockBars; const AParams: TStockLevelParams): TArray<TStockLevel>; static;
    /// <summary>아직 뚫리지 않은 추세선을 지지와 저항에서 하나씩 낸다(없으면 빠진다, 지지가 먼저). 같은 쪽의 굳은 자리 가운데
    ///   뒤의 여덟을 둘씩 이어 보고, 가장 많이 닿은 것을, 같으면 긴 것을, 또 같으면 늦은 것을 고른다.</summary>
    /// <remarks>첫 점 뒤의 봉 가운데 하나라도 저가가 지지선 아래로, 고가가 저항선 위로 TolerancePercent 넘게 나갔으면 뚫린
    ///   것이다. MaxCount 와 RangePercent 는 쓰지 않는다.</remarks>
    class function Trends(ABars: TStockBars; const AParams: TStockLevelParams): TArray<TStockTrendLine>; static;
  end;

implementation

class function TStockLevelParams.Default: TStockLevelParams;
begin
  Result.SwingPercent := 3;
  Result.TolerancePercent := 0.8;
  Result.MinTouches := 3;
  Result.MaxCount := 6;
  Result.Lookback := 250;
  Result.RangePercent := 0;
end;

class function TStockLevelParams.TrendDefault: TStockLevelParams;
begin
  Result := Default;
  Result.TolerancePercent := 0.5;
end;

function TStockTrendLine.ValueAt(ABar: Integer): Double;
begin
  Result := Price1 + Slope * (ABar - Bar1);
end;

class function TStockLevels.Trends(ABars: TStockBars; const AParams: TStockLevelParams): TArray<TStockTrendLine>;
const
  { 같은 쪽에서 이어 보는 자리의 수(뒤에서부터) }
  CANDIDATES = 8;
begin
  Result := nil;
  var LCount := ABars.Count;
  var LFrom := if AParams.Lookback > 0 then Max(0, LCount - AParams.Lookback) else 0;
  if LCount - LFrom < 3 then
  begin
    Exit;
  end;

  var LPivots := Pivots(ABars, LFrom, AParams.SwingPercent);
  var LNear := AParams.TolerancePercent / 100;
  var LNeeded := Max(2, AParams.MinTouches);
  for var LIsPeak := False to True do
  begin
    // 굳은 자리 가운데 같은 쪽의 것, 뒤에서 여덟
    var LPoints: TArray<TStockPivot> := nil;
    for var I := High(LPivots) - 1 downto 0 do
    begin
      if (LPivots[I].IsPeak = LIsPeak) and not IsNan(LPivots[I].Price) and (LPivots[I].Price > 0) and
        (Length(LPoints) < CANDIDATES) then
      begin
        Insert(LPivots[I], LPoints, 0);
      end;
    end;

    var LBest: TStockTrendLine;
    var LHasBest := False;
    for var LA := 0 to High(LPoints) - 1 do
    begin
      for var LB := LA + 1 to High(LPoints) do
      begin
        var LLine: TStockTrendLine;
        LLine.IsResistance := LIsPeak;
        LLine.Bar1 := LPoints[LA].Bar;
        LLine.Price1 := LPoints[LA].Price;
        LLine.Bar2 := LPoints[LB].Bar;
        LLine.Price2 := LPoints[LB].Price;
        if LLine.Bar2 = LLine.Bar1 then
        begin
          Continue;
        end;

        LLine.Slope := (LLine.Price2 - LLine.Price1) / (LLine.Bar2 - LLine.Bar1);

        // 첫 점 뒤로 한 번이라도 뚫렸으면 버린다
        var LIsBroken := False;
        for var K := LLine.Bar1 to LCount - 1 do
        begin
          var LValue := LLine.ValueAt(K);
          if not (LValue > 0) or
            (LIsPeak and (ABars[K].High > LValue * (1 + LNear))) or
            (not LIsPeak and (ABars[K].Low < LValue * (1 - LNear))) then
          begin
            LIsBroken := True;
            Break;
          end;
        end;

        if LIsBroken then
        begin
          Continue;
        end;

        LLine.Touches := 0;
        for var LPoint in LPoints do
        begin
          var LValue := LLine.ValueAt(LPoint.Bar);
          if (LPoint.Bar >= LLine.Bar1) and (Abs(LPoint.Price - LValue) <= LValue * LNear) then
          begin
            Inc(LLine.Touches);
          end;
        end;

        if LLine.Touches < LNeeded then
        begin
          Continue;
        end;

        var LSpan := LLine.Bar2 - LLine.Bar1;
        var LBestSpan := LBest.Bar2 - LBest.Bar1;
        if not LHasBest or (LLine.Touches > LBest.Touches) or
          ((LLine.Touches = LBest.Touches) and
          ((LSpan > LBestSpan) or ((LSpan = LBestSpan) and (LLine.Bar2 > LBest.Bar2)))) then
        begin
          LBest := LLine;
          LHasBest := True;
        end;
      end;
    end;

    if LHasBest then
    begin
      Result := Result + [LBest];
    end;
  end;
end;

class function TStockLevels.Pivots(ABars: TStockBars; AFrom: Integer; APercent: Double): TArray<TStockPivot>;

  function Pivot(ABar: Integer; APrice: Double; AIsPeak: Boolean): TStockPivot;
  begin
    Result.Bar := ABar;
    Result.Price := APrice;
    Result.IsPeak := AIsPeak;
  end;

begin
  Result := nil;
  AFrom := Max(AFrom, 0);
  if ABars.Count - AFrom < 2 then
  begin
    Exit;
  end;

  var LTurn := if IsNan(APercent) or (APercent <= 0) then 0.05 else APercent / 100;
  var LHigh := ABars[AFrom].High;
  var LLow := ABars[AFrom].Low;
  var LHighAt := AFrom;
  var LLowAt := AFrom;
  var LWay := 0;
  for var I := AFrom + 1 to ABars.Count - 1 do
  begin
    var LBar := ABars[I];
    if LWay >= 0 then
    begin
      if LBar.High >= LHigh then
      begin
        LHigh := LBar.High;
        LHighAt := I;
      end
      else if (LHigh > 0) and ((LHigh - LBar.Low) / LHigh >= LTurn) then
      begin
        Result := Result + [Pivot(LHighAt, LHigh, True)];
        LWay := -1;
        LLow := LBar.Low;
        LLowAt := I;
      end;
    end;

    if LWay <= 0 then
    begin
      if LBar.Low <= LLow then
      begin
        LLow := LBar.Low;
        LLowAt := I;
      end
      else if (LLow > 0) and ((LBar.High - LLow) / LLow >= LTurn) then
      begin
        Result := Result + [Pivot(LLowAt, LLow, False)];
        LWay := 1;
        LHigh := LBar.High;
        LHighAt := I;
      end;
    end;
  end;

  if LWay > 0 then
  begin
    Result := Result + [Pivot(LHighAt, LHigh, True)];
  end
  else if LWay < 0 then
  begin
    Result := Result + [Pivot(LLowAt, LLow, False)];
  end;
end;

class function TStockLevels.Find(ABars: TStockBars; const AParams: TStockLevelParams): TArray<TStockLevel>;
begin
  Result := nil;
  var LCount := ABars.Count;
  var LFrom := if AParams.Lookback > 0 then Max(0, LCount - AParams.Lookback) else 0;
  if LCount - LFrom < 3 then
  begin
    Exit;
  end;

  // 굳은 자리만: 마지막 것은 뺀다
  var LPivots := Pivots(ABars, LFrom, AParams.SwingPercent);
  var LPoints := TList<TStockPivot>.Create;
  try
    for var I := 0 to High(LPivots) - 1 do
    begin
      if not IsNan(LPivots[I].Price) and (LPivots[I].Price > 0) then
      begin
        LPoints.Add(LPivots[I]);
      end;
    end;

    LPoints.Sort(TComparer<TStockPivot>.Construct(
      function(const ALeft, ARight: TStockPivot): Integer
      begin
        Result := CompareValue(ALeft.Price, ARight.Price);
        if Result = 0 then
        begin
          Result := ALeft.Bar - ARight.Bar;
        end;
      end));

    // 값이 가까운 것끼리 묶는다
    var LClose := ABars[LCount - 1].Close;
    var LNeeded := Max(2, AParams.MinTouches);
    var LFound := TList<TStockLevel>.Create;
    try
      var LStart := 0;
      for var I := 1 to LPoints.Count do
      begin
        if (I < LPoints.Count) and
          (LPoints[I].Price - LPoints[I - 1].Price <= LPoints[I - 1].Price * AParams.TolerancePercent / 100) then
        begin
          Continue;
        end;

        if I - LStart >= LNeeded then
        begin
          var LLevel: TStockLevel;
          var LSum := 0.0;
          LLevel.First := LPoints[LStart].Bar;
          LLevel.Last := LPoints[LStart].Bar;
          for var K := LStart to I - 1 do
          begin
            LSum := LSum + LPoints[K].Price;
            LLevel.First := Min(LLevel.First, LPoints[K].Bar);
            LLevel.Last := Max(LLevel.Last, LPoints[K].Bar);
          end;

          LLevel.Touches := I - LStart;
          LLevel.Price := LSum / LLevel.Touches;
          LLevel.IsResistance := LLevel.Price > LClose;
          if (AParams.RangePercent <= 0) or not (LClose > 0) or
            (Abs(LLevel.Price - LClose) <= LClose * AParams.RangePercent / 100) then
          begin
            LFound.Add(LLevel);
          end;
        end;

        LStart := I;
      end;

      // 강한 것부터(많이 닿은 것, 같으면 늦게까지 닿은 것) 고르고, 값의 순서로 낸다
      LFound.Sort(TComparer<TStockLevel>.Construct(
        function(const ALeft, ARight: TStockLevel): Integer
        begin
          Result := ARight.Touches - ALeft.Touches;
          if Result = 0 then
          begin
            Result := ARight.Last - ALeft.Last;
          end;

          if Result = 0 then
          begin
            Result := CompareValue(ALeft.Price, ARight.Price);
          end;
        end));
      while LFound.Count > Max(0, AParams.MaxCount) do
      begin
        LFound.Delete(LFound.Count - 1);
      end;

      LFound.Sort(TComparer<TStockLevel>.Construct(
        function(const ALeft, ARight: TStockLevel): Integer
        begin
          Result := CompareValue(ALeft.Price, ARight.Price);
        end));
      Result := LFound.ToArray;
    finally
      LFound.Free;
    end;
  finally
    LPoints.Free;
  end;
end;

end.
