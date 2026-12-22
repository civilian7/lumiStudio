unit IdeDesktops;

{ the desktops (View > Desktops): the docks' layouts saved by name, the startup and debug ones, a project's breakpoints and watches with it, Zen Mode - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.UITypes, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms, Vcl.TextEditor.CodeEditor,
  Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, LumiPe;
{$ENDREGION}

type
  TIdeDesktops = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    { Delphi's desktops: the docks' layout (SC's layout JSON) - the one the IDE starts with, saved ones by
      name in %LOCALAPPDATA%\Lumi\lumiStudio\desktops, the last one put back at the next start }
    DefaultDesktop: string;
    { on while View > Zen Mode is: the chrome kept, to show again }
    ZenOn: Boolean;
    { the layout in use when it is no saved desktop: its command }
    BuiltIn: string;
    ZenKept: TArray<Boolean>;
    ZenKeptState: TWindowState;
    { the project's breakpoints and watches being read back: not written meanwhile }
    LoadingDesktop: Boolean;
    { the saved desktop the layout is ('' the default layout; the title bar's box names it) }
    Current: string;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { View > Zen Mode (Delphi's): the panels hidden, and what the options say; again: all as it was }
    procedure ToggleZen;
    function DesktopText: string;
    { d7studio's layout (View > Desktops > Inspector Layout): the tool palette a tab beside the object inspector, the
      right side's views hidden at the right edge; made from the default one, the layout there is kept }
    function InspectorDesktop: string;
    procedure ApplyDesktop(const AText: string);
    function DesktopFolder: string;
    { the saved desktops (View > Desktops lists them, commands view.desktops.item.1 .. 20; not Last, the one the IDE
      keeps for itself), and Delete Desktop }
    function SavedDesktops: TArray<string>;
    procedure DeleteDesktop(const AName: string);
    procedure DeleteDesktopsDialog;
    procedure SaveDesktop(const AName: string);
    function LoadDesktop(const AName: string): Boolean;
    procedure SetCurrent(const AName: string);
    { a layout of the IDE's own (its command: view.desktops.debug, .inspector) in use }
    procedure SetBuiltIn(const ACommand: string);
    { the title bar's text: the saved desktop's name, else the layout's }
    function CurrentTitle: string;
    { View > Desktops > Set Startup Desktop }
    procedure StartupDesktopDialog;
    { Delphi's Set Debug Desktop: which saved desktop a debug session is in (and Debug Layout puts back); <None>:
      the layout stays }
    procedure DebugDesktopDialog;
    { the project's breakpoints (with their properties, on or off) and watches as JSON, and back (Delphi keeps
      them in the project's desktop file) }
    function DesktopJson: string;
    procedure ApplyDesktopJson(const AText: string);
    { where they are kept: the IDE's folder, one file a project }
    function ProjectDesktopFile: string;
    procedure SaveProjectDesktop;
    procedure LoadProjectDesktop;
  public
    { named sets of the project's open files (CnPack's / GExperts' file snapshots), kept beside its desktop (a test
      run's in FileSetsFileOverride) }
    FileSetsFileOverride: string;
    function FileSetsFile: string;
    function FileSetNames: TArray<string>;
    { the files open now (in the tabs' order) as AName; their count }
    function SaveFileSet(const AName: string): Integer;
    { the set's files opened (those that are gone left out; AClose: the others closed first); their count, -1 no
      such set }
    function OpenFileSet(const AName: string; AClose: Boolean): Integer;
    { the project has any (asked as the menu opens) }
    function HasFileSets: Boolean;
    { False: no such set; the files themselves stay }
    function DeleteFileSet(const AName: string): Boolean;
    procedure DeleteFileSetsDialog;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Math, Vcl.Dock.Manager, Vcl.Dock.Types, System.Json, Vcl.ListBox, Vcl.ComboBox, System.Lang,
  Vcl.Commands,
  IdeShell, IdeStrings, IdeMenus;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeDesktopsShell = class helper for TIdeDesktops
    function Shell: TIdeShell; inline;
  end;

function TIdeDesktopsShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeDesktops.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

procedure TIdeDesktops.DebugDesktopDialog;
begin
  var Names := SavedDesktops;
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdViewDesktopsSetDebug)), dsSmall);
  try
    var Choice := TComboBox.Create(Dialog);
    Choice.Parent := Dialog;
    { <None> (Delphi's): no desktop of its own for debugging }
    Choice.Items.Add(SRes(@SDesktopNone));
    for var Name in Names do
      Choice.Items.Add(Name);
    Choice.ItemIndex := Max(0, Choice.Items.IndexOf(Shell.Options.DebugDesktop));
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;
    Shell.Options.DebugDesktop := if Choice.ItemIndex > 0 then Choice.Items[Choice.ItemIndex] else '';
    Shell.Settings.SaveOptions;
  finally
    Dialog.Free;
  end;
end;

procedure TIdeDesktops.StartupDesktopDialog;
begin
  var Names := SavedDesktops;
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdViewDesktopsStartup)), dsSmall);
  try
    var Choice := TComboBox.Create(Dialog);
    Choice.Parent := Dialog;
    Choice.Items.Add(SRes(@SDesktopLastSession));
    for var Name in Names do
      Choice.Items.Add(Name);
    Choice.ItemIndex := Max(0, Choice.Items.IndexOf(Shell.Options.StartupDesktop));
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;
    Shell.Options.StartupDesktop := if Choice.ItemIndex > 0 then Choice.Items[Choice.ItemIndex] else '';
    Shell.Settings.SaveOptions;
  finally
    Dialog.Free;
  end;
end;

function TIdeDesktops.DesktopText: string;
begin
  Result := Vcl.Dock.Manager.TDockManager.SaveLayouts([Shell.LeftDock.Docking, Shell.RightDock.Docking, Shell.BottomDock.Docking]);
end;

function TIdeDesktops.InspectorDesktop: string;
begin
  var Kept := DesktopText;
  try
    ApplyDesktop(DefaultDesktop);
    var Left := Shell.LeftDock.Docking;
    var Right := Shell.RightDock.Docking;
    Right.MovePanelTo('palette', Left, 'inspector', daCenter);
    Right.MovePanelTo('positioner', Left, 'inspector', daCenter);
    Left.ShowPanel('inspector');
    { the inspector more of the left: the structure over it smaller }
    var Structure := Left.Layout.FindLeafOf('structure');
    if Assigned(Structure) then
      Structure.Size := TDockSize.Pixel(150);
    Left.Relayout;
    var Ids: TArray<string> := nil;
    for var Index := 0 to Right.PanelCount - 1 do
      Ids := Ids + [Right.Panels[Index].PanelId];
    for var Id in Ids do
      if not Right.IsHidden(Id) and not Right.IsFloating(Id) then
        Right.AutoHideTo(Id, daRight);
    Result := DesktopText;
  finally
    ApplyDesktop(Kept);
  end;
end;

procedure TIdeDesktops.ApplyDesktop(const AText: string);
begin
  if AText = '' then
    Exit;
  try
    Vcl.Dock.Manager.TDockManager.LoadLayouts([Shell.LeftDock.Docking, Shell.RightDock.Docking, Shell.BottomDock.Docking], AText);
  except
    { a desktop from another version: the one there is stays }
  end;
end;

function TIdeDesktops.DesktopFolder: string;
begin
  Result := ExtractFilePath(Shell.RecentFile) + 'desktops\';
end;

procedure TIdeDesktops.SaveDesktop(const AName: string);
begin
  if Vcl.Base.Forms.Application.Unattended or (Trim(AName) = '') then
    Exit;
  ForceDirectories(DesktopFolder);
  TFile.WriteAllText(DesktopFolder + Trim(AName) + '.json', DesktopText, TEncoding.UTF8);
  SetCurrent(AName);
end;

function TIdeDesktops.SavedDesktops: TArray<string>;
begin
  Result := nil;
  if not DirectoryExists(DesktopFolder) then
    Exit;
  var Names := TStringList.Create;
  try
    Names.Sorted := True;
    for var FileName in TDirectory.GetFiles(DesktopFolder, '*.json') do
    begin
      var Name := ChangeFileExt(ExtractFileName(FileName), '');
      if not SameText(Name, 'Last') then
        Names.Add(Name);
    end;
    Result := Names.ToStringArray;
  finally
    Names.Free;
  end;
end;

procedure TIdeDesktops.DeleteDesktop(const AName: string);
begin
  if (Trim(AName) <> '') and not SameText(Trim(AName), 'Last') then
    SysUtils.DeleteFile(DesktopFolder + Trim(AName) + '.json');
  if SameText(Trim(AName), Current) then
    SetCurrent('');
end;

procedure TIdeDesktops.DeleteDesktopsDialog;
begin
  var Names := SavedDesktops;
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdViewDesktopsDelete)), dsMedium);
  try
    var Boxes := TListBox.Create(Dialog);
    Boxes.Parent := Dialog;
    Boxes.ShowCheckBoxes := True;
    for var Name in Names do
      Boxes.Items.Add(Name);
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;
    for var Index := 0 to High(Names) do
      if Boxes.Items[Index].Checked then
        DeleteDesktop(Names[Index]);
    Shell.BuildMenu;
  finally
    Dialog.Free;
  end;
end;

function TIdeDesktops.LoadDesktop(const AName: string): Boolean;
begin
  var FileName := DesktopFolder + Trim(AName) + '.json';
  Result := FileExists(FileName);
  if Result then
  begin
    ApplyDesktop(TFile.ReadAllText(FileName, TEncoding.UTF8));
    { Last (the IDE's own, as it was closed) names no desktop }
    SetCurrent(if SameText(Trim(AName), 'Last') then Current else AName);
  end;
end;

procedure TIdeDesktops.SetCurrent(const AName: string);
begin
  Current := Trim(AName);
  BuiltIn := if Current = '' then 'view.desktops.default' else '';
  Shell.UpdateTitleBar;
  Shell.CheckViewItems;
end;

procedure TIdeDesktops.SetBuiltIn(const ACommand: string);
begin
  Current := '';
  BuiltIn := ACommand;
  Shell.UpdateTitleBar;
  Shell.CheckViewItems;
end;

function TIdeDesktops.CurrentTitle: string;
begin
  Result := if Current <> '' then Current
    else if BuiltIn = 'view.desktops.inspector' then PlainCaption(SRes(@SCmdViewDesktopsInspector))
    else if BuiltIn = 'view.desktops.debug' then PlainCaption(SRes(@SCmdViewDesktopsDebug))
    else PlainCaption(SRes(@SCmdViewDesktopsDefault));
end;

function TIdeDesktops.DesktopJson: string;
begin
  var Layout := '';
  if Shell.Options.ProjectDesktop then
    Layout := if Shell.Debugging.DesktopBeforeDebug <> '' then Shell.Debugging.DesktopBeforeDebug else DesktopText;
  var Points := TJsonArray.Create;
  for var Key in Shell.Debugging.DebugBreakpoints do
  begin
    var Bar := Pos('|', Key);
    var Item := Shell.Debugging.BreakpointExtra(Key);
    Item.S['file'] := Copy(Key, 1, Bar - 1);
    Item.I['line'] := StrToIntDef(Copy(Key, Bar + 1, MaxInt), 0);
    if Shell.Debugging.BreakpointConditions.Values[Key] <> '' then
      Item.S['condition'] := Shell.Debugging.BreakpointConditions.Values[Key];
    if not Shell.Debugging.BreakpointEnabled(Key) then
      Item.B['enabled'] := False;
    Points.Add(Item);
  end;
  var WatchList := TJsonArray.Create;
  for var Expression in Shell.Debugging.WatchExpressions do
    WatchList.Add(Expression);
  var Modules := TJsonArray.Create;
  for var Module in Shell.Debugging.ModuleBreakpoints do
    Modules.Add(Module);
  var Disabled := TJsonArray.Create;
  for var Expression in Shell.Debugging.DisabledWatches do
    Disabled.Add(Expression);
  var Groups := TJsonObject.Create;
  for var Index := 0 to Shell.Debugging.WatchGroups.Count - 1 do
    if Shell.Debugging.WatchGroups.ValueFromIndex[Index] <> '' then
      Groups.S[Shell.Debugging.WatchGroups.Names[Index]] := Shell.Debugging.WatchGroups.ValueFromIndex[Index];
  var Doc := JsonObjectOf(['breakpoints', Points, 'watches', WatchList, 'moduleBreakpoints', Modules, 'disabledWatches', Disabled,
    'watchGroups', Groups]);
  try
    if Layout <> '' then
      Doc.S['layout'] := Layout;
    Result := Doc.ToJSON(False);
  finally
    Doc.Free;
  end;
end;

procedure TIdeDesktops.ApplyDesktopJson(const AText: string);
begin
  var Doc := ParseJsonObject(AText);
  if Doc = nil then
    Exit;
  { the project's views' layout (Delphi 7's project desktop) }
  if Shell.Options.ProjectDesktop and Doc.Contains('layout') and (Doc.S['layout'] <> '') then
  begin
    ApplyDesktop(Doc.S['layout']);
    SetCurrent('');
  end;
  LoadingDesktop := True;
  try
    Shell.Debugging.DebugBreakpoints.Clear;
    Shell.Debugging.DisabledBreakpoints.Clear;
    Shell.Debugging.BreakpointConditions.Clear;
    Shell.Debugging.BreakpointExtras.Clear;
    Shell.Debugging.WatchExpressions.Clear;
    Shell.Debugging.ModuleBreakpoints.Clear;
    Shell.Debugging.DisabledWatches.Clear;
    Shell.Debugging.WatchGroups.Clear;
    if Doc.Contains('watchGroups') then
      for var Index := 0 to Doc.O['watchGroups'].Count - 1 do
        Shell.Debugging.WatchGroups.Values[Doc.O['watchGroups'].Names[Index]] := Doc.O['watchGroups'].S[Doc.O['watchGroups'].Names[Index]];
    if Doc.Contains('disabledWatches') then
      for var Index := 0 to Doc.A['disabledWatches'].Count - 1 do
        Shell.Debugging.DisabledWatches.Add(Doc.A['disabledWatches'].S[Index]);
    if Doc.Contains('moduleBreakpoints') then
      for var Index := 0 to Doc.A['moduleBreakpoints'].Count - 1 do
        if Doc.A['moduleBreakpoints'].S[Index] <> '' then
          Shell.Debugging.ModuleBreakpoints.Add(Doc.A['moduleBreakpoints'].S[Index]);
    if Doc.Contains('breakpoints') then
      for var Index := 0 to Doc.A['breakpoints'].Count - 1 do
      begin
        var Item := Doc.A['breakpoints'].O[Index];
        if (Item.S['file'] = '') or (Item.I['line'] <= 0) then
          Continue;
        var Key := LowerCase(Item.S['file']) + '|' + IntToStr(Item.I['line']);
        Shell.Debugging.DebugBreakpoints.Add(Key);
        if Item.S['condition'] <> '' then
          Shell.Debugging.BreakpointConditions.Values[Key] := Item.S['condition'];
        if Item.Contains('enabled') and not Item.B['enabled'] then
          Shell.Debugging.DisabledBreakpoints.Add(Key);
        var Extra := TJsonObject.Create;
        try
          for var Name in ['passCount', 'group', 'break', 'log', 'eval'] do
            if Item.Contains(Name) then
              case Item.Types[Name] of
                jdtInt, jdtLong: Extra.I[Name] := Item.I[Name];
                jdtBool: Extra.B[Name] := Item.B[Name];
              else
                Extra.S[Name] := Item.S[Name];
              end;
          if Extra.Count > 0 then
            Shell.Debugging.BreakpointExtras.Values[Key] := Extra.ToJSON(True);
        finally
          Extra.Free;
        end;
      end;
    if Doc.Contains('watches') then
      for var Index := 0 to Doc.A['watches'].Count - 1 do
        if Doc.A['watches'].S[Index] <> '' then
          Shell.Debugging.WatchExpressions.Add(Doc.A['watches'].S[Index]);
    Shell.Debugging.RefreshBreakpointList;
    Shell.Debugging.RefreshWatches;
    for var Index := 0 to Shell.Tabs.PageCount - 1 do
      if (Shell.Tabs.Pages[Index].ControlCount > 0) and (Shell.Tabs.Pages[Index].Controls[0] is TCodeEditor) then
        Shell.Tabs.Pages[Index].Controls[0].Invalidate;
  finally
    LoadingDesktop := False;
    Doc.Free;
  end;
end;

function TIdeDesktops.ProjectDesktopFile: string;
begin
  { the folder's name and a hash of its whole path (FNV-1a): one file a project, none in the project's folder }
  var Hash: Cardinal := 2166136261;
  for var Letter in LowerCase(Shell.FFolder) do
    Hash := (Hash xor Ord(Letter)) * 16777619;
  Result := ExtractFilePath(Shell.RecentFile) + 'desktops' + ExtractFileName(Shell.FFolder) + '-' + IntToHex(Hash, 8) + '.json';
end;

function TIdeDesktops.FileSetsFile: string;
begin
  Result := if FileSetsFileOverride <> '' then FileSetsFileOverride else ChangeFileExt(ProjectDesktopFile, '.files.json');
end;

function TIdeDesktops.FileSetNames: TArray<string>;
begin
  Result := nil;
  if not FileExists(FileSetsFile) then
    Exit;
  var Doc := TJsonObject.Parse(TFile.ReadAllText(FileSetsFile, TEncoding.UTF8)) as TJsonObject;
  try
    for var Index := 0 to Doc.Count - 1 do
      Result := Result + [Doc.Names[Index]];
  finally
    Doc.Free;
  end;
end;

function TIdeDesktops.SaveFileSet(const AName: string): Integer;
begin
  if Trim(AName) = '' then
    raise Exception.Create(SRes(@SFileSetNoName));
  if (Shell.FFolder = '') and (FileSetsFileOverride = '') then
    raise Exception.Create(SRes(@SFileSetNoProject));
  var Doc := if FileExists(FileSetsFile) then TJsonObject.Parse(TFile.ReadAllText(FileSetsFile, TEncoding.UTF8)) as TJsonObject
    else TJsonObject.Create;
  try
    var Files := TJsonArray.Create;
    for var Index := 0 to Shell.Tabs.PageCount - 1 do
      if FileExists(Shell.Tabs.Pages[Index].Hint) then
        Files.Add(Shell.Tabs.Pages[Index].Hint);
    Result := Files.Count;
    Doc.A[Trim(AName)] := Files;
    ForceDirectories(ExtractFilePath(FileSetsFile));
    TFile.WriteAllText(FileSetsFile, Doc.ToJSON(False), TEncoding.UTF8);
  finally
    Doc.Free;
  end;
end;

function TIdeDesktops.HasFileSets: Boolean;
begin
  Result := ((Shell.FFolder <> '') or (FileSetsFileOverride <> '')) and FileExists(FileSetsFile);
end;

function TIdeDesktops.DeleteFileSet(const AName: string): Boolean;
begin
  Result := False;
  if not FileExists(FileSetsFile) then
    Exit;
  var Doc := TJsonObject.Parse(TFile.ReadAllText(FileSetsFile, TEncoding.UTF8)) as TJsonObject;
  try
    Result := Doc.Contains(Trim(AName));
    if not Result then
      Exit;
    Doc.Remove(Trim(AName));
    { the last one gone: no file (HasFileSets) }
    if Doc.Count = 0 then
      TFile.Delete(FileSetsFile)
    else
      TFile.WriteAllText(FileSetsFile, Doc.ToJSON(False), TEncoding.UTF8);
  finally
    Doc.Free;
  end;
end;

procedure TIdeDesktops.DeleteFileSetsDialog;
begin
  var Names := FileSetNames;
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdWindowDeleteFileSet)), dsMedium);
  try
    var Boxes := TListBox.Create(Dialog);
    Boxes.Parent := Dialog;
    Boxes.ShowCheckBoxes := True;
    for var Name in Names do
      Boxes.Items.Add(Name);
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;
    for var I := 0 to High(Names) do
      if Boxes.Items[I].Checked then
        DeleteFileSet(Names[I]);
  finally
    Dialog.Free;
  end;
end;

function TIdeDesktops.OpenFileSet(const AName: string; AClose: Boolean): Integer;
begin
  Result := -1;
  if not FileExists(FileSetsFile) then
    Exit;
  var Doc := TJsonObject.Parse(TFile.ReadAllText(FileSetsFile, TEncoding.UTF8)) as TJsonObject;
  try
    if Doc.Types[Trim(AName)] <> jdtArray then
      Exit;
    var Files := Doc.A[Trim(AName)];
    if AClose then
      for var Index := Shell.Tabs.PageCount - 1 downto 0 do
      begin
        var Kept := False;
        for var Item := 0 to Files.Count - 1 do
          Kept := Kept or SameText(Files.S[Item], Shell.Tabs.Pages[Index].Hint);
        if not Kept and FileExists(Shell.Tabs.Pages[Index].Hint) then
        begin
          Shell.Tabs.ActivePage := Shell.Tabs.Pages[Index];
          ExecuteCommand('file.close');
        end;
      end;
    Result := 0;
    for var Item := 0 to Files.Count - 1 do
      if FileExists(Files.S[Item]) then
      begin
        Shell.OpenFile(Files.S[Item]);
        Inc(Result);
      end;
  finally
    Doc.Free;
  end;
end;

procedure TIdeDesktops.SaveProjectDesktop;
begin
  if LoadingDesktop or Vcl.Base.Forms.Application.Unattended or (Shell.FFolder = '') then
    Exit;
  try
    ForceDirectories(ExtractFilePath(ProjectDesktopFile));
    TFile.WriteAllText(ProjectDesktopFile, DesktopJson, TEncoding.UTF8);
  except
    { a desktop not written is not worth a message }
  end;
end;

procedure TIdeDesktops.LoadProjectDesktop;
begin
  if Vcl.Base.Forms.Application.Unattended or (Shell.FFolder = '') then
    Exit;
  if FileExists(ProjectDesktopFile) then
    ApplyDesktopJson(TFile.ReadAllText(ProjectDesktopFile, TEncoding.UTF8))
  else
    ApplyDesktopJson('{}');
end;

procedure TIdeDesktops.ToggleZen;
begin
  if not ZenOn then
  begin
    ZenKept := [Shell.Menu.Visible, Shell.Tools.Visible, Shell.LeftDock.Visible, Shell.RightDock.Visible, Shell.BottomDock.Visible, Shell.StatusBar.Visible];
    ZenKeptState := Shell.WindowState;
    ZenOn := True;
    Shell.LeftDock.Visible := False;
    Shell.RightDock.Visible := False;
    Shell.BottomDock.Visible := False;
    if Shell.Options.ZenHideMenu then
      Shell.Menu.Visible := False;
    if Shell.Options.ZenHideTools then
      Shell.Tools.Visible := False;
    if Shell.Options.ZenHideStatus then
      Shell.StatusBar.Visible := False;
    if Shell.Options.ZenMaximize then
      Shell.WindowState := wsMaximized;
  end
  else
  begin
    ZenOn := False;
    if Length(ZenKept) = 6 then
    begin
      Shell.Menu.Visible := ZenKept[0];
      Shell.Tools.Visible := ZenKept[1];
      Shell.LeftDock.Visible := ZenKept[2];
      Shell.RightDock.Visible := ZenKept[3];
      Shell.BottomDock.Visible := ZenKept[4];
      Shell.StatusBar.Visible := ZenKept[5];
    end;
    if Shell.Options.ZenMaximize and (Shell.WindowState <> ZenKeptState) then
      Shell.WindowState := ZenKeptState;
    Shell.UpdateChrome;
  end;
  Shell.CheckViewItems;
  Shell.FormDesigner.PlaceDesigns;
  if Assigned(Shell.ActiveEditor) and Shell.ActiveEditor.CanFocus then
    Shell.ActiveEditor.SetFocus;
end;

end.
