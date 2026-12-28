unit Launcher.Progress;

{ The launcher's two windows, both Windows' task dialogs: the first download with its progress, and a problem. }

interface

type
  { False: the user stopped it }
  TInstallProgress = reference to function(AReceived, ATotal: Int64): Boolean;
  TInstallWork = reference to procedure(const AProgress: TInstallProgress);

{ runs the work in a thread under a progress window; False when the user stopped it. AProblem: its exception }
function InstallInView(const ATitle: string; const AWork: TInstallWork; out AProblem: string): Boolean;
procedure ShowProblem(const ATitle, AText, ADetail: string);

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Lang,
  Winapi.Windows,
  Win32.Core.Shell,
  Win32.UI.Controls,
  Launcher.Texts;
{$ENDREGION}

type
  TInstallThread = class(TThread)
  private
    FWork: TInstallWork;
    FProblem: string;
    { written by one side, read by the other }
    FPercent: Integer;
    FStop: Integer;
    FDone: Integer;
  protected
    procedure Execute; override;
  end;

procedure TInstallThread.Execute;
begin
  try
    FWork(
      function(AReceived, ATotal: Int64): Boolean
      begin
        if ATotal > 0 then
          InterlockedExchange(FPercent, Integer(AReceived * 100 div ATotal));
        Result := FStop = 0;
      end);
  except
    on E: Exception do
      FProblem := E.Message;
  end;
  InterlockedExchange(FDone, 1);
end;

function ProgressCallback(AWindow: HWND; AMessage: Cardinal; AWParam: WPARAM; ALParam: LPARAM;
  AData: NativeInt): HRESULT; stdcall;
begin
  Result := S_OK;
  var Thread := TInstallThread(AData);
  if AMessage = Cardinal(TDN_TIMER) then
  begin
    SendMessage(AWindow, Cardinal(TDM_SET_PROGRESS_BAR_POS), Thread.FPercent, 0);
    if Thread.FDone <> 0 then
      SendMessage(AWindow, Cardinal(TDM_CLICK_BUTTON), IDCANCEL, 0);
  end
  else if (AMessage = Cardinal(TDN_BUTTON_CLICKED)) and (Thread.FDone = 0) then
    InterlockedExchange(Thread.FStop, 1);
end;

function InstallInView(const ATitle: string; const AWork: TInstallWork; out AProblem: string): Boolean;
begin
  var Thread := TInstallThread.Create(True);
  try
    Thread.FWork := AWork;
    Thread.Start;
    { Config has only its address }
    var Instruction := SRes(@SLauncherDownloading);
    var Config := Default(TASKDIALOGCONFIG);
    Config.cbSize := SizeOf(Config);
    Config.dwFlags := TDF_SHOW_PROGRESS_BAR or TDF_CALLBACK_TIMER or TDF_ALLOW_DIALOG_CANCELLATION;
    Config.dwCommonButtons := TDCBF_CANCEL_BUTTON;
    Config.pszWindowTitle := PWideChar(ATitle);
    Config.pszMainInstruction := PWideChar(Instruction);
    Config.pfCallback := @ProgressCallback;
    Config.lpCallbackData := NativeInt(Thread);
    TaskDialogIndirect(Config, nil, nil, nil);
    Thread.WaitFor;
    Result := Thread.FStop = 0;
    AProblem := Thread.FProblem;
  finally
    Thread.Free;
  end;
end;

procedure ShowProblem(const ATitle, AText, ADetail: string);
begin
  MessageBox(0, PChar(AText + sLineBreak + sLineBreak + ADetail), PChar(ATitle), MB_OK or MB_ICONERROR);
end;

end.
