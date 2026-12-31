/// <summary>
///   Bob Jenkins lookup3 (hashlittle) 32-bit: a non-cryptographic hash table hash.
///   Gives the same values as THashBobJenkins of RTL System.Hash, so code moved from the RTL can use stored values as
///   they are.
/// </summary>
/// <remarks>
///   RTL correspondence: <c>THashBobJenkins.GetHashValue(const AData; ALength; AInitialValue)</c> =
///   <c>Integer(HashJenkins3(AData, ALength, UInt32(AInitialValue)))</c>, <c>GetHashValue(string)</c> = the
///   UTF-16 bytes of the string (<c>Length * SizeOf(Char)</c>) with AInit 0.
///   Warning: calling RTL <c>Update</c> repeatedly passes the previous hash as the initial value of the next
///   piece, which is different from the hash of the concatenated input. To reproduce that value, call
///   <c>HashJenkins3(piece, length, previous)</c> for each piece.
///   Warning: RTL GetHashBytes and HashAsBytes give the value as 4 big-endian bytes, and GetHashString as 8
///   uppercase hex digits.
///   Written after hashlittle of Bob Jenkins' lookup3.c (public domain).
/// </remarks>
unit System.Hash.NonCrypto.Jenkins;

{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}
{$POINTERMATH ON}

interface

/// <summary>lookup3 hashlittle value of ALen bytes of AData with initial value AInit.</summary>
/// <remarks>With length 0 it gives <c>$DEADBEEF + AInit</c> without the final mixing (as the lookup3 original).</remarks>
function HashJenkins3(const AData; ALen: NativeInt; AInit: UInt32 = 0): UInt32;

implementation

{$REGION 'uses'}
uses
  System.Hash.Base;
{$ENDREGION}

function HashJenkins3(const AData; ALen: NativeInt; AInit: UInt32): UInt32;
var
  LP: PByte;
  A, B, C: UInt32;
  LTail: array[0..11] of Byte;
begin
  A := UInt32($DEADBEEF) + UInt32(ALen) + AInit;
  B := A;
  C := A;
  LP := @AData;
  if ALen = 0 then
  begin
    Exit(C);
  end;

  while ALen > 12 do
  begin
    Inc(A, PUInt32(LP)^);
    Inc(B, PUInt32(LP + 4)^);
    Inc(C, PUInt32(LP + 8)^);
    Dec(A, C);
    A := A xor HashRotL32(C, 4);
    Inc(C, B);
    Dec(B, A);
    B := B xor HashRotL32(A, 6);
    Inc(A, C);
    Dec(C, B);
    C := C xor HashRotL32(B, 8);
    Inc(B, A);
    Dec(A, C);
    A := A xor HashRotL32(C, 16);
    Inc(C, B);
    Dec(B, A);
    B := B xor HashRotL32(A, 19);
    Inc(A, C);
    Dec(C, B);
    C := C xor HashRotL32(B, 4);
    Inc(B, A);
    Inc(LP, 12);
    Dec(ALen, 12);
  end;

  // 남은 1..12 바이트를 0 으로 채운 12바이트로 읽는다 — 원본의 길이별 분기와 같은 값이고 입력 밖을 읽지 않는다.
  FillChar(LTail, SizeOf(LTail), 0);
  Move(LP^, LTail[0], ALen);
  Inc(A, PUInt32(@LTail[0])^);
  Inc(B, PUInt32(@LTail[4])^);
  Inc(C, PUInt32(@LTail[8])^);

  C := C xor B;
  Dec(C, HashRotL32(B, 14));
  A := A xor C;
  Dec(A, HashRotL32(C, 11));
  B := B xor A;
  Dec(B, HashRotL32(A, 25));
  C := C xor B;
  Dec(C, HashRotL32(B, 16));
  A := A xor C;
  Dec(A, HashRotL32(C, 4));
  B := B xor A;
  Dec(B, HashRotL32(A, 14));
  C := C xor B;
  Dec(C, HashRotL32(B, 24));
  Result := C;
end;

end.
