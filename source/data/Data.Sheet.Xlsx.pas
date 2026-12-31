unit Data.Sheet.Xlsx;

{ A workbook from an Excel file (.xlsx, .xlsm) and into one: values, formulas, styles, sizes, merged cells, frozen
  panes, names, tables, filters. What it has besides - charts, pictures, conditional formats, macros - is named in TSheetBook.Losses and
  is not in the file that is written. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sheet.Book;
{$ENDREGION}

procedure LoadXlsx(ABook: TSheetBook; const AFileName: string);
procedure SaveXlsx(ABook: TSheetBook; const AFileName: string);

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Math,
  System.DateUtils,
  System.Generics.Collections,
  System.Zip,
  Winapi.Windows,
  Data.Excel.Xlsx.Xml,
  Data.Excel.Xlsx.Book,
  Data.Excel.Xlsx.Widths,
  Data.Sheet.Types,
  Data.Sheet.Formats,
  Data.Sheet.Formulas,
  Data.Sheet.Tables,
  Data.Sheet.TableStyles,
  Data.Sheet.Calc,
  Data.Sheet.Functions;
{$ENDREGION}

const
  BorderNames: array[TSheetBorderStyle] of string = ('none', 'thin', 'medium', 'thick', 'dashed', 'dotted', 'double', 'hair');
  SideNames: array[TSheetSide] of string = ('left', 'top', 'right', 'bottom');
  { as a file has them, and only so }
  FileSides: array[0..3] of TSheetSide = (sdLeft, sdRight, sdTop, sdBottom);
  { the first 64 of the old palette, $RRGGBB }
  Palette: array[0..63] of Integer = (
    $000000, $FFFFFF, $FF0000, $00FF00, $0000FF, $FFFF00, $FF00FF, $00FFFF, $000000, $FFFFFF, $FF0000, $00FF00, $0000FF,
    $FFFF00, $FF00FF, $00FFFF, $800000, $008000, $000080, $808000, $800080, $008080, $C0C0C0, $808080, $9999FF, $993366,
    $FFFFCC, $CCFFFF, $660066, $FF8080, $0066CC, $CCCCFF, $000080, $FF00FF, $FFFF00, $00FFFF, $800080, $800000, $008080,
    $0000FF, $00CCFF, $CCFFFF, $CCFFCC, $FFFF99, $99CCFF, $FF99CC, $CC99FF, $FFCC99, $3366FF, $33CCCC, $99CC00, $FFCC00,
    $FF9900, $FF6600, $666699, $969696, $003366, $339966, $003300, $333300, $993300, $993366, $333399, $333333);
  Main = 'http://schemas.openxmlformats.org/spreadsheetml/2006/main';
  Relations = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

type
  TXlsxReader = class
  strict private
    FBook: TSheetBook;
    FFileName: string;
    FFile: TXlsxBook;
    FTheme: TArray<Integer>;
    FFormats: TDictionary<Integer, string>;
    { a style of the file is a style of the workbook }
    FStyles: TArray<Integer>;
    FLosses: TList<string>;
    { pixels a digit is wide in the usual font, the unit of the widths in the file }
    FDigitWidth: Integer;
    { the usual height of a row: what the font of cells without a style gives it. 0: the font is not here, the file's
      own number counts }
    FRowPixels: Integer;
    FNeedsAll: Boolean;
    { the named styles of the file; Style is the place of its look }
    FNamed: TArray<TNamedStyle>;
    FNamedLooks: TArray<TSheetStyle>;
    { False when the file has no style of this name }
    function KeepNamedStyle(const AName: string): Boolean;
    { those of ANames that the file has }
    function KeptStyleNames(AXml: TXmlReader): string;
    procedure KeepTheme(const APart: string; const AData: TBytes);
    { the element the reader stands at, with all that is in it but what has a name that was given outside of it }
    function WholeXml(AXml: TXmlReader): string;
    { from what the file says of its looks: the styles that are not Excel's }
    procedure ReadTableStyles;
    procedure ReadTables(ASheet: TSheet; const APart: string);
    procedure ReadThemeFont(var AStyle: TSheetStyle);
    function ReadColor(AXml: TXmlReader; AUsual: Integer): Integer;
    procedure ReadTheme;
    procedure ReadStyles;
    procedure ReadSheet(ASheet: TSheet; const APart: string);
    { by what is in an extension of a sheet }
    procedure LoseExtensions(const AXml: string);
    procedure Lose(const AWhat: string);
    function IsOn(AXml: TXmlReader; const AName: string; AUsual: Boolean): Boolean;
    function PartOf(const AFrom, AKind: string): string;
    function KnownFormula(const AText: string): string;
  public
    constructor Create(ABook: TSheetBook; const AFileName: string);
    destructor Destroy; override;
    procedure Read;
    { the file wants its formulas worked out when it is opened }
    property NeedsAll: Boolean read FNeedsAll;
  end;

  TXlsxWriter = class
  strict private
    FBook: TSheetBook;
    FShared: TDictionary<string, Integer>;
    FTexts: TList<string>;
    FTextCount: Integer;
    function StylesXml: string;
    function SheetXml(ASheet: TSheet; AAt: Integer): string;
    function FileFormula(const AText: string): string;
    function TableXml(ASheet: TSheet; const ATable: TSheetTable; ANumber: Integer): string;
    function SharedAt(const AText: string): Integer;
  public
    constructor Create(ABook: TSheetBook);
    destructor Destroy; override;
    procedure Write(const AFileName: string);
  end;

{ ---- reading ---- }

constructor TXlsxReader.Create(ABook: TSheetBook; const AFileName: string);
begin
  inherited Create;
  FBook := ABook;
  FFormats := TDictionary<Integer, string>.Create;
  FLosses := TList<string>.Create;
  FFileName := AFileName;
  FFile := TXlsxBook.Open(AFileName);
end;

destructor TXlsxReader.Destroy;
begin
  FFile.Free;
  FLosses.Free;
  FFormats.Free;
  inherited Destroy;
end;

procedure TXlsxReader.Lose(const AWhat: string);
begin
  if not FLosses.Contains(AWhat) then
    FLosses.Add(AWhat);
end;

procedure TXlsxReader.LoseExtensions(const AXml: string);
const
  Kinds: array[0..6, 0..1] of string = (('conditionalFormatting', 'conditionalFormatting'), ('sparklineGroup', 'sparkline'),
    ('slicerList', 'slicer'), ('timelineRefs', 'timeline'), ('dataValidation', 'dataValidations'), ('ignoredErrors', ''),
    ('protectedRanges', 'sheetProtection'));
begin
  var Xml := autofree TXmlReader.Create(TEncoding.UTF8.GetBytes(AXml));
  while Xml.Next <> xtEof do
  begin
    if (Xml.Token <> xtStart) or (Xml.Depth <> 3) then
      Continue;
    var What := 'extension';
    for var I := 0 to High(Kinds) do
      if Xml.LocalName.StartsWith(Kinds[I, 0]) then
        What := Kinds[I, 1];
    if What <> '' then
      Lose(What);
  end;
end;

function TXlsxReader.IsOn(AXml: TXmlReader; const AName: string; AUsual: Boolean): Boolean;
begin
  var Value: string;
  Result := AUsual;
  if AXml.TryAttr(AName, Value) then
    Result := (Value = '1') or SameText(Value, 'true');
end;

function TXlsxReader.PartOf(const AFrom, AKind: string): string;
begin
  Result := '';
  var Found := autofree FFile.ReadRels(AFrom);
  for var Item in Found.Values do
    if Item.Value.EndsWith('/' + AKind) then
      Exit(Item.Key);
end;

function TXlsxReader.ReadColor(AXml: TXmlReader; AUsual: Integer): Integer;
begin
  Result := AUsual;
  var Value: string;
  if AXml.TryAttr('rgb', Value) then
    Result := StrToIntDef('$' + Copy(Value, Length(Value) - 5, 6), AUsual)
  else if AXml.TryAttr('theme', Value) then
  begin
    var At := StrToIntDef(Value, -1);
    if (At >= 0) and (At < Length(FTheme)) then
      Result := FTheme[At];
  end
  else if AXml.TryAttr('indexed', Value) then
  begin
    var At := StrToIntDef(Value, -1);
    if (At >= 0) and (At <= 63) then
      Result := Palette[At];
  end;
  var Tint: Double;
  if (Result <> NoColor) and AXml.TryAttr('tint', Value) and TryPlainNumber(Value, Tint) then
    Result := Tinted(Result, Tint);
end;

{ one that is not known is as the most like it }
function BorderOf(const AName: string): TSheetBorderStyle;
begin
  for var Known := Low(TSheetBorderStyle) to High(TSheetBorderStyle) do
    if AName = BorderNames[Known] then
      Exit(Known);
  Result := if AName = '' then slNone else (if AName.StartsWith('medium') then slMedium else slDashed);
end;

{ '' of a kind that is not known }
function PictureType(const AName: string): string;
begin
  case LowerCase(ExtractFileExt(AName)) of
    '.jpg', '.jpeg': Result := 'image/jpeg';
    '.png': Result := 'image/png';
    '.gif': Result := 'image/gif';
    '.bmp': Result := 'image/bmp';
    '.tif', '.tiff': Result := 'image/tiff';
    '.emf': Result := 'image/x-emf';
    '.wmf': Result := 'image/x-wmf';
  else
    Result := '';
  end;
end;

{ with the pictures its fills are made of. A theme whose parts are not all there would be a broken file: none then }
procedure TXlsxReader.KeepTheme(const APart: string; const AData: TBytes);
begin
  var Part: TSheetFilePart;
  Part.Name := APart;
  Part.Data := AData;
  var Parts: TArray<TSheetFilePart> := [Part];
  var Slash := APart.LastIndexOf('/');
  Part.Name := APart.Substring(0, Slash + 1) + '_rels/' + APart.Substring(Slash + 1) + '.rels';
  if FFile.TryReadPart(Part.Name, Part.Data) then
  begin
    Parts := Parts + [Part];
    var Found := autofree FFile.ReadRels(APart);
    for var Item in Found.Values do
    begin
      Part.Name := Item.Key;
      if (PictureType(Part.Name) = '') or not FFile.TryReadPart(Part.Name, Part.Data) then
        Exit;
      Parts := Parts + [Part];
    end;
  end;
  FBook.Theme := Parts;
end;

procedure TXlsxReader.ReadTheme;
const
  { in the order a style counts them }
  Names: array[0..11] of string = ('lt1', 'dk1', 'lt2', 'dk2', 'accent1', 'accent2', 'accent3', 'accent4', 'accent5', 'accent6',
    'hlink', 'folHlink');
begin
  SetLength(FTheme, 12);
  for var I := 0 to 11 do
    FTheme[I] := OfficeColors[I];
  var Data: TBytes;
  var Part := PartOf(FFile.WorkbookPart, 'theme');
  if (Part = '') or not FFile.TryReadPart(Part, Data) then
    Exit;
  KeepTheme(Part, Data);
  var Xml := autofree TXmlReader.Create(Data);
  var At := -1;
  while Xml.Next <> xtEof do
  begin
    if Xml.Token = xtEnd then
    begin
      if Xml.NameIs('clrScheme') then
        Break;
      Continue;
    end;
    if Xml.Token <> xtStart then
      Continue;
    for var I := 0 to 11 do
      if Xml.NameIs(Names[I]) then
        At := I;
    if At < 0 then
      Continue;
    if Xml.NameIs('srgbClr') then
      FTheme[At] := StrToIntDef('$' + Xml.Attr('val'), FTheme[At])
    else if Xml.NameIs('sysClr') then
      FTheme[At] := StrToIntDef('$' + Xml.Attr('lastClr'), FTheme[At]);
  end;
  var Colors: TThemeColors;
  for var I := 0 to 11 do
    Colors[I] := FTheme[I];
  FBook.ThemeColors := Colors;
end;

{ a font of the theme has the name the theme gives it, not the one written beside it }
procedure TXlsxReader.ReadThemeFont(var AStyle: TSheetStyle);
begin
  if AStyle.FontScheme = '' then
    Exit;
  var IsMajor := AStyle.FontScheme = 'major';
  if FBook.ThemeFont[IsMajor] = '' then
  begin
    var Name := XlsxThemeFontName(FFile, AStyle.FontScheme);
    FBook.ThemeFont[IsMajor] := if Name = '' then AStyle.FontName else Name;
  end;
  AStyle.FontName := FBook.ThemeFont[IsMajor];
  { a theme that cannot be written: nothing may point to it }
  if (FBook.Theme = nil) and (PartOf(FFile.WorkbookPart, 'theme') <> '') then
    AStyle.FontScheme := '';
end;

{ the attributes of these names, as they stand there }
function KeptAttributes(AXml: TXmlReader; const ANames: array of string): string;
begin
  Result := '';
  for var Name in ANames do
  begin
    var Value: string;
    if AXml.TryAttr(Name, Value) then
      Result := Result + ' ' + Name + '="' + XmlEscape(Value, True) + '"';
  end;
end;

procedure TXlsxReader.ReadStyles;
type
  TPart = (ptNone, ptFonts, ptFills, ptBorders, ptCells, ptNamed);
begin
  FStyles := [0];
  var Data: TBytes;
  var Name := PartOf(FFile.WorkbookPart, 'styles');
  if (Name = '') or not FFile.TryReadPart(Name, Data) then
    Exit;
  var Fonts: TArray<TSheetStyle> := nil;
  var Fills: TArray<Integer> := nil;
  var Borders: TArray<TSheetStyle> := nil;
  var Xml := autofree TXmlReader.Create(Data);
  var Part: TPart := ptNone;
  var Style := TSheetStyle.Standard;
  var Fill := NoColor;
  var HasPattern := False;
  var Side := sdLeft;
  FStyles := nil;
  var NamedLooks: TArray<TSheetStyle> := nil;
  var NamedApplies: TArray<string> := nil;
  var CellLooks: TArray<TSheetStyle> := nil;
  var CellNames: TArray<Integer> := nil;
  var Applies := '';
  var NameAt := 0;
  var Looks := '';
  while Xml.Next <> xtEof do
  begin
    if Xml.Token = xtEnd then
    begin
      if Xml.NameIs('fonts') or Xml.NameIs('fills') or Xml.NameIs('borders') or Xml.NameIs('cellXfs') or Xml.NameIs('cellStyleXfs') then
        Part := ptNone
      else if (Part = ptFonts) and Xml.NameIs('font') then
      begin
        ReadThemeFont(Style);
        Fonts := Fonts + [Style];
      end
      else if (Part = ptFills) and Xml.NameIs('fill') then
        Fills := Fills + [Fill]
      else if (Part = ptBorders) and Xml.NameIs('border') then
        Borders := Borders + [Style]
      else if (Part = ptCells) and Xml.NameIs('xf') then
      begin
        CellLooks := CellLooks + [Style];
        CellNames := CellNames + [NameAt];
      end
      else if (Part = ptNamed) and Xml.NameIs('xf') then
      begin
        NamedLooks := NamedLooks + [Style];
        NamedApplies := NamedApplies + [Applies];
      end;
      Continue;
    end;
    if Xml.Token <> xtStart then
      Continue;
    if Xml.NameIs('fonts') then
      Part := ptFonts
    else if Xml.NameIs('fills') then
      Part := ptFills
    else if Xml.NameIs('borders') then
      Part := ptBorders
    else if Xml.NameIs('cellXfs') then
      Part := ptCells
    else if Xml.NameIs('cellStyleXfs') then
      Part := ptNamed
    else if Xml.NameIs('cellStyle') then
    begin
      var Named: TNamedStyle;
      Named.Name := Xml.Attr('name');
      Named.Style := StrToIntDef(Xml.Attr('xfId'), 0);
      Named.Attributes := KeptAttributes(Xml, ['builtinId', 'iLevel', 'customBuiltin']);
      if (Named.Style >= 0) and (Named.Style <= High(NamedLooks)) then
      begin
        Named.Applies := NamedApplies[Named.Style];
        FNamed := FNamed + [Named];
      end;
    end
    else if Xml.NameIs('slicerStyle') then
      Lose('slicer')
    else if Xml.NameIs('timelineStyle') then
      Lose('timeline')
    else if Xml.NameIs('dxfs') then
    begin
      Looks := WholeXml(Xml);
    end
    else if (Looks <> '') and (Xml.NameIs('tableStyles') or Xml.NameIs('colors')) then
      Looks := Looks + WholeXml(Xml)
    else if Xml.NameIs('numFmt') then
      FFormats.AddOrSetValue(StrToIntDef(Xml.Attr('numFmtId'), 0), Xml.Attr('formatCode'));
    case Part of
      ptFonts:
        if Xml.NameIs('font') then
          Style := TSheetStyle.Standard
        else if Xml.NameIs('name') then
          Style.FontName := Xml.Attr('val')
        else if Xml.NameIs('scheme') then
          Style.FontScheme := if (Xml.Attr('val') = 'minor') or (Xml.Attr('val') = 'major') then Xml.Attr('val') else ''
        else if Xml.NameIs('sz') then
        begin
          if not TryPlainNumber(Xml.Attr('val'), Style.FontSize) then
            Style.FontSize := 11;
        end
        else if Xml.NameIs('b') then
          Style.Bold := IsOn(Xml, 'val', True)
        else if Xml.NameIs('i') then
          Style.Italic := IsOn(Xml, 'val', True)
        else if Xml.NameIs('strike') then
          Style.Strike := IsOn(Xml, 'val', True)
        else if Xml.NameIs('u') then
          Style.Underline := Xml.Attr('val') <> 'none'
        else if Xml.NameIs('color') then
        begin
          Style.FontColor := ReadColor(Xml, NoColor);
          { the text color of the theme is the usual one }
          if (Xml.Attr('theme') = '1') and (Xml.Attr('tint') = '') then
            Style.FontColor := NoColor;
        end;
      ptFills:
        if Xml.NameIs('fill') then
        begin
          Fill := NoColor;
          HasPattern := False;
        end
        else if Xml.NameIs('patternFill') then
          HasPattern := (Xml.Attr('patternType') <> '') and (Xml.Attr('patternType') <> 'none')
        else if (Xml.NameIs('fgColor') or (Xml.NameIs('color') and (Fill = NoColor))) and (HasPattern or Xml.NameIs('color')) then
          Fill := ReadColor(Xml, NoColor);
      ptBorders:
        if Xml.NameIs('border') then
          Style := TSheetStyle.Standard
        else if Xml.NameIs('color') then
          Style.Borders[Side].Color := ReadColor(Xml, 0)
        else
          for var Each := Low(TSheetSide) to High(TSheetSide) do
            if Xml.NameIs(SideNames[Each]) or ((Each = sdLeft) and Xml.NameIs('start')) or ((Each = sdRight) and Xml.NameIs('end')) then
            begin
              Side := Each;
              Style.Borders[Each].Style := BorderOf(Xml.Attr('style'));
              Style.Borders[Each].Color := if Style.Borders[Each].Style = slNone then NoColor else 0;
            end;
      ptCells, ptNamed:
        if Xml.NameIs('xf') then
        begin
          Style := TSheetStyle.Standard;
          NameAt := StrToIntDef(Xml.Attr('xfId'), 0);
          Applies := KeptAttributes(Xml, ['applyNumberFormat', 'applyFont', 'applyFill', 'applyBorder', 'applyAlignment', 'applyProtection']);
          var At := StrToIntDef(Xml.Attr('fontId'), 0);
          if At < Length(Fonts) then
            Style := Fonts[At];
          Style.VAlign := vaBottom;
          At := StrToIntDef(Xml.Attr('fillId'), 0);
          if At < Length(Fills) then
            Style.Fill := Fills[At];
          At := StrToIntDef(Xml.Attr('borderId'), 0);
          if At < Length(Borders) then
            Style.Borders := Borders[At].Borders;
          var Format := StrToIntDef(Xml.Attr('numFmtId'), 0);
          if not FFormats.TryGetValue(Format, Style.NumberFormat) then
            Style.NumberFormat := BuiltInFormat(Format);
        end
        else if Xml.NameIs('alignment') then
        begin
          case Xml.Attr('horizontal') of
            'left', 'fill': Style.HAlign := haLeft;
            'center', 'centerContinuous': Style.HAlign := haCenter;
            'right': Style.HAlign := haRight;
            'justify', 'distributed': Style.HAlign := haJustify;
          end;
          case Xml.Attr('vertical') of
            'top': Style.VAlign := vaTop;
            'center', 'justify', 'distributed': Style.VAlign := vaMiddle;
          end;
          Style.Wrap := IsOn(Xml, 'wrapText', False);
          Style.Indent := StrToIntDef(Xml.Attr('indent'), 0);
        end;
    end;
  end;
  FNamedLooks := NamedLooks;
  { the names stand behind the cells that have them }
  for var I := 0 to High(CellLooks) do
  begin
    for var Named in FNamed do
      if (Named.Style = CellNames[I]) and (Pos(' builtinId="0"', Named.Attributes) = 0) and KeepNamedStyle(Named.Name) then
      begin
        CellLooks[I].Named := Named.Name;
        Break;
      end;
    FStyles := FStyles + [FBook.StyleIndex(CellLooks[I])];
  end;
  if FStyles = nil then
    FStyles := [0];
  FBook.FileStyles := Looks;
  ReadTableStyles;
end;

procedure TXlsxReader.ReadTableStyles;
const
  Lines: array[TLookLine] of string = ('left', 'top', 'right', 'bottom', 'vertical', 'horizontal');

  function SwitchOf(AXml: TXmlReader): TLookSwitch;
  begin
    Result := if IsOn(AXml, 'val', True) then lsOn else lsOff;
  end;

begin
  if Pos('<tableStyle ', FBook.FileStyles) = 0 then
    Exit;
  var Looks: TArray<TTableLook> := nil;
  var Style: TTableStyle;
  var Name := '';
  var IsInFont := False;
  var IsInFill := False;
  var Line := llLeft;
  var Xml := autofree TXmlReader.Create(TEncoding.UTF8.GetBytes('<x>' + FBook.FileStyles + '</x>'));
  while Xml.Next <> xtEof do
  begin
    if Xml.Token = xtEnd then
    begin
      if Xml.NameIs('tableStyle') and (Name <> '') then
        FBook.AddTableStyle(Name, Style);
      Continue;
    end;
    if Xml.Token <> xtStart then
      Continue;
    var Last := High(Looks);
    if Xml.NameIs('dxf') then
      Looks := Looks + [TTableLook.Nothing]
    else if Xml.NameIs('tableStyle') then
    begin
      Name := Xml.Attr('name');
      for var Place := Low(TTablePlace) to High(TTablePlace) do
        Style[Place] := TTableLook.Nothing;
    end
    else if Xml.NameIs('tableStyleElement') then
    begin
      for var Place := Low(TTablePlace) to High(TTablePlace) do
        if Xml.Attr('type') = TablePlaceNames[Place] then
        begin
          var At := StrToIntDef(Xml.Attr('dxfId'), -1);
          if (At >= 0) and (At <= High(Looks)) then
            Style[Place] := Looks[At];
          Style[Place].Size := Max(1, StrToIntDef(Xml.Attr('size'), 1));
          Style[Place].IsThere := True;
        end;
    end
    else if Last < 0 then
      Continue
    else if Xml.NameIs('font') or Xml.NameIs('fill') or Xml.NameIs('border') then
    begin
      IsInFont := Xml.NameIs('font');
      IsInFill := Xml.NameIs('fill');
    end
    else if IsInFont then
    begin
      if Xml.NameIs('b') then
        Looks[Last].Bold := SwitchOf(Xml)
      else if Xml.NameIs('i') then
        Looks[Last].Italic := SwitchOf(Xml)
      else if Xml.NameIs('strike') then
        Looks[Last].Strike := SwitchOf(Xml)
      else if Xml.NameIs('u') then
        Looks[Last].Underline := if Xml.Attr('val') = 'none' then lsOff else lsOn
      else if Xml.NameIs('color') then
        Looks[Last].FontColor := ReadColor(Xml, NoColor);
    end
    else if IsInFill then
    begin
      { here the color behind the pattern is that of a plain fill }
      if Xml.NameIs('patternFill') and (Xml.Attr('patternType') = 'none') then
        Xml.Skip
      else if Xml.NameIs('bgColor') then
        Looks[Last].Fill := ReadColor(Xml, NoColor)
      else if Xml.NameIs('fgColor') and (Looks[Last].Fill = NoColor) and (Xml.Attr('auto') = '') then
        Looks[Last].Fill := ReadColor(Xml, NoColor)
      else if Xml.NameIs('color') and (Looks[Last].Fill = NoColor) then
        Looks[Last].Fill := ReadColor(Xml, NoColor);
    end
    else if Xml.NameIs('color') then
    begin
      if Looks[Last].Lines[Line].Style <> slNone then
        Looks[Last].Lines[Line].Color := ReadColor(Xml, 0);
    end
    else
      for var Each := Low(TLookLine) to High(TLookLine) do
        if Xml.NameIs(Lines[Each]) or ((Each = llLeft) and Xml.NameIs('start')) or ((Each = llRight) and Xml.NameIs('end')) then
        begin
          Line := Each;
          Looks[Last].Lines[Each].Style := BorderOf(Xml.Attr('style'));
          Looks[Last].Lines[Each].Color := if Looks[Last].Lines[Each].Style = slNone then NoColor else 0;
        end;
  end;
end;

{ as a formula is shown: without _xlfn. before the functions that are known here }
function TXlsxReader.KnownFormula(const AText: string): string;
begin
  Result := AText;
  if Pos('_xl', AText) = 0 then
    Exit;
  Result := '';
  var Done := 1;
  for var Token in FormulaTokens(AText) do
    if (Token.Kind = tkIdentifier) and Token.Text.StartsWith('_XLFN.') then
    begin
      var Name := Copy(Token.Text, 7, MaxInt);
      if FindSheetFunction(Name) = nil then
        Exit(AText);
      Result := Result + Copy(AText, Done, Token.Start - Done) + Name;
      Done := Token.Start + Token.Size;
    end;
  Result := Result + Copy(AText, Done, MaxInt);
end;

function TXlsxReader.WholeXml(AXml: TXmlReader): string;
begin
  { the names that were given inside of it, and how deep }
  var Given: TArray<TPair<Integer, string>> := nil;
  var IsKnown: TFunc<string, Boolean> :=
    function(APrefix: string): Boolean
    begin
      Result := (APrefix = '') or (APrefix = 'xml:') or (APrefix = 'xmlns:');
      for var I := 0 to High(Given) do
        Result := Result or (Given[I].Value = APrefix);
    end;
  var Whole := autofree TStringBuilder.Create;
  { a program may give the names of the file itself a prefix; here they have none }
  var Usual := AXml.Prefix;
  var Depth := AXml.Depth;
  { an extension that has lost something is no longer one }
  var ExtensionDepth := 0;
  var ExtensionStart := 0;
  var IsBroken := False;
  repeat
    case AXml.Token of
      xtStart:
        begin
          while (Given <> nil) and (Given[High(Given)].Key >= AXml.Depth) do
            SetLength(Given, High(Given));
          { a way of saying it for other programs, and one that everybody understands }
          if AXml.NameIs('AlternateContent') or AXml.NameIs('Fallback') then
            Continue;
          if AXml.NameIs('Choice') then
          begin
            AXml.Skip;
            Continue;
          end;
          if AXml.NameIs('ext') and (ExtensionDepth = 0) then
          begin
            ExtensionDepth := AXml.Depth;
            ExtensionStart := Whole.Length;
            IsBroken := False;
          end;
          var Attributes: TArray<TPair<string, string>> := nil;
          var Quote := #0;
          var Name := '';
          var Value := '';
          for var Letter in AXml.AttrSource do
            if Quote <> #0 then
            begin
              Value := Value + Letter;
              if Letter <> Quote then
                Continue;
              Quote := #0;
              Attributes := Attributes + [TPair<string, string>.Create(Name, Value)];
              if Name.StartsWith('xmlns:') then
                Given := Given + [TPair<Integer, string>.Create(AXml.Depth, Copy(Name, 7, MaxInt) + ':')];
              Name := '';
            end
            else if (Letter = '"') or (Letter = '''') then
            begin
              Quote := Letter;
              Value := Letter;
            end
            else if (Letter > ' ') and (Letter <> '=') then
              Name := Name + Letter;
          var Prefix := if AXml.Prefix = Usual then '' else AXml.Prefix;
          if not IsKnown(Prefix) then
          begin
            IsBroken := True;
            AXml.Skip;
            Continue;
          end;
          Whole.Append('<').Append(Prefix).Append(AXml.LocalName);
          for var Attribute in Attributes do
            if IsKnown(Copy(Attribute.Key, 1, Pos(':', Attribute.Key))) and not Attribute.Key.EndsWith(':Ignorable') then
              Whole.Append(' ').Append(Attribute.Key).Append('=').Append(Attribute.Value);
          Whole.Append(if AXml.SelfClosing then '/>' else '>');
          { its end comes once more }
          if AXml.SelfClosing then
            AXml.Next;
        end;
      xtEnd:
        if not AXml.NameIs('AlternateContent') and not AXml.NameIs('Fallback') then
          Whole.Append('</').Append(if AXml.Prefix = Usual then '' else AXml.Prefix).Append(AXml.LocalName).Append('>');
    else
      Whole.Append(TEncoding.UTF8.GetString(AXml.Data, AXml.TokenStart, AXml.TokenEnd - AXml.TokenStart));
    end;
    if (ExtensionDepth > 0) and (AXml.Token = xtEnd) and (AXml.Depth = ExtensionDepth) then
    begin
      if IsBroken then
        Whole.Length := ExtensionStart;
      ExtensionDepth := 0;
    end;
  until ((AXml.Token = xtEnd) and (AXml.Depth = Depth)) or (AXml.Next = xtEof);
  Result := Whole.ToString;
end;

function TXlsxReader.KeepNamedStyle(const AName: string): Boolean;
begin
  for var Named in FBook.NamedStyles do
    if Named.Name = AName then
      Exit(True);
  for var Named in FNamed do
    if Named.Name = AName then
    begin
      var Kept := Named;
      Kept.Style := FBook.StyleIndex(FNamedLooks[Named.Style]);
      FBook.NamedStyles := FBook.NamedStyles + [Kept];
      Exit(True);
    end;
  Result := False;
end;

function TXlsxReader.KeptStyleNames(AXml: TXmlReader): string;
begin
  Result := '';
  for var Name in ['headerRowCellStyle', 'dataCellStyle', 'totalsRowCellStyle'] do
    if (AXml.Attr(Name) <> '') and KeepNamedStyle(AXml.Attr(Name)) then
      Result := Result + KeptAttributes(AXml, [Name]);
end;

procedure TXlsxReader.ReadTables(ASheet: TSheet; const APart: string);
begin
  var Layout := Default(TSheetLayout);
  var Parts := autofree FFile.ReadRels(APart);
  var Keys := Parts.Keys.ToArray;
  TArray.Sort<string>(Keys);
  for var Key in Keys do
  begin
    var Data: TBytes;
    if not Parts[Key].Value.EndsWith('/table') or not FFile.TryReadPart(Parts[Key].Key, Data) then
      Continue;
    var Table := Default(TSheetTable);
    var Xml := autofree TXmlReader.Create(Data);
    while Xml.Next <> xtEof do
    begin
      if Xml.Token <> xtStart then
        Continue;
      if Xml.NameIs('table') then
      begin
        Table.Name := XmlDecodeOoxml(Xml.Attr('displayName'));
        Table.FileName := XmlDecodeOoxml(Xml.Attr('name'));
        if not TryArea(Xml.Attr('ref'), Table.Area) then
          Break;
        Table.HasHeader := Xml.Attr('headerRowCount') <> '0';
        Table.HasTotals := StrToIntDef(Xml.Attr('totalsRowCount'), 0) > 0;
        Table.Attributes := KeptAttributes(Xml, ['totalsRowShown', 'published', 'comment']);
        if FBook.FileStyles <> '' then
          Table.Attributes := Table.Attributes + KeptAttributes(Xml, ['headerRowDxfId', 'dataDxfId', 'totalsRowDxfId',
            'headerRowBorderDxfId', 'tableBorderDxfId', 'totalsRowBorderDxfId']);
        Table.Attributes := Table.Attributes + KeptStyleNames(Xml);
        { it goes on without what it was filled from }
        if (Xml.Attr('tableType') <> '') and (Xml.Attr('tableType') <> 'worksheet') then
          Lose('queryTable');
      end
      else if Xml.NameIs('autoFilter') then
      begin
        Table.HasFilter := True;
        if not Xml.SelfClosing then
        begin
          var Whole := WholeXml(Xml);
          Table.FilterXml := Copy(Whole, Pos('>', Whole) + 1, Whole.LastIndexOf('<') - Pos('>', Whole));
        end;
      end
      else if Xml.NameIs('sortState') then
        Table.SortXml := WholeXml(Xml)
      else if Xml.NameIs('tableStyleInfo') then
        Table.StyleXml := WholeXml(Xml)
      else if Xml.NameIs('extLst') then
      begin
        Table.ExtensionXml := WholeXml(Xml);
        { only what is about the table and speaks of no cells }
        if Pos(' altText', Table.ExtensionXml) = 0 then
        begin
          if Table.ExtensionXml <> '<extLst></extLst>' then
            Lose('extension');
          Table.ExtensionXml := '';
        end;
      end
      else if Xml.NameIs('tableColumn') then
      begin
        var Column := Default(TSheetTableColumn);
        Column.Name := XmlDecodeOoxml(Xml.Attr('name'));
        if FBook.FileStyles <> '' then
          Column.Attributes := KeptAttributes(Xml, ['headerRowDxfId', 'dataDxfId', 'totalsRowDxfId']);
        Column.Attributes := Column.Attributes + KeptStyleNames(Xml);
        Table.Columns := Table.Columns + [Column];
      end
      else if Xml.NameIs('calculatedColumnFormula') and (Table.Columns <> nil) then
      begin
        Table.Columns[High(Table.Columns)].IsArray := IsOn(Xml, 'array', False);
        Table.Columns[High(Table.Columns)].Formula := KnownFormula(Xml.ElementText);
      end;
    end;
    if (Table.Name = '') or (Length(Table.Columns) <> Table.Area.ColCount) then
    begin
      Lose('tableParts');
      Continue;
    end;
    { its columns speak of it by name }
    for var I := 0 to High(Table.Columns) do
      if Pos('[', Table.Columns[I].Formula) > 0 then
        Table.Columns[I].Formula := MapTables(Table.Columns[I].Formula,
          procedure(var AReference: TTableReference)
          begin
            if AReference.TableName = '' then
              AReference.TableName := Table.Name;
          end);
    Layout.Tables := Layout.Tables + [Table];
  end;
  if Layout.Tables <> nil then
    FBook.LoadLayout(ASheet, Layout);
end;

function DayOfIso(const AText: string): Double;
begin
  var Moment: TDateTime;
  Result := if TryISO8601ToDate(AText, Moment) then Moment else 0;
end;

procedure TXlsxReader.ReadSheet(ASheet: TSheet; const APart: string);
type
  TSharedFormula = record
    Text: string;
    Row: Integer;
    Col: Integer;
  end;
begin
  var Data: TBytes;
  if not FFile.TryReadPart(APart, Data) then
    Exit;
  ASheet.DefaultColWidth := XlsxDefaultColumnPixels(FDigitWidth);
  var Xml := autofree TXmlReader.Create(Data);
  var Shared := autofree TDictionary<string, TSharedFormula>.Create;
  var Layout := Default(TSheetLayout);
  Layout.Tables := ASheet.Layout.Tables;
  var Row := -1;
  var Col := -1;
  while Xml.Next <> xtEof do
  begin
    if Xml.Token <> xtStart then
      Continue;
    if Xml.NameIs('row') then
    begin
      Row := StrToIntDef(Xml.Attr('r'), Row + 2) - 1;
      Col := -1;
      if (Row < 0) or (Row >= SheetRowLimit) then
      begin
        Xml.Skip;
        Continue;
      end;
      var Height: Double;
      var HasHeight := TryPlainNumber(Xml.Attr('ht'), Height);
      var IsHidden := IsOn(Xml, 'hidden', False);
      var HasStyle := IsOn(Xml, 'customFormat', False);
      if HasHeight or IsHidden or HasStyle then
      begin
        if Length(Layout.Rows) <= Row then
          SetLength(Layout.Rows, Max(Row + 1, Min(SheetRowLimit, Length(Layout.Rows) * 3 div 2)));
        if HasHeight and IsOn(Xml, 'customHeight', False) then
          Layout.Rows[Row].Size := Round(Height * 96 / 72)
        else if HasHeight then
          Layout.Rows[Row].Seen := Round(Height * 96 / 72);
        Layout.Rows[Row].IsHidden := IsHidden or (HasHeight and (Height = 0));
        if HasStyle then
          Layout.Rows[Row].Style := FStyles[EnsureRange(StrToIntDef(Xml.Attr('s'), 0), 0, High(FStyles))];
      end;
    end
    else if Xml.NameIs('c') then
    begin
      var Place := Xml.Attr('r');
      var Area: TSheetArea;
      if (Place <> '') and TryArea(Place, Area) then
        Col := Area.Left
      else
        Inc(Col);
      var Kind := Xml.Attr('t');
      var State := Default(TCellState);
      State.IsThere := True;
      State.Style := FStyles[EnsureRange(StrToIntDef(Xml.Attr('s'), 0), 0, High(FStyles))];
      var Value := '';
      var HasValue := False;
      var Depth := Xml.Depth;
      var IsData := False;
      if not Xml.SelfClosing then
        while (Xml.Next <> xtEof) and not ((Xml.Token = xtEnd) and (Xml.Depth = Depth)) do
        begin
          if Xml.Token <> xtStart then
            Continue;
          if Xml.NameIs('v') then
          begin
            Value := Xml.ElementText;
            HasValue := True;
          end
          else if Xml.NameIs('is') then
          begin
            { rich text: its parts, without what is read aloud }
            var Inner := Xml.Depth;
            while (Xml.Next <> xtEof) and not ((Xml.Token = xtEnd) and (Xml.Depth = Inner)) do
              if Xml.Token = xtStart then
                if Xml.NameIs('rPh') then
                  Xml.Skip
                else if Xml.NameIs('t') then
                  Value := Value + XmlDecodeOoxml(Xml.ElementText);
            HasValue := True;
          end
          else if Xml.NameIs('f') then
          begin
            var Sort := Xml.Attr('t');
            var Group := Xml.Attr('si');
            var Over := Xml.Attr('ref');
            var Text := Xml.ElementText;
            if Sort = 'dataTable' then
            begin
              Lose('dataTable');
              IsData := True;
            end
            else if (Sort = 'shared') and (Text = '') then
            begin
              var Master: TSharedFormula;
              if Shared.TryGetValue(Group, Master) then
                Text := CopiedFormula(Master.Text, Row - Master.Row, Col - Master.Col);
            end
            else if Sort = 'shared' then
            begin
              var Master: TSharedFormula;
              Master.Text := Text;
              Master.Row := Row;
              Master.Col := Col;
              Shared.AddOrSetValue(Group, Master);
            end
            else if Sort = 'array' then
            begin
              var All: TSheetArea;
              if TryArea(Over, All) then
              begin
                State.ArrayRows := All.RowCount;
                State.ArrayCols := All.ColCount;
              end;
            end;
            if not IsData and (Text <> '') then
            begin
              State.HasFormula := True;
              State.Formula := KnownFormula(Text);
            end;
          end
          else
            Xml.Skip;
        end;
      if HasValue then
        case Kind of
          's': State.Value := TSheetValue.OfText(FFile.SharedString(StrToInt64Def(Value, -1)));
          'str': State.Value := TSheetValue.OfText(XmlDecodeOoxml(Value));
          'inlineStr': State.Value := TSheetValue.OfText(Value);
          'b': State.Value := TSheetValue.OfBoolean((Value = '1') or SameText(Value, 'true'));
          'e': State.Value := TSheetValue.OfError(Value);
          'd': State.Value := TSheetValue.OfNumber(DayOfIso(Value));
        else
          var Number: Double;
          if TryPlainNumber(Value, Number) then
          begin
            { a file of an old Mac counts its days from 1904 }
            if FFile.Date1904 and IsDateFormat(FBook.StyleAt(State.Style).NumberFormat) then
              Number := Number + 1462;
            State.Value := TSheetValue.OfNumber(Number);
          end;
        end;
      if (Row >= 0) and (Col < SheetColLimit) and (State.HasFormula or not State.Value.IsEmpty or (State.Style <> 0)) then
        FBook.LoadCell(ASheet, Row, Col, State);
    end
    else if Xml.NameIs('sheetFormatPr') then
    begin
      var Size: Double;
      if TryPlainNumber(Xml.Attr('defaultRowHeight'), Size) and (Size > 0) then
        ASheet.DefaultRowHeight := if (FRowPixels > 0) and not IsOn(Xml, 'customHeight', False) then FRowPixels
          else Round(Size * 96 / 72);
      if TryPlainNumber(Xml.Attr('defaultColWidth'), Size) and (Size > 0) then
        ASheet.DefaultColWidth := XlsxWidthToPixels(Size, FDigitWidth)
      else
        ASheet.DefaultColWidth := XlsxDefaultColumnPixels(FDigitWidth, StrToIntDef(Xml.Attr('baseColWidth'), 8));
    end
    else if Xml.NameIs('col') then
    begin
      var First := EnsureRange(StrToIntDef(Xml.Attr('min'), 1) - 1, 0, SheetColLimit - 1);
      var Last := EnsureRange(StrToIntDef(Xml.Attr('max'), 1) - 1, First, SheetColLimit - 1);
      if Length(Layout.Columns) <= Last then
        SetLength(Layout.Columns, Last + 1);
      var Width: Double;
      var HasWidth := TryPlainNumber(Xml.Attr('width'), Width);
      for var I := First to Last do
      begin
        if HasWidth then
          Layout.Columns[I].Size := XlsxWidthToPixels(Width, FDigitWidth);
        Layout.Columns[I].IsHidden := IsOn(Xml, 'hidden', False) or (HasWidth and (Width = 0));
        Layout.Columns[I].Style := FStyles[EnsureRange(StrToIntDef(Xml.Attr('style'), 0), 0, High(FStyles))];
      end;
    end
    else if Xml.NameIs('mergeCell') then
    begin
      var Area: TSheetArea;
      if TryArea(Xml.Attr('ref'), Area) then
        Layout.Merges := Layout.Merges + [Area];
    end
    else if Xml.NameIs('autoFilter') then
    begin
      Layout.HasFilter := TryArea(Xml.Attr('ref'), Layout.FilterArea);
      var Whole := WholeXml(Xml);
      if Layout.HasFilter and (Pos('>', Whole) < Whole.LastIndexOf('<')) then
      begin
        Whole := Copy(Whole, Pos('>', Whole) + 1, Whole.LastIndexOf('<') - Pos('>', Whole));
        var First := Pos('<sortState', Whole);
        if First > 0 then
        begin
          var Next := Pos('</sortState>', Whole);
          Next := if Next > 0 then Next + Length('</sortState>') else Pos('>', Whole, First) + 1;
          Layout.SortXml := Copy(Whole, First, Next - First);
          Delete(Whole, First, Next - First);
        end;
        Layout.FilterXml := Whole;
      end;
    end
    else if Xml.NameIs('extLst') then
      LoseExtensions(WholeXml(Xml))
    else if Xml.NameIs('sheetView') then
      Layout.HidesGrid := not IsOn(Xml, 'showGridLines', True)
    else if Xml.NameIs('pane') then
    begin
      if Xml.Attr('state').StartsWith('frozen') then
      begin
        Layout.FrozenRows := StrToIntDef(Xml.Attr('ySplit'), 0);
        Layout.FrozenCols := StrToIntDef(Xml.Attr('xSplit'), 0);
      end;
    end
    else if Xml.NameIs('tabColor') then
      ASheet.TabColor := ReadColor(Xml, NoColor)
    else if Xml.NameIs('printOptions') or Xml.NameIs('pageMargins') or Xml.NameIs('headerFooter') then
    begin
      ASheet.PageXml := ASheet.PageXml + WholeXml(Xml);
    end
    else if Xml.NameIs('pageSetup') then
    begin
      { without the printer's own settings, which are another part of the file }
      var Page := '<pageSetup';
      for var Name in ['paperSize', 'scale', 'fitToWidth', 'fitToHeight', 'orientation'] do
        if Xml.Attr(Name) <> '' then
          Page := Page + ' ' + Name + '="' + XmlEscape(Xml.Attr(Name), True) + '"';
      ASheet.PageXml := ASheet.PageXml + Page + '/>';
    end
    else
      for var Name in ['conditionalFormatting', 'dataValidations', 'hyperlinks', 'drawing', 'legacyDrawing',
        'sheetProtection', 'oleObjects', 'controls'] do
        if Xml.NameIs(Name) then
        begin
          Lose(Name);
          Xml.Skip;
          Break;
        end;
  end;
  FBook.LoadLayout(ASheet, Layout);
end;

procedure TXlsxReader.Read;
begin
  ReadTheme;
  ReadStyles;
  var UsualFont := XlsxDefaultFont(FFile);
  FDigitWidth := XlsxDigitWidth(UsualFont);
  FRowPixels := XlsxRowPixels(UsualFont);
  var Plain := FBook.StyleAt(FStyles[0]);
  if FRowPixels > 0 then
    FRowPixels := Max(FRowPixels, XlsxRowPixels(TXlsxFont.Create(Plain.FontName, Plain.FontSize)));
  var Sheets: TArray<TSheet> := nil;
  for var I := 0 to FFile.SheetCount - 1 do
    if FFile.Sheet(I).IsWorksheet then
      Sheets := Sheets + [FBook.AddSheet(FFile.Sheet(I).Name)]
    else
    begin
      Lose('chartsheet');
      Sheets := Sheets + [nil];
    end;
  if FBook.SheetCount = 0 then
    FBook.AddSheet;

  { names, and the sheet that was in front }
  var Data: TBytes;
  if FFile.TryReadPart(FFile.WorkbookPart, Data) then
  begin
    var Xml := autofree TXmlReader.Create(Data);
    while Xml.Next <> xtEof do
      if Xml.Token = xtStart then
        if Xml.NameIs('calcPr') then
        begin
          FNeedsAll := IsOn(Xml, 'fullCalcOnLoad', False);
          FBook.IsIterating := IsOn(Xml, 'iterate', False);
          FBook.MaxIterations := EnsureRange(StrToIntDef(Xml.Attr('iterateCount'), 100), 1, 32767);
          var Change: Double;
          if TryPlainNumber(Xml.Attr('iterateDelta'), Change) then
            FBook.MaxChange := Abs(Change);
        end
        else if Xml.NameIs('workbookView') then
        begin
          var At := StrToIntDef(Xml.Attr('activeTab'), 0);
          if (At < Length(Sheets)) and (Sheets[At] <> nil) then
            FBook.ActiveAt := FBook.IndexOf(Sheets[At]);
        end
        else if Xml.NameIs('definedName') then
        begin
          var Name := Xml.Attr('name');
          var IsHidden := IsOn(Xml, 'hidden', False);
          var At := StrToIntDef(Xml.Attr('localSheetId'), -1);
          var Text := Xml.ElementText;
          if (At < Length(Sheets)) and not ((At >= 0) and (Sheets[At] = nil)) and not Name.StartsWith('_xlnm._FilterDatabase') then
            FBook.SetName(Name, Text, if At >= 0 then Sheets[At] else nil, IsHidden);
        end;
  end;
  { a formula may speak of the table of a later sheet }
  for var I := 0 to High(Sheets) do
    if Sheets[I] <> nil then
      ReadTables(Sheets[I], FFile.Sheet(I).Part);
  for var I := 0 to High(Sheets) do
    if Sheets[I] <> nil then
      ReadSheet(Sheets[I], FFile.Sheet(I).Part);
  for var Name in FFile.PartNames do
    if Name.EndsWith('vbaProject.bin') then
      Lose('macros')
    else if Name.StartsWith('xl/charts/chart') then
      Lose('chart')
    else if Name.StartsWith('xl/media/') then
      Lose('picture')
    else if Name.StartsWith('xl/comments') then
      Lose('comments')
    else if Name.StartsWith('xl/pivotTables/') then
      Lose('pivotTable')
    else if Name.StartsWith('xl/slicers/') then
      Lose('slicer')
    else if Name.StartsWith('xl/timelines/') then
      Lose('timeline')
    else if Name = 'xl/connections.xml' then
      Lose('connection')
    else if SameText(Name, 'xl/xmlMaps.xml') then
      Lose('xmlMap');
  if FLosses.Contains('chart') or FLosses.Contains('picture') then
    FLosses.Remove('drawing');
  FBook.Losses := FLosses.ToArray;
  FBook.LossesOf := ExpandFileName(FFileName);
end;

procedure LoadXlsx(ABook: TSheetBook; const AFileName: string);
begin
  { a file that cannot be read leaves the workbook as it was }
  var Reader := autofree TXlsxReader.Create(ABook, AFileName);
  ABook.Clear;
  ABook.BeginLoad;
  try
    Reader.Read;
  finally
    if ABook.SheetCount = 0 then
      ABook.AddSheet;
    ABook.EndLoad(Reader.NeedsAll);
  end;
end;

{ ---- writing ---- }

constructor TXlsxWriter.Create(ABook: TSheetBook);
begin
  inherited Create;
  FBook := ABook;
  FShared := TDictionary<string, Integer>.Create;
  FTexts := TList<string>.Create;
end;

destructor TXlsxWriter.Destroy;
begin
  FTexts.Free;
  FShared.Free;
  inherited Destroy;
end;

function TXlsxWriter.SharedAt(const AText: string): Integer;
begin
  Inc(FTextCount);
  if not FShared.TryGetValue(AText, Result) then
  begin
    Result := FTexts.Add(AText);
    FShared.Add(AText, Result);
  end;
end;

function ColorXml(const AName: string; AColor: Integer): string;
begin
  Result := '<' + AName + ' rgb="FF' + IntToHex(AColor, 6) + '"/>';
end;

function TXlsxWriter.StylesXml: string;
var
  Fonts, Fills, Borders, Formats: TList<string>;

  function At(AList: TList<string>; const AXml: string): Integer;
  begin
    Result := AList.IndexOf(AXml);
    if Result < 0 then
      Result := AList.Add(AXml);
  end;

  function Group(const AName: string; AList: TList<string>): string;
  begin
    Result := '<' + AName + ' count="' + IntToStr(AList.Count) + '">' + string.Join('', AList.ToArray) + '</' + AName + '>';
  end;

  { the place of its named style, and what it has apart from that }
  function OwnParts(const AStyle: TSheetStyle): string;
  begin
    Result := ' xfId="0" applyNumberFormat="1" applyFont="1" applyFill="1" applyBorder="1" applyAlignment="1"';
    if AStyle.Named = '' then
      Exit;
    var Place := 0;
    for var Named in FBook.NamedStyles do
    begin
      if Pos(' builtinId="0"', Named.Attributes) > 0 then
        Continue;
      Inc(Place);
      if Named.Name <> AStyle.Named then
        Continue;
      var Look := FBook.StyleAt(Named.Style);
      Result := ' xfId="' + IntToStr(Place) + '"';
      if AStyle.NumberFormat <> Look.NumberFormat then
        Result := Result + ' applyNumberFormat="1"';
      if (AStyle.FontName <> Look.FontName) or (AStyle.FontScheme <> Look.FontScheme) or (AStyle.FontSize <> Look.FontSize) or
        (AStyle.Bold <> Look.Bold) or (AStyle.Italic <> Look.Italic) or (AStyle.Underline <> Look.Underline) or
        (AStyle.Strike <> Look.Strike) or (AStyle.FontColor <> Look.FontColor) then
        Result := Result + ' applyFont="1"';
      if AStyle.Fill <> Look.Fill then
        Result := Result + ' applyFill="1"';
      for var Side := Low(TSheetSide) to High(TSheetSide) do
        if (AStyle.Borders[Side].Style <> Look.Borders[Side].Style) or
          ((AStyle.Borders[Side].Style <> slNone) and (AStyle.Borders[Side].Color <> Look.Borders[Side].Color)) then
        begin
          Result := Result + ' applyBorder="1"';
          Break;
        end;
      if (AStyle.HAlign <> Look.HAlign) or (AStyle.VAlign <> Look.VAlign) or (AStyle.Wrap <> Look.Wrap) or (AStyle.Indent <> Look.Indent) then
        Result := Result + ' applyAlignment="1"';
      Exit;
    end;
  end;

begin
  Fonts := autofree TList<string>.Create;
  Fills := autofree TList<string>.Create;
  Borders := autofree TList<string>.Create;
  Formats := autofree TList<string>.Create;
  Fills.Add('<fill><patternFill patternType="none"/></fill>');
  Fills.Add('<fill><patternFill patternType="gray125"/></fill>');
  var Cells := autofree TStringBuilder.Create;
  var Looks: TArray<string>;
  SetLength(Looks, FBook.StyleCount);
  for var I := 0 to FBook.StyleCount - 1 do
  begin
    var Style := FBook.StyleAt(I);
    var Font := '<font>' + (if Style.Bold then '<b/>' else '') + (if Style.Italic then '<i/>' else '') +
      (if Style.Strike then '<strike/>' else '') + (if Style.Underline then '<u/>' else '') + '<sz val="' + PlainNumber(Style.FontSize) + '"/>' +
      (if Style.FontColor = NoColor then '' else ColorXml('color', Style.FontColor)) + '<name val="' +
      XmlEscape(Style.FontName, True) + '"/>' + (if FBook.HasThemeFont(Style) then '<scheme val="' + Style.FontScheme + '"/>' else '') +
      '</font>';
    var Fill := if Style.Fill = NoColor then Fills[0] else
      '<fill><patternFill patternType="solid">' + ColorXml('fgColor', Style.Fill) + '<bgColor indexed="64"/></patternFill></fill>';
    var Border := '<border>';
    for var Side in FileSides do
      if Style.Borders[Side].Style = slNone then
        Border := Border + '<' + SideNames[Side] + '/>'
      else
        Border := Border + '<' + SideNames[Side] + ' style="' + BorderNames[Style.Borders[Side].Style] + '">' +
          ColorXml('color', Max(0, Style.Borders[Side].Color)) + '</' + SideNames[Side] + '>';
    Border := Border + '<diagonal/></border>';
    var Format := BuiltInFormatId(Style.NumberFormat);
    if Format < 0 then
      Format := 164 + At(Formats, Style.NumberFormat);
    var Start := Cells.Length;
    Cells.Append('<xf numFmtId="' + IntToStr(Format) + '" fontId="' + IntToStr(At(Fonts, Font)) + '" fillId="' + IntToStr(At(Fills, Fill)) +
      '" borderId="' + IntToStr(At(Borders, Border)) +
      '"' + OwnParts(Style) + '><alignment');
    case Style.HAlign of
      haLeft: Cells.Append(' horizontal="left"');
      haCenter: Cells.Append(' horizontal="center"');
      haRight: Cells.Append(' horizontal="right"');
      haJustify: Cells.Append(' horizontal="justify"');
    end;
    case Style.VAlign of
      vaTop: Cells.Append(' vertical="top"');
      vaMiddle: Cells.Append(' vertical="center"');
    end;
    if Style.Wrap then
      Cells.Append(' wrapText="1"');
    if Style.Indent > 0 then
      Cells.Append(' indent="' + IntToStr(Style.Indent) + '"');
    Cells.Append('/></xf>');
    Looks[I] := StringReplace(Cells.ToString(Start, Cells.Length - Start), OwnParts(Style), #1, []);
  end;
  { the named styles the cells and tables speak of }
  var NamedLooks := '';
  var NamedStyles := '';
  var HasNormal := False;
  var NamedCount := 1;
  for var I := 0 to High(FBook.NamedStyles) do
  begin
    var Named := FBook.NamedStyles[I];
    var IsNormal := Pos(' builtinId="0"', Named.Attributes) > 0;
    HasNormal := HasNormal or IsNormal;
    if not IsNormal then
    begin
      NamedLooks := NamedLooks + StringReplace(Looks[Named.Style], #1, Named.Applies, []);
      Inc(NamedCount);
    end;
    NamedStyles := NamedStyles + '<cellStyle name="' + XmlEscape(Named.Name, True) + '" xfId="' + IntToStr(if IsNormal then 0 else NamedCount - 1) + '"' +
      Named.Attributes + '/>';
  end;
  Result := '<styleSheet xmlns="' + Main + '">';
  if Formats.Count > 0 then
  begin
    Result := Result + '<numFmts count="' + IntToStr(Formats.Count) + '">';
    for var I := 0 to Formats.Count - 1 do
      Result := Result + '<numFmt numFmtId="' + IntToStr(164 + I) + '" formatCode="' + XmlEscape(Formats[I], True) + '"/>';
    Result := Result + '</numFmts>';
  end;
  Result := Result + Group('fonts', Fonts) + Group('fills', Fills) + Group('borders', Borders) +
    '<cellStyleXfs count="' + IntToStr(NamedCount) +
    '"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"><alignment vertical="center"/></xf>' + NamedLooks + '</cellStyleXfs><cellXfs count="' +
    IntToStr(FBook.StyleCount) + '">' + Cells.ToString +
    '</cellXfs><cellStyles count="' + IntToStr(Length(FBook.NamedStyles) + Ord(not HasNormal)) + '">' +
    (if HasNormal then '' else '<cellStyle name="Normal" xfId="0" builtinId="0"/>') + NamedStyles + '</cellStyles>' + FBook.FileStyles + '</styleSheet>';
end;

function TXlsxWriter.FileFormula(const AText: string): string;
begin
  Result := '';
  var Done := 1;
  var Tokens := FormulaTokens(AText);
  for var I := 0 to High(Tokens) - 1 do
    if Tokens[I].Kind = tkTable then
    begin
      Result := Result + Copy(AText, Done, Tokens[I].Start - Done) + Tokens[I].Table.AsText(True);
      Done := Tokens[I].Start + Tokens[I].Size;
    end
    else if (Tokens[I].Kind = tkIdentifier) and (Tokens[I + 1].Kind <> tkOpen) then
    begin
      { a file has brackets behind the name of a table }
      var Home: TSheet;
      var Table: TSheetTable;
      if FBook.FindTable(Tokens[I].Text, Home, Table) and (FBook.FindNameTree(Tokens[I].Text, nil) = nil) then
      begin
        Result := Result + Copy(AText, Done, Tokens[I].Start - Done) + Table.Name + '[]';
        Done := Tokens[I].Start + Tokens[I].Size;
      end;
    end
    else if Tokens[I].Kind = tkIdentifier then
    begin
      var Info := FindSheetFunction(Tokens[I].Text);
      if (Info = nil) or not Info^.IsLater then
        Continue;
      Result := Result + Copy(AText, Done, Tokens[I].Start - Done) + '_xlfn.';
      Done := Tokens[I].Start;
    end;
  Result := XmlEscape(Result + Copy(AText, Done, MaxInt));
end;

function TXlsxWriter.TableXml(ASheet: TSheet; const ATable: TSheetTable; ANumber: Integer): string;
const
  Totals: array[0..7] of string = ('101 average', '102 countNums', '103 count', '104 max', '105 min', '107 stdDev', '109 sum', '110 var');
begin
  var Number := IntToStr(ANumber);
  var Name := XmlEscape(ATable.Name, True);
  Result := '<table xmlns="' + Main + '" id="' + Number + '" name="' + (if ATable.FileName = '' then Name else XmlEscape(ATable.FileName, True)) + '" displayName="' + Name + '" ref="' + ATable.Area.Address + '"' +
    (if ATable.HasHeader then '' else ' headerRowCount="0"') + (if ATable.HasTotals then ' totalsRowCount="1"' else '') +
    ATable.Attributes + '>';
  if ATable.HasFilter and ATable.HasHeader then
  begin
    var Area := ATable.Area;
    Area.Bottom := ATable.DataArea.Bottom;
    Result := Result + '<autoFilter ref="' + Area.Address + '"' + (if ATable.FilterXml = '' then '/>' else '>' + ATable.FilterXml + '</autoFilter>');
  end;
  Result := Result + ATable.SortXml + '<tableColumns count="' + IntToStr(Length(ATable.Columns)) + '">';
  for var I := 0 to High(ATable.Columns) do
  begin
    var Column := ATable.Columns[I];
    var Inner := '';
    if Column.Formula <> '' then
      Inner := '<calculatedColumnFormula' + (if Column.IsArray then ' array="1"' else '') + '>' + FileFormula(Column.Formula) +
        '</calculatedColumnFormula>';
    Result := Result + '<tableColumn id="' + IntToStr(I + 1) + '" name="' + StringReplace(XmlEscape(Column.Name, True), #10, '_x000a_',
      [rfReplaceAll]) + '"';
    { the totals are what their cells are }
    if ATable.HasTotals then
    begin
      var Cell := ASheet.CellAt(ATable.Area.Bottom, ATable.Area.Left + I);
      if (Cell <> nil) and (Cell.Formula <> nil) then
      begin
        var Own := Default(TTableReference);
        Own.TableName := ATable.Name;
        Own.First := Column.Name;
        var Sort := '';
        for var Total in Totals do
          if SameText(Cell.Formula.Text, 'SUBTOTAL(' + Copy(Total, 1, 3) + ',' + Own.AsText + ')') then
            Sort := Copy(Total, 5, MaxInt);
        if Sort = '' then
          Inner := Inner + '<totalsRowFormula>' + FileFormula(Cell.Formula.Text) + '</totalsRowFormula>';
        Result := Result + ' totalsRowFunction="' + (if Sort = '' then 'custom' else Sort) + '"';
      end
      else if (Cell <> nil) and (Cell.Value.Kind = svText) then
        Result := Result + ' totalsRowLabel="' + XmlEscape(Cell.Value.Text, True) + '"';
    end;
    Result := Result + Column.Attributes + (if Inner = '' then '/>' else '>' + Inner + '</tableColumn>');
  end;
  Result := Result + '</tableColumns>' + ATable.StyleXml + ATable.ExtensionXml + '</table>';
end;

{ the sorting stands behind the columns and before the extensions }
function FilterWithSort(const AFilter, ASort: string): string;
begin
  var At := AFilter.LastIndexOf('</filterColumn>');
  At := if At >= 0 then At + Length('</filterColumn>') else 0;
  var Rest := Pos('<extLst', AFilter, At + 1);
  Result := if Rest = 0 then AFilter + ASort else Copy(AFilter, 1, Rest - 1) + ASort + Copy(AFilter, Rest, MaxInt);
end;

function TXlsxWriter.SheetXml(ASheet: TSheet; AAt: Integer): string;
begin
  var Xml := autofree TStringBuilder.Create;
  var Layout := ASheet.Layout;
  { style 0 is the first font of the file, so its usual one }
  var Usual := FBook.StyleAt(0);
  var DigitWidth := XlsxDigitWidth(TXlsxFont.Create(Usual.FontName, Usual.FontSize, Usual.Bold, Usual.Italic));
  Xml.Append('<worksheet xmlns="' + Main + '" xmlns:r="' + Relations + '">');
  if ASheet.TabColor <> NoColor then
    Xml.Append('<sheetPr>' + ColorXml('tabColor', ASheet.TabColor) + '</sheetPr>');
  Xml.Append('<dimension ref="' + ASheet.UsedArea.Address + '"/><sheetViews><sheetView' + (if Layout.HidesGrid then ' showGridLines="0"' else '') +
    (if AAt = FBook.ActiveAt then ' tabSelected="1"' else '') + ' workbookViewId="0">');
  if (Layout.FrozenRows > 0) or (Layout.FrozenCols > 0) then
    Xml.Append('<pane' + (if Layout.FrozenCols > 0 then ' xSplit="' + IntToStr(Layout.FrozenCols) + '"' else '') +
      (if Layout.FrozenRows > 0 then ' ySplit="' + IntToStr(Layout.FrozenRows) + '"' else '') + ' topLeftCell="' +
      CellName(Layout.FrozenRows, Layout.FrozenCols) + '" activePane="' + (if Layout.FrozenCols = 0 then 'bottomLeft'
      else (if Layout.FrozenRows = 0 then 'topRight' else 'bottomRight')) + '" state="frozen"/>');
  Xml.Append('</sheetView></sheetViews><sheetFormatPr defaultColWidth="' + PlainNumber(XlsxPixelsToWidth(ASheet.DefaultColWidth, DigitWidth)) + '" defaultRowHeight="' +
    PlainNumber(ASheet.DefaultRowHeight * 0.75) + '" customHeight="1"/>');

  { columns that look the same go together }
  var First := 0;
  var Cols := '';
  while First < Length(Layout.Columns) do
  begin
    var Line := Layout.Columns[First];
    var Last := First;
    while (Last < High(Layout.Columns)) and (Layout.Columns[Last + 1].Size = Line.Size) and
      (Layout.Columns[Last + 1].IsHidden = Line.IsHidden) and (Layout.Columns[Last + 1].Style = Line.Style) do
      Inc(Last);
    if (Line.Size > 0) or Line.IsHidden or (Line.Style <> 0) then
      Cols := Cols + '<col min="' + IntToStr(First + 1) + '" max="' + IntToStr(Last + 1) + '" width="' +
        PlainNumber(XlsxPixelsToWidth(if Line.Size > 0 then Line.Size else ASheet.DefaultColWidth, DigitWidth)) + '" customWidth="1"' +
        (if Line.IsHidden then ' hidden="1"' else '') + (if Line.Style <> 0 then ' style="' + IntToStr(Line.Style) + '"' else '') + '/>';
    First := Last + 1;
  end;
  if Cols <> '' then
    Xml.Append('<cols>' + Cols + '</cols>');

  Xml.Append('<sheetData>');
  for var I := 0 to Max(ASheet.UsedRows, Length(Layout.Rows)) - 1 do
  begin
    var Head := '';
    if I < Length(Layout.Rows) then
    begin
      if Layout.Rows[I].Size > 0 then
        Head := ' ht="' + PlainNumber(Layout.Rows[I].Size * 0.75) + '" customHeight="1"'
      else if Layout.Rows[I].Seen > 0 then
        Head := ' ht="' + PlainNumber(Layout.Rows[I].Seen * 0.75) + '"';
      if Layout.Rows[I].IsHidden then
        Head := Head + ' hidden="1"';
      if Layout.Rows[I].Style <> 0 then
        Head := Head + ' s="' + IntToStr(Layout.Rows[I].Style) + '" customFormat="1"';
    end;
    var IsOpen := Head <> '';
    if IsOpen then
      Xml.Append('<row r="' + IntToStr(I + 1) + '"' + Head + '>');
    for var J := 0 to ASheet.UsedCols - 1 do
    begin
      var Cell := ASheet.CellAt(I, J);
      if Cell = nil then
        Continue;
      if not IsOpen then
      begin
        Xml.Append('<row r="' + IntToStr(I + 1) + '">');
        IsOpen := True;
      end;
      Xml.Append('<c r="').Append(CellName(I, J)).Append('"');
      if Cell.Style <> 0 then
        Xml.Append(' s="').Append(Cell.Style).Append('"');
      var Value := Cell.Value;
      case Value.Kind of
        svText: Xml.Append(if Cell.Formula <> nil then ' t="str"' else ' t="s"');
        svBoolean: Xml.Append(' t="b"');
        svError: Xml.Append(' t="e"');
      end;
      if Value.IsEmpty and (Cell.Formula = nil) then
      begin
        Xml.Append('/>');
        Continue;
      end;
      Xml.Append('>');
      if (Cell.Formula <> nil) and (Cell.Formula.Area.Top = I) and (Cell.Formula.Area.Left = J) then
        Xml.Append(if Cell.Formula.IsArray then '<f t="array" ref="' + Cell.Formula.Area.Address + '">' else '<f>')
          .Append(FileFormula(Cell.Formula.Text)).Append('</f>');
      if not Value.IsEmpty then
      begin
        Xml.Append('<v>');
        case Value.Kind of
          svNumber: Xml.Append(XlsxFormatRoundTrip(Value.Number));
          svBoolean: Xml.Append(if Value.Number <> 0 then '1' else '0');
          svText:
            if Cell.Formula <> nil then
              Xml.Append(XmlEscape(Value.Text))
            else
              Xml.Append(SharedAt(Value.Text));
        else
          Xml.Append(Value.Text);
        end;
        Xml.Append('</v>');
      end;
      Xml.Append('</c>');
    end;
    if IsOpen then
      Xml.Append('</row>');
  end;
  Xml.Append('</sheetData>');
  if Layout.HasFilter then
    Xml.Append('<autoFilter ref="' + Layout.FilterArea.Address + '"' + (if Layout.FilterXml + Layout.SortXml = '' then '/>'
      else '>' + FilterWithSort(Layout.FilterXml, Layout.SortXml) + '</autoFilter>'));
  if Length(Layout.Merges) > 0 then
  begin
    Xml.Append('<mergeCells count="' + IntToStr(Length(Layout.Merges)) + '">');
    for var Area in Layout.Merges do
      Xml.Append('<mergeCell ref="' + Area.Address + '"/>');
    Xml.Append('</mergeCells>');
  end;
  Xml.Append(ASheet.PageXml);
  if Layout.Tables <> nil then
  begin
    Xml.Append('<tableParts count="' + IntToStr(Length(Layout.Tables)) + '">');
    for var I := 1 to Length(Layout.Tables) do
      Xml.Append('<tablePart r:id="rId' + IntToStr(I) + '"/>');
    Xml.Append('</tableParts>');
  end;
  Xml.Append('</worksheet>');
  Result := Xml.ToString;
end;

procedure TXlsxWriter.Write(const AFileName: string);
var
  Zip: TZipFile;

  procedure Add(const AName, AXml: string);
  begin
    Zip.Add(TEncoding.UTF8.GetBytes('<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'#10 + AXml), AName, zcDeflate);
  end;

const
  Kinds = 'application/vnd.openxmlformats-officedocument.spreadsheetml.';
begin
  var Temporary := AFileName + '.' + IntToHex(GetCurrentThreadId, 1) + '.tmp';
  Zip := TZipFile.Create;
  try
    try
      Zip.Open(Temporary, zmWrite);
      var Types := '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">' +
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>' +
        '<Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="' + Kinds + 'sheet.main+xml"/>' +
        '<Override PartName="/xl/styles.xml" ContentType="' + Kinds + 'styles+xml"/><Override PartName="/xl/sharedStrings.xml" ContentType="' +
        Kinds + 'sharedStrings+xml"/>';
      var Rels := '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">';
      var Sheets := '';
      var TableCount := 0;
      for var I := 0 to FBook.SheetCount - 1 do
      begin
        var Number := IntToStr(I + 1);
        var Tables := FBook.Sheet(I).Layout.Tables;
        if Tables <> nil then
        begin
          var Parts := '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">';
          for var J := 0 to High(Tables) do
          begin
            Inc(TableCount);
            var Part := 'tables/table' + IntToStr(TableCount) + '.xml';
            Types := Types + '<Override PartName="/xl/' + Part + '" ContentType="' + Kinds + 'table+xml"/>';
            Parts := Parts + '<Relationship Id="rId' + IntToStr(J + 1) + '" Type="' + Relations + '/table" Target="../' + Part + '"/>';
            Add('xl/' + Part, TableXml(FBook.Sheet(I), Tables[J], TableCount));
          end;
          Add('xl/worksheets/_rels/sheet' + Number + '.xml.rels', Parts + '</Relationships>');
        end;
        Types := Types + '<Override PartName="/xl/worksheets/sheet' + Number + '.xml" ContentType="' + Kinds + 'worksheet+xml"/>';
        Rels := Rels + '<Relationship Id="rId' + Number + '" Type="' + Relations + '/worksheet" Target="worksheets/sheet' + Number + '.xml"/>';
        Sheets := Sheets + '<sheet name="' + XmlEscape(FBook.Sheet(I).Name, True) + '" sheetId="' + Number + '" r:id="rId' + Number + '"/>';
        Add('xl/worksheets/sheet' + Number + '.xml', SheetXml(FBook.Sheet(I), I));
      end;
      Rels := Rels + '<Relationship Id="rIdStyles" Type="' + Relations + '/styles" Target="styles.xml"/><Relationship Id="rIdTexts" Type="' +
        Relations + '/sharedStrings" Target="sharedStrings.xml"/>';
      if FBook.Theme <> nil then
      begin
        var Place := '/' + FBook.Theme[0].Name.TrimLeft(['/']);
        Types := Types + '<Override PartName="' + XmlEscape(Place, True) +
          '" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>';
        Rels := Rels + '<Relationship Id="rIdTheme" Type="' + Relations + '/theme" Target="' + XmlEscape(Place, True) + '"/>';
        for var I := 0 to High(FBook.Theme) do
        begin
          Place := FBook.Theme[I].Name.TrimLeft(['/']);
          Zip.Add(FBook.Theme[I].Data, Place, zcDeflate);
          if PictureType(Place) <> '' then
            Types := Types + '<Override PartName="/' + XmlEscape(Place, True) + '" ContentType="' + PictureType(Place) + '"/>';
        end;
      end;
      Rels := Rels + '</Relationships>';
      var Names := '';
      for var Item in FBook.Names do
        Names := Names + '<definedName name="' + XmlEscape(Item.Name, True) + '"' + (if Item.Sheet <> nil then ' localSheetId="' +
          IntToStr(FBook.IndexOf(Item.Sheet)) + '"' else '') + (if Item.IsHidden then ' hidden="1"' else '') + '>' + FileFormula(Item.Text) +
          '</definedName>';
      { as Excel has it for the filter of a sheet }
      for var I := 0 to FBook.SheetCount - 1 do
        if FBook.Sheet(I).Layout.HasFilter then
        begin
          var Area := FBook.Sheet(I).Layout.FilterArea;
          Names := Names + '<definedName name="_xlnm._FilterDatabase" localSheetId="' + IntToStr(I) + '" hidden="1">' +
            XmlEscape(QuotedSheet(FBook.Sheet(I).Name) + '!$' + ColumnName(Area.Left) + '$' + IntToStr(Area.Top + 1) + ':$' +
            ColumnName(Area.Right) + '$' + IntToStr(Area.Bottom + 1)) + '</definedName>';
        end;
      if Names <> '' then
        Names := '<definedNames>' + Names + '</definedNames>';
      Add('xl/workbook.xml', '<workbook xmlns="' + Main + '" xmlns:r="' + Relations + '"><bookViews><workbookView activeTab="' +
        IntToStr(EnsureRange(FBook.ActiveAt, 0, FBook.SheetCount - 1)) + '"/></bookViews><sheets>' + Sheets + '</sheets>' + Names +
        { what is iterated goes on from its values: to work it out again would change them }
        '<calcPr calcId="191029"' + (if FBook.IsIterating then ' iterate="1" iterateCount="' + IntToStr(FBook.MaxIterations) +
        '" iterateDelta="' + PlainNumber(FBook.MaxChange) + '"' else ' fullCalcOnLoad="1"') + '/></workbook>');
      Add('xl/_rels/workbook.xml.rels', Rels);
      Add('xl/styles.xml', StylesXml);
      var Texts := autofree TStringBuilder.Create;
      Texts.Append('<sst xmlns="' + Main + '" count="' + IntToStr(FTextCount) + '" uniqueCount="' + IntToStr(FTexts.Count) + '">');
      for var Text in FTexts do
        Texts.Append('<si><t xml:space="preserve">').Append(XmlEscape(Text)).Append('</t></si>');
      Add('xl/sharedStrings.xml', Texts.Append('</sst>').ToString);
      Add('[Content_Types].xml', Types + '</Types>');
      Add('_rels/.rels', '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="' +
        Relations + '/officeDocument" Target="xl/workbook.xml"/></Relationships>');
      Zip.Close;
    finally
      Zip.Free;
    end;
    { the old file stays until the new one is whole }
    if not MoveFileEx(PChar(Temporary), PChar(AFileName), MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then
      RaiseLastOSError;
  except
    System.SysUtils.DeleteFile(Temporary);
    raise;
  end;
end;

procedure SaveXlsx(ABook: TSheetBook; const AFileName: string);
begin
  ABook.CheckLosses(AFileName);
  var Writer := autofree TXlsxWriter.Create(ABook);
  Writer.Write(AFileName);
  { written over itself: the file has them no more }
  if SameFileName(ExpandFileName(AFileName), ABook.LossesOf) then
  begin
    ABook.Losses := nil;
    ABook.LossesOf := '';
  end;
  ABook.IsModified := False;
end;

end.
