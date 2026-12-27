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

  { xsOne: all pages under each other on one sheet, the headers and footers once - of several reports joined, a sheet for
    each. xsPages: a sheet for each page, as it was printed }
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
  System.ImageFiles,
  System.Generics.Collections,
  System.Generics.Defaults,
  Reporting.Model,
  Reporting.Numbers,
  Reporting.Expressions,
  Reporting.FileParts;
{$ENDREGION}

resourcestring
  SReportExcelTooLarge = '엑셀 시트에 담을 수 없는 크기입니다: %d행 %d열';
  SReportExcelOverlap = '다른 글과 겹쳐 엑셀에 넣지 못한 글이 있습니다: %s';

const
  MaxRow = 1048576;
  MaxColumn = 16384;
  { a digit of the workbook's own font (Arial 10), in dots at 96 to an inch }
  DigitWidth = 7;
  EmuPerMm = 36000;
  { Excel prints Malgun Gothic with 1.46 to 1.59 of its size from line to line, the report with 1.33 }
  LineStretch = 1.2;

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
    { its first page's }
    PageWidth, PageHeight: Double;
    constructor Create;
    destructor Destroy; override;
  end;

  TWorkbookWriter = class
  private
    FPages: TReportPages;
    { the pages asked for, from 0 }
    FFirst, FLast: Integer;
    FZip: TZipFile;
    FSheets: TObjectList<TSheet>;
    FFonts, FFills, FBorders, FFormats, FStyles: TReportXmlPool;
    { the pictures' files, by image }
    FPictureCount: Integer;
    FPictureNames: TDictionary<Integer, string>;
    FExtensions: TStringList;
    procedure Put(const AFileName, AText: string);
    procedure Gather(APage: TReportPage; ASheet: TSheet; AShift: Double; const ALeaveOut: array of Boolean);
    procedure MakeSheets(ASheets: TReportExcelSheets);
    function NewSheet(const ATitle: string; APage: Integer): TSheet;
    procedure MakeSheet(const ATitle: string; AFirst, ALast: Integer);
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

{ thin and dashed ones have a thicker kin there, a dotted one has none }
function BorderOf(const AEdge: TReportEdge): string;
begin
  var Line := if AEdge.Style = lsDouble then 'double' else if AEdge.Style = lsDot then 'dotted' else
    if AEdge.Style = lsDash then (if AEdge.Width <= 0.35 then 'dashed' else 'mediumDashed') else
    if AEdge.Width < 0.08 then 'hair' else if AEdge.Width <= 0.35 then 'thin' else
    if AEdge.Width <= 0.7 then 'medium' else 'thick';
  Result := Format('style="%s"><color %s/>', [Line, ColorXml(AEdge.Color)]);
end;
{$ENDREGION}

{$REGION 'TSheet'}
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
  FFonts := TReportXmlPool.Create(['<font><sz val="10"/><name val="Arial"/></font>']);
  FFills := TReportXmlPool.Create(['<fill><patternFill patternType="none"/></fill>',
    '<fill><patternFill patternType="gray125"/></fill>']);
  FBorders := TReportXmlPool.Create(['<border><left/><right/><top/><bottom/><diagonal/></border>']);
  FFormats := TReportXmlPool.Create([]);
  FStyles := TReportXmlPool.Create(['<xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>']);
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
          if (Mark.Cell[0].Text <> '') or (Mark.Cell[0].Frame <> []) or (Mark.Cell[0].Fill shr 24 <> 0) or
            (Mark.Cell[0].Diagonal <> dgNone) then
            Take(ASheet.Cells, Mark, Mark.Bounds);

        rmLine:
          { upright and level ones; Excel has no others between cells }
          if SameValue(Mark.Bounds.Width, 0, ReportEdgeStep) <> SameValue(Mark.Bounds.Height, 0, ReportEdgeStep) then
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

{ no sheet may be called so: a letter of a path, an empty or a long name, one that is there }
function TWorkbookWriter.NewSheet(const ATitle: string; APage: Integer): TSheet;
const
  LongestName = 31;
begin
  var Title := '';
  for var Letter in ATitle do
    if (Pos(Letter, '[]:*?/\''') = 0) and (Letter >= ' ') then
      Title := Title + Letter;
  Title := Trim(Copy(Title, 1, LongestName));
  if Title = '' then
    Title := 'Sheet' + IntToStr(FSheets.Count + 1);

  var Name := Title;
  var Number := 1;
  var IsTaken := True;
  while IsTaken do
  begin
    IsTaken := False;
    for var Other in FSheets do
      IsTaken := IsTaken or SameText(Other.Name, Name);
    if IsTaken then
    begin
      Inc(Number);
      var Tail := Format(' (%d)', [Number]);
      Name := Trim(Copy(Title, 1, LongestName - Length(Tail))) + Tail;
    end;
  end;

  Result := TSheet.Create;
  FSheets.Add(Result);
  Result.Name := Name;
  Result.PageWidth := if APage < FPages.Count then FPages[APage].Width else 210;
  Result.PageHeight := if APage < FPages.Count then FPages[APage].Height else 297;
end;

procedure TWorkbookWriter.MakeSheets(ASheets: TReportExcelSheets);
begin
  if ASheets = xsPages then
  begin
    for var I := FFirst to FLast do
      Gather(FPages[I], NewSheet(IntToStr(I + 1), I), 0, [False, False, False, False, True]);
    Exit;
  end;

  var Next := FFirst;
  repeat
    var SectionFirst, SectionLast: Integer;
    var Title: string;
    FPages.FindSection(Next, SectionFirst, SectionLast, Title);
    SectionLast := Min(SectionLast, FLast);
    MakeSheet(Title, Next, SectionLast);
    Next := Max(SectionLast, Next) + 1;
  until Next > FLast;
end;

procedure TWorkbookWriter.MakeSheet(const ATitle: string; AFirst, ALast: Integer);
begin
  { an empty page at the end is not the one with the footer }
  while (ALast > AFirst) and (FPages[ALast].Marks.Count = 0) do
    Dec(ALast);
  var Sheet := NewSheet(ATitle, AFirst);
  var Place: Double := 0;
  { a long title may leave none on the first page }
  var HeaderShown := False;
  for var I := AFirst to ALast do
  begin
    var First := I = AFirst;
    var Last := I = ALast;
    { the page's header at the top, its footer at the end }
    var LeaveOut: array[0..5] of Boolean;
    LeaveOut[Ord(mrContent)] := False;
    LeaveOut[Ord(mrPageHeader)] := HeaderShown;
    LeaveOut[Ord(mrPageFooter)] := not Last;
    LeaveOut[Ord(mrRepeated)] := not First;
    LeaveOut[Ord(mrBackground)] := True;
    { the pages are not seen on one sheet }
    LeaveOut[Ord(mrTablePage)] := not (First and Last);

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
      Gather(FPages[I], Sheet, Place - Top, [False, LeaveOut[Ord(mrPageHeader)], True, not First, True,
        LeaveOut[Ord(mrTablePage)]]);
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
  { of merged cells each has it, and Excel draws one }
  var Border := '<border' + (if ACell.Diagonal in [dgUp, dgBoth] then ' diagonalUp="1"' else '') +
    (if ACell.Diagonal in [dgDown, dgBoth] then ' diagonalDown="1"' else '') + '>';
  for var Side := sdLeft to sdBottom do
  begin
    var SideName := if Side = sdLeft then 'left' else if Side = sdRight then 'right' else if Side = sdTop then 'top'
      else 'bottom';
    if AGrid.Borders[Side] = '' then
      Border := Border + '<' + SideName + '/>'
    else
      Border := Border + '<' + SideName + ' ' + AGrid.Borders[Side] + '</' + SideName + '>';
  end;
  var BorderNumber := FBorders.NumberOf(Border + (if ACell.Diagonal = dgNone then '<diagonal/>' else
    '<diagonal ' + BorderOf(ACell.DiagonalEdge) + '</diagonal>') + '</border>');
  var FillNumber := if AGrid.Fill shr 24 = 0 then 0 else FFills.NumberOf(
    '<fill><patternFill patternType="solid"><fgColor ' + ColorXml(AGrid.Fill) +
    '/><bgColor indexed="64"/></patternFill></fill>');
  if not AHasCell then
    Exit(FStyles.NumberOf(Format('<xf numFmtId="0" fontId="0" fillId="%d" borderId="%d" xfId="0" applyFill="1" ' +
      'applyBorder="1"/>', [FillNumber, BorderNumber])));

  { no narrow letters there: smaller ones, so that the lines break where they do on the page }
  var Size := if ACell.TextHeight > 0 then ACell.FontSize * ReportStretch(ACell.Stretch) else ACell.FontSize;
  var FontNumber := FFonts.NumberOf('<font>' + (if ACell.Bold then '<b/>' else '') + (if ACell.Italic then '<i/>' else '')
    + (if ACell.Strikeout then '<strike/>' else '') + (if ACell.Underline then '<u/>' else '') +
    Format('<sz val="%s"/><color %s/><name val="%s"/></font>', [ReportXmlNumber(Size), ColorXml(ACell.Color),
    ReportXmlText(ACell.FontName)]));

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
    if ACell.HorzAlign = haJustify then 'justify' else if (ACell.HorzAlign = haDistribute) and not ACell.Vertical then
    'distributed' else if ACell.HorzAlign = haDistribute then 'center' else 'left';
  var Down := if ACell.VertAlign = vaTop then 'top' else if ACell.VertAlign = vaMiddle then 'center' else 'bottom';
  { clockwise there: 91 is one degree }
  var Turn := Round(ACell.Angle) mod 360;
  if Turn < 0 then
    Inc(Turn, 360);
  var Rotation := '';
  if ACell.Vertical then
    { the letters under one another }
    Rotation := ' textRotation="255"'
  else if (Turn > 0) and (Turn <= 90) then
    Rotation := Format(' textRotation="%d"', [90 + Turn])
  else if Turn >= 270 then
    Rotation := Format(' textRotation="%d"', [360 - Turn]);
  { it has no narrow letters: one line is fitted there }
  var IsFitted := (ACell.Stretch > 0) and (ACell.TextHeight = 0);
  Result := FStyles.NumberOf(Format('<xf numFmtId="%d" fontId="%d" fillId="%d" borderId="%d" xfId="0" ' +
    'applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"><alignment ' +
    'horizontal="%s" vertical="%s"%s%s/></xf>', [FormatNumber, FontNumber, FillNumber, BorderNumber, Across, Down,
    if IsFitted then ' shrinkToFit="1"' else if ACell.Wrap or (Pos(#10, ACell.Text) > 0) then ' wrapText="1"' else '',
    Rotation]));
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
    Columns := JoinReportEdges(Across);
    Rows := JoinReportEdges(Down);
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
  var Heights: TArray<Double>;
  SetLength(Heights, RowCount);
  for var J := 0 to RowCount - 1 do
    Heights[J] := Rows[J + 1] - Rows[J];
  var Merges := TList<string>.Create;
  var Xml := TStringBuilder.Create;
  try
    for var I := 0 to Sheet.Cells.Count - 1 do
    begin
      var Piece := Sheet.Cells[I];
      var Area: TArea;
      Area.Left := Min(ReportEdgeAt(Columns, Piece.Left), ColumnCount - 1);
      Area.Right := Max(ReportEdgeAt(Columns, Piece.Right), Area.Left + 1);
      Area.Top := Min(ReportEdgeAt(Rows, Piece.Top), RowCount - 1);
      Area.Bottom := Max(ReportEdgeAt(Rows, Piece.Bottom), Area.Top + 1);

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

      { on paper Excel's lines are further apart than the report's: the last row makes room for them }
      if (Piece.Mark.Cell[0].TextHeight > 0) and (Piece.Mark.Cell[0].Angle = 0) then
      begin
        var Missing := Piece.Mark.Cell[0].TextHeight * LineStretch;
        for var J := Area.Top to Area.Bottom - 1 do
          Missing := Missing - Heights[J];
        Heights[Area.Bottom - 1] := Heights[Area.Bottom - 1] + Max(Missing, 0);
      end;

      for var J := Area.Top to Area.Bottom - 1 do
        for var K := Area.Left to Area.Right - 1 do
        begin
          Grid[J, K].Source := I + 1;
          Grid[J, K].IsFirst := (J = Area.Top) and (K = Area.Left);
          Grid[J, K].Fill := Piece.Mark.Cell[0].Fill;
          if (rsLeft in Piece.Mark.Cell[0].Frame) and (K = Area.Left) then
            Grid[J, K].Borders[sdLeft] := BorderOf(Piece.Mark.Cell[0].Edges[rsLeft]);
          if (rsRight in Piece.Mark.Cell[0].Frame) and (K = Area.Right - 1) then
            Grid[J, K].Borders[sdRight] := BorderOf(Piece.Mark.Cell[0].Edges[rsRight]);
          if (rsTop in Piece.Mark.Cell[0].Frame) and (J = Area.Top) then
            Grid[J, K].Borders[sdTop] := BorderOf(Piece.Mark.Cell[0].Edges[rsTop]);
          if (rsBottom in Piece.Mark.Cell[0].Frame) and (J = Area.Bottom - 1) then
            Grid[J, K].Borders[sdBottom] := BorderOf(Piece.Mark.Cell[0].Edges[rsBottom]);
        end;
      if (Area.Right - Area.Left > 1) or (Area.Bottom - Area.Top > 1) then
        Merges.Add(Format('%s%d:%s%d', [ColumnName(Area.Left + 1), Area.Top + 1, ColumnName(Area.Right), Area.Bottom]));
    end;

    { the lines and boxes that are no cell's }
    for var Piece in Sheet.Lines do
    begin
      var Left := ReportEdgeAt(Columns, Piece.Left);
      var Right := ReportEdgeAt(Columns, Piece.Right);
      var Top := ReportEdgeAt(Rows, Piece.Top);
      var Bottom := ReportEdgeAt(Rows, Piece.Bottom);
      var Look: TReportEdge;
      Look.Width := Piece.Mark.LineWidth;
      Look.Color := Piece.Mark.Color;
      Look.Style := Piece.Mark.LineStyle;
      var Border := BorderOf(Look);
      var IsLine := Piece.Mark.Kind = rmLine;
      var IsLevel := IsLine and (Piece.Bottom - Piece.Top <= ReportEdgeStep);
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

    var PageWidth := Sheet.PageWidth;
    var PageHeight := Sheet.PageHeight;
    Xml.Append('<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" ' +
      'xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheetPr><pageSetUpPr ' +
      'fitToPage="1"/></sheetPr><sheetViews><sheetView showGridLines="0" workbookViewId="0"/></sheetViews>' +
      '<sheetFormatPr defaultRowHeight="13"/>');
    if ColumnCount > 0 then
    begin
      Xml.Append('<cols>');
      for var I := 0 to ColumnCount - 1 do
        Xml.Append(Format('<col min="%d" max="%d" width="%s" customWidth="1"/>', [I + 1, I + 1,
          ReportXmlNumber(Min((Columns[I + 1] - Columns[I]) / 25.4 * 96 / DigitWidth, 255))]));
      Xml.Append('</cols>');
    end;

    Xml.Append('<sheetData>');
    for var J := 0 to RowCount - 1 do
    begin
      { 409 points is the highest Excel has }
      Xml.Append(Format('<row r="%d" ht="%s" customHeight="1">', [J + 1,
        ReportXmlNumber(Min(Heights[J] / 25.4 * 72, 409))]));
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
          (VarType(Cell.Value) <> varBoolean) and not ReportValueIsLong(Cell.Value) then
          { a number there keeps fifteen digits; a longer one is written as the text it was printed with }
          Xml.Append(Format('<c r="%s" s="%d"><v>%s</v></c>', [Place, Style,
            if VarIsOrdinal(Cell.Value) then IntToStr(Int64(Cell.Value)) else
            FloatToStrF(Double(Cell.Value), ffGeneral, 17, 0, TFormatSettings.Invariant)]))
        else
        begin
          Xml.Append(Format('<c r="%s" s="%d" t="inlineStr"><is>', [Place, Style]));
          if Cell.Parts = nil then
            Xml.Append('<t xml:space="preserve">').Append(ReportXmlText(Copy(Cell.Text, 1, 32767))).Append('</t>')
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
                  ReportXmlText(Part.FontName), ReportXmlText(Copy(Part.Text, 1, Room))]));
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

  var Bytes := if IsBars then ReportBarsPicture(APiece.Mark) else FPages.Images[APiece.Mark.Image];
  { 'image/jpeg': the same word names the file }
  var Extension := ImageFileMediaType(ImageFileKindOf(Bytes)).Substring(Length('image/'));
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
    Names := Names + Format('<sheet name="%s" sheetId="%d" r:id="rId%d"/>', [ReportXmlText(FSheets[I].Name), I + 1, I + 1]);
    Links := Links + Format('<Relationship Id="rId%d" Type="%s/worksheet" Target="worksheets/sheet%d.xml"/>', [I + 1,
      Relationships, I + 1]);
  end;

  var Formats := '';
  if FFormats.Texts.Count > 0 then
  begin
    Formats := Format('<numFmts count="%d">', [FFormats.Texts.Count]);
    for var I := 0 to FFormats.Texts.Count - 1 do
      Formats := Formats + Format('<numFmt numFmtId="%d" formatCode="%s"/>', [164 + I, ReportXmlText(FFormats.Texts[I])]);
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
