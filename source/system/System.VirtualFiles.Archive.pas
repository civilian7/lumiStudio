/// <summary>
///   The archives libarchive reads (7z, tar with its packed kinds, ISO, cab, cpio ...) as read only file systems
///   (System.VirtualFiles), over System.Compress' TArchiveReader. For a ZIP archive System.VirtualFiles.Zip is the better
///   one: it reads from any place and writes.
/// </summary>
/// <remarks>
///   <para>What it costs: the library goes through an archive from its start to its end only. Making the file system goes
///     through it once for the names; opening a file goes on to it from the one read last, or from the start again when it
///     lies before that one, and unpacks it whole into the memory. In a "solid" archive (7z, tar.gz) going on means
///     unpacking all that lies between. Reading files in the order the archive has them (<c>ArchiveOrder</c>) goes through
///     it once. The files read last are kept, up to 64 MB together. Several threads may read; they take turns.</para>
///   <para>The library's interface tells no times (Modified is 0) and no encryption (a locked archive raises
///     ffDamaged).</para>
/// </remarks>
unit System.VirtualFiles.Archive;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.VirtualFiles;
{$ENDREGION}

type
  { goes through the archive; shared by the files of the tree }
  IArchiveCursor = interface
    ['{D2E1B7F8-6C0B-4B5B-A2A7-1C64B8B2B7E5}']
    function ReadEntry(AIndex: Integer): IFileContent;
  end;

  /// <summary>An archive libarchive knows, read only.</summary>
  TArchiveFileSystem = class(TTreeFileSystem)
  strict private
    FCursor: IArchiveCursor;
    FOrder: TArray<string>;
    FRefused: TArray<TRefusedEntry>;
    procedure Load(const AFileName: string);
  protected
    function GetReadOnly: Boolean; override;
  public
    /// <summary>ffNotFound when the file is not there, ffDamaged when the library cannot read it, ffUnsupported without
    /// lumicompress.dll.</summary>
    /// <param name="AMaxFileSize">A file that says it is larger is not opened (ffUnsupported): it has to fit into the
    /// memory whole.</param>
    constructor Create(const AFileName: string; AMaxFileSize: Int64 = 1 shl 30);

    /// <summary>The files in the order the archive has them: read this way it is gone through once.</summary>
    property ArchiveOrder: TArray<string> read FOrder;
    /// <summary>The entries that are not shown, and why.</summary>
    property Refused: TArray<TRefusedEntry> read FRefused;
  end;

resourcestring
  SVfsArchiveDamaged = '압축 파일을 읽을 수 없습니다: %s';
  SVfsArchiveTooLarge = '메모리에 풀기에는 너무 큰 파일입니다: %s';

implementation

{$REGION 'uses'}
uses
  System.SyncObjs,
  System.Generics.Collections,
  System.Compress,
  System.Lang;
{$ENDREGION}

const
  CACHE_SIZE = 64 shl 20;

type
  TArchiveCursor = class(TInterfacedObject, IArchiveCursor)
  strict private
    FLock: TCriticalSection;
    FFileName: string;
    FMaxFileSize: Int64;
    FReader: TArchiveReader;
    { the entry Next gives next }
    FNext: Integer;
    FCache: TDictionary<Integer, IFileContent>;
    FCacheOrder: TList<Integer>;
    FCacheSize: Int64;
    procedure Keep(AIndex: Integer; const AContent: IFileContent);
  public
    constructor Create(const AFileName: string; AMaxFileSize: Int64);
    destructor Destroy; override;
    function ReadEntry(AIndex: Integer): IFileContent;
  end;

  TArchiveContent = class(TInterfacedObject, IFileContent)
  strict private
    FCursor: IArchiveCursor;
    FIndex: Integer;
    FSize: Int64;
  public
    constructor Create(const ACursor: IArchiveCursor; AIndex: Integer; ASize: Int64);
    function Size: Int64;
    function SeekCost: TSeekCost;
    function IsEncrypted: Boolean;
    function OpenRead: TStream;
  end;

constructor TArchiveCursor.Create(const AFileName: string; AMaxFileSize: Int64);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FFileName := AFileName;
  FMaxFileSize := AMaxFileSize;
  FCache := TDictionary<Integer, IFileContent>.Create;
  FCacheOrder := TList<Integer>.Create;
end;

destructor TArchiveCursor.Destroy;
begin
  FReader.Free;
  FCacheOrder.Free;
  FCache.Free;
  FLock.Free;
  inherited;
end;

procedure TArchiveCursor.Keep(AIndex: Integer; const AContent: IFileContent);
begin
  FCache.Add(AIndex, AContent);
  FCacheOrder.Add(AIndex);
  Inc(FCacheSize, AContent.Size);
  while (FCacheSize > CACHE_SIZE) and (FCacheOrder.Count > 1) do
  begin
    var LOldest := FCacheOrder[0];
    FCacheOrder.Delete(0);
    Dec(FCacheSize, FCache[LOldest].Size);
    FCache.Remove(LOldest);
  end;
end;

function TArchiveCursor.ReadEntry(AIndex: Integer): IFileContent;
begin
  FLock.Enter;
  try
    if FCache.TryGetValue(AIndex, Result) then
    begin
      FCacheOrder.Remove(AIndex);
      FCacheOrder.Add(AIndex);
      Exit;
    end;

    try
      if (FReader = nil) or (FNext > AIndex) then
      begin
        FreeAndNil(FReader);
        FNext := 0;
        FReader := TArchiveReader.CreateFromFile(FFileName);
      end;

      var LEntry: TArchiveEntry;
      while FNext <= AIndex do
      begin
        if not FReader.Next(LEntry) then
        begin
          raise EArchiveError.Create(FFileName);
        end;

        Inc(FNext);
      end;

      if LEntry.Size > FMaxFileSize then
      begin
        raise EFileSystemError.Create(ffUnsupported, SRes(@SVfsArchiveTooLarge, [LEntry.Name]));
      end;

      Result := TPagedContent.Create(FReader.ReadData);
      if Result.Size <> LEntry.Size then
      begin
        raise EArchiveError.Create(LEntry.Name);
      end;
    except
      on E: EArchiveError do
      begin
        { where it stands now nobody knows }
        FreeAndNil(FReader);
        raise EFileSystemError.Create(ffDamaged, SRes(@SVfsArchiveDamaged, [E.Message]));
      end;
    end;

    Keep(AIndex, Result);
  finally
    FLock.Leave;
  end;
end;

constructor TArchiveContent.Create(const ACursor: IArchiveCursor; AIndex: Integer; ASize: Int64);
begin
  inherited Create;
  FCursor := ACursor;
  FIndex := AIndex;
  FSize := ASize;
end;

function TArchiveContent.Size: Int64;
begin
  Result := FSize;
end;

function TArchiveContent.SeekCost: TSeekCost;
begin
  Result := scWhole;
end;

function TArchiveContent.IsEncrypted: Boolean;
begin
  Result := False;
end;

function TArchiveContent.OpenRead: TStream;
begin
  Result := FCursor.ReadEntry(FIndex).OpenRead;
end;

{$REGION 'TArchiveFileSystem'}
constructor TArchiveFileSystem.Create(const AFileName: string; AMaxFileSize: Int64);
begin
  inherited Create;
  if not System.SysUtils.FileExists(AFileName) then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [AFileName]));
  end;

  if not TArchive.Available then
  begin
    raise EFileSystemError.Create(ffUnsupported, SRes(@SDllNotAvailable));
  end;

  var LFileName := ExpandFileName(AFileName);
  FCursor := TArchiveCursor.Create(LFileName, AMaxFileSize);
  Load(LFileName);
end;

function TArchiveFileSystem.GetReadOnly: Boolean;
begin
  Result := True;
end;

procedure TArchiveFileSystem.Load(const AFileName: string);
begin
  var LEntries := TList<TArchiveEntry>.Create;
  { what other entries lie in is a folder, also where the archive does not end its name with a '/' }
  var LFolders := TDictionary<string, Boolean>.Create;
  try
    try
      var LReader := TArchiveReader.CreateFromFile(AFileName);
      try
        var LEntry: TArchiveEntry;
        while LReader.Next(LEntry) do
        begin
          LEntries.Add(LEntry);
          var LParent := TVirtualPath.ParentOf(StringReplace(LEntry.Name, '\', '/', [rfReplaceAll]).TrimRight(['/']));
          LFolders.AddOrSetValue(TVirtualPath.Key(LParent), True);
        end;
      finally
        LReader.Free;
      end;
    except
      on EArchiveError do
        raise EFileSystemError.Create(ffDamaged, SRes(@SVfsArchiveDamaged, [AFileName]));
    end;

    for var I := 0 to LEntries.Count - 1 do
    begin
      var LName := LEntries[I].Name;
      var LIsFolder := (LName <> '') and ((LName[Length(LName)] = '/') or (LName[Length(LName)] = '\') or
        LFolders.ContainsKey(TVirtualPath.Key(StringReplace(LName, '\', '/', [rfReplaceAll]))));
      var LReason: string;
      var LOther: TNode;
      var LNode := PlaceEntry(LName, LIsFolder, LReason, LOther);
      if LNode = nil then
      begin
        { the folder itself ('./') and a folder named twice are nothing to tell }
        if not LIsFolder or ((LOther = nil) and (LName <> './') and (LName <> '/')) then
        begin
          var LRefused: TRefusedEntry;
          LRefused.Name := LName;
          LRefused.Reason := LReason;
          FRefused := FRefused + [LRefused];
        end;

        Continue;
      end;

      LNode.Entry := I;
      if not LIsFolder then
      begin
        LNode.Content := TArchiveContent.Create(FCursor, I, LEntries[I].Size);
        FOrder := FOrder + [LNode.Path];
      end;
    end;
  finally
    LFolders.Free;
    LEntries.Free;
  end;
end;
{$ENDREGION}

{ in the package compress, which registers its strings itself }
var
  VfsArchiveResStrings: array[0..1] of TResStringItem;

initialization
  VfsArchiveResStrings[0].Res := @SVfsArchiveDamaged; VfsArchiveResStrings[0].Name := 'SVfsArchiveDamaged';
  VfsArchiveResStrings[1].Res := @SVfsArchiveTooLarge; VfsArchiveResStrings[1].Name := 'SVfsArchiveTooLarge';
  RegisterLangStrings('System.VirtualFiles.Archive', VfsArchiveResStrings);

finalization
  UnregisterLangStrings(VfsArchiveResStrings);

end.
