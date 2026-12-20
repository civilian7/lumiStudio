{******************************************************************************}
{                                                                              }
{       System.Ipc.JsonRpc — JSON-RPC 2.0 봉투 계층                                 }
{                                                                              }
{******************************************************************************}
unit System.Ipc.JsonRpc;

(*
  JSON-RPC 2.0 요청 한 건을 받아 응답 한 건을 돌려준다.

  주의: 이 유닛은 <b>봉투</b>만 안다 — 파이프도 소켓도 서비스도 모른다. 운반은 호출자가
    준다(System.Ipc.Pipe 든 표준입출력이든 무엇이든).

    요청   {"jsonrpc":"2.0","method":"status","id":1}
    응답   {"jsonrpc":"2.0","result":{…},"id":1}
    오류   {"jsonrpc":"2.0","error":{"code":-32601,"message":"…"},"id":1}
    알림   {"jsonrpc":"2.0","method":"log","params":{…}}      ← id 키 자체가 없다, 응답 없음

  주의: <b>「id 가 null」과 「id 키가 없음」은 다른 것이다.</b> 규격이 알림으로 치는 것은
    <b>키가 없는</b> 쪽뿐이고, {"id":null} 은 <b>id 가 null 인 요청</b>이라 응답해야 한다.
    응답의 id 는 REQUIRED 이므로(§5) 알아내지 못한 경우에도 "id":null 을 싣는다 —
    싣지 않으면 표준 클라이언트가 상관을 못 맞춰 그 응답을 버린다.

  사용:
    var LRpc := TJsonRpcDispatcher.Create;
    LRpc.RegisterMethod('status',
      procedure(const AParams, AResult: TJsonObject)
      begin
        AResult.S['state'] := 'running';
      end);
    var LResponse := LRpc.ProcessMessage(LRequestJson);   // 알림이면 빈 문자열
*)

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.SyncObjs,
  System.Generics.Collections,
  System.Json;
{$ENDREGION}

const
  /// <summary>이 봉투가 말하는 규격 판번호.</summary>
  SC_JSONRPC_VERSION = '2.0';

  /// <summary>보낸 것이 올바른 JSON 이 아니다.</summary>
  SC_JSONRPC_PARSE_ERROR = -32700;
  /// <summary>JSON 이기는 한데 요청 객체가 아니다(규격 위반·배치 등).</summary>
  SC_JSONRPC_INVALID_REQUEST = -32600;
  /// <summary>그런 메서드가 없다.</summary>
  SC_JSONRPC_METHOD_NOT_FOUND = -32601;
  /// <summary>인자가 규격에 맞지 않는다.</summary>
  SC_JSONRPC_INVALID_PARAMS = -32602;
  /// <summary>처리 도중 우리 쪽에서 난 오류.</summary>
  SC_JSONRPC_INTERNAL_ERROR = -32603;

type
  /// <summary>
  ///   처리기가 던지면 그 <see cref="Code"/> 그대로 JSON-RPC error 가 되는 예외.
  ///   이 타입이 아닌 예외는 전부 <c>-32603</c> 으로 접힌다.
  /// </summary>
  /// <remarks>
  ///   주의: <see cref="Data"/> 는 <c>error.data</c> 로 실린다 — 사람이 읽는 <c>message</c> 와
  ///   달리 <b>기계가 갈래를 타는 값</b>을 여기에 둔다(정수 코드로는 담기지 않는 도메인
  ///   사유 따위). 비어 있으면 <c>data</c> 를 아예 넣지 않는다.
  ///   <para>주의: <b>이 예외의 <c>Message</c> 만 와이어로 나간다.</b> 그 밖의 예외는
  ///   <c>-32603</c> + <b>뭉갠 글</b>이 되고 원문은 로그로만 간다 — 채널은 인증된 사용자
  ///   누구나 열 수 있어서다. 그러니 여기 담는 글에도 경로·연결 문자열·개인정보를
  ///   싣지 않는다.</para>
  /// </remarks>
  EJsonRpcError = class(Exception)
  strict private
    FCode: Integer;
    FData: string;
  public
    /// <summary>코드와 사람이 읽을 메시지로 만든다.</summary>
    /// <param name="ACode">JSON-RPC 오류 코드.</param>
    /// <param name="AMessage">사람이 읽을 메시지.</param>
    /// <param name="AData">기계용 부가 값. 비면 <c>error.data</c> 를 넣지 않는다.</param>
    constructor Create(const ACode: Integer; const AMessage: string; const AData: string = '');

    /// <summary>JSON-RPC 오류 코드.</summary>
    property Code: Integer read FCode;
    /// <summary><c>error.data</c> 에 실을 기계용 부가 값.</summary>
    property Data: string read FData;
  end;

  /// <summary>메서드 하나를 처리한다.</summary>
  /// <remarks>
  ///   주의: <c>AParams</c> 는 <b>nil 일 수 있다</b>(인자가 없거나 객체가 아닐 때).
  ///   <c>AResult</c> 는 이미 만들어져 있으므로 채우기만 한다 — 해제하지 않는다.
  ///   주의: <b>부르는 스레드는 운반 계층이 정한다</b>. VCL 을 직접 만지지 않는다.
  /// </remarks>
  TJsonRpcMethodProc = reference to procedure(const AParams: TJsonObject;
    const AResult: TJsonObject);

  /// <summary>등록되지 않은 메서드를 앱이 가로챌 자리.</summary>
  /// <remarks>처리했으면 True 를 돌려준다. False 면 <c>-32601</c> 로 답한다.</remarks>
  TJsonRpcUnknownProc = reference to function(const AMethod: string;
    const AParams: TJsonObject; const AResult: TJsonObject): Boolean;

  /// <summary>
  ///   JSON-RPC 2.0 요청 문자열 하나를 받아 응답 문자열 하나를 돌려주는 봉투.
  /// </summary>
  /// <remarks>
  ///   주의: <b>배치(최상위 배열) 요청은 지원하지 않는다</b> — 명시적으로 정한 것이다.
  ///   배열이 오면 <c>-32600</c> 으로 답한다. 제어 채널은 요청이 드물고 짧아
  ///   묶어 보낼 이유가 없는데, 배치를 받으면 「부분 실패를 어떻게 돌려주는가」라는
  ///   문제가 통째로 따라온다.
  ///   <para>주의: <b>위치 인자(배열 <c>params</c>)도 지원하지 않는다</b> — 그때
  ///   <c>AParams</c> 는 nil 로 넘어간다. 이름 있는 인자만 쓴다.</para>
  ///   <para>주의: 등록·해제·조회는 잠금 아래에서 하지만 <b>처리기 호출은 잠금 밖</b>이다 —
  ///   처리기가 오래 걸려도 다른 스레드의 등록을 막지 않는다. 그래서 여러 스레드가
  ///   동시에 <see cref="ProcessMessage"/> 를 불러도 된다.</para>
  /// </remarks>
  TJsonRpcDispatcher = class
  strict private
    FLock: TCriticalSection;
    FMethods: TDictionary<string, TJsonRpcMethodProc>;

    FOnUnknownMethod: TJsonRpcUnknownProc;
    function  BuildErrorText(const ARequest: TJsonObject; const ACode: Integer;
      const AMessage: string; const AData: string): string;
    function  FindMethod(const AName: string; out AProc: TJsonRpcMethodProc): Boolean;
    function  GetOnUnknownMethod: TJsonRpcUnknownProc;
    procedure SetOnUnknownMethod(const AValue: TJsonRpcUnknownProc);
    function  InvokeNotification(const AMethod: string; const AParams: TJsonObject): string;
    function  InvokeRequest(const ARequest: TJsonObject; const AMethod: string;
      const AParams: TJsonObject): string;
  public
    constructor Create;
    destructor  Destroy; override;

    /// <summary>요청 문자열 하나를 처리해 응답 문자열을 돌려줍니다.</summary>
    /// <param name="ARequestJson">받은 JSON 한 건. 깨져 있어도 됩니다.</param>
    /// <returns>
    ///   보낼 응답 JSON. <b>알림이거나 빈 입력이면 빈 문자열</b>이며 이때는 아무것도
    ///   보내지 않습니다.
    /// </returns>
    /// <remarks>
    ///   주의: <b>예외를 내보내지 않습니다</b> — 무엇이 오든 응답(또는 빈 문자열)으로 답합니다.
    ///   처리기가 던진 예외도 <c>error</c> 로 접힙니다(<see cref="EJsonRpcError"/> 는
    ///   자기 코드로, 그 밖은 <c>-32603</c>). 파이프·소켓은 아무나 보낼 수 있으므로
    ///   <b>깨진 입력이 정상 경로</b>입니다.
    ///   <para>주의: <b>알림은 <c>id</c> 키가 <u>없는</u> 것뿐</b>입니다. <c>{"id":null}</c> 은
    ///   알림이 아니라 <b><c>id</c> 가 null 인 요청</b>이므로 <c>"id":null</c> 을 실어
    ///   답합니다.</para>
    ///   <para>주의: 파싱이 실패하거나 요청이 규격에 맞지 않아 <c>id</c> 를 알아내지 못하면
    ///   <b><c>"id":null</c></b> 을 실어 답합니다 — 규격이 응답의 <c>id</c> 를 REQUIRED 로
    ///   두기 때문입니다(§5).</para>
    /// </remarks>
    function  ProcessMessage(const ARequestJson: string): string;

    /// <summary>그 이름의 메서드가 등록돼 있는지 봅니다.</summary>
    /// <param name="AName">메서드 이름(대소문자를 가립니다).</param>
    /// <returns>있으면 True.</returns>
    function  HasMethod(const AName: string): Boolean;

    /// <summary>등록된 메서드 이름을 모두 돌려줍니다.</summary>
    /// <returns>이름 배열. 순서는 정해져 있지 않습니다.</returns>
    function  MethodNames: TArray<string>;

    /// <summary>메서드를 등록합니다. 같은 이름이 있으면 덮어씁니다.</summary>
    /// <param name="AName">메서드 이름. 빈 문자열이면 아무 일도 하지 않습니다.</param>
    /// <param name="AProc">처리기. nil 이면 아무 일도 하지 않습니다.</param>
    procedure RegisterMethod(const AName: string; const AProc: TJsonRpcMethodProc);

    /// <summary>등록을 지웁니다.</summary>
    /// <param name="AName">지울 메서드 이름.</param>
    procedure UnregisterMethod(const AName: string);

    /// <summary>등록되지 않은 메서드를 가로챌 자리. nil 이면 <c>-32601</c> 로 답합니다.</summary>
    /// <remarks>주의: 알림(<c>id</c> 없음)도 여기로 온다 — 그때 <c>AResult</c> 는 버려진다.</remarks>
    property OnUnknownMethod: TJsonRpcUnknownProc read GetOnUnknownMethod write SetOnUnknownMethod;
  end;

/// <summary>요청의 <c>id</c> 를 <b>형을 보존해</b> 응답으로 옮깁니다.</summary>
/// <param name="ASrc">요청 객체. <b>nil 이어도 됩니다</b>(파싱 실패).</param>
/// <param name="ADest">응답 객체.</param>
/// <remarks>
///   주의: JSON-RPC 는 <b>받은 <c>id</c> 를 그 형 그대로</b> 돌려줄 것을 요구한다 —
///   숫자를 문자열로 돌려주면 규격 위반이고, 클라이언트가 상관을 잃는다.
///   <para>주의: <b>응답의 <c>id</c> 는 REQUIRED 다</b>(§5). 그래서 <c>ASrc</c> 가 nil 이거나
///   <c>id</c> 키가 없거나 돌려줄 수 없는 형(객체·배열)이면 <b><c>"id":null</c></b> 을
///   넣는다 — 넣지 않으면 표준 클라이언트가 상관을 못 맞춰 그 응답을 버린다.</para>
///   <para>주의: <c>System.Json</c> 에서 <c>null</c> 을 쓰는 길은 <c>O['id'] := nil</c> 이다
///   (내부적으로 jdtObject + nil 이고 직렬화가 <c>null</c> 을 낸다 — 실측 확인).</para>
/// </remarks>
procedure SCJsonRpcCopyId(const ASrc, ADest: TJsonObject);

/// <summary>응답 객체를 오류 응답으로 만듭니다.</summary>
/// <param name="ADest">채울 응답 객체.</param>
/// <param name="ACode">오류 코드.</param>
/// <param name="AMessage">사람이 읽을 메시지.</param>
/// <param name="AData">기계용 부가 값. 비면 넣지 않습니다.</param>
/// <remarks>
///   주의: <c>result</c> 를 <b>먼저 지운다</b> — <c>result</c> 와 <c>error</c> 가 함께 있으면
///   규격 위반이다. 처리기가 이미 결과를 절반쯤 채운 뒤 예외를 던지는 일이 있으므로
///   이 순서가 필요하다.
/// </remarks>
procedure SCJsonRpcSetError(const ADest: TJsonObject; const ACode: Integer;
  const AMessage: string; const AData: string = '');

/// <summary>알림(응답 없는 요청) 한 건을 JSON 문자열로 만듭니다.</summary>
/// <param name="AMethod">알림 이름.</param>
/// <param name="AParams">실을 인자. nil 이면 <c>params</c> 를 넣지 않습니다.</param>
/// <returns>보낼 JSON 문자열.</returns>
/// <remarks>주의: <c>AParams</c> 는 <b>복사</b>된다 — 이 함수가 그 객체를 소유하지 않는다.</remarks>
function SCJsonRpcBuildNotification(const AMethod: string; const AParams: TJsonObject = nil): string;

implementation

{$REGION 'uses'}
uses
  System.JsonHelpers,
  System.Log;
{$ENDREGION}

{$REGION 'EJsonRpcError'}

constructor EJsonRpcError.Create(const ACode: Integer; const AMessage: string;
  const AData: string);
begin
  inherited Create(AMessage);

  FCode := ACode;
  FData := AData;
end;

{$ENDREGION}

procedure SCJsonRpcCopyId(const ASrc, ADest: TJsonObject);
begin
  // 주의: Contains 로 가른다 — Types 로는 「키 없음」과 「null」이 갈리지 않는 것처럼 보인다.
  //   (System.Json 은 파싱한 null 을 jdtObject+nil 로 담고, 없는 키는 jdtNone 이다.)
  if not Assigned(ASrc) or not ASrc.Contains('id') then
  begin
    ADest.O['id'] := nil;

    Exit;
  end;

  case ASrc.Types['id'] of
    jdtString:
      begin
        ADest.S['id'] := ASrc.S['id'];
      end;
    jdtInt:
      begin
        ADest.I['id'] := ASrc.I['id'];
      end;
    jdtLong:
      begin
        ADest.L['id'] := ASrc.L['id'];
      end;
    jdtULong:
      begin
        ADest.U['id'] := ASrc.U['id'];
      end;
    // 주의: 실수·불리언 id 는 규격이 권하지 않지만 <b>온 대로 돌려준다</b> — 우리가 형을
    //   바꾸면 클라이언트가 자기 요청과 짝을 맞추지 못한다. 판정은 보낸 쪽 몫이다.
    jdtFloat:
      begin
        ADest.F['id'] := ASrc.F['id'];
      end;
    jdtBool:
      begin
        ADest.B['id'] := ASrc.B['id'];
      end;
  else
    // null·객체·배열 — 그대로 실을 수 없으니 null 로 답한다(응답의 id 는 REQUIRED 다).
    ADest.O['id'] := nil;
  end;
end;

procedure SCJsonRpcSetError(const ADest: TJsonObject; const ACode: Integer;
  const AMessage: string; const AData: string);
begin
  if ADest.Contains('result') then
  begin
    ADest.Remove('result');
  end;

  var LError := ADest.O['error'];
  LError.I['code'] := ACode;
  LError.S['message'] := AMessage;
  if (AData <> '') then
  begin
    LError.S['data'] := AData;
  end;
end;

function SCJsonRpcBuildNotification(const AMethod: string; const AParams: TJsonObject): string;
begin
  var LMessage := TJsonObject.Create;
  try
    LMessage.S['jsonrpc'] := SC_JSONRPC_VERSION;
    LMessage.S['method'] := AMethod;
    if Assigned(AParams) then
    begin
      LMessage.O['params'].Assign(AParams);
    end;

    Result := LMessage.ToJSON;
  finally
    LMessage.Free;
  end;
end;

{$REGION 'TJsonRpcDispatcher'}

constructor TJsonRpcDispatcher.Create;
begin
  inherited Create;

  FLock := TCriticalSection.Create;
  FMethods := TDictionary<string, TJsonRpcMethodProc>.Create;
end;

destructor TJsonRpcDispatcher.Destroy;
begin
  FreeAndNil(FMethods);
  FreeAndNil(FLock);

  inherited;
end;

function TJsonRpcDispatcher.BuildErrorText(const ARequest: TJsonObject; const ACode: Integer;
  const AMessage: string; const AData: string): string;
begin
  var LResponse := TJsonObject.Create;
  try
    LResponse.S['jsonrpc'] := SC_JSONRPC_VERSION;

    // 주의: ARequest 가 nil 이어도 부른다 — 그때는 "id":null 이 실린다. 오류 응답에서
    //   id 를 빼면 규격 위반이고 클라이언트가 그 응답을 버린다.
    SCJsonRpcCopyId(ARequest, LResponse);

    SCJsonRpcSetError(LResponse, ACode, AMessage, AData);
    Result := LResponse.ToJSON;
  finally
    LResponse.Free;
  end;
end;

function TJsonRpcDispatcher.ProcessMessage(const ARequestJson: string): string;
begin
  Result := '';
  if (Trim(ARequestJson) = '') then
  begin
    Exit;
  end;

  // 주의: 파싱 실패가 정상 경로다. 손으로 try..except 를 적지 않고 헬퍼를 쓴다 —
  //   TryParseObj 는 실패해도, 객체가 아니어도 nil 이다.
  var LRequest := TJsonHelper.TryParseObj(ARequestJson);
  if not Assigned(LRequest) then
  begin
    // 객체가 아니었을 뿐인지, 아예 JSON 이 아니었는지를 여기서 가른다.
    // 주의: 배열이면 배치 요청이다 — 지원하지 않으므로 -32600 이다.
    var LBatch := TJsonHelper.TryParseArr(ARequestJson);
    if Assigned(LBatch) then
    begin
      LBatch.Free;
      Exit(BuildErrorText(nil, SC_JSONRPC_INVALID_REQUEST,
        '배치(배열) 요청은 지원하지 않습니다.', ''));
    end;

    // 주의: 파싱이 실패했으면 id 를 알 수 없다 — id 없는 -32700 이다.
    Exit(BuildErrorText(nil, SC_JSONRPC_PARSE_ERROR, 'JSON 을 해석하지 못했습니다.', ''));
  end;

  try
    if (LRequest.Types['jsonrpc'] <> jdtString) or (LRequest.S['jsonrpc'] <> SC_JSONRPC_VERSION) then
    begin
      Exit(BuildErrorText(LRequest, SC_JSONRPC_INVALID_REQUEST,
        Format('jsonrpc 필드가 "%s" 여야 합니다.', [SC_JSONRPC_VERSION]), ''));
    end;

    if (LRequest.Types['method'] <> jdtString) or (LRequest.S['method'] = '') then
    begin
      Exit(BuildErrorText(LRequest, SC_JSONRPC_INVALID_REQUEST,
        'method 는 비어 있지 않은 문자열이어야 합니다.', ''));
    end;

    var LMethod := LRequest.S['method'];

    // 주의: 이름 있는 인자만 받는다. 배열(위치 인자)·원시값은 nil 로 넘긴다.
    var LParams: TJsonObject := nil;
    if (LRequest.Types['params'] = jdtObject) then
    begin
      LParams := LRequest.O['params'];
    end;

    // 주의: 알림 판별식 — method 가 있고 <b>id 키 자체가 없으면</b> 알림이다.
    //   {"id":null} 은 알림이 아니다(규격 §4.1) — 그것은 id 가 null 인 <b>요청</b>이라
    //   "id":null 을 실어 응답해야 한다. Contains 로 물어야 이 둘이 갈린다.
    if not LRequest.Contains('id') then
    begin
      Exit(InvokeNotification(LMethod, LParams));
    end;

    Result := InvokeRequest(LRequest, LMethod, LParams);
  finally
    LRequest.Free;
  end;
end;

function TJsonRpcDispatcher.FindMethod(const AName: string; out AProc: TJsonRpcMethodProc): Boolean;
begin
  FLock.Enter;
  try
    Result := FMethods.TryGetValue(AName, AProc);
  finally
    FLock.Leave;
  end;
end;

function TJsonRpcDispatcher.GetOnUnknownMethod: TJsonRpcUnknownProc;
begin
  // 주의: 인터페이스 참조라 읽기·쓰기가 겹치면 참조 카운트가 어긋난다 — 등록과 같은 잠금 아래에서 다룬다.
  FLock.Enter;
  try
    Result := FOnUnknownMethod;
  finally
    FLock.Leave;
  end;
end;

procedure TJsonRpcDispatcher.SetOnUnknownMethod(const AValue: TJsonRpcUnknownProc);
begin
  FLock.Enter;
  try
    FOnUnknownMethod := AValue;
  finally
    FLock.Leave;
  end;
end;

function TJsonRpcDispatcher.HasMethod(const AName: string): Boolean;
begin
  FLock.Enter;
  try
    Result := FMethods.ContainsKey(AName);
  finally
    FLock.Leave;
  end;
end;

function TJsonRpcDispatcher.InvokeNotification(const AMethod: string;
  const AParams: TJsonObject): string;
begin
  // 알림에는 돌려줄 것이 없다 — 처리기를 부르되 결과도 예외도 버린다.
  Result := '';

  var LProc: TJsonRpcMethodProc;
  var LFound := FindMethod(AMethod, LProc);
  var LUnknown: TJsonRpcUnknownProc := nil;
  if not LFound then
  begin
    // 등록되지 않은 알림도 요청과 같이 앱이 가로챌 수 있다.
    LUnknown := GetOnUnknownMethod();
    if not Assigned(LUnknown) then
    begin
      Exit;
    end;
  end;

  var LDiscard := TJsonObject.Create;
  try
    try
      if LFound then
        LProc(AParams, LDiscard)
      else
        LUnknown(AMethod, AParams, LDiscard);
    except
      // 주의: 알릴 곳이 없다. 여기서 올리면 운반 계층의 워커 스레드로 새어 나가고,
      //   그 스레드가 죽으면 채널만 조용히 멈춘 채 겉보기 멀쩡해진다.
    end;
  finally
    LDiscard.Free;
  end;
end;

function TJsonRpcDispatcher.InvokeRequest(const ARequest: TJsonObject; const AMethod: string;
  const AParams: TJsonObject): string;
begin
  var LResponse := TJsonObject.Create;
  try
    LResponse.S['jsonrpc'] := SC_JSONRPC_VERSION;
    SCJsonRpcCopyId(ARequest, LResponse);

    try
      var LProc: TJsonRpcMethodProc;
      if FindMethod(AMethod, LProc) then
      begin
        LProc(AParams, LResponse.O['result']);
      end
      else
      begin
        var LHandled := False;

        // 주의: 타입을 적어 선언한다 — 인라인 추론(`var X := FOnUnknownMethod`)은 이름만 쓴
        //   것을 <b>호출</b>로 읽어 E2035 가 난다(reference to function 이라서다).
        var LUnknown: TJsonRpcUnknownProc := GetOnUnknownMethod();
        if Assigned(LUnknown) then
        begin
          LHandled := LUnknown(AMethod, AParams, LResponse.O['result']);
        end;

        if not LHandled then
        begin
          SCJsonRpcSetError(LResponse, SC_JSONRPC_METHOD_NOT_FOUND,
            Format('그런 메서드가 없습니다: %s', [AMethod]), '');
        end;
      end;
    except
      // 주의: 우리 예외는 자기 코드로, 그 밖은 -32603 으로 접는다. 앱이 재정의한 처리에서
      //   난 예외가 여기를 넘어가면 운반 계층의 워커 스레드로 새어 나간다.
      on E: EJsonRpcError do
      begin
        SCJsonRpcSetError(LResponse, E.Code, E.Message, E.Data);
      end;
      on E: Exception do
      begin
        // 주의: <b>와이어에는 뭉갠 글만 낸다.</b> 앱 예외 메시지에는 파일 경로·연결 문자열·
        //   질의문이 섞여 들어오는데, 이 채널은 인증된 사용자 누구나 열 수 있다 —
        //   예외 원문을 그대로 실으면 그 전부가 아무에게나 간다.
        //   상세는 로그로만 남긴다(로그는 관리자만 읽는다).
        try
          TLog.Instance.Error(Format('JSON-RPC 처리기 예외 [%s]: %s: %s',
            [AMethod, E.ClassName, E.Message]), 'IPC');
        except
          // 기록마저 실패해도 응답은 내보낸다 — 여기서 올리면 운반 계층으로 샌다.
        end;

        SCJsonRpcSetError(LResponse, SC_JSONRPC_INTERNAL_ERROR,
          '요청을 처리하는 중 오류가 났습니다.', '');
      end;
    end;

    Result := LResponse.ToJSON;
  finally
    LResponse.Free;
  end;
end;

function TJsonRpcDispatcher.MethodNames: TArray<string>;
begin
  FLock.Enter;
  try
    Result := FMethods.Keys.ToArray;
  finally
    FLock.Leave;
  end;
end;

procedure TJsonRpcDispatcher.RegisterMethod(const AName: string; const AProc: TJsonRpcMethodProc);
begin
  if (AName = '') or not Assigned(AProc) then
  begin
    Exit;
  end;

  FLock.Enter;
  try
    FMethods.AddOrSetValue(AName, AProc);
  finally
    FLock.Leave;
  end;
end;

procedure TJsonRpcDispatcher.UnregisterMethod(const AName: string);
begin
  FLock.Enter;
  try
    FMethods.Remove(AName);
  finally
    FLock.Leave;
  end;
end;

{$ENDREGION}

end.
