unit Reporting.Pages;

{ A report as printed: pages of marks at places already decided, in millimetres. The screen, the printer and the PDF
  draw these and decide nothing themselves. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Reporting.Model,
  Reporting.Fonts;
{$ENDREGION}

type
  TReportRect = record
    Left, Top, Width, Height: Double;
    class function Make(ALeft, ATop, AWidth, AHeight: Double): TReportRect; static;
    function Right: Double;
    function Bottom: Double;
  end;

  { rmCell draws nothing: what the marks of one text or cell say together, for a file of cells (Excel) }
  TReportMarkKind = (rmFill, rmFrame, rmRoundRect, rmEllipse, rmLine, rmText, rmImage, rmBars, rmCell);

  { why it is on this page: a file without pages leaves out what only a page needs again }
  { mrTablePage: a table's row for one page, its subtotal or what was carried over }
  TReportMarkRole = (mrContent, mrPageHeader, mrPageFooter, mrRepeated, mrBackground, mrTablePage);

  { a part of a cell's text with a look of its own }
  TReportCellPart = record
    Text: string;
    FontName: string;
    FontSize: Double;
    Bold, Italic, Underline, Strikeout: Boolean;
    Color: TReportColor;
    { behind the letters; 0: nothing }
    Fill: TReportColor;
    { 1 above the line, -1 below it }
    Rise: Integer;
  end;

  { a line on a side of a cell }
  TReportEdge = record
    Style: TReportLineStyle;
    Width: Double;
    Color: TReportColor;
    { how thick it looks: of two lines on one place the greater is drawn }
    function Weight: Double;
    function IsLike(const AEdge: TReportEdge): Boolean;
  end;

  TReportCell = record
    { as printed }
    Text: string;
    { the value behind it when the text is one expression: a number is a number; Null }
    Value: Variant;
    Format: string;
    FontName: string;
    FontSize: Double;
    Bold, Italic, Underline, Strikeout: Boolean;
    Color, Fill: TReportColor;
    { the sides that have a line, and their lines }
    Frame: TReportSides;
    Edges: array[TReportSide] of TReportEdge;
    Diagonal: TReportDiagonal;
    DiagonalEdge: TReportEdge;
    { its letters under one another }
    Vertical: Boolean;
    HorzAlign: TReportHorzAlign;
    VertAlign: TReportVertAlign;
    Wrap: Boolean;
    Angle: Double;
    { nil: the text has one look }
    Parts: TArray<TReportCellPart>;
    { of a text of several lines, millimetres; 0: of one }
    TextHeight: Double;
    { how wide its letters are, of what the font has; 0: as the font has them }
    Stretch: Double;
    { its name in the page's signed code; empty: not in it }
    SignAs: string;
  end;

  TReportMark = record
    Kind: TReportMarkKind;
    { a line's: from the corner to Left + Width, Top + Height (either may be negative); a text's: Left and the baseline
      in Top, Width its advance, Height the line's }
    Bounds: TReportRect;
    { the line's, the outline's or the text's }
    Color: TReportColor;
    { 0: not filled }
    Fill: TReportColor;
    LineWidth: Double;
    LineStyle: TReportLineStyle;
    Radius: Double;

    Text: string;
    Face: TReportFace;
    FontSize: Double;
    Underline: Boolean;
    Strikeout: Boolean;
    { justified text: added at each space, millimetres }
    SpaceExtra: Double;
    { how wide the letters are, of what the font has; 0: as the font has them. In Bounds already, not in SpaceExtra }
    Stretch: Double;
    { clockwise degrees around Pivot }
    Angle: Double;
    PivotX, PivotY: Double;
    Clipped: Boolean;
    Clip: TReportRect;

    { rmImage: into TReportPages.Images }
    Image: Integer;
    { rmBars: a barcode's, one colour }
    Bars: TArray<TReportRect>;
    { and the size of its module; no height: bars alone, no squares }
    ModuleWidth, ModuleHeight: Double;
    { rmCell: one }
    Cell: TArray<TReportCell>;
    Role: TReportMarkRole;

    { where it is not drawn }
    HiddenOn: TReportOutputs;
    { which item it came from, to compare alone - the template may be gone; 0: a band's own }
    Source: NativeUInt;
  end;

  { a place that can be pressed }
  TReportLink = record
    Bounds: TReportRect;
    Target: string;
    HiddenOn: TReportOutputs;
    { it names a page of the web or a mail address: a PDF can open it }
    function IsAddress: Boolean;
  end;

  TReportPage = class
  private
    FLinks: TList<TReportLink>;
    FMarks: TList<TReportMark>;
    FWidth: Double;
    FHeight: Double;
  public
    constructor Create(AWidth, AHeight: Double);
    destructor Destroy; override;
    { the texts in reading order (top to bottom, left to right), a line each: for a test and a search }
    function ToText: string;
    { what is pressed at a place in millimetres on the screen; the innermost: a cell before its table. False: nothing }
    function LinkAt(ALeft, ATop: Double; out ALink: TReportLink): Boolean;
    property Marks: TList<TReportMark> read FMarks;
    property Links: TList<TReportLink> read FLinks;
    property Width: Double read FWidth;
    property Height: Double read FHeight;
  end;

  { a line of the outline: where a group begins }
  TReportOutlineEntry = record
    { 0: the outermost; never more than one deeper than the line before }
    Level: Integer;
    Caption: string;
    { from 0 }
    Page: Integer;
    { on the page }
    Top: Double;
  end;

  { where one of several reports joined begins (Reporting.Bundle) }
  TReportSection = record
    Title: string;
    { from 0 }
    Page: Integer;
  end;

  TReportPages = class
  private
    FSections: TList<TReportSection>;
    FOutline: TList<TReportOutlineEntry>;
    FPages: TObjectList<TReportPage>;
    FImages: TList<TBytes>;
    FFonts: TReportFonts;
    FOwnsFonts: Boolean;
    FTitle: string;
    FAuthor: string;
    FSubject: string;
    FKeywords: string;
    FWarnings: TStringList;
    function GetCount: Integer;
    function GetPage(APage: Integer): TReportPage;
  public
    { the marks point at the faces of AFonts: it must outlive the pages; nil: their own }
    constructor Create(AFonts: TReportFonts = nil);
    destructor Destroy; override;
    procedure ClearPages;
    { the same bytes once }
    function AddImage(const ABytes: TBytes): Integer;
    { the pages of another report behind these, as a section with a line of its own in the outline; APages keeps none.
      Both are made with the same Fonts }
    procedure Append(APages: TReportPages; const ATitle: string);
    { the first and the last page of the part with APage: a section's, all of them where there are none }
    procedure FindSection(APage: Integer; out AFirst, ALast: Integer; out ATitle: string);
    { all pages' ToText, a form feed between }
    function ToText: string;
    property Pages: TObjectList<TReportPage> read FPages;
    property Count: Integer read GetCount;
    property Items[APage: Integer]: TReportPage read GetPage; default;
    property Images: TList<TBytes> read FImages;
    { of the group headers and the bands with an Outline, in the order printed }
    property Outline: TList<TReportOutlineEntry> read FOutline;
    { of several reports, where each begins; empty: one report }
    property Sections: TList<TReportSection> read FSections;
    property Fonts: TReportFonts read FFonts;
    { freed with the pages }
    property OwnsFonts: Boolean read FOwnsFonts write FOwnsFonts;
    property Title: string read FTitle write FTitle;
    { the rest of the document's information, as a PDF keeps it: from the template's meta }
    property Author: string read FAuthor write FAuthor;
    property Subject: string read FSubject write FSubject;
    property Keywords: string read FKeywords write FKeywords;
    { a font replaced, a picture not read: printed all the same }
    property Warnings: TStringList read FWarnings;
  end;

const
  MillimetresPerPoint = 25.4 / 72;

{ A double line is two strokes: how wide each is, and how far from the middle. Never so close that they are one }
procedure ReportDoubleStroke(AWidth: Double; out AStroke, AOffset: Double);
{ and the two for a line's bounds }
function ReportDoubleLines(const AMark: TReportMark): TArray<TReportMark>;

{ a Stretch as a factor: 1 for 0 }
function ReportStretch(AStretch: Double): Double;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Generics.Defaults;
{$ENDREGION}

{$REGION 'TReportRect'}
class function TReportRect.Make(ALeft, ATop, AWidth, AHeight: Double): TReportRect;
begin
  Result.Left := ALeft;
  Result.Top := ATop;
  Result.Width := AWidth;
  Result.Height := AHeight;
end;

function TReportRect.Right: Double;
begin
  Result := Left + Width;
end;

function TReportRect.Bottom: Double;
begin
  Result := Top + Height;
end;
{$ENDREGION}

{$REGION 'TReportPage'}
constructor TReportPage.Create(AWidth, AHeight: Double);
begin
  inherited Create;
  FMarks := TList<TReportMark>.Create;
  FLinks := TList<TReportLink>.Create;
  FWidth := AWidth;
  FHeight := AHeight;
end;

function TReportLink.IsAddress: Boolean;
begin
  Result := Target.StartsWith('https://', True) or Target.StartsWith('http://', True) or Target.StartsWith('mailto:', True);
end;

function TReportPage.LinkAt(ALeft, ATop: Double; out ALink: TReportLink): Boolean;
begin
  for var I := FLinks.Count - 1 downto 0 do
  begin
    ALink := FLinks[I];
    if not (roPreview in ALink.HiddenOn) and (ALeft >= ALink.Bounds.Left) and (ALeft < ALink.Bounds.Right) and
      (ATop >= ALink.Bounds.Top) and (ATop < ALink.Bounds.Bottom) then
      Exit(True);
  end;
  ALink := Default(TReportLink);
  Result := False;
end;

destructor TReportPage.Destroy;
begin
  FLinks.Free;
  FMarks.Free;
  inherited;
end;

function TReportPage.ToText: string;
begin
  var Texts := TList<TReportMark>.Create;
  try
    for var Mark in FMarks do
      if Mark.Kind = rmText then
        Texts.Add(Mark);
    Texts.Sort(TComparer<TReportMark>.Construct(
      function(const ALeft, ARight: TReportMark): Integer
      begin
        { one line: baselines within half a millimetre. Compared in steps, so the order holds together }
        Result := CompareValue(Round(ALeft.Bounds.Top * 2), Round(ARight.Bounds.Top * 2));
        if Result = 0 then
          Result := CompareValue(ALeft.Bounds.Left, ARight.Bounds.Left);
      end));

    Result := '';
    for var I := 0 to Texts.Count - 1 do
    begin
      if I > 0 then
      begin
        var SameLine := Round(Texts[I].Bounds.Top * 2) = Round(Texts[I - 1].Bounds.Top * 2);
        { runs of one text in two fonts touch }
        var Touching := SameLine and (Abs(Texts[I].Bounds.Left - Texts[I - 1].Bounds.Right) < 0.01) and
          (Texts[I].Source = Texts[I - 1].Source);
        Result := Result + (if Touching then string('') else if SameLine then string(#9) else string(#10));
      end;
      Result := Result + Texts[I].Text;
    end;
  finally
    Texts.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TReportPages'}
constructor TReportPages.Create(AFonts: TReportFonts);
begin
  inherited Create;
  FOwnsFonts := AFonts = nil;
  FFonts := if FOwnsFonts then TReportFonts.Create else AFonts;
  FPages := TObjectList<TReportPage>.Create;
  FImages := TList<TBytes>.Create;
  FOutline := TList<TReportOutlineEntry>.Create;
  FSections := TList<TReportSection>.Create;
  FWarnings := TStringList.Create;
  FWarnings.Duplicates := dupIgnore;
  FWarnings.Sorted := True;
end;

destructor TReportPages.Destroy;
begin
  FWarnings.Free;
  FSections.Free;
  FOutline.Free;
  FImages.Free;
  FPages.Free;
  if FOwnsFonts then
    FFonts.Free;
  inherited;
end;

procedure TReportPages.ClearPages;
begin
  FPages.Clear;
  FImages.Clear;
  FOutline.Clear;
  FSections.Clear;
end;

function TReportPages.GetCount: Integer;
begin
  Result := FPages.Count;
end;

function TReportPages.GetPage(APage: Integer): TReportPage;
begin
  Result := FPages[APage];
end;

function TReportPages.AddImage(const ABytes: TBytes): Integer;
begin
  for var I := 0 to FImages.Count - 1 do
    if (Length(FImages[I]) = Length(ABytes)) and CompareMem(@FImages[I][0], @ABytes[0], Length(ABytes)) then
      Exit(I);
  Result := FImages.Add(ABytes);
end;

procedure TReportPages.Append(APages: TReportPages; const ATitle: string);
begin
  if APages.Count = 0 then
    Exit;
  Assert(APages.Fonts = Fonts);

  var Section: TReportSection;
  Section.Title := ATitle;
  Section.Page := Count;
  FSections.Add(Section);
  var Entry: TReportOutlineEntry;
  Entry.Level := 0;
  Entry.Caption := ATitle;
  Entry.Page := Count;
  Entry.Top := 0;
  FOutline.Add(Entry);
  for var Under in APages.Outline do
  begin
    Entry := Under;
    Inc(Entry.Level);
    Inc(Entry.Page, Section.Page);
    FOutline.Add(Entry);
  end;

  var Places: TArray<Integer>;
  SetLength(Places, APages.Images.Count);
  for var I := 0 to High(Places) do
    Places[I] := AddImage(APages.Images[I]);
  while APages.Count > 0 do
  begin
    var Page := APages.Pages.ExtractAt(0);
    FPages.Add(Page);
    for var I := 0 to Page.Marks.Count - 1 do
      if Page.Marks[I].Kind = rmImage then
      begin
        var Mark := Page.Marks[I];
        if (Mark.Image >= 0) and (Mark.Image < Length(Places)) then
        begin
          Mark.Image := Places[Mark.Image];
          Page.Marks[I] := Mark;
        end;
      end;
  end;
  APages.ClearPages;
end;

procedure TReportPages.FindSection(APage: Integer; out AFirst, ALast: Integer; out ATitle: string);
begin
  AFirst := 0;
  ALast := Count - 1;
  ATitle := FTitle;
  for var Section in FSections do
    if Section.Page <= APage then
    begin
      AFirst := Section.Page;
      ATitle := Section.Title;
    end
    else
    begin
      ALast := Section.Page - 1;
      Break;
    end;
end;

function TReportPages.ToText: string;
begin
  Result := '';
  for var I := 0 to FPages.Count - 1 do
    Result := Result + (if I = 0 then '' else #12) + FPages[I].ToText;
end;
{$ENDREGION}

{$REGION 'lines'}
procedure ReportDoubleStroke(AWidth: Double; out AStroke, AOffset: Double);
begin
  AStroke := Max(AWidth / 3, 0.1);
  AOffset := Max(AWidth / 3, 0.17);
end;

function ReportDoubleLines(const AMark: TReportMark): TArray<TReportMark>;
begin
  var Long := Hypot(AMark.Bounds.Width, AMark.Bounds.Height);
  var Stroke, Offset: Double;
  ReportDoubleStroke(AMark.LineWidth, Stroke, Offset);
  var One := AMark;
  One.LineStyle := lsSolid;
  One.LineWidth := Stroke;
  if Long < 1E-6 then
    Exit([One]);

  var Across := -AMark.Bounds.Height / Long * Offset;
  var Down := AMark.Bounds.Width / Long * Offset;
  var Other := One;
  One.Bounds.Left := One.Bounds.Left + Across;
  One.Bounds.Top := One.Bounds.Top + Down;
  Other.Bounds.Left := Other.Bounds.Left - Across;
  Other.Bounds.Top := Other.Bounds.Top - Down;
  Result := [One, Other];
end;

function TReportEdge.Weight: Double;
begin
  if Style <> lsDouble then
    Exit(Width);
  var Stroke, Offset: Double;
  ReportDoubleStroke(Width, Stroke, Offset);
  Result := 2 * Offset + Stroke;
end;

function TReportEdge.IsLike(const AEdge: TReportEdge): Boolean;
begin
  Result := (Style = AEdge.Style) and (Color = AEdge.Color) and SameValue(Width, AEdge.Width, 1E-6);
end;
{$ENDREGION}

function ReportStretch(AStretch: Double): Double;
begin
  Result := if AStretch > 0 then AStretch else 1;
end;

end.
