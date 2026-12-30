unit Setup.Main;

{ lumi's Setup: what the command line says, then the installation or, in unins000.exe, the uninstallation. The switches
  are Inno Setup's, so that a script, or a program that updates itself, needs no change.

  This program has no wizard: it would be ten times as large, and an update without a window does not need it. The
  wizard is a program of its own in the payload (lumisetupui): unpacked into a folder only its user (elevated: only an
  administrator) can write to, it reads the payload of this file and installs with the same units. }

interface

{$REGION 'uses'}
uses
  Setup.Install, Setup.Uninstall;
{$ENDREGION}

const
  { the program's exit code, as Inno Setup's }
  ExitDone = 0;
  { a damaged file }
  ExitNotStarted = 1;
  ExitCancelled = 2;
  { and all taken back }
  ExitFailed = 4;
  { files in use, no room, no rights: nothing was changed }
  ExitRefused = 7;
  { the wizard's: for all users, start again as administrator }
  ExitElevate = 100;

type
  TCommandLine = record
    Setup: TSetupOptions;
    Uninstall: TUninstallOptions;
    SuppressMessages, WithLog, Asked: Boolean;
    LogFile: string;
    { the wizard: the setup file whose payload it installs }
    SetupFile: string;
  end;

function ReadCommandLine: TCommandLine;
procedure StartLog(const ACommandLine: TCommandLine);
{ the name one Setup of a program holds; False: another does }
function HoldProgram(const AAppId: string): Boolean;
function RunSetup: Integer;

implementation

{$REGION 'uses'}
uses
  Winapi.Windows, Winapi.ShellAPI, System.SysUtils, Setup.Common, Setup.Log, Setup.Texts, Setup.Payload, Setup.Shell,
  Setup.Dialogs, Setup.UninstallLog;
{$ENDREGION}

function ReadCommandLine: TCommandLine;
begin
  Result := Default(TCommandLine);
  for var Param in SetupParams do
  begin
    var Name, Value: string;
    if not SplitParam(Param, Name, Value) then
      Continue;
    case Name of
      'SILENT', 'VERYSILENT':
        begin
          Result.Setup.Silent := True;
          Result.Uninstall.Silent := True;
          Result.Uninstall.VerySilent := Result.Uninstall.VerySilent or (Name = 'VERYSILENT');
        end;
      'SUPPRESSMSGBOXES': Result.SuppressMessages := True;
      'DIR': Result.Setup.Dir := Value;
      'TASKS':
        begin
          Result.Setup.HasTasks := True;
          Result.Setup.Tasks := ListOf(Value);
        end;
      'MERGETASKS': Result.Setup.MergeTasks := ListOf(Value);
      'LANG': Result.Setup.Language := Value;
      'ALLUSERS': Result.Setup.AllUsers := chYes;
      'CURRENTUSER': Result.Setup.AllUsers := chNo;
      'CLOSEAPPLICATIONS': Result.Setup.CloseApplications := chYes;
      'NOCLOSEAPPLICATIONS':
        begin
          Result.Setup.CloseApplications := chNo;
          Result.Uninstall.NoClose := True;
        end;
      'FORCECLOSEAPPLICATIONS':
        begin
          Result.Setup.ForceClose := True;
          Result.Uninstall.ForceClose := True;
        end;
      'RESTARTAPPLICATIONS': Result.Setup.RestartApplications := chYes;
      'NORESTARTAPPLICATIONS': Result.Setup.RestartApplications := chNo;
      'LOG':
        begin
          Result.WithLog := True;
          Result.LogFile := Value;
        end;
      'ASKED': Result.Asked := True;
      'WIZARDFOR': Result.SetupFile := Value;
      'SECONDPHASE': Result.Uninstall.Uninstaller := Value;
      'PIPE': Result.Uninstall.Pipe := THandle(StrToInt64Def(Value, 0));
      'FIRSTPHASE': Result.Uninstall.FirstPhase := THandle(StrToInt64Def(Value, 0));
      { nothing to do for /NORESTART: Setup never restarts Windows }
    end;
  end;
  Result.Uninstall.SuppressMessages := Result.SuppressMessages;
end;

procedure StartLog(const ACommandLine: TCommandLine);
begin
  if ACommandLine.WithLog then
    if ACommandLine.LogFile <> '' then
      StartLogging(ACommandLine.LogFile)
    else
      StartLoggingToTemp('Setup');
  LogFmt('Started: %s', [string(GetCommandLine)]);
end;

function HoldProgram(const AAppId: string): Boolean;
begin
  { held until this process ends }
  var Mutex := CreateMutex(nil, True, PChar('LumiSetup-' + AAppId.Replace('\', '_', [rfReplaceAll])));
  Result := (Mutex <> 0) and (GetLastError <> ERROR_ALREADY_EXISTS);
end;

procedure Say(const ACommandLine: TCommandLine; const ATitle, AText: string; AIcon: TDialogIcon);
begin
  Log(AText);
  if not ACommandLine.SuppressMessages then
    ShowText(ATitle, AText, AIcon);
end;

{ Setup again, as administrator, with the same parameters; its exit code }
function RunElevated(out AExitCode: Integer): Boolean;
begin
  var Info := Default(TShellExecuteInfo);
  Info.cbSize := SizeOf(Info);
  Info.fMask := SEE_MASK_NOCLOSEPROCESS or SEE_MASK_NOASYNC;
  Info.lpVerb := 'runas';
  var FileName := ParamStr(0);
  var Parameters := CommandTail + ' /ALLUSERS';
  Info.lpFile := PChar(FileName);
  Info.lpParameters := PChar(Parameters);
  Info.nShow := SW_SHOWNORMAL;
  Result := ShellExecuteEx(@Info);
  if not Result then
    Exit;
  WaitForSingleObject(Info.hProcess, INFINITE);
  var Code: DWORD := ExitNotStarted;
  GetExitCodeProcess(Info.hProcess, Code);
  CloseHandle(Info.hProcess);
  AExitCode := Code;
end;

{ the wizard of the payload; its exit code }
function RunWizard(APayload: TPayload): Integer;
begin
  var Info := APayload.Manifest.O['wizard'];
  var Bytes := APayload.Chunk(Info.I['chunk']);
  { the programs of the payload are packed with their calls changed }
  UnfilterProgram(Bytes);
  if HashToHex(Sha256(Bytes[0], Length(Bytes))) <> Info.S['hash'] then
    raise ESetupError.Create(SetupText(txDamaged));
  var Dir := CreateTempDir('.tmp');
  try
    var FileName := Dir + '\Setup.exe';
    WriteFileBytes(FileName, Bytes);
    Bytes := nil;
    var ExitCode: DWORD;
    if not RunProgram(FileName, '"/WIZARDFOR=' + ParamStr(0) + '" ' + CommandTail, Dir, True, SW_SHOWNORMAL, ExitCode) then
      raise ESetupError.CreateFmt(SetupText(txNotStarted), [FileName, SysErrorMessage(ExitCode)]);
    Result := ExitCode;
  finally
    for var I := 1 to 20 do
    begin
      if DeleteTree(Dir) then
        Break;
      Sleep(100);
    end;
  end;
end;

{ without the wizard: /SILENT, /VERYSILENT }
function InstallNow(const ACommandLine: TCommandLine; APayload: TPayload): Integer;
begin
  var Installer := autofree InstallerClass.Create(APayload, ACommandLine.Setup);
  var Title := Format(SetupText(txSetupTitle), [Installer.AppName]);
  if Installer.AllUsers and not IsAdmin then
  begin
    if RunElevated(Result) then
      Exit;
    Say(ACommandLine, Title, SetupText(txNeedsAdmin), diError);
    Exit(ExitRefused);
  end;
  if not HoldProgram(APayload.Manifest.S['appId']) then
  begin
    Say(ACommandLine, Title, Format(SetupText(txCannotHold), [Installer.AppName]), diError);
    Exit(ExitRefused);
  end;
  var Answer: Integer := ExitDone;
  var Problem := '';
  var Work: TProgressWork := procedure(const AReport: TProgressReport)
    begin
      Answer := Installer.TryInstall(
        function(ADone, ATotal: Int64): Boolean
        begin
          if Assigned(AReport) then
            AReport(ADone, ATotal);
          Result := True;
        end, Problem);
    end;
  if ACommandLine.Uninstall.VerySilent then
    Work(nil)
  else
    ShowProgress(Title, Format(SetupText(txInstalling), [Installer.AppName, Installer.AppVersion]), Work);
  Result := Answer;
  if Problem <> '' then
    Say(ACommandLine, Title, Problem, diError);
  { the programs that were closed come back also when it failed }
  Installer.Finish(False);
end;

function UninstallNow(const ACommandLine: TCommandLine): Integer;
begin
  var Options := ACommandLine.Uninstall;
  var IsFirst := Options.Uninstaller = '';
  if not IsFirst then
    { not in the program's folder, which is deleted }
    SetCurrentDirectory(PChar(SystemDir));
  var UninstallLog := autofree OpenOwnLog(if IsFirst then ParamStr(0) else Options.Uninstaller);
  var Title := Format(SetupText(txUninstallTitle), [UninstallLog.AppName]);
  if IsFirst then
  begin
    if not Options.Silent and not ACommandLine.Asked and
      not AskYesNo(Title, Format(SetupText(txUninstallAsk), [UninstallLog.AppName]), True) then
      Exit(ExitNotBegun);
    Exit(FirstPhase(Options, UninstallLog));
  end;
  var Answer: Integer := ExitNotBegun;
  try
    var Problem := '';
    var Work: TProgressWork := procedure(const AReport: TProgressReport)
      begin
        Answer := RemoveAll(Options, UninstallLog,
          procedure(ADone, ATotal: Integer)
          begin
            if Assigned(AReport) then
              AReport(ADone, ATotal);
          end, Problem);
      end;
    if Options.VerySilent then
      Work(nil)
    else
      ShowProgress(Title, Format(SetupText(txUninstalling), [UninstallLog.AppName]), Work);
    if Problem <> '' then
      Say(ACommandLine, Title, Problem, diError)
    else if not Options.Silent then
      Say(ACommandLine, Title, Format(SetupText(if Answer = ExitRemoved then txUninstallDone else txUninstallPart),
        [UninstallLog.AppName]), if Answer = ExitRemoved then diInformation else diWarning);
  finally
    AnswerFirstPhase(Options, Answer);
  end;
  Result := Answer;
end;

function RunSetup: Integer;
begin
  var CommandLine := ReadCommandLine;
  if CommandLine.Setup.Language <> '' then
    SetLanguage(CommandLine.Setup.Language);
  try
    StartLog(CommandLine);
    DeleteOldCopies;
    var Payload := autofree TPayload.Create(ParamStr(0));
    if Payload.Kind = KindUninstall then
      Result := UninstallNow(CommandLine)
    else if CommandLine.Setup.Silent or not Payload.Manifest.Contains('wizard') then
      Result := InstallNow(CommandLine, Payload)
    else
    begin
      { the wizard writes the log }
      StopLogging;
      Result := RunWizard(Payload);
      if (Result = ExitElevate) and not RunElevated(Result) then
        Result := ExitCancelled;
    end;
  except
    on E: Exception do
    begin
      Say(CommandLine, 'Setup', E.Message, diError);
      Result := ExitNotStarted;
    end;
  end;
  LogFmt('Exit code: %d', [Result]);
end;

end.
