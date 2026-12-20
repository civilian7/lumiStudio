{******************************************************************************}
{                                                                              }
{       HTTP 예외 로거 — OnRequestException chain + 자동 응답                   }
{                                                                              }
{******************************************************************************}
unit Net.HttpExceptionLogger;

(*
  라우터/미들웨어에서 발생한 예외를 로깅하고 표준화된 응답을 자동 전송.

    var ExcLog := THttpExceptionLogger.Create;
    ExcLog.OnLog := procedure(const Req: IHttpRequest; const E: Exception)
      begin
        TLog.E('%s %s → %s: %s',
          [Req.Method, Req.Path, E.ClassName, E.Message]);
      end;
    ExcLog.AttachTo(Server);

  기본 동작(AutoRespond=True):
    - EHttpStatusException(StatusCode 보유) → JSON 본문 `{"error": "..."}` + StatusCode
    - 그 외 → 500 + `{"error":"Internal Server Error"}` (메시지 노출 안 함)
    - 사용자 응답이 이미 전송됐으면 추가 응답 안 함

  AutoRespond=False 면 로깅만 수행 — 호출자가 응답 직접 처리.
*)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Json,

  Net.HttpServer.Base,
  Net.HttpServer;
{$ENDREGION}

type
  TExceptionLogProc = reference to procedure(const ARequest: IHttpRequest;
    const AException: Exception);

  /// <summary>HTTP 요청 처리 중 발생한 예외를 로그로 남긴다.</summary>
  THttpExceptionLogger = class
  strict private
    FPrev: THttpRequestExceptionEvent;
    FAttached: Boolean;
    FOnLog: TExceptionLogProc;
    FAutoRespond: Boolean;
    FExposeInternalError: Boolean;
    procedure HookOnException(const Sender: TObject; const ARequest: IHttpRequest;
      const AResponse: IHttpResponse; const AException: Exception);
  public
    constructor Create;
    /// <summary>서버의 OnRequestException 핸들러로 등록(기존 핸들러는 chain).</summary>
    procedure AttachTo(const AServer: IHttpServer);

    /// <summary>예외 발생 시 호출되는 사용자 로그 콜백.</summary>
    property OnLog: TExceptionLogProc read FOnLog write FOnLog;
    /// <summary>True 면 자동으로 표준 응답 전송(기본 True).</summary>
    property AutoRespond: Boolean read FAutoRespond write FAutoRespond default True;
    /// <summary>True 면 500 응답 본문에 예외 메시지 노출(기본 False — 보안상 권장 안 함).</summary>
    property ExposeInternalError: Boolean read FExposeInternalError
      write FExposeInternalError default False;
  end;

implementation

{ THttpExceptionLogger }

constructor THttpExceptionLogger.Create;
begin
  inherited;
  FAutoRespond := True;
  FExposeInternalError := False;
end;

procedure THttpExceptionLogger.AttachTo(const AServer: IHttpServer);
begin
  if (AServer = nil) then
    raise Exception.Create('AttachTo: server is nil');
  if FAttached then
    raise Exception.Create('THttpExceptionLogger already attached');
  FPrev := AServer.OnRequestException;
  AServer.OnRequestException := HookOnException;
  FAttached := True;
end;

procedure THttpExceptionLogger.HookOnException(const Sender: TObject;
  const ARequest: IHttpRequest; const AResponse: IHttpResponse;
  const AException: Exception);
var
  LJson: TJsonObject;
  LStatus: Integer;
  LMsg: string;
begin
  // 사용자 로그 콜백 먼저(예외가 두 번 처리되지 않도록 안전).
  if Assigned(FOnLog) then
    try FOnLog(ARequest, AException); except end;

  // 기존(체인) 핸들러 호출(있으면). 그 안에서 응답을 보낼 수도 있음.
  if Assigned(FPrev) then
  begin
    try FPrev(Sender, ARequest, AResponse, AException); except end;
    if AResponse.Sent then Exit;   // 체인이 응답했으면 추가 안 함.
  end;

  if not FAutoRespond then Exit;
  if AResponse.Sent then Exit;

  if (AException is EHttpStatusException) then
  begin
    LStatus := EHttpStatusException(AException).StatusCode;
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

  // JSON 응답 — 422 의 Validator 결과처럼 이미 JSON 인 경우엔 그대로 전달.
  if (LStatus = 422) and (Length(LMsg) > 0) and (LMsg[1] = '{') then
  begin
    AResponse.StatusCode := LStatus;
    AResponse.Header['Content-Type'] := 'application/json; charset=utf-8';
    AResponse.Send(TEncoding.UTF8.GetBytes(LMsg));
    Exit;
  end;

  LJson := TJsonObject.Create;
  try
    LJson.S['error'] := LMsg;
    LJson.I['status'] := LStatus;
    AResponse.StatusCode := LStatus;
    AResponse.Header['Content-Type'] := 'application/json; charset=utf-8';
    AResponse.Send(TEncoding.UTF8.GetBytes(LJson.ToJSON));
  finally
    LJson.Free;
  end;
end;

end.
