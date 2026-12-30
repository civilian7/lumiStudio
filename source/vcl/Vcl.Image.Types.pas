unit Vcl.Image.Types;

interface

uses
  System.SysUtils;

type
  /// <summary>Image processing error. See Status for the cause code.</summary>
  EImageError = class(Exception)
  strict private
    FStatus: Integer;
  public
    constructor Create(AStatus: Integer; const AMessage: string);

    /// <summary>Error code (the AStatus value of the constructor).</summary>
    property Status: Integer read FStatus;
  end;

  /// <summary>Pixel format (channel layout, bit depth).</summary>
  TImagePixelFormat = (
    pfUnknown,
    pfGray8,
    pfGrayA8,
    pfRGB8,
    pfRGBA8,
    pfBGR8,
    pfBGRA8);

  /// <summary>Image file format. ifAuto decides the format automatically.</summary>
  TImageFormat = (
    ifAuto,
    ifJPEG,
    ifPNG,
    ifBMP,
    ifTGA,
    ifWebP,
    ifTIFF,
    ifAVIF,
    ifJXL,
    ifPSD,
    ifGIF,
    ifHDR,
    ifPNM,
    ifHEIF);

  /// <summary>Kind of resampling filter.</summary>
  TResampleFilter = (
    rfNearest,
    rfBilinear,
    rfBicubic,        // = Lanczos3 (compatibility)
    rfBox,
    rfTriangle,       // = Bilinear
    rfHermite,
    rfBSpline,
    rfCatmullRom,     // GR32 TCubicKernel (B=0, C=0.5)
    rfMitchell,
    rfCosine,
    rfLanczos2,
    rfLanczos3,
    rfBlackman,
    rfHann,
    rfHamming,
    rfGaussian,
    rfSinsh,
    rfAlbrecht);

  // GR32 TSplineKernel (B-spline) alias
const
  rfSpline = rfBSpline;

type
  /// <summary>Image size, row pitch and pixel format information.</summary>
  TImageDataInfo = record
    Width: Cardinal;
    Height: Cardinal;
    Stride: Cardinal;
    Format: TImagePixelFormat;
    Premultiplied: Boolean;
  end;

  /// <summary>Pixel buffer lock information. Pixels is the address of the first pixel.</summary>
  TLockInfo = record
    Pixels: PByte;
    Stride: Cardinal;
    Width: Cardinal;
    Height: Cardinal;
    Format: TImagePixelFormat;
  end;

  TImageHandle = Pointer;

implementation

{$REGION 'uses'}
uses
  System.TypInfo;
{$ENDREGION}

const
  ResampleFilterAliases: array[0..0] of TEnumAlias = (
    (Name: 'rfSpline'; Value: Ord(rfSpline))
  );

constructor EImageError.Create(AStatus: Integer; const AMessage: string);
begin
  inherited Create(AMessage);

  FStatus := AStatus;
end;

initialization
  RegisterEnumAliases(TypeInfo(TResampleFilter), ResampleFilterAliases);

finalization
  UnregisterEnumAliases(TypeInfo(TResampleFilter), ResampleFilterAliases);

end.
