/// <summary>indicator 트레이스 — KPI 단일 숫자 위젯. Y[0]=값, Y[1]=기준값(옵션, delta 계산).
/// 큰 숫자 + 제목(Name) + 증감(▲/▼ 색상). 스케일 미사용(plot 중심). 'indicator' 자가 등록.</summary>
unit Charting.Traces.Indicator;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>indicator 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartIndicatorRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>큰 숫자, 제목, 증감을 plot 중심에 그린다. 증감은 ▲/▼ 색으로 구분한다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Charting.Types;
{$ENDREGION}

const
  CP_IND_VALUE: TChartColor = (Value: $FF222222);
  CP_IND_TITLE: TChartColor = (Value: $FF888888);
  CP_IND_UP: TChartColor = (Value: $FF2CA02C);
  CP_IND_DOWN: TChartColor = (Value: $FFD62728);

// 숫자 포맷 — 불필요한 0 제거
function FormatVal(AValue: Double): string;
begin
  Result := FormatFloat('0.###', AValue);
end;

{$REGION 'TChartIndicatorRenderer'}
procedure TChartIndicatorRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  if Length(ATrace.Y) = 0 then
  begin
    Exit;
  end;

  var LPlot := ACtx.PlotRect;
  var LCx := (LPlot.Left + LPlot.Right) * 0.5;
  var LCy := (LPlot.Top + LPlot.Bottom) * 0.5;

  // 숫자 크기는 plot 높이에 비례
  var LValueSize := Min(LPlot.Height * 0.32, LPlot.Width * 0.22);
  if LValueSize < 10 then
  begin
    LValueSize := 10;
  end;

  // 제목 (있으면 값 위쪽)
  if ATrace.Name <> '' then
  begin
    ACanvas.SetFont(ACtx.FontName, LValueSize * 0.35);
    var LTitleH := ACanvas.MeasureText(ATrace.Name).Height;
    ACanvas.DrawText(ATrace.Name, LCx, LCy - LValueSize * 0.5 - LTitleH - 2,
      CP_IND_TITLE, ctaCenter);
  end;

  // 큰 값
  ACanvas.SetFont(ACtx.FontName, LValueSize, True);
  var LValText := FormatVal(ATrace.Y[0]);
  var LValH := ACanvas.MeasureText(LValText).Height;
  ACanvas.DrawText(LValText, LCx, LCy - LValH * 0.5, CP_IND_VALUE, ctaCenter);

  // 증감 (기준값 있을 때)
  if Length(ATrace.Y) >= 2 then
  begin
    var LDelta := ATrace.Y[0] - ATrace.Y[1];
    var LArrow := '';
    var LColor := CP_IND_TITLE;
    if LDelta > 0 then
    begin
      LArrow := '▲ ';
      LColor := CP_IND_UP;
    end
    else
    if LDelta < 0 then
    begin
      LArrow := '▼ ';
      LColor := CP_IND_DOWN;
    end;

    ACanvas.SetFont(ACtx.FontName, LValueSize * 0.4);
    ACanvas.DrawText(LArrow + FormatVal(Abs(LDelta)), LCx, LCy + LValH * 0.5 + 4,
      LColor, ctaCenter);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('indicator', TChartIndicatorRenderer.Create, [cptNonCartesian]);

end.
