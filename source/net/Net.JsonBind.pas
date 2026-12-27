{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       JSON 바인딩 헬퍼 — HTTP 요청본문/MCP args ↔ 레코드/클래스(System.JsonMapper) }
{                                                                              }
{******************************************************************************}
unit Net.JsonBind;

(*
  core 의 System.JsonMapper(RTTI ↔ JSON) 위에, 소켓 측 편의 바인딩을 제공한다.

  HTTP:
    procedure(AContext: THttpContext)                        // 라우트 예
    var LDto := TJsonBind.Body<TLoginDto>(AContext.Request); // 본문 JSON → T
    ...
    TJsonBind.Send<TUserDto>(AContext.Reply, LUser);         // T → JSON 응답

  MCP 도구 핸들러(AArgs: TJsonObject):
    var LArgs := TJsonBind.FromArgs<TAddArgs>(AArgs);       // args → T(nil 허용)
*)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,

  System.Json,
  System.JsonMapper,
  Net.Http.Exchange;
{$ENDREGION}

type
  /// <summary>JSON ↔ 레코드/클래스 바인딩 헬퍼(HTTP/MCP).</summary>
  TJsonBind = class
  public
    /// <summary>HTTP 요청 본문(JSON) → T. 본문이 객체가 아니면 EJsonMap.</summary>
    class function  Body<T>(const ARequest: THttpRequest): T; static;
    /// <summary>TJsonObject(MCP 도구 args 등) → T. AArgs=nil 이면 빈 객체로 간주.</summary>
    class function  FromArgs<T>(const AArgs: TJsonObject): T; static;
    /// <summary>T → JSON 응답(application/json, 상태코드 기본 200).</summary>
    class procedure Send<T>(const AReply: THttpReply; const AValue: T; const AStatus: Integer = 200); static;
    /// <summary>HTTP 요청 본문(JSON) → T. 실패 시 False(예외 없음).</summary>
    class function  TryBody<T>(const ARequest: THttpRequest; out AValue: T): Boolean; static;
  end;

  /// <summary>HTTP 요청 본문을 UTF-8 문자열로 읽는다(본문 없음→'').</summary>
  function ReadRequestBody(const ARequest: THttpRequest): string;

implementation

function ReadRequestBody(const ARequest: THttpRequest): string;
const
  // JSON 바인딩 본문 상한. 4MB 면 JSON RPC 패턴 충분.
  JSON_BODY_HARD_CAP = 4 * 1024 * 1024;
begin
  if (Length(ARequest.Body) > JSON_BODY_HARD_CAP) then
    Exit('');

  Result := ARequest.BodyText;
end;

{ TJsonBind }

class function TJsonBind.Body<T>(const ARequest: THttpRequest): T;
var
  LStr: string;
begin
  LStr := Trim(ReadRequestBody(ARequest));
  if (LStr = '') then
    raise EJsonMap.Create('요청 본문이 비어 있습니다');

  Result := TJsonMapper.FromJson<T>(LStr);
end;

class function TJsonBind.TryBody<T>(const ARequest: THttpRequest; out AValue: T): Boolean;
begin
  Result := True;
  try
    AValue := Body<T>(ARequest);
  except
    AValue := Default(T);
    Result := False;
  end;
end;

class procedure TJsonBind.Send<T>(const AReply: THttpReply; const AValue: T; const AStatus: Integer);
begin
  // 레코드이지만 요청의 응답을 가리킬 뿐이다: 사본에 적어도 같은 응답이다.
  var LReply := AReply;
  LReply.Status := AStatus;
  LReply.Json(TJsonMapper.ToJsonString<T>(AValue));
end;

class function TJsonBind.FromArgs<T>(const AArgs: TJsonObject): T;
var
  LEmpty: TJsonObject;
begin
  if (AArgs <> nil) then
    Exit(TJsonMapper.FromJson<T>(AArgs));

  LEmpty := TJsonObject.Create;
  try
    Result := TJsonMapper.FromJson<T>(LEmpty);
  finally
    LEmpty.Free;
  end;
end;

end.
