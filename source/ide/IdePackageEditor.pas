unit IdePackageEditor;

{ Delphi's Package Editor: a package's (.fpk) contains and requires listed; units added (a file, its folder on the
  project's paths) and required packages added, either removed; the package compiled, installed, its options -
  the .fpk written at once (an open editor of it shows the new text). The sections are read and written here as
  text; the commands package.info, package.add and package.remove do the same with arguments. }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, Vcl.WinForms;
{$ENDREGION}

const
  PackageContains = 'contains';
  PackageRequires = 'requires';

{ a section's entries as written, comments left out: Unit1, or Unit2 in 'sub\Unit2.pas' }
function PackageEntries(const AText, ASection: string): TArray<string>;
{ an entry's name: its first word }
function PackageEntryName(const AEntry: string): string;
{ the text with the section's entries replaced (no entries: the section taken out; no section yet: put before
  contains for requires, before the final end. for contains) }
function WithPackageEntries(const AText, ASection: string; const AEntries: TArray<string>): string;

{ the text with one entry added at the section's end, or taken out: the rest, comments too, stays as written }
function WithPackageEntry(const AText, ASection, AEntry: string): string;
function WithoutPackageEntry(const AText, ASection, AName: string): string;

type
  TIdePackageEditor = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { the active project's package, else the open editor's .fpk; '' none }
    function PackageFile: string;
    { the file's text; its open editor's when that has changes not yet saved }
    function PackageText(const AFileName: string): string;
    { the file's new text written (and given to its open editor) }
    procedure WritePackage(const AFileName, AText: string);
    { what AFileName may require and does not yet: the platform's packages, those installed in the IDE and the open
      group's }
    function PackagesToRequire(const AFileName: string): TArray<string>;
    { a required package added (once) }
    function AddRequires(const AFileName, AName: string): Boolean;
    { an entry (by name) taken out of the section }
    function Remove(const AFileName, ASection, AName: string): Boolean;
    { AFileName: that package ('' the active project's, else the open editor's .fpk) }
    procedure ShowEditor(const AFileName: string = '');
    procedure RegisterCommands;
  end;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.Math, Vcl.WinControls, Vcl.Base.Forms, Vcl.Commands, Vcl.Base.Dialogs, System.Json, System.Lang, Vcl.Panel, Vcl.Labels, Vcl.PageControl, Vcl.Buttons, Vcl.Bar, Vcl.ListView, Vcl.ListBox,
  Vcl.TextEditor.CodeEditor, IdeShell, IdeStrings, IdeFiles, IdeMenus, LumiProjectFile;
{$ENDREGION}

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdePackageEditorShell = class helper for TIdePackageEditor
    function Shell: TIdeShell; inline;
  end;

function TIdePackageEditorShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

{ where a comment or a string starting at AIndex ends (the index of its last character); AIndex - 1 when none
  starts there. Comments: braces, parenthesis-star, double slash }
function SkipCommentOrString(const AText: string; AIndex: Integer): Integer;
begin
  Result := AIndex - 1;
  var Ch := AText[AIndex];
  var Next := if AIndex < Length(AText) then AText[AIndex + 1] else #0;

  var Stop := 0;
  if Ch = '{' then
    Stop := Pos('}', AText, AIndex + 1)
  else if (Ch = '(') and (Next = '*') then
  begin
    Stop := Pos('*)', AText, AIndex + 2);
    if Stop > 0 then
      Inc(Stop);
  end
  else if (Ch = '/') and (Next = '/') then
  begin
    Stop := Pos(#10, AText, AIndex + 2);
    if Stop > 0 then
      Dec(Stop);
  end
  else if Ch = '''' then
    Stop := Pos('''', AText, AIndex + 1)
  else
    Exit;

  Result := if Stop > 0 then Stop else Length(AText);
end;

{ where the section's word is (1-based) and the ';' that ends it (AClose); 0 none }
function FindSection(const AText, ASection: string; out AClose: Integer): Integer;
begin
  Result := 0;
  AClose := 0;
  var Index := 1;
  while Index <= Length(AText) do
  begin
    var Skipped := SkipCommentOrString(AText, Index);
    if Skipped >= Index then
    begin
      Index := Skipped + 1;
      Continue;
    end;

    var Ch := AText[Index];
    if CharInSet(Ch, ['A'..'Z', 'a'..'z', '_']) then
    begin
      var Start := Index;
      while (Index <= Length(AText)) and CharInSet(AText[Index], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) do
        Inc(Index);
      if (Result = 0) and SameText(Copy(AText, Start, Index - Start), ASection) then
        Result := Start;
      Continue;
    end;

    if (Ch = ';') and (Result > 0) then
    begin
      AClose := Index;
      Exit;
    end;
    Inc(Index);
  end;
  Result := 0;
end;

{ the text without its comments (strings kept) }
function WithoutComments(const AText: string): string;
begin
  Result := '';
  var Index := 1;
  while Index <= Length(AText) do
  begin
    var Skipped := SkipCommentOrString(AText, Index);
    if Skipped < Index then
    begin
      Result := Result + AText[Index];
      Inc(Index);
      Continue;
    end;

    if AText[Index] = '''' then
      Result := Result + Copy(AText, Index, Skipped - Index + 1)
    else
      Result := Result + ' ';
    Index := Skipped + 1;
  end;
end;

function PackageEntries(const AText, ASection: string): TArray<string>;
begin
  Result := nil;
  var Close: Integer;
  var At := FindSection(AText, ASection, Close);
  if At = 0 then
    Exit;

  var Body := WithoutComments(Copy(AText, At + Length(ASection), Close - At - Length(ASection)));
  for var Part in Body.Split([',']) do
  begin
    var Entry := Trim(Part.Replace(#13, ' ').Replace(#10, ' ').Replace(#9, ' '));
    if Entry <> '' then
      Result := Result + [Entry];
  end;
end;

function PackageEntryName(const AEntry: string): string;
begin
  Result := Trim(AEntry);
  var Space := Result.IndexOf(' ');
  if Space > 0 then
    Result := Result.Substring(0, Space);
end;

function WithPackageEntries(const AText, ASection: string; const AEntries: TArray<string>): string;
begin
  var Section := '';
  if Length(AEntries) > 0 then
    Section := ASection + sLineBreak + '  ' + string.Join(',' + sLineBreak + '  ', AEntries) + ';';

  Result := AText;
  var Close: Integer;
  var At := FindSection(Result, ASection, Close);
  if At > 0 then
  begin
    { the old section and the line breaks after it }
    var Last := Close;
    while (Last < Length(Result)) and CharInSet(Result[Last + 1], [#13, #10]) do
      Inc(Last);
    Delete(Result, At, Last - At + 1);
    if Section <> '' then
      Insert(Section + sLineBreak + sLineBreak, Result, At);
    Exit;
  end;

  if Section = '' then
    Exit;

  { a new section: requires before contains, contains before the final end. }
  var Before := 0;
  if SameText(ASection, PackageRequires) then
    Before := FindSection(Result, PackageContains, Close);
  if Before = 0 then
    Before := LowerCase(Result).LastIndexOf('end.') + 1;
  if Before > 0 then
    Insert(Section + sLineBreak + sLineBreak, Result, Before);
end;

function WithPackageEntry(const AText, ASection, AEntry: string): string;
begin
  if Length(PackageEntries(AText, ASection)) = 0 then
    Exit(WithPackageEntries(AText, ASection, [AEntry]));
  Result := AText;
  var Close: Integer;
  FindSection(Result, ASection, Close);
  Insert(',' + sLineBreak + '  ' + AEntry, Result, Close);
end;

function WithoutPackageEntry(const AText, ASection, AName: string): string;
begin
  Result := AText;
  var Close: Integer;
  var Index := FindSection(Result, ASection, Close);
  if Index = 0 then
    Exit;
  Index := Index + Length(ASection);

  { the entry's first character, the comma before it and the one after (0: none) }
  var First := 0;
  var CommaBefore := 0;
  var Found := False;
  var CommaAfter := 0;
  while Index <= Close do
  begin
    var Skipped := SkipCommentOrString(Result, Index);
    if (Skipped >= Index) and (Result[Index] <> '''') then
    begin
      Index := Skipped + 1;
      Continue;
    end;
    if CharInSet(Result[Index], [',', ';']) then
    begin
      if (First > 0) and SameText(PackageEntryName(Trim(WithoutComments(Copy(Result, First, Index - First))
        .Replace(#13, ' ').Replace(#10, ' ').Replace(#9, ' '))), AName) then
      begin
        Found := True;
        if Result[Index] = ',' then
          CommaAfter := Index;
        Break;
      end;
      CommaBefore := Index;
      First := 0;
    end
    else if (First = 0) and (Result[Index] > ' ') then
      First := Index;
    Index := Math.Max(Index, Skipped) + 1;
  end;
  if not Found then
    Exit;

  if CommaAfter > 0 then
  begin
    { up to the next entry: what follows on its line, its own comment, goes with it }
    var Last := CommaAfter;
    while (Last < Length(Result)) and CharInSet(Result[Last + 1], [' ', #9]) do
      Inc(Last);
    if Copy(Result, Last + 1, 2) = '//' then
      Last := SkipCommentOrString(Result, Last + 1);
    while (Last < Length(Result)) and CharInSet(Result[Last + 1], [' ', #9, #13, #10]) do
      Inc(Last);
    Delete(Result, First, Last - First + 1);
  end
  else if CommaBefore > 0 then
  begin
    { the last one: the comma before it too }
    Delete(Result, First, Close - First);
    if Trim(Copy(Result, CommaBefore + 1, First - CommaBefore - 1)) = '' then
      Delete(Result, CommaBefore, First - CommaBefore)
    else
      Delete(Result, CommaBefore, 1);
  end
  else
    Result := WithPackageEntries(Result, ASection, nil);
end;

constructor TIdePackageEditor.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

function TIdePackageEditor.PackageFile: string;
begin
  Result := Shell.ActivePackageFile;
  if Result <> '' then
    Exit;

  if Assigned(Shell.Tabs.ActivePage) and IsPackageFileName(Shell.Tabs.ActivePage.Hint) then
    Result := Shell.Tabs.ActivePage.Hint;
end;

function TIdePackageEditor.PackageText(const AFileName: string): string;
begin
  var Open := Shell.EditorForFile(AFileName);
  if Assigned(Open) and (Open.Parent is TPageTabSheet) and TPageTabSheet(Open.Parent).Modified then
    Exit(Open.Text);
  Result := ReadSourceText(AFileName);
end;

procedure TIdePackageEditor.WritePackage(const AFileName, AText: string);
begin
  var Open := Shell.EditorForFile(AFileName);
  if Assigned(Open) then
    Open.Text := AText;
  WriteSourceText(AFileName, AText);
  if Assigned(Open) and (Open.Parent is TPageTabSheet) then
    TPageTabSheet(Open.Parent).Modified := False;
end;

function TIdePackageEditor.PackagesToRequire(const AFileName: string): TArray<string>;
begin
  var Names := TStringList.Create;
  try
    Names.Sorted := True;
    Names.Duplicates := dupIgnore;
    for var Package in TDirectory.GetFiles(ExtractFileDir(ParamStr(0)), '*.fpl') do
      Names.Add(ChangeFileExt(ExtractFileName(Package), ''));
    for var Installed in Shell.InstalledPackages do
      Names.Add(ChangeFileExt(ExtractFileName(Installed.FileName), ''));
    for var Project in Shell.ProjectArea.GroupProjects do
      if DirectoryExists(Project) then
        for var Package in TDirectory.GetFiles(Project, '*.fpk') do
          Names.Add(ChangeFileExt(ExtractFileName(Package), ''));

    var Taken := [ChangeFileExt(ExtractFileName(AFileName), '')];
    for var Entry in PackageEntries(PackageText(AFileName), PackageRequires) do
      Taken := Taken + [PackageEntryName(Entry)];
    for var Name in Taken do
    begin
      var Index := Names.IndexOf(Name);
      if Index >= 0 then
        Names.Delete(Index);
    end;
    Result := Names.ToStringArray;
  finally
    Names.Free;
  end;
end;

function TIdePackageEditor.AddRequires(const AFileName, AName: string): Boolean;
begin
  Result := FileExists(AFileName) and IsValidIdent(AName, True);
  if not Result then
    Exit;

  var Text := PackageText(AFileName);
  for var Entry in PackageEntries(Text, PackageRequires) do
    if SameText(PackageEntryName(Entry), AName) then
      Exit;

  WritePackage(AFileName, WithPackageEntry(Text, PackageRequires, AName));
end;

function TIdePackageEditor.Remove(const AFileName, ASection, AName: string): Boolean;
begin
  Result := False;
  if not FileExists(AFileName) then
    Exit;

  var Text := PackageText(AFileName);
  var Changed := WithoutPackageEntry(Text, ASection, AName);
  Result := Changed <> Text;
  if Result then
    WritePackage(AFileName, Changed);
end;

type
  TPackageSelection = class(TComponent)
  public
    Lists: TArray<TListView>;
    Tools: TToolBar;
    RemoveButton: TToolItem;
    procedure Select(ASender: TObject);
  end;

procedure TPackageSelection.Select(ASender: TObject);
begin
  if TListView(ASender).SelectedIndex < 0 then
    Exit;
  for var List in Lists do
    if List <> ASender then
      List.SelectedIndex := -1;
  RemoveButton.Enabled := True;
  Tools.Invalidate;
end;

procedure TIdePackageEditor.ShowEditor(const AFileName: string);
begin
  var FileName := if AFileName <> '' then AFileName else PackageFile;
  if FileName = '' then
  begin
    Vcl.Base.Dialogs.ShowMessageBox(SRes(@SPackageEditorNone));
    Exit;
  end;

  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdComponentPackageEditor)).TrimRight(['.']) + ' - ' + ExtractFileName(FileName), dsLarge);
  try
    var Tools := NewListTools(Dialog);
    var ContainsLabel := TLabel.Create(Dialog);
    ContainsLabel.Parent := Dialog;
    ContainsLabel.Caption := PackageContains;
    var ContainsList := NewNameList(Dialog, Dialog, SRes(@SColumnName), 420);

    var RequiresLabel := TLabel.Create(Dialog);
    RequiresLabel.Parent := Dialog;
    RequiresLabel.Caption := PackageRequires;
    var RequiresList := NewNameList(Dialog, Dialog, SRes(@SColumnName), 420);

    var Buttons: TArray<TButton> := nil;
    var RemoveButton: TToolItem := nil;
    var Fill: TProc := procedure
      begin
        var Text := PackageText(FileName);
        ContainsList.Items.Clear;
        for var Entry in PackageEntries(Text, PackageContains) do
          ContainsList.Items.Add(Entry);
        RequiresList.Items.Clear;
        for var Entry in PackageEntries(Text, PackageRequires) do
          RequiresList.Items.Add(Entry);
        if Assigned(RemoveButton) then
        begin
          RemoveButton.Enabled := False;
          Tools.Invalidate;
        end;
      end;

    { the buttons down the right side (a gap before the project's), all as wide as the widest caption }
    var AddButton: TFunc<PResStringRec, TProc, TButton> := function(ATitle: PResStringRec; AAction: TProc): TButton
      begin
        Result := TButton.Create(Dialog);
        Result.Parent := Dialog;
        Result.Caption := PlainCaption(SRes(ATitle));
        Result.OnClick := ToolButtonHandler(AAction);
        Buttons := Buttons + [Result];
      end;

    AddListTool(Tools, 'add', SRes(@SPackageEditorAddUnit), procedure
      begin
        var FileDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
        try
          FileDialog.Filter := 'Units (*.pas)|*.pas';
          if FileDialog.Execute(Dialog.Handle) then
            Shell.AddUnitToPackage(FileName, FileDialog.FileName);
        finally
          FileDialog.Free;
        end;
        Fill();
      end);
    AddListTool(Tools, 'link', SRes(@SPackageEditorAddRequires), procedure
      begin
        var Names := PackagesToRequire(FileName);
        var Chosen := Shell.ChooseFrom(PlainCaption(SRes(@SPackageEditorAddRequires)), Names);
        if Chosen >= 0 then
          AddRequires(FileName, Names[Chosen]);
        Fill();
      end);
    RemoveButton := AddListTool(Tools, 'trash', SRes(@SToolRemove), procedure
      begin
        var InContains := ContainsList.SelectedIndex >= 0;
        var List := if InContains then ContainsList else RequiresList;
        var Place := List.SelectedIndex;
        if Place >= 0 then
          Remove(FileName, if InContains then PackageContains else PackageRequires, PackageEntryName(List.Items[Place].Caption));
        Fill();
        { the next one there, to be removed as well }
        List.SelectedIndex := Min(Place, List.Items.Count - 1);
        RemoveButton.Enabled := List.SelectedIndex >= 0;
        Tools.Invalidate;
      end);
    { one selection over the two lists: what Remove takes out }
    var Selection := TPackageSelection.Create(Dialog);
    Selection.Lists := [ContainsList, RequiresList];
    Selection.Tools := Tools;
    Selection.RemoveButton := RemoveButton;
    ContainsList.OnSelect := Selection.Select;
    RequiresList.OnSelect := Selection.Select;

    AddButton(@SCmdProjectCompile, procedure begin ExecuteCommand('project.compile'); end);
    AddButton(@SCmdComponentInstallPackages, procedure begin ExecuteCommand('component.installPackages'); end);
    AddButton(@SCmdProjectOptions, procedure begin ExecuteCommand('project.options'); end);

    Fill();

    { every change is written at once: nothing to confirm or cancel }
    var CloseButton := TButton.Create(Dialog);
    CloseButton.Parent := Shell.DialogBar(Dialog);
    CloseButton.Caption := SRes(@SDialogClose);
    CloseButton.ModalResult := mrOk;
    CloseButton.Default := True;
    CloseButton.Cancel := True;
    CloseButton.SetBounds(Dialog.ClientWidth - 96, 8, 84, 28);
    var ButtonWidth := 104;
    for var Button in Buttons do
      ButtonWidth := Max(ButtonWidth, Button.PreferredWidth);
    var ButtonLeft := Dialog.ClientWidth - 16 - ButtonWidth;
    for var Index := 0 to High(Buttons) do
      Buttons[Index].SetBounds(ButtonLeft, 74 + Index * 36, ButtonWidth, 28);
    { the two lists side by side, their names above them }
    var ListWidth := (ButtonLeft - 16 - 16 - 16) div 2;
    var ListHeight := Dialog.ClientHeight - 44 - 16 - 74;
    Tools.SetBounds(16, 12, 2 * ListWidth + 16, 30);
    ContainsLabel.SetBounds(16, 50, ListWidth, 20);
    ContainsList.SetBounds(16, 74, ListWidth, ListHeight);
    RequiresLabel.SetBounds(32 + ListWidth, 50, ListWidth, 20);
    RequiresList.SetBounds(32 + ListWidth, 74, ListWidth, ListHeight);
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

{ a package's sections as JSON }
function PackageDoc(const AFileName: string): TJsonObject;
begin
  var Text := if FileExists(AFileName) then TFile.ReadAllText(AFileName, TEncoding.UTF8) else '';
  var Contains := TJsonArray.Create;
  for var Entry in PackageEntries(Text, PackageContains) do
    Contains.Add(Entry);
  var Requires := TJsonArray.Create;
  for var Entry in PackageEntries(Text, PackageRequires) do
    Requires.Add(Entry);
  Result := JsonObjectOf(['path', AFileName, 'contains', Contains, 'requires', Requires]);
end;

procedure TIdePackageEditor.RegisterCommands;
begin
  var Shell := Self.Shell;
  RegisterCommand('package.info', function: string begin Result := 'A package''s contains and requires'; end,
    procedure(ACall: TCommandCall) begin ACall.ResultDoc := PackageDoc(ACall.ArgText('path', PackageFile)); end,
    'project', '', '', '', Shell);
  RegisterCommand('package.add', function: string begin Result := 'Add a unit or a required package'; end,
    procedure(ACall: TCommandCall)
    begin
      var FileName := ACall.ArgText('path', PackageFile);
      var IsUnit := not SameText(ACall.ArgText('section', PackageContains), PackageRequires);
      if IsUnit and not FileExists(ACall.ArgText('name')) then
        raise Exception.Create('no such file: ' + ACall.ArgText('name'));
      var Ok := if IsUnit then Shell.AddUnitToPackage(FileName, ACall.ArgText('name')) else
        AddRequires(FileName, ACall.ArgText('name'));
      ACall.ResultDoc := JsonObjectOf(['ok', Ok]);
    end, 'project', '', '',
    '''
    {"type":"object","properties":{"path":{"type":"string"},"section":{"enum":["contains","requires"]},
     "name":{"type":"string","description":"contains: the unit's file; requires: the package's name"}},"required":["name"]}
    ''', Shell);
  RegisterCommand('package.remove', function: string begin Result := 'Remove a unit or a required package'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := JsonObjectOf(['ok', Remove(ACall.ArgText('path', PackageFile), ACall.ArgText('section', PackageContains),
        ACall.ArgText('name'))]);
    end, 'project', '', '',
    '''
    {"type":"object","properties":{"path":{"type":"string"},"section":{"enum":["contains","requires"]},
     "name":{"type":"string"}},"required":["name"]}
    ''', Shell);
end;

end.
