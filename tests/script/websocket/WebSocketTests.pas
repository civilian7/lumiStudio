/// <summary>System.Script.QuickJS.WebSocket: the browser's WebSocket in a script, against the platform's server -
/// open, a text both ways, close.</summary>
unit WebSocketTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  fpcunit,
  testregistry,
  TestChk,
  Net.WebSocketParser,
  Net.WebSocketServer,
  System.Script.QuickJS.Api,
  System.Script.QuickJS.Classes,
  System.Script.QuickJS.WebSocket;
{$ENDREGION}

type
  TWebSocketTests = class(TTestCase)
  private
    { held by its interface, as the server is reference-counted }
    FServer: IWebSocketServer;
    FRuntime: IQuickJSRuntime;
    FContext: IQuickJSContext;
    function Text(const AScript: string): string;
    { the main thread's queue (the client's events) and the script's jobs and timers, until ADone or 5 s }
    procedure Pump(const ADone: string);
  protected
    procedure SetUp; override;
    procedure TearDown; override;
  published
    procedure Echo_OpenSendReceiveClose;
  end;

implementation

procedure TWebSocketTests.SetUp;
begin
  FServer := TWebSocketServer.Create(1, False);
  FServer.Listen('127.0.0.1', 0);
  FServer.OnMessage(
    procedure(const AConnection: IWebSocketConnection; const AType: TWsMessageType; const AData: TBytes)
    begin
      if AType = wtText then
        AConnection.WsSend('echo:' + TEncoding.UTF8.GetString(AData));
    end);
  FServer.Start;
  FRuntime := TQuickJSRuntime.Create;
  FContext := TQuickJSContext.Create(FRuntime);
  { the standard WebSocket stands on the polyfills' EventTarget and URL: after them }
  FContext.InstallStandardRuntime;
  InstallWebSocket(FContext.Handle);
end;

procedure TWebSocketTests.TearDown;
begin
  if FContext <> nil then
    QJS_Cleanup(FContext.Handle);
  FContext := nil;
  FRuntime := nil;
  FServer.Stop;
  FServer := nil;
end;

function TWebSocketTests.Text(const AScript: string): string;
begin
  var Value := FContext.Eval(AScript);
  try
    Result := Value.AsString;
  finally
    Value.Free;
  end;
end;

procedure TWebSocketTests.Pump(const ADone: string);
begin
  var Deadline := TThread.GetTickCount64 + 5000;
  while (Text(ADone) <> 'true') and (TThread.GetTickCount64 < Deadline) do
  begin
    CheckSynchronize(10);
    FContext.PollEvents;
  end;
end;

procedure TWebSocketTests.Echo_OpenSendReceiveClose;
begin
  FContext.Eval(Format('globalThis.log = []; const ws = new WebSocket("ws://127.0.0.1:%d/"); ' +
    'ws.onopen = () => { log.push("open"); ws.send("hi 한"); }; ' +
    'ws.onmessage = ev => { log.push(ev.data); ws.close(1000, "done"); }; ' +
    'ws.onclose = ev => log.push("close " + ev.code);', [FServer.Port])).Free;
  Pump('log.length >= 3');
  Chk.AreEqual('open|echo:hi 한|close 1000', Text('log.join("|")'), 'open, the echo, the close');
end;

initialization
  RegisterTest(TWebSocketTests);

end.
