unit Vcl.Imaging.jpeg;

{ Delphi's TJPEGImage on the platform's picture (TImageGraphic, WIC): it saves JPEG, with CompressionQuality.
  A program that uses this unit gets a TJPEGImage in a TPicture for .jpg and .jpeg.

  What was read is written back byte for byte as long as neither the picture nor CompressionQuality changes: no quality
  is lost by saving again. Not here: ProgressiveEncoding, Performance, Scale, Smoothing, Grayscale and PixelFormat - the
  encoder has no such choice, or the picture is always read whole. }

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  Vcl.Graphics,
  Vcl.Image,
  Vcl.Image.Bridge.Graphic;
{$ENDREGION}

type
  TJPEGQualityRange = 1..100;

  TJPEGImage = class(TImageGraphic)
  private
    { the JPEG as it was read or last compressed; empty: to be compressed }
    FEncoded: TBytes;
    FQuality: TJPEGQualityRange;
    procedure SetCompressionQuality(AValue: TJPEGQualityRange);
    function GetImageToChange: IImage;
  public
    constructor Create; override;
    class function CanLoadFromStream(Stream: TStream): Boolean; override;
    procedure Assign(Source: TPersistent); override;
    procedure LoadFromStream(Stream: TStream); override;
    procedure LoadFromFile(const Filename: string); override;
    { JPEG, whatever the file's extension is }
    procedure SaveToStream(Stream: TStream); override;
    procedure SaveToFile(const Filename: string); override;
    { compresses the picture now, with CompressionQuality: it is what the JPEG holds from then on }
    procedure Compress;
    { compresses when there is no JPEG of the picture yet (saving does it by itself) }
    procedure JPEGNeeded;
    { 1 (small) to 100 (good). A new value compresses again on saving - Delphi's leaves a JPEG that was read as it is
      until Compress is called }
    property CompressionQuality: TJPEGQualityRange read FQuality write SetCompressionQuality;
    { asked for, it may be changed: the picture is compressed again on saving }
    property Image: IImage read GetImageToChange;
  end;

  TJPEGDefaults = record
    CompressionQuality: TJPEGQualityRange;
  end;

var
  { what a new TJPEGImage starts with }
  JPEGDefaults: TJPEGDefaults = (CompressionQuality: 90);

implementation

{$REGION 'uses'}
uses
  Vcl.Image.Types,
  { its formats are registered before the ones below, which win }
  Vcl.Image.Bridge.Registrar;
{$ENDREGION}

function IsJpeg(const AData: TBytes): Boolean;
begin
  Result := (Length(AData) > 2) and (AData[0] = $FF) and (AData[1] = $D8) and (AData[2] = $FF);
end;

constructor TJPEGImage.Create;
begin
  inherited Create;
  FQuality := JPEGDefaults.CompressionQuality;
end;

class function TJPEGImage.CanLoadFromStream(Stream: TStream): Boolean;
begin
  var Start := Stream.Position;
  var Head: TBytes;
  SetLength(Head, 3);
  Result := (Stream.Read(Head[0], 3) = 3) and IsJpeg(Head);
  Stream.Position := Start;
end;

procedure TJPEGImage.Assign(Source: TPersistent);
begin
  var Before := inherited Image;
  inherited Assign(Source);
  if Source is TJPEGImage then
  begin
    FEncoded := TJPEGImage(Source).FEncoded;
    FQuality := TJPEGImage(Source).FQuality;
  end
  else if inherited Image <> Before then
    FEncoded := nil;
end;

procedure TJPEGImage.LoadFromStream(Stream: TStream);
begin
  var Data: TBytes;
  SetLength(Data, Stream.Size - Stream.Position);
  if Length(Data) > 0 then
    Stream.ReadBuffer(Data[0], Length(Data));
  var Copy := TBytesStream.Create(Data);
  try
    inherited LoadFromStream(Copy);
  finally
    Copy.Free;
  end;
  { another format is read too; it is a JPEG once saved }
  FEncoded := if IsJpeg(Data) then Data else nil;
end;

procedure TJPEGImage.LoadFromFile(const Filename: string);
begin
  var Source := TFileStream.Create(Filename, fmOpenRead or fmShareDenyWrite);
  try
    LoadFromStream(Source);
  finally
    Source.Free;
  end;
end;

procedure TJPEGImage.Compress;
begin
  if Empty then
    Exit;
  var Target := TBytesStream.Create;
  try
    inherited Image.SaveToStream(Target, ifJPEG, FQuality);
    FEncoded := System.Copy(Target.Bytes, 0, Target.Size);
  finally
    Target.Free;
  end;
end;

procedure TJPEGImage.JPEGNeeded;
begin
  if Length(FEncoded) = 0 then
    Compress;
end;

procedure TJPEGImage.SaveToStream(Stream: TStream);
begin
  JPEGNeeded;
  if Length(FEncoded) > 0 then
    Stream.WriteBuffer(FEncoded[0], Length(FEncoded));
end;

procedure TJPEGImage.SaveToFile(const Filename: string);
begin
  { compressed first: a failure leaves no half-written file }
  JPEGNeeded;
  if Length(FEncoded) = 0 then
    Exit;
  var Target := TFileStream.Create(Filename, fmCreate);
  try
    Target.WriteBuffer(FEncoded[0], Length(FEncoded));
  finally
    Target.Free;
  end;
end;

procedure TJPEGImage.SetCompressionQuality(AValue: TJPEGQualityRange);
begin
  if FQuality = AValue then
    Exit;
  FQuality := AValue;
  if not Empty then
    FEncoded := nil;
end;

function TJPEGImage.GetImageToChange: IImage;
begin
  FEncoded := nil;
  Result := inherited Image;
end;

initialization
  TPicture.RegisterFileFormat('jpg', 'JPEG Image File', TJPEGImage);
  TPicture.RegisterFileFormat('jpeg', 'JPEG Image File', TJPEGImage);
  System.Classes.RegisterClass(TJPEGImage);

finalization
  TPicture.UnregisterGraphicClass(TJPEGImage);
  System.Classes.UnRegisterClass(TJPEGImage);

end.
