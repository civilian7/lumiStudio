unit LumiSetupPack;

{ Makes an installer of lumi's own Setup (source\setup). Two steps, so that the programs in it can be signed before they
  are packed (the installer itself after):

    MakeParts   setup.exe (the Setup program with the product's icon and version), uninstall.exe (the same program as the
                uninstaller, finished) and wizard.exe, in a folder
    Make        these, and the files, packed into one installer

  What it is told (lumiStudio's is tools\installer\lumiStudio.setup.json; paths are relative to it):

    appId, appName, version, publisher, url, supportUrl, updatesUrl   the uninstall entry's
    exe                     the program, in the folder it is installed to
    dir, group              the folder under Program Files, the Start menu's; else appName
    perMachine              for all users unless the user says otherwise
    startMenu, desktopIcon  a shortcut, an offered one (Setup.Install's TInstaller; a product's own class may ignore them)
    files                   the folder whose contents are installed
    icon, license, output   an .ico, a text file shown before the installation, the installer
    setup, wizard           the programs: bin\lumisetup.exe and lumisetupui.exe, or a product's own; wizard "" none }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Json;
{$ENDREGION}

type
  ESetupPack = class(Exception);

  TSetupPack = class
  strict private
    FSpec: TJsonObject;
    FBaseDir, FBinDir, FOutput: string;
    FOnSay: TProc<string>;
    procedure Say(const AText: string);
    function FullPath(const APath: string): string;
    { the program AKey names, else ADefault in bin }
    function ProgramOf(const AKey, ADefault: string): string;
    function ResourceScript: string;
    procedure GiveResources(const AProgram, AWorkDir: string);
  public
    { AInfo: this object's from here on; ABaseDir: what its paths are relative to; ABinDir: where lumi's programs are }
    constructor Create(AInfo: TJsonObject; const ABaseDir, ABinDir: string; const AOnSay: TProc<string>);
    destructor Destroy; override;
    procedure MakeParts(const ADir: string);
    { the installer's file name }
    function Make(const APartsDir: string): string;
    property Spec: TJsonObject read FSpec;
    property Output: string read FOutput write FOutput;
  end;

{ lumi setup <file.json> [Key=value ...] [--parts folder] [--make-parts | --pack]: the file's keys, and those given
  beside it; both steps or one of them; the exit code }
function SetupCommand: Integer;

implementation

{$REGION 'uses'}
uses
  System.Math, System.Classes, System.SyncObjs, System.Generics.Collections, System.Generics.Defaults, Winapi.Windows,
  System.Compress, LumiDeploy, LumiRun, Setup.Common, Setup.Payload, Setup.Lzma;
{$ENDREGION}

const
  StubName = 'lumisetup.exe';
  WizardName = 'lumisetupui.exe';
  SetupPart = 'setup.exe';
  UninstallPart = 'uninstall.exe';
  WizardPart = 'wizard.exe';
  { what one thread unpacks at a time: larger packs a little better and takes more memory at the user's }
  ChunkSize = 64 shl 20;

{ ---- LZMA2 ---- }

function ReadNumber(const ABytes: TBytes; var AAt: Integer): Int64;
begin
  { xz's numbers: seven bits a byte, the lowest first }
  Result := 0;
  var Shift := 0;
  while ABytes[AAt] and $80 <> 0 do
  begin
    Result := Result or (Int64(ABytes[AAt] and $7F) shl Shift);
    Inc(Shift, 7);
    Inc(AAt);
  end;
  Result := Result or (Int64(ABytes[AAt]) shl Shift);
  Inc(AAt);
end;

{ ABytes as a raw LZMA2 stream: what lumicompress.dll makes is an .xz file with one block, the stream is in it }
function PackBytes(const ABytes: TBytes; out ADictionary: Byte): TBytes;
begin
  var Xz := TCompress.CompressRaw(ABytes, caLzma, 9, 1);
  { stream header 12, block header: its size, flags, the filter (LZMA2 $21, one byte of properties) }
  var HeaderSize := (Integer(Xz[12]) + 1) * 4;
  var At := 14;
  if Xz[13] and $40 <> 0 then
    ReadNumber(Xz, At);
  if Xz[13] and $80 <> 0 then
    ReadNumber(Xz, At);
  if (Xz[13] and 3 <> 0) or (Xz[At] <> $21) or (Xz[At + 1] <> 1) then
    raise ESetupPack.Create('lumicompress.dll: not one LZMA2 filter');
  ADictionary := Xz[At + 2];
  { the index before the footer of 12: 0, the number of blocks, a block's size without its padding, its contents' }
  var IndexSize := (PInteger(@Xz[Length(Xz) - 8])^ + 1) * 4;
  At := Length(Xz) - 12 - IndexSize;
  if (Xz[At] <> 0) or (Xz[At + 1] <> 1) then
    raise ESetupPack.Create('lumicompress.dll: more than one block');
  Inc(At, 2);
  var Unpadded := ReadNumber(Xz, At);
  { the CRC-32 behind it }
  Result := Copy(Xz, 12 + HeaderSize, Unpadded - HeaderSize - 4);
end;

{ ---- a payload ---- }

function PayloadHead(AKind: Cardinal; AManifest: TJsonObject; AChunksSize: Int64): TBytes;
begin
  var Text := TEncoding.UTF8.GetBytes(AManifest.ToJSON(True));
  var Dictionary: Byte;
  var PackedText := PackBytes(Text, Dictionary);
  var Header := Default(TPayloadHeader);
  Move(PayloadMagic, Header.Magic, SizeOf(PayloadMagic));
  Header.Version := PayloadVersion;
  Header.Kind := AKind;
  Header.ManifestPacked := Length(PackedText);
  Header.ManifestSize := Length(Text);
  Header.ManifestProperty := Dictionary;
  Header.ManifestHash := Sha256(Text[0], Length(Text));
  Header.Size := SizeOf(Header) + Length(PackedText) + AChunksSize;
  Header.Crc := Crc32Of(Header, SizeOf(Header) - SizeOf(Header.Crc));
  SetLength(Result, SizeOf(Header));
  Move(Header, Result[0], SizeOf(Header));
  Result := Result + PackedText;
end;

{ ---- the description ---- }

constructor TSetupPack.Create(AInfo: TJsonObject; const ABaseDir, ABinDir: string; const AOnSay: TProc<string>);
begin
  FSpec := AInfo;
  FOnSay := AOnSay;
  FBinDir := IncludeTrailingPathDelimiter(ABinDir);
  FBaseDir := IncludeTrailingPathDelimiter(ABaseDir);
  for var Key in ['appId', 'appName', 'version', 'exe', 'files', 'output'] do
    if FSpec.S[Key] = '' then
      raise ESetupPack.CreateFmt('"%s" is missing', [Key]);
  for var Key in ['dir', 'group'] do
    if FSpec.S[Key] = '' then
      FSpec.S[Key] := FSpec.S['appName'];
  if FSpec.A['languages'].Count = 0 then
  begin
    FSpec.A['languages'].Add('ko');
    FSpec.A['languages'].Add('en');
  end;
  FOutput := FullPath(FSpec.S['output']);
end;

destructor TSetupPack.Destroy;
begin
  FSpec.Free;
  inherited;
end;

procedure TSetupPack.Say(const AText: string);
begin
  if Assigned(FOnSay) then
    FOnSay(AText);
end;

function TSetupPack.FullPath(const APath: string): string;
begin
  Result := ExpandFileName(if (Length(APath) > 1) and ((APath[2] = ':') or (Copy(APath, 1, 2) = '\\')) then APath else FBaseDir + APath);
end;

function TSetupPack.ProgramOf(const AKey, ADefault: string): string;
begin
  Result := if FSpec.S[AKey] <> '' then FullPath(FSpec.S[AKey]) else FBinDir + ADefault;
  if not FileExists(Result) then
    raise ESetupPack.Create(Result + ' not found');
end;

{ ---- the parts ---- }

function RcText(const AText: string): string;
begin
  Result := '"' + AText.Replace('\', '\\', [rfReplaceAll]).Replace('"', '""', [rfReplaceAll]) + '"';
end;

function TSetupPack.ResourceScript: string;
begin
  Result := '';
  var Icon := FSpec.S['icon'];
  if Icon <> '' then
    Result := 'MAINICON ICON "' + FullPath(Icon).Replace('\', '/', [rfReplaceAll]) + '"'#10;
  var Numbers: array[0..3] of Integer := [0, 0, 0, 0];
  var Parts := FSpec.S['version'].Split(['.', '-', '+']);
  for var I := 0 to Min(3, High(Parts)) do
    Numbers[I] := StrToIntDef(Parts[I], 0);
  var Commas := Format('%d,%d,%d,%d', [Numbers[0], Numbers[1], Numbers[2], Numbers[3]]);
  var Name := FSpec.S['appName'];
  Result := Result + '1 VERSIONINFO'#10'FILEVERSION ' + Commas + #10'PRODUCTVERSION ' + Commas +
    #10'FILEFLAGSMASK 0x3F'#10'FILEFLAGS 0x0'#10'FILEOS 0x40004'#10'FILETYPE 0x1'#10'FILESUBTYPE 0x0'#10'BEGIN'#10 +
    'BLOCK "StringFileInfo"'#10'BEGIN'#10'BLOCK "040904B0"'#10'BEGIN'#10 +
    'VALUE "CompanyName", ' + RcText(FSpec.S['publisher']) + #10 +
    'VALUE "FileDescription", ' + RcText(Name + ' Setup') + #10 +
    'VALUE "FileVersion", ' + RcText(FSpec.S['version']) + #10 +
    'VALUE "ProductName", ' + RcText(Name) + #10 +
    'VALUE "ProductVersion", ' + RcText(FSpec.S['version']) + #10 +
    { the notice that goes with Inno Setup's code }
    'VALUE "Comments", "lumi Setup. Contains altered parts of Inno Setup, Copyright (C) 1997-2026 Jordan Russell, ' +
    'Portions Copyright (C) 2000-2026 Martijn Laan. https://jrsoftware.org/"'#10 +
    'END'#10'END'#10'BLOCK "VarFileInfo"'#10'BEGIN'#10'VALUE "Translation", 0x409, 1200'#10'END'#10'END'#10;
end;

{ a resource's type or name in a .res, as UpdateResource takes it: $FFFF and a number, or a text }
function ReadResourceName(const ABytes: TBytes; var AAt: Integer): PChar;
begin
  if PWord(@ABytes[AAt])^ = $FFFF then
  begin
    Result := MAKEINTRESOURCE(PWord(@ABytes[AAt + 2])^);
    Inc(AAt, 4);
    Exit;
  end;
  Result := PChar(@ABytes[AAt]);
  Inc(AAt, (StrLen(Result) + 1) * 2);
end;

procedure TSetupPack.GiveResources(const AProgram, AWorkDir: string);
begin
  var Script := AWorkDir + 'setup.rc';
  WriteFileBytes(Script, TEncoding.UTF8.GetBytes(ResourceScript));
  var Answer: RawByteString;
  if RunCapture(FBinDir + 'lumires.exe', [Script, '-o', AWorkDir + 'setup.res'], AWorkDir, True, nil, Answer) <> 0 then
    raise ESetupPack.Create('lumires: ' + Trim(UTF8Decode(Answer)));
  var Bytes := ReadFileBytes(AWorkDir + 'setup.res');
  var Update := BeginUpdateResource(PChar(AProgram), False);
  if Update = 0 then
    RaiseLastOSError;
  var At := 0;
  while At + 32 <= Length(Bytes) do
  begin
    var DataSize := PInteger(@Bytes[At])^;
    var HeaderSize := PInteger(@Bytes[At + 4])^;
    var Field := At + 8;
    var Kind := ReadResourceName(Bytes, Field);
    var Name := ReadResourceName(Bytes, Field);
    Field := (Field + 3) and not 3;
    var Language := PWord(@Bytes[Field + 6])^;
    if (DataSize > 0) and not UpdateResource(Update, Kind, Name, Language, @Bytes[At + HeaderSize], DataSize) then
      RaiseLastOSError;
    Inc(At, (HeaderSize + DataSize + 3) and not 3);
  end;
  if not EndUpdateResource(Update, False) then
    RaiseLastOSError;
  System.SysUtils.DeleteFile(Script);
  System.SysUtils.DeleteFile(AWorkDir + 'setup.res');
end;

procedure TSetupPack.MakeParts(const ADir: string);
begin
  var Dir := IncludeTrailingPathDelimiter(ExpandFileName(ADir));
  ForceDirectories(Dir);
  WriteFileBytes(Dir + SetupPart, ReadFileBytes(ProgramOf('setup', StubName)));
  GiveResources(Dir + SetupPart, Dir);
  var Stub := ReadFileBytes(Dir + SetupPart);
  if EndOfImage(Stub) <> Length(Stub) then
    raise ESetupPack.Create(StubName + ': something follows its sections');
  var Info := autofree TJsonObject.Create;
  Info.S['appName'] := FSpec.S['appName'];
  WriteFileBytes(Dir + UninstallPart, Stub + PayloadHead(KindUninstall, Info, 0));
  System.SysUtils.DeleteFile(Dir + WizardPart);
  if not FSpec.Contains('wizard') or (FSpec.S['wizard'] <> '') then
  begin
    WriteFileBytes(Dir + WizardPart, ReadFileBytes(ProgramOf('wizard', WizardName)));
    GiveResources(Dir + WizardPart, Dir);
  end;
end;

{ ---- the files ---- }

type
  TSourceFile = class
  public
    FileName, Target: string;
    Order: string;
    Size, Time: Int64;
    Hash: THashBytes;
    IsProgram: Boolean;
    { the file with the same contents that is packed }
    Same: TSourceFile;
    { "parts": chunk, offset, size, hash, program }
    Parts: TJsonArray;
  end;

  TPiece = record
    Source: TSourceFile;
    FileOffset: Int64;
    Offset, Size: Integer;
    Part: TJsonArray;
  end;

  TPackChunk = class
  public
    Pieces: TArray<TPiece>;
    Size: Integer;
    Bytes: TBytes;
    PackedSize: Integer;
    Dictionary: Byte;
  end;

function IsProgramFile(const AHead: TBytes): Boolean;
begin
  Result := (Length(AHead) >= 512) and (AHead[0] = Ord('M')) and (AHead[1] = Ord('Z')) and (EndOfImage(AHead) > 0);
end;

procedure ReadSource(ASource: TSourceFile);
begin
  var Stream := autofree TFileStream.Create(LongPath(ASource.FileName), fmOpenRead or fmShareDenyWrite);
  ASource.Size := Stream.Size;
  var Created, Accessed, Written: TFileTime;
  GetFileTime(Stream.Handle, @Created, @Accessed, @Written);
  ASource.Time := Int64(Written);
end;

function ReadPiece(ASource: TSourceFile; AOffset: Int64; ASize: Integer): TBytes;
begin
  SetLength(Result, ASize);
  if ASize = 0 then
    Exit;
  var Stream := autofree TFileStream.Create(LongPath(ASource.FileName), fmOpenRead or fmShareDenyWrite);
  Stream.Position := AOffset;
  Stream.ReadBuffer(Result[0], ASize);
end;

type
  TPackThread = class(TThread)
  protected
    procedure Execute; override;
  public
    Work: TProc;
    Error: string;
  end;

procedure TPackThread.Execute;
begin
  try
    Work();
  except
    on E: Exception do
      Error := E.Message;
  end;
end;

{ AWork(0..ACount - 1) by AThreads threads }
procedure Together(ACount, AThreads: Integer; const AWork: TProc<Integer>);
begin
  var Next := 0;
  var Failed := False;
  var Threads: TArray<TPackThread> := nil;
  for var I := 1 to Max(1, Min(AThreads, ACount)) do
  begin
    var Thread := TPackThread.Create(True);
    Thread.Work := procedure
      begin
        while not Failed do
        begin
          var Index := InterlockedIncrement(Next) - 1;
          if Index >= ACount then
            Exit;
          try
            AWork(Index);
          except
            Failed := True;
            raise;
          end;
        end;
      end;
    Threads := Threads + [Thread];
  end;
  for var Thread in Threads do
    Thread.Start;
  var Error := '';
  for var Thread in Threads do
  begin
    Thread.WaitFor;
    if Error = '' then
      Error := Thread.Error;
    Thread.Free;
  end;
  if Error <> '' then
    raise ESetupPack.Create(Error);
end;

{ the packer takes about 700 MB for a chunk: as many as fit into a quarter of the free memory, 8 at most }
function PackThreads: Integer;
begin
  var Memory := Default(TMemoryStatusEx);
  Memory.dwLength := SizeOf(Memory);
  GlobalMemoryStatusEx(Memory);
  Result := EnsureRange(Int64(Memory.ullAvailPhys) div 4 div (800 shl 20), 1, EnsureRange(TThread.ProcessorCount, 1, 8));
end;

function TSetupPack.Make(const APartsDir: string): string;
begin
  var Parts := IncludeTrailingPathDelimiter(ExpandFileName(APartsDir));
  var Manifest := autofree FSpec.Clone as TJsonObject;
  for var Key in ['files', 'output', 'icon', 'setup', 'wizard'] do
    Manifest.Remove(Key);
  if FSpec.S['license'] <> '' then
    Manifest.S['license'] := TEncoding.UTF8.GetString(ReadFileBytes(FullPath(FSpec.S['license']))).TrimLeft([#$FEFF]);

  { Setup's program, without a signature: the installer gets its own when it is finished }
  var Stub := ReadFileBytes(Parts + SetupPart);
  SetLength(Stub, EndOfImage(Stub));
  if Length(Stub) = 0 then
    raise ESetupPack.Create(Parts + SetupPart + ' is not a program');
  var ChecksumAt, DirectoryAt: Integer;
  SignaturePlaces(Stub, ChecksumAt, DirectoryAt);
  FillChar(Stub[ChecksumAt], 4, 0);
  FillChar(Stub[DirectoryAt], 8, 0);
  { the uninstaller is that program too: only what differs is kept, the two places a signature changes and all behind }
  var Uninstall := ReadFileBytes(Parts + UninstallPart);
  var Info := Manifest.O['uninstaller'];
  Info.S['hash'] := HashToHex(Sha256(Uninstall[0], Length(Uninstall)));
  Info.S['checksum'] := BytesToHex(Copy(Uninstall, ChecksumAt, 4));
  Info.S['directory'] := BytesToHex(Copy(Uninstall, DirectoryAt, 8));
  Info.S['tail'] := BytesToHex(Copy(Uninstall, Length(Stub), MaxInt));
  FillChar(Uninstall[ChecksumAt], 4, 0);
  FillChar(Uninstall[DirectoryAt], 8, 0);
  if (Length(Uninstall) <= Length(Stub)) or not CompareMem(@Uninstall[0], @Stub[0], Length(Stub)) then
    raise ESetupPack.CreateFmt('%s and %s are not the same program', [SetupPart, UninstallPart]);

  var Sources := autofree TObjectList<TSourceFile>.Create(True);
  var Add := procedure(const AFileName, ATarget: string)
    begin
      var Source := TSourceFile.Create;
      Source.FileName := AFileName;
      Source.Target := ATarget;
      { files of a kind together, and those of the same name: they pack best }
      Source.Order := LowerCase(ExtractFileExt(AFileName) + #1 + ExtractFileName(AFileName) + #1 + AFileName);
      Sources.Add(Source);
    end;
  var Wizard: TSourceFile := nil;
  if FileExists(Parts + WizardPart) then
  begin
    Add(Parts + WizardPart, '');
    Wizard := Sources[0];
  end;
  var Folder := IncludeTrailingPathDelimiter(FullPath(FSpec.S['files']));
  for var FileName in FilesUnder(Folder) do
    Add(FileName, Copy(FileName, Length(Folder) + 1, MaxInt));
  if not FileExists(Folder + FSpec.S['exe']) then
    raise ESetupPack.CreateFmt('no %s in %s', [FSpec.S['exe'], Folder]);

  var Threads := PackThreads;
  Together(Sources.Count, TThread.ProcessorCount,
    procedure(AIndex: Integer)
    begin
      var Source := Sources[AIndex];
      ReadSource(Source);
      { a file larger than a chunk is split and has the hashes of its parts: it is not compared with others }
      var Bytes := ReadPiece(Source, 0, Min(Source.Size, ChunkSize));
      Source.IsProgram := (Source.Size <= ChunkSize) and IsProgramFile(Copy(Bytes, 0, 4096));
      Source.Hash := Sha256(Pointer(Bytes)^, Length(Bytes));
    end);
  Sources.Sort(TComparer<TSourceFile>.Construct(
    function(const ALeft, ARight: TSourceFile): Integer
    begin
      Result := CompareStr(ALeft.Order, ARight.Order);
    end));

  var Known := autofree TDictionary<string, TSourceFile>.Create;
  var Chunks := autofree TObjectList<TPackChunk>.Create(True);
  var FileList := Manifest.A['files'];
  var Total: Int64 := 0;
  var Kept: Int64 := 0;
  for var Source in Sources do
  begin
    Inc(Total, Source.Size);
    if Source <> Wizard then
    begin
      var Entry := FileList.AddObject;
      Entry.S['path'] := Source.Target;
      Entry.L['time'] := Source.Time;
      Source.Parts := Entry.A['parts'];
    end;
    if Source.Size = 0 then
      Continue;
    if Source.Size <= ChunkSize then
    begin
      var Key := HashToHex(Source.Hash);
      if Known.TryGetValue(Key, Source.Same) then
        Continue;
      Known.Add(Key, Source);
    end;
    Inc(Kept, Source.Size);
    var At: Int64 := 0;
    while At < Source.Size do
    begin
      var Size: Integer := Min(Source.Size - At, ChunkSize);
      if (Chunks.Count = 0) or (Int64(Chunks.Last.Size) + Size > ChunkSize) then
        Chunks.Add(TPackChunk.Create);
      var Piece := Default(TPiece);
      Piece.Source := Source;
      Piece.FileOffset := At;
      Piece.Offset := Chunks.Last.Size;
      Piece.Size := Size;
      { filled in here: chunk, offset, size, hash (when it is read), program }
      if Source <> Wizard then
      begin
        Piece.Part := Source.Parts.AddArray;
        Piece.Part.Add(Chunks.Count - 1);
        Piece.Part.Add(Piece.Offset);
        Piece.Part.Add(Size);
        Piece.Part.Add('');
        Piece.Part.Add(Ord(Source.IsProgram));
      end
      else
      begin
        if Source.Size > ChunkSize then
          raise ESetupPack.Create('the wizard is too large');
        { a chunk of its own: only that is unpacked to start it }
        if Piece.Offset > 0 then
        begin
          Chunks.Add(TPackChunk.Create);
          Piece.Offset := 0;
        end;
        Manifest.O['wizard'].I['chunk'] := Chunks.Count - 1;
        Manifest.O['wizard'].S['hash'] := HashToHex(Source.Hash);
      end;
      Chunks.Last.Pieces := Chunks.Last.Pieces + [Piece];
      Inc(Chunks.Last.Size, Size);
      if Source = Wizard then
        Chunks.Add(TPackChunk.Create);
      Inc(At, Size);
    end;
  end;
  if (Chunks.Count > 0) and (Chunks.Last.Size = 0) then
    Chunks.Delete(Chunks.Count - 1);
  Say(Format('  %d files, %.1f MB (%.1f MB without the same ones), %d chunks, %d threads', [FileList.Count, Total / 1e6,
    Kept / 1e6, Chunks.Count, Min(Threads, Chunks.Count)]));

  Together(Chunks.Count, Threads,
    procedure(AIndex: Integer)
    begin
      var Chunk := Chunks[AIndex];
      var Bytes: TBytes;
      SetLength(Bytes, Chunk.Size);
      for var Piece in Chunk.Pieces do
      begin
        var Read := ReadPiece(Piece.Source, Piece.FileOffset, Piece.Size);
        var Hash := Sha256(Read[0], Length(Read));
        if (Piece.Source.Size <= ChunkSize) and not SameHash(Hash, Piece.Source.Hash) then
          raise ESetupPack.Create('changed while it was packed: ' + Piece.Source.FileName);
        if Piece.Part <> nil then
          Piece.Part.S[3] := HashToHex(Hash);
        if Piece.Source.IsProgram then
          TransformCallInstructions(Read[0], Length(Read), True);
        Move(Read[0], Bytes[Piece.Offset], Length(Read));
      end;
      Chunk.Bytes := PackBytes(Bytes, Chunk.Dictionary);
      { what was packed is what will be unpacked: checked here, not at the user's }
      var Again: TBytes;
      SetLength(Again, Length(Bytes));
      if not LzmaDecode(Chunk.Bytes[0], Length(Chunk.Bytes), Chunk.Dictionary, Again[0], Length(Again)) or
        not CompareMem(@Again[0], @Bytes[0], Length(Bytes)) then
        raise ESetupPack.Create('a chunk does not unpack to what was packed');
    end);
  { the same contents: the same place }
  for var Source in Sources do
    if (Source.Same <> nil) and (Source.Parts <> nil) then
      if Source.Same.Parts = nil then
        raise ESetupPack.Create('the wizard itself is among the files')
      else
        for var I := 0 to Source.Same.Parts.Count - 1 do
          Source.Parts.Add(Source.Same.Parts.A[I].Clone);

  var ChunkList := Manifest.A['chunks'];
  var ChunksSize: Int64 := 0;
  for var Chunk in Chunks do
  begin
    var Entry := ChunkList.AddArray;
    Entry.Add(Length(Chunk.Bytes));
    Entry.Add(Chunk.Size);
    Entry.Add(Integer(Chunk.Dictionary));
    Inc(ChunksSize, Length(Chunk.Bytes));
  end;
  var Head := PayloadHead(KindSetup, Manifest, ChunksSize);
  Result := FOutput;
  ForceDirectories(ExtractFilePath(Result));
  var Temporary := Result + '.tmp';
  var Target := TFileStream.Create(Temporary, fmCreate);
  try
    Target.WriteBuffer(Stub[0], Length(Stub));
    Target.WriteBuffer(Head[0], Length(Head));
    for var Chunk in Chunks do
      Target.WriteBuffer(Chunk.Bytes[0], Length(Chunk.Bytes));
  finally
    Target.Free;
  end;
  if not MoveFileEx(PChar(Temporary), PChar(Result), MOVEFILE_REPLACE_EXISTING) then
    RaiseLastOSError;
  Say(Format('  %s (%.1f MB)', [Result, (Length(Stub) + Length(Head) + ChunksSize) / 1e6]));
end;

function SetupCommand: Integer;
begin
  Result := 0;
  var FileName := '';
  var Parts := '';
  var Values: TArray<string> := nil;
  var Making := True;
  var Packing := True;
  var I := 2;
  while I <= ParamCount do
  begin
    var Given := ParamStr(I);
    Inc(I);
    if Given = '--make-parts' then
      Packing := False
    else if Given = '--pack' then
      Making := False
    else if (Given = '--parts') and (I <= ParamCount) then
    begin
      Parts := ParamStr(I);
      Inc(I);
    end
    else if FileName = '' then
      FileName := Given
    else
      Values := Values + [Given];
  end;
  if (FileName = '') or FileName.StartsWith('-') or not (Making or Packing) then
  begin
    WriteLn('usage: lumi setup <file.json> [Key=value ...] [--parts folder] [--make-parts | --pack]');
    Exit(2);
  end;
  try
    FileName := ExpandFileName(FileName);
    var Info := TJsonObject.ParseFromFile(FileName) as TJsonObject;
    for var Value in Values do
      Info.S[Copy(Value, 1, Pos('=', Value) - 1)] := Copy(Value, Pos('=', Value) + 1, MaxInt);
    var Pack := autofree TSetupPack.Create(Info, ExtractFilePath(FileName), ExtractFilePath(ParamStr(0)),
      procedure(AText: string)
      begin
        WriteLn(AText);
      end);
    if Parts = '' then
      Parts := ChangeFileExt(Pack.Output, '') + '.parts';
    if Making then
      Pack.MakeParts(Parts);
    if Packing then
      Pack.Make(Parts);
  except
    on E: Exception do
    begin
      WriteLn('error: ' + E.Message);
      Result := 1;
    end;
  end;
end;

end.
