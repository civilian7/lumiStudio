unit Reporting.PageFile;

{ The pages of a report as a file (.lumipages): what a report server sends and an application shows, prints and exports
  as if it had made them itself - texts, lines, pictures, links, the outline and the cells behind them. A font goes by
  its name: one the reading machine lacks is replaced there, and the pages' Warnings say so.

  "LUMIPAGES", the version, and the rest deflated. Reading and writing are the same code (TPageCoder), so their order
  cannot differ. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Reporting.Pages;
{$ENDREGION}

const
  ReportPagesExtension = '.lumipages';
  ReportPagesContentType = 'application/x-lumi-pages';

type
  { not such a file, a broken one, or a later version's }
  EReportPageFile = class(Exception);

  TReportPageFile = class
  public
    class procedure SaveToStream(APages: TReportPages; AStream: TStream); static;
    class procedure SaveToFile(APages: TReportPages; const AFileName: string); static;
    class function ToBytes(APages: TReportPages): TBytes; static;
    { the caller frees the pages }
    class function LoadFromStream(AStream: TStream): TReportPages; static;
    class function LoadFromFile(const AFileName: string): TReportPages; static;
    class function FromBytes(const ABytes: TBytes): TReportPages; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Variants,
  System.ZLib,
  System.Generics.Collections,
  Data.FmtBcd,
  Reporting.Numbers,
  Reporting.Model,
  Reporting.Fonts,
  Reporting.Engine;
{$ENDREGION}

resourcestring
  SReportPagesNone = '리포트 페이지 파일이 아닙니다';
  SReportPagesBroken = '리포트 페이지 파일이 손상되었습니다';
  SReportPagesLater = '더 새로운 버전에서 만든 리포트 페이지 파일입니다';

const
  Signature: array[0..8] of Byte = ($4C, $55, $4D, $49, $50, $41, $47, $45, $53);
  FormatVersion = 1;
  LongestText = 64 * 1024 * 1024;
  LargestImage = 512 * 1024 * 1024;
  { added to a list at a time: a wrong count ends at the end of the file and not of the memory }
  BytesAtOnce = 1024 * 1024;

type
  TValueKind = (vkNone, vkInteger, vkFloat, vkCurrency, vkDate, vkBoolean, vkText);

  { Passes each value one way or the other }
  TPageCoder = class
  strict private
    FFaces: TList<TReportFace>;
    FIsReading: Boolean;
    FPages: TReportPages;
    FSources: TDictionary<NativeUInt, Integer>;
    FStream: TStream;
    procedure Bytes(var AData; ACount: Integer);
    procedure Blob(var AValue: TBytes; ALargest: Integer);
    procedure Flag(var AValue: Boolean);
    procedure Number(var AValue: Integer);
    procedure Real(var AValue: Double);
    procedure Color(var AValue: TReportColor);
    procedure Text(var AValue: string);
    { an enumeration's or a small set's place; the largest it may have }
    procedure Small(var AValue: Byte; ALargest: Byte);
    { how many follow }
    function Count(ACount: Integer): Integer;
    procedure Value(var AValue: Variant);
    procedure Rect(var AValue: TReportRect);
    procedure Outputs(var AValue: TReportOutputs);
    procedure Line(var AValue: TReportLineStyle);
    procedure Face(var AFace: TReportFace);
    procedure Origin(var ASource: NativeUInt);
    procedure Edge(var AEdge: TReportEdge);
    procedure Part(var APart: TReportCellPart);
    procedure Cell(var ACell: TReportCell);
    procedure Mark(var AMark: TReportMark);
    procedure Link(var ALink: TReportLink);
    procedure Page(APage: TReportPage);
  public
    constructor Create(APages: TReportPages; AStream: TStream; AIsReading: Boolean);
    destructor Destroy; override;
    procedure Run;
  end;

function Broken: EReportPageFile;
begin
  Result := EReportPageFile.Create(SRes(@SReportPagesBroken));
end;

constructor TPageCoder.Create(APages: TReportPages; AStream: TStream; AIsReading: Boolean);
begin
  inherited Create;
  FPages := APages;
  FStream := AStream;
  FIsReading := AIsReading;
  FFaces := TList<TReportFace>.Create;
  FSources := TDictionary<NativeUInt, Integer>.Create;
end;

destructor TPageCoder.Destroy;
begin
  FSources.Free;
  FFaces.Free;
  inherited;
end;

{$REGION 'values'}
procedure TPageCoder.Bytes(var AData; ACount: Integer);
begin
  if ACount = 0 then
    Exit;
  if FIsReading then
    FStream.ReadBuffer(AData, ACount)
  else
    FStream.WriteBuffer(AData, ACount);
end;

procedure TPageCoder.Blob(var AValue: TBytes; ALargest: Integer);
begin
  var Size: Integer := Length(AValue);
  Number(Size);
  if (Size < 0) or (Size > ALargest) then
    raise Broken;

  if not FIsReading then
  begin
    if Size > 0 then
      Bytes(AValue[0], Size);
    Exit;
  end;

  AValue := nil;
  var Done := 0;
  while Done < Size do
  begin
    var Step := if Size - Done > BytesAtOnce then BytesAtOnce else Size - Done;
    SetLength(AValue, Done + Step);
    Bytes(AValue[Done], Step);
    Inc(Done, Step);
  end;
end;

procedure TPageCoder.Small(var AValue: Byte; ALargest: Byte);
begin
  Bytes(AValue, 1);
  if AValue > ALargest then
    raise Broken;
end;

procedure TPageCoder.Flag(var AValue: Boolean);
begin
  var Place: Byte := Ord(AValue);
  Small(Place, 1);
  AValue := Place = 1;
end;

procedure TPageCoder.Number(var AValue: Integer);
begin
  Bytes(AValue, SizeOf(AValue));
end;

procedure TPageCoder.Real(var AValue: Double);
begin
  Bytes(AValue, SizeOf(AValue));
end;

procedure TPageCoder.Color(var AValue: TReportColor);
begin
  Bytes(AValue, SizeOf(AValue));
end;

procedure TPageCoder.Text(var AValue: string);
begin
  var Encoded: TBytes := if FIsReading then nil else TEncoding.UTF8.GetBytes(AValue);
  Blob(Encoded, LongestText);
  if FIsReading then
    AValue := TEncoding.UTF8.GetString(Encoded);
end;

function TPageCoder.Count(ACount: Integer): Integer;
begin
  Result := ACount;
  Number(Result);
  if Result < 0 then
    raise Broken;
end;

procedure TPageCoder.Value(var AValue: Variant);
begin
  var Kind := vkNone;
  if not FIsReading then
    case VarType(AValue) and varTypeMask of
      varEmpty, varNull: Kind := vkNone;
      varSmallint, varInteger, varShortInt, varByte, varWord, varLongWord, varInt64: Kind := vkInteger;
      varCurrency: Kind := vkCurrency;
      varDate: Kind := vkDate;
      varBoolean: Kind := vkBoolean;
      varSingle, varDouble: Kind := vkFloat;
    else
      { more digits than a number of the file keeps: their text, as an Excel cell has them too }
      Kind := if VarIsFMTBcd(AValue) and not ReportValueIsLong(AValue) then vkFloat else vkText;
    end;
  var Place: Byte := Ord(Kind);
  Small(Place, Ord(High(TValueKind)));

  case TValueKind(Place) of
    vkNone:
      if FIsReading then
        AValue := Null;
    vkInteger, vkCurrency:
      begin
        var Whole: Int64 := 0;
        var Money: Currency := 0;
        if not FIsReading then
          if TValueKind(Place) = vkInteger then
            Whole := AValue
          else
          begin
            Money := AValue;
            Move(Money, Whole, SizeOf(Whole));
          end;
        Bytes(Whole, SizeOf(Whole));
        if FIsReading then
          if TValueKind(Place) = vkInteger then
            AValue := Whole
          else
          begin
            Move(Whole, Money, SizeOf(Money));
            AValue := Money;
          end;
      end;
    vkFloat, vkDate:
      begin
        var Amount: Double := if FIsReading then 0 else Double(AValue);
        Real(Amount);
        if FIsReading then
          AValue := if TValueKind(Place) = vkDate then VarFromDateTime(Amount) else Variant(Amount);
      end;
    vkBoolean:
      begin
        var IsTrue := not FIsReading and Boolean(AValue);
        Flag(IsTrue);
        if FIsReading then
          AValue := IsTrue;
      end;
    vkText:
      begin
        var Written := if FIsReading then '' else if VarIsFMTBcd(AValue) then ReportNumberText(AValue) else
          VarToStr(AValue);
        Text(Written);
        if FIsReading then
          AValue := Written;
      end;
  end;
end;
{$ENDREGION}

{$REGION 'the parts of a page'}
procedure TPageCoder.Rect(var AValue: TReportRect);
begin
  Real(AValue.Left);
  Real(AValue.Top);
  Real(AValue.Width);
  Real(AValue.Height);
end;

procedure TPageCoder.Outputs(var AValue: TReportOutputs);
begin
  var Written: Byte := 0;
  for var Output := Low(TReportOutput) to High(TReportOutput) do
    if Output in AValue then
      Written := Written or (1 shl Ord(Output));
  Small(Written, (1 shl (Ord(High(TReportOutput)) + 1)) - 1);
  AValue := [];
  for var Output := Low(TReportOutput) to High(TReportOutput) do
    if Written and (1 shl Ord(Output)) <> 0 then
      Include(AValue, Output);
end;

procedure TPageCoder.Line(var AValue: TReportLineStyle);
begin
  var Place: Byte := Ord(AValue);
  Small(Place, Ord(High(TReportLineStyle)));
  AValue := TReportLineStyle(Place);
end;

{ 0: none; one not met before is said by name }
procedure TPageCoder.Face(var AFace: TReportFace);
begin
  var Place: Integer := if FIsReading or (AFace = nil) then 0 else FFaces.IndexOf(AFace) + 1;
  if not FIsReading and (AFace <> nil) and (Place = 0) then
    Place := FFaces.Count + 1;
  Number(Place);
  if (Place < 0) or (Place > FFaces.Count + 1) then
    raise Broken;
  if Place = 0 then
  begin
    AFace := nil;
    Exit;
  end;
  if Place <= FFaces.Count then
  begin
    AFace := FFaces[Place - 1];
    Exit;
  end;

  var Family := if FIsReading then '' else AFace.Family;
  var Bold := not FIsReading and AFace.Bold;
  var Italic := not FIsReading and AFace.Italic;
  Text(Family);
  Flag(Bold);
  Flag(Italic);
  if FIsReading then
    AFace := FPages.Fonts.Face(Family, Bold, Italic);
  FFaces.Add(AFace);
end;

{ An address of the machine that made the pages: a number says as much, and nothing about that machine }
procedure TPageCoder.Origin(var ASource: NativeUInt);
begin
  var Place := 0;
  if not FIsReading and (ASource <> 0) and not FSources.TryGetValue(ASource, Place) then
  begin
    Place := FSources.Count + 1;
    FSources.Add(ASource, Place);
  end;
  Number(Place);
  if FIsReading then
    ASource := NativeUInt(Cardinal(Place));
end;

procedure TPageCoder.Edge(var AEdge: TReportEdge);
begin
  Line(AEdge.Style);
  Real(AEdge.Width);
  Color(AEdge.Color);
end;

procedure TPageCoder.Part(var APart: TReportCellPart);
begin
  Text(APart.Text);
  Text(APart.FontName);
  Real(APart.FontSize);
  Flag(APart.Bold);
  Flag(APart.Italic);
  Flag(APart.Underline);
  Flag(APart.Strikeout);
  Color(APart.Color);
  Color(APart.Fill);
  Number(APart.Rise);
end;

procedure TPageCoder.Cell(var ACell: TReportCell);
begin
  Text(ACell.Text);
  Value(ACell.Value);
  Text(ACell.Format);
  Text(ACell.FontName);
  Real(ACell.FontSize);
  Flag(ACell.Bold);
  Flag(ACell.Italic);
  Flag(ACell.Underline);
  Flag(ACell.Strikeout);
  Color(ACell.Color);
  Color(ACell.Fill);
  for var Side := Low(TReportSide) to High(TReportSide) do
  begin
    var HasLine := Side in ACell.Frame;
    Flag(HasLine);
    if HasLine then
    begin
      Include(ACell.Frame, Side);
      Edge(ACell.Edges[Side]);
    end;
  end;

  var Place: Byte := Ord(ACell.Diagonal);
  Small(Place, Ord(High(TReportDiagonal)));
  ACell.Diagonal := TReportDiagonal(Place);
  if ACell.Diagonal <> dgNone then
    Edge(ACell.DiagonalEdge);
  Flag(ACell.Vertical);
  Place := Ord(ACell.HorzAlign);
  Small(Place, Ord(High(TReportHorzAlign)));
  ACell.HorzAlign := TReportHorzAlign(Place);
  Place := Ord(ACell.VertAlign);
  Small(Place, Ord(High(TReportVertAlign)));
  ACell.VertAlign := TReportVertAlign(Place);
  Flag(ACell.Wrap);
  Real(ACell.Angle);
  Real(ACell.TextHeight);
  Real(ACell.Stretch);
  Text(ACell.SignAs);

  var PartCount := Count(Length(ACell.Parts));
  for var I := 0 to PartCount - 1 do
  begin
    var One: TReportCellPart := if FIsReading then Default(TReportCellPart) else ACell.Parts[I];
    Part(One);
    if FIsReading then
      ACell.Parts := ACell.Parts + [One];
  end;
end;

procedure TPageCoder.Mark(var AMark: TReportMark);
begin
  var Place: Byte := Ord(AMark.Kind);
  Small(Place, Ord(High(TReportMarkKind)));
  AMark.Kind := TReportMarkKind(Place);
  Place := Ord(AMark.Role);
  Small(Place, Ord(High(TReportMarkRole)));
  AMark.Role := TReportMarkRole(Place);
  Rect(AMark.Bounds);
  Color(AMark.Color);
  Color(AMark.Fill);
  Real(AMark.LineWidth);
  Line(AMark.LineStyle);
  Real(AMark.Radius);
  Real(AMark.Angle);
  Real(AMark.PivotX);
  Real(AMark.PivotY);
  Flag(AMark.Clipped);
  if AMark.Clipped then
    Rect(AMark.Clip);
  Outputs(AMark.HiddenOn);
  Origin(AMark.Source);

  case AMark.Kind of
    rmText:
      begin
        Text(AMark.Text);
        Face(AMark.Face);
        if AMark.Face = nil then
          raise Broken;
        Real(AMark.FontSize);
        Flag(AMark.Underline);
        Flag(AMark.Strikeout);
        Real(AMark.SpaceExtra);
        Real(AMark.Stretch);
      end;
    rmImage:
      begin
        Number(AMark.Image);
        if (AMark.Image < 0) or (AMark.Image >= FPages.Images.Count) then
          raise Broken;
      end;
    rmBars:
      begin
        Real(AMark.ModuleWidth);
        Real(AMark.ModuleHeight);
        var BarCount := Count(Length(AMark.Bars));
        for var I := 0 to BarCount - 1 do
        begin
          if I >= Length(AMark.Bars) then
            SetLength(AMark.Bars, if BarCount - I > 1024 then I + 1024 else BarCount);
          Rect(AMark.Bars[I]);
        end;
      end;
    rmCell:
      begin
        if FIsReading then
          AMark.Cell := [Default(TReportCell)];
        Cell(AMark.Cell[0]);
      end;
  end;
end;

procedure TPageCoder.Link(var ALink: TReportLink);
begin
  Rect(ALink.Bounds);
  Text(ALink.Target);
  Outputs(ALink.HiddenOn);
end;

procedure TPageCoder.Page(APage: TReportPage);
begin
  var MarkCount := Count(APage.Marks.Count);
  for var I := 0 to MarkCount - 1 do
  begin
    var One: TReportMark := if FIsReading then Default(TReportMark) else APage.Marks[I];
    Mark(One);
    if FIsReading then
      APage.Marks.Add(One);
  end;

  var LinkCount := Count(APage.Links.Count);
  for var I := 0 to LinkCount - 1 do
  begin
    var One: TReportLink := if FIsReading then Default(TReportLink) else APage.Links[I];
    Link(One);
    if FIsReading then
      APage.Links.Add(One);
  end;
end;
{$ENDREGION}

procedure TPageCoder.Run;
begin
  var Written := FPages.Title;
  Text(Written);
  FPages.Title := Written;
  Written := FPages.Author;
  Text(Written);
  FPages.Author := Written;
  Written := FPages.Subject;
  Text(Written);
  FPages.Subject := Written;
  Written := FPages.Keywords;
  Text(Written);
  FPages.Keywords := Written;

  { before the marks that show them }
  var ImageCount := Count(FPages.Images.Count);
  for var I := 0 to ImageCount - 1 do
  begin
    var Content: TBytes := if FIsReading then nil else FPages.Images[I];
    Blob(Content, LargestImage);
    if FIsReading then
      FPages.Images.Add(Content);
  end;

  var PageCount := Count(FPages.Count);
  for var I := 0 to PageCount - 1 do
  begin
    var Width: Double := if FIsReading then 0 else FPages[I].Width;
    var Height: Double := if FIsReading then 0 else FPages[I].Height;
    Real(Width);
    Real(Height);
    if FIsReading then
      FPages.Pages.Add(TReportPage.Create(Width, Height));
    Page(FPages[I]);
  end;

  var EntryCount := Count(FPages.Outline.Count);
  for var I := 0 to EntryCount - 1 do
  begin
    var Entry: TReportOutlineEntry := if FIsReading then Default(TReportOutlineEntry) else FPages.Outline[I];
    Number(Entry.Level);
    Text(Entry.Caption);
    Number(Entry.Page);
    Real(Entry.Top);
    if (Entry.Page < 0) or (Entry.Page >= PageCount) or (Entry.Level < 0) then
      raise Broken;
    if FIsReading then
      FPages.Outline.Add(Entry);
  end;

  var SectionCount := Count(FPages.Sections.Count);
  for var I := 0 to SectionCount - 1 do
  begin
    var Section: TReportSection := if FIsReading then Default(TReportSection) else FPages.Sections[I];
    Text(Section.Title);
    Number(Section.Page);
    if (Section.Page < 0) or (Section.Page >= PageCount) then
      raise Broken;
    if FIsReading then
      FPages.Sections.Add(Section);
  end;

  var WarningCount := Count(FPages.Warnings.Count);
  for var I := 0 to WarningCount - 1 do
  begin
    Written := if FIsReading then '' else FPages.Warnings[I];
    Text(Written);
    if FIsReading then
      FPages.Warnings.Add(Written);
  end;
end;

{$REGION 'TReportPageFile'}
class procedure TReportPageFile.SaveToStream(APages: TReportPages; AStream: TStream);
begin
  AStream.WriteBuffer(Signature[0], Length(Signature));
  var Version: Byte := FormatVersion;
  AStream.WriteBuffer(Version, 1);

  var Content := autofree TMemoryStream.Create;
  var Coder := autofree TPageCoder.Create(APages, Content, False);
  Coder.Run;
  Content.Position := 0;
  ZCompressStream(Content, AStream);
end;

class procedure TReportPageFile.SaveToFile(APages: TReportPages; const AFileName: string);
begin
  { whole before the file is made }
  var Content := autofree TMemoryStream.Create;
  SaveToStream(APages, Content);
  Content.SaveToFile(AFileName);
end;

class function TReportPageFile.ToBytes(APages: TReportPages): TBytes;
begin
  var Content := autofree TBytesStream.Create;
  SaveToStream(APages, Content);
  Result := Copy(Content.Bytes, 0, Content.Size);
end;

class function TReportPageFile.LoadFromStream(AStream: TStream): TReportPages;
begin
  var Head: array[0..Length(Signature) - 1] of Byte;
  if (AStream.Read(Head[0], Length(Head)) <> Length(Head)) or not CompareMem(@Head[0], @Signature[0], Length(Head)) then
    raise EReportPageFile.Create(SRes(@SReportPagesNone));
  var Version: Byte := 0;
  if (AStream.Read(Version, 1) <> 1) or (Version = 0) then
    raise Broken;
  if Version > FormatVersion then
    raise EReportPageFile.Create(SRes(@SReportPagesLater));

  Result := TReportPages.Create;
  try
    var Content := autofree TZDecompressionStream.Create(AStream);
    var Coder := autofree TPageCoder.Create(Result, Content, True);
    Coder.Run;
  except
    on Error: Exception do
    begin
      Result.Free;
      { a font that cannot be had and a memory that is full are what they are }
      if (Error is EReportPageFile) or (Error is EReportFont) or (Error is EOutOfMemory) then
        raise;
      raise Broken;
    end;
  end;
  for var Family in Result.Fonts.Substituted do
    Result.Warnings.Add(ReportFontReplaced(Result.Fonts, Family));
end;

class function TReportPageFile.LoadFromFile(const AFileName: string): TReportPages;
begin
  var Content := autofree TMemoryStream.Create;
  Content.LoadFromFile(AFileName);
  Content.Position := 0;
  Result := LoadFromStream(Content);
end;

class function TReportPageFile.FromBytes(const ABytes: TBytes): TReportPages;
begin
  var Content := autofree TBytesStream.Create(ABytes);
  Result := LoadFromStream(Content);
end;
{$ENDREGION}

var
  ReportingPageFileResStrings: array[0..2] of TResStringItem;

initialization
  ReportingPageFileResStrings[0].Res := @SReportPagesNone; ReportingPageFileResStrings[0].Name := 'SReportPagesNone';
  ReportingPageFileResStrings[1].Res := @SReportPagesBroken; ReportingPageFileResStrings[1].Name := 'SReportPagesBroken';
  ReportingPageFileResStrings[2].Res := @SReportPagesLater; ReportingPageFileResStrings[2].Name := 'SReportPagesLater';
  RegisterLangStrings('Reporting.PageFile', ReportingPageFileResStrings);

finalization
  UnregisterLangStrings(ReportingPageFileResStrings);

end.
