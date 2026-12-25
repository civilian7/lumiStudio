unit Reporting.Excel;

{ A report's pages as an Excel workbook (xlsx): the cells where the report has them, numbers and dates as such, merged
  cells, borders, fills, pictures. The columns and rows come from the edges of what was printed. No Excel and no library. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Reporting.Pages;
{$ENDREGION}

type
  EReportExcel = class(Exception);

  { xsOne: all pages under each other on one sheet, the headers and footers once. xsPages: a sheet for each page, as it
    was printed }
  TReportExcelSheets = (xsOne, xsPages);

  TReportExcel = class
  public
    { AFromPage, AToPage: from 1 }
    class procedure SaveToStream(APages: TReportPages; AStream: TStream; ASheets: TReportExcelSheets = xsOne;
      AFromPage: Integer = 1; AToPage: Integer = MaxInt); static;
    class procedure SaveToFile(APages: TReportPages; const AFileName: string; ASheets: TReportExcelSheets = xsOne;
      AFromPage: Integer = 1; AToPage: Integer = MaxInt); static;
  end;

{ "#,##0", "yyyy-mm-dd hh:nn" as Excel writes them }
function ReportFormatForExcel(const AFormat: string; ADate: Boolean): string;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Variants,
  System.Math,
  System.Zip,
  System.ZLib,
  System.Generics.Collections,
  System.Generics.Defaults,
  Reporting.Model,
  Reporting.Expressions;
{$ENDREGION}

resourcestring
  SReportExcelTooLarge = '엑셀 시트에 담을 수 없는 크기입니다: %d행 %d열';
  SReportExcelOverlap = '다른 글과 겹쳐 엑셀에 넣지 못한 글이 있습니다: %s';

const
  { edges nearer than this are one, millimetres }
  EdgeStep = 0.4;
  MaxRow = 1048576;
  MaxColumn = 16384;
  { a digit of the workbook's own font (Arial 10), in dots at 96 to an inch }
  DigitWidth = 7;
  EmuPerMm = 36000;

type
  TSide = (sdLeft, sdRight, sdTop, sdBottom);

  { one cell of the sheet }
  TGridCell = record
    Row, Column: Integer;
    Borders: array[TSide] of string;
    { into the page's cells, 1 the first; 0: an empty one }
    Source: Integer;
    { the first of its merged ones }
    IsFirst: Boolean;
    Fill: TReportColor;
  end;

  TPiece = record
    Mark: TReportMark;
    { where it is on the sheet }
    Left, Top, Right, Bottom: Double;
  end;

  TSheet = class
  public
    Name: string;
    Cells, Lines, Pictures: TList<TPiece>;
    Width, Height: Double;
    constructor Create;
    destructor Destroy; override;
  end;

  { each distinct one once, in the order it came }
  TPool = class
  private
    FNumbers: TDictionary<string, Integer>;
    FTexts: TStringList;
  public
    constructor Create(const AFirst: array of string);
    destructor Destroy; override;
    function NumberOf(const AText: string): Integer;
    function Xml(const ATag: string): string;
  end;

  TWorkbookWriter = class
  private
    FPages: TReportPages;
    { the pages asked for, from 0 }
    FFirst, FLast: Integer;
    FZip: TZipFile;
    FSheets: TObjectList<TSheet>;
    FFonts, FFills, FBorders, FFormats, FStyles: TPool;
    { the pictures' files, by image }
    FPictureCount: Integer;
    FPictureNames: TDictionary<Integer, string>;
    FExtensions: TStringList;
    procedure Put(const AFileName, AText: string);
    procedure Gather(APage: TReportPage; ASheet: TSheet; AShift: Double; const ALeaveOut: array of Boolean);
    procedure MakeSheets(ASheets: TReportExcelSheets);
    function StyleOf(const ACell: TReportCell; const AGrid: TGridCell; AHasCell: Boolean): Integer;
    procedure WriteSheet(ANumber: Integer);
    function PictureName(const APiece: TPiece): string;
    function WriteDrawing(ANumber: Integer; ASheet: TSheet; const AColumns, ARows: TArray<Double>): Boolean;
  public
    constructor Create(APages: TReportPages; AFirst, ALast: Integer);
    destructor Destroy; override;
    procedure Write(AStream: TStream; ASheets: TReportExcelSheets);
  end;

{$REGION 'helpers'}
function Num(AValue: Double): string;
begin
  Result := FloatToStrF(RoundTo(AValue, -4), ffGeneral, 12, 0, TFormatSettings.Invariant);
end;

{ XML takes no control characters but these three }
function Escaped(const AText: string): string;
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

{ 1 -> A, 27 -> AA }
function ColumnName(AColumn: Integer): string;
begin
  Result := '';
  while AColumn > 0 do
  begin
    Result := Char(Ord('A') + (AColumn - 1) mod 26) + Result;
    AColumn := (AColumn - 1) div 26;
  end;
end;

function ColorXml(AColor: TReportColor): string;
begin
  Result := 'rgb="' + IntToHex(AColor or $FF000000, 8) + '"';
end;

function ReportFormatForExcel(const AFormat: string; ADate: Boolean): string;
begin
  if AFormat = '' then
    Exit(if ADate then 'yyyy\-mm\-dd' else 'General');
  if not ADate then
  begin
    { 'text' is a quoted one in both, Excel takes double quotes only }
    Result := '';
    for var Letter in AFormat do
      Result := Result + (if Letter = '''' then '"' else Letter);
    Exit;
  end;

  Result := '';
  var Quoted := False;
  for var Letter in AFormat do
    if (Letter = '"') or (Letter = '''') then
    begin
      Quoted := not Quoted;
      Result := Result + '"';
    end
    else if Quoted then
      Result := Result + Letter
    else
      case Letter of
        { minutes: m after an h there }
        'n', 'N': Result := Result + 'm';
        'y', 'Y', 'm', 'M', 'd', 'D', 'h', 'H', 's', 'S': Result := Result + LowerCase(Letter);
        '/', ':', ' ', ',': Result := Result + Letter;
        '-', '.': Result := Result + '\' + Letter;
      else
        Result := Result + '"' + Letter + '"';
      end;
  if Quoted then
    Result := Result + '"';
end;

{ black bars on white, a PNG }
function BarsPicture(const AMark: TReportMark): TBytes;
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

{ sorted, those close together as one }
function JoinEdges(AEdges: TList<Double>): TArray<Double>;
begin
  AEdges.Sort;
  Result := nil;
  SetLength(Result, AEdges.Count);
  var Count := 0;
  for var Edge in AEdges do
    if (Count = 0) or (Edge - Result[Count - 1] > EdgeStep) then
    begin
      Result[Count] := Edge;
      Inc(Count);
    end;
  SetLength(Result, Count);
end;

{ the edge nearest to a place }
function EdgeAt(const AEdges: TArray<Double>; APlace: Double): Integer;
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

function BorderOf(const AMark: TReportCell): string;
begin
  var Line := if AMark.FrameStyle = lsDash then 'dashed' else if AMark.FrameStyle = lsDot then 'dotted' else
    if AMark.FrameWidth < 0.08 then 'hair' else if AMark.FrameWidth <= 0.35 then 'thin' else
    if AMark.FrameWidth <= 0.7 then 'medium' else 'thick';
  Result := Format('style="%s"><color %s/>', [Line, ColorXml(AMark.FrameColor)]);
end;
{$ENDREGION}

{$REGION 'TSheet, TPool'}
constructor TSheet.Create;
begin
  inherited Create;
  Cells := TList<TPiece>.Create;
  Lines := TList<TPiece>.Create;
  Pictures := TList<TPiece>.Create;
end;

destructor TSheet.Destroy;
begin
  Pictures.Free;
  Lines.Free;
  Cells.Free;
  inherited;
end;

constructor TPool.Create(const AFirst: array of string);
begin
  inherited Create;
  FNumbers := TDictionary<string, Integer>.Create;
  FTexts := TStringList.Create;
  for var Text in AFirst do
    { also when two are alike: the numbers are the format's own }
    FNumbers.AddOrSetValue(Text, FTexts.Add(Text));
end;

destructor TPool.Destroy;
begin
  FTexts.Free;
  FNumbers.Free;
  inherited;
end;

function TPool.NumberOf(const AText: string): Integer;
begin
  if not FNumbers.TryGetValue(AText, Result) then
  begin
    Result := FTexts.Add(AText);
    FNumbers.Add(AText, Result);
  end;
end;

function TPool.Xml(const ATag: string): string;
begin
  Result := Format('<%s count="%d">', [ATag, FTexts.Count]);
  for var I := 0 to FTexts.Count - 1 do
    Result := Result + FTexts[I];
  Result := Result + '</' + ATag + '>';
end;
{$ENDREGION}

{$REGION 'TWorkbookWriter'}
constructor TWorkbookWriter.Create(APages: TReportPages; AFirst, ALast: Integer);
begin
  inherited Create;
  FPages := APages;
  FFirst := AFirst;
  FLast := ALast;
  FZip := TZipFile.Create;
  FSheets := TObjectList<TSheet>.Create;
  { the first ones are what an empty cell has; the second fill is the format's }
  FFonts := TPool.Create(['<font><sz val="10"/><name val="Arial"/></font>']);
  FFills := TPool.Create(['<fill><patternFill patternType="none"/></fill>',
    '<fill><patternFill patternType="gray125"/></fill>']);
  FBorders := TPool.Create(['<border><left/><right/><top/><bottom/><diagonal/></border>']);
  FFormats := TPool.Create([]);
  FStyles := TPool.Create(['<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>']);
  FPictureNames := TDictionary<Integer, string>.Create;
  FExtensions := TStringList.Create;
  FExtensions.Sorted := True;
  FExtensions.Duplicates := dupIgnore;
end;

destructor TWorkbookWriter.Destroy;
begin
  FExtensions.Free;
  FPictureNames.Free;
  FStyles.Free;
  FFormats.Free;
  FBorders.Free;
  FFills.Free;
  FFonts.Free;
  FSheets.Free;
  FZip.Free;
  inherited;
end;

procedure TWorkbookWriter.Put(const AFileName, AText: string);
begin
  FZip.Add(TEncoding.UTF8.GetBytes('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'#10 + AText), AFileName);
end;

{ a page's cells, lines and pictures; ALeaveOut by role }
procedure TWorkbookWriter.Gather(APage: TReportPage; ASheet: TSheet; AShift: Double; const ALeaveOut: array of Boolean);

  procedure Take(ATarget: TList<TPiece>; const AMark: TReportMark; const ABounds: TReportRect);
  begin
    var Piece: TPiece;
    Piece.Mark := AMark;
    Piece.Left := Min(ABounds.Left, ABounds.Right);
    Piece.Right := Max(ABounds.Left, ABounds.Right);
    Piece.Top := Min(ABounds.Top, ABounds.Bottom) + AShift;
    Piece.Bottom := Max(ABounds.Top, ABounds.Bottom) + AShift;
    ATarget.Add(Piece);
  end;

begin
  { what a cell says needs no marks of its own }
  var Said := TDictionary<NativeUInt, Boolean>.Create;
  try
    for var Mark in APage.Marks do
      if Mark.Kind = rmCell then
        Said.AddOrSetValue(Mark.Source, True);

    for var Mark in APage.Marks do
    begin
      if ALeaveOut[Ord(Mark.Role)] or (roExport in Mark.HiddenOn) or (Mark.Kind <> rmCell) and (Mark.Source <> 0) and
        Said.ContainsKey(Mark.Source) then
        Continue;
      case Mark.Kind of
        rmCell:
          { an empty text without a look is nothing }
          if (Mark.Cell[0].Text <> '') or (Mark.Cell[0].Frame <> []) or (Mark.Cell[0].Fill shr 24 <> 0) then
            Take(ASheet.Cells, Mark, Mark.Bounds);

        rmLine:
          { upright and level ones; Excel has no others between cells }
          if SameValue(Mark.Bounds.Width, 0, EdgeStep) <> SameValue(Mark.Bounds.Height, 0, EdgeStep) then
            Take(ASheet.Lines, Mark, Mark.Bounds);

        rmFrame, rmRoundRect, rmFill:
          Take(ASheet.Lines, Mark, Mark.Bounds);

        rmImage, rmBars:
          Take(ASheet.Pictures, Mark, Mark.Bounds);

        rmText:
          { a barcode's own }
          if Mark.Angle = 0 then
          begin
            var Whole := Default(TReportMark);
            Whole.Kind := rmCell;
            SetLength(Whole.Cell, 1);
            Whole.Cell[0].Text := Mark.Text;
            Whole.Cell[0].Value := Null;
            Whole.Cell[0].FontName := Mark.Face.Family;
            Whole.Cell[0].FontSize := Mark.FontSize;
            Whole.Cell[0].Bold := Mark.Face.Bold;
            Whole.Cell[0].Italic := Mark.Face.Italic;
            Whole.Cell[0].Color := Mark.Color;
            Whole.Cell[0].HorzAlign := haCenter;
            Whole.Cell[0].VertAlign := vaMiddle;
            Take(ASheet.Cells, Whole, TReportRect.Make(Mark.Bounds.Left, Mark.Bounds.Top - Mark.Bounds.Height * 0.8,
              Mark.Bounds.Width, Mark.Bounds.Height));
          end;
      else
        { an ellipse }
      end;
    end;
  finally
    Said.Free;
  end;
end;

procedure TWorkbookWriter.MakeSheets(ASheets: TReportExcelSheets);
begin
  if ASheets = xsPages then
  begin
    for var I := FFirst to FLast do
    begin
      var Sheet := TSheet.Create;
      FSheets.Add(Sheet);
      Sheet.Name := IntToStr(I + 1);
      Gather(FPages[I], Sheet, 0, [False, False, False, False, True]);
    end;
    Exit;
  end;

  var Sheet := TSheet.Create;
  FSheets.Add(Sheet);
  { no sheet may be called so: a letter of a path, an empty or a long name }
  var Title := '';
  for var Letter in FPages.Title do
    if (Pos(Letter, '[]:*?/\''') = 0) and (Letter >= ' ') then
      Title := Title + Letter;
  Title := Trim(Copy(Title, 1, 31));
  Sheet.Name := if Title = '' then 'Sheet1' else Title;

  var Place: Double := 0;
  { a long title may leave none on the first page }
  var HeaderShown := False;
  for var I := FFirst to FLast do
  begin
    var First := I = FFirst;
    var Last := I = FLast;
    { the page's header at the top, its footer at the end }
    var LeaveOut: array[0..4] of Boolean;
    LeaveOut[Ord(mrContent)] := False;
    LeaveOut[Ord(mrPageHeader)] := HeaderShown;
    LeaveOut[Ord(mrPageFooter)] := not Last;
    LeaveOut[Ord(mrRepeated)] := not First;
    LeaveOut[Ord(mrBackground)] := True;

    { this page's rows go on where the last one's ended }
    var Top := MaxDouble;
    var Bottom: Double := 0;
    var FooterTop := MaxDouble;
    for var Mark in FPages[I].Marks do
    begin
      if LeaveOut[Ord(Mark.Role)] or (roExport in Mark.HiddenOn) or (Mark.Kind = rmText) then
        Continue;
      if Mark.Role = mrPageHeader then
        HeaderShown := True;
      var MarkTop := Min(Mark.Bounds.Top, Mark.Bounds.Bottom);
      Top := Min(Top, MarkTop);
      if Mark.Role = mrPageFooter then
        FooterTop := Min(FooterTop, MarkTop)
      else
        Bottom := Max(Bottom, Max(Mark.Bounds.Top, Mark.Bounds.Bottom));
    end;
    if Top = MaxDouble then
      Continue;
    if Last and (FooterTop < MaxDouble) then
    begin
      { without the empty rest of the page before it }
      Gather(FPages[I], Sheet, Place - Top, [False, LeaveOut[Ord(mrPageHeader)], True, not First, True]);
      if Bottom > 0 then
        Place := Place + Bottom - Top + 2;
      Gather(FPages[I], Sheet, Place - FooterTop, [True, True, False, True, True]);
    end
    else
    begin
      Gather(FPages[I], Sheet, Place - Top, LeaveOut);
      Place := Place + Bottom - Top;
    end;
  end;
end;

function TWorkbookWriter.StyleOf(const ACell: TReportCell; const AGrid: TGridCell; AHasCell: Boolean): Integer;
begin
  var Border := '<border>';
  for var Side := sdLeft to sdBottom do
  begin
    var SideName := if Side = sdLeft then 'left' else if Side = sdRight then 'right' else if Side = sdTop then 'top'
      else 'bottom';
    if AGrid.Borders[Side] = '' then
      Border := Border + '<' + SideName + '/>'
    else
      Border := Border + '<' + SideName + ' ' + AGrid.Borders[Side] + '</' + SideName + '>';
  end;
  var BorderNumber := FBorders.NumberOf(Border + '<diagonal/></border>');
  var FillNumber := if AGrid.Fill shr 24 = 0 then 0 else FFills.NumberOf(
    '<fill><patternFill patternType="solid"><fgColor ' + ColorXml(AGrid.Fill) +
    '/><bgColor indexed="64"/></patternFill></fill>');
  if not AHasCell then
    Exit(FStyles.NumberOf(Format('<xf numFmtId="0" fontId="0" fillId="%d" borderId="%d" xfId="0" applyFill="1" ' +
      'applyBorder="1"/>', [FillNumber, BorderNumber])));

  var FontNumber := FFonts.NumberOf('<font>' + (if ACell.Bold then '<b/>' else '') + (if ACell.Italic then '<i/>' else '')
    + (if ACell.Strikeout then '<strike/>' else '') + (if ACell.Underline then '<u/>' else '') +
    Format('<sz val="%s"/><color %s/><name val="%s"/></font>', [Num(ACell.FontSize), ColorXml(ACell.Color),
    Escaped(ACell.FontName)]));

  var FormatNumber := 0;
  if not ReportValueIsNull(ACell.Value) and (VarIsNumeric(ACell.Value) or (VarType(ACell.Value) = varDate)) then
  begin
    var Code := ReportFormatForExcel(ACell.Format, VarType(ACell.Value) = varDate);
    if (ACell.Format = '') and (VarType(ACell.Value) = varDate) and (Frac(Double(VarToDateTime(ACell.Value))) <> 0) then
      Code := Code + ' hh:mm:ss';
    if Code <> 'General' then
      { the workbook's own start at 164 }
      FormatNumber := 164 + FFormats.NumberOf(Code);
  end;

  var Across := if ACell.HorzAlign = haCenter then 'center' else if ACell.HorzAlign = haRight then 'right' else
    if ACell.HorzAlign = haJustify then 'justify' else 'left';
  var Down := if ACell.VertAlign = vaTop then 'top' else if ACell.VertAlign = vaMiddle then 'center' else 'bottom';
  { clockwise there: 91 is one degree }
  var Turn := Round(ACell.Angle) mod 360;
  if Turn < 0 then
    Inc(Turn, 360);
  var Rotation := '';
  if (Turn > 0) and (Turn <= 90) then
    Rotation := Format(' textRotation="%d"', [90 + Turn])
  else if Turn >= 270 then
    Rotation := Format(' textRotation="%d"', [360 - Turn]);
  Result := FStyles.NumberOf(Format('<xf numFmtId="%d" fontId="%d" fillId="%d" borderId="%d" xfId="0" ' +
    'applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment ' +
    'horizontal="%s" vertical="%s"%s%s/></xf>', [FormatNumber, FontNumber, FillNumber, BorderNumber, Across, Down,
    if ACell.Wrap or (Pos(#10, ACell.Text) > 0) then ' wrapText="1"' else '', Rotation]));
end;

procedure TWorkbookWriter.WriteSheet(ANumber: Integer);
type
  TArea = record
    Left, Top, Right, Bottom: Integer;
  end;
begin
  var Sheet := FSheets[ANumber];

  { the grid }
  var Across := TList<Double>.Create;
  var Down := TList<Double>.Create;
  var Columns, Rows: TArray<Double>;
  try
    { from the paper's edge on a page's sheet, from the first thing on it otherwise }
    for var Piece in Sheet.Cells do
    begin
      Across.Add(Piece.Left);
      Across.Add(Piece.Right);
      Down.Add(Piece.Top);
      Down.Add(Piece.Bottom);
    end;
    for var Piece in Sheet.Lines do
    begin
      Across.Add(Piece.Left);
      Across.Add(Piece.Right);
      Down.Add(Piece.Top);
      Down.Add(Piece.Bottom);
    end;
    { a picture lies over the cells: only the place where it begins and ends matters }
    if (Across.Count = 0) and (Sheet.Pictures.Count > 0) then
    begin
      Across.Add(Sheet.Pictures[0].Left);
      Across.Add(Sheet.Pictures[0].Right);
      Down.Add(Sheet.Pictures[0].Top);
      Down.Add(Sheet.Pictures[0].Bottom);
    end;
    Columns := JoinEdges(Across);
    Rows := JoinEdges(Down);
  finally
    Down.Free;
    Across.Free;
  end;
  if (Length(Rows) > MaxRow) or (Length(Columns) > MaxColumn) then
    raise EReportExcel.CreateFmt(SRes(@SReportExcelTooLarge), [Length(Rows), Length(Columns)]);

  var ColumnCount := Max(High(Columns), 0);
  var RowCount := Max(High(Rows), 0);
  { row by row: only the cells something is in }
  var Grid: TArray<TArray<TGridCell>>;
  SetLength(Grid, RowCount, ColumnCount);
  var Merges := TList<string>.Create;
  var Xml := TStringBuilder.Create;
  try
    for var I := 0 to Sheet.Cells.Count - 1 do
    begin
      var Piece := Sheet.Cells[I];
      var Area: TArea;
      Area.Left := Min(EdgeAt(Columns, Piece.Left), ColumnCount - 1);
      Area.Right := Max(EdgeAt(Columns, Piece.Right), Area.Left + 1);
      Area.Top := Min(EdgeAt(Rows, Piece.Top), RowCount - 1);
      Area.Bottom := Max(EdgeAt(Rows, Piece.Bottom), Area.Top + 1);

      { where another one is already: the free part }
      while (Area.Left < Area.Right) and (Grid[Area.Top, Area.Left].Source <> 0) do
        Inc(Area.Left);
      for var K := Area.Left to Area.Right - 1 do
        if Grid[Area.Top, K].Source <> 0 then
        begin
          Area.Right := K;
          Break;
        end;
      for var J := Area.Top + 1 to Area.Bottom - 1 do
        for var K := Area.Left to Area.Right - 1 do
          if (J < Area.Bottom) and (Grid[J, K].Source <> 0) then
            Area.Bottom := J;
      if Area.Left >= Area.Right then
      begin
        if Piece.Mark.Cell[0].Text <> '' then
          FPages.Warnings.Add(SRes(@SReportExcelOverlap, [Piece.Mark.Cell[0].Text]));
        Continue;
      end;

      var Border := BorderOf(Piece.Mark.Cell[0]);
      for var J := Area.Top to Area.Bottom - 1 do
        for var K := Area.Left to Area.Right - 1 do
        begin
          Grid[J, K].Source := I + 1;
          Grid[J, K].IsFirst := (J = Area.Top) and (K = Area.Left);
          Grid[J, K].Fill := Piece.Mark.Cell[0].Fill;
          if (rsLeft in Piece.Mark.Cell[0].Frame) and (K = Area.Left) then
            Grid[J, K].Borders[sdLeft] := Border;
          if (rsRight in Piece.Mark.Cell[0].Frame) and (K = Area.Right - 1) then
            Grid[J, K].Borders[sdRight] := Border;
          if (rsTop in Piece.Mark.Cell[0].Frame) and (J = Area.Top) then
            Grid[J, K].Borders[sdTop] := Border;
          if (rsBottom in Piece.Mark.Cell[0].Frame) and (J = Area.Bottom - 1) then
            Grid[J, K].Borders[sdBottom] := Border;
        end;
      if (Area.Right - Area.Left > 1) or (Area.Bottom - Area.Top > 1) then
        Merges.Add(Format('%s%d:%s%d', [ColumnName(Area.Left + 1), Area.Top + 1, ColumnName(Area.Right), Area.Bottom]));
    end;

    { the lines and boxes that are no cell's }
    for var Piece in Sheet.Lines do
    begin
      var Left := EdgeAt(Columns, Piece.Left);
      var Right := EdgeAt(Columns, Piece.Right);
      var Top := EdgeAt(Rows, Piece.Top);
      var Bottom := EdgeAt(Rows, Piece.Bottom);
      var Look := Default(TReportCell);
      Look.FrameWidth := Piece.Mark.LineWidth;
      Look.FrameColor := Piece.Mark.Color;
      Look.FrameStyle := Piece.Mark.LineStyle;
      var Border := BorderOf(Look);
      var IsLine := Piece.Mark.Kind = rmLine;
      var IsLevel := IsLine and (Piece.Bottom - Piece.Top <= EdgeStep);
      var IsUpright := IsLine and not IsLevel;
      var HasLine := IsLine or (Piece.Mark.Kind <> rmFill) and (Piece.Mark.LineWidth > 0) and
        (Piece.Mark.Color shr 24 <> 0);

      if HasLine and not IsUpright then
        for var K := Left to Right - 1 do
        begin
          { under what is above it, or over the first row }
          if Top > 0 then
            Grid[Top - 1, K].Borders[sdBottom] := Border
          else
            Grid[Top, K].Borders[sdTop] := Border;
          if not IsLine and (Bottom > 0) then
            Grid[Bottom - 1, K].Borders[sdBottom] := Border;
        end;
      if HasLine and not IsLevel then
        for var J := Top to Bottom - 1 do
        begin
          if Left > 0 then
            Grid[J, Left - 1].Borders[sdRight] := Border
          else
            Grid[J, Left].Borders[sdLeft] := Border;
          if not IsLine and (Right > 0) then
            Grid[J, Right - 1].Borders[sdRight] := Border;
        end;
      if not IsLine and (Piece.Mark.Fill shr 24 <> 0) then
        for var J := Top to Bottom - 1 do
          for var K := Left to Right - 1 do
            if Grid[J, K].Fill shr 24 = 0 then
              Grid[J, K].Fill := Piece.Mark.Fill;
    end;

    var PageWidth := if FPages.Count > 0 then FPages[0].Width else 210;
    var PageHeight := if FPages.Count > 0 then FPages[0].Height else 297;
    Xml.Append('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" ' +
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheetPr><pageSetUpPr ' +
      'fitToPage="1"/></sheetPr><sheetViews><sheetView showGridLines="0" workbookViewId="0"/></sheetViews>' +
      '<sheetFormatPr defaultRowHeight="13"/>');
    if ColumnCount > 0 then
    begin
      Xml.Append('<cols>');
      for var I := 0 to ColumnCount - 1 do
        Xml.Append(Format('<col min="%d" max="%d" width="%s" customWidth="1"/>', [I + 1, I + 1,
          Num(Min((Columns[I + 1] - Columns[I]) / 25.4 * 96 / DigitWidth, 255))]));
      Xml.Append('</cols>');
    end;

    Xml.Append('<sheetData>');
    for var J := 0 to RowCount - 1 do
    begin
      { 409 points is the highest Excel has }
      Xml.Append(Format('<row r="%d" ht="%s" customHeight="1">', [J + 1,
        Num(Min((Rows[J + 1] - Rows[J]) / 25.4 * 72, 409))]));
      for var K := 0 to ColumnCount - 1 do
      begin
        var Here := Grid[J, K];
        var HasBorder := (Here.Borders[sdLeft] <> '') or (Here.Borders[sdRight] <> '') or
          (Here.Borders[sdTop] <> '') or (Here.Borders[sdBottom] <> '');
        if (Here.Source = 0) and not HasBorder and (Here.Fill shr 24 = 0) then
          Continue;
        var Place := ColumnName(K + 1) + IntToStr(J + 1);
        if Here.Source = 0 then
        begin
          Xml.Append(Format('<c r="%s" s="%d"/>', [Place, StyleOf(Default(TReportCell), Here, False)]));
          Continue;
        end;

        var Cell := Sheet.Cells[Here.Source - 1].Mark.Cell[0];
        var Style := StyleOf(Cell, Here, True);
        if not Here.IsFirst or (Cell.Text = '') then
          Xml.Append(Format('<c r="%s" s="%d"/>', [Place, Style]))
        else if not ReportValueIsNull(Cell.Value) and (VarType(Cell.Value) = varDate) and
          (Double(VarToDateTime(Cell.Value)) >= 61) then
          { the same days since March 1900 }
          Xml.Append(Format('<c r="%s" s="%d"><v>%s</v></c>', [Place, Style,
            FloatToStrF(Double(VarToDateTime(Cell.Value)), ffGeneral, 15, 0, TFormatSettings.Invariant)]))
        else if not ReportValueIsNull(Cell.Value) and VarIsNumeric(Cell.Value) and
          (VarType(Cell.Value) <> varBoolean) then
          Xml.Append(Format('<c r="%s" s="%d"><v>%s</v></c>', [Place, Style,
            if VarIsOrdinal(Cell.Value) then IntToStr(Int64(Cell.Value)) else
            FloatToStrF(Double(Cell.Value), ffGeneral, 17, 0, TFormatSettings.Invariant)]))
        else
        begin
          Xml.Append(Format('<c r="%s" s="%d" t="inlineStr"><is>', [Place, Style]));
          if Cell.Parts = nil then
            Xml.Append('<t xml:space="preserve">').Append(Escaped(Copy(Cell.Text, 1, 32767))).Append('</t>')
          else
          begin
            var Room := 32767;
            for var Part in Cell.Parts do
              if (Part.Text <> '') and (Room > 0) then
              begin
                Xml.Append('<r><rPr>');
                if Part.Bold then
                  Xml.Append('<b/>');
                if Part.Italic then
                  Xml.Append('<i/>');
                if Part.Strikeout then
                  Xml.Append('<strike/>');
                if Part.Underline then
                  Xml.Append('<u/>');
                if Part.Rise <> 0 then
                  Xml.Append(if Part.Rise > 0 then '<vertAlign val="superscript"/>' else '<vertAlign val="subscript"/>');
                Xml.Append(Format('<sz val="%s"/><color rgb="%s"/><rFont val="%s"/></rPr><t xml:space="preserve">%s</t></r>',
                  [FloatToStrF(Part.FontSize, ffGeneral, 5, 0, TFormatSettings.Invariant), IntToHex(Part.Color, 8),
                  Escaped(Part.FontName), Escaped(Copy(Part.Text, 1, Room))]));
                Dec(Room, Length(Part.Text));
              end;
          end;
          Xml.Append('</is></c>');
        end;
      end;
      Xml.Append('</row>');
    end;
    Xml.Append('</sheetData>');
    if Merges.Count > 0 then
    begin
      Xml.Append(Format('<mergeCells count="%d">', [Merges.Count]));
      for var Merge in Merges do
        Xml.Append('<mergeCell ref="').Append(Merge).Append('"/>');
      Xml.Append('</mergeCells>');
    end;

    { as wide as the paper; as many pages as it takes }
    Xml.Append('<pageMargins left="0.4" right="0.4" top="0.4" bottom="0.4" header="0.2" footer="0.2"/>');
    var Longer := Max(PageWidth, PageHeight);
    var Paper := if SameValue(Longer, 420, 1) then 8 else if SameValue(Longer, 210, 1) then 11 else
      if SameValue(Longer, 364, 1) then 12 else if SameValue(Longer, 257, 1) then 13 else
      if SameValue(Longer, 279.4, 1) then 1 else if SameValue(Longer, 355.6, 1) then 5 else 9;
    Xml.Append(Format('<pageSetup paperSize="%d" orientation="%s" fitToWidth="1" fitToHeight="0"/>', [Paper,
      if PageWidth > PageHeight then 'landscape' else 'portrait']));
    if WriteDrawing(ANumber, Sheet, Columns, Rows) then
      Xml.Append('<drawing r:id="rId1"/>');
    Xml.Append('</worksheet>');
    Put(Format('xl/worksheets/sheet%d.xml', [ANumber + 1]), Xml.ToString);
  finally
    Xml.Free;
    Merges.Free;
  end;
end;

function TWorkbookWriter.PictureName(const APiece: TPiece): string;
begin
  var IsBars := APiece.Mark.Kind = rmBars;
  if not IsBars and FPictureNames.TryGetValue(APiece.Mark.Image, Result) then
    Exit;

  var Bytes := if IsBars then BarsPicture(APiece.Mark) else FPages.Images[APiece.Mark.Image];
  var Extension := 'png';
  if (Length(Bytes) > 2) and not IsBars then
    if Bytes[0] = $FF then
      Extension := 'jpeg'
    else if Bytes[0] = Ord('G') then
      Extension := 'gif'
    else if Bytes[0] = Ord('B') then
      Extension := 'bmp';
  Inc(FPictureCount);
  Result := Format('image%d.%s', [FPictureCount, Extension]);
  FExtensions.Add(Extension);
  FZip.Add(Bytes, 'xl/media/' + Result);
  if not IsBars then
    FPictureNames.Add(APiece.Mark.Image, Result);
end;

function TWorkbookWriter.WriteDrawing(ANumber: Integer; ASheet: TSheet; const AColumns, ARows: TArray<Double>): Boolean;
begin
  Result := (ASheet.Pictures.Count > 0) and (Length(AColumns) > 0) and (Length(ARows) > 0);
  if not Result then
    Exit;

  var Relations := '';
  var Shapes := TStringBuilder.Create;
  try
    for var I := 0 to ASheet.Pictures.Count - 1 do
    begin
      var Piece := ASheet.Pictures[I];
      { the cell its corner is in, and how far in }
      var Column := 0;
      while (Column < High(AColumns) - 1) and (AColumns[Column + 1] <= Piece.Left + 0.0001) do
        Inc(Column);
      var Row := 0;
      while (Row < High(ARows) - 1) and (ARows[Row + 1] <= Piece.Top + 0.0001) do
        Inc(Row);
      Shapes.Append(Format('<xdr:oneCellAnchor><xdr:from><xdr:col>%d</xdr:col><xdr:colOff>%d</xdr:colOff><xdr:row>%d' +
        '</xdr:row><xdr:rowOff>%d</xdr:rowOff></xdr:from><xdr:ext cx="%d" cy="%d"/>', [Column,
        Round(Max(Piece.Left - AColumns[Column], 0) * EmuPerMm), Row, Round(Max(Piece.Top - ARows[Row], 0) * EmuPerMm),
        Round((Piece.Right - Piece.Left) * EmuPerMm), Round((Piece.Bottom - Piece.Top) * EmuPerMm)]));
      Shapes.Append(Format('<xdr:pic><xdr:nvPicPr><xdr:cNvPr id="%d" name="%d"/><xdr:cNvPicPr/></xdr:nvPicPr>' +
        '<xdr:blipFill><a:blip r:embed="rId%d"/><a:stretch><a:fillRect/></a:stretch></xdr:blipFill><xdr:spPr>' +
        '<a:prstGeom prst="rect"><a:avLst/></a:prstGeom></xdr:spPr></xdr:pic><xdr:clientData/></xdr:oneCellAnchor>',
        [I + 2, I + 1, I + 1]));
      Relations := Relations + Format('<Relationship Id="rId%d" Type="http://schemas.openxmlformats.org/' +
        'officeDocument/2006/relationships/image" Target="../media/%s"/>', [I + 1, PictureName(Piece)]);
    end;
    Put(Format('xl/drawings/drawing%d.xml', [ANumber + 1]), '<xdr:wsDr ' +
      'xmlns:xdr="http://schemas.openxmlformats.org/drawingml/2006/spreadsheetDrawing" ' +
      'xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" ' +
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">' + Shapes.ToString + '</xdr:wsDr>');
  finally
    Shapes.Free;
  end;
  Put(Format('xl/drawings/_rels/drawing%d.xml.rels', [ANumber + 1]),
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">' + Relations +
    '</Relationships>');
  Put(Format('xl/worksheets/_rels/sheet%d.xml.rels', [ANumber + 1]),
    '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" ' +
    'Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/drawing" ' +
    Format('Target="../drawings/drawing%d.xml"/></Relationships>', [ANumber + 1]));
end;

procedure TWorkbookWriter.Write(AStream: TStream; ASheets: TReportExcelSheets);
const
  Relationships = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
  ContentType = 'application/vnd.openxmlformats-officedocument.';
begin
  MakeSheets(ASheets);
  if FSheets.Count = 0 then
  begin
    FSheets.Add(TSheet.Create);
    FSheets[0].Name := 'Sheet1';
  end;

  FZip.Open(AStream, zmWrite);
  var Types := '';
  var Names := '';
  var Links := '';
  for var I := 0 to FSheets.Count - 1 do
  begin
    WriteSheet(I);
    Types := Types + Format('<Override PartName="/xl/worksheets/sheet%d.xml" ContentType="%sspreadsheetml.worksheet+xml"/>',
      [I + 1, ContentType]);
    if FSheets[I].Pictures.Count > 0 then
      Types := Types + Format('<Override PartName="/xl/drawings/drawing%d.xml" ContentType="%sdrawing+xml"/>', [I + 1,
        ContentType]);
    Names := Names + Format('<sheet name="%s" sheetId="%d" r:id="rId%d"/>', [Escaped(FSheets[I].Name), I + 1, I + 1]);
    Links := Links + Format('<Relationship Id="rId%d" Type="%s/worksheet" Target="worksheets/sheet%d.xml"/>', [I + 1,
      Relationships, I + 1]);
  end;

  var Formats := '';
  if FFormats.FTexts.Count > 0 then
  begin
    Formats := Format('<numFmts count="%d">', [FFormats.FTexts.Count]);
    for var I := 0 to FFormats.FTexts.Count - 1 do
      Formats := Formats + Format('<numFmt numFmtId="%d" formatCode="%s"/>', [164 + I, Escaped(FFormats.FTexts[I])]);
    Formats := Formats + '</numFmts>';
  end;
  Put('xl/styles.xml', '<styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">' + Formats +
    FFonts.Xml('fonts') + FFills.Xml('fills') + FBorders.Xml('borders') +
    '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>' +
    FStyles.Xml('cellXfs') + '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>' +
    '</styleSheet>');
  Put('xl/workbook.xml', '<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="' +
    Relationships + '"><sheets>' + Names + '</sheets></workbook>');
  Put('xl/_rels/workbook.xml.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
    + Links + Format('<Relationship Id="rId%d" Type="%s/styles" Target="styles.xml"/></Relationships>',
    [FSheets.Count + 1, Relationships]));
  Put('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship ' +
    'Id="rId1" Type="' + Relationships + '/officeDocument" Target="xl/workbook.xml"/></Relationships>');
  for var Extension in FExtensions do
    Types := Types + Format('<Default Extension="%s" ContentType="image/%s"/>', [Extension, Extension]);
  Put('[Content_Types].xml', '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default ' +
    'Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ' +
    'ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="' + ContentType +
    'spreadsheetml.sheet.main+xml"/><Override PartName="/xl/styles.xml" ContentType="' + ContentType +
    'spreadsheetml.styles+xml"/>' + Types + '</Types>');
  FZip.Close;
end;
{$ENDREGION}

{$REGION 'TReportExcel'}
class procedure TReportExcel.SaveToStream(APages: TReportPages; AStream: TStream; ASheets: TReportExcelSheets;
  AFromPage, AToPage: Integer);
begin
  var Writer := TWorkbookWriter.Create(APages, Max(AFromPage, 1) - 1, Min(AToPage, APages.Count) - 1);
  try
    Writer.Write(AStream, ASheets);
  finally
    Writer.Free;
  end;
end;

class procedure TReportExcel.SaveToFile(APages: TReportPages; const AFileName: string; ASheets: TReportExcelSheets;
  AFromPage, AToPage: Integer);
begin
  { whole in memory first: a failure leaves the file that was there }
  var Buffer := TMemoryStream.Create;
  try
    SaveToStream(APages, Buffer, ASheets, AFromPage, AToPage);
    Buffer.SaveToFile(AFileName);
  finally
    Buffer.Free;
  end;
end;
{$ENDREGION}

var
  ReportingExcelResStrings: array[0..1] of TResStringItem;

initialization
  ReportingExcelResStrings[0].Res := @SReportExcelTooLarge; ReportingExcelResStrings[0].Name := 'SReportExcelTooLarge';
  ReportingExcelResStrings[1].Res := @SReportExcelOverlap; ReportingExcelResStrings[1].Name := 'SReportExcelOverlap';
  RegisterLangStrings('Reporting.Excel', ReportingExcelResStrings);

finalization
  UnregisterLangStrings(ReportingExcelResStrings);

end.
