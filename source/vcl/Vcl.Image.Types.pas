unit Vcl.Image.Types;

interface

uses
  System.SysUtils;

type
  /// <summary>이미지 처리 오류. Status 로 원인 코드를 본다.</summary>
  EImageError = class(Exception)
  strict private
    FStatus: Integer;
  public
    constructor Create(AStatus: Integer; const AMessage: string);

    /// <summary>오류 코드(생성자의 AStatus 값).</summary>
    property Status: Integer read FStatus;
  end;

  /// <summary>픽셀 형식(채널 구성·비트 깊이).</summary>
  TImagePixelFormat = (
    pfUnknown,
    pfGray8,
    pfGrayA8,
    pfRGB8,
    pfRGBA8,
    pfBGR8,
    pfBGRA8);

  /// <summary>이미지 파일 형식. ifAuto 는 형식을 자동으로 정한다.</summary>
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

  /// <summary>리샘플링 필터 종류.</summary>
  TResampleFilter = (
    rfNearest,
    rfBilinear,
    rfBicubic,        // = Lanczos3 (호환성)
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
  /// <summary>이미지 크기·행 간격·픽셀 형식 정보.</summary>
  TImageDataInfo = record
    Width: Cardinal;
    Height: Cardinal;
    Stride: Cardinal;
    Format: TImagePixelFormat;
    Premultiplied: Boolean;
  end;

  /// <summary>픽셀 버퍼 잠금 정보. Pixels 는 첫 픽셀의 주소.</summary>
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
