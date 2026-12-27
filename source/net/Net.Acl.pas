{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       IP 접근 제어(블랙리스트/화이트리스트) — 단일 IP 및 CIDR 대역             }
{                                                                              }
{******************************************************************************}
unit Net.Acl;

{
  IP 기반 접근 제어 목록(ACL). 단일 IP("1.2.3.4")와 CIDR 대역("10.0.0.0/8") 모두 지원.
  [[Net.IpUtils]] 의 TIpRange 로 매칭. 스레드 안전.

  Mode:
    amBlacklistOnly — 블랙리스트에 있으면 거부, 그 외 허용.
    amWhitelistOnly — 화이트리스트에 있으면 허용, 그 외 거부.
    amMixed(기본)   — 블랙 우선 거부 → 화이트가 비어있지 않으면 화이트만 허용 → 그 외 허용.
                      (블랙만 쓰면 블랙리스트처럼, 화이트만 쓰면 화이트리스트처럼 동작)

  주의: 프록시 뒤에서 이 ACL 이 무엇을 막고 무엇을 못 막는지

  THttpServer.OnAdmit(Net.Http.Server)처럼 <b>연결을 수락하는 시점</b>에
  Acl.IsAllowed(APeer.HostText) 로 판정한다. HTTP 를 파싱하기 <b>전</b>이므로
  X-Forwarded-For 를 <b>구조적으로 볼 수 없다</b> — 고칠 수 있는 종류의 한계가 아니다.

  그래서 리버스 프록시 뒤에 서면 목적이 이렇게 갈린다:

    · 프록시를 건너뛴 직접 접속을 막는다   → 이 ACL 이 <b>바로 그 용도</b>다.
                                            화이트리스트에 프록시 IP 만 넣는다.
    · 특정 클라이언트의 IP 를 차단한다     → <b>여기서는 안 된다.</b> 모든 요청의
                                            PeerAddr 가 프록시 주소라 전부 같다.
                                            프록시에서 막거나 HTTP 미들웨어로 만든다
                                            (클라이언트 식별은
                                            THttpMiddleware.ClientAddr).

  주의: 적어 두지 않으면 "ACL 을 켰는데 왜 특정 IP 가 안 막히지"로 반드시 되돌아온다.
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
  /// <summary>IsAllowed 의 판정 방식(블랙만·화이트만·혼합).</summary>
  TAclMode = (amBlacklistOnly, amWhitelistOnly, amMixed);

  /// <summary>IP 접근 제어 목록(블랙/화이트, 스레드 안전).</summary>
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

    /// <summary>블랙리스트에 단일 IP 또는 CIDR 추가. 유효하지 않으면 False.</summary>
    function AddBlack(const ACidr: string): Boolean;
    /// <summary>화이트리스트에 단일 IP 또는 CIDR 추가.</summary>
    function AddWhite(const ACidr: string): Boolean;
    /// <summary>블랙리스트에서 해당 IP·CIDR 항목 제거. 없거나 유효하지 않으면 False.</summary>
    function RemoveBlack(const ACidr: string): Boolean;
    /// <summary>화이트리스트에서 해당 IP·CIDR 항목 제거. 없거나 유효하지 않으면 False.</summary>
    function RemoveWhite(const ACidr: string): Boolean;
    /// <summary>블랙리스트 항목을 모두 지운다.</summary>
    procedure ClearBlack;
    /// <summary>화이트리스트 항목을 모두 지운다.</summary>
    procedure ClearWhite;
    /// <summary>블랙·화이트 항목을 모두 지운다. Mode·Enabled 는 바뀌지 않는다.</summary>
    procedure Clear;

    /// <summary>해당 IP 접속을 허용할지 판정(Enabled=False 면 항상 허용).</summary>
    function IsAllowed(const AIp: string): Boolean;
    /// <summary>AIp 가 블랙리스트 범위에 속하는지 판정.</summary>
    /// <remarks>주의: 잘못된 IP 문자열도 False 를 돌려준다. 접속 허용 여부는 IsAllowed 로 판정할 것.</remarks>
    function IsBlacklisted(const AIp: string): Boolean;
    /// <summary>AIp 가 화이트리스트 범위에 속하는지 판정.</summary>
    /// <remarks>주의: 잘못된 IP 문자열도 False 를 돌려준다. 접속 허용 여부는 IsAllowed 로 판정할 것.</remarks>
    function IsWhitelisted(const AIp: string): Boolean;

    /// <summary>블랙리스트 항목을 CIDR 문자열 배열로 돌려준다(복사본).</summary>
    function BlackList: TArray<string>;
    /// <summary>화이트리스트 항목을 CIDR 문자열 배열로 돌려준다(복사본).</summary>
    function WhiteList: TArray<string>;

    /// <summary>규칙을 파일로 저장(mode + black/white).</summary>
    procedure SaveToFile(const AFileName: string);
    /// <summary>파일에서 규칙 적재(기존 규칙 대체).</summary>
    procedure LoadFromFile(const AFileName: string);

    /// <summary>활성화 여부(기본 False = 필터링 안 함 = 전부 허용).</summary>
    property Enabled: Boolean read FEnabled write FEnabled;
    /// <summary>판정 모드(기본 amMixed).</summary>
    property Mode: TAclMode read FMode write FMode;
    /// <summary>블랙리스트 항목 수.</summary>
    property BlackCount: Integer read GetBlackCount;
    /// <summary>화이트리스트 항목 수.</summary>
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
