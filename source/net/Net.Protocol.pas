unit Net.Protocol;

{ The ground of what runs on a connection. A protocol gets bytes and writes down what is to happen; it knows neither
  sockets nor clocks nor threads, so it is tested by handing it bytes. It runs in the protocol lane: no user code.

  Protocols lie on top of each other. The lowest one gets what the socket gave; what a protocol passes up is what the
  one above it receives; what one sends goes through Sending of all below it. Above the top there are the notices,
  below the lowest there is the socket. A transform (TLS) is a protocol that passes up. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Types,
  Net.Lanes;
{$ENDREGION}

type
  TNoticeKind = (nkConnected, nkReceived, nkProtocol, nkWritable, nkPeerFinished, nkConnectFailed,
    nkDisconnected);

  /// <summary>One event going to the notification queue. A protocol makes nkProtocol, and if more values are needed it
/// inherits to hold them.</summary>
  TNetNotice = class(TLaneItem)
  public
    Kind: TNoticeKind;
    /// <summary>Number the protocol defines.</summary>
    Code: Integer;
    /// <summary>Size counted toward backpressure: the data bytes and the share of one event.</summary>
    Cost: Integer;
    Data: TBytes;
    constructor Create(AKind: TNoticeKind; const AData: TBytes = nil; ACode: Integer = 0);
  end;

  TEndNotice = class(TNetNotice)
  public
    Error: TNetError;
    constructor Create(AKind: TNoticeKind; const AError: TNetError);
  end;

  TNetProtocol = class;

  TOutputEnd = (oeNone, oeClose, oeFail);

  /// <summary>A list the protocol writes into. The caller creates and empties it. Whatever the order written, it is done in
  /// this order: deadline, bytes to send, events, bytes to pass up, end to pass up, insert/replace, close.</summary>
  TNetOutput = record
  strict private
    procedure Append(var ABytes: TBytes; var ACount: Integer; var AShared: Boolean; AData: PByte; ASize: Integer);
  public
    FirstNotice: TNetNotice;
    LastNotice: TNetNotice;
    Bytes: TBytes;
    ByteCount: Integer;
    { the array is somebody else's: not to be written to }
    BytesShared: Boolean;
    UpBytes: TBytes;
    UpCount: Integer;
    UpShared: Boolean;
    UpEnded: Boolean;
    Ending: TOutputEnd;
    EndMs: Integer;
    QuietMs: Integer;
    TotalMs: Integer;
    Error: TNetError;
    { negative: leave it as it is }
    DeadlineMs: Integer;
    Successor: TNetProtocol;
    Lower: TNetProtocol;
    Rest: TBytes;
    FlushAsked: Boolean;
    FlushOnPool: Boolean;
    procedure Reset;
    /// <summary>Event to send to the notification queue. Cannot be raised before being ready (IsReady).</summary>
    procedure Emit(ANotice: TNetNotice);
    /// <summary>To the peer. The array is only held, not copied.</summary>
    procedure Send(const AData: TBytes); overload;
    procedure Send(AData: PByte; ACount: Integer); overload;
    /// <summary>To the protocol above. If this is the top, it becomes an nkReceived notification.</summary>
    procedure PassUp(const AData: TBytes); overload;
    procedure PassUp(AData: PByte; ACount: Integer); overload;
    /// <summary>Tells the layer above that the receiving side has ended. If the top one calls it, closing starts after the
    /// notifications up to then are handled. A protocol with answers left does not call it in PeerFinished but keeps it
    /// and calls later.</summary>
    procedure PassEnd;
    /// <summary>Closes after sending everything taken. AEndMs is the time to wait for the peer's end after the FIN goes out;
    /// it can only shorten within the connection's CloseMs. 0 keeps CloseMs.</summary>
    procedure Close(AEndMs: Integer = 0);
    /// <summary>Answers and closes while the peer is still sending. The peer may not read the answer before it has sent
    ///   everything, so after sending the FIN, whatever arrives is read and discarded regardless of amount: disconnects
    ///   after AQuietMs of quiet (0 means not watched) or when ATotalMs passes in all.</summary>
    procedure CloseDiscarding(AQuietMs, ATotalMs: Integer);
    procedure Fail(AKind: TNetFailure; const AText: string);
    /// <summary>0 removes the deadline.</summary>
    procedure SetDeadline(AMs: Integer);
    /// <summary>Has Flushed called once when all bytes output so far have been handed to the system; immediately if there is
    /// nothing to send. Once closing has started only protocols that hold something (Held) are called, and for the rest
    /// Closing does that job. With AOnPool it is not called on the thread that called Send but handed to a pool thread.
    /// The order is unchanged (for long work such as compression).</summary>
    procedure AskFlushed(AOnPool: Boolean = False);
    /// <summary>Hands over this protocol's position. ARest is bytes received but not yet processed.</summary>
    procedure Become(ASuccessor: TNetProtocol; ARest: PByte; ACount: Integer);
    /// <summary>Inserts directly below this protocol from now on. Bytes written to this output do not yet go through it,
    /// and ARest is the first thing the new protocol receives.</summary>
    procedure InsertBelow(ALower: TNetProtocol; ARest: PByte; ACount: Integer);
    /// <summary>Frees what was written but not used.</summary>
    procedure Discard;
  end;

  /// <summary>What to subtract from the backlog when one byte bundle has fully gone out: what the user gave and what the
/// protocol produced itself.</summary>
  TSendCredit = record
    Plain: Integer;
    Own: Integer;
  end;

  /// <summary>What the encrypting layer established. It is only text, so the reader need not know that layer's unit.</summary>
  TNetSecurity = record
    /// <summary>E.g. "TLS 1.3".</summary>
    Version: string;
    Cipher: string;
    /// <summary>Protocol chosen by ALPN. Empty text if none.</summary>
    Alpn: string;
    /// <summary>Name the client connected to (SNI, lower case). Empty text if none.</summary>
    ServerName: string;
    /// <summary>Whether an earlier connection was resumed (ticket).</summary>
    Resumed: Boolean;
    /// <summary>The peer's certificate. All empty if it gave none.</summary>
    PeerSubject: string;
    PeerIssuer: string;
    /// <summary>Text of the subject alternative names.</summary>
    PeerNames: string;
    /// <summary>SHA-256 fingerprint (lower-case hex).</summary>
    PeerFingerprint: string;
    PeerNotBefore: TDateTime;
    PeerNotAfter: TDateTime;
    function HasPeerCertificate: Boolean;
  end;

  TNetProtocol = class abstract
  strict private
    type
      TOwed = record
        Until64: Int64;
        Credit: TSendCredit;
      end;
    var
      FOwed: TArray<TOwed>;
      FOwedFirst: Integer;
      FOwedCount: Integer;
      FEntered: Int64;
  public
    { the links' business: neighbours, the time of the next limit (0 none), and which user bytes are still inside }
    Above: TNetProtocol;
    Below: TNetProtocol;
    DueAt: Int64;
    { Started was called }
    Begun: Boolean;
    { replaced or ended }
    Gone: Boolean;
    { Flushed is owed }
    AwaitsFlush: Boolean;
    { it came in after the connection had been announced: the transport's limit for getting ready is over }
    CameLate: Boolean;
    procedure EnterCredit(ABytes: Integer; const ACredit: TSendCredit);
    function LeaveCredit: TSendCredit;
    { everything, whatever Held says: for a protocol that goes away }
    function DropCredit: TSendCredit;
    { something given to Sending has not left; cheaper than Held }
    function OwesCredit: Boolean; inline;
  public
    /// <summary>Lays below this protocol. Only before it is attached to a connection. Returns itself.</summary>
    function Over(ALower: TNetProtocol): TNetProtocol;
    /// <summary>Once after everything below is ready.</summary>
    procedure Started(var AOutput: TNetOutput); virtual;
    /// <summary>While False the protocol above does not start and no connected notification goes out (handshake).</summary>
    function IsReady: Boolean; virtual;
    procedure Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput); virtual; abstract;
    /// <summary>Bytes sent from above. ACode is a number the sender chooses. By default they are passed down as is.</summary>
    procedure Sending(const AData: TBytes; ACode: Integer; var AOutput: TNetOutput); virtual;
    /// <summary>Number of bytes received by Sending but not yet sent out.</summary>
    function Held: Integer; virtual;
    /// <summary>The receiving side from below has ended. The default is PassEnd.</summary>
    procedure PeerFinished(var AOutput: TNetOutput); virtual;
    /// <summary>Everything taken has gone out and the FIN goes out now. Write the last things to send.</summary>
    procedure Closing(var AOutput: TNetOutput); virtual;
    /// <summary>The time asked for with AskFlushed has come: all bytes this protocol output have been handed to the system
    /// and nothing is held below. Write the next portion, and if more remains ask again. If something is held (Held), it
    /// comes while closing too.</summary>
    procedure Flushed(var AOutput: TNetOutput); virtual;
    /// <summary>The time set by SetDeadline has come. Also called when the connection's ready time limit (ConnectMs) passes
    /// without becoming ready. If the reason is not written with Fail then, the transport layer ends it with its own
    /// text.</summary>
    procedure Expired(var AOutput: TNetOutput); virtual;
    procedure Closed(const AError: TNetError); virtual;
    /// <summary>True for an encrypting layer, which writes what it established. Call only after ready, inside the
/// connection's queue.</summary>
    function DescribeSecurity(out ASecurity: TNetSecurity): Boolean; virtual;
  end;

implementation

const
  { what a notice takes even without bytes, so that a flood of empty ones is counted too }
  NoticeOverhead = 96;

{ TNetSecurity }

function TNetSecurity.HasPeerCertificate: Boolean;
begin
  Result := PeerFingerprint <> '';
end;

{ TNetNotice }

constructor TNetNotice.Create(AKind: TNoticeKind; const AData: TBytes; ACode: Integer);
begin
  Kind := AKind;
  Code := ACode;
  Data := AData;
  Cost := Length(AData) + NoticeOverhead;
end;

constructor TEndNotice.Create(AKind: TNoticeKind; const AError: TNetError);
begin
  inherited Create(AKind);
  Error := AError;
end;

{ TNetOutput }

procedure TNetOutput.Reset;
begin
  FirstNotice := nil;
  LastNotice := nil;
  Bytes := nil;
  ByteCount := 0;
  BytesShared := False;
  UpBytes := nil;
  UpCount := 0;
  UpShared := False;
  UpEnded := False;
  Ending := oeNone;
  DeadlineMs := -1;
  Successor := nil;
  Lower := nil;
  Rest := nil;
  FlushAsked := False;
  FlushOnPool := False;
end;

procedure TNetOutput.Discard;
begin
  while FirstNotice <> nil do
  begin
    var Notice := FirstNotice;
    FirstNotice := TNetNotice(Notice.NextItem);
    Notice.Free;
  end;
  FreeAndNil(Successor);
  FreeAndNil(Lower);
end;

procedure TNetOutput.Emit(ANotice: TNetNotice);
begin
  if LastNotice = nil then
    FirstNotice := ANotice
  else
    LastNotice.NextItem := ANotice;
  LastNotice := ANotice;
end;

procedure TNetOutput.Append(var ABytes: TBytes; var ACount: Integer; var AShared: Boolean; AData: PByte;
  ASize: Integer);
begin
  if ASize <= 0 then
    Exit;

  if AShared or (ACount + ASize > Length(ABytes)) then
  begin
    { exact the first time: most outputs are written once }
    var Room := ACount + ASize;
    if ACount > 0 then
      Room := Room * 3 div 2;
    var Fresh: TBytes;
    SetLength(Fresh, Room);
    if ACount > 0 then
      Move(ABytes[0], Fresh[0], ACount);
    ABytes := Fresh;
    AShared := False;
  end;
  Move(AData^, ABytes[ACount], ASize);
  Inc(ACount, ASize);
end;

procedure TNetOutput.Send(const AData: TBytes);
begin
  if ByteCount = 0 then
  begin
    Bytes := AData;
    ByteCount := Length(AData);
    BytesShared := True;
  end
  else if Length(AData) > 0 then
    Append(Bytes, ByteCount, BytesShared, @AData[0], Length(AData));
end;

procedure TNetOutput.Send(AData: PByte; ACount: Integer);
begin
  Append(Bytes, ByteCount, BytesShared, AData, ACount);
end;

procedure TNetOutput.PassUp(const AData: TBytes);
begin
  if UpCount = 0 then
  begin
    UpBytes := AData;
    UpCount := Length(AData);
    UpShared := True;
  end
  else if Length(AData) > 0 then
    Append(UpBytes, UpCount, UpShared, @AData[0], Length(AData));
end;

procedure TNetOutput.PassUp(AData: PByte; ACount: Integer);
begin
  Append(UpBytes, UpCount, UpShared, AData, ACount);
end;

procedure TNetOutput.PassEnd;
begin
  UpEnded := True;
end;

procedure TNetOutput.CloseDiscarding(AQuietMs, ATotalMs: Integer);
begin
  if Ending <> oeNone then
    Exit;
  Close;
  QuietMs := AQuietMs;
  TotalMs := ATotalMs;
end;

procedure TNetOutput.Close(AEndMs: Integer);
begin
  if Ending <> oeNone then
    Exit;
  QuietMs := 0;
  TotalMs := 0;
  Ending := oeClose;
  EndMs := AEndMs;
end;

procedure TNetOutput.Fail(AKind: TNetFailure; const AText: string);
begin
  if Ending = oeFail then
    Exit;
  Ending := oeFail;
  Error := TNetError.Make(AKind, AText);
end;

procedure TNetOutput.SetDeadline(AMs: Integer);
begin
  DeadlineMs := AMs;
end;

procedure TNetOutput.AskFlushed(AOnPool: Boolean);
begin
  FlushAsked := True;
  FlushOnPool := FlushOnPool or AOnPool;
end;

procedure TNetOutput.Become(ASuccessor: TNetProtocol; ARest: PByte; ACount: Integer);
begin
  if (Successor <> nil) or (Lower <> nil) then
    raise ENetError.Create('one change of the protocols in one output');
  Successor := ASuccessor;
  SetLength(Rest, ACount);
  if ACount > 0 then
    Move(ARest^, Rest[0], ACount);
end;

procedure TNetOutput.InsertBelow(ALower: TNetProtocol; ARest: PByte; ACount: Integer);
begin
  if (Successor <> nil) or (Lower <> nil) then
    raise ENetError.Create('one change of the protocols in one output');
  Lower := ALower;
  SetLength(Rest, ACount);
  if ACount > 0 then
    Move(ARest^, Rest[0], ACount);
end;

{ TNetProtocol }

{ A position in the bytes given to Sending, and what is due when the protocol has let go of everything before it.
  Bytes leave in the order they came, so one number (Held) tells where the border is }
procedure TNetProtocol.EnterCredit(ABytes: Integer; const ACredit: TSendCredit);
begin
  Inc(FEntered, ABytes);
  if (ACredit.Plain = 0) and (ACredit.Own = 0) then
    Exit;

  if FOwedFirst + FOwedCount = Length(FOwed) then
  begin
    if FOwedFirst > FOwedCount then
    begin
      for var I := 0 to FOwedCount - 1 do
        FOwed[I] := FOwed[FOwedFirst + I];
      FOwedFirst := 0;
    end
    else
      SetLength(FOwed, Length(FOwed) * 2 + 4);
  end;
  var Entry := FOwedFirst + FOwedCount;
  FOwed[Entry].Until64 := FEntered;
  FOwed[Entry].Credit := ACredit;
  Inc(FOwedCount);
end;

function TNetProtocol.LeaveCredit: TSendCredit;
begin
  Result.Plain := 0;
  Result.Own := 0;
  if FOwedCount = 0 then
    Exit;

  var Gone := FEntered - Held;
  while (FOwedCount > 0) and (FOwed[FOwedFirst].Until64 <= Gone) do
  begin
    Inc(Result.Plain, FOwed[FOwedFirst].Credit.Plain);
    Inc(Result.Own, FOwed[FOwedFirst].Credit.Own);
    Inc(FOwedFirst);
    Dec(FOwedCount);
  end;
  if FOwedCount = 0 then
    FOwedFirst := 0;
end;

function TNetProtocol.DropCredit: TSendCredit;
begin
  Result.Plain := 0;
  Result.Own := 0;
  for var I := FOwedFirst to FOwedFirst + FOwedCount - 1 do
  begin
    Inc(Result.Plain, FOwed[I].Credit.Plain);
    Inc(Result.Own, FOwed[I].Credit.Own);
  end;
  FOwedCount := 0;
end;

function TNetProtocol.OwesCredit: Boolean;
begin
  Result := FOwedCount > 0;
end;

function TNetProtocol.Over(ALower: TNetProtocol): TNetProtocol;
begin
  var Lowest := Self;
  while Lowest.Below <> nil do
    Lowest := Lowest.Below;
  Lowest.Below := ALower;
  ALower.Above := Lowest;
  Result := Self;
end;

procedure TNetProtocol.Started(var AOutput: TNetOutput);
begin
end;

function TNetProtocol.IsReady: Boolean;
begin
  Result := True;
end;

procedure TNetProtocol.Sending(const AData: TBytes; ACode: Integer; var AOutput: TNetOutput);
begin
  AOutput.Send(AData);
end;

function TNetProtocol.Held: Integer;
begin
  Result := 0;
end;

procedure TNetProtocol.PeerFinished(var AOutput: TNetOutput);
begin
  AOutput.PassEnd;
end;

procedure TNetProtocol.Closing(var AOutput: TNetOutput);
begin
end;

procedure TNetProtocol.Flushed(var AOutput: TNetOutput);
begin
end;

function TNetProtocol.DescribeSecurity(out ASecurity: TNetSecurity): Boolean;
begin
  ASecurity := Default(TNetSecurity);
  Result := False;
end;

procedure TNetProtocol.Expired(var AOutput: TNetOutput);
begin
end;

procedure TNetProtocol.Closed(const AError: TNetError);
begin
end;

end.
