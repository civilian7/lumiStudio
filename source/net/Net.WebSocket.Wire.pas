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
  /// <summary>연결의 어느 쪽인가. 마스크하는 방향만 다르다: 클라이언트가 보내는 프레임은 모두 가린다.</summary>
  TWebSocketRole = (wrServer, wrClient);

  /// <summary>메시지의 종류.</summary>
  TWebSocketMessageKind = (wmText, wmBinary);

  /// <summary>사건의 종류. 끝의 둘은 세션(Net.WebSocket.Session)만 낸다.</summary>
  TWebSocketEventKind = (
    /// <summary>글 메시지 하나. Data 는 UTF-8 이다(검사를 마친 것).</summary>
    wekText,
    /// <summary>바이너리 메시지 하나.</summary>
    wekBinary,
    /// <summary>글 메시지의 조각(조각으로 받기를 켰을 때). 문자의 가운데에서 끊길 수 있다.</summary>
    wekTextPiece,
    /// <summary>바이너리 메시지의 조각.</summary>
    wekBinaryPiece,
    wekPing,
    wekPong,
    /// <summary>상대의 닫기 프레임. Code 는 받은 코드(없으면 1005, 위법한 닫기면 1002), Text 는 사유, Data 는 본문 그대로.</summary>
    wekClose,
    /// <summary>실패. 연결마다 한 번. Code 는 보낼 닫기 코드이고, 1006 이면 보내지 않고 끊는다.</summary>
    wekFailure,
    /// <summary>맡은 보내기가 나가지 못했다. Tag 가 그 보내기다.</summary>
    wekSendFailed,
    /// <summary>연결이 끝났다. Code 는 상대가 준 닫기 코드, 닫기 프레임이 없었으면 1006.</summary>
    wekEnded);

  /// <summary>사건 하나. 값이라 다른 스레드로 넘겨도 된다. Data 는 고치지 않는다(퐁이 핑의 본문을 나눠 쓴다).</summary>
  TWebSocketEvent = record
    Kind: TWebSocketEventKind;
    /// <summary>조각: 메시지의 마지막 조각인가. 끝: 닫기 프레임을 서로 주고받았는가.</summary>
    Completed: Boolean;
    Failure: TNetFailure;
    Code: Word;
    Tag: UInt64;
    Data: TBytes;
    Text: string;
  end;

  /// <summary>사건 목록. 부르는 쪽이 갖고 있다가 비워서 다시 쓴다.</summary>
  TWebSocketEvents = record
    Items: TArray<TWebSocketEvent>;
    Count: Integer;
    class operator Initialize(out ATarget: TWebSocketEvents);
    procedure Clear;
    procedure Add(const AEvent: TWebSocketEvent);
    procedure AddData(AKind: TWebSocketEventKind; const AData: TBytes; ACompleted: Boolean = True);
    procedure AddFailure(AFailure: TNetFailure; ACode: Word; const AText: string);
  end;

  /// <summary>보낼 바이트 한 토막. Data 의 First 부터 Count 바이트다. Data 는 보내는 쪽이 준 배열일 수 있으므로 고치지 않는다.</summary>
  TWebSocketSlice = record
    Data: TBytes;
    First: NativeInt;
    Count: NativeInt;
    /// <summary>이 토막이 나가면 밀린 양에서 뺄, 사용자가 준 평문 바이트.</summary>
    Credit: NativeInt;
    /// <summary>이 토막이 나가면 성공으로 끝나는 보내기. 0 이면 없다.</summary>
    Tag: UInt64;
  end;

  /// <summary>보낼 토막의 목록. 차례대로 내보낸다.</summary>
  TWebSocketOutput = record
    Items: TArray<TWebSocketSlice>;
    Count: Integer;
    /// <summary>모든 토막의 바이트 합.</summary>
    Total: Int64;
    class operator Initialize(out ATarget: TWebSocketOutput);
    procedure Clear;
    procedure Add(const AData: TBytes; AFirst, ACount: NativeInt);
    /// <summary>토막을 하나로 이은 것. 시험이나 작은 출력에 쓴다.</summary>
    function Join: TBytes;
  end;

  /// <summary>한 연결에서 정해진 permessage-deflate.</summary>
  TWebSocketDeflate = record
    Enabled: Boolean;
    /// <summary>우리가 압축할 때의 창(9~15비트).</summary>
    SendWindowBits: Integer;
    /// <summary>우리가 메시지마다 압축 문맥을 비우는가.</summary>
    SendNoContext: Boolean;
    class function Off: TWebSocketDeflate; static;
    class function Make(ASendWindowBits: Integer; ASendNoContext: Boolean): TWebSocketDeflate; static;
  end;

  /// <summary>읽기의 설정.</summary>
  TWebSocketReadOptions = record
    Role: TWebSocketRole;
    /// <summary>압축을 협상했는가. 푸는 창은 늘 15비트이고 문맥은 늘 이어 가므로 상대의 설정은 필요 없다.</summary>
    Deflate: Boolean;
    /// <summary>프레임 하나의 상한. 0 이면 메시지의 상한만 본다.</summary>
    MaxFrameBytes: Int64;
    /// <summary>메시지의 상한. 받은 바이트의 합과 압축을 푼 결과에 따로 건다. 0 이면 꺼짐.</summary>
    MaxMessageBytes: Int64;
    /// <summary>메시지를 모으지 않고 들어오는 대로 조각으로 준다.</summary>
    GivePieces: Boolean;
    /// <summary>글의 UTF-8 을 검사한다.</summary>
    CheckUtf8: Boolean;
    class function Defaults(ARole: TWebSocketRole): TWebSocketReadOptions; static;
  end;

  /// <summary>끊어 들어오는 바이트의 UTF-8 검사(RFC 3629 4절). 문자의 가운데에서 끊겨도 이어서 본다.</summary>
  TUtf8Checker = record
  strict private
    FMissing: Integer;
    FLow: Byte;
    FHigh: Byte;
  public
    procedure Reset;
    /// <summary>이어지는 바이트를 본다. 틀린 바이트가 있으면 거짓.</summary>
    function Accept(AData: PByte; ACount: NativeInt): Boolean;
    /// <summary>문자의 가운데가 아닌가.</summary>
    function AtBoundary: Boolean;
  end;

  /// <summary>프레임 읽기. 바이트를 아무 데서나 끊어 넣어도 같은 사건이 나온다. 잠금이 없으므로 한 번에 한 스레드만 쓴다.</summary>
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
    /// <summary>받은 바이트를 넣는다. 모두 쓰고, 나온 사건을 목록 뒤에 붙인다. 실패나 닫기 프레임 뒤의 바이트는 버린다.</summary>
    procedure Feed(ASource: PByte; ACount: NativeInt; var AEvents: TWebSocketEvents); overload;
    /// <summary>받은 바이트를 넣는다.</summary>
    procedure Feed(const ABytes: TBytes; var AEvents: TWebSocketEvents); overload;
    /// <summary>더 읽지 않는다. 모으던 것을 놓고, 뒤에 오는 바이트는 버린다.</summary>
    procedure Stop;
    /// <summary>실패했거나, 닫기 프레임을 받았거나, 멈췄는가.</summary>
    function Ended: Boolean;
    /// <summary>조각난 메시지가 끝나지 않았는가.</summary>
    function Assembling: Boolean;
    /// <summary>조각난 메시지의 번호. 새 메시지가 시작될 때마다 오른다.</summary>
    property AssemblySerial: Cardinal read FSerial;
    /// <summary>모으는 중인 메시지가 잡은 메모리.</summary>
    function BufferedCapacity: NativeInt;
  end;

  /// <summary>프레임 쓰기. 마스크와 압축 문맥을 갖는다. 잠금이 없으므로 한 번에 한 스레드만 쓴다.</summary>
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
    /// <summary>AFragmentBytes 보다 큰 메시지는 그 크기의 프레임으로 나눈다. 0 이면 나누지 않는다.</summary>
    constructor Create(ARole: TWebSocketRole; const ADeflate: TWebSocketDeflate;
      AFragmentBytes: NativeInt = WsDefaultFragmentBytes);
    destructor Destroy; override;
    /// <summary>프레임 하나. 서버 쪽의 큰 본문은 복사하지 않고 AData 의 토막으로 내놓는다.</summary>
    procedure WriteFrame(AOpcode: Byte; AFin, ACompressed: Boolean; const AData: TBytes; AFirst, ACount: NativeInt;
      var AOutput: TWebSocketOutput);
    /// <summary>AData 의 AOffset 부터 프레임 하나를 쓰고 AOffset 을 옮긴다. 메시지의 첫 프레임이면 AStarted 가 거짓이다(쓰고
    ///   나면 참). AIsLast 는 AData 가 메시지의 끝인가. AData 를 다 썼으면 참을 돌려준다. ACompress 는 메시지 안에서 바꾸지
    ///   않고, 압축한 메시지는 AData 하나로 되어 있어야 한다.</summary>
    function WriteNext(AKind: TWebSocketMessageKind; const AData: TBytes; var AOffset: NativeInt; var AStarted: Boolean;
      AIsLast, ACompress: Boolean; var AOutput: TWebSocketOutput): Boolean;
    /// <summary>메시지 하나를 통째로 쓴다. 압축을 협상했으면 압축한다.</summary>
    procedure WriteMessage(AKind: TWebSocketMessageKind; const AData: TBytes; var AOutput: TWebSocketOutput);
    /// <summary>제어 프레임 하나. 본문은 125바이트까지다.</summary>
    procedure WriteControl(AOpcode: Byte; const AData: TBytes; var AOutput: TWebSocketOutput);
    property Deflate: TWebSocketDeflate read FDeflate;
  end;

/// <summary>본문을 키로 가리거나 푼다(RFC 6455 5.3). AOffset 은 프레임 본문에서의 자리다. ASource 와 ATarget 은 같아도 된다. 키는 전선의
///   네 바이트를 메모리에 놓인 그대로 담은 값이다.</summary>
procedure WebSocketMask(ASource, ATarget: PByte; ACount: NativeInt; AKey: Cardinal; AOffset: Int64 = 0);

/// <summary>프레임 머리를 ATarget(14바이트 이상)에 쓰고 그 길이를 돌려준다. 길이는 가장 짧은 꼴로 적는다.</summary>
function WebSocketWriteHeader(ATarget: PByte; AOpcode: Byte; AFin, ACompressed, AMasked: Boolean; AKey: Cardinal;
  ALength: Int64): Integer;

/// <summary>주어진 키로 프레임 하나를 만든다. 시험과 진단에 쓴다.</summary>
function WebSocketBuildFrame(AOpcode: Byte; AFin, ACompressed, AMasked: Boolean; AKey: Cardinal;
  const APayload: TBytes): TBytes;

/// <summary>전선에 실을 수 있는 닫기 코드인가: 1000~1003, 1007~1014, 3000~4999.</summary>
function WebSocketIsCloseCode(ACode: Integer): Boolean;

/// <summary>닫기 본문. 코드 0 은 빈 본문이다. 사유는 문자 경계에서 123바이트까지 자른다. 보낼 수 없는 코드면 ENetError.</summary>
function WebSocketBuildClose(ACode: Integer; const AReason: string): TBytes;

/// <summary>받은 닫기 본문을 검사하고 읽는다. 빈 본문은 1005. 위법하면 거짓이고 코드는 1002, 사유는 빈 글이다.</summary>
function WebSocketReadClose(const APayload: TBytes; out ACode: Word; out AReason: string): Boolean;

/// <summary>검사하지 않고 읽는다(표시용). 틀린 UTF-8 은 대체 문자가 된다. 코드가 없으면 1005.</summary>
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
