unit Vcl.Image;

interface

{$REGION 'uses'}
uses
  System.Classes, System.SysUtils,
  Winapi.Windows,
  Vcl.Image.Types;
{$ENDREGION}

type
  /// <summary>
  ///   Interface for reading, transforming and saving one bitmap. The implementation is <see cref="TImageData"/>;
  ///   reading, writing and resizing use the Windows Imaging Component (WIC), and this unit does the other pixel work.
  /// </summary>
  /// <remarks>
  ///   It is an interface, so reference counting manages its lifetime — do not <c>Free</c> it yourself.
  ///   All methods throw <see cref="EImageError"/> on failure (error codes are not returned silently).
  /// </remarks>
  /// <example>
  ///   <code>
  ///   var LImg := TImageData.FromFile('photo.jpg');
  ///   LImg.Resize(800, 600);
  ///   LImg.ToGrayscale;
  ///   LImg.SaveToFile('out.png');
  ///   </code>
  /// </example>
  IImage = interface
    ['{B7E3D6F2-5E91-4F3A-9F31-9D2EAEC2D9A1}']
    /// <summary>Getter of <see cref="Width"/>.</summary>
    function  GetWidth: Integer;
    /// <summary>Getter of <see cref="Height"/>.</summary>
    function  GetHeight: Integer;
    /// <summary>Getter of <see cref="PixelFormat"/>.</summary>
    function  GetPixelFormat: TImagePixelFormat;
    /// <summary>Getter of <see cref="IsEmpty"/>.</summary>
    function  GetIsEmpty: Boolean;
    /// <summary>Getter of <see cref="Info"/>.</summary>
    function  GetInfo: TImageDataInfo;
    /// <summary>Getter of <see cref="Handle"/>.</summary>
    function  GetHandle: TImageHandle;

    /// <summary>Reads an image from a file, replacing the current content.</summary>
    /// <param name="AFileName">Path of the file to read. The format is detected by content, not extension.</param>
    /// <exception cref="EImageError">If the file does not exist or the format is unsupported.</exception>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>Reads an image from a stream, replacing the current content.</summary>
    /// <param name="AStream">Stream to read. Reads from the current position to the end.</param>
    /// <exception cref="EImageError">If decoding fails.</exception>
    procedure LoadFromStream(AStream: TStream);
    /// <summary>Reads an image from a memory byte array, replacing the current content.</summary>
    /// <param name="ABytes">Encoded image bytes (PNG/JPEG etc.).</param>
    /// <exception cref="EImageError">If decoding fails.</exception>
    procedure LoadFromBytes(const ABytes: TBytes);
    /// <summary>Saves the image to a file.</summary>
    /// <param name="AFileName">Path to save to.</param>
    /// <param name="AFormat">
    ///   Save format. The default <c>ifAuto</c> picks the format by extension.
    /// </param>
    /// <param name="AQuality">Lossy compression (JPEG etc.) quality 1-100. Ignored for lossless formats.</param>
    /// <exception cref="EImageError">If the path cannot be written or encoding fails.</exception>
    procedure SaveToFile(const AFileName: string; AFormat: TImageFormat = ifAuto; AQuality: Integer = 90);
    /// <summary>Encodes the image and writes it to a stream.</summary>
    /// <param name="AStream">Stream to write to. Writes on from the current position.</param>
    /// <param name="AFormat">Save format (default PNG). <c>ifAuto</c> cannot be used because a stream has no extension.</param>
    /// <param name="AQuality">Lossy compression quality 1-100.</param>
    /// <remarks>
    ///   Warning: the native side does not support in-memory encoding, so it goes through a temporary file
    ///   (created in TEMP and deleted). Consider the cost on paths that save large images repeatedly.
    /// </remarks>
    /// <exception cref="EImageError">If encoding fails.</exception>
    procedure SaveToStream(AStream: TStream;
      AFormat: TImageFormat = ifPNG; AQuality: Integer = 90);

    /// <summary>Changes the pixel format (e.g. RGB8 → BGRA8).</summary>
    /// <param name="AFormat">Pixel format to change to.</param>
    /// <remarks>Conversions that reduce channels (removing alpha etc.) cannot be reversed.</remarks>
    /// <exception cref="EImageError">If the conversion is unsupported.</exception>
    procedure ConvertTo(AFormat: TImagePixelFormat);
    /// <summary>Resizes the image (aspect ratio is not kept).</summary>
    /// <param name="ANewWidth">New width (px). Must be 1 or more.</param>
    /// <param name="ANewHeight">New height (px). Must be 1 or more.</param>
    /// <param name="AFilter">Resampling filter. Default <c>rfBicubic</c>.</param>
    /// <exception cref="EImageError">If the size is 0 or less or there is not enough memory.</exception>
    procedure Resize(ANewWidth, ANewHeight: Integer; AFilter: TResampleFilter = rfBicubic);
    /// <summary>Rotates clockwise in 90-degree steps.</summary>
    /// <param name="AQuarterTurns">Number of 90-degree turns (default 1). 2 is 180 degrees, 3 is 270 degrees.</param>
    /// <remarks>An odd number of turns swaps <see cref="Width"/> and <see cref="Height"/>.</remarks>
    procedure Rotate90(AQuarterTurns: Integer = 1);
    /// <summary>Flips horizontally.</summary>
    procedure FlipHorizontal;
    /// <summary>Flips vertically.</summary>
    procedure FlipVertical;
    /// <summary>Crops, keeping only the given rectangle.</summary>
    /// <param name="AX">Left of the area to cut (px).</param>
    /// <param name="AY">Top of the area to cut (px).</param>
    /// <param name="AWidth">Width to cut (px).</param>
    /// <param name="AHeight">Height to cut (px).</param>
    /// <exception cref="EImageError">If the area goes outside the image.</exception>
    procedure Crop(AX, AY: Integer; AWidth, AHeight: Cardinal);

    /// <summary>Converts to grayscale. The alpha channel is kept.</summary>
    procedure ToGrayscale;
    /// <summary>Inverts colors (negative). The alpha channel is not inverted.</summary>
    procedure Invert;
    /// <summary>Adjusts brightness.</summary>
    /// <param name="ADelta">
    ///   Brightness to add. -1.0 is pure black, +1.0 pure white. 0 is no change.
    /// </param>
    procedure AdjustBrightness(ADelta: Double);

    /// <summary>Locks the pixel buffer so it can be read and written directly.</summary>
    /// <returns>Information holding buffer address, stride, size and pixel format.</returns>
    /// <remarks>
    ///   Warning: always pair it with <see cref="Unlock"/> — do not call other methods (Resize etc.) while locked.
    ///   The returned pointer is invalid after <c>Unlock</c>.
    ///   The distance between rows is <c>Stride</c>, not the width (there may be padding).
    /// </remarks>
    /// <exception cref="EImageError">If already locked or empty.</exception>
    function &Lock: TLockInfo;
    /// <summary>Releases the buffer obtained with <see cref="Lock"/>.</summary>
    procedure Unlock;
    /// <summary>Makes an independent copy with the same content.</summary>
    /// <returns>New image. It does not share pixels with the original.</returns>
    function Clone: IImage;

    /// <summary>Image width (px). 0 if empty.</summary>
    property Width: Integer read GetWidth;
    /// <summary>Image height (px). 0 if empty.</summary>
    property Height: Integer read GetHeight;
    /// <summary>Current pixel format.</summary>
    property PixelFormat: TImagePixelFormat read GetPixelFormat;
    /// <summary>Whether the image is empty (nothing read yet, or size 0).</summary>
    property IsEmpty: Boolean read GetIsEmpty;
    /// <summary>Information record holding size, format, channel count etc. at once.</summary>
    property Info: TImageDataInfo read GetInfo;
    /// <summary>
    ///   Native image handle. This object holds the pixels, so it is always <c>nil</c> (a remnant of when
    ///   <c>lumiimage.dll</c> was used).
    /// </summary>
    property Handle: TImageHandle read GetHandle;
  end;

  /// <summary>
  ///   Default implementation of <see cref="IImage"/>. Holds pixels in memory; reading and writing (JPEG, PNG, BMP,
  ///   TIFF, GIF, and WebP, HEIF, AVIF, JPEG XL if a codec exists) and resizing are done with WIC. No DLL is needed.
  /// </summary>
  /// <remarks>
  ///   Warning: it descends from <c>TInterfacedObject</c>, so hold it only in interface variables
  ///   (mixing with object references causes early and double frees). The normal way to create an instance is not
  ///   <c>Create</c> but the <c>FromXxx</c>/<c>CreateBlank</c> class functions.
  ///   <para>The control that shows a picture on screen is <c>TImageBox</c> of <c>Vcl.ImageBox</c>. This is not
  ///   something placed on screen but image data.</para>
  /// </remarks>
  TImageData = class(TInterfacedObject, IImage)
  strict private
    FWidth, FHeight: Integer;
    FFormat: TImagePixelFormat;
    { rows of FWidth * BytesPerPixel, no padding }
    FPixels: TBytes;
    FLocked: Boolean;
    function Stride: Integer;
    procedure CheckUnlocked;
    procedure CheckNotEmpty;
    procedure Encode(AStream: TStream; AFormat: TImageFormat; AQuality: Integer);
    procedure Assign(AWidth, AHeight: Integer; AFormat: TImagePixelFormat; const APixels: TBytes);
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Reads a file into a new image.</summary>
    /// <param name="AFileName">Path of the file to read.</param>
    /// <returns>The loaded image.</returns>
    /// <exception cref="EImageError">If the file does not exist or the format is unsupported.</exception>
    class function FromFile(const AFileName: string): IImage; static;
    /// <summary>Reads a stream into a new image.</summary>
    /// <param name="AStream">Stream to read (from the current position to the end).</param>
    /// <returns>The loaded image.</returns>
    /// <exception cref="EImageError">If decoding fails.</exception>
    class function FromStream(AStream: TStream): IImage; static;
    /// <summary>Makes a new image from memory bytes.</summary>
    /// <param name="ABytes">Encoded image bytes (PNG/JPEG etc.).</param>
    /// <returns>The loaded image.</returns>
    /// <exception cref="EImageError">If decoding fails.</exception>
    class function FromBytes(const ABytes: TBytes): IImage; static;
    /// <summary>Makes an empty image of the given size.</summary>
    /// <param name="AWidth">Width (px).</param>
    /// <param name="AHeight">Height (px).</param>
    /// <param name="AFormat">Pixel format. Default <c>pfBGRA8</c> (the same layout as Windows GDI/D2D).</param>
    /// <returns>New image. Initial pixel values are undefined — fill them yourself.</returns>
    /// <exception cref="EImageError">If the size is 0 or less or there is not enough memory.</exception>
    class function CreateBlank(AWidth, AHeight: Integer; AFormat: TImagePixelFormat = pfBGRA8): IImage; static;
    /// <summary>Makes a new image by copying a pixel buffer you already have.</summary>
    /// <param name="AData">Start address of the pixel buffer.</param>
    /// <param name="AWidth">Width (px).</param>
    /// <param name="AHeight">Height (px).</param>
    /// <param name="AStride">Bytes per row. With padding, larger than width times bytes per pixel.</param>
    /// <param name="AFormat">Pixel format of the buffer.</param>
    /// <returns>New image. It does not share memory with the source buffer, so you may release the buffer after the call.</returns>
    /// <exception cref="EImageError">If the arguments do not fit each other or there is not enough memory.</exception>
    class function FromPixels(AData: PByte; AWidth, AHeight: Integer; AStride: Integer; AFormat: TImagePixelFormat): IImage; static;
    /// <summary>Name of the base used to handle images.</summary>
    /// <returns><c>"WIC"</c>.</returns>
    class function VersionString: string; static;

    /// <summary>See <see cref="IImage.Width"/>.</summary>
    function  GetWidth: Integer;
    /// <summary>See <see cref="IImage.Height"/>.</summary>
    function  GetHeight: Integer;
    /// <summary>See <see cref="IImage.PixelFormat"/>.</summary>
    function  GetPixelFormat: TImagePixelFormat;
    /// <summary>See <see cref="IImage.IsEmpty"/>.</summary>
    function  GetIsEmpty: Boolean;
    /// <summary>See <see cref="IImage.Info"/>.</summary>
    function  GetInfo: TImageDataInfo;
    /// <summary>See <see cref="IImage.Handle"/>.</summary>
    function  GetHandle: TImageHandle;
    /// <summary>See <see cref="IImage.LoadFromFile"/>.</summary>
    procedure LoadFromFile(const AFileName: string);
    /// <summary>See <see cref="IImage.LoadFromStream"/>.</summary>
    procedure LoadFromStream(AStream: TStream);
    /// <summary>See <see cref="IImage.LoadFromBytes"/>.</summary>
    procedure LoadFromBytes(const ABytes: TBytes);
    /// <summary>See <see cref="IImage.SaveToFile"/>.</summary>
    procedure SaveToFile(const AFileName: string; AFormat: TImageFormat = ifAuto; AQuality: Integer = 90);
    /// <summary>See <see cref="IImage.SaveToStream"/>.</summary>
    procedure SaveToStream(AStream: TStream; AFormat: TImageFormat = ifPNG; AQuality: Integer = 90);
    /// <summary>See <see cref="IImage.ConvertTo"/>.</summary>
    procedure ConvertTo(AFormat: TImagePixelFormat);
    /// <summary>See <see cref="IImage.Resize"/>.</summary>
    procedure Resize(ANewWidth, ANewHeight: Integer; AFilter: TResampleFilter = rfBicubic);
    /// <summary>See <see cref="IImage.Rotate90"/>.</summary>
    procedure Rotate90(AQuarterTurns: Integer = 1);
    /// <summary>See <see cref="IImage.FlipHorizontal"/>.</summary>
    procedure FlipHorizontal;
    /// <summary>See <see cref="IImage.FlipVertical"/>.</summary>
    procedure FlipVertical;
    /// <summary>See <see cref="IImage.Crop"/>.</summary>
    procedure Crop(AX, AY: Integer; AWidth, AHeight: Cardinal);
    /// <summary>See <see cref="IImage.ToGrayscale"/>.</summary>
    procedure ToGrayscale;
    /// <summary>See <see cref="IImage.Invert"/>.</summary>
    procedure Invert;
    /// <summary>See <see cref="IImage.AdjustBrightness"/>.</summary>
    procedure AdjustBrightness(ADelta: Double);
    /// <summary>See <see cref="IImage.Lock"/>.</summary>
    function  &Lock: TLockInfo;
    /// <summary>See <see cref="IImage.Unlock"/>.</summary>
    procedure Unlock;
    /// <summary>See <see cref="IImage.Clone"/>.</summary>
    function  Clone: IImage;
  end;

resourcestring
  SImageCreateBlankUnknownFormat = 'CreateBlank: 알 수 없는 픽셀 포맷';
  SImageFromPixelsUnknownFormat = 'FromPixels: 알 수 없는 픽셀 포맷';
  SImageNoWic = 'WIC 를 쓸 수 없습니다';
  SImageDecodeFailed = '이미지를 읽지 못했습니다';
  SImageEncodeFailed = '이미지를 저장하지 못했습니다';
  SImageFormatNotSupported = '이 형식으로는 저장할 수 없습니다';
  SImageEmpty = '이미지가 비어 있습니다';
  SImageLocked = '이미지가 잠겨 있습니다';
  SImageBadSize = '크기가 0 이하입니다';
  SImageBadRect = '잘라낼 영역이 이미지 밖입니다';

implementation

{$REGION 'uses'}
uses
  System.Math,
  Winapi.ActiveX,
  Winapi.Wincodec,
  System.Lang,
  Vcl.Wic;
{$ENDREGION}

{$REGION 'pixels'}

function BytesPerPixel(AFormat: TImagePixelFormat): Integer;
begin
  case AFormat of
    pfGray8:
      Result := 1;
    pfGrayA8:
      Result := 2;
    pfRGB8, pfBGR8:
      Result := 3;
    pfRGBA8, pfBGRA8:
      Result := 4;
  else
    Result := 0;
  end;
end;

procedure Fail(const AMessage: string);
begin
  raise EImageError.Create(-1, AMessage);
end;

{ ITU-R BT.601 }
function Luminance(ARed, AGreen, ABlue: Integer): Byte; inline;
begin
  Result := (ARed * 299 + AGreen * 587 + ABlue * 114 + 500) div 1000;
end;

procedure ReadPixel(AFormat: TImagePixelFormat; APixel: PByte; out ARed, AGreen, ABlue, AAlpha: Byte);
begin
  AAlpha := 255;
  case AFormat of
    pfGray8:
      begin
        ARed := APixel[0];
        AGreen := ARed;
        ABlue := ARed;
      end;
    pfGrayA8:
      begin
        ARed := APixel[0];
        AGreen := ARed;
        ABlue := ARed;
        AAlpha := APixel[1];
      end;
    pfRGB8, pfRGBA8:
      begin
        ARed := APixel[0];
        AGreen := APixel[1];
        ABlue := APixel[2];
        if AFormat = pfRGBA8 then
          AAlpha := APixel[3];
      end;
  else
    begin
      ABlue := APixel[0];
      AGreen := APixel[1];
      ARed := APixel[2];
      if AFormat = pfBGRA8 then
        AAlpha := APixel[3];
    end;
  end;
end;

procedure WritePixel(AFormat: TImagePixelFormat; APixel: PByte; ARed, AGreen, ABlue, AAlpha: Byte);
begin
  case AFormat of
    pfGray8:
      APixel[0] := Luminance(ARed, AGreen, ABlue);
    pfGrayA8:
      begin
        APixel[0] := Luminance(ARed, AGreen, ABlue);
        APixel[1] := AAlpha;
      end;
    pfRGB8, pfRGBA8:
      begin
        APixel[0] := ARed;
        APixel[1] := AGreen;
        APixel[2] := ABlue;
        if AFormat = pfRGBA8 then
          APixel[3] := AAlpha;
      end;
  else
    begin
      APixel[0] := ABlue;
      APixel[1] := AGreen;
      APixel[2] := ARed;
      if AFormat = pfBGRA8 then
        APixel[3] := AAlpha;
    end;
  end;
end;

{ APixels (AWidth x AHeight in AFrom) in AInto }
function Converted(const APixels: TBytes; AWidth, AHeight: Integer; AFrom, AInto: TImagePixelFormat): TBytes;
begin
  if AFrom = AInto then
    Exit(Copy(APixels));
  var FromSize := BytesPerPixel(AFrom);
  var IntoSize := BytesPerPixel(AInto);
  SetLength(Result, AWidth * AHeight * IntoSize);
  for var Index := 0 to AWidth * AHeight - 1 do
  begin
    var Red, Green, Blue, Alpha: Byte;
    ReadPixel(AFrom, @APixels[Index * FromSize], Red, Green, Blue, Alpha);
    WritePixel(AInto, @Result[Index * IntoSize], Red, Green, Blue, Alpha);
  end;
end;

{$ENDREGION}

{$REGION 'WIC'}

function Factory: IWICImagingFactory;
begin
  Result := TWic.Factory;
  if Result = nil then
    Fail(SRes(@SImageNoWic));
end;

{ the first frame of ADecoder as 8-bit straight BGRA rows }
procedure DecodeFrame(const ADecoder: IWICBitmapDecoder; out AWidth, AHeight: Integer; out APixels: TBytes);
begin
  var Frame: IWICBitmapFrameDecode;
  var Converter: IWICFormatConverter;
  if (ADecoder = nil) or (ADecoder.GetFrame(0, Frame) <> S_OK) or
    (Factory.CreateFormatConverter(Converter) <> S_OK) or
    (Converter.Initialize(TWic.Upright(Frame, TWic.OrientationOf(Frame)), GUID_WICPixelFormat32bppBGRA, WICBitmapDitherTypeNone, nil, 0.0,
      WICBitmapPaletteTypeCustom) <> S_OK) then
    Fail(SRes(@SImageDecodeFailed));
  var FrameWidth, FrameHeight: Cardinal;
  if (Converter.GetSize(FrameWidth, FrameHeight) <> S_OK) or (FrameWidth = 0) or (FrameHeight = 0) then
    Fail(SRes(@SImageDecodeFailed));
  AWidth := FrameWidth;
  AHeight := FrameHeight;
  SetLength(APixels, AWidth * AHeight * 4);
  if Converter.CopyPixels(nil, AWidth * 4, Length(APixels), @APixels[0]) <> S_OK then
    Fail(SRes(@SImageDecodeFailed));
end;

{ the pixels (8-bit straight BGRA) as a WIC bitmap: a copy, the WIC bitmap owns it }
function WicBitmap(AWidth, AHeight: Integer; const APixels: TBytes): IWICBitmap;
begin
  if Factory.CreateBitmapFromMemory(AWidth, AHeight, GUID_WICPixelFormat32bppBGRA, AWidth * 4, Length(APixels),
    @APixels[0], Result) <> S_OK then
    Fail(SRes(@SImageEncodeFailed));
end;

{ the container WIC writes AFormat in; False for the formats WIC has no encoder for }
function ContainerOf(AFormat: TImageFormat; out AContainer: TGUID): Boolean;
begin
  Result := True;
  case AFormat of
    ifJPEG:
      AContainer := GUID_ContainerFormatJpeg;
    ifPNG:
      AContainer := GUID_ContainerFormatPng;
    ifBMP:
      AContainer := GUID_ContainerFormatBmp;
    ifTIFF:
      AContainer := GUID_ContainerFormatTiff;
    ifGIF:
      AContainer := GUID_ContainerFormatGif;
    ifWebP:
      AContainer := GUID_ContainerFormatWebp;
    ifHEIF:
      AContainer := GUID_ContainerFormatHeif;
    ifJXL:
      AContainer := GUID_ContainerFormatJpegXL;
  else
    Result := False;
  end;
end;

function FormatOfFileName(const AFileName: string): TImageFormat;
begin
  var Extension := LowerCase(ExtractFileExt(AFileName));
  if (Extension = '.jpg') or (Extension = '.jpeg') or (Extension = '.jpe') then
    Result := ifJPEG
  else if (Extension = '.bmp') or (Extension = '.dib') then
    Result := ifBMP
  else if (Extension = '.tif') or (Extension = '.tiff') then
    Result := ifTIFF
  else if Extension = '.gif' then
    Result := ifGIF
  else if Extension = '.webp' then
    Result := ifWebP
  else if (Extension = '.heic') or (Extension = '.heif') then
    Result := ifHEIF
  else if Extension = '.avif' then
    Result := ifAVIF
  else if Extension = '.jxl' then
    Result := ifJXL
  else
    Result := ifPNG;
end;

function IsIndexed(const AFormat: TGUID): Boolean;
begin
  Result := IsEqualGUID(AFormat, GUID_WICPixelFormat1bppIndexed) or IsEqualGUID(AFormat, GUID_WICPixelFormat2bppIndexed) or
    IsEqualGUID(AFormat, GUID_WICPixelFormat4bppIndexed) or IsEqualGUID(AFormat, GUID_WICPixelFormat8bppIndexed);
end;

{$ENDREGION}

{ TImageData }

{$REGION 'TImageData'}

constructor TImageData.Create;
begin
  inherited Create;
  FFormat := pfBGRA8;
end;

destructor TImageData.Destroy;
begin
  FPixels := nil;
  inherited;
end;

function TImageData.Stride: Integer;
begin
  Result := FWidth * BytesPerPixel(FFormat);
end;

procedure TImageData.CheckUnlocked;
begin
  if FLocked then
    Fail(SRes(@SImageLocked));
end;

procedure TImageData.CheckNotEmpty;
begin
  CheckUnlocked;
  if GetIsEmpty then
    Fail(SRes(@SImageEmpty));
end;

procedure TImageData.Assign(AWidth, AHeight: Integer; AFormat: TImagePixelFormat; const APixels: TBytes);
begin
  FWidth := AWidth;
  FHeight := AHeight;
  FFormat := AFormat;
  FPixels := APixels;
end;

function TImageData.GetWidth: Integer;
begin
  Result := FWidth;
end;

function TImageData.GetHeight: Integer;
begin
  Result := FHeight;
end;

function TImageData.GetPixelFormat: TImagePixelFormat;
begin
  Result := FFormat;
end;

function TImageData.GetIsEmpty: Boolean;
begin
  Result := (FWidth <= 0) or (FHeight <= 0);
end;

function TImageData.GetInfo: TImageDataInfo;
begin
  Result.Width := FWidth;
  Result.Height := FHeight;
  Result.Stride := Stride;
  Result.Format := FFormat;
  Result.Premultiplied := False;
end;

function TImageData.GetHandle: TImageHandle;
begin
  Result := nil;
end;

procedure TImageData.LoadFromFile(const AFileName: string);
begin
  CheckUnlocked;
  var Decoder: IWICBitmapDecoder;
  if Factory.CreateDecoderFromFilename(PWideChar(AFileName), GUID_NULL, GENERIC_READ, WICDecodeMetadataCacheOnLoad,
    Decoder) <> S_OK then
    Fail(SRes(@SImageDecodeFailed) + ': ' + AFileName);
  var Width, Height: Integer;
  var Pixels: TBytes;
  DecodeFrame(Decoder, Width, Height, Pixels);
  Assign(Width, Height, pfBGRA8, Pixels);
end;

procedure TImageData.LoadFromStream(AStream: TStream);
begin
  CheckUnlocked;
  { the stream is the caller's (soReference) }
  var Adapter := TStreamAdapter.Create(AStream, soReference) as IStream;
  var Decoder: IWICBitmapDecoder;
  if Factory.CreateDecoderFromStream(Adapter, GUID_NULL, WICDecodeMetadataCacheOnLoad, Decoder) <> S_OK then
    Fail(SRes(@SImageDecodeFailed));
  var Width, Height: Integer;
  var Pixels: TBytes;
  DecodeFrame(Decoder, Width, Height, Pixels);
  Assign(Width, Height, pfBGRA8, Pixels);
end;

procedure TImageData.LoadFromBytes(const ABytes: TBytes);
begin
  if Length(ABytes) = 0 then
    Fail(SRes(@SImageDecodeFailed));
  var Stream := TBytesStream.Create(ABytes);
  try
    LoadFromStream(Stream);
  finally
    Stream.Free;
  end;
end;

procedure TImageData.Encode(AStream: TStream; AFormat: TImageFormat; AQuality: Integer);
begin
  CheckNotEmpty;
  var Container: TGUID;
  if not ContainerOf(AFormat, Container) then
    Fail(SRes(@SImageFormatNotSupported));
  var Wic := Factory;
  var Encoder: IWICBitmapEncoder;
  if Wic.CreateEncoder(Container, GUID_NULL, Encoder) <> S_OK then
    Fail(SRes(@SImageFormatNotSupported));
  var Adapter := TStreamAdapter.Create(AStream, soReference) as IStream;
  var Frame: IWICBitmapFrameEncode;
  var Options: IPropertyBag2;
  if (Encoder.Initialize(Adapter, WICBitmapEncoderNoCache) <> S_OK) or
    (Encoder.CreateNewFrame(Frame, Options) <> S_OK) then
    Fail(SRes(@SImageEncodeFailed));
  { the quality before the frame's Initialize: after it, it is ignored }
  if (AFormat in [ifJPEG, ifHEIF, ifWebP, ifJXL]) and (Options <> nil) then
  begin
    var Name: TPropBag2;
    FillChar(Name, SizeOf(Name), 0);
    Name.dwType := 1;   { PROPBAG2_TYPE_DATA }
    Name.vt := VT_R4;
    Name.pstrName := PWideChar('ImageQuality');
    { VT_R4 set by hand: a Single put into a variant becomes a Double, which the encoder does not take - it went on with
      its own quality }
    var Value: OleVariant;
    TVarData(Value).VType := varSingle;
    TVarData(Value).VSingle := EnsureRange(AQuality, 0, 100) / 100;
    if Options.Write(1, @Name, @Value) <> S_OK then
      Fail(SRes(@SImageEncodeFailed));
  end;
  var Bgra := Converted(FPixels, FWidth, FHeight, FFormat, pfBGRA8);
  var Source := WicBitmap(FWidth, FHeight, Bgra);
  var PixelFormat := GUID_WICPixelFormat32bppBGRA;
  if (Frame.Initialize(Options) <> S_OK) or (Frame.SetSize(FWidth, FHeight) <> S_OK) or
    (Frame.SetPixelFormat(PixelFormat) <> S_OK) then
    Fail(SRes(@SImageEncodeFailed));
  { the encoder takes the nearest it has (JPEG 24 bits, GIF 8-bit indexed): converted to it }
  var Written: HRESULT;
  if IsEqualGUID(PixelFormat, GUID_WICPixelFormat32bppBGRA) then
    Written := Frame.WritePixels(FHeight, FWidth * 4, Length(Bgra), @Bgra[0])
  else
  begin
    var Palette: IWICPalette := nil;
    var Converter: IWICFormatConverter;
    if IsIndexed(PixelFormat) and ((Wic.CreatePalette(Palette) <> S_OK) or
      (Palette.InitializeFromBitmap(Source, 256, True) <> S_OK) or (Frame.SetPalette(Palette) <> S_OK)) then
      Fail(SRes(@SImageEncodeFailed));
    if (Wic.CreateFormatConverter(Converter) <> S_OK) or (Converter.Initialize(Source, PixelFormat,
      WICBitmapDitherTypeNone, Palette, 0, WICBitmapPaletteTypeCustom) <> S_OK) then
      Fail(SRes(@SImageEncodeFailed));
    Written := Frame.WriteSource(Converter, nil);
  end;
  if (Written <> S_OK) or (Frame.Commit <> S_OK) or (Encoder.Commit <> S_OK) then
    Fail(SRes(@SImageEncodeFailed));
end;

procedure TImageData.SaveToFile(const AFileName: string; AFormat: TImageFormat; AQuality: Integer);
begin
  CheckNotEmpty;
  var Format := if AFormat = ifAuto then FormatOfFileName(AFileName) else AFormat;
  { in memory first: a failed encode leaves no half-written file }
  var Encoded := TMemoryStream.Create;
  try
    Encode(Encoded, Format, AQuality);
    Encoded.SaveToFile(AFileName);
  finally
    Encoded.Free;
  end;
end;

procedure TImageData.SaveToStream(AStream: TStream; AFormat: TImageFormat; AQuality: Integer);
begin
  Encode(AStream, if AFormat = ifAuto then ifPNG else AFormat, AQuality);
end;

procedure TImageData.ConvertTo(AFormat: TImagePixelFormat);
begin
  CheckUnlocked;
  if BytesPerPixel(AFormat) = 0 then
    Fail(SRes(@SImageFromPixelsUnknownFormat));
  FPixels := Converted(FPixels, FWidth, FHeight, FFormat, AFormat);
  FFormat := AFormat;
end;

procedure TImageData.Resize(ANewWidth, ANewHeight: Integer; AFilter: TResampleFilter);
begin
  CheckNotEmpty;
  if (ANewWidth <= 0) or (ANewHeight <= 0) then
    Fail(SRes(@SImageBadSize));
  if (ANewWidth = FWidth) and (ANewHeight = FHeight) then
    Exit;
  var Mode: WICBitmapInterpolationMode;
  case AFilter of
    rfNearest:
      Mode := WICBitmapInterpolationModeNearestNeighbor;
    rfBilinear, rfTriangle:
      Mode := WICBitmapInterpolationModeLinear;
    rfBox:
      Mode := WICBitmapInterpolationModeFant;
  else
    { the cubic and windowed-sinc kernels (Lanczos, Mitchell ...): WIC's best }
    Mode := WICBitmapInterpolationModeHighQualityCubic;
  end;
  var Original := FFormat;
  var Scaler: IWICBitmapScaler;
  if (Factory.CreateBitmapScaler(Scaler) <> S_OK) or (Scaler.Initialize(WicBitmap(FWidth, FHeight,
    Converted(FPixels, FWidth, FHeight, FFormat, pfBGRA8)), ANewWidth, ANewHeight, Mode) <> S_OK) then
    Fail(SRes(@SImageBadSize));
  var Scaled: TBytes;
  SetLength(Scaled, ANewWidth * ANewHeight * 4);
  if Scaler.CopyPixels(nil, ANewWidth * 4, Length(Scaled), @Scaled[0]) <> S_OK then
    Fail(SRes(@SImageBadSize));
  Assign(ANewWidth, ANewHeight, pfBGRA8, Scaled);
  ConvertTo(Original);
end;

procedure TImageData.Rotate90(AQuarterTurns: Integer);
begin
  CheckUnlocked;
  var Turns := ((AQuarterTurns mod 4) + 4) mod 4;
  if (Turns = 0) or GetIsEmpty then
    Exit;
  var Size := BytesPerPixel(FFormat);
  var NewWidth := if Odd(Turns) then FHeight else FWidth;
  var NewHeight := if Odd(Turns) then FWidth else FHeight;
  var Rotated: TBytes;
  SetLength(Rotated, Length(FPixels));
  for var Y := 0 to FHeight - 1 do
    for var X := 0 to FWidth - 1 do
    begin
      { clockwise: (X, Y) to (H-1-Y, X); twice, (W-1-X, H-1-Y); three times, (Y, W-1-X) }
      var ToX, ToY: Integer;
      case Turns of
        1:
          begin
            ToX := FHeight - 1 - Y;
            ToY := X;
          end;
        2:
          begin
            ToX := FWidth - 1 - X;
            ToY := FHeight - 1 - Y;
          end;
      else
        begin
          ToX := Y;
          ToY := FWidth - 1 - X;
        end;
      end;
      Move(FPixels[(Y * FWidth + X) * Size], Rotated[(ToY * NewWidth + ToX) * Size], Size);
    end;
  Assign(NewWidth, NewHeight, FFormat, Rotated);
end;

procedure TImageData.FlipHorizontal;
begin
  CheckUnlocked;
  var Size := BytesPerPixel(FFormat);
  var Pixel: array[0..3] of Byte;
  for var Y := 0 to FHeight - 1 do
    for var X := 0 to FWidth div 2 - 1 do
    begin
      var Left := (Y * FWidth + X) * Size;
      var Right := (Y * FWidth + FWidth - 1 - X) * Size;
      Move(FPixels[Left], Pixel, Size);
      Move(FPixels[Right], FPixels[Left], Size);
      Move(Pixel, FPixels[Right], Size);
    end;
end;

procedure TImageData.FlipVertical;
begin
  CheckUnlocked;
  var RowSize := Stride;
  var Row: TBytes;
  SetLength(Row, RowSize);
  for var Y := 0 to FHeight div 2 - 1 do
  begin
    var Top := Y * RowSize;
    var Bottom := (FHeight - 1 - Y) * RowSize;
    Move(FPixels[Top], Row[0], RowSize);
    Move(FPixels[Bottom], FPixels[Top], RowSize);
    Move(Row[0], FPixels[Bottom], RowSize);
  end;
end;

procedure TImageData.Crop(AX, AY: Integer; AWidth, AHeight: Cardinal);
begin
  CheckNotEmpty;
  if (AX < 0) or (AY < 0) or (AWidth = 0) or (AHeight = 0) or (Int64(AX) + AWidth > FWidth) or
    (Int64(AY) + AHeight > FHeight) then
    Fail(SRes(@SImageBadRect));
  var Size := BytesPerPixel(FFormat);
  var Cropped: TBytes;
  SetLength(Cropped, Integer(AWidth) * Integer(AHeight) * Size);
  for var Y := 0 to Integer(AHeight) - 1 do
    Move(FPixels[((AY + Y) * FWidth + AX) * Size], Cropped[Y * Integer(AWidth) * Size], Integer(AWidth) * Size);
  Assign(AWidth, AHeight, FFormat, Cropped);
end;

procedure TImageData.ToGrayscale;
begin
  CheckUnlocked;
  if FFormat in [pfGray8, pfGrayA8] then
    Exit;
  var Size := BytesPerPixel(FFormat);
  for var Index := 0 to FWidth * FHeight - 1 do
  begin
    var Red, Green, Blue, Alpha: Byte;
    ReadPixel(FFormat, @FPixels[Index * Size], Red, Green, Blue, Alpha);
    var Gray := Luminance(Red, Green, Blue);
    WritePixel(FFormat, @FPixels[Index * Size], Gray, Gray, Gray, Alpha);
  end;
end;

procedure TImageData.Invert;
begin
  CheckUnlocked;
  var Size := BytesPerPixel(FFormat);
  for var Index := 0 to FWidth * FHeight - 1 do
  begin
    var Red, Green, Blue, Alpha: Byte;
    ReadPixel(FFormat, @FPixels[Index * Size], Red, Green, Blue, Alpha);
    WritePixel(FFormat, @FPixels[Index * Size], 255 - Red, 255 - Green, 255 - Blue, Alpha);
  end;
end;

procedure TImageData.AdjustBrightness(ADelta: Double);
begin
  CheckUnlocked;
  var Delta := Round(EnsureRange(ADelta, -1.0, 1.0) * 255);
  if Delta = 0 then
    Exit;
  var Size := BytesPerPixel(FFormat);
  for var Index := 0 to FWidth * FHeight - 1 do
  begin
    var Red, Green, Blue, Alpha: Byte;
    ReadPixel(FFormat, @FPixels[Index * Size], Red, Green, Blue, Alpha);
    WritePixel(FFormat, @FPixels[Index * Size], EnsureRange(Red + Delta, 0, 255), EnsureRange(Green + Delta, 0, 255),
      EnsureRange(Blue + Delta, 0, 255), Alpha);
  end;
end;

function TImageData.Lock: TLockInfo;
begin
  CheckNotEmpty;
  FLocked := True;
  Result.Pixels := @FPixels[0];
  Result.Stride := Stride;
  Result.Width := FWidth;
  Result.Height := FHeight;
  Result.Format := FFormat;
end;

procedure TImageData.Unlock;
begin
  FLocked := False;
end;

function TImageData.Clone: IImage;
begin
  var Copied := TImageData.Create;
  Result := Copied;
  Copied.Assign(FWidth, FHeight, FFormat, Copy(FPixels));
end;

class function TImageData.FromFile(const AFileName: string): IImage;
begin
  var Image := TImageData.Create;
  Result := Image;
  Image.LoadFromFile(AFileName);
end;

class function TImageData.FromStream(AStream: TStream): IImage;
begin
  var Image := TImageData.Create;
  Result := Image;
  Image.LoadFromStream(AStream);
end;

class function TImageData.FromBytes(const ABytes: TBytes): IImage;
begin
  var Image := TImageData.Create;
  Result := Image;
  Image.LoadFromBytes(ABytes);
end;

class function TImageData.CreateBlank(AWidth, AHeight: Integer; AFormat: TImagePixelFormat): IImage;
begin
  if BytesPerPixel(AFormat) = 0 then
    Fail(SRes(@SImageCreateBlankUnknownFormat));
  if (AWidth <= 0) or (AHeight <= 0) then
    Fail(SRes(@SImageBadSize));
  var Image := TImageData.Create;
  Result := Image;
  var Pixels: TBytes;
  SetLength(Pixels, AWidth * AHeight * BytesPerPixel(AFormat));
  FillChar(Pixels[0], Length(Pixels), 0);
  Image.Assign(AWidth, AHeight, AFormat, Pixels);
end;

class function TImageData.FromPixels(AData: PByte; AWidth, AHeight, AStride: Integer; AFormat: TImagePixelFormat): IImage;
begin
  var Size := BytesPerPixel(AFormat);
  if Size = 0 then
    Fail(SRes(@SImageFromPixelsUnknownFormat));
  if (AData = nil) or (AWidth <= 0) or (AHeight <= 0) or (AStride < AWidth * Size) then
    Fail(SRes(@SImageBadSize));
  var Image := TImageData.Create;
  Result := Image;
  var Pixels: TBytes;
  SetLength(Pixels, AWidth * AHeight * Size);
  for var Y := 0 to AHeight - 1 do
    Move((AData + NativeInt(Y) * AStride)^, Pixels[Y * AWidth * Size], AWidth * Size);
  Image.Assign(AWidth, AHeight, AFormat, Pixels);
end;

class function TImageData.VersionString: string;
begin
  Result := 'WIC';
end;

{$ENDREGION}

var
  ImageResStrings: array[0..9] of TResStringItem;

initialization
  ImageResStrings[0].Res := @SImageCreateBlankUnknownFormat; ImageResStrings[0].Name := 'SImageCreateBlankUnknownFormat';
  ImageResStrings[1].Res := @SImageFromPixelsUnknownFormat; ImageResStrings[1].Name := 'SImageFromPixelsUnknownFormat';
  ImageResStrings[2].Res := @SImageNoWic; ImageResStrings[2].Name := 'SImageNoWic';
  ImageResStrings[3].Res := @SImageDecodeFailed; ImageResStrings[3].Name := 'SImageDecodeFailed';
  ImageResStrings[4].Res := @SImageEncodeFailed; ImageResStrings[4].Name := 'SImageEncodeFailed';
  ImageResStrings[5].Res := @SImageFormatNotSupported; ImageResStrings[5].Name := 'SImageFormatNotSupported';
  ImageResStrings[6].Res := @SImageEmpty; ImageResStrings[6].Name := 'SImageEmpty';
  ImageResStrings[7].Res := @SImageLocked; ImageResStrings[7].Name := 'SImageLocked';
  ImageResStrings[8].Res := @SImageBadSize; ImageResStrings[8].Name := 'SImageBadSize';
  ImageResStrings[9].Res := @SImageBadRect; ImageResStrings[9].Name := 'SImageBadRect';
  RegisterLangStrings('Vcl.Image', ImageResStrings);

finalization
  UnregisterLangStrings(ImageResStrings);

end.
