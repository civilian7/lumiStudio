{ A picture drawn at less than half its size: every one of its pixels counts, not the four a linear sample reads
  (2026-12-26: the small letters of a letterhead's logo came out in pieces). What is drawn larger, a little smaller
  or not smoothly is what it was. }
unit DownscaleTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Math,
  Winapi.Windows,
  Winapi.D2D1,
  fpcunit,
  testregistry,
  TestChk,
  Vcl.Graphics,
  Vcl.PixelBuffer,
  Vcl.Canvas,
  Vcl.Direct2D,
  Vcl.Base.Graphics,
  Vcl.Printers,
  Vcl.PrintPdf;
{$ENDREGION}

type
  { the ways a picture gets onto a Direct2D canvas }
  TPictureRoad = (prBitmap, prBitmapAlpha, prImage, prPixels, prBuffer, prDeviceBitmap, prPicture);
  TSurface = (sfMemory, sfDC, sfOffscreen);

  TDownscaleTests = class(TTestCase)
  private
    { a picture of AWidth x AHeight points of premultiplied BGRA, drawn AAt; what the surface shows then }
    function Drawn(const APoints: TArray<Cardinal>; AWidth, AHeight: Integer; const AAt: TRect; ARoad: TPictureRoad;
      ASurface: TSurface = sfMemory; ASmooth: Boolean = True): TBitmap;
    { the same with Direct2D's own linear or nearest sample }
    function Plain(const APoints: TArray<Cardinal>; AWidth, AHeight: Integer; const AAt: TRect; ASmooth: Boolean): TBitmap;
    function Stripes(AWidth, AHeight: Integer; ADown: Boolean = False): TArray<Cardinal>;
    procedure CheckEven(AShown: TBitmap; const AArea: TRect; AWanted, AWithin: Integer; const AWhat: string);
  published
    procedure Stripes_BecomeAnEvenGrey;
    procedure Stripes_OnEveryKindOfSurface;
    procedure OneWayOnly_IsEvenToo;
    procedure ZoomedOut_CountsAsSmaller;
    procedure ClearEdge_HasNoDarkRim;
    procedure NotFarSmaller_IsWhatItWas;
    procedure NotSmooth_IsWhatItWas;
    procedure Image_KeptUntilItsSizeOrTargetChanges;
    procedure Bitmap_DrawnAnewWhenItChanged;
    procedure Pdf_KeepsEveryPoint;
  end;

implementation

const
  Side = 160;
  Grey = 85;
  { what is kept is a halved step, drawn a little smaller yet: not as even as one reduced to the very size }
  Within = 10;
  RoadNames: array[TPictureRoad] of string = ('DrawBitmap', 'DrawBitmapAlpha', 'DrawImage', 'DrawPixels', 'DrawBuffer',
    'an ID2D1Bitmap', 'DrawPicture');
  SurfaceNames: array[TSurface] of string = ('memory', 'a DC', 'off screen');

type
  TDrawing = reference to procedure(ACanvas: TD2DCanvas);

{ a white square of Side x Side with ADrawing on it }
function Shown(ASurface: TSurface; const ADrawing: TDrawing): TBitmap;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(Side, Side);
  Result.Canvas.Brush.Color := clWhite;
  Result.Canvas.FillRect(Rect(0, 0, Side, Side));
  if ASurface = sfMemory then
  begin
    var Memory := TD2DBitmapCanvas.Create(Side, Side);
    try
      Chk.IsTrue(Memory.BeginDraw, 'memory: drawing');
      Memory.Clear(clWhite);
      ADrawing(Memory);
      Memory.EndDraw;
      Memory.BlitToDC(Result.Canvas.Handle);
    finally
      Memory.Free;
    end;
    Exit;
  end;

  var OnDC := TD2DCanvas.Create;
  try
    Chk.IsTrue(OnDC.BeginDraw(Result.Canvas.Handle, Rect(0, 0, Side, Side)), 'a DC: drawing');
    if ASurface = sfDC then
      ADrawing(OnDC)
    else
    begin
      Chk.IsTrue(OnDC.BeginOffscreen(Side, Side), 'off screen');
      OnDC.Clear(clWhite);
      ADrawing(OnDC);
      var Made := OnDC.EndOffscreen;
      OnDC.DrawBitmap(Made, Rect(0, 0, Side, Side), 1, bqNearest);
    end;
    OnDC.EndDraw;
  finally
    OnDC.Free;
  end;
end;

{ premultiplied points as a bitmap keeps them: the color itself }
function AsBitmap(const APoints: TArray<Cardinal>; AWidth, AHeight: Integer): TBitmap;
begin
  Result := TBitmap.Create;
  Result.PixelFormat := pf32bit;
  Result.SetSize(AWidth, AHeight);
  for var Y := 0 to AHeight - 1 do
  begin
    var Line := PCardinal(Result.ScanLine[Y]);
    for var X := 0 to AWidth - 1 do
    begin
      Line^ := APoints[Y * AWidth + X];
      Inc(Line);
    end;
  end;
end;

function TDownscaleTests.Drawn(const APoints: TArray<Cardinal>; AWidth, AHeight: Integer; const AAt: TRect;
  ARoad: TPictureRoad; ASurface: TSurface; ASmooth: Boolean): TBitmap;
begin
  Result := Shown(ASurface,
    procedure(ACanvas: TD2DCanvas)
    begin
      case ARoad of
        prBitmap, prBitmapAlpha, prPicture:
          begin
            var Source := AsBitmap(APoints, AWidth, AHeight);
            try
              case ARoad of
                prBitmap:
                  ACanvas.DrawBitmap(Source, AAt, ASmooth);
                prBitmapAlpha:
                  ACanvas.DrawBitmapAlpha(Source, AAt, ASmooth);
              else
                begin
                  Source.PixelFormat := pf24bit;
                  var Bytes := TBytesStream.Create;
                  var Picture := Vcl.Base.Graphics.TPicture.Create;
                  var Painter := Vcl.Base.Graphics.TCanvas.Create;
                  try
                    Source.SaveToStream(Bytes);
                    Picture.LoadFromBytes(Copy(Bytes.Bytes, 0, Bytes.Size));
                    Painter.Attach(ACanvas.CurrentTarget);
                    Painter.DrawPicture(Picture, AAt.Left, AAt.Top, AAt.Width, AAt.Height);
                    Painter.Detach;
                  finally
                    Painter.Free;
                    Picture.Free;
                    Bytes.Free;
                  end;
                end;
              end;
            finally
              Source.Free;
            end;
          end;
        prImage:
          begin
            var Image := ACanvas.CreateImage(AWidth, AHeight, PByte(APoints), AWidth * 4, scpfPBgra32);
            ACanvas.DrawImage(Image, TRectF.Create(AAt), 1, ASmooth);
            ACanvas.ReleaseImage(Image);
          end;
        prPixels:
          ACanvas.DrawPixels(TRectF.Create(AAt), TArray<TColorArgb>(APoints), AWidth, AHeight, ASmooth);
        prBuffer:
          begin
            var Buffer := TPixelBuffer.Create;
            try
              Buffer.CopyFrom(PByte(APoints), AWidth * 4, AWidth, AHeight);
              ACanvas.DrawBuffer(Buffer, AAt, True, ASmooth);
            finally
              Buffer.Free;
            end;
          end;
        prDeviceBitmap:
          ACanvas.DrawBitmap(ACanvas.CreateBitmapFromBuffer(PCardinal(APoints), AWidth, AHeight), AAt, 1,
            if ASmooth then bqLinear else bqNearest);
      end;
    end);
end;

function TDownscaleTests.Plain(const APoints: TArray<Cardinal>; AWidth, AHeight: Integer; const AAt: TRect;
  ASmooth: Boolean): TBitmap;
begin
  Result := Shown(sfMemory,
    procedure(ACanvas: TD2DCanvas)
    begin
      var Bitmap := ACanvas.CreateBitmapFromBuffer(PCardinal(APoints), AWidth, AHeight);
      var Place: TD2D1RectF;
      Place.left := AAt.Left;
      Place.top := AAt.Top;
      Place.right := AAt.Right;
      Place.bottom := AAt.Bottom;
      ACanvas.CurrentTarget.DrawBitmap(Bitmap, @Place, 1,
        if ASmooth then D2D1_BITMAP_INTERPOLATION_MODE_LINEAR else D2D1_BITMAP_INTERPOLATION_MODE_NEAREST_NEIGHBOR, nil);
    end);
end;

{ one white point in three, the one a linear sample at a sixth of the size never reads: a third of white is the grey }
function TDownscaleTests.Stripes(AWidth, AHeight: Integer; ADown: Boolean): TArray<Cardinal>;
begin
  SetLength(Result, AWidth * AHeight);
  for var Y := 0 to AHeight - 1 do
    for var X := 0 to AWidth - 1 do
      Result[Y * AWidth + X] := if (if ADown then Y else X) mod 3 = 1 then $FFFFFFFF else $FF000000;
end;

procedure TDownscaleTests.CheckEven(AShown: TBitmap; const AArea: TRect; AWanted, AWithin: Integer; const AWhat: string);
begin
  for var Y := AArea.Top to AArea.Bottom - 1 do
    for var X := AArea.Left to AArea.Right - 1 do
    begin
      var Seen := GetGValue(ColorToRGB(AShown.Canvas.Pixels[X, Y]));
      if Abs(Seen - AWanted) > AWithin then
        Fail(Format('%s: %d at %d,%d, wanted %d', [AWhat, Seen, X, Y, AWanted]));
    end;
end;

procedure TDownscaleTests.Stripes_BecomeAnEvenGrey;
begin
  for var Road := Low(TPictureRoad) to High(TPictureRoad) do
    for var Down := False to True do
    begin
      var Picture := Drawn(Stripes(240, 240, Down), 240, 240, Bounds(10, 10, 40, 40), Road);
      try
        CheckEven(Picture, Bounds(12, 12, 36, 36), Grey, Within, RoadNames[Road] + ' to a sixth');
      finally
        Picture.Free;
      end;
    end;
end;

procedure TDownscaleTests.Stripes_OnEveryKindOfSurface;
begin
  for var Surface := Low(TSurface) to High(TSurface) do
    for var Road := Low(TPictureRoad) to High(TPictureRoad) do
    begin
      { a DC's own drawing brings the whole surface with it: the area alone is looked at }
      var Picture := Drawn(Stripes(240, 240), 240, 240, Bounds(10, 10, 40, 40), Road, Surface);
      try
        CheckEven(Picture, Bounds(12, 12, 36, 36), Grey, Within, SurfaceNames[Surface] + ', ' + RoadNames[Road]);
      finally
        Picture.Free;
      end;
    end;
end;

{ a wide picture pressed together: its height stays }
procedure TDownscaleTests.OneWayOnly_IsEvenToo;
begin
  for var Road := Low(TPictureRoad) to High(TPictureRoad) do
  begin
    var Picture := Drawn(Stripes(240, 40), 240, 40, Bounds(10, 10, 40, 40), Road);
    try
      CheckEven(Picture, Bounds(12, 12, 36, 36), Grey, Within, RoadNames[Road]);
    finally
      Picture.Free;
    end;
  end;
end;

{ the size on the surface is what counts, not the one asked for }
procedure TDownscaleTests.ZoomedOut_CountsAsSmaller;
begin
  var Points := Stripes(240, 240);
  var Picture := Shown(sfMemory,
    procedure(ACanvas: TD2DCanvas)
    begin
      var Zoom := TD2D1Matrix3x2F.Scale(1 / 6, 1 / 6, D2D1PointF(0, 0));
      ACanvas.CurrentTarget.SetTransform(Zoom);
      ACanvas.DrawPixels(TRectF.Create(60, 60, 300, 300), TArray<TColorArgb>(Points), 240, 240, True);
      ACanvas.CurrentTarget.SetTransform(TD2D1Matrix3x2F.Identity);
    end);
  try
    CheckEven(Picture, Bounds(12, 12, 36, 36), Grey, Within, 'drawn through a transform');
  finally
    Picture.Free;
  end;
end;

{ red in the left half, nothing in the right one: on white the edge is pink, never darker than red is }
procedure TDownscaleTests.ClearEdge_HasNoDarkRim;
begin
  var Points: TArray<Cardinal>;
  SetLength(Points, 250 * 250);
  for var Y := 0 to 249 do
    for var X := 0 to 249 do
      if X < 128 then
        Points[Y * 250 + X] := $FFFF0000;
  for var Road in [prBitmapAlpha, prImage, prPixels, prBuffer, prDeviceBitmap] do
  begin
    var Picture := Drawn(Points, 250, 250, Bounds(10, 10, 40, 40), Road);
    try
      var Between := 0;
      for var X := 8 to 53 do
      begin
        var Seen := ColorToRGB(Picture.Canvas.Pixels[X, 30]);
        if GetRValue(Seen) < 250 then
          Fail(Format('%s: dark at %d (%s)', [RoadNames[Road], X, ColorToString(Seen)]));
        if (GetGValue(Seen) > 20) and (GetGValue(Seen) < 235) then
          Inc(Between);
      end;
      Chk.IsTrue(Between >= 1, RoadNames[Road] + ': a soft edge');
    finally
      Picture.Free;
    end;
  end;
end;

procedure CheckPicture(AExpected, AActual: TBitmap; const AWhat: string);
begin
  for var Y := 0 to Side - 1 do
    if not CompareMem(AExpected.ScanLine[Y], AActual.ScanLine[Y], Side * 4) then
      raise EAssertionFailedError.Create(AWhat + ': another picture, line ' + IntToStr(Y));
end;

function Pattern(AWidth, AHeight: Integer): TArray<Cardinal>;
begin
  SetLength(Result, AWidth * AHeight);
  for var Y := 0 to AHeight - 1 do
    for var X := 0 to AWidth - 1 do
      Result[Y * AWidth + X] := $FF000000 or Cardinal((X * 37 + Y * 11) and $FF) shl 16 or
        Cardinal((X * Y) and $FF) shl 8 or Cardinal((Y * 53) and $FF);
end;

procedure TDownscaleTests.NotFarSmaller_IsWhatItWas;
begin
  var Points := Pattern(60, 60);
  for var Size in [30, 41, 60, 97, 140] do
  begin
    var Wanted := Plain(Points, 60, 60, Bounds(5, 5, Size, Size), True);
    try
      for var Road := Low(TPictureRoad) to High(TPictureRoad) do
      begin
        var Picture := Drawn(Points, 60, 60, Bounds(5, 5, Size, Size), Road);
        try
          CheckPicture(Wanted, Picture, Format('%s, 60 to %d', [RoadNames[Road], Size]));
        finally
          Picture.Free;
        end;
      end;
    finally
      Wanted.Free;
    end;
  end;
end;

procedure TDownscaleTests.NotSmooth_IsWhatItWas;
begin
  var Points := Pattern(120, 120);
  var Wanted := Plain(Points, 120, 120, Bounds(5, 5, 20, 20), False);
  try
    { DrawPicture is always smooth }
    for var Road := Low(TPictureRoad) to prDeviceBitmap do
    begin
      var Picture := Drawn(Points, 120, 120, Bounds(5, 5, 20, 20), Road, sfMemory, False);
      try
        CheckPicture(Wanted, Picture, RoadNames[Road]);
      finally
        Picture.Free;
      end;
    end;
  finally
    Wanted.Free;
  end;
end;

{ one handle drawn small, smaller, large, off screen and small again: each time what a fresh one shows }
procedure TDownscaleTests.Image_KeptUntilItsSizeOrTargetChanges;
begin
  var Points := Stripes(240, 240);
  var Picture := Shown(sfDC,
    procedure(ACanvas: TD2DCanvas)
    begin
      var Image := ACanvas.CreateImage(240, 240, PByte(Points), 240 * 4, scpfPBgra32);
      ACanvas.DrawImage(Image, TRectF.Create(0, 0, 40, 40));
      ACanvas.DrawImage(Image, TRectF.Create(0, 40, 20, 60));
      ACanvas.DrawImage(Image, TRectF.Create(0, 60, 40, 100));
      Chk.IsTrue(ACanvas.BeginOffscreen(40, 40), 'off screen');
      ACanvas.DrawImage(Image, TRectF.Create(0, 0, 40, 40));
      var Made := ACanvas.EndOffscreen;
      ACanvas.DrawBitmap(Made, Rect(40, 0, 80, 40), 1, bqNearest);
      ACanvas.DrawImage(Image, TRectF.Create(40, 60, 80, 100));
      ACanvas.ReleaseImage(Image);
      { a released handle draws nothing, and the next one is not its picture }
      ACanvas.DrawImage(Image, TRectF.Create(100, 0, 140, 40));
      var Black: TArray<Cardinal>;
      SetLength(Black, 240 * 240);
      for var I := 0 to High(Black) do
        Black[I] := $FF000000;
      var Other := ACanvas.CreateImage(240, 240, PByte(Black), 240 * 4, scpfPBgra32);
      ACanvas.DrawImage(Other, TRectF.Create(100, 60, 140, 100));
      ACanvas.ReleaseImage(Other);
    end);
  try
    CheckEven(Picture, Rect(2, 2, 38, 38), Grey, Within, 'first');
    CheckEven(Picture, Rect(2, 42, 18, 58), Grey, Within, 'smaller');
    CheckEven(Picture, Rect(2, 62, 38, 98), Grey, Within, 'the first size again');
    CheckEven(Picture, Rect(42, 2, 78, 38), Grey, Within, 'off screen');
    CheckEven(Picture, Rect(42, 62, 78, 98), Grey, Within, 'back on the first target');
    CheckEven(Picture, Rect(100, 0, 140, 40), 255, 0, 'released');
    CheckEven(Picture, Rect(102, 62, 138, 98), 0, 0, 'another picture');
  finally
    Picture.Free;
  end;
end;

{ nothing tells that a bitmap was painted on: the next drawing must show it }
procedure TDownscaleTests.Bitmap_DrawnAnewWhenItChanged;
begin
  var Source := AsBitmap(Stripes(240, 240), 240, 240);
  try
    var Picture := Shown(sfDC,
      procedure(ACanvas: TD2DCanvas)
      begin
        ACanvas.DrawBitmap(Source, Rect(0, 0, 40, 40));
        Source.Canvas.Brush.Color := clBlack;
        Source.Canvas.FillRect(Rect(0, 0, 240, 240));
        ACanvas.DrawBitmap(Source, Rect(0, 60, 40, 100));
      end);
    try
      CheckEven(Picture, Rect(2, 2, 38, 38), Grey, Within, 'as it was');
      CheckEven(Picture, Rect(2, 62, 38, 98), 0, 0, 'painted black');
    finally
      Picture.Free;
    end;
  finally
    Source.Free;
  end;
end;

type
  { a page with a picture at a sixth of its size, by a bitmap and by a handle }
  TPicturePage = class(TInterfacedObject, IPrintable)
    function PreparePrint(const APage: TPrintPageInfo): Integer;
    procedure PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
  end;

function TPicturePage.PreparePrint(const APage: TPrintPageInfo): Integer;
begin
  Result := 1;
end;

procedure TPicturePage.PrintPage(ACanvas: TCanvasBase; const APage: TPrintPageInfo);
begin
  var Points := Pattern(246, 246);
  var Source := AsBitmap(Points, 246, 246);
  try
    ACanvas.DrawBitmap(Source, Rect(100, 100, 141, 141));
  finally
    Source.Free;
  end;
  for var I := 0 to High(Points) do
    Points[I] := Points[I] xor $00FFFFFF;
  var Image := ACanvas.CreateImage(246, 246, PByte(Points), 246 * 4, scpfPBgra32);
  ACanvas.DrawImage(Image, TRectF.Create(200, 100, 241, 141));
  ACanvas.ReleaseImage(Image);
end;

{ paper has more dots than the page's units: the file gets the picture as it is }
procedure TDownscaleTests.Pdf_KeepsEveryPoint;
begin
  var Page: IPrintable := TPicturePage.Create;
  var Written := TBytesStream.Create;
  try
    TPrintPdf.SaveToStream(Page, Written, TPrintOptions.Default, TPrintPdfSettings.Default);
    var Latin: AnsiString;
    SetString(Latin, PAnsiChar(Written.Bytes), Written.Size);
    var Found := 0;
    var From := Pos(AnsiString('/Width 246'), Latin);
    while From > 0 do
    begin
      Inc(Found);
      From := Pos(AnsiString('/Width 246'), Latin, From + 1);
    end;
    Chk.AreEqual(2, Found, 'both pictures at their own size');
  finally
    Written.Free;
  end;
end;

initialization
  RegisterTest(TDownscaleTests);

end.
