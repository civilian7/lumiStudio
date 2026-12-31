unit Net.WebSocket.Handshake;

{ The opening handshake of a WebSocket (RFC 6455, 4; RFC 7692, 5 and 7.1) as pure functions over header fields: what a
  client asks, whether a server takes it and what it answers, whether a client accepts the answer. Reading and writing
  the HTTP messages themselves is not done here. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Types,
  Net.WebSocket.Wire;
{$ENDREGION}

type
  /// <summary>One header line.</summary>
  TWebSocketField = record
    Name: string;
    Value: string;
    class function Make(const AName, AValue: string): TWebSocketField; static;
  end;

  TWebSocketFields = TArray<TWebSocketField>;

  /// <summary>A parameter of an extension. It may have no value.</summary>
  TWebSocketExtensionParam = record
    Name: string;
    Value: string;
    HasValue: Boolean;
  end;

  /// <summary>One item of Sec-WebSocket-Extensions. IsValid is False for an item with wrong syntax.</summary>
  TWebSocketExtension = record
    Name: string;
    Params: TArray<TWebSocketExtensionParam>;
    IsValid: Boolean;
  end;

  /// <summary>Parameters of permessage-deflate (RFC 7692 7.1). A window of 0 means not written.</summary>
  TWebSocketDeflateParams = record
    ServerNoContext: Boolean;
    ClientNoContext: Boolean;
    ServerWindowBits: Integer;
    ClientWindowBits: Integer;
    /// <summary>Whether client_max_window_bits was written. In an offer it is written even without a value.</summary>
    HasClientWindow: Boolean;
  end;

  /// <summary>Settings for when a server looks at an upgrade request.</summary>
  TWebSocketServerRules = record
    /// <summary>Origins to accept. Accepts all if empty.</summary>
    Origins: TArray<string>;
    /// <summary>Supported subprotocols.</summary>
    Protocols: TArray<string>;
    /// <summary>Whether permessage-deflate is accepted.</summary>
    Deflate: Boolean;
  end;

  /// <summary>Verdict on an upgrade request. woNotUpgrade: an ordinary HTTP request.</summary>
  TWebSocketOutcome = (woNotUpgrade, woRefused, woAccepted);

  /// <summary>Result of looking at an upgrade request.</summary>
  TWebSocketRequestVerdict = record
    Outcome: TWebSocketOutcome;
    /// <summary>Status code to answer: 101, 400, 403, 426. 0 for an ordinary request.</summary>
    Status: Integer;
    /// <summary>Headers to put in the answer.</summary>
    Fields: TWebSocketFields;
    /// <summary>Chosen subprotocol. Empty text if none.</summary>
    Protocol: string;
    /// <summary>Compression of this connection.</summary>
    Deflate: TWebSocketDeflate;
    /// <summary>Reason for rejecting.</summary>
    Text: string;
  end;

  /// <summary>Result of looking at the server's response.</summary>
  TWebSocketResponseVerdict = record
    Error: TNetError;
    Protocol: string;
    Deflate: TWebSocketDeflate;
  end;

const
  /// <summary>Upper limit of the window we use when compressing. Reduces memory used per connection.</summary>
  WsSendWindowBits = 13;

/// <summary>A new key to put in a request: Base64 of 16 random bytes.</summary>
function WebSocketNewKey: string;

/// <summary>Whether it has the form of Sec-WebSocket-Key: Base64 of 16 bytes, 24 characters.</summary>
function WebSocketIsKey(const AText: string): Boolean;

/// <summary>Accept value for a key (RFC 6455 4.2.2).</summary>
function WebSocketAccept(const AKey: string): string;

/// <summary>Splits the value of Sec-WebSocket-Extensions into items.</summary>
function WebSocketParseExtensions(const AValue: string): TArray<TWebSocketExtension>;

/// <summary>Reads the parameters of a permessage-deflate item. AIsOffer is whether it is the client's offer. False if there
///   is anything unknown, duplicated or out of range.</summary>
function WebSocketReadDeflate(const AExtension: TWebSocketExtension; AIsOffer: Boolean;
  out AParams: TWebSocketDeflateParams): Boolean;

/// <summary>Server: chooses the first acceptable item among the offers. AAnswer is the value to put in the response. False
/// if none.</summary>
function WebSocketAnswerDeflate(const AOffers: string; out AAnswer: string; out ADeflate: TWebSocketDeflate): Boolean;

/// <summary>Server: chooses the first supported subprotocol in the order the client wrote. The spelling is the server's.
/// Empty text if none.</summary>
function WebSocketChooseProtocol(const AOffered: string; const ASupported: TArray<string>): string;

/// <summary>Server: looks at the request and decides the answer. AVersion is a version such as 'HTTP/1.1'. Call the app's
/// check hook after woAccepted.</summary>
function WebSocketCheckRequest(const AMethod, AVersion: string; const AFields: TWebSocketFields;
  const ARules: TWebSocketServerRules): TWebSocketRequestVerdict;

/// <summary>Client: headers to put in the request.</summary>
function WebSocketRequestFields(const AKey: string; const AProtocols: TArray<string>;
  AOfferDeflate: Boolean): TWebSocketFields;

/// <summary>Client: looks at the response. AProtocols and AOfferDeflate are as given for the request. Error is the reason
/// of failure.</summary>
function WebSocketCheckResponse(AStatus: Integer; const AFields: TWebSocketFields; const AKey: string;
  const AProtocols: TArray<string>; AOfferDeflate: Boolean): TWebSocketResponseVerdict;

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}
  System.Hash.Crypto.SHA1,
  System.Base64,
  System.Internal.OsApi;
  {$ELSE}
  { the platform's hash and base64 units are written for Win64 only; these are the compiler's own }
  System.Hash,
  System.NetEncoding,
  Net.Random.Linux;
  {$ENDIF}
{$ENDREGION}

function Base64Of(const ABytes: TBytes): string;
begin
  {$IFDEF MSWINDOWS}
  Result := TBase64.Encode(ABytes);
  {$ELSE}
  Result := TNetEncoding.Base64String.EncodeBytesToString(ABytes);
  {$ENDIF}
end;

/// SHA-1, 20 bytes
function Sha1Of(const ABytes: TBytes): TBytes;
begin
  {$IFDEF MSWINDOWS}
  var Digest := TSHA1.HashBytes(ABytes);
  SetLength(Result, 20);
  Move(Digest, Result[0], 20);
  {$ELSE}
  var Hash := THashSHA1.Create;
  Hash.Update(ABytes);
  Result := Hash.HashAsBytes;
  {$ENDIF}
end;

resourcestring
  SWsKeyRandom = '시스템 난수를 얻지 못함(%d)';
  SWsBadKey = 'Sec-WebSocket-Key 가 없거나 잘못됨';
  SWsBadVersion = '지원하지 않는 WebSocket 판';
  SWsBadOrigin = '허용하지 않는 Origin: %s';
  SWsStatus = 'WebSocket 을 거절한 응답: %d';
  SWsNoUpgrade = '응답의 Upgrade 또는 Connection 이 잘못됨';
  SWsBadAccept = 'Sec-WebSocket-Accept 가 맞지 않음';
  SWsBadProtocol = '제안하지 않은 하위 프로토콜: %s';
  SWsBadExtension = '받아들일 수 없는 확장: %s';

const
  AcceptSuffix = '258EAFA5-E914-47DA-95CA-C5AB0DC85B11';
  DeflateName = 'permessage-deflate';
  ParamServerNoContext = 'server_no_context_takeover';
  ParamClientNoContext = 'client_no_context_takeover';
  ParamServerWindow = 'server_max_window_bits';
  ParamClientWindow = 'client_max_window_bits';
  { zlib does not make a raw stream with a window of 8 bits }
  SmallestSendWindow = 9;

{ header fields }

class function TWebSocketField.Make(const AName, AValue: string): TWebSocketField;
begin
  Result.Name := AName;
  Result.Value := AValue;
end;

{ the lines of one name as one list (RFC 9110, 5.3); how many there were }
function JoinFields(const AFields: TWebSocketFields; const AName: string; out AValue: string): Integer;
begin
  Result := 0;
  AValue := '';
  for var Field in AFields do
    if SameText(Field.Name, AName) then
    begin
      if Result > 0 then
        AValue := AValue + ', ';
      AValue := AValue + Trim(Field.Value);
      Inc(Result);
    end;
end;

function HasListWord(const AValue, AWord: string): Boolean;
begin
  for var Part in AValue.Split([',']) do
    if SameText(Trim(Part), AWord) then
      Exit(True);
  Result := False;
end;

{ values }

function WebSocketNewKey: string;
var
  Seed: TBytes;
begin
  Seed := nil;
  SetLength(Seed, 16);
  var Status := OsRandomBytes(@Seed[0], Length(Seed));
  if Status <> 0 then
    raise ENetError.CreateFmt(SWsKeyRandom, [Status]);
  Result := Base64Of(Seed);
end;

function WebSocketIsKey(const AText: string): Boolean;
begin
  Result := False;
  if (Length(AText) <> 24) or not AText.EndsWith('==') then
    Exit;
  for var I := 1 to 22 do
    case AText[I] of
      'A'..'Z', 'a'..'z', '0'..'9', '+', '/':
        ;
    else
      Exit;
    end;
  Result := True;
end;

function WebSocketAccept(const AKey: string): string;
begin
  Result := Base64Of(Sha1Of(TEncoding.UTF8.GetBytes(AKey + AcceptSuffix)));
end;

{ the extension list: RFC 6455, 9.1 }

type
  TExtensionScanner = record
    Text: string;
    Position: Integer;
    procedure SkipSpace;
    function Current: Char;
    function ScanToken(out AToken: string): Boolean;
    function ScanQuoted(out AToken: string): Boolean;
    procedure SkipItem;
  end;

function IsTokenChar(AChar: Char): Boolean;
begin
  { tchar of RFC 9110, 5.6.2 }
  case AChar of
    'A'..'Z', 'a'..'z', '0'..'9', '!', '#', '$', '%', '&', '''', '*', '+', '-', '.', '^', '_', '`', '|', '~':
      Result := True;
  else
    Result := False;
  end;
end;

function TExtensionScanner.Current: Char;
begin
  if Position <= Length(Text) then
    Result := Text[Position]
  else
    Result := #0;
end;

procedure TExtensionScanner.SkipSpace;
begin
  while (Current = ' ') or (Current = #9) do
    Inc(Position);
end;

function TExtensionScanner.ScanToken(out AToken: string): Boolean;
begin
  var Start := Position;
  while IsTokenChar(Current) do
    Inc(Position);
  AToken := Copy(Text, Start, Position - Start);
  Result := AToken <> '';
end;

function TExtensionScanner.ScanQuoted(out AToken: string): Boolean;
begin
  AToken := '';
  Result := False;
  Inc(Position);
  while Position <= Length(Text) do
  begin
    var Symbol := Current;
    if Symbol = '"' then
    begin
      Inc(Position);
      Exit(True);
    end;
    if (Symbol = '\') and (Position < Length(Text)) then
    begin
      Inc(Position);
      Symbol := Current;
    end;
    AToken := AToken + Symbol;
    Inc(Position);
  end;
end;

{ to the comma that ends the item; one inside quotes does not }
procedure TExtensionScanner.SkipItem;
var
  Ignored: string;
begin
  while (Position <= Length(Text)) and (Current <> ',') do
    if Current = '"' then
      ScanQuoted(Ignored)
    else
      Inc(Position);
end;

function ScanExtension(var AScanner: TExtensionScanner; out AExtension: TWebSocketExtension): Boolean;
begin
  AExtension := Default(TWebSocketExtension);
  Result := False;
  if not AScanner.ScanToken(AExtension.Name) then
    Exit;

  AScanner.SkipSpace;
  while AScanner.Current = ';' do
  begin
    Inc(AScanner.Position);
    AScanner.SkipSpace;
    var Param := Default(TWebSocketExtensionParam);
    if not AScanner.ScanToken(Param.Name) then
      Exit;
    AScanner.SkipSpace;

    if AScanner.Current = '=' then
    begin
      Inc(AScanner.Position);
      AScanner.SkipSpace;
      Param.HasValue := True;
      if AScanner.Current = '"' then
      begin
        if not AScanner.ScanQuoted(Param.Value) then
          Exit;
      end
      else if not AScanner.ScanToken(Param.Value) then
        Exit;
      AScanner.SkipSpace;
    end;
    AExtension.Params := AExtension.Params + [Param];
  end;
  Result := (AScanner.Position > Length(AScanner.Text)) or (AScanner.Current = ',');
end;

function WebSocketParseExtensions(const AValue: string): TArray<TWebSocketExtension>;
var
  Scanner: TExtensionScanner;
  Extension: TWebSocketExtension;
begin
  Result := nil;
  Scanner.Text := AValue;
  Scanner.Position := 1;
  while Scanner.Position <= Length(AValue) do
  begin
    Scanner.SkipSpace;
    { a list may have empty elements: RFC 9110, 5.6.1 }
    if (Scanner.Position <= Length(AValue)) and (Scanner.Current <> ',') then
    begin
      Extension.IsValid := False;
      var IsValid := ScanExtension(Scanner, Extension);
      Extension.IsValid := IsValid;
      if not IsValid then
        Scanner.SkipItem;
      Result := Result + [Extension];
    end;
    Inc(Scanner.Position);
  end;
end;

{ 8 to 15, without a leading zero: RFC 7692, 7.1.2 }
function ReadWindowBits(const AText: string; out ABits: Integer): Boolean;
begin
  ABits := 0;
  if (Length(AText) = 1) and (AText[1] in ['8', '9']) then
    ABits := Ord(AText[1]) - Ord('0')
  else if (Length(AText) = 2) and (AText[1] = '1') and (AText[2] in ['0'..'5']) then
    ABits := 10 + Ord(AText[2]) - Ord('0');
  Result := ABits > 0;
end;

function WebSocketReadDeflate(const AExtension: TWebSocketExtension; AIsOffer: Boolean;
  out AParams: TWebSocketDeflateParams): Boolean;
begin
  AParams := Default(TWebSocketDeflateParams);
  Result := False;
  if not AExtension.IsValid or not SameText(AExtension.Name, DeflateName) then
    Exit;

  for var Param in AExtension.Params do
    if SameText(Param.Name, ParamServerNoContext) then
    begin
      if Param.HasValue or AParams.ServerNoContext then
        Exit;
      AParams.ServerNoContext := True;
    end
    else if SameText(Param.Name, ParamClientNoContext) then
    begin
      if Param.HasValue or AParams.ClientNoContext then
        Exit;
      AParams.ClientNoContext := True;
    end
    else if SameText(Param.Name, ParamServerWindow) then
    begin
      if (AParams.ServerWindowBits <> 0) or not ReadWindowBits(Param.Value, AParams.ServerWindowBits) then
        Exit;
    end
    else if SameText(Param.Name, ParamClientWindow) then
    begin
      if AParams.HasClientWindow then
        Exit;
      AParams.HasClientWindow := True;
      if Param.HasValue then
      begin
        if not ReadWindowBits(Param.Value, AParams.ClientWindowBits) then
          Exit;
      end
      else if not AIsOffer then
        Exit;
    end
    else
      Exit;
  Result := True;
end;

{ our window, within what the peer allows: 0 when it said nothing }
function SendWindow(APeerLimit: Integer): Integer;
begin
  Result := WsSendWindowBits;
  if (APeerLimit > 0) and (APeerLimit < Result) then
    Result := APeerLimit;
end;

function WebSocketAnswerDeflate(const AOffers: string; out AAnswer: string; out ADeflate: TWebSocketDeflate): Boolean;
var
  Params: TWebSocketDeflateParams;
begin
  AAnswer := '';
  ADeflate := TWebSocketDeflate.Off;
  Result := False;
  for var Offer in WebSocketParseExtensions(AOffers) do
  begin
    if not WebSocketReadDeflate(Offer, True, Params) then
      Continue;
    if (Params.ServerWindowBits > 0) and (Params.ServerWindowBits < SmallestSendWindow) then
      Continue;

    AAnswer := DeflateName;
    if Params.ServerNoContext then
      AAnswer := AAnswer + '; ' + ParamServerNoContext;
    if Params.ClientNoContext then
      AAnswer := AAnswer + '; ' + ParamClientNoContext;
    if Params.ServerWindowBits > 0 then
      AAnswer := AAnswer + '; ' + ParamServerWindow + '=' + IntToStr(Params.ServerWindowBits);
    ADeflate := TWebSocketDeflate.Make(SendWindow(Params.ServerWindowBits), Params.ServerNoContext);
    Exit(True);
  end;
end;

function FindSame(const AName: string; const AList: TArray<string>): string;
begin
  for var Known in AList do
    if SameText(Trim(Known), AName) then
      Exit(Trim(Known));
  Result := '';
end;

function WebSocketChooseProtocol(const AOffered: string; const ASupported: TArray<string>): string;
begin
  Result := '';
  for var Part in AOffered.Split([',']) do
  begin
    var Offered := Trim(Part);
    if Offered <> '' then
      Result := FindSame(Offered, ASupported);
    if Result <> '' then
      Exit;
  end;
end;

{ the server's side }

function WebSocketCheckRequest(const AMethod, AVersion: string; const AFields: TWebSocketFields;
  const ARules: TWebSocketServerRules): TWebSocketRequestVerdict;
var
  Upgrade, Connection, Key, Version, Origin, Offered, Answer: string;
begin
  Result := Default(TWebSocketRequestVerdict);
  Result.Outcome := woNotUpgrade;
  Result.Deflate := TWebSocketDeflate.Off;

  JoinFields(AFields, 'Upgrade', Upgrade);
  JoinFields(AFields, 'Connection', Connection);
  { an Upgrade field in an HTTP/1.0 request is to be ignored: RFC 9110, 7.8 }
  if not HasListWord(Upgrade, 'websocket') or not HasListWord(Connection, 'Upgrade') or not SameText(AMethod, 'GET')
    or SameText(AVersion, 'HTTP/1.0') then
    Exit;

  Result.Outcome := woRefused;
  if (JoinFields(AFields, 'Sec-WebSocket-Key', Key) <> 1) or not WebSocketIsKey(Key) then
  begin
    Result.Status := 400;
    Result.Text := SWsBadKey;
    Exit;
  end;

  if (JoinFields(AFields, 'Sec-WebSocket-Version', Version) <> 1) or (Version <> '13') then
  begin
    Result.Status := 426;
    Result.Text := SWsBadVersion;
    Result.Fields := [TWebSocketField.Make('Sec-WebSocket-Version', '13')];
    Exit;
  end;

  JoinFields(AFields, 'Origin', Origin);
  if (Origin <> '') and (Length(ARules.Origins) > 0) and (FindSame(Origin, ARules.Origins) = '') then
  begin
    Result.Status := 403;
    Result.Text := Format(SWsBadOrigin, [Origin]);
    Exit;
  end;

  Result.Outcome := woAccepted;
  Result.Status := 101;
  Result.Fields := [TWebSocketField.Make('Upgrade', 'websocket'), TWebSocketField.Make('Connection', 'Upgrade'),
    TWebSocketField.Make('Sec-WebSocket-Accept', WebSocketAccept(Key))];

  JoinFields(AFields, 'Sec-WebSocket-Protocol', Offered);
  Result.Protocol := WebSocketChooseProtocol(Offered, ARules.Protocols);
  if Result.Protocol <> '' then
    Result.Fields := Result.Fields + [TWebSocketField.Make('Sec-WebSocket-Protocol', Result.Protocol)];

  JoinFields(AFields, 'Sec-WebSocket-Extensions', Offered);
  if ARules.Deflate and WebSocketAnswerDeflate(Offered, Answer, Result.Deflate) then
    Result.Fields := Result.Fields + [TWebSocketField.Make('Sec-WebSocket-Extensions', Answer)];
end;

{ the client's side }

function WebSocketRequestFields(const AKey: string; const AProtocols: TArray<string>;
  AOfferDeflate: Boolean): TWebSocketFields;
begin
  Result := [TWebSocketField.Make('Upgrade', 'websocket'), TWebSocketField.Make('Connection', 'Upgrade'),
    TWebSocketField.Make('Sec-WebSocket-Key', AKey), TWebSocketField.Make('Sec-WebSocket-Version', '13')];
  if Length(AProtocols) > 0 then
    Result := Result + [TWebSocketField.Make('Sec-WebSocket-Protocol', string.Join(', ', AProtocols))];
  if AOfferDeflate then
    Result := Result + [TWebSocketField.Make('Sec-WebSocket-Extensions', DeflateName + '; ' + ParamClientWindow)];
end;

function WebSocketCheckResponse(AStatus: Integer; const AFields: TWebSocketFields; const AKey: string;
  const AProtocols: TArray<string>; AOfferDeflate: Boolean): TWebSocketResponseVerdict;
var
  Upgrade, Connection, Accept, Protocol, Extensions: string;
  Params: TWebSocketDeflateParams;
begin
  Result := Default(TWebSocketResponseVerdict);
  Result.Error := TNetError.None;
  Result.Deflate := TWebSocketDeflate.Off;
  if AStatus <> 101 then
  begin
    Result.Error := TNetError.Make(nfProtocol, Format(SWsStatus, [AStatus]), AStatus);
    Exit;
  end;

  JoinFields(AFields, 'Upgrade', Upgrade);
  JoinFields(AFields, 'Connection', Connection);
  if not SameText(Upgrade, 'websocket') or not HasListWord(Connection, 'Upgrade') then
  begin
    Result.Error := TNetError.Make(nfProtocol, SWsNoUpgrade);
    Exit;
  end;

  JoinFields(AFields, 'Sec-WebSocket-Accept', Accept);
  if Accept <> WebSocketAccept(AKey) then
  begin
    Result.Error := TNetError.Make(nfProtocol, SWsBadAccept);
    Exit;
  end;

  JoinFields(AFields, 'Sec-WebSocket-Protocol', Protocol);
  if Protocol <> '' then
  begin
    var Chosen := FindSame(Protocol, AProtocols);
    if Chosen = '' then
    begin
      Result.Error := TNetError.Make(nfProtocol, Format(SWsBadProtocol, [Protocol]));
      Exit;
    end;
    Result.Protocol := Chosen;
  end;

  JoinFields(AFields, 'Sec-WebSocket-Extensions', Extensions);
  var Accepted := WebSocketParseExtensions(Extensions);
  if Length(Accepted) = 0 then
    Exit;
  { only what was offered may come back, and once: RFC 6455, 4.1 }
  if not AOfferDeflate or (Length(Accepted) <> 1) or not WebSocketReadDeflate(Accepted[0], False, Params)
    or ((Params.ClientWindowBits > 0) and (Params.ClientWindowBits < SmallestSendWindow)) then
  begin
    Result.Error := TNetError.Make(nfProtocol, Format(SWsBadExtension, [Extensions]));
    Exit;
  end;
  Result.Deflate := TWebSocketDeflate.Make(SendWindow(Params.ClientWindowBits), Params.ClientNoContext);
end;

end.
