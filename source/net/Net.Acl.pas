{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       IP access control (blacklist/whitelist) — single IPs and CIDR ranges             }
{                                                                              }
{******************************************************************************}
unit Net.Acl;

{
  IP-based access control list (ACL). Supports both single IPs ("1.2.3.4") and CIDR ranges ("10.0.0.0/8").
  Matched with TIpRange of [[Net.IpUtils]]. Thread-safe.

  Mode:
    amBlacklistOnly — rejected if in the blacklist, otherwise allowed.
    amWhitelistOnly — allowed if in the whitelist, otherwise rejected.
    amMixed(default) — reject by blacklist first → if the whitelist is not empty, allow only the whitelist →
                      otherwise allow.
                      (using only the blacklist behaves like a blacklist, only the whitelist like a whitelist)

  Warning: what this ACL blocks and cannot block behind a proxy

  It is judged at the point of accepting the connection, as in THttpServer.OnAdmit(Net.Http.Server),
  with Acl.IsAllowed(APeer.HostText). That is before HTTP is parsed, so
  X-Forwarded-For structurally cannot be seen — this is not the kind of limitation that can be fixed.

  So behind a reverse proxy the purpose splits like this:

    · Blocking direct access that skips the proxy   → this ACL is exactly for that.
                                                      Put only the proxy IP in the whitelist.
    · Blocking a particular client's IP             → not possible here. The PeerAddr of every
                                                      request is the proxy address, so all are the same.
                                                      Block at the proxy or make it an HTTP middleware
                                                      (the client is identified by
                                                      THttpMiddleware.ClientAddr).

  Warning: if this is not written down, "I turned on the ACL, why is a particular IP not blocked" is bound to come back.
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  Net.IpUtils;
{$ENDREGION}

type
  /// <summary>How IsAllowed judges (blacklist only, whitelist only, mixed).</summary>
  TAclMode = (amBlacklistOnly, amWhitelistOnly, amMixed);

  /// <summary>IP access control list (black/white, thread-safe).</summary>
  TIpAcl = class
  private
    FLock: TCriticalSection;
    FMode: TAclMode;
    FEnabled: Boolean;
    FBlack: TList<TIpRange>;
    FWhite: TList<TIpRange>;
    function GetBlackCount: Integer;
    function GetWhiteCount: Integer;
    function AddTo(const AList: TList<TIpRange>; const ACidr: string): Boolean;
    function RemoveFrom(const AList: TList<TIpRange>; const ACidr: string): Boolean;
    function MatchAny(const AList: TList<TIpRange>; const AAddr: TIpAddress): Boolean;
    function ListToArray(const AList: TList<TIpRange>): TArray<string>;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>Adds a single IP or CIDR to the blacklist. False if invalid.</summary>
    function AddBlack(const ACidr: string): Boolean;
    /// <summary>Adds a single IP or CIDR to the whitelist.</summary>
    function AddWhite(const ACidr: string): Boolean;
    /// <summary>Removes the IP or CIDR item from the blacklist. False if absent or invalid.</summary>
    function RemoveBlack(const ACidr: string): Boolean;
    /// <summary>Removes the IP or CIDR item from the whitelist. False if absent or invalid.</summary>
    function RemoveWhite(const ACidr: string): Boolean;
    /// <summary>Deletes all blacklist items.</summary>
    procedure ClearBlack;
    /// <summary>Deletes all whitelist items.</summary>
    procedure ClearWhite;
    /// <summary>Deletes all black and white items. Mode and Enabled do not change.</summary>
    procedure Clear;

    /// <summary>Judges whether to allow access from the IP (always allows if Enabled=False).</summary>
    function IsAllowed(const AIp: string): Boolean;
    /// <summary>Judges whether AIp belongs to a blacklist range.</summary>
    /// <remarks>Warning: an invalid IP string also returns False. Judge whether to allow access with
    /// IsAllowed.</remarks>
    function IsBlacklisted(const AIp: string): Boolean;
    /// <summary>Judges whether AIp belongs to a whitelist range.</summary>
    /// <remarks>Warning: an invalid IP string also returns False. Judge whether to allow access with
    /// IsAllowed.</remarks>
    function IsWhitelisted(const AIp: string): Boolean;

    /// <summary>Returns the blacklist items as an array of CIDR strings (a copy).</summary>
    function BlackList: TArray<string>;
    /// <summary>Returns the whitelist items as an array of CIDR strings (a copy).</summary>
    function WhiteList: TArray<string>;

    /// <summary>Saves the rules to a file (mode + black/white).</summary>
    procedure SaveToFile(const AFileName: string);
    /// <summary>Loads rules from a file (replaces the existing rules).</summary>
    procedure LoadFromFile(const AFileName: string);

    /// <summary>Whether enabled (default False = no filtering = everything allowed).</summary>
    property Enabled: Boolean read FEnabled write FEnabled;
    /// <summary>Judgement mode (default amMixed).</summary>
    property Mode: TAclMode read FMode write FMode;
    /// <summary>Number of blacklist items.</summary>
    property BlackCount: Integer read GetBlackCount;
    /// <summary>Number of whitelist items.</summary>
    property WhiteCount: Integer read GetWhiteCount;
  end;

implementation

{$REGION 'TIpAcl'}
constructor TIpAcl.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FBlack := TList<TIpRange>.Create;
  FWhite := TList<TIpRange>.Create;
  FMode := amMixed;
  FEnabled := False;
end;

destructor TIpAcl.Destroy;
begin
  FBlack.Free;
  FWhite.Free;
  FLock.Free;
  inherited;
end;

function TIpAcl.AddTo(const AList: TList<TIpRange>; const ACidr: string): Boolean;
var
  LRange: TIpRange;
begin
  if not TIpRange.TryParse(ACidr, LRange) then Exit(False);

  FLock.Enter;
  try
    for var I := 0 to AList.Count - 1 do
      if (AList[I] = LRange) then Exit(True);   // 이미 존재
    AList.Add(LRange);
    Result := True;
  finally
    FLock.Leave;
  end;
end;

function TIpAcl.RemoveFrom(const AList: TList<TIpRange>; const ACidr: string): Boolean;
var
  LRange: TIpRange;
begin
  if not TIpRange.TryParse(ACidr, LRange) then Exit(False);

  FLock.Enter;
  try
    for var I := AList.Count - 1 downto 0 do
      if (AList[I] = LRange) then
      begin
        AList.Delete(I);
        Exit(True);
      end;
    Result := False;
  finally
    FLock.Leave;
  end;
end;

function TIpAcl.MatchAny(const AList: TList<TIpRange>; const AAddr: TIpAddress): Boolean;
begin
  Result := False;
  if not AAddr.IsValid then Exit;
  for var I := 0 to AList.Count - 1 do
    if AList[I].Contains(AAddr) then Exit(True);
end;

function TIpAcl.ListToArray(const AList: TList<TIpRange>): TArray<string>;
begin
  FLock.Enter;
  try
    SetLength(Result, AList.Count);
    for var I := 0 to AList.Count - 1 do
      Result[I] := AList[I].ToString;
  finally
    FLock.Leave;
  end;
end;

function TIpAcl.AddBlack(const ACidr: string): Boolean;
begin
  Result := AddTo(FBlack, ACidr);
end;

function TIpAcl.AddWhite(const ACidr: string): Boolean;
begin
  Result := AddTo(FWhite, ACidr);
end;

function TIpAcl.RemoveBlack(const ACidr: string): Boolean;
begin
  Result := RemoveFrom(FBlack, ACidr);
end;

function TIpAcl.RemoveWhite(const ACidr: string): Boolean;
begin
  Result := RemoveFrom(FWhite, ACidr);
end;

procedure TIpAcl.ClearBlack;
begin
  FLock.Enter;
  try
    FBlack.Clear;
  finally
    FLock.Leave;
  end;
end;

procedure TIpAcl.ClearWhite;
begin
  FLock.Enter;
  try
    FWhite.Clear;
  finally
    FLock.Leave;
  end;
end;

procedure TIpAcl.Clear;
begin
  FLock.Enter;
  try
    FBlack.Clear;
    FWhite.Clear;
  finally
    FLock.Leave;
  end;
end;

function TIpAcl.IsAllowed(const AIp: string): Boolean;
var
  LAddr: TIpAddress;
begin
  if not FEnabled then Exit(True);

  // 잘못된 IP 입력 시 fail-closed: 블랙리스트 모드에서 LAddr 무효 → MatchAny=False →
  // 허용 으로 떨어지던 fail-open 차단. 보안 우선: parse 실패는 거부.
  if not TIpAddress.TryParse(AIp, LAddr) then Exit(False);

  FLock.Enter;
  try
    case FMode of
      amBlacklistOnly:
        Result := not MatchAny(FBlack, LAddr);
      amWhitelistOnly:
        Result := MatchAny(FWhite, LAddr);
    else
      // amMixed: 블랙 우선 거부 → 화이트 비어있지 않으면 화이트만 허용 → 그 외 허용
      if MatchAny(FBlack, LAddr) then
        Result := False
      else if (FWhite.Count > 0) then
        Result := MatchAny(FWhite, LAddr)
      else
        Result := True;
    end;
  finally
    FLock.Leave;
  end;
end;

function TIpAcl.IsBlacklisted(const AIp: string): Boolean;
var
  LAddr: TIpAddress;
begin
  if not TIpAddress.TryParse(AIp, LAddr) then Exit(False);
  FLock.Enter;
  try
    Result := MatchAny(FBlack, LAddr);
  finally
    FLock.Leave;
  end;
end;

function TIpAcl.IsWhitelisted(const AIp: string): Boolean;
var
  LAddr: TIpAddress;
begin
  if not TIpAddress.TryParse(AIp, LAddr) then Exit(False);
  FLock.Enter;
  try
    Result := MatchAny(FWhite, LAddr);
  finally
    FLock.Leave;
  end;
end;

function TIpAcl.GetBlackCount: Integer;
begin
  FLock.Enter;
  try
    Result := FBlack.Count;
  finally
    FLock.Leave;
  end;
end;

function TIpAcl.GetWhiteCount: Integer;
begin
  FLock.Enter;
  try
    Result := FWhite.Count;
  finally
    FLock.Leave;
  end;
end;

function TIpAcl.BlackList: TArray<string>;
begin
  Result := ListToArray(FBlack);
end;

function TIpAcl.WhiteList: TArray<string>;
begin
  Result := ListToArray(FWhite);
end;

procedure TIpAcl.SaveToFile(const AFileName: string);
var
  LLines: TStringList;
  LModeStr: string;
begin
  case FMode of
    amBlacklistOnly: LModeStr := 'blacklist';
    amWhitelistOnly: LModeStr := 'whitelist';
  else
    LModeStr := 'mixed';
  end;

  LLines := TStringList.Create;
  try
    LLines.Add('# CrossAcl/1');
    LLines.Add('mode=' + LModeStr);
    LLines.Add('enabled=' + IntToStr(Ord(FEnabled)));

    FLock.Enter;
    try
      for var I := 0 to FBlack.Count - 1 do
        LLines.Add('black ' + FBlack[I].ToString);
      for var I := 0 to FWhite.Count - 1 do
        LLines.Add('white ' + FWhite[I].ToString);
    finally
      FLock.Leave;
    end;

    LLines.SaveToFile(AFileName, TEncoding.UTF8);
  finally
    LLines.Free;
  end;
end;

procedure TIpAcl.LoadFromFile(const AFileName: string);
var
  LLines: TStringList;
  LLine: string;
begin
  if not FileExists(AFileName) then Exit;

  LLines := TStringList.Create;
  try
    LLines.LoadFromFile(AFileName, TEncoding.UTF8);
    Clear;

    for LLine in LLines do
    begin
      var LTrim := LLine.Trim;
      if (LTrim = '') or LTrim.StartsWith('#') then Continue;

      if LTrim.StartsWith('mode=') then
      begin
        var LM := LTrim.Substring(5).Trim.ToLower;
        if (LM = 'blacklist') then FMode := amBlacklistOnly
        else if (LM = 'whitelist') then FMode := amWhitelistOnly
        else FMode := amMixed;
      end
      else if LTrim.StartsWith('enabled=') then
        FEnabled := (LTrim.Substring(8).Trim <> '0')
      else if LTrim.StartsWith('black ') then
        AddBlack(LTrim.Substring(6).Trim)
      else if LTrim.StartsWith('white ') then
        AddWhite(LTrim.Substring(6).Trim);
    end;
  finally
    LLines.Free;
  end;
end;
{$ENDREGION}

end.
