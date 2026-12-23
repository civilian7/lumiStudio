/// <summary>violin 트레이스 — 박스당 원시값(Z[i])의 KDE 밀도를 좌우대칭 형상으로.
/// X[i]=위치. 폭은 밀도 비례. 'violin' 자가 등록.</summary>
unit Charting.Traces.Violin;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>바이올린(분포 밀도) 트레이스 렌더러.</summary>
  TChartViolinRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>그룹별 값 분포 밀도를 좌우 대칭 모양으로 그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Charting.Types,
  Charting.Stats,
  Charting.Color,
  Charting.Traces.Common;
{$ENDREGION}

const
  CP_VIOLIN_PTS = 40;
  CP_VIOLIN_HALF = 24;   // 최대 절반 폭(px)

{$REGION 'TChartViolinRenderer'}
procedure TChartViolinRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LCount := Min(Length(ATrace.X), Length(ATrace.Z));
  if LCount = 0 then
  begin
    Exit;
  end;

  for var I := 0 to LCount - 1 do
  begin
    // NaN 은 정렬·평균·대역폭을 모두 흐리므로 유한한 값만 쓴다.
    var LData := CPFiniteValues(ATrace.Z[I]);
    if (Length(LData) < 2) or not CPIsFinite(ATrace.X[I]) then
    begin
      Continue;
    end;

    var LStats := CPBoxStats(LData);
    var LRange := LStats.Max - LStats.Min;
    if LRange <= 0 then
    begin
      Continue;
    end;

    // 평가 지점 (값 도메인)
    var LEval: TArray<Double> := nil;
    SetLength(LEval, CP_VIOLIN_PTS);
    for var K := 0 to CP_VIOLIN_PTS - 1 do
    begin
      LEval[K] := LStats.Min + LRange * K / (CP_VIOLIN_PTS - 1);
    end;

    var LDens := CPKde(LData, LEval);
    var LMaxD: Double := 0;
    for var LD in LDens do
    begin
      LMaxD := Max(LMaxD, LD);
    end;

    if LMaxD <= 0 then
    begin
      Continue;
    end;

    var LCx := ACtx.XScale.Map(ATrace.X[I]);

    // 닫힌 형상: 오른쪽 위→아래, 왼쪽 아래→위
    ACanvas.BeginPath;
    ACanvas.MoveTo(LCx, ACtx.YScale.Map(LEval[0]));
    for var K := 0 to CP_VIOLIN_PTS - 1 do
    begin
      var LW := (LDens[K] / LMaxD) * CP_VIOLIN_HALF;
      ACanvas.LineTo(LCx + LW, ACtx.YScale.Map(LEval[K]));
    end;

    for var K := CP_VIOLIN_PTS - 1 downto 0 do
    begin
      var LW := (LDens[K] / LMaxD) * CP_VIOLIN_HALF;
      ACanvas.LineTo(LCx - LW, ACtx.YScale.Map(LEval[K]));
    end;

    ACanvas.ClosePath;
    ACanvas.FillPath(CPColorwayAt(I));
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('violin', TChartViolinRenderer.Create, [cptBandDomain]);

end.
