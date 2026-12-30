/// <summary>
///   File systems inside a program: one interface over a folder of the disk, the memory, an archive (a ZIP read and
///   written as if it were a folder), several of them mounted in one tree, and changes laid over a read only base.
/// </summary>
/// <remarks>
///   <para>This unit has the interface, the rules of the paths and the file system in memory. The others:
///     System.VirtualFiles.Folder (a folder of the disk), .Zip (a ZIP archive, read and written), .Mount (several in one
///     tree, and the overlay), .Archive (7z, tar and the others, read only; package compress) and .Host (Windows: shows
///     one to every program as a folder; package rtlwinx).</para>
///   <para>Paths are absolute within their file system and written with '/': '/letters/2026/a.txt'; '\' is taken too, and
///     '' or '/' is the root. Names keep their letters as they were given and are found whatever their case is, on every
///     file system alike. What Windows cannot have as a name, and what would leave the root ('..', a drive letter), is
///     refused in one place: <c>TVirtualPath.Normalize</c>.</para>
///   <para>Times are UTC. A file is open for one writer or for many readers, as on the disk of Windows; every method may be
///     called from any thread, a stream belongs to one thread at a time. A stream keeps its file system alive.</para>
///   <para>Keep a file system in a variable of the type <c>IFileSystem</c>: it is freed when the last one lets go.</para>
/// </remarks>
unit System.VirtualFiles;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>What went wrong in a file system.</summary>
  TFileSystemFault = (
    /// <summary>The disk or the library below said no; the message has its reason.</summary>
    ffFailed,
    /// <summary>There is no such file or folder.</summary>
    ffNotFound,
    /// <summary>There is one of this name already, or a folder is not empty.</summary>
    ffExists,
    /// <summary>The name is not allowed (it leaves the root, or Windows cannot have it).</summary>
    ffName,
    /// <summary>The file system, or this part of it, can only be read.</summary>
    ffReadOnly,
    /// <summary>The file is open.</summary>
    ffBusy,
    /// <summary>The archive or the file in it is damaged.</summary>
    ffDamaged,
    /// <summary>The file is encrypted and there is no password, or a wrong one.</summary>
    ffLocked,
    /// <summary>Another program changed the archive meanwhile.</summary>
    ffConflict,
    /// <summary>This file system cannot do that.</summary>
    ffUnsupported
  );

  /// <summary>The one exception of the file systems; Fault says which kind of trouble it is.</summary>
  EFileSystemError = class(Exception)
  strict private
    FFault: TFileSystemFault;
  public
    constructor Create(AFault: TFileSystemFault; const AMessage: string);
    property Fault: TFileSystemFault read FFault;
  end;

  /// <summary>What it costs to read a file from its middle.</summary>
  TSeekCost = (
    /// <summary>Nothing: only the bytes asked for are read.</summary>
    scDirect,
    /// <summary>
    ///   What lies before has to be unpacked once, on the way to the first place asked for; after that a jump costs a few
    ///   megabytes of unpacking at most (the way is remembered while the file system lives).
    /// </summary>
    scUnpackOnce,
    /// <summary>Opening the file unpacks it whole into the memory; from there every jump is free.</summary>
    scWhole
  );

  /// <summary>A file or a folder.</summary>
  TVirtualFileInfo = record
    /// <summary>The path within the file system: '/letters/a.txt'.</summary>
    Path: string;
    /// <summary>The last part of the path; '' for the root.</summary>
    Name: string;
    IsFolder: Boolean;
    /// <summary>In bytes, unpacked; 0 for a folder.</summary>
    Size: Int64;
    /// <summary>When it was changed last, UTC; 0: not known.</summary>
    Modified: TDateTime;
    SeekCost: TSeekCost;
    /// <summary>It lies encrypted in the archive.</summary>
    IsEncrypted: Boolean;
  end;

  /// <summary>How a file is opened for writing.</summary>
  TVirtualOpenMode = (
    /// <summary>A new file; ffExists when there is one.</summary>
    vomCreateNew,
    /// <summary>A new file, or the one there is, emptied.</summary>
    vomReplace,
    /// <summary>The file there is, with what is in it; the position is at its start.</summary>
    vomEdit,
    /// <summary>The file there is or a new one; the position is at its end.</summary>
    vomAppend
  );

  /// <summary>A file system. See the unit for the rules of the paths, times and threads.</summary>
  IFileSystem = interface
    ['{5B0C51D7-6E0B-4B0E-9C1B-2E6C6B0F7A31}']
    function GetReadOnly: Boolean;
    function GetHasChanges: Boolean;

    /// <summary>What the path names; False when there is nothing. Raises when the path is not allowed.</summary>
    function TryInfo(const APath: string; out AInfo: TVirtualFileInfo): Boolean;
    /// <summary>What the path names; ffNotFound when there is nothing.</summary>
    function Info(const APath: string): TVirtualFileInfo;
    function FileExists(const APath: string): Boolean;
    function FolderExists(const APath: string): Boolean;
    /// <summary>What is in a folder (not in its folders), by name.</summary>
    function List(const AFolder: string = '/'): TArray<TVirtualFileInfo>;
    /// <summary>What is in a folder and below it; a folder comes before what is in it.</summary>
    function ListAll(const AFolder: string = '/'): TArray<TVirtualFileInfo>;

    /// <summary>A file for reading, from any place. The caller frees the stream.</summary>
    function OpenRead(const APath: string): TStream;
    /// <summary>A file for writing (reading too). The folder has to be there. The caller frees the stream.</summary>
    function OpenWrite(const APath: string; AMode: TVirtualOpenMode = vomReplace): TStream;
    function ReadBytes(const APath: string): TBytes;
    procedure WriteBytes(const APath: string; const AData: TBytes);
    /// <summary>The text of a file: UTF-8 unless its first bytes say otherwise.</summary>
    function ReadText(const APath: string): string;
    /// <summary>Writes a text as UTF-8 without a mark in front.</summary>
    procedure WriteText(const APath, AText: string);

    /// <summary>Makes a folder and those above it; one that is there already is no error.</summary>
    procedure CreateFolder(const APath: string);
    /// <summary>Deletes a file or a folder; one with something in it only with ARecursive (else ffExists).</summary>
    procedure Delete(const APath: string; ARecursive: Boolean = False);
    /// <summary>Gives a file or a folder another name or place. With AReplace a file takes the place of a file.</summary>
    procedure Rename(const APath, ANewPath: string; AReplace: Boolean = False);
    procedure SetModified(const APath: string; AModifiedUtc: TDateTime);

    /// <summary>
    ///   Writes the changes of an archive (or of what is mounted) in one step: after a crash there is the old one whole or
    ///   the new one whole. A folder of the disk and the memory have nothing to collect: there it does nothing.
    /// </summary>
    procedure Commit;
    /// <summary>Forgets the changes since the last Commit, where they are collected.</summary>
    procedure Rollback;

    /// <summary>Nothing can be written here.</summary>
    property ReadOnly: Boolean read GetReadOnly;
    /// <summary>There are changes that Commit has not written yet.</summary>
    property HasChanges: Boolean read GetHasChanges;
  end;

  /// <summary>The rules of the paths, for every file system: the one place where a name is refused.</summary>
  TVirtualPath = class sealed
  public
    const
      Root = '/';
      /// <summary>Of one name; the file systems of Windows have no more.</summary>
      MaxNameLength = 255;
      /// <summary>Of a whole path: Windows' own limit.</summary>
      MaxPathLength = 32000;
  public
    /// <summary>
    ///   The path as the file systems write it: '/' in front and between, no '.' and no empty parts. Raises ffName for a
    ///   path that leaves the root and for a name Windows cannot have.
    /// </summary>
    class function Normalize(const APath: string): string; static;
    /// <summary>The same without an exception; AReason says why not.</summary>
    class function TryNormalize(const APath: string; out AResult, AReason: string): Boolean; static;
    /// <summary>Whether a name may be a file's; '' when it may, else the reason.</summary>
    class function NameProblem(const AName: string): string; static;
    /// <summary>What two paths or names have in common when they name the same file: the one rule of upper and lower case.</summary>
    class function Key(const APath: string): string; static;
    class function Same(const APath, AOther: string): Boolean; static;
    /// <summary>The folder a path is in; the root for the root.</summary>
    class function ParentOf(const APath: string): string; static;
    class function NameOf(const APath: string): string; static;
    /// <summary>A name behind a folder: '/a' and 'b.txt' give '/a/b.txt'.</summary>
    class function Join(const AFolder, AName: string): string; static;
    /// <summary>APath is AFolder or lies below it.</summary>
    class function IsWithin(const APath, AFolder: string): Boolean; static;
  end;

  /// <summary>
  ///   What the file systems have in common: the paths are checked here, once, and the methods with "Do" in front get them
  ///   as TVirtualPath.Normalize writes them. A new kind of file system overrides those.
  /// </summary>
  TFileSystemBase = class abstract(TInterfacedObject, IFileSystem)
  protected
    function GetReadOnly: Boolean; virtual;
    function GetHasChanges: Boolean; virtual;
    procedure CheckWritable; virtual;

    function DoTryInfo(const APath: string; out AInfo: TVirtualFileInfo): Boolean; virtual; abstract;
    function DoList(const AFolder: string): TArray<TVirtualFileInfo>; virtual; abstract;
    function DoOpenRead(const APath: string): TStream; virtual; abstract;
    function DoOpenWrite(const APath: string; AMode: TVirtualOpenMode): TStream; virtual; abstract;
    { the folders above are there already }
    procedure DoCreateFolder(const APath: string); virtual; abstract;
    { it is there; a folder looks empty, or everything in it is to go (ARecursive) }
    procedure DoDelete(const APath: string; ARecursive: Boolean); virtual; abstract;
    procedure DoRename(const APath, ANewPath: string; AReplace: Boolean); virtual; abstract;
    procedure DoSetModified(const APath: string; AModifiedUtc: TDateTime); virtual; abstract;
  public
    function TryInfo(const APath: string; out AInfo: TVirtualFileInfo): Boolean;
    function Info(const APath: string): TVirtualFileInfo;
    function FileExists(const APath: string): Boolean;
    function FolderExists(const APath: string): Boolean;
    function List(const AFolder: string = '/'): TArray<TVirtualFileInfo>;
    function ListAll(const AFolder: string = '/'): TArray<TVirtualFileInfo>;
    function OpenRead(const APath: string): TStream;
    function OpenWrite(const APath: string; AMode: TVirtualOpenMode = vomReplace): TStream;
    function ReadBytes(const APath: string): TBytes;
    procedure WriteBytes(const APath: string; const AData: TBytes);
    function ReadText(const APath: string): string;
    procedure WriteText(const APath, AText: string);
    procedure CreateFolder(const APath: string);
    procedure Delete(const APath: string; ARecursive: Boolean = False);
    procedure Rename(const APath, ANewPath: string; AReplace: Boolean = False);
    procedure SetModified(const APath: string; AModifiedUtc: TDateTime);
    procedure Commit; virtual;
    procedure Rollback; virtual;

    property ReadOnly: Boolean read GetReadOnly;
    property HasChanges: Boolean read GetHasChanges;
  end;

  /// <summary>The contents of a file of a tree: bytes in the memory, or an entry of an archive.</summary>
  IFileContent = interface
    ['{0B3E2A11-58B7-4E02-8E2F-5C9B2C2F4D10}']
    function Size: Int64;
    function SeekCost: TSeekCost;
    function IsEncrypted: Boolean;
    /// <summary>A stream for one thread; several may be open at once.</summary>
    function OpenRead: TStream;
  end;

  /// <summary>
  ///   Bytes in the memory in pages: growing does not copy what is there, and there is no limit of 2 GB. Read by many
  ///   threads or written by one.
  /// </summary>
  TPagedContent = class(TInterfacedObject, IFileContent)
  strict private
    const
      PAGE_SIZE = 1 shl 20;
      FIRST_SIZE = 256;
  strict private
    FPages: TArray<TBytes>;
    FSize: Int64;
  public
    constructor Create(const AData: TBytes = nil);

    function Size: Int64;
    function SeekCost: TSeekCost;
    function IsEncrypted: Boolean;
    function OpenRead: TStream;
    function ReadAt(APosition: Int64; ABuffer: PByte; ACount: Integer): Integer;
    procedure WriteAt(APosition: Int64; ABuffer: PByte; ACount: Integer);
    procedure SetSize(ASize: Int64);
  end;

  /// <summary>
  ///   A stream handed out by a file system: passes everything on to another one, keeps the file system alive and tells it
  ///   when it is freed.
  /// </summary>
  TFileSystemStream = class(TStream)
  strict private
    FInner: TStream;
    FKeep: IInterface;
    FOnClose: TProc;
    FCanWrite: Boolean;
  protected
    procedure SetSize(NewSize: Longint); override;
    procedure SetSize(const NewSize: Int64); override;
  public
    /// <summary>Owns AInner; AOnClose runs after AInner is freed.</summary>
    constructor Create(AInner: TStream; const AKeep: IInterface; ACanWrite: Boolean; const AOnClose: TProc);
    destructor Destroy; override;

    function Read(var Buffer; Count: Longint): Longint; override;
    function Write(const Buffer; Count: Longint): Longint; override;
    function Seek(const Offset: Int64; Origin: TSeekOrigin): Int64; override;
  end;

  /// <summary>
  ///   A file system whose folders and names are in the memory; the contents may lie elsewhere. The file system in memory
  ///   and those of the archives are made of it.
  /// </summary>
  TTreeFileSystem = class abstract(TFileSystemBase)
  protected type
    TNode = class
    public
      Name: string;
      Parent: TNode;
      { nil: a file }
      Children: TObjectDictionary<string, TNode>;
      Content: IFileContent;
      Modified: TDateTime;
      { the streams that are open }
      Readers: Integer;
      Writing: Boolean;
      { of a folder: no entry of the archive names it, only the files in it do }
      Implied: Boolean;
      { of an archive: the entry it came from, -1: none, or changed since }
      Entry: Integer;
      { of an archive: the place it had among the entries; new ones come behind }
      Order: Integer;

      constructor Create(AParent: TNode; const AName: string; AIsFolder: Boolean);
      destructor Destroy; override;
      function IsFolder: Boolean;
      function Path: string;
      function IsBusy: Boolean;
    end;
  strict private
    FLock: TLightweightMREW;
    FRoot: TNode;
    FChanged: Boolean;
    function InfoOf(ANode: TNode; const APath: string): TVirtualFileInfo;
    function Writer(ANode: TNode; AMode: TVirtualOpenMode): TStream;
  protected
    { these are called with the lock held }
    function Find(const APath: string): TNode;
    function Need(const APath: string): TNode;
    function AddNode(AParent: TNode; const AName: string; AIsFolder: Boolean): TNode;
    procedure Changed;
    { the place of an archive's entry in the tree, with the folders above it; nil with the reason when it cannot be shown:
      its name is not allowed, or there is one of this name already (then AOther is that one) }
    function PlaceEntry(const AName: string; AIsFolder: Boolean; out AReason: string; out AOther: TNode): TNode;
    function IsWriting(ANode: TNode): Boolean;
    { a new empty tree in place of the old one }
    procedure ClearTree;
    procedure BeginRead;
    procedure EndRead;
    procedure BeginWrite;
    procedure EndWrite;
    property RootNode: TNode read FRoot;
    property IsChanged: Boolean read FChanged write FChanged;

    function DoTryInfo(const APath: string; out AInfo: TVirtualFileInfo): Boolean; override;
    function DoList(const AFolder: string): TArray<TVirtualFileInfo>; override;
    function DoOpenRead(const APath: string): TStream; override;
    function DoOpenWrite(const APath: string; AMode: TVirtualOpenMode): TStream; override;
    procedure DoCreateFolder(const APath: string); override;
    procedure DoDelete(const APath: string; ARecursive: Boolean); override;
    procedure DoRename(const APath, ANewPath: string; AReplace: Boolean); override;
    procedure DoSetModified(const APath: string; AModifiedUtc: TDateTime); override;
  public
    constructor Create;
    destructor Destroy; override;
  end;

  /// <summary>A file system in the memory: gone with the last reference to it.</summary>
  TMemoryFileSystem = class(TTreeFileSystem)
  end;

  /// <summary>An entry of an archive that is not shown, and why.</summary>
  TRefusedEntry = record
    Name: string;
    Reason: string;
  end;

  /// <summary>What goes over several file systems.</summary>
  TVirtualFiles = class sealed
  public
    /// <summary>
    ///   Copies a file, or a folder with all that is in it, also from one file system to another. The times go along. What
    ///   is there already is replaced; other files of a folder that is there stay.
    /// </summary>
    class procedure Copy(const AFrom: IFileSystem; const APath: string; const ATo: IFileSystem;
      const ANewPath: string); static;
    class procedure SortByName(var AItems: TArray<TVirtualFileInfo>); static;
  end;

resourcestring
  SVfsNotFound = '파일이나 폴더가 없습니다: %s';
  SVfsExists = '같은 이름이 이미 있습니다: %s';
  SVfsNotEmpty = '폴더가 비어 있지 않습니다: %s';
  SVfsNotAFile = '파일이 아니라 폴더입니다: %s';
  SVfsNotAFolder = '폴더가 아니라 파일입니다: %s';
  SVfsReadOnly = '읽기 전용입니다';
  SVfsBusy = '파일이 열려 있습니다: %s';
  SVfsRoot = '최상위 폴더는 지우거나 이름을 바꿀 수 없습니다';
  SVfsIntoItself = '폴더를 자기 안으로 옮길 수 없습니다: %s';
  SVfsBadName = '쓸 수 없는 경로입니다: %s (%s)';
  SVfsNameLeavesRoot = '최상위 폴더 밖을 가리킵니다';
  SVfsNameCharacter = '이름에 쓸 수 없는 문자가 있습니다';
  SVfsNameReserved = 'Windows의 장치 이름입니다';
  SVfsNameEnd = '이름이 점이나 공백으로 끝납니다';
  SVfsNameLength = '너무 깁니다';
  SVfsStreamReadOnly = '읽기로 연 파일에는 쓸 수 없습니다';

implementation

{$REGION 'uses'}
uses
  System.Character,
  System.Generics.Defaults,
  System.Lang;
{$ENDREGION}

type
  { reads and writes the pages }
  TPagedStream = class(TStream)
  strict private
    FContent: TPagedContent;
    FKeep: IFileContent;
    FPosition: Int64;
  protected
    procedure SetSize(NewSize: Longint); override;
    procedure SetSize(const NewSize: Int64); override;
  public
    constructor Create(AContent: TPagedContent);
    function Read(var Buffer; Count: Longint): Longint; override;
    function Write(const Buffer; Count: Longint): Longint; override;
    function Seek(const Offset: Int64; Origin: TSeekOrigin): Int64; override;
  end;

constructor EFileSystemError.Create(AFault: TFileSystemFault; const AMessage: string);
begin
  inherited Create(AMessage);
  FFault := AFault;
end;

{$REGION 'TVirtualPath'}
{ CON, NUL, COM1 ...: also with an extension, and with the superscript digits Windows takes for 1, 2 and 3 }
function IsDeviceName(const AName: string): Boolean;
begin
  var LName := AName;
  var LDot := Pos('.', LName);
  if LDot > 0 then
  begin
    SetLength(LName, LDot - 1);
  end;

  LName := UpperCase(TrimRight(LName));
  if (LName = 'CON') or (LName = 'PRN') or (LName = 'AUX') or (LName = 'NUL') or (LName = 'CONIN$') or
    (LName = 'CONOUT$') then
  begin
    Exit(True);
  end;

  Result := (Length(LName) = 4) and ((Copy(LName, 1, 3) = 'COM') or (Copy(LName, 1, 3) = 'LPT')) and
    (((LName[4] >= '0') and (LName[4] <= '9')) or (LName[4] = #$00B9) or (LName[4] = #$00B2) or (LName[4] = #$00B3));
end;

class function TVirtualPath.NameProblem(const AName: string): string;
begin
  Result := '';
  if (AName = '') or (AName = '.') or (AName = '..') then
  begin
    Exit(SRes(@SVfsNameLeavesRoot));
  end;

  if Length(AName) > MaxNameLength then
  begin
    Exit(SRes(@SVfsNameLength));
  end;

  for var I := 1 to Length(AName) do
  begin
    case AName[I] of
      #0..#31, '<', '>', ':', '"', '/', '\', '|', '?', '*':
        Exit(SRes(@SVfsNameCharacter));
    end;
  end;

  { Windows takes them off without a word: 'a.txt.' would be 'a.txt' }
  if (AName[Length(AName)] = '.') or (AName[Length(AName)] = ' ') then
  begin
    Exit(SRes(@SVfsNameEnd));
  end;

  if IsDeviceName(AName) then
  begin
    Exit(SRes(@SVfsNameReserved));
  end;
end;

class function TVirtualPath.TryNormalize(const APath: string; out AResult, AReason: string): Boolean;
begin
  AResult := '';
  AReason := '';
  if Length(APath) > MaxPathLength then
  begin
    AReason := SRes(@SVfsNameLength);
    Exit(False);
  end;

  { \\server\share, \\?\ and the like are of the disk, not of here }
  if (Length(APath) >= 2) and CharInSet(APath[1], ['/', '\']) and CharInSet(APath[2], ['/', '\']) then
  begin
    AReason := SRes(@SVfsNameLeavesRoot);
    Exit(False);
  end;

  var LStart := 1;
  for var I := 1 to Length(APath) + 1 do
  begin
    if (I <= Length(APath)) and (APath[I] <> '/') and (APath[I] <> '\') then
    begin
      Continue;
    end;

    var LPart := Copy(APath, LStart, I - LStart);
    LStart := I + 1;
    if (LPart = '') or (LPart = '.') then
    begin
      Continue;
    end;

    AReason := NameProblem(LPart);
    if AReason <> '' then
    begin
      AResult := '';
      Exit(False);
    end;

    AResult := AResult + '/' + LPart;
  end;

  if AResult = '' then
  begin
    AResult := Root;
  end;

  Result := True;
end;

class function TVirtualPath.Normalize(const APath: string): string;
begin
  var LReason: string;
  if not TryNormalize(APath, Result, LReason) then
  begin
    raise EFileSystemError.Create(ffName, SRes(@SVfsBadName, [Copy(APath, 1, 300), LReason]));
  end;
end;

class function TVirtualPath.Key(const APath: string): string;
begin
  { letter by letter and in no country's way, as NTFS does it: no letter becomes two (German sharp s stays) }
  Result := APath;
  UniqueString(Result);
  for var I := 1 to Length(Result) do
  begin
    var LChar := Result[I];
    if LChar < #128 then
    begin
      if (LChar >= 'a') and (LChar <= 'z') then
      begin
        Result[I] := Char(Ord(LChar) - 32);
      end;
    end
    else if not LChar.IsSurrogate then
    begin
      Result[I] := TCharacter.ToUpper(LChar);
    end;
  end;
end;

class function TVirtualPath.Same(const APath, AOther: string): Boolean;
begin
  Result := (Length(APath) = Length(AOther)) and ((APath = AOther) or (Key(APath) = Key(AOther)));
end;

class function TVirtualPath.ParentOf(const APath: string): string;
begin
  var LSlash := LastDelimiter('/', APath);
  if LSlash <= 1 then
  begin
    Exit(Root);
  end;

  Result := Copy(APath, 1, LSlash - 1);
end;

class function TVirtualPath.NameOf(const APath: string): string;
begin
  Result := Copy(APath, LastDelimiter('/', APath) + 1, MaxInt);
end;

class function TVirtualPath.Join(const AFolder, AName: string): string;
begin
  if (AFolder = '') or (AFolder = Root) then
  begin
    Exit(Root + AName);
  end;

  Result := AFolder + '/' + AName;
end;

class function TVirtualPath.IsWithin(const APath, AFolder: string): Boolean;
begin
  if AFolder = Root then
  begin
    Exit(True);
  end;

  Result := (Length(APath) >= Length(AFolder)) and Same(Copy(APath, 1, Length(AFolder)), AFolder) and
    ((Length(APath) = Length(AFolder)) or (APath[Length(AFolder) + 1] = '/'));
end;
{$ENDREGION}

{$REGION 'TFileSystemBase'}
function TFileSystemBase.GetReadOnly: Boolean;
begin
  Result := False;
end;

function TFileSystemBase.GetHasChanges: Boolean;
begin
  Result := False;
end;

procedure TFileSystemBase.CheckWritable;
begin
  if GetReadOnly then
  begin
    raise EFileSystemError.Create(ffReadOnly, SRes(@SVfsReadOnly));
  end;
end;

function TFileSystemBase.TryInfo(const APath: string; out AInfo: TVirtualFileInfo): Boolean;
begin
  AInfo := Default(TVirtualFileInfo);
  Result := DoTryInfo(TVirtualPath.Normalize(APath), AInfo);
end;

function TFileSystemBase.Info(const APath: string): TVirtualFileInfo;
begin
  var LPath := TVirtualPath.Normalize(APath);
  Result := Default(TVirtualFileInfo);
  if not DoTryInfo(LPath, Result) then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [LPath]));
  end;
end;

function TFileSystemBase.FileExists(const APath: string): Boolean;
begin
  var LInfo: TVirtualFileInfo;
  Result := TryInfo(APath, LInfo) and not LInfo.IsFolder;
end;

function TFileSystemBase.FolderExists(const APath: string): Boolean;
begin
  var LInfo: TVirtualFileInfo;
  Result := TryInfo(APath, LInfo) and LInfo.IsFolder;
end;

function TFileSystemBase.List(const AFolder: string): TArray<TVirtualFileInfo>;
begin
  var LInfo := Info(AFolder);
  if not LInfo.IsFolder then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotAFolder, [LInfo.Path]));
  end;

  Result := DoList(LInfo.Path);
  TVirtualFiles.SortByName(Result);
end;

function TFileSystemBase.ListAll(const AFolder: string): TArray<TVirtualFileInfo>;
begin
  var LFound := TList<TVirtualFileInfo>.Create;
  try
    { without recursion: a hostile archive may have folders in folders without end }
    var LPending := TStack<TVirtualFileInfo>.Create;
    try
      var LItems := List(AFolder);
      for var I := High(LItems) downto 0 do
      begin
        LPending.Push(LItems[I]);
      end;

      while LPending.Count > 0 do
      begin
        var LItem := LPending.Pop;
        LFound.Add(LItem);
        if LItem.IsFolder then
        begin
          LItems := List(LItem.Path);
          for var I := High(LItems) downto 0 do
          begin
            LPending.Push(LItems[I]);
          end;
        end;
      end;
    finally
      LPending.Free;
    end;

    Result := LFound.ToArray;
  finally
    LFound.Free;
  end;
end;

function TFileSystemBase.OpenRead(const APath: string): TStream;
begin
  Result := DoOpenRead(TVirtualPath.Normalize(APath));
end;

function TFileSystemBase.OpenWrite(const APath: string; AMode: TVirtualOpenMode): TStream;
begin
  var LPath := TVirtualPath.Normalize(APath);
  CheckWritable;
  Result := DoOpenWrite(LPath, AMode);
end;

function TFileSystemBase.ReadBytes(const APath: string): TBytes;
begin
  Result := nil;
  var LStream := OpenRead(APath);
  try
    SetLength(Result, LStream.Size);
    if Length(Result) > 0 then
    begin
      LStream.ReadBuffer(Result[0], Length(Result));
    end;
  finally
    LStream.Free;
  end;
end;

procedure TFileSystemBase.WriteBytes(const APath: string; const AData: TBytes);
begin
  var LStream := OpenWrite(APath, vomReplace);
  try
    if Length(AData) > 0 then
    begin
      LStream.WriteBuffer(AData[0], Length(AData));
    end;
  finally
    LStream.Free;
  end;
end;

function TFileSystemBase.ReadText(const APath: string): string;
begin
  var LBytes := ReadBytes(APath);
  var LEncoding: TEncoding := nil;
  var LMark := TEncoding.GetBufferEncoding(LBytes, LEncoding, TEncoding.UTF8);
  Result := LEncoding.GetString(LBytes, LMark, Length(LBytes) - LMark);
end;

procedure TFileSystemBase.WriteText(const APath, AText: string);
begin
  WriteBytes(APath, TEncoding.UTF8.GetBytes(AText));
end;

procedure TFileSystemBase.CreateFolder(const APath: string);
begin
  var LPath := TVirtualPath.Normalize(APath);
  CheckWritable;
  { from the top, so that a file in the way is found before anything is made }
  var LMissing: TArray<string> := nil;
  var LFolder := LPath;
  while LFolder <> TVirtualPath.Root do
  begin
    var LInfo: TVirtualFileInfo;
    if DoTryInfo(LFolder, LInfo) then
    begin
      if not LInfo.IsFolder then
      begin
        raise EFileSystemError.Create(ffExists, SRes(@SVfsNotAFolder, [LFolder]));
      end;

      Break;
    end;

    LMissing := LMissing + [LFolder];
    LFolder := TVirtualPath.ParentOf(LFolder);
  end;

  for var I := High(LMissing) downto 0 do
  begin
    DoCreateFolder(LMissing[I]);
  end;
end;

procedure TFileSystemBase.Delete(const APath: string; ARecursive: Boolean);
begin
  var LInfo := Info(APath);
  CheckWritable;
  if LInfo.Path = TVirtualPath.Root then
  begin
    raise EFileSystemError.Create(ffUnsupported, SRes(@SVfsRoot));
  end;

  if LInfo.IsFolder and not ARecursive and (Length(DoList(LInfo.Path)) > 0) then
  begin
    raise EFileSystemError.Create(ffExists, SRes(@SVfsNotEmpty, [LInfo.Path]));
  end;

  DoDelete(LInfo.Path, ARecursive);
end;

procedure TFileSystemBase.Rename(const APath, ANewPath: string; AReplace: Boolean);
begin
  var LNew := TVirtualPath.Normalize(ANewPath);
  var LInfo := Info(APath);
  CheckWritable;
  if (LInfo.Path = TVirtualPath.Root) or (LNew = TVirtualPath.Root) then
  begin
    raise EFileSystemError.Create(ffUnsupported, SRes(@SVfsRoot));
  end;

  if LInfo.Path = LNew then
  begin
    Exit;
  end;

  if not TVirtualPath.Same(LInfo.Path, LNew) then
  begin
    if LInfo.IsFolder and TVirtualPath.IsWithin(LNew, LInfo.Path) then
    begin
      raise EFileSystemError.Create(ffName, SRes(@SVfsIntoItself, [LNew]));
    end;

    var LThere: TVirtualFileInfo;
    if DoTryInfo(LNew, LThere) and (not AReplace or LThere.IsFolder or LInfo.IsFolder) then
    begin
      raise EFileSystemError.Create(ffExists, SRes(@SVfsExists, [LNew]));
    end;

    var LParent := TVirtualPath.ParentOf(LNew);
    if not DoTryInfo(LParent, LThere) or not LThere.IsFolder then
    begin
      raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [LParent]));
    end;
  end;

  DoRename(LInfo.Path, LNew, AReplace);
end;

procedure TFileSystemBase.SetModified(const APath: string; AModifiedUtc: TDateTime);
begin
  var LInfo := Info(APath);
  CheckWritable;
  DoSetModified(LInfo.Path, AModifiedUtc);
end;

procedure TFileSystemBase.Commit;
begin
end;

procedure TFileSystemBase.Rollback;
begin
end;
{$ENDREGION}

{$REGION 'TPagedContent'}
constructor TPagedContent.Create(const AData: TBytes);
begin
  inherited Create;
  if Length(AData) > 0 then
  begin
    WriteAt(0, @AData[0], Length(AData));
  end;
end;

function TPagedContent.Size: Int64;
begin
  Result := FSize;
end;

function TPagedContent.SeekCost: TSeekCost;
begin
  Result := scDirect;
end;

function TPagedContent.IsEncrypted: Boolean;
begin
  Result := False;
end;

function TPagedContent.OpenRead: TStream;
begin
  Result := TPagedStream.Create(Self);
end;

function TPagedContent.ReadAt(APosition: Int64; ABuffer: PByte; ACount: Integer): Integer;
begin
  Result := 0;
  if (ACount <= 0) or (APosition < 0) or (APosition >= FSize) then
  begin
    Exit;
  end;

  if ACount > FSize - APosition then
  begin
    ACount := FSize - APosition;
  end;

  while Result < ACount do
  begin
    var LPage := Integer((APosition + Result) div PAGE_SIZE);
    var LOffset := Integer((APosition + Result) mod PAGE_SIZE);
    var LCount := PAGE_SIZE - LOffset;
    if LCount > ACount - Result then
    begin
      LCount := ACount - Result;
    end;

    Move(FPages[LPage][LOffset], ABuffer[Result], LCount);
    Inc(Result, LCount);
  end;
end;

procedure TPagedContent.WriteAt(APosition: Int64; ABuffer: PByte; ACount: Integer);
begin
  if ACount <= 0 then
  begin
    Exit;
  end;

  if APosition + ACount > FSize then
  begin
    SetSize(APosition + ACount);
  end;

  var LDone := 0;
  while LDone < ACount do
  begin
    var LPage := Integer((APosition + LDone) div PAGE_SIZE);
    var LOffset := Integer((APosition + LDone) mod PAGE_SIZE);
    var LCount := PAGE_SIZE - LOffset;
    if LCount > ACount - LDone then
    begin
      LCount := ACount - LDone;
    end;

    Move(ABuffer[LDone], FPages[LPage][LOffset], LCount);
    Inc(LDone, LCount);
  end;
end;

procedure TPagedContent.SetSize(ASize: Int64);
begin
  if ASize < 0 then
  begin
    ASize := 0;
  end;

  var LCount := Integer((ASize + PAGE_SIZE - 1) div PAGE_SIZE);
  if ASize < FSize then
  begin
    { what grows back later has to be zeros }
    SetLength(FPages, LCount);
    if LCount > 0 then
    begin
      var LRest := Integer(ASize - Int64(LCount - 1) * PAGE_SIZE);
      if LRest < Length(FPages[LCount - 1]) then
      begin
        FillChar(FPages[LCount - 1][LRest], Length(FPages[LCount - 1]) - LRest, 0);
      end;
    end;

    FSize := ASize;
    Exit;
  end;

  var LOld := Length(FPages);
  if LCount > LOld then
  begin
    SetLength(FPages, LCount);
  end;

  { only the last page may be shorter than a page; the bytes SetLength adds are zeros }
  for var I := LOld - 1 to LCount - 1 do
  begin
    if I < 0 then
    begin
      Continue;
    end;

    var LNeeded := PAGE_SIZE;
    if I = LCount - 1 then
    begin
      LNeeded := Integer(ASize - Int64(I) * PAGE_SIZE);
    end;

    if Length(FPages[I]) < LNeeded then
    begin
      var LLength := Length(FPages[I]);
      if LLength = 0 then
      begin
        LLength := FIRST_SIZE;
      end;

      while LLength < LNeeded do
      begin
        LLength := LLength * 2;
      end;

      SetLength(FPages[I], LLength);
    end;
  end;

  FSize := ASize;
end;

constructor TPagedStream.Create(AContent: TPagedContent);
begin
  inherited Create;
  FContent := AContent;
  FKeep := AContent;
end;

procedure TPagedStream.SetSize(NewSize: Longint);
begin
  SetSize(Int64(NewSize));
end;

procedure TPagedStream.SetSize(const NewSize: Int64);
begin
  FContent.SetSize(NewSize);
  if FPosition > FContent.Size then
  begin
    FPosition := FContent.Size;
  end;
end;

function TPagedStream.Read(var Buffer; Count: Longint): Longint;
begin
  Result := FContent.ReadAt(FPosition, @Buffer, Count);
  Inc(FPosition, Result);
end;

function TPagedStream.Write(const Buffer; Count: Longint): Longint;
begin
  FContent.WriteAt(FPosition, @Buffer, Count);
  Inc(FPosition, Count);
  Result := Count;
end;

function TPagedStream.Seek(const Offset: Int64; Origin: TSeekOrigin): Int64;
begin
  case Origin of
    soBeginning: Result := Offset;
    soCurrent: Result := FPosition + Offset;
  else
    Result := FContent.Size + Offset;
  end;

  if Result < 0 then
  begin
    Result := 0;
  end;

  FPosition := Result;
end;
{$ENDREGION}

{$REGION 'TFileSystemStream'}
constructor TFileSystemStream.Create(AInner: TStream; const AKeep: IInterface; ACanWrite: Boolean;
  const AOnClose: TProc);
begin
  inherited Create;
  FInner := AInner;
  FKeep := AKeep;
  FCanWrite := ACanWrite;
  FOnClose := AOnClose;
end;

destructor TFileSystemStream.Destroy;
begin
  FreeAndNil(FInner);
  if Assigned(FOnClose) then
  begin
    FOnClose();
    FOnClose := nil;
  end;

  inherited;
end;

procedure TFileSystemStream.SetSize(NewSize: Longint);
begin
  SetSize(Int64(NewSize));
end;

procedure TFileSystemStream.SetSize(const NewSize: Int64);
begin
  if not FCanWrite then
  begin
    raise EFileSystemError.Create(ffReadOnly, SRes(@SVfsStreamReadOnly));
  end;

  FInner.Size := NewSize;
end;

function TFileSystemStream.Read(var Buffer; Count: Longint): Longint;
begin
  Result := FInner.Read(Buffer, Count);
end;

function TFileSystemStream.Write(const Buffer; Count: Longint): Longint;
begin
  if not FCanWrite then
  begin
    raise EFileSystemError.Create(ffReadOnly, SRes(@SVfsStreamReadOnly));
  end;

  Result := FInner.Write(Buffer, Count);
end;

function TFileSystemStream.Seek(const Offset: Int64; Origin: TSeekOrigin): Int64;
begin
  Result := FInner.Seek(Offset, Origin);
end;
{$ENDREGION}

{$REGION 'TTreeFileSystem'}
constructor TTreeFileSystem.TNode.Create(AParent: TNode; const AName: string; AIsFolder: Boolean);
begin
  inherited Create;
  Parent := AParent;
  Name := AName;
  Entry := -1;
  Order := MaxInt;
  if AIsFolder then
  begin
    Children := TObjectDictionary<string, TNode>.Create([doOwnsValues]);
  end;
end;

destructor TTreeFileSystem.TNode.Destroy;
begin
  Children.Free;
  inherited;
end;

function TTreeFileSystem.TNode.IsFolder: Boolean;
begin
  Result := Children <> nil;
end;

function TTreeFileSystem.TNode.Path: string;
begin
  if Parent = nil then
  begin
    Exit(TVirtualPath.Root);
  end;

  Result := '/' + Name;
  var LNode := Parent;
  while LNode.Parent <> nil do
  begin
    Result := '/' + LNode.Name + Result;
    LNode := LNode.Parent;
  end;
end;

function TTreeFileSystem.TNode.IsBusy: Boolean;
begin
  if not IsFolder then
  begin
    Exit(Writing or (Readers > 0));
  end;

  for var LChild in Children.Values do
  begin
    if LChild.IsBusy then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

constructor TTreeFileSystem.Create;
begin
  inherited Create;
  FRoot := TNode.Create(nil, '', True);
end;

destructor TTreeFileSystem.Destroy;
begin
  FRoot.Free;
  inherited;
end;

procedure TTreeFileSystem.BeginRead;
begin
  FLock.BeginRead;
end;

procedure TTreeFileSystem.EndRead;
begin
  FLock.EndRead;
end;

procedure TTreeFileSystem.BeginWrite;
begin
  FLock.BeginWrite;
end;

procedure TTreeFileSystem.EndWrite;
begin
  FLock.EndWrite;
end;

procedure TTreeFileSystem.Changed;
begin
  FChanged := True;
end;

procedure TTreeFileSystem.ClearTree;
begin
  var LOld := FRoot;
  FRoot := TNode.Create(nil, '', True);
  LOld.Free;
end;

function TTreeFileSystem.Find(const APath: string): TNode;
begin
  Result := FRoot;
  if APath = TVirtualPath.Root then
  begin
    Exit;
  end;

  var LPath := TVirtualPath.Key(APath);
  var LStart := 2;
  for var I := 2 to Length(LPath) + 1 do
  begin
    if (I <= Length(LPath)) and (LPath[I] <> '/') then
    begin
      Continue;
    end;

    var LNext: TNode;
    if not Result.IsFolder or not Result.Children.TryGetValue(Copy(LPath, LStart, I - LStart), LNext) then
    begin
      Exit(nil);
    end;

    Result := LNext;
    LStart := I + 1;
  end;
end;

function TTreeFileSystem.Need(const APath: string): TNode;
begin
  Result := Find(APath);
  if Result = nil then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [APath]));
  end;
end;

function TTreeFileSystem.AddNode(AParent: TNode; const AName: string; AIsFolder: Boolean): TNode;
begin
  Result := TNode.Create(AParent, AName, AIsFolder);
  AParent.Children.Add(TVirtualPath.Key(AName), Result);
end;

function TTreeFileSystem.PlaceEntry(const AName: string; AIsFolder: Boolean; out AReason: string;
  out AOther: TNode): TNode;
begin
  Result := nil;
  AOther := nil;
  var LPath: string;
  if not TVirtualPath.TryNormalize(AName, LPath, AReason) then
  begin
    Exit;
  end;

  if LPath = TVirtualPath.Root then
  begin
    { './' of a tar }
    AReason := SRes(@SVfsNameLeavesRoot);
    Exit;
  end;

  var LFolder := FRoot;
  var LParts := Copy(LPath, 2, MaxInt).Split(['/']);
  for var I := 0 to High(LParts) - 1 do
  begin
    var LNext: TNode;
    if not LFolder.Children.TryGetValue(TVirtualPath.Key(LParts[I]), LNext) then
    begin
      LNext := AddNode(LFolder, LParts[I], True);
      LNext.Implied := True;
    end
    else if not LNext.IsFolder then
    begin
      AReason := SRes(@SVfsNotAFolder, [LNext.Path]);
      Exit;
    end;

    LFolder := LNext;
  end;

  var LName := LParts[High(LParts)];
  if LFolder.Children.TryGetValue(TVirtualPath.Key(LName), Result) then
  begin
    if AIsFolder and Result.IsFolder and Result.Implied then
    begin
      { its own entry comes behind the files in it }
      Result.Implied := False;
      Exit;
    end;

    AOther := Result;
    Result := nil;
    AReason := SRes(@SVfsExists, [LPath]);
    Exit;
  end;

  Result := AddNode(LFolder, LName, AIsFolder);
end;

function TTreeFileSystem.IsWriting(ANode: TNode): Boolean;
begin
  if not ANode.IsFolder then
  begin
    Exit(ANode.Writing);
  end;

  for var LChild in ANode.Children.Values do
  begin
    if IsWriting(LChild) then
    begin
      Exit(True);
    end;
  end;

  Result := False;
end;

function TTreeFileSystem.InfoOf(ANode: TNode; const APath: string): TVirtualFileInfo;
begin
  Result := Default(TVirtualFileInfo);
  Result.Path := APath;
  Result.Name := ANode.Name;
  Result.IsFolder := ANode.IsFolder;
  Result.Modified := ANode.Modified;
  if ANode.Content <> nil then
  begin
    Result.Size := ANode.Content.Size;
    Result.SeekCost := ANode.Content.SeekCost;
    Result.IsEncrypted := ANode.Content.IsEncrypted;
  end;
end;

function TTreeFileSystem.DoTryInfo(const APath: string; out AInfo: TVirtualFileInfo): Boolean;
begin
  AInfo := Default(TVirtualFileInfo);
  BeginRead;
  try
    var LNode := Find(APath);
    Result := LNode <> nil;
    if Result then
    begin
      AInfo := InfoOf(LNode, LNode.Path);
    end;
  finally
    EndRead;
  end;
end;

function TTreeFileSystem.DoList(const AFolder: string): TArray<TVirtualFileInfo>;
begin
  Result := nil;
  BeginRead;
  try
    var LNode := Need(AFolder);
    if not LNode.IsFolder then
    begin
      raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotAFolder, [AFolder]));
    end;

    var LFolder := LNode.Path;
    SetLength(Result, LNode.Children.Count);
    var LCount := 0;
    for var LChild in LNode.Children.Values do
    begin
      Result[LCount] := InfoOf(LChild, TVirtualPath.Join(LFolder, LChild.Name));
      Inc(LCount);
    end;
  finally
    EndRead;
  end;
end;

function TTreeFileSystem.DoOpenRead(const APath: string): TStream;
begin
  var LNode: TNode;
  var LContent: IFileContent;
  BeginRead;
  try
    LNode := Need(APath);
    if LNode.IsFolder then
    begin
      raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotAFile, [APath]));
    end;

    if LNode.Writing then
    begin
      raise EFileSystemError.Create(ffBusy, SRes(@SVfsBusy, [APath]));
    end;

    LContent := LNode.Content;
    { from here on nobody deletes the node }
    TInterlocked.Increment(LNode.Readers);
  finally
    EndRead;
  end;

  { outside the lock: unpacking takes its time }
  try
    var LInner := LContent.OpenRead;
    Result := TFileSystemStream.Create(LInner, Self as IFileSystem, False,
      procedure
      begin
        TInterlocked.Decrement(LNode.Readers);
      end);
  except
    TInterlocked.Decrement(LNode.Readers);
    raise;
  end;
end;

function TTreeFileSystem.Writer(ANode: TNode; AMode: TVirtualOpenMode): TStream;
begin
  { what an archive has is copied into the memory when it is edited; it stays as it was until then }
  var LPaged: TPagedContent;
  if (AMode in [vomEdit, vomAppend]) and (ANode.Content <> nil) then
  begin
    if (ANode.Content as TObject) is TPagedContent then
    begin
      LPaged := TPagedContent(ANode.Content as TObject);
    end
    else
    begin
      LPaged := TPagedContent.Create;
      var LKeep: IFileContent := LPaged;
      var LSource := ANode.Content.OpenRead;
      try
        var LTarget := LPaged.OpenRead;
        try
          LTarget.CopyFrom(LSource, 0);
        finally
          LTarget.Free;
        end;
      finally
        LSource.Free;
      end;

      ANode.Content := LKeep;
    end;
  end
  else
  begin
    LPaged := TPagedContent.Create;
    ANode.Content := LPaged;
  end;

  ANode.Entry := -1;
  ANode.Modified := NowUTC;
  ANode.Writing := True;
  Changed;
  var LInner := LPaged.OpenRead;
  if AMode = vomAppend then
  begin
    LInner.Position := LPaged.Size;
  end;

  Result := TFileSystemStream.Create(LInner, Self as IFileSystem, True,
    procedure
    begin
      BeginWrite;
      try
        ANode.Writing := False;
        ANode.Modified := NowUTC;
      finally
        EndWrite;
      end;
    end);
end;

function TTreeFileSystem.DoOpenWrite(const APath: string; AMode: TVirtualOpenMode): TStream;
begin
  BeginWrite;
  try
    var LNode := Find(APath);
    if LNode <> nil then
    begin
      if LNode.IsFolder then
      begin
        raise EFileSystemError.Create(ffExists, SRes(@SVfsNotAFile, [APath]));
      end;

      if AMode = vomCreateNew then
      begin
        raise EFileSystemError.Create(ffExists, SRes(@SVfsExists, [APath]));
      end;

      if LNode.IsBusy then
      begin
        raise EFileSystemError.Create(ffBusy, SRes(@SVfsBusy, [APath]));
      end;
    end
    else
    begin
      var LParent := TVirtualPath.ParentOf(APath);
      var LFolder := Need(LParent);
      if AMode = vomEdit then
      begin
        raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [APath]));
      end;

      if not LFolder.IsFolder then
      begin
        raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotAFolder, [LParent]));
      end;

      LNode := AddNode(LFolder, TVirtualPath.NameOf(APath), False);
      LFolder.Modified := NowUTC;
    end;

    Result := Writer(LNode, AMode);
  finally
    EndWrite;
  end;
end;

procedure TTreeFileSystem.DoCreateFolder(const APath: string);
begin
  BeginWrite;
  try
    if Find(APath) <> nil then
    begin
      { another thread was faster }
      Exit;
    end;

    var LParent := Need(TVirtualPath.ParentOf(APath));
    if not LParent.IsFolder then
    begin
      raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotAFolder, [TVirtualPath.ParentOf(APath)]));
    end;

    AddNode(LParent, TVirtualPath.NameOf(APath), True).Modified := NowUTC;
    LParent.Modified := NowUTC;
    Changed;
  finally
    EndWrite;
  end;
end;

procedure TTreeFileSystem.DoDelete(const APath: string; ARecursive: Boolean);
begin
  BeginWrite;
  try
    var LNode := Need(APath);
    if LNode.IsBusy then
    begin
      raise EFileSystemError.Create(ffBusy, SRes(@SVfsBusy, [APath]));
    end;

    if LNode.IsFolder and not ARecursive and (LNode.Children.Count > 0) then
    begin
      raise EFileSystemError.Create(ffExists, SRes(@SVfsNotEmpty, [APath]));
    end;

    var LParent := LNode.Parent;
    LParent.Children.Remove(TVirtualPath.Key(LNode.Name));
    LParent.Modified := NowUTC;
    { it was only there by the files in it; now that somebody took them away it stays }
    LParent.Implied := False;
    Changed;
  finally
    EndWrite;
  end;
end;

procedure TTreeFileSystem.DoRename(const APath, ANewPath: string; AReplace: Boolean);
begin
  BeginWrite;
  try
    var LNode := Need(APath);
    var LTarget := Find(ANewPath);
    var LParent := Need(TVirtualPath.ParentOf(ANewPath));
    if LNode.IsBusy or ((LTarget <> nil) and LTarget.IsBusy) then
    begin
      raise EFileSystemError.Create(ffBusy, SRes(@SVfsBusy, [APath]));
    end;

    if (LTarget <> nil) and (LTarget <> LNode) then
    begin
      if not AReplace or LTarget.IsFolder then
      begin
        raise EFileSystemError.Create(ffExists, SRes(@SVfsExists, [ANewPath]));
      end;

      LTarget.Parent.Children.Remove(TVirtualPath.Key(LTarget.Name));
    end;

    var LOld := LNode.Parent;
    LOld.Children.ExtractPair(TVirtualPath.Key(LNode.Name));
    LNode.Name := TVirtualPath.NameOf(ANewPath);
    LNode.Parent := LParent;
    LParent.Children.Add(TVirtualPath.Key(LNode.Name), LNode);
    LOld.Modified := NowUTC;
    LOld.Implied := False;
    LParent.Modified := NowUTC;
    Changed;
  finally
    EndWrite;
  end;
end;

procedure TTreeFileSystem.DoSetModified(const APath: string; AModifiedUtc: TDateTime);
begin
  BeginWrite;
  try
    var LNode := Need(APath);
    if LNode.IsFolder then
    begin
      LNode.Implied := False;
    end
    else if LNode.Writing then
    begin
      raise EFileSystemError.Create(ffBusy, SRes(@SVfsBusy, [APath]));
    end;

    LNode.Modified := AModifiedUtc;
    Changed;
  finally
    EndWrite;
  end;
end;
{$ENDREGION}

{$REGION 'TVirtualFiles'}
class procedure TVirtualFiles.SortByName(var AItems: TArray<TVirtualFileInfo>);
begin
  if Length(AItems) < 2 then
  begin
    Exit;
  end;

  { the keys are made once, not at every comparison }
  var LKeys: TArray<TPair<string, Integer>> := nil;
  SetLength(LKeys, Length(AItems));
  for var I := 0 to High(AItems) do
  begin
    LKeys[I] := TPair<string, Integer>.Create(TVirtualPath.Key(AItems[I].Name), I);
  end;

  TArray.Sort<TPair<string, Integer>>(LKeys, TComparer<TPair<string, Integer>>.Construct(
    function(const ALeft, ARight: TPair<string, Integer>): Integer
    begin
      Result := CompareStr(ALeft.Key, ARight.Key);
    end));

  var LSorted: TArray<TVirtualFileInfo> := nil;
  SetLength(LSorted, Length(AItems));
  for var I := 0 to High(AItems) do
  begin
    LSorted[I] := AItems[LKeys[I].Value];
  end;

  AItems := LSorted;
end;

class procedure TVirtualFiles.Copy(const AFrom: IFileSystem; const APath: string; const ATo: IFileSystem;
  const ANewPath: string);

  procedure CopyFile(const AInfo: TVirtualFileInfo; const ATarget: string);
  begin
    var LSource := AFrom.OpenRead(AInfo.Path);
    try
      var LTarget := ATo.OpenWrite(ATarget, vomReplace);
      try
        LTarget.CopyFrom(LSource, 0);
      finally
        LTarget.Free;
      end;
    finally
      LSource.Free;
    end;

    if AInfo.Modified > 0 then
    begin
      ATo.SetModified(ATarget, AInfo.Modified);
    end;
  end;

begin
  var LInfo := AFrom.Info(APath);
  var LNew := TVirtualPath.Normalize(ANewPath);
  if not LInfo.IsFolder then
  begin
    CopyFile(LInfo, LNew);
    Exit;
  end;

  if (AFrom = ATo) and TVirtualPath.IsWithin(LNew, LInfo.Path) then
  begin
    raise EFileSystemError.Create(ffName, SRes(@SVfsIntoItself, [LNew]));
  end;

  ATo.CreateFolder(LNew);
  var LSkip := Length(LInfo.Path);
  if LInfo.Path = TVirtualPath.Root then
  begin
    LSkip := 0;
  end;

  var LItems := AFrom.ListAll(LInfo.Path);
  for var LItem in LItems do
  begin
    var LTarget := TVirtualPath.Normalize(LNew + System.Copy(LItem.Path, LSkip + 1, MaxInt));
    if LItem.IsFolder then
    begin
      ATo.CreateFolder(LTarget);
    end
    else
    begin
      CopyFile(LItem, LTarget);
    end;
  end;

  { the folders' times last: writing into them changed them }
  for var I := High(LItems) downto 0 do
  begin
    if LItems[I].IsFolder and (LItems[I].Modified > 0) then
    begin
      ATo.SetModified(TVirtualPath.Normalize(LNew + System.Copy(LItems[I].Path, LSkip + 1, MaxInt)),
        LItems[I].Modified);
    end;
  end;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  VfsResStrings: array[0..15] of TResStringItem;

initialization
  VfsResStrings[0].Res := @SVfsNotFound; VfsResStrings[0].Name := 'SVfsNotFound';
  VfsResStrings[1].Res := @SVfsExists; VfsResStrings[1].Name := 'SVfsExists';
  VfsResStrings[2].Res := @SVfsNotEmpty; VfsResStrings[2].Name := 'SVfsNotEmpty';
  VfsResStrings[3].Res := @SVfsNotAFile; VfsResStrings[3].Name := 'SVfsNotAFile';
  VfsResStrings[4].Res := @SVfsNotAFolder; VfsResStrings[4].Name := 'SVfsNotAFolder';
  VfsResStrings[5].Res := @SVfsReadOnly; VfsResStrings[5].Name := 'SVfsReadOnly';
  VfsResStrings[6].Res := @SVfsBusy; VfsResStrings[6].Name := 'SVfsBusy';
  VfsResStrings[7].Res := @SVfsRoot; VfsResStrings[7].Name := 'SVfsRoot';
  VfsResStrings[8].Res := @SVfsIntoItself; VfsResStrings[8].Name := 'SVfsIntoItself';
  VfsResStrings[9].Res := @SVfsBadName; VfsResStrings[9].Name := 'SVfsBadName';
  VfsResStrings[10].Res := @SVfsNameLeavesRoot; VfsResStrings[10].Name := 'SVfsNameLeavesRoot';
  VfsResStrings[11].Res := @SVfsNameCharacter; VfsResStrings[11].Name := 'SVfsNameCharacter';
  VfsResStrings[12].Res := @SVfsNameReserved; VfsResStrings[12].Name := 'SVfsNameReserved';
  VfsResStrings[13].Res := @SVfsNameEnd; VfsResStrings[13].Name := 'SVfsNameEnd';
  VfsResStrings[14].Res := @SVfsNameLength; VfsResStrings[14].Name := 'SVfsNameLength';
  VfsResStrings[15].Res := @SVfsStreamReadOnly; VfsResStrings[15].Name := 'SVfsStreamReadOnly';
  RegisterLangStrings('System.VirtualFiles', VfsResStrings);

finalization
  UnregisterLangStrings(VfsResStrings);

end.
