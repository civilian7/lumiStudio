unit Server.Admin;

{ Changing a server. Every change goes one way: the configuration to come is checked as the server itself would find it,
  put in place while the server is stopped, and the server is started; when it does not come up, everything is as it was
  before and runs again. All of it is asked for over the supervisor's pipe; without a supervisor only the files change.

  Whoever calls this needs the rights to the configuration's and the services' folders: they are the administrator. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Json,
  Server.Admin.Files;
{$ENDREGION}

const
  { how a change ended, and the exit code of lumiserverctl }
  ChangeDone = 0;
  { the check refused it: nothing is changed }
  ChangeRefused = 1;
  { it did not run and was taken back }
  ChangeTakenBack = 2;

  { FReport's "result" }
  ResultDone = 'done';
  ResultChecked = 'checked';
  ResultRefused = 'refused';
  ResultTakenBack = 'taken back';
  { taking it back failed as well: somebody must look }
  ResultBroken = 'broken';

type
  { a change that is refused before anything was touched }
  ERefusedChange = class(Exception);
  { no right to the pipe or a file }
  EAdminRights = class(Exception);

  TServerAdmin = class
  strict private type
    TChange = record
      { the configuration to come }
      Text: string;
      { the folder to come is prepared }
      HasServices: Boolean;
      SecretName, SecretValue: string;
    end;
  strict private
    FConfigFile: string;
    FDryRun, FNoRestart: Boolean;
    FHistory: THistory;
    FLock: THandle;
    { of the change under way: the file to put back, nil: there was none }
    FOldSecret: TBytes;
    FSecretFile: string;
    FReport: TJsonObject;
    FServices: TServicesFolder;
    FUserName: string;
    function Ask(const ACommand: string): TJsonObject;
    { runs in the supervisor when there is one }
    function Check(const AFileName: string; ANext, AWithDatabases: Boolean): TJsonObject;
    function Describe(const APackage: string; ANext: Boolean): TJsonObject;
    function Inspect(AQuestion: TJsonObject): TJsonObject;
    procedure HoldFiles;
    procedure ReleaseFiles;
    function ReadText: string;
    function ReadRoot: TJsonObject;
    procedure AddTexts(const AKey: string; ATexts: TJsonArray);
    { the way of every change; the result is in the report }
    procedure Apply(const AChange: TChange);
    procedure CheckChange(const AChange: TChange; AWithDatabases: Boolean = False);
    { puts the files in their places and another worker in that of the one that serves; takes all back when that one
      does not come up. A services folder the server has open needs the server stopped for it: one without releases }
    procedure PutInPlace(const AChange: TChange; const ABefore: string; const APaths: TArray<string>);
    procedure ReplaceFiles(const AChange: TChange; const ABefore: string);
    procedure RecordChange(const AChange: TChange; const AStamp: string; const APaths: TArray<string>);
    procedure UndoSecret;
    function IsServing: Boolean;
    { waits until the worker has stopped }
    procedure StopServer;
    { starts it and waits until it is ready; '' or why it is not }
    function StartServer: string;
    function TryStart: string;
    { another worker for the one that serves, which goes on until then; '' or why it still does }
    function ExchangeServer: string;
    function TryExchange: string;
    { around the work of a change: one at a time, a refusal into the report }
    procedure Change(const AAction: string; const AWork: TProc);
    procedure ApplyRoot(ARoot: TJsonObject; AHasServices: Boolean);
    procedure Stage(const APackageFile: string; const AShared: TArray<string>);
    procedure DropPackage(ARoot: TJsonObject; const APackage: string);
    procedure WarnAboutRoutes(ABefore, AAfter: TJsonObject);
    { the build of the service there is, against ANew }
    procedure CompareService(const APackage, AName: string; ANew: TJsonObject);
    { AText as a change, with the folder to come when packages come or go }
    { the release that is to come; refused when it is not in order }
    procedure ChooseRelease(const AName: string);
    function PrepareDraft(const AText: string; const APackages: TArray<string>): TChange;
  public
    { AServicesFolder: of the services, or an installation with releases; '' for the supervisor's, or the one this
      program is in }
    constructor Create(const AConfigFile, AServicesFolder: string);
    destructor Destroy; override;

    function HasSupervisor: Boolean;
    { the supervisor's answers, the caller's to free }
    function Status: TJsonObject;
    function RunningServices: TJsonObject;
    { the databases of the configuration, without passwords; with the state of their pools when the server runs }
    function Databases: TJsonObject;
    { an address that lets this user into the console, once and soon }
    function ConsoleAddress: string;
    { stops or starts the server and waits for it. A restart of one that serves loses no request }
    procedure Start;
    procedure Stop;
    procedure Restart;

    { the configuration as it is, looked at }
    function CheckNow(AWithDatabases: Boolean): TJsonObject;
    { '' when the log is on the console only }
    function LogFolder: string;

    { a package with its services, all of them; ASettings: the JSON of the settings of its only one. AShared: packages it
      requires that are none of the platform's }
    procedure AddService(const APackageFile, ASettings: string; const AShared: TArray<string>);
    { another build of a package whose services are there }
    procedure ReplaceService(const APackageFile: string; const AShared: TArray<string>);
    procedure EnableService(const AName: string; AEnabled: Boolean);
    procedure RemoveService(const AName: string);

    { AMaxPool 0 and ASecret '': as they are }
    procedure SetDatabase(const AName, AUri: string; AMaxPool: Integer; const ASecret: string);
    procedure RemoveDatabase(const AName: string);
    { AValue goes to Windows' keeping; a configuration names it "dpapi:<AName>" }
    procedure SetSecret(const AName, AValue: string);

    { a whole configuration, and with AFolder a whole folder of services }
    procedure ApplyFile(const AFileName, AFolder: string);
    { an installation's releases: "releases" with name, current and complete. The caller's to free }
    function Releases: TJsonObject;
    { runs a release that is there, with the configuration as it is }
    procedure UseRelease(const AName: string);
    { back to a configuration of the history; '' takes the last change back, its services as well }
    procedure Rollback(const AStamp: string);

    { A change put together elsewhere, step by step: the configuration AText and the package files it needs besides those
      that are there. ABefore is the text it was made from; when another one is there by now it is refused }
    procedure ApplyDraft(const AText, ABefore: string; const APackages: TArray<string>);
    { the check of it alone; Report has its "databases" with AWithDatabases }
    procedure CheckDraft(const AText: string; const APackages: TArray<string>; AWithDatabases: Boolean);
    { what a package that is to come has: Report has its "services", and warnings where one is there in another build }
    procedure LookAtPackage(const APackageFile: string; const AShared: TArray<string>);
    { the configuration as it is written; an empty object when there is none }
    function ConfigText: string;

    property DryRun: Boolean read FDryRun write FDryRun;
    property NoRestart: Boolean read FNoRestart write FNoRestart;
    property History: THistory read FHistory;
    { how the last change ended: ChangeDone ... }
    function ExitCode: Integer;
    { of the last change: action, result (ResultDone ...), changed, warnings, errors, server }
    property Report: TJsonObject read FReport;
    property ServicesFolder: TServicesFolder read FServices;
    { who the record of changes names; the account this program runs as when nobody says }
    property UserName: string read FUserName write FUserName;
  end;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.DateUtils,
  System.IOUtils,
  Winapi.Windows,
  Server.Config,
  Server.Control,
  Server.Inspection,
  Server.Releases,
  Server.Secrets,
  Server.Supervisor,
  Server.Admin.Log;
{$ENDREGION}

const
  { longer than the check itself may take }
  InspectMs = 90000;
  { the supervisor gives a worker its drainSeconds and 15 more }
  StopSeconds = 60;
  StartSeconds = 30;
  { the supervisor gives a worker StartSeconds of its own }
  ExchangeSeconds = 60;
  PollMs = 100;
  EmptyConfig = '{}';

function FindNamed(AEntries: TJsonArray; const AName: string): TJsonObject;
begin
  for var I := 0 to AEntries.Count - 1 do
    if AEntries.O[I].S['name'] = AName then
      Exit(AEntries.O[I]);
  Result := nil;
end;

function CurrentUser: string;
begin
  var Size: Cardinal := 256;
  var Buffer: array[0..255] of Char;
  Result := if GetUserName(@Buffer[0], Size) then string(PChar(@Buffer[0])) else '';
end;

constructor TServerAdmin.Create(const AConfigFile, AServicesFolder: string);
begin
  inherited Create;
  FConfigFile := ExpandFileName(AConfigFile);
  FHistory := THistory.Create(FConfigFile);
  FUserName := CurrentUser;
  FReport := TJsonObject.Create;
  SetSecretFolder(ExtractFilePath(FConfigFile));

  var Folder := AServicesFolder;
  if (Folder = '') and HasSupervisor then
  begin
    var Answer := autofree Status;
    Folder := if Answer.Contains('installation') then Answer.S['installation'] else Answer.S['services'];
  end;
  if Folder = '' then
  begin
    { <installation>\releases\<name>\lumiserverctl.exe }
    Folder := ExpandFileName(ExtractFilePath(ParamStr(0)) + '..\..');
    if not IsInstallation(Folder) then
      Folder := ExtractFilePath(ParamStr(0)) + 'services';
  end;
  FServices := TServicesFolder.Create(ExpandFileName(Folder));
end;

destructor TServerAdmin.Destroy;
begin
  ReleaseFiles;
  FReport.Free;
  inherited Destroy;
end;

{ the supervisor }

function TServerAdmin.HasSupervisor: Boolean;
begin
  var State := FindSupervisor(FConfigFile);
  if State = csForbidden then
    raise EAdminRights.Create('the supervisor of this server is asked by an administrator only');
  if State = csStranger then
    raise EAdminRights.Create('who answers for this server has fewer rights than this program: is it the supervisor? ' +
      'Start both as the same user, both or neither as an administrator');
  Result := State = csThere;
end;

function TServerAdmin.ConsoleAddress: string;
begin
  var Answer := autofree Ask('console');
  Result := Answer.S['address'];
end;

function TServerAdmin.Ask(const ACommand: string): TJsonObject;
begin
  if not HasSupervisor then
    raise ERefusedChange.CreateFmt('no supervisor runs %s: start one with lumiserver supervise', [FConfigFile]);
  var Question := autofree TJsonObject.Create;
  Question.S['command'] := ACommand;
  Question.S['user'] := FUserName;
  Result := AskSupervisor(FConfigFile, Question, 15000);
  if Result = nil then
    raise Exception.Create('the supervisor does not answer');
  if not Result.B['ok'] then
  begin
    var Text := Result.S['error'];
    Result.Free;
    raise Exception.Create(Text);
  end;
end;

function TServerAdmin.Status: TJsonObject;
begin
  Result := Ask('status');
end;

function TServerAdmin.RunningServices: TJsonObject;
begin
  Result := Ask('services');
end;

function TServerAdmin.Databases: TJsonObject;
begin
  var Root := autofree ReadRoot;
  var Pools: TJsonObject := nil;
  if HasSupervisor then
  begin
    var Answer := autofree Status;
    if Answer.O['worker'].B['ready'] then
      Pools := Ask('databases');
  end;
  try
    Result := TJsonObject.Create;
    var Entries := Result.A['databases'];
    var Configured := Root.O['databases'];
    for var I := 0 to Configured.Count - 1 do
    begin
      var Name := Configured.Names[I];
      var Entry := Entries.AddObject;
      var Pool := if Pools = nil then nil else FindNamed(Pools.A['databases'], Name);
      if Pool <> nil then
        Entry.Assign(Pool);
      Entry.S['name'] := Name;
      var Uri := Configured.O[Name].S['uri'];
      var Password := PasswordInUri(Uri);
      Entry.S['uri'] := if Password = '' then Uri else Uri.Replace(':' + Password + '@', ':***@');
    end;
  finally
    Pools.Free;
  end;
end;

function TServerAdmin.IsServing: Boolean;
begin
  var Answer := autofree Status;
  Result := Answer.S['state'] = 'running';
end;

procedure TServerAdmin.StopServer;
begin
  Ask('stop').Free;
  { its drainSeconds count from here; the supervisor ends it by force after them }
  var Deadline := GetTickCount64 + StopSeconds * 1000;
  repeat
    var Answer := autofree Status;
    if Answer.S['state'] = 'stopped' then
      Exit;
    { a long drain is the configuration's say: as long as requests are under way it is waited for }
    if Answer.O['worker'].I['activeRequests'] > 0 then
      Deadline := GetTickCount64 + StopSeconds * 1000;
    if GetTickCount64 > Deadline then
      raise Exception.Create('the server does not stop');
    Sleep(PollMs);
  until False;
end;

{ the errors a server that did not come up left in its log }
function ErrorsSince(const AFolder: string; ASince: TDateTime): string;
begin
  Result := '';
  if AFolder = '' then
    Exit;
  var Query := Default(TLogQuery);
  Query.Level := 'error';
  Query.Text := '[server]';
  Query.Since := ASince;
  Query.Count := 3;
  for var Line in ReadLog(AFolder, Query) do
  begin
    var Text := Line.Substring(Line.IndexOf(']') + 2);
    if not Result.Contains(Text) then
      Result := Result + (if Result = '' then '' else '; ') + Text;
  end;
end;

function TServerAdmin.TryStart: string;
begin
  var Started := Now;
  var Restarts: Integer;
  begin
    var Before := autofree Status;
    Restarts := Before.I['restarts'];
  end;
  Ask('start').Free;

  var Deadline := GetTickCount64 + StartSeconds * 1000;
  repeat
    var Answer := autofree Status;
    if Answer.O['worker'].B['ready'] then
      Exit('');
    if Answer.S['state'] = 'stopped' then
      Exit('the server was stopped');
    if Answer.I['restarts'] > Restarts then
    begin
      var Errors := ErrorsSince(LogFolder, Started);
      Exit(if Errors = '' then Format('the server ended with %d', [Answer.I['lastExitCode']]) else Errors);
    end;
    if GetTickCount64 > Deadline then
      Exit(Format('the server is not ready after %d seconds', [StartSeconds]));
    Sleep(PollMs);
  until False;
end;

function TServerAdmin.StartServer: string;
begin
  { whatever happens on the way, the change has not come up }
  try
    Result := TryStart;
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

procedure TServerAdmin.Start;
begin
  var Fault := StartServer;
  if Fault <> '' then
    raise Exception.Create(Fault);
end;

procedure TServerAdmin.Stop;
begin
  StopServer;
end;

function TServerAdmin.TryExchange: string;
begin
  var Started := Now;
  var Asked := autofree Ask('exchange');
  var Deadline := GetTickCount64 + ExchangeSeconds * 1000;
  repeat
    { one that was asked for after this one has the same files }
    var Answer := autofree Status;
    var Exchange := Answer.O['exchange'];
    if (Exchange.I['number'] >= Asked.I['exchange']) and Exchange.B['over'] then
    begin
      if Exchange.S['error'] = '' then
        Exit('');
      var Errors := ErrorsSince(LogFolder, Started);
      Exit(if Errors = '' then Exchange.S['error'] else Errors);
    end;
    if GetTickCount64 > Deadline then
      Exit(Format('no other worker serves after %d seconds', [ExchangeSeconds]));
    Sleep(PollMs);
  until False;
end;

function TServerAdmin.ExchangeServer: string;
begin
  try
    Result := TryExchange;
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

procedure TServerAdmin.Restart;
begin
  if IsServing then
  begin
    var Fault := ExchangeServer;
    if Fault <> '' then
      raise Exception.Create('the server goes on as it was: ' + Fault);
    Exit;
  end;
  StopServer;
  Start;
end;

{ the check }

function TServerAdmin.Inspect(AQuestion: TJsonObject): TJsonObject;
begin
  if not HasSupervisor then
  begin
    var Folder := if AQuestion.B['next'] then FServices.Next else FServices.Current;
    var ProgramFile := FServices.ProgramFile(AQuestion.B['next']);
    var FileName := AQuestion.S['file'];
    if AQuestion.S['command'] = 'describe' then
      Exit(InspectPackage(TPath.Combine(Folder, FileName), Folder, ProgramFile));
    Exit(InspectConfig(TPath.Combine(ExtractFilePath(FConfigFile), FileName), Folder, AQuestion.B['databases'],
      ProgramFile));
  end;

  if AQuestion.B['next'] and (FServices.Installation <> '') then
    AQuestion.S['release'] := FServices.NextRelease;
  var Answer := autofree AskSupervisor(FConfigFile, AQuestion, InspectMs);
  if Answer = nil then
    raise Exception.Create('the supervisor does not answer');
  if not Answer.B['ok'] then
    raise Exception.Create(Answer.S['error']);
  Result := Answer.ExtractObject('report');
end;

function TServerAdmin.Check(const AFileName: string; ANext, AWithDatabases: Boolean): TJsonObject;
begin
  var Question := autofree TJsonObject.Create;
  Question.S['command'] := 'check';
  Question.S['file'] := AFileName;
  Question.B['next'] := ANext;
  Question.B['databases'] := AWithDatabases;
  Result := Inspect(Question);
end;

function TServerAdmin.Describe(const APackage: string; ANext: Boolean): TJsonObject;
begin
  var Question := autofree TJsonObject.Create;
  Question.S['command'] := 'describe';
  Question.S['file'] := APackage;
  Question.B['next'] := ANext;
  Result := Inspect(Question);
  if not Result.B['ok'] then
  begin
    var Text := Result.A['errors'].S[0];
    Result.Free;
    raise ERefusedChange.Create(Text);
  end;
end;

function TServerAdmin.CheckNow(AWithDatabases: Boolean): TJsonObject;
begin
  Result := Check(ExtractFileName(FConfigFile), False, AWithDatabases);
end;

function TServerAdmin.LogFolder: string;
begin
  if not HasSupervisor then
    Exit(LogFolderOf(FConfigFile, ''));
  { the configuration may name another one since the supervisor started }
  var Answer := autofree Status;
  Result := LogFolderOf(FConfigFile, Answer.S['log']);
end;

{ the files }

procedure TServerAdmin.HoldFiles;
begin
  var Handle := CreateFile(PChar(FConfigFile + '.lock'), GENERIC_WRITE, 0, nil, CREATE_ALWAYS, FILE_FLAG_DELETE_ON_CLOSE,
    0);
  if Handle = INVALID_HANDLE_VALUE then
  begin
    var Code := GetLastError;
    if Code = ERROR_SHARING_VIOLATION then
      raise ERefusedChange.Create('another change of this server is under way');
    if Code = ERROR_ACCESS_DENIED then
      raise EAdminRights.CreateFmt('no right to write to %s', [ExtractFilePath(FConfigFile)]);
    raise EInOutError.CreateFmt('%s.lock: %s', [FConfigFile, SysErrorMessage(Code)]);
  end;
  FLock := Handle;
end;

procedure TServerAdmin.ReleaseFiles;
begin
  if FLock <> 0 then
    CloseHandle(FLock);
  FLock := 0;
end;

function TServerAdmin.ReadText: string;
begin
  { a new installation }
  if not FileExists(FConfigFile) then
    Exit(EmptyConfig);
  Result := TFile.ReadAllText(FConfigFile, TEncoding.UTF8);
end;

function ParseRoot(const AText: string): TJsonObject;
begin
  var Parsed: TJsonBaseObject := nil;
  try
    Parsed := TJsonBaseObject.Parse(AText);
  except
    on E: EJsonParserException do
      raise ERefusedChange.Create('the configuration is not JSON: ' + E.Message);
  end;
  if not (Parsed is TJsonObject) then
  begin
    Parsed.Free;
    raise ERefusedChange.Create('the configuration must be a JSON object');
  end;
  Result := TJsonObject(Parsed);
end;

function TServerAdmin.ReadRoot: TJsonObject;
begin
  Result := ParseRoot(ReadText);
end;

procedure TServerAdmin.AddTexts(const AKey: string; ATexts: TJsonArray);
begin
  for var I := 0 to ATexts.Count - 1 do
    FReport.A[AKey].Add(ATexts.S[I]);
end;

{ the change }

procedure TServerAdmin.RecordChange(const AChange: TChange; const AStamp: string; const APaths: TArray<string>);
begin
  var Entry := autofree TJsonObject.Create;
  Entry.S['time'] := DateToISO8601(Now, False);
  Entry.S['user'] := FUserName;
  Entry.S['action'] := FReport.S['action'];
  for var Path in APaths do
    Entry.A['changed'].Add(Path);
  Entry.S['result'] := FReport.S['result'];
  { the configuration before it }
  Entry.S['before'] := AStamp;
  Entry.B['services'] := AChange.HasServices;
  if AChange.HasServices and (FServices.Installation <> '') then
    Entry.S['release'] := FServices.ReleaseBefore;
  { what a rollback can take back: a secret is not kept anywhere }
  Entry.B['configuration'] := AChange.SecretName = '';
  FHistory.AddChange(Entry);
end;

{ the configuration to come beside the one there is, so that what is relative in it is found }
procedure TServerAdmin.CheckChange(const AChange: TChange; AWithDatabases: Boolean);
begin
  var Candidate := FConfigFile + NextFolder;
  TFile.WriteAllBytes(Candidate, TEncoding.UTF8.GetBytes(AChange.Text));
  try
    var Checked := autofree Check(ExtractFileName(Candidate), AChange.HasServices, AWithDatabases);
    if AWithDatabases then
      FReport.A['databases'].Assign(Checked.A['databases']);
    AddTexts('warnings', Checked.A['warnings']);
    if Checked.B['ok'] then
      Exit;
    AddTexts('errors', Checked.A['errors']);
    raise ERefusedChange.Create('');
  finally
    System.SysUtils.DeleteFile(Candidate);
  end;
end;

procedure TServerAdmin.ReplaceFiles(const AChange: TChange; const ABefore: string);
begin
  if AChange.HasServices then
    FServices.PutNextInPlace;
  try
    if AChange.Text <> ABefore then
      ReplaceText(FConfigFile, AChange.Text);
  except
    if AChange.HasServices then
      FServices.PutPreviousBack;
    raise;
  end;
end;

function ServesSomething(const AText: string): Boolean;
begin
  Result := False;
  var Root := autofree ParseRoot(AText);
  if not Root.Contains('services') then
    Exit;
  var Services := Root.O['services'];
  for var I := 0 to Services.Count - 1 do
  begin
    var Service := Services.O[Services.Names[I]];
    Result := Result or not Service.Contains('enabled') or Service.B['enabled'];
  end;
end;

procedure TServerAdmin.UndoSecret;
begin
  if FSecretFile = '' then
    Exit;
  if FOldSecret = nil then
    System.SysUtils.DeleteFile(FSecretFile)
  else
    TFile.WriteAllBytes(FSecretFile, FOldSecret);
  FSecretFile := '';
end;

procedure TServerAdmin.PutInPlace(const AChange: TChange; const ABefore: string; const APaths: TArray<string>);
begin
  var State := 'none';
  if HasSupervisor then
  begin
    var Answer := autofree Status;
    State := Answer.S['state'];
  end;
  var IsActive := (State <> 'none') and (State <> 'stopped');
  if IsActive and FNoRestart and AChange.HasServices then
    raise ERefusedChange.Create('the services folder is in use while the server runs: without --no-restart, or stop it');
  var HasServices := ServesSomething(AChange.Text);
  { one that was stopped because it had nothing to serve starts with its first service }
  var MustRestart := (IsActive or ((State = 'stopped') and HasServices and not ServesSomething(ABefore))) and
    not FNoRestart;
  var GoesOn := (State = 'running') and MustRestart and HasServices and
    (not AChange.HasServices or (FServices.Installation <> ''));

  var HadFile := FileExists(FConfigFile);
  var Stamp := if HadFile then FHistory.Keep(ABefore) else '';
  try
    if IsActive and MustRestart and not GoesOn then
      StopServer;
    ReplaceFiles(AChange, ABefore);
  except
    { it has taken back what it did }
    UndoSecret;
    if IsActive and MustRestart and not GoesOn then
      Ask('start').Free;
    raise;
  end;

  var Fault := if GoesOn then ExchangeServer else if MustRestart and HasServices then StartServer else '';
  if Fault = '' then
  begin
    FSecretFile := '';
    FReport.S['result'] := ResultDone;
    FReport.S['server'] := if State = 'none' then 'no supervisor runs: the change is there at the next start'
      else if IsActive and FNoRestart then 'not restarted: the change is there at the next start'
      else if not MustRestart then 'stopped, as before'
      else if HasServices then 'running'
      else 'stopped: there is no service to serve';
    RecordChange(AChange, Stamp, APaths);
    Exit;
  end;

  FReport.A['errors'].Add(HideSecrets(Fault));
  FReport.S['result'] := ResultTakenBack;
  try
    { not when another address of the same port was the change: the server had to leave its own for it }
    GoesOn := GoesOn and IsServing;
    if not GoesOn then
      StopServer;
    if AChange.HasServices then
      FServices.PutPreviousBack;
    if HadFile then
      ReplaceText(FConfigFile, ABefore)
    else
      System.SysUtils.DeleteFile(FConfigFile);
    UndoSecret;
    { one that did not run before is tried as it was, and not waited for }
    Fault := '';
    if (State = 'running') and not GoesOn then
      Fault := StartServer
    else if IsActive and not GoesOn then
      Ask('start').Free;
    FReport.S['server'] := if Fault = '' then 'as before' else 'does not run as before either: ' + Fault;
  except
    on E: Exception do
    begin
      FReport.S['result'] := ResultBroken;
      FReport.S['server'] := 'the change could not be taken back: ' + HideSecrets(E.Message);
    end;
  end;
  RecordChange(AChange, Stamp, APaths);
end;

procedure TServerAdmin.Apply(const AChange: TChange);
begin
  var Text := ReadText;
  var Before := autofree ParseRoot(Text);
  var After := autofree ParseRoot(AChange.Text);
  var Paths := ChangedPaths(Before, After);
  if AChange.SecretName <> '' then
    Paths := Paths + ['secret ' + AChange.SecretName];
  if AChange.HasServices then
    Paths := Paths + [if FServices.Installation <> '' then 'release ' + FServices.NextRelease else 'the services folder'];
  for var Path in Paths do
    FReport.A['changed'].Add(Path);
  if Length(Paths) = 0 then
  begin
    FReport.S['result'] := ResultDone;
    FReport.S['server'] := 'nothing to change';
    Exit;
  end;

  try
    { the check reads it from its place }
    if AChange.SecretName <> '' then
    begin
      var FileName := SecretFile(AChange.SecretName);
      FOldSecret := if FileExists(FileName) then TFile.ReadAllBytes(FileName) else nil;
      FSecretFile := FileName;
      WriteSecret(AChange.SecretName, AChange.SecretValue);
    end;
    CheckChange(AChange);
    if FDryRun then
    begin
      FReport.S['result'] := ResultChecked;
      Exit;
    end;
    if ReadText <> Text then
      raise ERefusedChange.CreateFmt('%s was changed by somebody else meanwhile', [FConfigFile]);
    if AChange.HasServices then
      FServices.Seal;
    PutInPlace(AChange, Text, Paths);
  finally
    { nothing to do after a change that was made }
    UndoSecret;
  end;
end;

procedure TServerAdmin.Change(const AAction: string; const AWork: TProc);
begin
  HoldFiles;
  try
    FReport.Clear;
    FReport.S['action'] := AAction;
    FReport.A['changed'];
    FReport.A['errors'];
    FReport.A['warnings'];
    FServices.Repair;
    try
      AWork();
    except
      { a refusal of the check has its errors in the report }
      on E: ERefusedChange do
      begin
        if E.Message <> '' then
          FReport.A['errors'].Add(HideSecrets(E.Message));
        FReport.S['result'] := ResultRefused;
      end;
    end;
  finally
    FServices.DropRest;
    ReleaseFiles;
  end;
end;

function TServerAdmin.ExitCode: Integer;
begin
  var Outcome := FReport.S['result'];
  Result := if (Outcome = ResultDone) or (Outcome = ResultChecked) then ChangeDone
    else if (Outcome = ResultTakenBack) or (Outcome = ResultBroken) then ChangeTakenBack
    else ChangeRefused;
end;

procedure TServerAdmin.ApplyRoot(ARoot: TJsonObject; AHasServices: Boolean);
begin
  var Coming := Default(TChange);
  Coming.Text := ARoot.ToJSON(False) + sLineBreak;
  Coming.HasServices := AHasServices;
  Apply(Coming);
end;

{ the services }

procedure RequireService(ARoot: TJsonObject; const AName: string);
begin
  if not ARoot.O['services'].Contains(AName) then
    raise ERefusedChange.CreateFmt('the configuration has no service "%s"', [AName]);
end;

{ the services of the configuration that are in the package AFile }
function ServicesOf(ARoot: TJsonObject; const AFile: string): TArray<string>;
begin
  Result := nil;
  var Services := ARoot.O['services'];
  for var I := 0 to Services.Count - 1 do
    if SameText(Services.O[Services.Names[I]].S['package'], AFile) then
      Result := Result + [Services.Names[I]];
end;

function FindRoute(AService, ARoute: TJsonObject): TJsonObject;
begin
  var Routes := AService.A['routes'];
  for var I := 0 to Routes.Count - 1 do
    if (Routes.O[I].S['method'] = ARoute.S['method']) and (Routes.O[I].S['path'] = ARoute.S['path']) then
      Exit(Routes.O[I]);
  Result := nil;
end;

{ what callers of the service will notice }
procedure TServerAdmin.WarnAboutRoutes(ABefore, AAfter: TJsonObject);
begin
  for var I := 0 to ABefore.A['routes'].Count - 1 do
  begin
    var Old := ABefore.A['routes'].O[I];
    var Place := Old.S['method'] + ' ' + Old.S['path'];
    var New := FindRoute(AAfter, Old);
    if New = nil then
      FReport.A['warnings'].Add(Place + ' is there no more')
    else
      for var Key in ['input', 'answer'] do
        if New.S[Key] <> Old.S[Key] then
          FReport.A['warnings'].Add(Format('%s: the %s was %s and is %s', [Place, Key,
            if Old.S[Key] = '' then 'none' else Old.S[Key], if New.S[Key] = '' then 'none' else New.S[Key]]));
  end;
end;

{ the folder to come: the one there is with these packages }
procedure TServerAdmin.Stage(const APackageFile: string; const AShared: TArray<string>);
begin
  for var FileName in [APackageFile] + AShared do
    if not SameText(ExtractFileExt(FileName), '.fpl') or not FileExists(FileName) then
      raise ERefusedChange.CreateFmt('%s is no .fpl file that is there', [FileName]);
  FServices.Prepare(FServices.Current);
  for var FileName in [APackageFile] + AShared do
    TFile.Copy(FileName, TPath.Combine(FServices.Next, ExtractFileName(FileName)), True);
end;

{ a package no service is in any more goes from the folder to come }
procedure TServerAdmin.DropPackage(ARoot: TJsonObject; const APackage: string);
begin
  if (APackage <> '') and (Length(ServicesOf(ARoot, APackage)) = 0) then
    System.SysUtils.DeleteFile(TPath.Combine(FServices.Next, APackage));
end;

procedure TServerAdmin.AddService(const APackageFile, ASettings: string; const AShared: TArray<string>);
begin
  var Package := ExtractFileName(APackageFile);
  Change('service add ' + Package,
    procedure
    begin
      var Root := autofree ReadRoot;
      if Length(ServicesOf(Root, Package)) > 0 then
        raise ERefusedChange.CreateFmt('%s is there already: service replace', [Package]);
      Stage(APackageFile, AShared);
      var Described := autofree Describe(Package, True);
      var Found := Described.A['services'];
      if (ASettings <> '') and (Found.Count > 1) then
        raise ERefusedChange.CreateFmt('%s has %d services: write their settings into the configuration and use apply',
          [Package, Found.Count]);

      for var I := 0 to Found.Count - 1 do
      begin
        var Name := Found.O[I].S['name'];
        if Root.O['services'].Contains(Name) then
          raise ERefusedChange.CreateFmt('the service "%s" is in %s already: service replace', [Name,
            Root.O['services'].O[Name].S['package']]);
        var Entry := Root.O['services'].O[Name];
        Entry.S['package'] := Package;
        if ASettings <> '' then
          Entry.O['settings'] := ParseRoot(ASettings);
      end;
      ApplyRoot(Root, True);
    end);
end;

procedure TServerAdmin.CompareService(const APackage, AName: string; ANew: TJsonObject);
begin
  { a file that is broken or gone is no reason to keep it }
  try
    var Described := autofree Describe(APackage, False);
    var Old := FindNamed(Described.A['services'], AName);
    if Old <> nil then
      WarnAboutRoutes(Old, ANew);
  except
    on E: ERefusedChange do
      FReport.A['warnings'].Add('the build there is cannot be compared: ' + E.Message);
  end;
end;

procedure TServerAdmin.ReplaceService(const APackageFile: string; const AShared: TArray<string>);
begin
  var Package := ExtractFileName(APackageFile);
  Change('service replace ' + Package,
    procedure
    begin
      var Root := autofree ReadRoot;
      Stage(APackageFile, AShared);
      var Described := autofree Describe(Package, True);
      var Found := Described.A['services'];
      for var Name in ServicesOf(Root, Package) do
        if FindNamed(Found, Name) = nil then
          raise ERefusedChange.CreateFmt('%s has no service "%s" any more: service remove first', [Package, Name]);

      var Replaced := 0;
      for var I := 0 to Found.Count - 1 do
      begin
        var Name := Found.O[I].S['name'];
        if not Root.O['services'].Contains(Name) then
          Continue;
        Inc(Replaced);
        var Entry := Root.O['services'].O[Name];
        var OldPackage := Entry.S['package'];
        CompareService(OldPackage, Name, Found.O[I]);
        Entry.S['package'] := Package;
        DropPackage(Root, OldPackage);
      end;
      if Replaced = 0 then
        raise ERefusedChange.CreateFmt('the configuration has none of the services of %s: service add', [Package]);
      ApplyRoot(Root, True);
    end);
end;

procedure TServerAdmin.EnableService(const AName: string; AEnabled: Boolean);
begin
  Change('service ' + (if AEnabled then 'enable ' else 'disable ') + AName,
    procedure
    begin
      var Root := autofree ReadRoot;
      RequireService(Root, AName);
      var Entry := Root.O['services'].O[AName];
      if AEnabled then
        Entry.Remove('enabled')
      else
        Entry.B['enabled'] := False;
      ApplyRoot(Root, False);
    end);
end;

procedure TServerAdmin.RemoveService(const AName: string);
begin
  Change('service remove ' + AName,
    procedure
    begin
      var Root := autofree ReadRoot;
      RequireService(Root, AName);
      var Package := Root.O['services'].O[AName].S['package'];
      Root.O['services'].Remove(AName);
      var IsUnused := Length(ServicesOf(Root, Package)) = 0;
      if IsUnused then
      begin
        FServices.Prepare(FServices.Current);
        DropPackage(Root, Package);
      end;
      ApplyRoot(Root, IsUnused);
    end);
end;

{ the databases and the secrets }

procedure TServerAdmin.SetDatabase(const AName, AUri: string; AMaxPool: Integer; const ASecret: string);
begin
  Change('db set ' + AName,
    procedure
    begin
      { what is on a command line is in the list of processes and in the shell's history }
      if PasswordInUri(AUri) <> '' then
        raise ERefusedChange.Create('the address has a password: keep it with "secret set <name>" and give --secret <name>');
      var Root := autofree ReadRoot;
      if (AUri = '') and not Root.O['databases'].Contains(AName) then
        raise ERefusedChange.CreateFmt('the database "%s" is new: it needs --uri', [AName]);
      var Entry := Root.O['databases'].O[AName];
      if AUri <> '' then
        Entry.S['uri'] := AUri;
      if AMaxPool > 0 then
        Entry.I['maxPool'] := AMaxPool;
      if ASecret <> '' then
        Entry.S['password'] := 'dpapi:' + ASecret;
      ApplyRoot(Root, False);
    end);
end;

procedure TServerAdmin.RemoveDatabase(const AName: string);
begin
  Change('db remove ' + AName,
    procedure
    begin
      var Root := autofree ReadRoot;
      if not Root.O['databases'].Contains(AName) then
        raise ERefusedChange.CreateFmt('the configuration has no database "%s"', [AName]);
      Root.O['databases'].Remove(AName);
      FReport.A['warnings'].Add('a service that asks for it without saying so (UsesDatabase) answers 500 from now on');
      ApplyRoot(Root, False);
    end);
end;

procedure TServerAdmin.SetSecret(const AName, AValue: string);
begin
  Change('secret set ' + AName,
    procedure
    begin
      if AValue = '' then
        raise ERefusedChange.Create('the secret is empty');
      var Coming := Default(TChange);
      Coming.Text := ReadText;
      Coming.SecretName := AName;
      Coming.SecretValue := AValue;
      { kept for a configuration that will name it: nothing to check or to start again }
      if not Coming.Text.Contains('"dpapi:' + AName + '"') then
      begin
        FReport.A['changed'].Add('secret ' + AName);
        if not FDryRun then
          WriteSecret(AName, AValue);
        FReport.S['result'] := if FDryRun then ResultChecked else ResultDone;
        FReport.S['server'] := 'the configuration does not name it yet: "dpapi:' + AName + '"';
        if not FDryRun then
          RecordChange(Coming, '', ['secret ' + AName]);
        Exit;
      end;
      Apply(Coming);
    end);
end;

procedure TServerAdmin.ApplyFile(const AFileName, AFolder: string);
begin
  Change('apply ' + ExtractFileName(AFileName),
    procedure
    begin
      if not FileExists(AFileName) then
        raise ERefusedChange.CreateFmt('%s is not there', [AFileName]);
      if (AFolder <> '') and not DirectoryExists(AFolder) then
        raise ERefusedChange.CreateFmt('the folder %s is not there', [AFolder]);
      var Coming := Default(TChange);
      Coming.Text := TFile.ReadAllText(AFileName, TEncoding.UTF8);
      Coming.HasServices := AFolder <> '';
      if Coming.HasServices then
        FServices.Prepare(AFolder);
      Apply(Coming);
    end);
end;

function TServerAdmin.Releases: TJsonObject;
begin
  if FServices.Installation = '' then
    raise ERefusedChange.Create('this server has no releases: it was started without --installation');
  Result := TJsonObject.Create;
  FServices.ListReleases(Result.A['releases']);
end;

procedure TServerAdmin.ChooseRelease(const AName: string);
begin
  var Fault := FServices.Choose(AName);
  if Fault <> '' then
    raise ERefusedChange.CreateFmt('release %s: %s', [AName, Fault]);
end;

procedure TServerAdmin.UseRelease(const AName: string);
begin
  Change('release use ' + AName,
    procedure
    begin
      if FServices.Installation = '' then
        raise ERefusedChange.Create('this server has no releases: it was started without --installation');
      if SameText(AName, CurrentRelease(FServices.Installation)) then
      begin
        FReport.S['result'] := ResultDone;
        FReport.S['server'] := 'nothing to change';
        Exit;
      end;
      ChooseRelease(AName);
      var Coming := Default(TChange);
      Coming.Text := ReadText;
      Coming.HasServices := True;
      Apply(Coming);
    end);
end;

procedure TServerAdmin.Rollback(const AStamp: string);
begin
  Change('rollback' + (if AStamp = '' then '' else ' ' + AStamp),
    procedure
    begin
      var Coming := Default(TChange);
      if AStamp <> '' then
        Coming.Text := FHistory.TextOf(AStamp)
      else
      begin
        var Changes := autofree TJsonArray.Create;
        FHistory.ReadChanges(Changes, 100);
        var Last: TJsonObject := nil;
        for var I := Changes.Count - 1 downto 0 do
          if (Changes.O[I].S['result'] = ResultDone) and Changes.O[I].B['configuration'] then
            Last := Changes.O[I];
        if Last = nil then
          raise ERefusedChange.Create('there is no change to take back');
        Coming.Text := if Last.S['before'] = '' then EmptyConfig else FHistory.TextOf(Last.S['before']);
        Coming.HasServices := Last.B['services'];
        if Coming.HasServices and (FServices.Installation <> '') then
          ChooseRelease(Last.S['release'])
        else if Coming.HasServices then
        begin
          if not DirectoryExists(FServices.Previous) then
            raise ERefusedChange.CreateFmt('the services of before are not in %s any more', [FServices.Previous]);
          FServices.Prepare(FServices.Previous);
        end;
      end;
      Apply(Coming);
    end);
end;

{ a change made elsewhere }

function TServerAdmin.ConfigText: string;
begin
  Result := ReadText;
end;

function PackagesOf(ARoot: TJsonObject): TArray<string>;
begin
  Result := nil;
  if not ARoot.Contains('services') then
    Exit;
  var Services := ARoot.O['services'];
  for var I := 0 to Services.Count - 1 do
    Result := Result + [Services.O[Services.Names[I]].S['package']];
end;

function TServerAdmin.PrepareDraft(const AText: string; const APackages: TArray<string>): TChange;
begin
  Result := Default(TChange);
  Result.Text := AText;
  var Before := autofree ReadRoot;
  var After := autofree ParseRoot(AText);
  var Unused: TArray<string> := nil;
  for var Package in PackagesOf(Before) do
    if Length(ServicesOf(After, Package)) = 0 then
      Unused := Unused + [Package];
  Result.HasServices := (Length(APackages) > 0) or (Length(Unused) > 0);
  if not Result.HasServices then
    Exit;

  if Length(APackages) = 0 then
    FServices.Prepare(FServices.Current)
  else
    Stage(APackages[0], Copy(APackages, 1, Length(APackages) - 1));
  for var Package in Unused do
    DropPackage(After, Package);
end;

procedure TServerAdmin.ApplyDraft(const AText, ABefore: string; const APackages: TArray<string>);
begin
  Change('console',
    procedure
    begin
      if ReadText <> ABefore then
        raise ERefusedChange.CreateFmt('%s was changed by somebody else meanwhile', [FConfigFile]);
      var Coming := PrepareDraft(AText, APackages);
      Apply(Coming);
    end);
end;

procedure TServerAdmin.CheckDraft(const AText: string; const APackages: TArray<string>; AWithDatabases: Boolean);
begin
  Change('check',
    procedure
    begin
      var Coming := PrepareDraft(AText, APackages);
      CheckChange(Coming, AWithDatabases);
      FReport.S['result'] := ResultChecked;
    end);
end;

procedure TServerAdmin.LookAtPackage(const APackageFile: string; const AShared: TArray<string>);
begin
  Change('look at ' + ExtractFileName(APackageFile),
    procedure
    begin
      Stage(APackageFile, AShared);
      var Described := autofree Describe(ExtractFileName(APackageFile), True);
      FReport.A['services'].Assign(Described.A['services']);
      var Root := autofree ReadRoot;
      var Found := FReport.A['services'];
      for var I := 0 to Found.Count - 1 do
      begin
        var Name := Found.O[I].S['name'];
        if Root.Contains('services') and Root.O['services'].Contains(Name) then
          CompareService(Root.O['services'].O[Name].S['package'], Name, Found.O[I]);
      end;
      FReport.S['result'] := ResultChecked;
    end);
end;

end.
