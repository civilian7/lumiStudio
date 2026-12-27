unit Reporting.Pictures;

{ The pictures of a report are PNG, JPEG, GIF or BMP, for every file it is saved to can have these. Others that Windows
  reads (WebP, TIFF, icons, and the photos of a telephone where their codec is installed) become PNG. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  TReportSvg = record
    { its root without a width and height of its own: it fills what it is drawn into }
    Text: string;
    { at 96 dots an inch }
    Width, Height: Double;
    { the elements in it that are not drawn, 'text, style' }
    Missing: string;
  end;

{ False: something else, or without a size. An SVG is drawn when its size on the paper is known }
function ReadReportSvg(const ABytes: TBytes; out ASvg: TReportSvg): Boolean;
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

{$REGION 'SVG'}
type
  TSvgAttribute = record
    Name, Value: string;
  end;

const
  Blanks = [' ', #9, #10, #13];

function WithoutComments(const AText: string): string;
begin
  Result := AText;
  var Start := Result.IndexOf('<!--');
  while Start >= 0 do
  begin
    var Finish := Result.IndexOf('-->', Start);
    if Finish < 0 then
      Exit;
    Result := Result.Remove(Start, Finish + 3 - Start);
    Start := Result.IndexOf('<!--', Start);
  end;
end;

{ ATag: between '<svg' and its '>' }
function AttributesOf(const ATag: string): TArray<TSvgAttribute>;
begin
  Result := nil;
  var Place := 1;
  while Place <= Length(ATag) do
  begin
    var Equals := Pos('=', ATag, Place);
    if Equals = 0 then
      Exit;
    var Quote := Equals + 1;
    while (Quote <= Length(ATag)) and CharInSet(ATag[Quote], Blanks) do
      Inc(Quote);
    if (Quote > Length(ATag)) or not CharInSet(ATag[Quote], ['"', '''']) then
      Exit;
    var Finish := Pos(string(ATag[Quote]), ATag, Quote + 1);
    if Finish = 0 then
      Exit;

    var Attribute: TSvgAttribute;
    Attribute.Name := Trim(Copy(ATag, Place, Equals - Place));
    Attribute.Value := Copy(ATag, Quote + 1, Finish - Quote - 1);
    Result := Result + [Attribute];
    Place := Finish + 1;
  end;
end;

{ in dots of 96 an inch; 0: none, or a part of what is around it }
function LengthOf(const AValue: string): Double;
const
  Units: array[0..6] of string = ('px', 'pt', 'pc', 'mm', 'cm', 'in', 'em');
  Dots: array[0..6] of Double = (1, 96 / 72, 16, 96 / 25.4, 96 / 2.54, 96, 16);
begin
  var Text := Trim(AValue).ToLower;
  var Unit_: Double := 1;
  for var I := 0 to High(Units) do
    if Text.EndsWith(Units[I]) then
    begin
      Unit_ := Dots[I];
      Text := Trim(Copy(Text, 1, Length(Text) - 2));
      Break;
    end;
  Result := StrToFloatDef(Text, 0, TFormatSettings.Invariant) * Unit_;
  if Result < 0 then
    Result := 0;
end;

function HasElement(const AText, AName: string): Boolean;
begin
  var Place := Pos('<' + AName, AText);
  while Place > 0 do
  begin
    var After := Place + Length(AName) + 1;
    if (After <= Length(AText)) and CharInSet(AText[After], Blanks + ['>', '/']) then
      Exit(True);
    Place := Pos('<' + AName, AText, After);
  end;
  Result := False;
end;

{ <use href="#a"/>: Direct2D knows xlink:href only }
function HasPlainLink(const AText: string): Boolean;
begin
  var Place := Pos(' href=', AText);
  while Place > 0 do
  begin
    var Start := Place;
    while (Start > 1) and (AText[Start] <> '<') do
      Dec(Start);
    { an <a> is a link to somewhere else }
    if Copy(AText, Start, 3) <> '<a ' then
      Exit(True);
    Place := Pos(' href=', AText, Place + 1);
  end;
  Result := False;
end;

function ReadReportSvg(const ABytes: TBytes; out ASvg: TReportSvg): Boolean;
const
  { Direct2D leaves these out }
  NotDrawn: array[0..7] of string = ('text', 'style', 'symbol', 'filter', 'mask', 'pattern', 'marker', 'foreignObject');
begin
  Result := False;
  ASvg := Default(TReportSvg);
  if (Length(ABytes) < 10) or (ImageFileKindOf(ABytes) <> ikUnknown) then
    Exit;

  { a text that begins with a tag, whatever its encoding }
  var First := 0;
  if ABytes[0] in [$EF, $FE, $FF] then
    First := if ABytes[0] = $EF then 3 else 2;
  while (First < High(ABytes)) and (ABytes[First] in [0, 9, 10, 13, 32]) do
    Inc(First);
  if ABytes[First] <> Ord('<') then
    Exit;
  var Encoding: TEncoding := nil;
  var Mark := TEncoding.GetBufferEncoding(ABytes, Encoding, TEncoding.UTF8);
  var Text := WithoutComments(Encoding.GetString(ABytes, Mark, Length(ABytes) - Mark));

  { svg is its first element: before it are <?xml?> and <!DOCTYPE> only }
  var Start := 1;
  while (Start < Length(Text)) and not ((Text[Start] = '<') and CharInSet(Text[Start + 1], ['a'..'z', 'A'..'Z'])) do
    Inc(Start);
  if (Copy(Text, Start, 4) <> '<svg') or not CharInSet(Text[Start + 4], Blanks + ['>']) then
    Exit;
  var Finish := Start + 4;
  var Quote := #0;
  while (Finish <= Length(Text)) and ((Quote <> #0) or (Text[Finish] <> '>')) do
  begin
    if Quote <> #0 then
    begin
      if Text[Finish] = Quote then
        Quote := #0;
    end
    else if CharInSet(Text[Finish], ['"', '''']) then
      Quote := Text[Finish];
    Inc(Finish);
  end;
  if Finish > Length(Text) then
    Exit;

  var Tag := Copy(Text, Start + 4, Finish - Start - 4);
  var Box := '';
  var Keeps := '';
  var Others := '';
  for var Attribute in AttributesOf(Tag) do
    if Attribute.Name = 'width' then
      ASvg.Width := LengthOf(Attribute.Value)
    else if Attribute.Name = 'height' then
      ASvg.Height := LengthOf(Attribute.Value)
    else if Attribute.Name = 'viewBox' then
      Box := Attribute.Value
    else if Attribute.Name = 'preserveAspectRatio' then
      Keeps := Attribute.Value
    else
      Others := Others + ' ' + Attribute.Name + '="' + Attribute.Value.Replace('"', '&quot;') + '"';

  { without a width and a height it is as large as its viewBox; with one of them, the other follows }
  var BoxWidth: Double := 0;
  var BoxHeight: Double := 0;
  var Parts := Box.Replace(',', ' ').Replace(#9, ' ').Replace(#10, ' ').Replace(#13, ' ').Split([' '],
    TStringSplitOptions.ExcludeEmpty);
  if Length(Parts) = 4 then
  begin
    BoxWidth := StrToFloatDef(Parts[2], 0, TFormatSettings.Invariant);
    BoxHeight := StrToFloatDef(Parts[3], 0, TFormatSettings.Invariant);
  end;
  if (BoxWidth > 0) and (BoxHeight > 0) then
  begin
    if (ASvg.Width = 0) and (ASvg.Height = 0) then
    begin
      ASvg.Width := BoxWidth;
      ASvg.Height := BoxHeight;
    end
    else if ASvg.Width = 0 then
      ASvg.Width := ASvg.Height * BoxWidth / BoxHeight
    else if ASvg.Height = 0 then
      ASvg.Height := ASvg.Width * BoxHeight / BoxWidth;
  end;
  if (ASvg.Width <= 0) or (ASvg.Height <= 0) then
    Exit;

  if (BoxWidth <= 0) or (BoxHeight <= 0) then
  begin
    BoxWidth := ASvg.Width;
    BoxHeight := ASvg.Height;
    Box := Format('0 0 %.6g %.6g', [BoxWidth, BoxHeight], TFormatSettings.Invariant);
  end;
  { of the drawing's own shape: it may be stretched with its frame }
  if Abs(ASvg.Width * BoxHeight / (ASvg.Height * BoxWidth) - 1) < 0.01 then
    Keeps := 'none';
  if Keeps <> '' then
    Others := Others + ' preserveAspectRatio="' + Keeps + '"';
  ASvg.Text := Copy(Text, 1, Start + 3) + Others + ' viewBox="' + Box + '"' + (if Tag.EndsWith('/') then '/' else '') +
    Copy(Text, Finish, MaxInt);

  for var Name in NotDrawn do
    if HasElement(ASvg.Text, Name) then
      ASvg.Missing := ASvg.Missing + (if ASvg.Missing = '' then '' else ', ') + Name;
  if HasPlainLink(ASvg.Text) then
    ASvg.Missing := ASvg.Missing + (if ASvg.Missing = '' then '' else ', ') + 'href';
  Result := True;
end;
{$ENDREGION}

function ReportPictureKindName(const ABytes: TBytes): string;
begin
  Result := ImageFileExtension(ImageFileKindOf(ABytes)).Substring(1).ToUpper;
end;

end.
