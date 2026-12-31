/// <summary>
///   High quality PRNG (xoshiro256**). Replaces the RTL Random (weak LCG, not thread safe).
///     Reproducible with a deterministic seed. Not for cryptography (the crypto RNG is FBCrypt). A value type: keep an
///     instance per thread (sharing one instance is not thread safe).
/// </summary>
unit System.Random;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

resourcestring
  SRandomNextIntBoundMustBePositive = 'TRandom.NextInt: bound 는 1 이상이어야 함';

type
  /// <summary>Raised when the upper bound of an integer random number is 0 or less, or the maximum is below the minimum.</summary>
  ERandomError = class(Exception);

  /// <summary>
  ///   xoshiro256** pseudorandom generator (value type).
  /// </summary>
  TRandom = record
  strict private
    FState: array[0..3] of UInt64;

    function NextRaw: UInt64;
  public
    /// <summary>
    ///   Creates with a deterministic seed (same seed = same sequence).
    /// </summary>
    class function Create(ASeed: UInt64): TRandom; static;
    /// <summary>
    ///   Seeds automatically from the system random generator (time plus thread ID if none).
    /// </summary>
    class function CreateAutoSeed: TRandom; static;

    /// <summary>True if the top bit of the random number is 1, False if 0.</summary>
    function  NextBool: Boolean;
    /// <summary>
    ///   ACount random bytes.
    /// </summary>
    function  NextBytes(ACount: Integer): TBytes;
    /// <summary>Returns the upper 32 bits of a 64-bit random number as an unsigned integer.</summary>
    function  NextCardinal: Cardinal;
    /// <summary>
    ///   Double in [0, 1) (53 bits).
    /// </summary>
    function  NextDouble: Double;
    /// <summary>
    ///   Integer in [0, ABound). ERandomError if ABound &lt;= 0.
    /// </summary>
    function  NextInt(ABound: Integer): Integer;
    /// <summary>
    ///   Integer in [AMin, AMax]. ERandomError if AMax &lt; AMin.
    /// </summary>
    function  NextIntRange(AMin, AMax: Integer): Integer;
    /// <summary>Returns the whole 64-bit random number the generator produced as an unsigned integer.</summary>
    function  NextUInt64: UInt64;
    /// <summary>
    ///   Reseeds.
    /// </summary>
    procedure Seed(ASeed: UInt64);
    /// <summary>
    ///   Fisher-Yates shuffle (in place).
    /// </summary>
    procedure Shuffle<T>(var AArray: TArray<T>);
  end;

implementation

{ 주의: 해시·난수는 정수 넘침(감아 돌기)이 곧 알고리즘이다 — 넘침 검사가 켜진 구성(FBCore Debug 등)에서 짓으면
  첫 호출부터 EIntOverflow 였다. 유닛 전체에서 끈다. }
{$OVERFLOWCHECKS OFF}
{$RANGECHECKS OFF}

{$REGION 'uses'}
uses
  System.Internal.OsApi,
  System.Lang;
{$ENDREGION}

{$REGION 'helpers'}

function RotL(AValue: UInt64; AK: Integer): UInt64; inline;
begin
  Result := (AValue shl AK) or (AValue shr (64 - AK));
end;

function SplitMix64(var AState: UInt64): UInt64;
var
  LZ: UInt64;
begin
  AState := AState + UInt64($9E3779B97F4A7C15);
  LZ := AState;
  LZ := (LZ xor (LZ shr 30)) * UInt64($BF58476D1CE4E5B9);
  LZ := (LZ xor (LZ shr 27)) * UInt64($94D049BB133111EB);
  Result := LZ xor (LZ shr 31);
end;

{$ENDREGION}

{$REGION 'TRandom'}

class function TRandom.Create(ASeed: UInt64): TRandom;
begin
  Result.Seed(ASeed);
end;

class function TRandom.CreateAutoSeed: TRandom;
var
  LSeed: UInt64;
begin
  { the system's random generator; without it the time, the thread and where the stack is }
  if OsRandomBytes(@LSeed, SizeOf(LSeed)) <> 0 then
    LSeed := UInt64(GetTickCount64) xor (UInt64(GetCurrentThreadId) shl 40) xor (UInt64(NativeUInt(@LSeed)) shl 13);
  Result.Seed(LSeed);
end;

function TRandom.NextRaw: UInt64;
var
  LT: UInt64;
begin
  Result := RotL(FState[1] * 5, 7) * 9;
  LT := FState[1] shl 17;
  FState[2] := FState[2] xor FState[0];
  FState[3] := FState[3] xor FState[1];
  FState[1] := FState[1] xor FState[2];
  FState[0] := FState[0] xor FState[3];
  FState[2] := FState[2] xor LT;
  FState[3] := RotL(FState[3], 45);
end;

function TRandom.NextUInt64: UInt64;
begin
  Result := NextRaw;
end;

function TRandom.NextCardinal: Cardinal;
begin
  Result := Cardinal(NextRaw shr 32);
end;

function TRandom.NextInt(ABound: Integer): Integer;
begin
  if ABound <= 0 then
    raise ERandomError.Create(SRes(@SRandomNextIntBoundMustBePositive));

  // Lemire multiply-shift (거의 균등, 빠름)
  Result := Integer((UInt64(NextCardinal) * UInt64(Cardinal(ABound))) shr 32);
end;

function TRandom.NextIntRange(AMin, AMax: Integer): Integer;
begin
  if AMax < AMin then
    raise ERandomError.Create('TRandom.NextIntRange: AMax < AMin');

  // 범위 폭을 Int64 로 계산 — (AMax - AMin + 1) 이 Integer 를 넘칠 수 있다(예: Low..High).
  // 폭은 최대 2^32 까지 가능하므로 Lemire multiply-shift 를 UInt64 로 직접 적용한다.
  var LSpan := Int64(AMax) - Int64(AMin) + 1;
  var LOffset := Int64((UInt64(NextCardinal) * UInt64(LSpan)) shr 32);
  Result := Integer(Int64(AMin) + LOffset);
end;

function TRandom.NextDouble: Double;
begin
  // 상위 53비트 → [0,1)
  Result := (NextRaw shr 11) * (1.0 / 9007199254740992.0);
end;

function TRandom.NextBool: Boolean;
begin
  Result := (NextRaw shr 63) <> 0;
end;

function TRandom.NextBytes(ACount: Integer): TBytes;
var
  I: Integer;
  LChunk: UInt64;
  LRem: Integer;
begin
  if ACount < 0 then
    ACount := 0;

  SetLength(Result, ACount);
  I := 0;
  while I < ACount do
  begin
    LChunk := NextRaw;
    LRem := ACount - I;
    if LRem > 8 then
      LRem := 8;

    Move(LChunk, Result[I], LRem);
    Inc(I, LRem);
  end;
end;

procedure TRandom.Seed(ASeed: UInt64);
begin
  var LSm := ASeed;
  for var I := 0 to 3 do
    FState[I] := SplitMix64(LSm);

  if (FState[0] or FState[1] or FState[2] or FState[3]) = 0 then
    FState[0] := 1;   // 전부-0 상태 회피
end;

procedure TRandom.Shuffle<T>(var AArray: TArray<T>);
var
  J: Integer;
  LTmp: T;
begin
  for var I := System.Length(AArray) - 1 downto 1 do
  begin
    J := NextInt(I + 1);   // [0, I]
    LTmp := AArray[I];
    AArray[I] := AArray[J];
    AArray[J] := LTmp;
  end;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  RandomResStrings: array[0..0] of TResStringItem;

initialization
  RandomResStrings[0].Res := @SRandomNextIntBoundMustBePositive; RandomResStrings[0].Name := 'SRandomNextIntBoundMustBePositive';
  RegisterLangStrings('System.Random', RandomResStrings);

finalization
  UnregisterLangStrings(RandomResStrings);

end.
