/// <summary>
///   비암호용 고속 해시와 MD5 파일 해시의 겉면 — 구현은 System.Hash.* 유닛에 한 벌만 있다.
///     해시테이블·체크섬·중복제거·캐시 키 용도. 암호용이 아님(역상/충돌 저항 보장 X — 암호는 System.Hash.Crypto).
///     xxHash64(기본)·FNV-1a 64/32·CRC32(IEEE)·CRC32C(Castagnoli) + 해시 결합.
///     MD5(TMD5/TMD5Value)도 포함 — 단 체크섬·파일 지문·변경 감지용(보안 금지). 멀티코어 파일 해싱 지원.
/// </summary>
/// <remarks>새 코드는 System.Hash.* 유닛(System.Hash.NonCrypto.*·System.Hash.Crypto*·System.Hash.IO)을 바로 쓴다. 이 유닛은 기존 호출부가
///   그대로 컴파일되도록 이름을 잇는 겉면이다.</remarks>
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
  ///   비암호 고속 해시(클래스 메서드 전용).
  /// </summary>
  THashExt = class
  public
    // ===== xxHash64 (기본 64비트, 고속·고품질) =====
    /// <summary>AData에서 ALen 바이트를 읽어 시드 ASeed로 계산한 xxHash64.</summary>
    class function XXHash64(const AData; ALen: NativeInt; ASeed: UInt64 = 0): UInt64; overload; static;
    /// <summary>바이트 배열 전체의 xxHash64(시드 ASeed).</summary>
    class function XXHash64(const ABytes: TBytes; ASeed: UInt64 = 0): UInt64; overload; static;
    /// <summary>문자열의 UTF-16 코드 단위 바이트를 시드 ASeed로 해시한 xxHash64.</summary>
    class function XXHash64(const AStr: string; ASeed: UInt64 = 0): UInt64; overload; static;

    // ===== FNV-1a (작은 키에 단순·빠름) =====
    /// <summary>AData에서 ALen 바이트를 읽어 계산한 64비트 FNV-1a 해시.</summary>
    class function Fnv1a64(const AData; ALen: NativeInt): UInt64; overload; static;
    /// <summary>문자열의 UTF-16 코드 단위 바이트를 해시한 64비트 FNV-1a 값. 빈 문자열이면 오프셋 기준값.</summary>
    class function Fnv1a64(const AStr: string): UInt64; overload; static;
    /// <summary>AData에서 ALen 바이트를 읽어 계산한 32비트 FNV-1a 해시.</summary>
    class function Fnv1a32(const AData; ALen: NativeInt): Cardinal; overload; static;
    /// <summary>문자열의 UTF-16 코드 단위 바이트를 해시한 32비트 FNV-1a 값. 빈 문자열이면 오프셋 기준값.</summary>
    class function Fnv1a32(const AStr: string): Cardinal; overload; static;

    // ===== CRC (체크섬·무결성) =====
    /// <summary>
    ///   CRC32(IEEE 802.3, zlib 호환). AInit=이어쓰기용 직전값.
    /// </summary>
    class function Crc32(const AData; ALen: NativeInt; AInit: Cardinal = 0): Cardinal; overload; static;
    /// <summary>바이트 배열의 IEEE CRC32. 직전 체크섬을 AInit으로 넘겨 이어서 계산할 수 있다. 빈 배열이면 AInit을 반환한다.</summary>
    class function Crc32(const ABytes: TBytes; AInit: Cardinal = 0): Cardinal; overload; static;
    /// <summary>
    ///   CRC32C(Castagnoli, iSCSI/네트워크).
    /// </summary>
    class function Crc32C(const AData; ALen: NativeInt; AInit: Cardinal = 0): Cardinal; overload; static;
    /// <summary>바이트 배열의 Castagnoli CRC32C. 직전 체크섬을 AInit으로 넘겨 이어서 계산할 수 있다. 빈 배열이면 AInit을 반환한다.</summary>
    class function Crc32C(const ABytes: TBytes; AInit: Cardinal = 0): Cardinal; overload; static;

    // ===== 편의 / 결합 =====
    /// <summary>
    ///   기본 64비트 해시(string → xxHash64).
    /// </summary>
    class function Hash64(const AStr: string): UInt64; overload; static;
    /// <summary>바이트 배열 전체를 시드 0으로 해시한 xxHash64.</summary>
    class function Hash64(const ABytes: TBytes): UInt64; overload; static;
    /// <summary>
    ///   해시 결합(여러 필드를 하나의 해시로, boost::hash_combine 식).
    /// </summary>
    class function Combine(ASeed, AValue: UInt64): UInt64; static;
  end;

  /// <summary>16바이트 MD5 다이제스트.</summary>
  TMD5Digest = TDigest16;
  PMD5Digest = ^TMD5Digest;

  /// <summary>
  /// 스트리밍 MD5 계산기(값 타입). Init → Update(여러 번) → Final 순으로 사용한다.
  /// 파일을 통째로 메모리에 올리지 않고 청크 단위로 Update 할 수 있다.
  /// ※ 보안용 아님(충돌 공격 취약) — 변경 감지·중복 제거·체크섬 등 비보안 용도로만.
  /// </summary>
  TMD5Value = System.Hash.Crypto.MD5.TMD5Value;

  /// <summary>MD5 해시 헬퍼(클래스 메서드 모음). 상태 없음.</summary>
  TMD5 = class
  public
    /// <summary>메모리 블록의 MD5 다이제스트.</summary>
    class function HashData(const AData; ASize: NativeInt): TMD5Digest; static;
    /// <summary>바이트 배열의 MD5 다이제스트.</summary>
    class function HashBytes(const ABytes: TBytes): TMD5Digest; static;
    /// <summary>문자열(UTF-8 인코딩)의 MD5 다이제스트.</summary>
    class function HashString(const AStr: string): TMD5Digest; static;
    /// <summary>스트림(현재 위치~끝)의 MD5 다이제스트. 청크 단위로 읽는다.</summary>
    class function HashStream(const AStream: TStream): TMD5Digest; static;
    /// <summary>파일의 MD5 다이제스트. 메모리에 통째로 올리지 않고 청크로 읽는다.</summary>
    /// <exception cref="EFOpenError">파일을 열 수 없으면 발생</exception>
    class function HashFile(const AFileName: string): TMD5Digest; static;

    /// <summary>다이제스트를 소문자 16진 문자열(32자)로 변환한다.</summary>
    class function ToHex(const ADigest: TMD5Digest): string; static;
    /// <summary>파일의 MD5 를 소문자 16진 문자열로 반환한다(버전관리 변경 감지에 편리).</summary>
    class function HashFileHex(const AFileName: string): string; static;

    /// <summary>
    ///   여러 파일을 멀티코어로 동시에 해시한다(버전관리 변경 감지 핫패스).
    ///   각 파일은 워커 스레드에서 독립적으로 처리되며, 결과 순서는 입력과 동일하다.
    /// </summary>
    /// <param name="AFileNames">해시할 파일 경로 목록</param>
    /// <param name="AWorkers">워커 수(0 이면 CPU 코어 수). 파일이 1개면 단일 처리</param>
    /// <returns>입력과 같은 순서의 다이제스트 배열</returns>
    /// <exception cref="EFOpenError">어느 파일이든 열 수 없으면 발생(병합 예외로 전파)</exception>
    class function HashFiles(const AFileNames: TArray<string>; AWorkers: Integer = 0): TArray<TMD5Digest>; static;
    /// <summary>HashFiles 의 16진 문자열 버전.</summary>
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
