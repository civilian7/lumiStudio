/// <summary>
///   고품질 PRNG (xoshiro256**). RTL Random(약한 LCG·비스레드안전) 대체.
///     결정적 시드로 재현 가능. 비암호용(암호 RNG는 FBCrypt). 값 타입 — 인스턴스를 스레드별로 보유
///     (단일 인스턴스 공유는 비스레드안전).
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
  /// <summary>정수 난수의 상한이 0 이하이거나 최댓값이 최솟값보다 작을 때 발생하는 예외.</summary>
  ERandomError = class(Exception);

  /// <summary>
  ///   xoshiro256** 의사난수 생성기(값 타입).
  /// </summary>
  TRandom = record
  strict private
    FState: array[0..3] of UInt64;

    function NextRaw: UInt64;
  public
    /// <summary>
    ///   결정적 시드로 생성(동일 시드 = 동일 수열).
    /// </summary>
    class function Create(ASeed: UInt64): TRandom; static;
    /// <summary>
    ///   시스템 난수 생성기로 자동 시드(없으면 시각+스레드 ID).
    /// </summary>
    class function CreateAutoSeed: TRandom; static;

    /// <summary>난수의 최상위 비트가 1이면 True, 0이면 False.</summary>
    function  NextBool: Boolean;
    /// <summary>
    ///   ACount 바이트 난수.
    /// </summary>
    function  NextBytes(ACount: Integer): TBytes;
    /// <summary>64비트 난수의 상위 32비트를 부호 없는 정수로 반환.</summary>
    function  NextCardinal: Cardinal;
    /// <summary>
    ///   [0, 1) 배정밀도(53비트).
    /// </summary>
    function  NextDouble: Double;
    /// <summary>
    ///   [0, ABound) 정수. ABound &lt;= 0 이면 ERandomError.
    /// </summary>
    function  NextInt(ABound: Integer): Integer;
    /// <summary>
    ///   [AMin, AMax] 정수. AMax &lt; AMin 이면 ERandomError.
    /// </summary>
    function  NextIntRange(AMin, AMax: Integer): Integer;
    /// <summary>생성기가 출력한 64비트 난수 전체를 부호 없는 정수로 반환.</summary>
    function  NextUInt64: UInt64;
    /// <summary>
    ///   시드 재설정.
    /// </summary>
    procedure Seed(ASeed: UInt64);
    /// <summary>
    ///   Fisher-Yates 셔플(제자리).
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
  SCRegisterResStrings('System.Random', RandomResStrings);

finalization
  SCUnregisterResStrings(RandomResStrings);

end.
