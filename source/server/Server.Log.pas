unit Server.Log;

{ Where the server's log goes: the console, and a file a day when the configuration names a folder. Every line, also of
  the platform's own units, has the secrets taken out on its way. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

{ sends the program's log to the console and, AFolder not empty, to AFolder\server-2026-12-31.log; AName: another
  first word, for a second process that logs into the folder }
procedure OpenServerLog(const AFolder: string; const AName: string = 'server');
procedure CloseServerLog;
{ AText and a line break to the program's output, in UTF-8 }
procedure WriteOutput(const AText: string);

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.SyncObjs,
  System.IOUtils,
  System.Log,
  Winapi.Windows,
  Server.Secrets;
{$ENDREGION}

type
  TServerLogHandler = class(TInterfacedObject, ILogHandler)
  strict private
    FFile: THandleStream;
    FFileName: string;
    FFolder: string;
    FGuard: TCriticalSection;
    FName: string;
    procedure CloseFile;
    procedure WriteToFile(const ALine: string; ATime: TDateTime);
  public
    constructor Create(const AFolder, AName: string);
    destructor Destroy; override;
    procedure Close;
    procedure Flush;
    procedure Write(const AEntry: TLogEntry);
  end;

var
  Handler: ILogHandler;

procedure WriteOutput(const AText: string);
begin
  var Bytes := TEncoding.UTF8.GetBytes(AText + sLineBreak);
  FileWrite(StdOutputHandle, Bytes[0], Length(Bytes));
end;

constructor TServerLogHandler.Create(const AFolder, AName: string);
begin
  inherited Create;
  FName := AName;
  FFolder := AFolder;
  FGuard := TCriticalSection.Create;
end;

destructor TServerLogHandler.Destroy;
begin
  Close;
  FGuard.Free;
  inherited Destroy;
end;

procedure TServerLogHandler.CloseFile;
begin
  if FFile <> nil then
    CloseHandle(FFile.Handle);
  FreeAndNil(FFile);
  FFileName := '';
end;

procedure TServerLogHandler.Close;
begin
  FGuard.Enter;
  try
    CloseFile;
  finally
    FGuard.Leave;
  end;
end;

procedure TServerLogHandler.Flush;
begin
  { a line is written through at once }
end;

procedure TServerLogHandler.WriteToFile(const ALine: string; ATime: TDateTime);
begin
  var FileName := TPath.Combine(FFolder, FName + '-' + FormatDateTime('yyyy-mm-dd', ATime) + '.log');
  if FileName <> FFileName then
  begin
    CloseFile;
    ForceDirectories(FFolder);
    { opened to append: while one worker follows another both write, each line at the end the file has by then }
    var Opened := CreateFile(PChar(FileName), FILE_APPEND_DATA, FILE_SHARE_READ or FILE_SHARE_WRITE, nil, OPEN_ALWAYS,
      FILE_ATTRIBUTE_NORMAL, 0);
    if Opened = INVALID_HANDLE_VALUE then
      RaiseLastOSError;
    FFile := THandleStream.Create(Opened);
    FFileName := FileName;
  end;
  var Bytes := TEncoding.UTF8.GetBytes(ALine + sLineBreak);
  FFile.WriteBuffer(Bytes[0], Length(Bytes));
end;

procedure TServerLogHandler.Write(const AEntry: TLogEntry);
begin
  var Text := AEntry.Text;
  if AEntry.Detail <> '' then
    Text := Text + ' | ' + AEntry.Detail;
  Text := HideSecrets(Text).Replace(#13, ' ').Replace(#10, ' ');
  var Level := case AEntry.Level of llTrace: 'TRACE'; llDebug: 'DEBUG'; llInfo: 'INFO'; llWarning: 'WARN'; else 'ERROR';
  var Line := Format('%s %-5s [%s] %s', [FormatDateTime('yyyy-mm-dd hh:nn:ss.zzz', AEntry.Timestamp), Level,
    AEntry.Tag, Text]);

  FGuard.Enter;
  try
    WriteOutput(Line);
    if FFolder <> '' then
      try
        WriteToFile(Line, AEntry.Timestamp);
      except
        { a full disk must not fail the requests; the console still has the line }
        on E: Exception do
          WriteOutput('the log file cannot be written: ' + E.Message);
      end;
  finally
    FGuard.Leave;
  end;
end;

procedure OpenServerLog(const AFolder, AName: string);
begin
  CloseServerLog;
  Handler := TServerLogHandler.Create(AFolder, AName);
  TLog.Instance.AddHandler(Handler);
end;

procedure CloseServerLog;
begin
  if Handler = nil then
    Exit;
  TLog.Instance.RemoveHandler(Handler);
  Handler.Close;
  Handler := nil;
end;

finalization
  CloseServerLog;

end.
