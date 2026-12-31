unit Vcl.MainForm;

/// <summary>Main form shell of a new platform app: assembles a frameless caption bar (provided automatically by
/// inheriting TFramelessForm) + a menu bar built into the caption bar + a toolbar + a status bar + a left sidebar
/// (with a resize grip). The central content reuses the ContentPanel that the base creates automatically.
/// It contains no DataChat domain elements (DB/commit panels and the like).</summary>
/// <remarks>
///   <c>Usage</c>: do not instantiate this class directly. The app's final form inherits it, overrides the
///   four Build* methods, and must call <c>BuildFrame</c> explicitly in its own constructor:
///   <code>
///   constructor TFormMain.Create(AOwner: TComponent);
///   begin
///     inherited Create(AOwner);
///     BuildFrame;
///   end;
///   </code>
///   TMainForm.Create itself does not call BuildFrame (to avoid early dispatch of virtual methods).
///   The window position is saved with PositionKey='main', and the sidebar width and visibility are saved to
///   System.Settings[layout] in DoClose.
/// </remarks>

interface

{$REGION 'uses'}
uses
  System.Classes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Forms,
  Vcl.Bar,
  Vcl.TitleBarCtrls,
  Vcl.ShellLogin,
  Vcl.ShellLogin.Caption,
  Vcl.StatusBar,
  Vcl.Panel,
  Vcl.Workbench;
{$ENDREGION}

type
  /// <summary>Panel slot builder of the shell: a thin syntax wrapper over <see cref="TWorkbench.AddPanel"/>.</summary>
  IShellPanels = interface
    ['{6D90F046-4551-4161-82B4-E16B8D1B66FF}']
    /// <summary>Creates one panel and returns it. The workbench is set up on the first call; after that it just calls
/// <c>TWorkbench.AddPanel</c>.</summary>
    /// <param name="AId">Panel identifier (the basis of saving and command names). A duplicate raises
    /// <c>EWorkbenchError</c>.</param>
    /// <param name="ACaption">Panel title.</param>
    /// <param name="AIcon">Icon name (<c>SvgIcons</c>). May be empty.</param>
    /// <param name="AArea">Area where it is placed by default.</param>
    /// <returns>The created panel. The app attaches its own controls to it.</returns>
    function  Add(const AId, ACaption, AIcon: string; AArea: TWorkbenchArea): TWorkbenchPanel;
    /// <summary>Sets the settings section where the layout is recorded. The default is <c>layout</c>; if empty, nothing
/// is saved.</summary>
    /// <param name="AValue">Settings section name.</param>
    /// <returns>Itself, for method chaining.</returns>
    function  SettingsSection(const AValue: string): IShellPanels;
  end;

  /// <summary>Builder for the button slots on the right of the caption bar: just turn one on and the shell creates the
/// button and wires up its action.</summary>
  /// <remarks>Warning: the settings (gear) button is always present even if not turned on
  /// (<see cref="TMainForm.BuildSettingsButton"/>).</remarks>
  IShellCaption = interface
    ['{0C1E5B7A-6F43-4D2B-9E58-3A7C2D41B9E6}']
    /// <summary>Turns on the help button ("?"): it stands to the left of the settings button, and clicking it enters
/// <c>THelpMode.Enter</c> (the same help mode as Ctrl+F1).</summary>
    /// <returns>Itself, for method chaining.</returns>
    /// <remarks>To change the behavior, assign <see cref="TMainForm.OnCaptionHelp"/>.</remarks>
    function  Help: IShellCaption;
    /// <summary>Turns on the login button ("로그인"): uses the <c>default login window</c> (ID and password) and leaves
/// the check to <paramref name="AAuthenticate"/>.</summary>
    /// <param name="AAuthenticate">Handler that checks the ID and password. Warning: required. The default window
    /// does not let any name through unchecked.</param>
    /// <returns>Itself, for method chaining.</returns>
    /// <remarks>The button stands to the left of "?" and the gear. Read and report the login state with
    /// <see cref="TMainForm.Login"/>.</remarks>
    function  Login(const AAuthenticate: TLoginAuthenticateFunc): IShellCaption; overload;
    /// <summary>Turns on the login button ("로그인"): clicking it opens the registered login window class.</summary>
    /// <param name="ADialogClass">Window to open. That window decides the login method (account server, SSO, etc.).</param>
    /// <returns>Itself, for method chaining.</returns>
    function  Login(ADialogClass: TLoginDialogClass): IShellCaption; overload;
  end;

  /// <summary>Builder received by <see cref="TMainForm.ConfigureShell"/>: caption bar button slots and panel
/// slots.</summary>
  IShellBuilder = interface
    ['{622647D4-CC95-4F3B-A77A-BDAA8B449DE2}']
    /// <summary>Button slots on the right of the caption bar.</summary>
    /// <returns>Builder that turns buttons on.</returns>
    function  Caption: IShellCaption;
    /// <summary>Registration point for tool windows (panels). Adding even one panel sets up the workbench, and the old
/// sidebar hooks are not called.</summary>
    /// <returns>Builder that adds panels.</returns>
    function  Panels: IShellPanels;
  end;

  /// <summary>Where to put the menu bar.</summary>
  TMenuBarPlacement = (
    /// <summary>Inside the caption bar (default): puts the menu on the single title line to save vertical space.</summary>
    mbpCaption,
    /// <summary>One line below the caption bar: separates the title line and the menu line like an ordinary Windows
/// app.</summary>
    mbpBelowCaption
  );

  /// <summary>Shell of a frameless main form. A derived form calls <see cref="BuildFrame"/> to assemble the menu,
/// toolbar, status bar and the panels around the content.</summary>
  TMainForm = class(TFramelessForm)
  private
    FHelpButton: TCaptionButtonItem;
    FKeyMenuActivatesMenuBar: Boolean;
    FLogin: TLoginCaption;
    FLoginAuthenticate: TLoginAuthenticateFunc;
    FLoginDialogClass: TLoginDialogClass;
    FMenuBarPlacement: TMenuBarPlacement;
    FShowHelpButton: Boolean;
    FShowLogin: Boolean;
    // Warning: kept inverted (default False = saves), so that apps created with CreateNew, which bypass this class's
// Create, also get the previous behavior.
    FSkipSidebarLayout: Boolean;
    FWorkbench: TWorkbench;

    FOnCaptionHelp: TNotifyEvent;
    procedure CMShowingChanged(var AMessage: TMessage); message CM_SHOWINGCHANGED;
    function  GetPersistSidebarLayout: Boolean;
    procedure HelpButtonClick(ASender: TObject);
    procedure SetPersistSidebarLayout(AValue: Boolean);
    procedure WMSysCommand(var AMsg: TWMSysCommand); message WM_SYSCOMMAND;
    procedure SetKeyMenuActivatesMenuBar(AValue: Boolean);
    procedure PlaceMenuBarBelowCaption;
  protected
    FMenuBar: TMenuBar;
    FRightSidebarContainer: TPanel;
    FSettingsButton: TCaptionButtonItem;
    FSidebarContainer: TPanel;
    FStatusBar: TStatusBar;
    FToolBar: TToolBar;

    /// <summary>Reads a layout size setting (a <c>96dpi logical value</c>) as physical px at the current scale.</summary>
    /// <param name="AKey">Key in the <c>layout</c> section.</param>
    /// <param name="ADefault96">96dpi logical value to use when there is no value.</param>
    /// <returns>px scaled up to the current scale.</returns>
    /// <remarks>
    ///   Warning: <c>the same rule</c> as the sidebar width. When the app records the size of its own panels (output
    ///   window, auxiliary panel) with this pair too, the width does not grow or shrink when moving between screens
    ///   with different scales.
    /// </remarks>
    function  ReadLayoutSize(const AKey: string; ADefault96: Integer): Integer;
    /// <summary>Converts a physical px size down to a 96dpi logical value and writes it to <paramref name="AKey"/> in the
/// <c>layout</c> section.</summary>
    /// <param name="AKey">Key in the <c>layout</c> section.</param>
    /// <param name="APhysical">Physical px at the current scale.</param>
    procedure WriteLayoutSize(const AKey: string; APhysical: Integer);

    /// <summary>Creates one sidebar container: restores width and visibility from the settings and adds a resize
/// grip.</summary>
    /// <param name="AAlign">Side to attach to. <c>alLeft</c> or <c>alRight</c>.</param>
    /// <param name="AWidthKey">Settings key to record the width (<c>layout</c> section).</param>
    /// <param name="AVisibleKey">Settings key to record the visibility.</param>
    /// <param name="ADefaultWidth">Width to use when not in the settings: a <c>96dpi logical value</c>.</param>
    /// <param name="ADefaultVisible">Whether to show it when not in the settings.</param>
    /// <returns>The created container. The app attaches its own controls to it.</returns>
    /// <remarks>
    ///   Warning: <c>left and right share this one place</c>. If the DPI arithmetic and settings persistence were
    ///   duplicated, only one side would get fixed, and one sidebar's width would be off on a screen with a
    ///   different scale.
    ///   Warning: the grip's <c>drag direction</c> is decided by <see cref="TResizeGrip"/> itself from the parent's
    ///   <c>Align</c>; the sign is not handled here.
    /// </remarks>
    function CreateSidebarContainer(AAlign: TAlign; const AWidthKey, AVisibleKey: string;
      ADefaultWidth: Integer; ADefaultVisible: Boolean): TPanel;
    /// <summary>Writes one sidebar's width and visibility to the settings (called by <see cref="DoClose"/>).</summary>
    procedure SaveSidebarState(APanel: TPanel; const AWidthKey, AVisibleKey: string);

    /// <summary>Places the menu bar at the <c>vertical center</c> of the caption bar height.</summary>
    /// <remarks>
    ///   Warning: <c>the menu bar decides its own height</c>: <c>TMenuBar.DoItemLayout</c> derives the height from
    ///   the font and sets it again on every layout (it has to follow the app zoom).
    ///   So even if it is given the caption bar height with <c>SetBounds</c> or stretched with <c>akBottom</c>, it is
    ///   reverted right away and only <c>Top</c> stays 0, so <c>the menu sticks to the top of the caption bar</c>
    ///   (with a 26px caption and an 18px menu, 8px is left empty below).
    ///   Fixing the side that reverts the height would break zoom handling, so <c>the side that places it</c> pushes
    ///   it to the center.
    /// </remarks>
    procedure CenterMenuBar; virtual;
    /// <summary>Pushes the menu bar back to the center when it changes its height by itself.</summary>
    procedure MenuBarResized(ASender: TObject);

    /// <summary>Builds the menus. Subclasses override it and fill them with MenuBar.AddMenu(...).</summary>
    procedure BuildMenus; virtual;
    /// <summary>
    ///   Creates the <c>settings button</c> at the right end of the caption bar. One is attached by default.
    /// </summary>
    /// <remarks>
    ///   Warning: <c>caSettings</c> is an action that <c>TCustomForm.DispatchCaptionButton</c> already knows:
    ///   clicking it opens <c>TThemeSelector</c>, which switches theme and language on the spot, and choosing
    ///   "환경설정..." at the bottom fires <c>OnCaptionSettings</c>.
    ///   The app can narrow what is shown with <c>CaptionSettingsSections</c> and the theme list with
    ///   <c>CaptionThemeNames</c>.
    ///   Warning: if you do not need it, override this and leave it empty. Not creating the button leaves fewer
    ///   traces than hiding <c>FSettingsButton</c> later.
    /// </remarks>
    procedure BuildSettingsButton; virtual;
    /// <summary>Creates the <c>help button</c> ("?") of the caption bar. Called only when turned on with the builder's
/// <c>Caption.Help</c>.</summary>
    /// <remarks>
    ///   Warning: called <c>after</c> the settings button. <c>cbaRight</c> stacks in the reverse of the order added,
    ///   so "?" stands to the left of the gear. Items the app adds later (account etc.) go further left, so the icon
    ///   buttons stand together.
    ///   Warning: the shortcut text of the tooltip is read from <c>THelpMode.ShortCut</c>, so changing the entry key
    ///   changes the tooltip too.
    /// </remarks>
    procedure BuildHelpButton; virtual;
    /// <summary>Creates the <c>login button</c> ("로그인") of the caption bar. Called only when turned on with the
/// builder's <c>Caption.Login</c>.</summary>
    /// <remarks>Warning: called after "?", so they stand in the order [login] [?] [gear].</remarks>
    procedure BuildLoginButton; virtual;
    /// <summary>The help button was clicked. Calls <see cref="OnCaptionHelp"/> if assigned, otherwise
/// <c>THelpMode.Enter</c>.</summary>
    procedure DoCaptionHelp; virtual;
    /// <summary>Builds the left sidebar content. Subclasses override it and attach controls to SidebarContainer.
    /// The default implementation creates only the container (+ resize grip) and leaves the content empty.</summary>
    procedure BuildSidebar; virtual;
    /// <summary>Builds the right sidebar content: the same rules as the left, except that it is <c>hidden by
/// default</c>.</summary>
    /// <remarks>
    ///   Warning: <c>why hidden is the default</c>: most apps using this shell have no right panel. If it showed by
    ///   default like the left one, <c>the content of those apps would give up space to a panel with nothing in
    ///   it</c>. An app that uses it needs just the one line <c>RightSidebarContainer.Visible := True</c>.
    ///   <para>Warning: the container <c>is created</c> (only hidden). Otherwise an app that wants it would have to
    ///   <c>write again by hand</c> the <c>Align</c> order, DPI width and settings keys, and left and right would
    ///   then diverge into different rules.</para>
    ///   <para>Warning: called <c>before the content (alClient)</c> (<see cref="BuildFrame"/>): only after left and
    ///   right have taken their places does the content fill exactly the remaining space.</para>
    /// </remarks>
    procedure BuildRightSidebar; virtual;
    /// <summary>Builds the status bar panels. Subclasses override it and fill them with
/// (StatusBar as IStatusService).SetPanel(...).</summary>
    procedure BuildStatusBar; virtual;
    /// <summary>
    ///   Place to create a panel at the <c>bottom</c> of the content (an output window, log window and the like). By
    ///   default it creates nothing.
    /// </summary>
    /// <remarks>
    ///   Warning: called after <see cref="BuildStatusBar"/> and <c>before the sidebars</c>. Put it on
    ///   <c>ContentPanel</c> with <c>alBottom</c> and it takes <c>the whole window width below</c> the left and right
    ///   sidebars. To keep it between the sidebars only, create it when building the content.
    /// </remarks>
    procedure BuildBottomPanel; virtual;
    /// <summary><c>Creates</c> the status bar. Override it to use a derived status bar.</summary>
    /// <returns>A status bar owned by the form with <c>Parent = Self</c>. <see cref="BuildFrame"/> goes on to set up
    /// the margins and panels.</returns>
    /// <remarks>
    ///   Warning: this is for apps that use a status bar with app-specific panels (connection state etc.) added by
    ///   inheritance. Without an override a <c>TStatusBar</c> is created. To work with it as the derived type, keep
    ///   the result separately in your own field inside the override.
    /// </remarks>
    function  CreateStatusBar: TStatusBar; virtual;
    /// <summary><c>Creates</c> the menu bar. Override it to use a derived menu bar.</summary>
    /// <returns>A menu bar owned by the form with <c>Parent = CaptionBar</c>.</returns>
    /// <remarks>
    ///   <see cref="BuildFrame"/> goes on to do keyboard activation, placement, size tracking and
    ///   <see cref="BuildMenus"/>; the override only creates.
    /// </remarks>
    function  CreateMenuBar: TMenuBar; virtual;
    /// <summary><c>Creates</c> the toolbar row below the caption bar. The default is one <c>alTop</c> toolbar.</summary>
    /// <returns>The main toolbar (<see cref="ToolBar"/>, filled by <see cref="BuildToolButtons"/>). <c>nil</c> means
    /// a shell without a toolbar.</returns>
    /// <remarks>
    ///   Apps that use several rows (a band container etc.) override it: create all the rows inside and return one
    ///   main toolbar.
    ///   Warning: if <c>nil</c> is returned, <see cref="BuildToolButtons"/> is not called.
    /// </remarks>
    function  CreateToolBars: TToolBar; virtual;
    /// <summary><c>Creates</c> the panel slot workbench. Called once, when the first panel is added in
/// <see cref="ConfigureShell"/>.</summary>
    /// <returns>A workbench owned by the form and placed on <c>ContentPanel</c> with <c>alClient</c>.</returns>
    /// <remarks>
    ///   Warning: return it with <c>Parent</c> set. For panel commands to enter the form command scope, it must be
    ///   connected to the form before panels are added.
    ///   The caller (builder) sets <c>SettingsSection</c>.
    /// </remarks>
    function  CreateWorkbench: TWorkbench; virtual;
    /// <summary>Whether to set up the workbench even if no panel is added. The default is <c>False</c>.</summary>
    /// <returns>If <c>True</c>, <see cref="BuildFrame"/> calls <see cref="CreateWorkbench"/> after
    /// <see cref="ConfigureShell"/>.</returns>
    /// <remarks>
    ///   Overridden by shells that always use the workbench (shells that put panels in the form file or add them at
    ///   run time). Such a shell does not take the old sidebar path (<see cref="BuildSidebar"/> etc.) even with no
    ///   panels.
    /// </remarks>
    function  UsesWorkbench: Boolean; virtual;
    /// <summary>Builds the toolbar buttons. Subclasses override it and fill them with ToolBar.AddButton(...).</summary>
    procedure BuildToolButtons; virtual;

    /// <summary>Declares the panel slots of the shell. Called at the very start of <see cref="BuildFrame"/>. The default
/// is an empty implementation.</summary>
    /// <param name="AShell">Builder that registers panels. Creating even one panel with <c>AShell.Panels.Add(...)</c>
    /// sets up the workbench, and the old sidebar and bottom panel (<c>BuildSidebar</c> etc.) are not created.</param>
    /// <remarks>
    ///   Warning: <c>BuildFrame</c> is called by the app constructor (or <c>CreateControls</c>): fill the app fields
    ///   needed to build panel content before that.
    ///   Warning: the builder is valid only inside this call. Do not keep it in a field.
    /// </remarks>
    procedure ConfigureShell(const AShell: IShellBuilder); virtual;

    /// <summary>Saves the sidebar width and visibility to System.Settings[layout] on exit.</summary>
    procedure DoClose(var Action: TCloseAction); override;
    /// <summary>Adjusts the window border margins: gives the toolbar and status bar the same left, right and bottom
/// margins as the content panel.</summary>
    /// <remarks>Warning: the toolbar and status bar are direct children of the form, so they do not follow the content
    ///   panel margins. Hard-coding a separate 1px would let the form background show through the gap like a line on
    ///   windows where the operating system draws the border (Win11, resizable windows).</remarks>
    procedure UpdateFrameMargins; override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>Assembles the caption bar, menu bar, toolbar, status bar and sidebars. It must be called explicitly in
    /// the constructor of the app's final form, after inherited Create (see the class documentation).</summary>
    procedure BuildFrame; virtual;

    /// <summary>
    ///   Pressing F10 or Alt (<c>SC_KEYMENU</c>) <c>opens the menu bar with the keyboard</c> instead of the Windows
    ///   system menu. The default is <c>False</c> (the previous behavior: the system menu).
    /// </summary>
    /// <remarks>
    ///   Warning: <c>a shell with a menu bar should turn it on.</c> A frameless form has no standard menu
    ///   (<c>TMenu</c>), so left as is, F10 opens the move/size/close system menu and takes over activation of our
    ///   menu.
    ///   Warning: why it is opt-in: apps using this shell currently get the system menu behavior of F10. Changing the
    ///   default would silently change their key behavior.
    ///   Warning: while there is no menu bar yet (before <see cref="BuildFrame"/>), it is passed through as before.
    /// </remarks>
    property KeyMenuActivatesMenuBar: Boolean read FKeyMenuActivatesMenuBar write SetKeyMenuActivatesMenuBar;
    /// <summary>Help button item of the caption bar. <c>Assigned</c> only when turned on with the builder's
/// <c>Caption.Help</c>.</summary>
    property HelpButton: TCaptionButtonItem read FHelpButton;
    /// <summary>Login item of the caption bar. <c>Assigned</c> only when turned on with the builder's
/// <c>Caption.Login</c>.</summary>
    /// <remarks>When the state changes outside the window (refresh or expiry of a saved login), report it with
    ///   <c>Login.SignedIn</c>/<c>SignedOut</c>, and receive changes with <c>Login.OnSignedIn</c>/<c>OnSignedOut</c>.
    ///   Replace the card with <c>Login.PopupFactory</c>.</remarks>
    property Login: TLoginCaption read FLogin;
    /// <summary>Holds the menu shown inside the caption bar. Fill in the items in <see cref="BuildMenus"/>.</summary>
    property MenuBar: TMenuBar read FMenuBar;
    /// <summary>Menu bar position: inside the caption bar (default) or one line below the caption bar.</summary>
    /// <remarks>Warning: set it before <see cref="BuildFrame"/>. Changing it after building has no effect.</remarks>
    property MenuBarPlacement: TMenuBarPlacement read FMenuBarPlacement write FMenuBarPlacement;
    /// <summary>
    ///   Whether to restore the sidebar (with a workbench, the whole docking layout) width and visibility from the
    ///   settings and record them on close. The default is <c>True</c>.
    /// </summary>
    /// <remarks>
    ///   Warning: a knob for apps where the user can turn off "save layout on exit". If <c>False</c>, the sidebar is
    ///   built with <c>default width and default visibility</c> and nothing is recorded on close.
    ///   Warning: it must be set <c>before</c> <see cref="BuildFrame"/> to affect reading too (before the derived
    ///   constructor calls <c>BuildFrame</c>).
    /// </remarks>
    property PersistSidebarLayout: Boolean read GetPersistSidebarLayout write SetPersistSidebarLayout;
    /// <summary>Settings button item of the caption bar. Created by <see cref="BuildSettingsButton"/>.</summary>
    property SettingsButton: TCaptionButtonItem read FSettingsButton;
    /// <summary>Right sidebar container. <c>The default is <c>Visible = False</c></c>
/// (<see cref="BuildRightSidebar"/>).</summary>
    property RightSidebarContainer: TPanel read FRightSidebarContainer;
    /// <summary>Panel to the left of the content where app controls are attached. <c>nil</c> when a workbench is
/// used.</summary>
    property SidebarContainer: TPanel read FSidebarContainer;
    /// <summary>Shows status panels at the bottom of the form. Fill the panels in <see cref="BuildStatusBar"/>.</summary>
    property StatusBar: TStatusBar read FStatusBar;
    /// <summary>Shows tool buttons below the caption bar. Fill the buttons in <see cref="BuildToolButtons"/>.</summary>
    property ToolBar: TToolBar read FToolBar;
    /// <summary>Panel slot workbench. <c>Assigned</c> only when at least one panel was created in
/// <see cref="ConfigureShell"/>.</summary>
    property Workbench: TWorkbench read FWorkbench;

    /// <summary>Handler to call instead of the default action (<c>THelpMode.Enter</c>) when the caption bar help button
/// is clicked.</summary>
    /// <remarks>Warning: if not assigned, it goes through the <c>same entry point</c> as Ctrl+F1. If the two paths
    /// diverged, only one would get fixed.</remarks>
    property OnCaptionHelp: TNotifyEvent read FOnCaptionHelp write FOnCaptionHelp;
  end;

resourcestring
  SMainFormSettingsButtonHint = '테마 · 언어 · 환경설정';
  SMainFormHelpButton = '도움말 버튼';
  SMainFormHelpButtonDesc = '누른 뒤 화면의 칸을 가리키면 그 칸의 설명을 보여 줍니다.';

implementation

{$REGION 'uses'}
uses
  System.SysUtils,  { EArgumentNilException }
  System.Generics.Collections,
  System.Generics.Defaults,
  Winapi.Windows,   { MulDiv — 사이드바 폭을 96dpi 논리값으로 되돌린다 }
  Vcl.Menus,        { ShortCutToText — 도움말 단추 툴팁 }
  Vcl.Help,
  Vcl.HintWindow,     { HintText }
  Vcl.ResizeGrip,
  System.Settings,
  System.CommonStrings,
  System.Lang;
{$ENDREGION}

type
  TShellPanels = class(TInterfacedObject, IShellPanels)
  private
    // 원시 포인터 — 빌더는 BuildFrame 안에서만 살고 폼이 더 오래 산다. [weak] 은 쓰지 않는다.
    FForm: TMainForm;
    FSection: string;
  public
    constructor Create(AForm: TMainForm);
    function  Add(const AId, ACaption, AIcon: string; AArea: TWorkbenchArea): TWorkbenchPanel;
    function  SettingsSection(const AValue: string): IShellPanels;
  end;

  TShellCaption = class(TInterfacedObject, IShellCaption)
  private
    // 원시 포인터 — TShellPanels 와 같은 까닭.
    FForm: TMainForm;
  public
    constructor Create(AForm: TMainForm);
    function  Help: IShellCaption;
    function  Login(const AAuthenticate: TLoginAuthenticateFunc): IShellCaption; overload;
    function  Login(ADialogClass: TLoginDialogClass): IShellCaption; overload;
  end;

  TShellBuilder = class(TInterfacedObject, IShellBuilder)
  private
    FCaption: IShellCaption;
    FPanels: IShellPanels;
  public
    constructor Create(AForm: TMainForm);
    function  Caption: IShellCaption;
    function  Panels: IShellPanels;
  end;

{$REGION 'TShellPanels'}
constructor TShellPanels.Create(AForm: TMainForm);
begin
  inherited Create;
  FForm := AForm;
  FSection := 'layout';
end;

function TShellPanels.Add(const AId, ACaption, AIcon: string; AArea: TWorkbenchArea): TWorkbenchPanel;
begin
  if not Assigned(FForm.FWorkbench) then
  begin
    FForm.FWorkbench := FForm.CreateWorkbench;
    FForm.FWorkbench.SettingsSection := FSection;
  end;

  Result := FForm.FWorkbench.AddPanel(AId, ACaption, AIcon, AArea);
end;

function TShellPanels.SettingsSection(const AValue: string): IShellPanels;
begin
  FSection := AValue;
  if Assigned(FForm.FWorkbench) then
  begin
    FForm.FWorkbench.SettingsSection := AValue;
  end;

  Result := Self;
end;
{$ENDREGION}

{$REGION 'TShellCaption'}
constructor TShellCaption.Create(AForm: TMainForm);
begin
  inherited Create;
  FForm := AForm;
end;

function TShellCaption.Help: IShellCaption;
begin
  // 주의: 여기서 단추를 만들지 않는다 — 빌더는 BuildFrame 맨 앞이라 설정 단추가 아직 없고,
  //   먼저 올리면 「?」 가 톱니 오른쪽에 선다. 표시만 해 두고 BuildFrame 이 차례대로 짓는다.
  FForm.FShowHelpButton := True;
  Result := Self;
end;

function TShellCaption.Login(const AAuthenticate: TLoginAuthenticateFunc): IShellCaption;
begin
  // 주의: 확인 손이 없는 기본 창은 여기서 막는다 — 단추를 만드는 BuildFrame 까지 가면 원인 자리가 흐려진다.
  if not Assigned(AAuthenticate) then
  begin
    raise EArgumentNilException.Create(SRes(@SLoginAuthenticateMissing));
  end;

  FForm.FShowLogin := True;
  FForm.FLoginDialogClass := TPasswordLoginDialog;
  FForm.FLoginAuthenticate := AAuthenticate;
  Result := Self;
end;

function TShellCaption.Login(ADialogClass: TLoginDialogClass): IShellCaption;
begin
  if not Assigned(ADialogClass) then
  begin
    raise EArgumentNilException.Create(SRes(@SLoginDialogClassMissing));
  end;

  FForm.FShowLogin := True;
  FForm.FLoginDialogClass := ADialogClass;
  FForm.FLoginAuthenticate := nil;
  Result := Self;
end;
{$ENDREGION}

{$REGION 'TShellBuilder'}
constructor TShellBuilder.Create(AForm: TMainForm);
begin
  inherited Create;
  FCaption := TShellCaption.Create(AForm);
  FPanels := TShellPanels.Create(AForm);
end;

function TShellBuilder.Caption: IShellCaption;
begin
  Result := FCaption;
end;

function TShellBuilder.Panels: IShellPanels;
begin
  Result := FPanels;
end;
{$ENDREGION}

{$REGION 'TMainForm'}
constructor TMainForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  // 창 위치 영속화 opt-in — TFramelessForm 의 Load/SaveWindowPosition 기구가 켜진다(리뷰 I4).
  // 폼 파일은 inherited 안에서 이미 읽었다 — 거기서 정한 이름은 그대로 둔다.
  if PositionKey = '' then
    PositionKey := 'main';
end;

procedure TMainForm.CMShowingChanged(var AMessage: TMessage);
begin
  inherited;

  // 주의: inherited 뒤라야 한다 — VCL 은 자식에게 먼저 알리고 폼의 Showing 은 그 뒤에 선다.
  //   그 사이 판들이 잰 보임은 「안 보임」으로 굳어 있으므로 여기서 다시 잰다.
  // 파괴 중에는 워크벤치가 먼저 해제됐을 수 있다 — FWorkbench 는 해제를 통지받지 않는다.
  if Assigned(FWorkbench) and not (csDestroying in ComponentState) then
  begin
    FWorkbench.RecheckShown;
  end;
end;

function TMainForm.GetPersistSidebarLayout: Boolean;
begin
  Result := not FSkipSidebarLayout;
end;

procedure TMainForm.HelpButtonClick(ASender: TObject);
begin
  DoCaptionHelp;
end;

procedure TMainForm.SetPersistSidebarLayout(AValue: Boolean);
begin
  FSkipSidebarLayout := not AValue;
end;

procedure TMainForm.UpdateFrameMargins;
begin
  inherited;

  if ContentPanel = nil then
  begin
    Exit;
  end;

  var LMargins := ContentPanel.Margins;

  if Assigned(FToolBar) then
  begin
    FToolBar.Margins.SetBounds(LMargins.Left, 0, LMargins.Right, 0);
  end;

  if Assigned(FStatusBar) then
  begin
    FStatusBar.Margins.SetBounds(LMargins.Left, 0, LMargins.Right, LMargins.Bottom);
  end;
end;

procedure TMainForm.SetKeyMenuActivatesMenuBar(AValue: Boolean);
begin
  FKeyMenuActivatesMenuBar := AValue;

  if Assigned(FMenuBar) then
  begin
    FMenuBar.KeyboardActivation := AValue;
  end;
end;

procedure TMainForm.WMSysCommand(var AMsg: TWMSysCommand);
begin
  { 주의: 하위 4비트는 시스템 내부 플래그라 $FFF0 으로 가린 뒤 비교한다. }
  if FKeyMenuActivatesMenuBar and Assigned(FMenuBar) and ((AMsg.CmdType and $FFF0) = SC_KEYMENU) then
  begin
    FMenuBar.ActivateKeyboard;
    AMsg.Result := 0;

    Exit;
  end;

  inherited;
end;

function TMainForm.ReadLayoutSize(const AKey: string; ADefault96: Integer): Integer;
begin
  Result := Sc(TAppConfig.Default.ReadInteger('layout.' + AKey, ADefault96));
end;

procedure TMainForm.WriteLayoutSize(const AKey: string; APhysical: Integer);
begin
  TAppConfig.Default.WriteInteger('layout.' + AKey, MulDiv(APhysical, 96, CurrentPPI));
end;

function TMainForm.CreateStatusBar: TStatusBar;
begin
  Result := TStatusBar.Create(Self);
  Result.Parent := Self;
end;

function TMainForm.CreateMenuBar: TMenuBar;
begin
  Result := TMenuBar.Create(Self);
  if FMenuBarPlacement = mbpBelowCaption then
  begin
    Result.Parent := Self;
  end
  else
  begin
    Result.Parent := CaptionBar;
  end;
end;

function TMainForm.CreateToolBars: TToolBar;
begin
  // 폼 직계 자식, 캡션바 아래(alTop). alTop 이므로 Top 은 VCL 이 자동 배치.
  Result := TToolBar.Create(Self);
  Result.Parent := Self;
  Result.Align := alTop;
  Result.AlignWithMargins := True;
  Result.Height := Sc(34);
  Result.TopLine := True;
end;

function TMainForm.CreateWorkbench: TWorkbench;
begin
  // 주의: Parent 가 걸린 뒤에 AddPanel 을 불러야 명령이 폼에 등록된다(전역 관리자로 새지 않는다).
  Result := ContentPanel.AddControl<TWorkbench>('wbMain', '', alClient);
end;

function TMainForm.UsesWorkbench: Boolean;
begin
  Result := False;
end;

procedure TMainForm.BuildBottomPanel;
begin
  // 기본 빈 구현 — 하위 클래스가 오버라이드
end;

procedure TMainForm.ConfigureShell(const AShell: IShellBuilder);
begin
  // 기본 빈 구현 — 하위 클래스가 오버라이드
end;

procedure TMainForm.BuildFrame;
begin
  // 맨 앞이다 — 판이 있는지에 따라 아래의 옛 사이드바 경로를 건너뛴다.
  ConfigureShell(TShellBuilder.Create(Self));
  if not Assigned(FWorkbench) and UsesWorkbench then
  begin
    FWorkbench := CreateWorkbench;
  end;

  DisableAlign;
  try
    // 1) 메뉴바 — 캡션바 자식
    FMenuBar := CreateMenuBar;
    { 주의: 메뉴바의 Alt·F10 활성화는 이 셸의 옵트인 값을 따른다 — 기본(꺼짐)이면 F10 은 종전대로 시스템 메뉴다. }
    FMenuBar.KeyboardActivation := FKeyMenuActivatesMenuBar;
    if FMenuBarPlacement = mbpBelowCaption then
    begin
      // 캡션바 아래 한 줄 — 폼 폭을 다 쓰므로 가운데 맞춤·폭 한도가 필요 없다. 자리는 툴바를 지은 뒤 잡는다.
      FMenuBar.Parent := Self;
      FMenuBar.Align := alTop;
      FMenuBar.Top := CaptionBar.BoundsRect.Bottom;
      BuildMenus;
    end
    else
    begin
      FMenuBar.SetBounds(CaptionBar.BtnMenu.Width, 0, Sc(500), CaptionBar.Height);
      //* akBottom 을 걸지 않는다 — 메뉴바가 자기 높이를 다시 넣으므로 늘어나지 않고,
      //   앵커만 남아 「늘어나 있다」는 착각을 준다. 자리는 CenterMenuBar 가 잡는다.
      FMenuBar.Anchors := [akLeft, akTop];
      //* 둘 다 건다 — 글꼴·배율이 바뀌면 <b>메뉴바 높이</b>가 바뀌기도 하고 <b>캡션바 높이</b>가
      //   바뀌기도 한다. 한쪽만 걸면 그쪽만 안 움직인 경우에 다시 위로 붙는다.
      FMenuBar.OnResize := MenuBarResized;
      CaptionBar.OnResize := MenuBarResized;
      BuildMenus;
      CenterMenuBar;
    end;

    // 1-2) 설정 버튼 — 캡션바 오른쪽 끝(시스템 버튼 왼쪽)
    BuildSettingsButton;

    // 1-3) 도움말 버튼 — 설정 버튼 왼쪽
    if FShowHelpButton then
    begin
      BuildHelpButton;
    end;

    // 1-4) 로그인 단추 — 「?」 왼쪽
    if FShowLogin then
    begin
      BuildLoginButton;
    end;

    // 2) 툴바 — CreateToolBars 가 줄을 만들고 주 툴바를 돌려준다.
    FToolBar := CreateToolBars;
    if Assigned(FToolBar) then
    begin
      BuildToolButtons;
    end;

    // 3) 상태바 — 폼 직계 자식, 생성자가 Align:=alBottom 을 자동 설정
    FStatusBar := CreateStatusBar;
    FStatusBar.AlignWithMargins := True;
    // 툴바·상태바의 여백은 창 테두리 방식에 따라 UpdateFrameMargins 가 정한다(콘텐츠 패널과 같게).
    UpdateFrameMargins;
    BuildStatusBar;

    if not Assigned(FWorkbench) then
    begin
      // 3-2) 아래쪽 판 — 사이드바보다 먼저라야 창 폭 전체를 차지한다
      BuildBottomPanel;

      // 4) 사이드바 — ContentPanel(TFramelessForm 이 자동 생성) 의 좌·우측 자식
      //* 주의: 둘 다 <b>본문(alClient)보다 먼저</b>다 — VCL 은 Align 형제를 선언 순서로 세우므로,
      //   본문이 먼저 서면 남은 자리가 없어 사이드바가 그 위를 덮는다.
      BuildSidebar;
      BuildRightSidebar;
    end;

    if FMenuBarPlacement = mbpBelowCaption then
    begin
      PlaceMenuBarBelowCaption;
    end;
  finally
    EnableAlign;
  end;

  { 주의: 배치를 남기지 않기로 했으면 읽지도 않는다 — 저장본을 읽으면 끈 뒤에도 옛 배치가 돌아오고, 첫 기동에는
    LoadLayout 이 기본 배치를 곧바로 저장했다. }
  if Assigned(FWorkbench) then
  begin
    if PersistSidebarLayout then
    begin
      FWorkbench.LoadLayout;
    end
    else
    begin
      FWorkbench.ResetLayout;
    end;
  end;
end;

procedure TMainForm.BuildHelpButton;
begin
  FHelpButton := CaptionButtons.Add('', 'help');
  FHelpButton.Align := cbaRight;
  FHelpButton.Hint := HintText(SRes(@SMainFormHelpButton), SRes(@SMainFormHelpButtonDesc),
    ShortCutToText(THelpMode.ShortCut));
  FHelpButton.AccessibleName := SRes(@SMainFormHelpButton);
  FHelpButton.OnClick := HelpButtonClick;
end;

procedure TMainForm.BuildLoginButton;
begin
  FLogin := TLoginCaption.Create(Self, FLoginDialogClass, FLoginAuthenticate);
end;

procedure TMainForm.BuildMenus;
begin
  // 기본 빈 구현 — 하위 클래스가 오버라이드
end;

procedure TMainForm.DoCaptionHelp;
begin
  if Assigned(FOnCaptionHelp) then
  begin
    FOnCaptionHelp(Self);

    Exit;
  end;

  THelpMode.Enter;
end;

procedure TMainForm.BuildSettingsButton;
begin
  FSettingsButton := CaptionButtons.Add('', 'settings', caSettings);
  FSettingsButton.Align := cbaRight;
  //* 아이콘만 있는 버튼이라 힌트가 <b>필수</b>다 — 없으면 스크린리더가 "버튼"이라고만 읽고,
  //   눈으로 보는 사람도 톱니가 무엇을 여는지 눌러 봐야 안다.
  FSettingsButton.Hint := SRes(@SMainFormSettingsButtonHint);
  FSettingsButton.AccessibleName := SRes(@SCommonSettings);
end;

{ 캡션바 바로 아래에 메뉴바를, 그 아래에 다른 위쪽 줄(툴바 밴드 등)을 원래 차례대로 둔다.
  주의: VCL 은 alTop 형제를 Top 순서로 쌓는다 — .dfm 에 놓인 툴바가 메뉴바보다 작은 Top 을 가지면 메뉴바
  위로 올라간다. 그래서 메뉴바 아래로 하나씩 밀어 순서를 못 박는다. }
procedure TMainForm.PlaceMenuBarBelowCaption;
begin
  var LTop := CaptionBar.BoundsRect.Bottom;
  FMenuBar.Top := LTop;
  LTop := LTop + FMenuBar.Height;
  var LBars := TList<TControl>.Create;
  try
    for var I := 0 to ControlCount - 1 do
    begin
      var LControl := Controls[I];
      if (LControl.Align = alTop) and (LControl <> FMenuBar) and (LControl <> CaptionBar) then
      begin
        LBars.Add(LControl);
      end;
    end;

    LBars.Sort(TComparer<TControl>.Construct(
      function(const A, B: TControl): Integer
      begin
        Result := A.Top - B.Top;
      end));
    for var LControl in LBars do
    begin
      LTop := LTop + 1;
      LControl.Top := LTop;
      LTop := LTop + LControl.Height;
    end;
  finally
    LBars.Free;
  end;
end;

procedure TMainForm.CenterMenuBar;
begin
  if not Assigned(FMenuBar) or not Assigned(CaptionBar) or (FMenuBarPlacement = mbpBelowCaption) then
  begin
    Exit;
  end;

  var LTop := (CaptionBar.Height - FMenuBar.Height) div 2;
  if LTop < 0 then
  begin
    LTop := 0;
  end;

  if FMenuBar.Top <> LTop then
  begin
    FMenuBar.Top := LTop;
  end;
  { 주의: <b>메뉴바가 오른쪽 단추 밑으로 들어가지 않게 폭 한도를 준다</b> — 창이 좁으면 메뉴바가
    뒤쪽 메뉴를 「»」 뒤로 숨긴다(TMenuBar.MaxWidth). 왼쪽 자리(Left)를 바꾸는 앱은 그 뒤에 이것을 불러야 맞는 폭이 나온다.
    주의: 0 이 되면 「제한 없음」이 되므로 1 이상으로 둔다. }
  var LMaxW := CaptionBar.ContentRight - FMenuBar.Left - Sc(8);
  if LMaxW < 1 then
  begin
    LMaxW := 1;
  end;

  FMenuBar.MaxWidth := LMaxW;
end;

procedure TMainForm.MenuBarResized(ASender: TObject);
begin
  CenterMenuBar;

  { 제목은 메뉴바의 뒤에서 시작한다(TCaptionBar.TitleRect) — 메뉴바의 폭이 바뀌면 제목도 다시 그린다. }
  CaptionBar.Invalidate;
end;

function TMainForm.CreateSidebarContainer(AAlign: TAlign;
  const AWidthKey, AVisibleKey: string; ADefaultWidth: Integer;
  ADefaultVisible: Boolean): TPanel;
begin
  Result := TPanel.Create(Self);
  Result.Parent := ContentPanel;
  Result.Align := AAlign;

  { 주의: <b>설정에 적힌 폭은 96dpi 논리값이다</b>(기본값 220 도 논리값). 픽셀을 그대로
    저장·복원하면 200% 에서 사이드바가 <b>절반 폭</b>으로 열리고, 배율이 다른 화면을 오가며
    저장·복원을 되풀이할 때마다 폭이 계속 줄거나 는다.
    주의: 예외는 아래 그립 폭 하나다 — 그것은 크기가 아니라 <b>선 굵기</b>라 물리 1px 로 둔다(그 자리 주석). }
  if not FSkipSidebarLayout then
  begin
    Result.Width := ReadLayoutSize(AWidthKey, ADefaultWidth);
    Result.Visible := TAppConfig.Default.ReadBool('layout.' + AVisibleKey, ADefaultVisible);
  end
  else
  begin
    Result.Width := Sc(ADefaultWidth);
    Result.Visible := ADefaultVisible;
  end;

  var LGrip := TResizeGrip.Create(Self);
  LGrip.Parent := Result;

  { 주의: 그립은 <b>바깥쪽 가장자리</b>에 선다 — 왼쪽 판이면 오른쪽 변, 오른쪽 판이면 왼쪽 변.
    끄는 방향의 부호는 그립이 부모의 <c>Align</c> 을 보고 스스로 정한다. }
  if AAlign = alRight then
  begin
    LGrip.Align := alLeft;
  end
  else
  begin
    LGrip.Align := alRight;
  end;

  // 주의: 폭은 선 하나다 — 잡는 범위는 그립의 HitExtent(양쪽 3px)가 마우스 훅으로 넓힌다.
  //   4px 띠로 두면 줄마다 색이 다른 이웃(회색 제목 줄·흰 목록)과 어긋나 경계가 둘로 갈라져 보였다.
  //   주의: Sc 를 씌우지 않는다 — 이웃 테두리가 모두 물리 1px 이라 배율대로 키우면 이 선만 두꺼워 보인다.
  LGrip.Width := 1;

  { 주의: 한계는 <b>96DPI 논리값 그대로</b> 준다 — 손잡이가 쓰는 자리에서 스스로 <c>Sc()</c> 를
    입힌다(<c>TResizeGrip.MinSize</c> 설명). 여기서 또 <c>Sc()</c> 를 씌우면 배율을 <b>두 번</b>
    입어 200% 에서 최소 폭이 논리 300 이 된다.
    주의: <c>TSplitter.MinSize</c> 는 반대로 <b>물리 픽셀</b>이다 — 두 컨트롤을 헷갈리지 말 것. }
  LGrip.MinSize := 150;
  LGrip.MaxSize := 500;
end;

procedure TMainForm.SaveSidebarState(APanel: TPanel;
  const AWidthKey, AVisibleKey: string);
begin
  if not Assigned(APanel) or FSkipSidebarLayout then
  begin
    Exit;
  end;

  { 주의: <b>96dpi 논리값으로 되돌려 적는다</b> — 읽는 쪽이 <c>Sc</c> 로 올리므로 여기서
    내리지 않으면 배율이 100%가 아닌 화면에서 <b>켤 때마다 폭이 불어난다</b>. }
  WriteLayoutSize(AWidthKey, APanel.Width);
  TAppConfig.Default.WriteBool('layout.' + AVisibleKey, APanel.Visible);
end;

procedure TMainForm.BuildSidebar;
begin
  FSidebarContainer := CreateSidebarContainer(alLeft,
    'sidebarWidth', 'sidebarVisible', 220, True);
end;

procedure TMainForm.BuildRightSidebar;
begin
  FRightSidebarContainer := CreateSidebarContainer(alRight,
    'rightSidebarWidth', 'rightSidebarVisible', 260, False);
end;

procedure TMainForm.BuildStatusBar;
begin
  // 기본 빈 구현 — 하위 클래스가 오버라이드
end;

procedure TMainForm.BuildToolButtons;
begin
  // 기본 빈 구현 — 하위 클래스가 오버라이드
end;

procedure TMainForm.DoClose(var Action: TCloseAction);
begin
  // 사이드바 폭/표시 영속화(리뷰 I4 — 읽기만 하고 안 쓰면 매 실행 리셋되던 문제 해소).
  if Assigned(FWorkbench) then
  begin
    if PersistSidebarLayout then
    begin
      FWorkbench.SaveLayout;
    end;
  end
  else
  begin
    SaveSidebarState(FSidebarContainer, 'sidebarWidth', 'sidebarVisible');
    SaveSidebarState(FRightSidebarContainer, 'rightSidebarWidth', 'rightSidebarVisible');
  end;

  inherited;
end;
{$ENDREGION}

var
  MainFormResStrings: array[0..2] of TResStringItem;

initialization
  MainFormResStrings[0].Res := @SMainFormSettingsButtonHint; MainFormResStrings[0].Name := 'SMainFormSettingsButtonHint';
  MainFormResStrings[1].Res := @SMainFormHelpButton; MainFormResStrings[1].Name := 'SMainFormHelpButton';
  MainFormResStrings[2].Res := @SMainFormHelpButtonDesc; MainFormResStrings[2].Name := 'SMainFormHelpButtonDesc';
  RegisterLangStrings('Vcl.MainForm', MainFormResStrings);

finalization
  UnregisterLangStrings(MainFormResStrings);

end.
