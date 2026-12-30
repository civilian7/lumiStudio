/// <summary>
///   Shell service implementation: builds commands, menu, toolbar, sidebar, status bar, palette, settings, theme and
///   notifications over the parts of the shell form.
/// </summary>
/// <remarks>
///   <para>The shell form (<c>TShellForm</c>) creates <see cref="TShellServiceHost"/> and registers the root at the end
///   of <c>BuildFrame</c>, and in the destructor unregisters <b>after</b> undoing all contributions.</para>
///   <para>All methods that put something in return <c>IContribution</c>, and the token carries the add-on context
///   (<c>TAddOnScope</c>) of that time. Undoing removes the inserted UI <b>without a trace</b>: menu items and
///   separators, toolbar buttons, bands, panes (closed in the dock, view freed and <c>view.panel.*</c> command
///   deleted), status panels, palette items.</para>
///   <para>Warning: the services see the parts (menu bar, workbench …) by raw pointers. The shell form withdraws the
///   services before the parts (<see cref="TShellServiceHost.Shutdown"/>), so an add-on calling with a leftover
///   reference afterwards does nothing.</para>
///   <para>Warning: an add-on does not hold a service reference longer than the shell form: after the shell is
///   withdrawn, a service loses its context (parts, contribution list). A notification subscriber releases the
///   reference when it receives <c>Destroyed</c>.</para>
///   <para>Warning: main thread only.</para>
/// </remarks>
unit AppShell.Host.Services;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.Generics.Collections,
  Vcl.WinControls,
  System.Value,
  Vcl.Commands,
  Vcl.CommandManager,
  Vcl.Forms,
  Vcl.Bar,
  Vcl.BarContainer,
  Vcl.StatusBar,
  Vcl.Workbench,
  Vcl.CommandView,
  Vcl.WinXCtrls,
  Vcl.InfoBar,
  Vcl.Themes,
  AppShell.Intf,
  AppShell.Api,
  AppShell.Api.Contrib,
  AppShell.Api.Services,
  AppShell.Api.Vcl,
  AppShell.Host.Rail;
{$ENDREGION}

type
  /// <summary>Standard status panels.</summary>
  TShellStandardPanel = (
    /// <summary><c>shell.message</c>: texts and command hints (stretches).</summary>
    sspMessage,
    /// <summary><c>shell.user</c>: logged-in user and role.</summary>
    sspUser,
    /// <summary><c>shell.server</c>: connection and offline.</summary>
    sspServer,
    /// <summary><c>shell.progress</c>: progress of downloads and asynchronous commands.</summary>
    sspProgress,
    /// <summary><c>shell.zoom</c>: app zoom.</summary>
    sspZoom
  );

  /// <summary>Set of standard status panels.</summary>
  TShellStandardPanels = set of TShellStandardPanel;

  /// <summary>
  ///   Shell parts and contribution list that the service implementations share. The shell form creates and fills it.
  /// </summary>
  TShellHostContext = class
  private
    FAlive: Boolean;
    FBars: TBarContainer;
    FBuilding: Boolean;
    FContributions: TContributionList;
    FForm: TFramelessForm;
    FMenuBar: TMenuBar;
    FPanelHooks: TDictionary<TWorkbenchPanel, TWorkbenchShownEvent>;
    FRails: array[TWorkbenchArea] of TShellRail;
    FStatusBar: TStatusBar;
    FWorkbench: TWorkbench;
    FWorkspace: TWinControl;

    FOnPanelShown: TWorkbenchShownEvent;
    FOnPanelsChanged: TProc;
    function  GetRail(AArea: TWorkbenchArea): TShellRail;
    procedure PanelShownChanged(ASender: TWorkbenchPanel; AShown: Boolean);
    procedure SetRail(AArea: TWorkbenchArea; AValue: TShellRail);
  public
    /// <summary>Creates the context. Parts are filled in after creation.</summary>
    constructor Create(AForm: TFramelessForm);
    destructor Destroy; override;

    /// <summary>Form-scope command manager.</summary>
    function  Commands: TCommandManager;
    /// <summary>Finds a command: form scope first, then global.</summary>
    function  FindCommand(const AId: string): TCommand;
    /// <summary>Runs a command. False if it does not exist or is disabled.</summary>
    function  ExecuteCommand(const AId: string; const AParams: IValue): Boolean;
    /// <summary>Connects so that the shell receives the visibility notification of a pane (the handler attached before is
/// still chained).</summary>
    procedure HookPanel(APanel: TWorkbenchPanel);
    /// <summary>Undoes <see cref="HookPanel"/>.</summary>
    procedure UnhookPanel(APanel: TWorkbenchPanel);
    /// <summary>Restores the notifications of all panes (when withdrawing the shell).</summary>
    procedure UnhookAll;
    /// <summary>
    ///   Removes one pane: restores the shell notification and removes the pane, dock panel and
    ///   <c>view.panel.&lt;ID&gt;</c> command from the workbench (<c>TWorkbench.RemovePanel</c>). The view on the pane
    ///   is freed with it. It can be added again with the same ID.
    /// </summary>
    procedure RemovePanel(const AId: string);
    /// <summary>A pane was added or removed: the shell relays the layout and redraws the strips.</summary>
    procedure PanelsChanged;

    /// <summary>Whether it is alive. False after the shell withdraws it: the services do nothing.</summary>
    property Alive: Boolean read FAlive write FAlive;
    /// <summary>Bar band container.</summary>
    property Bars: TBarContainer read FBars write FBars;
    /// <summary>Whether the shell is being built: meanwhile the layout is not redone when panes are added (once at the end
/// of building).</summary>
    property Building: Boolean read FBuilding write FBuilding;
    /// <summary>All contribution tokens.</summary>
    property Contributions: TContributionList read FContributions;
    /// <summary>Shell form.</summary>
    property Form: TFramelessForm read FForm;
    /// <summary>Menu bar.</summary>
    property MenuBar: TMenuBar read FMenuBar write FMenuBar;
    /// <summary>The strip of an area. nil if none.</summary>
    property Rails[AArea: TWorkbenchArea]: TShellRail read GetRail write SetRail;
    /// <summary>Status bar.</summary>
    property StatusBar: TStatusBar read FStatusBar write FStatusBar;
    /// <summary>Workbench.</summary>
    property Workbench: TWorkbench read FWorkbench write FWorkbench;
    /// <summary>Workspace place (info bars are put on it).</summary>
    property Workspace: TWinControl read FWorkspace write FWorkspace;
    /// <summary>The visibility of a pane changed (the sidebar service creates views late).</summary>
    property OnPanelShown: TWorkbenchShownEvent read FOnPanelShown write FOnPanelShown;
    /// <summary>A pane was added or removed.</summary>
    property OnPanelsChanged: TProc read FOnPanelsChanged write FOnPanelsChanged;
  end;

  /// <summary>Command service: on the shell-form-scope <c>TCommandManager</c>.</summary>
  TShellCommandService = class(TInterfacedObject, ICommandServices)
  private type
    TEntry = record
      Token: Integer;
      Def: TCommandDef;
      Handler: ICommandHandler;
    end;
  private
    FCtx: TShellHostContext;
    FHooked: TCommandManager;
    FNextToken: Integer;
    FNotifiers: TNotifierList<ICommandNotifier>;
    FPrevAfter: TCommandUpdateProc;
    FPrevBefore: TCommandUpdateProc;
    FStacks: TObjectDictionary<string, TList<TEntry>>;
    procedure ApplyTop(ACommand: TCommand; const ATop: TEntry);
    procedure Run(const AKey: string; const AParams: IValue);
    procedure RemoveEntry(const AKey: string; AToken: Integer);
    function  TryTop(const AKey: string; out AEntry: TEntry): Boolean;
  public
    constructor Create(ACtx: TShellHostContext);
    destructor Destroy; override;
    /// <summary>Restores the manager hooks and tells subscribers it is going away.</summary>
    procedure Shutdown;

    function  Add(const ADef: TCommandDef; const AHandler: ICommandHandler): IContribution;
    function  Execute(const ACommandId: string; const AParams: IValue = nil): Boolean;
    function  Find(const ACommandId: string; out ADef: TCommandDef): Boolean;
    function  Ids: TArray<string>;
    function  AddNotifier(const ANotifier: ICommandNotifier): Integer;
    procedure RemoveNotifier(AIndex: Integer);
  end;

  /// <summary>Menu service: inserts after the slot the app placed in the menu bar (an item named <c>plugin-slot</c> or
/// ending with <c>-plugin-slot</c>).</summary>
  TShellMenuService = class(TInterfacedObject, IMenuServices)
  private type
    TEntry = record
      Token: Integer;
      Seq: Integer;
      Item: TMenuContribution;
    end;
    TSlot = class
    public
      Entries: TList<TEntry>;
      Created: TList<TMenuItem>;
      constructor Create;
      destructor Destroy; override;
    end;
  private
    FCtx: TShellHostContext;
    FNextToken: Integer;
    FSlots: TObjectDictionary<string, TSlot>;
    procedure Collect(AItems: TMenuItems; const APrefix: string; AList: TList<string>);
    function  FindSlot(const APath: string): TMenuItem;
    procedure RebuildSlot(const AKey: string);
    procedure RemoveEntry(const AKey: string; AToken: Integer);
    procedure SetupItem(AItem: TMenuItem; const ADef: TMenuContribution);
  public
    constructor Create(ACtx: TShellHostContext);
    destructor Destroy; override;
    /// <summary>Whether the name is a slot mark.</summary>
    class function IsSlotName(const AName: string): Boolean; static;

    function  AddItem(const ASlot: string; const AItem: TMenuContribution): IContribution;
    function  Slots: TArray<string>;
    procedure Rebuild;
  end;

  /// <summary>Toolbar service: bands and command buttons of <c>TBarContainer</c>.</summary>
  TShellToolbarService = class(TInterfacedObject, IToolbarServices)
  private type
    TButton = record
      Token: Integer;
      Order: Integer;
      Seq: Integer;
      Item: TToolItem;
    end;
    TBand = class
    public
      Bar: TToolBar;
      Buttons: TList<TButton>;
      Created: Boolean;
      Refs: Integer;
      constructor Create;
      destructor Destroy; override;
    end;
  private
    FBands: TObjectDictionary<string, TBand>;
    FCtx: TShellHostContext;
    FNextToken: Integer;
    function  FindBand(const AId: string): TBand;
    procedure Reorder(ABand: TBand);
    procedure ReleaseBand(const AKey: string);
    procedure RemoveButton(const AKey: string; AToken: Integer);
    function  UniqueBarName(const AId: string): string;
  public
    constructor Create(ACtx: TShellHostContext);
    destructor Destroy; override;

    function  AddBand(const ABandId, ACaption: string): IContribution;
    function  AddButton(const ABandId, ACommandId: string; AOrder: Integer = 0;
      AShowText: Boolean = False): IContribution;
    function  Bands: TArray<string>;
  end;

  /// <summary>Sidebar service: panes are workbench panes, icons are the strip. A view is created when the pane is first
/// shown.</summary>
  TShellSidebarService = class(TInterfacedObject, ISidebarServices)
  private
    FCreated: TList<string>;
    FCtx: TShellHostContext;
    FFactories: TDictionary<string, IViewFactory>;
    procedure CreateView(APanel: TWorkbenchPanel);
    procedure PanelShown(ASender: TWorkbenchPanel; AShown: Boolean);
  public
    constructor Create(ACtx: TShellHostContext);
    destructor Destroy; override;

    function  AddPage(const APage: TPageDef; const AFactory: IViewFactory): IContribution;
    procedure Show(const APageId: string);
    procedure Hide(const APageId: string);
    procedure TogglePage(const APageId: string);
    function  IsVisible(const APageId: string): Boolean;
    function  Pages: TArray<string>;
  end;

  /// <summary>Status bar service: standard panels (<c>shell.*</c>) and add-on panels.</summary>
  TShellStatusService = class(TInterfacedObject, IStatusServices)
  private
    FCtx: TShellHostContext;
    function  FindPanel(const APanelId: string): TStatusPanel;
    function  MessagePanel: TStatusPanel;
    procedure Relayout(const APanelId: string; AVisible: Boolean);
    procedure RemoveOwnPanel(const APanelId: string);
  public
    constructor Create(ACtx: TShellHostContext);
    /// <summary>Sets up the standard panels (leaves them if they exist). Called while the shell is being built.</summary>
    procedure EnsureStandard(APanels: TShellStandardPanels);

    function  AddPanel(const APanelId: string; AAlignment: TAlignment; AWidth: Integer;
      AMinWidth: Integer = 0): IContribution;
    procedure SetText(const APanelId, AText: string);
    procedure SetProgress(const APanelId: string; APosition, AMax: Integer);
    function  Panels: TArray<string>;
  end;

  /// <summary>
  ///   Palette service: caption bar search box + one <c>TCommandView</c> carrying both shell commands and provider
  ///   items.
  /// </summary>
  /// <remarks>
  ///   Warning: <c>TCommandView</c> reads only one command manager. So proxy commands are made in a palette-only
  ///   manager: for a shell command a proxy that runs by name, for a provider item a proxy that calls <c>Invoke</c>.
  ///   Proxies are rebuilt on opening and whenever the text changes (provider results depend on the search term).
  /// </remarks>
  TShellPaletteService = class(TInterfacedObject, IPaletteServices)
  private type
    TProvider = record
      Token: Integer;
      Provider: IPaletteProvider;
    end;
  private
    FBoxes: TObjectDictionary<TSearchBox, TCommandView>;
    FCtx: TShellHostContext;
    FManager: TCommandManager;
    FMenuMode: Boolean;
    FNextToken: Integer;
    FProviders: TList<TProvider>;
    FView: TCommandView;
    procedure AddCommandProxy(ACommand: TCommand);
    procedure AddMenuProxies(AItems: TMenuItems; const APath: string);
    procedure HookBox(ABox: TSearchBox);
    procedure AddItemProxy(const AName: string; const AProvider: IPaletteProvider; const ACategory: string;
      const AItem: TPaletteItem);
    function  NewView: TCommandView;
    procedure RemoveProvider(AToken: Integer);
  public
    constructor Create(ACtx: TShellHostContext);
    destructor Destroy; override;
    /// <summary>Attaches the palette to the caption bar search box (once, while the shell is being built).</summary>
    /// <param name="APlaceholder">Hint text of the search box.</param>
    procedure Attach(const APlaceholder: string);
    /// <summary>Detaches from the search box and frees the view (when withdrawing the shell, before the search
/// box).</summary>
    procedure Detach;
    /// <summary>Rebuilds the proxy commands.</summary>
    /// <param name="AQuery">Search term to pass to providers.</param>
    procedure Refresh(const AQuery: string);
    /// <summary>
    ///   Attaches the same palette to the search box of another window (a floating workspace window) too: it sees the
    ///   same proxy commands.
    /// </summary>
    /// <param name="ABox">Search box to attach to.</param>
    /// <param name="APlaceholder">Hint text.</param>
    procedure AttachBox(ABox: TSearchBox; const APlaceholder: string);
    /// <summary>Undoes <see cref="AttachBox"/> (before freeing that window).</summary>
    procedure DetachBox(ABox: TSearchBox);
    /// <summary>
    ///   Opens the palette from that search box. If <paramref name="AMenuMode"/>, only the items of the main menu bar
    ///   are carried (the way to use the menu with Alt or F10 in a floating window without a menu bar). If nil, the
    ///   main search box.
    /// </summary>
    procedure ShowIn(ABox: TSearchBox; const AQuery: string; AMenuMode: Boolean);
    /// <summary>Whether it is now open in menu mode.</summary>
    property MenuMode: Boolean read FMenuMode;
    /// <summary>Palette-only manager (for tests).</summary>
    property Manager: TCommandManager read FManager;
    /// <summary>Command view attached to the caption bar search box (for tests). nil if the palette is off.</summary>
    property View: TCommandView read FView;

    function  AddProvider(const AProvider: IPaletteProvider): IContribution;
    procedure Show(const AQuery: string = '');
  end;

  /// <summary>Settings service: the add-on section <c>addon.&lt;id&gt;</c> on top of <c>Settings</c>.</summary>
  TShellSettingsService = class(TInterfacedObject, ISettingsServices)
  public
    function  SectionFor(const AAddOnId: string): string;
    function  ReadString(const ASection, AKey: string; const ADefault: string = ''): string;
    procedure WriteString(const ASection, AKey, AValue: string);
    function  ReadInteger(const ASection, AKey: string; ADefault: Integer = 0): Integer;
    procedure WriteInteger(const ASection, AKey: string; AValue: Integer);
    function  ReadBool(const ASection, AKey: string; ADefault: Boolean = False): Boolean;
    procedure WriteBool(const ASection, AKey: string; AValue: Boolean);
  end;

  /// <summary>Theme service: name, color tokens and change notification.</summary>
  TShellThemeService = class(TInterfacedObject, IThemeServices)
  private
    FNotifiers: TNotifierList<IThemeNotifier>;
    FObserver: IThemeObserver;
    FObserverImpl: TObject;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>Releases the theme observation and tells subscribers it is going away.</summary>
    procedure Shutdown;
    /// <summary>Notifies subscribers (called by the theme observer).</summary>
    procedure NotifyChanged;

    function  ThemeName: string;
    function  IsDark: Boolean;
    function  Color(const AToken: string; ADefault: TColor): TColor;
    function  AddNotifier(const ANotifier: IThemeNotifier): Integer;
    procedure RemoveNotifier(AIndex: Integer);
  end;

  /// <summary>Notification service: toasts are <c>TToast</c>, info bars are <c>TInfoBar</c> above the
/// workspace.</summary>
  TShellNotificationService = class(TInterfacedObject, INotificationServices)
  private
    FActions: TDictionary<TInfoBar, string>;
    FCtx: TShellHostContext;
    procedure InfoBarAction(ASender: TObject);
    procedure InfoBarClose(ASender: TObject);
  public
    constructor Create(ACtx: TShellHostContext);
    destructor Destroy; override;

    procedure Toast(const AText: string; AKind: TNotifyKind = nkInfo; ATimeoutMs: Integer = 0);
    function  InfoBar(AScreenInstance: Integer; const AText: string; AKind: TNotifyKind;
      const AActionCaption: string = ''; const AActionCommand: string = ''): IContribution;
  end;

  /// <summary>
  ///   Set of shell services: creates the implementations, puts them into the root table (<c>TShellServiceTable</c>) to
  ///   register, and keeps the order when withdrawing.
  /// </summary>
  TShellServiceHost = class
  private
    FCommandImpl: TShellCommandService;
    FCommands: ICommandServices;
    FCtx: TShellHostContext;
    FMenus: IMenuServices;
    FNotifications: INotificationServices;
    FPaletteImpl: TShellPaletteService;
    FPalette: IPaletteServices;
    FRegistered: Boolean;
    FRoot: IShellServices;
    FSettings: ISettingsServices;
    FSidebar: ISidebarServices;
    FStatusImpl: TShellStatusService;
    FStatus: IStatusServices;
    FTable: TShellServiceTable;
    FThemeImpl: TShellThemeService;
    FTheme: IThemeServices;
    FToolbars: IToolbarServices;
  public
    /// <summary>Creates the services and puts them into the table. Registration is done by
/// <see cref="Register"/>.</summary>
    /// <param name="ACtx">Shell context.</param>
    /// <param name="AHostVersion">Version string of the host app.</param>
    constructor Create(ACtx: TShellHostContext; const AHostVersion: string);
    destructor Destroy; override;

    /// <summary>Registers the root with the process.</summary>
    procedure Register;
    /// <summary>
    ///   Withdraws: undoes all contributions, unregisters the root, tells subscribers it is going away and empties the
    ///   table. May be called twice.
    /// </summary>
    procedure Shutdown;

    /// <summary>Command service.</summary>
    property Commands: ICommandServices read FCommands;
    /// <summary>Menu service.</summary>
    property Menus: IMenuServices read FMenus;
    /// <summary>Notification service.</summary>
    property Notifications: INotificationServices read FNotifications;
    /// <summary>Palette service implementation (the shell attaches and detaches it).</summary>
    property PaletteImpl: TShellPaletteService read FPaletteImpl;
    /// <summary>Root of the shell services.</summary>
    property Root: IShellServices read FRoot;
    /// <summary>Sidebar service.</summary>
    property Sidebar: ISidebarServices read FSidebar;
    /// <summary>Status bar service implementation (the shell sets up the standard panels).</summary>
    property StatusImpl: TShellStatusService read FStatusImpl;
    /// <summary>Root table (for tests).</summary>
    property Table: TShellServiceTable read FTable;
    /// <summary>Toolbar service.</summary>
    property Toolbars: IToolbarServices read FToolbars;
  end;

resourcestring
  SShellServicesText1 = '셸 메뉴: 슬롯 「%s」가 없어 항목을 넣지 않았습니다';
  SShellServicesText2 = '셸 명령: 「%s」는 앱이 이미 가진 명령이라 덮지 않았습니다';
  SShellServicesText3 = '셸 툴바: 밴드 「%s」가 없어 버튼을 넣지 않았습니다';
  SShellServicesText4 = '셸 사이드바: 패널 「%s」가 이미 있어 넣지 않았습니다';
  SShellServicesText5 = '셸 상태바: 패널 「%s」가 이미 있어 넣지 않았습니다';
  SShellServicesText6 = '셸 명령 처리기가 예외를 냈습니다 (%s: %s)';
  SShellServicesText7 = '셸 명령: ID 가 비어 있습니다';
  SShellServicesText8 = '셸 사이드바: 「%s」 패널의 뷰를 만들지 못했습니다 (%s: %s)';

implementation

{$REGION 'uses'}
uses
  Winapi.Windows,
  System.Math,
  System.StrUtils,
  System.Generics.Defaults,
  Vcl.Menus,
  Vcl.Toast,
  System.Settings,
  System.Lang,
  System.Log,
  Vcl.ControlEvents;
{$ENDREGION}

const
  LOG_TAG = 'SHELL';
  PALETTE_PREFIX = 'palette:';
  MENU_PREFIX = 'palette.menu:';
  PALETTE_MAX = 50;
  { 팔레트 검색 상자 — 첫 글자는 바로, 그 뒤는 입력이 이만큼 멈춘 뒤 한 번. 큰 메뉴(1만 항목)의 한 번 검색이 수십 ms 라
    글자마다 돌리면 타이핑이 밀린다. 상자 기본값(200)보다 짧게 둔다. }
  PALETTE_CHANGE_DELAY = 120;
  SLOT_NAME = 'plugin-slot';

type
  { 테마 관찰자 — 서비스가 TInterfacedObject 라 관찰자로 바로 넣으면 등록부가 서비스 수명을 붙든다. }
  TShellThemeObserver = class(TInterfacedObject, IThemeObserver)
  private
    FService: TShellThemeService;
  public
    constructor Create(AService: TShellThemeService);
    procedure Detach;
    procedure ThemeChanged;
  end;

function NoOp: IContribution;
begin
  Result := TContribution.Create(nil);
end;

function ToArea(AArea: TPageArea): TWorkbenchArea;
begin
  case AArea of
    TPageArea.spaRight:
      begin
        Result := waRight;
      end;
    TPageArea.spaBottom:
      begin
        Result := waBottom;
      end;
  else
    Result := waLeft;
  end;
end;

{$REGION 'TShellHostContext'}
constructor TShellHostContext.Create(AForm: TFramelessForm);
begin
  inherited Create;
  FForm := AForm;
  FAlive := True;
  FContributions := TContributionList.Create;
  // 셸 밖의 서비스(업무 셸이 꽂는 것)가 확장의 기여를 이 목록에 넣게 한다 — 확장을 내릴 때 함께 걷힌다.
  TContributionList.Default := FContributions;
  FPanelHooks := TDictionary<TWorkbenchPanel, TWorkbenchShownEvent>.Create;
end;

destructor TShellHostContext.Destroy;
begin
  // 주의: 목록의 소멸자가 남은 표식을 되돌린다 — 셸은 그 전에 RevokeAll 을 불러 부분이 살아 있을 때 걷는다.
  if TContributionList.Default = FContributions then
  begin
    TContributionList.Default := nil;
  end;

  FContributions.Free;
  FPanelHooks.Free;
  inherited;
end;

function TShellHostContext.GetRail(AArea: TWorkbenchArea): TShellRail;
begin
  Result := FRails[AArea];
end;

procedure TShellHostContext.SetRail(AArea: TWorkbenchArea; AValue: TShellRail);
begin
  FRails[AArea] := AValue;
end;

function TShellHostContext.Commands: TCommandManager;
begin
  Result := nil;
  if Assigned(FForm) then
  begin
    Result := FForm.CommandScope;
  end;

  if not Assigned(Result) then
  begin
    Result := TCommandManager.Instance;
  end;
end;

function TShellHostContext.FindCommand(const AId: string): TCommand;
begin
  Result := Commands.Get(AId);
  if not Assigned(Result) and (Commands <> TCommandManager.Instance) then
  begin
    Result := TCommandManager.Instance.Get(AId);
  end;
end;

function TShellHostContext.ExecuteCommand(const AId: string; const AParams: IValue): Boolean;
begin
  Result := False;
  if not FAlive then
  begin
    Exit;
  end;

  var LCmd := FindCommand(AId);
  if not Assigned(LCmd) then
  begin
    Exit;
  end;

  LCmd.DoUpdate;
  if not LCmd.Enabled or not LCmd.Visible then
  begin
    Exit;
  end;

  LCmd.Execute(AParams);
  Result := True;
end;

procedure TShellHostContext.HookPanel(APanel: TWorkbenchPanel);
begin
  if not Assigned(APanel) or FPanelHooks.ContainsKey(APanel) then
  begin
    Exit;
  end;

  FPanelHooks.Add(APanel, APanel.OnShownChanged);
  APanel.OnShownChanged := PanelShownChanged;
end;

procedure TShellHostContext.UnhookPanel(APanel: TWorkbenchPanel);
var
  LPrev: TWorkbenchShownEvent;
begin
  if not FPanelHooks.TryGetValue(APanel, LPrev) then
  begin
    Exit;
  end;

  FPanelHooks.Remove(APanel);
  APanel.OnShownChanged := LPrev;
end;

procedure TShellHostContext.UnhookAll;
begin
  for var LPair in FPanelHooks.ToArray do
  begin
    LPair.Key.OnShownChanged := LPair.Value;
  end;

  FPanelHooks.Clear;
end;

procedure TShellHostContext.PanelShownChanged(ASender: TWorkbenchPanel; AShown: Boolean);
var
  LPrev: TWorkbenchShownEvent;
begin
  if FPanelHooks.TryGetValue(ASender, LPrev) and Assigned(LPrev) then
  begin
    LPrev(ASender, AShown);
  end;

  if Assigned(FOnPanelShown) then
  begin
    FOnPanelShown(ASender, AShown);
  end;

  for var LRail in FRails do
  begin
    if Assigned(LRail) then
    begin
      LRail.Invalidate;
    end;
  end;
end;

procedure TShellHostContext.RemovePanel(const AId: string);
begin
  if not Assigned(FWorkbench) then
  begin
    Exit;
  end;

  var LPanel := FWorkbench.FindPanel(AId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  UnhookPanel(LPanel);
  FWorkbench.RemovePanel(AId);
end;

procedure TShellHostContext.PanelsChanged;
begin
  if FBuilding or not FAlive then
  begin
    Exit;
  end;

  if Assigned(FOnPanelsChanged) then
  begin
    FOnPanelsChanged();
  end;
end;
{$ENDREGION}

{$REGION 'TShellCommandService'}
constructor TShellCommandService.Create(ACtx: TShellHostContext);
begin
  inherited Create;
  FCtx := ACtx;
  FNotifiers := TNotifierList<ICommandNotifier>.Create;
  FStacks := TObjectDictionary<string, TList<TEntry>>.Create([doOwnsValues]);

  // 메뉴·툴바·단축키로 실행된 것까지 알리려면 관리자의 실행 훅에 얹는다. 앞에 걸린 것은 이어 부른다.
  FHooked := FCtx.Commands;
  FPrevBefore := FHooked.OnBeforeExecute;
  FPrevAfter := FHooked.OnAfterExecute;
  var LPrevBefore := FPrevBefore;
  var LPrevAfter := FPrevAfter;
  var LNotifiers := FNotifiers;
  FHooked.OnBeforeExecute :=
    procedure(ACmd: TCommand)
    begin
      if Assigned(LPrevBefore) then
      begin
        LPrevBefore(ACmd);
      end;

      var LName := ACmd.Name;
      LNotifiers.Notify(
        procedure(const ANotifier: ICommandNotifier)
        begin
          ANotifier.BeforeExecute(LName);
        end);
    end;
  FHooked.OnAfterExecute :=
    procedure(ACmd: TCommand)
    begin
      if Assigned(LPrevAfter) then
      begin
        LPrevAfter(ACmd);
      end;

      var LName := ACmd.Name;
      LNotifiers.Notify(
        procedure(const ANotifier: ICommandNotifier)
        begin
          ANotifier.AfterExecute(LName);
        end);
    end;
end;

destructor TShellCommandService.Destroy;
begin
  Shutdown;
  FStacks.Free;
  FNotifiers.Free;
  inherited;
end;

procedure TShellCommandService.Shutdown;
begin
  if Assigned(FHooked) then
  begin
    FHooked.OnBeforeExecute := FPrevBefore;
    FHooked.OnAfterExecute := FPrevAfter;
    FHooked := nil;
    FNotifiers.DestroyAll;
  end;
end;

function TShellCommandService.TryTop(const AKey: string; out AEntry: TEntry): Boolean;
var
  LStack: TList<TEntry>;
begin
  Result := FStacks.TryGetValue(AKey, LStack) and (LStack.Count > 0);
  if Result then
  begin
    AEntry := LStack.Last;
  end;
end;

procedure TShellCommandService.ApplyTop(ACommand: TCommand; const ATop: TEntry);
begin
  if ATop.Def.Caption <> '' then
  begin
    ACommand.Caption := ATop.Def.Caption;
  end;

  ACommand.IconName := ATop.Def.Icon;
  ACommand.Category := ATop.Def.Category;
  ACommand.Hint := ATop.Def.Hint;
end;

procedure TShellCommandService.Run(const AKey: string; const AParams: IValue);
var
  LTop: TEntry;
begin
  if not FCtx.Alive or not TryTop(AKey, LTop) or not Assigned(LTop.Handler) then
  begin
    Exit;
  end;

  LTop.Handler.Execute(LTop.Def.Id, AParams);
end;

function TShellCommandService.Add(const ADef: TCommandDef; const AHandler: ICommandHandler): IContribution;
var
  LEntry: TEntry;
  LStack: TList<TEntry>;
begin
  if Trim(ADef.Id) = '' then
  begin
    raise EArgumentException.Create(SRes(@SShellServicesText7));
  end;

  if not FCtx.Alive then
  begin
    Exit(NoOp);
  end;

  var LKey := AnsiLowerCase(ADef.Id);
  var LManager := FCtx.Commands;
  if not FStacks.TryGetValue(LKey, LStack) then
  begin
    // 주의: 앱이 가진 명령은 덮지 않는다 — 앱 명령의 처리기를 갈아 끼우면 되돌릴 때 원래 것을 되살릴 길이 없다.
    if Assigned(LManager.Get(ADef.Id)) then
    begin
      TLog.Instance.Warn(SRes(@SShellServicesText2, [ADef.Id]), LOG_TAG);
      Exit(NoOp);
    end;

    LStack := TList<TEntry>.Create;
    FStacks.Add(LKey, LStack);

    var LCmd := LManager.Add(ADef.Id, ADef.Shortcut, ADef.Icon, nil, True);
    var LSelf := Self;
    // 팔레트(TCommandView)는 OnExecute 가 있는 명령만 싣는다 — 둘 다 건다. 실행은 OnExecuteParam 하나만 돈다.
    LCmd.OnExecuteParam :=
      procedure(AParams: IValue)
      begin
        LSelf.Run(LKey, AParams);
      end;
    LCmd.OnExecute :=
      procedure
      begin
        LSelf.Run(LKey, nil);
      end;
    LCmd.EnabledPredicate :=
      function: Boolean
      var
        LTop: TEntry;
      begin
        Result := False;
        if not LSelf.TryTop(LKey, LTop) or not Assigned(LTop.Handler) then
        begin
          Exit;
        end;

        try
          Result := LTop.Handler.IsEnabled(LTop.Def.Id);
        except
          on E: Exception do
          begin
            TLog.Instance.Error(SRes(@SShellServicesText6, [E.ClassName, E.Message]), LOG_TAG);
          end;
        end;
      end;
    LCmd.OnUpdate :=
      procedure(ACmd: TCommand)
      var
        LTop: TEntry;
      begin
        if not LSelf.TryTop(LKey, LTop) or not Assigned(LTop.Handler) then
        begin
          Exit;
        end;

        try
          ACmd.Checked := LTop.Handler.IsChecked(LTop.Def.Id);
        except
          on E: Exception do
          begin
            TLog.Instance.Error(SRes(@SShellServicesText6, [E.ClassName, E.Message]), LOG_TAG);
          end;
        end;
      end;
  end;

  Inc(FNextToken);
  LEntry.Token := FNextToken;
  LEntry.Def := ADef;
  LEntry.Handler := AHandler;
  LStack.Add(LEntry);

  var LCommand := LManager.Get(ADef.Id);
  if Assigned(LCommand) then
  begin
    ApplyTop(LCommand, LEntry);
  end;

  var LId := ADef.Id;
  FNotifiers.Notify(
    procedure(const ANotifier: ICommandNotifier)
    begin
      ANotifier.CommandAdded(LId);
    end);

  var LToken := LEntry.Token;
  var LSelf := Self;
  Result := FCtx.Contributions.Add(TContribution.Create(
    procedure
    begin
      LSelf.RemoveEntry(LKey, LToken);
    end));
end;

procedure TShellCommandService.RemoveEntry(const AKey: string; AToken: Integer);
var
  LStack: TList<TEntry>;
begin
  if not FStacks.TryGetValue(AKey, LStack) then
  begin
    Exit;
  end;

  var LId := '';
  for var I := LStack.Count - 1 downto 0 do
  begin
    if LStack[I].Token = AToken then
    begin
      LId := LStack[I].Def.Id;
      LStack.Delete(I);
      Break;
    end;
  end;

  if LId = '' then
  begin
    Exit;
  end;

  if LStack.Count = 0 then
  begin
    FStacks.Remove(AKey);
    if FCtx.Alive then
    begin
      FCtx.Commands.Remove(LId);
    end;
  end
  else
  if FCtx.Alive then
  begin
    var LCommand := FCtx.Commands.Get(LId);
    if Assigned(LCommand) then
    begin
      ApplyTop(LCommand, LStack.Last);
    end;
  end;

  FNotifiers.Notify(
    procedure(const ANotifier: ICommandNotifier)
    begin
      ANotifier.CommandRemoved(LId);
    end);
end;

function TShellCommandService.Execute(const ACommandId: string; const AParams: IValue): Boolean;
begin
  Result := FCtx.ExecuteCommand(ACommandId, AParams);
end;

function TShellCommandService.Find(const ACommandId: string; out ADef: TCommandDef): Boolean;
begin
  ADef := Default(TCommandDef);
  var LCmd: TCommand := nil;
  if FCtx.Alive then
  begin
    LCmd := FCtx.FindCommand(ACommandId);
  end;

  Result := Assigned(LCmd);
  if not Result then
  begin
    Exit;
  end;

  ADef.Id := LCmd.Name;
  ADef.Caption := LCmd.Caption;
  ADef.Icon := LCmd.IconName;
  ADef.Shortcut := LCmd.Shortcut;
  ADef.Category := LCmd.Category;
  ADef.Hint := LCmd.Hint;
end;

function TShellCommandService.Ids: TArray<string>;
begin
  Result := nil;
  if FCtx.Alive then
  begin
    Result := FCtx.Commands.Names;
  end;
end;

function TShellCommandService.AddNotifier(const ANotifier: ICommandNotifier): Integer;
begin
  Result := FNotifiers.Add(ANotifier);
end;

procedure TShellCommandService.RemoveNotifier(AIndex: Integer);
begin
  FNotifiers.Remove(AIndex);
end;
{$ENDREGION}

{$REGION 'TShellMenuService'}
constructor TShellMenuService.TSlot.Create;
begin
  inherited Create;
  Entries := TList<TEntry>.Create;
  Created := TList<TMenuItem>.Create;
end;

destructor TShellMenuService.TSlot.Destroy;
begin
  Created.Free;
  Entries.Free;
  inherited;
end;

constructor TShellMenuService.Create(ACtx: TShellHostContext);
begin
  inherited Create;
  FCtx := ACtx;
  FSlots := TObjectDictionary<string, TSlot>.Create([doOwnsValues]);
end;

destructor TShellMenuService.Destroy;
begin
  FSlots.Free;
  inherited;
end;

class function TShellMenuService.IsSlotName(const AName: string): Boolean;
begin
  Result := SameText(AName, SLOT_NAME) or EndsText('-' + SLOT_NAME, AName);
end;

procedure TShellMenuService.Collect(AItems: TMenuItems; const APrefix: string; AList: TList<string>);
begin
  for var LItem in AItems do
  begin
    var LPath := LItem.Name;
    if APrefix <> '' then
    begin
      LPath := APrefix + '/' + LItem.Name;
    end;

    if (LItem.Name <> '') and IsSlotName(LItem.Name) then
    begin
      AList.Add(LPath);
    end;

    if LItem.Items.Count > 0 then
    begin
      Collect(LItem.Items, LPath, AList);
    end;
  end;
end;

function TShellMenuService.Slots: TArray<string>;
begin
  Result := nil;
  if not FCtx.Alive or not Assigned(FCtx.MenuBar) then
  begin
    Exit;
  end;

  var LList := TList<string>.Create;
  try
    Collect(FCtx.MenuBar.Items, '', LList);
    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

function TShellMenuService.FindSlot(const APath: string): TMenuItem;
begin
  Result := nil;
  if not Assigned(FCtx.MenuBar) then
  begin
    Exit;
  end;

  var LParts := APath.Split(['/']);
  if Length(LParts) = 0 then
  begin
    Exit;
  end;

  var LItems := FCtx.MenuBar.Items;
  for var I := 0 to High(LParts) do
  begin
    var LFound: TMenuItem := nil;
    for var LItem in LItems do
    begin
      if SameText(LItem.Name, LParts[I]) then
      begin
        LFound := LItem;
        Break;
      end;
    end;

    if not Assigned(LFound) then
    begin
      Exit(nil);
    end;

    if I = High(LParts) then
    begin
      if IsSlotName(LFound.Name) then
      begin
        Result := LFound;
      end;

      Exit;
    end;

    LItems := LFound.Items;
  end;
end;

procedure TShellMenuService.SetupItem(AItem: TMenuItem; const ADef: TMenuContribution);
begin
  // 주의: 클로저는 이 메서드의 지역을 잡는다 — 고리 안에서 바로 만들면 모든 항목이 마지막 명령을 잡는다.
  var LId := ADef.CommandId;
  var LCtx := FCtx;
  AItem.Name := LId;
  var LCmd := FCtx.FindCommand(LId);
  if (ADef.Caption = '') and Assigned(LCmd) then
  begin
    // 명령을 묶으면 글자·아이콘·켜짐·체크가 명령을 실시간으로 따른다.
    AItem.Command := LCmd;
  end
  else
  begin
    AItem.Caption := ADef.Caption;
    if AItem.Caption = '' then
    begin
      AItem.Caption := LId;
    end;

    AItem.OnUpdate := MapEvent(AItem.EventOwner,
      procedure(AUpdated: TMenuItem)
      begin
        var LLive: TCommand := nil;
        if LCtx.Alive then
        begin
          LLive := LCtx.FindCommand(LId);
        end;

        AUpdated.Enabled := Assigned(LLive) and LLive.Enabled;
      end);
  end;

  AItem.OnClick := MapEvent(AItem.EventOwner,
    procedure(ASender: TObject)
    begin
      LCtx.ExecuteCommand(LId, nil);
    end);
end;

procedure TShellMenuService.RebuildSlot(const AKey: string);
var
  LSlot: TSlot;
begin
  if not FSlots.TryGetValue(AKey, LSlot) then
  begin
    Exit;
  end;

  for var I := LSlot.Created.Count - 1 downto 0 do
  begin
    LSlot.Created[I].Free;
  end;

  LSlot.Created.Clear;

  var LMarker := FindSlot(AKey);
  if not Assigned(LMarker) then
  begin
    Exit;
  end;

  // 표식 자체는 보이지 않는다 — 자리만 잡는다.
  LMarker.Visible := False;

  var LEntries := LSlot.Entries.ToArray;
  TArray.Sort<TEntry>(LEntries, TComparer<TEntry>.Construct(
    function(const A, B: TEntry): Integer
    begin
      Result := CompareValue(A.Item.Order, B.Item.Order);
      if Result = 0 then
      begin
        Result := CompareValue(A.Seq, B.Seq);
      end;
    end));

  var LItems := TMenuItems(LMarker.Collection);
  var LPos := LMarker.Index + 1;
  var LPrevGroup := '';
  for var I := 0 to High(LEntries) do
  begin
    var LDef := LEntries[I].Item;
    if (I > 0) and not LDef.IsSeparator and not SameText(LDef.Group, LPrevGroup) then
    begin
      var LSep := LItems.Insert(LPos);
      LSep.Caption := '-';
      LSlot.Created.Add(LSep);
      Inc(LPos);
    end;

    LPrevGroup := LDef.Group;
    var LItem := LItems.Insert(LPos);
    Inc(LPos);
    LSlot.Created.Add(LItem);

    if LDef.IsSeparator then
    begin
      LItem.Caption := '-';
      Continue;
    end;

    SetupItem(LItem, LDef);
  end;

  FCtx.MenuBar.InvalidateLayout;
end;

function TShellMenuService.AddItem(const ASlot: string; const AItem: TMenuContribution): IContribution;
var
  LEntry: TEntry;
  LSlot: TSlot;
begin
  if not FCtx.Alive or not Assigned(FindSlot(ASlot)) then
  begin
    TLog.Instance.Warn(SRes(@SShellServicesText1, [ASlot]), LOG_TAG);
    Exit(NoOp);
  end;

  var LKey := ASlot;
  if not FSlots.TryGetValue(LKey, LSlot) then
  begin
    LSlot := TSlot.Create;
    FSlots.Add(LKey, LSlot);
  end;

  Inc(FNextToken);
  LEntry.Token := FNextToken;
  LEntry.Seq := FNextToken;
  LEntry.Item := AItem;
  LSlot.Entries.Add(LEntry);
  RebuildSlot(LKey);

  var LToken := LEntry.Token;
  var LSelf := Self;
  Result := FCtx.Contributions.Add(TContribution.Create(
    procedure
    begin
      LSelf.RemoveEntry(LKey, LToken);
    end));
end;

procedure TShellMenuService.RemoveEntry(const AKey: string; AToken: Integer);
var
  LSlot: TSlot;
begin
  if not FSlots.TryGetValue(AKey, LSlot) then
  begin
    Exit;
  end;

  for var I := LSlot.Entries.Count - 1 downto 0 do
  begin
    if LSlot.Entries[I].Token = AToken then
    begin
      LSlot.Entries.Delete(I);
      Break;
    end;
  end;

  if FCtx.Alive then
  begin
    RebuildSlot(AKey);
  end;

  if LSlot.Entries.Count = 0 then
  begin
    FSlots.Remove(AKey);
  end;
end;

procedure TShellMenuService.Rebuild;
begin
  if not FCtx.Alive then
  begin
    Exit;
  end;

  for var LKey in FSlots.Keys.ToArray do
  begin
    RebuildSlot(LKey);
  end;
end;
{$ENDREGION}

{$REGION 'TShellToolbarService'}
constructor TShellToolbarService.TBand.Create;
begin
  inherited Create;
  Buttons := TList<TButton>.Create;
end;

destructor TShellToolbarService.TBand.Destroy;
begin
  Buttons.Free;
  inherited;
end;

constructor TShellToolbarService.Create(ACtx: TShellHostContext);
begin
  inherited Create;
  FCtx := ACtx;
  FBands := TObjectDictionary<string, TBand>.Create([doOwnsValues]);
end;

destructor TShellToolbarService.Destroy;
begin
  FBands.Free;
  inherited;
end;

function TShellToolbarService.FindBand(const AId: string): TBand;
begin
  var LKey := AnsiLowerCase(AId);
  if FBands.TryGetValue(LKey, Result) then
  begin
    Exit;
  end;

  Result := nil;
  if not Assigned(FCtx.Bars) then
  begin
    Exit;
  end;

  // 앱이 .dfm 에 둔 밴드도 같은 ID(밴드 Key — 툴바 이름, 없으면 캡션)로 함께 쓴다.
  var LBand := FCtx.Bars.Bands.FindByKey(AId);
  if not Assigned(LBand) or not Assigned(LBand.Bar) then
  begin
    Exit;
  end;

  Result := TBand.Create;
  Result.Bar := LBand.Bar;
  FBands.Add(LKey, Result);
end;

function TShellToolbarService.UniqueBarName(const AId: string): string;
begin
  var LBase := 'band_';
  for var LChar in AId do
  begin
    if CharInSet(LChar, ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
    begin
      LBase := LBase + LChar;
    end
    else
    begin
      LBase := LBase + '_';
    end;
  end;

  Result := LBase;
  var LIndex := 1;
  while Assigned(FCtx.Form.FindComponent(Result)) do
  begin
    Inc(LIndex);
    Result := LBase + IntToStr(LIndex);
  end;
end;

function TShellToolbarService.AddBand(const ABandId, ACaption: string): IContribution;
begin
  if not FCtx.Alive or not Assigned(FCtx.Bars) or (Trim(ABandId) = '') then
  begin
    Exit(NoOp);
  end;

  var LKey := AnsiLowerCase(ABandId);
  var LBand := FindBand(ABandId);
  if not Assigned(LBand) then
  begin
    LBand := TBand.Create;
    LBand.Created := True;
    // 밴드 Key(배치 저장의 열쇠)는 툴바 이름이다 — ID 에서 이름을 짓는다.
    LBand.Bar := TToolBar.Create(FCtx.Form);
    LBand.Bar.Name := UniqueBarName(ABandId);
    var LItem := FCtx.Bars.AddBand(LBand.Bar);
    LItem.Caption := ABandId;
    FBands.Add(LKey, LBand);
    if ACaption <> '' then
    begin
      LBand.Bar.Hint := ACaption;
    end;

    FCtx.Bars.Relayout;
  end;

  Inc(LBand.Refs);
  var LSelf := Self;
  Result := FCtx.Contributions.Add(TContribution.Create(
    procedure
    begin
      LSelf.ReleaseBand(LKey);
    end));
end;

procedure TShellToolbarService.ReleaseBand(const AKey: string);
var
  LBand: TBand;
begin
  if not FBands.TryGetValue(AKey, LBand) then
  begin
    Exit;
  end;

  Dec(LBand.Refs);
  if (LBand.Refs > 0) or not LBand.Created then
  begin
    Exit;
  end;

  var LBar := LBand.Bar;
  FBands.Remove(AKey);
  if not FCtx.Alive or not Assigned(FCtx.Bars) then
  begin
    Exit;
  end;

  var LItem := FCtx.Bars.Bands.FindByBar(LBar);
  if Assigned(LItem) then
  begin
    LItem.Free;
  end;

  LBar.Free;
  FCtx.Bars.Relayout;
end;

procedure TShellToolbarService.Reorder(ABand: TBand);
begin
  var LButtons := ABand.Buttons.ToArray;
  TArray.Sort<TButton>(LButtons, TComparer<TButton>.Construct(
    function(const A, B: TButton): Integer
    begin
      Result := CompareValue(A.Order, B.Order);
      if Result = 0 then
      begin
        Result := CompareValue(A.Seq, B.Seq);
      end;
    end));

  // 넣은 단추는 밴드의 앱 단추 뒤에 차례대로 선다.
  var LBase := ABand.Bar.Items.Count - Length(LButtons);
  for var I := 0 to High(LButtons) do
  begin
    LButtons[I].Item.Index := LBase + I;
  end;

  ABand.Bar.UpdateLayout;
  FCtx.Bars.Relayout;
end;

function TShellToolbarService.AddButton(const ABandId, ACommandId: string; AOrder: Integer;
  AShowText: Boolean): IContribution;
var
  LButton: TButton;
begin
  var LBand: TBand := nil;
  if FCtx.Alive then
  begin
    LBand := FindBand(ABandId);
  end;

  if not Assigned(LBand) then
  begin
    TLog.Instance.Warn(SRes(@SShellServicesText3, [ABandId]), LOG_TAG);
    Exit(NoOp);
  end;

  Inc(FNextToken);
  LButton.Token := FNextToken;
  LButton.Seq := FNextToken;
  LButton.Order := AOrder;
  LButton.Item := LBand.Bar.AddCommandItem(ACommandId);
  if AShowText then
  begin
    LButton.Item.DisplayStyle := dsIconAndText;
  end;

  LBand.Buttons.Add(LButton);
  Reorder(LBand);

  var LKey := AnsiLowerCase(ABandId);
  var LToken := LButton.Token;
  var LSelf := Self;
  Result := FCtx.Contributions.Add(TContribution.Create(
    procedure
    begin
      LSelf.RemoveButton(LKey, LToken);
    end));
end;

procedure TShellToolbarService.RemoveButton(const AKey: string; AToken: Integer);
var
  LBand: TBand;
begin
  // 밴드를 먼저 되돌렸으면 단추는 툴바와 함께 이미 풀렸다.
  if not FBands.TryGetValue(AKey, LBand) then
  begin
    Exit;
  end;

  for var I := LBand.Buttons.Count - 1 downto 0 do
  begin
    if LBand.Buttons[I].Token = AToken then
    begin
      var LItem := LBand.Buttons[I].Item;
      LBand.Buttons.Delete(I);
      if FCtx.Alive then
      begin
        LItem.Free;
        LBand.Bar.UpdateLayout;
        FCtx.Bars.Relayout;
      end;

      Break;
    end;
  end;
end;

function TShellToolbarService.Bands: TArray<string>;
begin
  Result := nil;
  if not FCtx.Alive or not Assigned(FCtx.Bars) then
  begin
    Exit;
  end;

  for var I := 0 to FCtx.Bars.Bands.Count - 1 do
  begin
    Result := Result + [FCtx.Bars.Bands[I].Key];
  end;
end;
{$ENDREGION}

{$REGION 'TShellSidebarService'}
constructor TShellSidebarService.Create(ACtx: TShellHostContext);
begin
  inherited Create;
  FCtx := ACtx;
  FFactories := TDictionary<string, IViewFactory>.Create;
  FCreated := TList<string>.Create;
  FCtx.OnPanelShown := PanelShown;
end;

destructor TShellSidebarService.Destroy;
begin
  FCreated.Free;
  FFactories.Free;
  inherited;
end;

procedure TShellSidebarService.CreateView(APanel: TWorkbenchPanel);
var
  LFactory: IViewFactory;
begin
  var LKey := AnsiLowerCase(APanel.PanelId);
  if FCreated.Contains(LKey) or not FFactories.TryGetValue(LKey, LFactory) then
  begin
    Exit;
  end;

  FCreated.Add(LKey);
  try
    LFactory.CreateView(APanel, APanel);
  except
    on E: Exception do
    begin
      TLog.Instance.Error(SRes(@SShellServicesText8, [APanel.PanelId, E.ClassName, E.Message]), LOG_TAG);
    end;
  end;
end;

procedure TShellSidebarService.PanelShown(ASender: TWorkbenchPanel; AShown: Boolean);
begin
  if AShown and FCtx.Alive then
  begin
    CreateView(ASender);
  end;
end;

function TShellSidebarService.AddPage(const APage: TPageDef; const AFactory: IViewFactory): IContribution;
begin
  if not FCtx.Alive or not Assigned(FCtx.Workbench) or (Trim(APage.Id) = '') then
  begin
    Exit(NoOp);
  end;

  var LPanel := FCtx.Workbench.FindPanel(APage.Id);
  if Assigned(LPanel) then
  begin
    TLog.Instance.Warn(SRes(@SShellServicesText4, [APage.Id]), LOG_TAG);
    Exit(NoOp);
  end;

  if not Assigned(LPanel) then
  begin
    LPanel := FCtx.Workbench.AddPanel(APage.Id, APage.Caption, APage.Icon, ToArea(APage.Area));
  end;

  var LKey := AnsiLowerCase(APage.Id);
  if Assigned(AFactory) then
  begin
    FFactories.AddOrSetValue(LKey, AFactory);
  end;

  FCtx.HookPanel(LPanel);
  FCtx.PanelsChanged;
  if FCtx.Workbench.IsPanelShown(APage.Id) then
  begin
    CreateView(LPanel);
  end;

  var LId := APage.Id;
  var LSelf := Self;
  var LCtx := FCtx;
  Result := FCtx.Contributions.Add(TContribution.Create(
    procedure
    begin
      LSelf.FFactories.Remove(LKey);
      LSelf.FCreated.Remove(LKey);
      if LCtx.Alive then
      begin
        LCtx.RemovePanel(LId);
        LCtx.PanelsChanged;
      end;
    end));
end;

procedure TShellSidebarService.Show(const APageId: string);
begin
  if not FCtx.Alive or not Assigned(FCtx.Workbench) then
  begin
    Exit;
  end;

  var LPanel := FCtx.Workbench.FindPanel(APageId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  var LRail := FCtx.Rails[LPanel.DefaultArea];
  if Assigned(LRail) and LRail.Collapsed then
  begin
    LRail.Collapsed := False;
  end;

  FCtx.Workbench.ShowPanel(APageId);
end;

procedure TShellSidebarService.Hide(const APageId: string);
begin
  if FCtx.Alive and Assigned(FCtx.Workbench) then
  begin
    FCtx.Workbench.HidePanel(APageId);
  end;
end;

procedure TShellSidebarService.TogglePage(const APageId: string);
begin
  if IsVisible(APageId) then
  begin
    Hide(APageId);
  end
  else
  begin
    Show(APageId);
  end;
end;

function TShellSidebarService.IsVisible(const APageId: string): Boolean;
begin
  Result := FCtx.Alive and Assigned(FCtx.Workbench) and FCtx.Workbench.IsPanelShown(APageId);
end;

function TShellSidebarService.Pages: TArray<string>;
begin
  Result := nil;
  if not FCtx.Alive or not Assigned(FCtx.Workbench) then
  begin
    Exit;
  end;

  for var I := 0 to FCtx.Workbench.PanelCount - 1 do
  begin
    Result := Result + [FCtx.Workbench.Panels[I].PanelId];
  end;
end;
{$ENDREGION}

{$REGION 'TShellStatusService'}
constructor TShellStatusService.Create(ACtx: TShellHostContext);
begin
  inherited Create;
  FCtx := ACtx;
end;

function TShellStatusService.FindPanel(const APanelId: string): TStatusPanel;
begin
  Result := nil;
  if FCtx.Alive and Assigned(FCtx.StatusBar) then
  begin
    Result := FCtx.StatusBar.Panels.Find(APanelId);
  end;
end;

function TShellStatusService.MessagePanel: TStatusPanel;
begin
  Result := FindPanel(STATUS_MESSAGE);
  if Assigned(Result) or not FCtx.Alive or not Assigned(FCtx.StatusBar) then
  begin
    Exit;
  end;

  // 앱이 .dfm 에 둔 메시지 패널(Kind = spkMessage)을 표준 메시지 패널로 쓴다 — 둘을 세우면 메시지가 갈린다.
  var LPanels := FCtx.StatusBar.Panels;
  for var I := 0 to LPanels.Count - 1 do
  begin
    if LPanels[I].Kind = spkMessage then
    begin
      Exit(LPanels[I]);
    end;
  end;
end;

procedure TShellStatusService.Relayout(const APanelId: string; AVisible: Boolean);
var
  LService: IStatusService;
begin
  if Supports(FCtx.StatusBar, IStatusService, LService) then
  begin
    LService.SetPanelVisible(APanelId, AVisible);
  end;
end;

procedure TShellStatusService.RemoveOwnPanel(const APanelId: string);
var
  LService: IStatusService;
begin
  if Supports(FCtx.StatusBar, IStatusService, LService) then
  begin
    LService.RemovePanel(APanelId);
  end;
end;

procedure TShellStatusService.EnsureStandard(APanels: TShellStandardPanels);
begin
  if not Assigned(FCtx.StatusBar) then
  begin
    Exit;
  end;

  var LPanels := FCtx.StatusBar.Panels;
  if (sspMessage in APanels) and not (MessagePanel <> nil) then
  begin
    var LPanel := LPanels.Add(STATUS_MESSAGE);
    LPanel.Kind := spkMessage;
    LPanel.AutoWidth := True;
    LPanel.Index := 0;
  end;

  // 오른쪽 패널은 뒤에 넣을수록 바깥쪽이다 — 사용자·서버·진행·줌 차례로 바깥에 선다.
  if (sspUser in APanels) and not Assigned(FindPanel(STATUS_USER)) then
  begin
    var LPanel := LPanels.Add(STATUS_USER);
    LPanel.PanelAlign := TStatusPanelAlign.spaRight;
    LPanel.AutoSizeToText := True;
    LPanel.MinWidth := 60;
    LPanel.Visible := False;
  end;

  if (sspServer in APanels) and not Assigned(FindPanel(STATUS_SERVER)) then
  begin
    var LPanel := LPanels.Add(STATUS_SERVER);
    LPanel.PanelAlign := TStatusPanelAlign.spaRight;
    LPanel.AutoSizeToText := True;
    LPanel.MinWidth := 60;
    LPanel.Visible := False;
  end;

  if (sspProgress in APanels) and not Assigned(FindPanel(STATUS_PROGRESS)) then
  begin
    var LPanel := LPanels.Add(STATUS_PROGRESS);
    LPanel.PanelAlign := TStatusPanelAlign.spaRight;
    LPanel.Width := 120;
    LPanel.Kind := spkProgress;
    LPanel.Visible := False;
  end;

  if (sspZoom in APanels) and not Assigned(FindPanel(STATUS_ZOOM)) then
  begin
    var LPanel := LPanels.Add(STATUS_ZOOM);
    LPanel.PanelAlign := TStatusPanelAlign.spaRight;
    LPanel.Width := 180;
    LPanel.Kind := spkZoom;
    var LForm := FCtx.Form;
    if Assigned(LPanel.Zoom) and Assigned(LForm) then
    begin
      LPanel.Zoom.Position := LForm.ZoomPercent;
      var LZoom := LPanel.Zoom;
      LZoom.OnChange := MapEvent(LZoom,
        procedure(ASender: TObject)
        begin
          LForm.ZoomPercent := LZoom.Position;
        end);
    end;
  end;

  FCtx.StatusBar.Invalidate;
end;

function TShellStatusService.AddPanel(const APanelId: string; AAlignment: TAlignment; AWidth: Integer;
  AMinWidth: Integer): IContribution;
begin
  if not FCtx.Alive or not Assigned(FCtx.StatusBar) or (Trim(APanelId) = '') then
  begin
    Exit(NoOp);
  end;

  if Assigned(FindPanel(APanelId)) then
  begin
    TLog.Instance.Warn(SRes(@SShellServicesText5, [APanelId]), LOG_TAG);
    Exit(NoOp);
  end;

  var LPanel := FCtx.StatusBar.Panels.Add(APanelId);
  LPanel.PanelAlign := TStatusPanelAlign.spaRight;
  LPanel.Alignment := AAlignment;
  LPanel.MinWidth := AMinWidth;
  if AWidth <= 0 then
  begin
    LPanel.AutoSizeToText := True;
  end
  else
  begin
    LPanel.Width := AWidth;
  end;

  // 확장 패널은 표준 오른쪽 패널(사용자·서버·진행·줌)보다 안쪽에 선다.
  var LUser := FindPanel(STATUS_USER);
  if Assigned(LUser) then
  begin
    LPanel.Index := LUser.Index;
  end;

  Relayout(APanelId, True);

  var LId := APanelId;
  var LCtx := FCtx;
  var LSelf := Self;
  Result := FCtx.Contributions.Add(TContribution.Create(
    procedure
    begin
      if LCtx.Alive then
      begin
        LSelf.RemoveOwnPanel(LId);
      end;
    end));
end;

procedure TShellStatusService.SetText(const APanelId, AText: string);
begin
  if not FCtx.Alive or not Assigned(FCtx.StatusBar) then
  begin
    Exit;
  end;

  if SameText(APanelId, STATUS_MESSAGE) then
  begin
    if (MessagePanel <> nil) then
    begin
      FCtx.StatusBar.ShowMessage(AText);
    end;

    Exit;
  end;

  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  LPanel.Text := AText;
  if SameText(APanelId, STATUS_USER) or SameText(APanelId, STATUS_SERVER) then
  begin
    // 빈 사용자·서버 칸은 자리만 차지한다 — 글자가 있을 때만 보인다.
    Relayout(APanelId, AText <> '');
  end
  else
  begin
    FCtx.StatusBar.Invalidate;
  end;
end;

procedure TShellStatusService.SetProgress(const APanelId: string; APosition, AMax: Integer);
begin
  var LPanel := FindPanel(APanelId);
  if not Assigned(LPanel) then
  begin
    Exit;
  end;

  if AMax <= 0 then
  begin
    if Assigned(LPanel.Progress) then
    begin
      LPanel.Progress.Position := 0;
    end;

    if SameText(APanelId, STATUS_PROGRESS) then
    begin
      Relayout(APanelId, False);
    end;

    Exit;
  end;

  if LPanel.Kind <> spkProgress then
  begin
    LPanel.Kind := spkProgress;
  end;

  LPanel.Progress.Position := EnsureRange(MulDiv(APosition, 100, AMax), 0, 100);
  Relayout(APanelId, True);
end;

function TShellStatusService.Panels: TArray<string>;
begin
  Result := nil;
  if not FCtx.Alive or not Assigned(FCtx.StatusBar) then
  begin
    Exit;
  end;

  var LPanels := FCtx.StatusBar.Panels;
  for var I := 0 to LPanels.Count - 1 do
  begin
    Result := Result + [LPanels[I].Name];
  end;

  if not Assigned(FindPanel(STATUS_MESSAGE)) and (MessagePanel <> nil) then
  begin
    Result := Result + [STATUS_MESSAGE];
  end;
end;
{$ENDREGION}

{$REGION 'TShellPaletteService'}
constructor TShellPaletteService.Create(ACtx: TShellHostContext);
begin
  inherited Create;
  FCtx := ACtx;
  FProviders := TList<TProvider>.Create;
  FManager := TCommandManager.Create(nil);
  FBoxes := TObjectDictionary<TSearchBox, TCommandView>.Create([doOwnsValues]);
end;

destructor TShellPaletteService.Destroy;
begin
  Detach;
  for var LBox in FBoxes.Keys.ToArray do
  begin
    DetachBox(LBox);
  end;

  FBoxes.Free;
  FManager.Free;
  FProviders.Free;
  inherited;
end;

procedure TShellPaletteService.Attach(const APlaceholder: string);
begin
  if Assigned(FView) or not Assigned(FCtx.Form) or not Assigned(FCtx.Form.CaptionBar) then
  begin
    Exit;
  end;

  var LBox := FCtx.Form.CaptionBar.SearchBox;
  if not Assigned(LBox) then
  begin
    Exit;
  end;

  LBox.PlaceholderKey := '';
  LBox.Placeholder := APlaceholder;
  LBox.Visible := True;
  FCtx.Form.CaptionBar.LayoutButtons;

  FView := NewView;
  FView.Attach(LBox, FManager);
  HookBox(LBox);
end;

function TShellPaletteService.NewView: TCommandView;
begin
  Result := TCommandView.Create(nil);

  { 주의: 대리 명령의 이름은 팔레트 안에서만 쓰는 것(palette:3:OR0100, palette.menu:12)이라 이름에서 분류를 따면
    그 조각이 화면에 나온다 — 분류는 대리를 만들 때 직접 채운다(AddCommandProxy·AddItemProxy). }
  Result.CategoryFromName := False;

  // 공급자 항목의 Detail 은 대리의 Description 에 실린다 — 캡션 뒤에 흐리게 보인다.
  Result.ShowDetail := True;
end;

procedure TShellPaletteService.HookBox(ABox: TSearchBox);
begin
  { 주의: Attach 가 검색 상자의 처리기를 건다 — 그것을 붙들고 앞에서 대리 명령을 다시 뜬 뒤 이어 부른다.
    덮어쓰기만 하면 명령 뷰가 검색어를 받지 못한다. }
  ABox.ChangeDelay := PALETTE_CHANGE_DELAY;
  ABox.ImmediateFirstChange := True;
  var LViewText := ABox.OnTextChanged;
  var LViewActivate := ABox.OnActivate;
  var LViewDeactivate := ABox.OnDeactivate;
  var LSelf := Self;
  ABox.OnTextChanged := MapEvent(ABox,
    procedure(ASender: TObject; const AText: string)
    begin
      LSelf.Refresh(AText);
      if Assigned(LViewText) then
      begin
        LViewText(ASender, AText);
      end;
    end);
  ABox.OnActivate := MapEvent(ABox,
    procedure(ASender: TObject)
    begin
      LSelf.Refresh('');
      if Assigned(LViewActivate) then
      begin
        LViewActivate(ASender);
      end;
    end);
  ABox.OnDeactivate := MapEvent(ABox,
    procedure(ASender: TObject)
    begin
      // 메뉴 모드는 한 번 연 동안만이다 — 다음에 열면 명령 팔레트로 돌아온다.
      LSelf.FMenuMode := False;
      if Assigned(LViewDeactivate) then
      begin
        LViewDeactivate(ASender);
      end;
    end);
end;

procedure TShellPaletteService.AttachBox(ABox: TSearchBox; const APlaceholder: string);
begin
  if not Assigned(ABox) or FBoxes.ContainsKey(ABox) then
  begin
    Exit;
  end;

  ABox.PlaceholderKey := '';
  ABox.Placeholder := APlaceholder;
  ABox.Visible := True;
  var LView := NewView;
  FBoxes.Add(ABox, LView);
  LView.Attach(ABox, FManager);
  HookBox(ABox);
end;

procedure TShellPaletteService.DetachBox(ABox: TSearchBox);
begin
  if not Assigned(ABox) or not FBoxes.ContainsKey(ABox) then
  begin
    Exit;
  end;

  // 주의: 처리기를 먼저 끊는다 — 상자가 뷰보다 오래 살 수 있다.
  ABox.OnTextChanged := nil;
  ABox.OnActivate := nil;
  ABox.OnDeactivate := nil;
  ABox.OnSearchKeyDown := nil;
  FBoxes.Remove(ABox);
end;

procedure TShellPaletteService.ShowIn(ABox: TSearchBox; const AQuery: string; AMenuMode: Boolean);
begin
  if not FCtx.Alive then
  begin
    Exit;
  end;

  if not Assigned(ABox) then
  begin
    FMenuMode := AMenuMode;
    Show(AQuery);
    Exit;
  end;

  if not FBoxes.ContainsKey(ABox) or not ABox.CanFocus then
  begin
    Exit;
  end;

  FMenuMode := AMenuMode;
  ABox.Activate;
  if AQuery <> '' then
  begin
    ABox.SetText(AQuery);
    if Assigned(ABox.OnTextChanged) then
    begin
      ABox.OnTextChanged(ABox, AQuery);
    end;
  end;
end;

function MenuProxyAction(ACtx: TShellHostContext; const ACommand: string; const AClick: TNotifyProc): TProc;
begin
  Result :=
    procedure
    begin
      if ACommand <> '' then
      begin
        ACtx.ExecuteCommand(ACommand, nil);
      end
      else
      begin
        AClick(nil);
      end;
    end;
end;

procedure TShellPaletteService.AddMenuProxies(AItems: TMenuItems; const APath: string);
begin
  { 주의: 항목마다 펼치기 직전 훅(DoUpdate)을 먼저 부른다 — 상태가 지금 값이 되고, 펼칠 때 짓는 하위 메뉴(서버 메뉴의
    숨긴 자리)가 여기서 지어진다. 열거자는 개수를 매번 다시 보므로 지금 지은 항목까지 돈다. }
  for var LItem in AItems do
  begin
    LItem.DoUpdate;
    if LItem.IsSeparator or not LItem.Visible or (LItem.Caption = '') then
    begin
      Continue;
    end;

    var LCaption := StripHotkey(LItem.Caption);
    var LPath := LCaption;
    if APath <> '' then
    begin
      LPath := APath + ' > ' + LCaption;
    end;

    if LItem.Items.Count > 0 then
    begin
      AddMenuProxies(LItem.Items, LPath);
      Continue;
    end;

    // 주의: 핸들러를 지금 떠 둔다 — 고른 뒤에는 메뉴가 다시 지어져 항목이 사라졌을 수 있다.
    var LCtx := FCtx;
    var LCommand := '';
    if Assigned(LItem.Command) then
    begin
      LCommand := LItem.Command.Name;
    end;

    var LClick := LItem.ClickHandler;
    if (LCommand = '') and not Assigned(LClick) then
    begin
      Continue;
    end;

    var LName := Format('%s%d', [MENU_PREFIX, Length(FManager.Names)]);
    { 주의: 실행 함수는 값을 인자로 받는 다른 함수에서 만든다 — 반복 본문의 인라인 var 는 그 호출의 익명 함수가 모두 함께
      쓰므로, 여기서 바로 만들면 한 메뉴의 대리 항목이 전부 마지막 항목의 명령을 실행했다. }
    var LProxy := FManager.Add(LName, '', '', MenuProxyAction(LCtx, LCommand, LClick), False);
    LProxy.Caption := LPath;
    LProxy.Enabled := LItem.Enabled;
  end;
end;

procedure TShellPaletteService.Detach;
begin
  if not Assigned(FView) then
  begin
    Exit;
  end;

  // 주의: 검색 상자가 뷰보다 오래 살 수 있다 — 처리기를 먼저 끊어야 지운 뷰를 부르지 않는다.
  if Assigned(FCtx.Form) and Assigned(FCtx.Form.CaptionBar) and Assigned(FCtx.Form.CaptionBar.SearchBox) then
  begin
    var LBox := FCtx.Form.CaptionBar.SearchBox;
    LBox.OnTextChanged := nil;
    LBox.OnActivate := nil;
    LBox.OnDeactivate := nil;
    LBox.OnSearchKeyDown := nil;
  end;

  FreeAndNil(FView);
end;

procedure TShellPaletteService.AddCommandProxy(ACommand: TCommand);
begin
  // 주의: 클로저는 이 메서드의 지역을 잡는다 — 고리 안에서 바로 만들면 모든 대리가 마지막 명령을 부른다.
  var LCtx := FCtx;
  var LId := ACommand.Name;
  var LProxy := FManager.Add(LId, ACommand.Shortcut, ACommand.IconName,
    procedure
    begin
      LCtx.ExecuteCommand(LId, nil);
    end, False);
  LProxy.Caption := ACommand.Caption;

  { 분류는 앱이 명령에 준 글(번역된 이름) 그대로다. 비어 있을 때만 명령 이름의 앞머리(window.close → window)로 채운다. }
  LProxy.Category := ACommand.Category;
  if LProxy.Category = '' then
  begin
    LProxy.Category := CommandCategoryFromName(ACommand.Name);
  end;

  LProxy.Enabled := ACommand.Enabled;
end;

procedure TShellPaletteService.AddItemProxy(const AName: string; const AProvider: IPaletteProvider;
  const ACategory: string; const AItem: TPaletteItem);
begin
  var LProvider := AProvider;
  var LPicked := AItem;
  var LProxy := FManager.Add(AName, '', AItem.Icon,
    procedure
    begin
      LProvider.Invoke(LPicked);
    end, False);
  LProxy.Caption := AItem.Caption;
  LProxy.Category := ACategory;
  LProxy.Description := AItem.Detail;
end;

procedure TShellPaletteService.Refresh(const AQuery: string);
begin
  for var LName in FManager.Names do
  begin
    FManager.Remove(LName);
  end;

  if not FCtx.Alive then
  begin
    Exit;
  end;

  if FMenuMode then
  begin
    // 메뉴 모드 — 메인 메뉴바의 항목만(떠 있는 창에는 메뉴바가 없다).
    if Assigned(FCtx.MenuBar) then
    begin
      AddMenuProxies(FCtx.MenuBar.Items, '');
    end;

    if Assigned(FView) then
    begin
      FView.RefreshCommands;
    end;

    for var LView in FBoxes.Values do
    begin
      LView.RefreshCommands;
    end;

    Exit;
  end;

  // 셸 명령 — 폼 범위가 먼저, 전역은 폼에 없는 이름만.
  var LScopes: TArray<TCommandManager> := [FCtx.Commands, TCommandManager.Instance];
  for var LScope in LScopes do
  begin
    for var LName in LScope.Names do
    begin
      var LCmd := LScope.Get(LName);
      if not Assigned(LCmd) or (LCmd.Caption = '') or not LCmd.Visible or Assigned(FManager.Get(LName)) then
      begin
        Continue;
      end;

      AddCommandProxy(LCmd);
    end;
  end;

  // 공급자 항목 — 이름은 공급자 순번과 항목 ID 로 짓는다(명령 이름과 겹치지 않게).
  for var I := 0 to FProviders.Count - 1 do
  begin
    var LProvider := FProviders[I].Provider;
    var LItems: TArray<TPaletteItem> := nil;
    try
      LItems := LProvider.Search(AQuery, PALETTE_MAX);
    except
      on E: Exception do
      begin
        TLog.Instance.Error(SRes(@SShellServicesText6, [E.ClassName, E.Message]), LOG_TAG);
      end;
    end;

    var LCategory := LProvider.Name;
    for var LItem in LItems do
    begin
      var LName := Format('%s%d:%s', [PALETTE_PREFIX, FProviders[I].Token, LItem.Id]);
      if Assigned(FManager.Get(LName)) then
      begin
        Continue;
      end;

      AddItemProxy(LName, LProvider, LCategory, LItem);
    end;
  end;

  if Assigned(FView) then
  begin
    FView.RefreshCommands;
  end;

  for var LView in FBoxes.Values do
  begin
    LView.RefreshCommands;
  end;
end;

function TShellPaletteService.AddProvider(const AProvider: IPaletteProvider): IContribution;
var
  LEntry: TProvider;
begin
  if not FCtx.Alive or not Assigned(AProvider) then
  begin
    Exit(NoOp);
  end;

  Inc(FNextToken);
  LEntry.Token := FNextToken;
  LEntry.Provider := AProvider;
  FProviders.Add(LEntry);

  var LToken := LEntry.Token;
  var LSelf := Self;
  Result := FCtx.Contributions.Add(TContribution.Create(
    procedure
    begin
      LSelf.RemoveProvider(LToken);
    end));
end;

procedure TShellPaletteService.RemoveProvider(AToken: Integer);
begin
  for var I := FProviders.Count - 1 downto 0 do
  begin
    if FProviders[I].Token = AToken then
    begin
      FProviders.Delete(I);
      Break;
    end;
  end;

  // 지금 실린 대리 명령에서도 뺀다 — 열린 팔레트가 내린 확장의 항목을 부르지 않게.
  var LPrefix := Format('%s%d:', [PALETTE_PREFIX, AToken]);
  for var LName in FManager.Names do
  begin
    if StartsText(LPrefix, LName) then
    begin
      FManager.Remove(LName);
    end;
  end;

  if Assigned(FView) then
  begin
    FView.RefreshCommands;
  end;
end;

procedure TShellPaletteService.Show(const AQuery: string);
begin
  if not FCtx.Alive or not Assigned(FView) then
  begin
    Exit;
  end;

  var LBox := FCtx.Form.CaptionBar.SearchBox;
  if not LBox.CanFocus then
  begin
    Exit;
  end;

  LBox.Activate;
  if AQuery <> '' then
  begin
    // SetText 는 글자 바뀜을 알리지 않는다 — 걸어 둔 처리기를 손으로 부른다.
    LBox.SetText(AQuery);
    if Assigned(LBox.OnTextChanged) then
    begin
      LBox.OnTextChanged(LBox, AQuery);
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TShellSettingsService'}
function TShellSettingsService.SectionFor(const AAddOnId: string): string;
begin
  Result := 'addon.' + AAddOnId;
end;

function TShellSettingsService.ReadString(const ASection, AKey, ADefault: string): string;
begin
  Result := TAppConfig.Default.ReadString(ASection + '.' + AKey, ADefault);
end;

procedure TShellSettingsService.WriteString(const ASection, AKey, AValue: string);
begin
  TAppConfig.Default.WriteString(ASection + '.' + AKey, AValue);
end;

function TShellSettingsService.ReadInteger(const ASection, AKey: string; ADefault: Integer): Integer;
begin
  Result := TAppConfig.Default.ReadInteger(ASection + '.' + AKey, ADefault);
end;

procedure TShellSettingsService.WriteInteger(const ASection, AKey: string; AValue: Integer);
begin
  TAppConfig.Default.WriteInteger(ASection + '.' + AKey, AValue);
end;

function TShellSettingsService.ReadBool(const ASection, AKey: string; ADefault: Boolean): Boolean;
begin
  Result := TAppConfig.Default.ReadBool(ASection + '.' + AKey, ADefault);
end;

procedure TShellSettingsService.WriteBool(const ASection, AKey: string; AValue: Boolean);
begin
  TAppConfig.Default.WriteBool(ASection + '.' + AKey, AValue);
end;
{$ENDREGION}

{$REGION 'TShellThemeObserver'}
constructor TShellThemeObserver.Create(AService: TShellThemeService);
begin
  inherited Create;
  FService := AService;
end;

procedure TShellThemeObserver.Detach;
begin
  FService := nil;
end;

procedure TShellThemeObserver.ThemeChanged;
begin
  if Assigned(FService) then
  begin
    FService.NotifyChanged;
  end;
end;
{$ENDREGION}

{$REGION 'TShellThemeService'}
constructor TShellThemeService.Create;
begin
  inherited Create;
  FNotifiers := TNotifierList<IThemeNotifier>.Create;
  var LObserver := TShellThemeObserver.Create(Self);
  FObserverImpl := LObserver;
  FObserver := LObserver;
  RegisterThemeObserver(FObserver);
end;

destructor TShellThemeService.Destroy;
begin
  Shutdown;
  FNotifiers.Free;
  inherited;
end;

procedure TShellThemeService.Shutdown;
begin
  if not Assigned(FObserver) then
  begin
    Exit;
  end;

  UnregisterThemeObserver(FObserver);
  TShellThemeObserver(FObserverImpl).Detach;
  FObserverImpl := nil;
  FObserver := nil;
  FNotifiers.DestroyAll;
end;

procedure TShellThemeService.NotifyChanged;
begin
  var LName := ThemeName;
  FNotifiers.Notify(
    procedure(const ANotifier: IThemeNotifier)
    begin
      ANotifier.ThemeChanged(LName);
    end);
end;

function TShellThemeService.ThemeName: string;
begin
  Result := Vcl.Themes.ThemeName;
end;

function TShellThemeService.IsDark: Boolean;
begin
  Result := IsDarkTheme;
end;

function TShellThemeService.Color(const AToken: string; ADefault: TColor): TColor;
begin
  Result := ThemeColorOr(AToken, ADefault);
end;

function TShellThemeService.AddNotifier(const ANotifier: IThemeNotifier): Integer;
begin
  Result := FNotifiers.Add(ANotifier);
end;

procedure TShellThemeService.RemoveNotifier(AIndex: Integer);
begin
  FNotifiers.Remove(AIndex);
end;
{$ENDREGION}

{$REGION 'TShellNotificationService'}
constructor TShellNotificationService.Create(ACtx: TShellHostContext);
begin
  inherited Create;
  FCtx := ACtx;
  FActions := TDictionary<TInfoBar, string>.Create;
end;

destructor TShellNotificationService.Destroy;
begin
  FActions.Free;
  inherited;
end;

procedure TShellNotificationService.Toast(const AText: string; AKind: TNotifyKind; ATimeoutMs: Integer);
const
  KINDS: array[TNotifyKind] of TToastKind = (tkInfo, tkSuccess, tkWarn, tkError);
begin
  if not FCtx.Alive then
  begin
    Exit;
  end;

  var LTimeout := ATimeoutMs;
  if LTimeout <= 0 then
  begin
    LTimeout := 3000;
  end;

  TToast.Show(AText, KINDS[AKind], LTimeout);
end;

function TShellNotificationService.InfoBar(AScreenInstance: Integer; const AText: string; AKind: TNotifyKind;
  const AActionCaption, AActionCommand: string): IContribution;
const
  SEVERITIES: array[TNotifyKind] of TInfoBarSeverity = (TInfoBarSeverity.isInfo,
    TInfoBarSeverity.isSuccess, TInfoBarSeverity.isWarning, TInfoBarSeverity.isError);
begin
  // 주의: 화면 인스턴스는 아직 보지 않는다 — 워크스페이스가 화면 하나를 담는 동안은 그 위가 곧 활성 화면이다.
  if not FCtx.Alive or not Assigned(FCtx.Workspace) then
  begin
    Exit(NoOp);
  end;

  var LBar := TInfoBar.Create(FCtx.Form);
  LBar.Parent := FCtx.Workspace;
  LBar.Align := alTop;
  LBar.Text := AText;
  LBar.Severity := SEVERITIES[AKind];
  LBar.ActionCaption := AActionCaption;
  LBar.OnAction := InfoBarAction;
  LBar.OnClose := InfoBarClose;
  FActions.Add(LBar, AActionCommand);

  var LSelf := Self;
  var LCtx := FCtx;
  Result := FCtx.Contributions.Add(TContribution.Create(
    procedure
    begin
      LSelf.FActions.Remove(LBar);
      if LCtx.Alive then
      begin
        LBar.Free;
      end;
    end));
end;

procedure TShellNotificationService.InfoBarAction(ASender: TObject);
var
  LCommand: string;
begin
  if (ASender is TInfoBar) and FActions.TryGetValue(TInfoBar(ASender), LCommand) and (LCommand <> '') then
  begin
    FCtx.ExecuteCommand(LCommand, nil);
  end;
end;

procedure TShellNotificationService.InfoBarClose(ASender: TObject);
begin
  // 닫기 단추는 감추기만 한다 — 풀기는 표식을 되돌릴 때(이벤트 안에서 자기를 풀지 않는다).
  if ASender is TInfoBar then
  begin
    TInfoBar(ASender).Visible := False;
  end;
end;
{$ENDREGION}

{$REGION 'TShellServiceHost'}
constructor TShellServiceHost.Create(ACtx: TShellHostContext; const AHostVersion: string);
begin
  inherited Create;
  FCtx := ACtx;
  FTable := TShellServiceTable.Create(AHostVersion);
  FRoot := FTable;

  FCommandImpl := TShellCommandService.Create(FCtx);
  FCommands := FCommandImpl;
  FMenus := TShellMenuService.Create(FCtx);
  FToolbars := TShellToolbarService.Create(FCtx);
  FSidebar := TShellSidebarService.Create(FCtx);
  FStatusImpl := TShellStatusService.Create(FCtx);
  FStatus := FStatusImpl;
  FPaletteImpl := TShellPaletteService.Create(FCtx);
  FPalette := FPaletteImpl;
  FSettings := TShellSettingsService.Create;
  FThemeImpl := TShellThemeService.Create;
  FTheme := FThemeImpl;
  FNotifications := TShellNotificationService.Create(FCtx);

  FTable.Add(ICommandServices, FCommands);
  FTable.Add(IMenuServices, FMenus);
  FTable.Add(IToolbarServices, FToolbars);
  FTable.Add(ISidebarServices, FSidebar);
  FTable.Add(IStatusServices, FStatus);
  FTable.Add(IPaletteServices, FPalette);
  FTable.Add(ISettingsServices, FSettings);
  FTable.Add(IThemeServices, FTheme);
  FTable.Add(INotificationServices, FNotifications);
end;

destructor TShellServiceHost.Destroy;
begin
  Shutdown;
  inherited;
end;

procedure TShellServiceHost.Register;
begin
  RegisterShellServices(FRoot);
  FRegistered := True;
end;

procedure TShellServiceHost.Shutdown;
begin
  if not Assigned(FTable) then
  begin
    Exit;
  end;

  // 차례: 기여를 역순으로 되돌린다(부분이 살아 있을 때) → 뿌리 등록을 푼다 → 구독자에게 알린다 → 표를 비운다.
  FCtx.Contributions.RevokeAll;
  if FRegistered then
  begin
    UnregisterShellServices(FRoot);
    FRegistered := False;
  end;

  FPaletteImpl.Detach;
  FCommandImpl.Shutdown;
  FThemeImpl.Shutdown;
  FCtx.OnPanelShown := nil;
  FCtx.Alive := False;
  FTable.Clear;

  FCommands := nil;
  FMenus := nil;
  FToolbars := nil;
  FSidebar := nil;
  FStatus := nil;
  FPalette := nil;
  FSettings := nil;
  FTheme := nil;
  FNotifications := nil;
  FCommandImpl := nil;
  FStatusImpl := nil;
  FPaletteImpl := nil;
  FThemeImpl := nil;
  FRoot := nil;
  FTable := nil;
end;
{$ENDREGION}

var
  HostServicesResStrings: array[0..7] of TResStringItem;

initialization
  HostServicesResStrings[0].Res := @SShellServicesText1; HostServicesResStrings[0].Name := 'SShellServicesText1';
  HostServicesResStrings[1].Res := @SShellServicesText2; HostServicesResStrings[1].Name := 'SShellServicesText2';
  HostServicesResStrings[2].Res := @SShellServicesText3; HostServicesResStrings[2].Name := 'SShellServicesText3';
  HostServicesResStrings[3].Res := @SShellServicesText4; HostServicesResStrings[3].Name := 'SShellServicesText4';
  HostServicesResStrings[4].Res := @SShellServicesText5; HostServicesResStrings[4].Name := 'SShellServicesText5';
  HostServicesResStrings[5].Res := @SShellServicesText6; HostServicesResStrings[5].Name := 'SShellServicesText6';
  HostServicesResStrings[6].Res := @SShellServicesText7; HostServicesResStrings[6].Name := 'SShellServicesText7';
  HostServicesResStrings[7].Res := @SShellServicesText8; HostServicesResStrings[7].Name := 'SShellServicesText8';
  RegisterLangStrings('AppShell.Host.Services', HostServicesResStrings);

finalization
  UnregisterLangStrings(HostServicesResStrings);

end.
