/// <summary>darvas 트레이스 — 종가(Y) 선 + 횡보 구간 Darvas 박스 외곽선 오버레이.
/// 'darvas' 자가 등록.</summary>
unit Charting.Traces.Darvas;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>darvas 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartDarvasRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>Y 값의 가격 선을 그린 뒤 DarvasBoxes 가 찾은 박스 외곽선을 덧그린다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  Charting.Types,
  Charting.Finance;
{$ENDREGION}

const
  LINE_COLOR: TChartColor = (Value: $FF1F77B4);
  BOX: TChartColor = (Value: $FFD62728);

{$REGION 'TChartDarvasRenderer'}
procedure TChartDarvasRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LN := Length(ATrace.Y);
  if LN = 0 then
  begin
    Exit;
  end;

  // 가격 선 (X 인덱스)
  ACanvas.BeginPath;
  for var I := 0 to LN - 1 do
  begin
    var LPx := ACtx.XScale.Map(I);
    var LPy := ACtx.YScale.Map(ATrace.Y[I]);
    if I = 0 then
    begin
      ACanvas.MoveTo(LPx, LPy);
    end
    else
    begin
      ACanvas.LineTo(LPx, LPy);
    end;
  end;

  ACanvas.StrokePath(LINE_COLOR, 2);

  // Darvas 박스 외곽선
  var LBoxes := DarvasBoxes(ATrace.Y);
  for var B in LBoxes do
  begin
    var LL := ACtx.XScale.Map(B.StartIdx);
    var LR := ACtx.XScale.Map(B.EndIdx);
    var LT := ACtx.YScale.Map(B.Top);
    var LBt := ACtx.YScale.Map(B.Bottom);
    ACanvas.StrokeRect(TRectF.Create(LL, LT, LR, LBt), BOX, 1.5);
  end;
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('darvas', TChartDarvasRenderer.Create);

end.
