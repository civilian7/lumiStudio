unit LumiUpx;

{ Programs packed by lumiUPX.exe (UPX, unmodified, in lumi's bin): packing one, telling one, and a copy to read. A packed
  program shows neither its imports nor the names in its code, so what reads those reads the copy. Of Windows programs
  only. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

const
  UpxFileName = 'lumiUPX.exe';

{ UPX's options for a level of .lumiproj "compressProgram": fast, normal, best; nil for any other text. }
function UpxOptions(const ALevel: string): TArray<string>;
{ Packs AProgram in place with ABin's lumiUPX.exe; True when it is packed, ABefore and AAfter its sizes in bytes. False leaves
  it as it was, AProblem says why (UPX does not pack every program). ADebugLink: what the program's .gnu_debuglink section
  holds (nil none); it stays readable in the packed one (PackedDebugLinkMark). }
function PackProgram(const AProgram, ABin, ALevel, ATempFolder: string; const ADebugLink: TBytes; out ABefore, AAfter: Int64;
  out AProblem: string): Boolean;
{ True when AFileName is a 64-bit Windows program packed by UPX; False too when it cannot be read. }
function IsPackedProgram(const AFileName: string): Boolean;
{ A file to read AFileName's imports and code from: AFileName itself, or of a packed one an unpacked temporary copy, made by
  ABin's lumiUPX.exe (AIsCopy True: the caller deletes it). Without lumiUPX.exe it is AFileName. }
function ReadableProgram(const AFileName, ABin: string; out AIsCopy: Boolean): string;
{ What the .gnu_debuglink section of AProgram holds (the .dbg's name and check); nil when it has none. }
function DebugLinkOf(const AProgram: string): TBytes;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.Classes,
  System.IOUtils,
  LumiRun;
{$ENDREGION}

const
  { before the debug link, after the packed program's sections: UPX keeps what follows them. System.Internal.ExeInfo and
    System.ExceptionReport look for it }
  PackedDebugLinkMark: RawByteString = 'LUMIDBGLINK:';
  UpxTimeLimit = 10 * 60 * 1000;

type
  TSectionHeader = record
    Name: string;
    Offset, Size: Cardinal;
  end;

function UpxOptions(const ALevel: string): TArray<string>;
begin
  if ALevel = 'fast' then
    Result := ['-1']
  else if ALevel = 'normal' then
    Result := ['-9']
  else if ALevel = 'best' then
    Result := ['--best', '--lzma']
  else
    Result := nil;
end;

{ the sections of a 64-bit PE file, a long name from its string table; nil when it is none }
function SectionsOf(AStream: TStream): TArray<TSectionHeader>;
begin
  Result := nil;
  var Dos := Default(IMAGE_DOS_HEADER);
  if (AStream.Read(Dos, SizeOf(Dos)) <> SizeOf(Dos)) or (Dos.e_magic <> IMAGE_DOS_SIGNATURE) then
    Exit;
  AStream.Position := Dos.e_lfanew;
  var Headers := Default(IMAGE_NT_HEADERS64);
  if (AStream.Read(Headers, SizeOf(Headers)) <> SizeOf(Headers)) or (Headers.Signature <> IMAGE_NT_SIGNATURE) or
    (Headers.FileHeader.Machine <> IMAGE_FILE_MACHINE_AMD64) then
    Exit;
  var Table := Int64(Dos.e_lfanew) + 24 + Headers.FileHeader.SizeOfOptionalHeader;
  var Strings := Int64(Headers.FileHeader.PointerToSymbolTable) + Int64(Headers.FileHeader.NumberOfSymbols) * 18;
  for var I := 0 to Integer(Headers.FileHeader.NumberOfSections) - 1 do
  begin
    AStream.Position := Table + I * SizeOf(IMAGE_SECTION_HEADER);
    var Header := Default(IMAGE_SECTION_HEADER);
    if AStream.Read(Header, SizeOf(Header)) <> SizeOf(Header) then
      Exit(nil);
    var Section: TSectionHeader;
    Section.Name := '';
    for var K := 0 to 7 do
      if Header.Name[K] <> 0 then
        Section.Name := Section.Name + Chr(Header.Name[K]);
    if Section.Name.StartsWith('/') and (Headers.FileHeader.PointerToSymbolTable <> 0) then
    begin
      AStream.Position := Strings + StrToIntDef(Copy(Section.Name, 2, MaxInt), 0);
      Section.Name := '';
      var Letter: Byte := 0;
      while (AStream.Read(Letter, 1) = 1) and (Letter <> 0) and (Length(Section.Name) < 64) do
        Section.Name := Section.Name + Chr(Letter);
    end;
    Section.Offset := Header.PointerToRawData;
    Section.Size := Header.SizeOfRawData;
    Result := Result + [Section];
  end;
end;

function IsPackedProgram(const AFileName: string): Boolean;
begin
  Result := False;
  try
    var Stream := autofree TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
    var Sections := SectionsOf(Stream);
    Result := (Length(Sections) >= 2) and (Sections[0].Name = 'UPX0') and (Sections[1].Name = 'UPX1');
  except
    on E: EStreamError do
      Result := False;
  end;
end;

function DebugLinkOf(const AProgram: string): TBytes;
begin
  Result := nil;
  var Stream := autofree TFileStream.Create(AProgram, fmOpenRead or fmShareDenyNone);
  for var Section in SectionsOf(Stream) do
    if (Section.Name = '.gnu_debuglink') and (Section.Size > 0) and (Section.Size <= 1024) then
    begin
      SetLength(Result, Section.Size);
      Stream.Position := Section.Offset;
      Stream.ReadBuffer(Result[0], Length(Result));
      Exit;
    end;
end;

{ UPX's own words for why: "upx: Name.exe: CantPackException: ..." without the names }
function ProblemIn(const AOutput: RawByteString; const AFileName: string): string;
begin
  Result := '';
  for var Line in UTF8ToString(AOutput).Split([#10]) do
    if Trim(Line).StartsWith('upx: ') then
      Result := Trim(Line).Substring(5).Replace(AFileName + ': ', '', [rfIgnoreCase]);
  if Result = '' then
    Result := Trim(UTF8ToString(AOutput));
end;

function RunUpx(const ABin: string; const AArguments: TArray<string>; const AFolder, AFileName: string; out AProblem: string): Boolean;
begin
  AProblem := '';
  var Output: RawByteString := '';
  var Stopped := False;
  try
    Result := (RunCapture(IncludeTrailingPathDelimiter(ABin) + UpxFileName, ['-qq', '--no-color', '--no-progress'] + AArguments,
      AFolder, True, nil, Output, UpxTimeLimit, @Stopped) = 0) and not Stopped;
    if not Result then
      AProblem := if Stopped then 'it did not end' else ProblemIn(Output, AFileName);
  except
    on E: EOSError do
    begin
      AProblem := E.Message;
      Result := False;
    end;
  end;
end;

function PackProgram(const AProgram, ABin, ALevel, ATempFolder: string; const ADebugLink: TBytes; out ABefore, AAfter: Int64;
  out AProblem: string): Boolean;
begin
  Result := False;
  ABefore := TFile.GetSize(AProgram);
  AAfter := ABefore;
  { a copy is packed: the program is replaced whole, or stays }
  var Copy_ := IncludeTrailingPathDelimiter(ATempFolder) + ExtractFileName(AProgram) + '.packing';
  TFile.Copy(AProgram, Copy_, True);
  try
    if ADebugLink <> nil then
    begin
      var Stream := autofree TFileStream.Create(Copy_, fmOpenReadWrite or fmShareDenyWrite);
      Stream.Position := Stream.Size;
      Stream.WriteBuffer(PackedDebugLinkMark[1], Length(PackedDebugLinkMark));
      Stream.WriteBuffer(ADebugLink[0], Length(ADebugLink));
    end;
    if not RunUpx(ABin, UpxOptions(ALevel) + [Copy_], ATempFolder, Copy_, AProblem) then
      Exit;
    AAfter := TFile.GetSize(Copy_);
    Result := MoveFileEx(PChar(Copy_), PChar(AProgram), MOVEFILE_REPLACE_EXISTING or MOVEFILE_COPY_ALLOWED);
    if not Result then
      AProblem := SysErrorMessage(GetLastError);
  finally
    System.SysUtils.DeleteFile(Copy_);
  end;
end;

function ReadableProgram(const AFileName, ABin: string; out AIsCopy: Boolean): string;
begin
  Result := AFileName;
  AIsCopy := False;
  if not IsPackedProgram(AFileName) or not FileExists(IncludeTrailingPathDelimiter(ABin) + UpxFileName) then
    Exit;
  var Name := TPath.Combine(TPath.GetTempPath, 'lumi-' + TGUID.NewGuid.ToString.Trim(['{', '}']) + '.unpacked');
  var Problem: string;
  if RunUpx(ABin, ['-d', '-o', Name, AFileName], TPath.GetTempPath, AFileName, Problem) then
  begin
    Result := Name;
    AIsCopy := True;
  end
  else
    System.SysUtils.DeleteFile(Name);
end;

end.
