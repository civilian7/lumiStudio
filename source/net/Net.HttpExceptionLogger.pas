{******************************************************************************}
{                                                                              }
{       HTTP exception logger: OnRequestException chain + automatic response                   }
{                                                                              }
{******************************************************************************}
unit Net.HttpExceptionLogger;

(*
  Logs exceptions raised in the router/middleware and automatically sends a standardized response.

    var ExcLog := THttpExceptionLogger.Create;
    ExcLog.OnLog := procedure(const Req: THttpRequest; const E: Exception)
      begin
        TLog.E('%s %s → %s: %s',
          [Req.Method, Req.Path, E.ClassName, E.Message]);
      end;
    ExcLog.AttachTo(Server);   // before starting the server. Outlives the server

  Default behavior (AutoRespond=True):
    - EHttpStatus (has StatusCode) → JSON body `{"error": "..."}` + StatusCode
    - Others → 500 + `{"error":"Internal Server Error"}` (message not exposed)
    - No additional response if the user response has already been sent

  With AutoRespond=False it only logs, and the server answers its own way (500, or the status and text of
  EHttpStatus).

  The server's OnFault only reports exceptions without a status, so OnRequest is wrapped to catch those with a status
  too. When there is an OnRequest the server does not look at the route body limit (THttpRoute.MaxBodyBytes), so it is
  compared in OnJudge instead. Warning: in that case the server's Options.MaxBodyBytes comes first, so a route limit
  cannot allow more than that.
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

  /// <summary>Logs exceptions raised while handling HTTP requests.</summary>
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
    /// <summary>Wraps the server's OnRequest, OnFault and OnJudge (existing handlers are chained). Call before starting the server.</summary>
    procedure AttachTo(const AServer: THttpServer);

    /// <summary>User log callback called when an exception occurs.</summary>
    property OnLog: TExceptionLogProc read FOnLog write FOnLog;
    /// <summary>If True, sends the standard response automatically (default True).</summary>
    property AutoRespond: Boolean read FAutoRespond write FAutoRespond default True;
    /// <summary>If True, exposes the exception message in the 500 response body (default False, not recommended for security).</summary>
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
