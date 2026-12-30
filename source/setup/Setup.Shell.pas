unit Setup.Shell;

{
  Inno Setup
  Copyright (C) 1997-2026 Jordan Russell
  Portions by Martijn Laan
  For conditions of distribution and use, see LICENSE-InnoSetup.txt.

  Altered for lumi: CreateShellLink and UnpinShellLink (Setup.InstFunc.Ole.pas), RefreshEnvironment and InstExec
  (Setup.InstFunc.pas), what lumi's Setup needs of them. New: StartAsUser. }

interface

{$REGION 'uses'}
uses
  Winapi.Windows;
{$ENDREGION}

procedure CreateShellLink(const AFileName, ATarget, AWorkingDir: string);
{ off the Start menu's pins, before the link is deleted }
procedure UnpinShellLink(const AFileName: string);
{ a program run; AWait: until it ends, AExitCode its answer. False: not started }
function RunProgram(const AFileName, AParameters, AWorkingDir: string; AWait: Boolean; AShow: Integer;
  out AExitCode: DWORD): Boolean;
{ a program started as the user at the screen: not elevated when Setup is }
function StartAsUser(const AFileName, AParameters, AWorkingDir: string): Boolean;
{ the programs told that the environment changed, and Explorer that a file or the file types did }
procedure RefreshEnvironment;
procedure NotifyShell(const APath: string; ADeleted, AIsDir: Boolean);
procedure RefreshFileTypes;

implementation

{$REGION 'uses'}
uses
  Winapi.Messages, Winapi.ActiveX, Winapi.ShlObj, Winapi.ShellAPI, System.SysUtils, System.Win.ComObj, Setup.Common,
  Setup.Log;
{$ENDREGION}

type
  IStartMenuPins = interface(IUnknown)
    ['{4CD19ADA-25A5-4A32-B3B7-347BEE5BE36B}']
    function RemoveFromList(const AItem: IUnknown): HRESULT; stdcall;
  end;

const
  ShellLink: TGUID = '{00021401-0000-0000-C000-000000000046}';
  StartMenuPin: TGUID = '{A2A9545D-A0C2-42B4-9708-A0B2BADD77C8}';
  ShellItemId: TGUID = '{43826D1E-E718-42EE-BC55-A1E261C37BFE}';

procedure CreateShellLink(const AFileName, ATarget, AWorkingDir: string);
begin
  var Link := CreateComObject(ShellLink) as IShellLinkW;
  OleCheck(Link.SetPath(PChar(ATarget)));
  { never empty: the program would start in whatever folder is the current one, and load DLLs from there }
  OleCheck(Link.SetWorkingDirectory(PChar(AWorkingDir)));
  OleCheck((Link as IPersistFile).Save(PChar(AFileName), True));
end;

function SHCreateItemFromParsingName(AName: PWideChar; const AContext: IUnknown; const AId: TGUID; out AItem): HRESULT; stdcall;
  external shell32;

procedure UnpinShellLink(const AFileName: string);
begin
  var Item: IUnknown;
  var Pins: IUnknown;
  if Succeeded(SHCreateItemFromParsingName(PChar(AFileName), nil, ShellItemId, Item)) and
    Succeeded(CoCreateInstance(StartMenuPin, nil, CLSCTX_INPROC_SERVER, IStartMenuPins, Pins)) then
    (Pins as IStartMenuPins).RemoveFromList(Item);
end;

function RunProgram(const AFileName, AParameters, AWorkingDir: string; AWait: Boolean; AShow: Integer;
  out AExitCode: DWORD): Boolean;
begin
  AExitCode := 0;
  var Command := '"' + AFileName + '"' + (if AParameters <> '' then ' ' + AParameters else '');
  UniqueString(Command);
  var WorkingDir := if AWorkingDir <> '' then AWorkingDir else PathDir(AFileName);
  var Start := Default(TStartupInfo);
  Start.cb := SizeOf(Start);
  Start.dwFlags := STARTF_USESHOWWINDOW;
  Start.wShowWindow := AShow;
  var Process: TProcessInformation;
  Result := CreateProcess(PChar(AFileName), PChar(Command), nil, nil, False, CREATE_DEFAULT_ERROR_MODE, nil,
    Pointer(WorkingDir), Start, Process);
  if not Result then
  begin
    AExitCode := GetLastError;
    Exit;
  end;
  CloseHandle(Process.hThread);
  if AWait then
  begin
    { its messages answered while it runs: a program started may wait for ours (DDE, broadcasts) }
    var Waited: DWORD := WAIT_OBJECT_0 + 1;
    while Waited = WAIT_OBJECT_0 + 1 do
    begin
      var Message: TMsg;
      while PeekMessage(Message, 0, 0, 0, PM_REMOVE) do
      begin
        TranslateMessage(Message);
        DispatchMessage(Message);
      end;
      Waited := MsgWaitForMultipleObjects(1, @Process.hProcess, False, INFINITE, QS_ALLINPUT);
    end;
    GetExitCodeProcess(Process.hProcess, AExitCode);
  end;
  CloseHandle(Process.hProcess);
end;

function CreateProcessWithTokenW(AToken: THandle; ALogonFlags: DWORD; AFileName, ACommand: PWideChar; AFlags: DWORD;
  AEnvironment: Pointer; AWorkingDir: PWideChar; const AStart: TStartupInfo; out AProcess: TProcessInformation): BOOL; stdcall;
  external advapi32;

{ with the token of the shell (Explorer): the user who is signed in, not elevated }
function StartWithShellToken(const AFileName, ACommand, AWorkingDir: string): Boolean;
begin
  Result := False;
  var ShellProcess: DWORD := 0;
  if (GetShellWindow = 0) or (GetWindowThreadProcessId(GetShellWindow, @ShellProcess) = 0) then
    Exit;
  var Handle := OpenProcess(PROCESS_QUERY_INFORMATION, False, ShellProcess);
  if Handle = 0 then
    Exit;
  var Token: THandle := 0;
  var Copied: THandle := 0;
  if OpenProcessToken(Handle, TOKEN_DUPLICATE, Token) and
    DuplicateTokenEx(Token, TOKEN_QUERY or TOKEN_ASSIGN_PRIMARY or TOKEN_DUPLICATE or TOKEN_ADJUST_DEFAULT or $0100
      { TOKEN_ADJUST_SESSIONID }, nil, SecurityImpersonation, TokenPrimary, Copied) then
  begin
    var Command := ACommand;
    UniqueString(Command);
    var Start := Default(TStartupInfo);
    Start.cb := SizeOf(Start);
    var Process: TProcessInformation;
    Result := CreateProcessWithTokenW(Copied, 0, PChar(AFileName), PChar(Command), 0, nil, PChar(AWorkingDir), Start, Process);
    if Result then
    begin
      CloseHandle(Process.hThread);
      CloseHandle(Process.hProcess);
    end;
  end;
  if Copied <> 0 then
    CloseHandle(Copied);
  if Token <> 0 then
    CloseHandle(Token);
  CloseHandle(Handle);
end;

function StartAsUser(const AFileName, AParameters, AWorkingDir: string): Boolean;
begin
  var ExitCode: DWORD;
  { an elevated Setup does not start the program elevated }
  if IsAdmin then
    Result := StartWithShellToken(AFileName, '"' + AFileName + '" ' + AParameters, AWorkingDir)
  else
    Result := RunProgram(AFileName, AParameters, AWorkingDir, False, SW_SHOWNORMAL, ExitCode);
  if not Result then
    LogFmt('Not started: %s (%d)', [AFileName, GetLastError]);
end;

procedure RefreshEnvironment;
begin
  { without waiting for a program that hangs }
  var Answer: DWORD_PTR := 0;
  SendMessageTimeout(HWND_BROADCAST, WM_SETTINGCHANGE, 0, LPARAM(PChar('Environment')), SMTO_ABORTIFHUNG, 5000, @Answer);
end;

procedure NotifyShell(const APath: string; ADeleted, AIsDir: Boolean);
begin
  var Event: Integer := if AIsDir then (if ADeleted then SHCNE_RMDIR else SHCNE_MKDIR)
    else (if ADeleted then SHCNE_DELETE else SHCNE_CREATE);
  SHChangeNotify(Event, SHCNF_PATHW, PChar(APath), nil);
  SHChangeNotify(SHCNE_UPDATEDIR, SHCNF_PATHW or SHCNF_FLUSH, PChar(PathDir(APath)), nil);
end;

procedure RefreshFileTypes;
begin
  SHChangeNotify(SHCNE_ASSOCCHANGED, SHCNF_IDLIST, nil, nil);
end;

initialization
  CoInitializeEx(nil, COINIT_APARTMENTTHREADED);
end.
