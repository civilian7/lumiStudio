unit Net.Tls.Link;

{ TLS as a layer on a connection: a protocol that lies below HTTP, WebSocket or nothing, and hands everything to a
  TTlsSession. The session does the work; here is decided when it is asked, how much is encrypted at a time, and what
  its answers mean for the connection.

  Plaintext on its way out waits here, not in the session, so that it is counted (Held) and encrypted only as fast as
  the socket takes it: about one slice of ciphertext exists at a time, whatever the size of the messages. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,
  System.Generics.Collections,
  Net.Types,
  Net.Protocol,
  Net.Links,
  Net.Tls;
{$ENDREGION}

const
  /// <summary>Time limit (ms) of a handshake started in mid-conversation. TLS laid from the start of a connection follows
  /// only the connection's time limit (ConnectMs, HandshakeMs of the HTTP server).</summary>
  TlsHandshakeMs = 15000;
  /// <summary>TNetError.Code of a connection cut without a close notification. Kind is nfClosed.</summary>
  TlsCutCode = -1;

type
  /// <summary>Notification that the handshake finished. Only when there is no other protocol above TLS, after OnConnected and
  /// before the first data (OnNotice). For TLS inserted midway, this is the signal that the upgrade is done.</summary>
  TTlsNotice = class(TNetNotice)
  public
    Agreement: TTlsAgreement;
    PeerCertificate: TTlsCertificateInfo;
  end;

  { the tickets of one TTlsConnector. Protocols hold it too, so it is counted }
  TTicketShelf = class
  strict private
    type
      TPlace = class
      public
        Tickets: TArray<TTlsTicket>;
        LastUse: Int64;
      end;
    var
      FLock: TCriticalSection;
      FPlaces: TObjectDictionary<string, TPlace>;
      FPerHost: Integer;
      FMaxHosts: Integer;
      FUses: Int64;
      FRefs: Integer;
    procedure DropOldest;
  public
    constructor Create(APerHost, AMaxHosts: Integer);
    destructor Destroy; override;
    procedure Hold;
    procedure Release;
    procedure Put(const AHost: string; const ATicket: TTlsTicket);
    function Take(const AHost: string): TTlsTicket;
    function Count: Integer;
    procedure Clear;
  end;

  /// <summary>TLS over a connection. The same for both roles. TTlsAcceptor and TTlsConnector create it.</summary>
  /// <remarks>Lay it from the start of a connection (Over) or insert it midway in a plain conversation
  /// (TNetOutput.InsertBelow, Become, giving the remaining bytes too). Properties are read only inside the connection's
  /// queue, that is by protocols placed above. Outside, learn through TTlsNotice.</remarks>
  TTlsLink = class(TNetProtocol)
  strict private
    FSession: TTlsSession;
    FHandshakeMs: Integer;
    { client with a store: where its tickets go, and the one it used }
    FShelf: TTicketShelf;
    FHost: string;
    FTicket: TTlsTicket;
    { plaintext not yet encrypted; FOffset is in the first }
    FWaiting: TQueue<TBytes>;
    FOffset: Integer;
    FHeldBytes: Integer;
    { plaintext encrypted since the socket was last known to have taken all }
    FUnderway: Integer;
    FReady: Boolean;
    FPeerEnded: Boolean;
    FSaidEnd: Boolean;
    procedure EncryptSome(var AOutput: TNetOutput);
    procedure Follow(const AStep: TTlsStep; var AOutput: TNetOutput);
    procedure Secured(var AOutput: TNetOutput);
    procedure KeepTicket;
    function GetAgreement: TTlsAgreement;
    function GetPeerCertificate: TTlsCertificateInfo;
  public
    /// <summary>Takes over ASession. AHandshakeMs is used only when inserted midway, and 0 turns it off.</summary>
    constructor Create(ASession: TTlsSession; AHandshakeMs: Integer = TlsHandshakeMs);
    destructor Destroy; override;
    { for TTlsConnector, before the protocol is used }
    procedure UseShelf(AShelf: TTicketShelf; const AHost: string; const ATicket: TTlsTicket);
    procedure Started(var AOutput: TNetOutput); override;
    function IsReady: Boolean; override;
    procedure Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput); override;
    procedure Sending(const AData: TBytes; ACode: Integer; var AOutput: TNetOutput); override;
    function Held: Integer; override;
    procedure Flushed(var AOutput: TNetOutput); override;
    procedure PeerFinished(var AOutput: TNetOutput); override;
    procedure Closing(var AOutput: TNetOutput); override;
    procedure Expired(var AOutput: TNetOutput); override;
    function DescribeSecurity(out ASecurity: TNetSecurity): Boolean; override;
    /// <summary>Version, cipher, ALPN, server name. All are set if IsReady is True.</summary>
    property Agreement: TTlsAgreement read GetAgreement;
    property PeerCertificate: TTlsCertificateInfo read GetPeerCertificate;
    /// <summary>Whether the peer ended with a close notification. An end passed up (PeerFinished) is always this case.</summary>
    property PeerEnded: Boolean read FPeerEnded;
  end;

  /// <summary>Server-side factory. Holds the settings and changes them safely while running. Call from any thread.</summary>
  /// <remarks>Must outlive the pool (TLinkGroup) using it. Connections already made do not matter.</remarks>
  TTlsAcceptor = class
  strict private
    type
      TShare = class
        Settings: TTlsServerSettings;
        Refs: Integer;
        destructor Destroy; override;
      end;
    var
      FLock: TCriticalSection;
      FShare: TShare;
      FHandshakeMs: Integer;
    function Borrow: TShare;
    procedure GiveBack(AShare: TShare);
  public
    /// <summary>Takes over ASettings.</summary>
    constructor Create(ASettings: TTlsServerSettings; AHandshakeMs: Integer = TlsHandshakeMs);
    destructor Destroy; override;
    /// <summary>Uses the new settings from the next connection. Takes over ASettings. Existing connections and handshakes in
    /// progress go to the end with the old ones.</summary>
    procedure Replace(ASettings: TTlsServerSettings);
    /// <summary>TLS of one connection. Attach as is to TLinkGroup.OnProtocol, or lay it below the protocol above (Over).</summary>
    function NewProtocol: TNetProtocol;
  end;

  /// <summary>Client-side factory. Holds settings and, if wanted, collects tickets per host to shorten the next connection.
  /// Call from any thread.</summary>
  TTlsConnector = class
  strict private
    FSettings: TTlsClientSettings;
    FShelf: TTicketShelf;
    FHandshakeMs: Integer;
  public
    /// <summary>Takes over ASettings (even if an exception is raised). If ATicketsPerHost is 0 no tickets are collected,
    /// otherwise the settings must have KeepTickets on. Beyond AMaxHosts, the least recently used host's are
    /// discarded.</summary>
    constructor Create(ASettings: TTlsClientSettings; ATicketsPerHost: Integer = 0; AMaxHosts: Integer = 256;
      AHandshakeMs: Integer = TlsHandshakeMs);
    destructor Destroy; override;
    /// <summary>TLS of one connection. AHost is the name or numeric address of the URL (SNI and name check).</summary>
    function NewProtocol(const AHost: string): TNetProtocol;
    /// <summary>What to attach to OnProtocol of a pool tied to one host only. The factory must outlive the pool.</summary>
    function ForHost(const AHost: string): TProtocolFactory;
    /// <summary>Number of tickets collected.</summary>
    function TicketCount: Integer;
    procedure ForgetTickets;
  end;

/// <summary>The TLS placed below AProtocol. nil if none. Use only inside the connection's queue.</summary>
function TlsBelow(AProtocol: TNetProtocol): TTlsLink;
/// <summary>Whether the peer disconnected without a TLS close notification (it may be truncated).</summary>
function TlsWasCut(const AError: TNetError): Boolean;

implementation

const
  { Plaintext encrypted at a time. Below 256 KiB, where the transport stops reading for a protocol's own bytes: two ends
    that only send would otherwise stop each other }
  SliceSize = 128 * 1024;

resourcestring
  SHandshakeTime = 'TLS 핸드셰이크가 시한 안에 끝나지 않았습니다';
  SCutShort = '상대가 종료 알림 없이 연결을 끊었습니다. 받은 데이터가 잘렸을 수 있습니다';
  SNoSettings = 'TLS 설정이 없습니다';
  SNoTicketSettings = '티켓을 모으려면 KeepTickets 를 켠 설정이어야 합니다';

function TlsBelow(AProtocol: TNetProtocol): TTlsLink;
begin
  var Protocol := AProtocol.Below;
  while (Protocol <> nil) and not (Protocol is TTlsLink) do
    Protocol := Protocol.Below;
  Result := TTlsLink(Protocol);
end;

function TlsWasCut(const AError: TNetError): Boolean;
begin
  Result := (AError.Kind = nfClosed) and (AError.Code = TlsCutCode);
end;

{ TTicketShelf }

constructor TTicketShelf.Create(APerHost, AMaxHosts: Integer);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FPlaces := TObjectDictionary<string, TPlace>.Create([doOwnsValues]);
  FPerHost := APerHost;
  FMaxHosts := AMaxHosts;
  FRefs := 1;
end;

destructor TTicketShelf.Destroy;
begin
  FPlaces.Free;
  FLock.Free;
  inherited;
end;

procedure TTicketShelf.Hold;
begin
  TInterlocked.Increment(FRefs);
end;

procedure TTicketShelf.Release;
begin
  if TInterlocked.Decrement(FRefs) = 0 then
    Free;
end;

procedure TTicketShelf.DropOldest;
begin
  var Oldest := '';
  var Since := High(Int64);
  for var Pair in FPlaces do
    if Pair.Value.LastUse < Since then
    begin
      Since := Pair.Value.LastUse;
      Oldest := Pair.Key;
    end;
  FPlaces.Remove(Oldest);
end;

procedure TTicketShelf.Put(const AHost: string; const ATicket: TTlsTicket);
begin
  if ATicket.IsEmpty then
    Exit;

  FLock.Enter;
  try
    var Place: TPlace;
    if not FPlaces.TryGetValue(AHost, Place) then
    begin
      if FPlaces.Count >= FMaxHosts then
        DropOldest;
      Place := TPlace.Create;
      FPlaces.Add(AHost, Place);
    end;
    Inc(FUses);
    Place.LastUse := FUses;
    { the oldest goes: it is the first to run out }
    if Length(Place.Tickets) >= FPerHost then
      Delete(Place.Tickets, 0, Length(Place.Tickets) - FPerHost + 1);
    Place.Tickets := Place.Tickets + [ATicket];
  finally
    FLock.Leave;
  end;
end;

{ handed out once: a ticket used twice lets an onlooker tie the two connections together (RFC 8446, C.4) }
function TTicketShelf.Take(const AHost: string): TTlsTicket;
begin
  Result := Default(TTlsTicket);
  FLock.Enter;
  try
    var Place: TPlace;
    if not FPlaces.TryGetValue(AHost, Place) then
      Exit;
    Inc(FUses);
    Place.LastUse := FUses;
    var Last := High(Place.Tickets);
    Result := Place.Tickets[Last];
    if Last = 0 then
      FPlaces.Remove(AHost)
    else
      SetLength(Place.Tickets, Last);
  finally
    FLock.Leave;
  end;
end;

function TTicketShelf.Count: Integer;
begin
  Result := 0;
  FLock.Enter;
  try
    for var Place in FPlaces.Values do
      Inc(Result, Length(Place.Tickets));
  finally
    FLock.Leave;
  end;
end;

procedure TTicketShelf.Clear;
begin
  FLock.Enter;
  try
    FPlaces.Clear;
  finally
    FLock.Leave;
  end;
end;

{ TTlsLink }

constructor TTlsLink.Create(ASession: TTlsSession; AHandshakeMs: Integer);
begin
  inherited Create;
  FSession := ASession;
  FHandshakeMs := AHandshakeMs;
end;

destructor TTlsLink.Destroy;
begin
  FWaiting.Free;
  FSession.Free;
  if FShelf <> nil then
    FShelf.Release;
  inherited;
end;

procedure TTlsLink.UseShelf(AShelf: TTicketShelf; const AHost: string; const ATicket: TTlsTicket);
begin
  AShelf.Hold;
  FShelf := AShelf;
  FHost := AHost;
  FTicket := ATicket;
end;

procedure TTlsLink.Started(var AOutput: TNetOutput);
begin
  { until a connection is announced the transport's own limit runs }
  if CameLate and (FHandshakeMs > 0) then
    AOutput.SetDeadline(FHandshakeMs);
  Follow(FSession.Start, AOutput);
end;

function TTlsLink.IsReady: Boolean;
begin
  Result := FReady;
end;

procedure TTlsLink.Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput);
begin
  Follow(FSession.Received(AData, ACount), AOutput);
  if FShelf <> nil then
    KeepTicket;
end;

{ with 1.3 they come after the handshake, whenever the server likes }
procedure TTlsLink.KeepTicket;
begin
  var Ticket := FSession.TakeTicket;
  if not Ticket.IsEmpty then
    FShelf.Put(FHost, Ticket);
end;

procedure TTlsLink.Secured(var AOutput: TNetOutput);
begin
  FReady := True;
  AOutput.SetDeadline(0);

  if FShelf <> nil then
  begin
    var Agreed := FSession.Agreement;
    { a 1.2 server need not give a new one for one it took, and it may be used again }
    if Agreed.Resumed and (Agreed.Version = tvTls12) then
      FShelf.Put(FHost, FTicket);
    FTicket := Default(TTlsTicket);
  end;

  { the one above asks for itself; and what it gives out are its own notices }
  if Above = nil then
  begin
    var Notice := TTlsNotice.Create(nkProtocol);
    Notice.Agreement := FSession.Agreement;
    Notice.PeerCertificate := FSession.PeerCertificate;
    AOutput.Emit(Notice);
  end;
end;

{ what the session answered, as orders to the connection }
procedure TTlsLink.Follow(const AStep: TTlsStep; var AOutput: TNetOutput);
begin
  { an alert, too: it goes to the system before the connection is cut }
  for var Block in AStep.Output do
    AOutput.Send(Block);

  if not AStep.Failure.Ok then
  begin
    { a handshake that ends together with a failure never was a connection: nothing may be passed up }
    if FReady then
      for var Block in AStep.Plain do
        AOutput.PassUp(Block);
    AOutput.Fail(AStep.Failure.Kind, AStep.Failure.Text);
    AOutput.Error := AStep.Failure;
    Exit;
  end;

  if AStep.Secured then
  begin
    Secured(AOutput);
    { what came down during the handshake }
    if FHeldBytes > 0 then
      EncryptSome(AOutput);
  end;
  for var Block in AStep.Plain do
    AOutput.PassUp(Block);
  if AStep.PeerEnded then
  begin
    FPeerEnded := True;
    AOutput.PassEnd;
  end;
end;

{ up to a slice of what waits }
procedure TTlsLink.EncryptSome(var AOutput: TNetOutput);
begin
  while (FHeldBytes > 0) and (FUnderway < SliceSize) do
  begin
    var Front := FWaiting.Peek;
    var Count := Length(Front) - FOffset;
    if Count > SliceSize - FUnderway then
      Count := SliceSize - FUnderway;
    var Piece := if Count = Length(Front) then Front else Copy(Front, FOffset, Count);

    Inc(FOffset, Count);
    Dec(FHeldBytes, Count);
    Inc(FUnderway, Count);
    if FOffset = Length(Front) then
    begin
      FWaiting.Dequeue;
      FOffset := 0;
    end;
    Front := nil;

    var Step := FSession.Sending(Piece);
    Follow(Step, AOutput);
    if not Step.Failure.Ok then
      Exit;
  end;
  if FHeldBytes > 0 then
    AOutput.AskFlushed;
end;

procedure TTlsLink.Sending(const AData: TBytes; ACode: Integer; var AOutput: TNetOutput);
begin
  { after close_notify nothing may follow: an answer that comes from above later (a pong) has nowhere to go }
  if (Length(AData) = 0) or FSaidEnd then
    Exit;

  if FReady and (FHeldBytes = 0) and (FUnderway + Length(AData) <= SliceSize) then
  begin
    Inc(FUnderway, Length(AData));
    Follow(FSession.Sending(AData), AOutput);
    Exit;
  end;

  if FWaiting = nil then
    FWaiting := TQueue<TBytes>.Create;
  FWaiting.Enqueue(AData);
  Inc(FHeldBytes, Length(AData));
  if FReady then
    EncryptSome(AOutput);
end;

function TTlsLink.Held: Integer;
begin
  Result := FHeldBytes;
end;

procedure TTlsLink.Flushed(var AOutput: TNetOutput);
begin
  FUnderway := 0;
  if FReady then
    EncryptSome(AOutput);
end;

procedure TTlsLink.PeerFinished(var AOutput: TNetOutput);
begin
  { its end was passed up with its close_notify }
  if FPeerEnded then
    Exit;

  Follow(FSession.TransportEnded, AOutput);
  if FReady then
  begin
    { also when this side has said its end already: what came may still be short }
    AOutput.Fail(nfClosed, SCutShort);
    AOutput.Error.Code := TlsCutCode;
  end;
end;

procedure TTlsLink.Closing(var AOutput: TNetOutput);
begin
  { the last words of those above may have come down when a slice was full }
  while (FHeldBytes > 0) and (AOutput.Ending <> oeFail) do
  begin
    FUnderway := 0;
    EncryptSome(AOutput);
  end;
  FSaidEnd := True;
  Follow(FSession.Close, AOutput);
end;

procedure TTlsLink.Expired(var AOutput: TNetOutput);
begin
  if not FReady then
    AOutput.Fail(nfTimeout, SHandshakeTime);
end;

function TTlsLink.DescribeSecurity(out ASecurity: TNetSecurity): Boolean;
const
  VersionNames: array[TTlsVersion] of string = ('', 'TLS 1.2', 'TLS 1.3');
begin
  Result := True;
  ASecurity := Default(TNetSecurity);
  var Agreed := FSession.Agreement;
  ASecurity.Version := VersionNames[Agreed.Version];
  ASecurity.Cipher := Agreed.Cipher;
  ASecurity.Alpn := Agreed.Alpn;
  ASecurity.ServerName := Agreed.ServerName;
  ASecurity.Resumed := Agreed.Resumed;
  var Shown := FSession.PeerCertificate;
  if not Shown.Present then
    Exit;
  ASecurity.PeerSubject := Shown.Subject;
  ASecurity.PeerIssuer := Shown.Issuer;
  ASecurity.PeerNames := Shown.Names;
  ASecurity.PeerFingerprint := Shown.Fingerprint;
  ASecurity.PeerNotBefore := Shown.NotBefore;
  ASecurity.PeerNotAfter := Shown.NotAfter;
end;

function TTlsLink.GetAgreement: TTlsAgreement;
begin
  Result := FSession.Agreement;
end;

function TTlsLink.GetPeerCertificate: TTlsCertificateInfo;
begin
  Result := FSession.PeerCertificate;
end;

{ TTlsAcceptor }

destructor TTlsAcceptor.TShare.Destroy;
begin
  Settings.Free;
  inherited;
end;

constructor TTlsAcceptor.Create(ASettings: TTlsServerSettings; AHandshakeMs: Integer);
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FHandshakeMs := AHandshakeMs;
  Replace(ASettings);
end;

destructor TTlsAcceptor.Destroy;
begin
  if FShare <> nil then
    GiveBack(FShare);
  FLock.Free;
  inherited;
end;

function TTlsAcceptor.Borrow: TShare;
begin
  FLock.Enter;
  Result := FShare;
  Inc(Result.Refs);
  FLock.Leave;
end;

procedure TTlsAcceptor.GiveBack(AShare: TShare);
begin
  FLock.Enter;
  Dec(AShare.Refs);
  var IsLast := AShare.Refs = 0;
  FLock.Leave;
  if IsLast then
    AShare.Free;
end;

procedure TTlsAcceptor.Replace(ASettings: TTlsServerSettings);
begin
  if ASettings = nil then
    raise ETlsSettings.Create(SNoSettings);
  var Fresh := TShare.Create;
  Fresh.Settings := ASettings;
  Fresh.Refs := 1;

  FLock.Enter;
  var Former := FShare;
  FShare := Fresh;
  FLock.Leave;
  if Former <> nil then
    GiveBack(Former);
end;

function TTlsAcceptor.NewProtocol: TNetProtocol;
begin
  { the session is made outside the lock: many connections are made at once }
  var Share := Borrow;
  try
    Result := TTlsLink.Create(Share.Settings.NewSession, FHandshakeMs);
  finally
    GiveBack(Share);
  end;
end;

{ TTlsConnector }

constructor TTlsConnector.Create(ASettings: TTlsClientSettings; ATicketsPerHost, AMaxHosts, AHandshakeMs: Integer);
begin
  inherited Create;
  if ASettings = nil then
    raise ETlsSettings.Create(SNoSettings);
  FSettings := ASettings;
  FHandshakeMs := AHandshakeMs;
  if (ATicketsPerHost > 0) and (AMaxHosts > 0) then
  begin
    if not ASettings.KeepsTickets then
      raise ETlsSettings.Create(SNoTicketSettings);
    FShelf := TTicketShelf.Create(ATicketsPerHost, AMaxHosts);
  end;
end;

destructor TTlsConnector.Destroy;
begin
  if FShelf <> nil then
    FShelf.Release;
  FSettings.Free;
  inherited;
end;

function TTlsConnector.NewProtocol(const AHost: string): TNetProtocol;
begin
  if FShelf = nil then
    Exit(TTlsLink.Create(FSettings.NewSession(AHost), FHandshakeMs));

  var Host := AHost.ToLower;
  var Ticket := FShelf.Take(Host);
  var Link := TTlsLink.Create(FSettings.NewSession(AHost, Ticket), FHandshakeMs);
  Link.UseShelf(FShelf, Host, Ticket);
  Result := Link;
end;

function TTlsConnector.ForHost(const AHost: string): TProtocolFactory;
begin
  var Host := AHost;
  Result :=
    function: TNetProtocol
    begin
      Result := NewProtocol(Host);
    end;
end;

function TTlsConnector.TicketCount: Integer;
begin
  Result := if FShelf = nil then 0 else FShelf.Count;
end;

procedure TTlsConnector.ForgetTickets;
begin
  if FShelf <> nil then
    FShelf.Clear;
end;

end.
