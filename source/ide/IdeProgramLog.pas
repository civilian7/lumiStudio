unit IdeProgramLog;

{ the program's log (CnPack's CnDebug, CodeSite): a program run from the IDE sends its System.Log entries -
  level, tag, text, detail - with TLogRelay.Install; the IDE takes them on a pipe of its own (LUMI_LOG_RELAY in the
  program's environment) and shows them in a TLogViewer }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Generics.Collections, System.SyncObjs, System.Log, System.Ipc.Pipe,
  Vcl.Timers, Vcl.LogViewer;
{$ENDREGION}

type
  TIdeProgramLog = class(TComponent)
  private
    FServer: TIpcPipeServer;
    FPipeName: string;
    { the pipe's messages (its threads') until the timer takes them on the main thread }
    FLock: TCriticalSection;
    FPending: TStringList;
    FTimer: TTimer;
    FEntries: TList<TLogEntry>;
    procedure Received(const AConnId: UInt64; const AData: TBytes);
    procedure TimerTick(ASender: TObject);
    procedure Take(const AMessage: string);
    procedure Add(const AEntry: TLogEntry);
  public
    { the panel's view of the entries }
    Viewer: TLogViewer;
    { a program said hello: its name and process id (the panel shown) }
    OnConnected: TProc<string, Integer>;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { what a program started from the IDE gets in its environment (LUMI_LOG_RELAY): the pipe opened the first
      time, the entries of the run before cleared }
    function RelayEnvironment: TArray<string>;
    procedure Clear;
    { the messages waiting taken now (a test's: the timer's otherwise) }
    procedure TakePending;
    property Entries: TList<TLogEntry> read FEntries;
    property PipeName: string read FPipeName;
  end;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows, System.Math, System.DateUtils, System.Json;
{$ENDREGION}

const
  { the entries kept, the oldest go }
  MaxProgramLogEntries = 50000;

constructor TIdeProgramLog.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FLock := TCriticalSection.Create;
  FPending := TStringList.Create;
  FEntries := TList<TLogEntry>.Create;
  FPipeName := 'lumiStudio-' + IntToStr(GetCurrentProcessId);
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 200;
  FTimer.Enabled := False;
  FTimer.OnTimer := TimerTick;
end;

destructor TIdeProgramLog.Destroy;
begin
  { the pipe's threads ended first: nothing comes in after }
  if Assigned(FServer) then
  begin
    FServer.Stop;
    FreeAndNil(FServer);
  end;
  FEntries.Free;
  FPending.Free;
  FLock.Free;
  inherited Destroy;
end;

function TIdeProgramLog.RelayEnvironment: TArray<string>;
begin
  if FServer = nil then
  begin
    var Server := TIpcPipeServer.Create(FPipeName);
    try
      Server.OnMessage := Received;
      Server.Start;
    except
      { no pipe (the name taken): the program runs without its log here }
      Server.Free;
      Exit(nil);
    end;
    FServer := Server;
    FTimer.Enabled := True;
  end;
  Clear;
  Result := ['LUMI_LOG_RELAY=pipe://' + FPipeName];
end;

procedure TIdeProgramLog.Clear;
begin
  FEntries.Clear;
  if Assigned(Viewer) then
    Viewer.Clear;
end;

procedure TIdeProgramLog.Received(const AConnId: UInt64; const AData: TBytes);
begin
  { a pipe thread's: only kept }
  var Text := TEncoding.UTF8.GetString(AData);
  FLock.Enter;
  try
    FPending.Add(Text);
  finally
    FLock.Leave;
  end;
end;

procedure TIdeProgramLog.TimerTick(ASender: TObject);
begin
  TakePending;
end;

procedure TIdeProgramLog.TakePending;
begin
  var Messages: TArray<string>;
  FLock.Enter;
  try
    Messages := FPending.ToStringArray;
    FPending.Clear;
  finally
    FLock.Leave;
  end;
  if Messages = nil then
    Exit;
  if Assigned(Viewer) then
    Viewer.BeginUpdate;
  try
    for var Message in Messages do
      Take(Message);
  finally
    if Assigned(Viewer) then
      Viewer.EndUpdate;
  end;
end;

procedure TIdeProgramLog.Add(const AEntry: TLogEntry);
begin
  FEntries.Add(AEntry);
  if FEntries.Count > MaxProgramLogEntries then
    FEntries.DeleteRange(0, FEntries.Count - MaxProgramLogEntries);
  if Assigned(Viewer) then
    Viewer.Log(AEntry);
end;

procedure TIdeProgramLog.Take(const AMessage: string);
begin
  var Doc: TJsonObject := nil;
  try
    Doc := TJsonObject.Parse(AMessage) as TJsonObject;
  except
    { not the relay's: left }
    Exit;
  end;
  if Doc = nil then
    Exit;
  try
    var Kind := Doc.S['type'];
    if Kind = 'hello' then
    begin
      if Assigned(OnConnected) then
        OnConnected(Doc.S['app'], Doc.I['pid']);
      Exit;
    end;
    if Kind <> 'batch' then
      Exit;

    { entries the program could not send in time }
    if Doc.I['dropped'] > 0 then
    begin
      var Lost := Default(TLogEntry);
      Lost.Timestamp := Now;
      Lost.Level := llWarning;
      Lost.Tag := 'log';
      Lost.Text := Format('%d entries dropped', [Doc.I['dropped']]);
      Add(Lost);
    end;

    var Items := Doc.A['items'];
    for var Index := 0 to Items.Count - 1 do
    begin
      var Item := Items.O[Index];
      var Entry := Default(TLogEntry);
      Entry.Timestamp := Now;
      if Item.S['time'] <> '' then
        try
          Entry.Timestamp := ISO8601ToDate(Item.S['time'], False);
        except
          Entry.Timestamp := Now;
        end;
      Entry.Level := TLogLevel(EnsureRange(Item.I['level'], Ord(Low(TLogLevel)), Ord(High(TLogLevel))));
      Entry.Tag := Item.S['tag'];
      Entry.Text := Item.S['text'];
      Entry.Detail := Item.S['detail'];
      Entry.DetailType := Item.S['detailType'];
      Add(Entry);
    end;
  finally
    Doc.Free;
  end;
end;

end.
