unit ElfFile;

{ An x86-64 ELF file (a Linux program or a shared object) read for the debugger: its sections by name, its symbols, its
  entry. Addresses are the file's own; a loaded module adds its bias. }

interface

uses
  SysUtils, Classes, Generics.Collections;

type
  TElfSection = record
    Name: string;
    IsPacked: Boolean;
    Kind, Link: Cardinal;
    Address, Offset, Size: UInt64;
  end;

  TElfFile = class
  private
    FStream: TFileStream;
    FSections: TArray<TElfSection>;
    FEntry, FLow, FHigh: UInt64;
    function Find(const AName: string): Integer;
    function Bytes(AIndex: Integer): TBytes;
  public
    destructor Destroy; override;
    { opens the file; False when it is not a 64-bit x86 ELF file or cannot be read. The file stays open until Free }
    function Open(const AFileName: string): Boolean;
    { a section's bytes; empty when there is none, or it has none in the file }
    function Section(const AName: string): TBytes;
    { the address a section is at; 0 when there is none }
    function SectionAddress(const AName: string): UInt64;
    { the names of the sections, in the file's order }
    function SectionNames: TArray<string>;
    { the address of the first symbol of this name that is defined here (case matters); 0 none }
    function Symbol(const AName: string): UInt64;
    { the addresses and sizes of the defined symbols whose name contains AText }
    function SymbolsWith(const AText: string): TArray<TPair<UInt64, UInt64>>;
    property Entry: UInt64 read FEntry;
    { the lowest address of what is loaded, and the first one after it }
    property LowAddress: UInt64 read FLow;
    property HighAddress: UInt64 read FHigh;
  end;

implementation

uses
  System.ZLib;

type
  THeader = packed record
    Ident: array[0..15] of Byte;
    Kind, Machine: Word;
    Version: Cardinal;
    Entry, ProgramOffset, SectionOffset: UInt64;
    Flags: Cardinal;
    Size, ProgramSize, ProgramCount, SectionSize, SectionCount, NameSection: Word;
  end;
  TProgramHeader = packed record
    Kind, Flags: Cardinal;
    Offset, Address, Physical, FileSize, MemorySize, Alignment: UInt64;
  end;
  TSectionHeader = packed record
    Name, Kind: Cardinal;
    Flags, Address, Offset, Size: UInt64;
    Link, Info: Cardinal;
    Alignment, EntrySize: UInt64;
  end;
  TSymbol = packed record
    Name: Cardinal;
    Info, Other: Byte;
    Section: Word;
    Value, Size: UInt64;
  end;
  PSymbol = ^TSymbol;

function TextAt(const AData: TBytes; AOffset: UInt64): RawByteString;
begin
  Result := '';
  if AOffset >= UInt64(Length(AData)) then
    Exit;
  var Stop := AOffset;
  while (Stop < UInt64(Length(AData))) and (AData[Stop] <> 0) do
    Inc(Stop);
  SetString(Result, PAnsiChar(@AData[AOffset]), Stop - AOffset);
end;

destructor TElfFile.Destroy;
begin
  FStream.Free;
  inherited Destroy;
end;

function TElfFile.Open(const AFileName: string): Boolean;
begin
  Result := False;
  FSections := nil;
  FreeAndNil(FStream);
  try
    FStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
    var Header: THeader;
    if FStream.Read(Header, SizeOf(Header)) <> SizeOf(Header) then
      Exit;
    if (PCardinal(@Header.Ident[0])^ <> $464C457F) or (Header.Ident[4] <> 2) or (Header.Machine <> 62) then
      Exit;
    FEntry := Header.Entry;
    FLow := High(UInt64);
    FHigh := 0;
    for var I := 0 to Header.ProgramCount - 1 do
    begin
      var Segment: TProgramHeader;
      FStream.Position := Header.ProgramOffset + UInt64(I) * Header.ProgramSize;
      FStream.ReadBuffer(Segment, SizeOf(Segment));
      if Segment.Kind <> 1 then
        Continue;
      if Segment.Address < FLow then
        FLow := Segment.Address;
      if Segment.Address + Segment.MemorySize > FHigh then
        FHigh := Segment.Address + Segment.MemorySize;
    end;
    if FLow = High(UInt64) then
      FLow := 0;
    { the page it begins in }
    FLow := FLow and not UInt64($FFF);
    if Header.SectionCount = 0 then
      Exit(True);
    var Table: TArray<TSectionHeader>;
    SetLength(Table, Header.SectionCount);
    FStream.Position := Header.SectionOffset;
    FStream.ReadBuffer(Table[0], Length(Table) * SizeOf(TSectionHeader));
    SetLength(FSections, Length(Table));
    for var I := 0 to High(Table) do
    begin
      FSections[I].Kind := Table[I].Kind;
      { SHF_COMPRESSED }
      FSections[I].IsPacked := Table[I].Flags and $800 <> 0;
      FSections[I].Link := Table[I].Link;
      FSections[I].Address := Table[I].Address;
      FSections[I].Offset := Table[I].Offset;
      FSections[I].Size := Table[I].Size;
    end;
    var Names := Bytes(Header.NameSection);
    for var I := 0 to High(Table) do
      FSections[I].Name := string(TextAt(Names, Table[I].Name));
    Result := True;
  except
    { a file that cannot be read, or one cut short }
    Result := False;
  end;
end;

{ what a compressed section holds: Elf64_Chdr (the kind, 4 bytes of nothing, the size, the alignment), a zlib stream.
  Empty when it is another kind (zstd) or damaged }
function Unpacked(const ABytes: TBytes): TBytes;
begin
  Result := nil;
  if (Length(ABytes) <= 24) or (PCardinal(@ABytes[0])^ <> 1) then
    Exit;
  var Size := PUInt64(@ABytes[8])^;
  if (Size = 0) or (Size > UInt64(Length(ABytes)) * 1032) then
    Exit;
  SetLength(Result, Size);
  var Written: LongWord := Size;
  if (uncompress(@Result[0], Written, @ABytes[24], Length(ABytes) - 24) <> Z_OK) or (Written <> Size) then
    Result := nil;
end;

function TElfFile.Bytes(AIndex: Integer): TBytes;
begin
  Result := nil;
  { SHT_NOBITS: nothing in the file }
  if (AIndex < 0) or (AIndex > High(FSections)) or (FSections[AIndex].Kind = 8) or (FSections[AIndex].Size = 0) then
    Exit;
  if FSections[AIndex].Offset + FSections[AIndex].Size > UInt64(FStream.Size) then
    Exit;
  SetLength(Result, FSections[AIndex].Size);
  FStream.Position := FSections[AIndex].Offset;
  FStream.ReadBuffer(Result[0], Length(Result));
  if FSections[AIndex].IsPacked then
    Result := Unpacked(Result);
end;

function TElfFile.Find(const AName: string): Integer;
begin
  for var I := 0 to High(FSections) do
    if FSections[I].Name = AName then
      Exit(I);
  Result := -1;
end;

function TElfFile.Section(const AName: string): TBytes;
begin
  Result := Bytes(Find(AName));
end;

function TElfFile.SectionAddress(const AName: string): UInt64;
begin
  var Index := Find(AName);
  Result := if Index < 0 then 0 else FSections[Index].Address;
end;

function TElfFile.SectionNames: TArray<string>;
begin
  SetLength(Result, Length(FSections));
  for var I := 0 to High(Result) do
    Result[I] := FSections[I].Name;
end;

function TElfFile.Symbol(const AName: string): UInt64;
begin
  Result := 0;
  var Wanted := RawByteString(AnsiString(AName));
  for var TableName in ['.symtab', '.dynsym'] do
  begin
    var Index := Find(TableName);
    if Index < 0 then
      Continue;
    var Data := Bytes(Index);
    var Names := Bytes(FSections[Index].Link);
    for var I := 0 to Length(Data) div SizeOf(TSymbol) - 1 do
    begin
      var Item := PSymbol(@Data[I * SizeOf(TSymbol)]);
      if (Item^.Section = 0) or (Item^.Value = 0) or (UInt64(Item^.Name) + UInt64(Length(Wanted)) >= UInt64(Length(Names))) then
        Continue;
      if CompareMem(@Names[Item^.Name], PAnsiChar(Wanted), Length(Wanted) + 1) then
        Exit(Item^.Value);
    end;
  end;
end;

function TElfFile.SymbolsWith(const AText: string): TArray<TPair<UInt64, UInt64>>;
begin
  Result := nil;
  var Wanted := RawByteString(AnsiString(AText));
  for var TableName in ['.symtab', '.dynsym'] do
  begin
    var Index := Find(TableName);
    if Index < 0 then
      Continue;
    var Data := Bytes(Index);
    var Names := Bytes(FSections[Index].Link);
    for var I := 0 to Length(Data) div SizeOf(TSymbol) - 1 do
    begin
      var Item := PSymbol(@Data[I * SizeOf(TSymbol)]);
      if (Item^.Section <> 0) and (Item^.Value <> 0) and (Pos(Wanted, TextAt(Names, Item^.Name)) > 0) then
        Result := Result + [TPair<UInt64, UInt64>.Create(Item^.Value, Item^.Size)];
    end;
    if Result <> nil then
      Exit;
  end;
end;

end.
