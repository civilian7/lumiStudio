unit Reporting.FileParts;

{ What the files of cells and tables (Reporting.Excel, Reporting.Hwpx) are both made with: XML text, the grid that the
  edges of what was printed give, a barcode as a picture. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Reporting.Pages;
{$ENDREGION}

const
  { edges nearer than this are one, millimetres }
  ReportEdgeStep = 0.4;

type
  { each distinct piece of XML once, in the order it came }
  TReportXmlPool = class
  private
    FNumbers: TDictionary<string, Integer>;
    FTexts: TStringList;
  public
    constructor Create(const AFirst: array of string);
    destructor Destroy; override;
    function NumberOf(const AText: string): Integer;
    function Xml(const ATag: string): string;
    property Texts: TStringList read FTexts;
  end;

function ReportXmlNumber(AValue: Double): string;
{ XML takes no control characters but tab and line feed }
function ReportXmlText(const AText: string): string;
{ black bars on white, a PNG }
function ReportBarsPicture(const AMark: TReportMark): TBytes;
{ sorted, those close together as one }
function JoinReportEdges(AEdges: TList<Double>): TArray<Double>;
{ the edge nearest to a place }
function ReportEdgeAt(const AEdges: TArray<Double>; APlace: Double): Integer;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.ZLib;
{$ENDREGION}

{$REGION 'XML'}
function ReportXmlNumber(AValue: Double): string;
begin
  Result := FloatToStrF(RoundTo(AValue, -4), ffGeneral, 12, 0, TFormatSettings.Invariant);
end;

function ReportXmlText(const AText: string): string;
begin
  var Builder := TStringBuilder.Create;
  try
    for var Letter in AText do
      case Letter of
        '&': Builder.Append('&amp;');
        '<': Builder.Append('&lt;');
        '>': Builder.Append('&gt;');
        '"': Builder.Append('&quot;');
        #9, #10: Builder.Append(Letter);
        #0..#8, #11..#31, #$FFFE, #$FFFF: ;
      else
        Builder.Append(Letter);
      end;
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

constructor TReportXmlPool.Create(const AFirst: array of string);
begin
  inherited Create;
  FNumbers := TDictionary<string, Integer>.Create;
  FTexts := TStringList.Create;
  for var Text in AFirst do
    { also when two are alike: the numbers are the format's own }
    FNumbers.AddOrSetValue(Text, FTexts.Add(Text));
end;

destructor TReportXmlPool.Destroy;
begin
  FTexts.Free;
  FNumbers.Free;
  inherited;
end;

function TReportXmlPool.NumberOf(const AText: string): Integer;
begin
  if not FNumbers.TryGetValue(AText, Result) then
  begin
    Result := FTexts.Add(AText);
    FNumbers.Add(AText, Result);
  end;
end;

function TReportXmlPool.Xml(const ATag: string): string;
begin
  Result := Format('<%s count="%d">', [ATag, FTexts.Count]);
  for var I := 0 to FTexts.Count - 1 do
    Result := Result + FTexts[I];
  Result := Result + '</' + ATag + '>';
end;
{$ENDREGION}

{$REGION 'the grid, the bars'}
function JoinReportEdges(AEdges: TList<Double>): TArray<Double>;
begin
  AEdges.Sort;
  Result := nil;
  SetLength(Result, AEdges.Count);
  var Count := 0;
  for var Edge in AEdges do
    if (Count = 0) or (Edge - Result[Count - 1] > ReportEdgeStep) then
    begin
      Result[Count] := Edge;
      Inc(Count);
    end;
  SetLength(Result, Count);
end;

function ReportEdgeAt(const AEdges: TArray<Double>; APlace: Double): Integer;
begin
  var Low_ := 0;
  var High_ := High(AEdges);
  while Low_ < High_ do
  begin
    var Middle := (Low_ + High_ + 1) div 2;
    if AEdges[Middle] <= APlace + 0.0001 then
      Low_ := Middle
    else
      High_ := Middle - 1;
  end;
  Result := Low_;
  if (Result < High(AEdges)) and (AEdges[Result + 1] - APlace < APlace - AEdges[Result]) then
    Inc(Result);
end;

function ReportBarsPicture(const AMark: TReportMark): TBytes;
const
  DotsPerMm = 12;

  procedure PutNumber(AStream: TStream; AValue: Cardinal);
  begin
    var Bytes: array[0..3] of Byte;
    for var I := 0 to 3 do
      Bytes[I] := Byte(AValue shr ((3 - I) * 8));
    AStream.WriteBuffer(Bytes, 4);
  end;

  procedure PutChunk(AStream: TStream; const AKind: string; const AData: TBytes);
  begin
    var Body := TEncoding.ASCII.GetBytes(AKind) + AData;
    PutNumber(AStream, Length(AData));
    AStream.WriteBuffer(Body[0], Length(Body));
    PutNumber(AStream, crc32(0, @Body[0], Length(Body)));
  end;

begin
  var Width := Max(Round(AMark.Bounds.Width * DotsPerMm), 1);
  var Height := Max(Round(AMark.Bounds.Height * DotsPerMm), 1);
  { a filter byte before each row }
  var Dots: TBytes;
  SetLength(Dots, (Width + 1) * Height);
  FillChar(Dots[0], Length(Dots), 255);
  for var I := 0 to Height - 1 do
    Dots[I * (Width + 1)] := 0;
  for var Bar in AMark.Bars do
    for var I := Max(Round((Bar.Top - AMark.Bounds.Top) * DotsPerMm), 0) to
      Min(Round((Bar.Bottom - AMark.Bounds.Top) * DotsPerMm), Height) - 1 do
      for var J := Max(Round((Bar.Left - AMark.Bounds.Left) * DotsPerMm), 0) to
        Min(Round((Bar.Right - AMark.Bounds.Left) * DotsPerMm), Width) - 1 do
        Dots[I * (Width + 1) + 1 + J] := 0;

  var Stream := TBytesStream.Create;
  var Header := TBytesStream.Create;
  try
    var Mark: TBytes := [$89, $50, $4E, $47, $0D, $0A, $1A, $0A];
    Stream.WriteBuffer(Mark[0], Length(Mark));
    PutNumber(Header, Width);
    PutNumber(Header, Height);
    { 8 bits of gray }
    var Kind: TBytes := [8, 0, 0, 0, 0];
    Header.WriteBuffer(Kind[0], Length(Kind));
    PutChunk(Stream, 'IHDR', Copy(Header.Bytes, 0, Header.Size));
    var Packed_: TBytes;
    ZCompress(Dots, Packed_);
    PutChunk(Stream, 'IDAT', Packed_);
    PutChunk(Stream, 'IEND', nil);
    Result := Copy(Stream.Bytes, 0, Stream.Size);
  finally
    Header.Free;
    Stream.Free;
  end;
end;
{$ENDREGION}

end.
