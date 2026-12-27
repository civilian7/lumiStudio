{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.WebSocketController;

{
  어트리뷰트 기반 WebSocket 컨트롤러(HTTP 컨트롤러 Net.HttpController 와 대칭).

  - [WsEndpoint('/chat')] 로 클래스에 경로를 부여하고, 메서드에 [WsOnOpen]/[WsOnMessage]/
    [WsOnClose] 를 달면 RTTI 스캔으로 해당 경로의 WS 핸들러로 매핑된다.
  - unit initialization 에서 THttp... 처럼 TWsControllers.RegisterController(TMyController)
    로 셀프 등록. 브리지 모듈을 통해 TWebSocketModules.InstallAll 에 함께 묶인다.

  액션 시그니처(고정):
    [WsOnOpen]    procedure(const ALink: TWebSocketLink);
    [WsOnMessage] procedure(const ALink: TWebSocketLink; const AMessage: TWebSocketMessage);
    [WsOnClose]   procedure(const ALink: TWebSocketLink; const AEnd: TWebSocketEnd);
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  System.TypInfo,
  System.SyncObjs,
  System.Generics.Collections,

  Net.Http.Server,
  Net.WebSocket.Links,
  Net.WebSocketModule;
{$ENDREGION}

type
  /// <summary>클래스 레벨 WebSocket 엔드포인트 경로.</summary>
  WsEndpointAttribute = class(TCustomAttribute)
  private
    FPath: string;
  public
    constructor Create(const APath: string);
    /// <summary>WsEndpoint 특성으로 지정한 엔드포인트 경로.</summary>
    property Path: string read FPath;
  end;

  /// <summary>연결(OnOpen) 액션 표시.</summary>
  WsOnOpenAttribute = class(TCustomAttribute);
  /// <summary>메시지(OnMessage) 액션 표시.</summary>
  WsOnMessageAttribute = class(TCustomAttribute);
  /// <summary>닫힘(OnClose) 액션 표시.</summary>
  WsOnCloseAttribute = class(TCustomAttribute);

  /// <summary>WebSocket 컨트롤러 베이스(가상 생성자로 RTTI 인스턴스화 지원).</summary>
  TWsController = class
  public
    constructor Create; virtual;
  end;
  /// <summary>TWsController 의 클래스 참조. RTTI 로 컨트롤러 인스턴스를 만들 때 쓴다.</summary>
  TWsControllerClass = class of TWsController;

  /// <summary>
  ///   WebSocket 컨트롤러 레지스트리. 컨트롤러를 셀프 등록하고 RTTI 로 엔드포인트에 매핑한다.
  /// </summary>
  TWsControllers = class
  strict private
    class var FClasses: TList<TWsControllerClass>;
    class var FInstances: TObjectList<TObject>;
    class var FCtx: TRttiContext;
    class var FLock: TCriticalSection;

    class constructor Create;
    class destructor Destroy;
    class function MakeOpenHandler(const AInstance: TObject; const AMethod: TRttiMethod): TWebSocketEvent; static;
    class function MakeMessageHandler(const AInstance: TObject; const AMethod: TRttiMethod): TWebSocketMessageEvent; static;
    class function MakeCloseHandler(const AInstance: TObject; const AMethod: TRttiMethod): TWebSocketEndEvent; static;
  public
    /// <summary>컨트롤러 클래스를 등록한다(보통 unit initialization 에서 호출).</summary>
    class procedure RegisterController(const AClass: TWsControllerClass); static;
    /// <summary>등록된 모든 컨트롤러를 RTTI 로 스캔해 WS 서버 엔드포인트로 설치한다.</summary>
    class procedure InstallAll(const AServer: THttpServer); static;
    /// <summary>등록된 컨트롤러 개수.</summary>
    class function Count: Integer; static;
    /// <summary>등록을 모두 비운다(주로 테스트용).</summary>
    class procedure Clear; static;
  end;

implementation

{ WsEndpointAttribute }

constructor WsEndpointAttribute.Create(const APath: string);
begin
  inherited Create;
  FPath := APath;
end;

{ TWsController }

constructor TWsController.Create;
begin
  inherited Create;
end;

{ TWsControllersModule — 컨트롤러를 WS 모듈 레지스트리에 잇는 브리지 }

type
  TWsControllersModule = class(TWebSocketModule)
  protected
    function  GetName: string; override;
    function  GetPriority: Integer; override;
    procedure Install(const AServer: THttpServer); override;
  end;

function TWsControllersModule.GetName: string;
begin
  Result := 'WsControllers';
end;

function TWsControllersModule.GetPriority: Integer;
begin
  Result := 500;
end;

procedure TWsControllersModule.Install(const AServer: THttpServer);
begin
  TWsControllers.InstallAll(AServer);
end;

{ TWsControllers }

type
  // 컨트롤러 액션 고정 시그니처. RTTI 로 찾은 메서드를 메서드 포인터로 바인딩해
  // 요청당 직접 호출(TRttiMethod.Invoke / TValue 마샬링 제거).
  TWsOpenAction = procedure(const ALink: TWebSocketLink) of object;
  TWsMessageAction = procedure(const ALink: TWebSocketLink; const AMessage: TWebSocketMessage) of object;
  TWsCloseAction = procedure(const ALink: TWebSocketLink; const AEnd: TWebSocketEnd) of object;

class constructor TWsControllers.Create;
begin
  FClasses := TList<TWsControllerClass>.Create;
  FInstances := TObjectList<TObject>.Create(True);
  FCtx := TRttiContext.Create;
  FLock := TCriticalSection.Create;
end;

class destructor TWsControllers.Destroy;
begin
  FreeAndNil(FClasses);
  FreeAndNil(FInstances);
  FCtx.Free;
  FreeAndNil(FLock);
end;

class function TWsControllers.MakeOpenHandler(const AInstance: TObject;
  const AMethod: TRttiMethod): TWebSocketEvent;
var
  Binding: TMethod;
begin
  // RTTI 로 찾은 메서드를 메서드 포인터로 바인딩한다(부를 때마다 Invoke/TValue 를 거치지 않는다).
  Binding.Data := AInstance;
  Binding.Code := AMethod.CodeAddress;
  var Action := TWsOpenAction(Binding);

  Result :=
    procedure(const ALink: TWebSocketLink)
    begin
      Action(ALink);
    end;
end;

class function TWsControllers.MakeMessageHandler(const AInstance: TObject;
  const AMethod: TRttiMethod): TWebSocketMessageEvent;
var
  Binding: TMethod;
begin
  // RTTI 로 찾은 메서드를 메서드 포인터로 바인딩한다(부를 때마다 Invoke/TValue 를 거치지 않는다).
  Binding.Data := AInstance;
  Binding.Code := AMethod.CodeAddress;
  var Action := TWsMessageAction(Binding);

  Result :=
    procedure(const ALink: TWebSocketLink; const AMessage: TWebSocketMessage)
    begin
      Action(ALink, AMessage);
    end;
end;

class function TWsControllers.MakeCloseHandler(const AInstance: TObject;
  const AMethod: TRttiMethod): TWebSocketEndEvent;
var
  Binding: TMethod;
begin
  // RTTI 로 찾은 메서드를 메서드 포인터로 바인딩한다(부를 때마다 Invoke/TValue 를 거치지 않는다).
  Binding.Data := AInstance;
  Binding.Code := AMethod.CodeAddress;
  var Action := TWsCloseAction(Binding);

  Result :=
    procedure(const ALink: TWebSocketLink; const AEnd: TWebSocketEnd)
    begin
      Action(ALink, AEnd);
    end;
end;

class procedure TWsControllers.RegisterController(const AClass: TWsControllerClass);
begin
  if (AClass = nil) then Exit;

  FLock.Enter;
  try
    if (FClasses.IndexOf(AClass) < 0) then
      FClasses.Add(AClass);
  finally
    FLock.Leave;
  end;
end;

// 인스턴스 메서드(procedure)인지. 클래스 메서드·정적 메서드·함수는 메서드 포인터로 묶으면
// Self 자리에 인스턴스가 들어가거나 인자가 한 칸씩 밀려 엉뚱한 값으로 불린다.
function IsInstanceProcedure(const AMethod: TRttiMethod): Boolean;
begin
  Result := (AMethod.MethodKind = mkProcedure) and not AMethod.IsClassMethod and not AMethod.IsStatic
    and (AMethod.CallingConvention = ccReg);
end;

function ParamIs(const AParam: TRttiParameter; const AType: PTypeInfo): Boolean;
begin
  Result := (AParam.ParamType <> nil) and (AParam.ParamType.Handle = AType);
end;

// 첫 인자가 연결이고 둘째가 ASecond(nil 이면 없음)인 액션인지
function IsAction(const AMethod: TRttiMethod; const ASecond: PTypeInfo): Boolean;
begin
  var Params := AMethod.GetParameters;
  var Wanted := if ASecond = nil then 1 else 2;
  Result := IsInstanceProcedure(AMethod) and (Length(Params) = Wanted)
    and ParamIs(Params[0], TypeInfo(TWebSocketLink))
    and ((ASecond = nil) or ParamIs(Params[1], ASecond));
end;

class procedure TWsControllers.InstallAll(const AServer: THttpServer);
var
  LClasses: TArray<TWsControllerClass>;
  LClass: TWsControllerClass;
  LType: TRttiType;
  LAttr: TCustomAttribute;
  LMethod: TRttiMethod;
  LPath: string;
  LInstance: TObject;
  LOnOpen: TWebSocketEvent;
  LOnMessage: TWebSocketMessageEvent;
  LOnClose: TWebSocketEndEvent;
begin
  FLock.Enter;
  try
    LClasses := FClasses.ToArray;
  finally
    FLock.Leave;
  end;

  for LClass in LClasses do
  begin
    LType := FCtx.GetType(LClass);

    LPath := '';
    for LAttr in LType.GetAttributes do
      if (LAttr is WsEndpointAttribute) then
        LPath := WsEndpointAttribute(LAttr).Path;

    if (LPath = '') then
      raise Exception.CreateFmt('WS 컨트롤러 %s 에 [WsEndpoint(path)] 가 없습니다', [LClass.ClassName]);

    LInstance := LClass.Create;
    FLock.Enter;
    try
      FInstances.Add(LInstance);
    finally
      FLock.Leave;
    end;

    LOnOpen := nil;
    LOnMessage := nil;
    LOnClose := nil;

    for LMethod in LType.GetMethods do
    begin
      for LAttr in LMethod.GetAttributes do
      begin
        if (LAttr is WsOnOpenAttribute) then
        begin
          if not IsAction(LMethod, nil) then
            raise Exception.CreateFmt('%s.%s: [WsOnOpen] 액션은 (const TWebSocketLink) 시그니처여야 합니다',
              [LClass.ClassName, LMethod.Name]);
          LOnOpen := MakeOpenHandler(LInstance, LMethod);
        end
        else if (LAttr is WsOnCloseAttribute) then
        begin
          if not IsAction(LMethod, TypeInfo(TWebSocketEnd)) then
            raise Exception.CreateFmt('%s.%s: [WsOnClose] 액션은 (const TWebSocketLink; const TWebSocketEnd) 시그니처여야 합니다',
              [LClass.ClassName, LMethod.Name]);
          LOnClose := MakeCloseHandler(LInstance, LMethod);
        end
        else if (LAttr is WsOnMessageAttribute) then
        begin
          if not IsAction(LMethod, TypeInfo(TWebSocketMessage)) then
            raise Exception.CreateFmt('%s.%s: [WsOnMessage] 액션은 (const TWebSocketLink; const TWebSocketMessage) 시그니처여야 합니다',
              [LClass.ClassName, LMethod.Name]);
          LOnMessage := MakeMessageHandler(LInstance, LMethod);
        end;
      end;
    end;

    // 경로 스코프 엔드포인트로 설치(WebSocketEndpoint 재사용)
    WebSocketEndpoint(LPath, LOnMessage, LOnOpen, LOnClose).Install(AServer);
  end;
end;

class function TWsControllers.Count: Integer;
begin
  FLock.Enter;
  try
    Result := FClasses.Count;
  finally
    FLock.Leave;
  end;
end;

class procedure TWsControllers.Clear;
begin
  FLock.Enter;
  try
    FClasses.Clear;
    FInstances.Clear;
  finally
    FLock.Leave;
  end;
end;

initialization
  // 컨트롤러를 WS 모듈 레지스트리에 브리지 등록 → TWebSocketModules.InstallAll 한 번으로 함께 설치
  TWebSocketModules.RegisterModule(
    function: IWebSocketModule
    begin
      Result := TWsControllersModule.Create;
    end);

end.
