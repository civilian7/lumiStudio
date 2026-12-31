{******************************************************************************}
{       Delphi network library                                                          }
{       Common foundation for line (CRLF) based text protocols                                }
{       - plain/implicit TLS/STARTTLS                                            }
{******************************************************************************}
unit Net.LineClient;

{ A client of a protocol that talks in lines (SMTP, POP3, IMAP and the like), over Net.Links.

  The lines are cut in the notices of the connection, so OnLine and the other handlers come in order, one at a time, on
  a thread of the pool. Whoever wants to wait instead reads with ReadLine; those calls and ConnectSync and UpgradeToTLS
  may not be made in a handler of the same client, as they wait for what comes after it.

  STARTTLS changes the protocol of the connection in its own lane (TLinePlain becomes TLS). It is refused when the server
  has said more than the client has read: what comes before TLS could be anybody's (RFC 3207, 5). }

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.SysUtils,
  System.SyncObjs,
  System.Generics.Collections,

  Net.Types,
  Net.Pool,
  Net.Protocol,
  Net.Links,
  Net.Http.Client,
  {$I Net.Backend.inc};
{$ENDREGION}

type
  /// <summary>TLS mode of a line protocol. ltmNone=plain, ltmImplicit=TLS right after connecting, ltmStartTLS=start plain and switch to TLS after STARTTLS.</summary>
  TLineTlsMode = (ltmNone, ltmImplicit, ltmStartTLS);
  TLineProc = reference to procedure(const ALine: string);
  /// <summary>Result of a connect or send.</summary>
  TLineResultProc = reference to procedure(const ASuccess: Boolean);
  TLineNotifyProc = reference to procedure;

  /// <summary>Interface of a line-based (CRLF) text protocol client.</summary>
  ILineClient = interface
    ['{5B0E2C77-94D1-4F3A-A1E8-2C6D7F90B4E1}']
    function GetConnected: Boolean;
    function GetHost: string;
    function GetPort: Word;
    function GetVerifyCert: Boolean;
    procedure SetVerifyCert(const AValue: Boolean);
    function GetTrustedCaPem: string;
    procedure SetTrustedCaPem(const AValue: string);
    function GetLastError: TNetError;
    function GetOnConnected: TLineNotifyProc;
    procedure SetOnConnected(const AValue: TLineNotifyProc);
    function GetOnDisconnected: TLineNotifyProc;
    procedure SetOnDisconnected(const AValue: TLineNotifyProc);
    function GetEncoding: TEncoding;
    procedure SetEncoding(const AValue: TEncoding);
    function GetOnLine: TLineProc;
    procedure SetOnLine(const AValue: TLineProc);
    function GetTlsMode: TLineTlsMode;

    /// <summary>Connects. An existing connection is closed. The result arrives once via ACallback (for ltmImplicit after
/// TLS too).</summary>
    procedure Connect(const AHost: string; const APort: Word; const ACallback: TLineResultProc = nil);
    /// <summary>Connects and waits for the result. If ATimeoutMs is 0, the default time limit. The reason is in
/// LastError.</summary>
    function ConnectSync(const AHost: string; const APort: Word; const ATimeoutMs: Integer = 0): Boolean;
    /// <summary>Closes after sending the lines handed over. Lines already received are still read with ReadLine.</summary>
    procedure Disconnect;
    /// <summary>Upgrades the plain connection of ltmStartTLS to TLS and waits for the handshake. If the server sent more
    /// plain text after the answer to STARTTLS, it rejects and disconnects. If ATimeoutMs is 0, 15 seconds. The reason is
    /// in LastError.</summary>
    function UpgradeToTLS(const ATimeoutMs: Integer = 0): Boolean;

    /// <summary>Sends AText with CRLF appended. ACallback tells immediately whether the connection took it.</summary>
    procedure SendLine(const AText: string; const ACallback: TLineResultProc = nil);
    /// <summary>Sends AText with CRLF appended. If the backlog has reached the limit, waits up to ATimeoutMs (0 is forever)
    /// until there is room. True if the connection took it.</summary>
    function SendLineSync(const AText: string; const ATimeoutMs: Integer = 0): Boolean;
    /// <summary>Waits up to ATimeoutMs (0 is forever) for one line from the receive queue and takes it. False if there is
    /// no line or the connection is lost. Warning: if OnLine is assigned, lines do not accumulate in the queue, so
    /// ReadLine is always False.</summary>
    function ReadLine(const ATimeoutMs: Integer; out ALine: string): Boolean;

    /// <summary>Whether connected (the answer at that moment).</summary>
    property Connected: Boolean read GetConnected;
    property Host: string read GetHost;
    property Port: Word read GetPort;
    /// <summary>Verifies the server's certificate. Default True. Set before connecting.</summary>
    property VerifyCert: Boolean read GetVerifyCert write SetVerifyCert;
    /// <summary>Additional certificate authorities to trust (PEM).</summary>
    property TrustedCaPem: string read GetTrustedCaPem write SetTrustedCaPem;
    /// <summary>Why the last connection failed or was lost.</summary>
    property LastError: TNetError read GetLastError;
    property OnConnected: TLineNotifyProc read GetOnConnected write SetOnConnected;
    /// <summary>When an established connection has ended.</summary>
    property OnDisconnected: TLineNotifyProc read GetOnDisconnected write SetOnDisconnected;
    /// <summary>Encoding of line text (default UTF-8).</summary>
    property Encoding: TEncoding read GetEncoding write SetEncoding;
    /// <summary>Handler called when a line is received. If assigned, lines go to this handler instead of the queue.</summary>
    property OnLine: TLineProc read GetOnLine write SetOnLine;
    /// <summary>TLS mode set at creation (read-only).</summary>
    property TlsMode: TLineTlsMode read GetTlsMode;
  end;

  /// <summary>Implementation of a line-based text protocol client. The TLS mode is set by a constructor argument.</summary>
  TLineClient = class(TInterfacedObject, IInterface, ILineClient)
  strict private
    const
      MaxLineLength = 64 * 1024;
      UpgradeMs = 15000;
    type
      { told when the last handler has returned }
      PFarewell = ^TFarewell;
      TFarewell = record
        Target: TPoolTarget;
        Client: TLineClient;
      end;
    var
      FFarewell: TFarewell;
      FGroup: TLinkGroup;
      FLock: TCriticalSection;
      { a line, the end, or room to send }
      FLineEvent: TEvent;
      FRoomEvent: TEvent;
      { the outcome of connecting or of STARTTLS }
      FOutcomeEvent: TEvent;
      FTlsMode: TLineTlsMode;
      FEncoding: TEncoding;
      FOnLine: TLineProc;
      FOnConnected: TLineNotifyProc;
      FOnDisconnected: TLineNotifyProc;
      FVerifyCert: Boolean;
      FTrustedCaPem: string;
      FHost: string;
      FPort: Word;

      { under FLock, of the connection that is or was the last }
      FLink: TNetLink;
      FConnected: Boolean;
      FSecured: Boolean;
      FEnded: Boolean;
      FError: TNetError;
      FAnswer: TLineResultProc;
      FBuffer: TBytes;
      FLines: TQueue<TBytes>;
      FReceivedCount: Int64;
    function IsCurrent(ALink: TNetLink): Boolean;
    function TlsSettings: TClientTlsSettings;
    procedure Start(const AHost: string; APort: Word; AConnectMs: Integer; const ACallback: TLineResultProc);
    procedure LinkConnected(ALink: TNetLink);
    procedure LinkReceived(ALink: TNetLink; const AData: TBytes);
    procedure LinkSecured(ALink: TNetLink);
    procedure LinkEnded(ALink: TNetLink; const AError: TNetError);
    procedure Finish(ALink: TNetLink; const AError: TNetError);
    function LineBytes(const AText: string): TBytes;
    function HasEnded: Boolean;
    class procedure FarewellPosted(AOwner: Pointer; const AEvent: TBackendEvent); static;
  protected
    { the last reference may go in a handler of this very object }
    function _Release: Integer; {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF};
  public
    constructor Create(const ATlsMode: TLineTlsMode = ltmNone); reintroduce;
    /// <summary>Disconnects and waits for running handlers to finish. If the last reference disappears inside its own
    /// handler, it does not wait and cleans up in the background.</summary>
    destructor Destroy; override;
    { at the end of the program: whoever waits in one of them is answered }
    class procedure EndAll; static;

    function GetConnected: Boolean;
    function GetHost: string;
    function GetPort: Word;
    function GetVerifyCert: Boolean;
    procedure SetVerifyCert(const AValue: Boolean);
    function GetTrustedCaPem: string;
    procedure SetTrustedCaPem(const AValue: string);
    function GetLastError: TNetError;
    function GetOnConnected: TLineNotifyProc;
    procedure SetOnConnected(const AValue: TLineNotifyProc);
    function GetOnDisconnected: TLineNotifyProc;
    procedure SetOnDisconnected(const AValue: TLineNotifyProc);
    function GetEncoding: TEncoding;
    procedure SetEncoding(const AValue: TEncoding);
    function GetOnLine: TLineProc;
    procedure SetOnLine(const AValue: TLineProc);
    function GetTlsMode: TLineTlsMode;

    procedure Connect(const AHost: string; const APort: Word; const ACallback: TLineResultProc = nil);
    function ConnectSync(const AHost: string; const APort: Word; const ATimeoutMs: Integer = 0): Boolean;
    procedure Disconnect;
    function UpgradeToTLS(const ATimeoutMs: Integer = 0): Boolean;
    procedure SendLine(const AText: string; const ACallback: TLineResultProc = nil);
    function SendLineSync(const AText: string; const ATimeoutMs: Integer = 0): Boolean;
    function ReadLine(const ATimeoutMs: Integer; out ALine: string): Boolean;

    /// <summary>Whether connected (the answer at that moment).</summary>
    property Connected: Boolean read GetConnected;
    property Host: string read GetHost;
    property Port: Word read GetPort;
    /// <summary>Verifies the server's certificate. Default True. Set before connecting.</summary>
    property VerifyCert: Boolean read GetVerifyCert write SetVerifyCert;
    /// <summary>Additional certificate authorities to trust (PEM).</summary>
    property TrustedCaPem: string read GetTrustedCaPem write SetTrustedCaPem;
    /// <summary>Why the last connection failed or was lost.</summary>
    property LastError: TNetError read GetLastError;
    property OnConnected: TLineNotifyProc read GetOnConnected write SetOnConnected;
    /// <summary>When an established connection has ended.</summary>
    property OnDisconnected: TLineNotifyProc read GetOnDisconnected write SetOnDisconnected;
    /// <summary>Encoding of line text (default UTF-8).</summary>
    property Encoding: TEncoding read GetEncoding write SetEncoding;
    /// <summary>Handler called when a line is received. If assigned, lines go to this handler instead of the queue.</summary>
    property OnLine: TLineProc read GetOnLine write SetOnLine;
    /// <summary>TLS mode set at creation (read-only).</summary>
    property TlsMode: TLineTlsMode read GetTlsMode;
  end;

implementation

{$REGION 'uses'}
uses
  Net.Deadlines,
  Net.Threads,
  Net.Http.Client.Tls,
  Net.Tls.Link;
{$ENDREGION}

resourcestring
  SLineText = '줄에 CR, LF, NUL 을 넣을 수 없습니다.';
  SLineTooLong = '받은 줄이 %d바이트를 넘습니다.';
  SLinePlaintextLeft = '서버가 TLS 로 바꾸기 전에 평문을 더 보냈습니다.';
  SLineNoUpgrade = 'TLS 로 바꿀 평문 연결이 없습니다.';
  SLineUpgradeTimeout = 'TLS 핸드셰이크가 %d ms 안에 끝나지 않았습니다.';
  SLineReplaced = '새 연결을 시작해 끊었습니다.';
  SLineInHandler = '자기 처리기 안에서는 기다릴 수 없습니다.';

type
  { bytes as they are, until it is told to become TLS: by a send whose code says how many bytes the client has seen }
  TLinePlain = class(TNetProtocol)
  strict private
    FHost: string;
    FSettings: TClientTlsSettings;
    FPassed: Int64;
  public
    constructor Create(const AHost: string; const ASettings: TClientTlsSettings);
    class function UpgradeCode(AReceived: Int64): Integer; static;
    procedure Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput); override;
    procedure Sending(const AData: TBytes; ACode: Integer; var AOutput: TNetOutput); override;
  end;

{ TLinePlain }

constructor TLinePlain.Create(const AHost: string; const ASettings: TClientTlsSettings);
begin
  inherited Create;
  FHost := AHost;
  FSettings := ASettings;
end;

class function TLinePlain.UpgradeCode(AReceived: Int64): Integer;
begin
  { never 0, which is an ordinary send }
  Result := Integer(AReceived and $3FFFFFFF) + 1;
end;

procedure TLinePlain.Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput);
begin
  Inc(FPassed, ACount);
  AOutput.PassUp(AData, ACount);
end;

procedure TLinePlain.Sending(const AData: TBytes; ACode: Integer; var AOutput: TNetOutput);
begin
  if ACode = 0 then
  begin
    AOutput.Send(AData);
    Exit;
  end;

  if ACode <> UpgradeCode(FPassed) then
  begin
    AOutput.Fail(nfProtocol, SLinePlaintextLeft);
    Exit;
  end;
  try
    AOutput.Become(OpenSslTls(FHost, FSettings), nil, 0);
  except
    { no library, or authorities that cannot be read }
    on E: Exception do
      AOutput.Fail(nfTls, E.Message);
  end;
end;

{ TLineClient }

var
  { those that exist; the lock is not freed: one may go later than this unit }
  LiveLock: TCriticalSection;
  Live: TList<TLineClient>;
  IsEnding: Boolean;

constructor TLineClient.Create(const ATlsMode: TLineTlsMode);
begin
  inherited Create;
  FTlsMode := ATlsMode;
  FEncoding := TEncoding.UTF8;
  FVerifyCert := True;
  FEnded := True;
  FLock := TCriticalSection.Create;
  FLineEvent := TEvent.Create(nil, True, True, '');
  FRoomEvent := TEvent.Create(nil, True, True, '');
  FOutcomeEvent := TEvent.Create(nil, True, True, '');
  FLines := TQueue<TBytes>.Create;
  FFarewell.Target.OnEvent := FarewellPosted;
  FFarewell.Client := Self;

  FGroup := TLinkGroup.Create(TNetPool.Shared);
  FGroup.OnConnected := LinkConnected;
  FGroup.OnReceived := LinkReceived;
  FGroup.OnConnectFailed := LinkEnded;
  FGroup.OnDisconnected := LinkEnded;
  FGroup.OnNotice := procedure(ALink: TNetLink; ANotice: TNetNotice)
    begin
      if ANotice is TTlsNotice then
        LinkSecured(ALink);
    end;
  FGroup.OnWritable := procedure(ALink: TNetLink)
    begin
      FRoomEvent.SetEvent;
    end;

  LiveLock.Enter;
  Live.Add(Self);
  if IsEnding then
    FGroup.Stop;
  LiveLock.Leave;
end;

class procedure TLineClient.EndAll;
begin
  LiveLock.Enter;
  IsEnding := True;
  { ends the connections and lets no new one begin; the news comes on the threads of the pool }
  for var Client in Live do
    Client.FGroup.Stop;
  LiveLock.Leave;

  while True do
  begin
    var IsQuiet := True;
    LiveLock.Enter;
    for var Client in Live do
      IsQuiet := IsQuiet and Client.HasEnded;
    LiveLock.Leave;
    if IsQuiet or (TDeadlineWheel.Now >= TNetThread.EndLimit) then
      Break;
    Sleep(1);
  end;
end;

function TLineClient.HasEnded: Boolean;
begin
  FLock.Enter;
  Result := FEnded;
  FLock.Leave;
end;

destructor TLineClient.Destroy;
begin
  LiveLock.Enter;
  Live.Remove(Self);
  LiveLock.Leave;
  { an object whose creation failed has not got all of them }
  if FGroup <> nil then
  begin
    FGroup.Stop;
    { at the end of the program connections may be left, and what they hold with them }
    if not FGroup.WaitIdle then
      Exit;
    FGroup.Free;
  end;
  FLines.Free;
  FOutcomeEvent.Free;
  FRoomEvent.Free;
  FLineEvent.Free;
  FLock.Free;
  inherited Destroy;
end;

function TLineClient._Release: Integer;
begin
  Result := AtomicDecrement(FRefCount);
  if Result <> 0 then
    Exit;
  if not FGroup.InOwnNotice then
  begin
    Destroy;
    Exit;
  end;
  { the handler that is running goes on using it. No thread of its own: nobody would wait for that at the end of the program }
  FGroup.StopThen(@FFarewell);
end;

class procedure TLineClient.FarewellPosted(AOwner: Pointer; const AEvent: TBackendEvent);
begin
  PFarewell(AOwner).Client.Destroy;
end;

function TLineClient.IsCurrent(ALink: TNetLink): Boolean;
begin
  Result := (ALink.Id <> 0) and (ALink.Id = FLink.Id);
end;

function TLineClient.TlsSettings: TClientTlsSettings;
begin
  Result := Default(TClientTlsSettings);
  Result.ExtraAuthorities := FTrustedCaPem;
  if not FVerifyCert then
    Result.AcceptAnyPeerReason := 'TLineClient.VerifyCert is off';
end;

procedure TLineClient.Start(const AHost: string; APort: Word; AConnectMs: Integer; const ACallback: TLineResultProc);
var
  Failure: TNetError;
  Stack: TNetProtocol;
begin
  { what there was ends for whoever waits for it, too }
  var Before := FLink;
  Finish(Before, TNetError.Make(nfCancelled, SLineReplaced));
  Before.Abort;

  FLock.Enter;
  FHost := AHost;
  FPort := APort;
  FLink := Default(TNetLink);
  FAnswer := ACallback;
  FError := TNetError.None;
  FBuffer := nil;
  FLines.Clear;
  FReceivedCount := 0;
  FSecured := False;
  FEnded := False;
  FLineEvent.ResetEvent;
  FRoomEvent.ResetEvent;
  FOutcomeEvent.ResetEvent;
  FLock.Leave;

  Failure := TNetError.None;
  Stack := nil;
  try
    case FTlsMode of
      ltmImplicit: Stack := OpenSslTls(AHost, TlsSettings);
      ltmStartTLS: Stack := TLinePlain.Create(AHost, TlsSettings);
    end;
  except
    on E: Exception do
      Failure := TNetError.Make(nfTls, E.Message);
  end;

  if Failure.Ok then
    FGroup.Connect(AHost, APort, Stack, AConnectMs,
      procedure(ALink: TNetLink)
      begin
        FLock.Enter;
        FLink := ALink;
        FLock.Leave;
      end, Failure);
  if not Failure.Ok then
    Finish(Default(TNetLink), Failure);
end;

{ the end of the connection that ALink was, or of one that could not be begun; the first word is the last }
procedure TLineClient.Finish(ALink: TNetLink; const AError: TNetError);
begin
  FLock.Enter;
  if FEnded or (ALink.Id <> FLink.Id) then
  begin
    FLock.Leave;
    Exit;
  end;
  FEnded := True;
  var WasConnected := FConnected;
  FConnected := False;
  if FError.Ok then
    FError := AError;
  var Answer := FAnswer;
  FAnswer := nil;
  FLock.Leave;

  FLineEvent.SetEvent;
  FRoomEvent.SetEvent;
  FOutcomeEvent.SetEvent;
  try
    if Assigned(Answer) then
      Answer(False);
    if WasConnected and Assigned(FOnDisconnected) then
      FOnDisconnected();
  except
    { what a handler does not catch has no place to go }
  end;
end;

procedure TLineClient.LinkConnected(ALink: TNetLink);
begin
  FLock.Enter;
  var IsMine := IsCurrent(ALink) and not FEnded;
  var Answer := FAnswer;
  if IsMine then
  begin
    FConnected := True;
    FAnswer := nil;
  end;
  FLock.Leave;
  if not IsMine then
    Exit;

  FOutcomeEvent.SetEvent;
  try
    if Assigned(Answer) then
      Answer(True);
    if Assigned(FOnConnected) then
      FOnConnected();
  except
    { as in Finish }
  end;
end;

procedure TLineClient.LinkSecured(ALink: TNetLink);
begin
  FLock.Enter;
  var IsMine := IsCurrent(ALink) and FConnected;
  if IsMine then
    FSecured := True;
  FLock.Leave;
  if IsMine then
    FOutcomeEvent.SetEvent;
end;

procedure TLineClient.LinkReceived(ALink: TNetLink; const AData: TBytes);
begin
  var Fresh: TArray<TBytes> := nil;
  var TooLong := False;

  FLock.Enter;
  try
    if not IsCurrent(ALink) or FEnded then
      Exit;
    Inc(FReceivedCount, Length(AData));

    { what is left of before has no line end in it: only the new part is looked at }
    var LookAt := Length(FBuffer);
    FBuffer := FBuffer + AData;
    var LineAt := 0;
    for var I := LookAt to High(FBuffer) do
      if FBuffer[I] = 10 then
      begin
        var Count := I - LineAt;
        { the limit is for a line, not for many short ones that come together }
        if Count > MaxLineLength then
        begin
          TooLong := True;
          Break;
        end;
        if (Count > 0) and (FBuffer[I - 1] = 13) then
          Dec(Count);
        Fresh := Fresh + [Copy(FBuffer, LineAt, Count)];
        LineAt := I + 1;
      end;
    if LineAt > 0 then
      FBuffer := Copy(FBuffer, LineAt, MaxInt);
    TooLong := TooLong or (Length(FBuffer) > MaxLineLength);
    if TooLong then
    begin
      FBuffer := nil;
      FError := TNetError.Make(nfTooLarge, Format(SLineTooLong, [MaxLineLength]));
    end;

    if (Fresh <> nil) and not Assigned(FOnLine) then
    begin
      for var Line in Fresh do
        FLines.Enqueue(Line);
      Fresh := nil;
      FLineEvent.SetEvent;
    end;
  finally
    FLock.Leave;
  end;

  for var Line in Fresh do
    try
      var Handler := FOnLine;
      if Assigned(Handler) then
        Handler(FEncoding.GetString(Line));
    except
      { the next line comes all the same }
    end;
  if TooLong then
    ALink.Abort;
end;

procedure TLineClient.LinkEnded(ALink: TNetLink; const AError: TNetError);
begin
  Finish(ALink, AError);
end;

procedure TLineClient.Connect(const AHost: string; const APort: Word; const ACallback: TLineResultProc);
begin
  Start(AHost, APort, -1, ACallback);
end;

function TLineClient.ConnectSync(const AHost: string; const APort: Word; const ATimeoutMs: Integer): Boolean;
begin
  if FGroup.InOwnNotice then
    raise ENetError.Create(SLineInHandler);
  { the outcome comes within the limit of connecting, whatever it is }
  Start(AHost, APort, if ATimeoutMs > 0 then ATimeoutMs else -1, nil);
  FOutcomeEvent.WaitFor(INFINITE);
  Result := GetConnected;
end;

procedure TLineClient.Disconnect;
begin
  FLock.Enter;
  var Link := FLink;
  FLock.Leave;
  Link.Close;
end;

function TLineClient.UpgradeToTLS(const ATimeoutMs: Integer): Boolean;
begin
  Result := False;
  if FGroup.InOwnNotice then
    raise ENetError.Create(SLineInHandler);

  FLock.Enter;
  var Link := FLink;
  var Failure := TNetError.None;
  if (FTlsMode <> ltmStartTLS) or not FConnected or FSecured then
    Failure := TNetError.Make(nfInvalid, SLineNoUpgrade)
  else if (FLines.Count > 0) or (FBuffer <> nil) then
    Failure := TNetError.Make(nfProtocol, SLinePlaintextLeft);
  var Code := TLinePlain.UpgradeCode(FReceivedCount);
  if not Failure.Ok then
    FError := Failure
  else
    FOutcomeEvent.ResetEvent;
  FLock.Leave;

  if not Failure.Ok then
  begin
    if Failure.Kind = nfProtocol then
      Link.Abort;
    Exit;
  end;

  var Limit := if ATimeoutMs > 0 then ATimeoutMs else UpgradeMs;
  if Link.SendOverLimit(nil, Code) and (FOutcomeEvent.WaitFor(Cardinal(Limit)) <> wrSignaled) then
  begin
    FLock.Enter;
    if not FSecured and FError.Ok then
      FError := TNetError.Make(nfTimeout, Format(SLineUpgradeTimeout, [Limit]));
    FLock.Leave;
    Link.Abort;
    Exit;
  end;

  FLock.Enter;
  Result := FSecured and FConnected;
  FLock.Leave;
end;

{ a line end hidden in an argument would be one command more }
function TLineClient.LineBytes(const AText: string): TBytes;
begin
  for var Letter in AText do
    if (Letter = #0) or (Letter = #10) or (Letter = #13) then
      raise EArgumentException.Create(SLineText);
  Result := FEncoding.GetBytes(AText) + TBytes.Create(13, 10);
end;

procedure TLineClient.SendLine(const AText: string; const ACallback: TLineResultProc);
begin
  var Data := LineBytes(AText);
  FLock.Enter;
  var Link := FLink;
  FLock.Leave;
  var IsTaken := Link.Send(Data) = srQueued;
  if Assigned(ACallback) then
    ACallback(IsTaken);
end;

function TLineClient.SendLineSync(const AText: string; const ATimeoutMs: Integer): Boolean;
begin
  var Data := LineBytes(AText);
  FLock.Enter;
  var Link := FLink;
  FLock.Leave;

  var Until64 := TThread.GetTickCount64 + UInt64(ATimeoutMs);
  repeat
    { before the attempt: room that comes after it is not missed }
    FRoomEvent.ResetEvent;
    var Taken := Link.Send(Data);
    if Taken <> srFull then
      Exit(Taken = srQueued);
    if FGroup.InOwnNotice then
      Exit(False);

    var Wait: Cardinal := INFINITE;
    if ATimeoutMs > 0 then
    begin
      var Now64 := TThread.GetTickCount64;
      if Now64 >= Until64 then
        Exit(False);
      Wait := Cardinal(Until64 - Now64);
    end;
    FRoomEvent.WaitFor(Wait);
  until False;
end;

function TLineClient.ReadLine(const ATimeoutMs: Integer; out ALine: string): Boolean;
var
  Data: TBytes;

  { what came before the end is there to be read after it: a server answers QUIT and closes }
  function TakeOne(out AIsOver: Boolean): Boolean;
  begin
    FLock.Enter;
    try
      Result := FLines.Count > 0;
      if Result then
        Data := FLines.Dequeue;
      AIsOver := FEnded;
      if not Result and not FEnded then
        FLineEvent.ResetEvent;
    finally
      FLock.Leave;
    end;
  end;

var
  IsOver: Boolean;
begin
  ALine := '';
  Result := TakeOne(IsOver);
  if not Result and not IsOver then
  begin
    if FGroup.InOwnNotice then
      raise ENetError.Create(SLineInHandler);
    FLineEvent.WaitFor(if ATimeoutMs > 0 then Cardinal(ATimeoutMs) else INFINITE);
    Result := TakeOne(IsOver);
  end;
  if Result then
    ALine := FEncoding.GetString(Data);
end;

function TLineClient.GetConnected: Boolean;
begin
  FLock.Enter;
  Result := FConnected;
  FLock.Leave;
end;

function TLineClient.GetHost: string;
begin
  Result := FHost;
end;

function TLineClient.GetPort: Word;
begin
  Result := FPort;
end;

function TLineClient.GetVerifyCert: Boolean;
begin
  Result := FVerifyCert;
end;

procedure TLineClient.SetVerifyCert(const AValue: Boolean);
begin
  FVerifyCert := AValue;
end;

function TLineClient.GetTrustedCaPem: string;
begin
  Result := FTrustedCaPem;
end;

procedure TLineClient.SetTrustedCaPem(const AValue: string);
begin
  FTrustedCaPem := AValue;
end;

function TLineClient.GetLastError: TNetError;
begin
  FLock.Enter;
  Result := FError;
  FLock.Leave;
end;

function TLineClient.GetOnConnected: TLineNotifyProc;
begin
  Result := FOnConnected;
end;

procedure TLineClient.SetOnConnected(const AValue: TLineNotifyProc);
begin
  FOnConnected := AValue;
end;

function TLineClient.GetOnDisconnected: TLineNotifyProc;
begin
  Result := FOnDisconnected;
end;

procedure TLineClient.SetOnDisconnected(const AValue: TLineNotifyProc);
begin
  FOnDisconnected := AValue;
end;

function TLineClient.GetEncoding: TEncoding;
begin
  Result := FEncoding;
end;

procedure TLineClient.SetEncoding(const AValue: TEncoding);
begin
  if AValue <> nil then
    FEncoding := AValue;
end;

function TLineClient.GetOnLine: TLineProc;
begin
  Result := FOnLine;
end;

procedure TLineClient.SetOnLine(const AValue: TLineProc);
begin
  FOnLine := AValue;
end;

function TLineClient.GetTlsMode: TLineTlsMode;
begin
  Result := FTlsMode;
end;

initialization
  LiveLock := TCriticalSection.Create;
  Live := TList<TLineClient>.Create;
  IsEnding := False;

finalization
  TLineClient.EndAll;

end.
