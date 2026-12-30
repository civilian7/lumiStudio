/// <summary>
///   A ZIP archive as a file system (System.VirtualFiles): its files are opened, changed, renamed and deleted like those
///   of a folder, and <c>Commit</c> writes the archive anew in one step.
/// </summary>
/// <remarks>
///   <para>Reading: a stored file is read where it lies, only the bytes asked for. A small deflated one is unpacked whole
///     when it is opened and kept for a while; of a large one the way is remembered while it is read, so that a jump back
///     or forth unpacks a few megabytes at most once it has been passed. A file's checksum is compared whenever it was
///     read from its start to its end.</para>
///   <para>Writing: what is written is kept in the memory, never in a file, until Commit. Commit writes a new archive
///     beside the old one, reads its directory back, and puts it in the old one's place in one step: whatever happens
///     meanwhile, there is a whole archive. What was not changed is copied as it is, not packed again. If another program
///     changed the archive meanwhile, Commit raises ffConflict and changes nothing. Without Commit nothing changes.</para>
///   <para>Entries that cannot be shown (a name that leaves the root, two of one name) are in <c>Refused</c>; Commit keeps
///     them.</para>
///   <para>The reading and writing of the format is behind <c>TZipEngine</c>. The one here stands on System.Zip and
///     System.ZLib: no ZIP64 (4 GB and more, 65535 files and more), no encryption, stored and deflate only. Another engine
///     is put in with <c>TZipFileSystem.DefaultEngine</c>.</para>
/// </remarks>
unit System.VirtualFiles.Zip;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  System.VirtualFiles;
{$ENDREGION}

type
  /// <summary>Bytes that lie somewhere, read by any number of threads at once.</summary>
  IByteSource = interface
    ['{A9C1C2E0-6B8E-4B7E-9E55-6A0F7D4B2C11}']
    function Size: Int64;
    /// <summary>The bytes read; fewer than asked for only at the end.</summary>
    function ReadAt(APosition: Int64; ABuffer: PByte; ACount: Integer): Integer;
  end;

  /// <summary>An entry of a ZIP archive as an engine gives it.</summary>
  TZipEntryInfo = record
    /// <summary>As the archive has it, a folder's without the '/' at its end.</summary>
    Name: string;
    IsFolder: Boolean;
    Size: Int64;
    PackedSize: Int64;
    /// <summary>UTC; 0: not known.</summary>
    Modified: TDateTime;
    IsEncrypted: Boolean;
    SeekCost: TSeekCost;
  end;

  /// <summary>An open archive. Every method may be called by several threads.</summary>
  IZipReader = interface
    ['{6E2B0C6F-3C5B-4B0C-8C0E-0B6D3C1F5A22}']
    function Count: Integer;
    function Entry(AIndex: Integer): TZipEntryInfo;
    /// <summary>A file's contents, read from any place; the caller frees the stream.</summary>
    function OpenEntry(AIndex: Integer): TStream;
    /// <summary>The archive's comment, as its bytes are.</summary>
    function Comment: TBytes;
  end;

  /// <summary>A new archive that is being written, entry after entry.</summary>
  IZipWriter = interface
    ['{F2C9D9E4-0F0A-4C43-9B14-7F1E6B1D7C33}']
    /// <summary>An entry of another archive (of the same engine) as it is packed there, under this name and time.</summary>
    procedure CopyEntry(const AFrom: IZipReader; AIndex: Integer; const AName: string; AModified: TDateTime);
    /// <summary>Packs what the stream has, from its start.</summary>
    procedure AddFile(const AName: string; AModified: TDateTime; AContent: TStream);
    procedure AddFolder(const AName: string; AModified: TDateTime);
    /// <summary>Writes the directory; nothing can be added after it.</summary>
    procedure Finish(const AComment: TBytes);
  end;

  /// <summary>What reads and writes the ZIP format for the file system.</summary>
  TZipEngine = class abstract
  public
    /// <summary>APassword is '' for none.</summary>
    class function OpenArchive(const ASource: IByteSource; const APassword: string): IZipReader; virtual; abstract;
    /// <summary>ATarget can be read and written at any place; it is written from its start and stays the caller's.</summary>
    class function CreateArchive(ATarget: TStream; const APassword: string): IZipWriter; virtual; abstract;
  end;
  TZipEngineClass = class of TZipEngine;

  /// <summary>The engine that is here without any other: System.Zip's directory and System.ZLib.</summary>
  TBasicZipEngine = class(TZipEngine)
  public
    class function OpenArchive(const ASource: IByteSource; const APassword: string): IZipReader; override;
    class function CreateArchive(ATarget: TStream; const APassword: string): IZipWriter; override;
  end;

  TZipFileOption = (
    /// <summary>Nothing is written.</summary>
    zfoReadOnly,
    /// <summary>An archive that is not there is begun; the first Commit makes the file.</summary>
    zfoCreate
  );
  TZipFileOptions = set of TZipFileOption;

  { where the archive's file is: on the disk, or in another file system }
  TZipHome = class abstract
  public
    { nil: it is not there }
    function Open: IByteSource; virtual; abstract;
    { something that is another one when another program wrote the archive; '' when it is not there }
    function Stamp: string; virtual; abstract;
    { a new file beside it }
    function BeginWrite: TStream; virtual; abstract;
    { closes the new file and puts it in the archive's place }
    procedure Replace; virtual; abstract;
    { throws the new file away; does nothing after Replace }
    procedure Abandon; virtual; abstract;
    { the archive cannot be replaced while it is being read }
    function NeedsQuiet: Boolean; virtual; abstract;
  end;

  /// <summary>A ZIP archive, read and written.</summary>
  TZipFileSystem = class(TTreeFileSystem)
  public
    class var
      /// <summary>The engine of the file systems made from now on.</summary>
      DefaultEngine: TZipEngineClass;
  strict private
    FEngine: TZipEngineClass;
    FHome: TZipHome;
    FOptions: TZipFileOptions;
    FPassword: string;
    FReader: IZipReader;
    FStamp: string;
    { the entries that are not shown, with the entry of the one shown instead (-1: none), and why, in the same order }
    FHidden: TList<TPair<Integer, Integer>>;
    FRefused: TList<TRefusedEntry>;
    procedure Hide(AEntry, AShown: Integer; const AReason: string);
    procedure Start(AHome: TZipHome; AOptions: TZipFileOptions; const APassword: string; const AShown: string);
    procedure Load;
    { AHidden: FHidden as it is in the new archive, AStay: those of FHidden that are in it }
    procedure WriteAll(const AWriter: IZipWriter; ANodes: TList<TTreeFileSystem.TNode>;
      AHidden: TList<TPair<Integer, Integer>>; AStay: TList<Integer>; out ACount: Integer);
    function GetRefused: TArray<TRefusedEntry>;
  protected
    function GetReadOnly: Boolean; override;
    function GetHasChanges: Boolean; override;
    { the new archive is whole and closed, the old one still in its place (for tests: a crash here) }
    procedure BeforeReplace; virtual;
  public
    /// <summary>
    ///   An archive on the disk. ffNotFound when it is not there (and zfoCreate is not given), ffDamaged when it is no ZIP
    ///   archive or a broken one.
    /// </summary>
    constructor Create(const AFileName: string; AOptions: TZipFileOptions = []; const APassword: string = ''); overload;
    /// <summary>An archive that lies in another file system, also in another archive. Its Commit writes into that one, which
    /// has a Commit of its own.</summary>
    constructor Create(const AOuter: IFileSystem; const APath: string; AOptions: TZipFileOptions = [];
      const APassword: string = ''); overload;
    destructor Destroy; override;

    procedure Commit; override;
    procedure Rollback; override;

    /// <summary>The entries that are not shown, and why.</summary>
    property Refused: TArray<TRefusedEntry> read GetRefused;
  end;

  /// <summary>A file of the disk as a byte source; others may replace it meanwhile, this one keeps the old bytes.</summary>
  TFileByteSource = class(TInterfacedObject, IByteSource)
  strict private
    FHandle: THandle;
    FSize: Int64;
  public
    constructor Create(const AFileName: string);
    destructor Destroy; override;
    function Size: Int64;
    function ReadAt(APosition: Int64; ABuffer: PByte; ACount: Integer): Integer;
  end;

  /// <summary>A stream as a byte source: one reads after the other.</summary>
  TStreamByteSource = class(TInterfacedObject, IByteSource)
  strict private
    FLock: TCriticalSection;
    FStream: TStream;
    FOwns: Boolean;
    FSize: Int64;
  public
    constructor Create(AStream: TStream; AOwns: Boolean);
    destructor Destroy; override;
    function Size: Int64;
    function ReadAt(APosition: Int64; ABuffer: PByte; ACount: Integer): Integer;
    { lets go of the stream, and takes another one of the same bytes }
    procedure Exchange(AStream: TStream);
  end;

  /// <summary>A part of a byte source as a stream; reads only.</summary>
  TSourceStream = class(TStream)
  strict private
    FSource: IByteSource;
    FStart: Int64;
    FSize: Int64;
    FPosition: Int64;
  public
    constructor Create(const ASource: IByteSource; AStart, ASize: Int64);
    function Read(var Buffer; Count: Longint): Longint; override;
    function Write(const Buffer; Count: Longint): Longint; override;
    function Seek(const Offset: Int64; Origin: TSeekOrigin): Int64; override;
  end;

resourcestring
  SVfsZipDamaged = 'ZIP 파일이 아니거나 손상되었습니다: %s';
  SVfsZipEntryDamaged = '압축 파일 안의 파일이 손상되었습니다: %s';
  SVfsZipMethod = '지원하지 않는 압축 방식입니다(%d): %s';
  SVfsZipLocked = '암호로 잠긴 파일입니다: %s';
  SVfsZipNoPassword = '이 ZIP 엔진은 암호를 지원하지 않습니다';
  SVfsZipTooLarge = 'ZIP64가 필요한 크기는 지원하지 않습니다: %s';
  SVfsZipConflict = '다른 프로그램이 압축 파일을 바꾸었습니다: %s';
  SVfsZipCheckFailed = '새로 쓴 압축 파일이 올바르지 않아 원본을 그대로 두었습니다';

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.Generics.Defaults,
  System.AtomicFile,
  System.Internal.OsApi,
  System.Lang,
  System.Zip,
  System.ZLib;
{$ENDREGION}

const
  SIG_LOCAL = $04034B50;
  SIG_CENTRAL = $02014B50;
  SIG_END = $06054B50;
  SIG_DESCRIPTOR = $08074B50;
  LOCAL_SIZE = 30;
  END_SIZE = 22;
  FLAG_ENCRYPTED = $0001;
  FLAG_DESCRIPTOR = $0008;
  FLAG_UTF8 = $0800;
  METHOD_STORED = 0;
  METHOD_DEFLATE = 8;
  EXTRA_NTFS = $000A;
  EXTRA_UNIX_TIME = $5455;
  EXTRA_UNICODE_PATH = $7075;
  ATTRIBUTE_FOLDER = $10;
  ATTRIBUTE_ARCHIVE = $20;
  MAX_ZIP32 = $FFFFFFFE;
  COPY_SIZE = 1 shl 20;

  { deflate looks back this far }
  WINDOW_SIZE = 1 shl 15;
  INPUT_SIZE = 1 shl 16;
  { files up to this size are unpacked whole when they are opened }
  WHOLE_SIZE = 1 shl 20;
  { and kept, up to this much together }
  CACHE_SIZE = 32 shl 20;
  { the places from which a large file can be unpacked: this far apart, at most so many of one file }
  PLACE_DISTANCE = 1 shl 20;
  MAX_PLACES = 128;
  { of all files of an archive together: 64 MB }
  MAX_ALL_PLACES = 2048;

type
  { a place in a deflated file from which it can be unpacked: between two blocks }
  TInflatePlace = record
    Output: Int64;
    Input: Int64;
    { of the byte before Input, that belong to the next block }
    Bits: Integer;
    { the 32 KB unpacked before }
    Window: TBytes;
  end;

  { the places of one file, shared by its streams }
  IInflatePlaces = interface
    function Before(AOutput: Int64; out APlace: TInflatePlace): Boolean;
    { is a place wanted here }
    function Wants(AOutput: Int64): Boolean;
    procedure Add(const APlace: TInflatePlace);
  end;

  TInflatePlaces = class(TInterfacedObject, IInflatePlaces)
  strict private
    FLock: TCriticalSection;
    FDistance: Int64;
    FPlaces: TList<TInflatePlace>;
    FLast: Int64;
    FAllCount: PInteger;
  public
    constructor Create(ASize: Int64; AAllCount: PInteger);
    destructor Destroy; override;
    function Before(AOutput: Int64; out APlace: TInflatePlace): Boolean;
    function Wants(AOutput: Int64): Boolean;
    procedure Add(const APlace: TInflatePlace);
  end;

  { a stored entry }
  TStoredStream = class(TSourceStream)
  strict private
    FName: string;
    FExpected: UInt32;
    FCrc: UInt32;
    FChecked: Int64;
    FEnd: Int64;
  public
    constructor Create(const ASource: IByteSource; AStart, ASize: Int64; AExpected: UInt32; const AName: string);
    function Read(var Buffer; Count: Longint): Longint; override;
  end;

  { a deflated entry, unpacked as far as it is read. The last 32 KB are always at hand; what is before them is unpacked
    again from the nearest place }
  TInflateStream = class(TStream)
  strict private
    FSource: IByteSource;
    FPlaces: IInflatePlaces;
    FKeep: IInterface;
    FName: string;
    FStart, FPackedSize, FSize: Int64;
    FExpected: UInt32;
    FStream: z_stream;
    FReady: Boolean;
    FInput: TBytes;
    { of the packed data: what has been read into FInput }
    FInputRead: Int64;
    FRing: TBytes;
    FUnpacked: Int64;
    { from here on the ring has it }
    FRingStart: Int64;
    FPosition: Int64;
    FCrc: UInt32;
    { the checksum goes from the start as far as this }
    FChecked: Int64;
    FBroken: Boolean;
    procedure Fail;
    procedure Approach(APosition: Int64);
    procedure Step;
    procedure Remember;
  public
    constructor Create(const ASource: IByteSource; AStart, APackedSize, ASize: Int64; AExpected: UInt32;
      const APlaces: IInflatePlaces; const AKeep: IInterface; const AName: string);
    destructor Destroy; override;
    function Read(var Buffer; Count: Longint): Longint; override;
    function Write(const Buffer; Count: Longint): Longint; override;
    function Seek(const Offset: Int64; Origin: TSeekOrigin): Int64; override;
  end;

  TBasicZipReader = class(TInterfacedObject, IZipReader)
  strict private
    FSource: IByteSource;
    FStart: Int64;
    FHeaders: TArray<TZipHeader>;
    FEntries: TArray<TZipEntryInfo>;
    FComment: TBytes;
    FLock: TCriticalSection;
    FCache: TDictionary<Integer, IFileContent>;
    { the one used last is the last one }
    FCacheOrder: TList<Integer>;
    FCacheSize: Int64;
    FPlaces: TDictionary<Integer, IInflatePlaces>;
    FPlaceCount: Integer;
    procedure ReadTail;
    function Cached(AIndex: Integer): IFileContent;
    procedure Keep(AIndex: Integer; const AContent: IFileContent);
    function PlacesOf(AIndex: Integer): IInflatePlaces;
  public
    constructor Create(const ASource: IByteSource);
    destructor Destroy; override;
    function Count: Integer;
    function Entry(AIndex: Integer): TZipEntryInfo;
    function OpenEntry(AIndex: Integer): TStream;
    function Comment: TBytes;
    { where the packed data starts, looked up and checked in the local header; ALocalExtra is its extra field }
    function DataStart(AIndex: Integer; out ALocalExtra: TBytes): Int64;
    property Headers: TArray<TZipHeader> read FHeaders;
    property Source: IByteSource read FSource;
  end;

  TBasicZipWriter = class(TInterfacedObject, IZipWriter)
  strict private
    FTarget: TStream;
    FHeaders: TList<TZipHeader>;
    procedure WriteLocal(const AHeader: TZipHeader; const AExtra: TBytes);
    procedure Pack(var AHeader: TZipHeader; AContent: TStream);
    procedure Store(var AHeader: TZipHeader; AContent: TStream);
    procedure CheckRoom(const AName: string; ASize: Int64);
  public
    constructor Create(ATarget: TStream);
    destructor Destroy; override;
    procedure CopyEntry(const AFrom: IZipReader; AIndex: Integer; const AName: string; AModified: TDateTime);
    procedure AddFile(const AName: string; AModified: TDateTime; AContent: TStream);
    procedure AddFolder(const AName: string; AModified: TDateTime);
    procedure Finish(const AComment: TBytes);
  end;

  { an entry in the tree }
  TZipContent = class(TInterfacedObject, IFileContent)
  strict private
    FReader: IZipReader;
    FIndex: Integer;
    FInfo: TZipEntryInfo;
  public
    constructor Create(const AReader: IZipReader; AIndex: Integer);
    function Size: Int64;
    function SeekCost: TSeekCost;
    function IsEncrypted: Boolean;
    function OpenRead: TStream;
  end;

  TDiskHome = class(TZipHome)
  strict private
    FFileName: string;
    FTemp: string;
    FTarget: TFileStream;
  public
    constructor Create(const AFileName: string);
    function Open: IByteSource; override;
    function Stamp: string; override;
    function BeginWrite: TStream; override;
    procedure Replace; override;
    procedure Abandon; override;
    function NeedsQuiet: Boolean; override;
  end;

  TInnerHome = class(TZipHome)
  strict private
    FOuter: IFileSystem;
    FPath: string;
    FSource: TStreamByteSource;
    FKeep: IByteSource;
    FTarget: TStream;
  public
    constructor Create(const AOuter: IFileSystem; const APath: string);
    function Open: IByteSource; override;
    function Stamp: string; override;
    function BeginWrite: TStream; override;
    procedure Replace; override;
    procedure Abandon; override;
    function NeedsQuiet: Boolean; override;
  end;

{$REGION 'bytes'}
function GetU16(const ABuffer: TBytes; AOffset: Integer): UInt16; inline;
begin
  Result := UInt16(ABuffer[AOffset]) or (UInt16(ABuffer[AOffset + 1]) shl 8);
end;

function GetU32(const ABuffer: TBytes; AOffset: Integer): UInt32; inline;
begin
  Result := GetU16(ABuffer, AOffset) or (UInt32(GetU16(ABuffer, AOffset + 2)) shl 16);
end;

{ x86-64 is little-endian, the byte order of the ZIP format }
procedure PutU16(AStream: TStream; AValue: UInt16); inline;
begin
  AStream.WriteBuffer(AValue, SizeOf(AValue));
end;

procedure PutU32(AStream: TStream; AValue: UInt32); inline;
begin
  AStream.WriteBuffer(AValue, SizeOf(AValue));
end;

procedure PutBytes(AStream: TStream; const ABytes: TBytes);
begin
  if Length(ABytes) > 0 then
  begin
    AStream.WriteBuffer(ABytes[0], Length(ABytes));
  end;
end;

procedure PutRaw(AStream: TStream; const AText: RawByteString);
begin
  if AText <> '' then
  begin
    AStream.WriteBuffer(Pointer(AText)^, Length(AText));
  end;
end;

procedure ReadExactly(const ASource: IByteSource; APosition: Int64; ABuffer: PByte; ACount: Integer);
begin
  if ASource.ReadAt(APosition, ABuffer, ACount) <> ACount then
  begin
    raise EFileSystemError.Create(ffDamaged, SRes(@SVfsZipDamaged, ['']));
  end;
end;
{$ENDREGION}

{$REGION 'names, times and extra fields'}
function IsAscii(const AText: RawByteString): Boolean;
begin
  for var I := 1 to Length(AText) do
  begin
    if Ord(AText[I]) >= 128 then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;

function RawBytes(const AText: RawByteString): TBytes;
begin
  Result := nil;
  SetLength(Result, Length(AText));
  if AText <> '' then
  begin
    Move(Pointer(AText)^, Result[0], Length(AText));
  end;
end;

function IsUtf8(const ABytes: TBytes): Boolean;
begin
  var LMore := 0;
  var LLow := $80;
  var LHigh := $BF;
  for var LByte in ABytes do
  begin
    if LMore > 0 then
    begin
      if (LByte < LLow) or (LByte > LHigh) then
      begin
        Exit(False);
      end;

      LLow := $80;
      LHigh := $BF;
      Dec(LMore);
      Continue;
    end;

    case LByte of
      $00..$7F: ;
      $C2..$DF: LMore := 1;
      $E0..$EF:
        begin
          LMore := 2;
          if LByte = $E0 then
          begin
            LLow := $A0;
          end
          else if LByte = $ED then
          begin
            LHigh := $9F;
          end;
        end;
      $F0..$F4:
        begin
          LMore := 3;
          if LByte = $F0 then
          begin
            LLow := $90;
          end
          else if LByte = $F4 then
          begin
            LHigh := $8F;
          end;
        end;
    else
      Exit(False);
    end;
  end;

  Result := LMore = 0;
end;

{ UTF-8 where the flag says so or the bytes are; else the system's code page, as the older Korean programs wrote it }
function DecodeName(const AHeader: TZipHeader): string;
begin
  if IsAscii(AHeader.FileName) then
  begin
    Exit(string(AHeader.FileName));
  end;

  var LBytes := RawBytes(AHeader.FileName);
  if ((AHeader.Flag and FLAG_UTF8) <> 0) or IsUtf8(LBytes) then
  begin
    Result := TEncoding.UTF8.GetString(LBytes);
  end
  else
  begin
    Result := TEncoding.ANSI.GetString(LBytes);
  end;
end;

{ goes over the fields; AKeep decides which stay }
function FilterExtra(const AExtra: TBytes; const ADrop: array of Word): TBytes;
begin
  Result := nil;
  var LOffset := 0;
  while LOffset + 4 <= Length(AExtra) do
  begin
    var LId := GetU16(AExtra, LOffset);
    var LSize := 4 + GetU16(AExtra, LOffset + 2);
    if LOffset + LSize > Length(AExtra) then
    begin
      Break;
    end;

    var LStays := True;
    for var LDrop in ADrop do
    begin
      LStays := LStays and (LDrop <> LId);
    end;

    if LStays then
    begin
      Result := Result + Copy(AExtra, LOffset, LSize);
    end;

    Inc(LOffset, LSize);
  end;
end;

{ where a field's data starts, -1: there is none }
function FindExtra(const AExtra: TBytes; AId: Word; out ASize: Integer): Integer;
begin
  ASize := 0;
  var LOffset := 0;
  while LOffset + 4 <= Length(AExtra) do
  begin
    var LSize := GetU16(AExtra, LOffset + 2);
    if LOffset + 4 + LSize > Length(AExtra) then
    begin
      Break;
    end;

    if GetU16(AExtra, LOffset) = AId then
    begin
      ASize := LSize;
      Exit(LOffset + 4);
    end;

    Inc(LOffset, 4 + LSize);
  end;

  Result := -1;
end;

const
  { 1601-01-01 as a TDateTime, and the 100 ns of a millisecond }
  FILETIME_START = -109205.0;
  TICKS_PER_MS = 10000;

function TimeToTicks(ATime: TDateTime): Int64;
begin
  Result := Round((ATime - FILETIME_START) * MSecsPerDay) * TICKS_PER_MS;
end;

{ the exact time of NTFS's field, then Unix's in seconds, then DOS's, local and in steps of two seconds }
function ModifiedOf(const AHeader: TZipHeader): TDateTime;
begin
  var LSize: Integer;
  var LAt := FindExtra(AHeader.ExtraField, EXTRA_NTFS, LSize);
  if (LAt >= 0) and (LSize >= 32) and (GetU16(AHeader.ExtraField, LAt + 4) = 1) and
    (GetU16(AHeader.ExtraField, LAt + 6) >= 24) then
  begin
    var LTicks := Int64(GetU32(AHeader.ExtraField, LAt + 8)) or (Int64(GetU32(AHeader.ExtraField, LAt + 12)) shl 32);
    { from 1980 to 9999; what is outside is no time }
    if (LTicks > 119600064000000000) and (LTicks < 2650467744000000000) then
    begin
      Exit(FILETIME_START + (LTicks div TICKS_PER_MS) / MSecsPerDay);
    end;
  end;

  LAt := FindExtra(AHeader.ExtraField, EXTRA_UNIX_TIME, LSize);
  if (LAt >= 0) and (LSize >= 5) and ((AHeader.ExtraField[LAt] and 1) <> 0) then
  begin
    Exit(UnixDateDelta + Int64(Int32(GetU32(AHeader.ExtraField, LAt + 1))) / SecsPerDay);
  end;

  var LDate := AHeader.ModifiedDateTime shr 16;
  var LTime := AHeader.ModifiedDateTime and $FFFF;
  var LLocal: TDateTime;
  if not TryEncodeDateTime(1980 + (LDate shr 9), (LDate shr 5) and 15, LDate and 31, LTime shr 11, (LTime shr 5) and 63,
    (LTime and 31) * 2, 0, LLocal) then
  begin
    Exit(0);
  end;

  try
    Result := TTimeZone.Local.ToUniversalTime(LLocal);
  except
    { an hour that was left out in spring }
    on EDateTimeException do
      Result := LLocal;
  end;
end;

procedure SetModified(var AHeader: TZipHeader; AModified: TDateTime);
begin
  AHeader.ExtraField := FilterExtra(AHeader.ExtraField, [EXTRA_NTFS, EXTRA_UNIX_TIME]);
  { 1980-01-01, the first DOS knows }
  AHeader.ModifiedDateTime := (1 shl 21) or (1 shl 16);
  if AModified <= 0 then
  begin
    Exit;
  end;

  var LYear, LMonth, LDay, LHour, LMinute, LSecond, LMilli: Word;
  DecodeDateTime(TTimeZone.Local.ToLocalTime(AModified), LYear, LMonth, LDay, LHour, LMinute, LSecond, LMilli);
  if (LYear >= 1980) and (LYear <= 2107) then
  begin
    AHeader.ModifiedDateTime := (UInt32(((LYear - 1980) shl 9) or (LMonth shl 5) or LDay) shl 16) or
      UInt32((LHour shl 11) or (LMinute shl 5) or (LSecond div 2));
  end;

  { the time exactly: written, read and made alike }
  var LField: TBytes := [Lo(EXTRA_NTFS), Hi(EXTRA_NTFS), 32, 0, 0, 0, 0, 0, 1, 0, 24, 0];
  SetLength(LField, 36);
  for var I := 0 to 2 do
  begin
    PInt64(@LField[12 + I * 8])^ := TimeToTicks(AModified);
  end;

  AHeader.ExtraField := AHeader.ExtraField + LField;
end;

procedure SetName(var AHeader: TZipHeader; const AName: string);
begin
  AHeader.FileName := UTF8Encode(AName);
  SetCodePage(AHeader.FileName, CP_UTF8, False);
  AHeader.Flag := AHeader.Flag and not FLAG_UTF8;
  if not IsAscii(AHeader.FileName) then
  begin
    AHeader.Flag := AHeader.Flag or FLAG_UTF8;
  end;
end;
{$ENDREGION}

{$REGION 'byte sources'}
constructor TFileByteSource.Create(const AFileName: string);
begin
  inherited Create;
  var LError: Cardinal;
  FHandle := OsOpenShared(AFileName, LError);
  if FHandle = feInvalidHandle then
  begin
    var LFault := ffFailed;
    if OsIsBusyError(LError) then
    begin
      LFault := ffBusy;
    end;

    raise EFileSystemError.Create(LFault, AFileName + ': ' + SysErrorMessage(LError));
  end;

  FSize := FileSeek(FHandle, Int64(0), fsFromEnd);
end;

destructor TFileByteSource.Destroy;
begin
  if (FHandle <> 0) and (FHandle <> feInvalidHandle) then
  begin
    FileClose(FHandle);
  end;

  inherited;
end;

function TFileByteSource.Size: Int64;
begin
  Result := FSize;
end;

function TFileByteSource.ReadAt(APosition: Int64; ABuffer: PByte; ACount: Integer): Integer;
begin
  Result := 0;
  while Result < ACount do
  begin
    var LRead := OsReadAt(FHandle, APosition + Result, ABuffer + Result, ACount - Result);
    if LRead < 0 then
    begin
      raise EFileSystemError.Create(ffFailed, SysErrorMessage(GetLastOSError));
    end;

    if LRead = 0 then
    begin
      Break;
    end;

    Inc(Result, LRead);
  end;
end;

constructor TStreamByteSource.Create(AStream: TStream; AOwns: Boolean);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FStream := AStream;
  FOwns := AOwns;
  FSize := AStream.Size;
end;

destructor TStreamByteSource.Destroy;
begin
  if FOwns then
  begin
    FStream.Free;
  end;

  FLock.Free;
  inherited;
end;

procedure TStreamByteSource.Exchange(AStream: TStream);
begin
  FLock.Enter;
  try
    if FOwns then
    begin
      FStream.Free;
    end;

    FStream := AStream;
  finally
    FLock.Leave;
  end;
end;

function TStreamByteSource.Size: Int64;
begin
  Result := FSize;
end;

function TStreamByteSource.ReadAt(APosition: Int64; ABuffer: PByte; ACount: Integer): Integer;
begin
  Result := 0;
  FLock.Enter;
  try
    if (FStream = nil) or (APosition >= FSize) then
    begin
      Exit;
    end;

    FStream.Position := APosition;
    while Result < ACount do
    begin
      var LRead := FStream.Read(ABuffer[Result], ACount - Result);
      if LRead <= 0 then
      begin
        Break;
      end;

      Inc(Result, LRead);
    end;
  finally
    FLock.Leave;
  end;
end;

constructor TSourceStream.Create(const ASource: IByteSource; AStart, ASize: Int64);
begin
  inherited Create;
  FSource := ASource;
  FStart := AStart;
  FSize := ASize;
end;

function TSourceStream.Read(var Buffer; Count: Longint): Longint;
begin
  Result := 0;
  if (Count <= 0) or (FPosition >= FSize) then
  begin
    Exit;
  end;

  if Count > FSize - FPosition then
  begin
    Count := FSize - FPosition;
  end;

  Result := FSource.ReadAt(FStart + FPosition, @Buffer, Count);
  Inc(FPosition, Result);
end;

function TSourceStream.Write(const Buffer; Count: Longint): Longint;
begin
  raise EFileSystemError.Create(ffReadOnly, SRes(@SVfsStreamReadOnly));
end;

function PlaceIn(APosition, ASize, AOffset: Int64; AOrigin: TSeekOrigin): Int64;
begin
  case AOrigin of
    soBeginning: Result := AOffset;
    soCurrent: Result := APosition + AOffset;
  else
    Result := ASize + AOffset;
  end;

  if Result < 0 then
  begin
    Result := 0;
  end;
end;

function TSourceStream.Seek(const Offset: Int64; Origin: TSeekOrigin): Int64;
begin
  FPosition := PlaceIn(FPosition, FSize, Offset, Origin);
  Result := FPosition;
end;
{$ENDREGION}

{$REGION 'TStoredStream'}
constructor TStoredStream.Create(const ASource: IByteSource; AStart, ASize: Int64; AExpected: UInt32;
  const AName: string);
begin
  inherited Create(ASource, AStart, ASize);
  FEnd := ASize;
  FExpected := AExpected;
  FName := AName;
end;

function TStoredStream.Read(var Buffer; Count: Longint): Longint;
begin
  var LAt := Position;
  Result := inherited Read(Buffer, Count);
  if (LAt <> FChecked) or (Result <= 0) then
  begin
    Exit;
  end;

  FCrc := System.ZLib.crc32(FCrc, @Buffer, Result);
  Inc(FChecked, Result);
  if (FChecked = FEnd) and (FCrc <> FExpected) then
  begin
    raise EFileSystemError.Create(ffDamaged, SRes(@SVfsZipEntryDamaged, [FName]));
  end;
end;
{$ENDREGION}

{$REGION 'TInflatePlaces'}
constructor TInflatePlaces.Create(ASize: Int64; AAllCount: PInteger);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FPlaces := TList<TInflatePlace>.Create;
  FAllCount := AAllCount;
  FDistance := ASize div MAX_PLACES;
  if FDistance < PLACE_DISTANCE then
  begin
    FDistance := PLACE_DISTANCE;
  end;
end;

destructor TInflatePlaces.Destroy;
begin
  FPlaces.Free;
  FLock.Free;
  inherited;
end;

function TInflatePlaces.Before(AOutput: Int64; out APlace: TInflatePlace): Boolean;
begin
  Result := False;
  FLock.Enter;
  try
    var LLow := 0;
    var LHigh := FPlaces.Count - 1;
    while LLow <= LHigh do
    begin
      var LMiddle := (LLow + LHigh) div 2;
      if FPlaces[LMiddle].Output <= AOutput then
      begin
        LLow := LMiddle + 1;
      end
      else
      begin
        LHigh := LMiddle - 1;
      end;
    end;

    if LHigh >= 0 then
    begin
      APlace := FPlaces[LHigh];
      Result := True;
    end;
  finally
    FLock.Leave;
  end;
end;

function TInflatePlaces.Wants(AOutput: Int64): Boolean;
begin
  FLock.Enter;
  try
    Result := (AOutput >= FLast + FDistance) and (FAllCount^ < MAX_ALL_PLACES);
  finally
    FLock.Leave;
  end;
end;

procedure TInflatePlaces.Add(const APlace: TInflatePlace);
begin
  FLock.Enter;
  try
    { another stream of the file may have been here }
    if APlace.Output >= FLast + FDistance then
    begin
      FPlaces.Add(APlace);
      FLast := APlace.Output;
      TInterlocked.Increment(FAllCount^);
    end;
  finally
    FLock.Leave;
  end;
end;
{$ENDREGION}

{$REGION 'TInflateStream'}
constructor TInflateStream.Create(const ASource: IByteSource; AStart, APackedSize, ASize: Int64; AExpected: UInt32;
  const APlaces: IInflatePlaces; const AKeep: IInterface; const AName: string);
begin
  inherited Create;
  FSource := ASource;
  FStart := AStart;
  FPackedSize := APackedSize;
  FSize := ASize;
  FExpected := AExpected;
  FPlaces := APlaces;
  FKeep := AKeep;
  FName := AName;
  SetLength(FInput, INPUT_SIZE);
  SetLength(FRing, WINDOW_SIZE);
  if inflateInit2(FStream, -15) <> Z_OK then
  begin
    Fail;
  end;

  FReady := True;
end;

destructor TInflateStream.Destroy;
begin
  if FReady then
  begin
    inflateEnd(FStream);
  end;

  inherited;
end;

procedure TInflateStream.Fail;
begin
  FBroken := True;
  raise EFileSystemError.Create(ffDamaged, SRes(@SVfsZipEntryDamaged, [FName]));
end;

{ makes ready to unpack so that APosition comes next or later }
procedure TInflateStream.Approach(APosition: Int64);
begin
  var LPlace: TInflatePlace;
  var LFound := (FPlaces <> nil) and FPlaces.Before(APosition, LPlace);
  if (APosition >= FUnpacked) and not (LFound and (LPlace.Output > FUnpacked)) then
  begin
    { onward from here is the shortest way }
    Exit;
  end;

  if inflateReset(FStream) <> Z_OK then
  begin
    Fail;
  end;

  FStream.avail_in := 0;
  if not LFound then
  begin
    FInputRead := 0;
    FUnpacked := 0;
    FRingStart := 0;
    Exit;
  end;

  FInputRead := LPlace.Input;
  if LPlace.Bits > 0 then
  begin
    var LByte: Byte;
    ReadExactly(FSource, FStart + LPlace.Input - 1, @LByte, 1);
    if inflatePrime(FStream, LPlace.Bits, LByte shr (8 - LPlace.Bits)) <> Z_OK then
    begin
      Fail;
    end;
  end;

  if inflateSetDictionary(FStream, @LPlace.Window[0], Length(LPlace.Window)) <> Z_OK then
  begin
    Fail;
  end;

  FUnpacked := LPlace.Output;
  FRingStart := FUnpacked - Length(LPlace.Window);
  for var I := 0 to High(LPlace.Window) do
  begin
    FRing[(FRingStart + I) and (WINDOW_SIZE - 1)] := LPlace.Window[I];
  end;
end;

{ between two blocks: another stream may start here }
procedure TInflateStream.Remember;
begin
  var LPlace: TInflatePlace;
  LPlace.Output := FUnpacked;
  LPlace.Input := FInputRead - FStream.avail_in;
  LPlace.Bits := FStream.data_type and 7;
  LPlace.Window := nil;
  SetLength(LPlace.Window, WINDOW_SIZE);
  var LSplit := Integer(FUnpacked and (WINDOW_SIZE - 1));
  Move(FRing[LSplit], LPlace.Window[0], WINDOW_SIZE - LSplit);
  if LSplit > 0 then
  begin
    Move(FRing[0], LPlace.Window[WINDOW_SIZE - LSplit], LSplit);
  end;

  FPlaces.Add(LPlace);
end;

{ unpacks some more into the ring }
procedure TInflateStream.Step;
begin
  if FStream.avail_in = 0 then
  begin
    var LCount := FPackedSize - FInputRead;
    if LCount > INPUT_SIZE then
    begin
      LCount := INPUT_SIZE;
    end;

    if LCount > 0 then
    begin
      ReadExactly(FSource, FStart + FInputRead, @FInput[0], LCount);
      Inc(FInputRead, LCount);
    end;

    FStream.next_in := @FInput[0];
    FStream.avail_in := LCount;
  end;

  var LAt := Integer(FUnpacked and (WINDOW_SIZE - 1));
  var LRoom: Int64 := WINDOW_SIZE - LAt;
  if LRoom > FSize - FUnpacked then
  begin
    LRoom := FSize - FUnpacked;
  end;

  var LInputBefore := FStream.avail_in;
  FStream.next_out := @FRing[LAt];
  FStream.avail_out := LRoom;
  var LCode := inflate(FStream, Z_BLOCK);
  var LGot := Integer(LRoom - FStream.avail_out);
  if (LCode < 0) and (LCode <> Z_BUF_ERROR) then
  begin
    Fail;
  end;

  { packed data that ends too soon, or goes in circles }
  if (LGot = 0) and ((LCode = Z_STREAM_END) or ((FStream.avail_in = LInputBefore) and (FInputRead >= FPackedSize))) then
  begin
    Fail;
  end;

  if FChecked = FUnpacked then
  begin
    FCrc := System.ZLib.crc32(FCrc, @FRing[LAt], LGot);
    Inc(FChecked, LGot);
    if (FChecked = FSize) and (FCrc <> FExpected) then
    begin
      Fail;
    end;
  end;

  Inc(FUnpacked, LGot);
  if FUnpacked - WINDOW_SIZE > FRingStart then
  begin
    FRingStart := FUnpacked - WINDOW_SIZE;
  end;

  if (FPlaces <> nil) and ((FStream.data_type and (128 or 64)) = 128) and (FUnpacked >= WINDOW_SIZE) and
    FPlaces.Wants(FUnpacked) then
  begin
    Remember;
  end;
end;

function TInflateStream.Read(var Buffer; Count: Longint): Longint;
begin
  Result := 0;
  if (Count <= 0) or (FPosition >= FSize) then
  begin
    Exit;
  end;

  if FBroken then
  begin
    Fail;
  end;

  if Count > FSize - FPosition then
  begin
    Count := FSize - FPosition;
  end;

  if (FPosition < FRingStart) or (FPosition >= FUnpacked) then
  begin
    Approach(FPosition);
  end;

  while Result < Count do
  begin
    if FPosition >= FUnpacked then
    begin
      Step;
      Continue;
    end;

    var LAt := Integer(FPosition and (WINDOW_SIZE - 1));
    var LCount := FUnpacked - FPosition;
    if LCount > WINDOW_SIZE - LAt then
    begin
      LCount := WINDOW_SIZE - LAt;
    end;

    if LCount > Count - Result then
    begin
      LCount := Count - Result;
    end;

    Move(FRing[LAt], PByte(@Buffer)[Result], LCount);
    Inc(Result, LCount);
    Inc(FPosition, LCount);
  end;
end;

function TInflateStream.Write(const Buffer; Count: Longint): Longint;
begin
  raise EFileSystemError.Create(ffReadOnly, SRes(@SVfsStreamReadOnly));
end;

function TInflateStream.Seek(const Offset: Int64; Origin: TSeekOrigin): Int64;
begin
  FPosition := PlaceIn(FPosition, FSize, Offset, Origin);
  Result := FPosition;
end;
{$ENDREGION}

{$REGION 'TBasicZipReader'}
constructor TBasicZipReader.Create(const ASource: IByteSource);
begin
  inherited Create;
  FSource := ASource;
  FLock := TCriticalSection.Create;
  FCache := TDictionary<Integer, IFileContent>.Create;
  FCacheOrder := TList<Integer>.Create;
  FPlaces := TDictionary<Integer, IInflatePlaces>.Create;

  var LStream := TSourceStream.Create(ASource, 0, ASource.Size);
  try
    var LZip := TZipFile.Create;
    try
      try
        LZip.Open(LStream, zmRead);
        FHeaders := LZip.FileInfos;
      except
        on E: EZipException do
        begin
          { the one message with a place for a name is ZIP64's }
          if E.Message = Format(System.Zip.SZipTooLarge, ['']) then
          begin
            raise EFileSystemError.Create(ffUnsupported, SRes(@SVfsZipTooLarge, ['']));
          end;

          raise EFileSystemError.Create(ffDamaged, SRes(@SVfsZipDamaged, ['']));
        end;
        on EStreamError do
          raise EFileSystemError.Create(ffDamaged, SRes(@SVfsZipDamaged, ['']));
      end;
    finally
      LZip.Free;
    end;
  finally
    LStream.Free;
  end;

  ReadTail;
  SetLength(FEntries, Length(FHeaders));
  for var I := 0 to High(FHeaders) do
  begin
    var LInfo := Default(TZipEntryInfo);
    LInfo.Name := DecodeName(FHeaders[I]);
    if LInfo.Name <> '' then
    begin
      var LLast := LInfo.Name[Length(LInfo.Name)];
      LInfo.IsFolder := (LLast = '/') or (LLast = '\');
      if LInfo.IsFolder then
      begin
        SetLength(LInfo.Name, Length(LInfo.Name) - 1);
      end;
    end;

    LInfo.Size := FHeaders[I].UncompressedSize;
    LInfo.PackedSize := FHeaders[I].CompressedSize;
    LInfo.Modified := ModifiedOf(FHeaders[I]);
    LInfo.IsEncrypted := (FHeaders[I].Flag and FLAG_ENCRYPTED) <> 0;
    if FHeaders[I].CompressionMethod = METHOD_STORED then
    begin
      LInfo.SeekCost := scDirect;
    end
    else if LInfo.Size <= WHOLE_SIZE then
    begin
      LInfo.SeekCost := scWhole;
    end
    else
    begin
      LInfo.SeekCost := scUnpackOnce;
    end;

    FEntries[I] := LInfo;
  end;
end;

destructor TBasicZipReader.Destroy;
begin
  FPlaces.Free;
  FCacheOrder.Free;
  FCache.Free;
  FLock.Free;
  inherited;
end;

{ what System.Zip does not tell: where the archive starts (a program may stand before it) and the comment's bytes }
procedure TBasicZipReader.ReadTail;
begin
  var LSize := END_SIZE + $FFFF;
  if FSource.Size < LSize then
  begin
    LSize := Integer(FSource.Size);
  end;

  var LTail: TBytes := nil;
  SetLength(LTail, LSize);
  ReadExactly(FSource, FSource.Size - LSize, @LTail[0], LSize);
  for var I := LSize - END_SIZE downto 0 do
  begin
    if GetU32(LTail, I) = SIG_END then
    begin
      FStart := FSource.Size - LSize + I - Int64(GetU32(LTail, I + 12)) - Int64(GetU32(LTail, I + 16));
      FComment := Copy(LTail, I + END_SIZE, GetU16(LTail, I + 20));
      Exit;
    end;
  end;
end;

function TBasicZipReader.Count: Integer;
begin
  Result := Length(FEntries);
end;

function TBasicZipReader.Entry(AIndex: Integer): TZipEntryInfo;
begin
  Result := FEntries[AIndex];
end;

function TBasicZipReader.Comment: TBytes;
begin
  Result := FComment;
end;

function TBasicZipReader.DataStart(AIndex: Integer; out ALocalExtra: TBytes): Int64;
begin
  ALocalExtra := nil;
  var LLocal: TBytes := nil;
  SetLength(LLocal, LOCAL_SIZE);
  var LHeader := FStart + FHeaders[AIndex].LocalHeaderOffset;
  if (FSource.ReadAt(LHeader, @LLocal[0], LOCAL_SIZE) <> LOCAL_SIZE) or (GetU32(LLocal, 0) <> SIG_LOCAL) then
  begin
    raise EFileSystemError.Create(ffDamaged, SRes(@SVfsZipEntryDamaged, [FEntries[AIndex].Name]));
  end;

  var LName := GetU16(LLocal, 26);
  var LExtra := GetU16(LLocal, 28);
  Result := LHeader + LOCAL_SIZE + LName + LExtra;
  if Result + FEntries[AIndex].PackedSize > FSource.Size then
  begin
    raise EFileSystemError.Create(ffDamaged, SRes(@SVfsZipEntryDamaged, [FEntries[AIndex].Name]));
  end;

  if LExtra > 0 then
  begin
    SetLength(ALocalExtra, LExtra);
    ReadExactly(FSource, LHeader + LOCAL_SIZE + LName, @ALocalExtra[0], LExtra);
  end;
end;

function TBasicZipReader.Cached(AIndex: Integer): IFileContent;
begin
  FLock.Enter;
  try
    if FCache.TryGetValue(AIndex, Result) then
    begin
      FCacheOrder.Remove(AIndex);
      FCacheOrder.Add(AIndex);
    end
    else
    begin
      Result := nil;
    end;
  finally
    FLock.Leave;
  end;
end;

procedure TBasicZipReader.Keep(AIndex: Integer; const AContent: IFileContent);
begin
  FLock.Enter;
  try
    if FCache.ContainsKey(AIndex) then
    begin
      Exit;
    end;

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
  finally
    FLock.Leave;
  end;
end;

function TBasicZipReader.PlacesOf(AIndex: Integer): IInflatePlaces;
begin
  FLock.Enter;
  try
    if not FPlaces.TryGetValue(AIndex, Result) then
    begin
      Result := TInflatePlaces.Create(FEntries[AIndex].Size, @FPlaceCount);
      FPlaces.Add(AIndex, Result);
    end;
  finally
    FLock.Leave;
  end;
end;

function TBasicZipReader.OpenEntry(AIndex: Integer): TStream;
begin
  var LInfo := FEntries[AIndex];
  if LInfo.IsEncrypted then
  begin
    raise EFileSystemError.Create(ffLocked, SRes(@SVfsZipLocked, [LInfo.Name]));
  end;

  var LMethod := FHeaders[AIndex].CompressionMethod;
  if (LMethod <> METHOD_STORED) and (LMethod <> METHOD_DEFLATE) then
  begin
    raise EFileSystemError.Create(ffUnsupported, SRes(@SVfsZipMethod, [LMethod, LInfo.Name]));
  end;

  { the sizes are what the archive says: deflate makes 1032 bytes of one at most }
  var LCrc := FHeaders[AIndex].CRC32;
  if ((LMethod = METHOD_STORED) and (LInfo.Size <> LInfo.PackedSize)) or
    ((LMethod = METHOD_DEFLATE) and (LInfo.Size > LInfo.PackedSize * 1032 + 64)) or
    ((LInfo.Size = 0) and (LCrc <> 0)) then
  begin
    raise EFileSystemError.Create(ffDamaged, SRes(@SVfsZipEntryDamaged, [LInfo.Name]));
  end;

  var LCached := Cached(AIndex);
  if LCached <> nil then
  begin
    Exit(LCached.OpenRead);
  end;

  var LExtra: TBytes;
  var LStart := DataStart(AIndex, LExtra);
  if LMethod = METHOD_STORED then
  begin
    Exit(TStoredStream.Create(FSource, LStart, LInfo.Size, LCrc, LInfo.Name));
  end;

  if LInfo.Size > WHOLE_SIZE then
  begin
    { the places count in this reader: the stream keeps it }
    Exit(TInflateStream.Create(FSource, LStart, LInfo.PackedSize, LInfo.Size, LCrc, PlacesOf(AIndex),
      Self as IZipReader, LInfo.Name));
  end;

  var LBytes: TBytes := nil;
  SetLength(LBytes, LInfo.Size);
  if LInfo.Size > 0 then
  begin
    var LStream := TInflateStream.Create(FSource, LStart, LInfo.PackedSize, LInfo.Size, LCrc, nil, nil, LInfo.Name);
    try
      LStream.ReadBuffer(LBytes[0], Length(LBytes));
    finally
      LStream.Free;
    end;
  end;

  LCached := TPagedContent.Create(LBytes);
  Keep(AIndex, LCached);
  Result := LCached.OpenRead;
end;
{$ENDREGION}

{$REGION 'TBasicZipWriter'}
constructor TBasicZipWriter.Create(ATarget: TStream);
begin
  inherited Create;
  FTarget := ATarget;
  FHeaders := TList<TZipHeader>.Create;
end;

destructor TBasicZipWriter.Destroy;
begin
  FHeaders.Free;
  inherited;
end;

procedure TBasicZipWriter.CheckRoom(const AName: string; ASize: Int64);
begin
  if (ASize > MAX_ZIP32) or (FTarget.Position + ASize > MAX_ZIP32) or (FHeaders.Count >= $FFFE) then
  begin
    raise EFileSystemError.Create(ffUnsupported, SRes(@SVfsZipTooLarge, [AName]));
  end;
end;

procedure TBasicZipWriter.WriteLocal(const AHeader: TZipHeader; const AExtra: TBytes);
begin
  PutU32(FTarget, SIG_LOCAL);
  PutU16(FTarget, AHeader.RequiredVersion);
  PutU16(FTarget, AHeader.Flag);
  PutU16(FTarget, AHeader.CompressionMethod);
  PutU32(FTarget, AHeader.ModifiedDateTime);
  PutU32(FTarget, AHeader.CRC32);
  PutU32(FTarget, AHeader.CompressedSize);
  PutU32(FTarget, AHeader.UncompressedSize);
  PutU16(FTarget, Length(AHeader.FileName));
  PutU16(FTarget, Length(AExtra));
  PutRaw(FTarget, AHeader.FileName);
  PutBytes(FTarget, AExtra);
end;

procedure TBasicZipWriter.CopyEntry(const AFrom: IZipReader; AIndex: Integer; const AName: string;
  AModified: TDateTime);
begin
  var LFrom := AFrom as TObject as TBasicZipReader;
  var LInfo := LFrom.Entry(AIndex);
  var LHeader := LFrom.Headers[AIndex];
  var LExtra: TBytes;
  var LData := LFrom.DataStart(AIndex, LExtra);
  CheckRoom(LInfo.Name, LInfo.PackedSize);
  if AName <> LInfo.Name then
  begin
    var LName := AName;
    if LInfo.IsFolder then
    begin
      LName := LName + '/';
    end;

    SetName(LHeader, LName);
    LHeader.ExtraField := FilterExtra(LHeader.ExtraField, [EXTRA_UNICODE_PATH]);
    LExtra := FilterExtra(LExtra, [EXTRA_UNICODE_PATH]);
  end;

  if (AModified <> LInfo.Modified) and (AModified > 0) then
  begin
    var LDosTime := LHeader.ModifiedDateTime;
    SetModified(LHeader, AModified);
    if LInfo.IsEncrypted then
    begin
      { the old encryption checks the password against it }
      LHeader.ModifiedDateTime := LDosTime;
    end;

    var LOther := LHeader;
    LOther.ExtraField := LExtra;
    SetModified(LOther, AModified);
    LExtra := LOther.ExtraField;
  end;

  { the sizes are known now, no descriptor has to follow; but with that flag the old encryption checks the password
    against the time instead of the checksum }
  if not LInfo.IsEncrypted then
  begin
    LHeader.Flag := LHeader.Flag and not FLAG_DESCRIPTOR;
  end;

  LHeader.DiskNumberStart := 0;
  LHeader.LocalHeaderOffset := FTarget.Position;
  WriteLocal(LHeader, LExtra);

  var LBuffer: TBytes := nil;
  SetLength(LBuffer, COPY_SIZE);
  var LDone: Int64 := 0;
  while LDone < LInfo.PackedSize do
  begin
    var LCount := LInfo.PackedSize - LDone;
    if LCount > COPY_SIZE then
    begin
      LCount := COPY_SIZE;
    end;

    ReadExactly(LFrom.Source, LData + LDone, @LBuffer[0], LCount);
    FTarget.WriteBuffer(LBuffer[0], LCount);
    Inc(LDone, LCount);
  end;

  if (LHeader.Flag and FLAG_DESCRIPTOR) <> 0 then
  begin
    PutU32(FTarget, SIG_DESCRIPTOR);
    PutU32(FTarget, LHeader.CRC32);
    PutU32(FTarget, LHeader.CompressedSize);
    PutU32(FTarget, LHeader.UncompressedSize);
  end;

  FHeaders.Add(LHeader);
end;

{ deflates the stream behind the header; the sizes and the checksum go into AHeader }
procedure TBasicZipWriter.Pack(var AHeader: TZipHeader; AContent: TStream);
begin
  var LStream: z_stream;
  FillChar(LStream, SizeOf(LStream), 0);
  if deflateInit2(LStream, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -15, 8, Z_DEFAULT_STRATEGY) <> Z_OK then
  begin
    raise EFileSystemError.Create(ffFailed, 'deflateInit2');
  end;

  try
    var LInput: TBytes := nil;
    var LOutput: TBytes := nil;
    SetLength(LInput, INPUT_SIZE);
    SetLength(LOutput, INPUT_SIZE);
    var LSize: Int64 := 0;
    var LPacked: Int64 := 0;
    var LCrc: UInt32 := 0;
    var LFlush := Z_NO_FLUSH;
    AContent.Position := 0;
    repeat
      var LCount := AContent.Read(LInput[0], INPUT_SIZE);
      if LCount <= 0 then
      begin
        LCount := 0;
        LFlush := Z_FINISH;
      end;

      Inc(LSize, LCount);
      LCrc := System.ZLib.crc32(LCrc, @LInput[0], LCount);
      LStream.next_in := @LInput[0];
      LStream.avail_in := LCount;
      repeat
        LStream.next_out := @LOutput[0];
        LStream.avail_out := INPUT_SIZE;
        if deflate(LStream, LFlush) = Z_STREAM_ERROR then
        begin
          raise EFileSystemError.Create(ffFailed, 'deflate');
        end;

        var LOut := INPUT_SIZE - Integer(LStream.avail_out);
        CheckRoom(string(AHeader.FileName), LOut);
        FTarget.WriteBuffer(LOutput[0], LOut);
        Inc(LPacked, LOut);
      until LStream.avail_out <> 0;
    until LFlush = Z_FINISH;

    CheckRoom(string(AHeader.FileName), LSize - LPacked);
    AHeader.CRC32 := LCrc;
    AHeader.UncompressedSize := LSize;
    AHeader.CompressedSize := LPacked;
  finally
    deflateEnd(LStream);
  end;
end;

procedure TBasicZipWriter.Store(var AHeader: TZipHeader; AContent: TStream);
begin
  var LBuffer: TBytes := nil;
  SetLength(LBuffer, INPUT_SIZE);
  AContent.Position := 0;
  repeat
    var LCount := AContent.Read(LBuffer[0], INPUT_SIZE);
    if LCount <= 0 then
    begin
      Break;
    end;

    FTarget.WriteBuffer(LBuffer[0], LCount);
  until False;

  AHeader.CompressionMethod := METHOD_STORED;
  AHeader.RequiredVersion := 10;
  AHeader.CompressedSize := AHeader.UncompressedSize;
end;

procedure TBasicZipWriter.AddFile(const AName: string; AModified: TDateTime; AContent: TStream);
begin
  CheckRoom(AName, AContent.Size);
  var LHeader := Default(TZipHeader);
  LHeader.MadeByVersion := 20;
  LHeader.RequiredVersion := 20;
  LHeader.CompressionMethod := METHOD_DEFLATE;
  LHeader.ExternalAttributes := ATTRIBUTE_ARCHIVE;
  SetName(LHeader, AName);
  SetModified(LHeader, AModified);
  LHeader.LocalHeaderOffset := FTarget.Position;
  WriteLocal(LHeader, LHeader.ExtraField);
  var LData := FTarget.Position;
  Pack(LHeader, AContent);

  { pictures, films, archives: packing gains next to nothing, and stored they are read from any place }
  if LHeader.CompressedSize > LHeader.UncompressedSize / 100 * 97 then
  begin
    FTarget.Position := LData;
    Store(LHeader, AContent);
    FTarget.Size := FTarget.Position;
  end;

  var LEnd := FTarget.Position;
  FTarget.Position := LHeader.LocalHeaderOffset;
  WriteLocal(LHeader, LHeader.ExtraField);
  FTarget.Position := LEnd;
  FHeaders.Add(LHeader);
end;

procedure TBasicZipWriter.AddFolder(const AName: string; AModified: TDateTime);
begin
  CheckRoom(AName, 0);
  var LHeader := Default(TZipHeader);
  LHeader.MadeByVersion := 20;
  LHeader.RequiredVersion := 20;
  LHeader.ExternalAttributes := ATTRIBUTE_FOLDER;
  SetName(LHeader, AName + '/');
  SetModified(LHeader, AModified);
  LHeader.LocalHeaderOffset := FTarget.Position;
  WriteLocal(LHeader, LHeader.ExtraField);
  FHeaders.Add(LHeader);
end;

procedure TBasicZipWriter.Finish(const AComment: TBytes);
begin
  { in the memory first: many small writes }
  var LDirectory := TMemoryStream.Create;
  try
    for var LHeader in FHeaders do
    begin
      PutU32(LDirectory, SIG_CENTRAL);
      PutU16(LDirectory, LHeader.MadeByVersion);
      PutU16(LDirectory, LHeader.RequiredVersion);
      PutU16(LDirectory, LHeader.Flag);
      PutU16(LDirectory, LHeader.CompressionMethod);
      PutU32(LDirectory, LHeader.ModifiedDateTime);
      PutU32(LDirectory, LHeader.CRC32);
      PutU32(LDirectory, LHeader.CompressedSize);
      PutU32(LDirectory, LHeader.UncompressedSize);
      PutU16(LDirectory, Length(LHeader.FileName));
      PutU16(LDirectory, Length(LHeader.ExtraField));
      PutU16(LDirectory, Length(LHeader.FileComment));
      PutU16(LDirectory, 0);
      PutU16(LDirectory, LHeader.InternalAttributes);
      PutU32(LDirectory, LHeader.ExternalAttributes);
      PutU32(LDirectory, LHeader.LocalHeaderOffset);
      PutRaw(LDirectory, LHeader.FileName);
      PutBytes(LDirectory, LHeader.ExtraField);
      PutRaw(LDirectory, LHeader.FileComment);
    end;

    var LStart := FTarget.Position;
    CheckRoom('', LDirectory.Size);
    if LDirectory.Size > 0 then
    begin
      FTarget.WriteBuffer(LDirectory.Memory^, LDirectory.Size);
    end;

    PutU32(FTarget, SIG_END);
    PutU32(FTarget, 0);
    PutU16(FTarget, FHeaders.Count);
    PutU16(FTarget, FHeaders.Count);
    PutU32(FTarget, LDirectory.Size);
    PutU32(FTarget, LStart);
    PutU16(FTarget, Length(AComment));
    PutBytes(FTarget, AComment);
  finally
    LDirectory.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TBasicZipEngine'}
class function TBasicZipEngine.OpenArchive(const ASource: IByteSource; const APassword: string): IZipReader;
begin
  Result := TBasicZipReader.Create(ASource);
end;

class function TBasicZipEngine.CreateArchive(ATarget: TStream; const APassword: string): IZipWriter;
begin
  if APassword <> '' then
  begin
    { nothing is written in the open that was to be locked }
    raise EFileSystemError.Create(ffUnsupported, SRes(@SVfsZipNoPassword));
  end;

  Result := TBasicZipWriter.Create(ATarget);
end;
{$ENDREGION}

{$REGION 'TZipContent'}
constructor TZipContent.Create(const AReader: IZipReader; AIndex: Integer);
begin
  inherited Create;
  FReader := AReader;
  FIndex := AIndex;
  FInfo := AReader.Entry(AIndex);
end;

function TZipContent.Size: Int64;
begin
  Result := FInfo.Size;
end;

function TZipContent.SeekCost: TSeekCost;
begin
  Result := FInfo.SeekCost;
end;

function TZipContent.IsEncrypted: Boolean;
begin
  Result := FInfo.IsEncrypted;
end;

function TZipContent.OpenRead: TStream;
begin
  Result := FReader.OpenEntry(FIndex);
end;
{$ENDREGION}

{$REGION 'homes'}
constructor TDiskHome.Create(const AFileName: string);
begin
  inherited Create;
  FFileName := ExpandFileName(AFileName);
end;

function TDiskHome.Open: IByteSource;
begin
  if not FileExists(FFileName) then
  begin
    Exit(nil);
  end;

  Result := TFileByteSource.Create(FFileName);
end;

function TDiskHome.Stamp: string;
begin
  var LSearch: TSearchRec;
  if FindFirst(FFileName, faAnyFile, LSearch) <> 0 then
  begin
    Exit('');
  end;

  Result := Format('%d/%d', [LSearch.Size, TimeToTicks(LSearch.TimeStampUTC)]);
  FindClose(LSearch);
end;

function TDiskHome.BeginWrite: TStream;
begin
  FTemp := TAtomicFile.NewTempPath(FFileName);
  FTarget := TFileStream.Create(FTemp, fmCreate or fmShareExclusive);
  Result := FTarget;
end;

procedure TDiskHome.Replace;
begin
  FreeAndNil(FTarget);
  var LTemp := FTemp;
  FTemp := '';
  { deletes the new file itself when it cannot }
  TAtomicFile.ReplaceWith(LTemp, FFileName);
end;

procedure TDiskHome.Abandon;
begin
  FreeAndNil(FTarget);
  if FTemp <> '' then
  begin
    System.SysUtils.DeleteFile(FTemp);
    FTemp := '';
  end;
end;

function TDiskHome.NeedsQuiet: Boolean;
begin
  Result := False;
end;

constructor TInnerHome.Create(const AOuter: IFileSystem; const APath: string);
begin
  inherited Create;
  FOuter := AOuter;
  FPath := TVirtualPath.Normalize(APath);
end;

function TInnerHome.Open: IByteSource;
begin
  if not FOuter.FileExists(FPath) then
  begin
    Exit(nil);
  end;

  FSource := TStreamByteSource.Create(FOuter.OpenRead(FPath), True);
  FKeep := FSource;
  Result := FKeep;
end;

function TInnerHome.Stamp: string;
begin
  var LInfo: TVirtualFileInfo;
  if not FOuter.TryInfo(FPath, LInfo) then
  begin
    Exit('');
  end;

  Result := Format('%d/%d', [LInfo.Size, TimeToTicks(LInfo.Modified)]);
end;

function TInnerHome.BeginWrite: TStream;
begin
  FTarget := FOuter.OpenWrite(FPath + '.~new', vomReplace);
  Result := FTarget;
end;

procedure TInnerHome.Replace;
begin
  FreeAndNil(FTarget);
  { the archive cannot be open while another takes its place }
  if FSource <> nil then
  begin
    FSource.Exchange(nil);
  end;

  try
    FOuter.Rename(FPath + '.~new', FPath, True);
  except
    if FSource <> nil then
    begin
      FSource.Exchange(FOuter.OpenRead(FPath));
    end;

    FOuter.Delete(FPath + '.~new');
    raise;
  end;
end;

procedure TInnerHome.Abandon;
begin
  if FTarget <> nil then
  begin
    FreeAndNil(FTarget);
    FOuter.Delete(FPath + '.~new');
  end;
end;

function TInnerHome.NeedsQuiet: Boolean;
begin
  Result := True;
end;
{$ENDREGION}

{$REGION 'TZipFileSystem'}
constructor TZipFileSystem.Create(const AFileName: string; AOptions: TZipFileOptions; const APassword: string);
begin
  inherited Create;
  Start(TDiskHome.Create(AFileName), AOptions, APassword, AFileName);
end;

constructor TZipFileSystem.Create(const AOuter: IFileSystem; const APath: string; AOptions: TZipFileOptions;
  const APassword: string);
begin
  inherited Create;
  Start(TInnerHome.Create(AOuter, APath), AOptions, APassword, APath);
end;

destructor TZipFileSystem.Destroy;
begin
  { the contents let go of the archive first }
  inherited;
  FReader := nil;
  FHome.Free;
  FHidden.Free;
  FRefused.Free;
end;

procedure TZipFileSystem.Start(AHome: TZipHome; AOptions: TZipFileOptions; const APassword: string;
  const AShown: string);
begin
  FHome := AHome;
  FHidden := TList<TPair<Integer, Integer>>.Create;
  FRefused := TList<TRefusedEntry>.Create;
  FOptions := AOptions;
  FPassword := APassword;
  FEngine := DefaultEngine;
  if FEngine = nil then
  begin
    FEngine := TBasicZipEngine;
  end;

  try
    Load;
  except
    on E: EFileSystemError do
    begin
      if E.Fault <> ffDamaged then
      begin
        raise;
      end;

      raise EFileSystemError.Create(ffDamaged, SRes(@SVfsZipDamaged, [AShown]));
    end;
  end;

  if (FReader = nil) and not (zfoCreate in AOptions) then
  begin
    raise EFileSystemError.Create(ffNotFound, SRes(@SVfsNotFound, [AShown]));
  end;
end;

function TZipFileSystem.GetReadOnly: Boolean;
begin
  Result := zfoReadOnly in FOptions;
end;

function TZipFileSystem.GetHasChanges: Boolean;
begin
  BeginRead;
  try
    Result := IsChanged;
  finally
    EndRead;
  end;
end;

function TZipFileSystem.GetRefused: TArray<TRefusedEntry>;
begin
  BeginRead;
  try
    Result := FRefused.ToArray;
  finally
    EndRead;
  end;
end;

procedure TZipFileSystem.BeforeReplace;
begin
end;

procedure TZipFileSystem.Hide(AEntry, AShown: Integer; const AReason: string);
begin
  var LRefused: TRefusedEntry;
  LRefused.Name := FReader.Entry(AEntry).Name;
  LRefused.Reason := AReason;
  FHidden.Add(TPair<Integer, Integer>.Create(AEntry, AShown));
  FRefused.Add(LRefused);
end;

{ the tree as the archive has it }
procedure TZipFileSystem.Load;
begin
  { the stamp first: what is changed between the two is noticed at Commit }
  FStamp := FHome.Stamp;
  var LSource := FHome.Open;
  FReader := nil;
  FRefused.Clear;
  FHidden.Clear;
  IsChanged := False;
  ClearTree;
  if LSource = nil then
  begin
    Exit;
  end;

  FReader := FEngine.OpenArchive(LSource, FPassword);
  for var I := 0 to FReader.Count - 1 do
  begin
    var LInfo := FReader.Entry(I);
    var LReason: string;
    var LOther: TNode;
    var LNode := PlaceEntry(LInfo.Name, LInfo.IsFolder, LReason, LOther);
    if (LNode = nil) and (LOther <> nil) and not LOther.IsFolder and not LInfo.IsFolder and
      (FReader.Entry(LOther.Entry).Name = LInfo.Name) then
    begin
      { twice the very name: the later one is what a program meant that added to the archive }
      Hide(LOther.Entry, I, LReason);
      LNode := LOther;
    end
    else if LNode = nil then
    begin
      var LShown := -1;
      if LOther <> nil then
      begin
        LShown := LOther.Entry;
      end;

      Hide(I, LShown, LReason);
      Continue;
    end;

    LNode.Entry := I;
    LNode.Order := I;
    LNode.Modified := LInfo.Modified;
    if not LInfo.IsFolder then
    begin
      LNode.Content := TZipContent.Create(FReader, I);
    end;
  end;
end;

procedure TZipFileSystem.Rollback;
begin
  BeginWrite;
  try
    if RootNode.IsBusy then
    begin
      raise EFileSystemError.Create(ffBusy, SRes(@SVfsBusy, ['']));
    end;

    Load;
  finally
    EndWrite;
  end;
end;

{ in the order of the old archive (some formats want one file first), what is new behind }
procedure TZipFileSystem.WriteAll(const AWriter: IZipWriter; ANodes: TList<TTreeFileSystem.TNode>;
  AHidden: TList<TPair<Integer, Integer>>; AStay: TList<Integer>; out ACount: Integer);
begin
  ACount := 0;
  var LPending := TStack<TNode>.Create;
  try
    LPending.Push(RootNode);
    while LPending.Count > 0 do
    begin
      var LFolder := LPending.Pop;
      for var LChild in LFolder.Children.Values do
      begin
        if LChild.IsFolder then
        begin
          LPending.Push(LChild);
          { a folder nobody named is in the names of its files; with none left it needs an entry }
          if LChild.Implied and (LChild.Children.Count > 0) then
          begin
            Continue;
          end;
        end;

        ANodes.Add(LChild);
      end;
    end;
  finally
    LPending.Free;
  end;

  var LPaths := TDictionary<TNode, string>.Create;
  try
    for var LNode in ANodes do
    begin
      LPaths.Add(LNode, Copy(LNode.Path, 2, MaxInt));
    end;

    ANodes.Sort(TComparer<TNode>.Construct(
      function(const ALeft, ARight: TNode): Integer
      begin
        if ALeft.Order <> ARight.Order then
        begin
          Exit(if ALeft.Order < ARight.Order then -1 else 1);
        end;

        Result := CompareStr(LPaths[ALeft], LPaths[ARight]);
      end));

    { the entry an entry of the old archive is now; -1: gone or changed }
    var LNew: TArray<Integer> := nil;
    if FReader <> nil then
    begin
      SetLength(LNew, FReader.Count);
    end;

    for var I := 0 to High(LNew) do
    begin
      LNew[I] := -1;
    end;

    for var LNode in ANodes do
    begin
      var LPath := LPaths[LNode];
      if LNode.Entry >= 0 then
      begin
        { as the archive writes it, when it is the same: '\' or '.' in it stay }
        var LOld := FReader.Entry(LNode.Entry);
        var LThere, LReason: string;
        if TVirtualPath.TryNormalize(LOld.Name, LThere, LReason) and (LThere = '/' + LPath) then
        begin
          LPath := LOld.Name;
        end;

        AWriter.CopyEntry(FReader, LNode.Entry, LPath, LNode.Modified);
        LNew[LNode.Entry] := ACount;
      end
      else if LNode.IsFolder then
      begin
        AWriter.AddFolder(LPath, LNode.Modified);
      end
      else
      begin
        var LStream := LNode.Content.OpenRead;
        try
          AWriter.AddFile(LPath, LNode.Modified, LStream);
        finally
          LStream.Free;
        end;
      end;

      Inc(ACount);
    end;

    { of entries with the very same name the last one is shown: what an older one hides, that one hides }
    var LShownBy: TArray<Integer> := nil;
    SetLength(LShownBy, Length(LNew));
    for var I := 0 to High(LShownBy) do
    begin
      LShownBy[I] := I;
    end;

    for var LPair in FHidden do
    begin
      if LPair.Value > LPair.Key then
      begin
        LShownBy[LPair.Key] := LPair.Value;
      end;
    end;

    for var I := High(LShownBy) downto 0 do
    begin
      LShownBy[I] := LShownBy[LShownBy[I]];
    end;

    { what is not shown is not thrown away. Only the older ones of one name are, and those whose twin was changed or
      deleted: they would come to light }
    for var I := 0 to FHidden.Count - 1 do
    begin
      var LPair := FHidden[I];
      var LShown := -1;
      if LPair.Value >= 0 then
      begin
        LShown := LNew[LShownBy[LPair.Value]];
        if (LShown < 0) or (LPair.Value > LPair.Key) then
        begin
          Continue;
        end;
      end;

      var LInfo := FReader.Entry(LPair.Key);
      AWriter.CopyEntry(FReader, LPair.Key, LInfo.Name, LInfo.Modified);
      AHidden.Add(TPair<Integer, Integer>.Create(ACount, LShown));
      AStay.Add(I);
      Inc(ACount);
    end;
  finally
    LPaths.Free;
  end;
end;

procedure TZipFileSystem.Commit;
begin
  CheckWritable;
  BeginWrite;
  try
    if not IsChanged then
    begin
      Exit;
    end;

    if IsWriting(RootNode) or (FHome.NeedsQuiet and RootNode.IsBusy) then
    begin
      raise EFileSystemError.Create(ffBusy, SRes(@SVfsBusy, ['']));
    end;

    if FHome.Stamp <> FStamp then
    begin
      raise EFileSystemError.Create(ffConflict, SRes(@SVfsZipConflict, ['']));
    end;

    var LNodes := TList<TNode>.Create;
    var LHidden := TList<TPair<Integer, Integer>>.Create;
    var LStay := TList<Integer>.Create;
    try
      var LCount: Integer;
      try
        var LTarget := FHome.BeginWrite;
        var LWriter := FEngine.CreateArchive(LTarget, FPassword);
        WriteAll(LWriter, LNodes, LHidden, LStay, LCount);
        var LComment: TBytes := nil;
        if FReader <> nil then
        begin
          LComment := FReader.Comment;
        end;

        LWriter.Finish(LComment);
        LWriter := nil;

        { read back before it takes the old one's place }
        var LCheck := FEngine.OpenArchive(TStreamByteSource.Create(LTarget, False), FPassword);
        if LCheck.Count <> LCount then
        begin
          raise EFileSystemError.Create(ffFailed, SRes(@SVfsZipCheckFailed));
        end;

        for var I := 0 to LNodes.Count - 1 do
        begin
          var LInfo := LCheck.Entry(I);
          if (LInfo.IsFolder <> LNodes[I].IsFolder) or
            ((LNodes[I].Content <> nil) and (LInfo.Size <> LNodes[I].Content.Size)) then
          begin
            raise EFileSystemError.Create(ffFailed, SRes(@SVfsZipCheckFailed));
          end;
        end;

        LCheck := nil;
        BeforeReplace;
        FHome.Replace;
      except
        on E: Exception do
        begin
          FHome.Abandon;
          if (E is EStreamError) or (E is EOSError) then
          begin
            raise EFileSystemError.Create(ffFailed, E.Message);
          end;

          raise;
        end;
      end;

      { the new archive has everything; streams that are open keep what they read }
      FStamp := FHome.Stamp;
      FReader := FEngine.OpenArchive(FHome.Open, FPassword);
      for var I := 0 to LNodes.Count - 1 do
      begin
        LNodes[I].Entry := I;
        LNodes[I].Order := I;
        LNodes[I].Implied := False;
        if not LNodes[I].IsFolder then
        begin
          LNodes[I].Content := TZipContent.Create(FReader, I);
        end;
      end;

      FHidden.Clear;
      FHidden.AddRange(LHidden);
      { the numbers in LStay go up: each moves to a place before its own }
      for var I := 0 to LStay.Count - 1 do
      begin
        FRefused[I] := FRefused[LStay[I]];
      end;

      FRefused.Count := LStay.Count;
      IsChanged := False;
    finally
      LStay.Free;
      LHidden.Free;
      LNodes.Free;
    end;
  finally
    EndWrite;
  end;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  VfsZipResStrings: array[0..7] of TResStringItem;

initialization
  VfsZipResStrings[0].Res := @SVfsZipDamaged; VfsZipResStrings[0].Name := 'SVfsZipDamaged';
  VfsZipResStrings[1].Res := @SVfsZipEntryDamaged; VfsZipResStrings[1].Name := 'SVfsZipEntryDamaged';
  VfsZipResStrings[2].Res := @SVfsZipMethod; VfsZipResStrings[2].Name := 'SVfsZipMethod';
  VfsZipResStrings[3].Res := @SVfsZipLocked; VfsZipResStrings[3].Name := 'SVfsZipLocked';
  VfsZipResStrings[4].Res := @SVfsZipNoPassword; VfsZipResStrings[4].Name := 'SVfsZipNoPassword';
  VfsZipResStrings[5].Res := @SVfsZipTooLarge; VfsZipResStrings[5].Name := 'SVfsZipTooLarge';
  VfsZipResStrings[6].Res := @SVfsZipConflict; VfsZipResStrings[6].Name := 'SVfsZipConflict';
  VfsZipResStrings[7].Res := @SVfsZipCheckFailed; VfsZipResStrings[7].Name := 'SVfsZipCheckFailed';
  RegisterLangStrings('System.VirtualFiles.Zip', VfsZipResStrings);

finalization
  UnregisterLangStrings(VfsZipResStrings);

end.
