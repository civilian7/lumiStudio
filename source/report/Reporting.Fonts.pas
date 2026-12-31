unit Reporting.Fonts;

{ The fonts a report measures with and a PDF carries: a TrueType face's widths, heights and character map, read from its
  own tables. One measure for the screen, the paper and the PDF - the lines are broken once. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections;
{$ENDREGION}

type
  EReportFont = class(Exception);

  TReportFontTable = record
    Tag: string;
    Bytes: TBytes;
  end;

  TReportFace = class
  private
    FFamily: string;
    FBold: Boolean;
    FItalic: Boolean;
    FKey: string;
    FTables: TDictionary<string, TBytes>;
    FUnitsPerEm: Integer;
    FAscent: Integer;
    FDescent: Integer;
    FLineGap: Integer;
    FAdvances: TArray<Word>;
    FGlyphCount: Integer;
    FLongOffsets: Boolean;
    FGlyphs: TDictionary<Cardinal, Integer>;
    FBounds: array[0..3] of SmallInt;
    FSimulateBold: Boolean;
    FSimulateItalic: Boolean;
    FPostScriptName: string;
    FLicence: Word;
    FCharacters: TDictionary<Integer, Cardinal>;
    procedure ReadTables;
    procedure ReadCharacters;
  public
    constructor Create(const AFamily: string; ABold, AItalic: Boolean; ATables: TDictionary<string, TBytes>);
    destructor Destroy; override;
    { the tables a face is read from and cut down by: without them a face cannot be made (a CFF one has no glyf) }
    class function HasOutlines(ATables: TDictionary<string, TBytes>): Boolean; static;
    { 0: the face has no such character }
    function GlyphOf(ACharacter: Cardinal): Integer;
    { the character a glyph is drawn for, the lowest if several; 0: none (a ligature, a variant) }
    function CharacterOf(AGlyph: Integer): Cardinal;
    { thousandths of the type size }
    function GlyphWidth(AGlyph: Integer): Double;
    { a TrueType file with the outlines of these glyphs alone, their numbers unchanged }
    function Subset(const AGlyphs: TArray<Integer>): TBytes;
    property Family: string read FFamily;
    property Bold: Boolean read FBold;
    property Italic: Boolean read FItalic;
    { family|b|i }
    property Key: string read FKey;
    { fractions of the type size; the descent positive }
    function Ascent: Double;
    function Descent: Double;
    function LineHeight: Double;
    { the face asked for is not installed: the regular one, made bolder or slanted when drawn }
    property SimulateBold: Boolean read FSimulateBold;
    property SimulateItalic: Boolean read FSimulateItalic;
    property PostScriptName: string read FPostScriptName;
    property GlyphCount: Integer read FGlyphCount;
    { OS/2 fsType: what the maker allows of embedding; 0 where the face does not say }
    property Licence: Word read FLicence;
    { the face may go into a document: not "restricted", and not "bitmaps only" }
    function MayEmbed: Boolean;
    { only whole: its glyphs may not be taken out alone }
    function WholeOnly: Boolean;
    { FontBBox, thousandths }
    function Bound(ASide: Integer): Integer;
  end;

  { Where the tables of a face come from: Windows' fonts, on Linux the font files in the folders of the system, of the
    user and beside the program (System.Internal.FontFiles); a test's or a server's own }
  TReportFontSource = class
  public
    { the tables by tag; nil: no such TrueType face (a CFF one has no glyf) }
    function LoadTables(const AFamily: string; ABold, AItalic: Boolean): TDictionary<string, TBytes>; virtual;
    { the tables for a computer without ReportFallbackFamily, and in AFamily whose they are: Arial's; on Linux those of
      a font with Hangul if there is one, else of any. nil: there is none }
    function LoadSubstitute(ABold, AItalic: Boolean; out AFamily: string): TDictionary<string, TBytes>; virtual;
  end;

  TReportFonts = class
  private
    FFaces: TObjectDictionary<string, TReportFace>;
    FSource: TReportFontSource;
    FSubstituted: TStringList;
  public
    { ASource is owned; nil: the machine's }
    constructor Create(ASource: TReportFontSource = nil);
    destructor Destroy; override;
    { always a face: one that is missing or not TrueType is FallbackFamily's }
    function Face(const AFamily: string; ABold, AItalic: Boolean): TReportFace;
    { the face that has the character: the one given, else the fallback }
    function FaceFor(AFace: TReportFace; ACharacter: Cardinal): TReportFace;
    { the family that stands in for a missing one: ReportFallbackFamily, or what a computer without it has }
    function Fallback: string;
    { the families that were asked for and replaced }
    property Substituted: TStringList read FSubstituted;
  end;

const
  ReportFallbackFamily = '맑은 고딕';

implementation

{$REGION 'uses'}
uses
  System.Lang,
  {$IFDEF MSWINDOWS}
  Winapi.Windows,
  Win32.Graphics.DirectWrite,
  {$ELSE}
  System.Internal.FontFiles,
  {$ENDIF}
  System.Math;
{$ENDREGION}

resourcestring
  SReportNoFont = '쓸 수 있는 TrueType 글꼴이 없습니다: %s';

{$REGION 'big-endian numbers'}
function WordAt(const ABytes: TBytes; AOffset: Integer): Word;
begin
  if (AOffset < 0) or (AOffset + 1 >= Length(ABytes)) then
    Exit(0);
  Result := (ABytes[AOffset] shl 8) or ABytes[AOffset + 1];
end;

function CardinalAt(const ABytes: TBytes; AOffset: Integer): Cardinal;
begin
  Result := (Cardinal(WordAt(ABytes, AOffset)) shl 16) or WordAt(ABytes, AOffset + 2);
end;

procedure PutWord(var ABytes: TBytes; AOffset: Integer; AValue: Word);
begin
  ABytes[AOffset] := AValue shr 8;
  ABytes[AOffset + 1] := AValue and $FF;
end;

procedure PutCardinal(var ABytes: TBytes; AOffset: Integer; AValue: Cardinal);
begin
  PutWord(ABytes, AOffset, AValue shr 16);
  PutWord(ABytes, AOffset + 2, AValue and $FFFF);
end;
{$ENDREGION}

{$REGION 'TReportFace'}
constructor TReportFace.Create(const AFamily: string; ABold, AItalic: Boolean; ATables: TDictionary<string, TBytes>);
begin
  inherited Create;
  FFamily := AFamily;
  FBold := ABold;
  FItalic := AItalic;
  FKey := Format('%s|%d|%d', [LowerCase(AFamily), Ord(ABold), Ord(AItalic)]);
  FTables := ATables;
  FGlyphs := TDictionary<Cardinal, Integer>.Create;
  ReadTables;
  ReadCharacters;
end;

destructor TReportFace.Destroy;
begin
  FCharacters.Free;
  FGlyphs.Free;
  FTables.Free;
  inherited;
end;

procedure TReportFace.ReadTables;
begin
  var Head := FTables['head'];
  var HorizontalHeader := FTables['hhea'];
  var Metrics := FTables['hmtx'];
  FUnitsPerEm := Max(WordAt(Head, 18), 1);
  for var I := 0 to 3 do
    FBounds[I] := SmallInt(WordAt(Head, 36 + I * 2));
  FLongOffsets := WordAt(Head, 50) <> 0;
  FGlyphCount := WordAt(FTables['maxp'], 4);

  FAscent := SmallInt(WordAt(HorizontalHeader, 4));
  FDescent := -SmallInt(WordAt(HorizontalHeader, 6));
  FLineGap := SmallInt(WordAt(HorizontalHeader, 8));

  { what the installed face really is, against what was asked for }
  var Os2: TBytes;
  if FTables.TryGetValue('OS/2', Os2) and (Length(Os2) >= 10) then
    FLicence := WordAt(Os2, 8);
  if FTables.TryGetValue('OS/2', Os2) and (Length(Os2) >= 78) then
  begin
    FSimulateBold := FBold and (WordAt(Os2, 4) < 600);
    FSimulateItalic := FItalic and (WordAt(Os2, 62) and 1 = 0);
    { USE_TYPO_METRICS, else Windows' own: what DirectWrite spaces lines by }
    if WordAt(Os2, 62) and $80 <> 0 then
    begin
      FAscent := SmallInt(WordAt(Os2, 68));
      FDescent := -SmallInt(WordAt(Os2, 70));
      FLineGap := SmallInt(WordAt(Os2, 72));
    end
    else
    begin
      FLineGap := Max(0, FLineGap - ((WordAt(Os2, 74) + WordAt(Os2, 76)) - (FAscent + FDescent)));
      FAscent := WordAt(Os2, 74);
      FDescent := WordAt(Os2, 76);
    end;
  end;

  var Count := Max(WordAt(HorizontalHeader, 34), 1);
  SetLength(FAdvances, Count);
  for var I := 0 to Count - 1 do
    FAdvances[I] := WordAt(Metrics, I * 4);

  { the PostScript name: Latin letters and digits }
  FPostScriptName := '';
  var NameTable: TBytes;
  if FTables.TryGetValue('name', NameTable) then
    for var I := 0 to WordAt(NameTable, 2) - 1 do
    begin
      var Entry := 6 + I * 12;
      if (WordAt(NameTable, Entry + 6) = 6) and (WordAt(NameTable, Entry) = 3) and (FPostScriptName = '') then
      begin
        var Start := WordAt(NameTable, 4) + WordAt(NameTable, Entry + 10);
        for var J := 0 to WordAt(NameTable, Entry + 8) div 2 - 1 do
        begin
          var Letter := Char(WordAt(NameTable, Start + J * 2));
          if CharInSet(Letter, ['A'..'Z', 'a'..'z', '0'..'9', '-']) then
            FPostScriptName := FPostScriptName + Letter;
        end;
      end;
    end;
  if FPostScriptName = '' then
    FPostScriptName := 'ReportFont';
end;

procedure TReportFace.ReadCharacters;
begin
  var Map := FTables['cmap'];
  var Best := -1;
  var BestFormat := 0;
  for var I := 0 to WordAt(Map, 2) - 1 do
  begin
    var Entry := 4 + I * 8;
    var Platform_ := WordAt(Map, Entry);
    var Offset := Integer(CardinalAt(Map, Entry + 4));
    var SubFormat := WordAt(Map, Offset);
    if (Platform_ in [0, 3]) and (SubFormat in [4, 12]) and (SubFormat > BestFormat) then
    begin
      Best := Offset;
      BestFormat := SubFormat;
    end;
  end;
  if Best < 0 then
    Exit;

  if BestFormat = 12 then
  begin
    for var I := 0 to Integer(CardinalAt(Map, Best + 12)) - 1 do
    begin
      var Group := Best + 16 + I * 12;
      var First := CardinalAt(Map, Group);
      var Last := Min(CardinalAt(Map, Group + 4), Cardinal($10FFFF));
      var Glyph := CardinalAt(Map, Group + 8);
      if Last >= First then
        for var J := 0 to Integer(Last - First) do
          FGlyphs.AddOrSetValue(First + Cardinal(J), Integer(Glyph) + J);
    end;
    Exit;
  end;

  var SegmentBytes := WordAt(Map, Best + 6);
  for var I := 0 to SegmentBytes div 2 - 1 do
  begin
    var Last := WordAt(Map, Best + 14 + I * 2);
    var First := WordAt(Map, Best + 16 + SegmentBytes + I * 2);
    var Delta := WordAt(Map, Best + 16 + SegmentBytes * 2 + I * 2);
    var RangePlace := Best + 16 + SegmentBytes * 3 + I * 2;
    var RangeOffset := WordAt(Map, RangePlace);
    if (First > Last) or (First = $FFFF) then
      Continue;
    for var Code := Integer(First) to Min(Integer(Last), $FFFE) do
    begin
      var Glyph: Integer;
      if RangeOffset = 0 then
        Glyph := (Code + Delta) and $FFFF
      else
      begin
        Glyph := WordAt(Map, RangePlace + RangeOffset + (Code - First) * 2);
        if Glyph <> 0 then
          Glyph := (Glyph + Delta) and $FFFF;
      end;
      if Glyph <> 0 then
        FGlyphs.AddOrSetValue(Code, Glyph);
    end;
  end;
end;

function TReportFace.GlyphOf(ACharacter: Cardinal): Integer;
begin
  if not FGlyphs.TryGetValue(ACharacter, Result) then
    Result := 0;
end;

class function TReportFace.HasOutlines(ATables: TDictionary<string, TBytes>): Boolean;
begin
  Result := ATables <> nil;
  if Result then
    for var Tag in TArray<string>.Create('head', 'hhea', 'hmtx', 'maxp', 'cmap', 'glyf', 'loca') do
      Result := Result and ATables.ContainsKey(Tag);
end;

function TReportFace.CharacterOf(AGlyph: Integer): Cardinal;
begin
  if FCharacters = nil then
  begin
    FCharacters := TDictionary<Integer, Cardinal>.Create;
    for var Pair in FGlyphs do
    begin
      var Known: Cardinal;
      if not FCharacters.TryGetValue(Pair.Value, Known) or (Pair.Key < Known) then
        FCharacters.AddOrSetValue(Pair.Value, Pair.Key);
    end;
  end;
  if not FCharacters.TryGetValue(AGlyph, Result) then
    Result := 0;
end;

function TReportFace.MayEmbed: Boolean;
begin
  { 2: restricted licence, alone of the four low bits; $200: bitmaps only }
  Result := (FLicence and $000F <> $0002) and (FLicence and $0200 = 0);
end;

function TReportFace.WholeOnly: Boolean;
begin
  Result := FLicence and $0100 <> 0;
end;

function TReportFace.GlyphWidth(AGlyph: Integer): Double;
begin
  { the last width holds for every glyph after it: a fixed-pitch run }
  Result := FAdvances[Min(Max(AGlyph, 0), High(FAdvances))] * 1000 / FUnitsPerEm;
end;

function TReportFace.Ascent: Double;
begin
  Result := FAscent / FUnitsPerEm;
end;

function TReportFace.Descent: Double;
begin
  Result := FDescent / FUnitsPerEm;
end;

function TReportFace.LineHeight: Double;
begin
  Result := (FAscent + FDescent + FLineGap) / FUnitsPerEm;
end;

function TReportFace.Bound(ASide: Integer): Integer;
begin
  Result := Round(FBounds[ASide] * 1000 / FUnitsPerEm);
end;

function TReportFace.Subset(const AGlyphs: TArray<Integer>): TBytes;
begin
  var Outlines := FTables['glyf'];
  var Locations := FTables['loca'];

  { where a glyph's outline is, and how long }
  var StartOf: TFunc<Integer, Integer> :=
    function(AGlyph: Integer): Integer
    begin
      Result := if FLongOffsets then Integer(CardinalAt(Locations, AGlyph * 4)) else WordAt(Locations, AGlyph * 2) * 2;
    end;

  { the glyphs, and those a composite one is made of }
  var Kept := TDictionary<Integer, Boolean>.Create;
  var Waiting := TQueue<Integer>.Create;
  try
    Waiting.Enqueue(0);
    for var Glyph in AGlyphs do
      Waiting.Enqueue(Glyph);
    while Waiting.Count > 0 do
    begin
      var Glyph := Waiting.Dequeue;
      if Kept.ContainsKey(Glyph) or (Glyph < 0) or (Glyph >= FGlyphCount) then
        Continue;
      Kept.Add(Glyph, True);

      var Start := StartOf(Glyph);
      if (StartOf(Glyph + 1) - Start < 10) or (SmallInt(WordAt(Outlines, Start)) >= 0) then
        Continue;
      var Place := Start + 10;
      var Flags: Word;
      repeat
        Flags := WordAt(Outlines, Place);
        Waiting.Enqueue(WordAt(Outlines, Place + 2));
        Inc(Place, 4 + (if Flags and 1 <> 0 then 4 else 2));
        if Flags and 8 <> 0 then
          Inc(Place, 2)
        else if Flags and $40 <> 0 then
          Inc(Place, 4)
        else if Flags and $80 <> 0 then
          Inc(Place, 8);
      until (Flags and $20 = 0) or (Place >= Length(Outlines));
    end;

    var NewLocations: TBytes;
    SetLength(NewLocations, (FGlyphCount + 1) * 4);
    var Total := 0;
    for var I := 0 to FGlyphCount - 1 do
      if Kept.ContainsKey(I) then
        Inc(Total, (Max(0, StartOf(I + 1) - StartOf(I)) + 3) and not 3);
    var NewOutlines: TBytes;
    SetLength(NewOutlines, Max(Total, 4));
    var Written := 0;
    for var I := 0 to FGlyphCount - 1 do
    begin
      PutCardinal(NewLocations, I * 4, Written);
      if not Kept.ContainsKey(I) then
        Continue;
      var Size := StartOf(I + 1) - StartOf(I);
      if (Size <= 0) or (StartOf(I) + Size > Length(Outlines)) then
        Continue;
      Move(Outlines[StartOf(I)], NewOutlines[Written], Size);
      Inc(Written, (Size + 3) and not 3);
    end;
    PutCardinal(NewLocations, FGlyphCount * 4, Written);

    var NewHead := Copy(FTables['head']);
    PutWord(NewHead, 50, 1);
    PutCardinal(NewHead, 8, 0);

    { by tag, as the directory must be }
    var Parts: TArray<TReportFontTable>;
    for var Tag in TArray<string>.Create('cvt ', 'fpgm', 'glyf', 'head', 'hhea', 'hmtx', 'loca', 'maxp', 'prep') do
    begin
      var Part: TReportFontTable;
      Part.Tag := Tag;
      if Tag = 'glyf' then
        Part.Bytes := NewOutlines
      else if Tag = 'loca' then
        Part.Bytes := NewLocations
      else if Tag = 'head' then
        Part.Bytes := NewHead
      else if not FTables.TryGetValue(Tag, Part.Bytes) then
        Continue;
      Parts := Parts + [Part];
    end;

    var Size := 12 + Length(Parts) * 16;
    for var Part in Parts do
      Inc(Size, (Length(Part.Bytes) + 3) and not 3);
    SetLength(Result, Size);
    FillChar(Result[0], Size, 0);
    PutCardinal(Result, 0, $00010000);
    PutWord(Result, 4, Length(Parts));
    var Power2 := 1;
    var Selector := 0;
    while Power2 * 2 <= Length(Parts) do
    begin
      Power2 := Power2 * 2;
      Inc(Selector);
    end;
    PutWord(Result, 6, Power2 * 16);
    PutWord(Result, 8, Selector);
    PutWord(Result, 10, (Length(Parts) - Power2) * 16);

    var Offset := 12 + Length(Parts) * 16;
    for var I := 0 to High(Parts) do
    begin
      var Bytes := Parts[I].Bytes;
      if Length(Bytes) > 0 then
        Move(Bytes[0], Result[Offset], Length(Bytes));
      var Sum: Cardinal := 0;
      {$push}{$Q-}{$R-}
      for var J := 0 to (Length(Bytes) + 3) div 4 - 1 do
        Sum := Sum + CardinalAt(Result, Offset + J * 4);
      {$pop}
      for var J := 1 to 4 do
        Result[12 + I * 16 + J - 1] := Ord(Parts[I].Tag[J]);
      PutCardinal(Result, 12 + I * 16 + 4, Sum);
      PutCardinal(Result, 12 + I * 16 + 8, Offset);
      PutCardinal(Result, 12 + I * 16 + 12, Length(Bytes));
      Inc(Offset, (Length(Bytes) + 3) and not 3);
    end;
  finally
    Waiting.Free;
    Kept.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TReportFontSource'}
{$IFDEF MSWINDOWS}
{ every name the family AFamily has, in any language (맑은 고딕, Malgun Gothic); nil: there is no such family }
function NamesOfFamily(const AFamily: string): TArray<string>;
begin
  Result := nil;
  var Factory: IDWriteFactory;
  var Families: IDWriteFontCollection;
  var Family: IDWriteFontFamily;
  var Names: IDWriteLocalizedStrings;
  var Place: Cardinal;
  var IsThere: BOOL;
  if Failed(DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, IDWriteFactory, Factory)) or
    Failed(Factory.GetSystemFontCollection(Families, False)) or
    Failed(Families.FindFamilyName(PWideChar(AFamily), Place, IsThere)) or not IsThere or
    Failed(Families.GetFontFamily(Place, Family)) or Failed(Family.GetFamilyNames(Names)) then
    Exit;

  for var I := 0 to Integer(Names.GetCount) - 1 do
  begin
    var Size: Cardinal;
    if Failed(Names.GetStringLength(I, Size)) then
      Continue;
    { the last character is the zero }
    var Text: TArray<Char>;
    SetLength(Text, Size + 1);
    if Succeeded(Names.GetString(I, PWideChar(@Text[0]), Size + 1)) then
      Result := Result + [string(PChar(@Text[0]))];
  end;
end;

{ a font of GDI's, chosen by one of ANames; what GDI chose must be one of them. 0: it has none }
function FontNamed(ASurface: HDC; const ANames: TArray<string>; ABold, AItalic: Boolean): HFONT;
begin
  for var Asked in ANames do
  begin
    var Description := Default(LOGFONTW);
    Description.lfHeight := -1000;
    Description.lfWeight := if ABold then 700 else 400;
    Description.lfItalic := Ord(AItalic);
    Description.lfCharSet := DEFAULT_CHARSET;
    Description.lfOutPrecision := OUT_TT_ONLY_PRECIS;
    var FaceName := Copy(Asked, 1, 31);
    if FaceName <> '' then
      Move(FaceName[1], Description.lfFaceName, Length(FaceName) * SizeOf(Char));

    Result := CreateFontIndirect(@Description);
    var Before := SelectObject(ASurface, Result);
    { GDI answers a missing family with another: the name it chose tells }
    var Chosen: array[0..63] of Char;
    FillChar(Chosen, SizeOf(Chosen), 0);
    GetTextFace(ASurface, 64, @Chosen[0]);
    SelectObject(ASurface, Before);
    for var Known in ANames do
      if SameText(string(PChar(@Chosen[0])), Copy(Known, 1, 31)) then
        Exit;
    DeleteObject(Result);
  end;
  Result := 0;
end;

function TReportFontSource.LoadTables(const AFamily: string; ABold, AItalic: Boolean): TDictionary<string, TBytes>;
begin
  Result := nil;
  var Surface := CreateCompatibleDC(0);
  var Font := FontNamed(Surface, [AFamily], ABold, AItalic);
  { a family has a name in more than one language, and it depends on Windows' own which GDI knows and gives back }
  if Font = 0 then
    Font := FontNamed(Surface, NamesOfFamily(AFamily), ABold, AItalic);
  if Font = 0 then
  begin
    DeleteDC(Surface);
    Exit;
  end;

  var Before := SelectObject(Surface, Font);
  try
    Result := TDictionary<string, TBytes>.Create;
    for var Tag in TArray<string>.Create('head', 'hhea', 'hmtx', 'maxp', 'cmap', 'glyf', 'loca', 'OS/2', 'name', 'cvt ',
      'fpgm', 'prep') do
    begin
      var Number := Ord(Tag[1]) or (Ord(Tag[2]) shl 8) or (Ord(Tag[3]) shl 16) or (Ord(Tag[4]) shl 24);
      var Size := GetFontData(Surface, Cardinal(Number), 0, nil, 0);
      if (Size = Cardinal(GDI_ERROR)) or (Size = 0) then
        Continue;
      var Bytes: TBytes;
      SetLength(Bytes, Size);
      GetFontData(Surface, Cardinal(Number), 0, @Bytes[0], Size);
      Result.Add(Tag, Bytes);
    end;

    for var Tag in TArray<string>.Create('head', 'hhea', 'hmtx', 'maxp', 'cmap', 'glyf', 'loca') do
      if not Result.ContainsKey(Tag) then
      begin
        FreeAndNil(Result);
        Exit;
      end;
  finally
    SelectObject(Surface, Before);
    DeleteObject(Font);
    DeleteDC(Surface);
  end;
end;

function TReportFontSource.LoadSubstitute(ABold, AItalic: Boolean; out AFamily: string): TDictionary<string, TBytes>;
begin
  AFamily := 'Arial';
  Result := LoadTables(AFamily, ABold, AItalic);
end;
{$ELSE}
{ nil: without the tables a face is read from }
function TablesOf(const AFace: TFontFileFace): TDictionary<string, TBytes>;
begin
  Result := ReadFontTables(AFace, ['head', 'hhea', 'hmtx', 'maxp', 'cmap', 'glyf', 'loca', 'OS/2', 'name', 'cvt ',
    'fpgm', 'prep']);
  if not TReportFace.HasOutlines(Result) then
    FreeAndNil(Result);
end;

function TReportFontSource.LoadTables(const AFamily: string; ABold, AItalic: Boolean): TDictionary<string, TBytes>;
begin
  var Face: TFontFileFace;
  Result := if FindFontFace(AFamily, ABold, AItalic, True, Face) then TablesOf(Face) else nil;
end;

function TReportFontSource.LoadSubstitute(ABold, AItalic: Boolean; out AFamily: string): TDictionary<string, TBytes>;
begin
  { the Korean ones that Linux distributions have with TrueType outlines, by their look nearest first }
  for var Family in TArray<string>.Create('NanumGothic', '나눔고딕', 'Noto Sans KR', 'NanumBarunGothic', 'UnDotum', 'Baekmuk Gulim') do
  begin
    AFamily := Family;
    Result := LoadTables(Family, ABold, AItalic);
    if Result <> nil then
      Exit;
  end;

  Result := nil;
  var Face: TFontFileFace;
  if FindFontFaceWith($AC00 {가}, ABold, AItalic, Face) or FindFontFaceWith(Ord('A'), ABold, AItalic, Face) then
  begin
    AFamily := Face.Family;
    Result := TablesOf(Face);
  end;
end;
{$ENDIF}
{$ENDREGION}

{$REGION 'TReportFonts'}
constructor TReportFonts.Create(ASource: TReportFontSource);
begin
  inherited Create;
  FFaces := TObjectDictionary<string, TReportFace>.Create([doOwnsValues]);
  FSource := if ASource <> nil then ASource else TReportFontSource.Create;
  FSubstituted := TStringList.Create;
end;

destructor TReportFonts.Destroy;
begin
  FSubstituted.Free;
  FSource.Free;
  FFaces.Free;
  inherited;
end;

function TReportFonts.Face(const AFamily: string; ABold, AItalic: Boolean): TReportFace;
begin
  var Key := Format('%s|%d|%d', [LowerCase(AFamily), Ord(ABold), Ord(AItalic)]);
  if FFaces.TryGetValue(Key, Result) then
    Exit;
  if (FSubstituted.IndexOf(AFamily) >= 0) and not SameText(AFamily, ReportFallbackFamily) then
    Exit(Face(ReportFallbackFamily, ABold, AItalic));

  var Tables := FSource.LoadTables(AFamily, ABold, AItalic);
  if Tables = nil then
  begin
    if SameText(AFamily, ReportFallbackFamily) then
    begin
      { a computer without the Korean font }
      var Family: string;
      Tables := FSource.LoadSubstitute(ABold, AItalic, Family);
      if Tables = nil then
        raise EReportFont.CreateFmt(SRes(@SReportNoFont), [AFamily]);
      Result := TReportFace.Create(Family, ABold, AItalic, Tables);
      FFaces.Add(Key, Result);
      {$IFDEF LINUX}
      if FSubstituted.IndexOf(AFamily) < 0 then
        FSubstituted.Add(AFamily);
      {$ENDIF}
      Exit;
    end;
    FSubstituted.Add(AFamily);
    Exit(Face(ReportFallbackFamily, ABold, AItalic));
  end;

  Result := TReportFace.Create(AFamily, ABold, AItalic, Tables);
  FFaces.Add(Key, Result);
end;

function TReportFonts.Fallback: string;
begin
  Result := Face(ReportFallbackFamily, False, False).Family;
end;

function TReportFonts.FaceFor(AFace: TReportFace; ACharacter: Cardinal): TReportFace;
begin
  if (ACharacter < 32) or (AFace.GlyphOf(ACharacter) <> 0) then
    Exit(AFace);
  for var Family in TArray<string>.Create(ReportFallbackFamily, 'Segoe UI Symbol'{$IFDEF LINUX}, 'DejaVu Sans',
    'Noto Sans Symbols2', 'Noto Sans Symbols'{$ENDIF}) do
  begin
    {$IFDEF LINUX}
    { what nobody asked for is not told as replaced }
    var Installed: TFontFileFace;
    if (FSource.ClassType = TReportFontSource) and (Family <> ReportFallbackFamily) and
      not FindFontFace(Family, AFace.Bold, AFace.Italic, True, Installed) then
      Continue;
    {$ENDIF}
    Result := Face(Family, AFace.Bold, AFace.Italic);
    if Result.GlyphOf(ACharacter) <> 0 then
      Exit;
  end;
  Result := AFace;
end;
{$ENDREGION}

var
  ReportingFontsResStrings: array[0..0] of TResStringItem;

initialization
  ReportingFontsResStrings[0].Res := @SReportNoFont; ReportingFontsResStrings[0].Name := 'SReportNoFont';
  RegisterLangStrings('Reporting.Fonts', ReportingFontsResStrings);

finalization
  UnregisterLangStrings(ReportingFontsResStrings);

end.
