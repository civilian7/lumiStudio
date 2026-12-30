/// <summary>
///   Contracts of the shell chrome services: commands, menu, toolbar, status bar, palette, settings, theme,
///   notifications.
/// </summary>
/// <remarks>
///   <para>An add-on obtains them like <c>TShell.Get&lt;ICommandServices&gt;</c>. All methods that put something in
///   return <c>IContribution</c>, and when an add-on is unloaded the shell removes its ones in reverse order.</para>
///   <para>Warning: does not use VCL: contracts that need controls, such as panes and views, are in
///   <c>AppShell.Api.Vcl</c> (the vclshell package).</para>
///   <para>Warning: version rule: published GUIDs and method order are not changed. To extend, make <c>I…2</c> (see
///   <c>AppShell.Api</c>).</para>
/// </remarks>
unit AppShell.Api.Services;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.UITypes,
  System.Value,
  AppShell.Intf,
  AppShell.Api.Contrib;
{$ENDREGION}

const
  /// <summary>Standard status panel: texts and command hints (stretches).</summary>
  STATUS_MESSAGE = 'shell.message';
  /// <summary>Standard status panel: logged-in user and role.</summary>
  STATUS_USER = 'shell.user';
  /// <summary>Standard status panel: server connection and offline.</summary>
  STATUS_SERVER = 'shell.server';
  /// <summary>Standard status panel: progress of package downloads and asynchronous commands.</summary>
  STATUS_PROGRESS = 'shell.progress';
  /// <summary>Standard status panel: app zoom.</summary>
  STATUS_ZOOM = 'shell.zoom';

type
  /// <summary>Shell command definition: shared by menu, toolbar, shortcut and palette.</summary>
  TCommandDef = record
    /// <summary>Command ID (a dot-separated name such as <c>hello.toggle</c>). Case-insensitive.</summary>
    Id: string;
    /// <summary>Display name.</summary>
    Caption: string;
    /// <summary>SVG icon registry name. No icon if empty.</summary>
    Icon: string;
    /// <summary>Default shortcut (<c>Ctrl+Alt+H</c>). If it clashes with an app or user key, the app or user side
/// wins.</summary>
    Shortcut: string;
    /// <summary>Category for grouping in the palette and keymap editor.</summary>
    Category: string;
    /// <summary>Tooltip description.</summary>
    Hint: string;
    /// <summary>Creates a definition.</summary>
    class function Make(const AId, ACaption: string; const AIcon: string = '';
      const AShortcut: string = ''): TCommandDef; static;
  end;

  /// <summary>Runs a command and answers its state: implemented by the add-on.</summary>
  ICommandHandler = interface
    ['{A8EBD2F6-576F-4E30-886D-014C8B6E531E}']
    /// <summary>Runs the command.</summary>
    /// <param name="ACommandId">ID of the command to run (one handler can take several commands).</param>
    /// <param name="AParams">Parameters. nil if none.</param>
    procedure Execute(const ACommandId: string; const AParams: IValue);
    /// <summary>Whether it can run now. Called on every idle, so answer cheaply.</summary>
    function  IsEnabled(const ACommandId: string): Boolean;
    /// <summary>Checked mark (toggle commands).</summary>
    function  IsChecked(const ACommandId: string): Boolean;
  end;

  /// <summary>Command handler made from closures.</summary>
  TShellCommandHandler = class(TInterfacedObject, ICommandHandler)
  strict private
    FChecked: TFunc<Boolean>;
    FEnabled: TFunc<Boolean>;
    FExecute: TProc;
  public
    /// <summary>Creates the handler.</summary>
    /// <param name="AExecute">What to run.</param>
    /// <param name="AEnabled">Whether it is available. Always True if nil.</param>
    /// <param name="AChecked">Whether it is checked. Always False if nil.</param>
    constructor Create(const AExecute: TProc; const AEnabled: TFunc<Boolean> = nil;
      const AChecked: TFunc<Boolean> = nil);
    /// <summary>Calls the run procedure given to the constructor.</summary>
    procedure Execute(const ACommandId: string; const AParams: IValue);
    /// <summary>Calls the check given to the constructor. True if none.</summary>
    function  IsEnabled(const ACommandId: string): Boolean;
    /// <summary>Calls the check given to the constructor. False if none.</summary>
    function  IsChecked(const ACommandId: string): Boolean;
  end;

  /// <summary>Receives changes of the command list.</summary>
  ICommandNotifier = interface(INotifier)
    ['{E251FBD3-D858-484E-9562-7300301004FC}']
    /// <summary>A command was added.</summary>
    procedure CommandAdded(const ACommandId: string);
    /// <summary>A command was removed (its contribution undone).</summary>
    procedure CommandRemoved(const ACommandId: string);
    /// <summary>Right before running a command.</summary>
    procedure BeforeExecute(const ACommandId: string);
    /// <summary>After running a command (called even if the handler raised an exception).</summary>
    procedure AfterExecute(const ACommandId: string);
  end;

  /// <summary>Shell commands: the one set shared by menu, toolbar, shortcuts and palette (floating windows use the same
/// too).</summary>
  ICommandServices = interface
    ['{05DC587D-1AD0-4A7C-B914-DCBD5806CA35}']
    /// <summary>Adds a command. If the same ID exists, the later one wins, and undoing it brings the earlier one
/// back.</summary>
    function  Add(const ADef: TCommandDef; const AHandler: ICommandHandler): IContribution;
    /// <summary>Runs a command. False if it does not exist or is disabled (including by permission).</summary>
    function  Execute(const ACommandId: string; const AParams: IValue = nil): Boolean;
    /// <summary>Finds a command definition.</summary>
    function  Find(const ACommandId: string; out ADef: TCommandDef): Boolean;
    /// <summary>Registered command IDs.</summary>
    function  Ids: TArray<string>;
    /// <summary>Subscribes to notifications and returns the number.</summary>
    function  AddNotifier(const ANotifier: ICommandNotifier): Integer;
    /// <summary>Releases the subscription of that number.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

  /// <summary>Item put into a menu slot.</summary>
  TMenuContribution = record
    /// <summary>ID of the command to run. Empty for a separator.</summary>
    CommandId: string;
    /// <summary>Display name. If empty, the command's name is used.</summary>
    Caption: string;
    /// <summary>Sort order within the slot (smaller comes first).</summary>
    Order: Integer;
    /// <summary>Puts a separator automatically between different groups.</summary>
    Group: string;
    /// <summary>Whether it is a separator.</summary>
    IsSeparator: Boolean;
    /// <summary>Creates a command item.</summary>
    class function ForCommand(const ACommandId: string; AOrder: Integer = 0;
      const AGroup: string = ''): TMenuContribution; static;
    /// <summary>Creates a separator.</summary>
    class function Separator(AOrder: Integer = 0): TMenuContribution; static;
  end;

  /// <summary>Menu: an add-on puts items only into <b>slots</b> the app placed (the server decides the place of business
/// items).</summary>
  IMenuServices = interface
    ['{C732ED96-50EB-4892-9F5F-6F3358A72E87}']
    /// <summary>Puts an item into a slot. For a missing slot, it is not inserted, and a token that logged a warning is
/// returned.</summary>
    /// <param name="ASlot">Slot path (<c>view/plugin-slot</c>).</param>
    /// <param name="AItem">Item to insert.</param>
    function  AddItem(const ASlot: string; const AItem: TMenuContribution): IContribution;
    /// <summary>Slot paths the app placed.</summary>
    function  Slots: TArray<string>;
    /// <summary>Rebuilds the menu (deferred: at the next idle).</summary>
    procedure Rebuild;
  end;

  /// <summary>Toolbar: bands and command buttons.</summary>
  IToolbarServices = interface
    ['{3AAD5E5A-5041-4B6D-9460-389762E758E2}']
    /// <summary>Adds a band. If the same ID exists, that band is shared.</summary>
    function  AddBand(const ABandId, ACaption: string): IContribution;
    /// <summary>Adds a command button to a band.</summary>
    /// <param name="ABandId">Band to put it in.</param>
    /// <param name="ACommandId">Command the button runs.</param>
    /// <param name="AOrder">Sort order within the band.</param>
    /// <param name="AShowText">Whether to show the text next to the icon.</param>
    function  AddButton(const ABandId, ACommandId: string; AOrder: Integer = 0;
      AShowText: Boolean = False): IContribution;
    /// <summary>Band IDs.</summary>
    function  Bands: TArray<string>;
  end;

  /// <summary>Status bar: standard panels (<c>STATUS_*</c>) and add-on panels.</summary>
  IStatusServices = interface
    ['{2A694442-4422-4284-BE3F-C67112B31E6A}']
    /// <summary>Adds a panel.</summary>
    /// <param name="APanelId">Panel ID.</param>
    /// <param name="AAlignment">Text alignment.</param>
    /// <param name="AWidth">Width (96dpi logical value). If 0, fills the remaining space.</param>
    /// <param name="AMinWidth">Minimum width (96dpi logical value).</param>
    function  AddPanel(const APanelId: string; AAlignment: TAlignment; AWidth: Integer;
      AMinWidth: Integer = 0): IContribution;
    /// <summary>Changes the panel text. Does nothing for a missing panel.</summary>
    procedure SetText(const APanelId, AText: string);
    /// <summary>Shows a progress bar in the panel. If <c>AMax</c> is 0, hides the bar.</summary>
    procedure SetProgress(const APanelId: string; APosition, AMax: Integer);
    /// <summary>Panel IDs (including standard ones).</summary>
    function  Panels: TArray<string>;
  end;

  /// <summary>One item of the command palette.</summary>
  TPaletteItem = record
    /// <summary>ID unique within the provider.</summary>
    Id: string;
    /// <summary>Display name. The text the palette compares with the search term: initial consonants ('ㅍㅇ'), mixed input
/// ('파ㅇ'), scattered Latin letter search.</summary>
    Caption: string;
    /// <summary>Description shown faintly after the name (code, path). Cut with an ellipsis (…) if space is
/// short.</summary>
    /// <remarks>Warning: it is only shown: the palette compares only <c>Caption</c> with the search term.</remarks>
    Detail: string;
    /// <summary>SVG icon name.</summary>
    Icon: string;
    /// <summary>Creates an item.</summary>
    class function Make(const AId, ACaption: string; const ADetail: string = '';
      const AIcon: string = ''): TPaletteItem; static;
  end;

  /// <summary>Supplies items to the palette (recent screens, open screens, add-on data and so on).</summary>
  IPaletteProvider = interface
    ['{920C7136-FE11-47EE-A2D0-3A97BFCCFC3A}']
    /// <summary>Category name: shown as a classification on the right of the item.</summary>
    function  Name: string;
    /// <summary>Items matching the search term. Default items for an empty term.</summary>
    /// <param name="AQuery">Text the user typed.</param>
    /// <param name="AMaxCount">Maximum number to return.</param>
    /// <remarks>
    ///   Warning: the palette filters the returned items once more by <c>Caption</c> (initial consonant and scattered
    ///   search, <c>System.Hangul.HangulFuzzyMatch</c>). So there is no need to expand initial consonants here: you may
    ///   return plenty of candidates regardless of the term. Conversely, items that matched only by <c>Detail</c> (code
    ///   and so on) do not appear in the palette.
    /// </remarks>
    function  Search(const AQuery: string; AMaxCount: Integer): TArray<TPaletteItem>;
    /// <summary>An item was chosen.</summary>
    procedure Invoke(const AItem: TPaletteItem);
  end;

  /// <summary>Command palette.</summary>
  IPaletteServices = interface
    ['{2A8D2000-5478-4212-AAAF-B1EC59A2F559}']
    /// <summary>Adds a provider.</summary>
    function  AddProvider(const AProvider: IPaletteProvider): IContribution;
    /// <summary>Shows the palette.</summary>
    /// <param name="AQuery">Search term to put in at first.</param>
    procedure Show(const AQuery: string = '');
  end;

  /// <summary>Settings: an add-on uses only its own section (<c>addon.&lt;id&gt;</c>).</summary>
  /// <remarks>Warning: do not put in personal information: the settings file stays in plain text in the user
  /// folder.</remarks>
  ISettingsServices = interface
    ['{DA5C411D-2612-4433-B4AC-E75EF968118D}']
    /// <summary>Settings section name of the add-on.</summary>
    function  SectionFor(const AAddOnId: string): string;
    /// <summary>Reads a string value. <c>ADefault</c> if missing.</summary>
    function  ReadString(const ASection, AKey: string; const ADefault: string = ''): string;
    /// <summary>Writes a string value.</summary>
    procedure WriteString(const ASection, AKey, AValue: string);
    /// <summary>Reads an integer value. <c>ADefault</c> if missing or not an integer.</summary>
    function  ReadInteger(const ASection, AKey: string; ADefault: Integer = 0): Integer;
    /// <summary>Writes an integer value.</summary>
    procedure WriteInteger(const ASection, AKey: string; AValue: Integer);
    /// <summary>Reads a Boolean value. <c>ADefault</c> if missing.</summary>
    function  ReadBool(const ASection, AKey: string; ADefault: Boolean = False): Boolean;
    /// <summary>Writes a Boolean value.</summary>
    procedure WriteBool(const ASection, AKey: string; AValue: Boolean);
  end;

  /// <summary>Receives that the theme changed.</summary>
  IThemeNotifier = interface(INotifier)
    ['{D9FBB4BC-5377-4988-AF61-2AB2C0870DC5}']
    /// <summary>The theme changed (after broadcasting to all host windows).</summary>
    procedure ThemeChanged(const AThemeName: string);
  end;

  /// <summary>Theme: name and color tokens.</summary>
  IThemeServices = interface
    ['{48EAC767-7CF1-4B43-A930-AA3BFF37FD7D}']
    /// <summary>Current theme name.</summary>
    function  ThemeName: string;
    /// <summary>Whether it is a dark theme.</summary>
    function  IsDark: Boolean;
    /// <summary>Current color of a color token (<c>surface</c>, <c>accent</c> …). <c>ADefault</c> for an unknown
/// token.</summary>
    function  Color(const AToken: string; ADefault: TColor): TColor;
    /// <summary>Subscribes to notifications and returns the number.</summary>
    function  AddNotifier(const ANotifier: IThemeNotifier): Integer;
    /// <summary>Releases the subscription of that number.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

  /// <summary>User notifications: toasts and info bars on screens.</summary>
  INotificationServices = interface
    ['{40248E1E-8F3C-45ED-A8F0-678CE1D60E14}']
    /// <summary>Shows a toast.</summary>
    /// <param name="AText">Text.</param>
    /// <param name="AKind">Kind.</param>
    /// <param name="ATimeoutMs">Time until it closes automatically. If 0, the shell default.</param>
    procedure Toast(const AText: string; AKind: TNotifyKind = nkInfo; ATimeoutMs: Integer = 0);
    /// <summary>Shows an info bar over a screen. Undoing the token closes it.</summary>
    /// <param name="AScreenInstance">Screen instance ID. If 0, the active screen.</param>
    /// <param name="AText">Text.</param>
    /// <param name="AKind">Kind.</param>
    /// <param name="AActionCaption">Button text. No button if empty.</param>
    /// <param name="AActionCommand">ID of the command the button runs.</param>
    function  InfoBar(AScreenInstance: Integer; const AText: string; AKind: TNotifyKind;
      const AActionCaption: string = ''; const AActionCommand: string = ''): IContribution;
  end;

  /// <summary>Place of a sidebar pane.</summary>
  TPageArea = (
    spaLeft,
    spaRight,
    spaBottom
  );

  /// <summary>Definition of a sidebar pane or settings page (the factory that makes the view is in
/// <c>AppShell.Api.Vcl</c>).</summary>
  TPageDef = record
    /// <summary>Pane ID. Key for saving the layout.</summary>
    Id: string;
    /// <summary>Pane title.</summary>
    Caption: string;
    /// <summary>SVG icon name shown in the icon strip (rail).</summary>
    Icon: string;
    /// <summary>Place it is first put.</summary>
    Area: TPageArea;
    /// <summary>Sort order within the same place.</summary>
    Order: Integer;
    /// <summary>Creates a definition.</summary>
    class function Make(const AId, ACaption, AIcon: string; AArea: TPageArea;
      AOrder: Integer = 0): TPageDef; static;
  end;

implementation

{$REGION 'TCommandDef'}

class function TCommandDef.Make(const AId, ACaption, AIcon, AShortcut: string): TCommandDef;
begin
  Result := Default(TCommandDef);
  Result.Id := AId;
  Result.Caption := ACaption;
  Result.Icon := AIcon;
  Result.Shortcut := AShortcut;
end;

{$ENDREGION}

{$REGION 'TShellCommandHandler'}

constructor TShellCommandHandler.Create(const AExecute: TProc; const AEnabled, AChecked: TFunc<Boolean>);
begin
  inherited Create;
  FExecute := AExecute;
  FEnabled := AEnabled;
  FChecked := AChecked;
end;

procedure TShellCommandHandler.Execute(const ACommandId: string; const AParams: IValue);
begin
  if Assigned(FExecute) then
  begin
    FExecute();
  end;
end;

function TShellCommandHandler.IsEnabled(const ACommandId: string): Boolean;
begin
  Result := True;
  if Assigned(FEnabled) then
  begin
    Result := FEnabled();
  end;
end;

function TShellCommandHandler.IsChecked(const ACommandId: string): Boolean;
begin
  Result := False;
  if Assigned(FChecked) then
  begin
    Result := FChecked();
  end;
end;

{$ENDREGION}

{$REGION 'TMenuContribution'}

class function TMenuContribution.ForCommand(const ACommandId: string; AOrder: Integer;
  const AGroup: string): TMenuContribution;
begin
  Result := Default(TMenuContribution);
  Result.CommandId := ACommandId;
  Result.Order := AOrder;
  Result.Group := AGroup;
end;

class function TMenuContribution.Separator(AOrder: Integer): TMenuContribution;
begin
  Result := Default(TMenuContribution);
  Result.Order := AOrder;
  Result.IsSeparator := True;
end;

{$ENDREGION}

{$REGION 'TPaletteItem'}

class function TPaletteItem.Make(const AId, ACaption, ADetail, AIcon: string): TPaletteItem;
begin
  Result.Id := AId;
  Result.Caption := ACaption;
  Result.Detail := ADetail;
  Result.Icon := AIcon;
end;

{$ENDREGION}

{$REGION 'TPageDef'}

class function TPageDef.Make(const AId, ACaption, AIcon: string; AArea: TPageArea;
  AOrder: Integer): TPageDef;
begin
  Result.Id := AId;
  Result.Caption := ACaption;
  Result.Icon := AIcon;
  Result.Area := AArea;
  Result.Order := AOrder;
end;

{$ENDREGION}

end.
