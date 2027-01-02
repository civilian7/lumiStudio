unit DwarfLines;

{ The debugger's line table: a PE or an ELF file's DWARF .debug_line (versions 2 to 5) read into rows of address, file
  and line - for "where is file:line" (a breakpoint's addresses) and "what line is this address" (a stop, a
  call stack). Addresses are the image's preferred ones; a loaded module adds (its base - ImageBase). }

interface

uses
  SysUtils, Classes, Math, Generics.Collections;

type
  { little-endian reading of a DWARF section }
  TReader = record
    Data: TBytes;
    Position: Integer;
    function U8: Byte;
    function U16: Word;
    function U32: Cardinal;
    function U64: UInt64;
    function ULEB: UInt64;
    function SLEB: Int64;
    function CString: string;
    function AtEnd: Boolean;
  end;

  TLineRow = record
    Address: UInt64;
    FileIndex: Integer;
    Line: Integer;
    IsStatement: Boolean;
    EndSequence: Boolean;
  end;

  TLineTable = class
  private
    FRows: TList<TLineRow>;
    FFiles: TStringList;
    FImageBase: UInt64;
    FSections: TDictionary<string, TBytes>;
    procedure ParseLines(const AData: TBytes; const ALineStrings: TBytes);
    function LoadElf(const AFileName: string): Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    { the file's line table (a PE file's or an ELF file's); False when it has none (no -gw) }
    function LoadFromFile(const AFileName: string): Boolean;
    { the statement addresses of AFile's line ALine (file matched by name), lowest first; a line without code:
      the next line's that has some (up to 20 lines on) }
    function AddressesOf(const AFile: string; ALine: Integer; out AActualLine: Integer): TArray<UInt64>;
    { the line an address is in; False when outside every sequence }
    function LineOf(AAddress: UInt64; out AFile: string; out ALine: Integer): Boolean;
    { a DWARF section's bytes (.debug_info, .debug_abbrev, .debug_str, ...); empty when the file has none }
    function Section(const AName: string): TBytes;
    property ImageBase: UInt64 read FImageBase;
    property Files: TStringList read FFiles;
    property Rows: TList<TLineRow> read FRows;
  end;

implementation

uses
  ElfFile, System.ZLib;

function TReader.U8: Byte;
begin
  Result := Data[Position];
  Inc(Position);
end;

function TReader.U16: Word;
begin
  Result := Data[Position] or (Data[Position + 1] shl 8);
  Inc(Position, 2);
end;

function TReader.U32: Cardinal;
begin
  Result := Cardinal(Data[Position]) or (Cardinal(Data[Position + 1]) shl 8) or (Cardinal(Data[Position + 2]) shl 16) or
    (Cardinal(Data[Position + 3]) shl 24);
  Inc(Position, 4);
end;

function TReader.U64: UInt64;
begin
  var Low := U32;
  var High := U32;
  Result := UInt64(Low) or (UInt64(High) shl 32);
end;

function TReader.ULEB: UInt64;
begin
  Result := 0;
  var Shift := 0;
  while True do
  begin
    var Value := U8;
    Result := Result or (UInt64(Value and $7F) shl Shift);
    Inc(Shift, 7);
    if Value and $80 = 0 then
      Break;
  end;
end;

function TReader.SLEB: Int64;
begin
  Result := 0;
  var Shift := 0;
  var Value: Byte;
  repeat
    Value := U8;
    Result := Result or (Int64(Value and $7F) shl Shift);
    Inc(Shift, 7);
  until Value and $80 = 0;
  if (Shift < 64) and (Value and $40 <> 0) then
    Result := Result or -(Int64(1) shl Shift);
end;

function TReader.CString: string;
begin
  var Start := Position;
  while (Position < Length(Data)) and (Data[Position] <> 0) do
    Inc(Position);
  Result := TEncoding.UTF8.GetString(Data, Start, Position - Start);
  Inc(Position);
end;

function TReader.AtEnd: Boolean;
begin
  Result := Position >= Length(Data);
end;

{ ---- TLineTable ---- }

constructor TLineTable.Create;
begin
  inherited Create;
  FRows := TList<TLineRow>.Create;
  FFiles := TStringList.Create;
  FSections := TDictionary<string, TBytes>.Create;
end;

function TLineTable.Section(const AName: string): TBytes;
begin
  if not FSections.TryGetValue(AName, Result) then
    Result := nil;
end;

destructor TLineTable.Destroy;
begin
  FSections.Free;
  FFiles.Free;
  FRows.Free;
  inherited Destroy;
end;

{ a Linux program's or package's; its ImageBase is the lowest address it is loaded at }
function TLineTable.LoadElf(const AFileName: string): Boolean;
begin
  Result := False;
  var Elf := autofree TElfFile.Create;
  if not Elf.Open(AFileName) then
    Exit;
  FImageBase := Elf.LowAddress;
  for var Name in Elf.SectionNames do
    if Name.StartsWith('.debug_') then
      FSections.AddOrSetValue(Name, Elf.Section(Name));
  if Length(Section('.debug_line')) = 0 then
    Exit;
  ParseLines(Section('.debug_line'), Section('.debug_line_str'));
  Result := FRows.Count > 0;
end;

function BytesAt(AStream: TStream; APosition, ASize: Int64): TBytes;
begin
  SetLength(Result, ASize);
  AStream.Position := APosition;
  if ASize > 0 then
    AStream.ReadBuffer(Result[0], ASize);
end;

{ what a .zdebug_ section holds (lumi dbg slim): 'ZLIB', the size with the highest byte first, a zlib stream }
function Unpacked(const ABytes: TBytes): TBytes;
begin
  Result := nil;
  if (Length(ABytes) <= 12) or (TEncoding.ASCII.GetString(ABytes, 0, 4) <> 'ZLIB') then
    Exit;
  var Size: UInt64 := 0;
  for var I := 4 to 11 do
    Size := (Size shl 8) or ABytes[I];
  if Size > UInt64(Length(ABytes)) * 1032 then
    Exit;
  SetLength(Result, Size);
  var Written: LongWord := Size;
  if (uncompress(@Result[0], Written, @ABytes[12], Length(ABytes) - 12) <> Z_OK) or (Written <> Size) then
    Result := nil;
end;

function TLineTable.LoadFromFile(const AFileName: string): Boolean;
begin
  Result := False;
  FRows.Clear;
  FFiles.Clear;
  FSections.Clear;
  var Stream := autofree TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
  var Mark: Cardinal := 0;
  if (Stream.Read(Mark, 4) = 4) and (Mark = $464C457F) then
    Exit(LoadElf(AFileName));
  if Stream.Size < $100 then
    Exit;
  { the headers, and then the sections wanted: the code of a package is the larger part of it }
  var Image := BytesAt(Stream, 0, Min(Stream.Size, 4096));
  var Reader: TReader;
  Reader.Data := Image;
  Reader.Position := $3C;
  var PE := Reader.U32;
  Reader.Position := PE + 6;
  var SectionCount := Reader.U16;
  Reader.Position := PE + 12;
  var SymbolTable := Reader.U32;
  var SymbolCount := Reader.U32;
  var OptionalSize := Reader.U16;
  { the optional header: PE32+ has ImageBase at 24 }
  Reader.Position := PE + 24;
  var Magic := Reader.U16;
  Reader.Position := PE + 24 + (if Magic = $20B then 24 else 28);
  FImageBase := if Magic = $20B then Reader.U64 else Reader.U32;
  var Strings := SymbolTable + SymbolCount * 18;
  var LongNames: TBytes := nil;
  if (SymbolTable > 0) and (Int64(Strings) + 4 <= Stream.Size) then
  begin
    var Size: Cardinal := 0;
    Stream.Position := Strings;
    Stream.ReadBuffer(Size, 4);
    LongNames := BytesAt(Stream, Strings, Min(Int64(Size), Stream.Size - Strings));
  end;
  var LineData, LineStrings: TBytes;
  for var Section := 0 to SectionCount - 1 do
  begin
    var Header := PE + 24 + OptionalSize + Section * 40;
    var Name := TEncoding.ASCII.GetString(Image, Header, 8).TrimRight([#0]);
    { a long name: "/offset" into the string table }
    if Name.StartsWith('/') then
    begin
      var Offset := StrToIntDef(Copy(Name, 2, MaxInt), -1);
      if (Offset >= 0) and (Offset < Length(LongNames)) then
      begin
        var Stop := Offset;
        while (Stop < Length(LongNames)) and (LongNames[Stop] <> 0) do
          Inc(Stop);
        Name := TEncoding.ASCII.GetString(LongNames, Offset, Stop - Offset);
      end;
    end;
    Reader.Position := Header + 8;
    var VirtualSize := Reader.U32;
    Reader.Position := Header + 16;
    var RawSize := Reader.U32;
    var RawOffset := Reader.U32;
    var Size := Min(VirtualSize, RawSize);
    if Size = 0 then
      Size := RawSize;
    var IsPacked := Name.StartsWith('.zdebug_');
    if (IsPacked or Name.StartsWith('.debug_')) and (Size > 0) and (Int64(RawOffset) + Size <= Stream.Size) then
    begin
      var Bytes := BytesAt(Stream, RawOffset, Size);
      if IsPacked then
      begin
        Bytes := Unpacked(Bytes);
        Name := '.' + Copy(Name, 3, MaxInt);
      end;
      FSections.AddOrSetValue(Name, Bytes);
      if Name = '.debug_line' then
        LineData := Bytes
      else if Name = '.debug_line_str' then
        LineStrings := Bytes;
    end;
  end;
  if Length(LineData) = 0 then
    Exit;
  ParseLines(LineData, LineStrings);
  Result := FRows.Count > 0;
end;

procedure TLineTable.ParseLines(const AData: TBytes; const ALineStrings: TBytes);
begin
  var Reader: TReader;
  Reader.Data := AData;
  Reader.Position := 0;
  while Reader.Position + 4 < Length(AData) do
  begin
    { a unit's program: its header, its files, its opcodes }
    var UnitStart := Reader.Position;
    var UnitLength: UInt64 := Reader.U32;
    var Offset64 := False;
    if UnitLength = $FFFFFFFF then
    begin
      UnitLength := Reader.U64;
      Offset64 := True;
    end;
    var UnitEnd := Reader.Position + Integer(UnitLength);
    if (UnitLength = 0) or (UnitEnd > Length(AData)) then
      Break;
    var Version := Reader.U16;
    var AddressSize := 8;
    if Version >= 5 then
    begin
      AddressSize := Reader.U8;
      Reader.U8;  { segment selector size }
    end;
    var HeaderLength: UInt64 := if Offset64 then Reader.U64 else Reader.U32;
    var ProgramStart := Reader.Position + Integer(HeaderLength);
    var MinInstruction := Reader.U8;
    if Version >= 4 then
      Reader.U8;  { maximum operations per instruction }
    var DefaultIsStatement := Reader.U8 <> 0;
    var LineBase := ShortInt(Reader.U8);
    var LineRange := Reader.U8;
    var OpcodeBase := Reader.U8;
    var OpcodeLengths: TArray<Byte>;
    SetLength(OpcodeLengths, OpcodeBase);
    for var Index := 1 to OpcodeBase - 1 do
      OpcodeLengths[Index] := Reader.U8;
    { the directories and files, into this table's file list }
    var Directories: TArray<string> := nil;
    var FileIndexes: TArray<Integer> := nil;
    if Version < 5 then
    begin
      Directories := [''];
      while True do
      begin
        var Directory := Reader.CString;
        if Directory = '' then
          Break;
        Directories := Directories + [Directory];
      end;
      FileIndexes := [-1];
      while True do
      begin
        var FileName := Reader.CString;
        if FileName = '' then
          Break;
        var Directory := Reader.ULEB;
        Reader.ULEB;
        Reader.ULEB;
        var Full := FileName;
        if (Directory < UInt64(Length(Directories))) and (Directories[Directory] <> '') and not FileName.Contains(':') then
          Full := IncludeTrailingPathDelimiter(Directories[Directory].Replace('/', '\')) + FileName;
        FileIndexes := FileIndexes + [FFiles.Add(Full.Replace('/', '\'))];
      end;
    end
    else
    begin
      { DWARF 5: entry formats, then the entries (paths as strings or .debug_line_str offsets) }
      for var Pass := 0 to 1 do
      begin
        var FormatCount := Reader.U8;
        var Formats: TArray<UInt64> := nil;
        for var Index := 0 to FormatCount - 1 do
          Formats := Formats + [Reader.ULEB, Reader.ULEB];
        var Count := Reader.ULEB;
        for var Entry := 0 to Integer(Count) - 1 do
        begin
          var Path := '';
          var Directory: UInt64 := 0;
          for var Index := 0 to FormatCount - 1 do
          begin
            var Content := Formats[Index * 2];
            var Form := Formats[Index * 2 + 1];
            var Value := '';
            var Number: UInt64 := 0;
            case Form of
              $08: Value := Reader.CString;                         { string }
              $1F, $0E:                                            { line_strp, strp }
                begin
                  var At := if Offset64 then Reader.U64 else Reader.U32;
                  if At < UInt64(Length(ALineStrings)) then
                  begin
                    var Strings: TReader;
                    Strings.Data := ALineStrings;
                    Strings.Position := At;
                    Value := Strings.CString;
                  end;
                end;
              $0B: Number := Reader.U8;
              $05: Number := Reader.U16;
              $06: Number := Reader.U32;
              $07: Number := Reader.U64;
              $0F: Number := Reader.ULEB;
              $1E: Inc(Reader.Position, 16);                       { data16 (MD5) }
            else
              Number := Reader.ULEB;
            end;
            if Content = 1 then Path := Value
            else if Content = 2 then Directory := Number;
          end;
          if Pass = 0 then
            Directories := Directories + [Path]
          else
          begin
            var Full := Path;
            if (Directory < UInt64(Length(Directories))) and not Path.Contains(':') then
              Full := IncludeTrailingPathDelimiter(Directories[Directory].Replace('/', '\')) + Path;
            FileIndexes := FileIndexes + [FFiles.Add(Full.Replace('/', '\'))];
          end;
        end;
      end;
    end;
    Reader.Position := ProgramStart;
    { the state machine }
    var Address: UInt64 := 0;
    var FileNumber: UInt64 := 1;
    var Line: Int64 := 1;
    var IsStatement := DefaultIsStatement;
    var Emit := procedure(AEnd: Boolean)
      begin
        var Row: TLineRow;
        Row.Address := Address;
        Row.FileIndex := if FileNumber < UInt64(Length(FileIndexes)) then FileIndexes[FileNumber] else -1;
        Row.Line := Line;
        Row.IsStatement := IsStatement;
        Row.EndSequence := AEnd;
        FRows.Add(Row);
      end;
    while Reader.Position < UnitEnd do
    begin
      var Opcode := Reader.U8;
      if Opcode >= OpcodeBase then
      begin
        var Adjusted := Opcode - OpcodeBase;
        Inc(Address, (Adjusted div LineRange) * MinInstruction);
        Inc(Line, LineBase + (Adjusted mod LineRange));
        Emit(False);
      end
      else if Opcode = 0 then
      begin
        { extended }
        var Length_ := Reader.ULEB;
        var Next := Reader.Position + Integer(Length_);
        var Extended := Reader.U8;
        case Extended of
          1:
            begin
              Emit(True);
              Address := 0;
              FileNumber := 1;
              Line := 1;
              IsStatement := DefaultIsStatement;
            end;
          2: Address := if AddressSize = 8 then Reader.U64 else Reader.U32;
        end;
        Reader.Position := Next;
      end
      else
        case Opcode of
          1: Emit(False);
          2: Inc(Address, Reader.ULEB * MinInstruction);
          3: Inc(Line, Reader.SLEB);
          4: FileNumber := Reader.ULEB;
          5: Reader.ULEB;
          6: IsStatement := not IsStatement;
          7: ;
          8: Inc(Address, ((255 - OpcodeBase) div LineRange) * MinInstruction);
          9: Inc(Address, Reader.U16);
          10, 11: ;
          12: Reader.ULEB;
        else
          { an opcode this reader does not know: its operands skipped }
          for var Operand := 1 to OpcodeLengths[Opcode] do
            Reader.ULEB;
        end;
    end;
    Reader.Position := UnitEnd;
    if Reader.Position <= UnitStart then
      Break;
  end;
end;

function TLineTable.AddressesOf(const AFile: string; ALine: Integer; out AActualLine: Integer): TArray<UInt64>;
begin
  Result := nil;
  AActualLine := 0;
  var Wanted := ExtractFileName(AFile);
  for var Ahead := 0 to 20 do
  begin
    for var Row in FRows do
      if Row.IsStatement and not Row.EndSequence and (Row.Line = ALine + Ahead) and (Row.FileIndex >= 0) and
        SameText(ExtractFileName(FFiles[Row.FileIndex]), Wanted) then
      begin
        var Known := False;
        for var Address in Result do
          if Address = Row.Address then
            Known := True;
        if not Known then
          Result := Result + [Row.Address];
      end;
    if Length(Result) > 0 then
    begin
      AActualLine := ALine + Ahead;
      Exit;
    end;
  end;
end;

function TLineTable.LineOf(AAddress: UInt64; out AFile: string; out ALine: Integer): Boolean;
begin
  Result := False;
  AFile := '';
  ALine := 0;
  var Best: UInt64 := 0;
  for var Index := 0 to FRows.Count - 2 do
  begin
    var Row := FRows[Index];
    var Next := FRows[Index + 1];
    if Row.EndSequence then
      Continue;
    { the row's range: its address to the next row's (in the same sequence) }
    if (AAddress >= Row.Address) and (AAddress < Next.Address) and (Row.Address >= Best) and (Row.FileIndex >= 0) then
    begin
      Best := Row.Address;
      AFile := FFiles[Row.FileIndex];
      ALine := Row.Line;
      Result := True;
    end;
  end;
end;

end.
