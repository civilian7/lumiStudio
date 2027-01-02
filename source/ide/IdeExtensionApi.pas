unit IdeExtensionApi;

{ The open API's eighth stage (ToolsAPI v2): what extends the IDE - plugins (a library with IdePluginRegister:
  loaded, unloaded, listed), new item wizards and the object repository, the options (the IDE's by key, the
  plugins' settings, their pages in Tools > Options), help (topics for F1, lines in About), the design packages
  (installed, enabled, uninstalled). Commands in api\plugin.json, wizard.json, options.json, help.json,
  packages.json. Events: plugin.loaded, plugin.unloaded, options.changed. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms;
{$ENDREGION}

type
  { a plugin's new item wizard (wizard.register): File > New > Other runs its command }
  TPluginWizard = record
    Command, Title, Category: string;
  end;

var
  PluginWizards: TArray<TPluginWizard>;

type
  TIdeExtensionApi = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    procedure RegisterCommands;
  private
    procedure RegisterWizardCommands;
    procedure RegisterOptionsCommands;
    procedure RegisterHelpCommands;
    procedure RegisterPackageCommands;
  end;

implementation

{$REGION 'uses'}
uses
  System.Json, System.FileAssoc, Vcl.Commands, Vcl.Events, Vcl.IdeServices, IdeShell, IdeOptions, IdeSettings, IdeHelp,
  IdeMenus;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeExtensionApiShell = class helper for TIdeExtensionApi
    function Shell: TIdeShell; inline;
  end;

function TIdeExtensionApiShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeExtensionApi.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

procedure TIdeExtensionApi.RegisterCommands;
begin
  var Shell := Self.Shell;

  { the loaded plugin with this file ('' none) }
  var LoadedAs := function(const APath: string; out AModule: THandle): Boolean
    begin
      AModule := 0;
      for var Loaded in LoadedIdePlugins do
        if SameText(Loaded.FileName, ExpandFileName(APath)) then
          AModule := Loaded.Module;
      Result := AModule <> 0;
    end;

  RegisterCommand('plugin.load', function: string begin Result := 'Load a plugin'; end,
    procedure(ACall: TCommandCall)
    begin
      var Path := ExpandFileName(ACall.ArgText('path'));
      var Module: THandle;
      if LoadedAs(Path, Module) then
        raise Exception.Create('loaded already: ' + Path);
      if not FileExists(Path) then
        raise Exception.Create('no such file: ' + Path);
      if SameText(ExtractFileExt(Path), '.fpl') then
        raise Exception.Create('a design package: packages.install loads it');
      LoadIdePlugin(Path);
      { its menu items and buttons (made only for commands there are) }
      Shell.BuildMenu;
      Shell.BuildToolBar;
      EmitEvent('plugin.loaded', ['path', Path]);
    end, 'tools', '', '', '', Shell);
  RegisterCommand('plugin.unload', function: string begin Result := 'Unload a plugin'; end,
    procedure(ACall: TCommandCall)
    begin
      var Path := ExpandFileName(ACall.ArgText('path'));
      var Module: THandle;
      if not LoadedAs(Path, Module) then
        raise Exception.Create('not loaded: ' + Path);
      UnloadIdePlugin(Module);
      Shell.BuildMenu;
      Shell.BuildToolBar;
      EmitEvent('plugin.unloaded', ['path', Path]);
    end, 'tools', '', '', '', Shell);
  RegisterCommand('plugin.list', function: string begin Result := 'Plugins'; end,
    procedure(ACall: TCommandCall)
    begin
      var Plugins := TJsonArray.Create;
      for var Loaded in LoadedIdePlugins do
        Plugins.Add(JsonObjectOf(['path', Loaded.FileName, 'name', ChangeFileExt(ExtractFileName(Loaded.FileName),
          '')]));
      ACall.ResultDoc := JsonObjectOf(['plugins', Plugins]);
    end, 'tools', '', '', '', Shell);

  RegisterWizardCommands;
  RegisterOptionsCommands;
  RegisterHelpCommands;
  RegisterPackageCommands;
end;

procedure TIdeExtensionApi.RegisterWizardCommands;
begin
  var Shell := Self.Shell;

  RegisterCommand('wizard.register', function: string begin Result := 'Add a new item wizard'; end,
    procedure(ACall: TCommandCall)
    begin
      var Wizard: TPluginWizard;
      Wizard.Command := ACall.ArgText('command');
      if FindCommand(Wizard.Command) = nil then
        raise Exception.Create('no command ' + Wizard.Command);
      Wizard.Title := ACall.ArgText('title', FindCommand(Wizard.Command).Caption);
      Wizard.Category := ACall.ArgText('category');
      for var Index := High(PluginWizards) downto 0 do
        if SameText(PluginWizards[Index].Command, Wizard.Command) then
          Delete(PluginWizards, Index, 1);
      PluginWizards := PluginWizards + [Wizard];
    end, 'file', '', '', '', Shell);
  RegisterCommand('wizard.unregister', function: string begin Result := 'Remove a new item wizard'; end,
    procedure(ACall: TCommandCall)
    begin
      for var Index := High(PluginWizards) downto 0 do
        if SameText(PluginWizards[Index].Command, ACall.ArgText('command')) then
          Delete(PluginWizards, Index, 1);
    end, 'file', '', '', '', Shell);
  RegisterCommand('wizard.list', function: string begin Result := 'New items'; end,
    procedure(ACall: TCommandCall)
    begin
      var Wizards := TJsonArray.Create;
      for var Id in Shell.NewItemIds do
        Wizards.Add(JsonObjectOf(['id', Id, 'title', PlainCaption(FindCommand(Id).Caption), 'category', 'ide']));
      { a plugin's: while its command is there }
      for var Wizard in PluginWizards do
        if Assigned(FindCommand(Wizard.Command)) then
          Wizards.Add(JsonObjectOf(['id', Wizard.Command, 'title', Wizard.Title, 'category',
            if Wizard.Category <> '' then Wizard.Category else 'plugin']));
      for var Item in Shell.RepositoryItems do
        Wizards.Add(JsonObjectOf(['id', 'repository:' + Item, 'title', Shell.RepositoryItemTitle(Item), 'category', 'repository']));
      ACall.ResultDoc := JsonObjectOf(['wizards', Wizards]);
    end, 'file', '', '', '', Shell);
  RegisterCommand('wizard.run', function: string begin Result := 'Run a new item wizard'; end,
    procedure(ACall: TCommandCall)
    begin
      var Id := ACall.ArgText('id');
      if Id.StartsWith('repository:') then
      begin
        if Shell.UseRepositoryItem(Copy(Id, 12, MaxInt)) = nil then
          raise Exception.Create('no repository item ' + Copy(Id, 12, MaxInt));
      end
      else if FindCommand(Id) = nil then
        raise Exception.Create('no wizard ' + Id)
      else
        ACall.Result := ExecuteCommand(Id, ACall.ArgText('args'));
    end, 'file', '', '', '', Shell);
  RegisterCommand('repository.add', function: string begin Result := 'Add a form to the repository'; end,
    procedure(ACall: TCommandCall)
    begin
      var FormFile := ExpandFileName(ChangeFileExt(ACall.ArgText('path'), '.form'));
      if not FileExists(FormFile) then
        raise Exception.Create('no form file ' + FormFile);
      if not Shell.AddToRepository(FormFile, ACall.ArgText('title')) then
        raise Exception.Create('not added: ' + ACall.ArgText('title'));
    end, 'file', '', '', '', Shell);
end;

procedure TIdeExtensionApi.RegisterOptionsCommands;
begin
  var Shell := Self.Shell;

  { Tools > Options > IDE Environment's file types: Explorer opens them in this lumiStudio or not }
  var StateName := function(const ASpec: TFileAssocSpec): string
    begin
      case TFileAssoc.State(ASpec) of
        fasThisExe: Result := 'this';
        fasOverridden: Result := 'overridden';
      else
        Result := 'none';
      end;
    end;
  RegisterCommand('options.fileAssociations', function: string begin Result := 'Explorer''s file types'; end,
    procedure(ACall: TCommandCall)
    begin
      var Associations := TJsonArray.Create;
      for var Spec in FileAssociations do
        Associations.Add(JsonObjectOf(['extension', Spec.Extension, 'typeName', Spec.TypeName, 'progId', Spec.ProgId,
          'registered', TFileAssoc.IsRegistered(Spec), 'state', StateName(Spec),
          'opensWith', TFileAssoc.CurrentExe(Spec.Extension)]));
      ACall.ResultDoc := JsonObjectOf(['associations', Associations]);
    end, 'tools', '', '', '', Shell);
  RegisterCommand('options.setFileAssociation', function: string begin Result := 'Set an Explorer file type'; end,
    procedure(ACall: TCommandCall)
    begin
      var Extension := ACall.ArgText('extension');
      if not Extension.StartsWith('.') then
        Extension := '.' + Extension;
      for var Spec in FileAssociations do
        if SameText(Spec.Extension, Extension) then
        begin
          if not TFileAssoc.Apply(Spec, SameText(ACall.ArgText('open'), 'true') or (ACall.ArgText('open') = '1')) then
            raise Exception.Create('the registry was not changed for ' + Spec.Extension);
          ACall.ResultDoc := JsonObjectOf(['extension', Spec.Extension, 'registered', TFileAssoc.IsRegistered(Spec),
            'state', StateName(Spec), 'opensWith', TFileAssoc.CurrentExe(Spec.Extension)]);
          Exit;
        end;
      raise Exception.Create('no file type ' + Extension + ': one of options.fileAssociations');
    end, 'tools', '', '', '', Shell);

  RegisterCommand('options.list', function: string begin Result := 'The IDE''s options'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := JsonObjectOf(['options', ParseJsonObject(Shell.Options.ToJson)]);
    end, 'tools', '', '', '', Shell);
  RegisterCommand('options.get', function: string begin Result := 'An option'; end,
    procedure(ACall: TCommandCall)
    begin
      var Doc := ParseJsonObject(Shell.Options.ToJson);
      try
        var Key := ACall.ArgText('key');
        if not Doc.Contains(Key) then
          raise Exception.Create('no option ' + Key);
        case Doc.Types[Key] of
          jdtBool:
            ACall.Result := Doc.B[Key];
          jdtInt, jdtLong:
            ACall.Result := Doc.I[Key];
        else
          ACall.Result := Doc.S[Key];
        end;
      finally
        Doc.Free;
      end;
    end, 'tools', '', '', '', Shell);
  RegisterCommand('options.set', function: string begin Result := 'Set an option'; end,
    procedure(ACall: TCommandCall)
    begin
      var Doc := ParseJsonObject(Shell.Options.ToJson);
      try
        var Key := ACall.ArgText('key');
        if not Doc.Contains(Key) then
          raise Exception.Create('no option ' + Key);
        { the option's own type: a Boolean, a number, text }
        var Text := ACall.ArgText('value');
        case Doc.Types[Key] of
          jdtBool:
            Doc.B[Key] := SameText(Text, 'true') or (Text = '1');
          jdtInt, jdtLong:
            Doc.I[Key] := StrToInt(Text);
        else
          Doc.S[Key] := Text;
        end;
        Shell.Options := TIdeOptions.FromJson(Doc.ToJSON(True));
      finally
        Doc.Free;
      end;
      Shell.Settings.SaveOptions;
      Shell.Settings.ApplyOptions;
      EmitEvent('options.changed', ['key', ACall.ArgText('key')]);
    end, 'tools', '', '', '', Shell);
  RegisterCommand('options.setting', function: string begin Result := 'A plugin''s setting'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.Result := Shell.Settings.PluginSetting(ACall.ArgText('section'), ACall.ArgText('key'));
    end, 'tools', '', '', '', Shell);
  RegisterCommand('options.setSetting', function: string begin Result := 'Set a plugin''s setting'; end,
    procedure(ACall: TCommandCall)
    begin
      if (ACall.ArgText('section') = '') or (ACall.ArgText('key') = '') then
        raise Exception.Create('section and key are needed');
      Shell.Settings.SetPluginSetting(ACall.ArgText('section'), ACall.ArgText('key'), ACall.ArgText('value'));
      EmitEvent('options.changed', ['section', ACall.ArgText('section'), 'key', ACall.ArgText('key')]);
    end, 'tools', '', '', '', Shell);
  RegisterCommand('options.addPage', function: string begin Result := 'Add a page to Tools > Options'; end,
    procedure(ACall: TCommandCall)
    begin
      var Page: TPluginOptionPage;
      Page.Id := ACall.ArgText('id');
      Page.Title := ACall.ArgText('title', Page.Id);
      if Page.Id = '' then
        raise Exception.Create('id: the page''s settings section');
      { the fields: an array, or (from a plugin's interface) its text }
      Page.Fields := if Assigned(ACall.Args) and (ACall.Args.Types['fields'] = jdtArray) then
        ACall.Args.A['fields'].ToJSON(True) else ACall.ArgText('fields', '[]');
      var Check := ParseJsonObject('{"a":' + Page.Fields + '}');
      if (Check = nil) or (Check.Types['a'] <> jdtArray) then
        raise Exception.Create('fields: a JSON array of key, title, type');
      Check.Free;
      for var Index := High(PluginOptionPages) downto 0 do
        if SameText(PluginOptionPages[Index].Id, Page.Id) then
          Delete(PluginOptionPages, Index, 1);
      PluginOptionPages := PluginOptionPages + [Page];
    end, 'tools', '', '', '', Shell);
  RegisterCommand('options.removePage', function: string begin Result := 'Remove a page from Tools > Options'; end,
    procedure(ACall: TCommandCall)
    begin
      for var Index := High(PluginOptionPages) downto 0 do
        if SameText(PluginOptionPages[Index].Id, ACall.ArgText('id')) then
          Delete(PluginOptionPages, Index, 1);
    end, 'tools', '', '', '', Shell);
  RegisterCommand('options.pages', function: string begin Result := 'Tools > Options pages'; end,
    procedure(ACall: TCommandCall)
    begin
      var Pages := TJsonArray.Create;
      var Titles := Shell.Settings.OptionsPageTitles;
      for var Index := 0 to High(Titles) do
        Pages.Add(JsonObjectOf(['index', Index, 'title', PlainCaption(Titles[Index]), 'id', '']));
      for var Index := 0 to High(PluginOptionPages) do
        Pages.Add(JsonObjectOf(['index', Length(Titles) + Index, 'title', PluginOptionPages[Index].Title,
          'id', PluginOptionPages[Index].Id]));
      ACall.ResultDoc := JsonObjectOf(['pages', Pages]);
    end, 'tools', '', '', '', Shell);
end;

procedure TIdeExtensionApi.RegisterHelpCommands;
begin
  var Shell := Self.Shell;

  RegisterCommand('help.addTopic', function: string begin Result := 'Add a help topic'; end,
    procedure(ACall: TCommandCall)
    begin
      var Topic: THelpTopic;
      Topic.Keyword := ACall.ArgText('keyword');
      Topic.Text := ACall.ArgText('text');
      Topic.Url := ACall.ArgText('url');
      if (Topic.Keyword = '') or ((Topic.Text = '') = (Topic.Url = '')) then
        raise Exception.Create('a keyword and its text or its address (one of them)');
      for var Index := High(HelpTopics) downto 0 do
        if SameText(HelpTopics[Index].Keyword, Topic.Keyword) then
          Delete(HelpTopics, Index, 1);
      HelpTopics := HelpTopics + [Topic];
    end, 'help', '', '', '', Shell);
  RegisterCommand('help.removeTopic', function: string begin Result := 'Remove a help topic'; end,
    procedure(ACall: TCommandCall)
    begin
      for var Index := High(HelpTopics) downto 0 do
        if SameText(HelpTopics[Index].Keyword, ACall.ArgText('keyword')) then
          Delete(HelpTopics, Index, 1);
    end, 'help', '', '', '', Shell);
  RegisterCommand('help.lookup', function: string begin Result := 'A word''s help topic'; end,
    procedure(ACall: TCommandCall)
    begin
      var Topic := HelpTopicFor(ACall.ArgText('keyword'));
      ACall.ResultDoc := JsonObjectOf(['found', Topic.Keyword <> '', 'keyword', Topic.Keyword, 'text', Topic.Text,
        'url', Topic.Url]);
    end, 'help', '', '', '', Shell);
  RegisterCommand('help.show', function: string begin Result := 'Show a word''s help'; end,
    procedure(ACall: TCommandCall)
    begin
      { a keyword: its topic; none: F1's way (the word under the caret, its declaration, the documents) }
      if ACall.ArgText('keyword') <> '' then
        ACall.Result := Shell.HelpArea.ShowTopic(ACall.ArgText('keyword'))
      else
        ACall.Result := Shell.HelpArea.ShowHelp;
    end, 'help', '', '', '', Shell);
  RegisterCommand('help.addAboutLine', function: string begin Result := 'Add a line to About'; end,
    procedure(ACall: TCommandCall)
    begin
      AboutLines := AboutLines + [ACall.ArgText('text')];
    end, 'help', '', '', '', Shell);
  RegisterCommand('help.removeAboutLine', function: string begin Result := 'Remove a line from About'; end,
    procedure(ACall: TCommandCall)
    begin
      for var Index := High(AboutLines) downto 0 do
        if AboutLines[Index] = ACall.ArgText('text') then
          Delete(AboutLines, Index, 1);
    end, 'help', '', '', '', Shell);
  RegisterCommand('help.aboutText', function: string begin Result := 'About''s text'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.Result := Shell.HelpArea.AboutText;
    end, 'help', '', '', '', Shell);
end;

procedure TIdeExtensionApi.RegisterPackageCommands;
begin
  var Shell := Self.Shell;

  { the design packages as Component > Install Packages has them: the installed, then the ones turned off }
  var PackageRows := procedure(out AFiles: TArray<string>; out AEnabled: TArray<Boolean>)
    begin
      AFiles := nil;
      AEnabled := nil;
      for var Installed in Shell.InstalledPackages do
      begin
        AFiles := AFiles + [Installed.FileName];
        AEnabled := AEnabled + [True];
      end;
      for var Waiting in Shell.WaitingPackages do
      begin
        AFiles := AFiles + [Waiting.FileName];
        AEnabled := AEnabled + [True];
      end;
      for var Off in Shell.Options.DisabledPackages.Split([';']) do
        if Off <> '' then
        begin
          AFiles := AFiles + [Off];
          AEnabled := AEnabled + [False];
        end;
    end;

  RegisterCommand('packages.list', function: string begin Result := 'Design packages and plugins'; end,
    procedure(ACall: TCommandCall)
    begin
      var Files: TArray<string>;
      var Enabled: TArray<Boolean>;
      PackageRows(Files, Enabled);
      var Packages := TJsonArray.Create;
      for var Index := 0 to High(Files) do
        Packages.Add(JsonObjectOf(['path', Files[Index], 'name', ChangeFileExt(ExtractFileName(Files[Index]), ''),
          'kind', 'package', 'enabled', Enabled[Index], 'problem', Shell.WaitingReason(Files[Index])]));
      for var Plugin in LoadedIdePlugins do
        Packages.Add(JsonObjectOf(['path', Plugin.FileName, 'name', ChangeFileExt(ExtractFileName(Plugin.FileName),
          ''), 'kind', 'plugin', 'enabled', True]));
      ACall.ResultDoc := JsonObjectOf(['packages', Packages]);
    end, 'component', '', '', '', Shell);
  RegisterCommand('packages.install', function: string begin Result := 'Install a design package'; end,
    procedure(ACall: TCommandCall)
    begin
      var Path := ExpandFileName(ACall.ArgText('path'));
      if not FileExists(Path) then
        raise Exception.Create('no such file: ' + Path);
      var Failure := Shell.InstallDesignPackage(Path);
      if Failure <> '' then
        raise Exception.Create(Failure);
      Shell.SaveInstalledPackages;
    end, 'component', '', '', '', Shell);
  RegisterCommand('packages.setEnabled', function: string begin Result := 'Turn a design package on or off'; end,
    procedure(ACall: TCommandCall)
    begin
      var Files: TArray<string>;
      var Enabled: TArray<Boolean>;
      PackageRows(Files, Enabled);
      var Found := False;
      for var Index := 0 to High(Files) do
        if SameText(Files[Index], ExpandFileName(ACall.ArgText('path'))) then
        begin
          Enabled[Index] := not SameText(ACall.ArgText('enabled', 'true'), 'false');
          Found := True;
        end;
      if not Found then
        raise Exception.Create('not installed: ' + ACall.ArgText('path'));
      var Failure := Shell.ApplyPackageList(Files, Enabled);
      if Failure = '' then
        Failure := Shell.WaitingReason(ExpandFileName(ACall.ArgText('path')));
      if Failure <> '' then
        raise Exception.Create(Failure.Trim);
    end, 'component', '', '', '', Shell);
  RegisterCommand('packages.uninstall', function: string begin Result := 'Uninstall a design package'; end,
    procedure(ACall: TCommandCall)
    begin
      var Files: TArray<string>;
      var Enabled: TArray<Boolean>;
      PackageRows(Files, Enabled);
      var Kept: TArray<string> := nil;
      var KeptEnabled: TArray<Boolean> := nil;
      for var Index := 0 to High(Files) do
        if not SameText(Files[Index], ExpandFileName(ACall.ArgText('path'))) then
        begin
          Kept := Kept + [Files[Index]];
          KeptEnabled := KeptEnabled + [Enabled[Index]];
        end;
      if Length(Kept) = Length(Files) then
        raise Exception.Create('not installed: ' + ACall.ArgText('path'));
      var Failure := Shell.ApplyPackageList(Kept, KeptEnabled);
      if Failure <> '' then
        raise Exception.Create(Failure.Trim);
    end, 'component', '', '', '', Shell);
end;

end.
