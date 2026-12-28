{******************************************************************************}
{                                                                              }
{       SNI 기반 가상 호스트 — 도메인별 인증서                                  }
{                                                                              }
{******************************************************************************}
unit Net.SniVhost;

(*
  SNI(Server Name Indication) 라우터 — 한 listener 에서 다중 도메인을 다른 인증서로 서비스.
  도메인은 서버가 도는 동안에도 더하고 뺄 수 있다.

  사용:
    var Base := TTlsServerOptions.Create;               // 맞는 도메인이 없을 때의 인증서, ALPN, 판
    Base.Identity := TTlsIdentity.FromFiles('default.pem', 'default.key');
    var Router := TSniVhostRouter.Create;
    Router.Add('a.example.com', TTlsIdentity.FromFiles('a.pem', 'a.key'));
    Router.Add('*.b.example.com', TTlsIdentity.FromFiles('b.pem', 'b.key'));

    var Tls := TTlsAcceptor.Create(Router.NewSettings(Base));
    Server.OnLowerProtocol := Tls.NewProtocol;
    ...
    Router.Remove('a.example.com');
    Tls.Replace(Router.NewSettings(Base));              // 다음 연결부터

  비고:
    - 도는 중에 바꿔도 있던 연결과 진행 중인 핸드셰이크는 옛 인증서로 끝까지 간다.
    - 라우터와 TTlsServerOptions 는 설정을 만드는 동안만 쓰인다. 만든 설정은 그 뒤의 변경을 모른다.
*)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,
  System.Generics.Collections,

  Net.Tls;
{$ENDREGION}

type
  /// <summary>SNI 호스트 이름별 인증서. 도메인은 대소문자를 구분하지 않는다.</summary>
  TSniVhostRouter = class
  strict private
    FLock: TCriticalSection;
    FMap: TDictionary<string, TTlsIdentity>;
  public
    constructor Create;
    destructor  Destroy; override;
    /// <summary>ADomain 의 인증서를 등록한다. 같은 도메인이면 덮어쓴다. "*.example.com" 은 맨 왼쪽 이름 하나에 맞는다.</summary>
    /// <exception cref="ETlsSettings">인증서나 키를 읽을 수 없거나 짝이 아니다.</exception>
    /// <exception cref="EArgumentException">도메인이 비었다.</exception>
    procedure Add(const ADomain: string; const AIdentity: TTlsIdentity);
    /// <summary>ADomain 의 등록을 지운다.</summary>
    procedure Remove(const ADomain: string);
    /// <summary>ADomain 이름 그대로 등록된 인증서를 찾는다.</summary>
    function  TryLookup(const ADomain: string; out AIdentity: TTlsIdentity): Boolean;
    /// <summary>등록된 도메인 수.</summary>
    function  Count: Integer;
    /// <summary>모든 등록을 지운다.</summary>
    procedure Clear;
    /// <summary>ABase 에 지금의 도메인들을 더한 설정. ABase 는 바꾸지 않는다. 받은 쪽(TTlsAcceptor)의 것이 된다.</summary>
    /// <exception cref="ETlsSettings">설정을 만들 수 없다.</exception>
    function  NewSettings(const ABase: TTlsServerOptions): TTlsServerSettings;
  end;

implementation

constructor TSniVhostRouter.Create;
begin
  inherited;
  FLock := TCriticalSection.Create;
  FMap := TDictionary<string, TTlsIdentity>.Create;
end;

destructor TSniVhostRouter.Destroy;
begin
  FreeAndNil(FMap);
  FreeAndNil(FLock);
  inherited;
end;

procedure TSniVhostRouter.Add(const ADomain: string; const AIdentity: TTlsIdentity);
begin
  if (ADomain = '') then
    raise EArgumentException.Create('TSniVhostRouter.Add: the domain is empty');
  { 틀린 것은 여기서 드러나야 한다: 설정을 만들 때면 멀쩡한 도메인까지 함께 못 쓴다 }
  AIdentity.Check;

  FLock.Enter;
  try
    FMap.AddOrSetValue(LowerCase(ADomain), AIdentity);
  finally
    FLock.Leave;
  end;
end;

procedure TSniVhostRouter.Remove(const ADomain: string);
begin
  FLock.Enter;
  try
    FMap.Remove(LowerCase(ADomain));
  finally
    FLock.Leave;
  end;
end;

function TSniVhostRouter.TryLookup(const ADomain: string; out AIdentity: TTlsIdentity): Boolean;
begin
  FLock.Enter;
  try
    Result := FMap.TryGetValue(LowerCase(ADomain), AIdentity);
  finally
    FLock.Leave;
  end;
end;

function TSniVhostRouter.Count: Integer;
begin
  FLock.Enter;
  try
    Result := FMap.Count;
  finally
    FLock.Leave;
  end;
end;

procedure TSniVhostRouter.Clear;
begin
  FLock.Enter;
  try
    FMap.Clear;
  finally
    FLock.Leave;
  end;
end;

function TSniVhostRouter.NewSettings(const ABase: TTlsServerOptions): TTlsServerSettings;
begin
  if (ABase = nil) then
    raise EArgumentNilException.Create('TSniVhostRouter.NewSettings: ABase is nil');

  var LOptions := TTlsServerOptions.Create;
  try
    LOptions.Identity := ABase.Identity;
    LOptions.Named := Copy(ABase.Named);
    LOptions.Alpn := ABase.Alpn;
    LOptions.Versions := ABase.Versions;
    LOptions.ClientCertificate := ABase.ClientCertificate;
    LOptions.ClientAuthorities := ABase.ClientAuthorities;
    FLock.Enter;
    try
      for var LPair in FMap do
        LOptions.AddNamed([LPair.Key], LPair.Value);
    finally
      FLock.Leave;
    end;
    Result := TTlsServerSettings.Create(LOptions);
  finally
    LOptions.Free;
  end;
end;

end.
