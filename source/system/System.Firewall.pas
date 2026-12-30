/// <summary>
///   Reads the state and rules of Windows Firewall. There is no feature to change them.
/// </summary>
/// <remarks>
///   <code>
///   for var Rule in TFirewall.RulesForPort(8080) do
///     Memo1.Lines.Add(Rule.Name);
///   </code>
///
///   <para>Reads without administrator rights. If it cannot read, an exception (<c>EOSError</c>) is raised rather than
///   an empty list.</para>
///   <para>Warning: having a rule does not mean the connection works. Block rules come before allow rules, another
///   vendor's firewall or a router may block it, and company group policy can make this PC's rules ignored.</para>
///   <para>Can be called from any thread. There are usually hundreds of rules, so reading all takes a little time.</para>
/// </remarks>
unit System.Firewall;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>Kind of network. Each network is assigned one.</summary>
  TFirewallProfile = (fpDomain, fpPrivate, fpPublic);
  TFirewallProfiles = set of TFirewallProfile;

  TFirewallDirection = (fdIn, fdOut);

  /// <summary>Settings of one kind.</summary>
  TFirewallProfileInfo = record
    Profile: TFirewallProfile;
    /// <summary>Whether it is used for the currently connected network.</summary>
    Active: Boolean;
    Enabled: Boolean;
    /// <summary>Whether all incoming connections are blocked even if there are allow rules.</summary>
    BlocksAllInbound: Boolean;
    /// <summary>Whether incoming connections are allowed when no rule matches. Usually False.</summary>
    AllowsInbound: Boolean;
    /// <summary>Whether outgoing connections are allowed when no rule matches. Usually True.</summary>
    AllowsOutbound: Boolean;
  end;

  /// <summary>One rule.</summary>
  TFirewallRule = record
    Name: string;
    Description: string;
    Group: string;
    Direction: TFirewallDirection;
    Enabled: Boolean;
    /// <summary>Whether it is an allow rule. False means a block rule.</summary>
    Allows: Boolean;
    Profiles: TFirewallProfiles;
    /// <summary>IP protocol number: TCP 6, UDP 17, all 256.</summary>
    Protocol: Integer;
    /// <summary><c>80,443,5000-5010</c>, <c>*</c> or a name such as <c>RPC</c>. Empty text for protocols without ports.</summary>
    LocalPorts: string;
    RemotePorts: string;
    LocalAddresses: string;
    RemoteAddresses: string;
    /// <summary>Only for this program. Empty text means all programs.</summary>
    FileName: string;
    /// <summary>Only for this service. Empty text does not filter.</summary>
    ServiceName: string;

    /// <summary>Name such as <c>TCP</c>, <c>UDP</c>, <c>ICMPv4</c>. The number if unknown.</summary>
    function ProtocolText: string;
    /// <summary>Whether a port of this PC is in the rule. Ports written as names (<c>RPC</c>) have unknown numbers and are
///   not included.</summary>
    function CoversPort(APort: Word): Boolean;
  end;

  /// <summary>Firewall query.</summary>
  TFirewall = class
  public
    /// <summary>Settings of the three kinds of network.</summary>
    class function Profiles: TArray<TFirewallProfileInfo>; static;
    /// <summary>Whether it is on for the connected network. With several connected kinds, True only if all are on.</summary>
    class function Enabled: Boolean; static;

    /// <summary>All rules. Disabled ones are included.</summary>
    class function Rules: TArray<TFirewallRule>; static;
    /// <summary>Rules that name a program.</summary>
    class function RulesForFile(const AFileName: string): TArray<TFirewallRule>; static;
    /// <summary>Enabled rules that apply to incoming connections on this port: both allow and block. Those applying only to
///   a particular program are included.</summary>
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
        var Value: OleVariant := Unassigned;
        var Count: Cardinal := 0;
        var Code := Walker.Next(1, Value, Count);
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
