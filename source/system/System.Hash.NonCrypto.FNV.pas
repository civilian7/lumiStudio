/// <summary>
///   FNV-1a 32/64-bit: non-cryptographic. Use it to put short keys (identifiers, paths, column names) in a hash
///   table. Simple and fast on short keys, but slow on long input since it is byte by byte; use XXH3 for long input.
/// </summary>
/// <remarks>
///   Same algorithm and same initial values as THashFNV1a32/THashFNV1a64 of RTL System.Hash. The RTL
///   <c>GetHashValue(const AData; ALength; AInitialValue)</c> equals <c>HashFnv1a32(AData, ALength, AInitialValue)</c>,
///   <c>GetHashValue(string)</c> hashes the UTF-16 bytes of the string (<c>Length * SizeOf(Char)</c>), and
///   <c>GetHashValue(RawByteString)</c> hashes the raw bytes. Calling RTL <c>Update</c> repeatedly is the same as
///   passing the previous value as AInit (same as the hash of the concatenated input).
///   Warning: RTL GetHashString gives 8 uppercase hex digits, and GetHashBytes and HashAsBytes give the value
///   little-endian.
/// </remarks>
unit System.Hash.NonCrypto.FNV;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

const
  /// <summary>FNV-1a 32-bit offset basis.</summary>
  FNV1A32_OFFSET = UInt32(2166136261);
  /// <summary>FNV-1a 64-bit offset basis.</summary>
  FNV1A64_OFFSET = UInt64(14695981039346656037);

/// <summary>32-bit FNV-1a of ALen bytes of AData. Pass the previous value in AInit to continue.</summary>
function HashFnv1a32(const AData; ALen: NativeInt; AInit: UInt32 = FNV1A32_OFFSET): UInt32;
/// <summary>64-bit FNV-1a of ALen bytes of AData. Pass the previous value in AInit to continue.</summary>
function HashFnv1a64(const AData; ALen: NativeInt; AInit: UInt64 = FNV1A64_OFFSET): UInt64;

implementation

const
  FNV32_PRIME = UInt32(16777619);
  FNV64_PRIME = UInt64(1099511628211);

function HashFnv1a32(const AData; ALen: NativeInt; AInit: UInt32): UInt32;
var
  LP: PByte;
  LEnd: PByte;
begin
  Result := AInit;
  LP := @AData;
  LEnd := LP + ALen;
  while LP < LEnd do
  begin
    Result := (Result xor LP^) * FNV32_PRIME;
    Inc(LP);
  end;
end;

function HashFnv1a64(const AData; ALen: NativeInt; AInit: UInt64): UInt64;
var
  LP: PByte;
  LEnd: PByte;
begin
  Result := AInit;
  LP := @AData;
  LEnd := LP + ALen;
  while LP < LEnd do
  begin
    Result := (Result xor LP^) * FNV64_PRIME;
    Inc(LP);
  end;
end;

end.
