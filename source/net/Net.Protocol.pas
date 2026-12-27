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

  /// <summary>통지 줄로 가는 사건 하나. 프로토콜은 nkProtocol 을 만들고, 값이 더 필요하면 상속해 담는다.</summary>
  TNetNotice = class(TLaneItem)
  public
    Kind: TNoticeKind;
    /// <summary>프로토콜이 정하는 번호.</summary>
    Code: Integer;
    /// <summary>역압에 셈하는 크기. 데이터 바이트와 사건 하나의 몫.</summary>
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

  /// <summary>프로토콜이 적어 내는 목록. 부르는 쪽이 만들고 비운다. 적은 차례와 상관없이 이 순서로 한다:
  /// 기한, 보낼 바이트, 사건, 위로 올릴 바이트, 위로 올릴 끝, 끼우기·바꾸기, 닫기.</summary>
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
    /// <summary>통지 줄로 보낼 사건. 준비되기(IsReady) 전에는 낼 수 없다.</summary>
    procedure Emit(ANotice: TNetNotice);
    /// <summary>상대에게. 배열은 붙잡을 뿐 복사하지 않는다.</summary>
    procedure Send(const AData: TBytes); overload;
    procedure Send(AData: PByte; ACount: Integer); overload;
    /// <summary>위의 프로토콜에게. 맨 위면 nkReceived 통지가 된다.</summary>
    procedure PassUp(const AData: TBytes); overload;
    procedure PassUp(AData: PByte; ACount: Integer); overload;
    /// <summary>받는 쪽이 끝났다고 위에 알린다. 맨 위가 부르면, 그때까지의 통지가 처리된 뒤 닫기가 시작된다.
    /// 답이 남은 프로토콜은 PeerFinished 에서 부르지 않고 두었다가 나중에 부른다.</summary>
    procedure PassEnd;
    /// <summary>맡은 것을 다 내보낸 뒤 닫는다. AEndMs 는 FIN 이 나간 뒤 상대의 끝을 기다리는 시간으로, 연결의 CloseMs 안에서
    /// 줄일 뿐이다. 0 이면 CloseMs 그대로다.</summary>
    procedure Close(AEndMs: Integer = 0);
    /// <summary>답을 하고 닫지만 상대는 아직 보내고 있다. 상대가 다 보내기 전에는 답을 읽지 않을 수 있으므로, FIN 을 보낸 뒤에
    ///   오는 것을 양에 상관없이 읽어 버린다: AQuietMs 동안 조용하거나(0 이면 보지 않음) 모두 ATotalMs 가 지나면 끊는다.</summary>
    procedure CloseDiscarding(AQuietMs, ATotalMs: Integer);
    procedure Fail(AKind: TNetFailure; const AText: string);
    /// <summary>0 이면 기한을 없앤다.</summary>
    procedure SetDeadline(AMs: Integer);
    /// <summary>지금까지 낸 바이트가 모두 시스템에 넘어가면 Flushed 를 한 번 부르게 한다. 보낼 것이 없으면 곧바로다. 닫기가
    /// 시작되면 붙잡은 것(Held)이 있는 프로토콜만 불리고, 나머지에게는 Closing 이 그 일을 대신한다. AOnPool 이면 Send 를 부른
    /// 스레드에서는 부르지 않고 묶음의 스레드에 넘긴다. 순서는 그대로다(압축처럼 오래 걸리는 몫).</summary>
    procedure AskFlushed(AOnPool: Boolean = False);
    /// <summary>이 프로토콜의 자리를 넘긴다. ARest 는 받았지만 아직 풀지 않은 바이트.</summary>
    procedure Become(ASuccessor: TNetProtocol; ARest: PByte; ACount: Integer);
    /// <summary>지금부터 이 프로토콜 바로 아래에 끼운다. 이 출력에 적은 바이트는 아직 거치지 않고, ARest 는
    /// 새 프로토콜이 처음 받는다.</summary>
    procedure InsertBelow(ALower: TNetProtocol; ARest: PByte; ACount: Integer);
    /// <summary>적힌 채 쓰이지 않은 것을 해제한다.</summary>
    procedure Discard;
  end;

  /// <summary>바이트 묶음 하나가 다 나갔을 때 밀린 양에서 뺄 것: 사용자가 준 것과 프로토콜이 스스로 낸 것.</summary>
  TSendCredit = record
    Plain: Integer;
    Own: Integer;
  end;

  /// <summary>암호화하는 층이 맺은 것. 글뿐이라 읽는 쪽은 그 층의 유닛을 몰라도 된다.</summary>
  TNetSecurity = record
    /// <summary>예: "TLS 1.3".</summary>
    Version: string;
    Cipher: string;
    /// <summary>ALPN 으로 고른 프로토콜. 없으면 빈 글.</summary>
    Alpn: string;
    /// <summary>클라이언트가 접속한 이름(SNI, 소문자). 없으면 빈 글.</summary>
    ServerName: string;
    /// <summary>앞선 연결을 이어받았는가(티켓).</summary>
    Resumed: Boolean;
    /// <summary>상대의 인증서. 내지 않았으면 모두 비어 있다.</summary>
    PeerSubject: string;
    PeerIssuer: string;
    /// <summary>주체 대체 이름의 글.</summary>
    PeerNames: string;
    /// <summary>SHA-256 지문(소문자 16진수).</summary>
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
    /// <summary>이 프로토콜 아래에 깐다. 연결에 걸기 전에만. 자신을 돌려준다.</summary>
    function Over(ALower: TNetProtocol): TNetProtocol;
    /// <summary>아래가 모두 준비된 뒤 한 번.</summary>
    procedure Started(var AOutput: TNetOutput); virtual;
    /// <summary>거짓인 동안 위의 프로토콜은 시작하지 않고, 연결됐다는 통지도 가지 않는다(핸드셰이크).</summary>
    function IsReady: Boolean; virtual;
    procedure Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput); virtual; abstract;
    /// <summary>위에서 보내는 바이트. ACode 는 보낸 쪽이 정한 번호. 기본은 그대로 내려보낸다.</summary>
    procedure Sending(const AData: TBytes; ACode: Integer; var AOutput: TNetOutput); virtual;
    /// <summary>Sending 으로 받았지만 아직 내보내지 않은 바이트 수.</summary>
    function Held: Integer; virtual;
    /// <summary>아래에서 받는 쪽이 끝났다. 기본은 PassEnd.</summary>
    procedure PeerFinished(var AOutput: TNetOutput); virtual;
    /// <summary>맡은 것이 다 나갔고 이제 FIN 이 나간다. 마지막으로 보낼 것을 적는다.</summary>
    procedure Closing(var AOutput: TNetOutput); virtual;
    /// <summary>AskFlushed 로 청한 때가 되었다: 이 프로토콜이 낸 바이트가 모두 시스템에 넘어갔고 아래에 붙잡힌 것도 없다. 다음 몫을
    /// 적고, 더 남았으면 다시 청한다. 붙잡은 것(Held)이 있으면 닫는 중에도 온다.</summary>
    procedure Flushed(var AOutput: TNetOutput); virtual;
    /// <summary>SetDeadline 으로 정한 때가 되었다. 준비되지 못한 채 연결의 준비 시한(ConnectMs)이 지났을 때도 불린다. 그때
    /// Fail 로 까닭을 적지 않으면 전송 층이 제 글로 끝낸다.</summary>
    procedure Expired(var AOutput: TNetOutput); virtual;
    procedure Closed(const AError: TNetError); virtual;
    /// <summary>암호화하는 층이면 참이고 무엇을 맺었는지 적는다. 준비된 뒤에, 연결의 줄 안에서만 부른다.</summary>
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
