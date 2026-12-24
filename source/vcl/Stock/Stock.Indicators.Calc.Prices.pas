/// <summary>봉에서 지표가 셀 배열을 뽑는다 — 종가, 고가, 저가, 거래량, 평균 가격.</summary>
unit Stock.Indicators.Calc.Prices;

interface

{$REGION 'uses'}
uses
  Stock.Types,
  Stock.Bars;
{$ENDREGION}

type
  TStockDoubleArray = TArray<Double>;

  /// <summary>지표가 셀 배열 — 봉에서 값 하나씩을 뽑는다. 부를 때마다 새 배열이다.</summary>
  TStockIndCalcPrices = class
  public
    /// <summary>봉마다의 종가.</summary>
    class function Closes(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>봉마다의 고가.</summary>
    class function Highs(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>봉마다의 저가.</summary>
    class function Lows(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>봉마다의 거래량.</summary>
    class function Volumes(ABarStore: TStockBars): TStockDoubleArray; static;
    /// <summary>봉마다의 (고가 + 저가 + 종가) / 3.</summary>
    class function TypicalPrices(ABarStore: TStockBars): TStockDoubleArray; static;
  end;

implementation

{$REGION 'TStockIndCalcPrices'}
class function TStockIndCalcPrices.Closes(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := nil;
  SetLength(Result, ABarStore.Count);
  for var I := 0 to High(Result) do
  begin
    var LBar := ABarStore.BarPtr[I];
    Result[I] := LBar^.Close;
  end;
end;

class function TStockIndCalcPrices.Highs(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := nil;
  SetLength(Result, ABarStore.Count);
  for var I := 0 to High(Result) do
  begin
    var LBar := ABarStore.BarPtr[I];
    Result[I] := LBar^.High;
  end;
end;

class function TStockIndCalcPrices.Lows(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := nil;
  SetLength(Result, ABarStore.Count);
  for var I := 0 to High(Result) do
  begin
    var LBar := ABarStore.BarPtr[I];
    Result[I] := LBar^.Low;
  end;
end;

class function TStockIndCalcPrices.Volumes(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := nil;
  SetLength(Result, ABarStore.Count);
  for var I := 0 to High(Result) do
  begin
    var LBar := ABarStore.BarPtr[I];
    Result[I] := LBar^.Volume;
  end;
end;

class function TStockIndCalcPrices.TypicalPrices(ABarStore: TStockBars): TStockDoubleArray;
begin
  Result := nil;
  SetLength(Result, ABarStore.Count);
  for var I := 0 to High(Result) do
  begin
    var LBar := ABarStore.BarPtr[I];
    Result[I] := (LBar^.High + LBar^.Low + LBar^.Close) / 3;
  end;
end;
{$ENDREGION}

end.
