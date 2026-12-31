{******************************************************************************}
{                                                                              }
{       SNI-based virtual hosts: certificate per domain                                  }
{                                                                              }
{******************************************************************************}
unit Net.SniVhost;

(*
  SNI (Server Name Indication) router: serves several domains with different certificates on one listener.
  Domains can be added and removed while the server is running.

  Usage:
    var Base := TTlsServerOptions.Create;               // certificate, ALPN, version when no domain matches
    Base.Identity := TTlsIdentity.FromFiles('default.pem', 'default.key');
    var Router := TSniVhostRouter.Create;
    Router.Add('a.example.com', TTlsIdentity.FromFiles('a.pem', 'a.key'));
    Router.Add('*.b.example.com', TTlsIdentity.FromFiles('b.pem', 'b.key'));

    var Tls := TTlsAcceptor.Create(Router.NewSettings(Base));
    Server.OnLowerProtocol := Tls.NewProtocol;
    ...
    Router.Remove('a.example.com');
    Tls.Replace(Router.NewSettings(Base));              // from the next connection

  Notes:
    - Even if changed while running, existing connections and handshakes in progress continue to the end with the old
      certificate.
    - The router and TTlsServerOptions are used only while making settings. Settings once made do not know of later
      changes.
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
  /// <summary>Certificates per SNI host name. Domains are case-insensitive.</summary>
  TSniVhostRouter = class
  strict private
    FLock: TCriticalSection;
    FMap: TDictionary<string, TTlsIdentity>;
  public
    constructor Create;
    destructor  Destroy; override;
    /// <summary>Registers the certificate of ADomain. Overwrites the same domain. "*.example.com" matches one leftmost name.</summary>
    /// <exception cref="ETlsSettings">The certificate or key cannot be read, or they do not match.</exception>
    /// <exception cref="EArgumentException">The domain is empty.</exception>
    procedure Add(const ADomain: string; const AIdentity: TTlsIdentity);
    /// <summary>Removes the registration of ADomain.</summary>
    procedure Remove(const ADomain: string);
    /// <summary>Finds the certificate registered under exactly the name ADomain.</summary>
    function  TryLookup(const ADomain: string; out AIdentity: TTlsIdentity): Boolean;
    /// <summary>Number of registered domains.</summary>
    function  Count: Integer;
    /// <summary>Removes all registrations.</summary>
    procedure Clear;
    /// <summary>Settings with the current domains added to ABase. ABase is not changed. It belongs to whoever receives it (TTlsAcceptor).</summary>
    /// <exception cref="ETlsSettings">The settings cannot be made.</exception>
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
