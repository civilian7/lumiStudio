/// <summary>
///   RTL adapter of System.Hash.*: connects TBytes, strings (UTF-8), streams and files to the core hash units.
/// </summary>
/// <remarks>
///   The core units (<c>System.Hash.Crypto*</c>, <c>System.Hash.NonCrypto.*</c>) use only System and raise no
///   exceptions. This unit is the only place using System.SysUtils and System.Classes, and it raises
///   EArgumentException on invalid arguments.
///   Strings are always hashed as UTF-8 bytes (same as the string overloads of RTL System.Hash).
/// </remarks>
unit System.Hash.IO;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Hash.Crypto;
{$ENDREGION}

type
  /// <summary>Class methods that hash RTL values (TBytes, string, TStream, file). Stateless.</summary>
  THashIO = class
  public
    { ── Digest ── }
    /// <summary>Digest of a byte array.</summary>
    class function Digest(AAlgo: TDigestAlgo; const AData: TBytes): TBytes; static;
    /// <summary>Digest of a string (UTF-8).</summary>
    class function DigestString(AAlgo: TDigestAlgo; const AText: string): TBytes; static;
    /// <summary>Digest of a byte array as lowercase hex.</summary>
    class function DigestHex(AAlgo: TDigestAlgo; const AData: TBytes): string; static;
    /// <summary>Digest of a string (UTF-8) as lowercase hex.</summary>
    class function DigestStringHex(AAlgo: TDigestAlgo; const AText: string): string; static;
    /// <summary>Digest of a stream from the current position to the end. Reads 1MB at a time.</summary>
    class function DigestStream(AAlgo: TDigestAlgo; AStream: TStream): TBytes; static;
    /// <summary>Digest of a file. Reads in pieces instead of loading it whole.</summary>
    /// <exception cref="EFOpenError">The file cannot be opened</exception>
    class function DigestFile(AAlgo: TDigestAlgo; const AFileName: string): TBytes; static;
    /// <summary>Digest of a file as lowercase hex.</summary>
    /// <exception cref="EFOpenError">The file cannot be opened</exception>
    class function DigestFileHex(AAlgo: TDigestAlgo; const AFileName: string): string; static;

    { ── HMAC·KDF ── }
    /// <summary>HMAC.</summary>
    class function Hmac(AAlgo: TDigestAlgo; const AKey, AData: TBytes): TBytes; static;
    /// <summary>HMAC: key and message as UTF-8.</summary>
    class function HmacString(AAlgo: TDigestAlgo; const AKey, AText: string): TBytes; static;
    /// <summary>HMAC as lowercase hex.</summary>
    class function HmacHex(AAlgo: TDigestAlgo; const AKey, AData: TBytes): string; static;
    /// <summary>PBKDF2-HMAC.</summary>
    /// <exception cref="EArgumentException">Iterations less than 1 or length less than 1</exception>
    class function Pbkdf2(AAlgo: TDigestAlgo; const APassword, ASalt: TBytes; AIterations, ADkLen: Integer): TBytes; static;
    /// <summary>HKDF (RFC 5869).</summary>
    /// <exception cref="EArgumentException">The length is negative or exceeds 255 × the digest length</exception>
    class function Hkdf(AAlgo: TDigestAlgo; const AIkm, ASalt, AInfo: TBytes; ALen: Integer): TBytes; static;

    { ── Non-cryptographic ── }
    /// <summary>CRC-32 (IEEE, same as zlib). Pass the previous result in AInit to continue.</summary>
    class function Crc32(const AData: TBytes; AInit: Cardinal = 0): Cardinal; static;
    /// <summary>CRC-32 of a stream from the current position to the end.</summary>
    class function Crc32Stream(AStream: TStream): Cardinal; static;
    /// <summary>CRC-32 of a file.</summary>
    /// <exception cref="EFOpenError">The file cannot be opened</exception>
    class function Crc32File(const AFileName: string): Cardinal; static;
    /// <summary>CRC-32C (Castagnoli). Pass the previous result in AInit to continue.</summary>
    class function Crc32C(const AData: TBytes; AInit: Cardinal = 0): Cardinal; static;
    /// <summary>xxHash64.</summary>
    class function XXH64(const AData: TBytes; ASeed: UInt64 = 0): UInt64; static;
    /// <summary>xxHash64 (seed 0) of a file.</summary>
    /// <exception cref="EFOpenError">The file cannot be opened</exception>
    class function XXH64File(const AFileName: string): UInt64; static;

    { ── Conversion ── }
    /// <summary>Lowercase hex.</summary>
    class function ToHex(const AData: TBytes): string; static;
    /// <summary>Hex (case-insensitive) to bytes.</summary>
    /// <exception cref="EConvertError">Odd length or a non-hex character</exception>
    class function FromHex(const AHex: string): TBytes; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysConst,
  System.RTLConsts,
  System.Hash.Base,
  System.Hash.NonCrypto.CRC,
  System.Hash.NonCrypto.XXHash;
{$ENDREGION}

const
  READ_CHUNK = 1024 * 1024;

{ THashIO }

class function THashIO.Digest(AAlgo: TDigestAlgo; const AData: TBytes): TBytes;
begin
  Result := TDigest.HashBytes(AAlgo, AData);
end;

class function THashIO.DigestString(AAlgo: TDigestAlgo; const AText: string): TBytes;
begin
  Result := TDigest.HashBytes(AAlgo, TEncoding.UTF8.GetBytes(AText));
end;

class function THashIO.DigestHex(AAlgo: TDigestAlgo; const AData: TBytes): string;
begin
  Result := HashToHex(Digest(AAlgo, AData));
end;

class function THashIO.DigestStringHex(AAlgo: TDigestAlgo; const AText: string): string;
begin
  Result := HashToHex(DigestString(AAlgo, AText));
end;

class function THashIO.DigestStream(AAlgo: TDigestAlgo; AStream: TStream): TBytes;
var
  LCtx: TDigest;
  LBuf: TBytes;
  LRead: Integer;
begin
  LCtx.Init(AAlgo);
  SetLength(LBuf, READ_CHUNK);
  repeat
    LRead := AStream.Read(LBuf[0], READ_CHUNK);
    if LRead > 0 then
    begin
      LCtx.Update(LBuf[0], LRead);
    end;
  until LRead <= 0;

  Result := LCtx.Final;
end;

class function THashIO.DigestFile(AAlgo: TDigestAlgo; const AFileName: string): TBytes;
var
  LStream: TFileStream;
begin
  LStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    Result := DigestStream(AAlgo, LStream);
  finally
    LStream.Free;
  end;
end;

class function THashIO.DigestFileHex(AAlgo: TDigestAlgo; const AFileName: string): string;
begin
  Result := HashToHex(DigestFile(AAlgo, AFileName));
end;

class function THashIO.Hmac(AAlgo: TDigestAlgo; const AKey, AData: TBytes): TBytes;
begin
  Result := THmac.MacBytes(AAlgo, AKey, AData);
end;

class function THashIO.HmacString(AAlgo: TDigestAlgo; const AKey, AText: string): TBytes;
begin
  Result := THmac.MacBytes(AAlgo, TEncoding.UTF8.GetBytes(AKey), TEncoding.UTF8.GetBytes(AText));
end;

class function THashIO.HmacHex(AAlgo: TDigestAlgo; const AKey, AData: TBytes): string;
begin
  Result := HashToHex(Hmac(AAlgo, AKey, AData));
end;

class function THashIO.Pbkdf2(AAlgo: TDigestAlgo; const APassword, ASalt: TBytes; AIterations, ADkLen: Integer): TBytes;
begin
  if (AIterations < 1) or (ADkLen < 1) then
  begin
    raise EArgumentException.Create(SArgumentOutOfRange);
  end;

  Result := Pbkdf2Hmac(AAlgo, APassword, ASalt, Cardinal(AIterations), ADkLen);
end;

class function THashIO.Hkdf(AAlgo: TDigestAlgo; const AIkm, ASalt, AInfo: TBytes; ALen: Integer): TBytes;
begin
  if (ALen < 0) or (ALen > 255 * TDigest.DigestSize(AAlgo)) then
  begin
    raise EArgumentException.Create(SArgumentOutOfRange);
  end;

  Result := System.Hash.Crypto.Hkdf(AAlgo, AIkm, ASalt, AInfo, ALen);
end;

class function THashIO.Crc32(const AData: TBytes; AInit: Cardinal): Cardinal;
begin
  if Length(AData) = 0 then
  begin
    Result := AInit;
  end
  else
  begin
    Result := HashCrc32(AData[0], Length(AData), AInit);
  end;
end;

class function THashIO.Crc32Stream(AStream: TStream): Cardinal;
var
  LBuf: TBytes;
  LRead: Integer;
begin
  Result := 0;
  SetLength(LBuf, READ_CHUNK);
  repeat
    LRead := AStream.Read(LBuf[0], READ_CHUNK);
    if LRead > 0 then
    begin
      Result := HashCrc32(LBuf[0], LRead, Result);
    end;
  until LRead <= 0;
end;

class function THashIO.Crc32File(const AFileName: string): Cardinal;
var
  LStream: TFileStream;
begin
  LStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    Result := Crc32Stream(LStream);
  finally
    LStream.Free;
  end;
end;

class function THashIO.Crc32C(const AData: TBytes; AInit: Cardinal): Cardinal;
begin
  if Length(AData) = 0 then
  begin
    Result := AInit;
  end
  else
  begin
    Result := HashCrc32C(AData[0], Length(AData), AInit);
  end;
end;

class function THashIO.XXH64(const AData: TBytes; ASeed: UInt64): UInt64;
var
  LDummy: Byte;
begin
  if Length(AData) = 0 then
  begin
    LDummy := 0;
    Result := HashXXH64(LDummy, 0, ASeed);
  end
  else
  begin
    Result := HashXXH64(AData[0], Length(AData), ASeed);
  end;
end;

class function THashIO.XXH64File(const AFileName: string): UInt64;
var
  LStream: TFileStream;
  LCtx: TXXH64;
  LBuf: TBytes;
  LRead: Integer;
begin
  LStream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    LCtx.Init(0);
    SetLength(LBuf, READ_CHUNK);
    repeat
      LRead := LStream.Read(LBuf[0], READ_CHUNK);
      if LRead > 0 then
      begin
        LCtx.Update(LBuf[0], LRead);
      end;
    until LRead <= 0;

    Result := LCtx.Final;
  finally
    LStream.Free;
  end;
end;

class function THashIO.ToHex(const AData: TBytes): string;
begin
  Result := HashToHex(AData);
end;

class function THashIO.FromHex(const AHex: string): TBytes;
begin
  if not HashTryFromHex(AHex, Result) then
  begin
    raise EConvertError.Create(SInvalidInput);
  end;
end;

end.
