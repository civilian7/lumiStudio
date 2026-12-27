unit Reporting.Hwpx;

{ A report's pages as a Hangul document (HWPX, KS X 6101): the cells of the report as real tables one under the other,
  a text alone on its line as a paragraph, so that what is written into it moves the rest down; pictures, seals, lines
  and what lies over another text at their place on the paper. A page of the report begins a page there. No Hangul and
  no library. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Reporting.Pages;
{$ENDREGION}

type
  TReportHwpx = class
  public
    { AFromPage, AToPage: from 1 }
    class procedure SaveToStream(APages: TReportPages; AStream: TStream; AFromPage: Integer = 1;
      AToPage: Integer = MaxInt); static;
    class procedure SaveToFile(APages: TReportPages; const AFileName: string; AFromPage: Integer = 1;
      AToPage: Integer = MaxInt); static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Zip,
  System.ImageFiles,
  System.Generics.Collections,
  System.Generics.Defaults,
  Reporting.Model,
  Reporting.Engine,
  Reporting.FileParts;
{$ENDREGION}

const
  { a HWPUNIT is 1/7200 of an inch }
  UnitsPerMm = 7200 / 25.4;
  { left and right of a cell's text }
  CellPadding = 0.5;
  { a font no one sees: of the empty cells and of the lines that only hold something }
  TinyFont = 1;
  { room left under a full page, for a line that is a little higher there }
  Slack = 3.0;
  { a page of Hangul's: no wider, no higher }
  MaxSide = 1000;

  Languages: array[0..6] of string = ('HANGUL', 'LATIN', 'HANJA', 'JAPANESE', 'OTHER', 'SYMBOL', 'USER');

  XmlSpaces = 'xmlns:ha="http://www.hancom.co.kr/hwpml/2011/app" ' +
    'xmlns:hp="http://www.hancom.co.kr/hwpml/2011/paragraph" ' +
    'xmlns:hp10="http://www.hancom.co.kr/hwpml/2016/paragraph" ' +
    'xmlns:hs="http://www.hancom.co.kr/hwpml/2011/section" xmlns:hc="http://www.hancom.co.kr/hwpml/2011/core" ' +
    'xmlns:hh="http://www.hancom.co.kr/hwpml/2011/head" xmlns:hhs="http://www.hancom.co.kr/hwpml/2011/history" ' +
    'xmlns:hm="http://www.hancom.co.kr/hwpml/2011/master-page" xmlns:hpf="http://www.hancom.co.kr/schema/2011/hpf" ' +
    'xmlns:dc="http://purl.org/dc/elements/1.1/" xmlns:opf="http://www.idpf.org/2007/opf/" ' +
    'xmlns:hwpunitchar="http://www.hancom.co.kr/hwpml/2016/HwpUnitChar" ' +
    'xmlns:config="urn:oasis:names:tc:opendocument:xmlns:config:1.0"';

type
  { a text or a cell, where it was printed }
  TPiece = record
    Cell: TReportCell;
    Left, Top, Right, Bottom: Double;
    { how it was printed: lines, and from one to the next in millimetres; 0: not known }
    Lines: Integer;
    Pitch: Double;
    { a text with nothing around it }
    function IsPlain: Boolean;
    function IsOver(const APiece: TPiece): Boolean;
  end;

  { pieces that belong on the same lines }
  TStrip = record
    Top, Bottom: Double;
    Pieces: TArray<TPiece>;
  end;

  TPieceList = TList<TPiece>;

  TDocumentWriter = class
  private
    FPages: TReportPages;
    { the pages asked for, from 0 }
    FFirst, FLast: Integer;
    FSectionCount: Integer;
    FZip: TZipFile;
    FFonts: TStringList;
    { their numbers are theirs in the file; the borders' begin at 1 }
    FBorders, FLetters, FParagraphs: TReportXmlPool;
    { the pictures' numbers, by image }
    FPictures: TDictionary<Integer, Integer>;
    FPictureItems: string;
    FPictureCount: Integer;
    { the objects', from 1; higher ones are drawn over lower ones }
    FOrder: Integer;
    { of the body }
    FLeft, FTop, FRight, FBottom: Double;
    FBody: TStringBuilder;
    { as text, for a program that shows what is in the file }
    FPlain: TStringBuilder;
    procedure Put(const AFileName, AText: string; ACompression: TZipCompression = zcDeflate);
    function BorderNumber(const ACell: TReportCell): Integer;
    function LetterNumber(const AFontName: string; ASize: Double; ABold, AItalic, AUnderline, AStrikeout: Boolean;
      AColor, AFill: TReportColor; ARise: Integer; AStretch: Double = 0): Integer;
    function TinyLetters: Integer;
    { ALineHeight: millimetres, or 0 for as high as what is in the line }
    function ParagraphNumber(AAlign: TReportHorzAlign; ALineHeight: Double; ALeft: Double = 0; ARight: Double = 0;
      ABefore: Double = 0; AAfter: Double = 0): Integer;
    procedure Gather(APage: TReportPage; ACells: TPieceList);
    procedure Measure;
    procedure SplitPieces(ACells, AOver: TPieceList; AStrips: TList<TStrip>);
    { paragraphs: ABefore over the first, AAfter under the last }
    function TextOf(const APiece: TPiece; ALineHeight: Double; ALeft: Double = 0; ARight: Double = 0; ABefore: Double = 0;
      AAfter: Double = 0; ABreak: Boolean = False): string;
    function TableOf(const APieces: TArray<TPiece>; const AWrap, APlace: string; ALeft, ATop, ARight, ABottom: Double): string;
    function PlaceOnPaper(ALeft, ATop, AWidth, AHeight: Double): string;
    function FloatStart(const ATag, AWrap: string; AWidth, AHeight: Double; const AMore: string = ''): string;
    function PictureOf(const AMark: TReportMark): string;
    function ShapeOf(const AMark: TReportMark): string;
    function SectionStart: string;
    procedure WritePage(APage: TReportPage; AIsFirst: Boolean);
    procedure WriteHeader;
  public
    constructor Create(APages: TReportPages; AFirst, ALast: Integer);
    destructor Destroy; override;
    procedure Write(AStream: TStream);
  end;

{$REGION 'helpers'}
function Units(AMillimetres: Double): Integer;
begin
  Result := Round(AMillimetres * UnitsPerMm);
end;

function ColorText(AColor: TReportColor): string;
begin
  Result := '#' + IntToHex(AColor and $FFFFFF, 6);
end;

{ the format knows these widths alone }
function LineWidthText(AWidth: Double): string;
const
  Widths: array[0..15] of Double = (0.1, 0.12, 0.15, 0.2, 0.25, 0.3, 0.4, 0.5, 0.6, 0.7, 1, 1.5, 2, 3, 4, 5);
begin
  var Nearest := 0;
  for var I := 1 to High(Widths) do
    if Abs(Widths[I] - AWidth) < Abs(Widths[Nearest] - AWidth) then
      Nearest := I;
  Result := ReportXmlNumber(Widths[Nearest]) + ' mm';
end;

function LineStyleText(AStyle: TReportLineStyle): string;
begin
  Result := if AStyle = lsDash then 'DASH' else if AStyle = lsDot then 'DOT' else if AStyle = lsDouble then 'DOUBLE_SLIM' else
    'SOLID';
end;

{ clockwise, 0 up to 360 }
function TurnOf(AAngle: Double): Integer;
begin
  Result := Round(AAngle) mod 360;
  if Result < 0 then
    Inc(Result, 360);
end;

function TPiece.IsPlain: Boolean;
begin
  Result := (Cell.Frame = []) and (Cell.Fill shr 24 = 0) and (TurnOf(Cell.Angle) = 0) and (Cell.Diagonal = dgNone) and
    not Cell.Vertical;
end;

function TPiece.IsOver(const APiece: TPiece): Boolean;
begin
  Result := (Min(Right, APiece.Right) - Max(Left, APiece.Left) > ReportEdgeStep) and
    (Min(Bottom, APiece.Bottom) - Max(Top, APiece.Top) > ReportEdgeStep);
end;
{$ENDREGION}

{$REGION 'TDocumentWriter'}
constructor TDocumentWriter.Create(APages: TReportPages; AFirst, ALast: Integer);
begin
  inherited Create;
  FPages := APages;
  FFirst := AFirst;
  FLast := ALast;
  FZip := TZipFile.Create;
  FFonts := TStringList.Create;
  FFonts.CaseSensitive := True;
  FBorders := TReportXmlPool.Create([]);
  FLetters := TReportXmlPool.Create([]);
  FParagraphs := TReportXmlPool.Create([]);
  FPictures := TDictionary<Integer, Integer>.Create;
  FBody := TStringBuilder.Create;
  FPlain := TStringBuilder.Create;

  { the first of each: nothing around, the document's own letters and paragraph }
  BorderNumber(Default(TReportCell));
  LetterNumber('', 10, False, False, False, False, $FF000000, 0, 0);
  ParagraphNumber(haLeft, 0);
end;

destructor TDocumentWriter.Destroy;
begin
  FPlain.Free;
  FBody.Free;
  FPictures.Free;
  FParagraphs.Free;
  FLetters.Free;
  FBorders.Free;
  FFonts.Free;
  FZip.Free;
  inherited;
end;

procedure TDocumentWriter.Put(const AFileName, AText: string; ACompression: TZipCompression);
begin
  FZip.Add(TEncoding.UTF8.GetBytes('<?xml version="1.0" encoding="UTF-8" standalone="yes" ?>' + AText), AFileName,
    ACompression);
end;

function TDocumentWriter.BorderNumber(const ACell: TReportCell): Integer;

  function Side(const ATag: string; ASide: TReportSide): string;
  begin
    if ASide in ACell.Frame then
      Result := Format('<hh:%s type="%s" width="%s" color="%s"/>', [ATag, LineStyleText(ACell.Edges[ASide].Style),
        LineWidthText(ACell.Edges[ASide].Weight), ColorText(ACell.Edges[ASide].Color)])
    else
      Result := Format('<hh:%s type="NONE" width="0.1 mm" color="#000000"/>', [ATag]);
  end;

begin
  Result := FBorders.NumberOf('threeD="0" shadow="0" centerLine="NONE" breakCellSeparateLine="0">' +
    Format('<hh:slash type="%s" Crooked="0" isCounter="0"/><hh:backSlash type="%s" Crooked="0" isCounter="0"/>',
    [if ACell.Diagonal in [dgUp, dgBoth] then 'CENTER' else 'NONE', if ACell.Diagonal in [dgDown, dgBoth] then 'CENTER' else
    'NONE']) +
    Side('leftBorder', rsLeft) + Side('rightBorder', rsRight) + Side('topBorder', rsTop) +
    Side('bottomBorder', rsBottom) + (if ACell.Diagonal = dgNone then
    '<hh:diagonal type="SOLID" width="0.1 mm" color="#000000"/>' else
    Format('<hh:diagonal type="%s" width="%s" color="%s"/>', [LineStyleText(ACell.DiagonalEdge.Style),
    LineWidthText(ACell.DiagonalEdge.Weight), ColorText(ACell.DiagonalEdge.Color)])) +
    (if ACell.Fill shr 24 = 0 then '' else Format('<hc:fillBrush><hc:winBrush faceColor="%s" hatchColor="#000000" ' +
    'alpha="0"/></hc:fillBrush>', [ColorText(ACell.Fill)])) + '</hh:borderFill>') + 1;
end;

function TDocumentWriter.LetterNumber(const AFontName: string; ASize: Double; ABold, AItalic, AUnderline,
  AStrikeout: Boolean; AColor, AFill: TReportColor; ARise: Integer; AStretch: Double): Integer;

  function EachLanguage(const ATag: string; AValue: Integer): string;
  begin
    Result := '<hh:' + ATag;
    for var Language in Languages do
      Result := Result + Format(' %s="%d"', [LowerCase(Language), AValue]);
    Result := Result + '/>';
  end;

begin
  var FontName := if AFontName = '' then '맑은 고딕' else AFontName;
  var Font := FFonts.IndexOf(FontName);
  if Font < 0 then
    Font := FFonts.Add(FontName);

  Result := FLetters.NumberOf(Format('height="%d" textColor="%s" shadeColor="%s" useFontSpace="0" useKerning="0" ' +
    'symMark="NONE" borderFillIDRef="1">', [Max(Round(ASize * 100), 100), ColorText(AColor),
    if AFill shr 24 = 0 then 'none' else ColorText(AFill)]) +
    EachLanguage('fontRef', Font) + EachLanguage('ratio', EnsureRange(Round(ReportStretch(AStretch) * 100), 50, 200)) + EachLanguage('spacing', 0) +
    EachLanguage('relSz', 100) + EachLanguage('offset', 0) + (if AItalic then '<hh:italic/>' else '') +
    (if ABold then '<hh:bold/>' else '') + Format('<hh:underline type="%s" shape="SOLID" color="%s"/>' +
    '<hh:strikeout shape="%s" color="%s"/>', [if AUnderline then 'BOTTOM' else 'NONE', ColorText(AColor),
    if AStrikeout then 'SOLID' else 'NONE', ColorText(AColor)]) + '<hh:outline type="NONE"/>' +
    '<hh:shadow type="NONE" color="#C0C0C0" offsetX="10" offsetY="10"/>' + (if ARise > 0 then '<hh:supscript/>' else
    if ARise < 0 then '<hh:subscript/>' else '') + '</hh:charPr>');
end;

function TDocumentWriter.TinyLetters: Integer;
begin
  Result := LetterNumber(FFonts[0], TinyFont, False, False, False, False, $FF000000, 0, 0);
end;

function TDocumentWriter.ParagraphNumber(AAlign: TReportHorzAlign; ALineHeight, ALeft, ARight, ABefore,
  AAfter: Double): Integer;
begin
  var Margins := Format('<hh:margin><hc:intent value="0" unit="HWPUNIT"/><hc:left value="%d" unit="HWPUNIT"/>' +
    '<hc:right value="%d" unit="HWPUNIT"/><hc:prev value="%d" unit="HWPUNIT"/><hc:next value="%d" unit="HWPUNIT"/>' +
    '</hh:margin>', [Units(ALeft), Units(ARight), Units(ABefore), Units(AAfter)]) +
    (if ALineHeight > 0 then Format('<hh:lineSpacing type="FIXED" value="%d" unit="HWPUNIT"/>', [Units(ALineHeight)])
    else '<hh:lineSpacing type="PERCENT" value="100" unit="HWPUNIT"/>');
  Result := FParagraphs.NumberOf('tabPrIDRef="0" condense="0" fontLineHeight="0" snapToGrid="0" ' +
    'suppressLineNumbers="0" checked="0" textDir="LTR"><hh:align horizontal="' + (if AAlign = haCenter then 'CENTER' else
    if AAlign = haRight then 'RIGHT' else if AAlign = haJustify then 'JUSTIFY' else if AAlign = haDistribute then 'DISTRIBUTE' else
    'LEFT') + '" vertical="BASELINE"/>' +
    '<hh:heading type="NONE" idRef="0" level="0"/><hh:breakSetting breakLatinWord="KEEP_WORD" ' +
    'breakNonLatinWord="KEEP_WORD" widowOrphan="0" keepWithNext="0" keepLines="0" pageBreakBefore="0" ' +
    'lineWrap="BREAK"/><hh:autoSpacing eAsianEng="0" eAsianNum="0"/>' + Margins +
    '<hh:border borderFillIDRef="1" offsetLeft="0" offsetRight="0" offsetTop="0" offsetBottom="0" connect="0" ' +
    'ignoreMargin="0"/></hh:paraPr>');
end;

{ the texts of a page, each with how its lines were printed }
procedure TDocumentWriter.Gather(APage: TReportPage; ACells: TPieceList);
begin
  for var Mark in APage.Marks do
  begin
    if (Mark.Kind <> rmCell) or (roExport in Mark.HiddenOn) or
      (Mark.Cell[0].Text = '') and (Mark.Cell[0].Frame = []) and (Mark.Cell[0].Fill shr 24 = 0) and
      (Mark.Cell[0].Diagonal = dgNone) then
      Continue;

    var Piece := Default(TPiece);
    Piece.Cell := Mark.Cell[0];
    Piece.Left := Min(Mark.Bounds.Left, Mark.Bounds.Right);
    Piece.Right := Max(Mark.Bounds.Left, Mark.Bounds.Right);
    Piece.Top := Min(Mark.Bounds.Top, Mark.Bounds.Bottom);
    Piece.Bottom := Max(Mark.Bounds.Top, Mark.Bounds.Bottom);

    { on its side there: along the letters is down, and its columns begin at the right }
    if Piece.Cell.Vertical then
    begin
      Piece.Cell.HorzAlign := if Mark.Cell[0].VertAlign = vaTop then haLeft else if Mark.Cell[0].VertAlign = vaBottom then haRight
        else haCenter;
      Piece.Cell.VertAlign := if Mark.Cell[0].HorzAlign = haLeft then vaBottom else if Mark.Cell[0].HorzAlign = haRight then vaTop
        else vaMiddle;
    end
    else if Piece.Cell.Text <> '' then
    begin
      var FirstLine: Double := 0;
      var LastLine: Double := 0;
      for var Line in APage.Marks do
        if (Line.Kind = rmText) and (Line.Source = Mark.Source) and (Line.Angle = 0) and
          (Line.Bounds.Top > Piece.Top - ReportEdgeStep) and (Line.Bounds.Top < Piece.Bottom + ReportEdgeStep) and
          (Line.Bounds.Left > Piece.Left - ReportEdgeStep) and (Line.Bounds.Left < Piece.Right) then
          if Piece.Lines = 0 then
          begin
            Piece.Lines := 1;
            FirstLine := Line.Bounds.Top;
            LastLine := FirstLine;
          end
          { sup and sub are a little off the line }
          else if Line.Bounds.Top > LastLine + Piece.Cell.FontSize * MillimetresPerPoint * 0.6 then
          begin
            Inc(Piece.Lines);
            LastLine := Line.Bounds.Top;
          end;
      { an empty line leaves no mark }
      if Piece.Lines > 0 then
        for var Paragraph in Piece.Cell.Text.TrimRight.Replace(#13, '').Split([#10]) do
          if Trim(Paragraph) = '' then
            Inc(Piece.Lines);
      if Piece.Lines > 1 then
        Piece.Pitch := (LastLine - FirstLine) / (Piece.Lines - 1);
    end;
    ACells.Add(Piece);
  end;
end;

{ the body holds what every page has in its text }
procedure TDocumentWriter.Measure;
begin
  FLeft := MaxDouble;
  FTop := MaxDouble;
  FRight := 0;
  FBottom := 0;
  var Cells := TPieceList.Create;
  try
    for var I := FFirst to FLast do
      Gather(FPages[I], Cells);
    for var Piece in Cells do
    begin
      FLeft := Min(FLeft, Piece.Left);
      FTop := Min(FTop, Piece.Top);
      FRight := Max(FRight, Piece.Right);
      FBottom := Max(FBottom, Piece.Bottom);
    end;
  finally
    Cells.Free;
  end;

  var Width := if FFirst <= FLast then FPages[FFirst].Width else 210;
  var Height := if FFirst <= FLast then FPages[FFirst].Height else 297;
  if FLeft = MaxDouble then
  begin
    FLeft := 0;
    FTop := 0;
    FRight := Width;
    FBottom := Height;
  end;
  FLeft := Max(FLeft, 0);
  FTop := Max(FTop, 0);
  FRight := Min(FRight, Width);
  { room to write more in: as much is left under it as over it }
  FBottom := Min(Max(FBottom + Slack, Height - FTop), Height);
end;

{ ACells into what is in the text - strips, from the top - and what lies over that }
procedure TDocumentWriter.SplitPieces(ACells, AOver: TPieceList; AStrips: TList<TStrip>);
begin
  ACells.Sort(TComparer<TPiece>.Construct(
    function(const ALeftPiece, ARightPiece: TPiece): Integer
    begin
      Result := CompareValue(ALeftPiece.Top, ARightPiece.Top, 0.01);
      if Result = 0 then
        Result := CompareValue(ALeftPiece.Left, ARightPiece.Left, 0.01);
    end));

  { the framed ones first: a text over a table is the one that floats }
  var Kept := TPieceList.Create;
  try
    for var Round_ := 0 to 1 do
      for var Piece in ACells do
      begin
        if Piece.IsPlain <> (Round_ = 1) then
          Continue;
        var IsFree := (Piece.Right - Piece.Left > ReportEdgeStep) and (Piece.Bottom - Piece.Top > ReportEdgeStep) and
          (Piece.Left > FLeft - ReportEdgeStep) and (Piece.Right < FRight + ReportEdgeStep);
        for var Other in Kept do
          IsFree := IsFree and not Piece.IsOver(Other);
        if IsFree then
          Kept.Add(Piece)
        else
          AOver.Add(Piece);
      end;
    Kept.Sort(TComparer<TPiece>.Construct(
      function(const ALeftPiece, ARightPiece: TPiece): Integer
      begin
        Result := CompareValue(ALeftPiece.Top, ARightPiece.Top, 0.01);
        if Result = 0 then
          Result := CompareValue(ALeftPiece.Left, ARightPiece.Left, 0.01);
      end));

    for var Piece in Kept do
    begin
      if (AStrips.Count = 0) or (Piece.Top > AStrips.Last.Bottom - ReportEdgeStep) then
      begin
        var Strip := Default(TStrip);
        Strip.Top := Piece.Top;
        Strip.Bottom := Piece.Bottom;
        Strip.Pieces := [Piece];
        AStrips.Add(Strip);
      end
      else
      begin
        var Strip := AStrips.Last;
        Strip.Bottom := Max(Strip.Bottom, Piece.Bottom);
        Strip.Pieces := Strip.Pieces + [Piece];
        AStrips[AStrips.Count - 1] := Strip;
      end;
    end;
  finally
    Kept.Free;
  end;

  { rows of one table: they touch, and none is a text alone }
  for var I := AStrips.Count - 1 downto 1 do
  begin
    var Above := AStrips[I - 1];
    var Below := AStrips[I];
    if (Below.Top - Above.Bottom > ReportEdgeStep) or
      (Length(Above.Pieces) = 1) and Above.Pieces[0].IsPlain or (Length(Below.Pieces) = 1) and Below.Pieces[0].IsPlain then
      Continue;
    Above.Bottom := Max(Above.Bottom, Below.Bottom);
    Above.Pieces := Above.Pieces + Below.Pieces;
    AStrips[I - 1] := Above;
    AStrips.Delete(I);
  end;
end;

function TDocumentWriter.TextOf(const APiece: TPiece; ALineHeight, ALeft, ARight, ABefore, AAfter: Double;
  ABreak: Boolean): string;
begin
  var Parts := APiece.Cell.Parts;
  if Parts = nil then
  begin
    var Whole := Default(TReportCellPart);
    Whole.Text := APiece.Cell.Text;
    Whole.FontName := APiece.Cell.FontName;
    Whole.FontSize := APiece.Cell.FontSize;
    Whole.Bold := APiece.Cell.Bold;
    Whole.Italic := APiece.Cell.Italic;
    Whole.Underline := APiece.Cell.Underline;
    Whole.Strikeout := APiece.Cell.Strikeout;
    Whole.Color := APiece.Cell.Color;
    Parts := [Whole];
  end;

  var Last := 0;
  for var Part in Parts do
    Inc(Last, High(Part.Text.Replace(#13#10, #10).Replace(#13, #10).Split([#10])));
  var Paragraph := 0;

  var Builder := TStringBuilder.Create;
  try
    Builder.Append(Format('<hp:p id="0" paraPrIDRef="%d" styleIDRef="0" pageBreak="%d" columnBreak="0" merged="0">',
      [ParagraphNumber(APiece.Cell.HorzAlign, ALineHeight, ALeft, ARight, ABefore, if Last = 0 then AAfter else 0),
      Ord(ABreak)]));
    for var Part in Parts do
    begin
      var Letters := LetterNumber(Part.FontName, Part.FontSize, Part.Bold, Part.Italic, Part.Underline, Part.Strikeout,
        Part.Color, Part.Fill, Part.Rise, APiece.Cell.Stretch);
      var Lines := Part.Text.Replace(#13#10, #10).Replace(#13, #10).Split([#10]);
      for var I := 0 to High(Lines) do
      begin
        if I > 0 then
        begin
          Inc(Paragraph);
          Builder.Append(Format('</hp:p><hp:p id="0" paraPrIDRef="%d" styleIDRef="0" pageBreak="0" columnBreak="0" ' +
            'merged="0">', [ParagraphNumber(APiece.Cell.HorzAlign, ALineHeight, ALeft, ARight, 0,
            if Paragraph = Last then AAfter else 0)]));
        end;
        Builder.Append(Format('<hp:run charPrIDRef="%d"><hp:t>', [Letters])).Append(
          ReportXmlText(Lines[I].Replace(#9, ' '))).Append('</hp:t></hp:run>');
      end;
    end;
    Builder.Append('</hp:p>');
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
  FPlain.Append(APiece.Cell.Text).Append(if Length(APiece.Cell.Text) > 0 then #13#10 else '');
end;

{ a table over ALeft..ABottom; APlace: its hp:pos }
function TDocumentWriter.TableOf(const APieces: TArray<TPiece>; const AWrap, APlace: string; ALeft, ATop, ARight,
  ABottom: Double): string;
begin
  var Lefts := TList<Double>.Create;
  var Tops := TList<Double>.Create;
  var Builder := TStringBuilder.Create;
  try
    Lefts.AddRange([ALeft, ARight]);
    Tops.AddRange([ATop, ABottom]);
    for var Piece in APieces do
    begin
      Lefts.AddRange([Piece.Left, Piece.Right]);
      Tops.AddRange([Piece.Top, Piece.Bottom]);
    end;
    var Columns := JoinReportEdges(Lefts);
    var Rows := JoinReportEdges(Tops);
    { thinner than two edges can be apart: still a cell }
    if Length(Columns) = 1 then
      Columns := [Columns[0], Columns[0] + ReportEdgeStep];
    if Length(Rows) = 1 then
      Rows := [Rows[0], Rows[0] + ReportEdgeStep];
    var ColumnCount := High(Columns);
    var RowCount := High(Rows);

    { which piece is where, 1 the first }
    var Grid: TArray<TArray<Integer>>;
    SetLength(Grid, RowCount, ColumnCount);
    for var I := 0 to High(APieces) do
    begin
      var FirstRow := Min(ReportEdgeAt(Rows, APieces[I].Top), RowCount - 1);
      var FirstColumn := Min(ReportEdgeAt(Columns, APieces[I].Left), ColumnCount - 1);
      for var J := FirstRow to Max(ReportEdgeAt(Rows, APieces[I].Bottom), FirstRow + 1) - 1 do
        for var K := FirstColumn to Max(ReportEdgeAt(Columns, APieces[I].Right), FirstColumn + 1) - 1 do
          if Grid[J, K] = 0 then
            Grid[J, K] := I + 1;
    end;

    Inc(FOrder);
    Builder.Append(Format('<hp:tbl id="%d" zOrder="%d" numberingType="TABLE" textWrap="%s" textFlow="BOTH_SIDES" ' +
      'lock="0" dropcapstyle="None" pageBreak="CELL" repeatHeader="0" rowCnt="%d" colCnt="%d" cellSpacing="0" ' +
      'borderFillIDRef="1" noAdjust="0"><hp:sz width="%d" widthRelTo="ABSOLUTE" height="%d" heightRelTo="ABSOLUTE" ' +
      'protect="0"/>%s<hp:outMargin left="0" right="0" top="0" bottom="0"/><hp:inMargin left="%d" right="%d" top="0" ' +
      'bottom="0"/>', [FOrder, FOrder, AWrap, RowCount, ColumnCount, Units(ARight - ALeft), Units(ABottom - ATop), APlace,
      Units(CellPadding), Units(CellPadding)]));

    for var J := 0 to RowCount - 1 do
    begin
      Builder.Append('<hp:tr>');
      var K := 0;
      while K < ColumnCount do
      begin
        var Source := Grid[J, K];
        var Across := 1;
        while (K + Across < ColumnCount) and (Grid[J, K + Across] = Source) do
          Inc(Across);
        { an earlier row has it }
        if (Source > 0) and (J > 0) and (Grid[J - 1, K] = Source) then
        begin
          Inc(K, Across);
          Continue;
        end;
        var Down := 1;
        if Source > 0 then
          while (J + Down < RowCount) and (Grid[J + Down, K] = Source) do
            Inc(Down);

        var Piece := if Source > 0 then APieces[Source - 1] else Default(TPiece);
        var IsEmpty := Piece.Cell.Text = '';
        var Turn := TurnOf(Piece.Cell.Angle);
        Builder.Append(Format('<hp:tc name="" header="0" hasMargin="0" protect="0" editable="0" dirty="0" ' +
          'borderFillIDRef="%d"><hp:subList id="" textDirection="%s" lineWrap="%s" vertAlign="%s" linkListIDRef="0" ' +
          'linkListNextIDRef="0" textWidth="0" textHeight="0" hasTextRef="0" hasNumRef="0">', [BorderNumber(Piece.Cell),
          if Piece.Cell.Vertical then 'VERTICALALL' else if (Turn = 90) or (Turn = 270) then 'VERTICAL' else 'HORIZONTAL',
          { one line stays one, whatever the letters are as wide as there }
          if (Piece.Lines = 1) and (Turn = 0) then 'SQUEEZE' else 'BREAK',
          if Piece.Cell.VertAlign = vaTop then 'TOP' else if Piece.Cell.VertAlign = vaBottom then 'BOTTOM' else 'CENTER']));
        if IsEmpty then
          Builder.Append(Format('<hp:p id="0" paraPrIDRef="0" styleIDRef="0" pageBreak="0" columnBreak="0" merged="0">' +
            '<hp:run charPrIDRef="%d"/></hp:p>', [TinyLetters]))
        else
          Builder.Append(TextOf(Piece, Piece.Pitch));
        Builder.Append(Format('</hp:subList><hp:cellAddr colAddr="%d" rowAddr="%d"/><hp:cellSpan colSpan="%d" ' +
          'rowSpan="%d"/><hp:cellSz width="%d" height="%d"/><hp:cellMargin left="%d" right="%d" top="0" bottom="0"/>' +
          '</hp:tc>', [K, J, Across, Down, Units(Columns[K + Across]) - Units(Columns[K]),
          Units(Rows[J + Down]) - Units(Rows[J]), Units(CellPadding), Units(CellPadding)]));
        Inc(K, Across);
      end;
      Builder.Append('</hp:tr>');
    end;
    Builder.Append('</hp:tbl>');
    Result := Builder.ToString;
  finally
    Builder.Free;
    Tops.Free;
    Lefts.Free;
  end;
end;

function TDocumentWriter.PlaceOnPaper(ALeft, ATop, AWidth, AHeight: Double): string;
begin
  Result := Format('<hp:pos treatAsChar="0" affectLSpacing="0" flowWithText="0" allowOverlap="1" holdAnchorAndSO="0" ' +
    'vertRelTo="PAPER" horzRelTo="PAPER" vertAlign="TOP" horzAlign="LEFT" vertOffset="%d" horzOffset="%d"/>',
    [Units(Max(ATop, 0)), Units(Max(ALeft, 0))]);
end;

{ what every drawn object begins with }
function TDocumentWriter.FloatStart(const ATag, AWrap: string; AWidth, AHeight: Double; const AMore: string): string;
begin
  Inc(FOrder);
  Result := Format('<hp:%s id="%d" zOrder="%d" numberingType="%s" textWrap="%s" textFlow="BOTH_SIDES" lock="0" ' +
    'dropcapstyle="None" href="" groupLevel="0" instid="%d"%s><hp:offset x="0" y="0"/><hp:orgSz width="%d" height="%d"/>' +
    '<hp:curSz width="%d" height="%d"/><hp:flip horizontal="0" vertical="0"/><hp:rotationInfo angle="0" centerX="%d" ' +
    'centerY="%d" rotateimage="1"/><hp:renderingInfo><hc:transMatrix e1="1" e2="0" e3="0" e4="0" e5="1" e6="0"/>' +
    '<hc:scaMatrix e1="1" e2="0" e3="0" e4="0" e5="1" e6="0"/><hc:rotMatrix e1="1" e2="0" e3="0" e4="0" e5="1" e6="0"/>' +
    '</hp:renderingInfo>', [ATag, FOrder, FOrder, if ATag = 'pic' then 'PICTURE' else 'NONE', AWrap, FOrder, AMore,
    Units(AWidth), Units(AHeight), Units(AWidth), Units(AHeight), Units(AWidth / 2), Units(AHeight / 2)]);
end;

function SizeAndPlace(AWidth, AHeight: Double; const APlace: string): string;
begin
  Result := Format('<hp:sz width="%d" widthRelTo="ABSOLUTE" height="%d" heightRelTo="ABSOLUTE" protect="0"/>%s' +
    '<hp:outMargin left="0" right="0" top="0" bottom="0"/>', [Units(AWidth), Units(AHeight), APlace]);
end;

function Corners(AWidth, AHeight: Double): string;
begin
  Result := Format('<hc:pt0 x="0" y="0"/><hc:pt1 x="%0:d" y="0"/><hc:pt2 x="%0:d" y="%1:d"/><hc:pt3 x="0" y="%1:d"/>',
    [Units(AWidth), Units(AHeight)]);
end;

function TDocumentWriter.PictureOf(const AMark: TReportMark): string;
begin
  var IsBars := AMark.Kind = rmBars;
  var Bytes := if IsBars then ReportBarsPicture(AMark) else FPages.Images[AMark.Image];
  var Across, Down: Integer;
  if not ReportImageSize(Bytes, Across, Down) then
    Exit('');

  var Number := 0;
  if IsBars or not FPictures.TryGetValue(AMark.Image, Number) then
  begin
    var Kind := ImageFileKindOf(Bytes);
    var Extension := ImageFileExtension(Kind).Substring(1);
    Inc(FPictureCount);
    Number := FPictureCount;
    if not IsBars then
      FPictures.Add(AMark.Image, Number);
    FZip.Add(Bytes, Format('BinData/image%d.%s', [Number, Extension]));
    FPictureItems := FPictureItems + Format('<opf:item id="image%d" href="BinData/image%d.%s" media-type="%s" ' +
      'isEmbeded="1"/>', [Number, Number, Extension, ImageFileMediaType(Kind)]);
  end;

  var Width := Abs(AMark.Bounds.Width);
  var Height := Abs(AMark.Bounds.Height);
  { the clip is in the picture's own dots, 75 units each }
  Result := FloatStart('pic', if AMark.Role = mrBackground then 'BEHIND_TEXT' else 'IN_FRONT_OF_TEXT', Width, Height,
    ' reverse="0"') + Format('<hc:img binaryItemIDRef="image%d" bright="0" contrast="0" effect="REAL_PIC" alpha="0"/>' +
    '<hp:imgRect>%s</hp:imgRect><hp:imgClip left="0" right="%d" top="0" bottom="%d"/><hp:inMargin left="0" right="0" ' +
    'top="0" bottom="0"/><hp:imgDim dimwidth="%d" dimheight="%d"/><hp:effects/>', [Number, Corners(Width, Height),
    Across * 75, Down * 75, Across * 75, Down * 75]) + SizeAndPlace(Width, Height, PlaceOnPaper(Min(AMark.Bounds.Left,
    AMark.Bounds.Right), Min(AMark.Bounds.Top, AMark.Bounds.Bottom), Width, Height)) + '</hp:pic>';
end;

{ a line, a box, an ellipse that is no cell's: behind the texts }
function TDocumentWriter.ShapeOf(const AMark: TReportMark): string;
begin
  var Left := Min(AMark.Bounds.Left, AMark.Bounds.Right);
  var Top := Min(AMark.Bounds.Top, AMark.Bounds.Bottom);
  { a line that is not at least one unit high and wide is not drawn }
  var Width := Max(Abs(AMark.Bounds.Width), 1 / UnitsPerMm);
  var Height := Max(Abs(AMark.Bounds.Height), 1 / UnitsPerMm);
  var HasLine := (AMark.Kind <> rmFill) and (AMark.LineWidth > 0) and (AMark.Color shr 24 <> 0);
  var HasFill := (AMark.Kind <> rmLine) and (AMark.Fill shr 24 <> 0);
  if not HasLine and not HasFill then
    Exit('');

  var Line := Format('<hp:lineShape color="%s" width="%d" style="%s" endCap="FLAT" headStyle="NORMAL" ' +
    'tailStyle="NORMAL" headfill="1" tailfill="1" headSz="SMALL_SMALL" tailSz="SMALL_SMALL" outlineStyle="NORMAL" ' +
    'alpha="0"/>', [ColorText(AMark.Color), Units(AMark.LineWidth), if HasLine then LineStyleText(AMark.LineStyle) else
    'NONE']) + (if HasFill then Format('<hc:fillBrush><hc:winBrush faceColor="%s" hatchColor="#000000" alpha="0"/>' +
    '</hc:fillBrush>', [ColorText(AMark.Fill)]) else '') +
    '<hp:shadow type="NONE" color="#B2B2B2" offsetX="0" offsetY="0" alpha="0"/>';
  var Place := SizeAndPlace(Width, Height, PlaceOnPaper(Left, Top, Width, Height));

  if AMark.Kind = rmLine then
  begin
    { from the upper left, or from the lower left }
    var IsRising := (AMark.Bounds.Width < 0) <> (AMark.Bounds.Height < 0);
    Result := FloatStart('line', 'BEHIND_TEXT', Width, Height, ' isReverseHV="0"') + Line + Format('<hc:startPt x="0" ' +
      'y="%d"/><hc:endPt x="%d" y="%d"/>', [if IsRising then Units(Height) else 0, Units(Width),
      if IsRising then 0 else Units(Height)]) + Place + '</hp:line>';
  end
  else if AMark.Kind = rmEllipse then
    Result := FloatStart('ellipse', 'BEHIND_TEXT', Width, Height, ' intervalDirty="0" hasArcPr="0" arcType="NORMAL"') +
      Line + Format('<hc:center x="%0:d" y="%1:d"/><hc:ax1 x="%2:d" y="%1:d"/><hc:ax2 x="%0:d" y="0"/>' +
      '<hc:start1 x="0" y="0"/><hc:end1 x="0" y="0"/><hc:start2 x="0" y="0"/><hc:end2 x="0" y="0"/>', [Units(Width / 2),
      Units(Height / 2), Units(Width)]) + Place + '</hp:ellipse>'
  else
  begin
    { a corner is so much of half the shorter side }
    var Shorter := Min(Width, Height);
    var Round_ := if (AMark.Kind = rmRoundRect) and (Shorter > 0) then
      EnsureRange(Round(AMark.Radius * 200 / Shorter), 0, 100) else 0;
    Result := FloatStart('rect', 'BEHIND_TEXT', Width, Height, Format(' ratio="%d"', [Round_])) + Line +
      Corners(Width, Height) + Place + '</hp:rect>';
  end;
end;

{ the paper, in the run before the first text }
function TDocumentWriter.SectionStart: string;
begin
  var Width := Min(if FFirst <= FLast then FPages[FFirst].Width else 210, MaxSide);
  var Height := Min(if FFirst <= FLast then FPages[FFirst].Height else 297, MaxSide);
  { the sides are the upright paper's, and whether it lies is said apart }
  var Lies := Width > Height;
  Result := Format('<hp:run charPrIDRef="%d"><hp:secPr id="" textDirection="HORIZONTAL" spaceColumns="1134" ' +
    'tabStop="8000" tabStopVal="4000" tabStopUnit="HWPUNIT" outlineShapeIDRef="1" memoShapeIDRef="0" ' +
    'textVerticalWidthHead="0" masterPageCnt="0"><hp:grid lineGrid="0" charGrid="0" wonggojiFormat="0"/>' +
    '<hp:startNum pageStartsOn="BOTH" page="0" pic="0" tbl="0" equation="0"/><hp:visibility hideFirstHeader="0" ' +
    'hideFirstFooter="0" hideFirstMasterPage="0" border="SHOW_ALL" fill="SHOW_ALL" hideFirstPageNum="0" ' +
    'hideFirstEmptyLine="0" showLineNumber="0"/><hp:lineNumberShape restartType="0" countBy="0" distance="0" ' +
    'startNumber="0"/>', [TinyLetters]) +
    Format('<hp:pagePr landscape="%s" width="%d" height="%d" gutterType="LEFT_ONLY"><hp:margin header="0" footer="0" ' +
    'gutter="0" left="%d" right="%d" top="%d" bottom="%d"/></hp:pagePr>', [if Lies then 'NARROWLY' else 'WIDELY',
    Units(Min(Width, Height)), Units(Max(Width, Height)), Units(FLeft), Units(Width) - Units(FRight), Units(FTop),
    Units(Height) - Units(FBottom)]);
  for var IsEnd := False to True do
  begin
    var Tag := if IsEnd then 'endNotePr' else 'footNotePr';
    Result := Result + '<hp:' + Tag + '><hp:autoNumFormat type="DIGIT" userChar="" prefixChar="" suffixChar=")" ' +
      'supscript="0"/><hp:noteLine length="-1" type="SOLID" width="0.12 mm" color="#000000"/><hp:noteSpacing ' +
      'betweenNotes="283" belowLine="567" aboveLine="850"/><hp:numbering type="CONTINUOUS" newNum="1"/><hp:placement ' +
      'place="' + (if IsEnd then 'END_OF_DOCUMENT' else 'EACH_COLUMN') + '" beneathText="0"/></hp:' + Tag + '>';
  end;
  for var Kind in ['BOTH', 'EVEN', 'ODD'] do
    Result := Result + '<hp:pageBorderFill type="' + Kind + '" borderFillIDRef="1" textBorder="PAPER" headerInside="0" ' +
      'footerInside="0" fillArea="PAPER"><hp:offset left="1417" right="1417" top="1417" bottom="1417"/>' +
      '</hp:pageBorderFill>';
  Result := Result + '</hp:secPr><hp:ctrl><hp:colPr id="" type="NEWSPAPER" layout="LEFT" colCount="1" sameSz="1" ' +
    'sameGap="0"/></hp:ctrl></hp:run>';
end;

procedure TDocumentWriter.WritePage(APage: TReportPage; AIsFirst: Boolean);
begin
  var Cells := TPieceList.Create;
  var Over := TPieceList.Create;
  var Strips := TList<TStrip>.Create;
  var Said := TDictionary<NativeUInt, Boolean>.Create;
  var Floats := TStringBuilder.Create;
  try
    Gather(APage, Cells);
    SplitPieces(Cells, Over, Strips);

    { what a cell says needs no marks of its own }
    for var Mark in APage.Marks do
      if Mark.Kind = rmCell then
        Said.AddOrSetValue(Mark.Source, True);
    { the boxes, then the pictures over them }
    for var ArePictures := False to True do
      for var Mark in APage.Marks do
        if not (roExport in Mark.HiddenOn) and ((Mark.Source = 0) or not Said.ContainsKey(Mark.Source)) then
          if (Mark.Kind in [rmImage, rmBars]) and ArePictures then
            Floats.Append(PictureOf(Mark))
          else if (Mark.Kind in [rmFill, rmFrame, rmRoundRect, rmEllipse, rmLine]) and not ArePictures then
            Floats.Append(ShapeOf(Mark));

    { a barcode's letters }
    for var Mark in APage.Marks do
      if (Mark.Kind = rmText) and (Mark.Angle = 0) and not (roExport in Mark.HiddenOn) and
        ((Mark.Source = 0) or not Said.ContainsKey(Mark.Source)) then
      begin
        var Piece := Default(TPiece);
        Piece.Cell.Text := Mark.Text;
        Piece.Cell.FontName := Mark.Face.Family;
        Piece.Cell.FontSize := Mark.FontSize;
        Piece.Cell.Bold := Mark.Face.Bold;
        Piece.Cell.Italic := Mark.Face.Italic;
        Piece.Cell.Color := Mark.Color;
        Piece.Cell.HorzAlign := haCenter;
        Piece.Cell.VertAlign := vaMiddle;
        Piece.Lines := 1;
        { a little more than the letters: the padding }
        Piece.Left := Mark.Bounds.Left - CellPadding;
        Piece.Right := Mark.Bounds.Left + Mark.Bounds.Width + CellPadding;
        Piece.Top := Mark.Bounds.Top - Mark.Bounds.Height * 0.8;
        Piece.Bottom := Piece.Top + Mark.Bounds.Height;
        Over.Add(Piece);
      end;
    for var Piece in Over do
      Floats.Append(TableOf([Piece], 'IN_FRONT_OF_TEXT', PlaceOnPaper(Piece.Left, Piece.Top, 0, 0), Piece.Left, Piece.Top,
        Piece.Right, Piece.Bottom));

    { what the first line of the page holds besides its own }
    var Holds := if AIsFirst then SectionStart else '';
    if Floats.Length > 0 then
      Holds := Holds + Format('<hp:run charPrIDRef="%d">', [TinyLetters]) + Floats.ToString + '<hp:t/></hp:run>';
    var Breaks := not AIsFirst;
    { a line of its own for it, taken from the room above what follows }
    var Place := FTop;
    if (Holds <> '') or (Strips.Count = 0) then
    begin
      FBody.Append(Format('<hp:p id="0" paraPrIDRef="%d" styleIDRef="0" pageBreak="%d" columnBreak="0" merged="0">%s',
        [ParagraphNumber(haLeft, 0), Ord(Breaks), if Holds <> '' then Holds else
        Format('<hp:run charPrIDRef="%d"/>', [TinyLetters])])).Append('</hp:p>');
      Breaks := False;
      Place := Place + TinyFont * MillimetresPerPoint;
    end;

    for var Strip in Strips do
    begin
      var Gap := Max(Strip.Top - Place, 0);
      var First := Strip.Pieces[0];
      if (Length(Strip.Pieces) = 1) and First.IsPlain then
      begin
        { a paragraph: its lines as high as they were, the rest of its box around them }
        var Pitch := if First.Pitch > 0 then First.Pitch else First.Cell.FontSize * MillimetresPerPoint * 1.3;
        var Rest := Max(Strip.Bottom - Strip.Top - Max(First.Lines, 1) * Pitch, 0);
        var Above := if First.Cell.VertAlign = vaTop then 0 else if First.Cell.VertAlign = vaMiddle then Rest / 2 else Rest;
        FBody.Append(TextOf(First, Pitch, First.Left - FLeft + CellPadding, FRight - First.Right + CellPadding, Gap + Above,
          Rest - Above, Breaks));
      end
      else
      begin
        var Left := First.Left;
        var Right := First.Right;
        for var Piece in Strip.Pieces do
        begin
          Left := Min(Left, Piece.Left);
          Right := Max(Right, Piece.Right);
        end;
        FBody.Append(Format('<hp:p id="0" paraPrIDRef="%d" styleIDRef="0" pageBreak="%d" columnBreak="0" merged="0">' +
          '<hp:run charPrIDRef="%d">', [ParagraphNumber(haLeft, 0, Left - FLeft, 0, Gap), Ord(Breaks), TinyLetters])).Append(
          TableOf(Strip.Pieces, 'TOP_AND_BOTTOM', '<hp:pos treatAsChar="1" affectLSpacing="0" flowWithText="1" ' +
          'allowOverlap="0" holdAnchorAndSO="0" vertRelTo="PARA" horzRelTo="PARA" vertAlign="TOP" horzAlign="LEFT" ' +
          'vertOffset="0" horzOffset="0"/>', Left, Strip.Top, Right, Strip.Bottom)).Append('<hp:t/></hp:run></hp:p>');
      end;
      Breaks := False;
      Place := Max(Place, Strip.Top) + Strip.Bottom - Strip.Top;
    end;
  finally
    Floats.Free;
    Said.Free;
    Strips.Free;
    Over.Free;
    Cells.Free;
  end;
end;

procedure TDocumentWriter.WriteHeader;

  { "<tag id=n" before each }
  function Numbered(APool: TReportXmlPool; const AGroup, ATag: string; AFirst: Integer): string;
  begin
    var Builder := TStringBuilder.Create;
    try
      Builder.Append(Format('<hh:%s itemCnt="%d">', [AGroup, APool.Texts.Count]));
      for var I := 0 to APool.Texts.Count - 1 do
        Builder.Append(Format('<hh:%s id="%d" ', [ATag, I + AFirst])).Append(APool.Texts[I]);
      Builder.Append('</hh:' + AGroup + '>');
      Result := Builder.ToString;
    finally
      Builder.Free;
    end;
  end;

begin
  var Faces := '';
  for var I := 0 to FFonts.Count - 1 do
    Faces := Faces + Format('<hh:font id="%d" face="%s" type="TTF" isEmbedded="0"/>', [I, ReportXmlText(FFonts[I])]);
  var FontFaces := '';
  for var Language in Languages do
    FontFaces := FontFaces + Format('<hh:fontface lang="%s" fontCnt="%d">%s</hh:fontface>', [Language, FFonts.Count, Faces]);

  var Heads := '';
  for var I := 1 to 7 do
    Heads := Heads + Format('<hh:paraHead start="1" level="%d" align="LEFT" useInstWidth="1" autoIndent="1" ' +
      'widthAdjust="0" textOffsetType="PERCENT" textOffset="50" numFormat="DIGIT" charPrIDRef="4294967295" ' +
      'checkable="0">^%d.</hh:paraHead>', [I, I]);

  Put('Contents/header.xml', '<hh:head ' + XmlSpaces + ' version="1.5" secCnt="' + IntToStr(FSectionCount) +
    '"><hh:beginNum page="1" footnote="1" ' +
    'endnote="1" pic="1" tbl="1" equation="1"/><hh:refList><hh:fontfaces itemCnt="7">' + FontFaces + '</hh:fontfaces>' +
    Numbered(FBorders, 'borderFills', 'borderFill', 1) + Numbered(FLetters, 'charProperties', 'charPr', 0) +
    '<hh:tabProperties itemCnt="1"><hh:tabPr id="0" autoTabLeft="0" autoTabRight="0"/></hh:tabProperties>' +
    '<hh:numberings itemCnt="1"><hh:numbering id="1" start="0">' + Heads + '</hh:numbering></hh:numberings>' +
    Numbered(FParagraphs, 'paraProperties', 'paraPr', 0) + '<hh:styles itemCnt="1"><hh:style id="0" type="PARA" ' +
    'name="바탕글" engName="Normal" paraPrIDRef="0" charPrIDRef="0" nextStyleIDRef="0" langID="1042" lockForm="0"/>' +
    '</hh:styles></hh:refList><hh:compatibleDocument targetProgram="HWP201X"><hh:layoutCompatibility/>' +
    '</hh:compatibleDocument><hh:docOption><hh:linkinfo path="" pageInherit="0" footnoteInherit="0"/></hh:docOption>' +
    '<hh:trackchageConfig flags="56"/></hh:head>');
end;

procedure TDocumentWriter.Write(AStream: TStream);
const
  PartKinds = 'http://www.hancom.co.kr/hwpml/2016/meta/pkg#';

  function Part(const AAbout, AKind: string): string;
  begin
    Result := (if AAbout = '' then '' else '<rdf:Description rdf:about=""><ns0:hasPart xmlns:ns0="' + PartKinds +
      '" rdf:resource="' + AAbout + '"/></rdf:Description>') + '<rdf:Description rdf:about="' + AAbout +
      '"><rdf:type rdf:resource="' + PartKinds + AKind + '"/></rdf:Description>';
  end;

  function Meta(const AName, AText: string): string;
  begin
    Result := '<opf:meta name="' + AName + '" content="text">' + ReportXmlText(AText) + '</opf:meta>';
  end;

begin
  FZip.Open(AStream, zmWrite);
  { first and as it is: what a program knows the file by }
  FZip.Add(TEncoding.ASCII.GetBytes('application/hwp+zip'), 'mimetype', zcStored);
  Put('version.xml', '<hv:HCFVersion xmlns:hv="http://www.hancom.co.kr/hwpml/2011/version" ' +
    'tagetApplication="WORDPROCESSOR" major="5" minor="1" micro="1" buildNumber="0" os="1" xmlVersion="1.5" ' +
    'application="lumi" appVersion="1"/>', zcStored);

  { a section has one paper and one body: a new one where another report of several begins, or another paper }
  var LastOfAll := FLast;
  repeat
    var SectionFirst, SectionLast: Integer;
    var Title: string;
    FPages.FindSection(FFirst, SectionFirst, SectionLast, Title);
    SectionLast := Min(SectionLast, LastOfAll);
    FLast := FFirst;
    while (FLast < SectionLast) and SameValue(FPages[FLast + 1].Width, FPages[FFirst].Width, 0.1) and
      SameValue(FPages[FLast + 1].Height, FPages[FFirst].Height, 0.1) do
      Inc(FLast);
    if FFirst > LastOfAll then
      FLast := LastOfAll;

    Measure;
    FBody.Clear;
    for var I := FFirst to FLast do
      WritePage(FPages[I], I = FFirst);
    if FBody.Length = 0 then
      FBody.Append('<hp:p id="0" paraPrIDRef="0" styleIDRef="0" pageBreak="0" columnBreak="0" merged="0">').Append(
        SectionStart).Append('</hp:p>');
    Put(Format('Contents/section%d.xml', [FSectionCount]), '<hs:sec ' + XmlSpaces + '>' + FBody.ToString + '</hs:sec>');
    Inc(FSectionCount);
    FFirst := Max(FLast, FFirst) + 1;
  until FFirst > LastOfAll;

  WriteHeader;
  var SectionItems := '';
  var SectionRefs := '';
  var SectionParts := '';
  for var I := 0 to FSectionCount - 1 do
  begin
    SectionItems := SectionItems + Format('<opf:item id="section%0:d" href="Contents/section%0:d.xml" ' +
      'media-type="application/xml"/>', [I]);
    SectionRefs := SectionRefs + Format('<opf:itemref idref="section%d" linear="yes"/>', [I]);
    SectionParts := SectionParts + Part(Format('Contents/section%d.xml', [I]), 'SectionFile');
  end;
  FZip.Add(TEncoding.Unicode.GetPreamble + TEncoding.Unicode.GetBytes(FPlain.ToString), 'Preview/PrvText.txt');
  Put('settings.xml', '<ha:HWPApplicationSetting xmlns:ha="http://www.hancom.co.kr/hwpml/2011/app"><ha:CaretPosition ' +
    'listIDRef="0" paraIDRef="0" pos="0"/></ha:HWPApplicationSetting>');
  Put('Contents/content.hpf', '<opf:package ' + XmlSpaces + ' version="" unique-identifier="" id=""><opf:metadata>' +
    '<opf:title>' + ReportXmlText(FPages.Title) + '</opf:title><opf:language>ko</opf:language>' +
    Meta('creator', FPages.Author) + Meta('subject', FPages.Subject) + Meta('keyword', FPages.Keywords) +
    '</opf:metadata><opf:manifest><opf:item id="header" href="Contents/header.xml" media-type="application/xml"/>' +
    SectionItems + '<opf:item id="settings" href="settings.xml" media-type="application/xml"/>' + FPictureItems +
    '</opf:manifest><opf:spine><opf:itemref idref="header" linear="yes"/>' + SectionRefs +
    '</opf:spine></opf:package>');
  Put('META-INF/container.rdf', '<rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">' +
    Part('Contents/header.xml', 'HeaderFile') + SectionParts + Part('', 'Document') +
    '</rdf:RDF>');
  Put('META-INF/container.xml', '<ocf:container xmlns:ocf="urn:oasis:names:tc:opendocument:xmlns:container" ' +
    'xmlns:hpf="http://www.hancom.co.kr/schema/2011/hpf"><ocf:rootfiles><ocf:rootfile full-path="Contents/content.hpf" ' +
    'media-type="application/hwpml-package+xml"/><ocf:rootfile full-path="Preview/PrvText.txt" media-type="text/plain"/>' +
    '<ocf:rootfile full-path="META-INF/container.rdf" media-type="application/rdf+xml"/></ocf:rootfiles></ocf:container>');
  Put('META-INF/manifest.xml', '<odf:manifest xmlns:odf="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0"/>');
  FZip.Close;
end;
{$ENDREGION}

{$REGION 'TReportHwpx'}
class procedure TReportHwpx.SaveToStream(APages: TReportPages; AStream: TStream; AFromPage, AToPage: Integer);
begin
  var Writer := TDocumentWriter.Create(APages, Max(AFromPage, 1) - 1, Min(AToPage, APages.Count) - 1);
  try
    Writer.Write(AStream);
  finally
    Writer.Free;
  end;
end;

class procedure TReportHwpx.SaveToFile(APages: TReportPages; const AFileName: string; AFromPage, AToPage: Integer);
begin
  { whole in memory first: a failure leaves the file that was there }
  var Buffer := TMemoryStream.Create;
  try
    SaveToStream(APages, Buffer, AFromPage, AToPage);
    Buffer.SaveToFile(AFileName);
  finally
    Buffer.Free;
  end;
end;
{$ENDREGION}

end.
