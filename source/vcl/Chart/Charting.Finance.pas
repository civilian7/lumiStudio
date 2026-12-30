/// <summary>Financial chart transforms: pure functions that convert a price series into Renko/Kagi/Point&amp;Figure
/// geometry. Independent of UI and rendering (unit testable). The renderer draws the result.</summary>
unit Charting.Finance;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>One Renko brick: price interval [Bottom, Top] and direction.</summary>
  TChartRenkoBrick = record
    /// <summary>Brick bottom price.</summary>
    Bottom: Double;
    /// <summary>Brick top price.</summary>
    Top: Double;
    /// <summary>True for a rising brick.</summary>
    Up: Boolean;
    /// <summary>Number of the price that made this brick.</summary>
    Source: Integer;
  end;

  /// <summary>One vertex of a Kagi line: price and thickness (yang/yin line).</summary>
  TChartKagiPoint = record
    /// <summary>Price of this vertex.</summary>
    Price: Double;
    /// <summary>True for a yang (thick) segment: after breaking the previous high.</summary>
    Thick: Boolean;
  end;

  /// <summary>One Darvas box: index interval [StartIdx, EndIdx] and price interval [Bottom, Top].</summary>
  TChartDarvasBox = record
    /// <summary>Box start index.</summary>
    StartIdx: Integer;
    /// <summary>Box end index.</summary>
    EndIdx: Integer;
    /// <summary>Box bottom price.</summary>
    Bottom: Double;
    /// <summary>Box top price.</summary>
    Top: Double;
  end;

  /// <summary>One Point&amp;Figure column: box interval and X (rising)/O (falling) kind.</summary>
  TChartPnFColumn = record
    /// <summary>Price of the lowest box of the column.</summary>
    Low: Double;
    /// <summary>Price of the highest box of the column.</summary>
    High: Double;
    /// <summary>True for an X column (rising), False for an O column (falling).</summary>
    IsX: Boolean;
  end;

/// <summary>
///   Converts a price series into Renko bricks. Stacks one brick each time the price moves ABoxSize or more from the
///   previous brick boundary.
/// </summary>
/// <param name="APrices">Closing price series.</param>
/// <param name="ABoxSize">Price width of one brick. Empty result if 0 or less.</param>
/// <returns>Array of bricks in time order.</returns>
/// <remarks>Basic Renko that requires no extra width on reversal (1 box from the brick boundary).</remarks>
function RenkoBricks(const APrices: TArray<Double>; ABoxSize: Double): TArray<TChartRenkoBrick>; overload;

/// <summary>Counts bricks with the counting method specified. The one above and the stock chart's renko both count
/// with this.</summary>
/// <param name="AStart">Where the first brick stands. The first price if NaN.</param>
/// <param name="AIsSkipping">Skip one brick when turning back: it has to go ABoxSize more from the opposite end of
/// the previous brick.</param>
/// <param name="AMost">Upper limit of bricks. If the size is absurdly small compared with the prices, bricks come out
/// endlessly.</param>
function RenkoBricks(const APrices: TArray<Double>; ABoxSize, AStart: Double; AIsSkipping: Boolean;
  AMost: Integer): TArray<TChartRenkoBrick>; overload;

/// <summary>
///   Converts a price series into Kagi line vertices. The line turns when the price moves AReversal or more against
///   the direction, and the thickness (yang/yin) changes when the previous high or low is broken.
/// </summary>
/// <param name="APrices">Closing price series.</param>
/// <param name="AReversal">Minimum reversal width needed to change direction. Empty result if 0 or less or not
/// finite.</param>
/// <remarks>NaN and ±Inf prices are skipped.</remarks>
/// <returns>Array of turning vertices (drawn connected by lines).</returns>
function KagiLines(const APrices: TArray<Double>; AReversal: Double): TArray<TChartKagiPoint>;

/// <summary>
///   Converts a price series into Point&amp;Figure columns. A column is extended while the direction is the same, and a
///   new column starts when the price moves AReversal×ABoxSize or more the other way.
/// </summary>
/// <param name="APrices">Closing price series.</param>
/// <param name="ABoxSize">Price width of one box. Empty result if 0 or less.</param>
/// <param name="AReversal">Number of boxes needed to switch (usually 3).</param>
/// <remarks>NaN and ±Inf prices and values where price/box width exceeds 1e15 are skipped. If the price range exceeds
/// 100000 boxes (box width too small), the amount cannot be drawn, so the result is empty.</remarks>
/// <returns>Array of columns (left to right order).</returns>
function PointFigureColumns(const APrices: TArray<Double>; ABoxSize: Double;
  AReversal: Integer = 3): TArray<TChartPnFColumn>;

/// <summary>
///   Converts a price series into Darvas boxes (consecutive sideways intervals). Each box defines one rising peak and
///   the following low interval, up to just before the next peak breakout.
/// </summary>
/// <param name="APrices">Closing price series.</param>
/// <returns>Array of non-overlapping boxes (left to right).</returns>
function DarvasBoxes(const APrices: TArray<Double>): TArray<TChartDarvasBox>;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

function RenkoBricks(const APrices: TArray<Double>; ABoxSize: Double): TArray<TChartRenkoBrick>;
const
  // 브릭 수 안전 상한 — 오염 데이터(Inf/1e300)나 극소 boxSize 로 인한 무한루프/OOM 차단.
  MAX_BRICKS = 1000000;
begin
  Result := RenkoBricks(APrices, ABoxSize, NaN, False, MAX_BRICKS);
end;

function RenkoBricks(const APrices: TArray<Double>; ABoxSize, AStart: Double; AIsSkipping: Boolean;
  AMost: Integer): TArray<TChartRenkoBrick>;
begin
  Result := nil;
  if (Length(APrices) = 0) or (ABoxSize <= 0) or IsNan(ABoxSize) or IsInfinite(ABoxSize) or IsInfinite(AStart) then
  begin
    Exit;
  end;

  // 첫 유한값부터 — 선두가 NaN/Inf 면 이후 비교가 전부 오염된다.
  var LStart := 0;
  while (LStart <= High(APrices)) and (IsNan(APrices[LStart]) or IsInfinite(APrices[LStart])) do
  begin
    Inc(LStart);
  end;

  if LStart > High(APrices) then
  begin
    Exit;
  end;

  // 미리 넉넉히 잡고 인덱스 기록(루프 내 배열 연결 O(n²) 회피), 마지막에 실크기로 절단.
  var LCount := 0;
  var LCap := 256;
  SetLength(Result, LCap);

  // 오르는 벽돌이 올라설 경계와 내리는 벽돌이 내려설 경계. 건너뛰지 않으면 둘은 같은 자리다.
  var LUpEdge := if IsNan(AStart) then APrices[LStart] else AStart;
  var LDownEdge := LUpEdge;
  for var I := LStart to High(APrices) do
  begin
    var LP := APrices[I];
    // NaN/Inf 표본은 스킵 — while 조건이 영원히 True 가 되는 것을 차단.
    if IsNan(LP) or IsInfinite(LP) then
    begin
      Continue;
    end;

    while (LP - LUpEdge >= ABoxSize) and (LCount < AMost) do
    begin
      if LCount = LCap then
      begin
        LCap := LCap * 2;
        SetLength(Result, LCap);
      end;

      Result[LCount].Bottom := LUpEdge;
      Result[LCount].Top := LUpEdge + ABoxSize;
      Result[LCount].Up := True;
      Result[LCount].Source := I;
      Inc(LCount);
      LUpEdge := LUpEdge + ABoxSize;
      LDownEdge := if AIsSkipping then LUpEdge - ABoxSize else LUpEdge;
    end;

    while (LDownEdge - LP >= ABoxSize) and (LCount < AMost) do
    begin
      if LCount = LCap then
      begin
        LCap := LCap * 2;
        SetLength(Result, LCap);
      end;

      Result[LCount].Top := LDownEdge;
      Result[LCount].Bottom := LDownEdge - ABoxSize;
      Result[LCount].Up := False;
      Result[LCount].Source := I;
      Inc(LCount);
      LDownEdge := LDownEdge - ABoxSize;
      LUpEdge := if AIsSkipping then LDownEdge + ABoxSize else LDownEdge;
    end;

    if LCount >= AMost then
    begin
      Break;
    end;
  end;

  SetLength(Result, LCount);
end;

// NaN·±Inf 가 아니면 True
function IsFiniteValue(AValue: Double): Boolean; inline;
begin
  Result := not (IsNan(AValue) or IsInfinite(AValue));
end;

// 결과 배열 용량 확보 — 꽉 차면 두 배로 늘린다(루프 안의 배열 연결은 O(n²) 복사).
procedure GrowKagi(var AArr: TArray<TChartKagiPoint>; ACount: Integer);
begin
  if ACount >= Length(AArr) then
  begin
    SetLength(AArr, Max(16, Length(AArr) * 2));
  end;
end;

function KagiLines(const APrices: TArray<Double>; AReversal: Double): TArray<TChartKagiPoint>;
begin
  Result := nil;
  if (Length(APrices) < 2) or not (AReversal > 0) or IsInfinite(AReversal) then
  begin
    Exit;
  end;

  // 첫 유한값이 기준 — 선두가 NaN 이면 이후 비교가 전부 거짓이 되어 선이 꺾이지 않는다.
  var LStart := 0;
  while (LStart <= High(APrices)) and not IsFiniteValue(APrices[LStart]) do
  begin
    Inc(LStart);
  end;

  if LStart > High(APrices) then
  begin
    Exit;
  end;

  var LCount := 0;
  var LDir := 0;        // 1 상승, -1 하락
  var LExtreme := APrices[LStart];
  var LPrevHigh := APrices[LStart];
  var LPrevLow := APrices[LStart];
  var LThick := False;

  GrowKagi(Result, LCount);
  Result[LCount].Price := APrices[LStart];
  Result[LCount].Thick := False;
  Inc(LCount);

  for var I := LStart + 1 to High(APrices) do
  begin
    var LP := APrices[I];
    if not IsFiniteValue(LP) then
    begin
      Continue;
    end;

    if LDir = 0 then
    begin
      if LP - LExtreme >= AReversal then
      begin
        LDir := 1;
        LExtreme := LP;
      end
      else
      if LExtreme - LP >= AReversal then
      begin
        LDir := -1;
        LExtreme := LP;
      end;

      Continue;
    end;

    if LDir = 1 then
    begin
      if LP > LExtreme then
      begin
        LExtreme := LP;
      end
      else
      if LExtreme - LP >= AReversal then
      begin
        // 상승 → 하락 전환: 고점 정점 기록. 직전 고점 돌파 시 양선(굵게)
        GrowKagi(Result, LCount);
        Result[LCount].Price := LExtreme;
        Result[LCount].Thick := LExtreme > LPrevHigh;
        Inc(LCount);
        LPrevHigh := LExtreme;
        LDir := -1;
        LExtreme := LP;
      end;
    end
    else
    begin
      if LP < LExtreme then
      begin
        LExtreme := LP;
      end
      else
      if LP - LExtreme >= AReversal then
      begin
        // 하락 → 상승 전환: 저점 정점 기록. 직전 저점 하향 돌파 시 음선(굵게)
        GrowKagi(Result, LCount);
        Result[LCount].Price := LExtreme;
        Result[LCount].Thick := LExtreme < LPrevLow;
        Inc(LCount);
        LPrevLow := LExtreme;
        LDir := 1;
        LExtreme := LP;
      end;
    end;
  end;

  // 마지막 극값 정점 — 진행 중인 방향에 전환 시점과 동일한 규칙 적용
  // (상승 중이면 직전 고점 돌파 = 양선, 하락 중이면 직전 저점 하향 돌파 = 음선).
  if LDir = 1 then
  begin
    LThick := LExtreme > LPrevHigh;
  end
  else
  if LDir = -1 then
  begin
    LThick := LExtreme < LPrevLow;
  end;

  GrowKagi(Result, LCount);
  Result[LCount].Price := LExtreme;
  Result[LCount].Thick := LThick;
  Inc(LCount);
  SetLength(Result, LCount);
end;

function PointFigureColumns(const APrices: TArray<Double>; ABoxSize: Double;
  AReversal: Integer): TArray<TChartPnFColumn>;
const
  // 박스 인덱스(가격/박스폭)의 안전 한계 — Int64·Double 정밀도 안에서만 센다.
  MAX_BOX_INDEX = 1e15;
  // 전체 가격 범위의 박스 칸 상한 — 렌더러가 칸마다 X/O 글리프를 그리므로 그 수를 묶는다.
  MAX_BOX_SPAN = 100000;
var
  LCount: Integer;
  LDir: Integer;
  LLowIdx: Int64;
  LHighIdx: Int64;
  LRev: Integer;

  // 현재 누적 컬럼을 결과에 확정 (가격 = 박스 인덱스 × 박스폭)
  procedure FlushColumn(AIsX: Boolean);
  begin
    if LCount >= Length(Result) then
    begin
      SetLength(Result, Max(16, Length(Result) * 2));
    end;

    Result[LCount].Low := LLowIdx * ABoxSize;
    Result[LCount].High := (LHighIdx + 1) * ABoxSize;
    Result[LCount].IsX := AIsX;
    Inc(LCount);
  end;

  { 주의: RTL Floor 는 Integer 를 돌려줘 가격/박스폭이 2^31 을 넘으면 엉뚱한 인덱스가 된다
    (부동소수 예외를 켠 호스트에서는 EInvalidOp).
    Trunc(Int64) 로 내림하고, 정밀도 밖이거나 비유한 값은 False 로 건너뛴다. }
  function TryBoxIndex(APrice: Double; out AIdx: Int64): Boolean;
  begin
    var LRatio := APrice / ABoxSize;
    Result := IsFiniteValue(LRatio) and (Abs(LRatio) <= MAX_BOX_INDEX);
    if Result then
    begin
      AIdx := Trunc(LRatio);
      if (LRatio < 0) and (AIdx <> LRatio) then
      begin
        Dec(AIdx);
      end;
    end;
  end;

begin
  Result := nil;
  if (Length(APrices) < 2) or not (ABoxSize > 0) or IsInfinite(ABoxSize) then
  begin
    Exit;
  end;

  LCount := 0;
  LRev := Max(1, AReversal);
  LDir := 0;

  // 첫 유효 가격이 기준
  var LStart := 0;
  while (LStart <= High(APrices)) and not TryBoxIndex(APrices[LStart], LLowIdx) do
  begin
    Inc(LStart);
  end;

  if LStart > High(APrices) then
  begin
    Exit;
  end;

  LHighIdx := LLowIdx;

  // 박스폭이 가격 범위에 비해 너무 작으면 컬럼마다 칸이 수백만 개가 된다 — 미리 잰다.
  var LMinIdx := LLowIdx;
  var LMaxIdx := LLowIdx;
  for var I := LStart + 1 to High(APrices) do
  begin
    var LIdx: Int64;
    if TryBoxIndex(APrices[I], LIdx) then
    begin
      LMinIdx := Min(LMinIdx, LIdx);
      LMaxIdx := Max(LMaxIdx, LIdx);
    end;
  end;

  if LMaxIdx - LMinIdx > MAX_BOX_SPAN then
  begin
    Exit;
  end;

  for var I := LStart + 1 to High(APrices) do
  begin
    var LIdx: Int64;
    if not TryBoxIndex(APrices[I], LIdx) then
    begin
      Continue;
    end;

    if LDir >= 0 then
    begin
      if LIdx > LHighIdx then
      begin
        LHighIdx := LIdx;
        LDir := 1;
      end
      else
      if (LHighIdx - LIdx) >= LRev then
      begin
        FlushColumn(True);
        // 새 O 줄은 앞 X 줄 꼭대기의 한 칸 아래에서 시작한다.
        LDir := -1;
        LLowIdx := LIdx;
        LHighIdx := LHighIdx - 1;
      end;
    end
    else
    begin
      if LIdx < LLowIdx then
      begin
        LLowIdx := LIdx;
      end
      else
      if (LIdx - LLowIdx) >= LRev then
      begin
        FlushColumn(False);
        // 새 X 줄은 앞 O 줄 바닥의 한 칸 위에서 시작한다.
        LDir := 1;
        LLowIdx := LLowIdx + 1;
        LHighIdx := LIdx;
      end;
    end;
  end;

  FlushColumn(LDir >= 0);
  SetLength(Result, LCount);
end;

function DarvasBoxes(const APrices: TArray<Double>): TArray<TChartDarvasBox>;
begin
  Result := nil;
  var LN := Length(APrices);
  if LN < 2 then
  begin
    Exit;
  end;

  var LCount := 0;
  var LStart := 0;
  while LStart < LN do
  begin
    // 1) 피크까지 상승 추적
    var LPeak := APrices[LStart];
    var LJ := LStart + 1;
    while (LJ < LN) and (APrices[LJ] >= LPeak) do
    begin
      LPeak := APrices[LJ];
      Inc(LJ);
    end;

    // 2) 피크 돌파 전까지 저점 추적
    var LTrough := LPeak;
    var LK := LJ;
    while LK < LN do
    begin
      if APrices[LK] > LPeak then
      begin
        Break;
      end;

      if APrices[LK] < LTrough then
      begin
        LTrough := APrices[LK];
      end;

      Inc(LK);
    end;

    if LCount >= Length(Result) then
    begin
      SetLength(Result, Max(16, Length(Result) * 2));
    end;

    Result[LCount].StartIdx := LStart;
    Result[LCount].EndIdx := LK - 1;
    Result[LCount].Top := LPeak;
    Result[LCount].Bottom := LTrough;
    Inc(LCount);

    if LK <= LStart then
    begin
      Inc(LStart);   // 진행 보장
    end
    else
    begin
      LStart := LK;
    end;
  end;

  SetLength(Result, LCount);
end;

end.
