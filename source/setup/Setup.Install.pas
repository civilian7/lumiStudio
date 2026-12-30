unit Setup.Install;

{
  Inno Setup
  Copyright (C) 1997-2026 Jordan Russell
  Portions by Martijn Laan
  For conditions of distribution and use, see LICENSE-InnoSetup.txt.

  Altered for lumi: what Setup.Install.pas does, in its order and with its uninstall key and log, written anew: the
  files are unpacked by several threads beside their places and checked, then moved into them, and all of it is taken
  back when a step fails (Setup.Undo). }

interface

{$REGION 'uses'}
uses
  Winapi.Windows, System.SysUtils, System.Json, Setup.Common, Setup.Payload, Setup.Undo, Setup.UninstallLog, Setup.InUse,
  Setup.Extras;
{$ENDREGION}

type
  { it did not begin: nothing was changed (the text says why) }
  ERefused = class(ESetupError);
  ECancelled = class(ESetupError);

  TChoice = (chDefault, chYes, chNo);

  TSetupOptions = record
    Dir, Language: string;
    { /TASKS= (exactly these) and /MERGETASKS= (these too; !name: not) }
    HasTasks: Boolean;
    Tasks, MergeTasks: TArray<string>;
    { /ALLUSERS yes, /CURRENTUSER no }
    AllUsers: TChoice;
    { no window: the choices are those of before, or the defaults }
    Silent: Boolean;
    { the programs that use the files closed, and started again }
    CloseApplications, RestartApplications: TChoice;
    ForceClose: Boolean;
  end;

  { an installation of the same AppId }
  TPrevious = record
    Found, AllUsers: Boolean;
    Dir, Version, Group, Language: string;
    Tasks, OtherTasks: TArray<string>;
  end;

  TSetupTask = record
    Name, Text, Group: string;
    Selected: Boolean;
    { /TASKS or /MERGETASKS names it }
    Named: Boolean;
    { shown for the first time, but without a window: neither chosen nor refused }
    NotOffered: Boolean;
  end;

  { ADone of ATotal bytes; False: the user cancels }
  TProgress = reference to function(ADone, ATotal: Int64): Boolean;

  TFilePart = record
    Chunk, Offset, Size: Integer;
    FileOffset: Int64;
    Hash: THashBytes;
    IsProgram: Boolean;
  end;

  TPlannedFile = record
    Target, Stage, Moved: string;
    Size: Int64;
    Time: Int64;
    Parts: TArray<TFilePart>;
    { it is there: with these contents already / with others }
    Same, Exists: Boolean;
  end;

  { Setup of a program lumi built. What a product adds is a class of its own
    (lumiStudio: tools\installer\setup\LumiStudioInstaller.pas) }
  TInstaller = class
  strict private
    FPayload: TPayload;
    FManifest: TJsonObject;
    FOptions: TSetupOptions;
    FPrevious: TPrevious;
    FAllUsers: Boolean;
    FRoot: HKEY;
    FAppDir, FGroup, FUninstaller, FLogFile, FStaging, FProblem: string;
    { files a failed installation could not put back yet }
    FNotBack: TArray<string>;
    { files of the version before that this one does not have }
    FOldFiles: TArray<string>;
    FTasks: TArray<TSetupTask>;
    FFiles: TArray<TPlannedFile>;
    FUndo: TUndo;
    FLog: TUninstallLog;
    FUsers: TFileUsers;
    FProgress: TProgress;
    FDone, FTotal: Int64;
    FStageNumber: Integer;
    function FindPrevious(ARoot: HKEY; out APrevious: TPrevious): Boolean;
    procedure ChooseUninstaller;
    procedure PlanFiles;
    procedure CompareFiles;
    procedure CheckRoom;
    procedure FreeTheFiles;
    function StagePlace(const ATarget: string): string;
    procedure MakeDir(const ADir: string);
    procedure Unpack;
    procedure UnpackChunk(AIndex: Integer; const AFiles: TArray<Integer>);
    procedure SwapFiles;
    procedure RemoveOldFiles;
    procedure PlaceFile(const ANew, ATarget: string);
    procedure MakeUninstaller;
    procedure WriteUninstallKey;
    procedure WriteLog;
    procedure Step;
  strict protected
    { what a product may do its own way: the choices it offers (AddTask), and its own work once the files are
      in place (AddShortcut, AddPath, AddFileType). An exception takes the whole installation back; without a window
      (Options.Silent) nothing may wait for its user }
    procedure DefineTasks; virtual;
    procedure AfterFiles; virtual;
    { a file the installed version has and this one does not: it stays }
    function KeepsOldFile(const ARelative: string): Boolean; virtual;
    { chosen by ASelected, else as before, else as the command line says. AAsksFirst: never without its user having seen
      it, in an installation without a window }
    procedure AddTask(const AName, AText, AGroup: string; ASelected: Boolean; AAsksFirst: Boolean = False);
    function HasTask(const AName: string): Boolean;
    { /TASKS or /MERGETASKS names it }
    function IsNamed(const ATask: string): Boolean;
    { AName without .lnk }
    procedure AddShortcut(const AFolder, AName, ATarget, AWorkingDir: string);
    { ADir on PATH when ATask is chosen; the uninstaller takes away what this or an earlier installation added }
    procedure AddPath(const ADir, ATask: string);
    { registered when AWrite; in either case the uninstaller removes it, when it is still this installation's }
    procedure AddFileType(const AType: TFileType; AWrite: Boolean);
    function GroupDir: string;
    function DesktopDir: string;
    property Options: TSetupOptions read FOptions;
    property Manifest: TJsonObject read FManifest;
    property Uninstaller: string read FUninstaller;
  public
    constructor Create(APayload: TPayload; const AOptions: TSetupOptions); virtual;
    destructor Destroy; override;
    { all of it. Raises ERefused (nothing was changed), ECancelled and other exceptions (all taken back) }
    procedure Install(const AProgress: TProgress);
    { the same, with Setup's exit code (Setup.Main) for what it raises, and AProblem what to tell the user }
    function TryInstall(const AProgress: TProgress; out AProblem: string): Integer;
    { after the installation, also one that failed: the programs closed before are started again; AStart: the program is
      started, as its user chose on the last page }
    procedure Finish(AStart: Boolean); virtual;
    function ProgramFile: string;
    { why TryInstall installed nothing, '' when it did }
    property Problem: string read FProblem;
    { of all files }
    function TotalSize: Int64;
    property Previous: TPrevious read FPrevious;
    property AllUsers: Boolean read FAllUsers;
    property AppDir: string read FAppDir write FAppDir;
    property Tasks: TArray<TSetupTask> read FTasks write FTasks;
    function AppName: string;
    function AppVersion: string;
  end;

{ 'a, b' }
function ListOf(const AText: string): TArray<string>;
function UninstallKeyOf(const AAppId: string): string;

type
  TInstallerClass = class of TInstaller;

var
  { this Setup's }
  InstallerClass: TInstallerClass = TInstaller;

implementation

{$REGION 'uses'}
uses
  System.Math, System.Classes, System.Generics.Collections, System.SyncObjs, Winapi.ShlObj, Setup.Log, Setup.Lzma,
  Setup.Shell, Setup.Texts;
{$ENDREGION}

const
  SetupVersion = '1.0';
  { how long a program may ask its user about unsaved work before it is given up on }
  CloseSeconds = {$IFDEF LUMI_SETUP_TEST}12{$ELSE}120{$ENDIF};

{ ---- small ones ---- }

function UninstallKeyOf(const AAppId: string): string;
begin
  Result := 'Software\Microsoft\Windows\CurrentVersion\Uninstall\' + AAppId + '_is1';
end;

function SizeText(ASize: Int64): string;
begin
  Result := if ASize >= 1 shl 30 then Format('%.1f GB', [ASize / (1 shl 30)]) else Format('%d MB', [ASize shr 20 + 1]);
end;

function ListOf(const AText: string): TArray<string>;
begin
  Result := nil;
  for var Item in AText.Split([',']) do
    if Trim(Item) <> '' then
      Result := Result + [Trim(Item)];
end;

{ ---- work for several threads ---- }

type
  TWork = class
  public
    Next, Count: Integer;
    Error: string;
    Stopped: Boolean;
    Lock: TCriticalSection;
    Proc: TProc<Integer>;
  end;
  TWorker = class(TThread)
  protected
    procedure Execute; override;
  public
    Work: TWork;
  end;

procedure TWorker.Execute;
begin
  while not Work.Stopped do
  begin
    var Index := InterlockedIncrement(Work.Next) - 1;
    if Index >= Work.Count then
      Exit;
    try
      Work.Proc(Index);
    except
      on E: Exception do
      begin
        Work.Lock.Enter;
        if Work.Error = '' then
          Work.Error := E.Message;
        Work.Stopped := True;
        Work.Lock.Leave;
      end;
    end;
  end;
end;

{ AProc(0..ACount - 1) by AThreads threads; AIdle meanwhile, by this one: what it raises stops them }
procedure InParallel(ACount, AThreads: Integer; const AProc: TProc<Integer>; const AIdle: TProc);
begin
  if ACount = 0 then
    Exit;
  var Work := autofree TWork.Create;
  var Lock := autofree TCriticalSection.Create;
  Work.Lock := Lock;
  Work.Count := ACount;
  Work.Proc := AProc;
  var Workers: TArray<TWorker> := nil;
  for var I := 1 to Max(1, Min(AThreads, ACount)) do
  begin
    var Worker := TWorker.Create(True);
    Worker.Work := Work;
    Workers := Workers + [Worker];
  end;
  try
    for var Worker in Workers do
      Worker.Start;
    for var Worker in Workers do
      while WaitForSingleObject(Worker.Handle, 50) = WAIT_TIMEOUT do
        if Assigned(AIdle) then
          AIdle();
  finally
    Work.Stopped := True;
    for var Worker in Workers do
    begin
      Worker.WaitFor;
      Worker.Free;
    end;
  end;
  if Work.Error <> '' then
    raise ESetupError.Create(Work.Error);
end;

function Threads: Integer;
begin
  { more take memory (a chunk each, packed and not) and wait for the disk }
  Result := Min(4, Max(1, TThread.ProcessorCount));
end;

{ ---- TInstaller: what is to be done ---- }

constructor TInstaller.Create(APayload: TPayload; const AOptions: TSetupOptions);
begin
  FPayload := APayload;
  FManifest := APayload.Manifest;
  FOptions := AOptions;
  FUsers := TFileUsers.Create;
  var OfUser, OfMachine: TPrevious;
  FindPrevious(HKEY_CURRENT_USER, OfUser);
  FindPrevious(HKEY_LOCAL_MACHINE, OfMachine);
  { asked for; else as it is installed; else as the project says }
  if AOptions.AllUsers <> chDefault then
    FAllUsers := AOptions.AllUsers = chYes
  else if OfUser.Found or OfMachine.Found then
    FAllUsers := not OfUser.Found
  else
    FAllUsers := FManifest.B['perMachine'];
  FRoot := if FAllUsers then HKEY_LOCAL_MACHINE else HKEY_CURRENT_USER;
  FPrevious := if FAllUsers then OfMachine else OfUser;
  if AOptions.Language <> '' then
    SetLanguage(AOptions.Language)
  else if FPrevious.Found and (FPrevious.Language <> '') then
    SetLanguage(FPrevious.Language)
  else
  begin
    var Languages: TArray<string> := nil;
    for var I := 0 to FManifest.A['languages'].Count - 1 do
      Languages := Languages + [FManifest.A['languages'].S[I]];
    SetLanguage(WindowsLanguage(Languages));
  end;
  FGroup := if FPrevious.Group <> '' then FPrevious.Group else FManifest.S['group'];
  if AOptions.Dir <> '' then
    FAppDir := AOptions.Dir
  else if FPrevious.Dir <> '' then
    FAppDir := FPrevious.Dir
  else
    FAppDir := (if FAllUsers then ShellFolder(CSIDL_PROGRAM_FILES) else ShellFolder(CSIDL_LOCAL_APPDATA) + '\Programs') + '\' +
      FManifest.S['dir'];
  DefineTasks;
end;

destructor TInstaller.Destroy;
begin
  FUsers.Free;
  FLog.Free;
  FUndo.Free;
  inherited;
end;

function TInstaller.AppName: string;
begin
  Result := FManifest.S['appName'];
end;

function TInstaller.AppVersion: string;
begin
  Result := FManifest.S['version'];
end;

function TInstaller.ProgramFile: string;
begin
  Result := FAppDir + '\' + FManifest.S['exe'];
end;

function TInstaller.FindPrevious(ARoot: HKEY; out APrevious: TPrevious): Boolean;
begin
  APrevious := Default(TPrevious);
  var Key := UninstallKeyOf(FManifest.S['appId']);
  { Inno Setup's names: an installer it made, before this one or after, finds its choices }
  Result := RegReadText(ARoot, Key, 'Inno Setup: App Path', APrevious.Dir) and (APrevious.Dir <> '');
  if not Result then
    Exit;
  APrevious.Found := True;
  APrevious.AllUsers := ARoot = HKEY_LOCAL_MACHINE;
  APrevious.Dir := RemoveBackslash(NormalPath(APrevious.Dir));
  RegReadText(ARoot, Key, 'DisplayVersion', APrevious.Version);
  RegReadText(ARoot, Key, 'Inno Setup: Icon Group', APrevious.Group);
  if APrevious.Group = '(Default)' then
    APrevious.Group := '';
  RegReadText(ARoot, Key, 'Inno Setup: Language', APrevious.Language);
  var Names: string;
  RegReadText(ARoot, Key, 'Inno Setup: Selected Tasks', Names);
  APrevious.Tasks := ListOf(Names);
  RegReadText(ARoot, Key, 'Inno Setup: Deselected Tasks', Names);
  APrevious.OtherTasks := ListOf(Names);
end;

function TInstaller.TotalSize: Int64;
begin
  Result := 0;
  var List := FManifest.A['files'];
  for var I := 0 to List.Count - 1 do
  begin
    var Parts := List.O[I].A['parts'];
    for var J := 0 to Parts.Count - 1 do
      Inc(Result, Parts.A[J].I[2]);
  end;
end;

procedure TInstaller.AddTask(const AName, AText, AGroup: string; ASelected, AAsksFirst: Boolean);
begin
  var Task := Default(TSetupTask);
  Task.Name := AName;
  Task.Text := AText;
  Task.Group := AGroup;
  Task.Selected := ASelected;
  if InList(AName, FPrevious.Tasks) then
    Task.Selected := True
  else if InList(AName, FPrevious.OtherTasks) then
    Task.Selected := False
  else if AAsksFirst and FOptions.Silent then
  begin
    { the next installation with a window offers it afresh }
    Task.Selected := False;
    Task.NotOffered := True;
  end;
  if FOptions.HasTasks then
  begin
    Task.Named := InList(AName, FOptions.Tasks);
    Task.Selected := Task.Named;
  end;
  if InList(AName, FOptions.MergeTasks) or InList('!' + AName, FOptions.MergeTasks) then
  begin
    Task.Named := True;
    Task.Selected := InList(AName, FOptions.MergeTasks);
  end;
  Task.NotOffered := Task.NotOffered and not Task.Named;
  FTasks := FTasks + [Task];
end;

function TInstaller.HasTask(const AName: string): Boolean;
begin
  Result := False;
  for var Task in FTasks do
    Result := Result or (SameText(Task.Name, AName) and Task.Selected);
end;

function TInstaller.IsNamed(const ATask: string): Boolean;
begin
  Result := False;
  for var Task in FTasks do
    Result := Result or (SameText(Task.Name, ATask) and Task.Named);
end;

procedure TInstaller.DefineTasks;
begin
  if FManifest.B['desktopIcon'] then
    AddTask('desktopicon', SetupText(txDesktopIcon), SetupText(txShortcuts), False);
end;

{ unins000.exe and .dat: those of the installation that is there, else the first free number }
procedure TInstaller.ChooseUninstaller;
begin
  FreeAndNil(FLog);
  FLog := TUninstallLog.Create;
  var Free_ := '';
  for var I := 0 to 999 do
  begin
    var Base := Format('%s\unins%.3d', [FAppDir, I]);
    if TUninstallLog.IsLogOf(Base + '.dat', FManifest.S['appId']) then
    begin
      FUninstaller := Base + '.exe';
      FLogFile := Base + '.dat';
      FLog.Load(FLogFile);
      LogFmt('Going on with the uninstall log: %s (%d records)', [FLogFile, FLog.Records.Count]);
      Exit;
    end;
    if (Free_ = '') and not FileOrDirThere(Base + '.exe') and not FileOrDirThere(Base + '.dat') then
      Free_ := Base;
    { a number that is free: no installation has a later one }
    if Free_ = Base then
      Break;
  end;
  if Free_ = '' then
    raise ERefused.CreateFmt(SetupText(txNoDir), [FAppDir]);
  FUninstaller := Free_ + '.exe';
  FLogFile := Free_ + '.dat';
end;

procedure TInstaller.PlanFiles;
begin
  FFiles := nil;
  FTotal := 0;
  FDone := 0;
  var List := FManifest.A['files'];
  SetLength(FFiles, List.Count);
  var New := autofree TDictionary<string, Boolean>.Create;
  for var I := 0 to List.Count - 1 do
  begin
    var Item := List.O[I];
    var Planned := Default(TPlannedFile);
    Planned.Target := PathExpand(FAppDir + '\' + Item.S['path']);
    { a path of the payload stays inside }
    if not PathStartsWith(Planned.Target, FAppDir + '\') then
      raise ESetupError.Create(SetupText(txDamaged));
    Planned.Time := Item.L['time'];
    var Parts := Item.A['parts'];
    SetLength(Planned.Parts, Parts.Count);
    for var J := 0 to Parts.Count - 1 do
    begin
      var Part := Parts.A[J];
      Planned.Parts[J].Chunk := Part.I[0];
      Planned.Parts[J].Offset := Part.I[1];
      Planned.Parts[J].Size := Part.I[2];
      Planned.Parts[J].Hash := HexToHash(Part.S[3]);
      Planned.Parts[J].IsProgram := Part.I[4] <> 0;
      Planned.Parts[J].FileOffset := Planned.Size;
      if (Part.I[0] < 0) or (Part.I[0] > High(FPayload.Chunks)) or (Part.I[1] < 0) or (Part.I[2] < 0) or
        (Int64(Part.I[1]) + Part.I[2] > FPayload.Chunks[Part.I[0]].Size) then
        raise ESetupError.Create(SetupText(txDamaged));
      Inc(Planned.Size, Part.I[2]);
    end;
    FFiles[I] := Planned;
    New.AddOrSetValue(UpperPath(Planned.Target), True);
  end;
  { a unit or package of the version before would be found beside the new ones }
  FOldFiles := nil;
  for var FileName in FLog.LoggedFiles do
    if PathStartsWith(FileName, FAppDir + '\') and not New.ContainsKey(UpperPath(FileName)) and FileThere(FileName) and
      not KeepsOldFile(Copy(FileName, Length(FAppDir) + 2, MaxInt)) then
      FOldFiles := FOldFiles + [FileName];
end;

function TInstaller.KeepsOldFile(const ARelative: string): Boolean;
begin
  Result := False;
end;

{ the file has these contents already }
function SameContents(const AFile: TPlannedFile): Boolean;
begin
  Result := False;
  var Handle := CreateFile(PChar(LongPath(AFile.Target)), GENERIC_READ, FILE_SHARE_READ or FILE_SHARE_WRITE or FILE_SHARE_DELETE,
    nil, OPEN_EXISTING, FILE_FLAG_SEQUENTIAL_SCAN, 0);
  if Handle = INVALID_HANDLE_VALUE then
    Exit;
  try
    var Size: Int64;
    if not GetFileSizeEx(Handle, Size) or (Size <> AFile.Size) then
      Exit;
    for var Part in AFile.Parts do
    begin
      var Bytes: TBytes;
      SetLength(Bytes, Part.Size);
      var Got: DWORD := 0;
      if not ReadFile(Handle, Pointer(Bytes)^, Part.Size, Got, nil) or (Got <> Part.Size) or
        not SameHash(Sha256(Pointer(Bytes)^, Part.Size), Part.Hash) then
        Exit;
    end;
    Result := True;
  finally
    CloseHandle(Handle);
  end;
end;

procedure TInstaller.CompareFiles;
begin
  InParallel(Length(FFiles), Threads,
    procedure(AIndex: Integer)
    begin
      FFiles[AIndex].Exists := FileThere(FFiles[AIndex].Target);
      FFiles[AIndex].Same := FFiles[AIndex].Exists and SameContents(FFiles[AIndex]);
    end, nil);
  FTotal := 0;
  var Same := 0;
  for var Planned in FFiles do
    if Planned.Same then
      Inc(Same)
    else
      Inc(FTotal, Planned.Size);
  LogFmt('%d files, %d of them are there already; %d bytes to write.', [Length(FFiles), Same, FTotal]);
end;

{ the old files stay until the end: room for all that is written }
procedure TInstaller.CheckRoom;
begin
  var Dir := FAppDir;
  while (Dir <> '') and not DirThere(Dir) and not PathSame(PathDir(Dir), Dir) do
    Dir := PathDir(Dir);
  var Free_, Total, All: Int64;
  if not GetDiskFreeSpaceEx(PChar(AddBackslash(Dir)), Free_, Total, @All) then
    raise ERefused.CreateFmt(SetupText(txNoDir), [FAppDir]);
  var Needed := FTotal + FTotal div 50 + 1 shl 22;
  if Free_ < Needed then
    raise ERefused.CreateFmt(SetupText(txNoSpace), [ExtractFileDrive(FAppDir), SizeText(Needed), SizeText(Free_)]);
end;

{ nothing is written before every file can be replaced: the programs that use them are closed, or it says which }
procedure TInstaller.FreeTheFiles;
begin
  var Files: TArray<string>;
  SetLength(Files, Length(FFiles));
  var Count := 0;
  for var Planned in FFiles do
    if Planned.Exists and not Planned.Same then
    begin
      Files[Count] := Planned.Target;
      Inc(Count);
    end;
  SetLength(Files, Count);
  Files := Files + FOldFiles;
  if FileThere(FUninstaller) then
    Files := Files + [FUninstaller];
  if FileThere(FLogFile) then
    Files := Files + [FLogFile];
  var Busy: TArray<string>;
  try
    Busy := TFileUsers.Busy(Files);
    { a scanner or an index may hold one for a moment }
    for var I := 1 to 4 do
    begin
      if Length(Busy) = 0 then
        Exit;
      Sleep(250);
      Busy := TFileUsers.Busy(Busy);
    end;
  except
    on E: ESetupError do
      raise ERefused.CreateFmt(SetupText(txNoRights), [E.Message]);
  end;
  for var FileName in Busy do
    LogFmt('In use: %s', [FileName]);
  if Length(Busy) = 0 then
    Exit;
  var Users := FUsers.UsersOf(Busy);
  if (Length(Users) > 0) and (FOptions.CloseApplications <> chNo) then
  begin
    FUsers.Close(Users, FAppDir, CloseSeconds, FOptions.ForceClose);
    Busy := TFileUsers.Busy(Files);
    for var I := 1 to 20 do
    begin
      if Length(Busy) = 0 then
        Exit;
      Sleep(250);
      Busy := TFileUsers.Busy(Files);
    end;
    Users := FUsers.UsersOf(Busy);
  end;
  if Length(Users) = 0 then
    raise ERefused.CreateFmt(SetupText(txInUseUnknown), [Busy[0]]);
  raise ERefused.CreateFmt(SetupText(txInUse), [UserNames(Users, Busy)]);
end;

{ ---- doing it ---- }

procedure TInstaller.Step;
begin
  if Assigned(FProgress) and not FProgress(FDone, FTotal) then
    raise ECancelled.Create('');
end;

{ where a new file for ATarget, or its old one, waits: in the staging folder; beside it when it lies elsewhere, so that
  it gets that folder's rights and is moved within the drive }
function TInstaller.StagePlace(const ATarget: string): string;
begin
  if PathStartsWith(ATarget, FAppDir + '\') then
  begin
    Inc(FStageNumber);
    Result := Format('%s\%d', [FStaging, FStageNumber]);
  end
  else
  begin
    Result := UniqueName(PathDir(ATarget), '.tmp');
    FUndo.NoteTemporary(Result);
  end;
end;

procedure TInstaller.MakeDir(const ADir: string);
begin
  for var Made in FUndo.MakeDir(ADir) do
    FLog.Add(utDeleteDirOrFiles, [Made], utDeleteDirOrFiles_IsDir or utDeleteDirOrFiles_Is64Bit);
end;

procedure TInstaller.UnpackChunk(AIndex: Integer; const AFiles: TArray<Integer>);
begin
  var Bytes := FPayload.Chunk(AIndex);
  { files with the same contents share a place in the chunk: it is decoded once }
  var Decoded := autofree TDictionary<Integer, Boolean>.Create;
  for var Index in AFiles do
    for var Part in FFiles[Index].Parts do
    begin
      if Part.Chunk <> AIndex then
        Continue;
      var Data: Pointer := PByte(Pointer(Bytes)) + Part.Offset;
      if Part.IsProgram and Decoded.TryAdd(Part.Offset, True) then
        TransformCallInstructions(Data^, Part.Size, False);
      if not SameHash(Sha256(Data^, Part.Size), Part.Hash) then
        raise ESetupError.Create(SetupText(txDamaged));
      { a file of several parts is written by several threads }
      var Handle := CreateFile(PChar(LongPath(FFiles[Index].Stage)), GENERIC_WRITE, FILE_SHARE_WRITE, nil, OPEN_ALWAYS,
        FILE_ATTRIBUTE_NORMAL, 0);
      if Handle = INVALID_HANDLE_VALUE then
        raise ESetupError.CreateFmt('%s: %s', [FFiles[Index].Target, SysErrorMessage(GetLastError)]);
      try
        var Place := Default(TOverlapped);
        Place.Offset := DWORD(Part.FileOffset);
        Place.OffsetHigh := DWORD(Part.FileOffset shr 32);
        var Written: DWORD := 0;
        if (Part.Size > 0) and (not WriteFile(Handle, Data^, Part.Size, Written, @Place) or (Written <> Part.Size)) then
          raise ESetupError.CreateFmt('%s: %s', [FFiles[Index].Target, SysErrorMessage(GetLastError)]);
        var Time := TFileTime(FFiles[Index].Time);
        SetFileTime(Handle, nil, nil, @Time);
      finally
        CloseHandle(Handle);
      end;
      InterlockedExchangeAdd64(FDone, Part.Size);
    end;
end;

procedure MakeEmptyFile(const AFileName: string; ATime: Int64);
begin
  var Handle := CreateFile(PChar(LongPath(AFileName)), GENERIC_WRITE, 0, nil, CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  if Handle = INVALID_HANDLE_VALUE then
    raise ESetupError.CreateFmt('%s: %s', [AFileName, SysErrorMessage(GetLastError)]);
  var Time := TFileTime(ATime);
  SetFileTime(Handle, nil, nil, @Time);
  CloseHandle(Handle);
end;

procedure TInstaller.Unpack;
begin
  { the files of each chunk that is needed }
  var Wanted: TArray<TArray<Integer>>;
  SetLength(Wanted, Length(FPayload.Chunks));
  for var I := 0 to High(FFiles) do
    if not FFiles[I].Same then
    begin
      MakeDir(PathDir(FFiles[I].Target));
      FFiles[I].Stage := StagePlace(FFiles[I].Target);
      FFiles[I].Moved := if FFiles[I].Exists then StagePlace(FFiles[I].Target) else '';
      if Length(FFiles[I].Parts) = 0 then
        MakeEmptyFile(FFiles[I].Stage, FFiles[I].Time);
      var Last := -1;
      for var Part in FFiles[I].Parts do
        if Part.Chunk <> Last then
        begin
          Wanted[Part.Chunk] := Wanted[Part.Chunk] + [I];
          Last := Part.Chunk;
        end;
    end;
  var Chunks: TArray<Integer> := nil;
  for var I := 0 to High(Wanted) do
    if Length(Wanted[I]) > 0 then
      Chunks := Chunks + [I];
  InParallel(Length(Chunks), Threads,
    procedure(AIndex: Integer)
    begin
      UnpackChunk(Chunks[AIndex], Wanted[Chunks[AIndex]]);
    end, Step);
end;

{ the same contents, but the version's time }
procedure SetTime(const AFileName: string; ATime: Int64);
begin
  var Handle := CreateFile(PChar(LongPath(AFileName)), FILE_WRITE_ATTRIBUTES, FILE_SHARE_READ or FILE_SHARE_WRITE or
    FILE_SHARE_DELETE, nil, OPEN_EXISTING, 0, 0);
  if Handle = INVALID_HANDLE_VALUE then
    Exit;
  var Time := TFileTime(ATime);
  SetFileTime(Handle, nil, nil, @Time);
  CloseHandle(Handle);
end;

procedure TInstaller.SwapFiles;
begin
  var Targets, Moved: TArray<string>;
  SetLength(Targets, Length(FFiles));
  SetLength(Moved, Length(FFiles));
  var Count := 0;
  for var Planned in FFiles do
    if not Planned.Same then
    begin
      Targets[Count] := Planned.Target;
      Moved[Count] := Planned.Moved;
      Inc(Count);
    end;
  SetLength(Targets, Count);
  SetLength(Moved, Count);
  FUndo.PlanFiles(Targets, Moved);
  for var Planned in FFiles do
  begin
    if not Planned.Same then
    begin
      if Planned.Exists then
      begin
        var Attributes := GetFileAttributes(PChar(LongPath(Planned.Target)));
        if Attributes and FILE_ATTRIBUTE_READONLY <> 0 then
          SetFileAttributes(PChar(LongPath(Planned.Target)), Attributes and not FILE_ATTRIBUTE_READONLY);
      end;
      FUndo.ReplaceFile(Planned.Stage, Planned.Target, Planned.Moved, True);
    end;
    { one that was there before the first installation is noted as such, as Inno Setup does }
    if not FLog.HasFile(Planned.Target) then
      FLog.Add(utDeleteFile, [Planned.Target, '', '', '', ''], utDeleteFile_Is64Bit or
        (if Planned.Exists then utDeleteFile_ExistedBeforeInstall else 0));
  end;
  Log('The files are in place.');
end;

procedure TInstaller.RemoveOldFiles;
begin
  for var FileName in FOldFiles do
  begin
    LogFmt('Old file removed: %s', [FileName]);
    FUndo.RemoveFile(FileName, StagePlace(FileName));
  end;
end;

{ a file made by Setup itself into its place }
procedure TInstaller.PlaceFile(const ANew, ATarget: string);
begin
  FUndo.ReplaceFile(ANew, ATarget, if FileThere(ATarget) then StagePlace(ATarget) else '');
end;

{ Setup's own program with the uninstaller's payload, and the signature it got when the installer was made }
procedure TInstaller.MakeUninstaller;
begin
  var Info := FManifest.O['uninstaller'];
  var Bytes := FPayload.ProgramBytes;
  var ChecksumAt, DirectoryAt: Integer;
  SignaturePlaces(Bytes, ChecksumAt, DirectoryAt);
  var Checksum := HexToBytes(Info.S['checksum']);
  var Directory := HexToBytes(Info.S['directory']);
  if (Length(Checksum) <> 4) or (Length(Directory) <> 8) then
    raise ESetupError.Create(SetupText(txDamaged));
  Move(Checksum[0], Bytes[ChecksumAt], 4);
  Move(Directory[0], Bytes[DirectoryAt], 8);
  Bytes := Bytes + HexToBytes(Info.S['tail']);
  var Hash := Sha256(Bytes[0], Length(Bytes));
  if HashToHex(Hash) <> Info.S['hash'] then
    raise ESetupError.Create(SetupText(txDamaged));
  var There: THashBytes;
  if HashOfFile(FUninstaller, There) and SameHash(There, Hash) then
    Exit;
  var Stage := StagePlace(FUninstaller);
  WriteFileBytes(Stage, Bytes);
  PlaceFile(Stage, FUninstaller);
  { the texts of Inno Setup's uninstaller }
  if FileThere(ChangeFileExt(FUninstaller, '.msg')) then
    FUndo.RemoveFile(ChangeFileExt(FUninstaller, '.msg'), StagePlace(FUninstaller));
end;

{ ---- what is added to Windows ---- }

function TInstaller.GroupDir: string;
begin
  Result := AddBackslash(ShellFolder(if FAllUsers then CSIDL_COMMON_PROGRAMS else CSIDL_PROGRAMS)) + FGroup;
end;

function TInstaller.DesktopDir: string;
begin
  Result := ShellFolder(if FAllUsers then CSIDL_COMMON_DESKTOPDIRECTORY else CSIDL_DESKTOPDIRECTORY);
end;

procedure TInstaller.AfterFiles;
begin
  if FManifest.B['startMenu'] then
    AddShortcut(GroupDir, AppName, ProgramFile, FAppDir);
  if HasTask('desktopicon') then
    AddShortcut(DesktopDir, AppName, ProgramFile, FAppDir);
end;

procedure TInstaller.AddShortcut(const AFolder, AName, ATarget, AWorkingDir: string);
begin
  var FileName := AddBackslash(AFolder) + AName + '.lnk';
  for var Made in FUndo.MakeDir(AFolder) do
    FLog.Add(utDeleteDirOrFiles, [Made], utDeleteDirOrFiles_IsDir or utDeleteDirOrFiles_CallChangeNotify or
      utDeleteDirOrFiles_Is64Bit);
  var Stage := StagePlace(FileName);
  CreateShellLink(Stage, ATarget, AWorkingDir);
  PlaceFile(Stage, FileName);
  if not FLog.HasFile(FileName) then
    FLog.Add(utDeleteFile, [FileName, ''], utDeleteFile_CallChangeNotify or utDeleteFile_Is64Bit);
  LogFmt('Shortcut: %s', [FileName]);
end;

procedure TInstaller.AddPath(const ADir, ATask: string);
begin
  { there already: this program's when an installation before put it there, else the user's own, which stays }
  var IsOurs := InList(ATask, FPrevious.Tasks);
  if HasTask(ATask) and AddToPath(FUndo, FRoot, ADir) then
  begin
    IsOurs := True;
    FLog.Flags := FLog.Flags or ufChangesEnvironment;
  end;
  if IsOurs then
    FLog.Add(utUserDefined, [PathRecord, RootName(FRoot), ADir], 0);
end;

procedure TInstaller.AddFileType(const AType: TFileType; AWrite: Boolean);
begin
  FLog.Add(utRefreshFileAssoc, [''], 0);
  FLog.Add(utUserDefined, [FileTypeRecord, RootName(FRoot), AType.Extension, AType.ProgId, AType.ProgramFile], 0);
  if AWrite then
    RegisterFileType(FUndo, FRoot, AType);
end;

procedure TInstaller.WriteUninstallKey;
begin
  var Key := UninstallKeyOf(FManifest.S['appId']);
  FUndo.DeleteKey(FRoot, Key);
  FLog.AddReg(utRegDeleteEntireKey, FRoot, [Key]);
  var Write := procedure(const AName, AValue: string)
    begin
      if AValue <> '' then
        FUndo.SetText(FRoot, Key, AName, AValue);
    end;
  var Chosen: TArray<string> := nil;
  var Others: TArray<string> := nil;
  for var Task in FTasks do
    if Task.Selected then
      Chosen := Chosen + [Task.Name]
    else if not Task.NotOffered then
      Others := Others + [Task.Name];
  Write('DisplayName', AppName);
  Write('DisplayVersion', AppVersion);
  Write('Publisher', FManifest.S['publisher']);
  Write('URLInfoAbout', FManifest.S['url']);
  Write('HelpLink', FManifest.S['supportUrl']);
  Write('URLUpdateInfo', FManifest.S['updatesUrl']);
  Write('DisplayIcon', ProgramFile);
  Write('UninstallString', '"' + FUninstaller + '"');
  Write('QuietUninstallString', '"' + FUninstaller + '" /SILENT');
  Write('InstallLocation', FAppDir + '\');
  Write('InstallDate', FormatDateTime('yyyymmdd', Now));
  { the names Inno Setup reads its choices by, and this Setup too }
  Write('Inno Setup: App Path', FAppDir);
  Write('Inno Setup: Icon Group', FGroup);
  Write('Inno Setup: Selected Tasks', string.Join(',', Chosen));
  Write('Inno Setup: Deselected Tasks', string.Join(',', Others));
  Write('Inno Setup: Language', if Language = 'ko' then 'korean' else 'english');
  Write('Lumi Setup: Version', SetupVersion);
  var Size: Int64 := 0;
  for var Planned in FFiles do
    Inc(Size, Planned.Size);
  var Number := procedure(const AName: string; AValue: DWORD)
    begin
      FUndo.SetValue(FRoot, Key, AName, REG_DWORD, DwordData(AValue));
    end;
  Number('EstimatedSize', DWORD(Size shr 10));
  Number('NoModify', 1);
  Number('NoRepair', 1);
  var Numbers := AppVersion.Split(['.', '-', '+', ' ']);
  if Length(Numbers) > 0 then
    Number('VersionMajor', StrToIntDef(Numbers[0], 0));
  if Length(Numbers) > 1 then
    Number('VersionMinor', StrToIntDef(Numbers[1], 0));
end;

procedure TInstaller.WriteLog;
begin
  FLog.AppId := FManifest.S['appId'];
  FLog.AppName := AppName;
  FLog.Flags := FLog.Flags or ufWin64 or (if FAllUsers then ufAdminInstalled or ufAdminInstallMode else 0);
  var Stage := StagePlace(FLogFile);
  FLog.Save(Stage);
  PlaceFile(Stage, FLogFile);
end;

procedure TInstaller.Install(const AProgress: TProgress);
begin
  FProgress := AProgress;
  FAppDir := RemoveBackslash(PathExpand(FAppDir));
  { a drive's root, or a name that is not a full path }
  if (Length(FAppDir) < 4) or ((FAppDir[2] <> ':') and not FAppDir.StartsWith('\\')) or FileThere(FAppDir) then
    raise ERefused.CreateFmt(SetupText(txNoDir), [FAppDir]);
  LogFmt('%s %s to %s (%s)', [AppName, AppVersion, FAppDir, if FAllUsers then 'all users' else 'this user']);
  if FPrevious.Found then
    LogFmt('Installed: %s in %s', [FPrevious.Version, FPrevious.Dir]);
  FNotBack := TUndo.Recover(FAppDir);
  if Length(FNotBack) > 0 then
    raise ERefused.Create('');
  ChooseUninstaller;
  PlanFiles;
  CompareFiles;
  CheckRoom;
  FreeTheFiles;
  FreeAndNil(FUndo);
  FUndo := TUndo.Create;
  try
    try
      MakeDir(FAppDir);
      FStaging := UniqueName(FAppDir, '.tmp');
      if not CreateDirectory(PChar(LongPath(FStaging)), nil) then
        raise ERefused.CreateFmt(SetupText(txNoRights), [FAppDir + #13#10 + SysErrorMessage(GetLastError)]);
      FUndo.Open(FStaging + '\' + JournalName);
      Unpack;
      Step;
      SwapFiles;
      RemoveOldFiles;
      MakeUninstaller;
      AfterFiles;
      WriteUninstallKey;
      WriteLog;
      FUndo.Commit;
      for var Planned in FFiles do
        if Planned.Same then
          SetTime(Planned.Target, Planned.Time);
    except
      on E: Exception do
      begin
        LogFmt('Failed: %s', [if E is ECancelled then 'cancelled' else E.Message]);
        if not FUndo.TakeBack(FStaging) then
        begin
          FNotBack := FUndo.Lost;
          FStaging := '';
        end;
        raise;
      end;
    end;
  finally
    FreeAndNil(FUndo);
    { the old files }
    if (FStaging <> '') and DirThere(FStaging) then
      DeleteTree(FStaging);
    FStaging := '';
  end;
  if FLog.Flags and ufChangesEnvironment <> 0 then
    RefreshEnvironment;
  RefreshFileTypes;
  Log('Installed.');
end;

function TInstaller.TryInstall(const AProgress: TProgress; out AProblem: string): Integer;
begin
  FProblem := '';
  FNotBack := nil;
  try
    Install(AProgress);
    Result := 0;
  except
    on ECancelled do
      Result := 2;
    on E: ERefused do
    begin
      FProblem := E.Message;
      Result := 7;
    end;
    on E: Exception do
    begin
      FProblem := Format(SetupText(txFailed), [E.Message]);
      Result := 4;
    end;
  end;
  if Length(FNotBack) > 0 then
  begin
    SetLength(FNotBack, Min(Length(FNotBack), 5));
    FProblem := Format(SetupText(txNotTakenBack), [string.Join(#13#10, FNotBack)]);
  end;
  AProblem := FProblem;
end;

procedure TInstaller.Finish(AStart: Boolean);
begin
  if FOptions.RestartApplications <> chNo then
    FUsers.Restart(FOptions.RestartApplications = chYes, FAppDir);
  if AStart then
    StartAsUser(ProgramFile, '', FAppDir);
end;

end.
