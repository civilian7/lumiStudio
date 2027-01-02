unit IdeTypes;

{ lumiStudio's plain records: what the shell passes around (diagnostics, places in the code, the project's
  parts) - moved out of IdeShell }

interface

{$REGION 'uses'}
uses
  Insight.Outline;
{$ENDREGION}

type
  { a REST data set of the project's forms (View > Data Explorer): its form file, name, the URL it opens (its
    connection's BaseUrl and its SelectEndpoint's path) and its FieldDefs' names }
  TDataSource = record
    FileName, Name, Url: string;
    Fields: TArray<string>;
  end;

  { a resource string of the project's units (Project > Languages): the unit, its name and the text compiled in }
  TProjectResString = record
    UnitName, Name, Text: string;
  end;

  { a running program (Run > Attach to Process) }
  TRunningProgram = record
    Id: Cardinal;
    FileName: string;
  end;

  TDiagnostic = record
    FileName: string;
    Line, Column: Integer;
    Severity, Message: string;
    { lumi's code (LUMI0010 ...), an inspection's kind (Insight.Inspections) }
    Code: string;
  end;

  { Delphi's Configure Tools: an external program the Tools menu runs }
  TExternalTool = record
    { Folder: where it runs ('' the project's, else the program's) }
    Title, Program_, Folder, Parameters: string;
  end;

  { a project file resource (Delphi's Resources and Images): its file (from the project), name and type }
  TProjectResource = record
    FileName, Name, Kind: string;
  end;

  { Project > Options' compiler, hints and linker pages (Delphi's): the project file's keys lumi build reads - "optimization"
    0..4, the run-time checks, "assertions", "hideHints", "hideWarnings", "disabledMessages", "mapFile",
    "stripSymbols", "stackSize" (bytes), "runtimePackages" (Delphi's Link with runtime packages: off, one .exe) }
  TProjectDetails = record
    { the defines (';' between them; a build configuration's are added to the project's) and debug information }
    Defines: string;
    DebugInfo: Boolean;
    Optimization: Integer;
    RangeChecks, OverflowChecks, IOChecks, StackChecks, Assertions: Boolean;
    HideHints, HideWarnings: Boolean;
    { the message numbers, ';' between them: hidden, and made errors (Delphi's Error) }
    DisabledMessages, WarningsAsErrors: string;
    { Delphi's Writable typed constants off (.lumiproj "constantsReadOnly") }
    ConstantsReadOnly: Boolean;
    { Linking: the image base (hexadecimal; none: the compiler's), the application's type ('' its source's $APPTYPE,
      console, gui) }
    ImageBase, AppType: string;
    MapFile, StripSymbols, RuntimePackages: Boolean;
    { the debug information in <program>.dbg beside the program (.lumiproj "debugFile") }
    DebugFile: Boolean;
    { the program packed by lumiUPX.exe after the build (.lumiproj "compressProgram"): '' not (the default), fast, normal,
      best }
    Compression: string;
    { RTTI of published members only (.lumiproj "publishedRttiOnly") }
    NoRtti: Boolean;
    { d7studio's exception report: <program>.crash.txt on an unhandled exception (System.ExceptionReport) }
    ReportExceptions: Boolean;
    StackSize: Integer;
    { the build events (.lumiproj "preBuild", "postBuild"): the commands, one a line (#10 between them) }
    PreBuild, PostBuild: string;
    { the commands kept but not run (.lumiproj "preBuildDisabled", "postBuildDisabled") }
    PreBuildOff, PostBuildOff: Boolean;
  end;

  { a form (or data module) of the project Project Options > Forms can create at the start: its unit, its class,
    the unit's variable of it (Form1) }
  TProjectForm = record
    UnitName, UnitFile, FormClass, Variable: string;
  end;

  { Delphi's Project Options > Debugger (.lumiproj "runParameters", "runHost", "runFolder", "runEnvironment"): how
    Run, Run with Debugging and Run with Profiler start the program - its command line, a host program started in
    its place (a library's), the working folder (relative to the project; none: the program's), environment
    variables over the IDE's (NAME=VALUE) }
  TRunSettings = record
    Parameters, Host, Folder: string;
    Environment: TArray<string>;
  end;

  { Delphi's Project Options > Application and Version Info (.lumiproj "title", "icon", "outputDir", "manifest",
    "executionLevel", "versionInfo"): what lumi build puts in the program - the project's own, not a configuration's }
  TProjectApplication = record
    Title, Icon, OutputDir: string;
    { auto (the default), none, or the custom file's name }
    Manifest: string;
    { asInvoker (the default), highestAvailable, requireAdministrator }
    ExecutionLevel: string;
    { the version information: included or not, its version ("1.0.0.0"), its language (an LCID: 1042 Korean), its
      strings (CompanyName=...) }
    VersionIncluded: Boolean;
    Version: string;
    { lumi build makes the version's fourth number one more ("versionInfo": "autoIncrement") }
    AutoIncrementBuild: Boolean;
    Language: Integer;
    VersionStrings: TArray<string>;
  end;

  { a code template (Delphi's live templates, Ctrl+J): its keyword, what it is, its text ('|' the caret) }
  TCodeTemplate = record
    Name: string;
    Description: string;
    Text: string;
  end;

  { what the code insight resolves names in: a text's lines and the outlines it can see (its own first) - an
    editor's, or a file's that is not open (rename looks through them all) }
  TCodeContext = record
    Lines: TArray<string>;
    Known: TArray<TOutline>;
  end;

  { a source file and its text }
  TSourceText = record
    FileName, Text: string;
  end;

  TCodePlace = record
    FileName: string;
    Line, Column: Integer;
  end;

  { a place rename changes: the file, the line and column (from 1) of the name, the line's text }
  { a change waiting in Refactorings (Replace in Files): a line of a file, as it is and as it becomes }
  TPendingEdit = record
    FileName: string;
    Line0: Integer;
    OldText, NewText: string;
    { one piece of the line alone (its place from 1; 0: the line as a whole): several a line then, and an open design's text
      in the design }
    Column: Integer;
    OldPiece, NewPiece: string;
    { the heading it is listed under ('': its file), what is said of it, the word it is about, a form's component }
    Group, Note, Word, Component: string;
    { listed with its box empty }
    Unchecked: Boolean;
  end;

  { a method's overrides at a line of a file (the gutter's override marks): the ancestors' methods it overrides, the
    descendants' that override it }
  TOverrideMark = record
    Line0: Integer;
    TypeName: string;
    Overrides, Overridden: TArray<string>;
    OverridePlaces, OverriddenPlaces: TArray<TCodePlace>;
    { an interface method: the classes' methods implementing it; a class's method: the interface methods it
      implements }
    Implements, ImplementedBy: TArray<string>;
    ImplementsPlaces, ImplementedPlaces: TArray<TCodePlace>;
  end;

  TRenameSpot = record
    FileName: string;
    Line, Column: Integer;
    Text: string;
  end;

  { what the form files follow of a rename in the code (TIdeRefactor.FormRename) }
  TFormRenameKind = (frNothing, frClass, frComponent);

  TFormRename = record
    Kind: TFormRenameKind;
    OldName, NewName: string;
    { the project's form files; a component's: the form classes that have it, and all of them }
    Files, Classes, FormClasses: TArray<string>;
    { the unit that declares it }
    UnitFile: string;
    { the code went back before it (Undo), the forms with it }
    IsUndone: Boolean;
  end;

  { IDE Insight's entries: what is shown, and what choosing it does }
  TInsightKind = (ikCommand, ikFile, ikComponent, ikSetting, ikRecent);

  TInsightEntry = record
    Text: string;
    Kind: TInsightKind;
    Value: string;
  end;

implementation

end.
