unit Vcl.CanvasFrame;

{ GDI on the frame: what a control's Canvas draws on.

  The controls have no window of their own; the form paints one Direct2D frame. TControlGround stands behind a control's
  Canvas (TCanvas.Ground) and is asked before the canvas draws or gives its Handle out:

  - while the control paints, the canvas's device context gets a bitmap that begins as what the frame shows there (what
    is under the control, and what its Paint has drawn so far). What GDI changed in it goes back onto the frame - those
    pixels only - before Direct2D draws again and when Paint ends. So the two mix in the order they are written, GDI
    reads what is under it (an inverting PatBlt, ClearType's edges), and what is not drawn on stays see-through.
  - outside the painting the bitmap begins as what the window shows, and what is drawn stays over the control until the
    control is painted anew (Invalidate), as on a Delphi control's window.

  A canvas that is not used costs a paint a few assignments: nothing is made, nothing read from the frame.

  Reading waits for the graphics card, however little is read. Of the time a control with a Canvas took, that was the most
  part. So the first control read for reads for its siblings too: those whose Canvas began with the frame as it was the
  last time (and those of its class that were not painted yet). The next one takes its ground from that, if nothing has
  drawn there since: Vcl.CanvasWalk tells of every control that drew, and whether the control itself has. A control that
  draws with Direct2D first, or inside a layer, reads for itself.

  The frame is read with ID2D1Bitmap.CopyFromBitmap from the device context's target into a bitmap the processor can map,
  after a Flush. ID2D1GdiInteropRenderTarget.GetDC would give a device context straight away, but Direct2D may not draw on
  the target until ReleaseDC (every Direct2D call would have to know), it takes a target made GDI compatible, copies the
  whole window each time, and measured several times slower for a small control. ID2D1Bitmap.CopyFromRenderTarget fails
  while a clip or a layer is open: a control always paints inside a clip. }

interface

uses
  Winapi.Windows, SysUtils, Classes, Types, Math,
  Win32.Graphics.Direct2D.Common, Win32.Graphics.Direct2D, Win32.Graphics.Dxgi.Common,
  Vcl.Graphics, Vcl.CanvasWalk, Vcl.Base.Controls;

type
  { where a control's own coordinates are on a target, in the target's pixels }
  TFramePlace = record
    ScaleX, ScaleY: Single;
    Left, Top: Single;
    Width, Height: Single;
    TargetWidth, TargetHeight: Integer;
  end;

  { the bitmap a canvas draws on, pixel for pixel with the frame }
  TFramePicture = class
  private
    FDC: HDC;
    FSavedState: Integer;
    { the ground's FUntouched before this picture }
    FBelow: Integer;
    FBitmap: HBITMAP;
    FBits: PCardinal;
    FWidth, FHeight: Integer;
    { the target's pixel the bitmap's first one is }
    FLeft, FTop: Integer;
    { the bitmap's part that is on the target }
    FVisible: TRect;
    FPlace: TFramePlace;
    { the frame it was made in, if the bitmap is for another control after this one; 0: it is not }
    FPooledIn: Integer;
    { an overlay: the bitmap as it began }
    FBefore: TArray<Cardinal>;
    { a bitmap of FWidth x FHeight }
    function TakeBitmap: Boolean;
    { a part of what AMapped is the first pixel of, APitch bytes a line }
    procedure TakePixels(AMapped: PByte; APitch: Integer; AHasAlpha: Boolean);
  public
    { nil: nothing of the control is on the target. APooled: it goes before the frame is done }
    class function Make(ADC: HDC; const APlace: TFramePlace; APooled: Boolean): TFramePicture;
    destructor Destroy; override;
    { what ATarget shows there into the bitmap }
    procedure TakeFrame(const ATarget: ID2D1RenderTarget);
    { the same from what is kept of the frame; False: that part is not, or was drawn on since }
    function TakeKept: Boolean;
    { AArea of ATarget is read and kept }
    class procedure Keep(const ATarget: ID2D1RenderTarget; const AArea: TRect);
    { where the bitmap's visible part is on the target }
    function VisibleArea: TRect;
    { what was drawn since onto ATarget }
    procedure PutDrawn(const ATarget: ID2D1RenderTarget; AOpacity: Single);
    { the bitmap is an overlay from now on }
    procedure KeepBefore;
    { the control is as large on a target as when the bitmap was made }
    function Fits(const APlace: TFramePlace): Boolean;
    { what differs from the beginning onto ATarget, the control being at APlace. False: nothing does }
    function PutOver(const ATarget: ID2D1RenderTarget; const APlace: TFramePlace): Boolean;
  end;

  { one control's painting, for the length of it }
  TPaintingFrame = record
    Target: ID2D1RenderTarget;
    Transform: D2D_MATRIX_3X2_F;
    Width, Height: Single;
    Opacity: Single;
    Picture: TFramePicture;
    { Picture has what the frame shows: the canvas may draw }
    Ready: Boolean;
  end;

  TControlGround = class(TCanvasGround)
  private
    FControl: Vcl.Base.Controls.TControl;
    { the canvas whose objects the device context has: the control's Canvas or one that joined }
    FUser: Vcl.Graphics.TCanvas;
    FJoined: TList;
    FDC: HDC;
    FFrame: TPaintingFrame;
    FOverlay: TFramePicture;
    FOverlayAsked: Boolean;
    { the control was invalidated: its next painting takes the overlay off }
    FStale: Boolean;
    { its last painting began on the frame as it was: the next one probably does too }
    FReadsFrame: Boolean;
    { the frame of that painting; 0: never painted }
    FPaintedIn: Integer;
    { the state of the device context that a program has not touched, as SaveDC numbers it }
    FUntouched: Integer;
    { the next of the grounds whose picture is ahead of the frame }
    FNextReady: TControlGround;
    { ACanvas is on this device context }
    function Holds(ACanvas: Vcl.Graphics.TCanvas): Boolean;
    procedure ReleaseUser;
    function MakePicture(ACanvas: Vcl.Graphics.TCanvas; const APlace: TFramePlace; APooled: Boolean): TFramePicture;
    { FFrame.Picture begins as what the frame shows }
    procedure ReadFrame;
    { what is worth reading with AOwn: the places of the siblings that will read next }
    function AreaToKeep(const AOwn: TRect): TRect;
    procedure FreePicture(var APicture: TFramePicture);
    function OnWindow: Boolean;
    procedure PrepareOverlay(ACanvas: Vcl.Graphics.TCanvas);
    procedure DropOverlay;
    procedure Settle;
    procedure ShowOverlay;
  protected
    procedure Prepare(ACanvas: Vcl.Graphics.TCanvas); override;
    procedure Take(ACanvas: Vcl.Graphics.TCanvas); override;
    procedure Renew(ACanvas: Vcl.Graphics.TCanvas); override;
  public
    { ADC: the device context of the control's Canvas }
    constructor Create(AControl: Vcl.Base.Controls.TControl; ADC: HDC);
    destructor Destroy; override;
    { the device context of the control's Canvas }
    property Context: HDC read FDC;
    { another canvas of the same control (TControlCanvas): on the same device context, from now on or no longer }
    procedure Join(ACanvas: Vcl.Graphics.TCanvas);
    procedure Leave(ACanvas: Vcl.Graphics.TCanvas);
    { around a painting of the control; ATransform places its top left. AOuter keeps a painting this one is inside of }
    procedure BeginFrame(const ATarget: ID2D1RenderTarget; const ATransform: D2D_MATRIX_3X2_F;
      AWidth, AHeight, AOpacity: Single; out AOuter: TPaintingFrame);
    procedure EndFrame(const AOuter: TPaintingFrame);
    procedure Invalidated;
  end;

var
  { how many controls show something drawn on their Canvas outside Paint }
  CanvasOverlays: Integer = 0;
  { how often a frame was read (a test counts them) }
  FrameReadings: Integer = 0;
  { the ground of a control's Canvas, nil if it was not asked for yet (Vcl.WinControls) }
  ControlCanvasGround: function(AControl: Vcl.Base.Controls.TControl): TControlGround = nil;

implementation

const
  { The alpha of a pixel nothing was drawn on. GDI writes 0 there, a bitmap with alpha its own, mostly 255; the color
    alone does not tell: in a layer black is drawn on nothing, which reads as black too. }
  UntouchedAlpha = Cardinal($01000000);
  ColorBits = Cardinal($00FFFFFF);
  OpaqueAlpha = Cardinal($FF000000);
  { a control larger than this whose beginning is scrolled away gets a bitmap of the visible part alone; the device
    context's origin is moved then }
  LargestWhole = 16 * 1024 * 1024;
  { a place that is a whole pixel but for rounding }
  Slack = 0.002;
  { reading as many more pixels takes about as long as reading once more (0.15 ms; about 1 ns a pixel) }
  PixelsForAReading = 100000;
  { drawn on more places than these, what is kept is read anew }
  MostDrawnPlaces = 256;

type
  TGroundCanvas = class(Vcl.Graphics.TCanvas);

  { a bitmap the processor can read, for one area after another }
  TReadable = record
    Bitmap: ID2D1Bitmap1;
    Width, Height: Integer;
    { what was read last }
    Pixels: PByte;
    Pitch: Integer;
    HasAlpha: Boolean;
    function Read(const ATarget: ID2D1RenderTarget; const AArea: TRect): Boolean;
    procedure Release;
  end;

  TPooledBitmap = record
    Bitmap: HBITMAP;
    Bits: PCardinal;
    Width, Height: Integer;
  end;

var
  { all for the frame being painted (FrameWalked) alone, by the thread that paints it }
  KeptFrame: TReadable;
  KeptArea: TRect;
  DrawnPlaces: array[0..MostDrawnPlaces - 1] of TRect;
  DrawnCount: Integer;
  { for what is read of one control }
  OwnFrame: TReadable;
  FreeBitmaps: array[0..7] of TPooledBitmap;
  FreeCount: Integer;

threadvar
  FirstReady: TControlGround;

procedure SettleFrames(ATarget: Pointer);
begin
  var Ground := FirstReady;
  while Assigned(Ground) do
  begin
    var Following := Ground.FNextReady;
    if Pointer(Ground.FFrame.Target) = ATarget then
      Ground.Settle;
    Ground := Following;
  end;
end;

function PlaceOn(const ATarget: ID2D1RenderTarget; const ATransform: D2D_MATRIX_3X2_F; AWidth, AHeight: Single): TFramePlace;
begin
  var DpiX, DpiY: Single;
  ATarget.GetDpi(DpiX, DpiY);
  var Size: D2D_SIZE_U;
  ATarget.GetPixelSize(Size);
  Result.ScaleX := ATransform.m11 * DpiX / 96;
  Result.ScaleY := ATransform.m22 * DpiY / 96;
  Result.Left := ATransform.dx * DpiX / 96;
  Result.Top := ATransform.dy * DpiY / 96;
  Result.Width := AWidth * Result.ScaleX;
  Result.Height := AHeight * Result.ScaleY;
  Result.TargetWidth := Size.width;
  Result.TargetHeight := Size.height;
end;

{ the pixels a control at APlace can be on }
function AreaOf(const APlace: TFramePlace): TRect;
begin
  Result.Left := Max(Floor(APlace.Left + Slack), 0);
  Result.Top := Max(Floor(APlace.Top + Slack), 0);
  Result.Right := Min(Ceil(APlace.Left + APlace.Width - Slack), APlace.TargetWidth);
  Result.Bottom := Min(Ceil(APlace.Top + APlace.Height - Slack), APlace.TargetHeight);
end;

{ ---- what is kept of the frame ---- }

procedure Forget;
begin
  FrameKept := False;
  DrawnCount := 0;
end;

procedure EndWalk;
begin
  Forget;
  KeptFrame.Release;
  OwnFrame.Release;
  while FreeCount > 0 do
  begin
    Dec(FreeCount);
    DeleteObject(FreeBitmaps[FreeCount].Bitmap);
  end;
end;

procedure TellDrawn(const ATarget: IUnknown; AOriginX, AOriginY, AWidth, AHeight: Single);
begin
  if Pointer(ATarget) <> FrameWalked then
    Exit;
  var Target := ID2D1RenderTarget(Pointer(ATarget));
  var Transform: D2D_MATRIX_3X2_F;
  Target.GetTransform(Transform);
  Transform.dx := Transform.dx + AOriginX * Transform.m11;
  Transform.dy := Transform.dy + AOriginY * Transform.m22;
  var Area := AreaOf(PlaceOn(Target, Transform, AWidth, AHeight));
  if not Area.IntersectsWith(KeptArea) then
    Exit;
  if DrawnCount = MostDrawnPlaces then
  begin
    Forget;
    Exit;
  end;
  DrawnPlaces[DrawnCount] := Area;
  Inc(DrawnCount);
end;

{ ---- TReadable ---- }

procedure TReadable.Release;
begin
  if Assigned(Pixels) then
    Bitmap.Unmap;
  Pixels := nil;
  Bitmap := nil;
  Width := 0;
  Height := 0;
end;

function TReadable.Read(const ATarget: ID2D1RenderTarget; const AArea: TRect): Boolean;
begin
  Result := False;
  if Assigned(Pixels) then
  begin
    Bitmap.Unmap;
    Pixels := nil;
  end;
  var Context: ID2D1DeviceContext;
  if not Supports(ATarget, ID2D1DeviceContext, Context) then
    Exit;
  var Image: ID2D1Image := nil;
  Context.GetTarget(Image);
  var Source: ID2D1Bitmap;
  { a command list (printing) has no pixels }
  if (Image = nil) or not Supports(Image, ID2D1Bitmap, Source) then
    Exit;

  var Properties := Default(D2D1_BITMAP_PROPERTIES1);
  { the target's: a copy converts nothing }
  Source.GetPixelFormat(Properties.pixelFormat);
  if Properties.pixelFormat.format <> DXGI_FORMAT_B8G8R8A8_UNORM then
    Exit;
  { a target that ignores alpha leaves anything there, but in a layer it is what is covered }
  HasAlpha := (Properties.pixelFormat.alphaMode <> D2D1_ALPHA_MODE_IGNORE) or (LayersOpen > 0);
  if (Bitmap = nil) or (Width < AArea.Width) or (Height < AArea.Height) then
  begin
    Bitmap := nil;
    Width := Max(Width, AArea.Width);
    Height := Max(Height, AArea.Height);
    Properties.dpiX := 96;
    Properties.dpiY := 96;
    Properties.bitmapOptions := D2D1_BITMAP_OPTIONS(Cardinal(D2D1_BITMAP_OPTIONS_CPU_READ) or
      Cardinal(D2D1_BITMAP_OPTIONS_CANNOT_DRAW));
    var Size: D2D_SIZE_U;
    Size.width := Width;
    Size.height := Height;
    if Failed(Context.CreateBitmap(Size, nil, 0, Properties, Bitmap)) then
    begin
      Bitmap := nil;
      Width := 0;
      Height := 0;
      Exit;
    end;
  end;

  { in a layer the copy is of what the layer has - once that is drawn }
  Context.Flush;
  var Destination := Default(D2D_POINT_2U);
  var Part: D2D_RECT_U;
  Part.left := AArea.Left;
  Part.top := AArea.Top;
  Part.right := AArea.Right;
  Part.bottom := AArea.Bottom;
  if Failed(Bitmap.CopyFromBitmap(@Destination, Source, @Part)) then
    Exit;
  var Mapped: D2D1_MAPPED_RECT;
  if Failed(Bitmap.Map(D2D1_MAP_OPTIONS_READ, Mapped)) then
    Exit;
  Pixels := PByte(Mapped.bits);
  Pitch := Mapped.pitch;
  Inc(FrameReadings);
  Result := True;
end;

{ ---- TFramePicture ---- }

function TFramePicture.TakeBitmap: Boolean;
begin
  { one whose edges are outside the target begins black there }
  if (FPooledIn <> 0) and (FVisible.Width = FWidth) and (FVisible.Height = FHeight) then
    for var I := FreeCount - 1 downto 0 do
      if (FreeBitmaps[I].Width = FWidth) and (FreeBitmaps[I].Height = FHeight) then
      begin
        FBitmap := FreeBitmaps[I].Bitmap;
        FBits := FreeBitmaps[I].Bits;
        Dec(FreeCount);
        FreeBitmaps[I] := FreeBitmaps[FreeCount];
        Exit(True);
      end;

  var Info := Default(TBitmapInfo);
  Info.bmiHeader.biSize := SizeOf(Info.bmiHeader);
  Info.bmiHeader.biWidth := FWidth;
  Info.bmiHeader.biHeight := -FHeight;
  Info.bmiHeader.biPlanes := 1;
  Info.bmiHeader.biBitCount := 32;
  Info.bmiHeader.biCompression := BI_RGB;
  var Pixels: Pointer := nil;
  FBitmap := CreateDIBSection(0, Info, DIB_RGB_COLORS, Pixels, 0, 0);
  FBits := Pixels;
  Result := FBitmap <> 0;
end;

class function TFramePicture.Make(ADC: HDC; const APlace: TFramePlace; APooled: Boolean): TFramePicture;
begin
  Result := nil;
  if (APlace.ScaleX <= 0) or (APlace.ScaleY <= 0) or (APlace.Width <= 0) or (APlace.Height <= 0) then
    Exit;
  var Left := Floor(APlace.Left + Slack);
  var Top := Floor(APlace.Top + Slack);
  { not past the target: nothing is shown there }
  var Right := Min(Ceil(APlace.Left + APlace.Width - Slack), APlace.TargetWidth);
  var Bottom := Min(Ceil(APlace.Top + APlace.Height - Slack), APlace.TargetHeight);
  if (Right <= Max(Left, 0)) or (Bottom <= Max(Top, 0)) then
    Exit;
  if Int64(Right - Left) * (Bottom - Top) > LargestWhole then
  begin
    Left := Max(Left, 0);
    Top := Max(Top, 0);
  end;

  Result := TFramePicture.Create;
  Result.FPooledIn := if APooled then FrameWalk else 0;
  Result.FWidth := Right - Left;
  Result.FHeight := Bottom - Top;
  Result.FLeft := Left;
  Result.FTop := Top;
  Result.FVisible := Rect(Max(0, -Left), Max(0, -Top), Right - Left, Bottom - Top);
  Result.FPlace := APlace;
  if not Result.TakeBitmap then
  begin
    FreeAndNil(Result);
    Exit;
  end;

  Result.FDC := ADC;
  Result.FSavedState := SaveDC(ADC);
  SelectObject(ADC, Result.FBitmap);
  var MoveX := APlace.Left - Left;
  var MoveY := APlace.Top - Top;
  if (Abs(APlace.ScaleX - 1) > 0.0001) or (Abs(APlace.ScaleY - 1) > 0.0001) or (Abs(MoveX) >= 1) or (Abs(MoveY) >= 1) then
  begin
    { the control's units, as its Direct2D drawing has them }
    SetGraphicsMode(ADC, GM_ADVANCED);
    var Transform := Default(XFORM);
    Transform.eM11 := APlace.ScaleX;
    Transform.eM22 := APlace.ScaleY;
    Transform.eDx := MoveX;
    Transform.eDy := MoveY;
    SetWorldTransform(ADC, Transform);
  end;
end;

destructor TFramePicture.Destroy;
begin
  if FBitmap <> 0 then
  begin
    RestoreDC(FDC, FSavedState);
    if (FPooledIn <> 0) and (FPooledIn = FrameWalk) and (FreeCount < Length(FreeBitmaps)) then
    begin
      FreeBitmaps[FreeCount].Bitmap := FBitmap;
      FreeBitmaps[FreeCount].Bits := FBits;
      FreeBitmaps[FreeCount].Width := FWidth;
      FreeBitmaps[FreeCount].Height := FHeight;
      Inc(FreeCount);
    end
    else
      DeleteObject(FBitmap);
  end;
  inherited Destroy;
end;

function TFramePicture.VisibleArea: TRect;
begin
  Result := FVisible;
  OffsetRect(Result, FLeft, FTop);
end;

procedure TFramePicture.TakePixels(AMapped: PByte; APitch: Integer; AHasAlpha: Boolean);
begin
  GdiFlush;
  for var I := 0 to FVisible.Height - 1 do
  begin
    var From := PCardinal(AMapped + NativeInt(I) * APitch);
    var Into := FBits + (FVisible.Top + I) * FWidth + FVisible.Left;
    if AHasAlpha then
      for var J := 1 to FVisible.Width do
      begin
        var Pixel := From^;
        if Pixel < OpaqueAlpha then
        begin
          { nothing or half of something there: on white }
          var Missing := 255 - Pixel shr 24;
          if ((Pixel shr 16) and $FF + Missing <= 255) and ((Pixel shr 8) and $FF + Missing <= 255) and
            (Pixel and $FF + Missing <= 255) then
            Inc(Pixel, Missing shl 16 or Missing shl 8 or Missing);
        end;
        Into^ := Pixel and ColorBits or UntouchedAlpha;
        Inc(From);
        Inc(Into);
      end
    else
      for var J := 1 to FVisible.Width do
      begin
        Into^ := From^ and ColorBits or UntouchedAlpha;
        Inc(From);
        Inc(Into);
      end;
  end;
end;

class procedure TFramePicture.Keep(const ATarget: ID2D1RenderTarget; const AArea: TRect);
begin
  Forget;
  if not KeptFrame.Read(ATarget, AArea) then
    Exit;
  KeptArea := AArea;
  FrameKept := True;
end;

function TFramePicture.TakeKept: Boolean;
begin
  Result := False;
  var Area := VisibleArea;
  if not FrameKept or (Area.Left < KeptArea.Left) or (Area.Top < KeptArea.Top) or (Area.Right > KeptArea.Right) or
    (Area.Bottom > KeptArea.Bottom) then
    Exit;
  for var I := 0 to DrawnCount - 1 do
    if DrawnPlaces[I].IntersectsWith(Area) then
      Exit;
  TakePixels(KeptFrame.Pixels + NativeInt(Area.Top - KeptArea.Top) * KeptFrame.Pitch + (Area.Left - KeptArea.Left) * 4,
    KeptFrame.Pitch, KeptFrame.HasAlpha);
  Result := True;
end;

procedure TFramePicture.TakeFrame(const ATarget: ID2D1RenderTarget);
begin
  { outside a frame nothing would let go of OwnFrame }
  var Alone := Default(TReadable);
  var Reader: ^TReadable := if Pointer(ATarget) = FrameWalked then @OwnFrame else @Alone;
  if Reader^.Read(ATarget, VisibleArea) then
    TakePixels(Reader^.Pixels, Reader^.Pitch, Reader^.HasAlpha)
  else
  begin
    GdiFlush;
    for var I := FVisible.Top to FVisible.Bottom - 1 do
      FillDWord((FBits + I * FWidth + FVisible.Left)^, FVisible.Width, ColorBits or UntouchedAlpha);
  end;
  Alone.Release;
end;

{ AWidth x AHeight pixels at the target's pixel ALeft, ATop, whatever the transform }
procedure PutPixels(const ATarget: ID2D1RenderTarget; const APixels: TArray<Cardinal>; ALeft, ATop, AWidth, AHeight: Integer;
  AOpacity: Single);
begin
  var DpiX, DpiY: Single;
  ATarget.GetDpi(DpiX, DpiY);
  var Properties := Default(D2D1_BITMAP_PROPERTIES);
  Properties.pixelFormat.format := DXGI_FORMAT_B8G8R8A8_UNORM;
  Properties.pixelFormat.alphaMode := D2D1_ALPHA_MODE_PREMULTIPLIED;
  Properties.dpiX := DpiX;
  Properties.dpiY := DpiY;
  var Size: D2D_SIZE_U;
  Size.width := AWidth;
  Size.height := AHeight;
  var Picture: ID2D1Bitmap := nil;
  if Failed(ATarget.CreateBitmap(Size, @APixels[0], AWidth * 4, Properties, Picture)) then
    Exit;

  var Before: D2D_MATRIX_3X2_F;
  ATarget.GetTransform(Before);
  var Unmoved := Default(D2D_MATRIX_3X2_F);
  Unmoved.m11 := 1;
  Unmoved.m22 := 1;
  ATarget.SetTransform(Unmoved);
  var Place: D2D_RECT_F;
  Place.left := ALeft * 96 / DpiX;
  Place.top := ATop * 96 / DpiY;
  Place.right := (ALeft + AWidth) * 96 / DpiX;
  Place.bottom := (ATop + AHeight) * 96 / DpiY;
  FrameTouched := True;
  ATarget.DrawBitmap(Picture, @Place, AOpacity, D2D1_BITMAP_INTERPOLATION_MODE_NEAREST_NEIGHBOR, nil);
  ATarget.SetTransform(Before);
end;

procedure TFramePicture.PutDrawn(const ATarget: ID2D1RenderTarget; AOpacity: Single);
begin
  GdiFlush;
  { the part drawn on }
  var Area := Rect(MaxInt, MaxInt, -1, -1);
  for var I := FVisible.Top to FVisible.Bottom - 1 do
  begin
    var Line := FBits + I * FWidth;
    var First := FVisible.Left;
    while (First < FVisible.Right) and ((Line + First)^ and OpaqueAlpha = UntouchedAlpha) do
      Inc(First);
    if First = FVisible.Right then
      Continue;
    var Last := FVisible.Right - 1;
    while (Line + Last)^ and OpaqueAlpha = UntouchedAlpha do
      Dec(Last);
    Area.Left := Min(Area.Left, First);
    Area.Right := Max(Area.Right, Last + 1);
    Area.Top := Min(Area.Top, I);
    Area.Bottom := I + 1;
  end;
  if Area.Right < 0 then
    Exit;

  { opaque where GDI drew, whatever alpha it left; nothing elsewhere }
  var Pixels: TArray<Cardinal>;
  SetLength(Pixels, Area.Width * Area.Height);
  var Into: PCardinal := @Pixels[0];
  for var I := Area.Top to Area.Bottom - 1 do
  begin
    var From := FBits + I * FWidth + Area.Left;
    for var J := 1 to Area.Width do
    begin
      var Pixel := From^;
      if Pixel and OpaqueAlpha <> UntouchedAlpha then
      begin
        Into^ := Pixel or OpaqueAlpha;
        { shown: what is drawn from now on is told from it }
        From^ := Pixel and ColorBits or UntouchedAlpha;
      end;
      Inc(From);
      Inc(Into);
    end;
  end;
  PutPixels(ATarget, Pixels, FLeft + Area.Left, FTop + Area.Top, Area.Width, Area.Height, AOpacity);
end;

procedure TFramePicture.KeepBefore;
begin
  SetLength(FBefore, FWidth * FHeight);
  Move(FBits^, FBefore[0], Length(FBefore) * SizeOf(Cardinal));
end;

function TFramePicture.Fits(const APlace: TFramePlace): Boolean;
begin
  Result := SameValue(APlace.ScaleX, FPlace.ScaleX, 0.0001) and SameValue(APlace.ScaleY, FPlace.ScaleY, 0.0001) and
    SameValue(APlace.Width, FPlace.Width, 0.01) and SameValue(APlace.Height, FPlace.Height, 0.01);
end;

function TFramePicture.PutOver(const ATarget: ID2D1RenderTarget; const APlace: TFramePlace): Boolean;
begin
  GdiFlush;
  Result := False;
  var Pixels: TArray<Cardinal>;
  SetLength(Pixels, FWidth * FHeight);
  for var I := 0 to High(Pixels) do
  begin
    var Pixel := (FBits + I)^ and ColorBits;
    { by the color: a frame inverted a second time is gone }
    if Pixel <> FBefore[I] and ColorBits then
    begin
      Pixels[I] := Pixel or OpaqueAlpha;
      Result := True;
    end;
  end;
  if Result then
    PutPixels(ATarget, Pixels, FLeft + Floor(APlace.Left + Slack) - Floor(FPlace.Left + Slack),
      FTop + Floor(APlace.Top + Slack) - Floor(FPlace.Top + Slack), FWidth, FHeight, 1);
end;

{ ---- TControlGround ---- }

constructor TControlGround.Create(AControl: Vcl.Base.Controls.TControl; ADC: HDC);
begin
  inherited Create;
  FControl := AControl;
  FDC := ADC;
  FUntouched := SaveDC(ADC);
end;

destructor TControlGround.Destroy;
begin
  DropOverlay;
  while Assigned(FJoined) and (FJoined.Count > 0) do
    Leave(Vcl.Graphics.TCanvas(FJoined.Last));
  FreeAndNil(FJoined);
  inherited Destroy;
end;

procedure TControlGround.Join(ACanvas: Vcl.Graphics.TCanvas);
begin
  if FJoined = nil then
    FJoined := TList.Create;
  FJoined.Add(ACanvas);
  TGroundCanvas(ACanvas).OwnContext := FDC;
  TGroundCanvas(ACanvas).Ground := Self;
end;

procedure TControlGround.Leave(ACanvas: Vcl.Graphics.TCanvas);
begin
  if FUser = ACanvas then
    ReleaseUser;
  TGroundCanvas(ACanvas).Ground := nil;
  { a device context a program gave it stays }
  if Holds(ACanvas) then
    ACanvas.Handle := 0;
  TGroundCanvas(ACanvas).LoseContext;
  if Assigned(FJoined) then
    FJoined.Remove(ACanvas);
end;

function TControlGround.Holds(ACanvas: Vcl.Graphics.TCanvas): Boolean;
begin
  Result := ACanvas.HandleAllocated and (TGroundCanvas(ACanvas).DeviceContext = FDC);
end;

{ its objects off the device context: they are not what a saved state is restored to, and go with one }
procedure TControlGround.ReleaseUser;
begin
  if Assigned(FUser) and Holds(FUser) then
    TGroundCanvas(FUser).ReleaseObjects;
  FUser := nil;
end;

procedure TControlGround.Take(ACanvas: Vcl.Graphics.TCanvas);
begin
  if (FUser = ACanvas) or not Holds(ACanvas) then
    Exit;
  ReleaseUser;
  { what it put there before another one took the device context }
  TGroundCanvas(ACanvas).ReleaseObjects;
  FUser := ACanvas;
end;

procedure TControlGround.Renew(ACanvas: Vcl.Graphics.TCanvas);
begin
  if not Holds(ACanvas) then
    Exit;
  ReleaseUser;
  RestoreDC(FDC, FUntouched);
  FUntouched := SaveDC(FDC);
  MoveToEx(FDC, ACanvas.PenPos.X, ACanvas.PenPos.Y, nil);
end;

function TControlGround.MakePicture(ACanvas: Vcl.Graphics.TCanvas; const APlace: TFramePlace; APooled: Boolean): TFramePicture;
begin
  ReleaseUser;
  Result := TFramePicture.Make(FDC, APlace, APooled);
  if Result = nil then
    Exit;
  Result.FBelow := FUntouched;
  FUntouched := SaveDC(FDC);
  MoveToEx(FDC, ACanvas.PenPos.X, ACanvas.PenPos.Y, nil);
end;

procedure TControlGround.FreePicture(var APicture: TFramePicture);
begin
  ReleaseUser;
  FUntouched := APicture.FBelow;
  FreeAndNil(APicture);
end;

procedure TControlGround.ReadFrame;
begin
  if (Pointer(FFrame.Target) <> FrameWalked) or FrameTouched or (LayersOpen > 0) then
  begin
    FFrame.Picture.TakeFrame(FFrame.Target);
    Exit;
  end;
  FReadsFrame := True;
  if FFrame.Picture.TakeKept then
    Exit;
  TFramePicture.Keep(FFrame.Target, AreaToKeep(FFrame.Picture.VisibleArea));
  if not FFrame.Picture.TakeKept then
    FFrame.Picture.TakeFrame(FFrame.Target);
end;

function TControlGround.AreaToKeep(const AOwn: TRect): TRect;
begin
  Result := AOwn;
  var Parent := FControl.Parent;
  if (Parent = nil) or not Assigned(ControlCanvasGround) then
    Exit;
  var Place := PlaceOn(FFrame.Target, FFrame.Transform, FFrame.Width, FFrame.Height);
  for var I := 0 to Parent.ChildCount - 1 do
  begin
    var Sibling := Parent.Children[I];
    if (Sibling = FControl) or not Sibling.Visible then
      Continue;
    var Ground := ControlCanvasGround(Sibling);
    var ReadsNext := if Assigned(Ground) and (Ground.FPaintedIn <> 0)
      then Ground.FReadsFrame and (Ground.FPaintedIn <> FrameWalk)
      else Sibling.ClassType = FControl.ClassType;
    if not ReadsNext then
      Continue;

    var Its := Place;
    Its.Left := Place.Left + (Sibling.Left - FControl.Left) * Place.ScaleX;
    Its.Top := Place.Top + (Sibling.Top - FControl.Top) * Place.ScaleY;
    Its.Width := Sibling.Width * Place.ScaleX;
    Its.Height := Sibling.Height * Place.ScaleY;
    var Area := AreaOf(Its);
    if Area.IsEmpty then
      Continue;
    var Both := TRect.Union(Result, Area);
    if Int64(Both.Width) * Both.Height - Int64(Result.Width) * Result.Height <= PixelsForAReading then
      Result := Both;
  end;
end;

procedure TControlGround.Prepare(ACanvas: Vcl.Graphics.TCanvas);
begin
  { on a device context someone gave it (a bitmap's, a handler's own buffer): that one is drawn on }
  if not Holds(ACanvas) then
    Exit;
  if FFrame.Target = nil then
  begin
    PrepareOverlay(ACanvas);
    Exit;
  end;
  if FFrame.Ready then
    Exit;
  if FFrame.Picture = nil then
  begin
    FFrame.Picture := MakePicture(ACanvas,
      PlaceOn(FFrame.Target, FFrame.Transform, FFrame.Width, FFrame.Height), Pointer(FFrame.Target) = FrameWalked);
    if FFrame.Picture = nil then
      Exit;
  end
  else
    { what was drawn on a Handle read before Direct2D went on }
    FFrame.Picture.PutDrawn(FFrame.Target, FFrame.Opacity);
  ReadFrame;
  FFrame.Ready := True;
  FNextReady := FirstReady;
  FirstReady := Self;
  AtomicIncrement(CanvasFramesPending);
end;

{ what the picture is ahead of the frame, onto the frame; the canvas asks again before it draws on }
procedure TControlGround.Settle;
begin
  if FFrame.Ready then
  begin
    FFrame.Ready := False;
    AtomicDecrement(CanvasFramesPending);
    if FirstReady = Self then
      FirstReady := FNextReady
    else
    begin
      var Before := FirstReady;
      while Assigned(Before) and (Before.FNextReady <> Self) do
        Before := Before.FNextReady;
      if Assigned(Before) then
        Before.FNextReady := FNextReady;
    end;
    FNextReady := nil;
  end;
  if Assigned(FFrame.Picture) then
    FFrame.Picture.PutDrawn(FFrame.Target, FFrame.Opacity);
end;

function TControlGround.OnWindow: Boolean;
begin
  var Window := FControl.WindowControl;
  Result := Assigned(Window) and Window.PaintsOn(FFrame.Target);
end;

procedure TControlGround.BeginFrame(const ATarget: ID2D1RenderTarget; const ATransform: D2D_MATRIX_3X2_F;
  AWidth, AHeight, AOpacity: Single; out AOuter: TPaintingFrame);
begin
  { a control painted while another paints: over what that one has drawn }
  if CanvasFramesPending <> 0 then
    SettleFrames(Pointer(ATarget));
  if Assigned(FFrame.Picture) then
  begin
    { this one again, inside its own painting }
    Settle;
    FreePicture(FFrame.Picture);
  end;
  AOuter := FFrame;
  if Pointer(ATarget) = FrameWalked then
  begin
    FPaintedIn := FrameWalk;
    FReadsFrame := False;
  end;
  FFrame.Target := ATarget;
  FFrame.Transform := ATransform;
  FFrame.Width := AWidth;
  FFrame.Height := AHeight;
  FFrame.Opacity := AOpacity;
  if FOverlay = nil then
    FStale := False
  else if OnWindow then
  begin
    FOverlayAsked := False;
    if FStale then
      DropOverlay;
    FStale := False;
  end;
end;

procedure TControlGround.EndFrame(const AOuter: TPaintingFrame);
begin
  if Assigned(FFrame.Picture) then
  begin
    Settle;
    FreePicture(FFrame.Picture);
  end;
  if Assigned(FOverlay) then
    ShowOverlay;
  FFrame := AOuter;
end;

procedure TControlGround.ShowOverlay;
begin
  var Place := PlaceOn(FFrame.Target, FFrame.Transform, FFrame.Width, FFrame.Height);
  if FOverlay.Fits(Place) then
  begin
    { nothing drawn: a Handle read for measuring, a frame inverted away }
    if not FOverlay.PutOver(FFrame.Target, Place) then
      DropOverlay;
  end
  else if OnWindow then
    DropOverlay;
end;

{ drawn on outside its painting }
procedure TControlGround.PrepareOverlay(ACanvas: Vcl.Graphics.TCanvas);
begin
  if csDestroying in FControl.ComponentState then
    Exit;
  var Window := FControl.WindowControl;
  if Window = nil then
    Exit;
  var Target := Window.PaintedTarget;
  if Target = nil then
    Exit;
  if FOverlay = nil then
  begin
    var Left, Top: Single;
    FControl.WindowOrigin(Left, Top);
    var Transform := Default(D2D_MATRIX_3X2_F);
    Transform.m11 := 1;
    Transform.m22 := 1;
    Transform.dx := Left;
    Transform.dy := Top;
    FOverlay := MakePicture(ACanvas, PlaceOn(Target, Transform, FControl.Width, FControl.Height), False);
    if FOverlay = nil then
      Exit;
    FOverlay.TakeFrame(Target);
    FOverlay.KeepBefore;
    FOverlayAsked := False;
    AtomicIncrement(CanvasOverlays);
  end;
  if not FOverlayAsked then
  begin
    FOverlayAsked := True;
    Window.RequestPaint;
  end;
end;

procedure TControlGround.DropOverlay;
begin
  if FOverlay = nil then
    Exit;
  FreePicture(FOverlay);
  AtomicDecrement(CanvasOverlays);
end;

procedure TControlGround.Invalidated;
begin
  FStale := True;
end;

initialization
  SettleCanvasFrames := SettleFrames;
  FrameDrawn := TellDrawn;
  ForgetFrame := Forget;
  FrameWalkEnds := EndWalk;
end.
