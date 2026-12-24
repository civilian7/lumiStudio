/// <summary>금융 차트 변환 — 가격 시계열을 Renko/Kagi/Point&amp;Figure 기하로 변환하는 순수 함수.
/// UI·렌더 비의존(단위 테스트 가능). 렌더러가 결과를 그린다.</summary>
unit Charting.Finance;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>Renko 벽돌 1개 — 가격 구간 [Bottom, Top] 과 방향.</summary>
  TChartRenkoBrick = record
    /// <summary>벽돌 하단 가격.</summary>
    Bottom: Double;
    /// <summary>벽돌 상단 가격.</summary>
    Top: Double;
    /// <summary>상승 벽돌이면 True.</summary>
    Up: Boolean;
    /// <summary>이 벽돌을 만든 가격의 번호.</summary>
    Source: Integer;
  end;

  /// <summary>Kagi 선의 한 정점 — 가격과 굵기(양선/음선) 구분.</summary>
  TChartKagiPoint = record
    /// <summary>이 정점의 가격.</summary>
    Price: Double;
    /// <summary>양선(굵게) 구간이면 True — 직전 고점 돌파 후.</summary>
    Thick: Boolean;
  end;

  /// <summary>Darvas 박스 1개 — 인덱스 구간 [StartIdx, EndIdx] 과 가격 구간 [Bottom, Top].</summary>
  TChartDarvasBox = record
    /// <summary>박스 시작 인덱스.</summary>
    StartIdx: Integer;
    /// <summary>박스 종료 인덱스.</summary>
    EndIdx: Integer;
    /// <summary>박스 하단 가격.</summary>
    Bottom: Double;
    /// <summary>박스 상단 가격.</summary>
    Top: Double;
  end;

  /// <summary>Point&amp;Figure 컬럼 1개 — 박스 구간과 X(상승)/O(하락) 종류.</summary>
  TChartPnFColumn = record
    /// <summary>컬럼 최저 박스 가격.</summary>
    Low: Double;
    /// <summary>컬럼 최고 박스 가격.</summary>
    High: Double;
    /// <summary>X 컬럼(상승)이면 True, O 컬럼(하락)이면 False.</summary>
    IsX: Boolean;
  end;

/// <summary>
///   가격 시계열을 Renko 벽돌로 변환한다. 가격이 직전 벽돌 경계에서 ABoxSize 이상
///   움직일 때마다 벽돌 1개를 쌓는다.
/// </summary>
/// <param name="APrices">종가 시계열.</param>
/// <param name="ABoxSize">벽돌 1개의 가격 폭. 0 이하면 빈 결과.</param>
/// <returns>시간 순서의 벽돌 배열.</returns>
/// <remarks>반전에 추가 폭을 요구하지 않는 기본 Renko(브릭 경계 기준 1박스).</remarks>
function RenkoBricks(const APrices: TArray<Double>; ABoxSize: Double): TArray<TChartRenkoBrick>; overload;

/// <summary>벽돌을 세는 방법을 정해서 센다. 위의 것과 주식 차트의 렌코가 모두 이것으로 센다.</summary>
/// <param name="AStart">첫 벽돌이 설 자리. NaN 이면 첫 가격.</param>
/// <param name="AIsSkipping">되돌 때 벽돌 하나를 건너뛴다 — 앞 벽돌의 반대쪽 끝에서 ABoxSize 를 더 가야 한다.</param>
/// <param name="AMost">벽돌의 상한. 크기가 가격에 견주어 터무니없이 작으면 벽돌이 끝없이 나온다.</param>
function RenkoBricks(const APrices: TArray<Double>; ABoxSize, AStart: Double; AIsSkipping: Boolean;
  AMost: Integer): TArray<TChartRenkoBrick>; overload;

/// <summary>
///   가격 시계열을 Kagi 선 정점들로 변환한다. 방향과 반대로 AReversal 이상 움직이면
///   선이 꺾이고, 직전 고점/저점을 돌파하면 굵기(양선/음선)가 바뀐다.
/// </summary>
/// <param name="APrices">종가 시계열.</param>
/// <param name="AReversal">방향 전환에 필요한 최소 반전 폭. 0 이하·비유한이면 빈 결과.</param>
/// <remarks>NaN·±Inf 가격은 건너뛴다.</remarks>
/// <returns>꺾임 정점 배열(선으로 연결해 그린다).</returns>
function KagiLines(const APrices: TArray<Double>; AReversal: Double): TArray<TChartKagiPoint>;

/// <summary>
///   가격 시계열을 Point&amp;Figure 컬럼들로 변환한다. 같은 방향이면 컬럼을 연장하고,
///   반대로 AReversal×ABoxSize 이상 움직이면 새 컬럼으로 전환한다.
/// </summary>
/// <param name="APrices">종가 시계열.</param>
/// <param name="ABoxSize">박스 1칸의 가격 폭. 0 이하면 빈 결과.</param>
/// <param name="AReversal">전환에 필요한 박스 수(보통 3).</param>
/// <remarks>NaN·±Inf 가격과 가격/박스폭이 1e15 를 넘는 값은 건너뛴다. 가격 범위가 박스
/// 100000 칸을 넘으면(박스폭이 너무 작으면) 그릴 수 없는 양이라 빈 결과.</remarks>
/// <returns>컬럼 배열(좌→우 순서).</returns>
function PointFigureColumns(const APrices: TArray<Double>; ABoxSize: Double;
  AReversal: Integer = 3): TArray<TChartPnFColumn>;

/// <summary>
///   가격 시계열을 Darvas 박스(연속 횡보 구간)로 변환한다. 각 박스는 한 번의
///   상승 피크와 그 이후의 저점 구간을, 다음 피크 돌파 직전까지로 정의한다.
/// </summary>
/// <param name="APrices">종가 시계열.</param>
/// <returns>겹치지 않는 박스 배열(좌→우).</returns>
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
