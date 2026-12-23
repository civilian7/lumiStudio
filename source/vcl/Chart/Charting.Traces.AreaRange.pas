/// <summary>arearange 트레이스 — X 를 따라 Finance.Low~High 사이를 채운 밴드(신뢰구간·최저최고 등).
/// 상단(High) 폴리라인 → 하단(Low) 역순 폴리라인으로 닫아 채우고, 경계선을 옵션 stroke. 'arearange' 자가 등록.</summary>
unit Charting.Traces.AreaRange;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>'arearange' 트레이스 렌더러. Finance.High 와 Finance.Low 사이를 밴드로 채운다.</summary>
  TChartAreaRangeRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>상단(High) 경로와 하단(Low) 역순 경로로 닫은 밴드를 채우고, 경계선을 옵션에 따라 긋는다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Types;
{$ENDREGION}

{$REGION 'TChartAreaRangeRenderer'}
procedure TChartAreaRangeRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LLow := ATrace.Finance.Low;
  var LHigh := ATrace.Finance.High;
  var LCount := Min(Length(ATrace.X), Min(Length(LLow), Length(LHigh)));
  if LCount < 2 then
  begin
    Exit;
  end;

  var LFill := ATrace.Fill.Color;
  if LFill.A = 255 then
  begin
    // 불투명 채움색이면 밴드는 반투명(0.4)으로 — 겹침·기준선 가독
    LFill := SCArgb((LFill.Value and $00FFFFFF) or $66000000);
  end;

  // 밴드 채움 — X·High·Low 가 모두 있는 연속 구간마다 상단(High) 정방향 + 하단(Low) 역순으로 닫는다.
  // 주의: NaN 은 밴드를 끊는다 — 구간을 하나로 이으면 빈 자리를 가로질러 칠해 경계선과 어긋난다.
  var LIdx := 0;
  while LIdx < LCount do
  begin
    if IsNan(ATrace.X[LIdx]) or IsNan(LHigh[LIdx]) or IsNan(LLow[LIdx]) then
    begin
      Inc(LIdx);
      Continue;
    end;

    var LFirst := LIdx;
    while (LIdx < LCount) and not (IsNan(ATrace.X[LIdx]) or IsNan(LHigh[LIdx]) or IsNan(LLow[LIdx])) do
    begin
      Inc(LIdx);
    end;

    var LLast := LIdx - 1;
    if LLast <= LFirst then
    begin
      Continue;
    end;

    ACanvas.BeginPath;
    ACanvas.MoveTo(ACtx.XScale.Map(ATrace.X[LFirst]), ACtx.YScale.Map(LHigh[LFirst]));
    for var K := LFirst + 1 to LLast do
    begin
      ACanvas.LineTo(ACtx.XScale.Map(ATrace.X[K]), ACtx.YScale.Map(LHigh[K]));
    end;

    for var K := LLast downto LFirst do
    begin
      ACanvas.LineTo(ACtx.XScale.Map(ATrace.X[K]), ACtx.YScale.Map(LLow[K]));
    end;

    ACanvas.ClosePath;
    ACanvas.FillPath(LFill);
  end;

  // 경계선(High/Low 라인) — Line.Width>0 이면 stroke
  if ATrace.Line.Width > 0 then
  begin
    ACanvas.BeginPath;
    var LOpenH := False;
    for var I := 0 to LCount - 1 do
    begin
      if IsNan(ATrace.X[I]) or IsNan(LHigh[I]) then
      begin
        LOpenH := False;
        Continue;
      end;

      var LPx := ACtx.XScale.Map(ATrace.X[I]);
      if not LOpenH then
      begin
        ACanvas.MoveTo(LPx, ACtx.YScale.Map(LHigh[I]));
        LOpenH := True;
      end
      else
      begin
        ACanvas.LineTo(LPx, ACtx.YScale.Map(LHigh[I]));
      end;
    end;

    ACanvas.StrokePath(ATrace.Line.Color, ATrace.Line.Width);

    ACanvas.BeginPath;
    var LOpenL := False;
    for var I := 0 to LCount - 1 do
    begin
      if IsNan(ATrace.X[I]) or IsNan(LLow[I]) then
      begin
        LOpenL := False;
        Continue;
      end;

      var LPx := ACtx.XScale.Map(ATrace.X[I]);
      if not LOpenL then
      begin
        ACanvas.MoveTo(LPx, ACtx.YScale.Map(LLow[I]));
        LOpenL := True;
      end
      else
      begin
        ACanvas.LineTo(LPx, ACtx.YScale.Map(LLow[I]));
      end;
    end;

    ACanvas.StrokePath(ATrace.Line.Color, ATrace.Line.Width);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('arearange', TChartAreaRangeRenderer.Create,
    [cptHighLowDomain, cptFilledSwatch]);

end.
