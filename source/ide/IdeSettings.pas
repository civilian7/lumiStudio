unit IdeSettings;

{ the IDE's options and the options dialogs: loaded, saved, applied (editors, search, status bar, docking, keymap), Tools > Options and its pages, the project's options dialog, Delphi's settings imported, the formatter's options for a file - moved out of TIdeShell }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.UITypes, Winapi.Windows, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Forms, Vcl.Dock.Host,
  Insight.Format, Vcl.Bar, Vcl.TextEditor.CodeEditor, Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, LumiPe,
  System.FileAssoc, IdeDelphiSettings;
{$ENDREGION}

type
  TIdeSettings = class
  private
    { the options as this IDE last read or wrote them (JSON): a save writes what differs, another IDE's changes stay }
    KnownOptions: string;
  public
    { the IDE's main window (a TIdeShell: Shell, in this unit's implementation) }
    ShellForm: Vcl.WinForms.TWinForm;
    constructor Create(AShell: Vcl.WinForms.TWinForm);
    { Project > Options for a project folder (or the defaults' folder) }
    procedure ProjectOptionsDialogFor(const AFolder, ACaption: string; APage: Integer = 0);
    procedure DefaultProjectOptionsDialog;
    { the one Project Options window once, for a project's folder or the defaults': the folder to show next when
      its target was switched (what was typed written first), else '' }
    function ProjectOptionsOnce(const AFolder: string; APage: Integer): string;
    { the defaults' .lumiproj as a new project gets it (Debug and Release with their own values) when it has none }
    procedure EnsureProjectDefaults;
    { Options' dock settings: the bottom group's width, each group's tab side }
    procedure ApplyDockOptions;
    { the tab side menu item's action (made here: a loop's closures would share its variable) }
    function TabSideHandler(AHost: TDockHost; const ASide: string): TMenuClickEvent;
    { Tools > Import Delphi Settings: an installed Delphi's settings lumiStudio has too, the parts checked }
    procedure ImportDelphiSettings;
    { AParts: editor, designer, theme, tools, recent projects }
    procedure ApplyDelphiSettings(const ASettings: TDelphiSettings; const AParts: TArray<Boolean>);
    { the formatter's options for a file: a project's .formatter.json (in its folder or above, up to the
      project's), else Tools > Options' }
    function FormatOptionsFor(const AFileName: string): TFormatOptions;
    { Tools > Options' pages, in the tree's order (IDE Insight lists them too) }
    function OptionsPageTitles: TArray<string>;
    { the options: read at start, written when the dialog changes them (not in a test run), put on every
      design }
    function OptionsFile: string;
    procedure LoadOptions;
    procedure SaveOptions;
    { what the palette learned (used, recent, favorites, hidden), into the options and from them }
    procedure PaletteToOptions;
    procedure PaletteFromOptions;
    { the IDE's settings in one file for another machine (a team's): the options without this machine's (the
      window's place, the installed packages), the user's code templates and tools; the parts written }
    function ExportSettings(const AFileName: string): TArray<string>;
    { such a file read back: its options over these (this machine's kept) and put on at once, the templates and
      tools written (not in a test run); the parts taken }
    { a file ExportSettings wrote }
    function IsSettingsFile(const AFileName: string): Boolean;
    function ImportSettings(const AFileName: string): TArray<string>;
    { the commands' shortcuts as the keymap has them (Tools > Keymap): Delphi's are kept to go back to }
    procedure ApplyKeymap(const AKeymap: string);
    procedure ApplyOptions;
    { the options on an editor; AFileName: its language's Source Options }
    procedure ApplyEditorOptions(AEditor: TCodeEditor; const AFileName: string = '');
    { Options > Search on an editor's Find (made, or the options changed) }
    procedure ApplySearchOptions(AEditor: TCodeEditor);
    { Options > Status Bar: the editor's status bar parts shown or left out }
    procedure ApplyStatusParts;
    { Tools > Options (APage: the page shown first - Editor 2, Formatter 4, Debugger 5: d7studio's commands) }
    procedure OptionsDialog(APage: Integer = 0);
    procedure ProjectOptionsDialog;
    { a plugin's setting (its section, a key): '' when it has none }
    function PluginSetting(const ASection, AKey: string): string;
    procedure SetPluginSetting(const ASection, AKey, AValue: string);
  end;

  { a page a plugin adds to Tools > Options (options.addPage): its fields, each a setting of the section named by
    the page's id; Fields: a JSON array of key, title, type (text, boolean, integer) }
  TPluginOptionPage = record
    Id, Title, Fields: string;
  end;

var
  { the plugins' pages, after the IDE's own in the dialog's tree }
  PluginOptionPages: TArray<TPluginOptionPage>;

{ Explorer's file types of the IDE (HKCU, each only when the user turns it on in Tools > Options > IDE Environment):
  the project file, the project group, a program's, a package's and a unit's source, a form file.
  The installer's tasks register the same ones: tests\installer\filetypes.py compares tools\installer\lumi.iss with this }
function FileAssociations: TArray<TFileAssocSpec>;
{ which of ASpecs are registered but not opened here (another app is, or Windows asks), and how to change that ('' none) }
function OverriddenAssociations(const ASpecs: TArray<TFileAssocSpec>): string;

implementation

{$REGION 'uses'}
uses
  System.IOUtils, System.AtomicFile, System.Math, System.TypInfo, Vcl.Base.Dialogs, Vcl.InputDialog, Vcl.Commands, Vcl.Styles, Vcl.IdeServices,
  Vcl.Clipbrd, System.Json, Vcl.TabStyleRenderer, Vcl.RadioGroup, Vcl.Buttons, Vcl.Samples.Spin, Vcl.Labels, System.Lang, Vcl.Themes, Vcl.TreeView, Vcl.Memo, Vcl.FontComboBox,
  Vcl.ListBox, Vcl.PageControl, Vcl.Panel, Vcl.Bevel, Vcl.ComboBox, Vcl.Edit, Vcl.ButtonEdit, Vcl.CheckControls, Vcl.TextEditor.FindDialog, Vcl.Controls, Vcl.Dock.Types,
  Vcl.Inspector, Vcl.Inspector.Types, Vcl.Inspector.Manual, Vcl.Inspector.Rtti, Vcl.TextEditor.KeyCommands, Vcl.Direct2D, Insight.Syntax, Insight.Inspections,
  System.Generics.Collections, System.Generics.Defaults, Vcl.Glyphs, Vcl.Divider, Vcl.ListView, Win32.System.Environment, IdeShell, IdeThemes, IdeStrings, IdeToolPalette, IdeMenus, IdeTypes, IdeRun,
  IdeOptions, IdeFiles, IdeOutsideGuard, IdeLanguageTexts, LumiProjectFile, LumiFormat, LumiWsl, Vcl.Designer, System.Hangul, LumiData, LumiTemplates;
{$ENDREGION}

type
  TKeymap = record
    { the file's name, what the option 'keymap' holds }
    Id: string;
    Title: string;
    FileName: string;
  end;

{ The keymaps: data\keymaps\*.json, and the user's in Lumi\lumiStudio\keymaps (one of the same name takes the
  shipped one's place). A file: its "title" and "shortcuts" (command id -> key, '' for none) }
function Keymaps: TArray<TKeymap>;
begin
  Result := nil;
  var Shipped := ExtractFilePath(LumiDataFile('keymaps\visualStudio.json'));
  for var Folder in [Shipped, ExtractFilePath(UserTemplatesFolder) + 'keymaps'] do
  begin
    if (Folder = '') or not DirectoryExists(Folder) then
      Continue;
    for var FileName in TDirectory.GetFiles(Folder, '*.json') do
    begin
      var Doc := autofree ParseJsonObject(TFile.ReadAllText(FileName, TEncoding.UTF8));
      if Doc = nil then
        Continue;
      var Keymap: TKeymap;
      Keymap.Id := ChangeFileExt(ExtractFileName(FileName), '');
      Keymap.Title := PlainText(Doc, 'title');
      if Keymap.Title = '' then
        Keymap.Title := Keymap.Id;
      Keymap.FileName := FileName;
      var At := 0;
      while (At < Length(Result)) and not SameText(Result[At].Id, Keymap.Id) do
        Inc(At);
      if At = Length(Result) then
        Result := Result + [Keymap]
      else
        Result[At] := Keymap;
    end;
  end;
end;


function TabSideOf(const AName: string): TTabPosition;
begin
  Result := if AName = 'bottom' then tpBottom else if AName = 'left' then tpLeft else if AName = 'right' then tpRight else tpTop;
end;

{ the folder of the formatter's profiles (one .json each, its name the profile's) }
function FormatProfilesFolder: string;
begin
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'Lumi\lumiStudio\formatter\';
end;

const
  { the editor's status bar parts Options > Status Bar can leave out (the panels' names) }
  StatusPartNames: array[0..2] of string = ('errors', 'position', 'zoom');

var
  { Delphi's shortcuts of the commands a keymap changes, kept the first time one does }
  GDelphiShortcuts: TStringList;

type
  { Project > Options' grids (Delphi's: a name and its value, in groups) and the values of each build configuration
    (0 the project's own): the target chosen above the pages shows its configuration's values, the one left keeps
    what was typed }
  TProjectOptionsState = class(TComponent)
  public
    Configs: TComboBox;
    Names: TArray<string>;
    Values, Initial: TArray<TProjectDetails>;
    { the project's values each configuration was last brought up to (Inherited_): its value equal to them is
      inherited, a different one its own }
    Synced: TArray<TProjectDetails>;
    Shown: Integer;
    Grids: TArray<TObjectInspector>;
    Defines, Level, DebugInfo, Assertions, Writable, RangeChecks, OverflowChecks, IOChecks, StackChecks, ShowHints,
      ShowWarnings, MapFile, DebugMap, Compression, Rtti, StackSize, RuntimePackages, ReportExceptions, ImageBase, AppType: TInspectorItem;
    { the compiler's messages (data\compiler-messages.json beside the IDE), each one's row: 0 default, 1 off, 2 an
      error (Delphi's True, False, Error) }
    MessageIds: TArray<Integer>;
    MessageItems: TArray<TInspectorItem>;
    { the numbers of the configuration shown as they were, those of messages not in the list kept }
    FilledOff, FilledErrors: string;
    PreBuild, PostBuild: TMemo;
    { whether the commands are run; the box below is for typing only then }
    PreBuildUse, PostBuildUse: TCheckBox;
    procedure UseClick(ASender: TObject);
    procedure Fill(const ADetails: TProjectDetails);
    function Harvest: TProjectDetails;
    { the configuration AIndex shown (what was typed in the one shown kept) }
    procedure ShowConfig(AIndex: Integer);
    { a configuration's values with what it inherits taken from the project's as they are now (Values[0]) }
    function Inherited_(AIndex: Integer): TProjectDetails;
    { Delphi's bold: the values the configuration shown sets itself (none for the project's own) }
    procedure MarkOwn;
  end;

function MessageNumbers(const AText: string): TArray<string>;
begin
  Result := AText.Split([';', ',', ' '], TStringSplitOptions.ExcludeEmpty);
end;

{ a message's state in a configuration's values: 0 default, 1 off, 2 an error }
function MessageState(const ADetails: TProjectDetails; AId: Integer): Integer;
begin
  Result := 0;
  for var Number in MessageNumbers(ADetails.DisabledMessages) do
    if StrToIntDef(Number, -1) = AId then
      Result := 1;
  for var Number in MessageNumbers(ADetails.WarningsAsErrors) do
    if StrToIntDef(Number, -1) = AId then
      Result := 2;
end;

{ a grid row's value (Vcl.Inspector.Manual keeps it as text: a check box's True or False) }
function RowText(AItem: TInspectorItem): string;
begin
  Result := TManualValue(AItem.Data).Value;
end;

procedure SetRowText(AItem: TInspectorItem; const AText: string);
begin
  TManualValue(AItem.Data).Value := AText;
end;

function RowChecked(AItem: TInspectorItem): Boolean;
begin
  Result := SameText(RowText(AItem), 'True');
end;

procedure SetRowChecked(AItem: TInspectorItem; AChecked: Boolean);
begin
  SetRowText(AItem, BoolToStr(AChecked, True));
end;

{ the same numbers in another order (the text as it was kept then) }
function SameNumbers(const ALeft, ARight: TArray<string>): Boolean;
begin
  Result := Length(ALeft) = Length(ARight);
  if Result then
    for var Number in ALeft do
    begin
      var Found := False;
      for var Other in ARight do
        if Other = Number then
          Found := True;
      if not Found then
        Exit(False);
    end;
end;

procedure TProjectOptionsState.Fill(const ADetails: TProjectDetails);
begin
  SetRowText(Defines, ADetails.Defines);
  SetRowText(Level, IntToStr(ADetails.Optimization));
  SetRowChecked(DebugInfo, ADetails.DebugInfo);
  SetRowChecked(Assertions, ADetails.Assertions);
  SetRowChecked(Writable, not ADetails.ConstantsReadOnly);
  SetRowChecked(RangeChecks, ADetails.RangeChecks);
  SetRowChecked(OverflowChecks, ADetails.OverflowChecks);
  SetRowChecked(IOChecks, ADetails.IOChecks);
  SetRowChecked(StackChecks, ADetails.StackChecks);
  SetRowChecked(ShowHints, not ADetails.HideHints);
  SetRowChecked(ShowWarnings, not ADetails.HideWarnings);
  SetRowChecked(MapFile, ADetails.MapFile);
  SetRowText(DebugMap, if ADetails.StripSymbols then 'none' else if ADetails.DebugFile then 'file' else 'inside');
  SetRowText(Compression, if ADetails.Compression = '' then 'none' else ADetails.Compression);
  SetRowText(Rtti, if ADetails.NoRtti then 'none' else 'used');
  SetRowText(StackSize, IntToStr(ADetails.StackSize div 1024));
  SetRowChecked(RuntimePackages, ADetails.RuntimePackages);
  SetRowChecked(ReportExceptions, ADetails.ReportExceptions);
  SetRowText(ImageBase, ADetails.ImageBase);
  SetRowText(AppType, if ADetails.AppType = '' then 'source' else ADetails.AppType);

  FilledOff := ADetails.DisabledMessages;
  FilledErrors := ADetails.WarningsAsErrors;
  for var Index := 0 to High(MessageIds) do
    SetRowText(MessageItems[Index], IntToStr(MessageState(ADetails, MessageIds[Index])));

  PreBuild.Text := ADetails.PreBuild.Replace(#10, sLineBreak);
  PostBuild.Text := ADetails.PostBuild.Replace(#10, sLineBreak);
  PreBuildUse.Checked := (ADetails.PreBuild <> '') and not ADetails.PreBuildOff;
  PostBuildUse.Checked := (ADetails.PostBuild <> '') and not ADetails.PostBuildOff;
  UseClick(nil);
  for var Grid in Grids do
    Grid.Invalidate;
end;

procedure TProjectOptionsState.UseClick(ASender: TObject);
begin
  PreBuild.Enabled := PreBuildUse.Checked;
  PostBuild.Enabled := PostBuildUse.Checked;
  if PreBuildUse.Focused and PreBuildUse.Checked and (ASender = PreBuildUse) then
    PreBuild.SetFocus
  else if PostBuildUse.Focused and PostBuildUse.Checked and (ASender = PostBuildUse) then
    PostBuild.SetFocus;
end;

function TProjectOptionsState.Harvest: TProjectDetails;
begin
  Result.Defines := Trim(RowText(Defines));
  Result.Optimization := EnsureRange(StrToIntDef(RowText(Level), 0), 0, 4);
  Result.DebugInfo := RowChecked(DebugInfo);
  Result.Assertions := RowChecked(Assertions);
  Result.ConstantsReadOnly := not RowChecked(Writable);
  Result.RangeChecks := RowChecked(RangeChecks);
  Result.OverflowChecks := RowChecked(OverflowChecks);
  Result.IOChecks := RowChecked(IOChecks);
  Result.StackChecks := RowChecked(StackChecks);
  Result.HideHints := not RowChecked(ShowHints);
  Result.HideWarnings := not RowChecked(ShowWarnings);
  Result.MapFile := RowChecked(MapFile);
  Result.StripSymbols := RowText(DebugMap) = 'none';
  Result.DebugFile := RowText(DebugMap) = 'file';
  Result.Compression := if RowText(Compression) = 'none' then '' else RowText(Compression);
  Result.NoRtti := RowText(Rtti) = 'none';
  Result.StackSize := Max(0, StrToIntDef(Trim(RowText(StackSize)), 0)) * 1024;
  Result.RuntimePackages := RowChecked(RuntimePackages);
  Result.ReportExceptions := RowChecked(ReportExceptions);
  Result.ImageBase := Trim(RowText(ImageBase));
  Result.AppType := if RowText(AppType) = 'source' then '' else RowText(AppType);

  { the numbers: those of messages not in the list as they were, then the list's off and error ones }
  var Listed := function(const ANumber: string): Boolean
    begin
      Result := False;
      for var Id in MessageIds do
        if StrToIntDef(ANumber, -1) = Id then
          Exit(True);
    end;
  var Off: TArray<string> := nil;
  var Errors: TArray<string> := nil;
  for var Number in MessageNumbers(FilledOff) do
    if not Listed(Number) then
      Off := Off + [Number];
  for var Number in MessageNumbers(FilledErrors) do
    if not Listed(Number) then
      Errors := Errors + [Number];
  for var Index := 0 to High(MessageIds) do
    if RowText(MessageItems[Index]) = '1' then
      Off := Off + [IntToStr(MessageIds[Index])]
    else if RowText(MessageItems[Index]) = '2' then
      Errors := Errors + [IntToStr(MessageIds[Index])];
  Result.DisabledMessages := if SameNumbers(Off, MessageNumbers(FilledOff)) then FilledOff else string.Join(';', Off);
  Result.WarningsAsErrors := if SameNumbers(Errors, MessageNumbers(FilledErrors)) then FilledErrors
    else string.Join(';', Errors);

  Result.PreBuild := Trim(PreBuild.Text.Replace(#13, ''));
  Result.PostBuild := Trim(PostBuild.Text.Replace(#13, ''));
  { no commands: nothing to turn off }
  Result.PreBuildOff := (Result.PreBuild <> '') and not PreBuildUse.Checked;
  Result.PostBuildOff := (Result.PostBuild <> '') and not PostBuildUse.Checked;
end;

function TProjectOptionsState.Inherited_(AIndex: Integer): TProjectDetails;
begin
  Result := Values[AIndex];
  if AIndex = 0 then
    Exit;
  var Now := Values[0];
  var Synced_ := Synced[AIndex];
  var Typed := Values[AIndex];
  Synced[AIndex] := Now;
  if Typed.DebugInfo = Synced_.DebugInfo then
    Result.DebugInfo := Now.DebugInfo;
  if Typed.Optimization = Synced_.Optimization then
    Result.Optimization := Now.Optimization;
  if Typed.RangeChecks = Synced_.RangeChecks then
    Result.RangeChecks := Now.RangeChecks;
  if Typed.OverflowChecks = Synced_.OverflowChecks then
    Result.OverflowChecks := Now.OverflowChecks;
  if Typed.IOChecks = Synced_.IOChecks then
    Result.IOChecks := Now.IOChecks;
  if Typed.StackChecks = Synced_.StackChecks then
    Result.StackChecks := Now.StackChecks;
  if Typed.Assertions = Synced_.Assertions then
    Result.Assertions := Now.Assertions;
  if Typed.HideHints = Synced_.HideHints then
    Result.HideHints := Now.HideHints;
  if Typed.HideWarnings = Synced_.HideWarnings then
    Result.HideWarnings := Now.HideWarnings;
  if Typed.DisabledMessages = Synced_.DisabledMessages then
    Result.DisabledMessages := Now.DisabledMessages;
  if Typed.WarningsAsErrors = Synced_.WarningsAsErrors then
    Result.WarningsAsErrors := Now.WarningsAsErrors;
  if Typed.ConstantsReadOnly = Synced_.ConstantsReadOnly then
    Result.ConstantsReadOnly := Now.ConstantsReadOnly;
  if Typed.ImageBase = Synced_.ImageBase then
    Result.ImageBase := Now.ImageBase;
  if Typed.AppType = Synced_.AppType then
    Result.AppType := Now.AppType;
  if Typed.MapFile = Synced_.MapFile then
    Result.MapFile := Now.MapFile;
  if Typed.StripSymbols = Synced_.StripSymbols then
    Result.StripSymbols := Now.StripSymbols;
  if Typed.DebugFile = Synced_.DebugFile then
    Result.DebugFile := Now.DebugFile;
  if Typed.Compression = Synced_.Compression then
    Result.Compression := Now.Compression;
  if Typed.NoRtti = Synced_.NoRtti then
    Result.NoRtti := Now.NoRtti;
  if Typed.RuntimePackages = Synced_.RuntimePackages then
    Result.RuntimePackages := Now.RuntimePackages;
  if Typed.ReportExceptions = Synced_.ReportExceptions then
    Result.ReportExceptions := Now.ReportExceptions;
  if Typed.StackSize = Synced_.StackSize then
    Result.StackSize := Now.StackSize;
  if Typed.PreBuild = Synced_.PreBuild then
    Result.PreBuild := Now.PreBuild;
  if Typed.PostBuild = Synced_.PostBuild then
    Result.PostBuild := Now.PostBuild;
  if Typed.PreBuildOff = Synced_.PreBuildOff then
    Result.PreBuildOff := Now.PreBuildOff;
  if Typed.PostBuildOff = Synced_.PostBuildOff then
    Result.PostBuildOff := Now.PostBuildOff;
end;

procedure TProjectOptionsState.MarkOwn;
begin
  var Own := Values[Shown];
  var Base := Values[0];
  var Shows := Shown > 0;
  var Mark := procedure(AItem: TInspectorItem; ADiffers: Boolean)
    begin
      TManualValue(AItem.Data).Emphasized := Shows and ADiffers;
    end;
  Mark(Defines, Trim(Own.Defines) <> '');
  Mark(Level, Own.Optimization <> Base.Optimization);
  Mark(DebugInfo, Own.DebugInfo <> Base.DebugInfo);
  Mark(Assertions, Own.Assertions <> Base.Assertions);
  Mark(Writable, Own.ConstantsReadOnly <> Base.ConstantsReadOnly);
  Mark(RangeChecks, Own.RangeChecks <> Base.RangeChecks);
  Mark(OverflowChecks, Own.OverflowChecks <> Base.OverflowChecks);
  Mark(IOChecks, Own.IOChecks <> Base.IOChecks);
  Mark(StackChecks, Own.StackChecks <> Base.StackChecks);
  Mark(ShowHints, Own.HideHints <> Base.HideHints);
  Mark(ShowWarnings, Own.HideWarnings <> Base.HideWarnings);
  Mark(MapFile, Own.MapFile <> Base.MapFile);
  Mark(DebugMap, (Own.StripSymbols <> Base.StripSymbols) or (Own.DebugFile <> Base.DebugFile));
  Mark(Compression, Own.Compression <> Base.Compression);
  Mark(Rtti, Own.NoRtti <> Base.NoRtti);
  Mark(StackSize, Own.StackSize <> Base.StackSize);
  Mark(RuntimePackages, Own.RuntimePackages <> Base.RuntimePackages);
  Mark(ReportExceptions, Own.ReportExceptions <> Base.ReportExceptions);
  Mark(ImageBase, Own.ImageBase <> Base.ImageBase);
  Mark(AppType, Own.AppType <> Base.AppType);
  for var Index := 0 to High(MessageIds) do
    Mark(MessageItems[Index], MessageState(Own, MessageIds[Index]) <> MessageState(Base, MessageIds[Index]));

  var MarkMemo := procedure(AMemo: TMemo; ADiffers: Boolean)
    begin
      if Shows and ADiffers then
        AMemo.Font.Style := [fsBold]
      else
        AMemo.Font.Style := [];
    end;
  MarkMemo(PreBuild, Own.PreBuild <> Base.PreBuild);
  MarkMemo(PostBuild, Own.PostBuild <> Base.PostBuild);
  PreBuildUse.Font.Style := if Shows and (Own.PreBuildOff <> Base.PreBuildOff) then [fsBold] else [];
  PostBuildUse.Font.Style := if Shows and (Own.PostBuildOff <> Base.PostBuildOff) then [fsBold] else [];
  for var Grid in Grids do
    Grid.Invalidate;
end;

procedure TProjectOptionsState.ShowConfig(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > High(Names)) or (AIndex = Shown) then
    Exit;
  Values[Shown] := Harvest;
  Shown := AIndex;
  { what the configuration inherits: the project's values as they are now (changed above them too) }
  Values[Shown] := Inherited_(Shown);
  Fill(Values[Shown]);
  MarkOwn;
end;

type
  { Tools > Options' tree: Delphi's search box filters it by a page's title and by the words on the page (its
    labels, check boxes, groups) }
  TOptionsTree = class(TTreeView)
  public
    Words: TDictionary<TTreeNode, string>;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  protected
    function MatchesFilter(ANode: TTreeNode; const AFilter: string): Boolean; override;
  end;

  { a node of Tools > Options' tree (Delphi's: IDE, Language, User Interface, Debugger, Third Party): its depth,
    title and page (-1 a category: its first page shown) }
  TOptionsNode = record
    Depth: Integer;
    Title: PResStringRec;
    Page: Integer;
  end;

constructor TOptionsTree.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Words := TDictionary<TTreeNode, string>.Create;
end;

destructor TOptionsTree.Destroy;
begin
  Words.Free;
  inherited;
end;

function TOptionsTree.MatchesFilter(ANode: TTreeNode; const AFilter: string): Boolean;
begin
  var Found := '';
  Result := inherited MatchesFilter(ANode, AFilter) or (Words.TryGetValue(ANode, Found) and
    (Found.Contains(AFilter) or (ContainsHangul(AFilter) and HangulMatch(Found, AFilter))));
end;

{ a section title of an options page (Delphi's: the title, a line after it to the right) - the platform's divider
  with its caption on the left; ArrangeRows places it }
function NewOptionsSection(AParent: TWinControl; const ACaption: string): TDivider;
begin
  Result := TDivider.Create(AParent.Owner);
  Result.Parent := AParent;
  Result.Caption := PlainCaption(ACaption);
  Result.CaptionAlign := dcaLeft;
  Result.Font.Size := 12;
  Result.Height := 28;
end;

{ a section title where ArrangeRows does not place it: its caption's start at ALeft, as wide as AWidth }
procedure PlaceOptionsSection(ASection: TDivider; ALeft, ATop, AWidth: Integer);
begin
  { the divider writes its caption 8 pixels in (no line before it) }
  ASection.SetBounds(ALeft - 8, ATop, AWidth + 8, 28);
end;

{ the words on a page, lower case: what the search box finds it by }
function PageWords(AControl: TWinControl): string;
begin
  Result := '';
  for var I := 0 to AControl.ControlCount - 1 do
  begin
    var Child := AControl.Controls[I];
    if Child is TCustomLabel then
      Result := Result + ' ' + TCustomLabel(Child).Caption
    else if Child is TDivider then
      Result := Result + ' ' + TDivider(Child).Caption
    else if Child is TCustomCheckBox then
      Result := Result + ' ' + TCustomCheckBox(Child).Caption
    else if Child is TRadioGroup then
    begin
      Result := Result + ' ' + TRadioGroup(Child).Caption;
      for var J := 0 to TRadioGroup(Child).Items.Count - 1 do
        Result := Result + ' ' + TRadioGroup(Child).Items[J].Caption;
    end;
    if Child is TWinControl then
      Result := Result + PageWords(TWinControl(Child));
  end;
  Result := PlainCaption(Result).ToLower;
end;

type
  { the options dialog: a page per tree node }
  TOptionsPages = class(TComponent)
  public
    Tree: TTreeView;
    Pages: TArray<TPanel>;
    { Tools > Options (Delphi's): the node's title over its page; a category's "select an option on the left" }
    Heading, SelectLeft: TLabel;
    { a page shown for a node (Editor > Language's languages share one page: the node says which) }
    OnShown: TProc<TTreeNode>;
    procedure TreeSelected(Sender: TObject);
    { the tree's OnNodeSelected (a click, the arrow keys: OnSelectionChange is a multi-select tree's only) }
    procedure NodeSelected(ANode: TTreeNode);
  end;

type
  { the compiler's messages (data\compiler-messages.json beside the IDE): Project Options > Hints and Warnings' rows }
  TMessageCatalog = class
  public
    Ids: TArray<Integer>;
    Kinds, Texts: TArray<string>;
    procedure Load;
  end;

procedure TMessageCatalog.Load;
begin
  var CatalogFile := ExtractFilePath(ParamStr(0)) + 'data\compiler-messages.json';
  if not FileExists(CatalogFile) then
    Exit;
  var Items := ParseJsonArray(TFile.ReadAllText(CatalogFile, TEncoding.UTF8));
  if Items = nil then
    Exit;
  try
    for var Index := 0 to Items.Count - 1 do
    begin
      Ids := Ids + [Items.O[Index].I['id']];
      Kinds := Kinds + [Items.O[Index].S['kind']];
      Texts := Texts + [Items.O[Index].S['text']];
    end;
  finally
    Items.Free;
  end;
end;

type
  { Project Options > Forms (Delphi's): the project's forms in the order they are created, the checked ones created
    at the start (Application.CreateForm in the main program), the main form first of them }
  TFormsPage = class(TComponent)
  public
    List: TListView;
    MainForm: TComboBox;
    Tools: TToolBar;
    UpButton, DownButton: TToolItem;
    Forms: TArray<TProjectForm>;
    Created: TArray<Boolean>;
    procedure Show(ASelect: Integer);
    procedure FillMain;
    procedure CheckClick(ASender: TObject; AIndex: Integer);
    procedure MoveUp;
    procedure MoveDown;
    { the buttons that would do something to the row selected }
    procedure Selected(ASender: TObject);
    { the forms to create, the main one first }
    function Chosen: TArray<TProjectForm>;
  end;

procedure TFormsPage.Show(ASelect: Integer);
begin
  List.Items.BeginUpdate;
  try
    List.Items.Clear;
    for var Index := 0 to High(Forms) do
    begin
      var Item := List.Items.Add(Forms[Index].FormClass + (if Forms[Index].UnitName <> '' then '  (' + Forms[Index].UnitName + ')' else ''));
      Item.Checked := Created[Index];
    end;
  finally
    List.Items.EndUpdate;
  end;
  if (ASelect >= 0) and (ASelect < List.Items.Count) then
    List.SelectedIndex := ASelect;
  { set by code it raises no event }
  Selected(List);
end;

procedure TFormsPage.Selected(ASender: TObject);
begin
  var At := List.SelectedIndex;
  UpButton.Enabled := At > 0;
  DownButton.Enabled := (At >= 0) and (At < High(Forms));
  Tools.Invalidate;
end;

procedure TFormsPage.FillMain;
begin
  var Was := MainForm.Text;
  MainForm.Items.Clear;
  for var Index := 0 to High(Forms) do
    if Created[Index] then
      MainForm.Items.Add(Forms[Index].FormClass);
  MainForm.ItemIndex := MainForm.Items.IndexOf(Was);
  if (MainForm.ItemIndex < 0) and (MainForm.Items.Count > 0) then
    MainForm.ItemIndex := 0;
end;

procedure TFormsPage.CheckClick(ASender: TObject; AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > High(Created)) then
    Exit;
  Created[AIndex] := List.Items[AIndex].Checked;
  FillMain;
end;

procedure TFormsPage.MoveUp;
begin
  var At := List.SelectedIndex;
  if At < 1 then
    Exit;
  var Form := Forms[At];
  Forms[At] := Forms[At - 1];
  Forms[At - 1] := Form;
  var Flag := Created[At];
  Created[At] := Created[At - 1];
  Created[At - 1] := Flag;
  Show(At - 1);
end;

procedure TFormsPage.MoveDown;
begin
  var At := List.SelectedIndex;
  if (At < 0) or (At >= High(Forms)) then
    Exit;
  var Form := Forms[At];
  Forms[At] := Forms[At + 1];
  Forms[At + 1] := Form;
  var Flag := Created[At];
  Created[At] := Created[At + 1];
  Created[At + 1] := Flag;
  Show(At + 1);
end;

function TFormsPage.Chosen: TArray<TProjectForm>;
begin
  Result := nil;
  for var Index := 0 to High(Forms) do
    if Created[Index] and SameText(Forms[Index].FormClass, MainForm.Text) then
      Result := Result + [Forms[Index]];
  for var Index := 0 to High(Forms) do
    if Created[Index] and not SameText(Forms[Index].FormClass, MainForm.Text) then
      Result := Result + [Forms[Index]];
end;

type
  { Project Options > Application: the icon's browse button, the manifest's file box only for a custom one }
  TApplicationPage = class(TComponent)
  public
    Icon, ManifestFile, Host: TCustomEdit;
    ManifestKind: TComboBox;
    Window: HWND;
    procedure BrowseIcon(Sender: TObject);
    procedure BrowseHost(Sender: TObject);
    procedure KindChange(Sender: TObject);
  end;

procedure TApplicationPage.BrowseIcon(Sender: TObject);
begin
  var FileDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
  try
    FileDialog.Filter := 'Icon (*.ico)|*.ico';
    if FileDialog.Execute(Window) then
      Icon.Text := FileDialog.FileName;
  finally
    FileDialog.Free;
  end;
end;

procedure TApplicationPage.BrowseHost(Sender: TObject);
begin
  var FileDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
  try
    FileDialog.Filter := 'Program (*.exe)|*.exe';
    if FileDialog.Execute(Window) then
      Host.Text := FileDialog.FileName;
  finally
    FileDialog.Free;
  end;
end;

procedure TApplicationPage.KindChange(Sender: TObject);
begin
  ManifestFile.Enabled := ManifestKind.ItemIndex = 2;
end;

{ ALanguage's name as Windows says it (in the user's language) }
function LanguageName(ALanguage: Integer): string;
begin
  var Buffer: array[0..127] of WideChar;
  var Length_ := GetLocaleInfoW(Cardinal(ALanguage), LOCALE_SLOCALIZEDDISPLAYNAME, @Buffer[0], Length(Buffer));
  if Length_ > 1 then
    SetString(Result, PWideChar(@Buffer[0]), Length_ - 1)
  else
    Result := IntToStr(ALanguage);
end;

{ the IDE's environment (Delphi's System Variables), by name }
function SystemEnvironment: TArray<TPair<string, string>>;
begin
  Result := nil;
  var Block := Win32.System.Environment.GetEnvironmentStringsW;
  if Block = nil then
    Exit;
  try
    var Entry: PWideChar := PWideChar(Block);
    while Entry^ <> #0 do
    begin
      var Line: string := Entry;
      Inc(Entry, Length(Line) + 1);
      { the drive variables (=C:=C:\...) are not the user's }
      var At := Pos('=', Line);
      if At > 1 then
        Result := Result + [TPair<string, string>.Create(Copy(Line, 1, At - 1), Copy(Line, At + 1, MaxInt))];
    end;
  finally
    Win32.System.Environment.FreeEnvironmentStringsW(Block);
  end;
  TArray.Sort<TPair<string, string>>(Result, TComparer<TPair<string, string>>.Construct(
    function(const A, B: TPair<string, string>): Integer
    begin
      Result := CompareText(A.Key, B.Key);
    end));
end;

function OptionsNode(ADepth: Integer; ATitle: PResStringRec; APage: Integer): TOptionsNode;
begin
  Result.Depth := ADepth;
  Result.Title := ATitle;
  Result.Page := APage;
end;

procedure TOptionsPages.NodeSelected(ANode: TTreeNode);
begin
  TreeSelected(Tree);
end;

procedure TOptionsPages.TreeSelected(Sender: TObject);
begin
  var Node := Tree.SelectedNode;
  { Tools > Options (Delphi's): a category shows its title and "select an option on the left" }
  if Assigned(Heading) then
  begin
    Heading.Caption := if Assigned(Node) then Node.Text else '';
    SelectLeft.Visible := Assigned(Node) and (Node.Hint = '');
  end
  { Project Options: a category's first page }
  else if Assigned(Node) and (Node.Hint = '') and (Node.Children.Count > 0) then
  begin
    var First := Node.Children[0];
    while (First.Hint = '') and (First.Children.Count > 0) do
      First := First.Children[0];
    Node.Expanded := True;
    Tree.SelectNode(First);
    Exit;
  end;
  for var Index := 0 to High(Pages) do
    Pages[Index].Visible := Assigned(Node) and (Node.Hint = IntToStr(Index));
  if Assigned(OnShown) and Assigned(Node) then
    OnShown(Node);
end;

type
  { Options > Formatter: its controls, the preview formatted again as they change; the profiles (Default, the
    saved ones), import and export }
  TFormatPage = class(TComponent)
  public
    Indent, BlankLines: TSpinEdit;
    CommaSpace, AssignSpace: TCheckBox;
    Keywords: TRadioGroup;
    Preview: TCodeEditor;
    Profile: TComboBox;
    Window: HWND;
    function Chosen: TFormatOptions;
    procedure Show(const AOptions: TFormatOptions);
    procedure Changed(Sender: TObject);
    procedure FillProfiles(const ASelect: string);
    procedure ProfileChange(Sender: TObject);
    procedure ImportClick(Sender: TObject);
    procedure ExportClick(Sender: TObject);
  end;

function TFormatPage.Chosen: TFormatOptions;
begin
  Result := TFormatOptions.Default;
  Result.IndentSize := Round(Indent.Value);
  Result.MaxBlankLines := Round(BlankLines.Value);
  Result.SpaceAfterComma := CommaSpace.Checked;
  Result.SpaceAroundAssign := AssignSpace.Checked;
  Result.KeywordCase := TKeywordCase(Max(0, Keywords.ItemIndex));
end;

procedure TFormatPage.Changed(Sender: TObject);
begin
  Preview.Text := FormatPascal(FormatSample, Chosen).TrimRight([#13, #10]);
end;

procedure TFormatPage.Show(const AOptions: TFormatOptions);
begin
  Indent.Value := AOptions.IndentSize;
  BlankLines.Value := AOptions.MaxBlankLines;
  CommaSpace.Checked := AOptions.SpaceAfterComma;
  AssignSpace.Checked := AOptions.SpaceAroundAssign;
  Keywords.ItemIndex := Ord(AOptions.KeywordCase);
  Changed(nil);
end;

procedure TFormatPage.FillProfiles(const ASelect: string);
begin
  Profile.Items.Clear;
  Profile.Items.Add(SRes(@SFormatProfileDefault));
  if DirectoryExists(FormatProfilesFolder) then
    for var FileName in TDirectory.GetFiles(FormatProfilesFolder, '*.json') do
      Profile.Items.Add(ChangeFileExt(ExtractFileName(FileName), ''));
  Profile.ItemIndex := Max(0, Profile.Items.IndexOf(ASelect));
end;

procedure TFormatPage.ProfileChange(Sender: TObject);
begin
  var Options := TFormatOptions.Default;
  if Profile.ItemIndex > 0 then
  begin
    var FileName := FormatProfilesFolder + Profile.Items[Profile.ItemIndex] + '.json';
    if FileExists(FileName) then
      FormatOptionsFromJson(TFile.ReadAllText(FileName, TEncoding.UTF8), Options);
  end;
  Show(Options);
end;

procedure TFormatPage.ImportClick(Sender: TObject);
begin
  var FileDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
  try
    FileDialog.Filter := 'Formatter (*.json)|*.json';
    if not FileDialog.Execute(Window) then
      Exit;
    var Options := TFormatOptions.Default;
    if not FormatOptionsFromJson(TFile.ReadAllText(FileDialog.FileName, TEncoding.UTF8), Options) then
      Exit;
    { kept as a profile of its own name (a project's .formatter.json: the folder's) }
    var Name := ChangeFileExt(ExtractFileName(FileDialog.FileName), '');
    if (Name = '') or (Name = '.formatter') then
      Name := ExtractFileName(ExcludeTrailingPathDelimiter(ExtractFilePath(FileDialog.FileName)));
    ForceDirectories(FormatProfilesFolder);
    TAtomicFile.WriteAllText(FormatProfilesFolder + Name + '.json', FormatOptionsToJson(Options), True);
    FillProfiles(Name);
    Show(Options);
  finally
    FileDialog.Free;
  end;
end;

procedure TFormatPage.ExportClick(Sender: TObject);
begin
  var SaveDialog := Vcl.Base.Dialogs.TFileSaveDialog.Create(nil);
  try
    SaveDialog.DefaultExt := 'json';
    SaveDialog.Filter := 'Formatter (*.json)|*.json';
    ForceDirectories(FormatProfilesFolder);
    SaveDialog.InitialDir := FormatProfilesFolder;
    if not SaveDialog.Execute(Window) then
      Exit;
    TFile.WriteAllText(SaveDialog.FileName, FormatOptionsToJson(Chosen), TEncoding.UTF8);
    { saved among the profiles: one of them now }
    if SameText(ExtractFilePath(ExpandFileName(SaveDialog.FileName)), FormatProfilesFolder) then
      FillProfiles(ChangeFileExt(ExtractFileName(SaveDialog.FileName), ''));
  finally
    SaveDialog.Free;
  end;
end;

type
  { the main window as what it is (the interface cannot name TIdeShell: IdeShell uses this unit there) }
  TIdeSettingsShell = class helper for TIdeSettings
    function Shell: TIdeShell; inline;
  end;

function TIdeSettingsShell.Shell: TIdeShell;
begin
  Result := TIdeShell(ShellForm);
end;

constructor TIdeSettings.Create(AShell: Vcl.WinForms.TWinForm);
begin
  inherited Create;
  ShellForm := AShell;
end;

procedure TIdeSettings.ApplyDelphiSettings(const ASettings: TDelphiSettings; const AParts: TArray<Boolean>);
begin
  DelphiOverOptions(ASettings, AParts, Shell.Options);
  { the Tools menu: Delphi's items not there yet (by title) }
  if AParts[3] then
  begin
    for var Tool in ASettings.Tools do
    begin
      var Known := False;
      for var Have in Shell.ExternalTools do
        Known := Known or SameText(Have.Title, Tool.Title);
      if not Known then
      begin
        var Added := Default(TExternalTool);
        Added.Title := Tool.Title;
        Added.Program_ := Tool.Path;
        Added.Folder := Tool.Folder;
        Added.Parameters := Tool.Params;
        Shell.ExternalTools := Shell.ExternalTools + [Added];
      end;
    end;
    Shell.SaveExternalTools;
    Shell.BuildMenu;
  end;
  { the recent projects: their folders (the latest first stays first) }
  if AParts[4] then
    for var Index := High(ASettings.Projects) downto 0 do
      if DirectoryExists(ExtractFilePath(ASettings.Projects[Index])) then
        Shell.AddRecent(ExcludeTrailingPathDelimiter(ExtractFilePath(ASettings.Projects[Index])));
  SaveOptions;
  ApplyOptions;
  if Shell.Options.Theme <> (if Vcl.Themes.IsDarkTheme then 'dark' else 'light') then
    Shell.ApplyColorScheme;
  Shell.Log(SRes(@SImportDelphiDone, [ASettings.Version]));
end;

procedure TIdeSettings.ImportDelphiSettings;
begin
  var Source := TRegistryValues.Create;
  var Settings: TDelphiSettings;
  try
    Settings := ReadDelphiSettings(Source);
  finally
    Source.Free;
  end;
  if Settings.Version = '' then
  begin
    Shell.Log(SRes(@SImportDelphiNone));
    ShowMessageBox(SRes(@SImportDelphiNone));
    Exit;
  end;
  var YesNo := function(const AFlag: string): string
    begin
      Result := if AFlag = 'True' then SRes(@SImportDelphiOn) else if AFlag = 'False' then SRes(@SImportDelphiOff) else '-';
    end;
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdToolsImportDelphiSettings)), dsSmall);
  try
    { the longest line (the form designer's) whole }
    Dialog.ClientWidth := 480;
    var Heading := TLabel.Create(Dialog);
    Heading.Parent := Dialog;
    Heading.Caption := SRes(@SImportDelphiFrom, [Settings.Version]);
    var Texts := [SRes(@SImportDelphiEditor, [Settings.EditorFont, Settings.EditorFontSize, Settings.TabWidth]),
      SRes(@SImportDelphiDesigner, [Settings.GridSize, YesNo(Settings.ShowGrid), YesNo(Settings.Guidelines),
        YesNo(Settings.ShowNonVisual)]),
      { the theme as the Options page names it }
      SRes(@SImportDelphiTheme, [if Settings.Theme = 'dark' then 'Dark' else if Settings.Theme = 'light' then 'Light' else '-',
        Settings.UIFont, Settings.UIFontSize]),
      SRes(@SImportDelphiTools, [Length(Settings.Tools)]),
      SRes(@SImportDelphiProjects, [Length(Settings.Projects)])];
    var Boxes: TArray<TCheckBox> := nil;
    for var Index := 0 to High(Texts) do
    begin
      var Box := TCheckBox.Create(Dialog);
      Box.Parent := Dialog;
      Box.Caption := Texts[Index];
      { what Delphi has: checked; an empty list: not }
      Box.Checked := not (((Index = 3) and (Settings.Tools = nil)) or ((Index = 4) and (Settings.Projects = nil)));
      Boxes := Boxes + [Box];
    end;
    Shell.DialogButtons(Dialog);
    Shell.ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;
    var Parts: TArray<Boolean> := nil;
    for var Box in Boxes do
      Parts := Parts + [Box.Checked];
    ApplyDelphiSettings(Settings, Parts);
  finally
    Dialog.Free;
  end;
end;

function TIdeSettings.FormatOptionsFor(const AFileName: string): TFormatOptions;
begin
  Result := Shell.Options.FormatOptions;
  { a project's own: .formatter.json in the file's folder or one above it, up to the project's }
  var Settings := FormatterFileFor(AFileName, Shell.FFolder);
  if Settings <> '' then
    FormatOptionsFromFile(Settings, Result);
end;

function TIdeSettings.OptionsFile: string;
begin
  Result := ExtractFilePath(Shell.RecentFile) + 'options.json';
end;

{ options.json's object, empty when there is none; a damaged file is kept beside it (.bad) }
function ReadOptionsFile(ASettings: TIdeSettings): TJsonObject;
begin
  try
    Result := ReadJsonFile(ASettings.OptionsFile);
  except
    on EIdeFile do
    begin
      var Kept := ASettings.OptionsFile + '.bad';
      TFile.Copy(ASettings.OptionsFile, Kept, True);
      TFile.Delete(ASettings.OptionsFile);
      ASettings.Shell.Log(SRes(@SOptionsDamaged, [Kept]), okError);
      Result := TJsonObject.Create;
    end;
  end;
end;

procedure TIdeSettings.PaletteToOptions;
begin
  Shell.Options.PaletteUsage := Shell.Palette.UsageText;
  Shell.Options.PaletteRecent := Shell.Palette.RecentText;
  Shell.Options.PaletteFavorites := Shell.Palette.FavoritesText;
  Shell.Options.PaletteHidden := Shell.Palette.HiddenText;
end;

procedure TIdeSettings.PaletteFromOptions;
begin
  Shell.Palette.UsageText := Shell.Options.PaletteUsage;
  Shell.Palette.RecentText := Shell.Options.PaletteRecent;
  Shell.Palette.FavoritesText := Shell.Options.PaletteFavorites;
  Shell.Palette.HiddenText := Shell.Options.PaletteHidden;
end;

procedure TIdeSettings.LoadOptions;
begin
  Shell.Options := TIdeOptions.Defaults;
  if not Vcl.Base.Forms.Application.Unattended then
    try
      var Doc := autofree ReadOptionsFile(Self);
      Shell.Options := TIdeOptions.FromJson(Doc.ToJSON(True));
    except
      { the IDE starts with the defaults; the file stays, and a save writes only what is changed from here }
      on E: Exception do
        Shell.Log(E.Message, okError);
    end;
  KnownOptions := Shell.Options.ToJson;
  { the language chosen last time }
  if (Shell.Options.Language <> '') and (Shell.Options.Language <> CurrentLangCode) then
    ChangeLanguage(Shell.Options.Language);
  { what the palette learned before }
  PaletteFromOptions;
  if Shell.Options.Keymap <> '' then
    ApplyKeymap(Shell.Options.Keymap);
  { the packages installed before (a test run has no options: none) }
  for var PackageFile in Shell.Options.Packages.Split([';']) do
    if PackageFile <> '' then
    begin
      var Failure := if FileExists(PackageFile) then Shell.InstallDesignPackage(PackageFile) else SRes(@SPackageFileMissing);
      if Failure <> '' then
        Shell.KeepWaiting(PackageFile, Failure);
    end;
  { the theme, the editors' view, the docks, the inspector, the palette's order }
  ApplyOptions;
  { where the window was }
  if Shell.Options.WindowPlace <> '' then
    Shell.RestoreWindowPlace(Shell.Options.WindowPlace);
end;

const
  { the options that belong to this machine }
  MachineOptions: array[0..3] of string = ('windowPlace', 'packages', OutsideRightsKey, AssistantCommandKey);
  { the user's files beside the options that go with them }
  SettingsFiles: array[0..1] of string = ('templates', 'tools');

function TIdeSettings.ExportSettings(const AFileName: string): TArray<string>;
begin
  Result := ['options'];
  PaletteToOptions;
  var Doc := TJsonObject.Create;
  try
    Doc.I['lumiStudioSettings'] := 1;
    var Options := TJsonObject.Parse(Shell.Options.ToJson) as TJsonObject;
    for var Name in MachineOptions do
      Options.Remove(Name);
    Doc.O['options'] := Options;
    for var Name in SettingsFiles do
    begin
      var FileName := ExtractFilePath(Shell.RecentFile) + Name + '.json';
      if Vcl.Base.Forms.Application.Unattended or not FileExists(FileName) then
        Continue;
      Doc.O[Name] := TJsonObject.Parse(TFile.ReadAllText(FileName, TEncoding.UTF8)) as TJsonObject;
      Result := Result + [Name];
    end;
    ForceDirectories(ExtractFilePath(ExpandFileName(AFileName)));
    TFile.WriteAllText(AFileName, Doc.ToJSON(False), TEncoding.UTF8);
  finally
    Doc.Free;
  end;
end;

function TIdeSettings.IsSettingsFile(const AFileName: string): Boolean;
begin
  try
    var Doc := TJsonObject.Parse(TFile.ReadAllText(AFileName, TEncoding.UTF8));
    try
      Result := (Doc is TJsonObject) and TJsonObject(Doc).Contains('lumiStudioSettings');
    finally
      Doc.Free;
    end;
  except
    on Exception do
      Result := False;
  end;
end;

function TIdeSettings.ImportSettings(const AFileName: string): TArray<string>;
begin
  Result := nil;
  var Doc := TJsonObject.Parse(TFile.ReadAllText(AFileName, TEncoding.UTF8)) as TJsonObject;
  try
    if not Doc.Contains('lumiStudioSettings') then
      raise Exception.CreateFmt('%s is not a lumiStudio settings file', [AFileName]);

    if Doc.Types['options'] = jdtObject then
    begin
      { the file's options over these: what it does not name, and this machine's, stay }
      PaletteToOptions;
      var Merged := TJsonObject.Parse(Shell.Options.ToJson) as TJsonObject;
      try
        var Taken := Doc.O['options'];
        for var Index := 0 to Taken.Count - 1 do
        begin
          var Name := Taken.Names[Index];
          var Machine := False;
          for var Own in MachineOptions do
            Machine := Machine or SameText(Own, Name);
          if not Machine then
            Merged.Values[Name] := Taken.Values[Name];
        end;
        var Before := Shell.Options;
        Shell.Options := TIdeOptions.FromJson(Merged.ToJSON(True));
        SaveOptions;
        PaletteFromOptions;
        ApplyOptions;
        if (Shell.Options.Language <> '') and (Shell.Options.Language <> CurrentLangCode) then
          ChangeLanguage(Shell.Options.Language);
        if Shell.Options.Keymap <> Before.Keymap then
          ApplyKeymap(Shell.Options.Keymap);
        if Shell.Options.Theme <> Before.Theme then
          Shell.ApplyColorScheme;
      finally
        Merged.Free;
      end;
      Result := Result + ['options'];
    end;

    for var Name in SettingsFiles do
      if Doc.Types[Name] = jdtObject then
      begin
        if not Vcl.Base.Forms.Application.Unattended then
        begin
          var FileName := ExtractFilePath(Shell.RecentFile) + Name + '.json';
          ForceDirectories(ExtractFilePath(FileName));
          TFile.WriteAllText(FileName, Doc.O[Name].ToJSON(False), TEncoding.UTF8);
        end;
        Result := Result + [Name];
      end;
    Shell.LoadExternalTools;
    Shell.BuildMenu;
    Shell.BuildToolBar;
  finally
    Doc.Free;
  end;
end;

procedure TIdeSettings.SaveOptions;
begin
  if Vcl.Base.Forms.Application.Unattended then
    Exit;
  var Json := Shell.Options.ToJson;
  var Mine := autofree ParseJsonObject(Json);
  var Known := autofree ParseJsonObject(KnownOptions);
  var Doc := autofree ReadOptionsFile(Self);
  { no file (or a damaged one put aside): all of them }
  var Whole := (Known = nil) or (Doc.Count = 0);
  for var I := 0 to Mine.Count - 1 do
  begin
    var Name := Mine.Names[I];
    if Whole or (Mine.S[Name] <> Known.S[Name]) then
      Doc.Values[Name] := Mine.Values[Name];
  end;
  WriteJsonFile(OptionsFile, Doc);
  KnownOptions := Json;
end;

procedure TIdeSettings.ApplySearchOptions(AEditor: TCodeEditor);
begin
  AEditor.FindController.CaseSensitive := Shell.Options.SearchCase;
  AEditor.FindController.WholeWords := Shell.Options.SearchWholeWords;
  AEditor.FindController.WrapAround := Shell.Options.SearchWrap;
  AEditor.FindController.HighlightResults := Shell.Options.SearchHighlight;
end;

procedure TIdeSettings.ApplyStatusParts;
begin
  Shell.StatusLine.Update;
end;

{ the editor's keys as Delphi's (its default keymap): the text editor's own defaults are a general editor's, some on
  keys Delphi gives the IDE (Ctrl+F2 Program Reset, Alt+arrows Back/Forward/Find Declaration, Ctrl+Enter Open File at
  Cursor) }
procedure ApplyDelphiEditorKeys(AEditor: TCodeEditor);
const
  VK_OEM_4 = $DB; { [ }
  VK_OEM_6 = $DD; { ] }
begin
  var Keys := AEditor.KeyCommands;
  var Unbind := procedure(AKey: Word; AShift: TShiftState)
    begin
      var Found := Keys.FindKeyCode(AKey, AShift);
      while Found >= 0 do
      begin
        Keys.Delete(Found);
        Found := Keys.FindKeyCode(AKey, AShift);
      end;
    end;
  var Bind := procedure(ACommand: TTextEditorCommand; AShift: TShiftState; AKey: Word; ASecond: Word)
    begin
      { again on each options change: the key once }
      if ASecond = 0 then
        Unbind(AKey, AShift);
      Keys.Add(ACommand, AShift, AKey);
      if ASecond <> 0 then
        Keys.Items[Keys.Count - 1].SecondaryKey := ASecond;
    end;
  { Delphi has no F2 keys in the editor; Ctrl+F2 is Program Reset }
  Unbind(VK_F2, [ssCtrl]);
  Unbind(VK_F2, []);
  Unbind(VK_F2, [ssShift]);
  { Ctrl+M is not Delphi's matching pair: Alt+[ and Alt+] are }
  Unbind(Ord('M'), [ssCtrl]);
  Bind(TKeyCommands.GoToMatchingPair, [ssAlt], VK_OEM_4, 0);
  Bind(TKeyCommands.GoToMatchingPair, [ssAlt], VK_OEM_6, 0);
  { the column selection on Shift+Alt+arrows (Alt+Left/Right/Up are the IDE's Back, Forward, Find Declaration) }
  for var Arrow in [VK_LEFT, VK_RIGHT, VK_UP, VK_DOWN] do
  begin
    var Found := Keys.FindKeyCode(Arrow, [ssAlt]);
    if Found >= 0 then
    begin
      var Command := Keys.Items[Found].Command;
      Unbind(Arrow, [ssAlt]);
      Unbind(Arrow, [ssShift, ssAlt]);
      Bind(Command, [ssShift, ssAlt], Arrow, 0);
    end;
  end;
  { Ctrl+Enter is Open File at Cursor; a new line is Ctrl+N (Delphi's), Ctrl+T deletes the word (Delphi's) }
  Unbind(VK_RETURN, [ssCtrl]);
  Unbind(Ord('N'), [ssCtrl]);
  Bind(TKeyCommands.InsertLine, [ssCtrl], Ord('N'), 0);
  Unbind(Ord('T'), [ssCtrl]);
  Bind(TKeyCommands.DeleteWord, [ssCtrl], Ord('T'), 0);
  { the block indent as Ctrl+K I / Ctrl+K U too }
  if Keys.FindKeyCodes(Ord('K'), [ssCtrl], Ord('I'), []) < 0 then
    Bind(TKeyCommands.BlockIndent, [ssCtrl], Ord('K'), Ord('I'));
  if Keys.FindKeyCodes(Ord('K'), [ssCtrl], Ord('U'), []) < 0 then
    Bind(TKeyCommands.BlockUnindent, [ssCtrl], Ord('K'), Ord('U'));
end;

procedure TIdeSettings.ApplyEditorOptions(AEditor: TCodeEditor; const AFileName: string);
begin
  ApplyDelphiEditorKeys(AEditor);
  AEditor.Fonts.Text.Name := Shell.Options.EditorFont;
  AEditor.Fonts.Text.Size := Shell.Options.EditorFontSize;
  AEditor.Tabs.Width := Shell.Options.TabWidth;
  { the language's own (Source Options) over the editor's }
  var UseTabs := False;
  var LanguageWidth := 0;
  var Language := SourceLanguageOf(AFileName);
  var OwnTabs := (Language >= 0) and LanguageTabsOf(Shell.Options.LanguageTabs, SourceLanguages[Language], LanguageWidth, UseTabs);
  if OwnTabs then
    AEditor.Tabs.Width := LanguageWidth;
  AEditor.CompletionProposal.Trigger.Active := Shell.Options.AutoCompletion;
  AEditor.CompletionProposal.Trigger.Interval := Shell.Options.CompletionDelay;
  var TabOptions := AEditor.Tabs.Options - [toTabsToSpaces, toPreviousLineIndent];
  if (if OwnTabs then not UseTabs else Shell.Options.EditorTabsToSpaces) then
    Include(TabOptions, toTabsToSpaces);
  if Shell.Options.EditorSmartTabs then
    Include(TabOptions, toPreviousLineIndent);
  AEditor.Tabs.Options := TabOptions;
  var ScrollOptions := AEditor.Scroll.Options - [soPastEndOfLine];
  if Shell.Options.EditorPastEndOfLine then
    Include(ScrollOptions, soPastEndOfLine);
  AEditor.Scroll.Options := ScrollOptions;
  AEditor.RightMargin.Position := Shell.Options.EditorRightMarginColumn;
  AEditor.RightMargin.Visible := Shell.Options.EditorRightMargin;
  AEditor.ActiveLine.Visible := Shell.Options.EditorActiveLine;
  var EditorOptions := AEditor.Options - [eoAutoIndent, eoTrimTrailingSpaces];
  if Shell.Options.EditorAutoIndent then
    Include(EditorOptions, eoAutoIndent);
  if not Shell.Options.EditorKeepTrailingBlanks then
    Include(EditorOptions, eoTrimTrailingSpaces);
  AEditor.Options := EditorOptions;
  var UndoOptions: TTextEditorUndoOptions := [];
  if Shell.Options.EditorGroupUndo then
    Include(UndoOptions, uoGroupUndo);
  if Shell.Options.EditorUndoAfterSave then
    Include(UndoOptions, uoUndoAfterSave);
  AEditor.Undo.Options := UndoOptions;
  AEditor.MatchingPairs.Active := Shell.Options.EditorBracePairs;
  AEditor.SpecialChars.Visible := Shell.Options.EditorShowSpaces;
end;

procedure TIdeSettings.ApplyDockOptions;
begin
  { full width: in the window, under the side groups, over the status bar - the children align in their order, so it
    goes before the side groups, right after the status bar }
  var WantedParent: TWinControl := if Shell.Options.BottomFullWidth then TWinControl(Shell) else TWinControl(Shell.EditorArea);
  if Shell.BottomDock.Parent <> WantedParent then
  begin
    Shell.BottomDock.Parent := WantedParent;
    if Shell.Options.BottomFullWidth then
    begin
      Shell.BottomDock.SendToBack;
      Shell.StatusBar.SendToBack;
    end
    else
    begin
      { the editor area's first and lowest: at its bottom }
      Shell.BottomDock.SendToBack;
      Shell.BottomDock.Top := Shell.EditorArea.ClientHeight;
    end;
    { at once (the next paint would too, later) }
    Shell.Realign;
    Shell.EditorArea.Realign;
  end;
  if Shell.LeftDock.Docking.TabPosition <> TabSideOf(Shell.Options.LeftTabs) then
    Shell.LeftDock.Docking.TabPosition := TabSideOf(Shell.Options.LeftTabs);
  if Shell.RightDock.Docking.TabPosition <> TabSideOf(Shell.Options.RightTabs) then
    Shell.RightDock.Docking.TabPosition := TabSideOf(Shell.Options.RightTabs);
  if Shell.BottomDock.Docking.TabPosition <> TabSideOf(Shell.Options.BottomTabs) then
    Shell.BottomDock.Docking.TabPosition := TabSideOf(Shell.Options.BottomTabs);
end;

function TIdeSettings.TabSideHandler(AHost: TDockHost; const ASide: string): TMenuClickEvent;
begin
  Result := procedure(ASender: TObject)
    begin
      var Side := if ASide = 'top' then '' else ASide;
      if AHost = Shell.LeftDock then
        Shell.Options.LeftTabs := Side
      else if AHost = Shell.RightDock then
        Shell.Options.RightTabs := Side
      else
        Shell.Options.BottomTabs := Side;
      ApplyDockOptions;
      SaveOptions;
    end;
end;

procedure TIdeSettings.ApplyOptions;
begin
  ApplyDockOptions;
  { View > Editor's toggles, as kept }
  Shell.EditorsMinimap := Shell.Options.EditorMinimap;
  Shell.EditorsMinimapLarge := Shell.Options.EditorMinimapLarge;
  Shell.EditorsWordWrap := Shell.Options.EditorWordWrap;
  Shell.EditorsStickyScroll := Shell.Options.EditorStickyScroll;
  Shell.CodeInsight.EditorsParameterNames := Shell.Options.EditorParameterNames;
  Shell.CodeInsight.EditorsCodeLens := Shell.Options.EditorCodeLens;
  Shell.ApplyEditorView;
  ApplyStatusParts;
  { the Object Inspector's look (Tools > Options > Object Inspector) }
  Shell.Instances.Visible := Shell.Options.InspectorInstances;
  Shell.Inspector.ShowStatusBar := Shell.Options.InspectorStatusBar;
  Shell.Inspector.ShowGridLines := Shell.Options.InspectorGridLines;
  Shell.Inspector.ShowGutter := Shell.Options.InspectorGutter;
  Shell.Inspector.ShowItemHint := Shell.Options.InspectorHints;
  Shell.Inspector.ShowSearch := Shell.Options.InspectorSearch;
  Shell.Inspector.BoldNonDefault := Shell.Options.InspectorBold;
  { the IDE's font: the panels' (the file tree's as it started) }
  if Shell.DefaultUIFont = '' then
  begin
    Shell.DefaultUIFont := Shell.FileTree.Font.Name;
    Shell.DefaultUIFontSize := Shell.FileTree.Font.Size;
    Shell.AppliedUIFont := Shell.DefaultUIFont;
    Shell.AppliedUIFontSize := Shell.DefaultUIFontSize;
  end;
  var WantedFont := if Shell.Options.UIFont <> '' then Shell.Options.UIFont else Shell.DefaultUIFont;
  var WantedSize := if Shell.Options.UIFontSize > 0 then Shell.Options.UIFontSize else Shell.DefaultUIFontSize;
  if not SameText(Shell.AppliedUIFont, WantedFont) or (Shell.AppliedUIFontSize <> WantedSize) then
  begin
    { the controls with the window's font follow it (the SC ones do not take their parent's); a font of their own stays -
      the code editors', the bold headers' }
    var OldName := Shell.AppliedUIFont;
    var OldSize := Shell.AppliedUIFontSize;
    var Follow: TProc<TWinControl>;
    Follow := procedure(AParent: TWinControl)
      begin
        for var Index := 0 to AParent.ControlCount - 1 do
        begin
          var Child := AParent.Controls[Index];
          { a form being designed: the user's, as it is }
          var Designed := False;
          for var Open in Shell.FormDesigner.Designs do
            Designed := Designed or (TObject(Child) = TObject(Open.Surface));
          if Designed then
            Continue;
          if not (Child is TCodeEditor) and SameText(Child.Font.Name, OldName) and (Child.Font.Size = OldSize) then
          begin
            Child.Font.Name := WantedFont;
            Child.Font.Size := WantedSize;
          end;
          if Child is TWinControl then
            Follow(TWinControl(Child));
        end;
      end;
    Follow(Shell);
    Follow := nil;
    Shell.AppliedUIFont := WantedFont;
    Shell.AppliedUIFontSize := WantedSize;
  end;
  Shell.ApplyColorScheme;
  Shell.UpdateTitleBar;
  for var Index := 0 to Shell.Tabs.PageCount - 1 do
    if (Shell.Tabs.Pages[Index].ControlCount > 0) and (Shell.Tabs.Pages[Index].Controls[0] is TCodeEditor) then
    begin
      var Editor := TCodeEditor(Shell.Tabs.Pages[Index].Controls[0]);
      ApplyEditorOptions(Editor, Shell.Tabs.Pages[Index].Hint);
      for var Window in Shell.EditWindowsOf(Editor) do
        ApplyEditorOptions(Window.View, Shell.Tabs.Pages[Index].Hint);
    end;
  for var Open in Shell.FormDesigner.Designs do
  begin
    Open.Designer.Grid := Shell.Options.GridSize;
    Open.Designer.GridVisible := Shell.Options.ShowGrid;
    Open.Backdrop.ShowNavigator := Shell.Options.ShowDesignNavigator;
    Open.Designer.SnapLines := Shell.Options.SnapLines;
    Open.Designer.ShowNonVisual := Shell.Options.ShowNonVisual;
    Open.Designer.LinkMode := TLinkMode(Shell.Options.LinkMode);
    Shell.FormDesigner.ApplyDesignStyles(Open);
    Open.TermText := '';
    Open.Surface.Invalidate;
  end;
  Shell.FormDesigner.ScheduleTerms;
  Shell.Palette.Sort := TIdePaletteSort(Shell.Options.PaletteSort);
end;

procedure TIdeSettings.OptionsDialog(APage: Integer);
begin
  var Dialog := Shell.ModalDialog(PlainCaption(SRes(@SCmdToolsOptions)), dsLarge);
  try
    { Project Options' layout: the pages in a tree, a line, the page; each page's rows arranged before it shows }
    var Holder := TOptionsPages.Create(Dialog);
    Shell.DialogButtons(Dialog);
    { Delphi's buttons: Save, Cancel, Help }
    var Bar: TWinControl := nil;
    for var I := 0 to Dialog.ComponentCount - 1 do
      if (Dialog.Components[I] is TButton) and (TButton(Dialog.Components[I]).ModalResult = mrOk) then
      begin
        TButton(Dialog.Components[I]).Caption := SRes(@SOptionsSave);
        Bar := TButton(Dialog.Components[I]).Parent;
      end;
    for var I := 0 to Bar.ControlCount - 1 do
      Bar.Controls[I].Left := Bar.Controls[I].Left - 92;
    var HelpButton := TButton.Create(Dialog);
    HelpButton.Parent := Bar;
    HelpButton.Caption := SRes(@SOptionsHelp);
    HelpButton.SetBounds(Dialog.ClientWidth - 96, 8, 84, 28);
    HelpButton.OnClick := ToolButtonHandler(procedure begin Vcl.Commands.ExecuteCommand('help.documents'); end);
    { Delphi's layout: the search box in the title bar, the tree on the left, a line, the page under its title }
    var Body := TPanel.Create(Dialog);
    Body.Parent := Dialog;
    Body.Align := alClient;
    var Side := TPanel.Create(Dialog);
    Side.Parent := Body;
    Side.Align := alLeft;
    Side.Width := 220;
    Dialog.EnsureDialogTitleBar;
    var Search := TEdit.Create(Dialog);
    Search.TextHint := SRes(@SOptionsSearchHint);
    if Assigned(Dialog.TitleBar) then
    begin
      var CloseWidth := if Assigned(Dialog.TitleBar.Button(cbClose)) then Round(Dialog.TitleBar.Button(cbClose).Width) else 46;
      Search.Parent := Dialog.TitleBar;
      Search.SetBounds(Dialog.ClientWidth - CloseWidth - 12 - 180, Max((Round(Dialog.TitleBar.Height) - 24) div 2, 2), 180, 24);
    end
    else
    begin
      Search.Parent := Side;
      Search.Align := alTop;
    end;
    var OptionsTree := TOptionsTree.Create(Dialog);
    OptionsTree.Parent := Side;
    OptionsTree.Align := alClient;
    OptionsTree.DefaultLeafIcon := '';
    OptionsTree.ExpandGlyphKind := egkChevron;
    Holder.Tree := OptionsTree;
    var Line := TBevel.Create(Dialog);
    Line.Parent := Body;
    Line.Shape := bkRightLine;
    Line.Align := alLeft;
    Line.Width := 2;
    Line.Left := Side.Width;
    var PageSide := TPanel.Create(Dialog);
    PageSide.Parent := Body;
    PageSide.Align := alClient;
    var HeadingRow := TPanel.Create(Dialog);
    HeadingRow.Parent := PageSide;
    HeadingRow.Align := alTop;
    HeadingRow.Height := 52;
    Holder.Heading := TLabel.Create(Dialog);
    Holder.Heading.Parent := HeadingRow;
    Holder.Heading.AutoSize := False;
    Holder.Heading.Font.Size := 18;
    Holder.Heading.SetBounds(16, 8, 600, 40);
    var Work := TPanel.Create(Dialog);
    Work.Parent := PageSide;
    Work.Align := alClient;
    Holder.SelectLeft := TLabel.Create(Dialog);
    Holder.SelectLeft.Parent := Work;
    Holder.SelectLeft.Caption := SRes(@SOptionsSelectLeft);
    Holder.SelectLeft.SetBounds(16, 0, 600, 20);
    Holder.SelectLeft.Visible := False;
    var Wide := Dialog.ClientWidth - Side.Width - 2 - 32;
    var Titles := OptionsPageTitles;
    for var Index := 0 to High(Titles) do
    begin
      var Page := TPanel.Create(Dialog);
      Page.Parent := Work;
      Page.Align := alClient;
      Page.Visible := False;
      Holder.Pages := Holder.Pages + [Page];
    end;
    { Delphi's tree: IDE, Language, User Interface, Debugger (Third Party: the plugins' pages, below) }
    var Layout: TArray<TOptionsNode> := [
      OptionsNode(0, @SOptionsCatIde, 13),
        OptionsNode(1, @SOptionsDefaultFolders, 23),
        OptionsNode(1, @SOptionsCompiling, 6),
        OptionsNode(1, @SOptionsEnvironment, 7),
        OptionsNode(1, @SOptionsFileAssociationPage, 24),
        OptionsNode(1, @SOptionsDesktopLayout, 25),
        OptionsNode(1, @SOptionsWelcomePage, 26),
        OptionsNode(1, @SOptionsSaving, 10),
        OptionsNode(1, @SOutsideTitle, 28),
      OptionsNode(0, @SOptionsCatUserInterface, -1),
        OptionsNode(1, @SOptionsInspector, 9),
        OptionsNode(1, @SOptionsReopenMenu, 27),
        OptionsNode(1, @SInsightTitle, 19),
        OptionsNode(1, @SOptionsDesigner, 0),
        OptionsNode(1, @SOptionsTheme, 3),
        OptionsNode(1, @SOptionsDisplayLanguage, 1),
      OptionsNode(0, @SOptionsEditor, 2),
        OptionsNode(1, @SOptionsDisplay, 11),
        OptionsNode(1, @SOptionsStatusBar, 17),
        OptionsNode(1, @SOptionsZenMode, 18),
        OptionsNode(1, @SOptionsLineEndings, 14),
        OptionsNode(1, @SOptionsSearch, 16),
        OptionsNode(1, @SOptionsKeyMappings, 12),
        OptionsNode(1, @SOptionsCatLanguage, -1),
      OptionsNode(0, @SOptionsCatLanguage, -1),
        OptionsNode(1, @SOptionsCatPascal, -1),
          OptionsNode(2, @SOptionsFormatter, 4),
          OptionsNode(2, @SOptionsCodeInsight, 8),
      OptionsNode(0, @SOptionsDebugger, 5),
        OptionsNode(1, @SOptionsVisualizers, 21),
        OptionsNode(1, @SOptionsEventLog, 20),
        OptionsNode(1, @SOptionsSymbolTables, 22)];
    var Parents: TArray<TTreeNode> := [nil, nil, nil, nil];
    var EditorLanguages: TTreeNode := nil;
    for var Entry in Layout do
    begin
      var Node: TTreeNode;
      if Entry.Depth = 0 then
        Node := TTreeNode(Holder.Tree.RootNodes.Add)
      else
        Node := Parents[Entry.Depth - 1].AddChild('');
      Node.Text := SRes(Entry.Title);
      Node.Hint := if Entry.Page >= 0 then IntToStr(Entry.Page) else '';
      Parents[Entry.Depth] := Node;
      if (Entry.Depth = 1) and (Entry.Page < 0) and (Parents[0].Hint = '2') then
        EditorLanguages := Node;
    end;
    { Delphi's Editor > Language: a node per language (its tab options, one page for all) }
    for var I := 0 to High(SourceLanguages) do
    begin
      var LanguageNode := EditorLanguages.AddChild(SourceLanguages[I]);
      LanguageNode.Hint := '15';
      LanguageNode.Tag := I;
    end;
    var ThirdParty: TTreeNode := nil;
    { the plugins' pages: a label and a box per field, written back on OK }
    var PluginBoxes: TArray<TControl> := nil;
    var PluginKeys: TArray<string> := nil;
    for var PluginPage in PluginOptionPages do
    begin
      if ThirdParty = nil then
      begin
        ThirdParty := TTreeNode(Holder.Tree.RootNodes.Add);
        ThirdParty.Text := SRes(@SOptionsCatThirdParty);
      end;
      var Node := ThirdParty.AddChild(PluginPage.Title);
      Node.Hint := IntToStr(Length(Holder.Pages));
      var Page := TPanel.Create(Dialog);
      Page.Parent := Work;
      Page.Align := alClient;
      Page.Visible := False;
      Holder.Pages := Holder.Pages + [Page];
      var Fields := ParseJsonObject('{"a":' + PluginPage.Fields + '}');
      if Fields = nil then
        Continue;
      try
        var Top := 16;
        for var Index := 0 to Fields.A['a'].Count - 1 do
        begin
          var Field := Fields.A['a'].O[Index];
          var Value := PluginSetting(PluginPage.Id, Field.S['key']);
          var Box: TControl;
          if Field.S['type'] = 'boolean' then
          begin
            var Check := TCheckBox.Create(Dialog);
            Check.Caption := Field.S['title'];
            Check.Checked := SameText(Value, 'true');
            Box := Check;
            Box.SetBounds(16, Top, 400, 24);
          end
          else
          begin
            var Caption := TLabel.Create(Dialog);
            Caption.Parent := Page;
            Caption.Caption := Field.S['title'];
            Caption.SetBounds(16, Top, 400, 20);
            Inc(Top, 22);
            if Field.S['type'] = 'integer' then
            begin
              var Spin := TSpinEdit.Create(Dialog);
              Spin.Min := -MaxInt;
              Spin.Max := MaxInt;
              Spin.Value := StrToIntDef(Value, 0);
              Box := Spin;
              Box.SetBounds(16, Top, 120, 28);
            end
            else
            begin
              var Edit := TEdit.Create(Dialog);
              Edit.Text := Value;
              Box := Edit;
              Box.SetBounds(16, Top, 400, 28);
            end;
          end;
          Box.Parent := Page;
          Inc(Top, 36);
          PluginBoxes := PluginBoxes + [Box];
          PluginKeys := PluginKeys + [PluginPage.Id + #9 + Field.S['key']];
        end;
      finally
        Fields.Free;
      end;
    end;
    { Form Designer (Delphi's sections: Options, Grid options) }
    NewOptionsSection(Holder.Pages[0], SRes(@SOptionsSectionOptions));
    var NonVisualBox := TCheckBox.Create(Dialog);
    NonVisualBox.Parent := Holder.Pages[0];
    NonVisualBox.Caption := SRes(@SOptionsShowNonVisual);
    NonVisualBox.Checked := Shell.Options.ShowNonVisual;
    var ShowNavigator := TCheckBox.Create(Dialog);
    ShowNavigator.Parent := Holder.Pages[0];
    ShowNavigator.Caption := SRes(@SOptionsShowDesignNavigator);
    ShowNavigator.Checked := Shell.Options.ShowDesignNavigator;
    var DesignFirstBox := TCheckBox.Create(Dialog);
    DesignFirstBox.Parent := Holder.Pages[0];
    DesignFirstBox.Caption := SRes(@SOptionsDesignTabFirst);
    DesignFirstBox.Checked := Shell.Options.DesignTabFirst;
    var LinksLabel := TLabel.Create(Dialog);
    LinksLabel.Parent := Holder.Pages[0];
    LinksLabel.Caption := SRes(@SOptionsLinkMode);
    var LinksBox := TComboBox.Create(Dialog);
    LinksBox.Parent := Holder.Pages[0];
    LinksBox.Items.Add(SRes(@SLinkModeNone));
    LinksBox.Items.Add(SRes(@SLinkModeAlways));
    LinksBox.Items.Add(SRes(@SLinkModeSelected));
    LinksBox.ItemIndex := Shell.Options.LinkMode;
    var DesignSheetLabel := TLabel.Create(Dialog);
    DesignSheetLabel.Parent := Holder.Pages[0];
    DesignSheetLabel.Caption := SRes(@SOptionsDesignStyleSheet);
    var DesignSheetBox := TEdit.Create(Dialog);
    DesignSheetBox.Parent := Holder.Pages[0];
    DesignSheetBox.Text := Shell.Options.DesignStyleSheet;
    NewOptionsSection(Holder.Pages[0], SRes(@SOptionsSectionGrid));
    var ShowGrid := TCheckBox.Create(Dialog);
    ShowGrid.Parent := Holder.Pages[0];
    ShowGrid.Caption := SRes(@SOptionsShowGrid);
    ShowGrid.Checked := Shell.Options.ShowGrid;
    var Snap := TCheckBox.Create(Dialog);
    Snap.Parent := Holder.Pages[0];
    Snap.Caption := SRes(@SOptionsSnapLines);
    Snap.Checked := Shell.Options.SnapLines;
    var GridLabel := TLabel.Create(Dialog);
    GridLabel.Parent := Holder.Pages[0];
    GridLabel.Caption := SRes(@SOptionsGridSize);
    var Grid := TSpinEdit.Create(Dialog);
    Grid.Parent := Holder.Pages[0];
    Grid.Min := 2;
    Grid.Max := 32;
    Grid.Value := Shell.Options.GridSize;
    { Language }
    { every language there is, by its own name }
    var Languages := IdeLanguages;
    var LanguagesLabel := TLabel.Create(Dialog);
    LanguagesLabel.Parent := Holder.Pages[1];
    LanguagesLabel.Caption := SRes(@SOptionsLanguage);
    { as many as there are language files: a list, which scrolls }
    var Language := TListBox.Create(Dialog);
    Language.Parent := Holder.Pages[1];
    LanguagesLabel.FocusControl := Language;
    for var Info in Languages do
      Language.Items.Add(if SameText(Info.Title, Info.Code) then Info.Title else Info.Title + '  (' + Info.Code + ')');
    for var I := 0 to High(Languages) do
      if SameText(Languages[I].Code, CurrentLangCode) then
        Language.SelectedIndex := I;
    { Editor (Delphi's Editor page): the editing's own in two columns; a file of no language's tabs; Error Insight }
    var EditColumns := TOptionColumns.Create(Dialog);
    EditColumns.Parent := Holder.Pages[2];
    var GroupUndoBox := EditColumns.Add(SRes(@SOptionsGroupUndo), Shell.Options.EditorGroupUndo);
    var PastEndBox := EditColumns.Add(SRes(@SOptionsPastEndOfLine), Shell.Options.EditorPastEndOfLine);
    var BracePairsBox := EditColumns.Add(SRes(@SOptionsBracePairs), Shell.Options.EditorBracePairs);
    var UndoAfterSaveBox := EditColumns.Add(SRes(@SOptionsUndoAfterSave), Shell.Options.EditorUndoAfterSave);
    var TabsToSpacesBox := EditColumns.Add(SRes(@SOptionsTabsToSpaces), Shell.Options.EditorTabsToSpaces);
    var TabLabel := TLabel.Create(Dialog);
    TabLabel.Parent := Holder.Pages[2];
    TabLabel.Caption := SRes(@SOptionsTabWidth);
    var TabBox := TSpinEdit.Create(Dialog);
    TabBox.Parent := Holder.Pages[2];
    TabBox.Min := 1;
    TabBox.Max := 16;
    TabBox.Value := Shell.Options.TabWidth;
    var AutoBox := TCheckBox.Create(Dialog);
    AutoBox.Parent := Holder.Pages[8];
    AutoBox.Caption := SRes(@SOptionsAutoCompletion);
    AutoBox.Checked := Shell.Options.AutoCompletion;
    AutoBox.SetBounds(16, 12, 300, 24);
    NewOptionsSection(Holder.Pages[2], SRes(@SOptionsSectionErrorInsight));
    var FadeBox := TCheckBox.Create(Dialog);
    FadeBox.Parent := Holder.Pages[2];
    FadeBox.Caption := SRes(@SOptionsFadeUnused);
    FadeBox.Checked := Shell.Options.FadeUnused;
    var SpellBox := TCheckBox.Create(Dialog);
    SpellBox.Parent := Holder.Pages[2];
    SpellBox.Caption := SRes(@SOptionsSpelling);
    SpellBox.Checked := Shell.Options.Spelling;
    var SpellLabel := TLabel.Create(Dialog);
    SpellLabel.Parent := Holder.Pages[2];
    SpellLabel.Caption := SRes(@SOptionsSpellLanguages);
    var SpellLanguagesBox := TEdit.Create(Dialog);
    SpellLanguagesBox.Parent := Holder.Pages[2];
    SpellLanguagesBox.Text := Shell.Options.SpellLanguages;
    var InspectBox := TCheckBox.Create(Dialog);
    InspectBox.Parent := Holder.Pages[2];
    InspectBox.Caption := SRes(@SOptionsInspections);
    InspectBox.Checked := Shell.Options.Inspections;
    { the inspections each on or off }
    var InspectionKinds: TArray<string> := ['with', 'except', 'finallyExit', 'destroy', 'boolean', 'empty', 'raiseCast', 'self', 'format', 'result', 'inherited',
      'loopCapture', 'sameCondition', 'sameBranches', 'notRaised', 'raiseAgain', 'unguarded', 'freedUse', 'unreachable', 'josa',
      'testNotRun', 'testData', 'loopEnd', 'loopChange', 'createInTry', 'ownProperty', 'sqlName', 'notFreed'];
    var InspectionTitles: TArray<string> := [SRes(@SInspectWith), SRes(@SInspectExcept), SRes(@SInspectFinallyExit), SRes(@SInspectDestroy), SRes(@SInspectBoolean), SRes(@SInspectEmpty), SRes(@SInspectRaiseCast), SRes(@SInspectSelf), SRes(@SInspectFormat), SRes(@SInspectResult), SRes(@SInspectInherited),
      SRes(@SInspectLoopCapture), SRes(@SInspectSameCondition), SRes(@SInspectSameBranches), SRes(@SInspectNotRaised),
      SRes(@SInspectRaiseAgain), SRes(@SInspectUnguarded), SRes(@SInspectFreedUse), SRes(@SInspectUnreachable), SRes(@SInspectJosa),
      SRes(@SInspectTestNotRun), SRes(@SInspectTestData), SRes(@SInspectLoopEnd), SRes(@SInspectLoopChange),
      SRes(@SInspectCreateInTry), SRes(@SInspectOwnProperty), SRes(@SInspectSqlName), SRes(@SInspectNotFreed)];
    var KindList := TListBox.Create(Dialog);
    KindList.Parent := Holder.Pages[2];
    KindList.ShowCheckBoxes := True;
    KindList.Height := 150;
    for var KindIndex := 0 to High(InspectionKinds) do
    begin
      KindList.Items.Add(InspectionTitles[KindIndex]);
      KindList.Items[KindIndex].Checked := not Shell.Options.DisabledInspections.Contains(',' + InspectionKinds[KindIndex] + ',');
    end;
    { Theme: SC's light and dark, the user's own - the one chosen even when its file is gone }
    var ThemeNames: TArray<string> := [LightThemeName, DarkThemeName] + Shell.ThemeEditor.Store.Names;
    if not Shell.ThemeEditor.Store.Exists(Shell.Options.Theme) then
      ThemeNames := ThemeNames + [Shell.Options.Theme];
    var ThemeLabel := TLabel.Create(Dialog);
    ThemeLabel.Parent := Holder.Pages[3];
    ThemeLabel.Caption := SRes(@SOptionsTheme);
    var ThemeChoice := TComboBox.Create(Dialog);
    ThemeChoice.Parent := Holder.Pages[3];
    ThemeLabel.FocusControl := ThemeChoice;
    for var ThemeName in ThemeNames do
    begin
      ThemeChoice.Items.Add(ThemeTitle(ThemeName));
      if SameText(ThemeName, Shell.Options.Theme) then
        ThemeChoice.ItemIndex := ThemeChoice.Items.Count - 1;
    end;
    { the IDE's font (Delphi's IDE Font section): the default's shown, greyed, until it is customized }
    NewOptionsSection(Holder.Pages[3], SRes(@SOptionsSectionIdeFont));
    var CustomFontBox := TCheckBox.Create(Dialog);
    CustomFontBox.Parent := Holder.Pages[3];
    CustomFontBox.Caption := SRes(@SOptionsCustomizeUIFont);
    CustomFontBox.Checked := Shell.Options.UIFont <> '';
    var UIFontLabel := TLabel.Create(Dialog);
    UIFontLabel.Parent := Holder.Pages[3];
    UIFontLabel.Caption := SRes(@SOptionsUIFont);
    var UIFontBox := TFontComboBox.Create(Dialog);
    UIFontBox.Parent := Holder.Pages[3];
    { the default: the panels' own, else the theme's (a control's font left empty is drawn in it) }
    var DefaultFont := if Shell.DefaultUIFont <> '' then Shell.DefaultUIFont else ThemeMetricStr('font.family', 'Segoe UI');
    var DefaultSize := if Shell.DefaultUIFontSize > 0 then Shell.DefaultUIFontSize else ThemeMetric('font.size', 9);
    UIFontBox.SelectedFont := if Shell.Options.UIFont <> '' then Shell.Options.UIFont else DefaultFont;
    var UISizeLabel := TLabel.Create(Dialog);
    UISizeLabel.Parent := Holder.Pages[3];
    UISizeLabel.Caption := SRes(@SOptionsUIFontSize);
    var UISizeBox := TFontSizeComboBox.Create(Dialog);
    UISizeBox.Parent := Holder.Pages[3];
    UISizeBox.SelectedSize := if Shell.Options.UIFontSize > 0 then Shell.Options.UIFontSize else DefaultSize;
    UIFontBox.SizeComboBox := UISizeBox;
    var UIFontEnable := procedure
      begin
        for var Control: TControl in [UIFontLabel, UIFontBox, UISizeLabel, UISizeBox] do
          Control.Enabled := CustomFontBox.Checked;
      end;
    UIFontEnable();
    CustomFontBox.OnClick := ToolButtonHandler(UIFontEnable);
    { Formatter: Insight.Format's options, the sample formatted with them as they change }
    var Formatter := TFormatPage.Create(Dialog);
    var FormatPage := Holder.Pages[4];
    var IndentLabel := TLabel.Create(Dialog);
    IndentLabel.Parent := FormatPage;
    IndentLabel.Caption := SRes(@SFormatIndent);
    IndentLabel.SetBounds(16, 12, 170, 20);
    Formatter.Indent := TSpinEdit.Create(Dialog);
    Formatter.Indent.Parent := FormatPage;
    Formatter.Indent.Min := 1;
    Formatter.Indent.Max := 8;
    Formatter.Indent.Value := Shell.Options.FormatIndent;
    Formatter.Indent.SetBounds(190, 8, 80, 28);
    var BlankLabel := TLabel.Create(Dialog);
    BlankLabel.Parent := FormatPage;
    BlankLabel.Caption := SRes(@SFormatBlankLines);
    BlankLabel.SetBounds(16, 46, 170, 20);
    Formatter.BlankLines := TSpinEdit.Create(Dialog);
    Formatter.BlankLines.Parent := FormatPage;
    Formatter.BlankLines.Min := 0;
    Formatter.BlankLines.Max := 9;
    Formatter.BlankLines.Value := Shell.Options.FormatBlankLines;
    Formatter.BlankLines.SetBounds(190, 42, 80, 28);
    Formatter.CommaSpace := TCheckBox.Create(Dialog);
    Formatter.CommaSpace.Parent := FormatPage;
    Formatter.CommaSpace.Caption := SRes(@SFormatCommaSpace);
    Formatter.CommaSpace.Checked := Shell.Options.FormatCommaSpace;
    Formatter.CommaSpace.SetBounds(16, 78, 250, 24);
    Formatter.AssignSpace := TCheckBox.Create(Dialog);
    Formatter.AssignSpace.Parent := FormatPage;
    Formatter.AssignSpace.Caption := SRes(@SFormatAssignSpace);
    Formatter.AssignSpace.Checked := Shell.Options.FormatAssignSpace;
    Formatter.AssignSpace.SetBounds(16, 104, 250, 24);
    Formatter.Keywords := RadioGroupOf(Dialog, SRes(@SFormatKeywords), [SRes(@SFormatKeywordsAsIs), SRes(@SFormatKeywordsLower),
      SRes(@SFormatKeywordsUpper)], 16, 250);
    Formatter.Keywords.Parent := FormatPage;
    Formatter.Keywords.SetBounds(16, 132, 250, 100);
    Formatter.Keywords.ItemIndex := if Shell.Options.FormatKeywords = 'lower' then 1 else if Shell.Options.FormatKeywords = 'upper' then 2 else 0;
    var SaveFormatBox := TCheckBox.Create(Dialog);
    SaveFormatBox.Parent := FormatPage;
    SaveFormatBox.Caption := SRes(@SFormatOnSave);
    SaveFormatBox.Checked := Shell.Options.FormatOnSave;
    SaveFormatBox.SetBounds(16, 240, 250, 24);
    var PreviewLabel := TLabel.Create(Dialog);
    PreviewLabel.Parent := FormatPage;
    PreviewLabel.Caption := SRes(@SFormatPreview);
    PreviewLabel.SetBounds(280, 12, 140, 20);
    { the source as the editor shows it: Pascal's colours, the editor's font }
    Formatter.Preview := TCodeEditor.Create(Dialog);
    Formatter.Preview.Parent := FormatPage;
    var PreviewLanguage := HighlighterFor('Preview.pas');
    if PreviewLanguage <> '' then
      Formatter.Preview.SetLanguage(PreviewLanguage);
    ApplyEditorOptions(Formatter.Preview, 'Preview.pas');
    Formatter.Preview.MinimapVisible := False;
    Formatter.Preview.ReadOnly := True;
    Formatter.Preview.SetBounds(280, 34, 280, 300);
    Formatter.Indent.OnChange := Formatter.Changed;
    Formatter.BlankLines.OnChange := Formatter.Changed;
    Formatter.CommaSpace.OnClick := Formatter.Changed;
    Formatter.AssignSpace.OnClick := Formatter.Changed;
    Formatter.Keywords.OnClick := Formatter.Changed;
    { the profiles: Default and the saved ones; import, export (a profile, a project's .formatter.json) }
    Formatter.Window := Dialog.Handle;
    var ProfileLabel := TLabel.Create(Dialog);
    ProfileLabel.Parent := FormatPage;
    ProfileLabel.Caption := SRes(@SFormatProfile);
    ProfileLabel.SetBounds(16, 278, 60, 20);
    Formatter.Profile := TComboBox.Create(Dialog);
    Formatter.Profile.Parent := FormatPage;
    Formatter.Profile.SetBounds(80, 274, 186, 28);
    Formatter.FillProfiles('');
    Formatter.Profile.ItemIndex := -1;
    Formatter.Profile.OnChange := Formatter.ProfileChange;
    var ImportButton := TButton.Create(Dialog);
    ImportButton.Parent := FormatPage;
    ImportButton.Caption := SRes(@SFormatImport);
    ImportButton.SetBounds(16, 308, 122, 28);
    ImportButton.OnClick := Formatter.ImportClick;
    var ExportButton := TButton.Create(Dialog);
    ExportButton.Parent := FormatPage;
    ExportButton.Caption := SRes(@SFormatExport);
    ExportButton.SetBounds(144, 308, 122, 28);
    ExportButton.OnClick := Formatter.ExportClick;
    Formatter.Changed(nil);
    { Debugger (Delphi's General, then its Language Exceptions: notify on them, the types to ignore) }
    var DebuggerPage := Holder.Pages[5];
    NewOptionsSection(DebuggerPage, SRes(@SOptionsSectionGeneral));
    var ChildrenBox := TCheckBox.Create(Dialog);
    ChildrenBox.Parent := DebuggerPage;
    ChildrenBox.Caption := SRes(@SOptionsDebugChildren);
    ChildrenBox.Checked := Shell.Options.DebugChildren;
    var NotifyBox := TCheckBox.Create(Dialog);
    NotifyBox.Parent := DebuggerPage;
    NotifyBox.Caption := SRes(@SOptionsNotifyExceptions);
    NotifyBox.Checked := Shell.Options.NotifyExceptions;
    NewOptionsSection(DebuggerPage, SRes(@SOptionsIgnoredExceptions));
    var IgnoredTools := NewListTools(DebuggerPage);
    var IgnoredList := NewNameList(Dialog, DebuggerPage, SRes(@SOptionsExceptionType), 480);
    IgnoredList.Height := 150;
    for var Ignored in Shell.Options.IgnoredExceptions.Split([';'], TStringSplitOptions.ExcludeEmpty) do
      IgnoredList.Items.Add(Ignored);
    AddListTool(IgnoredTools, 'add', SRes(@SOptionsAddException), procedure
      begin
        var Name := '';
        if not InputQuery(DialogCaption(SRes(@SOptionsAddException)).Replace('...', ''), SRes(@SOptionsExceptionType), Name) then
          Exit;
        Name := Trim(Name);
        if Name = '' then
          Exit;
        var Found := -1;
        for var I := 0 to IgnoredList.Items.Count - 1 do
          if SameText(IgnoredList.Items[I].Caption, Name) then
            Found := I;
        if Found < 0 then
          Found := IgnoredList.Items.Add(Name).Index;
        IgnoredList.SelectedIndex := Found;
      end);
    AddListTool(IgnoredTools, 'trash', SRes(@SOptionsRemoveException), procedure
      begin
        IgnoredList.DeleteAndSelectNext;
      end);
    { Compiling and Running: the Compiling window, closed by itself after a success }
    NewOptionsSection(Holder.Pages[6], SRes(@SOptionsSectionCompiling));
    var ProgressBox := TCheckBox.Create(Dialog);
    ProgressBox.Parent := Holder.Pages[6];
    ProgressBox.Caption := SRes(@SOptionsShowBuildProgress);
    ProgressBox.Checked := Shell.Options.ShowBuildProgress;
    ProgressBox.SetBounds(16, 0, 400, 24);
    var CloseBox := TCheckBox.Create(Dialog);
    CloseBox.Parent := Holder.Pages[6];
    CloseBox.Caption := SRes(@SBuildCloseOnSuccess);
    CloseBox.Checked := Shell.Options.CloseOnSuccess;
    CloseBox.SetBounds(16, 0, 400, 24);
    var CommandLineBox := TCheckBox.Create(Dialog);
    CommandLineBox.Parent := Holder.Pages[6];
    CommandLineBox.Caption := SRes(@SOptionsShowCommandLine);
    CommandLineBox.Checked := Shell.Options.ShowCommandLine;
    CommandLineBox.SetBounds(16, 0, 400, 24);
    NewOptionsSection(Holder.Pages[6], SRes(@SOptionsSectionRunning));
    var MinimizeBox := TCheckBox.Create(Dialog);
    MinimizeBox.Parent := Holder.Pages[6];
    MinimizeBox.Caption := SRes(@SOptionsMinimizeOnRun);
    MinimizeBox.Checked := Shell.Options.MinimizeOnRun;
    MinimizeBox.SetBounds(16, 0, 400, 24);
    { the WSL distribution programs for Linux run in }
    var LinuxLabel := TLabel.Create(Dialog);
    LinuxLabel.Parent := Holder.Pages[6];
    LinuxLabel.Caption := SRes(@SOptionsLinuxDistribution);
    var LinuxBox := TComboBox.Create(Dialog);
    LinuxBox.Parent := Holder.Pages[6];
    LinuxBox.Items.Add(SRes(@SOptionsDefaultDistribution));
    for var Name in WslDistributions do
      LinuxBox.Items.Add(Name);
    LinuxBox.ItemIndex := Max(0, LinuxBox.Items.IndexOf(Shell.Options.LinuxDistribution));
    LinuxLabel.FocusControl := LinuxBox;
    { Environment Variables (Delphi's): the system's variables (the IDE's own environment) in a list; the user's
      overrides (what a program run from the IDE gets) under it - one added from the system variable chosen, a new
      one, edited (a double click too), deleted }
    var EnvArea := TPanel.Create(Dialog);
    EnvArea.Parent := Holder.Pages[7];
    EnvArea.Align := alClient;
    var SystemSection := NewOptionsSection(EnvArea, SRes(@SOptionsSectionSystemVariables));
    var SystemList := TListView.Create(Dialog);
    SystemList.Parent := EnvArea;
    SystemList.ViewStyle := lvsReport;
    SystemList.Columns.Add(SRes(@SEnvColumnVariable), 180);
    SystemList.Columns.Add(SRes(@SEnvColumnValue), 600);
    for var Pair in SystemEnvironment do
    begin
      var Row := SystemList.Items.Add(Pair.Key);
      Row.SubItems.Add(Pair.Value);
    end;
    var OverridesSection := NewOptionsSection(EnvArea, SRes(@SOptionsUserOverrides));
    var OverrideTools := NewListTools(EnvArea);
    var AddOverride: TToolItem := nil;
    var EditOverride: TToolItem := nil;
    var DeleteOverride: TToolItem := nil;
    var OverridesList := TListView.Create(Dialog);
    OverridesList.Parent := EnvArea;
    OverridesList.ViewStyle := lvsReport;
    OverridesList.Columns.Add(SRes(@SEnvColumnVariable), 180);
    OverridesList.Columns.Add(SRes(@SEnvColumnValue), 600);
    for var Assignment in Shell.Options.EnvironmentOverrides.Split([#13, #10], TStringSplitOptions.ExcludeEmpty) do
      if Pos('=', Assignment) > 1 then
      begin
        var Row := OverridesList.Items.Add(Trim(Copy(Assignment, 1, Pos('=', Assignment) - 1)));
        Row.SubItems.Add(Copy(Assignment, Pos('=', Assignment) + 1, MaxInt));
      end;
    var EnvButtons := procedure
      begin
        AddOverride.Enabled := SystemList.SelectedIndex >= 0;
        EditOverride.Enabled := OverridesList.SelectedIndex >= 0;
        DeleteOverride.Enabled := OverridesList.SelectedIndex >= 0;
        OverrideTools.Invalidate;
      end;
    { a variable's name and value asked (Delphi's New User Variable): false when cancelled }
    var AskVariable := function(const ACaption: string; var AName, AValue: string): Boolean
      begin
        Result := False;
        var Ask := Shell.ModalDialog(ACaption, dsSmall);
        try
          var NameLabel := TLabel.Create(Ask);
          NameLabel.Parent := Ask;
          NameLabel.Caption := SRes(@SEnvName);
          var NameBox := TEdit.Create(Ask);
          NameBox.Parent := Ask;
          NameBox.Text := AName;
          NameLabel.FocusControl := NameBox;
          var ValueLabel := TLabel.Create(Ask);
          ValueLabel.Parent := Ask;
          ValueLabel.Caption := SRes(@SEnvValue);
          var ValueBox := TEdit.Create(Ask);
          ValueBox.Parent := Ask;
          ValueBox.Text := AValue;
          ValueLabel.FocusControl := ValueBox;
          Shell.DialogButtons(Ask);
          Shell.ArrangeDialog(Ask, []);
          Ask.ActiveControl := if AName = '' then NameBox else ValueBox;
          if (Ask.ShowModal <> mrOk) or (Trim(NameBox.Text) = '') or (Pos('=', Trim(NameBox.Text)) > 0) then
            Exit;
          AName := Trim(NameBox.Text);
          AValue := ValueBox.Text;
          Result := True;
        finally
          Ask.Free;
        end;
      end;
    { a variable put in the overrides: its row replaced when it is there, else added }
    var PutOverride := procedure(const AName, AValue: string)
      begin
        var At := -1;
        for var I := 0 to OverridesList.Items.Count - 1 do
          if SameText(OverridesList.Items[I].Caption, AName) then
            At := I;
        if At < 0 then
        begin
          var Row := OverridesList.Items.Add(AName);
          Row.SubItems.Add(AValue);
          At := OverridesList.Items.Count - 1;
        end
        else
        begin
          OverridesList.Items[At].Caption := AName;
          OverridesList.Items[At].SubItems[0] := AValue;
        end;
        OverridesList.SelectedIndex := At;
        EnvButtons();
      end;
    AddOverride := AddListTool(OverrideTools, 'copy', SRes(@SEnvAddOverride), procedure
      begin
        var At := SystemList.SelectedIndex;
        if At < 0 then
          Exit;
        var Name := SystemList.Items[At].Caption;
        var Value := SystemList.Items[At].SubItems[0];
        if AskVariable(SRes(@SEnvEditTitle), Name, Value) then
          PutOverride(Name, Value);
      end);
    AddListTool(OverrideTools, 'add', SRes(@SEnvNew), procedure
      begin
        var Name := '';
        var Value := '';
        if AskVariable(SRes(@SEnvNewTitle), Name, Value) then
          PutOverride(Name, Value);
      end);
    var EditChosen := procedure
      begin
        var At := OverridesList.SelectedIndex;
        if At < 0 then
          Exit;
        var Name := OverridesList.Items[At].Caption;
        var Value := OverridesList.Items[At].SubItems[0];
        if AskVariable(SRes(@SEnvEditTitle), Name, Value) then
        begin
          OverridesList.Items.Delete(At);
          PutOverride(Name, Value);
        end;
      end;
    EditOverride := AddListTool(OverrideTools, 'pen', SRes(@SEnvEdit), EditChosen);
    OverridesList.OnDblClick := ToolButtonHandler(EditChosen);
    DeleteOverride := AddListTool(OverrideTools, 'trash', SRes(@SEnvDelete), procedure
      begin
        OverridesList.DeleteAndSelectNext;
        EnvButtons();
      end);
    SystemList.OnSelect := ToolButtonHandler(EnvButtons);
    OverridesList.OnSelect := ToolButtonHandler(EnvButtons);
    EnvButtons();
    { Delphi's places: the system's list on top, the overrides' buttons and list under their heading }
    var EnvLayout := procedure
      begin
        var Width := EnvArea.ClientWidth - 32;
        var Height := EnvArea.ClientHeight;
        var ListHeight := Max((Height - 4 - 34 - 16 - 34 - 34 - 12) div 2, 80);
        { Delphi's: the system's section, the overrides' section indented under it }
        PlaceOptionsSection(SystemSection, 16, 4, Width);
        SystemList.SetBounds(16, 38, Width, ListHeight);
        var Y := 38 + ListHeight + 16;
        var Indent := 48;
        PlaceOptionsSection(OverridesSection, Indent, Y, 16 + Width - Indent);
        OverrideTools.SetBounds(Indent, Y + 34, 16 + Width - Indent, 30);
        OverridesList.SetBounds(Indent, Y + 68, 16 + Width - Indent, Max(Height - (Y + 68) - 12, 60));
      end;
    EnvArea.OnResize := ToolButtonHandler(EnvLayout);
    { Code Insight: completion (on, its delay), the parameter hint }
    var DelayLabel := TLabel.Create(Dialog);
    DelayLabel.Parent := Holder.Pages[8];
    DelayLabel.Caption := SRes(@SOptionsCompletionDelay);
    DelayLabel.SetBounds(36, 44, 200, 20);
    var DelayBox := TSpinEdit.Create(Dialog);
    DelayBox.Parent := Holder.Pages[8];
    DelayBox.Min := 0;
    DelayBox.Max := 5000;
    DelayBox.Value := Shell.Options.CompletionDelay;
    DelayBox.SetBounds(240, 40, 100, 28);
    var HintsBox := TCheckBox.Create(Dialog);
    HintsBox.Parent := Holder.Pages[8];
    HintsBox.Caption := SRes(@SOptionsAutoParameterHints);
    HintsBox.Checked := Shell.Options.AutoParameterHints;
    HintsBox.SetBounds(16, 80, 300, 24);
    { Object Inspector (Delphi's Options section; its order) }
    NewOptionsSection(Holder.Pages[9], SRes(@SOptionsSectionOptions));
    var InspectorBoxes: TArray<TCheckBox> := nil;
    var InspectorTitles := [SRes(@SOptionsInspectorInstances), SRes(@SOptionsInspectorSearch),
      SRes(@SOptionsInspectorStatusBar), SRes(@SOptionsInspectorGridLines), SRes(@SOptionsInspectorBold),
      SRes(@SOptionsInspectorGutter), SRes(@SOptionsInspectorHints)];
    var InspectorValues := [Shell.Options.InspectorInstances, Shell.Options.InspectorSearch, Shell.Options.InspectorStatusBar,
      Shell.Options.InspectorGridLines, Shell.Options.InspectorBold, Shell.Options.InspectorGutter, Shell.Options.InspectorHints];
    for var BoxIndex := 0 to High(InspectorTitles) do
    begin
      var Box := TCheckBox.Create(Dialog);
      Box.Parent := Holder.Pages[9];
      Box.Caption := InspectorTitles[BoxIndex];
      Box.Checked := InspectorValues[BoxIndex];
      InspectorBoxes := InspectorBoxes + [Box];
    end;
    { Saving and Recovering (Delphi's): Autorecover, then Autosave }
    NewOptionsSection(Holder.Pages[10], SRes(@SOptionsAutoRecover));
    var RecoverBox := TCheckBox.Create(Dialog);
    RecoverBox.Parent := Holder.Pages[10];
    RecoverBox.Caption := SRes(@SOptionsAutoRecoverEnabled);
    RecoverBox.Checked := Shell.Options.AutoRecover;
    var MinutesLabel := TLabel.Create(Dialog);
    MinutesLabel.Parent := Holder.Pages[10];
    MinutesLabel.Caption := SRes(@SOptionsAutoRecoverMinutes);
    var MinutesBox := TSpinEdit.Create(Dialog);
    MinutesBox.Parent := Holder.Pages[10];
    MinutesBox.Min := 1;
    MinutesBox.Max := 120;
    MinutesBox.Value := Shell.Options.AutoRecoverMinutes;
    MinutesLabel.FocusControl := MinutesBox;
    NewOptionsSection(Holder.Pages[10], SRes(@SOptionsSectionAutosave));
    var ProjectDesktopBox := TCheckBox.Create(Dialog);
    ProjectDesktopBox.Parent := Holder.Pages[10];
    ProjectDesktopBox.Caption := SRes(@SOptionsProjectDesktop);
    ProjectDesktopBox.Checked := Shell.Options.ProjectDesktop;
    var ReopenLastBox := TCheckBox.Create(Dialog);
    ReopenLastBox.Parent := Holder.Pages[10];
    ReopenLastBox.Caption := SRes(@SOptionsReopenLastProject);
    ReopenLastBox.Checked := Shell.Options.ReopenLastProject;
    var MainFormBox := TCheckBox.Create(Dialog);
    MainFormBox.Parent := Holder.Pages[10];
    MainFormBox.Caption := SRes(@SOptionsOpenMainForm);
    MainFormBox.Checked := Shell.Options.OpenMainForm;
    NewOptionsSection(Holder.Pages[10], SRes(@SOptionsSectionOutside));
    var NotifyReloadsBox := TCheckBox.Create(Dialog);
    NotifyReloadsBox.Parent := Holder.Pages[10];
    NotifyReloadsBox.Caption := SRes(@SOptionsNotifyReloads);
    NotifyReloadsBox.Checked := Shell.Options.NotifyReloads;
    { External Programs and AI: asked first, or everything allowed }
    NewOptionsSection(Holder.Pages[28], SRes(@SOutsideWorks));
    var OutsideLabel := TLabel.Create(Dialog);
    OutsideLabel.Parent := Holder.Pages[28];
    OutsideLabel.Caption := SRes(@SOutsideRights);
    var OutsideBox := TComboBox.Create(Dialog);
    OutsideBox.Parent := Holder.Pages[28];
    OutsideBox.Items.Add(SRes(@SOutsideAskChoice));
    OutsideBox.Items.Add(SRes(@SOutsideAllowChoice));
    OutsideBox.ItemIndex := if SameText(Shell.Options.OutsideRights, OutsideAllow) then 1 else 0;
    OutsideLabel.FocusControl := OutsideBox;
    { View > AI Assistant: the command line its panel runs }
    NewOptionsSection(Holder.Pages[28], SRes(@SPanelAssistant));
    var AssistantLabel := TLabel.Create(Dialog);
    AssistantLabel.Parent := Holder.Pages[28];
    AssistantLabel.Caption := SRes(@SAssistantCommand);
    var AssistantBox := TEdit.Create(Dialog);
    AssistantBox.Parent := Holder.Pages[28];
    AssistantBox.Width := 480;
    AssistantBox.Text := Shell.Options.AssistantCommand;
    AssistantLabel.FocusControl := AssistantBox;
    { Display (Delphi's): the right margin and View > Editor's toggles (the menu's captions) in two columns, the
      margin's column; the font, a sample in it }
    var DisplayColumns := TOptionColumns.Create(Dialog);
    DisplayColumns.Parent := Holder.Pages[11];
    var RightMarginBox := DisplayColumns.Add(SRes(@SOptionsRightMargin), Shell.Options.EditorRightMargin);
    var ViewIds: TArray<string> := ['view.wordWrap', 'view.minimap', 'view.minimapLarge', 'view.stickyScroll',
      'view.parameterNames', 'view.codeLens'];
    var ViewValues := [Shell.Options.EditorWordWrap, Shell.Options.EditorMinimap, Shell.Options.EditorMinimapLarge,
      Shell.Options.EditorStickyScroll, Shell.Options.EditorParameterNames, Shell.Options.EditorCodeLens];
    var ViewBoxes: TArray<TCheckBox> := nil;
    for var ViewIndex := 0 to High(ViewIds) do
    begin
      var Command := FindCommand(ViewIds[ViewIndex]);
      ViewBoxes := ViewBoxes + [DisplayColumns.Add(if Assigned(Command) then PlainCaption(Command.Caption) else
        ViewIds[ViewIndex], ViewValues[ViewIndex])];
    end;
    var MinimapShadeBox := DisplayColumns.Add(SRes(@SOptionsMinimapShade), Shell.Options.EditorMinimapShade);
    var MinimapMarksBox := DisplayColumns.Add(SRes(@SOptionsMinimapMarks), Shell.Options.EditorMinimapMarks);
    var MarginLabel := TLabel.Create(Dialog);
    MarginLabel.Parent := Holder.Pages[11];
    MarginLabel.Caption := SRes(@SOptionsRightMarginColumn);
    var MarginBox := TSpinEdit.Create(Dialog);
    MarginBox.Parent := Holder.Pages[11];
    MarginBox.Min := 20;
    MarginBox.Max := 400;
    MarginBox.Value := Shell.Options.EditorRightMarginColumn;
    NewOptionsSection(Holder.Pages[11], SRes(@SOptionsSectionFont));
    var FontLabel := TLabel.Create(Dialog);
    FontLabel.Parent := Holder.Pages[11];
    FontLabel.Caption := SRes(@SOptionsEditorFont);
    { the installed fonts, each drawn in itself; the size list shows the chosen one }
    var FontBox := TFontComboBox.Create(Dialog);
    FontBox.Parent := Holder.Pages[11];
    FontBox.SelectedFont := Shell.Options.EditorFont;
    var SizeLabel := TLabel.Create(Dialog);
    SizeLabel.Parent := Holder.Pages[11];
    SizeLabel.Caption := SRes(@SOptionsEditorFontSize);
    var SizeBox := TFontSizeComboBox.Create(Dialog);
    SizeBox.Parent := Holder.Pages[11];
    SizeBox.SelectedSize := Shell.Options.EditorFontSize;
    FontBox.SizeComboBox := SizeBox;
    var FontSample := TCodeEditor.Create(Dialog);
    FontSample.Parent := Holder.Pages[11];
    var SampleLanguage := HighlighterFor('Sample.pas');
    if SampleLanguage <> '' then
      FontSample.SetLanguage(SampleLanguage);
    ApplyEditorOptions(FontSample, 'Sample.pas');
    FontSample.MinimapVisible := False;
    FontSample.Text := 'procedure TForm1.Button1Click(Sender: TObject);' + sLineBreak + 'var' + sLineBreak +
      '  Count: Integer;' + sLineBreak + 'begin' + sLineBreak + '  Count := 12 + Length(''lumi'');' + sLineBreak +
      '  Caption := ''Count: '' + IntToStr(Count);' + sLineBreak + 'end;';
    FontSample.ReadOnly := True;
    FontSample.Height := 120;
    var SampleFont := procedure
      begin
        if Trim(FontBox.SelectedFont) <> '' then
          FontSample.Fonts.Text.Name := Trim(FontBox.SelectedFont);
        if SizeBox.SelectedSize > 0 then
          FontSample.Fonts.Text.Size := EnsureRange(Round(SizeBox.SelectedSize), 6, 48);
      end;
    FontBox.OnChange := ToolButtonHandler(SampleFont);
    SizeBox.OnChange := ToolButtonHandler(SampleFont);
    { Key Mappings (Delphi's: one keymap chosen; the menu's Tools > Keymap the same) }
    var KeymapIds: TArray<string> := [''];
    var KeymapTitles: TArray<string> := [PlainCaption(FindCommand('tools.keymap.default').Caption)];
    for var Keymap in Keymaps do
    begin
      KeymapIds := KeymapIds + [Keymap.Id];
      KeymapTitles := KeymapTitles + [Keymap.Title];
    end;
    var KeymapChoice := RadioGroupOf(Dialog, SRes(@SOptionsKeyMappings), KeymapTitles, 16, 220);
    KeymapChoice.Parent := Holder.Pages[12];
    KeymapChoice.ItemIndex := 0;
    for var I := 1 to High(KeymapIds) do
      if SameText(KeymapIds[I], Shell.Options.Keymap) then
        KeymapChoice.ItemIndex := I;
    { Welcome Page (Delphi's) }
    var WelcomeBox := TCheckBox.Create(Dialog);
    WelcomeBox.Parent := Holder.Pages[26];
    WelcomeBox.Caption := SRes(@SOptionsWelcomeAtStart);
    WelcomeBox.Checked := Shell.Options.WelcomeAtStart;
    var WelcomeCloseBox := TCheckBox.Create(Dialog);
    WelcomeCloseBox.Parent := Holder.Pages[26];
    WelcomeCloseBox.Caption := SRes(@SOptionsWelcomeCloseOnNew);
    WelcomeCloseBox.Checked := Shell.Options.WelcomeCloseOnNew;
    var UpdatesBox := TCheckBox.Create(Dialog);
    UpdatesBox.Parent := Holder.Pages[13];
    UpdatesBox.Caption := SRes(@SOptionsAutoCheckUpdates);
    UpdatesBox.Checked := Shell.Options.AutoCheckUpdates;
    { Desktop and Layout (Delphi's Desktop section): the saved desktop the IDE starts with, the one a debug session is in
      (View > Desktops' Set Startup Desktop and Set Debug Desktop) }
    NewOptionsSection(Holder.Pages[25], SRes(@SOptionsSectionDesktop));
    var SavedDesktops := Shell.Desktops.SavedDesktops;
    var StartupLabel := TLabel.Create(Dialog);
    StartupLabel.Parent := Holder.Pages[25];
    StartupLabel.Caption := SRes(@SOptionsStartupDesktop);
    var StartupBox := TComboBox.Create(Dialog);
    StartupBox.Parent := Holder.Pages[25];
    StartupBox.Items.Add(SRes(@SDesktopLastSession));
    for var Name in SavedDesktops do
      StartupBox.Items.Add(Name);
    StartupBox.ItemIndex := Max(0, StartupBox.Items.IndexOf(Shell.Options.StartupDesktop));
    StartupLabel.FocusControl := StartupBox;
    var DebugLabel := TLabel.Create(Dialog);
    DebugLabel.Parent := Holder.Pages[25];
    DebugLabel.Caption := SRes(@SOptionsDebugDesktop);
    var DebugBox := TComboBox.Create(Dialog);
    DebugBox.Parent := Holder.Pages[25];
    DebugBox.Items.Add(SRes(@SDesktopNone));
    for var Name in SavedDesktops do
      DebugBox.Items.Add(Name);
    DebugBox.ItemIndex := Max(0, DebugBox.Items.IndexOf(Shell.Options.DebugDesktop));
    DebugLabel.FocusControl := DebugBox;
    { Delphi's File Association: each main file type, opened by this lumiStudio from Explorer - the registry's state,
      not a stored option (another program may have taken a type since) }
    NewOptionsSection(Holder.Pages[24], SRes(@SOptionsSectionFileTypes));
    var AssociationSpecs := FileAssociations;
    var AssociatedBefore: TArray<Boolean> := nil;
    var AssociationList := TListView.Create(Dialog);
    AssociationList.Parent := Holder.Pages[24];
    AssociationList.ViewStyle := lvsReport;
    AssociationList.ShowCheckBoxes := True;
    AssociationList.Columns.Add(SRes(@SAssocColumnName), 140);
    AssociationList.Columns.Add(SRes(@SAssocColumnDescription), 320);
    AssociationList.Height := 200;
    for var Index := 0 to High(AssociationSpecs) do
    begin
      var Row := AssociationList.Items.Add(AssociationSpecs[Index].Extension);
      Row.SubItems.Add(AssociationSpecs[Index].TypeName);
      { on, though Windows may open it with another app (said under the list) }
      AssociatedBefore := AssociatedBefore + [TFileAssoc.State(AssociationSpecs[Index]) <> fasNone];
      Row.Checked := AssociatedBefore[Index];
    end;
    var CheckAll := procedure(AChecked: Boolean)
      begin
        for var I := 0 to AssociationList.Items.Count - 1 do
          AssociationList.Items[I].Checked := AChecked;
        AssociationList.Invalidate;
      end;
    var SelectAllButton := TButton.Create(Dialog);
    SelectAllButton.Parent := Holder.Pages[24];
    SelectAllButton.Caption := SRes(@SOptionsSelectAll);
    SelectAllButton.OnClick := ToolButtonHandler(procedure begin CheckAll(True); end);
    var DeselectAllButton := TButton.Create(Dialog);
    DeselectAllButton.Parent := Holder.Pages[24];
    DeselectAllButton.Caption := SRes(@SOptionsDeselectAll);
    DeselectAllButton.OnClick := ToolButtonHandler(procedure begin CheckAll(False); end);
    var OverriddenLabel := TLabel.Create(Dialog);
    OverriddenLabel.Parent := Holder.Pages[24];
    OverriddenLabel.Caption := OverriddenAssociations(AssociationSpecs);
    OverriddenLabel.Visible := OverriddenLabel.Caption <> '';
    { Delphi's Default Project directory: where File > New puts a project (empty: Documents\lumiStudio\Projects) }
    var ProjectsLabel := TLabel.Create(Dialog);
    ProjectsLabel.Parent := Holder.Pages[23];
    ProjectsLabel.Caption := SRes(@SOptionsProjectsFolder);
    var ProjectsBox: TButtonEdit := nil;
    ProjectsBox := NewBrowseEdit(Dialog, Holder.Pages[23], Shell.NewProjects.DefaultFolder, procedure
      begin
        var FolderDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
        try
          FolderDialog.Options := [fdoPickFolders];
          if FolderDialog.Execute(Dialog.Handle) then
            ProjectsBox.Text := FolderDialog.FileName;
        finally
          FolderDialog.Free;
        end;
      end);
    ProjectsLabel.FocusControl := ProjectsBox;
    { where projects without their own run folder work (Delphi has this only per project) }
    var WorkingLabel := TLabel.Create(Dialog);
    WorkingLabel.Parent := Holder.Pages[23];
    WorkingLabel.Caption := SRes(@SOptionsWorkingFolder);
    var WorkingBox: TButtonEdit := nil;
    WorkingBox := NewBrowseEdit(Dialog, Holder.Pages[23], Shell.Options.WorkingFolder, procedure
      begin
        var FolderDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
        try
          FolderDialog.Options := [fdoPickFolders];
          if FolderDialog.Execute(Dialog.Handle) then
            WorkingBox.Text := FolderDialog.FileName;
        finally
          FolderDialog.Free;
        end;
      end);
    WorkingLabel.FocusControl := WorkingBox;
    { Reopen Menu (Delphi's): the capacity, projects' and files'; the items File > Reopen lists, deleted here }
    NewOptionsSection(Holder.Pages[27], SRes(@SOptionsSectionCapacity));
    var RecentLabel := TLabel.Create(Dialog);
    RecentLabel.Parent := Holder.Pages[27];
    RecentLabel.Caption := SRes(@SOptionsRecentProjects);
    var RecentBox := TSpinEdit.Create(Dialog);
    RecentBox.Parent := Holder.Pages[27];
    RecentBox.Min := 1;
    RecentBox.Max := 30;
    RecentBox.Value := Shell.Options.RecentCount;
    RecentLabel.FocusControl := RecentBox;
    var RecentFilesLabel := TLabel.Create(Dialog);
    RecentFilesLabel.Parent := Holder.Pages[27];
    RecentFilesLabel.Caption := SRes(@SOptionsRecentFiles);
    var RecentFilesBox := TSpinEdit.Create(Dialog);
    RecentFilesBox.Parent := Holder.Pages[27];
    RecentFilesBox.Min := 1;
    RecentFilesBox.Max := 30;
    RecentFilesBox.Value := Shell.Options.RecentFileCount;
    RecentFilesLabel.FocusControl := RecentFilesBox;
    NewOptionsSection(Holder.Pages[27], SRes(@SOptionsSectionReopenItems));
    var ReopenTools := NewListTools(Holder.Pages[27]);
    var ReopenList := TListView.Create(Dialog);
    ReopenList.Parent := Holder.Pages[27];
    ReopenList.ViewStyle := lvsReport;
    ReopenList.Columns.Add(SRes(@SOptionsReopenColumnPath), 380);
    ReopenList.Columns.Add(SRes(@SOptionsReopenColumnKind), 90);
    ReopenList.Height := 160;
    { the lists as written (a folder not there now too); the kind column tells a project (or group) from a file }
    var ReadList := procedure(const AListFile: string; AKind: Integer)
      begin
        if not FileExists(AListFile) then
          Exit;
        for var Line in TFile.ReadAllLines(AListFile, TEncoding.UTF8) do
          if Trim(Line) <> '' then
          begin
            var Row := ReopenList.Items.Add(Trim(Line));
            Row.SubItems.Add(if AKind = 0 then SRes(@SOptionsReopenProject) else SRes(@SOptionsReopenFile));
          end;
      end;
    ReadList(Shell.RecentFile, 0);
    ReadList(Shell.RecentFilesFile, 1);
    var ReopenChanged := False;
    AddListTool(ReopenTools, 'trash', SRes(@SEnvDelete), procedure
      begin
        if ReopenList.DeleteAndSelectNext > 0 then
          ReopenChanged := True;
      end);
    AddListTool(ReopenTools, 'eraser', SRes(@SOptionsReopenDeleteMissing), procedure
      begin
        for var I := ReopenList.Items.Count - 1 downto 0 do
          if not DirectoryExists(ReopenList.Items[I].Caption) and not FileExists(ReopenList.Items[I].Caption) then
          begin
            ReopenList.Items.Delete(I);
            ReopenChanged := True;
          end;
      end);
    AddListTool(ReopenTools, 'close', SRes(@SOptionsReopenClear), procedure
      begin
        ReopenList.ClearItems;
        ReopenChanged := True;
      end);
    { Line Endings }
    var EndingLabel := TLabel.Create(Dialog);
    EndingLabel.Parent := Holder.Pages[14];
    EndingLabel.Caption := SRes(@SOptionsNewFileLineEnding);
    EndingLabel.SetBounds(16, 16, 300, 20);
    var EndingBox := TComboBox.Create(Dialog);
    EndingBox.Parent := Holder.Pages[14];
    EndingBox.Items.Add('CRLF');
    EndingBox.Items.Add('LF');
    EndingBox.ItemIndex := if Shell.Options.NewLineEnding = 'lf' then 1 else 0;
    EndingBox.SetBounds(16, 38, 160, 28);
    var UnifyBox := TCheckBox.Create(Dialog);
    UnifyBox.Parent := Holder.Pages[14];
    UnifyBox.Caption := SRes(@SOptionsUnifyLineEndings);
    UnifyBox.Checked := Shell.Options.UnifyLineEndings;
    UnifyBox.SetBounds(16, 80, 420, 24);
    { Source Options: a language chosen, its tab width and tab character (each one's kept while another is shown) }
    var LanguageWidths: TArray<Integer> := nil;
    var LanguageTabChars: TArray<Boolean> := nil;
    for var SourceLanguage in SourceLanguages do
    begin
      var Width: Integer;
      var UseTabs: Boolean;
      if not LanguageTabsOf(Shell.Options.LanguageTabs, SourceLanguage, Width, UseTabs) then
      begin
        Width := Shell.Options.TabWidth;
        UseTabs := not Shell.Options.EditorTabsToSpaces;
      end;
      LanguageWidths := LanguageWidths + [Width];
      LanguageTabChars := LanguageTabChars + [UseTabs];
    end;
    var InitialWidths := Copy(LanguageWidths);
    var InitialTabChars := Copy(LanguageTabChars);
    var LanguageLabel := TLabel.Create(Dialog);
    LanguageLabel.Parent := Holder.Pages[15];
    LanguageLabel.Caption := SRes(@SOptionsLanguage);
    var LanguageBox := TComboBox.Create(Dialog);
    LanguageBox.Parent := Holder.Pages[15];
    for var SourceLanguage in SourceLanguages do
      LanguageBox.Items.Add(SourceLanguage);
    var TabCharBox := TCheckBox.Create(Dialog);
    TabCharBox.Parent := Holder.Pages[15];
    TabCharBox.Caption := SRes(@SOptionsUseTabCharacter);
    var LanguageTabLabel := TLabel.Create(Dialog);
    LanguageTabLabel.Parent := Holder.Pages[15];
    LanguageTabLabel.Caption := SRes(@SOptionsTabWidth);
    var LanguageTabBox := TSpinEdit.Create(Dialog);
    LanguageTabBox.Parent := Holder.Pages[15];
    LanguageTabBox.Min := 1;
    LanguageTabBox.Max := 16;
    { Delphi's Source Options keeps these a language's own; here they are the editor's, for every language }
    NewOptionsSection(Holder.Pages[15], SRes(@SOptionsSectionAllLanguages));
    var SourceColumns := TOptionColumns.Create(Dialog);
    SourceColumns.Parent := Holder.Pages[15];
    var AutoIndentBox := SourceColumns.Add(SRes(@SOptionsAutoIndent), Shell.Options.EditorAutoIndent);
    var SmartTabsBox := SourceColumns.Add(SRes(@SOptionsSmartTabs), Shell.Options.EditorSmartTabs);
    var KeepBlanksBox := SourceColumns.Add(SRes(@SOptionsKeepTrailingBlanks), Shell.Options.EditorKeepTrailingBlanks);
    var ShowSpacesBox := SourceColumns.Add(SRes(@SOptionsShowSpaces), Shell.Options.EditorShowSpaces);
    var ActiveLineBox := SourceColumns.Add(SRes(@SOptionsActiveLine), Shell.Options.EditorActiveLine);
    var LanguageShown := 0;
    LanguageBox.ItemIndex := 0;
    LanguageTabBox.Value := LanguageWidths[0];
    TabCharBox.Checked := LanguageTabChars[0];
    { Search: the find dialog's own words }
    var SearchBoxes: TArray<TCheckBox> := nil;
    var SearchCaptions := [SRes(@STextEditorFindDialogChkCaseCaption), SRes(@STextEditorFindDialogChkWholeWordsCaption),
      SRes(@STextEditorFindDialogChkWrapCaption), SRes(@SOptionsHighlightMatches)];
    var SearchValues := [Shell.Options.SearchCase, Shell.Options.SearchWholeWords, Shell.Options.SearchWrap, Shell.Options.SearchHighlight];
    for var Index := 0 to High(SearchCaptions) do
    begin
      { Delphi's Editor section: the wrap and the matches shown }
      if Index = 2 then
        NewOptionsSection(Holder.Pages[16], SRes(@SOptionsEditor));
      var Box := TCheckBox.Create(Dialog);
      Box.Parent := Holder.Pages[16];
      Box.Caption := SearchCaptions[Index];
      Box.Checked := SearchValues[Index];
      Box.SetBounds(16, 16 + Index * 32, 400, 24);
      SearchBoxes := SearchBoxes + [Box];
    end;
    { Status Bar: the parts that can be left out, and the file's format said also when it is the usual one }
    var PartBoxes: TArray<TCheckBox> := nil;
    var PartCaptions := [SRes(@SStatusPartErrors), SRes(@SStatusPartPosition), SRes(@SStatusPartZoom)];
    for var Index := 0 to High(StatusPartNames) do
    begin
      var Box := TCheckBox.Create(Dialog);
      Box.Parent := Holder.Pages[17];
      Box.Caption := PartCaptions[Index];
      Box.Checked := Pos(',' + StatusPartNames[Index] + ',', ',' + Shell.Options.HiddenStatusParts + ',') = 0;
      Box.SetBounds(16, 16 + Index * 32, 400, 24);
      PartBoxes := PartBoxes + [Box];
    end;
    var FormatBox := TCheckBox.Create(Dialog);
    FormatBox.Parent := Holder.Pages[17];
    FormatBox.Caption := SRes(@SStatusPartFormat);
    FormatBox.Checked := Shell.Options.ShowFileFormat;
    FormatBox.SetBounds(16, 16 + Length(StatusPartNames) * 32, 400, 24);
    { Zen Mode }
    var ZenBoxes: TArray<TCheckBox> := nil;
    var ZenCaptions := [SRes(@SOptionsZenHideMenu), SRes(@SOptionsZenHideTools), SRes(@SOptionsZenHideStatus),
      SRes(@SOptionsZenMaximize)];
    var ZenValues := [Shell.Options.ZenHideMenu, Shell.Options.ZenHideTools, Shell.Options.ZenHideStatus, Shell.Options.ZenMaximize];
    for var Index := 0 to High(ZenCaptions) do
    begin
      var Box := TCheckBox.Create(Dialog);
      Box.Parent := Holder.Pages[18];
      Box.Caption := ZenCaptions[Index];
      Box.Checked := ZenValues[Index];
      Box.SetBounds(16, 16 + Index * 32, 400, 24);
      ZenBoxes := ZenBoxes + [Box];
    end;
    { IDE Insight: the kinds listed (their own words in the list), the ones chosen last first }
    var InsightKinds: TArray<string> := ['commands', 'files', 'settings', 'components', 'recent'];
    var InsightCaptions := [SRes(@SInsightCommand), SRes(@SInsightFile), SRes(@SInsightSetting), SRes(@SInsightComponent),
      SRes(@SWelcomeRecent)];
    var InsightBoxes: TArray<TCheckBox> := nil;
    for var Index := 0 to High(InsightKinds) do
    begin
      var Box := TCheckBox.Create(Dialog);
      Box.Parent := Holder.Pages[19];
      Box.Caption := InsightCaptions[Index];
      Box.Checked := Pos(',' + InsightKinds[Index] + ',', ',' + Shell.Options.HiddenInsight + ',') = 0;
      Box.SetBounds(16, 16 + Index * 32, 400, 24);
      InsightBoxes := InsightBoxes + [Box];
    end;
    var RecentFirstBox := TCheckBox.Create(Dialog);
    RecentFirstBox.Parent := Holder.Pages[19];
    RecentFirstBox.Caption := SRes(@SOptionsInsightRecentFirst);
    RecentFirstBox.Checked := Shell.Options.InsightRecentFirst;
    RecentFirstBox.SetBounds(16, 16 + Length(InsightKinds) * 32 + 12, 400, 24);
    { Event Log (Delphi's General, its Messages) }
    NewOptionsSection(Holder.Pages[20], SRes(@SOptionsSectionGeneral));
    var ClearOnRunBox := TCheckBox.Create(Dialog);
    ClearOnRunBox.Parent := Holder.Pages[20];
    ClearOnRunBox.Caption := SRes(@SOptionsEventClearOnRun);
    ClearOnRunBox.Checked := Shell.Options.EventClearOnRun;
    ClearOnRunBox.SetBounds(16, 16, 400, 24);
    var UnlimitedBox := TCheckBox.Create(Dialog);
    UnlimitedBox.Parent := Holder.Pages[20];
    UnlimitedBox.Caption := SRes(@SOptionsEventUnlimited);
    UnlimitedBox.Checked := Shell.Options.EventLength = 0;
    UnlimitedBox.SetBounds(16, 48, 400, 24);
    var EventLengthLabel := TLabel.Create(Dialog);
    EventLengthLabel.Parent := Holder.Pages[20];
    EventLengthLabel.Caption := SRes(@SOptionsEventLength);
    EventLengthLabel.SetBounds(16, 82, 200, 20);
    var EventLengthBox := TSpinEdit.Create(Dialog);
    EventLengthBox.Parent := Holder.Pages[20];
    EventLengthBox.Min := 10;
    EventLengthBox.Max := 100000;
    EventLengthBox.Value := if Shell.Options.EventLength > 0 then Shell.Options.EventLength else 1000;
    EventLengthBox.SetBounds(16, 104, 120, 28);
    var EventKinds: TArray<string> := ['breakpoints', 'process', 'thread', 'module', 'output'];
    var EventCaptions := [SRes(@SOptionsEventBreakpoints), SRes(@SOptionsEventProcess), SRes(@SOptionsEventThread),
      SRes(@SOptionsEventModule), SRes(@SOptionsEventOutput)];
    NewOptionsSection(Holder.Pages[20], SRes(@SOptionsSectionMessages));
    var EventBoxes: TArray<TCheckBox> := nil;
    for var Index := 0 to High(EventKinds) do
    begin
      var Box := TCheckBox.Create(Dialog);
      Box.Parent := Holder.Pages[20];
      Box.Caption := EventCaptions[Index];
      Box.Checked := Pos(',' + EventKinds[Index] + ',', ',' + Shell.Options.HiddenEvents + ',') = 0;
      Box.SetBounds(16, 148 + Index * 30, 400, 24);
      EventBoxes := EventBoxes + [Box];
    end;
    { Visualizers (Delphi's Registered Visualizers) }
    NewOptionsSection(Holder.Pages[21], SRes(@SOptionsSectionVisualizers));
    var VisualizerBox := TCheckBox.Create(Dialog);
    VisualizerBox.Parent := Holder.Pages[21];
    VisualizerBox.Caption := PlainCaption(SRes(@SStringsVisualizer)).Replace('...', '');
    VisualizerBox.Checked := Shell.Options.StringsVisualizer;
    VisualizerBox.SetBounds(16, 16, 400, 24);
    { Symbol Tables }
    var AllSymbolsBox := TCheckBox.Create(Dialog);
    AllSymbolsBox.Parent := Holder.Pages[22];
    AllSymbolsBox.Caption := SRes(@SOptionsLoadAllSymbols);
    AllSymbolsBox.Checked := Shell.Options.LoadAllSymbols;
    AllSymbolsBox.SetBounds(16, 16, 400, 24);
    var SymbolPathLabel := TLabel.Create(Dialog);
    SymbolPathLabel.Parent := Holder.Pages[22];
    SymbolPathLabel.Caption := SRes(@SOptionsSymbolPath);
    SymbolPathLabel.SetBounds(16, 52, 300, 20);
    var SymbolPathBox := TEdit.Create(Dialog);
    SymbolPathBox.Parent := Holder.Pages[22];
    SymbolPathBox.Text := Shell.Options.SymbolPath;
    SymbolPathBox.SetBounds(16, 74, 460, 28);
    LanguageBox.OnChange := ToolButtonHandler(procedure
      begin
        if (LanguageBox.ItemIndex < 0) or (LanguageBox.ItemIndex = LanguageShown) then
          Exit;
        LanguageWidths[LanguageShown] := Round(LanguageTabBox.Value);
        LanguageTabChars[LanguageShown] := TabCharBox.Checked;
        LanguageShown := LanguageBox.ItemIndex;
        LanguageTabBox.Value := LanguageWidths[LanguageShown];
        TabCharBox.Checked := LanguageTabChars[LanguageShown];
      end);
    { the language is the tree's node now: the box only keeps the choice }
    LanguageLabel.Visible := False;
    LanguageBox.Visible := False;
    Holder.OnShown := procedure(ANode: TTreeNode)
      begin
        if ANode.Hint <> '15' then
          Exit;
        LanguageBox.ItemIndex := ANode.Tag;
        LanguageBox.OnChange(LanguageBox);
      end;
    { every page's rows; the formatter's preview on the right of its page }
    { a page's height: under the title bar and the page's title, over the buttons }
    var PageHeight := Dialog.ClientHeight - 44 - HeadingRow.Height -
      (if Assigned(Dialog.TitleBar) then Round(Dialog.TitleBar.Height) else 0);
    for var Page in Holder.Pages do
      if Page = FormatPage then
      begin
        { the preview on top, as wide as the page; the settings under it in two columns (the rows on the left;
          the keywords, the profile and its buttons on the right) }
        { the rows on the left, the keywords on the right; the profile and its buttons in a row under both }
        var RightWide := 150;
        var Half := Wide - 16 - RightWide;
        var RightLeft := 16 + Half + 16;
        var RightSide: TArray<TControl> := [PreviewLabel, Formatter.Preview, Formatter.Keywords, ProfileLabel,
          Formatter.Profile, ImportButton, ExportButton];
        var LeftHeight := ArrangeRows(Page, 16, 0, Half, 0, RightSide);
        var Columns := Max(LeftHeight, Formatter.Keywords.PreferredHeight);
        var ProfileTop := PageHeight - 16 - 24;
        var Lower := ProfileTop - 12 - Columns;
        ArrangeRows(Page, 16, Lower, Half, 0, RightSide);
        PreviewLabel.SetBounds(16, 4, Wide, 20);
        Formatter.Preview.SetBounds(16, 26, Wide, Lower - 12 - 26);
        Formatter.Keywords.SetBounds(RightLeft, Lower, RightWide, Formatter.Keywords.PreferredHeight);
        var ButtonWidth := Max(ImportButton.PreferredWidth, ExportButton.PreferredWidth);
        ExportButton.SetBounds(16 + Wide - ButtonWidth, ProfileTop, ButtonWidth, 24);
        ImportButton.SetBounds(ExportButton.Left - 8 - ButtonWidth, ProfileTop, ButtonWidth, 24);
        ProfileLabel.SetBounds(16, ProfileTop + 2, 60, 20);
        Formatter.Profile.SetBounds(16 + 64, ProfileTop, ImportButton.Left - 16 - 16 - 64, 24);
      end
      else if Page = Holder.Pages[1] then
      begin
        LanguagesLabel.SetBounds(16, 4, Wide, 20);
        Language.SetBounds(16, 28, Min(Wide, 320), PageHeight - 16 - 28);
      end
      else
      begin
        { each page its own names' column (Delphi's: the box right after its name), a choice box not wider than
          its choices need }
        ArrangeRows(Page, 16, 4, Wide, PageHeight - 16, []);
        for var I := 0 to Page.ControlCount - 1 do
          if (Page.Controls[I] is TCustomComboBox) and (Page.Controls[I].Width > 280) then
            Page.Controls[I].Width := 280;
      end;
    Holder.Tree.OnNodeSelected := Holder.NodeSelected;
    { every node's page's words, for the search box }
    var AllNodes: TArray<TTreeNode> := nil;
    var Gather: TProc<TTreeNode> := nil;
    Gather := procedure(ANode: TTreeNode)
      begin
        AllNodes := AllNodes + [ANode];
        for var I := 0 to ANode.Children.Count - 1 do
          Gather(ANode.Children[I]);
      end;
    for var I := 0 to Holder.Tree.RootNodes.Count - 1 do
      Gather(TTreeNode(Holder.Tree.RootNodes[I]));
    for var Node in AllNodes do
    begin
      var Page := StrToIntDef(Node.Hint, -1);
      if (Page >= 0) and (Page <= High(Holder.Pages)) then
        OptionsTree.Words.AddOrSetValue(Node, PageWords(Holder.Pages[Page]));
    end;
    { Delphi's: the branch of the page shown open, the others closed (a search opens them all) }
    { Delphi's: the tree has the focus, the search box (in the title bar) shows its hint until clicked }
    Dialog.ActiveControl := OptionsTree;
    Search.OnChange := ToolButtonHandler(procedure
      begin
        OptionsTree.FilterText := Trim(Search.Text);
        OptionsTree.FullExpand;
      end);
    { the page asked for has its node chosen (and its branch open) }
    for var Node in AllNodes do
      if Node.Hint = IntToStr(APage) then
      begin
        Node.Expanded := True;
        var Above := Node.Parent;
        while Assigned(Above) do
        begin
          Above.Expanded := True;
          Above := Above.Parent;
        end;
        Holder.Tree.SelectNode(Node);
        Holder.TreeSelected(nil);
        Break;
      end;
    if Dialog.ShowModal <> mrOk then
      Exit;
    Shell.Options.NotifyExceptions := NotifyBox.Checked;
    Shell.Options.DebugChildren := ChildrenBox.Checked;
    Shell.Options.ShowBuildProgress := ProgressBox.Checked;
    Shell.Options.ShowCommandLine := CommandLineBox.Checked;
    Shell.Options.MinimizeOnRun := MinimizeBox.Checked;
    Shell.Options.LinuxDistribution := if LinuxBox.ItemIndex > 0 then LinuxBox.Items[LinuxBox.ItemIndex] else '';
    Shell.Options.InspectorInstances := InspectorBoxes[0].Checked;
    Shell.Options.InspectorSearch := InspectorBoxes[1].Checked;
    Shell.Options.InspectorStatusBar := InspectorBoxes[2].Checked;
    Shell.Options.InspectorGridLines := InspectorBoxes[3].Checked;
    Shell.Options.InspectorBold := InspectorBoxes[4].Checked;
    Shell.Options.InspectorGutter := InspectorBoxes[5].Checked;
    Shell.Options.InspectorHints := InspectorBoxes[6].Checked;
    Shell.Options.AutoRecover := RecoverBox.Checked;
    Shell.Options.NotifyReloads := NotifyReloadsBox.Checked;
    Shell.Options.OutsideRights := if OutsideBox.ItemIndex = 1 then OutsideAllow else OutsideAsk;
    Shell.Options.AssistantCommand := if Trim(AssistantBox.Text) <> '' then Trim(AssistantBox.Text)
      else DefaultAssistantCommand;
    Shell.Options.AutoRecoverMinutes := Round(MinutesBox.Value);
    Shell.Options.EditorTabsToSpaces := TabsToSpacesBox.Checked;
    Shell.Options.EditorSmartTabs := SmartTabsBox.Checked;
    Shell.Options.EditorPastEndOfLine := PastEndBox.Checked;
    Shell.Options.EditorActiveLine := ActiveLineBox.Checked;
    Shell.Options.EditorRightMargin := RightMarginBox.Checked;
    Shell.Options.EditorGroupUndo := GroupUndoBox.Checked;
    Shell.Options.EditorUndoAfterSave := UndoAfterSaveBox.Checked;
    Shell.Options.EditorBracePairs := BracePairsBox.Checked;
    Shell.Options.EditorAutoIndent := AutoIndentBox.Checked;
    Shell.Options.EditorKeepTrailingBlanks := KeepBlanksBox.Checked;
    Shell.Options.EditorShowSpaces := ShowSpacesBox.Checked;
    Shell.Options.EditorRightMarginColumn := Round(MarginBox.Value);
    Shell.Options.EditorWordWrap := ViewBoxes[0].Checked;
    { the large one just chosen is shown (View > Large Minimap does the same); closed later, it stays closed }
    Shell.Options.EditorMinimap := ViewBoxes[1].Checked or (ViewBoxes[2].Checked and not Shell.Options.EditorMinimapLarge);
    Shell.Options.EditorMinimapLarge := ViewBoxes[2].Checked;
    Shell.Options.EditorMinimapShade := MinimapShadeBox.Checked;
    Shell.Options.EditorMinimapMarks := MinimapMarksBox.Checked;
    Shell.Options.EditorStickyScroll := ViewBoxes[3].Checked;
    Shell.Options.EditorParameterNames := ViewBoxes[4].Checked;
    Shell.Options.EditorCodeLens := ViewBoxes[5].Checked;
    Shell.Options.WelcomeAtStart := WelcomeBox.Checked;
    Shell.Options.AutoCheckUpdates := UpdatesBox.Checked;
    Shell.Options.ProjectDesktop := ProjectDesktopBox.Checked;
    Shell.Options.ReopenLastProject := ReopenLastBox.Checked;
    Shell.Options.OpenMainForm := MainFormBox.Checked;
    Shell.Options.WelcomeCloseOnNew := WelcomeCloseBox.Checked;
    Shell.Options.StartupDesktop := if StartupBox.ItemIndex > 0 then StartupBox.Items[StartupBox.ItemIndex] else '';
    Shell.Options.DebugDesktop := if DebugBox.ItemIndex > 0 then DebugBox.Items[DebugBox.ItemIndex] else '';
    { the registry touched only when the box changed, never in a test run }
    if not Vcl.Base.Forms.Application.Unattended then
    begin
      var TurnedOn: TArray<TFileAssocSpec> := nil;
      for var Index := 0 to High(AssociationSpecs) do
      begin
        var Wanted := AssociationList.Items[Index].Checked;
        if Wanted = AssociatedBefore[Index] then
          Continue;
        { still opened here after it was turned off: registered for all users, not this one's to remove }
        if not TFileAssoc.Apply(AssociationSpecs[Index], Wanted) or
          (not Wanted and (TFileAssoc.State(AssociationSpecs[Index]) <> fasNone)) then
          Shell.Log(SRes(@SLogFileAssociationFailed))
        else if Wanted then
          TurnedOn := TurnedOn + [AssociationSpecs[Index]];
      end;
      var Overridden := OverriddenAssociations(TurnedOn);
      if Overridden <> '' then
        Vcl.Base.Dialogs.ShowMessageBox(Overridden);
    end;
    Shell.Options.RecentCount := Round(RecentBox.Value);
    Shell.Options.RecentFileCount := Round(RecentFilesBox.Value);
    { the Reopen lists as left (a test run leaves the user's alone) }
    if ReopenChanged and not Vcl.Base.Forms.Application.Unattended then
    begin
      var Projects: TArray<string> := nil;
      var Files: TArray<string> := nil;
      for var I := 0 to ReopenList.Items.Count - 1 do
        if ReopenList.Items[I].SubItems[0] = SRes(@SOptionsReopenProject) then
          Projects := Projects + [ReopenList.Items[I].Caption]
        else
          Files := Files + [ReopenList.Items[I].Caption];
      TAtomicFile.WriteAllText(Shell.RecentFile, string.Join(sLineBreak, Projects) + sLineBreak, True);
      TAtomicFile.WriteAllText(Shell.RecentFilesFile, string.Join(sLineBreak, Files) + sLineBreak, True);
    end;
    { the default one kept as none (it follows Documents) }
    Shell.Options.ProjectsFolder := Trim(ProjectsBox.Text);
    if SameText(ExcludeTrailingPathDelimiter(Shell.Options.ProjectsFolder),
      TPath.Combine(TPath.GetDocumentsPath, 'lumiStudio\Projects')) then
      Shell.Options.ProjectsFolder := '';
    Shell.Options.WorkingFolder := Trim(WorkingBox.Text);
    Shell.ApplyWorkingFolder;
    Shell.Options.NewLineEnding := if EndingBox.ItemIndex = 1 then 'lf' else 'crlf';
    Shell.Options.UnifyLineEndings := UnifyBox.Checked;
    { a language its own when it was set before or was changed now }
    LanguageWidths[LanguageShown] := Round(LanguageTabBox.Value);
    LanguageTabChars[LanguageShown] := TabCharBox.Checked;
    var LanguageList := '';
    for var Index := 0 to High(SourceLanguages) do
    begin
      var Width: Integer;
      var UseTabs: Boolean;
      if LanguageTabsOf(Shell.Options.LanguageTabs, SourceLanguages[Index], Width, UseTabs) or
        (LanguageWidths[Index] <> InitialWidths[Index]) or (LanguageTabChars[Index] <> InitialTabChars[Index]) then
        LanguageList := LanguageList + (if LanguageList <> '' then ';' else '') + SourceLanguages[Index] + '=' +
          IntToStr(LanguageWidths[Index]) + ',' + (if LanguageTabChars[Index] then 'tabs' else 'spaces');
    end;
    Shell.Options.LanguageTabs := LanguageList;
    var SearchChanged := (Shell.Options.SearchCase <> SearchBoxes[0].Checked) or (Shell.Options.SearchWholeWords <> SearchBoxes[1].Checked) or
      (Shell.Options.SearchWrap <> SearchBoxes[2].Checked) or (Shell.Options.SearchHighlight <> SearchBoxes[3].Checked);
    Shell.Options.SearchCase := SearchBoxes[0].Checked;
    Shell.Options.SearchWholeWords := SearchBoxes[1].Checked;
    Shell.Options.SearchWrap := SearchBoxes[2].Checked;
    Shell.Options.SearchHighlight := SearchBoxes[3].Checked;
    { the open editors' Find: only when the defaults changed (else what their dialogs chose stays) }
    if SearchChanged then
      for var Index := 0 to Shell.Tabs.PageCount - 1 do
        if (Shell.Tabs.Pages[Index].ControlCount > 0) and (Shell.Tabs.Pages[Index].Controls[0] is TCodeEditor) then
          ApplySearchOptions(TCodeEditor(Shell.Tabs.Pages[Index].Controls[0]));
    var HiddenParts := '';
    for var Index := 0 to High(StatusPartNames) do
      if not PartBoxes[Index].Checked then
        HiddenParts := HiddenParts + (if HiddenParts <> '' then ',' else '') + StatusPartNames[Index];
    Shell.Options.HiddenStatusParts := HiddenParts;
    Shell.Options.ShowFileFormat := FormatBox.Checked;
    ApplyStatusParts;
    Shell.Options.ZenHideMenu := ZenBoxes[0].Checked;
    Shell.Options.ZenHideTools := ZenBoxes[1].Checked;
    Shell.Options.ZenHideStatus := ZenBoxes[2].Checked;
    Shell.Options.ZenMaximize := ZenBoxes[3].Checked;
    var HiddenKinds := '';
    for var Index := 0 to High(InsightKinds) do
      if not InsightBoxes[Index].Checked then
        HiddenKinds := HiddenKinds + (if HiddenKinds <> '' then ',' else '') + InsightKinds[Index];
    Shell.Options.HiddenInsight := HiddenKinds;
    Shell.Options.InsightRecentFirst := RecentFirstBox.Checked;
    Shell.Options.EventClearOnRun := ClearOnRunBox.Checked;
    Shell.Options.EventLength := if UnlimitedBox.Checked then 0 else Round(EventLengthBox.Value);
    var HiddenEventKinds := '';
    for var Index := 0 to High(EventKinds) do
      if not EventBoxes[Index].Checked then
        HiddenEventKinds := HiddenEventKinds + (if HiddenEventKinds <> '' then ',' else '') + EventKinds[Index];
    Shell.Options.HiddenEvents := HiddenEventKinds;
    Shell.Options.StringsVisualizer := VisualizerBox.Checked;
    Shell.Options.LoadAllSymbols := AllSymbolsBox.Checked;
    Shell.Options.SymbolPath := Trim(SymbolPathBox.Text);
    var WantedKeymap := if KeymapChoice.ItemIndex > 0 then KeymapIds[KeymapChoice.ItemIndex] else '';
    if WantedKeymap <> Shell.Options.Keymap then
    begin
      Shell.Options.Keymap := WantedKeymap;
      ApplyKeymap(WantedKeymap);
    end;
    Shell.Options.CloseOnSuccess := CloseBox.Checked;
    var Overrides: TArray<string> := nil;
    for var I := 0 to OverridesList.Items.Count - 1 do
      Overrides := Overrides + [OverridesList.Items[I].Caption + '=' + OverridesList.Items[I].SubItems[0]];
    Shell.Options.EnvironmentOverrides := string.Join(#10, Overrides);
    Shell.Options.CompletionDelay := Round(DelayBox.Value);
    Shell.Options.AutoParameterHints := HintsBox.Checked;
    var IgnoredNames: TArray<string> := nil;
    for var I := 0 to IgnoredList.Items.Count - 1 do
      IgnoredNames := IgnoredNames + [IgnoredList.Items[I].Caption];
    Shell.Options.IgnoredExceptions := string.Join(';', IgnoredNames);
    Shell.Options.FormatIndent := Round(Formatter.Indent.Value);
    Shell.Options.FormatBlankLines := Round(Formatter.BlankLines.Value);
    Shell.Options.FormatCommaSpace := Formatter.CommaSpace.Checked;
    Shell.Options.FormatAssignSpace := Formatter.AssignSpace.Checked;
    Shell.Options.FormatKeywords := case Formatter.Keywords.ItemIndex of 1: 'lower'; 2: 'upper'; else '';
    Shell.Options.FormatOnSave := SaveFormatBox.Checked;
    if ThemeChoice.ItemIndex >= 0 then
      Shell.Options.Theme := ThemeNames[ThemeChoice.ItemIndex];
    Shell.Options.UIFont := if CustomFontBox.Checked then Trim(UIFontBox.SelectedFont) else '';
    Shell.Options.UIFontSize := if CustomFontBox.Checked then EnsureRange(Round(UISizeBox.SelectedSize), 0, 24) else 0;
    if Trim(FontBox.SelectedFont) <> '' then
      Shell.Options.EditorFont := Trim(FontBox.SelectedFont);
    { a size typed that is not one: the one before }
    if SizeBox.SelectedSize > 0 then
      Shell.Options.EditorFontSize := EnsureRange(Round(SizeBox.SelectedSize), 6, 48);
    Shell.Options.TabWidth := Round(TabBox.Value);
    Shell.Options.AutoCompletion := AutoBox.Checked;
    Shell.Options.FadeUnused := FadeBox.Checked;
    Shell.Options.Spelling := SpellBox.Checked;
    if Trim(SpellLanguagesBox.Text) <> '' then
      Shell.Options.SpellLanguages := Trim(SpellLanguagesBox.Text);
    Shell.Options.Inspections := InspectBox.Checked;
    var Disabled := '';
    for var KindIndex := 0 to High(InspectionKinds) do
      if not KindList.Items[KindIndex].Checked then
        Disabled := Disabled + ',' + InspectionKinds[KindIndex];
    Shell.Options.DisabledInspections := if Disabled <> '' then Disabled + ',' else '';
    Shell.Options.GridSize := Round(Grid.Value);
    Shell.Options.ShowGrid := ShowGrid.Checked;
    Shell.Options.ShowDesignNavigator := ShowNavigator.Checked;
    Shell.Options.SnapLines := Snap.Checked;
    Shell.Options.ShowNonVisual := NonVisualBox.Checked;
    Shell.Options.LinkMode := Max(LinksBox.ItemIndex, 0);
    if Shell.Options.DesignTabFirst <> DesignFirstBox.Checked then
    begin
      Shell.Options.DesignTabFirst := DesignFirstBox.Checked;
      Shell.ArrangeViewTabs;
    end;
    Shell.Options.DesignStyleSheet := Trim(DesignSheetBox.Text);
    for var Index := 0 to High(PluginBoxes) do
    begin
      var Value := '';
      if PluginBoxes[Index] is TCheckBox then
        Value := if TCheckBox(PluginBoxes[Index]).Checked then 'true' else 'false'
      else if PluginBoxes[Index] is TSpinEdit then
        Value := IntToStr(Round(TSpinEdit(PluginBoxes[Index]).Value))
      else
        Value := TEdit(PluginBoxes[Index]).Text;
      var Key := PluginKeys[Index].Split([#9]);
      SetPluginSetting(Key[0], Key[1], Value);
    end;
    SaveOptions;
    ApplyOptions;
    if (Language.SelectedIndex >= 0) and not SameText(Languages[Language.SelectedIndex].Code, CurrentLangCode) then
      Shell.SetLanguage(Languages[Language.SelectedIndex].Code);
  finally
    Dialog.Free;
  end;
end;

procedure TIdeSettings.ProjectOptionsDialog;
begin
  if Shell.FFolder = '' then
    Exit;
  ProjectOptionsDialogFor(Shell.FFolder, SRes(@SProjectOptionsFor, [ExtractFileName(ExcludeTrailingPathDelimiter(Shell.FFolder))]));
end;

procedure TIdeSettings.DefaultProjectOptionsDialog;
begin
  ProjectOptionsDialogFor(Shell.DefaultProjectFolder, '');
end;

procedure TIdeSettings.EnsureProjectDefaults;
begin
  ForceDirectories(Shell.DefaultProjectFolder);
  { the defaults as a new project gets them: Debug and Release with their own values (Delphi's Default Options
    shows them too), so what is changed here is what the next new project has }
  var DefaultsFile := ProjectFileFor(Shell.DefaultProjectFolder);
  if Shell.ProjectArea.ProjectConfigurations(Shell.DefaultProjectFolder) = nil then
  begin
    var Seeded := ParseJsonObject(Shell.ProjectArea.NewProjectSettings(''));
    try
      Seeded.Remove('main');
      WriteJsonFile(DefaultsFile, Seeded);
    finally
      Seeded.Free;
    end;
  end;
end;

procedure TIdeSettings.ProjectOptionsDialogFor(const AFolder, ACaption: string; APage: Integer);
begin
  { one window for the project's options, its build configurations and the new projects' defaults: switching
    the target shows the other folder's (ACaption: the window's own, from the target) }
  var Folder := AFolder;
  var Page := APage;
  while Folder <> '' do
  begin
    Folder := ProjectOptionsOnce(Folder, Page);
    Page := 0;
  end;
end;

function TIdeSettings.ProjectOptionsOnce(const AFolder: string; APage: Integer): string;
begin
  Result := '';
  { the defaults have no main file: a new project's is its own }
  var Defaults := SameText(ExcludeTrailingPathDelimiter(AFolder), ExcludeTrailingPathDelimiter(Shell.DefaultProjectFolder));
  if Defaults then
    EnsureProjectDefaults
  else
    Shell.ProjectArea.EnsureConfigurations(AFolder);
  var Caption := if Defaults then SRes(@SProjectDefaultOptions) else
    SRes(@SProjectOptionsFor, [ExtractFileName(ExcludeTrailingPathDelimiter(AFolder))]);
  var Dialog := Shell.ModalDialog(Caption, dsLarge);
  try
    { Delphi's Project Options: the pages in a tree on the left, a line between it and the page, a line above the
      buttons }
    var Holder := TOptionsPages.Create(Dialog);
    Shell.DialogButtons(Dialog);
    var Work := SideBody(Dialog, 180, Holder.Tree);
    { a page's number stays (project.optionsPage's page); the tree shows them in Delphi's order }
    var Titles := [SRes(@SProjectPageGeneral), SRes(@SProjectPageCompiler), SRes(@SProjectPageHints),
      SRes(@SProjectPageLinker), SRes(@SProjectPageRun), SRes(@SProjectPageBuildEvents), SRes(@SProjectPageApplication),
      SRes(@SProjectPageVersionInfo), SRes(@SProjectPageDebugger), SRes(@SProjectPageForms)];
    for var Shown in [0, 1, 2, 3, 5, 6, 9, 7, 8, 4] do
    begin
      { the defaults: no program, so no forms; running it (parameters, host) is one project's }
      if Defaults and ((Shown = 9) or (Shown = 8)) then
        Continue;
      var Node := TTreeNode(Holder.Tree.RootNodes.Add);
      Node.Text := Titles[Shown];
      Node.Hint := IntToStr(Shown);
    end;
    for var Index := 0 to High(Titles) do
    begin
      var Page := TPanel.Create(Dialog);
      Page.Parent := Work;
      Page.Align := alClient;
      Page.Visible := Index = 0;
      Holder.Pages := Holder.Pages + [Page];
    end;
    { the build configuration whose values the compiler, hints and linker pages show (Delphi's Target) }
    var State := TProjectOptionsState.Create(Dialog);
    var ConfigBar := TPanel.Create(Dialog);
    ConfigBar.Parent := Work;
    ConfigBar.Align := alTop;
    ConfigBar.Height := 54;
    var ConfigLine := TBevel.Create(Dialog);
    ConfigLine.Parent := ConfigBar;
    ConfigLine.Shape := bkBottomLine;
    ConfigLine.Align := alBottom;
    ConfigLine.Height := 2;

    { Delphi's pages: a name on the left, its box on the right, every box as wide and as high; the grids fill the
      page; the buttons with words all as wide as the widest caption }
    var Wide := Dialog.ClientWidth - Holder.Tree.Width - 2 - 32;
    var PageHeight := Dialog.ClientHeight - 44 - ConfigBar.Height;
    var LabelWidth := 150;
    var FieldLeft := 16 + LabelWidth + 8;
    var FieldWidth := Wide - LabelWidth - 8;
    var RowHeight := 28;
    var RowStep := 40;
    var RowTop := function(ARow: Integer): Integer
      begin
        Result := 12 + ARow * RowStep;
      end;
    var ButtonWidth := 96;
    var Probe := TButton.Create(nil);
    try
      Probe.Parent := Dialog;
      var ButtonCaptions: TArray<string> := [SRes(@SConfigManager), SRes(@SConfigNew), SRes(@SFilesRename),
        SRes(@SToolRemove), SRes(@SConfigMakeActive), SRes(@SMacroLibraryMoveUp), SRes(@SMacroLibraryMoveDown),
        SRes(@SDialogClose)];
      for var ButtonCaption in ButtonCaptions do
      begin
        Probe.Caption := ButtonCaption;
        ButtonWidth := Max(ButtonWidth, Probe.PreferredWidth);
      end;
    finally
      Probe.Free;
    end;
    var RowLabel := procedure(APage: TPanel; const ACaption: string; ARow: Integer)
      begin
        var Caption := TLabel.Create(Dialog);
        Caption.Parent := APage;
        Caption.WordWrap := True;
        Caption.Caption := ACaption;
        Caption.SetBounds(16, RowTop(ARow) + 4, LabelWidth, RowStep);
      end;
    var EditRow := function(APage: TPanel; const ACaption, AText: string; ARow: Integer; ABrowse: TNotifyEvent): TCustomEdit
      begin
        RowLabel(APage, ACaption, ARow);
        if Assigned(ABrowse) then
        begin
          { the browse button inside the box }
          var Browsing := TButtonEdit.Create(Dialog);
          Browsing.Parent := APage;
          Browsing.Text := AText;
          var Browse := Browsing.Buttons.Add('folder-open', bpRight);
          Browse.Hint := SRes(@SBrowseButton);
          Browse.AccessibleName := SRes(@SBrowseButton);
          Browse.AutomationId := 'Browse';
          Browse.OnClick := ABrowse;
          Result := Browsing;
        end
        else
        begin
          Result := TEdit.Create(Dialog);
          Result.Parent := APage;
          Result.Text := AText;
        end;
        Result.SetBounds(FieldLeft, RowTop(ARow), FieldWidth, RowHeight);
      end;
    var ComboRow := function(APage: TPanel; const ACaption: string; ARow: Integer; const AItems: TArray<string>): TComboBox
      begin
        RowLabel(APage, ACaption, ARow);
        Result := TComboBox.Create(Dialog);
        Result.Parent := APage;
        Result.SetBounds(FieldLeft, RowTop(ARow), FieldWidth, RowHeight);
        for var Item in AItems do
          Result.Items.Add(Item);
      end;
    { a box of several lines: its name above it, the box as wide as the page }
    var MemoRow := function(APage: TPanel; const ACaption, AText: string; ARow, ARows: Integer): TMemo
      begin
        var Caption := TLabel.Create(Dialog);
        Caption.Parent := APage;
        Caption.Caption := ACaption;
        Caption.SetBounds(16, RowTop(ARow), Wide, 20);

        Result := TMemo.Create(Dialog);
        Result.Parent := APage;
        Result.Text := AText;
        Result.SetBounds(16, RowTop(ARow) + 24, Wide, ARows * RowStep - (RowStep - RowHeight) - 24);
      end;
    { a page's grid (Delphi's Compiling, Hints and Warnings, Linking): its rows in groups, a name and its value }
    var GridOn := procedure(APage: TPanel; ARows: TManualInspectorSource; ANameWidth: Integer; ASearch: Boolean)
      begin
        var Grid := TObjectInspector.Create(Dialog);
        Grid.Parent := APage;
        Grid.ShowHeader := False;
        Grid.ShowSearch := ASearch;
        Grid.SetBounds(16, 12, Wide, PageHeight - 24);
        Grid.SplitterPos := ANameWidth;
        Grid.Source := ARows;
        State.Grids := State.Grids + [Grid];
      end;

    { the target: a configuration of this project (or of the defaults), and last the other one - the new projects'
      defaults, or the project again }
    var TargetLabel := TLabel.Create(Dialog);
    TargetLabel.Parent := ConfigBar;
    TargetLabel.Caption := SRes(@SProjectTarget);
    TargetLabel.SetBounds(16, 16, LabelWidth, 20);
    State.Configs := TComboBox.Create(Dialog);
    State.Configs.Parent := ConfigBar;
    State.Configs.SetBounds(FieldLeft, 12, FieldWidth - ButtonWidth - 8, RowHeight);
    var ProjectFolder := Shell.FFolder;
    var OtherTarget := if not Defaults then SRes(@SProjectTargetDefaults)
      else if ProjectFolder <> '' then ExtractFileName(ExcludeTrailingPathDelimiter(ProjectFolder)) else '';
    State.Names := [''] + Shell.ProjectArea.ProjectConfigurations(AFolder);
    if Length(State.Names) = 1 then
      State.Names := State.Names + ['Debug', 'Release'];
    for var Name in State.Names do
      State.Values := State.Values + [Shell.ProjectArea.ReadProjectDetails(AFolder, Name)];
    State.Initial := Copy(State.Values);
    for var Index := 0 to High(State.Values) do
      State.Synced := State.Synced + [State.Values[0]];
    var Details := State.Values[0];

    { General: the main file, the unit folders, the unit scopes }
    var Captions := [SRes(@SProjectMain), SRes(@SProjectPaths), SRes(@SProjectScopes)];
    var Values := [Shell.ProjectArea.ReadProjectSetting(AFolder, 'main'), Shell.ProjectArea.ReadProjectSetting(AFolder, 'paths'),
      Shell.ProjectArea.ReadProjectSetting(AFolder, 'unitScopes')];
    var Edits: TArray<TCustomEdit> := nil;
    for var Index := 0 to High(Captions) do
    begin
      { the defaults: no main file (a new project's is its own) - the row not shown }
      var Row := if Defaults then Index - 1 else Index;
      var Edit: TCustomEdit;
      if Row >= 0 then
        Edit := EditRow(Holder.Pages[0], Captions[Index], Values[Index], Row, nil)
      else
      begin
        Edit := TEdit.Create(Dialog);
        Edit.Parent := Holder.Pages[0];
        Edit.Text := Values[Index];
        Edit.Visible := False;
      end;
      Edits := Edits + [Edit];
    end;

    { Compiler (Delphi's Compiling): the defines, code generation, debugging, syntax, the run-time checks }
    var CompilerRows := TManualInspectorSource.Create;
    var Group := CompilerRows.AddCategory('general', SRes(@SProjectPageGeneral));
    State.Defines := CompilerRows.AddProperty(Group, PlainCaption(SRes(@SProjectDefines)), mpkString);
    Group := CompilerRows.AddCategory('codeGeneration', SRes(@SProjectGroupCodeGeneration));
    State.Level := CompilerRows.AddProperty(Group, PlainCaption(SRes(@SProjectOptimizationLevel)), mpkEnum);
    CompilerRows.SetEnumOptions(State.Level, ['0', '1', '2', '3', '4'], [SRes(@SProjectOptimizationOff), '1', '2', '3', '4']);
    Group := CompilerRows.AddCategory('debugging', SRes(@SProjectGroupDebugging));
    State.DebugInfo := CompilerRows.AddProperty(Group, PlainCaption(SRes(@SProjectDebugInfo)), mpkBoolean);
    State.Assertions := CompilerRows.AddProperty(Group, PlainCaption(SRes(@SProjectAssertions)), mpkBoolean);
    Group := CompilerRows.AddCategory('syntax', SRes(@SProjectGroupSyntax));
    State.Writable := CompilerRows.AddProperty(Group, PlainCaption(SRes(@SProjectWritableConstants)), mpkBoolean);
    Group := CompilerRows.AddCategory('runtime', SRes(@SProjectRuntimeChecks));
    State.RangeChecks := CompilerRows.AddProperty(Group, PlainCaption(SRes(@SProjectRangeChecks)), mpkBoolean);
    State.OverflowChecks := CompilerRows.AddProperty(Group, PlainCaption(SRes(@SProjectOverflowChecks)), mpkBoolean);
    State.IOChecks := CompilerRows.AddProperty(Group, PlainCaption(SRes(@SProjectIOChecks)), mpkBoolean);
    State.StackChecks := CompilerRows.AddProperty(Group, PlainCaption(SRes(@SProjectStackChecks)), mpkBoolean);

    { Hints and Warnings: shown or not, then the compiler's messages, each one's state }
    var HintRows := TManualInspectorSource.Create;
    Group := HintRows.AddCategory('output', SRes(@SProjectGroupOutput));
    State.ShowHints := HintRows.AddProperty(Group, PlainCaption(SRes(@SProjectShowHints)), mpkBoolean);
    State.ShowWarnings := HintRows.AddProperty(Group, PlainCaption(SRes(@SProjectShowWarnings)), mpkBoolean);
    Group := HintRows.AddCategory('messages', SRes(@SProjectMessages));
    var Catalog := TMessageCatalog.Create;
    try
      Catalog.Load;
      for var Index := 0 to High(Catalog.Ids) do
      begin
        var Row := HintRows.AddProperty(Group, Format('%d  %s: %s', [Catalog.Ids[Index], Catalog.Kinds[Index],
          Catalog.Texts[Index]]), mpkEnum);
        HintRows.SetEnumOptions(Row, ['0', '1', '2'], [SRes(@SProjectMessageDefault), SRes(@SProjectMessageOff),
          SRes(@SProjectMessageError)]);
        State.MessageIds := State.MessageIds + [Catalog.Ids[Index]];
        State.MessageItems := State.MessageItems + [Row];
      end;
    finally
      Catalog.Free;
    end;

    { Linking: the map file, the symbols, the stack, the image base, the application's type (Generate console
      application), the run-time packages, the unhandled exceptions }
    var LinkerRows := TManualInspectorSource.Create;
    Group := LinkerRows.AddCategory('linking', SRes(@SProjectPageLinker));
    State.MapFile := LinkerRows.AddProperty(Group, PlainCaption(SRes(@SProjectMapFile)), mpkBoolean);
    State.DebugMap := LinkerRows.AddProperty(Group, PlainCaption(SRes(@SProjectDebugMap)), mpkEnum);
    LinkerRows.SetEnumOptions(State.DebugMap, ['inside', 'file', 'none'], [SRes(@SProjectDebugMapInside),
      SRes(@SProjectDebugFile), SRes(@SProjectDebugMapNone)]);
    State.Compression := LinkerRows.AddProperty(Group, PlainCaption(SRes(@SProjectCompression)), mpkEnum);
    LinkerRows.SetEnumOptions(State.Compression, ['none', 'fast', 'normal', 'best'], [SRes(@SProjectCompressionNone),
      SRes(@SProjectCompressionFast), SRes(@SProjectCompressionNormal), SRes(@SProjectCompressionBest)]);
    State.Rtti := LinkerRows.AddProperty(Group, PlainCaption(SRes(@SProjectRtti)), mpkEnum);
    LinkerRows.SetEnumOptions(State.Rtti, ['used', 'none'], [SRes(@SProjectRttiUsed), SRes(@SProjectRttiNone)]);
    State.StackSize := LinkerRows.AddProperty(Group, PlainCaption(SRes(@SProjectStackSize)), mpkInteger);
    State.ImageBase := LinkerRows.AddProperty(Group, PlainCaption(SRes(@SProjectImageBase)), mpkString);
    State.AppType := LinkerRows.AddProperty(Group, PlainCaption(SRes(@SProjectAppType)), mpkEnum);
    LinkerRows.SetEnumOptions(State.AppType, ['source', 'console', 'gui'], [SRes(@SProjectAppTypeSource),
      SRes(@SProjectAppTypeConsole), 'GUI']);
    State.RuntimePackages := LinkerRows.AddProperty(Group, PlainCaption(SRes(@SProjectRuntimePackages)), mpkBoolean);
    State.ReportExceptions := LinkerRows.AddProperty(Group, PlainCaption(SRes(@SProjectReportExceptions)), mpkBoolean);

    { Run: the leak report (the project's own, the same in every configuration) }
    var RunRows := TManualInspectorSource.Create;
    Group := RunRows.AddCategory('run', SRes(@SProjectPageRun));
    var LeakRow := RunRows.AddProperty(Group, PlainCaption(SRes(@SProjectLeakReport)), mpkBoolean);
    SetRowChecked(LeakRow, Shell.LeakReportWanted(AFolder));

    { Build Events: the commands before and after the build (lumi build runs them, cmd in the project's folder) }
    var PreBuildBox := MemoRow(Holder.Pages[5], SRes(@SProjectPreBuild), '', 0, 4);
    var PostBuildBox := MemoRow(Holder.Pages[5], SRes(@SProjectPostBuild), '', 4, 4);
    var UseBox := function(ARow: Integer): TCheckBox
      begin
        Result := TCheckBox.Create(Dialog);
        Result.Parent := Holder.Pages[5];
        Result.Caption := SRes(@SProjectBuildEventUse);
        Result.SetBounds(FieldLeft, RowTop(ARow) - 2, FieldWidth, 24);
        Result.OnClick := State.UseClick;
      end;
    State.PreBuildUse := UseBox(0);
    State.PostBuildUse := UseBox(4);
    var Macros := TLabel.Create(Dialog);
    Macros.Parent := Holder.Pages[5];
    Macros.WordWrap := True;
    Macros.Caption := SRes(@SProjectBuildMacros) + ': $(OUTPUTPATH) $(OUTPUTDIR) $(OUTPUTNAME) $(OUTPUTFILENAME) ' +
      '$(OUTPUTEXT) $(PROJECTPATH) $(PROJECTDIR) $(PROJECTNAME) $(PROJECTFILENAME) $(PROJECTEXT) $(CONFIG) $(PLATFORM)';
    Macros.SetBounds(16, RowTop(8), Wide, 60);

    { Application: the title, the icon, the output folder, the manifest (Delphi's Application > Appearance and
      Manifest; Building > Output directory) - the project's own, the same in every configuration }
    var Application_ := Shell.ProjectArea.ReadProjectApplication(AFolder);
    var AppPage := TApplicationPage.Create(Dialog);
    AppPage.Window := Dialog.Handle;
    var TitleBox := EditRow(Holder.Pages[6], SRes(@SProjectTitle), Application_.Title, 0, nil);
    AppPage.Icon := EditRow(Holder.Pages[6], SRes(@SProjectIcon), Application_.Icon, 1, AppPage.BrowseIcon);
    var OutputBox := EditRow(Holder.Pages[6], SRes(@SProjectOutputDir), Application_.OutputDir, 2, nil);
    AppPage.ManifestKind := ComboRow(Holder.Pages[6], SRes(@SProjectManifest), 3, [SRes(@SProjectManifestAuto),
      SRes(@SProjectManifestNone), SRes(@SProjectManifestCustom)]);
    AppPage.ManifestFile := EditRow(Holder.Pages[6], SRes(@SProjectManifestFile), '', 4, nil);
    if SameText(Application_.Manifest, 'auto') then
      AppPage.ManifestKind.ItemIndex := 0
    else if SameText(Application_.Manifest, 'none') then
      AppPage.ManifestKind.ItemIndex := 1
    else
    begin
      AppPage.ManifestKind.ItemIndex := 2;
      AppPage.ManifestFile.Text := Application_.Manifest;
    end;
    AppPage.KindChange(nil);
    AppPage.ManifestKind.OnChange := AppPage.KindChange;
    var LevelBox := ComboRow(Holder.Pages[6], SRes(@SProjectExecutionLevel), 5, [SRes(@SProjectLevelInvoker),
      SRes(@SProjectLevelHighest), SRes(@SProjectLevelAdmin)]);
    var LevelNames: TArray<string> := ['asInvoker', 'highestAvailable', 'requireAdministrator'];
    LevelBox.ItemIndex := 0;
    for var Index := 0 to High(LevelNames) do
      if SameText(LevelNames[Index], Application_.ExecutionLevel) then
        LevelBox.ItemIndex := Index;

    { Version Info (Delphi's grid): the version, its language, the usual keys (others in .lumiproj are kept) }
    var VersionRows := TManualInspectorSource.Create;
    Group := VersionRows.AddCategory('module', SRes(@SProjectGroupModule));
    var VersionIncludedRow := VersionRows.AddProperty(Group, PlainCaption(SRes(@SProjectIncludeVersion)), mpkBoolean);
    SetRowChecked(VersionIncludedRow, Application_.VersionIncluded);
    { its four numbers, as Delphi's page }
    var NumberRows: TArray<TInspectorItem> := nil;
    var Numbers := Application_.Version.Split(['.']);
    for var NumberCaption in [SRes(@SProjectVersion), SRes(@SProjectVersionMinor), SRes(@SProjectVersionRelease), SRes(@SProjectVersionBuild)] do
    begin
      var Row := VersionRows.AddProperty(Group, NumberCaption, mpkInteger);
      var Number := if Length(NumberRows) <= High(Numbers) then StrToIntDef(Trim(Numbers[Length(NumberRows)]), 0) else 0;
      SetRowText(Row, IntToStr(Number));
      NumberRows := NumberRows + [Row];
    end;
    var AutoBuildRow := VersionRows.AddProperty(Group, SRes(@SProjectVersionAuto), mpkBoolean);
    SetRowChecked(AutoBuildRow, Application_.AutoIncrementBuild);
    var LanguageRow := VersionRows.AddProperty(Group, PlainCaption(SRes(@SProjectVersionLanguage)), mpkEnum);
    var Languages: TArray<Integer> := [1042, 1033, 1041, 2052, 1028, 1031, 1036, 3082];
    var LanguageListed := False;
    for var Language in Languages do
      if Language = Application_.Language then
        LanguageListed := True;
    if not LanguageListed then
      Languages := Languages + [Application_.Language];
    var LanguageValues: TArray<string> := nil;
    var LanguageLabels: TArray<string> := nil;
    for var Language in Languages do
    begin
      LanguageValues := LanguageValues + [IntToStr(Language)];
      LanguageLabels := LanguageLabels + [LanguageName(Language)];
    end;
    VersionRows.SetEnumOptions(LanguageRow, LanguageValues, LanguageLabels);
    SetRowText(LanguageRow, IntToStr(Application_.Language));
    Group := VersionRows.AddCategory('keys', SRes(@SProjectGroupKeys));
    var StringKeys: TArray<string> := ['CompanyName', 'FileDescription', 'ProductName', 'LegalCopyright'];
    var StringCaptions := [SRes(@SProjectCompany), SRes(@SProjectFileDescription), SRes(@SProjectProductName),
      SRes(@SProjectCopyright)];
    var StringRows: TArray<TInspectorItem> := nil;
    var OtherStrings: TArray<string> := nil;
    for var Pair in Application_.VersionStrings do
    begin
      var Known := False;
      for var Key in StringKeys do
        if SameText(Copy(Pair, 1, Pos('=', Pair) - 1), Key) then
          Known := True;
      if not Known then
        OtherStrings := OtherStrings + [Pair];
    end;
    for var Index := 0 to High(StringKeys) do
    begin
      var Row := VersionRows.AddProperty(Group, StringCaptions[Index], mpkString);
      for var Pair in Application_.VersionStrings do
        if SameText(Copy(Pair, 1, Pos('=', Pair) - 1), StringKeys[Index]) then
          SetRowText(Row, Copy(Pair, Pos('=', Pair) + 1, MaxInt));
      StringRows := StringRows + [Row];
    end;

    { Debugger: what Run starts - the command line, a host program (a library's), the working folder, environment
      variables (Delphi's Debugger page; Run > Parameters opens it) }
    var RunSettings := Shell.Runner.ReadRunSettings(AFolder);
    var ParametersBox := EditRow(Holder.Pages[8], SRes(@SPromptRunParameters), RunSettings.Parameters, 0, nil);
    AppPage.Host := EditRow(Holder.Pages[8], SRes(@SProjectHost), RunSettings.Host, 1, AppPage.BrowseHost);
    var RunFolderBox := EditRow(Holder.Pages[8], SRes(@SProjectRunFolder), RunSettings.Folder, 2, nil);
    var EnvironmentBox := MemoRow(Holder.Pages[8], SRes(@SProjectEnvironment), string.Join(sLineBreak,
      RunSettings.Environment), 3, 4);

    { Forms: the project's forms, the ones the main program creates first in its order (none for the default
      options: no program) }
    var FormsPage := TFormsPage.Create(Dialog);
    var MainProgram := if Defaults then '' else TPath.Combine(AFolder, Shell.ProjectArea.ReadProjectSetting(AFolder, 'main'));
    var CreatedBefore := '';
    FormsPage.MainForm := ComboRow(Holder.Pages[9], SRes(@SProjectMainForm), 0, nil);
    { the list under its name, from the page's left to its foot; the buttons beside it, under the box above }
    var FormsLabel := TLabel.Create(Dialog);
    FormsLabel.Parent := Holder.Pages[9];
    FormsLabel.Caption := SRes(@SProjectAutoCreateForms);
    FormsLabel.SetBounds(16, RowTop(1) + 4, Wide, 20);
    var ListTop := RowTop(1) + 28;
    FormsPage.Tools := NewListTools(Holder.Pages[9]);
    FormsPage.Tools.SetBounds(16, ListTop, Wide, 30);
    FormsPage.UpButton := AddListTool(FormsPage.Tools, 'arrow-up', SRes(@SMacroLibraryMoveUp), FormsPage.MoveUp);
    FormsPage.DownButton := AddListTool(FormsPage.Tools, 'arrow-down', SRes(@SMacroLibraryMoveDown), FormsPage.MoveDown);
    FormsPage.List := NewNameList(Dialog, Holder.Pages[9], SRes(@SColumnName), 480);
    FormsPage.List.ShowCheckBoxes := True;
    FormsPage.List.SetBounds(16, ListTop + 34, Wide, PageHeight - 12 - ListTop - 34);
    FormsLabel.FocusControl := FormsPage.List;
    FormsPage.List.OnSelect := FormsPage.Selected;
    if (MainProgram <> '') and FileExists(MainProgram) then
    begin
      var AllForms := Shell.ProjectArea.ProjectForms(AFolder);
      var CreatedForms := Shell.ProjectArea.AutoCreatedForms(Shell.UnitText(MainProgram));
      var CreatedNames := ',';
      for var Created in CreatedForms do
      begin
        CreatedBefore := CreatedBefore + (if CreatedBefore <> '' then ',' else '') + Created.FormClass;
        CreatedNames := CreatedNames + LowerCase(Created.FormClass) + ',';
        { the project's form of that class (its unit known), else the program's line as it is }
        var Known := Created;
        for var Form in AllForms do
          if SameText(Form.FormClass, Created.FormClass) then
            Known := Form;
        FormsPage.Forms := FormsPage.Forms + [Known];
        FormsPage.Created := FormsPage.Created + [True];
      end;
      for var Form in AllForms do
        if not CreatedNames.Contains(',' + LowerCase(Form.FormClass) + ',') then
        begin
          FormsPage.Forms := FormsPage.Forms + [Form];
          FormsPage.Created := FormsPage.Created + [False];
        end;
    end;
    FormsPage.Show(-1);
    FormsPage.FillMain;
    FormsPage.List.OnItemChecked := FormsPage.CheckClick;

    State.PreBuild := PreBuildBox;
    State.PostBuild := PostBuildBox;
    { the active configuration's values first (Delphi's); the defaults: every configuration's (Base) }
    var ActiveName := if Defaults then '' else Shell.ProjectArea.ActiveConfiguration(AFolder);
    State.Shown := 0;
    for var Index := 1 to High(State.Names) do
      if SameText(State.Names[Index], ActiveName) then
        State.Shown := Index;
    State.Fill(State.Values[State.Shown]);
    State.MarkOwn;
    { the grids made once their rows have values (a grid's rows are built when its source is set) }
    GridOn(Holder.Pages[1], CompilerRows, Wide div 2, False);
    GridOn(Holder.Pages[2], HintRows, Wide - 160, True);
    GridOn(Holder.Pages[3], LinkerRows, Wide div 2, False);
    GridOn(Holder.Pages[4], RunRows, Wide div 2, False);
    GridOn(Holder.Pages[7], VersionRows, Wide div 2, False);

    { the configurations themselves (Delphi's Configuration Manager, opened from the target's row): a new one (a
      copy of the one chosen), renamed, deleted, made the active one - kept until OK and done to .lumiproj with
      the rest }
    var Changes: TArray<TArray<string>> := nil;
    var ActiveNow := Shell.ProjectArea.ActiveConfiguration(AFolder);
    var Refilling := False;
    var RefillConfigs := procedure
      begin
        Refilling := True;
        try
          State.Configs.Items.Clear;
          for var Name in State.Names do
            State.Configs.Items.Add((if Name = '' then SRes(@SProjectConfigurationBase) else Name) +
              (if (Name <> '') and SameText(Name, ActiveNow) then ' (' + SRes(@SConfigActiveShort) + ')' else ''));
          if OtherTarget <> '' then
            State.Configs.Items.Add(OtherTarget);
          State.Configs.ItemIndex := State.Shown;
        finally
          Refilling := False;
        end;
      end;
    RefillConfigs();
    var ManagerButton := TButton.Create(Dialog);
    ManagerButton.Parent := ConfigBar;
    ManagerButton.Caption := SRes(@SConfigManager);
    ManagerButton.SetBounds(FieldLeft + FieldWidth - ButtonWidth, 12, ButtonWidth, RowHeight);
    { a name the target has not got, nothing a file name cannot have (lumi build --config=<name>) }
    var AskName := function(const ACaption, AStart: string): string
      begin
        var Name := AStart;
        if not InputQuery(DialogCaption(ACaption), SRes(@SConfigName), Name) then
          Exit('');
        Name := Trim(Name);
        Result := Name;
        if (Name = '') or (Name.IndexOfAny(['\', '/', ':', '*', '?', '"', '<', '>', '|']) >= 0) then
          Exit('');
        for var Known in State.Names do
          if SameText(Known, Name) then
            Exit('');
      end;
    ManagerButton.OnClick := ToolButtonHandler(procedure
      begin
        var Manager := Shell.ModalDialog(PlainCaption(SRes(@SConfigManager)), dsMedium);
        try
          var Bar := Shell.DialogBar(Manager);
          var Tools := NewListTools(Manager);
          Tools.SetBounds(16, 12, Manager.ClientWidth - 32, 30);
          var List := NewNameList(Manager, Manager, SRes(@SConfigName), Manager.ClientWidth - 60);
          List.SetBounds(16, 46, Manager.ClientWidth - 32, Manager.ClientHeight - Bar.Height - 58);
          { the configurations (not the project's own), the active one marked; AIndex chosen (State.Names') }
          var RefillList := procedure(AIndex: Integer)
            begin
              List.Items.Clear;
              for var Index := 1 to High(State.Names) do
                List.Items.Add(State.Names[Index] + (if SameText(State.Names[Index], ActiveNow) then
                  ' (' + SRes(@SConfigActiveShort) + ')' else ''));
              List.SelectedIndex := Min(AIndex, High(State.Names)) - 1;
            end;
          RefillList(State.Shown);
          var Picked := function: Integer
            begin
              Result := List.SelectedIndex + 1;
            end;
          AddListTool(Tools, 'add', SRes(@SConfigNew), procedure
            begin
              var Name := AskName(SRes(@SConfigNew), '');
              if Name = '' then
                Exit;
              var Source := Picked();
              State.Values[State.Shown] := State.Harvest;
              if (Source > 0) and (Source <> State.Shown) then
                State.Values[Source] := State.Inherited_(Source);
              State.Names := State.Names + [Name];
              State.Values := State.Values + [State.Values[Source]];
              State.Initial := State.Initial + [State.Values[Source]];
              State.Synced := State.Synced + [if Source = 0 then State.Values[0] else State.Synced[Source]];
              var Change: TArray<string> := ['new', Name, State.Names[Source]];
              Changes := Changes + [Change];
              State.Shown := High(State.Names);
              State.Fill(State.Values[State.Shown]);
              State.MarkOwn;
              RefillList(State.Shown);
            end);
          AddListTool(Tools, 'pen', SRes(@SFilesRename), procedure
            begin
              var Chosen := Picked();
              if Chosen < 1 then
                Exit;
              var Old := State.Names[Chosen];
              var Name := AskName(SRes(@SFilesRename), Old);
              if Name = '' then
                Exit;
              State.Names[Chosen] := Name;
              var Change: TArray<string> := ['rename', Old, Name];
              Changes := Changes + [Change];
              if SameText(ActiveNow, Old) then
                ActiveNow := Name;
              RefillList(Chosen);
            end);
          AddListTool(Tools, 'trash', SRes(@SToolRemove), procedure
            begin
              var Gone := Picked();
              if Gone < 1 then
                Exit;
              var Name := State.Names[Gone];
              if ShowMessageBox(SRes(@SConfigAskDelete, [Name]), mkConfirmation, [mbnYes, mbnNo]) <> IDYES then
                Exit;
              Delete(State.Names, Gone, 1);
              Delete(State.Values, Gone, 1);
              Delete(State.Initial, Gone, 1);
              Delete(State.Synced, Gone, 1);
              var Change: TArray<string> := ['delete', Name];
              Changes := Changes + [Change];
              { the active one deleted: the first left is (none left: the project's own keys) }
              if SameText(ActiveNow, Name) then
                ActiveNow := if Length(State.Names) > 1 then State.Names[1] else '';
              if State.Shown = Gone then
              begin
                State.Shown := 0;
                State.Fill(State.Values[0]);
                State.MarkOwn;
              end
              else if State.Shown > Gone then
                State.Shown := State.Shown - 1;
              RefillList(Gone);
            end);
          AddListTool(Tools, 'check', SRes(@SConfigMakeActive), procedure
            begin
              var Chosen := Picked();
              if Chosen < 1 then
                Exit;
              ActiveNow := State.Names[Chosen];
              var Change: TArray<string> := ['active', ActiveNow];
              Changes := Changes + [Change];
              RefillList(Chosen);
            end);
          var CloseButton := TButton.Create(Manager);
          CloseButton.Parent := Bar;
          CloseButton.Caption := SRes(@SDialogClose);
          CloseButton.ModalResult := mrOk;
          CloseButton.Cancel := True;
          CloseButton.SetBounds(Manager.ClientWidth - 96, 8, 84, 28);
          Manager.ActiveControl := List;
          Manager.ShowModal;
        finally
          Manager.Free;
        end;
        RefillConfigs();
      end);
    Holder.Tree.OnNodeSelected := Holder.NodeSelected;
    { the page shown has its node chosen in the tree (the first one too) }
    if (APage = 0) and (Holder.Tree.RootNodes.Count > 0) then
      Holder.Tree.SelectNode(TTreeNode(Holder.Tree.RootNodes[0]));
    if APage > 0 then
      for var Index := 0 to Holder.Tree.RootNodes.Count - 1 do
        if TTreeNode(Holder.Tree.RootNodes[Index]).Hint = IntToStr(APage) then
        begin
          Holder.Tree.SelectNode(TTreeNode(Holder.Tree.RootNodes[Index]));
          Holder.TreeSelected(nil);
        end;
    Dialog.ActiveControl := if Defaults then Edits[1] else Edits[0];
    { what was typed, written: on OK, and before the target is switched }
    var SaveAll := procedure
    begin
      { the configurations made, renamed and deleted, the active one: before their values are written }
      if Length(Changes) > 0 then
      begin
        var ProjectFile := ProjectFileFor(AFolder);
        var Root := ReadJsonFile(ProjectFile);
        try
          var Configs := Root.O['configurations'];
          for var Change in Changes do
            if Change[0] = 'new' then
            begin
              if (Change[2] <> '') and (Configs.Types[Change[2]] = jdtObject) then
                Configs.O[Change[1]] := Configs.O[Change[2]].Clone
              else
                Configs.O[Change[1]] := TJsonObject.Create;
            end
            else if Change[0] = 'rename' then
            begin
              if Configs.Types[Change[1]] = jdtObject then
              begin
                var Moved := Configs.O[Change[1]].Clone;
                Configs.Remove(Change[1]);
                Configs.O[Change[2]] := Moved;
              end;
            end
            else if (Change[0] = 'delete') and Configs.Contains(Change[1]) then
              Configs.Remove(Change[1]);
          if ActiveNow <> '' then
            Root.S['configuration'] := ActiveNow
          else if Root.Contains('configuration') then
            Root.Remove('configuration');
          if Configs.Count = 0 then
            Root.Remove('configurations');
          WriteJsonFile(ProjectFile, Root);
        finally
          Root.Free;
        end;
        Changes := nil;
      end;
      Shell.ProjectArea.WriteProjectSettings(AFolder, Edits[0].Text, Edits[1].Text, Edits[2].Text);
      Shell.WriteLeakReportWanted(AFolder, RowChecked(LeakRow));
      Application_.Title := TitleBox.Text;
      Application_.Icon := AppPage.Icon.Text;
      Application_.OutputDir := OutputBox.Text;
      Application_.Manifest := if AppPage.ManifestKind.ItemIndex = 1 then 'none'
        else if (AppPage.ManifestKind.ItemIndex = 2) and (Trim(AppPage.ManifestFile.Text) <> '') then AppPage.ManifestFile.Text
        else 'auto';
      Application_.ExecutionLevel := LevelNames[Max(0, LevelBox.ItemIndex)];
      Application_.VersionIncluded := RowChecked(VersionIncludedRow);
      Application_.AutoIncrementBuild := RowChecked(AutoBuildRow);
      { "1.0.1" stays so while it has no build number }
      var WithBuild := (Length(Application_.Version.Split(['.'])) > 3) or Application_.AutoIncrementBuild or
        (StrToIntDef(RowText(NumberRows[3]), 0) <> 0);
      var VersionText := '';
      var LastNumber := if WithBuild then 3 else 2;
      for var Index := 0 to LastNumber do
        { a version resource's numbers are 16 bits }
        VersionText := VersionText + (if Index > 0 then '.' else '') +
          IntToStr(EnsureRange(StrToIntDef(Trim(RowText(NumberRows[Index])), 0), 0, 65535));
      Application_.Version := VersionText;
      Application_.Language := StrToIntDef(RowText(LanguageRow), Application_.Language);
      Application_.VersionStrings := OtherStrings;
      for var Index := 0 to High(StringKeys) do
        Application_.VersionStrings := Application_.VersionStrings + [StringKeys[Index] + '=' + RowText(StringRows[Index])];
      Shell.ProjectArea.WriteProjectApplication(AFolder, Application_);
      RunSettings.Parameters := ParametersBox.Text;
      RunSettings.Host := AppPage.Host.Text;
      RunSettings.Folder := RunFolderBox.Text;
      RunSettings.Environment := nil;
      for var Line in EnvironmentBox.Text.Split([#13, #10], TStringSplitOptions.ExcludeEmpty) do
        if Pos('=', Trim(Line)) > 1 then
          RunSettings.Environment := RunSettings.Environment + [Trim(Line)];
      Shell.Runner.WriteRunSettings(AFolder, RunSettings);
      { the forms created at the start, written into the main program when they changed (its editor when open) }
      var ChosenForms := FormsPage.Chosen;
      var CreatedNow := '';
      for var Form in ChosenForms do
        CreatedNow := CreatedNow + (if CreatedNow <> '' then ',' else '') + Form.FormClass;
      if (MainProgram <> '') and FileExists(MainProgram) and (Length(FormsPage.Forms) > 0) and
        not SameText(CreatedNow, CreatedBefore) then
        Shell.SetUnitText(MainProgram, Shell.ProjectArea.WithAutoCreatedForms(Shell.UnitText(MainProgram), ChosenForms), False);
      State.Values[State.Shown] := State.Harvest;
      { each configuration with what it inherits from the project's values as typed (then only its own are
        written: WriteProjectDetails) }
      for var Index := 1 to High(State.Names) do
        State.Values[Index] := State.Inherited_(Index);
      Shell.ProjectArea.WriteProjectDetails(AFolder, State.Values[0]);
      { a configuration: written when the project has it or its values were changed }
      var Existing := Shell.ProjectArea.ProjectConfigurations(AFolder);
      for var Index := 1 to High(State.Names) do
      begin
        var Listed := False;
        for var Name in Existing do
          if SameText(Name, State.Names[Index]) then
            Listed := True;
        if Listed or not SameDetails(State.Values[Index], State.Initial[Index]) then
          Shell.ProjectArea.WriteProjectDetails(AFolder, State.Values[Index], State.Names[Index]);
      end;
    end;
    { the other target: what was typed here written, then the window shows that folder's }
    var NextFolder := '';
    State.Configs.OnChange := ToolButtonHandler(procedure
      begin
        if Refilling or (State.Configs.ItemIndex < 0) then
          Exit;
        if State.Configs.ItemIndex <= High(State.Names) then
        begin
          State.ShowConfig(State.Configs.ItemIndex);
          Exit;
        end;
        SaveAll();
        NextFolder := if Defaults then ProjectFolder else Shell.DefaultProjectFolder;
        Dialog.ModalResult := mrRetry;
      end);
    var Answer := Dialog.ShowModal;
    if Answer = mrOk then
      SaveAll()
    else if Answer = mrRetry then
      Result := NextFolder;
  finally
    Dialog.Free;
  end;
end;

procedure TIdeSettings.ApplyKeymap(const AKeymap: string);
begin
  if GDelphiShortcuts = nil then
    GDelphiShortcuts := TStringList.Create;
  { Delphi's first: what a keymap before this one changed }
  for var I := 0 to GDelphiShortcuts.Count - 1 do
  begin
    var Command := FindCommand(GDelphiShortcuts.Names[I]);
    if Assigned(Command) then
      Command.Shortcut := GDelphiShortcuts.ValueFromIndex[I];
  end;
  for var Keymap in Keymaps do
  begin
    if not SameText(Keymap.Id, AKeymap) then
      Continue;
    var Doc := autofree ParseJsonObject(TFile.ReadAllText(Keymap.FileName, TEncoding.UTF8));
    if (Doc = nil) or (Doc.Types['shortcuts'] <> jdtObject) then
      Continue;
    var Shortcuts := Doc.O['shortcuts'];
    for var I := 0 to Shortcuts.Count - 1 do
    begin
      var Id := Shortcuts.Names[I];
      var Command := FindCommand(Id);
      { a list or an object is no key: the command keeps its own }
      if (Command = nil) or (Shortcuts.Types[Id] in [jdtArray, jdtObject]) then
        Continue;
      { added as "id=" even without a key: assigning '' to Values would drop the entry }
      if GDelphiShortcuts.IndexOfName(Id) < 0 then
        GDelphiShortcuts.Add(Id + '=' + Command.Shortcut);
      Command.Shortcut := Shortcuts.S[Id];
    end;
  end;
  { the menus show the keys }
  Shell.BuildMenu;
end;

function TIdeSettings.PluginSetting(const ASection, AKey: string): string;
begin
  Result := '';
  var Doc := ParseJsonObject(if Shell.Options.PluginSettings <> '' then Shell.Options.PluginSettings else '{}');
  if Doc = nil then
    Exit;
  try
    if (Doc.Types[ASection] = jdtObject) and Doc.O[ASection].Contains(AKey) then
      Result := Doc.O[ASection].S[AKey];
  finally
    Doc.Free;
  end;
end;

procedure TIdeSettings.SetPluginSetting(const ASection, AKey, AValue: string);
begin
  var Doc := ParseJsonObject(if Shell.Options.PluginSettings <> '' then Shell.Options.PluginSettings else '{}');
  if Doc = nil then
    Doc := TJsonObject.Create;
  try
    Doc.O[ASection].S[AKey] := AValue;
    Shell.Options.PluginSettings := Doc.ToJSON(True);
  finally
    Doc.Free;
  end;
  SaveOptions;
end;

function TIdeSettings.OptionsPageTitles: TArray<string>;
begin
  Result := [SRes(@SOptionsDesigner), SRes(@SOptionsLanguage), SRes(@SOptionsEditor), SRes(@SOptionsTheme),
    SRes(@SOptionsFormatter), SRes(@SOptionsDebugger), SRes(@SOptionsCompiling), SRes(@SOptionsEnvironment),
    SRes(@SOptionsCodeInsight), SRes(@SOptionsInspector), SRes(@SOptionsAutoRecover), SRes(@SOptionsEditorDisplay),
    SRes(@SOptionsKeyMappings), SRes(@SOptionsIdeEnvironment), SRes(@SOptionsLineEndings), SRes(@SOptionsSourceOptions),
    SRes(@SOptionsSearch), SRes(@SOptionsStatusBar), SRes(@SOptionsZenMode), SRes(@SInsightTitle),
    SRes(@SOptionsEventLog), SRes(@SOptionsVisualizers), SRes(@SOptionsSymbolTables), SRes(@SOptionsDefaultFolders),
    SRes(@SOptionsFileAssociationPage), SRes(@SOptionsDesktopLayout), SRes(@SOptionsWelcomePage),
    SRes(@SOptionsReopenMenu), SRes(@SOutsideTitle)];
end;

function OverriddenAssociations(const ASpecs: TArray<TFileAssocSpec>): string;
begin
  Result := '';
  for var Spec in ASpecs do
    if TFileAssoc.State(Spec) = fasOverridden then
      Result := Result + (if Result <> '' then ', ' else '') + Spec.Extension;
  if Result <> '' then
    Result := Format(SRes(@SAssocOverridden), [Result]);
end;

function FileAssociations: TArray<TFileAssocSpec>;
begin
  { each type's own icon: lumiStudio.rc's ICON 101.. (tools\icons\make_file_type_icons.py), named by its resource
    id - a negative index ("lumiStudio.exe",-101) }
  Result := [TFileAssocSpec.Make(ProjectFileExtension, 'LumiStudio.Project.1', SRes(@SFileTypeProject), -101),
    TFileAssocSpec.Make('.lumigroup', 'LumiStudio.ProjectGroup.1', SRes(@SFileTypeGroup), -102),
    TFileAssocSpec.Make(ProgramFileExtension, 'LumiStudio.Program.1', SRes(@SFileTypeProgram), -103),
    TFileAssocSpec.Make('.fpk', 'LumiStudio.Package.1', SRes(@SFileTypePackage), -104),
    TFileAssocSpec.Make('.pas', 'LumiStudio.Unit.1', SRes(@SFileTypeUnit), -105),
    TFileAssocSpec.Make('.form', 'LumiStudio.Form.1', SRes(@SFileTypeForm), -106)];
end;

end.
