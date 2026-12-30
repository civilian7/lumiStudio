unit Net.Http.Client.Tls;

{ https for the HTTP client, by Net.Tls.Link. A program that wants it says so once, before it makes its clients:

    THttpClient.DefaultTlsFactory := OpenSslTls;

  The client itself knows only the type of that function. A program that does not name this unit has no TLS in it, and
  one that does loads OpenSSL with the first https request.

  One TTlsConnector for each way to trust, shared by all clients: reading the certificates of the system is dear, and
  tickets of one connection shorten the next. A ticket never crosses from one way to trust to another. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,
  System.Generics.Collections,
  Net.Protocol,
  Net.Tls,
  Net.Tls.Link,
  Net.Http.Client;
{$ENDREGION}

/// <summary>A value to put as is into THttpClient.DefaultTlsFactory or TlsFactory.</summary>
/// <exception cref="ETlsSettings">ExtraAuthorities cannot be read. ETlsLibrary if there is no OpenSSL. If the client
/// called it, the request ends with nfTls.</exception>
function OpenSslTls(const AHost: string; const ASettings: TClientTlsSettings): TNetProtocol;
/// <summary>Discards all stored tickets: the next connection verifies the certificate again from the start.</summary>
procedure ForgetTlsTickets;

implementation

const
  TicketsPerHost = 4;
  { more ways to trust than any program has; settings made anew for each request must not pile up }
  MaxConnectors = 16;

type
  TWay = class
  public
    Key: string;
    Connector: TTlsConnector;
    Users: Integer;
    destructor Destroy; override;
  end;

var
  Lock: TCriticalSection;
  { the one used last is the last }
  Ways: TObjectList<TWay>;

destructor TWay.Destroy;
begin
  Connector.Free;
  inherited;
end;

function NewConnector(const ASettings: TClientTlsSettings): TTlsConnector;
begin
  var Options := autofree TTlsClientOptions.Create;
  Options.ExtraAuthorities := ASettings.ExtraAuthorities;
  Options.KeepTickets := True;
  if ASettings.AcceptAnyPeerReason <> '' then
    Options.DangerouslyAcceptAnyPeer(ASettings.AcceptAnyPeerReason);
  { the limit of the client is over all of it: names, connecting, a tunnel and this }
  Result := TTlsConnector.Create(TTlsClientSettings.Create(Options), TicketsPerHost, 256, 0);
end;

function BorrowWay(const ASettings: TClientTlsSettings): TWay;
begin
  Result := nil;
  var Key := ASettings.AcceptAnyPeerReason + #0 + ASettings.ExtraAuthorities;
  Lock.Enter;
  try
    for var I := Ways.Count - 1 downto 0 do
      if Ways[I].Key = Key then
      begin
        Result := Ways[I];
        Ways.Move(I, Ways.Count - 1);
        Break;
      end;
    if Result = nil then
    begin
      var Fresh := TWay.Create;
      try
        Fresh.Key := Key;
        Fresh.Connector := NewConnector(ASettings);
      except
        Fresh.Free;
        raise;
      end;
      Ways.Add(Fresh);
      Result := Fresh;
    end;
    Inc(Result.Users);

    { connections that were made do not need them any more }
    var Place := 0;
    while (Ways.Count > MaxConnectors) and (Place < Ways.Count) do
      if Ways[Place].Users = 0 then
        Ways.Delete(Place)
      else
        Inc(Place);
  finally
    Lock.Leave;
  end;
end;

function OpenSslTls(const AHost: string; const ASettings: TClientTlsSettings): TNetProtocol;
begin
  var Way := BorrowWay(ASettings);
  try
    { outside the lock: many connections are made at once }
    Result := Way.Connector.NewProtocol(AHost);
  finally
    Lock.Enter;
    Dec(Way.Users);
    Lock.Leave;
  end;
end;

procedure ForgetTlsTickets;
begin
  Lock.Enter;
  try
    for var Way in Ways do
      Way.Connector.ForgetTickets;
  finally
    Lock.Leave;
  end;
end;

initialization
  Lock := TCriticalSection.Create;
  Ways := TObjectList<TWay>.Create(True);

{ left alone at the end: a thread of the pool may still be making a connection }

end.
