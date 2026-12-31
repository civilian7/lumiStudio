unit LumiTarball;

{ A folder as a .tar.gz for Linux, with what a folder of Windows does not keep: which files may be executed. }

interface

{ Writes AFolder, its files and folders with ARoot before their names ('' nothing), to AFileName, which must not be in it.
  They belong to root there (0644, folders 0755); an ELF file whose name has no ".so" is a program (0755). Raises
  EArgumentException for a name longer than the format takes (100 bytes, 155 more for its folder). }
procedure WriteTarball(const AFolder, ARoot, AFileName: string);

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.IOUtils, System.DateUtils, System.ZLib, LumiPe;
{$ENDREGION}

const
  BlockSize = 512;

type
  TTarball = record
    Target: TStream;
    procedure WriteHeader(const AName: string; AMode: Integer; ASize: Int64; ATime: TDateTime; AIsFolder: Boolean);
    procedure WriteFile(const AFileName, AName: string);
    procedure WriteFolder(const AFolder, AName: string);
  end;

procedure TTarball.WriteHeader(const AName: string; AMode: Integer; ASize: Int64; ATime: TDateTime; AIsFolder: Boolean);
begin
  var Header: TBytes := nil;
  SetLength(Header, BlockSize);
  var Put := procedure(AAt: Integer; const ABytes: TBytes)
    begin
      if Length(ABytes) > 0 then
        Move(ABytes[0], Header[AAt], Length(ABytes));
    end;
  var PutOctal := procedure(AAt, ADigits: Integer; AValue: Int64)
    begin
      for var I := ADigits - 1 downto 0 do
      begin
        Header[AAt + I] := Ord('0') + AValue and 7;
        AValue := AValue shr 3;
      end;
    end;

  { a long name: its folder apart }
  var Name := TEncoding.UTF8.GetBytes(AName);
  var Folder: TBytes := nil;
  if Length(Name) > 100 then
  begin
    var Slash := Length(Name) - 101;
    while (Slash < Length(Name) - 1) and (Name[Slash] <> Ord('/')) do
      Inc(Slash);
    if (Slash >= Length(Name) - 1) or (Slash > 155) then
      raise EArgumentException.CreateFmt('the name is too long for an archive: %s', [AName]);
    Folder := Copy(Name, 0, Slash);
    Name := Copy(Name, Slash + 1, MaxInt);
  end;
  Put(0, Name);
  PutOctal(100, 7, AMode);
  PutOctal(108, 7, 0);
  PutOctal(116, 7, 0);
  PutOctal(124, 11, ASize);
  PutOctal(136, 11, DateTimeToUnix(ATime, False));
  Header[156] := if AIsFolder then Ord('5') else Ord('0');
  Put(257, TEncoding.ASCII.GetBytes('ustar'));
  Put(263, TEncoding.ASCII.GetBytes('00'));
  Put(265, TEncoding.ASCII.GetBytes('root'));
  Put(297, TEncoding.ASCII.GetBytes('root'));
  Put(345, Folder);

  { the sum counts its own place as blanks }
  FillChar(Header[148], 8, Ord(' '));
  var Sum := 0;
  for var I := 0 to BlockSize - 1 do
    Inc(Sum, Header[I]);
  PutOctal(148, 6, Sum);
  Header[154] := 0;
  Target.WriteBuffer(Header[0], BlockSize);
end;

procedure TTarball.WriteFile(const AFileName, AName: string);
begin
  var Bytes := TFile.ReadAllBytes(AFileName);
  var IsProgram := IsElfFile(AFileName) and not ExtractFileName(AFileName).Contains('.so');
  WriteHeader(AName, if IsProgram then &755 else &644, Length(Bytes), TFile.GetLastWriteTime(AFileName), False);
  { to a whole block }
  var Rest := (BlockSize - Length(Bytes) mod BlockSize) mod BlockSize;
  SetLength(Bytes, Length(Bytes) + Rest);
  if Length(Bytes) > 0 then
    Target.WriteBuffer(Bytes[0], Length(Bytes));
end;

procedure TTarball.WriteFolder(const AFolder, AName: string);
begin
  if AName <> '' then
    WriteHeader(AName, &755, 0, TDirectory.GetLastWriteTime(AFolder), True);
  for var FileName in TDirectory.GetFiles(AFolder) do
    WriteFile(FileName, AName + ExtractFileName(FileName));
  for var Folder in TDirectory.GetDirectories(AFolder) do
    WriteFolder(Folder, AName + ExtractFileName(Folder) + '/');
end;

procedure WriteTarball(const AFolder, ARoot, AFileName: string);
const
  { a header of gzip, the largest window }
  GzipWindow = 15 + 16;
begin
  var Output := autofree TFileStream.Create(AFileName, fmCreate);
  var Compressed := autofree TZCompressionStream.Create(Output, zcDefault, GzipWindow);
  var Tarball := Default(TTarball);
  Tarball.Target := Compressed;
  Tarball.WriteFolder(ExcludeTrailingPathDelimiter(AFolder), if ARoot = '' then '' else ARoot + '/');
  { its end: two empty blocks }
  var Empty: TBytes := nil;
  SetLength(Empty, 2 * BlockSize);
  Compressed.WriteBuffer(Empty[0], Length(Empty));
end;

end.
