unit Data.Sheet.TableStyles;

{ How a table looks: the styles Excel has built in, and those a file brings along. A style says for the parts of a table,
  one lying over the other, what is other than usual; the cells' own formats lie over all of them. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Data.Sheet.Types;
{$ENDREGION}

type
  { each lies over those before it }
  TTablePlace = (lpWhole, lpColumnStripe1, lpColumnStripe2, lpRowStripe1, lpRowStripe2, lpLastColumn, lpFirstColumn, lpHeader,
    lpTotals, lpFirstHeader, lpLastHeader, lpFirstTotal, lpLastTotal);

  { of a part with several cells the edges are its outer ones }
  TLookLine = (llLeft, llTop, llRight, llBottom, llVertical, llHorizontal);

  TLookSwitch = (lsUnsaid, lsOff, lsOn);

  TTableLook = record
    IsThere: Boolean;
    { NoColor: nothing is said }
    Fill: Integer;
    FontColor: Integer;
    Bold: TLookSwitch;
    Italic: TLookSwitch;
    Underline: TLookSwitch;
    Strike: TLookSwitch;
    Lines: array[TLookLine] of TSheetBorder;
    { rows or columns of a stripe }
    Size: Integer;
    class function Nothing: TTableLook; static;
  end;

  TTableStyle = array[TTablePlace] of TTableLook;

  { what of a style a table shows }
  TTableOption = (toHeader, toTotals, toFirstColumn, toLastColumn, toRowStripes, toColumnStripes);
  TTableOptions = set of TTableOption;

  { a cell of a table: its place in it, and the size of it }
  TTableSpot = record
    Row: Integer;
    Col: Integer;
    RowCount: Integer;
    ColCount: Integer;
    { which of the rows of data that are to be seen; hidden ones do not count for the stripes }
    SeenRow: Integer;
    SeenCount: Integer;
  end;

  { the colors of a theme as a file counts them: light 1, dark 1, light 2, dark 2, six accents, two of links }
  TThemeColors = array[0..11] of Integer;

const
  { of Office since 2023, and of a file that has no theme }
  OfficeColors: TThemeColors = ($FFFFFF, $000000, $E8E8E8, $0E2841, $156082, $E97132, $196B24, $0F9ED5, $A02B93, $4EA72E,
    $467886, $96607D);
  { their names in a file, in the order of TTablePlace }
  TablePlaceNames: array[TTablePlace] of string = ('wholeTable', 'firstColumnStripe', 'secondColumnStripe', 'firstRowStripe',
    'secondRowStripe', 'lastColumn', 'firstColumn', 'headerRow', 'totalRow', 'firstHeaderCell', 'lastHeaderCell',
    'firstTotalCell', 'lastTotalCell');
  TableStyleCount = 60;

{ lighter (above 0) or darker, with the hue and the saturation it had, as Excel does it }
function Tinted(AColor: Integer; ATint: Double): Integer;
{ 'TableStyleLight1' }
function TableStyleName(AIndex: Integer): string;
{ False when Excel has no such style }
function BuiltInTableStyle(const AName: string; const AColors: TThemeColors; out AStyle: TTableStyle): Boolean;
{ what the style says about one cell }
function LookOfSpot(const AStyle: TTableStyle; AOptions: TTableOptions; const ASpot: TTableSpot): TTableLook;

implementation

{$REGION 'uses'}
uses
  System.Math;
{$ENDREGION}

{ In whole numbers with 240 steps for the hue, the lightness and the saturation, as Windows once did it: so, and only so,
  the colors are those of Excel to the last one. }
function Tinted(AColor: Integer; ATint: Double): Integer;
const
  Full = 240;
  Sixth = Full div 6;
  Third = Full div 3;
begin
  if ATint = 0 then
    Exit(AColor);
  var Red := AColor shr 16 and $FF;
  var Green := AColor shr 8 and $FF;
  var Blue := AColor and $FF;
  var Most := Max(Red, Max(Green, Blue));
  var Sum := Most + Min(Red, Min(Green, Blue));
  var Spread := Most * 2 - Sum;
  var Light := (Sum * Full + 255) div 510;
  var Strength := 0;
  var Hue := 0;
  if Spread > 0 then
  begin
    Strength := if Light <= Full div 2 then (Spread * Full + Sum div 2) div Sum
      else (Spread * Full + (510 - Sum) div 2) div (510 - Sum);
    var FromRed := ((Most - Red) * Sixth + Spread div 2) div Spread;
    var FromGreen := ((Most - Green) * Sixth + Spread div 2) div Spread;
    var FromBlue := ((Most - Blue) * Sixth + Spread div 2) div Spread;
    if Red = Most then
      Hue := FromBlue - FromGreen
    else if Green = Most then
      Hue := Third + FromRed - FromBlue
    else
      Hue := Third * 2 + FromGreen - FromRed;
    if Hue < 0 then
      Inc(Hue, Full);
  end;

  if ATint < 0 then
    Light := Trunc(Light * (1 + ATint))
  else
    Light := Trunc(Light * (1 - ATint)) + Full - Trunc(Full * (1 - ATint));
  Light := EnsureRange(Light, 0, Full);
  if Strength = 0 then
    Exit((Light * 255 + Full div 2) div Full * $010101);

  var High := if Light <= Full div 2 then (Light * (Full + Strength) + Full div 2) div Full
    else Light + Strength - (Light * Strength + Full div 2) div Full;
  var Low := Light * 2 - High;
  Result := 0;
  for var I := 1 downto -1 do
  begin
    var At := (Hue + I * Third + Full) mod Full;
    var Part := Low;
    if At < Sixth then
      Part := Low + ((High - Low) * At + Sixth div 2) div Sixth
    else if At < Full div 2 then
      Part := High
    else if At < Third * 2 then
      Part := Low + ((High - Low) * (Third * 2 - At) + Sixth div 2) div Sixth;
    Result := Result shl 8 or EnsureRange((Part * 255 + Full div 2) div Full, 0, 255);
  end;
end;

class function TTableLook.Nothing: TTableLook;
begin
  Result := Default(TTableLook);
  Result.Fill := NoColor;
  Result.FontColor := NoColor;
  for var Line := Low(TLookLine) to High(TLookLine) do
    Result.Lines[Line].Color := NoColor;
  Result.Size := 1;
end;

{ ---- the ones of Excel ---- }

function TableStyleName(AIndex: Integer): string;
begin
  if AIndex < 21 then
    Result := 'TableStyleLight' + IntToStr(AIndex + 1)
  else if AIndex < 49 then
    Result := 'TableStyleMedium' + IntToStr(AIndex - 20)
  else
    Result := 'TableStyleDark' + IntToStr(AIndex - 48);
end;

function BuiltInTableStyle(const AName: string; const AColors: TThemeColors; out AStyle: TTableStyle): Boolean;
const
  { A part a word: which it is (w whole, r and c the first row and column stripe, R and C the second, f and l first and
    last column, h header, t totals), then /: its fill, the color of its font (* bold before it), and its lines, a line
    being its edges, its kind (1 thin, 2 medium, 3 thick, = double) and its color.
    The colors: A the accent, a to f the same with a tint, K and W dark and light 1, g to k with a tint, M the next accent }
  Families: array[0..15] of string = (
    { Light 1, 2-7 }
    'w/-/K/TB1K h/-/*K/B1K t/-/*K/T1K f/-/*K l/-/*K r/g/- c/g/-',
    'w/-/b/TB1A h/-/*b/B1A t/-/*b/T1A f/-/*b l/-/*b r/e/- c/e/-',
    { Light 8, 9-14 }
    'w/-/K/LTBR1K h/K/*W t/-/*K/T=K f/-/*K l/-/*K r/-/-/T1K R/-/-/T1K c/-/-/L1K C/-/-/L1K',
    'w/-/K/LTBR1A h/A/*W t/-/*K/T=A f/-/*K l/-/*K r/-/-/T1A R/-/-/T1A c/-/-/L1A C/-/-/L1A',
    { Light 15, 16-21 }
    'w/-/K/LTBRVH1K h/-/*K/B2K t/-/*K/T=K f/-/*K l/-/*K r/g/- c/g/-',
    'w/-/K/LTBRVH1A h/-/*K/B2A t/-/*K/T=A f/-/*K l/-/*K r/e/- c/e/-',
    { Medium 1, 2-7 }
    'w/-/K/LTBRH1K h/K/*W t/-/*K/T=K f/-/*K l/-/*K r/g/- c/g/-',
    'w/-/K/LTBRH1c h/A/*W t/-/*K/T=A f/-/*K l/-/*K r/e/- c/e/-',
    { Medium 8, 9-14 }
    'w/g/K/VH1W h/K/*W/B3W t/K/*W/T3W f/K/*W l/K/*W r/h/- c/h/-',
    'w/e/K/VH1W h/A/*W/B3W t/A/*W/T3W f/A/*W l/A/*W r/d/- c/d/-',
    { Medium 15, 16-21 }
    'w/-/K/LRVH1K/TB2K h/K/*W/B2K t/-/-/T=K f/K/*W l/K/*W r/g/- c/g/-',
    'w/-/K/TB2K h/A/*W/B2K t/-/-/T=K f/A/*W l/A/*W r/g/- c/g/-',
    { Medium 22, 23-28 }
    'w/g/K/LTBRVH1K h/-/*K t/-/*K/T2K f/-/*K l/-/*K r/h/- c/h/-',
    'w/e/K/LTBRVH1c h/-/*K t/-/*K/T2A f/-/*K l/-/*K r/d/- c/d/-',
    { Dark 1, 2-7 }
    'w/k/W h/K/*W/B2W t/i/*W/T2W f/j/*W/R2W l/j/*W/L2W r/j/- c/j/-',
    'w/A/W h/K/*W/B2W t/a/*W/T2W f/b/*W/R2W l/b/*W/L2W r/b/- c/b/-');
  { Dark 8, 9-11 }
  DarkPairs: array[Boolean] of string = (
    'w/g/- h/K/W t/-/*K/T=K f/-/*K l/-/*K r/h/- c/h/-',
    'w/e/- h/M/W t/-/*K/T=K f/-/*K l/-/*K r/d/- c/d/-');
  Accents: array['a'..'e'] of Double = (-0.499984740745262, -0.249977111117893, 0.399975585192419, 0.599993896298105,
    0.799981688894314);
  Greys: array['g'..'k'] of Double = (-0.149998474074526, -0.349986266670736, 0.149998474074526, 0.249977111117893,
    0.449995422223579);
begin
  for var Place := Low(TTablePlace) to High(TTablePlace) do
    AStyle[Place] := TTableLook.Nothing;
  var Number := -1;
  var Offset := 0;
  if SameText(Copy(AName, 1, 15), 'TableStyleLight') then
    Number := StrToIntDef(Copy(AName, 16, 2), 0)
  else if SameText(Copy(AName, 1, 16), 'TableStyleMedium') then
  begin
    Number := StrToIntDef(Copy(AName, 17, 2), 0);
    Offset := 21;
  end
  else if SameText(Copy(AName, 1, 14), 'TableStyleDark') then
  begin
    Number := StrToIntDef(Copy(AName, 15, 2), 0);
    Offset := 49;
  end;
  var Index := Offset + Number - 1;
  Result := (Number >= 1) and (Index < TableStyleCount) and SameText(TableStyleName(Index), AName);
  if not Result then
    Exit;

  { seven to a family: without an accent, and one with each }
  var Accent := Index mod 7;
  var Text: string;
  if Index >= 56 then
  begin
    Text := DarkPairs[Index > 56];
    Accent := (Index - 56) * 2 - 1;
  end
  else
    Text := Families[Index div 7 * 2 + Ord(Accent > 0)];

  var ColorOf: TFunc<Char, Integer> :=
    function(ASign: Char): Integer
    begin
      case ASign of
        'A': Result := AColors[3 + Accent];
        'M': Result := AColors[4 + Accent];
        'K': Result := AColors[1];
        'W': Result := AColors[0];
        'a'..'e': Result := Tinted(AColors[3 + Accent], Accents[ASign]);
        'g', 'h': Result := Tinted(AColors[0], Greys[ASign]);
        'i'..'k': Result := Tinted(AColors[1], Greys[ASign]);
      else
        Result := NoColor;
      end;
    end;
  for var Word in Text.Split([' ']) do
  begin
    var Parts := Word.Split(['/']);
    var Place := lpWhole;
    case Parts[0][1] of
      'r': Place := lpRowStripe1;
      'R': Place := lpRowStripe2;
      'c': Place := lpColumnStripe1;
      'C': Place := lpColumnStripe2;
      'f': Place := lpFirstColumn;
      'l': Place := lpLastColumn;
      'h': Place := lpHeader;
      't': Place := lpTotals;
    end;
    AStyle[Place].IsThere := True;
    AStyle[Place].Fill := ColorOf(Parts[1][1]);
    AStyle[Place].FontColor := ColorOf(Parts[2][Length(Parts[2])]);
    if Parts[2][1] = '*' then
      AStyle[Place].Bold := lsOn;
    for var I := 3 to High(Parts) do
    begin
      var Border: TSheetBorder;
      Border.Color := ColorOf(Parts[I][Length(Parts[I])]);
      case Parts[I][Length(Parts[I]) - 1] of
        '1': Border.Style := slThin;
        '2': Border.Style := slMedium;
        '3': Border.Style := slThick;
      else
        Border.Style := slDouble;
      end;
      for var J := 1 to Length(Parts[I]) - 2 do
        AStyle[Place].Lines[TLookLine(Pos(Parts[I][J], 'LTRBVH') - 1)] := Border;
    end;
  end;
end;

{ ---- one over the other ---- }

function LookOfSpot(const AStyle: TTableStyle; AOptions: TTableOptions; const ASpot: TTableSpot): TTableLook;
var
  Whole: TTableLook;

  { the edges are where the part ends }
  procedure Lay(APlace: TTablePlace; AIsLeft, AIsTop, AIsRight, AIsBottom: Boolean);
  const
    Edges: array[sdLeft..sdBottom] of TLookLine = (llLeft, llTop, llRight, llBottom);
  begin
    if not AStyle[APlace].IsThere then
      Exit;
    var Over := AStyle[APlace];
    Whole.IsThere := True;
    if Over.Fill <> NoColor then
      Whole.Fill := Over.Fill;
    if Over.FontColor <> NoColor then
      Whole.FontColor := Over.FontColor;
    if Over.Bold <> lsUnsaid then
      Whole.Bold := Over.Bold;
    if Over.Italic <> lsUnsaid then
      Whole.Italic := Over.Italic;
    if Over.Underline <> lsUnsaid then
      Whole.Underline := Over.Underline;
    if Over.Strike <> lsUnsaid then
      Whole.Strike := Over.Strike;
    var IsEdge: array[sdLeft..sdBottom] of Boolean;
    IsEdge[sdLeft] := AIsLeft;
    IsEdge[sdTop] := AIsTop;
    IsEdge[sdRight] := AIsRight;
    IsEdge[sdBottom] := AIsBottom;
    for var Side := sdLeft to sdBottom do
    begin
      var Line := if IsEdge[Side] then Edges[Side] else (if Side in [sdLeft, sdRight] then llVertical else llHorizontal);
      if Over.Lines[Line].Style <> slNone then
        Whole.Lines[Edges[Side]] := Over.Lines[Line];
    end;
  end;

  procedure LayStripe(AFirst, ASecond: TTablePlace; AAt, ACount: Integer; AIsRows: Boolean; AIsLeft, AIsTop, AIsRight,
    AIsBottom: Boolean);
  begin
    var One := Max(1, AStyle[AFirst].Size);
    var Two := Max(1, AStyle[ASecond].Size);
    var Inside := AAt mod (One + Two);
    var Place := if Inside < One then AFirst else ASecond;
    if Inside >= One then
      Dec(Inside, One);
    var IsFirst := Inside = 0;
    var IsLast := (Inside = (if Place = AFirst then One else Two) - 1) or (AAt = ACount - 1);
    if AIsRows then
      Lay(Place, AIsLeft, IsFirst, AIsRight, IsLast)
    else
      Lay(Place, IsFirst, AIsTop, IsLast, AIsBottom);
  end;

begin
  Whole := TTableLook.Nothing;
  var IsLeft := ASpot.Col = 0;
  var IsRight := ASpot.Col = ASpot.ColCount - 1;
  var IsTop := ASpot.Row = 0;
  var IsBottom := ASpot.Row = ASpot.RowCount - 1;
  var IsHeader := IsTop and (toHeader in AOptions);
  var IsTotals := IsBottom and (toTotals in AOptions);
  var IsData := not IsHeader and not IsTotals;
  Lay(lpWhole, IsLeft, IsTop, IsRight, IsBottom);
  if IsData then
  begin
    if toColumnStripes in AOptions then
      LayStripe(lpColumnStripe1, lpColumnStripe2, ASpot.Col, ASpot.ColCount, False, False, ASpot.SeenRow = 0, False,
        ASpot.SeenRow = ASpot.SeenCount - 1);
    if toRowStripes in AOptions then
      LayStripe(lpRowStripe1, lpRowStripe2, ASpot.SeenRow, ASpot.SeenCount, True, IsLeft, False, IsRight, False);
  end;
  if IsRight and (toLastColumn in AOptions) then
    Lay(lpLastColumn, True, IsTop, True, IsBottom);
  if IsLeft and (toFirstColumn in AOptions) then
    Lay(lpFirstColumn, True, IsTop, True, IsBottom);
  if IsHeader then
    Lay(lpHeader, IsLeft, True, IsRight, True);
  if IsTotals then
    Lay(lpTotals, IsLeft, True, IsRight, True);
  if IsHeader and IsLeft and (toFirstColumn in AOptions) then
    Lay(lpFirstHeader, True, True, True, True);
  if IsHeader and IsRight and (toLastColumn in AOptions) then
    Lay(lpLastHeader, True, True, True, True);
  if IsTotals and IsLeft and (toFirstColumn in AOptions) then
    Lay(lpFirstTotal, True, True, True, True);
  if IsTotals and IsRight and (toLastColumn in AOptions) then
    Lay(lpLastTotal, True, True, True, True);
  Result := Whole;
end;

end.
