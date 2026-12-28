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
  /// <summary>헤더 한 줄.</summary>
  TWebSocketField = record
    Name: string;
    Value: string;
    class function Make(const AName, AValue: string): TWebSocketField; static;
  end;

  TWebSocketFields = TArray<TWebSocketField>;

  /// <summary>확장의 매개변수. 값이 없을 수 있다.</summary>
  TWebSocketExtensionParam = record
    Name: string;
    Value: string;
    HasValue: Boolean;
  end;

  /// <summary>Sec-WebSocket-Extensions 의 항목 하나. 문법이 틀린 항목은 IsValid 가 거짓이다.</summary>
  TWebSocketExtension = record
    Name: string;
    Params: TArray<TWebSocketExtensionParam>;
    IsValid: Boolean;
  end;

  /// <summary>permessage-deflate 의 매개변수(RFC 7692 7.1). 창이 0 이면 적히지 않은 것이다.</summary>
  TWebSocketDeflateParams = record
    ServerNoContext: Boolean;
    ClientNoContext: Boolean;
    ServerWindowBits: Integer;
    ClientWindowBits: Integer;
    /// <summary>client_max_window_bits 가 적혔는가. 제안에서는 값 없이도 적는다.</summary>
    HasClientWindow: Boolean;
  end;

  /// <summary>서버가 업그레이드 요청을 볼 때의 설정.</summary>
  TWebSocketServerRules = record
    /// <summary>받을 Origin. 비어 있으면 모두 받는다.</summary>
    Origins: TArray<string>;
    /// <summary>지원하는 하위 프로토콜.</summary>
    Protocols: TArray<string>;
    /// <summary>permessage-deflate 를 받아들이는가.</summary>
    Deflate: Boolean;
  end;

  /// <summary>업그레이드 요청의 판정. woNotUpgrade: 보통의 HTTP 요청이다.</summary>
  TWebSocketOutcome = (woNotUpgrade, woRefused, woAccepted);

  /// <summary>업그레이드 요청을 본 결과.</summary>
  TWebSocketRequestVerdict = record
    Outcome: TWebSocketOutcome;
    /// <summary>답할 상태 코드: 101, 400, 403, 426. 보통의 요청이면 0.</summary>
    Status: Integer;
    /// <summary>답에 실을 헤더.</summary>
    Fields: TWebSocketFields;
    /// <summary>고른 하위 프로토콜. 없으면 빈 글.</summary>
    Protocol: string;
    /// <summary>이 연결의 압축.</summary>
    Deflate: TWebSocketDeflate;
    /// <summary>거절한 까닭.</summary>
    Text: string;
  end;

  /// <summary>서버의 응답을 본 결과.</summary>
  TWebSocketResponseVerdict = record
    Error: TNetError;
    Protocol: string;
    Deflate: TWebSocketDeflate;
  end;

const
  /// <summary>우리가 압축할 때 쓰는 창의 상한. 연결마다 드는 메모리를 줄인다.</summary>
  WsSendWindowBits = 13;

/// <summary>요청에 실을 새 키: 난수 16바이트의 Base64.</summary>
function WebSocketNewKey: string;

/// <summary>Sec-WebSocket-Key 의 꼴인가: 16바이트의 Base64, 24자.</summary>
function WebSocketIsKey(const AText: string): Boolean;

/// <summary>키에 대한 수락 값(RFC 6455 4.2.2).</summary>
function WebSocketAccept(const AKey: string): string;

/// <summary>Sec-WebSocket-Extensions 의 값을 항목으로 나눈다.</summary>
function WebSocketParseExtensions(const AValue: string): TArray<TWebSocketExtension>;

/// <summary>permessage-deflate 항목의 매개변수를 읽는다. AIsOffer 는 클라이언트의 제안인가. 모르는 것, 겹친 것, 범위 밖의 값이 있으면
///   거짓이다.</summary>
function WebSocketReadDeflate(const AExtension: TWebSocketExtension; AIsOffer: Boolean;
  out AParams: TWebSocketDeflateParams): Boolean;

/// <summary>서버: 제안 가운데 받을 수 있는 첫 항목을 고른다. AAnswer 는 응답에 실을 값이다. 없으면 거짓.</summary>
function WebSocketAnswerDeflate(const AOffers: string; out AAnswer: string; out ADeflate: TWebSocketDeflate): Boolean;

/// <summary>서버: 클라이언트가 적은 차례로 보아 지원하는 첫 하위 프로토콜을 고른다. 철자는 서버의 것이다. 없으면 빈 글.</summary>
function WebSocketChooseProtocol(const AOffered: string; const ASupported: TArray<string>): string;

/// <summary>서버: 요청을 보고 답을 정한다. AVersion 은 'HTTP/1.1' 같은 판이다. 앱의 검사 훅은 woAccepted 뒤에 부르면 된다.</summary>
function WebSocketCheckRequest(const AMethod, AVersion: string; const AFields: TWebSocketFields;
  const ARules: TWebSocketServerRules): TWebSocketRequestVerdict;

/// <summary>클라이언트: 요청에 실을 헤더.</summary>
function WebSocketRequestFields(const AKey: string; const AProtocols: TArray<string>;
  AOfferDeflate: Boolean): TWebSocketFields;

/// <summary>클라이언트: 응답을 본다. AProtocols 와 AOfferDeflate 는 요청 때 준 그대로다. Error 가 실패의 까닭이다.</summary>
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
