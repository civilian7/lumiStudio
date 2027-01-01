unit Vcl.Timers;

{ TTimer: OnTimer every Interval milliseconds on the thread that enabled it
  (Delphi's Vcl.ExtCtrls.TTimer). Not tied to a window or to the focus: each
  thread that runs timers gets one message-only window, and the timers are
  its WM_TIMER ids. The thread must pump messages (the UI thread does). }

interface

uses
  SysUtils, Classes, Win32.Foundation, Win32.UI.WindowsAndMessaging;

type
  /// <summary>Runs <c>OnTimer</c> every <c>Interval</c> milliseconds while <c>Enabled</c>.</summary>
  TTimer = class(TComponent)
  private
    FInterval: Cardinal;
    FEnabled: Boolean;
    FOnTimer: TNotifyEvent;
    FWindow: HWND;
    { its exception is being told (an error window may be open): it does not run again until then }
    FTelling: Boolean;
    { where Fire notes that the timer was freed by its own event }
    FFreed: PBoolean;
    procedure Fire;
    procedure SetEnabled(AValue: Boolean);
    procedure SetInterval(AValue: Cardinal);
    procedure SetOnTimer(AValue: TNotifyEvent);
    procedure Start;
    procedure Stop;
  protected
    procedure Loaded; override;
    procedure Timer; virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    { True: it runs }
    property Enabled: Boolean read FEnabled write SetEnabled default True;
    { milliseconds between two OnTimer; 0: it does not run }
    property Interval: Cardinal read FInterval write SetInterval default 1000;
    { Interval has passed; runs on the thread that started the timer. What it raises on the main thread goes to
      Application.HandleException, whoever's message loop runs, and the timer does not fire again until that is done }
    property OnTimer: TNotifyEvent read FOnTimer write SetOnTimer;
  end;

implementation

uses
  Vcl.FormFile, Vcl.Base.Forms;

const
  TimerWindowClass = 'Lumi.TimerWindow';

threadvar
  ThreadTimerWindow: HWND;

var
  ClassRegistered: Boolean;

function TimerWindowProc(AWindow: HWND; AMsg: Cardinal; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  if AMsg = WM_TIMER then
  begin
    { the id is the TTimer itself; Stop kills it before the object goes }
    { (messages still come while the program ends - UI Automation's shutdown waits with them: the application's
      objects are gone by then) }
    if Assigned(Vcl.Base.Forms.Application) then
      TTimer(Pointer(AWParam)).Fire;
    Result := 0;
  end
  else
    Result := DefWindowProcW(AWindow, AMsg, AWParam, ALParam);
end;

function TimerWindow: HWND;
begin
  if ThreadTimerWindow = 0 then
  begin
    if not ClassRegistered then
    begin
      var WindowClass := Default(WNDCLASSEXW);
      WindowClass.cbSize := SizeOf(WindowClass);
      WindowClass.lpfnWndProc := @TimerWindowProc;
      WindowClass.hInstance := ProgramInstance;
      WindowClass.lpszClassName := TimerWindowClass;
      RegisterClassExW(WindowClass);
      ClassRegistered := True;
    end;
    ThreadTimerWindow := CreateWindowExW(0, TimerWindowClass, nil, 0, 0, 0, 0, 0, HWND_MESSAGE, 0, ProgramInstance, nil);
  end;
  Result := ThreadTimerWindow;
end;

constructor TTimer.Create(AOwner: TComponent);
begin
  inherited;
  FInterval := 1000;
  FEnabled := True;
end;

destructor TTimer.Destroy;
begin
  Stop;
  if Assigned(FFreed) then
    FFreed^ := True;
  inherited;
end;

procedure TTimer.Fire;
begin
  if FTelling then
    Exit;

  { handled here and not by who dispatches the message: that may be a loop of Windows' own (a message box, the error
    window itself, a menu), and an exception through it ends the program. Another thread's loop is its owner's }
  if GetCurrentThreadId <> MainThreadID then
  begin
    Timer;
    Exit;
  end;

  var Freed := False;
  var Outer := FFreed;
  FFreed := @Freed;
  try
    try
      Timer;
    except
      on E: Exception do
      begin
        if not Freed then
          FTelling := True;
        Vcl.Base.Forms.Application.HandleException(E);
      end;
    end;
  finally
    if not Freed then
    begin
      FTelling := False;
      FFreed := Outer;
    end
    else if Assigned(Outer) then
      Outer^ := True;
  end;
end;

procedure TTimer.Start;
begin
  Stop;
  if FEnabled and (FInterval > 0) and Assigned(FOnTimer) and not (csDesigning in ComponentState) and
    not (csLoading in ComponentState) then
  begin
    FWindow := TimerWindow;
    if SetTimer(FWindow, UIntPtr(Self), FInterval, nil) = 0 then
      FWindow := 0;
  end;
end;

procedure TTimer.Stop;
begin
  if FWindow <> 0 then
  begin
    KillTimer(FWindow, UIntPtr(Self));
    FWindow := 0;
  end;
end;

procedure TTimer.Loaded;
begin
  inherited;
  Start;
end;

procedure TTimer.Timer;
begin
  if Assigned(FOnTimer) then
    FOnTimer(Self);
end;

procedure TTimer.SetEnabled(AValue: Boolean);
begin
  if FEnabled <> AValue then
  begin
    FEnabled := AValue;
    Start;
  end;
end;

procedure TTimer.SetInterval(AValue: Cardinal);
begin
  if FInterval <> AValue then
  begin
    FInterval := AValue;
    Start;
  end;
end;

procedure TTimer.SetOnTimer(AValue: TNotifyEvent);
begin
  FOnTimer := AValue;
  Start;
end;

initialization
  { the palette's System page, as Delphi's }
  RegisterFormClasses([TTimer], 'System');

end.
