/// <summary>가격 봉 하나를 그린다: 캔들(몸통과 꼬리), 시고저종 막대, 고저종 막대.
/// 캔들 트레이스, 시고저종 트레이스, 주식 차트가 모두 이것으로 그린다.</summary>
unit Charting.Candles;

interface

{$REGION 'uses'}
uses
  System.Types,
  Charting.Types,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>봉의 모양.</summary>
  TChartCandleShape = (
    /// <summary>몸통(시가~종가)과 꼬리(고가, 저가).</summary>
    ccsCandle,
    /// <summary>고가~저가의 세로선, 왼쪽에 시가, 오른쪽에 종가.</summary>
    ccsBar,
    /// <summary>고가~저가의 세로선과 오른쪽의 종가.</summary>
    ccsHlcBar);

  /// <summary>봉의 생김새.</summary>
  TChartCandleLook = record
    Shape: TChartCandleShape;
    UpColor: TChartColor;
    DownColor: TChartColor;
    /// <summary>오른 봉과 내린 봉의 몸통을 채울지. 채우지 않으면 테두리만 그린다.</summary>
    IsUpFilled: Boolean;
    IsDownFilled: Boolean;
    /// <summary>채우지 않은 몸통의 테두리 굵기.</summary>
    BorderWidth: Single;
    /// <summary>꼬리와 막대의 굵기.</summary>
    WickWidth: Single;
    /// <summary>채운 캔들, 굵기 1.</summary>
    class function Filled(const AUpColor, ADownColor: TChartColor): TChartCandleLook; static;
  end;

/// <summary>봉 하나. 자리는 모두 px 이고, 값축이 뒤집혀 있어도(고가가 아래) 그린다.</summary>
/// <param name="AX">봉의 가운데.</param>
/// <param name="AHalf">몸통 너비의 반(막대는 시가와 종가 표시의 길이). 1 보다 작으면 고가~저가의 세로선 하나만 그린다.</param>
/// <param name="AIsRising">오른 봉인지(종가가 시가 이상). 색과 몸통을 채울지를 정한다.</param>
procedure PaintCandle(const ACanvas: TCanvasBase; const ALook: TChartCandleLook; AX, AHalf, AOpenY, AHighY, ALowY,
  ACloseY: Single; AIsRising: Boolean);

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

class function TChartCandleLook.Filled(const AUpColor, ADownColor: TChartColor): TChartCandleLook;
begin
  Result := Default(TChartCandleLook);
  Result.UpColor := AUpColor;
  Result.DownColor := ADownColor;
  Result.IsUpFilled := True;
  Result.IsDownFilled := True;
  Result.BorderWidth := 1;
  Result.WickWidth := 1;
end;

procedure PaintCandle(const ACanvas: TCanvasBase; const ALook: TChartCandleLook; AX, AHalf, AOpenY, AHighY, ALowY,
  ACloseY: Single; AIsRising: Boolean);
begin
  var LColor := if AIsRising then ALook.UpColor else ALook.DownColor;
  var LWickTop := Min(AHighY, ALowY);
  var LWickBottom := Max(AHighY, ALowY);

  if AHalf < 1 then
  begin
    // 값이 멈춘 봉도 한 px 은 보인다
    ACanvas.DrawLine(AX, LWickTop, AX, Max(LWickBottom, LWickTop + 1), LColor, 1);
    Exit;
  end;

  if ALook.Shape <> ccsCandle then
  begin
    ACanvas.DrawLine(AX, AHighY, AX, ALowY, LColor, ALook.WickWidth);
    if ALook.Shape = ccsBar then
    begin
      ACanvas.DrawLine(AX - AHalf, AOpenY, AX, AOpenY, LColor, ALook.WickWidth);
    end;

    ACanvas.DrawLine(AX, ACloseY, AX + AHalf, ACloseY, LColor, ALook.WickWidth);
    Exit;
  end;

  var LTop := Min(AOpenY, ACloseY);
  var LBottom := Max(LTop + 1, Max(AOpenY, ACloseY));   // 시가와 종가가 같아도 한 줄은 보이게
  var LBody := TRectF.Create(AX - AHalf, LTop, AX + AHalf, LBottom);
  if if AIsRising then ALook.IsUpFilled else ALook.IsDownFilled then
  begin
    // 채운 몸통은 꼬리를 덮는다: 고가에서 저가까지 한 줄이면 된다
    if (LWickTop < LTop) or (LWickBottom > LBottom) then
    begin
      ACanvas.DrawLine(AX, LWickTop, AX, LWickBottom, LColor, ALook.WickWidth);
    end;

    ACanvas.FillRect(LBody, LColor);
    Exit;
  end;

  // 속을 비운 몸통은 꼬리가 지나지 않는다
  if LWickTop < LTop then
  begin
    ACanvas.DrawLine(AX, LWickTop, AX, LTop, LColor, ALook.WickWidth);
  end;

  if LWickBottom > LBottom then
  begin
    ACanvas.DrawLine(AX, LBottom, AX, LWickBottom, LColor, ALook.WickWidth);
  end;

  ACanvas.StrokeRect(LBody, LColor, ALook.BorderWidth);
end;

end.
