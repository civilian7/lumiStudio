unit IdeNewProject;

{ File > New > Project: the IDE's project types and the registered templates, the new project's name and details,
  where it goes, and the folder made with the standard layout (README.md, .gitignore, docs\) or the template's;
  File > New > Document: a Markdown document of the project's. Moved out of TIdeShell like IdeTests.

  A template is a folder with a template.json - data\projects\<id> beside the IDE, then the user's own in the settings
  folder's projects\ (one of the same id takes the IDE's place; data\projects\README.md shows one):
    "title", "description"  text, or one per language (an object of "ko", "en")
    "icon"                  the list's icon (an IDE icon name)
    "order"                 its place in the list
    "generator"             the IDE's code for the sources: vclApp, consoleApp, library, activeX, package, testProject; none: the files
                            only (a .lumiproj among them, or one made with the main file "main")
    "main"                  without a generator: the program's file (its name may use the placeholders)
    "folders"               the folders made in the project's
    "files"                 an object of "target": "source" - a file copied from the template's folder ("../common/x" too),
                            the placeholders replaced in its name and text
  The placeholders: $(Name) $(Title) $(Description) $(Company) $(Version) $(Year) $(Date). }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Json, Vcl.WinForms;
{$ENDREGION}

type
  TProjectTemplate = record
    Id: string;
    Folder: string;
    Title: string;
    Description: string;
    Icon: string;
    Generator: string;
    Main: string;
    Order: Integer;
    Folders: TArray<string>;
    FileTargets: TArray<string>;
    FileSources: TArray<string>;
    { the template's own placeholders ("texts"), in the IDE's language }
    TextNames: TArray<string>;
    TextValues: TArray<string>;
    { one of the IDE's project types (Kinds): the standard layout written by the IDE }
    BuiltIn: Boolean;
  end;

  TNewProjectDetails = record
    Name: string;
    Title: string;
    Description: string;
    Company: string;
    Version: string;
    { the folder the project's folder goes in }
    Location: string;
    AddToGroup: Boolean;
  end;

  TIdeNewProject = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { the IDE's project types: VCL application, console application, package, test project }
    function Kinds: TArray<TProjectTemplate>;
    { the registered templates, by their order }
    function Templates: TArray<TProjectTemplate>;
    { a project type's or a template's (the types first) }
    function FindTemplate(const AId: string; out ATemplate: TProjectTemplate): Boolean;
    { Tools > Options > IDE Environment's default project folder; none set: Documents\lumiStudio\Projects }
    function DefaultFolder: string;
    { the first APrefix<n> with no folder in ALocation }
    function FreeName(const ALocation, APrefix: string): string;
    { why ADetails can not make a project ('' they can) }
    function Problem(const ADetails: TNewProjectDetails): string;
    { the project made and opened (added to the group when ADetails says so): its folder }
    function CreateProject(const ATemplate: TProjectTemplate; const ADetails: TNewProjectDetails): string;
    { the dialog: ATemplateId chosen first ('' the first one), AAddToGroup its check box's start }
    procedure NewProjectDialog(const ATemplateId: string; AAddToGroup: Boolean);
    { a Markdown document: its kind chosen (blank, README, change log, design note), its name asked, made in AFolder
      (a relative name's base: the project's folder) and opened }
    procedure NewDocument(const AFolder: string);
    { the settings folder's projects\: the user's templates }
    function UserTemplatesFolder: string;
    { Project > Make Project Template: the open project's files (not the build's out\, not .git) copied into a template
      of the user's, its name made $(Name) (in the files' names and, as a whole word, in their text); its title and
      description asked. The template's folder ('' none made) }
    function SaveAsTemplate: string;
  end;

{ a text of a template's or a repository item's JSON: itself, or the IDE's language's of several (English, then any, when
  it has none) }
function LocalText(ADoc: TJsonObject; const AName: string): string;

implementation

{$REGION 'uses'}
uses
  System.Classes, System.IOUtils, System.Lang, System.UITypes, Winapi.Windows, Win32.UI.Shell,
  Vcl.Base.Controls, Vcl.Base.Forms, Vcl.Base.Dialogs, Vcl.Labels, Vcl.Edit, Vcl.ButtonEdit, Vcl.ListBox, Vcl.CheckControls,
  Vcl.InputDialog, System.Math, Insight.Format, IdeShell, IdeStrings, IdeFiles, IdeMenus, LumiProjectFile, LumiNewProject;
{$ENDREGION}

type
  TIdeNewProjectShell = class helper for TIdeNewProject
    function Shell: TIdeShell; inline;
  end;

function TIdeNewProjectShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeNewProject.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

function LocalText(ADoc: TJsonObject; const AName: string): string;
begin
  Result := '';
  if ADoc.Types[AName] = jdtString then
    Exit(ADoc.S[AName]);
  if ADoc.Types[AName] <> jdtObject then
    Exit;
  var Texts := ADoc.O[AName];
  if Texts.Types[CurrentLangCode] = jdtString then
    Exit(Texts.S[CurrentLangCode]);
  if Texts.Types['en'] = jdtString then
    Exit(Texts.S['en']);
  if Texts.Count > 0 then
    Result := Texts.Items[0]^.Value;
end;

function ReadTemplate(const AFolder: string; out ATemplate: TProjectTemplate): Boolean;
begin
  Result := False;
  ATemplate := Default(TProjectTemplate);
  var InfoFile := TPath.Combine(AFolder, 'template.json');
  if not FileExists(InfoFile) then
    Exit;
  var Doc := ParseJsonObject(TFile.ReadAllText(InfoFile, TEncoding.UTF8));
  if Doc = nil then
    Exit;
  try
    ATemplate.Id := ExtractFileName(ExcludeTrailingPathDelimiter(AFolder));
    ATemplate.Folder := AFolder;
    ATemplate.Title := LocalText(Doc, 'title');
    if ATemplate.Title = '' then
      ATemplate.Title := ATemplate.Id;
    ATemplate.Description := LocalText(Doc, 'description');
    ATemplate.Icon := if Doc.Types['icon'] = jdtString then Doc.S['icon'] else 'project-app';
    ATemplate.Generator := if Doc.Types['generator'] = jdtString then Doc.S['generator'] else '';
    ATemplate.Main := if Doc.Types['main'] = jdtString then Doc.S['main'] else '';
    ATemplate.Order := if Doc.Contains('order') then Doc.I['order'] else 1000;
    if Doc.Types['folders'] = jdtArray then
      for var I := 0 to Doc.A['folders'].Count - 1 do
        ATemplate.Folders := ATemplate.Folders + [Doc.A['folders'].S[I]];
    if Doc.Types['files'] = jdtObject then
      for var I := 0 to Doc.O['files'].Count - 1 do
      begin
        ATemplate.FileTargets := ATemplate.FileTargets + [Doc.O['files'].Names[I]];
        ATemplate.FileSources := ATemplate.FileSources + [Doc.O['files'].Items[I]^.Value];
      end;
    if Doc.Types['texts'] = jdtObject then
      for var I := 0 to Doc.O['texts'].Count - 1 do
      begin
        var TextName := Doc.O['texts'].Names[I];
        ATemplate.TextNames := ATemplate.TextNames + [TextName];
        ATemplate.TextValues := ATemplate.TextValues + [LocalText(Doc.O['texts'], TextName)];
      end;
    Result := True;
  finally
    Doc.Free;
  end;
end;

function TIdeNewProject.Templates: TArray<TProjectTemplate>;
begin
  Result := nil;
  for var Library_ in [ExtractFilePath(ParamStr(0)) + 'data\projects', UserTemplatesFolder] do
    if DirectoryExists(Library_) then
      for var Folder in TDirectory.GetDirectories(Library_) do
      begin
        var Template: TProjectTemplate;
        if not ReadTemplate(Folder, Template) then
          Continue;
        { the user's of the same id in the IDE's place }
        var At := -1;
        for var I := 0 to High(Result) do
          if SameText(Result[I].Id, Template.Id) then
            At := I;
        if At >= 0 then
          Result[At] := Template
        else
          Result := Result + [Template];
      end;
  { by order, then title }
  for var I := 1 to High(Result) do
  begin
    var Moving := Result[I];
    var J := I - 1;
    while (J >= 0) and ((Result[J].Order > Moving.Order) or
      ((Result[J].Order = Moving.Order) and (AnsiCompareText(Result[J].Title, Moving.Title) > 0))) do
    begin
      Result[J + 1] := Result[J];
      Dec(J);
    end;
    Result[J + 1] := Moving;
  end;
end;

function TIdeNewProject.Kinds: TArray<TProjectTemplate>;
begin
  Result := nil;
  var Ids: TArray<string> := ['vclApp', 'consoleApp', 'library', 'activeX', 'package', 'testProject'];
  var Titles: TArray<string> := [PlainCaption(SRes(@SCmdFileNewVclApp)), PlainCaption(SRes(@SCmdFileNewConsoleApp)),
    PlainCaption(SRes(@SCmdFileNewLibrary)), PlainCaption(SRes(@SCmdFileNewActiveX)), PlainCaption(SRes(@SCmdFileNewPackage)),
    SRes(@SNewTestProject)];
  var Descriptions: TArray<string> := [SRes(@SProjectKindVclApp), SRes(@SProjectKindConsoleApp),
    SRes(@SProjectKindLibrary), SRes(@SProjectKindActiveX), SRes(@SProjectKindPackage), SRes(@SProjectKindTestProject)];
  var Icons: TArray<string> := ['layout', 'terminal', 'function', 'rect', 'project-package', 'project-app'];
  for var I := 0 to High(Ids) do
  begin
    var Kind := Default(TProjectTemplate);
    Kind.Id := Ids[I];
    Kind.Title := Titles[I];
    Kind.Description := Descriptions[I];
    Kind.Icon := Icons[I];
    Kind.Generator := Ids[I];
    Kind.Order := I;
    Kind.BuiltIn := True;
    Result := Result + [Kind];
  end;
end;

function TIdeNewProject.FindTemplate(const AId: string; out ATemplate: TProjectTemplate): Boolean;
begin
  Result := False;
  ATemplate := Default(TProjectTemplate);
  for var Template in Kinds + Templates do
    if SameText(Template.Id, AId) then
    begin
      ATemplate := Template;
      Exit(True);
    end;
end;

function TIdeNewProject.DefaultFolder: string;
begin
  Result := Trim(Shell.Options.ProjectsFolder);
  if Result = '' then
    Result := TPath.Combine(TPath.GetDocumentsPath, 'lumiStudio\Projects');
end;

function TIdeNewProject.FreeName(const ALocation, APrefix: string): string;
begin
  var Number := 1;
  while DirectoryExists(TPath.Combine(ALocation, APrefix + IntToStr(Number))) do
    Inc(Number);
  Result := APrefix + IntToStr(Number);
end;

{ the name a template's projects are numbered by (Delphi's Project1, Package1) }
function NamePrefix(const ATemplate: TProjectTemplate): string;
begin
  if SameText(ATemplate.Generator, 'package') then
    Result := 'Package'
  else if SameText(ATemplate.Generator, 'testProject') then
    Result := 'TestProject'
  else
    Result := 'Project';
end;

function TIdeNewProject.Problem(const ADetails: TNewProjectDetails): string;
begin
  Result := '';
  if not IsValidIdent(ADetails.Name) or IsReservedWord(ADetails.Name) then
    Exit(Format(SRes(@SNewProjectBadName), [ADetails.Name]));
  { a full path on a drive that is there: another would be made below the IDE's current folder, or nowhere }
  var Location := Trim(ADetails.Location).Replace('/', '\');
  var Drive := ExtractFileDrive(Location);
  if (Drive = '') or (Drive.EndsWith(':') and (Copy(Location, Length(Drive) + 1, 1) <> '\')) or
    not DirectoryExists(Drive + '\') then
    Exit(Format(SRes(@SNewProjectBadLocation), [Location]));
  var Folder := TPath.Combine(Trim(ADetails.Location), ADetails.Name);
  if DirectoryExists(Folder) or FileExists(Folder) then
    Exit(Format(SRes(@SNewProjectExists), [Folder]));
end;

function Placeheld(const AText: string; const ADetails: TNewProjectDetails): string;
begin
  Result := AText.Replace('$(Name)', ADetails.Name).Replace('$(Title)', ADetails.Title)
    .Replace('$(Description)', ADetails.Description).Replace('$(Company)', ADetails.Company)
    .Replace('$(LowerName)', LowerCase(ADetails.Name)).Replace('$(Version)', ADetails.Version).Replace('$(Year)', FormatDateTime('yyyy', Now))
    .Replace('$(Date)', FormatDateTime('yyyy-mm-dd', Now));
end;

{ the details in the project's file: its title, description and version information (Project Options > Application,
  Version Info) }
procedure WriteDetails(const AFolder: string; const ADetails: TNewProjectDetails);
begin
  var ProjectFile := ProjectFileFor(AFolder);
  if not FileExists(ProjectFile) then
    Exit;
  var Doc := ParseJsonObject(TFile.ReadAllText(ProjectFile, TEncoding.UTF8));
  if Doc = nil then
    Exit;
  try
    if (ADetails.Title <> '') and not SameText(ADetails.Title, ADetails.Name) then
      Doc.S['title'] := ADetails.Title;
    if ADetails.Description <> '' then
      Doc.S['description'] := ADetails.Description;
    if (ADetails.Version <> '') or (ADetails.Company <> '') then
    begin
      var Info := Doc.O['versionInfo'];
      Info.S['version'] := if ADetails.Version <> '' then ADetails.Version else '1.0.0';
      Info.I['language'] := if CurrentLangCode = 'ko' then 1042 else 1033;
      var Strings := Info.O['strings'];
      if ADetails.Company <> '' then
      begin
        Strings.S['CompanyName'] := ADetails.Company;
        Strings.S['LegalCopyright'] := '© ' + FormatDateTime('yyyy', Now) + ' ' + ADetails.Company;
      end;
      Strings.S['ProductName'] := if ADetails.Title <> '' then ADetails.Title else ADetails.Name;
      if ADetails.Description <> '' then
        Strings.S['FileDescription'] := ADetails.Description;
    end;
    TFile.WriteAllText(ProjectFile, Doc.ToJSON(False) + sLineBreak, TEncoding.UTF8);
  finally
    Doc.Free;
  end;
end;

{ a text file the template's placeholders may go in (not an icon, an image, a library) }
function IsTextFile(const AFileName: string): Boolean;
begin
  var Bytes := TFile.ReadAllBytes(AFileName);
  for var I := 0 to Min(High(Bytes), 8191) do
    if Bytes[I] = 0 then
      Exit(False);
  Result := True;
end;

function TIdeNewProject.CreateProject(const ATemplate: TProjectTemplate; const ADetails: TNewProjectDetails): string;
begin
  var Location := Trim(ADetails.Location);
  Result := TPath.Combine(Location, ADetails.Name);
  if not ForceDirectories(Result) then
    raise Exception.Create(Format(SRes(@SNewProjectBadLocation), [Location]));
  var Tested := Shell.FFolder;
  { in the place of what is open: that closed first - kept open (its changes not given up), nothing is made }
  var InGroup := ADetails.AddToGroup and (Shell.FFolder <> '');
  if not InGroup and not Shell.CloseProjectAndGroup then
  begin
    System.SysUtils.RemoveDir(Result);
    Exit('');
  end;

  { the sources }
  var Main := '';
  var Generator := LowerCase(ATemplate.Generator);
  if Generator = 'vclapp' then
    Main := Shell.WriteVclApplication(Result, ADetails.Name)
  else if Generator = 'consoleapp' then
    Main := Shell.WriteConsoleApplication(Result, ADetails.Name)
  else if Generator = 'library' then
    Main := Shell.WriteLibrary(Result, ADetails.Name)
  else if Generator = 'activex' then
    Main := Shell.WriteActiveX(Result, ADetails.Name)
  else if Generator = 'package' then
    Main := Shell.WritePackage(Result, ADetails.Name)
  else if Generator = 'testproject' then
  begin
    Shell.Testing.WriteTestProject(Result, ADetails.Name, if ADetails.AddToGroup then Tested else '');
    Main := TPath.Combine(Result, ADetails.Name + ProgramFileExtension);
  end;

  { the standard layout: what the project is (README), what git leaves out (the build's out\), its documents }
  if ATemplate.BuiltIn then
  begin
    TFile.WriteAllText(TPath.Combine(Result, 'README.md'), '# ' + ADetails.Title + sLineBreak +
      (if ADetails.Description <> '' then sLineBreak + ADetails.Description + sLineBreak else ''), TEncoding.UTF8);
    TFile.WriteAllText(TPath.Combine(Result, '.gitignore'), '# the build (lumi build, lumi package)' + sLineBreak + 'out/' +
      sLineBreak, TEncoding.UTF8);
    ForceDirectories(TPath.Combine(Result, 'docs'));
  end;

  { the template's folders and files }
  for var Folder in ATemplate.Folders do
    ForceDirectories(TPath.Combine(Result, Placeheld(Folder, ADetails)));
  for var I := 0 to High(ATemplate.FileTargets) do
  begin
    var Source := ExpandFileName(TPath.Combine(ATemplate.Folder, ATemplate.FileSources[I].Replace('/', '\')));
    if not FileExists(Source) then
      Continue;
    var Target := TPath.Combine(Result, Placeheld(ATemplate.FileTargets[I], ADetails).Replace('/', '\'));
    if FileExists(Target) then
      Continue;
    ForceDirectories(ExtractFileDir(Target));
    if IsTextFile(Source) then
    begin
      var Text := ReadSourceText(Source);
      for var J := 0 to High(ATemplate.TextNames) do
        Text := Text.Replace('$(' + ATemplate.TextNames[J] + ')', ATemplate.TextValues[J]);
      TFile.WriteAllText(Target, Placeheld(Text, ADetails), TEncoding.UTF8);
    end
    else
      TFile.Copy(Source, Target, False);
  end;
  if (Main = '') and (ATemplate.Main <> '') then
    Main := TPath.Combine(Result, Placeheld(ATemplate.Main, ADetails));
  if not FileExists(ProjectFileFor(Result)) and (Main <> '') then
    TFile.WriteAllText(NewProjectFileOf(Result, ADetails.Name), Shell.ProjectArea.NewProjectSettings(ExtractFileName(Main)) +
      sLineBreak, TEncoding.UTF8);
  { every new program has an icon: a template that names none, or one that is not there, gets the default one }
  if SameText(ExtractFileExt(Main), ProgramFileExtension) and not IsListed(Generator, ['testproject', 'library', 'activex']) then
  begin
    var Icon := Shell.ProjectArea.ReadProjectApplication(Result).Icon;
    if (Icon = '') or not FileExists(TPath.Combine(Result, Icon.Replace('/', '\'))) then
      Shell.ProjectArea.AddDefaultIcon(Result, ADetails.Name);
  end;
  WriteDetails(Result, ADetails);
  WriteAgentsFile(Result, ADetails.Name, if Generator = 'vclapp' then 'app' else if Generator = 'consoleapp' then 'console'
    else if Generator = 'testproject' then 'test' else if FileExists(TPath.Combine(Result, 'app.css')) or
    (Length(TDirectory.GetFiles(Result, '*.form')) > 0) then 'app' else '');

  { opened: in the group, or in the place of what was open }
  if InGroup then
    Shell.ProjectArea.AddProjectToGroup(Result);
  Shell.OpenFolder(Result);
  if Shell.Options.WelcomeCloseOnNew then
    Shell.StartPage.CloseWelcome;
  if Generator = 'vclapp' then
    Shell.AddMainForm(Main)
  else if Generator = 'activex' then
    Shell.FormDesigner.OpenDesign(TPath.Combine(Result, 'Unit1.form'))
  else if FileExists(Main) then
    Shell.OpenFile(Main);
end;

procedure TIdeNewProject.NewProjectDialog(const ATemplateId: string; AAddToGroup: Boolean);
begin
  { the IDE's project types, then the registered templates, each under its heading }
  var BuiltIn := Kinds;
  var Registered := Templates;
  var Found := BuiltIn + Registered;
  var Dialog := Shell.ModalDialog(SRes(@SNewProjectCaption), dsLarge);
  try
    var List := TListBox.Create(Dialog);
    List.Parent := Dialog;
    { the list's rows: the type or template each one is (-1 a heading) }
    var Rows: TArray<Integer> := nil;
    var Chosen := 0;
    for var I := 0 to High(Found) do
    begin
      if I = 0 then
      begin
        List.AddGroupHeader(SRes(@SNewProjectKinds)).Height := 26;
        Rows := Rows + [-1];
      end
      else if I = Length(BuiltIn) then
      begin
        List.AddGroupHeader(SRes(@SNewProjectUserTemplates)).Height := 26;
        Rows := Rows + [-1];
      end;
      var Item := Vcl.ListBox.TListItem(List.Items.Add(Found[I].Title));
      Item.IconName := Found[I].Icon;
      Rows := Rows + [I];
      if SameText(Found[I].Id, ATemplateId) then
        Chosen := I;
    end;
    var Location := DefaultFolder;
    var AutoName := FreeName(Location, NamePrefix(Found[Chosen]));
    var Fields: TArray<TEdit> := nil;
    var Captions: TArray<string> := [SRes(@SNewProjectName), SRes(@SNewProjectTitle), SRes(@SNewProjectDescription),
      SRes(@SNewProjectCompany), SRes(@SNewProjectVersion)];
    var Values: TArray<string> := [AutoName, '', '', Shell.Options.NewProjectCompany, '1.0.0'];
    for var I := 0 to High(Captions) do
    begin
      var Caption := TLabel.Create(Dialog);
      Caption.Parent := Dialog;
      Caption.Caption := Captions[I];
      var Field := TEdit.Create(Dialog);
      Field.Parent := Dialog;
      Field.Text := Values[I];
      Caption.FocusControl := Field;
      Fields := Fields + [Field];
    end;
    var LocationLabel := TLabel.Create(Dialog);
    LocationLabel.Parent := Dialog;
    LocationLabel.Caption := SRes(@SNewProjectLocation);
    var LocationBox: TButtonEdit := nil;
    LocationBox := NewBrowseEdit(Dialog, Dialog, Location, procedure
      begin
        var FolderDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
        try
          FolderDialog.Options := [fdoPickFolders];
          if FolderDialog.Execute(Dialog.Handle) then
            LocationBox.Text := FolderDialog.FileName;
        finally
          FolderDialog.Free;
        end;
      end);
    LocationLabel.FocusControl := LocationBox;
    var GroupBox := TCheckBox.Create(Dialog);
    GroupBox.Parent := Dialog;
    GroupBox.Caption := SRes(@SNewProjectAddToGroup);
    GroupBox.Checked := AAddToGroup and (Shell.FFolder <> '');
    GroupBox.Enabled := Shell.FFolder <> '';
    var FolderLabel := TLabel.Create(Dialog);
    FolderLabel.Parent := Dialog;
    var About: TLabel := nil;
    var ShowFolder := procedure
      begin
        FolderLabel.Caption := Format(SRes(@SNewProjectFolder), [TPath.Combine(Trim(LocationBox.Text), Trim(Fields[0].Text))]);
      end;
    ShowFolder();
    Fields[0].OnChange := ToolButtonHandler(ShowFolder);
    LocationBox.OnChange := ToolButtonHandler(ShowFolder);
    { another template: the name its own (Package1) while it is still the one given }
    List.OnSelect := ToolListChangeHandler(List, procedure(ARow: Integer)
      begin
        if (ARow < 0) or (ARow > High(Rows)) or (Rows[ARow] < 0) then
          Exit;
        var Index := Rows[ARow];
        if Fields[0].Text = AutoName then
        begin
          AutoName := FreeName(Trim(LocationBox.Text), NamePrefix(Found[Index]));
          Fields[0].Text := AutoName;
        end;
        Chosen := Index;
        ShowFolder();
        if Assigned(About) then
          About.Caption := Found[Index].Description;
      end);
    Shell.DialogButtons(Dialog);
    Shell.ArrangeListBeside(Dialog, List, []);
    { as high as the fields (no room left empty below them): the list beside them, the chosen one's description
      under the list }
    var AboutHeight := 72;
    var Bottom := FolderLabel.Top + FolderLabel.Height;
    List.Height := Max(Bottom - List.Top - AboutHeight - 8, 160);
    About := TLabel.Create(Dialog);
    About.Parent := Dialog;
    About.WordWrap := True;
    About.SetBounds(List.Left, List.Top + List.Height + 8, List.Width, AboutHeight);
    About.Caption := Found[Chosen].Description;
    Dialog.ClientHeight := Max(Bottom, About.Top + About.Height) + 16 + 44;
    for var Row := 0 to High(Rows) do
      if Rows[Row] = Chosen then
        List.SelectedIndex := Row;
    Dialog.ActiveControl := Fields[0];
    while True do
    begin
      if Dialog.ShowModal <> mrOk then
        Exit;
      var Details := Default(TNewProjectDetails);
      Details.Name := Trim(Fields[0].Text);
      Details.Title := Trim(Fields[1].Text);
      Details.Description := Trim(Fields[2].Text);
      Details.Company := Trim(Fields[3].Text);
      Details.Version := Trim(Fields[4].Text);
      Details.Location := Trim(LocationBox.Text);
      Details.AddToGroup := GroupBox.Checked;
      if Details.Title = '' then
        Details.Title := Details.Name;
      var Why := Problem(Details);
      if Why <> '' then
      begin
        Vcl.Base.Dialogs.ShowMessageBox(Why);
        Continue;
      end;
      Shell.Options.NewProjectCompany := Details.Company;
      Shell.Settings.SaveOptions;
      Dialog.Hide;
      try
        CreateProject(Found[Chosen], Details);
      except
        on E: Exception do
        begin
          { its folder could not be made: asked again, with what was typed }
          if DirectoryExists(TPath.Combine(Details.Location, Details.Name)) then
            raise;
          Vcl.Base.Dialogs.ShowMessageBox(E.Message, mkError);
          Continue;
        end;
      end;
      Exit;
    end;
  finally
    Dialog.Free;
  end;
end;

function TIdeNewProject.UserTemplatesFolder: string;
begin
  Result := ExtractFilePath(Shell.RecentFile) + 'projects';
end;

{ a project's files for a template: not the build's, git's or an editor's leftovers }
function TemplateFiles(const AFolder, ARelative: string): TArray<string>;
begin
  Result := nil;
  var Here := TPath.Combine(AFolder, ARelative);
  for var FileName in TDirectory.GetFiles(Here) do
  begin
    var Extension := LowerCase(ExtractFileExt(FileName));
    if (Extension = '.exe') or (Extension = '.dbg') or (Extension = '.bak') or (Extension = '.tmp') or
      ExtractFileName(FileName).StartsWith('~') or (Extension.StartsWith('.~')) then
      Continue;
    Result := Result + [TPath.Combine(ARelative, ExtractFileName(FileName))];
  end;
  for var Folder in TDirectory.GetDirectories(Here) do
  begin
    var Name := LowerCase(ExtractFileName(Folder));
    if (ARelative = '') and ((Name = 'out') or (Name = 'dcu') or (Name = 'dist') or (Name = 'installer')) then
      Continue;
    if Name.StartsWith('.') and (Name <> '.vscode') then
      Continue;
    Result := Result + TemplateFiles(AFolder, TPath.Combine(ARelative, ExtractFileName(Folder)));
  end;
end;

{ AText with AWord, where it is a whole word (an identifier's letters not on either side), as AWith }
function ReplaceWord(const AText, AWord, AWith: string): string;
begin
  Result := '';
  var IsPart := function(AChar: Char): Boolean
    begin
      Result := CharInSet(AChar, ['A'..'Z', 'a'..'z', '0'..'9', '_']);
    end;
  var I := 1;
  while I <= Length(AText) do
  begin
    if (Copy(AText, I, Length(AWord)) = AWord) and ((I = 1) or not IsPart(AText[I - 1])) and
      ((I + Length(AWord) > Length(AText)) or not IsPart(AText[I + Length(AWord)])) then
    begin
      Result := Result + AWith;
      Inc(I, Length(AWord));
    end
    else
    begin
      Result := Result + AText[I];
      Inc(I);
    end;
  end;
end;

function TIdeNewProject.SaveAsTemplate: string;
begin
  Result := '';
  var Project := ExcludeTrailingPathDelimiter(Shell.FFolder);
  if Project = '' then
    Exit;
  var Name := ProjectNameOf(Project);
  { the title and description asked (the project's own first) }
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdProjectSaveAsTemplate)), dsSmall);
  var Title := '';
  var Description := '';
  try
    var TitleLabel := TLabel.Create(Dialog);
    TitleLabel.Parent := Dialog;
    TitleLabel.Caption := SRes(@SNewProjectTitle);
    var TitleBox := TEdit.Create(Dialog);
    TitleBox.Parent := Dialog;
    TitleBox.Text := Shell.ProjectArea.ReadProjectSetting(Project, 'title');
    if TitleBox.Text = '' then
      TitleBox.Text := Name;
    TitleLabel.FocusControl := TitleBox;
    var AboutLabel := TLabel.Create(Dialog);
    AboutLabel.Parent := Dialog;
    AboutLabel.Caption := SRes(@SNewProjectDescription);
    var AboutBox := TEdit.Create(Dialog);
    AboutBox.Parent := Dialog;
    AboutBox.Text := Shell.ProjectArea.ReadProjectSetting(Project, 'description');
    AboutLabel.FocusControl := AboutBox;
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    Dialog.ActiveControl := TitleBox;
    if Dialog.ShowModal <> mrOk then
      Exit;
    Title := Trim(TitleBox.Text);
    Description := Trim(AboutBox.Text);
  finally
    Dialog.Free;
  end;
  if Title = '' then
    Title := Name;

  var Target := TPath.Combine(UserTemplatesFolder, Name);
  if DirectoryExists(Target) then
  begin
    if Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@STemplateReplaceAsk), [Target]), mkConfirmation, [mbnYes, mbnNo]) <> IDYES then
      Exit;
    TDirectory.Delete(Target, True);
  end;

  { the files under files\, as they are; their places in the new project with $(Name) for the project's name }
  var Info := TJsonObject.Create;
  try
    Info.S['title'] := Title;
    Info.S['description'] := Description;
    Info.S['icon'] := if IsPackageFileName(Shell.ProjectArea.ReadProjectSetting(Project, 'main')) then 'project-package' else 'project-app';
    Info.I['order'] := 100;
    var Main := Shell.ProjectArea.ReadProjectSetting(Project, 'main');
    var Files := Info.O['files'];
    for var Relative in TemplateFiles(Project, '') do
    begin
      var Source := TPath.Combine(Project, Relative);
      var Stored := TPath.Combine(TPath.Combine(Target, 'files'), Relative);
      ForceDirectories(ExtractFileDir(Stored));
      var Stem := ChangeFileExt(ExtractFileName(Relative), '');
      var Placed := Relative;
      if SameText(Stem, Name) then
        Placed := TPath.Combine(ExtractFilePath(Relative), '$(Name)' + ExtractFileExt(Relative));
      if IsTextFile(Source) then
        TFile.WriteAllText(Stored, ReplaceWord(ReadSourceText(Source), Name, '$(Name)'), TEncoding.UTF8)
      else
        TFile.Copy(Source, Stored, True);
      Files.S[ExcludeTrailingPathDelimiter(Placed).Replace('\', '/')] := 'files/' + Relative.Replace('\', '/');
    end;
    if Main <> '' then
      Info.S['main'] := ReplaceWord(Main, Name, '$(Name)');
    ForceDirectories(Target);
    TFile.WriteAllText(TPath.Combine(Target, 'template.json'), Info.ToJSON(False) + sLineBreak, TEncoding.UTF8);
  finally
    Info.Free;
  end;
  Shell.Log(Format(SRes(@SLogTemplateSaved), [Target]));
  Result := Target;
end;

procedure TIdeNewProject.NewDocument(const AFolder: string);
begin
  var Folder := AFolder;
  if Folder = '' then
    Folder := Shell.FFolder;
  if Folder = '' then
    Exit;
  var Titles: TArray<string> := [SRes(@SDocTemplateBlank), SRes(@SDocTemplateReadme), SRes(@SDocTemplateChangelog), SRes(@SDocTemplateDesign)];
  var Names: TArray<string> := ['', 'README.md', 'CHANGELOG.md', ''];
  var Icons: TArray<string> := ['file', 'file', 'file', 'file'];
  var Details: TArray<string> := ['', '', '', ''];
  var Kind: Integer := Shell.ChooseOfFew(PlainCaption(SRes(@SCmdFileNewDocument)), Titles, Icons, Details);
  if Kind < 0 then
    Exit;
  { README and the change log beside the project, the others in docs\ (a folder chosen in the tree: there) }
  var Base := Folder;
  if SameText(ExcludeTrailingPathDelimiter(Folder), ExcludeTrailingPathDelimiter(Shell.FFolder)) and (Names[Kind] = '') then
    Base := TPath.Combine(Folder, 'docs');
  var Name: string := Names[Kind];
  if Name = '' then
  begin
    var Number := 1;
    while FileExists(TPath.Combine(Base, Format('Document%d.md', [Number]))) do
      Inc(Number);
    Name := Format('Document%d.md', [Number]);
  end;
  if not InputQuery(DialogCaption(SRes(@SCmdFileNewDocument)), SRes(@SNewDocumentName), Name) then
    Exit;
  Name := Trim(Name).Replace('/', '\');
  if Name = '' then
    Exit;
  if ExtractFileExt(Name) = '' then
    Name := Name + '.md';
  var Target := ExpandFileName(TPath.Combine(Base, Name));
  if FileExists(Target) then
  begin
    Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SNewDocumentExists), [Target]));
    Exit;
  end;
  var Heading := ChangeFileExt(ExtractFileName(Target), '');
  var Text := '';
  case Kind of
    1:
      Text := '# ' + ProjectNameOf(Shell.FFolder) + sLineBreak + sLineBreak + Shell.ProjectArea.ReadProjectSetting(Shell.FFolder, 'description') + sLineBreak;
    2:
      Text := '# ' + SRes(@SDocTemplateChangelog) + sLineBreak + sLineBreak + '## ' + FormatDateTime('yyyy-mm-dd', Now) + sLineBreak + sLineBreak + '- ' + sLineBreak;
  else
    Text := '# ' + Heading + sLineBreak + sLineBreak;
  end;
  ForceDirectories(ExtractFileDir(Target));
  TFile.WriteAllText(Target, Text, TEncoding.UTF8);
  Shell.FillProjectTree;
  Shell.OpenFile(Target);
end;

end.
