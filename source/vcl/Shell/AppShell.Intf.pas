/// <summary>
///   Contracts of the business app shell: the only way business screens, the shell core and the main UI know each
///   other.
/// </summary>
/// <remarks>
///   Three contracts (design: lumiworks docs/design/framework-design.md §4.6):
///   <list type="bullet">
///     <item><c>IAppShell</c>: business screen → shell core. The <b>only channel</b> by which a business screen asks
///       the shell. A business BPL does not reference the main form class.</item>
///     <item><c>IAppShellView</c>: shell core → main UI. Implemented by main UI variants (standard, customer-specific).
///       The shell core does not know the concrete class of the main UI.</item>
///     <item><c>IScreenHost</c>: main UI ↔ business screen. The container a screen is held in (tab, MDI child, floating
///       window, docking panel). The screen does not know which container it is.</item>
///   </list>
///   Warning: requests between screens are addressed by <b>screen instance ID</b> (replacing Link's misdelivery L-6 of
///   "name → most recently registered"), and a screen receives only <b>commands it declared</b>. If the target is
///   missing or the command is not declared, it does not pass silently but raises <c>EShellError</c> (replacing L-7).
///   This unit does not use VCL: the shell core (the <c>appshell</c> package) is tested without UI.
/// </remarks>
unit AppShell.Intf;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Types,
  System.Value,
  AppShell.EventBus,
  AppShell.Context;
{$ENDREGION}

const
  // Enumeration values do not follow along as aliases: connected so that code using only this unit compiles as is.
  csSession = AppShell.Context.csSession;
  csWindow = AppShell.Context.csWindow;
  coNoReplay = AppShell.Context.coNoReplay;
  coWhenVisible = AppShell.Context.coWhenVisible;

type
  // The body of the shared context is AppShell.Context in core (TShellContext.Context returns the same thing).
  // The names are connected so that code using only this unit compiles as is.
  EShellError = AppShell.Context.EShellError;
  TContextScope = AppShell.Context.TContextScope;
  TContextKey = AppShell.Context.TContextKey;
  TContextChange = AppShell.Context.TContextChange;
  TContextChangeProc = AppShell.Context.TContextChangeProc;
  TContextGuardFunc = AppShell.Context.TContextGuardFunc;
  TContextOption = AppShell.Context.TContextOption;
  TContextOptions = AppShell.Context.TContextOptions;
  IShellContext = AppShell.Context.IShellContext;

  /// <summary>Notification kind.</summary>
  TNotifyKind = (nkInfo, nkSuccess, nkWarning, nkError);

  IAppShell = interface;

  /// <summary>Container a business screen is held in. The main UI makes it.</summary>
  IScreenHost = interface
    ['{95EDA4B6-4669-4117-A4A4-EC71344B8317}']
    /// <summary>Work window this container belongs to.</summary>
    function  WindowId: Integer;
    /// <summary>Sets the container's caption (tab or window title).</summary>
    procedure SetCaption(const ACaption: string);
    /// <summary>Brings it forward (tab selection, window activation).</summary>
    procedure Activate;
    /// <summary>Closes the container (frees the screen inside too). Only the shell core calls it.</summary>
    procedure Close;
  end;

  /// <summary>
  ///   Business screen the shell handles. Implemented on the screen side (form base <c>TBizForm</c> and so on).
  /// </summary>
  IShellScreen = interface
    ['{A06D00A2-AD46-413C-B7E0-85A831127D10}']
    /// <summary>List of commands this screen receives (case-insensitive). The shell rejects commands not here.</summary>
    function  DeclaredCommands: TArray<string>;
    /// <summary>Handles a declared command. Fill the response into <c>AResponse</c>.</summary>
    procedure HandleCommand(const ACommand: string; const ARequest, AResponse: IValue);
    /// <summary>Whether it may be closed (save confirmation and so on). If False, the close is canceled.</summary>
    function  CanClose: Boolean;
    /// <summary>
    ///   Called right after the shell registers this screen as an instance. The screen remembers the shell and its ID,
    ///   and when it closes <b>by itself</b> (the user closes the window or tab), reports it with
    ///   <c>AShell.ScreenClosed(AInstanceId)</c>.
    /// </summary>
    procedure ScreenAttached(const AShell: IAppShell; AInstanceId: Integer);
  end;

  /// <summary>Creates a business screen by screen ID (loading the business BPL and creating the form is up to the
/// implementation).</summary>
  IScreenFactory = interface
    ['{81947D9A-BC1E-4C13-BDAB-ECD93D3B813F}']
    /// <summary>Creates a business screen by screen ID. How it is made is up to the implementation.</summary>
    function  CreateScreen(const AScreenId: string; const AHost: IScreenHost;
      const AParams: IValue): IShellScreen;
  end;

  /// <summary>Judges the permission to open a screen (screen permissions of the login session). If none, all are
/// allowed.</summary>
  TScreenAuthorizer = reference to function(const AScreenId: string): Boolean;

  /// <summary>Shell core → main UI. Implemented by main UI variants.</summary>
  IAppShellView = interface
    ['{0B0800D7-7443-45BB-90B1-70B400A0B2F7}']
    /// <summary>Opens one more work window and returns its ID (§4.6.2).</summary>
    function  CreateWindow: Integer;
    /// <summary>Closes a work window (the shell core closes the containers inside first).</summary>
    procedure CloseWindow(AWindowId: Integer);
    /// <summary>Makes one screen container in that work window.</summary>
    function  CreateScreenHost(AWindowId: Integer; const AScreenId: string): IScreenHost;
    /// <summary>Shows the notification text according to its kind (nkInfo~nkError).</summary>
    procedure ShowNotification(const AText: string; AKind: TNotifyKind);
    /// <summary>Changes the status bar text of a work window.</summary>
    procedure SetStatusText(AWindowId: Integer; const AText: string);
  end;

  /// <summary>
  ///   Business screen → shell core. The only channel by which a business screen asks the shell.
  /// </summary>
  IAppShell = interface
    ['{35BB4F84-AFD9-4CAB-8E5B-9DA4E95EF8C3}']
    /// <summary>Returns the shared state the shell has (IShellContext).</summary>
    function  Context: IShellContext;
    /// <summary>
    ///   Opens a screen. The returned value is the <b>screen instance ID</b>: it differs even when the same screen is
    ///   opened several times. <c>EShellError</c> if there is no permission.
    /// </summary>
    /// <param name="AWindowId">Work window to open in. If 0, the last made (main) work window.</param>
    function  OpenScreen(const AScreenId: string; const AParams: IValue = nil; AWindowId: Integer = 0): Integer;
    /// <summary>Closes a screen. If the screen's <c>CanClose=False</c>, does not close and returns False.</summary>
    function  CloseScreen(AInstanceId: Integer): Boolean;
    /// <summary>
    ///   Sends a command to that instance and returns the response. <c>EShellError</c> if the instance is missing or
    ///   the command is not declared (does not pass silently).
    /// </summary>
    function  Request(AInstanceId: Integer; const ACommand: string; const ARequest: IValue = nil): IValue;
    /// <summary>Instance IDs of that screen that are open (in the order opened).</summary>
    function  FindScreens(const AScreenId: string): TArray<Integer>;
    /// <summary>Screen ID of the instance. An empty string if none.</summary>
    function  ScreenIdOf(AInstanceId: Integer): string;
    /// <summary>Shows a notification to the user. The default kind is nkInfo.</summary>
    procedure Notify(const AText: string; AKind: TNotifyKind = nkInfo);
    /// <summary>Changes the status bar text. AWindowId is the target work window (0 is the main window).</summary>
    procedure SetStatusText(const AText: string; AWindowId: Integer = 0);
    /// <summary>
    ///   The container reports when a screen closed <b>by itself</b> (the user pressed the tab X and so on). The shell
    ///   cleans up the instance.
    /// </summary>
    procedure ScreenClosed(AInstanceId: Integer);
  end;

  /// <summary>
  ///   (Optional) Moves the container's contents (screen) to another container without freeing: moving screens between
  ///   windows (§4.6.2). The old container is closed without contents. If a container does not implement this, the shell
  ///   does not move the screen (<c>EShellError</c>).
  /// </summary>
  IScreenHostTransfer = interface
    ['{8E2A090C-A178-4FE8-887E-DC0FC0A76C97}']
    /// <summary>Moves the screen of this container to the ATarget container.</summary>
    procedure TransferTo(const ATarget: IScreenHost);
  end;

  /// <summary>Position and size of a work window (screen coordinates, size before maximizing).</summary>
  TShellWindowPlacement = record
    Left, Top, Width, Height: Integer;
    Maximized: Boolean;
    /// <summary>Makes a placement record from position, size and maximized values.</summary>
    class function Make(ALeft, ATop, AWidth, AHeight: Integer; AMaximized: Boolean = False): TShellWindowPlacement; static;
    /// <summary>Screen coordinate rectangle (Width and Height from Left and Top).</summary>
    function BoundsRect: TRect;
  end;

  /// <summary>(Optional) Window placement of the main UI: saving and restoring the layout (§4.6.2).</summary>
  IAppShellViewLayout = interface
    ['{8D612406-66FD-4146-A7DF-26FBE8EB32AA}']
    /// <summary>Returns the current position, size and maximized value of a work window.</summary>
    function  GetPlacement(AWindowId: Integer): TShellWindowPlacement;
    /// <summary>Sets the position, size and maximized value of a work window.</summary>
    procedure SetPlacement(AWindowId: Integer; const APlacement: TShellWindowPlacement);
    /// <summary>Monitor work areas (excluding the taskbar). The primary monitor is [0].</summary>
    function  MonitorWorkAreas: TArray<TRect>;
  end;

  /// <summary>
  ///   (Optional) Work window management: implemented by the shell core <c>TAppShell</c>. Used by menus, toolbars,
  ///   agents and MCP.
  /// </summary>
  IAppShellWindows = interface
    ['{E09E7876-414F-4C4B-8F33-175FD3022757}']
    /// <summary>Opens a new work window and returns its ID.</summary>
    function  OpenWindow: Integer;
    /// <summary>Closes a work window. True if closed.</summary>
    function  CloseWindow(AWindowId: Integer): Boolean;
    /// <summary>Open work window IDs.</summary>
    function  WindowIds: TArray<Integer>;
    /// <summary>Work window holding the instance. 0 if none.</summary>
    function  WindowOf(AInstanceId: Integer): Integer;
    /// <summary>Screen instances of that work window (in the order opened).</summary>
    function  ScreensIn(AWindowId: Integer): TArray<Integer>;
    /// <summary>
    ///   Moves a screen to another work window. The screen object, state, instance ID and subscriptions stay as they
    ///   are (not recreated). Warning: work-window-scope context does not follow the screen: after a move it sees the
    ///   new window's values.
    /// </summary>
    procedure MoveScreen(AInstanceId, ATargetWindowId: Integer);
    /// <summary>
    ///   Work window layout and open screen IDs as JSON. Warning: screen parameters and context are not saved (so that
    ///   personal information such as patients does not remain on disk or pass to the next logged-in user).
    /// </summary>
    function  SaveLayout: string;
    /// <summary>
    ///   Restores a saved layout: makes windows (the first window uses the main one), fixes positions to fit the
    ///   current monitors (<c>FitPlacement</c>) and opens screens. Screens without permission or that fail to open are
    ///   skipped and returned as warnings. Open screens are not closed.
    /// </summary>
    function  RestoreLayout(const AJson: string): TArray<string>;
  end;

/// <summary>
///   Fits a saved window position to the current monitor configuration (when a monitor is missing or the resolution
///   changed). If the upper part of the window (title bar strip) is sufficiently visible in some work area, it is kept
///   on that monitor with only the size adjusted; otherwise it is moved to the center of the primary monitor. Pure
///   function.
/// </summary>
function FitPlacement(const APlacement: TShellWindowPlacement; const AWorkAreas: TArray<TRect>): TShellWindowPlacement;

implementation

uses
  System.Lang;

class function TShellWindowPlacement.Make(ALeft, ATop, AWidth, AHeight: Integer; AMaximized: Boolean): TShellWindowPlacement;
begin
  Result.Left := ALeft;
  Result.Top := ATop;
  Result.Width := AWidth;
  Result.Height := AHeight;
  Result.Maximized := AMaximized;
end;

function TShellWindowPlacement.BoundsRect: TRect;
begin
  Result := TRect.Create(Left, Top, Left + Width, Top + Height);
end;

function FitPlacement(const APlacement: TShellWindowPlacement; const AWorkAreas: TArray<TRect>): TShellWindowPlacement;
const
  GRAB_H = 30;        // 제목 막대 띠
  MIN_VISIBLE_W = 100;
  MIN_W = 200;
  MIN_H = 150;
begin
  Result := APlacement;
  if Length(AWorkAreas) = 0 then
    Exit;
  if Result.Width < MIN_W then Result.Width := MIN_W;
  if Result.Height < MIN_H then Result.Height := MIN_H;

  var LGrab := TRect.Create(Result.Left, Result.Top, Result.Left + Result.Width, Result.Top + GRAB_H);
  var LArea := -1;
  for var I := 0 to High(AWorkAreas) do
  begin
    var LCut := TRect.Intersect(LGrab, AWorkAreas[I]);
    if (LCut.Width >= MIN_VISIBLE_W) and (LCut.Height >= GRAB_H div 2) then
    begin
      LArea := I;
      Break;
    end;
  end;

  if LArea < 0 then
  begin
    { 어느 모니터에서도 잡을 수 없다 — 주 모니터 가운데. }
    var A := AWorkAreas[0];
    if Result.Width > A.Width then Result.Width := A.Width;
    if Result.Height > A.Height then Result.Height := A.Height;
    Result.Left := A.Left + (A.Width - Result.Width) div 2;
    Result.Top := A.Top + (A.Height - Result.Height) div 2;
    Exit;
  end;

  { 그 모니터 안으로 크기·위치를 맞춘다. }
  var A := AWorkAreas[LArea];
  if Result.Width > A.Width then Result.Width := A.Width;
  if Result.Height > A.Height then Result.Height := A.Height;
  if Result.Left + Result.Width > A.Right then Result.Left := A.Right - Result.Width;
  if Result.Top + Result.Height > A.Bottom then Result.Top := A.Bottom - Result.Height;
  if Result.Left < A.Left then Result.Left := A.Left;
  if Result.Top < A.Top then Result.Top := A.Top;
end;

end.
