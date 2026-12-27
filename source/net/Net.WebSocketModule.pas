{******************************************************************************}
{                                                                              }
{       Delphi network library                                                          }
{                                                                              }
{       Copyright (c) 2017 WiNDDRiVER(soulawing@gmail.com)                     }
{                                                                              }
{       Homepage: https://github.com/winddriver/Delphi-Cross-Socket            }
{                                                                              }
{******************************************************************************}
unit Net.WebSocketModule;

{
  WebSocket 모듈 시스템(HTTP 모듈 Net.HttpModule 과 대칭).

  - IWebSocketModule.Install(서버) 안에서 모듈이 자신의 WebSocket 라우트를 등록한다. WebSocket 은 HTTP 서버의 라우트
    하나다(Net.WebSocket.Server): 같은 포트, 미들웨어, TLS 를 쓴다.
  - TWebSocketModules 레지스트리에 unit initialization 에서 셀프 등록 → 앱은
    TWebSocketModules.InstallAll(서버) 한 번이면 끝(개별 wiring 없음).
  - 경로 하나에 처리기를 거는 모듈은 TWsEndpointModule 이다. 받을 Origin, 한도, 하위 프로토콜까지 정하려면
    TWebSocketSetup 을 받는 WebSocketEndpoint 를 쓴다.
}

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  System.Generics.Defaults,

  Net.Http.Server,
  Net.WebSocket.Links,
  Net.WebSocket.Server;
{$ENDREGION}

type
  /// <summary>
  ///   WebSocket 모듈: WS 핸들러 묶음을 서버에 스스로 설치한다.
  /// </summary>
  IWebSocketModule = interface
  ['{8C3D1F2A-7B6E-4A1C-9D5E-1F2A3B4C5D6E}']
    /// <summary>모듈 이름. 기본 구현은 클래스 이름이다.</summary>
    function  GetName: string;
    /// <summary>설치 순서. 작을수록 먼저 설치된다(기본 100).</summary>
    function  GetPriority: Integer;
    /// <summary>서버에 이 모듈의 WS 핸들러를 설치한다.</summary>
    procedure Install(const AServer: THttpServer);

    /// <summary>모듈 이름(진단/열거용)</summary>
    property Name: string read GetName;
    /// <summary>설치 순서. 작을수록 먼저 설치된다.</summary>
    property Priority: Integer read GetPriority;
  end;

  /// <summary>WS 모듈 인스턴스를 생성하는 팩토리(레지스트리 셀프 등록에 사용).</summary>
  TWebSocketModuleFactory = reference to function: IWebSocketModule;

  /// <summary>WS 모듈 편의 베이스. Name/Priority 기본값 제공, Install 만 구현.</summary>
  TWebSocketModule = class abstract(TInterfacedObject, IWebSocketModule)
  protected
    function  GetName: string; virtual;
    function  GetPriority: Integer; virtual;
    procedure Install(const AServer: THttpServer); virtual; abstract;
  end;

  /// <summary>
  ///   경로 하나의 WebSocket 엔드포인트 모듈. 같은 경로에 둘을 걸면 먼저 설치된 것이 받는다.
  /// </summary>
  TWsEndpointModule = class(TWebSocketModule)
  private
    FName: string;
    FPriority: Integer;
    FPath: string;
    FSetup: TWebSocketSetup;
  protected
    function  GetName: string; override;
    function  GetPriority: Integer; override;
    procedure Install(const AServer: THttpServer); override;
  public
    /// <summary>경로 스코프 엔드포인트 모듈 생성</summary>
    /// <param name="APath">핸드셰이크 경로. 라우터의 무늬다(Net.Http.Router)</param>
    /// <param name="AOnMessage">메시지 수신 콜백</param>
    /// <param name="AOnOpen">연결 콜백(선택)</param>
    /// <param name="AOnClose">닫힘 콜백(선택)</param>
    /// <param name="APriority">설치 순서</param>
    constructor Create(const APath: string; const AOnMessage: TWebSocketMessageEvent;
      const AOnOpen: TWebSocketEvent = nil; const AOnClose: TWebSocketEndEvent = nil;
      const APriority: Integer = 100); overload;
    /// <summary>받을 Origin, 한도, 하위 프로토콜, 받아들이는 훅까지 정한다.</summary>
    constructor Create(const APath: string; const ASetup: TWebSocketSetup; const APriority: Integer = 100); overload;
  end;

  /// <summary>
  ///   WebSocket 모듈 레지스트리. 모듈을 셀프 등록하고 서버에 일괄 설치한다.
  /// </summary>
  TWebSocketModules = class
  strict private
    class var FFactories: TList<TWebSocketModuleFactory>;
    class var FLock: TCriticalSection;
    class constructor Create;
    class destructor Destroy;
  public
    /// <summary>모듈 팩토리를 등록한다(보통 unit initialization 에서 호출).</summary>
    class procedure RegisterModule(const AFactory: TWebSocketModuleFactory); static;
    /// <summary>등록된 모든 모듈을 Priority 순으로 서버에 설치한다.</summary>
    class procedure InstallAll(const AServer: THttpServer); static;
    /// <summary>등록된 모듈 팩토리 개수.</summary>
    class function Count: Integer; static;
    /// <summary>등록을 모두 비운다(주로 테스트용).</summary>
    class procedure Clear; static;
  end;

/// <summary>단일 WS 모듈을 서버에 설치하는 헬퍼.</summary>
procedure InstallWsModule(const AServer: THttpServer; const AModule: IWebSocketModule);

/// <summary>경로 스코프 WebSocket 엔드포인트 모듈 팩토리.</summary>
function WebSocketEndpoint(const APath: string; const AOnMessage: TWebSocketMessageEvent;
  const AOnOpen: TWebSocketEvent = nil; const AOnClose: TWebSocketEndEvent = nil;
  const APriority: Integer = 100): IWebSocketModule; overload;
/// <summary>받을 Origin, 한도, 하위 프로토콜, 받아들이는 훅까지 정한 엔드포인트의 모듈.</summary>
function WebSocketEndpoint(const APath: string; const ASetup: TWebSocketSetup;
  const APriority: Integer = 100): IWebSocketModule; overload;

implementation

{ TWebSocketModule }

function TWebSocketModule.GetName: string;
begin
  Result := ClassName;
end;

function TWebSocketModule.GetPriority: Integer;
begin
  Result := 100;
end;

{ TWsEndpointModule }

constructor TWsEndpointModule.Create(const APath: string; const AOnMessage: TWebSocketMessageEvent;
  const AOnOpen: TWebSocketEvent; const AOnClose: TWebSocketEndEvent; const APriority: Integer);
begin
  var Setup := TWebSocketSetup.Default;
  Setup.Handlers.OnOpened := AOnOpen;
  Setup.Handlers.OnMessage := AOnMessage;
  Setup.Handlers.OnClosed := AOnClose;
  Create(APath, Setup, APriority);
end;

constructor TWsEndpointModule.Create(const APath: string; const ASetup: TWebSocketSetup; const APriority: Integer);
begin
  inherited Create;
  FName := 'WsEndpoint(' + APath + ')';
  FPriority := APriority;
  FPath := APath;
  FSetup := ASetup;
end;

function TWsEndpointModule.GetName: string;
begin
  Result := FName;
end;

function TWsEndpointModule.GetPriority: Integer;
begin
  Result := FPriority;
end;

procedure TWsEndpointModule.Install(const AServer: THttpServer);
begin
  // 라우트가 설정의 사본을 가지므로 모듈이 없어져도 된다.
  AServer.Router.Get(FPath, WebSocketRoute(FSetup));
end;

{ TWebSocketModules }

class constructor TWebSocketModules.Create;
begin
  FFactories := TList<TWebSocketModuleFactory>.Create;
  FLock := TCriticalSection.Create;
end;

class destructor TWebSocketModules.Destroy;
begin
  FreeAndNil(FFactories);
  FreeAndNil(FLock);
end;

class procedure TWebSocketModules.RegisterModule(const AFactory: TWebSocketModuleFactory);
begin
  if not Assigned(AFactory) then Exit;

  FLock.Enter;
  try
    FFactories.Add(AFactory);
  finally
    FLock.Leave;
  end;
end;

class procedure TWebSocketModules.InstallAll(const AServer: THttpServer);
var
  LFactories: TArray<TWebSocketModuleFactory>;
  LModules: TList<IWebSocketModule>;
  LFactory: TWebSocketModuleFactory;
  LModule: IWebSocketModule;
begin
  FLock.Enter;
  try
    LFactories := FFactories.ToArray;
  finally
    FLock.Leave;
  end;

  LModules := TList<IWebSocketModule>.Create;
  try
    for LFactory in LFactories do
    begin
      LModule := LFactory();
      if Assigned(LModule) then
        LModules.Add(LModule);
    end;

    LModules.Sort(TComparer<IWebSocketModule>.Construct(
      function(const L, R: IWebSocketModule): Integer
      begin
        Result := L.Priority - R.Priority;
      end));

    for LModule in LModules do
      LModule.Install(AServer);
  finally
    LModules.Free;
  end;
end;

class function TWebSocketModules.Count: Integer;
begin
  FLock.Enter;
  try
    Result := FFactories.Count;
  finally
    FLock.Leave;
  end;
end;

class procedure TWebSocketModules.Clear;
begin
  FLock.Enter;
  try
    FFactories.Clear;
  finally
    FLock.Leave;
  end;
end;

{ 헬퍼/팩토리 }

procedure InstallWsModule(const AServer: THttpServer; const AModule: IWebSocketModule);
begin
  if Assigned(AModule) then
    AModule.Install(AServer);
end;

function WebSocketEndpoint(const APath: string; const AOnMessage: TWebSocketMessageEvent;
  const AOnOpen: TWebSocketEvent; const AOnClose: TWebSocketEndEvent;
  const APriority: Integer): IWebSocketModule;
begin
  Result := TWsEndpointModule.Create(APath, AOnMessage, AOnOpen, AOnClose, APriority);
end;

function WebSocketEndpoint(const APath: string; const ASetup: TWebSocketSetup;
  const APriority: Integer): IWebSocketModule;
begin
  Result := TWsEndpointModule.Create(APath, ASetup, APriority);
end;

end.
