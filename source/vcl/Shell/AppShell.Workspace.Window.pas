/// <summary>
///   Floating workspace host window: a top-level window without an owner window, with a thin caption bar (active screen
///   title, "to main", "pin", palette) and an optional one-line status line.
/// </summary>
/// <remarks>
///   <para>The window itself is a container. Close, to main, pin, Alt/F10 and end of move are sent out as events, and
///   the workspace (<c>AppShell.Workspace</c>) decides the policy.</para>
///   <para>Warning: there is no owner window (<c>WndParent = 0</c>, <c>WS_EX_APPWINDOW</c>): an owned window always
///   floats over its owner so the main one cannot be brought forward, and it does not appear separately on the taskbar
///   or Alt+Tab.</para>
///   <para>Warning: command scope is left to the main form: <c>ICommandScope</c> returns the main form's manager, and
///   shortcuts this window receives are also passed on to the main form (<c>ShortCutForm</c>). So shell command
///   shortcuts work as they are in floating windows.</para>
///   <para>Warning: "pin" is done with <c>SetWindowPos(HWND_TOPMOST)</c> without changing <c>FormStyle</c>: changing
///   <c>FormStyle</c> recreates the window handle and shakes the screen inside.</para>
/// </remarks>
unit AppShell.Workspace.Window;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Base.Forms,
  Vcl.Commands,
  Vcl.CommandManager,
  Vcl.TitleBarCtrls,
  Vcl.Forms,
  Vcl.StatusBar;
{$ENDREGION}

type
  TWorkspaceWindow = class;

  /// <summary>Notification while a floating window is dragged. <c>ACursor</c> is in screen coordinates.</summary>
  TWorkspaceWindowMoveEvent = procedure(ASender: TWorkspaceWindow; const ACursor: TPoint) of object;
  /// <summary>Dragging of a floating window ended. If <c>ACancelled</c>, it returned to its place (Esc).</summary>
  TWorkspaceWindowMoveEndEvent = procedure(ASender: TWorkspaceWindow; const ACursor: TPoint;
    ACancelled: Boolean) of object;

  /// <summary>Floating workspace host window (see the top of the unit).</summary>
  TWorkspaceWindow = class(TFramelessForm, ICommandScope)
  private
    FBtnMain: TCaptionButtonItem;
    FBtnPin: TCaptionButtonItem;
    FHostId: Integer;
    FMainForm: TCustomWinForm;
    FModalOwner: TCustomWinForm;
    FMoved: Boolean;
    FMoveStart: TRect;
    FPinned: Boolean;
    FSingleScreen: Boolean;
    FPaletteBox: Boolean;
    FSizing: Boolean;
    FStatus: TStatusBar;
    FOnActivated: TNotifyEvent;
    FOnCloseRequest: TNotifyEvent;
    FOnKeyMenu: TNotifyEvent;
    FOnMoveEnd: TWorkspaceWindowMoveEndEvent;
    FOnMoveToMain: TNotifyEvent;
    FOnMoving: TWorkspaceWindowMoveEvent;
    procedure ButtonMainClick(ASender: TObject);
    procedure ButtonPinClick(ASender: TObject);
    function  GetStatusVisible: Boolean;
    function  MainCommandScope: TCommandManager;
    procedure SetModalOwner(AValue: TCustomWinForm);
    procedure SetPinned(AValue: Boolean);
    procedure SetSingleScreen(AValue: Boolean);
    procedure SetPaletteBox(AValue: Boolean);
    procedure SetStatusVisible(AValue: Boolean);
    procedure WMActivate(var AMessage: TWMActivate); message WM_ACTIVATE;
    procedure WMEnterSizeMove(var AMessage: TMessage); message WM_ENTERSIZEMOVE;
    procedure WMExitSizeMove(var AMessage: TMessage); message WM_EXITSIZEMOVE;
    procedure WMMoving(var AMessage: TMessage); message WM_MOVING;
    procedure WMSizing(var AMessage: TMessage); message WM_SIZING;
    procedure WMSysCommand(var AMessage: TWMSysCommand); message WM_SYSCOMMAND;

    /// <summary>The command scope is that of the main form (see the top of the unit).</summary>
    function  ICommandScope.CommandScope = MainCommandScope;
  protected
    /// <summary>Makes it a top-level window without an owner window.</summary>
    procedure CreateParams(var AParams: TCreateParams); override;
    /// <summary>If this window has no such shortcut, passes it to the main form's shortcuts.</summary>
    function  ShortCutForm: Vcl.Base.Forms.TForm; override;
  public
    /// <summary>Creates an empty window. It is left invisible: the workspace shows it after positioning it.</summary>
    /// <param name="AHostId">Host ID (= the shell core's work window ID).</param>
    /// <param name="AMainForm">Main form to which command scope and shortcuts are left.</param>
    constructor CreateHost(AHostId: Integer; AMainForm: TCustomWinForm);
    /// <summary>Passes a close request as an event: the workspace decides the policy (return or close together) and frees
/// the window directly.</summary>
    function  CloseQuery: Boolean; override;
    /// <summary>Attaches the caption button tooltips again in the current language.</summary>
    procedure ApplyLanguage;
    /// <summary>Changes the status line text.</summary>
    procedure SetStatusText(const AText: string);
    /// <summary>Status line text.</summary>
    function  StatusText: string;
    /// <summary>Shows without stealing focus. Does not do the form's show handling (activation, position
/// correction).</summary>
    procedure ShowInactive;

    /// <summary>Host ID.</summary>
    property HostId: Integer read FHostId;
    /// <summary>Puts a command palette search box in the caption bar (default False): whoever attaches the palette turns
/// it on.</summary>
    property PaletteBox: Boolean read FPaletteBox write SetPaletteBox;
    /// <summary>Main form.</summary>
    property MainForm: TCustomWinForm read FMainForm;
    /// <summary>
    ///   Owner window when shown modally. If set, it does not appear separately on the taskbar and floats over that
    ///   window. If nil, a top-level window without owner.
    /// </summary>
    property ModalOwner: TCustomWinForm read FModalOwner write SetModalOwner;
    /// <summary>
    ///   Window holding just one screen (ordinary window or modal): hides the send-to-main, pin and search buttons. The
    ///   host view hides the tab strip.
    /// </summary>
    property SingleScreen: Boolean read FSingleScreen write SetSingleScreen;
    /// <summary>Whether to keep it always on top ("pin").</summary>
    property Pinned: Boolean read FPinned write SetPinned;
    /// <summary>Whether to show the one-line status line.</summary>
    property StatusVisible: Boolean read GetStatusVisible write SetStatusVisible;
    /// <summary>The window was activated (<c>WM_ACTIVATE</c>).</summary>
    property OnActivated: TNotifyEvent read FOnActivated write FOnActivated;
    /// <summary>A close was requested (close button, Alt+F4).</summary>
    property OnCloseRequest: TNotifyEvent read FOnCloseRequest write FOnCloseRequest;
    /// <summary>Alt or F10 was pressed: opens the palette in menu mode.</summary>
    property OnKeyMenu: TNotifyEvent read FOnKeyMenu write FOnKeyMenu;
    /// <summary>Finished moving by dragging the caption.</summary>
    property OnMoveEnd: TWorkspaceWindowMoveEndEvent read FOnMoveEnd write FOnMoveEnd;
    /// <summary>The "to main" button was pressed.</summary>
    property OnMoveToMain: TNotifyEvent read FOnMoveToMain write FOnMoveToMain;
    /// <summary>Being moved by dragging the caption.</summary>
    property OnMoving: TWorkspaceWindowMoveEvent read FOnMoving write FOnMoving;
  end;

resourcestring
  SWorkspaceWindowToMain = '메인 창으로';
  SWorkspaceWindowPin = '항상 위에';

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

const
  // 96dpi 논리값
  STATUS_HEIGHT_96 = 22;
  CAPTION_BUTTON_W_96 = 34;

{$REGION 'TWorkspaceWindow'}
constructor TWorkspaceWindow.CreateHost(AHostId: Integer; AMainForm: TCustomWinForm);
begin
  inherited CreateNew(nil);
  FHostId := AHostId;
  FMainForm := AMainForm;
  Position := poDesigned;
  KeyPreview := True;

  // 떠 있는 창의 최소화는 이 창만 — 조상은 앱 전체를 내린다.
  CaptionBar.BtnMinimize.OnAction :=
    procedure
    begin
      WindowState := wsMinimized;
    end;

  FBtnMain := CaptionButtons.Add('', 'arrow-left');
  FBtnMain.OnClick := ButtonMainClick;
  FBtnPin := CaptionButtons.Add('', 'pin');
  FBtnPin.OnClick := ButtonPinClick;
  CaptionBar.SearchBox.Visible := False;
  ApplyLanguage;

  FStatus := TStatusBar.Create(Self);
  FStatus.Parent := Self;
  FStatus.Align := alBottom;
  FStatus.Height := MulDiv(STATUS_HEIGHT_96, CurrentPPI, 96);
  FStatus.SizeGrip := False;
  var LPanel := FStatus.Panels.Add('message');
  LPanel.Kind := spkMessage;
  LPanel.AutoWidth := True;
end;

procedure TWorkspaceWindow.CreateParams(var AParams: TCreateParams);
begin
  inherited;

  { 주의: 모달이면 주인 창을 둔다 — 주인 없는 모달은 다른 창 뒤로 숨을 수 있고, 작업 표시줄에 따로 서서 막힌 메인을
    누르면 아무 반응이 없는 것처럼 보인다. }
  if Assigned(FModalOwner) and FModalOwner.HandleAllocated then
  begin
    AParams.ExStyle := AParams.ExStyle and not WS_EX_APPWINDOW;
    AParams.WndParent := FModalOwner.Handle;
    Exit;
  end;

  AParams.ExStyle := AParams.ExStyle or WS_EX_APPWINDOW;
  AParams.WndParent := 0;
end;

procedure TWorkspaceWindow.ShowInactive;
begin
  HandleNeeded;
  LayoutChildren;
  ShowWindow(Handle, SW_SHOWNOACTIVATE);
end;

procedure TWorkspaceWindow.SetModalOwner(AValue: TCustomWinForm);
begin
  if FModalOwner = AValue then
  begin
    Exit;
  end;

  FModalOwner := AValue;
  if HandleAllocated then
  begin
    RecreateWnd;
  end;
end;

procedure TWorkspaceWindow.SetSingleScreen(AValue: Boolean);
begin
  FSingleScreen := AValue;
  FBtnMain.Visible := not AValue;
  FBtnPin.Visible := not AValue;
  CaptionBar.SearchBox.Visible := FPaletteBox and not AValue;
end;

procedure TWorkspaceWindow.SetPaletteBox(AValue: Boolean);
begin
  FPaletteBox := AValue;
  CaptionBar.SearchBox.Visible := AValue and not FSingleScreen;
end;

procedure TWorkspaceWindow.ApplyLanguage;
begin
  FBtnMain.Hint := SRes(@SWorkspaceWindowToMain);
  FBtnMain.AccessibleName := FBtnMain.Hint;
  FBtnPin.Hint := SRes(@SWorkspaceWindowPin);
  FBtnPin.AccessibleName := FBtnPin.Hint;
end;

function TWorkspaceWindow.MainCommandScope: TCommandManager;
var
  LScope: ICommandScope;
begin
  Result := nil;
  if Assigned(FMainForm) and Supports(FMainForm, ICommandScope, LScope) then
  begin
    Result := LScope.CommandScope;
  end;

  if not Assigned(Result) then
  begin
    Result := Commands;
  end;
end;

function TWorkspaceWindow.CloseQuery: Boolean;
begin
  if Assigned(FOnCloseRequest) then
  begin
    FOnCloseRequest(Self);
    Exit(False);
  end;

  Result := inherited CloseQuery;
end;

function TWorkspaceWindow.ShortCutForm: Vcl.Base.Forms.TForm;
begin
  Result := FMainForm;
end;

procedure TWorkspaceWindow.ButtonMainClick(ASender: TObject);
begin
  if Assigned(FOnMoveToMain) then
  begin
    FOnMoveToMain(Self);
  end;
end;

procedure TWorkspaceWindow.ButtonPinClick(ASender: TObject);
begin
  Pinned := not Pinned;
end;

procedure TWorkspaceWindow.SetPinned(AValue: Boolean);
const
  ORDER: array[Boolean] of HWND = (HWND_NOTOPMOST, HWND_TOPMOST);
begin
  FPinned := AValue;
  FBtnPin.FPressed := AValue;
  CaptionBar.Invalidate;
  if HandleAllocated then
  begin
    SetWindowPos(Handle, ORDER[AValue], 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
  end;
end;

function TWorkspaceWindow.GetStatusVisible: Boolean;
begin
  Result := FStatus.Visible;
end;

procedure TWorkspaceWindow.SetStatusVisible(AValue: Boolean);
begin
  FStatus.Visible := AValue;
end;

procedure TWorkspaceWindow.SetStatusText(const AText: string);
begin
  FStatus.Panels[0].Text := AText;
end;

function TWorkspaceWindow.StatusText: string;
begin
  Result := FStatus.Panels[0].Text;
end;

procedure TWorkspaceWindow.WMActivate(var AMessage: TWMActivate);
begin
  inherited;

  if (AMessage.Active <> WA_INACTIVE) and Assigned(FOnActivated) then
  begin
    FOnActivated(Self);
  end;
end;

procedure TWorkspaceWindow.WMSysCommand(var AMessage: TWMSysCommand);
begin
  // 주의: 하위 4비트는 시스템 내부 플래그라 $FFF0 으로 가린다. 글자가 붙은 것(Alt+Space 의 시스템 메뉴)은 그대로 둔다.
  if ((AMessage.CmdType and $FFF0) = SC_KEYMENU) and (AMessage.Key = 0) and Assigned(FOnKeyMenu) then
  begin
    FOnKeyMenu(Self);
    AMessage.Result := 0;
    Exit;
  end;

  inherited;
end;

procedure TWorkspaceWindow.WMEnterSizeMove(var AMessage: TMessage);
begin
  inherited;

  FMoveStart := BoundsRect;
  FMoved := False;
  FSizing := False;
end;

procedure TWorkspaceWindow.WMSizing(var AMessage: TMessage);
begin
  inherited;

  FSizing := True;
end;

procedure TWorkspaceWindow.WMMoving(var AMessage: TMessage);
begin
  inherited;

  if FSizing then
  begin
    Exit;
  end;

  FMoved := True;
  if Assigned(FOnMoving) then
  begin
    FOnMoving(Self, Mouse.CursorPos);
  end;
end;

procedure TWorkspaceWindow.WMExitSizeMove(var AMessage: TMessage);
begin
  inherited;

  if not FMoved then
  begin
    Exit;
  end;

  FMoved := False;
  if Assigned(FOnMoveEnd) then
  begin
    // Esc 로 끌기를 접으면 시스템이 창을 처음 자리로 되돌린다 — 그것을 취소로 본다.
    FOnMoveEnd(Self, Mouse.CursorPos, BoundsRect = FMoveStart);
  end;
end;
{$ENDREGION}

var
  WorkspaceWindowResStrings: array[0..1] of TResStringItem;

initialization
  WorkspaceWindowResStrings[0].Res := @SWorkspaceWindowToMain; WorkspaceWindowResStrings[0].Name := 'SWorkspaceWindowToMain';
  WorkspaceWindowResStrings[1].Res := @SWorkspaceWindowPin; WorkspaceWindowResStrings[1].Name := 'SWorkspaceWindowPin';
  RegisterLangStrings('AppShell.Workspace.Window', WorkspaceWindowResStrings);

finalization
  UnregisterLangStrings(WorkspaceWindowResStrings);

end.
