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

type
  TIdePackageEditor = class
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { the active project's package, else the open editor's .fpk; '' none }
    function PackageFile: string;
    { the file's new text written (and given to its open editor) }
    procedure WritePackage(const AFileName, AText: string);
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
  System.IOUtils, System.Math, Vcl.WinControls, Vcl.Base.Forms, Vcl.Commands, Vcl.Base.Dialogs, System.Json, System.Lang, Vcl.Panel, Vcl.Buttons, Vcl.ListBox,
  Vcl.InputDialog, Vcl.TextEditor.CodeEditor, IdeShell, IdeStrings, IdeMenus, LumiProjectFile;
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

procedure TIdePackageEditor.WritePackage(const AFileName, AText: string);
begin
  var Open := Shell.EditorForFile(AFileName);
  if Assigned(Open) then
    Open.Text := AText;
  TFile.WriteAllText(AFileName, AText, TEncoding.UTF8);
end;

function TIdePackageEditor.AddRequires(const AFileName, AName: string): Boolean;
begin
  Result := FileExists(AFileName) and IsValidIdent(AName, True);
  if not Result then
    Exit;

  var Text := TFile.ReadAllText(AFileName, TEncoding.UTF8);
  var Entries := PackageEntries(Text, PackageRequires);
  for var Entry in Entries do
    if SameText(PackageEntryName(Entry), AName) then
      Exit;

  WritePackage(AFileName, WithPackageEntries(Text, PackageRequires, Entries + [AName]));
end;

function TIdePackageEditor.Remove(const AFileName, ASection, AName: string): Boolean;
begin
  Result := False;
  if not FileExists(AFileName) then
    Exit;

  var Text := TFile.ReadAllText(AFileName, TEncoding.UTF8);
  var Kept: TArray<string> := nil;
  for var Entry in PackageEntries(Text, ASection) do
    if SameText(PackageEntryName(Entry), AName) then
      Result := True
    else
      Kept := Kept + [Entry];

  if Result then
    WritePackage(AFileName, WithPackageEntries(Text, ASection, Kept));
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
    var ContainsLabel := TPanel.Create(Dialog);
    ContainsLabel.Parent := Dialog;
    ContainsLabel.Caption := PackageContains;
    var ContainsList := TListBox.Create(Dialog);
    ContainsList.Parent := Dialog;

    var RequiresLabel := TPanel.Create(Dialog);
    RequiresLabel.Parent := Dialog;
    RequiresLabel.Caption := PackageRequires;
    var RequiresList := TListBox.Create(Dialog);
    RequiresList.Parent := Dialog;

    var Fill: TProc := procedure
      begin
        var Text := TFile.ReadAllText(FileName, TEncoding.UTF8);
        ContainsList.Items.Clear;
        for var Entry in PackageEntries(Text, PackageContains) do
          ContainsList.Items.Add(Entry);
        RequiresList.Items.Clear;
        for var Entry in PackageEntries(Text, PackageRequires) do
          RequiresList.Items.Add(Entry);
      end;
    Fill();

    { the buttons down the right side (a gap before the project's), all as wide as the widest caption }
    var Buttons: TArray<TButton> := nil;
    var AddButton: TFunc<PResStringRec, TProc, TButton> := function(ATitle: PResStringRec; AAction: TProc): TButton
      begin
        Result := TButton.Create(Dialog);
        Result.Parent := Dialog;
        Result.Caption := PlainCaption(SRes(ATitle));
        Result.OnClick := ToolButtonHandler(AAction);
        Buttons := Buttons + [Result];
      end;

    AddButton(@SPackageEditorAddUnit, procedure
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
    AddButton(@SPackageEditorAddRequires, procedure
      begin
        var Name := '';
        if SCInputQuery(PlainCaption(SRes(@SPackageEditorAddRequires)), SRes(@SPromptPackageName), Name) then
          AddRequires(FileName, Trim(Name));
        Fill();
      end);
    AddButton(@SToolRemove, procedure
      begin
        if ContainsList.SelectedIndex >= 0 then
          Remove(FileName, PackageContains, PackageEntryName(ContainsList.Items[ContainsList.SelectedIndex].Caption))
        else if RequiresList.SelectedIndex >= 0 then
          Remove(FileName, PackageRequires, PackageEntryName(RequiresList.Items[RequiresList.SelectedIndex].Caption));
        Fill();
      end);

    AddButton(@SCmdProjectCompile, procedure begin ExecuteCommand('project.compile'); end);
    AddButton(@SCmdComponentInstallPackages, procedure begin ExecuteCommand('component.installPackages'); end);
    AddButton(@SCmdProjectOptions, procedure begin ExecuteCommand('project.options'); end);

    Shell.DialogButtons(Dialog);
    var ButtonWidth := 104;
    for var Button in Buttons do
      ButtonWidth := Max(ButtonWidth, Button.PreferredWidth);
    var ButtonLeft := Dialog.ClientWidth - 16 - ButtonWidth;
    for var Index := 0 to High(Buttons) do
      Buttons[Index].SetBounds(ButtonLeft, 40 + Index * 36 + (if Index >= 3 then 16 else 0), ButtonWidth, 28);
    { the two lists side by side, their names above them }
    var ListWidth := (ButtonLeft - 16 - 16 - 16) div 2;
    var ListHeight := Dialog.ClientHeight - 44 - 16 - 40;
    ContainsLabel.SetBounds(16, 16, ListWidth, 20);
    ContainsList.SetBounds(16, 40, ListWidth, ListHeight);
    RequiresLabel.SetBounds(32 + ListWidth, 16, ListWidth, 20);
    RequiresList.SetBounds(32 + ListWidth, 40, ListWidth, ListHeight);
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
      var Ok := if SameText(ACall.ArgText('section', PackageContains), PackageRequires) then
        AddRequires(FileName, ACall.ArgText('name'))
      else
        Shell.AddUnitToPackage(FileName, ACall.ArgText('name'));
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
