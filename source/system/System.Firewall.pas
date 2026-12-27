/// <summary>
///   Windows 방화벽의 상태와 규칙을 읽습니다. 바꾸는 기능은 없습니다.
/// </summary>
/// <remarks>
///   <code>
///   for var Rule in TFirewall.RulesForPort(8080) do
///     Memo1.Lines.Add(Rule.Name);
///   </code>
///
///   <para>관리자가 아니어도 읽는다. 읽지 못하면 빈 목록이 아니라 예외(<c>EOSError</c>)가 난다.</para>
///   <para>주의: 규칙이 있다고 연결이 된다는 뜻은 아니다. 막는 규칙이 허용보다 먼저이고, 다른 회사의 방화벽이나 공유기가
///   막기도 하며, 회사의 그룹 정책이 이 PC 의 규칙을 무시하게 할 수 있다.</para>
///   <para>어느 스레드에서 불러도 된다. 규칙은 보통 수백 개라 모두 읽는 데 시간이 조금 걸린다.</para>
/// </remarks>
unit System.Firewall;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>네트워크의 종류. 네트워크마다 하나가 정해진다.</summary>
  TFirewallProfile = (fpDomain, fpPrivate, fpPublic);
  TFirewallProfiles = set of TFirewallProfile;

  TFirewallDirection = (fdIn, fdOut);

  /// <summary>한 종류의 설정.</summary>
  TFirewallProfileInfo = record
    Profile: TFirewallProfile;
    /// <summary>지금 연결된 네트워크에 쓰이는지.</summary>
    Active: Boolean;
    Enabled: Boolean;
    /// <summary>허용 규칙이 있어도 들어오는 연결을 모두 막는지.</summary>
    BlocksAllInbound: Boolean;
    /// <summary>맞는 규칙이 없을 때 들어오는 연결을 허용하는지. 보통 False.</summary>
    AllowsInbound: Boolean;
    /// <summary>맞는 규칙이 없을 때 나가는 연결을 허용하는지. 보통 True.</summary>
    AllowsOutbound: Boolean;
  end;

  /// <summary>규칙 하나.</summary>
  TFirewallRule = record
    Name: string;
    Description: string;
    Group: string;
    Direction: TFirewallDirection;
    Enabled: Boolean;
    /// <summary>허용하는 규칙인지. False 면 막는 규칙.</summary>
    Allows: Boolean;
    Profiles: TFirewallProfiles;
    /// <summary>IP 프로토콜 번호: TCP 6, UDP 17, 모두 256.</summary>
    Protocol: Integer;
    /// <summary><c>80,443,5000-5010</c>, <c>*</c> 나 <c>RPC</c> 같은 이름. 포트가 없는 프로토콜이면 빈 글.</summary>
    LocalPorts: string;
    RemotePorts: string;
    LocalAddresses: string;
    RemoteAddresses: string;
    /// <summary>이 프로그램에만. 빈 글이면 모든 프로그램.</summary>
    FileName: string;
    /// <summary>이 서비스에만. 빈 글이면 가리지 않는다.</summary>
    ServiceName: string;

    /// <summary><c>TCP</c>, <c>UDP</c>, <c>ICMPv4</c> 같은 이름. 모르면 번호.</summary>
    function ProtocolText: string;
    /// <summary>이 PC 의 포트가 규칙에 드는지. 이름으로 적힌 포트(<c>RPC</c>)는 번호를 알 수 없어 들지 않는다.</summary>
    function CoversPort(APort: Word): Boolean;
  end;

  /// <summary>방화벽 조회.</summary>
  TFirewall = class
  public
    /// <summary>네트워크 종류 셋의 설정.</summary>
    class function Profiles: TArray<TFirewallProfileInfo>; static;
    /// <summary>지금 연결된 네트워크에서 켜져 있는지. 연결된 종류가 여럿이면 모두 켜져 있어야 True.</summary>
    class function Enabled: Boolean; static;

    /// <summary>규칙 모두. 꺼 둔 것도 나온다.</summary>
    class function Rules: TArray<TFirewallRule>; static;
    /// <summary>프로그램을 적은 규칙.</summary>
    class function RulesForFile(const AFileName: string): TArray<TFirewallRule>; static;
    /// <summary>이 포트로 들어오는 연결에 걸리는 켜진 규칙: 허용과 막음 모두. 특정 프로그램에만 걸리는 것도 나온다.</summary>
    /// <param name="AProtocol">TCP 6, UDP 17.</param>
    class function RulesForPort(APort: Word; AProtocol: Integer = 6): TArray<TFirewallRule>; static;
  end;

resourcestring
  SFirewallFailed = 'Windows 방화벽을 읽지 못했습니다: %s';

implementation

{$REGION 'uses'}
uses
  System.ComCalls,
  System.Lang,
  System.Variants,
  Winapi.Windows,
  Win32.Foundation,
  Win32.NetworkManagement.WindowsFirewall,
  Win32.System.Com,
  Win32.System.Ole,
  Win32.System.Variant,
  Win32.UI.Shell;
{$ENDREGION}

const
  CLSID_FIREWALL_POLICY: TGUID = '{E2B3C97F-6AE1-41AC-817A-F6F92166D7DD}';
  NATIVE_PROFILES: array[TFirewallProfile] of Integer = (NET_FW_PROFILE2_DOMAIN, NET_FW_PROFILE2_PRIVATE, NET_FW_PROFILE2_PUBLIC);
  ANY_PROTOCOL = 256;

procedure Check(ACode: HRESULT);
begin
  if ACode >= 0 then
    Exit;
  var Error := EOSError.Create(SRes(@SFirewallFailed, [ComErrorText(ACode)]));
  Error.ErrorCode := ACode;
  raise Error;
end;

function OpenPolicy: INetFwPolicy2;
begin
  Result := nil;
  Check(CoCreateInstance(CLSID_FIREWALL_POLICY, nil, CLSCTX_INPROC_SERVER, INetFwPolicy2, Result));
end;

{ @FirewallAPI.dll,-28502 처럼 자원을 가리키는 글을 그 글로 }
function Readable(const AText: string): string;
begin
  Result := AText;
  if not AText.StartsWith('@') then
    Exit;
  var Buffer: array[0..1023] of WideChar;
  if SHLoadIndirectString(PWideChar(AText), @Buffer[0], Length(Buffer)) >= 0 then
    Result := PWideChar(@Buffer[0]);
end;

function ProfilesOf(ABits: Integer): TFirewallProfiles;
begin
  Result := [];
  for var Profile := Low(TFirewallProfile) to High(TFirewallProfile) do
  begin
    if ABits and NATIVE_PROFILES[Profile] <> 0 then
      Include(Result, Profile);
  end;
end;

function ReadRule(const ARule: INetFwRule): TFirewallRule;
begin
  Result := Default(TFirewallRule);
  var Raw: BSTR := nil;
  Check(ARule.get_Name(Raw));
  Result.Name := Readable(TakeBstr(Raw));
  Check(ARule.get_Description(Raw));
  Result.Description := Readable(TakeBstr(Raw));
  Check(ARule.get_Grouping(Raw));
  Result.Group := Readable(TakeBstr(Raw));
  Check(ARule.get_ApplicationName(Raw));
  Result.FileName := TakeBstr(Raw);
  Check(ARule.get_ServiceName(Raw));
  Result.ServiceName := TakeBstr(Raw);
  Check(ARule.get_LocalPorts(Raw));
  Result.LocalPorts := TakeBstr(Raw);
  Check(ARule.get_RemotePorts(Raw));
  Result.RemotePorts := TakeBstr(Raw);
  Check(ARule.get_LocalAddresses(Raw));
  Result.LocalAddresses := TakeBstr(Raw);
  Check(ARule.get_RemoteAddresses(Raw));
  Result.RemoteAddresses := TakeBstr(Raw);

  Check(ARule.get_Protocol(Result.Protocol));
  var Bits := 0;
  Check(ARule.get_Profiles(Bits));
  Result.Profiles := ProfilesOf(Bits);

  var Direction: NET_FW_RULE_DIRECTION := NET_FW_RULE_DIR_IN;
  Check(ARule.get_Direction(Direction));
  Result.Direction := if Direction = NET_FW_RULE_DIR_OUT then fdOut else fdIn;

  var Action: NET_FW_ACTION := NET_FW_ACTION_BLOCK;
  Check(ARule.get_Action(Action));
  Result.Allows := Action = NET_FW_ACTION_ALLOW;

  var Enabled: VARIANT_BOOL := 0;
  Check(ARule.get_Enabled(Enabled));
  Result.Enabled := Enabled <> 0;
end;

{$REGION 'TFirewallRule'}
function TFirewallRule.ProtocolText: string;
begin
  case Protocol of
    1: Result := 'ICMPv4';
    2: Result := 'IGMP';
    6: Result := 'TCP';
    17: Result := 'UDP';
    41: Result := 'IPv6';
    47: Result := 'GRE';
    58: Result := 'ICMPv6';
    ANY_PROTOCOL: Result := '*';
  else
    Result := Protocol.ToString;
  end;
end;

function TFirewallRule.CoversPort(APort: Word): Boolean;
begin
  { 프로토콜을 가리지 않는 규칙에는 포트가 없다: 모든 포트다 }
  if (Protocol = ANY_PROTOCOL) or (LocalPorts = '*') then
    Exit(True);

  for var Part in LocalPorts.Split([',']) do
  begin
    var Ends := Part.Trim.Split(['-']);
    var First: Integer;
    if (Length(Ends) = 0) or not TryStrToInt(Ends[0], First) then
      Continue;
    var Last := First;
    if (Length(Ends) > 1) and not TryStrToInt(Ends[1], Last) then
      Continue;
    if (APort >= First) and (APort <= Last) then
      Exit(True);
  end;
  Result := False;
end;
{$ENDREGION}

{$REGION 'TFirewall'}
class function TFirewall.Profiles: TArray<TFirewallProfileInfo>;
begin
  var Items: TArray<TFirewallProfileInfo> := nil;
  InCom(
    procedure
    begin
      var Policy := OpenPolicy;
      var Active := 0;
      Check(Policy.get_CurrentProfileTypes(Active));

      for var Profile := Low(TFirewallProfile) to High(TFirewallProfile) do
      begin
        var Native := NATIVE_PROFILES[Profile];
        var Info := Default(TFirewallProfileInfo);
        Info.Profile := Profile;
        Info.Active := Active and Native <> 0;

        var Flag: VARIANT_BOOL := 0;
        Check(Policy.get_FirewallEnabled(Native, Flag));
        Info.Enabled := Flag <> 0;
        Check(Policy.get_BlockAllInboundTraffic(Native, Flag));
        Info.BlocksAllInbound := Flag <> 0;

        var Action: NET_FW_ACTION := NET_FW_ACTION_BLOCK;
        Check(Policy.get_DefaultInboundAction(Native, Action));
        Info.AllowsInbound := Action = NET_FW_ACTION_ALLOW;
        Check(Policy.get_DefaultOutboundAction(Native, Action));
        Info.AllowsOutbound := Action = NET_FW_ACTION_ALLOW;
        Items := Items + [Info];
      end;
    end);
  Result := Items;
end;

class function TFirewall.Enabled: Boolean;
begin
  Result := True;
  for var Info in Profiles do
  begin
    if Info.Active and not Info.Enabled then
      Exit(False);
  end;
end;

class function TFirewall.Rules: TArray<TFirewallRule>;
begin
  var Items: TArray<TFirewallRule> := nil;
  InCom(
    procedure
    begin
      var List: INetFwRules := nil;
      Check(OpenPolicy.get_Rules(List));
      var Source: IUnknown := nil;
      Check(List.get__NewEnum(Source));
      var Walker := Source as IEnumVARIANT;

      while True do
      begin
        var Value: Variant := Unassigned;
        var Count: Cardinal := 0;
        var Code := Walker.Next(1, PVARIANT_(@Value), Count);
        Check(Code);
        if (Code <> S_OK) or (Count = 0) then
          Break;
        Items := Items + [ReadRule(IUnknown(Value) as INetFwRule)];
      end;
    end);
  Result := Items;
end;

class function TFirewall.RulesForFile(const AFileName: string): TArray<TFirewallRule>;
begin
  Result := nil;
  for var Rule in Rules do
  begin
    if SameText(Rule.FileName, AFileName) then
      Result := Result + [Rule];
  end;
end;

class function TFirewall.RulesForPort(APort: Word; AProtocol: Integer): TArray<TFirewallRule>;
begin
  Result := nil;
  for var Rule in Rules do
  begin
    if Rule.Enabled and (Rule.Direction = fdIn) and ((Rule.Protocol = AProtocol) or (Rule.Protocol = ANY_PROTOCOL)) and
      Rule.CoversPort(APort) then
      Result := Result + [Rule];
  end;
end;
{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  FirewallResStrings: array[0..0] of TResStringItem;

initialization
  FirewallResStrings[0].Res := @SFirewallFailed; FirewallResStrings[0].Name := 'SFirewallFailed';
  RegisterLangStrings('System.Firewall', FirewallResStrings);

finalization
  UnregisterLangStrings(FirewallResStrings);

end.
