/// <summary>
///   Time-sortable UUID generator (UUIDv7, RFC 9562). A 48-bit Unix ms timestamp comes first →
///     sorted in creation order. A 12-bit monotonic counter within the same ms guarantees strict order. Thread-safe.
/// </summary>
unit System.Uuid;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

resourcestring
  SUuidSecureRandomFailed = 'UUID 보안 난수 생성 실패(CreateGUID)';

type
  /// <summary>
  ///   UUIDv7 generator (class methods only).
  /// </summary>
  TUuid = class
  strict private
    class var FCounter: Cardinal;
    class var FLastMs: UInt64;
    class var FLock: TRTLCriticalSection;

    class constructor Create;
    class destructor Destroy;

    class function CurrentUnixMs: UInt64; static;
  public
    /// <summary>
    ///   A new UUIDv7 (TGUID). Time-ordered and monotonic.
    /// </summary>
    class function NewV7: TGUID; static;
    /// <summary>
    ///   A new UUIDv7 standard string (lowercase, no braces).
    /// </summary>
    class function NewV7String: string; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

{$REGION 'random bits'}
{ 8 random bytes from a version-4 GUID (the OS's secure generator: CoCreateGuid, /dev/urandom), the bits of D1, D2
  and D4[2..3] - none of the version or variant bits }
procedure SecureRandomBytes(out ABuf: array of Byte);
begin
  var Random: TGUID;
  if CreateGUID(Random) <> 0 then
    raise Exception.Create(SRes(@SUuidSecureRandomFailed));
  ABuf[0] := Byte(Random.D1 shr 24);
  ABuf[1] := Byte(Random.D1 shr 16);
  ABuf[2] := Byte(Random.D1 shr 8);
  ABuf[3] := Byte(Random.D1);
  ABuf[4] := Byte(Random.D2 shr 8);
  ABuf[5] := Byte(Random.D2);
  ABuf[6] := Random.D4[2];
  ABuf[7] := Random.D4[3];
end;
{$ENDREGION}

{$REGION 'TUuid'}

class constructor TUuid.Create;
begin
  InitCriticalSection(FLock);
  FLastMs := 0;
  FCounter := 0;
end;

class destructor TUuid.Destroy;
begin
  DoneCriticalSection(FLock);
end;

class function TUuid.CurrentUnixMs: UInt64;
begin
  Result := Round((NowUTC - UnixDateDelta) * MSecsPerDay);   // Unix ms (UTC)
end;

class function TUuid.NewV7: TGUID;
var
  LMs: UInt64;
  LRandA: Cardinal;
  LB: array[0..15] of Byte;
begin
  EnterCriticalSection(FLock);
  try
    LMs := CurrentUnixMs;
    if LMs <= FLastMs then
    begin
      LMs := FLastMs;
      Inc(FCounter);
      if FCounter > $FFF then   // 12비트 카운터 소진 → 다음 ms 차용(단조 유지)
      begin
        Inc(FLastMs);
        LMs := FLastMs;
        FCounter := 0;
      end;
    end
    else
    begin
      FLastMs := LMs;
      FCounter := 0;
    end;
    LRandA := FCounter and $FFF;

    LB[0] := Byte(LMs shr 40);
    LB[1] := Byte(LMs shr 32);
    LB[2] := Byte(LMs shr 24);
    LB[3] := Byte(LMs shr 16);
    LB[4] := Byte(LMs shr 8);
    LB[5] := Byte(LMs);
    // rand_b 영역(LB[8..15], 8바이트)을 CSPRNG 으로 채운 뒤 variant 비트만 덮어쓴다
    var LRand: array[0..7] of Byte;
    SecureRandomBytes(LRand);

    LB[6] := $70 or Byte((LRandA shr 8) and $0F);   // version 7 + rand_a 상위
    LB[7] := Byte(LRandA);                           // rand_a 하위
    LB[8] := $80 or (LRand[0] and $3F);              // variant 10 + rand_b 상위 6비트
    for var I := 9 to 15 do
      LB[I] := LRand[I - 8];                          // rand_b 나머지(CSPRNG)
  finally
    LeaveCriticalSection(FLock);
  end;

  Result.D1 := (UInt32(LB[0]) shl 24) or (UInt32(LB[1]) shl 16) or (UInt32(LB[2]) shl 8) or LB[3];
  Result.D2 := (UInt16(LB[4]) shl 8) or LB[5];
  Result.D3 := (UInt16(LB[6]) shl 8) or LB[7];
  for var I := 0 to 7 do
    Result.D4[I] := LB[8 + I];
end;

class function TUuid.NewV7String: string;
begin
  Result := LowerCase(Copy(GUIDToString(NewV7), 2, 36));   // {..} 제거 + 소문자
end;

{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  UuidResStrings: array[0..0] of TResStringItem;

initialization
  UuidResStrings[0].Res := @SUuidSecureRandomFailed; UuidResStrings[0].Name := 'SUuidSecureRandomFailed';
  RegisterLangStrings('System.Uuid', UuidResStrings);

finalization
  UnregisterLangStrings(UuidResStrings);

end.
