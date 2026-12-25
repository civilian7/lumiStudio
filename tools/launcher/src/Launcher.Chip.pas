unit Launcher.Chip;

{ The name and version of the program in the title bar of its main window: a click opens the application's menu, and
  while there is a new version (Launcher.Prompt) its ground blinks and its hint says which.

    Chip := TProgramChip.Create(Self);
    Chip.Menu := MoreMenu;                    // or ShowCommands([ActHelp, ActUpdate, nil, ActAbout])
    Chip.PlaceOn(TitleBar);                   // a shell's window: Chip.PlaceOn(CaptionBar)
    Chip.Watch(Settings.CheckUpdates);        // tells of the last update, and looks for a new version when asked to

  Without a launcher (a build in the project's folder) it shows the name and version, and nothing else happens. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  Winapi.Windows,
  Vcl.Controls,
  Vcl.ExtCtrls,
  Vcl.Direct2D,
  Vcl.ActionList,
  Vcl.Bar;
{$ENDREGION}

type
  TProgramChip = class(TCustomControl)
  private
    FText: string;
    FNewVersion: string;
    FHot: Boolean;
    FPhase: Integer;
    FTimer: TTimer;
    FMenu: TPopupMenu;
    FOwnMenu: TPopupMenu;
    FCommands: TArray<TBasicAction>;
    FUpdateAction: TContainedAction;
    { the window whose title bar gives it the mouse (HookWindow) }
    FHooked: HWND;
    procedure Blink(Sender: TObject);
    procedure SetNewVersion(const AValue: string);
    procedure SetMenu(AValue: TPopupMenu);
    procedure SetUpdateAction(AValue: TContainedAction);
    procedure UpdateChanged(Sender: TObject);
    procedure UpdateExecute(Sender: TObject);
    procedure ShowHintText;
    procedure FillCommands;
    procedure HookWindow;
    procedure Place;
    procedure CMMouseEnter(var Message: TMessage); message CM_MOUSEENTER;
    procedure CMMouseLeave(var Message: TMessage); message CM_MOUSELEAVE;
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure Click; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    { on the title bar of the window. A TTitleBar has it after the window's icon, over the caption; the CaptionBar of
      a shell's window before its buttons at the right, where the title and the menu end before it. Without a text
      yet it shows the application's title and the version of the program }
    procedure PlaceOn(ABar: TControl);
    { as wide as the text }
    procedure ShowText(const AText: string);
    { the menu is made of these commands at every click, with the captions they have then; nil is a line }
    procedure ShowCommands(const AActions: array of TBasicAction);
    { the menu under the chip, as a click does after OnClick }
    procedure OpenMenu;
    { once the window is there: tells what became of the last update, and with ACheck looks for a new version now
      and every hour (WatchForUpdate) }
    procedure Watch(ACheck: Boolean = True);
    { whether the mouse at this place of the screen is over the chip }
    function IsAt(AX, AY: Integer): Boolean;
    { '' none. It follows the launcher's answer by itself }
    property NewVersion: string read FNewVersion write SetNewVersion;
    { opened under the chip by a click; an application that fills it first does so in OnClick }
    property Menu: TPopupMenu read FMenu write SetMenu;
    { the application's command that looks for updates: without a launcher it is disabled, and without an OnExecute of
      its own it asks the launcher (AskForUpdate) }
    property UpdateAction: TContainedAction read FUpdateAction write SetUpdateAction;
    property OnClick;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.Types,
  System.Lang,
  Winapi.Messages,
  Winapi.CommCtrl,
  Vcl.Base.Forms,
  Vcl.Forms,
  Vcl.Style,
  Vcl.Themes,
  Vcl.AnimEngine,
  Vcl.ButtonRender,
  Vcl.TitleBarCtrls,
  Launcher.Texts,
  Launcher.Client,
  Launcher.Prompt;
{$ENDREGION}

const
  BlinkTime = 1600;
  BlinkStep = 80;
  ChipPadding = 11;
  ChevronRoom = 16;
  { of a TTitleBar: its icon and the space after it }
  IconRoom = 16 + 8;

{ a title bar gives the mouse only to controls that take the focus, and anywhere else it moves the window. The chip
  takes none, as the window's own buttons: over it the window is asked to answer as for its client area }
function ChipHitTest(AWindow: HWND; AMessage: UINT; AWParam: WPARAM; ALParam: LPARAM; AId: UINT_PTR;
  AChip: DWORD_PTR): LRESULT; stdcall;
begin
  Result := DefSubclassProc(AWindow, AMessage, AWParam, ALParam);
  if (AMessage = WM_NCHITTEST) and (Result = HTCAPTION) and
    TProgramChip(AChip).IsAt(SmallInt(LoWord(ALParam)), SmallInt(HiWord(ALParam))) then
    Result := HTCLIENT;
end;

constructor TProgramChip.Create(AOwner: TComponent);
begin
  inherited;
  Height := 24;
  Cursor := crHandPoint;
  { as the window's own buttons }
  TabStop := False;
  ShowHint := True;
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := BlinkStep;
  FTimer.OnTimer := Blink;
  ListenForUpdate(UpdateChanged);
  UpdateChanged(nil);
end;

destructor TProgramChip.Destroy;
begin
  ForgetUpdateListener(UpdateChanged);
  if FHooked <> 0 then
    RemoveWindowSubclass(FHooked, @ChipHitTest, UINT_PTR(Self));
  inherited;
end;

procedure TProgramChip.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if AOperation <> opRemove then
    Exit;
  if AComponent = FMenu then
    FMenu := nil;
  if AComponent = FUpdateAction then
    FUpdateAction := nil;
  for var I := 0 to High(FCommands) do
    if AComponent = FCommands[I] then
      FCommands[I] := nil;
end;

procedure TProgramChip.PlaceOn(ABar: TControl);
begin
  if ABar is TCaptionBar then
    TCaptionBar(ABar).AddSideControl(Self)
  else
    Parent := ABar;
  if FText = '' then
    ShowText((Application.Title + ' v' + OwnVersion).Trim)
  else
    Place;
end;

procedure TProgramChip.Place;
begin
  if Parent is TCaptionBar then
    TCaptionBar(Parent).SideControlChanged
  else if Parent is TTitleBar then
  begin
    var Bar := TTitleBar(Parent);
    { after the window's icon, over its caption }
    var Start := Bar.ComputedStyle('caption').Padding;
    { the bar shows the program's icon when it has one }
    if Bar.ShowIcon and (FindResource(HInstance, 'MAINICON', RT_GROUP_ICON) <> 0) then
      Start := Start + IconRoom;
    SetBounds(Start, (Bar.Height - Height) / 2, Width, Height);
  end;
end;

procedure TProgramChip.ShowText(const AText: string);
begin
  FText := AText;
  Caption := AText;
  var Measured := MeasureBegin(CurrentPPI);
  try
    Measured.SetFont(Font.Name, 9, False);
    Width := Measured.TextWidth(FText) + Sc(2 * ChipPadding + ChevronRoom);
  finally
    MeasureEnd;
  end;
  Place;
  Invalidate;
end;

procedure TProgramChip.SetNewVersion(const AValue: string);
begin
  FNewVersion := AValue;
  FPhase := 0;
  { without animations in Windows it only has the other colour }
  FTimer.Enabled := (AValue <> '') and not TAnimEngine.ReducedMotion;
  ShowHintText;
  Invalidate;
end;

procedure TProgramChip.ShowHintText;
begin
  Hint := if FNewVersion = '' then SRes(@SProgramChipMenu) else SRes(@SProgramChipNewVersion, [FNewVersion]);
end;

procedure TProgramChip.UpdateChanged(Sender: TObject);
begin
  NewVersion := UpdateVersion;
end;

procedure TProgramChip.SetMenu(AValue: TPopupMenu);
begin
  FMenu := AValue;
  if AValue <> nil then
    AValue.FreeNotification(Self);
end;

procedure TProgramChip.SetUpdateAction(AValue: TContainedAction);
begin
  FUpdateAction := AValue;
  if AValue = nil then
    Exit;
  AValue.FreeNotification(Self);
  { only its launcher can look for a new version: a build in the project's folder has none }
  AValue.Enabled := LauncherFile <> '';
  if not Assigned(AValue.OnExecute) then
    AValue.OnExecute := UpdateExecute;
end;

procedure TProgramChip.UpdateExecute(Sender: TObject);
begin
  AskForUpdate;
end;

procedure TProgramChip.ShowCommands(const AActions: array of TBasicAction);
begin
  SetLength(FCommands, Length(AActions));
  for var I := 0 to High(AActions) do
  begin
    FCommands[I] := AActions[I];
    if AActions[I] <> nil then
      AActions[I].FreeNotification(Self);
  end;
  if FOwnMenu = nil then
    FOwnMenu := TPopupMenu.Create(Self);
  FMenu := FOwnMenu;
end;

function CommandClick(AAction: TBasicAction): TMenuClickEvent;
begin
  Result := procedure(Sender: TObject)
    begin
      AAction.Execute;
    end;
end;

procedure TProgramChip.FillCommands;
begin
  FOwnMenu.Items.Clear;
  for var Command in FCommands do
    if Command = nil then
      FOwnMenu.AddItem('-')
    else if not (Command is TContainedAction) then
      FOwnMenu.AddItem(Command.Name, CommandClick(Command))
    else if TContainedAction(Command).Visible then
      FOwnMenu.AddItem(TContainedAction(Command).Caption, CommandClick(Command)).Enabled :=
        TContainedAction(Command).Enabled;
end;

procedure TProgramChip.OpenMenu;
begin
  if FMenu = nil then
    Exit;
  if FMenu = FOwnMenu then
    FillCommands;
  var Corner := ClientToScreen(Point(0, Round(Height)));
  FMenu.Popup(Corner.X, Corner.Y);
end;

procedure TProgramChip.Click;
begin
  inherited;
  OpenMenu;
end;

procedure TProgramChip.Watch(ACheck: Boolean);
begin
  TThread.ForceQueue(nil,
    procedure
    begin
      WatchForUpdate(ACheck);
    end);
end;

function TProgramChip.IsAt(AX, AY: Integer): Boolean;
begin
  if not Visible or (Parent = nil) then
    Exit(False);
  var Spot := ScreenToClient(Point(AX, AY));
  Result := (Spot.X >= 0) and (Spot.Y >= 0) and (Spot.X < Width) and (Spot.Y < Height);
end;

procedure TProgramChip.HookWindow;
begin
  var Form := GetParentForm(Self);
  var Window: HWND := if Form = nil then 0 else Form.Handle;
  if Window = FHooked then
    Exit;
  if FHooked <> 0 then
    RemoveWindowSubclass(FHooked, @ChipHitTest, UINT_PTR(Self));
  FHooked := Window;
  if Window <> 0 then
    SetWindowSubclass(Window, @ChipHitTest, UINT_PTR(Self), DWORD_PTR(Self));
end;

procedure TProgramChip.Blink(Sender: TObject);
begin
  FPhase := (FPhase + BlinkStep) mod BlinkTime;
  if IsWindowVisible(Handle) then
    Invalidate;
end;

{ only the ground blinks: the text stays readable }
procedure TProgramChip.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { it is painted only in a window that is there, and again in another one should the form make its window anew }
  HookWindow;
  D2D.Clear(ParentBgColor);
  var Area := ClientRect;
  var Ground := BlendColor(ParentBgColor, Theme('text'), if FHot then 0.15 else 0.08);
  if FNewVersion <> '' then
  begin
    var Wave := 0.5 + 0.5 * Cos(2 * Pi * FPhase / BlinkTime);
    Ground := BlendColor(Ground, Theme('status.success'), 0.1 + 0.4 * Wave);
  end;
  D2D.FillRoundRect(Area, Area.Height div 2, Ground);
  D2D.SetFont(Font.Name, 9, False);
  D2D.DrawTextRect(Rect(Sc(ChipPadding), 0, Area.Right, Area.Bottom), FText, taLeftJustify, Theme('text'), 1, 0, False);
  DrawDropChevronAt(D2D, Area.Right - Sc(ChipPadding + 3), Area.Height div 2, Theme('text.secondary'), CurrentPPI);
end;

procedure TProgramChip.CMMouseEnter(var Message: TMessage);
begin
  inherited;
  FHot := True;
  { the language may have changed since }
  ShowHintText;
  Invalidate;
end;

procedure TProgramChip.CMMouseLeave(var Message: TMessage);
begin
  inherited;
  FHot := False;
  Invalidate;
end;

end.
