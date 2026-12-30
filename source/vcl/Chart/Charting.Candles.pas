/// <summary>Draws one price bar: a candle (body and wicks), an open-high-low-close bar, or a high-low-close bar.
/// The candle trace, the OHLC trace and the stock chart all draw with this.</summary>
unit Charting.Candles;

interface

{$REGION 'uses'}
uses
  System.Types,
  Charting.Types,
  Vcl.Canvas;
{$ENDREGION}

type
  /// <summary>Shape of a bar.</summary>
  TChartCandleShape = (
    /// <summary>Body (open to close) and wicks (high, low).</summary>
    ccsCandle,
    /// <summary>Vertical line from high to low, with the open on the left and the close on the right.</summary>
    ccsBar,
    /// <summary>Vertical line from high to low and the close on the right.</summary>
    ccsHlcBar);

  /// <summary>Appearance of a bar.</summary>
  TChartCandleLook = record
    Shape: TChartCandleShape;
    UpColor: TChartColor;
    DownColor: TChartColor;
    /// <summary>Whether to fill the bodies of rising and falling bars. If not filled, only the outline is drawn.</summary>
    IsUpFilled: Boolean;
    IsDownFilled: Boolean;
    /// <summary>Outline thickness of an unfilled body.</summary>
    BorderWidth: Single;
    /// <summary>Thickness of wicks and bars.</summary>
    WickWidth: Single;
    /// <summary>Filled candle, thickness 1.</summary>
    class function Filled(const AUpColor, ADownColor: TChartColor): TChartCandleLook; static;
  end;

/// <summary>One bar. All positions are in px, and it is drawn even if the value axis is flipped (high at the
/// bottom).</summary>
/// <param name="AX">Center of the bar.</param>
/// <param name="AHalf">Half the body width (for bars, the length of the open and close marks). If less than 1, only
/// the vertical line from high to low is drawn.</param>
/// <param name="AIsRising">Whether it is a rising bar (close at or above open). Decides the color and whether the body
/// is filled.</param>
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
