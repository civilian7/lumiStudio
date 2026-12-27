{******************************************************************************}
{                                                                              }
{       HTTP 예외 로거 — OnRequestException chain + 자동 응답                   }
{                                                                              }
{******************************************************************************}
unit Net.HttpExceptionLogger;

(*
  라우터/미들웨어에서 발생한 예외를 로깅하고 표준화된 응답을 자동 전송.

    var ExcLog := THttpExceptionLogger.Create;
    ExcLog.OnLog := procedure(const Req: THttpRequest; const E: Exception)
      begin
        TLog.E('%s %s → %s: %s',
          [Req.Method, Req.Path, E.ClassName, E.Message]);
      end;
    ExcLog.AttachTo(Server);   // 서버를 시작하기 전에. 서버보다 오래 산다

  기본 동작(AutoRespond=True):
    - EHttpStatus(StatusCode 보유) → JSON 본문 `{"error": "..."}` + StatusCode
    - 그 외 → 500 + `{"error":"Internal Server Error"}` (메시지 노출 안 함)
    - 사용자 응답이 이미 전송됐으면 추가 응답 안 함

  AutoRespond=False 면 로깅만 수행 — 서버가 제 방식대로 답한다(500, 또는 EHttpStatus 의 상태와 글).

  서버의 OnFault 는 상태 없는 예외만 알려 주므로, 상태를 가진 예외까지 잡으려고 OnRequest 를 감싼다. OnRequest 가 있으면 서버가
  라우트의 본문 한도(THttpRoute.MaxBodyBytes)를 보지 않으므로 OnJudge 에서 대신 견준다. 주의: 그때는 서버의
  Options.MaxBodyBytes 가 먼저라, 라우트의 한도로 그보다 크게 허락할 수는 없다.
*)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Json,
  System.Rtti,

  Net.Http.Exchange,
  Net.Http.Server;
{$ENDREGION}

type
  TExceptionLogProc = reference to procedure(const ARequest: THttpRequest;
    const AException: Exception);

  /// <summary>HTTP 요청 처리 중 발생한 예외를 로그로 남긴다.</summary>
  THttpExceptionLogger = class
  strict private
    FPrevFault: THttpFaultEvent;
    FPrevJudge: THttpJudgeEvent;
    FPrevRequest: THttpHandler;
    FAttached: Boolean;
    FOnLog: TExceptionLogProc;
    FAutoRespond: Boolean;
    FExposeInternalError: Boolean;
    procedure Caught(AContext: THttpContext; AException: Exception);
  public
    constructor Create;
    /// <summary>서버의 OnRequest·OnFault·OnJudge 를 감싼다(기존 핸들러는 chain). 서버를 시작하기 전에 부른다.</summary>
    procedure AttachTo(const AServer: THttpServer);

    /// <summary>예외 발생 시 호출되는 사용자 로그 콜백.</summary>
    property OnLog: TExceptionLogProc read FOnLog write FOnLog;
    /// <summary>True 면 자동으로 표준 응답 전송(기본 True).</summary>
    property AutoRespond: Boolean read FAutoRespond write FAutoRespond default True;
    /// <summary>True 면 500 응답 본문에 예외 메시지 노출(기본 False — 보안상 권장 안 함).</summary>
    property ExposeInternalError: Boolean read FExposeInternalError
      write FExposeInternalError default False;
  end;

implementation

const
  { 이 요청에서 마지막으로 적은 예외(THttpContext.Items). 견주기만 하고 가리키지 않는다 }
  CaughtItem = 'exception-logger.caught';

{ THttpExceptionLogger }

constructor THttpExceptionLogger.Create;
begin
  inherited;
  FAutoRespond := True;
  FExposeInternalError := False;
end;

procedure THttpExceptionLogger.AttachTo(const AServer: THttpServer);
begin
  if (AServer = nil) then
    raise Exception.Create('AttachTo: server is nil');
  if AServer.Listening then
    raise Exception.Create('THttpExceptionLogger: attach before the server starts');
  if FAttached then
    raise Exception.Create('THttpExceptionLogger already attached');

  FPrevRequest := AServer.OnRequest;
  FPrevFault := AServer.OnFault;
  FPrevJudge := AServer.OnJudge;
  var LRouter := AServer.Router;

  AServer.OnRequest :=
    procedure(AContext: THttpContext)
    begin
      try
        if Assigned(FPrevRequest) then
          FPrevRequest(AContext)
        else
          LRouter.Handle(AContext);
      except
        on E: Exception do
        begin
          Caught(AContext, E);
          { 답하지 않기로 했으면 서버가 답한다 }
          if not AContext.Reply.Sent then
            raise;
        end;
      end;
    end;

  { OnRequest 밖의 것: 답이 나가기 직전과 끝난 뒤의 훅, 판정 }
  AServer.OnFault :=
    procedure(AContext: THttpContext; AFault: Exception)
    begin
      { OnRequest 에서 잡아 다시 던진 것은 이미 적었다 }
      var LCaught := AContext.Items[CaughtItem];
      if LCaught.IsEmpty or (LCaught.AsType<NativeUInt> <> NativeUInt(Pointer(AFault))) then
        Caught(AContext, AFault);
    end;

  if not Assigned(FPrevRequest) then
    AServer.OnJudge :=
      procedure(AContext: THttpContext; var AJudgement: THttpJudgement)
      begin
        var LLimit := LRouter.BodyLimitOf(AContext.Request);
        if LLimit >= 0 then
          AJudgement.MaxBodyBytes := LLimit;
        if Assigned(FPrevJudge) then
          FPrevJudge(AContext, AJudgement);
      end;
  FAttached := True;
end;

procedure THttpExceptionLogger.Caught(AContext: THttpContext; AException: Exception);
var
  LJson: TJsonObject;
  LStatus: Integer;
  LMsg: string;
begin
  AContext.Items[CaughtItem] := TValue.From<NativeUInt>(NativeUInt(Pointer(AException)));
  if Assigned(FOnLog) then
    try FOnLog(AContext.Request, AException); except end;

  // 기존(체인) 핸들러. 서버의 약속대로 상태 없는 예외만 준다. 그 안에서 답할 수도 있다.
  if Assigned(FPrevFault) and not (AException is EHttpStatus) then
    try FPrevFault(AContext, AException); except end;

  if not FAutoRespond or AContext.Reply.Sent then Exit;

  if (AException is EHttpStatus) then
  begin
    LStatus := EHttpStatus(AException).StatusCode;
    LMsg := AException.Message;
  end
  else
  begin
    LStatus := 500;
    if FExposeInternalError then
      LMsg := AException.ClassName + ': ' + AException.Message
    else
      LMsg := 'Internal Server Error';
  end;

  // 422 의 Validator 결과처럼 이미 JSON 인 경우엔 그대로 전달.
  if (LStatus <> 422) or not LMsg.StartsWith('{') then
  begin
    LJson := TJsonObject.Create;
    try
      LJson.S['error'] := LMsg;
      LJson.I['status'] := LStatus;
      LMsg := LJson.ToJSON;
    finally
      LJson.Free;
    end;
  end;

  // 처리기가 던지기 전에 적어 둔 것은 다른 본문의 것이다.
  var LReply := AContext.Reply;
  for var LName in ['Content-Encoding', 'Content-Disposition', 'Content-Range', 'ETag', 'Last-Modified', 'Cache-Control'] do
    LReply.Headers[LName] := '';
  LReply.Status := LStatus;
  LReply.ContentType := 'application/json; charset=utf-8';
  LReply.Json(LMsg);
end;

end.
