unit Reporting.Pdf;

{ A report's pages as a PDF: vector marks, texts that can be searched and copied, the glyphs used embedded (TrueType
  outlines), JPEG pictures as they are; if asked a password (Reporting.PdfCrypt), a file for keeping (PDF/A) and files
  in it (Reporting.PdfArchive). No printer driver and no library. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Reporting.Model,
  Reporting.Fonts,
  Reporting.Pages,
  Reporting.PdfCrypt,
  Reporting.PdfArchive;
{$ENDREGION}

type
  EReportPdf = class(Exception);

  { how a PDF is written, besides its pages }
  TReportPdfOptions = record
    Protection: TReportPdfProtection;
    { PDF/A-2b, or 3b with files in it: it looks the same wherever and whenever it is opened. Not with a password }
    Archive: Boolean;
    Attachments: TArray<TReportPdfAttachment>;
    class function Default: TReportPdfOptions; static;
  end;

  { a face in a file: the glyphs drawn with it, and what each stands for }
  TPdfFont = class
  public
    Face: TReportFace;
    Resource: string;
    ObjectNumber: Integer;
    { glyph -> the text it was written for: a character, or the letters of a ligature }
    Glyphs: TDictionary<Integer, string>;
    constructor Create(AFace: TReportFace);
    destructor Destroy; override;
    { False: the glyph already stands for another text in this file - a reader copies the first }
    function Use(AGlyph: Integer; const AText: string): Boolean;
  end;

  { The file itself: its objects and streams, the faces and pictures in it, the password. What knows the pages (a
    report's marks; a canvas, Vcl.PrintPdf) writes their content and hands each over: Start, the pages, Finish. One
    writer of PDF for all of them. Lengths are points, and a page's content begins at its lower left corner. }
  TPdfFile = class
  private type
    TPicture = record
      Number: Integer;
      { a file's bytes (JPEG, PNG...), or pixels: three bytes a dot, and its transparency if it has any }
      Bytes: TBytes;
      Width, Height: Integer;
      Alphas: TBytes;
      Decoded: Boolean;
    end;
  private
    FStream: TStream;
    FStart: Int64;
    FOffsets: TList<Int64>;
    FFonts: TObjectDictionary<TReportFace, TPdfFont>;
    { in the order first used: the same pages give the same file }
    FFontOrder: TList<TPdfFont>;
    FAlphas: TList<Byte>;
    FPictures: TList<TPicture>;
    FMore: TDictionary<string, string>;
    FKids: string;
    FPageNumbers: TList<Integer>;
    FCatalog, FPageTree, FInformation, FResources: Integer;
    { nil: not protected }
    FCipher: TPdfCipher;
    FTitle, FAuthor, FSubject, FKeywords: string;
    FCreated: TDateTime;
    FArchive: Boolean;
    FAttachments: TArray<TReportPdfAttachment>;
    { the catalog's entries for them }
    function WriteAttachments(const AMoment: string): string;
    procedure WriteFont(AFont: TPdfFont);
    procedure WritePicture(const APicture: TPicture);
  protected
    { the bookmarks, written when the pages are; 0: none }
    function WriteOutline: Integer; virtual;
  public
    constructor Create(AStream: TStream; const AProtection: TReportPdfProtection);
    destructor Destroy; override;
    { a string of an object, in hexadecimal }
    function StringText(const ABytes: TBytes): string;
    procedure Put(const AText: string);
    procedure PutBytes(const ABytes: TBytes);
    { an object's number, written later }
    function Reserve: Integer;
    procedure BeginObject(ANumber: Integer);
    procedure PutStream(ANumber: Integer; const AEntries: string; const ABytes: TBytes; ACompress: Boolean = True);
    function FontOf(AFace: TReportFace): TPdfFont;
    function ColorText(AColor: TReportColor; AStroke: Boolean): string;
    { "/A128 gs " for a colour that is not solid, else nothing }
    function AlphaText(AColor: TReportColor): string;
    { the name of the state that paints with this much of 255: "A128" }
    function Alpha(AValue: Byte): string;
    { a picture's file; the answer is its place in the pages' resources: /I<answer> }
    function AddPicture(const ABytes: TBytes): Integer;
    { pixels: AColors three bytes a dot (red, green, blue), AAlphas one, or nil where nothing shows through }
    function AddPixels(AWidth, AHeight: Integer; const AColors, AAlphas: TBytes): Integer;
    { one more thing the pages draw by name: AKind XObject, Shading, Pattern or ExtGState }
    procedure AddResource(const AKind, AName: string; ANumber: Integer);
    procedure Start;
    { a page's two objects; its content may use fonts not yet known when it is reserved }
    function ReservePage: Integer;
    procedure WritePage(ANumber: Integer; AWidth, AHeight: Double; const AContent: string;
      const AAnnotations: string = '');
    { in the file, listed by its name }
    procedure Attach(const AAttachment: TReportPdfAttachment);
    procedure Finish;
    { every page's resources: one dictionary }
    property ResourcesNumber: Integer read FResources;
    property PageNumbers: TList<Integer> read FPageNumbers;
    property Title: string read FTitle write FTitle;
    property Author: string read FAuthor write FAuthor;
    property Subject: string read FSubject write FSubject;
    property Keywords: string read FKeywords write FKeywords;
    { when the file says it was made; 0: now }
    property Created: TDateTime read FCreated write FCreated;
    { PDF/A; said before Start }
    property Archive: Boolean read FArchive write FArchive;
  end;

{ a number as a file writes it: a point, three places at most }
function PdfNumber(AValue: Double): string;

type
  TReportPdf = class
  public
    class procedure SaveToStream(APages: TReportPages; AStream: TStream); overload; static;
    class procedure SaveToStream(APages: TReportPages; AStream: TStream; const AProtection: TReportPdfProtection);
      overload; static;
    class procedure SaveToFile(APages: TReportPages; const AFileName: string); overload; static;
    class procedure SaveToStream(APages: TReportPages; AStream: TStream; const AOptions: TReportPdfOptions); overload;
      static;
    class procedure SaveToFile(APages: TReportPages; const AFileName: string; const AProtection: TReportPdfProtection);
      overload; static;
    class procedure SaveToFile(APages: TReportPages; const AFileName: string; const AOptions: TReportPdfOptions); overload;
      static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.DateUtils,
  System.Hash,
  System.Lang,
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  Winapi.ActiveX,
  Winapi.Wincodec,
  {$ELSE}
  Reporting.PictureFiles,
  {$ENDIF}
  System.ZLib;
{$ENDREGION}

resourcestring
  SPdfArchiveNoPassword = 'PDF/A 문서에는 암호나 권한 제한을 걸 수 없습니다';
  SPdfAttachmentTwice = '이름이 같은 첨부 파일이 있습니다: %s';

const
  PointsPerMm = 72 / 25.4;
  { how far a slanted face leans: 12 degrees }
  Slant = 0.2126;

type
  { a report's pages into the file }
  TPdfWriter = class(TPdfFile)
  private
    FPages: TReportPages;
    { where each of the pages' images is among the file's pictures; -1: not in it }
    FPictureOf: TArray<Integer>;
    function PageContent(APage: TReportPage): string;
    procedure WriteTextMark(ABuilder: TStringBuilder; APage: TReportPage; const AMark: TReportMark);
  protected
    function WriteOutline: Integer; override;
  public
    constructor Create(APages: TReportPages; AStream: TStream; const AProtection: TReportPdfProtection);
    procedure Write(const AOptions: TReportPdfOptions);
  end;

class function TReportPdfOptions.Default: TReportPdfOptions;
begin
  Result.Protection := TReportPdfProtection.None;
  Result.Archive := False;
  Result.Attachments := nil;
end;

function Num(AValue: Double): string;
begin
  Result := FloatToStrF(RoundTo(AValue, -3), ffGeneral, 12, 0, TFormatSettings.Invariant);
  if Pos('E', Result) > 0 then
    Result := '0';
end;

function PdfNumber(AValue: Double): string;
begin
  Result := Num(AValue);
end;

{ a text outside the pages (the title): UTF-16 with its mark }
function TitleBytes(const AText: string): TBytes;
begin
  Result := TBytes.Create($FE, $FF) + TEncoding.BigEndianUnicode.GetBytes(AText);
end;

{$REGION 'pictures'}
{$IFDEF MSWINDOWS}
{ the interfaces live here: gone before COM is closed }
function ReadPicture(const ABytes: TBytes; out AWidth, AHeight: Integer; out AColors, AAlphas: TBytes): Boolean;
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
  Converter.GetSize(PixelWidth, PixelHeight);
  AWidth := PixelWidth;
  AHeight := PixelHeight;
  var Pixels: TBytes;
  SetLength(Pixels, AWidth * AHeight * 4);
  if Failed(Converter.CopyPixels(nil, AWidth * 4, Length(Pixels), @Pixels[0])) then
    Exit;

  SetLength(AColors, AWidth * AHeight * 3);
  SetLength(AAlphas, AWidth * AHeight);
  var Transparent := False;
  for var I := 0 to AWidth * AHeight - 1 do
  begin
    AColors[I * 3] := Pixels[I * 4 + 2];
    AColors[I * 3 + 1] := Pixels[I * 4 + 1];
    AColors[I * 3 + 2] := Pixels[I * 4];
    AAlphas[I] := Pixels[I * 4 + 3];
    Transparent := Transparent or (AAlphas[I] <> 255);
  end;
  if not Transparent then
    AAlphas := nil;
  Result := True;
end;

{ any picture Windows reads: its colours, and its transparency if it has any }
function DecodePicture(const ABytes: TBytes; out AWidth, AHeight: Integer; out AColors, AAlphas: TBytes): Boolean;
begin
  { S_FALSE and a mode already chosen are both fine: COM is there }
  var Opened := CoInitializeEx(nil, COINIT_MULTITHREADED);
  try
    Result := ReadPicture(ABytes, AWidth, AHeight, AColors, AAlphas);
  finally
    if Succeeded(Opened) then
      CoUninitialize;
  end;
end;
{$ELSE}
{ of a JPEG only the size }
function DecodePicture(const ABytes: TBytes; out AWidth, AHeight: Integer; out AColors, AAlphas: TBytes): Boolean;
begin
  Result := ReadPictureFile(ABytes, AWidth, AHeight, AColors, AAlphas);
end;

{ is it Adobe's (Photoshop)? Its JPEG of four colours holds them the other way round, 255 is no ink }
function IsAdobeJpeg(const ABytes: TBytes): Boolean;
begin
  Result := False;
  var Place := 2;
  while (Place + 9 < Length(ABytes)) and (ABytes[Place] = $FF) and (ABytes[Place + 1] <> $DA) do
  begin
    if (ABytes[Place + 1] = $EE) and (TEncoding.ANSI.GetString(ABytes, Place + 4, 5) = 'Adobe') then
      Exit(True);
    Inc(Place, 2 + (ABytes[Place + 2] shl 8) + ABytes[Place + 3]);
  end;
end;
{$ENDIF}

{ a JPEG's colours: 1 or 3 go into the PDF as they are }
function JpegChannels(const ABytes: TBytes): Integer;
begin
  Result := 0;
  if (Length(ABytes) < 4) or (ABytes[0] <> $FF) or (ABytes[1] <> $D8) then
    Exit;
  var Place := 2;
  while Place + 9 < Length(ABytes) do
  begin
    if ABytes[Place] <> $FF then
      Exit;
    if (ABytes[Place + 1] in [$C0..$CF]) and not (ABytes[Place + 1] in [$C4, $C8, $CC]) then
      Exit(ABytes[Place + 9]);
    Inc(Place, 2 + (ABytes[Place + 2] shl 8) + ABytes[Place + 3]);
  end;
end;
{$ENDREGION}

{$REGION 'TPdfFont'}
constructor TPdfFont.Create(AFace: TReportFace);
begin
  inherited Create;
  Face := AFace;
  Glyphs := TDictionary<Integer, string>.Create;
end;

destructor TPdfFont.Destroy;
begin
  Glyphs.Free;
  inherited;
end;

function TPdfFont.Use(AGlyph: Integer; const AText: string): Boolean;
begin
  var Known: string;
  if Glyphs.TryGetValue(AGlyph, Known) then
    Exit(Known = AText);
  Glyphs.Add(AGlyph, AText);
  Result := True;
end;
{$ENDREGION}

{$REGION 'TPdfFile'}
constructor TPdfFile.Create(AStream: TStream; const AProtection: TReportPdfProtection);
begin
  inherited Create;
  if AProtection.IsNeeded then
    FCipher := TPdfCipher.Create(AProtection);
  FStream := AStream;
  FStart := AStream.Position;
  FOffsets := TList<Int64>.Create;
  FFonts := TObjectDictionary<TReportFace, TPdfFont>.Create([doOwnsValues]);
  FFontOrder := TList<TPdfFont>.Create;
  FAlphas := TList<Byte>.Create;
  FPictures := TList<TPicture>.Create;
  FMore := TDictionary<string, string>.Create;
  FPageNumbers := TList<Integer>.Create;
end;

destructor TPdfFile.Destroy;
begin
  FPageNumbers.Free;
  FMore.Free;
  FPictures.Free;
  FAlphas.Free;
  FFontOrder.Free;
  FFonts.Free;
  FOffsets.Free;
  FCipher.Free;
  inherited;
end;

function TPdfFile.StringText(const ABytes: TBytes): string;
begin
  Result := '<' + HexOf(if FCipher = nil then ABytes else FCipher.Encrypt(ABytes)) + '>';
end;

procedure TPdfFile.PutBytes(const ABytes: TBytes);
begin
  if Length(ABytes) > 0 then
    FStream.WriteBuffer(ABytes[0], Length(ABytes));
end;

procedure TPdfFile.Put(const AText: string);
begin
  PutBytes(TEncoding.ASCII.GetBytes(AText));
end;

function TPdfFile.Reserve: Integer;
begin
  Result := FOffsets.Add(0) + 1;
end;

procedure TPdfFile.BeginObject(ANumber: Integer);
begin
  FOffsets[ANumber - 1] := FStream.Position - FStart;
  Put(IntToStr(ANumber) + ' 0 obj'#10);
end;

procedure TPdfFile.PutStream(ANumber: Integer; const AEntries: string; const ABytes: TBytes; ACompress: Boolean);
begin
  var Written := ABytes;
  var Filter := '';
  if ACompress and (Length(ABytes) > 0) then
  begin
    ZCompress(ABytes, Written);
    Filter := '/Filter/FlateDecode';
  end;
  { compressed first: what is encrypted does not compress }
  if FCipher <> nil then
    Written := FCipher.Encrypt(Written);
  BeginObject(ANumber);
  Put(Format('<<%s%s/Length %d>>'#10'stream'#10, [AEntries, Filter, Length(Written)]));
  PutBytes(Written);
  Put(#10'endstream'#10'endobj'#10);
end;

function TPdfFile.FontOf(AFace: TReportFace): TPdfFont;
begin
  if FFonts.TryGetValue(AFace, Result) then
    Exit;
  Result := TPdfFont.Create(AFace);
  Result.Resource := 'F' + IntToStr(FFonts.Count + 1);
  Result.ObjectNumber := Reserve;
  FFonts.Add(AFace, Result);
  FFontOrder.Add(Result);
end;

function TPdfFile.ColorText(AColor: TReportColor; AStroke: Boolean): string;
begin
  Result := Format('%s %s %s %s ', [Num(((AColor shr 16) and $FF) / 255), Num(((AColor shr 8) and $FF) / 255),
    Num((AColor and $FF) / 255), if AStroke then 'RG' else 'rg']);
end;

function TPdfFile.Alpha(AValue: Byte): string;
begin
  if FAlphas.IndexOf(AValue) < 0 then
    FAlphas.Add(AValue);
  Result := 'A' + IntToStr(AValue);
end;

function TPdfFile.AlphaText(AColor: TReportColor): string;
begin
  var Shown := Byte(AColor shr 24);
  if Shown = 255 then
    Exit('');
  Result := '/' + Alpha(Shown) + ' gs ';
end;

function TPdfFile.AddPicture(const ABytes: TBytes): Integer;
begin
  var Picture := Default(TPicture);
  Picture.Number := Reserve;
  Picture.Bytes := ABytes;
  Result := FPictures.Add(Picture);
end;

function TPdfFile.AddPixels(AWidth, AHeight: Integer; const AColors, AAlphas: TBytes): Integer;
begin
  var Picture := Default(TPicture);
  Picture.Number := Reserve;
  Picture.Bytes := AColors;
  Picture.Alphas := AAlphas;
  Picture.Width := AWidth;
  Picture.Height := AHeight;
  Picture.Decoded := True;
  Result := FPictures.Add(Picture);
end;

procedure TPdfFile.AddResource(const AKind, AName: string; ANumber: Integer);
begin
  var Entries: string;
  FMore.TryGetValue(AKind, Entries);
  FMore.AddOrSetValue(AKind, Entries + Format('/%s %d 0 R', [AName, ANumber]));
end;

function TPdfFile.WriteOutline: Integer;
begin
  Result := 0;
end;

procedure TPdfFile.Start;
begin
  if FArchive and (FCipher <> nil) then
    raise EReportPdf.Create(SRes(@SPdfArchiveNoPassword));

  Put('%PDF-1.7'#10);
  { bytes over 127: a file transfer takes it for binary }
  PutBytes([Ord('%'), $E2, $E3, $CF, $D3, 10]);

  FCatalog := Reserve;
  FPageTree := Reserve;
  FInformation := Reserve;
  FResources := Reserve;
end;

function TPdfFile.ReservePage: Integer;
begin
  Result := Reserve;
  { its content: the number after }
  Reserve;
  FKids := FKids + IntToStr(Result) + ' 0 R ';
  FPageNumbers.Add(Result);
end;

procedure TPdfFile.WritePage(ANumber: Integer; AWidth, AHeight: Double; const AContent, AAnnotations: string);
begin
  BeginObject(ANumber);
  Put(Format('<</Type/Page/Parent %d 0 R/MediaBox[0 0 %s %s]/Resources %d 0 R/Contents %d 0 R%s>>'#10'endobj'#10,
    [FPageTree, Num(AWidth), Num(AHeight), FResources, ANumber + 1, AAnnotations]));
  PutStream(ANumber + 1, '', TEncoding.ASCII.GetBytes(AContent));
end;

procedure TPdfFile.Attach(const AAttachment: TReportPdfAttachment);
begin
  { in the order of their names: a reader looks them up so }
  var Place := 0;
  while (Place < Length(FAttachments)) and (FAttachments[Place].FileName < AAttachment.FileName) do
    Inc(Place);
  if (Place < Length(FAttachments)) and (FAttachments[Place].FileName = AAttachment.FileName) then
    raise EReportPdf.CreateFmt(SRes(@SPdfAttachmentTwice), [AAttachment.FileName]);
  Insert(AAttachment, FAttachments, Place);
end;

function TPdfFile.WriteAttachments(const AMoment: string): string;
begin
  if FAttachments = nil then
    Exit('');

  var Names := '';
  var Files := '';
  for var Attachment in FAttachments do
  begin
    var Content := Reserve;
    PutStream(Content, Format('/Type/EmbeddedFile/Subtype/%s/Params<</Size %d/ModDate %s>>',
      [PdfNameText(Attachment.EffectiveMimeType), Length(Attachment.Data), StringText(TEncoding.ASCII.GetBytes(AMoment))]),
      Attachment.Data);
    var Specification := Reserve;
    BeginObject(Specification);
    Put(Format('<</Type/Filespec/F %s/UF %s%s/AFRelationship/%s/EF<</F %d 0 R/UF %d 0 R>>>>'#10'endobj'#10,
      [StringText(TitleBytes(Attachment.FileName)), StringText(TitleBytes(Attachment.FileName)),
      if Attachment.Description = '' then '' else '/Desc ' + StringText(TitleBytes(Attachment.Description)),
      RelationTexts[Attachment.Relation], Content, Content]));
    Names := Names + Format('%s %d 0 R ', [StringText(TitleBytes(Attachment.FileName)), Specification]);
    Files := Files + Format('%d 0 R ', [Specification]);
  end;
  Result := Format('/Names<</EmbeddedFiles<</Names[%s]>>>>/AF[%s]', [Names, Files]);
end;

procedure TPdfFile.Finish;
const
  Producer = 'Lumi';
begin
  for var I := 0 to FPictures.Count - 1 do
    WritePicture(FPictures[I]);

  var FontEntries := '';
  for var Font in FFontOrder do
  begin
    FontEntries := FontEntries + Format('/%s %d 0 R', [Font.Resource, Font.ObjectNumber]);
    WriteFont(Font);
  end;
  var ImageEntries := '';
  for var I := 0 to FPictures.Count - 1 do
    ImageEntries := ImageEntries + Format('/I%d %d 0 R', [I, FPictures[I].Number]);
  var AlphaEntries := '';
  for var Shown in FAlphas do
    AlphaEntries := AlphaEntries + Format('/A%d<</ca %s/CA %s>>', [Shown, Num(Shown / 255), Num(Shown / 255)]);
  var MoreEntries := '';
  for var Kind in TArray<string>.Create('Shading', 'Pattern') do
    if FMore.ContainsKey(Kind) then
      MoreEntries := MoreEntries + Format('/%s<<%s>>', [Kind, FMore[Kind]]);
  if FMore.ContainsKey('XObject') then
    ImageEntries := ImageEntries + FMore['XObject'];
  if FMore.ContainsKey('ExtGState') then
    AlphaEntries := AlphaEntries + FMore['ExtGState'];

  BeginObject(FResources);
  Put(Format('<</Font<<%s>>/XObject<<%s>>/ExtGState<<%s>>%s>>'#10'endobj'#10, [FontEntries, ImageEntries, AlphaEntries,
    MoreEntries]));
  BeginObject(FPageTree);
  Put(Format('<</Type/Pages/Count %d/Kids[%s]>>'#10'endobj'#10, [FPageNumbers.Count, FKids]));
  BeginObject(FInformation);
  { what the template's meta says of the document, where it says it }
  var More := '';
  if FAuthor <> '' then
    More := More + '/Author ' + StringText(TitleBytes(FAuthor));
  if FSubject <> '' then
    More := More + '/Subject ' + StringText(TitleBytes(FSubject));
  if FKeywords <> '' then
    More := More + '/Keywords ' + StringText(TitleBytes(FKeywords));
  var Made := if FCreated = 0 then TTimeZone.Local.ToUniversalTime(Now) else FCreated;
  var Moment := 'D:' + FormatDateTime('yyyymmddhhnnss', Made) + 'Z';
  Put(Format('<</Title %s%s/Producer %s/CreationDate %s>>'#10'endobj'#10, [StringText(TitleBytes(FTitle)), More,
    StringText(TEncoding.ASCII.GetBytes(Producer)), StringText(TEncoding.ASCII.GetBytes(Moment))]));
  var Kept := WriteAttachments(Moment);
  var FileId := '';
  if FArchive then
  begin
    var Metadata := ArchiveMetadata(if FAttachments = nil then 2 else 3, FTitle, FAuthor, FSubject, FKeywords, Producer, Made);
    var MetadataNumber := Reserve;
    { as it is: a program that knows no PDF finds it }
    PutStream(MetadataNumber, '/Type/Metadata/Subtype/XML', TEncoding.UTF8.GetBytes(Metadata), False);
    var Profile := Reserve;
    PutStream(Profile, '/N 3', SrgbProfile);
    Kept := Kept + Format('/Metadata %d 0 R/OutputIntents[<</Type/OutputIntent/S/GTS_PDFA1/OutputConditionIdentifier %s' +
      '/Info %1:s/DestOutputProfile %2:d 0 R>>]', [MetadataNumber, StringText(TEncoding.ASCII.GetBytes('sRGB')), Profile]);
    { the same pages at the same moment: the same }
    FileId := THashMD5.GetHashString(Metadata + IntToStr(FStream.Position - FStart));
  end;
  var Bookmarks := WriteOutline;
  BeginObject(FCatalog);
  Put(Format('<</Type/Catalog/Pages %d 0 R/ViewerPreferences<</DisplayDocTitle true>>%s%s%s>>'#10'endobj'#10, [FPageTree,
    if Bookmarks = 0 then (if FAttachments = nil then '' else '/PageMode/UseAttachments') else Format('/Outlines %d 0 R/PageMode/UseOutlines', [Bookmarks]),
    { AES-256 is newer than 1.7 }
    if FCipher = nil then '' else '/Extensions<</ADBE<</BaseVersion/1.7/ExtensionLevel 8>>>>', Kept]));

  var Protection := '';
  if FCipher <> nil then
  begin
    var EncryptNumber := Reserve;
    BeginObject(EncryptNumber);
    Put(FCipher.EncryptEntry + #10'endobj'#10);
    Protection := Format('/Encrypt %d 0 R/ID[<%s><%s>]', [EncryptNumber, FCipher.FileId, FCipher.FileId]);
  end
  else if FileId <> '' then
    Protection := Format('/ID[<%0:s><%0:s>]', [FileId]);

  var TablePlace := FStream.Position - FStart;
  Put(Format('xref'#10'0 %d'#10'0000000000 65535 f '#10, [FOffsets.Count + 1]));
  for var Offset in FOffsets do
    Put(Format('%.10d 00000 n '#10, [Offset]));
  Put(Format('trailer'#10'<</Size %d/Root %d 0 R/Info %d 0 R%s>>'#10'startxref'#10'%d'#10'%%%%EOF'#10, [FOffsets.Count + 1,
    FCatalog, FInformation, Protection, TablePlace]));
end;

procedure TPdfFile.WriteFont(AFont: TPdfFont);
begin
  var Descendant := Reserve;
  var Descriptor := Reserve;
  var Outlines := Reserve;
  var UnicodeMap := Reserve;

  var Glyphs := AFont.Glyphs.Keys.ToArray;
  TArray.Sort<Integer>(Glyphs);
  { a face that may only go in whole: every glyph it has }
  var Kept := Glyphs;
  if AFont.Face.WholeOnly then
  begin
    SetLength(Kept, AFont.Face.GlyphCount);
    for var I := 0 to High(Kept) do
      Kept[I] := I;
  end;
  { six letters mark a font that is not whole: from the glyphs, so the same report gives the same file }
  var Mixed: Cardinal := 5381;
  {$push}{$Q-}{$R-}
  for var Glyph in Glyphs do
    Mixed := Mixed * 33 + Cardinal(Glyph);
  {$pop}
  var Prefix := '';
  for var I := 1 to 6 do
  begin
    Prefix := Prefix + Char(Ord('A') + Mixed mod 26);
    Mixed := Mixed div 26;
  end;
  var FontCaption := if AFont.Face.WholeOnly then AFont.Face.PostScriptName else Prefix + '+' + AFont.Face.PostScriptName;

  BeginObject(AFont.ObjectNumber);
  Put(Format('<</Type/Font/Subtype/Type0/BaseFont/%s/Encoding/Identity-H/DescendantFonts[%d 0 R]/ToUnicode %d 0 R>>'#10 +
    'endobj'#10, [FontCaption, Descendant, UnicodeMap]));

  var Widths := '';
  for var Glyph in Glyphs do
    Widths := Widths + Format('%d[%s]', [Glyph, Num(AFont.Face.GlyphWidth(Glyph))]);
  BeginObject(Descendant);
  Put(Format('<</Type/Font/Subtype/CIDFontType2/BaseFont/%s/CIDSystemInfo<</Registry%s/Ordering%s' +
    '/Supplement 0>>/FontDescriptor %d 0 R/CIDToGIDMap/Identity/DW 1000/W[%s]>>'#10'endobj'#10,
    [FontCaption, StringText(TEncoding.ASCII.GetBytes('Adobe')), StringText(TEncoding.ASCII.GetBytes('Identity')),
    Descriptor, Widths]));

  BeginObject(Descriptor);
  Put(Format('<</Type/FontDescriptor/FontName/%s/Flags 4/FontBBox[%d %d %d %d]/ItalicAngle %d/Ascent %d/Descent %d' +
    '/CapHeight %d/StemV %d/FontFile2 %d 0 R>>'#10'endobj'#10, [FontCaption, AFont.Face.Bound(0), AFont.Face.Bound(1),
    AFont.Face.Bound(2), AFont.Face.Bound(3), if AFont.Face.Italic then -12 else 0, Round(AFont.Face.Ascent * 1000),
    -Round(AFont.Face.Descent * 1000), Round(AFont.Face.Ascent * 700), if AFont.Face.Bold then 120 else 80, Outlines]));

  var FontBytes := AFont.Face.Subset(Kept);
  PutStream(Outlines, Format('/Length1 %d', [Length(FontBytes)]), FontBytes);

  var Map := TStringBuilder.Create;
  try
    Map.Append('/CIDInit /ProcSet findresource begin'#10'12 dict begin'#10'begincmap'#10 +
      '/CIDSystemInfo <</Registry(Adobe)/Ordering(UCS)/Supplement 0>> def'#10'/CMapName /Adobe-Identity-UCS def'#10 +
      '/CMapType 2 def'#10'1 begincodespacerange'#10'<0000> <FFFF>'#10'endcodespacerange'#10);
    { a glyph that stands for no text of its own (the second of a pair drawn for one letter) is not in the map }
    var Mapped: TArray<Integer> := nil;
    for var Glyph in Glyphs do
      if AFont.Glyphs[Glyph] <> '' then
        Mapped := Mapped + [Glyph];
    var Position := 0;
    while Position < Length(Mapped) do
    begin
      { a hundred at a time: the format's own limit }
      var Count := Min(100, Length(Mapped) - Position);
      Map.Append(IntToStr(Count)).Append(' beginbfchar'#10);
      for var I := Position to Position + Count - 1 do
      begin
        var CodeText := '';
        for var Letter in AFont.Glyphs[Mapped[I]] do
          CodeText := CodeText + IntToHex(Ord(Letter), 4);
        Map.Append(Format('<%s> <%s>'#10, [IntToHex(Mapped[I], 4), CodeText]));
      end;
      Map.Append('endbfchar'#10);
      Inc(Position, Count);
    end;
    Map.Append('endcmap'#10'CMapName currentdict /CMap defineresource pop'#10'end'#10'end'#10);
    PutStream(UnicodeMap, '', TEncoding.ASCII.GetBytes(Map.ToString));
  finally
    Map.Free;
  end;
end;

procedure TPdfFile.WritePicture(const APicture: TPicture);
begin
  var ANumber := APicture.Number;
  var ABytes := APicture.Bytes;
  var Channels := 0;
  var Width := APicture.Width;
  var Height := APicture.Height;
  var Colors := APicture.Bytes;
  var Alphas := APicture.Alphas;
  if not APicture.Decoded then
  begin
    Channels := JpegChannels(ABytes);
    if not DecodePicture(ABytes, Width, Height, Colors, Alphas) then
    begin
      { one white dot: the page is still good }
      Width := 1;
      Height := 1;
      Colors := [255, 255, 255];
      Channels := 0;
    end;
  end;

  if Channels in [1, 3] then
  begin
    PutStream(ANumber, Format('/Type/XObject/Subtype/Image/Width %d/Height %d/ColorSpace/%s/BitsPerComponent 8' +
      '/Filter/DCTDecode', [Width, Height, if Channels = 1 then 'DeviceGray' else 'DeviceRGB']), ABytes, False);
    Exit;
  end;

  {$IFNDEF MSWINDOWS}
  { ink colours: Windows makes them red, green and blue, here whatever shows the PDF does it }
  if Channels = 4 then
  begin
    PutStream(ANumber, Format('/Type/XObject/Subtype/Image/Width %d/Height %d/ColorSpace/DeviceCMYK/BitsPerComponent 8' +
      '%s/Filter/DCTDecode', [Width, Height, if IsAdobeJpeg(ABytes) then '/Decode[1 0 1 0 1 0 1 0]' else '']), ABytes, False);
    Exit;
  end;
  { a JPEG of a kind that no PDF has, with two colours }
  if Colors = nil then
  begin
    Width := 1;
    Height := 1;
    Colors := [255, 255, 255];
  end;
  {$ENDIF}

  var MaskEntry := '';
  if Alphas <> nil then
  begin
    var Mask := Reserve;
    PutStream(Mask, Format('/Type/XObject/Subtype/Image/Width %d/Height %d/ColorSpace/DeviceGray/BitsPerComponent 8',
      [Width, Height]), Alphas);
    MaskEntry := Format('/SMask %d 0 R', [Mask]);
  end;
  PutStream(ANumber, Format('/Type/XObject/Subtype/Image/Width %d/Height %d/ColorSpace/DeviceRGB/BitsPerComponent 8%s',
    [Width, Height, MaskEntry]), Colors);
end;
{$ENDREGION}

{$REGION 'TPdfWriter'}
constructor TPdfWriter.Create(APages: TReportPages; AStream: TStream; const AProtection: TReportPdfProtection);
begin
  inherited Create(AStream, AProtection);
  FPages := APages;
end;

procedure TPdfWriter.WriteTextMark(ABuilder: TStringBuilder; APage: TReportPage; const AMark: TReportMark);
begin
  var Used := FontOf(AMark.Face);
  var Radians: Double := DegToRad(AMark.Angle);
  var CosA := Cos(Radians);
  var SinA := Sin(Radians);

  { a place on the turned text, on the PDF's page (points, up) }
  var FromLeft := AMark.Bounds.Left - AMark.PivotX;
  var FromTop := AMark.Bounds.Top - AMark.PivotY;
  var StartLeft := AMark.Bounds.Left;
  var StartTop := AMark.Bounds.Top;
  if AMark.Angle <> 0 then
  begin
    StartLeft := AMark.PivotX + FromLeft * CosA - FromTop * SinA;
    StartTop := AMark.PivotY + FromLeft * SinA + FromTop * CosA;
  end;

  ABuilder.Append('q ').Append(AlphaText(AMark.Color));
  if AMark.Clipped then
    ABuilder.Append(Format('%s %s %s %s re W n ', [Num(AMark.Clip.Left * PointsPerMm),
      Num((APage.Height - AMark.Clip.Bottom) * PointsPerMm), Num(AMark.Clip.Width * PointsPerMm),
      Num(AMark.Clip.Height * PointsPerMm)]));
  ABuilder.Append(ColorText(AMark.Color, False));

  var Lean: Double := if AMark.Face.SimulateItalic then Slant else 0;
  var Stretch := ReportStretch(AMark.Stretch);
  ABuilder.Append(Format('BT /%s %s Tf ', [Used.Resource, Num(AMark.FontSize)]));
  if Stretch <> 1 then
    ABuilder.Append(Num(Stretch * 100)).Append(' Tz ');
  if AMark.Face.SimulateBold then
    { filled and outlined }
    ABuilder.Append(ColorText(AMark.Color, True)).Append(Format('2 Tr %s w ', [Num(AMark.FontSize * 0.03)]));
  ABuilder.Append(Format('%s %s %s %s %s %s Tm [<', [Num(CosA), Num(-SinA), Num(Lean * CosA + SinA),
    Num(CosA - Lean * SinA), Num(StartLeft * PointsPerMm), Num((APage.Height - StartTop) * PointsPerMm)]));

  var Position := 1;
  var Spaces := 0;
  while Position <= Length(AMark.Text) do
  begin
    var Code: Cardinal := Ord(AMark.Text[Position]);
    if (Code >= $D800) and (Code <= $DBFF) and (Position < Length(AMark.Text)) then
    begin
      Inc(Position);
      Code := $10000 + ((Code - $D800) shl 10) + (Cardinal(Ord(AMark.Text[Position])) - $DC00);
    end;
    var Glyph := AMark.Face.GlyphOf(Code);
    { a file for keeping has no "no such letter" box }
    if FArchive and (Glyph = 0) then
      Glyph := AMark.Face.GlyphOf(32);
    if not Used.Glyphs.ContainsKey(Glyph) then
      Used.Glyphs.Add(Glyph, if Code < $10000 then string(Char(Code)) else
        string(Char($D800 + ((Code - $10000) shr 10))) + Char($DC00 + ((Code - $10000) and $3FF)));
    ABuilder.Append(IntToHex(Glyph, 4));
    if Code = 32 then
    begin
      Inc(Spaces);
      if AMark.SpaceExtra > 0 then
        ABuilder.Append('>').Append(Num(-AMark.SpaceExtra * PointsPerMm / AMark.FontSize / Stretch * 1000)).Append('<');
    end;
    Inc(Position);
  end;
  ABuilder.Append('>] TJ ET ');

  if AMark.Underline or AMark.Strikeout then
  begin
    var Length_ := (AMark.Bounds.Width + Spaces * AMark.SpaceExtra) * PointsPerMm;
    ABuilder.Append(Format('%s %s %s %s %s %s cm ', [Num(CosA), Num(-SinA), Num(SinA), Num(CosA),
      Num(StartLeft * PointsPerMm), Num((APage.Height - StartTop) * PointsPerMm)]));
    if AMark.Underline then
      ABuilder.Append(Format('0 %s %s %s re f ', [Num(-AMark.FontSize * 0.16), Num(Length_), Num(AMark.FontSize * 0.06)]));
    if AMark.Strikeout then
      ABuilder.Append(Format('0 %s %s %s re f ', [Num(AMark.FontSize * 0.26), Num(Length_), Num(AMark.FontSize * 0.06)]));
  end;
  ABuilder.Append('Q'#10);
end;

function TPdfWriter.PageContent(APage: TReportPage): string;

  function Box(const ABounds: TReportRect): string;
  begin
    Result := Format('%s %s %s %s re ', [Num(ABounds.Left * PointsPerMm), Num((APage.Height - ABounds.Bottom) *
      PointsPerMm), Num(ABounds.Width * PointsPerMm), Num(ABounds.Height * PointsPerMm)]);
  end;

  { an ellipse, or a box with round corners: four curves }
  function Rounded(const ABounds: TReportRect; ARadiusX, ARadiusY: Double): string;
  const
    Bend = 0.5523;
  begin
    var L := ABounds.Left * PointsPerMm;
    var R := ABounds.Right * PointsPerMm;
    var T := (APage.Height - ABounds.Top) * PointsPerMm;
    var B := (APage.Height - ABounds.Bottom) * PointsPerMm;
    var X := ARadiusX * PointsPerMm;
    var Y := ARadiusY * PointsPerMm;
    var CurveX := X * (1 - Bend);
    var CurveY := Y * (1 - Bend);
    Result := Format('%s %s m %s %s l %s %s %s %s %s %s c ', [Num(L + X), Num(T), Num(R - X), Num(T), Num(R - CurveX),
      Num(T), Num(R), Num(T - CurveY), Num(R), Num(T - Y)]) +
      Format('%s %s l %s %s %s %s %s %s c ', [Num(R), Num(B + Y), Num(R), Num(B + CurveY), Num(R - CurveX), Num(B),
      Num(R - X), Num(B)]) +
      Format('%s %s l %s %s %s %s %s %s c ', [Num(L + X), Num(B), Num(L + CurveX), Num(B), Num(L), Num(B + CurveY),
      Num(L), Num(B + Y)]) +
      Format('%s %s l %s %s %s %s %s %s c h ', [Num(L), Num(T - Y), Num(L), Num(T - CurveY), Num(L + CurveX), Num(T),
      Num(L + X), Num(T)]);
  end;

  function Pen(const AMark: TReportMark): string;
  begin
    var Width := AMark.LineWidth * PointsPerMm;
    Result := ColorText(AMark.Color, True) + Num(Width) + ' w ';
    if AMark.LineStyle = lsDash then
      Result := Result + Format('[%s %s] 0 d ', [Num(Width * 4), Num(Width * 3)])
    else if AMark.LineStyle = lsDot then
      Result := Result + Format('[%s %s] 0 d ', [Num(Width), Num(Width * 2)]);
  end;

begin
  var Builder := TStringBuilder.Create;
  try
    for var Mark in APage.Marks do
    begin
      if roExport in Mark.HiddenOn then
        Continue;
      case Mark.Kind of
        rmFill:
          Builder.Append('q ').Append(AlphaText(Mark.Fill)).Append(ColorText(Mark.Fill, False)).Append(Box(Mark.Bounds))
            .Append('f Q'#10);

        rmFrame, rmRoundRect, rmEllipse:
          begin
            var HasFill := Mark.Fill shr 24 <> 0;
            var HasLine := (Mark.Color shr 24 <> 0) and (Mark.LineWidth > 0);
            if not HasFill and not HasLine then
              Continue;
            Builder.Append('q ');
            if HasFill then
              Builder.Append(AlphaText(Mark.Fill)).Append(ColorText(Mark.Fill, False));
            if HasLine then
              Builder.Append(Pen(Mark));
            if Mark.Kind = rmFrame then
              Builder.Append(Box(Mark.Bounds))
            else if Mark.Kind = rmEllipse then
              Builder.Append(Rounded(Mark.Bounds, Mark.Bounds.Width / 2, Mark.Bounds.Height / 2))
            else
              Builder.Append(Rounded(Mark.Bounds, Mark.Radius, Mark.Radius));
            Builder.Append(if HasFill and HasLine then 'B' else if HasFill then 'f' else 'S').Append(' Q'#10);
          end;

        rmLine:
          if Mark.LineWidth > 0 then
            for var Line in (if Mark.LineStyle = lsDouble then ReportDoubleLines(Mark) else [Mark]) do
              Builder.Append('q ').Append(AlphaText(Line.Color)).Append(Pen(Line))
                { square ends: the corners of a frame closed }
                .Append(if Line.LineStyle = lsSolid then '2 J ' else '')
                .Append(Format('%s %s m %s %s l S Q'#10, [Num(Line.Bounds.Left * PointsPerMm),
                Num((APage.Height - Line.Bounds.Top) * PointsPerMm), Num(Line.Bounds.Right * PointsPerMm),
                Num((APage.Height - Line.Bounds.Bottom) * PointsPerMm)]));

        rmText:
          WriteTextMark(Builder, APage, Mark);

        rmImage:
          Builder.Append(Format('q %s 0 0 %s %s %s cm /I%d Do Q'#10, [Num(Mark.Bounds.Width * PointsPerMm),
            Num(Mark.Bounds.Height * PointsPerMm), Num(Mark.Bounds.Left * PointsPerMm),
            Num((APage.Height - Mark.Bounds.Bottom) * PointsPerMm), FPictureOf[Mark.Image]]));

        rmBars:
          begin
            { one path: no hair lines between the squares of a code }
            Builder.Append('q ').Append(ColorText(Mark.Fill, False));
            for var Bar in Mark.Bars do
              Builder.Append(Box(Bar));
            Builder.Append('f Q'#10);
          end;
      end;
    end;
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

{ a PDF's address is ASCII: the rest as %XX of its UTF-8 }
function AsciiAddress(const AAddress: string): string;
begin
  Result := '';
  for var Code in TEncoding.UTF8.GetBytes(AAddress) do
    if (Code > 32) and (Code < 127) then
      Result := Result + Char(Code)
    else
      Result := Result + '%' + IntToHex(Code, 2);
end;

{ the bookmarks, the outermost open; 0: none }
function TPdfWriter.WriteOutline: Integer;
type
  TNode = record
    { places in the outline; -1: none }
    Parent, Before, Next, First, Last: Integer;
    Children: Integer;
  end;
begin
  var Entries := FPages.Outline;
  if Entries.Count = 0 then
    Exit(0);
  var APageNumbers := PageNumbers;

  var Nodes: TArray<TNode>;
  var Numbers: TArray<Integer>;
  SetLength(Nodes, Entries.Count);
  SetLength(Numbers, Entries.Count);
  { the last one so far of each level }
  var Open: TArray<Integer>;
  SetLength(Open, Entries.Count + 1);
  Result := Reserve;
  var RootFirst := 0;
  var RootLast := 0;
  var RootCount := 0;
  for var I := 0 to Entries.Count - 1 do
  begin
    Numbers[I] := Reserve;
    var Level := Entries[I].Level;
    Nodes[I].Parent := if Level = 0 then -1 else Open[Level - 1];
    Nodes[I].Next := -1;
    Nodes[I].First := -1;
    Nodes[I].Last := -1;
    Nodes[I].Children := 0;
    if Level = 0 then
    begin
      Nodes[I].Before := if RootCount = 0 then -1 else RootLast;
      RootLast := I;
      Inc(RootCount);
    end
    else
    begin
      var Parent := Nodes[I].Parent;
      Nodes[I].Before := Nodes[Parent].Last;
      if Nodes[Parent].First < 0 then
        Nodes[Parent].First := I;
      Nodes[Parent].Last := I;
      Inc(Nodes[Parent].Children);
    end;
    if Nodes[I].Before >= 0 then
      Nodes[Nodes[I].Before].Next := I;
    Open[Level] := I;
  end;

  BeginObject(Result);
  Put(Format('<</Type/Outlines/First %d 0 R/Last %d 0 R/Count %d>>'#10'endobj'#10, [Numbers[RootFirst], Numbers[RootLast],
    RootCount]));
  for var I := 0 to Entries.Count - 1 do
  begin
    var Entry := Entries[I];
    var Node := Nodes[I];
    var Links := Format('/Parent %d 0 R', [if Node.Parent < 0 then Result else Numbers[Node.Parent]]);
    if Node.Before >= 0 then
      Links := Links + Format('/Prev %d 0 R', [Numbers[Node.Before]]);
    if Node.Next >= 0 then
      Links := Links + Format('/Next %d 0 R', [Numbers[Node.Next]]);
    { less than 0: closed }
    if Node.First >= 0 then
      Links := Links + Format('/First %d 0 R/Last %d 0 R/Count -%d', [Numbers[Node.First], Numbers[Node.Last],
        Node.Children]);
    BeginObject(Numbers[I]);
    Put(Format('<</Title %s%s/Dest[%d 0 R/XYZ null %s null]>>'#10'endobj'#10, [StringText(TitleBytes(Entry.Caption)), Links,
      APageNumbers[Entry.Page], Num((FPages[Entry.Page].Height - Entry.Top) * PointsPerMm)]));
  end;
end;

procedure TPdfWriter.Write(const AOptions: TReportPdfOptions);
begin
  Archive := AOptions.Archive;
  for var Attachment in AOptions.Attachments do
    Attach(Attachment);
  Title := FPages.Title;
  Author := FPages.Author;
  Subject := FPages.Subject;
  Keywords := FPages.Keywords;
  Start;
  SetLength(FPictureOf, FPages.Images.Count);
  for var I := 0 to High(FPictureOf) do
    FPictureOf[I] := -1;
  { a picture that is on no page of a file is not in it either }
  for var Page in FPages.Pages do
    for var Mark in Page.Marks do
      if (Mark.Kind = rmImage) and not (roExport in Mark.HiddenOn) and (FPictureOf[Mark.Image] < 0) then
        FPictureOf[Mark.Image] := AddPicture(FPages.Images[Mark.Image]);

  for var Page in FPages.Pages do
  begin
    var PageNumber := ReservePage;
    var Content := PageContent(Page);
    { addresses alone: what else a target says is the application's }
    var Links := '';
    for var Link in Page.Links do
      if Link.IsAddress and not (roExport in Link.HiddenOn) then
        Links := Links + Format('<</Type/Annot/Subtype/Link/Border[0 0 0]/F 4/Rect[%s %s %s %s]/A<</S/URI/URI %s>>>>',
          [Num(Link.Bounds.Left * PointsPerMm), Num((Page.Height - Link.Bounds.Bottom) * PointsPerMm),
          Num(Link.Bounds.Right * PointsPerMm), Num((Page.Height - Link.Bounds.Top) * PointsPerMm),
          StringText(TEncoding.ASCII.GetBytes(AsciiAddress(Link.Target)))]);
    if Links <> '' then
      Links := '/Annots[' + Links + ']';
    WritePage(PageNumber, Page.Width * PointsPerMm, Page.Height * PointsPerMm, Content, Links);
  end;
  Finish;
end;
{$ENDREGION}

{$REGION 'TReportPdf'}
class procedure TReportPdf.SaveToStream(APages: TReportPages; AStream: TStream);
begin
  SaveToStream(APages, AStream, TReportPdfOptions.Default);
end;

class procedure TReportPdf.SaveToStream(APages: TReportPages; AStream: TStream;
  const AProtection: TReportPdfProtection);
begin
  var Options := TReportPdfOptions.Default;
  Options.Protection := AProtection;
  SaveToStream(APages, AStream, Options);
end;

class procedure TReportPdf.SaveToStream(APages: TReportPages; AStream: TStream; const AOptions: TReportPdfOptions);
begin
  var Writer := TPdfWriter.Create(APages, AStream, AOptions.Protection);
  try
    Writer.Write(AOptions);
  finally
    Writer.Free;
  end;
end;

class procedure TReportPdf.SaveToFile(APages: TReportPages; const AFileName: string);
begin
  SaveToFile(APages, AFileName, TReportPdfOptions.Default);
end;

class procedure TReportPdf.SaveToFile(APages: TReportPages; const AFileName: string;
  const AProtection: TReportPdfProtection);
begin
  var Options := TReportPdfOptions.Default;
  Options.Protection := AProtection;
  SaveToFile(APages, AFileName, Options);
end;

class procedure TReportPdf.SaveToFile(APages: TReportPages; const AFileName: string; const AOptions: TReportPdfOptions);
begin
  { whole in memory first: a failure leaves the file that was there }
  var Buffer := TMemoryStream.Create;
  try
    SaveToStream(APages, Buffer, AOptions);
    Buffer.SaveToFile(AFileName);
  finally
    Buffer.Free;
  end;
end;
{$ENDREGION}

var
  ReportingPdfResStrings: array[0..1] of TResStringItem;

initialization
  ReportingPdfResStrings[0].Res := @SPdfArchiveNoPassword; ReportingPdfResStrings[0].Name := 'SPdfArchiveNoPassword';
  ReportingPdfResStrings[1].Res := @SPdfAttachmentTwice; ReportingPdfResStrings[1].Name := 'SPdfAttachmentTwice';
  RegisterLangStrings('Reporting.Pdf', ReportingPdfResStrings);

finalization
  UnregisterLangStrings(ReportingPdfResStrings);

end.
