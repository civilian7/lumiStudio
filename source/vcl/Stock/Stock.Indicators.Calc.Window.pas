/// <summary>
///   슬라이딩 윈도우 최대/최소 공용 헬퍼 — monotonic deque 로 amortized O(N).
///   지표 계산기들이 매 봉마다 윈도우 전체를 재스캔(O(N*period))하던 것을 대체한다.
///   입력은 유한값(원본 OHLC) 가정 — NaN 윈도우는 지원하지 않는다(deque 비교가 NaN 에 부정확).
/// </summary>
unit Stock.Indicators.Calc.Window;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math;
{$ENDREGION}

type
  TStockWindowDoubleArray = TArray<Double>;

  /// <summary>
  ///   슬라이딩 윈도우 극값 계산기.
  /// </summary>
  TStockIndWindow = class
  public
    /// <summary>
    ///   각 인덱스 I 에 대해 A[I-APeriod+1 .. I] 의 최댓값을 반환합니다.
    ///   I &lt; APeriod-1 또는 APeriod&lt;=0 인 구간은 NaN. monotonic deque 로 amortized O(N).
    /// </summary>
    class function RollingMax(const A: TStockWindowDoubleArray; APeriod: Integer): TStockWindowDoubleArray; static;
    /// <summary>
    ///   각 인덱스 I 에 대해 A[I-APeriod+1 .. I] 의 최솟값을 반환합니다.
    ///   I &lt; APeriod-1 또는 APeriod&lt;=0 인 구간은 NaN. monotonic deque 로 amortized O(N).
    /// </summary>
    class function RollingMin(const A: TStockWindowDoubleArray; APeriod: Integer): TStockWindowDoubleArray; static;
  end;

implementation

{$REGION 'TStockIndWindow'}
class function TStockIndWindow.RollingMax(const A: TStockWindowDoubleArray; APeriod: Integer): TStockWindowDoubleArray;
var
  LN: Integer;
  LDeque: TArray<Integer>;   // 인덱스 보관, A 값 내림차순 — front(=LDeque[LHead]) 가 윈도우 최댓값
  LHead, LTail: Integer;
begin
  LN := Length(A);
  SetLength(Result, LN);
  if (APeriod <= 0) or (LN = 0) then
  begin
    for var I := 0 to LN - 1 do
      Result[I] := NaN;

    Exit;
  end;

  SetLength(LDeque, LN);
  LHead := 0;
  LTail := -1;   // 비어있음
  for var I := 0 to LN - 1 do
  begin
    // 뒤에서 현재값 이하인 인덱스 제거 — 내림차순 유지
    while (LTail >= LHead) and (A[LDeque[LTail]] <= A[I]) do
      Dec(LTail);

    Inc(LTail);
    LDeque[LTail] := I;

    // 윈도우(왼쪽 경계 I-APeriod+1)를 벗어난 front 제거
    while (LHead <= LTail) and (LDeque[LHead] <= I - APeriod) do
      Inc(LHead);

    if I < APeriod - 1 then
      Result[I] := NaN
    else
      Result[I] := A[LDeque[LHead]];
  end;
end;

class function TStockIndWindow.RollingMin(const A: TStockWindowDoubleArray; APeriod: Integer): TStockWindowDoubleArray;
var
  LN: Integer;
  LDeque: TArray<Integer>;   // 인덱스 보관, A 값 오름차순 — front 가 윈도우 최솟값
  LHead, LTail: Integer;
begin
  LN := Length(A);
  SetLength(Result, LN);
  if (APeriod <= 0) or (LN = 0) then
  begin
    for var I := 0 to LN - 1 do
      Result[I] := NaN;

    Exit;
  end;

  SetLength(LDeque, LN);
  LHead := 0;
  LTail := -1;
  for var I := 0 to LN - 1 do
  begin
    while (LTail >= LHead) and (A[LDeque[LTail]] >= A[I]) do
      Dec(LTail);

    Inc(LTail);
    LDeque[LTail] := I;

    while (LHead <= LTail) and (LDeque[LHead] <= I - APeriod) do
      Inc(LHead);

    if I < APeriod - 1 then
      Result[I] := NaN
    else
      Result[I] := A[LDeque[LHead]];
  end;
end;
{$ENDREGION}

end.
