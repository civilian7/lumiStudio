unit Net.Http.Client.Exchange;

{ The protocol at the top of a client's connection: one request at a time goes out, its answer is read and handed to
  the notice lane in pieces. It knows nothing of pools, redirects or bodies of requests: whoever sends says with the
  code of the bytes where a request begins. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Net.Types,
  Net.Protocol,
  Net.Http.Wire;
{$ENDREGION}

const
  { codes of TNetLink.Send, to be added }
  /// <summary>새 요청의 첫 바이트다. 그 전에 TExchangeLine 의 필드를 정해 둔다.</summary>
  SendBegins = 1;
  /// <summary>이 바이트를 맡은 뒤 enMore 사건을 달라.</summary>
  SendAsksMore = 2;
  /// <summary>빈 배열과 함께: 조용한 시간을 처음부터 다시 잰다.</summary>
  SendRestartsQuiet = 4;

  { codes of the notices }
  /// <summary>요청을 받을 준비가 되었다(TLS 와 터널까지).</summary>
  enReady = 1;
  /// <summary>응답의 조각: TAnswerNotice.</summary>
  enAnswer = 2;
  enMore = 3;
  /// <summary>요청이 나가 있는데 조용한 시간이 지났다. 정하는 것은 받는 쪽이다.</summary>
  enQuiet = 4;
  /// <summary>쉬는 시간이 지났다.</summary>
  enIdleOver = 5;

type
  /// <summary>연결 하나에 대해 보내는 쪽과 프로토콜이 함께 보는 것. 연결보다 오래 산다: 주인은 연결이 끝났다는
  /// 통지(OnDisconnected, OnConnectFailed) 뒤에 해제한다.</summary>
  TExchangeLine = class
  public
    { set by the sender before the bytes that begin a request; the protocol looks at them only then }
    /// <summary>요청의 번호. 0 은 쓰지 않는다.</summary>
    Serial: Int64;
    Method: string;
    QuietMs: Integer;
    IdleMs: Integer;

    { set by the protocol; to be read when the connection has ended }
    /// <summary>프로토콜이 맡은 마지막 요청의 번호. 다르면 그 요청은 한 바이트도 나가지 않았다.</summary>
    Passed: Int64;
    /// <summary>응답의 첫 바이트가 온 마지막 요청의 번호.</summary>
    Answered: Int64;
  end;

  TExchangeNotice = class(TNetNotice)
  public
    Line: TExchangeLine;
    Serial: Int64;
    /// <summary>낸 때(TDeadlineWheel.Now).</summary>
    MadeAt: Int64;
  end;

  /// <summary>한 번에 온 것에 든 응답의 조각. Data 는 chunk 를 푼 본문이다.</summary>
  TAnswerNotice = class(TExchangeNotice)
  public
    HasHead: Boolean;
    Head: TWireHead;
    Ended: Boolean;
    /// <summary>Ended 일 때: 응답이 깨끗이 끝났고 상대가 연결을 두겠다고 했다.</summary>
    Reusable: Boolean;
  end;

  TClientExchange = class(TNetProtocol)
  strict private
    const
      MaxHeadBytes = 1024 * 1024;
      { an endless row of 1xx answers would keep the time limits from ever ending the call }
      MaxInterims = 100;
    var
      FLine: TExchangeLine;
      FReader: TWireReader;
      FActive: Boolean;
      FSerial: Int64;
      FQuietMs: Integer;
      FIdleMs: Integer;
      FInterims: Integer;
      FKeepAlive: Boolean;
    procedure Tell(ACode: Integer; var AOutput: TNetOutput);
    procedure TakeEvents(var AOutput: TNetOutput);
  public
    constructor Create(ALine: TExchangeLine);
    destructor Destroy; override;
    procedure Started(var AOutput: TNetOutput); override;
    procedure Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput); override;
    procedure Sending(const AData: TBytes; ACode: Integer; var AOutput: TNetOutput); override;
    procedure PeerFinished(var AOutput: TNetOutput); override;
    procedure Expired(var AOutput: TNetOutput); override;
  end;

implementation

{$REGION 'uses'}
uses
  Net.Deadlines;
{$ENDREGION}

constructor TClientExchange.Create(ALine: TExchangeLine);
begin
  inherited Create;
  FLine := ALine;
  var Limits := TWireLimits.Standard;
  Limits.MaxHeadBytes := MaxHeadBytes;
  { the size of the head bounds the lines, and the body is measured where it is unpacked }
  Limits.MaxHeaderLines := 0;
  Limits.MaxBodyBytes := 0;
  FReader := TWireReader.Create(wsResponses, Limits);
end;

destructor TClientExchange.Destroy;
begin
  FReader.Free;
  inherited;
end;

procedure TClientExchange.Tell(ACode: Integer; var AOutput: TNetOutput);
begin
  var Notice := TExchangeNotice.Create(nkProtocol, nil, ACode);
  Notice.Line := FLine;
  Notice.Serial := FSerial;
  Notice.MadeAt := TDeadlineWheel.Now;
  AOutput.Emit(Notice);
end;

procedure TClientExchange.Started(var AOutput: TNetOutput);
begin
  FIdleMs := FLine.IdleMs;
  Tell(enReady, AOutput);
  AOutput.SetDeadline(FIdleMs);
end;

procedure TClientExchange.Sending(const AData: TBytes; ACode: Integer; var AOutput: TNetOutput);
begin
  if ACode and SendBegins <> 0 then
  begin
    FActive := True;
    FSerial := FLine.Serial;
    FQuietMs := FLine.QuietMs;
    FIdleMs := FLine.IdleMs;
    FInterims := 0;
    FReader.ExpectAnswerTo(FLine.Method);
    FLine.Passed := FSerial;
  end;

  if Length(AData) > 0 then
    AOutput.Send(AData);
  if FActive then
    AOutput.SetDeadline(FQuietMs);
  if ACode and SendAsksMore <> 0 then
    Tell(enMore, AOutput);
end;

{ what the reader found, joined into one notice }
procedure TClientExchange.TakeEvents(var AOutput: TNetOutput);
var
  Failure: TNetError;
begin
  Failure := TNetError.None;
  var Size := 0;
  for var I := 0 to FReader.EventCount - 1 do
    if FReader.Events[I].Kind = weBody then
      Inc(Size, FReader.Events[I].Count);

  var Notice := TAnswerNotice.Create(nkProtocol, nil, enAnswer);
  Notice.Line := FLine;
  Notice.Serial := FSerial;
  SetLength(Notice.Data, Size);
  var Used := 0;
  for var I := 0 to FReader.EventCount - 1 do
  begin
    var Event := FReader.Events[I];
    case Event.Kind of
      weHead:
        begin
          var Head := FReader.Heads[Event.HeadNo];
          if not Head.Interim then
          begin
            Notice.HasHead := True;
            Notice.Head := Head;
            FKeepAlive := Head.KeepAlive;
          end
          else
          begin
            Inc(FInterims);
            if FInterims > MaxInterims then
              Failure := TNetError.Make(nfProtocol, 'too many interim answers');
          end;
        end;
      weBody:
        begin
          Move(Event.Data^, Notice.Data[Used], Event.Count);
          Inc(Used, Event.Count);
        end;
      weEnd:
        Notice.Ended := True;
      weFailed:
        Failure := FReader.Failure.ToNetError;
    end;
    { what comes after the end was not asked for; it is not looked at }
    if Notice.Ended or not Failure.Ok then
      Break;
  end;
  SetLength(Notice.Data, Used);
  { the base counted the bytes when it was made without any }
  Inc(Notice.Cost, Used);

  if Notice.Ended then
  begin
    FActive := False;
    Notice.Reusable := FKeepAlive and FReader.Idle and not FReader.Paused and not FReader.Failed;
  end;
  if Notice.HasHead or Notice.Ended or (Used > 0) then
    AOutput.Emit(Notice)
  else
    Notice.Free;
  if not Failure.Ok then
    AOutput.Fail(Failure.Kind, Failure.Text);
end;

procedure TClientExchange.Received(AData: PByte; ACount: Integer; var AOutput: TNetOutput);
begin
  if ACount = 0 then
    Exit;
  if not FActive then
  begin
    { never read as the answer to the next request }
    AOutput.Fail(nfProtocol, 'bytes came that no request asked for');
    Exit;
  end;

  FLine.Answered := FSerial;
  FReader.Feed(AData, ACount);
  TakeEvents(AOutput);
  AOutput.SetDeadline(if FActive then FQuietMs else FIdleMs);
end;

procedure TClientExchange.PeerFinished(var AOutput: TNetOutput);
begin
  if not FActive then
  begin
    AOutput.Fail(nfClosed, 'closed by the peer');
    Exit;
  end;

  if FReader.Closed = wcCompleted then
  begin
    TakeEvents(AOutput);
    if AOutput.Ending = oeNone then
      AOutput.Fail(nfClosed, 'closed by the peer');
  end
  else
    AOutput.Fail(nfClosed, 'the connection was closed before the answer was complete');
end;

procedure TClientExchange.Expired(var AOutput: TNetOutput);
begin
  Tell(if FActive then enQuiet else enIdleOver, AOutput);
end;

end.
