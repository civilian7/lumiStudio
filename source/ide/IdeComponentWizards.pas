unit IdeComponentWizards;

{ Delphi's Component menu, its dialogs: New Component (the ancestor, the class, its palette page, the unit's file and
  the package it goes into - an open one, a new one or none), Install Component (a unit into a package, an open one
  or a new one), Import Component (a registered type library, or one from a file, as a unit: IdeTypeLibImport - into
  a package too) and Create Component Template (its name, its palette page and its icon). }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Vcl.WinForms;
{$ENDREGION}

type
  TIdeComponentWizards = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    procedure NewComponent;
    procedure InstallComponent;
    procedure ImportComponent;
    procedure CreateTemplate;
    { Import Component without its dialog (the command's arguments, a test): the type library in APath as a unit in
      AFolder, into APackage when not ''; the unit's file, or the error raised (ETypeLibImport) }
    function ImportTypeLibraryTo(const APath, AFolder, APackage: string): string;
  end;

{ Windows' folder and file dialogs over AOwner, starting in AStart ('' where it was); '' cancelled }
function PickFolder(AOwner: TWinForm; const AStart: string): string;
function PickFile(AOwner: TWinForm; const AFilter: string; ASave: Boolean; const AStart: string): string;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.IOUtils,
  System.Generics.Collections,
  System.Lang,
  Winapi.Windows,
  Winapi.ActiveX,
  Vcl.Base.Controls,
  Vcl.Controls,
  Vcl.Base.Dialogs,
  Vcl.WinControls,
  Vcl.Labels,
  Vcl.Edit,
  Vcl.ButtonEdit,
  Vcl.ComboBox,
  Vcl.Buttons,
  Vcl.ListBox,
  Vcl.ListView,
  LumiProjectFile,
  IdeTypeLibImport,
  IdeShell,
  IdeStrings,
  IdeMenus;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeComponentWizardsShell = class helper for TIdeComponentWizards
    function Shell: TIdeShell; inline;
  end;

function TIdeComponentWizardsShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeComponentWizards.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

{$REGION 'dialog parts'}

function AddLabel(ADialog: TWinForm; const ACaption: string): TLabel;
begin
  Result := TLabel.Create(ADialog);
  Result.Parent := ADialog;
  Result.Caption := ACaption;
end;

function AddEdit(ADialog: TWinForm; const AText: string): TEdit;
begin
  Result := TEdit.Create(ADialog);
  Result.Parent := ADialog;
  { the suggested name is typed over }
  Result.AutoSelect := True;
  Result.Text := AText;
end;

function AddCombo(ADialog: TWinForm; const AItems: TArray<string>; AEditable: Boolean): TComboBox;
begin
  Result := TComboBox.Create(ADialog);
  Result.Parent := ADialog;
  Result.Style := if AEditable then cbsDropDown else cbsDropDownList;
  for var Item in AItems do
    Result.Items.Add(Item);
end;


function PickFolder(AOwner: TWinForm; const AStart: string): string;
begin
  Result := '';
  var FolderDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
  try
    FolderDialog.Options := [fdoPickFolders];
    if AStart <> '' then
      FolderDialog.InitialDir := AStart;
    if FolderDialog.Execute(AOwner.Handle) then
      Result := FolderDialog.FileName;
  finally
    FolderDialog.Free;
  end;
end;

function PickFile(AOwner: TWinForm; const AFilter: string; ASave: Boolean; const AStart: string): string;
begin
  Result := '';
  var FileDialog: Vcl.Base.Dialogs.TFileDialog := if ASave then Vcl.Base.Dialogs.TFileDialog(Vcl.Base.Dialogs.TFileSaveDialog.Create(nil))
    else Vcl.Base.Dialogs.TFileDialog(Vcl.Base.Dialogs.TFileOpenDialog.Create(nil));
  try
    FileDialog.Filter := AFilter;
    if AStart <> '' then
      FileDialog.InitialDir := AStart;
    if FileDialog.Execute(AOwner.Handle) then
      Result := FileDialog.FileName;
  finally
    FileDialog.Free;
  end;
end;

{ the packages of the open group (their .fpk), the active project's first }
function GroupPackages(AShell: TIdeShell): TArray<string>;
begin
  Result := nil;
  var Active := AShell.ActivePackageFile;
  if Active <> '' then
    Result := [Active];
  for var Project in AShell.ProjectArea.GroupProjects do
    if DirectoryExists(Project) then
      for var Found in TDirectory.GetFiles(Project, '*.*') do
        if IsPackageFileName(Found) and not SameText(Found, Active) then
          Result := Result + [Found];
end;

{ the package box: (none) when ANone, the group's packages, (new package) }
function AddPackageCombo(ADialog: TWinForm; const APackages: TArray<string>; ANone: Boolean): TComboBox;
begin
  var Items: TArray<string> := nil;
  if ANone then
    Items := [SRes(@SPackageNone)];
  for var Package in APackages do
    Items := Items + [ChangeFileExt(ExtractFileName(Package), '') + '  (' + ExtractFileDir(Package) + ')'];
  Items := Items + [SRes(@SPackageNew)];
  Result := AddCombo(ADialog, Items, False);
  { the active project's package when there is one, else none (or a new one) }
  Result.ItemIndex := if ANone and (APackages = nil) then 0 else if ANone then 1 else 0;
end;

{ the package chosen: '' none; a new one made (a project of the group, beside the open one) }
function ChosenPackage(AShell: TIdeShell; ACombo: TComboBox; const APackages: TArray<string>; ANone: Boolean): string;
begin
  Result := '';
  var Index := ACombo.ItemIndex - (if ANone then 1 else 0);
  if Index < 0 then
    Exit;
  if Index <= High(APackages) then
    Exit(APackages[Index]);
  { (new package): beside the open project's folder, else in the documents' }
  var Parent := if AShell.FFolder <> '' then ExtractFileDir(ExcludeTrailingPathDelimiter(AShell.FFolder))
    else TPath.GetDocumentsPath;
  var Folder := AShell.NewPackageIn(Parent);
  if AShell.FFolder = '' then
    AShell.OpenFolder(Folder)
  else
    AShell.ProjectArea.AddProjectToGroup(Folder);
  Result := TPath.Combine(Folder, ExtractFileName(Folder) + PackageFileExtension);
end;

{ the unit into the package (when one), the project tree filled again, the unit opened }
procedure Placed(AShell: TIdeShell; const AUnitFile, APackage: string);
begin
  if APackage <> '' then
    AShell.AddUnitToPackage(APackage, AUnitFile);
  AShell.FillProjectTree;
  AShell.OpenFile(AUnitFile);
  { into a package: built and installed, as Delphi's wizards do }
  if APackage <> '' then
    AShell.BuildAndInstallPackage(APackage);
end;

{ the dialog's OK until ACheck finds nothing wrong (what it says is told, the dialog stays as it was filled) }
function Confirmed(ADialog: TWinForm; const ACheck: TFunc<string>): Boolean;
begin
  while ADialog.ShowModal = mrOk do
  begin
    var Problem := ACheck();
    if Problem = '' then
      Exit(True);
    Vcl.Base.Dialogs.ShowMessageBox(Problem, mkError);
  end;
  Result := False;
end;

{ a few rows with file names in them: as high as they are, wide enough for a path }
function RowsDialog(AShell: TIdeShell; const ACaption: string): TWinForm;
begin
  Result := AShell.ModalDialog(ACaption, dsSmall);
  Result.ClientWidth := 560;
end;

{ AText's file may be made or written: a new one, or its overwriting agreed to }
function MayWrite(const AFileName: string): Boolean;
begin
  Result := not FileExists(AFileName) or (Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SImportOverwrite), [AFileName]),
    mkConfirmation, [mbnYes, mbnNo]) = IDYES);
end;

{$ENDREGION}

{$REGION 'New Component'}

procedure TIdeComponentWizards.NewComponent;
begin
  { Delphi's: the classes components are made from, then the palette's }
  var Classes_: TArray<TClass> := [TComponent, Vcl.Controls.TCustomControl, Vcl.Controls.TGraphicControl];
  for var Registered in Shell.Palette.AllClasses do
    Classes_ := Classes_ + [Registered];
  var Dialog := RowsDialog(Shell, PlainCaption(SRes(@SCmdComponentNew)));
  try
    AddLabel(Dialog, SRes(@SPromptAncestor));
    var Names: TArray<string> := nil;
    for var Each in Classes_ do
      Names := Names + [Each.ClassName];
    TArray.Sort<string>(Names);
    var Ancestor := AddCombo(Dialog, Names, True);
    Ancestor.Text := 'TComponent';
    AddLabel(Dialog, SRes(@SPromptClassName));
    var ClassBox := AddEdit(Dialog, 'TMyComponent');
    AddLabel(Dialog, SRes(@SPromptPalettePage));
    var Page := AddCombo(Dialog, Shell.Palette.PageNames, True);
    Page.Text := 'Samples';
    AddLabel(Dialog, SRes(@SPromptUnitFile));
    var Folder := if Shell.FFolder <> '' then Shell.FFolder else TPath.GetDocumentsPath;
    var UnitTyped := False;
    var UnitBox: TButtonEdit := nil;
    UnitBox := NewBrowseEdit(Dialog, Dialog, TPath.Combine(Folder, 'MyComponent.pas'), procedure
      begin
        var Chosen := PickFile(Dialog, 'Pascal (*.pas)|*.pas', True, ExtractFileDir(UnitBox.Text));
        if Chosen = '' then
          Exit;
        UnitTyped := True;
        UnitBox.Text := ChangeFileExt(Chosen, '.pas');
      end);
    AddLabel(Dialog, SRes(@SPromptPackage));
    var Packages := GroupPackages(Shell);
    var Package := AddPackageCombo(Dialog, Packages, True);
    { Delphi's: the unit named after the class until a name is typed for it }
    UnitBox.OnChange := ToolButtonHandler(procedure begin UnitTyped := UnitTyped or UnitBox.Focused; end);
    ClassBox.OnChange := ToolButtonHandler(procedure
      begin
        if UnitTyped then
          Exit;
        var Base := ClassBox.Text.Trim;
        if Base.StartsWith('T') and (Length(Base) > 1) then
          Base := Copy(Base, 2, MaxInt);
        if IsValidIdent(Base) then
          UnitBox.Text := TPath.Combine(ExtractFileDir(UnitBox.Text), Base + '.pas');
      end);
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    var AncestorClass: TClass := nil;
    var UnitFile := '';
    if not Confirmed(Dialog, function: string
      begin
        Result := '';
        if not IsValidIdent(ClassBox.Text.Trim) then
          Exit(Format(SRes(@SComponentClassInvalid), [ClassBox.Text.Trim]));
        AncestorClass := nil;
        for var Each in Classes_ do
          if SameText(Each.ClassName, Ancestor.Text.Trim) then
          begin
            AncestorClass := Each;
            Break;
          end;
        if AncestorClass = nil then
          Exit(Format(SRes(@SComponentAncestorUnknown), [Ancestor.Text.Trim]));
        UnitFile := ChangeFileExt(UnitBox.Text.Trim, '.pas');
        if not IsValidIdent(ChangeFileExt(ExtractFileName(UnitFile), ''), True) then
          Exit(Format(SRes(@SUnitNameInvalid), [ExtractFileName(UnitFile)]));
      end) or not MayWrite(UnitFile) then
      Exit;
    var ClassName_ := ClassBox.Text.Trim;
    ForceDirectories(ExtractFileDir(UnitFile));
    Shell.WriteComponentUnit(AncestorClass, ClassName_, if Page.Text.Trim = '' then 'Samples' else Page.Text.Trim, UnitFile);
    Placed(Shell, UnitFile, ChosenPackage(Shell, Package, Packages, True));
  finally
    Dialog.Free;
  end;
end;

{$ENDREGION}

{$REGION 'Install Component'}

procedure TIdeComponentWizards.InstallComponent;
begin
  var Dialog := RowsDialog(Shell, PlainCaption(SRes(@SCmdComponentInstall)));
  try
    AddLabel(Dialog, SRes(@SPromptUnitFile));
    var UnitBox: TButtonEdit := nil;
    UnitBox := NewBrowseEdit(Dialog, Dialog, '', procedure
      begin
        var Chosen := PickFile(Dialog, 'Pascal (*.pas)|*.pas', False, ExtractFileDir(UnitBox.Text));
        if Chosen <> '' then
          UnitBox.Text := Chosen;
      end);
    { the unit in front }
    if Assigned(Shell.ActiveEditor) and Assigned(Shell.Tabs.ActivePage) and
      SameText(ExtractFileExt(Shell.Tabs.ActivePage.Hint), '.pas') then
      UnitBox.Text := Shell.Tabs.ActivePage.Hint;
    AddLabel(Dialog, SRes(@SPromptPackage));
    var Packages := GroupPackages(Shell);
    var Package := AddPackageCombo(Dialog, Packages, False);
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if not Confirmed(Dialog, function: string
      begin
        Result := if FileExists(UnitBox.Text.Trim) then '' else Format(SRes(@SUnitFileMissing), [UnitBox.Text.Trim]);
      end) then
      Exit;
    var UnitFile := UnitBox.Text.Trim;
    var Target := ChosenPackage(Shell, Package, Packages, False);
    if Target = '' then
      Exit;
    Shell.AddUnitToPackage(Target, UnitFile);
    Shell.FillProjectTree;
    Shell.OpenFile(Target);
    Shell.BuildAndInstallPackage(Target);
  finally
    Dialog.Free;
  end;
end;

{$ENDREGION}

{$REGION 'Import Component'}

function TIdeComponentWizards.ImportTypeLibraryTo(const APath, AFolder, APackage: string): string;
begin
  CoInitialize(nil);
  var UnitName: string;
  var Text := ImportTypeLibrary(APath, UnitName);
  ForceDirectories(AFolder);
  Result := TPath.Combine(AFolder, UnitName + '.pas');
  TFile.WriteAllText(Result, Text, TEncoding.UTF8);
  if APackage <> '' then
    Shell.AddUnitToPackage(APackage, Result);
end;

procedure TIdeComponentWizards.ImportComponent;
begin
  var Libraries := RegisteredTypeLibraries;
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdComponentImport)), dsLarge);
  try
    AddLabel(Dialog, SRes(@SImportFind));
    var Find := AddEdit(Dialog, '');
    AddLabel(Dialog, SRes(@SImportLibraries));
    { name, version and file in columns (Delphi's Import Component list); a header click sorts }
    var List := TListView.Create(Dialog);
    List.Parent := Dialog;
    List.ViewStyle := lvsReport;
    List.Columns.Add(SRes(@SImportColumnName), 300);
    List.Columns.Add(SRes(@SImportColumnVersion), 64);
    List.Columns.Add(SRes(@SImportColumnFile), 640);
    { a row's Libraries index in its Data: the order changes when a header sorts }
    var Fill := procedure
      begin
        List.BeginUpdate;
        try
          List.Items.Clear;
          var Text := LowerCase(Find.Text.Trim);
          for var Index := 0 to High(Libraries) do
            if (Text = '') or LowerCase(Libraries[Index].Name).Contains(Text) or
              LowerCase(Libraries[Index].Path).Contains(Text) then
            begin
              var Row := List.Items.Add(Libraries[Index].Name);
              Row.SubItems.Add(Libraries[Index].Version);
              Row.SubItems.Add(Libraries[Index].Path);
              Row.Data := TObject(Pointer(NativeInt(Index)));
            end;
        finally
          List.EndUpdate;
        end;
        if List.Items.Count > 0 then
          List.SelectedIndex := 0;
      end;
    Fill();
    Find.OnChange := ToolButtonHandler(Fill);
    { a type library that is not registered (a .tlb, or the .dll, .ocx or .exe it is in): at the list's top }
    var Add := TButton.Create(Dialog);
    Add.Parent := Dialog;
    Add.Caption := SRes(@SImportAddLibrary);
    Add.OnClick := ToolButtonHandler(procedure
      begin
        var Chosen := PickFile(Dialog, SRes(@STypeLibraryFiles) + ' (*.tlb;*.olb;*.dll;*.ocx;*.exe)|*.tlb;*.olb;*.dll;*.ocx;*.exe',
          False, '');
        if Chosen = '' then
          Exit;
        var Entry := Default(TTypeLibEntry);
        Entry.Name := ChangeFileExt(ExtractFileName(Chosen), '');
        Entry.Path := Chosen;
        Libraries := [Entry] + Libraries;
        Find.Text := '';
        Fill();
        List.SelectedIndex := 0;
      end);
    AddLabel(Dialog, SRes(@SPromptUnitFolder));
    var FolderBox: TButtonEdit := nil;
    FolderBox := NewBrowseEdit(Dialog, Dialog, if Shell.FFolder <> '' then Shell.FFolder else TPath.GetDocumentsPath, procedure
      begin
        var Chosen := PickFolder(Dialog, FolderBox.Text);
        if Chosen <> '' then
          FolderBox.Text := Chosen;
      end);
    AddLabel(Dialog, SRes(@SPromptPackage));
    var Packages := GroupPackages(Shell);
    var Package := AddPackageCombo(Dialog, Packages, True);
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    { OK is for a chosen library }
    var UnitText := '';
    var UnitFile := '';
    if not Confirmed(Dialog, function: string
      begin
        Result := '';
        if List.Selected = nil then
          Exit(SRes(@SImportNoneChosen));
        try
          CoInitialize(nil);
          var UnitName: string;
          UnitText := ImportTypeLibrary(Libraries[NativeInt(Pointer(List.Selected.Data))].Path, UnitName);
          UnitFile := TPath.Combine(FolderBox.Text.Trim, UnitName + '.pas');
        except
          on E: Exception do
            Result := Format(SRes(@SImportFailed), [E.Message]);
        end;
      end) or not MayWrite(UnitFile) then
      Exit;
    ForceDirectories(ExtractFileDir(UnitFile));
    TFile.WriteAllText(UnitFile, UnitText, TEncoding.UTF8);
    Placed(Shell, UnitFile, ChosenPackage(Shell, Package, Packages, True));
  finally
    Dialog.Free;
  end;
end;

{$ENDREGION}

{$REGION 'Create Component Template'}

procedure TIdeComponentWizards.CreateTemplate;
begin
  var Design := Shell.FormDesigner.ActiveDesign;
  if (Design = nil) or (Design.Designer.Selected = nil) then
    Exit;
  var Selected := Design.Designer.Selected;
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdComponentCreateTemplate)), dsSmall);
  try
    AddLabel(Dialog, SRes(@SPromptTemplateName));
    var NameBox := AddEdit(Dialog, Selected.ClassName + 'Template');
    AddLabel(Dialog, SRes(@SPromptPalettePage));
    var Page := AddCombo(Dialog, Shell.Palette.PageNames, True);
    Page.Text := 'Templates';
    { Delphi's palette icon: the selected component's, or another component's }
    AddLabel(Dialog, SRes(@SPromptTemplateIcon));
    var Names: TArray<string> := nil;
    for var Each in Shell.Palette.AllClasses do
      Names := Names + [Each.ClassName];
    TArray.Sort<string>(Names);
    var Icon := AddCombo(Dialog, Names, False);
    Icon.ItemIndex := Icon.Items.IndexOf(Selected.ClassName);
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    { its name is a file's }
    if not Confirmed(Dialog, function: string
      begin
        Result := if (NameBox.Text.Trim <> '') and (NameBox.Text.IndexOfAny(['\', '/', ':', '*', '?', '"', '<', '>', '|']) < 0) then ''
          else Format(SRes(@STemplateNameInvalid), [NameBox.Text.Trim]);
      end) then
      Exit;
    var TemplateName := NameBox.Text.Trim;
    if FileExists(TPath.Combine(Shell.TemplatesFolder, TemplateName + '.form')) and
      (Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SImportOverwrite), [TemplateName]), mkConfirmation, [mbnYes, mbnNo]) <> IDYES) then
      Exit;
    Shell.FormDesigner.CreateComponentTemplate(Design, TemplateName,
      if Page.Text.Trim = '' then 'Templates' else Page.Text.Trim,
      if Icon.ItemIndex >= 0 then Icon.Items[Icon.ItemIndex] else '');
  finally
    Dialog.Free;
  end;
end;

{$ENDREGION}

end.
