/// <summary>
///   Delphi's owner drawing: an item of a combo box or a list drawn on a GDI canvas, put into the Direct2D picture of the
///   control.
/// </summary>
unit Vcl.OwnerDraw;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.UITypes,
  Vcl.WinControls,
  Vcl.Graphics,
  Vcl.Direct2D;
{$ENDREGION}

type
  /// <summary>What the canvas has before the item is drawn.</summary>
  TOwnerItemLook = record
    Font: Vcl.Graphics.TFont;
    TextColor: TColor;
    BackColor: TColor;
  end;

/// <summary>
///   Runs <c>ADraw</c> with <c>ACanvas</c> drawing at <c>ARect</c>, and paints the result on <c>AD2D</c>. The canvas has the
///   colors and the font of <c>ALook</c>, for <c>odSelected</c> <c>clHighlight</c> and <c>clHighlightText</c>, and the
///   rectangle is filled with the back color. For <c>odFocused</c> the dotted rectangle comes over it.
/// </summary>
/// <param name="ARect">In the units of the control (96 DPI). The canvas magnifies, so that text stays sharp.</param>
/// <param name="AVisible">The part of the control that shows: nothing outside it is painted.</param>
/// <param name="ADraw">nil: the back color alone.</param>
procedure PaintOwnerDrawn(AD2D: TD2DCanvas; ACanvas: Vcl.Graphics.TCanvas; const ARect, AVisible: TRect;
  AState: TOwnerDrawState; const ALook: TOwnerItemLook; const ADraw: TProc);

implementation

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

type
  { the device context as it is, Font, Brush and Pen not put on it }
  TDrawnCanvas = class(Vcl.Graphics.TCanvas);

procedure PaintOwnerDrawn(AD2D: TD2DCanvas; ACanvas: Vcl.Graphics.TCanvas; const ARect, AVisible: TRect;
  AState: TOwnerDrawState; const ALook: TOwnerItemLook; const ADraw: TProc);
begin
  var LTarget := AD2D.CurrentTarget;
  var LShown := TRect.Intersect(ARect, AVisible);
  if (LTarget = nil) or LShown.IsEmpty then
  begin
    Exit;
  end;

  { the rectangle in the pixels of the monitor: a dot of the bitmap for each of them, nothing is stretched when the
    display magnifies }
  var LMatrix: TD2D1Matrix3x2F;
  LTarget.GetTransform(LMatrix);
  var LDpiX, LDpiY: Single;
  LTarget.GetDpi(LDpiX, LDpiY);
  var LScaleX := LMatrix.m11 * LDpiX / 96;
  var LScaleY := LMatrix.m22 * LDpiY / 96;
  if (LScaleX <= 0) or (LScaleY <= 0) then
  begin
    Exit;
  end;

  var LMoveX := LMatrix.dx * LDpiX / 96;
  var LMoveY := LMatrix.dy * LDpiY / 96;
  var LPixels := Rect(Round(LShown.Left * LScaleX + LMoveX), Round(LShown.Top * LScaleY + LMoveY),
    Round(LShown.Right * LScaleX + LMoveX), Round(LShown.Bottom * LScaleY + LMoveY));
  if LPixels.IsEmpty then
  begin
    Exit;
  end;

  var LInfo := Default(TBitmapInfo);
  LInfo.bmiHeader.biSize := SizeOf(LInfo.bmiHeader);
  LInfo.bmiHeader.biWidth := LPixels.Width;
  LInfo.bmiHeader.biHeight := -LPixels.Height;
  LInfo.bmiHeader.biPlanes := 1;
  LInfo.bmiHeader.biBitCount := 32;
  LInfo.bmiHeader.biCompression := BI_RGB;
  var LBits: Pointer := nil;
  var LDib := CreateDIBSection(0, LInfo, DIB_RGB_COLORS, LBits, 0, 0);
  if LDib = 0 then
  begin
    Exit;
  end;

  var LMemory := CreateCompatibleDC(0);
  var LOldBitmap := SelectObject(LMemory, LDib);
  try
    { the handler draws in the coordinates of ARect: the transform of the device context has the scale and the place }
    SetGraphicsMode(LMemory, GM_ADVANCED);
    var LWorld := Default(TXForm);
    LWorld.eM11 := LScaleX;
    LWorld.eM22 := LScaleY;
    LWorld.eDx := LMoveX - LPixels.Left;
    LWorld.eDy := LMoveY - LPixels.Top;
    SetWorldTransform(LMemory, LWorld);

    var LOldHandle := TDrawnCanvas(ACanvas).DeviceContext;
    ACanvas.Handle := LMemory;
    try
      ACanvas.Font := ALook.Font;
      ACanvas.Font.Color := ALook.TextColor;
      ACanvas.Brush.Style := bsSolid;
      ACanvas.Brush.Color := ALook.BackColor;
      { what the handler leaves is not black }
      ACanvas.FillRect(ARect);

      if Assigned(ADraw) then
      begin
        if odSelected in AState then
        begin
          ACanvas.Brush.Color := clHighlight;
          ACanvas.Font.Color := clHighlightText;
        end;

        ADraw();
      end;

      if odFocused in AState then
      begin
        { XOR: the dots are the same whatever colors the handler left }
        SetTextColor(LMemory, 0);
        SetBkColor(LMemory, $FFFFFF);
        Winapi.Windows.DrawFocusRect(LMemory, ARect);
      end;
    finally
      ACanvas.Handle := LOldHandle;
    end;

    GdiFlush;
    var LProps := Default(TD2D1BitmapProperties);
    { GDI leaves the alpha at 0 }
    LProps.pixelFormat := D2D1PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_IGNORE);
    LProps.dpiX := 96;
    LProps.dpiY := 96;
    var LSize := Default(TD2D1SizeU);
    LSize.width := LPixels.Width;
    LSize.height := LPixels.Height;
    var LBitmap: ID2D1Bitmap := nil;
    if Succeeded(LTarget.CreateBitmap(LSize, LBits, LPixels.Width * 4, LProps, LBitmap)) then
    begin
      var LPlace := Default(TD2D1RectF);
      LPlace.left := (LPixels.Left - LMoveX) / LScaleX;
      LPlace.top := (LPixels.Top - LMoveY) / LScaleY;
      LPlace.right := (LPixels.Right - LMoveX) / LScaleX;
      LPlace.bottom := (LPixels.Bottom - LMoveY) / LScaleY;
      LTarget.DrawBitmap(LBitmap, @LPlace, 1.0, D2D1_BITMAP_INTERPOLATION_MODE_NEAREST_NEIGHBOR, nil);
    end;
  finally
    SelectObject(LMemory, LOldBitmap);
    DeleteDC(LMemory);
    DeleteObject(LDib);
  end;
end;

end.
