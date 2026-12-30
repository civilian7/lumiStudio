/// <summary>
///   Facade of fast non-cryptographic hashes and MD5 file hashing; the implementation exists once in System.Hash.*.
///     For hash tables, checksums, deduplication and cache keys. Not cryptographic (no preimage or collision
///     resistance guaranteed; for cryptography use System.Hash.Crypto).
///     xxHash64 (default), FNV-1a 64/32, CRC32 (IEEE), CRC32C (Castagnoli) + hash combining.
///     Also includes MD5 (TMD5/TMD5Value), but for checksums, file fingerprints and change detection (never for
///     security). Supports multicore file hashing.
/// </summary>
/// <remarks>New code uses the System.Hash.* units directly (System.Hash.NonCrypto.*, System.Hash.Crypto*,
///   System.Hash.IO). This unit is a facade linking names so existing callers compile as they are.</remarks>
unit System.HashExt;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Hash.Base,
  System.Hash.Crypto.MD5;
{$ENDREGION}

type
  /// <summary>
  ///   Fast non-cryptographic hashes (class methods only).
  /// </summary>
  THashExt = class
  public
    // ===== xxHash64 (default 64-bit, fast and high quality) =====
    /// <summary>xxHash64 of ALen bytes read from AData, computed with seed ASeed.</summary>
    class function XXHash64(const AData; ALen: NativeInt; ASeed: UInt64 = 0): UInt64; overload; static;
    /// <summary>xxHash64 (seed ASeed) of the whole byte array.</summary>
    class function XXHash64(const ABytes: TBytes; ASeed: UInt64 = 0): UInt64; overload; static;
    /// <summary>xxHash64 of the UTF-16 code unit bytes of a string, with seed ASeed.</summary>
    class function XXHash64(const AStr: string; ASeed: UInt64 = 0): UInt64; overload; static;

    // ===== FNV-1a (simple and fast for small keys) =====
    /// <summary>64-bit FNV-1a hash of ALen bytes read from AData.</summary>
    class function Fnv1a64(const AData; ALen: NativeInt): UInt64; overload; static;
    /// <summary>64-bit FNV-1a of the string's UTF-16 code unit bytes. The offset basis for an empty string.</summary>
    class function Fnv1a64(const AStr: string): UInt64; overload; static;
    /// <summary>32-bit FNV-1a hash of ALen bytes read from AData.</summary>
    class function Fnv1a32(const AData; ALen: NativeInt): Cardinal; overload; static;
    /// <summary>32-bit FNV-1a of the string's UTF-16 code unit bytes. The offset basis for an empty string.</summary>
    class function Fnv1a32(const AStr: string): Cardinal; overload; static;

    // ===== CRC (checksum and integrity) =====
    /// <summary>
    ///   CRC32 (IEEE 802.3, zlib compatible). AInit = previous value for continuation.
    /// </summary>
    class function Crc32(const AData; ALen: NativeInt; AInit: Cardinal = 0): Cardinal; overload; static;
    /// <summary>IEEE CRC32 of a byte array. Pass the previous checksum in AInit to continue. Returns AInit if empty.</summary>
    class function Crc32(const ABytes: TBytes; AInit: Cardinal = 0): Cardinal; overload; static;
    /// <summary>
    ///   CRC32C (Castagnoli, iSCSI/network).
    /// </summary>
    class function Crc32C(const AData; ALen: NativeInt; AInit: Cardinal = 0): Cardinal; overload; static;
    /// <summary>Castagnoli CRC32C of a byte array. Pass the previous checksum in AInit to continue. AInit if empty.</summary>
    class function Crc32C(const ABytes: TBytes; AInit: Cardinal = 0): Cardinal; overload; static;

    // ===== Convenience / combining =====
    /// <summary>
    ///   Default 64-bit hash (string → xxHash64).
    /// </summary>
    class function Hash64(const AStr: string): UInt64; overload; static;
    /// <summary>xxHash64 of the whole byte array with seed 0.</summary>
    class function Hash64(const ABytes: TBytes): UInt64; overload; static;
    /// <summary>
    ///   Hash combining (several fields into one hash, in the way of boost::hash_combine).
    /// </summary>
    class function Combine(ASeed, AValue: UInt64): UInt64; static;
  end;

  /// <summary>16-byte MD5 digest.</summary>
  TMD5Digest = TDigest16;
  PMD5Digest = ^TMD5Digest;

  /// <summary>
  /// Streaming MD5 calculator (value type). Use in the order Init → Update (many) → Final.
  /// Update in chunks without loading the whole file into memory.
  /// ※ Not for security (vulnerable to collision attacks): only for non-security uses such as change detection,
  /// deduplication and checksums.
  /// </summary>
  TMD5Value = System.Hash.Crypto.MD5.TMD5Value;

  /// <summary>MD5 hash helper (set of class methods). Stateless.</summary>
  TMD5 = class
  public
    /// <summary>MD5 digest of a memory block.</summary>
    class function HashData(const AData; ASize: NativeInt): TMD5Digest; static;
    /// <summary>MD5 digest of a byte array.</summary>
    class function HashBytes(const ABytes: TBytes): TMD5Digest; static;
    /// <summary>MD5 digest of a string (UTF-8 encoded).</summary>
    class function HashString(const AStr: string): TMD5Digest; static;
    /// <summary>MD5 digest of a stream (current position to end). Read in chunks.</summary>
    class function HashStream(const AStream: TStream): TMD5Digest; static;
    /// <summary>MD5 digest of a file. Read in chunks without loading it whole into memory.</summary>
    /// <exception cref="EFOpenError">Raised if the file cannot be opened</exception>
    class function HashFile(const AFileName: string): TMD5Digest; static;

    /// <summary>Converts a digest to a lowercase hex string (32 characters).</summary>
    class function ToHex(const ADigest: TMD5Digest): string; static;
    /// <summary>Returns a file's MD5 as a lowercase hex string (handy for change detection in version control).</summary>
    class function HashFileHex(const AFileName: string): string; static;

    /// <summary>
    ///   Hashes several files concurrently on multiple cores (hot path of change detection in version control).
    ///   Each file is processed independently on a worker thread, and results are in the same order as the input.
    /// </summary>
    /// <param name="AFileNames">List of file paths to hash</param>
    /// <param name="AWorkers">Number of workers (CPU core count if 0). A single file is processed singly</param>
    /// <returns>Array of digests in the same order as the input</returns>
    /// <exception cref="EFOpenError">Raised if any file cannot be opened (propagated as an aggregate exception)</exception>
    class function HashFiles(const AFileNames: TArray<string>; AWorkers: Integer = 0): TArray<TMD5Digest>; static;
    /// <summary>Hex string version of HashFiles.</summary>
    class function HashFilesHex(const AFileNames: TArray<string>; AWorkers: Integer = 0): TArray<string>; static;
  end;

implementation

{ 주의: 해시 결합은 정수 넘침(감아 돌기)이 곧 알고리즘이다 — 넘침 검사가 켜진 구성에서도 돌게 유닛 전체에서 끈다. }
{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}

{$REGION 'uses'}
uses
  System.Threading,
  System.Hash.NonCrypto.CRC,
  System.Hash.NonCrypto.FNV,
  System.Hash.NonCrypto.XXHash;
{$ENDREGION}

const
  FNV64_OFFSET = UInt64(14695981039346656037);
  FNV32_OFFSET = Cardinal(2166136261);
  // 파일/스트림 읽기 청크 크기(L1/L2 친화 + syscall 횟수 절충)
  MD5_READ_CHUNK = 1024 * 1024;

{$REGION 'THashExt'}
class function THashExt.XXHash64(const AData; ALen: NativeInt; ASeed: UInt64): UInt64;
begin
  Result := HashXXH64(AData, ALen, ASeed);
end;

class function THashExt.XXHash64(const ABytes: TBytes; ASeed: UInt64): UInt64;
begin
  if Length(ABytes) = 0 then
    Result := HashXXH64(Pointer(nil)^, 0, ASeed)
  else
    Result := HashXXH64(ABytes[0], Length(ABytes), ASeed);
end;

class function THashExt.XXHash64(const AStr: string; ASeed: UInt64): UInt64;
begin
  if AStr = '' then
    Result := HashXXH64(Pointer(nil)^, 0, ASeed)
  else
    Result := HashXXH64(AStr[1], Length(AStr) * SizeOf(Char), ASeed);
end;

class function THashExt.Fnv1a64(const AData; ALen: NativeInt): UInt64;
begin
  Result := HashFnv1a64(AData, ALen);
end;

class function THashExt.Fnv1a64(const AStr: string): UInt64;
begin
  if AStr = '' then
    Result := FNV64_OFFSET
  else
    Result := HashFnv1a64(AStr[1], Length(AStr) * SizeOf(Char));
end;

class function THashExt.Fnv1a32(const AData; ALen: NativeInt): Cardinal;
begin
  Result := HashFnv1a32(AData, ALen);
end;

class function THashExt.Fnv1a32(const AStr: string): Cardinal;
begin
  if AStr = '' then
    Result := FNV32_OFFSET
  else
    Result := HashFnv1a32(AStr[1], Length(AStr) * SizeOf(Char));
end;

class function THashExt.Crc32(const AData; ALen: NativeInt; AInit: Cardinal): Cardinal;
begin
  Result := HashCrc32(AData, ALen, AInit);
end;

class function THashExt.Crc32(const ABytes: TBytes; AInit: Cardinal): Cardinal;
begin
  if Length(ABytes) = 0 then
    Result := AInit
  else
    Result := HashCrc32(ABytes[0], Length(ABytes), AInit);
end;

class function THashExt.Crc32C(const AData; ALen: NativeInt; AInit: Cardinal): Cardinal;
begin
  Result := HashCrc32C(AData, ALen, AInit);
end;

class function THashExt.Crc32C(const ABytes: TBytes; AInit: Cardinal): Cardinal;
begin
  if Length(ABytes) = 0 then
    Result := AInit
  else
    Result := HashCrc32C(ABytes[0], Length(ABytes), AInit);
end;

class function THashExt.Hash64(const AStr: string): UInt64;
begin
  Result := XXHash64(AStr);
end;

class function THashExt.Hash64(const ABytes: TBytes): UInt64;
begin
  Result := XXHash64(ABytes);
end;

class function THashExt.Combine(ASeed, AValue: UInt64): UInt64;
begin
  // boost::hash_combine 64비트 변형(golden ratio 상수)
  Result := ASeed xor (AValue + UInt64($9E3779B97F4A7C15) + (ASeed shl 12) + (ASeed shr 4));
end;
{$ENDREGION}

{$REGION 'TMD5'}
class function TMD5.HashData(const AData; ASize: NativeInt): TMD5Digest;
begin
  Result := TMD5Value.Hash(AData, ASize);
end;

class function TMD5.HashBytes(const ABytes: TBytes): TMD5Digest;
begin
  Result := TMD5Value.HashBytes(ABytes);
end;

class function TMD5.HashString(const AStr: string): TMD5Digest;
begin
  Result := TMD5Value.HashBytes(TEncoding.UTF8.GetBytes(AStr));
end;

class function TMD5.HashStream(const AStream: TStream): TMD5Digest;
var
  LRead: NativeInt;
begin
  var LCtx: TMD5Value;
  LCtx.Init;

  var LBuf: TBytes;
  SetLength(LBuf, MD5_READ_CHUNK);
  repeat
    LRead := AStream.Read(LBuf[0], MD5_READ_CHUNK);
    if LRead > 0 then
    begin
      LCtx.Update(LBuf[0], LRead);
    end;
  until LRead <= 0;

  Result := LCtx.Final;
end;

class function TMD5.HashFile(const AFileName: string): TMD5Digest;
begin
  var LStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    Result := HashStream(LStream);
  finally
    LStream.Free;
  end;
end;

class function TMD5.ToHex(const ADigest: TMD5Digest): string;
begin
  Result := HashToHex(ADigest, SizeOf(ADigest));
end;

class function TMD5.HashFileHex(const AFileName: string): string;
begin
  Result := ToHex(HashFile(AFileName));
end;

class function TMD5.HashFiles(const AFileNames: TArray<string>; AWorkers: Integer): TArray<TMD5Digest>;
begin
  var LCount := Length(AFileNames);
  SetLength(Result, LCount);
  if LCount = 0 then
  begin
    Exit;
  end;

  if AWorkers <= 0 then
  begin
    AWorkers := TThread.ProcessorCount;
  end;

  // 단일 파일/워커 1개면 순차 처리
  if (AWorkers <= 1) or (LCount = 1) then
  begin
    for var I := 0 to LCount - 1 do
    begin
      Result[I] := HashFile(AFileNames[I]);
    end;

    Exit;
  end;

  // 클로저 캡처를 위해 var 블록 지역으로 복사(동일 배열 참조 — 스레드는 disjoint 인덱스만 기록)
  var LFiles := AFileNames;
  var LRes := Result;
  TParallel.For(0, LCount - 1,
    procedure(I: Integer)
    begin
      LRes[I] := HashFile(LFiles[I]);
    end);
end;

class function TMD5.HashFilesHex(const AFileNames: TArray<string>; AWorkers: Integer): TArray<string>;
begin
  var LDigests := HashFiles(AFileNames, AWorkers);
  SetLength(Result, Length(LDigests));
  for var I := 0 to High(LDigests) do
  begin
    Result[I] := ToHex(LDigests[I]);
  end;
end;
{$ENDREGION}

end.
