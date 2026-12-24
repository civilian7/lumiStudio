/// <summary>봉 번호와 값을 그림의 자리로, 그 거꾸로도 — 그린 영역 하나의 좌표.</summary>
unit Stock.Map;

interface

{$REGION 'uses'}
uses
  System.Types,
  System.Math,
  Stock.Types,
  Stock.Bars;
{$ENDREGION}

type
  /// <summary>그리기 도구의 점 — 봉의 시각과 거기서 떨어진 봉의 수, 값.</summary>
  /// <remarks>번호가 아니라 시각이라서 봉이 앞에 더해지거나 기간을 바꾸어도 제자리에 있다.</remarks>
  TStockPoint = record
    Time: Int64;
    Offset: Double;
    Price: Double;
  end;
  TStockPoints = TArray<TStockPoint>;

  /// <summary>그린 영역 하나의 좌표.</summary>
  TStockMap = record
    Bars: TStockBars;
    Plot: TRectF;
    /// <summary>왼쪽 끝과 오른쪽 끝의 봉 번호. 봉 I 의 가운데가 I 다.</summary>
    First, Last: Double;
    Low, High: Double;
    IsLog: Boolean;
    /// <summary>봉 하나의 너비(px).</summary>
    function Pitch: Single;
    function X(ABar: Double): Single;
    function Y(AValue: Double): Single;
    function BarAt(AX: Single): Double;
    function ValueAt(AY: Single): Double;
    /// <summary>점이 가리키는 봉의 번호. 첫 봉보다 이르면 -1 쪽이다.</summary>
    function BarOf(const APoint: TStockPoint): Double;
    function PointOf(const APoint: TStockPoint): TPointF;
    /// <summary>자리에 놓을 점. 봉의 가운데에 붙는다.</summary>
    /// <param name="AIsFree">붙지 않게 — 손으로 긋는 선.</param>
    function PointAt(AX, AY: Single; AIsFree: Boolean = False): TStockPoint;
  end;

implementation

const
  // 자리가 이보다 멀면 그리는 쪽의 단정도 실수가 거칠어진다
  FAR_AWAY = 1000000;

function TStockMap.Pitch: Single;
begin
  Result := if Last > First then Plot.Width / (Last - First) else Plot.Width;
end;

function TStockMap.X(ABar: Double): Single;
begin
  Result := EnsureRange(Plot.Left + (ABar - First) * Pitch, -FAR_AWAY, FAR_AWAY);
end;

function TStockMap.Y(AValue: Double): Single;
begin
  var LPart: Double;
  if IsLog then
  begin
    // 로그 축에 0 이하는 없다: 바닥 아래로 보낸다
    LPart := if AValue > 0 then Ln(AValue / Low) / Ln(High / Low) else -1000;
  end
  else
  begin
    LPart := (AValue - Low) / (High - Low);
  end;

  Result := EnsureRange(Plot.Bottom - LPart * Plot.Height, -FAR_AWAY, FAR_AWAY);
end;

function TStockMap.BarAt(AX: Single): Double;
begin
  Result := First + (AX - Plot.Left) / Pitch;
end;

function TStockMap.ValueAt(AY: Single): Double;
begin
  var LPart: Double := if Plot.Height > 0 then (Plot.Bottom - AY) / Plot.Height else 0;
  Result := if IsLog then Low * Power(High / Low, LPart) else Low + (High - Low) * LPart;
end;

function TStockMap.BarOf(const APoint: TStockPoint): Double;
begin
  var LBar := Bars.IndexOfTimeGE(APoint.Time);
  if (LBar >= Bars.Count) or (Bars[LBar].Time <> APoint.Time) then
  begin
    // 그 시각이 든 봉: 더 긴 기간으로 묶은 것
    Dec(LBar);
  end;

  Result := LBar + APoint.Offset;
end;

function TStockMap.PointOf(const APoint: TStockPoint): TPointF;
begin
  Result := TPointF.Create(X(BarOf(APoint)), Y(APoint.Price));
end;

function TStockMap.PointAt(AX, AY: Single; AIsFree: Boolean): TStockPoint;
begin
  Result := Default(TStockPoint);
  Result.Price := ValueAt(AY);
  var LBar := BarAt(AX);
  if not AIsFree then
  begin
    LBar := Round(LBar);
  end;

  if Bars.Count > 0 then
  begin
    var LNear := EnsureRange(Round(LBar), 0, Bars.Count - 1);
    Result.Time := Bars[LNear].Time;
    LBar := LBar - LNear;
  end;

  Result.Offset := LBar;
end;

end.
