/// <summary>
///   ZIP archives with Delphi's System.Zip surface: <c>TZipFile</c> reads and writes the PKZIP container, its entries
///   stored or deflated (zlib's raw deflate through System.ZLib).
/// </summary>
/// <remarks>
///   Written for the platform from the PKWARE APPNOTE (6.3.10) and Delphi's documented TZipFile surface; no Embarcadero
///   source was consulted. Not supported: ZIP64 (an archive or an entry of 4 GB and more), encryption, spanned archives,
///   and compression methods other than stored (0) and deflate (8) - reading such an entry raises EZipException.
///   File names: UTF-8 when the entry's flag bit 11 says so or when <c>UTF8Support</c> is on (the default), else the
///   OEM code page (437); a name written with a character outside ASCII gets bit 11.
/// </remarks>
unit System.Zip;

{ the platform's mode, written here: the RTL's units (in their own modes) are built with these units }
{$mode unleashed}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

type
  /// <summary>How an archive is open.</summary>
  TZipMode = (zmClosed, zmRead, zmReadWrite, zmWrite);

  /// <summary>The compression methods of the ZIP format, in their numbering (APPNOTE 4.4.5).</summary>
  TZipCompression = (zcStored, zcShrunk, zcReduce1, zcReduce2, zcReduce3, zcReduce4, zcImplode, zcTokenize,
    zcDeflate, zcDeflate64, zcPKImplode, zcReserved11, zcBZIP2, zcReserved13, zcLZMA, zcReserved15, zcReserved16,
    zcReserved17, zcTERSE, zcLZ77);

  /// <summary>An entry's central directory record.</summary>
  TZipHeader = packed record
    MadeByVersion: UInt16;
    RequiredVersion: UInt16;
    Flag: UInt16;
    CompressionMethod: UInt16;
    /// <summary>MS-DOS date (high word) and time (low word).</summary>
    ModifiedDateTime: UInt32;
    CRC32: UInt32;
    CompressedSize: UInt32;
    UncompressedSize: UInt32;
    FileNameLength: UInt16;
    ExtraFieldLength: UInt16;
    FileCommentLength: UInt16;
    DiskNumberStart: UInt16;
    InternalAttributes: UInt16;
    ExternalAttributes: UInt32;
    LocalHeaderOffset: UInt32;
    FileName: RawByteString;
    ExtraField: TBytes;
    FileComment: RawByteString;
  end;

  /// <summary>A broken archive, an entry that is not there, or what this unit does not support.</summary>
  EZipException = class(Exception);

  /// <summary>How far an entry has come: Position is the uncompressed bytes done, of Header.UncompressedSize. FileName is
  /// the entry's name; while it is extracted, the file being written. An exception raised here stops the work: an archive
  /// being written keeps the entries it had, a file being extracted is not made.</summary>
  TZipProgressEvent = procedure(Sender: TObject; FileName: string; Header: TZipHeader; Position: Int64) of object;

  /// <summary>A ZIP archive: open one to read its entries, or create one and add entries.</summary>
  /// <remarks>
  ///   <c>zmWrite</c> starts a new archive (a file is created; a stream is written from its position);
  ///   <c>zmReadWrite</c> adds entries to an existing one (the new entries take the place of its central directory,
  ///   which <c>Close</c> writes again). The archive is complete only after <c>Close</c> (or <c>Free</c>).
  /// </remarks>
  TZipFile = class
  strict private
    FMode: TZipMode;
    FStream: TStream;
    FOwnsStream: Boolean;
    FStartOffset: Int64;
    FFiles: TArray<TZipHeader>;
    FCount: Integer;
    FComment: RawByteString;
    FUTF8Support: Boolean;
    FOnProgress: TZipProgressEvent;

    function GetFileCount: Integer;
    function GetFileName(AIndex: Integer): string;
    function GetFileNames: TArray<string>;
    function GetFileInfo(AIndex: Integer): TZipHeader;
    function GetFileInfos: TArray<TZipHeader>;
    function GetComment: string;
    procedure SetComment(const AValue: string);

    procedure CheckIndex(AIndex: Integer);
    procedure CheckReading;
    procedure CheckWriting;
    function DecodeName(const AHeader: TZipHeader): string;
    function EncodeName(const AName: string; out AUtf8: Boolean): RawByteString;
    procedure ReadCentralDirectory;
    procedure WriteCentralDirectory;
    procedure AddEntry(const AHeader: TZipHeader);
    procedure Progress(const AName: string; const AHeader: TZipHeader; APosition: Int64);
    function ReadData(AIndex: Integer; const AShownName: string = ''): TBytes;
    function TargetOf(AIndex: Integer; const APath: string; ACreateSubdirs: Boolean): string;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Whether the file is a ZIP archive this unit can read (its end record and central directory).</summary>
    class function IsValid(const AZipFileName: string): Boolean; overload; static;
    /// <summary>Whether the stream holds a ZIP archive this unit can read; its position is kept.</summary>
    class function IsValid(AStream: TStream): Boolean; overload; static;
    /// <summary>Extracts every entry of an archive under a folder.</summary>
    class procedure ExtractZipFile(const AZipFileName, APath: string; AProgress: TZipProgressEvent = nil); static;
    /// <summary>Makes an archive of the files under a folder (the folder's subfolders as paths).</summary>
    class procedure ZipDirectoryContents(const AZipFileName, APath: string;
      ACompression: TZipCompression = zcDeflate; AProgress: TZipProgressEvent = nil); static;

    /// <summary>Opens an archive file. zmWrite creates (or empties) it.</summary>
    procedure Open(const AZipFileName: string; AOpenMode: TZipMode); overload;
    /// <summary>Opens an archive on a stream, which the caller keeps owning.</summary>
    procedure Open(AZipFileStream: TStream; AOpenMode: TZipMode); overload;
    /// <summary>Writes the central directory when entries were added, and lets go of the file or stream.</summary>
    procedure Close;

    /// <summary>Adds a file from disk; its name in the archive defaults to the file's name.</summary>
    procedure Add(const AFileName: string; const AArchiveFileName: string = '';
      ACompression: TZipCompression = zcDeflate); overload;
    /// <summary>Adds bytes as an entry.</summary>
    procedure Add(const AData: TBytes; const AArchiveFileName: string;
      ACompression: TZipCompression = zcDeflate); overload;
    /// <summary>Adds the rest of a stream (from its position) as an entry.</summary>
    procedure Add(AData: TStream; const AArchiveFileName: string;
      ACompression: TZipCompression = zcDeflate); overload;

    /// <summary>The index of an entry by its name (case-insensitive, / and \ alike), -1 when there is none.</summary>
    function IndexOf(const AFileName: string): Integer;

    /// <summary>An entry's contents.</summary>
    /// <exception cref="EZipException">No such entry, an unsupported method or a CRC mismatch.</exception>
    procedure Read(const AFileName: string; out ABytes: TBytes); overload;
    /// <summary>An entry's contents.</summary>
    procedure Read(AIndex: Integer; out ABytes: TBytes); overload;
    /// <summary>An entry's contents as a stream the caller frees, with its header.</summary>
    procedure Read(const AFileName: string; out AStream: TStream; out ALocalHeader: TZipHeader); overload;
    /// <summary>An entry's contents as a stream the caller frees, with its header.</summary>
    procedure Read(AIndex: Integer; out AStream: TStream; out ALocalHeader: TZipHeader); overload;

    /// <summary>Writes an entry under a folder; with ACreateSubdirs its path in the archive is kept.</summary>
    procedure Extract(const AFileName: string; const APath: string = ''; ACreateSubdirs: Boolean = True); overload;
    /// <summary>Writes an entry under a folder; with ACreateSubdirs its path in the archive is kept.</summary>
    procedure Extract(AIndex: Integer; const APath: string = ''; ACreateSubdirs: Boolean = True); overload;
    /// <summary>Writes every entry under a folder.</summary>
    procedure ExtractAll(const APath: string = '');

    property Mode: TZipMode read FMode;
    property FileCount: Integer read GetFileCount;
    property FileNames: TArray<string> read GetFileNames;
    property FileName[AIndex: Integer]: string read GetFileName;
    property FileInfo[AIndex: Integer]: TZipHeader read GetFileInfo;
    property FileInfos: TArray<TZipHeader> read GetFileInfos;
    /// <summary>The archive's comment.</summary>
    property Comment: string read GetComment write SetComment;
    /// <summary>Called while an entry is added, read or extracted, and once when it is done.</summary>
    property OnProgress: TZipProgressEvent read FOnProgress write FOnProgress;
    /// <summary>Names without flag bit 11 are read as UTF-8 too (default True); off: as code page 437.</summary>
    property UTF8Support: Boolean read FUTF8Support write FUTF8Support;
  end;

resourcestring
  SZipNotOpen = 'The ZIP archive is not open';
  SZipNoRead = 'The ZIP archive is not open for reading';
  SZipNoWrite = 'The ZIP archive is not open for writing';
  SZipAlreadyOpen = 'The ZIP archive is already open';
  SZipBroken = 'Not a ZIP archive, or a broken one';
  SZipIndexOutOfBounds = 'ZIP entry index out of bounds: %d';
  SZipFileNameNotFound = 'No such entry in the ZIP archive: %s';
  SZipNotSupported = 'ZIP entry "%s": compression method %d is not supported';
  SZipEncrypted = 'ZIP entry "%s" is encrypted';
  SZipCrcError = 'ZIP entry "%s": the data does not match its CRC';
  SZipDataError = 'ZIP entry "%s": the compressed data is broken';
  SZipTooLarge = 'ZIP64 is not supported: "%s" is too large';

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  System.Math,
  System.ZLib;
{$ENDREGION}

const
  SIG_LOCAL = $04034B50;
  SIG_CENTRAL = $02014B50;
  SIG_END = $06054B50;
  LOCAL_SIZE = 30;
  CENTRAL_SIZE = 46;
  END_SIZE = 22;
  FLAG_ENCRYPTED = $0001;
  FLAG_DESCRIPTOR = $0008;
  FLAG_UTF8 = $0800;
  VERSION_MADE_BY = 20;
  VERSION_STORED = 10;
  VERSION_DEFLATE = 20;
  CODE_PAGE_OEM = 437;

{$REGION 'helpers'}
function GetU16(const ABuffer: TBytes; AOffset: Integer): UInt16; inline;
begin
  Result := UInt16(ABuffer[AOffset]) or (UInt16(ABuffer[AOffset + 1]) shl 8);
end;

function GetU32(const ABuffer: TBytes; AOffset: Integer): UInt32; inline;
begin
  Result := UInt32(ABuffer[AOffset]) or (UInt32(ABuffer[AOffset + 1]) shl 8) or
    (UInt32(ABuffer[AOffset + 2]) shl 16) or (UInt32(ABuffer[AOffset + 3]) shl 24);
end;

{ x86-64 is little-endian, the byte order of the ZIP format }
procedure PutU16(AStream: TStream; AValue: UInt16);
begin
  AStream.WriteBuffer(AValue, SizeOf(AValue));
end;

procedure PutU32(AStream: TStream; AValue: UInt32);
begin
  AStream.WriteBuffer(AValue, SizeOf(AValue));
end;

procedure PutRaw(AStream: TStream; const AText: RawByteString);
begin
  if AText <> '' then
  begin
    AStream.WriteBuffer(Pointer(AText)^, Length(AText));
  end;
end;

function ReadExact(AStream: TStream; ACount: Integer): TBytes;
begin
  Result := nil;
  SetLength(Result, ACount);
  if ACount > 0 then
  begin
    AStream.ReadBuffer(Result[0], ACount);
  end;
end;

function BytesToRaw(const ABuffer: TBytes; AOffset, ACount: Integer): RawByteString;
begin
  Result := '';
  if ACount > 0 then
  begin
    SetLength(Result, ACount);
    Move(ABuffer[AOffset], Pointer(Result)^, ACount);
  end;
end;

function Crc32Of(const AData: TBytes): UInt32;
begin
  Result := 0;
  if Length(AData) > 0 then
  begin
    Result := System.ZLib.crc32(0, @AData[0], Length(AData));
  end;
end;

function DosDateTime(ADateTime: TDateTime): UInt32;
begin
  var LYear, LMonth, LDay, LHour, LMinute, LSecond, LMilli: Word;
  DecodeDateTime(ADateTime, LYear, LMonth, LDay, LHour, LMinute, LSecond, LMilli);
  if LYear < 1980 then
  begin
    Exit((1 shl 21) or (1 shl 16));
  end;

  var LDate := UInt32(((LYear - 1980) shl 9) or (LMonth shl 5) or LDay);
  var LTime := UInt32((LHour shl 11) or (LMinute shl 5) or (LSecond div 2));
  Result := (LDate shl 16) or LTime;
end;

function NormName(const AName: string): string;
begin
  Result := StringReplace(AName, '\', '/', [rfReplaceAll]);
end;

const
  { between two calls of OnProgress }
  PROGRESS_STEP = 65536;

type
  TStepProc = reference to procedure(APosition: Int64);

function DeflateBytes(const AData: TBytes; const AStep: TStepProc): TBytes;
begin
  Result := nil;
  var LStream: z_stream;
  FillChar(LStream, SizeOf(LStream), 0);
  if deflateInit2(LStream, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -15, 8, Z_DEFAULT_STRATEGY) <> Z_OK then
  begin
    raise EZipException.Create('deflateInit2');
  end;

  try
    SetLength(Result, deflateBound(LStream, Length(AData)) + 16);
    LStream.next_in := PByte(Pointer(AData));
    LStream.next_out := PByte(Pointer(Result));
    LStream.avail_out := Length(Result);
    var LDone: Int64 := 0;
    if Assigned(AStep) then
    begin
      while Length(AData) - LDone > PROGRESS_STEP do
      begin
        LStream.avail_in := PROGRESS_STEP;
        if (System.ZLib.deflate(LStream, Z_NO_FLUSH) <> Z_OK) or (LStream.avail_in <> 0) then
        begin
          raise EZipException.Create('deflate');
        end;

        Inc(LDone, PROGRESS_STEP);
        AStep(LDone);
      end;
    end;

    LStream.avail_in := Length(AData) - LDone;
    if System.ZLib.deflate(LStream, Z_FINISH) <> Z_STREAM_END then
    begin
      raise EZipException.Create('deflate');
    end;

    SetLength(Result, LStream.total_out);
  finally
    deflateEnd(LStream);
  end;
end;

function InflateBytes(const AData: TBytes; ASize: Cardinal; const AStep: TStepProc; out AResult: TBytes): Boolean;
begin
  AResult := nil;
  SetLength(AResult, ASize);
  if ASize = 0 then
  begin
    Exit(True);
  end;

  var LStream: z_stream;
  FillChar(LStream, SizeOf(LStream), 0);
  if inflateInit2(LStream, -15) <> Z_OK then
  begin
    Exit(False);
  end;

  try
    LStream.next_in := PByte(Pointer(AData));
    LStream.avail_in := Length(AData);
    LStream.next_out := PByte(Pointer(AResult));
    if Assigned(AStep) then
    begin
      while ASize - LStream.total_out > PROGRESS_STEP do
      begin
        LStream.avail_out := PROGRESS_STEP;
        if (System.ZLib.inflate(LStream, Z_NO_FLUSH) <> Z_OK) or (LStream.avail_out <> 0) then
        begin
          Exit(False);
        end;

        AStep(LStream.total_out);
      end;
    end;

    LStream.avail_out := ASize - LStream.total_out;
    var LCode := System.ZLib.inflate(LStream, Z_FINISH);
    Result := ((LCode = Z_STREAM_END) or (LCode = Z_BUF_ERROR) or (LCode = Z_OK)) and (LStream.total_out = ASize);
  finally
    inflateEnd(LStream);
  end;
end;

function ReadStreamRest(AStream: TStream): TBytes;
begin
  Result := nil;
  var LCount := AStream.Size - AStream.Position;
  SetLength(Result, LCount);
  if LCount > 0 then
  begin
    AStream.ReadBuffer(Result[0], LCount);
  end;
end;
{$ENDREGION}

{$REGION 'TZipFile'}
constructor TZipFile.Create;
begin
  inherited Create;
  FMode := zmClosed;
  FUTF8Support := True;
end;

destructor TZipFile.Destroy;
begin
  Close;
  inherited;
end;

class function TZipFile.IsValid(const AZipFileName: string): Boolean;
begin
  Result := False;
  if not FileExists(AZipFileName) then
  begin
    Exit;
  end;

  try
    var LStream := TFileStream.Create(AZipFileName, fmOpenRead or fmShareDenyWrite);
    try
      Result := IsValid(LStream);
    finally
      LStream.Free;
    end;
  except
    Result := False;
  end;
end;

class function TZipFile.IsValid(AStream: TStream): Boolean;
begin
  var LPosition := AStream.Position;
  var LZip := TZipFile.Create;
  try
    try
      LZip.Open(AStream, zmRead);
      Result := True;
    except
      Result := False;
    end;
  finally
    LZip.Free;
    AStream.Position := LPosition;
  end;
end;

class procedure TZipFile.ExtractZipFile(const AZipFileName, APath: string; AProgress: TZipProgressEvent);
begin
  var LZip := TZipFile.Create;
  try
    LZip.OnProgress := AProgress;
    LZip.Open(AZipFileName, zmRead);
    LZip.ExtractAll(APath);
  finally
    LZip.Free;
  end;
end;

class procedure TZipFile.ZipDirectoryContents(const AZipFileName, APath: string; ACompression: TZipCompression;
  AProgress: TZipProgressEvent);
begin
  var LRoot := IncludeTrailingPathDelimiter(ExpandFileName(APath));
  var LZip := TZipFile.Create;
  try
    LZip.OnProgress := AProgress;
    LZip.Open(AZipFileName, zmWrite);
    var LPending := TStringList.Create;
    try
      LPending.Add(LRoot);
      while LPending.Count > 0 do
      begin
        var LFolder := LPending[0];
        LPending.Delete(0);

        var LSearch: TSearchRec;
        if FindFirst(LFolder + '*', faAnyFile, LSearch) = 0 then
        begin
          try
            repeat
              if (LSearch.Name = '.') or (LSearch.Name = '..') then
              begin
                Continue;
              end;

              var LFull := LFolder + LSearch.Name;
              if (LSearch.Attr and faDirectory) <> 0 then
              begin
                LPending.Add(IncludeTrailingPathDelimiter(LFull));
              end
              else
              begin
                LZip.Add(LFull, Copy(LFull, Length(LRoot) + 1, MaxInt), ACompression);
              end;
            until FindNext(LSearch) <> 0;
          finally
            FindClose(LSearch);
          end;
        end;
      end;
    finally
      LPending.Free;
    end;
  finally
    LZip.Free;
  end;
end;

function TZipFile.GetFileCount: Integer;
begin
  Result := FCount;
end;

function TZipFile.GetFileName(AIndex: Integer): string;
begin
  CheckIndex(AIndex);
  Result := DecodeName(FFiles[AIndex]);
end;

function TZipFile.GetFileNames: TArray<string>;
begin
  Result := nil;
  SetLength(Result, FCount);
  for var I := 0 to FCount - 1 do
  begin
    Result[I] := DecodeName(FFiles[I]);
  end;
end;

function TZipFile.GetFileInfo(AIndex: Integer): TZipHeader;
begin
  CheckIndex(AIndex);
  Result := FFiles[AIndex];
end;

function TZipFile.GetFileInfos: TArray<TZipHeader>;
begin
  Result := Copy(FFiles, 0, FCount);
end;

function TZipFile.GetComment: string;
begin
  Result := UTF8ToString(FComment);
end;

procedure TZipFile.SetComment(const AValue: string);
begin
  FComment := UTF8Encode(AValue);
end;

procedure TZipFile.CheckIndex(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= FCount) then
  begin
    raise EZipException.CreateFmt(SZipIndexOutOfBounds, [AIndex]);
  end;
end;

procedure TZipFile.CheckReading;
begin
  if FMode = zmClosed then
  begin
    raise EZipException.Create(SZipNotOpen);
  end;

  if FMode = zmWrite then
  begin
    raise EZipException.Create(SZipNoRead);
  end;
end;

procedure TZipFile.CheckWriting;
begin
  if FMode = zmClosed then
  begin
    raise EZipException.Create(SZipNotOpen);
  end;

  if FMode = zmRead then
  begin
    raise EZipException.Create(SZipNoWrite);
  end;
end;

function TZipFile.DecodeName(const AHeader: TZipHeader): string;
begin
  if ((AHeader.Flag and FLAG_UTF8) <> 0) or FUTF8Support then
  begin
    Result := UTF8ToString(AHeader.FileName);
  end
  else
  begin
    var LRaw := AHeader.FileName;
    SetCodePage(LRaw, CODE_PAGE_OEM, False);
    Result := string(LRaw);
  end;
end;

function TZipFile.EncodeName(const AName: string; out AUtf8: Boolean): RawByteString;
begin
  AUtf8 := False;
  for var LChar in AName do
  begin
    if Ord(LChar) > 127 then
    begin
      AUtf8 := True;
      Break;
    end;
  end;

  Result := UTF8Encode(NormName(AName));
  SetCodePage(Result, CP_UTF8, False);
end;

procedure TZipFile.ReadCentralDirectory;
begin
  var LSize := FStream.Size;
  if LSize < END_SIZE then
  begin
    raise EZipException.Create(SZipBroken);
  end;

  { the end record: 22 bytes and a comment of at most 65535 }
  var LTailSize := Integer(LSize);
  if LSize > END_SIZE + $FFFF then
  begin
    LTailSize := END_SIZE + $FFFF;
  end;

  FStream.Position := LSize - LTailSize;
  var LTail := ReadExact(FStream, LTailSize);
  var LEnd := -1;
  for var I := LTailSize - END_SIZE downto 0 do
  begin
    if GetU32(LTail, I) = SIG_END then
    begin
      LEnd := I;
      Break;
    end;
  end;

  if LEnd < 0 then
  begin
    raise EZipException.Create(SZipBroken);
  end;

  var LEntries := GetU16(LTail, LEnd + 10);
  var LDirSize := GetU32(LTail, LEnd + 12);
  var LDirOffset := GetU32(LTail, LEnd + 16);
  var LCommentLength := GetU16(LTail, LEnd + 20);
  if (LEntries = $FFFF) or (LDirOffset = $FFFFFFFF) then
  begin
    raise EZipException.CreateFmt(SZipTooLarge, ['']);
  end;

  FComment := BytesToRaw(LTail, LEnd + END_SIZE, Min(LCommentLength, LTailSize - LEnd - END_SIZE));

  { an archive that does not start at the stream's start (a self-extractor, a stream written from a position) }
  var LEndOffset := LSize - LTailSize + LEnd;
  FStartOffset := LEndOffset - Int64(LDirSize) - Int64(LDirOffset);
  if FStartOffset < 0 then
  begin
    raise EZipException.Create(SZipBroken);
  end;

  FStream.Position := FStartOffset + LDirOffset;
  var LDir := ReadExact(FStream, LDirSize);
  var LOffset := 0;
  FCount := 0;
  SetLength(FFiles, LEntries);
  for var I := 0 to LEntries - 1 do
  begin
    if (LOffset + CENTRAL_SIZE > Length(LDir)) or (GetU32(LDir, LOffset) <> SIG_CENTRAL) then
    begin
      raise EZipException.Create(SZipBroken);
    end;

    var LHeader: TZipHeader;
    LHeader.MadeByVersion := GetU16(LDir, LOffset + 4);
    LHeader.RequiredVersion := GetU16(LDir, LOffset + 6);
    LHeader.Flag := GetU16(LDir, LOffset + 8);
    LHeader.CompressionMethod := GetU16(LDir, LOffset + 10);
    LHeader.ModifiedDateTime := GetU32(LDir, LOffset + 12);
    LHeader.CRC32 := GetU32(LDir, LOffset + 16);
    LHeader.CompressedSize := GetU32(LDir, LOffset + 20);
    LHeader.UncompressedSize := GetU32(LDir, LOffset + 24);
    LHeader.FileNameLength := GetU16(LDir, LOffset + 28);
    LHeader.ExtraFieldLength := GetU16(LDir, LOffset + 30);
    LHeader.FileCommentLength := GetU16(LDir, LOffset + 32);
    LHeader.DiskNumberStart := GetU16(LDir, LOffset + 34);
    LHeader.InternalAttributes := GetU16(LDir, LOffset + 36);
    LHeader.ExternalAttributes := GetU32(LDir, LOffset + 38);
    LHeader.LocalHeaderOffset := GetU32(LDir, LOffset + 42);
    Inc(LOffset, CENTRAL_SIZE);

    var LVariable := LHeader.FileNameLength + LHeader.ExtraFieldLength + LHeader.FileCommentLength;
    if LOffset + LVariable > Length(LDir) then
    begin
      raise EZipException.Create(SZipBroken);
    end;

    LHeader.FileName := BytesToRaw(LDir, LOffset, LHeader.FileNameLength);
    Inc(LOffset, LHeader.FileNameLength);
    LHeader.ExtraField := Copy(LDir, LOffset, LHeader.ExtraFieldLength);
    Inc(LOffset, LHeader.ExtraFieldLength);
    LHeader.FileComment := BytesToRaw(LDir, LOffset, LHeader.FileCommentLength);
    Inc(LOffset, LHeader.FileCommentLength);

    FFiles[FCount] := LHeader;
    Inc(FCount);
  end;
end;

procedure TZipFile.WriteCentralDirectory;
begin
  var LDirStart := FStream.Position;
  for var I := 0 to FCount - 1 do
  begin
    var LHeader := FFiles[I];
    PutU32(FStream, SIG_CENTRAL);
    PutU16(FStream, LHeader.MadeByVersion);
    PutU16(FStream, LHeader.RequiredVersion);
    PutU16(FStream, LHeader.Flag);
    PutU16(FStream, LHeader.CompressionMethod);
    PutU32(FStream, LHeader.ModifiedDateTime);
    PutU32(FStream, LHeader.CRC32);
    PutU32(FStream, LHeader.CompressedSize);
    PutU32(FStream, LHeader.UncompressedSize);
    PutU16(FStream, Length(LHeader.FileName));
    PutU16(FStream, Length(LHeader.ExtraField));
    PutU16(FStream, Length(LHeader.FileComment));
    PutU16(FStream, LHeader.DiskNumberStart);
    PutU16(FStream, LHeader.InternalAttributes);
    PutU32(FStream, LHeader.ExternalAttributes);
    PutU32(FStream, LHeader.LocalHeaderOffset);
    PutRaw(FStream, LHeader.FileName);
    if Length(LHeader.ExtraField) > 0 then
    begin
      FStream.WriteBuffer(LHeader.ExtraField[0], Length(LHeader.ExtraField));
    end;

    PutRaw(FStream, LHeader.FileComment);
  end;

  var LDirEnd := FStream.Position;
  if (FCount >= $FFFF) or (LDirEnd - FStartOffset > $FFFFFFFF) then
  begin
    raise EZipException.CreateFmt(SZipTooLarge, ['']);
  end;

  PutU32(FStream, SIG_END);
  PutU16(FStream, 0);
  PutU16(FStream, 0);
  PutU16(FStream, FCount);
  PutU16(FStream, FCount);
  PutU32(FStream, UInt32(LDirEnd - LDirStart));
  PutU32(FStream, UInt32(LDirStart - FStartOffset));
  PutU16(FStream, Length(FComment));
  PutRaw(FStream, FComment);
  FStream.Size := FStream.Position;
end;

procedure TZipFile.Open(const AZipFileName: string; AOpenMode: TZipMode);
begin
  if FMode <> zmClosed then
  begin
    raise EZipException.Create(SZipAlreadyOpen);
  end;

  var LStream: TStream;
  case AOpenMode of
    zmRead:
      LStream := TFileStream.Create(AZipFileName, fmOpenRead or fmShareDenyWrite);
    zmReadWrite:
      LStream := TFileStream.Create(AZipFileName, fmOpenReadWrite or fmShareExclusive);
    zmWrite:
      LStream := TFileStream.Create(AZipFileName, fmCreate);
  else
    Exit;
  end;

  try
    Open(LStream, AOpenMode);
  except
    LStream.Free;
    raise;
  end;

  FOwnsStream := True;
end;

procedure TZipFile.Open(AZipFileStream: TStream; AOpenMode: TZipMode);
begin
  if FMode <> zmClosed then
  begin
    raise EZipException.Create(SZipAlreadyOpen);
  end;

  if AOpenMode = zmClosed then
  begin
    Exit;
  end;

  FStream := AZipFileStream;
  FOwnsStream := False;
  FCount := 0;
  FFiles := nil;
  FComment := '';
  try
    if AOpenMode = zmWrite then
    begin
      FStartOffset := FStream.Position;
    end
    else
    begin
      ReadCentralDirectory;
      if AOpenMode = zmReadWrite then
      begin
        { new entries overwrite the old central directory, which Close writes again }
        var LDirOffset := FStream.Size;
        for var I := 0 to FCount - 1 do
        begin
          if FStartOffset + FFiles[I].LocalHeaderOffset < LDirOffset then
          begin
            LDirOffset := FStartOffset + FFiles[I].LocalHeaderOffset;
          end;
        end;

        var LEnd: Int64 := FStartOffset;
        for var I := 0 to FCount - 1 do
        begin
          FStream.Position := FStartOffset + FFiles[I].LocalHeaderOffset;
          var LLocal := ReadExact(FStream, LOCAL_SIZE);
          var LEntryEnd := FStream.Position + GetU16(LLocal, 26) + GetU16(LLocal, 28) + FFiles[I].CompressedSize;
          if (FFiles[I].Flag and FLAG_DESCRIPTOR) <> 0 then
          begin
            Inc(LEntryEnd, 16);
          end;

          if LEntryEnd > LEnd then
          begin
            LEnd := LEntryEnd;
          end;
        end;

        FStream.Position := LEnd;
      end;
    end;
  except
    FStream := nil;
    FCount := 0;
    FFiles := nil;
    raise;
  end;

  FMode := AOpenMode;
end;

procedure TZipFile.Close;
begin
  if FMode = zmClosed then
  begin
    Exit;
  end;

  try
    if FMode in [zmWrite, zmReadWrite] then
    begin
      WriteCentralDirectory;
    end;
  finally
    if FOwnsStream then
    begin
      FStream.Free;
    end;

    FStream := nil;
    FOwnsStream := False;
    FMode := zmClosed;
    FCount := 0;
    FFiles := nil;
  end;
end;

procedure TZipFile.AddEntry(const AHeader: TZipHeader);
begin
  if FCount = Length(FFiles) then
  begin
    var LCapacity := Length(FFiles) * 2;
    if LCapacity < 16 then
    begin
      LCapacity := 16;
    end;

    SetLength(FFiles, LCapacity);
  end;

  FFiles[FCount] := AHeader;
  Inc(FCount);
end;

procedure TZipFile.Add(const AData: TBytes; const AArchiveFileName: string; ACompression: TZipCompression);
begin
  CheckWriting;
  if not (ACompression in [zcStored, zcDeflate]) then
  begin
    raise EZipException.CreateFmt(SZipNotSupported, [AArchiveFileName, Ord(ACompression)]);
  end;

  var LUtf8: Boolean;
  var LHeader := Default(TZipHeader);
  LHeader.FileName := EncodeName(AArchiveFileName, LUtf8);
  LHeader.CompressionMethod := Ord(ACompression);
  LHeader.UncompressedSize := Length(AData);
  var LStep: TStepProc := nil;
  if Assigned(FOnProgress) then
  begin
    LStep := procedure(APosition: Int64)
      begin
        Progress(AArchiveFileName, LHeader, APosition);
      end;
  end;

  var LData: TBytes;
  if ACompression = zcDeflate then
  begin
    LData := DeflateBytes(AData, LStep);
  end
  else
  begin
    LData := AData;
  end;

  var LOffset := FStream.Position - FStartOffset;
  if (Int64(Length(AData)) > $FFFFFFFE) or (LOffset > $FFFFFFFE) then
  begin
    raise EZipException.CreateFmt(SZipTooLarge, [AArchiveFileName]);
  end;

  LHeader.MadeByVersion := VERSION_MADE_BY;
  if ACompression = zcDeflate then
  begin
    LHeader.RequiredVersion := VERSION_DEFLATE;
  end
  else
  begin
    LHeader.RequiredVersion := VERSION_STORED;
  end;

  LHeader.Flag := 0;
  if LUtf8 then
  begin
    LHeader.Flag := FLAG_UTF8;
  end;

  LHeader.ModifiedDateTime := DosDateTime(Now);
  LHeader.CRC32 := Crc32Of(AData);
  LHeader.CompressedSize := Length(LData);
  LHeader.FileNameLength := Length(LHeader.FileName);
  LHeader.ExtraFieldLength := 0;
  LHeader.FileCommentLength := 0;
  LHeader.DiskNumberStart := 0;
  LHeader.InternalAttributes := 0;
  LHeader.ExternalAttributes := 0;
  LHeader.LocalHeaderOffset := UInt32(LOffset);
  LHeader.ExtraField := nil;
  LHeader.FileComment := '';

  { before anything is written: a handler that stops the work leaves the archive as it was }
  Progress(AArchiveFileName, LHeader, LHeader.UncompressedSize);

  PutU32(FStream, SIG_LOCAL);
  PutU16(FStream, LHeader.RequiredVersion);
  PutU16(FStream, LHeader.Flag);
  PutU16(FStream, LHeader.CompressionMethod);
  PutU32(FStream, LHeader.ModifiedDateTime);
  PutU32(FStream, LHeader.CRC32);
  PutU32(FStream, LHeader.CompressedSize);
  PutU32(FStream, LHeader.UncompressedSize);
  PutU16(FStream, LHeader.FileNameLength);
  PutU16(FStream, 0);
  PutRaw(FStream, LHeader.FileName);
  if Length(LData) > 0 then
  begin
    FStream.WriteBuffer(LData[0], Length(LData));
  end;

  AddEntry(LHeader);
end;

procedure TZipFile.Add(AData: TStream; const AArchiveFileName: string; ACompression: TZipCompression);
begin
  Add(ReadStreamRest(AData), AArchiveFileName, ACompression);
end;

procedure TZipFile.Add(const AFileName: string; const AArchiveFileName: string; ACompression: TZipCompression);
begin
  var LName := AArchiveFileName;
  if LName = '' then
  begin
    LName := ExtractFileName(AFileName);
  end;

  var LStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    Add(LStream, LName, ACompression);
  finally
    LStream.Free;
  end;
end;

function TZipFile.IndexOf(const AFileName: string): Integer;
begin
  var LName := NormName(AFileName);
  for var I := 0 to FCount - 1 do
  begin
    if SameText(NormName(DecodeName(FFiles[I])), LName) then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

procedure TZipFile.Progress(const AName: string; const AHeader: TZipHeader; APosition: Int64);
begin
  if Assigned(FOnProgress) then
  begin
    FOnProgress(Self, AName, AHeader, APosition);
  end;
end;

function TZipFile.ReadData(AIndex: Integer; const AShownName: string): TBytes;
begin
  CheckReading;
  CheckIndex(AIndex);
  var LHeader := FFiles[AIndex];
  var LName := DecodeName(LHeader);
  if (LHeader.Flag and FLAG_ENCRYPTED) <> 0 then
  begin
    raise EZipException.CreateFmt(SZipEncrypted, [LName]);
  end;

  if not (LHeader.CompressionMethod in [Ord(zcStored), Ord(zcDeflate)]) then
  begin
    raise EZipException.CreateFmt(SZipNotSupported, [LName, LHeader.CompressionMethod]);
  end;

  FStream.Position := FStartOffset + LHeader.LocalHeaderOffset;
  var LLocal := ReadExact(FStream, LOCAL_SIZE);
  if GetU32(LLocal, 0) <> SIG_LOCAL then
  begin
    raise EZipException.Create(SZipBroken);
  end;

  FStream.Seek(GetU16(LLocal, 26) + GetU16(LLocal, 28), soCurrent);
  { the sizes are what the archive says: not more packed bytes than the file has left, and not more unpacked than
    deflate can make of them (1032 to 1) - a few hundred crafted bytes asked for 4 GB before anything was read }
  if (Int64(LHeader.CompressedSize) > FStream.Size - FStream.Position) or
    ((LHeader.CompressionMethod = Ord(zcDeflate)) and
     (Int64(LHeader.UncompressedSize) > Int64(LHeader.CompressedSize) * 1032 + 64)) or
    ((LHeader.CompressionMethod = Ord(zcStored)) and (LHeader.UncompressedSize <> LHeader.CompressedSize)) then
  begin
    raise EZipException.Create(SZipBroken);
  end;

  var LShownName := if AShownName = '' then LName else AShownName;
  var LStep: TStepProc := nil;
  if Assigned(FOnProgress) then
  begin
    LStep := procedure(APosition: Int64)
      begin
        Progress(LShownName, LHeader, APosition);
      end;
  end;

  var LPacked := ReadExact(FStream, LHeader.CompressedSize);
  if LHeader.CompressionMethod = Ord(zcStored) then
  begin
    Result := LPacked;
  end
  else if not InflateBytes(LPacked, LHeader.UncompressedSize, LStep, Result) then
  begin
    raise EZipException.CreateFmt(SZipDataError, [LName]);
  end;

  if Crc32Of(Result) <> LHeader.CRC32 then
  begin
    raise EZipException.CreateFmt(SZipCrcError, [LName]);
  end;

  Progress(LShownName, LHeader, LHeader.UncompressedSize);
end;

procedure TZipFile.Read(AIndex: Integer; out ABytes: TBytes);
begin
  ABytes := ReadData(AIndex);
end;

procedure TZipFile.Read(const AFileName: string; out ABytes: TBytes);
begin
  var LIndex := IndexOf(AFileName);
  if LIndex < 0 then
  begin
    raise EZipException.CreateFmt(SZipFileNameNotFound, [AFileName]);
  end;

  ABytes := ReadData(LIndex);
end;

procedure TZipFile.Read(AIndex: Integer; out AStream: TStream; out ALocalHeader: TZipHeader);
begin
  var LData := ReadData(AIndex);
  ALocalHeader := FFiles[AIndex];
  AStream := TBytesStream.Create(LData);
end;

procedure TZipFile.Read(const AFileName: string; out AStream: TStream; out ALocalHeader: TZipHeader);
begin
  var LIndex := IndexOf(AFileName);
  if LIndex < 0 then
  begin
    raise EZipException.CreateFmt(SZipFileNameNotFound, [AFileName]);
  end;

  Read(LIndex, AStream, ALocalHeader);
end;

function TZipFile.TargetOf(AIndex: Integer; const APath: string; ACreateSubdirs: Boolean): string;
begin
  CheckReading;
  CheckIndex(AIndex);
  var LName := StringReplace(DecodeName(FFiles[AIndex]), '/', PathDelim, [rfReplaceAll]);
  if not ACreateSubdirs then
  begin
    LName := ExtractFileName(LName);
  end;

  { an entry must not leave the folder (..\ in its name) }
  var LRoot := IncludeTrailingPathDelimiter(ExpandFileName(APath));
  Result := ExpandFileName(LRoot + LName);
  if not SameText(Copy(Result, 1, Length(LRoot)), LRoot) then
  begin
    raise EZipException.Create(SZipBroken);
  end;
end;

procedure TZipFile.Extract(AIndex: Integer; const APath: string; ACreateSubdirs: Boolean);
begin
  var LTarget := TargetOf(AIndex, APath, ACreateSubdirs);
  var LData := ReadData(AIndex, LTarget);
  if LTarget[Length(LTarget)] = PathDelim then
  begin
    ForceDirectories(LTarget);
    Exit;
  end;

  ForceDirectories(ExtractFilePath(LTarget));
  var LStream := TFileStream.Create(LTarget, fmCreate);
  try
    if Length(LData) > 0 then
    begin
      LStream.WriteBuffer(LData[0], Length(LData));
    end;
  finally
    LStream.Free;
  end;
end;

procedure TZipFile.Extract(const AFileName: string; const APath: string; ACreateSubdirs: Boolean);
begin
  var LIndex := IndexOf(AFileName);
  if LIndex < 0 then
  begin
    raise EZipException.CreateFmt(SZipFileNameNotFound, [AFileName]);
  end;

  Extract(LIndex, APath, ACreateSubdirs);
end;

procedure TZipFile.ExtractAll(const APath: string);
begin
  for var I := 0 to FCount - 1 do
  begin
    Extract(I, APath, True);
  end;
end;
{$ENDREGION}

end.
