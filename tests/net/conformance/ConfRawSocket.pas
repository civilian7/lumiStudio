unit ConfRawSocket;

{ Raw TCP for the conformance tests: a client that writes bytes and reads what comes back, and a server that
  accepts and answers with the bytes a test gives it. It calls ws2_32 (on Linux the C library) itself and uses nothing of the platform's
  network units - so it stays as it is when they are rewritten. Loopback (127.0.0.1) only. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

type
  TRawSocket = NativeUInt;

const
  RawInvalidSocket = TRawSocket(not NativeUInt(0));

type
  /// <summary>한 TCP 연결(클라이언트 쪽이든, 받아들인 쪽이든). 막는(blocking) 호출이다.</summary>
  TRawConnection = class
  strict private
    FSocket: TRawSocket;
    FBuffer: TBytes;
    FPeerEnded: Boolean;
    function Fill(ATimeoutMs: Integer): Boolean;
  public
    /// <summary>상대의 끝을 본 뒤에 닫을 때 RST 로 닫는다: 상대에 TIME_WAIT 가 남지 않아 PC 의 포트가 모자라지 않는다.
    /// 닫는 방식을 시험하지 않는 곳에서만 켠다.</summary>
    ResetsAfterEnd: Boolean;
    constructor Create(ASocket: TRawSocket);
    destructor Destroy; override;
    /// <summary>127.0.0.1 의 포트로 붙는다. 실패하면 예외.</summary>
    class function Dial(APort: Word): TRawConnection; static;
    /// <summary>바이트를 모두 보낸다. 보낸 수(끊기면 그보다 적다).</summary>
    function SendBytes(const ABytes: TBytes): Integer;
    /// <summary>글자를 Latin-1 바이트(글자 하나에 바이트 하나)로 보낸다.</summary>
    function SendText(const AText: string): Integer;
    /// <summary>글을 UTF-8 로 보낸다.</summary>
    function SendUtf8(const AText: string): Integer;
    /// <summary>ACount 바이트를 읽는다. 시한 안에 다 못 받으면 받은 만큼.</summary>
    function ReadBytes(ACount: Integer; ATimeoutMs: Integer = 5000): TBytes;
    /// <summary>AMark 가 나올 때까지(포함) 읽어 Latin-1 글로 돌려준다. 못 찾으면 받은 것 전부.</summary>
    function ReadUntil(const AMark: string; ATimeoutMs: Integer = 5000): string;
    /// <summary>상대가 닫을 때까지(또는 시한까지) 읽는다.</summary>
    function ReadToEnd(ATimeoutMs: Integer = 5000): TBytes;
    /// <summary>시한 안에 상대가 연결을 닫는가(그 전에 오는 바이트는 버린다).</summary>
    function ClosedWithin(ATimeoutMs: Integer): Boolean;
    /// <summary>시한 동안 아무 바이트도 오지 않고 닫히지도 않는가.</summary>
    function SilentFor(ATimeoutMs: Integer): Boolean;
    /// <summary>보내는 쪽만 닫는다(FIN).</summary>
    procedure ShutdownSend;
    /// <summary>연결을 닫는다(읽지 않은 것이 있어도).</summary>
    procedure Close;
    /// <summary>RST 로 끊는다: 포트가 TIME_WAIT 에 남지 않는다. 수천 개를 여닫는 시험이 쓴다.</summary>
    procedure Cut;
  end;

  /// <summary>HTTP 응답 하나를 원시 연결에서 읽어 나눈 것.</summary>
  TRawResponse = record
    /// <summary>상태 줄(끝의 CRLF 제외).</summary>
    StatusLine: string;
    StatusCode: Integer;
    /// <summary>헤더 블록 원문(상태 줄 다음부터 빈 줄 앞까지), Latin-1.</summary>
    HeaderText: string;
    /// <summary>본문(chunked 는 푼 것, 압축은 풀지 않은 것).</summary>
    Body: TBytes;
    /// <summary>응답을 끝까지 읽었는가(시한·끊김 없이).</summary>
    Complete: Boolean;
    function Header(const AName: string): string;
    function HeaderCount(const AName: string): Integer;
    function HasHeader(const AName: string): Boolean;
    function BodyText: string;
  end;

  /// <summary>127.0.0.1 의 빈 포트에서 듣는 원시 서버. 받아들이는 것은 시험이 직접 부른다.</summary>
  TRawListener = class
  strict private
    FSocket: TRawSocket;
    FPort: Word;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>연결 하나를 받아들인다. 시한 안에 없으면 nil.</summary>
    function Accept(ATimeoutMs: Integer = 5000): TRawConnection;
    property Port: Word read FPort;
  end;

/// <summary>응답 하나를 읽는다. AHeadRequest 면 본문을 기다리지 않는다.</summary>
function ReadRawResponse(AConnection: TRawConnection; AHeadRequest: Boolean = False;
  ATimeoutMs: Integer = 5000): TRawResponse;

/// <summary>요청 하나(요청 줄·헤더·Content-Length 본문)를 원시 서버 쪽에서 읽는다. 머리(빈 줄까지)와 본문.</summary>
function ReadRawRequest(AConnection: TRawConnection; out AHead: string; out ABody: TBytes;
  ATimeoutMs: Integer = 5000): Boolean;

/// <summary>머리 글에서 헤더 값 하나(이름은 대소문자 무시). 없으면 빈 글.</summary>
function RawHeaderValue(const AHeadText, AName: string): string;

function Latin1Bytes(const AText: string): TBytes;
function Latin1Text(const ABytes: TBytes): string;
function Utf8Text(const ABytes: TBytes): string;

implementation

type
  TRawSockAddrIn = packed record
    Family: Word;
    Port: Word;
    Addr: Cardinal;
    Zero: array[0..7] of Byte;
  end;

  TRawFdSet = record
    Count: Cardinal;
    Sockets: array[0..63] of TRawSocket;
  end;

  TRawTimeVal = record
    Seconds: Integer;
    Micro: Integer;
  end;

  TRawWsaData = array[0..511] of Byte;

{$IFDEF MSWINDOWS}
function WsaStartup(AVersion: Word; var AData: TRawWsaData): Integer; stdcall; external 'ws2_32.dll' name 'WSAStartup';
function WsSocket(AFamily, AKind, AProtocol: Integer): TRawSocket; stdcall; external 'ws2_32.dll' name 'socket';
function WsBind(ASocket: TRawSocket; var AAddr: TRawSockAddrIn; ALen: Integer): Integer; stdcall; external 'ws2_32.dll' name 'bind';
function WsListen(ASocket: TRawSocket; ABacklog: Integer): Integer; stdcall; external 'ws2_32.dll' name 'listen';
function WsAccept(ASocket: TRawSocket; AAddr: Pointer; ALen: Pointer): TRawSocket; stdcall; external 'ws2_32.dll' name 'accept';
function WsConnect(ASocket: TRawSocket; var AAddr: TRawSockAddrIn; ALen: Integer): Integer; stdcall; external 'ws2_32.dll' name 'connect';
function WsSend(ASocket: TRawSocket; ABuf: Pointer; ALen, AFlags: Integer): Integer; stdcall; external 'ws2_32.dll' name 'send';
function WsRecv(ASocket: TRawSocket; ABuf: Pointer; ALen, AFlags: Integer): Integer; stdcall; external 'ws2_32.dll' name 'recv';
function WsSelect(ACount: Integer; ARead, AWrite, AExcept: Pointer; ATimeout: Pointer): Integer; stdcall; external 'ws2_32.dll' name 'select';
function WsShutdown(ASocket: TRawSocket; AHow: Integer): Integer; stdcall; external 'ws2_32.dll' name 'shutdown';
function WsSetOption(ASocket: TRawSocket; ALevel, AName: Integer; AValue: Pointer; ASize: Integer): Integer; stdcall; external 'ws2_32.dll' name 'setsockopt';
function WsCloseSocket(ASocket: TRawSocket): Integer; stdcall; external 'ws2_32.dll' name 'closesocket';
function WsGetSockName(ASocket: TRawSocket; var AAddr: TRawSockAddrIn; var ALen: Integer): Integer; stdcall; external 'ws2_32.dll' name 'getsockname';
function WsHtons(AValue: Word): Word; stdcall; external 'ws2_32.dll' name 'htons';
function WsNtohs(AValue: Word): Word; stdcall; external 'ws2_32.dll' name 'ntohs';
{$ELSE}
{$I ConfRawSocket.Linux.inc}
{$ENDIF}

const
  FamilyInet = 2;
  KindStream = 1;
  ProtocolTcp = 6;
  LoopbackAddr = $0100007F;   { 127.0.0.1 in network byte order }

{$IFDEF MSWINDOWS}
function Readable(ASocket: TRawSocket; ATimeoutMs: Integer): Boolean;
var
  ReadSet: TRawFdSet;
  Wait: TRawTimeVal;
begin
  ReadSet.Count := 1;
  ReadSet.Sockets[0] := ASocket;
  Wait.Seconds := ATimeoutMs div 1000;
  Wait.Micro := (ATimeoutMs mod 1000) * 1000;
  Result := WsSelect(0, @ReadSet, nil, nil, @Wait) = 1;
end;
{$ENDIF}

function Latin1Bytes(const AText: string): TBytes;
begin
  SetLength(Result, Length(AText));
  for var I := 1 to Length(AText) do
    Result[I - 1] := Byte(Ord(AText[I]));
end;

function Latin1Text(const ABytes: TBytes): string;
begin
  SetLength(Result, Length(ABytes));
  for var I := 0 to High(ABytes) do
    Result[I + 1] := Char(ABytes[I]);
end;

function Utf8Text(const ABytes: TBytes): string;
begin
  Result := TEncoding.UTF8.GetString(ABytes);
end;

function RawHeaderValue(const AHeadText, AName: string): string;
begin
  Result := '';
  var Lines := AHeadText.Split([#13#10]);
  for var Line in Lines do
  begin
    var Colon := Pos(':', Line);
    if (Colon > 1) and SameText(Trim(Copy(Line, 1, Colon - 1)), AName) then
      Exit(Trim(Copy(Line, Colon + 1, MaxInt)));
  end;
end;

{ TRawConnection }

constructor TRawConnection.Create(ASocket: TRawSocket);
begin
  inherited Create;
  FSocket := ASocket;
end;

destructor TRawConnection.Destroy;
begin
  Close;
  inherited;
end;

class function TRawConnection.Dial(APort: Word): TRawConnection;
var
  Address: TRawSockAddrIn;
begin
  var Socket := WsSocket(FamilyInet, KindStream, ProtocolTcp);
  if Socket = RawInvalidSocket then
    raise Exception.Create('raw socket: socket() failed');

  FillChar(Address, SizeOf(Address), 0);
  Address.Family := FamilyInet;
  Address.Port := WsHtons(APort);
  Address.Addr := LoopbackAddr;
  if WsConnect(Socket, Address, SizeOf(Address)) <> 0 then
  begin
    WsCloseSocket(Socket);
    raise Exception.CreateFmt('raw socket: connect to 127.0.0.1:%d failed', [APort]);
  end;

  Result := TRawConnection.Create(Socket);
end;

function TRawConnection.SendBytes(const ABytes: TBytes): Integer;
begin
  Result := 0;
  while Result < Length(ABytes) do
  begin
    var Sent := WsSend(FSocket, @ABytes[Result], Length(ABytes) - Result, 0);
    if Sent <= 0 then
      Exit;

    Inc(Result, Sent);
  end;
end;

function TRawConnection.SendText(const AText: string): Integer;
begin
  Result := SendBytes(Latin1Bytes(AText));
end;

function TRawConnection.SendUtf8(const AText: string): Integer;
begin
  Result := SendBytes(TEncoding.UTF8.GetBytes(AText));
end;

{ more bytes into the buffer; False when the time is over or the peer has closed }
function TRawConnection.Fill(ATimeoutMs: Integer): Boolean;
var
  Piece: array[0..16383] of Byte;
begin
  if (FSocket = RawInvalidSocket) or not Readable(FSocket, ATimeoutMs) then
    Exit(False);

  var Count := WsRecv(FSocket, @Piece[0], SizeOf(Piece), 0);
  if Count <= 0 then
  begin
    FPeerEnded := Count = 0;
    Exit(False);
  end;

  var Old := Length(FBuffer);
  SetLength(FBuffer, Old + Count);
  Move(Piece[0], FBuffer[Old], Count);
  Result := True;
end;

function TRawConnection.ReadBytes(ACount: Integer; ATimeoutMs: Integer): TBytes;
begin
  var Deadline := GetTickCount64 + UInt64(ATimeoutMs);
  while Length(FBuffer) < ACount do
  begin
    var Now := GetTickCount64;
    if (Now >= Deadline) or not Fill(Integer(Deadline - Now)) then
      Break;
  end;

  var Take := ACount;
  if Take > Length(FBuffer) then
    Take := Length(FBuffer);

  Result := Copy(FBuffer, 0, Take);
  FBuffer := Copy(FBuffer, Take, MaxInt);
end;

function TRawConnection.ReadUntil(const AMark: string; ATimeoutMs: Integer): string;
begin
  var Deadline := GetTickCount64 + UInt64(ATimeoutMs);
  while True do
  begin
    var Text := Latin1Text(FBuffer);
    var Found := Pos(AMark, Text);
    if Found > 0 then
    begin
      var Take := Found + Length(AMark) - 1;
      Result := Copy(Text, 1, Take);
      FBuffer := Copy(FBuffer, Take, MaxInt);
      Exit;
    end;

    var Now := GetTickCount64;
    if (Now >= Deadline) or not Fill(Integer(Deadline - Now)) then
    begin
      Result := Text;
      FBuffer := nil;
      Exit;
    end;
  end;
end;

function TRawConnection.ReadToEnd(ATimeoutMs: Integer): TBytes;
begin
  var Deadline := GetTickCount64 + UInt64(ATimeoutMs);
  while True do
  begin
    var Now := GetTickCount64;
    if (Now >= Deadline) or not Fill(Integer(Deadline - Now)) then
      Break;
  end;

  Result := FBuffer;
  FBuffer := nil;
end;

function TRawConnection.ClosedWithin(ATimeoutMs: Integer): Boolean;
var
  Piece: array[0..4095] of Byte;
begin
  Result := False;
  var Deadline := GetTickCount64 + UInt64(ATimeoutMs);
  while FSocket <> RawInvalidSocket do
  begin
    var Now := GetTickCount64;
    if Now >= Deadline then
      Exit;

    if not Readable(FSocket, Integer(Deadline - Now)) then
      Exit;

    var Count := WsRecv(FSocket, @Piece[0], SizeOf(Piece), 0);
    if Count <= 0 then
    begin
      FPeerEnded := Count = 0;
      Exit(True);
    end;
  end;
end;

function TRawConnection.SilentFor(ATimeoutMs: Integer): Boolean;
begin
  Result := (Length(FBuffer) = 0) and not Readable(FSocket, ATimeoutMs);
end;

procedure TRawConnection.ShutdownSend;
begin
  if FSocket <> RawInvalidSocket then
    WsShutdown(FSocket, 1);
end;

procedure TRawConnection.Cut;
var
  Linger: array[0..1] of {$IFDEF MSWINDOWS}Word{$ELSE}Integer{$ENDIF};
begin
  { on, 0 seconds; SOL_SOCKET, SO_LINGER }
  Linger[0] := 1;
  Linger[1] := 0;
  if FSocket <> RawInvalidSocket then
    WsSetOption(FSocket, {$IFDEF MSWINDOWS}$FFFF, $80{$ELSE}1, 13{$ENDIF}, @Linger, SizeOf(Linger));
  Close;
end;

procedure TRawConnection.Close;
begin
  if FSocket <> RawInvalidSocket then
  begin
    if ResetsAfterEnd and FPeerEnded then
    begin
      FPeerEnded := False;
      Cut;
      Exit;
    end;
    WsCloseSocket(FSocket);
    FSocket := RawInvalidSocket;
  end;
end;

{ TRawResponse }

function TRawResponse.Header(const AName: string): string;
begin
  Result := RawHeaderValue(HeaderText, AName);
end;

function TRawResponse.HeaderCount(const AName: string): Integer;
begin
  Result := 0;
  for var Line in HeaderText.Split([#13#10]) do
  begin
    var Colon := Pos(':', Line);
    if (Colon > 1) and SameText(Trim(Copy(Line, 1, Colon - 1)), AName) then
      Inc(Result);
  end;
end;

function TRawResponse.HasHeader(const AName: string): Boolean;
begin
  Result := HeaderCount(AName) > 0;
end;

function TRawResponse.BodyText: string;
begin
  Result := Utf8Text(Body);
end;

{ TRawListener }

constructor TRawListener.Create;
var
  Address: TRawSockAddrIn;
begin
  inherited Create;
  FSocket := WsSocket(FamilyInet, KindStream, ProtocolTcp);
  if FSocket = RawInvalidSocket then
    raise Exception.Create('raw listener: socket() failed');

  FillChar(Address, SizeOf(Address), 0);
  Address.Family := FamilyInet;
  Address.Addr := LoopbackAddr;
  if (WsBind(FSocket, Address, SizeOf(Address)) <> 0) or (WsListen(FSocket, 16) <> 0) then
    raise Exception.Create('raw listener: bind or listen failed');

  var Size: Integer := SizeOf(Address);
  WsGetSockName(FSocket, Address, Size);
  FPort := WsNtohs(Address.Port);
end;

destructor TRawListener.Destroy;
begin
  if FSocket <> RawInvalidSocket then
    WsCloseSocket(FSocket);
  inherited;
end;

function TRawListener.Accept(ATimeoutMs: Integer): TRawConnection;
begin
  Result := nil;
  if not Readable(FSocket, ATimeoutMs) then
    Exit;

  var Socket := WsAccept(FSocket, nil, nil);
  if Socket <> RawInvalidSocket then
    Result := TRawConnection.Create(Socket);
end;

function ReadRawResponse(AConnection: TRawConnection; AHeadRequest: Boolean; ATimeoutMs: Integer): TRawResponse;
begin
  Result := Default(TRawResponse);
  var Head := AConnection.ReadUntil(#13#10#13#10, ATimeoutMs);
  if not Head.EndsWith(#13#10#13#10) then
    Exit;

  var LineEnd := Pos(#13#10, Head);
  Result.StatusLine := Copy(Head, 1, LineEnd - 1);
  Result.HeaderText := Copy(Head, LineEnd + 2, Length(Head) - LineEnd - 5);
  var Parts := Result.StatusLine.Split([' ']);
  if Length(Parts) >= 2 then
    Result.StatusCode := StrToIntDef(Parts[1], 0);

  var NoBody := AHeadRequest or (Result.StatusCode = 204) or (Result.StatusCode = 304)
    or ((Result.StatusCode >= 100) and (Result.StatusCode < 200));
  if NoBody then
  begin
    Result.Complete := True;
    Exit;
  end;

  if SameText(Result.Header('Transfer-Encoding'), 'chunked') then
  begin
    while True do
    begin
      var SizeLine := AConnection.ReadUntil(#13#10, ATimeoutMs);
      if not SizeLine.EndsWith(#13#10) then
        Exit;

      var SizeText := Trim(SizeLine);
      var Semi := Pos(';', SizeText);
      if Semi > 0 then
        SizeText := Copy(SizeText, 1, Semi - 1);

      var Size := StrToIntDef('$' + SizeText, -1);
      if Size < 0 then
        Exit;

      if Size = 0 then
      begin
        { trailers, then the empty line }
        while True do
        begin
          var Trailer := AConnection.ReadUntil(#13#10, ATimeoutMs);
          if not Trailer.EndsWith(#13#10) then
            Exit;

          if Trailer = #13#10 then
            Break;
        end;
        Result.Complete := True;
        Exit;
      end;

      var Piece := AConnection.ReadBytes(Size, ATimeoutMs);
      var Old := Length(Result.Body);
      SetLength(Result.Body, Old + Length(Piece));
      if Length(Piece) > 0 then
        Move(Piece[0], Result.Body[Old], Length(Piece));

      if (Length(Piece) < Size) or (Length(AConnection.ReadBytes(2, ATimeoutMs)) < 2) then
        Exit;
    end;
  end;

  var LengthText := Result.Header('Content-Length');
  if LengthText <> '' then
  begin
    var Size := StrToIntDef(LengthText, 0);
    Result.Body := AConnection.ReadBytes(Size, ATimeoutMs);
    Result.Complete := Length(Result.Body) = Size;
    Exit;
  end;

  { neither: the body is all there is until the peer closes }
  Result.Body := AConnection.ReadToEnd(ATimeoutMs);
  Result.Complete := True;
end;

function ReadRawRequest(AConnection: TRawConnection; out AHead: string; out ABody: TBytes;
  ATimeoutMs: Integer): Boolean;
begin
  ABody := nil;
  AHead := AConnection.ReadUntil(#13#10#13#10, ATimeoutMs);
  if not AHead.EndsWith(#13#10#13#10) then
    Exit(False);

  var Size := StrToIntDef(RawHeaderValue(AHead, 'Content-Length'), 0);
  if Size > 0 then
  begin
    ABody := AConnection.ReadBytes(Size, ATimeoutMs);
    Exit(Length(ABody) = Size);
  end;

  Result := True;
end;

{$IFDEF MSWINDOWS}
var
  StartupData: TRawWsaData;

initialization
  WsaStartup($0202, StartupData);
{$ENDIF}

end.
