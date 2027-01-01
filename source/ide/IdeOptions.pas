unit IdeOptions;

{ Tools > Options: what the user sets for the IDE and how it is kept (options.json) - moved out of IdeShell }

interface

{$REGION 'uses'}
uses
  Insight.Format;
{$ENDREGION}

const
  { the AI assistant's command line as it comes, and what stands in it for the MCP configuration's file }
  DefaultAssistantCommand = 'claude --mcp-config "{mcp}"';
  McpPlaceholder = '{mcp}';

type
  { Tools | Options: what the user sets for the IDE (%LOCALAPPDATA%\Lumi\lumiStudio\options.json) }
  TIdeOptions = record
    GridSize: Integer;
    ShowGrid: Boolean;
    ShowDesignNavigator: Boolean;
    SnapLines: Boolean;
    { the Compiling window closes by itself when the build succeeded (Delphi's option) }
    CloseOnSuccess: Boolean;
    { the designer shows the non-visual components (Delphi's option) }
    ShowNonVisual: Boolean;
    { the designer and the inspector mark what has a word the glossary says not to write }
    TermMarks: Boolean;
    { the data links drawn between non-visual components (database, query, data source): 0 none, 1 always, 2 of the
      query or table selected }
    LinkMode: Integer;
    { the file pages' Design tab before Code (d7studio's order; Delphi's is Code first) }
    DesignTabFirst: Boolean;
    { the style sheet the designed forms are drawn with (under the project's app.css): a .css file, '' none }
    DesignStyleSheet: string;
    { the palette's sort (TIdePaletteSort) and what was used: its counts and the recent ones }
    PaletteSort: Integer;
    PaletteUsage, PaletteRecent, PaletteFavorites, PaletteHidden: string;
    { the keymap: '' Delphi's (the default), 'visualStudio' }
    Keymap: string;
    { the installed design packages (Component > Install Packages): their files, ';' between }
    Packages: string;
    { the tool bar's buttons left out: ids, "bar:<name>" for a whole bar (comma separated) }
    HiddenTools: string;
    { View > Toolbars > Show Captions: each button's title beside its icon }
    ToolCaptions: Boolean;
    { View > Desktops > Set Startup Desktop: the saved desktop the IDE starts with ('' the last session's) }
    StartupDesktop: string;
    { View > Desktops > Set Debug Desktop: the desktop Debug Layout puts back ('': the one named Debug) }
    DebugDesktop: string;
    { Tools > Options > Compiling and Running: the Compiling window (off: the build runs without it) }
    ShowBuildProgress: Boolean;
    { Tools > Options > Compiling and Running (Delphi's): the compiler's command line in the messages; the IDE
      minimized while the program it started runs }
    ShowCommandLine: Boolean;
    MinimizeOnRun: Boolean;
    { the WSL distribution programs for Linux are run and debugged in; '' WSL's default one }
    LinuxDistribution: string;
    { Tools > Options > Environment Variables (Delphi's user overrides): NAME=value lines, given to the programs
      run and debugged }
    EnvironmentOverrides: string;
    { Tools > Options > Code Insight: the completion's delay after a dot (ms), the parameter hint after ( and , }
    CompletionDelay: Integer;
    AutoParameterHints: Boolean;
    { Tools > Options > Object Inspector (Delphi's): the instance list, the status bar, the grid, the gutter, hints }
    InspectorInstances, InspectorStatusBar, InspectorGridLines, InspectorGutter, InspectorHints: Boolean;
    { Delphi's Show filter box, Bold non default values }
    InspectorSearch, InspectorBold: Boolean;
    { Tools > Options > Autorecover (Delphi's): unsaved edits kept every AutoRecoverMinutes, offered back after a
      start that followed no normal close }
    AutoRecover: Boolean;
    AutoRecoverMinutes: Integer;
    { a notice when open files changed outside were read again }
    NotifyReloads: Boolean;
    { what other programs may do without the user (IdeOutsideGuard): 'ask' or 'allow' }
    OutsideRights: string;
    { the agent View > AI Assistant runs in the IDE's panel: a command line, McpPlaceholder in it the MCP configuration's file
      (IdeAssistant); changed in the dialog only (IdeOutsideGuard) }
    AssistantCommand: string;
    { Tools > Options > Editor Display (Delphi's Editor > Display and Source Options): the Tab key's spaces, the smart
      tab, the cursor past a line's end, the right margin and its column, the current line's highlight }
    EditorTabsToSpaces, EditorSmartTabs, EditorPastEndOfLine, EditorRightMargin, EditorActiveLine: Boolean;
    EditorRightMarginColumn: Integer;
    { Tools > Options > Editor (Delphi's Editor page and Source Options): the auto indent, undo grouped and kept after
      a save, the brace pairs' highlight, the blanks at a line's end kept, the spaces and tabs shown }
    EditorAutoIndent, EditorGroupUndo, EditorUndoAfterSave, EditorBracePairs, EditorKeepTrailingBlanks: Boolean;
    EditorShowSpaces: Boolean;
    { View > Editor's toggles, kept (Tools > Options > Editor Display shows them too): the minimap, its large form,
      word wrap, sticky scroll, the parameter names' hints, the code lens }
    EditorMinimap, EditorMinimapLarge, EditorWordWrap, EditorStickyScroll, EditorParameterNames, EditorCodeLens: Boolean;
    { the part in view on the minimap a clear grey the text shows through, as in VS Code (on unless told otherwise) }
    EditorMinimapShade: Boolean;
    { the selection, what was found, errors and unsaved lines marked on the minimap }
    EditorMinimapMarks: Boolean;
    { Tools > Options > IDE Environment (Delphi's): the Welcome Page at startup, the Reopen menu's length }
    WelcomeAtStart: Boolean;
    { Delphi's Close Welcome screen when opening a new project: File > New's project closes the Welcome Page }
    WelcomeCloseOnNew: Boolean;
    { Delphi's Reopen last opened project when starting: the last session (its project, its files) opened again }
    ReopenLastProject: Boolean;
    { a project opened with no file of it: its main form is opened too }
    OpenMainForm: Boolean;
    { Help > Check for Updates by itself: at startup, at most once a day; when it last asked GitHub (yyyy-mm-dd hh:nn:ss) }
    AutoCheckUpdates: Boolean;
    LastUpdateCheck: string;
    { Delphi's Default Project directory: where File > New puts a project ('': Documents\lumiStudio\Projects); the
      company the last new project was made for (the New Project dialog's) }
    ProjectsFolder: string;
    { where a project without its own "runFolder" works (Tools > Options): its program, the file dialogs and relative
      paths at design time; relative to the project's folder, '' the IDE's usual places }
    WorkingFolder: string;
    NewProjectCompany: string;
    { Delphi's autosave of the project desktop: the views' layout kept with the project, put back when it opens }
    ProjectDesktop: Boolean;
    { Delphi's Reopen Menu capacity: the projects' and the files' }
    RecentCount, RecentFileCount: Integer;
    { Tools > Options > Line Endings (Delphi's): the files the IDE makes ('crlf', 'lf'); a file whose lines end in
      different ways made the same (its most common one) when it is opened }
    NewLineEnding: string;
    UnifyLineEndings: Boolean;
    { Tools > Options > Source Options (Delphi's Editor > Language > Source Options): a language's own tab width and
      tab character, "Pascal=2,spaces;CSS=4,tabs" (a language not listed: the editor's) }
    LanguageTabs: string;
    { Tools > Options > Search: what Search > Find starts with in an editor (its dialog changes them for that editor) }
    SearchCase, SearchWholeWords, SearchWrap, SearchHighlight: Boolean;
    { Tools > Options > Status Bar: the editor's status bar parts left out (their names, ',' around each: ',zoom,') }
    HiddenStatusParts: string;
    { the status bar tells a file's encoding and line ends also when they are the usual ones }
    ShowFileFormat: Boolean;
    { Tools > Options > Zen Mode (Delphi's): what View > Zen Mode hides besides the panels, the window maximized }
    ZenHideMenu, ZenHideTools, ZenHideStatus, ZenMaximize: Boolean;
    { Tools > Options > IDE Insight: the kinds left out (',files,'), the ones chosen last first, those last ('|') }
    HiddenInsight: string;
    InsightRecentFirst: Boolean;
    InsightRecent: string;
    { Tools > Options > Event Log (Delphi's Debugger > Event Log): cleared on run, its length (0 unlimited), the
      kinds left out (',thread,module,') }
    EventClearOnRun: Boolean;
    EventLength: Integer;
    HiddenEvents: string;
    { Tools > Options > Visualizers: the TStrings visualizer offered }
    StringsVisualizer: Boolean;
    { Tools > Options > Symbol Tables: the packages' line information read too, the folders their .dbg files are in }
    LoadAllSymbols: Boolean;
    SymbolPath: string;
    { the plugins' own settings (options.setting): a JSON object, a section each, its keys' values as text }
    PluginSettings: string;
    { File > Open Favorite: project folders, '|' between them }
    FavoriteProjects: string;
    { the code editor (Tools > Options > Editor): its font, the tab width, completion after a dot by itself }
    EditorFont: string;
    EditorFontSize, TabWidth: Integer;
    { the IDE's own font (its panels, menus' owner): empty and 0 for the default }
    UIFont: string;
    UIFontSize: Integer;
    { the dock: the bottom group under the side ones too (Delphi's Dock Bottom (Full Width)); the tabs' side of the left,
      right and bottom groups ('top', 'bottom', 'left', 'right'; empty for the top) }
    BottomFullWidth: Boolean;
    LeftTabs, RightTabs, BottomTabs: string;
    { the file explorer: the folders pinned beside the project's (';' between them), its Show switches, Follow the Editor }
    FilesPinned: string;
    { Install Packages' unchecked packages: listed, not loaded (';' between them) }
    DisabledPackages: string;
    FilesSourceOnly, FilesBuildOutput, FilesHidden, FilesFollow: Boolean;
    AutoCompletion: Boolean;
    { what nothing uses (the compiler's hints: local variables, private members, local routines, units of uses) drawn
      faded, not underlined }
    FadeUnused: Boolean;
    { Windows' spell checker on comments, strings, forms' texts and Markdown (blue wavy marks), in these languages
      (';' between their tags: en-US;de-DE) }
    Spelling: Boolean;
    SpellLanguages: string;
    { code that compiles but is likely wrong (Insight.Inspections): warnings as it is typed }
    Inspections: Boolean;
    { the inspections turned off, by kind: ',with,format,' }
    DisabledInspections: string;
    { Structural Search's saved patterns (IdeStructSearch's JSON): the ones marked inspections warn in the editor }
    StructPatterns: string;
    { the formatter (Insight.Format's options): its step, blank lines, spaces, reserved words' case ('', 'lower',
      'upper'); a Pascal file formatted when it is saved }
    FormatIndent, FormatBlankLines: Integer;
    FormatCommaSpace, FormatAssignSpace: Boolean;
    FormatKeywords: string;
    FormatOnSave: Boolean;
    { the debugger (Tools > Options > Debugger, Delphi's Language Exceptions): stop at a language exception; the
      exception classes it runs on past ('EAbort;EMine') }
    NotifyExceptions: Boolean;
    { Delphi's Debug spawned processes: the processes the program starts are debugged too (LUMIDBG_CHILDREN) }
    DebugChildren: Boolean;
    IgnoredExceptions: string;
    { the IDE's colours (Tools > Options > Theme, Delphi's Theme Manager): 'light', 'dark' (the platform's themes) or
      a user's theme by name (IdeThemes); LightTheme, DarkTheme: the last one used in each scheme }
    Theme, LightTheme, DarkTheme: string;
    { the IDE's language (Tools > Language, the caption bar's button): 'ko', 'en'; '' the system's }
    Language: string;
    { the main window's place when it closed: left, top, right, bottom of its normal place and 1 when it was
      maximized ('' the first time) }
    WindowPlace: string;
    class function Defaults: TIdeOptions; static;
    function FormatOptions: TFormatOptions;
    function ToJson: string;
    class function FromJson(const AJson: string): TIdeOptions; static;
    { AFile's WindowPlace, read before anything else is (the splash goes where the window will) ('' none) }
    class function LastWindowPlace(const AFile: string): string; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils, System.Math, System.Json, System.IOUtils, IdeToolPalette;
{$ENDREGION}

function TIdeOptions.FormatOptions: TFormatOptions;
begin
  Result := TFormatOptions.Default;
  Result.IndentSize := FormatIndent;
  Result.MaxBlankLines := FormatBlankLines;
  Result.SpaceAfterComma := FormatCommaSpace;
  Result.SpaceAroundAssign := FormatAssignSpace;
  Result.KeywordCase := if FormatKeywords = 'lower' then kcLower else if FormatKeywords = 'upper' then kcUpper else kcAsIs;
end;

class function TIdeOptions.Defaults: TIdeOptions;
begin
  { every field from nothing: a record result may hold what the caller's variable held }
  Result := Default(TIdeOptions);
  Result.GridSize := 4;
  Result.ShowGrid := True;
  Result.ShowDesignNavigator := True;
  Result.SnapLines := True;
  Result.ShowNonVisual := True;
  Result.TermMarks := True;
  Result.LinkMode := 1;
  Result.CloseOnSuccess := True;
  Result.EditorFont := 'Courier New';
  Result.EditorFontSize := 9;
  Result.UIFont := '';
  Result.UIFontSize := 0;
  Result.BottomFullWidth := False;
  Result.LeftTabs := '';
  Result.RightTabs := '';
  Result.BottomTabs := '';
  Result.FilesPinned := '';
  Result.DisabledPackages := '';
  Result.FilesSourceOnly := False;
  Result.FilesBuildOutput := False;
  Result.FilesHidden := False;
  Result.FilesFollow := False;
  Result.TabWidth := 2;
  Result.AutoCompletion := True;
  Result.ShowBuildProgress := True;
  Result.CompletionDelay := 300;
  Result.AutoParameterHints := True;
  Result.InspectorInstances := True;
  Result.InspectorSearch := True;
  Result.InspectorBold := True;
  Result.ReopenLastProject := True;
  Result.OpenMainForm := True;
  Result.EditorMinimapShade := True;
  Result.EditorMinimapMarks := True;
  Result.RecentFileCount := 15;
  Result.AutoRecover := True;
  Result.NotifyReloads := True;
  Result.OutsideRights := 'ask';
  Result.AssistantCommand := DefaultAssistantCommand;
  Result.EditorTabsToSpaces := True;
  Result.EditorRightMargin := True;
  Result.EditorRightMarginColumn := 80;
  Result.EditorActiveLine := True;
  Result.EditorAutoIndent := True;
  Result.EditorGroupUndo := True;
  Result.EditorUndoAfterSave := True;
  Result.EditorBracePairs := True;
  Result.EditorKeepTrailingBlanks := True;
  Result.WelcomeAtStart := True;
  Result.AutoCheckUpdates := True;
  Result.ProjectDesktop := True;
  Result.RecentCount := 10;
  Result.NewLineEnding := 'crlf';
  Result.SearchWrap := True;
  Result.ZenHideTools := True;
  Result.ZenHideStatus := True;
  Result.InsightRecentFirst := True;
  Result.EventClearOnRun := True;
  Result.StringsVisualizer := True;
  Result.LoadAllSymbols := True;
  Result.SearchHighlight := True;
  Result.AutoRecoverMinutes := 5;
  Result.InspectorGridLines := True;
  Result.InspectorGutter := True;
  Result.FadeUnused := True;
  Result.Spelling := True;
  Result.SpellLanguages := 'en-US';
  Result.Inspections := True;
  Result.DisabledInspections := '';
  Result.FormatIndent := 2;
  Result.FormatBlankLines := 1;
  Result.FormatCommaSpace := True;
  Result.FormatAssignSpace := True;
  Result.FormatKeywords := '';
  Result.FormatOnSave := False;
  Result.NotifyExceptions := True;
  Result.IgnoredExceptions := 'EAbort';
  Result.Theme := 'light';
  Result.LightTheme := 'light';
  Result.DarkTheme := 'dark';
end;

function TIdeOptions.ToJson: string;
begin
  var Doc := JsonObjectOf(['gridSize', GridSize, 'showGrid', ShowGrid, 'showDesignNavigator', ShowDesignNavigator,
    'snapLines', SnapLines, 'closeOnSuccess', CloseOnSuccess,
    'showNonVisual', ShowNonVisual, 'termMarks', TermMarks, 'linkMode', LinkMode, 'designTabFirst', DesignTabFirst, 'designStyleSheet', DesignStyleSheet, 'paletteSort', PaletteSort, 'paletteUsage', PaletteUsage, 'paletteRecent', PaletteRecent, 'paletteFavorites', PaletteFavorites, 'paletteHidden', PaletteHidden, 'keymap', Keymap, 'packages', Packages,
    'hiddenTools', HiddenTools, 'toolCaptions', ToolCaptions, 'editorFont', EditorFont, 'editorFontSize', EditorFontSize, 'uiFont', UIFont, 'uiFontSize', UIFontSize, 'bottomFullWidth', BottomFullWidth, 'leftTabs', LeftTabs, 'rightTabs', RightTabs, 'bottomTabs', BottomTabs, 'filesPinned', FilesPinned, 'disabledPackages', DisabledPackages, 'filesSourceOnly', FilesSourceOnly, 'filesBuildOutput', FilesBuildOutput, 'filesHidden', FilesHidden, 'filesFollow', FilesFollow, 'tabWidth', TabWidth,
    'autoCompletion', AutoCompletion, 'fadeUnused', FadeUnused, 'spelling', Spelling, 'spellLanguages', SpellLanguages, 'inspections', Inspections, 'disabledInspections', DisabledInspections, 'structPatterns', StructPatterns, 'formatIndent', FormatIndent, 'formatBlankLines', FormatBlankLines, 'formatCommaSpace', FormatCommaSpace, 'formatAssignSpace', FormatAssignSpace, 'formatKeywords', FormatKeywords, 'formatOnSave', FormatOnSave, 'notifyExceptions', NotifyExceptions, 'debugChildren', DebugChildren, 'ignoredExceptions', IgnoredExceptions, 'theme', Theme, 'lightTheme', LightTheme, 'darkTheme', DarkTheme, 'language', Language, 'windowPlace', WindowPlace, 'startupDesktop', StartupDesktop, 'debugDesktop', DebugDesktop,
    'favoriteProjects', FavoriteProjects, 'showBuildProgress', ShowBuildProgress, 'showCommandLine', ShowCommandLine,
    'minimizeOnRun', MinimizeOnRun, 'linuxDistribution', LinuxDistribution, 'environmentOverrides',
    EnvironmentOverrides, 'completionDelay', CompletionDelay, 'autoParameterHints', AutoParameterHints,
    'inspectorInstances', InspectorInstances, 'inspectorStatusBar', InspectorStatusBar, 'inspectorGridLines',
    InspectorGridLines, 'inspectorGutter', InspectorGutter, 'inspectorHints', InspectorHints, 'inspectorSearch', InspectorSearch, 'inspectorBold', InspectorBold, 'autoRecover', AutoRecover, 'notifyReloads', NotifyReloads, 'outsideRights', OutsideRights,
    'assistantCommand', AssistantCommand,
    'autoRecoverMinutes', AutoRecoverMinutes, 'editorTabsToSpaces', EditorTabsToSpaces, 'editorSmartTabs', EditorSmartTabs,
    'editorPastEndOfLine', EditorPastEndOfLine, 'editorRightMargin', EditorRightMargin, 'editorRightMarginColumn',
    EditorRightMarginColumn, 'editorActiveLine', EditorActiveLine, 'editorAutoIndent', EditorAutoIndent, 'editorGroupUndo', EditorGroupUndo,
    'editorUndoAfterSave', EditorUndoAfterSave, 'editorBracePairs', EditorBracePairs, 'editorKeepTrailingBlanks',
    EditorKeepTrailingBlanks, 'editorShowSpaces', EditorShowSpaces, 'editorMinimap', EditorMinimap, 'editorMinimapLarge',
    EditorMinimapLarge, 'editorMinimapShade', EditorMinimapShade, 'editorMinimapMarks', EditorMinimapMarks, 'editorWordWrap', EditorWordWrap, 'editorStickyScroll', EditorStickyScroll, 'editorParameterNames',
    EditorParameterNames, 'editorCodeLens', EditorCodeLens, 'welcomeAtStart', WelcomeAtStart, 'autoCheckUpdates', AutoCheckUpdates, 'lastUpdateCheck', LastUpdateCheck, 'projectsFolder', ProjectsFolder, 'workingFolder', WorkingFolder, 'newProjectCompany', NewProjectCompany, 'projectDesktop', ProjectDesktop, 'recentCount',
    RecentCount, 'recentFileCount', RecentFileCount, 'welcomeCloseOnNew', WelcomeCloseOnNew, 'reopenLastProject', ReopenLastProject, 'openMainForm', OpenMainForm, 'newLineEnding', NewLineEnding, 'unifyLineEndings', UnifyLineEndings, 'languageTabs', LanguageTabs,
    'searchCase', SearchCase, 'searchWholeWords', SearchWholeWords, 'searchWrap', SearchWrap, 'searchHighlight',
    SearchHighlight, 'hiddenStatusParts', HiddenStatusParts, 'showFileFormat', ShowFileFormat, 'zenHideMenu', ZenHideMenu, 'zenHideTools', ZenHideTools,
    'zenHideStatus', ZenHideStatus, 'zenMaximize', ZenMaximize, 'hiddenInsight', HiddenInsight, 'insightRecentFirst',
    InsightRecentFirst, 'insightRecent', InsightRecent, 'eventClearOnRun', EventClearOnRun, 'eventLength', EventLength,
    'hiddenEvents', HiddenEvents, 'stringsVisualizer', StringsVisualizer, 'loadAllSymbols', LoadAllSymbols, 'symbolPath',
    SymbolPath, 'pluginSettings', PluginSettings]);
  try
    Result := Doc.ToJSON(False);
  finally
    Doc.Free;
  end;
end;

class function TIdeOptions.LastWindowPlace(const AFile: string): string;
begin
  Result := '';
  if not FileExists(AFile) then
    Exit;
  var Doc := ParseJsonObject(TFile.ReadAllText(AFile, TEncoding.UTF8));
  if Doc = nil then
    Exit;
  try
    if Doc.Types['windowPlace'] = jdtString then
      Result := Doc.S['windowPlace'];
  finally
    Doc.Free;
  end;
end;

{ a theme's name as the options keep it: light and dark in small letters, a user's as it is, none: ADefault }
function ThemeNameOf(const AText, ADefault: string): string;
begin
  Result := Trim(AText);
  if Result = '' then
    Result := ADefault
  else if SameText(Result, 'light') or SameText(Result, 'dark') then
    Result := LowerCase(Result);
end;

class function TIdeOptions.FromJson(const AJson: string): TIdeOptions;
begin
  Result := TIdeOptions.Defaults;
  var Doc := ParseJsonObject(AJson);
  if Doc = nil then
    Exit;
  try
    if Doc.Contains('gridSize') then
      Result.GridSize := EnsureRange(Doc.I['gridSize'], 2, 32);
    if Doc.Contains('showGrid') then
      Result.ShowGrid := Doc.B['showGrid'];
    if Doc.Contains('showDesignNavigator') then
      Result.ShowDesignNavigator := Doc.B['showDesignNavigator'];
    if Doc.Contains('snapLines') then
      Result.SnapLines := Doc.B['snapLines'];
    if Doc.Contains('closeOnSuccess') then
      Result.CloseOnSuccess := Doc.B['closeOnSuccess'];
    if Doc.Contains('showNonVisual') then
      Result.ShowNonVisual := Doc.B['showNonVisual'];
    if Doc.Contains('termMarks') then
      Result.TermMarks := Doc.B['termMarks'];
    if Doc.Contains('linkMode') then
      Result.LinkMode := EnsureRange(Doc.I['linkMode'], 0, 2);
    if Doc.Contains('designTabFirst') then
      Result.DesignTabFirst := Doc.B['designTabFirst'];
    if Doc.Contains('designStyleSheet') then
      Result.DesignStyleSheet := Doc.S['designStyleSheet'];
    if Doc.Contains('paletteSort') then
      Result.PaletteSort := EnsureRange(Doc.I['paletteSort'], 0, Ord(High(TIdePaletteSort)));
    if Doc.Contains('paletteUsage') then
      Result.PaletteUsage := Doc.S['paletteUsage'];
    if Doc.Contains('paletteRecent') then
      Result.PaletteRecent := Doc.S['paletteRecent'];
    if Doc.Contains('startupDesktop') then
      Result.StartupDesktop := Doc.S['startupDesktop'];
    if Doc.Contains('debugDesktop') then
      Result.DebugDesktop := Doc.S['debugDesktop'];
    if Doc.Contains('favoriteProjects') then
      Result.FavoriteProjects := Doc.S['favoriteProjects'];
      Result.PaletteFavorites := Doc.S['paletteFavorites'];
      Result.PaletteHidden := Doc.S['paletteHidden'];
      Result.Keymap := Doc.S['keymap'];
      Result.Packages := Doc.S['packages'];
    if Doc.Contains('hiddenTools') then
      Result.HiddenTools := Doc.S['hiddenTools'];
    if Doc.Contains('toolCaptions') then
      Result.ToolCaptions := Doc.B['toolCaptions'];
    if Doc.Contains('editorFont') and (Doc.S['editorFont'] <> '') then
      Result.EditorFont := Doc.S['editorFont'];
    if Doc.Contains('editorFontSize') then
      Result.EditorFontSize := EnsureRange(Doc.I['editorFontSize'], 6, 48);
    if Doc.Contains('uiFont') then
      Result.UIFont := Doc.S['uiFont'];
    if Doc.Contains('uiFontSize') then
      Result.UIFontSize := EnsureRange(Doc.I['uiFontSize'], 0, 24);
    if Doc.Contains('bottomFullWidth') then
      Result.BottomFullWidth := Doc.B['bottomFullWidth'];
    if Doc.Contains('leftTabs') then
      Result.LeftTabs := Doc.S['leftTabs'];
    if Doc.Contains('rightTabs') then
      Result.RightTabs := Doc.S['rightTabs'];
    if Doc.Contains('bottomTabs') then
      Result.BottomTabs := Doc.S['bottomTabs'];
    if Doc.Contains('filesPinned') then
      Result.FilesPinned := Doc.S['filesPinned'];
    if Doc.Contains('disabledPackages') then
      Result.DisabledPackages := Doc.S['disabledPackages'];
    if Doc.Contains('filesSourceOnly') then
      Result.FilesSourceOnly := Doc.B['filesSourceOnly'];
    if Doc.Contains('filesBuildOutput') then
      Result.FilesBuildOutput := Doc.B['filesBuildOutput'];
    if Doc.Contains('filesHidden') then
      Result.FilesHidden := Doc.B['filesHidden'];
    if Doc.Contains('filesFollow') then
      Result.FilesFollow := Doc.B['filesFollow'];
    if Doc.Contains('tabWidth') then
      Result.TabWidth := EnsureRange(Doc.I['tabWidth'], 1, 16);
    if Doc.Contains('autoCompletion') then
      Result.AutoCompletion := Doc.B['autoCompletion'];
    if Doc.Contains('showBuildProgress') then
      Result.ShowBuildProgress := Doc.B['showBuildProgress'];
    if Doc.Contains('showCommandLine') then
      Result.ShowCommandLine := Doc.B['showCommandLine'];
    if Doc.Contains('minimizeOnRun') then
      Result.MinimizeOnRun := Doc.B['minimizeOnRun'];
    if Doc.Contains('linuxDistribution') then
      Result.LinuxDistribution := Doc.S['linuxDistribution'];
    if Doc.Contains('environmentOverrides') then
      Result.EnvironmentOverrides := Doc.S['environmentOverrides'];
    if Doc.Contains('completionDelay') then
      Result.CompletionDelay := EnsureRange(Doc.I['completionDelay'], 0, 5000);
    if Doc.Contains('autoParameterHints') then
      Result.AutoParameterHints := Doc.B['autoParameterHints'];
    if Doc.Contains('inspectorInstances') then
      Result.InspectorInstances := Doc.B['inspectorInstances'];
    if Doc.Contains('autoRecover') then
      Result.AutoRecover := Doc.B['autoRecover'];
    if Doc.Contains('notifyReloads') then
      Result.NotifyReloads := Doc.B['notifyReloads'];
    if SameText(Doc.S['outsideRights'], 'allow') then
      Result.OutsideRights := 'allow';
    if Doc.S['assistantCommand'] <> '' then
      Result.AssistantCommand := Doc.S['assistantCommand'];
    if Doc.Contains('editorTabsToSpaces') then
      Result.EditorTabsToSpaces := Doc.B['editorTabsToSpaces'];
    if Doc.Contains('editorSmartTabs') then
      Result.EditorSmartTabs := Doc.B['editorSmartTabs'];
    if Doc.Contains('editorPastEndOfLine') then
      Result.EditorPastEndOfLine := Doc.B['editorPastEndOfLine'];
    if Doc.Contains('editorRightMargin') then
      Result.EditorRightMargin := Doc.B['editorRightMargin'];
    if Doc.Contains('editorRightMarginColumn') then
      Result.EditorRightMarginColumn := EnsureRange(Doc.I['editorRightMarginColumn'], 20, 400);
    if Doc.Contains('editorActiveLine') then
      Result.EditorActiveLine := Doc.B['editorActiveLine'];
    if Doc.Contains('editorAutoIndent') then
      Result.EditorAutoIndent := Doc.B['editorAutoIndent'];
    if Doc.Contains('editorGroupUndo') then
      Result.EditorGroupUndo := Doc.B['editorGroupUndo'];
    if Doc.Contains('editorUndoAfterSave') then
      Result.EditorUndoAfterSave := Doc.B['editorUndoAfterSave'];
    if Doc.Contains('editorBracePairs') then
      Result.EditorBracePairs := Doc.B['editorBracePairs'];
    if Doc.Contains('editorKeepTrailingBlanks') then
      Result.EditorKeepTrailingBlanks := Doc.B['editorKeepTrailingBlanks'];
    Result.EditorShowSpaces := Doc.Contains('editorShowSpaces') and Doc.B['editorShowSpaces'];
    Result.EditorMinimap := Doc.Contains('editorMinimap') and Doc.B['editorMinimap'];
    Result.EditorMinimapLarge := Doc.Contains('editorMinimapLarge') and Doc.B['editorMinimapLarge'];
    if Doc.Contains('editorMinimapShade') then
      Result.EditorMinimapShade := Doc.B['editorMinimapShade'];
    if Doc.Contains('editorMinimapMarks') then
      Result.EditorMinimapMarks := Doc.B['editorMinimapMarks'];
    Result.EditorWordWrap := Doc.Contains('editorWordWrap') and Doc.B['editorWordWrap'];
    Result.EditorStickyScroll := Doc.Contains('editorStickyScroll') and Doc.B['editorStickyScroll'];
    Result.EditorParameterNames := Doc.Contains('editorParameterNames') and Doc.B['editorParameterNames'];
    Result.EditorCodeLens := Doc.Contains('editorCodeLens') and Doc.B['editorCodeLens'];
    if Doc.Contains('welcomeAtStart') then
      Result.WelcomeAtStart := Doc.B['welcomeAtStart'];
    if Doc.Contains('autoCheckUpdates') then
      Result.AutoCheckUpdates := Doc.B['autoCheckUpdates'];
    if Doc.Contains('lastUpdateCheck') then
      Result.LastUpdateCheck := Doc.S['lastUpdateCheck'];
    if Doc.Contains('projectsFolder') then
      Result.ProjectsFolder := Doc.S['projectsFolder'];
    if Doc.Contains('workingFolder') then
      Result.WorkingFolder := Doc.S['workingFolder'];
    if Doc.Contains('newProjectCompany') then
      Result.NewProjectCompany := Doc.S['newProjectCompany'];
    if Doc.Contains('projectDesktop') then
      Result.ProjectDesktop := Doc.B['projectDesktop'];
    if Doc.Contains('recentCount') then
      Result.RecentCount := EnsureRange(Doc.I['recentCount'], 1, 30);
    if Doc.Contains('recentFileCount') then
      Result.RecentFileCount := EnsureRange(Doc.I['recentFileCount'], 1, 30);
    if Doc.Contains('welcomeCloseOnNew') then
      Result.WelcomeCloseOnNew := Doc.B['welcomeCloseOnNew'];
    if Doc.Contains('reopenLastProject') then
      Result.ReopenLastProject := Doc.B['reopenLastProject'];
    if Doc.Contains('openMainForm') then
      Result.OpenMainForm := Doc.B['openMainForm'];
    if Doc.Contains('newLineEnding') then
      Result.NewLineEnding := if SameText(Doc.S['newLineEnding'], 'lf') then 'lf' else 'crlf';
    if Doc.Contains('unifyLineEndings') then
      Result.UnifyLineEndings := Doc.B['unifyLineEndings'];
    if Doc.Contains('languageTabs') then
      Result.LanguageTabs := Doc.S['languageTabs'];
    if Doc.Contains('searchCase') then
      Result.SearchCase := Doc.B['searchCase'];
    if Doc.Contains('searchWholeWords') then
      Result.SearchWholeWords := Doc.B['searchWholeWords'];
    if Doc.Contains('searchWrap') then
      Result.SearchWrap := Doc.B['searchWrap'];
    if Doc.Contains('searchHighlight') then
      Result.SearchHighlight := Doc.B['searchHighlight'];
    if Doc.Contains('hiddenStatusParts') then
      Result.HiddenStatusParts := Doc.S['hiddenStatusParts'];
    if Doc.Contains('showFileFormat') then
      Result.ShowFileFormat := Doc.B['showFileFormat'];
    if Doc.Contains('zenHideMenu') then
      Result.ZenHideMenu := Doc.B['zenHideMenu'];
    if Doc.Contains('zenHideTools') then
      Result.ZenHideTools := Doc.B['zenHideTools'];
    if Doc.Contains('zenHideStatus') then
      Result.ZenHideStatus := Doc.B['zenHideStatus'];
    if Doc.Contains('zenMaximize') then
      Result.ZenMaximize := Doc.B['zenMaximize'];
    if Doc.Contains('hiddenInsight') then
      Result.HiddenInsight := Doc.S['hiddenInsight'];
    if Doc.Contains('insightRecentFirst') then
      Result.InsightRecentFirst := Doc.B['insightRecentFirst'];
    if Doc.Contains('insightRecent') then
      Result.InsightRecent := Doc.S['insightRecent'];
    if Doc.Contains('eventClearOnRun') then
      Result.EventClearOnRun := Doc.B['eventClearOnRun'];
    if Doc.Contains('eventLength') then
      Result.EventLength := EnsureRange(Doc.I['eventLength'], 0, 100000);
    if Doc.Contains('hiddenEvents') then
      Result.HiddenEvents := Doc.S['hiddenEvents'];
    if Doc.Contains('stringsVisualizer') then
      Result.StringsVisualizer := Doc.B['stringsVisualizer'];
    if Doc.Contains('loadAllSymbols') then
      Result.LoadAllSymbols := Doc.B['loadAllSymbols'];
    if Doc.Contains('symbolPath') then
      Result.SymbolPath := Doc.S['symbolPath'];
    if Doc.Contains('pluginSettings') then
      Result.PluginSettings := Doc.S['pluginSettings'];
    if Doc.Contains('autoRecoverMinutes') then
      Result.AutoRecoverMinutes := EnsureRange(Doc.I['autoRecoverMinutes'], 1, 120);
    if Doc.Contains('inspectorStatusBar') then
      Result.InspectorStatusBar := Doc.B['inspectorStatusBar'];
    if Doc.Contains('inspectorGridLines') then
      Result.InspectorGridLines := Doc.B['inspectorGridLines'];
    if Doc.Contains('inspectorGutter') then
      Result.InspectorGutter := Doc.B['inspectorGutter'];
    if Doc.Contains('inspectorHints') then
      Result.InspectorHints := Doc.B['inspectorHints'];
    if Doc.Contains('inspectorSearch') then
      Result.InspectorSearch := Doc.B['inspectorSearch'];
    if Doc.Contains('inspectorBold') then
      Result.InspectorBold := Doc.B['inspectorBold'];
    if Doc.Contains('fadeUnused') then
      Result.FadeUnused := Doc.B['fadeUnused'];
    if Doc.Contains('spelling') then
      Result.Spelling := Doc.B['spelling'];
    if Doc.Contains('spellLanguages') then
      Result.SpellLanguages := Doc.S['spellLanguages'];
    if Doc.Contains('inspections') then
      Result.Inspections := Doc.B['inspections'];
    if Doc.Contains('disabledInspections') then
      Result.DisabledInspections := Doc.S['disabledInspections'];
    if Doc.Contains('structPatterns') then
      Result.StructPatterns := Doc.S['structPatterns'];
    if Doc.Contains('formatIndent') then
      Result.FormatIndent := EnsureRange(Doc.I['formatIndent'], 1, 8);
    if Doc.Contains('formatBlankLines') then
      Result.FormatBlankLines := EnsureRange(Doc.I['formatBlankLines'], 0, 9);
    if Doc.Contains('formatCommaSpace') then
      Result.FormatCommaSpace := Doc.B['formatCommaSpace'];
    if Doc.Contains('formatAssignSpace') then
      Result.FormatAssignSpace := Doc.B['formatAssignSpace'];
    if Doc.Contains('formatKeywords') then
      Result.FormatKeywords := Doc.S['formatKeywords'];
    if Doc.Contains('formatOnSave') then
      Result.FormatOnSave := Doc.B['formatOnSave'];
    if Doc.Contains('notifyExceptions') then
      Result.NotifyExceptions := Doc.B['notifyExceptions'];
    if Doc.Contains('debugChildren') then
      Result.DebugChildren := Doc.B['debugChildren'];
    if Doc.Contains('ignoredExceptions') then
      Result.IgnoredExceptions := Doc.S['ignoredExceptions'];
    if Doc.Contains('windowPlace') then
      Result.WindowPlace := Doc.S['windowPlace'];
    if Doc.Contains('theme') then
      Result.Theme := ThemeNameOf(Doc.S['theme'], 'light');
    if Doc.Contains('lightTheme') then
      Result.LightTheme := ThemeNameOf(Doc.S['lightTheme'], 'light');
    if Doc.Contains('darkTheme') then
      Result.DarkTheme := ThemeNameOf(Doc.S['darkTheme'], 'dark');
    if Doc.Contains('language') then
      Result.Language := LowerCase(Trim(Doc.S['language']));
  finally
    Doc.Free;
  end;
end;

end.
