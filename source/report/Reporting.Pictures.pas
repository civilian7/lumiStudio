unit Reporting.Pictures;

{ The pictures of a report are PNG, JPEG, GIF or BMP, for every file it is saved to can have these. Others that Windows
  reads (WebP, TIFF, icons, and the photos of a telephone where their codec is installed) become PNG. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

{ ABytes itself when it is of the four, a PNG of the first picture in it, or nil when nothing can be read }
function ReportUsualPicture(const ABytes: TBytes): TBytes;
{ for a message: 'WEBP', or '' when the bytes are of no kind that is known }
function ReportPictureKindName(const ABytes: TBytes): string;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.ImageFiles,
  Winapi.Windows,
  Winapi.ActiveX,
  Winapi.Wincodec;
{$ENDREGION}

const
  UsualKinds = [ikPng, ikJpeg, ikGif, ikBmp];

{ the interfaces live here: gone before COM is closed }
function EncodeAsPng(const ABytes: TBytes; ATarget: TStream): Boolean;
begin
  Result := False;
  var Factory: IWICImagingFactory;
  if Failed(CoCreateInstance(CLSID_WICImagingFactory, nil, CLSCTX_INPROC_SERVER, IWICImagingFactory, Factory)) then
    Exit;
  var Source: IWICStream;
  if Failed(Factory.CreateStream(Source)) or Failed(Source.InitializeFromMemory(@ABytes[0], Length(ABytes))) then
    Exit;
  var Decoder: IWICBitmapDecoder;
  if Failed(Factory.CreateDecoderFromStream(Source, TGUID.Empty, WICDecodeMetadataCacheOnDemand, Decoder)) then
    Exit;
  var Frame: IWICBitmapFrameDecode;
  var Converter: IWICFormatConverter;
  if Failed(Decoder.GetFrame(0, Frame)) or Failed(Factory.CreateFormatConverter(Converter)) or
    Failed(Converter.Initialize(Frame, GUID_WICPixelFormat32bppBGRA, WICBitmapDitherTypeNone, nil, 0,
    WICBitmapPaletteTypeCustom)) then
    Exit;
  var PixelWidth, PixelHeight: UINT;
  if Failed(Converter.GetSize(PixelWidth, PixelHeight)) then
    Exit;

  var Target := TStreamAdapter.Create(ATarget, soReference) as IStream;
  var Encoder: IWICBitmapEncoder;
  var Written: IWICBitmapFrameEncode;
  var Options: IPropertyBag2;
  if Failed(Factory.CreateEncoder(GUID_ContainerFormatPng, TGUID.Empty, Encoder)) or
    Failed(Encoder.Initialize(Target, WICBitmapEncoderNoCache)) or Failed(Encoder.CreateNewFrame(Written, Options)) or
    Failed(Written.Initialize(Options)) or Failed(Written.SetSize(PixelWidth, PixelHeight)) then
    Exit;
  var Format := GUID_WICPixelFormat32bppBGRA;
  Result := Succeeded(Written.SetPixelFormat(Format)) and Succeeded(Written.WriteSource(Converter, nil)) and
    Succeeded(Written.Commit) and Succeeded(Encoder.Commit);
end;

function ReportUsualPicture(const ABytes: TBytes): TBytes;
begin
  if ImageFileKindOf(ABytes) in UsualKinds then
    Exit(ABytes);
  Result := nil;
  if ABytes = nil then
    Exit;

  var Target := autofree TBytesStream.Create;
  { S_FALSE and a mode already chosen are both fine: COM is there }
  var Opened := CoInitializeEx(nil, COINIT_MULTITHREADED);
  try
    if EncodeAsPng(ABytes, Target) then
      Result := Copy(Target.Bytes, 0, Target.Size);
  finally
    if Succeeded(Opened) then
      CoUninitialize;
  end;
end;

function ReportPictureKindName(const ABytes: TBytes): string;
begin
  Result := ImageFileExtension(ImageFileKindOf(ABytes)).Substring(1).ToUpper;
end;

end.
