{ The helpers of Delphi's unit of this name: the encoder for a MIME type, and names of statuses, pixel formats and
  property tags. lumi migrate puts this unit into a project that uses it; from then on it is the project's own. }
unit Winapi.GDIPUTIL;

interface

uses
  Winapi.Windows, System.SysUtils, System.TypInfo, Winapi.GDIPAPI, Winapi.GDIPOBJ;

{ the class of the encoder of AFormat ('image/png'), for TGPImage.Save; the result is its index, below 0 without one }
function GetEncoderClsid(const AFormat: string; out AClsid: TGUID): Integer;

function GetStatus(AStatus: TStatus): string;
function PixelFormatString(APixelFormat: PixelFormat): string;
{ PropertyTagDateTime … }
function GetMetaDataIDString(AId: ULONG): string;
{ PropertyTagTypeShort … }
function ValueTypeFromULONG(AType: ULONG): string;

implementation

const
  { as Delphi writes it }
  Unknown = '<UnKnown>';

function GetEncoderClsid(const AFormat: string; out AClsid: TGUID): Integer;
begin
  Result := -1;
  AClsid := Default(TGUID);

  var EncoderCount: UINT := 0;
  var EncodersSize: UINT := 0;
  if (GetImageEncodersSize(EncoderCount, EncodersSize) <> Ok) or (EncodersSize = 0) then
    Exit;

  var Encoders: PImageCodecInfo;
  GetMem(Encoders, EncodersSize);
  try
    if GetImageEncoders(EncoderCount, EncodersSize, Encoders) <> Ok then
      Exit;

    var Encoder := Encoders;
    for var I := 0 to Integer(EncoderCount) - 1 do
    begin
      if SameText(string(Encoder.MimeType), AFormat) then
      begin
        AClsid := Encoder.Clsid;
        Exit(I);
      end;
      Inc(Encoder);
    end;
  finally
    FreeMem(Encoders);
  end;
end;

function GetStatus(AStatus: TStatus): string;
begin
  if Ord(AStatus) in [Ord(Low(TStatus))..Ord(High(TStatus))] then
    Result := GetEnumName(TypeInfo(TStatus), Ord(AStatus))
  else
    Result := Unknown;
end;

function PixelFormatString(APixelFormat: PixelFormat): string;
begin
  case APixelFormat of
    PixelFormatIndexed: Result := 'PixelFormatIndexed';
    PixelFormatGDI: Result := 'PixelFormatGDI';
    PixelFormatAlpha: Result := 'PixelFormatAlpha';
    PixelFormatPAlpha: Result := 'PixelFormatPAlpha';
    PixelFormatExtended: Result := 'PixelFormatExtended';
    PixelFormatCanonical: Result := 'PixelFormatCanonical';
    PixelFormatUndefined: Result := 'PixelFormatUndefined';
    PixelFormat1bppIndexed: Result := 'PixelFormat1bppIndexed';
    PixelFormat4bppIndexed: Result := 'PixelFormat4bppIndexed';
    PixelFormat8bppIndexed: Result := 'PixelFormat8bppIndexed';
    PixelFormat16bppGrayScale: Result := 'PixelFormat16bppGrayScale';
    PixelFormat16bppRGB555: Result := 'PixelFormat16bppRGB555';
    PixelFormat16bppRGB565: Result := 'PixelFormat16bppRGB565';
    PixelFormat16bppARGB1555: Result := 'PixelFormat16bppARGB1555';
    PixelFormat24bppRGB: Result := 'PixelFormat24bppRGB';
    PixelFormat32bppRGB: Result := 'PixelFormat32bppRGB';
    PixelFormat32bppARGB: Result := 'PixelFormat32bppARGB';
    PixelFormat32bppPARGB: Result := 'PixelFormat32bppPARGB';
    PixelFormat48bppRGB: Result := 'PixelFormat48bppRGB';
    PixelFormat64bppARGB: Result := 'PixelFormat64bppARGB';
    PixelFormat64bppPARGB: Result := 'PixelFormat64bppPARGB';
    PixelFormat32bppCMYK: Result := 'PixelFormat32bppCMYK';
    PixelFormatMax: Result := 'PixelFormatMax';
  else
    Result := Unknown;
  end;
end;

function GetMetaDataIDString(AId: ULONG): string;
begin
  case AId of
    PropertyTagExifIFD: Result := 'PropertyTagExifIFD';
    PropertyTagGpsIFD: Result := 'PropertyTagGpsIFD';
    PropertyTagNewSubfileType: Result := 'PropertyTagNewSubfileType';
    PropertyTagSubfileType: Result := 'PropertyTagSubfileType';
    PropertyTagImageWidth: Result := 'PropertyTagImageWidth';
    PropertyTagImageHeight: Result := 'PropertyTagImageHeight';
    PropertyTagBitsPerSample: Result := 'PropertyTagBitsPerSample';
    PropertyTagCompression: Result := 'PropertyTagCompression';
    PropertyTagPhotometricInterp: Result := 'PropertyTagPhotometricInterp';
    PropertyTagThreshHolding: Result := 'PropertyTagThreshHolding';
    PropertyTagCellWidth: Result := 'PropertyTagCellWidth';
    PropertyTagCellHeight: Result := 'PropertyTagCellHeight';
    PropertyTagFillOrder: Result := 'PropertyTagFillOrder';
    PropertyTagDocumentName: Result := 'PropertyTagDocumentName';
    PropertyTagImageDescription: Result := 'PropertyTagImageDescription';
    PropertyTagEquipMake: Result := 'PropertyTagEquipMake';
    PropertyTagEquipModel: Result := 'PropertyTagEquipModel';
    PropertyTagStripOffsets: Result := 'PropertyTagStripOffsets';
    PropertyTagOrientation: Result := 'PropertyTagOrientation';
    PropertyTagSamplesPerPixel: Result := 'PropertyTagSamplesPerPixel';
    PropertyTagRowsPerStrip: Result := 'PropertyTagRowsPerStrip';
    PropertyTagStripBytesCount: Result := 'PropertyTagStripBytesCount';
    PropertyTagMinSampleValue: Result := 'PropertyTagMinSampleValue';
    PropertyTagMaxSampleValue: Result := 'PropertyTagMaxSampleValue';
    PropertyTagXResolution: Result := 'PropertyTagXResolution';
    PropertyTagYResolution: Result := 'PropertyTagYResolution';
    PropertyTagPlanarConfig: Result := 'PropertyTagPlanarConfig';
    PropertyTagPageName: Result := 'PropertyTagPageName';
    PropertyTagXPosition: Result := 'PropertyTagXPosition';
    PropertyTagYPosition: Result := 'PropertyTagYPosition';
    PropertyTagFreeOffset: Result := 'PropertyTagFreeOffset';
    PropertyTagFreeByteCounts: Result := 'PropertyTagFreeByteCounts';
    PropertyTagGrayResponseUnit: Result := 'PropertyTagGrayResponseUnit';
    PropertyTagGrayResponseCurve: Result := 'PropertyTagGrayResponseCurve';
    PropertyTagT4Option: Result := 'PropertyTagT4Option';
    PropertyTagT6Option: Result := 'PropertyTagT6Option';
    PropertyTagResolutionUnit: Result := 'PropertyTagResolutionUnit';
    PropertyTagPageNumber: Result := 'PropertyTagPageNumber';
    PropertyTagTransferFuncition: Result := 'PropertyTagTransferFuncition';
    PropertyTagSoftwareUsed: Result := 'PropertyTagSoftwareUsed';
    PropertyTagDateTime: Result := 'PropertyTagDateTime';
    PropertyTagArtist: Result := 'PropertyTagArtist';
    PropertyTagHostComputer: Result := 'PropertyTagHostComputer';
    PropertyTagPredictor: Result := 'PropertyTagPredictor';
    PropertyTagWhitePoint: Result := 'PropertyTagWhitePoint';
    PropertyTagPrimaryChromaticities: Result := 'PropertyTagPrimaryChromaticities';
    PropertyTagColorMap: Result := 'PropertyTagColorMap';
    PropertyTagHalftoneHints: Result := 'PropertyTagHalftoneHints';
    PropertyTagTileWidth: Result := 'PropertyTagTileWidth';
    PropertyTagTileLength: Result := 'PropertyTagTileLength';
    PropertyTagTileOffset: Result := 'PropertyTagTileOffset';
    PropertyTagTileByteCounts: Result := 'PropertyTagTileByteCounts';
    PropertyTagInkSet: Result := 'PropertyTagInkSet';
    PropertyTagInkNames: Result := 'PropertyTagInkNames';
    PropertyTagNumberOfInks: Result := 'PropertyTagNumberOfInks';
    PropertyTagDotRange: Result := 'PropertyTagDotRange';
    PropertyTagTargetPrinter: Result := 'PropertyTagTargetPrinter';
    PropertyTagExtraSamples: Result := 'PropertyTagExtraSamples';
    PropertyTagSampleFormat: Result := 'PropertyTagSampleFormat';
    PropertyTagSMinSampleValue: Result := 'PropertyTagSMinSampleValue';
    PropertyTagSMaxSampleValue: Result := 'PropertyTagSMaxSampleValue';
    PropertyTagTransferRange: Result := 'PropertyTagTransferRange';
    PropertyTagJPEGProc: Result := 'PropertyTagJPEGProc';
    PropertyTagJPEGInterFormat: Result := 'PropertyTagJPEGInterFormat';
    PropertyTagJPEGInterLength: Result := 'PropertyTagJPEGInterLength';
    PropertyTagJPEGRestartInterval: Result := 'PropertyTagJPEGRestartInterval';
    PropertyTagJPEGLosslessPredictors: Result := 'PropertyTagJPEGLosslessPredictors';
    PropertyTagJPEGPointTransforms: Result := 'PropertyTagJPEGPointTransforms';
    PropertyTagJPEGQTables: Result := 'PropertyTagJPEGQTables';
    PropertyTagJPEGDCTables: Result := 'PropertyTagJPEGDCTables';
    PropertyTagJPEGACTables: Result := 'PropertyTagJPEGACTables';
    PropertyTagYCbCrCoefficients: Result := 'PropertyTagYCbCrCoefficients';
    PropertyTagYCbCrSubsampling: Result := 'PropertyTagYCbCrSubsampling';
    PropertyTagYCbCrPositioning: Result := 'PropertyTagYCbCrPositioning';
    PropertyTagREFBlackWhite: Result := 'PropertyTagREFBlackWhite';
    PropertyTagICCProfile: Result := 'PropertyTagICCProfile';
    PropertyTagGamma: Result := 'PropertyTagGamma';
    PropertyTagICCProfileDescriptor: Result := 'PropertyTagICCProfileDescriptor';
    PropertyTagSRGBRenderingIntent: Result := 'PropertyTagSRGBRenderingIntent';
    PropertyTagImageTitle: Result := 'PropertyTagImageTitle';
    PropertyTagCopyright: Result := 'PropertyTagCopyright';
    PropertyTagResolutionXUnit: Result := 'PropertyTagResolutionXUnit';
    PropertyTagResolutionYUnit: Result := 'PropertyTagResolutionYUnit';
    PropertyTagResolutionXLengthUnit: Result := 'PropertyTagResolutionXLengthUnit';
    PropertyTagResolutionYLengthUnit: Result := 'PropertyTagResolutionYLengthUnit';
    PropertyTagPrintFlags: Result := 'PropertyTagPrintFlags';
    PropertyTagPrintFlagsVersion: Result := 'PropertyTagPrintFlagsVersion';
    PropertyTagPrintFlagsCrop: Result := 'PropertyTagPrintFlagsCrop';
    PropertyTagPrintFlagsBleedWidth: Result := 'PropertyTagPrintFlagsBleedWidth';
    PropertyTagPrintFlagsBleedWidthScale: Result := 'PropertyTagPrintFlagsBleedWidthScale';
    PropertyTagHalftoneLPI: Result := 'PropertyTagHalftoneLPI';
    PropertyTagHalftoneLPIUnit: Result := 'PropertyTagHalftoneLPIUnit';
    PropertyTagHalftoneDegree: Result := 'PropertyTagHalftoneDegree';
    PropertyTagHalftoneShape: Result := 'PropertyTagHalftoneShape';
    PropertyTagHalftoneMisc: Result := 'PropertyTagHalftoneMisc';
    PropertyTagHalftoneScreen: Result := 'PropertyTagHalftoneScreen';
    PropertyTagJPEGQuality: Result := 'PropertyTagJPEGQuality';
    PropertyTagGridSize: Result := 'PropertyTagGridSize';
    PropertyTagThumbnailFormat: Result := 'PropertyTagThumbnailFormat';
    PropertyTagThumbnailWidth: Result := 'PropertyTagThumbnailWidth';
    PropertyTagThumbnailHeight: Result := 'PropertyTagThumbnailHeight';
    PropertyTagThumbnailColorDepth: Result := 'PropertyTagThumbnailColorDepth';
    PropertyTagThumbnailPlanes: Result := 'PropertyTagThumbnailPlanes';
    PropertyTagThumbnailRawBytes: Result := 'PropertyTagThumbnailRawBytes';
    PropertyTagThumbnailSize: Result := 'PropertyTagThumbnailSize';
    PropertyTagThumbnailCompressedSize: Result := 'PropertyTagThumbnailCompressedSize';
    PropertyTagColorTransferFunction: Result := 'PropertyTagColorTransferFunction';
    PropertyTagThumbnailData: Result := 'PropertyTagThumbnailData';
    PropertyTagThumbnailImageWidth: Result := 'PropertyTagThumbnailImageWidth';
    PropertyTagThumbnailImageHeight: Result := 'PropertyTagThumbnailImageHeight';
    PropertyTagThumbnailBitsPerSample: Result := 'PropertyTagThumbnailBitsPerSample';
    PropertyTagThumbnailCompression: Result := 'PropertyTagThumbnailCompression';
    PropertyTagThumbnailPhotometricInterp: Result := 'PropertyTagThumbnailPhotometricInterp';
    PropertyTagThumbnailImageDescription: Result := 'PropertyTagThumbnailImageDescription';
    PropertyTagThumbnailEquipMake: Result := 'PropertyTagThumbnailEquipMake';
    PropertyTagThumbnailEquipModel: Result := 'PropertyTagThumbnailEquipModel';
    PropertyTagThumbnailStripOffsets: Result := 'PropertyTagThumbnailStripOffsets';
    PropertyTagThumbnailOrientation: Result := 'PropertyTagThumbnailOrientation';
    PropertyTagThumbnailSamplesPerPixel: Result := 'PropertyTagThumbnailSamplesPerPixel';
    PropertyTagThumbnailRowsPerStrip: Result := 'PropertyTagThumbnailRowsPerStrip';
    PropertyTagThumbnailStripBytesCount: Result := 'PropertyTagThumbnailStripBytesCount';
    PropertyTagThumbnailResolutionX: Result := 'PropertyTagThumbnailResolutionX';
    PropertyTagThumbnailResolutionY: Result := 'PropertyTagThumbnailResolutionY';
    PropertyTagThumbnailPlanarConfig: Result := 'PropertyTagThumbnailPlanarConfig';
    PropertyTagThumbnailResolutionUnit: Result := 'PropertyTagThumbnailResolutionUnit';
    PropertyTagThumbnailTransferFunction: Result := 'PropertyTagThumbnailTransferFunction';
    PropertyTagThumbnailSoftwareUsed: Result := 'PropertyTagThumbnailSoftwareUsed';
    PropertyTagThumbnailDateTime: Result := 'PropertyTagThumbnailDateTime';
    PropertyTagThumbnailArtist: Result := 'PropertyTagThumbnailArtist';
    PropertyTagThumbnailWhitePoint: Result := 'PropertyTagThumbnailWhitePoint';
    PropertyTagThumbnailPrimaryChromaticities: Result := 'PropertyTagThumbnailPrimaryChromaticities';
    PropertyTagThumbnailYCbCrCoefficients: Result := 'PropertyTagThumbnailYCbCrCoefficients';
    PropertyTagThumbnailYCbCrSubsampling: Result := 'PropertyTagThumbnailYCbCrSubsampling';
    PropertyTagThumbnailYCbCrPositioning: Result := 'PropertyTagThumbnailYCbCrPositioning';
    PropertyTagThumbnailRefBlackWhite: Result := 'PropertyTagThumbnailRefBlackWhite';
    PropertyTagThumbnailCopyRight: Result := 'PropertyTagThumbnailCopyRight';
    PropertyTagLuminanceTable: Result := 'PropertyTagLuminanceTable';
    PropertyTagChrominanceTable: Result := 'PropertyTagChrominanceTable';
    PropertyTagFrameDelay: Result := 'PropertyTagFrameDelay';
    PropertyTagLoopCount: Result := 'PropertyTagLoopCount';
    PropertyTagGlobalPalette: Result := 'PropertyTagGlobalPalette';
    PropertyTagIndexBackground: Result := 'PropertyTagIndexBackground';
    PropertyTagIndexTransparent: Result := 'PropertyTagIndexTransparent';
    PropertyTagPixelUnit: Result := 'PropertyTagPixelUnit';
    PropertyTagPixelPerUnitX: Result := 'PropertyTagPixelPerUnitX';
    PropertyTagPixelPerUnitY: Result := 'PropertyTagPixelPerUnitY';
    PropertyTagPaletteHistogram: Result := 'PropertyTagPaletteHistogram';
    PropertyTagExifExposureTime: Result := 'PropertyTagExifExposureTime';
    PropertyTagExifFNumber: Result := 'PropertyTagExifFNumber';
    PropertyTagExifExposureProg: Result := 'PropertyTagExifExposureProg';
    PropertyTagExifSpectralSense: Result := 'PropertyTagExifSpectralSense';
    PropertyTagExifISOSpeed: Result := 'PropertyTagExifISOSpeed';
    PropertyTagExifOECF: Result := 'PropertyTagExifOECF';
    PropertyTagExifVer: Result := 'PropertyTagExifVer';
    PropertyTagExifDTOrig: Result := 'PropertyTagExifDTOrig';
    PropertyTagExifDTDigitized: Result := 'PropertyTagExifDTDigitized';
    PropertyTagExifCompConfig: Result := 'PropertyTagExifCompConfig';
    PropertyTagExifCompBPP: Result := 'PropertyTagExifCompBPP';
    PropertyTagExifShutterSpeed: Result := 'PropertyTagExifShutterSpeed';
    PropertyTagExifAperture: Result := 'PropertyTagExifAperture';
    PropertyTagExifBrightness: Result := 'PropertyTagExifBrightness';
    PropertyTagExifExposureBias: Result := 'PropertyTagExifExposureBias';
    PropertyTagExifMaxAperture: Result := 'PropertyTagExifMaxAperture';
    PropertyTagExifSubjectDist: Result := 'PropertyTagExifSubjectDist';
    PropertyTagExifMeteringMode: Result := 'PropertyTagExifMeteringMode';
    PropertyTagExifLightSource: Result := 'PropertyTagExifLightSource';
    PropertyTagExifFlash: Result := 'PropertyTagExifFlash';
    PropertyTagExifFocalLength: Result := 'PropertyTagExifFocalLength';
    PropertyTagExifSubjectArea: Result := 'PropertyTagExifSubjectArea';
    PropertyTagExifMakerNote: Result := 'PropertyTagExifMakerNote';
    PropertyTagExifUserComment: Result := 'PropertyTagExifUserComment';
    PropertyTagExifDTSubsec: Result := 'PropertyTagExifDTSubsec';
    PropertyTagExifDTOrigSS: Result := 'PropertyTagExifDTOrigSS';
    PropertyTagExifDTDigSS: Result := 'PropertyTagExifDTDigSS';
    PropertyTagExifFPXVer: Result := 'PropertyTagExifFPXVer';
    PropertyTagExifColorSpace: Result := 'PropertyTagExifColorSpace';
    PropertyTagExifPixXDim: Result := 'PropertyTagExifPixXDim';
    PropertyTagExifPixYDim: Result := 'PropertyTagExifPixYDim';
    PropertyTagExifRelatedWav: Result := 'PropertyTagExifRelatedWav';
    PropertyTagExifInterop: Result := 'PropertyTagExifInterop';
    PropertyTagExifFlashEnergy: Result := 'PropertyTagExifFlashEnergy';
    PropertyTagExifSpatialFR: Result := 'PropertyTagExifSpatialFR';
    PropertyTagExifFocalXRes: Result := 'PropertyTagExifFocalXRes';
    PropertyTagExifFocalYRes: Result := 'PropertyTagExifFocalYRes';
    PropertyTagExifFocalResUnit: Result := 'PropertyTagExifFocalResUnit';
    PropertyTagExifSubjectLoc: Result := 'PropertyTagExifSubjectLoc';
    PropertyTagExifExposureIndex: Result := 'PropertyTagExifExposureIndex';
    PropertyTagExifSensingMethod: Result := 'PropertyTagExifSensingMethod';
    PropertyTagExifFileSource: Result := 'PropertyTagExifFileSource';
    PropertyTagExifSceneType: Result := 'PropertyTagExifSceneType';
    PropertyTagExifCfaPattern: Result := 'PropertyTagExifCfaPattern';
    PropertyTagExifCustomRendered: Result := 'PropertyTagExifCustomRendered';
    PropertyTagExifExposureMode: Result := 'PropertyTagExifExposureMode';
    PropertyTagExifWhiteBalance: Result := 'PropertyTagExifWhiteBalance';
    PropertyTagExifDigitalZoomRatio: Result := 'PropertyTagExifDigitalZoomRatio';
    PropertyTagExifFocalLengthIn35mmFilm: Result := 'PropertyTagExifFocalLengthIn35mmFilm';
    PropertyTagExifSceneCaptureType: Result := 'PropertyTagExifSceneCaptureType';
    PropertyTagExifGainControl: Result := 'PropertyTagExifGainControl';
    PropertyTagExifContrast: Result := 'PropertyTagExifContrast';
    PropertyTagExifSaturation: Result := 'PropertyTagExifSaturation';
    PropertyTagExifSharpness: Result := 'PropertyTagExifSharpness';
    PropertyTagExifDeviceSettingDesc: Result := 'PropertyTagExifDeviceSettingDesc';
    PropertyTagExifSubjectDistanceRange: Result := 'PropertyTagExifSubjectDistanceRange';
    PropertyTagExifUniqueImageID: Result := 'PropertyTagExifUniqueImageID';
    PropertyTagGpsVer: Result := 'PropertyTagGpsVer';
    PropertyTagGpsLatitudeRef: Result := 'PropertyTagGpsLatitudeRef';
    PropertyTagGpsLatitude: Result := 'PropertyTagGpsLatitude';
    PropertyTagGpsLongitudeRef: Result := 'PropertyTagGpsLongitudeRef';
    PropertyTagGpsLongitude: Result := 'PropertyTagGpsLongitude';
    PropertyTagGpsAltitudeRef: Result := 'PropertyTagGpsAltitudeRef';
    PropertyTagGpsAltitude: Result := 'PropertyTagGpsAltitude';
    PropertyTagGpsGpsTime: Result := 'PropertyTagGpsGpsTime';
    PropertyTagGpsGpsSatellites: Result := 'PropertyTagGpsGpsSatellites';
    PropertyTagGpsGpsStatus: Result := 'PropertyTagGpsGpsStatus';
    PropertyTagGpsGpsMeasureMode: Result := 'PropertyTagGpsGpsMeasureMode';
    PropertyTagGpsGpsDop: Result := 'PropertyTagGpsGpsDop';
    PropertyTagGpsSpeedRef: Result := 'PropertyTagGpsSpeedRef';
    PropertyTagGpsSpeed: Result := 'PropertyTagGpsSpeed';
    PropertyTagGpsTrackRef: Result := 'PropertyTagGpsTrackRef';
    PropertyTagGpsTrack: Result := 'PropertyTagGpsTrack';
    PropertyTagGpsImgDirRef: Result := 'PropertyTagGpsImgDirRef';
    PropertyTagGpsImgDir: Result := 'PropertyTagGpsImgDir';
    PropertyTagGpsMapDatum: Result := 'PropertyTagGpsMapDatum';
    PropertyTagGpsDestLatRef: Result := 'PropertyTagGpsDestLatRef';
    PropertyTagGpsDestLat: Result := 'PropertyTagGpsDestLat';
    PropertyTagGpsDestLongRef: Result := 'PropertyTagGpsDestLongRef';
    PropertyTagGpsDestLong: Result := 'PropertyTagGpsDestLong';
    PropertyTagGpsDestBearRef: Result := 'PropertyTagGpsDestBearRef';
    PropertyTagGpsDestBear: Result := 'PropertyTagGpsDestBear';
    PropertyTagGpsDestDistRef: Result := 'PropertyTagGpsDestDistRef';
    PropertyTagGpsDestDist: Result := 'PropertyTagGpsDestDist';
    PropertyTagGpsProcessingMethod: Result := 'PropertyTagGpsProcessingMethod';
    PropertyTagGpsAreaInformation: Result := 'PropertyTagGpsAreaInformation';
    PropertyTagGpsDate: Result := 'PropertyTagGpsDate';
    PropertyTagGpsDifferential: Result := 'PropertyTagGpsDifferential';
  else
    Result := Unknown;
  end;
end;

function ValueTypeFromULONG(AType: ULONG): string;
begin
  case AType of
    { in the range of the types, but none }
    0, 6, 8: Result := 'Nothing';
    PropertyTagTypeByte: Result := 'PropertyTagTypeByte';
    PropertyTagTypeASCII: Result := 'PropertyTagTypeASCII';
    PropertyTagTypeShort: Result := 'PropertyTagTypeShort';
    PropertyTagTypeLong: Result := 'PropertyTagTypeLong';
    PropertyTagTypeRational: Result := 'PropertyTagTypeRational';
    PropertyTagTypeUndefined: Result := 'PropertyTagTypeUndefined';
    PropertyTagTypeSLONG: Result := 'PropertyTagTypeSLONG';
    PropertyTagTypeSRational: Result := 'PropertyTagTypeSRational';
  else
    Result := Unknown;
  end;
end;

end.
