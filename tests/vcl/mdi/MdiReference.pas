/// <summary>
///   The yardstick: a real Windows MDI frame (MDICLIENT, WM_MDI*), driven by messages only. The frame is never
///   shown and never activated; what Windows does to the children is read back as rectangles, order and text.
/// </summary>
unit MdiReference;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Types,
  Winapi.Windows,
  Winapi.Messages;
{$ENDREGION}

type
  TWinMdi = class
  private
    FFrame: HWND;
    FClient: HWND;
    FMenuBar: HMENU;
    FWindowMenu: HMENU;
    FChildren: TList;
    FActiveBefore: HWND;
    function GetChild(AIndex: Integer): HWND;
    function GetCount: Integer;
  public
    /// <summary>
    ///   A frame whose MDI area is exactly AWidth by AHeight pixels. Windows leaves some things undone while the
    ///   frame is not visible (scroll bars, a new child taking over the maximized state), so it is shown: far off
    ///   every screen, without being activated, and not in the task bar.
    /// </summary>
    constructor Create(AWidth, AHeight: Integer; const ATitle: string = 'App'; AShown: Boolean = True);
    destructor Destroy; override;

    /// <summary>A child at the place and size Windows chooses (CW_USEDEFAULT).</summary>
    function Add(const ATitle: string): HWND; overload;
    function Add(const ATitle: string; ALeft, ATop, AWidth, AHeight: Integer): HWND; overload;
    procedure Remove(AChild: HWND);
    /// <summary>
    ///   Makes the frame the active window of this thread again if something took that away. Windows activates the
    ///   next child after minimizing the active one only when the frame is the active window.
    /// </summary>
    procedure TakeActive;
    procedure Resize(AWidth, AHeight: Integer);
    /// <summary>Lets Windows do what it posts to itself (the scroll bars are worked out that way).</summary>
    procedure Pump;

    procedure Cascade;
    procedure TileHorizontal;
    procedure TileVertical;
    procedure ArrangeIcons;
    procedure Next;
    procedure Previous;
    procedure Activate(AChild: HWND);
    procedure Maximize(AChild: HWND);
    procedure Minimize(AChild: HWND);
    procedure Restore(AChild: HWND);
    procedure Move(AChild: HWND; ALeft, ATop, AWidth, AHeight: Integer);
    /// <summary>ShowWindow: what Delphi's WindowState does (SW_SHOWNORMAL, SW_MINIMIZE, SW_SHOWMAXIMIZED).</summary>
    procedure Show(AChild: HWND; ACommand: Integer);
    /// <summary>WM_SYSCOMMAND: what the caption buttons and the system menu do (SC_*).</summary>
    procedure SysCommand(AChild: HWND; ACommand: Integer);

    function Active: HWND;
    /// <summary>The child's rectangle in the MDI area's coordinates.</summary>
    function Place(AChild: HWND): TRect;
    function IsMaximized(AChild: HWND): Boolean;
    function IsMinimized(AChild: HWND): Boolean;
    /// <summary>"N" normal, "X" maximized, "I" minimized.</summary>
    function State(AChild: HWND): Char;
    /// <summary>The inside of the child (its client area) in the MDI area's coordinates.</summary>
    function InsideOf(AChild: HWND): TRect;
    /// <summary>The active child, then the children from the top one down, then each one's state: "a=1 z=[1 0 2] s=NXI".</summary>
    function Signature: string;
    /// <summary>The children from the top one down, as indices into Children, e.g. "2 0 1".</summary>
    function Order: string;
    function IndexOf(AChild: HWND): Integer;
    function FrameTitle: string;
    /// <summary>The items of the window menu, one a line; a checked one starts with "*", a separator is "-".</summary>
    function WindowMenuItems: string;
    /// <summary>How many items the menu bar has (a maximized child adds its own to both ends).</summary>
    function MenuBarCount: Integer;
    /// <summary>The scroll range of the area, "h:min..max v:min..max"; a bar that is not there is "h:-".</summary>
    function ScrollRanges: string;
    /// <summary>The inside of the area: smaller than the area by the scroll bars that show.</summary>
    function Inside: TSize;
    /// <summary>The items of a child's system menu, one a line; one that cannot be chosen now starts with "~".</summary>
    function SystemMenuItems(AChild: HWND): string;
    /// <summary>Caption height + frame: what cascade steps by.</summary>
    class function Spacing: Integer;

    property Count: Integer read GetCount;
    property Children[AIndex: Integer]: HWND read GetChild; default;
    property Client: HWND read FClient;
    property Frame: HWND read FFrame;
  end;

var
  { what reached the children of the reference and can change which one is active, since it was last emptied }
  ChildMessages: string;

implementation

const
  FrameClass = 'LumiMdiReferenceFrame';
  ChildClass = 'LumiMdiReferenceChild';
  FirstChildId = 5000;

var
  ClassesRegistered: Boolean;
  CreatingClient: HWND;

function FrameProc(AWindow: HWND; AMessage: Cardinal; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  var Client := HWND(GetWindowLongPtrW(AWindow, GWLP_USERDATA));
  if Client = 0 then
    Client := CreatingClient;
  { the area is sized here, not by the frame: DefFrameProc would stretch it over the frame on WM_SIZE }
  if AMessage = WM_SIZE then
    Result := DefWindowProcW(AWindow, AMessage, AWParam, ALParam)
  else
    Result := DefFrameProcW(AWindow, Client, AMessage, AWParam, ALParam);
end;

function WindowText(AWindow: HWND): string;
var
  Buffer: array[0..255] of WideChar;
begin
  var Length := GetWindowTextW(AWindow, @Buffer[0], 256);
  SetString(Result, PWideChar(@Buffer[0]), Length);
end;

function ChildProc(AWindow: HWND; AMessage: Cardinal; AWParam: WPARAM; ALParam: LPARAM): LRESULT; stdcall;
begin
  case AMessage of
    WM_SETFOCUS, WM_KILLFOCUS, WM_CHILDACTIVATE, WM_MDIACTIVATE, WM_SIZE, WM_SYSCOMMAND, WM_NCACTIVATE, WM_MOUSEACTIVATE,
    WM_SHOWWINDOW, WM_WINDOWPOSCHANGING:
      begin
        var Flags := '';
        if AMessage = WM_WINDOWPOSCHANGING then
          Flags := ' flags ' + IntToHex(PWindowPos(ALParam).flags, 4);
        var Sender := if InSendMessageEx(nil) <> 0 then ' from another thread' else '';
        ChildMessages := ChildMessages + Format('%s: %.4x %x%s%s; ', [WindowText(AWindow), AMessage, AWParam, Flags, Sender]);
      end;
  end;
  Result := DefMDIChildProcW(AWindow, AMessage, AWParam, ALParam);
end;

procedure RegisterClasses;
begin
  if ClassesRegistered then
    Exit;
  var Info := Default(WNDCLASSEXW);
  Info.cbSize := SizeOf(Info);
  Info.hInstance := HInstance;
  Info.hCursor := LoadCursorW(0, PWideChar(IDC_ARROW));
  Info.hbrBackground := HBRUSH(COLOR_APPWORKSPACE + 1);
  Info.lpfnWndProc := @FrameProc;
  Info.lpszClassName := FrameClass;
  RegisterClassExW(Info);
  Info.lpfnWndProc := @ChildProc;
  Info.hbrBackground := HBRUSH(COLOR_WINDOW + 1);
  Info.lpszClassName := ChildClass;
  RegisterClassExW(Info);
  ClassesRegistered := True;
end;

function MenuText(AMenu: HMENU; APosition: Integer): string;
var
  Buffer: array[0..255] of WideChar;
begin
  var Length := GetMenuStringW(AMenu, APosition, @Buffer[0], 256, MF_BYPOSITION);
  SetString(Result, PWideChar(@Buffer[0]), Length);
end;

function MenuLines(AMenu: HMENU): string;
begin
  Result := '';
  for var I := 0 to GetMenuItemCount(AMenu) - 1 do
  begin
    var State := GetMenuState(AMenu, I, MF_BYPOSITION);
    var Line: string;
    if (State and MF_SEPARATOR) <> 0 then
      Line := '-'
    else
    begin
      Line := StringReplace(MenuText(AMenu, I), #9, '|', [rfReplaceAll]);
      if (State and MF_CHECKED) <> 0 then
        Line := '*' + Line;
      if (State and (MF_GRAYED or MF_DISABLED)) <> 0 then
        Line := '~' + Line;
    end;
    if Result <> '' then
      Result := Result + #10;
    Result := Result + Line;
  end;
end;

{ TWinMdi }

constructor TWinMdi.Create(AWidth, AHeight: Integer; const ATitle: string; AShown: Boolean);
begin
  inherited Create;
  FChildren := TList.Create;
  RegisterClasses;

  FMenuBar := CreateMenu;
  var FileMenu := CreatePopupMenu;
  AppendMenuW(FileMenu, MF_STRING, 100, 'New');
  AppendMenuW(FMenuBar, MF_POPUP, NativeUInt(FileMenu), 'File');
  FWindowMenu := CreatePopupMenu;
  AppendMenuW(FWindowMenu, MF_STRING, 101, 'Cascade');
  AppendMenuW(FMenuBar, MF_POPUP, NativeUInt(FWindowMenu), 'Window');

  FFrame := CreateWindowExW(WS_EX_TOOLWINDOW or WS_EX_NOACTIVATE, FrameClass, PWideChar(ATitle),
    WS_OVERLAPPEDWINDOW or WS_CLIPCHILDREN, -30000, -30000, AWidth + 200, AHeight + 200, 0, FMenuBar, HInstance, nil);

  var Info := Default(CLIENTCREATESTRUCT);
  Info.hWindowMenu := FWindowMenu;
  Info.idFirstChild := FirstChildId;
  FClient := CreateWindowExW(0, 'MDICLIENT', nil, WS_CHILD or WS_CLIPCHILDREN or WS_VISIBLE or WS_HSCROLL or WS_VSCROLL,
    0, 0, AWidth, AHeight, FFrame, 0, HInstance, @Info);
  SetWindowLongPtrW(FFrame, GWLP_USERDATA, NativeInt(FClient));
  Resize(AWidth, AHeight);
  if AShown then
  begin
    ShowWindow(FFrame, SW_SHOWNOACTIVATE);
    { the active window of this thread, as the frame of a running application is: Windows gives the keyboard focus
      to the active child only then, and what it does when the focused child is minimized depends on it. This is
      not the foreground window - the user's window keeps the keyboard }
    FActiveBefore := SetActiveWindow(FFrame);
  end;
end;

destructor TWinMdi.Destroy;
begin
  if FFrame <> 0 then
    DestroyWindow(FFrame);
  if (FActiveBefore <> 0) and IsWindow(FActiveBefore) then
    SetActiveWindow(FActiveBefore);
  FChildren.Free;
  inherited Destroy;
end;

procedure TWinMdi.TakeActive;
begin
  if GetActiveWindow <> FFrame then
    SetActiveWindow(FFrame);
end;

procedure TWinMdi.Resize(AWidth, AHeight: Integer);
begin
  { the area itself: the window of MDICLIENT has no border here, its client is its window while no scroll bar shows }
  MoveWindow(FClient, 0, 0, AWidth, AHeight, True);
end;

procedure TWinMdi.Pump;
var
  Posted: TMsg;
begin
  while PeekMessageW(Posted, 0, 0, 0, PM_REMOVE) do
  begin
    TranslateMessage(Posted);
    DispatchMessageW(Posted);
  end;
end;

function TWinMdi.GetChild(AIndex: Integer): HWND;
begin
  Result := HWND(FChildren[AIndex]);
end;

function TWinMdi.GetCount: Integer;
begin
  Result := FChildren.Count;
end;

function TWinMdi.IndexOf(AChild: HWND): Integer;
begin
  Result := FChildren.IndexOf(Pointer(AChild));
end;

function TWinMdi.Add(const ATitle: string): HWND;
begin
  Result := Add(ATitle, Integer(CW_USEDEFAULT), Integer(CW_USEDEFAULT), Integer(CW_USEDEFAULT), Integer(CW_USEDEFAULT));
end;

function TWinMdi.Add(const ATitle: string; ALeft, ATop, AWidth, AHeight: Integer): HWND;
begin
  var Info := Default(MDICREATESTRUCTW);
  Info.szClass := ChildClass;
  Info.szTitle := PWideChar(ATitle);
  Info.hOwner := HInstance;
  Info.x := ALeft;
  Info.y := ATop;
  Info.cx := AWidth;
  Info.cy := AHeight;
  Result := HWND(SendMessageW(FClient, WM_MDICREATE, 0, LPARAM(@Info)));
  if Result <> 0 then
    FChildren.Add(Pointer(Result));
end;

procedure TWinMdi.Remove(AChild: HWND);
begin
  SendMessageW(FClient, WM_MDIDESTROY, WPARAM(AChild), 0);
  FChildren.Remove(Pointer(AChild));
end;

procedure TWinMdi.Cascade;
begin
  SendMessageW(FClient, WM_MDICASCADE, 0, 0);
end;

procedure TWinMdi.TileHorizontal;
begin
  SendMessageW(FClient, WM_MDITILE, MDITILE_HORIZONTAL, 0);
end;

procedure TWinMdi.TileVertical;
begin
  SendMessageW(FClient, WM_MDITILE, MDITILE_VERTICAL, 0);
end;

procedure TWinMdi.ArrangeIcons;
begin
  SendMessageW(FClient, WM_MDIICONARRANGE, 0, 0);
end;

procedure TWinMdi.Next;
begin
  SendMessageW(FClient, WM_MDINEXT, 0, 0);
end;

procedure TWinMdi.Previous;
begin
  SendMessageW(FClient, WM_MDINEXT, 0, 1);
end;

procedure TWinMdi.Activate(AChild: HWND);
begin
  SendMessageW(FClient, WM_MDIACTIVATE, WPARAM(AChild), 0);
end;

procedure TWinMdi.Maximize(AChild: HWND);
begin
  SendMessageW(FClient, WM_MDIMAXIMIZE, WPARAM(AChild), 0);
end;

procedure TWinMdi.Minimize(AChild: HWND);
begin
  ShowWindow(AChild, SW_MINIMIZE);
end;

procedure TWinMdi.Restore(AChild: HWND);
begin
  SendMessageW(FClient, WM_MDIRESTORE, WPARAM(AChild), 0);
end;

procedure TWinMdi.Move(AChild: HWND; ALeft, ATop, AWidth, AHeight: Integer);
begin
  MoveWindow(AChild, ALeft, ATop, AWidth, AHeight, True);
end;

function TWinMdi.Active: HWND;
begin
  Pump;
  Result := HWND(SendMessageW(FClient, WM_MDIGETACTIVE, 0, 0));
end;

function TWinMdi.Place(AChild: HWND): TRect;
begin
  Pump;
  GetWindowRect(AChild, Result);
  MapWindowPoints(0, FClient, @Result, 2);
end;

function TWinMdi.IsMaximized(AChild: HWND): Boolean;
begin
  Result := IsZoomed(AChild);
end;

function TWinMdi.IsMinimized(AChild: HWND): Boolean;
begin
  Result := IsIconic(AChild);
end;

function TWinMdi.State(AChild: HWND): Char;
begin
  if IsIconic(AChild) then
    Result := 'I'
  else if IsZoomed(AChild) then
    Result := 'X'
  else
    Result := 'N';
end;

function TWinMdi.InsideOf(AChild: HWND): TRect;
begin
  Pump;
  GetClientRect(AChild, Result);
  MapWindowPoints(AChild, FClient, @Result, 2);
end;

function TWinMdi.Signature: string;
begin
  var States := '';
  for var I := 0 to Count - 1 do
    States := States + State(Children[I]);
  Result := Format('a=%d z=[%s] s=%s', [IndexOf(Active), Order, States]);
end;

procedure TWinMdi.Show(AChild: HWND; ACommand: Integer);
begin
  ShowWindow(AChild, ACommand);
end;

procedure TWinMdi.SysCommand(AChild: HWND; ACommand: Integer);
begin
  SendMessageW(AChild, WM_SYSCOMMAND, WPARAM(ACommand), 0);
end;

function TWinMdi.Order: string;
begin
  Result := '';
  var Window := GetWindow(FClient, GW_CHILD);
  while Window <> 0 do
  begin
    var Position := IndexOf(Window);
    if Position >= 0 then
    begin
      if Result <> '' then
        Result := Result + ' ';
      Result := Result + IntToStr(Position);
    end;
    Window := GetWindow(Window, GW_HWNDNEXT);
  end;
end;

function TWinMdi.FrameTitle: string;
begin
  Result := WindowText(FFrame);
end;

function TWinMdi.WindowMenuItems: string;
begin
  Result := MenuLines(FWindowMenu);
end;

function TWinMdi.MenuBarCount: Integer;
begin
  Result := GetMenuItemCount(GetMenu(FFrame));
end;

function TWinMdi.ScrollRanges: string;

  function Bar(AWhich: Integer; AStyle: NativeInt; const ALabel: string): string;
  var
    Info: TScrollInfo;
  begin
    if (GetWindowLongPtrW(FClient, GWL_STYLE) and AStyle) = 0 then
      Exit(ALabel + ':-');
    Info := Default(TScrollInfo);
    Info.cbSize := SizeOf(Info);
    Info.fMask := SIF_ALL;
    GetScrollInfo(FClient, AWhich, Info);
    Result := Format('%s:%d..%d page %d pos %d', [ALabel, Info.nMin, Info.nMax, Info.nPage, Info.nPos]);
  end;

begin
  Pump;
  Result := Bar(SB_HORZ, WS_HSCROLL, 'h') + ' ' + Bar(SB_VERT, WS_VSCROLL, 'v');
end;

function TWinMdi.Inside: TSize;
var
  Area: TRect;
begin
  Pump;
  GetClientRect(FClient, Area);
  Result.cx := Area.Right;
  Result.cy := Area.Bottom;
end;

function TWinMdi.SystemMenuItems(AChild: HWND): string;
begin
  { Windows grays the items when the menu is about to open }
  var Menu := GetSystemMenu(AChild, False);
  SendMessageW(AChild, WM_INITMENU, WPARAM(Menu), 0);
  SendMessageW(AChild, WM_INITMENUPOPUP, WPARAM(Menu), MakeLParam(0, 1));
  Result := MenuLines(Menu);
end;

class function TWinMdi.Spacing: Integer;
begin
  Result := GetSystemMetrics(SM_CYCAPTION) + GetSystemMetrics(SM_CYFRAME);
end;

end.
