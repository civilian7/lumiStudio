unit ScriptedServer;

{ An HTTP server on 127.0.0.1 that answers what a test wrote, byte for byte: pieces cut where the test cuts them, pauses,
  a connection that breaks off. One answer a connection, in the order they were added. }

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs;

type
  TScriptedAnswer = record
    Status: Integer;
    ContentType: string;
    { header lines, each with its CRLF }
    Headers: string;
    Pieces: TArray<TBytes>;
    { before each piece }
    PauseMs: Integer;
    { no end of the body: the connection just closes }
    BreaksOff: Boolean;
  end;

  TScriptedServer = class
  strict private
    FListener: NativeUInt;
    FPort: Word;
    FThread: TThread;
    FLock: TCriticalSection;
    FAnswers: TArray<TScriptedAnswer>;
    FNextAnswer: Integer;
    FHeads: TArray<string>;
    FBodies: TArray<string>;
    FClosing: Boolean;
    procedure Serve(ASocket: NativeUInt);
    procedure AcceptLoop;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const AAnswer: TScriptedAnswer);
    { an answer in one piece }
    procedure AddDocument(AStatus: Integer; const ABody: string; const AHeaders: string = '');
    { a stream of events, each its own piece }
    procedure AddEvents(const AEvents: array of string; ABreaksOff: Boolean = False; APauseMs: Integer = 0);
    { a stream of data lines without names, as the OpenAI chat protocol has it }
    procedure AddData(const ALines: array of string);
    function RequestCount: Integer;
    function Head(ARequestNo: Integer): string;
    function Body(ARequestNo: Integer): string;
    function Url: string;
  end;

{ one event as the service writes it; its name is the type in AData }
function EventText(const AData: string): string;

implementation

uses
  {$IFDEF MSWINDOWS}
  Winapi.Winsock2,
  {$ENDIF}
  System.Json;

{$IFDEF LINUX}
{$I ScriptedServer.Linux.inc}
{$ENDIF}

type
  TAcceptThread = class(TThread)
  strict private
    FProc: TProc;
  protected
    procedure Execute; override;
  public
    constructor Create(const AProc: TProc);
  end;

constructor TAcceptThread.Create(const AProc: TProc);
begin
  FProc := AProc;
  inherited Create(False);
end;

procedure TAcceptThread.Execute;
begin
  FProc();
end;

function EventText(const AData: string): string;
begin
  var Event := autofree ParseJsonObject(AData);
  Result := 'event: ' + Event.S['type'] + #10 + 'data: ' + AData + #10#10;
end;

constructor TScriptedServer.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  {$IFDEF LINUX}
  FListener := ListenHere(FPort);
  {$ELSE}
  var Data: WSADATA;
  WSAStartup($0202, Data);

  FListener := NativeUInt(Winapi.Winsock2.socket(Integer(AF_INET), SOCK_STREAM, 0));
  var Address: SOCKADDR_IN;
  FillChar(Address, SizeOf(Address), 0);
  Address.sin_family := AF_INET;
  Address.sin_addr.S_un.S_addr := htonl($7F000001);
  bind(FListener, PSockAddr(@Address), SizeOf(Address));
  listen(FListener, 16);
  var AddressSize: Integer := SizeOf(Address);
  getsockname(FListener, PSockAddr(@Address), @AddressSize);
  FPort := htons(Address.sin_port);
  {$ENDIF}

  FThread := TAcceptThread.Create(
    procedure
    begin
      AcceptLoop;
    end);
end;

destructor TScriptedServer.Destroy;
begin
  FClosing := True;
  closesocket(FListener);
  FThread.WaitFor;
  FThread.Free;
  FLock.Free;
  inherited;
end;

procedure TScriptedServer.AcceptLoop;
begin
  var Workers: TArray<TThread> := nil;
  repeat
    var Client := NativeUInt(accept(FListener, nil, nil));
    if Client = NativeUInt(INVALID_SOCKET) then
      Break;
    var MakeWorker: TFunc<NativeUInt, TProc> :=
      function(ASocket: NativeUInt): TProc
      begin
        Result :=
          procedure
          begin
            Serve(ASocket);
          end;
      end;
    Workers := Workers + [TAcceptThread.Create(MakeWorker(Client))];
  until FClosing;

  for var Worker in Workers do
  begin
    Worker.WaitFor;
    Worker.Free;
  end;
end;

procedure TScriptedServer.Serve(ASocket: NativeUInt);
  procedure SendBytes(const ABytes: TBytes);
  begin
    var Sent := 0;
    while Sent < Length(ABytes) do
    begin
      var Count := send(ASocket, PAnsiChar(@ABytes[Sent]), Length(ABytes) - Sent, 0);
      if Count <= 0 then
        Exit;
      Inc(Sent, Count);
    end;
  end;
begin
  try
    var Received: TBytes := nil;
    var HeadEnd := -1;
    var BodySize := 0;
    repeat
      var Buffer: TBytes;
      SetLength(Buffer, 65536);
      var Count := recv(ASocket, PAnsiChar(@Buffer[0]), Length(Buffer), 0);
      if Count <= 0 then
        Exit;
      Received := Received + Copy(Buffer, 0, Count);
      if HeadEnd < 0 then
      begin
        HeadEnd := Pos(#13#10#13#10, TEncoding.ANSI.GetString(Received)) - 1;
        if HeadEnd >= 0 then
          for var Line in TEncoding.ANSI.GetString(Received, 0, HeadEnd).Split([#13#10]) do
            if Line.StartsWith('Content-Length:', True) then
              BodySize := StrToInt(Trim(Copy(Line, 16, MaxInt)));
      end;
    until (HeadEnd >= 0) and (Length(Received) >= HeadEnd + 4 + BodySize);

    var Answer := Default(TScriptedAnswer);
    FLock.Enter;
    try
      FHeads := FHeads + [TEncoding.ANSI.GetString(Received, 0, HeadEnd)];
      FBodies := FBodies + [TEncoding.UTF8.GetString(Received, HeadEnd + 4, BodySize)];
      if FNextAnswer <= High(FAnswers) then
        Answer := FAnswers[FNextAnswer]
      else
        Answer.Status := 404;
      Inc(FNextAnswer);
    finally
      FLock.Leave;
    end;

    { status 0: not a word }
    if Answer.Status = 0 then
    begin
      for var I := 1 to 100 do
        if not FClosing then
          Sleep(20);
      Exit;
    end;

    SendBytes(TEncoding.UTF8.GetBytes(Format('HTTP/1.1 %d X'#13#10'Content-Type: %s'#13#10'Transfer-Encoding: chunked'#13#10 +
      'Connection: close'#13#10'%s'#13#10, [Answer.Status, Answer.ContentType, Answer.Headers])));
    for var Piece in Answer.Pieces do
    begin
      if Answer.PauseMs > 0 then
        Sleep(Answer.PauseMs);
      SendBytes(TEncoding.UTF8.GetBytes(IntToHex(Length(Piece), 1) + #13#10) + Piece + TEncoding.UTF8.GetBytes(#13#10));
    end;
    if not Answer.BreaksOff then
      SendBytes(TEncoding.UTF8.GetBytes('0'#13#10#13#10));
    shutdown(ASocket, SD_SEND);
    var Rest: TBytes;
    SetLength(Rest, 1024);
    while recv(ASocket, PAnsiChar(@Rest[0]), Length(Rest), 0) > 0 do;
  finally
    closesocket(ASocket);
  end;
end;

procedure TScriptedServer.Add(const AAnswer: TScriptedAnswer);
begin
  FLock.Enter;
  try
    FAnswers := FAnswers + [AAnswer];
  finally
    FLock.Leave;
  end;
end;

procedure TScriptedServer.AddDocument(AStatus: Integer; const ABody, AHeaders: string);
begin
  var Answer := Default(TScriptedAnswer);
  Answer.Status := AStatus;
  Answer.ContentType := 'application/json';
  Answer.Headers := AHeaders;
  Answer.Pieces := [TEncoding.UTF8.GetBytes(ABody)];
  Add(Answer);
end;

procedure TScriptedServer.AddEvents(const AEvents: array of string; ABreaksOff: Boolean; APauseMs: Integer);
begin
  var Answer := Default(TScriptedAnswer);
  Answer.Status := 200;
  Answer.ContentType := 'text/event-stream; charset=utf-8';
  Answer.Headers := 'request-id: req_test'#13#10;
  for var Event in AEvents do
    Answer.Pieces := Answer.Pieces + [TEncoding.UTF8.GetBytes(EventText(Event))];
  Answer.BreaksOff := ABreaksOff;
  Answer.PauseMs := APauseMs;
  Add(Answer);
end;

procedure TScriptedServer.AddData(const ALines: array of string);
begin
  var Answer := Default(TScriptedAnswer);
  Answer.Status := 200;
  Answer.ContentType := 'text/event-stream';
  for var Line in ALines do
    Answer.Pieces := Answer.Pieces + [TEncoding.UTF8.GetBytes('data: ' + Line + #10#10)];
  Add(Answer);
end;

function TScriptedServer.RequestCount: Integer;
begin
  FLock.Enter;
  try
    Result := Length(FHeads);
  finally
    FLock.Leave;
  end;
end;

function TScriptedServer.Head(ARequestNo: Integer): string;
begin
  FLock.Enter;
  try
    Result := FHeads[ARequestNo];
  finally
    FLock.Leave;
  end;
end;

function TScriptedServer.Body(ARequestNo: Integer): string;
begin
  FLock.Enter;
  try
    Result := FBodies[ARequestNo];
  finally
    FLock.Leave;
  end;
end;

function TScriptedServer.Url: string;
begin
  Result := 'http://127.0.0.1:' + IntToStr(FPort);
end;

end.
