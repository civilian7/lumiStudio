/// <summary>
///   The cryptography of the direct Firebird link: the login with SRP, the old login of 2.5, the ciphers of the wire.
/// </summary>
/// <remarks>Only what the server's protocol asks for. For anything of your own use <c>System.Crypt</c>.</remarks>
unit Data.Sql.Firebird.Crypto;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Crypt,
  Data.Sql.Firebird.Socket;
{$ENDREGION}

type
  { 1024 bits, the lowest first }
  TSrpNumber = array[0..31] of UInt32;

  /// <summary>One login with SRP-6a (the plugins Srp, Srp224 to Srp512): the password never leaves the program.</summary>
  TFirebirdSrp = class
  private
    FSecret: TSrpNumber;
    FPublic: TSrpNumber;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>The public number of this login in hexadecimal.</summary>
    function PublicText: string;
    /// <summary>The answer to the server's salt and public number. False: the number is one no honest server sends.</summary>
    /// <param name="AKey">The key of the session, for the encryption.</param>
    function Prove(const AUser, APassword: string; const ASalt: TBytes; const AServerPublic: string; AAlgo: THashAlgo;
      out AKey: TBytes; out AProof: string): Boolean;
  end;

  /// <summary>The cipher Arc4.</summary>
  TFirebirdArc4 = class(TFirebirdStream)
  private
    FState: array[0..255] of Byte;
    FI, FJ: Byte;
  public
    constructor Create(const AKey: TBytes);
    procedure Process(AData: PByte; ACount: Integer); override;
  end;

  /// <summary>The ciphers ChaCha64 (ANonce has 8 bytes) and ChaCha (16: twelve, then the first counter).</summary>
  TFirebirdChaCha = class(TFirebirdStream)
  private
    FState: array[0..15] of UInt32;
    FBlock: array[0..15] of UInt32;
    FUsed: Integer;
    FIsWide: Boolean;
    procedure NextBlock;
  public
    constructor Create(const AKey, ANonce: TBytes);
    procedure Process(AData: PByte; ACount: Integer); override;
  end;

/// <summary>The password as 2.5 and the plugin Legacy_Auth want it: eleven characters made with DES, of which only the first
///   eight bytes of the password count.</summary>
/// <remarks>Warning: who sees it can log in with it. It is sent only to a server that knows nothing better.</remarks>
function FirebirdLegacyHash(const APassword: string): string;

implementation

{$PUSH}
{ sums that run over are meant to }
{$Q-}{$R-}

{$REGION 'numbers modulo the prime of Firebird'}
const
  PrimeText = 'E67D2E994B2F900C3F41F08F5BB2627ED0D49EE1FE767A52EFCD565CD6E768812C3E1E9CE8F0A8BEA6CB13CD29DDEBF7A96D4A93B55D488D' +
    'F099A15C89DCB0640738EB2CBDD9A8F7BAB561AB1B0DC1C6CDABF303264A08D1BCA932D1F1EE428B619D970F342ABA9A65793B8B2F041AE5' +
    '364350C16F735F56ECBCA87BD57B29E7';
  NumberBytes = SizeOf(TSrpNumber);

type
  { the prime and what multiplying with it needs }
  TSrpGroup = record
    Prime: TSrpNumber;
    { 2^2048 modulo the prime }
    Square: TSrpNumber;
    One: TSrpNumber;
    Base: TSrpNumber;
    { -1 / the lowest limb of the prime }
    Inverse: UInt32;
  end;

function NumberOf(const ABytes: TBytes): TSrpNumber;
begin
  Result := Default(TSrpNumber);
  for var I := 0 to High(ABytes) do
  begin
    var Place := High(ABytes) - I;
    if Place < NumberBytes then
      Result[Place div 4] := Result[Place div 4] or (UInt32(ABytes[I]) shl (8 * (Place mod 4)));
  end;
end;

{ the highest byte first and without leading zeros, as the server hashes its numbers }
function BytesOf(const ANumber: TSrpNumber): TBytes;
begin
  SetLength(Result, NumberBytes);
  for var I := 0 to NumberBytes - 1 do
    Result[NumberBytes - 1 - I] := Byte(ANumber[I div 4] shr (8 * (I mod 4)));
  var Zeros := 0;
  while (Zeros < NumberBytes - 1) and (Result[Zeros] = 0) do
    Inc(Zeros);
  Result := Copy(Result, Zeros, NumberBytes);
end;

function HexBytes(const AText: string): TBytes;
begin
  Result := TCrypt.HexDecode(if Odd(Length(AText)) then '0' + AText else AText);
end;

function IsBelow(const A, B: TSrpNumber): Boolean;
begin
  for var I := High(A) downto 0 do
    if A[I] <> B[I] then
      Exit(A[I] < B[I]);
  Result := False;
end;

function IsZero(const A: TSrpNumber): Boolean;
begin
  Result := True;
  for var Limb in A do
    Result := Result and (Limb = 0);
end;

function Difference(const A, B: TSrpNumber): TSrpNumber;
begin
  var Carry: Int64 := 0;
  for var I := 0 to High(A) do
  begin
    Carry := Carry + Int64(A[I]) - Int64(B[I]);
    Result[I] := UInt32(Carry and $FFFFFFFF);
    Carry := if Carry < 0 then -1 else 0;
  end;
end;

function Sum(const A, B: TSrpNumber): TSrpNumber;
begin
  var Carry: UInt64 := 0;
  for var I := 0 to High(A) do
  begin
    Carry := Carry + A[I] + UInt64(B[I]);
    Result[I] := UInt32(Carry and $FFFFFFFF);
    Carry := Carry shr 32;
  end;
end;

{ A * B / 2^1024 modulo the prime (Montgomery) }
function Reduced(const AGroup: TSrpGroup; const A, B: TSrpNumber): TSrpNumber;
var
  Work: array[0..33] of UInt32;
begin
  FillChar(Work, SizeOf(Work), 0);
  for var I := 0 to 31 do
  begin
    var Carry: UInt64 := 0;
    for var J := 0 to 31 do
    begin
      Carry := Carry + UInt64(A[J]) * B[I] + Work[J];
      Work[J] := UInt32(Carry and $FFFFFFFF);
      Carry := Carry shr 32;
    end;
    Carry := Carry + Work[32];
    Work[32] := UInt32(Carry and $FFFFFFFF);
    Work[33] := UInt32(Carry shr 32);

    var Factor: UInt32 := UInt32((UInt64(Work[0]) * AGroup.Inverse) and $FFFFFFFF);
    Carry := (UInt64(Factor) * AGroup.Prime[0] + Work[0]) shr 32;
    for var J := 1 to 31 do
    begin
      Carry := Carry + UInt64(Factor) * AGroup.Prime[J] + Work[J];
      Work[J - 1] := UInt32(Carry and $FFFFFFFF);
      Carry := Carry shr 32;
    end;
    Carry := Carry + Work[32];
    Work[31] := UInt32(Carry and $FFFFFFFF);
    Work[32] := Work[33] + UInt32(Carry shr 32);
  end;
  Move(Work, Result, SizeOf(Result));
  if (Work[32] <> 0) or not IsBelow(Result, AGroup.Prime) then
    Result := Difference(Result, AGroup.Prime);
end;

function Product(const AGroup: TSrpGroup; const A, B: TSrpNumber): TSrpNumber;
begin
  Result := Reduced(AGroup, Reduced(AGroup, A, B), AGroup.Square);
end;

{ both steps are done for every bit, so that the time does not tell the exponent }
function Power(const AGroup: TSrpGroup; const ABase, AExponent: TSrpNumber): TSrpNumber;
var
  Steps: array[Boolean] of TSrpNumber;
begin
  var Factor := Reduced(AGroup, ABase, AGroup.Square);
  Result := Reduced(AGroup, AGroup.One, AGroup.Square);
  for var I := 8 * NumberBytes - 1 downto 0 do
  begin
    Steps[False] := Reduced(AGroup, Result, Result);
    Steps[True] := Reduced(AGroup, Steps[False], Factor);
    Result := Steps[(AExponent[I div 32] shr (I mod 32)) and 1 <> 0];
  end;
  Result := Reduced(AGroup, Result, AGroup.One);
end;

function NewGroup: TSrpGroup;
begin
  Result.Prime := NumberOf(HexBytes(PrimeText));
  Result.One := NumberOf([1]);
  Result.Base := NumberOf([2]);
  { Newton: each round doubles the bits that are right }
  var Inverse: UInt64 := 1;
  for var I := 1 to 5 do
    Inverse := (Inverse * ((2 - Result.Prime[0] * Inverse) and $FFFFFFFF)) and $FFFFFFFF;
  Result.Inverse := UInt32((-Int64(Inverse)) and $FFFFFFFF);
  Result.Square := Result.One;
  for var I := 1 to 2 * 8 * NumberBytes do
  begin
    var IsOver := Result.Square[High(TSrpNumber)] shr 31 <> 0;
    Result.Square := Sum(Result.Square, Result.Square);
    if IsOver or not IsBelow(Result.Square, Result.Prime) then
      Result.Square := Difference(Result.Square, Result.Prime);
  end;
end;
{$ENDREGION}

{$REGION 'TFirebirdSrp'}
function HashOf(const AParts: array of TBytes; AAlgo: THashAlgo = haSHA1): TBytes;
begin
  var All: TBytes := nil;
  for var Part in AParts do
    All := All + Part;
  Result := TCrypt.Hash(All, AAlgo);
end;

constructor TFirebirdSrp.Create;
begin
  inherited Create;
  FSecret := NumberOf(TCrypt.RandomBytes(32));
  var Group := NewGroup;
  FPublic := Power(Group, Group.Base, FSecret);
end;

destructor TFirebirdSrp.Destroy;
begin
  FillChar(FSecret, SizeOf(FSecret), 0);
  inherited;
end;

function TFirebirdSrp.PublicText: string;
begin
  Result := TCrypt.HexEncode(BytesOf(FPublic));
end;

function TFirebirdSrp.Prove(const AUser, APassword: string; const ASalt: TBytes; const AServerPublic: string;
  AAlgo: THashAlgo; out AKey: TBytes; out AProof: string): Boolean;
begin
  AKey := nil;
  AProof := '';
  var Group := NewGroup;
  if Length(AServerPublic) > 2 * NumberBytes then
    Exit(False);
  var Server := NumberOf(HexBytes(AServerPublic));
  if IsZero(Server) or not IsBelow(Server, Group.Prime) then
    Exit(False);

  { the 2 is filled up to the length of the prime less one byte: so the server does }
  var Filler: TBytes := nil;
  SetLength(Filler, NumberBytes - 1);
  var Multiplier := NumberOf(HashOf([BytesOf(Group.Prime), Filler, BytesOf(Group.Base)]));
  var Scramble := NumberOf(HashOf([BytesOf(FPublic), BytesOf(Server)]));
  if IsZero(Scramble) then
    Exit(False);
  var User := TEncoding.UTF8.GetBytes(AUser);
  var Private_ := NumberOf(HashOf([ASalt, HashOf([User, TEncoding.UTF8.GetBytes(':' + APassword)])]));

  var Known := Product(Group, Multiplier, Power(Group, Group.Base, Private_));
  var Rest := if IsBelow(Server, Known) then Difference(Group.Prime, Difference(Known, Server)) else Difference(Server, Known);
  { 160 times 160 bits, and 256: below the 1024 of the prime, so nothing of the exponent is lost }
  var Exponent := Sum(FSecret, Product(Group, Scramble, Private_));
  AKey := HashOf([BytesOf(Power(Group, Rest, Exponent))]);

  { the server takes a power where others take an exclusive or }
  var Mixed := Power(Group, NumberOf(HashOf([BytesOf(Group.Prime)])), NumberOf(HashOf([BytesOf(Group.Base)])));
  AProof := TCrypt.HexEncode(BytesOf(NumberOf(HashOf([BytesOf(Mixed), BytesOf(NumberOf(HashOf([User]))), ASalt,
    BytesOf(FPublic), BytesOf(Server), AKey], AAlgo))));
  Result := True;
end;
{$ENDREGION}

{$REGION 'ciphers'}
constructor TFirebirdArc4.Create(const AKey: TBytes);
begin
  inherited Create;
  for var I := 0 to 255 do
    FState[I] := I;
  var Other := 0;
  for var I := 0 to 255 do
  begin
    Other := (Other + FState[I] + AKey[I mod Length(AKey)]) and 255;
    var Kept := FState[I];
    FState[I] := FState[Other];
    FState[Other] := Kept;
  end;
end;

procedure TFirebirdArc4.Process(AData: PByte; ACount: Integer);
begin
  var I := FI;
  var J := FJ;
  for var K := 0 to ACount - 1 do
  begin
    I := Byte(I + 1);
    var First := FState[I];
    J := Byte(J + First);
    var Second := FState[J];
    FState[I] := Second;
    FState[J] := First;
    AData[K] := AData[K] xor FState[Byte(First + Second)];
  end;
  FI := I;
  FJ := J;
end;

constructor TFirebirdChaCha.Create(const AKey, ANonce: TBytes);
begin
  inherited Create;
  var Key := TCrypt.Hash(AKey, haSHA256);
  FState[0] := $61707865;
  FState[1] := $3320646E;
  FState[2] := $79622D32;
  FState[3] := $6B206574;
  Move(Key[0], FState[4], 32);
  FIsWide := Length(ANonce) = 8;
  if FIsWide then
    Move(ANonce[0], FState[14], 8)
  else
  begin
    Move(ANonce[0], FState[13], 12);
    FState[12] := (UInt32(ANonce[12]) shl 24) or (UInt32(ANonce[13]) shl 16) or (UInt32(ANonce[14]) shl 8) or ANonce[15];
  end;
  FUsed := SizeOf(FBlock);
end;

procedure TFirebirdChaCha.NextBlock;

  procedure Quarter(var A, B, C, D: UInt32); inline;
  begin
    A := A + B;
    D := D xor A;
    D := (D shl 16) or (D shr 16);
    C := C + D;
    B := B xor C;
    B := (B shl 12) or (B shr 20);
    A := A + B;
    D := D xor A;
    D := (D shl 8) or (D shr 24);
    C := C + D;
    B := B xor C;
    B := (B shl 7) or (B shr 25);
  end;

begin
  Move(FState, FBlock, SizeOf(FBlock));
  for var I := 1 to 10 do
  begin
    Quarter(FBlock[0], FBlock[4], FBlock[8], FBlock[12]);
    Quarter(FBlock[1], FBlock[5], FBlock[9], FBlock[13]);
    Quarter(FBlock[2], FBlock[6], FBlock[10], FBlock[14]);
    Quarter(FBlock[3], FBlock[7], FBlock[11], FBlock[15]);
    Quarter(FBlock[0], FBlock[5], FBlock[10], FBlock[15]);
    Quarter(FBlock[1], FBlock[6], FBlock[11], FBlock[12]);
    Quarter(FBlock[2], FBlock[7], FBlock[8], FBlock[13]);
    Quarter(FBlock[3], FBlock[4], FBlock[9], FBlock[14]);
  end;
  for var I := 0 to 15 do
    FBlock[I] := FBlock[I] + FState[I];
  FState[12] := FState[12] + 1;
  if FIsWide and (FState[12] = 0) then
    FState[13] := FState[13] + 1;
  FUsed := 0;
end;

procedure TFirebirdChaCha.Process(AData: PByte; ACount: Integer);
begin
  while ACount > 0 do
  begin
    if FUsed = SizeOf(FBlock) then
      NextBlock;
    var Count := SizeOf(FBlock) - FUsed;
    if Count > ACount then
      Count := ACount;
    var Key := PByte(@FBlock) + FUsed;
    if Count = SizeOf(FBlock) then
      for var I := 0 to 7 do
        PUInt64(AData + 8 * I)^ := PUInt64(AData + 8 * I)^ xor PUInt64(Key + 8 * I)^
    else
      for var I := 0 to Count - 1 do
        AData[I] := AData[I] xor Key[I];
    Inc(AData, Count);
    Inc(FUsed, Count);
    Dec(ACount, Count);
  end;
end;
{$ENDREGION}

{$REGION 'the old login'}
type
  TDesBits = array[0..63] of Byte;

const
  { the tables of DES (FIPS 46-3), places counted from 1 }
  DesInitial: array[0..63] of Byte = (58, 50, 42, 34, 26, 18, 10, 2, 60, 52, 44, 36, 28, 20, 12, 4, 62, 54, 46, 38, 30, 22, 14, 6,
    64, 56, 48, 40, 32, 24, 16, 8, 57, 49, 41, 33, 25, 17, 9, 1, 59, 51, 43, 35, 27, 19, 11, 3, 61, 53, 45, 37, 29, 21, 13, 5,
    63, 55, 47, 39, 31, 23, 15, 7);
  DesKeyChoice: array[0..55] of Byte = (57, 49, 41, 33, 25, 17, 9, 1, 58, 50, 42, 34, 26, 18, 10, 2, 59, 51, 43, 35, 27, 19, 11, 3,
    60, 52, 44, 36, 63, 55, 47, 39, 31, 23, 15, 7, 62, 54, 46, 38, 30, 22, 14, 6, 61, 53, 45, 37, 29, 21, 13, 5, 28, 20, 12, 4);
  DesRoundKey: array[0..47] of Byte = (14, 17, 11, 24, 1, 5, 3, 28, 15, 6, 21, 10, 23, 19, 12, 4, 26, 8, 16, 7, 27, 20, 13, 2,
    41, 52, 31, 37, 47, 55, 30, 40, 51, 45, 33, 48, 44, 49, 39, 56, 34, 53, 46, 42, 50, 36, 29, 32);
  DesShifts: array[0..15] of Byte = (1, 1, 2, 2, 2, 2, 2, 2, 1, 2, 2, 2, 2, 2, 2, 1);
  DesMix: array[0..31] of Byte = (16, 7, 20, 21, 29, 12, 28, 17, 1, 15, 23, 26, 5, 18, 31, 10, 2, 8, 24, 14, 32, 27, 3, 9,
    19, 13, 30, 6, 22, 11, 4, 25);
  DesBoxes: array[0..7] of string = (
    'E4D12FB83A6C59070F74E2D1A6CB953841E8D62BFC973A50FC8249175B3EA06D',
    'F18E6B34972DC05A3D47F28EC01A69B50E7BA4D158C6932FD8A13F42B67C05E9',
    'A09E63F51DC7B428D709346A285ECBF1D6498F30B12C5AE71AD069874FE3B52C',
    '7DE3069A1285BC4FD8B56F03472C1AE9A690CB7DF13E52843F06A1D8945BC72E',
    '2C417AB6853FD0E9EB2C47D150FA3986421BAD78F9C5630EB8C71E2D6F09A453',
    'C1AF92680D34E75BAF427C9561DE0B389EF528C3704A1DB6432C95FABE17608D',
    '4B2EF08D3C975A61D0B7491AE35C2F8614BDC37EAF6805926BD814A7950FE23C',
    'D2846FB1A93E50C71FD8A374C56B0E927B419CE206ADF35821E74A8DFC90356B');

function FirebirdLegacyHash(const APassword: string): string;
const
  Letters = './0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz';
  { the salt the server has for everyone }
  Salt = '9z';
var
  Key: array[0..55] of Byte;
  RoundKeys: array[0..15, 0..47] of Byte;
  Expansion: array[0..47] of Byte;
  Block, Turned: TDesBits;
begin
  var Password := TEncoding.UTF8.GetBytes(APassword);
  var KeyBits := Default(TDesBits);
  for var I := 0 to 7 do
    if I < Length(Password) then
      for var J := 0 to 6 do
        KeyBits[8 * I + J] := (Password[I] shr (6 - J)) and 1;
  for var I := 0 to 55 do
    Key[I] := KeyBits[DesKeyChoice[I] - 1];
  for var I := 0 to 15 do
  begin
    for var J := 1 to DesShifts[I] do
    begin
      var First := Key[0];
      var Second := Key[28];
      Move(Key[1], Key[0], 55);
      Key[27] := First;
      Key[55] := Second;
    end;
    for var J := 0 to 47 do
      RoundKeys[I, J] := Key[DesRoundKey[J] - 1];
  end;

  { the salt exchanges places of the expansion }
  for var I := 0 to 47 do
    Expansion[I] := (I div 6 * 4 + I mod 6 + 31) mod 32;
  for var I := 0 to 1 do
  begin
    var Value := Pos(Salt[I + 1], Letters) - 1;
    for var J := 0 to 5 do
      if (Value shr J) and 1 <> 0 then
      begin
        var Kept := Expansion[6 * I + J];
        Expansion[6 * I + J] := Expansion[6 * I + J + 24];
        Expansion[6 * I + J + 24] := Kept;
      end;
  end;

  Block := Default(TDesBits);
  for var Turn := 1 to 25 do
  begin
    for var I := 0 to 63 do
      Turned[I] := Block[DesInitial[I] - 1];
    for var Round := 0 to 15 do
    begin
      var Mixed: array[0..31] of Byte;
      for var I := 0 to 7 do
      begin
        var Value := 0;
        for var J := 0 to 5 do
          Value := 2 * Value + (Turned[32 + Expansion[6 * I + J]] xor RoundKeys[Round, 6 * I + J]);
        var Row := (Value shr 4) and 2 + Value and 1;
        var Digit := StrToInt('$' + DesBoxes[I][16 * Row + (Value shr 1) and 15 + 1]);
        for var J := 0 to 3 do
          Mixed[4 * I + J] := (Digit shr (3 - J)) and 1;
      end;
      var Left: array[0..31] of Byte;
      Move(Turned[0], Left[0], 32);
      Move(Turned[32], Turned[0], 32);
      for var I := 0 to 31 do
        Turned[32 + I] := Left[I] xor Mixed[DesMix[I] - 1];
    end;
    { the halves are exchanged once more, and the first step is undone }
    for var I := 0 to 63 do
      Block[DesInitial[I] - 1] := Turned[(I + 32) mod 64];
  end;

  Result := '';
  for var I := 0 to 10 do
  begin
    var Value := 0;
    for var J := 0 to 5 do
      Value := 2 * Value + (if 6 * I + J < 64 then Block[6 * I + J] else 0);
    Result := Result + Letters[Value + 1];
  end;
end;
{$ENDREGION}

{$POP}

end.
