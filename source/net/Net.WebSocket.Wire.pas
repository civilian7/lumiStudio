unit Net.WebSocket.Wire;

{ WebSocket frames (RFC 6455) and permessage-deflate (RFC 7692) as pure code: bytes in and events out, messages in and
  bytes out. Knows no socket and no clock. The reader and the writer share nothing, so the two directions of a
  connection may run on different threads. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.ZLib,
  Net.Types;
{$ENDREGION}

const
  { RFC 6455, 5.2 }
  WsOpContinuation = 0;
  WsOpText = 1;
  WsOpBinary = 2;
  WsOpClose = 8;
  WsOpPing = 9;
  WsOpPong = 10;

  { RFC 6455, 7.4.1 }
  WsCloseNormal = 1000;
  WsCloseGoingAway = 1001;
  WsCloseProtocolError = 1002;
  WsCloseNoCode = 1005;
  WsCloseAbnormal = 1006;
  WsCloseBadData = 1007;
  WsClosePolicy = 1008;
  WsCloseTooBig = 1009;
  WsCloseInternalError = 1011;

  WsMaxControlBytes = 125;
  WsMaxReasonBytes = 123;
  WsMaxHeaderBytes = 14;

  WsDefaultMessageLimit = 16 * 1024 * 1024;
  WsDefaultFragmentBytes = 64 * 1024;

type
  /// <summary>Which side of the connection. Only the masking direction differs: every frame the client sends is masked.</summary>
  TWebSocketRole = (wrServer, wrClient);

  /// <summary>Kind of message.</summary>
  TWebSocketMessageKind = (wmText, wmBinary);

  /// <summary>Kind of event. The last two are raised only by the session (Net.WebSocket.Session).</summary>
  TWebSocketEventKind = (
    /// <summary>One text message. Data is UTF-8 (already checked).</summary>
    wekText,
    /// <summary>One binary message.</summary>
    wekBinary,
    /// <summary>A piece of a text message (when receiving in pieces is on). It may be cut in the middle of a character.</summary>
    wekTextPiece,
    /// <summary>A piece of a binary message.</summary>
    wekBinaryPiece,
    wekPing,
    wekPong,
    /// <summary>The peer's close frame. Code is the received code (1005 if none, 1002 for an illegal close), Text the reason,
/// Data the body as is.</summary>
    wekClose,
    /// <summary>A failure. Once per connection. Code is the close code to send; if 1006, disconnect without sending.</summary>
    wekFailure,
    /// <summary>A send that was taken could not go out. Tag is that send.</summary>
    wekSendFailed,
    /// <summary>The connection ended. Code is the close code the peer gave, 1006 if there was no close frame.</summary>
    wekEnded);

  /// <summary>One event. It is a value, so it may be passed to another thread. Data is not modified (a pong shares the
/// ping's body).</summary>
  TWebSocketEvent = record
    Kind: TWebSocketEventKind;
    /// <summary>Piece: whether it is the last piece of the message. End: whether close frames were exchanged.</summary>
    Completed: Boolean;
    Failure: TNetFailure;
    Code: Word;
    Tag: UInt64;
    Data: TBytes;
    Text: string;
  end;

  /// <summary>List of events. The caller keeps it, empties it and reuses it.</summary>
  TWebSocketEvents = record
    Items: TArray<TWebSocketEvent>;
    Count: Integer;
    class operator Initialize(out ATarget: TWebSocketEvents);
    procedure Clear;
    procedure Add(const AEvent: TWebSocketEvent);
    procedure AddData(AKind: TWebSocketEventKind; const AData: TBytes; ACompleted: Boolean = True);
    procedure AddFailure(AFailure: TNetFailure; ACode: Word; const AText: string);
  end;

  /// <summary>One chunk of bytes to send: Count bytes of Data from First. Data may be an array the sender gave, so do not
/// modify it.</summary>
  TWebSocketSlice = record
    Data: TBytes;
    First: NativeInt;
    Count: NativeInt;
    /// <summary>Plain bytes given by the user to subtract from the backlog once this chunk has gone out.</summary>
    Credit: NativeInt;
    /// <summary>A send that succeeds once this chunk has gone out. 0 is none.</summary>
    Tag: UInt64;
  end;

  /// <summary>List of chunks to send. Send them in order.</summary>
  TWebSocketOutput = record
    Items: TArray<TWebSocketSlice>;
    Count: Integer;
    /// <summary>Sum of the bytes of all chunks.</summary>
    Total: Int64;
    class operator Initialize(out ATarget: TWebSocketOutput);
    procedure Clear;
    procedure Add(const AData: TBytes; AFirst, ACount: NativeInt);
    /// <summary>The chunks joined into one. For tests or small outputs.</summary>
    function Join: TBytes;
  end;

  /// <summary>The permessage-deflate agreed on one connection.</summary>
  TWebSocketDeflate = record
    Enabled: Boolean;
    /// <summary>Window when we compress (9 to 15 bits).</summary>
    SendWindowBits: Integer;
    /// <summary>Whether we empty the compression context for every message.</summary>
    SendNoContext: Boolean;
    class function Off: TWebSocketDeflate; static;
    class function Make(ASendWindowBits: Integer; ASendNoContext: Boolean): TWebSocketDeflate; static;
  end;

  /// <summary>Settings of reading.</summary>
  TWebSocketReadOptions = record
    Role: TWebSocketRole;
    /// <summary>Whether compression was negotiated. The decompression window is always 15 bits and the context always carries
/// over, so the peer's settings are not needed.</summary>
    Deflate: Boolean;
    /// <summary>Limit of one frame. If 0, only the message limit is looked at.</summary>
    MaxFrameBytes: Int64;
    /// <summary>Limit of a message. Applied separately to the sum of received bytes and to the decompressed result. 0 is off.</summary>
    MaxMessageBytes: Int64;
    /// <summary>Gives pieces as they arrive without collecting the message.</summary>
    GivePieces: Boolean;
    /// <summary>Checks the UTF-8 of text.</summary>
    CheckUtf8: Boolean;
    class function Defaults(ARole: TWebSocketRole): TWebSocketReadOptions; static;
  end;

  /// <summary>UTF-8 check of bytes arriving cut (RFC 3629 section 4). Continues even if cut in the middle of a character.</summary>
  TUtf8Checker = record
  strict private
    FMissing: Integer;
    FLow: Byte;
    FHigh: Byte;
  public
    procedure Reset;
    /// <summary>Looks at the following bytes. False if there is a wrong byte.</summary>
    function Accept(AData: PByte; ACount: NativeInt): Boolean;
    /// <summary>Whether it is not in the middle of a character.</summary>
    function AtBoundary: Boolean;
  end;

  /// <summary>Frame reading. Bytes cut anywhere give the same events. There is no lock, so only one thread uses it at a
/// time.</summary>
  TWebSocketReader = class
  strict private type
    TPhase = (rpHeader, rpData, rpControl, rpEnded);
  strict private
    FOptions: TWebSocketReadOptions;
    FPhase: TPhase;
    { the header under way }
    FHeader: array[0..WsMaxHeaderBytes - 1] of Byte;
    FHeaderCount: Integer;
    FHeaderNeed: Integer;
    { the frame under way }
    FOpcode: Byte;
    FFin: Boolean;
    FMaskKey: Cardinal;
    FMaskOffset: Integer;
    FRemaining: Int64;
    FControl: TBytes;
    FControlUsed: Integer;
    { the message under way: it stays while control frames pass }
    FMessageOpen: Boolean;
    FIsText: Boolean;
    FCompressed: Boolean;
    FData: TBytes;
    FUsed: NativeInt;
    FWireBytes: Int64;
    FPlainBytes: Int64;
    FUtf8: TUtf8Checker;
    FSerial: Cardinal;
    { inflating }
    FInflater: PZStreamRec;
    FInflaterFresh: Boolean;
    procedure Fail(AFailure: TNetFailure; ACode: Word; const AText: string; var AEvents: TWebSocketEvents);
    function JudgeStart(var AEvents: TWebSocketEvents): Boolean;
    function JudgeLength(var AEvents: TWebSocketEvents): Boolean;
    procedure FinishFrame(var AEvents: TWebSocketEvents);
    procedure FinishControl(var AEvents: TWebSocketEvents);
    procedure FinishMessage(var AEvents: TWebSocketEvents);
    procedure Reserve(AMore: NativeInt; AFrameRest: Int64);
    function CheckText(AData: PByte; ACount: NativeInt; var AEvents: TWebSocketEvents): Boolean;
    procedure TakeData(ASource: PByte; ACount: NativeInt; var AEvents: TWebSocketEvents);
    function Inflate(ASource: PByte; ACount: NativeInt; var AEvents: TWebSocketEvents): Boolean;
    function FinishInflate(var AEvents: TWebSocketEvents): Boolean;
    procedure GivePiece(ACompleted: Boolean; var AEvents: TWebSocketEvents);
    procedure ReleaseInflater;
  public
    constructor Create(const AOptions: TWebSocketReadOptions);
    destructor Destroy; override;
    /// <summary>Puts in received bytes. Uses them all and appends the resulting events to the list. Bytes after a failure or a
/// close frame are discarded.</summary>
    procedure Feed(ASource: PByte; ACount: NativeInt; var AEvents: TWebSocketEvents); overload;
    /// <summary>Puts in received bytes.</summary>
    procedure Feed(const ABytes: TBytes; var AEvents: TWebSocketEvents); overload;
    /// <summary>Reads no more. Releases what was being gathered and discards bytes that come later.</summary>
    procedure Stop;
    /// <summary>Whether it failed, received a close frame, or stopped.</summary>
    function Ended: Boolean;
    /// <summary>Whether a fragmented message is unfinished.</summary>
    function Assembling: Boolean;
    /// <summary>Number of the fragmented message. Goes up each time a new message starts.</summary>
    property AssemblySerial: Cardinal read FSerial;
    /// <summary>Memory held by the message being gathered.</summary>
    function BufferedCapacity: NativeInt;
  end;

  /// <summary>Frame writing. Holds the mask and compression context. There is no lock, so only one thread uses it at a time.</summary>
  TWebSocketWriter = class
  strict private const
    KeysPerFill = 64;
  strict private
    FRole: TWebSocketRole;
    FDeflate: TWebSocketDeflate;
    FFragmentBytes: NativeInt;
    FKeys: array[0..KeysPerFill - 1] of Cardinal;
    FKeysLeft: Integer;
    FDeflater: PZStreamRec;
    FPacked: TBytes;
    FPackedUsed: NativeInt;
    function NextKey: Cardinal;
    procedure Pack(ASource: PByte; ACount: NativeInt; AFlush: Boolean);
    procedure ReleaseDeflater;
  public
    /// <summary>Messages larger than AFragmentBytes are split into frames of that size. If 0, not split.</summary>
    constructor Create(ARole: TWebSocketRole; const ADeflate: TWebSocketDeflate;
      AFragmentBytes: NativeInt = WsDefaultFragmentBytes);
    destructor Destroy; override;
    /// <summary>One frame. A large body on the server side is not copied but given out as a chunk of AData.</summary>
    procedure WriteFrame(AOpcode: Byte; AFin, ACompressed: Boolean; const AData: TBytes; AFirst, ACount: NativeInt;
      var AOutput: TWebSocketOutput);
    /// <summary>Writes one frame of AData from AOffset and moves AOffset. AStarted is False for the first frame of a message
    ///   (True after writing). AIsLast is whether AData is the end of the message. Returns True if all of AData was
    ///   written. ACompress is not changed within a message, and a compressed message must consist of one AData.</summary>
    function WriteNext(AKind: TWebSocketMessageKind; const AData: TBytes; var AOffset: NativeInt; var AStarted: Boolean;
      AIsLast, ACompress: Boolean; var AOutput: TWebSocketOutput): Boolean;
    /// <summary>Writes a whole message. Compresses it if compression was negotiated.</summary>
    procedure WriteMessage(AKind: TWebSocketMessageKind; const AData: TBytes; var AOutput: TWebSocketOutput);
    /// <summary>One control frame. The body is up to 125 bytes.</summary>
    procedure WriteControl(AOpcode: Byte; const AData: TBytes; var AOutput: TWebSocketOutput);
    property Deflate: TWebSocketDeflate read FDeflate;
  end;

/// <summary>Masks or unmasks a body with the key (RFC 6455 5.3). AOffset is the position in the frame body. ASource and
///   ATarget may be the same. The key is a value holding the four bytes on the wire as they lie in memory.</summary>
procedure WebSocketMask(ASource, ATarget: PByte; ACount: NativeInt; AKey: Cardinal; AOffset: Int64 = 0);

/// <summary>Writes a frame head into ATarget (14 bytes or more) and returns its length. The length is written in the
/// shortest form.</summary>
function WebSocketWriteHeader(ATarget: PByte; AOpcode: Byte; AFin, ACompressed, AMasked: Boolean; AKey: Cardinal;
  ALength: Int64): Integer;

/// <summary>Builds one frame with the given key. For tests and diagnostics.</summary>
function WebSocketBuildFrame(AOpcode: Byte; AFin, ACompressed, AMasked: Boolean; AKey: Cardinal;
  const APayload: TBytes): TBytes;

/// <summary>Whether it is a close code that may go on the wire: 1000 to 1003, 1007 to 1014, 3000 to 4999.</summary>
function WebSocketIsCloseCode(ACode: Integer): Boolean;

/// <summary>Close body. Code 0 is an empty body. The reason is cut at a character boundary to 123 bytes. ENetError for a
/// code that cannot be sent.</summary>
function WebSocketBuildClose(ACode: Integer; const AReason: string): TBytes;

/// <summary>Checks and reads a received close body. An empty body is 1005. False if illegal, with code 1002 and empty
/// reason.</summary>
function WebSocketReadClose(const APayload: TBytes; out ACode: Word; out AReason: string): Boolean;

/// <summary>Reads without checking (for display). Wrong UTF-8 becomes replacement characters. 1005 if there is no code.</summary>
procedure WebSocketPeekClose(const APayload: TBytes; out ACode: Word; out AReason: string);

implementation

{$REGION 'uses'}
uses
  {$IFDEF MSWINDOWS}System.Internal.OsApi{$ELSE}Net.Random.Linux{$ENDIF};
{$ENDREGION}

resourcestring
  SWsOpcode = '모르는 opcode 의 프레임: %d';
  SWsReserved = '협상하지 않은 예약 비트';
  SWsMaskMissing = '가리지 않은 프레임';
  SWsMaskUnexpected = '가린 프레임';
  SWsControlFragment = '조각난 제어 프레임';
  SWsControlLong = '125바이트를 넘는 제어 프레임';
  SWsNoMessage = '시작한 메시지가 없는데 이어지는 프레임';
  SWsMessageOpen = '메시지가 끝나기 전에 새 메시지';
  SWsLength = '잘못된 프레임 길이';
  SWsFrameTooBig = '프레임이 한도를 넘음';
  SWsMessageTooBig = '메시지가 한도를 넘음';
  SWsUtf8 = '글 메시지의 잘못된 UTF-8';
  SWsInflate = '풀 수 없는 압축 메시지';
  SWsCloseCode = '보낼 수 없는 닫기 코드: %d';
  SWsControlData = '제어 프레임의 본문은 125바이트까지: %d';
  SWsRandom = '시스템 난수를 얻지 못함(%d)';
  SWsDeflate = '압축 실패(%d)';

const
  FirstReserve = 64 * 1024;
  { a piece mode reader hands over what it holds at this size }
  PieceBytes = 64 * 1024;
  InflateStep = 16 * 1024;
  { a payload up to this size is cheaper to copy behind its header than to send as a slice of its own }
  JoinBytes = 1024;
  { how much of a message that packs well is packed before a frame goes out }
  PackStep = 1024 * 1024;
  DeflateMemoryLevel = 1;
  FlushTail: array[0..3] of Byte = ($00, $00, $FF, $FF);

{ masking }

procedure WebSocketMask(ASource, ATarget: PByte; ACount: NativeInt; AKey: Cardinal; AOffset: Int64);
begin
  { turn the key so that its lowest byte belongs to the first byte here }
  var Turn := Integer(AOffset and 3) * 8;
  var Wide := UInt64(AKey);
  Wide := Wide or (Wide shl 32);
  if Turn <> 0 then
    Wide := (Wide shr Turn) or (Wide shl (64 - Turn));

  while ACount >= 32 do
  begin
    PUInt64(ATarget)^ := PUInt64(ASource)^ xor Wide;
    PUInt64(ATarget + 8)^ := PUInt64(ASource + 8)^ xor Wide;
    PUInt64(ATarget + 16)^ := PUInt64(ASource + 16)^ xor Wide;
    PUInt64(ATarget + 24)^ := PUInt64(ASource + 24)^ xor Wide;
    Inc(ASource, 32);
    Inc(ATarget, 32);
    Dec(ACount, 32);
  end;

  while ACount >= 8 do
  begin
    PUInt64(ATarget)^ := PUInt64(ASource)^ xor Wide;
    Inc(ASource, 8);
    Inc(ATarget, 8);
    Dec(ACount, 8);
  end;

  while ACount > 0 do
  begin
    ATarget^ := ASource^ xor Byte(Wide);
    Wide := Wide shr 8;
    Inc(ASource);
    Inc(ATarget);
    Dec(ACount);
  end;
end;

{ frames }

function WebSocketWriteHeader(ATarget: PByte; AOpcode: Byte; AFin, ACompressed, AMasked: Boolean; AKey: Cardinal;
  ALength: Int64): Integer;
begin
  ATarget[0] := AOpcode and $0F;
  if AFin then
    ATarget[0] := ATarget[0] or $80;
  if ACompressed then
    ATarget[0] := ATarget[0] or $40;

  var MaskBit: Byte := 0;
  if AMasked then
    MaskBit := $80;

  if ALength < 126 then
  begin
    ATarget[1] := MaskBit or Byte(ALength);
    Result := 2;
  end
  else if ALength <= $FFFF then
  begin
    ATarget[1] := MaskBit or 126;
    ATarget[2] := Byte(ALength shr 8);
    ATarget[3] := Byte(ALength);
    Result := 4;
  end
  else
  begin
    ATarget[1] := MaskBit or 127;
    for var I := 0 to 7 do
      ATarget[2 + I] := Byte(ALength shr (56 - I * 8));
    Result := 10;
  end;

  if AMasked then
  begin
    PCardinal(ATarget + Result)^ := AKey;
    Inc(Result, 4);
  end;
end;

function WebSocketBuildFrame(AOpcode: Byte; AFin, ACompressed, AMasked: Boolean; AKey: Cardinal;
  const APayload: TBytes): TBytes;
var
  Header: array[0..WsMaxHeaderBytes - 1] of Byte;
begin
  var HeaderBytes := WebSocketWriteHeader(@Header[0], AOpcode, AFin, ACompressed, AMasked, AKey, Length(APayload));
  Result := nil;
  SetLength(Result, HeaderBytes + Length(APayload));
  Move(Header[0], Result[0], HeaderBytes);
  if APayload = nil then
    Exit;

  if AMasked then
    WebSocketMask(@APayload[0], @Result[HeaderBytes], Length(APayload), AKey)
  else
    Move(APayload[0], Result[HeaderBytes], Length(APayload));
end;

{ close payloads }

function WebSocketIsCloseCode(ACode: Integer): Boolean;
begin
  case ACode of
    1000..1003, 1007..1014, 3000..4999:
      Result := True;
  else
    Result := False;
  end;
end;

function WebSocketBuildClose(ACode: Integer; const AReason: string): TBytes;
begin
  if ACode = 0 then
    Exit(nil);
  if not WebSocketIsCloseCode(ACode) then
    raise ENetError.CreateFmt(SWsCloseCode, [ACode]);

  var Reason := TEncoding.UTF8.GetBytes(AReason);
  var Size: Integer := Length(Reason);
  if Size > WsMaxReasonBytes then
  begin
    Size := WsMaxReasonBytes;
    { step back over the tail bytes of a character that does not fit whole }
    while (Size > 0) and (Reason[Size] and $C0 = $80) do
      Dec(Size);
  end;

  Result := nil;
  SetLength(Result, 2 + Size);
  Result[0] := Byte(ACode shr 8);
  Result[1] := Byte(ACode);
  if Size > 0 then
    Move(Reason[0], Result[2], Size);
end;

procedure WebSocketPeekClose(const APayload: TBytes; out ACode: Word; out AReason: string);
begin
  ACode := WsCloseNoCode;
  AReason := '';
  if Length(APayload) >= 2 then
    ACode := Word(APayload[0] shl 8 or APayload[1]);
  if Length(APayload) > 2 then
    AReason := TEncoding.UTF8.GetString(APayload, 2, Length(APayload) - 2);
end;

function WebSocketReadClose(const APayload: TBytes; out ACode: Word; out AReason: string): Boolean;
var
  Checker: TUtf8Checker;
begin
  ACode := WsCloseNoCode;
  AReason := '';
  if APayload = nil then
    Exit(True);

  Result := False;
  if Length(APayload) >= 2 then
  begin
    Result := WebSocketIsCloseCode(APayload[0] shl 8 or APayload[1]);
    if Result and (Length(APayload) > 2) then
    begin
      Checker.Reset;
      Result := Checker.Accept(@APayload[2], Length(APayload) - 2) and Checker.AtBoundary;
    end;
  end;

  if Result then
    WebSocketPeekClose(APayload, ACode, AReason)
  else
    ACode := WsCloseProtocolError;
end;

{ TWebSocketEvents }

class operator TWebSocketEvents.Initialize(out ATarget: TWebSocketEvents);
begin
  ATarget.Count := 0;
end;

procedure TWebSocketEvents.Clear;
begin
  { the array stays for the next round, what it holds does not }
  for var I := 0 to Count - 1 do
  begin
    Items[I].Data := nil;
    Items[I].Text := '';
  end;
  Count := 0;
end;

procedure TWebSocketEvents.Add(const AEvent: TWebSocketEvent);
begin
  if Count = Length(Items) then
    SetLength(Items, Count * 2 + 4);
  Items[Count] := AEvent;
  Inc(Count);
end;

procedure TWebSocketEvents.AddData(AKind: TWebSocketEventKind; const AData: TBytes; ACompleted: Boolean);
begin
  var Event := Default(TWebSocketEvent);
  Event.Kind := AKind;
  Event.Completed := ACompleted;
  Event.Data := AData;
  Add(Event);
end;

procedure TWebSocketEvents.AddFailure(AFailure: TNetFailure; ACode: Word; const AText: string);
begin
  var Event := Default(TWebSocketEvent);
  Event.Kind := wekFailure;
  Event.Failure := AFailure;
  Event.Code := ACode;
  Event.Text := AText;
  Add(Event);
end;

{ TWebSocketOutput }

class operator TWebSocketOutput.Initialize(out ATarget: TWebSocketOutput);
begin
  ATarget.Count := 0;
  ATarget.Total := 0;
end;

procedure TWebSocketOutput.Clear;
begin
  for var I := 0 to Count - 1 do
    Items[I].Data := nil;
  Count := 0;
  Total := 0;
end;

procedure TWebSocketOutput.Add(const AData: TBytes; AFirst, ACount: NativeInt);
begin
  if Count = Length(Items) then
    SetLength(Items, Count * 2 + 4);
  Items[Count].Data := AData;
  Items[Count].First := AFirst;
  Items[Count].Count := ACount;
  Items[Count].Credit := 0;
  Items[Count].Tag := 0;
  Inc(Count);
  Inc(Total, ACount);
end;

function TWebSocketOutput.Join: TBytes;
begin
  Result := nil;
  SetLength(Result, Total);
  var Position: NativeInt := 0;
  for var I := 0 to Count - 1 do
    if Items[I].Count > 0 then
    begin
      Move(Items[I].Data[Items[I].First], Result[Position], Items[I].Count);
      Inc(Position, Items[I].Count);
    end;
end;

{ options }

class function TWebSocketDeflate.Off: TWebSocketDeflate;
begin
  Result.Enabled := False;
  Result.SendWindowBits := 0;
  Result.SendNoContext := False;
end;

class function TWebSocketDeflate.Make(ASendWindowBits: Integer; ASendNoContext: Boolean): TWebSocketDeflate;
begin
  Result.Enabled := True;
  Result.SendWindowBits := ASendWindowBits;
  Result.SendNoContext := ASendNoContext;
end;

class function TWebSocketReadOptions.Defaults(ARole: TWebSocketRole): TWebSocketReadOptions;
begin
  Result.Role := ARole;
  Result.Deflate := False;
  Result.MaxFrameBytes := 0;
  Result.MaxMessageBytes := WsDefaultMessageLimit;
  Result.GivePieces := False;
  Result.CheckUtf8 := True;
end;

{ TUtf8Checker }

procedure TUtf8Checker.Reset;
begin
  FMissing := 0;
  FLow := $80;
  FHigh := $BF;
end;

function TUtf8Checker.AtBoundary: Boolean;
begin
  Result := FMissing = 0;
end;

function TUtf8Checker.Accept(AData: PByte; ACount: NativeInt): Boolean;
begin
  var Missing := FMissing;
  var Low := FLow;
  var High := FHigh;
  var Stop := AData + ACount;

  while AData < Stop do
  begin
    if Missing = 0 then
    begin
      { plain ASCII, eight bytes at a time }
      while (Stop - AData >= 8) and (PUInt64(AData)^ and UInt64($8080808080808080) = 0) do
        Inc(AData, 8);
      while (AData < Stop) and (AData^ < $80) do
        Inc(AData);
      if AData >= Stop then
        Break;

      { most Korean, Chinese and Japanese: a run of three byte characters, seen four bytes at a time. E0 asks
        more of the next byte and is left to the general way; behind ED it has to be below A0 }
      while Stop - AData >= 4 do
      begin
        var Four := PCardinal(AData)^;
        if (Four and $00C0C0F0 <> $008080E0) or (Four and $0F = 0) or (Four and $200F = $200D) then
          Break;
        Inc(AData, 3);
      end;
      if AData^ < $80 then
        Continue;

      { the lead byte says how many follow and what the first of them may be: this is where overlong forms,
        surrogates and what lies above U+10FFFF are refused }
      Low := $80;
      High := $BF;
      case AData^ of
        $C2..$DF:
          Missing := 1;
        $E0:
          begin
            Missing := 2;
            Low := $A0;
          end;
        $E1..$EC, $EE, $EF:
          Missing := 2;
        $ED:
          begin
            Missing := 2;
            High := $9F;
          end;
        $F0:
          begin
            Missing := 3;
            Low := $90;
          end;
        $F1..$F3:
          Missing := 3;
        $F4:
          begin
            Missing := 3;
            High := $8F;
          end;
      else
        Exit(False);
      end;
    end
    else
    begin
      if (AData^ < Low) or (AData^ > High) then
        Exit(False);
      Low := $80;
      High := $BF;
      Dec(Missing);
    end;
    Inc(AData);
  end;

  FMissing := Missing;
  FLow := Low;
  FHigh := High;
  Result := True;
end;

{ TWebSocketReader }

constructor TWebSocketReader.Create(const AOptions: TWebSocketReadOptions);
begin
  inherited Create;
  FOptions := AOptions;
  FHeaderNeed := 2;
end;

destructor TWebSocketReader.Destroy;
begin
  ReleaseInflater;
  inherited;
end;

procedure TWebSocketReader.ReleaseInflater;
begin
  if FInflater = nil then
    Exit;
  inflateEnd(FInflater^);
  Dispose(FInflater);
  FInflater := nil;
end;

procedure TWebSocketReader.Stop;
begin
  FPhase := rpEnded;
  FMessageOpen := False;
  FData := nil;
  FUsed := 0;
  FControl := nil;
  ReleaseInflater;
end;

function TWebSocketReader.Ended: Boolean;
begin
  Result := FPhase = rpEnded;
end;

function TWebSocketReader.Assembling: Boolean;
begin
  Result := FMessageOpen;
end;

function TWebSocketReader.BufferedCapacity: NativeInt;
begin
  Result := Length(FData);
end;

procedure TWebSocketReader.Fail(AFailure: TNetFailure; ACode: Word; const AText: string;
  var AEvents: TWebSocketEvents);
begin
  Stop;
  AEvents.AddFailure(AFailure, ACode, AText);
end;

procedure TWebSocketReader.Feed(const ABytes: TBytes; var AEvents: TWebSocketEvents);
begin
  if ABytes <> nil then
    Feed(@ABytes[0], Length(ABytes), AEvents);
end;

procedure TWebSocketReader.Feed(ASource: PByte; ACount: NativeInt; var AEvents: TWebSocketEvents);
begin
  while (ACount > 0) and (FPhase <> rpEnded) do
    if FPhase = rpHeader then
    begin
      FHeader[FHeaderCount] := ASource^;
      Inc(FHeaderCount);
      Inc(ASource);
      Dec(ACount);

      if (FHeaderCount = 2) and not JudgeStart(AEvents) then
        Exit;
      if (FHeaderCount = FHeaderNeed) and JudgeLength(AEvents) and (FRemaining = 0) then
        FinishFrame(AEvents);
    end
    else
    begin
      var Taken := ACount;
      if Taken > FRemaining then
        Taken := NativeInt(FRemaining);

      if FPhase = rpControl then
      begin
        WebSocketMask(ASource, @FControl[FControlUsed], Taken, FMaskKey, FMaskOffset);
        Inc(FControlUsed, Taken);
      end
      else
        TakeData(ASource, Taken, AEvents);

      if FPhase = rpEnded then
        Exit;
      FMaskOffset := (FMaskOffset + Taken) and 3;
      Dec(FRemaining, Taken);
      Inc(ASource, Taken);
      Dec(ACount, Taken);
      if FRemaining = 0 then
        FinishFrame(AEvents);
    end;

  if FOptions.GivePieces and (FUsed > 0) then
    GivePiece(False, AEvents);
end;

{ what the first two bytes alone decide. RFC 6455, 5.2 to 5.5 }
function TWebSocketReader.JudgeStart(var AEvents: TWebSocketEvents): Boolean;
begin
  Result := False;
  var First := FHeader[0];
  var Masked := FHeader[1] and $80 <> 0;
  var ShortLength := FHeader[1] and $7F;
  var IsControl := First and $08 <> 0;
  FOpcode := First and $0F;
  FFin := First and $80 <> 0;

  if not (FOpcode in [WsOpContinuation, WsOpText, WsOpBinary, WsOpClose, WsOpPing, WsOpPong]) then
  begin
    Fail(nfProtocol, WsCloseProtocolError, Format(SWsOpcode, [FOpcode]), AEvents);
    Exit;
  end;

  { RSV1 marks the first frame of a compressed message and nothing else: RFC 7692, 6.1 }
  var Allowed := 0;
  if FOptions.Deflate and (FOpcode in [WsOpText, WsOpBinary]) then
    Allowed := $40;
  if First and $70 and not Allowed <> 0 then
  begin
    Fail(nfProtocol, WsCloseProtocolError, SWsReserved, AEvents);
    Exit;
  end;

  if Masked <> (FOptions.Role = wrServer) then
  begin
    if Masked then
      Fail(nfProtocol, WsCloseProtocolError, SWsMaskUnexpected, AEvents)
    else
      Fail(nfProtocol, WsCloseProtocolError, SWsMaskMissing, AEvents);
    Exit;
  end;

  if IsControl and not FFin then
  begin
    Fail(nfProtocol, WsCloseProtocolError, SWsControlFragment, AEvents);
    Exit;
  end;
  if IsControl and (ShortLength > WsMaxControlBytes) then
  begin
    Fail(nfProtocol, WsCloseProtocolError, SWsControlLong, AEvents);
    Exit;
  end;
  if (FOpcode = WsOpContinuation) and not FMessageOpen then
  begin
    Fail(nfProtocol, WsCloseProtocolError, SWsNoMessage, AEvents);
    Exit;
  end;
  if (FOpcode in [WsOpText, WsOpBinary]) and FMessageOpen then
  begin
    Fail(nfProtocol, WsCloseProtocolError, SWsMessageOpen, AEvents);
    Exit;
  end;

  if ShortLength = 126 then
    Inc(FHeaderNeed, 2)
  else if ShortLength = 127 then
    Inc(FHeaderNeed, 8);
  if Masked then
    Inc(FHeaderNeed, 4);
  Result := True;
end;

{ the whole header is here: the length against the limits, before a byte of the payload has come }
function TWebSocketReader.JudgeLength(var AEvents: TWebSocketEvents): Boolean;
begin
  Result := False;
  var Size := UInt64(FHeader[1] and $7F);
  var LengthBytes := 0;
  if Size = 126 then
    LengthBytes := 2
  else if Size = 127 then
    LengthBytes := 8;
  if LengthBytes > 0 then
  begin
    Size := 0;
    for var I := 0 to LengthBytes - 1 do
      Size := Size shl 8 or FHeader[2 + I];
  end;

  if Size > UInt64(High(Int64)) then
  begin
    Fail(nfProtocol, WsCloseProtocolError, SWsLength, AEvents);
    Exit;
  end;

  FRemaining := Int64(Size);
  FMaskOffset := 0;
  { a key of zero leaves the bytes as they are, which is what a frame without a mask needs }
  FMaskKey := 0;
  if FHeader[1] and $80 <> 0 then
    FMaskKey := PCardinal(@FHeader[2 + LengthBytes])^;
  FHeaderCount := 0;
  FHeaderNeed := 2;

  if FOpcode >= WsOpClose then
  begin
    FControl := nil;
    SetLength(FControl, FRemaining);
    FControlUsed := 0;
    FPhase := rpControl;
    Exit(True);
  end;

  if (FOptions.MaxFrameBytes > 0) and (FRemaining > FOptions.MaxFrameBytes) then
  begin
    Fail(nfTooLarge, WsCloseTooBig, SWsFrameTooBig, AEvents);
    Exit;
  end;

  if FOpcode <> WsOpContinuation then
  begin
    FIsText := FOpcode = WsOpText;
    FCompressed := FHeader[0] and $40 <> 0;
    FUsed := 0;
    FWireBytes := 0;
    FPlainBytes := 0;
    FUtf8.Reset;
    if not FFin then
    begin
      FMessageOpen := True;
      Inc(FSerial);
    end;
  end;

  { subtracting cannot overflow, adding could }
  if (FOptions.MaxMessageBytes > 0) and (FRemaining > FOptions.MaxMessageBytes - FWireBytes) then
  begin
    Fail(nfTooLarge, WsCloseTooBig, SWsMessageTooBig, AEvents);
    Exit;
  end;
  if FRemaining > High(Int64) - FWireBytes then
  begin
    Fail(nfTooLarge, WsCloseTooBig, SWsMessageTooBig, AEvents);
    Exit;
  end;

  Inc(FWireBytes, FRemaining);
  FPhase := rpData;
  Result := True;
end;

procedure TWebSocketReader.FinishFrame(var AEvents: TWebSocketEvents);
begin
  if FPhase = rpControl then
    FinishControl(AEvents)
  else if FFin then
    FinishMessage(AEvents);

  if FPhase <> rpEnded then
    FPhase := rpHeader;
end;

procedure TWebSocketReader.FinishControl(var AEvents: TWebSocketEvents);
begin
  var Payload := FControl;
  FControl := nil;
  if FOpcode = WsOpPing then
  begin
    AEvents.AddData(wekPing, Payload);
    Exit;
  end;
  if FOpcode = WsOpPong then
  begin
    AEvents.AddData(wekPong, Payload);
    Exit;
  end;

  var Event := Default(TWebSocketEvent);
  Event.Kind := wekClose;
  Event.Data := Payload;
  Event.Completed := WebSocketReadClose(Payload, Event.Code, Event.Text);
  if not Event.Completed then
    Event.Failure := nfProtocol;
  AEvents.Add(Event);
  { nothing may follow a close frame: RFC 6455, 5.5.1 }
  Stop;
end;

procedure TWebSocketReader.FinishMessage(var AEvents: TWebSocketEvents);
begin
  if FCompressed and not FinishInflate(AEvents) then
    Exit;
  if FIsText and FOptions.CheckUtf8 and not FUtf8.AtBoundary then
  begin
    Fail(nfProtocol, WsCloseBadData, SWsUtf8, AEvents);
    Exit;
  end;

  FMessageOpen := False;
  if FOptions.GivePieces then
  begin
    GivePiece(True, AEvents);
    Exit;
  end;

  SetLength(FData, FUsed);
  if FIsText then
    AEvents.AddData(wekText, FData)
  else
    AEvents.AddData(wekBinary, FData);
  FData := nil;
  FUsed := 0;
end;

procedure TWebSocketReader.GivePiece(ACompleted: Boolean; var AEvents: TWebSocketEvents);
begin
  SetLength(FData, FUsed);
  if FIsText then
    AEvents.AddData(wekTextPiece, FData, ACompleted)
  else
    AEvents.AddData(wekBinaryPiece, FData, ACompleted);
  FData := nil;
  FUsed := 0;
end;

{ Makes room for AMore bytes. AFrameRest: what the last frame of the message still brings, -1 when the end is not
  known. A declared length is a promise only, so it bounds the growth and never causes it. }
procedure TWebSocketReader.Reserve(AMore: NativeInt; AFrameRest: Int64);
begin
  var Needed: Int64 := FUsed + AMore;
  var Capacity: Int64 := Length(FData);
  if Needed <= Capacity then
    Exit;

  var Target: Int64;
  if AFrameRest >= 0 then
  begin
    Target := Capacity * 2;
    if Target < FirstReserve then
      Target := FirstReserve;
    if Target > FUsed + AFrameRest then
      Target := FUsed + AFrameRest;
  end
  else
  begin
    Target := Capacity * 2;
    if Target < 256 then
      Target := 256;
  end;

  if (FOptions.MaxMessageBytes > 0) and (Target > FOptions.MaxMessageBytes) then
    Target := FOptions.MaxMessageBytes;
  if Target < Needed then
    Target := Needed;
  SetLength(FData, Target);
end;

function TWebSocketReader.CheckText(AData: PByte; ACount: NativeInt; var AEvents: TWebSocketEvents): Boolean;
begin
  Result := not FIsText or not FOptions.CheckUtf8 or FUtf8.Accept(AData, ACount);
  if not Result then
    Fail(nfProtocol, WsCloseBadData, SWsUtf8, AEvents);
end;

procedure TWebSocketReader.TakeData(ASource: PByte; ACount: NativeInt; var AEvents: TWebSocketEvents);
var
  Unmasked: array[0..InflateStep - 1] of Byte;
begin
  if not FCompressed then
  begin
    if FFin then
      Reserve(ACount, FRemaining)
    else
      Reserve(ACount, -1);
    var Target := PByte(@FData[FUsed]);
    WebSocketMask(ASource, Target, ACount, FMaskKey, FMaskOffset);
    if CheckText(Target, ACount, AEvents) then
      Inc(FUsed, ACount);
    Exit;
  end;

  var Offset := FMaskOffset;
  while ACount > 0 do
  begin
    var Step := ACount;
    if Step > SizeOf(Unmasked) then
      Step := SizeOf(Unmasked);
    WebSocketMask(ASource, @Unmasked[0], Step, FMaskKey, Offset);
    if not Inflate(@Unmasked[0], Step, AEvents) then
      Exit;
    Offset := (Offset + Step) and 3;
    Inc(ASource, Step);
    Dec(ACount, Step);
  end;
end;

{ Inflates one part of a message, a step of output at a time: the limit is seen one byte after it is passed, however
  much the input would still give. }
function TWebSocketReader.Inflate(ASource: PByte; ACount: NativeInt; var AEvents: TWebSocketEvents): Boolean;
var
  Plain: array[0..InflateStep - 1] of Byte;
begin
  Result := False;
  if FInflater = nil then
  begin
    New(FInflater);
    FillChar(FInflater^, SizeOf(FInflater^), 0);
    var Started := inflateInit2(FInflater^, -15);
    if Started <> Z_OK then
    begin
      Dispose(FInflater);
      FInflater := nil;
      Fail(nfProtocol, WsCloseBadData, SWsInflate, AEvents);
      Exit;
    end;
  end;

  FInflaterFresh := False;
  FInflater^.next_in := ASource;
  FInflater^.avail_in := Cardinal(ACount);
  while True do
  begin
    var Room: Int64 := SizeOf(Plain);
    var Allowed := High(Int64);
    if FOptions.MaxMessageBytes > 0 then
      Allowed := FOptions.MaxMessageBytes - FPlainBytes;
    if Room > Allowed then
      Room := Allowed + 1;

    var Waiting := FInflater^.avail_in;
    FInflater^.next_out := @Plain[0];
    FInflater^.avail_out := Cardinal(Room);
    var Status := System.ZLib.inflate(FInflater^, Z_SYNC_FLUSH);
    var Produced := NativeInt(Room - FInflater^.avail_out);

    { what came out is judged before the status, so that the verdict does not depend on how the input was cut }
    var Kept := Produced;
    if Kept > Allowed then
      Kept := NativeInt(Allowed);
    if Kept > 0 then
    begin
      if not CheckText(@Plain[0], Kept, AEvents) then
        Exit;
      Reserve(Kept, -1);
      Move(Plain[0], FData[FUsed], Kept);
      Inc(FUsed, Kept);
      Inc(FPlainBytes, Kept);
    end;
    if Produced > Kept then
    begin
      Fail(nfTooLarge, WsCloseTooBig, SWsMessageTooBig, AEvents);
      Exit;
    end;
    if FOptions.GivePieces and (FUsed >= PieceBytes) then
      GivePiece(False, AEvents);

    if Status = Z_STREAM_END then
    begin
      { a sender may end its stream (RFC 7692, 7.2.3.4): what follows is a stream of its own }
      inflateReset(FInflater^);
      if FInflater^.avail_in = 0 then
      begin
        FInflaterFresh := True;
        Exit(True);
      end;
      Continue;
    end;
    if (Status <> Z_OK) and (Status <> Z_BUF_ERROR) then
      Break;
    if (FInflater^.avail_in = 0) and (FInflater^.avail_out > 0) then
      Exit(True);
    { neither took nor gave anything: it never will }
    if (Produced = 0) and (FInflater^.avail_in = Waiting) then
      Break;
  end;
  Fail(nfProtocol, WsCloseBadData, SWsInflate, AEvents);
end;

{ RFC 7692, 7.2.2: the four bytes the sender took off come back, and the last block has to be whole }
function TWebSocketReader.FinishInflate(var AEvents: TWebSocketEvents): Boolean;
const
  { zlib.h on data_type after inflate: 128 at the end of a block, the low bits count unused bits }
  BlockEnded = 128;
  UnusedBits = 7;
begin
  { No payload at all is not legal, yet some senders write an empty message so. Their deflate context did not move,
    and neither must ours. }
  if FWireBytes = 0 then
    Exit(True);
  if FInflaterFresh then
    Exit(True);

  Result := Inflate(@FlushTail[0], SizeOf(FlushTail), AEvents);
  if Result and not FInflaterFresh and (FInflater^.data_type and (BlockEnded or UnusedBits) <> BlockEnded) then
  begin
    Fail(nfProtocol, WsCloseBadData, SWsInflate, AEvents);
    Result := False;
  end;
end;

{ TWebSocketWriter }

constructor TWebSocketWriter.Create(ARole: TWebSocketRole; const ADeflate: TWebSocketDeflate;
  AFragmentBytes: NativeInt);
begin
  inherited Create;
  FRole := ARole;
  FDeflate := ADeflate;
  FFragmentBytes := AFragmentBytes;
end;

destructor TWebSocketWriter.Destroy;
begin
  ReleaseDeflater;
  inherited;
end;

procedure TWebSocketWriter.ReleaseDeflater;
begin
  if FDeflater = nil then
    Exit;
  deflateEnd(FDeflater^);
  Dispose(FDeflater);
  FDeflater := nil;
end;

{ RFC 6455, 5.3: a fresh key from a strong source for each frame. Asked of the system for many frames at a time. }
function TWebSocketWriter.NextKey: Cardinal;
begin
  if FKeysLeft = 0 then
  begin
    var Status := OsRandomBytes(@FKeys[0], SizeOf(FKeys));
    if Status <> 0 then
      raise ENetError.CreateFmt(SWsRandom, [Status]);
    FKeysLeft := KeysPerFill;
  end;
  Dec(FKeysLeft);
  Result := FKeys[FKeysLeft];
end;

procedure TWebSocketWriter.WriteFrame(AOpcode: Byte; AFin, ACompressed: Boolean; const AData: TBytes; AFirst,
  ACount: NativeInt; var AOutput: TWebSocketOutput);
var
  Header: array[0..WsMaxHeaderBytes - 1] of Byte;
begin
  var Masked := FRole = wrClient;
  var Key: Cardinal := 0;
  if Masked then
    Key := NextKey;
  var HeaderBytes := WebSocketWriteHeader(@Header[0], AOpcode, AFin, ACompressed, Masked, Key, ACount);

  { a masked payload is a copy anyway, a small one is not worth a slice of its own }
  var Joined := Masked or (ACount <= JoinBytes);
  var Buffer: TBytes := nil;
  if Joined then
    SetLength(Buffer, HeaderBytes + ACount)
  else
    SetLength(Buffer, HeaderBytes);
  Move(Header[0], Buffer[0], HeaderBytes);

  if Joined and (ACount > 0) then
    if Masked then
      WebSocketMask(@AData[AFirst], @Buffer[HeaderBytes], ACount, Key)
    else
      Move(AData[AFirst], Buffer[HeaderBytes], ACount);

  AOutput.Add(Buffer, 0, Length(Buffer));
  if not Joined then
    AOutput.Add(AData, AFirst, ACount);
end;

procedure TWebSocketWriter.WriteControl(AOpcode: Byte; const AData: TBytes; var AOutput: TWebSocketOutput);
begin
  if Length(AData) > WsMaxControlBytes then
    raise ENetError.CreateFmt(SWsControlData, [Length(AData)]);
  WriteFrame(AOpcode, True, False, AData, 0, Length(AData), AOutput);
end;

{ Deflates into FPacked. AFlush ends the message: RFC 7692, 7.2.1. }
procedure TWebSocketWriter.Pack(ASource: PByte; ACount: NativeInt; AFlush: Boolean);
begin
  if FDeflater = nil then
  begin
    New(FDeflater);
    FillChar(FDeflater^, SizeOf(FDeflater^), 0);
    var Started := deflateInit2(FDeflater^, Z_DEFAULT_COMPRESSION, Z_DEFLATED, -FDeflate.SendWindowBits,
      DeflateMemoryLevel, Z_DEFAULT_STRATEGY);
    if Started <> Z_OK then
    begin
      Dispose(FDeflater);
      FDeflater := nil;
      raise ENetError.CreateFmt(SWsDeflate, [Started]);
    end;
  end;

  var Flush := Z_NO_FLUSH;
  if AFlush then
    Flush := Z_SYNC_FLUSH;
  FDeflater^.next_in := ASource;
  FDeflater^.avail_in := Cardinal(ACount);
  repeat
    { more than six bytes of room each time, or zlib writes the flush mark twice }
    if Length(FPacked) - FPackedUsed < 64 then
      SetLength(FPacked, Length(FPacked) * 2 + 1024);
    var Room := Length(FPacked) - FPackedUsed;
    FDeflater^.next_out := @FPacked[FPackedUsed];
    FDeflater^.avail_out := Cardinal(Room);
    var Status := System.ZLib.deflate(FDeflater^, Flush);
    if (Status <> Z_OK) and (Status <> Z_BUF_ERROR) then
      raise ENetError.CreateFmt(SWsDeflate, [Status]);
    Inc(FPackedUsed, Room - NativeInt(FDeflater^.avail_out));
  until FDeflater^.avail_out > 0;
end;

function TWebSocketWriter.WriteNext(AKind: TWebSocketMessageKind; const AData: TBytes; var AOffset: NativeInt;
  var AStarted: Boolean; AIsLast, ACompress: Boolean; var AOutput: TWebSocketOutput): Boolean;
const
  Opcodes: array[TWebSocketMessageKind] of Byte = (WsOpText, WsOpBinary);
  { an empty stored block without the four bytes that a compressed message leaves out: RFC 7692, 7.2.3.6 }
  EmptyPacked = $00;
begin
  var Opcode: Byte := WsOpContinuation;
  if not AStarted then
    Opcode := Opcodes[AKind];
  var IsFirst := not AStarted;
  AStarted := True;

  if not ACompress then
  begin
    var Count := Length(AData) - AOffset;
    if (FFragmentBytes > 0) and (Count > FFragmentBytes) then
      Count := FFragmentBytes;
    Result := AOffset + Count = Length(AData);
    WriteFrame(Opcode, Result and AIsLast, False, AData, AOffset, Count, AOutput);
    Inc(AOffset, Count);
    Exit;
  end;

  FPackedUsed := 0;
  if AData = nil then
  begin
    if Length(FPacked) = 0 then
      SetLength(FPacked, 1024);
    FPacked[0] := EmptyPacked;
    FPackedUsed := 1;
    Result := True;
  end
  else
  begin
    var Before := AOffset;
    repeat
      var Count := Length(AData) - AOffset;
      if Count > WsDefaultFragmentBytes then
        Count := WsDefaultFragmentBytes;
      Result := AOffset + Count = Length(AData);
      Pack(@AData[AOffset], Count, Result);
      Inc(AOffset, Count);
      { a message that is not to be cut goes on to its end }
    until Result or ((FFragmentBytes > 0) and (FPackedUsed > 0)
      and ((FPackedUsed >= FFragmentBytes) or (AOffset - Before >= PackStep)));

    if Result then
    begin
      Dec(FPackedUsed, SizeOf(FlushTail));
      if FDeflate.SendNoContext then
        deflateReset(FDeflater^);
    end;
  end;
  WriteFrame(Opcode, Result, IsFirst, Copy(FPacked, 0, FPackedUsed), 0, FPackedUsed, AOutput);

  { one large message must not leave every connection with a large buffer }
  if Length(FPacked) > 4096 then
    FPacked := nil;
end;

procedure TWebSocketWriter.WriteMessage(AKind: TWebSocketMessageKind; const AData: TBytes;
  var AOutput: TWebSocketOutput);
begin
  var Offset: NativeInt := 0;
  var Started := False;
  repeat until WriteNext(AKind, AData, Offset, Started, True, FDeflate.Enabled, AOutput);
end;

end.
