/// <summary>Line downsampling: min/max decimation by pixel column. When a large line (FastLine) has more points than
/// the screen width, keeps only the minimum and maximum Y points of each interval, reducing the vertex count while
/// preserving the visual outline.
/// Pure (unit testable). Keeps the input order (= drawing order).</summary>
unit Charting.Decimate;

interface

{$REGION 'uses'}
uses
  System.Types;
{$ENDREGION}

/// <summary>Min/max decimation of a screen point array by ATargetColumns (usually the plot width in px).
/// If there are few enough points (2×columns or less), returns a copy of the original. The first and last points are
/// always kept.</summary>
function DecimateMinMax(const APts: TArray<TPointF>; ATargetColumns: Integer): TArray<TPointF>;

/// <summary>Of the points in one horizontal px keeps only the first, the lowest, the highest and the last. The picture
/// is the same, with fewer points.</summary>
/// <returns>The reduced points. nil if the line turns back horizontally or there is a point whose position is unknown
/// (NaN): it must be drawn as it is.</returns>
function ThinByColumn(const APoints: TArray<TPointF>): TArray<TPointF>;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

const
  // 자리가 이보다 멀면 px 번호로 바꿀 수 없다(Floor 가 Integer 밖으로 나간다)
  FARTHEST = 1000000;

function ThinByColumn(const APoints: TArray<TPointF>): TArray<TPointF>;
begin
  Result := nil;
  var LCount := Length(APoints);
  if LCount = 0 then
  begin
    Exit;
  end;

  for var I := 0 to LCount - 1 do
  begin
    if IsNan(APoints[I].X) or IsNan(APoints[I].Y) then
    begin
      Exit;
    end;
  end;

  var LIsRising := APoints[LCount - 1].X >= APoints[0].X;
  var LThinned: TArray<TPointF>;
  SetLength(LThinned, LCount);
  var LUsed := 0;
  var LFrom := 0;
  while LFrom < LCount do
  begin
    var LColumn := Floor(EnsureRange(APoints[LFrom].X, -FARTHEST, FARTHEST));
    var LLowest := LFrom;
    var LHighest := LFrom;
    var LTo := LFrom;
    while (LTo + 1 < LCount) and (Floor(EnsureRange(APoints[LTo + 1].X, -FARTHEST, FARTHEST)) = LColumn) do
    begin
      Inc(LTo);
      if APoints[LTo].Y < APoints[LLowest].Y then
      begin
        LLowest := LTo;
      end;

      if APoints[LTo].Y > APoints[LHighest].Y then
      begin
        LHighest := LTo;
      end;
    end;

    // 다음 px 가 가던 쪽이 아니면 되돌아가는 선이다
    if (LTo + 1 < LCount) and ((APoints[LTo + 1].X > APoints[LTo].X) <> LIsRising) then
    begin
      Exit;
    end;

    var LFirstPeak := Min(LLowest, LHighest);
    var LSecondPeak := Max(LLowest, LHighest);
    LThinned[LUsed] := APoints[LFrom];
    Inc(LUsed);
    if LFirstPeak > LFrom then
    begin
      LThinned[LUsed] := APoints[LFirstPeak];
      Inc(LUsed);
    end;

    if LSecondPeak > LFirstPeak then
    begin
      LThinned[LUsed] := APoints[LSecondPeak];
      Inc(LUsed);
    end;

    if LTo > LSecondPeak then
    begin
      LThinned[LUsed] := APoints[LTo];
      Inc(LUsed);
    end;

    LFrom := LTo + 1;
  end;

  SetLength(LThinned, LUsed);
  Result := LThinned;
end;

function DecimateMinMax(const APts: TArray<TPointF>; ATargetColumns: Integer): TArray<TPointF>;
begin
  var LN := Length(APts);
  var LCols := Max(1, ATargetColumns);

  // 줄일 이득이 없으면 그대로
  if LN <= LCols * 2 then
  begin
    Exit(Copy(APts));
  end;

  SetLength(Result, 0);
  var LBucket := LN / LCols;   // 구간당 점 수(실수)

  // 첫 점 보존
  Result := Result + [APts[0]];

  for var C := 0 to LCols - 1 do
  begin
    var LStart := Round(C * LBucket);
    var LEnd := Round((C + 1) * LBucket) - 1;
    if LStart < 1 then
    begin
      LStart := 1;       // 0 은 이미 첫 점으로 포함
    end;

    if LEnd > LN - 2 then
    begin
      LEnd := LN - 2;    // 마지막 점은 끝에서 별도 포함
    end;

    if LStart > LEnd then
    begin
      Continue;
    end;

    // 구간 내 최소·최대 Y 점 인덱스
    var LIMin := LStart;
    var LIMax := LStart;
    for var I := LStart + 1 to LEnd do
    begin
      if APts[I].Y < APts[LIMin].Y then
      begin
        LIMin := I;
      end;

      if APts[I].Y > APts[LIMax].Y then
      begin
        LIMax := I;
      end;
    end;

    // 원본 순서(인덱스 오름차순)로 두 극점 방출
    if LIMin <= LIMax then
    begin
      Result := Result + [APts[LIMin]];
      if LIMax <> LIMin then
      begin
        Result := Result + [APts[LIMax]];
      end;
    end
    else
    begin
      Result := Result + [APts[LIMax]];
      Result := Result + [APts[LIMin]];
    end;
  end;

  // 끝 점 보존
  Result := Result + [APts[LN - 1]];
end;

end.
