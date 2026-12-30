unit Vcl.TaskbarProgress;

{ How far a job is, on the program's button in the taskbar: a window that shows a job's progress makes a TTaskbarProgress
  and calls Show as the job goes on. }

interface

{$REGION 'uses'}
uses
  Win32.Core.Shell,
  Winapi.Windows;
{$ENDREGION}

type
  { tpBusy: it is not known how far }
  TTaskbarState = (tpNone, tpBusy, tpNormal, tpPaused, tpError);

  TTaskbarProgress = class
  private
    FList: ITaskbarList3;
    FWindow: HWND;
    FState: TTaskbarState;
    FPercent: Integer;
  public
    { AWindow: any of the program; the button may be that of the window it belongs to }
    constructor Create(AWindow: HWND);
    { the button is as it was }
    destructor Destroy; override;
    { APercent: 0 to 100, of tpNormal, tpPaused and tpError }
    procedure Show(AState: TTaskbarState; APercent: Integer);
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  Winapi.ActiveX,
  Win32.UI.Shell;
{$ENDREGION}

constructor TTaskbarProgress.Create(AWindow: HWND);
const
  TaskbarListClass: TGUID = '{56FDF344-FD6D-11D0-958A-006097C9A090}';
begin
  inherited Create;
  FWindow := GetAncestor(AWindow, GA_ROOTOWNER);
  if (FWindow = 0) or not IsWindowVisible(FWindow) then
    FWindow := AWindow;
  { without a taskbar (another shell) there is just nothing to show }
  if Failed(CoCreateInstance(TaskbarListClass, nil, CLSCTX_INPROC_SERVER, ITaskbarList3, FList)) or
    (FList <> nil) and Failed(FList.HrInit) then
    FList := nil;
end;

destructor TTaskbarProgress.Destroy;
begin
  Show(tpNone, 0);
  inherited;
end;

procedure TTaskbarProgress.Show(AState: TTaskbarState; APercent: Integer);
begin
  if (FList = nil) or (AState = FState) and (APercent = FPercent) then
    Exit;
  var Flag := TBPF_NOPROGRESS;
  case AState of
    tpBusy: Flag := TBPF_INDETERMINATE;
    tpNormal: Flag := TBPF_NORMAL;
    tpPaused: Flag := TBPF_PAUSED;
    tpError: Flag := TBPF_ERROR;
    tpNone: ;
  end;
  if AState <> FState then
    FList.SetProgressState(FWindow, Flag);
  { a value ends the state "busy" }
  if AState in [tpNormal, tpPaused, tpError] then
    FList.SetProgressValue(FWindow, APercent, 100);
  FState := AState;
  FPercent := APercent;
end;

end.
