unit Server.Http;

{ The HTTP side: brings the requests of the network to the pipeline and its answers back. No service sees it. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Server.Config,
  Server.Pipeline,
  Server.Sockets;
{$ENDREGION}

type
  THttpListener = class
  strict private
    FConfig: TServerConfig;
    { the HTTP server; its type stays out of the interface }
    FServer: TObject;
    { what keeps it: it counts its references, and the first connection to let go of one would free it }
    FServerLife: IInterface;
    { of the sockets it was given }
    FAccepting: TArray<TAcceptThread>;
  public
    { both stay the caller's and must outlive the listener }
    constructor Create(AConfig: TServerConfig; APipeline: TServicePipeline);
    destructor Destroy; override;
    { takes the address; raises when it cannot }
    procedure Open;
    { the address is taken: serves on duplicates of its sockets (TListenSockets.ShareWith) }
    procedure Accept(const ASockets: TArray<string>);
    { no new connection; what is connected stays }
    procedure StopListening;
    { closes the connections nothing is asked on; how many there are }
    function CloseIdle: Integer;
    function Connections: Integer;
    { True when every answer made has left }
    function WaitUntilSent(ASeconds: Integer): Boolean;
    procedure Close;
    { the port taken, also when the configuration left it open (0) }
    function Port: Integer;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.SyncObjs,
  System.Diagnostics,
  Net.Socket.Base,
  Net.HttpServer.Base;
{$ENDREGION}

const
  { threads over those the requests may take: an answer that says "busy", the health addresses }
  SpareThreads = 16;
  OpenMilliseconds = 10000;

type
  TPipelineHttpServer = class(THttpServerBase)
  strict private
    FPipeline: TServicePipeline;
    FUnsent: Integer;
    procedure SendAnswer(const AResponse: IHttpResponse; AAnswer: TServerAnswer);
  protected
    procedure DoOnRequest(const AConnection: IHttpConnection); override;
    procedure DoOnRequestEnd(const AConnection: IHttpConnection; const ASuccess: Boolean); override;
    procedure DoParseFailed(const AConnection: IHttpConnection; const AStatusCode: Integer;
      const AError: string); override;
  public
    property Pipeline: TServicePipeline read FPipeline write FPipeline;
    property Unsent: Integer read FUnsent;
  end;

  THttpRequestAdapter = class(TServerRequest)
  strict private
    FRequest: IHttpRequest;
  public
    constructor Create(const ARequest: IHttpRequest);
    function Header(const AHeader: string): string; override;
  end;

constructor THttpRequestAdapter.Create(const ARequest: IHttpRequest);
begin
  inherited Create;
  FRequest := ARequest;
  Method := ARequest.Method.ToUpper;
  PeerAddress := ARequest.Connection.PeerAddr;

  { as it came: the decoded path no longer tells a / from a %2F }
  var Address := ARequest.RawPathAndParams;
  var Question := Address.IndexOf('?');
  Path := if Question < 0 then Address else Address.Substring(0, Question);
  Query := if Question < 0 then '' else Address.Substring(Question + 1);

  Body := ARequest.RawBody;
  if (Length(Body) = 0) and (ARequest.Body is TCustomMemoryStream) then
  begin
    var Stream := TCustomMemoryStream(ARequest.Body);
    SetLength(Body, Stream.Size);
    if Stream.Size > 0 then
      Move(Stream.Memory^, Body[0], Stream.Size);
  end;
  HasBody := (Length(Body) > 0) or (ARequest.ContentLength > 0);
end;

function THttpRequestAdapter.Header(const AHeader: string): string;
begin
  Result := FRequest.Header[AHeader];
end;

procedure TPipelineHttpServer.SendAnswer(const AResponse: IHttpResponse; AAnswer: TServerAnswer);
begin
  AResponse.StatusCode := AAnswer.Status;
  if AAnswer.ContentType <> '' then
    AResponse.ContentType := AAnswer.ContentType;
  for var I := 0 to AAnswer.Headers.Count - 1 do
    AResponse.Header[AAnswer.Headers.Names[I]] := AAnswer.Headers.ValueFromIndex[I];
  if AAnswer.ClosesConnection then
    AResponse.Header['Connection'] := 'close';
  AResponse.Send(AAnswer.Body);
end;

procedure TPipelineHttpServer.DoOnRequest(const AConnection: IHttpConnection);
begin
  AtomicIncrement(FUnsent);
  var Request := autofree THttpRequestAdapter.Create(AConnection.Request);
  var Answer := autofree TServerAnswer.Create;
  FPipeline.Handle(Request, Answer);
  SendAnswer(AConnection.Response, Answer);
end;

procedure TPipelineHttpServer.DoOnRequestEnd(const AConnection: IHttpConnection; const ASuccess: Boolean);
begin
  AtomicDecrement(FUnsent);
  inherited DoOnRequestEnd(AConnection, ASuccess);
end;

procedure TPipelineHttpServer.DoParseFailed(const AConnection: IHttpConnection; const AStatusCode: Integer;
  const AError: string);
begin
  AtomicIncrement(FUnsent);
  var Answer := autofree TServerAnswer.Create;
  FPipeline.Refuse(AStatusCode, AError, AConnection.PeerAddr, Answer);
  SendAnswer(AConnection.Response, Answer);
end;

{ THttpListener }

constructor THttpListener.Create(AConfig: TServerConfig; APipeline: TServicePipeline);
begin
  inherited Create;
  FConfig := AConfig;
  var Server := TPipelineHttpServer.Create(AConfig.Limits.concurrentRequests + SpareThreads, False);
  FServer := Server;
  FServerLife := Server as IInterface;
  Server.Pipeline := APipeline;
  Server.MaxPostDataSize := AConfig.Limits.bodyBytes;
  Server.MaxHeaderSize := AConfig.Limits.headerBytes;
  Server.RequestReadTimeoutMs := Int64(AConfig.Limits.readSeconds) * 1000;
  { the files of a form nobody asked for }
  Server.AutoDeleteFiles := True;
end;

destructor THttpListener.Destroy;
begin
  Close;
  FServer := nil;
  FServerLife := nil;
  inherited Destroy;
end;

procedure THttpListener.Open;
begin
  var Server := FServer as TPipelineHttpServer;
  var Done := autofree TEvent.Create(nil, True, False, '');
  var IsOpen := False;
  Server.Addr := FConfig.Listen.address;
  Server.Port := FConfig.Listen.port;
  Server.Start(
    procedure(const AListen: IListen; const ASuccess: Boolean)
    begin
      IsOpen := ASuccess;
      Done.SetEvent;
    end);

  if (Done.WaitFor(OpenMilliseconds) <> wrSignaled) or not IsOpen then
    raise EServerConfig.CreateFmt('listen: %s:%d cannot be taken; another program may have it',
      [FConfig.Listen.address, FConfig.Listen.port]);
end;

procedure THttpListener.Accept(const ASockets: TArray<string>);
begin
  var Server := FServer as TPipelineHttpServer;
  for var Shared in ASockets do
    FAccepting := FAccepting + [TAcceptThread.Create(Shared,
      procedure(ASocket: TSocketHandle)
      begin
        Server.Adopt(ASocket);
      end)];
end;

function THttpListener.Connections: Integer;
begin
  Result := (FServer as TPipelineHttpServer).ConnectionsCount;
end;

function THttpListener.CloseIdle: Integer;
begin
  (FServer as TPipelineHttpServer).CloseIdleConnections;
  Result := Connections;
end;

procedure THttpListener.StopListening;
begin
  for var Thread in FAccepting do
    Thread.Free;
  FAccepting := nil;
  (FServer as TPipelineHttpServer).CloseAllListens;
end;

function THttpListener.WaitUntilSent(ASeconds: Integer): Boolean;
begin
  var Server := FServer as TPipelineHttpServer;
  var Watch := TStopwatch.StartNew;
  while (Server.Unsent > 0) and (Watch.ElapsedMilliseconds < Int64(ASeconds) * 1000) do
    Sleep(10);
  Result := Server.Unsent = 0;
end;

procedure THttpListener.Close;
begin
  if FServer = nil then
    Exit;
  StopListening;
  (FServer as TPipelineHttpServer).Stop;
end;

function THttpListener.Port: Integer;
begin
  Result := if Length(FAccepting) > 0 then FAccepting[0].Port else (FServer as TPipelineHttpServer).Port;
end;

end.
