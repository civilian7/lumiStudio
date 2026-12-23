/// <summary>image 트레이스 — Image[row][col] 픽셀 색을 plot 영역에 블릿(DrawPixels).
/// row0 = 상단. 'image' 자가 등록.</summary>
unit Charting.Traces.Image;

interface

{$REGION 'uses'}
uses
  Charting.Trace,
  Charting.Pipeline,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>image 트레이스의 IChartTraceRenderer 구현.</summary>
  TChartImageRenderer = class(TInterfacedObject, IChartTraceRenderer)
  public
    /// <summary>이미지 데이터를 plot 영역에 맞춰 그린다. 행 0 은 화면 상단이다.</summary>
    procedure Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
      const ACanvas: TCanvasBase);
  end;

implementation

{$REGION 'uses'}
uses
  System.Types,
  Charting.Types;
{$ENDREGION}

{$REGION 'TChartImageRenderer'}
procedure TChartImageRenderer.Render(const ATrace: TChartTrace; const ACtx: TChartRenderContext;
  const ACanvas: TCanvasBase);
begin
  var LRows := Length(ATrace.Image);
  if LRows = 0 then
  begin
    Exit;
  end;

  var LCols := Length(ATrace.Image[0]);
  if LCols = 0 then
  begin
    Exit;
  end;

  var LRgba: TArray<TChartColor> := nil;
  SetLength(LRgba, LRows * LCols);
  for var R := 0 to LRows - 1 do
  begin
    for var C := 0 to LCols - 1 do
    begin
      LRgba[R * LCols + C] := ATrace.Image[R][C];   // row0 = 상단 그대로
    end;
  end;

  ACanvas.DrawPixels(ACtx.PlotRect, LRgba, LCols, LRows, False);
end;
{$ENDREGION}

initialization
  TChartTraceRegistry.RegisterRenderer('image', TChartImageRenderer.Create, [cptNonCartesian]);

end.
