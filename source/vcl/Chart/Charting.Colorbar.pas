/// <summary>Colorbar renderer: colorscale gradient bar + value ticks. Shows the value↔color mapping of
/// colorscale-based traces such as surface and cone. Drawn as a vertical bar at the right edge of the plot.</summary>
unit Charting.Colorbar;

interface

{$REGION 'uses'}
uses
  System.Types,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>Static helper that draws the colorscale bar and range labels.</summary>
  TChartColorbarRenderer = class
  public
    /// <summary>Draws the colorscale bar + min/mid/max labels to the right of the plot.
    /// AFontName is the label font (an empty string means the canvas default).</summary>
    class procedure Draw(const APlotRect: TRectF; const AColorscale: string;
      AVMin, AVMax: Single; const ACanvas: TCanvasBase; const AFontName: string = '맑은 고딕');
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Math,
  Charting.Types,
  Charting.Color;
{$ENDREGION}

const
  CB_WIDTH = 12;        // 막대 폭(px)
  CB_RIGHT_PAD = 6;     // 우측 여백
  CB_VPAD = 14;         // 상하 여백
  CB_STEPS = 64;        // 그라디언트 분할
  CB_LABEL: TChartColor = (Value: $FF444444);
  CB_BORDER: TChartColor = (Value: $FF999999);

{$REGION 'TChartColorbarRenderer'}
class procedure TChartColorbarRenderer.Draw(const APlotRect: TRectF; const AColorscale: string;
  AVMin, AVMax: Single; const ACanvas: TCanvasBase; const AFontName: string);
begin
  // NaN 범위도 여기서 걸러진다(비교가 거짓).
  if not (AVMin < AVMax) then
  begin
    Exit;
  end;

  var LRight := APlotRect.Right - CB_RIGHT_PAD;
  var LLeft := LRight - CB_WIDTH;
  var LTop := APlotRect.Top + CB_VPAD;
  var LBottom := APlotRect.Bottom - CB_VPAD;
  var LH := LBottom - LTop;
  if LH <= 0 then
  begin
    Exit;
  end;

  // 그라디언트 — 위(max)에서 아래(min)로 분할 채움
  var LStepH := LH / CB_STEPS;
  for var S := 0 to CB_STEPS - 1 do
  begin
    var LT := 1 - (S + 0.5) / CB_STEPS;   // 위=1(max), 아래=0(min)
    var LY := LTop + S * LStepH;
    ACanvas.FillRect(TRectF.Create(LLeft, LY, LRight, LY + LStepH + 1),
      ColorscaleAt(AColorscale, LT));
  end;

  // 테두리
  ACanvas.BeginPath;
  ACanvas.MoveTo(LLeft, LTop);
  ACanvas.LineTo(LRight, LTop);
  ACanvas.LineTo(LRight, LBottom);
  ACanvas.LineTo(LLeft, LBottom);
  ACanvas.ClosePath;
  ACanvas.StrokePath(CB_BORDER, 1);

  // 값 라벨 — max(위)/mid/min(아래), 막대 좌측에 우측정렬
  ACanvas.SetFont(AFontName, 10);
  var LLabelX := LLeft - 3;
  ACanvas.DrawText(FormatFloat('0.##', AVMax), LLabelX, LTop - 6, CB_LABEL, ctaRight);
  ACanvas.DrawText(FormatFloat('0.##', (AVMin + AVMax) * 0.5), LLabelX,
    (LTop + LBottom) * 0.5 - 6, CB_LABEL, ctaRight);
  ACanvas.DrawText(FormatFloat('0.##', AVMin), LLabelX, LBottom - 6, CB_LABEL, ctaRight);
end;
{$ENDREGION}

end.
