unit System.Internal.FontFiles;

{ The fonts of a computer without GDI: the TrueType and OpenType files in its font folders, found by family name, and
  their tables. No library is needed (fontconfig, FreeType), so a server without a desktop has it too.
  On Linux the folders are "fonts" beside the program, $XDG_DATA_HOME/fonts (~/.local/share/fonts), ~/.fonts and "fonts"
  under each of $XDG_DATA_DIRS (/usr/local/share, /usr/share). They are read once, at the first question: a font that is
  installed later is seen when the program starts again. Every function may be called from any thread. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

type
  TFontFileFace = record
    FileName: string;
    { where its table directory begins: a collection (.ttc) has several faces }
    Place: Cardinal;
    { the first of its names }
    Family: string;
    { 400 regular, 700 bold }
    Weight: Integer;
    { 5 is normal, less is condensed }
    Width: Integer;
    IsItalic: Boolean;
    { TrueType outlines (glyf); False: PostScript ones (CFF), which a report cannot embed }
    HasOutlines: Boolean;
  end;

  { the heights GDI gives a font, in pixels }
  TFontFileMetrics = record
    Ascent, Descent, ExternalLeading: Integer;
  end;

{ The face of the family that is nearest to what is asked for; ABold and AItalic may still have to be simulated (see
  Weight and IsItalic). False: there is no such family. A family of the same widths stands in for a missing one of
  Windows' (Liberation Sans for Arial, Carlito for Calibri). AWithOutlines: only a face with TrueType outlines }
function FindFontFace(const AFamily: string; ABold, AItalic, AWithOutlines: Boolean; out AFace: TFontFileFace): Boolean;
{ any face with TrueType outlines that has the character, a sans-serif one if there is }
function FindFontFaceWith(ACharacter: Cardinal; ABold, AItalic: Boolean; out AFace: TFontFileFace): Boolean;
{ The tables that the face has of ATags ('head', 'cvt '), for the caller to free. A file that cannot be read has none }
function ReadFontTables(const AFace: TFontFileFace; const ATags: array of string): TDictionary<string, TBytes>;
{ the ten digits' widths together, in pixels, at a type size of APixels: as GDI draws them }
function FontDigitPixels(const AFace: TFontFileFace; APixels: Integer; ABold: Boolean): Integer;
function FontMetricsOf(const AFace: TFontFileFace; APixels: Integer): TFontFileMetrics;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.IOUtils,
  System.Math,
  System.SyncObjs;
{$ENDREGION}

type
  TFontFiles = class
  strict private
    FFaces: TList<TFontFileFace>;
    { the places in FFaces, by the family's name in small letters }
    FByName: TObjectDictionary<string, TList<Integer>>;
    procedure AddFolder(const AFolder: string);
    procedure AddFile(const AFileName: string);
    procedure AddFace(AStream: TStream; const AFileName: string; APlace: Cardinal);
  public
    constructor Create;
    destructor Destroy; override;
    function Find(const AFamily: string; ABold, AItalic, AWithOutlines: Boolean; out AFace: TFontFileFace): Boolean;
    property Faces: TList<TFontFileFace> read FFaces;
  end;

var
  FontsLock: TCriticalSection;
  Fonts: TFontFiles;

{$REGION 'reading'}
function WordAt(const ABytes: TBytes; AOffset: Int64): Word;
begin
  if (AOffset < 0) or (AOffset + 1 >= Length(ABytes)) then
    Exit(0);
  Result := (ABytes[AOffset] shl 8) or ABytes[AOffset + 1];
end;

function CardinalAt(const ABytes: TBytes; AOffset: Int64): Cardinal;
begin
  Result := (Cardinal(WordAt(ABytes, AOffset)) shl 16) or WordAt(ABytes, AOffset + 2);
end;

{ nil: the stream has not so much }
function BytesAt(AStream: TStream; APlace, ASize: Int64): TBytes;
begin
  Result := nil;
  if (APlace < 0) or (ASize <= 0) or (APlace + ASize > AStream.Size) then
    Exit;
  SetLength(Result, ASize);
  AStream.Position := APlace;
  AStream.ReadBuffer(Result[0], ASize);
end;

{ the table directory: its entries of 16 bytes }
function DirectoryAt(AStream: TStream; APlace: Cardinal): TBytes;
begin
  var Head := BytesAt(AStream, APlace, 12);
  Result := BytesAt(AStream, Int64(APlace) + 12, WordAt(Head, 4) * 16);
end;

function TableOf(AStream: TStream; const ADirectory: TBytes; const ATag: string): TBytes;
begin
  Result := nil;
  for var I := 0 to Length(ADirectory) div 16 - 1 do
    if TEncoding.ANSI.GetString(ADirectory, I * 16, 4) = ATag then
      Exit(BytesAt(AStream, CardinalAt(ADirectory, I * 16 + 8), CardinalAt(ADirectory, I * 16 + 12)));
end;

function HasTable(const ADirectory: TBytes; const ATag: string): Boolean;
begin
  Result := False;
  for var I := 0 to Length(ADirectory) div 16 - 1 do
    if TEncoding.ANSI.GetString(ADirectory, I * 16, 4) = ATag then
      Exit(True);
end;

{ the family's names, in every language the face has them (1), and that of the whole typographic family (16) }
function FamilyNames(const ANames: TBytes): TArray<string>;
begin
  Result := nil;
  for var I := 0 to WordAt(ANames, 2) - 1 do
  begin
    var Entry := 6 + I * 12;
    { Unicode's and Windows' are UTF-16; the old Macintosh ones say the same once more }
    if not (WordAt(ANames, Entry) in [0, 3]) or not (WordAt(ANames, Entry + 6) in [1, 16]) then
      Continue;
    var Size := WordAt(ANames, Entry + 8);
    var Start := WordAt(ANames, 4) + WordAt(ANames, Entry + 10);
    if (Size = 0) or (Start + Size > Length(ANames)) then
      Continue;
    var Name := TEncoding.BigEndianUnicode.GetString(ANames, Start, Size);
    var IsKnown := False;
    for var Known in Result do
      IsKnown := IsKnown or SameText(Known, Name);
    if not IsKnown then
      Result := Result + [Name];
  end;
end;

{ has the character map a glyph for it? }
function MapsCharacter(const AMap: TBytes; ACharacter: Cardinal): Boolean;
begin
  Result := False;
  for var I := 0 to WordAt(AMap, 2) - 1 do
  begin
    if not (WordAt(AMap, 4 + I * 8) in [0, 3]) then
      Continue;
    var Start: Int64 := CardinalAt(AMap, 8 + I * 8);
    if WordAt(AMap, Start) = 12 then
    begin
      for var J := 0 to Min(Int64(CardinalAt(AMap, Start + 12)), Length(AMap) div 12) - 1 do
        if (ACharacter >= CardinalAt(AMap, Start + 16 + J * 12)) and (ACharacter <= CardinalAt(AMap, Start + 20 + J * 12)) then
          Exit(True);
    end
    else if (WordAt(AMap, Start) = 4) and (ACharacter < $FFFF) then
    begin
      var Segments := WordAt(AMap, Start + 6);
      for var J := 0 to Segments div 2 - 1 do
        if ACharacter <= WordAt(AMap, Start + 14 + J * 2) then
        begin
          if ACharacter >= WordAt(AMap, Start + 16 + Segments + J * 2) then
            Exit(True);
          Break;
        end;
    end;
  end;
end;

{ the glyph of a character below $FFFF, by the map of format 4 that every text font has; 0: none }
function GlyphOf(const AMap: TBytes; ACharacter: Word): Integer;
begin
  Result := 0;
  for var I := 0 to WordAt(AMap, 2) - 1 do
  begin
    var Start: Int64 := CardinalAt(AMap, 8 + I * 8);
    if not (WordAt(AMap, 4 + I * 8) in [0, 3]) or (WordAt(AMap, Start) <> 4) then
      Continue;
    var Segments := WordAt(AMap, Start + 6);
    for var J := 0 to Segments div 2 - 1 do
    begin
      if ACharacter > WordAt(AMap, Start + 14 + J * 2) then
        Continue;
      var First := WordAt(AMap, Start + 16 + Segments + J * 2);
      if ACharacter < First then
        Break;
      var Delta := WordAt(AMap, Start + 16 + Segments * 2 + J * 2);
      var RangePlace := Start + 16 + Segments * 3 + J * 2;
      var RangeOffset := WordAt(AMap, RangePlace);
      if RangeOffset = 0 then
        Exit((ACharacter + Delta) and $FFFF);
      Result := WordAt(AMap, RangePlace + RangeOffset + (ACharacter - First) * 2);
      if Result <> 0 then
        Result := (Result + Delta) and $FFFF;
      Exit;
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TFontFiles'}
function FontFolders: TArray<string>;
begin
  Result := [TPath.Combine(ExtractFilePath(ParamStr(0)), 'fonts')];
  {$IFDEF MSWINDOWS}
  Result := Result + [TPath.Combine(GetEnvironmentVariable('SystemRoot'), 'Fonts')];
  {$ELSE}
  var Home := GetEnvironmentVariable('HOME');
  var Own := GetEnvironmentVariable('XDG_DATA_HOME');
  if (Own = '') and (Home <> '') then
    Own := TPath.Combine(Home, '.local/share');
  if Own <> '' then
    Result := Result + [TPath.Combine(Own, 'fonts')];
  if Home <> '' then
    Result := Result + [TPath.Combine(Home, '.fonts')];
  var Shared := GetEnvironmentVariable('XDG_DATA_DIRS');
  if Shared = '' then
    Shared := '/usr/local/share:/usr/share';
  for var Folder in Shared.Split([':']) do
    if Folder <> '' then
      Result := Result + [TPath.Combine(Folder, 'fonts')];
  {$ENDIF}
end;

constructor TFontFiles.Create;
begin
  inherited Create;
  FFaces := TList<TFontFileFace>.Create;
  FByName := TObjectDictionary<string, TList<Integer>>.Create([doOwnsValues]);
  for var Folder in FontFolders do
    AddFolder(Folder);
end;

destructor TFontFiles.Destroy;
begin
  FByName.Free;
  FFaces.Free;
  inherited;
end;

procedure TFontFiles.AddFolder(const AFolder: string);
begin
  if not TDirectory.Exists(AFolder) then
    Exit;
  var Names: TArray<string> := nil;
  try
    for var Name in TDirectory.GetFiles(AFolder, '*', TSearchOption.soAllDirectories) do
    begin
      var Extension := LowerCase(ExtractFileExt(Name));
      if (Extension = '.ttf') or (Extension = '.otf') or (Extension = '.ttc') or (Extension = '.otc') then
        Names := Names + [Name];
    end;
  except
    { a folder this user may not read has no fonts for them }
    on Error: EInOutError do
      Names := nil;
  end;
  { the same choice on every computer that has the same files }
  TArray.Sort<string>(Names);
  for var Name in Names do
    AddFile(Name);
end;

procedure TFontFiles.AddFile(const AFileName: string);
begin
  try
    var Stream := autofree TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
    var Head := BytesAt(Stream, 0, 12);
    if CardinalAt(Head, 0) <> $74746366 {'ttcf'} then
      AddFace(Stream, AFileName, 0)
    else
    begin
      var Places := BytesAt(Stream, 12, Int64(Min(CardinalAt(Head, 8), 256)) * 4);
      for var I := 0 to Length(Places) div 4 - 1 do
        AddFace(Stream, AFileName, CardinalAt(Places, I * 4));
    end;
  except
    { a broken file, or one that may not be read: the others are still there }
    on Error: EStreamError do
      Exit;
    on Error: EInOutError do
      Exit;
  end;
end;

procedure TFontFiles.AddFace(AStream: TStream; const AFileName: string; APlace: Cardinal);
begin
  var Directory := DirectoryAt(AStream, APlace);
  var Names := FamilyNames(TableOf(AStream, Directory, 'name'));
  if Names = nil then
    Exit;

  var Face := Default(TFontFileFace);
  Face.FileName := AFileName;
  Face.Place := APlace;
  Face.Family := Names[0];
  Face.Weight := 400;
  Face.Width := 5;
  Face.HasOutlines := HasTable(Directory, 'glyf') and HasTable(Directory, 'loca');
  var Os2 := TableOf(AStream, Directory, 'OS/2');
  if Length(Os2) >= 64 then
  begin
    Face.Weight := WordAt(Os2, 4);
    Face.Width := WordAt(Os2, 6);
    Face.IsItalic := WordAt(Os2, 62) and 1 <> 0;
  end
  else
  begin
    var Style := WordAt(TableOf(AStream, Directory, 'head'), 44);
    Face.Weight := if Style and 1 <> 0 then 700 else 400;
    Face.IsItalic := Style and 2 <> 0;
  end;

  FFaces.Add(Face);
  for var Name in Names do
  begin
    var Places: TList<Integer>;
    if not FByName.TryGetValue(LowerCase(Name), Places) then
    begin
      Places := TList<Integer>.Create;
      FByName.Add(LowerCase(Name), Places);
    end;
    Places.Add(FFaces.Count - 1);
  end;
end;

{ how far a face is from what is asked for }
function DistanceOf(const AFace: TFontFileFace; ABold, AItalic: Boolean): Integer;
begin
  Result := Abs(AFace.Weight - (if ABold then 700 else 400)) + Abs(AFace.Width - 5) * 2000 +
    (if AFace.IsItalic <> AItalic then 1000 else 0);
end;

function TFontFiles.Find(const AFamily: string; ABold, AItalic, AWithOutlines: Boolean; out AFace: TFontFileFace): Boolean;
begin
  Result := False;
  var Places: TList<Integer>;
  if not FByName.TryGetValue(LowerCase(AFamily), Places) then
    Exit;
  for var Place in Places do
    if (FFaces[Place].HasOutlines or not AWithOutlines) and
      (not Result or (DistanceOf(FFaces[Place], ABold, AItalic) < DistanceOf(AFace, ABold, AItalic))) then
    begin
      AFace := FFaces[Place];
      Result := True;
    end;
end;

{ under FontsLock }
function AllFonts: TFontFiles;
begin
  if Fonts = nil then
    Fonts := TFontFiles.Create;
  Result := Fonts;
end;
{$ENDREGION}

function FindFontFace(const AFamily: string; ABold, AItalic, AWithOutlines: Boolean; out AFace: TFontFileFace): Boolean;
const
  { made to have the widths of the first }
  SameWidths: array[0..5] of array[0..2] of string = (
    ('Arial', 'Liberation Sans', 'Arimo'),
    ('Times New Roman', 'Liberation Serif', 'Tinos'),
    ('Courier New', 'Liberation Mono', 'Cousine'),
    ('Calibri', 'Carlito', ''),
    ('Cambria', 'Caladea', ''),
    ('Georgia', 'Gelasio', ''));
begin
  AFace := Default(TFontFileFace);
  FontsLock.Enter;
  try
    Result := AllFonts.Find(AFamily, ABold, AItalic, AWithOutlines, AFace);
    for var I := 0 to High(SameWidths) do
      if not Result and SameText(SameWidths[I][0], AFamily) then
        Result := AllFonts.Find(SameWidths[I][1], ABold, AItalic, AWithOutlines, AFace) or
          AllFonts.Find(SameWidths[I][2], ABold, AItalic, AWithOutlines, AFace);
  finally
    FontsLock.Leave;
  end;
end;

function FindFontFaceWith(ACharacter: Cardinal; ABold, AItalic: Boolean; out AFace: TFontFileFace): Boolean;
begin
  AFace := Default(TFontFileFace);
  Result := False;
  var Faces: TArray<TFontFileFace>;
  FontsLock.Enter;
  try
    Faces := AllFonts.Faces.ToArray;
  finally
    FontsLock.Leave;
  end;

  var Nearest := MaxInt;
  for var Face in Faces do
  begin
    var Name := LowerCase(Face.Family);
    var Distance := DistanceOf(Face, ABold, AItalic) +
      (if Name.Contains('gothic') or Name.Contains('sans') then 0 else 100000);
    if not Face.HasOutlines or (Distance >= Nearest) then
      Continue;
    var Tables := autofree ReadFontTables(Face, ['cmap']);
    var Map: TBytes;
    if not Tables.TryGetValue('cmap', Map) or not MapsCharacter(Map, ACharacter) then
      Continue;
    AFace := Face;
    Nearest := Distance;
    Result := True;
  end;
end;

function ReadFontTables(const AFace: TFontFileFace; const ATags: array of string): TDictionary<string, TBytes>;
begin
  Result := TDictionary<string, TBytes>.Create;
  try
    var Stream := autofree TFileStream.Create(AFace.FileName, fmOpenRead or fmShareDenyNone);
    var Directory := DirectoryAt(Stream, AFace.Place);
    for var Tag in ATags do
    begin
      var Table := TableOf(Stream, Directory, Tag);
      if Table <> nil then
        Result.AddOrSetValue(Tag, Table);
    end;
  except
    { gone since the folders were read }
    on Error: EStreamError do
      Result.Clear;
    on Error: EInOutError do
      Result.Clear;
  end;
end;

{ AUnits of the em at a type size, in whole pixels }
function PixelsOf(AUnits, APixels, AUnitsPerEm: Integer): Integer;
begin
  Result := Floor(AUnits * APixels / AUnitsPerEm + 0.5);
end;

function FontDigitPixels(const AFace: TFontFileFace; APixels: Integer; ABold: Boolean): Integer;
begin
  Result := 0;
  var Tables := autofree ReadFontTables(AFace, ['head', 'hhea', 'hmtx', 'cmap', 'hdmx']);
  var Head, HorizontalHeader, Metrics, Map, Device: TBytes;
  if not Tables.TryGetValue('head', Head) or not Tables.TryGetValue('hhea', HorizontalHeader) or
    not Tables.TryGetValue('hmtx', Metrics) or not Tables.TryGetValue('cmap', Map) then
    Exit;
  var UnitsPerEm := Max(WordAt(Head, 18), 1);
  var LastWidth := Max(WordAt(HorizontalHeader, 34), 1) - 1;

  { the widths its maker worked out for this very size, if there are }
  var Record_: Int64 := -1;
  if Tables.TryGetValue('hdmx', Device) then
    for var I := 0 to WordAt(Device, 2) - 1 do
    begin
      var Place := 8 + Int64(CardinalAt(Device, 4)) * I;
      if (Place < Length(Device)) and (Device[Place] = APixels) then
        Record_ := Place + 2;
    end;

  for var Digit := Ord('0') to Ord('9') do
  begin
    var Glyph := GlyphOf(Map, Digit);
    if (Record_ >= 0) and (Record_ + Glyph < Length(Device)) then
      Inc(Result, Device[Record_ + Glyph])
    else
      Inc(Result, PixelsOf(WordAt(Metrics, Min(Glyph, LastWidth) * 4), APixels, UnitsPerEm));
    { made bold by drawing it twice, a pixel apart }
    if ABold and (AFace.Weight < 600) then
      Inc(Result);
  end;
end;

function FontMetricsOf(const AFace: TFontFileFace; APixels: Integer): TFontFileMetrics;
begin
  Result := Default(TFontFileMetrics);
  var Tables := autofree ReadFontTables(AFace, ['head', 'hhea', 'OS/2', 'VDMX']);
  var Head, HorizontalHeader, Os2, Device: TBytes;
  if not Tables.TryGetValue('head', Head) or not Tables.TryGetValue('hhea', HorizontalHeader) then
    Exit;
  var UnitsPerEm := Max(WordAt(Head, 18), 1);
  var Ascent: Integer := SmallInt(WordAt(HorizontalHeader, 4));
  var Descent: Integer := -SmallInt(WordAt(HorizontalHeader, 6));
  var LineGap: Integer := SmallInt(WordAt(HorizontalHeader, 8));
  if Tables.TryGetValue('OS/2', Os2) and (Length(Os2) >= 78) and (WordAt(Os2, 74) + WordAt(Os2, 76) > 0) then
  begin
    LineGap := Max(0, LineGap - ((WordAt(Os2, 74) + WordAt(Os2, 76)) - (Ascent + Descent)));
    Ascent := WordAt(Os2, 74);
    Descent := WordAt(Os2, 76);
  end;
  Result.Ascent := PixelsOf(Ascent, APixels, UnitsPerEm);
  Result.Descent := PixelsOf(Descent, APixels, UnitsPerEm);
  Result.ExternalLeading := PixelsOf(LineGap, APixels, UnitsPerEm);

  { the heights worked out for this very size, for dots as wide as they are high }
  if not Tables.TryGetValue('VDMX', Device) then
    Exit;
  var Ratios := WordAt(Device, 4);
  for var I := 0 to Ratios - 1 do
  begin
    var Ratio := 6 + I * 4;
    if Ratio + 3 >= Length(Device) then
      Exit;
    { 0 0 0: for every shape }
    var IsAny := (Device[Ratio + 1] = 0) and (Device[Ratio + 2] = 0) and (Device[Ratio + 3] = 0);
    if not IsAny and not ((Device[Ratio + 1] = 1) and (Device[Ratio + 2] <= 1) and (Device[Ratio + 3] >= 1)) then
      Continue;
    var Group := WordAt(Device, 6 + Ratios * 4 + I * 2);
    for var J := 0 to WordAt(Device, Group) - 1 do
      if WordAt(Device, Group + 4 + J * 6) = APixels then
      begin
        Result.Ascent := SmallInt(WordAt(Device, Group + 6 + J * 6));
        Result.Descent := -SmallInt(WordAt(Device, Group + 8 + J * 6));
      end;
    Exit;
  end;
end;

initialization
  FontsLock := TCriticalSection.Create;

finalization
  FreeAndNil(Fonts);
  FreeAndNil(FontsLock);

end.
