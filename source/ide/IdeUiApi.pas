unit IdeUiApi;

{ The open API's fifth stage (ToolsAPI v2): the screen's extension points - a command in a main menu (at its end
  or after another command), in a context menu (the editor's, the form designer's, a panel's: its id), on the tool
  bar; panels of one's own (a list, docked: its lines, shown, closed; a double click is the event
  panel.itemActivated); a cell of the status bar, a notice; a command's key and whether it can run - commands
  (api\menu.json, toolbar.json, panel.json, status.json, action.json), the plugins' IMenuServices, IToolBarServices,
  IDockServices, IStatusServices and IActionServices on them. A command of a plugin unloaded goes from the menus and
  the bar by itself (an item is made only for a command there is). }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms, Vcl.Bar;
{$ENDREGION}

type
  TUiMenuEntry = record
    { the main menu ('file', 'edit', ...) or the context ('editor', 'designer', a panel's id); the command; for a
      main menu, the command it comes after ('' its end) }
    Place, Command, After: string;
  end;

  TIdeUiApi = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    MenuEntries, ContextEntries: TArray<TUiMenuEntry>;
    ToolButtons: TArray<string>;
    { the context menu opened last: its context, the item it was opened on (a line's text), a file and line }
    MenuContext, MenuContextItem, MenuContextFile: string;
    MenuContextLine: Integer;
    { commands a plugin said cannot run now; those whose own condition is wrapped (once) }
    Disabled, Wrapped: TStringList;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    destructor Destroy; override;
    procedure RegisterCommands;
    { the shell's: the plugins' items in the main menu (after it is built), on the bar }
    procedure AddMenuItems;
    procedure AddToolButtons;
    { a context menu opening: what it is on, then its plugins' items at its end }
    procedure AddContextItems(APopup: TPopupMenu; const AContext, AItem: string; const AFile: string = '';
      ALine: Integer = 0);
  end;

implementation

{$REGION 'uses'}
uses
  Vcl.WinControls, System.Json, Vcl.ListBox, Vcl.TreeView, Vcl.Dock.Panel, Vcl.Dock.Host, Vcl.StatusBar, Vcl.Commands,
  Vcl.Events, Vcl.Bar.Popup, System.StrUtils, IdeMenus, IdeStatusLine, IdeShell;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeUiApiShell = class helper for TIdeUiApi
    function Shell: TIdeShell; inline;
  end;

  { a plugin panel's list: a double click is panel.itemActivated }
  TPluginPanelList = class(TListBox)
  public
    PanelId: string;
    procedure ItemDblClick(ASender: TObject; AIndex: Integer);
  end;

{ a tool button's click (made apart: a closure made in a loop shares its variables) }
function ClickOf(const AId: string): TProc;
begin
  Result := procedure begin RunCommandFromScreen(AId); end;
end;

function MenuClickOf(const AId: string): TMenuClickEvent;
begin
  Result := procedure(ASender: TObject) begin RunCommandFromScreen(AId); end;
end;

function TIdeUiApiShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

procedure TPluginPanelList.ItemDblClick(ASender: TObject; AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex < Items.Count) then
    EmitEvent('panel.itemActivated', ['panel', PanelId, 'index', AIndex, 'text', Items[AIndex].Caption]);
end;

constructor TIdeUiApi.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
  Disabled := TStringList.Create;
  Wrapped := TStringList.Create;
end;

destructor TIdeUiApi.Destroy;
begin
  Disabled.Free;
  Wrapped.Free;
  inherited;
end;

{ the menu item for a command (its title, key, icon; greyed when it cannot run) }
function AddCommandItem(AParent: TMenuItem; ACommand: TCommand; AIndex: Integer = -1): TMenuItem;
begin
  Result := AParent.AddItem(ACommand.Caption, MenuClickOf(ACommand.Name), ACommand.Shortcut,
    IconOfCommand(ACommand.Name));
  { made at the end, then moved to its place }
  if AIndex >= 0 then
    Result.Index := AIndex;
  Result.Name := ACommand.Name;
  Result.Enabled := ACommand.IsAvailable;
end;

procedure TIdeUiApi.AddMenuItems;
const
  MenuIds: array[0..10] of string = ('file', 'edit', 'search', 'view', 'refactor', 'project', 'run', 'component',
    'tools', 'window', 'help');
begin
  var Menu := Shell.Menu;
  for var Entry in MenuEntries do
  begin
    var Command := FindCommand(Entry.Command);
    if Command = nil then
      Continue;
    var Top := -1;
    for var Index := 0 to High(MenuIds) do
      if SameText(MenuIds[Index], Entry.Place) then
        Top := Index;
    if (Top < 0) or (Top >= Menu.Items.Count) then
      Continue;
    var Before := if Entry.After <> '' then Menu.Items[Top].FindByName(Entry.After) else nil;
    if Assigned(Before) and Assigned(Before.Parent) then
      AddCommandItem(Before.Parent, Command, Before.Index + 1)
    else
      AddCommandItem(Menu.Items[Top], Command);
  end;
end;

procedure TIdeUiApi.AddToolButtons;
begin
  var First := True;
  for var Id in ToolButtons do
  begin
    var Command := FindCommand(Id);
    if Command = nil then
      Continue;
    if First then
      Shell.Tools.AddSeparator;
    First := False;
    var Button := Shell.Tools.AddButton(if Command.IconName <> '' then Command.IconName else IconOfCommand(Id), ClickOf(Id));
    Button.Hint := Command.Caption + (if Command.Shortcut <> '' then ' (' + Command.Shortcut + ')' else '');
  end;
end;

procedure TIdeUiApi.AddContextItems(APopup: TPopupMenu; const AContext, AItem, AFile: string; ALine: Integer);
begin
  MenuContext := AContext;
  MenuContextItem := AItem;
  MenuContextFile := AFile;
  MenuContextLine := ALine;
  var Separated := False;
  for var Entry in ContextEntries do
  begin
    if not SameText(Entry.Place, AContext) then
      Continue;
    var Command := FindCommand(Entry.Command);
    if Command = nil then
      Continue;
    if not Separated and (APopup.Items.Count > 0) then
      APopup.AddSeparator;
    Separated := True;
    APopup.AddItem(Command.Caption, MenuClickOf(Command.Name), Command.Shortcut, IconOfCommand(Command.Name)).Enabled :=
      Command.IsAvailable;
  end;
end;

{ a main menu's items as JSON: their command (a submenu: none), title, whether they can run, a submenu's items }
function MenuItemsDoc(AItem: TMenuItem): TJsonArray;
begin
  Result := TJsonArray.Create;
  for var Index := 0 to AItem.Items.Count - 1 do
  begin
    var Item := AItem.Items[Index];
    if Item.IsSeparator then
      Result.Add('-')
    else if Item.Items.Count > 0 then
      Result.Add(JsonObjectOf(['title', PlainCaption(Item.Caption), 'items', MenuItemsDoc(Item)]))
    else
      Result.Add(JsonObjectOf(['command', Item.Name, 'title', PlainCaption(Item.Caption), 'enabled', Item.Enabled,
        'checked', Item.Checked]));
  end;
end;

procedure TIdeUiApi.RegisterCommands;
const
  MenuIds: array[0..10] of string = ('file', 'edit', 'search', 'view', 'refactor', 'project', 'run', 'component',
    'tools', 'window', 'help');
begin
  var Shell := Self.Shell;
  var Api := Self;

  var NeedCommand := function(ACall: TCommandCall): string
    begin
      Result := ACall.ArgText('command');
      if FindCommand(Result) = nil then
        raise Exception.Create('no command ' + Result);
    end;

  { menus }
  RegisterCommand('menu.addItem', function: string begin Result := 'Add a command to a main menu'; end,
    procedure(ACall: TCommandCall)
    begin
      var Entry: TUiMenuEntry;
      Entry.Place := LowerCase(ACall.ArgText('menu'));
      Entry.Command := NeedCommand(ACall);
      Entry.After := ACall.ArgText('after');
      { again after its plugin was unloaded and loaded: one item }
      for var Index := High(Api.MenuEntries) downto 0 do
        if SameText(Api.MenuEntries[Index].Place, Entry.Place) and SameText(Api.MenuEntries[Index].Command, Entry.Command) then
          Delete(Api.MenuEntries, Index, 1);
      Api.MenuEntries := Api.MenuEntries + [Entry];
      Shell.BuildMenu;
    end, 'tools', '', '', '', Shell);
  RegisterCommand('menu.addContextItem', function: string begin Result := 'Add a command to a context menu'; end,
    procedure(ACall: TCommandCall)
    begin
      var Entry: TUiMenuEntry;
      Entry.Place := ACall.ArgText('context');
      Entry.Command := NeedCommand(ACall);
      Entry.After := '';
      for var Index := High(Api.ContextEntries) downto 0 do
        if SameText(Api.ContextEntries[Index].Place, Entry.Place) and SameText(Api.ContextEntries[Index].Command, Entry.Command) then
          Delete(Api.ContextEntries, Index, 1);
      Api.ContextEntries := Api.ContextEntries + [Entry];
    end, 'tools', '', '', '', Shell);
  RegisterCommand('menu.removeItem', function: string begin Result := 'Take a command off the menus and the bar'; end,
    procedure(ACall: TCommandCall)
    begin
      var Id := ACall.ArgText('command');
      var Kept: TArray<TUiMenuEntry> := nil;
      for var Entry in Api.MenuEntries do
        if not SameText(Entry.Command, Id) then
          Kept := Kept + [Entry];
      var Removed := Length(Api.MenuEntries) - Length(Kept);
      Api.MenuEntries := Kept;
      Kept := nil;
      for var Entry in Api.ContextEntries do
        if not SameText(Entry.Command, Id) then
          Kept := Kept + [Entry];
      Inc(Removed, Length(Api.ContextEntries) - Length(Kept));
      Api.ContextEntries := Kept;
      var Buttons: TArray<string> := nil;
      for var Button in Api.ToolButtons do
        if not SameText(Button, Id) then
          Buttons := Buttons + [Button];
      Inc(Removed, Length(Api.ToolButtons) - Length(Buttons));
      Api.ToolButtons := Buttons;
      Shell.BuildMenu;
      Shell.BuildToolBar;
      ACall.Result := Removed;
    end, 'tools', '', '', '', Shell);
  RegisterCommand('menu.items', function: string begin Result := 'A main menu''s items'; end,
    procedure(ACall: TCommandCall)
    begin
      var Top := -1;
      for var Index := 0 to High(MenuIds) do
        if SameText(MenuIds[Index], ACall.ArgText('menu')) then
          Top := Index;
      if (Top < 0) or (Top >= Shell.Menu.Items.Count) then
        raise Exception.Create('menu: file, edit, search, view, refactor, project, run, component, tools, window or help');
      { the items greyed as the menu would be on opening now }
      Shell.MainMenuPopup(Shell.Menu.Items[Top]);
      ACall.ResultDoc := JsonObjectOf(['items', MenuItemsDoc(Shell.Menu.Items[Top])]);
    end, 'tools', '', '', '', Shell);
  RegisterCommand('menu.hot', function: string begin Result := 'The highlighted item of the open menu'; end,
    procedure(ACall: TCommandCall)
    begin
      var Item := TMenuItem(ActivePopupHotItem);
      { the menu bar's keyboard mode (F10, Alt alone, Esc in the top menu): no popup, a top menu highlighted }
      if (Item = nil) and not HasActivePopup and Shell.Menu.KeyboardMode then
      begin
        var Top := Shell.Menu.KeyboardHotItem;
        var TopId := '';
        for var Index := 0 to High(MenuIds) do
          if (Index < Shell.Menu.Items.Count) and (Shell.Menu.Items[Index] = Top) then
            TopId := MenuIds[Index];
        ACall.ResultDoc := JsonObjectOf(['open', False, 'bar', True, 'menu', TopId, 'title',
          if Assigned(Top) then PlainCaption(Top.Caption) else '']);
      end
      else if Item = nil then
        ACall.ResultDoc := JsonObjectOf(['open', HasActivePopup])
      else
        ACall.ResultDoc := JsonObjectOf(['open', True, 'command', Item.Name, 'title', PlainCaption(Item.Caption),
          'submenu', Item.Items.Count > 0]);
    end, 'tools', '', '', '', Shell);
  RegisterCommand('menu.contexts', function: string begin Result := 'Context menus'; end,
    procedure(ACall: TCommandCall)
    begin
      var Contexts := TJsonArray.Create;
      Contexts.Add('editor');
      Contexts.Add('designer');
      for var Panel in Shell.Panels do
        Contexts.Add(Panel.PanelId);
      ACall.ResultDoc := JsonObjectOf(['contexts', Contexts]);
    end, 'tools', '', '', '', Shell);
  RegisterCommand('menu.context', function: string begin Result := 'The context menu opened last'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := JsonObjectOf(['context', Api.MenuContext, 'item', Api.MenuContextItem, 'file',
        Api.MenuContextFile, 'line', Api.MenuContextLine]);
    end, 'tools', '', '', '', Shell);

  { the tool bar }
  RegisterCommand('toolbar.addButton', function: string begin Result := 'Add a command to the tool bar'; end,
    procedure(ACall: TCommandCall)
    begin
      var Id := NeedCommand(ACall);
      if ACall.ArgText('icon') <> '' then
        FindCommand(Id).IconName := ACall.ArgText('icon');
      if not MatchText(Id, Api.ToolButtons) then
        Api.ToolButtons := Api.ToolButtons + [Id];
      Shell.BuildToolBar;
    end, 'tools', '', '', '', Shell);

  RegisterCommand('toolbar.buttons', function: string begin Result := 'The tool bar''s buttons'; end,
    procedure(ACall: TCommandCall)
    begin
      var Buttons := TJsonArray.Create;
      for var Index := 0 to Shell.Tools.Items.Count - 1 do
        if Shell.Tools.Items[Index].Hint <> '' then
          Buttons.Add(Shell.Tools.Items[Index].Hint);
      ACall.ResultDoc := JsonObjectOf(['buttons', Buttons]);
    end, 'tools', '', '', '', Shell);

  { panels of one's own }
  var PluginList := function(const AId: string): TPluginPanelList
    begin
      var Panel := Shell.PanelById(AId);
      if (Panel = nil) or not (Panel.Content is TPluginPanelList) then
        raise Exception.Create('no panel ' + AId + ' (panel.add)');
      Result := TPluginPanelList(Panel.Content);
    end;
  RegisterCommand('panel.add', function: string begin Result := 'Add a panel'; end,
    procedure(ACall: TCommandCall)
    begin
      var Id := ACall.ArgText('id');
      if Id = '' then
        raise Exception.Create('needs an id');
      var Panel := Shell.PanelById(Id);
      if Panel = nil then
      begin
        var Side := LowerCase(ACall.ArgText('side', 'bottom'));
        var Host := if Side = 'left' then Shell.LeftDock else if Side = 'right' then Shell.RightDock
          else Shell.BottomDock;
        var List := TPluginPanelList.Create(Shell);
        List.PanelId := Id;
        List.OnDblClickItem := List.ItemDblClick;
        Panel := Shell.NewPanel(Id, List, Host);
      end
      else if not (Panel.Content is TPluginPanelList) then
        raise Exception.Create('the IDE''s own panel ' + Id);
      Panel.Title := ACall.ArgText('title', Id);
      Shell.ShowDockPanel(Id);
    end, 'view', '', '', '', Shell);
  RegisterCommand('panel.setItems', function: string begin Result := 'Set a panel''s lines'; end,
    procedure(ACall: TCommandCall)
    begin
      var List := PluginList(ACall.ArgText('id'));
      { an array, or (from a plugin's IDockServices) its JSON text }
      var Holder: TJsonObject := nil;
      if ACall.Args.Types['items'] <> jdtArray then
      begin
        Holder := ParseJsonObject('{"items":' + ACall.ArgText('items', '[]') + '}');
        if Holder = nil then
          raise Exception.Create('items: a JSON array of strings');
      end;
      try
        var Lines: TJsonArray := if Assigned(Holder) then Holder.A['items'] else ACall.Args.A['items'];
        List.Items.BeginUpdate;
        try
          List.Items.Clear;
          for var Index := 0 to Lines.Count - 1 do
            List.Items.Add(Lines.S[Index]);
        finally
          List.Items.EndUpdate;
        end;
      finally
        Holder.Free;
      end;
    end, 'view', '', '', '', Shell);
  RegisterCommand('panel.show', function: string begin Result := 'Show a panel'; end,
    procedure(ACall: TCommandCall)
    begin
      if Shell.PanelById(ACall.ArgText('id')) = nil then
        raise Exception.Create('no panel ' + ACall.ArgText('id'));
      Shell.ShowDockPanel(ACall.ArgText('id'));
    end, 'view', '', '', '', Shell);
  RegisterCommand('panel.close', function: string begin Result := 'Close a panel'; end,
    procedure(ACall: TCommandCall)
    begin
      var Host := Shell.HostOfPanel(ACall.ArgText('id'));
      if Assigned(Host) then
        Host.Docking.UndockPanel(ACall.ArgText('id'));
    end, 'view', '', '', '', Shell);
  RegisterCommand('panel.remove', function: string begin Result := 'Remove a panel'; end,
    procedure(ACall: TCommandCall)
    begin
      var Id := ACall.ArgText('id');
      var Panel := Shell.PanelById(Id);
      if Panel = nil then
        Exit;
      if not (Panel.Content is TPluginPanelList) then
        raise Exception.Create('the IDE''s own panel ' + Id);
      var Host := Shell.HostOfPanel(Id);
      if Assigned(Host) then
        Host.Docking.UndockPanel(Id);
      for var Index := High(Shell.Panels) downto 0 do
        if Shell.Panels[Index] = Panel then
          Delete(Shell.Panels, Index, 1);
      { its list with it (the dock manager lets go of a panel freed) }
      var Content := Panel.Content;
      Panel.Free;
      Content.Free;
    end, 'view', '', '', '', Shell);
  RegisterCommand('panel.list', function: string begin Result := 'Panels'; end,
    procedure(ACall: TCommandCall)
    begin
      var Listed := TJsonArray.Create;
      for var Panel in Shell.Panels do
        Listed.Add(JsonObjectOf(['id', Panel.PanelId, 'title', Panel.Title, 'own', Panel.Content is TPluginPanelList,
          'items', if Panel.Content is TPluginPanelList then TPluginPanelList(Panel.Content).Items.Count else 0]));
      ACall.ResultDoc := JsonObjectOf(['panels', Listed]);
    end, 'view', '', '', '', Shell);

  { the status bar }
  RegisterCommand('status.set', function: string begin Result := 'Set a status bar cell'; end,
    procedure(ACall: TCommandCall)
    begin
      var Id := ACall.ArgText('id');
      if (Id = '') or (IndexText(Id, StatusCellNames) >= 0) then
        raise Exception.Create('a cell of one''s own: not the IDE''s (' + string.Join(', ', StatusCellNames) + ')');
      var Cell := Shell.StatusBar.Panels.Find(Id);
      if ACall.ArgText('text') = '' then
      begin
        Cell.Free;
        Exit;
      end;
      if Cell = nil then
      begin
        Cell := Shell.StatusBar.Panels.Add(Id);
        Cell.AutoSizeToText := True;
        Cell.ShowSeparator := False;
      end;
      Cell.Text := ACall.ArgText('text');
    end, 'view', '', '', '', Shell);
  RegisterCommand('status.get', function: string begin Result := 'A status bar cell''s text'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.Result := Shell.StatusLine.CellText(ACall.ArgText('id', 'message'));
    end, 'view', '', '', '', Shell);
  RegisterCommand('status.notify', function: string begin Result := 'Show a notice'; end,
    procedure(ACall: TCommandCall)
    begin
      Shell.Notify(ACall.ArgText('text'));
      Shell.Log(ACall.ArgText('text'));
      Shell.StatusLine.ShowMessage(ACall.ArgText('text'));
    end, 'view', '', '', '', Shell);

  { commands: their key, whether they can run }
  RegisterCommand('action.state', function: string begin Result := 'A command''s state'; end,
    procedure(ACall: TCommandCall)
    begin
      var Command := FindCommand(NeedCommand(ACall));
      ACall.ResultDoc := JsonObjectOf(['id', Command.Name, 'title', Command.Caption, 'shortcut', Command.Shortcut,
        'enabled', Command.IsAvailable, 'icon', if Command.IconName <> '' then Command.IconName else IconOfCommand(Command.Name),
        'category', Command.Category]);
    end, 'tools', '', '', '', Shell);
  RegisterCommand('action.setShortcut', function: string begin Result := 'Set a command''s key'; end,
    procedure(ACall: TCommandCall)
    begin
      var Command := FindCommand(NeedCommand(ACall));
      var Key := ACall.ArgText('shortcut');
      if Key <> '' then
      begin
        var Other := CommandForShortcut(Key);
        if Assigned(Other) and (Other <> Command) then
          Other.Shortcut := '';
      end;
      Command.Shortcut := Key;
      Shell.BuildMenu;
      Shell.BuildToolBar;
    end, 'tools', '', '', '', Shell);
  RegisterCommand('action.setEnabled', function: string begin Result := 'Let a command run or not'; end,
    procedure(ACall: TCommandCall)
    begin
      var Command := FindCommand(NeedCommand(ACall));
      var Id := Command.Name;
      var At := Api.Disabled.IndexOf(Id);
      if ACall.ArgText('enabled', 'true') = 'false' then
      begin
        if At < 0 then
          Api.Disabled.Add(Id);
      end
      else if At >= 0 then
        Api.Disabled.Delete(At);
      if Api.Wrapped.IndexOf(Id) < 0 then
      begin
        { its own condition still asked }
        Api.Wrapped.Add(Id);
        var Own := Command.EnabledPredicate;
        var Disabled := Api.Disabled;
        Command.EnabledPredicate := function: Boolean
          begin
            Result := (Disabled.IndexOf(Id) < 0) and (not Assigned(Own) or Own());
          end;
      end;
      Shell.BuildMenu;
    end, 'tools', '', '', '', Shell);
end;

end.
