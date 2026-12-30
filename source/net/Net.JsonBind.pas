{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       JSON binding helpers: HTTP request body / MCP args ↔ record/class (System.JsonMapper) }
{                                                                              }
{******************************************************************************}
unit Net.JsonBind;

(*
  Provides convenient socket-side binding on top of core's System.JsonMapper (RTTI ↔ JSON).

  HTTP:
    procedure(AContext: THttpContext)                        // route example
    var LDto := TJsonBind.Body<TLoginDto>(AContext.Request); // body JSON → T
    ...
    TJsonBind.Send<TUserDto>(AContext.Reply, LUser);         // T → JSON response

  MCP tool handler (AArgs: TJsonObject):
    var LArgs := TJsonBind.FromArgs<TAddArgs>(AArgs);       // args → T (nil allowed)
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
  /// <summary>JSON ↔ record/class binding helpers (HTTP/MCP).</summary>
  TJsonBind = class
  public
    /// <summary>HTTP request body (JSON) → T. EJsonMap if the body is not an object.</summary>
    class function  Body<T>(const ARequest: THttpRequest): T; static;
    /// <summary>TJsonObject (MCP tool args etc.) → T. AArgs=nil is treated as an empty object.</summary>
    class function  FromArgs<T>(const AArgs: TJsonObject): T; static;
    /// <summary>T → JSON response (application/json, status code 200 by default).</summary>
    class procedure Send<T>(const AReply: THttpReply; const AValue: T; const AStatus: Integer = 200); static;
    /// <summary>HTTP request body (JSON) → T. False on failure (no exception).</summary>
    class function  TryBody<T>(const ARequest: THttpRequest; out AValue: T): Boolean; static;
  end;

  /// <summary>Reads the HTTP request body as a UTF-8 string (no body → '').</summary>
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
