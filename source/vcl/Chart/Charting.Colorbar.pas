/// <summary>컬러바 렌더러 — colorscale 그라디언트 막대 + 값 눈금. surface/cone 등 colorscale
/// 기반 트레이스의 값↔색 대응을 표시한다. plot 우측 가장자리에 세로 막대로 그린다.</summary>
unit Charting.Colorbar;

interface

{$REGION 'uses'}
uses
  System.Types,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>colorscale 막대와 범위 라벨을 그리는 정적 도우미.</summary>
  TChartColorbarRenderer = class
  public
    /// <summary>plot 우측에 colorscale 막대 + min/mid/max 라벨을 그린다.
    /// AFontName 은 라벨 폰트(빈 문자열이면 캔버스 기본).</summary>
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
  CP_CB_WIDTH = 12;        // 막대 폭(px)
  CP_CB_RIGHT_PAD = 6;     // 우측 여백
  CP_CB_VPAD = 14;         // 상하 여백
  CP_CB_STEPS = 64;        // 그라디언트 분할
  CP_CB_LABEL: TChartColor = (Value: $FF444444);
  CP_CB_BORDER: TChartColor = (Value: $FF999999);

{$REGION 'TChartColorbarRenderer'}
class procedure TChartColorbarRenderer.Draw(const APlotRect: TRectF; const AColorscale: string;
  AVMin, AVMax: Single; const ACanvas: TCanvasBase; const AFontName: string);
begin
  // NaN 범위도 여기서 걸러진다(비교가 거짓).
  if not (AVMin < AVMax) then
  begin
    Exit;
  end;

  var LRight := APlotRect.Right - CP_CB_RIGHT_PAD;
  var LLeft := LRight - CP_CB_WIDTH;
  var LTop := APlotRect.Top + CP_CB_VPAD;
  var LBottom := APlotRect.Bottom - CP_CB_VPAD;
  var LH := LBottom - LTop;
  if LH <= 0 then
  begin
    Exit;
  end;

  // 그라디언트 — 위(max)에서 아래(min)로 분할 채움
  var LStepH := LH / CP_CB_STEPS;
  for var S := 0 to CP_CB_STEPS - 1 do
  begin
    var LT := 1 - (S + 0.5) / CP_CB_STEPS;   // 위=1(max), 아래=0(min)
    var LY := LTop + S * LStepH;
    ACanvas.FillRect(TRectF.Create(LLeft, LY, LRight, LY + LStepH + 1),
      CPColorscale(AColorscale, LT));
  end;

  // 테두리
  ACanvas.BeginPath;
  ACanvas.MoveTo(LLeft, LTop);
  ACanvas.LineTo(LRight, LTop);
  ACanvas.LineTo(LRight, LBottom);
  ACanvas.LineTo(LLeft, LBottom);
  ACanvas.ClosePath;
  ACanvas.StrokePath(CP_CB_BORDER, 1);

  // 값 라벨 — max(위)/mid/min(아래), 막대 좌측에 우측정렬
  ACanvas.SetFont(AFontName, 10);
  var LLabelX := LLeft - 3;
  ACanvas.DrawText(FormatFloat('0.##', AVMax), LLabelX, LTop - 6, CP_CB_LABEL, ctaRight);
  ACanvas.DrawText(FormatFloat('0.##', (AVMin + AVMax) * 0.5), LLabelX,
    (LTop + LBottom) * 0.5 - 6, CP_CB_LABEL, ctaRight);
  ACanvas.DrawText(FormatFloat('0.##', AVMin), LLabelX, LBottom - 6, CP_CB_LABEL, ctaRight);
end;
{$ENDREGION}

end.
