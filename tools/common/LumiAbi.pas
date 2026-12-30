unit LumiAbi;

{ A package's binary interface, stamped into it (2026-12-06): package files carry no version number (rtl.fpl), so
  the IDE tells a package built against other packages than the ones it would load before it loads it, instead of
  a crash or a missing entry point.

  The stamp is at the end of the .fpl, after everything the loader reads (an overlay: the text, its length in four
  bytes, 'LUMIABI1'), lines of text:
    abi=<the package's own: its units' interface and indirect checksums (the ppus' headers), hashed>
    <required package>=<that package's abi when this one was built>
  lumi writes it after it builds a package (the platform's in lumi lib, a project's in lumi build); the IDE reads
  it from the file (nothing of it runs) and compares each required package's with the abi of the one beside it.
  Not a resource: UpdateResource rewrites the image without the COFF symbol and string tables, and the long section
  names (.gnu_debuglink: the package's .dbg) are in the string table. A signed package has its certificate at the
  end: the stamp goes before it is signed. A package of Linux (lib<name>.so) has its stamp at the end as well: strip and
  objcopy drop it, so it is written after them. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes;
{$ENDREGION}

type
  TPackageAbi = record
    { the package's own }
    Own: string;
    { the required packages' names and the abi each had when this one was built }
    Names, Abis: TArray<string>;
  end;

{ a package's file: orders.fpl, on Linux liborders.so }
function PackageFileName(const APackage: string): string;
{ the package AFileName is, with or without a folder: orders. A configuration and a stamp name packages the same way on
  every system, so orders.fpl is orders here too }
function PackageNameOf(const AFileName: string): string;
{ the abi of the units AUnits, their ppus looked for in ADirs (in order); '' when one is missing }
function UnitsAbi(const AUnits, ADirs: array of string): string;
{ the stamp in AFpl; False when it has none (built before stamps, or not by lumi) }
function ReadPackageAbi(const AFpl: string; out AAbi: TPackageAbi): Boolean;
function WritePackageAbi(const AFpl: string; const AAbi: TPackageAbi): Boolean;
{ the packages AFpl was built against, each compared with the one in ADirs (the first found): '' when they all
  match, or when AFpl has no stamp; otherwise what does not ("vcl" or "vcl (not found)"), ', ' between them }
function MismatchedPackages(const AFpl: string; const ADirs: array of string): string;
{ the units the unit of the ppu APpu uses, its interface's and its implementation's (what the compiler saw, after
  conditional compilation, with the units a used unit passes on); nil when it cannot be read }
function PpuUsedUnits(const APpu: string): TArray<string>;

implementation

const
  Magic: array[0..7] of AnsiChar = 'LUMIABI1';
  { #127'ELF' }
  ElfMark = Cardinal($464C457F);

function PackageFileName(const APackage: string): string;
begin
{$IFDEF LINUX}
  Result := 'lib' + APackage + '.so';
{$ELSE}
  Result := APackage + '.fpl';
{$ENDIF}
end;

function PackageNameOf(const AFileName: string): string;
begin
  Result := ChangeFileExt(ExtractFileName(AFileName), '');
{$IFDEF LINUX}
  if (ExtractFileExt(AFileName) = '.so') and Result.StartsWith('lib') then
    Result := Result.Substring(3);
{$ENDIF}
end;

{ FNV-1a, 64 bits }
function Hash(const AText: string): UInt64;
begin
  Result := UInt64($CBF29CE484222325);
  for var Character in UTF8Encode(AText) do
  begin
    Result := Result xor Byte(Character);
    Result := Result * UInt64($100000001B3);
  end;
end;

function UnitsAbi(const AUnits, ADirs: array of string): string;
begin
  Result := '';
  var Text := '';
  for var UnitName in AUnits do
  begin
    var Found := '';
    for var Dir in ADirs do
      if FileExists(IncludeTrailingPathDelimiter(Dir) + UnitName + '.ppu') then
      begin
        Found := IncludeTrailingPathDelimiter(Dir) + UnitName + '.ppu';
        Break;
      end;
    if Found = '' then
      Exit;
    { the header: the interface checksum at 24, the indirect one (the types of other units it depends on) at 36 }
    var Header: array[0..39] of Byte;
    var Stream := TFileStream.Create(Found, fmOpenRead or fmShareDenyWrite);
    try
      if Stream.Read(Header, SizeOf(Header)) <> SizeOf(Header) then
        Exit;
    finally
      Stream.Free;
    end;
    var InterfaceSum := PCardinal(@Header[24])^;
    var IndirectSum := PCardinal(@Header[36])^;
    Text := Text + LowerCase(UnitName) + ':' + IntToHex(InterfaceSum, 8) + IntToHex(IndirectSum, 8) + ';';
  end;
  Result := IntToHex(Hash(Text), 16);
end;

{ where the stamp ends: the file's end, or - signed - where its certificate starts (the security directory, the
  fifth of the 64-bit optional header's data directories: a file offset) }
function StampEnd(AStream: TStream): Int64;
begin
  Result := AStream.Size;
  var Header: Cardinal := 0;
  AStream.Position := 0;
  { ELF knows no signature: the bytes at $3C are something else there }
  if (AStream.Read(Header, 4) <> 4) or (Header = ElfMark) then
    Exit;
  AStream.Position := $3C;
  if AStream.Read(Header, 4) <> 4 then
    Exit;
  var Security: array[0..1] of Cardinal;
  AStream.Position := Header + 24 + 112 + 4 * 8;
  if (AStream.Read(Security, 8) = 8) and (Security[0] <> 0) and (Security[1] <> 0) then
    Result := Security[0];
end;

{ the stamp's text and where it starts (its first byte); False without one }
function FindStamp(AStream: TStream; out AText: string; out AStart: Int64): Boolean;
begin
  Result := False;
  AText := '';
  var Last := StampEnd(AStream);
  AStart := Last;
  if Last < 12 then
    Exit;
  var Size: Cardinal;
  var Mark: array[0..7] of AnsiChar;
  AStream.Position := Last - 12;
  if (AStream.Read(Size, 4) <> 4) or (AStream.Read(Mark, 8) <> 8) or not CompareMem(@Mark, @Magic, 8) or
    (Int64(Size) > Last - 12) then
    Exit;
  var Bytes: TBytes;
  SetLength(Bytes, Size);
  AStream.Position := Last - 12 - Size;
  if (Size > 0) and (AStream.Read(Bytes[0], Size) <> Integer(Size)) then
    Exit;
  AText := TEncoding.UTF8.GetString(Bytes);
  AStart := Last - 12 - Size;
  Result := True;
end;

function ReadPackageAbi(const AFpl: string; out AAbi: TPackageAbi): Boolean;
begin
  Result := False;
  AAbi := Default(TPackageAbi);
  if not FileExists(AFpl) then
    Exit;
  var Text: string;
  var Start: Int64;
  var Stream := TFileStream.Create(AFpl, fmOpenRead or fmShareDenyNone);
  try
    if not FindStamp(Stream, Text, Start) then
      Exit;
  finally
    Stream.Free;
  end;
  for var Line in Text.Split([#13#10, #10], TStringSplitOptions.ExcludeEmpty) do
  begin
    var Name := Trim(Copy(Line, 1, Pos('=', Line) - 1));
    var Value := Trim(Copy(Line, Pos('=', Line) + 1, MaxInt));
    if Name = '' then
      Continue;
    if SameText(Name, 'abi') then
      AAbi.Own := Value
    else
    begin
      AAbi.Names := AAbi.Names + [Name];
      AAbi.Abis := AAbi.Abis + [Value];
    end;
  end;
  Result := AAbi.Own <> '';
end;

function WritePackageAbi(const AFpl: string; const AAbi: TPackageAbi): Boolean;
begin
  Result := False;
  var Text := 'abi=' + AAbi.Own + #13#10;
  for var Index := 0 to High(AAbi.Names) do
    Text := Text + AAbi.Names[Index] + '=' + AAbi.Abis[Index] + #13#10;
  var Bytes := TEncoding.UTF8.GetBytes(Text);
  var Stream := TFileStream.Create(AFpl, fmOpenReadWrite or fmShareDenyWrite);
  try
    { a signed package: its certificate would no longer match }
    if StampEnd(Stream) <> Stream.Size then
      Exit;
    var OldText: string;
    var Start: Int64;
    if not FindStamp(Stream, OldText, Start) then
      Start := Stream.Size;
    Stream.Size := Start;
    Stream.Position := Start;
    var Size: Cardinal := Length(Bytes);
    if Size > 0 then
      Stream.WriteBuffer(Bytes[0], Size);
    Stream.WriteBuffer(Size, 4);
    Stream.WriteBuffer(Magic, 8);
    Result := True;
  finally
    Stream.Free;
  end;
end;

function MismatchedPackages(const AFpl: string; const ADirs: array of string): string;
begin
  Result := '';
  var Abi: TPackageAbi;
  if not ReadPackageAbi(AFpl, Abi) then
    Exit;
  for var Index := 0 to High(Abi.Names) do
  begin
    var Found := '';
    for var Dir in ADirs do
      if FileExists(IncludeTrailingPathDelimiter(Dir) + PackageFileName(Abi.Names[Index])) then
      begin
        Found := IncludeTrailingPathDelimiter(Dir) + PackageFileName(Abi.Names[Index]);
        Break;
      end;
    var Problem := '';
    var Required: TPackageAbi;
    if Found = '' then
      Problem := Abi.Names[Index] + ' (not found)'
    else if ReadPackageAbi(Found, Required) and not SameText(Required.Own, Abi.Abis[Index]) then
      Problem := Abi.Names[Index];
    if Problem <> '' then
      Result := Result + (if Result <> '' then ', ' else '') + Problem;
  end;
end;

{ the ppu (MoonCompiler's entfile.pas, ppu.pas, fppu.pas): a 40-byte header, then entries - a size (4 bytes), an id
  (1: main, 2: sub) and a number (1 byte), the body. A main entry numbered ibloadunit (3) lists used units: each a
  short string and three checksums (12 bytes); there is one for the interface and one for the implementation. The
  symbol tables' entries (between ibstartdefs/ibenddefs, ibstartsyms/ibendsyms) are numbered on their own. }
function PpuUsedUnits(const APpu: string): TArray<string>;
const
  HeaderSize = 40;
  MainEntry = 1;
  LoadUnit = 3;
  StartDefs = 248;
  EndDefs = 249;
  StartSyms = 250;
  EndSyms = 251;
  EndOfFile = 255;
begin
  Result := nil;
  if not FileExists(APpu) then
    Exit;
  var Data: TBytes;
  var Stream := TFileStream.Create(APpu, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Data, Stream.Size);
    if (Length(Data) < HeaderSize) or (Stream.Read(Data[0], Length(Data)) <> Length(Data)) then
      Exit;
  finally
    Stream.Free;
  end;

  var Position := HeaderSize;
  var Depth := 0;
  while Position + 6 <= Length(Data) do
  begin
    var Size := PInteger(@Data[Position])^;
    var Kind := Data[Position + 4];
    var Number := Data[Position + 5];
    var Body := Position + 6;
    Position := Body + Size;
    if (Size < 0) or (Position > Length(Data)) then
      Exit(nil);
    if Kind <> MainEntry then
      Continue;
    case Number of
      StartDefs, StartSyms:
        Inc(Depth);
      EndDefs, EndSyms:
        Dec(Depth);
      EndOfFile:
        Break;
      LoadUnit:
        if Depth = 0 then
        begin
          var Cursor := Body;
          while Cursor < Position do
          begin
            var NameLength := Data[Cursor];
            Result := Result + [TEncoding.ANSI.GetString(Data, Cursor + 1, NameLength)];
            Inc(Cursor, 1 + NameLength + 12);
          end;
        end;
    end;
  end;
end;

end.
