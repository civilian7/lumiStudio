unit Setup.Uninstall;

{
  Inno Setup
  Copyright (C) 1997-2026 Jordan Russell
  Portions by Martijn Laan
  For conditions of distribution and use, see LICENSE-InnoSetup.txt.

  Altered for lumi: Setup.Uninstall.pas's two phases. A program that runs cannot delete itself: unins000.exe starts a
  copy of itself in the temporary folder, and that does the work. New: the first waits for the answer of the second and
  gives it on, so whoever started unins000.exe knows when the program is gone; the running unins000.exe is moved out of
  the program's folder meanwhile. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows, System.SysUtils, Setup.UninstallLog;
{$ENDREGION}

const
  ExitRemoved = 0;
  ExitNotBegun = 1;
  ExitPartly = 2;

type
  TUninstallOptions = record
    Silent, VerySilent, SuppressMessages, ForceClose, NoClose: Boolean;
    { the second phase: unins000.exe, and the handles of the first one: its pipe and itself }
    Uninstaller: string;
    Pipe, FirstPhase: THandle;
  end;

{ the log of the uninstaller AUninstaller; the language is the installation's from here on }
function OpenOwnLog(const AUninstaller: string): TUninstallLog;
{ the first phase: asked already, the second is started and waited for. The program's exit code: 0 all removed, 1 not
  begun, 2 some of it is left }
function FirstPhase(const AOptions: TUninstallOptions; AUninstallLog: TUninstallLog): Integer;
{ the second phase's work. AProblem: it did not begin, a program uses the files }
function RemoveAll(const AOptions: TUninstallOptions; AUninstallLog: TUninstallLog; const AProgress: TProc<Integer, Integer>;
  out AProblem: string): Integer;
{ the second phase's end: AAnswer to the first, and what that left behind deleted }
procedure AnswerFirstPhase(const AOptions: TUninstallOptions; AAnswer: Integer);
{ the copies earlier uninstallations left, Inno Setup's too }
procedure DeleteOldCopies;

implementation

{$REGION 'uses'}
uses
  Winapi.ShellAPI, System.Classes, Setup.Common, Setup.Log, Setup.Texts, Setup.InUse, Setup.Install, Setup.Shell;
{$ENDREGION}

const
  CopyName = '_unins.tmp';
  MarkName = '_unins-done.tmp';

var
  { unins000.exe where it was moved to; it has been answered already }
  MovedUninstaller: string;
  Answered: Boolean;

{ Windows lets go of a program's file a moment after its end }
procedure DeleteSoon(const AFileName: string);
begin
  for var I := 1 to 50 do
  begin
    if Winapi.Windows.DeleteFile(PChar(LongPath(AFileName))) then
      Break;
    Sleep(100);
  end;
end;

{ the second phase cannot delete its own program: a file beside it says that it has ended (while it runs the file is
  open and stays), and the next Setup or uninstaller deletes both }
procedure LeaveMark;
begin
  if SameText(ExtractFileName(ParamStr(0)), CopyName) then
    CreateFile(PChar(ExtractFilePath(ParamStr(0)) + MarkName), GENERIC_WRITE, FILE_SHARE_READ, nil, CREATE_NEW,
      FILE_ATTRIBUTE_NORMAL, 0);
end;

{ the program again, as administrator; its exit code }
function RunElevated(const AFileName, AParameters: string): Integer;
begin
  var Info := Default(TShellExecuteInfo);
  Info.cbSize := SizeOf(Info);
  Info.fMask := SEE_MASK_NOCLOSEPROCESS or SEE_MASK_NOASYNC;
  Info.lpVerb := 'runas';
  Info.lpFile := PChar(AFileName);
  Info.lpParameters := PChar(AParameters);
  Info.nShow := SW_SHOWNORMAL;
  if not ShellExecuteEx(@Info) then
    Exit(ExitNotBegun);
  WaitForSingleObject(Info.hProcess, INFINITE);
  var ExitCode: DWORD := ExitNotBegun;
  GetExitCodeProcess(Info.hProcess, ExitCode);
  CloseHandle(Info.hProcess);
  Result := ExitCode;
end;

function OpenOwnLog(const AUninstaller: string): TUninstallLog;
begin
  Result := TUninstallLog.Create;
  try
    Result.Load(ChangeFileExt(AUninstaller, '.dat'));
  except
    Result.Free;
    raise;
  end;
  var Shown: string;
  for var Root in [HKEY_CURRENT_USER, HKEY_LOCAL_MACHINE] do
    if RegReadText(Root, UninstallKeyOf(Result.AppId), 'Inno Setup: Language', Shown) then
      SetLanguage(Shown);
end;

{ ---- the first phase ---- }

{ a handle the second phase gets }
function ForChild(AHandle: THandle): THandle;
begin
  if not DuplicateHandle(GetCurrentProcess, AHandle, GetCurrentProcess, @Result, 0, True, DUPLICATE_SAME_ACCESS) then
    RaiseLastOSError;
end;

function FirstPhase(const AOptions: TUninstallOptions; AUninstallLog: TUninstallLog): Integer;
begin
  var Own := ParamStr(0);
  if (AUninstallLog.Flags and ufAdminInstalled <> 0) and not IsAdmin then
    { it has been asked: no second question }
    Exit(RunElevated(Own, CommandTail + ' /ASKED'));
  { a new folder; elevated, one where only administrators can write. The names are Inno Setup's }
  var Dir := CreateTempDir('-uninstall.tmp');
  var Copy_ := Dir + '\' + CopyName;
  if not CopyFile(PChar(Own), PChar(Copy_), True) then
    RaiseLastOSError;
  SetFileAttributes(PChar(Copy_), FILE_ATTRIBUTE_NORMAL);
  var ReadEnd, WriteEnd: THandle;
  if not CreatePipe(ReadEnd, WriteEnd, nil, 0) then
    RaiseLastOSError;
  var ChildPipe := ForChild(WriteEnd);
  CloseHandle(WriteEnd);
  var Myself := ForChild(GetCurrentProcess);
  { the log file is the second's from here on }
  StopLogging;
  var Command := Format('"%s" "/SECONDPHASE=%s" /PIPE=%d /FIRSTPHASE=%d %s', [Copy_, Own, ChildPipe, Myself, CommandTail]);
  UniqueString(Command);
  var Start := Default(TStartupInfo);
  Start.cb := SizeOf(Start);
  var Process: TProcessInformation;
  if not CreateProcess(PChar(Copy_), PChar(Command), nil, nil, True, CREATE_DEFAULT_ERROR_MODE, nil, PChar(SystemDir), Start,
    Process) then
    RaiseLastOSError;
  { the windows of the second in front }
  AllowSetForegroundWindow(Process.dwProcessId);
  CloseHandle(Process.hThread);
  CloseHandle(ChildPipe);
  CloseHandle(Myself);
  { its answer; none when it ended without }
  var Answer: Byte := ExitNotBegun;
  var Got: DWORD := 0;
  ReadFile(ReadEnd, Answer, 1, Got, nil);
  Result := Answer;
  { nothing removed: this program stays, and the copy can be deleted here }
  if Result = ExitNotBegun then
  begin
    WaitForSingleObject(Process.hProcess, 30000);
    DeleteSoon(Copy_);
    RemoveDirectory(PChar(Dir));
  end;
  CloseHandle(Process.hProcess);
end;

{ ---- the second phase ---- }

{ the files that a program has open, after it was asked to close; '' none, else what to tell }
function InTheWay(const AOptions: TUninstallOptions; AUninstallLog: TUninstallLog): string;
begin
  Result := '';
  var Files := AUninstallLog.LoggedFiles;
  var Users := autofree TFileUsers.Create;
  try
    var Busy := TFileUsers.Busy(Files);
    if Length(Busy) = 0 then
      Exit;
    var Found := Users.UsersOf(Busy);
    if not AOptions.NoClose and (Length(Found) > 0) then
    begin
      Users.Close(Found, PathDir(AOptions.Uninstaller), 60, AOptions.ForceClose);
      Sleep(500);
      Busy := TFileUsers.Busy(Files);
      if Length(Busy) = 0 then
        Exit;
      Found := Users.UsersOf(Busy);
    end;
    Result := Format(SetupText(txUninstallInUse), [AUninstallLog.AppName, UserNames(Found, Busy)]);
  except
    { a file that may not be opened: deleting it tells }
    on E: ESetupError do
      Log(E.Message);
  end;
end;

procedure Tell(const AOptions: TUninstallOptions; AAnswer: Byte);
begin
  if Answered or (AOptions.Pipe = 0) then
    Exit;
  Answered := True;
  var Written: DWORD;
  WriteFile(AOptions.Pipe, AAnswer, 1, Written, nil);
end;

function RemoveAll(const AOptions: TUninstallOptions; AUninstallLog: TUninstallLog; const AProgress: TProc<Integer, Integer>;
  out AProblem: string): Integer;
begin
  var Uninstaller := AOptions.Uninstaller;
  LogFmt('Uninstalling %s (%d records)', [AUninstallLog.AppName, AUninstallLog.Records.Count]);
  AProblem := InTheWay(AOptions, AUninstallLog);
  if AProblem <> '' then
    Exit(ExitNotBegun);
  var Complete := AUninstallLog.PerformUninstall(
    procedure
    begin
      { the uninstaller itself: it runs (the first phase waits), so it cannot be deleted, but moved }
      Winapi.Windows.DeleteFile(PChar(LongPath(ChangeFileExt(Uninstaller, '.dat'))));
      Winapi.Windows.DeleteFile(PChar(LongPath(ChangeFileExt(Uninstaller, '.msg'))));
      MovedUninstaller := UniqueName(TempDir, '.tmp');
      if MoveFileEx(PChar(LongPath(Uninstaller)), PChar(LongPath(MovedUninstaller)), 0) then
        Exit;
      { another drive: the first phase is let go, then it can be }
      MovedUninstaller := '';
      LeaveMark;
      Tell(AOptions, ExitRemoved);
      WaitForSingleObject(AOptions.FirstPhase, 30000);
      DeleteSoon(Uninstaller);
    end, AProgress);
  Result := if Complete then ExitRemoved else ExitPartly;
  Log('Uninstalled.');
end;

procedure AnswerFirstPhase(const AOptions: TUninstallOptions; AAnswer: Integer);
begin
  if MovedUninstaller <> '' then
    LeaveMark;
  Tell(AOptions, AAnswer);
  if MovedUninstaller = '' then
    Exit;
  WaitForSingleObject(AOptions.FirstPhase, 30000);
  DeleteSoon(MovedUninstaller);
end;

procedure DeleteOldCopies;
begin
  var Folder := TempDir;
  var Found: TSearchRec;
  if FindFirst(Folder + 'is-*-uninstall.tmp', faDirectory, Found) <> 0 then
    Exit;
  repeat
    var Dir := Folder + Found.Name + '\';
    if FileThere(Dir + MarkName) and Winapi.Windows.DeleteFile(PChar(Dir + MarkName)) then
    begin
      Winapi.Windows.DeleteFile(PChar(Dir + CopyName));
      RemoveDirectory(PChar(Folder + Found.Name));
    end;
  until FindNext(Found) <> 0;
  System.SysUtils.FindClose(Found);
end;

end.
