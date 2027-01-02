unit IdeShell;

{ lumiStudio's shell: the main window (TIdeShell) and what it is made of - moved out of lumiStudio.fpr,
  which keeps the start and the self-check }

interface

{$REGION 'uses'}
uses
  Vcl.Buttons, System.SysUtils, System.Classes, System.UITypes, System.RegularExpressions, Winapi.Windows, Winapi.Messages,
  Win32.Storage.FileSystem, Win32.UI.WindowsAndMessaging, Win32.Graphics.Gdi, Vcl.WinForms, Vcl.WinControls, Vcl.Base.Graphics,
  Vcl.Base.Forms, Vcl.Base.StdCtrls, Vcl.Base.ExtCtrls, Vcl.Designer, Vcl.Timers, System.Json, Vcl.TreeView, Vcl.Memo, Vcl.ImgList, Vcl.ListBox, Vcl.Direct2D, Vcl.ListView,
  Vcl.PageControl, Vcl.Dock.Panel, Vcl.Dock.Host, Vcl.Dock.Splitter, Vcl.Splitter, Vcl.Panel, Vcl.ComboBox, Vcl.Edit, Vcl.ButtonEdit, Vcl.Labels, Insight.Outline, Vcl.Tabs,
  Vcl.Inspector, Vcl.Inspector.Editors, Vcl.Inspector.Types, Vcl.Bar, Vcl.Terminal, Vcl.TextEditor.CodeEditor,
  Vcl.TextEditor.SharedEditors, Vcl.TextEditor.StickyScroll, Vcl.TextEditor.Minimap, Vcl.TextEditor.Types, Vcl.TextEditor.Utils, Vcl.StatusBar, Vcl.ImageBox,
  LumiPe, LumiAbi, Vcl.RadioGroup, Vcl.ActionTargets, Vcl.CheckControls, Insight.Docs, Insight.XmlDoc, Insight.Diagram, Vcl.Mermaid, IdeModelViewer,
  IdeFormSearch, IdeStructSearch, IdeSpell, IdeDiagTools, IdeHeapSnapshots, IdeToolPalette, IdeSplash, IdeFormPositioner, IdeMenus, IdeDelphiSettings, IdeTypes, IdeOptions,
  IdeCommands, IdeDebugger, IdeProgramLog, IdeElevation, IdeTests, IdeNewProject, IdeLanguageEditor, IdeManual,
  IdeGit, IdeFileSync, IdeReviewView, IdeOutsideGuard, IdeDesktops, IdeMessages, IdeAssistant, IdeHelp, IdeRefactor, IdeCodeInsight, IdeXmlDoc,
  IdeDiagnostics, IdeSettings, IdeProject, IdeRun, IdeFormDesigner, IdeStartPage, IdeServiceRoutes, IdeMacros, IdePackageEditor, LumiPackageText, IdeComponentWizards, IdeMinimapPreview,
  IdeModuleApi, IdeProjectApi, IdeDebugApi, IdeAreaApi, IdeAgentApi, IdeUiApi, IdeInsightApi, IdeExtensionApi, IdeDesignApi, IdeThemeEditor, IdeStatusLine,
  IdeRepository, IdeNewDialog, IdePhrases, IdeMarkdown, Insight.Lexer;
{$ENDREGION}

function MenuTemplateToJson(AItems: TMenuItems): string;
procedure AppendMenuTemplate(AItems: TMenuItems; const AJson: string);

{ a debugger value shown as a string list (the TStrings Visualizer offered) }
function IsStringListValue(const AText: string): Boolean;

type

  TOutputKind = (okInfo, okWarning, okError);

  { what a row of the output knows besides its text: where it came from (a file, a line, a column, a code) and what
    a double click does (a command), so a message is information and not only a line }
  TOutputEntry = class
  public
    FileName: string;
    Line, Column: Integer;
    Code: string;
    { the command a double click runs when the row has no file ('' none) }
    Command: string;
    { 0: a message of its own; 1 and more: what belongs to the message above it (a leak's stack), shown indented }
    Level: Integer;
  end;

  TOutputList = class(TListView)
  protected
    procedure MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
  public
    function MessageText: string;
    procedure CopyRows(AAll: Boolean);
  end;

  { the dialogs' sizes, four and no other (Small: as high as what it holds) }
  TDialogSize = (
    dsSmall,
    dsMedium,
    dsLarge,
    dsView
  );

  { View > New Edit Window: a window of its own on an open file's text, freed when it is closed }
  TEditWindow = class(Vcl.WinForms.TWinForm)
  public
    View: TCodeEditor;
    { the tab whose file it shows }
    Page: TPageTabSheet;
    procedure WindowClose(ASender: TObject; var AAction: TCloseAction);
    { the IDE's keys that mean the same here: the file saved, the windows, a build, a run; Close closes the window }
    procedure WindowShortCut(var AMsg: TWMKey; var AHandled: Boolean);
  end;

  { the inspector's event column for a designed form: the handler's name from the form file's
    event table (the designed form has no code to point at), typing a name makes that handler }
  { StyleClass: the classes the project's style sheet (app.css) has, to pick from or type }
  TStyleClassEditor = class(TInspectorEditor)
  public
    function GetEditKind: TInspectorEditKind; override;
    procedure GetValues(AList: TStrings); override;
  end;

  { Style: its CSS declarations edited one a line (the ... button), kept as "a: b; c: d" }
  TStyleTextEditor = class(TInspectorEditor)
  public
    function GetAttributes: TInspectorEditorAttributes; override;
    function Edit: Boolean; override;
  end;

  TDesignEventEditor = class(TMethodInspectorEditor)
  public
    function GetValueText: string; override;
    function SetValueText(const AText: string): Boolean; override;
    function GetEditKind: TInspectorEditKind; override;
    { Delphi's event dropdown: the form's methods whose parameters are the event's }
    procedure GetValues(AList: TStrings); override;
  end;

  { TImage's editor: Load Picture... (its first verb, a double click too) }
  TImageEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { Menu Designer is the shared verb for double-click and the designer context menu. }
  TMenuEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  TDesignCollectionEditor = class(TCollectionInspectorEditor)
  public
    function Edit: Boolean; override;
  end;

  TMenuBarItemsEditor = class(TCollectionInspectorEditor)
  public
    function Edit: Boolean; override;
  end;

  { TActionList's editor: Action List Editor... (its first verb, a double click too) - the list's actions on the
    left (new ones Action1, Action2 ... owned by the form), the chosen one's properties and events on the right }
  TActionListEditor = class(TComponentEditor)
  public
    function GetVerbCount: Integer; override;
    function GetVerb(AIndex: Integer): string; override;
    function GetVerbIcon(AIndex: Integer): string; override;
    procedure ExecuteVerb(AIndex: Integer); override;
  end;

  { Delphi's navigation bar over a unit's editor: its types on the left, the chosen type's members (its
    methods' bodies first) or the unit's routines on the right; the caret's place shown, a choice jumps }
  TNavBar = class(TComponent)
  public
    Panel: TPanel;
    Types, Members: TComboBox;
    Editor: TCodeEditor;
    FileName: string;
    { the lines the items go to (1-based) and the types' names }
    TypeNames: TArray<string>;
    MemberLines: TArray<Integer>;
    TypeLines: TArray<Integer>;
    Signature: string;
    Filling: Boolean;
    Shell: TObject;
    procedure TypesChange(Sender: TObject);
    procedure MembersChange(Sender: TObject);
  end;

  { a place in the code: back / forward, the symbols' list }
const
  { the IDE's version (SemVer, from 0.1.0 - the user's decision 2026-12-02): About shows it, Check for Updates
    compares it with the latest GitHub release's tag (vX.Y.Z) }
  IdeVersion = '0.7.0';
  { the project's home (About links it) }
  IdeHomeUrl = 'https://lumistudio.dev';
  { where its releases are }
  IdeIssuesUrl = 'https://github.com/civilian7/lumiStudio/issues/new';
  IdeReleasesUrl = 'https://api.github.com/repos/civilian7/lumiStudio/releases/latest';
  { Help > What's New: the releases' notes }
  IdeReleaseNotesUrl = 'https://github.com/civilian7/lumiStudio/releases';
  { the project manager's nodes that are no file (their Tag): Build Configurations and one configuration, Target
    Platforms and one platform, Code (the sources) }
  ProjectNodeConfigurations = 1;
  ProjectNodeConfiguration = 2;
  ProjectNodePlatforms = 3;
  ProjectNodePlatform = 4;
  ProjectNodeCode = 5;
  { a project's Documents node and its folders: DocFolders[Tag - ProjectNodeDocFolder] }
  ProjectNodeDocFolder = 1000;

type
  { a package's REGPROCS export: its units' Register procedures (Delphi's install step runs them) }
  TRegProc = record
    Proc: procedure;
    UnitName: PShortString;
  end;
  PRegProcs = ^TRegProcs;
  TRegProcs = record
    Count: PtrUInt;
    Procs: array[1..MaxInt div SizeOf(TRegProc)] of TRegProc;
  end;
  { an installed design package }
  TInstalledPackage = record
    FileName: string;
    Handle: HMODULE;
    { the components its Register procedures registered (Component > Install Packages' Components) }
    Components: TArray<TClass>;
  end;
  { a package on the user's list that is not loaded (built for another version of the platform, its file gone) and why }
  TWaitingPackage = record
    FileName, Reason: string;
  end;
  { an installed package unloaded for its project's build, and the designs that used it (TakeOutProjectPackages) }
  TTakenPackage = record
    FileName: string;
    Designs: TArray<TTakenDesign>;
  end;

  { the self-test's frame and a form it is placed on: the frame's own file read where it is placed }
  TCheckFrame = class(Vcl.Base.ExtCtrls.TFrame)
  published
    FrameEdit: Vcl.Edit.TEdit;
  end;
  TCheckFrameHost = class(Vcl.Base.Forms.TForm)
  published
    PlacedFrame: TCheckFrame;
  end;

  { a list to choose from (View | Units, Forms): double click or Enter chooses, Esc cancels }
  { a category in File > New > Other and what it has. Ids: the commands that make them, 'repository:' and the name of a
    template }
  TNewItemList = record
    Title, Icon: string;
    { why there is nothing in it }
    Missing: string;
    Ids, Titles, Icons, Details: TArray<string>;
    procedure Add(const AId, ATitle, AIcon, ADetail: string);
  end;

  TListChoice = class
    Dialog: Vcl.WinForms.TWinForm;
    Filter: TEdit;
    List: TListBox;
    Chosen: Integer;
    { every item, and the indexes of the ones the filter lets through (the list's rows) }
    Names: TArray<string>;
    Shown: TArray<Integer>;
    { each item's icon (the icon registry's name) and its description, under the list; nil: none }
    Icons, Details: TArray<string>;
    Detail: TLabel;
    procedure Refill;
    { the chosen row's description under the list }
    procedure ShowDetail;
    procedure ListSelect(ASender: TObject; AIndex: Integer);
    procedure FilterChange(Sender: TObject);
    procedure ItemDblClick(ASender: TObject; AIndex: Integer);
    procedure DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  end;

  { a dock panel's own items in its menu (the docking items come after them) }
  TPanelMenuBuild = reference to procedure(APopup: TPopupMenu);

  { the IDE's caption bar (Vcl.Base.Forms' own title bar, the window's top): the caption on the left, the IDE's buttons
    (command search, notifications, language, theme) to the left of the window buttons }
  TIdeTitleBar = class(Vcl.Base.Forms.TTitleBar)
  protected
    procedure LayoutChildren; override;
    procedure Paint(ACanvas: Vcl.Base.Graphics.TCanvas); override;
  public
    { left to right }
    Tools: TArray<Vcl.Base.Controls.TControl>;
    { the program's name and version after its icon, where the caption is on other windows }
    Chip: Vcl.Base.Controls.TControl;
  end;

  { a button of the caption bar (the platform's, styled by CSS: Button.title-tool in data\ide.css): an icon of
    Segoe Fluent Icons, a text, or the text with the icon after it }
  TIdeTitleTool = class(Vcl.Base.Forms.TTitleBarButton)
  protected
    procedure Paint(ACanvas: Vcl.Base.Graphics.TCanvas); override;
  public
    Glyph: string;
    { the size of the icon in DIPs; 0: that of the text }
    GlyphSize: Single;
    { a box with a border (the desktop, the search): further from its neighbour than the plain buttons }
    Boxed: Boolean;
  end;

  { the inspector's rows and in-place editing (protected in the platform): the open API's inspector.valueRect, the self-test }
  TInspectorAccess = class(TObjectInspector);
  TTreeAccess = class(TTreeView);

  { one Find in Files: what was looked for and what was found, to show again }
  TSearchRun = record
    Text, Masks, Folder: string;
    { how it was asked, to run it again }
    CaseSensitive, Regex, SkipComments, SkipStrings, WholeWord, FollowIgnore, Subfolders: Boolean;
    Found: TArray<TDiagnostic>;
    { the matched text of each (what is marked in its line) }
    Needles: TArray<string>;
  end;

  TIdeShell = class(Vcl.WinForms.TWinForm)
  public
    { the welcome page: its tab shown, its items filled from the specification and the user's own file, customized }
    StartPage: TIdeStartPage;
    { Tools > API Client: its tab, its collection opened and saved }
    ServiceRoutes: TIdeServiceRoutes;
    { View > Tool Windows > Macro Library }
    MacroLibrary: TIdeMacros;
    { Component > Package Editor }
    PackageEditor: TIdePackageEditor;
    { Component > New Component, Install Component, Import Component, Create Component Template: their dialogs }
    ComponentWizards: TIdeComponentWizards;
    { the code under the mouse on an editor's minimap }
    MinimapPreview: TIdeMinimapPreview;
    ModuleApi: TIdeModuleApi;
    ProjectApi: TIdeProjectApi;
    DebugApi: TIdeDebugApi;
    AgentApi: TIdeAgentApi;
    AreaApi: TIdeAreaApi;
    UiApi: TIdeUiApi;
    InsightApi: TIdeInsightApi;
    ExtensionApi: TIdeExtensionApi;
    DesignApi: TIdeDesignApi;
    { the theme in use (light, dark, the user's own) and Tools > Theme Editor }
    ThemeEditor: TIdeThemeEditor;
    { the form designer: forms opened, shown, saved and remade, their text view, undo, selection, the context menu and verbs, align, creation and tab order, and the tool palette with its component templates }
    FormDesigner: TIdeFormDesigner;
    { running the program: started, watched, reset, its parameters, the leak report, and profiling it }
    Runner: TIdeRun;
    { projects and project groups: their files, settings and details, configurations, dependencies and the build order, languages, resources, deployment, information, and building them }
    ProjectArea: TIdeProject;
    { the IDE's options and the options dialogs: loaded, saved, applied (editors, search, status bar, docking, keymap), Tools > Options and its pages, the project's options dialog, Delphi's settings imported, the formatter's options for a file }
    Settings: TIdeSettings;
    { Error Insight and quick fixes: the diagnostics of the last check and of the quick syntax check as marks in the editors, the check after typing stops, and what Alt+Enter and a mark's fixes offer }
    Diagnostics: TIdeDiagnostics;
    { code insight: completion, declarations (go to, tips), parameter hints, symbols and units, class and block completion, code lens, override marks, references, metrics, name kinds, call and type hierarchy }
    CodeInsight: TIdeCodeInsight;
    { XML doc comments: /// frames, Edit > XML Documentation Comment (the editor and its menu) }
    XmlDoc: TIdeXmlDoc;
    { the refactorings (Delphi's Refactor menu): rename, declare, extract method / constant / resource string / interface / superclass, introduce and inline variables, change parameters, move, pull up and push down, safe delete, clean uses, complete case, remove with, their preview }
    Refactoring: TIdeRefactor;
    { the renames the forms followed, for FollowUndoInForms }
    FormRenames: TArray<TFormRename>;
    { help: the help panel (F1 on a word, the platform's documents), About, Create Bug Report }
    HelpArea: TIdeHelp;
    { the Messages window: the build's and the checks' diagnostics, Additional Message Info (the compiler's explanations), event comments }
    MessageArea: TIdeMessages;
    { the desktops (View > Desktops): the docks' layouts saved by name, the startup and debug ones, a project's breakpoints and watches with it, Zen Mode }
    Desktops: TIdeDesktops;
    { git: the changes panel (status, diff, commit), history, branches, pull and push, blame, the changed lines' marks }
    Git: TIdeGit;
    FileSync: TIdeFileSync;
    Review: TIdeReviewView;
    { the project's tests (DUnitX-like test projects): the Test Insight panel, running and debugging them, code coverage }
    Testing: TIdeTests;
    { File > New > Project (the project templates, the new project's details, the default project folder) and
      File > New > Document }
    NewProjects: TIdeNewProject;
    { Tools > Language Editor, and the choice of the IDE's language }
    LanguageEditor: TIdeLanguageEditor;
    { the application's manual (Project > Manual) }
    ManualArea: TIdeManual;
    { the project manager's document folders (a Documents node's, its folders'): a node's Tag is
      ProjectNodeDocFolder + its index }
    DocFolders: TArray<string>;
    { the debugger (lumidbg) and its windows: breakpoints, call stack, locals, watches, threads, modules, CPU, the event log }
    Debugging: TIdeDebugger;
    { the program's System.Log entries (TLogRelay), the Program Log panel }
    ProgramLog: TIdeProgramLog;
    FFolder: string;
    FDiagnostics: TArray<TDiagnostic>;
    procedure TreeNodeDblClick(ANode: TTreeNode);
    { the unsaved edits (code editors, forms) as the recovery file's text: "files", each a file and its text; '' when
      none }
    function RecoveryText: string;
    { this IDE's recovery file, recover-<pid>.json: IDEs open side by side keep their own }
    function RecoveryFile: string;
    { a recovery file whose IDE is still running }
    function RecoveryInUse(const AFileName: string): Boolean;
    procedure SaveRecovery;
    { a recovery file's edits put back (files opened, their text the kept one, modified); the count }
    function RestoreRecovery(const AText: string): Integer;
    { at the start: the files IDEs left that did not close normally - asked, put back or not, then removed }
    procedure OfferRecovery;
    procedure RemoveRecovery;
    procedure ShellKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    { a focused text box's own editing keys, before the menu bar takes them for its items }
    procedure ShellShortCut(var Msg: TWMKey; var Handled: Boolean);
    { the form designer in front of the active tab (it takes its own keys) }
    function DesignerFocused: Boolean;
    function TextBoxFocused: Boolean;
    function NewPanel(const AId: string; AContent: TControl; AHost: TDockHost): TDockPanel;
    { the panel with the keyboard focus: its caption in the accent colour (Delphi's active window title); the others plain }
    procedure HighlightFocusedPanel;
    { the dock a panel is in (left, right, bottom), or nil }
    function HostOfPanel(const AId: string): TDockHost;
    { a panel moved to another dock, beside what is there (tabbed) or alone }
    procedure MoveDockPanel(const AId: string; ATarget: TDockHost);
    { the caption's menu: dock left, right, bottom; float; auto hide; close }
    procedure PanelCaptionMenu(ASender: TDockPanel; const AScreenPos: TPoint);
    { a panel's menu, the same on its caption and its body (as d7studio's): the panel's own items (SetPanelMenu),
      then the docking ones }
    procedure ShowPanelMenu(APanel: TDockPanel; const AScreenPos: TPoint);
    { the right button in a panel's body that no control there took }
    procedure PanelContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
    procedure SetPanelMenu(const AId: string; const ABuild: TPanelMenuBuild);
    { a list panel's menu (d7studio's MsgPopup and the debugger views'): the commands ACommands first, View Source
      (AOpen with the selected line) when it has one, Copy, Copy All, and Clear when AClear }
    procedure SetListPanelMenu(const AId: string; AList: TListBox; AOpen: TListBoxItemEvent; AClear: Boolean;
      const ACommands: TArray<string> = nil);
    procedure SetListPanelMenus;
    { a tree panel's menu: Open (AOpen with the selected node) and Copy Path when its nodes are files, then the
      commands ACommands (the project manager's: d7studio's ProjPopup). AFilesOnly: Open for the rows that are
      files, grey on the others }
    procedure SetTreePanelMenu(const AId: string; ATree: TTreeView; AOpen: TTreeNodeEvent;
      const ACommands: TArray<string> = nil; AFilesOnly: Boolean = True);
    function PanelById(const AId: string): TDockPanel;
    procedure ViewTabChange(Sender: TObject; ANewIndex: Integer; var AAllow: Boolean);
    { the recent projects (folders), the last opened first: %LOCALAPPDATA%\Lumi\lumiStudio\recent.txt }
    function RecentFile: string;
    procedure AddRecent(const AFolder: string);
    { File > Reopen's files (Delphi's: below the projects), newest first; the files there now }
    procedure AddRecentFile(const AFileName: string);
    function RecentFiles: TArray<string>;
    function RecentFilesFile: string;
    { the last session (%LOCALAPPDATA%\Lumi\lumiStudio\session.txt): the folder, then the open files,
      the one in front marked with '>' }
    procedure SaveSession;
    function RestoreSession: Boolean;
    { the editor area resized (the window, a dock's split): the design windows follow at once }
    procedure EditorAreaResized(Sender: TObject);
    procedure FillInstances;
    { a tab's close button: the IDE's close (asks to save, lets its design go) }
    procedure TabBeforeClose(ASender: TObject; AIndex: Integer; var AAllow: Boolean);
    procedure InstancesChange(Sender: TObject);
  public
    { the panels by id, for the language: their titles come from IdeStrings }
    Panels: TArray<TDockPanel>;
    { Delphi's main window: the tool windows dock at the left, the right and under the editor;
      the editor window itself is not a dock panel - the client area, its file tabs on top and
      its own line below (position, insert, modified | Code, Design, History) }
    LeftDock, RightDock, BottomDock: TDockHost;
    { Delphi's To-Do List: the project's "TODO" / "DONE" comments, double click: there }
    ToDoList: TListBox;
    ToDoPlaces: TArray<TCodePlace>;
    { Delphi's Class Explorer: the project's classes by unit, their members; double click: the declaration }
    ClassTree: TTreeView;
    { the IDE's font as it started (Options' empty font and size go back to it) }
    DefaultUIFont, AppliedUIFont: string;
    DefaultUIFontSize, AppliedUIFontSize: Integer;
    { Peek Definition: the declaration under a line of an editor, in its code (a view zone): the file, its line, the
      lines shown }
    PeekHost: TCodeEditor;
    { the name at the caret whose places are marked, in which editor (marked again only when it changes) }
    NameSpotsEditor: TCodeEditor;
    NameSpotsWord: string;
    NameSpotsLength: Integer;
    PeekLine0, PeekTargetLine: Integer;
    PeekFile: string;
    PeekLines: TArray<string>;
    { Delphi's Form Positioner: where the form in front will appear on the screen }
    Positioner: TFormPositioner;
    { the project folder as it is on disk (every file but .git and the build output), double click: open }
    FileTree: TTreeView;
    { the file explorer's filter: a part of the names shown }
    FileFilter: TEdit;
    { the tool palette's search box (Delphi's): above the list, typing in the list comes here }
    PaletteFilter: TEdit;
    { beside the filter: down while a click on the form selects, up while it places the chosen component }
    PaletteArrow: Vcl.Buttons.TSpeedButton;
    { Find in Files' folder when not the project's (the file explorer's Find in Folder) }
    FindInFilesFolder: string;
    { the tab Follow the Editor followed last }
    FollowedPage: TObject;
    { the project folder's changes on the disk (made, renamed, deleted): the file explorer again, a moment after }
    FilesWatch: THandle;
    FilesWatchFolder: string;
    FilesWatchDue: UInt64;
    { the project tree's: the sources it shows (ProjectSourcesNow) and when they are compared again }
    ProjectTreeSources: string;
    ProjectTreeDue: UInt64;
    { the Tools menu's programs (%LOCALAPPDATA%\Lumi\lumiStudio\tools.json) }
    ExternalTools: TArray<TExternalTool>;
    EditorArea: TPanel;
    ViewTabs: TTabSet;
    SyncingViewTabs: Boolean;
    { the page the bar over the editor was filled for }
    CodeToolsPage: TPageTabSheet;
    { the bar was made for a unit with a form (the form / unit button) }
    CodeToolsForm: Boolean;
    { the view tabs are a Markdown file's (Source, Preview) rather than Code, Design, Model }
    ViewTabsMarkdown: Boolean;
    { what the bar over the editor shows: 0 a source's buttons, 1 a file's Model tab, 2 the Model View tab, 4 a source
      with its flowchart, 5 a Markdown file's text, 6 its preview, 7 another text, 8 a form file's text }
    CodeToolsMode: Integer;
    { the object inspector's instance list on top (Delphi): the design's form and components }
    InspectorHost: TPanel;
    Instances: TComboBox;
    InstanceNames: TArray<string>;
    FillingInstances: Boolean;
    ClosingTab: Boolean;
    { FinishInspectorEdit at work: what the value sets off may run commands }
    FFinishingEdit: Boolean;
    { the tabs close after ConfirmSaveTabs: none is asked about again }
    SavesAsked: Boolean;
    { how many objects the inspector shows (several: their common properties) }
    InspectedCount: Integer;
    { Find in Files: its results (a panel under the editor, as Delphi's Search Results) }
    SearchResults: TListBox;
    { Refactorings: the changes waiting, a box each, nothing changed before Apply }
    PendingTree: TTreeView;
    PendingEdits: TArray<TPendingEdit>;
    { the files Correct Terms looked in, while its list is there (nil: other changes, or none) }
    TermFiles: TArray<string>;
    FoundAt: TArray<TDiagnostic>;
    { Find in Files' results: the matched text of each FoundAt (marked in its row), and what each row of Search
      Results is - a FoundAt index, -1 for a file's heading and the summary. No rows: one row to a FoundAt }
    FoundNeedles: TArray<string>;
    ResultRows: TArray<Integer>;
    { the Search Results panel's own tool bar (its buttons), and the run (SearchRuns' index) its rows are }
    SearchTools: TToolBar;
    ShownRun: Integer;
    { Diagnostic Tools: the running program's memory, CPU, counters and events }
    DiagTools: TDiagTools;
    { Heap Snapshots: the running program's allocations, compared }
    HeapSnapshots: THeapSnapshots;
    { Find in Forms: the component of each of FoundAt (a double click opens the form with it selected) }
    FoundComponents: TArray<string>;
    { Find in Files' last runs, the newest first (at most 10): the search panel's menu shows them again }
    SearchRuns: TArray<TSearchRun>;
    { the bookmarks of the open files (Ctrl+Shift+digit), a panel beside Search Results }
    Bookmarks: TListBox;
    BookmarkAt: TArray<TDiagnostic>;
    { each listed bookmark's number (0-9) }
    BookmarkNumbers: TArray<Integer>;
    Options: TIdeOptions;
    Tree: TTreeView;
    Tabs: TPageControl;
    Inspector: TObjectInspector;
    Output: TOutputList;
    Menu: TMenuBar;
    Tools: TToolBar;
    ContextTools: TPanel;
    CodeTools: TToolBar;
    Terminal: TTerminal;
    Structure: TTreeView;
    Palette: TIdeToolPalette;
    { Delphi's status bar: the last message, line: column, modified, insert or overwrite }
    StatusBar: TStatusBar;
    { its cells: the branch, the build, the message, the project }
    StatusLine: TIdeStatusLine;
    StatusTimer: Vcl.Timers.TTimer;
    { the user overrides' earlier values (NAME=value) while a started program inherits them }
    SavedEnvironment: TArray<string>;
    NavBars: TArray<TNavBar>;
    BuildForDebugging: Boolean;
    { Expand Selection's steps (the ranges before each, offsets in the text with LF line ends) for Shrink Selection,
      in this editor while the selection is the last step's }
    ExpandHistory: TArray<TPoint>;
    ExpandEditor: TCodeEditor;
    ExpandLast: TPoint;
    { View > AI Assistant: the agent CLI in its panel (it reaches the IDE through lumi mcp) }
    Assistant: TIdeAssistant;
    { View > Model View: the viewer's tab (IdeModelViewer) }
    ModelViewer: TIdeModelViewer;
    { View > Data Explorer: the project's REST data sets (their URLs and fields); a resource's rows below }
    DataPanel: TPanel;
    DataTree: TTreeView;
    { Memory Leaks: the last run's report (the program and its file) }
    LeakTree: TTreeView;
    LeakProgram, LeakReport: string;
    { the status bar's last menu }
    StatusPopup: TPopupMenu;
    { the Markdown preview's menu, and the link the mouse was last over (its address, kind, where) }
    MarkdownPopup: TPopupMenu;
    MarkdownHoverLink, MarkdownHoverKind: string;
    MarkdownHoverAt: TPoint;
    { the caption bar and its buttons }
    TitleBar: TIdeTitleBar;
    TitleChip, TitleDesktop, TitleSearch, TitleNotices, TitleLanguage, TitleTheme: TIdeTitleTool;
    NoticePopup, DesktopPopup, SearchPopup, ProgramPopup: TPopupMenu;
    { what the IDE told (a build's, the tests' end), the newest last: 'hh:nn  text'; how many are not seen yet }
    Notices: TArray<string>;
    UnreadNotices: Integer;
    procedure BuildTitleBar;
    { the caption bar's colours (the IDE's theme), its buttons' icons, texts and hints }
    procedure UpdateTitleBar;
    { Project > Format Project Sources: every source in AFolder formatted (an open one in its editor, the others on
      disk - AAsk: asked first); [changed, unchanged, skipped - the code would have changed] }
    function FormatSources(const AFolder: string; AAsk: Boolean): TArray<Integer>;
    { the theme (Options.Theme) as the platform's colour scheme: the platform controls follow it (Vcl.Themes), the
      platform's (the caption bar) too - set on SC alone, the next style change took it back }
    procedure ApplyColorScheme;
    procedure Notify(const AText: string);
    { the notices, the newest first (one shows the messages), and Clear All }
    function NoticeMenu: TPopupMenu;
    procedure NoticesClick(Sender: TObject);
    { the menu under the program's name in the caption bar }
    function ProgramMenu: TPopupMenu;
    procedure TitleChipClick(Sender: TObject);
    { the title bar's desktop box: the saved desktops and View > Desktops' commands }
    procedure DesktopsClick(Sender: TObject);
    procedure TitleSearchClick(Sender: TObject);
    procedure LanguageButtonClick(Sender: TObject);
    procedure ThemeToggleClick(Sender: TObject);
  public
    DataRows: TMemo;
    { the last request for rows: an earlier one's answer that comes later is not shown }
    DataRowsSerial: Integer;
    History: TArray<TCodePlace>;
    HistoryIndex: Integer;
    LastBuildOk: Boolean;
    { the last build's program, the one running (F9) and how it ended }
    LastOutput: string;
    { the installer lumi package made last ('' none) }
    LastInstaller: string;
    { Alt+G: the line number asked, the caret there }
    procedure GoToLineAsked;
    function ChooseFrom(const ACaption: string; const AItems: TArray<string>): Integer; overload;
    { AIcons: each item's icon (the icon registry's name), ADetails: each one's description, shown under the list
      for the chosen row; nil: none }
    function ChooseFrom(const ACaption: string; const AItems, AIcons, ADetails: TArray<string>): Integer; overload;
    { the same for a list that is seen whole: nothing to search in, OK and Cancel below }
    function ChooseOfFew(const ACaption: string; const AItems, AIcons, ADetails: TArray<string>): Integer;
    { File > New > Other: the chosen item's id, '' none }
    function ChooseNewItem(const ACategories: TArray<TNewItemList>): string;
    { Delphi's IDE Insight (Ctrl+.): the commands (with their keys), the project's files and the palette's
      components in one list, filtered as typed; the chosen one runs, opens or is picked for the form }
    function InsightEntries: TArray<TInsightEntry>;
    procedure RunInsight(const AEntry: TInsightEntry);
    procedure ShowInsight;
    { the code templates: data\templates.json beside the IDE, then the user's file of the same name in the
      IDE's settings folder (its entries add to or replace those by name) }
    function CodeTemplates: TArray<TCodeTemplate>;
    { a template's text at the editor's caret, indented as the line, the caret at its '|'; AWordToo: the
      keyword just typed before the caret is replaced }
    procedure InsertTemplate(AEditor: TCodeEditor; const ATemplate: TCodeTemplate; AWordToo: Boolean);
    { a template's variables (GExperts' macro templates) with the editor's values: $PROC$ $CLASS$ $UNIT$ $FILE$
      $LINE$ $DATE$ $TIME$ $YEAR$ $USER$ $SELECTION$ $CLIPBOARD$, $$ a dollar; an unknown one stays as it is }
    function ExpandTemplateVariables(AEditor: TCodeEditor; const AText, ASelection: string): string;
    { Ctrl+J: the keyword before the caret expands; without one, the list to choose from }
    procedure CodeTemplateCommand;
    procedure CodeTemplateIn(AEditor: TCodeEditor);
    procedure EditorKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    { Delphi's Ctrl+click in the code: the name's declaration, a unit's name (uses) the unit }
    procedure EditorMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure EditorChanged(Sender: TObject);
    procedure ViewUnits;
    procedure ViewForms;
    { the type AName names for the code at ALine (1-based) of AEditor: a type itself, a unit variable or
      constant, a field or property of a type there, a parameter of the routine around the line, an inline
      var (typed, or := T.Create); '' when unknown }
    function TypeNameOf(AEditor: TCodeEditor; const AName: string; ALine: Integer): string;
    { the type a chain names: A.B.C (calls' and indexes' arguments ignored: A.Items[1].Name, A.Get(2).X) -
      A as TypeNameOf, then each member's type (a field's or property's, a function's result) }
    function ChainTypeOf(AEditor: TCodeEditor; const AChain: string; ALine: Integer): string;
    { the resolver on a context: an editor's (its text and the outlines it sees), a file's (open or not) }
    function ContextOf(AEditor: TCodeEditor): TCodeContext;
    function ContextOfFile(const AFileName: string): TCodeContext;
    function LambdaParameterType(const AContext: TCodeContext; const ALocal: TLocalDeclaration): string;
    { what stands before the member at token AAt in "Value with (Font.Size := 1)" or "X is TFoo (Size: 1)", as a chain that
      begins with the type: TFoo.Font for Size. '' when the token is no such member, or the type is not known }
    function MemberQualifierIn(const AContext: TCodeContext; const ATokens: TArray<TToken>; AAt: Integer): string;
    { the type of the value whose members the bracket at AOpen has }
    function BracketTypeIn(const AContext: TCodeContext; const ATokens: TArray<TToken>; AOpen: Integer): string;
    { MemberQualifierIn for the word that begins at ALine, AColumn (from 1) of AEditor, written already or not }
    function MemberQualifierAt(AEditor: TCodeEditor; ALine, AColumn: Integer): string;
    function TypeNameIn(const AContext: TCodeContext; const AName: string; ALine: Integer): string;
    { an expression's type, as far as its first name, a literal or a comparison tells it; '' not known }
    function ValueTypeIn(const AContext: TCodeContext; const AValue: string; ALine: Integer): string;
    function MemberOfIn(const AContext: TCodeContext; const ATypeName, AName: string): TOutlineNode;
    function ChainTypeIn(const AContext: TCodeContext; const AChain: string; ALine: Integer): string;
    { a type's member named AName (its ancestors too), or nil }
    function MemberOf(AEditor: TCodeEditor; const ATypeName, AName: string): TOutlineNode;
    procedure EditorHoverInfo(ASender: TObject; const APosition: TTextEditorTextPosition; AProbe: Boolean; var AInfo: string);
    { those units taken out of the uses clauses (a clause left empty goes) }
    function RemoveUsesUnits(AEditor: TCodeEditor; const AUnits: TArray<string>): Boolean;
    { AText without those units in its uses clauses ('' when none of them was there) }
    function WithoutUsesUnits(const AText: string; const AUnits: TArray<string>): string;
    { AUnit into the editor's uses: the implementation's when there is one, else the interface's (a
      program's); a clause made when there is none; False when it was there already }
    { AUnit in the uses clause: the implementation's when there is one; AAtCaret: the clause of the part the caret is in
      (the implementation's is made when it has none). False: already used }
    function AddUsesUnit(AEditor: TCodeEditor; const AUnit: string; AAtCaret: Boolean = False): Boolean;
    { Delphi's Open File at Cursor (Ctrl+Enter): the unit named at the caret (a uses clause's, dotted names too) or
      the file of an include directive - beside the file, in the project, in the platform's sources; the file
      opened, '' when not found }
    function OpenFileAtCursor: string;
    { the file a name stands for, looked for beside AFromFile, in the project, in the platform's sources }
    function FindSourceFile(const AName, AFromFile: string): string;
    { Delphi's Toggle Case: the selection's letters (none: the word at the caret's) upper for lower and back }
    procedure ToggleCaseCommand;
    { the spots renamed (open units in their editors, the others on disk) and the forms' handlers; how many }
    function ApplyRename(const ASpots: TArray<TRenameSpot>; const AOldName, ANewName: string; AFormHandler: Boolean): Integer;
    { the comment written over a declaration (Insight.Docs), from its editor when it is open }
    function CommentAt(const AFileName: string; ALine: Integer): string;
    { File > New > Package: a package project (Name.lumiproj, PackageN.fpk requiring rtl, rtlwin, ui) in a new
      folder under AParent; the folder }
    function NewPackageIn(const AParent: string): string;
    { the active project's package (its main a .fpk), or '' }
    function ActivePackageFile: string;
    { a unit into a package's contains (from another folder: that folder into the project's paths); False when
      it is there already or the package cannot be read }
    function AddUnitToPackage(const APackageFile, AUnitFile: string): Boolean;
    { Component > New Component: a unit with AClassName descending from AAncestor, registered on APage by its
      Register (Delphi's), in AFolder; the unit's file }
    function NewComponentUnit(AAncestor: TClass; const AClassName, APage, AFolder: string): string;
    { that unit written to AUnitFile (its name the file's) }
    procedure WriteComponentUnit(AAncestor: TClass; const AClassName, APage, AUnitFile: string);
    procedure RefreshDataExplorer;
    { a resource's rows: GET on a worker thread, the JSON shown below the tree }
    procedure ShowDataRows(const AUrl: string);
    procedure EditorLineColors(const ASender: TObject; const ALine: Integer; var AUseColors: Boolean; var AForeground: System.UITypes.TColor;
      var ABackground: System.UITypes.TColor);
    { Edit > Selection: Expand Selection (Shift+Alt+=), Shrink Selection (Shift+Alt+-) }
    procedure ExpandSelection(AEditor: TCodeEditor);
    procedure ShrinkSelection(AEditor: TCodeEditor);
    { the opened nodes' expressions, to open them again after the next stop }
    procedure KeepOpened(ANodes: TTreeNodes; AOpened: TStringList);
    procedure OpenAgain(ANodes: TTreeNodes; AOpened: TStringList);
    function ExpressionAtCaret: string;
    procedure RunToCursor;
    { back / forward (Alt+Left / Alt+Right): where a jump left from, recorded by the jumps (declaration,
      declaration/implementation, symbol, structure, error and search lists) }
    procedure RecordPlace;
    procedure GoToPlace(const APlace: TCodePlace);
    procedure NavigateHistory(AStep: Integer);
    { Delphi's Shift+Ctrl+Up/Down: from a method's (unit routine's) declaration to its body and back; the
      line (1-based) to go to, 0 when there is no other side }
    function OtherSideLine(AEditor: TCodeEditor): Integer;
    { the navigation bars of the open units }
    function NavBarOf(AEditor: TCodeEditor): TNavBar;
    { the bar's lists from the unit's outline, and the caret's type and member chosen (only when the text or
      the caret's line changed) }
    procedure UpdateNavBar(ABar: TNavBar);
    { the right list for the left's choice (-1: the unit's routines) }
    procedure FillNavMembers(ABar: TNavBar; ATypeIndex: Integer);
    { the type an undeclared name gets: from "Name := expression" in the routine around ALine (a string, a
      whole or real number, True/False, T.Create, a chain's type); '' when it cannot tell }
    function GuessType(AEditor: TCodeEditor; const AName: string; ALine: Integer): string;
    procedure EditorLightBulbClick(ASender: TObject);
    { the minimap's own close button: off for every editor and kept, as View > Minimap }
    procedure EditorMinimapClose(ASender: TObject);
    { Delphi's Extract Resource String: the quoted text at the caret becomes a resourcestring of the unit's
      implementation (its section when it has one), the text replaced by the name }
    function StringLiteralAt(AEditor: TCodeEditor; out AStart, AStop: Integer): string;
    { the class the caret is in (its declaration, or one of its methods' bodies) }
    function ClassAtCaret(AEditor: TCodeEditor; AOutline: TOutline): TOutlineNode;
    function RoutineParamsAt(AEditor: TCodeEditor): string;
    { File: close (asking to save a changed file), save as, a new unit or form }
    function EditorOnPage(APage: TPageTabSheet): TCodeEditor;
    procedure SavePage(APage: TPageTabSheet);
    function ConfirmSavePage(APage: TPageTabSheet): Boolean;
    { every tab that would close, asked about before any of them does: a cancelled close changes nothing }
    function ConfirmSaveTabs: Boolean;
    procedure ShellCloseQuery(ASender: TObject; var ACanClose: Boolean);
    { the value being typed in the inspector becomes the property's }
    procedure FinishInspectorEdit;
    function CloseActive: Boolean;
    procedure CloseAll;
    { AIsAsked: ConfirmSaveTabs has been }
    function CloseAllPages(AIsAsked: Boolean = False): Boolean;
    procedure SaveActiveAs;
    { the page's file (a unit with its form) written as AFileName and open as it from now on; '' or what stopped it }
    function SavePageAs(APage: TPageTabSheet; const AFileName: string): string;
    procedure NewUnit;
    { File > New > Data Module: a TDataModule unit and its .form file, opened in the designer (non-visual
      components only) }
    procedure NewDataModule;
    { File > New > Windows VCL Application, Project > Add New Project (Delphi's): a new project folder beside the
      open one (asked for when none is open) - its project file, its program and a first form; in the group with the
      open project, then the active one }
    { a new project's files in AFolder (made), named AName: the program's file (File > New > Project, IdeNewProject) }
    function WriteVclApplication(const AFolder, AName: string): string;
    function WriteConsoleApplication(const AFolder, AName: string): string;
    { a library (.dll) with nothing in it; one (.ocx) whose form Unit1 is an ActiveX control }
    function WriteLibrary(const AFolder, AName: string): string;
    function WriteActiveX(const AFolder, AName: string): string;
    function WritePackage(const AFolder, AName: string): string;
    { a VCL application's main form, the project open }
    procedure AddMainForm(const AProgram: string);
    { Search > Go to Implementation: the declaration of the name at the caret, then its body when it has one }
    procedure GoToImplementation;
    { File > Open Favorite: the favorite projects, made as the menu opens; Properties: add the open one, remove }
    function FavoriteMenuItem: TMenuItem;
    procedure FavoriteMenuPopup(Sender: TObject);
    procedure FavoritesDialog;
    { File > New > Frame: a TFrame unit and its .form file, opened in the designer }
    procedure NewFrame;
    function FreeName(const APrefix, AExtension: string; const APairedExtension: string = ''): string;
    { a form's, a data module's or a frame's name (Delphi: Form2 in Unit3.pas): the first APrefix<n> no form file
      in the folder names and no unit is called }
    function FreeFormName(const APrefix: string): string;
    { whether the project has a form, or a unit beside new files, of the name }
    function FormNameTaken(const AName: string): Boolean;
    { Delphi adds a new form to the project: the program's uses }
    { ACreate: "TDataModule1, DataModule1" - made by the program too, before Application.Run }
    procedure AddToProgram(const AUnitName: string; const ACreate: string = '');
    { the project tree: the group, its projects, the active one's files; without a group the project's files }
    procedure FillProjectTree;
    { the project tree's selected project folder ('' none) }
    function SelectedProjectFolder: string;
    { what Save All would save: an editor, a form or the API client's collections changed }
    function AnyModified: Boolean;
    { what Activate and Remove from Project can do with a row of the project tree: a configuration or a project of
      the group that is not the active one; a project, or a file listed in one }
    function CanActivateNode(ANode: TTreeNode): Boolean;
    function CanRemoveNode(ANode: TTreeNode): Boolean;
    { the shown form's file, else the form of the shown tab's unit; '' without one }
    function ShownFormFile: string;
    { a test project to run (said when there is none) }
    function HasTests: Boolean;
    { the folder of the document or document folder chosen in the project manager ('' none) }
    function SelectedDocFolder: string;
    { the File > New commands the IDE does (New Items lists them) }
    function NewItemIds: TArray<string>;
    { the memory leak report of a program the IDE runs: the RTL's (leaktrack) when LUMI_LEAKS names a file - set
      while it starts, read when it ended, into Memory Leaks (each kind of block, the lines that made it) }
    procedure StartLeakReport(const AProgram: string);
    { the Code and Design tabs, in the order the options say (d7studio's Design first, or Delphi's Code first) }
    procedure ArrangeViewTabs;
    { a page that has another side: a source (code, design, model) or a Markdown file (source, preview) }
    function HasViewTabs(APage: TPageTabSheet): Boolean;
    { the Markdown source in front: its selection between two marks (none: the caret between them), or each of its lines
      after one }
    { an edit of the Markdown text in front (IdeMarkdown): one undo step, the selection as the edit leaves it }
    procedure EditMarkdown(const AEdit: TMarkdownEditProc);
    { a Markdown file's preview on its page (nil: not a Markdown page); it covers the editor while its tab is in front }
    function MarkdownPreviewOf(APage: TPageTabSheet): Vcl.Base.Controls.TControl;
    procedure ShowMarkdownPreview(APage: TPageTabSheet; AShow: Boolean);
    function DesignTabIndex: Integer;
    function CodeTabIndex: Integer;
    function ModelTabIndex: Integer;
    procedure ShowLeaks;
    { a program's stack frames (Program.exe+offset, a package's name+offset) as file|line from their debug
      information (lumidbg where), '' where none }
    function WhereFrames(const AProgram: string; const AFrames: TArray<string>): TArray<string>;
    procedure LeakNodeDblClick(ANode: TTreeNode);
    procedure UpdateStatus(Sender: TObject);
    { the screen's context a command needs (gen-ide-menus.py's when column, its CONDITIONS): AWhen's now }
    function ContextOf(const AWhen: string): Boolean;
    { a main menu about to open: its items greyed as their commands are available now }
    procedure MainMenuPopup(Sender: TObject);
    { the tool bar's buttons and the menus' items greyed as their commands are available now (the status timer's
      tick: the bar greys a menu whose items all are, before it opens) }
    procedure RefreshCommandStates;
    { a development tool's tabs: flat and low (the platform's default is a business application's) }
    procedure ApplyTabLook(AParent: TWinControl);
    { the IDE's open API: commands with arguments, for other programs (Vcl.CommandServer) }
    procedure RegisterApiCommands;
    { editor.bookmark.toggle.N / goto.N, and editor.encoding.* - one call each, so each closure has its own value }
    procedure RegisterBookmarkCommands(ANumber: Integer);
    procedure RegisterEncodingCommand(AIndex: Integer);
    { the encodings' order of the Encoding menus: UTF-8, UTF-8 BOM, UTF-16 LE, UTF-16 BE, ANSI }
    function EncodingOfIndex(AIndex: Integer): TEncoding;
    { File's Reopen with Encoding (d7studio's): the file's bytes read again as AIndex's encoding - an editor without
      unsaved changes; false: not reopened }
    function ReopenWithEncoding(AEditor: TCodeEditor; const AFileName: string; AIndex: Integer): Boolean;
    { Edit > Line Endings: editor.lineEnding.crlf (0), .lf (1) - every line of the file changed }
    procedure RegisterLineEndingCommand(AIndex: Integer);
    { a file the IDE makes (a new unit, form, program): its text with Options' line ending }
    procedure WriteSourceFile(const AFileName, AText: string);
    { what adds to the IDE: the experts, then the plugins of <exe>\plugins\*.dll (Ide.ToolsApi) }
    procedure LoadPlugins;
    { the IDE's experts on disk: each <exe>\experts\<name>\*.fpl, loaded or not. A folder put there is one more }
    function ExpertFiles: TArray<string>;
    procedure BuildMenu;
    procedure BuildToolBar;
    procedure FillCodeTools(AMode: Integer);
    function CodeToolsModeNow: Integer;
    { False while a model or a Markdown preview covers the file's text }
    function IsTextInFront: Boolean;
    procedure SyncCodeTools(AForce: Boolean = False);
    procedure ChooseFolder;
    procedure ChooseFile;
    { files dropped on the IDE from Explorer, opened (Delphi's): a project or group file or a folder as the project,
      any other file in the editor (a form file in the designer) }
    procedure OpenDroppedFiles(const AFiles: TArray<string>);
    { lumiStudio's command line (Delphi's bds File.pas): a folder, project or group file opens as the project; files
      alone open in the project they belong to (the nearest folder up with a project file, else their own); the
      last file opened ('' none) }
    function OpenCommandLine(const AArgs: TArray<string>): string;
    procedure FilesDropped(Sender: TObject; const AFiles: TArray<string>; X, Y: Single);
    { the message loop's look at each message: WM_DROPFILES on the IDE's window }
    procedure ApplicationMessage(var Msg: Win32.UI.WindowsAndMessaging.MSG; var Handled: Boolean);
    { dropped files at a point on the screen: over the project manager into the project, else opened }
    procedure DropFiles(const AFiles: TArray<string>; const AScreenPoint: TPoint);
    { File > Reopen: filled with the recent projects as it opens (Delphi's) }
    procedure ReopenMenuPopup(Sender: TObject);
    { Window: its commands, then the open tabs (numbered, the one in front checked) - made as it opens }
    procedure WindowMenuPopup(Sender: TObject);
    { what the Window menu, Window List and Next Window go through: the tabs (TPageTabSheet), then the edit windows
      (TEditWindow) }
    function OpenWindows: TArray<TObject>;
    { its name there: a tab's caption, its folder after it when another tab has the same }
    function WindowTitle(AWindow: TObject): string;
    { the one in front: the edit window that is active, else the tab }
    function FrontWindow: TObject;
    procedure ShowWindow(AWindow: TObject);
    function WindowMenuItem: TMenuItem;
    { the File > Reopen item of the main menu (nil before the menu is made) }
    function ReopenMenuItem: TMenuItem;
  public
    { Delphi's Find in Files: the lines of the files under AFolder that match AMasks (';'-separated) and
      have AText (ACaseSensitive or not), into the Search Results panel; the count }
    function FindInFiles(const AText, AMasks, AFolder: string; ACaseSensitive: Boolean; ARegex: Boolean = False;
      ASkipComments: Boolean = False; ASkipStrings: Boolean = False; AWholeWord: Boolean = False;
      AFollowIgnore: Boolean = True; ASubfolders: Boolean = True): Integer;
    { an earlier Find in Files' results (SearchRuns' index) in Search Results again }
    procedure ShowSearchRun(AIndex: Integer);
    { Search Results emptied, for the next results (what each row is forgotten) }
    procedure ClearSearchResults;
    { FoundAt and FoundNeedles as Find in Files' rows: a summary, then a heading for each file with its matches }
    procedure FillFindResults(const AText, AFolder: string);
    { the Search Results tool bar: its buttons, and which of them can act now }
    procedure BuildSearchTools(AParent: TWinControl);
    procedure SearchToolUpdate(ASender: TObject);
    { the next (ADirection 1) or the previous (-1) match, opened }
    procedure SearchStep(ADirection: Integer);
    procedure SearchRerun;
    procedure SearchEarlierMenu;
    procedure SearchClear;
    { the list's lines (not a file's heading) as text, to the clipboard / into a file }
    procedure ListCopyAll(AList: TListBox);
    procedure ListSaveLines(AList: TListBox);
    { the FoundAt index of a row of Search Results, -1 for a heading }
    function ResultFoundIndex(ARow: Integer): Integer;
    { a match's row: its line number, the line with the matched text marked }
    procedure SearchResultDraw(ASender: TObject; ACanvas: TD2DCanvas; AIndex: Integer; const ARect: TRect;
      ASelected, AHover: Boolean; var AHandled: Boolean);
    { the menu item's action for one of them (made here: a loop's closures would share its variable) }
    function SearchRunHandler(AIndex: Integer): TMenuClickEvent;
    { the same files with AText (or the pattern) replaced: open ones in their editors (to save or undo),
      the others on disk; the count of lines changed, listed in Search Results }
    function ReplaceInFiles(const AText, AReplacement, AMasks, AFolder: string; ACaseSensitive, ARegex: Boolean;
      ASkipComments: Boolean = False; ASkipStrings: Boolean = False; AWholeWord: Boolean = False;
      AFollowIgnore: Boolean = False; ASubfolders: Boolean = True): Integer;
    { Project > Check Spelling: the misspelled words of AFolder's sources, forms and texts (an open file's text as it
      is in its editor), into Search Results; the count }
    function CheckSpelling(const AFolder: string): Integer;
    { Search > Find in Forms / Replace in Forms: the query (and the replace) asked for }
    procedure FindInFormsDialog(AReplace: Boolean);
    { Search > Structural Search / Structural Replace: the pattern (and its replacement) asked for }
    procedure StructuralSearchDialog(AReplace: Boolean);
    { the Pascal sources of a scope (as FormSearchFiles') }
    function SourceSearchFiles(AScope: Integer; const AFolder: string): TArray<string>;
    { a structural pattern's matches in AFiles, into Search Results; the count (-1: the pattern cannot be read) }
    function StructuralFind(const APattern: string; const AFiles: TArray<string>): Integer;
    { the matches replaced by ATemplate, previewed in Refactorings; the count of lines changed (-1 as above) }
    function StructuralReplacePreview(const APattern, ATemplate: string; const AFiles: TArray<string>): Integer;
    { the form files of a scope: 0 the active project's, 1 the project group's, 2 the open ones, 3 AFolder's }
    function FormSearchFiles(AScope: Integer; const AFolder: string): TArray<string>;
    { the hits of AFiles, into Search Results (FoundComponents too); the hits }
    function FindInForms(const AQuery: TFormQuery; const AFiles: TArray<string>): TArray<TFormHit>;
    { the replace on the hits, previewed in Refactorings (Apply makes it); the count of lines changed }
    function ReplaceInFormsPreview(const AHits: TArray<TFormHit>; const AReplace: TFormReplace;
      const AFiles: TArray<string>): Integer;
    { the changes in Refactorings: shown (each checked), made (the checked ones: an open file's in its editor, one undo
      step), dropped }
    procedure ShowPendingEdits(const AEdits: TArray<TPendingEdit>; const AFolder: string);
    { a property with a word to avoid (Correct Terms) }
    function InspectorItemMarked(ASender: TObject; AItem: TInspectorItem): Boolean;
    { whose box is checked now }
    function CheckedEdits: TArray<Boolean>;
    function ApplyPendingEdits: Integer;
    procedure DiscardPendingEdits;
    procedure PendingApplyClick(ASender: TObject);
    procedure PendingNodeDblClick(ANode: TTreeNode);
    { the files under AFolder matching AMasks, compiler output left out }
    function SearchFiles(const AMasks, AFolder: string; ASubfolders: Boolean = True): TArray<string>;
    { the bookmarks panel filled again and brought forward; the count }
    function ShowBookmarks: Integer;
    { the bookmarks list filled again (the panel left where it is); the count }
    function RefreshBookmarks: Integer;
    { a to-do comment at the caret's line (a brace comment TODO : text, Delphi's Add To-Do Item), above it }
    procedure AddToDo(const AText: string);
    { the listed to-do's comment written again as a brace comment TODO : AText ('' takes the comment away, its line
      too when it held nothing else) }
    procedure ChangeToDo(AIndex: Integer; const AText: string);
    procedure BookmarkDblClick(ASender: TObject; AIndex: Integer);
    procedure FindInFilesDialog;
    { the project's leak report on exit (.lumiproj "leakReport", on unless false) }
    function LeakReportWanted(const AFolder: string): Boolean;
    procedure WriteLeakReportWanted(const AFolder: string; AWanted: Boolean);
    { Delphi on save: an event handler the form names whose body is still empty goes (its declaration,
      its body, the form's link to it); the unit's open text is changed, the form too }
    procedure RemoveEmptyHandlers(AEditor: TCodeEditor; const AUnitFile: string);
    { the editor a file is open in, or nil }
    function EditorForFile(const AFileName: string): TCodeEditor;
    { a unit's text: its editor's when open, else the file's }
    function UnitText(const AUnitFile: string): string;
    { ARename in the project's form files, open in a designer or not }
    procedure FollowInForms(const ARename: TFormRename);
    { after Undo or Redo in the code: the forms follow a rename it took back or made again }
    procedure FollowUndoInForms;
    { a form file as it is now: its design's, else the file's }
    function FormFileText(const AFormFile: string): string;
    { a unit's text changed: in its editor when open (and on disk too with AToDisk), else on disk }
    { AFollowCaret: the caret stays on its text (lines added above it: the designer's fields) - else on its line }
    procedure SetUnitText(const AUnitFile, AText: string; AToDisk: Boolean; AFollowCaret: Boolean = False);
    { an undo step that changed the unit as well as the form: the form text before, the unit before and
      after (Delphi undoes the code the designer wrote with the form) }
    procedure AddUnitUndoStep(ADesign: TDesign; const AFormBefore, AUnitBefore, AUnitAfter: string);
    { the caret in a unit's editor as "line,column" ('' not open) - an undo step keeps where the code was written }
    function UnitCaret(const AUnitFile: string): string;
    { the caret of a unit's editor put at ACaret ("line,column", as UnitCaret gives) }
    procedure PlaceUnitCaret(const AUnitFile, ACaret: string);
    { the methods of a design's form class that take (Sender: TObject), as its unit declares them }
    function HandlerMethods(ADesign: TDesign; const AParams: string = ''): TArray<string>;
    { Delphi: typing a new name over a handler only this event uses renames the method (declaration and
      body) instead of making another; True when it did }
    function RenameEventHandler(ADesign: TDesign; const AKey, ANewName: string): Boolean;
    procedure SearchResultDblClick(ASender: TObject; AIndex: Integer);
    { a menu's items from a layout (DesignMenuLayout's form): command ids (a command it does not have is left
      out; one that cannot run now is grey), '-' a separator, '>Name' a submenu until '<' }
    { AGate: a command that is available in general but not where the menu is opened (nil: none are held back) }
    procedure AddCommandItems(APopup: TPopupMenu; const ALayout: TArray<string>; const AGate: TFunc<string, Boolean> = nil);
    { the editor's context menu: what the caret is on decides which commands can do something }
    function EditorContextGate(AEditor: TCodeEditor): TFunc<string, Boolean>;
    { the code editor's menu (Delphi's, d7studio's EditorLocalMenu): the debugger's items first while a program
      is debugged }
    function EditorMenuLayout: TArray<string>;
    procedure EditorContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
    function EditorStatusMenu: TPopupMenu;
    { the form in front: the selected control's name, position and size (a count for several) }
    function DesignSelectionStatus: string;
    function MainStatusMenu: TPopupMenu;
    procedure StatusContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
    procedure TabMenuPopup(Sender: TObject);
    { the file of the tab the menu was opened on ('' none on disk), and it compared }
    function TabMenuFile: string;
    procedure CompareTabFile(const ACommand: string);
    { the open editors get the View menu's minimap and word wrap }
    procedure ApplyEditorView;
    { View > Editor's toggles as they are now: shown, and kept in the options }
    procedure KeepEditorView;
    { the toggles' menu items checked when on (Delphi's), their commands' Checked the same }
    procedure CheckViewItems;
    { the minimap's width and characters: View > Large Minimap's or the usual }
    procedure ApplyMinimapSize(AEditor: TCodeEditor);
    { Peek Definition (Alt+F12): the declaration of the name at the caret under its line, again or Esc closes it }
    procedure PeekDefinition;
    { the places of the name at the caret (outside strings and comments), and the scroll bar's marks: those places,
      the breakpoints, the line it stopped on }
    procedure EditorCaretChanged(const ASender: TObject; const X, Y: Integer; const AOffset: Integer);
    procedure RefreshNameSpots(AEditor: TCodeEditor; AForce: Boolean = False);
    procedure RefreshOverviewMarks(AEditor: TCodeEditor; const AFileName: string);
    procedure ClosePeek;
    procedure AddPeekZone(AEditor: TCodeEditor);
    { the editor's sticky scroll made or taken away (View > Sticky Scroll) }
    procedure ApplyStickyScroll(AEditor: TCodeEditor);
    { the page in front zoomed (as Ctrl+wheel): its design when it shows one, else its editor; 1 in, -1 out,
      0 back to 100% }
    procedure ZoomActive(AStep: Integer);
    { Delphi's Revert to Inherited: the selected component of an inherited form gets its base form's values
      back (its "inherited" block's properties go; components put in it stay) - one undo step }
    procedure RevertToInherited;
    procedure SizeDialog;
    procedure ScaleDialog;
    { the Size dialog's: 0 no change, 1 shrink to smallest, 2 grow to largest, 3 the value }
    procedure ApplySize(AWidthHow: Integer; AWidth: Single; AHeightHow: Integer; AHeight: Single);
    { the tab stops of a container in their tab order, and that order set }
    function TabStops(AParent: Vcl.Base.Controls.TControl): TArray<Vcl.Base.Controls.TControl>;
    { a dialog of a standard size: Small 400 (as high as ArrangeDialog makes it), Medium 560 x 420, Large 720 x 580
      (a page tree, a list and its details), View 1100 x 720 and sizeable }
    function ModalDialog(const ACaption: string; ASize: TDialogSize): Vcl.WinForms.TWinForm;
    { a dialog's rows (ArrangeRows over its whole width, its buttons below): a Small one as high as they are, a larger
      one's last list or memo down to its buttons. AKeep keep their bounds }
    procedure ArrangeDialog(ADialog: Vcl.WinForms.TWinForm; const AKeep: array of TControl);
    { a list and its details (Configure Tools): the list on the left down to its buttons (a row under it, sharing its
      width), the other controls' rows on the right }
    procedure ArrangeListBeside(ADialog: Vcl.WinForms.TWinForm; AList: TControl; const AButtons: array of TControl);
    { Check for Updates' answer: the question above the release's notes as the Markdown preview shows them (links in
      the browser), OK downloads (AAsset) or opens the release's page }
    function UpdateDialog(const ATag, ANotes, AAsset, APageUrl: string): Vcl.WinForms.TWinForm;
    procedure UpdatePageClick(ASender: TObject);
    { Help > Check for Updates (AAutomatic False: every answer is shown) and the check at startup (True: only a newer
      version speaks, a failure is silent). GitHub is asked, and the installer fetched, on threads of their own }
    procedure CheckUpdates(AAutomatic: Boolean);
    procedure OfferUpdate(AStatus: Integer; const ABody: string; AAutomatic: Boolean);
    { the update's dialog is up }
    var OfferingUpdate: Boolean;
    procedure FinishUpdate(const ATarget, AAssetName, ADigest: string; AStatus: Integer);
    { at startup, when Tools > Options > IDE Environment allows it and a day has gone since the last answer }
    procedure CheckUpdatesAtStart;
    { a Markdown preview's link: a web address in the browser, a file or a wiki page (beside the document) in the
      editor }
    procedure MarkdownLinkClick(ASender: TObject; const AHref, AKind: string; ACtrl: Boolean);
    { the Markdown preview's menu (its page asks for one): the link under the mouse opened or its address copied,
      the code (the file's editor) shown. The link: the last one the mouse was over, when the menu opens near it
      (the page tells of a hover, not of the link a right click is on) }
    procedure MarkdownLinkHover(ASender: TObject; const AHref, AKind: string; const AScreenPos: TPoint);
    procedure MarkdownContextMenu(Sender: TObject);
    function MarkdownMenuLink: string;
    { the file a preview's link names, from the document AFromFile ('' a web address or none) }
    function MarkdownLinkFile(const AHref, AKind, AFromFile: string): string;
    { Search > Find Error (Delphi's): a run-time error's address in the program last built - its source line
      (lumidbg where); false: none found }
    function FindErrorAt(const AAddress: string): Boolean;
    procedure DialogButtons(ADialog: Vcl.WinForms.TWinForm);
    { the bar at a dialog's bottom for its buttons (a line above it): DialogButtons', or a dialog's own buttons }
    function DialogBar(ADialog: Vcl.WinForms.TWinForm): TPanel;
    { another editor tab: its design shows or hides at once }
    procedure EditorTabChanged(ASender: TObject; ATabIndex: Integer);
    { an event's handler (AMethodName: the given one, '' the table's or Button1Click): declared in
      the form class, a body in the unit, the event in the form file, the caret in the body; AInstance a component
      or a collection item (a menu's item: Popup1OpenClick) }
    procedure CreateEventHandler(ADesign: TDesign; AInstance: TPersistent; const AEventName: string;
      const AMethodName: string = '');
    procedure InspectorEventDblClick(ASender: TObject; const AEventName: string);
    procedure InspectorValueChanged(ASender: TObject);
    procedure InspectorEditorClass(ASender: TObject; AItem: TInspectorItem; var AClass: TInspectorEditorClass);
    procedure BuildPaletteMenu(APopup: TPopupMenu);
    { Component > Install Packages (Delphi's): a package loaded - its units' initialization registers their
      components, its Register procedures run - and the palette made again; '' or the error }
    function InstallDesignPackage(const AFileName: string): string;
    { a package's source (.fpk) built and loaded into the IDE, as Delphi's Install (Component > Install Component, New
      Component into a package); the packages whose units it uses go into its requires; the result told }
    function BuildAndInstallPackage(const APackageFile: string): Boolean;
    { a package taken out again: its components off the palette, the package unloaded; False while an open
      form uses one of them (Delphi refuses then too) }
    function UninstallDesignPackage(const AFileName: string): Boolean;
    procedure UnloadWithExperts(const APackage: TInstalledPackage);
    { the open designs with a component of the package loaded at AHandle }
    function DesignsUsingPackage(AHandle: HMODULE): TArray<TDesign>;
    { a build of the active project: the installed packages it makes (under its folder) unloaded before - the
      designs that use them taken out, unsaved changes kept - and loaded again after, those designs back }
    function TakeOutProjectPackages: TArray<TTakenPackage>;
    procedure BringBackPackages(const ATaken: TArray<TTakenPackage>);
    { Component > Install Packages (Delphi's): the design packages with their check boxes, Add..., Remove, Edit, Components }
    procedure InstallPackagesDialog;
    { Install Packages' Components: what a package registered, by palette page }
    procedure PackageComponentsDialog(const AFileName, ATitle: string);
    { the list as the dialog leaves it: the checked loaded, the others unloaded and remembered as off; the failures' text }
    function ApplyPackageList(const AFiles: TArray<string>; const AEnabled: TArray<Boolean>): string;
    { AFileName did not load: it waits on the list; '' as the reason: it waits no more }
    procedure KeepWaiting(const AFileName, AReason: string);
    { why AFileName is not loaded, '' when it does not wait }
    function WaitingReason(const AFileName: string): string;
    { the end of the start: the waiting packages told, those whose source is here built again when the user says so }
    procedure OfferPackageRebuild;
    { the installed packages, and those that wait, into the options (kept for the next start) }
    procedure SaveInstalledPackages;
    { the platform's design packages: every dcl*.fpl in the folder vcl.fpl was loaded from, their Register
      procedures run (the palette's components, icons and descriptions); a statically linked IDE has none }
    procedure LoadPlatformDesignPackages;
    { the platform's design packages on disk (dcl*.fpl beside vcl.fpl), by name, loaded or not }
    function PlatformDesignFiles: TArray<string>;
    { one of them loaded now and its components registered; '' or why not }
    function LoadPlatformDesignPackage(const AFileName: string): string;
    { Project > Add to Repository (Delphi's Object Repository): a form's unit and .form file copied to
      RepositoryFolder\<title>; False when there is no such unit }
    function AddToRepository(const AFormFile, ATitle: string): Boolean;
    { the repository's items (their titles) }
    function RepositoryItems: TArray<string>;
    { the items' changes: AOld[i] renamed AItems[i]; an empty name deletes it }
    procedure ApplyRepositoryChanges(const AOld, AItems: TArray<string>);
    { an item as the menus and lists name it }
    function RepositoryItemTitle(const AName: string): string;
    { the folder of a repository item: the user's repository first, then the template libraries in order, then the IDE's own }
    function RepositoryItemFolder(const ATitle: string): string;
    { the template libraries' list (template-libraries.txt beside the recent files, a folder a line) }
    procedure LoadTemplateLibraries;
    procedure SaveTemplateLibraries;
    { View > New Edit Window: the file's buffer shared (TSharedEditorGroup, owned by the editor - the window
      too, so both go with the file's tab); scrolling, caret and selection the window's own }
    function NewEditWindow(AEditor: TCodeEditor): TEditWindow;
    function EditWindowsOf(AEditor: TCodeEditor): TArray<TEditWindow>;
    { a repository item copied into the project under a free name (its unit, class and form renamed), added
      to the program and opened in the designer; nil when there is no such item or no project. AName, AUnitName: the
      form's and the unit's names ('' free ones); ACaption: the form's title ('' the item's) }
    function UseRepositoryItem(const ATitle: string; const AName: string = ''; const AUnitName: string = '';
      const ACaption: string = ''): TDesign;
    { a new unit with its form, in the project's folder and the program, the form opened in the designer }
    function AddFormFiles(const AUnitName, AUnitText, AFormText: string): TDesign;
    { Delphi's Configure Palette: every component with a box, the unchecked ones off the palette; AShow False
      (a test) returns the dialog without showing it }
    function ConfigurePalette(AShow: Boolean = True): Vcl.WinForms.TWinForm;
    { the main window's place into the options, and back at the start (on a monitor that is there) }
    function WindowPlaceText: string;
    procedure RestoreWindowPlace(const APlace: string);
    procedure ToggleHiddenTool(const AId: string);
    { Delphi's Surround: the selected lines (the caret's) inside begin/end, try/finally, try/except, if, for or
      while ('begin', 'finally', 'except', 'if', 'for', 'while'), the caret where the code goes; one undo step }
    function SurroundWith(AEditor: TCodeEditor; const AKind: string): Boolean;
    { the selection inside a code template that has $SELECTION$: the one named, else one chosen from them; False
      when there is none (or none was chosen) }
    function SurroundWithTemplate(AEditor: TCodeEditor; const AName: string): Boolean;
    { a settings file to write (ASave) or read, asked for ('' none chosen) }
    function AskSettingsFile(ASave: Boolean): string;
    { the caret's line once more below it }
    function DuplicateLine(AEditor: TCodeEditor): Boolean;
    procedure CustomizeToolBar;
    procedure ToolBarContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
    procedure RefreshToDo;
    procedure RefreshClassExplorer;
    procedure RefreshFileExplorer;
    function ToolsFile: string;
    procedure LoadExternalTools;
    procedure SaveExternalTools;
    { $EDNAME the active file, $PATH its folder, $PROJECT the project's, $LINE / $COL the caret's }
    function ExpandToolMacros(const AText: string): string;
    procedure RunExternalTool(AIndex: Integer);
    procedure ConfigureToolsDialog;
    procedure ShowIconExplorer;
    procedure FileTreeDblClick(ANode: TTreeNode);
    procedure FileFilterChange(Sender: TObject);
    procedure PaletteFilterChange(Sender: TObject);
    procedure PaletteFilterKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure PaletteFiltered(Sender: TObject);
    { the file explorer's commands on its selected node: a file or folder made in it, renamed (a unit through Rename
      Unit), moved to the Recycle Bin; Explorer and a command prompt there; Find in Files in it; the active file }
    function FileNodePath(ANode: TTreeNode): string;
    procedure FilesNew(AFolder: Boolean);
    procedure FilesRename;
    procedure FilesDelete;
    { the active file's node selected (AQuiet: as it is, without clearing the filter or showing the panel - Follow the
      Editor) }
    procedure FilesLocate(AQuiet: Boolean = False);
    procedure FilesPin(const AFolder: string);
    procedure FilesUnpin(const AFolder: string);
    { the file explorer read again with its opened folders and selection as they were }
    procedure RefreshFileExplorerKeeping;
    { from the status timer: the watch on the project folder, a change - the file explorer again }
    procedure WatchProjectFiles;
    { the open project's sources on the disk, one text; it changes when a tool outside adds a unit, takes one away or
      writes the project file's paths }
    function ProjectSourcesNow: string;
    { the project tree filled again, its nodes open and chosen as they were }
    procedure RefreshProjectTreeKeeping;
    { a dock panel shown wherever it is (closed or hidden: back), and in front }
    procedure ShowDockPanel(const AId: string);
    procedure ShowHost(AHost: TDockHost);
    { a View menu's panel: shown, the focus in it (Delphi's) }
    procedure ViewPanel(const AId: string);
    procedure EditorTokenColor(const ASender: TObject; const AText: string; const ALine: Integer; const AChar: Integer;
      var AForegroundColor: System.UITypes.TColor; var ABackgroundColor: System.UITypes.TColor; var AStyles: TFontStyles;
      var AUnderline: TTextEditorUnderline; var AUnderlineColor: System.UITypes.TColor);
    procedure ClassTreeDblClick(ANode: TTreeNode);
    { the routines that call AName (the last part of a qualified one), and theirs, three deep: the hierarchy tree }
    procedure ToDoDblClick(ASender: TObject; AIndex: Integer);
  public
    { the editor menu shown last (freed with the next) }
    EditorPopup: TPopupMenu;
    { the tab menu's Pages >, filled as it opens }
    TabPagesItem, TabCompareItem, TabCompareWithItem: TMenuItem;
    { View > Minimap / Word Wrap: every editor's }
    EditorsMinimap, EditorsWordWrap: Boolean;
    { View > Large Minimap: the minimap wider, its characters twice the size }
    EditorsMinimapLarge: Boolean;
    { View > Sticky Scroll: the headers of the scopes the top line is in, kept over the editor }
    EditorsStickyScroll: Boolean;
    { how many items the Window menu has of its own, the plugins' among them (the tabs come after them) }
    WindowOwnItems: Integer;
    { a panel of the bottom dock was asked for with no project open: the dock stays shown }
    BottomDockAsked: Boolean;
    { where the component templates are kept (one <name>.form each): the IDE's settings folder }
    TemplatesFolder: string;
    { the design packages installed now }
    InstalledPackages: TArray<TInstalledPackage>;
    { those that did not load: they stay on the user's list until the user takes them off }
    WaitingPackages: TArray<TWaitingPackage>;
    { the platform's design packages (dcl*.fpl beside its run-time ones): loaded at the start, never unloaded }
    PlatformDesignPackages: TArray<TInstalledPackage>;
    { the object repository's folder (an item: a folder with a unit and its .form): the IDE's settings folder }
    RepositoryFolder: string;
    { the IDE's own items (data\repository beside it) }
    ShippedRepository: string;
    { Project > Default Options: a project file there, a new project's settings (all but its main file) }
    DefaultProjectFolder: string;
    { Autorecover: the recovery files there (the unsaved edits: file, text); gone when their IDE closes normally }
    AutoRecoverFolder: string;
    NextRecoverSave: UInt64;
    { the status bar: when the message goes (0: an error stays), when the project cell is read again }
    { Tools > Template Libraries: more folders of repository items (a team's shared folder), after the user's own }
    TemplateLibraries: TArray<string>;
    { the panels' own menu items, by panel id }
    PanelMenuIds: TArray<string>;
    PanelMenuBuilds: TArray<TPanelMenuBuild>;
    { the panel menu shown last (freed with the next) and the panel it was for: tests read them }
    PanelPopup: TPopupMenu;
    PanelPopupFor: string;
    { the design's components, nested as their parents }
    procedure RefreshStructure;
    procedure StructureSelected(ANode: TTreeNode);
  public
    { the structure shows code (the active unit's uses, types, routines) or a design }
    StructureIsCode: Boolean;
    StructureSignature: string;
    { the code structure's nodes by the line each starts on (a method's body: its node under the class), for the
      structure view following the caret (Delphi's); the caret line it followed last }
    StructureMarkLines: TArray<Integer>;
    StructureMarkNodes: TArray<TTreeNode>;
    StructureFollowed: Integer;
    { the active editor's unit: what Delphi's structure view shows for code }
    procedure RefreshCodeStructure;
    procedure MarkStructure(ALine: Integer; ANode: TTreeNode);
    { Delphi's fold commands: 'current' (the innermost block the caret is in), 'uncurrent', 'methods' (the
      routines' bodies), 'types' (their declarations), 'regions' ($REGION) }
    procedure FoldCommand(const AWhat: string);
    { the selected lines (none: the caret's and the next) joined into one, or sorted (a selection only) - one undo }
    procedure LinesCommand(const AWhat: string);
    procedure FollowCaretInStructure;
    { a code node: its line in the editor }
    procedure GoToStructureNode(ANode: TTreeNode);
    procedure SaveAll;
    { the next (1) or the previous (-1) tab; after the last one the first }
    procedure StepTab(ADirection: Integer);
    { Options > Formatter > Format on save: a Pascal file formatted before it is written }
    procedure FormatOnSave(AEditor: TCodeEditor; const AFileName: string);
    { what the IDE does for a menu command (nil: not yet) }
  public
    { the menu commands' handlers by id (BindCommands puts them in) }
    Router: TCommandRouter;
    procedure BindCommands;
    function ActionFor(const AId: string): TCommandAction;
    { the lines a change makes: the ones it takes away (-) and puts (+), with their line numbers (a refactoring's
      preview) }
    function ChangedLines(const ABefore, AAfter: string): TArray<string>;
    procedure ShowTerminal;
    procedure Build;
    procedure OpenFolder(const AFolder: string);
    { no project open: its files closed, its desktop kept, the project manager empty }
    procedure CloseProject;
    { the project open and its group closed, changed files asked about: False when cancelled }
    function CloseProjectAndGroup: Boolean;
    { a project (its folder or file, or a group's file) in the place of the one open, as Delphi's Open Project:
      False when closing that one was cancelled. AShowMain: its main form in the designer (without one the program)
      when no file is open }
    function OpenProject(const APath: string; AShowMain: Boolean = True): Boolean;
    { raises when no folder is open: a new file has nowhere to go (it went to the drive's root) }
    procedure NeedFolder;
    { the page's file is AFileName from now on (Save As, Rename Unit) }
    procedure SetPageFile(APage: TPageTabSheet; const AFileName: string);
    function OpenFile(const AFileName: string): TCodeEditor;
    /// The file opened for going to a line of it: as OpenFile, a form file as its text (OpenFile gives nil there).
    function OpenForPlace(const AFileName: string): TCodeEditor;
    procedure OpenToType(const AFileName: string);
    function ActiveEditor: TCodeEditor;
    procedure SaveActive;
    { a code editor's text to its file; a file this user may not write (Program Files) with administrator rights,
      the user consenting (IdeElevation) - EAbort when not }
    procedure SaveEditorFile(AEditor: TCodeEditor; const APath: string);
    { what shows around the editor: no Code/Design line on the Welcome Page, no bottom dock without a
      project (Delphi) }
    procedure UpdateChrome;
    { a bottom panel brought forward - the dock shown first if it was hidden }
    procedure ShowBottomPanel(const AId: string);
    procedure GoToDiagnostic(AIndex: Integer);
    procedure Log(const AText: string; AKind: TOutputKind = okInfo);
    { a message with its place (a file and its line and column, a code) or the command a double click runs }
    procedure LogEntry(const AText: string; AKind: TOutputKind; AEntry: TOutputEntry);
    { a double click on an output row: its place in the editor, else its command }
    procedure OutputRowDblClick(ASender: TObject; AIndex: Integer);
    { the screen text in the current language (and again on each change) }
    procedure ApplyLanguage;
    procedure SetLanguage(const ACode: string);
    { Tools > Options' working folder for the open project, when it is there; else '' }
    function DefaultWorkingFolder: string;
    { the open project's own ("runFolder"), else DefaultWorkingFolder; '' when neither says }
    function WorkingFolder: string;
    { the open designs' base folder follows WorkingFolder, else the project's: a relative path of a component at design
      time is found there }
    procedure ApplyWorkingFolder;
    { Project > Style: a shipped look chosen in a list takes the place of the project's app.css }
    procedure ChooseProjectStyle;
    { the design windows go first: they call back into the shell }
    destructor Destroy; override;
  end;

const
  FormatSample = 'procedure TShape.Draw(ACanvas:TCanvas;AColor :TColor);' + #10 + 'var' + #10 + #9 + 'I:Integer;' + #10 + 'BEGIN' + #10 +
    'for I:=0 to Count-1 do' + #10 + 'begin' + #10 + 'ACanvas.Pen.Color:=AColor;' + #10 + 'Paint(ACanvas,I,True);' + #10 +
    'end;' + #10#10#10 + 'if Visible then Exit;' + #10 + 'End;';

const
  { Source Options' languages (Delphi's Editor > Language) and their files }
  SourceLanguages: array[0..5] of string = ('Pascal', 'Form', 'CSS', 'JSON', 'Markdown', 'SQL');
  SourceLanguageFiles: array[0..5] of string = ('.pas.fpr.fpk.dpr.dpk.inc.lpr.pp.', '.form.', '.css.', '.json.', '.md.', '.sql.');

{ used by lumiStudio.fpr's start and self-check too }
function UsesClause(const AUnits: array of string): string;
{ a program run to its end, without a window or a time limit: its exit code (-1 when it did not start) and its
  output, stderr after stdout when AWithErrors }
function RunToEnd(const AProgram: string; const AArguments: array of string; out AOutput: string;
  const AFolder: string = ''; AWithErrors: Boolean = False): Integer;
function FormClassSlots(ALines: TStrings; const AFormClass: string; out AFieldAt, AMethodAt: Integer): Boolean;
function TabOrderMoveHandler(const AMove: TProc<Integer>; ADelta: Integer): TNotifyEvent;
function K32EnumProcesses(lpidProcess: PCardinal; cb: Cardinal; out lpcbNeeded: Cardinal): BOOL;
function PascalLiteralText(const AText: string): string;
function FormValueText(const ALine: string): string;
function SameDetails(const A, B: TProjectDetails): Boolean;
function RadioGroupOf(ADialog: Vcl.WinForms.TWinForm; const ACaption: string; const AItems: array of string;
  ALeft, AWidth: Integer): TRadioGroup;
type
  { Delphi's options pages' check boxes in two columns (its grid panels): the boxes in their order down the left
    column, then down the right; as high as its rows (ArrangeRows keeps that height) }
  TOptionColumns = class(TPanel)
  protected
    procedure Resize; override;
  public
    constructor Create(AOwner: TComponent); override;
    function Add(const ACaption: string; AChecked: Boolean): TCheckBox;
    procedure Arrange;
  end;
{ every dialog's layout (Delphi's, IdeSettings' Project Options first): AArea's controls in their order from ATop, AWide
  wide - a name on the left and its box on the right (every box as wide and as high, a number's narrower, a '...'
  button at its right end); a box of several lines (a memo, a list) under its name as wide as the area; check boxes,
  radio groups and a lone text from the left; a run of buttons in a row, all as wide as the widest caption. AKeep (and
  an aligned control) keep their bounds. The last box of several lines grows down to ABottom (0: it keeps its height),
  the rows after it moved down with it. ANameWidth: the names' column (0: as wide as AArea's widest name - a dialog's
  pages share NamesWidth's). The bottom of the last row. }
function ArrangeRows(AArea: TWinControl; ALeft, ATop, AWide, ABottom: Integer; const AKeep: array of TControl;
  ANameWidth: Integer = 0): Integer;
{ the widest name of a row (a label before a box) in AArea, in the font it is drawn with, and its gap }
function NamesWidth(AArea: TWinControl): Integer;
{ a dialog with its pages in a tree on the left: the tree, a line, the page area (a panel to put the pages in) }
function SideBody(ADialog: Vcl.WinForms.TWinForm; ATreeWidth: Integer; out ATree: TTreeView): TPanel;
function TextFix(const ATitle: string; ALine0, AFrom, ATo: Integer; const AText: string): TEditorMarkerFix;
function IsSelfAssignment(const AStatement: string): Boolean;
function IdeFix(const ATitle, AId: string): TEditorMarkerFix;
function GoToPlaceHandler(AShell: TIdeShell; const APlace: TCodePlace): TMenuClickEvent;
function CodeLensClick(AShell: TIdeShell; AEditor: TCodeEditor; ALine, AColumn: Integer): TProc;
function LastNamePart(const AName: string): string;
function BodyCalls(const ALines: TArray<string>; ALine, AEndLine: Integer; const ACallee: string): Boolean;
function SplitTop(const AText: string; ASeparator: Char): TArray<string>;
procedure ParamNames(const AParams: string; out ANames, ADefaults: TArray<string>);
function BracketedFrom(const AText: string; AStart: Integer; out AAfter: Integer): string;
function RenameUnitInText(const AText, AOld, ANew: string): string;
procedure InsertLines(AEditor: TCodeEditor; ALine: Integer; const ALines: array of string);
function FormatOfConcatenation(const AText: string): string;
function ConstParameterList(const AHeader: string): string;
function IsTypeOrDescendant(const AContext: TCodeContext; const ATypeName, AOwner: string): Boolean;
function ChainBefore(const ALine: string; AStop: Integer): string;
function ToolButtonHandler(const AAction: TProc): TNotifyEvent;
{ a dialog's list editing buttons: a tool bar over the list (ArrangeRows gives it a row), each button a picture with
  its words as the hint }
function NewListTools(AParent: TControl): TToolBar;
function AddListTool(ATools: TToolBar; const AIcon, ACaption: string; const AAction: TProc): TToolItem;
{ a list view of one column, as a list box looks; its rows stay as added }
function NewNameList(AOwner: TComponent; AParent: TWinControl; const AColumn: string; AWidth: Integer): TListView;
{ a list's OnSelect: AShow with the item chosen }
function ToolListChangeHandler(AList: TListBox; const AShow: TProc<Integer>): TListBoxItemEvent;
{ a box with its browse button inside it, at its right end (the folder icon; Delphi's '...' beside the box): AAction on
  a click. Every dialog's path box is one }
function NewBrowseEdit(AOwner: TComponent; AParent: TWinControl; const AText: string; const AAction: TProc): TButtonEdit;
function IsActionCommand(const AId: string): Boolean;
{ an IDE event (Vcl.Events) with its data as name, value pairs: EmitEvent('module.saved', ['path', FileName]) }
procedure EmitEvent(const AName: string; const APairs: array of const);
function ClickWith(const AValue: string; const AAction: TProc<string>): TMenuClickEvent;
function JsonQuote(const AText: string): string;
function EditDistance(const A, B: string): Integer;
function ExpandedRange(const AText: string; AStart, AStop: Integer; out ANewStart, ANewStop: Integer): Boolean;
procedure RemoveTree(const AFolder: string);
function SimilarNames(const AText, AName: string): TArray<string>;
function WithoutOverrides(const AText, AName: string): string;
function LinesToStyle(const ALines: string): string;
function NameMatchScore(const APattern, AName: string): Integer;
function StyleSheetClasses(const ACss: string): TArray<string>;
function StyleToLines(const AStyle: string): string;
function VisualizedStrings(const AMembersJson: string): TArray<string>;
function VisualizedValue(const AType, AValue: string): string;
function EventParamText(AInstance: TObject; const AEventName: string): string;
{ a component's property in its editor (a component editor's verb): a collection in the collection editor's
  window (Delphi's, not modal), a string list in the string list editor }
procedure EditDesignProperty(ADesigner: TFormDesigner; AComponent: TComponent; const APropertyName: string);
{ a component's open design window (the menu designer, the action list editor), nil none }
function DesignWindowOf(AComponent: TComponent): TComponent;
function PackageSourceFile(const AModule, AFile: string): string;
function ParameterHintOf(const ALine: string; ARoutines: TStrings): string;
function ParameterNamesOf(const ADetail: string): TArray<string>;
function PickUpdateAsset(ARelease: TJsonObject; out AName, AUrl: string): Boolean;
function WatchLineName(const ALine: string): string;
function WatchLineValue(const ALine: string): string;
function WithoutEmptyHandlers(const AText, AFormClass: string; const AHandlers: TArray<string>;
  out ARemoved: TArray<string>): string;
function EncodingName(AEncoding: TEncoding): string;

function HighlighterFor(const AFileName: string): string;
{ The editor's highlighters by extension ("ext=name", a name in Highlighters without .json): data\filetypes.json's
  "highlighters", the ones of the user's Lumi\lumiStudio\filetypes.json over them ('' takes an extension's away) }
function HighlighterKinds: TStrings;
{ the name a form file gives its form ("form Form1: TForm1 {"); '' without one }
function NameInFormFile(const AFileName: string): string;
procedure InsertText(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; const AText: string);
function LanguageTabsOf(const AList, ALanguage: string; out AWidth: Integer; out AUseTabs: Boolean): Boolean;
function LineEndText(ABreak: TTextEditorLineBreak): string;
function LineEndingName(ABreak: TTextEditorLineBreak): string;
function LineEndingOf(AEditor: TCodeEditor; out AMixed, AAny: Boolean): TTextEditorLineBreak;
procedure ReplaceEditorText(AEditor: TCodeEditor; const AText: string; AFollowCaret: Boolean = False);
function SameCode(const A, B: string): Boolean;
function SourceLanguageOf(const AFileName: string): Integer;
function SplitArguments(const AText: string): TArray<string>;
function VersionNewer(const ATag, ACurrent: string): Boolean;
procedure SplashStep(ASplash: TIdeSplash; const AText: string);
{ what the start does now, on the splash (Delphi's: each package as it loads): the splash's status line, painted
  at once - no messages handled (it is called in the middle of building the IDE). Nothing when there is no splash }
procedure StartupStep(const AText: string);
var
  { the splash showing the start's steps (lumiStudio.fpr: while it is up), nil else }
  StartupSplash: TIdeSplash;
function FindDockSplitter(AParent: Vcl.Base.Controls.TControl): TDockSplitter;
{ AText in AList, case ignored }
function IsListed(const AText: string; const AList: TArray<string>): Boolean;
{ AName can be a unit's: an identifier, dotted or not, with no reserved word in it }
function IsUnitName(const AName: string): Boolean;
procedure DelphiOverOptions(const ASettings: TDelphiSettings; const AParts: TArray<Boolean>; var AOptions: TIdeOptions);
function ExceptionStops(const AOptions: TIdeOptions; const AClass: string; const AMessage: string = '';
  const AFolder: string = ''): Boolean;

type
  { a project's rule for exceptions not to stop at: its class ('' any) and a pattern its message has ('' any) }
  TExceptionRule = record
    ClassName, Message: string;
  end;

{ the project's rules (AFolder's .lumi\debug.json, ignoreExceptions) }
function ProjectExceptionRules(const AFolder: string): TArray<TExceptionRule>;
{ a rule added to them (the file made when there is none; the same rule not twice) }
procedure AddExceptionRule(const AFolder: string; const ARule: TExceptionRule);

implementation

{$REGION 'uses'}
uses
  { first: its names (TStyleSheet ...) do not hide Vcl.Styles' }
  Vcl.Style,
  { first too: its doHorizontal does not hide the docking's }
  Vcl.Divider,
  System.IOUtils, System.Math, System.TypInfo, System.Masks, System.Generics.Collections, Win32.System.Threading, Win32.System.Memory,
  Win32.UI.Shell, Win32.System.Ole, Vcl.Base.Dialogs, Vcl.Commands, Vcl.Styles, Vcl.IdeServices, Vcl.Clipbrd, Vcl.FormFile, Vcl.CommandServer, Vcl.Events,
  Vcl.TabStyleRenderer, Vcl.TextEditor.Diff, Vcl.Controls, Vcl.Dock.Types, Vcl.Samples.Spin, Insight.Scopes, Vcl.Inspector.Rtti, System.Lang,
  Vcl.Themes, Vcl.Color, Vcl.InputDialog, Vcl.Inspector.Dialogs, Vcl.ActionList, Vcl.ShortCuts, Insight.Format, LumiFormat,
  Vcl.MarkdownViewer, Vcl.LogViewer, System.Process, Vcl.Svg, Vcl.Glyphs, Vcl.FormFile.Design,
  System.Async, System.AtomicFile, System.Hash, Net.Http.Proxy, Net.Http.Client, Net.HttpRequest, Vcl.Shell.DragFiles, Vcl.TextEditor.KeyCommands, Insight.Syntax, Insight.Inspections, Vcl.TextEditor.CodeFolding.Ranges, IdeThemes, IdeStrings, IdeLanguageTexts,
  IdeDesignArea, IdeFiles, LumiProjectFile, LumiTarget, LumiInstaller, LumiDocs, LumiTestScripts, Vcl.Bevel, IdeToolPaths, System.Generics.Defaults, System.RipGrep, System.Hangul, IdeTermFix, Insight.TermFix, IdeStandardActions, LumiNewProject, LumiStyles, LumiNewUnit, LumiData, LumiTemplates, Vcl.Designer.Layout;
{$ENDREGION}

type
  { what the conditions read of the screen, read once for a menu's or the tool bar's many commands (one call:
    read again each time - a command right after the one that opened the project sees it) }
  TContextShot = record
    Design: TDesign;
    Code: TCodeEditor;
    Debug, Paused, ProgramRunning: Boolean;
    { the project's files looked for only when a condition asks (a folder listing) }
    ProjectKnown, Project: Boolean;
    { its program on disk: likewise (the build's record read) }
    BuiltKnown, Built: Boolean;
  end;

var
  { a command's when (gen-ide-menus.py) by its id }
  GCommandWhen: TDictionary<string, string>;
  { > 0: a menu's or the tool bar's commands asked together, GContextShot read once for them }
  GContextBatch: Integer;
  GContextShot: TContextShot;
  GContextShotValid: Boolean;

function RunToEnd(const AProgram: string; const AArguments: array of string; out AOutput: string;
  const AFolder: string; AWithErrors: Boolean): Integer;
begin
  var Options := TProcOptions.Create;
  Options.TimeoutMs := 0;
  Options.WorkDir := AFolder;
  Options.Encoding := peUtf8;
  var Ran := TProcess.Exec(AProgram, AArguments, Options);
  AOutput := if AWithErrors then Ran.StdOut + Ran.StdErr else Ran.StdOut;
  Result := if Ran.SpawnFailed then -1 else Ran.ExitCode;
end;

type
  TPersistentAccess = class(TPersistent);

var
  { the IDE's window: the event editors of the menu designer's inspector (its dialog owns that one) find it here }
  DesignShell: TIdeShell;

{ an event's place in the design's table (Popup1.OnPopup, Popup1.Items[2].OnClick): the component it is in, and
  the key's owner part - a component's name, a collection item's path (SC's menu items are collection items,
  Delphi's components) }
function EventOwner(AInstance: TObject; out APath: string): TComponent;
begin
  Result := nil;
  APath := '';
  if AInstance is TComponent then
  begin
    Result := TComponent(AInstance);
    APath := Result.Name;
  end
  else if AInstance is TCollectionItem then
  begin
    APath := TCollectionItem(AInstance).GetNamePath;
    var Owner: TPersistent := TPersistent(AInstance);
    while Assigned(Owner) and not (Owner is TComponent) do
      Owner := TPersistentAccess(Owner).GetOwner;
    Result := TComponent(Owner);
  end;
end;

{ a collection item's part of a handler's name: its caption's letters and digits (Popup1 + Open + Click), else
  Item and its index; a component has none (Button1Click) }
function ItemWord(AInstance: TObject): string;
begin
  Result := '';
  if not (AInstance is TCollectionItem) then
    Exit;
  var Caption := '';
  if IsPublishedProp(AInstance, 'Caption') then
    Caption := GetStrProp(AInstance, 'Caption');
  for var Letter in Caption do
    if CharInSet(Letter, ['A'..'Z', 'a'..'z', '0'..'9']) then
      Result := Result + Letter;
  if (Result = '') or CharInSet(Result[1], ['0'..'9']) then
    Result := 'Item' + IntToStr(TCollectionItem(AInstance).Index) + Result;
end;

type
  TSplitterAccess = class(TDockSplitter);
  TPageTabAccess = class(TPageTabSheet);

function TIdeShell.NewPanel(const AId: string; AContent: TControl; AHost: TDockHost): TDockPanel;
begin
  Result := TDockPanel.Create(Self);
  Result.PanelId := AId;
  Panels := Panels + [Result];
  Result.Content := AContent;
  Result.OnCaptionMenu := PanelCaptionMenu;
  Result.OnContextPopup := PanelContextPopup;
  AHost.Docking.RegisterPanel(Result);
end;

procedure TIdeShell.TabBeforeClose(ASender: TObject; AIndex: Integer; var AAllow: Boolean);
begin
  { CloseActive closes the tab itself (and comes back here): only the first call acts - the second is the tab
    really closing }
  if ClosingTab then
  begin
    if (AIndex >= 0) and (AIndex < Tabs.PageCount) then
      EmitEvent('module.closed', ['path', Tabs.Pages[AIndex].Hint]);
      Diagnostics.FileClosed(Tabs.Pages[AIndex].Hint);
    Exit;
  end;
  AAllow := False;
  ClosingTab := True;
  try
    Tabs.ActivePage := Tabs.Pages[AIndex];
    CloseActive;
  finally
    ClosingTab := False;
  end;
end;

procedure TIdeShell.FillInstances;
begin
  FillingInstances := True;
  try
    Instances.Items.Clear;
    Instances.ItemIndex := -1;
    Instances.Text := '';
    InstanceNames := nil;
    var Design := FormDesigner.ActiveDesign;
    if Design = nil then
      Exit;
    { the form first, then its components in their order: "Name: Class" }
    Instances.Items.Add(Design.Surface.Name + ': ' + Design.Designed.FormClassName);
    InstanceNames := InstanceNames + [Design.Surface.Name];
    for var Index := 0 to Design.Surface.ComponentCount - 1 do
    begin
      var Component := Design.Surface.Components[Index];
      if Component.Name = '' then
        Continue;
      Instances.Items.Add(Component.Name + ': ' + Component.ClassName);
      InstanceNames := InstanceNames + [Component.Name];
    end;
    { what the selection stands for (a non-visual component's tile has no name of its own); several: none }
    var Selected: TComponent := nil;
    if Assigned(Design.Designer.Selected) and (Design.Designer.SelectionCount <= 1) then
      Selected := Design.Designer.ComponentOf(Design.Designer.Selected);
    var Chosen := -1;
    for var I := 0 to High(InstanceNames) do
      if Assigned(Selected) and SameText(InstanceNames[I], Selected.Name) then
        Chosen := I;
    { nothing selected: the form itself is what the inspector shows }
    if (Chosen < 0) and (Design.Designer.SelectionCount = 0) then
      Chosen := 0;
    Instances.ItemIndex := Chosen;
  finally
    FillingInstances := False;
  end;
end;

procedure TIdeShell.InstancesChange(Sender: TObject);
begin
  if FillingInstances then
    Exit;
  var Design := FormDesigner.ActiveDesign;
  var Index := Instances.ItemIndex;
  if (Design = nil) or (Index < 0) or (Index > High(InstanceNames)) then
    Exit;
  var Component := if Index = 0 then TComponent(Design.Surface) else Design.Surface.FindComponent(InstanceNames[Index]);
  Design.Designer.SelectComponent(Component);
end;

procedure TIdeShell.EditorAreaResized(Sender: TObject);
begin
  FormDesigner.PlaceDesigns;
end;

function TIdeShell.DesignTabIndex: Integer;
begin
  Result := if Options.DesignTabFirst then 0 else 1;
end;

function TIdeShell.CodeTabIndex: Integer;
begin
  Result := 1 - DesignTabIndex;
end;

{ the third tab of the line: a file's classes over its editor }
function TIdeShell.ModelTabIndex: Integer;
begin
  Result := 2;
end;

function TIdeShell.MarkdownPreviewOf(APage: TPageTabSheet): Vcl.Base.Controls.TControl;
begin
  Result := nil;
  if Assigned(APage) then
  begin
    var Found := APage.FindComponent('MarkdownPreview');
    if Found is Vcl.Base.Controls.TControl then
      Result := Vcl.Base.Controls.TControl(Found);
  end;
end;

procedure TIdeShell.ShowMarkdownPreview(APage: TPageTabSheet; AShow: Boolean);
begin
  var Preview := MarkdownPreviewOf(APage);
  if Preview = nil then
    Exit;
  Preview.Visible := AShow;
  for var I := 0 to APage.ControlCount - 1 do
    if APage.Controls[I] is TCodeEditor then
    begin
      TCodeEditor(APage.Controls[I]).Visible := not AShow;
      if not AShow and TCodeEditor(APage.Controls[I]).CanFocus then
        TCodeEditor(APage.Controls[I]).SetFocus;
    end;
end;

function IsPascalSource(const AFileName: string): Boolean; forward;

function TIdeShell.HasViewTabs(APage: TPageTabSheet): Boolean;
begin
  Result := Assigned(APage) and (IsPascalSource(APage.Hint) or Assigned(MarkdownPreviewOf(APage)) or
    (Assigned(FormDesigner) and Assigned(FormDesigner.DesignOnPage(APage))));
end;

procedure TIdeShell.EditMarkdown(const AEdit: TMarkdownEditProc);
begin
  var Editor := ActiveEditor;
  if (Editor = nil) or Editor.ReadOnly then
    Exit;
  var Text: TMarkdownText;
  Text.Lines := nil;
  SetLength(Text.Lines, Max(1, Editor.Lines.Count));
  for var I := 0 to Editor.Lines.Count - 1 do
    Text.Lines[I] := Editor.Lines[I];
  var Start := Editor.TextPosition;
  var Finish := Start;
  if Editor.SelectionAvailable then
  begin
    Start := Editor.SelectionStartPosition;
    Finish := Editor.SelectionEndPosition;
  end;
  Text.StartLine := Start.Line;
  Text.StartChar := Start.Char - 1;
  Text.FinishLine := Finish.Line;
  Text.FinishChar := Finish.Char - 1;
  var Before := Copy(Text.Lines, 0, Length(Text.Lines));
  AEdit(Text);

  { only the lines that are others now, in one undo step }
  var First := 0;
  while (First < Length(Before)) and (First < Length(Text.Lines)) and (Before[First] = Text.Lines[First]) do
    Inc(First);
  var Same := 0;
  while (Same < Length(Before) - First) and (Same < Length(Text.Lines) - First) and
    (Before[High(Before) - Same] = Text.Lines[High(Text.Lines) - Same]) do
    Inc(Same);
  var OldLast := High(Before) - Same;
  var NewLines := Copy(Text.Lines, First, Length(Text.Lines) - Same - First);
  if (OldLast >= First) or (NewLines <> nil) then
  begin
    var From, Till: TTextEditorTextPosition;
    { the file's own line ends }
    var Mixed, Any: Boolean;
    var LineEnd := LineEndText(LineEndingOf(Editor, Mixed, Any));
    var Value := string.Join(LineEnd, NewLines);
    if (OldLast >= First) and (NewLines <> nil) then
    begin
      From := GetPosition(1, First);
      Till := GetPosition(Length(Before[OldLast]) + 1, OldLast);
    end
    else if First > 0 then
    begin
      { lines only added or only taken away: with the line break before them }
      From := GetPosition(Length(Before[First - 1]) + 1, First - 1);
      Till := if OldLast >= First then GetPosition(Length(Before[OldLast]) + 1, OldLast) else From;
      if NewLines <> nil then
        Value := LineEnd + Value;
    end
    else
    begin
      From := GetPosition(1, 0);
      Till := if OldLast >= First then GetPosition(1, OldLast + 1) else From;
      if NewLines <> nil then
        Value := Value + LineEnd;
    end;
    Editor.TextBetween[From, Till] := Value;
    Editor.Modified := True;
    EditorChanged(Editor);
  end;

  Start := GetPosition(Text.StartChar + 1, Text.StartLine);
  Finish := GetPosition(Text.FinishChar + 1, Text.FinishLine);
  Editor.TextPosition := Finish;
  Editor.SelectionStartPosition := Start;
  Editor.SelectionEndPosition := Finish;
  if Editor.CanFocus then
    Editor.SetFocus;
end;

procedure TIdeShell.ArrangeViewTabs;
begin
  { a text has one side: no tabs to choose it by }
  ViewTabs.Visible := (Tabs = nil) or HasViewTabs(Tabs.ActivePage);
  var MarkdownPreview := if Assigned(Tabs) then MarkdownPreviewOf(Tabs.ActivePage) else nil;
  ViewTabsMarkdown := Assigned(MarkdownPreview);
  var DesignShown := Assigned(FormDesigner) and Assigned(Tabs) and (Assigned(FormDesigner.ActiveDesign) or FormDesigner.FormTextShowing);
  SyncingViewTabs := True;
  try
    ViewTabs.Items.Clear;
    if ViewTabsMarkdown then
    begin
      ViewTabs.Items.Add(SRes(@SViewSource));
      ViewTabs.Items.Add(SRes(@SViewPreview));
      ViewTabs.TabIndex := if MarkdownPreview.Visible then 1 else 0;
      ViewTabs.Width := ViewTabs.TotalWidth;
      Exit;
    end;
    if Options.DesignTabFirst then
    begin
      ViewTabs.Items.Add(SRes(@SViewDesign));
      ViewTabs.Items.Add(SRes(@SViewCode));
    end
    else
    begin
      ViewTabs.Items.Add(SRes(@SViewCode));
      ViewTabs.Items.Add(SRes(@SViewDesign));
    end;
    ViewTabs.Items.Add(SRes(@SViewModel));
    ViewTabs.TabIndex := if Assigned(ModelViewer) and Assigned(Tabs) and ModelViewer.PageShowing(Tabs.ActivePage) then ModelTabIndex
      else if DesignShown then DesignTabIndex else CodeTabIndex;
  finally
    SyncingViewTabs := False;
  end;
  ViewTabs.Width := ViewTabs.TotalWidth;
  ViewTabs.Invalidate;
end;

procedure TIdeShell.ViewTabChange(Sender: TObject; ANewIndex: Integer; var AAllow: Boolean);
begin
  if SyncingViewTabs then
    Exit;
  { a Markdown file: its text or its preview }
  if ViewTabsMarkdown then
  begin
    ShowMarkdownPreview(Tabs.ActivePage, ANewIndex = 1);
    SyncCodeTools;
    Exit;
  end;
  { Model: the file's classes over its editor; the others take it off }
  if ANewIndex = ModelTabIndex then
  begin
    AAllow := ModelViewer.ShowInPage(Tabs.ActivePage);
    SyncCodeTools;
    Exit;
  end;
  ModelViewer.HideInPage(Tabs.ActivePage);
  { Code, Design: the unit and its form (F12) }
  if ANewIndex = CodeTabIndex then
  begin
    if Assigned(FormDesigner.ActiveDesign) or FormDesigner.FormTextShowing then
      FormDesigner.ToggleFormUnit;
  end
  else if (FormDesigner.ActiveDesign = nil) and not FormDesigner.FormTextShowing then
  begin
    AAllow := Assigned(FormDesigner.DesignOnPage(Tabs.ActivePage)) or
      (Assigned(Tabs.ActivePage) and FileExists(ChangeFileExt(Tabs.ActivePage.Hint, '.form')));
    if AAllow then
      FormDesigner.ToggleFormUnit;
  end;
  SyncCodeTools;
end;

procedure TIdeShell.Build;
begin
  DesignShell := Self;
  OnCloseQuery := ShellCloseQuery;
  { the proxy git and curl take (HTTPS_PROXY, HTTP_PROXY, ALL_PROXY, NO_PROXY), else the one written in Windows'
    settings: update checks, downloads }
  var StartProxy: TProxySettings;
  if TProxySettings.FromEnvironment(StartProxy) or TProxySettings.FromSystem(StartProxy) then
    THttpClient.DefaultProxy := StartProxy;
  { Keep design event support on collection dialogs that use an embedded inspector. }
  TInspectorCollectionDialog.OnConfigure :=
    procedure(AInspector: TComponent)
    begin
      TObjectInspector(AInspector).OnEventDblClick := DesignShell.InspectorEventDblClick;
      TObjectInspector(AInspector).OnGetEditorClass := DesignShell.InspectorEditorClass;
    end;
  StartPage := TIdeStartPage.Create(Self);
  ServiceRoutes := TIdeServiceRoutes.Create(Self);
  ModelViewer := TIdeModelViewer.Create(Self);
  { files dropped from Explorer open }
  OnDropFiles := FilesDropped;
  MacroLibrary := TIdeMacros.Create(Self);
  PackageEditor := TIdePackageEditor.Create(Self);
  ComponentWizards := TIdeComponentWizards.Create(Self);
  MinimapPreview := TIdeMinimapPreview.Create(Self);
  ModuleApi := TIdeModuleApi.Create(Self);
  ProjectApi := TIdeProjectApi.Create(Self);
  DebugApi := TIdeDebugApi.Create(Self);
  AgentApi := TIdeAgentApi.Create(Self);
  AreaApi := TIdeAreaApi.Create(Self);
  UiApi := TIdeUiApi.Create(Self);
  InsightApi := TIdeInsightApi.Create(Self);
  ExtensionApi := TIdeExtensionApi.Create(Self);
  DesignApi := TIdeDesignApi.Create(Self);
  ThemeEditor := TIdeThemeEditor.Create(Self);
  FormDesigner := TIdeFormDesigner.Create(Self);
  Runner := TIdeRun.Create(Self);
  ProjectArea := TIdeProject.Create(Self);
  Settings := TIdeSettings.Create(Self);
  Diagnostics := TIdeDiagnostics.Create(Self);
  CodeInsight := TIdeCodeInsight.Create(Self);
  XmlDoc := TIdeXmlDoc.Create(Self);
  Refactoring := TIdeRefactor.Create(Self);
  HelpArea := TIdeHelp.Create(Self);
  MessageArea := TIdeMessages.Create(Self);
  Desktops := TIdeDesktops.Create(Self);
  Git := TIdeGit.Create(Self);
  FileSync := TIdeFileSync.Create(Self);
  Review := TIdeReviewView.Create(Self);
  Review.RegisterCommands;
  Testing := TIdeTests.Create(Self);
  NewProjects := TIdeNewProject.Create(Self);
  LanguageEditor := TIdeLanguageEditor.Create(Self);
  ManualArea := TIdeManual.Create(Self);
  Debugging := TIdeDebugger.Create(Self);
  ProgramLog := TIdeProgramLog.Create(Self);
  SetBounds(40, 40, 1100, 700);
  KeyPreview := True;
  OnKeyDown := ShellKeyDown;
  OnShortCut := ShellShortCut;

  BuildTitleBar;
  Menu := TMenuBar.Create(Self);
  Menu.Name := 'MainMenu';
  Menu.Parent := Self;
  Menu.Align := alTop;

  Tools := TToolBar.Create(Self);
  Tools.Name := 'MainTools';
  Tools.OnContextPopup := ToolBarContextPopup;
  Tools.Parent := Self;
  Tools.Align := alTop;
  Tools.Top := Menu.Top + Menu.Height;
  Router := TCommandRouter.Create;
  { every menu or tool command run (menu, key, tool button, open API - the router's and the modules' alike): the
    action.executed event. Before: only the router's told it, and a module's command from the menu ran unseen }
  { what each menu and tool command needs of the screen (the table's when), asked as a menu opens, on the tool bar's
    tick, for a key and for a call without arguments }
  for var Entry in MenuEntries do
    if Entry.When <> '' then
      GCommandWhen.AddOrSetValue(Entry.Id, Entry.When);
  { in the project manager's menu, not in the main one }
  GCommandWhen.AddOrSetValue('project.buildAllConfigurations', 'idle');
  { in New Items only }
  GCommandWhen.AddOrSetValue('file.new.testCase', 'projectPages');
  SetCommandContext(
    function(AId: string): Boolean
    begin
      var When: string;
      Result := not GCommandWhen.TryGetValue(AId, When) or ContextOf(When);
    end);
  SetCommandRunObserver(
    procedure(AId: string)
    begin
      { a value typed in the inspector and not left yet: put in before the command - Ctrl+S saved without it, F12 lost it }
      if not InOutsideCommand and IsActionCommand(AId) then
        FinishInspectorEdit;
      if IsActionCommand(AId) then
        EmitEvent('action.executed', ['command', AId]);
    end);
  InstallOutsideGuard(Self);
  BindCommands;
  { every menu command into the command registry (the IDE's open API) }
  RegisterIdeCommands(ActionFor, procedure(const ATitle: string) begin Log(SRes(@SLogNotYet, [ATitle])); end, Self);
  RegisterApiCommands;

  StatusLine := TIdeStatusLine.Create(Self);
  StatusBar := StatusLine.Bar;
  StatusBar.OnContextPopup := StatusContextPopup;
  CodeInsight.Outlines := TOutlineCache.Create;
  Diagnostics.InsightTimer := Vcl.Timers.TTimer.Create(Self);
  Diagnostics.InsightTimer.Interval := 1500;
  Diagnostics.InsightTimer.Enabled := False;
  Diagnostics.InsightTimer.OnTimer := Diagnostics.InsightTick;
  StatusTimer := Vcl.Timers.TTimer.Create(Self);
  StatusTimer.Interval := 200;
  StatusTimer.OnTimer := UpdateStatus;

  LeftDock := TDockHost.Create(Self);
  LeftDock.Name := 'LeftDock';
  LeftDock.Parent := Self;
  LeftDock.DockEdge := deLeft;
  LeftDock.Align := alLeft;
  LeftDock.Width := 260;
  RightDock := TDockHost.Create(Self);
  RightDock.Name := 'RightDock';
  RightDock.Parent := Self;
  RightDock.DockEdge := deRight;
  RightDock.Align := alRight;
  RightDock.Width := 240;
  { all its views hidden at the edge (the inspector layout) or closed: only the edge's tabs left }
  LeftDock.CollapseWhenEmpty := True;
  RightDock.CollapseWhenEmpty := True;
  EditorArea := TPanel.Create(Self);
  EditorArea.Name := 'EditorArea';
  EditorArea.Parent := Self;
  EditorArea.Align := alClient;
  ContextTools := TPanel.Create(Self);
  ContextTools.Name := 'ContextTools';
  ContextTools.Align := alTop;
  ContextTools.Height := 34;
  ContextTools.Visible := False;
  CodeTools := TToolBar.Create(Self);
  CodeTools.Name := 'CodeTools';
  CodeTools.Parent := ContextTools;
  CodeTools.Align := alClient;
  BottomDock := TDockHost.Create(Self);
  BottomDock.Name := 'BottomDock';
  BottomDock.Parent := EditorArea;
  BottomDock.DockEdge := deBottom;
  BottomDock.Docking.CompactTabs := True;
  BottomDock.Align := alBottom;
  BottomDock.Height := 160;
  { Code / Design at the right end of the tools over the editor }
  ViewTabs := TTabSet.Create(Self);
  ViewTabs.Name := 'ViewTabs';
  ViewTabs.Parent := ContextTools;
  ViewTabs.Align := alRight;
  ViewTabs.BaseLine := False;
  ArrangeViewTabs;
  ViewTabs.OnChange := ViewTabChange;

  Tree := TTreeView.Create(Self);
  Tree.ToggleOnNodeClick := False;
  Tree.OnNodeDblClick := TreeNodeDblClick;
  { Delphi's project manager: a bare chevron, then each node's kind as its icon }
  Tree.ExpandGlyphKind := egkChevron;
  Tree.ExpandGlyphGap := 4;
  Tree.ExpandGlyphStrong := True;
  Tabs := TPageControl.Create(Self);
  Tabs.Parent := EditorArea;
  Tabs.Align := alClient;
  Tabs.OnResize := EditorAreaResized;
  { Delphi's file tabs: a close button on the one in front or under the mouse, the list of them, a mark
    on a modified one }
  Tabs.TabCloseStyle := tcsActiveOrHover;
  Tabs.TabPadding := 10;
  Tabs.ShowTabListButton := True;
  Tabs.OnBeforeTabClose := TabBeforeClose;
  Tabs.OnTabChange := EditorTabChanged;
  { the tab menu (d7studio's TabPopup): its own close items, the tab's file compared (Tools > Compare Files: there the
    one in front), then Pages > - the open files, the shown one checked }
  Tabs.TabMenu.AddSeparator;
  TabCompareItem := Tabs.TabMenu.AddItem('', procedure(ASender: TObject) begin CompareTabFile('file.compare'); end);
  TabCompareWithItem := Tabs.TabMenu.AddItem('', procedure(ASender: TObject) begin CompareTabFile('file.compareWith'); end);
  Tabs.TabMenu.AddSeparator;
  TabPagesItem := Tabs.TabMenu.AddSubmenu(SRes(@SMenuPages));
  Tabs.TabMenu.OnPopup := TabMenuPopup;
  InspectorHost := TPanel.Create(Self);
  Instances := TComboBox.Create(Self);
  Instances.Parent := InspectorHost;
  Instances.Align := alTop;
  { inset: flush with the panel's edges its border doubled the title strip's line and the dock's side }
  Instances.AlignWithMargins := True;
  Instances.Margins.SetBounds(3, 3, 3, 0);
  Instances.OnChange := InstancesChange;
  { the property categories Delphi's inspector has (its View > and arranged by category), the rest Miscellaneous }
  for var Entry in ['Action=OnClick,OnDblClick,Action,ModalResult,Default,Cancel',
    'Layout=Left,Top,Width,Height,Align,Anchors,Constraints,AutoSize,Margins,Padding,AlignWithMargins,ClientSize,ClientWidth,ClientHeight,Bounds,OnResize',
    'Visual=Visible,Caption,Color,Font,Cursor,BorderStyle,FormStyle,Style,StyleClass,Picture,Checked,Text,WindowState,Position',
    'Input=Enabled,TabStop,TabOrder,ReadOnly,OnKeyDown,OnKeyUp,OnKeyPress,OnMouseDown,OnMouseUp,OnMouseMove,OnMouseEnter,OnMouseLeave,OnMouseWheel,OnEnter,OnExit,OnChange,OnContextPopup',
    'Help and Hints=Hint,ShowHint,HelpContext,HelpKeyword',
    'Linkage=PopupMenu,DataSource,Images'] do
  begin
    var Category := Copy(Entry, 1, Pos('=', Entry) - 1);
    for var PropertyName in Copy(Entry, Pos('=', Entry) + 1, MaxInt).Split([',']) do
      RegisterPropertyCategory(Category, PropertyName);
  end;
  SetDefaultPropertyCategory('Miscellaneous');
  Inspector := TObjectInspector.Create(Self);
  Inspector.Name := 'ObjectInspector';
  Inspector.Parent := InspectorHost;
  Inspector.Align := alClient;
  Inspector.ShowPages := True;
  { Delphi 13's property search }
  Inspector.ShowSearch := True;
  Output := TOutputList.Create(Self);
  Output.ViewStyle := lvsReport;
  Output.HeaderSort := False;
  Output.MultiSelect := True;
  Output.TabStop := True;
  Output.Columns.Add(SRes(@SOutputTime), 88);
  Output.Columns.Add(SRes(@SOutputType), 92);
  Output.Columns.Add(SRes(@SOutputMessage), 640);
  Output.Columns.Add(SRes(@SOutputPlace), 260);
  Output.OnItemDblClick := OutputRowDblClick;
  MessageArea.Errors := TListBox.Create(Self);
  MessageArea.Errors.OnDblClickItem := MessageArea.ErrorDblClick;
  MessageArea.Errors.OnSelect := MessageArea.ErrorSelected;
  Terminal := TTerminal.Create(Self);
  Terminal.ShellPath := GetEnvironmentVariable('ComSpec');

  NewPanel('project', Tree, RightDock);
  NewPanel('inspector', InspectorHost, LeftDock);
  NewPanel('output', Output, BottomDock);
  SetPanelMenu('output', procedure(APopup: TPopupMenu)
    begin
      APopup.AddItem(SRes(@SMenuCopyItem), procedure(ASender: TObject)
        begin
          Output.CopyRows(False);
        end).Enabled := Output.SelectedCount > 0;
      APopup.AddItem(SRes(@SMenuCopyAll), procedure(ASender: TObject)
        begin
          Output.CopyRows(True);
        end).Enabled := Output.Items.Count > 0;
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SOutputClearAll), procedure(ASender: TObject)
        begin
          Output.ClearItems;
        end).Enabled := Output.Items.Count > 0;
    end);
  NewPanel('errors', MessageArea.Errors, BottomDock);
  NewPanel('terminal', Terminal, BottomDock);
  NewPanel('programRun', Runner.Terminal, BottomDock);
  Assistant := TIdeAssistant.Create(Self);
  Assistant.RegisterCommands;
  NewPanel('assistant', Assistant.Terminal, BottomDock);
  SearchResults := TListBox.Create(Self);
  SearchResults.OnDblClickItem := SearchResultDblClick;
  SearchResults.OnPaintItem := SearchResultDraw;
  { the tool bar over the list: both in a panel of their own }
  var SearchBox := TPanel.Create(Self);
  SearchBox.Name := 'SearchBox';
  BuildSearchTools(SearchBox);
  SearchResults.Parent := SearchBox;
  SearchResults.Align := alClient;
  NewPanel('search', SearchBox, BottomDock);
  Bookmarks := TListBox.Create(Self);
  Bookmarks.OnDblClickItem := BookmarkDblClick;
  NewPanel('bookmarks', Bookmarks, BottomDock);
  MacroLibrary.List := TListBox.Create(Self);
  NewPanel('macros', MacroLibrary.List, BottomDock);
  Debugging.CallStack := TListBox.Create(Self);
  Debugging.CallStack.OnDblClickItem := Debugging.CallStackDblClick;
  Debugging.CallStack.OnSelect := Debugging.CallStackSelect;
  NewPanel('callstack', Debugging.CallStack, BottomDock);
  Debugging.LocalVariables := TTreeView.Create(Self);
  Debugging.LocalVariables.ToggleOnNodeClick := False;
  Debugging.LocalVariables.OnNodeExpand := Debugging.DebugNodeExpand;
  NewPanel('locals', Debugging.LocalVariables, BottomDock);
  Debugging.WatchPanel := TPanel.Create(Self);
  Debugging.WatchTabs := TTabSet.Create(Debugging.WatchPanel);
  Debugging.WatchTabs.Parent := Debugging.WatchPanel;
  Debugging.WatchTabs.Align := alBottom;
  Debugging.WatchTabs.Height := 24;
  Debugging.WatchTabs.Position := tbpBottom;
  Debugging.WatchTabs.Items.Add(SRes(@SWatchGroupDefault));
  Debugging.WatchTabs.TabIndex := 0;
  Debugging.WatchTabs.OnChange := Debugging.WatchTabChange;
  Debugging.Watches := TTreeView.Create(Debugging.WatchPanel);
  Debugging.Watches.ToggleOnNodeClick := False;
  Debugging.Watches.Parent := Debugging.WatchPanel;
  Debugging.Watches.Align := alClient;
  Debugging.Watches.OnNodeExpand := Debugging.DebugNodeExpand;
  Debugging.Watches.OnNodeDblClick := Debugging.WatchNodeDblClick;
  NewPanel('watches', Debugging.WatchPanel, BottomDock);
  Debugging.WatchGroups := TStringList.Create;
  Debugging.WatchExpressions := TStringList.Create;
  Debugging.BreakpointConditions := TStringList.Create;
  Debugging.BreakpointExtras := TStringList.Create;
  Debugging.ModuleBreakpoints := TStringList.Create;
  Debugging.DisabledWatches := TStringList.Create;
  Debugging.ThreadNames := TStringList.Create;
  Debugging.DisabledWatches.CaseSensitive := True;
  Debugging.ModuleBreakpoints.CaseSensitive := False;
  Debugging.DisabledBreakpoints := TStringList.Create;
  Debugging.BreakpointList := TListBox.Create(Self);
  Debugging.BreakpointList.OnDblClickItem := Debugging.BreakpointDblClick;
  { a box per breakpoint: on or off (Delphi's breakpoint list) }
  Debugging.BreakpointList.ShowCheckBoxes := True;
  Debugging.BreakpointList.OnCheckClick := Debugging.BreakpointCheckClick;
  NewPanel('breakpoints', Debugging.BreakpointList, BottomDock);
  Git.GitPanel := TPanel.Create(Self);
  var GitBar := TPanel.Create(Git.GitPanel);
  GitBar.Parent := Git.GitPanel;
  GitBar.Align := alTop;
  GitBar.Height := 32;
  var CommitButton := TButton.Create(GitBar);
  CommitButton.Parent := GitBar;
  CommitButton.Caption := SRes(@SGitCommit);
  CommitButton.SetBounds(4, 3, 96, 26);
  CommitButton.OnClick := Git.GitCommitClick;
  var RefreshButton := TButton.Create(GitBar);
  RefreshButton.Parent := GitBar;
  RefreshButton.Caption := SRes(@SGitRefresh);
  RefreshButton.SetBounds(104, 3, 96, 26);
  RefreshButton.OnClick := Git.GitRefreshClick;
  Git.GitList := TListBox.Create(Git.GitPanel);
  Git.GitList.Parent := Git.GitPanel;
  Git.GitList.Align := alClient;
  Git.GitList.ShowCheckBoxes := True;
  Git.GitList.OnDblClickItem := Git.GitListDblClick;
  NewPanel('changes', Git.GitPanel, BottomDock);
  Git.GitHistoryList := TListBox.Create(Self);
  Git.GitHistoryList.OnDblClickItem := Git.GitHistoryDblClick;
  NewPanel('gitHistory', Git.GitHistoryList, BottomDock);
  SetPanelMenu('gitHistory', procedure(APopup: TPopupMenu)
    begin
      var At := Git.GitHistoryList.SelectedIndex;
      APopup.AddItem(SRes(@SGitShowCommit), procedure(ASender: TObject) begin Git.GitShowCommit(Git.GitHistoryList.SelectedIndex); end).Enabled :=
        At >= 0;
      APopup.AddItem(SRes(@SGitCopyHash), procedure(ASender: TObject)
        begin
          if (Git.GitHistoryList.SelectedIndex >= 0) and (Git.GitHistoryList.SelectedIndex <= High(Git.GitHistoryHashes)) then
            Vcl.Clipbrd.Clipboard.AsText := Git.GitHistoryHashes[Git.GitHistoryList.SelectedIndex];
        end).Enabled := At >= 0;
      APopup.AddSeparator;
      var ForFile := APopup.AddItem(SRes(@SGitFileHistory), procedure(ASender: TObject)
        begin
          if Tabs.ActivePage <> nil then
            Git.RefreshGitHistory(Tabs.ActivePage.Hint);
        end);
      ForFile.RadioItem := True;
      ForFile.Checked := Git.GitHistoryFile <> '';
      ForFile.Enabled := Tabs.ActivePage <> nil;
      var ForAll := APopup.AddItem(SRes(@SGitAllHistory), procedure(ASender: TObject) begin Git.RefreshGitHistory; end);
      ForAll.RadioItem := True;
      ForAll.Checked := Git.GitHistoryFile = '';
    end);
  var PendingPanel := TPanel.Create(Self);
  var PendingBar := TPanel.Create(PendingPanel);
  PendingBar.Parent := PendingPanel;
  PendingBar.Align := alTop;
  PendingBar.Height := 32;
  var ApplyButton := TButton.Create(PendingBar);
  ApplyButton.Parent := PendingBar;
  ApplyButton.Caption := SRes(@SRefactorApply);
  ApplyButton.SetBounds(4, 3, 96, 26);
  ApplyButton.OnClick := PendingApplyClick;
  PendingTree := TTreeView.Create(PendingPanel);
  PendingTree.ToggleOnNodeClick := False;
  PendingTree.Parent := PendingPanel;
  PendingTree.Align := alClient;
  PendingTree.ShowCheckBoxes := True;
  PendingTree.OnNodeDblClick := PendingNodeDblClick;
  NewPanel('refactorings', PendingPanel, BottomDock);
  SetPanelMenu('refactorings', procedure(APopup: TPopupMenu)
    begin
      APopup.AddItem(SRes(@SRefactorApply), procedure(ASender: TObject) begin ApplyPendingEdits; end).Enabled :=
        Length(PendingEdits) > 0;
      APopup.AddItem(SRes(@SRefactorDiscard), procedure(ASender: TObject) begin DiscardPendingEdits; end).Enabled :=
        Length(PendingEdits) > 0;
      { a word of Correct Terms (or its heading): not to be checked }
      var Node := PendingTree.SelectedNode;
      if (TermFiles = nil) or (Node = nil) then
        Exit;
      var IsHeading := Node.Parent = nil;
      if IsHeading and (Node.Children.Count > 0) then
        Node := Node.Children[0];
      if (Node.Tag < 0) or (Node.Tag > High(PendingEdits)) then
        Exit;
      var Edit := PendingEdits[Node.Tag];
      APopup.AddSeparator;
      APopup.AddItem(SRes(@STermIgnoreProject, [Edit.Word]), procedure(ASender: TObject)
        begin
          IgnoreTerm(Self, Edit.FileName, Edit.Word, True);
        end);
      APopup.AddItem(SRes(@STermIgnoreUser, [Edit.Word]), procedure(ASender: TObject)
        begin
          IgnoreTerm(Self, Edit.FileName, Edit.Word, False);
        end);
      if not IsHeading and not SameText(ExtractFileExt(Edit.FileName), '.lang') then
        APopup.AddItem(SRes(@STermIgnoreHere), procedure(ASender: TObject)
          begin
            IgnoreTermHere(Self, Edit.FileName, Edit.Line0 + 1);
          end);
    end);
  HelpArea.HelpHost := TPanel.Create(Self);
  NewPanel('help', HelpArea.HelpHost, BottomDock);
  DataPanel := TPanel.Create(Self);
  DataRows := TMemo.Create(DataPanel);
  DataRows.Parent := DataPanel;
  DataRows.Align := alBottom;
  DataRows.Height := 220;
  DataRows.ReadOnly := True;
  DataTree := TTreeView.Create(DataPanel);
  DataTree.ToggleOnNodeClick := False;
  DataTree.Parent := DataPanel;
  DataTree.Align := alClient;
  DataTree.OnNodeDblClick := procedure(ANode: TTreeNode) begin if Assigned(ANode) then ShowDataRows(ANode.Hint); end;
  NewPanel('dataExplorer', DataPanel, RightDock);
  NewPanel('tests', Testing.BuildPanel(Self), RightDock);
  { Test Explorer: Run All, Run Failed, Run Selected, Refresh }
  SetPanelMenu('tests', procedure(APopup: TPopupMenu)
    begin
      APopup.AddItem(SRes(@STestsRunAll), procedure(ASender: TObject) begin Testing.RunTests(''); end);
      APopup.AddItem(SRes(@STestsRunFailed), procedure(ASender: TObject)
        begin
          Testing.RunFailed;
        end).Enabled := Testing.FailedTestNames <> '';
      APopup.AddItem(SRes(@STestsRunSelected), procedure(ASender: TObject)
        begin
          if Testing.SelectedTestNames <> '' then
            Testing.RunTests(Testing.SelectedTestNames);
        end).Enabled := Testing.SelectedTestNames <> '';
      APopup.AddItem(SRes(@STestsDebugSelected), procedure(ASender: TObject)
        begin
          if Testing.SelectedTestNames <> '' then
            Testing.DebugTest(Testing.SelectedTestNames);
        end).Enabled := (Testing.SelectedTestNames <> '') and not Debugging.DebugRunning;
      APopup.AddSeparator;
      APopup.AddItem(SRes(@STestsCoverage), procedure(ASender: TObject) begin Testing.RunTestsCovered; end);
      APopup.AddItem(SRes(@STestsCoverageClear), procedure(ASender: TObject)
        begin
          Testing.CoverageLines.Clear;
          for var Index := 0 to Tabs.PageCount - 1 do
            Tabs.Pages[Index].Invalidate;
        end).Enabled := Testing.CoverageLines.Count > 0;
      APopup.AddSeparator;
      APopup.AddItem(SRes(@STestsRefresh), procedure(ASender: TObject) begin Testing.RefreshTests; end);
    end);
  ToDoList := TListBox.Create(Self);
  ToDoList.OnDblClickItem := ToDoDblClick;
  NewPanel('todo', ToDoList, BottomDock);
  Debugging.EventLog := TListBox.Create(Self);
  NewPanel('events', Debugging.EventLog, BottomDock);
  ProgramLog.Viewer := TLogViewer.Create(Self);
  { the program's entries only (its pipe's), not the IDE's own }
  ProgramLog.Viewer.UnsubscribeFromLog;
  NewPanel('programLog', ProgramLog.Viewer, BottomDock);
  { a program run from here connected: said, and its log in front }
  ProgramLog.OnConnected := procedure(AApp: string; AProcessId: Integer)
    begin
      Log(SRes(@SProgramLogConnected, [AApp, AProcessId]));
      ShowBottomPanel('programLog');
    end;
  Debugging.ThreadList := TListBox.Create(Self);
  Debugging.ThreadList.OnSelect := Debugging.ThreadSelect;
  NewPanel('threads', Debugging.ThreadList, BottomDock);
  Debugging.ModuleList := TListBox.Create(Self);
  NewPanel('modules', Debugging.ModuleList, BottomDock);
  LeakTree := TTreeView.Create(Self);
  LeakTree.ToggleOnNodeClick := False;
  LeakTree.OnNodeDblClick := LeakNodeDblClick;
  NewPanel('leaks', LeakTree, BottomDock);
  Debugging.CpuList := TListBox.Create(Self);
  Debugging.CpuList.Font.Name := 'Consolas';
  NewPanel('cpu', Debugging.CpuList, BottomDock);
  Debugging.DebugValues := TStringList.Create;
  Debugging.DebugBreakpoints := TStringList.Create;
  Debugging.DebugBreakpoints.CaseSensitive := False;
  Debugging.DebugEvents := TThreadList.Create;
  Debugging.DebugTimer := Vcl.Timers.TTimer.Create(Self);
  Debugging.DebugTimer.Interval := 50;
  Debugging.DebugTimer.OnTimer := Debugging.DebugTick;
  Debugging.DebugTimer.Enabled := True;
  Structure := TTreeView.Create(Self);
  Structure.ToggleOnNodeClick := False;
  Structure.Name := 'StructureTree';
  Palette := TIdeToolPalette.Create(Self);
  Palette.Name := 'ToolPalette';
  NewPanel('structure', Structure, LeftDock);
  ClassTree := TTreeView.Create(Self);
  ClassTree.ToggleOnNodeClick := False;
  ClassTree.OnNodeDblClick := ClassTreeDblClick;
  NewPanel('classes', ClassTree, LeftDock);
  CodeInsight.HierarchyTree := TTreeView.Create(Self);
  CodeInsight.HierarchyTree.ToggleOnNodeClick := False;
  CodeInsight.HierarchyTree.OnNodeDblClick := ClassTreeDblClick;
  NewPanel('hierarchy', CodeInsight.HierarchyTree, BottomDock);
  { the call hierarchy's two ways: callers, callees }
  SetPanelMenu('hierarchy', procedure(APopup: TPopupMenu)
    begin
      if CodeInsight.HierarchyRoutine = '' then
        Exit;
      var Callers := APopup.AddItem(SRes(@SHierarchyCallers), procedure(ASender: TObject) begin CodeInsight.ShowCallHierarchy(CodeInsight.HierarchyRoutine); end);
      Callers.RadioItem := True;
      Callers.Checked := not CodeInsight.HierarchyCallees;
      var Callees := APopup.AddItem(SRes(@SHierarchyCallees),
        procedure(ASender: TObject) begin CodeInsight.ShowCallHierarchy(CodeInsight.HierarchyRoutine, True); end);
      Callees.RadioItem := True;
      Callees.Checked := CodeInsight.HierarchyCallees;
    end);
  Positioner := TFormPositioner.Create(Self);
  Positioner.OnChanged := procedure(ASender: TObject)
    begin
      if Assigned(FormDesigner.ActiveDesign) then
      begin
        FormDesigner.ActiveDesign.Designer.Modified;
        Inspector.UpdateProperties;
      end;
    end;
  NewPanel('positioner', Positioner, RightDock);
  var FilesPanel := TPanel.Create(Self);
  FileFilter := TEdit.Create(FilesPanel);
  FileFilter.Parent := FilesPanel;
  FileFilter.Align := alTop;
  { a gap under a filter box: its border and the list's side by side read as one thick line }
  FileFilter.AlignWithMargins := True;
  { inset all round: flush with the panel's edges its border doubled the panel's lines }
  FileFilter.Margins.SetBounds(3, 3, 3, 3);
  FileFilter.SearchIcon := True;
  FileFilter.OnChange := FileFilterChange;
  FileTree := TTreeView.Create(FilesPanel);
  FileTree.ToggleOnNodeClick := False;
  FileTree.Name := 'FileTree';
  FileTree.Parent := FilesPanel;
  FileTree.Align := alClient;
  FileTree.OnNodeDblClick := FileTreeDblClick;
  { a file or folder dragged out to Windows Explorer or another program (the shell's drag); one moved away goes }
  FileTree.OnNodeDragOut := procedure(ANode: TTreeNode)
    begin
      if (ANode = nil) or (ANode.Hint = '') then
        Exit;
      if DragFilesOut([ANode.Hint]) = DROPEFFECT_MOVE then
        RefreshFileExplorer;
    end;
  NewPanel('files', FilesPanel, RightDock);
  CodeInsight.MetricsTree := TTreeView.Create(Self);
  CodeInsight.MetricsTree.ToggleOnNodeClick := False;
  CodeInsight.MetricsTree.OnNodeDblClick := ClassTreeDblClick;
  NewPanel('metrics', CodeInsight.MetricsTree, BottomDock);
  Runner.ProfileTree := TTreeView.Create(Self);
  Runner.ProfileTree.ToggleOnNodeClick := False;
  Runner.ProfileTree.OnNodeDblClick := ClassTreeDblClick;
  Runner.ProfileEvents := TStringList.Create;
  NewPanel('profiler', Runner.ProfileTree, BottomDock);
  DiagTools := TDiagTools.Create(Self);
  NewPanel('diagnostics', DiagTools.Panel, BottomDock);
  HeapSnapshots := THeapSnapshots.Create(Self);
  HeapSnapshots.ProcessId := function: Cardinal
    begin
      Result := if DiagTools.Sampler.Attached then DiagTools.Sampler.ProcessId else 0;
    end;
  HeapSnapshots.ReportFile := function: string
    begin
      Result := LeakReport;
    end;
  HeapSnapshots.DebuggerStopped := function: Boolean
    begin
      Result := Debugging.DebugRunning and Debugging.DebugPaused;
    end;
  HeapSnapshots.DebuggerSnapshot := function: string
    begin
      var Id := 'heap:' + IntToStr(GetTickCount64);
      var Answer := ParseJsonObject(Debugging.DebugAnswer('{"cmd":"heap","id":"' + Id + '"}', Id, 20000));
      if Answer = nil then
        Exit('no answer');
      try
        Result := if Answer.B['ok'] then '' else Answer.S['error'];
      finally
        Answer.Free;
      end;
    end;
  HeapSnapshots.OnMessage := procedure(AText: string)
    begin
      Log(AText);
    end;
  HeapSnapshots.ResolveFrames := function(AFrames: TArray<string>): TArray<string>
    begin
      Result := WhereFrames(LeakProgram, AFrames);
    end;
  HeapSnapshots.ProjectFolder := function: string
    begin
      Result := FFolder;
    end;
  { a group's or a frame's place opened, as the Memory Leaks view's }
  HeapSnapshots.Tree.OnNodeDblClick := LeakNodeDblClick;
  NewPanel('heapSnapshots', HeapSnapshots.Panel, BottomDock);
  SetPanelMenu('metrics', procedure(APopup: TPopupMenu)
    begin
      var Outside := APopup.AddItem(SRes(@SMetricsOutsideOnly), procedure(ASender: TObject)
        begin
          CodeInsight.MetricsOutsideOnly := not CodeInsight.MetricsOutsideOnly;
          CodeInsight.RefreshMetrics;
        end);
      Outside.Checked := CodeInsight.MetricsOutsideOnly;
      APopup.AddItem(SRes(@SMetricsExport), procedure(ASender: TObject) begin CodeInsight.ExportMetrics; end).Enabled :=
        Length(CodeInsight.MetricsRows) > 1;
    end);
  ProjectArea.DependencyTree := TTreeView.Create(Self);
  ProjectArea.DependencyTree.ToggleOnNodeClick := False;
  ProjectArea.DependencyTree.OnNodeDblClick := FileTreeDblClick;
  NewPanel('dependencies', ProjectArea.DependencyTree, RightDock);
  { the palette under its search box }
  var PalettePanel := TPanel.Create(Self);
  var PaletteTop := TPanel.Create(PalettePanel);
  PaletteTop.Parent := PalettePanel;
  PaletteTop.Align := alTop;
  PaletteArrow := TSpeedButton.Create(PalettePanel);
  PaletteArrow.Parent := PaletteTop;
  PaletteArrow.Align := alLeft;
  PaletteArrow.AlignWithMargins := True;
  PaletteArrow.Margins.SetBounds(3, 3, 0, 3);
  PaletteArrow.IconName := 'cursor';
  PaletteArrow.Hint := SRes(@SPaletteArrow);
  PaletteArrow.ShowHint := True;
  PaletteArrow.GroupIndex := 1;
  PaletteArrow.AllowAllUp := True;
  PaletteArrow.Down := True;
  PaletteArrow.OnClick := FormDesigner.PalettePointer;
  PaletteFilter := TEdit.Create(PalettePanel);
  PaletteFilter.Parent := PaletteTop;
  PaletteTop.Height := PaletteFilter.Height + 6;
  PaletteArrow.Width := PaletteFilter.Height;
  PaletteFilter.Align := alClient;
  PaletteFilter.AlignWithMargins := True;
  PaletteFilter.Margins.SetBounds(3, 3, 3, 3);
  PaletteFilter.SearchIcon := True;
  { Enter places the chosen component, Esc empties the search: the list's, not the dialog's }
  PaletteFilter.SpecialKeys := [eskReturn, eskEscape];
  PaletteFilter.OnChange := PaletteFilterChange;
  PaletteFilter.OnKeyDown := PaletteFilterKeyDown;
  Palette.Parent := PalettePanel;
  Palette.Align := alClient;
  Palette.FilterLine := False;
  Palette.OnFilterChange := PaletteFiltered;
  NewPanel('palette', PalettePanel, RightDock);
  Palette.OnPlace := FormDesigner.PalettePlace;
  Palette.OnPick := FormDesigner.PalettePick;
  Palette.OnPointer := FormDesigner.PalettePointer;
  Palette.OnMenu := FormDesigner.PaletteMenu;
  Palette.OnDrop := FormDesigner.PaletteDrop;
  Palette.OnTemplate := FormDesigner.PaletteTemplate;
  Palette.IsNonVisualTemplate := FormDesigner.IsNonVisualTemplate;
  Palette.Enabled := False;
  PaletteFilter.Enabled := False;
  PaletteArrow.Enabled := False;
  SetListPanelMenus;
  SetPanelMenu('palette', procedure(APopup: TPopupMenu)
    begin
      BuildPaletteMenu(APopup);
    end);
  Inspector.OnEventDblClick := InspectorEventDblClick;
  Inspector.OnGetEditorClass := InspectorEditorClass;
  Inspector.OnValueChanged := InspectorValueChanged;
  Structure.OnNodeSelected := StructureSelected;
  LoadPlatformDesignPackages;
  StartupStep(SRes(@SSplashPalette));
  FormDesigner.FillPalette;
  TemplatesFolder := ExtractFilePath(RecentFile) + 'templates';
  RepositoryFolder := ExtractFilePath(RecentFile) + 'repository';
  ShippedRepository := ExtractFilePath(ParamStr(0)) + 'data\repository';
  DefaultProjectFolder := ExtractFilePath(RecentFile) + 'defaultproject';
  AutoRecoverFolder := ExtractFilePath(RecentFile) + 'autorecover';
  { a test run starts without the user's templates (as without their options) }
  if not Vcl.Base.Forms.Application.Unattended then
  begin
    FormDesigner.LoadComponentTemplates;
    LoadTemplateLibraries;
  end;

  { Delphi's layout: left the structure over the object inspector, the editors
    in the middle, right the projects over the tool palette, the messages below }
  LeftDock.Docking.AddFirstPanel('inspector');
  LeftDock.Docking.DockPanel('inspector', daTop, 'structure');
  LeftDock.Docking.DockPanel('structure', daCenter, 'classes');
  LeftDock.Docking.Layout.FindLeafOf('structure').Size := TDockSize.Pixel(200);
  RightDock.Docking.AddFirstPanel('project');
  RightDock.Docking.DockPanel('project', daBottom, 'palette');
  { the file explorer: a tab beside the project manager (Delphi keeps such views together) }
  RightDock.Docking.DockPanel('project', daCenter, 'files');
  RightDock.Docking.DockPanel('project', daCenter, 'dependencies');
  RightDock.Docking.DockPanel('project', daCenter, 'dataExplorer');
  RightDock.Docking.DockPanel('project', daCenter, 'tests');
  { the project manager in front of its group (the tab docked last would be) }
  RightDock.Docking.ShowPanel('project');
  RightDock.Docking.DockPanel('palette', daCenter, 'positioner');
  { the palette stays in front (the positioner is a tab behind it) }
  RightDock.Docking.ShowPanel('palette');
  RightDock.Docking.Layout.FindLeafOf('palette').Size := TDockSize.Pixel(300);
  BottomDock.Docking.AddFirstPanel('output');
  BottomDock.Docking.DockPanel('output', daCenter, 'errors');
  BottomDock.Docking.DockPanel('output', daCenter, 'terminal');
  BottomDock.Docking.DockPanel('output', daCenter, 'programRun');
  BottomDock.Docking.DockPanel('output', daCenter, 'assistant');
  BottomDock.Docking.DockPanel('output', daCenter, 'search');
  BottomDock.Docking.DockPanel('output', daCenter, 'refactorings');
  BottomDock.Docking.DockPanel('output', daCenter, 'bookmarks');
  BottomDock.Docking.DockPanel('output', daCenter, 'callstack');
  BottomDock.Docking.DockPanel('output', daCenter, 'locals');
  BottomDock.Docking.DockPanel('output', daCenter, 'watches');
  BottomDock.Docking.DockPanel('output', daCenter, 'breakpoints');
  BottomDock.Docking.DockPanel('output', daCenter, 'changes');
  BottomDock.Docking.DockPanel('output', daCenter, 'gitHistory');
  BottomDock.Docking.DockPanel('output', daCenter, 'todo');
  BottomDock.Docking.DockPanel('output', daCenter, 'events');
  BottomDock.Docking.DockPanel('output', daCenter, 'programLog');
  BottomDock.Docking.DockPanel('output', daCenter, 'threads');
  BottomDock.Docking.DockPanel('output', daCenter, 'modules');
  BottomDock.Docking.DockPanel('output', daCenter, 'leaks');
  BottomDock.Docking.DockPanel('output', daCenter, 'metrics');
  BottomDock.Docking.DockPanel('output', daCenter, 'profiler');
  BottomDock.Docking.DockPanel('output', daCenter, 'diagnostics');
  BottomDock.Docking.DockPanel('output', daCenter, 'heapSnapshots');
  BottomDock.Docking.DockPanel('output', daCenter, 'hierarchy');
  BottomDock.Docking.DockPanel('output', daCenter, 'cpu');
  BottomDock.Docking.DockPanel('output', daCenter, 'help');
  LeftDock.Docking.Relayout;
  RightDock.Docking.Relayout;
  BottomDock.Docking.Relayout;
  { Delphi's in front: the structure, the messages }
  LeftDock.Docking.ShowPanel('structure');
  BottomDock.Docking.ShowPanel('output');
  { Default Layout's (and the inspector layout's start): the layout as made here, before a desktop is put back }
  Desktops.DefaultDesktop := Desktops.DesktopText;
  ApplyTabLook(Self);
  ApplyLanguage;
  RegisterLanguageObserver(ApplyLanguage);
  { files dragged in from Explorer (WM_DROPFILES): onto the project manager added to the project, elsewhere opened }
  Win32.UI.Shell.DragAcceptFiles(Handle, True);
  Vcl.Base.Forms.Application.OnMessage := ApplicationMessage;
  { the panels take what is typed into them when they are left; a command of the IDE does not wait for that }
  Vcl.Base.Forms.Application.FinishBeforeCommands := False;
end;

{ a menu item's click that hands AValue to AAction: made in a call of its own, so items made in a loop each keep
  their own value (a closure in the loop body would share the loop's variable - every item the last one) }
function ClickWith(const AValue: string; const AAction: TProc<string>): TMenuClickEvent;
begin
  Result := procedure(ASender: TObject) begin AAction(AValue); end;
end;

function ClickWithObject(AValue: TObject; const AAction: TProc<TObject>): TMenuClickEvent;
begin
  Result := procedure(ASender: TObject) begin AAction(AValue); end;
end;

function MenuClickOf(const AId: string): TMenuClickEvent;
begin
  Result := procedure(ASender: TObject) begin RunCommandFromScreen(AId); end;
end;

{ a file in a ';' list of files (Options.DisabledPackages) }
function PackageListed(const AList, AFileName: string): Boolean;
begin
  Result := False;
  for var Listed in AList.Split([';']) do
    if SameText(Listed, AFileName) then
      Exit(True);
end;

function ExpertsFolder: string;
begin
  Result := ExtractFilePath(ParamStr(0)) + 'experts\';
end;

{ one of the IDE's experts: on the packages' list always, turned off but not removed }
function IsExpertFile(const AFileName: string): Boolean;
begin
  Result := AFileName.StartsWith(ExpertsFolder, True);
end;

function TIdeShell.ExpertFiles: TArray<string>;
begin
  Result := nil;
  if not DirectoryExists(ExpertsFolder) then
    Exit;
  for var Folder in TDirectory.GetDirectories(ExpertsFolder) do
    Result := Result + TDirectory.GetFiles(Folder, '*.fpl');
  TArray.Sort<string>(Result);
end;

procedure TIdeShell.LoadPlugins;
begin
  IdeLanguage := function: string begin Result := CurrentLangCode; end;
  for var Expert in ExpertFiles do
    if not PackageListed(Options.DisabledPackages, Expert) then
    begin
      var Failure := InstallDesignPackage(Expert);
      if Failure <> '' then
      begin
        Log(ExtractFileName(Expert) + ': ' + Failure, okError);
        { in Component > Install Packages, with the reason }
        KeepWaiting(Expert, Failure);
      end;
    end;
  var Folder := ExtractFilePath(ParamStr(0)) + 'plugins';
  if not DirectoryExists(Folder) then
    Exit;
  for var Plugin in TDirectory.GetFiles(Folder, '*.dll') do
    try
      StartupStep(Format(SRes(@SSplashPlugin), [ExtractFileName(Plugin)]));
      LoadIdePlugin(Plugin);
    except
      on E: Exception do
        Log(E.Message, okError);
    end;
end;

type
  TToolButtonHolder = class(TComponent)
  public
    Action: TProc;
    procedure Click(Sender: TObject);
  end;
  TToolListHolder = class(TComponent)
  public
    List: TListBox;
    Show: TProc<Integer>;
    procedure Changed(Sender: TObject; AIndex: Integer);
  end;

procedure TToolButtonHolder.Click(Sender: TObject);
begin
  Action();
end;

procedure TToolListHolder.Changed(Sender: TObject; AIndex: Integer);
begin
  Show(AIndex);
end;

function ExternalToolTitle(AShell: TIdeShell; AIndex: Integer): TCommandText;
begin
  Result := function: string
    begin
      Result := if AIndex <= High(AShell.ExternalTools) then AShell.ExternalTools[AIndex].Title else '';
    end;
end;

function ExternalToolRun(AShell: TIdeShell; AIndex: Integer): TCommandHandler;
begin
  Result := procedure(ACall: TCommandCall) begin AShell.RunExternalTool(AIndex); end;
end;

function DesktopItemTitle(AShell: TIdeShell; AIndex: Integer): TCommandText;
begin
  Result := function: string
    begin
      var Names := AShell.Desktops.SavedDesktops;
      Result := if AIndex <= High(Names) then Names[AIndex] else '';
    end;
end;

function DesktopItemRun(AShell: TIdeShell; AIndex: Integer): TCommandHandler;
begin
  Result := procedure(ACall: TCommandCall)
    begin
      var Names := AShell.Desktops.SavedDesktops;
      if AIndex <= High(Names) then
        AShell.Desktops.LoadDesktop(Names[AIndex]);
    end;
end;

procedure EmitEvent(const AName: string; const APairs: array of const);
begin
  var Data := JsonObjectOf(APairs);
  try
    PublishEvent(AName, Data.ToJSON(True));
  finally
    Data.Free;
  end;
end;

{ a command of the menus or the tool bar (an action a user picks), not one only the open API calls (menu.hot,
  ide.openFile): action.executed is told for these }
function IsActionCommand(const AId: string): Boolean;
begin
  for var Entry in MenuEntries do
    if Entry.Id = AId then
      Exit(True);

  for var Tool in ToolEntries do
    if Tool.Id = AId then
      Exit(True);

  Result := False;
end;

function ToolButtonHandler(const AAction: TProc): TNotifyEvent;
begin
  var Holder := TToolButtonHolder.Create(Application);
  Holder.Action := AAction;
  Result := Holder.Click;
end;

function NewListTools(AParent: TControl): TToolBar;
begin
  Result := TToolBar.Create(AParent);
  Result.Parent := AParent;
  Result.Height := 30;
  Result.ShowHint := True;
end;

function AddListTool(ATools: TToolBar; const AIcon, ACaption: string; const AAction: TProc): TToolItem;
begin
  Result := ATools.AddButton(AIcon, AAction);
  Result.Hint := PlainCaption(ACaption).TrimRight(['.']);
end;

function NewNameList(AOwner: TComponent; AParent: TWinControl; const AColumn: string; AWidth: Integer): TListView;
begin
  Result := TListView.Create(AOwner);
  Result.Parent := AParent;
  Result.ViewStyle := lvsReport;
  Result.HeaderSort := False;
  Result.Columns.Add(AColumn, AWidth);
end;

function NewBrowseEdit(AOwner: TComponent; AParent: TWinControl; const AText: string; const AAction: TProc): TButtonEdit;
begin
  Result := TButtonEdit.Create(AOwner);
  Result.Parent := AParent;
  Result.Text := AText;
  var Browse := Result.Buttons.Add('folder-open', bpRight);
  Browse.Hint := SRes(@SBrowseButton);
  Browse.AccessibleName := SRes(@SBrowseButton);
  Browse.AutomationId := 'Browse';
  Browse.OnClick := ToolButtonHandler(AAction);
end;

function ToolListChangeHandler(AList: TListBox; const AShow: TProc<Integer>): TListBoxItemEvent;
begin
  var Holder := TToolListHolder.Create(AList);
  Holder.List := AList;
  Holder.Show := AShow;
  Result := Holder.Changed;
end;

{ a file's encoding as editors name it (below) }

procedure TIdeShell.RegisterBookmarkCommands(ANumber: Integer);
begin
  var Number := ANumber;
  RegisterCommand('editor.bookmark.toggle.' + IntToStr(Number),
    function: string begin Result := Format(SRes(@SMenuBookmarkN), [Number]); end,
    procedure(ACall: TCommandCall)
    begin
      if Assigned(ActiveEditor) then
      begin
        ActiveEditor.ToggleBookmarkSlot(Number);
        RefreshBookmarks;
      end;
    end, 'editor', '', '', '', Self);
  RegisterCommand('editor.bookmark.goto.' + IntToStr(Number),
    function: string begin Result := Format(SRes(@SMenuBookmarkN), [Number]); end,
    procedure(ACall: TCommandCall)
    begin
      if Assigned(ActiveEditor) then
        ActiveEditor.GoToBookmarkSlot(Number);
    end, 'editor', '', '', '', Self);
end;

{ the line ending most of the editor's lines have; AMixed: not all the same, AAny: a line ends at all }
function LineEndingOf(AEditor: TCodeEditor; out AMixed, AAny: Boolean): TTextEditorLineBreak;
begin
  var CRLFs := 0;
  var LFs := 0;
  var CRs := 0;
  for var Index := 0 to AEditor.Lines.Count - 1 do
  begin
    var Flags := AEditor.Lines.Flags[Index];
    if (sfLineBreakCR in Flags) and (sfLineBreakLF in Flags) then
      Inc(CRLFs)
    else if sfLineBreakLF in Flags then
      Inc(LFs)
    else if sfLineBreakCR in Flags then
      Inc(CRs);
  end;
  AAny := CRLFs + LFs + CRs > 0;
  AMixed := Ord(CRLFs > 0) + Ord(LFs > 0) + Ord(CRs > 0) > 1;
  Result := if not AAny then AEditor.Lines.LineBreak else if (LFs > CRLFs) and (LFs >= CRs) then lbLF
    else if (CRs > CRLFs) and (CRs > LFs) then lbCR else lbCRLF;
end;

function LineEndText(ABreak: TTextEditorLineBreak): string;
begin
  Result := case ABreak of lbLF: string(#10); lbCR: string(#13); else string(#13#10);
end;

function LineEndingName(ABreak: TTextEditorLineBreak): string;
begin
  Result := case ABreak of lbLF: 'LF'; lbCR: 'CR'; else 'CRLF';
end;

{ every line of the editor ending in ABreak, the new ones too }
procedure SetLineEnding(AEditor: TCodeEditor; ABreak: TTextEditorLineBreak);
begin
  AEditor.Lines.SetLineBreakFlags(ABreak);
  AEditor.Lines.LineBreak := ABreak;
end;

procedure TIdeShell.WriteSourceFile(const AFileName, AText: string);
begin
  TFile.WriteAllText(AFileName, if Options.NewLineEnding = 'lf' then AText.Replace(#13#10, #10) else AText, TEncoding.UTF8);
end;

procedure TIdeShell.RegisterLineEndingCommand(AIndex: Integer);
begin
  var Which: TTextEditorLineBreak := if AIndex = 1 then lbLF else lbCRLF;
  RegisterCommand('editor.lineEnding.' + LowerCase(LineEndingName(Which)),
    function: string
    begin
      var Mixed, Any: Boolean;
      var Current := if Assigned(ActiveEditor) then LineEndingOf(ActiveEditor, Mixed, Any) else lbCR;
      Result := (if Assigned(ActiveEditor) and not Mixed and (Current = Which) then #$2713 + ' ' else '') + LineEndingName(Which);
    end,
    procedure(ACall: TCommandCall)
    begin
      if ActiveEditor = nil then
        Exit;
      SetLineEnding(ActiveEditor, Which);
      ActiveEditor.Modified := True;
      UpdateStatus(nil);
    end, 'editor', '', '', '', Self);
end;

procedure TIdeShell.RegisterEncodingCommand(AIndex: Integer);
begin
  var Which := AIndex;
  var Key: string := case Which of 0: 'utf8'; 1: 'utf8bom'; 2: 'utf16le'; 3: 'utf16be'; else 'ansi';
  var Shown: string := case Which of 0: 'UTF-8'; 1: 'UTF-8 BOM'; 2: 'UTF-16 LE'; 3: 'UTF-16 BE'; else 'ANSI';
  RegisterCommand('editor.encoding.' + Key,
    function: string
    begin
      var Wanted := Shown;
      var Current := if Assigned(ActiveEditor) then EncodingName(ActiveEditor.Lines.Encoding) else '';
      Result := (if (Current = Wanted) or ((Which = 4) and Current.StartsWith('ANSI')) then #$2713 + ' ' else '') + Wanted;
    end,
    procedure(ACall: TCommandCall)
    begin
      if ActiveEditor = nil then
        Exit;
      ActiveEditor.Lines.Encoding := EncodingOfIndex(Which);
      ActiveEditor.Modified := True;
      UpdateStatus(nil);
    end, 'editor', '', '', '', Self);
  RegisterCommand('editor.reopen.' + Key, function: string begin Result := Shown; end,
    procedure(ACall: TCommandCall)
    begin
      if Assigned(ActiveEditor) and Assigned(Tabs.ActivePage) then
        ReopenWithEncoding(ActiveEditor, Tabs.ActivePage.Hint, Which);
    end, 'editor', '', '', '', Self);
end;

function TIdeShell.EncodingOfIndex(AIndex: Integer): TEncoding;
begin
  Result := case AIndex of
    0: TEncoding.GetEncoding(65001);
    1: TEncoding.UTF8;
    2: TEncoding.Unicode;
    3: TEncoding.BigEndianUnicode;
    { Windows' ANSI code page (TEncoding.ANSI is the RTL's own default: UTF-8) }
    else TEncoding.GetEncoding(Winapi.Windows.GetACP);
end;

function TIdeShell.ReopenWithEncoding(AEditor: TCodeEditor; const AFileName: string; AIndex: Integer): Boolean;
begin
  Result := False;
  if (AEditor = nil) or not FileExists(AFileName) then
    Exit;
  if AEditor.Modified then
  begin
    Log(Format(SRes(@SReopenModified), [ExtractFileName(AFileName)]));
    Exit;
  end;
  var Encoding := EncodingOfIndex(AIndex);
  AEditor.LoadFromFile(AFileName, Encoding);
  AEditor.Lines.Encoding := Encoding;
  AEditor.Modified := False;
  UpdateStatus(nil);
  Result := True;
end;

{ the window in front: the IDE's ('main'), else the control whose window it is (an SC control's message or popup
  window: its class), else '' - another program's }
function ForegroundOwner: string;
begin
  var Front := GetForegroundWindow;
  if Front = Vcl.Base.Forms.Application.MainForm.Handle then
    Exit('main');
  var Process: DWORD := 0;
  GetWindowThreadProcessId(Front, @Process);
  if Process <> GetCurrentProcessId then
    Exit('');
  var Name: array[0..63] of WideChar;
  GetClassNameW(Front, @Name[0], Length(Name));
  Result := string(PWideChar(@Name[0]));
  if Result = 'SC.ControlMessageWindow' then
  begin
    var Owner := TObject(GetWindowLongPtrW(Front, GWLP_USERDATA));
    if Owner is Vcl.Base.Controls.TControl then
      Result := Result + ' of ' + Owner.ClassName + ' ' + Vcl.Base.Controls.TControl(Owner).Name;
  end;
end;

procedure RegisterIdeMcpTools; forward;

{ text in, the property's own type out: a component's name for a reference ('' none), lines for a string list,
  else TypInfo's (numbers, enumerations, sets, text) }
procedure SetDesignedProperty(AForm: TComponent; ATarget: TComponent; const AProperty, AValue: string);
begin
  var Info := GetPropInfo(ATarget, AProperty);
  if (Info = nil) or (Info^.PropType^.Kind <> tkClass) then
  begin
    SetPropValue(ATarget, AProperty, AValue);
    Exit;
  end;

  var Wanted := GetTypeData(Info^.PropType)^.ClassType;
  if Wanted.InheritsFrom(TStrings) then
    TStrings(GetObjectProp(ATarget, Info)).Text := AValue
  else if Wanted.InheritsFrom(TComponent) then
  begin
    var Referenced: TComponent := nil;
    if AValue <> '' then
    begin
      Referenced := AForm.FindComponent(AValue);
      if (Referenced = nil) or not Referenced.InheritsFrom(Wanted) then
        raise Exception.CreateFmt('no %s named %s', [string(Wanted.ClassName), AValue]);
    end;
    SetObjectProp(ATarget, Info, Referenced);
  end
  else
    raise Exception.CreateFmt('%s cannot be set from text', [AProperty]);
end;

procedure TIdeShell.RegisterApiCommands;
begin
  RegisterCommand('ide.state', function: string begin Result := 'IDE state'; end,
    procedure(ACall: TCommandCall)
    begin
      var Files := TJsonArray.Create;
      for var Index := 0 to Tabs.PageCount - 1 do
        Files.Add(Tabs.Pages[Index].Hint);
      for var Open in FormDesigner.Designs do
        Files.Add(Open.FileName);
      var Active := if Assigned(Tabs.ActivePage) then Tabs.ActivePage.Hint else '';
      { the control with the keyboard focus (its class and name): where typing goes }
      var Focused := Vcl.Base.Controls.TWinControl(Self).FocusedControl;
      ACall.ResultDoc := JsonObjectOf(['folder', FFolder, 'files', Files, 'active', Active, 'language', CurrentLangCode,
        'lastBuildOk', LastBuildOk, 'focused', if Assigned(Focused) then string(Focused.ClassName) + ' ' + Focused.Name
        else '', 'focusedText', if Focused is Vcl.Edit.TCustomEdit then Vcl.Edit.TCustomEdit(Focused).Text else '',
        'foreground', ForegroundOwner]);
    end, 'ide', '', '', '', Self);
  RegisterCommand('ide.openFolder', function: string begin Result := 'Open folder'; end,
    procedure(ACall: TCommandCall) begin OpenFolder(ACall.ArgText('path')); end, 'ide', '', '',
    '', Self);
  RegisterCommand('ide.openFile', function: string begin Result := 'Open file'; end,
    procedure(ACall: TCommandCall)
    begin
      var Path := ACall.ArgText('path');
      if not FileExists(Path) then
        raise Exception.CreateFmt('no file %s', [Path]);
      OpenFile(Path);
    end, 'ide', '', '', '', Self);
  RegisterCommand('editor.text', function: string begin Result := 'Editor text'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := ActiveEditor;
      if ACall.HasArg('path') then
        Editor := OpenFile(ACall.ArgText('path'));
      if Editor = nil then
        raise Exception.Create('no editor open');
      ACall.ResultDoc := JsonObjectOf(['path', Tabs.ActivePage.Hint, 'text', Editor.Text, 'modified', Editor.Modified,
        'line', Editor.TextPosition.Line + 1, 'column', Editor.TextPosition.Char]);
    end, 'editor', '', '', '', Self);
  RegisterCommand('editor.setText', function: string begin Result := 'Set editor text'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := ActiveEditor;
      if ACall.HasArg('path') then
        Editor := OpenFile(ACall.ArgText('path'));
      if Editor = nil then
        raise Exception.Create('no editor open');
      Editor.Text := ACall.ArgText('text');
      { as typing: not saved (Autorecover keeps it), Error Insight checks it after the pause }
      Editor.Modified := True;
      EditorChanged(Editor);
    end, 'editor', '', '', '', Self);
  { a declaration's XML doc comment: its parts, written back }
  RegisterCommand('editor.xmlDoc', function: string begin Result := 'The XML doc comment of a declaration'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := ActiveEditor;
      if ACall.HasArg('path') then
        Editor := OpenFile(ACall.ArgText('path'));
      if Editor = nil then
        raise Exception.Create('no editor open');
      var Line := ACall.ArgInt('line', Editor.TextPosition.Line + 1) - 1;
      var Outline := ParseOutline(Editor.Text);
      try
        var Node := XmlDoc.DeclarationAt(Outline, Line);
        var Answer := TJsonObject.Create;
        if Assigned(Node) then
        begin
          var Doc := XmlDoc.ReadDoc(Editor, Node);
          var Names: TArray<string>;
          var HasResult: Boolean;
          XmlDoc.DeclarationParts(Node, Names, HasResult);
          Doc := FitXmlDoc(Doc, Names);
          Answer.S['name'] := Node.Name;
          Answer.I['line'] := Node.Line;
          Answer.S['summary'] := Doc.Summary;
          var Params := Answer.A['params'];
          for var Param in Doc.Params do
            Params.Add(JsonObjectOf(['name', Param.Name, 'text', Param.Text]));
          Answer.S['returns'] := Doc.Returns;
          Answer.B['hasResult'] := HasResult;
          Answer.S['remarks'] := Doc.Remarks;
          Answer.S['others'] := Doc.Others;
        end
        else
          Answer.S['name'] := '';
        ACall.ResultDoc := Answer;
      finally
        Outline.Free;
      end;
    end, 'editor', '', '', '', Self);
  RegisterCommand('editor.setXmlDoc', function: string begin Result := 'Write a declaration''s XML doc comment'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := ActiveEditor;
      if ACall.HasArg('path') then
        Editor := OpenFile(ACall.ArgText('path'));
      if Editor = nil then
        raise Exception.Create('no editor open');
      var Line := ACall.ArgInt('line', Editor.TextPosition.Line + 1) - 1;
      var Outline := ParseOutline(Editor.Text);
      try
        var Node := XmlDoc.DeclarationAt(Outline, Line);
        if Node = nil then
          raise Exception.CreateFmt('no declaration at line %d', [Line + 1]);
        var Names: TArray<string>;
        var HasResult: Boolean;
        XmlDoc.DeclarationParts(Node, Names, HasResult);
        var Doc := FitXmlDoc(XmlDoc.ReadDoc(Editor, Node), Names);
        if ACall.HasArg('summary') then
          Doc.Summary := ACall.ArgText('summary');
        if ACall.HasArg('returns') then
          Doc.Returns := ACall.ArgText('returns');
        if ACall.HasArg('remarks') then
          Doc.Remarks := ACall.ArgText('remarks');
        if ACall.Args.Contains('params') then
        begin
          var Given := ACall.Args.O['params'];
          for var Index := 0 to Given.Count - 1 do
            for var At := 0 to High(Doc.Params) do
              if SameText(Doc.Params[At].Name, Given.Names[Index]) then
                Doc.Params[At].Text := Given.S[Given.Names[Index]];
        end;
        XmlDoc.WriteDoc(Editor, Node, Doc);
      finally
        Outline.Free;
      end;
    end, 'editor', '', '', '', Self);
  { the debugger through the open API (as F5 / F9 do it) }
  RegisterCommand('debug.toggleBreakpoint', function: string begin Result := 'Toggle a breakpoint'; end,
    procedure(ACall: TCommandCall)
    begin
      var Editor := OpenFile(ACall.ArgText('path', ''));
      if Editor = nil then
        raise Exception.Create('no such file');
      Editor.TextPosition := GetPosition(1, ACall.ArgInt('line', 1) - 1);
      Debugging.ToggleBreakpoint;
      var Condition := ACall.ArgText('condition', '');
      if Condition <> '' then
      begin
        var Key := LowerCase(Tabs.ActivePage.Hint) + '|' + IntToStr(ACall.ArgInt('line', 1));
        if Debugging.DebugBreakpoints.IndexOf(Key) >= 0 then
        begin
          Debugging.BreakpointConditions.Values[Key] := Condition;
          Debugging.DebugSend(Debugging.BreakpointCommand(Key));
          Debugging.RefreshBreakpointList;
        end;
      end;
    end, 'debug', '', '', '', Self);
  { Tools > Options at a page (0 Form Designer .. 9 Object Inspector, the tree's order) }
  RegisterCommand('project.optionsPage', function: string begin Result := SRes(@SCmdProjectOptions); end,
    procedure(ACall: TCommandCall)
    begin
      if FFolder <> '' then
        Settings.ProjectOptionsDialogFor(FFolder, SRes(@SProjectOptionsFor, [ExtractFileName(ExcludeTrailingPathDelimiter(FFolder))]),
          ACall.ArgInt('page', 0));
    end, 'project', '', '', '', Self);
  RegisterCommand('ide.optionsPage', function: string begin Result := SRes(@SCmdToolsOptions); end,
    procedure(ACall: TCommandCall) begin Settings.OptionsDialog(ACall.ArgInt('page', 0)); end, 'ide', '', '',
    '', Self);
  { a stopped program's string list in the TStrings visualizer (the locals' and watches' menu item) }
  RegisterCommand('debug.visualize', function: string begin Result := SRes(@SStringsVisualizer); end,
    procedure(ACall: TCommandCall)
    begin
      var Strings: TArray<string>;
      if not Debugging.DebugStrings(ACall.ArgText('expression'), Strings) then
        raise Exception.Create('not a string list, or no program stopped');
      Debugging.ShowStringsVisualizer(ACall.ArgText('expression'));
    end, 'debug', '', '', '', Self);
  { one registration per slot (a closure in the loop would share one variable: every command the last slot) }
  for var Slot := 0 to 9 do
    RegisterBookmarkCommands(Slot);
  RegisterCommand('editor.addToDo', function: string begin Result := SRes(@SMenuAddToDo); end,
    procedure(ACall: TCommandCall)
    begin
      var Text := ACall.ArgText('text', '');
      if (Text = '') and not InputQuery(DialogCaption(SRes(@SMenuAddToDo)), SRes(@SPromptToDo), Text) then
        Exit;
      AddToDo(Text);
    end, 'editor', '', '', '', Self);
  RegisterCommand('git.blameLine', function: string begin Result := SRes(@SGitBlame); end,
    procedure(ACall: TCommandCall)
    begin
      if (ActiveEditor = nil) or (Tabs.ActivePage = nil) then
        Exit;
      var Said := Git.GitBlameLine(Tabs.ActivePage.Hint, ActiveEditor.TextPosition.Line + 1);
      ACall.Result := Said;
      if Said <> '' then
        Log(Said);
    end, 'git', '', '', '', Self);
  { the file's encoding (the editor writes it so when saved): UTF-8, UTF-8 with BOM, UTF-16 LE/BE, ANSI }
  for var EncodingIndex := 0 to 4 do
    RegisterEncodingCommand(EncodingIndex);
  for var LineEndingIndex := 0 to 1 do
    RegisterLineEndingCommand(LineEndingIndex);
  RegisterCommand('editor.foldAll', function: string begin Result := SRes(@SMenuFoldAll); end,
    procedure(ACall: TCommandCall)
    begin
      if Assigned(ActiveEditor) then
        ActiveEditor.FoldAll;
    end, 'editor', '', '', '', Self);
  RegisterCommand('editor.foldCurrent', function: string begin Result := SRes(@SMenuFoldCurrent); end,
    procedure(ACall: TCommandCall) begin FoldCommand('current'); end, 'editor', '', '', '', Self);
  RegisterCommand('editor.unfoldCurrent', function: string begin Result := SRes(@SMenuUnfoldCurrent); end,
    procedure(ACall: TCommandCall) begin FoldCommand('uncurrent'); end, 'editor', '', '', '', Self);
  RegisterCommand('editor.foldMethods', function: string begin Result := SRes(@SMenuFoldMethods); end,
    procedure(ACall: TCommandCall) begin FoldCommand('methods'); end, 'editor', '', '', '', Self);
  RegisterCommand('editor.foldTypes', function: string begin Result := SRes(@SMenuFoldTypes); end,
    procedure(ACall: TCommandCall) begin FoldCommand('types'); end, 'editor', '', '', '', Self);
  RegisterCommand('editor.foldRegions', function: string begin Result := SRes(@SMenuFoldRegions); end,
    procedure(ACall: TCommandCall) begin FoldCommand('regions'); end, 'editor', '', '', '', Self);
  RegisterCommand('editor.toggleFold', function: string begin Result := SRes(@SMenuToggleFold); end,
    procedure(ACall: TCommandCall) begin FoldCommand('toggle'); end, 'editor', '', '', '', Self);
  RegisterCommand('editor.foldUnit', function: string begin Result := SRes(@SMenuFoldUnit); end,
    procedure(ACall: TCommandCall) begin FoldCommand('unit'); end, 'editor', '', '', '', Self);
  RegisterCommand('editor.foldNested', function: string begin Result := SRes(@SMenuFoldNested); end,
    procedure(ACall: TCommandCall) begin FoldCommand('nested'); end, 'editor', '', '', '', Self);
  RegisterCommand('editor.openFileAtCursor', function: string begin Result := SRes(@SOpenFileAtCursor); end,
    procedure(ACall: TCommandCall) begin ACall.Result := OpenFileAtCursor; end, 'editor', 'Ctrl+Enter', '', '', Self);
  RegisterCommand('editor.toggleCase', function: string begin Result := SRes(@SToggleCase); end,
    procedure(ACall: TCommandCall) begin ToggleCaseCommand; end, 'editor', '', '', '', Self);
  RegisterCommand('file.new.testProject', function: string begin Result := SRes(@SNewTestProject); end,
    procedure(ACall: TCommandCall)
    begin
      NewProjects.NewProjectDialog('testProject', True);
    end, 'file', '', '', '', Self);
  { a project made from a template, no dialog (File > New > Project's): template (its id), name, folder (where the
    project's folder goes; '' the default project folder), title, description, company, version, addToGroup }
  RegisterCommand('project.create', function: string begin Result := 'Create a project from a template'; end,
    procedure(ACall: TCommandCall)
    begin
      var Template: TProjectTemplate;
      if not NewProjects.FindTemplate(ACall.ArgText('template', 'vclApp'), Template) then
        raise Exception.Create('no such template: ' + ACall.ArgText('template', 'vclApp'));
      var Details := Default(TNewProjectDetails);
      Details.Location := ACall.ArgText('folder');
      if Details.Location = '' then
        Details.Location := NewProjects.DefaultFolder;
      Details.Name := ACall.ArgText('name');
      if Details.Name = '' then
        Details.Name := NewProjects.FreeName(Details.Location, 'Project');
      Details.Title := ACall.ArgText('title', Details.Name);
      Details.Description := ACall.ArgText('description');
      Details.Company := ACall.ArgText('company');
      Details.Version := ACall.ArgText('version', '1.0.0');
      Details.AddToGroup := ACall.ArgText('addToGroup', 'false') = 'true';
      var Why := NewProjects.Problem(Details);
      if Why <> '' then
        raise Exception.Create(Why);
      var Folder := NewProjects.CreateProject(Template, Details);
      ACall.ResultDoc := JsonObjectOf(['folder', Folder]);
    end, 'project', '', '', '', Self);
  RegisterCommand('file.new.testCase', function: string begin Result := SRes(@SNewTestCase); end,
    procedure(ACall: TCommandCall)
    begin
      if (ActiveEditor = nil) or (Tabs.ActivePage = nil) or (FFolder = '') then
        Exit;
      var UnitFile := Tabs.ActivePage.Hint;
      var Folder := Testing.TestProjectFolder;
      if Folder = '' then
      begin
        Folder := Testing.NewTestProjectIn(ExtractFileDir(FFolder), FFolder);
        ProjectArea.AddProjectToGroup(Folder);
      end;
      var Made := Testing.NewTestCase(UnitFile, Folder);
      if Made <> '' then
        OpenFile(Made);
    end, 'file', '', '', '', Self);
  RegisterCommand('editor.joinLines', function: string begin Result := SRes(@SEditJoinLines); end,
    procedure(ACall: TCommandCall) begin LinesCommand('join'); end, 'editor', '', '', '', Self);
  RegisterCommand('editor.sortLines', function: string begin Result := SRes(@SEditSortLines); end,
    procedure(ACall: TCommandCall) begin LinesCommand('sort'); end, 'editor', '', '', '', Self);
  RegisterCommand('editor.unfoldAll', function: string begin Result := SRes(@SMenuUnfoldAll); end,
    procedure(ACall: TCommandCall)
    begin
      if Assigned(ActiveEditor) then
        ActiveEditor.UnfoldAll;
    end, 'editor', '', '', '', Self);
  RegisterCommand('debug.evaluate', function: string begin Result := 'Evaluate an expression in the paused program'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := JsonObjectOf(['value', Debugging.DebugEvaluate(ACall.ArgText('expr', ''), ACall.HasArg('calls') and ACall.Args.B['calls'])]);
    end, 'debug', '', '', '', Self);
  RegisterCommand('ide.desktop', function: string begin Result := 'The docks'' layout (SC layout JSON), or set it'; end,
    procedure(ACall: TCommandCall)
    begin
      if ACall.ArgText('layout', '') <> '' then
        Desktops.ApplyDesktop(ACall.ArgText('layout', ''));
      ACall.Result := Desktops.DesktopText;
    end, 'ide', '', '', '', Self);
  { the editing aids without a menu of their own: in IDE Insight (Ctrl+.) by name }
  { the configured external tools: one command each (IDE Insight and the Tools menu run them) }
  for var Number := 1 to 20 do
    RegisterCommand('tools.external.' + IntToStr(Number), ExternalToolTitle(Self, Number - 1), ExternalToolRun(Self, Number - 1),
      'tools', '', '', '', Self);
  { the saved desktops in View > Desktops }
  for var Number := 1 to 20 do
    RegisterCommand('view.desktops.item.' + IntToStr(Number), DesktopItemTitle(Self, Number - 1), DesktopItemRun(Self, Number - 1),
      'view', '', '', '', Self);
  RegisterCommand('edit.quickFix', function: string begin Result := SRes(@SQuickFix); end,
    procedure(ACall: TCommandCall) begin Diagnostics.QuickFixCommand; end, 'edit', 'Alt+Enter', '', '', Self);
  RegisterCommand('edit.macro.record', function: string begin Result := SRes(@SMacroRecord); end,
    procedure(ACall: TCommandCall)
    begin
      { the editor's own recorder (TCodeEditor: Shift+Ctrl+R / Shift+Ctrl+P there too) }
      if Assigned(ActiveEditor) then
        ActiveEditor.MacroRecordToggle;
    end, 'edit', '', '', '', Self);
  MacroLibrary.RegisterCommands;
  PackageEditor.RegisterCommands;
  MinimapPreview.RegisterCommands;
  ModuleApi.RegisterCommands;
  ProjectApi.RegisterCommands;
  DebugApi.RegisterCommands;
  AgentApi.RegisterCommands;
  AreaApi.RegisterCommands;
  UiApi.RegisterCommands;
  InsightApi.RegisterCommands;
  ExtensionApi.RegisterCommands;
  ThemeEditor.RegisterCommands;
  DesignApi.RegisterCommands;
  LanguageEditor.RegisterCommands;
  ManualArea.RegisterCommands;
  RegisterCommand('edit.macro.play', function: string begin Result := SRes(@SMacroPlay); end,
    procedure(ACall: TCommandCall)
    begin
      if Assigned(ActiveEditor) and not ActiveEditor.MacroIsEmpty then
        ActiveEditor.MacroPlay;
    end, 'edit', '', '', '', Self);
  { Expand Selection, Shrink Selection (d7studio's keys) }
  RegisterCommand('edit.expandSelection', function: string begin Result := SRes(@SExpandSelection); end,
    procedure(ACall: TCommandCall) begin ExpandSelection(ActiveEditor); end, 'edit', 'Shift+Alt+=', '', '', Self);
  RegisterCommand('edit.shrinkSelection', function: string begin Result := SRes(@SShrinkSelection); end,
    procedure(ACall: TCommandCall) begin ShrinkSelection(ActiveEditor); end, 'edit', 'Shift+Alt+-', '', '', Self);
  { several carets (Edit > Selection): the next place of the selected text, all of them, a caret above or below }
  RegisterCommand('edit.selectNextOccurrence', function: string begin Result := SRes(@SSelectNextOccurrence); end,
    procedure(ACall: TCommandCall) begin if Assigned(ActiveEditor) then ActiveEditor.SelectNextOccurrence; end, 'edit',
    'Shift+Alt+.', '', '', Self);
  RegisterCommand('edit.selectAllOccurrences', function: string begin Result := SRes(@SSelectAllOccurrences); end,
    procedure(ACall: TCommandCall)
    begin
      if Assigned(ActiveEditor) then
      begin
        { from no selection: the word first, then all its places }
        if not ActiveEditor.SelectionAvailable and (ActiveEditor.MultiCaretCount = 0) then
          ActiveEditor.SelectNextOccurrence;
        ActiveEditor.SelectNextOccurrence(True);
      end;
    end, 'edit', 'Shift+Alt+;', '', '', Self);
  RegisterCommand('edit.addCaretAbove', function: string begin Result := SRes(@SAddCaretAbove); end,
    procedure(ACall: TCommandCall) begin if Assigned(ActiveEditor) then ActiveEditor.AddCaretVertically(False); end, 'edit',
    'Ctrl+Alt+Up', '', '', Self);
  RegisterCommand('edit.addCaretBelow', function: string begin Result := SRes(@SAddCaretBelow); end,
    procedure(ACall: TCommandCall) begin if Assigned(ActiveEditor) then ActiveEditor.AddCaretVertically(True); end, 'edit',
    'Ctrl+Alt+Down', '', '', Self);
  RegisterCommand('edit.duplicateLine', function: string begin Result := SRes(@SDuplicateLine); end,
    procedure(ACall: TCommandCall) begin DuplicateLine(ActiveEditor); end, 'edit', 'Shift+Alt+D', '', '', Self);
  RegisterCommand('edit.surround.begin', function: string begin Result := SRes(@SSurroundWith) + ' begin..end'; end,
    procedure(ACall: TCommandCall) begin SurroundWith(ActiveEditor, 'begin'); end, 'edit', '', '', '', Self);
  RegisterCommand('edit.surround.tryFinally', function: string begin Result := SRes(@SSurroundWith) + ' try..finally'; end,
    procedure(ACall: TCommandCall) begin SurroundWith(ActiveEditor, 'finally'); end, 'edit', '', '', '', Self);
  RegisterCommand('edit.surround.tryExcept', function: string begin Result := SRes(@SSurroundWith) + ' try..except'; end,
    procedure(ACall: TCommandCall) begin SurroundWith(ActiveEditor, 'except'); end, 'edit', '', '', '', Self);
  RegisterCommand('edit.surround.if', function: string begin Result := SRes(@SSurroundWith) + ' if..then'; end,
    procedure(ACall: TCommandCall) begin SurroundWith(ActiveEditor, 'if'); end, 'edit', '', '', '', Self);
  RegisterCommand('edit.surround.for', function: string begin Result := SRes(@SSurroundWith) + ' for'; end,
    procedure(ACall: TCommandCall) begin SurroundWith(ActiveEditor, 'for'); end, 'edit', '', '', '', Self);
  RegisterCommand('edit.surround.ifdef', function: string begin Result := SRes(@SSurroundWith) + ' {$IFDEF}'; end,
    procedure(ACall: TCommandCall) begin SurroundWith(ActiveEditor, 'ifdef'); end, 'edit', '', '', '', Self);
  { the code templates that take the selection ($SELECTION$, templates.json - the user's too): one chosen, or
    the one named }
  RegisterCommand('edit.surround.template', function: string begin Result := SRes(@SSurroundWith) + ' ' +
    SRes(@SSurroundTemplate); end,
    procedure(ACall: TCommandCall) begin SurroundWithTemplate(ActiveEditor, ACall.ArgText('name')); end, 'edit', '', '', '', Self);
  RegisterCommand('edit.surround.while', function: string begin Result := SRes(@SSurroundWith) + ' while'; end,
    procedure(ACall: TCommandCall) begin SurroundWith(ActiveEditor, 'while'); end, 'edit', '', '', '', Self);
  RegisterCommand('git.status', function: string begin Result := 'The project''s git branch and changed files'; end,
    procedure(ACall: TCommandCall)
    begin
      Git.GitRefresh;
      var Files := TJsonArray.Create;
      for var Index := 0 to High(Git.GitPaths) do
        Files.Add(JsonObjectOf(['path', Git.GitPaths[Index], 'code', Git.GitCodes[Index]]));
      ACall.ResultDoc := JsonObjectOf(['branch', Git.GitBranch, 'root', Git.GitRoot, 'files', Files]);
    end, 'git', '', '', '', Self);
  RegisterCommand('git.commit', function: string begin Result := 'Commit the checked changed files'; end,
    procedure(ACall: TCommandCall)
    begin
      SaveAll;
      Git.GitRefresh;
      if not Git.GitCommit(ACall.ArgText('message', '')) then
        raise Exception.Create('nothing committed: ' + WithoutCredentials(Git.GitError));
    end, 'git', '', '', '', Self);
  RegisterCommand('debug.setValue', function: string begin Result := 'Change a variable in the paused program'; end,
    procedure(ACall: TCommandCall)
    begin
      ACall.ResultDoc := JsonObjectOf(['value', Debugging.DebugAssign(ACall.ArgText('expr', ''), ACall.ArgText('value', ''))]);
    end, 'debug', '', '', '', Self);
  RegisterCommand('debug.addWatch', function: string begin Result := 'Add a watch'; end,
    procedure(ACall: TCommandCall)
    begin
      Debugging.AddWatch(ACall.ArgText('expr', ''));
    end, 'debug', '', '', '', Self);
  RegisterCommand('debug.state', function: string begin Result := 'Debugger state'; end,
    procedure(ACall: TCommandCall)
    begin
      var Points := TJsonArray.Create;
      for var Key in Debugging.DebugBreakpoints do
        Points.Add(Key);
      var LocalLines := TJsonArray.Create;
      for var Index := 0 to Debugging.LocalVariables.RootNodes.Count - 1 do
        LocalLines.Add(Debugging.LocalVariables.RootNodes[Index].Text);
      var WatchLines := TJsonArray.Create;
      for var Index := 0 to Debugging.Watches.RootNodes.Count - 1 do
        WatchLines.Add(Debugging.Watches.RootNodes[Index].Text);
      ACall.ResultDoc := JsonObjectOf(['running', Debugging.DebugRunning, 'paused', Debugging.DebugPaused, 'file', Debugging.ExecutionFile, 'line', Debugging.ExecutionLine,
        'breakpoints', Points, 'locals', LocalLines, 'watches', WatchLines]);
    end, 'debug', '', '', '', Self);
  RegisterCommand('ide.build', function: string begin Result := 'Build and report'; end,
    procedure(ACall: TCommandCall)
    begin
      { wait=false: a job, its number at once (ide/job/wait, ide/job/cancel, the job.* events) }
      { command: build (what changed: skipped when nothing did), rebuild (everything again) or check (Project > Syntax
        Check: compiled, not linked) }
      var Command := ACall.ArgText('command', 'build');
      if (Command <> 'build') and (Command <> 'rebuild') and (Command <> 'check') then
        raise Exception.Create('command: build, rebuild or check');
      if SameText(ACall.ArgText('wait', 'true'), 'false') then
      begin
        ACall.ResultDoc := JsonObjectOf(['job', ProjectArea.StartBuildJob(Command)]);
        Exit;
      end;
      SaveAll;
      ProjectArea.BuildProject(Command);
      ACall.ResultDoc := JsonObjectOf(['ok', LastBuildOk, 'diagnostics', Diagnostics.DiagnosticsDoc]);
    end, 'project', '', '', '', Self);
  { the design in front (or the last one): its components, the selection, adding, a property, its text }
  RegisterCommand('designer.state', function: string begin Result := 'Designer state'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign else FormDesigner.LastDesign;
      if Design = nil then
        raise Exception.Create('no form is open in the designer');
      var Components := TJsonArray.Create;
      for var Index := 0 to Design.Surface.ComponentCount - 1 do
      begin
        var Component := Design.Surface.Components[Index];
        Components.Add(JsonObjectOf(['name', Component.Name, 'class', string(Component.ClassName),
          'inherited', Design.Designer.IsInherited(Component)]));
      end;
      ACall.ResultDoc := JsonObjectOf(['file', Design.FileName, 'class', Design.Designed.FormClassName, 'caption', Design.Surface.Caption,
        'width', Design.Surface.Width, 'height', Design.Surface.Height, 'components', Components,
        'selected', if Assigned(Design.Designer.Selected) then Design.Designer.ComponentOf(Design.Designer.Selected).Name else '',
        'modified', Design.Modified, 'asText', Assigned(Design.TextEditor),
        'text', if Assigned(Design.TextEditor) then Design.TextEditor.Text else '']);
    end, 'designer', '', '', '', Self);
  { a property row's value cell on the screen (pixels), scrolled into view: where a test clicks and types }
  { a project tree row's place on the screen (real input: the click on it), by its text }
  RegisterCommand('project.nodeRect', function: string begin Result := 'Project tree row'; end,
    procedure(ACall: TCommandCall)
    begin
      var Access := TTreeAccess(Tree);
      var Wanted := ACall.ArgText('name');
      var Nodes := Access.GetDisplayNodes;
      for var Index := 0 to Nodes.Count - 1 do
        if SameText(Nodes[Index].Text, Wanted) then
        begin
          var Row := Access.NodeRowRect(Index);
          var Scale := Vcl.Base.Controls.TControl(Tree).WindowControl.Scale;
          var TopLeft := Vcl.Base.Controls.TControl(Tree).PixelsToScreen(Point(Round(Row.Left * Scale), Round(Row.Top * Scale)));
          ACall.ResultDoc := JsonObjectOf(['x', TopLeft.X, 'y', TopLeft.Y, 'width', Round(Row.Width * Scale),
            'height', Round(Row.Height * Scale), 'selected', Tree.SelectedNode = Nodes[Index]]);
          Exit;
        end;
      raise Exception.CreateFmt('no row %s in the project tree', [Wanted]);
    end, 'view', '', '', '', Self);
  RegisterCommand('inspector.valueRect', function: string begin Result := 'Inspector value cell'; end,
    procedure(ACall: TCommandCall)
    begin
      var Access := TInspectorAccess(Inspector);
      var Wanted := ACall.ArgText('name');
      if SameText(ACall.ArgText('page'), 'events') then
        Inspector.ActivePage := ipEvents
      else if SameText(ACall.ArgText('page'), 'properties') then
        Inspector.ActivePage := ipProperties;
      { the page's rows now, not at its next paint }
      Access.RebuildVisible;
      for var Index := 0 to Access.VisibleItems.Count - 1 do
        if SameText(Access.VisibleItems[Index].Caption, Wanted) then
        begin
          Access.EnsureVisible(Index);
          var Cell := Access.ValueRect(Index);
          var Scale := Vcl.Base.Controls.TControl(Inspector).WindowControl.Scale;
          var TopLeft := Vcl.Base.Controls.TControl(Inspector).PixelsToScreen(Point(Round(Cell.Left * Scale),
            Round(Cell.Top * Scale)));
          ACall.ResultDoc := JsonObjectOf(['x', TopLeft.X, 'y', TopLeft.Y, 'width', Round(Cell.Width * Scale),
            'height', Round(Cell.Height * Scale)]);
          Exit;
        end;
      raise Exception.CreateFmt('no property %s in the inspector', [Wanted]);
    end, 'designer', '', '', '', Self);
  RegisterCommand('designer.select', function: string begin Result := 'Select a component'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign else FormDesigner.LastDesign;
      if Design = nil then
        raise Exception.Create('no form is open in the designer');
      var Component := Design.Surface.FindComponent(ACall.ArgText('name'));
      if Component = nil then
        raise Exception.CreateFmt('no component %s', [ACall.ArgText('name')]);
      Design.Designer.SelectComponent(Component);
    end, 'designer', '', '', '', Self);
  RegisterCommand('designer.arrangeModule', function: string begin Result := SRes(@SArrangeComponents); end,
    procedure(ACall: TCommandCall)
    begin
      var Design := if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign else FormDesigner.LastDesign;
      if Design = nil then
        raise Exception.Create('no form is open in the designer');
      var Answer := TJsonObject.Create;
      Answer.I['moved'] := Design.Designer.ArrangeNonVisual;
      ACall.ResultDoc := Answer;
    end, 'designer', '', '', '', Self);
  RegisterCommand('designer.find', function: string begin Result := 'Find components by name or description'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign else FormDesigner.LastDesign;
      if Design = nil then
        raise Exception.Create('no form is open in the designer');
      var Found := Design.Designer.FindComponents(ACall.ArgText('text'));
      var Answer := TJsonObject.Create;
      var Items := Answer.A['components'];
      for var Component in Found do
      begin
        var Description := if IsPublishedProp(Component, 'Description') then GetStrProp(Component, 'Description') else '';
        Items.Add(JsonObjectOf(['name', Component.Name, 'class', Component.ClassName, 'description', Description]));
      end;
      { the first one selected, as the find bar does }
      if Length(Found) > 0 then
        Design.Designer.SelectComponent(Found[0]);
      ACall.ResultDoc := Answer;
    end, 'designer', '', '', '', Self);
  RegisterCommand('designer.previewData', function: string begin Result := 'Preview a query''s data'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign else FormDesigner.LastDesign;
      if Design = nil then
        raise Exception.Create('no form is open in the designer');
      var Component := Design.Designer.Form.FindComponent(ACall.ArgText('component'));
      if Component = nil then
        raise Exception.Create('no component named ' + ACall.ArgText('component'));
      if not Assigned(DataPreviewProvider) or not Component.InheritsFrom(DataPreviewClass) then
        raise Exception.Create(string(Component.ClassName) + ' has no data preview');
      var Rows := StrToIntDef(ACall.ArgText('rows'), 50);
      var Values: TStringList := nil;
      try
        { "params": name=value lines }
        if ACall.ArgText('params') <> '' then
        begin
          Values := TStringList.Create;
          Values.Text := ACall.ArgText('params');
        end;
        var Preview := DataPreviewProvider(Component, Design.Designer.BaseFolder, Values, EnsureRange(Rows, 1, 1000));
        var Answer := TJsonObject.Create;
        for var Column in Preview.Columns do
          Answer.A['columns'].Add(Column);
        for var Row in Preview.Rows do
        begin
          var Cells := Answer.A['rows'].AddArray;
          for var Cell in Row do
            Cells.Add(Cell);
        end;
        Answer.B['more'] := Preview.More;
        ACall.ResultDoc := Answer;
      finally
        Values.Free;
      end;
    end, 'designer', '', '', '', Self);
  RegisterCommand('designer.add', function: string begin Result := 'Add a component'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign else FormDesigner.LastDesign;
      if Design = nil then
        raise Exception.Create('no form is open in the designer');
      var ComponentClass := GetClass(ACall.ArgText('class'));
      if not Assigned(ComponentClass) or not ComponentClass.InheritsFrom(TComponent) then
        raise Exception.CreateFmt('no component class %s', [ACall.ArgText('class')]);
      if ComponentClass.InheritsFrom(Vcl.Base.Controls.TControl) then
        ACall.Result := Design.Designer.AddControl(Vcl.Base.Controls.TControlClass(ComponentClass), nil, ACall.ArgInt('x', 16),
          ACall.ArgInt('y', 16)).Name
      else
        { a non-visual one: its tile there }
        ACall.Result := Design.Designer.AddComponent(TComponentClass(ComponentClass), ACall.ArgInt('x', 16), ACall.ArgInt('y', 16)).Name;
    end, 'designer', '', '', '', Self);
  RegisterCommand('designer.setProperty', function: string begin Result := 'Set a property'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign else FormDesigner.LastDesign;
      if Design = nil then
        raise Exception.Create('no form is open in the designer');
      { none or the form's own name: the form }
      var Target: TComponent := Design.Surface;
      if (ACall.ArgText('component') <> '') and not SameText(ACall.ArgText('component'), Design.Surface.Name) then
        Target := Design.Surface.FindComponent(ACall.ArgText('component'));
      if Target = nil then
        raise Exception.CreateFmt('no component %s', [ACall.ArgText('component')]);
      SetDesignedProperty(Design.Surface, Target, ACall.ArgText('property'), ACall.ArgText('value'));
      Design.Designer.Modified;
    end, 'designer', '', '', '', Self);
  RegisterCommand('designer.formText', function: string begin Result := 'Form file text'; end,
    procedure(ACall: TCommandCall)
    begin
      var Design := if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign else FormDesigner.LastDesign;
      if Design = nil then
        raise Exception.Create('no form is open in the designer');
      ACall.Result := FormDesigner.FormText(Design);
    end, 'designer', '', '', '', Self);
  RegisterCommand('window.nextTab', function: string begin Result := 'Next Tab'; end,
    procedure(ACall: TCommandCall) begin StepTab(1); end, 'window', 'Ctrl+Tab', '', '', Self);
  RegisterCommand('window.previousTab', function: string begin Result := 'Previous Tab'; end,
    procedure(ACall: TCommandCall) begin StepTab(-1); end, 'window', 'Shift+Ctrl+Tab', '', '', Self);
  RegisterCommand('welcome.customize', function: string begin Result := 'Customize Welcome Page'; end,
    procedure(ACall: TCommandCall) begin StartPage.CustomizeWelcome; end, 'view', '', '', '', Self);
  RegisterCommand('welcome.reload', function: string begin Result := 'Reload Welcome Page'; end,
    procedure(ACall: TCommandCall) begin StartPage.FillWelcome; end, 'view', '', '', '', Self);
  RegisterCommand('designer.replaceClass', function: string begin Result := SRes(@SReplaceClassMenu); end,
    procedure(ACall: TCommandCall) begin FormDesigner.ReplaceClassDialog; end, 'designer', '', '', '', Self);
  { CnPack's and GExperts' arranging (Vcl.Designer.Layout) }
  RegisterCommand('designer.space.acrossMore', function: string begin Result := SRes(@SLayoutAcrossMore); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then SpaceSelection(FormDesigner.ActiveDesign.Designer, True, dgMore, Options.GridSize); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.space.acrossLess', function: string begin Result := SRes(@SLayoutAcrossLess); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then SpaceSelection(FormDesigner.ActiveDesign.Designer, True, dgLess, Options.GridSize); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.space.acrossNone', function: string begin Result := SRes(@SLayoutAcrossNone); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then SpaceSelection(FormDesigner.ActiveDesign.Designer, True, dgNone, 0); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.space.downMore', function: string begin Result := SRes(@SLayoutDownMore); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then SpaceSelection(FormDesigner.ActiveDesign.Designer, False, dgMore, Options.GridSize); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.space.downLess', function: string begin Result := SRes(@SLayoutDownLess); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then SpaceSelection(FormDesigner.ActiveDesign.Designer, False, dgLess, Options.GridSize); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.space.downNone', function: string begin Result := SRes(@SLayoutDownNone); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then SpaceSelection(FormDesigner.ActiveDesign.Designer, False, dgNone, 0); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.size.sameWidth', function: string begin Result := SRes(@SLayoutSameWidth); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then SameSizeAsFirst(FormDesigner.ActiveDesign.Designer, True); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.size.sameHeight', function: string begin Result := SRes(@SLayoutSameHeight); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then SameSizeAsFirst(FormDesigner.ActiveDesign.Designer, False); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.select.sameClass', function: string begin Result := SRes(@SLayoutSameClass); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then PickControls(FormDesigner.ActiveDesign.Designer, dpSameClass); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.select.siblings', function: string begin Result := SRes(@SLayoutSiblings); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then PickControls(FormDesigner.ActiveDesign.Designer, dpSiblings); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.select.children', function: string begin Result := SRes(@SLayoutChildren); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then PickControls(FormDesigner.ActiveDesign.Designer, dpChildren); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.attachLabels', function: string begin Result := SRes(@SLayoutAttachLabels); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then AttachLabels(FormDesigner.ActiveDesign.Designer); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.tabOrderByPlace', function: string begin Result := SRes(@SLayoutTabOrder); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then TabOrderByPlace(FormDesigner.ActiveDesign.Designer); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.wrapPanel', function: string begin Result := SRes(@SLayoutWrapPanel); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then WrapSelection(FormDesigner.ActiveDesign.Designer, 'TPanel'); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.wrapGroupBox', function: string begin Result := SRes(@SLayoutWrapGroupBox); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then WrapSelection(FormDesigner.ActiveDesign.Designer, 'TGroupBox'); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.fitToContents', function: string begin Result := SRes(@SLayoutFit); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then FitToContents(FormDesigner.ActiveDesign.Designer); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.bounds.copy', function: string begin Result := SRes(@SLayoutCopyBounds); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then CopyControlBounds(FormDesigner.ActiveDesign.Designer); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.bounds.pasteSize', function: string begin Result := SRes(@SLayoutPasteSize); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then PasteControlSize(FormDesigner.ActiveDesign.Designer); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.bounds.pastePosition', function: string begin Result := SRes(@SLayoutPastePosition); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then PasteControlPosition(FormDesigner.ActiveDesign.Designer); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.anchor.stretchAcross', function: string begin Result := SRes(@SLayoutAnchorAcross); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then AnchorSelection(FormDesigner.ActiveDesign.Designer, daStretchAcross); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.anchor.stretchBoth', function: string begin Result := SRes(@SLayoutAnchorBoth); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then AnchorSelection(FormDesigner.ActiveDesign.Designer, daStretchBoth); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.anchor.followRight', function: string begin Result := SRes(@SLayoutAnchorRight); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then AnchorSelection(FormDesigner.ActiveDesign.Designer, daFollowRight); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.anchor.followBottom', function: string begin Result := SRes(@SLayoutAnchorBottom); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then AnchorSelection(FormDesigner.ActiveDesign.Designer, daFollowBottom); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.anchor.reset', function: string begin Result := SRes(@SLayoutAnchorReset); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then AnchorSelection(FormDesigner.ActiveDesign.Designer, daTopLeft); end,
    'designer', '', '', '', Self);
  { the form as JSON for the Figma plugin in data\figma (Vcl.Designer.Figma) }
  RegisterCommand('designer.exportFigma', function: string begin Result := SRes(@SExportFigma); end,
    procedure(ACall: TCommandCall) begin FormDesigner.ExportFigma(ACall.ArgText('file')); ACall.Result := FormDesigner.ExportedFigma; end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.importFigma', function: string begin Result := SRes(@SImportFigma); end,
    procedure(ACall: TCommandCall) begin ACall.Result := FormDesigner.ImportFigma(ACall.ArgText('file')); end,
    'designer', '', '', '', Self);
  { GExperts' Copy Component Names, CnPack's Find Component References, GExperts' Components to Code }
  RegisterCommand('designer.copyNames', function: string begin Result := SRes(@SDesignerCopyNames); end,
    procedure(ACall: TCommandCall)
    begin
      var Names := FormDesigner.SelectedNames;
      if Names <> nil then
        Vcl.Clipbrd.Clipboard.AsText := string.Join(sLineBreak, Names);
      ACall.Result := string.Join(sLineBreak, Names);
    end, 'designer', '', '', '', Self);
  RegisterCommand('designer.findReferences', function: string begin Result := SRes(@SDesignerFindReferences); end,
    procedure(ACall: TCommandCall)
    begin
      var Names := FormDesigner.SelectedNames;
      if (Names = nil) or (FFolder = '') then
        Exit;
      ACall.ResultDoc := JsonObjectOf(['name', Names[0], 'count',
        FindInFiles('\b' + Names[0] + '\b', '*.pas;*.fpr;*.dpr;*.inc;*.form', FFolder, False, True, True, True)]);
    end, 'designer', '', '', '', Self);
  RegisterCommand('designer.copyAsCode', function: string begin Result := SRes(@SDesignerCopyAsCode); end,
    procedure(ACall: TCommandCall)
    begin
      var Names := FormDesigner.SelectedNames;
      if Names = nil then
        Exit;
      var Args := TJsonObject.Create;
      try
        for var Name in Names do
          Args.A['names'].Add(Name);
        var Answer := ExecuteCommand('form.toCode', Args.ToJSON(True));
        var Doc := ParseJsonObject(Answer);
        try
          if Assigned(Doc) and (Doc.S['code'] <> '') then
            Vcl.Clipbrd.Clipboard.AsText := Doc.S['code'];
        finally
          Doc.Free;
        end;
        ACall.Result := Answer;
      finally
        Args.Free;
      end;
    end, 'designer', '', '', '', Self);
  { the IDE's settings to a file and back (a team's, another machine's); no file: one asked for }
  RegisterCommand('options.export', function: string begin Result := SRes(@SOptionsExport); end,
    procedure(ACall: TCommandCall)
    begin
      var FileName := ACall.ArgText('file');
      if FileName = '' then
        FileName := AskSettingsFile(True);
      if FileName = '' then
        Exit;
      var Parts := Settings.ExportSettings(FileName);
      Log(SRes(@SOptionsExported, [FileName]));
      ACall.ResultDoc := JsonObjectOf(['file', FileName, 'parts', string.Join(',', Parts)]);
    end, 'tools', '', '', '', Self);
  RegisterCommand('options.import', function: string begin Result := SRes(@SOptionsImport); end,
    procedure(ACall: TCommandCall)
    begin
      var FileName := ACall.ArgText('file');
      if FileName = '' then
        FileName := AskSettingsFile(False);
      if FileName = '' then
        Exit;
      { chosen in the dialog: told; a caller's own file: its error }
      if (ACall.ArgText('file') = '') and not Settings.IsSettingsFile(FileName) then
      begin
        Vcl.Base.Dialogs.ShowMessageBox(SRes(@SOptionsImportFailed, [FileName]), mkError);
        Exit;
      end;
      var Parts := Settings.ImportSettings(FileName);
      Log(SRes(@SOptionsImported, [FileName]));
      ACall.ResultDoc := JsonObjectOf(['file', FileName, 'parts', string.Join(',', Parts)]);
    end, 'tools', '', '', '', Self);
  { named sets of open files (no name: one asked for, or chosen) }
  RegisterCommand('window.saveFileSet', function: string begin Result := SRes(@SFileSetSave); end,
    procedure(ACall: TCommandCall)
    begin
      var Name := ACall.ArgText('name');
      if Name = '' then
      begin
        { an empty name: nothing to save under }
        if not InputQuery(DialogCaption(SRes(@SCmdWindowSaveFileSet)), SRes(@SPromptFileSetName), Name) or (Trim(Name) = '') then
          Exit;
        if IsListed(Trim(Name), Desktops.FileSetNames) and
          (Vcl.Base.Dialogs.ShowMessageBox(SRes(@SFileSetReplaceAsk, [Trim(Name)]), mkConfirmation, [mbnYes, mbnNo]) <> IDYES) then
          Exit;
      end;
      var Saved := Desktops.SaveFileSet(Name);
      Log(SRes(@SLogFileSetSaved, [Trim(Name), Saved]));
      ACall.ResultDoc := JsonObjectOf(['name', Trim(Name), 'count', Saved]);
    end, 'window', '', '', '', Self);
  RegisterCommand('window.openFileSet', function: string begin Result := SRes(@SFileSetOpen); end,
    procedure(ACall: TCommandCall)
    begin
      var Name := ACall.ArgText('name');
      if Name = '' then
      begin
        var Names := Desktops.FileSetNames;
        if Length(Names) = 0 then
        begin
          Log(SRes(@SLogFileSetNone));
          Exit;
        end;
        var Chosen := if Vcl.Base.Forms.Application.Unattended then -1 else ChooseFrom(SRes(@SFileSetOpen), Names);
        if (Chosen < 0) or (Chosen > High(Names)) then
          Exit;
        Name := Names[Chosen];
      end;
      var Count := Desktops.OpenFileSet(Name, SameText(ACall.ArgText('close', 'false'), 'true'));
      if Count < 0 then
        raise Exception.Create(SRes(@SFileSetUnknown, [Name]));
      ACall.ResultDoc := JsonObjectOf(['name', Name, 'count', Count]);
    end, 'window', '', '', '', Self);
  RegisterCommand('window.fileSets', function: string begin Result := 'File sets'; end,
    procedure(ACall: TCommandCall)
    begin
      var Names := TJsonArray.Create;
      for var Name in Desktops.FileSetNames do
        Names.Add(Name);
      ACall.ResultDoc := JsonObjectOf(['names', Names]);
    end, 'window', '', '', '', Self);
  RegisterCommand('designer.revertToInherited', function: string begin Result := SRes(@SRevertToInherited); end,
    procedure(ACall: TCommandCall) begin RevertToInherited; end, 'designer', '', '', '', Self);
  RegisterCommand('designer.hideNonVisual', function: string begin Result := SRes(@SHideNonVisual); end,
    procedure(ACall: TCommandCall)
    begin
      Options.ShowNonVisual := not Options.ShowNonVisual;
      Settings.SaveOptions;
      Settings.ApplyOptions;
    end, 'designer', '', '', '', Self);
  RegisterCommand('designer.viewAsText', function: string begin Result := SRes(@SViewAsText); end,
    procedure(ACall: TCommandCall) begin FormDesigner.ToggleFormText; end, 'designer', 'Alt+F12', '', '', Self);
  { Delphi's Align tool bar: the selection's edges, centers, spacing, centered in the form }
  RegisterCommand('designer.align.lefts', function: string begin Result := SRes(@SAlignBarLefts); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.AlignSelection(daLefts); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.align.centers', function: string begin Result := SRes(@SAlignBarCenters); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.AlignSelection(daCenters); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.align.centerAcross', function: string begin Result := SRes(@SAlignBarCenterAcross); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.AlignSelection(daCenterInWindowAcross); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.align.spaceAcross', function: string begin Result := SRes(@SAlignBarSpaceAcross); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.AlignSelection(daSpaceAcross); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.align.rights', function: string begin Result := SRes(@SAlignBarRights); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.AlignSelection(daRights); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.align.tops', function: string begin Result := SRes(@SAlignBarTops); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.AlignSelection(daTops); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.align.middles', function: string begin Result := SRes(@SAlignBarMiddles); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.AlignSelection(daMiddles); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.align.centerDown', function: string begin Result := SRes(@SAlignBarCenterDown); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.AlignSelection(daCenterInWindowDown); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.align.spaceDown', function: string begin Result := SRes(@SAlignBarSpaceDown); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.AlignSelection(daSpaceDown); end,
    'designer', '', '', '', Self);
  RegisterCommand('designer.align.bottoms', function: string begin Result := SRes(@SAlignBarBottoms); end,
    procedure(ACall: TCommandCall) begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.AlignSelection(daBottoms); end,
    'designer', '', '', '', Self);
  RegisterCommand('editor.parameterHint', function: string begin Result := SRes(@SParameterHint); end,
    procedure(ACall: TCommandCall) begin if Assigned(ActiveEditor) then CodeInsight.ShowParameterHint(ActiveEditor); end, 'editor',
    'Shift+Ctrl+Space', '', '', Self);
  RegisterCommand('editor.toggleDeclaration', function: string begin Result := SRes(@SToggleDeclaration); end,
    procedure(ACall: TCommandCall) begin CodeInsight.ToggleDeclarationCommand; end, 'editor', 'Shift+Ctrl+Up', '', '', Self);
  RegisterCommand('editor.toggleDeclarationDown', function: string begin Result := SRes(@SToggleDeclaration); end,
    procedure(ACall: TCommandCall) begin CodeInsight.ToggleDeclarationCommand; end, 'editor', 'Shift+Ctrl+Down', '', '', Self);
  RegisterCommand('editor.completeClass', function: string begin Result := SRes(@SCompleteClass); end,
    procedure(ACall: TCommandCall) begin if Assigned(ActiveEditor) then CodeInsight.CompleteClass(ActiveEditor); end, 'editor', 'Shift+Ctrl+C', '', '', Self);
  RegisterCommand('editor.findSymbol', function: string begin Result := PlainCaption(SRes(@SCmdSearchFindSymbol)); end,
    procedure(ACall: TCommandCall) begin CodeInsight.FindSymbolCommand; end, 'editor', '', '', '', Self);
  RegisterCommand('editor.back', function: string begin Result := SRes(@SNavigateBack); end,
    procedure(ACall: TCommandCall) begin NavigateHistory(-1); end, 'editor', 'Alt+Left', '', '', Self);
  RegisterCommand('editor.forward', function: string begin Result := SRes(@SNavigateForward); end,
    procedure(ACall: TCommandCall) begin NavigateHistory(1); end, 'editor', 'Alt+Right', '', '', Self);
  RegisterCommand('editor.findDeclaration', function: string begin Result := SRes(@SFindDeclaration); end,
    procedure(ACall: TCommandCall) begin CodeInsight.GoToDeclaration; end, 'editor', 'Alt+Up', '', '', Self);
  RegisterCommand('editor.peekDefinition', function: string begin Result := SRes(@SPeekDefinition); end,
    procedure(ACall: TCommandCall) begin PeekDefinition; end, 'editor', 'Alt+F12', '', '', Self);
  RegisterCommand('editor.codeTemplate', function: string begin Result := SRes(@SCodeTemplates); end,
    procedure(ACall: TCommandCall) begin CodeTemplateCommand; end, 'editor', 'Ctrl+J', '', '', Self);
  RegisterCommand('view.modelView.expandAll', function: string begin Result := SRes(@SDiagramExpandAll); end,
    procedure(ACall: TCommandCall)
    begin
      ModelViewer.MemberLimit := -1;
      ModelViewer.RefreshAll;
    end, 'view', '', '', '', Self);
  RegisterCommand('view.modelView.collapseAll', function: string begin Result := SRes(@SDiagramCollapseAll); end,
    procedure(ACall: TCommandCall)
    begin
      ModelViewer.MemberLimit := 0;
      ModelViewer.RefreshAll;
    end, 'view', '', '', '', Self);
  RegisterCommand('view.modelView.scopeUnit', function: string begin Result := SRes(@SDiagramThisUnit); end,
    procedure(ACall: TCommandCall)
    begin
      ModelViewer.SetScope(msUnit);
      SyncCodeTools(True);
    end, 'view', '', '', '', Self);
  RegisterCommand('view.modelView.scopeProject', function: string begin Result := SRes(@SDiagramProject); end,
    procedure(ACall: TCommandCall)
    begin
      ModelViewer.SetScope(msProject);
      SyncCodeTools(True);
    end, 'view', '', '', '', Self);
  RegisterCommand('view.modelView.scopeGroup', function: string begin Result := SRes(@SDiagramGroup); end,
    procedure(ACall: TCommandCall)
    begin
      ModelViewer.SetScope(msGroup);
      SyncCodeTools(True);
    end, 'view', '', '', '', Self);
  RegisterCommand('view.modelView.classes', function: string begin Result := SRes(@SDiagramClasses); end,
    procedure(ACall: TCommandCall) begin ModelViewer.ShowClasses; end, 'view', '', '', '', Self);
  RegisterCommand('view.modelView.units', function: string begin Result := SRes(@SDiagramUnits); end,
    procedure(ACall: TCommandCall) begin ModelViewer.ShowUnits; end, 'view', '', '', '', Self);
  RegisterCommand('view.flowchart.data', function: string begin Result := SRes(@SFlowShowData); end,
    procedure(ACall: TCommandCall)
    begin
      ModelViewer.ToggleFlowData;
      SyncCodeTools(True);
    end, 'view', '', '', '', Self);
  RegisterCommand('view.modelView.fit', function: string begin Result := SRes(@SDiagramFit); end,
    procedure(ACall: TCommandCall) begin ModelViewer.FitCurrent; end, 'view', '', '', '', Self);
  RegisterCommand('view.modelView.resetLayout', function: string begin Result := SRes(@SDiagramResetLayout); end,
    procedure(ACall: TCommandCall) begin ModelViewer.ResetLayoutCurrent; end, 'view', '', '', '', Self);
  RegisterCommand('ide.insight', function: string begin Result := SRes(@SInsightTitle); end,
    procedure(ACall: TCommandCall) begin ShowInsight; end, 'ide', 'Ctrl+.', '', '', Self);
  RegisterCommand('messages.list', function: string begin Result := 'Messages'; end,
    procedure(ACall: TCommandCall) begin ACall.ResultDoc := Diagnostics.DiagnosticsDoc; end, 'view', '', '', '', Self);
  { MCP: the ones an agent uses most as tools of their own }
  RegisterIdeMcpTools;
end;
procedure TIdeShell.ApplyTabLook(AParent: TWinControl);
begin
  for var Index := 0 to AParent.ControlCount - 1 do
  begin
    var Child := AParent.Controls[Index];
    { what is on a form being designed is the user's: its values go into the form file }
    if csDesigning in Child.ComponentState then
      Continue;
    if Child is TPageControl then
    begin
      var Pages := TPageControl(Child);
      if Pages.TabStyle <> tsFlat then
        Pages.TabStyle := tsFlat;
      if Pages.TabBarHeight <> 24 then
        Pages.TabBarHeight := 24;
    end;
    if Child is TWinControl then
      ApplyTabLook(TWinControl(Child));
  end;
end;

{ a file's encoding as editors name it: UTF-8 (with BOM when it writes one), UTF-16 LE/BE, ANSI }
function EncodingName(AEncoding: TEncoding): string;
begin
  if AEncoding = nil then
    Exit('');
  var Preamble := Length(AEncoding.GetPreamble);
  if AEncoding.CodePage = 65001 then
    Result := if Preamble > 0 then 'UTF-8 BOM' else 'UTF-8'
  else if AEncoding.CodePage = 1200 then
    Result := 'UTF-16 LE'
  else if AEncoding.CodePage = 1201 then
    Result := 'UTF-16 BE'
  else
    Result := 'ANSI ' + IntToStr(AEncoding.CodePage);
end;

{ what the formatter and the documentation comments work on }
function IsPascalSource(const AFileName: string): Boolean;
begin
  Result := ',.pas,.fpr,.fpk,.dpr,.dpk,.inc,.lpr,.pp,'.Contains(',' + LowerCase(ExtractFileExt(AFileName)) + ',');
end;

function TIdeShell.ContextOf(const AWhen: string): Boolean;
begin
  if (GContextBatch = 0) or not GContextShotValid then
  begin
    GContextShot := Default(TContextShot);
    GContextShot.Design := FormDesigner.ActiveDesign;
    { the code in front: not the unit under its form }
    if not Assigned(GContextShot.Design) then
      GContextShot.Code := ActiveEditor;
    GContextShot.Debug := Debugging.DebugRunning;
    GContextShot.Paused := GContextShot.Debug and Debugging.DebugPaused;
    GContextShot.ProgramRunning := Assigned(Runner.Running) and Runner.Running.Running;
    GContextShotValid := GContextBatch > 0;
  end;

  var Design := GContextShot.Design;
  var Code := GContextShot.Code;
  var Selected := Assigned(Design) and (Design.Designer.SelectionCount > 0);
  var Busy := GContextShot.Debug or GContextShot.ProgramRunning;
  var Project := False;
  if (AWhen = 'project') or (AWhen = 'idle') or (AWhen = 'runnable') or (AWhen = 'projectForm') then
  begin
    if not GContextShot.ProjectKnown then
    begin
      GContextShot.Project := ProjectArea.HasProject;
      GContextShot.ProjectKnown := True;
    end;
    Project := GContextShot.Project;
  end;

  if AWhen = 'pages' then
    Result := Assigned(Tabs.ActivePage)
  else if AWhen = 'windows' then
    Result := Length(OpenWindows) > 1
  else if AWhen = 'projectPages' then
    Result := Assigned(Tabs.ActivePage) and (FFolder <> '')
  else if AWhen = 'fileSets' then
    Result := Desktops.HasFileSets
  else if AWhen = 'pagesOrProject' then
    Result := Assigned(Tabs.ActivePage) or (FFolder <> '') or (ProjectArea.GroupFile <> '')
  else if AWhen = 'folder' then
    Result := FFolder <> ''
  else if AWhen = 'saveable' then
    Result := Assigned(Design) or Assigned(Code)
  else if AWhen = 'file' then
    Result := Assigned(Design) or Assigned(Code)
  else if AWhen = 'modified' then
  begin
    { the unit and its form, whichever is in front: SavePage writes both }
    var PageDesign := FormDesigner.DesignOnPage(Tabs.ActivePage);
    var PageCode := ActiveEditor;
    Result := (Assigned(PageDesign) and PageDesign.Modified) or (Assigned(PageCode) and PageCode.Modified) or
      (Assigned(PageDesign) and Inspector.EditChanged);
  end
  else if AWhen = 'code' then
    Result := Assigned(Code)
  else if AWhen = 'writable' then
    Result := Assigned(Code) and not Code.ReadOnly
  else if AWhen = 'pascal' then
    Result := Assigned(Code) and not Code.ReadOnly and IsPascalSource(Tabs.ActivePage.Hint)
  else if AWhen = 'markdown' then
    Result := Assigned(MarkdownPreviewOf(Tabs.ActivePage))
  else if AWhen = 'markdownSource' then
    Result := Assigned(Code) and not Code.ReadOnly and Assigned(MarkdownPreviewOf(Tabs.ActivePage)) and
      not MarkdownPreviewOf(Tabs.ActivePage).Visible
  else if AWhen = 'nonVisual' then
    Result := Assigned(Design) and (Length(Design.Designer.NonVisualComponents) > 0)
  else if AWhen = 'design' then
    Result := Assigned(Design)
  else if AWhen = 'designSelection' then
    Result := Selected
  else if AWhen = 'codeOrDesign' then
    Result := Assigned(Design) or Assigned(Code)
  else if AWhen = 'undo' then
    Result := if Assigned(Design) then Assigned(Design.UndoTexts) and (Design.UndoTexts.Count > 0)
      else Assigned(Code) and Code.CanUndo
  else if AWhen = 'redo' then
    Result := if Assigned(Design) then Assigned(Design.RedoTexts) and (Design.RedoTexts.Count > 0)
      else Assigned(Code) and Code.CanRedo
  else if AWhen = 'cut' then
    Result := Selected or (Assigned(Code) and not Code.ReadOnly and Code.SelectionAvailable)
  else if AWhen = 'copy' then
    Result := Selected or (Assigned(Code) and Code.SelectionAvailable)
  else if AWhen = 'paste' then
    Result := Assigned(Design) or (Assigned(Code) and not Code.ReadOnly)
  else if AWhen = 'project' then
    Result := Project
  else if AWhen = 'built' then
  begin
    if not GContextShot.BuiltKnown then
    begin
      GContextShot.Built := (FFolder <> '') and (ProjectArea.ProjectOutput <> '');
      GContextShot.BuiltKnown := True;
    end;
    Result := GContextShot.Built;
  end
  else if AWhen = 'anyModified' then
    Result := AnyModified or Inspector.EditChanged
  else if AWhen = 'activatable' then
    Result := CanActivateNode(Tree.SelectedNode)
  else if AWhen = 'removable' then
    Result := CanRemoveNode(Tree.SelectedNode)
  else if AWhen = 'notElevated' then
    Result := not IdeIsElevated
  else if AWhen = 'package' then
    Result := PackageEditor.PackageFile <> ''
  else if AWhen = 'customInstaller' then
    Result := (FFolder <> '') and ProjectArea.UsesCustomInstallerScript
  else if AWhen = 'languages' then
    Result := ProjectArea.ProjectLanguageCodes <> nil
  else if AWhen = 'formShown' then
    Result := ShownFormFile <> ''
  else if AWhen = 'projectForm' then
    Result := Project and (ShownFormFile <> '')
  else if AWhen = 'gitProject' then
    Result := (FFolder <> '') and (Git.GitRoot <> '')
  else if AWhen = 'group' then
    Result := ProjectArea.GroupFile <> ''
  else if AWhen = 'idle' then
    Result := Project and not Busy
  else if AWhen = 'groupIdle' then
    Result := (Length(ProjectArea.GroupProjects) > 0) and not Busy
  else if AWhen = 'runnable' then
    Result := Project and (not Busy or GContextShot.Paused)
  else if AWhen = 'notDebugging' then
    Result := not GContextShot.Debug
  else if AWhen = 'debugging' then
    Result := GContextShot.Debug
  else if AWhen = 'running' then
    Result := GContextShot.Debug and not GContextShot.Paused
  else if AWhen = 'paused' then
    Result := GContextShot.Paused
  else if AWhen = 'stoppable' then
    Result := Busy
  else if AWhen = 'messages' then
    Result := Length(MessageArea.ErrorRows) > 0
  else
    { a condition this shell does not know: gen-ide-menus.py's CONDITIONS and this list go together }
    raise EArgumentException.Create($'no context "{AWhen}"');
end;

procedure TIdeShell.MainMenuPopup(Sender: TObject);
begin
  { what differs from form to form (Lock Controls) }
  CheckViewItems;
  { the Window menu's open windows (made as it opens) }
  if Sender = WindowMenuItem then
    WindowMenuPopup(Sender);

  Inc(GContextBatch);
  try
    RefreshIdeMenu(Sender as TMenuItem);
  finally
    Dec(GContextBatch);
    GContextShotValid := False;
  end;
end;

procedure TIdeShell.RefreshCommandStates;
begin
  Inc(GContextBatch);
  try
    RefreshIdeToolBar(Tools);
    RefreshIdeToolBar(CodeTools);
    for var Index := 0 to Menu.Items.Count - 1 do
      RefreshIdeMenu(Menu.Items[Index]);
  finally
    Dec(GContextBatch);
    GContextShotValid := False;
  end;
end;

function TIdeShell.DesignSelectionStatus: string;
begin
  Result := '';
  var Design := FormDesigner.ActiveDesign;
  if Design = nil then
    Exit;
  if Design.Designer.SelectionCount > 1 then
    Exit(Format(SRes(@SStatusSelected), [Design.Designer.SelectionCount]));
  { nothing chosen: the form itself }
  var Component := if Design.Designer.SelectionCount = 0 then nil else Design.Designer.ComponentOf(Design.Designer.Selection[0]);
  if (Component = nil) or (Component = Design.Surface) then
    Exit(if Design.IsDataModule then Design.Surface.Name else
      Format('%s  %d × %d', [Design.Surface.Name, Round(Design.Surface.Width), Round(Design.Surface.Height)]));
  Result := Component.Name;
  if Component is TControl then
    Result := Format('%s  %d, %d  %d × %d', [Component.Name, TControl(Component).Left, TControl(Component).Top,
      TControl(Component).Width, TControl(Component).Height]);
end;

procedure TIdeShell.UpdateStatus(Sender: TObject);
begin
  Runner.WatchProgram;
  RefreshCommandStates;
  { Autorecover: the unsaved edits kept every few minutes (not in a test run: the user's folder) }
  if Options.AutoRecover and not Vcl.Base.Forms.Application.Unattended then
  begin
    if NextRecoverSave = 0 then
      NextRecoverSave := GetTickCount64 + UInt64(Max(1, Options.AutoRecoverMinutes)) * 60000
    else if GetTickCount64 >= NextRecoverSave then
    begin
      NextRecoverSave := 0;
      SaveRecovery;
    end;
  end;
  { the dock makes tab groups as panels move: they get the IDE's look too }
  ApplyTabLook(Self);
  HighlightFocusedPanel;
  WatchProjectFiles;
  Testing.Tick;
  { a file changed outside: its editor's text read again, then the form made again from its file }
  FileSync.CheckFiles;
  FormDesigner.CheckFormFiles;
  FileSync.Notify;
  MinimapPreview.Check;
  ModuleApi.Tick;
  { Follow the Editor: another tab in front - its file selected in the file explorer }
  if Options.FilesFollow and (Tabs.ActivePage <> FollowedPage) then
  begin
    FollowedPage := Tabs.ActivePage;
    FilesLocate(True);
  end;
  FormDesigner.PlaceDesigns;
  { a unit in front: its structure (read again when it changed) }
  if (FormDesigner.ActiveDesign = nil) and Assigned(ActiveEditor) then
  begin
    RefreshCodeStructure;
    FollowCaretInStructure;
  end;
  var Editor := ActiveEditor;
  if Assigned(Editor) and Assigned(NavBarOf(Editor)) then
    UpdateNavBar(NavBarOf(Editor));
  StatusLine.Update;
  { each tab's modified mark: its unit or its form }
  for var Index := 0 to Tabs.PageCount - 1 do
  begin
    var Page := Tabs.Pages[Index];
    var Dirty := (Page.ControlCount > 0) and (Page.Controls[0] is TCodeEditor) and TCodeEditor(Page.Controls[0]).Modified;
    var OnPage := FormDesigner.DesignOnPage(Page);
    if Assigned(OnPage) and OnPage.Modified then
      Dirty := True;
    if Page.Modified <> Dirty then
      Page.Modified := Dirty;
  end;
  { Code or Design, as the tab in front }
  var MarkdownNow := MarkdownPreviewOf(Tabs.ActivePage);
  if (Assigned(MarkdownNow) <> ViewTabsMarkdown) or (ViewTabs.Visible <> HasViewTabs(Tabs.ActivePage)) then
    ArrangeViewTabs;
  var ViewIndex := if Assigned(MarkdownNow) then (if MarkdownNow.Visible then 1 else 0)
    else if Assigned(ModelViewer) and ModelViewer.PageShowing(Tabs.ActivePage) then ModelTabIndex
    else if Assigned(FormDesigner.ActiveDesign) or FormDesigner.FormTextShowing then DesignTabIndex else CodeTabIndex;
  if ViewTabs.TabIndex <> ViewIndex then
  begin
    SyncingViewTabs := True;
    try
      ViewTabs.TabIndex := ViewIndex;
    finally
      SyncingViewTabs := False;
    end;
  end;
  SyncCodeTools;
end;

procedure TIdeShell.ApplyLanguage;
begin
  { Delphi's: an IDE running elevated says so in its title }
  Caption := SRes(@SShellCaption) + (if IdeIsElevated then SRes(@SShellCaptionAdmin) else '');
  UpdateTitleBar;
  { the tree's own nodes (Build Configurations, Target Platforms) }
  if Assigned(Tree) and (FFolder <> '') then
    FillProjectTree;
  if Assigned(Output) then
  begin
    Output.Columns[0].Caption := SRes(@SOutputTime);
    Output.Columns[1].Caption := SRes(@SOutputType);
    Output.Columns[2].Caption := SRes(@SOutputMessage);
  end;
  if Assigned(StartPage.WelcomeTab) then
  begin
    StartPage.WelcomeTab.Caption := SRes(@SWelcomeTab);
    StartPage.FillWelcome;
  end;
  for var Panel in Panels do
    if Panel.PanelId = 'project' then Panel.Title := SRes(@SPanelProject)
    else if Panel.PanelId = 'inspector' then Panel.Title := SRes(@SPanelInspector)
    else if Panel.PanelId = 'output' then Panel.Title := SRes(@SPanelOutput)
    else if Panel.PanelId = 'errors' then Panel.Title := MessageArea.ErrorsTitle
    else if Panel.PanelId = 'search' then Panel.Title := SRes(@SPanelSearchResults)
    else if Panel.PanelId = 'refactorings' then Panel.Title := SRes(@SRefactorings)
    else if Panel.PanelId = 'bookmarks' then Panel.Title := PlainCaption(SRes(@SCmdViewBookmarks))
    else if Panel.PanelId = 'macros' then Panel.Title := PlainCaption(SRes(@SCmdViewMacroLibrary))
    else if Panel.PanelId = 'callstack' then Panel.Title := PlainCaption(SRes(@SCmdViewDebugCallStack))
    else if Panel.PanelId = 'locals' then Panel.Title := PlainCaption(SRes(@SCmdViewDebugLocalVariables))
    else if Panel.PanelId = 'watches' then Panel.Title := PlainCaption(SRes(@SCmdViewDebugWatches))
    else if Panel.PanelId = 'breakpoints' then Panel.Title := PlainCaption(SRes(@SCmdViewDebugBreakpoints))
    else if Panel.PanelId = 'changes' then Panel.Title := SRes(@SGitChanges)
    else if Panel.PanelId = 'gitHistory' then Panel.Title := PlainCaption(SRes(@SCmdViewGitHistory))
    else if Panel.PanelId = 'help' then Panel.Title := PlainCaption(SRes(@SCmdHelpDocuments))
    else if Panel.PanelId = 'dataExplorer' then Panel.Title := PlainCaption(SRes(@SCmdViewDataExplorer))
    else if Panel.PanelId = 'tests' then Panel.Title := PlainCaption(SRes(@SCmdViewTestExplorer))
    else if Panel.PanelId = 'todo' then Panel.Title := PlainCaption(SRes(@SCmdViewToDoList))
    else if Panel.PanelId = 'events' then Panel.Title := PlainCaption(SRes(@SCmdViewDebugEventLog))
    else if Panel.PanelId = 'programLog' then Panel.Title := PlainCaption(SRes(@SCmdViewDebugProgramLog))
    else if Panel.PanelId = 'threads' then Panel.Title := PlainCaption(SRes(@SCmdViewDebugThreads))
    else if Panel.PanelId = 'modules' then Panel.Title := PlainCaption(SRes(@SCmdViewDebugModules))
    else if Panel.PanelId = 'leaks' then Panel.Title := PlainCaption(SRes(@SCmdViewDebugMemoryLeaks))
    else if Panel.PanelId = 'cpu' then Panel.Title := PlainCaption(SRes(@SCmdViewDebugCpu))
    else if Panel.PanelId = 'classes' then Panel.Title := PlainCaption(SRes(@SCmdViewClassExplorer))
    else if Panel.PanelId = 'positioner' then Panel.Title := SRes(@SPanelPositioner)
    else if Panel.PanelId = 'hierarchy' then Panel.Title := PlainCaption(SRes(@SCmdSearchCallHierarchy)).Replace('(&H)', '')
    else if Panel.PanelId = 'files' then Panel.Title := PlainCaption(SRes(@SCmdViewFileExplorer))
    else if Panel.PanelId = 'metrics' then Panel.Title := PlainCaption(SRes(@SCmdViewCodeMetrics))
    else if Panel.PanelId = 'profiler' then Panel.Title := SRes(@SPanelProfiler)
    else if Panel.PanelId = 'diagnostics' then Panel.Title := SRes(@SPanelDiagnostics)
    else if Panel.PanelId = 'heapSnapshots' then Panel.Title := SRes(@SPanelHeapSnapshots)
    else if Panel.PanelId = 'dependencies' then Panel.Title := PlainCaption(SRes(@SCmdViewUnitDependencies))
    else if Panel.PanelId = 'terminal' then Panel.Title := SRes(@SPanelTerminal)
    else if Panel.PanelId = 'programRun' then Runner.ShowTerminalTitle
    else if Panel.PanelId = 'assistant' then Panel.Title := SRes(@SPanelAssistant)
    else if Panel.PanelId = 'structure' then Panel.Title := SRes(@SPanelStructure)
    else if Panel.PanelId = 'palette' then Panel.Title := SRes(@SPanelPalette);
  BuildMenu;
  BuildToolBar;
  { the tabs under the editor (Code, Design, Model), and the structure's own nodes }
  if Assigned(ViewTabs) and Assigned(Tabs) then
    ArrangeViewTabs;
  if StructureIsCode then
  begin
    StructureSignature := '';
    RefreshCodeStructure;
  end;
  if Assigned(HelpArea) then
    HelpArea.FollowLanguage;
end;

{ Delphi 13's main menu (IdeMenus), in the current language, the language
  items checked; built again on a language change }
procedure TIdeShell.BuildMenu;
begin
  BuildIdeMenu(Menu);
  CheckViewItems;
  { File > Reopen: the recent projects, made as the menu opens }
  if Assigned(ReopenMenuItem) then
    ReopenMenuItem.OnPopup := ReopenMenuPopup;
  if Assigned(FavoriteMenuItem) then
    FavoriteMenuItem.OnPopup := FavoriteMenuPopup;
  { every top menu: its items greyed as it opens (the Window menu's own items made first, MainMenuPopup) }
  for var Index := 0 to Menu.Items.Count - 1 do
    Menu.Items[Index].OnPopup := MainMenuPopup;
  { the plugins' items (menu.addItem) }
  if Assigned(UiApi) then
    UiApi.AddMenuItems;
  if Assigned(WindowMenuItem) then
    WindowOwnItems := WindowMenuItem.Items.Count;
  { the configured tools at the Tools menu's end (Delphi's), commands tools.external.1 .. 20 }
  if (Length(ExternalTools) > 0) and (Menu.Items.Count > 8) then
  begin
    Menu.Items[8].AddSeparator;
    for var Index := 0 to Min(High(ExternalTools), 19) do
      Menu.Items[8].AddItem(ExternalTools[Index].Title, MenuClickOf('tools.external.' + IntToStr(Index + 1)), '');
  end;
  { the saved desktops at the Desktops menu's top (Delphi's: chosen there) }
  var Saved := Desktops.SavedDesktops;
  if Length(Saved) > 0 then
    for var Index := 0 to Menu.Items.Count - 1 do
      for var ItemIndex := 0 to Menu.Items[Index].Items.Count - 1 do
      begin
        var Item := Menu.Items[Index].Items[ItemIndex];
        if PlainCaption(Item.Caption) = PlainCaption(SRes(@SCmdViewDesktops)) then
        begin
          Item.AddSeparator;
          for var Number := 0 to Min(High(Saved), 19) do
          begin
            var SavedItem := Item.AddItem(Saved[Number], MenuClickOf('view.desktops.item.' + IntToStr(Number + 1)), '');
            SavedItem.Name := 'view.desktops.item.' + IntToStr(Number + 1);
            SavedItem.Checked := SameText(Saved[Number], Desktops.Current);
          end;
        end;
      end;
end;

procedure TIdeShell.FillCodeTools(AMode: Integer);

  procedure AddCodeTool(const ACommand, AIcon: string; AChecked: Boolean = False);
  begin
    var Item := AddCommandButton(CodeTools, ACommand, AIcon);
    Item.Checked := AChecked;
    var Command := FindCommand(ACommand);
    if Assigned(Command) then
      Item.Hint := PlainCaption(Command.Caption) +
        (if Command.Shortcut <> '' then ' (' + Command.Shortcut + ')' else '');
  end;

begin
  CodeToolsMode := AMode;
  { the bar frees a box it hosts with its items }
  ModelViewer.ForgetFlowChoice;
  CodeTools.Items.Clear;
  if AMode in [1, 2] then
  begin
    { a Model tab, a file's or the Model View's: what it shows, its scope, its members, its fit }
    if AMode = 2 then
    begin
      AddCodeTool('view.modelView.classes', 'board', not ModelViewer.Units);
      AddCodeTool('view.modelView.units', 'tree', ModelViewer.Units);
      CodeTools.AddSeparator;
    end;
    AddCodeTool('view.modelView.scopeUnit', 'project-unit', ModelViewer.Scope = msUnit);
    AddCodeTool('view.modelView.scopeProject', 'project-app', ModelViewer.Scope = msProject);
    AddCodeTool('view.modelView.scopeGroup', 'project-group', ModelViewer.Scope = msGroup);
    CodeTools.AddSeparator;
    AddCodeTool('view.modelView.expandAll', 'expand');
    AddCodeTool('view.modelView.collapseAll', 'collapse');
    AddCodeTool('view.modelView.fit', 'zoom-actual');
    AddCodeTool('view.modelView.resetLayout', 'layout');
    Exit;
  end;
  { a Markdown file's preview: the way back to its text, and what is done with the page }
  if AMode = 6 then
  begin
    AddCodeTool('view.markdownPreview', 'eye', True);
    CodeTools.AddSeparator;
    AddCodeTool('file.print', 'printer');
    Exit;
  end;
  { a form as text: the way back to the form }
  if AMode = 8 then
  begin
    AddCodeTool('designer.viewAsText', 'code', True);
    Exit;
  end;
  AddCodeTool('edit.undo', 'undo');
  AddCodeTool('edit.redo', 'redo');
  CodeTools.AddSeparator;
  AddCodeTool('search.find', 'search');
  if AMode in [5, 7] then
  begin
    AddCodeTool('search.replace', 'replace');
    CodeTools.AddSeparator;
    if AMode = 7 then
    begin
      AddCodeTool('view.wordWrap', 'wrap', EditorsWordWrap);
      Exit;
    end;
    AddCodeTool('markdown.heading1', 'heading-1');
    AddCodeTool('markdown.heading2', 'heading-2');
    AddCodeTool('markdown.heading3', 'heading-3');
    CodeTools.AddSeparator;
    AddCodeTool('markdown.bold', 'format-bold');
    AddCodeTool('markdown.italic', 'format-italic');
    AddCodeTool('markdown.strikethrough', 'format-strikethrough');
    AddCodeTool('markdown.code', 'code-outline');
    CodeTools.AddSeparator;
    AddCodeTool('markdown.list', 'list-bullet');
    AddCodeTool('markdown.numberedList', 'list-ordered');
    AddCodeTool('markdown.taskList', 'check-outline');
    AddCodeTool('markdown.quote', 'quote');
    CodeTools.AddSeparator;
    AddCodeTool('markdown.link', 'link');
    AddCodeTool('markdown.image', 'image');
    AddCodeTool('markdown.codeBlock', 'code-block-outline');
    AddCodeTool('markdown.table', 'table');
    AddCodeTool('markdown.rule', 'horizontal-rule-outline');
    CodeTools.AddSeparator;
    AddCodeTool('view.wordWrap', 'wrap', EditorsWordWrap);
    AddCodeTool('view.markdownPreview', 'eye');
    Exit;
  end;
  AddCodeTool('edit.formatSource', 'code');
  AddCodeTool('view.flowchart', 'flowchart', AMode = 4);
  if AMode = 4 then
  begin
    { the flowchart beside the text: the variable followed, its data lines }
    ModelViewer.AddFlowChoice(CodeTools);
    AddCodeTool('view.flowchart.data', 'tree', ModelViewer.FlowData);
  end;
  var Hidden := ',' + LowerCase(Options.HiddenTools) + ',';
  { only a unit that has a form }
  if CodeToolsForm and (Pos(',bar:view,', Hidden) = 0) and (Pos(',view.toggleformunit,', Hidden) = 0) then
    AddCodeTool('view.toggleFormUnit', 'tab-next');
end;

{ the bar over the editor: the editor's buttons, or the model tab's when a file's Model tab is in front }
procedure TIdeShell.SyncCodeTools(AForce: Boolean);
begin
  if not Assigned(CodeTools) or not Assigned(ModelViewer) or not Assigned(Tabs) then
    Exit;
  var Mode := CodeToolsModeNow;
  var HasForm := Assigned(FormDesigner) and Assigned(FormDesigner.DesignOnPage(Tabs.ActivePage));
  { a unit whose form is not open: looked for once, as its tab comes to the front }
  if not HasForm and Assigned(Tabs.ActivePage) and (Mode in [0, 4]) then
    HasForm := if CodeToolsPage = Tabs.ActivePage then CodeToolsForm
      else FileExists(ChangeFileExt(Tabs.ActivePage.Hint, '.form'));
  { a flowchart's bar is its page's (the variables are the routine's) }
  if AForce or (Mode <> CodeToolsMode) or (HasForm <> CodeToolsForm) or ((Mode = 4) and (CodeToolsPage <> Tabs.ActivePage)) then
  begin
    CodeToolsForm := HasForm;
    FillCodeTools(Mode);
  end;
  CodeToolsPage := Tabs.ActivePage;
end;

function TIdeShell.IsTextInFront: Boolean;
begin
  Result := not (CodeToolsModeNow in [1, 2, 6]);
end;

function TIdeShell.CodeToolsModeNow: Integer;
begin
  if ModelViewer.Owns(Tabs.ActivePage) then
    Result := 2
  else if ModelViewer.PageShowing(Tabs.ActivePage) then
    Result := 1
  else if Assigned(FormDesigner) and FormDesigner.FormTextShowing then
    Result := 8
  else if ModelViewer.FlowShowing(Tabs.ActivePage) then
    Result := 4
  else if Assigned(MarkdownPreviewOf(Tabs.ActivePage)) then
    Result := if MarkdownPreviewOf(Tabs.ActivePage).Visible then 6 else 5
  else if Assigned(Tabs.ActivePage) and not IsPascalSource(Tabs.ActivePage.Hint) and
    Assigned(EditorOnPage(Tabs.ActivePage)) then
    Result := 7
  else
    Result := 0;
end;

procedure TIdeShell.BuildToolBar;
begin
  BuildIdeToolBar(Tools, Options.HiddenTools + ',bar:align,view.toggleFormUnit');
  if Assigned(UiApi) then
    UiApi.AddToolButtons;

  if Assigned(CodeTools) and Assigned(ModelViewer) and Assigned(Tabs) then
    SyncCodeTools(True)
  else
    FillCodeTools(0);

  { Show Captions: the button's command title (its hint without the shortcut) beside the icon }
  if not Options.ToolCaptions then
    Exit;
  for var Index := 0 to Tools.Items.Count - 1 do
  begin
    var Item := Tools.Items[Index];
    if Item.Hint = '' then
      Continue;
    var Title := Item.Hint;
    var ShortcutAt := Title.LastIndexOf(' (');
    if (ShortcutAt > 0) and Title.EndsWith(')') then
      Title := Title.Substring(0, ShortcutAt);
    Item.Caption := PlainCaption(Title).TrimRight(['.']);
    Item.DisplayStyle := dsIconAndText;
  end;
end;

{ an id in or out of the hidden list, the bar built again, the choice kept }
procedure TIdeShell.ToggleHiddenTool(const AId: string);
begin
  var Items := TStringList.Create;
  try
    Items.CommaText := Options.HiddenTools;
    var At := Items.IndexOf(AId);
    if At >= 0 then
      Items.Delete(At)
    else
      Items.Add(AId);
    Options.HiddenTools := Items.CommaText;
  finally
    Items.Free;
  end;
  Settings.SaveOptions;
  BuildToolBar;
  CheckViewItems;
end;

{ Delphi's Customize: every button with a check box (checked: shown) }
procedure TIdeShell.CustomizeToolBar;
begin
  var Dialog := ModalDialog(PlainCaption(SRes(@SCmdViewToolbarsCustomize)), dsMedium);
  try
    var List := TListBox.Create(Dialog);
    List.Parent := Dialog;
    List.ShowCheckBoxes := True;
    var Hidden := ',' + LowerCase(Options.HiddenTools) + ',';
    { the buttons (not the groups' separators), in the list's order }
    var Listed: TArray<Integer> := nil;
    for var Index := 0 to High(ToolEntries) do
      if ToolEntries[Index].Id <> '-' then
        Listed := Listed + [Index];
    for var Index in Listed do
    begin
      var Tool := ToolEntries[Index];
      var Command := FindCommand(Tool.Id);
      var Title := if Assigned(Command) then DialogCaption(Command.Caption) else Tool.Id;
      { File > New's items: 'Form' alone is View > Forms' too }
      if Tool.Id.StartsWith('file.new.') then
        Title := PlainCaption(SRes(@SCmdFileNew)) + ' - ' + Title;
      List.Items.Add(Title).Checked := Pos(',' + LowerCase(Tool.Id) + ',', Hidden) = 0;
    end;
    DialogButtons(Dialog);
    ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;
    { the whole bars stay as they were; the buttons as checked }
    var Items := TStringList.Create;
    try
      Items.CommaText := Options.HiddenTools;
      for var Index := Items.Count - 1 downto 0 do
        if not Items[Index].StartsWith('bar:') then
          Items.Delete(Index);
      for var Index := 0 to High(Listed) do
        if (Index < List.Items.Count) and not List.Items[Index].Checked then
          Items.Add(ToolEntries[Listed[Index]].Id);
      Options.HiddenTools := Items.CommaText;
    finally
      Items.Free;
    end;
    Settings.SaveOptions;
    BuildToolBar;
  finally
    Dialog.Free;
  end;
end;

type
  { the tool bar's menu: a bar shown or hidden, or Customize }
  TToolBarMenuHolder = class(TComponent)
  public
    Shell: TIdeShell;
    Id: string;
    procedure Click(Sender: TObject);
  end;

procedure TToolBarMenuHolder.Click(Sender: TObject);
begin
  ExecuteCommand(Id);
end;

procedure TIdeShell.ToolBarContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
begin
  Handled := True;
  var Popup := TPopupMenu.Create(Self);
  var Hidden := ',' + LowerCase(Options.HiddenTools) + ',';
  for var Bar in ['standard', 'view', 'debug', 'desktop'] do
  begin
    var Id := 'view.toolbars.' + Bar;
    var Command := FindCommand(Id);
    var Holder := TToolBarMenuHolder.Create(Popup);
    Holder.Shell := Self;
    Holder.Id := Id;
    Popup.AddItem((if Pos(',bar:' + Bar + ',', Hidden) = 0 then #$2713 + ' ' else '    ') +
      (if Assigned(Command) then Command.Caption else Bar), Holder.Click);
  end;
  Popup.AddSeparator;
  var CaptionsHolder := TToolBarMenuHolder.Create(Popup);
  CaptionsHolder.Shell := Self;
  CaptionsHolder.Id := 'view.toolbars.captions';
  var Captions := FindCommand(CaptionsHolder.Id);
  Popup.AddItem((if Options.ToolCaptions then #$2713 + ' ' else '    ') +
    (if Assigned(Captions) then Captions.Caption else CaptionsHolder.Id), CaptionsHolder.Click);
  var Holder := TToolBarMenuHolder.Create(Popup);
  Holder.Shell := Self;
  Holder.Id := 'view.toolbars.customize';
  var Customize := FindCommand(Holder.Id);
  Popup.AddItem('    ' + (if Assigned(Customize) then Customize.Caption else Holder.Id), Holder.Click);
  var At := Tools.ClientToScreen(MousePos);
  Popup.Popup(At.X, At.Y);
end;

{ a release tag ("v0.2.0") newer than ACurrent ("0.1.0"): its numbers compared in turn }
{ the release's file to install: a setup .exe, else another .exe, else a .zip (its name and its download address); none: '' }
function PickUpdateAsset(ARelease: TJsonObject; out AName, AUrl: string): Boolean;
begin
  AName := '';
  AUrl := '';
  Result := False;
  if (ARelease = nil) or not ARelease.Contains('assets') then
    Exit;
  var Assets := ARelease.A['assets'];
  var Best := 0;
  for var Index := 0 to Assets.Count - 1 do
  begin
    var Asset := Assets.O[Index];
    var Name := LowerCase(Asset.S['name']);
    var Rank := if Name.EndsWith('.exe') and Name.Contains('setup') then 3 else if Name.EndsWith('.exe') then 2
      else if Name.EndsWith('.zip') then 1 else 0;
    if Rank > Best then
    begin
      Best := Rank;
      AName := Asset.S['name'];
      AUrl := Asset.S['browser_download_url'];
    end;
  end;
  Result := (Best > 0) and (AUrl <> '');
end;

function VersionNewer(const ATag, ACurrent: string): Boolean;
begin
  Result := False;
  var Theirs := ATag.TrimLeft(['v', 'V']).Split(['.', '-']);
  var Ours := ACurrent.TrimLeft(['v', 'V']).Split(['.', '-']);
  for var Index := 0 to 2 do
  begin
    var Their := if Index <= High(Theirs) then StrToIntDef(Theirs[Index], 0) else 0;
    var Our := if Index <= High(Ours) then StrToIntDef(Ours[Index], 0) else 0;
    if Their <> Our then
      Exit(Their > Our);
  end;
end;

{ the editor's whole text replaced as one undo step (below) }

{ File > New > Other: AId makes a project, not a file of one }
function IsNewProjectId(const AId: string): Boolean;
begin
  Result := (AId = 'file.new.vclApp') or (AId = 'file.new.consoleApp') or (AId = 'file.new.library') or
    (AId = 'file.new.activeX') or (AId = 'file.new.package') or (AId = 'file.new.testProject');
end;

{ what File > New > Other says of one of its items; '' of another command }
function NewItemAbout(const AId: string): string;
begin
  Result := '';
  if AId = 'file.new.vclApp' then
    Result := SRes(@SNewAboutVclApp)
  else if AId = 'file.new.consoleApp' then
    Result := SRes(@SNewAboutConsoleApp)
  else if AId = 'file.new.library' then
    Result := SRes(@SNewAboutLibrary)
  else if AId = 'file.new.activeX' then
    Result := SRes(@SNewAboutActiveX)
  else if AId = 'file.new.package' then
    Result := SRes(@SNewAboutPackage)
  else if AId = 'file.new.testProject' then
    Result := SRes(@SNewAboutTestProject)
  else if AId = 'file.new.form' then
    Result := SRes(@SNewAboutForm)
  else if AId = 'file.new.dialog' then
    Result := SRes(@SNewAboutDialog)
  else if AId = 'file.new.unit' then
    Result := SRes(@SNewAboutUnit)
  else if AId = 'file.new.frame' then
    Result := SRes(@SNewAboutFrame)
  else if AId = 'file.new.dataModule' then
    Result := SRes(@SNewAboutDataModule)
  else if AId = 'file.new.testCase' then
    Result := SRes(@SNewAboutTestCase);
end;

procedure TIdeShell.BindCommands;
begin
  Router.Route('file.open', procedure begin ChooseFile; end);
  Router.Route('file.openProject', procedure begin ChooseFolder; end);
  Router.Route('file.save', procedure begin SaveActive; end);
  Router.Route('file.saveAll', procedure begin SaveAll; end);
  Router.Route('file.exit', procedure begin Close; end);
  Router.Route('project.information', procedure begin ProjectArea.ProjectInformationDialog; end);
  Router.Route('project.syntaxCheck', procedure begin SaveAll; ProjectArea.BuildProject('check'); end);
  { Compile (Ctrl+F9): what changed; Build (Shift+F9): everything again (lumi rebuild) }
  Router.Route(['project.compile', 'project.build'], procedure(const AId: string)
    begin
      ProjectArea.BuildWithDependencies(if AId = 'project.build' then 'rebuild' else 'build');
    end);
  Router.Route('project.dependencies', procedure begin ProjectArea.ProjectDependenciesDialog; end);

  { every project of the group in turn (no group: the one), stopping at the first that fails; the active one again }
  Router.Route(['project.compileAll', 'project.buildAll'], procedure(const AId: string)
    begin
      SaveAll;
      var Active := FFolder;
      var Projects := if Length(ProjectArea.GroupProjects) > 0 then ProjectArea.BuildOrder(ProjectArea.GroupProjects) else [FFolder];
      try
        for var Project in Projects do
        begin
          FFolder := Project;
          ProjectArea.BuildProject(if AId = 'project.buildAll' then 'rebuild' else 'build');
          if not LastBuildOk then
            Break;
        end;
      finally
        FFolder := Active;
      end;
    end);

  { Delphi's Find References (Shift+Ctrl+Enter): the name at the caret as a whole word in the project's sources and
    forms, into Search Results; Find Local References: the same in the file in front }
  Router.Route(['search.findReferences', 'search.findLocalReferences'], procedure(const AId: string)
    begin
      var Editor := ActiveEditor;
      if (Editor = nil) or (Tabs.ActivePage = nil) then
        Exit;
      var Name := Editor.WordAtTextPosition(Editor.TextPosition);
      if not IsValidIdent(Name) then
      begin
        Log(SRes(@SNoWordAtCaret));
        Exit;
      end;
      { no project open: the file alone }
      if (AId = 'search.findLocalReferences') or (FFolder = '') then
        FindInFiles('\b' + Name + '\b', ExtractFileName(Tabs.ActivePage.Hint), ExtractFilePath(Tabs.ActivePage.Hint),
          False, True)
      else
        FindInFiles('\b' + Name + '\b', '*.pas;*.fpr;*.dpr;*.inc;*.form', FFolder, False, True);
    end);

  { the project's program file (the project file's main) }
  { Delphi's New Items (File > New > Other): the kinds of new item the IDE makes, to pick from }
  Router.Route('view.debug.diagnosticTools', procedure begin ViewPanel('diagnostics'); end);
  Router.Route('view.debug.heapSnapshots', procedure begin ViewPanel('heapSnapshots'); end);
  Router.Route('view.debug.cpu', procedure
    begin
      ViewPanel('cpu');
      if Debugging.DebugPaused then
        Debugging.DebugSend('{"cmd":"cpu"}');
    end);

  Router.Route('file.print', procedure
    begin
      var Editor := ActiveEditor;
      if (Editor = nil) or (Tabs.ActivePage = nil) then
        Exit;
      { the page as it shows, not its source }
      var Preview := MarkdownPreviewOf(Tabs.ActivePage);
      if Assigned(Preview) and Preview.Visible then
      begin
        (Preview as TMarkdownViewer).Print;
        Exit;
      end;
      Editor.Print(ExtractFileName(Tabs.ActivePage.Hint));
    end);

  Router.Route('file.new.other', procedure
    begin
      const Template = 'repository:';
      var Projects, Files, Plugins, Templates: TNewItemList;
      Projects.Title := SRes(@SPanelProject);
      Projects.Icon := 'project-app';
      Files.Title := SRes(@SInsightFile);
      Files.Icon := 'file';
      Plugins.Title := SRes(@SNewItemsPlugins);
      Plugins.Icon := 'plugin';
      Templates.Title := SRes(@SNewProjectUserTemplates);
      Templates.Icon := 'project-form';
      { a file and a template are put in the open project }
      if FFolder = '' then
      begin
        Files.Missing := SRes(@SFileSetNoProject);
        Templates.Missing := SRes(@SFileSetNoProject);
      end;
      for var Id in NewItemIds do
        if FindCommand(Id).IsAvailable then
        begin
          var Icon := IconOfCommand(Id);
          if Icon = '' then
            Icon := 'project-tests';
          var Title := PlainCaption(FindCommand(Id).Caption);
          if IsNewProjectId(Id) then
            Projects.Add(Id, Title, Icon, NewItemAbout(Id))
          else
            Files.Add(Id, Title, Icon, NewItemAbout(Id));
        end;
      { the plugins' wizards (wizard.register) }
      for var Wizard in PluginWizards do
        if Assigned(FindCommand(Wizard.Command)) then
          Plugins.Add(Wizard.Command, Wizard.Title, 'plugin', '');
      { the object repository's items }
      if FFolder <> '' then
        for var Name in RepositoryItems do
        begin
          var Item: TRepositoryItem;
          ReadRepositoryItem(RepositoryItemFolder(Name), Item);
          Templates.Add(Template + Name, Item.Title, 'project-form', Item.Description);
        end;
      var Categories: TArray<TNewItemList> := [Projects, Files, Templates];
      if Length(Plugins.Ids) > 0 then
        Categories := Categories + [Plugins];
      var Chosen := ChooseNewItem(Categories);
      if Chosen.StartsWith(Template) then
        UseRepositoryItem(Chosen.Substring(Length(Template)))
      else if Chosen <> '' then
        ExecuteCommand(Chosen);
    end);

  { the project group (Delphi's .groupproj) }
  Router.Route('project.group.add', procedure
    begin
      { a project file chosen, as in Open Project }
      var FileDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
      try
        FileDialog.Filter := 'lumiStudio project (*' + ProjectFileExtension + ')|*' + ProjectFileExtension;
        FileDialog.InitialDir := ExtractFileDir(FFolder);
        if FileDialog.Execute(Handle) and not ProjectArea.AddProjectToGroup(ExtractFileDir(FileDialog.FileName)) then
          ShowMessageBox(SRes(@SAlreadyInGroup, [ProjectNameOf(ExtractFileDir(FileDialog.FileName))]), mkInformation, [mbnOk]);
      finally
        FileDialog.Free;
      end;
    end);

  Router.Route('project.group.open', procedure
    begin
      var FileDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
      try
        FileDialog.Filter := 'Project group (*.lumigroup)|*.lumigroup';
        if FileDialog.Execute(Handle) then
          ProjectArea.OpenGroup(FileDialog.FileName);
      finally
        FileDialog.Free;
      end;
    end);

  Router.Route('project.group.activate', procedure
    begin
      if CanActivateNode(Tree.SelectedNode) then
        TreeNodeDblClick(Tree.SelectedNode);
    end);

  { Remove from Project: a chosen file out of its project (kept on disk, user 2026-12-10), a chosen project out of
    the group (2026-12-02). A file chosen took the active project out of the group before - nothing chosen does. }
  Router.Route('project.remove', procedure
    begin
      var Node := Tree.SelectedNode;
      if not CanRemoveNode(Node) then
        Exit;
      if Assigned(Node) and FileExists(Node.Hint) then
      begin
        { asked, as Delphi does; the file itself stays on the disk }
        if ShowMessageBox(SRes(@SRemoveFromProjectAsk, [ExtractFileName(Node.Hint)]), mkConfirmation, [mbnYes, mbnNo]) = IDYES then
          ProjectArea.RemoveFileFromProject(Node.Hint);
        Exit;
      end;

      { no group (one project open): removing it closes it }
      if ProjectArea.GroupFile = '' then
      begin
        if FFolder <> '' then
          CloseProject;
        Exit;
      end;

      var Folder := SelectedProjectFolder;
      if Node = nil then
        Folder := FFolder;
      if (Folder <> '') and (ShowMessageBox(SRes(@SRemoveFromGroupAsk, [ProjectNameOf(Folder)]), mkConfirmation,
        [mbnYes, mbnNo]) = IDYES) then
        ProjectArea.RemoveProjectFromGroup(Folder);
    end);

  Router.Route('project.addMissing', procedure begin ProjectArea.MissingUnitsDialog; end);
  Router.Route('project.libraryInterface', procedure begin ProjectArea.LibraryInterfaceDialog; end);
  Router.Route('project.removeUnused', procedure begin ProjectArea.UnusedUnitsDialog; end);

  Router.Route('project.add', procedure
    begin
      var FileDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
      try
        FileDialog.Options := FileDialog.Options + [fdoAllowMultiSelect];
        if FileDialog.Execute(Handle) then
        begin
          var Chosen: TArray<string> := nil;
          for var Index := 0 to FileDialog.Files.Count - 1 do
            Chosen := Chosen + [FileDialog.Files[Index]];
          if Chosen = nil then
            Chosen := [FileDialog.FileName];
          ProjectArea.AddFilesToProject(Chosen);
        end;
      finally
        FileDialog.Free;
      end;
    end);

  { Delphi's: Project Options at its Debugger page (the command line, the host, the working folder, the
    environment) }
  Router.Route('run.parameters', procedure
    begin
      if FFolder <> '' then
        Settings.ProjectOptionsDialogFor(FFolder, SRes(@SProjectOptionsFor, [ExtractFileName(ExcludeTrailingPathDelimiter(FFolder))]), 8);
    end);

  Router.Route('project.viewSource', procedure
    begin
      var Main := ProjectArea.ProjectMainFile;
      if FileExists(Main) then
        OpenFile(Main);
    end);

  { Delphi's Find Class (Ctrl+Alt+A): the project's types to pick from, then to the declaration }
  Router.Route('search.findClass', procedure
    begin
      var Names: TArray<string> := nil;
      var Places: TArray<TCodePlace> := nil;
      for var Source in ProjectArea.ProjectSources do
        for var TypeNode in CodeInsight.Outlines.Outline(Source.FileName, Source.Text).Types do
          if TypeNode.Kind in [okClass, okRecord, okInterface] then
          begin
            var Place: TCodePlace;
            Place.FileName := Source.FileName;
            Place.Line := TypeNode.Line;
            Place.Column := TypeNode.Column;
            Names := Names + [TypeNode.Name + '  - ' + ExtractFileName(Source.FileName)];
            Places := Places + [Place];
          end;
      var Chosen := ChooseFrom(PlainCaption(SRes(@SCmdSearchFindClass)), Names);
      if (Chosen >= 0) and (Chosen <= High(Places)) then
        GoToPlace(Places[Chosen]);
    end);

  { Delphi's Use Unit (Alt+F11): a project unit to pick, into the unit in front's uses }
  Router.Route('refactor.useUnit', procedure
    begin
      var Editor := ActiveEditor;
      if (Editor = nil) or (Tabs.ActivePage = nil) then
        Exit;
      { the project's units this one does not use yet }
      var Used: TArray<string>;
      var Outline := ParseOutline(Editor.Text);
      try
        Used := Outline.UsedUnits;
      finally
        Outline.Free;
      end;
      var Units: TArray<string> := nil;
      for var UnitFile in ProjectArea.ProjectUnits do
        if not SameText(UnitFile, Tabs.ActivePage.Hint) and
          not IsListed(ChangeFileExt(ExtractFileName(UnitFile), ''), Used) then
          Units := Units + [ChangeFileExt(ExtractFileName(UnitFile), '')];
      if Units = nil then
      begin
        Log(SRes(@SNoUnitToUse));
        Exit;
      end;
      var Chosen := ChooseFrom(PlainCaption(SRes(@SCmdRefactorUseUnit)), Units);
      if (Chosen >= 0) and (Chosen <= High(Units)) and AddUsesUnit(Editor, Units[Chosen], True) then
        Log(SRes(@SUnitAdded, [Units[Chosen]]));
    end);

  { the next editor tab (Delphi's Next Window), and the list of them (Window List, Alt+0) }
  Router.Route('window.next', procedure
    begin
      var Windows_ := OpenWindows;
      if Length(Windows_) < 2 then
        Exit;
      ShowWindow(Windows_[(TArray.IndexOf<TObject>(Windows_, FrontWindow) + 1) mod Length(Windows_)]);
    end);

  Router.Route('window.deleteFileSet', procedure begin Desktops.DeleteFileSetsDialog; end);

  Router.Route('window.list', procedure
    begin
      var Windows_ := OpenWindows;
      var Titles: TArray<string> := nil;
      for var Window in Windows_ do
        Titles := Titles + [WindowTitle(Window)];
      var Chosen := ChooseFrom(PlainCaption(SRes(@SCmdWindowList)), Titles);
      if (Chosen >= 0) and (Chosen <= High(Windows_)) then
        ShowWindow(Windows_[Chosen]);
    end);

  { About: the program, its file and when it was built (no version scheme yet) }
  { Check for Updates: the latest GitHub release's tag against IdeVersion (the user asks: every answer is shown) }
  Router.Route('help.checkUpdates', procedure begin CheckUpdates(False); end);

  Router.Route('search.findError', procedure
  begin
    var Address := '';
    if InputQuery(DialogCaption(SRes(@SCmdSearchFindError)), SRes(@SPromptErrorAddress), Address) and (Trim(Address) <> '') and
      not FindErrorAt(Address) then
      ShowMessageBox(Format(SRes(@SFindErrorNotFound), [Trim(Address)]), mkWarning);
  end);

  Router.Route('help.bugReport', procedure begin HelpArea.CreateBugReport; end);
  Vcl.Base.Forms.ErrorReportCaption := function: string begin Result := SRes(@SBugReportButton); end;
  Vcl.Base.Forms.ErrorReportAction := procedure(const AReport: string) begin HelpArea.ReportError(AReport); end;
  Router.Route('help.about', procedure begin HelpArea.AboutDialog; end);

  { Delphi's F9: under the debugger (paused: on) }
  Router.Route('run.run', procedure begin Debugging.DebugRun; end);
  Router.Route('run.withoutDebugging', procedure begin ProjectArea.BuildWithDependencies('build'); if LastBuildOk then Runner.RunProgram; end);
  Router.Route('run.stepOver', procedure begin Debugging.DebugStep(False); end);
  Router.Route('run.traceInto', procedure begin Debugging.DebugStep(True); end);

  Router.Route('run.addBreakpoint.module', procedure
  begin
    { Delphi's module load breakpoint: the program stops when that module is loaded }
    var Module := '';
    if InputQuery(DialogCaption(SRes(@SCmdRunAddBreakpointModule)), SRes(@SPromptModuleName), Module) and (Trim(Module) <> '') then
      Debugging.SetModuleBreakpoint(Module, True);
  end);

  { Delphi's Add Source Breakpoint / Add Address Breakpoint: the properties dialog with the place to fill in }
  Router.Route('run.addBreakpoint.source', procedure begin Debugging.AddBreakpointDialog(False); end);
  Router.Route('run.addBreakpoint.address', procedure begin Debugging.AddBreakpointDialog(True); end);

  Router.Route('run.addBreakpoint.data', procedure
  begin
    { Delphi's data breakpoint: a variable's writes stop the program (paused: its address is known) }
    var Expression := ExpressionAtCaret;
    if Debugging.DebugPaused and InputQuery(DialogCaption(SRes(@SCmdRunAddBreakpointData)), SRes(@SPromptExpression), Expression) and
      (Trim(Expression) <> '') then
      Debugging.DebugWatch(Trim(Expression));
  end);

  Router.Route('run.pause', procedure begin if Debugging.DebugRunning and not Debugging.DebugPaused then Debugging.DebugSend('{"cmd":"pause"}'); end);
  Router.Route('run.toggleBreakpoint', procedure begin Debugging.ToggleBreakpoint; end);
  Router.Route('help.contents', procedure begin HelpArea.ShowHelp; end);
  Router.Route('help.documents', procedure begin HelpArea.ShowDocuments; end);

  { File > New > Package: beside the open project, in its group (Delphi adds it to the project group) }
  Router.Route('file.new.package', procedure begin NewProjects.NewProjectDialog('package', False); end);

  Router.Route('component.packageEditor', procedure begin PackageEditor.ShowEditor; end);

  Router.Route('component.new', procedure begin ComponentWizards.NewComponent; end);

  { Component > Install Component: a unit into a package - one of the group's, or a new one }
  Router.Route('component.install', procedure begin ComponentWizards.InstallComponent; end);
  { Component > Import Component: a type library as a unit (IdeTypeLibImport) }
  Router.Route('component.import', procedure begin ComponentWizards.ImportComponent; end);

  Router.Route('help.whatsNew', procedure begin Win32.UI.Shell.ShellExecuteW(0, 'open', PWideChar(UnicodeString(IdeReleaseNotesUrl)), nil, nil, SW_SHOWNORMAL); end);

  { Shift+F7: into the call, to the next line that has source (the debugger stops only on those) }
  Router.Route('run.traceToNextLine', procedure begin Debugging.DebugNextLine; end);

  Router.Route('file.saveProjectAs', procedure
    begin
      var FolderDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
      try
        FolderDialog.Options := [fdoPickFolders];
        if FolderDialog.Execute(Handle) then
        begin
          { files there already are not written over unasked }
          var Taken := ProjectArea.SaveProjectAsConflicts(FolderDialog.FileName);
          if (Taken > 0) and (Vcl.Base.Dialogs.ShowMessageBox(SRes(@SAskReplaceFiles, [FolderDialog.FileName, Taken]),
            mkConfirmation, [mbnYes, mbnNo]) <> IDYES) then
            Exit;
          var Failure := ProjectArea.SaveProjectAs(FolderDialog.FileName);
          if Failure <> '' then
            Vcl.Base.Dialogs.ShowMessageBox(Failure, mkError);
        end;
      finally
        FolderDialog.Free;
      end;
    end);

  { Project > Deployment: built, then what it needs copied into a folder chosen (Delphi's Deployment Manager
    deploys the same: the program, its run-time packages, its files) }
  { Project > Deployment: lumi package - the program with what it runs on in out\dist, signed when the project
    signs, and its Inno Setup installer (docs\design\project-lifecycle.md 10); the installer shown in Explorer }
  Router.Route('project.runtimeDependencies', procedure begin ProjectArea.RuntimeDependenciesDialog; end);
  Router.Route('project.deployment', procedure
    begin
      SaveAll;
      ProjectArea.BuildProject('package');
      if LastBuildOk and (LastInstaller <> '') and FileExists(LastInstaller) and not Vcl.Base.Forms.Application.Unattended then
        Win32.UI.Shell.ShellExecuteW(0, 'open', 'explorer.exe', PWideChar(UnicodeString('/select,"' + LastInstaller + '"')),
          nil, SW_SHOWNORMAL);
    end);
  Router.Route('project.manual.generate', procedure begin ManualArea.GenerateAndShow; end);
  Router.Route('project.manual.check', procedure begin ManualArea.CheckTexts; end);
  Router.Route('project.manual.edit', procedure begin ManualArea.EditShownForm; end);
  { the project's own installer.iss (lumi package --eject makes it of the generated script once), opened }
  Router.Route('project.installer.edit', procedure
    begin
      var Script := ProjectArea.OwnInstallerScript;
      if not FileExists(Script) then
      begin
        var Output := '';
        RunToEnd(LumiExePath, ['package', FFolder, '--eject'], Output);
        if not FileExists(Script) then
        begin
          Log(Trim(Output), okError);
          ShowBottomPanel('output');
          Exit;
        end;
        FillProjectTree;
      end;
      OpenFile(Script);
    end);
  { installer.custom.iss: added to the generated script - what it does not know (registry, file types, [Code]) }
  Router.Route('project.installer.custom', procedure
    begin
      var Script := IncludeTrailingPathDelimiter(FFolder) + CustomScriptName;
      if not FileExists(Script) then
      begin
        TFile.WriteAllText(Script, '; ' + CustomScriptName + ': added at the end of the installer script lumi package' +
          sLineBreak + '; makes (Inno Setup: https://jrsoftware.org/ishelp/).' + sLineBreak + sLineBreak +
          '[Registry]' + sLineBreak + sLineBreak + '[Code]' + sLineBreak, TEncoding.UTF8);
        FillProjectTree;
      end;
      OpenFile(Script);
    end);
  { the script compiled without an installer: its errors in Messages, at their lines }
  Router.Route('project.installer.check', procedure
    begin
      SaveAll;
      ProjectArea.BuildProject('package --check');
    end);

  Router.Route('project.languages.add', procedure
    begin
      var Code := '';
      if not InputQuery(SRes(@SLanguageAddTitle), SRes(@SPromptLanguageCode), Code) or (Trim(Code) = '') then
        Exit;
      { the strings are read from the files: what is typed but not saved too }
      SaveAll;
      if ProjectArea.AddProjectLanguage(Code) then
        OpenFile(ProjectArea.ProjectLanguageFile(Trim(Code)))
      else
        ShowMessageBox(SRes(@SLanguageNotAdded, [Trim(Code)]), mkWarning, [mbnOk]);
    end);

  Router.Route('project.languages.remove', procedure
    begin
      var Codes := ProjectArea.ProjectLanguageCodes;
      var Chosen := ChooseFrom(SRes(@SLanguageRemoveTitle), Codes);
      if (Chosen >= 0) and (Chosen <= High(Codes)) and
        (ShowMessageBox(SRes(@SLanguageRemoveAsk, [Codes[Chosen]]), mkConfirmation, [mbnYes, mbnNo]) = IDYES) then
        ProjectArea.RemoveProjectLanguage(Codes[Chosen]);
    end);

  Router.Route('project.languages.update', procedure begin SaveAll; ProjectArea.UpdateProjectLanguages; end);

  Router.Route('view.newEditWindow', procedure
    begin
      var Window := NewEditWindow(ActiveEditor);
      if Assigned(Window) then
        Window.Show;
    end);

  Router.Route('tools.templateLibraries', procedure begin ShowTemplateLibraries(Self); end);
  Router.Route('tools.repository', procedure begin ShowRepository(Self); end);
  Router.Route('tools.serviceRoutes', procedure begin ServiceRoutes.Show; end);
  Router.Route('view.dataExplorer', procedure begin RefreshDataExplorer; ViewPanel('dataExplorer'); end);
  Router.Route('view.testExplorer', procedure begin ViewPanel('tests'); if (Testing.Entries.Count = 0) and not Testing.IsBusy then Testing.RefreshTests; end);
  Router.Route('run.profile', procedure begin Runner.ProfileRun; end);
  Router.Route('run.runTests', procedure begin if HasTests then begin ShowDockPanel('tests'); Testing.RunTests; end; end);
  Router.Route('run.debugTests', procedure begin if HasTests then begin ShowDockPanel('tests'); Testing.DebugTest(''); end; end);
  Router.Route('run.testAtCursor', procedure begin if HasTests then Testing.RunAtCaret(ActiveEditor); end);
  Router.Route('run.debugTestAtCursor', procedure
    begin
      var Test := Testing.TestAtCaret(ActiveEditor);
      if (Test <> '') and HasTests then
        Testing.DebugTest(Test);
    end);
  Router.Route('run.failedTests', procedure begin Testing.RunFailed; end);
  Router.Route('run.repeatTests', procedure begin if Testing.HasRun then Testing.RunAgain else if HasTests then Testing.RunTests; end);
  Router.Route('run.stopTests', procedure begin Testing.Stop; end);
  Router.Route('run.goToTest', procedure
    begin
      var Why := Testing.GoToTest(ActiveEditor);
      if Why <> '' then
        Notify(Why);
    end);
  Router.Route('view.modelView', procedure begin ModelViewer.Show; end);
  Router.Route('view.flowchart', procedure begin ModelViewer.ToggleFlow; end);

  Router.Route('file.openFromVersionControl', procedure
    begin
      var Url := '';
      if not InputQuery(DialogCaption(SRes(@SCmdFileOpenFromVersionControl)), SRes(@SPromptCloneUrl), Url) or (Trim(Url) = '') then
        Exit;
      var FolderDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
      var Parent := '';
      try
        FolderDialog.Options := [fdoPickFolders];
        if FolderDialog.Execute(Handle) then
          Parent := FolderDialog.FileName;
      finally
        FolderDialog.Free;
      end;
      if Parent = '' then
        Exit;
      Url := Trim(Url);
      Log(SRes(@SCloning, [WithoutCredentials(Url)]));
      { the clone on a worker thread (a large one takes a while); the folder opened when it is there }
      var Shell := Self;
      TThread.CreateAnonymousThread(procedure
        begin
          var Folder := '';
          var Failure := Shell.Git.CloneRepository(Url, Parent, Folder);
          Vcl.Base.Forms.Queue(procedure
            begin
              if Failure <> '' then
              begin
                Shell.Log(Failure, okError);
                Vcl.Base.Dialogs.ShowMessageBox(Failure, mkError);
              end
              else
                Shell.OpenProject(Folder);
            end);
        end).Start;
    end);

  Router.Route('run.attach', procedure begin Debugging.DebugAttach; end);
  Router.Route('run.detach', procedure begin if Debugging.DebugRunning then Debugging.DebugSend('{"cmd":"detach"}'); end);
  Router.Route('run.reset', procedure begin if Debugging.DebugRunning then Debugging.DebugStop else Runner.ResetProgram; end);

  { Edit: the active editor (Delete on a design deletes its selection) }
  Router.Route('edit.alignToGrid', procedure begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.AlignSelectionToGrid; end);
  Router.Route('edit.bringToFront', procedure begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.BringSelectionToFront; end);
  Router.Route('edit.sendToBack', procedure begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.SendSelectionToBack; end);
  Router.Route('edit.align', procedure begin FormDesigner.AlignDialog; end);
  Router.Route('edit.size', procedure begin SizeDialog; end);
  Router.Route('edit.scale', procedure begin ScaleDialog; end);
  Router.Route('edit.tabOrder', procedure begin FormDesigner.TabOrderDialog; end);
  Router.Route('edit.creationOrder', procedure begin FormDesigner.CreationOrderDialog; end);
  Router.Route('refactor.extractMethod', procedure begin Refactoring.ExtractMethodCommand; end);
  Router.Route('refactor.extractResourceString', procedure begin Refactoring.ExtractResourceStringCommand; end);
  Router.Route('refactor.extractConstant', procedure begin Refactoring.ExtractConstantCommand; end);
  Router.Route('refactor.encapsulateField', procedure begin Refactoring.Settle(Refactoring.EncapsulateField(ActiveEditor), ''); end);
  Router.Route('refactor.convertToFormat', procedure begin Refactoring.Settle(Refactoring.ConvertToFormat(ActiveEditor), ''); end);
  Router.Route('refactor.constParameters', procedure begin Refactoring.Settle(Refactoring.ConstParameters(ActiveEditor), ''); end);
  Router.Route('refactor.cleanUses', procedure begin Refactoring.CleanUsesCommand; end);
  Router.Route('refactor.completeCase', procedure begin Refactoring.Settle(Refactoring.CompleteCase(ActiveEditor), ''); end);
  Router.Route('refactor.removeWith', procedure begin Refactoring.Settle(Refactoring.RemoveWith(ActiveEditor), ''); end);

  { Sync Edit: the editor's own (the same names in the selection edited together); the menu turns it on and off }
  Router.Route('refactor.syncEdit', procedure
    begin
      if ActiveEditor <> nil then
        Refactoring.Settle(Refactoring.SyncEdit(ActiveEditor, (Tabs.ActivePage <> nil) and
          IsListed(ExtractFileExt(Tabs.ActivePage.Hint), ['.pas', '.fpr', '.fpk', '.dpr', '.dpk', '.inc'])), '');
    end);

  Router.Route('refactor.renameUnit', procedure
    begin
      if (Tabs.ActivePage = nil) or not SameText(ExtractFileExt(Tabs.ActivePage.Hint), '.pas') then
      begin
        Refactoring.Settle(False, '');
        Exit;
      end;
      var UnitFile := Tabs.ActivePage.Hint;
      var NewName := ChangeFileExt(ExtractFileName(UnitFile), '');
      if InputQuery(DialogCaption(SRes(@SCmdRefactorRenameUnit)), SRes(@SPromptUnitName), NewName) then
        if not IsUnitName(Trim(NewName)) then
          ShowMessageBox(SRes(@SUnitNameInvalid, [Trim(NewName)]), mkError)
        else if Trim(NewName) <> ChangeFileExt(ExtractFileName(UnitFile), '') then
          Refactoring.Settle(Refactoring.RenameUnit(UnitFile, Trim(NewName)) <> '', '');
    end);

  Router.Route('refactor.introduceVariable', procedure
  begin
    var Name := 'Value';
    if Assigned(ActiveEditor) and ActiveEditor.SelectionAvailable and
      InputQuery(DialogCaption(SRes(@SCmdRefactorIntroduceVariable)), SRes(@SPromptVariableName), Name) then
      Refactoring.Settle(Refactoring.GoodName(Trim(Name)) and Refactoring.IntroduceVariable(ActiveEditor, Trim(Name)), '');
  end);

  Router.Route('refactor.inlineVariable', procedure begin Refactoring.Settle(Refactoring.InlineVariable(ActiveEditor), ''); end);

  Router.Route('refactor.extractInterface', procedure
  begin
    var Name := 'IExtracted';
    if Assigned(ActiveEditor) and InputQuery(DialogCaption(SRes(@SCmdRefactorExtractInterface)), SRes(@SPromptInterfaceName), Name) then
      Refactoring.Settle(Refactoring.GoodName(Trim(Name)) and Refactoring.ExtractInterface(ActiveEditor, Trim(Name)), '');
  end);

  Router.Route('refactor.changeParams', procedure begin Refactoring.ChangeParamsCommand; end);
  Router.Route('refactor.move', procedure begin Refactoring.MoveRoutineCommand; end);

  Router.Route(['search.callHierarchy', 'search.typeHierarchy'], procedure(const AId: string)
    begin
      var Editor := ActiveEditor;
      if Editor = nil then
        Exit;
      var Name := Editor.WordAtTextPosition(Editor.TextPosition);
      if not IsValidIdent(Name) then
      begin
        Log(SRes(@SNoWordAtCaret));
        Exit;
      end;
      if AId = 'search.callHierarchy' then
        CodeInsight.ShowCallHierarchy(Name)
      else
        CodeInsight.ShowTypeHierarchy(Name);
      ShowBottomPanel('hierarchy');
    end);

  Router.Route('edit.xmlDoc', procedure
  begin
    if not XmlDoc.DocumentAtCaret(ActiveEditor) then
      Log(SRes(@SLogXmlDocNoDeclaration));
  end);
  Router.Route('view.classExplorer', procedure
  begin
    RefreshClassExplorer;
    ViewPanel('classes');
  end);

  Router.Route('view.toolbars.standard', procedure begin ToggleHiddenTool('bar:standard'); end);
  Router.Route('view.toolbars.captions', procedure
    begin
      Options.ToolCaptions := not Options.ToolCaptions;
      Settings.SaveOptions;
      BuildToolBar;
      CheckViewItems;
    end);
  Router.Route('view.toolbars.view', procedure begin ToggleHiddenTool('bar:view'); end);
  Router.Route('view.toolbars.debug', procedure begin ToggleHiddenTool('bar:debug'); end);

  { Delphi's Desktop bar: the layouts (default, debug) and saving one }
  Router.Route('view.toolbars.desktop', procedure begin ToggleHiddenTool('bar:desktop'); end);
  Router.Route('view.toolbars.customize', procedure begin CustomizeToolBar; end);
  Router.Route('view.projects', procedure begin ViewPanel('project'); end);
  Router.Route('view.zenMode', procedure begin Desktops.ToggleZen; end);
  Router.Route('view.fileExplorer', procedure begin RefreshFileExplorer; ViewPanel('files'); end);
  Router.Route('view.codeMetrics', procedure begin CodeInsight.RefreshMetrics; ViewPanel('metrics'); end);
  Router.Route('view.unitDependencies', procedure begin ProjectArea.RefreshDependencies; ViewPanel('dependencies'); end);
  Router.Route('view.objectInspector', procedure begin ViewPanel('inspector'); end);
  Router.Route('view.structure', procedure begin ViewPanel('structure'); end);
  Router.Route('view.toolPalette', procedure begin ViewPanel('palette'); end);
  Router.Route('view.debug.eventLog', procedure begin ViewPanel('events'); end);
  Router.Route('view.debug.programLog', procedure begin ViewPanel('programLog'); end);
  Router.Route('view.debug.threads', procedure begin ViewPanel('threads'); end);
  Router.Route('view.debug.modules', procedure begin ViewPanel('modules'); end);
  Router.Route('view.debug.memoryLeaks', procedure begin ViewPanel('leaks'); end);
  Router.Route('view.gitHistory', procedure begin Git.RefreshGitHistory; ViewPanel('gitHistory'); end);
  Router.Route('view.toDoList', procedure begin RefreshToDo; ViewPanel('todo'); end);
  Router.Route('view.desktops.default', procedure
    begin
      Desktops.ApplyDesktop(Desktops.DefaultDesktop);
      Desktops.SetCurrent('');
    end);

  Router.Route('view.desktops.inspector', procedure
    begin
      Desktops.ApplyDesktop(Desktops.InspectorDesktop);
      Desktops.SetBuiltIn('view.desktops.inspector');
    end);
  Router.Route('view.desktops.debug', procedure
  begin
    { the debug desktop (Set Debug Desktop's, else the one named Debug), else the default layout, the
      debugger's panels in front }
    if not Desktops.LoadDesktop(if Options.DebugDesktop <> '' then Options.DebugDesktop else 'Debug') then
    begin
      Desktops.ApplyDesktop(Desktops.DefaultDesktop);
      ShowBottomPanel('watches');
      ShowBottomPanel('locals');
      ShowBottomPanel('callstack');
      Desktops.SetBuiltIn('view.desktops.debug');
    end;
  end);

  Router.Route('view.desktops.save', procedure
  begin
    var Name := 'Debug';
    if InputQuery(DialogCaption(SRes(@SCmdViewDesktopsSave)), SRes(@SPromptDesktopName), Name) then
    begin
      Desktops.SaveDesktop(Name);
      BuildMenu;
    end;
  end);

  Router.Route('view.desktops.delete', procedure begin Desktops.DeleteDesktopsDialog; end);

  Router.Route('refactor.extractSuperclass', procedure
  begin
    var Name := 'TBase';
    if Assigned(ActiveEditor) and InputQuery(DialogCaption(SRes(@SCmdRefactorExtractSuperclass)), SRes(@SPromptClassName), Name) then
      Refactoring.Settle(Refactoring.GoodName(Trim(Name)) and Refactoring.ExtractSuperclass(ActiveEditor, Trim(Name)), '');
  end);

  Router.Route('refactor.pullMembersUp', procedure begin Refactoring.Settle(Refactoring.MoveMember(ActiveEditor, True), ''); end);
  Router.Route('refactor.pushMembersDown', procedure begin Refactoring.Settle(Refactoring.MoveMember(ActiveEditor, False), ''); end);

  Router.Route('refactor.introduceField', procedure
  begin
    var Name := 'FValue';
    if Assigned(ActiveEditor) and ActiveEditor.SelectionAvailable and
      InputQuery(DialogCaption(SRes(@SCmdRefactorIntroduceField)), SRes(@SPromptVariableName), Name) then
      Refactoring.Settle(Refactoring.GoodName(Trim(Name)) and Refactoring.IntroduceField(ActiveEditor, Trim(Name)), '');
  end);

  Router.Route('refactor.safeDelete', procedure begin Refactoring.Settle(Refactoring.SafeDelete(ActiveEditor), ''); end);
  Router.Route('edit.flipChildren.all', procedure begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.FlipChildren(True); end);
  Router.Route('edit.flipChildren.selected', procedure begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.FlipChildren(False); end);
  Router.Route('edit.lockControls', procedure
    begin
      if FormDesigner.ActiveDesign = nil then
        Exit;
      var Designer := FormDesigner.ActiveDesign.Designer;
      Designer.Locked := not Designer.Locked;
      FormDesigner.ScheduleActions;
    end);

  { the Edit menu works on what is in front: the design, else the code }
  Router.Route('edit.undo', procedure begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.UndoDesign(FormDesigner.ActiveDesign) else if Assigned(ActiveEditor) then begin ActiveEditor.DoUndo; FollowUndoInForms; end; end);
  Router.Route('edit.redo', procedure begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.RedoDesign(FormDesigner.ActiveDesign) else if Assigned(ActiveEditor) then begin ActiveEditor.DoRedo; FollowUndoInForms; end; end);
  Router.Route('edit.cut', procedure begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.CutSelection else if Assigned(ActiveEditor) then ActiveEditor.CutToClipboard; end);
  Router.Route('edit.copy', procedure begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.CopySelection else if Assigned(ActiveEditor) then ActiveEditor.CopyToClipboard; end);
  Router.Route('edit.paste', procedure begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.PasteSelection else if Assigned(ActiveEditor) then ActiveEditor.PasteFromClipboard; end);
  Router.Route('edit.selectAll', procedure begin if Assigned(FormDesigner.ActiveDesign) then FormDesigner.SelectAllInDesign(FormDesigner.ActiveDesign) else if Assigned(ActiveEditor) then ActiveEditor.SelectAll; end);

  Router.Route('edit.delete', procedure
    begin
      if Assigned(FormDesigner.ActiveDesign) then FormDesigner.ActiveDesign.Designer.DeleteSelected
      else if Assigned(ActiveEditor) then ActiveEditor.DeleteSelection;
    end);

  { Search: the editor's find window }
  Router.Route('search.find', procedure begin if Assigned(ActiveEditor) then ActiveEditor.ExecuteFind(fdFind); end);
  Router.Route('search.replace', procedure begin if Assigned(ActiveEditor) then ActiveEditor.ExecuteFind(fdReplace); end);
  Router.Route('refactor.declareVariable', procedure begin Refactoring.DeclareCommand(False); end);
  Router.Route('refactor.declareField', procedure begin Refactoring.DeclareCommand(True); end);
  Router.Route(['search.findSymbol', 'search.browseSymbol'], procedure(const AId: string) begin CodeInsight.FindSymbolCommand; end);
  Router.Route('refactor.rename', procedure begin Refactoring.RenameCommand; end);
  Router.Route('refactor.findUnit', procedure begin Refactoring.FindUnitCommand; end);
  Router.Route('search.findOriginalSymbol', procedure begin CodeInsight.GoToDeclaration; end);
  Router.Route('search.incremental', procedure begin if Assigned(ActiveEditor) then ActiveEditor.ExecuteFind(fdFind); end);
  Router.Route('search.findInFiles', procedure begin FindInFilesDialog; end);
  Router.Route('search.structuralSearch', procedure begin StructuralSearchDialog(False); end);
  Router.Route('search.structuralReplace', procedure begin StructuralSearchDialog(True); end);
  Router.Route('search.findInForms', procedure begin FindInFormsDialog(False); end);
  Router.Route('search.replaceInForms', procedure begin FindInFormsDialog(True); end);
  Router.Route('search.again', procedure begin if Assigned(ActiveEditor) then ActiveEditor.ExecuteFind(fdFindNext); end);
  Router.Route('search.goToLine', procedure begin GoToLineAsked; end);
  Router.Route('file.close', procedure begin CloseActive; end);
  Router.Route('view.welcomePage', procedure begin StartPage.ShowWelcome; end);
  Router.Route('view.units', procedure begin ViewUnits; end);
  Router.Route('view.forms', procedure begin ViewForms; end);
  Router.Route('file.closeAll', procedure begin CloseAll; end);
  Router.Route('file.saveAs', procedure begin SaveActiveAs; end);
  Router.Route('file.new.unit', procedure begin NewUnit; end);
  Router.Route('file.new.form', procedure begin FormDesigner.NewForm; end);
  { File > New's projects: the New Project dialog, the template chosen first }
  Router.Route('file.new.project', procedure begin NewProjects.NewProjectDialog('', False); end);
  Router.Route('file.new.vclApp', procedure begin NewProjects.NewProjectDialog('vclApp', False); end);
  Router.Route('file.new.consoleApp', procedure begin NewProjects.NewProjectDialog('consoleApp', False); end);
  Router.Route('file.new.library', procedure begin NewProjects.NewProjectDialog('library', False); end);
  Router.Route('file.new.activeX', procedure begin NewProjects.NewProjectDialog('activeX', False); end);
  Router.Route('project.clean', procedure begin ProjectArea.CleanProject(False); end);
  Router.Route('project.clearUnitCache', procedure begin ProjectArea.CleanProject(True); end);
  Router.Route('search.goToDefinition', procedure begin CodeInsight.GoToDeclaration; end);
  Router.Route('search.goToImplementation', procedure begin GoToImplementation; end);
  Router.Route('view.desktops.startup', procedure begin Desktops.StartupDesktopDialog; end);
  Router.Route('view.desktops.setDebug', procedure begin Desktops.DebugDesktopDialog; end);
  Router.Route('file.new.document', procedure begin NewProjects.NewDocument(SelectedDocFolder); end);
  Router.Route('project.saveAsTemplate', procedure begin NewProjects.SaveAsTemplate; end);
  { Delphi's Add New Project: the New Project dialog, the project added to the group }
  Router.Route('project.addNewProject', procedure begin NewProjects.NewProjectDialog('', True); end);

  { Delphi 7's Component List (d7studio's): the palette's components by name, the chosen one put on the form }
  Router.Route('view.componentList', procedure
    begin
      var Design := FormDesigner.ActiveDesign;
      if Design = nil then
        Exit;
      var Classes_: TArray<TClass> := nil;
      var Names := TStringList.Create;
      try
        Names.Sorted := True;
        for var PaletteClass in Palette.AllClasses do
          if Palette.AllowsClass(PaletteClass) and FormDesigner.CanPlaceComponent(Design, PaletteClass) then
            Names.AddObject(PaletteClass.ClassName, TObject(PaletteClass));
        var Shown: TArray<string> := nil;
        var Icons: TArray<string> := nil;
        var Details: TArray<string> := nil;
        for var Index := 0 to Names.Count - 1 do
        begin
          var ItemClass := TClass(Names.Objects[Index]);
          Shown := Shown + [Names[Index]];
          Classes_ := Classes_ + [ItemClass];
          { the palette's icon, by a name of its own in the icon registry (made once) }
          var IconName := 'palette.' + ItemClass.ClassName;
          if not TSvgIconRegistry.Contains(IconName) then
          begin
            var Svg := Palette.IconSvgOf(ItemClass);
            if Svg <> '' then
              TSvgIconRegistry.AddSvg(IconName, Svg);
          end;
          Icons := Icons + [if TSvgIconRegistry.Contains(IconName) then IconName else ''];
          { the description its registration gave (the palette's tooltip) }
          Details := Details + [if Assigned(Palette.DescriptionOf) then Palette.DescriptionOf(ItemClass) else ''];
        end;
        var Chosen := ChooseFrom(PlainCaption(SRes(@SCmdViewComponentList)), Shown, Icons, Details);
        if (Chosen >= 0) and (Chosen <= High(Classes_)) then
          FormDesigner.PalettePlace(Palette, Classes_[Chosen]);
      finally
        Names.Free;
      end;
    end);

  Router.Route('file.openFavorite.properties', procedure begin FavoritesDialog; end);
  Router.Route('file.new.frame', procedure begin NewFrame; end);
  Router.Route('file.new.dataModule', procedure begin NewDataModule; end);
  Router.Route('file.new.dialog', procedure begin AskNewDialog(Self); end);
  Router.Route('file.new.dialog.ok', procedure begin UseRepositoryItem('StandardDialog'); end);
  Router.Route('file.new.dialog.login', procedure begin UseRepositoryItem('LoginDialog'); end);
  Router.Route('file.new.dialog.about', procedure begin UseRepositoryItem('AboutBox'); end);
  Router.Route('file.new.dialog.dualList', procedure begin UseRepositoryItem('DualListDialog'); end);

  Router.Route('project.addToRepository', procedure
    begin
      var FormFile := ShownFormFile;
      if FormFile = '' then
        Exit;
      AskAddToRepository(Self, FormFile);
    end);

  { the keyboard goes to the agent: left in the editor, what is typed to the agent went into the source }
  Router.Route('view.programRun', procedure begin ViewPanel('programRun'); end);
  Router.Route('view.assistant', procedure begin if Assistant.Start then ViewPanel('assistant'); end);
  Router.Route('view.reviewChanges', procedure begin Review.Show; end);

  { Delphi's Install Packages: the list, each one on or off, Add, Remove (the package manager too) }
  Router.Route('component.installPackages', procedure begin InstallPackagesDialog; end);

  Router.Route('component.createTemplate', procedure begin ComponentWizards.CreateTemplate; end);

  Router.Route('view.debug.callStack', procedure begin ViewPanel('callstack'); end);
  Router.Route('view.debug.localVariables', procedure begin ViewPanel('locals'); end);
  Router.Route('view.debug.watches', procedure begin ViewPanel('watches'); end);
  Router.Route('view.debug.breakpoints', procedure begin ViewPanel('breakpoints'); end);
  Router.Route('run.toCursor', procedure begin RunToCursor; end);

  Router.Route('run.untilReturn', procedure
  begin
    Debugging.LetGo('{"cmd":"out"}');
  end);

  Router.Route('run.showExecutionPoint', procedure
  begin
    if not Debugging.DebugPaused then
      Exit;
    if not FileExists(Debugging.ExecutionFile) then
    begin
      Log(SRes(@SLogNoExecutionSource, [Format('%s(%d)', [Debugging.ExecutionFile, Debugging.ExecutionLine])]));
      Exit;
    end;
    var Place: TCodePlace;
    Place.FileName := Debugging.ExecutionFile;
    Place.Line := Debugging.ExecutionLine;
    Place.Column := 1;
    GoToPlace(Place);
  end);

  Router.Route('run.addWatch', procedure
  begin
    var Expression := ExpressionAtCaret;
    if InputQuery(DialogCaption(SRes(@SCmdRunAddWatch)), SRes(@SPromptExpression), Expression) then
      Debugging.AddWatch(Expression);
  end);

  Router.Route('run.inspect', procedure
  begin
    { Delphi's Inspect: the expression at the caret asked, then the Debug Inspector on it }
    var Expression := ExpressionAtCaret;
    if InputQuery(DialogCaption(SRes(@SCmdRunInspect)), SRes(@SPromptExpression), Expression) then
      Debugging.ShowInspector(Expression);
  end);

  Router.Route('run.evaluate', procedure
  begin
    Debugging.ShowEvaluate(ExpressionAtCaret);
  end);

  Router.Route('view.bookmarks', procedure begin ShowBookmarks; ViewPanel('bookmarks'); end);
  Router.Route('view.macroLibrary', procedure
    begin
      MacroLibrary.Refresh;
      ViewPanel('macros');
    end);
  Router.Route('view.findResults', procedure begin ViewPanel('search'); end);

  { Delphi's Messages: the build's messages when there are some, else the output }
  Router.Route('view.messages', procedure begin if Length(FDiagnostics) > 0 then ViewPanel('errors') else ViewPanel('output'); end);
  Router.Route('view.terminal', procedure begin ShowTerminal; ViewPanel('terminal'); end);
  Router.Route('view.zoomIn', procedure begin ZoomActive(1); end);
  Router.Route('view.zoomOut', procedure begin ZoomActive(-1); end);
  Router.Route('view.zoomReset', procedure begin ZoomActive(0); end);
  Router.Route('view.zoomFit', procedure begin ZoomActive(2); end);

  { Delphi's Format Source (Ctrl+D): the Pascal file in front, white space only (Insight.Format), one undo step }
  Router.Route('tools.importDelphiSettings', procedure begin Settings.ImportDelphiSettings; end);
  Router.Route('tools.themeEditor', procedure begin ThemeEditor.Execute; end);
  Router.Route('tools.iconExplorer', procedure begin ShowIconExplorer; end);
  Router.Route('project.formatSources', procedure begin if FFolder <> '' then FormatSources(FFolder, True); end);
  Router.Route('project.checkSpelling', procedure begin if FFolder <> '' then CheckSpelling(FFolder); end);

  Router.Route('edit.formatSource', procedure
    begin
      var Editor := ActiveEditor;
      if (Editor = nil) or not IsPascalSource(Tabs.ActivePage.Hint) then
        Exit;
      var Formatted: string;
      if not FormatPascalChecked(Editor.Text, Settings.FormatOptionsFor(Tabs.ActivePage.Hint), Formatted) then
      begin
        Log(SRes(@SFormatUnsafe, [ExtractFileName(Tabs.ActivePage.Hint)]));
        Exit;
      end;
      if Formatted.Replace(#13#10, #10).TrimRight = Editor.Text.Replace(#13#10, #10).TrimRight then
        Exit;
      var Caret := Editor.TextPosition;
      ReplaceEditorText(Editor, Formatted.TrimRight([#13, #10]));
      Editor.TextPosition := Caret;
    end);

  { the editors' minimap and word wrap: on or off for every open editor and the ones opened after, kept in the
    options (Tools > Options > Editor Display the same) }
  Router.Route('view.minimapLarge', procedure
    begin
      EditorsMinimapLarge := not EditorsMinimapLarge;
      { a large minimap is a minimap shown }
      if EditorsMinimapLarge then
        EditorsMinimap := True;
      KeepEditorView;
    end);

  Router.Route('view.termMarks', procedure
    begin
      Options.TermMarks := not Options.TermMarks;
      Settings.SaveOptions;
      for var Design in FormDesigner.Designs do
        Design.TermText := '';
      FormDesigner.ScheduleTerms;
    end);
  Router.Route('view.minimap', procedure
    begin
      EditorsMinimap := not EditorsMinimap;
      KeepEditorView;
    end);

  Router.Route('view.stickyScroll', procedure
    begin
      EditorsStickyScroll := not EditorsStickyScroll;
      KeepEditorView;
    end);

  Router.Route('view.parameterNames', procedure
    begin
      CodeInsight.EditorsParameterNames := not CodeInsight.EditorsParameterNames;
      KeepEditorView;
    end);

  Router.Route('view.codeLens', procedure
    begin
      CodeInsight.EditorsCodeLens := not CodeInsight.EditorsCodeLens;
      KeepEditorView;
    end);

  Router.Route('view.markdownPreview', procedure
    begin
      var Preview := MarkdownPreviewOf(Tabs.ActivePage);
      if Preview = nil then
        Exit;
      ShowMarkdownPreview(Tabs.ActivePage, not Preview.Visible);
      UpdateStatus(nil);
    end);
  Router.Route('markdown.bold', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin MarkInline(AText, '**'); end); end);
  Router.Route('markdown.italic', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin MarkInline(AText, '*'); end); end);
  Router.Route('markdown.strikethrough', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin MarkInline(AText, '~~'); end); end);
  Router.Route('markdown.code', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin MarkInline(AText, '`'); end); end);
  Router.Route('markdown.heading1', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin MarkLines(AText, mlHeading1); end); end);
  Router.Route('markdown.heading2', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin MarkLines(AText, mlHeading2); end); end);
  Router.Route('markdown.heading3', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin MarkLines(AText, mlHeading3); end); end);
  Router.Route('markdown.list', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin MarkLines(AText, mlBullet); end); end);
  Router.Route('markdown.numberedList', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin MarkLines(AText, mlNumber); end); end);
  Router.Route('markdown.taskList', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin MarkLines(AText, mlTask); end); end);
  Router.Route('markdown.quote', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin MarkLines(AText, mlQuote); end); end);
  Router.Route('markdown.link', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin MarkLink(AText, 'url', False); end); end);
  Router.Route('markdown.image', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin MarkLink(AText, 'image.png', True); end); end);
  Router.Route('markdown.codeBlock', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin MarkCodeBlock(AText); end); end);
  Router.Route('markdown.table', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin InsertTable(AText, SRes(@SMarkdownColumn)); end); end);
  Router.Route('markdown.rule', procedure begin EditMarkdown(procedure(var AText: TMarkdownText) begin InsertRule(AText); end); end);
  Router.Route('view.wordWrap', procedure
    begin
      EditorsWordWrap := not EditorsWordWrap;
      SyncCodeTools(True);
      KeepEditorView;
    end);

  Router.Route('view.toggleFormUnit', procedure begin FormDesigner.ToggleFormUnit; end);
  Router.Route('project.options', procedure begin Settings.ProjectOptionsDialog; end);
  Router.Route('project.style', procedure begin ChooseProjectStyle; end);

  { the build configurations (Delphi's Configuration Manager) and the new projects' defaults are in the Project
    Options window (its target and configuration boxes); these two stay commands without a menu item (IDE Insight,
    the API) }
  RegisterCommand('project.defaultOptions', function: string begin Result := SRes(@SProjectDefaultOptions); end,
    procedure(ACall: TCommandCall) begin Settings.DefaultProjectOptionsDialog; end, 'project', '', '', '', Self);
  RegisterCommand('project.buildAllConfigurations', function: string begin Result := SRes(@SProjectBuildAllConfigurations); end,
    procedure(ACall: TCommandCall) begin ProjectArea.BuildAllConfigurations; end, 'project', '', '', '', Self);

  Router.Route('tools.options', procedure begin Settings.OptionsDialog; end);
  Router.Route('tools.editorOptions', procedure begin Settings.OptionsDialog(2); end);
  Router.Route('tools.formatterOptions', procedure begin Settings.OptionsDialog(4); end);
  Router.Route('tools.debuggerOptions', procedure begin Settings.OptionsDialog(5); end);
  Router.Route('tools.configureTools', procedure begin ConfigureToolsDialog; end);
  Router.Route('tools.restartElevated', procedure
    begin
      { the IDE cannot be elevated where it runs: an elevated one with this folder, then this one closes }
      if IdeIsElevated or not ConfirmElevation(SRes(@SElevateRestart)) then
        Exit;
      SaveAll;
      try
        var ProcessId: Cardinal;
        var Started := StartElevated(ParamStr(0), if FFolder <> '' then [FFolder] else [], GetCurrentDir, ProcessId);
        CloseHandle(Started);
      except
        on E: Exception do
        begin
          Log(if E is EElevationCancelled then SRes(@SElevateCancelled) else SRes(@SElevateFailed, [E.Message]));
          Exit;
        end;
      end;
      Close;
    end);
  Router.Route('project.resources', procedure begin ProjectArea.ResourcesDialog; end);
  Router.Route('tools.languageEditor', procedure begin LanguageEditor.Show; end);
  Router.Route('tools.dictionary', procedure begin ShowDictionary(Self); end);
  Router.Route(['tools.terms.file', 'tools.terms.project', 'tools.terms.group'], procedure(const AId: string) begin CorrectTerms(Self, AId); end);
  Router.Route('tools.language.korean', procedure begin SetLanguage('ko'); end);

  Router.Route(['tools.keymap.default', 'tools.keymap.visualStudio'], procedure(const AId: string)
    begin
      var Wanted := if AId = 'tools.keymap.visualStudio' then 'visualStudio' else '';
      Settings.ApplyKeymap(Wanted);
      Options.Keymap := Wanted;
      Settings.SaveOptions;
    end);

  Router.Route('tools.language.english', procedure begin SetLanguage('en'); end);
end;

function TIdeShell.ActionFor(const AId: string): TCommandAction;
begin
  Result := Router.ActionFor(AId);

  { a refactoring: what it needs is looked at first; one that changes the editor's text shows its preview (not rename -
    it has its own -, nor the ones that touch files or only switch a mode) }
  if not Assigned(Result) or not AId.StartsWith('refactor.') then
    Exit;
  var Previewed := not ((AId = 'refactor.rename') or (AId = 'refactor.renameUnit') or (AId = 'refactor.syncEdit') or
    (AId = 'refactor.move') or (AId = 'refactor.useUnit') or (AId = 'refactor.changeParams'));
  var Inner := Result;
  Result := procedure
    begin
      { its title in the language of now }
      var Title := AId;
      for var Entry in MenuEntries do
        if Entry.Id = AId then
          Title := DialogCaption(SRes(Entry.Title));
      if not Refactoring.CanStart(AId, Title) then
        Exit;
      var Editor := ActiveEditor;
      var Before := if Assigned(Editor) then Editor.Text else '';
      Inner();
      if Previewed and Assigned(Editor) and (Editor = ActiveEditor) and (Editor.Text <> Before) then
        Refactoring.ConfirmRefactoring(Editor, Before);
    end;
end;

function TIdeShell.ChangedLines(const ABefore, AAfter: string): TArray<string>;
begin
  Result := nil;
  var Old := ABefore.Replace(#13#10, #10).Split([#10]);
  var New := AAfter.Replace(#13#10, #10).Split([#10]);
  { each place that differs: its lines that go, then the ones that come }
  var Coming: TArray<string> := nil;
  for var Edit in MyersDiff(Old, New) do
    case Edit.Kind of
      sekDelete: Result := Result + [Format('%5d - %s', [Edit.AIndex + 1, Old[Edit.AIndex]])];
      sekInsert: Coming := Coming + [Format('%5d + %s', [Edit.BIndex + 1, New[Edit.BIndex]])];
      sekEqual:
        begin
          Result := Result + Coming;
          Coming := nil;
        end;
    end;
  Result := Result + Coming;
end;

procedure TIdeShell.ApplicationMessage(var Msg: Win32.UI.WindowsAndMessaging.MSG; var Handled: Boolean);
begin
  if (Msg.message <> WM_DROPFILES) or (Msg.hwnd <> Handle) then
    Exit;
  Handled := True;
  var Drop := Win32.UI.Shell.HDROP(Msg.wParam);
  var Files: TArray<string> := nil;
  var Count := Win32.UI.Shell.DragQueryFileW(Drop, $FFFFFFFF, nil, 0);
  for var Index := 0 to Integer(Count) - 1 do
  begin
    var Name: UnicodeString;
    SetLength(Name, Win32.UI.Shell.DragQueryFileW(Drop, Index, nil, 0));
    if Length(Name) > 0 then
      Win32.UI.Shell.DragQueryFileW(Drop, Index, PWideChar(Name), Length(Name) + 1);
    Files := Files + [string(Name)];
  end;
  var At: TPoint;
  Win32.UI.Shell.DragQueryPoint(Drop, At);
  Win32.UI.Shell.DragFinish(Drop);
  Winapi.Windows.ClientToScreen(Handle, At);
  DropFiles(Files, At);
end;

procedure TIdeShell.DropFiles(const AFiles: TArray<string>; const AScreenPoint: TPoint);
begin
  var OnTree := Tree.ScreenToPixels(AScreenPoint);
  var TreeScale := Vcl.Base.Controls.TControl(Tree).WindowControl.Scale;
  if (FFolder <> '') and (OnTree.X >= 0) and (OnTree.Y >= 0) and (OnTree.X < Round(Tree.Width * TreeScale)) and
    (OnTree.Y < Round(Tree.Height * TreeScale)) and Tree.Visible then
    ProjectArea.AddFilesToProject(AFiles)
  else
    OpenDroppedFiles(AFiles);
end;

function TIdeShell.ReopenMenuItem: TMenuItem;
begin
  Result := nil;
  if (Menu = nil) or (Menu.Items.Count = 0) then
    Exit;
  var FileMenu := Menu.Items[0];
  for var Index := 0 to FileMenu.Items.Count - 1 do
    if PlainCaption(FileMenu.Items[Index].Caption) = PlainCaption(SRes(@SCmdFileReopen)) then
      Exit(FileMenu.Items[Index]);
end;

{ a path as a menu's caption: its & is a character, not the access key }
function PathCaption(const APath: string): string;
begin
  Result := APath.Replace('&', '&&');
end;

function TIdeShell.FavoriteMenuItem: TMenuItem;
begin
  Result := nil;
  if (Menu = nil) or (Menu.Items.Count = 0) then
    Exit;
  var FileMenu := Menu.Items[0];
  for var Index := 0 to FileMenu.Items.Count - 1 do
    if PlainCaption(FileMenu.Items[Index].Caption) = PlainCaption(SRes(@SCmdFileOpenFavorite)) then
      Exit(FileMenu.Items[Index]);
end;

procedure TIdeShell.FavoriteMenuPopup(Sender: TObject);
begin
  var Item := FavoriteMenuItem;
  if Item = nil then
    Exit;
  Item.Items.Clear;
  for var Folder in Options.FavoriteProjects.Split(['|'], TStringSplitOptions.ExcludeEmpty) do
    { one not there now is left out, as Reopen does; the list keeps it }
    if DirectoryExists(Folder) then
      Item.AddItem(PathCaption(Folder), ClickWith(Folder, procedure(AFolder: string) begin OpenProject(AFolder); end));
  if Item.Items.Count > 0 then
    Item.AddSeparator;
  Item.AddItem(SRes(@SCmdFileOpenFavoriteProperties), MenuClickOf('file.openFavorite.properties'));
end;

procedure TIdeShell.FavoritesDialog;
begin
  { the favorites and the open project, checked: a favorite }
  var Folders := Options.FavoriteProjects.Split(['|'], TStringSplitOptions.ExcludeEmpty);
  var Favorites := Length(Folders);
  var OpenListed := False;
  for var Folder in Folders do
    OpenListed := OpenListed or SameText(Folder, FFolder);
  if (FFolder <> '') and not OpenListed then
    Folders := Folders + [FFolder];
  var Dialog := ModalDialog(PlainCaption(SRes(@SCmdFileOpenFavorite)), dsMedium);
  try
    var Boxes := TListBox.Create(Dialog);
    Boxes.Parent := Dialog;
    Boxes.ShowCheckBoxes := True;
    for var Index := 0 to High(Folders) do
    begin
      Boxes.Items.Add(Folders[Index]);
      Boxes.Items[Index].Checked := Index < Favorites;
    end;
    DialogButtons(Dialog);
    ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;
    var Kept: TArray<string> := nil;
    for var Index := 0 to High(Folders) do
      if Boxes.Items[Index].Checked then
        Kept := Kept + [Folders[Index]];
    Options.FavoriteProjects := string.Join('|', Kept);
    Settings.SaveOptions;
  finally
    Dialog.Free;
  end;
end;

function TIdeShell.WindowMenuItem: TMenuItem;
begin
  Result := nil;
  for var Index := 0 to Menu.Items.Count - 1 do
    if PlainCaption(Menu.Items[Index].Caption) = PlainCaption(SRes(@SCmdWindow)) then
      Exit(Menu.Items[Index]);
end;

procedure TIdeShell.WindowMenuPopup(Sender: TObject);
begin
  var Item := WindowMenuItem;
  if Item = nil then
    Exit;
  { the menu's own commands stay (New Edit Window, Next Window, Window List); the tabs after them are made again }
  while Item.Items.Count > WindowOwnItems do
    Item.Items.Delete(Item.Items.Count - 1);
  if Tabs.PageCount = 0 then
    Exit;
  Item.AddSeparator;
  var Windows_ := OpenWindows;
  var Front := FrontWindow;
  for var I := 0 to High(Windows_) do
  begin
    var Title := StringReplace(WindowTitle(Windows_[I]), '&', '&&', [rfReplaceAll]);
    if I < 9 then
      Title := '&' + IntToStr(I + 1) + ' ' + Title;
    var Chosen := Item.AddItem(Title, ClickWithObject(Windows_[I], procedure(AChosen: TObject) begin ShowWindow(AChosen); end));
    Chosen.RadioItem := True;
    Chosen.Checked := Windows_[I] = Front;
  end;
end;

function TIdeShell.OpenWindows: TArray<TObject>;
begin
  Result := nil;
  for var I := 0 to Tabs.PageCount - 1 do
    Result := Result + [Tabs.Pages[I]];
  for var I := 0 to Tabs.PageCount - 1 do
  begin
    var Editor := EditorOnPage(Tabs.Pages[I]);
    if Assigned(Editor) then
      for var J := 0 to Editor.ComponentCount - 1 do
        if (Editor.Components[J] is TEditWindow) and TEditWindow(Editor.Components[J]).Visible then
          Result := Result + [Editor.Components[J]];
  end;
end;

function TIdeShell.WindowTitle(AWindow: TObject): string;
begin
  if AWindow is TEditWindow then
    Exit(TEditWindow(AWindow).Caption);
  var Page := AWindow as TPageTabSheet;
  Result := Page.Caption;
  for var I := 0 to Tabs.PageCount - 1 do
    if (Tabs.Pages[I] <> Page) and SameText(Tabs.Pages[I].Caption, Page.Caption) and (ExtractFileDir(Page.Hint) <> '') then
      Exit(Format('%s (%s)', [Page.Caption, ExtractFileName(ExtractFileDir(Page.Hint))]));
end;

function TIdeShell.FrontWindow: TObject;
begin
  Result := Tabs.ActivePage;
  for var Window in OpenWindows do
    if (Window is TEditWindow) and (TEditWindow(Window).Handle = GetActiveWindow) then
      Exit(Window);
end;

procedure TIdeShell.ShowWindow(AWindow: TObject);
begin
  if AWindow is TPageTabSheet then
    Tabs.ActivePage := TPageTabSheet(AWindow);
  var Window: Vcl.WinForms.TWinForm := Self;
  if AWindow is TEditWindow then
    Window := TEditWindow(AWindow);
  if IsIconic(Window.Handle) then
    Winapi.Windows.ShowWindow(Window.Handle, SW_RESTORE);
  { (among the IDE's own windows: another program in front stays there) }
  SetActiveWindow(Window.Handle);
  if AWindow is TEditWindow then
    TEditWindow(AWindow).View.SetFocus;
end;

procedure TIdeShell.ReopenMenuPopup(Sender: TObject);
begin
  var Item := ReopenMenuItem;
  if Item = nil then
    Exit;
  Item.Items.Clear;
  var Recent := ProjectArea.RecentProjects;
  var Files := RecentFiles;
  if (Length(Recent) = 0) and (Length(Files) = 0) then
  begin
    Item.AddItem(SRes(@SCmdFileReopenEmpty), nil).Enabled := False;
    Exit;
  end;
  { Delphi's: the projects, a line, the files }
  for var Folder in Recent do
    Item.AddItem(PathCaption(Folder), ClickWith(Folder, procedure(AFolder: string)
      begin
        if DirectoryExists(AFolder) or FileExists(AFolder) then
          OpenProject(AFolder);
      end));
  if (Length(Recent) > 0) and (Length(Files) > 0) then
    Item.AddSeparator;
  for var FileName in Files do
    Item.AddItem(PathCaption(FileName), ClickWith(FileName, procedure(AFileName: string)
      begin
        if FileExists(AFileName) then
          OpenToType(AFileName);
      end));
end;

procedure TIdeShell.OpenDroppedFiles(const AFiles: TArray<string>);
begin
  { the project first (one: the last named), then the files - in the project just opened }
  var Project := '';
  var HasFiles := False;
  for var FileName in AFiles do
    if DirectoryExists(FileName) or IsProjectFileName(FileName) or SameText(ExtractFileExt(FileName), '.lumigroup') then
      Project := FileName
    else
      HasFiles := HasFiles or FileExists(FileName);
  if (Project <> '') and not OpenProject(Project, not HasFiles) then
    Exit;
  for var FileName in AFiles do
    if FileExists(FileName) and not IsProjectFileName(FileName) and not SameText(ExtractFileExt(FileName), '.lumigroup') then
      OpenToType(FileName);
end;

function TIdeShell.OpenCommandLine(const AArgs: TArray<string>): string;
begin
  Result := '';
  var Files: TArray<string> := nil;
  for var Arg in AArgs do
    Files := Files + [ExpandFileName(ExcludeTrailingPathDelimiter(Arg))];

  var HasProject := False;
  for var FileName in Files do
    if DirectoryExists(FileName) or IsProjectFileName(FileName) or SameText(ExtractFileExt(FileName), '.lumigroup') then
      HasProject := True;

  if not HasProject and (Length(Files) > 0) then
  begin
    var Folder := ExtractFileDir(Files[0]);
    var Probe := Folder;
    while Probe <> '' do
    begin
      if HasProjectFile(Probe) then
      begin
        Folder := Probe;
        Break;
      end;
      var Parent := ExtractFileDir(Probe);
      if Parent = Probe then
        Break;
      Probe := Parent;
    end;
    if DirectoryExists(Folder) then
      OpenFolder(Folder);
  end;

  OpenDroppedFiles(Files);
  for var FileName in Files do
    if FileExists(FileName) and not IsProjectFileName(FileName) and not SameText(ExtractFileExt(FileName), '.lumigroup') then
      Result := FileName;
  { a project alone: its main form, in front of the Welcome Page }
  if Options.OpenMainForm and HasProject and (Result = '') then
    Result := ProjectArea.MainFormFile;
end;

procedure TIdeShell.FilesDropped(Sender: TObject; const AFiles: TArray<string>; X, Y: Single);
begin
  OpenDroppedFiles(AFiles);
  { the IDE in front: the drop came from another window }
  SetForegroundWindow(Handle);
end;

procedure TIdeShell.ChooseFile;
begin
  var FileDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
  try
    FileDialog.InitialDir := WorkingFolder;
    if FileDialog.InitialDir = '' then
      FileDialog.InitialDir := FFolder;
    { several at once; a project's file opens the project, as in Delphi }
    FileDialog.Options := FileDialog.Options + [fdoAllowMultiSelect];
    var Projects := '*' + ProjectFileExtension + ';*.lumigroup';
    FileDialog.Filter := SRes(@SFilterSourceFiles) + '|*.pas;*.inc;*.form;*.fpr;*.fpk;*.dpr;*.dpk;*.iss;*.css;*.md;' + Projects +
      '|' + SRes(@SFilterProjectFiles) + '|' + Projects + '|' + SRes(@SFilterAllFiles) + '|*.*';
    if FileDialog.Execute(Handle) then
      OpenDroppedFiles(FileDialog.Files.ToStringArray);
  finally
    FileDialog.Free;
  end;
end;

{ Delphi's settings over the options (the parts asked for, what Delphi had set) }
procedure DelphiOverOptions(const ASettings: TDelphiSettings; const AParts: TArray<Boolean>; var AOptions: TIdeOptions);
begin
  if AParts[0] then
  begin
    if ASettings.EditorFont <> '' then
      AOptions.EditorFont := ASettings.EditorFont;
    if ASettings.EditorFontSize > 0 then
      AOptions.EditorFontSize := ASettings.EditorFontSize;
    if ASettings.TabWidth > 0 then
      AOptions.TabWidth := ASettings.TabWidth;
  end;
  if AParts[1] then
  begin
    if ASettings.GridSize > 0 then
      AOptions.GridSize := ASettings.GridSize;
    if ASettings.ShowGrid <> '' then
      AOptions.ShowGrid := ASettings.ShowGrid = 'True';
    if ASettings.Guidelines <> '' then
      AOptions.SnapLines := ASettings.Guidelines = 'True';
    if ASettings.ShowNonVisual <> '' then
      AOptions.ShowNonVisual := ASettings.ShowNonVisual = 'True';
  end;
  if AParts[2] then
  begin
    if ASettings.Theme <> '' then
      AOptions.Theme := ASettings.Theme;
    if ASettings.UIFont <> '' then
      AOptions.UIFont := ASettings.UIFont;
    if ASettings.UIFontSize > 0 then
      AOptions.UIFontSize := ASettings.UIFontSize;
  end;
end;

function TIdeShell.FormatSources(const AFolder: string; AAsk: Boolean): TArray<Integer>;
begin
  Result := [0, 0, 0];
  var Sources := SearchFiles('*.pas;*.fpr;*.fpk;*.dpr;*.dpk;*.inc', AFolder);
  if Sources = nil then
    Exit;
  if AAsk and (Vcl.Base.Dialogs.ShowMessageBox(SRes(@SFormatProjectConfirm, [Length(Sources)]), mkConfirmation,
    [mbnYes, mbnNo]) <> IDYES) then
    Exit;
  for var FileName in Sources do
  begin
    var Editor := EditorForFile(FileName);
    var FormatOptions := Settings.FormatOptionsFor(FileName);
    var Formatted := '';
    var Outcome: TFormatOutcome;
    if Editor = nil then
    begin
      { on disk (its byte order mark and line breaks kept) }
      var FirstLine: Integer;
      Outcome := FormatSourceFile(FileName, FormatOptions, True, FirstLine);
    end
    else if not FormatPascalChecked(Editor.Text, FormatOptions, Formatted) then
      Outcome := foUnsafe
    else if Formatted.Replace(#13#10, #10).TrimRight = Editor.Text.Replace(#13#10, #10).TrimRight then
      Outcome := foSame
    else
      Outcome := foFormatted;
    case Outcome of
      foSame:
        Inc(Result[1]);
      foFormatted:
        begin
          Inc(Result[0]);
          { open: in the editor (undone there, saved with it) }
          if Assigned(Editor) then
            ReplaceEditorText(Editor, Formatted.TrimRight([#13, #10]));
        end;
    else
      Inc(Result[2]);
      Log(if Outcome = foNotText then SRes(@SFormatNotText, [ExtractFileName(FileName)]) else SRes(@SFormatUnsafe, [ExtractFileName(FileName)]));
    end;
  end;
  Log(SRes(@SFormatProjectDone, [Result[0], Result[1], Result[2]]));
end;

procedure TIdeShell.FormatOnSave(AEditor: TCodeEditor; const AFileName: string);
begin
  if not Options.FormatOnSave or not ',.pas,.fpr,.fpk,.dpr,.dpk,.inc,.lpr,.pp,'.Contains(',' + LowerCase(ExtractFileExt(AFileName)) + ',') then
    Exit;
  var Formatted: string;
  if not FormatPascalChecked(AEditor.Text, Settings.FormatOptionsFor(AFileName), Formatted) then
  begin
    Log(SRes(@SFormatUnsafe, [ExtractFileName(AFileName)]));
    Exit;
  end;
  if Formatted.Replace(#13#10, #10).TrimRight = AEditor.Text.Replace(#13#10, #10).TrimRight then
    Exit;
  var Caret := AEditor.TextPosition;
  ReplaceEditorText(AEditor, Formatted.TrimRight([#13, #10]));
  AEditor.TextPosition := Caret;
end;

procedure TIdeShell.StepTab(ADirection: Integer);
begin
  var Count := Tabs.PageCount;
  var Index := Tabs.TabIndex;
  for var Step := 1 to Count - 1 do
  begin
    Index := (Index + ADirection + Count) mod Count;
    if Tabs.Pages[Index].TabVisible then
    begin
      Tabs.ActivePage := Tabs.Pages[Index];
      Exit;
    end;
  end;
end;

procedure TIdeShell.SaveAll;
begin
  FileSync.CheckSaveAll;
  for var Index := 0 to Tabs.PageCount - 1 do
    { only what changed: a file written again for nothing moves its time (the build, a watcher) and may be formatted }
    if (Tabs.Pages[Index].ControlCount > 0) and (Tabs.Pages[Index].Controls[0] is TCodeEditor) and
      TCodeEditor(Tabs.Pages[Index].Controls[0]).Modified then
    begin
      RemoveEmptyHandlers(TCodeEditor(Tabs.Pages[Index].Controls[0]), Tabs.Pages[Index].Hint);
      FormatOnSave(TCodeEditor(Tabs.Pages[Index].Controls[0]), Tabs.Pages[Index].Hint);
      SaveEditorFile(TCodeEditor(Tabs.Pages[Index].Controls[0]), Tabs.Pages[Index].Hint);
      EmitEvent('module.saved', ['path', Tabs.Pages[Index].Hint]);
      FormDesigner.FileSaved(Tabs.Pages[Index].Hint);
      Log(SRes(@SLogSave, [ExtractFileName(Tabs.Pages[Index].Hint)]));
    end;
  for var Open in FormDesigner.Designs do
    if Open.Modified then
      FormDesigner.SaveDesign(Open);
  Git.GitRefresh;
end;

// a comment that starts with TODO or DONE (a line comment, a brace or a (* *) one): its text, '' none
function ToDoText(const ALine: string): string;
begin
  Result := '';
  for var Opener in ['//', '{', '(*'] do
  begin
    var At := Pos(Opener, ALine);
    if At = 0 then
      Continue;
    var Rest := TrimLeft(Copy(ALine, At + Length(Opener), MaxInt));
    if Rest.StartsWith('TODO', True) or Rest.StartsWith('DONE', True) then
    begin
      Result := Rest.TrimRight;
      if Result.EndsWith('*)') then
        Result := Copy(Result, 1, Length(Result) - 2).TrimRight
      else if Result.EndsWith('}') then
        Result := Copy(Result, 1, Length(Result) - 1).TrimRight;
      Exit;
    end;
  end;
end;

procedure TIdeShell.RefreshToDo;
begin
  ToDoPlaces := nil;
  ToDoList.Items.BeginUpdate;
  try
    ToDoList.Items.Clear;
    if FFolder = '' then
      Exit;
    for var FileName in SearchFiles('*.pas;*.fpr;*.dpr', FFolder) do
    begin
      var Lines := UnitText(FileName).Replace(#13#10, #10).Split([#10]);
      for var Index := 0 to High(Lines) do
      begin
        var Text := ToDoText(Lines[Index]);
        if Text = '' then
          Continue;
        var Place: TCodePlace;
        Place.FileName := FileName;
        Place.Line := Index + 1;
        Place.Column := 1;
        ToDoPlaces := ToDoPlaces + [Place];
        ToDoList.Items.Add(Format('%s   %s(%d)', [Text, ExtractFileName(FileName), Index + 1]));
      end;
    end;
  finally
    ToDoList.Items.EndUpdate;
  end;
end;

procedure TIdeShell.EditorTokenColor(const ASender: TObject; const AText: string; const ALine: Integer; const AChar: Integer;
  var AForegroundColor: System.UITypes.TColor; var ABackgroundColor: System.UITypes.TColor; var AStyles: TFontStyles;
  var AUnderline: TTextEditorUnderline; var AUnderlineColor: System.UITypes.TColor);
begin
  { names only (a word of letters, digits and _), by what they are: types teal, routines brown, fields blue }
  if (AText = '') or not CharInSet(AText[1], ['A'..'Z', 'a'..'z', '_']) or not (ASender is TCodeEditor) then
    Exit;
  for var Ch in AText do
    if not CharInSet(Ch, ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
      Exit;
  { the words that leave the flow (GExperts' / CnPack's flow control highlighting): red, bold }
  if SameText(AText, 'Exit') or SameText(AText, 'Break') or SameText(AText, 'Continue') or SameText(AText, 'Halt') or
    SameText(AText, 'raise') then
  begin
    AForegroundColor := System.UITypes.TColor($1E1EB4);
    AStyles := AStyles + [TFontStyle.fsBold];
    Exit;
  end;
  { a word that may also be a name, where it is a keyword: as the other keywords }
  var Editor := TCodeEditor(ASender);
  if IsContextWord(AText) and (ALine >= 0) and (ALine < Editor.Lines.Count) and
    not (Editor.Highlighter.TokenType in [ttBlockComment, ttLineComment, ttString]) and
    IsContextKeyword(Editor.Lines[ALine], AChar) then
  begin
    AForegroundColor := Editor.Colors.EditorReservedWordForeground;
    AStyles := Editor.FontStyles.ReservedWord;
    Exit;
  end;
  { a routine's own parameter or local: purple (over a field of the same name) }
  if CodeInsight.IsLocalName(TCodeEditor(ASender), ALine, AText) then
  begin
    AForegroundColor := System.UITypes.TColor($8C3C6E);
    Exit;
  end;
  case CodeInsight.NameKind(TCodeEditor(ASender), AText) of
    't': AForegroundColor := System.UITypes.TColor($807F00);
    'r': AForegroundColor := System.UITypes.TColor($265E79);
    'f': AForegroundColor := System.UITypes.TColor($801000);
  end;
end;

procedure TIdeShell.ShowHost(AHost: TDockHost);
begin
  { hidden: Zen mode, or the bottom one with no project open }
  if AHost.Visible then
    Exit;
  AHost.Visible := True;
  if AHost = BottomDock then
  begin
    BottomDock.Top := EditorArea.ClientHeight;
    BottomDockAsked := not ProjectArea.HasProject;
  end;
end;

{ the focus to AControl, else to its first child that takes it }
function FocusInside(AControl: TControl): Boolean;
begin
  Result := False;
  if not (AControl is TWinControl) or not AControl.Visible then
    Exit;
  var Host := TWinControl(AControl);
  if Host.TabStop and Host.CanFocus then
  begin
    Host.SetFocus;
    Exit(True);
  end;
  for var Index := 0 to Host.ControlCount - 1 do
    if FocusInside(Host.Controls[Index]) then
      Exit(True);
end;

procedure TIdeShell.ViewPanel(const AId: string);
begin
  ShowDockPanel(AId);
  var Host := HostOfPanel(AId);
  { the inspector: its rows, not the object list over them }
  if AId = 'inspector' then
    FocusInside(Inspector)
  else if Assigned(Host) then
    FocusInside(Host.Docking.FindPanel(AId).Content);
end;

procedure TIdeShell.ShowDockPanel(const AId: string);
begin
  var Host := HostOfPanel(AId);
  if Assigned(Host) then
  begin
    ShowHost(Host);
    Host.Docking.SetCollapsed(AId, False);
    Host.Docking.ShowPanel(AId);
  end;
end;

{ a routine's decisions + 1 (McCabe): if, case's branches are not counted apart, while, for, repeat, and, or,
  except's on, the ? of an if expression is an if }
function RoutineComplexity(const AText: string): Integer;
begin
  Result := 1;
  for var Token in Tokenize(AText) do
    if Token.IsWord('if') or Token.IsWord('case') or Token.IsWord('while') or Token.IsWord('for') or Token.IsWord('repeat') or
      Token.IsWord('and') or Token.IsWord('or') or Token.IsWord('on') then
      Inc(Result);
end;

function TIdeShell.ToolsFile: string;
begin
  Result := ExtractFilePath(RecentFile) + 'tools.json';
end;

procedure TIdeShell.LoadExternalTools;
begin
  ExternalTools := nil;
  if Vcl.Base.Forms.Application.Unattended or not FileExists(ToolsFile) then
    Exit;
  var Root: TJsonObject := nil;
  try
    Root := ReadJsonFile(ToolsFile);
  except
    { the IDE starts without them; the file stays as it is }
    on E: EIdeFile do
    begin
      Log(E.Message, okError);
      Exit;
    end;
  end;
  try
    if Root.Contains('tools') and (Root.Types['tools'] <> jdtArray) then
      Exit;
    var List := Root.A['tools'];
    for var Index := 0 to List.Count - 1 do
    begin
      if List.Types[Index] <> jdtObject then
        Continue;
      var Tool: TExternalTool;
      Tool.Title := PlainText(List.O[Index], 'title');
      Tool.Program_ := PlainText(List.O[Index], 'program');
      Tool.Folder := PlainText(List.O[Index], 'folder');
      Tool.Parameters := PlainText(List.O[Index], 'parameters');
      if (Tool.Title <> '') and (Tool.Program_ <> '') then
        ExternalTools := ExternalTools + [Tool];
    end;
  finally
    Root.Free;
  end;
end;

procedure TIdeShell.SaveExternalTools;
begin
  if Vcl.Base.Forms.Application.Unattended then
    Exit;
  { a damaged file (its tools were not read) is not replaced: raises }
  ReadJsonFile(ToolsFile).Free;
  var List := TJsonArray.Create;
  for var Tool in ExternalTools do
    List.Add(JsonObjectOf(['title', Tool.Title, 'program', Tool.Program_, 'folder', Tool.Folder, 'parameters', Tool.Parameters]));
  var Root := JsonObjectOf(['tools', List]);
  try
    WriteJsonFile(ToolsFile, Root);
  finally
    Root.Free;
  end;
end;

const
  { Delphi's macros of Tool Properties that have a meaning here; the functions take a file name in parentheses }
  ToolMacros: array[0..11] of string = ('$EDNAME', '$PATH($EDNAME)', '$NAME($EDNAME)', '$EXT($EDNAME)', '$LINE', '$COL',
    '$CURTOKEN', '$PROJECT', '$EXENAME', '$PATH($EXENAME)', '$PARAMS', '$PROMPT');

function TIdeShell.ExpandToolMacros(const AText: string): string;
begin
  var FileName := if Assigned(Tabs.ActivePage) and FileExists(Tabs.ActivePage.Hint) then Tabs.ActivePage.Hint else '';
  var Line := 0;
  var Column := 0;
  var Token := '';
  if Assigned(ActiveEditor) then
  begin
    Line := ActiveEditor.TextPosition.Line + 1;
    Column := ActiveEditor.TextPosition.Char;
    Token := ActiveEditor.WordAtCursor;
  end;
  Result := '';
  var At := 1;

  { AName at At (its letters ending there: $PATH is not $PATHS): stepped over }
  var Takes := function(const AName: string): Boolean
    begin
      var After := At + Length(AName);
      Result := SameText(Copy(AText, At, Length(AName)), AName) and
        ((After > Length(AText)) or not CharInSet(AText[After], ['A'..'Z', 'a'..'z', '0'..'9', '_']));
      if Result then
        At := After;
    end;
  { the file name a function is given, its macros filled in; none in parentheses: the file in front }
  var Argument := function: string
    begin
      Result := FileName;
      if (At > Length(AText)) or (AText[At] <> '(') then
        Exit;
      var Close := Pos(')', AText, At);
      if Close = 0 then
        Exit;
      Result := ExpandToolMacros(Copy(AText, At + 1, Close - At - 1));
      At := Close + 1;
    end;

  while At <= Length(AText) do
    if AText[At] <> '$' then
    begin
      Result := Result + AText[At];
      Inc(At);
    end
    else if Takes('$EDNAME') then
      Result := Result + FileName
    else if Takes('$PATH') or Takes('$DIR') then
      Result := Result + ExtractFilePath(Argument())
    else if Takes('$NAME') then
      Result := Result + ExtractFileName(Argument())
    else if Takes('$EXT') then
      Result := Result + ExtractFileExt(Argument())
    else if Takes('$LINE') or Takes('$ROW') then
      Result := Result + IntToStr(Line)
    else if Takes('$COL') then
      Result := Result + IntToStr(Column)
    else if Takes('$CURTOKEN') then
      Result := Result + Token
    else if Takes('$PROJECT') then
      Result := Result + FFolder
    else if Takes('$EXENAME') then
      Result := Result + (if FFolder <> '' then Runner.RunTarget else '')
    else if Takes('$PARAMS') then
      Result := Result + (if FFolder <> '' then Runner.RunParameters else '')
    { what is asked for or saved first is RunExternalTool's }
    else if Takes('$PROMPT') or Takes('$SAVEALL') or Takes('$SAVE') then
    else
    begin
      Result := Result + '$';
      Inc(At);
    end;
end;

procedure TIdeShell.RunExternalTool(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > High(ExternalTools)) then
    Exit;
  SaveAll;
  var Tool := ExternalTools[AIndex];
  var ProgramFile := ExpandToolMacros(Tool.Program_);
  var Parameters := Trim(ExpandToolMacros(Tool.Parameters));
  { Delphi's: the parameters shown to change before the tool runs }
  if (Pos('$PROMPT', UpperCase(Tool.Parameters)) > 0) and
    not InputQuery(PlainCaption(Tool.Title), SRes(@SToolParameters), Parameters) then
    Exit;
  var Folder := ExcludeTrailingPathDelimiter(ExpandToolMacros(Tool.Folder));
  if Folder = '' then
    Folder := if FFolder <> '' then FFolder else ExtractFilePath(ProgramFile);
  var Answer := ShellExecuteW(0, 'open', PWideChar(UnicodeString(ProgramFile)), PWideChar(UnicodeString(Parameters)),
    PWideChar(UnicodeString(Folder)), SW_SHOWNORMAL);
  { above 32: started }
  if NativeInt(Answer) <= 32 then
  begin
    var Problem := Format(SRes(@SToolFailed), [PlainCaption(Tool.Title), SysErrorMessage(GetLastError)]);
    Log(Problem, okError);
    if not Vcl.Base.Forms.Application.Unattended then
      Vcl.Base.Dialogs.ShowMessageBox(Problem, mkError);
    Exit;
  end;
  Log(PlainCaption(Tool.Title) + ': ' + ProgramFile + ' ' + Parameters);
end;

{ Tools > Icon Explorer: a program of its own beside the IDE (tools\lumiicons), the one TImageList's editor shows }
procedure TIdeShell.ShowIconExplorer;
begin
  var Folder := ExtractFilePath(ParamStr(0));
  var ProgramFile := Folder + 'lumiIcons.exe';
  var Answer := ShellExecuteW(0, 'open', PWideChar(UnicodeString(ProgramFile)), nil, PWideChar(UnicodeString(Folder)),
    SW_SHOWNORMAL);
  { above 32: started }
  if NativeInt(Answer) > 32 then
    Exit;
  var Problem := Format(SRes(@SToolFailed), ['lumiIcons', SysErrorMessage(GetLastError)]);
  Log(Problem, okError);
  if not Vcl.Base.Forms.Application.Unattended then
    Vcl.Base.Dialogs.ShowMessageBox(Problem, mkError);
end;

{ a macro's menu item: its text put in at the box's caret }
function MacroClick(AEdit: TCustomEdit; const AMacro: string): TMenuClickEvent;
begin
  Result := procedure(ASender: TObject)
    begin
      AEdit.InsertText(AMacro);
      AEdit.SetFocus;
    end;
end;

procedure TIdeShell.ConfigureToolsDialog;
begin
  var Tools_ := Copy(ExternalTools);
  var Dialog := ModalDialog(PlainCaption(SRes(@SCmdToolsConfigureTools)), dsMedium);
  try
    var List := TListBox.Create(Dialog);
    List.Parent := Dialog;
    var Captions := [SRes(@SToolTitle), SRes(@SToolProgram), SRes(@SToolFolder), SRes(@SToolParameters)];
    var Edits: TArray<TCustomEdit> := nil;
    for var I := 0 to High(Captions) do
    begin
      var Caption := TLabel.Create(Dialog);
      Caption.Parent := Dialog;
      Caption.Caption := Captions[I];
      if I = 1 then
        Edits := Edits + [NewBrowseEdit(Dialog, Dialog, '', procedure
          begin
            var Picked := PickFile(Dialog, SRes(@SToolProgramFilter), False, ExtractFilePath(Edits[1].Text));
            if Picked = '' then
              Exit;
            Edits[1].Text := Picked;
          end)]
      else if I = 2 then
        Edits := Edits + [NewBrowseEdit(Dialog, Dialog, '', procedure
          begin
            var Picked := PickFolder(Dialog, Edits[2].Text);
            if Picked <> '' then
              Edits[2].Text := Picked;
          end)]
      else
      begin
        var Edit := TEdit.Create(Dialog);
        Edit.Parent := Dialog;
        Edits := Edits + [Edit];
      end;
    end;
    var Macros := TButton.Create(Dialog);
    Macros.Parent := Dialog;
    Macros.Caption := SRes(@SToolMacros);
    var MacroMenu := TPopupMenu.Create(Dialog);
    for var Macro in ToolMacros do
      MacroMenu.AddItem(Macro, MacroClick(Edits[3], Macro));
    Macros.OnClick := ToolButtonHandler(procedure
      begin
        var Below := Macros.ClientToScreen(Point(0, Macros.Height));
        MacroMenu.Popup(Below.X, Below.Y);
      end);

    var Buttons: TArray<TButton> := nil;
    for var Caption in [SRes(@SToolAdd), SRes(@SToolRemove), SRes(@SMacroLibraryMoveUp), SRes(@SMacroLibraryMoveDown)] do
    begin
      var Button := TButton.Create(Dialog);
      Button.Parent := Dialog;
      Button.Caption := Caption;
      Buttons := Buttons + [Button];
    end;

    var Shown := -1;
    { the edits keep what is typed in the tool shown }
    var Keep := procedure
      begin
        if (Shown < 0) or (Shown > High(Tools_)) then
          Exit;
        Tools_[Shown].Title := Trim(Edits[0].Text);
        Tools_[Shown].Program_ := Trim(Edits[1].Text);
        Tools_[Shown].Folder := Trim(Edits[2].Text);
        Tools_[Shown].Parameters := Trim(Edits[3].Text);
        if Shown < List.Items.Count then
          List.Items[Shown].Caption := Tools_[Shown].Title;
      end;
    { a tool's values in the edits; none (-1): empty and grey }
    var Show := procedure(AIndex: Integer)
      begin
        Shown := AIndex;
        var Chosen := (AIndex >= 0) and (AIndex <= High(Tools_));
        var Tool := if Chosen then Tools_[AIndex] else Default(TExternalTool);
        Edits[0].Text := Tool.Title;
        Edits[1].Text := Tool.Program_;
        Edits[2].Text := Tool.Folder;
        Edits[3].Text := Tool.Parameters;
        for var Edit in Edits do
          Edit.Enabled := Chosen;
        Macros.Enabled := Chosen;
        Buttons[1].Enabled := Chosen;
        Buttons[2].Enabled := Chosen and (AIndex > 0);
        Buttons[3].Enabled := Chosen and (AIndex < High(Tools_));
      end;
    { the list made again, ASelect chosen }
    var Fill := procedure(ASelect: Integer)
      begin
        Shown := -1;
        List.Items.Clear;
        for var Tool in Tools_ do
          List.Items.Add(Tool.Title);
        List.SelectedIndex := ASelect;
        Show(ASelect);
      end;
    var Move := procedure(AStep: Integer)
      begin
        Keep();
        var Target := Shown + AStep;
        if (Shown < 0) or (Target < 0) or (Target > High(Tools_)) then
          Exit;
        var Moved := Tools_[Shown];
        Tools_[Shown] := Tools_[Target];
        Tools_[Target] := Moved;
        Fill(Target);
      end;
    List.OnSelect := ToolListChangeHandler(List, procedure(AIndex: Integer)
      begin
        if AIndex = Shown then
          Exit;
        Keep();
        Show(AIndex);
      end);
    Buttons[0].OnClick := ToolButtonHandler(procedure
      begin
        Keep();
        var Tool := Default(TExternalTool);
        Tool.Title := 'Tool' + IntToStr(Length(Tools_) + 1);
        Tools_ := Tools_ + [Tool];
        Fill(High(Tools_));
        Edits[0].SetFocus;
        Edits[0].SelectAll;
      end);
    Buttons[1].OnClick := ToolButtonHandler(procedure
      begin
        if (Shown < 0) or (Shown > High(Tools_)) then
          Exit;
        var Deleted := Shown;
        Delete(Tools_, Deleted, 1);
        Fill(Min(Deleted, High(Tools_)));
      end);
    Buttons[2].OnClick := ToolButtonHandler(procedure begin Move(-1); end);
    Buttons[3].OnClick := ToolButtonHandler(procedure begin Move(1); end);
    Fill(if Tools_ <> nil then 0 else -1);
    DialogButtons(Dialog);
    ArrangeListBeside(Dialog, List, [Buttons[0], Buttons[1], Buttons[2], Buttons[3]]);

    { stays open until every tool has a title and a program }
    while True do
    begin
      if Dialog.ShowModal <> mrOk then
        Exit;
      Keep();
      var Incomplete := -1;
      for var I := High(Tools_) downto 0 do
        if (Tools_[I].Title = '') or (Tools_[I].Program_ = '') then
          Incomplete := I;
      if Incomplete < 0 then
        Break;
      Fill(Incomplete);
      Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SToolIncomplete),
        [if Tools_[Incomplete].Title <> '' then Tools_[Incomplete].Title else 'Tool' + IntToStr(Incomplete + 1)]), mkError);
    end;
    ExternalTools := Tools_;
    SaveExternalTools;
    BuildMenu;
  finally
    Dialog.Free;
  end;
end;

{ Delphi's files and ours: what Source Files Only keeps }
function IsSourceFile(const AFileName: string): Boolean;
begin
  var Ext := LowerCase(ExtractFileExt(AFileName));
  Result := (Ext = '.pas') or (Ext = '.fpr') or (Ext = '.dpr') or (Ext = '.fpk') or (Ext = '.dpk') or (Ext = '.inc') or (Ext = '.form') or (Ext = '.dfm') or
    (Ext = '.rc') or (Ext = '.res') or (Ext = '.groupproj') or IsProjectFileName(AFileName);
end;

function IsHiddenPath(const APath: string): Boolean;
begin
  var Attributes := GetFileAttributes(PChar(APath));
  Result := (Attributes <> INVALID_FILE_ATTRIBUTES) and (Attributes and FILE_ATTRIBUTE_HIDDEN <> 0);
end;

procedure TIdeShell.RefreshFileExplorer;

var
  Filter: string;

  { a folder's node with what passes the filter in it (a folder whose name passes: all of it); False: none passed }
  function AddFolder(AParent: TTreeNode; const AFolder: string; ADepth: Integer; var ACount: Integer; AAll: Boolean): Boolean;
  begin
    Result := False;
    if (ADepth > 8) or (ACount > 3000) then
      Exit;
    for var Folder in TDirectory.GetDirectories(AFolder) do
    begin
      var Name := ExtractFileName(Folder);
      if SameText(Name, '.git') then
        Continue;
      { the build output (out, dcu, __history) and hidden folders only when shown }
      if not Options.FilesBuildOutput and (SameText(Name, 'out') or SameText(Name, 'dcu') or SameText(Name, '__history')) then
        Continue;
      if not Options.FilesHidden and (Name.StartsWith('.') or IsHiddenPath(Folder)) then
        Continue;
      var Node := AParent.AddChild(Name);
      { a folder's own path in the tag-less hint's place: its children tell it apart from a file by DirectoryExists }
      Node.Hint := Folder;
      var Whole := AAll or (Filter = '') or Name.ToLower.Contains(Filter);
      if AddFolder(Node, Folder, ADepth + 1, ACount, Whole) or Whole then
      begin
        Result := True;
        if Filter <> '' then
          Node.Expanded := True;
      end
      else
        AParent.Children.Delete(AParent.Children.Count - 1);
    end;
    for var FileName in TDirectory.GetFiles(AFolder) do
    begin
      if not AAll and (Filter <> '') and not ExtractFileName(FileName).ToLower.Contains(Filter) then
        Continue;
      if not Options.FilesHidden and (ExtractFileName(FileName).StartsWith('.') or IsHiddenPath(FileName)) then
        Continue;
      if Options.FilesSourceOnly and not IsSourceFile(FileName) then
        Continue;
      if not Options.FilesBuildOutput and (SameText(ExtractFileExt(FileName), '.o') or SameText(ExtractFileExt(FileName), '.ppu')
        or SameText(ExtractFileExt(FileName), '.dcu')) then
        Continue;
      Inc(ACount);
      var Node := AParent.AddChild(ExtractFileName(FileName));
      Node.Hint := FileName;
      Result := True;
    end;
  end;

begin
  FileTree.RootNodes.Clear;
  if (FFolder = '') or not DirectoryExists(FFolder) then
    Exit;
  Filter := Trim(FileFilter.Text).ToLower;
  var Roots: TArray<string> := [FFolder];
  for var Pinned in Options.FilesPinned.Split([';']) do
    if (Pinned <> '') and DirectoryExists(Pinned) and not SameText(ExcludeTrailingPathDelimiter(Pinned), ExcludeTrailingPathDelimiter(FFolder)) then
      Roots := Roots + [Pinned];
  for var Index := 0 to High(Roots) do
  begin
    var Root := TTreeNode(FileTree.RootNodes.Add);
    Root.Text := ExtractFileName(ExcludeTrailingPathDelimiter(Roots[Index]));
    Root.Hint := Roots[Index];
    var Count := 0;
    AddFolder(Root, Roots[Index], 0, Count, False);
    Root.Expanded := Index = 0;
  end;
  FileTree.Invalidate;
end;

procedure TIdeShell.FileFilterChange(Sender: TObject);
begin
  RefreshFileExplorer;
end;

procedure TIdeShell.PaletteFilterChange(Sender: TObject);
begin
  Palette.Filter := PaletteFilter.Text;
end;

procedure TIdeShell.PaletteFilterKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Palette.HandleNavigationKey(Key) then
    Key := 0;
end;

procedure TIdeShell.PaletteFiltered(Sender: TObject);
begin
  if PaletteFilter.Text = Palette.Filter then
    Exit;
  PaletteFilter.Text := Palette.Filter;
  { typed into the list: the typing goes on in the box }
  if Palette.Focused and (Palette.Filter <> '') then
  begin
    PaletteFilter.SetFocus;
    PaletteFilter.SelStart := Length(PaletteFilter.Text);
  end;
end;

function TIdeShell.FileNodePath(ANode: TTreeNode): string;
begin
  Result := if Assigned(ANode) then ANode.Hint else '';
end;

procedure TIdeShell.FilesNew(AFolder: Boolean);
begin
  var Selected := FileNodePath(FileTree.SelectedNode);
  var Folder := if DirectoryExists(Selected) then Selected else if Selected <> '' then ExtractFileDir(Selected) else FFolder;
  if Folder = '' then
    Exit;
  var Name := '';
  if not InputQuery(DialogCaption(SRes(if AFolder then @SFilesNewFolder else @SFilesNewFile)), SRes(@SPromptFileName), Name) or
    (Trim(Name) = '') then
    Exit;
  var Target := TPath.Combine(Folder, Trim(Name));
  if FileExists(Target) or DirectoryExists(Target) then
    Exit;
  if AFolder then
    ForceDirectories(Target)
  else
  begin
    TFile.WriteAllText(Target, '');
    OpenToType(Target);
  end;
  RefreshFileExplorer;
end;

{ where AFile is after AOld (a file, or a folder it lies in) became ANew; '': it did not move }
function MovedPath(const AFile, AOld, ANew: string): string;
begin
  Result := '';
  if AFile = '' then
    Exit;
  var FullName := ExpandFileName(AFile);
  var Old := ExcludeTrailingPathDelimiter(ExpandFileName(AOld));
  if SameText(FullName, Old) then
    Result := ANew
  else if SameText(Copy(FullName, 1, Length(Old) + 1), Old + '\') then
    Result := ANew + Copy(FullName, Length(Old) + 1, MaxInt);
end;

procedure TIdeShell.FilesRename;
begin
  var Path := FileNodePath(FileTree.SelectedNode);
  if (Path = '') or SameText(ExcludeTrailingPathDelimiter(Path), ExcludeTrailingPathDelimiter(FFolder)) then
    Exit;
  { a unit: Rename Unit (its uses clauses with it) }
  if SameText(ExtractFileExt(Path), '.pas') then
  begin
    var NewUnit := ChangeFileExt(ExtractFileName(Path), '');
    if InputQuery(DialogCaption(SRes(@SCmdRefactorRenameUnit)), SRes(@SPromptUnitName), NewUnit) and (Trim(NewUnit) <> '') then
      if IsUnitName(Trim(NewUnit)) then
        Refactoring.RenameUnit(Path, Trim(NewUnit))
      else
        ShowMessageBox(SRes(@SUnitNameInvalid, [Trim(NewUnit)]), mkError);
    RefreshFileExplorer;
    Exit;
  end;
  var NewName := ExtractFileName(ExcludeTrailingPathDelimiter(Path));
  if not InputQuery(DialogCaption(SRes(@SFilesRename)), SRes(@SPromptFileName), NewName) or (Trim(NewName) = '') then
    Exit;
  var Target := TPath.Combine(ExtractFileDir(ExcludeTrailingPathDelimiter(Path)), Trim(NewName));
  if FileExists(Target) or DirectoryExists(Target) then
    Exit;
  if not RenameFile(Path, Target) then
  begin
    ShowMessageBox(SysErrorMessage(GetLastError), mkError);
    Exit;
  end;
  { the open files follow, a renamed folder's too: a save would make the old one again }
  for var I := 0 to Tabs.PageCount - 1 do
  begin
    var Moved := MovedPath(Tabs.Pages[I].Hint, Path, Target);
    if Moved <> '' then
      SetPageFile(Tabs.Pages[I], Moved);
  end;
  for var Design in FormDesigner.Designs do
  begin
    var Moved := MovedPath(Design.FileName, Path, Target);
    if Moved <> '' then
      Design.FileName := Moved;
  end;
  RefreshFileExplorer;
end;

procedure TIdeShell.FilesDelete;
begin
  var Path := ExcludeTrailingPathDelimiter(FileNodePath(FileTree.SelectedNode));
  if (Path = '') or SameText(Path, ExcludeTrailingPathDelimiter(FFolder)) or not (FileExists(Path) or DirectoryExists(Path)) then
    Exit;
  if Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SFilesDeleteAsk), [ExtractFileName(Path)]), mkConfirmation, [mbnYes, mbnNo]) <> IDYES then
    Exit;
  { to the Recycle Bin (the name twice zero-ended) }
  var From := Path + #0#0;
  var Operation := Default(SHFILEOPSTRUCTW);
  Operation.hwnd := Handle;
  Operation.wFunc := FO_DELETE;
  Operation.pFrom := PWideChar(From);
  Operation.fFlags := FOF_ALLOWUNDO or FOF_NOCONFIRMATION;
  SHFileOperationW(Operation);
  RefreshFileExplorer;
end;

procedure TIdeShell.RefreshFileExplorerKeeping;
begin
  var Opened := TStringList.Create;
  try
    KeepOpened(FileTree.RootNodes, Opened);
    var Selected := FileNodePath(FileTree.SelectedNode);
    RefreshFileExplorer;
    var Reopen: TProc<TTreeNodes> := nil;
    var Found: TTreeNode := nil;
    Reopen := procedure(ANodes: TTreeNodes)
      begin
        for var Index := 0 to ANodes.Count - 1 do
        begin
          var Node := ANodes[Index];
          if (Selected <> '') and SameText(Node.Hint, Selected) then
            Found := Node;
          if Opened.IndexOf(Node.Hint) >= 0 then
          begin
            Node.Expanded := True;
            Reopen(Node.Children);
          end;
        end;
      end;
    Reopen(FileTree.RootNodes);
    Reopen := nil;
    if Assigned(Found) then
      FileTree.SelectNode(Found);
    FileTree.Invalidate;
  finally
    Opened.Free;
  end;
end;

procedure TIdeShell.WatchProjectFiles;
begin
  if not SameText(FilesWatchFolder, FFolder) then
  begin
    if (FilesWatch <> 0) and (FilesWatch <> INVALID_HANDLE_VALUE) then
      Win32.Storage.FileSystem.FindCloseChangeNotification(FilesWatch);
    FilesWatch := 0;
    FilesWatchFolder := FFolder;
    if (FFolder <> '') and DirectoryExists(FFolder) then
      FilesWatch := Win32.Storage.FileSystem.FindFirstChangeNotificationW(PChar(FFolder), True,
        Win32.Storage.FileSystem.FILE_NOTIFY_CHANGE_FILE_NAME or Win32.Storage.FileSystem.FILE_NOTIFY_CHANGE_DIR_NAME);
  end;
  if (FilesWatch = 0) or (FilesWatch = INVALID_HANDLE_VALUE) then
    Exit;
  { signalled: again, and the explorer a moment later (a build or a save makes several changes) }
  if Cardinal(Win32.System.Threading.WaitForSingleObject(FilesWatch, 0)) = 0 then
  begin
    Win32.Storage.FileSystem.FindNextChangeNotification(FilesWatch);
    FilesWatchDue := GetTickCount64 + 400;
  end;
  if (FilesWatchDue <> 0) and (GetTickCount64 >= FilesWatchDue) then
  begin
    FilesWatchDue := 0;
    RefreshFileExplorerKeeping;
    ProjectTreeDue := 0;
  end;
  { a project file written in place makes no signal: looked at every other second }
  if GetTickCount64 >= ProjectTreeDue then
  begin
    ProjectTreeDue := GetTickCount64 + 2000;
    if ProjectSourcesNow <> ProjectTreeSources then
      RefreshProjectTreeKeeping;
  end;
end;

function TIdeShell.ProjectSourcesNow: string;
begin
  Result := string.Join('|', ProjectArea.SourceFiles(FFolder));
end;

{ a node's place: the texts from the root to it }
function NodePlace(ANode: TTreeNode): string;
begin
  Result := '';
  while Assigned(ANode) do
  begin
    Result := '|' + ANode.Text + Result;
    ANode := ANode.Parent;
  end;
end;

procedure TIdeShell.RefreshProjectTreeKeeping;
begin
  { open or closed, by the node's place: a new node keeps what it is made with }
  var Places := autofree TDictionary<string, Boolean>.Create;
  var Chosen := NodePlace(Tree.SelectedNode);
  var Visit: TProc<TTreeNodes, Boolean> := nil;
  var Found: TTreeNode := nil;
  Visit := procedure(ANodes: TTreeNodes; AIsRestoring: Boolean)
    begin
      for var Index := 0 to ANodes.Count - 1 do
      begin
        var Node := ANodes[Index];
        if Node.Children.Count > 0 then
        begin
          var IsOpen: Boolean;
          if not AIsRestoring then
            Places.AddOrSetValue(NodePlace(Node), Node.Expanded)
          else if Places.TryGetValue(NodePlace(Node), IsOpen) then
            Node.Expanded := IsOpen;
          Visit(Node.Children, AIsRestoring);
        end;
        if AIsRestoring and (Chosen <> '') and (NodePlace(Node) = Chosen) then
          Found := Node;
      end;
    end;
  Visit(Tree.RootNodes, False);
  FillProjectTree;
  Visit(Tree.RootNodes, True);
  Visit := nil;
  if Assigned(Found) then
    Tree.SelectNode(Found);
  Tree.Invalidate;
end;

procedure TIdeShell.FilesPin(const AFolder: string);
begin
  if (AFolder = '') or not DirectoryExists(AFolder) then
    Exit;
  for var Pinned in Options.FilesPinned.Split([';']) do
    if SameText(Pinned, AFolder) then
      Exit;
  Options.FilesPinned := if Options.FilesPinned = '' then AFolder else Options.FilesPinned + ';' + AFolder;
  Settings.SaveOptions;
  RefreshFileExplorer;
end;

procedure TIdeShell.FilesUnpin(const AFolder: string);
begin
  var Kept: TArray<string> := nil;
  for var Pinned in Options.FilesPinned.Split([';']) do
    if (Pinned <> '') and not SameText(Pinned, AFolder) then
      Kept := Kept + [Pinned];
  Options.FilesPinned := string.Join(';', Kept);
  Settings.SaveOptions;
  RefreshFileExplorer;
end;

procedure TIdeShell.FilesLocate(AQuiet: Boolean);
begin
  if Tabs.ActivePage = nil then
    Exit;
  var Wanted := Tabs.ActivePage.Hint;
  if not AQuiet then
  begin
    if FileFilter.Text <> '' then
      { its OnChange fills the list again }
      FileFilter.Text := ''
    else
      RefreshFileExplorer;
    ShowDockPanel('files');
  end;
  var Search: TFunc<TTreeNode, TTreeNode> := nil;
  Search := function(ANode: TTreeNode): TTreeNode
    begin
      Result := nil;
      if SameText(ANode.Hint, Wanted) then
        Exit(ANode);
      for var Index := 0 to ANode.Children.Count - 1 do
      begin
        Result := Search(ANode.Children[Index]);
        if Assigned(Result) then
        begin
          ANode.Expanded := True;
          Exit;
        end;
      end;
    end;
  for var Index := 0 to FileTree.RootNodes.Count - 1 do
  begin
    var Found := Search(TTreeNode(FileTree.RootNodes[Index]));
    if Assigned(Found) then
    begin
      FileTree.SelectNode(Found);
      FileTree.Invalidate;
      Exit;
    end;
  end;
end;

{ a file opened from a list or a tree: the keyboard goes to its text (what was typed next went to the tree) }
procedure TIdeShell.OpenToType(const AFileName: string);
begin
  var Editor := OpenFile(AFileName);
  if Assigned(Editor) and Editor.CanFocus then
    Editor.SetFocus;
end;

procedure TIdeShell.FileTreeDblClick(ANode: TTreeNode);
begin
  if (ANode = nil) or (ANode.Hint = '') or not FileExists(ANode.Hint) then
    Exit;
  { the IDE's own kinds in the IDE; anything else in its own program }
  var Extension := LowerCase(ExtractFileExt(ANode.Hint));
  if (Extension = '.pas') or (Extension = '.fpr') or (Extension = '.dpr') or (Extension = '.fpk') or (Extension = '.dpk') or (Extension = '.inc') or (Extension = '.form') or
    (Extension = '.json') or (Extension = '.css') or (Extension = '.md') or (Extension = '.txt') or (Extension = '.diff') then
    OpenToType(ANode.Hint)
  else
    ShellExecuteW(0, 'open', PWideChar(UnicodeString(ANode.Hint)), nil, nil, SW_SHOWNORMAL);
end;

procedure TIdeShell.RefreshClassExplorer;
begin
  ClassTree.RootNodes.Clear;
  if FFolder = '' then
    Exit;
  for var FileName in SearchFiles('*.pas;*.fpr;*.dpr', FFolder) do
  begin
    var Outline := CodeInsight.Outlines.Outline(FileName, UnitText(FileName));
    var UnitNode: TTreeNode := nil;
    for var TypeNode in Outline.Types do
    begin
      if not (TypeNode.Kind in [okClass, okInterface, okRecord]) then
        Continue;
      if UnitNode = nil then
      begin
        UnitNode := TTreeNode(ClassTree.RootNodes.Add);
        UnitNode.Text := ExtractFileName(FileName);
        UnitNode.Hint := FileName;
      end;
      var ClassNode := UnitNode.AddChild(TypeNode.Name + TypeNode.Detail.Replace(' ', ''));
      ClassNode.Hint := FileName;
      ClassNode.Tag := TypeNode.Line;
      for var Index := 0 to TypeNode.Count - 1 do
      begin
        var Member := TypeNode[Index];
        if not (Member.Kind in [okField, okMethod, okProperty]) then
          Continue;
        var MemberNode := ClassNode.AddChild(Member.Name + (if Member.Detail <> '' then
          (if Member.Kind = okMethod then Member.Detail else ': ' + Member.Detail) else ''));
        MemberNode.Hint := FileName;
        MemberNode.Tag := Member.Line;
      end;
    end;
  end;
end;

{ a lens's click: the caret on the routine's name, then Find References (made in a call of its own: one closure
  per lens) }
function CodeLensClick(AShell: TIdeShell; AEditor: TCodeEditor; ALine, AColumn: Integer): TProc;
begin
  Result := procedure
    begin
      AEditor.TextPosition := GetPosition(AColumn, ALine);
      ExecuteCommand('search.findReferences');
    end;
end;

{ the word of a qualified name after its last dot }
function LastNamePart(const AName: string): string;
begin
  Result := Copy(AName, AName.LastIndexOf('.') + 2, MaxInt);
end;

{ does a body line (from ALine to AEndLine, 1-based, header excluded) of ALines call ACallee: a whole word, not on a
  routine header }
function BodyCalls(const ALines: TArray<string>; ALine, AEndLine: Integer; const ACallee: string): Boolean;
begin
  Result := False;
  for var LineIndex := ALine to Min(AEndLine - 1, High(ALines)) do
  begin
    var Code := ALines[LineIndex];
    if Code.Contains('procedure ') or Code.Contains('function ') then
      Continue;
    var At := Pos(LowerCase(ACallee), LowerCase(Code));
    while At > 0 do
    begin
      var Before := if At > 1 then Code[At - 1] else ' ';
      var After := if At + Length(ACallee) <= Length(Code) then Code[At + Length(ACallee)] else ' ';
      if not CharInSet(Before, ['A'..'Z', 'a'..'z', '0'..'9', '_']) and
        not CharInSet(After, ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
        Exit(True);
      At := Pos(LowerCase(ACallee), LowerCase(Code), At + 1);
    end;
  end;
end;

procedure TIdeShell.ClassTreeDblClick(ANode: TTreeNode);
begin
  if (ANode = nil) or (ANode.Hint = '') or not FileExists(ANode.Hint) then
    Exit;
  var Place: TCodePlace;
  Place.FileName := ANode.Hint;
  Place.Line := Max(1, ANode.Tag);
  Place.Column := 1;
  GoToPlace(Place);
end;

procedure TIdeShell.AddToDo(const AText: string);
begin
  var Editor := ActiveEditor;
  if (Editor = nil) or (Trim(AText) = '') then
    Exit;
  var Lines := Editor.Text.Replace(#13#10, #10).Split([#10]);
  var Line := Editor.TextPosition.Line;
  if Line > Length(Lines) then
    Line := Length(Lines);
  var Indent := '';
  if Line < Length(Lines) then
    Indent := Copy(Lines[Line], 1, Length(Lines[Line]) - Length(TrimLeft(Lines[Line])));
  Insert(Indent + '{ TODO : ' + Trim(AText) + ' }', Lines, Line);
  ReplaceEditorText(Editor, string.Join(sLineBreak, Lines));
  Editor.TextPosition := GetPosition(Length(Indent), Line);
  RefreshToDo;
end;

procedure TIdeShell.ChangeToDo(AIndex: Integer; const AText: string);
begin
  if (AIndex < 0) or (AIndex > High(ToDoPlaces)) then
    Exit;
  var Place := ToDoPlaces[AIndex];
  var Editor := OpenFile(Place.FileName);
  if Editor = nil then
    Exit;
  var Lines := Editor.Text.Replace(#13#10, #10).Split([#10]);
  var Line := Place.Line - 1;
  if (Line < 0) or (Line > High(Lines)) then
    Exit;
  { where the comment starts: the opener ToDoText found }
  var At := 0;
  for var Opener in ['//', '{', '(*'] do
  begin
    var Found := Pos(Opener, Lines[Line]);
    if (Found > 0) and (ToDoText(Copy(Lines[Line], Found, MaxInt)) <> '') then
    begin
      At := Found;
      Break;
    end;
  end;
  if At = 0 then
    Exit;
  var Before := Copy(Lines[Line], 1, At - 1);
  if Trim(AText) <> '' then
    Lines[Line] := Before + '{ TODO : ' + Trim(AText) + ' }'
  else if Trim(Before) = '' then
    Delete(Lines, Line, 1)
  else
    Lines[Line] := Before.TrimRight;
  ReplaceEditorText(Editor, string.Join(sLineBreak, Lines));
  RefreshToDo;
end;

procedure TIdeShell.ToDoDblClick(ASender: TObject; AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex <= High(ToDoPlaces)) then
    GoToPlace(ToDoPlaces[AIndex]);
end;

{ what the palette learned (its counts, the recent ones), for the next start }
function TIdeShell.WindowPlaceText: string;
begin
  Result := '';
  if not HandleAllocated then
    Exit;
  var Placement: Win32.UI.WindowsAndMessaging.WINDOWPLACEMENT;
  Placement.length := SizeOf(Placement);
  if not Win32.UI.WindowsAndMessaging.GetWindowPlacement(Handle, Placement) then
    Exit;
  with Placement.rcNormalPosition do
    Result := Format('%d,%d,%d,%d,%d', [Left, Top, Right, Bottom, Ord(Placement.showCmd = SW_SHOWMAXIMIZED)]);
end;

procedure TIdeShell.RestoreWindowPlace(const APlace: string);
begin
  var Parts := APlace.Split([',']);
  if Length(Parts) <> 5 then
    Exit;
  var Place := Rect(StrToIntDef(Parts[0], 0), StrToIntDef(Parts[1], 0), StrToIntDef(Parts[2], 0), StrToIntDef(Parts[3], 0));
  { not off every monitor (one unplugged since), and not too small to see }
  if (Place.Width < 200) or (Place.Height < 150) or (Win32.Graphics.Gdi.MonitorFromRect(Place, Win32.Graphics.Gdi.MONITOR_DEFAULTTONULL) = 0) then
    Exit;
  var Placement: Win32.UI.WindowsAndMessaging.WINDOWPLACEMENT;
  Placement.length := SizeOf(Placement);
  Win32.UI.WindowsAndMessaging.GetWindowPlacement(Handle, Placement);
  Placement.rcNormalPosition := Place;
  Placement.showCmd := if Parts[4] = '1' then SW_SHOWMAXIMIZED else SW_SHOWNORMAL;
  Win32.UI.WindowsAndMessaging.SetWindowPlacement(Handle, Placement);
end;

procedure TIdeShell.ChooseFolder;
begin
  { Delphi's Open Project: a project file (or a group's) }
  var ProjectDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
  try
    ProjectDialog.Filter := 'lumiStudio project (*' + ProjectFileExtension + ';*.lumigroup)|*' + ProjectFileExtension +
      ';*.lumigroup';
    ProjectDialog.InitialDir := FFolder;
    if ProjectDialog.Execute(Handle) then
      OpenProject(ProjectDialog.FileName);
  finally
    ProjectDialog.Free;
  end;
end;

{ the terminal panel brought forward; its shell started in the project folder once }
procedure TIdeShell.ShowTerminal;
begin
  ShowBottomPanel('terminal');
  if Terminal.IsAlive then
    Exit;
  try
    Terminal.WorkingDir := FFolder;
    Terminal.Start;
  except
    on E: Exception do
      Log(SRes(@SLogTerminalMissing), okWarning);
  end;
end;

{ AFolder, from AProject when it is relative; '' when it is not there, or is no path at all (typed by hand) }
function FolderThere(const AProject, AFolder: string): string;
begin
  if (AFolder = '') or not TPath.HasValidPathChars(AFolder) then
    Exit('');
  if (AProject = '') and not TPath.IsPathRooted(AFolder) then
    Exit('');
  Result := ExpandFileName(TPath.Combine(AProject, AFolder));
  if not DirectoryExists(Result) then
    Result := '';
end;

function TIdeShell.DefaultWorkingFolder: string;
begin
  Result := FolderThere(FFolder, Trim(Options.WorkingFolder));
end;

function TIdeShell.WorkingFolder: string;
begin
  var Own := if FFolder <> '' then Runner.ReadRunSettings(FFolder).Folder else '';
  if Own = '' then
    Exit(DefaultWorkingFolder);
  Result := FolderThere(FFolder, Own);
end;

procedure TIdeShell.ApplyWorkingFolder;
begin
  var Folder := WorkingFolder;
  if Folder = '' then
    Folder := FFolder;
  if Folder = '' then
    Exit;
  { not the process's current folder: Windows would not let the project's folder be renamed or deleted while it is open }
  for var Design in FormDesigner.Designs do
    Design.Designer.BaseFolder := Folder;
end;

procedure TIdeShell.ChooseProjectStyle;
begin
  if FFolder = '' then
    Exit;
  var Styles := AppStyles(ExtractFilePath(ParamStr(0)), CurrentLangCode);
  var Titles, Icons, Details: TArray<string>;
  for var Style in Styles do
  begin
    Titles := Titles + [Style.Title];
    Icons := Icons + ['file'];
    Details := Details + [Style.Description];
  end;
  if Styles = nil then
    Exit;
  var Chosen: Integer := ChooseOfFew(PlainCaption(SRes(@SCmdProjectStyle)), Titles, Icons, Details);
  if Chosen < 0 then
    Exit;
  { what is typed in an open app.css goes into app.css.bak, not lost }
  SaveAll;
  try
    var Kept: string;
    var Sheet := ApplyAppStyle(ExcludeTrailingPathDelimiter(FFolder), Styles[Chosen], True, Kept);
    Log(Format(if Kept <> '' then SRes(@SStyleApplied) else SRes(@SStyleAppliedOnly), [Styles[Chosen].Title, Sheet]));
  except
    on E: Exception do
      ShowMessageBox(E.Message, mkError);
  end;
end;

procedure TIdeShell.SetLanguage(const ACode: string);
begin
  ChangeLanguage(ACode);
  { kept for the next start }
  Options.Language := ACode;
  Settings.SaveOptions;
  Log(SRes(@SLogLanguage, [ACode]));
end;

procedure TOutputList.MouseDown(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  inherited;
  if AButton = mbRight then
  begin
    var Index := IndexAt(AX, AY);
    if (Index >= 0) and not Items[Index].Selected then
      SelectedIndex := Index;
  end;
end;

function TOutputList.MessageText: string;
begin
  var Lines: TArray<string>;
  SetLength(Lines, Items.Count);
  for var Index := 0 to High(Lines) do
    Lines[Index] := Items[Index].SubItems[1];
  Result := string.Join(sLineBreak, Lines);
end;

procedure TOutputList.CopyRows(AAll: Boolean);
begin
  var Lines := TStringList.Create;
  try
    for var Index := 0 to Items.Count - 1 do
    begin
      var Item := Items[Index];
      if AAll or Item.Selected then
        Lines.Add(Item.Caption + #9 + Item.SubItems[0] + #9 + Item.SubItems[1] + #9 + Item.SubItems[2]);
    end;
    if Lines.Count > 0 then
      Vcl.Clipbrd.Clipboard.AsText := Lines.Text;
  finally
    Lines.Free;
  end;
end;

procedure TIdeShell.Log(const AText: string; AKind: TOutputKind);
begin
  LogEntry(AText, AKind, nil);
end;

procedure TIdeShell.OutputRowDblClick(ASender: TObject; AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= Output.Items.Count) or not (Output.Items[AIndex].Data is TOutputEntry) then
    Exit;
  var Entry := TOutputEntry(Output.Items[AIndex].Data);
  if (Entry.FileName <> '') and FileExists(Entry.FileName) then
  begin
    RecordPlace;
    var Opened := OpenForPlace(Entry.FileName);
    if Assigned(Opened) then
    begin
      Opened.TextPosition := GetPosition(Max(Entry.Column, 1), Max(Entry.Line, 1) - 1);
      Opened.SetFocus;
    end;
  end
  else if Entry.Command <> '' then
    ExecuteCommand(Entry.Command);
end;

procedure TIdeShell.LogEntry(const AText: string; AKind: TOutputKind; AEntry: TOutputEntry);
begin
  { a plain line is told once: in the output when that is to be seen, else in the status bar }
  if Assigned(StatusLine) and ((AKind in [okError, okWarning]) or (AText = '') or (Output = nil) or not Output.Showing) then
    StatusLine.ShowMessage(AText, case AKind of okError: imError; okWarning: imWarning; else imPlain);
  if (Output = nil) or (AText = '') then
  begin
    AEntry.Free;
    Exit;
  end;
  var Kind: string;
  case AKind of
    okInfo: Kind := SRes(@SOutputInfo);
    okWarning: Kind := SRes(@SOutputWarning);
    okError: Kind := SRes(@SOutputError);
  end;
  var Stamp := FormatDateTime('hh:nn:ss', Now);
  Output.BeginUpdate;
  try
    for var Line in AText.Replace(#13#10, #10).Replace(#13, #10).Split([#10]) do
    begin
      var Item := Output.Items.Add;
      Item.Caption := Stamp;
      Item.SubItems.Add(Kind);
      Item.SubItems.Add(if (AEntry <> nil) and (AEntry.Level > 0) then StringOfChar(' ', AEntry.Level * 4) + Line else Line);
      if AEntry = nil then
        Item.SubItems.Add('')
      else
      begin
        { a copy for each line of a message: a row owns what it knows }
        var Own := TOutputEntry.Create;
        Own.FileName := AEntry.FileName;
        Own.Line := AEntry.Line;
        Own.Column := AEntry.Column;
        Own.Code := AEntry.Code;
        Own.Command := AEntry.Command;
        Own.Level := AEntry.Level;
        Item.Data := Own;
        Item.OwnsData := True;
        var Place := '';
        if AEntry.FileName <> '' then
          Place := ExtractFileName(AEntry.FileName) + '(' + IntToStr(AEntry.Line) + ')';
        if AEntry.Code <> '' then
          Place := Trim(Place + ' ' + AEntry.Code);
        Item.SubItems.Add(Place);
      end;
    end;
  finally
    Output.EndUpdate;
    AEntry.Free;
  end;
  if Output.SelectedIndex < 0 then
    Output.EnsureVisible(Output.Items.Count - 1);
end;

function TIdeShell.RecentFile: string;
begin
  Result := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'Lumi\lumiStudio\recent.txt';
end;

procedure TIdeShell.SaveSession;
begin
  if Vcl.Base.Forms.Application.Unattended then
    Exit;
  var SessionFile := ExtractFilePath(RecentFile) + 'session.txt';
  { closed with no project: the one of an earlier session does not come back }
  if FFolder = '' then
  begin
    if FileExists(SessionFile) then
      TFile.Delete(SessionFile);
    Exit;
  end;
  var Lines: TArray<string> := [FFolder];
  for var Index := 0 to Tabs.PageCount - 1 do
    if (Tabs.Pages[Index].Hint <> '') and FileExists(Tabs.Pages[Index].Hint) then
      Lines := Lines + [(if Tabs.Pages[Index] = Tabs.ActivePage then '>' else '') + Tabs.Pages[Index].Hint];
  { the group (no file's name starts with a star) }
  if ProjectArea.GroupFile <> '' then
    Lines := Lines + ['*' + ExpandFileName(ProjectArea.GroupFile)];
  TAtomicFile.WriteAllText(SessionFile, string.Join(sLineBreak, Lines) + sLineBreak, True);
  { whose session it is: the IDE (its exe) that saved it }
  TAtomicFile.WriteAllText(ExtractFilePath(RecentFile) + 'session.owner', ParamStr(0), True);
end;

function TIdeShell.RestoreSession: Boolean;
begin
  Result := False;
  var SessionFile := ExtractFilePath(RecentFile) + 'session.txt';
  if Vcl.Base.Forms.Application.Unattended or not FileExists(SessionFile) then
    Exit;
  { a first start of this installation opens nothing: the session was left by another one (a build in a source
    checkout, an earlier install elsewhere) that shares the user's folder with it }
  var OwnerFile := ExtractFilePath(RecentFile) + 'session.owner';
  if not FileExists(OwnerFile) or not SameText(Trim(TFile.ReadAllText(OwnerFile, TEncoding.UTF8)), ParamStr(0)) then
    Exit;
  var Lines := TFile.ReadAllLines(SessionFile, TEncoding.UTF8);
  if (Length(Lines) = 0) or not DirectoryExists(Lines[0]) then
    Exit;
  { the group first (it opens its first project), then the project that was open }
  for var Line in Lines do
    if Line.StartsWith('*') and FileExists(Copy(Line, 2, MaxInt)) then
      try
        OpenFolder(Copy(Line, 2, MaxInt));
      except
        on E: Exception do
          Log(E.Message, okError);
      end;
  if not SameText(FFolder, ExcludeTrailingPathDelimiter(Lines[0])) then
    OpenFolder(Lines[0]);
  var Front := '';
  for var Index := 1 to High(Lines) do
  begin
    var FileName := Lines[Index];
    var InFront := FileName.StartsWith('>');
    if InFront then
      FileName := Copy(FileName, 2, MaxInt);
    if FileExists(FileName) then
    begin
      StartupStep(Format(SRes(@SSplashFile), [ExtractFileName(FileName)]));
      { one that can not be read does not stop the start }
      try
        OpenFile(FileName);
        if InFront then
          Front := FileName;
      except
        on E: Exception do
          Log(E.Message, okError);
      end;
    end;
  end;
  if Front <> '' then
    OpenFile(Front);
  Result := True;
end;

{ a recent list's lines as written (blank ones left out) }
function RecentLines(const AListFile: string): TArray<string>;
begin
  Result := nil;
  if FileExists(AListFile) then
    for var Line in TFile.ReadAllLines(AListFile, TEncoding.UTF8) do
      if Trim(Line) <> '' then
        Result := Result + [Trim(Line)];
end;

procedure TIdeShell.AddRecent(const AFolder: string);
begin
  { a test run leaves the user's list alone }
  if Vcl.Base.Forms.Application.Unattended or (AFolder = '') then
    Exit;
  { the entries kept as they are written, a folder not there now too (a drive not connected): the menu leaves it out,
    the list does not lose it }
  var List: TArray<string> := [AFolder];
  for var Folder in RecentLines(RecentFile) do
    if not SameText(Folder, AFolder) and (Length(List) < Max(1, Options.RecentCount)) then
      List := List + [Folder];
  TAtomicFile.WriteAllText(RecentFile, string.Join(sLineBreak, List) + sLineBreak, True);
end;

function TIdeShell.RecentFilesFile: string;
begin
  Result := ExtractFilePath(RecentFile) + 'recentfiles.txt';
end;

procedure TIdeShell.AddRecentFile(const AFileName: string);
begin
  { a test run and a desktop read back (its files open again) leave the list alone }
  if Vcl.Base.Forms.Application.Unattended or Desktops.LoadingDesktop or not FileExists(AFileName) then
    Exit;
  var FullName := ExpandFileName(AFileName);
  var List: TArray<string> := [FullName];
  for var FileName in RecentLines(RecentFilesFile) do
    if not SameText(FileName, FullName) and (Length(List) < Max(1, Options.RecentFileCount)) then
      List := List + [FileName];
  TAtomicFile.WriteAllText(RecentFilesFile, string.Join(sLineBreak, List) + sLineBreak, True);
end;

function TIdeShell.RecentFiles: TArray<string>;
begin
  Result := nil;
  for var FileName in RecentLines(RecentFilesFile) do
    if FileExists(FileName) and (Length(Result) < Max(1, Options.RecentFileCount)) then
      Result := Result + [FileName];
end;

procedure TIdeShell.UpdateChrome;
begin
  var HasProject := ProjectArea.HasProject;
  if HasProject then
    BottomDockAsked := False;
  var ShowBottom := HasProject or BottomDockAsked;
  if Assigned(BottomDock) and not Desktops.ZenOn and (BottomDock.Visible <> ShowBottom) then
  begin
    BottomDock.Visible := ShowBottom;
    { back at the bottom }
    if BottomDock.Visible then
      BottomDock.Top := EditorArea.ClientHeight;
  end;
end;

procedure TIdeShell.ShowBottomPanel(const AId: string);
begin
  { the dock it is in now: the user may have moved it }
  var Host := HostOfPanel(AId);
  if Host = nil then
    Exit;
  ShowHost(Host);
  Host.Docking.ShowPanel(AId);
end;

{ the splash says the next step and is painted before the step runs }
procedure SplashStep(ASplash: TIdeSplash; const AText: string);
begin
  if ASplash = nil then
    Exit;
  ASplash.Status := AText;
  Vcl.Base.Forms.Application.ProcessMessages;
end;

procedure StartupStep(const AText: string);
begin
  if Assigned(StartupSplash) then
    StartupSplash.Status := AText;
end;

procedure TIdeShell.OpenFolder(const AFolder: string);
begin
  { a project file (the command line, Explorer, File > Open Project): its folder; a group file: the group }
  if SameText(ExtractFileExt(AFolder), '.lumigroup') and FileExists(AFolder) then
  begin
    AddRecent(ExpandFileName(AFolder));
    ProjectArea.OpenGroup(AFolder);
    Exit;
  end;
  var Folder := AFolder;
  if IsProjectFileName(Folder) and FileExists(Folder) then
    Folder := ExtractFileDir(ExpandFileName(Folder));
  Folder := ExcludeTrailingPathDelimiter(Folder);
  if not SameText(Folder, FFolder) then
  begin
    ProjectArea.CheckNotBuilding;
    { another project of the group: the debugging and the tests go on }
    var IsInGroup := False;
    for var Project in ProjectArea.GroupProjects do
      IsInGroup := IsInGroup or SameText(Project, Folder);
    if (FFolder <> '') and not IsInGroup then
    begin
      Debugging.EndSession;
      Testing.ProjectLeft;
    end;
  end;

  { the project left keeps its desktop (its views' layout with its breakpoints and watches) }
  if FFolder <> '' then
    Desktops.SaveProjectDesktop;
  FFolder := Folder;
  AddRecent(FFolder);
  ApplyWorkingFolder;
  Desktops.LoadProjectDesktop;
  FillProjectTree;
  Git.GitRefresh;
  Log(SRes(@SLogFolder, [FFolder]));
  UpdateChrome;
  EmitEvent('project.opened', ['folder', FFolder]);
end;

procedure TIdeShell.CloseProject;
begin
  ProjectArea.CheckNotBuilding;
  { before anything of it ends: the program being debugged goes on when the close is cancelled }
  if not ConfirmSaveTabs then
    Exit;
  Debugging.EndSession;
  { the desktop as it is (its open files), before they close }
  if FFolder <> '' then
    Desktops.SaveProjectDesktop;
  if not CloseAllPages(True) then
    Exit;
  if FFolder <> '' then
    Testing.ProjectLeft;
  FFolder := '';
  FillProjectTree;
  UpdateChrome;
end;

function TIdeShell.CloseProjectAndGroup: Boolean;
begin
  if FFolder <> '' then
    CloseProject;
  Result := FFolder = '';
  if not Result or (ProjectArea.GroupFile = '') then
    Exit;
  ProjectArea.GroupFile := '';
  ProjectArea.GroupProjects := nil;
  ProjectArea.GroupDependencies := nil;
  FillProjectTree;
  UpdateChrome;
end;

function TIdeShell.OpenProject(const APath: string; AShowMain: Boolean): Boolean;
begin
  Result := True;
  var Target := ExcludeTrailingPathDelimiter(ExpandFileName(APath));
  if IsProjectFileName(Target) and FileExists(Target) then
    Target := ExtractFileDir(Target);
  { the one open already, or another of its group: the files open stay }
  var Stays := SameText(Target, FFolder);
  for var Project in ProjectArea.GroupProjects do
    Stays := Stays or SameText(Project, Target);
  if not Stays and not CloseProjectAndGroup then
    Exit(False);
  OpenFolder(APath);
  { the Welcome Page is a tab too }
  if AShowMain and Options.OpenMainForm and (Tabs.PageCount = Ord(Assigned(StartPage.WelcomeTab))) then
  begin
    var MainFile := ProjectArea.MainFormFile;
    if MainFile <> '' then
      OpenFile(MainFile);
  end;
end;

procedure TIdeShell.NeedFolder;
begin
  if FFolder = '' then
    raise ECommandError.Create('no project open');
end;

{ a file's icon in the project manager: by its kind }
function ProjectFileIcon(const AFileName: string): string;
begin
  var Extension := LowerCase(ExtractFileExt(AFileName));
  if (Extension = '.fpk') or (Extension = '.dpk') then
    Result := 'project-package'
  else if (Extension = '.fpr') or (Extension = '.dpr') then
    Result := 'project-app'
  else if Extension = '.form' then
    Result := 'project-form'
  else if Extension = '.pas' then
    Result := 'project-unit'
  else if Extension = '.inc' then
    Result := 'project-include'
  else if Extension = '.css' then
    Result := 'project-style'
  else if Extension = '.iss' then
    Result := 'project-installer'
  else if Extension = '.md' then
    Result := 'project-document'
  else
    Result := 'file';
end;

{ a project's icon: a package (its main file a .fpk, or .lumiproj "package") or a program }
function ProjectIconOf(const AFolder: string): string;
begin
  Result := 'project-app';
  var ProjectFile := ProjectFileFor(AFolder);
  if not FileExists(ProjectFile) then
    Exit;
  var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
  if Doc = nil then
    Exit;
  try
    if IsPackageFileName(PlainText(Doc, 'main')) or Doc.Contains('package') then
      Result := 'project-package';
  finally
    Doc.Free;
  end;
end;

procedure TIdeShell.FillProjectTree;

  { a project folder's sources under ANode (the project manager's: no compiler output), as Delphi's: the program
    first, then the units with each one's form under it, the forms without a unit, the other files }
  procedure AddSources(ANode: TTreeNode; const AFolder: string);
  begin
    if not DirectoryExists(AFolder) then
      Exit;
    { the program (.lumiproj "main", a .fpr or a .pas) is the project itself: Project > View Source }
    var MainName := ProjectArea.ReadProjectSetting(AFolder, 'main');
    { the files taken out of the project (Remove from Project): kept on disk, not listed }
    var Excluded := ProjectArea.ExcludedFiles(AFolder);
    var Root := IncludeTrailingPathDelimiter(ExpandFileName(AFolder));
    { a folder of the sources below the project's (src\engine): its node under those of the folders above it }
    var FolderNodes := autofree TDictionary<string, TTreeNode>.Create;
    { they are under Code, beside Documents }
    var CodeNode: TTreeNode := nil;
    var NodeOf: TFunc<string, TTreeNode> := nil;
    NodeOf := function(AFileFolder: string): TTreeNode
      begin
        if Length(AFileFolder) < Length(Root) then
          Exit(CodeNode);
        if FolderNodes.TryGetValue(LowerCase(AFileFolder), Result) then
          Exit;
        Result := NodeOf(ExtractFileDir(AFileFolder)).AddChild(ExtractFileName(AFileFolder));
        Result.IconName := 'folder';
        FolderNodes.Add(LowerCase(AFileFolder), Result);
      end;
    var Units, Forms, Others: TArray<string>;
    for var FileName in ProjectArea.SourceFiles(AFolder) do
    begin
      if (MainName <> '') and SameText(ExtractFileName(FileName), ExtractFileName(MainName)) then
        Continue;
      var Extension := LowerCase(ExtractFileExt(FileName));
      if Extension = '.pas' then
        Units := Units + [FileName]
      else if Extension = '.form' then
        Forms := Forms + [FileName]
      { .lumiproj is the project itself (Delphi's .dproj is not listed either) }
      else if (Extension = '.inc') or (Extension = '.css') or (Extension = '.iss') then
        Others := Others + [FileName];
    end;
    var Add := function(AParent: TTreeNode; const AFileName: string): TTreeNode
      begin
        Result := AParent.AddChild(ExtractFileName(AFileName));
        Result.Hint := AFileName;
        Result.IconName := ProjectFileIcon(AFileName);
      end;
    if Length(Units) + Length(Forms) + Length(Others) > 0 then
    begin
      CodeNode := ANode.AddChild(SRes(@SProjectCodeNode));
      CodeNode.IconName := 'project-code';
      CodeNode.Tag := ProjectNodeCode;
    end;
    { the folders first, in their order }
    for var FileName in Units + Forms + Others do
      NodeOf(ExtractFileDir(FileName));
    var Paired: TArray<string> := nil;
    for var FileName in Units do
    begin
      var UnitNode := Add(NodeOf(ExtractFileDir(FileName)), FileName);
      var FormFile := ChangeFileExt(FileName, '.form');
      if FileExists(FormFile) then
      begin
        { a form's unit: the form's icon (Delphi's), its .form under it }
        UnitNode.IconName := 'project-form';
        Add(UnitNode, FormFile);
        Paired := Paired + [FormFile];
        UnitNode.Expanded := False;
      end;
    end;
    for var FileName in Forms do
      if not IsListed(FileName, Paired) then
        Add(NodeOf(ExtractFileDir(FileName)), FileName);
    for var FileName in Others do
      Add(NodeOf(ExtractFileDir(FileName)), FileName);
    NodeOf := nil;
    for var FolderNode in FolderNodes.Values do
      FolderNode.Expanded := True;
    if Assigned(CodeNode) then
      CodeNode.Expanded := True;

    { files the project lists, under a node of their own and their folders }
    var AddListed := procedure(const ATitle: string; const AFiles: TArray<string>)
      begin
        if Length(AFiles) = 0 then
          Exit;
        var DocNode := ANode.AddChild(ATitle);
        DocNode.IconName := 'project-documents';
        DocNode.Tag := ProjectNodeDocFolder + Length(DocFolders);
        DocFolders := DocFolders + [ExcludeTrailingPathDelimiter(AFolder)];
        for var Document in AFiles do
        begin
          if IsListed(ExpandFileName(Document), Excluded) then
            Continue;
          var Parent := DocNode;
          var Relative := Document;
          if SameText(Copy(Document, 1, Length(Root)), Root) then
            Relative := Copy(Document, Length(Root) + 1, MaxInt);
          var Parts := Relative.Split(['\']);
          var Path := ExcludeTrailingPathDelimiter(Root);
          for var I := 0 to High(Parts) - 1 do
          begin
            Path := Path + '\' + Parts[I];
            var Found: TTreeNode := nil;
            for var J := 0 to Parent.Children.Count - 1 do
              if (Parent.Children[J].Tag >= ProjectNodeDocFolder) and SameText(Parent.Children[J].Text, Parts[I]) then
                Found := Parent.Children[J];
            if Found = nil then
            begin
              Found := Parent.AddChild(Parts[I]);
              Found.IconName := 'folder';
              Found.Tag := ProjectNodeDocFolder + Length(DocFolders);
              DocFolders := DocFolders + [Path];
              Found.Expanded := False;
            end;
            Parent := Found;
          end;
          Add(Parent, Document);
        end;
      end;
    { its tests in JavaScript (LumiTestScripts: .lumiproj "testScripts") }
    AddListed(SRes(@SProjectTestScriptsNode), ProjectTestScripts(AFolder));
    { its documents (LumiDocs: .lumiproj "docs", else its *.md and docs\) }
    AddListed(SRes(@SProjectDocumentsNode), ProjectDocuments(AFolder,
      ProjectArea.ReadProjectSetting(AFolder, 'docs').Split([';'], TStringSplitOptions.ExcludeEmpty)));
  end;

  { Delphi's first two nodes of a project: its build configurations (the active one bold, a double click makes one
    active) and its target platforms (the same) }
  procedure AddProjectSettings(ANode: TTreeNode; const AFolder: string);
  begin
    if not FileExists(ProjectFileFor(AFolder)) then
      Exit;
    var Names := ProjectArea.ConfigurationNames(AFolder);
    var Active := ProjectArea.ActiveConfiguration(AFolder);
    if Active = '' then
      Active := Names[0];

    var Configurations := ANode.AddChild(SRes(@SProjectConfigurationsNode) + ' (' + Active + ')');
    Configurations.Tag := ProjectNodeConfigurations;
    Configurations.IconName := 'project-configurations';
    for var Name in Names do
    begin
      var ConfigurationNode := Configurations.AddChild(Name);
      ConfigurationNode.Tag := ProjectNodeConfiguration;
      ConfigurationNode.IconName := 'project-configuration';
      ConfigurationNode.Bold := SameText(Name, Active);
    end;
    Configurations.Expanded := False;

    var ActiveTarget := ProjectArea.ProjectTarget(AFolder);
    var Platforms := ANode.AddChild(SRes(@SProjectPlatformsNode) + ' (' + TargetCaption(ActiveTarget) + ')');
    Platforms.Tag := ProjectNodePlatforms;
    Platforms.IconName := 'project-platforms';
    for var Target in ProjectArea.ProjectTargets(AFolder) do
    begin
      var PlatformNode := Platforms.AddChild(TargetCaption(Target));
      PlatformNode.Tag := ProjectNodePlatform;
      PlatformNode.IconName := 'project-platform';
      PlatformNode.Bold := Target = ActiveTarget;
    end;
    Platforms.Expanded := False;
  end;

begin
  Tree.RootNodes.Clear;
  DocFolders := nil;
  ProjectTreeSources := ProjectSourcesNow;
  { the branches of $IFDEF the code insight reads }
  Insight.Syntax.IsForLinux := (FFolder <> '') and (ProjectArea.ProjectTarget(FFolder) = btLinux64);
  if ProjectArea.GroupFile = '' then
  begin
    if FFolder = '' then
      Exit;
    var Root := TTreeNode(Tree.RootNodes.Add);
    Root.Text := ProjectNameOf(FFolder);
    Root.Hint := FFolder;
    Root.IconName := ProjectIconOf(FFolder);
    AddProjectSettings(Root, FFolder);
    AddSources(Root, FFolder);
    Root.Expanded := True;
    Exit;
  end;
  { Delphi's: the group, then each project (the active one bold, its files open) }
  var GroupNode := TTreeNode(Tree.RootNodes.Add);
  GroupNode.Text := ChangeFileExt(ExtractFileName(ProjectArea.GroupFile), '');
  GroupNode.Hint := ProjectArea.GroupFile;
  GroupNode.IconName := 'project-group';
  for var Project in ProjectArea.GroupProjects do
  begin
    var ProjectNode := GroupNode.AddChild(ProjectNameOf(Project));
    ProjectNode.Hint := Project;
    ProjectNode.IconName := ProjectIconOf(Project);
    var Active := SameText(ExcludeTrailingPathDelimiter(Project), FFolder);
    ProjectNode.Bold := Active;
    AddProjectSettings(ProjectNode, Project);
    AddSources(ProjectNode, Project);
    ProjectNode.Expanded := Active;
  end;
  GroupNode.Expanded := True;
end;

function TIdeShell.SelectedDocFolder: string;
begin
  Result := '';
  var Node := Tree.SelectedNode;
  if Node = nil then
    Exit;
  if (Node.Tag >= ProjectNodeDocFolder) and (Node.Tag - ProjectNodeDocFolder <= High(DocFolders)) then
    Exit(DocFolders[Node.Tag - ProjectNodeDocFolder]);
  if SameText(ExtractFileExt(Node.Hint), '.md') and FileExists(Node.Hint) then
    Exit(ExtractFileDir(Node.Hint));
end;

function TIdeShell.AnyModified: Boolean;
begin
  for var Index := 0 to Tabs.PageCount - 1 do
    if (Tabs.Pages[Index].ControlCount > 0) and (Tabs.Pages[Index].Controls[0] is TCodeEditor) and
      TCodeEditor(Tabs.Pages[Index].Controls[0]).Modified then
      Exit(True);
  for var Open in FormDesigner.Designs do
    if Open.Modified then
      Exit(True);
  Result := False;
end;

function TIdeShell.CanActivateNode(ANode: TTreeNode): Boolean;
begin
  if ANode = nil then
    Exit(False);
  { the active configuration, and platform, is the bold one }
  if (ANode.Tag = ProjectNodeConfiguration) or (ANode.Tag = ProjectNodePlatform) then
    Exit(not ANode.Bold);
  Result := (ProjectArea.GroupFile <> '') and DirectoryExists(ANode.Hint) and
    not SameText(ExcludeTrailingPathDelimiter(ANode.Hint), ExcludeTrailingPathDelimiter(FFolder));
end;

function TIdeShell.HasTests: Boolean;
begin
  Result := Testing.TestProjectFolder <> '';
  if Result then
    Exit;
  Log(SRes(@STestsNoProject));
  if not Vcl.Base.Forms.Application.Unattended then
    ShowMessageBox(SRes(@STestsNoProject), mkInformation, [mbnOk]);
end;

function TIdeShell.ShownFormFile: string;
begin
  Result := '';
  if Assigned(FormDesigner.ActiveDesign) then
    Result := FormDesigner.ActiveDesign.FileName
  else if Assigned(Tabs.ActivePage) and (Tabs.ActivePage.Hint <> '') then
    Result := ChangeFileExt(Tabs.ActivePage.Hint, '.form');
  if not FileExists(Result) then
    Result := '';
end;

function TIdeShell.CanRemoveNode(ANode: TTreeNode): Boolean;
begin
  if ANode = nil then
    Exit(FFolder <> '');
  Result := DirectoryExists(ANode.Hint) or ProjectArea.CanRemoveFile(ANode.Hint);
end;

function TIdeShell.SelectedProjectFolder: string;
begin
  Result := '';
  var Node := Tree.SelectedNode;
  if Assigned(Node) and DirectoryExists(Node.Hint) then
    Result := Node.Hint;
end;

{ the first visible split inside a dock that moves up and down (between two stacked panels) }
function FindDockSplitter(AParent: Vcl.Base.Controls.TControl): TDockSplitter;
begin
  Result := nil;
  for var Index := 0 to AParent.ChildCount - 1 do
  begin
    var Child := AParent.Children[Index];
    if (Child is TDockSplitter) and Child.Visible and (TDockSplitter(Child).Orientation = doVertical) then
      Exit(TDockSplitter(Child));
    Result := FindDockSplitter(Child);
    if Assigned(Result) then
      Exit;
  end;
end;

destructor TIdeShell.Destroy;
begin
  { while the IDE's services are all there }
  ReleaseExpertsOf;
  SetOutsideGuard(nil);
  SetCommandRunObserver(nil);
  SetCommandContext(nil);
  StatusTimer.Enabled := False;
  Runner.ResetProgram;
  FreeAndNil(Runner.Running);
  Inspector.Component := nil;
  FormDesigner.LastDesign := nil;
  for var Open in FormDesigner.Designs do
    Open.Free;
  FormDesigner.Designs := nil;
  Debugging.Free;
  Testing.Free;
  NewProjects.Free;
  FreeAndNil(LanguageEditor);
  ManualArea.Free;
  Git.Free;
  FileSync.Free;
  Assistant.Free;
  Desktops.Free;
  MessageArea.Free;
  HelpArea.Free;
  Refactoring.Free;
  CodeInsight.Free;
  Diagnostics.Free;
  Settings.Free;
  ProjectArea.Free;
  Runner.Free;
  FormDesigner.Free;
  StartPage.Free;
  FreeAndNil(StatusLine);
  ServiceRoutes.Free;
  FreeAndNil(ModelViewer);
  MacroLibrary.Free;
  PackageEditor.Free;
  ComponentWizards.Free;
  MinimapPreview.Free;
  ModuleApi.Free;
  ProjectApi.Free;
  DebugApi.Free;
  AgentApi.Free;
  AreaApi.Free;
  UiApi.Free;
  InsightApi.Free;
  ExtensionApi.Free;
  DesignApi.Free;
  ThemeEditor.Free;
  inherited Destroy;
end;

{ the editor's language for a file (its highlighter, by the extension) - defined further down }

{ the same code but for line ends and the trailing blank lines (an editor's text against a file's) }
function SameCode(const A, B: string): Boolean;
begin
  Result := A.Replace(#13#10, #10).TrimRight = B.Replace(#13#10, #10).TrimRight;
end;

procedure TIdeShell.ApplySize(AWidthHow: Integer; AWidth: Single; AHeightHow: Integer; AHeight: Single);
begin
  var Design := FormDesigner.ActiveDesign;
  if Design = nil then
    Exit;
  case AWidthHow of
    1: Design.Designer.SizeSelection(dsWidthSmallest);
    2: Design.Designer.SizeSelection(dsWidthLargest);
    3: Design.Designer.SizeSelectionTo(AWidth, 0);
  end;
  case AHeightHow of
    1: Design.Designer.SizeSelection(dsHeightSmallest);
    2: Design.Designer.SizeSelection(dsHeightLargest);
    3: Design.Designer.SizeSelectionTo(0, AHeight);
  end;
end;

function TIdeShell.TabStops(AParent: Vcl.Base.Controls.TControl): TArray<Vcl.Base.Controls.TControl>;
begin
  Result := nil;
  for var Index := 0 to AParent.ChildCount - 1 do
    if AParent.Children[Index].TabStop then
      Result := Result + [AParent.Children[Index]];
  for var Outer := 1 to High(Result) do
    for var Inner := Outer downto 1 do
    begin
      if Result[Inner - 1].TabOrder <= Result[Inner].TabOrder then
        Break;
      var Swap := Result[Inner - 1];
      Result[Inner - 1] := Result[Inner];
      Result[Inner] := Swap;
    end;
end;

function TIdeShell.FindErrorAt(const AAddress: string): Boolean;
begin
  Result := False;
  var Address := Trim(AAddress).Replace('$', '').Replace('0x', '');
  { the program on disk: built before the IDE was started again too }
  var Output := ProjectArea.ProjectOutput;
  if (Address = '') or not FileExists(Output) then
    Exit;
  var Answer := '';
  RunToEnd(ExtractFilePath(ParamStr(0)) + 'lumidbg.exe', ['where', Output, '=' + Address], Answer);
  for var Line in Answer.Split([#10]) do
  begin
    var Event := ParseJsonObject(Trim(Line));
    if Event = nil then
      Continue;
    try
      if Event.Contains('file') then
      begin
        var FileName := ExpandFileName(ExtractFilePath(Output) + Event.S['file']);
        if not FileExists(FileName) and (FFolder <> '') then
          FileName := TPath.Combine(FFolder, ExtractFileName(Event.S['file']));
        var Place := Default(TCodePlace);
        Place.FileName := FileName;
        Place.Line := Event.I['line'];
        Place.Column := 1;
        Result := FileExists(FileName);
        if Result then
          GoToPlace(Place);
      end;
    finally
      Event.Free;
    end;
  end;
end;

function TIdeShell.MarkdownLinkFile(const AHref, AKind, AFromFile: string): string;
begin
  Result := '';
  var Target := AHref;
  if Pos('#', Target) > 0 then
    Target := Copy(Target, 1, Pos('#', Target) - 1);
  if (AKind = 'external') or (Target = '') or (Pos('://', Target) > 0) then
    Exit;
  Target := Target.Replace('/', PathDelim);
  if (AKind = 'wiki') and (ExtractFileExt(Target) = '') then
    Target := Target + '.md';
  Result := ExpandFileName(TPath.Combine(ExtractFilePath(AFromFile), Target));
end;

procedure TIdeShell.MarkdownLinkClick(ASender: TObject; const AHref, AKind: string; ACtrl: Boolean);
begin
  { the document: the preview's page's file }
  var FromFile := '';
  if (ASender is Vcl.Base.Controls.TControl) and Assigned(Vcl.Base.Controls.TControl(ASender).Parent) then
    FromFile := Vcl.Base.Controls.TControl(ASender).Parent.Hint;
  var Target := MarkdownLinkFile(AHref, AKind, FromFile);
  if Target = '' then
  begin
    if Pos('://', AHref) > 0 then
      Win32.UI.Shell.ShellExecuteW(0, 'open', PWideChar(UnicodeString(AHref)), nil, nil, SW_SHOWNORMAL);
  end
  else if FileExists(Target) then
    OpenFile(Target)
  else
    Log(Format(SRes(@SFileAtCursorNotFound), [Target]));
end;

procedure TIdeShell.MarkdownLinkHover(ASender: TObject; const AHref, AKind: string; const AScreenPos: TPoint);
begin
  MarkdownHoverLink := AHref;
  MarkdownHoverKind := AKind;
  MarkdownHoverAt := AScreenPos;
end;

function TIdeShell.MarkdownMenuLink: string;
begin
  var Cursor := Mouse.CursorPos;
  var Near := (Abs(Cursor.X - MarkdownHoverAt.X) <= 48) and (Abs(Cursor.Y - MarkdownHoverAt.Y) <= 24);
  Result := if Near then MarkdownHoverLink else '';
end;

procedure TIdeShell.MarkdownContextMenu(Sender: TObject);
begin
  var Link := MarkdownMenuLink;
  var Kind := MarkdownHoverKind;
  var Page := if (Sender is Vcl.Base.Controls.TControl) then Vcl.Base.Controls.TControl(Sender).Parent else nil;

  FreeAndNil(MarkdownPopup);
  MarkdownPopup := TPopupMenu.Create(Self);
  MarkdownPopup.AddItem(SRes(@SMarkdownOpenLink), procedure(ASender: TObject)
    begin
      MarkdownLinkClick(Sender, Link, Kind, False);
    end).Enabled := Link <> '';
  MarkdownPopup.AddItem(SRes(@SMarkdownCopyLink), procedure(ASender: TObject)
    begin
      Vcl.Clipbrd.Clipboard.AsText := Link;
    end).Enabled := Link <> '';
  MarkdownPopup.AddSeparator;
  MarkdownPopup.AddItem(SRes(@SMarkdownShowCode), procedure(ASender: TObject)
    begin
      { the Source tab: the file's editor, focused }
      if Page is TPageTabSheet then
      begin
        ShowMarkdownPreview(TPageTabSheet(Page), False);
        UpdateStatus(nil);
      end;
    end);

  var At := Mouse.CursorPos;
  MarkdownPopup.Popup(At.X, At.Y);
end;

function TIdeShell.ModalDialog(const ACaption: string; ASize: TDialogSize): Vcl.WinForms.TWinForm;
const
  Widths: array[TDialogSize] of Integer = (400, 560, 720, 1100);
  Heights: array[TDialogSize] of Integer = (200, 420, 580, 720);
begin
  Result := Vcl.WinForms.TWinForm.CreateNew(Self);
  { a menu item's '...' is not the dialog's title }
  Result.Caption := ACaption.TrimRight(['.']).Trim;
  Result.BorderStyle := if ASize = dsView then bsSizeable else bsDialog;
  Result.Position := poOwnerFormCenter;
  Result.SetBounds(0, 0, Widths[ASize], Heights[ASize]);
  Result.Tag := Ord(ASize);
end;

procedure TIdeShell.ArrangeListBeside(ADialog: Vcl.WinForms.TWinForm; AList: TControl; const AButtons: array of TControl);
begin
  var ListWidth := (ADialog.ClientWidth - 32) * 2 div 5;
  var Bottom := ADialog.ClientHeight - 44 - 16;
  var Keep: TArray<TControl> := [AList];
  { two in a row at most: more would cut their captions }
  var Rows := (Length(AButtons) + 1) div 2;
  var ButtonWidth := if Length(AButtons) > 1 then (ListWidth - 8) div 2 else ListWidth;
  for var Index := 0 to High(AButtons) do
  begin
    AButtons[Index].SetBounds(16 + Index mod 2 * (ButtonWidth + 8), Bottom - 36 * (Rows - Index div 2) + 8, ButtonWidth, 28);
    Keep := Keep + [AButtons[Index]];
  end;
  AList.SetBounds(16, 16, ListWidth, Bottom - 16 - 36 * Rows);
  ArrangeRows(ADialog, 16 + ListWidth + 16, 16, ADialog.ClientWidth - 32 - ListWidth - 16, 0, Keep);
end;

procedure TIdeShell.ArrangeDialog(ADialog: Vcl.WinForms.TWinForm; const AKeep: array of TControl);
begin
  var Small := ADialog.Tag = Ord(dsSmall);
  var Bottom := ArrangeRows(ADialog, 16, 16, ADialog.ClientWidth - 32,
    if Small then 0 else ADialog.ClientHeight - 44 - 16, AKeep);
  if Small then
    ADialog.ClientHeight := Bottom + 16 + 44;
end;

procedure TIdeShell.CheckUpdates(AAutomatic: Boolean);
begin
  var Status := 0;
  var Body := '';
  TAsync.Run(
    procedure
    begin
      { (GitHub's API answers no request without a User-Agent) }
      var Response := THttpRequest.New('GET', IdeReleasesUrl).UserAgent('lumiStudio/' + IdeVersion).Send;
      Status := Response.StatusCode;
      Body := Response.Body;
    end,
    procedure
    begin
      { the start's own check and Help > Check for Updates answered together: one dialog }
      if OfferingUpdate then
        Exit;
      OfferingUpdate := True;
      try
        OfferUpdate(Status, Body, AAutomatic);
      finally
        OfferingUpdate := False;
      end;
    end,
    procedure(E: Exception)
    begin
      if not AAutomatic then
        Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SUpdateFailed), [E.Message]));
    end);
end;

procedure TIdeShell.CheckUpdatesAtStart;
begin
  if not Options.AutoCheckUpdates or Vcl.Base.Forms.Application.Unattended then
    Exit;
  var Last: TDateTime;
  if (Options.LastUpdateCheck <> '') and TryStrToDateTime(Options.LastUpdateCheck, Last,
    TFormatSettings.Invariant) and (Now - Last < 1) then
    Exit;
  CheckUpdates(True);
end;

procedure TIdeShell.OfferUpdate(AStatus: Integer; const ABody: string; AAutomatic: Boolean);
begin
  try
    { GitHub answered (whatever it said): the next automatic check waits a day }
    if AStatus > 0 then
    begin
      Options.LastUpdateCheck := FormatDateTime('yyyy-mm-dd hh:nn:ss', Now);
      Settings.SaveOptions;
    end;
    if (AStatus < 200) or (AStatus >= 300) then
    begin
      if not AAutomatic then
        Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SUpdateFailed), ['HTTP ' + IntToStr(AStatus)]));
      Exit;
    end;
    var Release := ParseJsonObject(ABody);
    if Release = nil then
    begin
      if not AAutomatic then
        Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SUpdateFailed), ['JSON']));
      Exit;
    end;
    try
      var Tag := Release.S['tag_name'];
      var AssetName, AssetUrl: string;
      if VersionNewer(Tag, IdeVersion) and PickUpdateAsset(Release, AssetName, AssetUrl) then
      begin
        { asked first, with the release's notes: then into %TEMP%\lumi-update on a thread of its own; an installer runs
          (asked again), a zip's folder opens }
        var Asked := UpdateDialog(Tag, Release.S['body'], AssetName, Release.S['html_url']);
        try
          if Asked.ShowModal <> mrOk then
            Exit;
        finally
          Asked.Free;
        end;
        { the release's own hash of the file (GitHub lists "sha256:<hex>" with each asset) }
        var Digest := '';
        for var Index := 0 to Release.A['assets'].Count - 1 do
          if Release.A['assets'].O[Index].S['browser_download_url'] = AssetUrl then
            Digest := Release.A['assets'].O[Index].S['digest'];
        var Folder := TPath.Combine(TPath.GetTempPath, 'lumi-update');
        ForceDirectories(Folder);
        var Target := TPath.Combine(Folder, ExtractFileName(AssetName));
        var Address := AssetUrl;
        var Code := 0;
        Log(Format(SRes(@SUpdateDownloading), [AssetName]));
        TAsync.Run(
          procedure
          begin
            var Stream := TFileStream.Create(Target, fmCreate);
            try
              Code := THttpRequest.New('GET', Address).UserAgent('lumiStudio/' + IdeVersion).SendTo(Stream).StatusCode;
            finally
              Stream.Free;
            end;
          end,
          procedure
          begin
            FinishUpdate(Target, AssetName, Digest, Code);
          end,
          procedure(E: Exception)
          begin
            SysUtils.DeleteFile(Target);
            Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SUpdateFailed), [E.Message]));
          end);
      end
      else if VersionNewer(Tag, IdeVersion) then
      begin
        { no download for this computer: the notes, OK the release's page }
        var Shown := UpdateDialog(Tag, Release.S['body'], '', Release.S['html_url']);
        try
          if (Shown.ShowModal = mrOk) and (Release.S['html_url'] <> '') then
            Win32.UI.Shell.ShellExecuteW(0, 'open', PWideChar(UnicodeString(Release.S['html_url'])), nil, nil, SW_SHOWNORMAL);
        finally
          Shown.Free;
        end;
      end
      else if not AAutomatic then
        Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SUpdateLatest), [IdeVersion]));
    finally
      Release.Free;
    end;
  except
    on E: Exception do
      if not AAutomatic then
        Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SUpdateFailed), [E.Message]));
  end;
end;

procedure TIdeShell.FinishUpdate(const ATarget, AAssetName, ADigest: string; AStatus: Integer);
begin
  if (AStatus < 200) or (AStatus >= 300) then
  begin
    SysUtils.DeleteFile(ATarget);
    Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SUpdateFailed), ['HTTP ' + IntToStr(AStatus)]));
    Exit;
  end;
  { what came down is what the release lists: a file that differs is never run }
  if ADigest.StartsWith('sha256:', True) and not SameText(Copy(ADigest, 8, MaxInt),
    THashSHA2.GetHashStringFromFile(ATarget, THashSHA2.TSHA2Version.SHA256)) then
  begin
    SysUtils.DeleteFile(ATarget);
    Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SUpdateHashMismatch), [AAssetName]));
    Exit;
  end;
  if LowerCase(ExtractFileExt(ATarget)) = '.exe' then
  begin
    { installed without a window or a question (very silent): the installer closes this IDE itself (lumi.iss,
      PrepareToInstall: unsaved files are asked about, and nothing is installed while it stays open) and starts it
      again when it is done: /RESTARTAPPLICATIONS tells it that an IDE asked. It installs where
      this copy is installed (the folder above bin, where the uninstaller is): not the default folder, not another
      place; a copy run from a build folder has no uninstaller there and the installer takes its own choice }
    var Arguments := '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /CLOSEAPPLICATIONS /RESTARTAPPLICATIONS';
    var Installed := ExcludeTrailingPathDelimiter(ExtractFilePath(ExcludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0)))));
    if FileExists(IncludeTrailingPathDelimiter(Installed) + 'unins000.exe') then
      Arguments := Arguments + ' "/DIR=' + Installed + '"';
    ShellExecuteW(0, 'open', PWideChar(UnicodeString(ATarget)), PWideChar(UnicodeString(Arguments)), nil, SW_SHOWNORMAL);
  end
  else
  begin
    Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SUpdateDownloaded), [AAssetName]));
    ShellExecuteW(0, 'open', 'explorer.exe', PWideChar(UnicodeString('/select,"' + ATarget + '"')), nil, SW_SHOWNORMAL);
  end;
end;

function TIdeShell.UpdateDialog(const ATag, ANotes, AAsset, APageUrl: string): Vcl.WinForms.TWinForm;
const
  Side = 24;
begin
  { the head (the program's icon, "a new version", the version now -> the new), the release's notes in a box, the link to
    all of them on GitHub, one big button, and "later" under it }
  Result := ModalDialog(PlainCaption(SRes(@SCmdHelpCheckUpdates)), dsSmall);
  Result.SetBounds(0, 0, 416, 640);
  Result.Tag := Ord(dsView);
  var Width := Result.ClientWidth;
  var Banner := TIdeUpdateBanner.Create(Result);
  Banner.Parent := Result;
  Banner.SetBounds(0, 0, Width, 188);
  Banner.Title := SRes(@SUpdateTitle);
  Banner.OldVersion := 'v' + IdeVersion;
  Banner.NewVersion := if ATag.StartsWith('v', True) then ATag else 'v' + ATag;
  var Heading := TLabel.Create(Result);
  Heading.Parent := Result;
  Heading.Caption := SRes(@SUpdateNotes);
  Heading.StyleClass := 'update-heading';
  Heading.SetBounds(Side, 204, Width - 2 * Side, 20);
  var Notes := TMarkdownViewer.Create(Result);
  Notes.Parent := Result;
  Notes.Name := 'UpdateNotes';
  Notes.SetBounds(Side, 228, Width - 2 * Side, 232);
  Notes.Markdown := ANotes;
  Notes.OnLinkClick := MarkdownLinkClick;
  var Full := TLabel.Create(Result);
  Full.Parent := Result;
  Full.Name := 'UpdateFullNotes';
  Full.StyleClass := 'update-link';
  Full.Cursor := crHandPoint;
  Full.Caption := SRes(@SUpdateFullNotes);
  Full.Hint := APageUrl;
  Full.SetBounds(Side, 468, Width - 2 * Side, 20);
  Full.OnClick := UpdatePageClick;
  Full.Visible := APageUrl <> '';
  var Now_ := TButton.Create(Result);
  Now_.Parent := Result;
  Now_.Name := 'UpdateNow';
  Now_.StyleClass := 'update-now';
  Now_.Caption := if AAsset <> '' then SRes(@SUpdateNow) else SRes(@SUpdateOpenPage);
  Now_.ModalResult := mrOk;
  Now_.Default := True;
  Now_.SetBounds(Side, 504, Width - 2 * Side, 52);
  var Later := TButton.Create(Result);
  Later.Parent := Result;
  Later.Name := 'UpdateLater';
  Later.StyleClass := 'update-later';
  Later.Caption := SRes(@SUpdateLater);
  Later.ModalResult := mrCancel;
  Later.Cancel := True;
  Later.SetBounds((Width - 120) div 2, 568, 120, 28);
  Result.ClientHeight := 608;
end;

procedure TIdeShell.UpdatePageClick(ASender: TObject);
begin
  var Address := TControl(ASender).Hint;
  if Address <> '' then
    Win32.UI.Shell.ShellExecuteW(0, 'open', PWideChar(UnicodeString(Address)), nil, nil, SW_SHOWNORMAL);
end;

{ OK and Cancel at the bottom right (Delphi's dialogs) }
function TIdeShell.DialogBar(ADialog: Vcl.WinForms.TWinForm): TPanel;
begin
  Result := TPanel.Create(ADialog);
  Result.Parent := ADialog;
  Result.Align := alBottom;
  Result.Height := 44;
  { a line between the dialog and its buttons }
  var Line := TBevel.Create(ADialog);
  Line.Parent := Result;
  Line.Shape := bkTopLine;
  Line.Align := alTop;
  Line.Height := 2;
end;

procedure TIdeShell.DialogButtons(ADialog: Vcl.WinForms.TWinForm);
begin
  var Bar := DialogBar(ADialog);
  var Cancel := TButton.Create(ADialog);
  Cancel.Parent := Bar;
  Cancel.Caption := SRes(@SDialogCancel);
  Cancel.ModalResult := mrCancel;
  Cancel.Cancel := True;
  Cancel.SetBounds(ADialog.ClientWidth - 96, 8, 84, 28);
  Cancel.Anchors := [akTop, akRight];
  var Ok := TButton.Create(ADialog);
  Ok.Parent := Bar;
  Ok.Caption := SRes(@SDialogOk);
  Ok.ModalResult := mrOk;
  Ok.Default := True;
  Ok.SetBounds(ADialog.ClientWidth - 188, 8, 84, 28);
  Ok.Anchors := [akTop, akRight];
end;

type
  TClickHolder = class(TComponent)
  public
    Action: TProc;
    procedure Click(Sender: TObject);
  end;

procedure TClickHolder.Click(Sender: TObject);
begin
  Action();
end;

function TabOrderMoveHandler(const AMove: TProc<Integer>; ADelta: Integer): TNotifyEvent;
begin
  var Holder := TClickHolder.Create(Application);
  Holder.Action := procedure begin AMove(ADelta); end;
  Result := Holder.Click;
end;

function RadioGroupOf(ADialog: Vcl.WinForms.TWinForm; const ACaption: string; const AItems: array of string;
  ALeft, AWidth: Integer): TRadioGroup;
begin
  Result := TRadioGroup.Create(ADialog);
  Result.Parent := ADialog;
  Result.Caption := ACaption;
  for var Item in AItems do
    Result.Items.Add(Item);
  Result.ItemIndex := 0;
  Result.SetBounds(ALeft, 12, AWidth, 190);
end;

type
  { a label's style (NamesWidth measures a name in the font it is drawn with) }
  TStyledLabel = class(TCustomLabel);

function NamesWidth(AArea: TWinControl): Integer;
begin
  Result := 80;
  for var Index := 0 to AArea.ControlCount - 2 do
  begin
    var Item := AArea.Controls[Index];
    var Next := AArea.Controls[Index + 1];
    if not (Item is TCustomLabel) or not Item.Visible or
      not ((Next is TCustomEdit) or (Next is TCustomComboBox)) or (Next is TCustomMemo) then
      Continue;
    var Name := TCustomLabel(Item);
    Name.WordWrap := False;
    var Measure := TD2DCanvas.Create;
    try
      Measure.PPI := 96;
      { the font it is drawn with: the style sheet's when it says one (TLabel's paint), else its Font }
      var Style := TStyledLabel(Name).ResolvedStyle(ssNormal);
      Measure.SetFont(PickStr(Style.FontName, Name.Font.Name), PickInt(Style.FontSize, Name.Font.Size),
        fsBold in Name.Font.Style, fsItalic in Name.Font.Style);
      { the text as drawn: the accelerator's '&' gone, its '(T)' kept (PlainCaption drops both) }
      var Drawn: string := Name.Caption;
      Result := Max(Result, Measure.TextWidth(Drawn.Replace('&&', #1).Replace('&', '').Replace(#1, '&')) + 24);
    finally
      Measure.Free;
    end;
  end;
end;

function ArrangeRows(AArea: TWinControl; ALeft, ATop, AWide, ABottom: Integer; const AKeep: array of TControl;
  ANameWidth: Integer = 0): Integer;
const
  { Delphi's boxes (an edit 23, a combo box 26 at 96 dpi): not the platform's touch-sized 32 }
  RowHeight = 24;
  RowStep = 34;
  CheckStep = 28;
  NumberWidth = 120;
begin
  var Items: TArray<TControl> := nil;
  for var Index := 0 to AArea.ControlCount - 1 do
  begin
    var Item := AArea.Controls[Index];
    var Kept := (Item.Align <> alNone) or not Item.Visible;
    for var Keep in AKeep do
      if Keep = Item then
        Kept := True;
    if not Kept then
      Items := Items + [Item];
  end;

  var IsField := function(AControl: TControl): Boolean
    begin
      Result := ((AControl is TCustomEdit) or (AControl is TCustomComboBox)) and not (AControl is TCustomMemo);
    end;
  var IsName := function(AIndex: Integer): Boolean
    begin
      Result := (Items[AIndex] is TCustomLabel) and (AIndex < High(Items)) and IsField(Items[AIndex + 1]);
    end;

  { the names' column: as wide as the widest name (half the area at most) }
  var LabelWidth := if ANameWidth > 0 then ANameWidth else NamesWidth(AArea);
  LabelWidth := Min(LabelWidth, AWide div 2);
  var FieldLeft := ALeft + LabelWidth;
  var FieldWidth := AWide - LabelWidth;

  { the buttons in a run: all as wide as the widest caption }
  var ButtonWidth := 84;
  for var Item in Items do
    if Item is TButton then
      ButtonWidth := Max(ButtonWidth, TButton(Item).PreferredWidth);

  var Top := ATop;
  var Bottom := ATop;
  var Grown: TControl := nil;
  var GrownAt := 0;
  var Index := 0;
  while Index <= High(Items) do
  begin
    var Item := Items[Index];
    if not (Item is TCustomLabel) and not (Item is TCustomCheckBox) and not (Item is TButton) and not (Item is TRadioGroup) and
      not IsField(Item) and not (Item is TDivider) and not (Item is TOptionColumns) and not (Item is TToolBar) then
    begin
      Grown := Item;
      GrownAt := Index;
    end;
    { a section's title (Delphi's options pages: the title, a line after it to the right): the divider writes its
      caption 8 pixels in, so it starts 8 before the rows }
    if Item is TToolBar then
    begin
      Item.SetBounds(ALeft, Top, AWide, 30);
      Inc(Top, 34);
      Inc(Index);
      Continue;
    end;
    if Item is TDivider then
    begin
      if Top > ATop then
        Inc(Top, 8);
      Item.SetBounds(ALeft - 8, Top, AWide + 8, 28);
      Inc(Top, 34);
      Inc(Index);
      Continue;
    end;
    if IsName(Index) then
    begin
      var Field := Items[Index + 1];
      Item.SetBounds(ALeft, Top + 2, LabelWidth - 8, 20);
      var Wide := if Field is TSpinEdit then Min(NumberWidth, FieldWidth) else FieldWidth;
      Field.SetBounds(FieldLeft, Top, Wide, RowHeight);
      Inc(Top, RowStep);
      Inc(Index, 2);
      Continue;
    end;
    if IsField(Item) then
    begin
      { a box without a name: under the row before's box, or (after a check box, alone) from the left }
      var UnderRow := (Index > 0) and IsField(Items[Index - 1]);
      var Left := if UnderRow then FieldLeft else ALeft;
      var Wide := if UnderRow then FieldWidth else AWide;
      if Item is TSpinEdit then
        Wide := Min(NumberWidth, Wide);
      Item.SetBounds(Left, Top, Wide, RowHeight);
      Inc(Top, RowStep);
    end
    else if Item is TCustomLabel then
    begin
      { a name over a box of several lines, or a text of its own: as wide as the area }
      var Text := TCustomLabel(Item);
      var Over := (Index < High(Items)) and not (Items[Index + 1] is TCustomLabel) and not (Items[Index + 1] is TCustomCheckBox)
        and not (Items[Index + 1] is TButton) and not (Items[Index + 1] is TRadioGroup);
      if Over then
      begin
        Text.SetBounds(ALeft, Top, AWide, 20);
        Inc(Top, 24);
      end
      else
      begin
        Text.WordWrap := True;
        Text.SetBounds(ALeft, Top, AWide, Max(Text.Height, 20));
        Inc(Top, Max(Text.Height, 20) + 12);
      end;
    end
    else if Item is TCustomCheckBox then
    begin
      Item.SetBounds(ALeft, Top, AWide, 24);
      Inc(Top, CheckStep);
      if (Index < High(Items)) and not (Items[Index + 1] is TCustomCheckBox) then
        Inc(Top, RowStep - CheckStep);
    end
    else if Item is TRadioGroup then
    begin
      { its own height (the rows and a margin below as above) }
      Item.SetBounds(ALeft, Top, AWide, TRadioGroup(Item).PreferredHeight);
      Inc(Top, Item.Height + 12);
    end
    else if Item is TButton then
    begin
      { a run of buttons in a row }
      var Left := ALeft;
      while (Index <= High(Items)) and (Items[Index] is TButton) do
      begin
        Items[Index].SetBounds(Left, Top, ButtonWidth, RowHeight);
        Inc(Left, ButtonWidth + 8);
        Inc(Index);
      end;
      Inc(Top, RowStep);
      Continue;
    end
    else
    begin
      { a box of several lines: as wide as the area, as high as it was }
      Item.SetBounds(ALeft, Top, AWide, Item.Height);
      Inc(Top, Item.Height + 12);
    end;
    Inc(Index);
  end;
  for var Placed in Items do
    Bottom := Max(Bottom, Placed.Top + Placed.Height);

  { the last box of several lines down to ABottom, what is under it with it }
  if Assigned(Grown) and (ABottom > Bottom) then
  begin
    var Extra := ABottom - Bottom;
    Grown.Height := Grown.Height + Extra;
    for var After := GrownAt + 1 to High(Items) do
      Items[After].Top := Items[After].Top + Extra;
    Inc(Bottom, Extra);
  end;
  Result := Bottom;
end;

constructor TOptionColumns.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  Caption := '';
end;

function TOptionColumns.Add(const ACaption: string; AChecked: Boolean): TCheckBox;
begin
  Result := TCheckBox.Create(Owner);
  Result.Parent := Self;
  Result.Caption := ACaption;
  Result.Checked := AChecked;
  Arrange;
end;

procedure TOptionColumns.Resize;
begin
  inherited;
  Arrange;
end;

procedure TOptionColumns.Arrange;
const
  CheckStep = 28;
begin
  var Rows := (ControlCount + 1) div 2;
  var Half := ClientWidth div 2;
  for var I := 0 to ControlCount - 1 do
    Controls[I].SetBounds((I div Rows) * Half, (I mod Rows) * CheckStep, Half - 8, 24);
  var Wanted := Max(Rows * CheckStep - 4, 0);
  if Height <> Wanted then
    Height := Wanted;
end;

function SideBody(ADialog: Vcl.WinForms.TWinForm; ATreeWidth: Integer; out ATree: TTreeView): TPanel;
begin
  var Body := TPanel.Create(ADialog);
  Body.Parent := ADialog;
  Body.Align := alClient;
  ATree := TTreeView.Create(ADialog);
  ATree.ToggleOnNodeClick := False;
  ATree.Parent := Body;
  ATree.Align := alLeft;
  ATree.Width := ATreeWidth;
  var Line := TBevel.Create(ADialog);
  Line.Parent := Body;
  Line.Shape := bkRightLine;
  Line.Align := alLeft;
  Line.Width := 2;
  Line.Left := ATreeWidth;
  Result := TPanel.Create(ADialog);
  Result.Parent := Body;
  Result.Align := alClient;
end;

procedure TIdeShell.SizeDialog;
begin
  if (FormDesigner.ActiveDesign = nil) or (FormDesigner.ActiveDesign.Designer.SelectionCount = 0) then
    Exit;
  var Dialog := ModalDialog(PlainCaption(SRes(@SCmdEditSize)), dsMedium);
  try
    var Width := RadioGroupOf(Dialog, SRes(@SSizeWidth), [SRes(@SNoChange), SRes(@SShrinkToSmallest),
      SRes(@SGrowToLargest), SRes(@SSizeValue)], 12, 210);
    var Height := RadioGroupOf(Dialog, SRes(@SSizeHeight), [SRes(@SNoChange), SRes(@SShrinkToSmallest),
      SRes(@SGrowToLargest), SRes(@SSizeValue)], 232, 210);
    var WidthValue := TSpinEdit.Create(Dialog);
    WidthValue.Parent := Dialog;
    WidthValue.Min := 1;
    WidthValue.Max := 10000;
    WidthValue.Value := FormDesigner.ActiveDesign.Designer.Selected.Width;
    var HeightValue := TSpinEdit.Create(Dialog);
    HeightValue.Parent := Dialog;
    HeightValue.Min := 1;
    HeightValue.Max := 10000;
    HeightValue.Value := FormDesigner.ActiveDesign.Designer.Selected.Height;
    DialogButtons(Dialog);
    { Delphi's: the width's choices and the height's side by side }
    var Column := (Dialog.ClientWidth - 48) div 2;
    var Bottom := ArrangeRows(Dialog, 16, 16, Column, 0, [Height, HeightValue]);
    Bottom := Max(Bottom, ArrangeRows(Dialog, 32 + Column, 16, Column, 0, [Width, WidthValue]));
    Dialog.ClientHeight := Bottom + 16 + 44;
    if Dialog.ShowModal = mrOk then
      ApplySize(Width.ItemIndex, WidthValue.Value, Height.ItemIndex, HeightValue.Value);
  finally
    Dialog.Free;
  end;
end;

procedure TIdeShell.ScaleDialog;
begin
  if FormDesigner.ActiveDesign = nil then
    Exit;
  var Dialog := ModalDialog(PlainCaption(SRes(@SCmdEditScale)), dsSmall);
  try
    var PercentName := TLabel.Create(Dialog);
    PercentName.Parent := Dialog;
    PercentName.Caption := SRes(@SScalePercent);
    var Percent := TSpinEdit.Create(Dialog);
    Percent.Parent := Dialog;
    Percent.Min := 10;
    Percent.Max := 1000;
    Percent.Value := 100;
    DialogButtons(Dialog);
    ArrangeDialog(Dialog, []);
    if Dialog.ShowModal = mrOk then
      FormDesigner.ActiveDesign.Designer.ScaleSelection(Round(Percent.Value));
  finally
    Dialog.Free;
  end;
end;

procedure TIdeShell.AddCommandItems(APopup: TPopupMenu; const ALayout: TArray<string>; const AGate: TFunc<string, Boolean>);
begin
  CheckViewItems;
  var Parent: TMenuItem := nil;
  for var Entry in ALayout do
    if Entry = '-' then
    begin
      if Assigned(Parent) then Parent.AddSeparator else APopup.AddSeparator;
    end
    else if Entry.StartsWith('>') then
      Parent := APopup.AddSubmenu(Copy(Entry, 2, MaxInt))
    else if Entry = '<' then
      Parent := nil
    else
    begin
      var Command := FindCommand(Entry);
      if Command = nil then
        Continue;
      var Item := if Assigned(Parent) then Parent.AddItem(Command.Caption, MenuClickOf(Command.Name), Command.Shortcut,
        IconOfCommand(Command.Name))
        else APopup.AddItem(Command.Caption, MenuClickOf(Command.Name), Command.Shortcut, IconOfCommand(Command.Name));
      Item.Enabled := Command.IsAvailable and (not Assigned(AGate) or AGate(Entry));
      Item.Checked := Command.Checked;
    end;
end;

function TIdeShell.EditorContextGate(AEditor: TCodeEditor): TFunc<string, Boolean>;
begin
  var Selected := Assigned(AEditor) and AEditor.SelectionAvailable;
  var Word := '';
  var Literal := False;
  var InClass := False;
  var OnDeclaration := False;
  var HasFix := False;
  var OnFileName := False;
  var OnComponent := False;
  if Assigned(AEditor) then
  begin
    Word := AEditor.WordAtTextPosition(AEditor.TextPosition);
    var LiteralStart, LiteralStop: Integer;
    Literal := StringLiteralAt(AEditor, LiteralStart, LiteralStop) <> '';
    var Outline := ParseOutline(AEditor.Text);
    try
      InClass := Assigned(ClassAtCaret(AEditor, Outline));
      OnDeclaration := Assigned(XmlDoc.DeclarationAt(Outline, AEditor.TextPosition.Line));
    finally
      Outline.Free;
    end;
    HasFix := Length(Diagnostics.QuickFixes(AEditor)) > 0;
    var Caret := AEditor.TextPosition;
    var LineText := if Caret.Line < AEditor.Lines.Count then AEditor.Lines[Caret.Line] else '';
    OnFileName := TRegEx.IsMatch(LineText, '\{\$(I|INCLUDE)\s', [roIgnoreCase]) or (Word <> '');
    var ComponentName, ComponentClass: string;
    OnComponent := (Word <> '') and FormDesigner.ComponentAt(AEditor, ComponentName, ComponentClass);
  end;
  var OnSymbol := Word <> '';
  Result := function(ACommand: string): Boolean
    begin
      Result := True;
      { a name at the caret (or a selection that names it) }
      if (ACommand = 'editor.findDeclaration') or (ACommand = 'editor.peekDefinition') or
        (ACommand = 'search.findReferences') or (ACommand = 'search.findLocalReferences') or
        (ACommand = 'search.callHierarchy') or (ACommand = 'search.typeHierarchy') or (ACommand = 'search.browseSymbol') or
        (ACommand = 'refactor.rename') or (ACommand = 'refactor.safeDelete') or (ACommand = 'refactor.changeParams') then
        Result := OnSymbol
      else if ACommand = 'editor.showInDesigner' then
        Result := OnComponent
      else if ACommand = 'edit.quickFix' then
        Result := HasFix
      else if ACommand = 'editor.openFileAtCursor' then
        Result := OnFileName
      else if ACommand = 'editor.completeClass' then
        Result := InClass
      else if ACommand = 'edit.xmlDoc' then
        Result := OnDeclaration
      { what the command works on: the selection (a string literal for the constant and the resource string) }
      else if (ACommand = 'refactor.extractMethod') or (ACommand = 'refactor.introduceVariable') or
        (ACommand = 'refactor.introduceField') or (ACommand = 'edit.shrinkSelection') or
        (ACommand = 'refactor.syncEdit') or ACommand.StartsWith('edit.surround.') then
        Result := Selected
      else if ACommand = 'refactor.extractConstant' then
        Result := Selected or Literal
      else if ACommand = 'refactor.extractResourceString' then
        Result := Literal
      else if (ACommand = 'edit.selectNextOccurrence') or (ACommand = 'edit.selectAllOccurrences') or
        (ACommand = 'editor.toggleCase') then
        Result := Selected or OnSymbol;
    end;
end;

function TIdeShell.EditorMenuLayout: TArray<string>;
begin
  Result := nil;
  if Debugging.DebugRunning then
    Result := ['run.toggleBreakpoint', 'run.toCursor', 'run.inspect', 'run.evaluate', 'run.addWatch', '-'];
  { in a test's method: run or debug it }
  if Testing.TestAtCaret(ActiveEditor) <> '' then
    Result := Result + ['run.testAtCursor', 'run.debugTestAtCursor', '-'];
  Result := Result + ['edit.quickFix', '-',
    '>' + SRes(@SMenuGoTo), 'editor.findDeclaration', 'editor.peekDefinition', 'editor.showInDesigner', '-', 'search.findReferences',
      'search.findLocalReferences', '-', 'search.callHierarchy', 'search.typeHierarchy', '-', 'editor.back', 'editor.forward', '<',
    'editor.openFileAtCursor', 'search.browseSymbol', 'view.flowchart', '-',
    '>' + SRes(@SCmdRefactor), 'refactor.rename', 'refactor.renameUnit', 'refactor.move', '-',
      'refactor.declareVariable', 'refactor.declareField', 'refactor.introduceVariable', 'refactor.introduceField',
      'refactor.inlineVariable', '-',
      'refactor.extractMethod', 'refactor.extractConstant', 'refactor.extractResourceString', '-',
      'refactor.encapsulateField', 'refactor.changeParams', 'refactor.constParameters', 'refactor.safeDelete', '-',
      'refactor.convertToFormat', 'refactor.completeCase', 'refactor.removeWith', 'refactor.syncEdit', '-',
      'refactor.pullMembersUp', 'refactor.pushMembersDown', '-', 'refactor.cleanUses', 'refactor.findUnit', 'refactor.useUnit', '<',
    '>' + SRes(@SMenuSurround), 'edit.surround.begin', '-', 'edit.surround.tryFinally', 'edit.surround.tryExcept', '-',
      'edit.surround.if', 'edit.surround.for', 'edit.surround.while', '-', 'edit.surround.ifdef', 'edit.surround.template', '<',
    'editor.completeClass', 'edit.xmlDoc', 'edit.formatSource', '-',
    'edit.cut', 'edit.copy', 'edit.paste', '-',
    'editor.toggleCase', '>' + SRes(@SMenuSelection), 'edit.expandSelection', 'edit.shrinkSelection', '-', 'edit.selectNextOccurrence', 'edit.selectAllOccurrences', '-', 'edit.addCaretAbove',
      'edit.addCaretBelow', '<',
    'edit.duplicateLine', '-',
    '>' + SRes(@SMenuFolding), 'editor.toggleFold', 'editor.foldCurrent', 'editor.unfoldCurrent', '-', 'editor.foldUnit',
    'editor.foldMethods', 'editor.foldNested', 'editor.foldTypes', 'editor.foldRegions', '-', 'editor.foldAll', 'editor.unfoldAll', '<', '-',
    'editor.addToDo', 'git.blameLine', '-',
    '>' + SRes(@SMenuEncoding), 'editor.encoding.utf8', 'editor.encoding.utf8bom', '-', 'editor.encoding.utf16le',
      'editor.encoding.utf16be', '-', 'editor.encoding.ansi', '<',
    '>' + SRes(@SMenuReopenEncoding), 'editor.reopen.utf8', 'editor.reopen.utf8bom', '-', 'editor.reopen.utf16le',
      'editor.reopen.utf16be', '-', 'editor.reopen.ansi', '<',
    '>' + SRes(@SMenuLineEnding), 'editor.lineEnding.crlf', 'editor.lineEnding.lf', '<', '-'];
  { Toggle Bookmarks > and Goto Bookmarks >: 0 to 9 (Ctrl+Shift+digit, Ctrl+digit in the editor) }
  for var Kind in ['toggle', 'goto'] do
  begin
    Result := Result + ['>' + SRes(if Kind = 'toggle' then @SMenuToggleBookmarks else @SMenuGotoBookmarks)];
    for var Slot := 0 to 9 do
      Result := Result + ['editor.bookmark.' + Kind + '.' + IntToStr(Slot)];
    Result := Result + ['<'];
  end;
  Result := Result + ['-'];
  if not Debugging.DebugRunning then
    Result := Result + ['>' + SRes(@SCmdRun), 'run.toggleBreakpoint', 'run.toCursor', 'run.inspect',
      'run.evaluate', 'run.addWatch', '<', '-'];
  Result := Result + ['view.toggleFormUnit', 'file.close', '-', 'tools.options'];
end;

procedure TIdeShell.ZoomActive(AStep: Integer);
begin
  var Design := if Assigned(Tabs.ActivePage) then FormDesigner.DesignOnPage(Tabs.ActivePage) else nil;
  if Assigned(Design) and Design.Showing then
  begin
    { 2: Zoom to Fit (d7studio's) - the whole form in the area, its frame and margins too }
    if AStep = 2 then
    begin
      if (Design.Surface.Width > 0) and (Design.Surface.Height > 0) then
        Design.Surface.Zoom := Min((Design.Backdrop.Width - 2 * DesignMargin - 4) / Design.Surface.Width,
          (Design.Backdrop.Height - 2 * DesignMargin - DesignCaption - 4) / Design.Surface.Height);
    end
    else
      Design.Surface.Zoom := if AStep = 0 then 1 else if AStep > 0 then Design.Surface.Zoom * 1.1
        else Design.Surface.Zoom / 1.1;
    FormDesigner.PlaceDesigns;
  end
  else if Assigned(ActiveEditor) and (AStep <> 2) then
    if AStep = 0 then ActiveEditor.ZoomReset
    else if AStep > 0 then ActiveEditor.ZoomIn
    else ActiveEditor.ZoomOut;
end;

{ a routine's parameter names from its outline detail: "(const A, B: string; var C: Integer): Boolean" -> A, B, C }
function ParameterNamesOf(const ADetail: string): TArray<string>;
begin
  Result := nil;
  var Open := Pos('(', ADetail);
  var Close := Pos(')', ADetail);
  if (Open = 0) or (Close <= Open) then
    Exit;
  for var Group in Copy(ADetail, Open + 1, Close - Open - 1).Split([';']) do
  begin
    var Names := Group;
    if Pos(':', Names) > 0 then
      Names := Copy(Names, 1, Pos(':', Names) - 1);
    for var Name in Names.Split([',']) do
    begin
      var Bare := Trim(Name);
      for var Modifier in ['const ', 'var ', 'out ', 'constref '] do
        if LowerCase(Bare).StartsWith(Modifier) then
          Bare := Trim(Copy(Bare, Length(Modifier) + 1, MaxInt));
      if Bare <> '' then
        Result := Result + [Bare];
    end;
  end;
end;

{ ALine's hint: the first call "Name(" of a routine in ARoutines (name=parameters), outside strings and // comments;
  '' when it calls none }
function ParameterHintOf(const ALine: string; ARoutines: TStrings): string;
begin
  Result := '';
  var Code := ALine;
  if Pos('//', Code) > 0 then
    Code := Copy(Code, 1, Pos('//', Code) - 1);
  var Head := LowerCase(TrimLeft(Code));
  if Head.StartsWith('procedure ') or Head.StartsWith('function ') then
    Exit;
  var At := 1;
  while At <= Length(Code) do
  begin
    if Code[At] = '''' then
    begin
      var Close := Pos('''', Code, At + 1);
      At := if Close = 0 then Length(Code) + 1 else Close + 1;
      Continue;
    end;
    if CharInSet(Code[At], ['A'..'Z', 'a'..'z', '_']) and ((At = 1) or not CharInSet(Code[At - 1], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.'])) then
    begin
      var Start := At;
      while (At <= Length(Code)) and CharInSet(Code[At], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
        Inc(At);
      var Name := Copy(Code, Start, At - Start);
      var Rest := TrimLeft(Copy(Code, At, MaxInt));
      var Index := ARoutines.IndexOfName(Name);
      if Rest.StartsWith('(') and (Index >= 0) and (ARoutines.ValueFromIndex[Index] <> '') then
        Exit(Name + '(' + ARoutines.ValueFromIndex[Index] + ')');
      Continue;
    end;
    Inc(At);
  end;
end;

procedure TIdeShell.ApplyStickyScroll(AEditor: TCodeEditor);
begin
  if AEditor = nil then
    Exit;
  var Sticky := AEditor.FindComponent('StickyScroll') as TStickyScroll;
  if EditorsStickyScroll and (Sticky = nil) then
  begin
    Sticky := TStickyScroll.Create(AEditor);
    Sticky.Name := 'StickyScroll';
    Sticky.Editor := AEditor;
  end
  else if not EditorsStickyScroll and Assigned(Sticky) then
    Sticky.Free;
end;

{ a menu item's going to APlace (made from an argument: a closure in a loop would share the loop's variable) }
function GoToPlaceHandler(AShell: TIdeShell; const APlace: TCodePlace): TMenuClickEvent;
begin
  Result := procedure(AItem: TObject)
    begin
      AShell.RecordPlace;
      AShell.GoToPlace(APlace);
    end;
end;

procedure TIdeShell.EditorCaretChanged(const ASender: TObject; const X, Y: Integer; const AOffset: Integer);
begin
  if ASender is TCodeEditor then
  begin
    RefreshNameSpots(TCodeEditor(ASender));
    ModelViewer.CaretMoved(ASender);
    ModuleApi.EditorCaretMoved(TCodeEditor(ASender));
  end;
end;

procedure TIdeShell.RefreshNameSpots(AEditor: TCodeEditor; AForce: Boolean);
begin
  if AEditor = nil then
    Exit;
  var Word := AEditor.WordAtTextPosition(AEditor.TextPosition);
  if not IsValidIdent(Word) or IsReservedWord(Word) then
    Word := '';
  var Text := AEditor.Text;
  if not AForce and (AEditor = NameSpotsEditor) and SameText(Word, NameSpotsWord) and (Length(Text) = NameSpotsLength) then
    Exit;
  NameSpotsEditor := AEditor;
  NameSpotsWord := Word;
  NameSpotsLength := Length(Text);
  var Spots: TArray<TRect> := nil;
  var FileName := '';
  for var Index := 0 to Tabs.PageCount - 1 do
    if (Tabs.Pages[Index].ControlCount > 0) and (Tabs.Pages[Index].Controls[0] = AEditor) then
      FileName := Tabs.Pages[Index].Hint;
  var IsPascal := ',.pas,.fpr,.fpk,.dpr,.dpk,.inc,.lpr,.pp,'.Contains(',' + LowerCase(ExtractFileExt(FileName)) + ',');
  { a name twice at least; Pascal's names (the case does not count), not its reserved words' }
  if IsPascal and (Word <> '') and (Length(Text) < 2000000) then
  begin
    var Lower := LowerCase(Word);
    for var Token in Tokenize(Text, True) do
    begin
      if Token.Kind = tkEnd then
        Break;
      if (Token.Kind = tkIdentifier) and (Token.Lower = Lower) then
        Spots := Spots + [Rect(Token.Column, Token.Line - 1, Token.Column + Length(Token.Text), Token.Line - 1)];
    end;
    if Length(Spots) < 2 then
      Spots := nil;
  end;
  AEditor.SetNameSpots(Spots);
  RefreshOverviewMarks(AEditor, FileName);
end;

procedure TIdeShell.RefreshOverviewMarks(AEditor: TCodeEditor; const AFileName: string);
begin
  if AEditor = nil then
    Exit;
  var Marks: TArray<TEditorOverviewMark> := nil;
  var Mark: TEditorOverviewMark;
  if AEditor = NameSpotsEditor then
    for var Spot in AEditor.NameSpots do
    begin
      Mark.Line := Spot.Top;
      Mark.Color := System.UITypes.TColor($C09060);
      Marks := Marks + [Mark];
    end;
  { the changed lines (the margin's marks): a run once, at its first line }
  for var Line := 0 to AEditor.Lines.Count - 1 do
    if (AEditor.Lines.LineState[Line] <> lsNone) and ((Line = 0) or (AEditor.Lines.LineState[Line - 1] = lsNone)) then
    begin
      Mark.Line := Line;
      Mark.Color := if AEditor.Lines.LineState[Line] = lsModified then System.UITypes.TColor($30B0E0)
        else System.UITypes.TColor($40A040);
      Marks := Marks + [Mark];
    end;
  var Prefix := LowerCase(AFileName) + '|';
  for var Key in Debugging.DebugBreakpoints do
    if Key.StartsWith(Prefix) then
    begin
      Mark.Line := StrToIntDef(Copy(Key, Length(Prefix) + 1, MaxInt), 1) - 1;
      Mark.Color := System.UITypes.TColor($3030C8);
      Marks := Marks + [Mark];
    end;
  if Debugging.DebugPaused and SameText(AFileName, Debugging.ExecutionFile) and (Debugging.ExecutionLine > 0) then
  begin
    Mark.Line := Debugging.ExecutionLine - 1;
    Mark.Color := System.UITypes.TColor($B0582A);
    Marks := Marks + [Mark];
  end;
  AEditor.OverviewMarks := Marks;
end;

procedure TIdeShell.PeekDefinition;
begin
  var Editor := ActiveEditor;
  if (Editor = nil) or (Tabs.ActivePage = nil) then
    Exit;
  { again on its line: closed }
  if (PeekHost = Editor) and (PeekLine0 = Editor.TextPosition.Line + 1) then
  begin
    ClosePeek;
    Exit;
  end;
  var Target: string;
  var Line, Column: Integer;
  var Node: TOutlineNode;
  if not CodeInsight.DeclarationAt(Editor, Editor.TextPosition, Target, Line, Column, Node) then
    Exit;
  var Lines := UnitText(Target).Replace(#13#10, #10).Split([#10]);
  { a routine or a type to its end; a declaration without a body to the next blank line or a lesser indentation; 15
    lines at most }
  var LastLine := Line;
  if Assigned(Node) and (Node.EndLine > Line) then
    LastLine := Node.EndLine
  else if Line <= Length(Lines) then
  begin
    var Indent := Length(Lines[Line - 1]) - Length(TrimLeft(Lines[Line - 1]));
    while (LastLine < Length(Lines)) and (LastLine < Line + 7) and (Trim(Lines[LastLine]) <> '') and
      (Length(Lines[LastLine]) - Length(TrimLeft(Lines[LastLine])) >= Indent) do
      Inc(LastLine);
  end;
  LastLine := Min(Min(LastLine, Line + 14), Length(Lines));
  var Shown: TArray<string> := nil;
  for var Index := Line - 1 to LastLine - 1 do
    Shown := Shown + [Lines[Index].Replace(#9, '  ')];
  if Length(Shown) = 0 then
    Exit;
  ClosePeek;
  PeekHost := Editor;
  PeekLine0 := Editor.TextPosition.Line + 1;
  PeekFile := Target;
  PeekTargetLine := Line;
  PeekLines := Shown;
  CodeInsight.RefreshCodeLens(Editor, Tabs.ActivePage.Hint);
end;

procedure TIdeShell.ClosePeek;
begin
  var Host := PeekHost;
  PeekHost := nil;
  PeekLines := nil;
  if Host = nil then
    Exit;
  for var Index := 0 to Tabs.PageCount - 1 do
    if (Tabs.Pages[Index].ControlCount > 0) and (Tabs.Pages[Index].Controls[0] = Host) then
      CodeInsight.RefreshCodeLens(Host, Tabs.Pages[Index].Hint);
end;

procedure TIdeShell.AddPeekZone(AEditor: TCodeEditor);
begin
  var Header := ExtractFileName(PeekFile) + ' (' + IntToStr(PeekTargetLine) + ')';
  var Shown := PeekLines;
  var Background := AEditor.Colors.LeftMarginBackground;
  var Foreground := AEditor.Colors.EditorForeground;
  { the code in the editor's font }
  var CodeFont := AEditor.Fonts.Text.Name;
  var CodeSize := AEditor.Fonts.Text.Size;
  AEditor.AddD2DViewZonePainter(PeekLine0, Length(Shown) + 1, 8, procedure(ACanvas: TD2DCanvas; const ARect: TRect)
    begin
      var Row := (ARect.Height - 8) div (Length(Shown) + 1);
      ACanvas.FillRect(ARect, Background);
      ACanvas.FillRect(Rect(ARect.Left, ARect.Top + 1, ARect.Right, ARect.Top + 3), System.UITypes.TColor($C07830));
      ACanvas.FillRect(Rect(ARect.Left, ARect.Bottom - 3, ARect.Right, ARect.Bottom - 1), System.UITypes.TColor($C07830));
      ACanvas.DrawTextRect(Rect(ARect.Left, ARect.Top + 4, ARect.Right, ARect.Top + 4 + Row), Header, taLeftJustify,
        System.UITypes.TColor($A05000));
      var FontBefore := ACanvas.Font.Name;
      var SizeBefore := ACanvas.Font.Size;
      ACanvas.SetFont(CodeFont, CodeSize);
      for var Index := 0 to High(Shown) do
        ACanvas.DrawTextRect(Rect(ARect.Left, ARect.Top + 4 + Row * (Index + 1), ARect.Right, ARect.Top + 4 + Row * (Index + 2)),
          Shown[Index], taLeftJustify, Foreground);
      ACanvas.SetFont(FontBefore, SizeBefore);
    end);
end;

procedure TIdeShell.ApplyMinimapSize(AEditor: TCodeEditor);
begin
  AEditor.Minimap.Width := if EditorsMinimapLarge then 240 else 140;
  AEditor.Fonts.Minimap.Size := if EditorsMinimapLarge then 2 else 1;
  AEditor.Minimap.Indicator.Shaded := Options.EditorMinimapShade;
  AEditor.Minimap.Options := if Options.EditorMinimapMarks then TTextEditorMinimap.DEFAULT_OPTIONS + [moShowBookmarks] else
    [moMinimapDragsScrollBar];
end;

{ AItem's items (all levels) named one of AIds: checked as AStates says }
procedure CheckMenuItems(AItem: TMenuItem; const AIds: TArray<string>; const AStates: TArray<Boolean>);
begin
  for var Index := 0 to AItem.Items.Count - 1 do
  begin
    var Item := AItem.Items[Index];
    for var IdIndex := 0 to High(AIds) do
      if SameText(Item.Name, AIds[IdIndex]) then
        Item.Checked := AStates[IdIndex];
    if Item.Items.Count > 0 then
      CheckMenuItems(Item, AIds, AStates);
  end;
end;

procedure TIdeShell.CheckViewItems;
begin
  var Ids: TArray<string> := ['view.wordWrap', 'view.minimap', 'view.minimapLarge', 'view.stickyScroll',
    'view.parameterNames', 'view.codeLens', 'view.zenMode', 'view.toolbars.captions'];
  var States: TArray<Boolean> := [EditorsWordWrap, EditorsMinimap, EditorsMinimapLarge, EditorsStickyScroll,
    Assigned(CodeInsight) and CodeInsight.EditorsParameterNames, Assigned(CodeInsight) and CodeInsight.EditorsCodeLens,
    Assigned(Desktops) and Desktops.ZenOn, Options.ToolCaptions];
  Ids := Ids + ['view.termMarks'];
  States := States + [Options.TermMarks];
  { the form in front: its controls locked }
  Ids := Ids + ['edit.lockControls'];
  States := States + [Assigned(FormDesigner) and Assigned(FormDesigner.ActiveDesign) and FormDesigner.ActiveDesign.Designer.Locked];
  { the tool bars shown }
  for var Bar in ['standard', 'view', 'debug', 'desktop'] do
  begin
    Ids := Ids + ['view.toolbars.' + Bar];
    States := States + [Pos(',bar:' + Bar + ',', ',' + LowerCase(Options.HiddenTools) + ',') = 0];
  end;
  { the layout in use }
  if Assigned(Desktops) then
    for var Layout in ['default', 'debug', 'inspector'] do
    begin
      Ids := Ids + ['view.desktops.' + Layout];
      States := States + [(Desktops.Current = '') and (Desktops.BuiltIn = 'view.desktops.' + Layout)];
    end;
  if Assigned(Desktops) then
  begin
    var Saved := Desktops.SavedDesktops;
    for var Index := 0 to Min(High(Saved), 19) do
    begin
      Ids := Ids + ['view.desktops.item.' + IntToStr(Index + 1)];
      States := States + [SameText(Saved[Index], Desktops.Current)];
    end;
  end;
  for var Index := 0 to High(Ids) do
    if Assigned(FindCommand(Ids[Index])) then
      FindCommand(Ids[Index]).Checked := States[Index];
  if Assigned(Menu) then
    for var Index := 0 to Menu.Items.Count - 1 do
      CheckMenuItems(Menu.Items[Index], Ids, States);
end;

procedure TIdeShell.KeepEditorView;
begin
  Options.EditorMinimap := EditorsMinimap;
  Options.EditorMinimapLarge := EditorsMinimapLarge;
  Options.EditorWordWrap := EditorsWordWrap;
  Options.EditorStickyScroll := EditorsStickyScroll;
  Options.EditorParameterNames := CodeInsight.EditorsParameterNames;
  Options.EditorCodeLens := CodeInsight.EditorsCodeLens;
  Settings.SaveOptions;
  ApplyEditorView;
end;

procedure TIdeShell.ApplyEditorView;
begin
  CheckViewItems;
  for var Index := 0 to Tabs.PageCount - 1 do
    if (Tabs.Pages[Index].ControlCount > 0) and (Tabs.Pages[Index].Controls[0] is TCodeEditor) then
    begin
      var Editor := TCodeEditor(Tabs.Pages[Index].Controls[0]);
      Editor.MinimapVisible := EditorsMinimap;
      ApplyMinimapSize(Editor);
      Editor.WordWrapActive := EditorsWordWrap;
      CodeInsight.RefreshCodeLens(Editor, Tabs.Pages[Index].Hint);
      CodeInsight.RefreshParameterHints(Editor, Tabs.Pages[Index].Hint);
      ApplyStickyScroll(Editor);
      for var Window in EditWindowsOf(Editor) do
      begin
        Window.View.MinimapVisible := EditorsMinimap;
        ApplyMinimapSize(Window.View);
        Window.View.WordWrapActive := EditorsWordWrap;
      end;
    end;
end;

function TIdeShell.TabMenuFile: string;
begin
  var Index := Tabs.ContextTabIndex;
  Result := if (Index >= 0) and (Index < Tabs.PageCount) then Tabs.Pages[Index].Hint else '';
  if not FileExists(Result) then
    Result := '';
end;

procedure TIdeShell.CompareTabFile(const ACommand: string);
begin
  var FileName := TabMenuFile;
  if FileName <> '' then
    ExecuteCommand(ACommand, '{"left":' + JsonValueText(FileName) + '}');
end;

procedure TIdeShell.TabMenuPopup(Sender: TObject);
begin
  TabCompareItem.Caption := FindCommand('file.compare').Caption;
  TabCompareItem.Enabled := (TabMenuFile <> '') and Assigned(EditorForFile(TabMenuFile));
  TabCompareWithItem.Caption := FindCommand('file.compareWith').Caption;
  TabCompareWithItem.Enabled := TabMenuFile <> '';
  TabPagesItem.Items.Clear;
  for var PageIndex := 0 to Tabs.PageCount - 1 do
  begin
    var Page := Tabs.Pages[PageIndex];
    TabPagesItem.AddItem((if Page = Tabs.ActivePage then #$2713 + ' ' else '    ') + Page.Caption,
      ClickWithObject(Page, procedure(AChosen: TObject) begin Tabs.ActivePage := TPageTabSheet(AChosen); end));
  end;
end;

function TIdeShell.EditorStatusMenu: TPopupMenu;
begin
  Result := TPopupMenu.Create(Self);
  var Editor := ActiveEditor;
  AddCommandItems(Result, ['search.goToLine']);
  Result.AddSeparator;
  { Insert / Overwrite: the one in use checked }
  var Inserting := Result.AddItem(SRes(@SStatusInsert), procedure(ASender: TObject)
    begin
      if Assigned(ActiveEditor) then
        ActiveEditor.OvertypeMode := omInsert;
    end);
  Inserting.RadioItem := True;
  Inserting.Checked := Assigned(Editor) and (Editor.OvertypeMode <> omOverwrite);
  Inserting.Enabled := Assigned(Editor);
  var Overwriting := Result.AddItem(SRes(@SStatusOverwrite), procedure(ASender: TObject)
    begin
      if Assigned(ActiveEditor) then
        ActiveEditor.OvertypeMode := omOverwrite;
    end);
  Overwriting.RadioItem := True;
  Overwriting.Checked := Assigned(Editor) and (Editor.OvertypeMode = omOverwrite);
  Overwriting.Enabled := Assigned(Editor);
  Result.AddSeparator;
  AddCommandItems(Result, ['>' + SRes(@SMenuEncoding), 'editor.encoding.utf8', 'editor.encoding.utf8bom', '-',
    'editor.encoding.utf16le', 'editor.encoding.utf16be', '-', 'editor.encoding.ansi', '<',
    '>' + SRes(@SMenuLineEnding), 'editor.lineEnding.crlf', 'editor.lineEnding.lf', '<', '-',
    'view.zoomIn', 'view.zoomOut', 'view.zoomReset', '-', 'view.wordWrap', 'view.minimap', 'view.minimapLarge']);
end;

procedure TIdeTitleBar.LayoutChildren;
begin
  inherited LayoutChildren;
  { the window buttons placed (not yet while the bar is made): the tools end a gap before them }
  if Button(cbMinimize) = nil then
    Exit;
  var X := Button(cbMinimize).Left - 8;
  for var Index := High(Tools) downto 0 do
  begin
    var Tool := Tools[Index];
    X := X - Tool.Width;
    Tool.SetBounds(X, Round((Height - Tool.Height) / 2), Tool.Width, Tool.Height);
    X := X - (if (Tool is TIdeTitleTool) and TIdeTitleTool(Tool).Boxed then 8 else 2);
  end;
  if Chip = nil then
    Exit;
  { after the icon; a narrow window has no room for it before the tools }
  var Start := ComputedStyle('caption').Padding;
  if IconRect.Right > 0 then
    Start := IconRect.Right + 8;
  Chip.SetBounds(Start, Round((Height - Chip.Height) / 2), Chip.Width, Chip.Height);
  Chip.Visible := (Length(Tools) = 0) or (Start + Chip.Width + 8 <= Tools[0].Left);
end;

procedure TIdeTitleBar.Paint(ACanvas: Vcl.Base.Graphics.TCanvas);
begin
  var BarStyle := ComputedStyle;
  ACanvas.PaintBox(0, 0, Width, Height, BarStyle);
  var Form := Vcl.Base.Forms.GetParentForm(Self);
  if Form = nil then
    Exit;
  { the program's icon, then the chip or the caption up to the tools }
  var HadIcon := IconRect.Right > 0;
  var CaptionLeft := PaintIcon(ACanvas);
  if Assigned(Chip) then
  begin
    { the icon is loaded by the first paint: the chip moves after it }
    if not HadIcon and (IconRect.Right > 0) then
      LayoutChildren;
    Exit;
  end;
  var CaptionStyle := ComputedStyle('caption');
  var Right := if Length(Tools) > 0 then Tools[0].Left else Button(cbMinimize).Left;
  var TextWidth := Right - CaptionLeft - CaptionStyle.Padding;
  if TextWidth > 0 then
    ACanvas.DrawText(Form.Caption, CaptionLeft, 0, TextWidth, Height, CaptionStyle);
end;

procedure TIdeTitleTool.Paint(ACanvas: Vcl.Base.Graphics.TCanvas);
const
  GlyphWidth = 16;
begin
  var TextStyle := ComputedStyle;
  ACanvas.PaintBox(0, 0, Width, Height, TextStyle);
  var GlyphStyle := TextStyle;
  GlyphStyle.FontFamily := 'Segoe Fluent Icons, Segoe MDL2 Assets';
  GlyphStyle.TextAlign := txCenter;
  if GlyphSize > 0 then
    GlyphStyle.FontSize := GlyphSize;
  if Glyph = '' then
  begin
    TextStyle.TextAlign := txCenter;
    ACanvas.DrawText(Caption, 0, 0, Width, Height, TextStyle);
  end
  else if Caption = '' then
    ACanvas.DrawText(Glyph, 0, 0, Width, Height, GlyphStyle)
  else
  begin
    { the text, the icon at the right end }
    TextStyle.TextAlign := txStart;
    var Pad := TextStyle.Padding;
    ACanvas.DrawText(Caption, Pad, 0, Width - 2 * Pad - GlyphWidth, Height, TextStyle);
    ACanvas.DrawText(Glyph, Width - Pad - GlyphWidth, 0, GlyphWidth, Height, GlyphStyle);
  end;
end;

procedure TIdeShell.BuildTitleBar;

  function ToolButton(AWidth: Integer; const AGlyph: string; AClick: TNotifyEvent): TIdeTitleTool;
  begin
    Result := TIdeTitleTool.Create(Self);
    Result.Parent := TitleBar;
    Result.StyleClass := 'title-tool';
    Result.Glyph := AGlyph;
    Result.TabStop := True;
    Result.SetBounds(0, 0, AWidth, 26);
    Result.OnClick := AClick;
    TitleBar.Tools := TitleBar.Tools + [Result];
  end;

begin
  TitleBar := TIdeTitleBar.Create(Self);
  TitleBar.Name := 'TitleBar';
  TitleBar.Parent := Self;
  { the program's name and version, its menu on a click; not one of the tools at the right }
  TitleChip := ToolButton(120, #$E70D, TitleChipClick);
  TitleChip.Name := 'TitleChip';
  TitleChip.StyleClass := 'title-tool title-chip';
  TitleChip.GlyphSize := 8;
  TitleChip.Height := 24;
  TitleBar.Tools := nil;
  TitleBar.Chip := TitleChip;
  { Delphi's desktop box before the search: the layout's name, its menu on a click }
  TitleDesktop := ToolButton(170, #$E70D, DesktopsClick);
  TitleDesktop.Name := 'TitleDesktop';
  TitleDesktop.StyleClass := 'title-tool title-box';
  TitleDesktop.Boxed := True;
  { IDE Insight (Ctrl+.) as a search box }
  { Segoe Fluent Icons: ChevronDown, Search, Ringer, (the theme's in UpdateTitleBar) }
  TitleSearch := ToolButton(200, #$E721, TitleSearchClick);
  TitleSearch.Name := 'TitleSearch';
  TitleSearch.StyleClass := 'title-tool title-box';
  TitleSearch.Boxed := True;
  TitleNotices := ToolButton(32, #$EA8F, NoticesClick);
  TitleNotices.Name := 'TitleNotices';
  TitleLanguage := ToolButton(32, '', LanguageButtonClick);
  TitleLanguage.Name := 'TitleLanguage';
  TitleLanguage.Caption := '가A';
  TitleTheme := ToolButton(32, '', ThemeToggleClick);
  TitleTheme.Name := 'TitleTheme';
  { the window's frame again: the top is the bar's now }
  if HandleAllocated then
    SetWindowPos(Handle, 0, 0, 0, 0, 0, SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  UpdateTitleBar;
end;

procedure TIdeShell.ApplyColorScheme;
begin
  ThemeEditor.ApplyOptions;
end;

procedure TIdeShell.UpdateTitleBar;

  function Css(AColor: TColor): string;
  begin
    var Rgb := Cardinal(AColor);
    Result := Format('#%.2x%.2x%.2x', [Rgb and $FF, (Rgb shr 8) and $FF, (Rgb shr 16) and $FF]);
  end;

begin
  if TitleBar = nil then
    Exit;
  { the menu bar's colours: the bar and the menu one band }
  var Back := Css(Vcl.Themes.Theme('caption.bg'));
  var Fore := Css(Vcl.Themes.Theme('text'));
  { its buttons' colours too (the variables they use) }
  TitleBar.Style := 'background-color: ' + Back + '; color: ' + Fore + '; --face: ' + Back + '; --text: ' + Fore +
    '; --border: ' + Css(Vcl.Themes.Theme('border'));
  { an elevated IDE says so here too: the window's caption is not drawn }
  TitleChip.Caption := ProductName + ' v' + IdeVersion + (if IdeIsElevated then SRes(@SShellCaptionAdmin) else '');
  var ChipStyle := TitleChip.ComputedStyle;
  var Measure := TD2DCanvas.Create;
  try
    Measure.PPI := 96;
    Measure.SetFont(ChipStyle.FontFamily, 9, False);
    { its text, the chevron (16) and the room at both ends }
    TitleChip.Width := Measure.TextWidth(TitleChip.Caption) + 4 + 16 + Round(2 * ChipStyle.Padding);
  finally
    Measure.Free;
  end;
  TitleDesktop.Caption := if Assigned(Desktops) then Desktops.CurrentTitle else PlainCaption(SRes(@SCmdViewDesktopsDefault));
  TitleSearch.Caption := SRes(@STitleSearch) + '   Ctrl+.';
  TitleSearch.Hint := PlainCaption(SRes(@SInsightTitle)) + ' (Ctrl+.)';
  TitleNotices.Hint := SRes(@SNotices);
  if Assigned(PaletteArrow) then
    PaletteArrow.Hint := SRes(@SPaletteArrow);
  TitleNotices.Caption := if UnreadNotices > 0 then IntToStr(UnreadNotices) else '';
  TitleNotices.Width := if UnreadNotices > 0 then 48 else 32;
  TitleLanguage.Hint := PlainCaption(SRes(@SOptionsLanguage)) + ': ' + CurrentLang;
  { the theme it changes to }
  { Brightness, QuietHours }
  TitleTheme.Glyph := if Vcl.Themes.IsDarkTheme then #$E706 else #$E708;
  TitleTheme.Hint := PlainCaption(SRes(@SOptionsTheme)) + ': ' + ThemeTitle(ThemeEditor.Counterpart);
  TitleBar.LayoutChildren;
  TitleBar.Invalidate;
end;

procedure TIdeShell.Notify(const AText: string);
begin
  Notices := Notices + [FormatDateTime('hh:nn', Now) + '  ' + AText];
  { the newest 50 }
  if Length(Notices) > 50 then
    Delete(Notices, 0, Length(Notices) - 50);
  Inc(UnreadNotices);
  UpdateTitleBar;
end;

function TIdeShell.NoticeMenu: TPopupMenu;
begin
  Result := TPopupMenu.Create(Self);
  if Notices = nil then
  begin
    Result.AddItem(SRes(@SNoticesNone)).Enabled := False;
    Exit;
  end;
  for var Index := High(Notices) downto 0 do
    Result.AddItem(Notices[Index], procedure(ASender: TObject) begin ExecuteCommand('view.messages'); end);
  Result.AddSeparator;
  Result.AddItem(SRes(@SNoticesClear), procedure(ASender: TObject)
    begin
      Notices := nil;
      UpdateTitleBar;
    end);
end;

procedure TIdeShell.NoticesClick(Sender: TObject);
begin
  FreeAndNil(NoticePopup);
  NoticePopup := NoticeMenu;
  UnreadNotices := 0;
  UpdateTitleBar;
  var At := TitleNotices.ClientToScreen(Point(0, Round(TitleNotices.Height)));
  NoticePopup.Popup(At.X, At.Y);
end;

function TIdeShell.ProgramMenu: TPopupMenu;
begin
  Result := TPopupMenu.Create(Self);
  AddCommandItems(Result, ['help.documents', 'help.whatsNew', '-', 'help.checkUpdates', '-', 'help.about']);
end;

procedure TIdeShell.TitleChipClick(Sender: TObject);
begin
  FreeAndNil(ProgramPopup);
  ProgramPopup := ProgramMenu;
  var At := TitleChip.ClientToScreen(Point(0, Round(TitleChip.Height)));
  ProgramPopup.Popup(At.X, At.Y);
end;

{ a saved desktop's item: it loaded (made here, not in the loop: each its own name) }
function DesktopChoice(AShell: TIdeShell; const AName: string): TMenuClickEvent;
begin
  Result := procedure(ASender: TObject)
    begin
      AShell.Desktops.LoadDesktop(AName);
    end;
end;

procedure TIdeShell.DesktopsClick(Sender: TObject);
begin
  FreeAndNil(DesktopPopup);
  DesktopPopup := TPopupMenu.Create(Self);
  { the saved ones, the one in use checked }
  for var Name in Desktops.SavedDesktops do
  begin
    var Item := DesktopPopup.AddItem(Name, DesktopChoice(Self, Name));
    Item.Checked := SameText(Name, Desktops.Current);
  end;
  if Length(Desktops.SavedDesktops) > 0 then
    DesktopPopup.AddSeparator;
  AddCommandItems(DesktopPopup, ['view.desktops.default', 'view.desktops.debug', 'view.desktops.inspector', '-', 'view.desktops.save',
    'view.desktops.delete', '-', 'view.desktops.startup', 'view.desktops.setDebug']);
  var At := TitleDesktop.ClientToScreen(Point(0, Round(TitleDesktop.Height)));
  DesktopPopup.Popup(At.X, At.Y);
end;

procedure TIdeShell.TitleSearchClick(Sender: TObject);
begin
  ShowInsight;
end;

procedure TIdeShell.LanguageButtonClick(Sender: TObject);
begin
  { a list under the button, also when there are only two languages }
  var At := TitleLanguage.ClientToScreen(Point(0, Round(TitleLanguage.Height)));
  LanguageEditor.ShowLanguageMenu(At.X, At.Y);
end;

procedure TIdeShell.ThemeToggleClick(Sender: TObject);
begin
  Options.Theme := ThemeEditor.Counterpart;
  Settings.SaveOptions;
  Settings.ApplyOptions;
end;

function TIdeShell.MainStatusMenu: TPopupMenu;
begin
  Result := TPopupMenu.Create(Self);
  Result.AddItem(SRes(@SMenuCopyItem), procedure(ASender: TObject)
    begin
      Vcl.Clipbrd.Clipboard.AsText := StatusLine.MessageText;
    end).Enabled := StatusLine.MessageText <> '';
  if Git.GitRoot = '' then
    Exit;
  Result.AddSeparator;
  Git.AddBranchMenu(Result);
  Result.AddSeparator;
  AddCommandItems(Result, ['view.gitHistory']);
  Result.AddItem(SRes(@SGitRefresh), Git.GitRefreshClick);
end;

procedure TIdeShell.StatusContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
begin
  Handled := True;
  var At := Mouse.CursorPos;
  if (MousePos.X = -1) and (MousePos.Y = -1) and (Sender is TControl) then
    At := TControl(Sender).ClientToScreen(Point(8, 8));
  FreeAndNil(StatusPopup);
  StatusPopup := if StatusLine.IsEditorCellAt(MousePos.X, MousePos.Y) then EditorStatusMenu else MainStatusMenu;
  StatusPopup.Popup(At.X, At.Y);
end;

procedure TIdeShell.EditorContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
begin
  Handled := True;
  { on a test's mark in the margin: run it, debug it }
  if (Sender is TCodeEditor) and Testing.MarkMenu(TCodeEditor(Sender), MousePos) then
    Exit;
  var At := Mouse.CursorPos;
  if (MousePos.X = -1) and (MousePos.Y = -1) and (Sender is TControl) then
    At := TControl(Sender).ClientToScreen(Point(8, 8));
  FreeAndNil(EditorPopup);
  EditorPopup := TPopupMenu.Create(Self);
  AddCommandItems(EditorPopup, EditorMenuLayout, EditorContextGate(ActiveEditor));
  if Assigned(ActiveEditor) then
  begin
    EditorPopup.AddSeparator;
    EditorPopup.AddItem(SRes(@SSendToAssistant), procedure(ASender: TObject) begin Assistant.SendSelection; end);
  end;
  if Assigned(ActiveEditor) then
    UiApi.AddContextItems(EditorPopup, 'editor', ActiveEditor.Lines[ActiveEditor.TextPosition.Line],
      ModuleApi.PathOf(ActiveEditor),
      ActiveEditor.TextPosition.Line + 1)
  else
    UiApi.AddContextItems(EditorPopup, 'editor', '');
  EditorPopup.Popup(At.X, At.Y);
end;

{ a form text without AName's own values: in "inherited AName {", the property lines at its first level go
  (a value spanning lines with it), the components in it stay; an emptied block goes too }
function WithoutOverrides(const AText, AName: string): string;
begin
  var Lines := AText.Replace(#13#10, #10).Split([#10]);
  var Kept: TArray<string> := nil;
  var Index := 0;
  while Index <= High(Lines) do
  begin
    var Line := Lines[Index];
    if not SameText(Trim(Line), 'inherited ' + AName + ' {') then
    begin
      Kept := Kept + [Line];
      Inc(Index);
      Continue;
    end;
    var Indent := Length(Line) - Length(TrimLeft(Line));
    var Inner := Indent + 2;
    var Block: TArray<string> := [Line];
    Inc(Index);
    var Skipping := False;
    while Index <= High(Lines) do
    begin
      var Current := Lines[Index];
      var CurrentIndent := Length(Current) - Length(TrimLeft(Current));
      if (Trim(Current) = '}') and (CurrentIndent = Indent) then
        Break;
      if CurrentIndent = Inner then
      begin
        { a component block keeps itself and what is in it; a property line goes }
        Skipping := not Trim(Current).EndsWith('{');
        if not Skipping then
          Block := Block + [Current];
      end
      else if not Skipping then
        Block := Block + [Current];
      Inc(Index);
    end;
    { the closing brace }
    if Length(Block) > 1 then
      Kept := Kept + Block + [Lines[Index]];
    Inc(Index);
  end;
  Result := string.Join(sLineBreak, Kept);
end;

procedure TIdeShell.RevertToInherited;
begin
  var Design := FormDesigner.ActiveDesign;
  if (Design = nil) or (Design.Designer.Selected = nil) or not Design.Designer.IsInherited(Design.Designer.Selected) then
    Exit;
  var Before := Design.Designer.Save;
  var After := WithoutOverrides(Before, Design.Designer.ComponentOf(Design.Designer.Selected).Name);
  if After = Before then
    Exit;
  Design.UndoTexts.Add(Design.SavedText);
  Design.RedoTexts.Clear;
  FormDesigner.RemakeDesign(Design, After);
end;

function TIdeShell.SearchFiles(const AMasks, AFolder: string; ASubfolders: Boolean): TArray<string>;
begin
  Result := nil;
  if not DirectoryExists(AFolder) then
    Exit;
  { the files taken out of the folder's project (Remove from Project) are not its }
  var Excluded := ProjectArea.ExcludedFiles(AFolder);

  for var Mask in AMasks.Split([';'], TStringSplitOptions.ExcludeEmpty) do
    for var FileName in TDirectory.GetFiles(AFolder, Trim(Mask), if ASubfolders then TSearchOption.soAllDirectories
      else TSearchOption.soTopDirectoryOnly) do
    begin
      { compiler output is not searched: an out or lib folder below AFolder (the path above it does not
        count - a project may itself sit in some out folder) }
      var Below := '\' + ExtractRelativePath(IncludeTrailingPathDelimiter(AFolder), FileName);
      if (Pos('\out\', Below) = 0) and (Pos('\lib\', Below) = 0) and not IsListed(ExpandFileName(FileName), Excluded) then
        Result := Result + [FileName];
    end;
end;

var
  GHighlighterKinds: TStringList;

function HighlighterKinds: TStrings;
begin
  if GHighlighterKinds = nil then
  begin
    GHighlighterKinds := TStringList.Create;
    GHighlighterKinds.CaseSensitive := False;
    for var FileName in [LumiDataFile('filetypes.json'), ExtractFilePath(UserTemplatesFolder) + 'filetypes.json'] do
    begin
      if (FileName = '') or not FileExists(FileName) then
        Continue;
      var Doc := autofree ParseJsonObject(TFile.ReadAllText(FileName, TEncoding.UTF8));
      if (Doc = nil) or (Doc.Types['highlighters'] <> jdtObject) then
        Continue;
      var Map := Doc.O['highlighters'];
      for var I := 0 to Map.Count - 1 do
        GHighlighterKinds.Values[LowerCase(Map.Names[I])] := Map.S[Map.Names[I]];
    end;
  end;
  Result := GHighlighterKinds;
end;

{ the editor's syntax highlighter for a file (a name in Highlighters, without .json), '' for plain text }
function HighlighterFor(const AFileName: string): string;
begin
  { a language registered for it first (language.register) }
  Result := RegisteredLanguageFor(AFileName);
  if Result <> '' then
    Exit;
  Result := HighlighterKinds.Values[LowerCase(ExtractFileExt(AFileName))];
end;

{ where AText (a pattern when ARegex) is in ALine: 1-based, 0 when it is not }
function FoundIn(const ALine, AText: string; ACaseSensitive, ARegex: Boolean): Integer;
begin
  if ARegex then
  begin
    var Options: TRegExOptions := [];
    if not ACaseSensitive then
      Options := [roIgnoreCase];
    var Found := TRegEx.Match(ALine, AText, Options);
    Result := if Found.Success then Found.Index else 0;
  end
  else if ACaseSensitive then
    Result := Pos(AText, ALine)
  else
    Result := Pos(LowerCase(AText), LowerCase(ALine));
end;

{ what is wrong with a regular expression, '' nothing }
function RegexError(const APattern: string): string;
begin
  Result := '';
  try
    TRegEx.IsMatch('', APattern);
  except
    on E: Exception do
      Result := E.Message;
  end;
end;

{ the pattern Find in Files looks for: AText, a whole word }
function WholeWordPattern(const AText: string; ARegex: Boolean): string;
begin
  Result := '\b' + (if ARegex then '(?:' + AText + ')' else TRegEx.Escape(AText)) + '\b';
end;

{ ReplacedIn over the matches AMasked (the line, what is skipped as spaces) has too: the others stay }
function ReplacedOutside(const ALine, AMasked, AText, AReplacement: string; ACaseSensitive, ARegex, AWholeWord: Boolean): string;
begin
  var Pattern := if AWholeWord then WholeWordPattern(AText, ARegex) else if ARegex then AText else TRegEx.Escape(AText);
  var Options: TRegExOptions := [];
  if not ACaseSensitive then
    Options := [roIgnoreCase];
  var Expression := TRegEx.Create(Pattern, Options);
  Result := '';
  var Kept := 1;
  var At := 1;
  { one match at a time: a match's $1 is the expression's last one }
  while At <= Length(ALine) do
  begin
    var Found := Expression.Match(ALine, At, Length(ALine) - At + 1);
    if not Found.Success then
      Break;
    if Copy(AMasked, Found.Index, Found.Length) = Found.Value then
    begin
      Result := Result + Copy(ALine, Kept, Found.Index - Kept) + (if ARegex then Found.Result(AReplacement) else AReplacement);
      Kept := Found.Index + Found.Length;
    end;
    At := Found.Index + Max(1, Found.Length);
  end;
  Result := Result + Copy(ALine, Kept, MaxInt);
end;

function ReplacedIn(const ALine, AText, AReplacement: string; ACaseSensitive, ARegex: Boolean): string;
begin
  if ARegex then
  begin
    var Options: TRegExOptions := [];
    if not ACaseSensitive then
      Options := [roIgnoreCase];
    Result := TRegEx.Replace(ALine, AText, AReplacement, Options);
  end
  else if ACaseSensitive then
    Result := StringReplace(ALine, AText, AReplacement, [rfReplaceAll])
  else
    Result := StringReplace(ALine, AText, AReplacement, [rfReplaceAll, rfIgnoreCase]);
end;

{ an editor's whole text replaced as one undoable step (not Text :=, which clears the undo history and
  scrolls to the top); the caret back where it was }
procedure ReplaceEditorText(AEditor: TCodeEditor; const AText: string; AFollowCaret: Boolean);
begin
  var Caret := AEditor.TextPosition;
  if AEditor.Lines.Count = 0 then
  begin
    AEditor.Text := AText;
    Exit;
  end;
  { the caret stays on its text: in the lines after the change (a field the designer added above it), moved by
    the lines added or taken out }
  var Before := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  var After := AText.Replace(#13#10, #10).Split([#10]);
  var Tail := 0;
  while (Tail < Length(Before)) and (Tail < Length(After)) and
    (Before[High(Before) - Tail] = After[High(After) - Tail]) do
    Inc(Tail);
  { only the lines that differ are replaced: Undo then stays where the change was, the bookmarks and folds elsewhere stand }
  var Head := 0;
  while (Head < Length(Before) - Tail) and (Head < Length(After) - Tail) and (Before[Head] = After[Head]) do
    Inc(Head);
  if (Head = Length(Before) - Tail) and (Head = Length(After) - Tail) then
    Exit;
  { lines only added or only taken out: a line beside them goes with them, there is a line to replace on both sides }
  var FromLine := Head;
  var Below := Tail;
  if (Head = Length(Before) - Tail) or (Head = Length(After) - Tail) then
    if FromLine > 0 then
      Dec(FromLine)
    else if Below > 0 then
      Dec(Below);
  var Last := High(Before) - Below;
  if (Last < AEditor.Lines.Count) and (FromLine <= Last) then
    AEditor.TextBetween[GetPosition(1, FromLine), GetPosition(Length(AEditor.Lines[Last]) + 1, Last)] :=
      string.Join(sLineBreak, Copy(After, FromLine, Length(After) - Below - FromLine))
  else
  begin
    Last := AEditor.Lines.Count - 1;
    AEditor.TextBetween[GetPosition(1, 0), GetPosition(Length(AEditor.Lines[Last]) + 1, Last)] := AText;
  end;
  if AFollowCaret and (Caret.Line >= Length(Before) - Tail) then
    Caret.Line := Caret.Line + Length(After) - Length(Before);
  if (Caret.Line >= 0) and (Caret.Line < AEditor.Lines.Count) then
    AEditor.TextPosition := Caret;
  { the replaced text was the selection: left selected, the whole file is drawn in the selection's colors }
  AEditor.ClearSelection;
end;

function MaskPascal(const AText: string; ASkipComments, ASkipStrings: Boolean): string; forward;
function IsPascalFile(const AFileName: string): Boolean; forward;

function TIdeShell.ReplaceInFiles(const AText, AReplacement, AMasks, AFolder: string; ACaseSensitive, ARegex: Boolean;
  ASkipComments, ASkipStrings, AWholeWord, AFollowIgnore, ASubfolders: Boolean): Integer;
begin
  Result := 0;
  if (AText = '') or not DirectoryExists(AFolder) then
    Exit;
  var Wrong := if ARegex then RegexError(AText) else '';
  if Wrong <> '' then
  begin
    Log(SRes(@SFindBadRegex, [Wrong]), okWarning);
    Exit;
  end;

  var FileNames := SearchFiles(AMasks, AFolder, ASubfolders);
  { .gitignore's files are left out as Find in Files leaves them: only what its engine finds the text in (and an
    editor's unsaved text) }
  if AFollowIgnore and TRipGrep.Available then
  begin
    var Searched := TStringList.Create;
    try
      Searched.CaseSensitive := False;
      Searched.Sorted := True;
      Searched.Duplicates := dupIgnore;
      var Options := TRipGrepOptions.Default;
      Options.Root := ExcludeTrailingPathDelimiter(ExpandFileName(AFolder));
      Options.Pattern := AText;
      Options.CaseSensitive := ACaseSensitive;
      Options.UseRegex := ARegex;
      Options.WholeWord := AWholeWord;
      Options.Globs := AMasks;
      Options.MaxResults := 0;
      Options.MaxFileSize := 0;
      if not ASubfolders then
        Options.MaxDepth := 1;
      if TRipGrep.Search(Options,
        function(const AHit: TRipGrepHit): Boolean
        begin
          Searched.Add(AHit.Path);
          Result := True;
        end) < 0 then
      begin
        Log(SRes(@SFindEngineFailed, [TRipGrep.LastError]), okError);
        Exit;
      end;
      var Followed: TArray<string> := nil;
      for var FileName in FileNames do
      begin
        var Editor := EditorForFile(FileName);
        if (Searched.IndexOf(ExpandFileName(FileName)) >= 0) or (Assigned(Editor) and Editor.Modified) then
          Followed := Followed + [FileName];
      end;
      FileNames := Followed;
    finally
      Searched.Free;
    end;
  end;

  { the changes wait in Refactorings (d7studio's): a box each, Apply makes the checked ones }
  var Edits: TArray<TPendingEdit> := nil;
  for var FileName in FileNames do
  begin
    var Lines := TStringList.Create;
    try
      Lines.Text := UnitText(FileName);
      { the comments and strings as spaces, the same lines and columns }
      var Masked: TArray<string> := nil;
      if (ASkipComments or ASkipStrings) and IsPascalFile(FileName) then
        Masked := MaskPascal(Lines.Text, ASkipComments, ASkipStrings).Replace(#13, '').Split([#10]);
      for var LineIndex := 0 to Lines.Count - 1 do
      begin
        var NewLine := Lines[LineIndex];
        if AWholeWord or (Masked <> nil) then
          NewLine := ReplacedOutside(Lines[LineIndex], if LineIndex <= High(Masked) then Masked[LineIndex] else Lines[LineIndex],
            AText, AReplacement, ACaseSensitive, ARegex, AWholeWord)
        else if FoundIn(Lines[LineIndex], AText, ACaseSensitive, ARegex) > 0 then
          NewLine := ReplacedIn(Lines[LineIndex], AText, AReplacement, ACaseSensitive, ARegex);
        if NewLine = Lines[LineIndex] then
          Continue;
        var Edit := Default(TPendingEdit);
        Edit.FileName := FileName;
        Edit.Line0 := LineIndex;
        Edit.OldText := Lines[LineIndex];
        Edit.NewText := NewLine;
        Edits := Edits + [Edit];
      end;
    finally
      Lines.Free;
    end;
  end;
  Result := Length(Edits);
  ShowPendingEdits(Edits, AFolder);
end;

procedure TIdeShell.ShowPendingEdits(const AEdits: TArray<TPendingEdit>; const AFolder: string);
begin
  PendingEdits := AEdits;
  TermFiles := nil;
  PendingTree.RootNodes.Clear;
  { the headings there are, and the one each is under }
  var Groups := TDictionary<string, TTreeNode>.Create;
  try
    var FileNode: TTreeNode := nil;
    for var Index := 0 to High(AEdits) do
    begin
      var Edit := AEdits[Index];
      var ShownFile := if AFolder <> '' then ExtractRelativePath(IncludeTrailingPathDelimiter(AFolder), Edit.FileName)
        else ExtractFileName(Edit.FileName);
      var Parent: TTreeNode := nil;
      if (Edit.Group <> '') and not Groups.TryGetValue(Edit.Group, Parent) then
      begin
        Parent := TTreeNode(PendingTree.RootNodes.Add);
        Parent.Text := Edit.Group;
        Parent.Expanded := True;
        Groups.Add(Edit.Group, Parent);
      end
      else if Edit.Group = '' then
      begin
        if (FileNode = nil) or not SameText(FileNode.Hint, Edit.FileName) then
        begin
          FileNode := TTreeNode(PendingTree.RootNodes.Add);
          FileNode.Text := ShownFile;
          FileNode.Hint := Edit.FileName;
          FileNode.Checked := True;
          FileNode.Expanded := True;
        end;
        Parent := FileNode;
      end;
      var EditNode := Parent.AddChild(if Edit.Group <> '' then Format('%s(%d) %s', [ShownFile, Edit.Line0 + 1, Trim(Edit.NewText)])
        else Format('(%d) %s', [Edit.Line0 + 1, Trim(Edit.NewText)]));
      EditNode.SubText := (if Edit.Note <> '' then '[' + Edit.Note + '] ' else '') + Trim(Edit.OldText);
      EditNode.Tag := Index;
      EditNode.Checked := not Edit.Unchecked;
    end;
  finally
    Groups.Free;
  end;
  PendingTree.Invalidate;
  if Length(AEdits) > 0 then
    ShowBottomPanel('refactorings');
end;

function TIdeShell.InspectorItemMarked(ASender: TObject; AItem: TInspectorItem): Boolean;
begin
  Result := Options.TermMarks and (InspectedTermFixes(Self, AItem) <> nil);
end;

function TIdeShell.CheckedEdits: TArray<Boolean>;
begin
  { a heading's box sets its lines' boxes }
  Result := nil;
  SetLength(Result, Length(PendingEdits));
  for var RootIndex := 0 to PendingTree.RootNodes.Count - 1 do
  begin
    var Root := TTreeNode(PendingTree.RootNodes[RootIndex]);
    for var Child := 0 to Root.Children.Count - 1 do
    begin
      var EditNode := Root.Children[Child];
      if (EditNode.Tag >= 0) and (EditNode.Tag < Length(Result)) then
        Result[EditNode.Tag] := EditNode.Checked;
    end;
  end;
end;

function TIdeShell.ApplyPendingEdits: Integer;
begin
  Result := 0;
  { the checked lines, a file at a time }
  var Wanted := CheckedEdits;
  var Done: TArray<string> := nil;
  for var Index := 0 to High(PendingEdits) do
  begin
    var FileName := PendingEdits[Index].FileName;
    if not Wanted[Index] or IsListed(FileName, Done) then
      Continue;
    Done := Done + [FileName];

    { pieces of lines (Correct Terms) }
    if PendingEdits[Index].Column > 0 then
    begin
      var Fixes: TArray<TTermFix> := nil;
      for var Other := Index to High(PendingEdits) do
        if Wanted[Other] and SameText(PendingEdits[Other].FileName, FileName) then
        begin
          var Fix := Default(TTermFix);
          Fix.Line := PendingEdits[Other].Line0 + 1;
          Fix.Column := PendingEdits[Other].Column;
          Fix.LineText := PendingEdits[Other].OldText;
          Fix.OldText := PendingEdits[Other].OldPiece;
          Fix.NewText := PendingEdits[Other].NewPiece;
          Fixes := Fixes + [Fix];
        end;
      Inc(Result, MakeTermFixes(Self, FileName, Fixes));
      Continue;
    end;

    var Text: string;
    var HasMark: Boolean;
    if not ReadCurrent(Self, FileName, False, Text, HasMark) then
    begin
      if FileExists(FileName) then
        Log(SRes(@STermNotUtf8, [FileName]), okWarning);
      Continue;
    end;
    { each line with its own end }
    var Lines := Text.Split([#10]);
    var Changed := False;
    for var Other := Index to High(PendingEdits) do
    begin
      var Line0 := PendingEdits[Other].Line0;
      if not Wanted[Other] or not SameText(PendingEdits[Other].FileName, FileName) or (Line0 > High(Lines)) then
        Continue;
      var Line := Lines[Line0].TrimRight([#13]);
      if Line <> PendingEdits[Other].OldText then
        Continue;
      var LineEnd := Copy(Lines[Line0], Length(Line) + 1, MaxInt);
      { a line taken out (Replace in Forms' removed property) is marked for now: the indexes stay }
      Lines[Line0] := if PendingEdits[Other].NewText = DeletedLine then DeletedLine
        else PendingEdits[Other].NewText.Replace(#13#10, #10).Replace(#10, LineEnd + #10) + LineEnd;
      Changed := True;
      Inc(Result);
    end;
    if not Changed then
      Continue;
    var Kept: TArray<string> := nil;
    for var Line in Lines do
      if Line <> DeletedLine then
        Kept := Kept + [Line];
    WriteCurrent(Self, FileName, False, string.Join(#10, Kept), HasMark);
  end;
  Log(SRes(@SRefactorApplied, [Result]));
  DiscardPendingEdits;
end;

procedure TIdeShell.DiscardPendingEdits;
begin
  PendingEdits := nil;
  TermFiles := nil;
  PendingTree.RootNodes.Clear;
  PendingTree.Invalidate;
end;

procedure TIdeShell.PendingApplyClick(ASender: TObject);
begin
  ApplyPendingEdits;
end;

procedure TIdeShell.PendingNodeDblClick(ANode: TTreeNode);
begin
  if (ANode = nil) or (ANode.Parent = nil) or (ANode.Tag < 0) or (ANode.Tag > High(PendingEdits)) then
    Exit;
  var Edit := PendingEdits[ANode.Tag];
  RecordPlace;
  { a form's text: the component that has it }
  if Edit.Component <> '' then
  begin
    var Design := FormDesigner.OpenDesign(Edit.FileName);
    if Assigned(Design) and Assigned(Design.Surface.FindComponent(Edit.Component)) then
      Design.Designer.SelectComponent(Design.Surface.FindComponent(Edit.Component));
    Exit;
  end;
  var Editor := OpenFile(Edit.FileName);
  if Editor = nil then
    Exit;
  Editor.TextPosition := GetPosition(Max(Edit.Column, 1), Edit.Line0);
  Editor.SetFocus;
end;

{ a Pascal text with its comments and/or its strings' characters as spaces (the line breaks kept, so lines and
  columns stay): what GExperts' Grep searches when it skips them. A compiler directive (a brace and a dollar) is code. }
function MaskPascal(const AText: string; ASkipComments, ASkipStrings: Boolean): string;
begin
  var Masked := AText;
  var Index := 1;
  var Count := Length(AText);

  var Blank := procedure(AFrom, ATo: Integer; ASkip: Boolean)
    begin
      if ASkip then
        for var At := AFrom to Min(ATo, Count) do
          if not CharInSet(Masked[At], [#13, #10]) then
            Masked[At] := ' ';
    end;

  while Index <= Count do
  begin
    var Ch := AText[Index];

    if (Ch = '/') and (Index < Count) and (AText[Index + 1] = '/') then
    begin
      var Stop := Index;
      while (Stop <= Count) and not CharInSet(AText[Stop], [#13, #10]) do
        Inc(Stop);
      Blank(Index, Stop - 1, ASkipComments);
      Index := Stop;
      Continue;
    end;

    if (Ch = '{') and not ((Index < Count) and (AText[Index + 1] = '$')) and not IsBodyBrace(AText, Index) then
    begin
      var Stop := Pos('}', AText, Index + 1);
      if Stop = 0 then
        Stop := Count;
      Blank(Index, Stop, ASkipComments);
      Index := Stop + 1;
      Continue;
    end;

    if (Ch = '(') and (Index < Count) and (AText[Index + 1] = '*') then
    begin
      var Stop := Pos('*)', AText, Index + 2);
      Stop := if Stop = 0 then Count else Stop + 1;
      Blank(Index, Stop, ASkipComments);
      Index := Stop + 1;
      Continue;
    end;

    if Ch = '''' then
    begin
      var Stop := Index + 1;
      { ''' and a line break: a multi-line string to the line that starts with ''' }
      if (Copy(AText, Index, 3) = '''''''') and (Index + 3 <= Count) and CharInSet(AText[Index + 3], [#13, #10]) then
      begin
        var LineStart := Index + 3;
        if Copy(AText, LineStart, 2) = #13#10 then
          Inc(LineStart, 2)
        else
          Inc(LineStart);
        Stop := Count;
        while LineStart <= Count do
        begin
          var LineEnd := LineStart;
          while (LineEnd <= Count) and (AText[LineEnd] <> #10) do
            Inc(LineEnd);
          var LineText := Copy(AText, LineStart, LineEnd - LineStart);
          if TrimLeft(LineText).StartsWith('''''''') then
          begin
            Stop := LineStart + Length(LineText) - Length(TrimLeft(LineText)) + 2;
            Break;
          end;
          LineStart := LineEnd + 1;
        end;
      end
      else
      begin
        while Stop <= Count do
        begin
          if AText[Stop] = '''' then
          begin
            if (Stop < Count) and (AText[Stop + 1] = '''') then
            begin
              Inc(Stop, 2);
              Continue;
            end;
            Break;
          end;
          if CharInSet(AText[Stop], [#13, #10]) then
          begin
            Dec(Stop);
            Break;
          end;
          Inc(Stop);
        end;
      end;
      Blank(Index, Stop, ASkipStrings);
      Index := Stop + 1;
      Continue;
    end;

    Inc(Index);
  end;

  Result := Masked;
end;

function IsPascalFile(const AFileName: string): Boolean;
begin
  var Extension := LowerCase(ExtractFileExt(AFileName));
  Result := (Extension = '.pas') or (Extension = '.fpr') or (Extension = '.dpr') or (Extension = '.fpk') or
    (Extension = '.dpk') or (Extension = '.inc');
end;

function TIdeShell.FindInFiles(const AText, AMasks, AFolder: string; ACaseSensitive: Boolean; ARegex: Boolean;
  ASkipComments: Boolean; ASkipStrings: Boolean; AWholeWord: Boolean; AFollowIgnore: Boolean; ASubfolders: Boolean): Integer;
var
  Masked: TDictionary<string, TArray<string>>;

  procedure Add(const AFileName: string; ALine, AColumn: Integer; const ALineText, ANeedle: string);
  begin
    var Found := Default(TDiagnostic);
    Found.FileName := AFileName;
    Found.Line := ALine;
    Found.Column := AColumn;
    Found.Message := Trim(ALineText);
    FoundAt := FoundAt + [Found];
    FoundNeedles := FoundNeedles + [ANeedle];
  end;

  { the lines of a file with its comments or strings blanked (the Pascal files, those options on); nil: as it is }
  function MaskedLines(const AFileName: string): TArray<string>;
  begin
    Result := nil;
    if not (ASkipComments or ASkipStrings) or not IsPascalFile(AFileName) then
      Exit;
    if not Masked.TryGetValue(AFileName, Result) then
    begin
      Result := MaskPascal(UnitText(AFileName), ASkipComments, ASkipStrings).Split([#10]);
      Masked.Add(AFileName, Result);
    end;
  end;

  { one text searched line by line here (an editor's unsaved text; every file without the engine) }
  procedure SearchText(const AFileName, AText_: string);
  begin
    var Lines := AText_.Split([#10]);
    var SearchedLines := MaskedLines(AFileName);
    for var LineIndex := 0 to High(Lines) do
    begin
      var Line := Lines[LineIndex].TrimRight([#13]);
      var Searched := Line;
      if LineIndex <= High(SearchedLines) then
        Searched := SearchedLines[LineIndex].TrimRight([#13]);
      var Pattern := AText;
      var AsRegex := ARegex;
      if AWholeWord then
      begin
        Pattern := WholeWordPattern(AText, ARegex);
        AsRegex := True;
      end;
      var At := FoundIn(Searched, Pattern, ACaseSensitive, AsRegex);
      if At > 0 then
      begin
        { a pattern: what it matched is what is marked }
        var Needle := AText;
        if AsRegex then
          if ACaseSensitive then
            Needle := TRegEx.Match(Searched, Pattern).Value
          else
            Needle := TRegEx.Match(Searched, Pattern, [roIgnoreCase]).Value;
        Add(AFileName, LineIndex + 1, At, Line, Needle);
      end;
    end;
  end;

  { the file name matches one of AMasks (';'-separated; none: every file) }
  function MatchesAnyMask(const AName, AMaskList: string): Boolean;
  begin
    Result := Trim(AMaskList) = '';
    for var Mask in AMaskList.Split([';'], TStringSplitOptions.ExcludeEmpty) do
      if MatchesMask(AName, Trim(Mask)) then
        Exit(True);
  end;

  { compiler output (an out or lib folder below AFolder) and the files taken out of the project are not searched }
  function Searchable(const AFileName: string; const AExcluded: TArray<string>): Boolean;
  begin
    var Below := '\' + ExtractRelativePath(IncludeTrailingPathDelimiter(AFolder), AFileName);
    Result := (Pos('\out\', Below) = 0) and (Pos('\lib\', Below) = 0) and not IsListed(ExpandFileName(AFileName), AExcluded);
  end;

begin
  FoundAt := nil;
  FoundComponents := nil;
  FoundNeedles := nil;
  ClearSearchResults;
  if (AText = '') or not DirectoryExists(AFolder) then
    Exit(0);
  var Wrong := if ARegex then RegexError(AText) else '';
  if Wrong <> '' then
  begin
    Log(SRes(@SFindBadRegex, [Wrong]), okWarning);
    Exit(0);
  end;
  Masked := TDictionary<string, TArray<string>>.Create;
  try
    if not TRipGrep.Available then
      for var FileName in SearchFiles(AMasks, AFolder, ASubfolders) do
        SearchText(FileName, UnitText(FileName))
    else
    begin
      var Excluded := ProjectArea.ExcludedFiles(AFolder);
      { an editor's unsaved text is what is searched, not its file: those files here, the engine's lines of them dropped }
      var Buffers := TDictionary<string, TCodeEditor>.Create;
      var BufferPaths := TDictionary<string, string>.Create;
      var Hits := TList<TRipGrepHit>.Create;
      try
        for var Index := 0 to Tabs.PageCount - 1 do
          if (Tabs.Pages[Index].Hint <> '') and (Tabs.Pages[Index].ControlCount > 0) and
            (Tabs.Pages[Index].Controls[0] is TCodeEditor) and TCodeEditor(Tabs.Pages[Index].Controls[0]).Modified then
          begin
            Buffers.AddOrSetValue(LowerCase(ExpandFileName(Tabs.Pages[Index].Hint)), TCodeEditor(Tabs.Pages[Index].Controls[0]));
            BufferPaths.AddOrSetValue(LowerCase(ExpandFileName(Tabs.Pages[Index].Hint)), ExpandFileName(Tabs.Pages[Index].Hint));
          end;
        var Options := TRipGrepOptions.Default;
        Options.Root := ExcludeTrailingPathDelimiter(AFolder);
        Options.Pattern := AText;
        Options.CaseSensitive := ACaseSensitive;
        Options.UseRegex := ARegex;
        Options.WholeWord := AWholeWord;
        Options.Globs := AMasks;
        Options.NoIgnore := not AFollowIgnore;
        { the folder's own files only: one level }
        if not ASubfolders then
          Options.MaxDepth := 1;
        { the lines come on the engine's threads, one at a time: only collected there }
        var Count := TRipGrep.Search(Options,
          function(const AHit: TRipGrepHit): Boolean
          begin
            Hits.Add(AHit);
            Result := True;
          end);
        if Count < 0 then
          Log(SRes(@SFindEngineFailed, [TRipGrep.LastError]), okError)
        else if Count >= Options.MaxResults then
          Log(SRes(@SFindStoppedAt, [Options.MaxResults]), okWarning);
        { the engine's threads finish in any order: by file, then by line }
        Hits.Sort(TComparer<TRipGrepHit>.Construct(
          function(const ALeft, ARight: TRipGrepHit): Integer
          begin
            Result := CompareText(ALeft.Path, ARight.Path);
            if Result = 0 then
              Result := ALeft.LineNumber - ARight.LineNumber;
          end));
        for var Hit in Hits do
        begin
          if Buffers.ContainsKey(LowerCase(Hit.Path)) or not Searchable(Hit.Path, Excluded) then
            Continue;
          var Column := Hit.MatchStart;
          var SearchedLines := MaskedLines(Hit.Path);
          if (SearchedLines <> nil) and (Hit.LineNumber <= Length(SearchedLines)) then
          begin
            { the match in a comment or a string: blanked there - another on the line may be outside one }
            var Searched := SearchedLines[Hit.LineNumber - 1].TrimRight([#13]);
            if Copy(Searched, Hit.MatchStart, Hit.MatchEnd - Hit.MatchStart) <>
              Copy(Hit.Line, Hit.MatchStart, Hit.MatchEnd - Hit.MatchStart) then
            begin
              Column := FoundIn(Searched, AText, ACaseSensitive, ARegex);
              if Column = 0 then
                Continue;
            end;
          end;
          Add(Hit.Path, Hit.LineNumber, Column, Hit.Line, Copy(Hit.Line, Hit.MatchStart, Hit.MatchEnd - Hit.MatchStart));
        end;
        for var Buffer in Buffers do
          if Buffer.Key.StartsWith(LowerCase(IncludeTrailingPathDelimiter(ExpandFileName(AFolder)))) and
            (ASubfolders or SameText(ExtractFilePath(Buffer.Key), LowerCase(IncludeTrailingPathDelimiter(ExpandFileName(AFolder))))) and
            Searchable(Buffer.Key, Excluded) and MatchesAnyMask(ExtractFileName(Buffer.Key), AMasks) then
            SearchText(BufferPaths[Buffer.Key], Buffer.Value.Text);
      finally
        Hits.Free;
        BufferPaths.Free;
        Buffers.Free;
      end;
    end;
  finally
    Masked.Free;
  end;
  FillFindResults(AText, AFolder);
  Result := Length(FoundAt);

  { kept to show again (the newest first, ten of them) }
  var Run: TSearchRun;
  Run.Text := AText;
  Run.Masks := AMasks;
  Run.Folder := AFolder;
  Run.CaseSensitive := ACaseSensitive;
  Run.Regex := ARegex;
  Run.SkipComments := ASkipComments;
  Run.SkipStrings := ASkipStrings;
  Run.WholeWord := AWholeWord;
  Run.FollowIgnore := AFollowIgnore;
  Run.Subfolders := ASubfolders;
  Run.Found := FoundAt;
  Run.Needles := FoundNeedles;
  { the same search asked again replaces the earlier one, not a second entry. The same: its text, where it looked
    and how it was asked - one that leaves comments out is another search than the one that reads them }
  var Kept: TArray<TSearchRun> := nil;
  for var Earlier in SearchRuns do
  begin
    var SameSearch := SameText(Earlier.Text, Run.Text) and SameText(Earlier.Masks, Run.Masks) and
      SameText(Earlier.Folder, Run.Folder) and (Earlier.CaseSensitive = Run.CaseSensitive) and (Earlier.Regex = Run.Regex) and
      (Earlier.SkipComments = Run.SkipComments) and (Earlier.SkipStrings = Run.SkipStrings) and
      (Earlier.WholeWord = Run.WholeWord) and (Earlier.FollowIgnore = Run.FollowIgnore) and
      (Earlier.Subfolders = Run.Subfolders);
    if not SameSearch then
      Kept := Kept + [Earlier];
  end;
  SearchRuns := [Run] + Copy(Kept, 0, 9);
  ShownRun := 0;

  ShowBottomPanel('search');
end;

function TIdeShell.SearchRunHandler(AIndex: Integer): TMenuClickEvent;
begin
  Result := procedure(ASender: TObject)
    begin
      ShowSearchRun(AIndex);
    end;
end;

procedure TIdeShell.ShowSearchRun(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > High(SearchRuns)) then
    Exit;
  FoundAt := SearchRuns[AIndex].Found;
  FoundNeedles := SearchRuns[AIndex].Needles;
  ShownRun := AIndex;
  FoundComponents := nil;
  FillFindResults(SearchRuns[AIndex].Text, SearchRuns[AIndex].Folder);
  ShowBottomPanel('search');
end;

procedure TIdeShell.BuildSearchTools(AParent: TWinControl);

  function Tool(const AIcon, AHint: string; ATag: Integer; AAction: TProc): TToolItem;
  begin
    Result := SearchTools.AddButton(AIcon, AAction);
    Result.Hint := AHint;
    Result.Tag := ATag;
    Result.OnUpdate := SearchToolUpdate;
  end;

begin
  SearchTools := TToolBar.Create(Self);
  SearchTools.Name := 'SearchTools';
  SearchTools.Parent := AParent;
  SearchTools.Align := alTop;
  SearchTools.Height := MulDiv(30, CurrentPPI, 96);
  SearchTools.ShowHint := True;
  Tool('arrow-up', SRes(@SSearchPrevious), 1, procedure begin SearchStep(-1); end);
  Tool('arrow-down', SRes(@SSearchNext), 2, procedure begin SearchStep(1); end);
  SearchTools.AddSeparator;
  Tool('refresh', SRes(@SSearchRerun), 3, procedure begin SearchRerun; end);
  Tool('history', SRes(@SSearchEarlier), 4, procedure begin SearchEarlierMenu; end);
  SearchTools.AddSeparator;
  Tool('copy', SRes(@SMenuCopyAll), 5, procedure begin ListCopyAll(SearchResults); end);
  Tool('file-save', SRes(@SMenuSaveList), 6, procedure begin ListSaveLines(SearchResults); end);
  Tool('trash', SRes(@SMenuClearList), 7, procedure begin SearchClear; end);
end;

procedure TIdeShell.SearchToolUpdate(ASender: TObject);
begin
  var Item := TToolItem(ASender);
  case Item.Tag of
    1, 2: Item.Enabled := Length(FoundAt) > 0;
    { only Find in Files' own rows can be asked again: its parameters are kept }
    3: Item.Enabled := (Length(ResultRows) > 0) and (ShownRun >= 0) and (ShownRun <= High(SearchRuns));
    4: Item.Enabled := Length(SearchRuns) > 0;
  else
    Item.Enabled := SearchResults.Items.Count > 0;
  end;
end;

procedure TIdeShell.SearchStep(ADirection: Integer);
begin
  var Count := SearchResults.Items.Count;
  if (Count = 0) or (Length(FoundAt) = 0) then
    Exit;
  { from the selected row (none: before the first, or after the last), round the end, past the headings }
  var Row := SearchResults.SelectedIndex;
  if Row < 0 then
    Row := if ADirection > 0 then -1 else Count;
  for var Tried := 1 to Count do
  begin
    Row := (Row + ADirection + Count) mod Count;
    if ResultFoundIndex(Row) >= 0 then
    begin
      SearchResults.SelectedIndex := Row;
      SearchResultDblClick(SearchResults, Row);
      Exit;
    end;
  end;
end;

procedure TIdeShell.SearchRerun;
begin
  if (ShownRun < 0) or (ShownRun > High(SearchRuns)) then
    Exit;
  var Run := SearchRuns[ShownRun];
  FindInFiles(Run.Text, Run.Masks, Run.Folder, Run.CaseSensitive, Run.Regex, Run.SkipComments, Run.SkipStrings,
    Run.WholeWord, Run.FollowIgnore, Run.Subfolders);
end;

procedure TIdeShell.SearchEarlierMenu;
begin
  FreeAndNil(SearchPopup);
  SearchPopup := TPopupMenu.Create(Self);
  for var RunIndex := 0 to High(SearchRuns) do
  begin
    var Item := SearchPopup.AddItem(Format('%s  (%d)', [SearchRuns[RunIndex].Text, Length(SearchRuns[RunIndex].Found)]),
      SearchRunHandler(RunIndex));
    Item.Checked := RunIndex = ShownRun;
  end;
  var At := SearchTools.ClientToScreen(Point(0, Round(SearchTools.Height)));
  SearchPopup.Popup(At.X, At.Y);
end;

procedure TIdeShell.SearchClear;
begin
  FoundAt := nil;
  FoundComponents := nil;
  ClearSearchResults;
end;

procedure TIdeShell.ListCopyAll(AList: TListBox);
begin
  var Lines: TArray<string> := nil;
  for var Index := 0 to AList.Items.Count - 1 do
    if not AList.Items[Index].IsGroupHeader then
      Lines := Lines + [AList.Items[Index].Caption];
  Vcl.Clipbrd.Clipboard.AsText := string.Join(sLineBreak, Lines);
end;

procedure TIdeShell.ListSaveLines(AList: TListBox);
begin
  var SaveDialog := Vcl.Base.Dialogs.TFileSaveDialog.Create(nil);
  try
    SaveDialog.DefaultExt := 'txt';
    SaveDialog.Filter := 'Text (*.txt)|*.txt';
    if not SaveDialog.Execute(Handle) then
      Exit;
    var Lines: TArray<string> := nil;
    for var Index := 0 to AList.Items.Count - 1 do
      if not AList.Items[Index].IsGroupHeader then
        Lines := Lines + [AList.Items[Index].Caption];
    TFile.WriteAllText(SaveDialog.FileName, string.Join(sLineBreak, Lines) + sLineBreak, TEncoding.UTF8);
  finally
    SaveDialog.Free;
  end;
end;

procedure TIdeShell.ClearSearchResults;
begin
  ResultRows := nil;
  FoundNeedles := nil;
  SearchResults.Items.Clear;
end;

function TIdeShell.ResultFoundIndex(ARow: Integer): Integer;
begin
  Result := ARow;
  if Length(ResultRows) > 0 then
    if (ARow >= 0) and (ARow <= High(ResultRows)) then
      Result := ResultRows[ARow]
    else
      Result := -1;
end;

procedure TIdeShell.FillFindResults(const AText, AFolder: string);
begin
  ResultRows := nil;
  SearchResults.Items.Clear;
  var Root := IncludeTrailingPathDelimiter(AFolder);
  var Files := 0;
  for var Index := 0 to High(FoundAt) do
    if (Index = 0) or not SameText(FoundAt[Index].FileName, FoundAt[Index - 1].FileName) then
      Inc(Files);
  { the summary, then each file: its name and how many, its matches below }
  var Rows: TArray<Integer> := [-1];
  SearchResults.Items.BeginUpdate;
  try
    { a heading is a thin divider's height unless it says its own }
    SearchResults.AddGroupHeader(SRes(@SFindSummary, [AText, Length(FoundAt), Files])).Height := 26;
    var Index := 0;
    while Index <= High(FoundAt) do
    begin
      var Last := Index;
      while (Last < High(FoundAt)) and SameText(FoundAt[Last + 1].FileName, FoundAt[Index].FileName) do
        Inc(Last);
      var Relative := ExtractRelativePath(Root, FoundAt[Index].FileName);
      SearchResults.AddGroupHeader(Format('%s  (%d)', [Relative, Last - Index + 1])).Height := 26;
      Rows := Rows + [-1];
      for var Hit := Index to Last do
      begin
        SearchResults.Items.Add(Format('%s(%d): %s', [Relative, FoundAt[Hit].Line, FoundAt[Hit].Message]));
        Rows := Rows + [Hit];
      end;
      Index := Last + 1;
    end;
  finally
    SearchResults.Items.EndUpdate;
  end;
  ResultRows := Rows;
end;

procedure TIdeShell.SearchResultDraw(ASender: TObject; ACanvas: TD2DCanvas; AIndex: Integer; const ARect: TRect;
  ASelected, AHover: Boolean; var AHandled: Boolean);
begin
  var Found := ResultFoundIndex(AIndex);
  if (Found < 0) or (Found > High(FoundAt)) or (Length(FoundNeedles) <> Length(FoundAt)) then
    Exit;
  AHandled := True;
  var Scale := SearchResults.CurrentPPI / 96;
  if ASelected then
  begin
    if SearchResults.Focused then
      ACanvas.FillRect(ARect, Theme('accent'), 0.5)
    else
      ACanvas.FillRect(ARect, Theme('accent'), 0.22);
  end
  else if AHover then
    ACanvas.FillRect(ARect, Theme('accent'), 0.12);
  ACanvas.SetFont(SearchResults.Font.Name, SearchResults.Font.Size, False);
  { the line number in a column of its own, right aligned, under the file's heading }
  var NumberRight := ARect.Left + Round(64 * Scale);
  ACanvas.DrawTextRect(Rect(ARect.Left + Round(16 * Scale), ARect.Top, NumberRight, ARect.Bottom),
    IntToStr(FoundAt[Found].Line), taRightJustify, Theme('text.secondary'), 1.0, 0);
  var TextRect := Rect(NumberRight + Round(10 * Scale), ARect.Top, ARect.Right - Round(6 * Scale), ARect.Bottom);
  var Accent: TColor := Theme('accent');
  var MarkBackground := Accent.Blend(Theme('bg'), 0.55);
  ACanvas.DrawTextRectHighlight(TextRect, FoundAt[Found].Message, taLeftJustify, Theme('text'), FoundNeedles[Found],
    Theme('text'), MarkBackground, 1.0, 0);
end;

procedure TIdeShell.SearchResultDblClick(ASender: TObject; AIndex: Integer);
begin
  { a row of Search Results to the result it shows (a heading shows none) }
  AIndex := ResultFoundIndex(AIndex);
  if (AIndex < 0) or (AIndex > High(FoundAt)) then
    Exit;
  RecordPlace;
  { a component Find in Forms found: its form in the designer, it selected }
  if (Length(FoundComponents) = Length(FoundAt)) and (FoundComponents[AIndex] <> '') then
  begin
    if Assigned(FormDesigner.OpenDesign(FoundAt[AIndex].FileName)) then
      ExecuteCommand('designer.select', '{"name":' + JsonQuote(FoundComponents[AIndex]) + '}');
    Exit;
  end;
  var Editor := OpenForPlace(FoundAt[AIndex].FileName);
  if Editor = nil then
    Exit;
  { the editor's columns count from 1, as Pos and the compiler's do }
  Editor.TextPosition := GetPosition(FoundAt[AIndex].Column, FoundAt[AIndex].Line - 1);
  Editor.SetFocus;
end;

procedure TIdeShell.FindInFilesDialog;
begin
  var Dialog := ModalDialog(PlainCaption(SRes(@SCmdSearchFindInFiles)), dsMedium);
  try
    var TextLabel := TLabel.Create(Dialog);
    TextLabel.Parent := Dialog;
    TextLabel.Caption := SRes(@SFindText);
    { the text box keeps what was looked for before (its list) }
    var Text := TComboBox.Create(Dialog);
    Text.Parent := Dialog;
    { typed in, or one of the earlier texts (the box's default is a list only) }
    Text.Style := cbsDropDown;
    for var Run in SearchRuns do
      if Text.Items.IndexOf(Run.Text) < 0 then
        Text.Items.Add(Run.Text);
    { the word at the caret to start with, as Delphi }
    if Assigned(ActiveEditor) then
      Text.Text := ActiveEditor.WordAtCursor;
    var MaskLabel := TLabel.Create(Dialog);
    MaskLabel.Parent := Dialog;
    MaskLabel.Caption := SRes(@SFindMask);
    var Masks := TEdit.Create(Dialog);
    Masks.Parent := Dialog;
    Masks.Text := '*.pas;*.fpr;*.dpr;*.form';
    { where (Delphi's Search in directories): the file explorer's folder or the project's to start with, the folders
      searched before in its list, '...' picks one }
    var FolderLabel := TLabel.Create(Dialog);
    FolderLabel.Parent := Dialog;
    FolderLabel.Caption := SRes(@SFindFolder);
    var Start := if FindInFilesFolder <> '' then FindInFilesFolder else FFolder;
    { a full path (a project opened by a relative one); no project: empty, not the current folder }
    if Start <> '' then
      Start := ExpandFileName(Start);
    var Folder: TButtonEdit := nil;
    Folder := NewBrowseEdit(Dialog, Dialog, Start, procedure
      begin
        var FolderDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
        try
          FolderDialog.Options := [fdoPickFolders];
          if DirectoryExists(Folder.Text) then
            FolderDialog.InitialDir := Folder.Text;
          if FolderDialog.Execute(Dialog.Handle) then
            Folder.Text := FolderDialog.FileName;
        finally
          FolderDialog.Free;
        end;
      end);
    var Subfolders := TCheckBox.Create(Dialog);
    Subfolders.Parent := Dialog;
    Subfolders.Caption := SRes(@SFindSubfolders);
    Subfolders.Checked := True;
    var CaseSensitive := TCheckBox.Create(Dialog);
    CaseSensitive.Parent := Dialog;
    CaseSensitive.Caption := SRes(@SFindCase);
    var Regex := TCheckBox.Create(Dialog);
    Regex.Parent := Dialog;
    Regex.Caption := SRes(@SFindRegex);
    { GExperts' Grep: the Pascal files' comments and strings left out }
    var SkipComments := TCheckBox.Create(Dialog);
    SkipComments.Parent := Dialog;
    SkipComments.Caption := SRes(@SFindSkipComments);
    var SkipStrings := TCheckBox.Create(Dialog);
    SkipStrings.Parent := Dialog;
    SkipStrings.Caption := SRes(@SFindSkipStrings);
    var WholeWord := TCheckBox.Create(Dialog);
    WholeWord.Parent := Dialog;
    WholeWord.Caption := SRes(@SFindWholeWord);
    { the files .gitignore leaves out are not searched (the engine's walk); off: every file }
    var FollowIgnore := TCheckBox.Create(Dialog);
    FollowIgnore.Parent := Dialog;
    FollowIgnore.Caption := SRes(@SFindFollowIgnore);
    FollowIgnore.Checked := True;
    FollowIgnore.Visible := TRipGrep.Available;
    var Replacing := TCheckBox.Create(Dialog);
    Replacing.Parent := Dialog;
    Replacing.Caption := SRes(@SFindReplaceWith);
    var Replacement := TEdit.Create(Dialog);
    Replacement.Parent := Dialog;
    Dialog.ActiveControl := Text;
    DialogButtons(Dialog);
    { the medium width, as high as its rows (the options more than the medium height holds) }
    Dialog.ClientHeight := ArrangeRows(Dialog, 16, 16, Dialog.ClientWidth - 32, 0, []) + 16 + 44;
    if Dialog.ShowModal <> mrOk then
      Exit;
    var Where := ExcludeTrailingPathDelimiter(Trim(Folder.Text));
    if not DirectoryExists(Where) then
    begin
      Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SFindNoFolder), [Where]));
      Exit;
    end;
    if Replacing.Checked then
      ReplaceInFiles(Text.Text, Replacement.Text, Masks.Text, Where, CaseSensitive.Checked, Regex.Checked, SkipComments.Checked,
        SkipStrings.Checked, WholeWord.Checked, FollowIgnore.Checked, Subfolders.Checked)
    else
      FindInFiles(Text.Text, Masks.Text, Where, CaseSensitive.Checked, Regex.Checked, SkipComments.Checked,
        SkipStrings.Checked, WholeWord.Checked, FollowIgnore.Checked, Subfolders.Checked);
  finally
    Dialog.Free;
  end;
end;

function TIdeShell.CheckSpelling(const AFolder: string): Integer;
begin
  Result := 0;
  FoundAt := nil;
  FoundComponents := nil;
  ClearSearchResults;
  var Spell := Diagnostics.Spell;
  if not Spell.Available then
  begin
    Log(SRes(@SSpellUnavailable, [Spell.Languages]));
    Exit;
  end;
  for var FileName in SearchFiles('*.pas;*.fpr;*.fpk;*.dpr;*.dpk;*.inc;*.form;*.md;*.txt', AFolder) do
  begin
    var Kind: TSpellKind;
    if not SpellKindOf(FileName, Kind) then
      Continue;
    var Lines := UnitText(FileName).Replace(#13, '').Split([#10]);
    for var Word in Spell.Check(Lines, Kind) do
    begin
      var Found := Default(TDiagnostic);
      Found.FileName := FileName;
      Found.Line := Word.Line0 + 1;
      Found.Column := Word.Column0 + 1;
      Found.Message := Word.Text;
      FoundAt := FoundAt + [Found];
      var Suggested := Spell.Suggestions(Word.Text, 3);
      var Shown := Format('%s(%d): %s', [ExtractRelativePath(IncludeTrailingPathDelimiter(AFolder), FileName), Word.Line0 + 1,
        Word.Text]);
      if Length(Suggested) > 0 then
        Shown := Shown + '  -> ' + string.Join(', ', Suggested);
      SearchResults.Items.Add(Shown);
      Inc(Result);
    end;
  end;
  Log(SRes(@SSpellFound, [Result]));
  ShowBottomPanel('search');
end;

function TIdeShell.FormSearchFiles(AScope: Integer; const AFolder: string): TArray<string>;
begin
  Result := nil;
  case AScope of
    0:
      if FFolder <> '' then
        Result := SearchFiles('*.form', FFolder);
    1:
      for var Project in (if Length(ProjectArea.GroupProjects) > 0 then ProjectArea.GroupProjects else [FFolder]) do
        if Project <> '' then
          Result := Result + SearchFiles('*.form', Project);
    2:
      for var Open in FormDesigner.Designs do
        Result := Result + [Open.FileName];
    3:
      if DirectoryExists(AFolder) then
        Result := SearchFiles('*.form', AFolder);
  end;
end;

function TIdeShell.SourceSearchFiles(AScope: Integer; const AFolder: string): TArray<string>;
begin
  Result := nil;
  var Masks := '*.pas;*.fpr;*.fpk;*.dpr;*.dpk';
  case AScope of
    0:
      if FFolder <> '' then
        Result := SearchFiles(Masks, FFolder);
    1:
      for var Project in (if Length(ProjectArea.GroupProjects) > 0 then ProjectArea.GroupProjects else [FFolder]) do
        if Project <> '' then
          Result := Result + SearchFiles(Masks, Project);
    2:
      for var Index := 0 to Tabs.PageCount - 1 do
      begin
        var Extension := LowerCase(ExtractFileExt(Tabs.Pages[Index].Hint));
        if (Extension = '.pas') or (Extension = '.fpr') or (Extension = '.dpr') or (Extension = '.fpk') or (Extension = '.dpk') then
          Result := Result + [Tabs.Pages[Index].Hint];
      end;
    3:
      if DirectoryExists(AFolder) then
        Result := SearchFiles(Masks, AFolder);
  end;
end;

function TIdeShell.StructuralFind(const APattern: string; const AFiles: TArray<string>): Integer;
begin
  FoundAt := nil;
  FoundComponents := nil;
  ClearSearchResults;
  var Pattern: TStructPattern := nil;
  try
    Pattern := TStructPattern.Create(APattern);
  except
    on E: EStructPattern do
    begin
      Log(SRes(@SStructBadPattern, [E.Message]), okWarning);
      Exit(-1);
    end;
  end;
  try
    for var FileName in AFiles do
    begin
      var Text := UnitText(FileName).Replace(#13, '');
      for var Hit in Pattern.Find(Text) do
      begin
        var Found := Default(TDiagnostic);
        Found.FileName := FileName;
        Found.Line := Hit.Line;
        Found.Column := Hit.Column;
        { the code found on one line, its spacing as one space }
        Found.Message := TRegEx.Replace(Pattern.MatchedText(Hit), '\s+', ' ');
        FoundAt := FoundAt + [Found];
        SearchResults.Items.Add(Format('%s(%d): %s', [if FFolder <> '' then ExtractRelativePath(IncludeTrailingPathDelimiter(FFolder),
          FileName) else FileName, Hit.Line, Found.Message]));
      end;
    end;
  finally
    Pattern.Free;
  end;
  Result := Length(FoundAt);
  Log(SRes(@SStructFound, [Result]));
  ShowBottomPanel('search');
end;

function TIdeShell.StructuralReplacePreview(const APattern, ATemplate: string; const AFiles: TArray<string>): Integer;
begin
  var Pattern: TStructPattern := nil;
  try
    Pattern := TStructPattern.Create(APattern);
  except
    on E: EStructPattern do
    begin
      Log(SRes(@SStructBadPattern, [E.Message]), okWarning);
      Exit(-1);
    end;
  end;
  var Buffer := TFormEditBuffer.Create;
  try
    var Shell := Self;
    Buffer.ReadText := function(AFileName: string): string
      begin
        Result := Shell.UnitText(AFileName);
      end;
    for var FileName in AFiles do
      StructReplaceInFile(Buffer, FileName, Pattern, ATemplate);
    var Edits := Buffer.Edits;
    ShowPendingEdits(Edits, FFolder);
    Result := Length(Edits);
  finally
    Buffer.Free;
    Pattern.Free;
  end;
end;

const
  { Structural Search's ready-made patterns: the pattern, its replacement }
  StructExamples: array[0..4, 0..1] of string = (
    ('$X$.Free; $X$ := nil;', 'FreeAndNil($X$);'),
    ('if Assigned($X$) then $X$.Free;', '$X$.Free;'),
    ('if $C$ then Result := True else Result := False;', 'Result := $C$;'),
    ('if $C$ = True then', 'if $C$ then'),
    ('$X$ := $X$ + 1;', 'Inc($X$);'));

procedure TIdeShell.StructuralSearchDialog(AReplace: Boolean);
begin
  var Caption := PlainCaption(SRes(if AReplace then @SCmdSearchStructuralReplace else @SCmdSearchStructuralSearch));
  var Dialog := ModalDialog(Caption, dsMedium);
  try
    var LabelAt := procedure(const ACaption: string)
      begin
        var Caption_ := TLabel.Create(Dialog);
        Caption_.Parent := Dialog;
        Caption_.Caption := ACaption;
      end;
    LabelAt(SRes(@SStructSaved));
    { the list: none, the ready-made patterns, then the user's (Options.StructPatterns) }
    var UserPatterns := StructSavedFromJson(Options.StructPatterns);
    var Saved := TComboBox.Create(Dialog);
    Saved.Parent := Dialog;
    var FillSaved := procedure
      begin
        Saved.Items.Clear;
        Saved.Items.Add('');
        for var Index := 0 to High(StructExamples) do
          Saved.Items.Add(StructExamples[Index, 0] + '  =>  ' + StructExamples[Index, 1]);
        for var User in UserPatterns do
          Saved.Items.Add((if User.Inspection then '[!] ' else '') + User.Pattern +
            (if User.Replacement <> '' then '  =>  ' + User.Replacement else ''));
        Saved.ItemIndex := 0;
      end;
    FillSaved();
    LabelAt(SRes(@SStructPattern));
    var PatternBox := TEdit.Create(Dialog);
    PatternBox.Parent := Dialog;
    var WithBox: TEdit := nil;
    if AReplace then
    begin
      LabelAt(SRes(@SStructReplacement));
      WithBox := TEdit.Create(Dialog);
      WithBox.Parent := Dialog;
    end;
    var AsInspection := TCheckBox.Create(Dialog);
    AsInspection.Parent := Dialog;
    AsInspection.Caption := SRes(@SStructAsInspection);
    Saved.OnChange := ToolButtonHandler(procedure
      begin
        var Index := Saved.ItemIndex - 1;
        if Index < 0 then
          Exit;
        if Index <= High(StructExamples) then
        begin
          PatternBox.Text := StructExamples[Index, 0];
          if Assigned(WithBox) then
            WithBox.Text := StructExamples[Index, 1];
          AsInspection.Checked := False;
          Exit;
        end;
        Dec(Index, Length(StructExamples));
        if Index > High(UserPatterns) then
          Exit;
        PatternBox.Text := UserPatterns[Index].Pattern;
        if Assigned(WithBox) then
          WithBox.Text := UserPatterns[Index].Replacement;
        AsInspection.Checked := UserPatterns[Index].Inspection;
      end);
    var KeepPatterns := procedure
      begin
        Options.StructPatterns := StructSavedToJson(UserPatterns);
        Settings.SaveOptions;
        Diagnostics.ShowDiagnostics;
      end;
    var PatternButton := procedure(const ACaption: string; const AAction: TProc)
      begin
        var Button := TButton.Create(Dialog);
        Button.Parent := Dialog;
        Button.Caption := ACaption;
        Button.OnClick := ToolButtonHandler(AAction);
      end;
    { save: the pattern (its replacement, whether an inspection) in place of a saved one with the same pattern }
    PatternButton(SRes(@SStructSave), procedure
      begin
        var Pattern := Trim(PatternBox.Text);
        if Pattern = '' then
          Exit;
        var Item := Default(TStructSaved);
        Item.Pattern := Pattern;
        Item.Replacement := if Assigned(WithBox) then WithBox.Text else '';
        Item.Inspection := AsInspection.Checked;
        var Placed := False;
        for var Index := 0 to High(UserPatterns) do
          if UserPatterns[Index].Pattern = Pattern then
          begin
            if not Assigned(WithBox) then
              Item.Replacement := UserPatterns[Index].Replacement;
            UserPatterns[Index] := Item;
            Placed := True;
          end;
        if not Placed then
          UserPatterns := UserPatterns + [Item];
        KeepPatterns();
        FillSaved();
      end);
    PatternButton(SRes(@SStructDelete), procedure
      begin
        var Index := Saved.ItemIndex - 1 - Length(StructExamples);
        if (Index < 0) or (Index > High(UserPatterns)) then
          Exit;
        Delete(UserPatterns, Index, 1);
        KeepPatterns();
        FillSaved();
      end);
    PatternButton(SRes(@SStructImport), procedure
      begin
        var OpenDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
        try
          OpenDialog.Filter := 'Patterns (*.lumipatterns)|*.lumipatterns';
          if not OpenDialog.Execute(Dialog.Handle) then
            Exit;
          for var Item in StructSavedFromJson(TFile.ReadAllText(OpenDialog.FileName, TEncoding.UTF8)) do
          begin
            var Known := False;
            for var Have in UserPatterns do
              Known := Known or (Have.Pattern = Item.Pattern);
            if not Known then
              UserPatterns := UserPatterns + [Item];
          end;
          KeepPatterns();
          FillSaved();
        finally
          OpenDialog.Free;
        end;
      end);
    PatternButton(SRes(@SStructExport), procedure
      begin
        var SaveDialog := Vcl.Base.Dialogs.TFileSaveDialog.Create(nil);
        try
          SaveDialog.DefaultExt := 'lumipatterns';
          SaveDialog.Filter := 'Patterns (*.lumipatterns)|*.lumipatterns';
          if SaveDialog.Execute(Dialog.Handle) then
            TFile.WriteAllText(SaveDialog.FileName, StructSavedToJson(UserPatterns), TEncoding.UTF8);
        finally
          SaveDialog.Free;
        end;
      end);
    LabelAt(SRes(@SFormFindScope));
    var Scope := TComboBox.Create(Dialog);
    Scope.Parent := Dialog;
    for var Item in [SRes(@SFormFindScopeProject), SRes(@SFormFindScopeGroup), SRes(@SFormFindScopeOpen),
      SRes(@SFormFindScopeFolder)] do
      Scope.Items.Add(Item);
    Scope.ItemIndex := 0;
    var Folder := TEdit.Create(Dialog);
    Folder.Parent := Dialog;
    Folder.Text := if FindInFilesFolder <> '' then FindInFilesFolder else FFolder;
    Dialog.ActiveControl := PatternBox;
    DialogButtons(Dialog);
    ArrangeDialog(Dialog, []);
    if (Dialog.ShowModal <> mrOk) or (Trim(PatternBox.Text) = '') then
      Exit;
    var Files := SourceSearchFiles(Max(0, Scope.ItemIndex), Trim(Folder.Text));
    if AReplace then
      StructuralReplacePreview(PatternBox.Text, WithBox.Text, Files)
    else
      StructuralFind(PatternBox.Text, Files);
  finally
    Dialog.Free;
  end;
end;

{ a class registered for forms by its name (nil none) }
function FormClassNamed(const AName: string): TClass;
begin
  for var Registered in RegisteredFormClasses do
    if SameText(Registered.ClassName, AName) then
      Exit(Registered);
  Result := nil;
end;

function TIdeShell.FindInForms(const AQuery: TFormQuery; const AFiles: TArray<string>): TArray<TFormHit>;
begin
  Result := nil;
  FoundAt := nil;
  FoundComponents := nil;
  ClearSearchResults;
  var IsClass: TFormClassTest := function(const AClass, AWanted: string): Boolean
    begin
      var Found := FormClassNamed(AClass);
      var Wanted := FormClassNamed(AWanted);
      Result := Assigned(Found) and Assigned(Wanted) and Found.InheritsFrom(Wanted);
    end;
  for var FileName in AFiles do
    for var Hit in FindInFormLines(FileName, UnitText(FileName).Replace(#13, '').Split([#10]), AQuery, IsClass) do
    begin
      Result := Result + [Hit];
      var Found := Default(TDiagnostic);
      Found.FileName := Hit.FileName;
      Found.Line := Hit.Line0 + 1;
      Found.Column := 1;
      Found.Message := Hit.Component;
      FoundAt := FoundAt + [Found];
      FoundComponents := FoundComponents + [Hit.Component];
      var Shown := Format('%s(%d): %s: %s', [if FFolder <> '' then ExtractRelativePath(IncludeTrailingPathDelimiter(FFolder),
        Hit.FileName) else Hit.FileName, Hit.Line0 + 1, Hit.Component, Hit.ClassName]);
      if Hit.PropertyName <> '' then
        Shown := Shown + '  ' + Hit.PropertyName + ' = ' + Hit.Value;
      SearchResults.Items.Add(Shown);
    end;
  Log(SRes(@SFormFound, [Length(Result)]));
  ShowBottomPanel('search');
end;

function TIdeShell.ReplaceInFormsPreview(const AHits: TArray<TFormHit>; const AReplace: TFormReplace;
  const AFiles: TArray<string>): Integer;
begin
  var Buffer := TFormEditBuffer.Create;
  var Names := TStringList.Create;
  try
    var Shell := Self;
    Buffer.ReadText := function(AFileName: string): string
      begin
        Result := Shell.UnitText(AFileName);
      end;
    var ClassUnit: TFormClassUnit := function(const AClass: string): string
      begin
        var Found := FormClassNamed(AClass);
        Result := if Assigned(Found) then Found.UnitName else '';
      end;
    { a class not registered: its properties not known, nothing left out }
    var ClassHas: TFormClassHas := function(const AClass, AProperty: string): Boolean
      begin
        var Found := FormClassNamed(AClass);
        Result := (Found = nil) or (GetPropInfo(Found, AProperty) <> nil);
      end;
    ReplaceInForms(Buffer, AHits, AReplace, AFiles, ClassUnit, ClassHas, Names);
    var Edits := Buffer.Edits;
    ShowPendingEdits(Edits, FFolder);
    Result := Length(Edits);
  finally
    Names.Free;
    Buffer.Free;
  end;
end;

procedure TIdeShell.FindInFormsDialog(AReplace: Boolean);
begin
  var Caption := PlainCaption(SRes(if AReplace then @SCmdSearchReplaceInForms else @SCmdSearchFindInForms));
  var Dialog := ModalDialog(Caption, dsMedium);
  try
    var Row := function(const ACaption: string): TEdit
      begin
        var Caption_ := TLabel.Create(Dialog);
        Caption_.Parent := Dialog;
        Caption_.Caption := ACaption;
        Result := TEdit.Create(Dialog);
        Result.Parent := Dialog;
      end;
    var ComboAt := function(const AItems: array of string): TComboBox
      begin
        Result := TComboBox.Create(Dialog);
        Result.Parent := Dialog;
        for var Item in AItems do
          Result.Items.Add(Item);
        Result.ItemIndex := 0;
      end;
    var ClassBox := Row(SRes(@SFormFindClass));
    var Descendants := TCheckBox.Create(Dialog);
    Descendants.Parent := Dialog;
    Descendants.Caption := SRes(@SFormFindDescendants);
    { the selected component's class to start with }
    if Assigned(FormDesigner.ActiveDesign) and (InspectedCount = 1) and Assigned(Inspector.Component) then
      ClassBox.Text := Inspector.Component.ClassName;
    var NameBox := Row(SRes(@SFormFindName));
    var PropertyBox := Row(SRes(@SFormFindProperty));
    var ValueBox := Row(SRes(@SFormFindValue));
    var ModeLabel := TLabel.Create(Dialog);
    ModeLabel.Parent := Dialog;
    ModeLabel.Caption := SRes(@SFormFindMode);
    var Mode := ComboAt([SRes(@SFormFindModeContains), SRes(@SFormFindModeWhole), SRes(@SFormFindModeRegex)]);
    var CaseSensitive := TCheckBox.Create(Dialog);
    CaseSensitive.Parent := Dialog;
    CaseSensitive.Caption := SRes(@SFindCase);
    var ScopeLabel := TLabel.Create(Dialog);
    ScopeLabel.Parent := Dialog;
    ScopeLabel.Caption := SRes(@SFormFindScope);
    var Scope := ComboAt([SRes(@SFormFindScopeProject), SRes(@SFormFindScopeGroup), SRes(@SFormFindScopeOpen),
      SRes(@SFormFindScopeFolder)]);
    var Folder := TEdit.Create(Dialog);
    Folder.Parent := Dialog;
    Folder.Text := if FindInFilesFolder <> '' then FindInFilesFolder else FFolder;
    var Action: TComboBox := nil;
    var WithBox: TEdit := nil;
    if AReplace then
    begin
      var ActionLabel := TLabel.Create(Dialog);
      ActionLabel.Parent := Dialog;
      ActionLabel.Caption := SRes(@SFormReplaceAction);
      Action := ComboAt([SRes(@SFormReplaceSet), SRes(@SFormReplaceRemove), SRes(@SFormReplaceClass),
        SRes(@SFormReplaceRename)]);
      WithBox := Row(SRes(@SFormReplaceWith));
    end;
    Dialog.ActiveControl := ClassBox;
    DialogButtons(Dialog);
    ArrangeDialog(Dialog, []);
    if Dialog.ShowModal <> mrOk then
      Exit;
    var Query := Default(TFormQuery);
    Query.ClassName := Trim(ClassBox.Text);
    Query.Descendants := Descendants.Checked;
    Query.NamePattern := Trim(NameBox.Text);
    Query.PropertyName := Trim(PropertyBox.Text);
    Query.Value := ValueBox.Text;
    Query.Mode := TFormValueMode(Max(0, Mode.ItemIndex));
    Query.CaseSensitive := CaseSensitive.Checked;
    var Files := FormSearchFiles(Max(0, Scope.ItemIndex), Trim(Folder.Text));
    var Hits := FindInForms(Query, Files);
    if not AReplace or (Length(Hits) = 0) then
      Exit;
    var Replace := Default(TFormReplace);
    Replace.Kind := TFormReplaceKind(Max(0, Action.ItemIndex));
    Replace.PropertyName := Query.PropertyName;
    Replace.Value := WithBox.Text;
    Replace.NewClass := Trim(WithBox.Text);
    Replace.FromPattern := if Query.NamePattern <> '' then Query.NamePattern else '*';
    Replace.ToPattern := Trim(WithBox.Text);
    { what each needs: a property to set or remove, a class, a name pattern }
    if ((Replace.Kind in [frSetProperty, frRemoveProperty]) and (Replace.PropertyName = '')) or
      ((Replace.Kind = frReplaceClass) and not IsValidIdent(Replace.NewClass)) or
      ((Replace.Kind = frRename) and (Replace.ToPattern = '')) then
      Exit;
    { the other forms of the scope may name a renamed component }
    ReplaceInFormsPreview(Hits, Replace, Files);
  finally
    Dialog.Free;
  end;
end;

{ the language of a file (its extension), -1 none of them }
function SourceLanguageOf(const AFileName: string): Integer;
begin
  Result := -1;
  var Extension := LowerCase(ExtractFileExt(AFileName));
  if Extension = '' then
    Exit;
  for var Index := 0 to High(SourceLanguageFiles) do
    if Pos(Extension + '.', SourceLanguageFiles[Index]) > 0 then
      Exit(Index);
end;

{ a language's tab width and tab character in Options.LanguageTabs; False when it has none of its own }
function LanguageTabsOf(const AList, ALanguage: string; out AWidth: Integer; out AUseTabs: Boolean): Boolean;
begin
  Result := False;
  AWidth := 0;
  AUseTabs := False;
  for var Item in AList.Split([';'], TStringSplitOptions.ExcludeEmpty) do
  begin
    var Parts := Item.Split(['=', ',']);
    if (Length(Parts) >= 3) and SameText(Trim(Parts[0]), ALanguage) then
    begin
      AWidth := EnsureRange(StrToIntDef(Trim(Parts[1]), 0), 1, 16);
      AUseTabs := SameText(Trim(Parts[2]), 'tabs');
      Exit(True);
    end;
  end;
end;

function TIdeShell.LeakReportWanted(const AFolder: string): Boolean;
begin
  Result := True;
  var ProjectFile := ProjectFileFor(AFolder);
  if not FileExists(ProjectFile) then
    Exit;
  var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
  if Doc = nil then
    Exit;
  try
    Result := not Doc.Contains('leakReport') or Doc.B['leakReport'];
  finally
    Doc.Free;
  end;
end;

procedure TIdeShell.WriteLeakReportWanted(const AFolder: string; AWanted: Boolean);
begin
  var ProjectFile := ProjectFileFor(AFolder);
  var Doc := ReadJsonFile(ProjectFile);
  try
    { on is the default: left out }
    if AWanted then
    begin
      if not Doc.Contains('leakReport') then
        Exit;
      Doc.Remove('leakReport');
    end
    else
      Doc.B['leakReport'] := False;
    WriteJsonFile(ProjectFile, Doc);
  finally
    Doc.Free;
  end;
end;

function TIdeShell.RecoveryText: string;
begin
  var List := TJsonArray.Create;
  var Root := JsonObjectOf(['files', List]);
  try
    for var Index := 0 to Tabs.PageCount - 1 do
    begin
      var Page := Tabs.Pages[Index];
      if (Page.Hint = '') or (Page.ControlCount = 0) or not (Page.Controls[0] is TCodeEditor) then
        Continue;
      var Editor := TCodeEditor(Page.Controls[0]);
      if Editor.Modified then
        List.Add(JsonObjectOf(['file', Page.Hint, 'text', Editor.Text]));
    end;
    for var Open in FormDesigner.Designs do
      if Open.Modified then
        List.Add(JsonObjectOf(['file', Open.FileName, 'text', FormDesigner.FormText(Open)]));
    Result := if List.Count = 0 then '' else Root.ToJSON(False);
  finally
    Root.Free;
  end;
end;

function TIdeShell.RecoveryFile: string;
begin
  Result := TPath.Combine(AutoRecoverFolder, 'recover-' + IntToStr(GetCurrentProcessId) + '.json');
end;

function TIdeShell.RecoveryInUse(const AFileName: string): Boolean;
begin
  Result := False;
  { recover.json, an earlier version's, has no process: 0 }
  var Id := StrToInt64Def(Copy(ChangeFileExt(ExtractFileName(AFileName), ''), Length('recover-') + 1, MaxInt), 0);
  for var Running in Runner.RunningPrograms do
    if (Running.Id = Id) and SameText(ExtractFileName(Running.FileName), ExtractFileName(ParamStr(0))) then
      Exit(True);
end;

procedure TIdeShell.SaveRecovery;
begin
  var Text := RecoveryText;
  if Text = '' then
  begin
    RemoveRecovery;
    Exit;
  end;
  try
    TAtomicFile.WriteAllText(RecoveryFile, Text, True);
  except
    on E: Exception do
      Log(E.Message, okError);
  end;
end;

procedure TIdeShell.RemoveRecovery;
begin
  if FileExists(RecoveryFile) then
    System.SysUtils.DeleteFile(RecoveryFile);
end;

function TIdeShell.RestoreRecovery(const AText: string): Integer;
begin
  Result := 0;
  var Root := ParseJsonObject(AText);
  if Root = nil then
    Exit;
  try
    var List := Root.A['files'];
    for var Index := 0 to List.Count - 1 do
    begin
      var FileName := List.O[Index].S['file'];
      var Text := List.O[Index].S['text'];
      if FileName = '' then
        Continue;
      try
        if SameText(ExtractFileExt(FileName), '.form') then
        begin
          if not FileExists(FileName) then
            Continue;
          var Design := FormDesigner.OpenDesign(FileName);
          if Design = nil then
            Continue;
          FormDesigner.RemakeDesign(Design, Text);
        end
        else
        begin
          var Editor := if FileExists(FileName) then OpenFile(FileName) else nil;
          if Editor = nil then
            Continue;
          ReplaceEditorText(Editor, Text);
          Editor.Modified := True;
        end;
      except
        { one that does not open: the others still come back }
        on E: Exception do
        begin
          Log(E.Message, okError);
          Continue;
        end;
      end;
      Log(SRes(@SLogRecovered, [FileName]));
      Inc(Result);
    end;
  finally
    Root.Free;
  end;
end;

procedure TIdeShell.OfferRecovery;
begin
  { no one to ask (an unattended run): the kept edits stay for the next start }
  if Vcl.Base.Forms.Application.Unattended then
    Exit;
  if not DirectoryExists(AutoRecoverFolder) then
    Exit;
  { the oldest first: of two texts kept of one file the later one stays }
  var Leftovers := autofree TStringList.Create;
  for var FileName in TDirectory.GetFiles(AutoRecoverFolder, 'recover*.json') do
    if not RecoveryInUse(FileName) then
      Leftovers.Add(FormatDateTime('yyyymmddhhnnsszzz', TFile.GetLastWriteTime(FileName)) + FileName);
  Leftovers.Sort;

  for var I := 0 to Leftovers.Count - 1 do
  begin
    var FileName := Copy(Leftovers[I], Length('yyyymmddhhnnsszzz') + 1, MaxInt);
    var Text := TFile.ReadAllText(FileName, TEncoding.UTF8);
    var Root := ParseJsonObject(Text);
    var Damaged := Root = nil;
    var Count := if Damaged then 0 else Root.A['files'].Count;
    Root.Free;
    var Missing := 0;
    if (Count > 0) and (ShowMessageBox(SRes(@SAskRecover, [Count]), mkConfirmation, [mbnYes, mbnNo]) = IDYES) then
      Missing := Count - RestoreRecovery(Text);

    { what did not come back stays in a file the next start does not ask about }
    if Damaged or (Missing > 0) then
    begin
      var Kept := TPath.Combine(AutoRecoverFolder, 'unrecovered-' + Copy(Leftovers[I], 1, Length('yyyymmddhhnnsszzz')) + '.json');
      if RenameFile(FileName, Kept) then
        Log(SRes(@SLogRecoverKept, [Kept]), okWarning);
      Continue;
    end;
    { what came back is only in the editors yet: kept as this IDE's before the old file goes }
    if (Count > 0) and Options.AutoRecover then
    begin
      SaveRecovery;
      if (RecoveryText <> '') and not FileExists(RecoveryFile) then
        Continue;
      { (a process number used again: the file is this IDE's own by now) }
      if SameText(FileName, RecoveryFile) then
        Continue;
    end;
    System.SysUtils.DeleteFile(FileName);
  end;
end;

{ the same values (a configuration written only when it is there already or was changed) }
function SameDetails(const A, B: TProjectDetails): Boolean;
begin
  Result := (A.Defines = B.Defines) and (A.DebugInfo = B.DebugInfo) and (A.Optimization = B.Optimization) and
    (A.RangeChecks = B.RangeChecks) and (A.OverflowChecks = B.OverflowChecks) and (A.IOChecks = B.IOChecks) and
    (A.StackChecks = B.StackChecks) and (A.Assertions = B.Assertions) and (A.HideHints = B.HideHints) and
    (A.HideWarnings = B.HideWarnings) and (A.DisabledMessages = B.DisabledMessages) and
    (A.WarningsAsErrors = B.WarningsAsErrors) and (A.ConstantsReadOnly = B.ConstantsReadOnly) and
    (A.ImageBase = B.ImageBase) and (A.AppType = B.AppType) and (A.MapFile = B.MapFile) and (A.ReportExceptions = B.ReportExceptions) and
    (A.StripSymbols = B.StripSymbols) and (A.DebugFile = B.DebugFile) and (A.Compression = B.Compression) and (A.NoRtti = B.NoRtti) and (A.StackSize = B.StackSize) and
    (A.RuntimePackages = B.RuntimePackages) and (A.PreBuild = B.PreBuild) and (A.PostBuild = B.PostBuild) and
    (A.PreBuildOff = B.PreBuildOff) and (A.PostBuildOff = B.PostBuildOff);
end;

{ the lines (from 0) of AFormClass's declaration; False: ALines has none }
function FormClassLines(ALines: TStrings; const AFormClass: string; out AFirst, ALast: Integer): Boolean;
begin
  AFirst := -1;
  ALast := -1;
  var Outline := ParseOutline(ALines.Text);
  try
    for var TypeNode in Outline.Types do
      { not its forward declaration: the longest }
      if SameText(TypeNode.Name, AFormClass) and (TypeNode.EndLine - TypeNode.Line >= ALast - AFirst) then
      begin
        AFirst := TypeNode.Line - 1;
        ALast := Min(TypeNode.EndLine, ALines.Count) - 1;
      end;
  finally
    Outline.Free;
  end;
  Result := AFirst >= 0;
end;

{ the line (from 0) of the heading over the body of AFormClass's method AMethod, -1: none (a line of a string that reads
  like one is not it) }
function MethodBodyLine(ALines: TStrings; const AFormClass, AMethod: string): Integer;
begin
  Result := -1;
  var Outline := ParseOutline(ALines.Text);
  try
    for var Index := 0 to Outline.Root.Count - 1 do
      if (Outline.Root[Index].Kind = okRoutine) and SameText(Outline.Root[Index].Name, AFormClass + '.' + AMethod) then
        Result := Outline.Root[Index].Line - 1;
  finally
    Outline.Free;
  end;
end;

{ the line (from 0) that declares AFormClass's method AMethod, -1: another class's of that name is not it }
function MethodDeclarationLine(ALines: TStrings; const AFormClass, AMethod: string): Integer;
begin
  var First, Last: Integer;
  if FormClassLines(ALines, AFormClass, First, Last) then
    for var Index := First to Last do
      if LowerCase(Trim(ALines[Index])).StartsWith(LowerCase('procedure ' + AMethod + '(')) then
        Exit(Index);
  Result := -1;
end;

{ AText without the methods of AFormClass named in AHandlers whose body has nothing between begin and
  end; ARemoved the ones taken out }
function WithoutEmptyHandlers(const AText, AFormClass: string; const AHandlers: TArray<string>;
  out ARemoved: TArray<string>): string;
begin
  ARemoved := nil;
  var Lines := TStringList.Create;
  try
    Lines.Text := AText;
    for var Handler in AHandlers do
    begin
      var BodyAt := MethodBodyLine(Lines, AFormClass, Handler);
      { procedure ...; begin; (blank lines); end; }
      if (BodyAt < 0) or (BodyAt + 2 >= Lines.Count) or not SameText(Trim(Lines[BodyAt + 1]), 'begin') then
        Continue;
      var EndAt := BodyAt + 2;
      while (EndAt < Lines.Count) and (Trim(Lines[EndAt]) = '') do
        Inc(EndAt);
      if (EndAt >= Lines.Count) or not SameText(Trim(Lines[EndAt]), 'end;') then
        Continue;
      { the declaration in the class (one line): without it the body stays }
      var DeclaredAt := MethodDeclarationLine(Lines, AFormClass, Handler);
      if (DeclaredAt < 0) or (DeclaredAt >= BodyAt) or not Lines[DeclaredAt].TrimRight.EndsWith(';') then
        Continue;
      { the blank line after it goes too }
      if (EndAt + 1 < Lines.Count) and (Trim(Lines[EndAt + 1]) = '') then
        Inc(EndAt);
      for var Index := EndAt downto BodyAt do
        Lines.Delete(Index);
      Lines.Delete(DeclaredAt);
      ARemoved := ARemoved + [Handler];
    end;
    Result := if Length(ARemoved) = 0 then AText else Lines.Text;
  finally
    Lines.Free;
  end;
end;

procedure TIdeShell.RemoveEmptyHandlers(AEditor: TCodeEditor; const AUnitFile: string);
begin
  for var Open in FormDesigner.Designs do
  begin
    if not SameText(ChangeFileExt(Open.FileName, '.pas'), AUnitFile) then
      Continue;
    var Events := Open.Designed.Events;
    var Handlers: TArray<string> := nil;
    for var Index := 0 to Events.Count - 1 do
      Handlers := Handlers + [Events.ValueFromIndex[Index]];
    var Removed: TArray<string>;
    var Text := WithoutEmptyHandlers(AEditor.Text, Open.Designed.FormClassName, Handlers, Removed);
    if Length(Removed) = 0 then
      Exit;
    ReplaceEditorText(AEditor, Text);
    for var Handler in Removed do
      for var Index := Events.Count - 1 downto 0 do
        if SameText(Events.ValueFromIndex[Index], Handler) then
        begin
          { the base form's handler is there again, not let go of }
          var FromBase := Open.Designed.BaseEvents.Values[Events.Names[Index]];
          if FromBase <> '' then
            Events[Index] := Events.Names[Index] + '=' + FromBase
          else
            Events.Delete(Index);
        end;
    Open.Modified := True;
    FormDesigner.SaveDesign(Open);
    Exit;
  end;
end;

function TIdeShell.EditorForFile(const AFileName: string): TCodeEditor;
begin
  Result := nil;
  { a tab's Hint can be a relative path (the file was opened by it): both sides are compared as full paths }
  var FullName := ExpandFileName(AFileName);
  for var Index := 0 to Tabs.PageCount - 1 do
    if (Tabs.Pages[Index].Hint <> '') and SameText(ExpandFileName(Tabs.Pages[Index].Hint), FullName) and (Tabs.Pages[Index].ControlCount > 0) and
      (Tabs.Pages[Index].Controls[0] is TCodeEditor) then
      Exit(TCodeEditor(Tabs.Pages[Index].Controls[0]));
end;

function TIdeShell.UnitCaret(const AUnitFile: string): string;
begin
  Result := '';
  var Editor := EditorForFile(AUnitFile);
  if Assigned(Editor) then
    Result := IntToStr(Editor.TextPosition.Line) + ',' + IntToStr(Editor.TextPosition.Char);
end;

procedure TIdeShell.PlaceUnitCaret(const AUnitFile, ACaret: string);
begin
  var Editor := EditorForFile(AUnitFile);
  var Parts := ACaret.Split([',']);
  if (Editor = nil) or (Length(Parts) <> 2) then
    Exit;
  var Line := StrToIntDef(Parts[0], -1);
  if (Line >= 0) and (Line < Editor.Lines.Count) then
    Editor.TextPosition := GetPosition(StrToIntDef(Parts[1], 1), Line);
end;

procedure TIdeShell.SetUnitText(const AUnitFile, AText: string; AToDisk: Boolean; AFollowCaret: Boolean);
begin
  var Editor := EditorForFile(AUnitFile);
  if Assigned(Editor) then
  begin
    ReplaceEditorText(Editor, AText, AFollowCaret);
  end;
  if AToDisk or (Editor = nil) then
  begin
    WriteSourceText(AUnitFile, AText);
    FileSync.Written(AUnitFile);
  end;
end;

{ an undo step: the form text, then (when the unit changed too) #0 unit before #0 unit after #0 the caret after (the
  code written: redo puts it back there) }
procedure TIdeShell.AddUnitUndoStep(ADesign: TDesign; const AFormBefore, AUnitBefore, AUnitAfter: string);
begin
  if (ADesign = nil) or (ADesign.UndoTexts = nil) then
    Exit;
  ADesign.UndoTexts.Add(AFormBefore + #0 + AUnitBefore + #0 + AUnitAfter + #0 + UnitCaret(ChangeFileExt(ADesign.FileName, '.pas')));
  if ADesign.UndoTexts.Count > 100 then
    ADesign.UndoTexts.Delete(0);
  ADesign.RedoTexts.Clear;
  ADesign.SavedText := ADesign.Designer.Save;
end;

function TIdeShell.UnitText(const AUnitFile: string): string;
begin
  var Editor := EditorForFile(AUnitFile);
  if Assigned(Editor) then
    Result := Editor.Text
  else if FileExists(AUnitFile) then
    Result := ReadSourceText(AUnitFile)
  else
    Result := '';
end;

function TIdeShell.FormFileText(const AFormFile: string): string;
begin
  for var Open in FormDesigner.Designs do
    if SameText(ExpandFileName(Open.FileName), ExpandFileName(AFormFile)) then
      Exit(FormDesigner.FormText(Open));
  Result := UnitText(AFormFile);
end;

function TIdeShell.HandlerMethods(ADesign: TDesign; const AParams: string): TArray<string>;
begin
  Result := nil;
  { the parameters compared without spaces or case: '(Sender:TObject)' }
  var Wanted := LowerCase(AParams.Replace(' ', '') + ';');
  var Head := LowerCase('procedure ' + ADesign.Designed.FormClassName + '.');
  for var Line in UnitText(ChangeFileExt(ADesign.FileName, '.pas')).Split([#10]) do
  begin
    var Trimmed := Trim(Line);
    if not LowerCase(Trimmed).StartsWith(Head) then
      Continue;
    var Rest := Copy(Trimmed, Length(Head) + 1, MaxInt);
    var Open := Pos('(', Rest);
    if (Open > 1) and ((AParams = '') or (LowerCase(Copy(Rest, Open, MaxInt).Replace(' ', '')) = Wanted)) then
      Result := Result + [Copy(Rest, 1, Open - 1)];
  end;
end;

function TIdeShell.RenameEventHandler(ADesign: TDesign; const AKey, ANewName: string): Boolean;
begin
  Result := False;
  var Events := ADesign.Designed.Events;
  var OldName := Events.Values[AKey];
  if (OldName = '') or SameText(OldName, ANewName) then
    Exit;
  { another event uses it too, or the new name is taken: no rename }
  for var Index := 0 to Events.Count - 1 do
    if (Events.Names[Index] <> AKey) and SameText(Events.ValueFromIndex[Index], OldName) then
      Exit;
  var Methods := HandlerMethods(ADesign);
  var HasOld := False;
  for var Name in Methods do
  begin
    if SameText(Name, ANewName) then
      Exit;
    HasOld := HasOld or SameText(Name, OldName);
  end;
  if not HasOld then
    Exit;
  { one undo step with the form (as making a handler): the form and the unit before }
  var FormBefore := ADesign.Designer.Save;
  var UnitBefore := UnitText(ChangeFileExt(ADesign.FileName, '.pas'));
  var UnitFile := ChangeFileExt(ADesign.FileName, '.pas');
  var FormClass := ADesign.Designed.FormClassName;
  var Lines := TStringList.Create;
  try
    Lines.Text := UnitText(UnitFile);
    var DeclaredAt := MethodDeclarationLine(Lines, FormClass, OldName);
    for var Index := 0 to Lines.Count - 1 do
    begin
      var Trimmed := LowerCase(Trim(Lines[Index]));
      var Indent := Copy(Lines[Index], 1, Length(Lines[Index]) - Length(TrimLeft(Lines[Index])));
      if Index = DeclaredAt then
        Lines[Index] := Indent + 'procedure ' + ANewName + Copy(TrimLeft(Lines[Index]), Length('procedure ' + OldName) + 1, MaxInt)
      else if Trimmed.StartsWith(LowerCase('procedure ' + FormClass + '.' + OldName + '(')) then
        Lines[Index] := Indent + 'procedure ' + FormClass + '.' + ANewName +
          Copy(TrimLeft(Lines[Index]), Length('procedure ' + FormClass + '.' + OldName) + 1, MaxInt);
    end;
    SetUnitText(UnitFile, Lines.Text, False);
  finally
    Lines.Free;
  end;
  Events.Values[AKey] := ANewName;
  ADesign.Modified := True;
  AddUnitUndoStep(ADesign, FormBefore, UnitBefore, UnitText(ChangeFileExt(ADesign.FileName, '.pas')));
  Result := True;
end;

function TIdeShell.ShowBookmarks: Integer;
begin
  Result := RefreshBookmarks;
  ShowBottomPanel('bookmarks');
end;

function TIdeShell.RefreshBookmarks: Integer;
begin
  BookmarkAt := nil;
  BookmarkNumbers := nil;
  Bookmarks.Items.Clear;
  for var PageIndex := 0 to Tabs.PageCount - 1 do
  begin
    var Page := Tabs.Pages[PageIndex];
    if (Page.ControlCount = 0) or not (Page.Controls[0] is TCodeEditor) then
      Continue;
    var Editor := TCodeEditor(Page.Controls[0]);
    for var Number := 0 to 9 do
    begin
      var Position: TTextEditorTextPosition;
      if not Editor.GetBookmark(Number, Position) then
        Continue;
      var Mark := Default(TDiagnostic);
      Mark.FileName := Page.Hint;
      Mark.Line := Position.Line + 1;
      Mark.Column := Position.Char + 1;
      BookmarkAt := BookmarkAt + [Mark];
      BookmarkNumbers := BookmarkNumbers + [Number];
      var LineText := if Position.Line < Editor.Lines.Count then Trim(Editor.Lines[Position.Line]) else '';
      Bookmarks.Items.Add(Format('%d  %s(%d): %s', [Number, ExtractFileName(Page.Hint), Position.Line + 1, LineText]));
    end;
  end;
  Result := Length(BookmarkAt);
end;

procedure TIdeShell.BookmarkDblClick(ASender: TObject; AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex > High(BookmarkAt)) then
    Exit;
  var Editor := OpenFile(BookmarkAt[AIndex].FileName);
  if Editor = nil then
    Exit;
  Editor.TextPosition := GetPosition(BookmarkAt[AIndex].Column - 1, BookmarkAt[AIndex].Line - 1);
  Editor.SetFocus;
end;

procedure TIdeShell.HighlightFocusedPanel;
begin
  { the panel holding the focused control (the IDE's own focus: its controls have no windows - Win32's focus is
    the IDE's window) }
  var Focused := Vcl.Base.Controls.TWinControl(Self).FocusedControl;
  for var Host in [LeftDock, RightDock, BottomDock] do
    for var Index := 0 to Host.Docking.PanelCount - 1 do
    begin
      var Panel := Host.Docking.Panels[Index];
      var Has := False;
      if Panel.Visible then
      begin
        var Inside := Focused;
        while Assigned(Inside) and not Has do
        begin
          Has := Inside = Vcl.Base.Controls.TControl(Panel);
          Inside := Inside.Parent;
        end;
      end;
      Panel.ActiveCaption := Has;
    end;
end;

function TIdeShell.HostOfPanel(const AId: string): TDockHost;
begin
  for var Host in [LeftDock, RightDock, BottomDock] do
    for var Index := 0 to Host.Docking.PanelCount - 1 do
      if Host.Docking.Panels[Index].PanelId = AId then
        Exit(Host);
  Result := nil;
end;

procedure TIdeShell.MoveDockPanel(const AId: string; ATarget: TDockHost);
begin
  var Source := HostOfPanel(AId);
  if (Source = nil) or (Source = ATarget) then
    Exit;
  { a shown panel there to sit beside }
  var Beside := '';
  for var Index := 0 to ATarget.Docking.PanelCount - 1 do
  begin
    var Other := ATarget.Docking.Panels[Index].PanelId;
    if not ATarget.Docking.IsHidden(Other) and not ATarget.Docking.IsFloating(Other) then
    begin
      Beside := Other;
      Break;
    end;
  end;
  Source.Docking.MovePanelTo(AId, ATarget.Docking);
  if Beside <> '' then
    ATarget.Docking.DockPanel(Beside, daCenter, AId)
  else
    ATarget.Docking.AddFirstPanel(AId);
  ATarget.Docking.ShowPanel(AId);
end;

type
  { a caption menu item: what it does to its panel }
  TCaptionMenuHolder = class(TComponent)
  public
    Shell: TIdeShell;
    PanelId: string;
    Target: TDockHost;
    Kind: Integer;   { 0 dock to Target, 1 float, 2 auto hide }
    At: TPoint;
    procedure Click(Sender: TObject);
  end;

procedure TCaptionMenuHolder.Click(Sender: TObject);
begin
  var Host := Shell.HostOfPanel(PanelId);
  if Host = nil then
    Exit;
  case Kind of
    0: Shell.MoveDockPanel(PanelId, Target);
    1: Host.Docking.FloatPanel(PanelId, Rect(At.X, At.Y, At.X + 320, At.Y + 420));
    2: Host.Docking.AutoHide(PanelId);
  end;
end;

procedure TIdeShell.PanelCaptionMenu(ASender: TDockPanel; const AScreenPos: TPoint);
begin
  ShowPanelMenu(ASender, AScreenPos);
end;

procedure TIdeShell.PanelContextPopup(Sender: TObject; MousePos: TPoint; var Handled: Boolean);
begin
  if not (Sender is TDockPanel) then
    Exit;
  var At := Mouse.CursorPos;
  { from the keyboard (menu key, Shift+F10): at the panel's corner }
  if (MousePos.X = -1) and (MousePos.Y = -1) then
    At := TDockPanel(Sender).ClientToScreen(Point(8, 8));
  ShowPanelMenu(TDockPanel(Sender), At);
  Handled := True;
end;

procedure TIdeShell.SetPanelMenu(const AId: string; const ABuild: TPanelMenuBuild);
begin
  for var Index := 0 to High(PanelMenuIds) do
    if PanelMenuIds[Index] = AId then
    begin
      PanelMenuBuilds[Index] := ABuild;
      Exit;
    end;
  PanelMenuIds := PanelMenuIds + [AId];
  PanelMenuBuilds := PanelMenuBuilds + [ABuild];
end;

{ a watch's or local's line, 'name = value': its name, its value }
function WatchLineName(const ALine: string): string;
begin
  var At := Pos(' = ', ALine);
  Result := if At > 0 then Copy(ALine, 1, At - 1) else ALine;
end;

function WatchLineValue(const ALine: string): string;
begin
  var At := Pos(' = ', ALine);
  Result := if At > 0 then Copy(ALine, At + 3, MaxInt) else '';
end;

procedure TIdeShell.SetListPanelMenu(const AId: string; AList: TListBox; AOpen: TListBoxItemEvent; AClear: Boolean;
  const ACommands: TArray<string>);
begin
  var List := AList;
  var Open := AOpen;
  var CanClear := AClear;
  var Commands := ACommands;
  SetPanelMenu(AId, procedure(APopup: TPopupMenu)
    begin
      if Length(Commands) > 0 then
      begin
        AddCommandItems(APopup, Commands);
        APopup.AddSeparator;
      end;
      if Assigned(Open) then
      begin
        APopup.AddItem(SRes(@SMenuViewSource), procedure(ASender: TObject)
          begin
            if List.SelectedIndex >= 0 then
              Open(List, List.SelectedIndex);
          end).Enabled := List.SelectedIndex >= 0;
        APopup.AddSeparator;
      end;
      APopup.AddItem(SRes(@SMenuCopyItem), procedure(ASender: TObject)
        begin
          if List.SelectedIndex >= 0 then
            Vcl.Clipbrd.Clipboard.AsText := List.Items[List.SelectedIndex].Caption;
        end).Enabled := List.SelectedIndex >= 0;
      APopup.AddItem(SRes(@SMenuCopyAll), procedure(ASender: TObject)
        begin
          ListCopyAll(List);
        end).Enabled := List.Items.Count > 0;
      { Search Results: the earlier Find in Files, shown again }
      if (List = SearchResults) and (Length(SearchRuns) > 0) then
      begin
        APopup.AddSeparator;
        var Earlier := APopup.AddItem(SRes(@SSearchEarlier), nil);
        for var RunIndex := 0 to High(SearchRuns) do
          Earlier.AddItem(Format('%s  (%d)', [SearchRuns[RunIndex].Text, Length(SearchRuns[RunIndex].Found)]),
            SearchRunHandler(RunIndex));
      end;
      if CanClear then
      begin
        { Save Messages (d7studio's): the lines into a text file }
        APopup.AddItem(SRes(@SMenuSaveList), procedure(ASender: TObject)
          begin
            ListSaveLines(List);
          end).Enabled := List.Items.Count > 0;
        APopup.AddSeparator;
        APopup.AddItem(SRes(@SMenuClearList), procedure(ASender: TObject)
          begin
            if List = SearchResults then
              SearchClear
            else
              List.Items.Clear;
          end).Enabled := List.Items.Count > 0;
      end;
    end);
end;

procedure TIdeShell.SetTreePanelMenu(const AId: string; ATree: TTreeView; AOpen: TTreeNodeEvent;
  const ACommands: TArray<string>; AFilesOnly: Boolean);
begin
  var Tree := ATree;
  var Open := AOpen;
  var Commands := ACommands;
  var FilesOnly := AFilesOnly;
  var IsProjectTree := ATree = Self.Tree;
  SetPanelMenu(AId, procedure(APopup: TPopupMenu)
    begin
      var Node := Tree.SelectedNode;
      { a project: its folder in Explorer. The trailing backslash keeps ShellExecute from running a program of the
        folder's name beside it }
      if IsProjectTree and Assigned(Node) and DirectoryExists(Node.Hint) then
      begin
        var Folder := Node.Hint;
        APopup.AddItem(SRes(@SMenuOpenInFolder), procedure(ASender: TObject)
          begin
            ShellExecuteW(0, 'open', PWideChar(UnicodeString(IncludeTrailingPathDelimiter(Folder))), nil, nil, SW_SHOWNORMAL);
          end);
      end
      else if Assigned(Open) then
        APopup.AddItem(SRes(@SMenuOpenItem), procedure(ASender: TObject)
          begin
            if Assigned(Tree.SelectedNode) then
              Open(Tree.SelectedNode);
          end).Enabled := Assigned(Node) and (not FilesOnly or FileExists(Node.Hint));
      APopup.AddItem(SRes(@SMenuCopyPath), procedure(ASender: TObject)
        begin
          if Assigned(Tree.SelectedNode) then
            Vcl.Clipbrd.Clipboard.AsText := Tree.SelectedNode.Hint;
        end).Enabled := Assigned(Node) and (Node.Hint <> '');
      if Length(Commands) > 0 then
      begin
        APopup.AddSeparator;
        AddCommandItems(APopup, Commands);
      end;
    end);
end;

procedure TIdeShell.SetListPanelMenus;
begin
  SetTreePanelMenu('project', Tree, TreeNodeDblClick, ['project.addNewProject', 'file.new.document', 'project.group.add', 'project.group.activate', '-',
    'project.add', 'project.addMissing', 'project.remove', 'project.removeUnused', '-', 'project.compileAll', 'project.buildAll', '-', 'project.compile',
    'project.build', 'project.syntaxCheck', 'project.buildAllConfigurations', '-', 'project.viewSource', 'project.options', '-',
    'file.saveAll']);
  SetTreePanelMenu('files', FileTree, FileTreeDblClick, ['project.add']);
  { the file explorer's own items, then the tree's (open, copy path, add to the project) }
  var FilesMenu := PanelMenuBuilds[High(PanelMenuBuilds)];
  SetPanelMenu('files', procedure(APopup: TPopupMenu)
    begin
      var Path := FileNodePath(FileTree.SelectedNode);
      var Folder := if DirectoryExists(Path) then Path else if Path <> '' then ExtractFileDir(Path) else FFolder;
      FilesMenu(APopup);
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SFilesNewFile), procedure(ASender: TObject) begin FilesNew(False); end).Enabled := FFolder <> '';
      APopup.AddItem(SRes(@SFilesNewFolder), procedure(ASender: TObject) begin FilesNew(True); end).Enabled := FFolder <> '';
      APopup.AddItem(SRes(@SFilesRename), procedure(ASender: TObject) begin FilesRename; end).Enabled := Path <> '';
      APopup.AddItem(SRes(@SFilesDelete), procedure(ASender: TObject) begin FilesDelete; end).Enabled := Path <> '';
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SFilesExplorer), procedure(ASender: TObject)
        begin
          if FileExists(Path) then
            ShellExecuteW(0, 'open', 'explorer.exe', PWideChar(UnicodeString('/select,"' + Path + '"')), nil, SW_SHOWNORMAL)
          else if Folder <> '' then
            ShellExecuteW(0, 'open', PWideChar(UnicodeString(Folder)), nil, nil, SW_SHOWNORMAL);
        end).Enabled := Folder <> '';
      APopup.AddItem(SRes(@SFilesCommandPrompt), procedure(ASender: TObject)
        begin
          ShellExecuteW(0, 'open', 'cmd.exe', nil, PWideChar(UnicodeString(Folder)), SW_SHOWNORMAL);
        end).Enabled := Folder <> '';
      APopup.AddItem(SRes(@SFilesFindInFolder), procedure(ASender: TObject)
        begin
          FindInFilesFolder := Folder;
          FindInFilesDialog;
          FindInFilesFolder := '';
        end).Enabled := Folder <> '';
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SFilesLocate), procedure(ASender: TObject) begin FilesLocate; end).Enabled := Tabs.ActivePage <> nil;
      var Follow := APopup.AddItem(SRes(@SFilesFollow), procedure(ASender: TObject)
        begin
          Options.FilesFollow := not Options.FilesFollow;
          Settings.SaveOptions;
          if Options.FilesFollow then
            FilesLocate(True);
        end);
      Follow.Checked := Options.FilesFollow;
      APopup.AddSeparator;
      { a pinned folder's root: Unpin; otherwise Pin Folder... }
      var Selected := FileTree.SelectedNode;
      var PinnedRoot := Assigned(Selected) and (Selected.Parent = nil) and (FileTree.RootNodes.Count > 1) and
        (Selected <> FileTree.RootNodes[0]);
      if PinnedRoot then
      begin
        var Unpinned := Selected.Hint;
        APopup.AddItem(SRes(@SFilesUnpin), procedure(ASender: TObject) begin FilesUnpin(Unpinned); end, '', 'pin');
      end
      else
        APopup.AddItem(SRes(@SFilesPin), procedure(ASender: TObject)
          begin
            var FolderDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
            try
              FolderDialog.Options := [fdoPickFolders];
              if FolderDialog.Execute(Handle) then
                FilesPin(FolderDialog.FileName);
            finally
              FolderDialog.Free;
            end;
          end, '', 'pin');
      var ShowMenu := APopup.AddSubmenu(SRes(@SFilesShow));
      ShowMenu.AddItem(SRes(@SFilesSourceOnly), procedure(ASender: TObject)
        begin
          Options.FilesSourceOnly := not Options.FilesSourceOnly;
          Settings.SaveOptions;
          RefreshFileExplorer;
        end).Checked := Options.FilesSourceOnly;
      ShowMenu.AddItem(SRes(@SFilesBuildOutput), procedure(ASender: TObject)
        begin
          Options.FilesBuildOutput := not Options.FilesBuildOutput;
          Settings.SaveOptions;
          RefreshFileExplorer;
        end).Checked := Options.FilesBuildOutput;
      ShowMenu.AddItem(SRes(@SFilesHidden), procedure(ASender: TObject)
        begin
          Options.FilesHidden := not Options.FilesHidden;
          Settings.SaveOptions;
          RefreshFileExplorer;
        end).Checked := Options.FilesHidden;
    end);
  SetTreePanelMenu('dependencies', ProjectArea.DependencyTree, FileTreeDblClick);
  SetTreePanelMenu('classes', ClassTree, ClassTreeDblClick);
  { the structure view (Delphi's Object TreeView on a form: the selection is the designer's) - its edit commands too }
  SetTreePanelMenu('structure', Structure, GoToStructureNode, ['refactor.rename', 'editor.findDeclaration',
    'editor.completeClass', '-', 'edit.cut', 'edit.copy', 'edit.paste', 'edit.delete', '-', 'edit.bringToFront',
    'edit.sendToBack'], False);
  { the Object Inspector (d7studio's InspPopup): Arrange > by Category / by Name, Revert to Inherited, Expand,
    Collapse (the selected row), Options }
  Inspector.OnGetItemMarked := InspectorItemMarked;
  SetPanelMenu('inspector', procedure(APopup: TPopupMenu)
    begin
      AddTermItems(Self, APopup, InspectedTermFixes(Self, Inspector.SelectedItem));
      { View > (d7studio's): a check per category (the inspector arranged by category has them), All, None }
      var Viewing := APopup.AddSubmenu(SRes(@SMenuViewCategories));
      var Categories := Inspector.CategoryNames;
      for var CategoryName in Categories do
      begin
        Viewing.AddItem((if Inspector.CategoryVisible(CategoryName) then #$2713 + ' ' else '    ') + CategoryName,
          ClickWith(CategoryName, procedure(AName: string)
            begin
              Inspector.SetCategoryVisible(AName, not Inspector.CategoryVisible(AName));
            end));
      end;
      if Length(Categories) > 0 then
        Viewing.AddSeparator;
      Viewing.AddItem(SRes(@SMenuShowAll), procedure(ASender: TObject)
        begin
          for var Each in Inspector.CategoryNames do
            Inspector.SetCategoryVisible(Each, True);
        end).Enabled := Length(Categories) > 0;
      Viewing.AddItem(SRes(@SMenuShowNone), procedure(ASender: TObject)
        begin
          for var Each in Inspector.CategoryNames do
            Inspector.SetCategoryVisible(Each, False);
        end).Enabled := Length(Categories) > 0;
      var Arrange := APopup.AddSubmenu(SRes(@SMenuArrange));
      Arrange.AddItem((if Inspector.SortByCategory then #$2713 + ' ' else '    ') + SRes(@SMenuByCategory),
        procedure(ASender: TObject) begin Inspector.SortByCategory := True; end);
      Arrange.AddItem((if Inspector.SortByCategory then '    ' else #$2713 + ' ') + SRes(@SMenuByName),
        procedure(ASender: TObject) begin Inspector.SortByCategory := False; end);
      APopup.AddSeparator;
      AddCommandItems(APopup, ['designer.revertToInherited']);
      var Row := Inspector.SelectedItem;
      APopup.AddItem(SRes(@SMenuExpand), procedure(ASender: TObject)
        begin
          if Assigned(Inspector.SelectedItem) then
            Inspector.ExpandItem(Inspector.SelectedItem);
        end).Enabled := Assigned(Row);
      APopup.AddItem(SRes(@SMenuCollapse), procedure(ASender: TObject)
        begin
          if Assigned(Inspector.SelectedItem) then
            Inspector.CollapseItem(Inspector.SelectedItem);
        end).Enabled := Assigned(Row);
      APopup.AddSeparator;
      AddCommandItems(APopup, ['tools.options']);
    end);
  SetListPanelMenu('errors', MessageArea.Errors, MessageArea.ErrorDblClick, True);
  { the error list's Quick Fix (d7studio's): to the error, then the fixes the caret has there }
  var ErrorsMenu := PanelMenuBuilds[High(PanelMenuBuilds)];
  SetPanelMenu('errors', procedure(APopup: TPopupMenu)
    begin
      APopup.AddItem(SRes(@SQuickFix), procedure(ASender: TObject)
        begin
          if MessageArea.Errors.SelectedIndex < 0 then
            Exit;
          GoToDiagnostic(MessageArea.Errors.SelectedIndex);
          ExecuteCommand('edit.quickFix');
        end).Enabled := MessageArea.Errors.SelectedIndex >= 0;
      APopup.AddItem(SRes(@SSendToAssistant), procedure(ASender: TObject)
        begin
          Assistant.SendDiagnostic(MessageArea.Errors.SelectedIndex);
        end).Enabled := MessageArea.Errors.SelectedIndex >= 0;
      ErrorsMenu(APopup);
      APopup.AddItem(SRes(@SClearAllMessages), procedure(ASender: TObject) begin MessageArea.ClearAllMessages; end);
    end);
  SetListPanelMenu('search', SearchResults, SearchResultDblClick, True);
  { Bookmarks (d7studio's BookmarkPopup): Go To, Delete, Delete All, Copy }
  MacroLibrary.BuildMenu;
  SetPanelMenu('bookmarks', procedure(APopup: TPopupMenu)
    begin
      var At := Bookmarks.SelectedIndex;
      APopup.AddItem(SRes(@SMenuViewSource), procedure(ASender: TObject)
        begin
          BookmarkDblClick(Bookmarks, Bookmarks.SelectedIndex);
        end).Enabled := At >= 0;
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SMenuDeleteItem), procedure(ASender: TObject)
        begin
          var Index := Bookmarks.SelectedIndex;
          if (Index >= 0) and (Index <= High(BookmarkAt)) then
          begin
            var Editor := EditorForFile(BookmarkAt[Index].FileName);
            if Assigned(Editor) then
              Editor.DeleteBookmark(BookmarkAt[Index].Line - 1, BookmarkNumbers[Index]);
            RefreshBookmarks;
            Bookmarks.SelectedIndex := Min(Index, Bookmarks.Items.Count - 1);
          end;
        end).Enabled := At >= 0;
      APopup.AddItem(SRes(@SMenuDeleteAll), procedure(ASender: TObject)
        begin
          for var Index := 0 to High(BookmarkAt) do
          begin
            var Editor := EditorForFile(BookmarkAt[Index].FileName);
            if Assigned(Editor) then
              Editor.DeleteBookmark(BookmarkAt[Index].Line - 1, BookmarkNumbers[Index]);
          end;
          RefreshBookmarks;
        end).Enabled := Length(BookmarkAt) > 0;
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SMenuCopyItem), procedure(ASender: TObject)
        begin
          if Bookmarks.SelectedIndex >= 0 then
            Vcl.Clipbrd.Clipboard.AsText := Bookmarks.Items[Bookmarks.SelectedIndex].Caption;
        end).Enabled := At >= 0;
    end);
  { Git changes (d7studio's GitChanges): Show Differences, Open, Copy Path, Commit, Refresh }
  SetPanelMenu('changes', procedure(APopup: TPopupMenu)
    begin
      var At := Git.GitList.SelectedIndex;
      var Known := (At >= 0) and (At <= High(Git.GitPaths));
      APopup.AddItem(SRes(@SMenuShowDiff), procedure(ASender: TObject)
        begin
          Git.GitShowDiff(Git.GitList.SelectedIndex);
        end).Enabled := Known;
      APopup.AddItem(SRes(@SMenuOpenItem), procedure(ASender: TObject)
        begin
          if (Git.GitList.SelectedIndex >= 0) and (Git.GitList.SelectedIndex <= High(Git.GitPaths)) and
            FileExists(Git.GitPaths[Git.GitList.SelectedIndex]) then
            OpenToType(Git.GitPaths[Git.GitList.SelectedIndex]);
        end).Enabled := Known and FileExists(Git.GitPaths[At]);
      APopup.AddItem(SRes(@SMenuCopyPath), procedure(ASender: TObject)
        begin
          if (Git.GitList.SelectedIndex >= 0) and (Git.GitList.SelectedIndex <= High(Git.GitPaths)) then
            Vcl.Clipbrd.Clipboard.AsText := Git.GitPaths[Git.GitList.SelectedIndex];
        end).Enabled := Known;
      APopup.AddSeparator;
      { the boxes: what the commit takes (Git's stage) }
      APopup.AddItem(SRes(@SGitCheckAll), procedure(ASender: TObject)
        begin
          for var Index := 0 to Git.GitList.Items.Count - 1 do
            Git.GitList.Items[Index].Checked := True;
        end).Enabled := Git.GitList.Items.Count > 0;
      APopup.AddItem(SRes(@SGitUncheckAll), procedure(ASender: TObject)
        begin
          for var Index := 0 to Git.GitList.Items.Count - 1 do
            Git.GitList.Items[Index].Checked := False;
        end).Enabled := Git.GitList.Items.Count > 0;
      APopup.AddItem(SRes(@SGitCommit), Git.GitCommitClick).Enabled := Length(Git.GitPaths) > 0;
      APopup.AddSeparator;
      Git.AddBranchMenu(APopup);
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SGitRefresh), Git.GitRefreshClick);
    end);
  { the terminal: Copy (the selection), Paste, Clear }
  SetPanelMenu('terminal', procedure(APopup: TPopupMenu)
    begin
      APopup.AddItem(SRes(@SMenuCopyItem), procedure(ASender: TObject) begin Terminal.EditCopy; end);
      APopup.AddItem(SRes(@SMenuPaste), procedure(ASender: TObject) begin Terminal.EditPaste; end);
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SMenuClearList), procedure(ASender: TObject) begin Terminal.ClearHistory; end);
    end);
  SetPanelMenu('programRun', procedure(APopup: TPopupMenu)
    begin
      APopup.AddItem(SRes(@SMenuCopyItem), procedure(ASender: TObject) begin Runner.Terminal.EditCopy; end);
      APopup.AddItem(SRes(@SMenuPaste), procedure(ASender: TObject) begin Runner.Terminal.EditPaste; end);
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SMenuClearList), procedure(ASender: TObject) begin Runner.Terminal.ClearHistory; end);
    end);
  SetPanelMenu('assistant', procedure(APopup: TPopupMenu)
    begin
      APopup.AddItem(SRes(@SMenuCopyItem), procedure(ASender: TObject) begin Assistant.Terminal.EditCopy; end);
      APopup.AddItem(SRes(@SMenuPaste), procedure(ASender: TObject) begin Assistant.Terminal.EditPaste; end);
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SMenuClearList), procedure(ASender: TObject) begin Assistant.Terminal.ClearHistory; end);
    end);
  { To-Do List (d7studio's TodoPopup): Open, Add, Edit, Delete, Copy }
  SetPanelMenu('todo', procedure(APopup: TPopupMenu)
    begin
      var At := ToDoList.SelectedIndex;
      APopup.AddItem(SRes(@SMenuOpenItem), procedure(ASender: TObject)
        begin
          ToDoDblClick(ToDoList, ToDoList.SelectedIndex);
        end).Enabled := At >= 0;
      AddCommandItems(APopup, ['editor.addToDo']);
      APopup.AddItem(SRes(@SMenuEditItem), procedure(ASender: TObject)
        begin
          var Index := ToDoList.SelectedIndex;
          if (Index < 0) or (Index > High(ToDoPlaces)) then
            Exit;
          var Text := ToDoList.Items[Index].Caption;
          { the text after TODO (and its colon), without the place at the end }
          Text := Copy(Text, 1, Text.LastIndexOf('   '));
          if Text.StartsWith('TODO', True) then
            Text := Trim(Copy(Text, 5, MaxInt));
          if Text.StartsWith(':') then
            Text := Trim(Copy(Text, 2, MaxInt));
          if InputQuery(DialogCaption(SRes(@SMenuEditItem)), SRes(@SPromptToDo), Text) and (Trim(Text) <> '') then
            ChangeToDo(Index, Text);
        end).Enabled := At >= 0;
      APopup.AddItem(SRes(@SMenuDeleteItem), procedure(ASender: TObject)
        begin
          var Index := ToDoList.SelectedIndex;
          ChangeToDo(Index, '');
          ToDoList.SelectedIndex := Min(Index, ToDoList.Items.Count - 1);
        end).Enabled := At >= 0;
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SMenuCopyItem), procedure(ASender: TObject)
        begin
          if ToDoList.SelectedIndex >= 0 then
            Vcl.Clipbrd.Clipboard.AsText := ToDoList.Items[ToDoList.SelectedIndex].Caption;
        end).Enabled := At >= 0;
    end);
  SetListPanelMenu('events', Debugging.EventLog, nil, True);
  var EventsMenu := PanelMenuBuilds[High(PanelMenuBuilds)];
  SetPanelMenu('events', procedure(APopup: TPopupMenu)
    begin
      APopup.AddItem(SRes(@SEventAddComment), procedure(ASender: TObject)
        begin
          var Comment := '';
          if InputQuery(DialogCaption(SRes(@SEventAddComment)), SRes(@SPromptEventComment), Comment) then
            MessageArea.AddEventComment(Comment);
        end);
      APopup.AddSeparator;
      EventsMenu(APopup);
    end);
  SetListPanelMenu('modules', Debugging.ModuleList, nil, False);
  var ModulesMenu := PanelMenuBuilds[High(PanelMenuBuilds)];
  SetPanelMenu('modules', procedure(APopup: TPopupMenu)
    begin
      { the line: its base, then its path }
      var Chosen := Debugging.ModuleList.SelectedIndex;
      var Module := if Chosen >= 0 then ExtractFileName(Trim(Copy(Debugging.ModuleList.Items[Chosen].Caption,
        Pos(' ', Debugging.ModuleList.Items[Chosen].Caption), MaxInt))) else '';
      var IsOn := (Module <> '') and (Debugging.ModuleBreakpoints.IndexOf(Module) >= 0);
      APopup.AddItem((if IsOn then #$2713 + ' ' else '    ') + SRes(@SModuleBreakOnLoad), procedure(ASender: TObject)
        begin
          Debugging.SetModuleBreakpoint(Module, not IsOn);
        end).Enabled := Module <> '';
      AddCommandItems(APopup, ['run.addBreakpoint.module']);
      APopup.AddSeparator;
      ModulesMenu(APopup);
    end);
  SetListPanelMenu('callstack', Debugging.CallStack, Debugging.CallStackDblClick, False, ['run.inspect']);
  { Delphi's: View Locals (the frame's, in Local Variables), Toggle Breakpoint (on the frame's line) }
  var StackMenu: TPanelMenuBuild := nil;
  for var MenuIndex := 0 to High(PanelMenuIds) do
    if PanelMenuIds[MenuIndex] = 'callstack' then
      StackMenu := PanelMenuBuilds[MenuIndex];
  SetPanelMenu('callstack', procedure(APopup: TPopupMenu)
    begin
      var Chosen := Debugging.CallStack.SelectedIndex;
      var HasLine := (Chosen >= 0) and (Chosen <= High(Debugging.CallStackPlaces)) and FileExists(Debugging.CallStackPlaces[Chosen].FileName);
      APopup.AddItem(SRes(@SCallStackViewLocals), procedure(ASender: TObject)
        begin
          Debugging.CallStackSelect(Debugging.CallStack, Debugging.CallStack.SelectedIndex);
          ShowBottomPanel('locals');
        end).Enabled := Debugging.DebugPaused and (Chosen >= 0);
      APopup.AddItem(SRes(@SCmdRunToggleBreakpoint), procedure(ASender: TObject)
        begin
          var Place := Debugging.CallStackPlaces[Debugging.CallStack.SelectedIndex];
          ExecuteCommand('debug.toggleBreakpoint', Format('{"path":%s,"line":%d}', [JsonValueText(Place.FileName), Place.Line]));
        end).Enabled := HasLine;
      APopup.AddItem(SRes(@SSendToAssistant), procedure(ASender: TObject) begin Assistant.SendStopPlace; end).Enabled :=
        Assistant.CanSendStopPlace;
      APopup.AddSeparator;
      if Assigned(StackMenu) then
        StackMenu(APopup);
    end);
  { Local Variables: Inspect, Evaluate, the selected one as a watch, Copy }
  SetPanelMenu('locals', procedure(APopup: TPopupMenu)
    begin
      AddCommandItems(APopup, ['run.inspect', 'run.evaluate']);
      APopup.AddItem(SRes(@SSendToAssistant), procedure(ASender: TObject) begin Assistant.SendStopPlace; end).Enabled :=
        Assistant.CanSendStopPlace;
      APopup.AddSeparator;
      var Node := Debugging.LocalVariables.SelectedNode;
      APopup.AddItem(PlainCaption(SRes(@SCmdRunAddWatch)), procedure(ASender: TObject)
        begin
          if Assigned(Debugging.LocalVariables.SelectedNode) then
            Debugging.AddWatch(Debugging.LocalVariables.SelectedNode.Hint);
        end).Enabled := Assigned(Node) and (Node.Hint <> '');
      APopup.AddItem(SRes(@SStringsVisualizer), procedure(ASender: TObject)
        begin
          if Assigned(Debugging.LocalVariables.SelectedNode) then
            Debugging.ShowStringsVisualizer(Debugging.LocalVariables.SelectedNode.Hint);
        end).Enabled := Options.StringsVisualizer and Assigned(Node) and (Node.Hint <> '') and IsStringListValue(Node.Text);
      APopup.AddItem(SRes(@SMenuCopyItem), procedure(ASender: TObject)
        begin
          if Assigned(Debugging.LocalVariables.SelectedNode) then
            Vcl.Clipbrd.Clipboard.AsText := Debugging.LocalVariables.SelectedNode.Text;
        end).Enabled := Assigned(Node);
    end);
  { Watches (d7studio's WatchPopup): Edit Watch, Add Watch, Delete, Delete All, Copy }
  SetPanelMenu('watches', procedure(APopup: TPopupMenu)
    begin
      var At := Debugging.WatchIndexOf(Debugging.Watches.SelectedNode);
      APopup.AddItem(SRes(@SMenuEditWatch), procedure(ASender: TObject)
        begin
          Debugging.WatchDblClick(Debugging.Watches, Debugging.WatchIndexOf(Debugging.Watches.SelectedNode));
        end).Enabled := At >= 0;
      AddCommandItems(APopup, ['run.addWatch']);
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SMenuDeleteItem), procedure(ASender: TObject)
        begin
          var Index := Debugging.WatchIndexOf(Debugging.Watches.SelectedNode);
          if (Index >= 0) and (Index < Debugging.WatchExpressions.Count) then
          begin
            Debugging.WatchExpressions.Delete(Index);
            Debugging.RefreshWatches;
          end;
        end).Enabled := At >= 0;
      APopup.AddItem(SRes(@SMenuDeleteAll), procedure(ASender: TObject)
        begin
          Debugging.WatchExpressions.Clear;
          Debugging.RefreshWatches;
        end).Enabled := Debugging.WatchExpressions.Count > 0;
      APopup.AddSeparator;
      { on or off: this one, all of them }
      var Chosen := if (At >= 0) and (At < Debugging.WatchExpressions.Count) then Debugging.WatchExpressions[At] else '';
      var ChosenOn := (Chosen <> '') and (Debugging.DisabledWatches.IndexOf(Chosen) < 0);
      APopup.AddItem((if ChosenOn then #$2713 + ' ' else '    ') + SRes(@SMenuBreakEnabled), procedure(ASender: TObject)
        begin
          Debugging.SetWatchEnabled(Chosen, not ChosenOn);
        end).Enabled := Chosen <> '';
      APopup.AddItem(SRes(@SMenuEnableAll), procedure(ASender: TObject)
        begin
          Debugging.DisabledWatches.Clear;
          Debugging.RefreshWatches;
        end).Enabled := Debugging.DisabledWatches.Count > 0;
      APopup.AddItem(SRes(@SMenuDisableAll), procedure(ASender: TObject)
        begin
          Debugging.DisabledWatches.Assign(Debugging.WatchExpressions);
          Debugging.RefreshWatches;
        end).Enabled := Debugging.DisabledWatches.Count < Debugging.WatchExpressions.Count;
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SWatchMoveToGroup), procedure(ASender: TObject)
        begin
          var Group := Debugging.WatchGroups.Values[Chosen];
          if InputQuery(DialogCaption(SRes(@SWatchMoveToGroup)), SRes(@SPromptWatchGroup), Group) then
            Debugging.MoveWatchToGroup(Chosen, if SameText(Trim(Group), SRes(@SWatchGroupDefault)) then '' else Group);
        end).Enabled := Chosen <> '';
      { Break When Changed: a data breakpoint on it (the program paused: its address known) }
      APopup.AddItem(SRes(@SWatchBreakWhenChanged), procedure(ASender: TObject)
        begin
          Debugging.DebugWatch(Chosen);
        end).Enabled := (Chosen <> '') and Debugging.DebugPaused;
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SStringsVisualizer), procedure(ASender: TObject)
        begin
          if Assigned(Debugging.Watches.SelectedNode) then
            Debugging.ShowStringsVisualizer(Debugging.Watches.SelectedNode.Hint);
        end).Enabled := Options.StringsVisualizer and Assigned(Debugging.Watches.SelectedNode) and (Debugging.Watches.SelectedNode.Hint <> '') and
          IsStringListValue(Debugging.Watches.SelectedNode.Text);
      APopup.AddItem(SRes(@SMenuCopyItem), procedure(ASender: TObject)
        begin
          if Assigned(Debugging.Watches.SelectedNode) then
            Vcl.Clipbrd.Clipboard.AsText := Debugging.Watches.SelectedNode.Text;
        end).Enabled := Assigned(Debugging.Watches.SelectedNode);
      { the line is 'name = value': its two halves }
      APopup.AddItem(SRes(@SWatchCopyName), procedure(ASender: TObject)
        begin
          if Assigned(Debugging.Watches.SelectedNode) then
            Vcl.Clipbrd.Clipboard.AsText := WatchLineName(Debugging.Watches.SelectedNode.Text);
        end).Enabled := Assigned(Debugging.Watches.SelectedNode);
      APopup.AddItem(SRes(@SWatchCopyValue), procedure(ASender: TObject)
        begin
          if Assigned(Debugging.Watches.SelectedNode) then
            Vcl.Clipbrd.Clipboard.AsText := WatchLineValue(Debugging.Watches.SelectedNode.Text);
        end).Enabled := Assigned(Debugging.Watches.SelectedNode) and Debugging.Watches.SelectedNode.Text.Contains(' = ');
    end);
  { Breakpoints (d7studio's BreakItemPopup and BreakPopup): View Source, Delete, Properties (the condition), Add >,
    Delete All }
  SetPanelMenu('breakpoints', procedure(APopup: TPopupMenu)
    begin
      var At := Debugging.BreakpointList.SelectedIndex;
      APopup.AddItem(SRes(@SMenuViewSource), procedure(ASender: TObject)
        begin
          var Index := Debugging.BreakpointList.SelectedIndex;
          if (Index < 0) or (Index >= Debugging.DebugBreakpoints.Count) then
            Exit;
          var Key := Debugging.DebugBreakpoints[Index];
          var Place := Default(TCodePlace);
          Place.FileName := Copy(Key, 1, Pos('|', Key) - 1);
          Place.Line := StrToIntDef(Copy(Key, Pos('|', Key) + 1, MaxInt), 1);
          Place.Column := 1;
          GoToPlace(Place);
        end).Enabled := At >= 0;
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SMenuDeleteItem), procedure(ASender: TObject)
        begin
          var Index := Debugging.BreakpointList.SelectedIndex;
          if (Index < 0) or (Index >= Debugging.DebugBreakpoints.Count) then
            Exit;
          Debugging.DeleteBreakpoints([Debugging.DebugBreakpoints[Index]]);
          Debugging.BreakpointList.SelectedIndex := Min(Index, Debugging.BreakpointList.Items.Count - 1);
        end).Enabled := At >= 0;
      APopup.AddItem(SRes(@SMenuItemProperties), procedure(ASender: TObject)
        begin
          Debugging.BreakpointDblClick(Debugging.BreakpointList, Debugging.BreakpointList.SelectedIndex);
        end).Enabled := At >= 0;
      var IsOn := (At >= 0) and (At < Debugging.DebugBreakpoints.Count) and Debugging.BreakpointEnabled(Debugging.DebugBreakpoints[At]);
      APopup.AddItem((if IsOn then #$2713 + ' ' else '    ') + SRes(@SMenuBreakEnabled), procedure(ASender: TObject)
        begin
          var Index := Debugging.BreakpointList.SelectedIndex;
          if (Index >= 0) and (Index < Debugging.DebugBreakpoints.Count) then
            Debugging.SetBreakpointEnabled(Debugging.DebugBreakpoints[Index], not Debugging.BreakpointEnabled(Debugging.DebugBreakpoints[Index]));
        end).Enabled := At >= 0;
      APopup.AddSeparator;
      AddCommandItems(APopup, ['>' + PlainCaption(SRes(@SCmdRunAddBreakpoint)), 'run.addBreakpoint.source',
        'run.addBreakpoint.address', 'run.addBreakpoint.data', 'run.addBreakpoint.module', '<']);
      { the chosen one's group, all its breakpoints on or off }
      var Group := '';
      if (At >= 0) and (At < Debugging.DebugBreakpoints.Count) then
      begin
        var Extra := Debugging.BreakpointExtra(Debugging.DebugBreakpoints[At]);
        Group := Extra.S['group'];
        Extra.Free;
      end;
      APopup.AddItem(SRes(@SMenuEnableGroup), procedure(ASender: TObject)
        begin
          Debugging.SetBreakpointGroupEnabled(Group, True);
        end).Enabled := Group <> '';
      APopup.AddItem(SRes(@SMenuDisableGroup), procedure(ASender: TObject)
        begin
          Debugging.SetBreakpointGroupEnabled(Group, False);
        end).Enabled := Group <> '';
      APopup.AddSeparator;
      APopup.AddItem(SRes(@SMenuEnableAll), procedure(ASender: TObject)
        begin
          for var Index := 0 to Debugging.DebugBreakpoints.Count - 1 do
            Debugging.SetBreakpointEnabled(Debugging.DebugBreakpoints[Index], True);
        end).Enabled := Debugging.DisabledBreakpoints.Count > 0;
      APopup.AddItem(SRes(@SMenuDisableAll), procedure(ASender: TObject)
        begin
          for var Index := 0 to Debugging.DebugBreakpoints.Count - 1 do
            Debugging.SetBreakpointEnabled(Debugging.DebugBreakpoints[Index], False);
        end).Enabled := Debugging.DisabledBreakpoints.Count < Debugging.DebugBreakpoints.Count;
      APopup.AddItem(SRes(@SMenuDeleteAll), procedure(ASender: TObject)
        begin
          var All: TArray<string> := nil;
          for var Key in Debugging.DebugBreakpoints do
            All := All + [Key];
          Debugging.DeleteBreakpoints(All);
        end).Enabled := Debugging.DebugBreakpoints.Count > 0;
    end);
end;

function TIdeShell.PanelById(const AId: string): TDockPanel;
begin
  for var Panel in Panels do
    if Panel.PanelId = AId then
      Exit(Panel);
  Result := nil;
end;

procedure TIdeShell.ShowPanelMenu(APanel: TDockPanel; const AScreenPos: TPoint);
begin
  var Host := HostOfPanel(APanel.PanelId);
  if Host = nil then
    Exit;
  FreeAndNil(PanelPopup);
  var Popup := TPopupMenu.Create(Self);
  PanelPopup := Popup;
  PanelPopupFor := APanel.PanelId;
  { the panel's own items first }
  for var Index := 0 to High(PanelMenuIds) do
    if PanelMenuIds[Index] = APanel.PanelId then
      PanelMenuBuilds[Index](Popup);
  { the plugins' (menu.addContextItem with the panel's id), on its chosen line }
  var Chosen := '';
  if (APanel.Content is TListBox) and (TListBox(APanel.Content).SelectedIndex >= 0) then
    Chosen := TListBox(APanel.Content).Items[TListBox(APanel.Content).SelectedIndex].Caption
  else if (APanel.Content = Output) and Assigned(Output.Selected) then
    Chosen := Output.Selected.SubItems[1]
  else if (APanel.Content is TTreeView) and Assigned(TTreeView(APanel.Content).SelectedNode) then
    Chosen := TTreeView(APanel.Content).SelectedNode.Text;
  UiApi.AddContextItems(Popup, APanel.PanelId, Chosen);
  if Popup.Items.Count > 0 then
    Popup.AddSeparator;
  { then the docking items, the same on every panel: Docking > (the other sides, Float), Auto Hide. No Close:
    under the panel's own items it reads as closing what they are about (the caption's button closes the panel) }
  var Docking := Popup.AddSubmenu(SRes(@SDocking));
  var Targets: TArray<TDockHost> := [LeftDock, RightDock, BottomDock];
  var Titles := [SRes(@SDockLeft), SRes(@SDockRight), SRes(@SDockBottom), SRes(@SDockFloat), SRes(@SDockAutoHide)];
  for var Index := 0 to 4 do
  begin
    if (Index < 3) and (Targets[Index] = Host) then
      Continue;
    var Holder := TCaptionMenuHolder.Create(Popup);
    Holder.Shell := Self;
    Holder.PanelId := APanel.PanelId;
    Holder.Kind := if Index < 3 then 0 else Index - 2;
    if Index < 3 then
      Holder.Target := Targets[Index];
    Holder.At := AScreenPos;
    if Index <= 3 then
    begin
      if Index = 3 then
        Docking.AddSeparator;
      Docking.AddItem(Titles[Index], Holder.Click);
    end
    else
    begin
      { Delphi's Dock Bottom (Full Width), and the tabs' side, before Auto Hide }
      var FullWidth := Docking.AddItem(SRes(@SDockBottomFullWidth), procedure(ASender: TObject)
        begin
          Options.BottomFullWidth := not Options.BottomFullWidth;
          if Options.BottomFullWidth and (HostOfPanel(PanelPopupFor) <> BottomDock) then
            MoveDockPanel(PanelPopupFor, BottomDock);
          Settings.ApplyDockOptions;
          Settings.SaveOptions;
        end);
      FullWidth.Checked := Options.BottomFullWidth and (Host = BottomDock);
      var TabsMenu := Popup.AddSubmenu(SRes(@SDockTabs));
      var Current := if Host = LeftDock then Options.LeftTabs else if Host = RightDock then Options.RightTabs else Options.BottomTabs;
      for var Side in ['top', 'bottom', 'left', 'right'] do
      begin
        var Item := TabsMenu.AddItem(SRes(if Side = 'top' then @SDockTabsTop else if Side = 'bottom' then @SDockTabsBottom
          else if Side = 'left' then @SDockTabsLeft else @SDockTabsRight), Settings.TabSideHandler(Host, Side));
        Item.RadioItem := True;
        Item.Checked := (Current = Side) or ((Current = '') and (Side = 'top'));
      end;
      Popup.AddItem(Titles[Index], Holder.Click);
    end;
  end;
  Popup.Popup(AScreenPos.X, AScreenPos.Y);
end;

procedure TIdeShell.EditorTabChanged(ASender: TObject; ATabIndex: Integer);
begin
  if Assigned(Tabs.ActivePage) then
    EmitEvent('module.activated', ['path', Tabs.ActivePage.Hint]);
  UpdateChrome;
  FormDesigner.PlaceDesigns;
  FillInstances;
  var Design := FormDesigner.ActiveDesign;
  if Assigned(Design) then
  begin
    FormDesigner.LastDesign := Design;
    RefreshStructure;
  end
  else
    RefreshCodeStructure;
  { the model viewer shows the unit that was in front, looking again when it comes to the front }
  if Assigned(ModelViewer) then
    if ModelViewer.Owns(Tabs.ActivePage) then
      ModelViewer.Refresh
    else
      ModelViewer.RememberUnit(Tabs.ActivePage);
end;

procedure TIdeShell.RefreshStructure;

  procedure AddChildren(ANode: TTreeNode; AParent: Vcl.Base.Controls.TControl);
  begin
    for var Index := 0 to AParent.ChildCount - 1 do
    begin
      var Child := AParent.Children[Index];
      if Child.Owner <> FormDesigner.LastDesign.Surface then
        Continue;
      var Node := ANode.AddChild(Child.Name, Child.ClassName);
      Node.Hint := Child.Name;
      AddChildren(Node, Child);
    end;
  end;

begin
  StructureIsCode := False;
  StructureSignature := '';
  StructureMarkLines := nil;
  StructureMarkNodes := nil;
  Structure.RootNodes.Clear;
  if FormDesigner.LastDesign = nil then
    Exit;
  var Root := TTreeNode(Structure.RootNodes.Add);
  Root.Text := FormDesigner.LastDesign.Surface.Name;
  Root.Hint := '';
  AddChildren(Root, FormDesigner.LastDesign.Surface);
  Root.Expanded := True;
end;

{ a light read of a unit: enough for the structure view, not a parser }
procedure TIdeShell.RefreshCodeStructure;
begin
  var Editor := ActiveEditor;
  if Editor = nil then
    Exit;
  var Signature := Tabs.ActivePage.Hint + '|' + IntToStr(Editor.Lines.Count) + '|' + IntToStr(Length(Editor.Text));
  if StructureIsCode and (Signature = StructureSignature) then
    Exit;
  StructureSignature := Signature;
  StructureIsCode := True;
  StructureMarkLines := nil;
  StructureMarkNodes := nil;
  StructureFollowed := -1;
  Structure.RootNodes.Clear;
  { the code insight's outline of the editor's text (the cache parses it only when it changed) }
  var Outline := CodeInsight.Outlines.Outline(Tabs.ActivePage.Hint, Editor.Text);
  var Root := TTreeNode(Structure.RootNodes.Add);
  Root.Text := ExtractFileName(Tabs.ActivePage.Hint);
  var UsesNode := Root.AddChild(SRes(@SStructureUses));
  var TypesNode := Root.AddChild(SRes(@SStructureTypes));
  var RoutinesNode := Root.AddChild(SRes(@SStructureRoutines));
  for var UnitName in Outline.UsedUnits do
    UsesNode.AddChild(UnitName);
  { the used units' lines }
  var UsedIndex := 0;
  for var Index := 0 to Outline.Root.Count - 1 do
    if Outline.Root[Index].Kind = okUses then
      for var Used := 0 to Outline.Root[Index].Count - 1 do
      begin
        if UsedIndex < UsesNode.Children.Count then
          UsesNode.Children[UsedIndex].Tag := Outline.Root[Index][Used].Line;
        Inc(UsedIndex);
      end;
  { types with their members; a class's methods' bodies under it too }
  var ClassNodes := TStringList.Create;
  try
    ClassNodes.CaseSensitive := False;
    for var TypeNode in Outline.Types do
    begin
      var Node := TypesNode.AddChild(TypeNode.Name, TypeNode.Detail);
      Node.Tag := TypeNode.Line;
      MarkStructure(TypeNode.Line, Node);
      ClassNodes.AddObject(TypeNode.Name, Node);
      for var Index := 0 to TypeNode.Count - 1 do
      begin
        var Member := TypeNode[Index];
        if Member.Kind in [okField, okMethod, okProperty, okEnumValue, okConst] then
        begin
          var MemberNode := Node.AddChild(Member.Name, Member.Detail);
          MemberNode.Tag := Member.Line;
          MarkStructure(Member.Line, MemberNode);
        end;
      end;
    end;
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Routine := Outline.Root[Index];
      if Routine.Kind <> okRoutine then
        Continue;
      { a unit's routines are their bodies (the interface only declares them) }
      if (Outline.UnitKind = 'unit') and not Routine.InImplementation then
        Continue;
      var Dot := Pos('.', Routine.Name);
      if Dot > 0 then
      begin
        { a method of a class declared here is already under the class (its members, as Delphi lists them);
          one of a class declared elsewhere: under the class's name in the routines }
        var Owner := Copy(Routine.Name, 1, Dot - 1);
        if ClassNodes.IndexOf(Owner) >= 0 then
        begin
          { its body: the method's node under the class }
          var ClassNode := TTreeNode(ClassNodes.Objects[ClassNodes.IndexOf(Owner)]);
          var MethodName := Copy(Routine.Name, Dot + 1, MaxInt);
          for var Child := 0 to ClassNode.Children.Count - 1 do
            if SameText(ClassNode.Children[Child].Text, MethodName) then
            begin
              MarkStructure(Routine.Line, ClassNode.Children[Child]);
              Break;
            end;
          Continue;
        end;
        var OwnerKey := 'body:' + Owner;
        var OwnerIndex := ClassNodes.IndexOf(OwnerKey);
        var OwnerNode: TTreeNode;
        if OwnerIndex >= 0 then
          OwnerNode := TTreeNode(ClassNodes.Objects[OwnerIndex])
        else
        begin
          OwnerNode := RoutinesNode.AddChild(Owner);
          ClassNodes.AddObject(OwnerKey, OwnerNode);
        end;
        var MethodNode := OwnerNode.AddChild(Copy(Routine.Name, Dot + 1, MaxInt), Routine.Detail);
        MethodNode.Tag := Routine.Line;
        MarkStructure(Routine.Line, MethodNode);
        OwnerNode.Expanded := True;
      end
      else
      begin
        var RoutineNode := RoutinesNode.AddChild(Routine.Name, Routine.Detail);
        RoutineNode.Tag := Routine.Line;
        MarkStructure(Routine.Line, RoutineNode);
      end;
    end;
  finally
    ClassNodes.Free;
  end;
  Root.Expanded := True;
  UsesNode.Expanded := False;
  TypesNode.Expanded := True;
  RoutinesNode.Expanded := True;
end;

procedure TIdeShell.LinesCommand(const AWhat: string);
begin
  var Editor := ActiveEditor;
  if Editor = nil then
    Exit;
  var First, Last: Integer;
  if Editor.SelectionAvailable then
  begin
    First := Min(Editor.SelectionStartPosition.Line, Editor.SelectionEndPosition.Line);
    Last := Max(Editor.SelectionStartPosition.Line, Editor.SelectionEndPosition.Line);
    { a selection ending at a line's start does not take that line }
    var Ending := if Editor.SelectionEndPosition.Line >= Editor.SelectionStartPosition.Line then Editor.SelectionEndPosition
      else Editor.SelectionStartPosition;
    if (Last > First) and (Ending.Char <= 1) then
      Dec(Last);
  end
  else
  begin
    if AWhat = 'sort' then
      Exit;
    First := Editor.TextPosition.Line;
    Last := First + 1;
  end;
  Last := Min(Last, Editor.Lines.Count - 1);
  if Last <= First then
    Exit;
  var Lines := TStringList.Create;
  try
    for var Index := First to Last do
      Lines.Add(Editor.Lines[Index]);
    var Text := '';
    if AWhat = 'join' then
    begin
      Text := TrimRight(Lines[0]);
      for var Index := 1 to Lines.Count - 1 do
        if Trim(Lines[Index]) <> '' then
        begin
          { a line comment at the end would swallow what follows it: the lines stay apart there }
          if Text.Contains('//') then
            Text := Text + sLineBreak + Lines[Index]
          else
            Text := Text + (if Text = '' then '' else ' ') + Trim(Lines[Index]);
        end;
    end
    else
    begin
      Lines.Sort;
      Text := string.Join(sLineBreak, Lines.ToStringArray);
    end;
    Editor.SelectionStartPosition := GetPosition(1, First);
    Editor.SelectionEndPosition := GetPosition(Length(Editor.Lines[Last]) + 1, Last);
    Editor.SelectedText := Text;
  finally
    Lines.Free;
  end;
end;

procedure TIdeShell.FoldCommand(const AWhat: string);
var
  Editor: TCodeEditor;

  { the fold range that starts on a declaration's line, else the first one after it that starts on a "begin"
    (a routine's body, after its local declarations) - its first line, 0 when there is none }
  function RangeLineOf(ALine: Integer): Integer;
  begin
    Result := 0;
    var Ranges := Editor.AllCodeFoldingRanges;
    var After := 0;
    for var Index := 0 to Ranges.AllCount - 1 do
    begin
      var Range := Ranges[Index];
      if (Range = nil) or not Range.Collapsable then
        Continue;
      if Range.FromLine = ALine then
        Exit(ALine);
      if (Range.FromLine > ALine) and ((After = 0) or (Range.FromLine < After)) and (Range.FromLine <= Editor.Lines.Count) and
        Trim(Editor.Lines[Range.FromLine - 1]).ToLower.StartsWith('begin') then
        After := Range.FromLine;
    end;
    Result := After;
  end;

  procedure Fold(ALine: Integer);
  begin
    if ALine > 0 then
      Editor.CollapseAll(ALine, ALine);
  end;

begin
  Editor := ActiveEditor;
  if (Editor = nil) or not Editor.FoldingExists then
    Exit;
  var Ranges := Editor.AllCodeFoldingRanges;
  var CaretLine := Editor.TextPosition.Line + 1;
  if AWhat = 'toggle' then
  begin
    { the innermost block around the caret: folded - open, else fold }
    var Best: TTextEditorCodeFoldingRange := nil;
    for var Index := 0 to Ranges.AllCount - 1 do
    begin
      var Range := Ranges[Index];
      if (Range = nil) or not Range.Collapsable or (Range.FromLine > CaretLine) or (Range.ToLine < CaretLine) then
        Continue;
      if (Best = nil) or (Range.FromLine > Best.FromLine) then
        Best := Range;
    end;
    if Best = nil then
      Exit;
    if Best.Collapsed then
      Editor.ExpandAll(Best.FromLine, Best.FromLine)
    else
    begin
      Editor.CollapseAll(Best.FromLine, Best.FromLine);
      Editor.TextPosition := GetPosition(1, Best.FromLine - 1);
    end;
  end
  else if AWhat = 'unit' then
  begin
    { the folds no other fold holds }
    for var Index := 0 to Ranges.AllCount - 1 do
    begin
      var Range := Ranges[Index];
      if (Range = nil) or not Range.Collapsable then
        Continue;
      var Held := False;
      for var Other := 0 to Ranges.AllCount - 1 do
        if (Other <> Index) and Assigned(Ranges[Other]) and Ranges[Other].Collapsable and
          (Ranges[Other].FromLine <= Range.FromLine) and (Ranges[Other].ToLine >= Range.ToLine) and
          ((Ranges[Other].FromLine < Range.FromLine) or (Ranges[Other].ToLine > Range.ToLine)) then
        begin
          Held := True;
          Break;
        end;
      if not Held then
        Fold(Range.FromLine);
    end;
  end
  else if (AWhat = 'current') or (AWhat = 'uncurrent') then
  begin
    { the innermost: the latest start among the blocks around the caret (an unfold: a folded one) }
    var Best: TTextEditorCodeFoldingRange := nil;
    for var Index := 0 to Ranges.AllCount - 1 do
    begin
      var Range := Ranges[Index];
      if (Range = nil) or not Range.Collapsable or (Range.FromLine > CaretLine) or (Range.ToLine < CaretLine) then
        Continue;
      if (AWhat = 'uncurrent') and not Range.Collapsed then
        Continue;
      if (Best = nil) or (Range.FromLine > Best.FromLine) then
        Best := Range;
    end;
    if Best = nil then
      Exit;
    if AWhat = 'current' then
    begin
      Editor.CollapseAll(Best.FromLine, Best.FromLine);
      { the caret on the folded line (Delphi's), not pushed past the hidden ones }
      Editor.TextPosition := GetPosition(1, Best.FromLine - 1);
    end
    else
      Editor.ExpandAll(Best.FromLine, Best.FromLine);
  end
  else if AWhat = 'regions' then
  begin
    for var Index := 0 to Ranges.AllCount - 1 do
      if Assigned(Ranges[Index]) and (Ranges[Index].FromLine <= Editor.Lines.Count) and
        Trim(Editor.Lines[Ranges[Index].FromLine - 1]).ToUpper.StartsWith('{$REGION') then
        Fold(Ranges[Index].FromLine);
  end
  else
  begin
    var Outline := CodeInsight.Outlines.Outline(Tabs.ActivePage.Hint, Editor.Text);
    if AWhat = 'types' then
    begin
      for var TypeNode in Outline.Types do
        Fold(RangeLineOf(TypeNode.Line));
    end
    else if AWhat = 'nested' then
    begin
      { the routines declared in a routine (its children) }
      for var Index := 0 to Outline.Root.Count - 1 do
        if Outline.Root[Index].Kind in [okRoutine, okMethod] then
          for var Child := 0 to Outline.Root[Index].Count - 1 do
            if Outline.Root[Index][Child].Kind = okRoutine then
              Fold(RangeLineOf(Outline.Root[Index][Child].Line));
    end
    else
      for var Index := 0 to Outline.Root.Count - 1 do
        if (Outline.Root[Index].Kind = okRoutine) and ((Outline.UnitKind <> 'unit') or Outline.Root[Index].InImplementation) then
          Fold(RangeLineOf(Outline.Root[Index].Line));
  end;
  Editor.Invalidate;
end;

procedure TIdeShell.MarkStructure(ALine: Integer; ANode: TTreeNode);
begin
  if ALine <= 0 then
    Exit;
  StructureMarkLines := StructureMarkLines + [ALine];
  StructureMarkNodes := StructureMarkNodes + [ANode];
end;

{ the node the caret is in (the last one starting on or before its line) selected, its parents opened; not while
  the structure view has the focus (it is being used) }
procedure TIdeShell.FollowCaretInStructure;
begin
  var Editor := ActiveEditor;
  if not StructureIsCode or (Editor = nil) or Structure.Focused then
    Exit;
  var CaretLine := Editor.TextPosition.Line + 1;
  if CaretLine = StructureFollowed then
    Exit;
  StructureFollowed := CaretLine;
  var Best := -1;
  for var Index := 0 to High(StructureMarkLines) do
    if (StructureMarkLines[Index] <= CaretLine) and ((Best < 0) or (StructureMarkLines[Index] >= StructureMarkLines[Best])) then
      Best := Index;
  if Best < 0 then
    Exit;
  var Node := StructureMarkNodes[Best];
  if Structure.SelectedNode = Node then
    Exit;
  var Opened := False;
  var Parent := Node.Parent;
  while Assigned(Parent) do
  begin
    if not Parent.Expanded then
    begin
      Parent.Expanded := True;
      Opened := True;
    end;
    Parent := Parent.Parent;
  end;
  if Opened then
    Structure.BuildFlatList;
  Structure.SelectNode(Node);
end;

procedure TIdeShell.GoToStructureNode(ANode: TTreeNode);
begin
  var Editor := ActiveEditor;
  if Assigned(ANode) and (ANode.Tag > 0) and Assigned(Editor) then
  begin
    RecordPlace;
    { the line's start (the editor's columns count from 1) }
    Editor.TextPosition := GetPosition(1, ANode.Tag - 1);
    Editor.SetFocus;
  end;
end;

{ a form's component chosen in the designer too; the code's nodes go to their line by a double click }
procedure TIdeShell.StructureSelected(ANode: TTreeNode);
begin
  if StructureIsCode or (FormDesigner.LastDesign = nil) or (ANode = nil) then
    Exit;
  var Designer := FormDesigner.LastDesign.Designer;
  if ANode.Parent = nil then
    Designer.Select(nil)
  else if ANode.Hint <> '' then
    Designer.SelectComponent(FormDesigner.LastDesign.Surface.FindComponent(ANode.Hint));
end;

{ where a form class's published section takes a field (before its first method) and a method
  (at its end); False: no such class }
function FormClassSlots(ALines: TStrings; const AFormClass: string; out AFieldAt, AMethodAt: Integer): Boolean;
begin
  AFieldAt := -1;
  AMethodAt := -1;
  var ClassLine, LastLine: Integer;
  if not FormClassLines(ALines, AFormClass, ClassLine, LastLine) then
    Exit(False);
  { the section: after "published" (or the class line) to the next visibility word or the end }
  var SectionStart := ClassLine + 1;
  for var Index := ClassLine + 1 to ALines.Count - 1 do
  begin
    var Word := LowerCase(Trim(ALines[Index]));
    if Word = 'published' then
    begin
      SectionStart := Index + 1;
      Break;
    end;
    if (Word = 'end;') or (Word = 'end') then
      Break;
  end;
  AMethodAt := ALines.Count;
  for var Index := SectionStart to ALines.Count - 1 do
  begin
    var Word := LowerCase(Trim(ALines[Index]));
    if (Word = 'end;') or (Word = 'end') or (Word = 'private') or (Word = 'protected') or (Word = 'public') or
      (Word = 'published') or Word.StartsWith('strict ') then
    begin
      AMethodAt := Index;
      Break;
    end;
    if (AFieldAt < 0) and (Word.StartsWith('procedure ') or Word.StartsWith('function ') or
      Word.StartsWith('property ') or Word.StartsWith('constructor ') or Word.StartsWith('destructor ')) then
      AFieldAt := Index;
  end;
  if AFieldAt < 0 then
    AFieldAt := AMethodAt;
  Result := True;
end;

procedure TIdeShell.InspectorEventDblClick(ASender: TObject; const AEventName: string);
begin
  { the inspector that asked: the IDE's, or the menu designer's (a menu item) }
  var Target := if ASender is TObjectInspector then TObjectInspector(ASender).Component else Inspector.Component;
  if not (Target is TPersistent) then
    Exit;
  var OwnerPath: string;
  var Component := EventOwner(Target, OwnerPath);
  if Component = nil then
    Exit;
  var Design := FormDesigner.DesignOf(Component);
  if Assigned(Design) then
    CreateEventHandler(Design, TPersistent(Target), AEventName);
end;

procedure TIdeShell.InspectorEditorClass(ASender: TObject; AItem: TInspectorItem; var AClass: TInspectorEditorClass);
begin
  var OwnerPath: string;
  var Component := EventOwner(AItem.Instance, OwnerPath);
  if (Component = nil) or (FormDesigner.DesignOf(Component) = nil) then
    Exit;
  if AItem.Kind = iikEvent then
    AClass := TDesignEventEditor
  else if (Component is TMenuBar) and SameText(AItem.Name, 'Items') and
    ((AItem.Instance = Component) or (AItem.Instance is TMenuItem)) then
    AClass := TMenuBarItemsEditor
  { the platform's CSS: a class from the project's sheet, the control's own declarations }
  else if (AItem.Instance is Vcl.Base.Controls.TControl) and SameText(AItem.Name, 'StyleClass') then
    AClass := TStyleClassEditor
  else if (AItem.Instance is Vcl.Base.Controls.TControl) and SameText(AItem.Name, 'Style') then
    AClass := TStyleTextEditor
  else if Assigned(AClass) and AClass.InheritsFrom(TCollectionInspectorEditor) then
    AClass := TDesignCollectionEditor;
end;

type
  { the palette's menu: a sort }
  TPaletteSortHolder = class(TComponent)
  public
    Shell: TIdeShell;
    Sort: TIdePaletteSort;
    procedure Click(Sender: TObject);
  end;

procedure TPaletteSortHolder.Click(Sender: TObject);
begin
  Shell.Palette.Sort := Sort;
  Shell.Options.PaletteSort := Ord(Sort);
  Shell.Settings.SaveOptions;
end;

function TIdeShell.ConfigurePalette(AShow: Boolean): Vcl.WinForms.TWinForm;
begin
  var Dialog := ModalDialog(PlainCaption(SRes(@SMenuConfigurePalette)), dsMedium);
  var Classes := Palette.AllClasses;
  var Boxes := TListBox.Create(Dialog);
  Boxes.Parent := Dialog;
  Boxes.ShowCheckBoxes := True;
  for var ItemClass in Classes do
    Boxes.Items.Add(ItemClass.ClassName).Checked := not Palette.IsHidden(ItemClass);
  DialogButtons(Dialog);
  Result := Dialog;
  if not AShow then
    Exit;
  try
    ArrangeDialog(Dialog, []);
    if Dialog.ShowModal = mrOk then
      for var Index := 0 to High(Classes) do
        Palette.SetHidden(Classes[Index], not Boxes.Items[Index].Checked);
  finally
    Dialog.Free;
  end;
  Result := nil;
end;

procedure TIdeShell.BuildPaletteMenu(APopup: TPopupMenu);
begin
  { d7studio's CompPopup: Add to Form (the chosen component, as a double click), Sort > }
  APopup.AddItem(SRes(@SMenuAddToForm), procedure(ASender: TObject)
    begin
      FormDesigner.PalettePlace(Palette, Palette.SelectedClass);
    end).Enabled := FormDesigner.CanPlaceComponent(FormDesigner.ActiveDesign, Palette.SelectedClass);
  { Jump to Category >: the pages }
  var Jump := APopup.AddSubmenu(SRes(@SMenuJumpToCategory));
  for var PageName in Palette.PageNames do
  begin
    Jump.AddItem(PageName, ClickWith(PageName, procedure(AName: string) begin Palette.JumpToPage(AName); end));
  end;
  { Add to Favorites (or Remove, on one that is) }
  var Chosen := Palette.SelectedClass;
  APopup.AddItem(SRes(if Palette.IsFavorite(Chosen) then @SMenuRemoveFavorite else @SMenuAddFavorite),
    procedure(ASender: TObject)
    begin
      Palette.SetFavorite(Chosen, not Palette.IsFavorite(Chosen));
      { the palette bars show the favourites too }
      FormDesigner.PlaceDesigns;
    end).Enabled := Assigned(Chosen);
  APopup.AddSeparator;
  var Sorting := APopup.AddSubmenu(SRes(@SPaletteSort));
  var Titles := [SRes(@SPaletteSortPalette), SRes(@SPaletteSortName), SRes(@SPaletteSortRecent),
    SRes(@SPaletteSortMostUsed)];
  for var Index := 0 to High(Titles) do
  begin
    var Holder := TPaletteSortHolder.Create(APopup);
    Holder.Shell := Self;
    Holder.Sort := TIdePaletteSort(Index);
    Sorting.AddItem((if Ord(Palette.Sort) = Index then #$2713 + ' ' else '    ') + Titles[Index], Holder.Click);
  end;
  { a component template: placed, or deleted (its file) }
  var Template := Palette.SelectedTemplate;
  if Template <> '' then
  begin
    APopup.AddItem(SRes(@SMenuAddToForm), procedure(ASender: TObject)
      begin
        FormDesigner.PaletteTemplate(Palette, Template);
      end).Enabled := Assigned(FormDesigner.ActiveDesign);
    APopup.AddItem(SRes(@SMenuDeleteItem), procedure(ASender: TObject)
      begin
        System.SysUtils.DeleteFile(TPath.Combine(TemplatesFolder, Template + '.form'));
        System.SysUtils.DeleteFile(TPath.Combine(TemplatesFolder, Template + '.json'));
        FormDesigner.LoadComponentTemplates;
      end);
  end;
  APopup.AddSeparator;
  APopup.AddItem(SRes(@SMenuConfigurePalette), procedure(ASender: TObject) begin ConfigurePalette; end);
end;

function TIdeShell.AddToRepository(const AFormFile, ATitle: string): Boolean;
begin
  Result := False;
  var UnitFile := ChangeFileExt(AFormFile, '.pas');
  if (Trim(ATitle) = '') or not FileExists(AFormFile) or not FileExists(UnitFile) then
    Exit;
  var Target := TPath.Combine(RepositoryFolder, Trim(ATitle));
  { the item's own file, opened from there }
  if SameText(ExpandFileName(Target), ExtractFileDir(ExpandFileName(AFormFile))) then
    Exit(True);
  { an item this one replaces: how it is listed stays, in the user's repository as in the IDE's or a library's }
  var Info := TPath.Combine(Target, 'item.json');
  var Replaced := RepositoryItemFolder(Trim(ATitle));
  ForceDirectories(Target);
  if (Replaced <> '') and not FileExists(Info) and FileExists(TPath.Combine(Replaced, 'item.json')) then
    TFile.Copy(TPath.Combine(Replaced, 'item.json'), Info);
  for var Old in TDirectory.GetFiles(Target, '*.form') do
  begin
    DeleteFile(Old);
    DeleteFile(ChangeFileExt(Old, '.pas'));
  end;
  TFile.Copy(UnitFile, TPath.Combine(Target, ExtractFileName(UnitFile)), True);
  TFile.Copy(AFormFile, TPath.Combine(Target, ExtractFileName(AFormFile)), True);
  Result := True;
end;

function IsUnitName(const AName: string): Boolean;
begin
  Result := IsValidIdent(AName, True);
  for var Part in AName.Split(['.']) do
    Result := Result and not IsReservedWord(Part);
end;

{ AText in AList, case ignored }
function IsListed(const AText: string; const AList: TArray<string>): Boolean;
begin
  for var Item in AList do
    if SameText(Item, AText) then
      Exit(True);
  Result := False;
end;

function TIdeShell.RepositoryItems: TArray<string>;
begin
  Result := nil;
  for var Library_ in [RepositoryFolder] + TemplateLibraries + [ShippedRepository] do
    if DirectoryExists(Library_) then
      for var Folder in TDirectory.GetDirectories(Library_) do
        if (Length(TDirectory.GetFiles(Folder, '*.form')) > 0) and not IsListed(ExtractFileName(Folder), Result) then
          Result := Result + [ExtractFileName(Folder)];
end;

procedure TIdeShell.ApplyRepositoryChanges(const AOld, AItems: TArray<string>);
begin
  for var Index := 0 to Min(High(AOld), High(AItems)) do
  begin
    var Folder := TPath.Combine(RepositoryFolder, AOld[Index]);
    if not DirectoryExists(Folder) then
      Continue;
    if AItems[Index] = '' then
      TDirectory.Delete(Folder, True)
    { a name changed in its case only too }
    else if AItems[Index] <> AOld[Index] then
    begin
      { (TDirectory.Move moves the files one by one: nothing for a name changed in its case only) }
      if not RenameFile(Folder, TPath.Combine(RepositoryFolder, AItems[Index])) then
        RaiseLastOSError;
    end;
  end;
end;

function TIdeShell.RepositoryItemTitle(const AName: string): string;
begin
  var Item: TRepositoryItem;
  var Folder := RepositoryItemFolder(AName);
  Result := if (Folder <> '') and ReadRepositoryItem(Folder, Item) then Item.Title else AName;
end;

function TIdeShell.RepositoryItemFolder(const ATitle: string): string;
begin
  for var Library_ in [RepositoryFolder] + TemplateLibraries + [ShippedRepository] do
  begin
    Result := TPath.Combine(Library_, ATitle);
    if (Library_ <> '') and DirectoryExists(Result) then
      Exit;
  end;
  Result := '';
end;

procedure TIdeShell.LoadTemplateLibraries;
begin
  TemplateLibraries := nil;
  var ListFile := ExtractFilePath(RecentFile) + 'template-libraries.txt';
  if FileExists(ListFile) then
    for var Line in TFile.ReadAllLines(ListFile, TEncoding.UTF8) do
      if Trim(Line) <> '' then
        TemplateLibraries := TemplateLibraries + [Trim(Line)];
end;

procedure TIdeShell.SaveTemplateLibraries;
begin
  TAtomicFile.WriteAllText(ExtractFilePath(RecentFile) + 'template-libraries.txt', string.Join(sLineBreak, TemplateLibraries) +
    sLineBreak, True);
end;

procedure TEditWindow.WindowClose(ASender: TObject; var AAction: TCloseAction);
begin
  AAction := caFree;
end;

procedure TEditWindow.WindowShortCut(var AMsg: TWMKey; var AHandled: Boolean);
begin
  { (what acts on the caret or a selection is the tab's editor's: not from here) }
  var WindowKeys: TArray<string> := ['file.save', 'file.saveAll', 'window.next', 'window.list', 'project.build',
    'project.compile', 'run.run', 'run.withoutDebugging', 'view.newEditWindow', 'file.close'];
  var Command := CommandForShortcut(KeyShortcutText(AMsg.CharCode, GetKeyState(VK_SHIFT) < 0, GetKeyState(VK_CONTROL) < 0,
    (AMsg.Msg = WM_SYSKEYDOWN) or (GetKeyState(VK_MENU) < 0)));
  if (Command = nil) or not IsListed(Command.Name, WindowKeys) then
    Exit;

  AHandled := True;
  if SameText(Command.Name, 'file.close') then
  begin
    Close;
    Exit;
  end;
  { the file shown here is the one meant, not the tab in front }
  if SameText(Command.Name, 'file.save') or SameText(Command.Name, 'view.newEditWindow') then
    (Page.PageControl as TPageControl).ActivePage := Page;
  { Ctrl+S with nothing to save is no error }
  if Command.IsAvailable then
    ExecuteCommand(Command.Name);
end;

function TIdeShell.NewEditWindow(AEditor: TCodeEditor): TEditWindow;
begin
  Result := nil;
  if AEditor = nil then
    Exit;
  var Group: TSharedEditorGroup := nil;
  for var Index := 0 to AEditor.ComponentCount - 1 do
    if AEditor.Components[Index] is TSharedEditorGroup then
      Group := TSharedEditorGroup(AEditor.Components[Index]);
  if Group = nil then
  begin
    Group := TSharedEditorGroup.Create(AEditor);
    Group.Primary := AEditor;
  end;
  Result := TEditWindow.CreateNew(AEditor);
  Result.Page := AEditor.Parent as TPageTabSheet;
  { numbered after the tab, which is the file's first window }
  var Number := 2;
  for var I := 0 to AEditor.ComponentCount - 1 do
    if (AEditor.Components[I] is TEditWindow) and (AEditor.Components[I] <> Result) then
      Inc(Number);
  Result.Caption := Format('%s:%d', [Result.Page.Caption, Number]);
  Result.OnShortCut := Result.WindowShortCut;
  Result.Position := poOwnerFormCenter;
  Result.SetBounds(0, 0, 900, 640);
  Result.OnClose := Result.WindowClose;
  Result.View := TCodeEditor.Create(Result);
  Result.View.Parent := Result;
  Result.View.Align := alClient;
  Result.View.AssignEditorSettings(AEditor);
  Result.View.OnMinimapClose := EditorMinimapClose;
  Group.AddView(Result.View);
  Result.View.TextPosition := AEditor.TextPosition;
end;

function TIdeShell.EditWindowsOf(AEditor: TCodeEditor): TArray<TEditWindow>;
begin
  Result := nil;
  for var I := 0 to AEditor.ComponentCount - 1 do
    if AEditor.Components[I] is TEditWindow then
      Result := Result + [TEditWindow(AEditor.Components[I])];
end;

function NameInFormFile(const AFileName: string): string;
begin
  Result := '';
  for var Line in TFile.ReadAllLines(AFileName, TEncoding.UTF8) do
  begin
    var Head := Trim(Line);
    if Head.StartsWith('form ') and (Pos(':', Head) > 0) then
      Exit(Trim(Copy(Head, 6, Pos(':', Head) - 6)));
  end;
end;

function TIdeShell.AddFormFiles(const AUnitName, AUnitText, AFormText: string): TDesign;
begin
  var Folder := ProjectArea.NewFileFolder;
  TFile.WriteAllText(Folder + AUnitName + '.pas', AUnitText, TEncoding.UTF8);
  TFile.WriteAllText(Folder + AUnitName + '.form', AFormText, TEncoding.UTF8);
  AddToProgram(AUnitName);
  OpenFolder(FFolder);
  OpenToType(Folder + AUnitName + '.pas');
  Result := FormDesigner.OpenDesign(Folder + AUnitName + '.form');
end;

function TIdeShell.UseRepositoryItem(const ATitle, AName, AUnitName, ACaption: string): TDesign;
begin
  Result := nil;
  var Source := RepositoryItemFolder(ATitle);
  if (FFolder = '') or (Source = '') then
    Exit;
  var Forms := TDirectory.GetFiles(Source, '*.form');
  if Length(Forms) = 0 then
    Exit;
  var OldUnitName := ChangeFileExt(ExtractFileName(Forms[0]), '');
  var OldUnit := ChangeFileExt(Forms[0], '.pas');
  if not FileExists(OldUnit) then
    Exit;
  { the form's name in its file ("form Form1: TForm1 {"); the unit's own (Unit1, Delphi's) may be another }
  var OldName := NameInFormFile(Forms[0]);
  if OldName = '' then
    OldName := OldUnitName;
  { the name the item asks for, the project's next free one; the unit the next UnitN }
  var Item: TRepositoryItem;
  ReadRepositoryItem(Source, Item);
  var NewName := if AName <> '' then AName else FreeFormName(Item.FormPrefix);
  var NewUnitName := if AUnitName <> '' then AUnitName else FreeName('Unit', '.pas', '.form');
  { the class, the form and what is named after them (Form1Def): renamed as a word and as the start of one; then
    the unit's name (unit Unit1; 'Unit1.form') }
  var Renamer := TRegEx.Create('\b(T?)' + OldName + '([^0-9]|$)');
  var UnitText := RepositoryItemText(Source, ReadSourceText(OldUnit));
  { (the unit's own name first: LoginDialogUnit starts with its form's) }
  if not SameText(OldUnitName, OldName) then
    UnitText := TRegEx.Create('\b' + OldUnitName + '\b').Replace(UnitText, NewUnitName);
  UnitText := Renamer.Replace(UnitText, '$1' + NewName + '$2');
  var FormText := Renamer.Replace(RepositoryItemText(Source, ReadSourceText(Forms[0])), '$1' + NewName + '$2');
  if SameText(OldUnitName, OldName) then
    UnitText := UnitText.Replace('''' + NewName + '.form''', '''' + NewUnitName + '.form''').Replace('unit ' + NewName + ';',
      'unit ' + NewUnitName + ';');
  if ACaption <> '' then
  begin
    { the form's own Caption: two spaces in, before its controls }
    var Found := TRegEx.Match(FormText, '(?m)^  Caption = .*$');
    if Found.Success then
      FormText := Copy(FormText, 1, Found.Index - 1) + '  Caption = ' + JsonQuote(ACaption) +
        (if Found.Value.EndsWith(#13) then #13 else '') + Copy(FormText, Found.Index + Found.Length, MaxInt);
  end;
  Result := AddFormFiles(NewUnitName, UnitText, FormText);
end;

{ a Register procedure's RegisterComponents: onto the palette's list, on that page }
var
  { what the Register procedures running now registered (RunRegisterProcs) }
  GRegistered: TArray<TClass>;

procedure IdeRegisterComponents(const APage: string; AComponentClasses: array of TComponentClass);
begin
  for var ComponentClass in AComponentClasses do
  begin
    { the page's text may live in the package: copied }
    RegisterFormClasses([TPersistentClass(ComponentClass)], Copy(APage, 1, MaxInt));
    GRegistered := GRegistered + [TClass(ComponentClass)];
  end;
end;

{ the texts beside a package (lang\<code>.lang), read now and with every change of the language }
function PackageTexts(const AFileName: string): string;
begin
  Result := ExtractFilePath(AFileName) + 'lang';
end;

procedure AddPackageTexts(const AFileName: string);
begin
  var Folder := PackageTexts(AFileName);
  if not DirectoryExists(Folder) then
    Exit;
  TLang.Instance.AddFolder(Folder);
  var Current := TPath.Combine(Folder, CurrentLangCode + '.lang');
  if FileExists(Current) then
    LoadLangFile(Current);
end;

{ a design package's Register procedures (its REGPROCS table), RegisterComponents onto the palette; the classes they
  registered }
function RunRegisterProcs(AHandle: HMODULE): TArray<TClass>;
begin
  Result := nil;
  var Table := PRegProcs(GetProcAddress(AHandle, 'REGPROCS'));
  if not Assigned(Table) then
    Exit;
  var Before := Classes.RegisterComponentsProc;
  Classes.RegisterComponentsProc := IdeRegisterComponents;
  GRegistered := nil;
  try
    { what they add to the IDE itself (RegisterIdeExpert) is the package's }
    RegisterExpertsOf(AHandle, procedure
      begin
        for var Index := 1 to Table^.Count do
          if Assigned(Table^.Procs[Index].Proc) then
            Table^.Procs[Index].Proc();
      end);
  finally
    Classes.RegisterComponentsProc := Before;
    Result := GRegistered;
    GRegistered := nil;
  end;
end;

const
  {$I IdeCorePackages.inc}

var
  { the units of the core packages (upper case, as packages export them) and the package of each }
  CoreUnits: TDictionary<string, string>;

{ the units of AFileName that a core package (IdeCorePackages.inc) has too - two copies of a unit in one process
  (the package uses it without requiring its package, so the compiler put a copy in): 'UNIT (package)', ', '
  between them, '' when none }
function CorePackageConflicts(const AFileName: string): string;
begin
  Result := '';
  if not Assigned(CoreUnits) then
  begin
    CoreUnits := TDictionary<string, string>.Create;
    for var Package in IdeCorePackages do
    begin
      { the loaded one, else the one it would load: a core package the IDE has not loaded (vcleditorcode comes with
        its design package) is protected all the same }
      var Module := GetModuleHandle(PChar(Package + '.fpl'));
      var PackageFile := '';
      if Module <> 0 then
        PackageFile := GetModuleName(Module)
      else
        PackageFile := FileSearch(Package + '.fpl', ExtractFilePath(ParamStr(0)) + ';' + GetEnvironmentVariable('PATH'));
      if PackageFile = '' then
        Continue;
      var Units := autofree PackageUnitNames(PackageFile);
      for var UnitName in Units do
        CoreUnits.AddOrSetValue(UnitName, Package);
    end;
  end;

  var Count := 0;
  var Units := autofree PackageUnitNames(AFileName);
  for var UnitName in Units do
  begin
    var Package: string;
    if not CoreUnits.TryGetValue(UnitName, Package) then
      Continue;
    Inc(Count);
    if Count <= 5 then
      Result := Result + (if Result <> '' then ', ' else '') + UnitName + ' (' + Package + ')';
  end;
  if Count > 5 then
    Result := Result + Format(' +%d', [Count - 5]);
end;

function TIdeShell.InstallDesignPackage(const AFileName: string): string;
begin
  Result := '';
  for var Installed in InstalledPackages do
    if SameText(Installed.FileName, AFileName) then
      Exit;
  { a statically linked IDE has its own copy of every platform unit: a package would bring a second }
  if GetModuleHandle('vcl.fpl') = 0 then
    Exit(SRes(@SPackageStaticIde));
  { built against the packages it would load with (their stamped interfaces, LumiAbi): beside it, then the IDE's }
  { the IDE's: where the vcl.fpl it runs on is - not its own folder when the packages come from the path (the
    pilots' copy in out\: every package was "not found" there and nothing installed) }
  var Mismatch := MismatchedPackages(AFileName, [ExtractFilePath(AFileName),
    ExtractFilePath(GetModuleName(GetModuleHandle('vcl.fpl'))), ExtractFilePath(ParamStr(0))]);
  if Mismatch <> '' then
    Exit(Format(SRes(@SPackageAbiMismatch), [ChangeFileExt(ExtractFileName(AFileName), ''), Mismatch]));
  { the IDE's core packages are protected: no second copy of one of their units }
  { (the IDE's own experts are made with it: not looked through at each start) }
  var Conflict := '';
  if not IsExpertFile(AFileName) then
    try
      Conflict := CorePackageConflicts(AFileName);
    except
      { a damaged file: LoadPackage says what Windows says of it }
      on E: EStreamError do
        Conflict := '';
    end;
  if Conflict <> '' then
    Exit(Format(SRes(@SPackageCoreConflict), [ChangeFileExt(ExtractFileName(AFileName), ''), Conflict]));
  var Package := Default(TInstalledPackage);
  Package.FileName := AFileName;
  StartupStep(Format(SRes(@SSplashPackage), [ExtractFileName(AFileName)]));
  try
    Package.Handle := LoadPackage(AFileName);
  except
    on E: Exception do
      Exit(E.Message);
  end;
  AddPackageTexts(AFileName);
  try
    Package.Components := RunRegisterProcs(Package.Handle);
  except
    { half an expert is none }
    on E: Exception do
    begin
      Result := E.Message;
      ReleaseExpertsOf(Package.Handle);
      TLang.Instance.RemoveFolder(PackageTexts(AFileName));
    end;
  end;
  if Result <> '' then
  begin
    UnloadPackage(Package.Handle);
    Exit;
  end;
  InstalledPackages := InstalledPackages + [Package];
  KeepWaiting(AFileName, '');
  FormDesigner.FillPalette;
end;

procedure TIdeShell.KeepWaiting(const AFileName, AReason: string);
begin
  for var Index := High(WaitingPackages) downto 0 do
    if SameText(WaitingPackages[Index].FileName, AFileName) then
      Delete(WaitingPackages, Index, 1);
  if AReason = '' then
    Exit;
  var Waiting: TWaitingPackage;
  Waiting.FileName := AFileName;
  Waiting.Reason := AReason;
  WaitingPackages := WaitingPackages + [Waiting];
end;

function TIdeShell.WaitingReason(const AFileName: string): string;
begin
  Result := '';
  for var Waiting in WaitingPackages do
    if SameText(Waiting.FileName, AFileName) then
      Exit(Waiting.Reason);
end;

procedure TIdeShell.OfferPackageRebuild;
begin
  if (WaitingPackages = nil) or Vcl.Base.Forms.Application.Unattended then
    Exit;
  { its .fpk beside it, or above the out folder it was built into }
  var Sources: TArray<string> := nil;
  var Names := '';
  for var Waiting in WaitingPackages do
  begin
    Log(Format(SRes(@SPackageNotLoaded), [Waiting.FileName, Waiting.Reason]), okError);
    var Folder := ExtractFilePath(Waiting.FileName);
    var Source := ChangeFileExt(ExtractFileName(Waiting.FileName), '.fpk');
    for var Place in [Folder + Source, ExtractFilePath(ExcludeTrailingPathDelimiter(Folder)) + Source] do
      if FileExists(Place) then
      begin
        Sources := Sources + [Place];
        Names := Names + ChangeFileExt(Source, '') + sLineBreak;
        Break;
      end;
  end;
  if Sources = nil then
  begin
    Notify(SRes(@SPackagesNotLoaded));
    Exit;
  end;
  if ShowMessageBox(Format(SRes(@SPackagesRebuildAsk), [Names]), mkConfirmation, [mbnYes, mbnNo]) <> IDYES then
    Exit;
  for var Source in Sources do
    BuildAndInstallPackage(Source);
end;

function TIdeShell.PlatformDesignFiles: TArray<string>;
begin
  Result := nil;
  var Vcl := GetModuleHandle('vcl.fpl');
  if Vcl = 0 then
    Exit;
  var Names := TStringList.Create;
  try
    Names.Sorted := True;
    for var FileName in TDirectory.GetFiles(ExtractFilePath(GetModuleName(Vcl)), 'dcl*.fpl') do
      Names.Add(FileName);
    Result := Names.ToStringArray;
  finally
    Names.Free;
  end;
end;

function TIdeShell.LoadPlatformDesignPackage(const AFileName: string): string;
begin
  Result := '';
  var Package := Default(TInstalledPackage);
  Package.FileName := AFileName;
  StartupStep(Format(SRes(@SSplashPackage), [ExtractFileName(AFileName)]));
  try
    Package.Handle := LoadPackage(AFileName);
  except
    on E: Exception do
      Exit(E.Message);
  end;
  StartupStep(Format(SRes(@SSplashRegister), [ExtractFileName(AFileName)]));
  Package.Components := RunRegisterProcs(Package.Handle);
  PlatformDesignPackages := PlatformDesignPackages + [Package];
end;

procedure TIdeShell.LoadPlatformDesignPackages;
begin
  for var FileName in PlatformDesignFiles do
    { one turned off in Component > Install Packages: not loaded; one that does not load (built against other
      packages): the others still do, the palette lacks its components }
    if not PackageListed(Options.DisabledPackages, FileName) then
      LoadPlatformDesignPackage(FileName);
end;

{ the module a class's code is in }
function ModuleOfClass(AClass: TClass): HMODULE;
var
  Info: Win32.System.Memory.MEMORY_BASIC_INFORMATION;
begin
  Result := 0;
  if Win32.System.Memory.VirtualQuery(Pointer(AClass), @Info, SizeOf(Info)) = SizeOf(Info) then
    Result := HMODULE(Info.AllocationBase);
end;

function TIdeShell.DesignsUsingPackage(AHandle: HMODULE): TArray<TDesign>;
begin
  Result := nil;
  for var Open in FormDesigner.Designs do
    for var Index := 0 to Open.Surface.ComponentCount - 1 do
      if ModuleOfClass(Open.Surface.Components[Index].ClassType) = AHandle then
      begin
        Result := Result + [Open];
        Break;
      end;
end;

{ the package unloaded, what its experts added to the IDE before it }
procedure TIdeShell.UnloadWithExperts(const APackage: TInstalledPackage);
begin
  var HadExperts := HasExperts(APackage.Handle);
  ReleaseExpertsOf(APackage.Handle);
  TLang.Instance.RemoveFolder(PackageTexts(APackage.FileName));
  UnloadPackage(APackage.Handle);
  if HadExperts then
  begin
    BuildMenu;
    BuildToolBar;
  end;
end;

function TIdeShell.TakeOutProjectPackages: TArray<TTakenPackage>;
begin
  Result := nil;
  if FFolder = '' then
    Exit;
  var Folder := IncludeTrailingPathDelimiter(ExpandFileName(FFolder));
  for var Index := High(InstalledPackages) downto 0 do
  begin
    var Installed := InstalledPackages[Index];
    if not SameText(Copy(ExpandFileName(Installed.FileName), 1, Length(Folder)), Folder) then
      Continue;
    var Taken := Default(TTakenPackage);
    Taken.FileName := Installed.FileName;
    for var Design in DesignsUsingPackage(Installed.Handle) do
      Taken.Designs := Taken.Designs + [FormDesigner.TakeOutDesign(Design)];
    Palette.SetClasses(nil, nil, nil);
    if Inspector.Component <> nil then
      Inspector.Component := nil;
    UnloadWithExperts(Installed);
    Delete(InstalledPackages, Index, 1);
    Result := Result + [Taken];
  end;
  if Length(Result) > 0 then
    FormDesigner.FillPalette;
end;

procedure TIdeShell.BringBackPackages(const ATaken: TArray<TTakenPackage>);
begin
  for var Taken in ATaken do
  begin
    var Failure := InstallDesignPackage(Taken.FileName);
    if Failure <> '' then
      Log(ExtractFileName(Taken.FileName) + ': ' + Failure, okError);
    for var Design in Taken.Designs do
      FormDesigner.BringBackDesign(Design);
  end;
end;

function TIdeShell.UninstallDesignPackage(const AFileName: string): Boolean;
begin
  Result := False;
  var At := -1;
  for var Index := 0 to High(InstalledPackages) do
    if SameText(InstalledPackages[Index].FileName, AFileName) then
      At := Index;
  if At < 0 then
    Exit;
  var PackageHandle := InstalledPackages[At].Handle;
  { a form being designed has one of its components: closing those forms offered (Delphi refused) }
  var Using := DesignsUsingPackage(PackageHandle);
  if Length(Using) > 0 then
  begin
    if Vcl.Base.Forms.Application.Unattended then
      Exit;
    var Names := '';
    for var Design in Using do
      Names := Names + ExtractFileName(Design.FileName) + sLineBreak;
    if ShowMessageBox(SRes(@SPackageCloseForms, [ExtractFileName(AFileName), Names]), mkConfirmation, [mbnYes, mbnNo]) <> IDYES then
      Exit;
    for var Design in Using do
    begin
      Tabs.ActivePage := Design.Page;
      if not CloseActive then
        Exit;
    end;
    if Length(DesignsUsingPackage(PackageHandle)) > 0 then
      Exit;
  end;
  { unsaved work in an expert's window }
  if not ExpertsCanClose(PackageHandle) then
    Exit;
  Palette.SetClasses(nil, nil, nil);
  if Inspector.Component <> nil then
    Inspector.Component := nil;
  UnloadWithExperts(InstalledPackages[At]);
  Delete(InstalledPackages, At, 1);
  FormDesigner.FillPalette;
  Result := True;
end;

function TIdeShell.ApplyPackageList(const AFiles: TArray<string>; const AEnabled: TArray<Boolean>): string;
begin
  Result := '';
  { what waits now is decided anew below }
  var WaitedBefore := WaitingPackages;
  WaitingPackages := nil;
  { gone from the list or unchecked: unloaded }
  for var Installed in Copy(InstalledPackages) do
  begin
    var Wanted := False;
    for var Index := 0 to High(AFiles) do
      if SameText(AFiles[Index], Installed.FileName) and AEnabled[Index] then
        Wanted := True;
    if not Wanted and not UninstallDesignPackage(Installed.FileName) then
      Result := Result + Format(SRes(@SPackagesInUse), [ExtractFileName(Installed.FileName)]) + sLineBreak;
  end;
  { checked: loaded }
  var Disabled: TArray<string> := nil;
  for var Index := 0 to High(AFiles) do
    if AEnabled[Index] then
    begin
      var Failure := InstallDesignPackage(AFiles[Index]);
      if Failure <> '' then
      begin
        KeepWaiting(AFiles[Index], Failure);
        { one that waited for this already is no news }
        var Known := False;
        for var Before in WaitedBefore do
          Known := Known or SameText(Before.FileName, AFiles[Index]) and (Before.Reason = Failure);
        if not Known then
          Result := Result + ExtractFileName(AFiles[Index]) + ': ' + Failure + sLineBreak;
      end;
    end
    else
      Disabled := Disabled + [AFiles[Index]];
  Options.DisabledPackages := string.Join(';', Disabled);
  SaveInstalledPackages;
end;

procedure TIdeShell.InstallPackagesDialog;
type
  TPackageRow = record
    FileName: string;
    Platform_: Boolean;
  end;
begin
  var Dialog := ModalDialog(PlainCaption(SRes(@SCmdComponentInstallPackages)), dsLarge);
  try
    { Delphi's: Design packages - every one, the platform's (dcl*.fpl beside vcl.fpl, loaded at the start) and the
      ones added, by what each is (its version resource; its name when it has none), checked: loaded; the chosen
      one's file under the list; Add..., Remove, Edit, Components }
    var Platform_ := PlatformDesignFiles;
    var PlatformList := string.Join(';', Platform_);
    var Rows: TArray<TPackageRow> := nil;
    var Heading := TLabel.Create(Dialog);
    Heading.Parent := Dialog;
    Heading.Caption := SRes(@SPackagesDesign);
    var Tools := NewListTools(Dialog);
    var List := NewNameList(Dialog, Dialog, SRes(@SColumnName), 640);
    List.ShowCheckBoxes := True;
    Heading.FocusControl := List;
    var PathLabel := TLabel.Create(Dialog);
    PathLabel.Parent := Dialog;
    PathLabel.Caption := ' ';
    var LoadedNow := function(AFile: string): Boolean
      begin
        Result := False;
        for var Package in PlatformDesignPackages do
          Result := Result or SameText(Package.FileName, AFile);
      end;
    var RowTitle := function(AFile: string): string
      begin
        Result := IdeHelp.PackageInfo(AFile).Description;
        if Result = '' then
          Result := ChangeFileExt(ExtractFileName(AFile), '');
      end;
    { the platform's are turned off (their check box), not removed }
    var Remove: TToolItem := nil;
    var Chosen := function: Integer
      begin
        Result := List.SelectedIndex;
        if Result > High(Rows) then
          Result := -1;
      end;
    { the chosen package's file under the list, and whether it can be removed }
    var ShowChosen := procedure
      begin
        var At := Chosen();
        PathLabel.Caption := if At >= 0 then Rows[At].FileName else ' ';
        { one that is not loaded: why }
        if (At >= 0) and (WaitingReason(Rows[At].FileName) <> '') then
          PathLabel.Caption := WaitingReason(Rows[At].FileName);
        if Assigned(Remove) then
        begin
          Remove.Enabled := (At >= 0) and not Rows[At].Platform_ and not IsExpertFile(Rows[At].FileName);
          Tools.Invalidate;
        end;
      end;
    { a row where its title sorts it }
    var AddRow: TProc<string, Boolean, Boolean> := procedure(AFile: string; AChecked, APlatform: Boolean)
      begin
        var Title := RowTitle(AFile);
        var At := 0;
        while (At < List.Items.Count) and (AnsiCompareText(List.Items[At].Caption, Title) <= 0) do
          Inc(At);
        var Row := Default(TPackageRow);
        Row.FileName := AFile;
        Row.Platform_ := APlatform;
        Insert(Row, Rows, At);
        var Item := Vcl.ListView.TListItem(List.Items.Insert(At));
        Item.Caption := Title;
        Item.Checked := AChecked;
      end;
    for var FileName in Platform_ do
      AddRow(FileName, LoadedNow(FileName), True);
    for var Installed in InstalledPackages do
      AddRow(Installed.FileName, True, False);
    for var Waiting in WaitingPackages do
      AddRow(Waiting.FileName, True, False);
    for var Off in Options.DisabledPackages.Split([';']) do
      if (Off <> '') and not PackageListed(PlatformList, Off) then
        AddRow(Off, False, False);
    AddListTool(Tools, 'add', SRes(@SPackagesAdd), procedure
      begin
        var FileDialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
        try
          FileDialog.Filter := 'lumi packages (*.fpl)|*.fpl';
          if FileDialog.Execute(Handle) then
          begin
            for var Row in Rows do
              if SameText(Row.FileName, FileDialog.FileName) then
                Exit;
            AddRow(FileDialog.FileName, True, False);
          end;
        finally
          FileDialog.Free;
        end;
      end);
    Remove := AddListTool(Tools, 'trash', SRes(@SPackagesRemove), procedure
      begin
        var At := Chosen();
        if (At < 0) or Rows[At].Platform_ or IsExpertFile(Rows[At].FileName) then
          Exit;
        Delete(Rows, At, 1);
        List.DeleteAndSelectNext;
        ShowChosen();
      end);
    { Edit: the package's source (.fpk beside it, else under the platform's source folder) in the editor, the dialog
      closed as by OK }
    var SourceOf := function(AFile: string): string
      begin
        Result := ChangeFileExt(AFile, '.fpk');
        if not FileExists(Result) then
          Result := PackageSourceFile(AFile, ExtractFileName(Result));
        if not FileExists(Result) then
          Result := '';
      end;
    var EditSource := '';
    AddListTool(Tools, 'pen', SRes(@SPackagesEdit), procedure
      begin
        var At := Chosen();
        if At < 0 then
          Exit;
        EditSource := SourceOf(Rows[At].FileName);
        if EditSource = '' then
          Vcl.Base.Dialogs.ShowMessageBox(Format(SRes(@SPackagesNoSource), [ExtractFileName(Rows[At].FileName)]))
        else
          Dialog.ModalResult := mrOk;
      end);
    { Components: what the package registered (its Register procedures), by palette page }
    AddListTool(Tools, 'list-bullet', SRes(@SPackagesComponents), procedure
      begin
        var At := Chosen();
        if At < 0 then
          Exit;
        PackageComponentsDialog(Rows[At].FileName, List.Items[At].Caption);
      end);
    List.OnSelect := ToolButtonHandler(ShowChosen);
    DialogButtons(Dialog);
    ArrangeDialog(Dialog, []);
    if List.Items.Count > 0 then
    begin
      List.SelectedIndex := 0;
      ShowChosen();
    end;
    ShowChosen();
    if Dialog.ShowModal <> mrOk then
      Exit;
    var Paths: TArray<string> := nil;
    var Enabled: TArray<Boolean> := nil;
    var PlatformWanted := '';
    for var Index := 0 to High(Rows) do
      if Rows[Index].Platform_ then
      begin
        if List.Items[Index].Checked then
          PlatformWanted := PlatformWanted + ';' + Rows[Index].FileName;
      end
      else
      begin
        Paths := Paths + [Rows[Index].FileName];
        Enabled := Enabled + [List.Items[Index].Checked];
      end;
    var Failures := ApplyPackageList(Paths, Enabled);
    { the platform's: turned on, loaded now; turned off, not loaded from the next start (a form being designed may
      have their components, and they register into the IDE's own lists: not unloaded while it runs) }
    var PlatformOff: TArray<string> := nil;
    for var FileName in Platform_ do
    begin
      var Wanted := PackageListed(PlatformWanted, FileName);
      if not Wanted then
        PlatformOff := PlatformOff + [FileName];
      if Wanted and not LoadedNow(FileName) then
      begin
        var Failure := LoadPlatformDesignPackage(FileName);
        if Failure <> '' then
          Failures := Failures + ExtractFileName(FileName) + ': ' + Failure + sLineBreak;
        FormDesigner.FillPalette;
      end
      else if not Wanted and LoadedNow(FileName) then
        Failures := Failures + Format(SRes(@SPackagesNextStart), [ExtractFileName(FileName)]) + sLineBreak;
    end;
    if Length(PlatformOff) > 0 then
    begin
      Options.DisabledPackages := string.Join(';', TArray<string>([Options.DisabledPackages]) + PlatformOff).Trim([';']);
      Settings.SaveOptions;
    end;
    if Failures <> '' then
      Vcl.Base.Dialogs.ShowMessageBox(Failures.TrimRight);
    { Delphi's Edit: the package's source, and the package editor on it }
    if EditSource <> '' then
    begin
      OpenFile(EditSource);
      PackageEditor.ShowEditor(EditSource);
    end;
  finally
    Dialog.Free;
  end;
end;

procedure TIdeShell.PackageComponentsDialog(const AFileName, ATitle: string);
begin
  var Classes_: TArray<TClass> := nil;
  for var Package in PlatformDesignPackages + InstalledPackages do
    if SameText(Package.FileName, AFileName) then
      Classes_ := Package.Components;
  var Dialog := ModalDialog(Format(SRes(@SPackagesComponentsOf), [ATitle]), dsMedium);
  try
    { each with its palette icon, its palette page and what it is for (the palette's tooltip), by name }
    var List := TListBox.Create(Dialog);
    List.Parent := Dialog;
    var Names := TStringList.Create;
    try
      Names.Sorted := True;
      for var ComponentClass in Classes_ do
        Names.AddObject(ComponentClass.ClassName, TObject(ComponentClass));
      for var Index := 0 to Names.Count - 1 do
      begin
        var ComponentClass := TClass(Names.Objects[Index]);
        var Item := List.Items.Add(ComponentClass.ClassName + '   ' + FormClassCategory(ComponentClass));
        var Svg := FormClassIcon(ComponentClass);
        if Svg <> '' then
        begin
          var IconName := 'component:' + ComponentClass.ClassName;
          if not TSvgIconRegistry.Contains(IconName) then
            TSvgIconRegistry.AddSvg(IconName, Svg);
          Item.IconName := IconName;
        end;
        { the description is drawn as HTML: its text escaped }
        Item.Description := ComponentDescription(ComponentClass).Replace('&', '&amp;').Replace('<', '&lt;')
          .Replace('>', '&gt;');
      end;
    finally
      Names.Free;
    end;
    DialogButtons(Dialog);
    ArrangeDialog(Dialog, []);
    Dialog.ShowModal;
  finally
    Dialog.Free;
  end;
end;

{ the IDE's packages whose units AFileName has compiled in: missing from its requires }
function PackagesOfUnitsIn(const AFileName: string): TArray<string>;
begin
  Result := nil;
  var Units := autofree PackageUnitNames(AFileName);
  { the platform's packages: where the vcl.fpl the IDE runs on is - its own folder, unless it runs from elsewhere
    (the pilots' copy in out\: nothing was found there, the requires stayed as they were and the package did not
    install) }
  var Folder := ExtractFileDir(GetModuleName(GetModuleHandle('vcl.fpl')));
  if (Folder = '') or not TDirectory.Exists(Folder) then
    Folder := ExtractFileDir(LumiExePath);
  if not TDirectory.Exists(Folder) then
    Folder := ExtractFileDir(ParamStr(0));
  for var PackageFile in TDirectory.GetFiles(Folder, '*.fpl') do
  begin
    var Name := ChangeFileExt(ExtractFileName(PackageFile), '');
    if Name.StartsWith('dcl', True) then
      Continue;
    var Theirs := autofree PackageUnitNames(PackageFile);
    for var UnitName in Theirs do
      if Units.IndexOf(UnitName) >= 0 then
      begin
        Result := Result + [Name];
        Break;
      end;
  end;
end;

function TIdeShell.BuildAndInstallPackage(const APackageFile: string): Boolean;
begin
  Result := False;
  { nobody answers a box in an unattended run }
  var Tell: TProc<string, Boolean> := procedure(AText: string; AFailed: Boolean)
    begin
      if Vcl.Base.Forms.Application.Unattended then
        Log(AText, if AFailed then okError else okInfo)
      else
        ShowMessageBox(AText, if AFailed then mkError else mkInformation);
    end;
  var Name := ChangeFileExt(ExtractFileName(APackageFile), '');
  var Active := FFolder;
  try
    FFolder := ExcludeTrailingPathDelimiter(ExtractFilePath(APackageFile));
    { once more after its requires were completed }
    for var Pass := 1 to 2 do
    begin
      ProjectArea.BuildWithDependencies('build');
      if not LastBuildOk then
      begin
        Tell(Format(SRes(@SPackageBuildFailed), [Name]), True);
        Exit;
      end;
      var Missing := PackagesOfUnitsIn(LastOutput);
      if (Missing = nil) or (Pass = 2) then
        Break;
      for var Package in Missing do
        PackageEditor.AddRequires(APackageFile, Package);
      Log(Format(SRes(@SPackageRequiresAdded), [Name, string.Join(', ', Missing)]));
    end;
  finally
    FFolder := Active;
  end;

  var Output := LastOutput;
  var Failure := InstallDesignPackage(Output);
  if Failure <> '' then
  begin
    Tell(Failure, True);
    Exit;
  end;
  SaveInstalledPackages;
  Result := True;
  var Components := '';
  for var Installed in InstalledPackages do
    if SameText(Installed.FileName, Output) then
      for var ComponentClass in Installed.Components do
        Components := Components + sLineBreak + ComponentClass.ClassName;
  if Components = '' then
    Tell(Format(SRes(@SPackageInstalled), [Name]), False)
  else
    Tell(Format(SRes(@SPackageInstalledComponents), [Name]) + sLineBreak + Components, False);
end;

procedure TIdeShell.SaveInstalledPackages;
begin
  var Files: TArray<string> := nil;
  { the experts are found where they are }
  for var Installed in InstalledPackages do
    if not IsExpertFile(Installed.FileName) then
      Files := Files + [Installed.FileName];
  for var Waiting in WaitingPackages do
    if not IsExpertFile(Waiting.FileName) then
      Files := Files + [Waiting.FileName];
  Options.Packages := string.Join(';', Files);
  Settings.SaveOptions;
end;

{ the commands that only read }
function ReadOnlyCommand(const AId: string): Boolean;
begin
  Result := (AId = 'ide.state') or (AId = 'editor.text') or (AId = 'designer.state') or (AId = 'designer.formText') or
    (AId = 'debug.state') or (AId = 'git.status') or (AId = 'messages.list') or (AId = 'ide.insight') or
    AId.StartsWith('insight.') or (AId = 'debug.locals') or (AId = 'debug.callStack') or (AId = 'form.components') or
    (AId = 'project.info') or (AId = 'designer.previewData') or (AId = 'api.lookup') or (AId = 'app.windows') or
    (AId = 'app.controls') or (AId = 'app.capture');
end;

{ MCP (an agent such as the claude CLI, through lumi mcp): the commands it uses most as tools of their own - the
  rest through the commands and call tools }
procedure RegisterIdeMcpTools;
begin
  SetMcpServerInfo('lumiStudio', IdeVersion);
  { whole answers first (IdeAgentApi): they spare the steps the others are }
  for var Id in ['verify.run', 'run.capture', 'api.lookup', 'app.windows', 'app.controls', 'app.click', 'app.type'] do
    RegisterMcpTool(Id, ReadOnlyCommand(Id));
  RegisterMcpTool('app.capture', True, False, 'file');
  for var Id in ['ide.state', 'editor.text', 'designer.state', 'designer.formText', 'debug.state', 'git.status',
    'messages.list', 'ide.openFolder', 'ide.openFile', 'editor.setText', 'file.save', 'file.saveAll', 'ide.build',
    'project.compile', 'project.build', 'run.run', 'run.runTests', 'run.reset', 'run.pause', 'run.stepOver',
    'run.traceInto', 'debug.toggleBreakpoint', 'debug.evaluate', 'debug.addWatch', 'debug.setValue', 'designer.select',
    'designer.find', 'designer.arrangeModule', 'designer.previewData', 'designer.add', 'designer.setProperty', 'git.commit', 'edit.quickFix', 'editor.findDeclaration', 'editor.findSymbol',
    'ide.optionsPage', 'project.optionsPage',
    { the open API's (ToolsAPI v2): a place by path, line and column, the debugger without the keyboard }
    'project.info', 'module.save', 'editor.replaceRange', 'insight.check', 'insight.complete', 'insight.definition',
    'insight.references', 'refactor.renameAt', 'debug.setBreakpoint', 'debug.start', 'debug.continue', 'debug.step',
    'debug.stop', 'debug.locals', 'debug.callStack', 'test.list', 'test.run', 'test.runFailed', 'test.stop', 'test.create', 'form.components', 'form.add', 'form.setBounds',
    'form.createHandler'] do
    { (a commit is asked for every time, also by a client set to allow the server's tools) }
    RegisterMcpTool(Id, ReadOnlyCommand(Id), (Id = 'editor.setText') or (Id = 'git.commit'), '', Id = 'git.commit');
end;

{ an event's parameters as its declaration has them - '(Sender: TObject; var Key: Word; Shift: TShiftState)' -
  read from the event property's RTTI ('' when AInstance has no such event); X, Y: Single as one group }
function EventParamText(AInstance: TObject; const AEventName: string): string;
begin
  Result := '';
  if AInstance = nil then
    Exit;
  var Info := GetPropInfo(AInstance, AEventName);
  if (Info = nil) or (Info^.PropType^.Kind <> tkMethod) then
    Exit;
  var Data := GetTypeData(Info^.PropType);
  var At := PByte(@Data^.ParamList[0]);
  var Groups: TArray<string> := nil;
  var GroupHead := '';
  var GroupNames := '';
  for var Index := 1 to Data^.ParamCount do
  begin
    var Flags := TParamFlags(Pointer(At)^);
    Inc(At, SizeOf(TParamFlags));
    var ParamName := string(PShortString(At)^);
    Inc(At, Length(PShortString(At)^) + 1);
    var TypeName := string(PShortString(At)^);
    Inc(At, Length(PShortString(At)^) + 1);
    if (Flags * [pfHidden, pfSelf, pfVmt, pfHigh, pfResult] <> []) or ParamName.StartsWith('$') then
      Continue;
    var Modifier := if pfVar in Flags then 'var ' else if pfOut in Flags then 'out ' else
      if (pfConst in Flags) or (pfConstRef in Flags) then 'const ' else '';
    { the RTTI's names of Integer and Cardinal are their FPC aliases: written as Delphi writes them }
    if SameText(TypeName, 'LongInt') then
      TypeName := 'Integer'
    else if SameText(TypeName, 'LongWord') then
      TypeName := 'Cardinal';
    if pfArray in Flags then
      TypeName := 'array of ' + TypeName;
    var Head := Modifier + '|' + TypeName;
    if (GroupNames <> '') and (Head = GroupHead) then
      GroupNames := GroupNames + ', ' + ParamName
    else
    begin
      if GroupNames <> '' then
        Groups := Groups + [Copy(GroupHead, 1, Pos('|', GroupHead) - 1) + GroupNames + ': ' +
          Copy(GroupHead, Pos('|', GroupHead) + 1, MaxInt)];
      GroupHead := Head;
      GroupNames := ParamName;
    end;
  end;
  if GroupNames <> '' then
    Groups := Groups + [Copy(GroupHead, 1, Pos('|', GroupHead) - 1) + GroupNames + ': ' +
      Copy(GroupHead, Pos('|', GroupHead) + 1, MaxInt)];
  Result := '(' + string.Join('; ', Groups) + ')';
end;

procedure TIdeShell.CreateEventHandler(ADesign: TDesign; AInstance: TPersistent; const AEventName: string;
  const AMethodName: string);
begin
  var Design := ADesign;
  var OwnerPath: string;
  var Component := EventOwner(AInstance, OwnerPath);
  if Component = nil then
    Exit;
  var EventName := AEventName;
  var Key := (OwnerPath + '.') + EventName;
  var MethodName := AMethodName;
  if MethodName = '' then
    MethodName := Design.Designed.Events.Values[Key];
  if MethodName = '' then
    MethodName := (if Component = Design.Surface then 'Form' else Component.Name) + ItemWord(AInstance) +
      Copy(EventName, 3, MaxInt);
  var FormClass := Design.Designed.FormClassName;
  var UnitFile := ChangeFileExt(Design.FileName, '.pas');
  if not FileExists(UnitFile) then
    Exit;
  { the ancestor form's handler (visual form inheritance): the form's own one of that name, calling it first - as
    Delphi 7 writes it }
  var FromAncestor := SameText(Design.Designed.BaseEvents.Values[Key], MethodName);
  { the event's own parameters (OnKeyDown: var Key: Word; Shift: TShiftState), as Delphi writes them }
  var Params := EventParamText(AInstance, EventName);
  if Params = '' then
    Params := '(Sender: TObject)';
  var Lines := TStringList.Create;
  var BodyLine := -1;
  var UnitBefore := UnitText(UnitFile);
  var FormBefore := Design.Designer.Save;
  try
    Lines.Text := UnitBefore;
    { the declaration, under published in the form class }
    var FieldAt, MethodAt: Integer;
    if (MethodDeclarationLine(Lines, FormClass, MethodName) < 0) and FormClassSlots(Lines, FormClass, FieldAt, MethodAt) then
      Lines.Insert(MethodAt, '    procedure ' + MethodName + Params + ';');
    { the body: there already, or new before initialization (or the unit's end) }
    BodyLine := MethodBodyLine(Lines, FormClass, MethodName);
    if BodyLine < 0 then
    begin
      var ImplementationAt: Integer;
      var InsertAt := BodiesEnd(Lines.Text, ImplementationAt);
      if InsertAt < 0 then
        InsertAt := Lines.Count - 1;
      Lines.Insert(InsertAt, 'procedure ' + FormClass + '.' + MethodName + Params + ';');
      Lines.Insert(InsertAt + 1, 'begin');
      { the body's indent: the caret goes there (an empty line put it at the first column) }
      Lines.Insert(InsertAt + 2, '  ');
      Lines.Insert(InsertAt + 3, 'end;');
      Lines.Insert(InsertAt + 4, '');
      if FromAncestor then
        Lines.Insert(InsertAt + 2, '  inherited;');
      BodyLine := InsertAt;
    end;
    { the unit open first (it reads the file), then the new code into its text }
    OpenFile(UnitFile);
    SetUnitText(UnitFile, Lines.Text, False);
  finally
    Lines.Free;
  end;
  { the form file: the event's handler }
  Design.Designed.Events.Values[Key] := MethodName;
  Design.Modified := True;
  { the caret in the body }
  var Editor := EditorForFile(UnitFile);
  if Assigned(Editor) then
  begin
    Editor.TextPosition := GetPosition(3, BodyLine + (if FromAncestor then 3 else 2));
    Editor.SetFocus;
  end;
  { one undo step: the form and the code written for it (redo puts the caret back in the body) }
  AddUnitUndoStep(Design, FormBefore, UnitBefore, UnitText(UnitFile));
end;

function TIdeShell.OpenForPlace(const AFileName: string): TCodeEditor;
begin
  if not SameText(ExtractFileExt(AFileName), '.form') then
    Exit(OpenFile(AFileName));
  AddRecentFile(AFileName);
  Result := FormDesigner.OpenAsText(AFileName);
end;

function TIdeShell.OpenFile(const AFileName: string): TCodeEditor;
begin
  AddRecentFile(AFileName);
  { a form file opens in the designer }
  if SameText(ExtractFileExt(AFileName), '.form') then
  begin
    FormDesigner.OpenDesign(AFileName);
    Exit(nil);
  end;
  { the file's tab when it is open already (a relative and a full path of one file are the same file) }
  var FullName := ExpandFileName(AFileName);
  for var Index := 0 to Tabs.PageCount - 1 do
    if (Tabs.Pages[Index].Hint <> '') and SameText(ExpandFileName(Tabs.Pages[Index].Hint), FullName) then
    begin
      Tabs.ActivePage := Tabs.Pages[Index];
      var OnPage := FormDesigner.DesignOnPage(Tabs.Pages[Index]);
      if Assigned(OnPage) then
        OnPage.Showing := False;
      FormDesigner.PlaceDesigns;
      Exit(TCodeEditor(Tabs.Pages[Index].Controls[0]));
    end;
  { a file that is not there or not to be read raises before it has a tab }
  TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone).Free;
  var FrontPage := Tabs.ActivePage;
  var Page := Tabs.AddTab(ExtractFileName(AFileName));
  Page.Hint := AFileName;
  Result := TCodeEditor.Create(Self);
  Result.Parent := Page;
  Result.Align := alClient;
  var Language := HighlighterFor(AFileName);
  if Language <> '' then
    Result.SetLanguage(Language);
  try
    Result.LoadFromFile(AFileName);
  except
    { no tab with nothing in it: saving that would empty the file }
    var WasClosing := ClosingTab;
    ClosingTab := True;
    try
      Tabs.CloseTab(Tabs.IndexOfTab(Page));
    finally
      ClosingTab := WasClosing;
    end;
    if Assigned(FrontPage) then
      Tabs.ActivePage := FrontPage;
    FormDesigner.PlaceDesigns;
    raise;
  end;
  FileSync.Settled(Result, AFileName);
  EmitEvent('module.opened', ['path', AFileName]);
  { Line Endings: the new lines as most of the file's; mixed ones made the same when the option says so }
  var MixedEndings, AnyEnding: Boolean;
  var FileEnding := LineEndingOf(Result, MixedEndings, AnyEnding);
  if AnyEnding then
    Result.Lines.LineBreak := FileEnding;
  if MixedEndings and Options.UnifyLineEndings then
  begin
    SetLineEnding(Result, FileEnding);
    Result.Modified := True;
  end;
  Git.GitMarkLines(Result, AFileName);
  Result.OnCompletionProposalExecute := CodeInsight.CompletionExecute;
  { the editing aids Delphi has on: a ( [ ' closes itself, begin gets its end }
  Result.MatchingPairs.AutoComplete := True;
  Result.OnKeyUp := EditorKeyUp;
  Result.OnKeyDown := EditorKeyDown;
  Result.OnMouseUp := EditorMouseUp;
  { Ctrl over a word: underlined, the hand - its click (EditorMouseUp) goes to the declaration }
  Result.CtrlClickLinks := True;
  Result.OnChange := EditorChanged;
  Result.OnHoverInfo := EditorHoverInfo;
  Result.OnLightBulbClick := EditorLightBulbClick;
  Result.OnCaretChanged := EditorCaretChanged;
  Result.QuickFixHint := PlainCaption(SRes(@SQuickFix)) + ': Alt+Enter';
  Result.OnCompletionProposalInserted := CodeInsight.CompletionInserted;
  Result.OnCustomLineColors := EditorLineColors;
  Result.OnContextPopup := EditorContextPopup;
  Result.OnMouseMove := MinimapPreview.EditorMouseMove;
  Result.OnMinimapClose := EditorMinimapClose;
  Result.MinimapVisible := EditorsMinimap;
  ApplyMinimapSize(Result);
  Result.WordWrapActive := EditorsWordWrap;
  Settings.ApplyEditorOptions(Result, AFileName);
  Settings.ApplySearchOptions(Result);
  CodeInsight.RefreshCodeLens(Result, AFileName);
  CodeInsight.RefreshParameterHints(Result, AFileName);
  ApplyStickyScroll(Result);
  { a Markdown file: its preview under the Preview tab (the Source tab is the text), following the text }
  if SameText(ExtractFileExt(AFileName), '.md') then
  begin
    var Preview := TMarkdownViewer.Create(Page);
    Preview.Parent := Page;
    Preview.Align := alClient;
    Preview.Visible := False;
    Preview.Markdown := Result.Text;
    Preview.Name := 'MarkdownPreview';
    Preview.OnLinkClick := MarkdownLinkClick;
    Preview.OnLinkHover := MarkdownLinkHover;
    Preview.OnContextMenu := MarkdownContextMenu;
  end;
  if SameText(ExtractFileExt(AFileName), '.pas') or IsProgramFileName(AFileName) then
    Result.OnCustomTokenAttribute := EditorTokenColor;
  if SameText(ExtractFileExt(AFileName), '.pas') or IsProgramFileName(AFileName) then
  begin
    var Bar := TNavBar.Create(Self);
    Bar.Shell := Self;
    Bar.Editor := Result;
    Bar.FileName := AFileName;
    Bar.Panel := TPanel.Create(Bar);
    Bar.Panel.Parent := Page;
    Bar.Panel.Align := alTop;
    Bar.Panel.Height := 28;
    Bar.Types := TComboBox.Create(Bar);
    Bar.Types.Parent := Bar.Panel;
    Bar.Types.Align := alLeft;
    Bar.Types.Width := 260;
    Bar.Types.OnChange := Bar.TypesChange;
    Bar.Members := TComboBox.Create(Bar);
    Bar.Members.Parent := Bar.Panel;
    Bar.Members.Align := alClient;
    Bar.Members.OnChange := Bar.MembersChange;
    NavBars := NavBars + [Bar];
    UpdateNavBar(Bar);
  end;
  Tabs.ActivePage := Page;
  Testing.EditorOpened(Result);
  { its marks at once (its misspelled words; the others' stay as they were) }
  Diagnostics.ShowDiagnostics;
  FormDesigner.PlaceDesigns;
  { Delphi's: a unit's code has nothing to inspect (the editor is the IDE's own control) }
  if FormDesigner.DesignOnPage(Page) = nil then
    Inspector.Component := nil;
  FillInstances;
  Log(SRes(@SLogOpen, [ExtractFileName(AFileName)]));
end;

function TIdeShell.ActiveEditor: TCodeEditor;
begin
  Result := EditorOnPage(Tabs.ActivePage);
end;

function TIdeShell.EditorOnPage(APage: TPageTabSheet): TCodeEditor;
begin
  Result := if Assigned(APage) and (APage.ControlCount > 0) and (APage.Controls[0] is TCodeEditor) then
    TCodeEditor(APage.Controls[0]) else nil;
end;

procedure TIdeShell.SaveActive;
begin
  SavePage(Tabs.ActivePage);
end;

procedure TIdeShell.SavePage(APage: TPageTabSheet);
begin
  { the unit and its form together, as Delphi saves them }
  var Design := FormDesigner.DesignOnPage(APage);
  var Editor := EditorOnPage(APage);
  { changed outside since: written over only when the user says so }
  if Assigned(Editor) and not FileSync.MaySave(Editor, APage.Hint) then
    Abort;
  if Assigned(Design) and Design.Modified and not FormDesigner.MaySaveDesign(Design) then
    Abort;
  if Assigned(Editor) then
    RemoveEmptyHandlers(Editor, APage.Hint);
  if Assigned(Design) and Design.Modified then
    FormDesigner.SaveDesign(Design);
  if not Assigned(Editor) then
    Exit;
  FormatOnSave(Editor, APage.Hint);
  SaveEditorFile(Editor, APage.Hint);
  EmitEvent('module.saved', ['path', APage.Hint]);
  FormDesigner.FileSaved(APage.Hint);
  Testing.FileSaved(APage.Hint);
  { the counts again (the saved code is what they count) }
  CodeInsight.RefreshCodeLens(Editor, APage.Hint);
  CodeInsight.RefreshParameterHints(Editor, APage.Hint);
  Log(SRes(@SLogSave, [ExtractFileName(APage.Hint)]));
  Git.GitRefresh;
  if SameText(APage.Hint, StartPage.WelcomeUserFile) then
    StartPage.FillWelcome;
end;

{ the editor's encoding (CP949) has not got all of its letters: they would be written as ? }
function LosesLetters(AEditor: TCodeEditor): Boolean;
begin
  var Encoding := AEditor.Lines.Encoding;
  if (Encoding = nil) or (Encoding.CodePage = 65001) or (Encoding.CodePage = 1200) or (Encoding.CodePage = 1201) then
    Exit(False);
  var Text := AEditor.Text;
  Result := (Text <> '') and (Encoding.GetString(Encoding.GetBytes(Text)) <> Text);
end;

procedure TIdeShell.SaveEditorFile(AEditor: TCodeEditor; const APath: string);
begin
  if LosesLetters(AEditor) then
  begin
    if not Vcl.Base.Forms.Application.Unattended and (ShowMessageBox(SRes(@SAskSaveAsUtf8, [ExtractFileName(APath),
      EncodingName(AEditor.Lines.Encoding)]), mkWarning, [mbnYes, mbnCancel]) <> IDYES) then
      Abort;
    AEditor.Lines.Encoding := EncodingOfIndex(1);
    Log(SRes(@SLogSavedAsUtf8, [ExtractFileName(APath)]), okWarning);
  end;
  try
    AEditor.SaveToFile(APath);
    FileSync.Settled(AEditor, APath);
  except
    on E: Exception do
    begin
      { the editor takes itself for saved before the file is written }
      AEditor.Modified := True;
      if not NeedsElevationToWrite(APath) then
        raise;
      if not ConfirmElevation(SRes(@SElevateSave, [APath])) then
        Abort;
      { the text as the save would write it; the editor saved once it is there }
      var Stream := TMemoryStream.Create;
      try
        AEditor.SaveToStream(Stream, nil, False);
        var Bytes: TBytes;
        SetLength(Bytes, Stream.Size);
        if Stream.Size > 0 then
          Move(Stream.Memory^, Bytes[0], Stream.Size);
        try
          WriteFileElevated(APath, Bytes);
        except
          on Failure: Exception do
          begin
            Log(if Failure is EElevationCancelled then SRes(@SElevateCancelled) else SRes(@SElevateFailed, [Failure.Message]));
            Abort;
          end;
        end;
        Stream.Clear;
        AEditor.SaveToStream(Stream);
        FileSync.Settled(AEditor, APath);
      finally
        Stream.Free;
      end;
    end;
  end;
end;

function TIdeShell.ConfirmSaveTabs: Boolean;
begin
  for var Index := 0 to Tabs.PageCount - 1 do
    if TPageTabAccess(Tabs.Pages[Index]).CanClose and not ConfirmSavePage(Tabs.Pages[Index]) then
      Exit(False);
  Result := True;
end;

procedure TIdeShell.FinishInspectorEdit;
begin
  if FFinishingEdit or not Assigned(Inspector) or not Inspector.EditChanged then
    Exit;
  FFinishingEdit := True;
  try
    { a value it cannot take: it says why, what was typed stays, the command does not run }
    if not Inspector.FinishEdit then
      Abort;
  finally
    FFinishingEdit := False;
  end;
end;

function TIdeShell.ConfirmSavePage(APage: TPageTabSheet): Boolean;
begin
  Result := True;
  if SavesAsked then
    Exit;
  FinishInspectorEdit;
  if Vcl.Base.Forms.Application.Unattended then
    Exit;
  var Design := FormDesigner.DesignOnPage(APage);
  var Editor := EditorOnPage(APage);
  var Changed := (Assigned(Design) and Design.Modified) or (Assigned(Editor) and Editor.Modified);
  if not Changed then
    Exit;
  case ShowMessageBox(SRes(@SAskSave, [ExtractFileName(APage.Hint)]), mkConfirmation, [mbnYes, mbnNo, mbnCancel]) of
    IDYES: SavePage(APage);
    IDNO: ;
  else
    Result := False;
  end;
end;

procedure TIdeShell.ShellCloseQuery(ASender: TObject; var ACanClose: Boolean);
begin
  ACanClose := False;
  { Keep the tabs open for session saving and for a cancelled exit. }
  for var Index := 0 to Tabs.PageCount - 1 do
    if not ConfirmSavePage(Tabs.Pages[Index]) then
      Exit;
  if not LanguageEditor.ConfirmSave then
    Exit;
  if not ExpertsCanClose then
    Exit;
  ACanClose := True;
end;

{ the active tab closed - a changed file asked about first; False when cancelled }
function TIdeShell.CloseActive: Boolean;
begin
  Result := True;
  var Page := Tabs.ActivePage;
  if Page = nil then
    Exit;
  if (Page.Pinned and (Page <> StartPage.WelcomeTab)) or not TPageTabAccess(Page).CanClose then
    Exit(False);
  if not ConfirmSavePage(Page) then
    Exit(False);
  var Design := FormDesigner.DesignOnPage(Page);
  var Editor := EditorOnPage(Page);
  if Assigned(Design) then
  begin
    Inspector.Component := nil;
    var Kept: TArray<TDesign> := nil;
    for var Open in FormDesigner.Designs do
      if Open <> Design then
        Kept := Kept + [Open];
    FormDesigner.Designs := Kept;
    if FormDesigner.LastDesign = Design then
      FormDesigner.LastDesign := nil;
    Design.Free;
    FillInstances;
  end;
  if Assigned(Editor) and (Inspector.Component = Editor) then
    Inspector.Component := nil;
  if Page = StartPage.WelcomeTab then
  begin
    { File > Close: a pinned tab does not close }
    Tabs.PinTab(Tabs.TabIndex, False);
    StartPage.WelcomeTab := nil;
    StartPage.Welcome := nil;
  end;
  if ServiceRoutes.Owns(Page) then
    ServiceRoutes.Closed;
  var BackPage: TPageTabSheet := nil;
  if Assigned(ModelViewer) and ModelViewer.Owns(Page) then
  begin
    BackPage := ModelViewer.ReturnPage;
    ModelViewer.Closed;
  end;
  var WasClosing := ClosingTab;
  ClosingTab := True;
  try
    Tabs.CloseTab(Tabs.IndexOfTab(Page));
  finally
    ClosingTab := WasClosing;
  end;
  if BackPage <> nil then
    Tabs.ActivePage := BackPage;
  StructureSignature := '';
  FormDesigner.PlaceDesigns;
  if Assigned(FormDesigner.ActiveDesign) then
  begin
    FormDesigner.LastDesign := FormDesigner.ActiveDesign;
    RefreshStructure;
  end
  else if Assigned(ActiveEditor) then
    RefreshCodeStructure
  else
    Structure.RootNodes.Clear;
end;

{ File > Close All (Delphi's): every tab, the pinned ones and the welcome page too, then the project; False when a
  tab stayed (its changes not given up) }
function TIdeShell.CloseAllPages(AIsAsked: Boolean): Boolean;
begin
  if not AIsAsked and not ConfirmSaveTabs then
    Exit(False);
  var WasAsked := SavesAsked;
  SavesAsked := True;
  try
    for var Index := Tabs.PageCount - 1 downto 0 do
    begin
      if Index >= Tabs.PageCount then
        Continue;
      var Page := Tabs.Pages[Index];
      if not TPageTabAccess(Page).CanClose then
        Continue;
      Tabs.ActivePage := Page;
      if Page.Pinned then
        Tabs.PinTab(Tabs.IndexOfTab(Page), False);
      if not CloseActive then
        Exit(False);
    end;
  finally
    SavesAsked := WasAsked;
  end;
  Result := True;
end;

procedure TIdeShell.CloseAll;
begin
  if (FFolder <> '') or (ProjectArea.GroupFile <> '') then
    CloseProjectAndGroup
  else
    CloseAllPages;
end;

procedure TIdeShell.SaveActiveAs;
begin
  var Page := Tabs.ActivePage;
  var Editor := EditorOnPage(Page);
  if (Editor = nil) and (FormDesigner.DesignOnPage(Page) = nil) then
    Exit;
  var OldFile := Page.Hint;
  var SaveDialog := Vcl.Base.Dialogs.TFileSaveDialog.Create(nil);
  try
    SaveDialog.InitialDir := ExtractFilePath(OldFile);
    SaveDialog.FileName := ExtractFileName(OldFile);
    { a name typed without its extension gets the file's }
    var Extension := ExtractFileExt(OldFile);
    if Extension <> '' then
      SaveDialog.Filter := '*' + Extension + '|*' + Extension + '|' + SRes(@SFilterAllFiles) + '|*.*';
    SaveDialog.DefaultExt := Extension;
    if not SaveDialog.Execute(Handle) then
      Exit;
    var Failure := SavePageAs(Page, SaveDialog.FileName);
    if Failure <> '' then
      ShowMessageBox(Failure, mkError);
  finally
    SaveDialog.Free;
  end;
end;

procedure TIdeShell.SetPageFile(APage: TPageTabSheet; const AFileName: string);
begin
  APage.Hint := AFileName;
  APage.Caption := ExtractFileName(AFileName);
  var Editor := EditorOnPage(APage);
  if Editor = nil then
    Exit;
  for var Bar in NavBars do
    if Bar.Editor = Editor then
      Bar.FileName := AFileName;
  var Language := HighlighterFor(AFileName);
  if Language <> '' then
    Editor.SetLanguage(Language);
end;

function TIdeShell.SavePageAs(APage: TPageTabSheet; const AFileName: string): string;
begin
  Result := '';
  var OldFile := APage.Hint;
  var NewFile := ExpandFileName(AFileName);
  if SameText(ExpandFileName(OldFile), NewFile) then
  begin
    SavePage(APage);
    Exit;
  end;
  for var I := 0 to Tabs.PageCount - 1 do
    if (Tabs.Pages[I] <> APage) and SameText(Tabs.Pages[I].Hint, NewFile) then
      Exit(SRes(@SSaveAsOpen, [NewFile]));

  { a unit is named as its file: its unit line, and the program's uses, as Delphi does; the old file stays as it was }
  var Editor := EditorOnPage(APage);
  var OldName := ChangeFileExt(ExtractFileName(OldFile), '');
  var NewName := ChangeFileExt(ExtractFileName(NewFile), '');
  var IsUnit := SameText(ExtractFileExt(OldFile), '.pas') and SameText(ExtractFileExt(NewFile), '.pas');
  var Renamed := IsUnit and not SameText(OldName, NewName);
  if Renamed and not IsUnitName(NewName) then
    Exit(SRes(@SUnitNameInvalid, [NewName]));

  { the form goes with its unit }
  var Design := FormDesigner.DesignOnPage(APage);
  var OldForm := ChangeFileExt(OldFile, '.form');
  var NewForm := ChangeFileExt(NewFile, '.form');
  var DesignGoes := Assigned(Design) and (IsUnit or (Editor = nil));
  if DesignGoes or IsUnit and FileExists(OldForm) then
  begin
    for var Open in FormDesigner.Designs do
      if (Open <> Design) and SameText(ExpandFileName(Open.FileName), NewForm) then
        Exit(SRes(@SSaveAsOpen, [NewForm]));
    { the dialog asked about the file named there, not about the form beside it }
    if FileExists(NewForm) and not SameText(NewForm, NewFile) then
    begin
      var Question := SRes(@SAskReplaceForm, [NewForm]);
      if Vcl.Base.Forms.Application.Unattended then
        Exit(Question);
      if ShowMessageBox(Question, mkWarning, [mbnYes, mbnNo]) <> IDYES then
        Exit;
    end;
  end;

  var OldText := if Assigned(Editor) then Editor.Text else '';
  var OldDesignFile := if Assigned(Design) then Design.FileName else '';
  var OldFormStamp := if Assigned(Design) then Design.Stamp else Default(TFileStamp);
  try
    if DesignGoes then
    begin
      Design.FileName := NewForm;
      FormDesigner.SaveDesign(Design);
    end
    else if IsUnit and FileExists(OldForm) then
      TFile.Copy(OldForm, NewForm, True);

    if Assigned(Editor) then
    begin
      if Renamed then
        ReplaceEditorText(Editor, RenameUnitInText(Editor.Text, OldName, NewName), False);
      SaveEditorFile(Editor, NewFile);
    end;
  except
    { not saved: the page is still the old file's }
    if DesignGoes then
    begin
      Design.FileName := OldDesignFile;
      Design.Stamp := OldFormStamp;
      Design.Modified := True;
    end;
    if Renamed and Assigned(Editor) then
      ReplaceEditorText(Editor, OldText, False);
    raise;
  end;
  SetPageFile(APage, NewFile);
  AddRecentFile(NewFile);
  EmitEvent('module.saved', ['path', NewFile]);
  Log(SRes(@SLogSave, [ExtractFileName(NewFile)]));

  if FFolder = '' then
    Exit;
  var MainFile := ProjectArea.ProjectMainFile;
  if Renamed and FileExists(MainFile) and SameText(ExtractFileDir(OldFile), ExtractFileDir(NewFile)) then
  begin
    var Before := UnitText(MainFile);
    var After := RenameUnitInText(Before, OldName, NewName);
    if After <> Before then
      SetUnitText(MainFile, After, True);
  end;
  FillProjectTree;
  Git.GitRefresh;
end;

{ Unit1.pas, Unit2.pas, ...: the first name free in the project folder }
function TIdeShell.FreeName(const APrefix, AExtension, APairedExtension: string): string;
begin
  var Folder := ProjectArea.NewFileFolder;
  var Number := 0;
  repeat
    Inc(Number);
    Result := APrefix + IntToStr(Number);
  until not FileExists(Folder + Result + AExtension) and
    ((APairedExtension = '') or not FileExists(Folder + Result + APairedExtension));
end;

function TIdeShell.FormNameTaken(const AName: string): Boolean;
begin
  { a unit of the name too (Form1.pas, made before): its name and the variable's would clash }
  var Folder := ProjectArea.NewFileFolder;
  Result := FileExists(Folder + AName + '.pas');
  if not Result and DirectoryExists(Folder) then
    for var FormFile in TDirectory.GetFiles(Folder, '*.form') do
      if SameText(NameInFormFile(FormFile), AName) then
        Exit(True);
end;

function TIdeShell.FreeFormName(const APrefix: string): string;
begin
  var Number := 1;
  while FormNameTaken(APrefix + IntToStr(Number)) do
    Inc(Number);
  Result := APrefix + IntToStr(Number);
end;

procedure TIdeShell.NewUnit;
begin
  NeedFolder;
  var Name := FreeName('Unit', '.pas');
  var Path := ProjectArea.NewFileFolder + Name + '.pas';
  WriteSourceFile(Path, NewPlainUnitText(Name));
  OpenFolder(FFolder);
  OpenFile(Path);
end;

function TIdeShell.NewItemIds: TArray<string>;
begin
  Result := nil;
  { the projects, then the files }
  for var Id in ['file.new.vclApp', 'file.new.consoleApp', 'file.new.library', 'file.new.activeX', 'file.new.package',
    'file.new.testProject', 'file.new.form', 'file.new.dialog', 'file.new.unit', 'file.new.frame', 'file.new.dataModule', 'file.new.testCase'] do
    if Assigned(FindCommand(Id)) then
      Result := Result + [Id];
end;

{ a command line's arguments: split at spaces, "a b" one argument }
function SplitArguments(const AText: string): TArray<string>;
begin
  Result := nil;
  var Current := '';
  var Quoted := False;
  var Started := False;
  for var Ch in AText do
    if Ch = '"' then
    begin
      Quoted := not Quoted;
      Started := True;
    end
    else if (Ch = ' ') and not Quoted then
    begin
      if Started then
        Result := Result + [Current];
      Current := '';
      Started := False;
    end
    else
    begin
      Current := Current + Ch;
      Started := True;
    end;
  if Started then
    Result := Result + [Current];
end;

{ a uses clause, a unit on each line (the IDE's own code) }
function UsesClause(const AUnits: array of string): string;
begin
  Result := 'uses';
  for var Index := 0 to High(AUnits) do
    Result := Result + sLineBreak + '  ' + AUnits[Index] + (if Index < High(AUnits) then ',' else ';');
end;

procedure TIdeShell.AddToProgram(const AUnitName: string; const ACreate: string);
begin
  var ProjectFile := ProjectFileFor(FFolder);
  if not FileExists(ProjectFile) then
    Exit;
  var Project := ReadJsonFile(ProjectFile);
  var MainFile := '';
  try
    MainFile := IncludeTrailingPathDelimiter(FFolder) + PlainText(Project, 'main');
  finally
    Project.Free;
  end;
  if not FileExists(MainFile) then
    Exit;
  var Lines := TStringList.Create;
  try
    { the editor's text when the program is open: what the user typed is kept }
    Lines.Text := UnitText(MainFile);
    var Needed: TArray<string> := [AUnitName];
    { the uses clause after "program X;" - or a new one }
    var UsesLine := -1;
    var ProgramLine := -1;
    for var Index := 0 to Lines.Count - 1 do
    begin
      var Lower := LowerCase(Trim(Lines[Index]));
      if (ProgramLine < 0) and Lower.StartsWith('program ') then
        ProgramLine := Index;
      if (UsesLine < 0) and (Lower = 'uses') or Lower.StartsWith('uses ') then
      begin
        UsesLine := Index;
        Break;
      end;
    end;
    if UsesLine >= 0 then
    begin
      { the line that ends the clause: add before its ";" }
      for var Index := UsesLine to Lines.Count - 1 do
        if Pos(';', Lines[Index]) > 0 then
        begin
          { each one on a line of its own, indented as the last one }
          var At := Pos(';', Lines[Index]);
          var Indent := if Index > UsesLine then Copy(Lines[Index], 1, Length(Lines[Index]) - Length(TrimLeft(Lines[Index])))
            else '  ';
          var Tail := Copy(Lines[Index], At, MaxInt);
          Lines[Index] := Copy(Lines[Index], 1, At - 1) + ',';
          for var Added := 0 to High(Needed) do
            Lines.Insert(Index + 1 + Added, Indent + Needed[Added] + (if Added < High(Needed) then ',' else Tail));
          Break;
        end;
    end
    else if ProgramLine >= 0 then
    begin
      Lines.Insert(ProgramLine + 1, '');
      var Clause := UsesClause(Needed).Split([sLineBreak]);
      for var Added := 0 to High(Clause) do
        Lines.Insert(ProgramLine + 2 + Added, Clause[Added]);
    end;
    if ACreate <> '' then
      for var I := 0 to Lines.Count - 1 do
        if SameText(Trim(Lines[I]), 'Application.Run;') then
        begin
          var Indent := Copy(Lines[I], 1, Length(Lines[I]) - Length(TrimLeft(Lines[I])));
          Lines.Insert(I, Indent + 'Application.CreateForm(' + ACreate + ');');
          Break;
        end;
    { a program open with edits not saved gets it in its text only; one without them stays saved }
    var Editor := EditorForFile(MainFile);
    var Unsaved := Assigned(Editor) and Editor.Modified;
    SetUnitText(MainFile, Lines.Text, not Unsaved);
    if Assigned(Editor) and not Unsaved then
      Editor.Modified := False;
  finally
    Lines.Free;
  end;
end;

{ File > New > Console Application (Delphi's): a new project beside the open one - a console program that
  reports an exception it lets out }
function TIdeShell.WriteConsoleApplication(const AFolder, AName: string): string;
begin
  var Name := AName;
  ForceDirectories(AFolder);
  TFile.WriteAllText(NewProjectFileOf(AFolder, Name), ProjectArea.NewProjectSettings(Name + ProgramFileExtension) + sLineBreak, TEncoding.UTF8);
  ProjectArea.AddDefaultIcon(AFolder, Name);
  Result := TPath.Combine(AFolder, Name + ProgramFileExtension);
  WriteSourceFile(Result, ConsoleSource(Name));
end;

function TIdeShell.WriteVclApplication(const AFolder, AName: string): string;
begin
  var Name := AName;
  ForceDirectories(AFolder);
  TFile.WriteAllText(NewProjectFileOf(AFolder, Name), ProjectArea.NewProjectSettings(Name + ProgramFileExtension) + sLineBreak, TEncoding.UTF8);
  ProjectArea.AddDefaultIcon(AFolder, Name);
  { the application's look: app.css, built into the program and given to every form }
  ProjectArea.AddDefaultStyle(AFolder);
  Result := TPath.Combine(AFolder, Name + ProgramFileExtension);
  WriteSourceFile(Result, ApplicationSource(Name));
end;

function TIdeShell.WriteLibrary(const AFolder, AName: string): string;
begin
  ForceDirectories(AFolder);
  TFile.WriteAllText(NewProjectFileOf(AFolder, AName), ProjectArea.NewProjectSettings(AName + ProgramFileExtension) + sLineBreak, TEncoding.UTF8);
  Result := TPath.Combine(AFolder, AName + ProgramFileExtension);
  WriteSourceFile(Result, LibrarySource(AName));
end;

function TIdeShell.WriteActiveX(const AFolder, AName: string): string;
begin
  ForceDirectories(AFolder);
  TFile.WriteAllText(NewProjectFileOf(AFolder, AName), ProjectArea.NewProjectSettings(AName + ProgramFileExtension) + sLineBreak, TEncoding.UTF8);
  Result := TPath.Combine(AFolder, AName + ProgramFileExtension);
  WriteSourceFile(Result, ActiveXSource(AName));
  WriteSourceFile(TPath.Combine(AFolder, 'Unit1.pas'), ActiveXUnitSource(AName));
  TFile.WriteAllText(TPath.Combine(AFolder, 'Unit1.form'), ActiveXFormText, TEncoding.UTF8);
end;

procedure TIdeShell.AddMainForm(const AProgram: string);
begin
  { the program's first form (in its uses: the open project's), made the main one }
  var MainForm := FormDesigner.NewForm;
  var Text := TFile.ReadAllText(AProgram, TEncoding.UTF8);
  Text := Text.Replace('  Application.Run;', '  Application.CreateForm(T' + MainForm + ', ' + MainForm + ');' + sLineBreak +
    '  Application.Run;');
  TFile.WriteAllText(AProgram, Text, TEncoding.UTF8);
  for var Index := 0 to Tabs.PageCount - 1 do
    if SameText(Tabs.Pages[Index].Hint, AProgram) and (Tabs.Pages[Index].ControlCount > 0) and
      (Tabs.Pages[Index].Controls[0] is TCodeEditor) then
      TCodeEditor(Tabs.Pages[Index].Controls[0]).LoadFromFile(AProgram);
end;

procedure TIdeShell.GoToImplementation;
begin
  CodeInsight.GoToDeclaration;
  { a routine's declaration whose body is further down: there }
  var Editor := ActiveEditor;
  if Editor = nil then
    Exit;
  var Line := OtherSideLine(Editor);
  if Line > Editor.TextPosition.Line + 1 then
    CodeInsight.ToggleDeclarationCommand;
end;

procedure TIdeShell.NewDataModule;
begin
  { Delphi's names: DataModule1 in Unit2.pas }
  NeedFolder;
  var Name := FreeFormName('DataModule');
  var UnitName := FreeName('Unit', '.pas', '.form');
  var Folder := ProjectArea.NewFileFolder;
  WriteSourceFile(Folder + UnitName + '.pas', NewModuleUnitText(nmDataModule, UnitName, Name));
  TFile.WriteAllText(Folder + UnitName + '.form', NewModuleFormText(nmDataModule, Name), TEncoding.UTF8);
  { made as the program starts, as Delphi's auto-created one: a form's DataModule1.DataSource1 needs it }
  AddToProgram(UnitName, NewModuleCreateArguments(Name));
  OpenFolder(FFolder);
  OpenFile(Folder + UnitName + '.pas');
  FormDesigner.OpenDesign(Folder + UnitName + '.form');
end;

procedure TIdeShell.NewFrame;
begin
  { Delphi's names: Frame1 in Unit3.pas (no variable: a frame is placed on forms) }
  NeedFolder;
  var Name := FreeFormName('Frame');
  var UnitName := FreeName('Unit', '.pas', '.form');
  var Folder := ProjectArea.NewFileFolder;
  WriteSourceFile(Folder + UnitName + '.pas', NewModuleUnitText(nmFrame, UnitName, Name));
  TFile.WriteAllText(Folder + UnitName + '.form', NewModuleFormText(nmFrame, Name), TEncoding.UTF8);
  AddToProgram(UnitName);
  OpenFolder(FFolder);
  OpenFile(Folder + UnitName + '.pas');
  FormDesigner.OpenDesign(Folder + UnitName + '.form');
end;

function MemberType(AMember: TOutlineNode): string; forward;

{ the type of the parameter numbered ANumber (from 0) in "(A, B: T; const C: U = 1)..."; '' when there is none }
function ParameterTypeAt(const ADetail: string; ANumber: Integer): string;
begin
  Result := '';
  var Open := Pos('(', ADetail);
  if Open = 0 then
    Exit;
  var Locals := RoutineLocals(['procedure X' + Copy(ADetail, Open, MaxInt) + ';'], 1, 1);
  if ANumber < Length(Locals) then
    Result := Locals[ANumber].TypeText;
end;

{ the arguments of "TFunc<A, TList<B>, C>" }
function TypeArguments(const AType: string): TArray<string>;
begin
  Result := nil;
  var Depth := 0;
  var Argument := '';
  for var I := Pos('<', AType) + 1 to Length(AType) do
  begin
    var Ch := AType[I];
    if (Depth = 0) and CharInSet(Ch, [',', '>']) then
    begin
      Result := Result + [Trim(Argument)];
      Argument := '';
      if Ch = '>' then
        Exit;
      Continue;
    end;
    if Ch = '<' then
      Inc(Depth)
    else if Ch = '>' then
      Dec(Depth);
    Argument := Argument + Ch;
  end;
end;

{ the type of a lambda's parameter, from what the lambda goes to: an event or a variable it is assigned to, or the
  parameter of the routine it is an argument of. '' when that is not known (the type parameters of a generic class) }
function TIdeShell.LambdaParameterType(const AContext: TCodeContext; const ALocal: TLocalDeclaration): string;
begin
  Result := '';
  var Text := string.Join(#10, AContext.Lines);
  var Tokens := Tokenize(Text, True);
  var Name := TokenIndexAt(Tokens, ALocal.Line, ALocal.Column);
  if Name < 1 then
    Exit;
  { the lambda's first token, and which of its names this is }
  var Start := Name;
  var Number := 0;
  while (Start > 1) and (LambdaArrow(Tokens, Start) < 0) do
  begin
    Dec(Start);
    if Tokens[Start].IsWord(',') then
      Inc(Number);
  end;
  var Target := '';
  if Tokens[Start - 1].IsWord(':=') and not IsArgumentName(Tokens, Start - 2) and (MemberQualifierIn(AContext, Tokens, Start - 2) = '') then
    Target := ChainTypeIn(AContext, ChainBefore(Text.Substring(0, Tokens[Start - 1].Offset).TrimRight + ' ', Text.Substring(0, Tokens[Start - 1].Offset).TrimRight.Length + 1), ALocal.Line - 1)
  else
  begin
    { the call around it, the argument's number or name }
    var Argument := 0;
    var Named := if Tokens[Start - 1].IsWord(':=') then Tokens[Start - 2].Text else '';
    var Depth := 0;
    var Open := Start - 1;
    while Open > 0 do
    begin
      if Tokens[Open].IsWord(')') or Tokens[Open].IsWord(']') then
        Inc(Depth)
      else if Tokens[Open].IsWord('(') or Tokens[Open].IsWord('[') then
      begin
        if Depth = 0 then
          Break;
        Dec(Depth);
      end
      else if (Depth = 0) and Tokens[Open].IsWord(',') then
        Inc(Argument)
      else if (Depth = 0) and Tokens[Open].IsWord(';') then
        Exit;
      Dec(Open);
    end;
    if (Open < 1) or not Tokens[Open].IsWord('(') then
      Exit;
    var Chain := ChainBefore(Text, Tokens[Open].Offset + 1);
    var Dot := Chain.LastIndexOf('.');
    var Member: TOutlineNode := nil;
    if Dot > 0 then
      Member := MemberOfIn(AContext, ChainTypeIn(AContext, Copy(Chain, 1, Dot), ALocal.Line - 1), Copy(Chain, Dot + 2, MaxInt))
    else
      for var Outline in AContext.Known do
        for var I := 0 to Outline.Root.Count - 1 do
          if (Member = nil) and (Outline.Root[I].Kind = okRoutine) and SameText(Outline.Root[I].Name, Chain) then
            Member := Outline.Root[I];
    if (Member = nil) and not IsWithBracket(Tokens, Open) then
      Exit;
    if IsWithBracket(Tokens, Open) then
      Target := ChainTypeIn(AContext, MemberQualifierIn(AContext, Tokens, Start - 2) + '.' + Named, ALocal.Line - 1)
    else if Named <> '' then
      for var Parameter in RoutineLocals(['procedure X' + Member.Detail + ';'], 1, 1) do
        if SameText(Parameter.Name, Named) then
          Target := Parameter.TypeText;
    if (Target = '') and Assigned(Member) then
      Target := ParameterTypeAt(Member.Detail, Argument);
  end;
  Target := Trim(Target);
  { TFunc<A, B, TResult>, TProc<A>, TPredicate<A>, TComparison<A>: the arguments in their order }
  var Less := Pos('<', Target);
  if Less > 0 then
  begin
    var Arguments := TypeArguments(Target);
    if Arguments = nil then
      Exit;
    if SameText(Copy(Target, 1, Less - 1), 'TComparison') then
      Number := 0;
    Exit(if Number < Length(Arguments) then Arguments[Number] else '');
  end;
  { the heading of a procedural type, here or by its name }
  if Target.ToLower.Contains('procedure') or Target.ToLower.Contains('function') then
    Exit(ParameterTypeAt(Target, Number));
  for var Outline in AContext.Known do
  begin
    var Found := Outline.FindType(Target);
    if Assigned(Found) then
      Exit(ParameterTypeAt(Found.Detail, Number));
  end;
  { TNotifyEvent is in a unit that is not read for every project }
  if SameText(Target, 'TNotifyEvent') and (Number = 0) then
    Result := 'TObject';
end;

function TIdeShell.BracketTypeIn(const AContext: TCodeContext; const ATokens: TArray<TToken>; AOpen: Integer): string;
begin
  Result := '';
  if AOpen < 1 then
    Exit;
  var Line := ATokens[AOpen].Line;
  if IsWithBracket(ATokens, AOpen) then
  begin
    var Text := string.Join(#10, AContext.Lines).Substring(0, ATokens[AOpen - 1].Offset).TrimRight;
    Exit(ValueTypeIn(AContext, ChainBefore(Text, Length(Text) + 1), Line));
  end;
  if not IsPatternBracket(ATokens, AOpen) then
    Exit;
  Result := PatternBracketType(ATokens, AOpen);
  if Result <> '' then
    Exit;
  { "Owner: (Name: 'a')": the type of Owner }
  if ATokens[AOpen - 1].IsWord(':') and (AOpen > 1) then
  begin
    var Owner := MemberQualifierIn(AContext, ATokens, AOpen - 2);
    Exit(if Owner = '' then '' else ChainTypeIn(AContext, Owner + '.' + ATokens[AOpen - 2].Text, Line));
  end;
  { "match Point of (X: 0): ..." }
  var Last: Integer;
  var First := MatchSubject(ATokens, AOpen, Last);
  if First < 0 then
    Exit;
  var Subject := '';
  for var I := First to Last do
    Subject := Subject + ATokens[I].Text;
  Result := ValueTypeIn(AContext, Subject, Line);
end;

function TIdeShell.MemberQualifierIn(const AContext: TCodeContext; const ATokens: TArray<TToken>; AAt: Integer): string;
begin
  Result := '';
  var First := AAt;
  while (First > 2) and ATokens[First - 1].IsWord('.') and (ATokens[First - 2].Kind = tkIdentifier) do
    Dec(First, 2);
  if (First < 1) or not IsMemberName(ATokens, First) then
    Exit;
  Result := BracketTypeIn(AContext, ATokens, OpenBracket(ATokens, First));
  if Result <> '' then
    while First < AAt do
    begin
      Result := Result + '.' + ATokens[First].Text;
      Inc(First, 2);
    end;
end;

function TIdeShell.MemberQualifierAt(AEditor: TCodeEditor; ALine, AColumn: Integer): string;
begin
  var Context := ContextOf(AEditor);
  if (ALine < 1) or (ALine > Length(Context.Lines)) then
    Exit('');
  { the text up to the word, and a name there }
  var Before := string.Join(#10, Copy(Context.Lines, 0, ALine - 1) + [Copy(Context.Lines[ALine - 1], 1, AColumn - 1)]);
  var Tokens := Tokenize(Before + 'X: 0');
  Result := if Length(Tokens) < 5 then '' else MemberQualifierIn(Context, Tokens, High(Tokens) - 3);
end;

function TIdeShell.TypeNameIn(const AContext: TCodeContext; const AName: string; ALine: Integer): string;
begin
  Result := '';
  var Known := AContext.Known;
  if Length(Known) = 0 then
    Exit;
  { a type's own name (TShape.Create, a class's members) }
  for var Outline in Known do
    if Assigned(Outline.FindType(AName)) then
      Exit(AName);
  var Current := Known[0];
  { a parameter or local of the routine around the line, declared before it (the nearest); a program's main block has
    its own }
  var Around: TOutlineNode := nil;
  var MainFrom := 1;
  for var Index := 0 to Current.Root.Count - 1 do
  begin
    var Node := Current.Root[Index];
    if Node.Kind <> okRoutine then
      Continue;
    if (Node.Line <= ALine) and (Node.EndLine >= ALine) then
      Around := Node;
    MainFrom := Max(MainFrom, Node.EndLine + 1);
  end;
  var Locals: TArray<TLocalDeclaration> := nil;
  if Assigned(Around) then
    Locals := RoutineLocals(AContext.Lines, Around.Line, Around.EndLine)
  else if (Current.UnitKind <> 'unit') and (ALine >= MainFrom) then
  begin
    { no heading to read: an empty one before it }
    Locals := RoutineLocals([';'] + Copy(AContext.Lines, MainFrom - 1, MaxInt), 1, MaxInt - 1);
    for var Index := 0 to High(Locals) do
      Locals[Index].Line := Locals[Index].Line + MainFrom - 2;
  end;
  for var Index := High(Locals) downto 0 do
  begin
    var Local := Locals[Index];
    if (Local.Line > ALine) or not SameText(Local.Name, AName) then
      Continue;
    if Local.TypeText <> '' then
      Exit(Local.TypeText);
    if Local.Kind = lkLambda then
      Exit(LambdaParameterType(AContext, Local));
    { "X is TFoo (Size: var Size)": the member's type }
    if (Local.Kind = lkInlineVar) and not Trim(Copy(AContext.Lines[Local.Line - 1], Local.Column + Length(Local.Name), MaxInt)).StartsWith(':=') then
    begin
      var Tokens := Tokenize(string.Join(#10, AContext.Lines), True);
      var At := TokenIndexAt(Tokens, Local.Line, Local.Column);
      if (At > 3) and IsPatternVar(Tokens, At - 1) and Tokens[At - 2].IsWord(':') and (Tokens[At - 3].Kind = tkIdentifier) then
      begin
        var Owner := MemberQualifierIn(AContext, Tokens, At - 3);
        if Owner <> '' then
          Result := ChainTypeIn(AContext, Owner + '.' + Tokens[At - 3].Text, ALine);
      end;
      Exit;
    end;
    var Rest := Trim(Copy(AContext.Lines[Local.Line - 1], Local.Column + Length(Local.Name), MaxInt));
    { its own declaration's line: nothing before it tells more }
    if not Rest.StartsWith(':=') then
      Exit;
    { the value's: a chain's (the lines before this one), a literal's; := T.Create(...) / := T(...) of a type not known }
    var Value := Trim(Copy(Rest, 3, MaxInt)).TrimRight([';', ' ']);
    if Value.StartsWith('autofree ', True) then
      Value := TrimLeft(Copy(Value, Length('autofree ') + 1, MaxInt));
    Result := ValueTypeIn(AContext, Value, Local.Line - 1);
    if Result <> '' then
      Exit;
    var Stop := 1;
    while (Stop <= Length(Value)) and CharInSet(Value[Stop], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
      Inc(Stop);
    if (Stop <= Length(Value)) and CharInSet(Value[Stop], ['(', '.', '<']) and CharInSet(Value[1], ['T', 't']) then
      Result := Copy(Value, 1, Stop - 1);
    Exit;
  end;
  { a unit variable or constant, a field or property of a type of the unit (Self's members) }
  for var Outline in Known do
  begin
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Node := Outline.Root[Index];
      if (Node.Kind in [okVar, okConst]) and SameText(Node.Name, AName) and (Node.Detail <> '') then
        Exit(Node.Detail);
      { a function: its result }
      if (Node.Kind = okRoutine) and SameText(Node.Name, AName) and ((Outline = Current) or not Node.InImplementation) then
        Exit(MemberType(Node));
    end;
    if Outline <> Current then
      Continue;
    for var TypeNode in Outline.Types do
      for var Index := 0 to TypeNode.Count - 1 do
        if (TypeNode[Index].Kind in [okField, okProperty]) and SameText(TypeNode[Index].Name, AName) then
          Exit(TypeNode[Index].Detail);
  end;
end;

function TIdeShell.MemberOfIn(const AContext: TCodeContext; const ATypeName, AName: string): TOutlineNode;
begin
  Result := nil;
  var Known := AContext.Known;
  { TPoint?: the members of its value }
  var TypeName := ATypeName.TrimRight(['?']);
  var Steps := 0;
  while (TypeName <> '') and (Steps < 20) do
  begin
    Inc(Steps);
    var Owner: TOutlineNode := nil;
    for var Outline in Known do
      if Owner = nil then
        Owner := Outline.FindType(TypeName);
    if Owner = nil then
      Exit;
    for var Index := 0 to Owner.Count - 1 do
      if (Owner[Index].Kind in [okField, okMethod, okProperty, okConst, okEnumValue]) and SameText(Owner[Index].Name, AName) then
        Exit(Owner[Index]);
    TypeName := '';
    var Open := Pos('(', Owner.Detail);
    if Open > 0 then
      TypeName := Trim(Copy(Owner.Detail, Open + 1, MaxInt).Split([',', ')'])[0]);
  end;
end;

{ a member's type: a field's or property's declared type, a function's result (after the parameters' ')') }
function MemberType(AMember: TOutlineNode): string;
begin
  Result := '';
  if AMember = nil then
    Exit;
  if AMember.Kind in [okField, okProperty, okConst] then
    Exit(Trim(AMember.Detail));
  if AMember.Kind in [okMethod, okRoutine] then
  begin
    var Detail := AMember.Detail;
    var Close := Detail.LastIndexOf(')');
    var Tail := if Close >= 0 then Copy(Detail, Close + 2, MaxInt) else Detail;
    var Colon := Pos(':', Tail);
    if Colon > 0 then
      Result := Trim(Copy(Tail, Colon + 1, MaxInt));
  end;
end;

function TIdeShell.ChainTypeIn(const AContext: TCodeContext; const AChain: string; ALine: Integer): string;
begin
  { the chain's names (what is in () and [] goes) }
  var Plain := '';
  var Depth := 0;
  for var Ch in AChain do
    if CharInSet(Ch, ['(', '[']) then
      Inc(Depth)
    else if CharInSet(Ch, [')', ']']) then
      Dec(Depth)
    else if (Depth = 0) and (Ch <> '?') then
      Plain := Plain + Ch;
  var Names := Plain.Split(['.'], TStringSplitOptions.ExcludeEmpty);
  if Length(Names) = 0 then
    Exit('');
  Result := TypeNameIn(AContext, Trim(Names[0]), ALine);
  for var Index := 1 to High(Names) do
  begin
    if Result = '' then
      Exit;
    var Name := Trim(Names[Index]);
    { Integer?: its own members, then those of its value (after "?.") }
    if Result.EndsWith('?') and SameText(Name, 'HasValue') then
      Result := 'Boolean'
    else if Result.EndsWith('?') and (SameText(Name, 'Value') or SameText(Name, 'GetValueOrDefault')) then
      Result := Result.TrimRight(['?'])
    else
      Result := MemberType(MemberOfIn(AContext, Result, Name));
  end;
end;

{ the chain that ends just before AStop (1-based, exclusive) in ALine: names, dots and the () [] after names }
function ChainBefore(const ALine: string; AStop: Integer): string;
begin
  var At := AStop - 1;
  while At > 0 do
  begin
    var Ch := ALine[At];
    if CharInSet(Ch, ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) then
      Dec(At)
    else if (Ch = '?') and CharInSet(ALine[At + 1], ['.', '[']) then
      Dec(At)
    else if CharInSet(Ch, [')', ']']) then
    begin
      { back over the balanced group }
      var Depth := 0;
      while At > 0 do
      begin
        if CharInSet(ALine[At], [')', ']']) then
          Inc(Depth)
        else if CharInSet(ALine[At], ['(', '[']) then
        begin
          Dec(Depth);
          if Depth = 0 then
            Break;
        end;
        Dec(At);
      end;
      Dec(At);
    end
    else
      Break;
  end;
  Result := Copy(ALine, At + 1, AStop - 1 - At);
end;

function TIdeShell.ContextOf(AEditor: TCodeEditor): TCodeContext;
begin
  Result.Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  Result.Known := CodeInsight.KnownOutlines(AEditor);
end;

function TIdeShell.ContextOfFile(const AFileName: string): TCodeContext;
begin
  var Text := UnitText(AFileName);
  Result.Lines := Text.Replace(#13#10, #10).Split([#10]);
  var Own := CodeInsight.Outlines.Outline(AFileName, Text);
  Result.Known := [Own];
  for var Outline in CodeInsight.KnownOutlines(nil) do
    if Outline <> Own then
      Result.Known := Result.Known + [Outline];
end;

function TIdeShell.TypeNameOf(AEditor: TCodeEditor; const AName: string; ALine: Integer): string;
begin
  Result := TypeNameIn(ContextOf(AEditor), AName, ALine);
end;

function TIdeShell.MemberOf(AEditor: TCodeEditor; const ATypeName, AName: string): TOutlineNode;
begin
  Result := MemberOfIn(ContextOf(AEditor), ATypeName, AName);
end;

function TIdeShell.ChainTypeOf(AEditor: TCodeEditor; const AChain: string; ALine: Integer): string;
begin
  Result := ChainTypeIn(ContextOf(AEditor), AChain, ALine);
end;

procedure TIdeShell.EditorHoverInfo(ASender: TObject; const APosition: TTextEditorTextPosition; AProbe: Boolean; var AInfo: string);
begin
  if not (ASender is TCodeEditor) then
    Exit;
  { paused: the value of the name (with its .fields) under the mouse }
  if Debugging.DebugPaused and not AProbe then
  begin
    var Expression := TCodeEditor(ASender).WordAtTextPosition(APosition, False, ['.']);
    if Expression <> '' then
    begin
      var Value := Debugging.DebugEvaluate(Expression);
      if (Value <> '') and not Value.StartsWith('unknown name') then
      begin
        AInfo := Expression + ' = ' + Value;
        Exit;
      end;
    end;
  end;
  { a probe asks only whether there is something: the plain text is enough }
  if AProbe then
    AInfo := InsightApi.HoverAt(TCodeEditor(ASender), APosition)
  else
    AInfo := InsightApi.HoverHtmlAt(TCodeEditor(ASender), APosition);
end;

{ text into the editor at APosition as one undoable step (the editor's own selection set for it - a selection
  left from before is not replaced) }
procedure InsertText(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition; const AText: string);
begin
  { the editor puts an empty range's text at the caret: the caret there first }
  AEditor.TextPosition := APosition;
  AEditor.TextBetween[APosition, APosition] := AText;
end;

{ whole lines in before line ALine (0-based; at the end when past it), undoable }
procedure InsertLines(AEditor: TCodeEditor; ALine: Integer; const ALines: array of string);
begin
  var Text := '';
  for var Line in ALines do
    Text := Text + Line + sLineBreak;
  if ALine < AEditor.Lines.Count then
    InsertText(AEditor, GetPosition(1, ALine), Text)
  else
  begin
    var Last := AEditor.Lines.Count - 1;
    InsertText(AEditor, GetPosition(Length(AEditor.Lines[Last]) + 1, Last), sLineBreak + Text.TrimRight([#13, #10]));
  end;
end;

function TIdeShell.RemoveUsesUnits(AEditor: TCodeEditor; const AUnits: TArray<string>): Boolean;
begin
  Result := False;
  if (AEditor = nil) or (Length(AUnits) = 0) then
    Exit;

  var Rewritten := WithoutUsesUnits(AEditor.Text, AUnits);
  Result := Rewritten <> '';
  if Result then
    ReplaceEditorText(AEditor, Rewritten);
end;

{ AText without the characters AFirst..ALast: the blanks after them go too, and a line left empty }
function WithoutPart(const AText: string; AFirst, ALast: Integer): string;
begin
  var First := AFirst;
  while (First > 1) and CharInSet(AText[First - 1], [' ', #9]) do
    Dec(First);
  var StartsLine := (First = 1) or CharInSet(AText[First - 1], [#13, #10]);
  var Last := ALast;
  while (Last < Length(AText)) and CharInSet(AText[Last + 1], [' ', #9]) do
    Inc(Last);
  var EndsLine := (Last = Length(AText)) or CharInSet(AText[Last + 1], [#13, #10]);

  if StartsLine and EndsLine then
  begin
    if (Last < Length(AText)) and (AText[Last + 1] = #13) then
      Inc(Last);
    if (Last < Length(AText)) and (AText[Last + 1] = #10) then
      Inc(Last);
  end
  else if not EndsLine then
  begin
    { the blanks between two units: one side's }
    if not StartsLine and (First = AFirst) then
      Last := ALast;
    First := AFirst;
  end;
  Result := AText;
  Delete(Result, First, Last - First + 1);
end;

{ a token's first and last characters in AText; &Name: the token is the name alone }
function TokenStart(const AText: string; const AToken: TToken): Integer;
begin
  Result := AToken.Offset + 1;
  if (Result > 1) and (AToken.Kind = tkIdentifier) and (AText[Result - 1] = '&') then
    Dec(Result);
end;

function TokenStop(const AToken: TToken): Integer;
begin
  Result := AToken.Offset + Length(AToken.Text);
end;

{ AText without AUnit in one uses clause that has it: its name with its file, the comment between it and its comma, and
  that comma. The rest stays as written: directives, the other comments, the lines. AText itself when no clause has it, or
  it can not go: what is left would lack a unit or have a comma too many with some of the defines }
function WithoutUsedUnit(const AText, AUnit: string): string;
begin
  Result := AText;
  var Tokens := Tokenize(AText);
  var At := 0;
  while At < High(Tokens) do
  begin
    if not Tokens[At].IsWord('uses') then
    begin
      Inc(At);
      Continue;
    end;
    var Opening := At;
    Inc(At);
    { uses export A, B; }
    if Tokens[At].IsWord('export') then
      Inc(At);
    { the clause's units: the tokens each begins and ends with }
    var Firsts: TArray<Integer> := nil;
    var Lasts: TArray<Integer> := nil;
    var Found := -1;
    while (At < High(Tokens)) and not Tokens[At].IsWord(';') do
    begin
      if Tokens[At].Kind = tkIdentifier then
      begin
        Firsts := Firsts + [At];
        var Name := Tokens[At].Text;
        while (At + 2 < High(Tokens)) and Tokens[At + 1].IsWord('.') and (Tokens[At + 2].Kind = tkIdentifier) do
        begin
          Name := Name + '.' + Tokens[At + 2].Text;
          Inc(At, 2);
        end;
        if (At + 2 < High(Tokens)) and Tokens[At + 1].IsWord('in') and (Tokens[At + 2].Kind = Insight.Lexer.tkString) then
          Inc(At, 2);
        Lasts := Lasts + [At];
        if SameText(Name, AUnit) then
          Found := High(Firsts);
      end;
      Inc(At);
    end;
    if (Found < 0) or not Tokens[At].IsWord(';') then
      Continue;

    var First := Firsts[Found];
    var Last := Lasts[Found];
    { a directive between the unit and a comma is a token too: that comma is not this unit's }
    if Tokens[Last + 1].IsWord(',') then
      Exit(WithoutPart(AText, TokenStart(AText, Tokens[First]), TokenStop(Tokens[Last + 1])));

    { its own comment, right after it: Unit1 (Form1) in braces }
    var Ending := TokenStop(Tokens[Last]);
    var Comment := Ending + 1;
    while (Comment <= Length(AText)) and CharInSet(AText[Comment], [' ', #9]) do
      Inc(Comment);
    if (Copy(AText, Comment, 1) = '{') and (Comment < TokenStart(AText, Tokens[Last + 1])) then
      Ending := Pos('}', AText, Comment);

    if Tokens[First - 1].IsWord(',') then
    begin
      var Comma := TokenStart(AText, Tokens[First - 1]);
      if Trim(Copy(AText, Comma + 1, TokenStart(AText, Tokens[First]) - Comma - 1)) = '' then
        Exit(WithoutPart(AText, Comma, Ending));
      { a comment between the two stays }
      Result := WithoutPart(AText, TokenStart(AText, Tokens[First]), Ending);
      Delete(Result, Comma, 1);
      Exit;
    end;

    if Last + 1 <> At then
      Continue;

    if (Length(Firsts) = 1) and not (Tokens[First - 1].Kind = tkDirective) then
    begin
      { the only one: the clause, and an empty line above it }
      var Clause := TokenStart(AText, Tokens[Opening]);
      var Above := Clause;
      while (Above > 1) and CharInSet(AText[Above - 1], [' ', #9]) do
        Dec(Above);
      if (Above > 1) and (AText[Above - 1] = #10) then
      begin
        Dec(Above);
        while (Above > 1) and CharInSet(AText[Above - 1], [' ', #9, #13]) do
          Dec(Above);
        if (Above = 1) or (AText[Above - 1] = #10) then
          Clause := Above;
      end;
      Exit(WithoutPart(AText, Clause, TokenStop(Tokens[At])));
    end;

    { the last one, after conditional ones: their commas go before them (A, [IF] B, [END] C  ->  A [IF] , B [END]) }
    var Depth := 0;
    var Commas := 0;
    var Base := Found;
    for var I := First - 1 downto Opening + 1 do
    begin
      var Token := Tokens[I];
      if Token.IsWord(',') then
        Inc(Commas)
      else if Token.Kind = tkDirective then
      begin
        var Directive := Token.Text.ToLower.TrimLeft(['{', '(', '*', '$']);
        if Directive.StartsWith('endif') or Directive.StartsWith('ifend') then
          Inc(Depth)
        else if Directive.StartsWith('if') then
          Dec(Depth);
      end
      else if (Base > 0) and (I = Lasts[Base - 1]) then
      begin
        Dec(Base);
        if (Depth = 0) or (Base = 0) then
          Break;
      end;
    end;
    var Movable := (Depth = 0) and (Base < Found) and (Commas = Found - Base);
    for var I := Base to Found - 1 do
      Movable := Movable and Tokens[Lasts[I] + 1].IsWord(',');
    if not Movable then
      Continue;
    { from the back: the places before stay }
    Result := WithoutPart(AText, TokenStart(AText, Tokens[First]), Ending);
    for var I := Found - 1 downto Base + 1 do
    begin
      Delete(Result, TokenStart(AText, Tokens[Lasts[I] + 1]), 1);
      Insert(', ', Result, TokenStart(AText, Tokens[Firsts[I]]));
    end;
    Delete(Result, TokenStart(AText, Tokens[Lasts[Base] + 1]), 1);
    Exit;
  end;
end;

function TIdeShell.WithoutUsesUnits(const AText: string; const AUnits: TArray<string>): string;
begin
  { one at a time: a clause is read again after each }
  Result := AText;
  var Before: string;
  repeat
    Before := Result;
    for var Name in AUnits do
      Result := WithoutUsedUnit(Result, Name);
  until Result = Before;
  if Result = AText then
    Result := '';
end;

function TIdeShell.AddUsesUnit(AEditor: TCodeEditor; const AUnit: string; AAtCaret: Boolean): Boolean;
begin
  Result := False;
  var Outline := ParseOutline(AEditor.Text);
  try
    for var Used in Outline.UsedUnits do
      if SameText(Used, AUnit) then
        Exit;
    { the clause to add to: the implementation's, else the first (the interface's, a program's) }
    var Clause: TOutlineNode := nil;
    for var Index := 0 to Outline.Root.Count - 1 do
      if Outline.Root[Index].Kind = okUses then
        if (Clause = nil) or Outline.Root[Index].InImplementation then
          Clause := Outline.Root[Index];
    var Caret := AEditor.TextPosition;
    var InInterface := False;
    if AAtCaret and (Outline.UnitKind = 'unit') then
    begin
      var ImplementationLine := MaxInt;
      for var Index := 0 to AEditor.Lines.Count - 1 do
        if SameText(Trim(AEditor.Lines[Index]), 'implementation') then
          ImplementationLine := Min(ImplementationLine, Index);
      InInterface := Caret.Line < ImplementationLine;
      Clause := nil;
      for var Index := 0 to Outline.Root.Count - 1 do
        if (Outline.Root[Index].Kind = okUses) and (Outline.Root[Index].InImplementation <> InInterface) then
          Clause := Outline.Root[Index];
    end;
    if Assigned(Clause) and (Clause.Count > 0) then
    begin
      { after the clause's last unit (its name's end), before the ; }
      var Last := Clause[Clause.Count - 1];
      var LineText := AEditor.Lines[Last.Line - 1];
      var After := Last.Column + Length(Last.Name);
      if Last.Detail <> '' then
      begin
        { Name in 'File.pas': after the file }
        var InAt := Pos(Last.Detail, LineText);
        if InAt > 0 then
          After := InAt + Length(Last.Detail);
      end;
      { as the clause is laid out: beside the last one when that has others on its line (and it fits), else on a line
        of its own, indented as that line }
      var Beside := (Trim(Copy(LineText, 1, Last.Column - 1)) <> '');
      var Indent := if Beside then Max(Length(LineText) - Length(TrimLeft(LineText)), 2) else Max(Last.Column - 1, 2);
      InsertText(AEditor, GetPosition(After, Last.Line - 1), if Beside and (Length(LineText) + Length(AUnit) + 2 <= 120) then ', ' + AUnit
        else ',' + sLineBreak + StringOfChar(' ', Indent) + AUnit);
      AEditor.TextPosition := Caret;
    end
    else
    begin
      { no clause: one after "implementation" (a unit) or after the program's first line }
      var InsertAfter := 0;
      for var Index := 0 to AEditor.Lines.Count - 1 do
        if SameText(Trim(AEditor.Lines[Index]), if InInterface then 'interface' else 'implementation') and (InsertAfter = 0) then
          InsertAfter := Index;
      if (InsertAfter = 0) and (Outline.UnitKind <> 'unit') then
        InsertAfter := Outline.Root.Line - 1;
      InsertLines(AEditor, InsertAfter + 1, ['', 'uses', '  ' + AUnit + ';']);
      AEditor.TextPosition := if Caret.Line > InsertAfter then GetPosition(Caret.Char, Caret.Line + 3) else Caret;
    end;
    Result := True;
  finally
    Outline.Free;
  end;
end;

{ ATypeName is AOwner or descends from it (class(TBase) followed while known) }
function IsTypeOrDescendant(const AContext: TCodeContext; const ATypeName, AOwner: string): Boolean;
begin
  var TypeName := ATypeName;
  for var Step := 1 to 20 do
  begin
    if TypeName = '' then
      Exit(False);
    if SameText(TypeName, AOwner) then
      Exit(True);
    var Found: TOutlineNode := nil;
    for var Outline in AContext.Known do
      if Found = nil then
        Found := Outline.FindType(TypeName);
    if Found = nil then
      Exit(False);
    TypeName := '';
    var Open := Pos('(', Found.Detail);
    if Open > 0 then
      TypeName := Trim(Copy(Found.Detail, Open + 1, MaxInt).Split([',', ')'])[0]);
  end;
  Result := False;
end;

function TIdeShell.ApplyRename(const ASpots: TArray<TRenameSpot>; const AOldName, ANewName: string; AFormHandler: Boolean): Integer;
begin
  Result := 0;
  { the forms of the method's class and its descendants that name it, asked before their units change }
  var Forms: TArray<string> := nil;
  if AFormHandler then
    Forms := Refactoring.HandlerForms(Refactoring.DeclaringClasses(ASpots, AOldName), AOldName);
  var Followed := Refactoring.FormRename(ASpots, AOldName, ANewName);
  var Files := TStringList.Create;
  try
    Files.Sorted := True;
    Files.Duplicates := dupIgnore;
    for var Spot in ASpots do
      Files.Add(Spot.FileName);
    for var FileName in Files do
    begin
      var Changed := False;
      var Lines := UnitText(FileName).Replace(#13#10, #10).Split([#10]);
      { right to left, bottom to top: the columns before each change stay right }
      for var Index := High(ASpots) downto 0 do
      begin
        var Spot := ASpots[Index];
        if not SameText(Spot.FileName, FileName) or (Spot.Line > Length(Lines)) then
          Continue;
        var LineText := Lines[Spot.Line - 1];
        if SameText(Copy(LineText, Spot.Column, Length(AOldName)), AOldName) then
        begin
          Lines[Spot.Line - 1] := Copy(LineText, 1, Spot.Column - 1) + ANewName + Copy(LineText, Spot.Column + Length(AOldName), MaxInt);
          Changed := True;
          Inc(Result);
        end;
      end;
      if Changed then
        SetUnitText(FileName, string.Join(sLineBreak, Lines), False);
    end;
  finally
    Files.Free;
  end;
  { the forms: an open one in its designer, a closed one in its file }
  for var FormFile in Forms do
  begin
    var IsOpen := False;
    for var Open in FormDesigner.Designs do
    begin
      if not SameText(ExpandFileName(Open.FileName), ExpandFileName(FormFile)) then
        Continue;
      IsOpen := True;
      for var Index := 0 to Open.Designed.Events.Count - 1 do
        if SameText(Open.Designed.Events.ValueFromIndex[Index], AOldName) then
        begin
          Open.Designed.Events.ValueFromIndex[Index] := ANewName;
          Open.Modified := True;
        end;
    end;
    if not IsOpen then
      SetUnitText(FormFile, HandlerRenamedInForm(UnitText(FormFile), AOldName, ANewName), True);
  end;
  { a class or a component the forms name: a form without its class's name is not read when the program runs }
  FollowInForms(Followed);
  if Followed.Kind <> frNothing then
    FormRenames := FormRenames + [Followed];
end;

procedure TIdeShell.FollowInForms(const ARename: TFormRename);
begin
  for var FormFile in ARename.Files do
  begin
    var Before := FormFileText(FormFile);
    var After := RenamedInForm(ARename, Before);
    if After = Before then
      Continue;
    var IsOpen := False;
    for var Open in FormDesigner.Designs do
      if SameText(ExpandFileName(Open.FileName), ExpandFileName(FormFile)) then
      begin
        IsOpen := True;
        FormDesigner.FollowRename(Open, ARename, After);
        Break;
      end;
    if not IsOpen then
      SetUnitText(FormFile, After, True);
  end;
end;

procedure TIdeShell.FollowUndoInForms;
begin
  { the last one first: each is as the forms were when it was made }
  for var Index := High(FormRenames) downto 0 do
  begin
    var Rename := FormRenames[Index];
    var Code := UnitText(Rename.UnitFile);
    var IsOld := DeclaresRenamed(Rename, Code, Rename.OldName);
    if IsOld = DeclaresRenamed(Rename, Code, Rename.NewName) then
      Continue;
    if IsOld = Rename.IsUndone then
      Continue;
    FormRenames[Index].IsUndone := IsOld;
    if IsOld then
    begin
      Rename.OldName := FormRenames[Index].NewName;
      Rename.NewName := FormRenames[Index].OldName;
    end;
    FollowInForms(Rename);
  end;
end;

function TIdeShell.GuessType(AEditor: TCodeEditor; const AName: string; ALine: Integer): string;
begin
  Result := '';
  { the first "Name :=" from the routine's start (or 200 lines up) to the caret's line and a little after }
  var First := Max(0, ALine - 200);
  for var LineIndex := First to Min(AEditor.Lines.Count - 1, ALine + 20) do
  begin
    var Code := Trim(AEditor.Lines[LineIndex]);
    if SameText(Copy(Code, 1, 4), 'var ') then
      Code := Trim(Copy(Code, 5, MaxInt));
    if not SameText(Copy(Code, 1, Length(AName)), AName) then
      Continue;
    var Rest := Trim(Copy(Code, Length(AName) + 1, MaxInt));
    if not Rest.StartsWith(':=') then
      Continue;
    var Value := Trim(Copy(Rest, 3, MaxInt)).TrimRight([';', ' ']);
    if Value = '' then
      Continue;
    Exit(ValueTypeIn(ContextOf(AEditor), Value, LineIndex + 1));
  end;
end;

function TIdeShell.ValueTypeIn(const AContext: TCodeContext; const AValue: string; ALine: Integer): string;
begin
  Result := '';
  { its operators, outside brackets: a comparison, a real division }
  var Depth := 0;
  var Divided := False;
  var Tokens := Tokenize(AValue);
  { A ? B : C is the type of B, or of C beside nil }
  for var Index := 0 to High(Tokens) do
  begin
    if Tokens[Index].IsWord('(') or Tokens[Index].IsWord('[') then
      Inc(Depth)
    else if Tokens[Index].IsWord(')') or Tokens[Index].IsWord(']') then
      Dec(Depth)
    else if (Depth = 0) and IsQuestion(Tokens, Index) then
    begin
      var Waiting := 1;
      var Colon := Index + 1;
      while (Colon < High(Tokens)) and (Waiting > 0) do
      begin
        if IsQuestion(Tokens, Colon) then
          Inc(Waiting)
        else if Tokens[Colon].IsWord(':') then
          Dec(Waiting);
        Inc(Colon);
      end;
      if Waiting > 0 then
        Exit;
      var First := Trim(Copy(AValue, Tokens[Index].Offset + 2, Tokens[Colon - 1].Offset - Tokens[Index].Offset - 1));
      if not SameText(First, 'nil') then
        Result := ValueTypeIn(AContext, First, ALine);
      if Result = '' then
        Result := ValueTypeIn(AContext, Trim(Copy(AValue, Tokens[Colon - 1].Offset + 2, MaxInt)), ALine);
      Exit;
    end;
  end;
  for var Token in Tokens do
    if Token.IsWord('(') or Token.IsWord('[') then
      Inc(Depth)
    else if Token.IsWord(')') or Token.IsWord(']') then
      Dec(Depth)
    else if Depth = 0 then
    begin
      if Token.IsWord('=') or Token.IsWord('<>') or Token.IsWord('<=') or Token.IsWord('>=') or Token.IsWord('in') or Token.IsWord('is') then
        Exit('Boolean');
      if Token.IsWord('/') then
        Divided := True;
    end;
  if Divided then
    Exit('Double');

  if AValue.StartsWith('''') or AValue.StartsWith('$''') then
    Exit('string');
  if SameText(AValue, 'True') or SameText(AValue, 'False') then
    Exit('Boolean');
  if (Length(Tokens) > 0) and (Tokens[0].Kind = tkNumber) then
    Exit(if Tokens[0].Text.Contains('.') then 'Double' else 'Integer');
  { T.Create(...) }
  var Dot := Pos('.', AValue);
  if (Dot > 1) and SameText(Copy(AValue, Dot + 1, 6), 'Create') then
    Exit(Copy(AValue, 1, Dot - 1));
  { a name or a chain: its type }
  var Stop := 1;
  while (Stop <= Length(AValue)) and (CharInSet(AValue[Stop], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.', '(', ')', '[', ']']) or
    ((AValue[Stop] = '?') and (Stop < Length(AValue)) and CharInSet(AValue[Stop + 1], ['.', '[']))) do
    Inc(Stop);
  if Stop > 1 then
    Result := ChainTypeIn(AContext, Copy(AValue, 1, Stop - 1), ALine);
  { A ?? B is the value }
  if Copy(AValue, Stop, MaxInt).TrimLeft.StartsWith('??') then
    Result := Result.TrimRight(['?']);
end;

function TIdeShell.SurroundWith(AEditor: TCodeEditor; const AKind: string): Boolean;
begin
  Result := False;
  if AEditor = nil then
    Exit;
  var Lines := AEditor.Text.Replace(#13#10, #10).Split([#10]);
  var First := AEditor.TextPosition.Line;
  var Last := First;
  if AEditor.SelectionAvailable then
  begin
    First := AEditor.SelectionStartPosition.Line;
    Last := AEditor.SelectionEndPosition.Line;
    if (Last > First) and (AEditor.SelectionEndPosition.Char <= 1) then
      Dec(Last);
  end;
  if (First < 0) or (Last > High(Lines)) then
    Exit;
  var Indent := Copy(Lines[First], 1, Length(Lines[First]) - Length(TrimLeft(Lines[First])));
  var Inner: TArray<string> := nil;
  for var Index := First to Last do
    Inner := Inner + [if Trim(Lines[Index]) = '' then '' else '  ' + Lines[Index]];
  var Head, Tail: TArray<string>;
  { where the caret goes: a line of the result (relative to First) and its column }
  var CaretLine, CaretChar: Integer;
  if AKind = 'begin' then
  begin
    Head := [Indent + 'begin'];
    Tail := [Indent + 'end;'];
    CaretLine := 1;
    CaretChar := Length(Indent) + 3;
  end
  else if AKind = 'finally' then
  begin
    Head := [Indent + 'try'];
    Tail := [Indent + 'finally', Indent + '  ', Indent + 'end;'];
    CaretLine := 1 + Length(Inner) + 1;
    CaretChar := Length(Indent) + 3;
  end
  else if AKind = 'except' then
  begin
    Head := [Indent + 'try'];
    Tail := [Indent + 'except', Indent + '  on E: Exception do', Indent + '    ', Indent + 'end;'];
    CaretLine := 1 + Length(Inner) + 2;
    CaretChar := Length(Indent) + 5;
  end
  else if AKind = 'ifdef' then
  begin
    { a directive's lines stay where the code is (not indented) }
    Inner := Copy(Lines, First, Last - First + 1);
    Head := [Indent + '{$IFDEF }'];
    Tail := [Indent + '{$ENDIF}'];
    CaretLine := 0;
    CaretChar := Length(Indent) + 9;
  end
  else if (AKind = 'if') or (AKind = 'for') or (AKind = 'while') then
  begin
    var Opening := if AKind = 'if' then 'if  then' else if AKind = 'for' then 'for var I := 0 to  do' else 'while  do';
    Head := [Indent + Opening, Indent + 'begin'];
    Tail := [Indent + 'end;'];
    CaretLine := 0;
    CaretChar := Length(Indent) + (if AKind = 'if' then 4 else if AKind = 'for' then 19 else 7);
  end
  else
    Exit;
  var Output: TArray<string> := Copy(Lines, 0, First) + Head + Inner + Tail + Copy(Lines, Last + 1, MaxInt);
  ReplaceEditorText(AEditor, string.Join(sLineBreak, Output));
  AEditor.TextPosition := GetPosition(CaretChar, First + CaretLine);
  Result := True;
end;

function TIdeShell.DuplicateLine(AEditor: TCodeEditor): Boolean;
begin
  Result := False;
  if (AEditor = nil) or (AEditor.TextPosition.Line >= AEditor.Lines.Count) then
    Exit;
  var Line := AEditor.TextPosition.Line;
  InsertLines(AEditor, Line + 1, [AEditor.Lines[Line]]);
  AEditor.TextPosition := GetPosition(AEditor.TextPosition.Char, Line + 1);
  Result := True;
end;

{ the quoted text around the caret: its 1-based columns (quotes included), '' none }
function TIdeShell.StringLiteralAt(AEditor: TCodeEditor; out AStart, AStop: Integer): string;
begin
  Result := '';
  AStart := 0;
  AStop := 0;
  var Caret := AEditor.TextPosition;
  if Caret.Line >= AEditor.Lines.Count then
    Exit;
  var Line := AEditor.Lines[Caret.Line];
  var Index := 1;
  while Index <= Length(Line) do
  begin
    if (Line[Index] = '/') and (Index < Length(Line)) and (Line[Index + 1] = '/') then
      Break;
    if Line[Index] = '''' then
    begin
      var Start := Index;
      Inc(Index);
      while Index <= Length(Line) do
      begin
        if Line[Index] = '''' then
        begin
          if (Index < Length(Line)) and (Line[Index + 1] = '''') then
            Inc(Index, 2)
          else
            Break;
        end
        else
          Inc(Index);
      end;
      if (Caret.Char >= Start) and (Caret.Char <= Index + 1) then
      begin
        AStart := Start;
        AStop := Index;
        Exit(Copy(Line, Start, Index - Start + 1));
      end;
    end;
    Inc(Index);
  end;
end;

{ AText with the unit name AOld written ANew: in the unit line, the uses clauses (the file after an "in" too) and as a
  qualifier (AOld.) - never in a comment or another string; all else stays as it was }
function RenameUnitInText(const AText, AOld, ANew: string): string;
begin
  Result := AText;
  var Tokens := Tokenize(AText, True);
  { the old name's tokens (a dotted one's parts and the dots), the end's not counted }
  var OldTokens := Tokenize(AOld);
  var OldCount := High(OldTokens);
  if OldCount < 1 then
    Exit;

  var IsOldAt := function(AAt: Integer): Boolean
    begin
      Result := (AAt + OldCount <= High(Tokens)) and ((AAt = 0) or not Tokens[AAt - 1].IsWord('.'));
      for var Index := 0 to OldCount - 1 do
        Result := Result and SameText(Tokens[AAt + Index].Text, OldTokens[Index].Text);
    end;

  var Heading := 0;
  while (Heading < High(Tokens)) and (Tokens[Heading].Kind = tkDirective) do
    Inc(Heading);
  var IsPackage := Tokens[Heading].IsWord('package');
  { the places (from 0) of the old name }
  var Places: TArray<Integer> := nil;
  { the units used whose names start with the old one's: AOld.More }
  var Longer: TArray<string> := nil;
  var InUses := False;
  for var Index := 0 to High(Tokens) do
  begin
    var Token := Tokens[Index];
    if InUses then
    begin
      if Token.IsWord(';') then
        InUses := False
      else if (Token.Kind = Insight.Lexer.tkString) and Tokens[Index - 1].IsWord('in') then
      begin
        { in '..\AOld.pas' }
        var Path := Copy(Token.Text, 2, Length(Token.Text) - 2);
        var NameStart := Path.LastIndexOfAny(['\', '/']) + 1;
        if SameText(ChangeFileExt(Copy(Path, NameStart + 1, MaxInt), ''), AOld) then
          Places := Places + [Token.Offset + 1 + NameStart];
      end
      else if IsOldAt(Index) then
        if not Tokens[Index + OldCount].IsWord('.') then
          Places := Places + [Token.Offset]
        else
        begin
          var Name := AOld;
          var At := Index + OldCount;
          while (At + 1 < High(Tokens)) and Tokens[At].IsWord('.') do
          begin
            Name := Name + '.' + Tokens[At + 1].Text;
            Inc(At, 2);
          end;
          Longer := Longer + [Name];
        end;
    end
    else if Token.IsWord('uses') or (IsPackage and Token.IsWord('contains')) then
      InUses := True
    else if IsOldAt(Index) then
      if (Index = Heading + 1) and (Tokens[Heading].IsWord('unit') or Tokens[Heading].IsWord('program') or
        Tokens[Heading].IsWord('library') or IsPackage) then
        Places := Places + [Token.Offset]
      else if Tokens[Index + OldCount].IsWord('.') then
      begin
        var OfLonger := False;
        for var Name in Longer do
          OfLonger := OfLonger or SameText(Copy(AText, Token.Offset + 1, Length(Name) + 1), Name + '.');
        if not OfLonger then
          Places := Places + [Token.Offset];
      end;
  end;

  for var Index := High(Places) downto 0 do
    Result := Copy(Result, 1, Places[Index]) + ANew + Copy(Result, Places[Index] + Length(AOld) + 1, MaxInt);
end;

{ 'Hello ' + Name + '!' -> Format('Hello %s!', [Name]): the + at the top level (outside strings and brackets) split it,
  string literals are the text (a % doubled), the rest the arguments; '' when it is not a concatenation with both }
function FormatOfConcatenation(const AText: string): string;
begin
  Result := '';
  var Parts: TArray<string> := nil;
  var Depth := 0;
  var InString := False;
  var Start := 1;
  for var At := 1 to Length(AText) do
  begin
    var Ch := AText[At];
    if Ch = '''' then
      InString := not InString
    else if not InString then
      if CharInSet(Ch, ['(', '[']) then
        Inc(Depth)
      else if CharInSet(Ch, [')', ']']) then
        Dec(Depth)
      else if (Ch = '+') and (Depth = 0) then
      begin
        Parts := Parts + [Trim(Copy(AText, Start, At - Start))];
        Start := At + 1;
      end;
  end;
  Parts := Parts + [Trim(Copy(AText, Start, MaxInt))];
  if Length(Parts) < 2 then
    Exit;
  var Pattern := '';
  var Arguments: TArray<string> := nil;
  for var Part in Parts do
    if (Length(Part) >= 2) and Part.StartsWith('''') and Part.EndsWith('''') and
      not Copy(Part, 2, Length(Part) - 2).Replace('''''', '').Contains('''') then
      Pattern := Pattern + Copy(Part, 2, Length(Part) - 2).Replace('%', '%%')
    else if Part <> '' then
    begin
      Pattern := Pattern + '%s';
      Arguments := Arguments + [Part];
    end
    else
      Exit;
  if Length(Arguments) = 0 then
    Exit;
  Result := 'Format(''' + Pattern + ''', [' + string.Join(', ', Arguments) + '])';
end;

{ a routine header's parameter list with const before its managed value parameters ('' when none changed) }
function ConstParameterList(const AHeader: string): string;
begin
  Result := '';
  var Open := Pos('(', AHeader);
  var Close := AHeader.LastIndexOf(')') + 1;
  if (Open = 0) or (Close <= Open) then
    Exit;
  var Groups := Copy(AHeader, Open + 1, Close - Open - 1).Split([';']);
  var Changed := False;
  for var Index := 0 to High(Groups) do
  begin
    var Group := Trim(Groups[Index]);
    var Lower := LowerCase(Group);
    if Lower.StartsWith('var ') or Lower.StartsWith('const ') or Lower.StartsWith('out ') or (Pos(':', Group) = 0) then
      Continue;
    var TypeName := Trim(Copy(Group, Pos(':', Group) + 1, MaxInt));
    if Pos('=', TypeName) > 0 then
      TypeName := Trim(Copy(TypeName, 1, Pos('=', TypeName) - 1));
    var LowerType := LowerCase(TypeName);
    var Managed := (LowerType = 'string') or (LowerType = 'ansistring') or (LowerType = 'unicodestring') or
      (LowerType = 'widestring') or (LowerType = 'variant') or (LowerType = 'olevariant') or
      LowerType.StartsWith('tarray<') or LowerType.StartsWith('array of') or
      ((Length(TypeName) > 1) and (TypeName[1] = 'I') and CharInSet(TypeName[2], ['A'..'Z']));
    if not Managed then
      Continue;
    Groups[Index] := (if Index > 0 then ' ' else '') + 'const ' + Group;
    Changed := True;
  end;
  if not Changed then
    Exit;
  for var Index := 1 to High(Groups) do
    if not Groups[Index].StartsWith(' ') then
      Groups[Index] := ' ' + TrimLeft(Groups[Index]);
  Result := Copy(AHeader, 1, Open) + TrimLeft(string.Join(';', Groups)) + Copy(AHeader, Close, MaxInt);
end;

function TIdeShell.ClassAtCaret(AEditor: TCodeEditor; AOutline: TOutline): TOutlineNode;
begin
  Result := nil;
  var Line := AEditor.TextPosition.Line + 1;
  for var Node in AOutline.Types do
    if (Node.Kind = okClass) and (Node.Line <= Line) and (Node.EndLine >= Line) then
      Result := Node;
  if Assigned(Result) then
    Exit;
  for var Index := 0 to AOutline.Root.Count - 1 do
  begin
    var Body := AOutline.Root[Index];
    if (Body.Kind = okRoutine) and (Body.Line <= Line) and (Body.EndLine >= Line) and (Pos('.', Body.Name) > 0) then
      Result := AOutline.FindType(Copy(Body.Name, 1, LastDelimiter('.', Body.Name) - 1));
  end;
  if Assigned(Result) and (Result.Kind <> okClass) then
    Result := nil;
end;

{ "(...)" from AStart (the "(") to its matching ")" in AText: the inside, the position after; '' none }
function BracketedFrom(const AText: string; AStart: Integer; out AAfter: Integer): string;
begin
  Result := '';
  AAfter := AStart;
  if (AStart > Length(AText)) or (AText[AStart] <> '(') then
    Exit;
  var Depth := 0;
  var Quoted := False;
  for var Index := AStart to Length(AText) do
  begin
    var Ch := AText[Index];
    if Ch = '''' then
      Quoted := not Quoted
    else if not Quoted and ((Ch = '(') or (Ch = '[')) then
      Inc(Depth)
    else if not Quoted and ((Ch = ')') or (Ch = ']')) then
    begin
      Dec(Depth);
      if Depth = 0 then
      begin
        AAfter := Index + 1;
        Exit(Copy(AText, AStart + 1, Index - AStart - 1));
      end;
    end;
  end;
end;

{ text split at the commas (or semicolons) outside brackets and quotes }
function SplitTop(const AText: string; ASeparator: Char): TArray<string>;
begin
  Result := nil;
  var Depth := 0;
  var Quoted := False;
  var Part := '';
  for var Ch in AText do
  begin
    if Ch = '''' then
      Quoted := not Quoted
    else if not Quoted and ((Ch = '(') or (Ch = '[')) then
      Inc(Depth)
    else if not Quoted and ((Ch = ')') or (Ch = ']')) then
      Dec(Depth);
    if (Ch = ASeparator) and (Depth = 0) and not Quoted then
    begin
      Result := Result + [Trim(Part)];
      Part := '';
    end
    else
      Part := Part + Ch;
  end;
  if Trim(Part) <> '' then
    Result := Result + [Trim(Part)];
end;

{ parameters' names in order, and their defaults ('' none): "const A, B: Integer; C: string = 'x'" }
procedure ParamNames(const AParams: string; out ANames, ADefaults: TArray<string>);
begin
  ANames := nil;
  ADefaults := nil;
  for var Group in SplitTop(AParams, ';') do
  begin
    var Colon := Pos(':', Group);
    var Head := if Colon > 0 then Copy(Group, 1, Colon - 1) else Group;
    var Default := '';
    var Equals := Pos('=', Group);
    if Equals > 0 then
      Default := Trim(Copy(Group, Equals + 1, MaxInt));
    for var Word in ['const ', 'var ', 'out ', 'constref '] do
      if LowerCase(Head).StartsWith(Word) then
        Head := Copy(Head, Length(Word) + 1, MaxInt);
    for var Name in Head.Split([',']) do
      if Trim(Name) <> '' then
      begin
        ANames := ANames + [Trim(Name)];
        ADefaults := ADefaults + [Default];
      end;
  end;
end;

function TIdeShell.RoutineParamsAt(AEditor: TCodeEditor): string;
begin
  Result := '';
  var OldName: string;
  var FormHandler: Boolean;
  Result := Refactoring.HeadingParams(Refactoring.DeclaredSpots(AEditor, AEditor.TextPosition, OldName, FormHandler));
end;

function TIdeShell.NavBarOf(AEditor: TCodeEditor): TNavBar;
begin
  for var Bar in NavBars do
    if Bar.Editor = AEditor then
      Exit(Bar);
  Result := nil;
end;

procedure TIdeShell.FillNavMembers(ABar: TNavBar; ATypeIndex: Integer);
begin
  ABar.Members.Items.Clear;
  ABar.MemberLines := nil;
  var Outline := CodeInsight.Outlines.Outline(ABar.FileName, ABar.Editor.Text);
  if (ATypeIndex >= 0) and (ATypeIndex <= High(ABar.TypeNames)) then
  begin
    var TypeName := ABar.TypeNames[ATypeIndex];
    var TypeNode := Outline.FindType(TypeName);
    { the methods' bodies (TX.Name) first, then the declared members without one }
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Body := Outline.Root[Index];
      if (Body.Kind = okRoutine) and SameText(Copy(Body.Name, 1, Length(TypeName) + 1), TypeName + '.') then
      begin
        ABar.Members.Items.Add(Copy(Body.Name, Length(TypeName) + 2, MaxInt) + Body.Detail);
        ABar.MemberLines := ABar.MemberLines + [Body.Line];
      end;
    end;
    if Assigned(TypeNode) then
      for var Index := 0 to TypeNode.Count - 1 do
      begin
        var Member := TypeNode[Index];
        if not (Member.Kind in [okField, okMethod, okProperty]) then
          Continue;
        var HasBody := False;
        for var Body := 0 to Outline.Root.Count - 1 do
          if SameText(Outline.Root[Body].Name, TypeName + '.' + Member.Name) then
            HasBody := True;
        if HasBody then
          Continue;
        ABar.Members.Items.Add(Member.Name + (if Member.Kind = okMethod then Member.Detail else ': ' + Member.Detail));
        ABar.MemberLines := ABar.MemberLines + [Member.Line];
      end;
  end
  else
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Routine := Outline.Root[Index];
      if (Routine.Kind = okRoutine) and (Pos('.', Routine.Name) = 0) and ((Outline.UnitKind <> 'unit') or Routine.InImplementation) then
      begin
        ABar.Members.Items.Add(Routine.Name + Routine.Detail);
        ABar.MemberLines := ABar.MemberLines + [Routine.Line];
      end;
    end;
end;

procedure TIdeShell.UpdateNavBar(ABar: TNavBar);
begin
  var Caret := ABar.Editor.TextPosition;
  var Signature := Format('%d|%d|%d', [ABar.Editor.Lines.Count, Length(ABar.Editor.Text), Caret.Line]);
  if Signature = ABar.Signature then
    Exit;
  ABar.Signature := Signature;
  var Outline := CodeInsight.Outlines.Outline(ABar.FileName, ABar.Editor.Text);
  ABar.Filling := True;
  try
    { the types: the unit's classes, records, interfaces; first "(the unit)" for its routines }
    var Names: TArray<string> := nil;
    var Lines: TArray<Integer> := [Outline.Root.Line];
    for var TypeNode in Outline.Types do
      if TypeNode.Kind in [okClass, okRecord, okInterface] then
      begin
        Names := Names + [TypeNode.Name];
        Lines := Lines + [TypeNode.Line];
      end;
    if string.Join(',', Names) <> string.Join(',', ABar.TypeNames) then
    begin
      ABar.TypeNames := Names;
      ABar.Types.Items.Clear;
      ABar.Types.Items.Add(if Outline.UnitName <> '' then Outline.UnitName else ExtractFileName(ABar.FileName));
      for var Name in Names do
        ABar.Types.Items.Add(Name);
    end;
    ABar.TypeLines := Lines;
    { the caret's type: the one whose declaration or method body it is in }
    var CaretLine := Caret.Line + 1;
    var TypeIndex := -1;
    for var Index := 0 to High(Names) do
    begin
      var TypeNode := Outline.FindType(Names[Index]);
      if Assigned(TypeNode) and (TypeNode.Line <= CaretLine) and (TypeNode.EndLine >= CaretLine) then
        TypeIndex := Index;
    end;
    var BodyLine := 0;
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Body := Outline.Root[Index];
      if (Body.Kind = okRoutine) and (Body.Line <= CaretLine) and (Body.EndLine >= CaretLine) then
      begin
        BodyLine := Body.Line;
        if Pos('.', Body.Name) > 0 then
          for var Named := 0 to High(Names) do
            if SameText(Names[Named], Copy(Body.Name, 1, LastDelimiter('.', Body.Name) - 1)) then
              TypeIndex := Named;
      end;
    end;
    ABar.Types.ItemIndex := TypeIndex + 1;
    FillNavMembers(ABar, TypeIndex);
    ABar.Members.ItemIndex := -1;
    for var Index := 0 to High(ABar.MemberLines) do
      if (ABar.MemberLines[Index] = BodyLine) and (BodyLine > 0) then
        ABar.Members.ItemIndex := Index;
  finally
    ABar.Filling := False;
  end;
end;

procedure TNavBar.TypesChange(Sender: TObject);
begin
  if Filling then
    Exit;
  var Index := Types.ItemIndex;
  TIdeShell(Shell).FillNavMembers(Self, Index - 1);
  if (Index >= 0) and (Index <= High(TypeLines)) then
  begin
    Editor.TextPosition := GetPosition(1, TypeLines[Index] - 1);
    Editor.SetFocus;
  end;
end;

procedure TNavBar.MembersChange(Sender: TObject);
begin
  if Filling then
    Exit;
  var Index := Members.ItemIndex;
  if (Index >= 0) and (Index <= High(MemberLines)) then
  begin
    Editor.TextPosition := GetPosition(1, MemberLines[Index] - 1);
    Editor.SetFocus;
  end;
end;

function TIdeShell.OtherSideLine(AEditor: TCodeEditor): Integer;
begin
  Result := 0;
  var Outline := ParseOutline(AEditor.Text);
  try
    var CaretLine := AEditor.TextPosition.Line + 1;
    { in a body: its declaration (in its class, or the unit routine's in the interface) }
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Body := Outline.Root[Index];
      if (Body.Kind <> okRoutine) or not Body.InImplementation or (Body.Line > CaretLine) or (Body.EndLine < CaretLine) then
        Continue;
      var Dot := LastDelimiter('.', Body.Name);
      if Dot > 0 then
      begin
        var Owner := Outline.FindType(Copy(Body.Name, 1, Dot - 1));
        if Assigned(Owner) then
          for var Member := 0 to Owner.Count - 1 do
            if (Owner[Member].Kind = okMethod) and SameText(Owner[Member].Name, Copy(Body.Name, Dot + 1, MaxInt)) then
              Exit(Owner[Member].Line);
      end
      else
        for var Other := 0 to Outline.Root.Count - 1 do
          if (Outline.Root[Other].Kind = okRoutine) and not Outline.Root[Other].InImplementation and
            SameText(Outline.Root[Other].Name, Body.Name) then
            Exit(Outline.Root[Other].Line);
      Exit;
    end;
    { on a declaration: its body }
    for var TypeNode in Outline.Types do
      for var Member := 0 to TypeNode.Count - 1 do
        if (TypeNode[Member].Kind = okMethod) and (TypeNode[Member].Line = CaretLine) then
          for var Index := 0 to Outline.Root.Count - 1 do
            if (Outline.Root[Index].Kind = okRoutine) and SameText(Outline.Root[Index].Name, TypeNode.Name + '.' + TypeNode[Member].Name) then
              Exit(Outline.Root[Index].Line);
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Declared := Outline.Root[Index];
      if (Declared.Kind = okRoutine) and not Declared.InImplementation and (Declared.Line = CaretLine) then
        for var Other := 0 to Outline.Root.Count - 1 do
          if (Outline.Root[Other].Kind = okRoutine) and Outline.Root[Other].InImplementation and
            SameText(Outline.Root[Other].Name, Declared.Name) then
            Exit(Outline.Root[Other].Line);
    end;
  finally
    Outline.Free;
  end;
end;

procedure TIdeShell.RecordPlace;
begin
  var Editor := ActiveEditor;
  if (Editor = nil) or (Tabs.ActivePage = nil) then
    Exit;
  var Place: TCodePlace;
  Place.FileName := Tabs.ActivePage.Hint;
  Place.Line := Editor.TextPosition.Line + 1;
  Place.Column := Editor.TextPosition.Char;
  { a jump after going back forgets the forward part }
  SetLength(History, HistoryIndex);
  History := History + [Place];
  HistoryIndex := Length(History);
end;

procedure TIdeShell.GoToPlace(const APlace: TCodePlace);
begin
  var Editor := OpenFile(APlace.FileName);
  if Assigned(Editor) then
  begin
    Editor.TextPosition := GetPosition(Max(1, APlace.Column), APlace.Line - 1);
    Editor.SetFocus;
  end;
end;

procedure TIdeShell.NavigateHistory(AStep: Integer);
begin
  if (AStep < 0) and (HistoryIndex > 0) then
  begin
    { going back the first time: where we are now goes on the list, to come forward to }
    if HistoryIndex = Length(History) then
    begin
      { no editor in front (a design, the welcome page): nothing was added }
      var Count := Length(History);
      RecordPlace;
      if Length(History) > Count then
        Dec(HistoryIndex);
    end;
    Dec(HistoryIndex);
    GoToPlace(History[HistoryIndex]);
  end
  else if (AStep > 0) and (HistoryIndex < High(History)) then
  begin
    Inc(HistoryIndex);
    GoToPlace(History[HistoryIndex]);
  end;
end;

{ a JSON string's text: the quotes and the backslashes }
function JsonQuote(const AText: string): string;
begin
  Result := '"' + AText.Replace('\', '\\').Replace('"', '\"') + '"';
end;

{ kernel32's process list (psapi's, in kernel32 since Windows 7) }
function K32EnumProcesses(lpidProcess: PCardinal; cb: Cardinal; out lpcbNeeded: Cardinal): BOOL; stdcall;
  external 'kernel32.dll' name 'K32EnumProcesses';

function TIdeShell.CommentAt(const AFileName: string; ALine: Integer): string;
begin
  Result := '';
  var Lines: TArray<string> := nil;
  var Open := EditorForFile(AFileName);
  if Assigned(Open) then
    Lines := Open.Text.Replace(#13#10, #10).Split([#10])
  else if FileExists(AFileName) then
    try
      Lines := TFile.ReadAllLines(AFileName, TEncoding.UTF8);
    except
      Exit;
    end;
  Result := DeclarationComment(Lines, ALine);
end;

function TIdeShell.NewPackageIn(const AParent: string): string;
begin
  var Number := 1;
  while DirectoryExists(TPath.Combine(AParent, 'Package' + IntToStr(Number))) do
    Inc(Number);
  var Name := 'Package' + IntToStr(Number);
  Result := TPath.Combine(AParent, Name);
  WritePackage(Result, Name);
end;

function TIdeShell.WritePackage(const AFolder, AName: string): string;
begin
  ForceDirectories(AFolder);
  TFile.WriteAllText(NewProjectFileOf(AFolder, AName), ProjectArea.NewProjectSettings(AName + PackageFileExtension) + sLineBreak,
    TEncoding.UTF8);
  Result := TPath.Combine(AFolder, AName + PackageFileExtension);
  WriteSourceFile(Result, PackageSource(AName));
end;

function TIdeShell.ActivePackageFile: string;
begin
  Result := ProjectArea.ProjectMainFile;
  if not IsPackageFileName(Result) then
    Result := '';
end;

function TIdeShell.AddUnitToPackage(const APackageFile, AUnitFile: string): Boolean;
begin
  Result := False;
  if not FileExists(APackageFile) then
    Exit;
  var Text := PackageEditor.PackageText(APackageFile);
  var UnitName := ChangeFileExt(ExtractFileName(AUnitFile), '');
  for var Entry in PackageEntries(Text, PackageContains) do
    if SameText(PackageEntryName(Entry), UnitName) then
      Exit;
  PackageEditor.WritePackage(APackageFile, WithPackageEntry(Text, PackageContains, UnitName));
  { a unit from another folder: that folder on the package project's unit path (.lumiproj "paths" - a package's
    contains takes names only) }
  var PackageDir := ExtractFilePath(ExpandFileName(APackageFile));
  var UnitDir := ExtractFilePath(ExpandFileName(AUnitFile));
  var ProjectFile := ProjectFileFor(PackageDir);
  if not SameText(UnitDir, PackageDir) and FileExists(ProjectFile) then
  begin
    var Doc := ParseJsonObject(ReadProjectText(ProjectFile));
    if Assigned(Doc) then
      try
        var Relative := ExcludeTrailingPathDelimiter(ExtractRelativePath(PackageDir, UnitDir));
        var Paths := Doc.A['paths'];
        var Listed := False;
        for var Index := 0 to Paths.Count - 1 do
          if SameText(ExcludeTrailingPathDelimiter(Paths.S[Index]), Relative) then
            Listed := True;
        if not Listed then
        begin
          Paths.Add(Relative);
          WriteJsonFile(ProjectFile, Doc);
        end;
      finally
        Doc.Free;
      end;
  end;
  Result := True;
end;

function TIdeShell.NewComponentUnit(AAncestor: TClass; const AClassName, APage, AFolder: string): string;
begin
  var UnitName := Copy(AClassName, 2, MaxInt);
  if UnitName = '' then
    UnitName := AClassName;
  Result := TPath.Combine(AFolder, UnitName + '.pas');
  var Number := 1;
  while FileExists(Result) do
  begin
    Inc(Number);
    Result := TPath.Combine(AFolder, UnitName + IntToStr(Number) + '.pas');
  end;
  WriteComponentUnit(AAncestor, AClassName, APage, Result);
end;

procedure TIdeShell.WriteComponentUnit(AAncestor: TClass; const AClassName, APage, AUnitFile: string);
begin
  var UnitName := ChangeFileExt(ExtractFileName(AUnitFile), '');
  var AncestorUnit := AAncestor.UnitName;
  { the units' names in full, as the ancestor's is }
  var UsesList: TArray<string> := ['System.SysUtils', 'System.Classes'];
  if not SameText(AncestorUnit, 'System.Classes') and not SameText(AncestorUnit, 'Classes') then
    UsesList := UsesList + [AncestorUnit];
  WriteSourceFile(AUnitFile, 'unit ' + UnitName + ';' + sLineBreak + sLineBreak + 'interface' + sLineBreak + sLineBreak +
    UsesClause(UsesList) + sLineBreak + sLineBreak + 'type' + sLineBreak + '  ' + AClassName + ' = class(' + AAncestor.ClassName + ')' +
    sLineBreak + '  private' + sLineBreak + sLineBreak + '  protected' + sLineBreak + sLineBreak + '  public' + sLineBreak + sLineBreak +
    '  published' + sLineBreak + sLineBreak + '  end;' + sLineBreak + sLineBreak + 'procedure Register;' + sLineBreak + sLineBreak +
    'implementation' + sLineBreak + sLineBreak + 'procedure Register;' + sLineBreak + 'begin' + sLineBreak + '  RegisterComponents(''' +
    APage + ''', [' + AClassName + ']);' + sLineBreak + 'end;' + sLineBreak + sLineBreak + 'end.' + sLineBreak);
end;

{ a form file's value text: Url = "http://..." -> http://... }
function FormValueText(const ALine: string): string;
begin
  Result := Trim(Copy(ALine, Pos('=', ALine) + 1, MaxInt));
  if (Length(Result) >= 2) and (Result[1] = '"') and (Result[Length(Result)] = '"') then
    Result := Copy(Result, 2, Length(Result) - 2).Replace('\"', '"');
end;

{ a Pascal string literal from AText's first quote: 'it''s' + more -> it's (the first part only) }
{ the text of a string constant's value - its literals, #13#10 and sLineBreak put together with +, up to the ; - as
  a language file writes it (a line break as \n) }
function PascalLiteralText(const AText: string): string;
begin
  Result := '';
  var At := 1;
  while (At <= Length(AText)) and (AText[At] <> ';') do
    if AText[At] = '''' then
    begin
      Inc(At);
      while At <= Length(AText) do
      begin
        if AText[At] = '''' then
        begin
          Inc(At);
          if (At > Length(AText)) or (AText[At] <> '''') then
            Break;
        end;
        Result := Result + AText[At];
        Inc(At);
      end;
    end
    else if AText[At] = '#' then
    begin
      var Digits := '';
      Inc(At);
      while (At <= Length(AText)) and CharInSet(AText[At], ['0'..'9', '$', 'A'..'F', 'a'..'f']) do
      begin
        Digits := Digits + AText[At];
        Inc(At);
      end;
      Result := Result + Char(StrToIntDef(Digits, 32));
    end
    else if SameText(Copy(AText, At, 10), 'sLineBreak') then
    begin
      Result := Result + #10;
      Inc(At, 10);
    end
    else
      Inc(At);
  Result := Result.Replace(#13, '').Replace(#10, '\n');
end;

procedure TIdeShell.RefreshDataExplorer;
begin
  DataTree.RootNodes.Clear;
  for var Source in ProjectArea.ProjectDataSources do
  begin
    var Node := TTreeNode(DataTree.RootNodes.Add);
    Node.Text := ChangeFileExt(ExtractFileName(Source.FileName), '') + '.' + Source.Name;
    Node.Hint := Source.Url;
    var UrlNode := Node.AddChild(Source.Url);
    UrlNode.Hint := Source.Url;
    for var Field in Source.Fields do
      Node.AddChild(Field).Hint := Source.Url;
  end;
end;

procedure TIdeShell.ShowDataRows(const AUrl: string);
begin
  if AUrl = '' then
    Exit;
  DataRows.Text := 'GET ' + AUrl;
  Inc(DataRowsSerial);
  var Serial := DataRowsSerial;
  var Shell := Self;
  TThread.CreateAnonymousThread(procedure
    begin
      var Shown := '';
      try
        var Response := THttpRequest.New('GET', AUrl).Send;
        if Response.StatusCode = 0 then
          raise Exception.Create(Response.Error);
        Shown := Format('HTTP %d', [Response.StatusCode]) + sLineBreak;
        var Parsed := TJsonBaseObject.Parse(Response.Body);
        if Assigned(Parsed) then
          try
            Shown := Shown + Parsed.ToJSON(False);
          finally
            Parsed.Free;
          end
        else
          Shown := Shown + Response.Body;
      except
        on E: Exception do
          Shown := E.Message;
      end;
      Vcl.Base.Forms.Queue(procedure
        begin
          if Serial = Shell.DataRowsSerial then
            Shell.DataRows.Text := Shown;
        end);
    end).Start;
end;

{ below, with the debugger's trees }

{ does the debugger stop at this exception (Tools > Options > Debugger): not a language exception's (no class) -
  always; a language exception's - when they are notified of and its class is not one to ignore }
function ExceptionStops(const AOptions: TIdeOptions; const AClass, AMessage, AFolder: string): Boolean;
begin
  if Trim(AClass) = '' then
    Exit(True);
  if not AOptions.NotifyExceptions then
    Exit(False);
  for var Ignored in AOptions.IgnoredExceptions.Split([';', ',', ' ', #13, #10], TStringSplitOptions.ExcludeEmpty) do
    if SameText(Trim(Ignored), Trim(AClass)) then
      Exit(False);

  { the project's rules: the class, the message's pattern, or both }
  if AFolder <> '' then
    for var Rule in ProjectExceptionRules(AFolder) do
    begin
      var ClassMatches := (Rule.ClassName = '') or SameText(Rule.ClassName, Trim(AClass));
      var MessageMatches := Rule.Message = '';
      if not MessageMatches then
        try
          MessageMatches := TRegEx.IsMatch(AMessage, Rule.Message);
        except
          { a pattern that is not one: the text itself }
          MessageMatches := AMessage.Contains(Rule.Message);
        end;
      if ClassMatches and MessageMatches then
        Exit(False);
    end;

  Result := True;
end;

function ExceptionRulesFile(const AFolder: string): string;
begin
  Result := TPath.Combine(TPath.Combine(AFolder, '.lumi'), 'debug.json');
end;

function ProjectExceptionRules(const AFolder: string): TArray<TExceptionRule>;
begin
  Result := nil;
  var RulesFile := ExceptionRulesFile(AFolder);
  if not FileExists(RulesFile) then
    Exit;
  var Doc := ParseJsonObject(ReadSourceText(RulesFile));
  if Doc = nil then
    Exit;
  try
    if not Doc.Contains('ignoreExceptions') then
      Exit;
    var Rules := Doc.A['ignoreExceptions'];
    for var Index := 0 to Rules.Count - 1 do
    begin
      var Rule: TExceptionRule;
      Rule.ClassName := Rules.O[Index].S['class'];
      Rule.Message := Rules.O[Index].S['message'];
      if (Rule.ClassName <> '') or (Rule.Message <> '') then
        Result := Result + [Rule];
    end;
  finally
    Doc.Free;
  end;
end;

procedure AddExceptionRule(const AFolder: string; const ARule: TExceptionRule);
begin
  for var Rule in ProjectExceptionRules(AFolder) do
    if SameText(Rule.ClassName, ARule.ClassName) and (Rule.Message = ARule.Message) then
      Exit;

  var RulesFile := ExceptionRulesFile(AFolder);
  var Doc := ReadJsonFile(RulesFile);
  try
    var Added := Doc.A['ignoreExceptions'].AddObject;
    if ARule.ClassName <> '' then
      Added.S['class'] := ARule.ClassName;
    if ARule.Message <> '' then
      Added.S['message'] := ARule.Message;
    WriteJsonFile(RulesFile, Doc);
  finally
    Doc.Free;
  end;
end;

procedure TIdeShell.EditorLineColors(const ASender: TObject; const ALine: Integer; var AUseColors: Boolean; var AForeground: System.UITypes.TColor;
  var ABackground: System.UITypes.TColor);
begin
  { the editor's file }
  var FileName := '';
  for var Index := 0 to Tabs.PageCount - 1 do
    if (Tabs.Pages[Index].ControlCount > 0) and (Tabs.Pages[Index].Controls[0] = ASender) then
      FileName := Tabs.Pages[Index].Hint;
  if FileName = '' then
    Exit;
  { a diff: added lines green, removed red, hunk heads blue }
  if SameText(ExtractFileExt(FileName), '.diff') and (ASender is TCodeEditor) and (ALine < TCodeEditor(ASender).Lines.Count) then
  begin
    var Text := TCodeEditor(ASender).Lines[ALine];
    if Text.StartsWith('+') and not Text.StartsWith('+++') then
    begin
      AUseColors := True;
      AForeground := System.UITypes.TColor($1E5E1E);
      ABackground := System.UITypes.TColor($E6F6E6);
    end
    else if Text.StartsWith('-') and not Text.StartsWith('---') then
    begin
      AUseColors := True;
      AForeground := System.UITypes.TColor($1E1E8C);
      ABackground := System.UITypes.TColor($E6E6FA);
    end
    else if Text.StartsWith('@@') then
    begin
      AUseColors := True;
      AForeground := System.UITypes.TColor($A05000);
      ABackground := System.UITypes.TColor($FFFFFF);
    end;
    Exit;
  end;
  { the line it stopped on: blue; a breakpoint's: red (Delphi's) }
  if Debugging.DebugPaused and (ALine + 1 = Debugging.ExecutionLine) and SameText(FileName, Debugging.ExecutionFile) then
  begin
    AUseColors := True;
    AForeground := System.UITypes.TColor($FFFFFF);
    ABackground := System.UITypes.TColor($B0582A);
  end
  else if Debugging.HasBreakpoint(FileName, ALine + 1) then
  begin
    AUseColors := True;
    AForeground := System.UITypes.TColor($FFFFFF);
    { switched off: grey }
    if Debugging.BreakpointEnabled(LowerCase(FileName) + '|' + IntToStr(ALine + 1)) then
      ABackground := System.UITypes.TColor($3030C8)
    else
      ABackground := System.UITypes.TColor($909090);
  end
  { the last coverage run: the lines that ran green, the ones that did not red }
  else if Testing.CoverageLines.Count > 0 then
  begin
    var Key := LowerCase(FileName) + '|' + IntToStr(ALine + 1);
    if Testing.CoverageLines.IndexOf(Key + ':h') >= 0 then
    begin
      AUseColors := True;
      ABackground := System.UITypes.TColor($DCF2DC);
    end
    else if Testing.CoverageLines.IndexOf(Key + ':m') >= 0 then
    begin
      AUseColors := True;
      ABackground := System.UITypes.TColor($DCDCF8);
    end;
  end;
end;

{ the debugger's visualizers: a value as its type reads best - a TDateTime, TDate or TTime as a date and time (Windows'
  formats, the number after it), a TColor by its name or as $00BBGGRR; others as they are }
function VisualizedValue(const AType, AValue: string): string;
const
  ColorNames: array[0..21] of record Value: Int64; Name: string; end = (
    (Value: $000000; Name: 'clBlack'), (Value: $000080; Name: 'clMaroon'), (Value: $008000; Name: 'clGreen'),
    (Value: $008080; Name: 'clOlive'), (Value: $800000; Name: 'clNavy'), (Value: $800080; Name: 'clPurple'),
    (Value: $808000; Name: 'clTeal'), (Value: $808080; Name: 'clGray'), (Value: $C0C0C0; Name: 'clSilver'),
    (Value: $0000FF; Name: 'clRed'), (Value: $00FF00; Name: 'clLime'), (Value: $00FFFF; Name: 'clYellow'),
    (Value: $FF0000; Name: 'clBlue'), (Value: $FF00FF; Name: 'clFuchsia'), (Value: $FFFF00; Name: 'clAqua'),
    (Value: $FFFFFF; Name: 'clWhite'), (Value: $1FFFFFFF; Name: 'clNone'), (Value: $20000000; Name: 'clDefault'),
    (Value: $FF00000F; Name: 'clBtnFace'), (Value: $FF000005; Name: 'clWindow'), (Value: $FF000008; Name: 'clWindowText'),
    (Value: $FF00000D; Name: 'clHighlight'));
begin
  { a plugin's visualizer for the type first (Ide.ToolsApi's IVisualizerServices) }
  var PluginShown := '';
  if PluginVisualizedValue(Trim(AType), AValue, PluginShown) then
    Exit(PluginShown);

  Result := AValue;
  var Kind := LowerCase(Trim(AType));
  if (Kind = 'tdatetime') or (Kind = 'tdate') or (Kind = 'ttime') then
  begin
    var Invariant := TFormatSettings.Invariant;
    var Number: Double;
    if not TryStrToFloat(Trim(AValue), Number, Invariant) then
      Exit;
    var Shown := if Kind = 'tdate' then DateToStr(Number) else if Kind = 'ttime' then TimeToStr(Number) else DateTimeToStr(Number);
    Result := Shown + ' (' + AValue + ')';
  end
  else if Kind = 'tcolor' then
  begin
    var Number: Int64;
    if not TryStrToInt64(Trim(AValue), Number) then
      Exit;
    { a negative Integer: the system colours' $FF0000xx }
    if Number < 0 then
      Number := Number and $FFFFFFFF;
    for var Named in ColorNames do
      if Named.Value = Number then
        Exit(Named.Name);
    Result := '$' + IntToHex(Number, 8);
  end;
end;

{ a value shown as a string list (lumidbg's visualizer: TStringList(Count: ...)) }
function IsStringListValue(const AText: string): Boolean;
begin
  Result := AText.Contains('StringList(Count: ') or AText.Contains('Strings(Count: ');
end;

{ a string list's strings from lumidbg's members (its [0], [1], ... first, quoted): their text }
function VisualizedStrings(const AMembersJson: string): TArray<string>;
begin
  Result := nil;
  var Doc := ParseJsonObject(AMembersJson);
  if Doc = nil then
    Exit;
  try
    var Items := Doc.A['items'];
    for var Index := 0 to Items.Count - 1 do
    begin
      var Item := Items.O[Index];
      if not Item.S['name'].StartsWith('[') or not SameText(Item.S['type'], 'string') then
        Break;
      var Value := Item.S['value'];
      if (Length(Value) >= 2) and Value.StartsWith('''') and Value.EndsWith('''') then
        Value := Copy(Value, 2, Length(Value) - 2).Replace('''''', '''');
      Result := Result + [Value];
    end;
  finally
    Doc.Free;
  end;
end;

procedure TIdeShell.KeepOpened(ANodes: TTreeNodes; AOpened: TStringList);
begin
  for var Index := 0 to ANodes.Count - 1 do
    if ANodes[Index].Expanded and (ANodes[Index].Hint <> '') then
    begin
      AOpened.Add(ANodes[Index].Hint);
      KeepOpened(ANodes[Index].Children, AOpened);
    end;
end;

procedure TIdeShell.OpenAgain(ANodes: TTreeNodes; AOpened: TStringList);
begin
  if AOpened.Count = 0 then
    Exit;
  for var Index := 0 to ANodes.Count - 1 do
  begin
    var Node := ANodes[Index];
    if (Node.Hint <> '') and (AOpened.IndexOf(Node.Hint) >= 0) and (Node.Children.Count > 0) then
    begin
      Debugging.LoadDebugMembers(Node, False);
      Node.Expanded := True;
      OpenAgain(Node.Children, AOpened);
    end;
  end;
end;

{ F4: on to the caret's line (not running: started, then there) }
procedure TIdeShell.RunToCursor;
begin
  var Editor := ActiveEditor;
  if (Editor = nil) or (Tabs.ActivePage = nil) then
    Exit;
  var FileName := ExtractFileName(Tabs.ActivePage.Hint);
  var Line := Editor.TextPosition.Line + 1;
  var Command := '{"cmd":"runto","file":' + JsonQuote(FileName) + ',"line":' + IntToStr(Line) + '}';
  if not Debugging.DebugRunning then
    Debugging.DebugRun(Command)
  else
    Debugging.LetGo(Command);
end;

{ the selection, else the name (with its .fields) at the caret }
function TIdeShell.ExpressionAtCaret: string;
begin
  Result := '';
  var Editor := ActiveEditor;
  if Editor = nil then
    Exit;
  if Editor.SelectionAvailable then
    Result := Editor.SelectedText
  else
    Result := Editor.WordAtTextPosition(Editor.TextPosition, False, ['.']);
end;

function TIdeShell.FindSourceFile(const AName, AFromFile: string): string;
begin
  Result := '';
  if AName = '' then
    Exit;
  var Beside := ExtractFilePath(AFromFile);
  if (Beside <> '') and FileExists(TPath.Combine(Beside, AName)) then
    Exit(ExpandFileName(TPath.Combine(Beside, AName)));
  var Folders: TArray<string> := [];
  if FFolder <> '' then
    Folders := Folders + [FFolder];
  { the platform's sources: beside lumi's bin (a test run's IDE is elsewhere) }
  var Lumi := LumiExePath;
  var Sources := ExpandFileName(ExtractFilePath(Lumi) + '..\source');
  if DirectoryExists(Sources) then
    Folders := Folders + [Sources];
  for var Folder in Folders do
    for var FileName in TDirectory.GetFiles(Folder, ExtractFileName(AName), TSearchOption.soAllDirectories) do
      Exit(FileName);
end;

function TIdeShell.OpenFileAtCursor: string;
begin
  Result := '';
  var Editor := ActiveEditor;
  if (Editor = nil) or (Tabs.ActivePage = nil) then
    Exit;
  var Caret := Editor.TextPosition;
  var LineText := if Caret.Line < Editor.Lines.Count then Editor.Lines[Caret.Line] else '';
  var Name := '';
  { an include directive's file }
  var Include := TRegEx.Match(LineText, '\{\$(I|INCLUDE)\s+([^}]+)\}', [roIgnoreCase]);
  if Include.Success then
    Name := Trim(Include.Groups[2].Value).DeQuotedString('''');
  { else the (dotted) name at the caret: a unit }
  if Name = '' then
  begin
    var WordStart := Min(Caret.Char, Length(LineText) + 1);
    while (WordStart > 1) and CharInSet(LineText[WordStart - 1], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) do
      Dec(WordStart);
    var WordStop := WordStart;
    while (WordStop <= Length(LineText)) and CharInSet(LineText[WordStop], ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) do
      Inc(WordStop);
    Name := Copy(LineText, WordStart, WordStop - WordStart).Trim(['.']);
    if Name <> '' then
      Name := Name + '.pas';
  end;
  if Name = '' then
    Exit;
  Result := FindSourceFile(Name, Tabs.ActivePage.Hint);
  if Result = '' then
    Log(Format(SRes(@SFileAtCursorNotFound), [Name]))
  else
    OpenFile(Result);
end;

procedure TIdeShell.EditorMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  if (Button <> mbLeft) or (Shift * [ssShift, ssCtrl, ssAlt] <> [ssCtrl]) or (Sender <> ActiveEditor) then
    Exit;

  var Editor := TCodeEditor(Sender);
  var Position := Editor.PixelsToTextPosition(X, Y);
  { open after the editor has finished handling the mouse release }
  Queue(
    procedure
    begin
      if Editor <> ActiveEditor then
        Exit;
      if not CodeInsight.OpenDeclarationAt(Editor, Position) then
        OpenFileAtCursor;
    end);
end;

procedure TIdeShell.ToggleCaseCommand;
begin
  var Editor := ActiveEditor;
  if Editor = nil then
    Exit;
  if not Editor.SelectionAvailable then
    Editor.WordAtTextPosition(Editor.TextPosition, True);
  { the editor's own swap (its AlternatingCase: each letter upper for lower and back), one undo step }
  if Editor.SelectionAvailable then
    Editor.ExecuteCommand(TKeyCommands.AlternatingCase, #0, nil);
end;

function TDesignEventEditor.GetValueText: string;
begin
  Result := '';
  var OwnerPath: string;
  var Component := EventOwner(Item.Instance, OwnerPath);
  if Component = nil then
    Exit;
  var Design := DesignShell.FormDesigner.DesignOf(Component);
  if Assigned(Design) then
    Result := Design.Designed.Events.Values[(OwnerPath + '.') + Item.Name];
end;

function TDesignEventEditor.SetValueText(const AText: string): Boolean;
begin
  Result := False;
  var Shell := DesignShell;
  var OwnerPath: string;
  var Component := EventOwner(Item.Instance, OwnerPath);
  if Component = nil then
    Exit;
  var Design := Shell.FormDesigner.DesignOf(Component);
  if Design = nil then
    Exit;
  var Key := (OwnerPath + '.') + Item.Name;
  if Trim(AText) = '' then
  begin
    { cleared: the form file forgets it, the code stays (Delphi removes only empty bodies) }
    var Index := Design.Designed.Events.IndexOfName(Key);
    if Index >= 0 then
      Design.Designed.Events.Delete(Index);
    Design.Modified := True;
    Exit(True);
  end;
  if not IsValidIdent(Trim(AText)) then
    Exit;
  if not Shell.RenameEventHandler(Design, Key, Trim(AText)) then
    Shell.CreateEventHandler(Design, TPersistent(Item.Instance), Item.Name, Trim(AText));
  Result := True;
end;

function TImageEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TImageEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbLoadPicture);
end;

procedure TImageEditor.ExecuteVerb(AIndex: Integer);
begin
  var Dialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
  try
    if not Dialog.Execute(0) then
      Exit;
    Vcl.Base.StdCtrls.TImage(Component).Picture.LoadFromFile(Dialog.FileName);
    Designer.Modified;
  finally
    Dialog.Free;
  end;
end;

type
  { a component's design window (the menu designer, the action list editor) as Delphi's: not modal - the code
    editor and the form stay usable beside it; one for each component (opened again: brought to the front), every
    change a change of the design (an undo step), closed with the component }
  TDesignWindowLink = class(TComponent)
  private
    FTarget: TComponent;
    { which of the component's windows (a list view has two: its columns', its items'); nil: its only one }
    FKey: TObject;
    FWindow: TInspectorCollectionDialog;
    FDesigner: TFormDesigner;
    FInspectedItem: TObject;
    procedure InspectItem(AItem: TObject);
    procedure ReleaseInspector(ARemoved: TComponent = nil);
    procedure WindowActivate(ASender: TObject);
    procedure WindowChange(ASender: TObject);
    procedure WindowClose(ASender: TObject; var AAction: TCloseAction);
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  end;

var
  DesignWindowLinks: TList;
  InspectorDesignWindow: TDesignWindowLink;

procedure TDesignWindowLink.WindowChange(ASender: TObject);
begin
  if Assigned(FDesigner) and Assigned(FTarget) then
    FDesigner.Modified;
end;

procedure TDesignWindowLink.WindowClose(ASender: TObject; var AAction: TCloseAction);
begin
  ReleaseInspector;
  AAction := caFree;
end;

procedure TDesignWindowLink.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if AOperation <> opRemove then
    Exit;
  if AComponent = FTarget then
  begin
    { the component deleted (or its design closed): its window goes too }
    ReleaseInspector(AComponent);
    FTarget := nil;
    FDesigner := nil;
    if Assigned(FWindow) then
      FWindow.Release;
  end
  else if AComponent = FWindow then
  begin
    ReleaseInspector;
    FWindow := nil;
    DesignWindowLinks.Remove(Self);
  end;
end;

procedure TDesignWindowLink.InspectItem(AItem: TObject);
begin
  if not Assigned(FTarget) or not Assigned(DesignShell) or (csDestroying in DesignShell.ComponentState) then
    Exit;
  var Target: TObject := if Assigned(AItem) then AItem else FTarget;
  if DesignShell.Inspector.Component <> Target then
    TInspectorAccess(DesignShell.Inspector).CommitEdit;
  InspectorDesignWindow := Self;
  FInspectedItem := Target;
  DesignShell.InspectedCount := 1;
  DesignShell.Inspector.Component := Target;
end;

procedure TDesignWindowLink.ReleaseInspector(ARemoved: TComponent);
begin
  if InspectorDesignWindow <> Self then
    Exit;
  InspectorDesignWindow := nil;
  if not Assigned(DesignShell) or (csDestroying in DesignShell.ComponentState) or
    (DesignShell.Inspector.Component <> FInspectedItem) then
    Exit;
  var Design := DesignShell.FormDesigner.ActiveDesign;
  if not Assigned(Design) then
    DesignShell.Inspector.Component := nil
  else if Assigned(ARemoved) and (Design.Designer.ComponentOf(Design.Designer.Selected) = ARemoved) then
    DesignShell.Inspector.Component := Design.Surface
  else
    DesignShell.FormDesigner.DesignSelected(Design.Designer);
end;

procedure TDesignWindowLink.WindowActivate(ASender: TObject);
begin
  InspectItem(FWindow.InspectedItem);
end;

procedure TIdeShell.InspectorValueChanged(ASender: TObject);
begin
  if Assigned(InspectorDesignWindow) and
    (InspectorDesignWindow.FInspectedItem = Inspector.Component) and Assigned(InspectorDesignWindow.FWindow) then
    InspectorDesignWindow.FWindow.RefreshEditedItem
  else
    FormDesigner.InspectorValueChanged(ASender);
end;

function DesignWindowOf(AComponent: TComponent): TComponent;
begin
  Result := nil;
  if DesignWindowLinks <> nil then
    for var Index := 0 to DesignWindowLinks.Count - 1 do
      if TDesignWindowLink(DesignWindowLinks[Index]).FTarget = AComponent then
        Result := TDesignWindowLink(DesignWindowLinks[Index]).FWindow;
end;

procedure ShowDesignWindow(ATarget: TComponent; ADesigner: TFormDesigner;
  const ACreate: TFunc<TInspectorCollectionDialog>; AKey: TObject = nil);
begin
  if DesignWindowLinks = nil then
    DesignWindowLinks := TList.Create;
  for var Index := 0 to DesignWindowLinks.Count - 1 do
  begin
    var Open := TDesignWindowLink(DesignWindowLinks[Index]);
    if (Open.FTarget = ATarget) and (Open.FKey = AKey) and Assigned(Open.FWindow) then
    begin
      Open.FWindow.Show;
      Open.FWindow.BringToFront;
      Open.WindowActivate(Open.FWindow);
      Exit;
    end;
  end;
  { the link lives with the IDE's window (a few bytes for each window opened) }
  var Link := TDesignWindowLink.Create(DesignShell);
  Link.FTarget := ATarget;
  Link.FKey := AKey;
  Link.FDesigner := ADesigner;
  Link.FWindow := ACreate();
  ATarget.FreeNotification(Link);
  Link.FWindow.FreeNotification(Link);
  Link.FWindow.OnInspectItem := procedure(AItem: TObject) begin Link.InspectItem(AItem); end;
  Link.FWindow.OnActivate := Link.WindowActivate;
  Link.FWindow.OnChange := Link.WindowChange;
  Link.FWindow.OnClose := Link.WindowClose;
  DesignWindowLinks.Add(Link);

  { TDialog positions itself in ShowModal. The design editors use Show. }
  Link.FWindow.HostForm := DesignShell;
  Link.FWindow.Position := poDesigned;
  Link.FWindow.AlignToHostDpi;
  Link.FWindow.CenterOnHostForm;
  DesignShell.ShowDockPanel('inspector');
  Link.FWindow.Show;
  Link.WindowActivate(Link.FWindow);
  if Assigned(DesignShell) then
  begin
    var WindowRect: TRect;
    var Monitor := Winapi.Windows.MonitorFromWindow(DesignShell.Handle, MONITOR_DEFAULTTONEAREST);
    var Info: MONITORINFO;
    Info.cbSize := SizeOf(Info);
    if Winapi.Windows.GetWindowRect(Link.FWindow.Handle, @WindowRect) and
      Winapi.Windows.GetMonitorInfo(Monitor, @Info) then
    begin
      var Work := Info.rcWork;
      var X := EnsureRange(WindowRect.Left, Work.Left, Max(Work.Left, Work.Right - WindowRect.Width));
      var Y := EnsureRange(WindowRect.Top, Work.Top, Max(Work.Top, Work.Bottom - WindowRect.Height));
      if (X <> WindowRect.Left) or (Y <> WindowRect.Top) then
        Winapi.Windows.SetWindowPos(Link.FWindow.Handle, 0, X, Y, 0, 0,
          SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
    end;
  end;
end;

procedure OpenMenuBarEditor(ABar: TMenuBar; ADesigner: TFormDesigner); forward;

type
  { the collection window over a design: the items' handlers stay with them when one is deleted or moved }
  TDesignCollectionDialog = class(TInspectorCollectionDialog)
  private
    FDesigner: TFormDesigner;
    FItems: TCollection;
  protected
    procedure DeleteItem(AIndex: Integer); override;
    procedure MoveItem(AIndex, ANewIndex: Integer); override;
  public
    constructor CreateForDesign(ADesigner: TFormDesigner; ACollection: TCollection);
  end;

constructor TDesignCollectionDialog.CreateForDesign(ADesigner: TFormDesigner; ACollection: TCollection);
begin
  FDesigner := ADesigner;
  FItems := ACollection;
  inherited CreateFor(ACollection, False);
end;

procedure TDesignCollectionDialog.DeleteItem(AIndex: Integer);
begin
  FDesigner.ChangeCollection(FItems, procedure
    begin
      FItems.Items[AIndex].Free;
    end);
end;

procedure TDesignCollectionDialog.MoveItem(AIndex, ANewIndex: Integer);
begin
  FDesigner.ChangeCollection(FItems, procedure
    begin
      FItems.Items[AIndex].Index := ANewIndex;
    end);
end;

procedure OpenCollectionDesignWindow(AComponent: TComponent; ADesigner: TFormDesigner; ACollection: TCollection);
begin
  ShowDesignWindow(AComponent, ADesigner,
    function: TInspectorCollectionDialog
    begin
      { a tree's nodes have an editor of their own (and no events) }
      if ACollection is TTreeNodes then
        Result := TInspectorCollectionDialog.NewFor(ACollection, False)
      else
        Result := TDesignCollectionDialog.CreateForDesign(ADesigner, ACollection);
    end, ACollection);
end;

function TDesignCollectionEditor.Edit: Boolean;
begin
  Result := False;
  var OwnerPath: string;
  var Owner := EventOwner(Item.Instance, OwnerPath);
  var Design := DesignShell.FormDesigner.DesignOf(Owner);
  var Collection := CurrentCollection;
  if Assigned(Design) and Assigned(Collection) and AllowDialogChange then
    OpenCollectionDesignWindow(Owner, Design.Designer, Collection);
end;

procedure EditDesignProperty(ADesigner: TFormDesigner; AComponent: TComponent; const APropertyName: string);
begin
  if (AComponent is TMenuBar) and SameText(APropertyName, 'Items') then
  begin
    OpenMenuBarEditor(TMenuBar(AComponent), ADesigner);
    Exit;
  end;

  var Info := GetPropInfo(AComponent, APropertyName);
  if (Info = nil) or (Info^.PropType^.Kind <> tkClass) then
    Exit;
  { a design package's own window for this property (TQuery's SQL: its four statements) }
  var Changed := False;
  if ShowPropertyDialog(AComponent, APropertyName, Changed) then
  begin
    if Changed then
      ADesigner.Modified;
    Exit;
  end;
  var Value := GetObjectProp(AComponent, Info);
  if Value is TCollection then
    OpenCollectionDesignWindow(AComponent, ADesigner, TCollection(Value))
  else if (Value is TStrings) and TInspectorStringsDialog.Execute(TStrings(Value)) then
    ADesigner.Modified;
end;

type
  TMenuBarEventBinding = record
    Item: TMenuItem;
    Key, EventName, Handler: string;
  end;

  TMenuBarEditorDialog = class(TInspectorCollectionDialog)
  private
    FMenu: TMenuBar;
    FEvents: TStringList;
    FEntries: TArray<TMenuItem>;
    FIndents: TArray<Integer>;
    FAddChild, FAddSeparator: TToolItem;
    procedure ExchangeTemplate(ASave: Boolean);
    procedure ReadItems(AItems: TMenuItems; ADepth: Integer);
    procedure RefreshItems;
    function EntryIndex(AItem: TMenuItem): Integer;
    function SelectedEntry: TMenuItem;
    function AppendEntry(AItems: TMenuItems; const ACaption: string): Integer;
    procedure AddChildClick(ASender: TObject);
    procedure AddSeparatorClick(ASender: TObject);
    function EventBindings: TArray<TMenuBarEventBinding>;
    procedure RestoreBindings(const ABindings: TArray<TMenuBarEventBinding>);
  protected
    procedure AddMoreTools; override;
    procedure CreateColumns; override;
    procedure CreateTools; override;
    procedure FillRow(AIndex: Integer; ARow: TListItem); override;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;
    procedure RebuildList(ASelectIndex: Integer); override;
    procedure UpdateButtons; override;
    function ItemCount: Integer; override;
    function ItemAt(AIndex: Integer): TPersistent; override;
    function ItemText(AIndex: Integer): string; override;
    function AddItem: Integer; override;
    procedure DeleteItem(AIndex: Integer); override;
    procedure DoMove(ADelta: Integer); override;
  public
    constructor CreateForMenu(AMenu: TMenuBar; AEvents: TStringList);
  end;

function MenuTemplateToJson(AItems: TMenuItems): string;

  procedure WriteItems(Items: TMenuItems; Rows: TJsonArray);
  begin
    for var Index := 0 to Items.Count - 1 do
    begin
      var Item := Items[Index];
      var Row := Rows.AddObject;
      Row.S['caption'] := Item.Caption;
      Row.S['subCaption'] := Item.SubCaption;
      Row.S['name'] := Item.Name;
      Row.S['shortcut'] := Item.Shortcut;
      Row.S['hint'] := Item.Hint;
      Row.S['icon'] := Item.IconName;
      Row.S['langKey'] := Item.LangKey;
      Row.S['commandName'] := Item.CommandName;
      Row.I['groupIndex'] := Item.GroupIndex;
      Row.I['controlHeight'] := Item.ControlHeight;
      Row.I['color'] := Integer(Item.Color);
      Row.L['tag'] := Item.Tag;
      Row.B['checked'] := Item.Checked;
      Row.B['enabled'] := Item.Enabled;
      Row.B['visible'] := Item.Visible;
      Row.B['default'] := Item.Default;
      Row.B['rightAligned'] := Item.RightAligned;
      Row.B['closeOnClick'] := Item.CloseOnClick;
      if Item.Items.Count > 0 then
        WriteItems(Item.Items, Row.A['items']);
    end;
  end;

begin
  var Doc := TJsonObject.Create;
  try
    Doc.S['format'] := 'lumi-menu';
    Doc.I['version'] := 1;
    WriteItems(AItems, Doc.A['items']);
    Result := Doc.ToJSON(False);
  finally
    Doc.Free;
  end;
end;

procedure AppendMenuTemplate(AItems: TMenuItems; const AJson: string);

  procedure ReadItems(Items: TMenuItems; Rows: TJsonArray; Depth: Integer);
  begin
    if Depth > 64 then
      raise EConvertError.Create(SRes(@SMenuBarTemplateInvalid));
    for var Index := 0 to Rows.Count - 1 do
    begin
      if Rows.Types[Index] <> jdtObject then
        raise EConvertError.Create(SRes(@SMenuBarTemplateInvalid));
      var Row := Rows.O[Index];
      if Row.Types['caption'] <> jdtString then
        raise EConvertError.Create(SRes(@SMenuBarTemplateInvalid));
      var Item := Items.Add;
      Item.Caption := Row.S['caption'];
      Item.SubCaption := Row.S['subCaption'];
      Item.Name := Row.S['name'];
      Item.Shortcut := Row.S['shortcut'];
      Item.Hint := Row.S['hint'];
      Item.IconName := Row.S['icon'];
      Item.LangKey := Row.S['langKey'];
      Item.CommandName := Row.S['commandName'];
      Item.GroupIndex := Row.I['groupIndex'];
      Item.ControlHeight := Row.I['controlHeight'];
      if Row.Contains('color') then
        Item.Color := TColor(Row.I['color']);
      Item.Tag := Row.L['tag'];
      Item.Checked := Row.B['checked'];
      Item.Enabled := not Row.Contains('enabled') or Row.B['enabled'];
      Item.Visible := not Row.Contains('visible') or Row.B['visible'];
      Item.Default := Row.B['default'];
      Item.RightAligned := Row.B['rightAligned'];
      Item.CloseOnClick := not Row.Contains('closeOnClick') or Row.B['closeOnClick'];
      if Row.Contains('items') then
      begin
        if Row.Types['items'] <> jdtArray then
          raise EConvertError.Create(SRes(@SMenuBarTemplateInvalid));
        ReadItems(Item.Items, Row.A['items'], Depth + 1);
      end;
    end;
  end;

begin
  var Data := TJsonObject.Parse(AJson);
  try
    if not (Data is TJsonObject) then
      raise EConvertError.Create(SRes(@SMenuBarTemplateInvalid));
    var Doc := TJsonObject(Data);
    if (Doc.S['format'] <> 'lumi-menu') or (Doc.I['version'] <> 1) or (Doc.Types['items'] <> jdtArray) then
      raise EConvertError.Create(SRes(@SMenuBarTemplateInvalid));
    var Template := TMenuBar.Create(nil);
    try
      ReadItems(Template.Items, Doc.A['items'], 1);
      var First := AItems.Count;
      AItems.BeginUpdate;
      try
        try
          for var Index := 0 to Template.Items.Count - 1 do
            AItems.Add.Assign(Template.Items[Index]);
        except
          while AItems.Count > First do
            AItems[AItems.Count - 1].Free;
          raise;
        end;
      finally
        AItems.EndUpdate;
      end;
    finally
      Template.Free;
    end;
  finally
    Data.Free;
  end;
end;

procedure TMenuBarEditorDialog.ExchangeTemplate(ASave: Boolean);
begin
  if FMenu = nil then
    Exit;
  var Dialog: Vcl.Base.Dialogs.TFileDialog;
  if ASave then
    Dialog := Vcl.Base.Dialogs.TFileSaveDialog.Create(nil)
  else
    Dialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
  try
    Dialog.Filter := SRes(@SMenuBarTemplateFilter);
    Dialog.DefaultExt := 'json';
    if Assigned(DesignShell) and DirectoryExists(DesignShell.TemplatesFolder) then
      Dialog.InitialDir := DesignShell.TemplatesFolder;
    if ASave then
      Dialog.FileName := FMenu.Name + '.json';
    if not Dialog.Execute(Handle) then
      Exit;
    try
      if ASave then
        TFile.WriteAllText(Dialog.FileName, MenuTemplateToJson(FMenu.Items), TEncoding.UTF8)
      else
      begin
        var First := FMenu.Items.Count;
        AppendMenuTemplate(FMenu.Items, TFile.ReadAllText(Dialog.FileName, TEncoding.UTF8));
        if First < FMenu.Items.Count then
        begin
          RefreshItems;
          RebuildList(EntryIndex(FMenu.Items[First]));
          Changed;
        end;
      end;
    except
      on E: Exception do
        Vcl.Base.Dialogs.ShowMessageBox(E.Message, mkError);
    end;
  finally
    Dialog.Free;
  end;
end;

constructor TMenuBarEditorDialog.CreateForMenu(AMenu: TMenuBar; AEvents: TStringList);
begin
  FMenu := AMenu;
  FEvents := AEvents;
  inherited CreateFor(AMenu.Items, False);
  AMenu.FreeNotification(Self);
  Caption := PlainCaption(SRes(@SVerbMenuDesigner)).TrimRight(['.']) + ' - ' + AMenu.Name;
  SetTitle(Caption);
end;

procedure TMenuBarEditorDialog.AddMoreTools;
begin
  FAddChild := FTools.AddButton('tab-next', procedure begin AddChildClick(nil); end);
  FAddChild.Hint := SRes(@SMenuBarAddChild);
  FAddSeparator := FTools.AddButton('line', procedure begin AddSeparatorClick(nil); end);
  FAddSeparator.Hint := SRes(@SMenuBarAddSeparator);
end;

procedure TMenuBarEditorDialog.CreateTools;
begin
  inherited;
  FTools.AddSeparator;
  FTools.AddButton('folder-open', procedure begin ExchangeTemplate(False); end).Hint := SRes(@SMenuBarTemplateOpen);
  FTools.AddButton('file-save', procedure begin ExchangeTemplate(True); end).Hint := SRes(@SMenuBarTemplateSave);
end;

procedure TMenuBarEditorDialog.CreateColumns;
begin
  { the menu's tree, indented: one column }
  FList.Columns.Add(SRes(@SInspectorCollectionItem), 200);
end;

procedure TMenuBarEditorDialog.FillRow(AIndex: Integer; ARow: TListItem);
begin
  ARow.Caption := ItemText(AIndex);
end;

procedure TMenuBarEditorDialog.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = FMenu) then
  begin
    FMenu := nil;
    FEvents := nil;
    FEntries := nil;
    FIndents := nil;
  end;
end;

procedure TMenuBarEditorDialog.ReadItems(AItems: TMenuItems; ADepth: Integer);
begin
  for var Item in AItems do
  begin
    FEntries := FEntries + [Item];
    FIndents := FIndents + [ADepth];
    ReadItems(Item.Items, ADepth + 1);
  end;
end;

procedure TMenuBarEditorDialog.RefreshItems;
begin
  FEntries := nil;
  FIndents := nil;
  if Assigned(FMenu) then
    ReadItems(FMenu.Items, 0);
end;

function TMenuBarEditorDialog.EntryIndex(AItem: TMenuItem): Integer;
begin
  for var Index := 0 to High(FEntries) do
    if FEntries[Index] = AItem then
      Exit(Index);
  Result := -1;
end;

function TMenuBarEditorDialog.SelectedEntry: TMenuItem;
begin
  var Index := FList.SelectedIndex;
  Result := if (Index >= 0) and (Index < Length(FEntries)) then FEntries[Index] else nil;
end;

procedure TMenuBarEditorDialog.RebuildList(ASelectIndex: Integer);
begin
  RefreshItems;
  inherited RebuildList(ASelectIndex);
end;

procedure TMenuBarEditorDialog.UpdateButtons;
begin
  inherited;
  var Item := SelectedEntry;
  FToolUp.Enabled := Assigned(Item) and (Item.Index > 0);
  FToolDown.Enabled := Assigned(Item) and (Item.Index < Item.Collection.Count - 1);
  if Assigned(FAddChild) then
    FAddChild.Enabled := Assigned(Item) and not Item.IsSeparator;
  if Assigned(FAddSeparator) then
    FAddSeparator.Enabled := Assigned(Item) and (Item.Collection <> FMenu.Items);
  FTools.Invalidate;
end;

function TMenuBarEditorDialog.ItemCount: Integer;
begin
  Result := Length(FEntries);
end;

function TMenuBarEditorDialog.ItemAt(AIndex: Integer): TPersistent;
begin
  Result := FEntries[AIndex];
end;

function TMenuBarEditorDialog.ItemText(AIndex: Integer): string;
begin
  var Item := FEntries[AIndex];
  var Text := if Item.IsSeparator then '────' else PlainCaption(Item.DisplayName);
  if Item.Shortcut <> '' then
    Text := Text + '   ' + Item.Shortcut;
  Result := StringOfChar(#$2002, 2 * FIndents[AIndex]) + Text;
end;

function TMenuBarEditorDialog.AppendEntry(AItems: TMenuItems; const ACaption: string): Integer;
begin
  var Item := AItems.Add;
  Item.Caption := ACaption;
  RefreshItems;
  Result := EntryIndex(Item);
end;

function TMenuBarEditorDialog.AddItem: Integer;
begin
  if FMenu = nil then
    Exit(-1);
  var Item := SelectedEntry;
  var Items := if Assigned(Item) then TMenuItems(Item.Collection) else FMenu.Items;
  Result := AppendEntry(Items, SRes(@SMenuBarNewItem));
end;

procedure TMenuBarEditorDialog.AddChildClick(ASender: TObject);
begin
  var Item := SelectedEntry;
  if (Item = nil) or Item.IsSeparator then
    Exit;
  var Index := AppendEntry(Item.Items, SRes(@SMenuBarNewItem));
  Changed;
  RebuildList(Index);
end;

procedure TMenuBarEditorDialog.AddSeparatorClick(ASender: TObject);
begin
  var Item := SelectedEntry;
  if (Item = nil) or (Item.Collection = FMenu.Items) then
    Exit;
  var Index := AppendEntry(TMenuItems(Item.Collection), '-');
  Changed;
  RebuildList(Index);
end;

function TMenuBarEditorDialog.EventBindings: TArray<TMenuBarEventBinding>;
begin
  Result := nil;
  if FEvents = nil then
    Exit;
  for var Item in FEntries do
  begin
    var Path := DesignEventPath(Item);
    for var Index := 0 to FEvents.Count - 1 do
    begin
      var Key := FEvents.Names[Index];
      var Dot := LastDelimiter('.', Key);
      if (Dot > 0) and SameText(Copy(Key, 1, Dot - 1), Path) then
      begin
        var Binding: TMenuBarEventBinding;
        Binding.Item := Item;
        Binding.Key := Key;
        Binding.EventName := Copy(Key, Dot + 1, MaxInt);
        Binding.Handler := FEvents.ValueFromIndex[Index];
        Result := Result + [Binding];
      end;
    end;
  end;
end;

procedure TMenuBarEditorDialog.RestoreBindings(const ABindings: TArray<TMenuBarEventBinding>);
begin
  { The design stores event handlers by menu-item index. Rebuild paths after moving or deleting an item. }
  for var Binding in ABindings do
  begin
    var Index := FEvents.IndexOfName(Binding.Key);
    if Index >= 0 then
      FEvents.Delete(Index);
  end;
  for var Binding in ABindings do
    if EntryIndex(Binding.Item) >= 0 then
      FEvents.Values[DesignEventPath(Binding.Item) + '.' + Binding.EventName] := Binding.Handler;
end;

procedure TMenuBarEditorDialog.DeleteItem(AIndex: Integer);
begin
  var Bindings := EventBindings;
  FEntries[AIndex].Free;
  RefreshItems;
  RestoreBindings(Bindings);
end;

procedure TMenuBarEditorDialog.DoMove(ADelta: Integer);
begin
  var Item := SelectedEntry;
  if Item = nil then
    Exit;
  var Index := Item.Index + ADelta;
  if (Index < 0) or (Index >= Item.Collection.Count) then
    Exit;
  var Bindings := EventBindings;
  Item.Index := Index;
  RefreshItems;
  RestoreBindings(Bindings);
  Changed;
  RebuildList(EntryIndex(Item));
end;

function TMenuEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TMenuEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbMenuDesigner);
end;

function TMenuEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'menu';
end;

procedure OpenMenuBarEditor(ABar: TMenuBar; ADesigner: TFormDesigner);
begin
  var Design := DesignShell.FormDesigner.DesignOf(ABar);
  var Bindings := if Assigned(Design) then Design.Designed.Events else nil;
  ShowDesignWindow(ABar, ADesigner,
    function: TInspectorCollectionDialog
    begin
      Result := TMenuBarEditorDialog.CreateForMenu(ABar, Bindings);
    end);
end;

function TMenuBarItemsEditor.Edit: Boolean;
begin
  Result := False;
  var OwnerPath: string;
  var Owner := EventOwner(Item.Instance, OwnerPath);
  if not (Owner is TMenuBar) then
    Exit;
  var Design := DesignShell.FormDesigner.DesignOf(Owner);
  if Assigned(Design) and AllowDialogChange then
    OpenMenuBarEditor(TMenuBar(Owner), Design.Designer);
  { The modeless editor reports changes to the designer as they happen. }
end;

procedure TMenuEditor.ExecuteVerb(AIndex: Integer);
begin
  if Component is TMenuBar then
  begin
    OpenMenuBarEditor(TMenuBar(Component), Designer);
    Exit;
  end;
  var Items: TMenuItems := nil;
  if Component is Vcl.Bar.TPopupMenu then
    Items := Vcl.Bar.TPopupMenu(Component).Items;
  if Items = nil then
    Exit;
  OpenCollectionDesignWindow(Component, Designer, Items);
end;

type
  { the action list editor's window: the collection editor's, its items a list's actions }
  TActionListDialog = class(TInspectorCollectionDialog)
  private
    FActions: TCustomActionList;
    procedure AddStandard;
  protected
    procedure AddMoreTools; override;
    function ItemCount: Integer; override;
    function ItemAt(AIndex: Integer): TPersistent; override;
    procedure CreateColumns; override;
    procedure FillRow(AIndex: Integer; ARow: TListItem); override;
    function AddItem: Integer; override;
    procedure DeleteItem(AIndex: Integer); override;
    procedure MoveItem(AIndex, ANewIndex: Integer); override;
  public
    constructor CreateForList(AList: TCustomActionList);
  end;

constructor TActionListDialog.CreateForList(AList: TCustomActionList);
begin
  FActions := AList;
  inherited CreateFor(nil, False);
  { Delphi's: the form and the list }
  var Title := AList.Name;
  if Assigned(AList.Owner) and (AList.Owner.Name <> '') then
    Title := AList.Owner.Name + '.' + Title;
  SetTitle(Title);
end;

function TActionListDialog.ItemCount: Integer;
begin
  Result := if Assigned(FActions) then FActions.ActionCount else 0;
end;

function TActionListDialog.ItemAt(AIndex: Integer): TPersistent;
begin
  Result := FActions.Actions[AIndex];
end;

procedure TActionListDialog.AddMoreTools;
begin
  AddListTool(FTools, 'star', SRes(@SActionsAdd), AddStandard);
end;

procedure TActionListDialog.AddStandard;
begin
  var Chosen := ChooseStandardActions(DesignShell);
  if Chosen = nil then
    Exit;
  var Last := -1;
  for var Item in Chosen do
    Last := AddStandardAction(FActions, Item).Index;
  Changed;
  RebuildList(Last);
end;

procedure TActionListDialog.CreateColumns;
begin
  FList.Columns.Add(SRes(@SColumnName), 160);
  FList.Columns.Add(SRes(@SColumnShortCut), 70);
  FList.Columns.Add(SRes(@SColumnCaption), 150);
  { the pictures the actions count in }
  if FActions is Vcl.ActionList.TActionList then
    if Vcl.ActionList.TActionList(FActions).Images is TImageList then
      FList.Images := TImageList(Vcl.ActionList.TActionList(FActions).Images);
end;

procedure TActionListDialog.FillRow(AIndex: Integer; ARow: TListItem);
begin
  var Action := FActions.Actions[AIndex];
  ARow.Caption := Action.Name;
  if not (Action is TCustomAction) then
    Exit;
  var Custom := TCustomAction(Action);
  ARow.ImageIndex := Custom.ImageIndex;
  if FList.Images = nil then
    ARow.IconName := Custom.ImageName;
  ARow.SubItems.Add(ShortCutToText(Custom.ShortCut));
  ARow.SubItems.Add(StringReplace(Custom.Caption, '&', '', [rfReplaceAll]));
end;

function TActionListDialog.AddItem: Integer;
begin
  { the form owns it (a field of the form class, as Delphi's), the list holds it }
  var Owner := FActions.Owner;
  var Number := 1;
  while Owner.FindComponent('Action' + IntToStr(Number)) <> nil do
    Inc(Number);
  var Action := Vcl.ActionList.TAction.Create(Owner);
  Action.Name := 'Action' + IntToStr(Number);
  Action.ActionList := FActions;
  Result := Action.Index;
end;

procedure TActionListDialog.DeleteItem(AIndex: Integer);
begin
  FActions.Actions[AIndex].Free;
end;

procedure TActionListDialog.MoveItem(AIndex, ANewIndex: Integer);
begin
  FActions.Actions[AIndex].Index := ANewIndex;
end;

function TActionListEditor.GetVerbCount: Integer;
begin
  Result := 1;
end;

function TActionListEditor.GetVerb(AIndex: Integer): string;
begin
  Result := SRes(@SVerbActionListEditor);
end;

function TActionListEditor.GetVerbIcon(AIndex: Integer): string;
begin
  Result := 'list-bullet';
end;

procedure TActionListEditor.ExecuteVerb(AIndex: Integer);
begin
  if not (Component is TCustomActionList) or (Component.Owner = nil) then
    Exit;
  var List := TCustomActionList(Component);
  ShowDesignWindow(Component, Designer,
    function: TInspectorCollectionDialog
    begin
      Result := TActionListDialog.CreateForList(List);
    end);
end;

{ the class selectors (.name) a style sheet has, each once, in order }
function StyleSheetClasses(const ACss: string): TArray<string>;
begin
  Result := nil;
  var At := 1;
  var InComment := False;
  while At <= Length(ACss) do
  begin
    if InComment then
    begin
      if Copy(ACss, At, 2) = '*/' then
      begin
        InComment := False;
        Inc(At);
      end;
      Inc(At);
      Continue;
    end;
    if Copy(ACss, At, 2) = '/*' then
    begin
      InComment := True;
      Inc(At, 2);
      Continue;
    end;
    { a declaration block: its values (1.5em, url(a.b)) are not selectors }
    if ACss[At] = '{' then
    begin
      var Close := Pos('}', ACss, At);
      At := if Close = 0 then Length(ACss) + 1 else Close + 1;
      Continue;
    end;
    if (ACss[At] = '.') and (At < Length(ACss)) and CharInSet(ACss[At + 1], ['A'..'Z', 'a'..'z', '_', '-']) then
    begin
      var Start := At + 1;
      Inc(At);
      while (At <= Length(ACss)) and CharInSet(ACss[At], ['A'..'Z', 'a'..'z', '0'..'9', '_', '-']) do
        Inc(At);
      var Name := Copy(ACss, Start, At - Start);
      var Known := False;
      for var Seen in Result do
        Known := Known or (Seen = Name);
      if not Known then
        Result := Result + [Name];
      Continue;
    end;
    Inc(At);
  end;
end;

{ "a: b; c: d" to one declaration a line, and back }
function StyleToLines(const AStyle: string): string;
begin
  var Lines: TArray<string> := nil;
  for var Part in AStyle.Split([';']) do
    if Trim(Part) <> '' then
      Lines := Lines + [Trim(Part)];
  Result := string.Join(sLineBreak, Lines);
end;

function LinesToStyle(const ALines: string): string;
begin
  var Parts: TArray<string> := nil;
  for var Line in ALines.Replace(#13, '').Split([#10, ';']) do
    if Trim(Line) <> '' then
      Parts := Parts + [Trim(Line)];
  Result := string.Join('; ', Parts);
end;

function TStyleClassEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekComboText;
end;

procedure TStyleClassEditor.GetValues(AList: TStrings);
begin
  { the project's classes (app.css) first, then the utility classes every program has (bg-blue-600, rounded-lg) }
  var Shell := TIdeShell(Inspector.Owner);
  if Shell.FFolder <> '' then
  begin
    var Sheet := TPath.Combine(Shell.FFolder, 'app.css');
    if FileExists(Sheet) then
      for var Name in StyleSheetClasses(Shell.UnitText(Sheet)) do
        AList.Add(Name);
  end;
  for var Name in StyleSheetClasses(UtilityStyleSheetCss) do
    if AList.IndexOf(Name) < 0 then
      AList.Add(Name);
end;

function TStyleTextEditor.GetAttributes: TInspectorEditorAttributes;
begin
  Result := inherited GetAttributes + [ieaDialog];
end;

function TStyleTextEditor.Edit: Boolean;
begin
  var Text := StyleToLines(GetValueText);
  Result := InputQueryMulti(Item.Name, SRes(@SPromptStyle), Text) and SetValueText(LinesToStyle(Text));
end;

function TDesignEventEditor.GetEditKind: TInspectorEditKind;
begin
  Result := iekComboText;
end;

procedure TDesignEventEditor.GetValues(AList: TStrings);
begin
  var OwnerPath: string;
  var Component := EventOwner(Item.Instance, OwnerPath);
  if Component = nil then
    Exit;
  var Shell := DesignShell;
  var Design := Shell.FormDesigner.DesignOf(Component);
  if Assigned(Design) then
  begin
    var Params := EventParamText(Item.Instance, Item.Name);
    for var Name in Shell.HandlerMethods(Design, if Params = '' then '(Sender: TObject)' else Params) do
      AList.Add(Name);
  end;
end;

{ Delphi's list dialogs filter as you type: part of the name, or a mask with * and ? }
{ how well a typed text names AName (Find Symbol): -1 not at all, lower is better - at its start, inside it, by the
  name's humps (TMF and TMaFo find TMainForm, MF MainForm; all in lower case, a letter a hump), each before the same in
  another case than typed }
function NameMatchScore(const APattern, AName: string): Integer;

  function IsHump(AAt: Integer): Boolean;
  begin
    Result := (AAt = 1) or CharInSet(AName[AAt], ['A'..'Z']) or CharInSet(AName[AAt - 1], ['_', '.', ' ']) or
      (CharInSet(AName[AAt], ['0'..'9']) and not CharInSet(AName[AAt - 1], ['0'..'9']));
  end;

  { the parts from APart on, each at a hump from AFrom on }
  function HumpsMatch(const AParts: TArray<string>; APart, AFrom: Integer): Boolean;
  begin
    if APart > High(AParts) then
      Exit(True);
    for var At := AFrom to Length(AName) - Length(AParts[APart]) + 1 do
      if IsHump(At) and SameText(Copy(AName, At, Length(AParts[APart])), AParts[APart]) and
        HumpsMatch(AParts, APart + 1, At + Length(AParts[APart])) then
        Exit(True);
    Result := False;
  end;

begin
  if APattern = '' then
    Exit(0);
  var OtherCase := if Pos(APattern, AName) > 0 then 0 else 1;
  var At := Pos(LowerCase(APattern), LowerCase(AName));
  if At = 1 then
    Exit(OtherCase);
  if At > 1 then
    Exit(2 + OtherCase);
  { a part from each capital typed }
  var AllLower := APattern = LowerCase(APattern);
  var Parts: TArray<string> := nil;
  for var Ch in APattern do
    if (Length(Parts) = 0) or AllLower or CharInSet(Ch, ['A'..'Z']) then
      Parts := Parts + [string(Ch)]
    else
      Parts[High(Parts)] := Parts[High(Parts)] + Ch;
  Result := if HumpsMatch(Parts, 0, 1) then 4 + (if AllLower then 1 else 0) else -1;
  { Korean typed by its initial consonants ("ㅍㅇ" for 파일), or with the last syllable still being composed }
  if (Result < 0) and ContainsHangul(APattern) and HangulMatch(AName, APattern) then
    Result := 6;
end;

{ a path's file name; another text whole (a colon in it is no drive's: "Unit1.pas:2") }
function ShownName(const AName: string): string;
begin
  Result := if Pos('\', AName) > 0 then ExtractFileName(AName) else AName;
end;

procedure TNewItemList.Add(const AId, ATitle, AIcon, ADetail: string);
begin
  Ids := Ids + [AId];
  Titles := Titles + [ATitle];
  Icons := Icons + [AIcon];
  Details := Details + [ADetail];
end;

procedure TListChoice.Refill;
begin
  var Mask := if Assigned(Filter) then Trim(Filter.Text) else '';
  List.Items.BeginUpdate;
  try
    List.Items.Clear;
    Shown := nil;
    { the best matches first (a stable order among the same) }
    var Scores: TArray<Integer> := nil;
    for var Index := 0 to High(Names) do
    begin
      var Name := ShownName(Names[Index]);
      { a symbol's name, not its unit after it }
      var Named := if Pos('  - ', Name) > 0 then Copy(Name, 1, Pos('  - ', Name) - 1) else Name;
      var Score := if (Pos('*', Mask) > 0) or (Pos('?', Mask) > 0) then (if MatchesMask(Name, Mask) then 0 else -1)
        else NameMatchScore(Mask, Named);
      if Score < 0 then
        Continue;
      var Place := Length(Shown);
      while (Place > 0) and (Scores[Place - 1] > Score) do
        Dec(Place);
      Insert(Index, Shown, Place);
      Insert(Score, Scores, Place);
    end;
    for var Index in Shown do
      List.Items.Add(ShownName(Names[Index]), if Index <= High(Icons) then Icons[Index] else '');
  finally
    List.Items.EndUpdate;
  end;
  if Length(Shown) > 0 then
    List.SelectedIndex := 0;
  ShowDetail;
end;

procedure TListChoice.ShowDetail;
begin
  if Detail = nil then
    Exit;

  var Row := List.SelectedIndex;
  Detail.Caption := if (Row >= 0) and (Row <= High(Shown)) and (Shown[Row] <= High(Details)) then Details[Shown[Row]] else '';
end;

procedure TListChoice.ListSelect(ASender: TObject; AIndex: Integer);
begin
  ShowDetail;
end;

procedure TListChoice.FilterChange(Sender: TObject);
begin
  Refill;
end;

procedure TListChoice.ItemDblClick(ASender: TObject; AIndex: Integer);
begin
  if (AIndex >= 0) and (AIndex <= High(Shown)) then
    Chosen := Shown[AIndex];
  Dialog.ModalResult := mrOk;
end;

procedure TListChoice.DialogKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  case Key of
    VK_RETURN:
      begin
        if (List.SelectedIndex >= 0) and (List.SelectedIndex <= High(Shown)) then
          Chosen := Shown[List.SelectedIndex];
        Dialog.ModalResult := mrOk;
        Key := 0;
      end;
    VK_ESCAPE:
      begin
        Dialog.ModalResult := mrCancel;
        Key := 0;
      end;
    { the arrows move in the list while typing in the filter }
    VK_UP:
      begin
        if List.SelectedIndex > 0 then
          List.SelectedIndex := List.SelectedIndex - 1;
        ShowDetail;
        Key := 0;
      end;
    VK_DOWN:
      begin
        if List.SelectedIndex < High(Shown) then
          List.SelectedIndex := List.SelectedIndex + 1;
        ShowDetail;
        Key := 0;
      end;
  end;
end;

function TIdeShell.ChooseFrom(const ACaption: string; const AItems: TArray<string>): Integer;
begin
  Result := ChooseFrom(ACaption, AItems, nil, nil);
end;

function TIdeShell.ChooseFrom(const ACaption: string; const AItems, AIcons, ADetails: TArray<string>): Integer;
begin
  Result := -1;
  var Choice := TListChoice.Create;
  try
    Choice.Chosen := -1;
    Choice.Dialog := Vcl.WinForms.TWinForm.CreateNew(Self);
    { a menu's title as the window's: without its "..." (the menu's "a window opens") }
    Choice.Dialog.Caption := if ACaption.EndsWith('...') then Copy(ACaption, 1, Length(ACaption) - 3) else ACaption;
    Choice.Dialog.Position := poOwnerFormCenter;
    Choice.Dialog.BorderIcons := [biSystemMenu];
    Choice.Dialog.SetBounds(0, 0, 360, 420);
    Choice.Dialog.KeyPreview := True;
    Choice.Dialog.OnKeyDown := Choice.DialogKeyDown;
    Choice.Filter := TEdit.Create(Choice.Dialog);
    Choice.Filter.Parent := Choice.Dialog;
    Choice.Filter.Align := alTop;
    Choice.Filter.AlignWithMargins := True;
    Choice.Filter.SearchIcon := True;
    Choice.Filter.Margins.SetBounds(0, 0, 0, 3);
    Choice.Filter.OnChange := Choice.FilterChange;
    { the chosen item's description under the list (its height: three lines) }
    if ADetails <> nil then
    begin
      Choice.Dialog.SetBounds(0, 0, 420, 480);
      Choice.Detail := TLabel.Create(Choice.Dialog);
      Choice.Detail.Parent := Choice.Dialog;
      Choice.Detail.Align := alBottom;
      Choice.Detail.AutoSize := False;
      Choice.Detail.WordWrap := True;
      Choice.Detail.Height := 54;
      Choice.Detail.AlignWithMargins := True;
      Choice.Detail.Margins.SetBounds(2, 6, 2, 2);
      Choice.Details := ADetails;
    end;
    Choice.List := TListBox.Create(Choice.Dialog);
    Choice.List.Parent := Choice.Dialog;
    Choice.List.Align := alClient;
    Choice.List.OnSelect := Choice.ListSelect;
    Choice.Icons := AIcons;
    Choice.Names := AItems;
    Choice.Refill;
    Choice.List.OnDblClickItem := Choice.ItemDblClick;
    Choice.Dialog.ActiveControl := Choice.Filter;
    if Choice.Dialog.ShowModal = mrOk then
      Result := Choice.Chosen;
  finally
    Choice.Dialog.Free;
    Choice.Free;
  end;
end;

{ a row each: the icon, the name and what it is under the name, a line between two }
procedure FillTallRows(AList: TListBox; const AItems, AIcons, ADetails: TArray<string>);
begin
  AList.IconSize := MulDiv(40, AList.CurrentPPI, 96);
  AList.SeparatorMode := lsmAlways;
  AList.Items.Clear;
  for var Index := 0 to High(AItems) do
  begin
    var Row := AList.Items.Add(AItems[Index], if Index <= High(AIcons) then AIcons[Index] else '');
    Row.Height := 60;
    if Index <= High(ADetails) then
      Row.Description := ADetails[Index];
  end;
  if Length(AItems) > 0 then
    AList.SelectedIndex := 0;
end;

type
  { File > New > Other: the categories at the left, what the chosen one has beside them }
  TNewItemsDialog = class
    Dialog: Vcl.WinForms.TWinForm;
    Categories: TArray<TNewItemList>;
    Sidebar, List: TListBox;
    Ok: TButton;
    procedure CategorySelect(ASender: TObject; AIndex: Integer);
    procedure RowDblClick(ASender: TObject; AIndex: Integer);
    procedure KeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
  end;

procedure TNewItemsDialog.CategorySelect(ASender: TObject; AIndex: Integer);
begin
  if AIndex < 0 then
    Exit;
  var Category := Categories[AIndex];
  List.EmptyText := Category.Missing;
  FillTallRows(List, Category.Titles, Category.Icons, Category.Details);
  Ok.Enabled := Length(Category.Ids) > 0;
end;

procedure TNewItemsDialog.RowDblClick(ASender: TObject; AIndex: Integer);
begin
  if AIndex >= 0 then
    Dialog.ModalResult := mrOk;
end;

{ Left and Right go between the two lists }
procedure TNewItemsDialog.KeyDown(ASender: TObject; var AKey: Word; AShift: TShiftState);
begin
  if (AShift <> []) or not (Sidebar.Focused or List.Focused) then
    Exit;
  if AKey = VK_LEFT then
    Sidebar.SetFocus
  else if AKey = VK_RIGHT then
    List.SetFocus
  else
    Exit;
  AKey := 0;
end;

function TIdeShell.ChooseNewItem(const ACategories: TArray<TNewItemList>): string;
const
  SIDE = 16;
  SIDEBAR_WIDTH = 160;
begin
  Result := '';
  var Choice := autofree TNewItemsDialog.Create;
  Choice.Categories := ACategories;
  Choice.Dialog := ModalDialog(PlainCaption(SRes(@SCmdFileNew)), dsLarge);
  try
    DialogButtons(Choice.Dialog);
    for var Index := 0 to Choice.Dialog.ComponentCount - 1 do
      if (Choice.Dialog.Components[Index] is TButton) and TButton(Choice.Dialog.Components[Index]).Default then
        Choice.Ok := TButton(Choice.Dialog.Components[Index]);
    var Height := Choice.Dialog.ClientHeight - 44 - 2 * SIDE;
    Choice.Sidebar := TListBox.Create(Choice.Dialog);
    Choice.Sidebar.Parent := Choice.Dialog;
    Choice.Sidebar.SetBounds(SIDE, SIDE, SIDEBAR_WIDTH, Height);
    Choice.Sidebar.ItemHeight := MulDiv(36, Choice.Sidebar.CurrentPPI, 96);
    for var Category in ACategories do
      Choice.Sidebar.Items.Add(Category.Title, Category.Icon);
    Choice.List := TListBox.Create(Choice.Dialog);
    Choice.List.Parent := Choice.Dialog;
    Choice.List.SetBounds(SIDE + SIDEBAR_WIDTH + 8, SIDE, Choice.Dialog.ClientWidth - 2 * SIDE - SIDEBAR_WIDTH - 8, Height);
    Choice.List.OnDblClickItem := Choice.RowDblClick;
    Choice.Sidebar.SelectedIndex := 0;
    Choice.CategorySelect(nil, 0);
    Choice.Sidebar.OnSelect := Choice.CategorySelect;
    Choice.Dialog.KeyPreview := True;
    Choice.Dialog.OnKeyDown := Choice.KeyDown;
    Choice.Dialog.ActiveControl := Choice.List;
    if (Choice.Dialog.ShowModal = mrOk) and (Choice.List.SelectedIndex >= 0) then
      Result := ACategories[Choice.Sidebar.SelectedIndex].Ids[Choice.List.SelectedIndex];
  finally
    Choice.Dialog.Free;
  end;
end;

function TIdeShell.ChooseOfFew(const ACaption: string; const AItems, AIcons, ADetails: TArray<string>): Integer;
const
  SIDE = 16;
begin
  Result := -1;
  var Choice := autofree TListChoice.Create;
  Choice.Dialog := ModalDialog(ACaption, if Length(AItems) > 5 then dsLarge else dsMedium);
  try
    Choice.Names := AItems;
    Choice.Icons := AIcons;
    DialogButtons(Choice.Dialog);
    Choice.List := TListBox.Create(Choice.Dialog);
    Choice.List.Parent := Choice.Dialog;
    Choice.List.SetBounds(SIDE, SIDE, Choice.Dialog.ClientWidth - 2 * SIDE, Choice.Dialog.ClientHeight - 44 - 2 * SIDE);
    Choice.List.OnDblClickItem := Choice.ItemDblClick;
    Choice.Refill;
    FillTallRows(Choice.List, AItems, AIcons, ADetails);
    Choice.Dialog.ActiveControl := Choice.List;
    if Choice.Dialog.ShowModal = mrOk then
      Result := Choice.List.SelectedIndex;
  finally
    Choice.Dialog.Free;
  end;
end;

function TIdeShell.InsightEntries: TArray<TInsightEntry>;
begin
  Result := nil;
  var Entry: TInsightEntry;
  var Shown := function(const AKind: string): Boolean
    begin
      Result := Pos(',' + AKind + ',', ',' + Options.HiddenInsight + ',') = 0;
    end;
  { the commands: their titles as the menus show them, with the key; not the menus themselves }
  for var Id in CommandIds do
  begin
    if not Shown('commands') then
      Break;
    var Command := FindCommand(Id);
    if (Command = nil) or (Command.Caption = '') or (Id = 'ide.insight') then
      Continue;
    { what the menus and tool bars offer (not the open API's own commands, nor the menus themselves) }
    var Offered := Id = 'designer.viewAsText';
    for var Item in MenuEntries do
      if (Item.Id = Id) and not Item.IsMenu and not Item.Hidden then
        Offered := True;
    for var Tool in ToolEntries do
      if Tool.Id = Id then
        Offered := True;
    if not Offered then
      Continue;
    Entry.Text := PlainCaption(Command.Caption) + (if Command.Shortcut <> '' then '  (' + Command.Shortcut + ')' else '') +
      '  - ' + SRes(@SInsightCommand);
    Entry.Kind := ikCommand;
    Entry.Value := Id;
    Result := Result + [Entry];
  end;
  { the project's files }
  if (FFolder <> '') and Shown('files') then
    for var FileName in SearchFiles('*.pas;*.fpr;*.dpr;*.form;*.css;*' + ProjectFileExtension, FFolder) do
    begin
      Entry.Text := ExtractFileName(FileName) + '  - ' + SRes(@SInsightFile);
      Entry.Kind := ikFile;
      Entry.Value := FileName;
      Result := Result + [Entry];
    end;
  { the settings (Tools | Options): each by its name, choosing it opens the options }
  if Shown('settings') then
  begin
    for var Setting in [SRes(@SOptionsGridSize), SRes(@SOptionsShowGrid), SRes(@SOptionsSnapLines), SRes(@SOptionsLanguage),
      SRes(@SBuildCloseOnSuccess), SRes(@SOptionsShowNonVisual)] do
    begin
      Entry.Text := PlainCaption(Setting) + '  - ' + SRes(@SInsightSetting);
      Entry.Kind := ikSetting;
      Entry.Value := 'tools.options';
      Result := Result + [Entry];
    end;
    { Tools > Options' pages (Delphi's IDE Insight lists them): choosing one opens it }
    var Titles := Settings.OptionsPageTitles;
    for var Page := 0 to High(Titles) do
    begin
      Entry.Text := PlainCaption(Titles[Page]) + '  - ' + SRes(@SInsightOptionsPage);
      Entry.Kind := ikSetting;
      Entry.Value := 'page:' + IntToStr(Page);
      Result := Result + [Entry];
    end;
  end;
  { the recent projects }
  if Shown('recent') then
    for var Folder in ProjectArea.RecentProjects do
    begin
      Entry.Text := ExtractFileName(ExcludeTrailingPathDelimiter(Folder)) + '  - ' + SRes(@SWelcomeRecent);
      Entry.Kind := ikRecent;
      Entry.Value := Folder;
      Result := Result + [Entry];
    end;
  { the palette's components }
  for var ComponentClass in RegisteredFormClasses do
    { controls and the non-visual components (TTimer: a tile on the form), not forms }
    if Shown('components') and ComponentClass.InheritsFrom(TComponent) and not ComponentClass.InheritsFrom(Vcl.Base.Forms.TForm) then
    begin
      Entry.Text := ComponentClass.ClassName + '  - ' + SRes(@SInsightComponent);
      Entry.Kind := ikComponent;
      Entry.Value := ComponentClass.ClassName;
      Result := Result + [Entry];
    end;
end;

procedure TIdeShell.RunInsight(const AEntry: TInsightEntry);
begin
  { the ones chosen last (ten): first in the list next time }
  var Recent := [AEntry.Text];
  for var Earlier in Options.InsightRecent.Split(['|'], TStringSplitOptions.ExcludeEmpty) do
    if (Earlier <> AEntry.Text) and (Length(Recent) < 10) then
      Recent := Recent + [Earlier];
  Options.InsightRecent := string.Join('|', Recent);
  Settings.SaveOptions;
  case AEntry.Kind of
    ikSetting:
      if AEntry.Value.StartsWith('page:') then
        Settings.OptionsDialog(StrToIntDef(Copy(AEntry.Value, 6, MaxInt), 0))
      else
        ExecuteCommand(AEntry.Value);
    ikRecent: OpenProject(AEntry.Value);
    ikCommand: ExecuteCommand(AEntry.Value);
    ikFile: OpenToType(AEntry.Value);
    ikComponent:
      for var ComponentClass in RegisteredFormClasses do
        if SameText(ComponentClass.ClassName, AEntry.Value) then
          FormDesigner.PalettePick(Self, ComponentClass);
  end;
end;

procedure TIdeShell.ShowInsight;
begin
  var Entries := InsightEntries;
  { the ones chosen last first (Options > IDE Insight) }
  if Options.InsightRecentFirst and (Options.InsightRecent <> '') then
  begin
    var Ordered: TArray<TInsightEntry> := nil;
    var Rest: TArray<TInsightEntry> := nil;
    var Recent := Options.InsightRecent.Split(['|'], TStringSplitOptions.ExcludeEmpty);
    for var Wanted in Recent do
      for var Entry in Entries do
        if Entry.Text = Wanted then
        begin
          Ordered := Ordered + [Entry];
          Break;
        end;
    for var Entry in Entries do
      if not IsListed(Entry.Text, Recent) then
        Rest := Rest + [Entry];
    Entries := Ordered + Rest;
  end;
  var Texts: TArray<string> := nil;
  for var Entry in Entries do
    Texts := Texts + [Entry.Text];
  var Index := ChooseFrom(SRes(@SInsightTitle), Texts);
  if (Index >= 0) and (Index <= High(Entries)) then
    RunInsight(Entries[Index]);
end;

function TIdeShell.CodeTemplates: TArray<TCodeTemplate>;

  procedure ReadFrom(const AFileName: string);
  begin
    if not FileExists(AFileName) then
      Exit;
    var Doc := ParseJsonObject(TFile.ReadAllText(AFileName, TEncoding.UTF8));
    if Doc = nil then
      Exit;
    try
      if not Doc.Contains('templates') then
        Exit;
      var Items := Doc.A['templates'];
      for var Index := 0 to Items.Count - 1 do
      begin
        var Item := Items.O[Index];
        var Template: TCodeTemplate;
        Template.Name := Item.S['name'];
        Template.Description := Item.S['description'];
        Template.Text := Item.S['text'];
        if Template.Name = '' then
          Continue;
        { the user's replaces the IDE's of the same name }
        var Found := -1;
        for var Existing := 0 to High(Result) do
          if SameText(Result[Existing].Name, Template.Name) then
            Found := Existing;
        if Found >= 0 then
          Result[Found] := Template
        else
          Result := Result + [Template];
      end;
    finally
      Doc.Free;
    end;
  end;

begin
  Result := nil;
  ReadFrom(ExtractFilePath(ParamStr(0)) + 'data\templates.json');
  if not Vcl.Base.Forms.Application.Unattended then
    ReadFrom(ExtractFilePath(RecentFile) + 'templates.json');
end;

function TIdeShell.ExpandTemplateVariables(AEditor: TCodeEditor; const AText, ASelection: string): string;
begin
  if Pos('$', AText) = 0 then
    Exit(AText);

  var FileName := '';
  for var Index := 0 to Tabs.PageCount - 1 do
    if (Tabs.Pages[Index].ControlCount > 0) and (Tabs.Pages[Index].Controls[0] = AEditor) then
      FileName := Tabs.Pages[Index].Hint;

  { the routine and the class the caret is in, the unit's name (its file's when it has none) }
  var RoutineName := '';
  var ClassName_ := '';
  var UnitName_ := ChangeFileExt(ExtractFileName(FileName), '');
  var CaretLine := AEditor.TextPosition.Line + 1;
  var Outline := ParseOutline(AEditor.Text);
  try
    if Outline.UnitName <> '' then
      UnitName_ := Outline.UnitName;
    for var Index := 0 to Outline.Root.Count - 1 do
    begin
      var Node := Outline.Root[Index];
      if (Node.Kind = okRoutine) and (Node.Line <= CaretLine) and (CaretLine <= Node.EndLine) then
        RoutineName := Node.Name;
    end;
    var InClass := ClassAtCaret(AEditor, Outline);
    if Assigned(InClass) then
      ClassName_ := InClass.Name
    else if Pos('.', RoutineName) > 0 then
      ClassName_ := Copy(RoutineName, 1, LastDelimiter('.', RoutineName) - 1);
  finally
    Outline.Free;
  end;

  var Values := TStringList.Create;
  try
    Values.CaseSensitive := False;
    Values.Values['PROC'] := RoutineName;
    Values.Values['CLASS'] := ClassName_;
    Values.Values['UNIT'] := UnitName_;
    Values.Values['FILE'] := ExtractFileName(FileName);
    Values.Values['LINE'] := IntToStr(CaretLine);
    Values.Values['DATE'] := FormatDateTime('yyyy-mm-dd', Now);
    Values.Values['TIME'] := FormatDateTime('hh:nn', Now);
    Values.Values['YEAR'] := FormatDateTime('yyyy', Now);
    Values.Values['USER'] := GetEnvironmentVariable('USERNAME');

    { $NAME$ in turn; $$ a dollar }
    Result := '';
    var Index := 1;
    while Index <= Length(AText) do
    begin
      if AText[Index] <> '$' then
      begin
        Result := Result + AText[Index];
        Inc(Index);
        Continue;
      end;
      var Closing := Pos('$', AText, Index + 1);
      if Closing = 0 then
      begin
        Result := Result + Copy(AText, Index, MaxInt);
        Break;
      end;
      var Name := UpperCase(Copy(AText, Index + 1, Closing - Index - 1));
      if Name = '' then
        Result := Result + '$'
      else if Name = 'SELECTION' then
        Result := Result + ASelection
      else if Name = 'CLIPBOARD' then
        Result := Result + (if Clipboard.HasFormat(CF_UNICODETEXT) then Clipboard.AsText else '')
      else if Values.IndexOfName(Name) >= 0 then
        Result := Result + Values.Values[Name]
      else
      begin
        { not a variable: the dollar stays, the text after it is read again }
        Result := Result + '$';
        Inc(Index);
        Continue;
      end;
      Index := Closing + 1;
    end;
  finally
    Values.Free;
  end;
end;

procedure TIdeShell.InsertTemplate(AEditor: TCodeEditor; const ATemplate: TCodeTemplate; AWordToo: Boolean);
begin
  { the caret's '|' marked first (a variable's value may have one), the variables then; the selection the
    template replaces is $SELECTION$ }
  var Selection := if AWordToo then '' else AEditor.SelectedText;
  var Marked := ATemplate.Text;
  var Bar := Pos('|', Marked);
  if Bar > 0 then
    Marked := Copy(Marked, 1, Bar - 1) + #1 + Copy(Marked, Bar + 1, MaxInt);
  Marked := ExpandTemplateVariables(AEditor, Marked, Selection.Replace(#13#10, #10));

  { the caret's place in the text: row and column (1-based) of the mark, which goes }
  var Lines := Marked.Replace(#13#10, #10).Split([#10]);
  var CaretRow := 0;
  var CaretColumn := 0;
  for var Index := 0 to High(Lines) do
    if (CaretRow = 0) and (Pos(#1, Lines[Index]) > 0) then
    begin
      CaretRow := Index + 1;
      CaretColumn := Pos(#1, Lines[Index]);
      Lines[Index] := Lines[Index].Replace(#1, '');
    end;
  { the editor replaces the word before the caret: when none was typed, the keyword is typed first }
  if not AWordToo then
    AEditor.SelectedText := ATemplate.Name;
  var Item := AEditor.CompletionProposal.Snippets.Items.Add;
  try
    Item.Keyword := ATemplate.Name;
    Item.Snippet.Text := string.Join(sLineBreak, Lines);
    if CaretRow > 0 then
    begin
      Item.Position.Active := True;
      Item.Position.Row := CaretRow;
      Item.Position.Column := CaretColumn;
    end;
    var At := AEditor.TextPosition;
    Dec(At.Char);
    AEditor.InsertSnippet(Item, At);
  finally
    Item.Free;
  end;
end;

function TIdeShell.AskSettingsFile(ASave: Boolean): string;
begin
  Result := '';
  if Vcl.Base.Forms.Application.Unattended then
    Exit;
  var Dialog: Vcl.Base.Dialogs.TFileDialog;
  if ASave then
    Dialog := Vcl.Base.Dialogs.TFileSaveDialog.Create(nil)
  else
    Dialog := Vcl.Base.Dialogs.TFileOpenDialog.Create(nil);
  try
    Dialog.Filter := 'lumiStudio settings (*.json)|*.json';
    Dialog.DefaultExt := 'json';
    if ASave then
      Dialog.FileName := 'lumiStudio-settings.json';
    if Dialog.Execute(Handle) then
      Result := Dialog.FileName;
  finally
    Dialog.Free;
  end;
end;

function TIdeShell.SurroundWithTemplate(AEditor: TCodeEditor; const AName: string): Boolean;
begin
  Result := False;
  if AEditor = nil then
    Exit;
  var Fitting: TArray<TCodeTemplate> := nil;
  for var Template in CodeTemplates do
    if Pos('$SELECTION$', Template.Text) > 0 then
      Fitting := Fitting + [Template];

  var Chosen := -1;
  if AName <> '' then
  begin
    for var Index := 0 to High(Fitting) do
      if SameText(Fitting[Index].Name, AName) then
        Chosen := Index;
  end
  else if not Vcl.Base.Forms.Application.Unattended then
  begin
    var Texts: TArray<string> := nil;
    for var Template in Fitting do
      Texts := Texts + [Template.Name + '  - ' + Template.Description];
    Chosen := ChooseFrom(SRes(@SCodeTemplates), Texts);
  end;
  if (Chosen < 0) or (Chosen > High(Fitting)) then
    Exit;

  { the whole lines of the selection (the caret's line without one), as Surround With takes them }
  var First := AEditor.TextPosition.Line;
  var Last := First;
  if AEditor.SelectionAvailable then
  begin
    First := Min(AEditor.SelectionStartPosition.Line, AEditor.SelectionEndPosition.Line);
    Last := Max(AEditor.SelectionStartPosition.Line, AEditor.SelectionEndPosition.Line);
    var Ending := if AEditor.SelectionEndPosition.Line >= AEditor.SelectionStartPosition.Line then
      AEditor.SelectionEndPosition else AEditor.SelectionStartPosition;
    if (Last > First) and (Ending.Char <= 1) then
      Dec(Last);
  end;
  var Indent := Copy(AEditor.Lines[First], 1, Length(AEditor.Lines[First]) - Length(TrimLeft(AEditor.Lines[First])));
  AEditor.SelectionStartPosition := GetPosition(Length(Indent) + 1, First);
  AEditor.SelectionEndPosition := GetPosition(Length(AEditor.Lines[Last]) + 1, Last);
  InsertTemplate(AEditor, Fitting[Chosen], False);
  Result := True;
end;

procedure TIdeShell.CodeTemplateCommand;
begin
  if Assigned(ActiveEditor) then
    CodeTemplateIn(ActiveEditor);
end;

procedure TIdeShell.CodeTemplateIn(AEditor: TCodeEditor);
begin
  var Editor := AEditor;
  var Templates := CodeTemplates;
  { the word just typed (the letters that end at the caret): a template's keyword expands at once (Delphi) }
  var Caret := Editor.TextPosition;
  var LineText := if Caret.Line < Editor.Lines.Count then Editor.Lines[Caret.Line] else '';
  { the editor's columns count from 1: the characters before the caret are 1 .. Char - 1 }
  var WordStart := Min(Caret.Char - 1, Length(LineText));
  while (WordStart > 0) and CharInSet(LineText[WordStart], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
    Dec(WordStart);
  var Word := Copy(LineText, WordStart + 1, Min(Caret.Char - 1, Length(LineText)) - WordStart);
  for var Template in Templates do
    if (Word <> '') and SameText(Template.Name, Word) then
    begin
      InsertTemplate(Editor, Template, True);
      Exit;
    end;
  { a test run never waits on the list }
  if Vcl.Base.Forms.Application.Unattended then
    Exit;
  var Texts: TArray<string> := nil;
  for var Template in Templates do
    Texts := Texts + [Template.Name + '  - ' + Template.Description];
  var Index := ChooseFrom(SRes(@SCodeTemplates), Texts);
  if (Index >= 0) and (Index <= High(Templates)) then
    InsertTemplate(Editor, Templates[Index], False);
end;

{ a key in an XML doc comment: Tab from field to field, Enter goes on with "///"; in a row of [TestData]: Tab from
  value to value, Enter a new row }
procedure TIdeShell.EditorKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Sender is TCodeEditor) and (XmlDoc.DocKey(TCodeEditor(Sender), Key, Shift) or
    Testing.DataKey(TCodeEditor(Sender), Key, Shift)) then
  begin
    Key := 0;
  end;
end;

procedure TIdeShell.EditorKeyUp(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if not (Sender is TCodeEditor) then
    Exit;
  var Editor := TCodeEditor(Sender);
  { Esc: a peeked declaration closed }
  if (Key = VK_ESCAPE) and (Editor = PeekHost) then
    ClosePeek;
  if (Key = VK_RETURN) and (Shift = []) then
    CodeInsight.CompleteBlockEnd(Editor);
  { "///" over a declaration: the XML doc comment's frame }
  if ((Key = VK_OEM_2) or (Key = VK_DIVIDE)) and (Shift = []) then
    XmlDoc.ExpandTripleSlash(Editor);
  { "<", "</" or name=" in a /// comment: the tags or the parameters }
  if (Key = VK_OEM_COMMA) and (Shift = [ssShift]) or (Key in [VK_OEM_2, VK_DIVIDE]) and (Shift = []) or
    (Key = VK_OEM_7) and (Shift = [ssShift]) then
  begin
    var InDoc: Boolean;
    XmlDoc.DocCompletions(Editor, InDoc);
    if InDoc and not Editor.CompletionProposal.Visible then
      Editor.ShowCompletion;
  end;
  { the parameter hint: shown after ( or , in a call, gone after ) or Esc }
  if Key = VK_ESCAPE then
    CodeInsight.HideParameterHint
  else if Assigned(CodeInsight.ParameterHintWindow) and CodeInsight.ParameterHintWindow.HandleAllocated or Options.AutoParameterHints and
    (((Key = Ord('9')) and (ssShift in Shift)) or (Key = VK_OEM_COMMA)) then
    CodeInsight.ShowParameterHint(Editor);
end;

{ "Name := Name;" alone on its line (a dotted name) }
function IsSelfAssignment(const AStatement: string): Boolean;
begin
  Result := False;
  if not AStatement.EndsWith(';') then
    Exit;
  var Parts := Copy(AStatement, 1, Length(AStatement) - 1).Split([':=']);
  if Length(Parts) <> 2 then
    Exit;
  var Target := Trim(Parts[0]);
  Result := (Target <> '') and IsValidIdent(Target.Replace('.', '')) and SameText(Target, Trim(Parts[1]));
end;

{ a fix the IDE makes itself (a refactoring): outside the text, its id after #1 }
function IdeFix(const ATitle, AId: string): TEditorMarkerFix;
begin
  Result.Title := ATitle;
  Result.Range.StartLine := 0;
  Result.Range.StartColumn := 0;
  Result.Range.EndLine := 0;
  Result.Range.EndColumn := 0;
  Result.NewText := #1 + AId;
end;

{ a fix that puts AText for the line's characters AFrom..ATo (from 1, ATo not in it) }
function TextFix(const ATitle: string; ALine0, AFrom, ATo: Integer; const AText: string): TEditorMarkerFix;
begin
  Result.Title := ATitle;
  Result.Range.StartLine := ALine0 + 1;
  Result.Range.StartColumn := AFrom;
  Result.Range.EndLine := ALine0 + 1;
  Result.Range.EndColumn := ATo;
  Result.NewText := AText;
end;

{ Expand Selection: the smallest range around AStart..AStop (offsets in AText, its line ends LF) that is larger -
  a word, a dotted name, a bracket's inside then the bracket, the lines, a block's inside then the block (begin, try,
  case, asm, record, class ... end; repeat ... until), a routine or a type, the whole text; False: none larger }
function ExpandedRange(const AText: string; AStart, AStop: Integer; out ANewStart, ANewStop: Integer): Boolean;
var
  BestStart, BestStop: Integer;

  procedure Consider(AFrom, ATo: Integer);
  begin
    if (AFrom <= AStart) and (ATo >= AStop) and (ATo - AFrom > AStop - AStart) and
      ((BestStart < 0) or (ATo - AFrom < BestStop - BestStart)) then
    begin
      BestStart := AFrom;
      BestStop := ATo;
    end;
  end;

  function LineStart(AOffset: Integer): Integer;
  begin
    Result := Min(AOffset, Length(AText));
    while (Result > 0) and (AText[Result] <> #10) do
      Dec(Result);
  end;

  function LineStop(AOffset: Integer): Integer;
  begin
    Result := Max(AOffset, 0);
    while (Result < Length(AText)) and (AText[Result + 1] <> #10) do
      Inc(Result);
  end;

  { a whole line's offsets from its number (from 1) }
  function NthLineStart(ALine: Integer): Integer;
  begin
    Result := 0;
    var Line := 1;
    while (Line < ALine) and (Result < Length(AText)) do
    begin
      if AText[Result + 1] = #10 then
        Inc(Line);
      Inc(Result);
    end;
  end;

begin
  BestStart := -1;
  BestStop := -1;
  var Tokens := Tokenize(AText);
  var Count := Length(Tokens) - 1;
  var Brackets: TArray<Integer> := nil;
  var Blocks: TArray<Integer> := nil;
  for var Index := 0 to Count - 1 do
  begin
    var Token := Tokens[Index];
    var TokenStop := Token.Offset + Length(Token.Text);
    Consider(Token.Offset, TokenStop);
    { a dotted name from here }
    if Token.Kind = tkIdentifier then
    begin
      var Last := Index;
      while (Last + 2 < Count) and (Tokens[Last + 1].Text = '.') and (Tokens[Last + 2].Kind = tkIdentifier) do
        Inc(Last, 2);
      if Last > Index then
        Consider(Token.Offset, Tokens[Last].Offset + Length(Tokens[Last].Text));
    end;
    { brackets: their inside, then them }
    if (Token.Kind = tkSymbol) and ((Token.Text = '(') or (Token.Text = '[')) then
      Brackets := Brackets + [Index]
    else if (Token.Kind = tkSymbol) and ((Token.Text = ')') or (Token.Text = ']')) and (Brackets <> nil) then
    begin
      var Open := Brackets[High(Brackets)];
      SetLength(Brackets, Length(Brackets) - 1);
      if Index > Open + 1 then
        Consider(Tokens[Open + 1].Offset, Tokens[Index - 1].Offset + Length(Tokens[Index - 1].Text));
      Consider(Tokens[Open].Offset, TokenStop);
    end;
    { blocks: their inside, then them (with the ; after their end) }
    if Token.Kind = tkIdentifier then
    begin
      var Word := Token.Lower;
      if BlockAt(Tokens, Index, (Blocks <> nil) and RecordHasBody(Tokens, Blocks[High(Blocks)])) <> bkNone then
        Blocks := Blocks + [Index]
      else if ((Word = 'end') or (Word = 'until')) and (Blocks <> nil) then
      begin
        var Open := Blocks[High(Blocks)];
        SetLength(Blocks, Length(Blocks) - 1);
        var Close := Index;
        { until: its condition up to the ; }
        if Word = 'until' then
          while (Close + 1 < Count) and (Tokens[Close + 1].Text <> ';') do
            Inc(Close);
        if Index > Open + 1 then
          Consider(Tokens[Open + 1].Offset, Tokens[Index - 1].Offset + Length(Tokens[Index - 1].Text));
        var Stop := Tokens[Close].Offset + Length(Tokens[Close].Text);
        if (Close + 1 < Count) and (Tokens[Close + 1].Text = ';') then
          Stop := Tokens[Close + 1].Offset + 1;
        Consider(Tokens[Open].Offset, Stop);
      end;
    end;
  end;
  { the lines (without the blanks around them) }
  var First := LineStart(AStart);
  var LastStop := LineStop(AStop);
  while (First < LastStop) and CharInSet(AText[First + 1], [' ', #9, #10]) do
    Inc(First);
  while (LastStop > First) and CharInSet(AText[LastStop], [' ', #9, #13]) do
    Dec(LastStop);
  Consider(First, LastStop);
  { the routines and types: their whole lines }
  var Outline := ParseOutline(AText);
  try
    for var Index := 0 to Outline.Root.Count - 1 do
      if Outline.Root[Index].EndLine >= Outline.Root[Index].Line then
        Consider(NthLineStart(Outline.Root[Index].Line), LineStop(NthLineStart(Outline.Root[Index].EndLine)));
    for var TypeNode in Outline.Types do
      if TypeNode.EndLine >= TypeNode.Line then
        Consider(NthLineStart(TypeNode.Line), LineStop(NthLineStart(TypeNode.EndLine)));
  finally
    Outline.Free;
  end;
  Consider(0, Length(AText));
  Result := BestStart >= 0;
  ANewStart := BestStart;
  ANewStop := BestStop;
end;

{ an editor position (Char from 1, Line from 0) as an offset in its text with LF line ends, and back }
function EditorOffset(AEditor: TCodeEditor; const APosition: TTextEditorTextPosition): Integer;
begin
  Result := 0;
  for var Line := 0 to Min(APosition.Line, AEditor.Lines.Count) - 1 do
    Inc(Result, Length(AEditor.Lines[Line]) + 1);
  Inc(Result, APosition.Char - 1);
end;

function EditorPosition(AEditor: TCodeEditor; AOffset: Integer): TTextEditorTextPosition;
begin
  var Line := 0;
  var Left := AOffset;
  while (Line < AEditor.Lines.Count - 1) and (Left > Length(AEditor.Lines[Line])) do
  begin
    Dec(Left, Length(AEditor.Lines[Line]) + 1);
    Inc(Line);
  end;
  Result := GetPosition(Left + 1, Line);
end;

procedure TIdeShell.ExpandSelection(AEditor: TCodeEditor);
begin
  if AEditor = nil then
    Exit;
  var Start, Stop: Integer;
  if AEditor.SelectionAvailable then
  begin
    Start := EditorOffset(AEditor, AEditor.SelectionStartPosition);
    Stop := EditorOffset(AEditor, AEditor.SelectionEndPosition);
  end
  else
  begin
    Start := EditorOffset(AEditor, AEditor.TextPosition);
    Stop := Start;
  end;
  var NewStart, NewStop: Integer;
  if not ExpandedRange(AEditor.Text.Replace(#13#10, #10), Start, Stop, NewStart, NewStop) then
    Exit;
  { a step after the last: kept for Shrink Selection; another selection starts again }
  if (ExpandEditor <> AEditor) or (ExpandLast <> Point(Start, Stop)) then
    ExpandHistory := nil;
  ExpandHistory := ExpandHistory + [Point(Start, Stop)];
  ExpandEditor := AEditor;
  ExpandLast := Point(NewStart, NewStop);
  AEditor.SelectionStartPosition := EditorPosition(AEditor, NewStart);
  AEditor.SelectionEndPosition := EditorPosition(AEditor, NewStop);
end;

procedure TIdeShell.ShrinkSelection(AEditor: TCodeEditor);
begin
  if (AEditor = nil) or (AEditor <> ExpandEditor) or (ExpandHistory = nil) then
    Exit;
  { only while the selection is Expand Selection's last }
  var Start := if AEditor.SelectionAvailable then EditorOffset(AEditor, AEditor.SelectionStartPosition)
    else EditorOffset(AEditor, AEditor.TextPosition);
  var Stop := if AEditor.SelectionAvailable then EditorOffset(AEditor, AEditor.SelectionEndPosition) else Start;
  if Point(Start, Stop) <> ExpandLast then
  begin
    ExpandHistory := nil;
    Exit;
  end;
  var Before := ExpandHistory[High(ExpandHistory)];
  SetLength(ExpandHistory, Length(ExpandHistory) - 1);
  ExpandLast := Before;
  if Before.X = Before.Y then
    AEditor.TextPosition := EditorPosition(AEditor, Before.X)
  else
  begin
    AEditor.SelectionStartPosition := EditorPosition(AEditor, Before.X);
    AEditor.SelectionEndPosition := EditorPosition(AEditor, Before.Y);
  end;
end;

{ how many edits (a character put, removed, changed, two swapped) make A into B, without regard to case }
function EditDistance(const A, B: string): Integer;
begin
  var Left := LowerCase(A);
  var Right := LowerCase(B);
  var Rows: TArray<TArray<Integer>>;
  SetLength(Rows, Length(Left) + 1, Length(Right) + 1);
  for var I := 0 to Length(Left) do
    Rows[I][0] := I;
  for var J := 0 to Length(Right) do
    Rows[0][J] := J;
  for var I := 1 to Length(Left) do
    for var J := 1 to Length(Right) do
    begin
      var Cost := if Left[I] = Right[J] then 0 else 1;
      Rows[I][J] := Min(Min(Rows[I - 1][J] + 1, Rows[I][J - 1] + 1), Rows[I - 1][J - 1] + Cost);
      if (I > 1) and (J > 1) and (Left[I] = Right[J - 1]) and (Left[I - 1] = Right[J]) then
        Rows[I][J] := Min(Rows[I][J], Rows[I - 2][J - 2] + 1);
    end;
  Result := Rows[Length(Left)][Length(Right)];
end;

{ the names in AText near AName (a typing slip: one edit, two for a longer name), the nearest first, three at most }
function SimilarNames(const AText, AName: string): TArray<string>;
begin
  Result := nil;
  var Limit := if Length(AName) <= 4 then 1 else 2;
  var Seen := TStringList.Create;
  try
    Seen.CaseSensitive := False;
    Seen.Sorted := True;
    Seen.Duplicates := dupIgnore;
    for var Token in Tokenize(AText) do
      if (Token.Kind = tkIdentifier) and not SameText(Token.Text, AName) and not IsReservedWord(Token.Text) then
        Seen.Add(Token.Text);
    var Found: TArray<string> := nil;
    for var Distance := 1 to Limit do
      for var Candidate in Seen do
        if (Length(Found) < 3) and (EditDistance(Candidate, AName) = Distance) then
          Found := Found + [Candidate];
    Result := Found;
  finally
    Seen.Free;
  end;
end;

procedure TIdeShell.EditorMinimapClose(ASender: TObject);
begin
  EditorsMinimap := False;
  KeepEditorView;
end;

procedure TIdeShell.EditorLightBulbClick(ASender: TObject);
begin
  Diagnostics.QuickFixCommand;
end;

procedure TIdeShell.EditorChanged(Sender: TObject);
begin
  if Sender is TCodeEditor then
  begin
    ModuleApi.EditorChanged(TCodeEditor(Sender));
    Testing.EditorChanged(TCodeEditor(Sender));
  end;
  ModelViewer.TextChanged(Sender);
  { a Markdown file's preview follows its text }
  if (Sender is TCodeEditor) and Assigned(TCodeEditor(Sender).Parent) then
  begin
    var Preview := TCodeEditor(Sender).Parent.FindComponent('MarkdownPreview');
    if Preview is TMarkdownViewer then
      TMarkdownViewer(Preview).Markdown := TCodeEditor(Sender).Text;
  end;
  { the names' kinds are made again when the typing pauses }
  CodeInsight.NamesChanged;
  { typing: the check waits until it stops }
  if Assigned(Diagnostics.InsightTimer) and (Sender is TCodeEditor) then
  begin
    Diagnostics.InsightTimer.Enabled := False;
    Diagnostics.InsightTimer.Enabled := True;
  end;
end;

procedure TIdeShell.ViewUnits;
begin
  var Units := ProjectArea.ProjectUnits;
  var Index := ChooseFrom(PlainCaption(SRes(@SCmdViewUnits)), Units);
  if (Index >= 0) and (Index < Length(Units)) then
    OpenToType(Units[Index]);
end;

procedure TIdeShell.ViewForms;
begin
  var Forms := ProjectArea.ProjectForms;
  var Index := ChooseFrom(PlainCaption(SRes(@SCmdViewForms)), Forms);
  if (Index >= 0) and (Index < Length(Forms)) then
    FormDesigner.OpenDesign(Forms[Index]);
end;
procedure TIdeShell.GoToLineAsked;
begin
  var Editor := ActiveEditor;
  if Editor = nil then
    Exit;
  var Answer := IntToStr(Editor.TextPosition.Line + 1);
  if InputQuery(DialogCaption(SRes(@SCmdSearchGoToLine)), SRes(@SPromptLineNumber), Answer) then
  begin
    var LineNumber := StrToIntDef(Trim(Answer), 0);
    { past the end: the last line, as Delphi; a folded one is unfolded }
    if LineNumber >= 1 then
    begin
      RecordPlace;
      { the editor counts lines from 0, the person from 1 }
      Editor.GoToLineAndSetPosition(Min(LineNumber, Editor.Lines.Count) - 1);
    end;
  end;
end;

procedure TIdeShell.StartLeakReport(const AProgram: string);
begin
  { Delphi's user overrides (Tools > Options > Environment Variables): the started program inherits them; the
    IDE's own values are put back after (StopLeakReport) }
  SavedEnvironment := nil;
  for var Line in Options.EnvironmentOverrides.Split([#13, #10], TStringSplitOptions.ExcludeEmpty) do
  begin
    var At := Pos('=', Line);
    if At < 2 then
      Continue;
    var Name := Trim(Copy(Line, 1, At - 1));
    SavedEnvironment := SavedEnvironment + [Name + '=' + GetEnvironmentVariable(Name)];
    SetEnvironmentVariableW(PWideChar(UnicodeString(Name)), PWideChar(UnicodeString(Copy(Line, At + 1, MaxInt))));
  end;
  LeakProgram := '';
  LeakReport := '';
  if (AProgram = '') or not FileExists(AProgram) or ((FFolder <> '') and not LeakReportWanted(FFolder)) then
    Exit;
  LeakProgram := AProgram;
  LeakReport := ExtractFilePath(AProgram) + 'leaks.json';
  SysUtils.DeleteFile(LeakReport);
  { the started program inherits it (the IDE's own report started with the IDE); only it reports - not the debugger
    between (lumidbg inherits the variables too) nor a program it starts: one writer of the file }
  SetEnvironmentVariableW('LUMI_LEAKS', PWideChar(UnicodeString(LeakReport)));
  SetEnvironmentVariableW('LUMI_LEAKS_PROGRAM', PWideChar(UnicodeString(ExpandFileName(AProgram).Replace('/', ''))));
end;

{ a package's source file as its debug information names it (relative to where it was built): found in the platform's
  source folder (beside the package's bin) by its path's end; not found - the name as given }
function PackageSourceFile(const AModule, AFile: string): string;
begin
  Result := AFile;
  { the nearest folder up from the package's with a source folder (bin's parent; a test run's folder is deeper) }
  var Root := '';
  var Folder := ExcludeTrailingPathDelimiter(ExtractFilePath(ExpandFileName(AModule)));
  for var Depth := 1 to 8 do
  begin
    if DirectoryExists(Folder + '\source\rtl') then
    begin
      Root := Folder + '\source';
      Break;
    end;
    var Parent := ExcludeTrailingPathDelimiter(ExtractFilePath(Folder));
    if (Parent = Folder) or (Parent = '') then
      Break;
    Folder := Parent;
  end;
  if Root = '' then
    Exit;
  { its path without the leading ..\ steps: the end a match must have }
  var Tail := AFile.Replace('/', '\');
  while Tail.StartsWith('..\') or Tail.StartsWith('.\') do
    Tail := Copy(Tail, Pos('\', Tail) + 1, MaxInt);
  for var Candidate in TDirectory.GetFiles(Root, ExtractFileName(Tail), TSearchOption.soAllDirectories) do
    if Candidate.ToLower.EndsWith('\' + Tail.ToLower) then
      Exit(Candidate);
end;

function TIdeShell.WhereFrames(const AProgram: string; const AFrames: TArray<string>): TArray<string>;
begin
  SetLength(Result, Length(AFrames));
  var ProgramName := ExtractFileName(AProgram);
  { the program's frames by their offset, a package's as they are (lumidbg reads the package's .dbg) }
  var Asked: TArray<string> := nil;
  for var Frame in AFrames do
    if SameText(Copy(Frame, 1, Length(ProgramName) + 1), ProgramName + '+') then
      Asked := Asked + [Copy(Frame, Length(ProgramName) + 2, MaxInt)]
    else if Frame.ToLower.Contains('.fpl+') then
      Asked := Asked + [Frame];
  if (Length(Asked) = 0) or not FileExists(AProgram) then
    Exit;
  var Lumi := LumiExePath;
  var Answer := '';
  RunToEnd(ExtractFilePath(Lumi) + 'lumidbg.exe', ['where', AProgram] + Asked, Answer);
  var Found := TStringList.Create;
  try
    for var Line in Answer.Split([#10]) do
    begin
      var Event := ParseJsonObject(Trim(Line));
      if Event = nil then
        Continue;
      try
        if Event.Contains('file') and Event.Contains('module') then
          Found.Values[UpperCase(Event.S['offset'])] := PackageSourceFile(Event.S['module'], Event.S['file']) + '|' +
            IntToStr(Event.I['line'])
        else if Event.Contains('file') then
        begin
          var FileName := ExpandFileName(ExtractFilePath(AProgram) + Event.S['file']);
          if not FileExists(FileName) and (FFolder <> '') then
            FileName := TPath.Combine(FFolder, ExtractFileName(Event.S['file']));
          Found.Values[UpperCase(Event.S['offset'])] := FileName + '|' + IntToStr(Event.I['line']);
        end;
      finally
        Event.Free;
      end;
    end;
    for var Index := 0 to High(AFrames) do
    begin
      var Frame := AFrames[Index];
      if SameText(Copy(Frame, 1, Length(ProgramName) + 1), ProgramName + '+') then
        Frame := Copy(Frame, Length(ProgramName) + 2, MaxInt);
      Result[Index] := Found.Values[UpperCase(Frame)];
    end;
  finally
    Found.Free;
  end;
end;

procedure TIdeShell.ShowLeaks;
begin
  if (LeakReport = '') or not FileExists(LeakReport) then
    Exit;
  var Report := TStringList.Create;
  var Groups: TArray<TJsonObject> := nil;
  var Where := TStringList.Create;
  try
    Report.LoadFromFile(LeakReport, TEncoding.UTF8);
    SysUtils.DeleteFile(LeakReport);
    var Done: TJsonObject := nil;
    var Frames: TArray<string> := nil;
    for var Line in Report do
    begin
      var Item := ParseJsonObject(Line);
      if Item = nil then
        Continue;
      Groups := Groups + [Item];
      if Item.S['kind'] = 'done' then
        Done := Item
      else
        for var Index := 0 to Item.A['stack'].Count - 1 do
          Frames := Frames + [Item.A['stack'].S[Index]];
    end;
    { the return addresses: their lines, from the debug information }
    var Places := WhereFrames(LeakProgram, Frames);
    for var Index := 0 to High(Frames) do
      if Places[Index] <> '' then
        Where.Values[UpperCase(Frames[Index])] := Places[Index];
    LeakTree.RootNodes.Clear;
    for var Item in Groups do
    begin
      if Item.S['kind'] = 'done' then
        Continue;
      var Name := Item.S['name'];
      if Item.S['kind'] = 'block' then
        Name := SRes(@SLeakBlock);
      var Group := TTreeNode(LeakTree.RootNodes.Add);
      Group.Text := SRes(@SLeakGroup, [Name, Item.I['count'], Item.L['bytes']]);
      { the log has the group and its stack too: the frames of the program with their places }
      LogEntry(Group.Text, okWarning, TOutputEntry.Create);
      if Item.Contains('sample') then
        Group.SubText := '''' + Item.S['sample'] + '''';
      { its stack: the program's frames as file(line) and the line's text, the packages' as they are }
      for var Index := 0 to Item.A['stack'].Count - 1 do
      begin
        var Frame := Item.A['stack'].S[Index];
        var Place := Where.Values[UpperCase(Frame)];
        var FrameNode := Group.AddChild(Frame);
        var FrameEntry := TOutputEntry.Create;
        FrameEntry.Level := 1;
        if Place = '' then
          LogEntry(Frame, okInfo, FrameEntry)
        else
        begin
          var Parts := Place.Split(['|']);
          var LineNumber := StrToIntDef(Parts[1], 0);
          FrameNode.Text := ExtractFileName(Parts[0]) + '(' + Parts[1] + ')';
          FrameNode.Hint := Place;
          if FileExists(Parts[0]) then
          begin
            var Source := TFile.ReadAllLines(Parts[0]);
            if (LineNumber >= 1) and (LineNumber <= Length(Source)) then
              FrameNode.SubText := Trim(Source[LineNumber - 1]);
          end;
          FrameEntry.FileName := Parts[0];
          FrameEntry.Line := LineNumber;
          LogEntry(FrameNode.Text + (if FrameNode.SubText <> '' then '  ' + FrameNode.SubText else ''), okInfo, FrameEntry);
          { the first of the program's frames: where it was made }
          if not Group.Expanded then
            Group.Expanded := True;
        end;
      end;
    end;
    LeakTree.Invalidate;
    if Assigned(Done) and (Done.I['count'] > 0) then
    begin
      var Found := TOutputEntry.Create;
      Found.Command := 'view.debug.memoryLeaks';
      LogEntry(SRes(@SLeaksFound, [Done.I['count'], Done.L['bytes']]), okWarning, Found);
      ShowBottomPanel('leaks');
    end;
  finally
    Where.Free;
    for var Item in Groups do
      Item.Free;
    Report.Free;
  end;
end;

procedure TIdeShell.LeakNodeDblClick(ANode: TTreeNode);
begin
  if (ANode = nil) or (ANode.Hint = '') then
    Exit;
  var Parts := ANode.Hint.Split(['|']);
  if (Length(Parts) <> 2) or not FileExists(Parts[0]) then
    Exit;
  RecordPlace;
  var Editor := OpenFile(Parts[0]);
  if Editor = nil then
    Exit;
  Editor.TextPosition := GetPosition(1, StrToIntDef(Parts[1], 1) - 1);
  Editor.SetFocus;
end;

procedure TIdeShell.GoToDiagnostic(AIndex: Integer);
begin
  if (AIndex < 0) or (AIndex >= Length(MessageArea.ErrorRows)) then
    Exit;
  var Diagnostic := MessageArea.ErrorRows[AIndex];
  { the project as a whole (its folder), a file that is gone: there is no place to go to }
  if not FileExists(Diagnostic.FileName) then
    Exit;
  RecordPlace;
  var Editor := OpenForPlace(Diagnostic.FileName);
  if Editor = nil then
    Exit;
  { diagnostics count lines from 1, the editor from 0; columns from 1 in both }
  Editor.TextPosition := GetPosition(Diagnostic.Column, Diagnostic.Line - 1);
  Editor.SetFocus;
end;

procedure TIdeShell.TreeNodeDblClick(ANode: TTreeNode);
begin
  { a build configuration or a target platform: the active one of its project (Delphi's Activate) }
  if Assigned(ANode) and ((ANode.Tag = ProjectNodeConfiguration) or (ANode.Tag = ProjectNodePlatform)) then
  begin
    var Folder := FFolder;
    var ProjectNode := ANode.Parent.Parent;
    if Assigned(ProjectNode) and DirectoryExists(ProjectNode.Hint) then
      Folder := ProjectNode.Hint;
    if ANode.Tag = ProjectNodeConfiguration then
      ProjectArea.SetActiveConfiguration(Folder, ANode.Text)
    else
      for var Target := Low(TBuildTarget) to High(TBuildTarget) do
        if TargetCaption(Target) = ANode.Text then
          ProjectArea.SetProjectTarget(Folder, Target);
    FillProjectTree;
    Exit;
  end;
  { a project of the group: it becomes the active one (Delphi's) }
  if Assigned(ANode) and (ProjectArea.GroupFile <> '') and DirectoryExists(ANode.Hint) then
  begin
    OpenFolder(ANode.Hint);
    Exit;
  end;
  if Assigned(ANode) and (ANode.Hint <> '') and FileExists(ANode.Hint) then
    OpenToType(ANode.Hint);
end;

{ a folder and all in it, hidden and read-only ones too }
procedure RemoveTree(const AFolder: string);
begin
  var Found: TSearchRec;
  if FindFirst(IncludeTrailingPathDelimiter(AFolder) + '*', faAnyFile, Found) = 0 then
    try
      repeat
        if (Found.Name = '.') or (Found.Name = '..') then
          Continue;
        var Path := IncludeTrailingPathDelimiter(AFolder) + Found.Name;
        FileSetAttr(Path, 0);
        if (Found.Attr and faDirectory) <> 0 then
          RemoveTree(Path)
        else
          SysUtils.DeleteFile(Path);
      until FindNext(Found) <> 0;
    finally
      SysUtils.FindClose(Found);
    end;
  FileSetAttr(AFolder, 0);
  RemoveDir(AFolder);
end;

{ a key as the menus write it: Shift+Ctrl+Alt+<key> }
{ a key a text box edits with (its own, not the IDE's shortcut while it is focused) }
function IsTextEditingKey(const AText: string): Boolean;
begin
  Result := (AText <> '') and (Pos('|' + AText + '|', '|Del|Ctrl+Z|Shift+Ctrl+Z|Ctrl+X|Ctrl+C|Ctrl+V|Ctrl+A|') > 0);
end;

{ a key's name as commands write it ('Shift+Ctrl+Up'): the platform's, the moving keys too (the IDE's own list had
  no arrows - Shift+Ctrl+Up/Down never found the declaration toggle) }
function ShortcutText(AKey: Word; AShift: TShiftState): string;
begin
  Result := KeyShortcutText(AKey, ssShift in AShift, ssCtrl in AShift, ssAlt in AShift);
end;

procedure TIdeShell.ShellKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  { Alt and a key: ShellShortCut has seen it, and leaves it to the form designer when that has the focus }
  if (ssAlt in Shift) and not (ssCtrl in Shift) then
    Exit;
  { the command whose shortcut the key is }
  var Text := ShortcutText(Key, Shift * [ssShift, ssCtrl, ssAlt]);
  if (Vcl.Base.Controls.TWinControl(Self).FocusedControl = Output) and (Shift = [ssCtrl]) then
  begin
    if Key = Ord('C') then
    begin
      Output.CopyRows(False);
      Key := 0;
      Exit;
    end;
    if Key = Ord('A') then
      Exit;
  end;
  if TextBoxFocused and IsTextEditingKey(Text) then
    Exit;
  if Vcl.Base.Controls.InputTracing and (Text <> '') then
  begin
    var Command := CommandForShortcut(Text);
    Vcl.Base.Controls.InputTrace('shortcut ' + Text + ' -> ' + (if Assigned(Command) then Command.Name else 'none'));
  end;
  if (Text <> '') and RunShortcut(Text) then
    Key := 0;
end;

function TIdeShell.TextBoxFocused: Boolean;
begin
  var Focused := Vcl.Base.Controls.TWinControl(Self).FocusedControl;
  Result := (Focused is Vcl.Edit.TCustomEdit) or (Focused is Vcl.Memo.TCustomMemo) or (Focused is TTerminal);
end;

procedure TIdeShell.ShellShortCut(var Msg: TWMKey; var Handled: Boolean);
begin
  var Shift: TShiftState := [];
  if GetKeyState(VK_SHIFT) < 0 then
    Include(Shift, ssShift);
  if GetKeyState(VK_CONTROL) < 0 then
    Include(Shift, ssCtrl);
  if (Msg.Msg = WM_SYSKEYDOWN) or (GetKeyState(VK_MENU) < 0) then
    Include(Shift, ssAlt);
  var Text := ShortcutText(Msg.CharCode, Shift);

  if (Vcl.Base.Controls.TWinControl(Self).FocusedControl = Output) and (Shift = [ssCtrl]) then
  begin
    if Msg.CharCode = Ord('C') then
    begin
      Output.CopyRows(False);
      Handled := True;
      Exit;
    end;
    if Msg.CharCode = Ord('A') then
    begin
      Output.SelectAll;
      Handled := True;
      Exit;
    end;
  end;

  { a text box focused (the inspector's value, a search box, a dialog's field, the terminal) keeps its editing
    keys: Del and Ctrl+Z/X/C/V/A are its own there, not Edit > Delete's and the rest (the menu bar takes a
    shortcut before any control - Del deleted the component selected on the form, Ctrl+A selected them all) }
  if TextBoxFocused and IsTextEditingKey(Text) then
  begin
    Vcl.Base.Controls.TWinControl(Self).FocusedControl.Perform(WM_KEYDOWN, Msg.CharCode, Msg.KeyData);
    Handled := True;
    Exit;
  end;

  { the key of Help > Help (F1): help on the name at the caret first, the help documents without one. The menu item
    itself always opens the documents }
  var HelpCommand := CommandForShortcut(Text);
  if Assigned(HelpCommand) and SameText(HelpCommand.Name, 'help.documents') then
  begin
    ExecuteCommand('help.contents');
    Handled := True;
    Exit;
  end;

  { an Alt+ key is no key down the window previews (ShellKeyDown): its command here, whatever is focused (user:
    Alt+F12 in a form's text did not go back to the form - the code editor had it). The form designer runs its
    own Alt+ keys }
  if (Msg.Msg = WM_SYSKEYDOWN) and (Text <> '') and not DesignerFocused then
    Handled := RunShortcut(Text);
end;

function TIdeShell.DesignerFocused: Boolean;
begin
  var Design := FormDesigner.ActiveDesign;
  Result := Assigned(Design) and Design.Showing;
end;
{ the project manager's node kinds (Delphi's: a group, a project, a package, a unit, a form, an include file, a
  style sheet), drawn with lines like the platform's other icons }
{ the IDE's own icons (the project tree's): data\icons.json, each a name and the path of a 24x24 line drawing }
procedure RegisterProjectIcons;
begin
  var FileName := LumiDataFile('icons.json');
  if FileName = '' then
    Exit;
  var Doc := autofree ParseJsonObject(TFile.ReadAllText(FileName, TEncoding.UTF8));
  if Assigned(Doc) then
    for var I := 0 to Doc.Count - 1 do
      TSvgIconRegistry.Add(Doc.Names[I], Doc.S[Doc.Names[I]], 24, 24, SVG_ICON_STROKE);
end;

initialization
  RegisterProjectIcons;
  GCommandWhen := TDictionary<string, string>.Create;

finalization
  FreeAndNil(GCommandWhen);
  FreeAndNil(GHighlighterKinds);
  FreeAndNil(CoreUnits);

end.
