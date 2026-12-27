unit ModuleTests;

{ Modules and controllers, of HTTP and of WebSocket, and JSON to and from records. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  testregistry,
  Net.Http.Exchange,
  Net.HttpController,
  Net.WebSocket.Links,
  Net.WebSocketController,
  ServerCase;
{$ENDREGION}

type
  [HttpController('/api/orders')]
  TOrdersController = class(THttpController)
  public
    [HttpGet('/:id')]
    procedure Find(AContext: THttpContext);
    [HttpPost('/')]
    procedure Add(AContext: THttpContext);
  end;

  [WsEndpoint('/ws/echo')]
  TEchoController = class(TWsController)
  public
    [WsOnOpen]
    procedure Opened(const ALink: TWebSocketLink);
    [WsOnMessage]
    procedure Came(const ALink: TWebSocketLink; const AMessage: TWebSocketMessage);
    [WsOnClose]
    procedure Closed(const ALink: TWebSocketLink; const AEnd: TWebSocketEnd);
  end;

  TModuleTests = class(TServerCase)
  strict private
    { opens, sends one text, takes AWanted answers, closes }
    function Talk(const APath, AText: string; AWanted: Integer): string;
  published
    procedure Modules_RunInTheirOrder;
    procedure Modules_AgainForASecondServer;
    procedure Controller_GetsItsRequests;
    procedure WsModule_Echoes;
    procedure WsController_GetsItsEvents;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.SyncObjs,
  Net.Http.Server,
  Net.HttpModule,
  Net.JsonBind,
  Net.WebSocketModule,
  Net.WebSocket.Client,
  TestChk;
{$ENDREGION}

type
  TOrder = record
    Name: string;
    Count: Integer;
  end;

var
  ClosedCode: Integer;

procedure TOrdersController.Find(AContext: THttpContext);
begin
  AContext.Reply.Text('order ' + AContext.Path['id']);
end;

procedure TOrdersController.Add(AContext: THttpContext);
begin
  var Order := TJsonBind.Body<TOrder>(AContext.Request);
  Order.Count := Order.Count + 1;
  TJsonBind.Send<TOrder>(AContext.Reply, Order, 201);
end;

procedure TEchoController.Opened(const ALink: TWebSocketLink);
begin
  ALink.Send('hello');
end;

procedure TEchoController.Came(const ALink: TWebSocketLink; const AMessage: TWebSocketMessage);
begin
  ALink.Send('echo:' + AMessage.Text);
end;

procedure TEchoController.Closed(const ALink: TWebSocketLink; const AEnd: TWebSocketEnd);
begin
  ClosedCode := AEnd.Code;
end;

function TModuleTests.Talk(const APath, AText: string; AWanted: Integer): string;
begin
  var Answers := '';
  var Count := 0;
  var Enough := TEvent.Create(nil, True, False, '');
  var Over := TEvent.Create(nil, True, False, '');
  var Client := TWebSocketClient.Create(Format('ws://127.0.0.1:%d%s', [FServer.Port, APath]));
  try
    Client.Handlers.OnOpened :=
      procedure(const ALink: TWebSocketLink)
      begin
        ALink.Send(AText);
      end;
    Client.Handlers.OnMessage :=
      procedure(const ALink: TWebSocketLink; const AMessage: TWebSocketMessage)
      begin
        Answers := Answers + AMessage.Text + ';';
        Inc(Count);
        if Count = AWanted then
          Enough.SetEvent;
      end;
    Client.Handlers.OnClosed :=
      procedure(const ALink: TWebSocketLink; const AEnd: TWebSocketEnd)
      begin
        Over.SetEvent;
      end;
    Chk.IsTrue(Client.Open.Ok, 'begun');
    Enough.WaitFor(5000);
    Client.Close(1000, 'done');
    Over.WaitFor(5000);
    Result := Answers;
  finally
    Client.Free;
    Over.Free;
    Enough.Free;
  end;
end;

procedure RegisterTestModules;
begin
  THttpModules.Clear;
  THttpModules.RegisterModule(
    function: IHttpModule
    begin
      Result := TMiddlewareModule.Create('second', 20, '',
        procedure(AContext: THttpContext)
        begin
          AContext.Reply.Headers['X-Order'] := AContext.Reply.Headers['X-Order'] + '2';
        end);
    end);
  THttpModules.RegisterModule(
    function: IHttpModule
    begin
      Result := TMiddlewareModule.Create('first', 10, '',
        procedure(AContext: THttpContext)
        begin
          AContext.Reply.Headers['X-Order'] := '1';
        end);
    end);
  THttpModules.RegisterModule(
    function: IHttpModule
    begin
      Result := TRouteModule.Create('page', 100, 'GET', '/page',
        procedure(AContext: THttpContext)
        begin
          AContext.Reply.Text('page');
        end);
    end);
end;

procedure TModuleTests.Modules_RunInTheirOrder;
begin
  RegisterTestModules;
  THttpModules.InstallAll(FServer);
  { a second call changes nothing }
  THttpModules.InstallAll(FServer);
  Start;
  var Reply := Ask('GET', '/page');
  Chk.AreEqual('page', Reply.BodyText, 'the route');
  Chk.AreEqual('12', Reply.Header('X-Order'), 'the smaller number first, each once');
  THttpModules.Clear;
end;

procedure TModuleTests.Modules_AgainForASecondServer;
begin
  RegisterTestModules;
  for var I := 1 to 20 do
  begin
    FreeAndNil(FServer);
    FServer := THttpServer.Create;
    THttpModules.InstallAll(FServer);
    Start;
    Chk.AreEqual('page', Ask('GET', '/page').BodyText, Format('server %d has its modules', [I]));
  end;
  THttpModules.Clear;
end;

procedure TModuleTests.Controller_GetsItsRequests;
begin
  THttpControllers.Clear;
  THttpControllers.RegisterController(TOrdersController);
  THttpControllers.InstallAll(FServer);
  Start;
  Chk.AreEqual('order 7', Ask('GET', '/api/orders/7').BodyText, 'GET');
  var Reply := Ask('POST', '/api/orders', 'Content-Type: application/json'#13#10, '{"Name":"사과","Count":2}');
  Chk.AreEqual(201, Reply.StatusCode, 'POST');
  Chk.Contains(Reply.BodyText, '사과', 'the name back');
  Chk.Contains(Reply.BodyText, '3', 'one more');
  FreeAndNil(FServer);
  THttpControllers.Clear;
end;

procedure TModuleTests.WsModule_Echoes;
begin
  InstallWsModule(FServer, WebSocketEndpoint('/ws/upper',
    procedure(const ALink: TWebSocketLink; const AMessage: TWebSocketMessage)
    begin
      ALink.Send(UpperCase(AMessage.Text));
    end));
  Start;
  Chk.AreEqual('ABC;', Talk('/ws/upper', 'abc', 1), 'there and back');
end;

procedure TModuleTests.WsController_GetsItsEvents;
begin
  ClosedCode := 0;
  TWsControllers.Clear;
  TWsControllers.RegisterController(TEchoController);
  TWsControllers.InstallAll(FServer);
  Start;
  Chk.AreEqual('hello;echo:한글;', Talk('/ws/echo', '한글', 2), 'opened, a message');
  FreeAndNil(FServer);
  Chk.AreEqual(1000, ClosedCode, 'closed');
  TWsControllers.Clear;
end;

initialization
  RegisterTest(TModuleTests);

end.
