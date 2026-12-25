unit Reporting.PdfArchive;

{ What a PDF for keeping (PDF/A-2b, and 3b with files in it) has besides its pages: the colours' profile, the metadata
  that says what it is. And the files a PDF may carry. Reporting.Pdf writes them. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  { what a file in a PDF is to it }
  TReportPdfRelation = (prUnspecified, prSource, prData, prAlternative, prSupplement);

  { a file in a PDF: a reader lists it and saves it }
  TReportPdfAttachment = record
    { without a folder }
    FileName: string;
    Description: string;
    { 'text/xml'; empty: from the name }
    MimeType: string;
    Relation: TReportPdfRelation;
    Data: TBytes;
    class function FromFile(const AFileName: string): TReportPdfAttachment; static;
    class function FromBytes(const AFileName: string; const AData: TBytes): TReportPdfAttachment; static;
    function EffectiveMimeType: string;
  end;

{ sRGB as an ICC profile (version 2, display) }
function SrgbProfile: TBytes;
{ the XMP packet; ACreated in UTC }
function ArchiveMetadata(APart: Integer; const ATitle, AAuthor, ASubject, AKeywords, AProducer: string;
  ACreated: TDateTime): string;
{ a text as a PDF name, without its slash }
function PdfNameText(const AText: string): string;

const
  RelationTexts: array[TReportPdfRelation] of string = ('Unspecified', 'Source', 'Data', 'Alternative', 'Supplement');

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.IOUtils,
  Reporting.FileParts;
{$ENDREGION}

{$REGION 'TReportPdfAttachment'}
class function TReportPdfAttachment.FromFile(const AFileName: string): TReportPdfAttachment;
begin
  Result := FromBytes(AFileName, TFile.ReadAllBytes(AFileName));
end;

class function TReportPdfAttachment.FromBytes(const AFileName: string; const AData: TBytes): TReportPdfAttachment;
begin
  Result := Default(TReportPdfAttachment);
  Result.FileName := TPath.GetFileName(AFileName);
  Result.Data := AData;
end;

function TReportPdfAttachment.EffectiveMimeType: string;
const
  Known: array[0..13, 0..1] of string = (('.xml', 'text/xml'), ('.txt', 'text/plain'), ('.csv', 'text/csv'),
    ('.json', 'application/json'), ('.pdf', 'application/pdf'), ('.png', 'image/png'), ('.jpg', 'image/jpeg'),
    ('.jpeg', 'image/jpeg'), ('.gif', 'image/gif'), ('.zip', 'application/zip'), ('.hwpx', 'application/hwp+zip'),
    ('.hwp', 'application/x-hwp'), ('.xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'),
    ('.docx', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'));
begin
  if MimeType <> '' then
    Exit(MimeType);
  var Extension := LowerCase(TPath.GetExtension(FileName));
  for var I := 0 to High(Known) do
    if Known[I, 0] = Extension then
      Exit(Known[I, 1]);
  Result := 'application/octet-stream';
end;
{$ENDREGION}

function PdfNameText(const AText: string): string;
begin
  Result := '';
  for var Value in TEncoding.UTF8.GetBytes(AText) do
    if Char(Value) in ['a'..'z', 'A'..'Z', '0'..'9', '.', '-', '+', '_'] then
      Result := Result + Char(Value)
    else
      Result := Result + '#' + IntToHex(Value, 2);
end;

{$REGION 'sRGB'}
function SrgbProfile: TBytes;
const
  CurvePoints = 1024;
  { the primaries on the profile's own white (D50), 65536 the whole }
  Primaries: array[0..2, 0..2] of Cardinal = (($6FA2, $38F5, $0390), ($6299, $B785, $18DA), ($24A0, $0F84, $B6CF));

  function Number(AValue: Cardinal): TBytes;
  begin
    Result := [Byte(AValue shr 24), Byte(AValue shr 16), Byte(AValue shr 8), Byte(AValue)];
  end;

  function Letters(const AText: string): TBytes;
  begin
    Result := TEncoding.ASCII.GetBytes(AText);
  end;

  function Nothing(ACount: Integer): TBytes;
  begin
    Result := nil;
    SetLength(Result, ACount);
  end;

  function Place(AFirst, ASecond, AThird: Cardinal): TBytes;
  begin
    Result := Letters('XYZ ') + Number(0) + Number(AFirst) + Number(ASecond) + Number(AThird);
  end;

begin
  var Name := 'sRGB';
  var Curve := Letters('curv') + Number(0) + Number(CurvePoints);
  for var I := 0 to CurvePoints - 1 do
  begin
    var Shown: Double := I / (CurvePoints - 1);
    var Light: Double := if Shown <= 0.04045 then Shown / 12.92 else Power((Shown + 0.055) / 1.055, 2.4);
    var Value := Round(Light * 65535);
    Curve := Curve + [Byte(Value shr 8), Byte(Value)];
  end;

  var Tags: TArray<string> := ['desc', 'cprt', 'wtpt', 'rXYZ', 'gXYZ', 'bXYZ', 'rTRC', 'gTRC', 'bTRC'];
  var Parts: TArray<TBytes> := [
    Letters('desc') + Number(0) + Number(Length(Name) + 1) + Letters(Name) + Nothing(1 + 4 + 4 + 2 + 1 + 67),
    Letters('text') + Number(0) + Letters('No rights reserved') + Nothing(1),
    Place($F6D6, $10000, $D32D),
    Place(Primaries[0, 0], Primaries[0, 1], Primaries[0, 2]),
    Place(Primaries[1, 0], Primaries[1, 1], Primaries[1, 2]),
    Place(Primaries[2, 0], Primaries[2, 1], Primaries[2, 2]),
    Curve];

  var Table := Number(Length(Tags));
  var Body: TBytes := nil;
  var First := 128 + 4 + Length(Tags) * 12;
  var Offset := 0;
  for var I := 0 to High(Tags) do
  begin
    { the three curves are one }
    if I <= High(Parts) then
    begin
      Offset := First + Length(Body);
      { each begins at a multiple of four }
      Body := Body + Parts[I] + Nothing((4 - Length(Parts[I]) mod 4) mod 4);
    end;
    Table := Table + Letters(Tags[I]) + Number(Offset) + Number(Length(Parts[Min(I, High(Parts))]));
  end;

  { size, maker, version 2.1, a display's, colours, the space between, when made, 'acsp', for what, ... the white }
  Result := Number(First + Length(Body)) + Number(0) + Number($02100000) + Letters('mntrRGB XYZ ') +
    [$07, $EA, 0, 1, 0, 1, 0, 0, 0, 0, 0, 0] + Letters('acsp') + Nothing(28) + Number($F6D6) + Number($10000) +
    Number($D32D) + Nothing(48) + Table + Body;
end;
{$ENDREGION}

function ArchiveMetadata(APart: Integer; const ATitle, AAuthor, ASubject, AKeywords, AProducer: string;
  ACreated: TDateTime): string;

  function Told(const ATag, AList, AText: string): string;
  begin
    if AText = '' then
      Exit('');
    Result := Format('<%0:s><rdf:%1:s><rdf:li%2:s>%3:s</rdf:li></rdf:%1:s></%0:s>', [ATag, AList,
      if AList = 'Alt' then ' xml:lang="x-default"' else '', ReportXmlText(AText)]);
  end;

begin
  var Moment := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss"Z"', ACreated);
  Result := '<?xpacket begin="' + #$FEFF + '" id="W5M0MpCehiHzreSzNTczkc9d"?>' +
    '<x:xmpmeta xmlns:x="adobe:ns:meta/"><rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">' +
    '<rdf:Description rdf:about="" xmlns:pdfaid="http://www.aiim.org/pdfa/ns/id/" ' +
    'xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:xmp="http://ns.adobe.com/xap/1.0/" ' +
    'xmlns:pdf="http://ns.adobe.com/pdf/1.3/">' +
    Format('<pdfaid:part>%d</pdfaid:part><pdfaid:conformance>B</pdfaid:conformance>', [APart]) +
    '<dc:format>application/pdf</dc:format>' + Told('dc:title', 'Alt', ATitle) + Told('dc:creator', 'Seq', AAuthor) +
    Told('dc:description', 'Alt', ASubject) + (if AKeywords = '' then '' else '<pdf:Keywords>' + ReportXmlText(AKeywords) +
    '</pdf:Keywords>') + '<pdf:Producer>' + ReportXmlText(AProducer) + '</pdf:Producer>' + '<xmp:CreateDate>' + Moment +
    '</xmp:CreateDate><xmp:ModifyDate>' + Moment + '</xmp:ModifyDate></rdf:Description></rdf:RDF></x:xmpmeta>' +
    '<?xpacket end="w"?>';
end;

end.
