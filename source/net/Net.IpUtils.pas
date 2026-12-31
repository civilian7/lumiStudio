{******************************************************************************}
{                                                                              }
{       Delphi network library                                                 }
{                                                                              }
{       IP address/subnet utilities: TIpAddress / TIpRange(CIDR) + helpers           }
{                                                                              }
{******************************************************************************}
unit Net.IpUtils;

{
  A shared IPv4/IPv6 address value type (TIpAddress) and CIDR range (TIpRange).
  - Parsing/canonical notation: IPv4 by hand, IPv6 by InetPton/InetNtop.
  - Subnets: prefix masking, network/broadcast/first and last host, containment, same-range test.
  Internal bytes are always in network byte order (big-endian); IPv4 uses only the first 4 bytes.
}

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>IP address family (unknown, IPv4, IPv6).</summary>
  TIpFamily = (
    ipUnknown,
    ipv4,
    ipv6
  );

  /// <summary>String notation helper for TIpFamily.</summary>
  TIpFamilyHelper = record helper for TIpFamily
  public
    /// <summary>Family name ('Unknown', 'IP4', 'IP6').</summary>
    function  ToString: string;
  end;

  /// <summary>IPv4/IPv6 address value type.</summary>
  TIpAddress = record
  private
    FFamily: TIpFamily;
    FBytes: array[0..15] of Byte;   // ipv4=first 4 bytes, ipv6=16 bytes, big-endian

    function ByteCount: Integer; inline;   // 4 or 16
    function BitCount: Integer; inline;     // 32 or 128
  public
    /// <summary>Parses a string. IPv4/IPv6 detected automatically.</summary>
    /// <remarks>An IPv6 zone ID (the <c>%12</c> of <c>fe80::1%12</c>) is discarded and only the address is read.</remarks>
    class function TryParse(const AText: string; out AAddr: TIpAddress): Boolean; static;
    /// <summary>Parses a string. EConvertError on failure.</summary>
    class function Parse(const AText: string): TIpAddress; static;
    /// <summary>Creates from raw bytes (4 or 16).</summary>
    class function FromBytes(const ABytes: TBytes): TIpAddress; static;
    /// <summary>Creates IPv4 from a host-order UInt32.</summary>
    class function FromUInt32(const AValue: UInt32): TIpAddress; static;
    /// <summary>Loopback address (127.0.0.1 / ::1).</summary>
    class function Loopback(const AFamily: TIpFamily = ipv4): TIpAddress; static;
    /// <summary>Wildcard/any address (0.0.0.0 / ::).</summary>
    class function Any(const AFamily: TIpFamily = ipv4): TIpAddress; static;
    /// <summary>Limited broadcast (255.255.255.255).</summary>
    class function Broadcast: TIpAddress; static;
    /// <summary>3-way comparison for sorting (family → bytes unsigned). a&lt;b:-1, a=b:0, a&gt;b:1.</summary>
    class function Compare(const A, B: TIpAddress): Integer; static;

    class operator Equal(const A, B: TIpAddress): Boolean;
    class operator NotEqual(const A, B: TIpAddress): Boolean;
    class operator LessThan(const A, B: TIpAddress): Boolean;
    class operator LessThanOrEqual(const A, B: TIpAddress): Boolean;
    class operator GreaterThan(const A, B: TIpAddress): Boolean;
    class operator GreaterThanOrEqual(const A, B: TIpAddress): Boolean;

    /// <summary>Whether it is a parsed address (True if the family is not ipUnknown).</summary>
    function IsValid: Boolean; inline;
    /// <summary>Address family (ipv4 or ipv6; ipUnknown if unset).</summary>
    function Family: TIpFamily; inline;
    /// <summary>Canonical notation (compressed form for IPv6).</summary>
    function ToString: string;
    /// <summary>IPv6 uncompressed notation (8 groups). IPv4 is the same as ToString.</summary>
    function ToExpandedString: string;
    /// <summary>Address byte array (IPv4 4 bytes, IPv6 16 bytes).</summary>
    function ToBytes: TBytes;
    /// <summary>IPv4 as a host-order UInt32 (0 for non-IPv4).</summary>
    function ToUInt32: UInt32;
    /// <summary>Reverse DNS name (IPv4=in-addr.arpa, IPv6=ip6.arpa).</summary>
    function ToPtrName: string;

    /// <summary>Whether it is a loopback address (127.0.0.0/8, ::1).</summary>
    function IsLoopback: Boolean;        // 127.0.0.0/8, ::1
    /// <summary>Whether it is a private address (10/8, 172.16/12, 192.168/16, fc00::/7).</summary>
    function IsPrivate: Boolean;         // 10/8,172.16/12,192.168/16, fc00::/7
    /// <summary>Whether it is a link-local address (169.254/16, fe80::/10).</summary>
    function IsLinkLocal: Boolean;       // 169.254/16, fe80::/10
    /// <summary>Whether it is a multicast address (224/4, ff00::/8).</summary>
    function IsMulticast: Boolean;       // 224/4, ff00::/8
    /// <summary>Whether it is the unspecified address (0.0.0.0, ::).</summary>
    function IsUnspecified: Boolean;     // 0.0.0.0, ::
    /// <summary>Whether it is the limited broadcast (255.255.255.255).</summary>
    function IsBroadcast: Boolean;       // 255.255.255.255 (IPv4)
    /// <summary>Whether it is an address of a range reserved for documentation and examples.</summary>
    function IsDocumentation: Boolean;   // 192.0.2/24,198.51.100/24,203.0.113/24, 2001:db8::/32
    /// <summary>Whether it is an address of the CGNAT range (100.64.0.0/10).</summary>
    function IsCarrierGradeNat: Boolean; // 100.64.0.0/10 (IPv4 CGNAT)
    /// <summary>Whether it is an address of the reserved range (240.0.0.0/4).</summary>
    function IsReserved: Boolean;        // 240.0.0.0/4 (IPv4)
    /// <summary>Whether it is an IPv4-mapped IPv6 (::ffff:0:0/96) address.</summary>
    function IsIPv4Mapped: Boolean;      // ::ffff:0:0/96
    /// <summary>Whether it is a public (routable) address: True if not in a special/private/reserved range.</summary>
    function IsGlobal: Boolean;

    /// <summary>IPv4 as IPv4-mapped IPv6 (::ffff:a.b.c.d). Non-IPv4 unchanged.</summary>
    function MapToIPv6: TIpAddress;
    /// <summary>Extracts the IPv4 from IPv4-mapped IPv6. Unchanged if not mapped.</summary>
    function UnmapIPv4: TIpAddress;

    /// <summary>Network address masked by the prefix length.</summary>
    function MaskWith(const APrefixLen: Integer): TIpAddress;
    /// <summary>Address +1 (big-endian carry, within the family range).</summary>
    function Next: TIpAddress;
    /// <summary>Address -1.</summary>
    function Prev: TIpAddress;
    /// <summary>Address + offset (big-endian, wraps within the family range).</summary>
    function Add(const AOffset: UInt64): TIpAddress;
    /// <summary>Address - offset.</summary>
    function Subtract(const AOffset: UInt64): TIpAddress;
  end;

  /// <summary>Enumerator of an address range (from..to).</summary>
  TIpRangeEnumerator = record
  private
    FNext: TIpAddress;
    FLast: TIpAddress;
    FCurrent: TIpAddress;
    FFinished: Boolean;
  public
    class function Create(const AFrom, ATo: TIpAddress): TIpRangeEnumerator; static;
    function MoveNext: Boolean;

    /// <summary>The current address being enumerated.</summary>
    property Current: TIpAddress read FCurrent;
  end;

  /// <summary>Host enumeration view (for for-in). FirstHost..LastHost.</summary>
  TIpHostsView = record
  private
    FFrom: TIpAddress;
    FTo: TIpAddress;
  public
    class function Create(const AFrom, ATo: TIpAddress): TIpHostsView; static;

    function GetEnumerator: TIpRangeEnumerator;
  end;

  /// <summary>CIDR range (network address + prefix length).</summary>
  TIpRange = record
  private
    FNetwork: TIpAddress;
    FPrefix: Integer;
  public
    /// <summary>Parses "192.168.1.0/24" or "2001:db8::/32" (an address alone gives /32 or /128).</summary>
    class function TryParse(const ACidr: string; out ARange: TIpRange): Boolean; static;
    /// <summary>Parses a CIDR string. EConvertError on failure.</summary>
    class function Parse(const ACidr: string): TIpRange; static;
    /// <summary>Creates from address + prefix (the address is masked automatically).</summary>
    class function Create(const AAddr: TIpAddress; const APrefix: Integer): TIpRange; static;

    /// <summary>Whether the network address is valid.</summary>
    function IsValid: Boolean; inline;
    /// <summary>Address family of the range.</summary>
    function Family: TIpFamily; inline;
    /// <summary>Prefix length (number of bits).</summary>
    function PrefixLength: Integer; inline;

    /// <summary>The masked network address (first address of the range).</summary>
    function NetworkAddress: TIpAddress;
    /// <summary>The last address of the range (all host bits 1).</summary>
    function LastAddress: TIpAddress;
    /// <summary>IPv4 broadcast (=LastAddress). For IPv6 the same as LastAddress.</summary>
    function BroadcastAddress: TIpAddress;
    /// <summary>First usable host. Same as the network address for IPv4 /31 and /32 and for IPv6.</summary>
    function FirstHost: TIpAddress;
    /// <summary>Last usable host. Excludes broadcast for IPv4; for IPv4 /31 and /32 and for IPv6 it is the last address.</summary>
    function LastHost: TIpAddress;
    /// <summary>IPv4 netmask (e.g. 255.255.255.0). IPv6 also returns it as a bitmask address.</summary>
    function Netmask: TIpAddress;
    /// <summary>Wildcard mask (bit inverse of the netmask, Cisco ACL).</summary>
    function WildcardMask: TIpAddress;

    /// <summary>Total number of addresses (2^(bits-prefix)). High(UInt64) on overflow.</summary>
    function AddressCount: UInt64;
    /// <summary>Number of usable hosts (IPv4: excludes network/broadcast; /31=2, /32=1).</summary>
    function HostCount: UInt64;
    /// <summary>Whether it is a single-address range (/32 or /128).</summary>
    function IsSingleAddress: Boolean;

    /// <summary>Whether the address is contained in this range.</summary>
    function Contains(const AAddr: TIpAddress): Boolean; overload;
    /// <summary>Whether it contains the whole of another range (a superset or the same range).</summary>
    function Contains(const ARange: TIpRange): Boolean; overload;
    /// <summary>Whether the two ranges overlap.</summary>
    function Overlaps(const ARange: TIpRange): Boolean;
    /// <summary>The Nth address from the network (an out-of-range index wraps, not checked).</summary>
    function AddressAt(const AIndex: UInt64): TIpAddress;
    /// <summary>The enclosing range with a shorter prefix.</summary>
    function Supernet(const ANewPrefix: Integer): TIpRange;
    /// <summary>List of subnets split with a longer prefix (excessive splitting raises EConvertError).</summary>
    function Split(const ANewPrefix: Integer): TArray<TIpRange>;
    /// <summary>for-in enumerator of all addresses (network..last).</summary>
    function GetEnumerator: TIpRangeEnumerator;
    /// <summary>for-in enumeration of hosts only (FirstHost..LastHost).</summary>
    function Hosts: TIpHostsView;

    class operator Equal(const A, B: TIpRange): Boolean;
    class operator NotEqual(const A, B: TIpRange): Boolean;

    /// <summary>CIDR notation (e.g. 192.168.1.0/24).</summary>
    function ToString: string;
  end;

/// <summary>Whether two IPs belong to the same range of the same prefix length.</summary>
function SameSubnet(const AIp1, AIp2: string; const APrefixLen: Integer): Boolean; overload;
/// <summary>Whether two IPs are in the same range by a netmask (e.g. "255.255.255.0") (IPv4).</summary>
function SameSubnet(const AIp1, AIp2, ANetmask: string): Boolean; overload;

/// <summary>Netmask string to prefix length (number of consecutive 1 bits). -1 if not contiguous or in error.</summary>
function NetmaskToPrefix(const ANetmask: string): Integer;
/// <summary>Prefix length to netmask address string.</summary>
function PrefixToNetmask(const APrefix: Integer; const AFamily: TIpFamily = ipv4): string;

/// <summary>Whether the string is an IPv4 or IPv6 address.</summary>
function IsValidIp(const AText: string): Boolean;
/// <summary>Whether the string is an IPv4 address.</summary>
function IsValidIpv4(const AText: string): Boolean;
/// <summary>Whether the string is an IPv6 address.</summary>
function IsValidIpv6(const AText: string): Boolean;

/// <summary>3-way IP comparison (wrapper of TIpAddress.Compare, for sort callbacks).</summary>
function CompareIp(const A, B: TIpAddress): Integer;
/// <summary>Summarizes (aggregates) any [first..last] interval into the minimal list of CIDR blocks covering it.</summary>
function SummarizeRange(const AFirst, ALast: TIpAddress): TArray<TIpRange>; overload;
/// <summary>Parses two address strings and summarizes. Returns an empty array if parsing fails.</summary>
function SummarizeRange(const AFirst, ALast: string): TArray<TIpRange>; overload;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}Win32.Networking.WinSock{$ELSE}Net.IpText.Linux{$ENDIF};
{$ENDREGION}

{$REGION 'TIpFamilyHelper'}

function TIpFamilyHelper.ToString: string;
begin
  case Self of
  ipUnknown:
    Result := 'Unknown';
  ipv4:
    Result := 'IP4';
  ipv6:
    Result := 'IP6';
  end;
end;

{$ENDREGION}

{$REGION 'IPv4 수작업 파싱/표기'}

function ParseIpv4(const AText: string; out AB0, AB1, AB2, AB3: Byte): Boolean;
var
  LParts: TArray<string>;
begin
  Result := False;
  LParts := AText.Split(['.']);
  if (Length(LParts) <> 4) then
    Exit;

  var LVals: array[0..3] of Integer;
  for var I := 0 to 3 do
  begin
    var LPart := LParts[I];
    if (LPart = '') or (LPart.Length > 3) then
      Exit;
    // 주의: 앞자리 0 은 거부한다 — inet_aton 계열은 "010" 을 8진수(8)로, 이 파서는 10 으로 읽어 같은 글자가
    //   구성 요소마다 다른 주소가 된다(ACL 우회). inet_pton·RFC 6943 §3.1.1 과 같은 엄격한 점 10진만 받는다.
    if (LPart.Length > 1) and (LPart[1] = '0') then
      Exit;

    for var C in LPart do
      if not CharInSet(C, ['0'..'9']) then
        Exit;

    var LV := StrToIntDef(LPart, -1);
    if (LV < 0) or (LV > 255) then
      Exit;

    LVals[I] := LV;
  end;

  AB0 := Byte(LVals[0]);
  AB1 := Byte(LVals[1]);
  AB2 := Byte(LVals[2]);
  AB3 := Byte(LVals[3]);
  Result := True;
end;

{$ENDREGION}

{$REGION 'IPv6 inet_pton/ntop'}

function ParseIpv6(const AText: string; out ABytes: TBytes): Boolean;
var
  LRaw: array[0..15] of Byte;
begin
  Result := False;

  FillChar(LRaw, SizeOf(LRaw), 0);
  if (InetPtonW(Integer(AF_INET6), PWideChar(AText), @LRaw[0]) <> 1) then
    Exit;

  SetLength(ABytes, 16);
  Move(LRaw[0], ABytes[0], 16);
  Result := True;
end;

function FormatIpv6(const ABytes: array of Byte): string;
var
  LStr: array[0..63] of WideChar;
begin
  Result := '';

  FillChar(LStr, SizeOf(LStr), 0);
  if (InetNtopW(Integer(AF_INET6), @ABytes[0], @LStr[0], Length(LStr)) <> nil) then
    Result := string(PWideChar(@LStr[0]));
end;

{$ENDREGION}

{$REGION 'TIpAddress'}

function TIpAddress.ByteCount: Integer;
begin
  if (FFamily = ipv6) then
    Result := 16
  else
    Result := 4;
end;

function TIpAddress.BitCount: Integer;
begin
  if (FFamily = ipv6) then
    Result := 128
  else
    Result := 32;
end;

class function TIpAddress.TryParse(const AText: string; out AAddr: TIpAddress): Boolean;
var
  LText: string;
begin
  AAddr := Default(TIpAddress);
  LText := AText.Trim;
  if (LText = '') then Exit(False);

  if LText.Contains(':') then
  begin
    // 영역 ID(RFC 4007 의 "fe80::1%12")는 주소 값이 아니라 어느 인터페이스인지다 — 떼고 읽는다.
    // getnameinfo 가 링크 로컬 상대 주소를 이 꼴로 주므로, 남겨 두면 ACL 이 그 클라이언트를 거부한다.
    var LZone := LText.IndexOf('%');
    if (LZone >= 0) then
    begin
      if (LZone = 0) or (LZone = LText.Length - 1) then
      begin
        Exit(False);
      end;

      LText := LText.Substring(0, LZone);
    end;

    var LBytes: TBytes;
    if not ParseIpv6(LText, LBytes) then
      Exit(False);

    AAddr.FFamily := ipv6;
    Move(LBytes[0], AAddr.FBytes[0], 16);
    Result := True;
  end
  else
  begin
    var B0, B1, B2, B3: Byte;
    if not ParseIpv4(LText, B0, B1, B2, B3) then
      Exit(False);

    AAddr.FFamily := ipv4;
    AAddr.FBytes[0] := B0;
    AAddr.FBytes[1] := B1;
    AAddr.FBytes[2] := B2;
    AAddr.FBytes[3] := B3;
    Result := True;
  end;
end;

class function TIpAddress.Parse(const AText: string): TIpAddress;
begin
  if not TryParse(AText, Result) then
    raise EConvertError.CreateFmt('Invalid IP address: "%s"', [AText]);
end;

class function TIpAddress.FromBytes(const ABytes: TBytes): TIpAddress;
begin
  Result := Default(TIpAddress);
  case Length(ABytes) of
    4:
      begin
        Result.FFamily := ipv4;
        Move(ABytes[0], Result.FBytes[0], 4);
      end;
    16:
      begin
        Result.FFamily := ipv6;
        Move(ABytes[0], Result.FBytes[0], 16);
      end;
  end;
end;

class function TIpAddress.FromUInt32(const AValue: UInt32): TIpAddress;
begin
  Result := Default(TIpAddress);
  Result.FFamily := ipv4;
  Result.FBytes[0] := Byte(AValue shr 24);
  Result.FBytes[1] := Byte(AValue shr 16);
  Result.FBytes[2] := Byte(AValue shr 8);
  Result.FBytes[3] := Byte(AValue);
end;

class operator TIpAddress.Equal(const A, B: TIpAddress): Boolean;
begin
  Result := (A.FFamily = B.FFamily);
  if Result and (A.FFamily <> ipUnknown) then
    Result := CompareMem(@A.FBytes[0], @B.FBytes[0], A.ByteCount);
end;

class operator TIpAddress.NotEqual(const A, B: TIpAddress): Boolean;
begin
  Result := not (A = B);
end;

class function TIpAddress.Loopback(const AFamily: TIpFamily): TIpAddress;
begin
  Result := Default(TIpAddress);
  Result.FFamily := AFamily;
  if (AFamily = ipv4) then
  begin
    Result.FBytes[0] := 127;
    Result.FBytes[3] := 1;       // 127.0.0.1
  end
  else
  if (AFamily = ipv6) then
    Result.FBytes[15] := 1;      // ::1
end;

class function TIpAddress.Any(const AFamily: TIpFamily): TIpAddress;
begin
  Result := Default(TIpAddress);
  Result.FFamily := AFamily;   // 전부 0
end;

class function TIpAddress.Broadcast: TIpAddress;
begin
  Result := Default(TIpAddress);
  Result.FFamily := ipv4;
  FillChar(Result.FBytes[0], 4, $FF);
end;

class function TIpAddress.Compare(const A, B: TIpAddress): Integer;
begin
  if (A.FFamily <> B.FFamily) then
    Exit(Ord(A.FFamily) - Ord(B.FFamily));

  if (A.FFamily = ipUnknown) then
    Exit(0);

  for var I := 0 to A.ByteCount - 1 do
    if (A.FBytes[I] <> B.FBytes[I]) then
    begin
      if (A.FBytes[I] < B.FBytes[I]) then
        Exit(-1)
      else
        Exit(1);
    end;

  Result := 0;
end;

class operator TIpAddress.LessThan(const A, B: TIpAddress): Boolean;
begin
  Result := Compare(A, B) < 0;
end;

class operator TIpAddress.LessThanOrEqual(const A, B: TIpAddress): Boolean;
begin
  Result := Compare(A, B) <= 0;
end;

class operator TIpAddress.GreaterThan(const A, B: TIpAddress): Boolean;
begin
  Result := Compare(A, B) > 0;
end;

class operator TIpAddress.GreaterThanOrEqual(const A, B: TIpAddress): Boolean;
begin
  Result := Compare(A, B) >= 0;
end;

function TIpAddress.IsValid: Boolean;
begin
  Result := (FFamily <> ipUnknown);
end;

function TIpAddress.Family: TIpFamily;
begin
  Result := FFamily;
end;

function TIpAddress.ToString: string;
begin
  case FFamily of
  ipv4:
    Result := Format('%d.%d.%d.%d', [FBytes[0], FBytes[1], FBytes[2], FBytes[3]]);
  ipv6:
    Result := FormatIpv6(FBytes);
  else
    Result := '';
  end;
end;

function TIpAddress.ToBytes: TBytes;
begin
  SetLength(Result, ByteCount);
  if (FFamily <> ipUnknown) then
    Move(FBytes[0], Result[0], ByteCount);
end;

function TIpAddress.ToUInt32: UInt32;
begin
  if (FFamily = ipv4) then
    Result := (UInt32(FBytes[0]) shl 24) or (UInt32(FBytes[1]) shl 16) or
              (UInt32(FBytes[2]) shl 8) or UInt32(FBytes[3])
  else
    Result := 0;
end;

function TIpAddress.IsLoopback: Boolean;
begin
  case FFamily of
  ipv4:
    Result := (FBytes[0] = 127);
  ipv6:
    begin
      for var I := 0 to 14 do
        if (FBytes[I] <> 0) then
          Exit(False);

      Result := (FBytes[15] = 1);   // ::1
    end;
  else
    Result := False;
  end;
end;

function TIpAddress.IsPrivate: Boolean;
begin
  case FFamily of
  ipv4:
    Result := (FBytes[0] = 10) or
              ((FBytes[0] = 172) and (FBytes[1] >= 16) and (FBytes[1] <= 31)) or
              ((FBytes[0] = 192) and (FBytes[1] = 168));
  ipv6:
    Result := (FBytes[0] and $FE) = $FC;   // fc00::/7 (ULA)
  else
    Result := False;
  end;
end;

function TIpAddress.IsLinkLocal: Boolean;
begin
  case FFamily of
  ipv4:
    Result := (FBytes[0] = 169) and (FBytes[1] = 254);
  ipv6:
    Result := (FBytes[0] = $FE) and ((FBytes[1] and $C0) = $80);   // fe80::/10
  else
    Result := False;
  end;
end;

function TIpAddress.IsMulticast: Boolean;
begin
  case FFamily of
  ipv4:
    Result := (FBytes[0] and $F0) = $E0;   // 224.0.0.0/4
  ipv6:
    Result := (FBytes[0] = $FF);            // ff00::/8
  else
    Result := False;
  end;
end;

function TIpAddress.IsUnspecified: Boolean;
begin
  Result := IsValid;
  if Result then
    for var I := 0 to ByteCount - 1 do
      if (FBytes[I] <> 0) then
        Exit(False);
end;

function TIpAddress.MaskWith(const APrefixLen: Integer): TIpAddress;
var
  LPrefix: Integer;
begin
  Result := Self;
  if (FFamily = ipUnknown) then
    Exit;

  LPrefix := APrefixLen;
  if (LPrefix < 0) then
    LPrefix := 0;

  if (LPrefix > BitCount) then
    LPrefix := BitCount;

  for var I := 0 to ByteCount - 1 do
  begin
    var LBitPos := I * 8;
    if (LPrefix >= LBitPos + 8) then
      Continue                              // 바이트 전체 유지
    else
    if (LPrefix <= LBitPos) then
      Result.FBytes[I] := 0                 // 바이트 전체 0
    else
    begin
      var LKeep := LPrefix - LBitPos;       // 1..7
      Result.FBytes[I] := FBytes[I] and Byte($FF shl (8 - LKeep));
    end;
  end;
end;

function TIpAddress.Next: TIpAddress;
begin
  Result := Self;
  if (FFamily = ipUnknown) then
    Exit;

  for var I := ByteCount - 1 downto 0 do
  begin
    if (Result.FBytes[I] = $FF) then
      Result.FBytes[I] := 0                 // 캐리
    else
    begin
      Inc(Result.FBytes[I]);
      Break;
    end;
  end;
end;

function TIpAddress.Prev: TIpAddress;
begin
  Result := Self;
  if (FFamily = ipUnknown) then
    Exit;

  for var I := ByteCount - 1 downto 0 do
  begin
    if (Result.FBytes[I] = 0) then
      Result.FBytes[I] := $FF               // 보로
    else
    begin
      Dec(Result.FBytes[I]);
      Break;
    end;
  end;
end;

function TIpAddress.Add(const AOffset: UInt64): TIpAddress;
begin
  Result := Self;
  if (FFamily = ipUnknown) then
    Exit;

  var LRem := AOffset;
  var LCarry: Cardinal := 0;
  var I := ByteCount - 1;

  while (I >= 0) and ((LRem <> 0) or (LCarry <> 0)) do
  begin
    var LSum := Cardinal(Result.FBytes[I]) + Cardinal(LRem and $FF) + LCarry;
    Result.FBytes[I] := Byte(LSum);
    LCarry := LSum shr 8;
    LRem := LRem shr 8;
    Dec(I);
  end;
end;

function TIpAddress.Subtract(const AOffset: UInt64): TIpAddress;
begin
  Result := Self;
  if (FFamily = ipUnknown) then
    Exit;

  var LRem := AOffset;
  var LBorrow: Cardinal := 0;
  var I := ByteCount - 1;

  while (I >= 0) and ((LRem <> 0) or (LBorrow <> 0)) do
  begin
    var LSub := Cardinal(LRem and $FF) + LBorrow;
    var LCur := Cardinal(Result.FBytes[I]);
    if (LCur >= LSub) then
    begin
      Result.FBytes[I] := Byte(LCur - LSub);
      LBorrow := 0;
    end
    else
    begin
      Result.FBytes[I] := Byte(LCur + 256 - LSub);
      LBorrow := 1;
    end;
    LRem := LRem shr 8;
    Dec(I);
  end;
end;

function TIpAddress.ToExpandedString: string;
begin
  if (FFamily = ipv6) then
    Result := Format('%.2x%.2x:%.2x%.2x:%.2x%.2x:%.2x%.2x:%.2x%.2x:%.2x%.2x:%.2x%.2x:%.2x%.2x',
      [FBytes[0], FBytes[1], FBytes[2], FBytes[3], FBytes[4], FBytes[5], FBytes[6], FBytes[7],
       FBytes[8], FBytes[9], FBytes[10], FBytes[11], FBytes[12], FBytes[13], FBytes[14], FBytes[15]])
  else
    Result := ToString;
end;

function TIpAddress.ToPtrName: string;
begin
  case FFamily of
  ipv4:
    Result := Format('%d.%d.%d.%d.in-addr.arpa', [FBytes[3], FBytes[2], FBytes[1], FBytes[0]]);
  ipv6:
    begin
      const HEX = '0123456789abcdef';
      var LSB := TStringBuilder.Create;
      try
        for var I := 15 downto 0 do
        begin
          LSB.Append(HEX[(FBytes[I] and $0F) + 1]).Append('.');
          LSB.Append(HEX[(FBytes[I] shr 4) + 1]).Append('.');
        end;
        LSB.Append('ip6.arpa');
        Result := LSB.ToString;
      finally
        LSB.Free;
      end;
    end;
  else
    Result := '';
  end;
end;

function TIpAddress.IsBroadcast: Boolean;
begin
  Result := (FFamily = ipv4) and
            (FBytes[0] = $FF) and
            (FBytes[1] = $FF) and
            (FBytes[2] = $FF) and
            (FBytes[3] = $FF);
end;

function TIpAddress.IsDocumentation: Boolean;
begin
  case FFamily of
  ipv4:
    Result := ((FBytes[0] = 192) and (FBytes[1] = 0) and (FBytes[2] = 2)) or
              ((FBytes[0] = 198) and (FBytes[1] = 51) and (FBytes[2] = 100)) or
              ((FBytes[0] = 203) and (FBytes[1] = 0) and (FBytes[2] = 113));
  ipv6:
    Result := (FBytes[0] = $20) and (FBytes[1] = $01) and (FBytes[2] = $0D) and (FBytes[3] = $B8);
  else
    Result := False;
  end;
end;

function TIpAddress.IsCarrierGradeNat: Boolean;
begin
  Result := (FFamily = ipv4) and (FBytes[0] = 100) and (FBytes[1] >= 64) and (FBytes[1] <= 127);
end;

function TIpAddress.IsReserved: Boolean;
begin
  Result := (FFamily = ipv4) and ((FBytes[0] and $F0) = $F0);   // 240.0.0.0/4
end;

function TIpAddress.IsIPv4Mapped: Boolean;
begin
  Result := (FFamily = ipv6) and (FBytes[10] = $FF) and (FBytes[11] = $FF);
  if Result then
    for var I := 0 to 9 do
      if (FBytes[I] <> 0) then
        Exit(False);
end;

function TIpAddress.IsGlobal: Boolean;
begin
  Result := IsValid and not (IsUnspecified or IsLoopback or IsPrivate or IsLinkLocal or
            IsMulticast or IsDocumentation or IsReserved or IsCarrierGradeNat or IsBroadcast);
end;

function TIpAddress.MapToIPv6: TIpAddress;
begin
  if (FFamily <> ipv4) then Exit(Self);
  Result := Default(TIpAddress);
  Result.FFamily := ipv6;
  Result.FBytes[10] := $FF;
  Result.FBytes[11] := $FF;
  Result.FBytes[12] := FBytes[0];
  Result.FBytes[13] := FBytes[1];
  Result.FBytes[14] := FBytes[2];
  Result.FBytes[15] := FBytes[3];
end;

function TIpAddress.UnmapIPv4: TIpAddress;
begin
  if not IsIPv4Mapped then
    Exit(Self);

  Result := Default(TIpAddress);
  Result.FFamily := ipv4;
  Result.FBytes[0] := FBytes[12];
  Result.FBytes[1] := FBytes[13];
  Result.FBytes[2] := FBytes[14];
  Result.FBytes[3] := FBytes[15];
end;

{$ENDREGION}

{$REGION 'TIpRangeEnumerator / TIpHostsView'}
class function TIpRangeEnumerator.Create(const AFrom, ATo: TIpAddress): TIpRangeEnumerator;
begin
  Result.FNext := AFrom;
  Result.FLast := ATo;
  Result.FCurrent := Default(TIpAddress);
  // from 이 무효이거나 from > to 면 빈 열거
  Result.FFinished := (not AFrom.IsValid) or (AFrom.Family <> ATo.Family) or (AFrom > ATo);
end;

function TIpRangeEnumerator.MoveNext: Boolean;
begin
  if FFinished then
    Exit(False);

  FCurrent := FNext;
  Result := True;
  if (FCurrent = FLast) then
    FFinished := True             // 마지막 항목 후 종료
  else
    FNext := FCurrent.Next;
end;

class function TIpHostsView.Create(const AFrom, ATo: TIpAddress): TIpHostsView;
begin
  Result.FFrom := AFrom;
  Result.FTo := ATo;
end;

function TIpHostsView.GetEnumerator: TIpRangeEnumerator;
begin
  Result := TIpRangeEnumerator.Create(FFrom, FTo);
end;

{$ENDREGION}

{$REGION 'TIpRange'}
class function TIpRange.Create(const AAddr: TIpAddress; const APrefix: Integer): TIpRange;
var
  LPrefix: Integer;
begin
  LPrefix := APrefix;
  if (LPrefix < 0) then
    LPrefix := 0;

  if AAddr.IsValid and (LPrefix > AAddr.BitCount) then
    LPrefix := AAddr.BitCount;

  Result.FPrefix := LPrefix;
  Result.FNetwork := AAddr.MaskWith(LPrefix);
end;

class function TIpRange.TryParse(const ACidr: string; out ARange: TIpRange): Boolean;
var
  LAddr: TIpAddress;
  LPrefix: Integer;
begin
  ARange := Default(TIpRange);
  var LParts := ACidr.Trim.Split(['/']);
  if (Length(LParts) = 0) or (Length(LParts) > 2) then
    Exit(False);

  if not TIpAddress.TryParse(LParts[0], LAddr) then
    Exit(False);

  if (Length(LParts) = 2) then
  begin
    LPrefix := StrToIntDef(LParts[1].Trim, -1);
    if (LPrefix < 0) or (LPrefix > LAddr.BitCount) then
      Exit(False);
  end
  else
    LPrefix := LAddr.BitCount;   // 프리픽스 생략 → 단일 호스트

  ARange := TIpRange.Create(LAddr, LPrefix);
  Result := True;
end;

class function TIpRange.Parse(const ACidr: string): TIpRange;
begin
  if not TryParse(ACidr, Result) then
    raise EConvertError.CreateFmt('Invalid CIDR: "%s"', [ACidr]);
end;

function TIpRange.IsValid: Boolean;
begin
  Result := FNetwork.IsValid;
end;

function TIpRange.Family: TIpFamily;
begin
  Result := FNetwork.Family;
end;

function TIpRange.PrefixLength: Integer;
begin
  Result := FPrefix;
end;

function TIpRange.NetworkAddress: TIpAddress;
begin
  Result := FNetwork;
end;

function TIpRange.LastAddress: TIpAddress;
begin
  // 네트워크 주소에 모든 호스트 비트를 1 로
  Result := FNetwork;

  for var I := 0 to FNetwork.ByteCount - 1 do
  begin
    var LBitPos := I * 8;
    if (FPrefix <= LBitPos) then
      Result.FBytes[I] := $FF
    else
    if (FPrefix >= LBitPos + 8) then
      // 유지
    else
    begin
      var LHostBits := 8 - (FPrefix - LBitPos);
      Result.FBytes[I] := FNetwork.FBytes[I] or Byte($FF shr (8 - LHostBits));
    end;
  end;
end;

function TIpRange.BroadcastAddress: TIpAddress;
begin
  Result := LastAddress;
end;

function TIpRange.FirstHost: TIpAddress;
begin
  // IPv4 /31,/32 및 IPv6 는 네트워크 주소 자체가 첫 호스트
  if (Family = ipv4) and (FPrefix <= 30) then
    Result := FNetwork.Next
  else
    Result := FNetwork;
end;

function TIpRange.LastHost: TIpAddress;
begin
  if (Family = ipv4) and (FPrefix <= 30) then
    Result := LastAddress.Prev          // 브로드캐스트 제외
  else
    Result := LastAddress;
end;

function TIpRange.Netmask: TIpAddress;
begin
  Result := Default(TIpAddress);
  Result.FFamily := Family;
  for var I := 0 to FNetwork.ByteCount - 1 do
  begin
    var LBitPos := I * 8;
    if (FPrefix >= LBitPos + 8) then
      Result.FBytes[I] := $FF
    else
    if (FPrefix <= LBitPos) then
      Result.FBytes[I] := 0
    else
      Result.FBytes[I] := Byte($FF shl (8 - (FPrefix - LBitPos)));
  end;
end;

function TIpRange.AddressCount: UInt64;
begin
  var LHostBits := FNetwork.BitCount - FPrefix;
  if (LHostBits >= 64) then
    Result := High(UInt64)              // 오버플로 캡
  else
    Result := UInt64(1) shl LHostBits;
end;

function TIpRange.HostCount: UInt64;
begin
  if (Family = ipv4) then
  begin
    case FPrefix of
      32: Result := 1;
      31: Result := 2;                  // RFC 3021 (point-to-point)
    else
      Result := AddressCount - 2;       // 네트워크 + 브로드캐스트 제외
    end;
  end
  else
    Result := AddressCount;
end;

function TIpRange.WildcardMask: TIpAddress;
begin
  Result := Netmask;
  for var I := 0 to Result.ByteCount - 1 do
    Result.FBytes[I] := Byte(not Result.FBytes[I]);
end;

function TIpRange.IsSingleAddress: Boolean;
begin
  Result := FNetwork.IsValid and (FPrefix = FNetwork.BitCount);
end;

function TIpRange.Contains(const AAddr: TIpAddress): Boolean;
var
  LAddr: TIpAddress;
begin
  // 주의: 듀얼 스택 소켓은 IPv4 상대를 ::ffff:a.b.c.d 로 준다 — IPv4 범위는 그 주소도 덮어야 한다(ACL 우회 방지).
  //   반대로 ::ffff:0:0/96 안의 IPv6 범위는 IPv4 주소를 매핑해 본다. ::/0 처럼 넓은 IPv6 범위는 IPv4 를 덮지 않는다.
  LAddr := AAddr;
  if (Family = ipv4) and LAddr.IsIPv4Mapped then
  begin
    LAddr := LAddr.UnmapIPv4;
  end
  else if (Family = ipv6) and (LAddr.Family = ipv4) and (FPrefix >= 96) and FNetwork.IsIPv4Mapped then
  begin
    LAddr := LAddr.MapToIPv6;
  end;
  Result := (LAddr.Family = Family) and (LAddr.MaskWith(FPrefix) = FNetwork);
end;

function TIpRange.Contains(const ARange: TIpRange): Boolean;
begin
  Result :=
    (ARange.Family = Family) and
    (ARange.FPrefix >= FPrefix) and
    (ARange.FNetwork.MaskWith(FPrefix) = FNetwork);
end;

function TIpRange.Overlaps(const ARange: TIpRange): Boolean;
begin
  if (ARange.Family <> Family) then
    Exit(False);

  if (FPrefix <= ARange.FPrefix) then
    Result := ARange.FNetwork.MaskWith(FPrefix) = FNetwork
  else
    Result := FNetwork.MaskWith(ARange.FPrefix) = ARange.FNetwork;
end;

function TIpRange.AddressAt(const AIndex: UInt64): TIpAddress;
begin
  Result := FNetwork.Add(AIndex);
end;

function TIpRange.Supernet(const ANewPrefix: Integer): TIpRange;
var
  LPrefix: Integer;
begin
  LPrefix := ANewPrefix;
  if (LPrefix < 0) then
    LPrefix := 0;

  if (LPrefix > FPrefix) then
    LPrefix := FPrefix;   // 상위넷은 더 짧은 프리픽스

  Result := TIpRange.Create(FNetwork, LPrefix);
end;

function TIpRange.Split(const ANewPrefix: Integer): TArray<TIpRange>;
begin
  Result := nil;
  if not FNetwork.IsValid then
    Exit;

  if (ANewPrefix = FPrefix) then
  begin
    Result := [Self];
    Exit;
  end;

  if (ANewPrefix < FPrefix) then
    raise EConvertError.CreateFmt('Split prefix /%d 는 현재 /%d 보다 짧습니다(Supernet 사용)', [ANewPrefix, FPrefix]);

  if (ANewPrefix > FNetwork.BitCount) then
    raise EConvertError.CreateFmt('Split prefix /%d 범위 초과', [ANewPrefix]);

  var LNewBits := ANewPrefix - FPrefix;
  // 분할 결과 항목 수 상한 — 1MB(2^20) 까지는 너무 큼. 256분할(2^8) 권장 한도.
  // 호출자가 큰 prefix 차이를 우연/실수로 넘기면 즉시 OOM/CPU DoS — fail-fast.
  if (LNewBits > 8) then
    raise EConvertError.CreateFmt('Split 결과가 너무 많습니다(2^%d, max 2^8=256)', [LNewBits]);

  var LCount := 1 shl LNewBits;
  SetLength(Result, LCount);
  for var I := 0 to LCount - 1 do
  begin
    var LAddr := FNetwork;
    for var K := 0 to LNewBits - 1 do
      if (((I shr (LNewBits - 1 - K)) and 1) = 1) then
      begin
        var LGBit := FPrefix + K;
        LAddr.FBytes[LGBit div 8] := LAddr.FBytes[LGBit div 8] or Byte(1 shl (7 - (LGBit mod 8)));
      end;

    Result[I] := TIpRange.Create(LAddr, ANewPrefix);
  end;
end;

function TIpRange.GetEnumerator: TIpRangeEnumerator;
begin
  Result := TIpRangeEnumerator.Create(FNetwork, LastAddress);
end;

function TIpRange.Hosts: TIpHostsView;
begin
  Result := TIpHostsView.Create(FirstHost, LastHost);
end;

class operator TIpRange.Equal(const A, B: TIpRange): Boolean;
begin
  Result := (A.FPrefix = B.FPrefix) and (A.FNetwork = B.FNetwork);
end;

class operator TIpRange.NotEqual(const A, B: TIpRange): Boolean;
begin
  Result := not (A = B);
end;

function TIpRange.ToString: string;
begin
  Result := FNetwork.ToString + '/' + FPrefix.ToString;
end;

{$ENDREGION}

{$REGION 'standalone helpers'}
function SameSubnet(const AIp1, AIp2: string; const APrefixLen: Integer): Boolean;
var
  LA, LB: TIpAddress;
begin
  Result :=
    TIpAddress.TryParse(AIp1, LA) and
    TIpAddress.TryParse(AIp2, LB) and
    (LA.Family = LB.Family) and
    (LA.MaskWith(APrefixLen) = LB.MaskWith(APrefixLen));
end;

function SameSubnet(const AIp1, AIp2, ANetmask: string): Boolean;
begin
  var LPrefix := NetmaskToPrefix(ANetmask);
  if (LPrefix < 0) then
    Exit(False);

  Result := SameSubnet(AIp1, AIp2, LPrefix);
end;

function NetmaskToPrefix(const ANetmask: string): Integer;
var
  LAddr: TIpAddress;
begin
  Result := -1;
  if not TIpAddress.TryParse(ANetmask, LAddr) then
    Exit;

  var LBytes := LAddr.ToBytes;
  var LPrefix := 0;
  var LSeenZero := False;
  for var LByte in LBytes do
    for var LBit := 7 downto 0 do
    begin
      if ((LByte shr LBit) and 1) = 1 then
      begin
        if LSeenZero then Exit(-1);     // 1 뒤에 다시 1 → 비연속
        Inc(LPrefix);
      end
      else
        LSeenZero := True;
    end;

  Result := LPrefix;
end;

function PrefixToNetmask(const APrefix: Integer; const AFamily: TIpFamily): string;
var
  LAddr: TIpAddress;
begin
  LAddr := Default(TIpAddress);
  LAddr.FFamily := AFamily;
  var LRange := TIpRange.Create(LAddr, APrefix);   // 네트워크는 0, 마스크만 필요
  Result := LRange.Netmask.ToString;
end;

function IsValidIp(const AText: string): Boolean;
var
  LAddr: TIpAddress;
begin
  Result := TIpAddress.TryParse(AText, LAddr);
end;

function IsValidIpv4(const AText: string): Boolean;
var
  LAddr: TIpAddress;
begin
  Result := TIpAddress.TryParse(AText, LAddr) and (LAddr.Family = ipv4);
end;

function IsValidIpv6(const AText: string): Boolean;
var
  LAddr: TIpAddress;
begin
  Result := TIpAddress.TryParse(AText, LAddr) and (LAddr.Family = ipv6);
end;

function CompareIp(const A, B: TIpAddress): Integer;
begin
  Result := TIpAddress.Compare(A, B);
end;

function SummarizeRange(const AFirst, ALast: TIpAddress): TArray<TIpRange>;
begin
  Result := nil;
  if (not AFirst.IsValid) or (AFirst.Family <> ALast.Family) or (AFirst > ALast) then
    Exit;

  var LMax := TIpRange.Create(AFirst, 0).LastAddress;   // 패밀리의 all-ones
  var LCur := AFirst;
  while True do
  begin
    // LCur 에서 시작해 [LCur..ALast] 안에 정렬되어 들어가는 가장 큰 블록 찾기
    var LPrefix := LCur.BitCount;
    while (LPrefix > 0) do
    begin
      var LTest := TIpRange.Create(LCur, LPrefix - 1);
      if (LTest.NetworkAddress = LCur) and (LTest.LastAddress <= ALast) then
        Dec(LPrefix)
      else
        Break;
    end;

    var LBlock := TIpRange.Create(LCur, LPrefix);
    Result := Result + [LBlock];

    var LBlockLast := LBlock.LastAddress;
    if (LBlockLast = ALast) or (LBlockLast = LMax) then Break;   // 완료/오버플로 방지
    LCur := LBlockLast.Next;
  end;
end;

function SummarizeRange(const AFirst, ALast: string): TArray<TIpRange>;
var
  LA, LB: TIpAddress;
begin
  if TIpAddress.TryParse(AFirst, LA) and TIpAddress.TryParse(ALast, LB) then
    Result := SummarizeRange(LA, LB)
  else
    Result := nil;
end;

{$ENDREGION}

end.
