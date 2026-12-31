/// <summary>
///   Unified compression and archive facade.
///     [Compression] zlib/gzip/deflate = lumicompress.dll (zlib-ng, fast SIMD) first, RTL (System.ZLib) fallback without
///             the DLL: standard formats, so each can decompress the other's output.
///             zstd/brotli/lz4/lzma = dynamic binding to lumicompress.dll (fails gracefully without it).
///             Multicore (AThreads) is supported only for zstd/lzma (zlib-ng/lz4/brotli/RTL are single-threaded,
///             zlib-ng is SIMD accelerated).
///             Compress attaches a self-describing header (magic+algo+original length) so Decompress recognizes the
///             algorithm and size automatically.
///     [Archive] libarchive (lumicompress.dll, no dependencies, plain 7z/zip/tar): Writer/Reader are single-thread only.
/// </summary>
unit System.Compress;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.ZLib;
{$ENDREGION}

resourcestring
  SCodecNotAvailable = '%s 미탑재 — lumicompress.dll 필요';
  SCodecNotBuiltIn = '코덱 미포함(빌드): algo=%d';
  SCompressBoundFailed = 'LumiCompressBound 실패';
  SCompressFailed = 'LumiCompress 실패(algo=%d)';
  SDllNotAvailableForDecompress = 'lumicompress.dll 미탑재 — 해제 불가';
  SDecompressOutputLimitExceeded = '해제 출력 상한 초과(%d > %d)';
  SCompressedDataCorruptEmptyPayload = '압축 데이터 손상: 원본 길이가 %d 인데 payload 가 비어 있음';
  SDecompressFailed = 'LumiDecompress 실패(algo=%d)';
  SInvalidHeaderNotSCZ1 = '잘못된 헤더(SCZ1 아님)';
  SDecompressRawOutputLimitExceeded = 'DecompressRaw 출력 상한 초과(>%d)';
  SDllNotAvailable = 'lumicompress.dll 미탑재';
  SDecompressRawOutputLimitExceededRange = 'DecompressRaw 출력 상한 초과(%d > %d)';
  SDecompressRawFailed = 'DecompressRaw 실패(algo=%d)';
  SDecompressRawOutputLimitExceededStore = 'DecompressRaw 출력 상한 초과(store)';
  SArchiveCreateFailed = '아카이브 생성 실패: %s';
  SArchiveEntryAddFailed = '엔트리 추가 실패: %s';
  SArchiveFileAddFailed = '파일 추가 실패: %s';
  SArchiveFinalizeFailed = '아카이브 마무리 실패';
  SArchiveOpenFailed = '아카이브 열기 실패: %s';
  SEmptyBuffer = '빈 버퍼';
  SArchiveMemoryOpenFailed = '메모리 아카이브 열기 실패';
  SArchiveEntryReadError = '엔트리 읽기 오류';
  SArchiveDataReadError = '데이터 읽기 오류';
  SCompressNoMemory = '메모리가 부족합니다. 압축 수준이나 스레드 수를 낮춰 주세요.';
  SCompressReadFailed = '파일을 읽을 수 없습니다: %s';
  SCompressUnknownCipher = '지원하지 않는 암호 알고리즘입니다.';
  SCompressPasswordNeeded = '암호가 필요합니다.';
  SCompressCryptFailed = 'Windows 암호화 기능 오류 (0x%.8x)';

type
  /// <summary>
  ///   Supported algorithms.
  ///   Store=no compression,
  ///   Zlib/Gzip/Deflate=zlib-ng (DLL) first, RTL fallback,
  ///   the rest=lumicompress.dll.
  /// </summary>
  TCompressAlgo = (
    caStore,    // No compression (header only)
    caZlib,     // zlib-ng (DLL) first, RTL fallback: zlib container
    caGzip,     // zlib-ng (DLL) first, RTL fallback: gzip container
    caDeflate,  // zlib-ng (DLL) first, RTL fallback: raw deflate
    caZstd,     // Native
    caBrotli,   // Native
    caLz4,      // Native
    caLzma      // Native (xz)
  );

  /// <summary>Exception raised when a codec is unavailable or compression/decompression fails.</summary>
  ECompressError = class(Exception);

  /// <summary>Decompressed output exceeded the limit (compression bomb defense).</summary>
  /// <remarks>
  ///   Warning: a subclass to tell it apart from corrupt input: an HTTP server must answer the former with 413 and the
  ///   latter with 400. Raising the same <see cref="ECompressError"/> would require comparing message strings, which goes
  ///   silently wrong when the message or translation changes. Being a subclass, existing <c>on E: ECompressError</c>
  ///   handling still catches it.
  /// </remarks>
  ECompressLimitError = class(ECompressError);

  /// <summary>
  ///   Compression facade (class methods only).
  /// </summary>
  TCompress = class
  strict private
    class function CompressNative(const AData: TBytes; AAlgo: TCompressAlgo; ALevel, AThreads: Integer): TBytes; static;
    class function CompressRtl(const AData: TBytes; AAlgo: TCompressAlgo; ALevel: Integer): TBytes; static;
    class function DecompressNative(const APayload: TBytes; AAlgo: TCompressAlgo; AOrigLen: Int64): TBytes; static;
    class function DecompressNativeGrow(const APayload: TBytes; AAlgo: TCompressAlgo; AMaxOut: Int64 = 0): TBytes; static;
    class function DecompressRtl(const APayload: TBytes; AAlgo: TCompressAlgo; AOrigLen: Int64): TBytes; static;
    class function DecompressRtlAll(const APayload: TBytes; AAlgo: TCompressAlgo; AMaxOut: Int64 = 0): TBytes; static;
    class function NativeAlgoId(AAlgo: TCompressAlgo): Integer; static;
    class function NativeAvail(AAlgo: TCompressAlgo): Boolean; static;
  public
    /// <summary>
    ///   Whether the algorithm is usable in the current environment (for native ones, whether the DLL with the codec is present).
    /// </summary>
    class function Available(AAlgo: TCompressAlgo): Boolean; static;

    /// <summary>
    ///   Compresses. The result is a self-describing header (16B) + payload. ALevel=0 is the codec default.
    ///     AThreads: 1=single, 0=automatic (core count), N=N threads. Multicore only for zstd/lzma (ignored by lz4/brotli/RTL).
    ///     All calls are thread-safe (safe for concurrent calls: no shared mutable state).
    /// </summary>
    class function Compress(const AData: TBytes; AAlgo: TCompressAlgo; ALevel: Integer = 0; AThreads: Integer = 1): TBytes; static;
    /// <summary>
    ///   Compresses into a standard single stream (no SCZ1 header): compatible with external tools
    ///     (.gz/.zst/.xz/.br files as is). Decompress with DecompressRaw (specify the algo).
    /// </summary>
    class function CompressRaw(const AData: TBytes; AAlgo: TCompressAlgo; ALevel: Integer = 0; AThreads: Integer = 1): TBytes; static;
    /// <summary>
    ///   Compresses a UTF-8 string (convenience).
    /// </summary>
    class function CompressString(const AText: string; AAlgo: TCompressAlgo; ALevel: Integer = 0; AThreads: Integer = 1): TBytes; static;
    /// <summary>
    ///   Decompresses a Compress result. Recognizes the algorithm and original size from the header. thread-safe.
    /// </summary>
    class function Decompress(const AData: TBytes): TBytes; static;
    /// <summary>
    ///   Decompresses a standard single stream (external .gz/.zst/.xz etc.). The algorithm must be specified.
    /// </summary>
    class function DecompressRaw(const AData: TBytes; AAlgo: TCompressAlgo): TBytes; overload; static;
    /// <summary>
    ///   Decompresses a standard single stream with an output limit. If the decompressed output exceeds AMaxOut (>0),
    ///     stops before/during allocation with ECompressLimitError (a subclass of ECompressError) (compression bomb defense).
    ///     AMaxOut=0 means unlimited (2GB safety cap). Corrupt input raises ECompressError.
    /// </summary>
    /// <param name="AData">
    ///   Compressed data (raw stream)
    /// </param>
    /// <param name="AAlgo">
    ///   Compression algorithm
    /// </param>
    /// <param name="AMaxOut">
    ///   Decompressed output limit (bytes). 0=unlimited
    /// </param>
    /// <returns>
    ///   Decompressed bytes
    /// </returns>
    class function DecompressRaw(const AData: TBytes; AAlgo: TCompressAlgo; AMaxOut: Int64): TBytes; overload; static;
    /// <summary>
    ///   Decompresses a Compress result to a UTF-8 string (convenience).
    /// </summary>
    class function DecompressString(const AData: TBytes): string; static;
  end;

  /// <summary>
  ///   Archive format. safTar* is compressed tar (libarchive filter).
  /// </summary>
  TArchiveFormat = (
    safSevenZip,
    safZip,
    safTar,
    safTarGz,
    safTarZst,
    safTarXz
  );

  /// <summary>
  ///   Archive entry metadata.
  /// </summary>
  TArchiveEntry = record
    Name: string;
    Size: Int64;
  end;

  /// <summary>Exception raised when the archive feature is unavailable or creating, opening, reading or writing fails.</summary>
  EArchiveError = class(Exception);

  /// <summary>
  ///   Archive writing (file). Usage: Create → AddBuffer/AddFile … → Finish → Free.
  /// </summary>
  TArchiveWriter = class
  strict private
    FHandle: Pointer;
  public
    /// <summary>
    ///   Creates an archive file. ALevel=0 is the codec default level.
    /// </summary>
    constructor Create(const APath: string; AFormat: TArchiveFormat = safSevenZip; ALevel: Integer = 0);
    destructor Destroy; override;

    /// <summary>
    ///   Adds a memory buffer as an entry.
    /// </summary>
    procedure AddBuffer(const AName: string; const AData: TBytes);
    /// <summary>
    ///   Adds a disk file as an entry (AName).
    /// </summary>
    procedure AddFile(const AName, ASrcPath: string);
    /// <summary>
    ///   Finishes writing. Call once before Free.
    /// </summary>
    procedure Finish;
  end;

  /// <summary>
  ///   Archive reading. Usage: Open → while Next do ReadData … → Free.
  /// </summary>
  TArchiveReader = class
  strict private
    FCurSize: Int64;
    FHandle: Pointer;
  public
    /// <summary>
    ///   Opens an archive file.
    /// </summary>
    constructor CreateFromFile(const APath: string);
    /// <summary>
    ///   Opens from a memory buffer (no disk). AData is copied internally.
    /// </summary>
    constructor CreateFromMemory(const AData: TBytes);
    destructor Destroy; override;

    /// <summary>
    ///   Moves to the next entry. If it returns True AEntry is filled, False means the end.
    /// </summary>
    function Next(out AEntry: TArchiveEntry): Boolean;
    /// <summary>
    ///   Reads and returns the current entry data (right after Next).
    /// </summary>
    function ReadData: TBytes;
  end;

  /// <summary>
  ///   Convenience static methods.
  /// </summary>
  TArchive = class
  public
    /// <summary>
    ///   Whether libarchive (lumicompress.dll) is usable.
    /// </summary>
    class function  Available: Boolean; static;
    /// <summary>
    ///   Extracts a whole archive into a folder.
    /// </summary>
    class procedure ExtractAll(const AArchivePath, ADestDir: string); static;
  end;

implementation

{$REGION 'uses'}
uses
{$IFDEF MSWINDOWS}
  Winapi.Windows,
{$ENDIF}
  System.IOUtils,
  System.TypInfo,
  System.DllLoader,
  System.SafePaths,
  System.Lang;
{$ENDREGION}

{$REGION 'lumicompress.dll 동적 바인딩'}
const
  CompressDll = {$IFDEF MSWINDOWS}'lumicompress.dll'{$ELSE}'liblumicompress.so'{$ENDIF};   // the same name for 32/64 (32-bit is deployed in dll\win32)

  { libarchive 포맷 }
  FMT_7Z  = 1;
  FMT_ZIP = 2;
  FMT_TAR = 3;

  { libarchive 필터 }
  FLT_NONE = 0;
  FLT_GZIP = 1;
  FLT_ZSTD = 2;
  FLT_XZ   = 3;

type
  { 압축 함수 포인터 }
  TCompressBound = function(AAlgo, ASrcLen: Integer): Integer; stdcall;
  TCompressFn    = function(AAlgo, ALevel, AThreads: Integer; ASrc: Pointer; ASrcLen: Integer; ADst: Pointer; ADstCap: Integer): Integer; stdcall;
  TDecompressFn  = function(AAlgo: Integer; ASrc: Pointer; ASrcLen: Integer; ADst: Pointer; ADstCap: Integer): Integer; stdcall;
  THasAlgoFn     = function(AAlgo: Integer): Integer; stdcall;
  TOutSizeFn     = function(AAlgo: Integer; ASrc: Pointer; ASrcLen: Integer): Int64; stdcall;

  { libarchive 함수 포인터 }
  TArcCreateFile = function(APath: PWideChar; AFormat, AFilter, ALevel: Integer): Pointer; stdcall;
  TArcAddBuffer  = function(AHandle: Pointer; AName: PWideChar; AData: Pointer; ASize: Int64): Integer; stdcall;
  TArcAddFile    = function(AHandle: Pointer; AName, ASrcPath: PWideChar): Integer; stdcall;
  TArcFinish     = function(AHandle: Pointer): Integer; stdcall;
  TArcOpenFile   = function(APath: PWideChar): Pointer; stdcall;
  TArcOpenMem    = function(AData: Pointer; ASize: Int64): Pointer; stdcall;
  TArcNext       = function(AHandle: Pointer; ANameBuf: PWideChar; ANameBufLen: Integer; AOutSize: PInt64): Integer; stdcall;
  TArcReadData   = function(AHandle: Pointer; ABuf: Pointer; ABufCap: Int64): Int64; stdcall;
  TArcClose      = procedure(AHandle: Pointer); stdcall;

{ 함수 포인터는 initialization(유닛 로드 시 1회, 단일스레드)에서만 기록되고
  이후 읽기 전용 → 호출 시점 동기화 불필요. lazy 초기화 레이스 제거(thread-safe). }
var
  { 압축 포인터 }
  GCompressBound: TCompressBound = nil;
  GCompress: TCompressFn = nil;
  GDecompress: TDecompressFn = nil;
  GHasAlgo: THasAlgoFn = nil;
  GCodecOutSize: TOutSizeFn = nil;

  { 아카이브(libarchive) 포인터 }
  GArc_CreateFile: TArcCreateFile = nil;
  GArc_AddBuffer: TArcAddBuffer = nil;
  GArc_AddFile: TArcAddFile = nil;
  GArc_Finish: TArcFinish = nil;
  GArc_OpenFile: TArcOpenFile = nil;
  GArc_OpenMem: TArcOpenMem = nil;
  GArc_Next: TArcNext = nil;
  GArc_ReadData: TArcReadData = nil;
  GArc_Close: TArcClose = nil;

procedure LoadNative;
begin
  // 압축·아카이브 모두 같은 lumicompress.dll — LoadLibrary 1회
  var LDll := TDllLoader.Load(CompressDll);
  if LDll = 0 then
    Exit;

  // 압축 바인딩
  @GCompressBound := GetProcAddress(LDll, 'LumiCompressBound');
  @GCompress      := GetProcAddress(LDll, 'LumiCompress');
  @GDecompress    := GetProcAddress(LDll, 'LumiDecompress');
  @GHasAlgo       := GetProcAddress(LDll, 'LumiCompressHasAlgo');
  @GCodecOutSize  := GetProcAddress(LDll, 'LumiCodecOutSize');

  // 아카이브(libarchive) 바인딩
  @GArc_CreateFile := GetProcAddress(LDll, 'LumiArc_CreateFile');
  @GArc_AddBuffer  := GetProcAddress(LDll, 'LumiArc_AddBuffer');
  @GArc_AddFile    := GetProcAddress(LDll, 'LumiArc_AddFile');
  @GArc_Finish     := GetProcAddress(LDll, 'LumiArc_Finish');
  @GArc_OpenFile   := GetProcAddress(LDll, 'LumiArc_OpenFile');
  @GArc_OpenMem    := GetProcAddress(LDll, 'LumiArc_OpenMem');
  @GArc_Next       := GetProcAddress(LDll, 'LumiArc_Next');
  @GArc_ReadData   := GetProcAddress(LDll, 'LumiArc_ReadData');
  @GArc_Close      := GetProcAddress(LDll, 'LumiArc_Close');
end;

function MapLibFmt(AFormat: TArchiveFormat): Integer;
begin
  case AFormat of
    safZip: Result := FMT_ZIP;
    safTar, safTarGz, safTarZst, safTarXz: Result := FMT_TAR;
  else
    Result := FMT_7Z;
  end;
end;

function MapFilter(AFormat: TArchiveFormat): Integer;
begin
  case AFormat of
    safTarGz:
      Result := FLT_GZIP;
    safTarZst:
      Result := FLT_ZSTD;
    safTarXz:
      Result := FLT_XZ;
  else
    Result := FLT_NONE;
  end;
end;

{$ENDREGION}

{$REGION 'TCompress'}

const
  CMagic: array[0..3] of Byte = (Ord('S'), Ord('C'), Ord('Z'), Ord('1'));
  CHeaderSize = 16;

class function TCompress.NativeAlgoId(AAlgo: TCompressAlgo): Integer;
begin
  case AAlgo of
  caZstd:
    Result := 1;
  caBrotli:
    Result := 2;
  caLz4:
    Result := 3;
  caLzma:
    Result := 4;
  caDeflate:
    Result := 5;
  caZlib:
    Result := 6;
  caGzip:
    Result := 7;
  else
    Result := 0;
  end;
end;

class function TCompress.NativeAvail(AAlgo: TCompressAlgo): Boolean;
begin
  Result := Assigned(GCompress)
    and Assigned(GCompressBound)
    and Assigned(GHasAlgo)
    and (GHasAlgo(NativeAlgoId(AAlgo)) <> 0);
end;

class function TCompress.Available(AAlgo: TCompressAlgo): Boolean;
begin
  case AAlgo of
  caStore, caZlib, caGzip, caDeflate:
    Result := True;   // RTL — 항상 가능
  else
    Result := Assigned(GHasAlgo) and (GHasAlgo(NativeAlgoId(AAlgo)) <> 0);
  end;
end;

class function TCompress.CompressRtl(const AData: TBytes; AAlgo: TCompressAlgo; ALevel: Integer): TBytes;
var
  LWindowBits: Integer;
  LLevel: TZCompressionLevel;
begin
  case AAlgo of
  caGzip:
    LWindowBits := 31;    // gzip 컨테이너
  caDeflate:
    LWindowBits := -15;   // raw deflate
  else
    LWindowBits := 15;    // zlib 컨테이너
  end;

  if ALevel >= 9 then
    LLevel := zcMax
  else
  if ALevel >= 7 then
    LLevel := zcDefault
  else
  if ALevel >= 1 then
    LLevel := zcFastest
  else
    LLevel := zcDefault;

  var LOut := TBytesStream.Create;
  try
    var LZ := TZCompressionStream.Create(LOut, LLevel, LWindowBits);
    try
      if Length(AData) > 0 then
        LZ.WriteBuffer(AData[0], Length(AData));
    finally
      LZ.Free;   // flush
    end;
    Result := Copy(LOut.Bytes, 0, LOut.Size);
  finally
    LOut.Free;
  end;
end;

class function TCompress.DecompressRtl(const APayload: TBytes; AAlgo: TCompressAlgo; AOrigLen: Int64): TBytes;
var
  LWindowBits: Integer;
  LRead: Integer;
  LTotal: Integer;
begin
  case AAlgo of
  caGzip:
    LWindowBits := 31;
  caDeflate:
    LWindowBits := -15;
  else
    LWindowBits := 15;
  end;

  SetLength(Result, AOrigLen);
  if AOrigLen = 0 then
    Exit;

  var LIn := TBytesStream.Create(APayload);
  try
    var LZ := TZDecompressionStream.Create(LIn, LWindowBits);
    try
      LTotal := 0;
      while LTotal < AOrigLen do
      begin
        LRead := LZ.Read(Result[LTotal], Integer(AOrigLen) - LTotal);
        if LRead <= 0 then
          Break;
        Inc(LTotal, LRead);
      end;

      { 주의: 원본 길이에 못 미치면 잘린 입력이다 — 짧은 결과를 그대로 돌려주면 반쯤 쓰인 캐시·잘린 전송이 「성공」으로
        보여 데이터가 조용히 사라졌다(빈 payload 를 거절하는 것과 같은 판단). }
      if LTotal <> AOrigLen then
        raise ECompressError.Create(SRes(@SDecompressFailed, [NativeAlgoId(AAlgo)]));
    finally
      LZ.Free;
    end;
  finally
    LIn.Free;
  end;
end;

class function TCompress.CompressNative(const AData: TBytes; AAlgo: TCompressAlgo; ALevel, AThreads: Integer): TBytes;
begin
  if not (Assigned(GCompress) and Assigned(GCompressBound)) then
    raise ECompressError.Create(SRes(@SCodecNotAvailable, [GetEnumName(TypeInfo(TCompressAlgo), Ord(AAlgo))]));

  var LId := NativeAlgoId(AAlgo);
  if (Assigned(GHasAlgo)) and (GHasAlgo(LId) = 0) then
    raise ECompressError.Create(SRes(@SCodecNotBuiltIn, [LId]));

  if Length(AData) = 0 then
    Exit(nil);

  var LBound := GCompressBound(LId, Length(AData));
  if LBound <= 0 then
    raise ECompressError.Create(SRes(@SCompressBoundFailed));

  SetLength(Result, LBound);
  var LN := GCompress(LId, ALevel, AThreads, @AData[0], Length(AData), @Result[0], LBound);
  if LN < 0 then
    raise ECompressError.Create(SRes(@SCompressFailed, [LId]));

  SetLength(Result, LN);
end;

class function TCompress.DecompressNative(const APayload: TBytes; AAlgo: TCompressAlgo; AOrigLen: Int64): TBytes;
begin
  if not Assigned(GDecompress) then
    raise ECompressError.Create(SRes(@SDllNotAvailableForDecompress));

  // 네이티브 ADstCap 이 32-bit Integer 라 원본길이가 MaxInt 를 넘으면 narrowing 시 음수 truncation → 힙 오버플로.
  // 헤더의 원본길이는 신뢰할 수 없으므로 narrowing 전에 거부한다.
  if (AOrigLen > MaxInt) then
    raise ECompressLimitError.Create(SRes(@SDecompressOutputLimitExceeded, [AOrigLen, MaxInt]));

  SetLength(Result, AOrigLen);
  if AOrigLen = 0 then
    Exit;

  // 빈 payload 를 native 로 넘기면 @APayload[0] 가 nil 역참조 → 방어
  // 단, AOrigLen > 0(원본이 있어야 함)인데 payload 가 비어 있는 것은 정상 상황이 아니라 데이터 손상이다.
  // 조용히 빈 배열을 반환하면 무증상 데이터 소실이 되므로 다른 실패 경로(LN < 0)와 동일하게 raise 한다.
  if Length(APayload) = 0 then
    raise ECompressError.Create(SRes(@SCompressedDataCorruptEmptyPayload, [AOrigLen]));

  var LN := GDecompress(NativeAlgoId(AAlgo), @APayload[0], Length(APayload), @Result[0], Integer(AOrigLen));
  // 원본 길이에 못 미쳐도 실패다(DecompressRtl 과 같은 판단).
  if (LN < 0) or (LN <> AOrigLen) then
    raise ECompressError.Create(SRes(@SDecompressFailed, [NativeAlgoId(AAlgo)]));

  SetLength(Result, LN);
end;

class function TCompress.Compress(const AData: TBytes; AAlgo: TCompressAlgo; ALevel, AThreads: Integer): TBytes;
var
  LPayload: TBytes;
  LOrigLen: UInt64;
begin
  case AAlgo of
  caStore:
    LPayload := Copy(AData);
  caZlib, caGzip, caDeflate:
    if NativeAvail(AAlgo) then
      LPayload := CompressNative(AData, AAlgo, ALevel, AThreads)  // zlib-ng(고속), 표준 포맷
    else
      LPayload := CompressRtl(AData, AAlgo, ALevel);              // DLL 없으면 RTL 폴백
  else
    LPayload := CompressNative(AData, AAlgo, ALevel, AThreads);
  end;

  LOrigLen := Length(AData);
  SetLength(Result, CHeaderSize + Length(LPayload));
  Move(CMagic[0], Result[0], 4);
  Result[4] := Byte(Ord(AAlgo));
  Result[5] := Byte(ALevel and $FF);
  Result[6] := 0;
  Result[7] := 0;
  Move(LOrigLen, Result[8], 8);
  if Length(LPayload) > 0 then
    Move(LPayload[0], Result[CHeaderSize], Length(LPayload));
end;

class function TCompress.Decompress(const AData: TBytes): TBytes;
var
  LAlgo: TCompressAlgo;
  LOrigLen: UInt64;
  LPayload: TBytes;
begin
  if (Length(AData) < CHeaderSize) or
     (AData[0] <> CMagic[0]) or (AData[1] <> CMagic[1]) or
     (AData[2] <> CMagic[2]) or (AData[3] <> CMagic[3]) then
    raise ECompressError.Create(SRes(@SInvalidHeaderNotSCZ1));

  LAlgo := TCompressAlgo(AData[4]);
  Move(AData[8], LOrigLen, 8);
  // 헤더의 원본길이는 신뢰할 수 없다 — Int64→Integer narrowing(음수 truncation → 힙 오버플로)을
  // 막기 위해 모든 해제 경로 진입 전에 상한을 검증한다(DecompressRtl 은 자체 가드가 없다).
  if LOrigLen > MaxInt then
    raise ECompressLimitError.Create(SRes(@SDecompressOutputLimitExceeded, [LOrigLen, MaxInt]));

  LPayload := Copy(AData, CHeaderSize, Length(AData) - CHeaderSize);

  case LAlgo of
    caStore:
      Result := Copy(LPayload);
    caZlib, caGzip, caDeflate:
      { 표준 포맷이라 native(zlib-ng)/RTL 어느 쪽으로 압축됐든 상호 해제 가능 }
      if NativeAvail(LAlgo) then
        Result := DecompressNative(LPayload, LAlgo, Int64(LOrigLen))
      else
        Result := DecompressRtl(LPayload, LAlgo, Int64(LOrigLen));
  else
    Result := DecompressNative(LPayload, LAlgo, Int64(LOrigLen));
  end;
end;

class function TCompress.CompressString(const AText: string; AAlgo: TCompressAlgo; ALevel, AThreads: Integer): TBytes;
begin
  Result := Compress(TEncoding.UTF8.GetBytes(AText), AAlgo, ALevel, AThreads);
end;

class function TCompress.DecompressString(const AData: TBytes): string;
begin
  Result := TEncoding.UTF8.GetString(Decompress(AData));
end;

class function TCompress.CompressRaw(const AData: TBytes; AAlgo: TCompressAlgo; ALevel, AThreads: Integer): TBytes;
begin
  { 헤더 없이 코덱 원본 스트림만 — CompressNative/Rtl 출력이 곧 표준 스트림 }
  case AAlgo of
    caStore:
      Result := Copy(AData);
    caZlib, caGzip, caDeflate:
      if NativeAvail(AAlgo) then
        Result := CompressNative(AData, AAlgo, ALevel, AThreads)
      else
        Result := CompressRtl(AData, AAlgo, ALevel);
  else
    Result := CompressNative(AData, AAlgo, ALevel, AThreads);
  end;
end;

class function TCompress.DecompressRtlAll(const APayload: TBytes; AAlgo: TCompressAlgo; AMaxOut: Int64): TBytes;
var
  LBuf: TBytes;
  LRead: Integer;
  LWindowBits: Integer;
begin
  case AAlgo of
  caGzip:
    LWindowBits := 31;
  caDeflate:
    LWindowBits := -15;
  else
    LWindowBits := 15;
  end;

  SetLength(LBuf, 65536);

  var LIn := TBytesStream.Create(APayload);
  var LOut := TBytesStream.Create;
  try
    var LZ := TZDecompressionStream.Create(LIn, LWindowBits);
    try
      repeat
        LRead := LZ.Read(LBuf[0], Length(LBuf));
        if LRead > 0 then
        begin
          LOut.WriteBuffer(LBuf[0], LRead);
          // 출력 상한 초과 시 중단(압축 폭탄 방어). 스트리밍이라 누적 시점에 차단 가능.
          // 상한을 주지 않으면 문서대로 2GB(MaxInt) 에서 막는다 — 아니면 압축 폭탄이 메모리를 다 쓴다.
          if ((AMaxOut > 0) and (LOut.Size > AMaxOut)) or ((AMaxOut <= 0) and (LOut.Size > MaxInt)) then
            raise ECompressLimitError.Create(SRes(@SDecompressRawOutputLimitExceeded, [AMaxOut]));
        end;
      until LRead <= 0;
    finally
      LZ.Free;
    end;

    Result := Copy(LOut.Bytes, 0, LOut.Size);
  finally
    LIn.Free;
    LOut.Free;
  end;
end;

class function TCompress.DecompressNativeGrow(const APayload: TBytes; AAlgo: TCompressAlgo; AMaxOut: Int64): TBytes;
var
  LCap: Int64;
  LCeil: Int64;
  LN: Integer;
begin
  if not Assigned(GDecompress) then
    raise ECompressError.Create(SRes(@SDllNotAvailable));

  var LId := NativeAlgoId(AAlgo);
  if Length(APayload) = 0 then
    Exit(nil);

  // 출력 상한: AMaxOut>0 이면 그 값, 아니면 안전상한. 압축 폭탄 방어.
  // 네이티브 ADstCap 이 32-bit Integer 라 상한은 MaxInt 미만으로 강제(>=2GB 출력은 narrowing 시 음수 truncation → 힙 오버플로 위험).
  if (AMaxOut > 0) then
    LCeil := AMaxOut
  else
    LCeil := MaxInt;

  if (LCeil > MaxInt) then
    LCeil := MaxInt;

  { 1) 가능하면 원본 크기 질의(zstd 프레임) }
  var LSize: Int64 := -1;
  if Assigned(GCodecOutSize) then
    LSize := GCodecOutSize(LId, @APayload[0], Length(APayload));

  if LSize > 0 then
  begin
    if (LSize > LCeil) then   // 선언된 원본크기가 상한 초과 → 할당 전 거부(폭탄)
      raise ECompressLimitError.Create(SRes(@SDecompressRawOutputLimitExceededRange, [LSize, LCeil]));

    SetLength(Result, LSize);
    LN := GDecompress(LId, @APayload[0], Length(APayload), @Result[0], Integer(LSize));   // LSize <= LCeil <= MaxInt 보장됨
    if LN < 0 then
      raise ECompressError.Create(SRes(@SDecompressRawFailed, [LId]));

    SetLength(Result, LN);
    Exit;
  end;

  { 2) 미상 → grow-retry(-3=버퍼부족). 시작 추정 넉넉히. }
  LCap := Int64(Length(APayload)) * 8;
  if LCap < 65536 then
    LCap := 65536;

  if (LCap > LCeil) then
    LCap := LCeil;

  while LCap <= LCeil do
  begin
    SetLength(Result, LCap);
    LN := GDecompress(LId, @APayload[0], Length(APayload), @Result[0], Integer(LCap));   // LCap <= LCeil <= MaxInt 보장됨
    if LN >= 0 then
    begin
      SetLength(Result, LN);
      Exit;
    end;

    if LN <> -3 then
      raise ECompressError.Create(SRes(@SDecompressRawFailed, [LId]));

    if (LCap = LCeil) then
      Break;   // 이미 상한까지 시도함

    LCap := LCap * 2;
    if (LCap > LCeil) then
      LCap := LCeil;
  end;

  raise ECompressLimitError.Create(SRes(@SDecompressRawOutputLimitExceeded, [LCeil]));
end;

class function TCompress.DecompressRaw(const AData: TBytes; AAlgo: TCompressAlgo): TBytes;
begin
  Result := DecompressRaw(AData, AAlgo, 0);
end;

class function TCompress.DecompressRaw(const AData: TBytes; AAlgo: TCompressAlgo; AMaxOut: Int64): TBytes;
begin
  if Length(AData) = 0 then
    Exit(nil);

  case AAlgo of
    caStore:
      begin
        if (AMaxOut > 0) and (Int64(Length(AData)) > AMaxOut) then
          raise ECompressLimitError.Create(SRes(@SDecompressRawOutputLimitExceededStore));
        Result := Copy(AData);
      end;
    caZlib, caGzip, caDeflate:
      if NativeAvail(AAlgo) then
        Result := DecompressNativeGrow(AData, AAlgo, AMaxOut)   // -3 grow
      else
        Result := DecompressRtlAll(AData, AAlgo, AMaxOut);       // RTL 스트리밍
  else
    Result := DecompressNativeGrow(AData, AAlgo, AMaxOut);
  end;
end;

{$ENDREGION}

{$REGION 'TArchiveWriter'}

constructor TArchiveWriter.Create(const APath: string; AFormat: TArchiveFormat; ALevel: Integer);
begin
  inherited Create;

  if not Assigned(GArc_CreateFile) then
    raise EArchiveError.Create(SRes(@SDllNotAvailable));

  FHandle := GArc_CreateFile(PWideChar(APath), MapLibFmt(AFormat), MapFilter(AFormat), ALevel);
  if FHandle = nil then
    raise EArchiveError.Create(SRes(@SArchiveCreateFailed, [APath]));
end;

destructor TArchiveWriter.Destroy;
begin
  { GArc_Close 바인딩 확인 — 부분 로드된 DLL(CreateFile 은 있고 Close 는 없음)에서 nil 호출 AV 방지. }
  if (FHandle <> nil) and Assigned(GArc_Close) then
    GArc_Close(FHandle);

  inherited;
end;

procedure TArchiveWriter.AddBuffer(const AName: string; const AData: TBytes);
begin
  var LPtr: Pointer := nil;
  if Length(AData) > 0 then
    LPtr := @AData[0];

  if GArc_AddBuffer(FHandle, PWideChar(AName), LPtr, Length(AData)) < 0 then
    raise EArchiveError.Create(SRes(@SArchiveEntryAddFailed, [AName]));
end;

procedure TArchiveWriter.AddFile(const AName, ASrcPath: string);
begin
  if GArc_AddFile(FHandle, PWideChar(AName), PWideChar(ASrcPath)) < 0 then
    raise EArchiveError.Create(SRes(@SArchiveFileAddFailed, [ASrcPath]));
end;

procedure TArchiveWriter.Finish;
begin
  if GArc_Finish(FHandle) < 0 then
    raise EArchiveError.Create(SRes(@SArchiveFinalizeFailed));
end;

{$ENDREGION}

{$REGION 'TArchiveReader'}

constructor TArchiveReader.CreateFromFile(const APath: string);
begin
  inherited Create;

  if not Assigned(GArc_OpenFile) then
    raise EArchiveError.Create(SRes(@SDllNotAvailable));

  FHandle := GArc_OpenFile(PWideChar(APath));
  if FHandle = nil then
    raise EArchiveError.Create(SRes(@SArchiveOpenFailed, [APath]));
end;

constructor TArchiveReader.CreateFromMemory(const AData: TBytes);
begin
  inherited Create;

  if not Assigned(GArc_OpenMem) then
    raise EArchiveError.Create(SRes(@SDllNotAvailable));

  if Length(AData) = 0 then
    raise EArchiveError.Create(SRes(@SEmptyBuffer));

  FHandle := GArc_OpenMem(@AData[0], Length(AData));
  if FHandle = nil then
    raise EArchiveError.Create(SRes(@SArchiveMemoryOpenFailed));
end;

destructor TArchiveReader.Destroy;
begin
  { GArc_Close 바인딩 확인 — 부분 로드된 DLL 에서 nil 호출 AV 방지. }
  if (FHandle <> nil) and Assigned(GArc_Close) then
    GArc_Close(FHandle);

  inherited;
end;

function TArchiveReader.Next(out AEntry: TArchiveEntry): Boolean;
var
  LBuf: array[0..1023] of WideChar;
  LSize: Int64;
begin
  LBuf[0] := #0;
  LSize := 0;
  var LR := GArc_Next(FHandle, @LBuf[0], Length(LBuf), @LSize);
  if LR < 0 then
    raise EArchiveError.Create(SRes(@SArchiveEntryReadError));

  Result := LR = 1;
  if Result then
  begin
    AEntry.Name := LBuf;
    AEntry.Size := LSize;
    FCurSize := LSize;
  end;
end;

function TArchiveReader.ReadData: TBytes;
begin
  if FCurSize <= 0 then
    Exit(nil);

  SetLength(Result, FCurSize);
  var LGot := GArc_ReadData(FHandle, @Result[0], FCurSize);
  if LGot < 0 then
    raise EArchiveError.Create(SRes(@SArchiveDataReadError));

  SetLength(Result, LGot);
end;

{$ENDREGION}

{$REGION 'TArchive'}

class function TArchive.Available: Boolean;
begin
  Result := Assigned(GArc_OpenFile) and Assigned(GArc_CreateFile);
end;

class procedure TArchive.ExtractAll(const AArchivePath, ADestDir: string);
var
  LEntry: TArchiveEntry;
begin
  var LReader := TArchiveReader.CreateFromFile(AArchivePath);
  try
    // Zip Slip 방어: 추출 경로가 반드시 대상 폴더 하위에 머물도록 검증
    var LRoot := IncludeTrailingPathDelimiter(TPath.GetFullPath(ADestDir));
    while LReader.Next(LEntry) do
    begin
      var LData := LReader.ReadData;
      var LOut := TPath.Combine(ADestDir, LEntry.Name);

      // 정규화한 절대경로가 대상 루트로 시작하지 않으면 경로 탈출(`..`·절대경로 엔트리) → 건너뜀
      var LFull := TPath.GetFullPath(LOut);
      if not LFull.StartsWith(LRoot, True) then
      begin
        continue;
      end;

      { Windows 가 파일 이름으로 받지 않는 이름(장치 이름·a:b)은 바꾸고, 긴 경로도 쓴다 }
      LFull := LRoot + SafeRelativePath(Copy(LFull, Length(LRoot) + 1, MaxInt));
      if LEntry.Name.EndsWith('/') then
      begin
        ForceDirectories(LongPath(LFull));
        continue;
      end;
      ForceDirectories(LongPath(TPath.GetDirectoryName(LFull)));
      TFile.WriteAllBytes(LongPath(LFull), LData);
    end;
  finally
    LReader.Free;
  end;
end;

{$ENDREGION}

{$REGION 'resource strings'}

{ in the package compress, of its own (lumicompress.dll): it registers its strings itself }
var
  GResStrings: array[0..27] of TResStringItem;

procedure RegisterResStrings;
begin
  GResStrings[0].Res := @SCodecNotAvailable; GResStrings[0].Name := 'SCodecNotAvailable';
  GResStrings[1].Res := @SCodecNotBuiltIn; GResStrings[1].Name := 'SCodecNotBuiltIn';
  GResStrings[2].Res := @SCompressBoundFailed; GResStrings[2].Name := 'SCompressBoundFailed';
  GResStrings[3].Res := @SCompressFailed; GResStrings[3].Name := 'SCompressFailed';
  GResStrings[4].Res := @SDllNotAvailableForDecompress; GResStrings[4].Name := 'SDllNotAvailableForDecompress';
  GResStrings[5].Res := @SDecompressOutputLimitExceeded; GResStrings[5].Name := 'SDecompressOutputLimitExceeded';
  GResStrings[6].Res := @SCompressedDataCorruptEmptyPayload; GResStrings[6].Name := 'SCompressedDataCorruptEmptyPayload';
  GResStrings[7].Res := @SDecompressFailed; GResStrings[7].Name := 'SDecompressFailed';
  GResStrings[8].Res := @SInvalidHeaderNotSCZ1; GResStrings[8].Name := 'SInvalidHeaderNotSCZ1';
  GResStrings[9].Res := @SDecompressRawOutputLimitExceeded; GResStrings[9].Name := 'SDecompressRawOutputLimitExceeded';
  GResStrings[10].Res := @SDllNotAvailable; GResStrings[10].Name := 'SDllNotAvailable';
  GResStrings[11].Res := @SDecompressRawOutputLimitExceededRange; GResStrings[11].Name := 'SDecompressRawOutputLimitExceededRange';
  GResStrings[12].Res := @SDecompressRawFailed; GResStrings[12].Name := 'SDecompressRawFailed';
  GResStrings[13].Res := @SDecompressRawOutputLimitExceededStore; GResStrings[13].Name := 'SDecompressRawOutputLimitExceededStore';
  GResStrings[14].Res := @SArchiveCreateFailed; GResStrings[14].Name := 'SArchiveCreateFailed';
  GResStrings[15].Res := @SArchiveEntryAddFailed; GResStrings[15].Name := 'SArchiveEntryAddFailed';
  GResStrings[16].Res := @SArchiveFileAddFailed; GResStrings[16].Name := 'SArchiveFileAddFailed';
  GResStrings[17].Res := @SArchiveFinalizeFailed; GResStrings[17].Name := 'SArchiveFinalizeFailed';
  GResStrings[18].Res := @SArchiveOpenFailed; GResStrings[18].Name := 'SArchiveOpenFailed';
  GResStrings[19].Res := @SEmptyBuffer; GResStrings[19].Name := 'SEmptyBuffer';
  GResStrings[20].Res := @SArchiveMemoryOpenFailed; GResStrings[20].Name := 'SArchiveMemoryOpenFailed';
  GResStrings[21].Res := @SArchiveEntryReadError; GResStrings[21].Name := 'SArchiveEntryReadError';
  GResStrings[22].Res := @SArchiveDataReadError; GResStrings[22].Name := 'SArchiveDataReadError';
  GResStrings[23].Res := @SCompressNoMemory; GResStrings[23].Name := 'SCompressNoMemory';
  GResStrings[24].Res := @SCompressReadFailed; GResStrings[24].Name := 'SCompressReadFailed';
  GResStrings[25].Res := @SCompressUnknownCipher; GResStrings[25].Name := 'SCompressUnknownCipher';
  GResStrings[26].Res := @SCompressPasswordNeeded; GResStrings[26].Name := 'SCompressPasswordNeeded';
  GResStrings[27].Res := @SCompressCryptFailed; GResStrings[27].Name := 'SCompressCryptFailed';
  RegisterLangStrings('System.Compress', GResStrings);
end;

{$ENDREGION}

initialization
  RegisterResStrings;
  LoadNative;   // 유닛 로드 시 1회(단일스레드) — 이후 G* 포인터 읽기 전용(thread-safe)

finalization
  UnregisterLangStrings(GResStrings);

end.
