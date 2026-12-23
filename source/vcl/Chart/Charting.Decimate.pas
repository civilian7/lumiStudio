/// <summary>라인 다운샘플링 — 픽셀열 기준 min/max decimation. 대용량 라인(FastLine)에서
/// 화면 폭보다 점이 많을 때 각 구간의 최소·최대 Y 점만 남겨 시각적 외곽선을 보존하며 정점 수를 줄인다.
/// 순수(단위 테스트 가능). 입력 순서(=그리기 순서)를 유지한다.</summary>
unit Charting.Decimate;

interface

{$REGION 'uses'}
uses
  System.Types;
{$ENDREGION}

/// <summary>화면 점 배열을 ATargetColumns(보통 plot 폭 px) 기준으로 min/max 데시메이션.
/// 점 수가 충분히 적으면(2×열 이하) 원본 복사본을 반환. 첫·끝 점은 항상 보존.</summary>
function CPDecimateMinMax(const APts: TArray<TPointF>; ATargetColumns: Integer): TArray<TPointF>;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

function CPDecimateMinMax(const APts: TArray<TPointF>; ATargetColumns: Integer): TArray<TPointF>;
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
