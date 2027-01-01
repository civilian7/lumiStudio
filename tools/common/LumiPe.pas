unit LumiPe;

{ Imports and exports of PE files (executables, .fpl packages), to check at
  build time what Windows would otherwise find only when the program starts
  (0xC0000139, entry point not found). Of ELF files (Linux' packages, lib<name>.so) the exports: ReadExports and
  PackageUnitNames, on every system. }

interface

uses
  SysUtils, Classes, IOUtils;

type
  TPeImport = record
    Module, Name: string;
  end;
  TPeImports = array of TPeImport;

  { what a PE file's headers say: the code, the data (initialized and not), the debug information kept in the file
    and the stack reserved for the main thread, in bytes }
  TPeSizes = record
    Code, Data, Debug, Stack: Int64;
    { IMAGE_SUBSYSTEM_...: 2 windows, 3 a console }
    Subsystem: Integer;
  end;

{ AFileName's sizes, its headers only read; False when it is not a 64-bit PE file or cannot be read }
function ReadPeSizes(const AFileName: string; out ASizes: TPeSizes): Boolean;
{ AFileName is a Windows program with a console (its subsystem); False for one with windows of its own, and when it is
  not a 64-bit PE file or cannot be read }
function IsConsoleProgram(const AFileName: string): Boolean;
{ by-name imports (ordinal imports are left out) }
function ReadImports(const AFileName: string): TPeImports;
{ the modules it imports, each once: ordinal imports' too; ADelayed the ones it loads at the first call (the delay
  import directory) }
function ReadImportModules(const AFileName: string; out ADelayed: TStringArray): TStringArray;
function ReadExports(const AFileName: string): TStringList;
{ Imports of AFileName from packages (*.fpl) that the package (in the first of
  APackageDirs that has it) does not export: "module: name". }
function MissingPackageImports(const AFileName: string; const APackageDirs: array of string): TStringArray;
{ a file Linux runs or loads: by its first bytes }
function IsElfFile(const AFileName: string): Boolean;
{ The shared libraries an x86-64 ELF file is linked with (DT_NEEDED: librtl.so, libc.so.6), in the file's order; nil when it
  is none, or needs none. }
function ElfNeeded(const AFileName: string): TArray<string>;
{ The units compiled into a package (.fpl, .so), upper case, read from the names it exports (a package exports all its
  symbols: UNIT_$$_NAME, RTTI_$UNIT_$$_NAME, INIT$_$UNIT ...) - the ones it contains and the ones the compiler put in
  without being told (note 13005: used, not in a required package). A unit that exports nothing (types and
  constants only) is not seen. }
function PackageUnitNames(const AFileName: string): TStringList;

implementation

type
  TSection = record
    VirtualAddress, Size, RawOffset: Cardinal;
  end;

  TPeImage = record
    Bytes: TBytes;
    Sections: array of TSection;
    DataDirectory: Integer;  { offset of the first data directory }
    function Offset(ARva: Cardinal): Integer;
    function Text(AOffset: Integer): string;
    function U16(AOffset: Integer): Word;
    function U32(AOffset: Integer): Cardinal;
    function U64(AOffset: Integer): UInt64;
  end;

function IsElfFile(const AFileName: string): Boolean;
begin
  var Stream := autofree TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  var Mark: Cardinal := 0;
  Result := (Stream.Read(Mark, 4) = 4) and (Mark = $464C457F);
end;

{ a damaged file's offsets point anywhere }
procedure CheckInside(const ABytes: TBytes; AOffset, ASize: Integer);
begin
  if (AOffset < 0) or (Int64(AOffset) + ASize > Length(ABytes)) then
    raise EStreamError.Create('not a whole program or package file');
end;

function TPeImage.U16(AOffset: Integer): Word;
begin
  CheckInside(Bytes, AOffset, 2);
  Move(Bytes[AOffset], Result, 2);
end;

function TPeImage.U32(AOffset: Integer): Cardinal;
begin
  CheckInside(Bytes, AOffset, 4);
  Move(Bytes[AOffset], Result, 4);
end;

function TPeImage.U64(AOffset: Integer): UInt64;
begin
  CheckInside(Bytes, AOffset, 8);
  Move(Bytes[AOffset], Result, 8);
end;

function TPeImage.Offset(ARva: Cardinal): Integer;
begin
  for var Section in Sections do
    if (ARva >= Section.VirtualAddress) and (ARva < Section.VirtualAddress + Section.Size) then
      Exit(ARva - Section.VirtualAddress + Section.RawOffset);
  Result := -1;
end;

function TPeImage.Text(AOffset: Integer): string;
begin
  CheckInside(Bytes, AOffset, 0);
  var Stop := AOffset;
  while (Stop < Length(Bytes)) and (Bytes[Stop] <> 0) do
    Stop += 1;
  Result := TEncoding.ASCII.GetString(Bytes, AOffset, Stop - AOffset);
end;

function LoadImage(const AFileName: string): TPeImage;
begin
  Result := Default(TPeImage);
  begin
    var Stream := autofree TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
    SetLength(Result.Bytes, Stream.Size);
    if Stream.Size > 0 then
      Stream.ReadBuffer(Result.Bytes[0], Stream.Size);
  end;
  var Header := Integer(Result.U32($3C));
  if (Result.U16(0) <> $5A4D) or (Result.U32(Header) <> $4550) then
    raise EStreamError.Create(AFileName + ' is not a program or package file');
  var SectionCount := Result.U16(Header + 6);
  var OptionalSize := Result.U16(Header + 20);
  { PE32+: the data directories follow 112 bytes of the optional header }
  Result.DataDirectory := Header + 24 + 112;
  SetLength(Result.Sections, SectionCount);
  for var Index := 0 to SectionCount - 1 do
  begin
    var Entry := Header + 24 + OptionalSize + Index * 40;
    var VirtualSize := Result.U32(Entry + 8);
    var RawSize := Result.U32(Entry + 16);
    Result.Sections[Index].VirtualAddress := Result.U32(Entry + 12);
    Result.Sections[Index].Size := if VirtualSize > RawSize then VirtualSize else RawSize;
    Result.Sections[Index].RawOffset := Result.U32(Entry + 20);
  end;
end;

function ReadPeSizes(const AFileName: string; out ASizes: TPeSizes): Boolean;
const
  HeaderBytes = 8192;
  { IMAGE_SCN_MEM_DISCARDABLE, IMAGE_SCN_MEM_READ alone: the debug sections (.reloc is discardable too) }
  Discardable = $02000000;
begin
  Result := False;
  ASizes := Default(TPeSizes);
  var Image := Default(TPeImage);
  try
    var Stream := autofree TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
    if Stream.Size < 1024 then
      Exit;
    SetLength(Image.Bytes, if Stream.Size < HeaderBytes then Stream.Size else HeaderBytes);
    Stream.ReadBuffer(Image.Bytes[0], Length(Image.Bytes));
  except
    { being written, or gone: no sizes }
    on E: EStreamError do
      Exit;
  end;
  var Header := Int64(Image.U32($3C));
  if (Image.U16(0) <> $5A4D) or (Header + 24 + 112 > Length(Image.Bytes)) or (Image.U32(Header) <> $4550) or
    (Image.U16(Header + 24) <> $20B) then
    Exit;
  var Optional := Header + 24;
  ASizes.Code := Image.U32(Optional + 4);
  ASizes.Data := Int64(Image.U32(Optional + 8)) + Image.U32(Optional + 12);
  ASizes.Stack := Image.U64(Optional + 72);
  ASizes.Subsystem := Image.U16(Optional + 68);
  for var Index := 0 to Image.U16(Header + 6) - 1 do
  begin
    var Entry := Optional + Image.U16(Header + 20) + Index * 40;
    if Entry + 40 > Length(Image.Bytes) then
      Break;
    if (Image.U32(Entry + 36) and Discardable <> 0) and (Image.Text(Entry) <> '.reloc') then
      ASizes.Debug := ASizes.Debug + Image.U32(Entry + 16);
  end;
  Result := True;
end;

function IsConsoleProgram(const AFileName: string): Boolean;
begin
  var Sizes: TPeSizes;
  Result := ReadPeSizes(AFileName, Sizes) and (Sizes.Subsystem = 3);
end;

function ReadImportModules(const AFileName: string; out ADelayed: TStringArray): TStringArray;
const
  { the data directories and the size of their entries }
  ImportDirectory = 1;
  DelayDirectory = 13;
begin
  Result := nil;
  ADelayed := nil;
  var Image := LoadImage(AFileName);
  var Address := Image.U32(Image.DataDirectory + ImportDirectory * 8);
  if Address <> 0 then
  begin
    var Descriptor := Image.Offset(Address);
    while (Descriptor >= 0) and (Image.U32(Descriptor + 12) <> 0) do
    begin
      Result += [Image.Text(Image.Offset(Image.U32(Descriptor + 12)))];
      Descriptor += 20;
    end;
  end;
  Address := Image.U32(Image.DataDirectory + DelayDirectory * 8);
  if Address <> 0 then
  begin
    var Descriptor := Image.Offset(Address);
    { attributes 1: relative addresses, as every 64-bit linker writes them }
    while (Descriptor >= 0) and (Image.U32(Descriptor) = 1) and (Image.U32(Descriptor + 4) <> 0) do
    begin
      ADelayed += [Image.Text(Image.Offset(Image.U32(Descriptor + 4)))];
      Descriptor += 32;
    end;
  end;
end;

function ReadImports(const AFileName: string): TPeImports;
begin
  Result := nil;
  var Image := LoadImage(AFileName);
  var Descriptor := Image.Offset(Image.U32(Image.DataDirectory + 8));
  if Descriptor < 0 then
    Exit;
  while Image.U32(Descriptor + 12) <> 0 do
  begin
    var Module := Image.Text(Image.Offset(Image.U32(Descriptor + 12)));
    var Lookup := Image.U32(Descriptor);
    if Lookup = 0 then
      Lookup := Image.U32(Descriptor + 16);
    var Thunk := Image.Offset(Lookup);
    while Image.U64(Thunk) <> 0 do
    begin
      var Value := Image.U64(Thunk);
      if Value shr 63 = 0 then
      begin
        var Import: TPeImport;
        Import.Module := Module;
        Import.Name := Image.Text(Image.Offset(Cardinal(Value and $7FFFFFFF)) + 2);
        Result += [Import];
      end;
      Thunk += 8;
    end;
    Descriptor += 20;
  end;
end;

{ the names an x86-64 ELF file defines for others (.dynsym); AData: the whole file }
procedure AddElfExports(const AData: TPeImage; ANames: TStringList);
const
  DynamicSymbols = 11;
  SymbolSize = 24;
begin
  var Size := Length(AData.Bytes);
  var Sections := Integer(AData.U64($28));
  var EntrySize := AData.U16($3A);
  var Count := AData.U16($3C);
  if (Sections <= 0) or (EntrySize < 64) or (Int64(Sections) + Int64(Count) * EntrySize > Size) then
    Exit;
  for var Index := 0 to Count - 1 do
  begin
    var Section := Sections + Index * EntrySize;
    if AData.U32(Section + 4) <> DynamicSymbols then
      Continue;
    var Symbols := AData.U64(Section + $18);
    var Bytes := AData.U64(Section + $20);
    var Link := AData.U32(Section + $28);
    if (Link >= Count) or (Symbols > UInt64(Size)) or (Bytes > UInt64(Size) - Symbols) then
      Exit;
    var Texts := AData.U64(Sections + Integer(Link) * EntrySize + $18);
    for var Symbol := 0 to Integer(Bytes div SymbolSize) - 1 do
    begin
      var Entry := Integer(Symbols) + Symbol * SymbolSize;
      var Name := Texts + AData.U32(Entry);
      { the section it is in; 0: another file's }
      if (AData.U16(Entry + 6) <> 0) and (Name < UInt64(Size)) then
        ANames.Add(AData.Text(Integer(Name)));
    end;
  end;
end;

function ElfNeeded(const AFileName: string): TArray<string>;
const
  DynamicSection = 6;
  NeededTag = 1;
  EntryBytes = 16;
begin
  Result := nil;
  if not IsElfFile(AFileName) then
    Exit;
  var Data: TPeImage;
  Data.Bytes := TFile.ReadAllBytes(AFileName);
  var Size := Length(Data.Bytes);
  if Size < 64 then
    Exit;
  var Sections := Integer(Data.U64($28));
  var HeaderSize := Data.U16($3A);
  var Count := Data.U16($3C);
  if (Sections <= 0) or (HeaderSize < 64) or (Int64(Sections) + Int64(Count) * HeaderSize > Size) then
    Exit;
  for var I := 0 to Count - 1 do
  begin
    var Section := Sections + I * HeaderSize;
    if Data.U32(Section + 4) <> DynamicSection then
      Continue;
    var Entries := Data.U64(Section + $18);
    var Bytes := Data.U64(Section + $20);
    var Link := Data.U32(Section + $28);
    if (Link >= Count) or (Entries > UInt64(Size)) or (Bytes > UInt64(Size) - Entries) then
      Exit;
    var Texts := Data.U64(Sections + Integer(Link) * HeaderSize + $18);
    for var K := 0 to Integer(Bytes div EntryBytes) - 1 do
    begin
      var Entry := Integer(Entries) + K * EntryBytes;
      var Name := Texts + Data.U64(Entry + 8);
      if (Data.U64(Entry) = NeededTag) and (Name < UInt64(Size)) then
        Result := Result + [Data.Text(Integer(Name))];
    end;
  end;
end;

function ReadExports(const AFileName: string): TStringList;
begin
  Result := TStringList.Create;
  Result.Sorted := True;
  Result.Duplicates := dupIgnore;
  Result.CaseSensitive := True;
  if IsElfFile(AFileName) then
  begin
    var Whole: TPeImage;
    Whole.Bytes := TFile.ReadAllBytes(AFileName);
    if Length(Whole.Bytes) >= 64 then
      AddElfExports(Whole, Result);
    Exit;
  end;
  var Image := LoadImage(AFileName);
  var Directory := Image.Offset(Image.U32(Image.DataDirectory));
  if Directory < 0 then
    Exit;
  var NameCount := Image.U32(Directory + 24);
  var Names := Image.Offset(Image.U32(Directory + 32));
  for var Index := 0 to Integer(NameCount) - 1 do
    Result.Add(Image.Text(Image.Offset(Image.U32(Names + 4 * Index))));
end;

{ a unit's name as the compiler mangles it: dotted, each part a letter or _ then letters, digits, _ }
function IsMangledUnitName(const AName: string): Boolean;
begin
  Result := False;
  if AName = '' then
    Exit;
  var PartStart := True;
  for var Character in AName do
  begin
    if Character = '.' then
    begin
      if PartStart then
        Exit;
      PartStart := True;
      Continue;
    end;
    if not (CharInSet(Character, ['A'..'Z', '_']) or (not PartStart and CharInSet(Character, ['0'..'9']))) then
      Exit;
    PartStart := False;
  end;
  Result := not PartStart;
end;

function PackageUnitNames(const AFileName: string): TStringList;
const
  UnitTables: array[0..3] of string = ('INIT$_$', 'FINALIZE$_$', 'THREADVARLIST$_$', 'RESSTRLIST$_$');
begin
  Result := TStringList.Create;
  Result.Sorted := True;
  Result.Duplicates := dupIgnore;
  var Exported := autofree ReadExports(AFileName);
  for var Name in Exported do
  begin
    { a specialization's symbols (their unit part is not a unit's name) }
    if Pos('$MGS', Name) > 0 then
      Continue;

    var UnitName := '';
    for var Table in UnitTables do
      if Name.StartsWith(Table) then
        UnitName := Copy(Name, Length(Table) + 1, MaxInt);
    if UnitName = '' then
    begin
      var Separator := Pos('_$$_', Name);
      if Separator = 0 then
        Continue;
      UnitName := Copy(Name, 1, Separator - 1);
      { a kind before the unit: RTTI_$, VMT_$, RESSTR_$, U_$ ... }
      var KindEnd := Pos('_$', UnitName);
      if (KindEnd > 1) and IsMangledUnitName(Copy(UnitName, 1, KindEnd - 1)) and
        (Pos('.', Copy(UnitName, 1, KindEnd - 1)) = 0) then
        UnitName := Copy(UnitName, KindEnd + 2, MaxInt);
    end;
    if IsMangledUnitName(UnitName) then
      Result.Add(UnitName);
  end;
end;

function MissingPackageImports(const AFileName: string; const APackageDirs: array of string): TStringArray;
begin
  Result := nil;
  var Packages := autofree TStringList.Create;
  Packages.OwnsObjects := True;
  for var Import in ReadImports(AFileName) do
  begin
    if not SameText(ExtractFileExt(Import.Module), '.fpl') then
      Continue;
    var Index := Packages.IndexOf(Import.Module);
    if Index < 0 then
    begin
      var PackageFile := '';
      for var Dir in APackageDirs do
        if (PackageFile = '') and FileExists(IncludeTrailingPathDelimiter(Dir) + Import.Module) then
          PackageFile := IncludeTrailingPathDelimiter(Dir) + Import.Module;
      if PackageFile = '' then
      begin
        Result += [$'{Import.Module}: the package is missing'];
        Index := Packages.AddObject(Import.Module, TStringList.Create);
      end
      else
        Index := Packages.AddObject(Import.Module, ReadExports(PackageFile));
    end;
    var Exported := TStringList(Packages.Objects[Index]);
    if (Exported.Count > 0) and (Exported.IndexOf(Import.Name) < 0) then
      Result += [$'{Import.Module}: {Import.Name}'];
  end;
end;

end.
