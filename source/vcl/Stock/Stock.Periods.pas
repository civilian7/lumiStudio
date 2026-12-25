/// <summary>봉을 더 긴 기간의 봉으로 — 분·일·주·월·년, 틱 수, 거래량. 렌코와 삼선전환처럼 시간을 버리는 봉도 여기서 만든다.</summary>
unit Stock.Periods;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.DateUtils,
  System.Math,
  System.Generics.Collections,
  Charting.Finance,
  Stock.Types;
{$ENDREGION}

type
  /// <summary>봉 변환 — 상태 없음, 클래스 메서드. 들어오는 봉은 시간순이다.</summary>
  TStockPeriods = class
  public
    /// <summary>시각이 든 기간의 시작. 주는 월요일부터이고, 틱은 시각 그대로다.</summary>
    /// <param name="ACount">초·분·일에서 묶을 수(5분 등). 날은 그대로 하루다.</param>
    class function StartOf(ATime: Int64; AFrame: TStockTimeFrame; ACount: Integer = 1): Int64; static;
    /// <summary>같은 기간의 봉을 하나로 묶는다. 봉의 시각은 기간의 시작이다.</summary>
    class function Aggregate(const ABars: TStockBarArray; AFrame: TStockTimeFrame;
      ACount: Integer = 1): TStockBarArray; static;
    /// <summary>틱 ACount 개를 봉 하나로. 마지막 봉은 모자란 채로 남는다.</summary>
    class function ByTicks(const ATicks: TStockTickArray; ACount: Integer): TStockBarArray; static;
    /// <summary>거래량이 AVolume 에 이를 때마다 봉 하나로. 마지막 봉은 모자란 채로 남는다.</summary>
    class function ByVolume(const ABars: TStockBarArray; AVolume: Double): TStockBarArray; static;
    /// <summary>봉들의 간격에서 읽은 기간. 봉이 둘보다 적으면 하루.</summary>
    class procedure Guess(const ABars: TStockBarArray; out AFrame: TStockTimeFrame; out ACount: Integer); static;
    /// <summary>하이킨아시. 봉의 수와 시각은 그대로다.</summary>
    class function HeikinAshi(const ABars: TStockBarArray): TStockBarArray; static;
    /// <summary>렌코 — 종가가 ABox 만큼 갈 때마다 벽돌 하나. 되돌 때는 벽돌 하나를 건너뛴다.</summary>
    /// <remarks>한 봉에서 벽돌이 여럿 나오면 시각이 같다. 거래량은 첫 벽돌이 가진다.</remarks>
    class function Renko(const ABars: TStockBarArray; ABox: Double): TStockBarArray; static;
    /// <summary>삼선전환도 — 종가가 새 고가나 저가를 만들 때마다 선 하나. 되돌 때는 앞의 ALines 개를 넘어야 한다.</summary>
    class function LineBreak(const ABars: TStockBarArray; ALines: Integer = 3): TStockBarArray; static;
    /// <summary>렌코 벽돌의 알맞은 크기 — 봉의 평균 폭을 1·2·5 로 맞춘 값.</summary>
    class function BoxOf(const ABars: TStockBarArray): Double; static;
    /// <summary>장중의 봉만 남긴다. 종가 단일가 구간의 봉은 버리지 않고 같은 날 마지막으로 남은 봉에 합친다.</summary>
    /// <remarks>하루 안의 봉에만 쓴다 — 일봉 이상은 시각이 없어 모두 걸러지거나 모두 남는다.</remarks>
    class function InSession(const ABars: TStockBarArray; const ASession: TStockSession): TStockBarArray; static;
  end;

implementation

function PackDate(ADate: TDateTime): Int64;
begin
  Result := StockTime(Trunc(ADate));
end;

procedure Join(var ABar: TStockBar; const ANext: TStockBar);
begin
  ABar.High := Max(ABar.High, ANext.High);
  ABar.Low := Min(ABar.Low, ANext.Low);
  ABar.Close := ANext.Close;
  ABar.Volume := ABar.Volume + ANext.Volume;
end;

class function TStockPeriods.StartOf(ATime: Int64; AFrame: TStockTimeFrame; ACount: Integer): Int64;
begin
  var LCount := Max(1, ACount);
  var LDay := ATime div 1000000 * 1000000;
  var LClock := ATime mod 1000000;
  case AFrame of
    stfSecond, stfMinute:
      begin
        var LStep := if AFrame = stfSecond then LCount else LCount * 60;
        var LSeconds := (LClock div 10000) * 3600 + (LClock div 100 mod 100) * 60 + LClock mod 100;
        LSeconds := LSeconds div LStep * LStep;
        Result := LDay + (LSeconds div 3600) * 10000 + (LSeconds div 60 mod 60) * 100 + LSeconds mod 60;
      end;
    stfDay:
      Result := LDay;
    stfWeek:
      begin
        var LDate := StockDate(LDay);
        Result := if LDate = 0 then LDay else PackDate(LDate - (DayOfTheWeek(LDate) - 1));
      end;
    stfMonth:
      Result := ATime div 100000000 * 100000000 + 1000000;
    stfYear:
      Result := ATime div 10000000000 * 10000000000 + 101000000;
  else
    Result := ATime;
  end;
end;

class function TStockPeriods.Aggregate(const ABars: TStockBarArray; AFrame: TStockTimeFrame;
  ACount: Integer): TStockBarArray;
begin
  if AFrame = stfTick then
  begin
    Exit(Copy(ABars));
  end;

  SetLength(Result, Length(ABars));
  var LMade := 0;
  for var LBar in ABars do
  begin
    var LStart := StartOf(LBar.Time, AFrame, ACount);
    if (LMade > 0) and (Result[LMade - 1].Time = LStart) then
    begin
      Join(Result[LMade - 1], LBar);
    end
    else
    begin
      Result[LMade] := LBar;
      Result[LMade].Time := LStart;
      Inc(LMade);
    end;
  end;

  SetLength(Result, LMade);
end;

class function TStockPeriods.ByTicks(const ATicks: TStockTickArray; ACount: Integer): TStockBarArray;
begin
  var LCount := Max(1, ACount);
  SetLength(Result, (Length(ATicks) + LCount - 1) div LCount);
  for var I := 0 to High(ATicks) do
  begin
    var LTick := ATicks[I];
    var LBar := TStockBar.Make(LTick.Time, LTick.Price, LTick.Price, LTick.Price, LTick.Price, LTick.Volume);
    if I mod LCount = 0 then
    begin
      Result[I div LCount] := LBar;
    end
    else
    begin
      Join(Result[I div LCount], LBar);
    end;
  end;
end;

class function TStockPeriods.ByVolume(const ABars: TStockBarArray; AVolume: Double): TStockBarArray;
begin
  SetLength(Result, Length(ABars));
  var LMade := 0;
  var LIsOpen := False;
  for var LBar in ABars do
  begin
    if LIsOpen then
    begin
      Join(Result[LMade - 1], LBar);
    end
    else
    begin
      Result[LMade] := LBar;
      Inc(LMade);
    end;

    LIsOpen := Result[LMade - 1].Volume < AVolume;
  end;

  SetLength(Result, LMade);
end;

class procedure TStockPeriods.Guess(const ABars: TStockBarArray; out AFrame: TStockTimeFrame; out ACount: Integer);
begin
  AFrame := stfDay;
  ACount := 1;
  // 쉬는 날과 장 마감이 끼므로 가장 짧은 간격이 기간이다
  var LShortest := Infinity;
  for var I := Max(1, Length(ABars) - 200) to High(ABars) do
  begin
    var LGap := StockDate(ABars[I].Time) - StockDate(ABars[I - 1].Time);
    if LGap > 0 then
    begin
      LShortest := Min(LShortest, LGap);
    end;
  end;

  if IsInfinite(LShortest) then
  begin
    Exit;
  end;

  if LShortest >= 360 then
  begin
    AFrame := stfYear;
  end
  else if LShortest >= 27 then
  begin
    AFrame := stfMonth;
  end
  else if LShortest >= 6 then
  begin
    AFrame := stfWeek;
  end
  else if LShortest < 0.99 then
  begin
    var LSeconds := Max(1, Round(LShortest * SecsPerDay));
    AFrame := if LSeconds mod 60 = 0 then stfMinute else stfSecond;
    ACount := if AFrame = stfMinute then LSeconds div 60 else LSeconds;
  end;
end;

class function TStockPeriods.HeikinAshi(const ABars: TStockBarArray): TStockBarArray;
begin
  SetLength(Result, Length(ABars));
  for var I := 0 to High(ABars) do
  begin
    var LBar := ABars[I];
    var LClose := (LBar.Open + LBar.High + LBar.Low + LBar.Close) / 4;
    var LOpen := if I = 0 then (LBar.Open + LBar.Close) / 2 else (Result[I - 1].Open + Result[I - 1].Close) / 2;
    Result[I] := TStockBar.Make(LBar.Time, LOpen, Max(LBar.High, Max(LOpen, LClose)),
      Min(LBar.Low, Min(LOpen, LClose)), LClose, LBar.Volume);
  end;
end;

class function TStockPeriods.Renko(const ABars: TStockBarArray; ABox: Double): TStockBarArray;
const
  // 크기가 가격에 견주어 터무니없이 작으면 벽돌이 끝없이 나온다
  MOST = 200000;
  // 가격이 크기의 이 배수를 넘으면 벽돌의 자리를 셀 수 없다
  FARTHEST = 1e15;
begin
  Result := nil;
  if (Length(ABars) = 0) or not (ABox > 0) then
  begin
    Exit;
  end;

  var LCloses: TArray<Double>;
  SetLength(LCloses, Length(ABars));
  var LStart := NaN;
  for var I := 0 to High(ABars) do
  begin
    LCloses[I] := ABars[I].Close;
    if IsNan(LStart) and not IsNan(LCloses[I]) and (Abs(LCloses[I]) < ABox * FARTHEST) then
    begin
      // 벽돌은 크기의 배수에 선다
      LStart := Floor64(LCloses[I] / ABox) * ABox;
    end;
  end;

  if IsNan(LStart) then
  begin
    Exit;
  end;

  // 세는 것은 차트의 렌코와 같은 곳에서 한다. 여기서는 벽돌에 시각과 거래량을 준다.
  var LBricks := RenkoBricks(LCloses, ABox, LStart, True, MOST);
  SetLength(Result, Length(LBricks));
  var LNext := 0;
  for var I := 0 to High(LBricks) do
  begin
    var LBrick := LBricks[I];
    // 앞 벽돌 뒤로 지나온 봉들의 거래량은 그 봉에서 나온 첫 벽돌이 가진다
    var LVolume: Double := 0;
    while LNext <= LBrick.Source do
    begin
      LVolume := LVolume + ABars[LNext].Volume;
      Inc(LNext);
    end;

    Result[I] := if LBrick.Up
      then TStockBar.Make(ABars[LBrick.Source].Time, LBrick.Bottom, LBrick.Top, LBrick.Bottom, LBrick.Top, LVolume)
      else TStockBar.Make(ABars[LBrick.Source].Time, LBrick.Top, LBrick.Top, LBrick.Bottom, LBrick.Bottom, LVolume);
  end;
end;

class function TStockPeriods.LineBreak(const ABars: TStockBarArray; ALines: Integer): TStockBarArray;
begin
  Result := nil;
  var LMade := TList<TStockBar>.Create;
  try
    var LVolume: Double := 0;
    for var LBar in ABars do
    begin
      LVolume := LVolume + LBar.Volume;
      // 앞의 선들이 이룬 꼭대기와 바닥: 가던 쪽은 마지막 선만, 반대쪽은 ALines 개
      var LHigh, LLow: Double;
      if LMade.Count = 0 then
      begin
        LHigh := ABars[0].Open;
        LLow := LHigh;
      end
      else
      begin
        var LLast := LMade.Last;
        LHigh := LLast.High;
        LLow := LLast.Low;
        for var I := Max(0, LMade.Count - Max(1, ALines)) to LMade.Count - 2 do
        begin
          if LLast.Close > LLast.Open then
          begin
            LLow := Min(LLow, LMade[I].Low);
          end
          else
          begin
            LHigh := Max(LHigh, LMade[I].High);
          end;
        end;
      end;

      if (LBar.Close <= LHigh) and (LBar.Close >= LLow) then
      begin
        Continue;
      end;

      // 되도는 선은 마지막 선의 시작에서 나선다
      var LFrom := LHigh;
      if LMade.Count > 0 then
      begin
        var LLast := LMade.Last;
        LFrom := if (LBar.Close > LHigh) = (LLast.Close > LLast.Open) then LLast.Close else LLast.Open;
      end;

      LMade.Add(TStockBar.Make(LBar.Time, LFrom, Max(LFrom, LBar.Close), Min(LFrom, LBar.Close), LBar.Close, LVolume));
      LVolume := 0;
    end;

    Result := LMade.ToArray;
  finally
    LMade.Free;
  end;
end;

class function TStockPeriods.InSession(const ABars: TStockBarArray; const ASession: TStockSession): TStockBarArray;
begin
  if not ASession.IsOn then
  begin
    Exit(Copy(ABars));
  end;

  SetLength(Result, Length(ABars));
  var LCount := 0;
  for var LBar in ABars do
  begin
    if ASession.Folds(LBar.Time) then
    begin
      if (LCount > 0) and (Result[LCount - 1].Time div 1000000 = LBar.Time div 1000000) then
      begin
        Result[LCount - 1].High := Max(Result[LCount - 1].High, LBar.High);
        Result[LCount - 1].Low := Min(Result[LCount - 1].Low, LBar.Low);
        Result[LCount - 1].Close := LBar.Close;
        Result[LCount - 1].Volume := Result[LCount - 1].Volume + LBar.Volume;
      end;
    end
    else if ASession.Holds(LBar.Time) then
    begin
      Result[LCount] := LBar;
      Inc(LCount);
    end;
  end;

  SetLength(Result, LCount);
end;

class function TStockPeriods.BoxOf(const ABars: TStockBarArray): Double;
begin
  var LSum: Double := 0;
  for var LBar in ABars do
  begin
    LSum := LSum + LBar.High - LBar.Low;
  end;

  if not (LSum > 0) then
  begin
    Exit(1);
  end;

  var LMean := LSum / Length(ABars);
  var LTen := Power(10, Floor(Log10(LMean)));
  var LPart := LMean / LTen;
  Result := LTen * (if LPart < 1.5 then 1 else if LPart < 3.5 then 2 else if LPart < 7.5 then 5 else 10);
end;

end.
