unit Server.StopSignal;

{ How a program of the server is told to stop: the keys and the closing of its console window, or a call from any
  thread. }

interface

{$REGION 'uses'}
uses
  System.SyncObjs;
{$ENDREGION}

{ set from the moment the stop is asked for }
function StopEvent: TEvent;
procedure AskToStop;

{ from here to EndWatching the console asks for the stop. AObeysKeys = False: Ctrl+C and Ctrl+Break are left to the
  supervisor, which gets them too }
procedure WatchConsole(AObeysKeys: Boolean = True);
{ the program has stopped: a console that is closing need not wait any longer }
procedure EndWatching;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.Windows;
{$ENDREGION}

var
  { with the services of Windows, away from everybody's screen }
  IsInServiceSession: Boolean;
  { a console event comes on a thread of its own }
  StopAsked, HasStopped: TEvent;
  ObeysKeys: Boolean;

function StopEvent: TEvent;
begin
  Result := StopAsked;
end;

procedure AskToStop;
begin
  StopAsked.SetEvent;
end;

function OnConsoleEvent(AEvent: DWORD): BOOL; stdcall;
begin
  Result := True;
  if (AEvent in [CTRL_C_EVENT, CTRL_BREAK_EVENT]) and not ObeysKeys then
    Exit;
  { there it is told of anybody's logging off, which is nothing to a server }
  if (AEvent = CTRL_LOGOFF_EVENT) and IsInServiceSession then
    Exit;

  AskToStop;
  { Windows ends the process when this returns, some 5 seconds at the latest }
  if AEvent in [CTRL_CLOSE_EVENT, CTRL_LOGOFF_EVENT, CTRL_SHUTDOWN_EVENT] then
    HasStopped.WaitFor(INFINITE);
end;

procedure WatchConsole(AObeysKeys: Boolean);
begin
  ObeysKeys := AObeysKeys;
  var Session: Cardinal := 0;
  IsInServiceSession := ProcessIdToSessionId(GetCurrentProcessId, Session) and (Session = 0);
  StopAsked.ResetEvent;
  HasStopped.ResetEvent;
  SetConsoleCtrlHandler(@OnConsoleEvent, True);
end;

procedure EndWatching;
begin
  SetConsoleCtrlHandler(@OnConsoleEvent, False);
  HasStopped.SetEvent;
end;

initialization
  StopAsked := TEvent.Create(nil, True, False, '');
  HasStopped := TEvent.Create(nil, True, False, '');

finalization
  StopAsked.Free;
  HasStopped.Free;

end.
