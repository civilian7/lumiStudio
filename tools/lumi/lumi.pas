program lumi;

(* Platform build tool. Everything a person or an AI does with a project goes
  through here, from the command line:

    lumi lib [--all]             build the platform library from source (only what changed; --all: everything):
                                units (.ppu/.o) and package symbols (.fcp)
                                into lib\win64, packages (.fpl) into redist\win64
    lumi lib add <folder>        the packages of another repository into the library (its packages.json); lumi lib
                                builds them again from then on, until lumi lib remove <folder>
    lumi lib list [--json]       the added folders and their packages (nothing is built)
    lumi lib --target=linux64    the library for Linux programs, into lib\linux64 and redist\linux64
    lumi lib places              where each package is loaded (its image base), and a free place for a new one
    lumi build [dir] [--json]    mode check, compile, form check
    lumi check [dir] [--json]    mode check and form check only
    lumi header [dir] [--lang=pascal,c,csharp] [--out=dir] a library's exports for its callers: a Pascal import
               unit, a C header and .def, a C# class (default all, in out\sdk)
    lumi lint  [dir|file] [--json] code that compiles but is likely wrong (LUMI4001.., nothing is built)
    lumi uses  [dir] [--why=Unit] [--check] [--dot] [--json] what the units use of each other, and in a circle
    lumi format [dir|file] [--check] [--json] the sources' white space (--check: only told, exit code 1)
    lumi terms find <word> | check [dir|file] [--changed] [--reference] [--unused] | fix [dir|file] [--dry-run] | ignore [word] | import <file.tbx> the words of the Korean
                                screens: what to write for one, and texts with a word to avoid (terms.ko.json)
    lumi phrases find [word] [--domain=erp] [--tone=friendly] [--code] | check [file] | tone [formal|friendly|brief] the
                                sentences screens share, in the tone of the program
    lumi run   [dir] [-- args]   build, then start the application (a service project: lumiserver with its package)
    lumi client [dir|openapi.json] [--out=file] the unit that calls a service, from what its routes say
    lumi test  [dir] [--json]    build app and test server, run the self-test
    lumi import X.dproj [--force] a Delphi project's settings into X.lumiproj beside it
    lumi manual [dir]            the application's user manual (out\manual, data\manual as HTML) from its
                                form files and docs\manual, with a picture of each form;
                                facts, check, set, accept, rename, page: see ManualCommand

  [dir] is a project directory or its project file. A project directory holds
  one project file, <name>.lumiproj (JSON; its name is the project's):

    { "main": "CustomersApp.pas",
      "paths": ["."],
      "testServer": "../customers-server/CustomersServer.pas" }

  A project that names a server's configuration ("server": "config/server.json") is a service package: its build looks
  at the service's routes, check compares them with openapi.json beside the project file - the ones its clients were
  made for, written by lumi client - and run starts lumiserver.

  "target": "linux64" in the project file, or --target=linux64, builds for Linux (LumiTarget): a console or server
  program, a library or a package, in out\linux64. lumi run starts it in WSL, in the distribution the variable
  LUMI_WSL names, else in the default one.

  A project may name packages of its own ("packages", "loadedPackages": LumiProjectPackages). They are built first,
  each by a lumi of its own that is told where the application is (--packages=<the list>, not for a person to give).

  Diagnostics carry file, line, column, a stable code and a message. With
  --json the whole result is one JSON object on stdout:
    {"ok":true|false,"command":"build","output":"...","diagnostics":[...],"checks":[...]}

  An application build reads the platform only from lib\win64 (compiled
  units) and redist\win64 (packages), never its sources, like Delphi's
  lib\*.dcu. The project's own units go to <project>\out\dcu and are compiled
  again only when they, their form files, the platform library or the
  compiler changed.

  A word a command does not know is an error, and nothing is done: LumiArguments has what each one takes.

  Exit code: 0 success, 1 diagnostics/failed checks, 2 usage or tool error. *)

{$APPTYPE CONSOLE}
{$R lumi.res}

uses
  Windows, Winsock2, SysUtils, System.StrUtils, Classes, System.Math, System.Generics.Collections, System.IOUtils, System.ZLib, System.AtomicFile,
  System.RegularExpressions, System.SyncObjs, Win32.UI.Shell, Win32.Foundation, System.Json, LumiUses, LumiPe,
  LumiDproj, LumiRun, LumiAbi, LumiArguments, LumiReportLines, LumiProjectFile, LumiProjectPackages, LumiTarget, LumiWsl,
  System.SqlMapper, LumiDeploy, LumiUpx, LumiInstaller, LumiSetupPack, LumiAdded, LumiPlaces, Server.Releases, LumiDocs, LumiTestScripts,
  LumiManual, LumiManualShot, LumiLint, LumiTerms, LumiOrigin, LumiUnitGraph, LumiFormat, LumiTestRun, LumiTestSet,
  LumiApiChanges, LumiApiClient, LumiLibraryApi, LumiTarball, LumiCi, LumiCiRun, LumiDfm, LumiMigrate,
  LumiMigrateUnit, LumiMigrateExtension, LumiAdapters, LumiNewProject, LumiClean, LumiApi, LumiMcpTools,
  LumiCommentLint, System.Process, Migrate.Cases, {$IFDEF LUMI_MIGRATE_EXTENSION}MigrateExtensionUnit, {$ENDIF} Insight.Inspections,
  Insight.UnitGraph, Insight.Terms, Insight.TermFix, Insight.Format, LumiTemplates, LumiFigma, LumiStyles, LumiAdvice, LumiAdd, LumiProjectEdit, LumiDebug, LumiDoctor, LumiSourceFiles;

type
  TDiag = record
    FileName: string;
    Line, Col: Integer;
    Severity, Code, Message: string;
    { a fix a tool can apply (lumi build --fix, the language server):
      add this unit to the uses clause, or remove it }
    FixAddUses, FixRemoveUses: string;
    { or (a form file's component without a field, LUMI1012): add the field
      FixField: FixType to the class FixClass, FixUnit to its unit's uses }
    FixClass, FixField, FixType, FixUnit: string;
    { the file a uses fix edits when it is not FileName (a form file's unit) }
    FixFile: string;
    { or (a manual's text without its target, LUMI0060): lumi manual rename FixOldKey FixRenameKey }
    FixOldKey, FixRenameKey: string;
    { the compiler's names near a mistyped one ("identifier not found", "no member"), the nearest first }
    Candidates: TArray<string>;
  end;

  { asked for what a build for Linux does not do (LUMI0102) }
  ENotForTarget = class(Exception);

const
  { the platform's run-time packages, in dependency order }
  { testing: unit tests (fpcunit and the platform's runner) - only a test program loads it; scripttesting tests of forms
    written in JavaScript (over it and vclscript) }
  { vcl, vclctrls: the components an application's forms are made of; vcleditor* the text editor by what it does
    (an application's too); vcllottie Lottie (lumithorvg.dll); vclwebview web pages (lumiwebview.dll); vclterminal the terminal (lumishell.dll); vclmermaid
    diagrams (lumimermaid.dll); vclscript the paint box a script draws (over script); vclchartbase what charts are drawn with (the figure, the axes, panes), vclchart the chart;
    vclx the remaining widgets, vclpivot, vclbarcode,
    vclboards, vcldock, vclinspector, vclreport (reports: the component, the preview, the designer; over report), vclapp (an application's frame), appshell and vclshell (a business application's shell), vclai (a chat with an AI service, over ai), vclphonelink (a phone in the same network: the QR code of its address, over phonelink and vclbarcode), vcllauncher (updates: the small launcher program and what an application shows of a new version) by feature; designide the form designer (a design host's, an application's with a designer);
    dbsql the database components (TDatabase, TQuery, TTable over the drivers' native libraries); dbrest the REST data
    components (TRestConnection, TRestDataSet over net); dataexport exporting rows and the xlsx engine;
    dataexcel Excel and a database (import, link, sync, XLReport); sheet a spreadsheet's workbook without the screen (formulas, .xlsx),
    vclsheet its control; compress the codecs
    and archives (lumicompress.dll); ripgrep searching many files (lumiripgrep.dll); audio recording and playing speech (lumiaudio.dll); script JavaScript without the screen (lumiquickjs.dll), reportscript a report's script (over report and script); barcode a symbol's bars without the screen (lumibarcode.dll), reportbarcode a report's barcodes (over report and barcode), reportdata a report's data module (its own connections and queries, over report, dbsql and nethttp); netbase the network's ground (connections, listening), tlsbase TLS (OpenSSL), httpbase the HTTP client and the messages, httptls https for it, httpserver the HTTP server; over them net addresses, DNS records and the like, nettls OpenSSL's crypto functions, nethttp the
    clients (requests, REST, upload, lines), netserver what servers share (modules, authentication, filters), phonelink a phone in the same network without the screen (over netserver), netapiclient the API client tool's, scriptnet a script's WebSocket
    (over script and httptls); ai asking an AI service (over nethttp), aitesting the pretended one for tests; rtlwinx the Windows-only units
    over rtl (registry, COM, shell interfaces, WinRT) }
  PlatformPackages: array[0..66] of string = ('rtlwin', 'rtl', 'rtlwinx', 'dbrtl', 'dbsql', 'dataexport', 'dataexcel', 'sheet', 'report', 'compress', 'ripgrep', 'audio', 'script', 'reportscript', 'barcode', 'reportbarcode', 'netbase', 'tlsbase', 'httpbase', 'httptls', 'httpserver', 'net', 'nettls', 'nethttp', 'netserver', 'phonelink', 'netapiclient', 'scriptnet', 'ai', 'aitesting', 'dbrest', 'reportdata', 'vcl', 'vclctrls', 'vclgrid', 'vcldb',
    'vclpivot', 'vclbarcode', 'vclboards', 'vcldock', 'vcleditor',
    'vcleditorcode', 'vcleditordiff', 'vcleditorsql', 'vcleditormd', 'vcleditordb', 'vcllottie', 'vclwebview', 'vclterminal', 'vclmermaid', 'vclscript', 'vclchartbase', 'vclchart', 'vclx', 'vclsheet',
    'vclinspector', 'vclreport', 'vclapp', 'appshell', 'vclshell', 'vclxweb', 'vclai', 'vclphonelink', 'vcllauncher', 'designide', 'testing', 'scripttesting');

type
  TControlPackage = record
    Name, Base: string;
  end;

const
  { the network by what it does, in build order: the ground, TLS, HTTP, https for its client, the HTTP server
    (netbase .. httpserver); over them what needs no connection (addresses, DNS records); OpenSSL's crypto functions; the clients (requests,
    REST, upload, lines); what servers share; a phone in the same network; the API client tool's engine }
  NetPackages: array[0..11] of TControlPackage = ((Name: 'netbase'; Base: '129000000'), (Name: 'tlsbase'; Base: '12A000000'),
    (Name: 'httpbase'; Base: '12B000000'), (Name: 'httptls'; Base: '12C000000'), (Name: 'httpserver'; Base: '12D000000'), (Name: 'net'; Base: '11C000000'), (Name: 'nettls'; Base: '11B000000'),
    (Name: 'nethttp'; Base: '141000000'), (Name: 'netserver'; Base: '142000000'), (Name: 'phonelink'; Base: '128000000'), (Name: 'netapiclient'; Base: '143000000'),
    (Name: 'scriptnet'; Base: '145000000'));

  { the visual library's packages (source\vcl\<name>.fpk), in the order lumi lib builds them (each after what it
    requires), with their base addresses: vcl the base; vclctrls the standard controls; then a package a feature -
    the grid, the spreadsheet, pivot, barcode (lumibarcode.dll), boards, docking, the text editor by what it does, Lottie, web pages,
    the terminal, Mermaid, JavaScript, the charts' base, the chart, the stock chart -, the data-aware ones in vcldb, or with their feature's; vclx the
    other widgets; the inspector; vclreport reports on the screen and their designer (over report); vclapp an application's frame; appshell a business shell's contracts
    and state without a window, vclshell its form and screens; vclxweb what draws with web pages over those;
    vclai a chat with an AI service (over ai); vclphonelink a phone in the same network (over phonelink and
    vclbarcode); vcllauncher an application's updates (the launcher, the title bar's parts); designide the form designer }
  ControlPackages: array[0..32] of TControlPackage = ((Name: 'vcl'; Base: '120000000'),
    (Name: 'vclctrls'; Base: '148000000'), (Name: 'vclgrid'; Base: '170000000'), (Name: 'vcldb'; Base: '130000000'),
    (Name: 'vclpivot'; Base: '161000000'), (Name: 'vclbarcode'; Base: '162000000'),
    (Name: 'vclboards'; Base: '164000000'), (Name: 'vcldock'; Base: '166000000'),
    (Name: 'vcleditor'; Base: '158000000'), (Name: 'vcleditorcode'; Base: '15A000000'),
    (Name: 'vcleditordiff'; Base: '15B000000'), (Name: 'vcleditorsql'; Base: '15C000000'),
    (Name: 'vcleditormd'; Base: '15D000000'), (Name: 'vcleditordb'; Base: '15E000000'),
    (Name: 'vcllottie'; Base: '14C000000'), (Name: 'vclwebview'; Base: '14E000000'),
    (Name: 'vclterminal'; Base: '154000000'), (Name: 'vclmermaid'; Base: '155000000'),
    (Name: 'vclscript'; Base: '156000000'), (Name: 'vclchartbase'; Base: '163000000'),
    (Name: 'vclchart'; Base: '160000000'), (Name: 'vclx'; Base: '150000000'), (Name: 'vclsheet'; Base: '127000000'),
    (Name: 'vclinspector'; Base: '167000000'), (Name: 'vclreport'; Base: '172000000'), (Name: 'vclapp'; Base: '168000000'),
    (Name: 'appshell'; Base: '16A000000'), (Name: 'vclshell'; Base: '16C000000'),
    (Name: 'vclxweb'; Base: '15F000000'), (Name: 'vclai'; Base: '165000000'),
    (Name: 'vclphonelink'; Base: '125000000'), (Name: 'vcllauncher'; Base: '12E000000'), (Name: 'designide'; Base: '178000000'));

  { the places of the other packages (their image bases, with NetPackages' and ControlPackages'); a new package takes
    one that "lumi lib places" gives as free. The design-time packages are from 180000000 up. The last two are
    build-studio.ps1's }
  OtherPackages: array[0..23] of TControlPackage = ((Name: 'rtlwin'; Base: '104000000'), (Name: 'rtl'; Base: '110000000'),
    (Name: 'rtlwinx'; Base: '114000000'), (Name: 'dbrtl'; Base: '118000000'), (Name: 'dbsql'; Base: '13C000000'),
    (Name: 'dataexport'; Base: '11A000000'), (Name: 'dataexcel'; Base: '140000000'), (Name: 'sheet'; Base: '126000000'), (Name: 'report'; Base: '176000000'),
    (Name: 'compress'; Base: '11E000000'), (Name: 'ripgrep'; Base: '11F000000'), (Name: 'audio'; Base: '174000000'),
    (Name: 'script'; Base: '144000000'), (Name: 'reportscript'; Base: '121000000'),
    (Name: 'barcode'; Base: '122000000'), (Name: 'reportbarcode'; Base: '123000000'),
    (Name: 'reportdata'; Base: '124000000'),
    (Name: 'dbrest'; Base: '11D000000'), (Name: 'ai'; Base: '149000000'),
    (Name: 'aitesting'; Base: '149800000'), (Name: 'testing'; Base: '138000000'), (Name: 'scripttesting'; Base: '12F000000'),
    (Name: 'idectrls'; Base: '17C000000'), (Name: 'axpkg'; Base: '171000000'));

  { the platform's packages for Linux, in build order, each with its source: the system's part (rtllinux, rtllinuxx for
    rtlwin and rtlwinx) and what of the others needs no Windows. The rest of PlatformPackages is for Windows }
  LinuxPackages: array[0..23] of string = ('rtllinux', 'rtl', 'rtllinuxx', 'dbrtl', 'dbsql', 'dataexport', 'dataexcel', 'sheet', 'report', 'compress', 'netbase', 'tlsbase', 'httpbase', 'httptls', 'httpserver', 'net', 'nettls', 'nethttp', 'netserver', 'reportdata', 'ai', 'aitesting', 'dbrest', 'testing');

var
  { what this lumi builds for; TargetAsked: --target, which goes before the project file's ('' not given) }
  Target: TBuildTarget = btWin64;
  TargetAsked: string;
  PackageSuffix: string;
  { those of lumi lib add that are in the library; their sources, for lumi lib alone (an installation has none) }
  AddedNames: TArray<string>;
  AddedPackages: TArray<TAddedPackage>;
  PlatformDir, ToolchainDir, ProjectDir, OutDir, DcuDir, LibDir, RedistDir, RuntimeDir: string;
  { BuildDir: the project's out\, where the commands beside build put what they make (dist, installer, manual, shots).
    ConfigDir: the folder in it of the configuration being built, for the program, its checks and its units }
  BuildDir, ConfigDir: string;
  { a project of the platform's own tests, or an expert: one folder, whatever the configuration }
  IsSingleFolder: Boolean;
  { PackageDiags: what the builds of the project's own packages said }
  Diags, PackageDiags: array of TDiag;
  Checks: TJsonArray;
  JsonOut, FixMode: Boolean;
  { lumi tests: line coverage (lumidbg cover), the results for build servers (JUnit, Cobertura); a test failed }
  CoverageMode, TestsFailed: Boolean;
  { lumi client: the unit to write (--out) }
  ClientFile: string;
  { lumi lib list: what the report says under "lib" }
  LibOutput: TJsonObject;
  JUnitFile, CoberturaFile: string;
  { the messages' form without --json: lumi's, msbuild, github (Actions' workflow commands) or delphi }
  MessageFormat: string;
  { --progress: the program's compile tells each unit and its result as it goes ("progress: " lines on
    stdout, before the report) - an IDE's Compiling window reads them }
  ProgressMode: Boolean;
  { lumi lib is compiling the platform's own units (Compile adds their line tables) }
  BuildingLib: Boolean;
  { --debug: line information for this build whatever .lumiproj says (the IDE's debugger needs it) }
  DebugBuild: Boolean;
  { set while the program itself compiles (not the library) }
  StreamCompiler: Boolean;
  { lumi check: Delphi's Syntax Check - the program compiled, not linked }
  SyntaxOnly: Boolean;
  { --stop-running: the program being built is ended when it runs }
  StopRunning: Boolean;
  OutputExe: string;
  { "NAME<TAB>Unit" lines, sorted: which unit declares a name }
  Symbols: TStringList;
  { lumi migrate: the types of the units it puts into the project (Delphi's classes on the platform's), each with its
    unit; nil: none. OwnUnitsFolder: them, compiled }
  OwnUnitTypes: TDictionary<string, string>;
  OwnUnitsFolder: string;
  Applied: TStringList;
  { lumi tests --timeout, in seconds (-1: the project's) }
  TestTimeout: Integer = -1;
  { lumi tests --hidden: the windows on a desktop of their own; --only, --shuffle: the test program's own options }
  TestsHidden: Boolean;
  TestsOnly, TestsShuffle: string;
  { --failed: the ones that failed last time; --changed, --changed=commit: the projects a change reaches; --watch: again
    at each change; --jobs: how many projects at once (0: DefaultJobs) }
  TestsFailedOnly, TestsChanged, TestsWatch: Boolean;
  TestsSince: string;
  TestsJobs: Integer;
  { their counts, and each project's when there are several (--json) }
  TestsOutput: TJsonObject;
  { lumi debug: what was asked for, and what happened }
  DebugOptions: TDebugRequest;
  DebugOutput: TJsonObject;
  { .lumiproj "unitScopes": uses Vcl.Base.Forms as Forms (-FN) }
  UnitScopes: TStringArray;
  { .lumiproj "uses": units every unit of the project uses (--project-uses) }
  ProjectUses: TStringArray;
  { the project file's compiler options: "defines" (-d), "optimize" (-O2), "debugInfo" (-gw;
    a program has it unless the file says false: its call stacks have files and lines) }
  ProjectDefines: TStringArray;
  ProjectOptimize, ProjectDebugInfo: Boolean;
  { "reportExceptions": System.ExceptionReport.Enable in the program, its line information kept (the report's places) }
  ProjectReportExceptions: Boolean;
  { Delphi's Project Options in .lumiproj: "optimization" 0..4 (-O1..-O4; else "optimize" is -O2), the run-time
    checks "rangeChecks" (-Cr), "overflowChecks" (-Co), "ioChecks" (-Ci), "stackChecks" (-Ct), "assertions" (-Sa);
    "hideHints", "hideWarnings" (left out of the report), "disabledMessages" (-vm: their numbers); the linker's
    "mapFile" (-Xm), "stripSymbols" (-Xs), "stackSize" (-Cs, bytes; 0 the default). There is no option for smart
    linking: routines nothing uses are always left out }
  ProjectOptimization: Integer;
  ProjectRangeChecks, ProjectOverflowChecks, ProjectIOChecks, ProjectStackChecks, ProjectAssertions: Boolean;
  ProjectHideHints, ProjectHideWarnings: Boolean;
  ProjectDisabledMessages: TStringArray;
  { Delphi's Hints and Warnings set to Error ("warningsAsErrors": the message numbers; the compiler has no switch for
    one message, so lumi makes such a warning or hint an error as it takes it, and the build fails) }
  ProjectWarningsAsErrors: TStringArray;
  ProjectMapFile, ProjectStripSymbols: Boolean;
  { "publishedRttiOnly" (-XN): no RTTI of public, protected and private methods, whatever the program reads }
  ProjectPublishedRttiOnly: Boolean;
  { "debugFile": the program's debug information in <program>.dbg beside it, not in the program: what is handed on
    tells nothing, and lumi dbg lines finds a report's lines in the .dbg }
  ProjectDebugFile: Boolean;
  { "compressProgram": the program packed by lumiUPX.exe after the link (fast, normal, best), '' not - the default. Its
    debug information goes into the .dbg then: nothing reads it in a packed program }
  ProjectCompression: string;
  ProjectStackSize: Integer;
  { "runFolder" of the project: where lumi run starts the program; '' the output folder }
  ProjectRunFolder: string;
  { Delphi's Compiling > Writable typed constants off ("constantsReadOnly": -Sj-); Linking > Image base ("imageBase",
    hexadecimal: -WB) and the application's type ("appType": console -WC, gui -WG; none: the program's own $APPTYPE,
    a console one without it - the compiler's, not Delphi's GUI) }
  ProjectConstantsReadOnly: Boolean;
  ProjectImageBase, ProjectAppType: string;
  { .lumiproj "runtimePackages" (Delphi's Link with runtime packages): on, the program on the platform's packages
    (bin's .fpl); off - the default - every unit linked in, one .exe }
  ProjectRuntimePackages: Boolean;
  { Delphi's build configurations: .lumiproj "configurations" (an object per name: "Debug", "Release"), each one's keys
    over the project's; the one built: --config=<name>, else .lumiproj "configuration" ('' none: the project's keys) }
  ConfigName: string;
  BuiltConfig: string;
  { the build events' output lines (.lumiproj "preBuild" / "postBuild"), for the report: the IDE's Messages }
  EventOutput: TStringArray;
  { the packages of the project's own (.lumiproj "packages", "loadedPackages"), each after the ones it requires; in a
    build of one of them for an application (--packages) the application's }
  OwnPackages: TArray<TProjectPackage>;
  { their list, in the folder with a folder of units for each ('' the project has none) }
  PackagesFile: string;
  { this is the build of one of an application's packages }
  IsPartOfApplication: Boolean;
  { which of them were built (not up to date), for the report }
  PackageResults: TJsonArray;
  { units the compiler took into a package without its source naming them (its note 13005) }
  ImplicitUnits: TStringArray;
  { nothing had changed: not built again }
  BuildSkipped: Boolean;
  { --rebuild }
  BuildsAnew: Boolean;
  { lumi run: the program that was run, how it ended, and what it said when that was not written straight to
    lumi's own output }
  ProgramRan: Boolean;
  ProgramExitCode: Cardinal;
  ProgramSaid: string;

{ the compiler's number of a message ("(5024) Parameter ..."; LUMI0010 is its 5023, a unit not used) }
function MessageNumber(const ACode, AMessage: string): string;
begin
  Result := '';
  if ACode = 'LUMI0010' then
    Exit('5023');
  if AMessage.StartsWith('(') and (Pos(')', AMessage) > 2) then
    Result := Copy(AMessage, 2, Pos(')', AMessage) - 2);
end;

const
  { this lumi's release (IdeVersion in source\ide\IdeShell.pas) }
  LumiVersion = '0.7.0';

procedure AddDiag(const AFile: string; ALine, ACol: Integer; const ASeverity, ACode, AMessage: string);
var
  N: Integer;
begin
  { a warning or hint the project makes an error: an error, never hidden }
  var Severity := ASeverity;
  if (Severity = 'warning') or (Severity = 'hint') or (Severity = 'note') or (Severity = 'unused') then
  begin
    var Number := MessageNumber(ACode, AMessage);
    for var Wanted in ProjectWarningsAsErrors do
      if SameText(Trim(Wanted), ACode) or (Number <> '') and (StrToIntDef(Trim(Wanted), -1) = StrToIntDef(Number, -2)) then
        Severity := 'error';
  end;
  if Severity = 'error' then
  begin
    N := Length(Diags);
    SetLength(Diags, N + 1);
    Diags[N].FileName := AFile;
    Diags[N].Line := ALine;
    Diags[N].Col := ACol;
    Diags[N].Severity := Severity;
    Diags[N].Code := ACode;
    Diags[N].Message := AMessage;
    Exit;
  end;
  { the hints and warnings the project hides (Project Options > Hints and Warnings): the compiler's and the ones lumi
    makes of them (LUMI0010 a unit not used, LUMI0011 a hint) - not the project file's (LUMI0012), nor that tests do
    not run or look at nothing }
  if (Pos(ACode + '|', 'LUMI0012|LUMI0097|LUMI0098|LUMI0099|LUMI4021|') = 0) and ((ProjectHideWarnings and (ASeverity = 'warning')) or
    (ProjectHideHints and ((ASeverity = 'hint') or (ASeverity = 'note')))) then
    Exit;
  N := Length(Diags);
  SetLength(Diags, N + 1);
  Diags[N].FileName := AFile;
  Diags[N].Line := ALine;
  Diags[N].Col := ACol;
  Diags[N].Severity := ASeverity;
  Diags[N].Code := ACode;
  Diags[N].Message := AMessage;
end;

function IfThen(B: Boolean; const T, F: string): string;
begin
  if B then Result := T else Result := F;
end;

function JStr(O: TJsonObject; const AName: string): string;
begin
  Result := if (O <> nil) and (O.Types[AName] = jdtString) then O.S[AName] else '';
end;

function JInt(O: TJsonObject; const AName: string): Integer;
begin
  Result := if (O <> nil) and (O.Types[AName] in [jdtInt, jdtLong, jdtULong, jdtFloat]) then O.I[AName] else 0;
end;

function JBool(O: TJsonObject; const AName: string): Boolean;
begin
  Result := (O <> nil) and (O.Types[AName] = jdtBool) and O.B[AName];
end;

{ a member as JSON text (an id as it came, a result as it is): 'null' when it is missing or null }
function JText(O: TJsonObject; const AName: string): string;
begin
  { null (a command with nothing to give back): an object value of nil here - its ToJSON was an access violation }
  if O.Contains(AName) and O.IsNull(AName) then
    Exit('null');
  case O.Types[AName] of
    jdtObject: Exit(O.O[AName].ToJSON);
    jdtArray: Exit(O.A[AName].ToJSON);
    jdtNone: Exit('null');
  end;
  { a scalar: its text inside an array of one, without the brackets }
  var Holder := TJsonArray.Create;
  try
    case O.Types[AName] of
      jdtString: Holder.Add(O.S[AName]);
      jdtInt, jdtLong: Holder.Add(O.L[AName]);
      jdtULong: Holder.Add(O.U[AName]);
      jdtBool: Holder.Add(O.B[AName]);
    else
      Holder.Add(O.F[AName]);
    end;
    var Text := Holder.ToJSON;
    Result := Copy(Text, 2, Length(Text) - 2);
  finally
    Holder.Free;
  end;
end;

function ErrorCount: Integer;
var
  D: TDiag;
begin
  Result := 0;
  for D in Diags do
    if D.Severity = 'error' then Inc(Result);
end;

procedure Say(const S: string);
begin
  if not JsonOut then
    WriteLn(S);
end;

var
  PhaseClock: QWord;

{ LUMI_BUILD_TIMES=1: each step of a build and its time, on standard error (as build-studio's) }
procedure Phase(const AName: string);
begin
  if GetEnvironmentVariable('LUMI_BUILD_TIMES') = '' then
    Exit;

  var Now_ := GetTickCount64;
  if PhaseClock <> 0 then
    WriteLn(ErrOutput, Format('  [%s] %d ms', [AName, Now_ - PhaseClock]));
  PhaseClock := Now_;
end;

{ ---- running tools ---- }

{ a line of the compiler's --diagnostics=json (doc/COMPILER_DIAGNOSTICS_JSON.md in MoonCompiler) as its text form,
  "file(line,col) Error: (5000) message", and the near names it gives; '' for the summary, any other line as it is }
function CompilerLineText(const ALine: RawByteString; out ACandidates: TArray<string>): string; overload;
begin
  ACandidates := nil;
  Result := UTF8Decode(ALine);
  if not Result.StartsWith('{') then
    Exit;
  var Item := ParseJsonObject(Result);
  if Item = nil then
    Exit;
  try
    var Kind := Item.S['kind'];
    if Kind = 'summary' then
      Exit('');
    Result := Item.S['message'];
    if Item.I['code'] > 0 then
      Result := '(' + IntToStr(Item.I['code']) + ') ' + Result;
    if Kind <> 'info' then
    begin
      Kind := UpperCase(Copy(Kind, 1, 1)) + Copy(Kind, 2, MaxInt);
      Result := Kind + ': ' + Result;
    end;
    if Item.S['file'] <> '' then
      if Item.I['column'] > 0 then
        Result := Format('%s(%d,%d) %s', [Item.S['file'], Item.I['line'], Item.I['column'], Result])
      else
        Result := Format('%s(%d) %s', [Item.S['file'], Item.I['line'], Result]);
    if Item.Contains('candidates') then
      for var Index := 0 to Item.A['candidates'].Count - 1 do
        ACandidates := ACandidates + [Item.A['candidates'].S[Index]];
  finally
    Item.Free;
  end;
end;

function CompilerLineText(const ALine: RawByteString): string; overload;
var
  Ignored: TArray<string>;
begin
  Result := CompilerLineText(ALine, Ignored);
end;

function RunTool(const AExe: string; const AArgs: array of string; const ADir: string;
  out AOutput: string): Integer;
begin
  var Pending: RawByteString := '';
  var Raw: RawByteString;
  Result := Integer(RunCapture(AExe, AArgs, ADir, True,
    procedure(const AChunk: RawByteString)
    begin
      if not StreamCompiler then
        Exit;
      { whole lines out at once, as they come }
      Pending := Pending + AChunk;
      { AnsiChar: with a plain #10 the answer of Pos may count the characters of the converted text, not bytes }
      var LineEnd := Pos(AnsiChar(#10), Pending);
      while LineEnd > 0 do
      begin
        WriteLn('progress: ', CompilerLineText(TrimRight(Copy(Pending, 1, LineEnd - 1))));
        Flush(Output);
        Delete(Pending, 1, LineEnd);
        LineEnd := Pos(AnsiChar(#10), Pending);
      end;
    end, Raw));
  AOutput := UTF8Decode(Raw);
end;

{ ---- compiler ---- }

function Compiler: string;
begin
  Result := IncludeTrailingPathDelimiter(ToolchainDir) + 'bin\x86_64-win64\ppcx64.exe';
end;

{ a directive the parser met where it wanted a name }
function IsDirective(const AName: string): Boolean;
const
  Directives: array[0..15] of string = ('stdcall', 'cdecl', 'safecall', 'register', 'pascal', 'winapi', 'overload',
    'override', 'virtual', 'abstract', 'inline', 'static', 'reintroduce', 'external', 'forward', 'assembler');
begin
  for var Directive in Directives do
    if SameText(AName, Directive) then
      Exit(True);
  Result := False;
end;

function ToolchainUnits: string;
begin
  Result := IncludeTrailingPathDelimiter(ToolchainDir) + (if Target = btLinux64 then 'units\x86_64-linux\' else 'units\x86_64-win64\');
end;

{ what the compiler is told before any configuration file, which may ask for the target: Linux', its linker's name and
  the libraries it links against }
function TargetOptions: TArray<string>;
begin
  Result := nil;
  if Target = btLinux64 then
    Result := ['-Tlinux', '-XPx86_64-linux-', '-XR' + IncludeTrailingPathDelimiter(ToolchainDir) + 'sysroot\x86_64-linux'];
end;

{ the packages of the platform's library for the target }
function TargetPackages: TStringArray;
begin
  Result := nil;
  if Target = btLinux64 then
    for var Package in LinuxPackages do
      Result := Result + [Package]
  else
    for var Package in PlatformPackages do
      Result := Result + [Package];
end;

{ the folders of the target: its library and its packages. A project file says its target, so this is done again when
  one is read }
procedure UseTarget(ATarget: TBuildTarget);
begin
  Target := ATarget;
  PackageTarget := ATarget;
  LibDir := PlatformDir + 'lib\' + TargetNames[Target] + '\';
  RedistDir := PlatformDir + 'redist\' + TargetNames[Target] + '\';
  AddedNames := KnownLines(LibDir + 'added.packages');
end;

{ The toolchain gives the platform System and what the compiler adds to every module by itself; the RTL
  units above it are the platform's (source\rtl: sys, common, win, data), built by lumi lib into lib\win64. }
const
  SystemLevelUnits: array[0..4] of string = ('system', 'objpas', 'sysinit', 'sysdelay', 'fpintres');
  { the toolchain's native objects the RTL links ($L and $linklib directives), under its units folder }
  NativeObjects: array[0..9] of string = ('rtl\moonzlib_adler32.o', 'rtl\moonzlib_crc32.o', 'rtl\moonzlib_deflate.o',
    'rtl\moonzlib_inffast.o', 'rtl\moonzlib_inflate.o', 'rtl\moonzlib_inftrees.o', 'rtl\moonzlib_trees.o',
    'rtl\moonzlib_zutil.o', 'libpcre\libmoonpcre2.a', 'libpcre\libmoonpcre_os.a');

{ The compiler configuration of every platform build: the toolchain's moon-base.cfg (defines, the pinned
  memory manager) without its unit paths - they would put the toolchain's own sysutils, classes, ... beside
  the platform's - and with the System-level units (lib\win64\base) and the native objects some RTL units
  link (zlib, PCRE). Written by lumi lib; the toolchain's file until then. }
function BaseCfg: string;
begin
  Result := LibDir + 'base.cfg';
  if not FileExists(Result) then
    Result := IncludeTrailingPathDelimiter(ToolchainDir) + 'bin\x86_64-win64\moon-base.cfg';
end;

{ moon-base.cfg's memory manager profile: MoonBot's server one (FPCMM_BOOSTER with sharded arenas) commits about
  60 MB up front - an empty program had 63 MB private where Delphi's has 4 - and its medium arenas (FPCMM_MS_MEDIUM)
  make a growing ReallocMem four times slower. These lines are left out; the platform's programs take
  PlatformMemoryProfile instead. }
function IsServerMemoryProfile(const ALine: string): Boolean;
begin
  var Define := ALine.Trim;
  Result := (Define = '-dFPCMM_BOOSTER') or (Define = '-dFPCMM_MOONSHARD') or (Define = '-dMOONBOT_MM_PROFILE_REQUIRED');
end;

{ The platform's memory manager profile: the server one's per-size, per-thread arenas without its medium arenas and
  BOOSTER - eight threads allocating 8..508 bytes 7x faster than the unit's default mode (one arena above 128
  bytes), the same memory and single-thread speed (docs\bench-mm-2026-12-07.md). Not a combination MoonCompiler
  qualifies: its MM tests (mm_probe, mm_hotpath_stress_semantic, the finalization ones) were run on it, -O3 and -O-.
  The same list is in build-tools.ps1. }
const
  PlatformMemoryProfile: array[0..2] of string = ('-dFPCMM_MS_ARENAS', '-dFPCMM_MS_TABLE', '-dFPCMM_MS_PERTHREAD');

procedure WriteBaseCfg;
begin
  var Lines := TStringList.Create;
  var Cfg := TStringList.Create;
  try
    Lines.LoadFromFile(IncludeTrailingPathDelimiter(ToolchainDir) + 'bin\x86_64-win64\moon-base.cfg');
    Cfg.Add('# lumi lib: the toolchain''s moon-base.cfg without its unit paths (the platform''s RTL is lib\win64)');
    for var Line in Lines do
      if not Line.Trim.StartsWith('-Fu') and not IsServerMemoryProfile(Line) then
        Cfg.Add(Line);
    for var Define in PlatformMemoryProfile do
      Cfg.Add(Define);
    { $THISCFGDIR: this file's own folder. The library is installed on other machines - the building machine's path
      in here made every build there fail with "Can't find unit system" (0.3.1) }
    Cfg.Add('-Fu$THISCFGDIR\base');
    Cfg.Add('-Fl$THISCFGDIR\base');
    Cfg.Add('-Fo$THISCFGDIR\base');
    Cfg.Add('-Fu$THISCFGDIR\rtl');
    Cfg.SaveToFile(LibDir + 'base.cfg');
    { a program built from sources without packages (build-studio's pilots): the toolchain's product
      configuration (fpc.cfg: Delphi mode, unit aliases, ...) on the platform's base instead of moon-base,
      without the toolchain's unit paths }
    Lines.LoadFromFile(IncludeTrailingPathDelimiter(ToolchainDir) + 'bin\x86_64-win64\fpc.cfg');
    Cfg.Clear;
    Cfg.Add('# lumi lib: the toolchain''s fpc.cfg on the platform''s base (lib\win64\base.cfg)');
    for var Line in Lines do
      if Line.Trim.StartsWith('#INCLUDE') and (Pos('moon-', Line) > 0) then
        Cfg.Add('#INCLUDE $THISCFGDIR\base.cfg')
      { nor its unit aliases (Delphi's names to FPC's: the platform's units carry Delphi's names) and scopes
        (platform.cfg has Delphi's) }
      else if not Line.Trim.StartsWith('-Fu') and not Line.Trim.StartsWith('-Fl')
        and not Line.Trim.StartsWith('-Ua') and not Line.Trim.StartsWith('-FN') then
        Cfg.Add(Line);
    Cfg.SaveToFile(LibDir + 'static.cfg');
  finally
    Lines.Free;
    Cfg.Free;
  end;
end;

{ The memory manager base.cfg pins (--pinned-unit), compiled once into lib\win64\base: the compiler takes a pinned
  unit's ppu from the unit paths when its .pin says it was made from the pinned source - without it every program's
  unit folder got its own mormot.core.fpcx64mm.ppu/.o/.pin and libimp...a. An empty program compiles it there. }
function BuildMemoryManager(const ABaseDir: string): Boolean;
begin
  var WorkDir := LibDir + 'mm\';
  ForceDirectories(WorkDir);
  var Source := TStringList.Create;
  try
    Source.Add('program lumimm;');
    Source.Add('begin');
    Source.Add('end.');
    Source.SaveToFile(WorkDir + 'lumimm.pas');
  finally
    Source.Free;
  end;

  var Output: string;
  Result := RunTool(Compiler, ['-n', '@' + BaseCfg, '-FU' + ABaseDir, '-FE' + WorkDir, '-vq', WorkDir + 'lumimm.pas'],
    WorkDir, Output) = 0;
  if not Result then
    for var Line in Output.Split([#10]) do
      if (Pos('Error:', Line) > 0) or (Pos('Fatal:', Line) > 0) then
        AddDiag(WorkDir + 'lumimm.pas', 0, 0, 'error', 'LUMI0002', Trim(Line));
end;

{ System-level units from the toolchain into lib\win64\base, then the platform's RTL units (source\rtl\units.txt
  and units-windows.txt, in the folders of paths.txt) in one compiler run, with the options their sources were written
  for (rtl.cfg) }
function BuildRtl: Boolean;
begin
  var BaseDir := LibDir + 'base\';
  ForceDirectories(BaseDir);
  for var U in SystemLevelUnits do
  begin
    CopyFile(PChar(ToolchainUnits + 'rtl\' + U + '.ppu'), PChar(BaseDir + U + '.ppu'), False);
    CopyFile(PChar(ToolchainUnits + 'rtl\' + U + '.o'), PChar(BaseDir + U + '.o'), False);
    { the unit's import library (its DLL functions: sysinit's kernel32 calls) }
    if FileExists(ToolchainUnits + 'rtl\libimp' + U + '.a') then
      CopyFile(PChar(ToolchainUnits + 'rtl\libimp' + U + '.a'), PChar(BaseDir + 'libimp' + U + '.a'), False);
  end;
  { and the native code the RTL links (zlib's objects for System.ZLib, PCRE2's libraries for the regular
    expressions): builds then name lib\win64\base only, no folder of the toolchain's units }
  for var Native in NativeObjects do
    CopyFile(PChar(ToolchainUnits + Native), PChar(BaseDir + ExtractFileName(Native)), False);
  WriteBaseCfg;
  var SourceDir := PlatformDir + 'source\rtl\';
  var Units := TStringList.Create;
  var Paths := TStringList.Create;
  var Driver := TStringList.Create;
  try
    Units.LoadFromFile(SourceDir + 'units.txt');
    { and the units of the target alone (win64 is the one lumi builds) }
    var TargetUnits := autofree TStringList.Create;
    TargetUnits.LoadFromFile(SourceDir + 'units-windows.txt');
    Units.AddStrings(TargetUnits);
    Paths.LoadFromFile(SourceDir + 'paths.txt');
    Driver.Add('unit rtl_all;');
    Driver.Add('');
    Driver.Add('{ lumi lib: every RTL unit of source\rtl, compiled in one run }');
    Driver.Add('');
    Driver.Add('interface');
    Driver.Add('');
    Driver.Add('uses');
    var Names: TArray<string> := nil;
    for var Line in Units do
      if (Trim(Line) <> '') and not Line.StartsWith('#') then
        Names := Names + ['  ' + Trim(Line)];
    { and every Windows API binding (the windows package holds them all), in the same run }
    var Win32Units := TStringList.Create;
    try
      Win32Units.LoadFromFile(PlatformDir + 'source\rtl\win32\units.txt');
      for var Line in Win32Units do
        if Trim(Line) <> '' then
          Names := Names + ['  ' + Trim(Line)];
    finally
      Win32Units.Free;
    end;
    { and Delphi's Winapi.* names over them (the RTL's units use them): built once, here,
      and taken from their ppus after (their sources off every later path) }
    var WinapiFile: TSearchRec;
    if FindFirst(PlatformDir + 'source\rtl\win\Winapi.*.pas', faAnyFile, WinapiFile) = 0 then
    try
      repeat
        Names := Names + ['  ' + ChangeFileExt(WinapiFile.Name, '')];
      until FindNext(WinapiFile) <> 0;
    finally
      FindClose(WinapiFile);
    end;
    Driver.Add(string.Join(','#10, Names) + ';');
    Driver.Add('');
    Driver.Add('implementation');
    Driver.Add('');
    Driver.Add('end.');
    ForceDirectories(LibDir + 'rtl\');
    Driver.SaveToFile(LibDir + 'rtl\rtl_all.pas');
    { their units in a folder of their own (base.cfg names it): a program that builds the platform's sources
      itself (build-studio's static pilots) takes the RTL from there, not the platform's other ppus }
    var OutDir := LibDir + 'rtl\';
    ForceDirectories(OutDir);
    { Delphi's unit scopes, as platform.cfg: the RTL's uses clauses name sysutils, windows, registry, which are
      System.SysUtils, Winapi.Windows, System.Win.Registry }
    var Args: TArray<string> := ['-n', '@' + SourceDir + 'rtl.cfg', '-Fu' + BaseDir, '-Fo' + BaseDir, '-Fl' + BaseDir,
      '-FNWinapi', '-FNSystem.Win', '-FNSystem', '-FNData', '-FU' + OutDir, '-FE' + OutDir, '-vq'];
    for var P in Paths do
      if Trim(P) <> '' then
        Args := Args + ['-Fu' + SourceDir + Trim(P), '-Fi' + SourceDir + Trim(P)];
    { the Windows API bindings the RTL calls (through winrtl, and Delphi's Winapi.* names over them, in win):
      built here, with the RTL, below it }
    Args := Args + ['-Fu' + PlatformDir + 'source\rtl\win32',
      LibDir + 'rtl\rtl_all.pas'];
    var Output: string;
    var Code := RunTool(Compiler, Args, LibDir, Output);
    Result := Code = 0;
    if not Result then
      for var Line in Output.Split([#10]) do
        if (Pos('Error:', Line) > 0) or (Pos('Fatal:', Line) > 0) then
          AddDiag(LibDir + 'rtl\rtl_all.pas', 0, 0, 'error', 'LUMI0002', Trim(Line));
    { after the RTL: base.cfg's programs use units of it (fpwinmonitor) }
    if Result then
      Result := BuildMemoryManager(BaseDir);
  finally
    Units.Free;
    Paths.Free;
    Driver.Free;
  end;
end;

{ file(line,col) Error: message  /  file(line) Fatal: message }
procedure LoadSymbols; forward;

{ The units that declare AName: the project's first, then the platform's
  (UI, Data), the RTL with Net.*, the Windows API. The index is read the first time one is asked for (a build
  without errors asks for none: 75 000 lines, 0.2 s of every build). }
function DeclaringUnits(const AName: string): TStringArray;
var
  I: Integer;
  Key, U: string;
  Ranked: array[0..3] of TStringArray;
  R: Integer;
begin
  Result := nil;
  if not Assigned(Symbols) then
    LoadSymbols;
  for R := 0 to High(Ranked) do Ranked[R] := nil;
  Key := UpperCase(AName) + #9;
  Symbols.Find(Key, I);
  while (I < Symbols.Count) and Symbols[I].StartsWith(Key) do
  begin
    U := Copy(Symbols[I], Length(Key) + 1, MaxInt);
    if U.StartsWith('*') then R := 0           { the project's own units }
    else if U.StartsWith('UI.') or U.StartsWith('Data.') then R := 1
    else if U.StartsWith('Win32.') or (U = 'System.Settings') then R := 3  { TWindowState: the form's before a saved one }
    else R := 2;
    if U.StartsWith('*') then Delete(U, 1, 1);
    { the shared Windows type unit is internal: its namespace units re-export }
    if not U.StartsWith('Win32.Core.') and (string.Join(#9, Ranked[R]).IndexOf(U) < 0) then
      Ranked[R] := Ranked[R] + [U];
    Inc(I);
  end;
  for R := 0 to High(Ranked) do
    for var Rank := 0 to 3 do
      for var Each in Ranked[R] do
        if UnitRank(Each) = Rank then
          Result := Result + [Each];
end;

{ the project's unit folders (.lumiproj "paths") }
function ProjectPaths: TStringArray; forward;
function SourcePaths: TStringArray; forward;
function IsPassedOver(const AFolder, AFileName: string): Boolean; forward;
function SourceFileOf(const AFileName: string): string; forward;
function ProjectSources: TArray<string>; forward;
procedure CheckStatically; forward;
function FormsToFormat(const AForms: TStringArray; AWrite: Boolean): TStringArray; forward;
function RunningFrom(const AFile: string): TArray<Cardinal>; forward;
procedure WaitForProcess(AId: Cardinal); forward;
function JsonList(const AWords: TArray<string>): TJsonArray; forward;
function ReadJsonFile(const AFileName: string): TJsonObject; forward;
procedure Report(const ACommand: string; AOk: Boolean); forward;
procedure ExplainMissingUnit(var ADiagnostic: TDiag); forward;
procedure ExplainWindowsUnit(var ADiagnostic: TDiag); forward;
function NameIn(const AName: string; const ANames: TStringArray): Boolean; forward;

procedure ParseCompilerOutput(const AText: string; const ADir: string);
var
  L: TStringList;
  S, F, Kind, Msg, U, Ident: string;
  Candidates: TArray<string>;
  Owners: TStringArray;
  I, P1, P2, Comma, Line, Col: Integer;
begin
  L := TStringList.Create;
  try
    L.Text := AText;
    for var Raw in L do
    begin
      S := CompilerLineText(UTF8Encode(Raw), Candidates);
      if (PackagesFile <> '') and (Pos('(13005) Unit ', S) > 0) then
      begin
        U := Copy(S, Pos('(13005) Unit ', S) + Length('(13005) Unit '), MaxInt);
        ImplicitUnits := ImplicitUnits + [Copy(U, 1, Pos(' ', U + ' ') - 1)];
        Continue;
      end;
      P1 := Pos('(', S);
      P2 := Pos(') ', S);
      if (P1 < 2) or (P2 < P1) then
        Continue;
      F := Copy(S, 1, P1 - 1);
      Msg := Copy(S, P2 + 2, MaxInt);
      if Msg.StartsWith('Error: ') then Kind := 'error'
      else if Msg.StartsWith('Fatal: ') then Kind := 'error'
      else if Msg.StartsWith('Warning: ') then Kind := 'warning'
      else if Msg.StartsWith('Hint: (5023)') then Kind := 'unused'
      { a local variable declared and not used, or set and never read: the editor greys it (Delphi's) }
      else if Msg.StartsWith('Hint: (5025)') or Msg.StartsWith('Note: (5025)') or Msg.StartsWith('Note: (5027)') or Msg.StartsWith('Hint: (5027)') then
        Kind := 'hint'
      { a local routine, type or constant nothing uses, a private field never used or only set, a private method never
        called: faded too }
      else if Msg.StartsWith('Hint: (5028)') or Msg.StartsWith('Note: (5029)') or Msg.StartsWith('Note: (5030)') or
        Msg.StartsWith('Note: (5031)') or Msg.StartsWith('Hint: (5029)') or Msg.StartsWith('Hint: (5030)') or
        Msg.StartsWith('Hint: (5031)') then
        Kind := 'hint'
      else Continue;
      Msg := Copy(Msg, Pos(': ', Msg) + 2, MaxInt);
      I := P1 + 1;
      Comma := Pos(',', Copy(S, I, P2 - I));
      if Comma > 0 then
      begin
        Line := StrToIntDef(Copy(S, I, Comma - 1), 0);
        Col := StrToIntDef(Copy(S, I + Comma, P2 - I - Comma), 0);
      end
      else
      begin
        Line := StrToIntDef(Copy(S, I, P2 - I), 0);
        Col := 0;
      end;
      { the file in full, whatever folder lumi runs in: the source's folder, then the project's unit paths }
      if (F <> '') and (ExtractFileDrive(F) = '') then
        if FileExists(ADir + F) then
          F := ExpandFileName(ADir + F)
        else
        begin
          U := SourceFileOf(F);
          if U <> '' then
            F := U;
          if (ExtractFileDrive(F) = '') and FileExists(F) then
            F := ExpandFileName(F);
        end;
      { a warning or hint in a unit that is not the project's (the library's memory manager, compiled with each
        project, warns at -O3): not the user's to fix }
      if (Kind <> 'error') and (F <> '') and not FileExists(F) then
        Continue;
      if Msg.StartsWith('There were ') or Msg.StartsWith('Compilation aborted') then
        Continue;
      if Kind = 'unused' then
      begin
        { (5023) Unit "X" not used in Y: only units without initialization
          are reported, so removing one changes nothing at run time }
        U := Copy(Msg, Pos('"', Msg) + 1, MaxInt);
        U := Copy(U, 1, Pos('"', U) - 1);
        { the build's own resources unit is there for its resources, not to be used by name }
        if not U.StartsWith('LumiResources', True) then
        begin
          AddDiag(F, Line, Col, 'warning', 'LUMI0010', Format('unit %s is not used here: remove it from uses', [U]));
          Diags[High(Diags)].FixRemoveUses := U;
        end;
        Continue;
      end;
      if Kind = 'hint' then
      begin
        { the project's own code: not the toolchain's units (its memory manager, named without a folder) }
        if not FileExists(F) then
          Continue;
        AddDiag(F, Line, Col, 'hint', 'LUMI0011', Msg);
        Continue;
      end;
      AddDiag(F, Line, Col, Kind, 'FPC', Msg);
      Diags[High(Diags)].Candidates := Candidates;
      if Target = btLinux64 then
        ExplainWindowsUnit(Diags[High(Diags)]);
      if PackagesFile <> '' then
        ExplainMissingUnit(Diags[High(Diags)]);
      { (5000) Identifier not found "X": which unit declares it }
      if Pos('(5000) Identifier not found "', Msg) = 1 then
      begin
        Ident := Copy(Msg, Length('(5000) Identifier not found "') + 1, MaxInt);
        Ident := Copy(Ident, 1, Pos('"', Ident) - 1);
        { a calling convention or another directive where the parser wanted an
          identifier is a syntax matter, not a missing unit }
        if IsDirective(Ident) then
          Owners := nil
        else
          Owners := DeclaringUnits(Ident);
        if Length(Owners) > 0 then
        begin
          Diags[High(Diags)].Message := Msg + Format(' - declared in %s: add it to uses', [string.Join(' or ', Owners)]);
          Diags[High(Diags)].FixAddUses := Owners[0];
        end;
      end;
    end;
  finally
    L.Free;
  end;
end;

function PackagePathCfg: string;
var
  L: TStringList;
begin
  ForceDirectories(LibDir);
  Result := LibDir + 'packages.cfg';
  L := TStringList.Create;
  try
    { the file's own folder, as in base.cfg: the same text wherever the library is, so an installation that cannot be
      written (Program Files) is not written to }
    L.Add('-Fp$THISCFGDIR\');
    L.WriteBOM := False;
    { written only when it differs: builds run beside each other (an IDE's, its tests'), and one writing it while
      another's compiler reads it failed that one }
    var Same := False;
    if FileExists(Result) then
    begin
      var Current := TStringList.Create;
      try
        Current.LoadFromFile(Result);
        Same := Current.Text = L.Text;
      finally
        Current.Free;
      end;
    end;
    if not Same then
      L.SaveToFile(Result);
  finally
    L.Free;
  end;
end;

{ What the linker for Linux said, which the compiler passes on as it is, when it did not link: the libraries of Windows it
  was asked for (LUMI0102, with the units in AUnitOut that use its API), else each thing it did not find }
procedure ExplainLinuxLink(const ASource, AOut, AUnitOut, AOutput: string);
const
  Linker = 'x86_64-linux-ld.exe: ';
  NotFound = 'cannot find -l';
  Undefined = 'undefined reference to ';
  MostTold = 20;
begin
  var Missing: TStringArray := nil;
  var Others: TStringArray := nil;
  for var Line in AOutput.Split([#10]) do
  begin
    var Text := Line.Trim;
    if Pos(Linker, Text) > 0 then
      Text := Copy(Text, Pos(Linker, Text) + Length(Linker), MaxInt)
    else if Pos(Undefined, Text) = 0 then
      Continue;
    if Text.StartsWith(NotFound) and (Pos('.dll', LowerCase(Text)) > 0) then
      Missing := Missing + [Copy(Text, Length(NotFound) + 1, Pos('.dll', LowerCase(Text)) - Length(NotFound) + 3)]
    else if not Text.StartsWith('warning:', True) and not Text.Contains(': in function ') and not NameIn(Text, Others) then
      Others := Others + [Text];
  end;

  if Length(Missing) > 0 then
  begin
    { the main source has no compiled unit to look into: named when it is none of the others }
    var Users: TStringArray := nil;
    var Found: TSearchRec;
    if FindFirst(IncludeTrailingPathDelimiter(AUnitOut) + '*.ppu', faAnyFile, Found) = 0 then
    try
      repeat
        { Winapi.Windows says more than the units it brings with it }
        var Api := '';
        for var UnitName in PpuUsedUnits(IncludeTrailingPathDelimiter(AUnitOut) + Found.Name) do
          if UnitName.StartsWith('Winapi.', True) or ((Api = '') and UnitName.StartsWith('Win32.', True)) then
            Api := UnitName;
        if Api <> '' then
          Users := Users + [ChangeFileExt(Found.Name, '') + ' uses ' + Api];
      until FindNext(Found) <> 0;
    finally
      FindClose(Found);
    end;
    AddDiag(ASource, 0, 0, 'error', 'LUMI0102', Format('the Windows API is not there on Linux (%s%s): %s. Leave it out with ' +
      '{$IFDEF MSWINDOWS}', [string.Join(', ', Copy(Missing, 0, 3)), if Length(Missing) > 3 then ' ...' else '',
      if Length(Users) > 0 then string.Join(', ', Users) else ExtractFileName(ASource) + ' uses it']));
  end
  else
    for var I := 0 to Min(High(Others), MostTold - 1) do
      AddDiag(ASource, 0, 0, 'error', 'LUMI0002', 'link: ' + Others[I]);

  { the linker's list of files, which the compiler leaves behind }
  if Length(Missing) + Length(Others) > 0 then
  begin
    var Left: TSearchRec;
    if FindFirst(IncludeTrailingPathDelimiter(AOut) + 'link*.res', faAnyFile, Left) = 0 then
    try
      repeat
        if TRegEx.IsMatch(Left.Name, '^link\d+\.res$') then
          DeleteFile(IncludeTrailingPathDelimiter(AOut) + Left.Name);
      until FindNext(Left) <> 0;
    finally
      FindClose(Left);
    end;
  end;
end;

{ AOut receives the program or package, AUnitOut the compiled units. }
function Compile(const ASource: string; const AExtra: array of string; const AOut, AUnitOut: string;
  const AUnitPaths: array of string; AUsePackages: Boolean; const ACwd: string = ''; ALinkPackages: Boolean = True): Boolean;
var
  Args: TStringList;
  Output, P: string;
  Code: Integer;
  A: array of string;
  I: Integer;

  { what the project's code is made with, a package's as a program's }
  procedure AddCodeOptions;
  begin
    for P in ProjectDefines do
      Args.Add('-d' + P);
    if ProjectOptimization > 0 then
      Args.Add('-O' + IntToStr(ProjectOptimization));
    if ProjectRangeChecks then
      Args.Add('-Cr');
    if ProjectOverflowChecks then
      Args.Add('-Co');
    if ProjectIOChecks then
      Args.Add('-Ci');
    if ProjectStackChecks then
      Args.Add('-Ct');
    if ProjectAssertions then
      Args.Add('-Sa');
  end;

begin
  ForceDirectories(AOut);
  ForceDirectories(AUnitOut);
  Args := TStringList.Create;
  try
    for P in TargetOptions do
      Args.Add(P);
    Args.Add('-n');
    Args.Add('@' + BaseCfg);
    Args.Add('@' + PlatformDir + 'platform.cfg');
    { the package search path is only read from a configuration file }
    Args.Add('@' + PackagePathCfg);
    { and of the project's own packages }
    if PackagesFile <> '' then
      Args.Add('@' + ChangeFileExt(PackagesFile, '.cfg'));
    Args.Add('-FU' + AUnitOut);
    Args.Add('-FE' + AOut);
    Args.Add('-vq');
    { the messages as JSON lines: the near names of a mistyped one with them (ParseCompilerOutput) }
    Args.Add('--diagnostics=json');
    { where the linker finds the packages; on Windows a package's symbols name its import library }
    if (Target = btLinux64) and not BuildingLib then
    begin
      Args.Add('-Fl' + RedistDir);
      if Length(OwnPackages) > 0 then
        Args.Add('-Fl' + OutDir);
    end;
    { source\package.inc: the packages' version suffix }
    Args.Add('-Fi' + PlatformDir + 'source');
    for P in AUnitPaths do
    begin
      Args.Add('-Fu' + P);
      Args.Add('-Fi' + P);
    end;
    { every unit of the platform with its line table: a stack through it has file, line and routine, not an address.
      Line tables only - full DWARF does not link a package holding a threadvar (docs\compiler-backlog.md) }
    if BuildingLib then
    begin
      Args.Add('-gw3');
      Args.Add('-goDWARFLINETABLESONLY');
    end;
    if AUsePackages then
    begin
      { hints: "unit not used" (5023) and unused local variables (5025, 5027) are reported, see ParseCompilerOutput }
      Args.Add('-vh');
      { notes too: FPC says an unused local variable as a note (5025) }
      Args.Add('-vn');
      for P in UnitScopes do
        Args.Add('-FN' + P);
      if Length(ProjectUses) > 0 then
        Args.Add('--project-uses=' + string.Join(',', ProjectUses));
      AddCodeOptions;
      if Length(ProjectDisabledMessages) > 0 then
        Args.Add('-vm' + string.Join(',', ProjectDisabledMessages));
      if ProjectConstantsReadOnly then
        Args.Add('-Sj-');
      if Target = btLinux64 then
        { a program of Linux has no such kind, and is loaded anywhere }
      else if ProjectAppType = 'console' then
        Args.Add('-WC')
      else if ProjectAppType = 'gui' then
        Args.Add('-WG');
      if (ProjectImageBase <> '') and (Target = btWin64) then
      begin
        var HexOnly := True;
        for var Character in ProjectImageBase do
          HexOnly := HexOnly and CharInSet(Character, ['0'..'9', 'a'..'f', 'A'..'F']);
        if HexOnly then
          Args.Add('-WB' + ProjectImageBase)
        else
          AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0013', 'imageBase is not hexadecimal: ' + ProjectImageBase);
      end;
      if ProjectMapFile then
        Args.Add('-Xm');
      if ProjectPublishedRttiOnly then
        Args.Add('-XN');
      if ProjectStripSymbols then
        Args.Add('-Xs');
      if ProjectStackSize > 0 then
        Args.Add('-Cs' + IntToStr(ProjectStackSize));
      { --progress: "Compiling <unit>" and the closing "N lines compiled" }
      if ProgressMode then
        Args.Add('-vi');
      { for Linux it is taken out after the link (SlimElf) }
      if ProjectDebugFile and (Target = btWin64) then
        Args.Add('-Xg');
      if not ProjectStripSymbols or ProjectReportExceptions then
      begin
        { "debugInfo" off (Release): the routines and lines alone, for the error window and the exception report }
        if ProjectDebugInfo then
          Args.Add('-gw')
        else
        begin
          Args.Add('-gw3');
          Args.Add('-goDWARFLINETABLESONLY');
        end;
        { line information: a stack's addresses as file and line (the error window and the exception report show them) }
        Args.Add('-gl');
      end;
      Args.Add('-Fu' + LibDir);
      if ProjectRuntimePackages and ALinkPackages then
      begin
        for P in TargetPackages do
          Args.Add('-FP' + P);
        for var Package in AddedNames do
          Args.Add('-FP' + Package);
        for var Package in OwnPackages do
          if Package.Linked then
            Args.Add('-FP' + Package.Name);
      end;
    end
    else if not BuildingLib then
    begin
      AddCodeOptions;
      { the lines are found in the package itself, by the debugger }
      if ProjectDebugInfo then
        Args.Add('-gw');
    end;
    for P in AExtra do
      Args.Add(P);
    Args.Add(ASource);
    SetLength(A, Args.Count);
    for I := 0 to Args.Count - 1 do A[I] := Args[I];
    Code := RunTool(Compiler, A, IfThen(ACwd <> '', ACwd, AOut), Output);
  finally
    Args.Free;
  end;
  ParseCompilerOutput(Output, IncludeTrailingPathDelimiter(ExtractFileDir(ASource)));
  Result := Code = 0;
  if not Result and (Target = btLinux64) then
    ExplainLinuxLink(ASource, AOut, AUnitOut, Output);
  if not Result and (ErrorCount = 0) then
  begin
    var Text := '';
    for var Line in Output.Split([#10]) do
      if CompilerLineText(UTF8Encode(TrimRight(Line))) <> '' then
        Text := Text + CompilerLineText(UTF8Encode(TrimRight(Line))) + sLineBreak;
    AddDiag(ASource, 0, 0, 'error', 'LUMI0002', 'compiler failed: ' + Trim(Text));
  end;
end;

{ ---- lumi dbg slim: a debug file (-Xg's .dbg), or a program or package with its debug information inside, without what
  nothing reads and the rest compressed ----

  .debug_line becomes .zdebug_line: 'ZLIB', the size in 8 bytes, the highest first, and a zlib stream (GNU's form). A
  quarter of the size; the readers (lnfodwrf, lumidbg) take it out when a line is asked for.

  The COFF symbol table (more than half of a .dbg: lumidbg, the error window's lines (lnfodwrf) and the call
  stack read DWARF - the routines' names are DW_TAG_subprogram's) and .debug_frame (the stack is unwound with
  the image's .pdata). Kept: the other sections, and a string table with the long section names (.debug_line
  is a name of more than 8 characters: '/<offset>' into it). The file is rewritten in place. }

procedure RelinkDebugFile(const AFile: string); forward;

var
  { zlib's level; 1 for a build that is made again and again }
  PackLevel: Integer = 6;

{ ASize bytes of ABytes as the contents of a .zdebug_ section }
function PackedSection(const ABytes: TBytes; AFrom, ASize: Int64): TBytes;
begin
  var Packed_: LongWord := compressBound(ASize);
  SetLength(Result, 12 + Packed_);
  if compress2(@Result[12], Packed_, @ABytes[AFrom], ASize, PackLevel) <> Z_OK then
    raise Exception.Create('the debug information was not compressed');
  SetLength(Result, 12 + Packed_);
  for var I := 0 to 3 do
    Result[I] := Ord('ZLIB'[I + 1]);
  for var I := 0 to 7 do
    Result[4 + I] := (ASize shr ((7 - I) * 8)) and $FF;
end;

function SlimDebugFile(const AFile: string; out ABefore, AAfter: Int64): Boolean;
var
  Image, Output, Strings: TBytes;
  Stream: TFileStream;

  function U16(APos: Int64): Word;
  begin
    Result := Image[APos] or (Image[APos + 1] shl 8);
  end;

  function U32(APos: Int64): Cardinal;
  begin
    Result := Cardinal(Image[APos]) or (Cardinal(Image[APos + 1]) shl 8) or (Cardinal(Image[APos + 2]) shl 16) or
      (Cardinal(Image[APos + 3]) shl 24);
  end;

  procedure Put16(var ABytes: TBytes; APos: Int64; AValue: Word);
  begin
    ABytes[APos] := AValue and $FF;
    ABytes[APos + 1] := AValue shr 8;
  end;

  procedure Put32(var ABytes: TBytes; APos: Int64; AValue: Cardinal);
  begin
    ABytes[APos] := AValue and $FF;
    ABytes[APos + 1] := (AValue shr 8) and $FF;
    ABytes[APos + 2] := (AValue shr 16) and $FF;
    ABytes[APos + 3] := AValue shr 24;
  end;

  procedure Append(var ABytes: TBytes; const ASource: TBytes; AFrom, ACount: Int64);
  begin
    var At := Length(ABytes);
    SetLength(ABytes, At + ACount);
    if ACount > 0 then
      Move(ASource[AFrom], ABytes[At], ACount);
  end;

begin
  Result := False;
  ABefore := 0;
  AAfter := 0;
  Stream := TFileStream.Create(AFile, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Image, Stream.Size);
    if Length(Image) > 0 then
      Stream.ReadBuffer(Image[0], Length(Image));
  finally
    Stream.Free;
  end;
  ABefore := Length(Image);
  AAfter := ABefore;
  if Length(Image) < $100 then
    Exit;
  var PE: Int64 := U32($3C);
  if (PE + 24 > Length(Image)) or (U32(PE) <> $00004550) then
    Exit;
  var Count: Integer := U16(PE + 6);
  var SymbolTable: Int64 := U32(PE + 12);
  var SymbolCount: Int64 := U32(PE + 16);
  var OptionalSize: Integer := U16(PE + 20);
  var Align: Int64 := U32(PE + 24 + 36);
  if Align = 0 then
    Align := 512;
  var Table: Int64 := PE + 24 + OptionalSize;
  var StringTable: Int64 := if SymbolTable <> 0 then SymbolTable + SymbolCount * 18 else 0;
  if Table + Count * 40 > Length(Image) then
    Exit;
  { the sections' names, the long ones from the string table }
  var Names: array of string;
  SetLength(Names, Count);
  var FirstData: Int64 := Length(Image);
  for var Index := 0 to Count - 1 do
  begin
    var Entry := Table + Index * 40;
    var Raw := '';
    for var At := 0 to 7 do
      if Image[Entry + At] <> 0 then
        Raw := Raw + Chr(Image[Entry + At]);
    Names[Index] := Raw;
    if Raw.StartsWith('/') and (StringTable > 0) then
    begin
      var At: Int64 := StringTable + StrToIntDef(Copy(Raw, 2, MaxInt), -1);
      if (At >= StringTable) and (At < Length(Image)) then
      begin
        Names[Index] := '';
        while (At < Length(Image)) and (Image[At] <> 0) do
        begin
          Names[Index] := Names[Index] + Chr(Image[At]);
          Inc(At);
        end;
      end;
    end;
    if (U32(Entry + 16) > 0) and (U32(Entry + 20) > 0) and (U32(Entry + 20) < FirstData) then
      FirstData := U32(Entry + 20);
  end;
  { the debug information after everything else: it can move and shrink. Windows loads a program only when its sections
    follow each other without a gap; elsewhere .debug_frame stays, empty, and nothing is compressed }
  var FirstDebug := Count;
  while (FirstDebug > 0) and (Names[FirstDebug - 1].StartsWith('.debug_') or Names[FirstDebug - 1].StartsWith('.zdebug_')) do
    Dec(FirstDebug);
  var CanMove := True;
  for var Index := 0 to FirstDebug - 1 do
    if Names[Index].StartsWith('.debug_') then
      CanMove := False;
  { already slim: nothing to do }
  var IsFat := SymbolCount > 0;
  for var Index := 0 to Count - 1 do
    if (U32(Table + Index * 40 + 16) > 0) and
      ((Names[Index] = '.debug_frame') or CanMove and Names[Index].StartsWith('.debug_')) then
      IsFat := True;
  if not IsFat then
    Exit(True);
  var SectionAlign: Int64 := U32(PE + 24 + 32);
  var NextAddress: Int64 := 0;
  { the header and the section table, as they are; the sections' data after them, aligned }
  Output := nil;
  Append(Output, Image, 0, if FirstData < Length(Image) then FirstData else Length(Image));
  Strings := nil;
  SetLength(Strings, 4);
  var Kept := 0;
  for var Index := 0 to Count - 1 do
  begin
    var IsFrame := Names[Index] = '.debug_frame';
    if IsFrame and CanMove then
      Continue;
    var Entry := Table + Index * 40;
    var NewEntry := Table + Kept * 40;
    Move(Image[Entry], Output[NewEntry], 40);
    var Size: Int64 := U32(Entry + 16);
    var Data: Int64 := U32(Entry + 20);
    var Packed_: TBytes := nil;
    if CanMove and Names[Index].StartsWith('.debug_') and (Size > 0) and (Data + Size <= Length(Image)) then
    begin
      Packed_ := PackedSection(Image, Data, Min(Size, Int64(U32(Entry + 8))));
      Names[Index] := '.z' + Copy(Names[Index], 2, MaxInt);
      Put32(Output, NewEntry + 8, Length(Packed_));
      Put32(Output, NewEntry + 16, ((Length(Packed_) + Align - 1) div Align) * Align);
    end;
    if CanMove and (Index >= FirstDebug) and (NextAddress > 0) then
      Put32(Output, NewEntry + 12, NextAddress);
    if (Length(Names[Index]) > 8) or Names[Index].StartsWith('.zdebug_') then
    begin
      var Short := '/' + IntToStr(Length(Strings));
      for var At := 0 to 7 do
        Output[NewEntry + At] := if At < Length(Short) then Ord(Short[At + 1]) else 0;
      for var Letter in Names[Index] do
      begin
        SetLength(Strings, Length(Strings) + 1);
        Strings[High(Strings)] := Ord(Letter);
      end;
      SetLength(Strings, Length(Strings) + 1);
      Strings[High(Strings)] := 0;
    end;
    if IsFrame then
    begin
      Put32(Output, NewEntry + 16, 0);
      Put32(Output, NewEntry + 20, 0);
      Inc(Kept);
      Continue;
    end;
    NextAddress := Int64(PCardinal(@Output[NewEntry + 12])^) +
      ((Int64(PCardinal(@Output[NewEntry + 8])^) + SectionAlign - 1) div SectionAlign) * SectionAlign;
    if (Size > 0) and (Data > 0) and (Data + Size <= Length(Image)) then
    begin
      while Length(Output) mod Align <> 0 do
      begin
        SetLength(Output, Length(Output) + 1);
        Output[High(Output)] := 0;
      end;
      Put32(Output, NewEntry + 20, Length(Output));
      if Packed_ <> nil then
        Append(Output, Packed_, 0, Length(Packed_))
      else
        Append(Output, Image, Data, Size);
    end;
    Inc(Kept);
  end;
  { the entries left over: empty }
  for var Index := Kept to Count - 1 do
    FillChar(Output[Table + Index * 40], 40, 0);
  Put16(Output, PE + 6, Kept);
  if CanMove then
    Put32(Output, PE + 24 + 56, NextAddress);
  while Length(Output) mod Align <> 0 do
  begin
    SetLength(Output, Length(Output) + 1);
    Output[High(Output)] := 0;
  end;
  { no symbols: the string table where the symbols were }
  Put32(Strings, 0, Length(Strings));
  Put32(Output, PE + 12, Length(Output));
  Put32(Output, PE + 16, 0);
  Append(Output, Strings, 0, Length(Strings));
  var Temp := AFile + '.slim';
  Stream := TFileStream.Create(Temp, fmCreate);
  try
    Stream.WriteBuffer(Output[0], Length(Output));
  finally
    Stream.Free;
  end;
  if not DeleteFile(AFile) or not RenameFile(Temp, AFile) then
  begin
    DeleteFile(Temp);
    Exit;
  end;
  AAfter := Length(Output);
  if SameText(ExtractFileExt(AFile), '.dbg') then
    RelinkDebugFile(AFile);
  Result := True;
end;

var
  { CRC-32's tables, eight bytes a step (slicing-by-8): the table of a byte and of it followed by 1..7 zero bytes }
  Crc32Tables: array[0..7, 0..255] of Cardinal;
  Crc32TablesMade: Boolean;

procedure MakeCrc32Tables;
begin
  for var Value := 0 to 255 do
  begin
    var Crc := Cardinal(Value);
    for var Bit := 0 to 7 do
      Crc := if Crc and 1 <> 0 then (Crc shr 1) xor $EDB88320 else Crc shr 1;
    Crc32Tables[0, Value] := Crc;
  end;
  for var Value := 0 to 255 do
    for var Slice := 1 to 7 do
      Crc32Tables[Slice, Value] := (Crc32Tables[Slice - 1, Value] shr 8) xor
        Crc32Tables[0, Crc32Tables[Slice - 1, Value] and $FF];
  Crc32TablesMade := True;
end;

{ zlib's CRC-32 (.gnu_debuglink's check of its debug file; a 50 MB one bit by bit took 2 s of every build) }
function Crc32Of(const ABytes: TBytes): Cardinal;
begin
  if not Crc32TablesMade then
    MakeCrc32Tables;

  Result := $FFFFFFFF;
  var Index := 0;
  var Last := Length(ABytes);
  while Index + 8 <= Last do
  begin
    var Low := Result xor (Cardinal(ABytes[Index]) or (Cardinal(ABytes[Index + 1]) shl 8) or
      (Cardinal(ABytes[Index + 2]) shl 16) or (Cardinal(ABytes[Index + 3]) shl 24));
    var High_ := Cardinal(ABytes[Index + 4]) or (Cardinal(ABytes[Index + 5]) shl 8) or
      (Cardinal(ABytes[Index + 6]) shl 16) or (Cardinal(ABytes[Index + 7]) shl 24);
    Result := Crc32Tables[7, Low and $FF] xor Crc32Tables[6, (Low shr 8) and $FF] xor
      Crc32Tables[5, (Low shr 16) and $FF] xor Crc32Tables[4, Low shr 24] xor
      Crc32Tables[3, High_ and $FF] xor Crc32Tables[2, (High_ shr 8) and $FF] xor
      Crc32Tables[1, (High_ shr 16) and $FF] xor Crc32Tables[0, High_ shr 24];
    Inc(Index, 8);
  end;

  while Index < Last do
  begin
    Result := (Result shr 8) xor Crc32Tables[0, (Result xor ABytes[Index]) and $FF];
    Inc(Index);
  end;
  Result := not Result;
end;

{ the images beside a debug file (Name.exe, Name.fpl, Name.dll) whose .gnu_debuglink names it: their check
  made the debug file's CRC again - the RTL's line information (lnfodwrf) passes over a debug file that does
  not match }
procedure RelinkDebugFile(const AFile: string);
begin
  var Stream := TFileStream.Create(AFile, fmOpenRead or fmShareDenyWrite);
  var Debug: TBytes;
  try
    SetLength(Debug, Stream.Size);
    if Length(Debug) > 0 then
      Stream.ReadBuffer(Debug[0], Length(Debug));
  finally
    Stream.Free;
  end;
  var Crc := Crc32Of(Debug);
  for var Extension in ['.exe', '.fpl', '.dll', '.ocx'] do
  begin
    var ImageFile := ChangeFileExt(AFile, Extension);
    if not FileExists(ImageFile) then
      Continue;
    var Image: TBytes;
    Stream := TFileStream.Create(ImageFile, fmOpenRead or fmShareDenyWrite);
    try
      SetLength(Image, Stream.Size);
      if Length(Image) > 0 then
        Stream.ReadBuffer(Image[0], Length(Image));
    finally
      Stream.Free;
    end;
    if Length(Image) < $100 then
      Continue;
    var PE: Int64 := PCardinal(@Image[$3C])^;
    if (PE + 24 > Length(Image)) or (PCardinal(@Image[PE])^ <> $00004550) then
      Continue;
    var Count: Integer := PWord(@Image[PE + 6])^;
    var StringTable: Int64 := PCardinal(@Image[PE + 12])^;
    if StringTable <> 0 then
      StringTable := StringTable + Int64(PCardinal(@Image[PE + 16])^) * 18;
    var Table: Int64 := PE + 24 + PWord(@Image[PE + 20])^;
    for var Index := 0 to Count - 1 do
    begin
      var Entry := Table + Index * 40;
      var Name := '';
      for var At := 0 to 7 do
        if Image[Entry + At] <> 0 then
          Name := Name + Chr(Image[Entry + At]);
      if Name.StartsWith('/') and (StringTable > 0) then
      begin
        var At: Int64 := StringTable + StrToIntDef(Copy(Name, 2, MaxInt), -1);
        Name := '';
        while (At >= StringTable) and (At < Length(Image)) and (Image[At] <> 0) do
        begin
          Name := Name + Chr(Image[At]);
          Inc(At);
        end;
      end;
      if Name <> '.gnu_debuglink' then
        Continue;
      { the debug file's name, its 0, padding to 4, the CRC }
      var Data: Int64 := PCardinal(@Image[Entry + 20])^;
      var Linked := '';
      var At := Data;
      while (At < Length(Image)) and (Image[At] <> 0) do
      begin
        Linked := Linked + Chr(Image[At]);
        Inc(At);
      end;
      if not SameText(Linked, ExtractFileName(AFile)) then
        Continue;
      var CrcAt := Data + ((Length(Linked) + 1 + 3) div 4) * 4;
      if (CrcAt + 4 > Length(Image)) or (PCardinal(@Image[CrcAt])^ = Crc) then
        Continue;
      PCardinal(@Image[CrcAt])^ := Crc;
      Stream := TFileStream.Create(ImageFile, fmOpenReadWrite or fmShareDenyWrite);
      try
        Stream.Position := CrcAt;
        Stream.WriteBuffer(Image[CrcAt], 4);
      finally
        Stream.Free;
      end;
    end;
  end;
end;

{ the toolchain's folder: LUMI_TOOLCHAIN, else the one of an installation, else the MoonCompiler checkout beside the
  platform's folder }
function FindToolchain: string;
begin
  Result := GetEnvironmentVariable('LUMI_TOOLCHAIN');
  if Result <> '' then
    Exit;
  var Platform_ := IncludeTrailingPathDelimiter(ExpandFileName(ExtractFileDir(ParamStr(0)) + '\..'));
  Result := ExpandFileName(Platform_ + 'toolchain');
  if not DirectoryExists(Result) then
    Result := ExpandFileName(Platform_ + '..\MoonCompiler\toolchain');
end;

{ the same for a program or a package of Linux, by the toolchain's objcopy: the debug sections compressed (SHF_COMPRESSED,
  zlib), of the symbols those alone the linker and lumidbg look up. ADebugFile <> '': the debug information goes into that
  file, and the program gets its name and CRC (.gnu_debuglink). False when objcopy fails; the file is then as it was }
function SlimElf(const AFile: string; const ADebugFile: string = ''): Boolean;
begin
  var ObjCopy := IncludeTrailingPathDelimiter(FindToolchain) + 'bin\x86_64-win64\x86_64-linux-objcopy.exe';
  if not FileExists(ObjCopy) then
    Exit(False);
  { lumidbg's LinuxTarget.pas: a raise, and the variables of a thread }
  var Symbols: TArray<string> := ['--wildcard', '--strip-unneeded', '--keep-symbol=fpc_raiseexception',
    '--keep-symbol=*THREADVARLIST_*', '--keep-symbol=FPC_THREADVAR_RELOCATE', '--keep-symbol=U_$CTHREADS_$$_TLSKEY'];
  var Temp := AFile + '.slim';
  var Output := '';
  if ADebugFile = '' then
    Result := RunTool(ObjCopy, Symbols + ['--keep-section=.debug_*', '--compress-debug-sections=zlib', AFile, Temp],
      ExtractFileDir(AFile), Output) = 0
  else
  begin
    Result := (RunTool(ObjCopy, ['--only-keep-debug', '--compress-debug-sections=zlib', AFile, ADebugFile],
      ExtractFileDir(AFile), Output) = 0) and
      (RunTool(ObjCopy, Symbols + ['--add-gnu-debuglink=' + ADebugFile, AFile, Temp], ExtractFileDir(AFile), Output) = 0);
    if not Result then
      DeleteFile(ADebugFile);
  end;
  Result := Result and MoveFileEx(PChar(Temp), PChar(AFile), MOVEFILE_REPLACE_EXISTING);
  if not Result then
    DeleteFile(Temp);
end;

{ what the linker made, smaller: its .dbg, or the debug information inside of it, without what nothing reads. A .dbg of an
  earlier build goes when this one makes none: it would be another program's }
procedure SlimBuilt(const AProgram: string);
begin
  if not ProjectDebugFile then
    DeleteFile(ChangeFileExt(AProgram, '.dbg'));
  if Target = btLinux64 then
  begin
    if not SlimElf(AProgram, if ProjectDebugFile then ChangeFileExt(AProgram, '.dbg') else '') then
      AddDiag(AProgram, 0, 0, 'warning', 'LUMI0007', 'its debug information was not made smaller');
    Exit;
  end;
  var Before, After: Int64;
  PackLevel := if ProjectDebugInfo then 1 else 6;
  var Name := if ProjectDebugFile then ChangeFileExt(AProgram, '.dbg') else AProgram;
  if FileExists(Name) then
    SlimDebugFile(Name, Before, After);
end;

{ lumi dbg lines <report> <file.dbg> ...: the report with its routines and lines }
procedure WriteReportLines;
begin
  var Files: TArray<string> := nil;
  for var Index := 3 to ParamCount do
    if not FileExists(ParamStr(Index)) then
    begin
      WriteLn(ErrOutput, ParamStr(Index), ': no such file');
      Halt(2);
    end
    else if Index > 3 then
      Files := Files + [ParamStr(Index)];
  var Found: Integer;
  var Problems: TArray<string>;
  Write(ReportWithLines(TFile.ReadAllText(ParamStr(3), TEncoding.UTF8), Files, Found, Problems));
  Flush(Output);
  for var Problem in Problems do
    WriteLn(ErrOutput, Problem);
  if Found = 0 then
    WriteLn(ErrOutput, 'no line found');
  Halt(if (Found = 0) or (Problems <> nil) then 1 else 0);
end;

{ lumi dbg slim <file> ...: each debug file slimmed, its size before and after }
procedure DbgCommand;
begin
  if (LowerCase(ParamStr(2)) = 'lines') and (ParamCount > 3) then
    WriteReportLines;
  if (LowerCase(ParamStr(2)) <> 'slim') or (ParamCount < 3) then
  begin
    WriteLn('usage: lumi dbg slim <file.dbg|program> ... | lumi dbg lines <report.txt> <file.dbg> ...');
    Halt(2);
  end;
  var Failed := False;
  for var Index := 3 to ParamCount do
  begin
    var Before, After: Int64;
    var IsSlim := False;
    if IsElfFile(ParamStr(Index)) then
    begin
      Before := TFile.GetSize(ParamStr(Index));
      IsSlim := SlimElf(ExpandFileName(ParamStr(Index)));
      After := TFile.GetSize(ParamStr(Index));
    end
    else
      IsSlim := SlimDebugFile(ParamStr(Index), Before, After);
    if IsSlim then
      WriteLn(Format('%s: %d -> %d', [ParamStr(Index), Before, After]))
    else
    begin
      WriteLn(ErrOutput, ParamStr(Index), ': not a debug file it can slim');
      Failed := True;
    end;
  end;
  Halt(if Failed then 1 else 0);
end;

{ ---- platform rule ③: no other $MODE ---- }

procedure CheckModes(const ADirs: array of string);
var
  D, F, S, U: string;
  SR: TSearchRec;
  L: TStringList;
  I, P: Integer;
begin
  L := TStringList.Create;
  try
    for D in ADirs do
      if FindFirst(IncludeTrailingPathDelimiter(D) + '*.pas', faAnyFile, SR) = 0 then
      try
        repeat
          if IsPassedOver(D, SR.Name) then
            Continue;
          F := IncludeTrailingPathDelimiter(D) + SR.Name;
          L.LoadFromFile(F, TEncoding.UTF8);
          for I := 0 to L.Count - 1 do
          begin
            U := UpperCase(L[I]);
            P := Pos('{$MODE ', U);
            if P = 0 then P := Pos('{$MODE', U);
            { in a string (an odd number of quotes before it) it is text, not a directive }
            if (P > 0) and Odd(Length(Copy(U, 1, P - 1)) - Length(Copy(U, 1, P - 1).Replace('''', ''))) then
              Continue;
            if (P > 0) and (Pos('{$MODESWITCH', U) <> P) then
            begin
              S := Trim(Copy(U, P + 6, Pos('}', Copy(U, P, MaxInt)) - 7));
              AddDiag(F, I + 1, P, 'error', 'LUMI0001',
                'the platform compiles every source in unleashed mode; remove {$mode ' + LowerCase(S) +
                '} (third-party code in another mode belongs in a separate prebuilt package)');
            end;
          end;
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
  finally
    L.Free;
  end;
end;

{ ---- platform library (lumi lib) ---- }


procedure ClearDir(const ADir: string);
var
  SR: TSearchRec;
begin
  if FindFirst(ADir + '*', faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Attr and faDirectory) = 0 then
        DeleteFile(ADir + SR.Name);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;

{ A package's file name: its name, with source\package.inc's LIBSUFFIX if that has one (none since 2026-12-06:
  rtl.fpl); the symbol files (.fcp) never carry it. }
{ the native libraries the platform's packages load (tlsbase: OpenSSL's libssl-3-x64.dll, libcrypto-3-x64.dll)
  (third_party\win64) into bin, where programs run from while they are developed; the icons dclvcltabler searches into
  bin\data }
procedure CopyNativeLibraries(const ADir: string);
begin
  var Found: TSearchRec;
  var Source := PlatformDir + 'third_party\win64\';
  if FindFirst(Source + '*.dll', faAnyFile, Found) = 0 then
  try
    repeat
      CopyFile(PChar(Source + Found.Name), PChar(IncludeTrailingPathDelimiter(ADir) + Found.Name), False);
    until FindNext(Found) <> 0;
  finally
    FindClose(Found);
  end;
  var Icons := PlatformDir + 'third_party\tabler-icons\tabler-icons.db';
  if FileExists(Icons) then
  begin
    ForceDirectories(IncludeTrailingPathDelimiter(ADir) + 'data');
    CopyFile(PChar(Icons), PChar(IncludeTrailingPathDelimiter(ADir) + 'data\tabler-icons.db'), False);
  end;
end;

function FplName(const APackage: string): string;
begin
  Result := if Target = btLinux64 then 'lib' + APackage + PackageSuffix + '.so' else APackage + PackageSuffix + '.fpl';
end;

function ReadPackageSuffix(const AInc: string): string;
var
  L: TStringList;
  S: string;
  I: Integer;
begin
  Result := '';
  L := TStringList.Create;
  try
    L.LoadFromFile(AInc);
    for S in L do
    begin
      I := Pos('{$LIBSUFFIX', UpperCase(S));
      if I > 0 then
        Result := Copy(S, Pos('''', S) + 1, LastDelimiter('''', S) - Pos('''', S) - 1);
    end;
  finally
    L.Free;
  end;
end;

{ ---- the symbol index: which unit declares a name ---- }

procedure IndexFile(const AFile, AUnit: string; AOut: TStrings);
var
  L, Found: TStringList;
  S: string;
begin
  L := TStringList.Create;
  Found := TStringList.Create;
  try
    L.LoadFromFile(AFile, TEncoding.UTF8);
    IndexInterface(L.Text, AUnit, Found);
    for S in Found do
      AOut.Add(UpperCase(Copy(S, 1, Pos(#9, S) - 1)) + Copy(S, Pos(#9, S), MaxInt));
  finally
    Found.Free;
    L.Free;
  end;
end;

// a FPC RTL source with its include files (the $i and $include directives) put in place, a few levels deep:
// the interface's declarations are in them (classes.pp's TStringList is in classesh.inc)
function ExpandIncludes(const AFile: string; const ADirs: array of string; ADepth: Integer): string;
begin
  Result := '';
  var Lines := TStringList.Create;
  try
    try
      Lines.LoadFromFile(AFile);
    except
      Exit;
    end;
    for var Line in Lines do
    begin
      var Code := Trim(Line);
      var Lower := LowerCase(Code);
      if (ADepth < 4) and (Lower.StartsWith('{$i ') or Lower.StartsWith('{$include ')) and Code.EndsWith('}') then
      begin
        var Name := Trim(Copy(Code, Pos(' ', Code) + 1, Length(Code) - Pos(' ', Code) - 1));
        if Pos('%', Name) = 0 then
        begin
          var Found := '';
          var Candidates: TArray<string> := [ExtractFilePath(AFile)];
          for var Dir in ADirs do
            Candidates := Candidates + [Dir];
          for var Dir in Candidates do
            if Found = '' then
              for var Ext in ['', '.inc', '.pp', '.pas'] do
                if (Found = '') and FileExists(IncludeTrailingPathDelimiter(Dir) + Name + Ext) then
                  Found := IncludeTrailingPathDelimiter(Dir) + Name + Ext;
          if Found <> '' then
          begin
            Result := Result + ExpandIncludes(Found, ADirs, ADepth + 1) + #10;
            Continue;
          end;
        end;
      end;
      Result := Result + Line + #10;
    end;
  finally
    Lines.Free;
  end;
end;

{ what IndexInterface found in a source of the FPC RTL's }
procedure AddRtlNames(AFound, AOut: TStrings);
begin
  { the FPC sources' directives and modifiers met where a name was looked for are not names }
  var Words := ',ABSTRACT,SEALED,STATIC,OVERLOAD,OVERRIDE,VIRTUAL,DYNAMIC,PRIVATE,PUBLIC,PROTECTED,PUBLISHED,STRICT,' +
    'INLINE,REINTRODUCE,DEPRECATED,PLATFORM,EXPERIMENTAL,BEGIN,END,CONST,VAR,OUT,READ,WRITE,DEFAULT,PROPERTY,' +
    'CONSTRUCTOR,DESTRUCTOR,OPERATOR,GENERIC,SPECIALIZE,CDECL,STDCALL,REGISTER,EXTERNAL,FORWARD,ASSEMBLER,' +
    'NAME,INDEX,MESSAGE,FINAL,HELPER,FOR,OF,IN,IS,AS,NIL,TRUE,FALSE,AND,OR,NOT,XOR,DIV,MOD,SHL,SHR,THEN,DO,';
  for var S in AFound do
  begin
    var Name := UpperCase(Copy(S, 1, Pos(#9, S) - 1));
    if Pos(',' + Name + ',', Words) = 0 then
      AOut.Add(Name + Copy(S, Pos(#9, S), MaxInt));
  end;
end;

{ the RTL units in rtl.fpk that programs use by name (not windows, messages: the Win32.* bindings are those),
  from the platform's RTL sources (source\rtl: sys\System.SysUtils.pas, ...), under the names the
  platform's code writes }
procedure IndexRtl(AOut: TStrings);
const
  Names: array[0..27] of string = ('SysUtils', 'Classes', 'Types', 'TypInfo', 'Rtti', 'Generics.Defaults',
    'Generics.Collections', 'System.Generics.Concurrent', 'Math', 'SyncObjs', 'System.Threading', 'Contnrs', 'Variants',
    'System.IniFiles', 'System.DateUtils', 'System.StrUtils', 'System.IOUtils', 'System.Diagnostics', 'System.TimeSpan',
    'System.RegularExpressions', 'System.Masks', 'System.MaskUtils', 'System.Zip', 'System.ZLib', 'System.Character', 'System.AnsiStrings',
    'System.Win.Registry', 'System.Win.ComObj');
begin
  var Root := PlatformDir + 'source\rtl\';
  var Dirs: TArray<string> := nil;
  var Paths := TStringList.Create;
  try
    Paths.LoadFromFile(Root + 'paths.txt');
    for var Folder in Paths do
      if Trim(Folder) <> '' then
        Dirs := Dirs + [Root + Trim(Folder)];
  finally
    Paths.Free;
  end;
  for var UnitName in Names do
  begin
    { the file carries the unit's full name (Delphi's: System.SysUtils) }
    var FullName := if UnitName.StartsWith('System.', True) then UnitName else 'System.' + UnitName;
    var Source := '';
    for var Dir in Dirs do
      for var Ext in ['.pp', '.pas'] do
        if (Source = '') and FileExists(IncludeTrailingPathDelimiter(Dir) + FullName + Ext) then
          Source := IncludeTrailingPathDelimiter(Dir) + FullName + Ext;
    if Source = '' then
      Continue;
    var Found := TStringList.Create;
    try
      IndexInterface(ExpandIncludes(Source, Dirs, 0), UnitName, Found);
      AddRtlNames(Found, AOut);
    finally
      Found.Free;
    end;
  end;
end;

procedure IndexDir(const ADir, APrefix: string; AOut: TStrings);
var
  SR: TSearchRec;
begin
  if FindFirst(IncludeTrailingPathDelimiter(ADir) + '*.pas', faAnyFile, SR) = 0 then
  try
    repeat
      IndexFile(IncludeTrailingPathDelimiter(ADir) + SR.Name, APrefix + ChangeFileExt(SR.Name, ''), AOut);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;

{ Compile the platform sources once into lib\win64 (units, package symbols,
  import libraries) and redist\win64 (packages). Applications never see the
  sources. }
{ LUMI0011: a module imports from a package what that package does not
  export - Windows would refuse to start it (0xC0000139). }
function CheckPackageImports(const AFileName: string; const APackageDirs: array of string): Boolean;
begin
  var Missing := MissingPackageImports(AFileName, APackageDirs);
  for var Item in Missing do
    AddDiag(AFileName, 0, 0, 'error', 'LUMI0011', $'imports {Item}, which the package does not export');
  Result := Length(Missing) = 0;
end;

{ the source of a package of the platform's (source\rtl, vcl, testing) or of one added to it }
function PlatformDpk(const APackage: string): string;
begin
  for var Package in AddedPackages do
    if SameText(Package.Name, APackage) then
      Exit(Package.Source);
  for var Folder in ['rtl', 'rtl\linux', 'data', 'net', 'ai', 'report', 'vcl', 'testing'] do
  begin
    Result := PlatformDir + 'source\' + Folder + '\' + APackage + '.fpk';
    if FileExists(Result) then
      Exit;
  end;
  Result := '';
end;

{ no unit in two of the platform's packages: a package that uses a unit of a package it does not require gets a copy
  of it (the compiler's note 13005), and a process that loads both has two (two TDataSet classes, two sets of
  globals). The units come from what each package exports (LumiPe.PackageUnitNames). }
function CheckDuplicateUnits(const APackages: array of string): Boolean;
begin
  Result := True;
  var Owners := autofree TStringList.Create;
  Owners.Sorted := True;
  for var Package in APackages do
  begin
    var Units := autofree PackageUnitNames(RedistDir + FplName(Package));
    for var UnitName in Units do
    begin
      var Index := Owners.IndexOfName(UnitName);
      if Index < 0 then
        Owners.Add(UnitName + '=' + Package)
      else
      begin
        AddDiag(RedistDir + FplName(Package), 0, 0, 'error', 'LUMI0021',
          Format('the unit %s is in %s and in %s: %s uses it without requiring %s', [UnitName,
          Owners.ValueFromIndex[Index], Package, Package, Owners.ValueFromIndex[Index]]));
        Result := False;
      end;
    end;
  end;
end;

{ the rtl package is the same source on every system (docs\design\rtl-layering.md): of rtlwin, below it, its units
  use only the base - System and the types shared with the system's API -, not the system's API (Win32.*, Winapi.*,
  System.Internal.WinRtl). The units that still do are listed in source\rtl\rtl-os-users.txt, until each goes
  through an abstraction; the list only shrinks: a unit not in it that uses the API, and a unit in it that no
  longer does, are errors. What a unit uses comes from its ppu (after conditional compilation). }
function CheckRtlLayer: Boolean;

  { where lumi lib puts a platform unit's ppu, spelled as on disk (a package exports its units' names in capitals) }
  function FindPpu(const AUnitName: string): string;
  begin
    Result := '';
    for var Dir in [LibDir, LibDir + 'rtl\', LibDir + 'base\'] do
    begin
      var Found: TSearchRec;
      if FindFirst(Dir + AUnitName + '.ppu', faAnyFile, Found) = 0 then
      begin
        Result := Dir + Found.Name;
        FindClose(Found);
        Exit;
      end;
    end;
  end;

const
  { System, the mode unit every unit uses, the leak report, the types shared with the system's API and the system's
    services in terms the same on every system (another system's bottom package has a unit of that name) }
  BaseUnits: array[0..4] of string = ('System', 'objpas', 'System.Internal.LeakTrack', 'System.Internal.SharedTypes',
    'System.Internal.OsApi');
begin
  Result := True;
  var ListFile := PlatformDir + 'source\rtl\rtl-os-users.txt';
  var Allowed := autofree TStringList.Create;
  Allowed.CaseSensitive := False;
  var Lines := autofree TStringList.Create;
  if FileExists(ListFile) then
    Lines.LoadFromFile(ListFile, TEncoding.UTF8);
  for var Line in Lines do
    if (Trim(Line) <> '') and not Trim(Line).StartsWith('#') then
      Allowed.Add(Trim(Line));

  var SystemUnits := autofree PackageUnitNames(RedistDir + FplName('rtlwin'));
  SystemUnits.CaseSensitive := False;
  for var UnitName in BaseUnits do
  begin
    var Index := SystemUnits.IndexOf(UnitName);
    if Index >= 0 then
      SystemUnits.Delete(Index);
  end;
  SystemUnits.Sorted := True;

  var Units := autofree PackageUnitNames(RedistDir + FplName('rtl'));
  Units.CaseSensitive := False;
  for var ExportedName in Units do
  begin
    var Ppu := FindPpu(ExportedName);
    if Ppu = '' then
    begin
      AddDiag(ListFile, 0, 0, 'error', 'LUMI0022', Format('the rtl unit %s has no ppu to check', [ExportedName]));
      Result := False;
      Continue;
    end;
    var UnitName := ChangeFileExt(ExtractFileName(Ppu), '');
    var Used := '';
    for var UsedUnit in PpuUsedUnits(Ppu) do
      if SystemUnits.IndexOf(UsedUnit) >= 0 then
        Used := Used + (if Used <> '' then ', ' else '') + UsedUnit;
    var Listed := Allowed.IndexOf(UnitName) >= 0;
    if (Used <> '') and not Listed then
    begin
      AddDiag(ListFile, 0, 0, 'error', 'LUMI0022', Format('the rtl unit %s uses the system''s API (%s): rtl is the ' +
        'same on every system; go through an abstraction, or move the unit to a system''s package', [UnitName, Used]));
      Result := False;
    end
    else if (Used = '') and Listed then
    begin
      AddDiag(ListFile, 0, 0, 'error', 'LUMI0022',
        Format('the rtl unit %s no longer uses the system''s API: take it off the list', [UnitName]));
      Result := False;
    end;
  end;
  for var UnitName in Allowed do
    if Units.IndexOf(UnitName) < 0 then
    begin
      AddDiag(ListFile, 0, 0, 'error', 'LUMI0022', Format('%s is not an rtl unit: take it off the list', [UnitName]));
      Result := False;
    end;
end;

{ the platform's packages stamped with their binary interface (LumiAbi): each one's from its units' ppus, then
  each one's with the ones of the packages it requires }
function StampPlatformPackages(const APackages, AWritten: array of string): Boolean;
begin
  Result := True;
  var Own := TStringList.Create;
  try
    for var Package in APackages do
      Own.Values[Package] := UnitsAbi(PackageUnits(PlatformDpk(Package)), [LibDir, LibDir + 'rtl', LibDir + 'base']);
    for var Package in AWritten do
    begin
      var Abi := Default(TPackageAbi);
      Abi.Own := Own.Values[Package];
      for var Required in PackageRequires(PlatformDpk(Package)) do
      begin
        Abi.Names := Abi.Names + [Required];
        Abi.Abis := Abi.Abis + [Own.Values[Required]];
      end;
      if (Abi.Own = '') or not WritePackageAbi(RedistDir + FplName(Package), Abi) then
      begin
        AddDiag(RedistDir + FplName(Package), 0, 0, 'error', 'LUMI0008', 'cannot stamp the package''s interface');
        Result := False;
      end;
    end;
  finally
    Own.Free;
  end;
end;

{ ADir and the folders under it with sources (not language files, resources, syntax definitions, data or tools) }
function SourceTree(const ADir: string): TStringArray;
begin
  Result := [ADir];
  var Found: TSearchRec;
  if FindFirst(ADir + '\*', faDirectory, Found) = 0 then
  try
    repeat
      var Skipped := (Found.Name = '.') or (Found.Name = '..');
      for var Name in ['Highlighters', 'res', 'lang', 'data', 'tools'] do
        Skipped := Skipped or SameText(Found.Name, Name);
      if (Found.Attr and faDirectory <> 0) and not Skipped then
        Result := Result + SourceTree(ADir + '\' + Found.Name);
    until FindNext(Found) <> 0;
  finally
    FindClose(Found);
  end;
end;

{ the design-time packages: one per run-time package with components (source\vcl\dcl*.fpk, written by
  tools\dcl\gen_dcl.py), loaded by a design host (the IDE, lumidesign), never copied next to an application }
function DesignPackages: TStringArray;
var
  SR: TSearchRec;
begin
  Result := nil;
  var Names := TStringList.Create;
  try
    Names.Sorted := True;
    if FindFirst(PlatformDir + 'source\vcl\dcl*.fpk', faAnyFile, SR) = 0 then
    try
      repeat
        Names.Add(ChangeFileExt(SR.Name, ''));
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
    { a design package another one requires (dclvcldb: the data sets' editors) goes before it: by name, then
      each package after the design packages it requires }
    var Pending := TStringList.Create;
    try
      Pending.AddStrings(Names);
      while Pending.Count > 0 do
      begin
        var Placed := False;
        for var I := 0 to Pending.Count - 1 do
        begin
          var Ready := True;
          for var Needed in PackageRequires(PlatformDir + 'source\vcl\' + Pending[I] + '.fpk') do
            if (Pending.IndexOf(Needed) >= 0) and not SameText(Needed, Pending[I]) then
              Ready := False;
          if Ready then
          begin
            Result := Result + [Pending[I]];
            Pending.Delete(I);
            Placed := True;
            Break;
          end;
        end;
        if not Placed then
        begin
          { a cycle: the rest as it is (the build reports it) }
          for var Name in Pending do
            Result := Result + [Name];
          Break;
        end;
      end;
    finally
      Pending.Free;
    end;
  finally
    Names.Free;
  end;
end;

{ The visual library (ControlPackages), built with the library's profile (source\vcl\vcl.cfg) as build-studio builds
  the IDE's: the contained units in one compiler run, then each package (separate runs rebuild a shared unit after
  another was compiled against it - docs\compiler-backlog.md). }
function PackageStale(const AFpk: string): Boolean; forward;

function BuildControls: Boolean;
begin
  { line tables only, in a file of its own (as rtl.cfg for the RTL): the error window's file and line. Full DWARF
    does not link a package holding a threadvar (docs\compiler-backlog.md, FPC_THREADVAR_RELOCATE) }
  var Profile: TStringArray := ['@' + PlatformDir + 'source\net\net.cfg', '-gw3', '-goDWARFLINETABLESONLY'];
  var Lines := TStringList.Create;
  try
    Lines.LoadFromFile(PlatformDir + 'source\vcl\vcl.cfg');
    for var Line in Lines do
      if (Trim(Line) <> '') and not Trim(Line).StartsWith('#') then
        Profile := Profile + [Trim(Line)];
  finally
    Lines.Free;
  end;

  { the platform's units from their ppus here first (lib\win64 is searched before the sources); Lumi, the platform
    in one name, is in source\vcl with the standard controls }
  var Paths: TStringArray := [LibDir, PlatformDir + 'tools\common'] + SourceTree(PlatformDir + 'source\vcl') +
    [PlatformDir + 'source\system', PlatformDir + 'source\data', PlatformDir + 'source\net',
    PlatformDir + 'source\ai', PlatformDir + 'source\ToolsAPI'];
  var Contained: TStringArray := nil;
  for var Package in ControlPackages do
    Contained := Contained + PackageUnits(PlatformDir + 'source\vcl\' + Package.Name + '.fpk');
  var Driver := LibDir + 'controls_all.pas';
  with TStringList.Create do
  try
    Add('unit controls_all;');
    Add('');
    Add('interface');
    Add('');
    Add('uses');
    Add('  ' + string.Join(','#13#10'  ', Contained) + ';');
    Add('');
    Add('implementation');
    Add('');
    Add('end.');
    WriteBOM := False;
    SaveToFile(Driver, TEncoding.UTF8);
  finally
    Free;
  end;

  Result := Compile(Driver, Profile, LibDir, LibDir, Paths, False);
  for var Package in ControlPackages do
    if Result and PackageStale(PlatformDir + 'source\vcl\' + Package.Name + '.fpk') then
      Result := Compile(PlatformDir + 'source\vcl\' + Package.Name + '.fpk', ['-WB' + Package.Base] + Profile, LibDir,
        LibDir, Paths, False);
  DeleteFile(Driver);
end;

const
  DESIGN_PLACE = $180000000;

function PackageBase(const AName: string): string;
begin
  for var Package in OtherPackages do
    if Package.Name = AName then
      Exit(Package.Base);
  raise Exception.Create('no image base for ' + AName + ': OtherPackages in lumi.pas');
end;

{ ---- lumi lib builds only what changed ----
  The key (LibKey) names what every package depends on besides its own units: the compiler, the settings, the lists
  of units, the RTL's sources and what is not Pascal (forms, resources, include files). The same key as the last
  build's: the library is kept, the compiler compiles the units whose sources changed and those built on them (it
  knows by their interfaces), and a package is linked again when a unit of its own was compiled or a package it
  requires was linked. Another key, or lumi lib --all: everything from nothing, as before. }
const
  LibBuildVersion = '2';   { raise when lumi lib builds another way }
  LibKeyFile = 'lib.key';

var
  LibIncremental: Boolean;
  LibLinked: Integer;   { how many packages the last BuildLib linked }

function FileTime(const AFile: string): Int64; forward;
procedure WriteUtf8(const AFile, AText: string); forward;

function FileMark(const AFile: string): string;
var
  D: TWin32FileAttributeData;
begin
  Result := ExtractFileName(AFile) + '|absent';
  if GetFileAttributesExW(PWideChar(UnicodeString(AFile)), GetFileExInfoStandard, @D) then
    Result := Format('%s|%d|%d', [ExtractFileName(AFile), Int64(D.nFileSizeHigh) shl 32 or D.nFileSizeLow,
      Int64(D.ftLastWriteTime.dwHighDateTime) shl 32 or D.ftLastWriteTime.dwLowDateTime]);
end;

{ the files of a folder and those under it: how many, and the newest one's time - of the Pascal sources (APascal)
  or of everything else }
procedure TreeMark(const ADir: string; APascal: Boolean; var ACount: Integer; var ANewest: Int64);
var
  Found: TSearchRec;
begin
  if FindFirst(ADir + '\*', faAnyFile, Found) = 0 then
  try
    repeat
      if (Found.Name = '.') or (Found.Name = '..') then
        Continue;
      if Found.Attr and faDirectory <> 0 then
        TreeMark(ADir + '\' + Found.Name, APascal, ACount, ANewest)
      else
      begin
        var Extension := LowerCase(ExtractFileExt(Found.Name));
        var IsPascal := (Extension = '.pas') or (Extension = '.pp');
        { what no package is built from (the language files are read at run time) }
        if (Extension = '.md') or (Extension = '.py') or (Extension = '.bak') or (Extension = '.lang') then
          Continue;
        if IsPascal = APascal then
        begin
          Inc(ACount);
          var Time := FileTime(ADir + '\' + Found.Name);
          if Time > ANewest then
            ANewest := Time;
        end;
      end;
    until FindNext(Found) <> 0;
  finally
    FindClose(Found);
  end;
end;

function LibKey: string;
begin
  var Lines := TStringList.Create;
  try
    Lines.Add('version ' + LibBuildVersion);
    Lines.Add(Compiler + ' ' + FileMark(Compiler));
    Lines.Add(FileMark(ToolchainUnits + 'rtl\system.ppu'));
    { the last is in its unit ($embedstr): the compiler does not see that it changed }
    for var Setting in ['platform.cfg', 'source\net\net.cfg', 'source\vcl\vcl.cfg', 'source\package.inc',
      'source\vcl\Launcher\Launcher.Texts.en.lang'] do
      Lines.Add(FileMark(PlatformDir + Setting));
    { the lists of units }
    for var Folder in ['rtl', 'data', 'net', 'ai', 'report', 'vcl', 'testing'] do
    begin
      var Found: TSearchRec;
      var Packages := TStringList.Create;
      try
        if FindFirst(PlatformDir + 'source\' + Folder + '\*.fpk', faAnyFile, Found) = 0 then
        try
          repeat
            Packages.Add(FileMark(PlatformDir + 'source\' + Folder + '\' + Found.Name));
          until FindNext(Found) <> 0;
        finally
          FindClose(Found);
        end;
        Packages.Sort;
        Lines.AddStrings(Packages);
      finally
        Packages.Free;
      end;
    end;
    { the RTL and what is built unit by unit with it (rtl, rtlwinx, dbrtl, compress, ripgrep, testing): any change
      there builds everything }
    var Count := 0;
    var Newest: Int64 := 0;
    TreeMark(PlatformDir + 'source\rtl', True, Count, Newest);
    TreeMark(PlatformDir + 'source\testing', True, Count, Newest);
    for var Package in ['rtl', 'rtlwinx', 'dbrtl', 'compress'] do
      for var UnitName in PackageUnits(PlatformDir + 'source\rtl\' + Package + '.fpk') do
        for var Folder in ['net', 'system'] do
          if FileExists(PlatformDir + 'source\' + Folder + '\' + UnitName + '.pas') then
          begin
            Inc(Count);
            Newest := Max(Newest, FileTime(PlatformDir + 'source\' + Folder + '\' + UnitName + '.pas'));
          end;
    Newest := Max(Newest, FileTime(PlatformDir + 'source\system\System.RipGrep.pas'));
    Lines.Add(Format('rtl %d %d', [Count, Newest]));
    { what is not Pascal: forms, resources, include files, language files - the compiler does not see all of them }
    Count := 0;
    Newest := 0;
    for var Folder in ['rtl', 'vcl', 'system', 'data', 'net', 'ai', 'report', 'ToolsAPI', 'testing'] do
      TreeMark(PlatformDir + 'source\' + Folder, False, Count, Newest);
    Lines.Add(Format('other %d %d', [Count, Newest]));
    Result := Lines.Text;
  finally
    Lines.Free;
  end;
end;

function NameIn(const AName: string; const ANames: TStringArray): Boolean;
begin
  Result := False;
  for var Name in ANames do
    if SameText(Name, AName) then
      Exit(True);
end;

function LibKeyKept: Boolean;
begin
  Result := False;
  if FileExists(LibDir + LibKeyFile) then
    with TStringList.Create do
    try
      LoadFromFile(LibDir + LibKeyFile, TEncoding.UTF8);
      Result := Text = LibKey;
    finally
      Free;
    end;
end;

{ linked again: a unit of its own was compiled after it, or a package it requires was linked after it }
function PackageStale(const AFpk: string): Boolean;
begin
  if not LibIncremental then
    Exit(True);
  var Name := ChangeFileExt(ExtractFileName(AFpk), '');
  var Mark := LibDir + Name + '.fcp';
  if not FileExists(Mark) or not FileExists(RedistDir + FplName(Name)) then
    Exit(True);
  var MarkTime := FileTime(Mark);
  for var UnitName in PackageUnits(AFpk) do
    if FileTime(LibDir + UnitName + '.ppu') > MarkTime then
      Exit(True);
  for var Required in PackageRequires(AFpk) do
    if FileTime(LibDir + Required + '.fcp') > MarkTime then
      Exit(True);
  Result := False;
end;

{ a design package's units are compiled one by one (each anew): only when a source of its own is newer than it, or
  a package it requires was linked after it }
function DesignPackageStale(const AFpk, ASourceDir: string): Boolean;
begin
  Result := PackageStale(AFpk);
  if not Result then
  begin
    var MarkTime := FileTime(LibDir + ChangeFileExt(ExtractFileName(AFpk), '.fcp'));
    for var UnitName in PackageUnits(AFpk) do
      if FileTime(ASourceDir + '\' + UnitName + '.pas') > MarkTime then
        Exit(True);
  end;
end;

{ A package of the platform's own units (dbsql, net, dbrest, dataexport, dataexcel): its units in one run, through a
  driver unit naming them all, then the package. Compiled one by one, a unit compiled again as a main file leaves the
  ones built on it out of date (internal error 2026032615). }
function BuildPackage(const AFpk, ABase: string; const AOptions, APaths: TStringArray): Boolean;
begin
  var Name := ChangeFileExt(ExtractFileName(AFpk), '');
  var Driver := LibDir + Name + '_all.pas';
  with TStringList.Create do
  try
    Add('unit ' + Name + '_all;');
    Add('');
    Add('interface');
    Add('');
    Add('uses');
    Add('  ' + string.Join(','#13#10'  ', PackageUnits(AFpk)) + ';');
    Add('');
    Add('implementation');
    Add('');
    Add('end.');
    WriteBOM := False;
    SaveToFile(Driver, TEncoding.UTF8);
  finally
    Free;
  end;
  Result := Compile(Driver, AOptions, LibDir, LibDir, APaths, False);
  if Result and PackageStale(AFpk) then
    Result := Compile(AFpk, ['-WB' + ABase] + AOptions, LibDir, LibDir, APaths, False);
  DeleteFile(Driver);
end;

function LibReady: Boolean; forward;

function BuildLib: Boolean;
var
  UIDir, DataDir, RtlDir, Win32Dir, DesignDir, ToolsApiDir, NetDir, WinDir, TestingDir, P, Src: string;
  U: string;
  All: TStringArray;
  Index: TStringList;
  Win32Units: TStringList;
begin
  BuildingLib := True;
  { Delphi's layout: source\rtl (the Windows bindings in rtl\win32), vcl, system, net, data, ToolsAPI }
  UIDir := PlatformDir + 'source\vcl';
  Win32Dir := PlatformDir + 'source\rtl\win32';
  DataDir := PlatformDir + 'source\data';
  RtlDir := PlatformDir + 'source\rtl';
  { the design-time units of the visual library (dcl*.fpk) are with it in source\vcl }
  DesignDir := PlatformDir + 'source\vcl';
  ToolsApiDir := PlatformDir + 'source\ToolsAPI';
  NetDir := PlatformDir + 'source\net';
  TestingDir := PlatformDir + 'source\testing';
  { the sources as they are now: one saved while this builds is not in it, and the next lumi lib has to see that }
  var KeyAtStart := if LibIncremental then '' else LibKey;
  { the Delphi-named Windows units (Winapi.*), all in one folder }
  WinDir := PlatformDir + 'source\rtl\win';
  ForceDirectories(LibDir);
  ForceDirectories(RedistDir);
  if LibIncremental then
    Say('  lib: only what changed (lumi lib --all builds everything)')
  else
  begin
    { the key is written when all of it is built: a build that stops half way starts from nothing again }
    DeleteFile(LibDir + LibKeyFile);
    ClearDir(LibDir);
    { and the RTL's units: a unit no longer built must not stay to be found }
    ClearDir(LibDir + 'rtl\');
    ClearDir(RedistDir);
  end;
  Say('  lib: rtlwin, rtl, rtlwinx, dbrtl, dbsql, dataexport, dataexcel, sheet, report, compress, ripgrep, audio, script, reportscript, barcode, reportbarcode, netbase, tlsbase, httpbase, httptls, httpserver, net, nettls, nethttp, netserver, phonelink, netapiclient, scriptnet, ai, aitesting, dbrest, reportdata, vcl, vclctrls, vclgrid, vcldb, vcleditor*, vcllottie, vclwebview, vclterminal, vclmermaid, vclscript, vclchartbase, vclchart, vclx, vclsheet, vclreport, appshell, vclshell, vclai, vclphonelink, vcllauncher, designide, testing -> ' + LibDir);
  { first the RTL's units (source\rtl) with the Windows API bindings (source\rtl\win32) they call through winrtl }
  Result := True;
  if not LibIncremental then
  begin
  Result := BuildRtl;
  if not Result then
    Exit;
  { the system's package below the rtl: System, System.Internal.SharedTypes, Win32.*, System.Internal.WinRtl and the Windows units with their
    Delphi-named wrapper (Winapi.Windows, source\rtl\win) }
  { Winapi.Windows (and the other Winapi.* units FPC's units use in place of its windows unit) were built with
    the RTL above, in lib\win64\rtl: built again here they would be a second unit of the same name }
  Result := Compile(RtlDir + '\rtlwin.fpk', ['-WB' + PackageBase('rtlwin')], LibDir, LibDir, [LibDir, RtlDir], False);
  if not Result then
    Exit;
  { order: contained units without -FP, then the package, then the next one }
  { the platform's JSON and HTTP (source\net, rtl.fpk's units after the RTL's) and the Delphi-named
    Windows units they use (source\rtl\win); SC's sources name the RTL as Delphi does: net.cfg }
  { (and the platform's own units beside rtl.fpk) }
  { a unit already compiled in this run (a unit before it in rtl.fpk uses it) is not compiled again: compiled as the
    main file it gets a new .ppu, the units built on it are then out of date and the package's compile wants them
    compiled again (internal error 2026032615: System.Settings over System.Yaml, 2026-12-09) }
  var LibStarted := DateTimeToFileDate(Now) - 2;
  for U in PackageUnits(RtlDir + '\rtl.fpk') do
    if Result and not FileExists(LibDir + 'rtl\' + U + '.ppu') and
      not (FileExists(LibDir + U + '.ppu') and (FileAge(LibDir + U + '.ppu') >= LibStarted)) then
      { (the platform's System.* beside them: source\system holds the visual library's too) }
      for var Dir in [NetDir, PlatformDir + 'source\system', RtlDir] do
        if FileExists(Dir + '\' + U + '.pas') then
        begin
          Result := Compile(Dir + '\' + U + '.pas', ['@' + NetDir + '\net.cfg'], LibDir, LibDir,
            [NetDir, PlatformDir + 'source\system', RtlDir, LibDir], False);
          Break;
        end;
  if Result then
    Result := Compile(RtlDir + '\rtl.fpk', ['-WB' + PackageBase('rtl'), '@' + NetDir + '\net.cfg'],
      LibDir, LibDir, [LibDir, NetDir, PlatformDir + 'source\system', RtlDir], False);
  { the Windows-only units over rtl (registry, COM, the shell's interfaces): built with the RTL above, but for the
    platform's own beside them (source\system), first, as rtl.fpk's }
  if Result then
    for U in PackageUnits(RtlDir + '\rtlwinx.fpk') do
      if Result and FileExists(PlatformDir + 'source\system\' + U + '.pas') then
        Result := Compile(PlatformDir + 'source\system\' + U + '.pas', ['@' + NetDir + '\net.cfg'], LibDir, LibDir,
          [NetDir, PlatformDir + 'source\system', RtlDir, LibDir], False);
  if Result then
    Result := Compile(RtlDir + '\rtlwinx.fpk', ['-WB' + PackageBase('rtlwinx')], LibDir, LibDir, [LibDir, RtlDir], False);
  { the database runtime (Delphi's dbrtl): the Data.* units of source\rtl\data, built with the RTL above }
  { (the platform's own units beside dbrtl.fpk, Data.JsonDataSet: built first as the rtl.fpk's are, with SC's
    naming of the RTL - net.cfg - a unit first built inside the package's compile ends in an internal error) }
  { (source\rtl\data's units - Data.DB, FmtBcd ... - are not in the RTL's own build (units.txt): they are built here,
    in the platform's mode as every platform source, with no $mode of their own) }
  if Result then
  begin
    CheckModes([RtlDir, RtlDir + '\data']);
    Result := ErrorCount = 0;
  end;
  if Result then
    for U in PackageUnits(RtlDir + '\dbrtl.fpk') do
      if Result and FileExists(RtlDir + '\' + U + '.pas') then
        Result := Compile(RtlDir + '\' + U + '.pas', ['@' + NetDir + '\net.cfg'], LibDir, LibDir,
          [NetDir, PlatformDir + 'source\system', RtlDir, RtlDir + '\data', LibDir], False);
  if Result then
    Result := Compile(RtlDir + '\dbrtl.fpk', ['-WB' + PackageBase('dbrtl')], LibDir, LibDir, [LibDir, RtlDir, RtlDir + '\data'],
      False);
  end;   { not LibIncremental: the RTL, rtlwin, rtl, rtlwinx, dbrtl }
  { the database components (source\data's Data.Sql.*, SC's) }
  if Result then
    { System.SqlMapper is in source\system: the lumi tool compiles it in as well ("sqlMappers") }
    Result := BuildPackage(DataDir + '\dbsql.fpk', PackageBase('dbsql'), ['@' + NetDir + '\net.cfg'],
      [LibDir, DataDir, PlatformDir + 'source\system']);
  { exporting rows (Data.Export.*) and the xlsx engine: over rtl alone - the grids require it }
  if Result then
    Result := BuildPackage(DataDir + '\dataexport.fpk', PackageBase('dataexport'), ['@' + NetDir + '\net.cfg'], [LibDir, DataDir]);
  { Excel and a database (Data.Excel.*, SC's): over dbsql and dataexport }
  if Result then
    Result := BuildPackage(DataDir + '\dataexcel.fpk', PackageBase('dataexcel'), ['@' + NetDir + '\net.cfg'], [LibDir, DataDir]);
  { spreadsheets without the screen (Data.Sheet.*): over dataexport's xlsx engine; vclsheet is over it }
  if Result then
    Result := BuildPackage(DataDir + '\sheet.fpk', PackageBase('sheet'), ['@' + NetDir + '\net.cfg'], [LibDir, DataDir]);
  { reports (source\report's Reporting.*): the engine and the PDF, over rtl and dbrtl; vclreport is over it }
  if Result then
    Result := BuildPackage(PlatformDir + 'source\report\report.fpk', PackageBase('report'), ['@' + NetDir + '\net.cfg'],
      [LibDir, PlatformDir + 'source\report']);
  { compression and archives (System.Compress and what is under it, over lumicompress.dll) }
  if not LibIncremental then
  begin
  if Result then
    Result := BuildPackage(RtlDir + '\compress.fpk', PackageBase('compress'), [],
      [LibDir, PlatformDir + 'source\system', RtlDir]);
  { searching many files (System.RipGrep over lumiripgrep.dll): its unit, then its package }
  if Result then
    Result := Compile(PlatformDir + 'source\system\System.RipGrep.pas', [], LibDir, LibDir,
      [LibDir, PlatformDir + 'source\system', RtlDir], False);
  if Result then
    Result := Compile(RtlDir + '\ripgrep.fpk', ['-WB' + PackageBase('ripgrep')], LibDir, LibDir,
      [LibDir, PlatformDir + 'source\system', RtlDir], False);
  end;   { not LibIncremental: compress, ripgrep }
  { recording and playing speech (System.Audio over lumiaudio.dll) }
  if Result then
    Result := BuildPackage(RtlDir + '\audio.fpk', PackageBase('audio'), [], [LibDir, PlatformDir + 'source\system', RtlDir]);
  { JavaScript without the screen (System.Script.QuickJS.* over lumiquickjs.dll): vclscript is over it }
  if Result then
    Result := BuildPackage(RtlDir + '\script.fpk', PackageBase('script'), [], [LibDir, PlatformDir + 'source\system', RtlDir]);
  { a report's script (Reporting.Script): over report and script, so that report itself needs no native library }
  if Result then
    Result := BuildPackage(PlatformDir + 'source\report\reportscript.fpk', PackageBase('reportscript'),
      ['@' + NetDir + '\net.cfg'], [LibDir, PlatformDir + 'source\report']);
  { barcodes without the screen (System.Barcode.* over lumibarcode.dll): vclbarcode's controls are over it }
  if Result then
    Result := BuildPackage(RtlDir + '\barcode.fpk', PackageBase('barcode'), [], [LibDir, PlatformDir + 'source\system', RtlDir]);
  { a report's barcodes (Reporting.Barcode): over report and barcode, so that report itself needs no native library }
  if Result then
    Result := BuildPackage(PlatformDir + 'source\report\reportbarcode.fpk', PackageBase('reportbarcode'),
      ['@' + NetDir + '\net.cfg'], [LibDir, PlatformDir + 'source\report']);
  { the network (source\net), out of the rtl, by what it does (NetPackages): connections, TLS (OpenSSL) and HTTP; the clients
    and what servers share over them; a phone in the same network; the API client tool's engine; a
    script's WebSocket }
  for var NetPackage in NetPackages do
    if Result then
      Result := BuildPackage(NetDir + '\' + NetPackage.Name + '.fpk', NetPackage.Base, ['@' + NetDir + '\net.cfg'],
        [LibDir, NetDir, PlatformDir + 'source\system', RtlDir]);
  { the REST data components (source\data's Data.Rest.*): over net and dbrtl }
  if Result then
    Result := BuildPackage(DataDir + '\dbrest.fpk', PackageBase('dbrest'), ['@' + NetDir + '\net.cfg'], [LibDir, DataDir, NetDir]);
  { a report's data module (Reporting.Sources): over report, dbsql and nethttp, so that report itself opens nothing }
  if Result then
    Result := BuildPackage(PlatformDir + 'source\report\reportdata.fpk', PackageBase('reportdata'),
      ['@' + NetDir + '\net.cfg'], [LibDir, PlatformDir + 'source\report']);
  { asking an AI service (source\ai): over nethttp; and the pretended service for tests }
  if Result then
    Result := BuildPackage(PlatformDir + 'source\ai\ai.fpk', PackageBase('ai'), ['@' + NetDir + '\net.cfg'],
      [LibDir, PlatformDir + 'source\ai', NetDir]);
  if Result then
    Result := BuildPackage(PlatformDir + 'source\ai\aitesting.fpk', PackageBase('aitesting'), ['@' + NetDir + '\net.cfg'],
      [LibDir, PlatformDir + 'source\ai', NetDir]);
  { the visual library: ui (the base), data, controls }
  if Result then
    Result := BuildControls;
  { unit tests: fpcunit's units (source\testing, in FPC's own modes) and the runner, then their package }
  if not LibIncremental then
  begin
  for U in PackageUnits(TestingDir + '\testing.fpk') do
    if Result then
      Result := Compile(TestingDir + '\' + U + IfThen(FileExists(TestingDir + '\' + U + '.pp'), '.pp', '.pas'), [],
        LibDir, LibDir, [TestingDir, LibDir], False);
  if Result then
    Result := Compile(TestingDir + '\testing.fpk', ['-WB' + PackageBase('testing')], LibDir, LibDir, [TestingDir, LibDir], False);
  end;
  { tests of forms written in JavaScript: over testing and vclscript }
  if Result then
    Result := BuildPackage(TestingDir + '\scripttesting.fpk', PackageBase('scripttesting'), [], [LibDir, TestingDir]);
  { design time: each run-time package's registration for a design host's palette, its units then the package
    (image bases from 180000000 up, 16 MB apart) }
  var DesignBase: Int64 := DESIGN_PLACE;
  for P in DesignPackages do
  begin
    if Result and not DesignPackageStale(DesignDir + '\' + P + '.fpk', DesignDir) then
    begin
      Inc(DesignBase, PLACE_STEP);
      Continue;
    end;
    for U in PackageUnits(DesignDir + '\' + P + '.fpk') do
      if Result then
        Result := Compile(DesignDir + '\' + U + '.pas', ['-gw3', '-goDWARFLINETABLESONLY'], LibDir, LibDir,
          [LibDir, DesignDir], False);
    if Result then
      Result := Compile(DesignDir + '\' + P + '.fpk', ['-WB' + IntToHex(DesignBase, 9), '-gw3', '-goDWARFLINETABLESONLY'], LibDir, LibDir, [LibDir, DesignDir], False);
    Inc(DesignBase, PLACE_STEP);
  end;
  if not Result then
    Exit;
  { the packages go where applications and design hosts load them from;
    the suffix is recorded for builds, which do not read the sources }
  PackageSuffix := ReadPackageSuffix(PlatformDir + 'source\package.inc');
  with TStringList.Create do
  try
    Text := PackageSuffix;
    WriteBOM := False;
    SaveToFile(LibDir + 'package.suffix');
  finally
    Free;
  end;
  All := nil;
  for P in PlatformPackages do All := All + [P];
  for P in DesignPackages do All := All + [P];
  { the symbol index of what the library offers: UI, Data, the Windows API, Net }
  Index := TStringList.Create;
  try
    IndexDir(PlatformDir + 'source\ToolsAPI', '', Index);
    IndexDir(PlatformDir + 'source\rtl\win32', '', Index);
    { the units of the packages an application links: the visual library's (but the designer's), data, the rtl's Net.*
      (source\vcl, data, net and system hold the IDE's units too: by package, not by folder) }
    var IndexedDirs := SourceTree(PlatformDir + 'source\vcl') + [PlatformDir + 'source\data', PlatformDir + 'source\net',
      PlatformDir + 'source\system', PlatformDir + 'source\ai', PlatformDir + 'source\report', PlatformDir + 'source\rtl'];
    var NetUnits: TStringArray := nil;
    for var RtlUnit in PackageUnits(PlatformDir + 'source\rtl\rtl.fpk') do
      if FileExists(PlatformDir + 'source\net\' + RtlUnit + '.pas') or
        FileExists(PlatformDir + 'source\system\' + RtlUnit + '.pas') then
        NetUnits := NetUnits + [RtlUnit];
    var ControlUnits: TStringArray := nil;
    for var Package in ControlPackages do
      if Package.Name <> 'designide' then
        ControlUnits := ControlUnits + PackageUnits(PlatformDir + 'source\vcl\' + Package.Name + '.fpk');
    { every package but the ones above, the Windows API's (source\rtl\win32 is indexed) and the designer's }
    var LibraryUnits: TStringArray := nil;
    for var LibraryPackage in PlatformPackages do
      if (LibraryPackage <> 'rtl') and (LibraryPackage <> 'rtlwin') and (LibraryPackage <> 'designide') and
        (LibraryPackage <> 'testing') and (LibraryPackage <> 'scripttesting') then
        for var PackageDir in ['rtl', 'data', 'net', 'report', 'ai'] do
          if FileExists(PlatformDir + 'source\' + PackageDir + '\' + LibraryPackage + '.fpk') then
            LibraryUnits := LibraryUnits + PackageUnits(PlatformDir + 'source\' + PackageDir + '\' + LibraryPackage + '.fpk');
    for var IndexedUnit in ControlUnits + LibraryUnits + NetUnits do
      for var IndexedDir in IndexedDirs do
        if FileExists(IndexedDir + '\' + IndexedUnit + '.pas') then
        begin
          IndexFile(IndexedDir + '\' + IndexedUnit + '.pas', IndexedUnit, Index);
          Break;
        end;
    { the dataset (Data.DB): the FPC RTL's sources }
    for var DataUnit in PackageUnits(PlatformDir + 'source\rtl\dbrtl.fpk') do
      if FileExists(PlatformDir + 'source\rtl\data\' + DataUnit + '.pas') then
      begin
        var DataSource := autofree TStringList.Create;
        DataSource.LoadFromFile(PlatformDir + 'source\rtl\data\' + DataUnit + '.pas', TEncoding.UTF8);
        var DataNames := autofree TStringList.Create;
        IndexInterface(DataSource.Text, DataUnit, DataNames);
        AddRtlNames(DataNames, Index);
      end;
    IndexRtl(Index);
    Index.Sorted := True;
    Index.Duplicates := dupIgnore;
    Index.WriteBOM := False;
    Index.SaveToFile(LibDir + 'symbols.txt', TEncoding.UTF8);
  finally
    Index.Free;
  end;
  { the packages linked in this run: all of them, or the stale ones }
  var Linked: TStringArray := nil;
  for P in All do
  begin
    if LibIncremental and not FileExists(LibDir + FplName(P)) then
      Continue;
    Linked := Linked + [P];
    DeleteFile(RedistDir + FplName(P));
    DeleteFile(RedistDir + ChangeFileExt(FplName(P), '.dbg'));
    if not RenameFile(LibDir + FplName(P), RedistDir + FplName(P)) then
    begin
      AddDiag(LibDir + FplName(P), 0, 0, 'error', 'LUMI0007', 'cannot move the package to ' + RedistDir);
      Exit(False);
    end;
    { its debug information is in it, compressed: the error window's file and line (lumi dbg slim) }
    var Before, After: Int64;
    if not SlimDebugFile(RedistDir + FplName(P), Before, After) then
    begin
      AddDiag(RedistDir + FplName(P), 0, 0, 'error', 'LUMI0007', 'its debug information was not made smaller');
      Exit(False);
    end;
  end;
  if LibIncremental then
    if Length(Linked) = 0 then
      Say('  lib: nothing changed')
    else
      Say('  lib: linked ' + string.Join(', ', Linked));
  if not StampPlatformPackages(All, Linked) then
    Result := False;
  if Length(Linked) > 0 then
  begin
    { every package finds what it imports from the others }
    for P in All do
      if not CheckPackageImports(RedistDir + FplName(P), [RedistDir]) then
        Result := False;
    if not CheckDuplicateUnits(All) then
      Result := False;
    if not CheckRtlLayer then
      Result := False;
  end;
  LibLinked := Length(Linked);
  { bin is what programs run on while they are developed (lumi, lumiStudio and lumidbg put it first on the
    path of what they start): the packages with their debug information, and the native libraries }
  ForceDirectories(RuntimeDir);
  for P in All do
  begin
    { one not linked in this run is in bin already, unless an earlier run could not replace it there (in use): a copy
      has the time of its original }
    if LibIncremental and not NameIn(P, Linked) and FileExists(RuntimeDir + FplName(P))
      and (FileTime(RuntimeDir + FplName(P)) = FileTime(RedistDir + FplName(P))) then
      Continue;
    { a package a running program holds (the IDE open on bin) is not replaced: said, and the build fails - else
      bin keeps the old library while the build reports ok and a fix seems not to work }
    if not CopyFile(PChar(RedistDir + FplName(P)), PChar(RuntimeDir + FplName(P)), False) then
    begin
      WriteLn(ErrOutput, 'lib: ', RuntimeDir + FplName(P), ' not replaced (in use - close the program running on bin)');
      Result := False;
    end;
    { one of an earlier library, whose packages had theirs apart: lumidbg would read it instead of the package }
    DeleteFile(RuntimeDir + ChangeFileExt(FplName(P), '.dbg'));
  end;
  CopyNativeLibraries(RuntimeDir);
  if Result and not LibIncremental then
    WriteUtf8(LibDir + LibKeyFile, KeyAtStart);
end;

{$REGION 'the library for Linux'}

const
  { the toolchain's units the library for Linux stands on: System's, and those over the kernel and the C library that
    rtllinux holds }
  LinuxBaseUnits: array[0..19] of string = ('system', 'objpas', 'sysinit', 'sysdelay', 'fpintres', 'unix', 'unixtype',
    'unixutil', 'baseunix', 'syscall', 'cthreads', 'ctypes', 'linux', 'errors', 'dl', 'initc', 'pthreads', 'cwstring',
    'unixcp', 'dynlibs');

{ The toolchain builds for Linux: its units, its linker and the libraries to link against are there. False: told. }
function HasLinuxToolchain: Boolean;
begin
  Result := False;
  var Folder := IncludeTrailingPathDelimiter(ToolchainDir);
  for var Needed in [ToolchainUnits + 'rtl\system.ppu', Folder + 'bin\x86_64-win64\x86_64-linux-ld.exe',
    Folder + 'sysroot\x86_64-linux\usr\lib64'] do
    if not FileExists(Needed) and not DirectoryExists(Needed) then
    begin
      AddDiag(Needed, 0, 0, 'error', 'LUMI0101', 'this toolchain does not build for Linux: ' + Needed + ' is not there ' +
        '(MoonCompiler: scripts\linux-target\Add-LinuxTarget.ps1)');
      Exit;
    end;
  Result := True;
end;

{ what the library for Linux is built from, as a text: the same text, the same library }
function LinuxLibKey: string;
begin
  var Lines := autofree TStringList.Create;
  Lines.Add('version ' + LibBuildVersion);
  Lines.Add(FileMark(ParamStr(0)));
  Lines.Add(Compiler + ' ' + FileMark(Compiler));
  Lines.Add(FileMark(ToolchainUnits + 'rtl\system.ppu'));
  Lines.Add(FileMark(PlatformDir + 'platform.cfg'));
  Lines.Add(FileMark(PlatformDir + 'source\package.inc'));
  for var Folder in ['rtl', 'data', 'net', 'ai', 'report', 'testing', 'system'] do
    for var IsPascal in [True, False] do
    begin
      var Count := 0;
      var Newest: Int64 := 0;
      TreeMark(PlatformDir + 'source\' + Folder, IsPascal, Count, Newest);
      Lines.Add(Format('%s %d %d', [Folder, Count, Newest]));
    end;
  Result := Lines.Text;
end;

procedure CopyLinuxBase(const ABaseDir: string);
begin
  for var UnitName in LinuxBaseUnits do
    for var Extension in ['.ppu', '.o'] do
      CopyFile(PChar(ToolchainUnits + 'rtl\' + UnitName + Extension), PChar(ABaseDir + UnitName + Extension), False);
  for var Extension in ['.ppu', '.o'] do
    CopyFile(PChar(ToolchainUnits + 'rtl-extra\sockets' + Extension), PChar(ABaseDir + 'sockets' + Extension), False);
  { a program's start (si_*), and the native objects of System.ZLib and the regular expressions }
  for var Pattern in ['rtl\si_*.*', 'rtl\abitag.o', 'rtl\moonzlib_*.o', 'rtl\*.a', 'libpcre\libmoonpcre2.a'] do
  begin
    var Found: TSearchRec;
    if FindFirst(ToolchainUnits + Pattern, faAnyFile, Found) = 0 then
    try
      repeat
        CopyFile(PChar(ExtractFilePath(ToolchainUnits + Pattern) + Found.Name), PChar(ABaseDir + Found.Name), False);
      until FindNext(Found) <> 0;
    finally
      FindClose(Found);
    end;
  end;
end;

{ base.cfg of the library for Linux: the C library's memory manager is not taken, nor the toolchain's own - the
  programs run on the RTL's; every unit may go into a package (-Cg) }
procedure WriteLinuxBaseCfg;
begin
  var Cfg := autofree TStringList.Create;
  Cfg.Add('# lumi lib --target=linux64');
  for var Line in ['-Sgic', '-viwn', '-dPOSIX', '-dMOONCOMPILER_UNICODE_DEFAULT', '-dMOONCOMPILER_VANILLA_RUNTIME', '-Cg',
    '-Fu$THISCFGDIR\base', '-Fl$THISCFGDIR\base', '-Fo$THISCFGDIR\base', '-Fu$THISCFGDIR\rtl'] do
    Cfg.Add(Line);
  Cfg.WriteBOM := False;
  Cfg.SaveToFile(LibDir + 'base.cfg');
end;

{ The RTL's units for Linux, in one compiler run: those of units.txt, the Windows API's types and Delphi's names over them
  (sources that share code with Windows name them), each into lib\linux64\rtl. }
function BuildLinuxRtl: Boolean;
begin
  var SourceDir := PlatformDir + 'source\rtl\';
  var OutputDir := LibDir + 'rtl\';
  ForceDirectories(OutputDir);
  var Names: TArray<string> := nil;
  for var ListFile in [SourceDir + 'units.txt', SourceDir + 'win32\units.txt'] do
    for var Line in KnownLines(ListFile) do
      if not Line.StartsWith('#') then
        Names := Names + ['  ' + Line];
  var Found: TSearchRec;
  if FindFirst(SourceDir + 'win\Winapi.*.pas', faAnyFile, Found) = 0 then
  try
    repeat
      var Name := ChangeFileExt(Found.Name, '');
      { over COM and the shell }
      if not TRegEx.IsMatch(Name, 'ActiveX|ShlObj|MSXML|Credentials|WinRT') then
        Names := Names + ['  ' + Name];
    until FindNext(Found) <> 0;
  finally
    FindClose(Found);
  end;
  WriteUtf8(OutputDir + 'rtl_all.pas', 'unit rtl_all;' + #10#10 + 'interface' + #10#10 + 'uses' + #10 +
    string.Join(','#10, Names) + ';' + #10#10 + 'implementation' + #10#10 + 'end.' + #10);

  var BaseDir := LibDir + 'base\';
  var Arguments := TargetOptions + ['-n', '@' + SourceDir + 'rtl.cfg', '-Cg', '-Fu' + BaseDir, '-Fo' + BaseDir, '-Fl' + BaseDir,
    '-FNWinapi', '-FNSystem.Win', '-FNSystem', '-FNData', '-FU' + OutputDir, '-FE' + OutputDir, '-vq'];
  for var Folder in KnownLines(SourceDir + 'paths.txt') + ['win32'] do
    Arguments := Arguments + ['-Fu' + SourceDir + Folder, '-Fi' + SourceDir + Folder];
  var Output: string;
  Result := RunTool(Compiler, Arguments + [OutputDir + 'rtl_all.pas'], LibDir, Output) = 0;
  if Result then
    Exit;
  for var Line in Output.Split([#10]) do
    if (Pos('Error:', Line) > 0) or (Pos('Fatal:', Line) > 0) then
      AddDiag(OutputDir + 'rtl_all.pas', 0, 0, 'error', 'LUMI0002', Trim(Line));
  if ErrorCount = 0 then
    AddDiag(OutputDir + 'rtl_all.pas', 0, 0, 'error', 'LUMI0002', 'compiler failed: ' + Trim(Output));
end;

{ a package of the library for Linux: its units that are not compiled yet in one run, then the package }
function BuildLinuxPackage(const AName: string; const APaths: TStringArray): Boolean;
begin
  Result := True;
  var Source := PlatformDpk(AName);
  var Units: TStringArray := nil;
  for var UnitName in PackageUnits(Source) do
    if not FileExists(LibDir + 'base\' + UnitName + '.ppu') and not FileExists(LibDir + 'rtl\' + UnitName + '.ppu') then
      Units := Units + [UnitName];
  if Length(Units) > 0 then
  begin
    var Driver := LibDir + AName + '_all.pas';
    WriteUtf8(Driver, 'unit ' + AName + '_all;' + #10#10 + 'interface' + #10#10 + 'uses' + #10 + '  ' +
      string.Join(','#10'  ', Units) + ';' + #10#10 + 'implementation' + #10#10 + 'end.' + #10);
    Result := Compile(Driver, [], LibDir, LibDir, APaths, False);
    for var Extension in ['.pas', '.ppu', '.o'] do
      DeleteFile(ChangeFileExt(Driver, Extension));
  end;
  { 13028: System is in rtllinux, which a package over rtl need not name }
  { the packages under it are in the library, or in redist already when it is one of a folder added }
  Result := Result and Compile(Source, ['-vm13028', '-Fl' + RedistDir], LibDir, LibDir, APaths, False);
end;

{ no Windows API in a package for Linux: a unit that uses it compiles there, and its program would not start }
function CheckNoWindowsUnits(const APackages: TStringArray): Boolean;
begin
  Result := True;
  for var Package in APackages do
  begin
    var Units := autofree PackageUnitNames(RedistDir + FplName(Package));
    for var UnitName in Units do
      if UnitName.StartsWith('WIN32.') or UnitName.StartsWith('WINAPI.') then
      begin
        AddDiag(PlatformDpk(Package), 0, 0, 'error', 'LUMI0022', Format('%s uses %s, which is Windows'' API: leave it out ' +
          'for Linux ({$IFDEF MSWINDOWS})', [Package, UnitName]));
        Result := False;
        Break;
      end;
  end;
end;

{ the native libraries for Linux in AFolder, names only: SQLite's and PostgreSQL's drivers. third_party\linux64 is where
  third_party\src\db\linux makes them; an installed lumi has no such folder, only their copies in redist\linux64. }
function LinuxNatives(const AFolder: string): TStringArray;
begin
  Result := nil;
  var Found: TSearchRec;
  if FindFirst(AFolder + 'liblumi*.so', faAnyFile, Found) = 0 then
  try
    repeat
      Result := Result + [Found.Name];
    until FindNext(Found) <> 0;
  finally
    FindClose(Found);
  end;
end;

procedure CopyLinuxNatives;
begin
  var Source := PlatformDir + 'third_party\linux64\';
  var Natives := LinuxNatives(Source);
  for var Native in Natives do
    CopyFile(PChar(Source + Native), PChar(RedistDir + Native), False);
  if Length(Natives) = 0 then
    Say('  no database drivers for Linux: third_party\linux64 is empty (third_party\README.md says how they are built)');
end;

{ bin\linux64\lumidbg, the debugger lumiStudio starts in WSL for a program for Linux, when its source is here and newer }
function BuildLinuxDebugger: Boolean;
begin
  var Folder := PlatformDir + 'tools\lumidbg';
  Result := True;
  if not FileExists(Folder + '\lumidbg.lumiproj') then
    Exit;
  var Count := 0;
  var Newest: Int64 := 0;
  { its sources: the folder has its compiled units too }
  TreeMark(Folder, True, Count, Newest);
  var Program_ := RuntimeDir + TargetNames[btLinux64] + '\lumidbg';
  if FileExists(Program_) and (FileTime(Program_) >= FileTime(LibDir + LibKeyFile)) and (FileTime(Program_) >= Newest) then
    Exit;
  Say('  build ' + Folder);
  var Output := '';
  if RunTool(ParamStr(0), ['build', Folder, '--target=' + TargetNames[btLinux64]], Folder, Output) <> 0 then
  begin
    AddDiag(Folder, 0, 0, 'error', 'LUMI0086', Trim(Output));
    Result := False;
  end;
end;

{ lumi lib --target=linux64: lib\linux64 (units, package symbols) and redist\linux64 (lib<name>.so), from the same sources
  as Windows' library, which stays as it is. All of it or, when nothing it is made of changed, none. }
function BuildLinuxLib(AIsAll: Boolean): Boolean;
begin
  BuildingLib := True;
  if not HasLinuxToolchain then
    Exit(False);
  { as it is now: a source saved while this builds is not in it }
  var Key := LinuxLibKey;
  if not AIsAll and FileExists(LibDir + LibKeyFile) and (TFile.ReadAllText(LibDir + LibKeyFile, TEncoding.UTF8) = Key) then
  begin
    Say('  lib: nothing changed (' + LibDir + ')');
    CopyLinuxNatives;
    Exit(LibReady and BuildLinuxDebugger);
  end;

  ForceDirectories(LibDir + 'base\');
  ForceDirectories(RedistDir);
  DeleteFile(LibDir + LibKeyFile);
  for var Folder in [LibDir, LibDir + 'base\', LibDir + 'rtl\', RedistDir] do
    ClearDir(Folder);
  Say('  lib: ' + string.Join(', ', TargetPackages) + ' -> ' + LibDir);
  CopyLinuxBase(LibDir + 'base\');
  WriteLinuxBaseCfg;
  Result := BuildLinuxRtl;
  { a unit of source\system comes last: a package's own folder has its units }
  var Paths: TStringArray := [LibDir];
  for var Folder in ['rtl', 'rtl\data', 'data', 'net', 'ai', 'report', 'testing', 'system'] do
    Paths := Paths + [PlatformDir + 'source\' + Folder];
  for var Package in TargetPackages do
    Result := Result and BuildLinuxPackage(Package, Paths);
  if not Result then
    Exit;

  PackageSuffix := ReadPackageSuffix(PlatformDir + 'source\package.inc');
  WriteUtf8(LibDir + 'package.suffix', PackageSuffix);
  for var Package in TargetPackages do
    if not RenameFile(LibDir + FplName(Package), RedistDir + FplName(Package)) then
    begin
      AddDiag(LibDir + FplName(Package), 0, 0, 'error', 'LUMI0007', 'cannot move the package to ' + RedistDir);
      Exit(False);
    end
    { before its stamp: objcopy leaves that out }
    else if not SlimElf(RedistDir + FplName(Package)) then
    begin
      AddDiag(RedistDir + FplName(Package), 0, 0, 'error', 'LUMI0007', 'its debug information was not made smaller');
      Exit(False);
    end;
  if not StampPlatformPackages(TargetPackages, TargetPackages) or not CheckDuplicateUnits(TargetPackages) or not CheckNoWindowsUnits(TargetPackages) then
    Exit(False);

  { what declares a name, for the messages of a build }
  var Index := autofree TStringList.Create;
  IndexRtl(Index);
  for var Package in TargetPackages do
    for var UnitName in PackageUnits(PlatformDpk(Package)) do
      for var Folder in Paths do
        if FileExists(IncludeTrailingPathDelimiter(Folder) + UnitName + '.pas') then
        begin
          IndexFile(IncludeTrailingPathDelimiter(Folder) + UnitName + '.pas', UnitName, Index);
          Break;
        end;
  Index.Sorted := True;
  Index.Duplicates := dupIgnore;
  Index.WriteBOM := False;
  Index.SaveToFile(LibDir + 'symbols.txt', TEncoding.UTF8);
  CopyLinuxNatives;
  WriteUtf8(LibDir + LibKeyFile, Key);
  Result := BuildLinuxDebugger;
end;

{ what of redist\linux64 the modules AModules (full names) run on: the packages they are linked with, the ones their stamps
  say they require (a program that loads a package loads these first, and the linker leaves out one nothing of is called),
  and the native libraries one of them names, each loaded when its first function is called }
function LinuxModules(const AModules: TArray<string>): TStringArray;
begin
  Result := nil;
  var Natives := LinuxNatives(RedistDir);
  var Pending := AModules;
  while Length(Pending) > 0 do
  begin
    var Module := Pending[0];
    Delete(Pending, 0, 1);
    var Needed: TStringArray := nil;
    for var Name in ElfNeeded(Module) do
      Needed := Needed + [Name];
    var Abi: TPackageAbi;
    if ReadPackageAbi(Module, Abi) then
      for var Name in Abi.Names do
        Needed := Needed + [FplName(Name)];
    var Text := TEncoding.ANSI.GetString(TFile.ReadAllBytes(Module));
    for var Native in Natives do
      if Text.Contains(Native) then
        Needed := Needed + [Native];
    for var Name in Needed do
      if not NameIn(Name, Result) and FileExists(RedistDir + Name) then
      begin
        Result := Result + [Name];
        Pending := Pending + [RedistDir + Name];
      end;
  end;
end;

{ a program for Linux looks for its packages and libraries in its own folder: they go there }
procedure CopyLinuxPackages;
begin
  var Modules: TArray<string> := [OutputExe];
  for var Package in OwnPackages do
    if FileExists(OutDir + FplName(Package.Name)) then
      Modules := Modules + [OutDir + FplName(Package.Name)];
  for var Name in LinuxModules(Modules) do
    if not CopyFile(PChar(RedistDir + Name), PChar(OutDir + Name), False) then
      AddDiag(OutDir + Name, 0, 0, 'error', 'LUMI0007', 'not replaced (a running program has it open)');
end;

{$ENDREGION}

const
  AddedNamesFile = 'added.packages';

function AddedListFile: string;
begin
  Result := PlatformDir + 'lib\added.txt';
end;

procedure LoadAddedPackages;
begin
  AddedPackages := nil;
  for var Folder in KnownLines(AddedListFile) do
  try
    for var Package in ReadAddedFolder(Folder, PlatformDir).Packages do
      if FileExists(LibDir + Package.Name + '.fcp') then
        AddedPackages := AddedPackages + [Package];
  except
    { gone, or being written: what is built from it says so }
  end;
end;

procedure DeleteAddedPackage(const APackage: TAddedPackage);
begin
  { the resources and strings too: lib\win64 goes into the installer whole }
  for var UnitName in PackageUnits(APackage.Source) do
    for var Extension in ['.ppu', '.o', '.rsj', '.res', '.obj'] do
      DeleteFile(LibDir + UnitName + Extension);
  for var Extension in ['.fcp', '.a', '.o', '.ppu', '.rsj', '.res', '.obj', '_all.o', '_all.ppu'] do
    DeleteFile(LibDir + APackage.Name + Extension);
  DeleteFile(LibDir + 'libimp' + APackage.Name + '.a');
  for var Folder in [RedistDir, RuntimeDir] do
    for var Extension in ['.fpl', '.dbg', '.so'] do
      DeleteFile(Folder + ChangeFileExt(FplName(APackage.Name), Extension));
  { nor in the list programs are linked by: a program of a folder added again before this one's would ask for it }
  var Names: TArray<string> := nil;
  for var Name in KnownLines(LibDir + AddedNamesFile) do
    if not SameText(Name, APackage.Name) then
      Names := Names + [Name];
  if FileExists(LibDir + AddedNamesFile) then
    WriteUtf8(LibDir + AddedNamesFile, string.Join(LineEnding, Names));
end;

{ every package's place in memory: the platform's, those build-studio.ps1 builds, and those of the folders added. The
  sizes are of the packages in bin, from the build before }
function PackagePlaces: TArray<TPackagePlace>;

  function PlaceOf(const AName, ABase, ASource: string): TPackagePlace;
  begin
    var First, Behind: UInt64;
    First := 0;
    Behind := 0;
    var FileName := RuntimeDir + FplName(AName);
    if FileExists(FileName) then
      ImageRange(FileName, First, Behind);
    Result := PackagePlace(AName, ABase, ASource, Behind - First);
  end;

begin
  Result := nil;
  for var Package in OtherPackages do
    Result := Result + [PlaceOf(Package.Name, Package.Base, '')];
  for var Package in NetPackages do
    Result := Result + [PlaceOf(Package.Name, Package.Base, '')];
  for var Package in ControlPackages do
    Result := Result + [PlaceOf(Package.Name, Package.Base, '')];
  var DesignTime := DesignPackages;
  for var I := 0 to High(DesignTime) do
    Result := Result + [PlaceOf(DesignTime[I], IntToHex(DESIGN_PLACE + Int64(I) * PLACE_STEP, 9), '')];
  for var Folder in KnownLines(AddedListFile) do
  try
    for var Package in ReadAddedFolder(Folder, PlatformDir).Packages do
      Result := Result + [PlaceOf(Package.Name, Package.ImageBase, Package.Source)];
  except
    { gone, or being written: building it says so }
  end;
end;

{ no two packages where the other is: Windows would move one at each start. AExtra: those of a folder being added }
function CheckPlaces(const AExtra: TArray<TAddedPackage> = nil): Boolean;
begin
  Result := True;
  var Places := PackagePlaces;
  for var Package in AExtra do
  begin
    var Known := False;
    for var Place in Places do
      if Place.Source = Package.Source then
        Known := True;
    if not Known then
      Places := Places + [PackagePlace(Package.Name, Package.ImageBase, Package.Source, 0)];
  end;

  var Free := FreePlace(Places);
  for var Clash in PlaceClashes(Places) do
  begin
    AddDiag(if Clash.Later.Source <> '' then Clash.Later.Source else PlatformDir + 'tools\lumi\lumi.pas', 0, 0, 'error', 'LUMI0085',
      Format('the place in memory of %s (%x to %x) is also the one of %s (%x to %x): the new one of them takes another, ' +
      '%x is free (imageBase in packages.json, Base in tools\lumi\lumi.pas)', [Clash.Later.Name, Clash.Later.First,
      Clash.Later.Behind, Clash.Earlier.Name, Clash.Earlier.First, Clash.Earlier.Behind, Free]));
    Result := False;
  end;
end;

{ lumi lib places: the packages in the order of their places, and a free one }
function ListPlaces: Boolean;
begin
  var Places := PackagePlaces;
  var Lines := autofree TStringList.Create;
  for var Place in Places do
    Lines.Add(Format('%.9x  %.9x  %s', [Place.First, Place.Behind, Place.Name]));
  Lines.Sort;
  for var Line in Lines do
    Say('  ' + Line);
  Say(Format('  free: %x', [FreePlace(Places)]));
  Result := CheckPlaces;
end;

procedure IndexAddedPackages(const APackages: TArray<TAddedPackage>; AIsOut: Boolean = False);
begin
  var Index := autofree TStringList.Create;
  Index.LoadFromFile(LibDir + 'symbols.txt', TEncoding.UTF8);
  for var Package in APackages do
    for var UnitName in PackageUnits(Package.Source) do
    begin
      for var I := Index.Count - 1 downto 0 do
        if Index[I].EndsWith(#9 + UnitName, True) then
          Index.Delete(I);
      if not AIsOut and FileExists(ExtractFilePath(Package.Source) + UnitName + '.pas') then
        IndexFile(ExtractFilePath(Package.Source) + UnitName + '.pas', UnitName, Index);
    end;
  Index.Sorted := True;
  Index.WriteBOM := False;
  Index.SaveToFile(LibDir + 'symbols.txt', TEncoding.UTF8);
end;

{ where the IDE looks for a project template: all of the folder, nothing of an older one }
procedure DeleteTemplate(const ATemplate: string);
begin
  var Folder := RuntimeDir + 'data\projects\' + ExtractFileName(ATemplate);
  if DirectoryExists(Folder) then
    TDirectory.Delete(Folder, True);
end;

procedure CopyTemplate(const ATemplate: string);
begin
  DeleteTemplate(ATemplate);
  var Target := RuntimeDir + 'data\projects\' + ExtractFileName(ATemplate);
  ForceDirectories(Target);
  for var FileName in TDirectory.GetFiles(ATemplate) do
    TFile.Copy(FileName, TPath.Combine(Target, ExtractFileName(FileName)), True);
end;

{ the programs of a folder added, each by a lumi of its own }
function BuildAddedPrograms(const AAdded: TAddedFolder): Boolean;
begin
  Result := True;
  for var Folder in AAdded.Programs do
  begin
    Say('  build ' + Folder);
    var Output := '';
    if RunTool(ParamStr(0), ['build', Folder, '--target=' + TargetNames[Target]], Folder, Output) <> 0 then
    begin
      AddDiag(Folder, 0, 0, 'error', 'LUMI0086', Trim(Output));
      Result := False;
    end;
  end;
end;

{ where the programs of the folders added are for Linux ("outputDir": "$(LUMI)/bin") }
function LinuxPrograms: string;
begin
  Result := RuntimeDir + TargetNames[btLinux64] + '\';
end;

{ what the packages and programs of a folder are built from for Linux, with the library under them: the same text, the same
  packages }
function LinuxAddedKey(const AAdded: TAddedFolder): string;
begin
  var Folders: TStringArray := nil;
  for var Package in AAdded.Packages do
    Folders := Folders + [ExtractFileDir(Package.Source)];
  Folders := Folders + TStringArray(AAdded.Programs);
  Result := FileMark(LibDir + LibKeyFile) + sLineBreak + FileMark(AAdded.Folder + 'packages.json');
  for var Folder in Folders do
    for var IsPascal in [True, False] do
    begin
      var Count := 0;
      var Newest: Int64 := 0;
      TreeMark(Folder, IsPascal, Count, Newest);
      Result := Result + sLineBreak + Format('%s %d %d', [Folder, Count, Newest]);
    end;
end;

{ the packages of a folder into the library for Linux, and its programs into bin\linux64. AIsAsked: also when nothing
  changed }
function AddLinuxFolder(const AAdded: TAddedFolder; AIsAsked: Boolean): Boolean;
begin
  if Length(AAdded.Packages) = 0 then
    Exit(BuildAddedPrograms(AAdded));
  var KeyFile := LibDir + AAdded.Packages[0].Name + '.added';
  var Key := LinuxAddedKey(AAdded);
  if not AIsAsked and FileExists(KeyFile) and (TFile.ReadAllText(KeyFile, TEncoding.UTF8) = Key) then
  begin
    Say('  added: nothing changed (' + AAdded.Folder + ')');
    Exit(True);
  end;

  BuildingLib := True;
  DeleteFile(KeyFile);
  var Names: TStringArray := nil;
  for var Package in AAdded.Packages do
  begin
    DeleteAddedPackage(Package);
    Names := Names + [Package.Name];
  end;
  LoadAddedPackages;
  AddedPackages := AddedPackages + AAdded.Packages;
  Result := True;
  for var Package in AAdded.Packages do
  begin
    if not Result then
      Break;
    Say('  add ' + Package.Name);
    Result := BuildLinuxPackage(Package.Name, TStringArray([LibDir,
      ExcludeTrailingPathDelimiter(ExtractFilePath(Package.Source))]) + TStringArray(AAdded.Paths));
    if Result and not RenameFile(LibDir + FplName(Package.Name), RedistDir + FplName(Package.Name)) then
    begin
      AddDiag(LibDir + FplName(Package.Name), 0, 0, 'error', 'LUMI0007', 'cannot move the package to ' + RedistDir);
      Result := False;
    end;
  end;
  for var Name in Names do
    Result := Result and SlimElf(RedistDir + FplName(Name));
  var All := TargetPackages;
  for var Package in AddedPackages do
    All := All + [Package.Name];
  Result := Result and StampPlatformPackages(All, Names) and CheckDuplicateUnits(All) and CheckNoWindowsUnits(Names);
  if not Result then
  begin
    { not half of it }
    for var Package in AAdded.Packages do
      DeleteAddedPackage(Package);
    Exit;
  end;
  IndexAddedPackages(AAdded.Packages);
  for var Name in Names do
    KeepLine(LibDir + AddedNamesFile, Name);
  KeepLine(AddedListFile, AAdded.Folder);

  { beside the programs, as bin has them for Windows: what a server loads by its configuration, not only what it is linked
    with }
  ForceDirectories(LinuxPrograms);
  var Files: TArray<string> := nil;
  for var Name in Names do
    Files := Files + [RedistDir + FplName(Name)];
  for var Module in LinuxModules(Files) do
    Files := Files + [RedistDir + Module];
  for var FileName in Files do
    if not CopyFile(PChar(FileName), PChar(LinuxPrograms + ExtractFileName(FileName)), False) then
    begin
      AddDiag(LinuxPrograms + ExtractFileName(FileName), 0, 0, 'error', 'LUMI0007', 'not replaced (in use)');
      Result := False;
    end;
  Result := Result and BuildAddedPrograms(AAdded);
  if Result then
    WriteUtf8(KeyFile, Key);
end;

{ the packages of another repository into the library, its programs and its templates (LumiAdded) }
function AddFolder(const AFolder: string): Boolean;
begin
  var Added := ReadAddedFolder(AFolder, PlatformDir);
  if not (Target in Added.Targets) then
    raise Exception.Create('its packages.json does not name ' + TargetNames[Target] + ' ("targets")');
  if Target = btLinux64 then
    Exit(AddLinuxFolder(Added, True));
  if not CheckPlaces(Added.Packages) then
    Exit(False);
  BuildingLib := True;
  for var Package in Added.Packages do
    DeleteAddedPackage(Package);
  LoadAddedPackages;
  var Others: TArray<TAddedPackage> := nil;
  var Names: TArray<string> := nil;
  for var Package in Added.Packages do
  begin
    Say('  add ' + Package.Name);
    if not BuildPackage(Package.Source, Package.ImageBase, ['@' + PlatformDir + 'source\net\net.cfg'],
      TStringArray([LibDir, ExcludeTrailingPathDelimiter(ExtractFilePath(Package.Source))]) + TStringArray(Added.Paths)) then
      Exit(False);
    for var Extension in ['.fpl'] do
    begin
      var FileName := ChangeFileExt(FplName(Package.Name), Extension);
      if FileExists(LibDir + FileName) and not RenameFile(LibDir + FileName, RedistDir + FileName) then
      begin
        AddDiag(LibDir + FileName, 0, 0, 'error', 'LUMI0007', 'cannot move the package to ' + RedistDir);
        Exit(False);
      end;
    end;
    var Before, After: Int64;
    SlimDebugFile(RedistDir + FplName(Package.Name), Before, After);
    Names := Names + [Package.Name];
  end;
  for var Package in AddedPackages do
    if not NameIn(Package.Name, Names) then
      Others := Others + [Package];
  AddedPackages := Others + Added.Packages;

  var All: TArray<string> := nil;
  for var Package in PlatformPackages do
    All := All + [Package];
  for var Package in DesignPackages do
    All := All + [Package];
  for var Package in AddedPackages do
    All := All + [Package.Name];
  Result := StampPlatformPackages(All, Names) and CheckDuplicateUnits(All);
  for var Package in Added.Packages do
  begin
    Result := CheckPackageImports(RedistDir + FplName(Package.Name), [RedistDir]) and Result;
    for var Extension in ['.fpl'] do
    begin
      var FileName := ChangeFileExt(FplName(Package.Name), Extension);
      if FileExists(RedistDir + FileName) and
        not CopyFile(PChar(RedistDir + FileName), PChar(RuntimeDir + FileName), False) then
      begin
        AddDiag(RuntimeDir + FileName, 0, 0, 'error', 'LUMI0007', 'not replaced (in use - close the program running on bin)');
        Result := False;
      end;
    end;
  end;
  if not Result then
  begin
    { not half of it }
    for var Package in Added.Packages do
      DeleteAddedPackage(Package);
    Exit;
  end;
  IndexAddedPackages(Added.Packages);
  KeepLine(AddedListFile, Added.Folder);
  { what an application on packages is linked with: a design-time package is the IDE's and lumidesign's, which load every
    dcl*.fpl of bin }
  for var Package in Added.Packages do
    if not TFile.ReadAllText(Package.Source, TEncoding.UTF8).ToUpper.Contains('{$DESIGNONLY}') then
      KeepLine(LibDir + AddedNamesFile, Package.Name);
  for var Template in Added.Templates do
    CopyTemplate(Template);

  Result := BuildAddedPrograms(Added);
end;

{ one that does not build leaves the platform's library as it is: said for the folder it is in }
function AddFolderSafely(const AFolder: string): Boolean;
begin
  try
    Result := AddFolder(AFolder);
  except
    on E: Exception do
    begin
      AddDiag(AFolder, 0, 0, 'error', 'LUMI0086', E.Message);
      Result := False;
    end;
  end;
  if not Result then
    AddDiag(AFolder, 0, 0, 'error', 'LUMI0086', 'not added to the library (again: lumi lib add ' + AFolder +
      (if Target = btLinux64 then ' --target=linux64' else '') +
      '; no longer wanted: lumi lib remove ' + AFolder + ')');
end;

{ the folders added to the platform that are for Linux too, each when it is not as it was built }
function AddLinuxFolders: Boolean;
begin
  Result := True;
  for var Folder in KnownLines(AddedListFile) do
  try
    var Added := ReadAddedFolder(Folder, PlatformDir);
    if btLinux64 in Added.Targets then
      Result := AddLinuxFolder(Added, False) and Result;
  except
    on E: Exception do
    begin
      AddDiag(Folder, 0, 0, 'error', 'LUMI0086', E.Message);
      Result := False;
    end;
  end;
end;

{ the packages of a folder out of the library for Linux, and its programs out of bin\linux64 }
procedure RemoveLinuxFolder(const AAdded: TAddedFolder);
begin
  if not DirectoryExists(PlatformDir + 'lib\' + TargetNames[btLinux64]) then
    Exit;
  UseTarget(btLinux64);
  try
    for var Package in AAdded.Packages do
    begin
      DeleteAddedPackage(Package);
      DeleteFile(LibDir + Package.Name + '.added');
      DeleteFile(LinuxPrograms + FplName(Package.Name));
    end;
    if FileExists(LibDir + 'symbols.txt') then
      IndexAddedPackages(AAdded.Packages, True);
    for var Folder in AAdded.Programs do
    begin
      var ProgramProject := autofree ParseJsonObject(TFile.ReadAllText(ProjectFileOf(Folder), TEncoding.UTF8));
      DeleteFile(LinuxPrograms + ChangeFileExt(ExtractFileName(ProgramProject.S['main']), ''));
    end;
  finally
    UseTarget(btWin64);
  end;
end;

{ the packages of a folder out of the library, and its programs out of bin: for a distribution without them }
function RemoveFolder(const AFolder: string): Boolean;
begin
  Result := True;
  try
    var Gone := IncludeTrailingPathDelimiter(ExpandFileName(AFolder));
    if not FileExists(Gone + 'packages.json') then
    begin
      { moved or deleted: what it had is not known any more, and lumi lib would stop at it each time }
      var Known := autofree TStringList.Create;
      Known.AddStrings(KnownLines(AddedListFile));
      var Place := Known.IndexOf(Gone);
      if Place >= 0 then
      begin
        Known.Delete(Place);
        WriteUtf8(AddedListFile, Known.Text);
        Say('  forgotten: ' + Gone + ' is not there any more. What was built from it stays until the folder is added from ' +
          'its new place or lumi lib --all');
        Exit;
      end;
    end;
    var Added := ReadAddedFolder(AFolder, PlatformDir);
    var Names := autofree TStringList.Create;
    Names.AddStrings(KnownLines(LibDir + AddedNamesFile));
    for var Package in Added.Packages do
    begin
      DeleteAddedPackage(Package);
      if Names.IndexOf(Package.Name) >= 0 then
        Names.Delete(Names.IndexOf(Package.Name));
    end;
    IndexAddedPackages(Added.Packages, True);
    for var Template in Added.Templates do
      DeleteTemplate(Template);
    WriteUtf8(LibDir + AddedNamesFile, Names.Text);
    for var Folder in Added.Programs do
    begin
      var ProgramProject := autofree ParseJsonObject(TFile.ReadAllText(ProjectFileOf(Folder), TEncoding.UTF8));
      for var Extension in ['.exe', '.dbg'] do
        DeleteFile(RuntimeDir + ChangeFileExt(ExtractFileName(ProgramProject.S['main']), Extension));
    end;
    var Folders := autofree TStringList.Create;
    Folders.AddStrings(KnownLines(AddedListFile));
    if Folders.IndexOf(Added.Folder) >= 0 then
      Folders.Delete(Folders.IndexOf(Added.Folder));
    WriteUtf8(AddedListFile, Folders.Text);
    RemoveLinuxFolder(Added);
  except
    on E: Exception do
    begin
      AddDiag(AFolder, 0, 0, 'error', 'LUMI0086', E.Message);
      Result := False;
    end;
  end;
end;

{ lumi lib list: what was added to the library, from the packages.json of each folder }
function ListAdded: Boolean;
begin
  Result := True;
  LibOutput := JsonObjectOf([]);
  var Folders := LibOutput.A['folders'];
  for var Folder in KnownLines(AddedListFile) do
  begin
    var Item := JsonObjectOf(['folder', Folder]);
    Folders.Add(Item);
    Say('  ' + Folder);
    var Packages := Item.A['packages'];
    var Programs := Item.A['programs'];
    try
      var Added := ReadAddedFolder(Folder, PlatformDir);
      for var Package in Added.Packages do
      begin
        var IsBuilt := FileExists(LibDir + Package.Name + '.fcp') and FileExists(RedistDir + FplName(Package.Name));
        Packages.Add(JsonObjectOf(['name', Package.Name, 'source', Package.Source, 'imageBase', Package.ImageBase,
          'built', IsBuilt]));
        Say(Format('    %-10s %s%s', [Package.ImageBase, Package.Name, if IsBuilt then '' else '  (not built)']));
      end;
      for var AddedProgram in Added.Programs do
      begin
        Programs.Add(AddedProgram);
        Say('    program    ' + AddedProgram);
      end;
    except
      on E: Exception do
      begin
        { the folder was moved or deleted: lumi lib would fail on it }
        AddDiag(Folder, 0, 0, 'error', 'LUMI0086', E.Message);
        Result := False;
      end;
    end;
  end;
  if Folders.Count = 0 then
    Say('  nothing is added');
end;

{ lumi lib: the library, then what was added to it before (its words are looked at in LumiArguments) }
function LibCommand: Boolean;
begin
  if SameText(ParamStr(2), 'add') or SameText(ParamStr(2), 'remove') then
  begin
    if (ParamCount < 3) or ParamStr(3).StartsWith('--') then
    begin
      WriteLn('usage: lumi lib add|remove <folder with packages.json> [--json]');
      Halt(2);
    end;
    Exit(if SameText(ParamStr(2), 'remove') then RemoveFolder(ParamStr(3)) else LibReady and AddFolderSafely(ParamStr(3)) and ((Target = btLinux64) or CheckPlaces));
  end;
  if SameText(ParamStr(2), 'places') then
    Exit(ListPlaces);
  if SameText(ParamStr(2), 'list') then
    Exit(ListAdded);
  { an installed lumiStudio has the platform's sources to read, not all that they are built with: building from them
    would empty lib\win64 first and then stop }
  if not DirectoryExists(PlatformDir + 'tools\common') then
  begin
    AddDiag(PlatformDir + 'source', 0, 0, 'error', 'LUMI0100',
      'an installed lumiStudio has its library built already: lumi lib builds it in a checkout of the repository (lumi lib add adds packages to it here)');
    Exit(False);
  end;
  if Target = btLinux64 then
  begin
    var IsAll := False;
    for var I := 2 to ParamCount do
      IsAll := IsAll or (ParamStr(I) = '--all');
    Exit(BuildLinuxLib(IsAll) and AddLinuxFolders);
  end;
  { before minutes of building }
  if not CheckPlaces then
    Exit(False);
  var Everything := False;
  for var I := 2 to ParamCount do
    Everything := Everything or (ParamStr(I) = '--all');
  LibIncremental := not Everything and LibKeyKept;
  LoadAddedPackages;
  if LibIncremental then
  begin
    { the packages added from other folders stay while nothing under them is linked again }
    var Added := AddedPackages;
    Result := BuildLib;
    if Result and (LibLinked > 0) then
    begin
      for var Package in Added do
        DeleteAddedPackage(Package);
      AddedPackages := nil;
      for var Folder in KnownLines(AddedListFile) do
        Result := AddFolderSafely(Folder) and Result;
    end;
    if not Result then
      WriteLn(ErrOutput, 'lib: if this is not an error of the sources, lumi lib --all builds everything from nothing');
    if Result then
      Result := CheckPlaces;
    Exit;
  end;
  for var Package in AddedPackages do
    DeleteAddedPackage(Package);
  AddedPackages := nil;
  Result := BuildLib;
  if Result then
    for var Folder in KnownLines(AddedListFile) do
      Result := AddFolderSafely(Folder) and Result;
  { and with the sizes they have now }
  if Result then
    Result := CheckPlaces;
end;

function LibReady: Boolean;
var
  P: string;
begin
  if FileExists(LibDir + 'package.suffix') then
    with TStringList.Create do
    try
      LoadFromFile(LibDir + 'package.suffix');
      PackageSuffix := Trim(Text);
    finally
      Free;
    end;
  for P in TargetPackages do
    if not FileExists(LibDir + P + '.fcp') or not FileExists(RedistDir + FplName(P)) then
    begin
      AddDiag(LibDir, 0, 0, 'error', 'LUMI0006', 'the platform library is not built (' + P +
        '): run "lumi lib' + (if Target = btLinux64 then ' --target=linux64' else '') + '"');
      Exit(False);
    end;
  Result := True;
end;

{ Last write time in 100 ns units (FileAge only has 2 second resolution:
  a form file saved right after a build would look older than its unit). }
function FileTime(const AFile: string): Int64;
var
  D: TWin32FileAttributeData;
begin
  Result := 0;
  if GetFileAttributesExW(PWideChar(UnicodeString(AFile)), GetFileExInfoStandard, @D) then
    Result := Int64(D.ftLastWriteTime.dwHighDateTime) shl 32 or D.ftLastWriteTime.dwLowDateTime;
end;

{ What the project's compiled units depend on besides their own sources: the
  compiler and the platform library. When it changes, the units are thrown
  away instead of trusting the compiler to notice (-B used to do this on
  every build). }
function LibStamp: string;
var
  P: string;
begin
  { base.cfg: its defines reach the units compiled into the project's folder (the pinned memory manager) }
  Result := 'compiler=' + IntToStr(FileTime(Compiler)) + ' base=' + IntToStr(FileTime(LibDir + 'base.cfg'));
  for P in TargetPackages do
    Result := Result + ' ' + P + '=' + IntToStr(FileTime(LibDir + P + '.fcp'));
  for var Package in AddedNames do
    Result := Result + ' ' + Package + '=' + IntToStr(FileTime(LibDir + Package + '.fcp'));
end;

{ The project's options a compiled unit carries (its code, checks, debug information, the packages it is linked
  against): one changed, the units are thrown away - the compiler does not notice it. The linker's and the
  messages' (-Xm, -Xs, -Cs, -vm) are not among them. }
function UsedPackages: TArray<TProjectPackage>; forward;

function UnitOptionsStamp: string;
begin
  Result := 'uses=' + string.Join(',', ProjectUses) + ' defines=' + string.Join(',', ProjectDefines) +
    ' scopes=' + string.Join(',', UnitScopes) + ' O=' + IntToStr(ProjectOptimization) +
    ' checks=' + BoolToStr(ProjectRangeChecks, True) + BoolToStr(ProjectOverflowChecks, True) +
    BoolToStr(ProjectIOChecks, True) + BoolToStr(ProjectStackChecks, True) + BoolToStr(ProjectAssertions, True) +
    ' debug=' + BoolToStr(ProjectDebugInfo, True) + BoolToStr(ProjectStripSymbols and not ProjectReportExceptions, True) +
    ' packages=' + BoolToStr(ProjectRuntimePackages, True);
  { the interface of the packages of its own }
  for var Package in UsedPackages do
  begin
    var Abi: TPackageAbi;
    Result := Result + ' ' + Package.Name + '=' + (if ReadPackageAbi(OutDir + FplName(Package.Name), Abi) then Abi.Own else '');
  end;
end;

{ the files the unit AUnitPath (its lines ALines) embeds ($embedstr Name 'file') and links ($R 'file', $R *.form:
  the unit's name with that extension), full paths }
function UnitFiles(const AUnitPath: string; ALines: TStringList): TArray<string>;
begin
  Result := nil;
  var Dir := ExtractFilePath(ExpandFileName(AUnitPath));
  for var Line in ALines do
  begin
    var Upper := UpperCase(Line);
    var At := Pos('{$EMBEDSTR', Upper);
    var Named := '';
    if At > 0 then
    begin
      var Rest := Copy(Line, At, MaxInt);
      var Opening := Pos('''', Rest);
      var Closing := Pos('''', Rest, Opening + 1);
      if (Opening > 0) and (Closing > Opening) then
        Named := Copy(Rest, Opening + 1, Closing - Opening - 1);
    end
    else
    begin
      At := Pos('{$R ', Upper);
      if At = 0 then
        Continue;
      var Rest := Trim(Copy(Line, At + 4, MaxInt));
      var Closing := Pos('}', Rest);
      if Closing = 0 then
        Continue;
      Named := Trim(Copy(Rest, 1, Closing - 1)).DeQuotedString;
      if Named.StartsWith('*.') then
        Named := ChangeFileExt(ExtractFileName(AUnitPath), Copy(Named, 2, MaxInt));
    end;
    if Named <> '' then
      Result := Result + [ExpandFileName(Dir + Named)];
  end;
end;

{ Drops the compiled units of out\dcu whose source is in none of ASourceDirs any more (deleted, renamed): the compiler
  would take them for units delivered without source, and link code that is gone. What lumi makes itself has its source
  in out\dcu; the units a library delivers without source are in the library's folder, not here. }
procedure DropGoneUnits(const ASourceDirs: array of string);
begin
  var Sources := autofree TStringList.Create;
  Sources.CaseSensitive := False;
  Sources.Sorted := True;
  Sources.Duplicates := dupIgnore;
  var Found: TSearchRec;
  for var I := -1 to High(ASourceDirs) do
  begin
    var Folder := if I < 0 then DcuDir else IncludeTrailingPathDelimiter(ASourceDirs[I]);
    if FindFirst(Folder + '*', faAnyFile, Found) <> 0 then
      Continue;
    try
      repeat
        { a main source too: a package's is compiled to a unit }
        match LowerCase(ExtractFileExt(Found.Name)) of
          '.pas', '.pp', '.p', '.fpr', '.fpk', '.lpr', '.dpr', '.dpk': Sources.Add(ChangeFileExt(Found.Name, ''));
          _: ;
        end;
      until FindNext(Found) <> 0;
    finally
      FindClose(Found);
    end;
  end;
  if FindFirst(DcuDir + '*.ppu', faAnyFile, Found) <> 0 then
    Exit;
  try
    repeat
      if Sources.IndexOf(ChangeFileExt(Found.Name, '')) < 0 then
      begin
        DeleteFile(DcuDir + Found.Name);
        DeleteFile(DcuDir + ChangeFileExt(Found.Name, '.o'));
      end;
    until FindNext(Found) <> 0;
  finally
    FindClose(Found);
  end;
end;

var
  TakenFiles: TSourceFiles;
  TakenFilesCache: string;

{ what the project's sources take in beside units, remembered with the compiled units }
function SourceFiles: TSourceFiles;
begin
  if TakenFilesCache <> DcuDir then
  begin
    TakenFiles.Free;
    TakenFiles := TSourceFiles.Create(DcuDir + 'sources.txt');
    TakenFilesCache := DcuDir;
  end;
  Result := TakenFiles;
end;

procedure PrepareDcu(const ASourceDirs: array of string);
var
  StampFile, Old, D, F, Embedded, Ppu: string;
  L: TStringList;
  SR: TSearchRec;
begin
  ForceDirectories(DcuDir);
  { compiled units left beside the program by an older layout (they go to out\dcu): the compiler looks in its working
    folder first, and one of a unit -Fa loads cannot be compiled again there (docs\compiler-backlog.md) }
  if not SameText(IncludeTrailingPathDelimiter(ExpandFileName(DcuDir)), IncludeTrailingPathDelimiter(ExpandFileName(OutDir))) and
    (FindFirst(OutDir + '*.ppu', faAnyFile, SR) = 0) then
  try
    repeat
      DeleteFile(OutDir + SR.Name);
      DeleteFile(OutDir + ChangeFileExt(SR.Name, '.o'));
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
  StampFile := DcuDir + 'build.stamp';
  Old := '';
  L := TStringList.Create;
  try
    if FileExists(StampFile) then
    begin
      L.LoadFromFile(StampFile);
      Old := Trim(L.Text);
    end;
    if Old <> LibStamp + ' ' + UnitOptionsStamp then
    begin
      ClearDir(DcuDir);
      L.Text := LibStamp + ' ' + UnitOptionsStamp;
      L.WriteBOM := False;
      L.SaveToFile(StampFile);
    end;
    { A unit embeds files ($embedstr) and links them ($R *.form), which the compiler does not track as its
      dependencies: drop the unit when one of them is newer.
      Its own text and the include files too: the compiler compares their times in steps of two seconds, and a unit
      edited again right after a build (a test put right) was taken for the one compiled. }
    var NewestInclude: Int64 := 0;
    for D in ASourceDirs do
      if FindFirst(IncludeTrailingPathDelimiter(D) + '*.inc', faAnyFile, SR) = 0 then
      try
        repeat
          NewestInclude := Max(NewestInclude, FileTime(IncludeTrailingPathDelimiter(D) + SR.Name));
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
    var Folders: TArray<string> := nil;
    for D in ASourceDirs do
      Folders := Folders + [D];
    for D in ASourceDirs do
      if FindFirst(IncludeTrailingPathDelimiter(D) + '*.pas', faAnyFile, SR) = 0 then
      try
        repeat
          F := IncludeTrailingPathDelimiter(D) + SR.Name;
          Ppu := DcuDir + ChangeFileExt(SR.Name, '.ppu');
          if not FileExists(Ppu) then
            Continue;
          if Max(FileTime(F), NewestInclude) > FileTime(Ppu) then
          begin
            DeleteFile(Ppu);
            Continue;
          end;
          for Embedded in SourceFiles.FilesOf(F, Folders) do
            if FileExists(Embedded) and (FileTime(Embedded) > FileTime(Ppu)) then
              DeleteFile(Ppu);
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
    SourceFiles.Save;
  finally
    L.Free;
  end;
end;
{ ---- project ---- }

var
  Project: TJsonObject;

{ a member that is an array of strings, as strings (none when it is missing or something else) }
function JStrings(O: TJsonObject; const AName: string): TStringArray;
begin
  Result := nil;
  if (O <> nil) and (O.Types[AName] = jdtArray) then
    for var Index := 0 to O.A[AName].Count - 1 do
      Result := Result + [O.A[AName].S[Index]];
end;

{ a member's Boolean, number: ADefault when it is missing }
function JFlag(O: TJsonObject; const AName: string; ADefault: Boolean): Boolean;
begin
  Result := if O.Types[AName] = jdtBool then O.B[AName] else ADefault;
end;

function JNumber(O: TJsonObject; const AName: string; ADefault: Integer): Integer;
begin
  Result := if O.Types[AName] in [jdtInt, jdtLong, jdtULong, jdtFloat] then O.I[AName] else ADefault;
end;

{ a path of the project file: relative to it, or to the platform's folder: $(LUMI)/tools/common }
function ProjectPath(const APath: string): string;
begin
  Result := PathOfProject(APath, ProjectDir, PlatformDir);
end;

function ProjectPaths: TStringArray;
begin
  Result := [ProjectDir];
  { lumi lib: no project (the SC units' compiler messages come here too) }
  if not Assigned(Project) then
    Exit;
  for var Path in JStrings(Project, 'paths') do
    Result := Result + [ProjectPath(Path)];
end;

var
  { the main source the two below are of, with its time }
  NamedStamp: string;
  NamedFiles: TArray<string>;

{ the files of the units the main source, or a unit it uses, names with one ("X in 'below\X.pas'") }
function NamedFilesOfMain: TArray<string>;
begin
  if not Assigned(Project) or (JStr(Project, 'main') = '') then
    Exit(nil);
  var Main := ProjectDir + JStr(Project, 'main');
  var Stamp := Main + '|' + IntToStr(FileTime(Main));
  if Stamp <> NamedStamp then
  begin
    NamedFiles := NamedUnitFiles(Main, TArray<string>(ProjectPaths));
    NamedStamp := Stamp;
  end;
  Result := NamedFiles;
end;

function SameFolder(const AOne, AOther: string): Boolean;
begin
  Result := SameText(IncludeTrailingPathDelimiter(ExpandFileName(AOne)), IncludeTrailingPathDelimiter(ExpandFileName(AOther)));
end;

{ Where the project's sources are: its folder, its "paths", and after them the folders of the units named with a file.
  The compiler takes such a unit from its file, whatever comes first here (SourceFileOf, IsPassedOver). }
function SourcePaths: TStringArray;
begin
  Result := ProjectPaths;
  for var Named in NamedFilesOfMain do
  begin
    var Known := False;
    for var Folder in Result do
      Known := Known or SameFolder(Folder, ExtractFilePath(Named));
    if not Known then
      Result := Result + [ExtractFilePath(Named)];
  end;
end;

{ AFileName, in a folder of SourcePaths, is not the project's: of a unit that is named with another file, or in a folder
  that is there for the units named in it and not of one }
function IsPassedOver(const AFolder, AFileName: string): Boolean;
begin
  var UnitName := ChangeFileExt(AFileName, '');
  Result := False;
  for var Named in NamedFilesOfMain do
    if SameText(ChangeFileExt(ExtractFileName(Named), ''), UnitName) then
    begin
      if SameFolder(ExtractFilePath(Named), AFolder) then
        Exit(False);
      Result := True;
    end;
  if Result then
    Exit;
  for var Folder in ProjectPaths do
    if SameFolder(Folder, AFolder) then
      Exit(False);
  Result := True;
end;

{ the project's file of that name (SalesU.pas), as the compiler finds it: the one a unit is named with, then the first in
  SourcePaths; '' none }
function SourceFileOf(const AFileName: string): string;
begin
  for var Named in NamedFilesOfMain do
    if SameText(ExtractFileName(Named), AFileName) then
      Exit(Named);
  for var Folder in SourcePaths do
  begin
    Result := ExpandFileName(IncludeTrailingPathDelimiter(Folder) + AFileName);
    if FileExists(Result) then
      Exit;
  end;
  Result := '';
end;

{ -1, 0 or 1: the version A (0.6.0) before, the same as or after B; a part left out is 0 }
function CompareVersions(const A, B: string): Integer;
begin
  var PartsA := A.Split(['.']);
  var PartsB := B.Split(['.']);
  for var I := 0 to 3 do
  begin
    var NumberA := if I < Length(PartsA) then StrToIntDef(PartsA[I], -1) else 0;
    var NumberB := if I < Length(PartsB) then StrToIntDef(PartsB[I], -1) else 0;
    if (NumberA < 0) or (NumberB < 0) then
      raise Exception.Create('not a version: ' + (if NumberA < 0 then A else B) + ' (such as 0.6.0)');
    if NumberA <> NumberB then
      Exit(if NumberA < NumberB then -1 else 1);
  end;
  Result := 0;
end;

procedure LoadProject;
begin
  { one project a folder: none or more than one is an error }
  var ProjectFiles := ProjectFilesIn(ProjectDir);
  if Length(ProjectFiles) = 0 then
    raise Exception.Create('no project file (*' + ProjectFileExtension + ') in ' + ProjectDir);
  if Length(ProjectFiles) > 1 then
    raise Exception.Create('more than one project file in ' + ProjectDir + ': ' + ExtractFileName(ProjectFiles[0]) + ', ' +
      ExtractFileName(ProjectFiles[1]) + ' (a folder holds one project)');
  var S := TStringList.Create;
  try
    S.LoadFromFile(ProjectFiles[0], TEncoding.UTF8);
    Project := ParseJsonObject(S.Text);
  finally
    S.Free;
  end;
  if Project = nil then
    raise Exception.Create(ProjectFileOf(ProjectDir) + ' is not a JSON object');
  { an older platform says so, rather than fail on what it does not have }
  var Required := JStr(Project, 'requiresLumi');
  if (Required <> '') and (CompareVersions(LumiVersion, Required) < 0) then
    raise Exception.Create(ExtractFileName(ProjectFiles[0]) + ' requires lumi ' + Required + ' or later ("requiresLumi"); this is ' +
      LumiVersion);
  { the build configuration's keys over the project's }
  var Configs := if Project.Types['configurations'] = jdtObject then Project.O['configurations'] else nil;
  { a package is built in the application's configuration when it has one of that name, else as its own file says }
  if IsPartOfApplication and not (Assigned(Configs) and (Configs.Types[ConfigName] = jdtObject)) then
    ConfigName := '';
  BuiltConfig := ConfigName;
  if BuiltConfig = '' then
    BuiltConfig := JStr(Project, 'configuration');
  if (BuiltConfig <> '') and Assigned(Configs) then
  begin
    if Configs.Types[BuiltConfig] <> jdtObject then
      raise Exception.Create('no build configuration "' + BuiltConfig + '" in the project file');
    var Config := Configs.O[BuiltConfig];
    for var I := 0 to Config.Count - 1 do
    begin
      var Key := Config.Names[I];
      { the configuration's defines are added to the project's (Delphi's); every other key replaces }
      if (Key = 'defines') and (Project.Types[Key] = jdtArray) and (Config.Types[Key] = jdtArray) then
      begin
        for var Define in JStrings(Config, Key) do
          Project.A[Key].Add(Define);
        Continue;
      end;
      Project.Remove(Key);
      case Config.Types[Key] of
        jdtArray: Project.A[Key] := Config.A[Key].Clone;
        jdtObject: Project.O[Key] := Config.O[Key].Clone;
      else
        Project[Key] := Config[Key];
      end;
    end;
  end
  else if ConfigName <> '' then
    raise Exception.Create('no build configurations in the project file (--config=' + ConfigName + ')');
  { the target: --target before the project's }
  var Named := if TargetAsked <> '' then TargetAsked else JStr(Project, TargetKey);
  if Named <> '' then
  begin
    var Asked: TBuildTarget;
    if not TryTarget(Named, Asked) then
      raise Exception.Create('no target "' + Named + '": ' + string.Join(' or ', [TargetNames[btWin64], TargetNames[btLinux64]]));
    UseTarget(Asked);
  end;
  ConfigDir := BuildDir + (if IsSingleFolder then '' else BuildFolderOf(BuiltConfig)) +
    (if Target = btLinux64 then TargetNames[Target] + '\' else '');
  OutDir := ConfigDir;
  DcuDir := ConfigDir + 'dcu\';
  UnitScopes := JStrings(Project, 'unitScopes');
  ProjectUses := JStrings(Project, 'uses');
  ProjectDefines := JStrings(Project, 'defines');
  ProjectOptimize := JFlag(Project, 'optimize', False);
  { on by default: the platform's units bring their line tables into the program anyway, this adds the program's own and
    the reader (a small form program 2026-12-23: 27.9 -> 28.0 MB). Not where the symbols are stripped }
  ProjectDebugInfo := JFlag(Project, 'debugInfo', not JFlag(Project, 'stripSymbols', False));
  ProjectReportExceptions := JFlag(Project, 'reportExceptions', False);
  if ProjectReportExceptions then
    ProjectUses := ProjectUses + ['System.ExceptionReport.Enable'];
  ProjectOptimization := JNumber(Project, 'optimization', if ProjectOptimize then 2 else 0);
  if (ProjectOptimization < 0) or (ProjectOptimization > 4) then
    ProjectOptimization := 0;
  ProjectRangeChecks := JFlag(Project, 'rangeChecks', False);
  ProjectOverflowChecks := JFlag(Project, 'overflowChecks', False);
  ProjectIOChecks := JFlag(Project, 'ioChecks', False);
  ProjectStackChecks := JFlag(Project, 'stackChecks', False);
  ProjectAssertions := JFlag(Project, 'assertions', False);
  ProjectHideHints := JFlag(Project, 'hideHints', False);
  ProjectHideWarnings := JFlag(Project, 'hideWarnings', False);
  ProjectDisabledMessages := JStrings(Project, 'disabledMessages');
  ProjectWarningsAsErrors := JStrings(Project, 'warningsAsErrors');
  ProjectConstantsReadOnly := JFlag(Project, 'constantsReadOnly', False);
  ProjectAppType := LowerCase(Trim(JStr(Project, 'appType')));
  ProjectImageBase := Trim(JStr(Project, 'imageBase')).Replace('$', '').Replace('0x', '', [rfIgnoreCase]);
  ProjectMapFile := JFlag(Project, 'mapFile', False);
  ProjectPublishedRttiOnly := JFlag(Project, 'publishedRttiOnly', False);
  ProjectStripSymbols := JFlag(Project, 'stripSymbols', False);
  { a package's units come without the platform's, and the IDE loads it as it is }
  ProjectDebugFile := not ProjectStripSymbols and not IsPackageFileName(JStr(Project, 'main')) and
    JFlag(Project, 'debugFile', False);
  ProjectCompression := LowerCase(Trim(JStr(Project, 'compressProgram')));
  if (Target <> btWin64) or IsPackageFileName(JStr(Project, 'main')) then
    ProjectCompression := '';
  ProjectStackSize := JNumber(Project, 'stackSize', 0);
  ProjectRunFolder := JStr(Project, 'runFolder');
  ProjectRuntimePackages := JFlag(Project, 'runtimePackages', False);
  { Delphi's output directory: where the program (and the files it reads beside it) goes - out\<configuration> when not
    set; the units stay in dcu there. $(CONFIG) is the build configuration (Delphi's .\$(Platform)\$(Config)) }
  var OutputSetting := JStr(Project, 'outputDir').Replace('$(CONFIG)', BuiltConfig, [rfReplaceAll, rfIgnoreCase])
    .Replace('$(Config)', BuiltConfig, [rfReplaceAll]);
  if Trim(OutputSetting) <> '' then
    OutDir := IncludeTrailingPathDelimiter(ProjectPath(OutputSetting)) +
      (if Target = btLinux64 then TargetNames[Target] + '\' else '');
end;

{ ---- the packages of the project's own (LumiProjectPackages) ---- }

{ the units of one of them, with its .fcp }
function PackageUnitsDir(const AName: string): string;
begin
  Result := ExtractFilePath(PackagesFile) + AName + '\';
end;

{ the ones the module being built is built on: those a package requires, those a program is linked with }
function UsedPackages: TArray<TProjectPackage>;
begin
  Result := nil;
  if Length(OwnPackages) = 0 then
    Exit;
  var Main := ProjectDir + JStr(Project, 'main');
  if IsPackageFileName(Main) then
    Exit(RequiredPackages(OwnPackages, PackageRequires(Main)));
  for var Package in OwnPackages do
    if Package.Linked then
      Result := Result + [Package];
end;

{ where the package being built for an application is loaded }
function OwnImageBase: string;
begin
  var Index := PackageIndex(OwnPackages, ChangeFileExt(ExtractFileName(JStr(Project, 'main')), ''));
  Result := if Index >= 0 then OwnPackages[Index].ImageBase else '';
end;

{ The library's symbol index plus the project's own units (marked *). }
procedure LoadSymbols;
var
  D: string;
begin
  FreeAndNil(Symbols);
  Symbols := TStringList.Create;
  if FileExists(LibDir + 'symbols.txt') then
    Symbols.LoadFromFile(LibDir + 'symbols.txt', TEncoding.UTF8);
  for D in SourcePaths do
    IndexDir(D, '*', Symbols);
  for var Package in UsedPackages do
    for D in Package.Folders do
      IndexDir(D, '*', Symbols);
  Symbols.Sorted := True;
end;

{ Does ASource name the unit AUnit (as a whole word: in a uses clause, a qualified name)? }
function NamesUnit(const ASource, AUnit: string): Boolean;
begin
  var Lower := LowerCase(ASource);
  var Wanted := LowerCase(AUnit);
  var At := Pos(Wanted, Lower);
  while At > 0 do
  begin
    var Before := if At > 1 then Lower[At - 1] else ' ';
    var After := if At + Length(Wanted) <= Length(Lower) then Lower[At + Length(Wanted)] else ' ';
    if not (Before in ['a'..'z', '0'..'9', '_', '.']) and not (After in ['a'..'z', '0'..'9', '_']) then
      Exit(True);
    At := Pos(Wanted, Lower, At + 1);
  end;
  Result := False;
end;

{ The unit (in the project's folders) that links the form file AFormFile ($R *.form). }
function UnitEmbedding(const AFormFile: string): string;
begin
  Result := '';
  var Lines := TStringList.Create;
  try
    for var Dir in SourcePaths do
    begin
      var Search: TSearchRec;
      if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.pas', faAnyFile, Search) <> 0 then
        Continue;
      try
        repeat
          if IsPassedOver(Dir, Search.Name) then
            Continue;
          var UnitPath := IncludeTrailingPathDelimiter(Dir) + Search.Name;
          Lines.LoadFromFile(UnitPath, TEncoding.UTF8);
          for var Linked in UnitFiles(UnitPath, Lines) do
            if SameText(ExtractFileName(Linked), ExtractFileName(AFormFile)) then
              Exit(UnitPath);
        until FindNext(Search) <> 0;
      finally
        FindClose(Search);
      end;
    end;
  finally
    Lines.Free;
  end;
end;

{ The unit (in the project's folders) that declares "AClass = class(". }
function UnitDeclaring(const AClass: string): string;
begin
  Result := '';
  var Lines := TStringList.Create;
  try
    for var Dir in SourcePaths do
    begin
      var Search: TSearchRec;
      if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.pas', faAnyFile, Search) <> 0 then
        Continue;
      try
        repeat
          if IsPassedOver(Dir, Search.Name) then
            Continue;
          var UnitPath := IncludeTrailingPathDelimiter(Dir) + Search.Name;
          Lines.LoadFromFile(UnitPath, TEncoding.UTF8);
          for var Line in Lines do
            if LowerCase(StringReplace(Trim(Line), ' ', '', [rfReplaceAll])).StartsWith(LowerCase(AClass) + '=class(') then
              Exit(UnitPath);
        until FindNext(Search) <> 0;
      finally
        FindClose(Search);
      end;
    end;
  finally
    Lines.Free;
  end;
end;

{ AText with "AField: AType;" in the class AClass: under its published
  section, or right after its first line (a component's default section is
  published). False when the class is not there or already has the field. }
function AddFieldEdit(var AText: string; const AClass, AField, AType: string): Boolean;
begin
  Result := False;
  var Lines := TStringList.Create;
  try
    Lines.Text := AText;
    var ClassLine := -1;
    for var Index := 0 to Lines.Count - 1 do
      if LowerCase(StringReplace(Trim(Lines[Index]), ' ', '', [rfReplaceAll])).StartsWith(LowerCase(AClass) + '=class(') then
      begin
        ClassLine := Index;
        Break;
      end;
    if ClassLine < 0 then
      Exit;
    var Indent := Copy(Lines[ClassLine], 1, Length(Lines[ClassLine]) - Length(TrimLeft(Lines[ClassLine])));
    var InsertAt := ClassLine + 1;
    var FieldIndent := Indent + '  ';
    for var Index := ClassLine + 1 to Lines.Count - 1 do
    begin
      var Trimmed := LowerCase(Trim(Lines[Index]));
      if (Trimmed = 'end;') or (Trimmed = 'end') then
        Break;
      { the field already there }
      if LowerCase(StringReplace(Trimmed, ' ', '', [rfReplaceAll])).StartsWith(LowerCase(AField) + ':') then
        Exit;
      if Trimmed = 'published' then
      begin
        InsertAt := Index + 1;
        FieldIndent := Copy(Lines[Index], 1, Length(Lines[Index]) - Length(TrimLeft(Lines[Index]))) + '  ';
        Break;
      end;
    end;
    Lines.Insert(InsertAt, FieldIndent + AField + ': ' + AType + ';');
    var LineBreak := if Pos(#13#10, AText) > 0 then #13#10 else #10;
    Lines.LineBreak := LineBreak;
    AText := Lines.Text;
    Result := True;
  finally
    Lines.Free;
  end;
end;

{ a source with a fix in it written; False, said why, when its encoding cannot hold the new text or it cannot be written }
function WriteFixed(const AFile, AText: string; ABom: Boolean): Boolean;
begin
  try
    WriteSource(AFile, AText, ABom);
    Result := True;
  except
    on E: Exception do
    begin
      Say('  not fixed: ' + E.Message);
      Result := False;
    end;
  end;
end;

{ Apply the fixes the last build reported (add or remove a uses entry).  Returns how many were applied. }
function ApplyFixes: Integer;
var
  D: TDiag;
  Done: TStringList;
  Text, Key, What: string;
  E: TTextEdit;
  Ok, Bom: Boolean;
begin
  Result := 0;
  Done := TStringList.Create;
  try
    for D in Diags do
    begin
      if D.FixField <> '' then
      begin
        { a field for the form's new component, and its type's unit }
        var UnitPath := UnitDeclaring(D.FixClass);
        if (UnitPath = '') or (Done.IndexOf(LowerCase(D.FixClass + '.' + D.FixField)) >= 0) then
          Continue;
        Done.Add(LowerCase(D.FixClass + '.' + D.FixField));
        Text := ReadSource(UnitPath, Bom);
        if not AddFieldEdit(Text, D.FixClass, D.FixField, D.FixType) then
          Continue;
        What := 'added the field ' + D.FixField + ': ' + D.FixType + ' to ' + D.FixClass;
        if (D.FixUnit <> '') and not NamesUnit(Text, D.FixUnit) and AddUsesEdit(Text, D.FixUnit, E) then
        begin
          Text := ApplyEdit(Text, E);
          What := What + ', ' + D.FixUnit + ' to uses';
        end;
        if not WriteFixed(UnitPath, Text, Bom) then
          Continue;
        { compiled again for sure: within the same second as its .ppu the compiler would keep it }
        DeleteFile(DcuDir + ChangeFileExt(ExtractFileName(UnitPath), '.ppu'));
        Applied.Add(ExtractFileName(UnitPath) + ': ' + What);
        Say('  fix ' + ExtractFileName(UnitPath) + ': ' + What);
        Inc(Result);
        Continue;
      end;
      if (D.FixAddUses = '') and (D.FixRemoveUses = '') then
        Continue;
      var Target := if D.FixFile <> '' then D.FixFile else D.FileName;
      Key := LowerCase(Target + '|' + D.FixAddUses + '|' + D.FixRemoveUses);
      if Done.IndexOf(Key) >= 0 then
        Continue;
      Done.Add(Key);
      Text := ReadSource(Target, Bom);
      begin
        if D.FixAddUses <> '' then
        begin
          Ok := AddUsesEdit(Text, D.FixAddUses, E);
          What := 'added ' + D.FixAddUses + ' to uses';
        end
        else
        begin
          Ok := RemoveUsesEdit(Text, D.FixRemoveUses, E);
          What := 'removed ' + D.FixRemoveUses + ' from uses';
        end;
        if not Ok then
          Continue;
        if not WriteFixed(Target, ApplyEdit(Text, E), Bom) then
          Continue;
        DeleteFile(DcuDir + ChangeFileExt(ExtractFileName(Target), '.ppu'));
        Applied.Add(ExtractFileName(Target) + ': ' + What);
        Say('  fix ' + ExtractFileName(Target) + ': ' + What);
        Inc(Result);
      end;
    end;
  finally
    Done.Free;
  end;
end;

var
  { the unit PrepareFormsUnit made ('' none): -Fa adds it to the program, to the package's contained units }
  FormsUnitName: string;
  { it registers forms of the project itself, not only its packages' }
  HasOwnForms: Boolean;
  { the unit PrepareResources made for a package's "resources" ('' none; a program's is in ProjectUses) }
  ResourcesUnitName: string;

{ the name of a unit the build makes for a program or package (AMain): a package's is its own, no two packages have
  a unit of the same name }
function GeneratedUnitName(const APrefix, AMain: string): string;
begin
  var Owner := ChangeFileExt(ExtractFileName(AMain), '');
  for var Index := 1 to Owner.Length do
    if not CharInSet(Owner[Index], ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
      Owner[Index] := '_';
  Result := APrefix + Owner;
end;

procedure DeleteUnit(const AFolder, AUnitName: string);
begin
  DeleteFile(AFolder + AUnitName + '.ppu');
  DeleteFile(AFolder + AUnitName + '.o');
end;

{ the class a form file's header names ("form Form1: TForm1 {" - TForm1); '' none }
function FormFileClass(const AFormFile: string): string;
begin
  Result := '';
  var Lines := TStringList.Create;
  try
    Lines.LoadFromFile(AFormFile, TEncoding.UTF8);
    for var Line in Lines do
    begin
      var Trimmed := Trim(Line);
      if (Trimmed = '') or Trimmed.StartsWith('//') or Trimmed.StartsWith('format ') then
        Continue;
      if Trimmed.StartsWith('form ') and (Pos(':', Trimmed) > 0) then
      begin
        var Rest := Trim(Copy(Trimmed, Pos(':', Trimmed) + 1, MaxInt));
        var Length := 0;
        while (Length < Rest.Length) and CharInSet(Rest[Length + 1], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
          Inc(Length);
        Result := Copy(Rest, 1, Length);
      end;
      Exit;
    end;
  finally
    Lines.Free;
  end;
end;

{ is AName in ANames, in any case }
function NameIn(const AName: string; const ANames: array of string): Boolean;
begin
  for var Name in ANames do
    if SameText(Name, AName) then
      Exit(True);
  Result := False;
end;

{ AText calls what registers a form's text or a style sheet. A name in a string or a comment (a template a tool writes out)
  is no call: it put the forms' unit, and vcl.fpl with it, into a server }
function CallsRegisterForms(const AText: string): Boolean;
begin
  Result := False;
  if (Pos('RegisterFormText', AText) = 0) and (Pos('RegisterFormStyle', AText) = 0) and (Pos('RegisterAppStyle', AText) = 0) then
    Exit;
  var At := 1;
  { goes on behind the next AEnd }
  var SkipTo := procedure(const AEnd: string; AFrom: Integer)
    begin
      var Found := Pos(AEnd, AText, AFrom);
      At := if Found = 0 then AText.Length + 1 else Found + AEnd.Length;
    end;
  while At <= AText.Length do
  begin
    var Ahead := Copy(AText, At, 3);
    if (Ahead = '''''''') or (Ahead = '```') then
      SkipTo(Ahead, At + 3)
    else if Ahead.StartsWith('(*') then
      SkipTo('*)', At + 2)
    else if Ahead.StartsWith('//') then
      SkipTo(#10, At)
    else
      case AText[At] of
        '{': SkipTo('}', At);
        '''':
          begin
            Inc(At);
            while (At <= AText.Length) and not CharInSet(AText[At], ['''', #13, #10]) do
              Inc(At);
            Inc(At);
          end;
        'A'..'Z', 'a'..'z', '_':
          begin
            var Start := At;
            while (At <= AText.Length) and CharInSet(AText[At], ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
              Inc(At);
            if NameIn(Copy(AText, Start, At - Start), ['RegisterFormText', 'RegisterFormStyle', 'RegisterAppStyle']) then
              Exit(True);
          end;
      else
        Inc(At);
      end;
  end;
end;

{ the project's sources register a form's text or a style sheet themselves (a form made in code, a test) }
function SourcesRegisterForms: Boolean;
var
  D: string;
  SR: TSearchRec;
  L: TStringList;
begin
  Result := False;
  L := TStringList.Create;
  try
    for D in SourcePaths do
      if FindFirst(IncludeTrailingPathDelimiter(D) + '*.pas', faAnyFile, SR) = 0 then
      try
        repeat
          if IsPassedOver(D, SR.Name) then
            Continue;
          L.LoadFromFile(IncludeTrailingPathDelimiter(D) + SR.Name, TEncoding.UTF8);
          if CallsRegisterForms(L.Text) then
            Exit(True);
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
  finally
    L.Free;
  end;
end;

{ Does the program file itself register style sheets or form texts? Then the form check runs its lines up to the first
  form; else it runs none of them (Vcl.FormFile.Check.FormCheckAfterRegistration). }
function ProgramRegistersForms(const AMain: string): Boolean;
begin
  var Lines := autofree TStringList.Create;
  Lines.LoadFromFile(AMain, TEncoding.UTF8);
  Result := CallsRegisterForms(Lines.Text);
end;

{ the build checks the forms (--formcheck): PrepareFormsUnit made the unit that links the check }
function ProjectHasForms: Boolean;
begin
  Result := HasOwnForms;
end;

{ A form file whose unit (the .pas of its name, with its $R) does not know its class: renamed in one of the two only.
  The program would be built and stop when the form is made. }
function FormsHaveTheirClasses: Boolean;
begin
  Result := True;
  var Lines := TStringList.Create;
  try
    for var Dir in SourcePaths do
    begin
      var Search: TSearchRec;
      if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.form', faAnyFile, Search) <> 0 then
        Continue;
      try
        repeat
          var FormFile := IncludeTrailingPathDelimiter(Dir) + Search.Name;
          var UnitFile := ChangeFileExt(FormFile, '.pas');
          if IsPassedOver(Dir, Search.Name) or not FileExists(UnitFile) then
            Continue;
          var FormClass := FormFileClass(FormFile);
          if FormClass = '' then
            Continue;
          Lines.LoadFromFile(UnitFile, TEncoding.UTF8);
          var Code := Lines.Text;
          if not TRegEx.IsMatch(Code, '(?i)\{\$R\s+(\*|' + TRegEx.Escape(ChangeFileExt(Search.Name, '')) + ')\.form') or
            TRegEx.IsMatch(Code, '(?i)\b' + FormClass + '\b') then
            Continue;
          Lines.LoadFromFile(FormFile, TEncoding.UTF8);
          var Line := 0;
          while (Line < Lines.Count - 1) and not Trim(Lines[Line]).StartsWith('form ') do
            Inc(Line);
          AddDiag(FormFile, Line + 1, Pos(FormClass, Lines[Line]), 'error', 'LUMI1026',
            Format('the form is of the class %s, which %s does not declare: one name in both', [FormClass, ExtractFileName(UnitFile)]));
          Result := False;
        until FindNext(Search) <> 0;
      finally
        FindClose(Search);
      end;
    end;
  finally
    Lines.Free;
  end;
end;

{ The project's forms registered by name (Delphi's RegisterClasses, which a Delphi program writes itself): a unit of
  the build's own in out\dcu, from the form files in the project's folders - each one's class, in the unit that
  declares it. A package's (AMain the program or package): only its contained units' (AContained), each package its own unit (its name in it).
  APackageUnits: those units of the packages of its own a program is linked with, which nothing else in it would use. }
procedure PrepareFormsUnit(const AMain: string; const AContained, APackageUnits: TStringArray);
begin
  FormsUnitName := '';
  HasOwnForms := False;
  var Units: TArray<string> := nil;
  var Classes: TArray<string> := nil;
  var UnitsOfPackages: TStringArray := nil;
  for var Package in OwnPackages do
    UnitsOfPackages := UnitsOfPackages + PackageUnits(Package.Source);
  for var Dir in SourcePaths do
  begin
    var Search: TSearchRec;
    if FindFirst(IncludeTrailingPathDelimiter(Dir) + '*.form', faAnyFile, Search) <> 0 then
      Continue;
    try
      repeat
        if IsPassedOver(Dir, Search.Name) then
          Continue;
        var FormClass := FormFileClass(IncludeTrailingPathDelimiter(Dir) + Search.Name);
        if FormClass = '' then
          Continue;
        { a class the program declares: the program registers it (no unit to use) }
        var Declaring := UnitDeclaring(FormClass);
        if (Declaring = '') or SameText(ExpandFileName(Declaring), ExpandFileName(AMain)) then
          Continue;
        var UnitName := ChangeFileExt(ExtractFileName(Declaring), '');
        if (Length(AContained) > 0) and not NameIn(UnitName, AContained) then
          Continue;
        { a form of one of its packages: that package registers it, linked or loaded; a program that uses the unit for
          this alone would have it twice }
        if (Length(AContained) = 0) and NameIn(UnitName, UnitsOfPackages) then
          Continue;
        if NameIn(FormClass, Classes) then
          Continue;
        Classes := Classes + [FormClass];
        if not NameIn(UnitName, Units) then
          Units := Units + [UnitName];
      until FindNext(Search) <> 0;
    finally
      FindClose(Search);
    end;
  end;
  HasOwnForms := (Length(Classes) > 0) or SourcesRegisterForms;
  if not HasOwnForms and (Length(APackageUnits) = 0) then
  begin
    { no form any more: the program a package is linked to must not find its unit }
    if IsPartOfApplication then
      DeleteUnit(DcuDir, GeneratedUnitName('LumiForms_', AMain));
    Exit;
  end;
  FormsUnitName := GeneratedUnitName('LumiForms_', AMain);
  var Text := 'unit ' + FormsUnitName + ';' + LineEnding + LineEnding +
    '{ made by lumi build from the project''s form files: their classes, found by name (FindClass) and checked by' + LineEnding +
    '  --formcheck (Vcl.FormFile.Check, linked here); each form''s text is its unit''s $R *.form }' + LineEnding + LineEnding +
    'interface' + LineEnding + LineEnding + 'implementation' + LineEnding + LineEnding +
    'uses' + LineEnding + '  ' + string.Join(', ', ['Vcl.FormFile', 'Vcl.FormFile.Check'] + Units + APackageUnits) + ';' + LineEnding + LineEnding +
    'initialization' + LineEnding +
    (if (Length(AContained) = 0) and ProgramRegistersForms(AMain) then '  FormCheckAfterRegistration := True;' + LineEnding else '') +
    (if Length(Classes) > 0 then '  RegisterForms([' + string.Join(', ', Classes) + ']);' + LineEnding else '') + LineEnding +
    'end.' + LineEnding;
  var Path := DcuDir + FormsUnitName + '.pas';
  var Lines := TStringList.Create;
  try
    { unchanged: not written, the unit not compiled again }
    if FileExists(Path) then
    begin
      Lines.LoadFromFile(Path, TEncoding.UTF8);
      if Lines.Text = Text then
        Exit;
    end;
    Lines.Text := Text;
    Lines.WriteBOM := False;
    Lines.SaveToFile(Path, TEncoding.UTF8);
  finally
    Lines.Free;
  end;
end;

{ Does the project register form files or style sheets? Only then is there
  anything for --formcheck (and only then is the program run for it). }
{ a test project's program: it uses LumiTests }
function IsTestProgramFile(const AMain: string): Boolean;
begin
  var Lines := autofree TStringList.Create;
  Lines.LoadFromFile(AMain, TEncoding.UTF8);
  Result := Pos('lumitests', LowerCase(Lines.Text)) > 0;
end;

{ the language files (data\lang\<code>\*.lang, the IDE's Project > Languages) beside the program, where System.Lang
  reads them; with each, the platform's own texts in that language (data\lang\<code>.lang, read first, so the
  project's win). Called when the build is skipped too: a .lang file is none of its inputs }
procedure CopyLanguageFiles;
begin
  var LangDir := ProjectDir + 'data\lang\';
  if not DirectoryExists(LangDir) or SameText(OutDir, ProjectDir) then
    Exit;
  var Folder: TSearchRec;
  if FindFirst(LangDir + '*', faDirectory, Folder) <> 0 then
    Exit;
  try
    repeat
      if ((Folder.Attr and faDirectory) = 0) or (Folder.Name = '.') or (Folder.Name = '..') then
        Continue;
      var Target := OutDir + 'data\lang\';
      ForceDirectories(Target + Folder.Name);
      var Shipped := RuntimeDir + 'data\lang\' + Folder.Name + '.lang';
      if FileExists(Shipped) and not FileExists(LangDir + Folder.Name + '.lang') then
        CopyFile(PChar(Shipped), PChar(Target + Folder.Name + '.lang'), False);
      var Found: TSearchRec;
      if FindFirst(LangDir + Folder.Name + '\*.lang', faAnyFile, Found) = 0 then
      try
        repeat
          CopyFile(PChar(LangDir + Folder.Name + '\' + Found.Name), PChar(Target + Folder.Name + '\' + Found.Name), False);
        until FindNext(Found) <> 0;
      finally
        FindClose(Found);
      end;
    until FindNext(Folder) <> 0;
  finally
    FindClose(Folder);
  end;
end;

{ The project's scripts of tests (.lumiproj "testScripts") are listed beside the program, which reads them each time it
  runs: a script that changed needs no build. Called when the build is skipped too. False: one that is listed is not
  there, or the project has no tests to run them with }
function ListTestScripts(const AMain: string): Boolean;
begin
  var ListName := ChangeFileExt(OutputExe, '.testscripts');
  if Length(JStrings(Project, TestScriptsKey)) = 0 then
  begin
    if FileExists(ListName) then
      DeleteFile(ListName);
    Exit(True);
  end;
  Result := IsTestProgramFile(AMain);
  if not Result then
    AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0103',
      '"testScripts" is for a test project, whose program uses LumiTests: this one has none to run them');
  for var Missing in MissingTestScripts(ProjectDir) do
  begin
    AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0103', '"testScripts" lists a script that is not there: ' + Missing);
    Result := False;
  end;
  if not Result then
    Exit;
  var Lines := autofree TStringList.Create;
  for var FileName in ProjectTestScripts(ProjectDir) do
    Lines.Add(FileName);
  Lines.WriteBOM := False;
  Lines.SaveToFile(ListName, TEncoding.UTF8);
end;

{ The files a form file names with file("...") go beside the program, at the
  same path below it: Vcl.FormFile reads them from there, and the form check
  reports the ones that are missing (LUMI1013). }
procedure CopyFormFiles;
var
  D, Text, Rel, Source, Target: string;
  SR: TSearchRec;
  L: TStringList;
  P, Q: Integer;
begin
  L := TStringList.Create;
  try
    for D in SourcePaths do
      if FindFirst(IncludeTrailingPathDelimiter(D) + '*.form', faAnyFile, SR) = 0 then
      try
        repeat
          if IsPassedOver(D, SR.Name) then
            Continue;
          L.LoadFromFile(IncludeTrailingPathDelimiter(D) + SR.Name, TEncoding.UTF8);
          Text := L.Text;
          P := Pos('file("', Text);
          while P > 0 do
          begin
            Q := Pos('")', Text, P + 6);
            if Q > 0 then
            begin
              Rel := StringReplace(Copy(Text, P + 6, Q - P - 6), '/', '\', [rfReplaceAll]);
              Source := ExpandFileName(IncludeTrailingPathDelimiter(D) + Rel);
              Target := ExpandFileName(OutDir + Rel);
              if FileExists(Source) then
              begin
                ForceDirectories(ExtractFilePath(Target));
                CopyFile(PChar(Source), PChar(Target), False);
              end;
            end;
            P := Pos('file("', Text, P + 6);
          end;
        until FindNext(SR) <> 0;
      finally
        FindClose(SR);
      end;
  finally
    L.Free;
  end;
end;

{ The form file (or style sheet) a diagnostic of the form check names: the program knows its name alone (the FORMFILE
  resource), the file is beside its unit - in one of the project's folders or in a package's of its own. }
function FormCheckFile(const AName: string): string;
begin
  for var Folder in SourcePaths do
  begin
    Result := IncludeTrailingPathDelimiter(Folder) + AName;
    if FileExists(Result) then
      Exit(ExpandFileName(Result));
  end;
  for var Package in OwnPackages do
    for var Folder in Package.Folders do
    begin
      Result := IncludeTrailingPathDelimiter(Folder) + AName;
      if FileExists(Result) then
        Exit(ExpandFileName(Result));
    end;
  Result := ProjectDir + AName;
end;

{ Is this what the build of one of the project's own packages has said? Not when it is an error in this project alone
  ("warningsAsErrors"). }
function SaidOfPackage(const AFile: string; ALine, AColumn: Integer; const ACode, AMessage: string): Boolean;
begin
  for var Wanted in ProjectWarningsAsErrors do
    if SameText(Trim(Wanted), ACode) then
      Exit(False);

  for var Known in PackageDiags do
    if (Known.Line = ALine) and (Known.Col = AColumn) and (Known.Code = ACode) and (Known.Message = AMessage) and
      SameText(Known.FileName, AFile) then
      Exit(True);
  Result := False;
end;

const
  { how long the form check may take. It answers before the program's own lines (Vcl.FormFile.Check), so what waits
    longer is code of a unit's initialization }
  FormCheckLimit = 120 * 1000;

{ AIsPackage: a package does not run - the design host loads it and checks its forms (lumidesign packagecheck) }
function FormCheck(AIsPackage: Boolean): Boolean;
var
  Report, Output: string;
  Data: TJsonArray;
  I: Integer;
  O: TJsonObject;
  S: TStringList;
begin
  { in the configuration's folder whatever the outputDir: the schema beside it is what lumilsp reads }
  ForceDirectories(ConfigDir);
  Report := ConfigDir + 'formcheck.json';
  DeleteFile(Report);
  { on a desktop nobody sees: whatever a unit's initialization shows is not on the user's screen, nor waits there for
    ever }
  var Desktop: TOwnDesktop := nil;
  try
    Desktop := TOwnDesktop.Create;
  except
    { a session without one (a service): the check shows nothing itself }
    on EOSError do
      Desktop := nil;
  end;
  var IsStopped := False;
  var Raw: RawByteString;
  try
    var DesktopName := if Assigned(Desktop) then Desktop.Name else '';
    if AIsPackage then
      RunCapture(ExtractFilePath(ParamStr(0)) + 'lumidesign.exe', ['packagecheck', OutputExe, Report], OutDir, True, nil, Raw,
        FormCheckLimit, @IsStopped, DesktopName)
    else
      RunCapture(OutputExe, ['--formcheck', Report], OutDir, True, nil, Raw, FormCheckLimit, @IsStopped, DesktopName);
  finally
    Desktop.Free;
  end;
  Output := UTF8Decode(Raw);
  if IsStopped then
  begin
    AddDiag(OutputExe, 0, 0, 'error', 'LUMI0003', Format('the form check did not end in %d seconds and was stopped: ' +
      'the initialization of a unit waits for something (a message box, a connection)', [FormCheckLimit div 1000]));
    Exit(False);
  end;
  if not FileExists(Report) then
  begin
    AddDiag(OutputExe, 0, 0, 'error', 'LUMI0003', 'form check did not run: ' + Trim(Output));
    Exit(False);
  end;
  S := TStringList.Create;
  try
    S.LoadFromFile(Report, TEncoding.UTF8);
    Data := ParseJsonArray(S.Text);
  finally
    S.Free;
  end;
  if Data = nil then
  begin
    AddDiag(OutputExe, 0, 0, 'error', 'LUMI0003', 'form check report is not a JSON array: ' + Report);
    Exit(False);
  end;
  try
    for I := 0 to Data.Count - 1 do
    begin
      O := Data.O[I];
      var FormFile := FormCheckFile(JStr(O, 'file'));
      if SaidOfPackage(FormFile, JInt(O, 'line'), JInt(O, 'column'), JStr(O, 'code'), JStr(O, 'message')) then
        Continue;
      AddDiag(FormFile, JInt(O, 'line'), JInt(O, 'column'), JStr(O, 'severity'),
        JStr(O, 'code'), JStr(O, 'message'));
      { an unknown component class: the unit that declares it, added to the
        unit that holds the form file (the program does not link it yet) }
      if (JStr(O, 'code') = 'LUMI1001') and (Pos('unknown component class "', JStr(O, 'message')) = 1) then
      begin
        var ClassName := Copy(JStr(O, 'message'), Length('unknown component class "') + 1, MaxInt);
        ClassName := Copy(ClassName, 1, Pos('"', ClassName) - 1);
        var Owners := DeclaringUnits(ClassName);
        var FormUnit := UnitEmbedding(ExtractFileName(JStr(O, 'file')));
        if (Length(Owners) > 0) and (FormUnit <> '') then
        begin
          Diags[High(Diags)].Message := Diags[High(Diags)].Message + Format(' - declared in %s: add it to the uses of %s',
            [string.Join(' or ', Owners), ExtractFileName(FormUnit)]);
          Diags[High(Diags)].FixAddUses := Owners[0];
          Diags[High(Diags)].FixFile := FormUnit;
        end;
      end;
      if O.Types['fix'] = jdtObject then
      begin
        var Fix := O.O['fix'];
        Diags[High(Diags)].FixField := JStr(Fix, 'addField');
        Diags[High(Diags)].FixType := JStr(Fix, 'type');
        Diags[High(Diags)].FixUnit := JStr(Fix, 'unit');
        Diags[High(Diags)].FixClass := JStr(Fix, 'class');
      end;
    end;
  finally
    Data.Free;
  end;
  Result := ErrorCount = 0;
end;

{ AText as an .rc wide string: every character past ASCII as \xHHHH (the script's text, in whatever encoding it is written, stays safe) }
function RcWide(const AText: string): string;
begin
  Result := 'L"';
  for var Character in AText do
    if Character = '"' then
      Result := Result + '""'
    else if Character = '\' then
      Result := Result + '\\'
    else if (Ord(Character) < 32) or (Ord(Character) > 126) then
      Result := Result + '\x' + IntToHex(Ord(Character), 4)
    else
      Result := Result + Character;
  Result := Result + '"';
end;

{ the manifest a program gets (Delphi's "auto generate"): Common Controls 6, the execution level asked
  (.lumiproj "executionLevel": asInvoker, highestAvailable, requireAdministrator), Windows 10 and 11, per-monitor
  DPI v2, long paths }
function AutoManifest(const ALevel: string): string;
begin
  Result := '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>' + LineEnding +
    '<assembly xmlns="urn:schemas-microsoft-com:asm.v1" manifestVersion="1.0">' + LineEnding +
    '  <dependency><dependentAssembly><assemblyIdentity type="win32" name="Microsoft.Windows.Common-Controls" ' +
    'version="6.0.0.0" processorArchitecture="*" publicKeyToken="6595b64144ccf1df" language="*"/></dependentAssembly></dependency>' + LineEnding +
    '  <trustInfo xmlns="urn:schemas-microsoft-com:asm.v3"><security><requestedPrivileges>' +
    '<requestedExecutionLevel level="' + ALevel + '" uiAccess="false"/></requestedPrivileges></security></trustInfo>' + LineEnding +
    '  <compatibility xmlns="urn:schemas-microsoft-com:compatibility.v1"><application>' +
    '<supportedOS Id="{8e0f7a12-bfb3-4fe8-b9a5-48fd50a15a9a}"/></application></compatibility>' + LineEnding +
    '  <application xmlns="urn:schemas-microsoft-com:asm.v3"><windowsSettings>' + LineEnding +
    '    <dpiAware xmlns="http://schemas.microsoft.com/SMI/2005/WindowsSettings">true/pm</dpiAware>' + LineEnding +
    '    <dpiAwareness xmlns="http://schemas.microsoft.com/SMI/2016/WindowsSettings">PerMonitorV2</dpiAwareness>' + LineEnding +
    '    <longPathAware xmlns="http://schemas.microsoft.com/SMI/2016/WindowsSettings">true</longPathAware>' + LineEnding +
    '  </windowsSettings></application>' + LineEnding +
    '</assembly>' + LineEnding;
end;

{ "1.2.3.4" as the version's four numbers (missing ones 0) }
function VersionNumbers(const AText: string): TArray<Integer>;
begin
  Result := [0, 0, 0, 0];
  var Parts := AText.Split(['.']);
  for var Index := 0 to High(Parts) do
    if Index <= 3 then
      Result[Index] := StrToIntDef(Trim(Parts[Index]), 0);
end;

function PrepareResourcesScript(AGenerated: TStringList): Boolean; forward;

var
  { where this build's sources are from: into the program and a server's release ("buildInfo": false: not asked) }
  Origin: TBuildOrigin;

procedure FindOrigin(const ACommand: string);
begin
  Origin := Default(TBuildOrigin);
  { a test's program is nobody's to trace }
  if (ACommand = 'test') or (ACommand = 'tests') or (ACommand = 'check') then
    Exit;
  if (Project.Types['buildInfo'] = jdtBool) and not Project.B['buildInfo'] then
    Exit;
  Origin := OriginOf(ProjectDir + JStr(Project, 'main'), SourcePaths);
end;

// the project file's "resources" (a list of file, name, type: Delphi's Resources and Images) into the program: a .rc
// of them, lumires makes it a .res, a unit of the build's own (LumiResources, in out\dcu) links it and the
// compiler adds that unit to the program (--project-uses). TResourceStream reads them by name. A package's unit is
// LumiResources_<package>, one of its contained units (-Fa): its resources are in the .fpl, found by the module's handle
// (HInstance in the package's code).
// A program also gets what Delphi's Application and Version Info pages make: its manifest ("manifest": auto, the
// default; none; or a file), its icon ("icon": MAINICON), its title ("title": the LUMITITLE string
// Application.Title reads) and its version information ("versionInfo": version, language, strings).
function PrepareResources(const APaths: array of string; AProgram: Boolean): Boolean;
begin
  Result := True;
  ResourcesUnitName := 'LumiResources';
  if IsPackageFileName(JStr(Project, 'main')) then
    ResourcesUnitName := GeneratedUnitName('LumiResources_', JStr(Project, 'main'));
  var Generated := TStringList.Create;
  try
    if AProgram then
    begin
      { the manifest and the icon are Windows' }
      var Manifest := if Target = btLinux64 then 'none' else JStr(Project, 'manifest');
      if (Manifest = '') or SameText(Manifest, 'auto') then
      begin
        var Level := JStr(Project, 'executionLevel');
        if not (SameText(Level, 'highestAvailable') or SameText(Level, 'requireAdministrator')) then
          Level := 'asInvoker';
        ForceDirectories(DcuDir);
        with TStringList.Create do
        try
          Text := AutoManifest(Level);
          WriteBOM := False;
          SaveToFile(DcuDir + 'program.manifest', TEncoding.UTF8);
        finally
          Free;
        end;
        Generated.Add('1 24 "' + (DcuDir + 'program.manifest').Replace('\', '/') + '"');
      end
      else if not SameText(Manifest, 'none') then
      begin
        var ManifestFile := ExpandFileName(ProjectDir + Manifest);
        if not FileExists(ManifestFile) then
        begin
          AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0013', 'manifest file not found: ' + ManifestFile);
          Exit(False);
        end;
        Generated.Add('1 24 "' + ManifestFile.Replace('\', '/') + '"');
      end;
      var Icon := if Target = btLinux64 then '' else JStr(Project, 'icon');
      if Icon <> '' then
      begin
        var IconFile := ExpandFileName(ProjectDir + Icon);
        if not FileExists(IconFile) then
        begin
          AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0013', 'icon file not found: ' + IconFile);
          Exit(False);
        end;
        Generated.Add('MAINICON ICON "' + IconFile.Replace('\', '/') + '"');
      end;
      var Title := JStr(Project, 'title');
      if Title <> '' then
      begin
        Generated.Add('STRINGTABLE');
        Generated.Add('BEGIN');
        Generated.Add('  64000, ' + RcWide(Title));
        Generated.Add('END');
      end;
      { TAppInfo.BuildResource }
      if Origin.Commit <> '' then
      begin
        Generated.Add('STRINGTABLE');
        Generated.Add('BEGIN');
        Generated.Add('  64001, ' + RcWide(Origin.ResourceText));
        Generated.Add('END');
      end;
      if Project.Types['versionInfo'] = jdtObject then
      begin
        var Info := Project.O['versionInfo'];
        var Numbers := VersionNumbers(JStr(Info, 'version'));
        var Dotted := Format('%d.%d.%d.%d', [Numbers[0], Numbers[1], Numbers[2], Numbers[3]]);
        var Commas := Format('%d,%d,%d,%d', [Numbers[0], Numbers[1], Numbers[2], Numbers[3]]);
        var Language := JNumber(Info, 'language', 1042);
        var Block := IntToHex(Language, 4) + '04B0';
        Generated.Add('1 VERSIONINFO');
        Generated.Add('FILEVERSION ' + Commas);
        Generated.Add('PRODUCTVERSION ' + Commas);
        Generated.Add('FILEFLAGSMASK 0x3F');
        Generated.Add('FILEFLAGS 0x0');
        Generated.Add('FILEOS 0x40004');
        Generated.Add('FILETYPE 0x1');
        Generated.Add('FILESUBTYPE 0x0');
        Generated.Add('BEGIN');
        Generated.Add('  BLOCK "StringFileInfo"');
        Generated.Add('  BEGIN');
        Generated.Add('    BLOCK "' + Block + '"');
        Generated.Add('    BEGIN');
        { Delphi's keys: FileVersion and ProductVersion from the version unless given }
        var Strings: TJsonObject := nil;
        if Info.Types['strings'] = jdtObject then
          Strings := Info.O['strings'];
        var HasFile := Assigned(Strings) and Strings.Contains('FileVersion');
        var HasProduct := Assigned(Strings) and Strings.Contains('ProductVersion');
        if not HasFile then
          Generated.Add('      VALUE "FileVersion", ' + RcWide(Dotted));
        if not HasProduct then
          Generated.Add('      VALUE "ProductVersion", ' + RcWide(Dotted));
        if Assigned(Strings) then
          for var Index := 0 to Strings.Count - 1 do
            Generated.Add('      VALUE "' + Strings.Names[Index] + '", ' + RcWide(Strings.S[Strings.Names[Index]]));
        Generated.Add('    END');
        Generated.Add('  END');
        Generated.Add('  BLOCK "VarFileInfo"');
        Generated.Add('  BEGIN');
        Generated.Add('    VALUE "Translation", 0x' + IntToHex(Language, 4) + ', 1200');
        Generated.Add('  END');
        Generated.Add('END');
      end;
    end;
    if (Project.Types['resources'] <> jdtArray) or (Project.A['resources'].Count = 0) then
      if Generated.Count = 0 then
      begin
        { none any more: an earlier build's unit goes }
        DeleteFile(DcuDir + ResourcesUnitName + '.pas');
        ResourcesUnitName := '';
        Exit;
      end;
    Result := PrepareResourcesScript(Generated);
  finally
    Generated.Free;
  end;
end;

{ the file of one of the project's "resources": relative to the project, or $(LUMI)/.... A sample may name one in a
  checkout of the platform beside it (../lumi/source/vcl/TextEditor/Highlighters/JSON.json); without the checkout it is
  the same file of this installation. Files alone: a folder of "paths" there stays what it is, as the platform's units
  come from its library and never from its sources }
function ResourceFileOf(const AFile: string): string;
const
  Checkout = '../lumi/';
begin
  Result := ProjectPath(AFile);
  if FileExists(Result) then
    Exit;

  var Named := AFile.Replace('\', '/').ToLower;
  while Named.StartsWith('../../') do
    Delete(Named, 1, Length('../'));
  if Named.StartsWith(Checkout) then
  begin
    { its own letters: the lower-case copy is for the comparison }
    var OwnFile := PlatformDir + Copy(AFile, Length(AFile) - (Length(Named) - Length(Checkout)) + 1, MaxInt).Replace('/', '\');
    if FileExists(OwnFile) then
      Result := OwnFile;
  end;
end;

{ the .rc (the generated lines, then the project file's "resources") into out\dcu\resources.res and its unit }
function PrepareResourcesScript(AGenerated: TStringList): Boolean;
begin
  Result := True;
  var List: TJsonArray := nil;
  if Project.Types['resources'] = jdtArray then
    List := Project.A['resources'];
  var Script := TStringList.Create;
  try
    Script.Add('#pragma code_page(65001)');
    Script.AddStrings(AGenerated);
    { the project file's "resources" (none: List is nil and the loop does not run) }
    for var Index := 0 to (if Assigned(List) then List.Count else 0) - 1 do
    begin
      var Item := List.O[Index];
      var FileName := ResourceFileOf(JStr(Item, 'file'));
      var Name := UpperCase(JStr(Item, 'name'));
      var Kind := UpperCase(if Item.Types['type'] = jdtString then Item.S['type'] else 'RCDATA');
      if not FileExists(FileName) then
      begin
        AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0013', 'resource file not found: ' + FileName);
        Result := False;
        Continue;
      end;
      Script.Add(Format('%s %s "%s"', [Name, Kind, FileName.Replace('\', '/')]));
    end;
    if not Result then
      Exit;
    ForceDirectories(DcuDir);
    Script.WriteBOM := False;
    Script.SaveToFile(DcuDir + 'resources.rc', TEncoding.UTF8);
  finally
    Script.Free;
  end;
  { the .rc -> .res: lumires, beside this program (UTF-8 scripts) }
  var Output: string;
  var ResourceCompiler := ExtractFilePath(ParamStr(0)) + 'lumires.exe';
  if (RunTool(ResourceCompiler, [DcuDir + 'resources.rc', '-o', DcuDir + 'resources.res'], '', Output) <> 0) or
    not FileExists(DcuDir + 'resources.res') then
  begin
    AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0013', 'resources did not compile: ' + Trim(Output));
    Exit(False);
  end;
  var UnitText := TStringList.Create;
  try
    UnitText.Text := 'unit ' + ResourcesUnitName + ';' + LineEnding + LineEnding +
      '{ made by lumi build from the project file''s "resources": it links them into the program }' + LineEnding + LineEnding +
      'interface' + LineEnding + LineEnding + 'implementation' + LineEnding + LineEnding + '{$R resources.res}' + LineEnding + LineEnding +
      'end.' + LineEnding;
    UnitText.WriteBOM := False;
    { unchanged: not written, the unit not compiled again (the linker reads resources.res itself) }
    var Existing := '';
    if FileExists(DcuDir + ResourcesUnitName + '.pas') then
    begin
      var Before := autofree TStringList.Create;
      Before.LoadFromFile(DcuDir + ResourcesUnitName + '.pas', TEncoding.UTF8);
      Existing := Before.Text;
    end;
    if Existing <> UnitText.Text then
      UnitText.SaveToFile(DcuDir + ResourcesUnitName + '.pas', TEncoding.UTF8);
  finally
    UnitText.Free;
  end;
  if SameText(ResourcesUnitName, 'LumiResources') then
    ProjectUses := ProjectUses + ['LumiResources'];
end;

{ ---- build events ---- }

const
  { the macros of the build events' commands, RAD Studio's names, in any case }
  BuildMacroNames: array[0..11] of string = ('OUTPUTPATH', 'OUTPUTDIR', 'OUTPUTNAME', 'OUTPUTFILENAME', 'OUTPUTEXT',
    'PROJECTPATH', 'PROJECTDIR', 'PROJECTNAME', 'PROJECTFILENAME', 'PROJECTEXT', 'CONFIG', 'PLATFORM');

{ ACommand with the build's macros: $(OUTPUTPATH) the module the build writes, $(OUTPUTDIR) its folder (with its
  backslash), $(OUTPUTNAME) its name, $(OUTPUTFILENAME) with its extension, $(OUTPUTEXT) the extension (with its
  dot); the same of the project's main file ($(PROJECTPATH) ...); $(CONFIG) the build configuration, $(PLATFORM)
  Win64 or Linux64 - then an environment variable's value ($(PATH)); an unknown name stays as it is }
function ExpandBuildMacros(const ACommand, AMain: string): string;
begin
  Result := '';
  var At := 1;
  while At <= Length(ACommand) do
  begin
    var Close := Pos(')', ACommand, At + 2);
    if (ACommand[At] = '$') and (At < Length(ACommand)) and (ACommand[At + 1] = '(') and (Close > 0) then
    begin
      var Name := UpperCase(Copy(ACommand, At + 2, Close - At - 2));
      var Value := '';
      var Known := True;
      if Name = 'OUTPUTPATH' then Value := OutputExe
      else if Name = 'OUTPUTDIR' then Value := ExtractFilePath(OutputExe)
      else if Name = 'OUTPUTNAME' then Value := ChangeFileExt(ExtractFileName(OutputExe), '')
      else if Name = 'OUTPUTFILENAME' then Value := ExtractFileName(OutputExe)
      else if Name = 'OUTPUTEXT' then Value := ExtractFileExt(OutputExe)
      else if Name = 'PROJECTPATH' then Value := AMain
      else if Name = 'PROJECTDIR' then Value := ExtractFilePath(AMain)
      else if Name = 'PROJECTNAME' then Value := ChangeFileExt(ExtractFileName(AMain), '')
      else if Name = 'PROJECTFILENAME' then Value := ExtractFileName(AMain)
      else if Name = 'PROJECTEXT' then Value := ExtractFileExt(AMain)
      else if Name = 'CONFIG' then Value := BuiltConfig
      else if Name = 'PLATFORM' then Value := TargetPlatforms[Target]
      else if (Name <> '') and (GetEnvironmentVariable(Name) <> '') then Value := GetEnvironmentVariable(Name)
      else Known := False;
      if Known then
      begin
        Result := Result + Value;
        At := Close + 1;
        Continue;
      end;
    end;
    Result := Result + ACommand[At];
    Inc(At);
  end;
end;

{ the commands of AKey ("preBuild" or "postBuild") to run: none when the project turned them off ("preBuildDisabled",
  "postBuildDisabled") }
function BuildEventCommands(const AKey: string): TStringArray;
begin
  Result := if JBool(Project, AKey + 'Disabled') then nil else JStrings(Project, AKey);
end;

{ the project file's AKey ("preBuild" or "postBuild", a build configuration's over the project's): each command in the
  project's folder through cmd, its output to the build's progress and the report; one that fails (exit code not
  0) fails the build, the ones after it not run }
function RunBuildEvents(const AKey, AMain: string): Boolean;
begin
  Result := True;
  var Commands := BuildEventCommands(AKey);
  if Length(Commands) = 0 then
    Exit;
  var Shell := GetEnvironmentVariable('ComSpec');
  if Shell = '' then
    Shell := 'cmd.exe';
  ForceDirectories(DcuDir);
  var Batch := DcuDir + 'lumi_' + LowerCase(AKey) + '.cmd';
  for var Command in Commands do
  begin
    if Trim(Command) = '' then
      Continue;
    var Expanded := ExpandBuildMacros(Command, AMain);
    Say('  ' + AKey + ': ' + Expanded);
    EventOutput := EventOutput + ['[' + AKey + '] ' + Expanded];
    { a batch file of its own: cmd reads its line as typed, quotes and all (a command line's quoting rules are
      not cmd's); UTF-8, as the code page it runs in }
    var Lines := TStringList.Create;
    try
      Lines.Add('@echo off');
      Lines.Add('chcp 65001 >nul');
      Lines.Add(Expanded);
      Lines.WriteBOM := False;
      Lines.SaveToFile(Batch, TEncoding.UTF8);
    finally
      Lines.Free;
    end;
    var Output: string;
    var ExitCode := 0;
    var Streaming := StreamCompiler;
    StreamCompiler := ProgressMode;
    try
      try
        ExitCode := RunTool(Shell, ['/d', '/c', Batch], ProjectDir, Output);
      except
        on E: Exception do
        begin
          Output := E.Message;
          ExitCode := -1;
        end;
      end;
    finally
      StreamCompiler := Streaming;
    end;
    for var Line in Output.Split([#10]) do
      if Trim(Line) <> '' then
      begin
        EventOutput := EventOutput + [TrimRight(Line)];
        if not ProgressMode then
          Say('    ' + TrimRight(Line));
      end;
    if ExitCode <> 0 then
    begin
      AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0020', AKey + ' command failed (exit code ' +
        IntToStr(ExitCode) + '): ' + Expanded);
      Exit(False);
    end;
  end;
end;

{$REGION 'up to date'}

{ A build whose inputs have not changed since the last one that succeeded is not run again (Delphi's Compile: the
  compiler would still compile the program and link it - 2 s on a 200-unit project, docs\bench-delphi-2026-12-07.md).
  The inputs: lumi, the compiler and the platform library (LibStamp), the configuration files, the project's options
  and configuration, every file in the project's folders, the folders of the main file and of the units named with a file among them,
  and the files the sources there include, embed or link from any other folder (LumiSourceFiles). The output
  too: another configuration's build (debug, release) writes the same file. "lumi rebuild" builds everything again.
  Recorded in the units' folder (uptodate.json) with the build's diagnostics, which a skipped build reports again. }

const
  UpToDateFile = 'uptodate.json';

{ "versionInfo" as this build has it: its configuration's, else the project's; nil there is none }
function VersionInfoIn(ARoot: TJsonObject): TJsonObject;
begin
  Result := nil;
  if (BuiltConfig <> '') and (ARoot.Types['configurations'] = jdtObject) and
    (ARoot.O['configurations'].Types[BuiltConfig] = jdtObject) and
    (ARoot.O['configurations'].O[BuiltConfig].Types['versionInfo'] = jdtObject) then
    Exit(ARoot.O['configurations'].O[BuiltConfig].O['versionInfo']);
  if ARoot.Types['versionInfo'] = jdtObject then
    Result := ARoot.O['versionInfo'];
end;

{ every build has a build number of its own ("versionInfo": "autoIncrement") }
function CountsBuilds: Boolean;
begin
  Result := (Project.Types['versionInfo'] = jdtObject) and (Project.O['versionInfo'].Types['autoIncrement'] = jdtBool) and
    Project.O['versionInfo'].B['autoIncrement'];
end;

{ the project file's version changed in its text, the rest of it as it is; False: that version is not in it (the
  file was changed since it was read) }
function WriteVersion(const AOld, ANew: string): Boolean;
begin
  Result := False;
  var FileName := ProjectFileOf(ProjectDir);
  var Text := TEncoding.UTF8.GetString(TFile.ReadAllBytes(FileName));
  var Section := Pos('"versionInfo"', Text);
  while Section > 0 do
  begin
    var Name := Pos('"version"', Text, Section);
    if Name = 0 then
      Exit;
    var Start := Pos('"', Text, Name + Length('"version"'));
    if (Start > 0) and (Copy(Text, Start + 1, Length(AOld) + 1) = AOld + '"') then
    begin
      var Changed := Copy(Text, 1, Start) + ANew + Copy(Text, Start + 1 + Length(AOld), MaxInt);
      { the right one of several (a configuration may have its own): what a build reads is the new one }
      var Root := autofree ParseJsonObject(Changed.TrimLeft([#$FEFF]));
      if Assigned(Root) then
      begin
        var Info := VersionInfoIn(Root);
        if Assigned(Info) and (JStr(Info, 'version') = ANew) then
        begin
          TAtomicFile.WriteAllBytes(FileName, TEncoding.UTF8.GetBytes(Changed));
          Exit(True);
        end;
      end;
    end;
    Section := Pos('"versionInfo"', Text, Section + 1);
  end;
end;

{ the version after AText: its fourth number one more; '' when that is the last a version resource holds }
function NextBuildVersion(const AText: string): string;
begin
  var Numbers := VersionNumbers(AText);
  if Numbers[3] >= 65535 then
    Exit('');
  Result := Format('%d.%d.%d.%d', [Numbers[0], Numbers[1], Numbers[2], Numbers[3] + 1]);
end;

{ a counted project's file in the inputs: without its version, which the build itself changes, and that in a line
  of its own }
function CountedVersionLine(const AVersion: string): string;
begin
  Result := 'countedVersion=' + AVersion + sLineBreak;
end;

{ what a build reads, taken before it starts: a file saved while it runs makes the next one build }
function InputsFingerprint(const AMain: string): string;
begin
  var Lines := TStringList.Create;
  try
    Lines.Add(FileStamp(ParamStr(0)));
    Lines.Add(LibStamp);
    Lines.Add(FileStamp(LibDir + 'base.cfg'));
    Lines.Add(FileStamp(PlatformDir + 'platform.cfg'));
    Lines.Add('target=' + TargetNames[Target]);
    Lines.Add(FileStamp(IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'Lumi\lumiStudio\options.json'));
    Lines.Add('config=' + ConfigName + ' debug=' + BoolToStr(ProjectDebugInfo, True) + ' file=' + BoolToStr(ProjectDebugFile, True) +
      ' compress=' + ProjectCompression);
    { the packages of its own: as they are now (they are built before) }
    for var Package in if IsPackageFileName(AMain) then UsedPackages else OwnPackages do
      Lines.Add(Format('%s linked=%s %s', [FileStamp(OutDir + FplName(Package.Name)), BoolToStr(Package.Linked, True),
        FileStamp(PackageUnitsDir(Package.Name) + Package.Name + '.fcp')]));
    if IsPartOfApplication then
      Lines.Add('place=' + OwnImageBase);
    if Origin.Commit <> '' then
      Lines.Add('commit=' + Origin.Key);

    var CountedFile := if CountsBuilds then ExpandFileName(ProjectFileOf(ProjectDir)) else '';
    if CountedFile <> '' then
    begin
      var Root := autofree ParseJsonObject(TFile.ReadAllText(CountedFile, TEncoding.UTF8));
      if Assigned(Root) then
      begin
        var Info := VersionInfoIn(Root);
        var Version := '';
        if Assigned(Info) then
        begin
          Version := JStr(Info, 'version');
          Info.Remove('version');
        end;
        Lines.Add('project=' + Root.ToJSON);
        Lines.Add(CountedVersionLine(Version).TrimRight);
      end;
    end;

    { packages.cfg is not one: lumi writes it, always the same }
    var Files := TStringList.Create;
    var Folders := TStringList.Create;
    try
      { "paths": ["."] names the project's folder again }
      Folders.CaseSensitive := False;
      for var Folder in SourcePaths do
        if Folders.IndexOf(ExcludeTrailingPathDelimiter(Folder)) < 0 then
          Folders.Add(ExcludeTrailingPathDelimiter(Folder));
      { "main" may be from any folder, with the files it includes and the units it finds beside it }
      var MainFolder := ExtractFileDir(ExpandFileName(AMain));
      if Folders.IndexOf(MainFolder) < 0 then
        Folders.Add(MainFolder);

      { what the sources take in from elsewhere, each once }
      var Taken := autofree TStringList.Create;
      Taken.CaseSensitive := False;
      Taken.Sorted := True;
      Taken.Duplicates := dupIgnore;
      var Paths: TArray<string> := Folders.ToStringArray;
      { the scripts of tests are read by the program as it runs: one that changed is nothing to build for }
      var Scripts := ProjectTestScripts(ProjectDir);
      for var Folder in Folders do
      begin
        var Found: TSearchRec;
        if FindFirst(IncludeTrailingPathDelimiter(Folder) + '*', faAnyFile, Found) = 0 then
        try
          repeat
            if ((Found.Attr and faDirectory) = 0) and ((CountedFile = '') or
              not SameText(ExpandFileName(IncludeTrailingPathDelimiter(Folder) + Found.Name), CountedFile)) then
            begin
              var FileName := IncludeTrailingPathDelimiter(Folder) + Found.Name;
              if NameIn(ExpandFileName(FileName), Scripts) then
                Continue;
              Files.Add(FileStamp(FileName));
              if IsPascalSource(FileName) then
                for var Named in SourceFiles.FilesOf(FileName, Paths) do
                  if Folders.IndexOf(ExtractFileDir(Named)) < 0 then
                    Taken.Add(Named);
            end;
          until FindNext(Found) <> 0;
        finally
          FindClose(Found);
        end;
      end;

      for var Named in Taken do
        Files.Add(FileStamp(Named));

      { "resources" may be from any folder }
      if Project.Types['resources'] = jdtArray then
        for var I := 0 to Project.A['resources'].Count - 1 do
          Files.Add(FileStamp(ResourceFileOf(JStr(Project.A['resources'].O[I], 'file'))));

      Files.Sort;
      Lines.AddStrings(Files);
    finally
      Folders.Free;
      Files.Free;
    end;

    Result := Lines.Text;
  finally
    Lines.Free;
  end;
end;

{ a build that may be skipped: build or run, nothing done around it (--fix, coverage, build events) }
{ (lumi tests: of a project with scripts, which change without the program) }
function MaySkipBuild(const ACommand: string): Boolean;
begin
  Result := ((ACommand = 'build') or (ACommand = 'run') or
    (ACommand = 'tests') and (Length(JStrings(Project, TestScriptsKey)) > 0)) and not FixMode and not CoverageMode and
    (Length(BuildEventCommands('preBuild')) = 0) and (Length(BuildEventCommands('postBuild')) = 0);
end;

function DiagnosticsJson: TJsonArray;
begin
  Result := TJsonArray.Create;
  for var Diagnostic in Diags do
    Result.Add(JsonObjectOf(['file', Diagnostic.FileName, 'line', Diagnostic.Line, 'column', Diagnostic.Col,
      'severity', Diagnostic.Severity, 'code', Diagnostic.Code, 'message', Diagnostic.Message,
      'addUses', Diagnostic.FixAddUses, 'removeUses', Diagnostic.FixRemoveUses, 'class', Diagnostic.FixClass,
      'field', Diagnostic.FixField, 'type', Diagnostic.FixType, 'unit', Diagnostic.FixUnit,
      'fixFile', Diagnostic.FixFile, 'candidates', string.Join(',', Diagnostic.Candidates)]));
end;

{ the .dbg beside the program this build makes; '' when it makes none }
function DebugFileStamp(const AProgram: string): string;
begin
  var DebugFile := ChangeFileExt(AProgram, '.dbg');
  Result := if ProjectDebugFile or (ProjectCompression <> '') and FileExists(DebugFile) then FileStamp(DebugFile) else '';
end;

procedure SaveUpToDate(const AInputs: string);
begin
  var Record_ := JsonObjectOf(['inputs', AInputs, 'output', FileStamp(OutputExe), 'debugFile', DebugFileStamp(OutputExe)]);
  try
    Record_.A['diagnostics'] := DiagnosticsJson;
    ForceDirectories(DcuDir);
    var Lines := TStringList.Create;
    try
      Lines.Text := Record_.ToJSON(False);
      Lines.WriteBOM := False;
      Lines.SaveToFile(DcuDir + UpToDateFile, TEncoding.UTF8);
    finally
      Lines.Free;
    end;
  finally
    Record_.Free;
  end;
end;

{ the last build's record matches these inputs and its output is still the one it made: its output and
  diagnostics taken, True }
function TakeUpToDate(const AInputs: string): Boolean;
begin
  Result := False;
  if not FileExists(DcuDir + UpToDateFile) then
    Exit;

  var Lines := TStringList.Create;
  var Saved: TJsonObject := nil;
  try
    Lines.LoadFromFile(DcuDir + UpToDateFile, TEncoding.UTF8);
    Saved := ParseJsonObject(Lines.Text);
    if (Saved = nil) or (Saved.S['inputs'] <> AInputs) then
      Exit;

    var Output := Saved.S['output'];
    var Bar := Pos('|', Output);
    if Bar = 0 then
      Exit;
    var SavedExe := Copy(Output, 1, Bar - 1);
    if (FileStamp(SavedExe) <> Output) or (Saved.S['debugFile'] <> DebugFileStamp(SavedExe)) then
      Exit;

    OutputExe := SavedExe;
    Diags := nil;
    var Saveds := Saved.A['diagnostics'];
    for var Index := 0 to Saveds.Count - 1 do
    begin
      var Item := Saveds.O[Index];
      var Diagnostic := Default(TDiag);
      Diagnostic.FileName := Item.S['file'];
      Diagnostic.Line := Item.I['line'];
      Diagnostic.Col := Item.I['column'];
      Diagnostic.Severity := Item.S['severity'];
      Diagnostic.Code := Item.S['code'];
      Diagnostic.Message := Item.S['message'];
      if Item.S['candidates'] <> '' then
        Diagnostic.Candidates := Item.S['candidates'].Split([',']);
      Diagnostic.FixAddUses := Item.S['addUses'];
      Diagnostic.FixRemoveUses := Item.S['removeUses'];
      Diagnostic.FixClass := Item.S['class'];
      Diagnostic.FixField := Item.S['field'];
      Diagnostic.FixType := Item.S['type'];
      Diagnostic.FixUnit := Item.S['unit'];
      Diagnostic.FixFile := Item.S['fixFile'];
      Diags := Diags + [Diagnostic];
    end;
    Result := True;
  finally
    Saved.Free;
    Lines.Free;
  end;
end;

{$ENDREGION}

{$REGION 'packages of the project''s own'}

{ a package of the platform or added to it, in its library }
function IsLibraryPackage(const AName: string): Boolean;
begin
  Result := FileExists(LibDir + AName + '.fcp');
end;

{ a unit of the library: its packages' }
function IsLibraryUnit(const AUnitName: string): Boolean;
begin
  Result := FileExists(LibDir + AUnitName + '.ppu') or FileExists(LibDir + 'rtl\' + AUnitName + '.ppu');
end;

{ the library's package a unit is in ('' none): by their sources, where they are there (a unit of types alone is not
  seen in a .fpl), else by what the .fpl export. Asked for a message only: it reads them all }
function LibraryPackageOf(const AUnitName: string): string;
begin
  Result := '';
  var Names: TArray<string> := nil;
  for var Package in TargetPackages do
    Names := Names + [Package];
  Names := Names + AddedNames;
  for var Package in Names do
    if FileExists(PlatformDpk(Package)) and NameIn(AUnitName, PackageUnits(PlatformDpk(Package))) then
      Exit(Package);
  for var Package in Names do
  begin
    var Units := autofree PackageUnitNames(RedistDir + FplName(Package));
    if Units.IndexOf(UpperCase(AUnitName)) >= 0 then
      Exit(Package);
  end;
end;

{ the project's own package a unit is in; -1 none }
function OwnPackageOf(const AUnitName: string): Integer;
begin
  for var I := 0 to High(OwnPackages) do
    if NameIn(AUnitName, PackageUnits(OwnPackages[I].Source)) then
      Exit(I);
  Result := -1;
end;

{ the file of a unit in the first of AFolders that has it; '' none }
function UnitFileIn(const AUnitName: string; const AFolders: array of string): string;
begin
  for var Folder in AFolders do
  begin
    Result := ExpandFileName(IncludeTrailingPathDelimiter(Folder) + AUnitName + '.pas');
    if FileExists(Result) then
      Exit;
  end;
  Result := '';
end;

{ built for Linux, the compiler did not find a unit: one the platform has for Windows (LUMI0102)? }
procedure ExplainWindowsUnit(var ADiagnostic: TDiag);
const
  NotFound = '(10022) Can''t find unit ';
begin
  if not ADiagnostic.Message.StartsWith(NotFound) then
    Exit;
  var UnitName := ADiagnostic.Message.Substring(Length(NotFound)).Split([' '])[0];
  { as Windows' library and its sources (an unbuilt one) name it, with the scopes a bare name is looked for under }
  var Folders := [PlatformDir + 'lib\win64\', PlatformDir + 'lib\win64\rtl\'];
  for var Scope in TStringArray(['', 'Vcl.', 'Winapi.', 'System.Win.', 'System.', 'Data.']) + UnitScopes do
  begin
    var FullName := (if (Scope = '') or Scope.EndsWith('.') then Scope else Scope + '.') + UnitName;
    var IsThere := False;
    for var Folder in Folders do
      IsThere := IsThere or FileExists(Folder + FullName + '.ppu');
    if not IsThere then
      Continue;
    ADiagnostic.Code := 'LUMI0102';
    ADiagnostic.Message := ADiagnostic.Message + Format(' - the platform has %s for Windows only: %s', [FullName,
      if FullName.StartsWith('Vcl.', True) then 'an application with a screen is not built for Linux'
      else 'leave it out for Linux with {$IFDEF MSWINDOWS}']);
    Exit;
  end;
end;

{ the compiler did not find a unit that is in one of the project's packages: which one, and what to write (LUMI0087) }
procedure ExplainMissingUnit(var ADiagnostic: TDiag);
begin
  var Text := ADiagnostic.Message;
  var Start := Pos('(10022) Can''t find unit ', Text);
  if Start <> 1 then
    Exit;
  Delete(Text, 1, Length('(10022) Can''t find unit '));
  var UnitName := Copy(Text, 1, Pos(' ', Text + ' ') - 1);
  var Index := OwnPackageOf(UnitName);
  if Index < 0 then
    Exit;
  var Owner := OwnPackages[Index].Name;
  var Main := JStr(Project, 'main');
  ADiagnostic.Code := 'LUMI0087';
  ADiagnostic.Message := if IsPackageFileName(Main) then
    Format('the unit %s is in the package %s: add %s to the requires of %s', [UnitName, Owner, Owner, ExtractFileName(Main)])
  else
    Format('the unit %s is in the package %s, which the program only loads ("%s"): name it in "%s" to use its units',
      [UnitName, Owner, LoadedPackagesKey, LinkedPackagesKey]);
end;

{ the packages can be built: nothing the platform has too, everything they require there, no unit in two of them, a
  program on the platform's packages }
function CheckOwnPackages: Boolean;
begin
  Result := True;
  var Main := ProjectDir + JStr(Project, 'main');
  if not IsPackageFileName(Main) and not ProjectRuntimePackages then
  begin
    AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0088', 'a program with packages of its own runs on the ' +
      'platform''s packages too: "runtimePackages": true' + (if BuiltConfig <> '' then ' (configuration ' + BuiltConfig + ')' else ''));
    Result := False;
  end;

  for var I := 0 to High(OwnPackages) do
  begin
    var Package := OwnPackages[I];
    if IsLibraryPackage(Package.Name) then
    begin
      AddDiag(Package.Source, 0, 0, 'error', 'LUMI0088', Format('the platform has a package %s: this one takes another name',
        [Package.Name]));
      Exit(False);
    end;
    for var Required in Package.Required do
      if (PackageIndex(OwnPackages, Required) < 0) and not IsLibraryPackage(Required) then
      begin
        AddDiag(Package.Source, 0, 0, 'error', 'LUMI0088', Format('%s requires %s, which is no package of the platform ' +
          'and not in "%s" or "%s" of the project', [Package.Name, Required, LinkedPackagesKey, LoadedPackagesKey]));
        Result := False;
      end;

    for var UnitName in PackageUnits(Package.Source) do
    begin
      var Other := '';
      for var K := 0 to I - 1 do
        if (Other = '') and NameIn(UnitName, PackageUnits(OwnPackages[K].Source)) then
          Other := OwnPackages[K].Name;
      if (Other = '') and IsLibraryUnit(UnitName) then
        Other := LibraryPackageOf(UnitName);
      if Other <> '' then
      begin
        AddDiag(Package.Source, 0, 0, 'error', 'LUMI0021', Format('the unit %s is in %s and in %s: leave it in one and ' +
          'require that one', [UnitName, Other, Package.Name]));
        Result := False;
        Continue;
      end;
      { the compiler takes the package's unit: another file of that name in the project's folders would be passed over }
      if IsPackageFileName(Main) then
        Continue;
      var OwnFile := SourceFileOf(UnitName + '.pas');
      if (OwnFile <> '') and not SameText(OwnFile, UnitFileIn(UnitName, Package.Folders)) then
      begin
        AddDiag(OwnFile, 0, 0, 'error', 'LUMI0021', Format('the unit %s is in the program and, from another file, in the package %s',
          [UnitName, Package.Name]));
        Result := False;
      end;
    end;
  end;
end;

{ after a package is made: the units the compiler put into it without its source naming them. One of another package
  would be there twice, with two sets of classes and globals. One message for each package that is missing (with one of
  its units come the ones that one uses), one for each unit no package contains }
function CheckImplicitUnits(const AMain: string): Boolean;
begin
  Result := True;
  var Contained := PackageUnits(AMain);
  var PackageFile := ExtractFileName(AMain);
  var UsedByUnit: TArray<TStringArray> := nil;
  var Owners: TArray<string> := nil;
  { the units the package's own use; what those brought only when there is none to name (it goes with them) }
  for var IsDirect in [True, False] do
  begin
    if not Result then
      Break;
    for var UnitName in ImplicitUnits do
    begin
      { made by the build, or the compiler's own }
      if SameText(UnitName, FormsUnitName) or SameText(UnitName, ResourcesUnitName) or
        FileExists(LibDir + 'base\' + UnitName + '.ppu') then
        Continue;
      if UsedByUnit = nil then
        for var Name in Contained do
          UsedByUnit := UsedByUnit + [PpuUsedUnits(DcuDir + Name + '.ppu')];
      { a unit of the package that uses it: where to look }
      var User := '';
      for var I := 0 to High(Contained) do
        if (User = '') and NameIn(UnitName, UsedByUnit[I]) then
          User := Contained[I];
      if (User <> '') <> IsDirect then
        Continue;

      var Owner := '';
      var Index := OwnPackageOf(UnitName);
      if Index >= 0 then
        Owner := OwnPackages[Index].Name
      else if IsLibraryUnit(UnitName) then
        Owner := LibraryPackageOf(UnitName);
      Result := False;
      if (Owner <> '') and NameIn(Owner, Owners) then
        Continue;
      Owners := Owners + [Owner];
      var UsedBy := if User <> '' then User + ' uses ' else 'it uses ';
      AddDiag(if User <> '' then SourceFileOf(User + '.pas') else AMain, 0, 0, 'error', 'LUMI0087',
        if Owner <> '' then
          Format('%s%s, which is in the package %s: add %s to the requires of %s', [UsedBy, UnitName, Owner, Owner, PackageFile])
        else
          Format('%s%s, which no package contains: add it to the contains of %s', [UsedBy, UnitName, PackageFile]));
    end;
  end;
end;

{ after a program is made: a unit of a package it only loads, compiled into the program from a folder of its "paths" }
function CheckLoadedUnits(const AMain: string): Boolean;
begin
  Result := True;
  for var Package in OwnPackages do
    if not Package.Linked then
      for var UnitName in PackageUnits(Package.Source) do
        if FileExists(DcuDir + UnitName + '.ppu') then
        begin
          AddDiag(AMain, 0, 0, 'error', 'LUMI0021', Format('the unit %s is in the program and in the package %s it loads: ' +
            'the process would have two. Name the package in "%s", or do not use the unit in the program',
            [UnitName, Package.Name, LinkedPackagesKey]));
          Result := False;
        end;
end;

{ a diagnostic of a package's build as this one's }
function DiagnosticOf(AItem: TJsonObject): TDiag;
begin
  Result := Default(TDiag);
  Result.FileName := JStr(AItem, 'file');
  Result.Line := JInt(AItem, 'line');
  Result.Col := JInt(AItem, 'column');
  Result.Severity := JStr(AItem, 'severity');
  Result.Code := JStr(AItem, 'code');
  Result.Message := JStr(AItem, 'message');
  Result.Candidates := TArray<string>(JStrings(AItem, 'candidates'));
  if AItem.Types['fix'] <> jdtObject then
    Exit;
  var Fix := AItem.O['fix'];
  Result.FixAddUses := JStr(Fix, 'addUses');
  Result.FixRemoveUses := JStr(Fix, 'removeUses');
  Result.FixField := JStr(Fix, 'addField');
  Result.FixType := JStr(Fix, 'type');
  Result.FixUnit := JStr(Fix, 'unit');
  Result.FixClass := JStr(Fix, 'class');
  Result.FixOldKey := JStr(Fix, 'key');
  Result.FixRenameKey := JStr(Fix, 'renameKey');
end;

{ one package, by a lumi of its own: its options, events, forms and resources are those of its project file }
function BuildOwnPackage(const APackage: TProjectPackage; ARebuild: Boolean): Boolean;
begin
  if ProgressMode then
  begin
    WriteLn('progress: Compiling ' + ExtractFileName(APackage.Source));
    Flush(Output);
  end;
  var Arguments: TArray<string> := [if ARebuild then 'rebuild' else 'build', ExcludeTrailingPathDelimiter(APackage.Folder),
    '--json', '--packages=' + PackagesFile];
  if BuiltConfig <> '' then
    Arguments := Arguments + ['--config=' + BuiltConfig];
  Arguments := Arguments + ['--target=' + TargetNames[Target]];
  if DebugBuild then
    Arguments := Arguments + ['--debug'];
  if FixMode then
    Arguments := Arguments + ['--fix'];
  var Answer: string;
  RunTool(ParamStr(0), Arguments, ProjectDir, Answer);
  var Lines := Trim(Answer).Split([#10]);
  var Built := autofree ParseJsonObject(if Length(Lines) > 0 then Trim(Lines[High(Lines)]) else '');
  if Built = nil then
  begin
    AddDiag(APackage.Source, 0, 0, 'error', 'LUMI0002', 'the package was not built: ' + Trim(Answer));
    Exit(False);
  end;

  Result := JBool(Built, 'ok');
  if Built.Types['diagnostics'] = jdtArray then
    for var I := 0 to Built.A['diagnostics'].Count - 1 do
      Diags := Diags + [DiagnosticOf(Built.A['diagnostics'].O[I])];
  for var Line in JStrings(Built, 'applied') do
    Applied.Add(Line);
  EventOutput := EventOutput + JStrings(Built, 'buildEvents');
  var IsUpToDate := JBool(Built, 'upToDate');
  PackageResults.Add(JsonObjectOf(['name', APackage.Name, 'output', JStr(Built, 'output'), 'linked', APackage.Linked,
    'upToDate', IsUpToDate]));
  Say('  package ' + APackage.Name + (if IsUpToDate then ': up to date' else if Result then ': built' else ': FAILED'));
end;

{ the project's packages, before the project: read, checked and built, the ones no longer named taken away. False:
  told why }
function BuildOwnPackages(ARebuild: Boolean): Boolean;
begin
  var ListFile := DcuDir + 'packages\packages.json';
  if not HasProjectPackages(Project) and not FileExists(ListFile) then
    Exit(True);
  if not LibReady then
    Exit(False);
  var Problems: TArray<TPackageProblem>;
  OwnPackages := ReadProjectPackages(ProjectDir, Project, PlatformDir, Problems);
  for var Problem in Problems do
    AddDiag(Problem.FileName, 0, 0, 'error', 'LUMI0088', Problem.Text);
  if (Length(Problems) > 0) or not CheckOwnPackages then
    Exit(False);

  PackagesFile := ListFile;
  var OldOutput: string;
  for var Package in LoadProjectPackages(PackagesFile, OldOutput) do
  begin
    var IsNamed := PackageIndex(OwnPackages, Package.Name) >= 0;
    if IsNamed and SameText(OldOutput, OutDir) then
      Continue;
    DeleteFile(OldOutput + FplName(Package.Name));
    if not IsNamed then
      ClearDir(PackageUnitsDir(Package.Name));
  end;
  if Length(OwnPackages) = 0 then
  begin
    DeleteFile(PackagesFile);
    DeleteFile(ChangeFileExt(PackagesFile, '.cfg'));
    PackagesFile := '';
    Exit(True);
  end;

  SaveProjectPackages(PackagesFile, OutDir, OwnPackages);
  var Config := autofree TStringList.Create;
  for var Package in OwnPackages do
    Config.Add('-Fp$THISCFGDIR\' + Package.Name + '\');
  Config.WriteBOM := False;
  Config.SaveToFile(ChangeFileExt(PackagesFile, '.cfg'), TEncoding.UTF8);
  ForceDirectories(OutDir);
  { a package is loaded to check its forms, a program run: theirs are beside them }
  SetEnvironmentVariable('PATH', PChar(ExcludeTrailingPathDelimiter(OutDir) + ';' + GetEnvironmentVariable('PATH')));

  PackageResults := TJsonArray.Create;
  Result := True;
  for var Package in OwnPackages do
    if Result then
      Result := BuildOwnPackage(Package, ARebuild);
  Phase('packages');
  if Result then
  begin
    { a build's rounds start with none: put before its own at the end }
    PackageDiags := Diags;
    Diags := nil;
  end;
end;

{ a package that did not build: does it require one that neither the platform has nor its project file names? }
procedure ExplainMissingPackages;
begin
  var Main := ProjectDir + JStr(Project, 'main');
  if IsPackageFileName(Main) and FileExists(Main) then
    for var Required in PackageRequires(Main) do
      if not IsLibraryPackage(Required) and (PackageIndex(OwnPackages, Required) < 0) then
        AddDiag(Main, 0, 0, 'error', 'LUMI0088', Format('%s requires %s, which is no package of the platform: name the ' +
          'folder of its project in "%s"', [ChangeFileExt(ExtractFileName(Main), ''), Required, LinkedPackagesKey]));
end;

{ --packages: this project is one of an application's packages. Its .fpl goes beside the program, its units into the
  application's folder of units }
procedure UseApplicationPackages;
begin
  var Output: string;
  OwnPackages := LoadProjectPackages(PackagesFile, Output);
  if PackageIndex(OwnPackages, ChangeFileExt(ExtractFileName(JStr(Project, 'main')), '')) < 0 then
    raise Exception.Create('not a package of ' + PackagesFile);
  if not LibReady then
    raise Exception.Create('the platform library is not built');
  DcuDir := PackageUnitsDir(ChangeFileExt(ExtractFileName(JStr(Project, 'main')), ''));
  BuildDir := DcuDir;
  ConfigDir := DcuDir;
  OutDir := Output;
end;

{ the files of the packages, for a distribution }
function OwnPackageFiles: TArray<string>;
begin
  Result := nil;
  for var Package in OwnPackages do
    Result := Result + [FplName(Package.Name)];
end;

{$ENDREGION}

{ the extension a program or a library gives its file ($E ocx in braces, before its first begin); '' none }
function ExtensionDirective(const ALines: TArray<string>): string;
const
  Directive = '{$e ';
begin
  Result := '';
  for var Line in ALines do
  begin
    var Text := Trim(Line);
    if SameText(Text, 'begin') then
      Exit;
    if not LowerCase(Text).StartsWith(Directive) then
      Continue;
    var Name := Trim(Copy(Text, Length(Directive) + 1, Pos('}', Text + '}') - Length(Directive) - 1));
    if Name.StartsWith('.') then
      Delete(Name, 1, 1);
    for var Character in Name do
      if not CharInSet(Character, ['a'..'z', 'A'..'Z', '0'..'9', '_']) then
        Exit;
    if Name <> '' then
      Exit('.' + Name);
  end;
end;

{ What a build before configurations had folders of their own left in out\ itself: its units and its program. Only where
  the units carry a build's stamp, and nothing else there: the folder may hold the user's files. A program still running
  stays, with the units, for the next build }
procedure RemoveOldLayout;
begin
  for var Folder in [BuildDir, BuildDir + TargetNames[btLinux64] + '\'] do
  begin
    var IsOld := False;
    for var Units in ['dcu', 'dcu-debug'] do
      IsOld := IsOld or FileExists(Folder + Units + '\build.stamp');
    if not IsOld or SameText(Folder + 'dcu\', DcuDir) then
      Continue;
    var IsFree := True;
    { the project's own "outputDir" may be this folder }
    if not SameText(ExpandFileName(Folder), ExpandFileName(OutDir)) then
    begin
      var Name := ChangeFileExt(ExtractFileName(JStr(Project, 'main')), '');
      for var FileName in [Name + '.exe', Name + '.dll', FplName(Name), Name + '.dbg', Name + '.map', Name, 'lib' + Name + '.so'] do
        if (Name <> '') and FileExists(Folder + FileName) then
          IsFree := DeleteFile(Folder + FileName) and IsFree;
    end;
    for var FileName in ['formcheck.json', 'formschema.json'] do
      DeleteFile(Folder + FileName);
    if IsFree then
      for var Units in ['dcu', 'dcu-debug'] do
        if DirectoryExists(Folder + Units) then
        try
          TDirectory.Delete(Folder + Units, True);
        except
          on E: Exception do
            Say('  ' + Folder + Units + ': ' + E.Message);
        end;
  end;
end;

var
  { the file that says this process builds into BuildDir; 0 when it does not }
  BuildMark: THandle = 0;

{ Waits until no other lumi builds into BuildDir, and keeps others out until LeaveBuild or the end of this process: two at
  once would take each other's half-written files. Nothing when this process is in already. Where the folder cannot hold
  the mark the build goes on, and says what is wrong. Raises when the other does not end }
procedure EnterBuild;
const
  LongestWait = 30 * 60 * 1000;
begin
  if BuildMark <> 0 then
    Exit;
  ForceDirectories(BuildDir);
  var Started: UInt64 := 0;
  repeat
    { not inherited by what is started, and gone with this process however it ends }
    var Mark := CreateFileW(PWideChar(UnicodeString(BuildDir + 'build.lock')), GENERIC_WRITE, 0, nil, CREATE_ALWAYS,
      FILE_ATTRIBUTE_TEMPORARY or FILE_FLAG_DELETE_ON_CLOSE, 0);
    if Mark <> INVALID_HANDLE_VALUE then
    begin
      BuildMark := Mark;
      Exit;
    end;
    var Reason := GetLastError;
    { a mark that is just going is refused as "access denied" }
    if (Reason <> ERROR_SHARING_VIOLATION) and ((Reason <> ERROR_ACCESS_DENIED) or ((Started <> 0) and
      (GetTickCount64 - Started > 5000))) then
      Exit;
    if Started = 0 then
    begin
      Started := GetTickCount64;
      if Reason = ERROR_SHARING_VIOLATION then
        Say('  another build of this project runs: waiting for it');
    end
    else if GetTickCount64 - Started > LongestWait then
      raise Exception.Create('another build of this project runs and does not end: ' + BuildDir);
    Sleep(50);
  until False;
end;

procedure LeaveBuild;
begin
  if BuildMark <> 0 then
    CloseHandle(BuildMark);
  BuildMark := 0;
end;

{ "compressProgram" can be done: a level there is, and lumiUPX.exe. False: told why }
function CanCompress: Boolean;
begin
  Result := False;
  if UpxOptions(ProjectCompression) = nil then
    AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0013', 'compressProgram is none of fast, normal, best: ' + ProjectCompression)
  else if not FileExists(RuntimeDir + UpxFileName) then
    AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0023', 'compressProgram needs ' + RuntimeDir + UpxFileName +
      ', which is not there (third_party\src\upx\build.ps1 builds it)')
  else
    Result := True;
end;

{ the program this build made, packed; one UPX does not pack stays as it is, with a warning }
procedure CompressBuilt;
begin
  var Before, After: Int64;
  var Problem: string;
  if PackProgram(OutputExe, RuntimeDir, ProjectCompression, DcuDir, DebugLinkOf(OutputExe), Before, After, Problem) then
    Say(Format('  compress %s: %.1n -> %.1n MB', [ExtractFileName(OutputExe), Before / 1048576, After / 1048576]))
  else
    AddDiag(OutputExe, 0, 0, 'warning', 'LUMI0023', 'not compressed: ' + Problem);
end;

function Build: Boolean;
var
  Main, P: string;
begin
  EnterBuild;
  Main := ProjectDir + JStr(Project, 'main');
  OutputExe := OutDir + ChangeFileExt(ExtractFileName(Main), if Target = btLinux64 then '' else '.exe');
  { a library (an IDE plugin, say) makes a .dll; a package (a .fpk: components for the IDE) a .fpl }
  var IsPackage := False;
  var IsLibrary := False;
  { it exports DllInstall: its forms are checked by itself (Vcl.AxCtrls) }
  var IsActiveX := False;
  { a $E directive: the file is made under the compiler's name and gets the extension the source asks for }
  var OwnExtension := '';
  var MainText := TStringList.Create;
  try
    MainText.LoadFromFile(Main, TEncoding.UTF8);
    for var MainLine in MainText do
      if LowerCase(Trim(MainLine)).StartsWith('library ') then
      begin
        OutputExe := OutDir + (if Target = btLinux64 then 'lib' + ChangeFileExt(ExtractFileName(Main), '.so')
          else ChangeFileExt(ExtractFileName(Main), '.dll'));
        IsLibrary := True;
        Break;
      end
      else if LowerCase(Trim(MainLine)).StartsWith('package ') then
      begin
        IsPackage := True;
        Break;
      end
      else if LowerCase(Trim(MainLine)).StartsWith('program ') then
        Break;
    if not IsPackage and (Target = btWin64) then
      OwnExtension := ExtensionDirective(MainText.ToStringArray);
    IsActiveX := IsLibrary and (Pos('dllinstall', LowerCase(MainText.Text)) > 0);
  finally
    MainText.Free;
  end;
  if (Target = btLinux64) and (ProjectAppType = 'gui') then
  begin
    AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0102', 'an application with a screen ("appType": "gui") is not ' +
      'built for Linux: the visual library is for Windows');
    Exit(False);
  end;
  { a library has the platform's units in itself, whatever "runtimePackages" says: on the packages it would set up the
    run-time library of a program that is on them a second time, and end it }
  if IsLibrary and (Length(OwnPackages) = 0) then
    ProjectRuntimePackages := False;
  if IsLibrary then
    ProjectCompression := '';
  if (ProjectCompression <> '') and not CanCompress then
    Exit(False);
  if (ProjectCompression <> '') and not ProjectStripSymbols then
    ProjectDebugFile := True;
  Phase('read main source');
  CheckModes(SourcePaths);
  Phase('check modes');
  if ErrorCount > 0 then
    Exit(False);
  if not LibReady then
    Exit(False);
  Phase('library ready');
  { its file: name.fpl (with package.inc's LIBSUFFIX if it has one) }
  if IsPackage then
    OutputExe := OutDir + FplName(ChangeFileExt(ExtractFileName(Main), ''));
  var CompiledFile := OutputExe;
  if OwnExtension <> '' then
    OutputExe := ChangeFileExt(OutputExe, OwnExtension);
  { the pre-build events (not for a syntax check) }
  if not SyntaxOnly and not RunBuildEvents('preBuild', Main) then
    Exit(False);
  PrepareDcu(SourcePaths);
  { the folder of the main source: the compiler looks there too }
  DropGoneUnits(SourcePaths + [ExtractFilePath(ExpandFileName(Main))]);
  { units of the packages of its own from an earlier build, when they were the project's: the packages' are used }
  for var Package in OwnPackages do
    if not SameText(Package.Source, ExpandFileName(Main)) then
      for var UnitName in PackageUnits(Package.Source) do
        DeleteUnit(DcuDir, UnitName);
  { against the units of its packages, before the project's folders }
  var UnitPaths: TStringArray := nil;
  var PackageForms: TStringArray := nil;
  for var Package in UsedPackages do
  begin
    UnitPaths := UnitPaths + [PackageUnitsDir(Package.Name)];
    var FormsOfPackage := GeneratedUnitName('LumiForms_', Package.Source);
    if not IsPackage and FileExists(PackageUnitsDir(Package.Name) + FormsOfPackage + '.ppu') then
      PackageForms := PackageForms + [FormsOfPackage];
  end;
  UnitPaths := UnitPaths + SourcePaths;
  Phase('prepare units');
  { a syntax check links nothing: no resources }
  if not SyntaxOnly and not PrepareResources(ProjectPaths, not IsPackage and not IsLibrary) then
    Exit(False);
  Phase('resources');
  { the forms' classes registered by name: a unit of the build's own (a package's: of its contained units) }
  FormsUnitName := '';
  { no forms on Linux: a unit of one stops at the Vcl unit it uses (ExplainWindowsUnit) }
  var HasForms := not SyntaxOnly and (Target = btWin64);
  if HasForms and not FormsHaveTheirClasses then
    Exit(False);
  { a test program of scripts is linked with what runs them: nothing to remember in its uses }
  if HasForms and not IsPackage and not IsLibrary and (Length(JStrings(Project, TestScriptsKey)) > 0) and IsTestProgramFile(Main) then
    PackageForms := PackageForms + ['Testing.Scripts'];
  if HasForms then
    PrepareFormsUnit(Main, if IsPackage then PackageUnits(Main) else nil, PackageForms);
  var FormsArgs: TArray<string> := nil;
  { a package's resources: a contained unit too }
  if IsPackage and not SyntaxOnly and (ResourcesUnitName <> '') then
  begin
    if not Compile(DcuDir + ResourcesUnitName + '.pas', ['-Fu' + LibDir], DcuDir, DcuDir, [], False) then
      Exit(False);
    FormsArgs := ['-Fu' + DcuDir, '-Fa' + ResourcesUnitName];
  end;
  if FormsUnitName <> '' then
  begin
    { one -Fa: a second one would replace the first }
    if Length(FormsArgs) > 0 then
      FormsArgs[High(FormsArgs)] := FormsArgs[High(FormsArgs)] + ',' + FormsUnitName
    else
      FormsArgs := ['-Fu' + DcuDir, '-Fa' + FormsUnitName];
    { compiled first: the compiler loads a -Fa unit as it does a package's contained ones, from its compiled unit
      only (Internal error 2026032615 otherwise - docs\compiler-backlog.md); against the library's units, not linked
      to its packages (a unit compiled alone with -FP stops the compiler: Internal error 2013053103); a program's with
      the project's options (its units are compiled here first: debug information, defines) }
    Say('  compile the forms'' registration');
    var FormsCompiled := if IsPackage then
      Compile(DcuDir + FormsUnitName + '.pas', ['-Fu' + LibDir], DcuDir, DcuDir, UnitPaths, False)
    else
      Compile(DcuDir + FormsUnitName + '.pas', ['-Fu' + DcuDir], DcuDir, DcuDir, UnitPaths, True, '', False);
    if not FormsCompiled then
      Exit(False);
  end;
  { a package: its units first, in one run (the compiler stops on a package whose units it has not compiled -
    internal error 2026032615; build-studio does the same) }
  if IsPackage and not SyntaxOnly then
  begin
    var Contained := PackageUnits(Main);
    if Length(Contained) > 0 then
    begin
      var Driver := DcuDir + 'lumi_package_units.pas';
      with TStringList.Create do
      try
        Text := 'unit lumi_package_units;' + LineEnding + LineEnding + 'interface' + LineEnding + LineEnding + 'uses' + LineEnding +
          '  ' + string.Join(', ', Contained) + ';' + LineEnding + LineEnding + 'implementation' + LineEnding + LineEnding + 'end.';
        SaveToFile(Driver, TEncoding.UTF8);
      finally
        Free;
      end;
      Say('  compile the package''s units');
      { as a package's units: against the library's units, not linked to its packages (requires does that) }
      if not Compile(Driver, ['-Fu' + LibDir], DcuDir, DcuDir, UnitPaths, False) then
        Exit(False);
    end;
  end;
  if StopRunning and not SyntaxOnly then
    for var Id in RunningFrom(OutputExe) do
      if TProcess.Kill(Id) then
      begin
        Say('  stopped ' + ExtractFileName(OutputExe) + ' (process ' + IntToStr(Id) + ')');
        WaitForProcess(Id);
      end;
  Say('  compile ' + ExtractFileName(Main));
  var Compiled: Boolean;
  StreamCompiler := ProgressMode;
  try
    if SyntaxOnly then
      Compiled := Compile(Main, ['-Cn'], OutDir, DcuDir, UnitPaths, not IsPackage)
    else if IsPackage then
    begin
      { made beside its units, then moved out: with -FE elsewhere the compiler does not find the units' objects
        (docs\compiler-backlog.md) }
      ImplicitUnits := nil;
      var PackageArgs: TArray<string> := ['-Fu' + LibDir] + FormsArgs;
      { notes: the units it takes in that its source does not name (ImplicitUnits) }
      if PackagesFile <> '' then
        PackageArgs := PackageArgs + ['-vn'];
      if IsPartOfApplication and (Target = btWin64) then
        PackageArgs := PackageArgs + ['-WB' + OwnImageBase];
      Compiled := Compile(Main, PackageArgs, DcuDir, DcuDir, UnitPaths, False);
      if Compiled and (PackagesFile <> '') then
        Compiled := CheckImplicitUnits(Main);
      if Compiled then
      begin
        ForceDirectories(OutDir);
        DeleteFile(OutputExe);
        Compiled := RenameFile(DcuDir + ExtractFileName(OutputExe), OutputExe);
        if not Compiled then
          AddDiag(Main, 0, 0, 'error', 'LUMI0002', if FileExists(OutputExe) then OutputExe +
            ' is not replaced: a running program has it open' else 'no ' + DcuDir + ExtractFileName(OutputExe));
      end;
      if Compiled then
        SlimBuilt(OutputExe);
      { its binary interface and the one of each package it was built against (bin's): the IDE loads it only on
        the same ones (LumiAbi) }
      if Compiled then
      begin
        var Abi := Default(TPackageAbi);
        Abi.Own := UnitsAbi(PackageUnits(Main), [DcuDir]);
        for var Required in PackageRequires(Main) do
        begin
          var RequiredAbi: TPackageAbi;
          Abi.Names := Abi.Names + [Required];
          var Folder := if PackageIndex(OwnPackages, Required) >= 0 then OutDir else if Target = btLinux64 then RedistDir else RuntimeDir;
          Abi.Abis := Abi.Abis + [if ReadPackageAbi(Folder + FplName(Required), RequiredAbi) then RequiredAbi.Own else ''];
        end;
        if (Abi.Own <> '') and not WritePackageAbi(OutputExe, Abi) then
          AddDiag(Main, 0, 0, 'warning', 'LUMI0008', 'cannot stamp the package''s interface');
      end;
    end
    else
    begin
      { the resources' unit, when there is one, is in out\dcu }
      { "Illegal compiler directive $E" (2042) is not so here: this build does what it says }
      if OwnExtension <> '' then
        FormsArgs := FormsArgs + ['-vm2042'];
      Compiled := Compile(Main, (if FileExists(DcuDir + 'LumiResources.pas') then ['-Fu' + DcuDir] else []) + FormsArgs, OutDir, DcuDir, SourcePaths, True) and CheckLoadedUnits(Main);
      if Compiled then
        SlimBuilt(CompiledFile);
    end;
    if Compiled and not SyntaxOnly and not SameText(CompiledFile, OutputExe) then
    begin
      DeleteFile(OutputExe);
      Compiled := RenameFile(CompiledFile, OutputExe);
      if not Compiled then
        AddDiag(Main, 0, 0, 'error', 'LUMI0002', if FileExists(OutputExe) then OutputExe +
          ' is not replaced: a running program has it open' else 'no ' + CompiledFile);
    end;
  finally
    StreamCompiler := False;
  end;
  Phase('compile');
  if not Compiled then
  begin
    if not SyntaxOnly and (RunningFrom(OutputExe) <> nil) then
      AddDiag(Main, 0, 0, 'error', 'LUMI0002', OutputExe + ' is not replaced: it is running (lumi build --stop-running ends it first)');
    Exit(False);
  end;
  { a warning the project makes an error (warningsAsErrors): the compiler built, the build fails }
  if ErrorCount > 0 then
    Exit(False);
  if SyntaxOnly then
    Exit(ErrorCount = 0);
  if Target = btLinux64 then
  begin
    CopyLinuxPackages;
    Exit(RunBuildEvents('postBuild', Main) and (ErrorCount = 0));
  end;
  { the program runs on bin's packages (lumi lib puts them there), nothing beside it but the packages of its own }
  if not CheckPackageImports(OutputExe, if PackagesFile <> '' then [OutDir, RuntimeDir] else [RuntimeDir]) then
    Exit(False);
  Phase('package imports');
  CopyFormFiles;
  CopyLanguageFiles;
  Phase('form files');
  { a test program (LumiTests.RunTests) is not an application: an application's units on its path do not make it
    answer --formcheck }
  var IsTestProgram := IsTestProgramFile(Main);
  if not ListTestScripts(Main) then
    Exit(False);
  if ProjectHasForms and not IsTestProgram then
  begin
    { a library does not run, and keeps its classes to itself: only an ActiveX one is asked for its forms }
    if IsLibrary and not IsActiveX then
    begin
      Say('  forms not checked: a library that is no ActiveX control');
      Result := ErrorCount = 0;
    end
    else
    begin
      Say('  check forms');
      Result := FormCheck(IsPackage or IsActiveX);
    end;
    Phase('form check');
  end
  else
    Result := ErrorCount = 0;
  { after everything that reads the program, before the events that may sign or copy it }
  if Result and (ProjectCompression <> '') then
  begin
    CompressBuilt;
    Phase('compress');
  end;
  { the post-build events, after a build that succeeded }
  if Result then
    Result := RunBuildEvents('postBuild', Main);
end;

{ GET /health on the local port answered with 200: a plain HTTP/1.0 request on a socket }
function HealthAnswered(APort: Integer): Boolean;
begin
  Result := False;
  var Connection := socket(AF_INET, SOCK_STREAM, IPPROTO_TCP);
  if Connection = INVALID_SOCKET then
    Exit;
  try
    var Address := Default(SOCKADDR_IN);
    Address.sin_family := AF_INET;
    Address.sin_port := htons(Word(APort));
    Address.sin_addr.S_addr := htonl($7F000001);
    if connect(Connection, PSOCKADDR(@Address), SizeOf(Address)) <> 0 then
      Exit;
    var Request: RawByteString := 'GET /health HTTP/1.0'#13#10'Host: 127.0.0.1'#13#10#13#10;
    if send(Connection, PAnsiChar(Request), Length(Request), 0) <> Length(Request) then
      Exit;

    { the status line: "HTTP/1.1 200 OK" }
    var Answer: array[0..31] of AnsiChar;
    var Count := recv(Connection, @Answer[0], SizeOf(Answer), 0);
    var StatusLine: RawByteString;
    SetString(StatusLine, PAnsiChar(@Answer[0]), if Count > 0 then Count else 0);
    Result := (Pos(' 200', string(StatusLine)) = 9);
  finally
    closesocket(Connection);
  end;
end;

function ServerReady(APort: Integer; ATimeoutMs: Cardinal): Boolean;
begin
  var Sockets: WSADATA;
  if WSAStartup($0202, Sockets) <> 0 then
    Exit(False);
  try
    var Start := GetTickCount64;
    repeat
      if HealthAnswered(APort) then
        Exit(True);
      { not listening yet }
      Sleep(50);
    until GetTickCount64 - Start > ATimeoutMs;
    Result := False;
  finally
    WSACleanup;
  end;
end;

function FreePort: Integer;
begin
  Result := 18000 + Random(2000);
end;

function Test: Boolean;
var
  ServerSrc, ServerExe, Report, Output, P: string;
  Server: THandle;
  Port, I: Integer;
  S: TStringList;
  O: TJsonObject;
begin
  Result := Build;
  { a test may take long, and may build this project itself }
  LeaveBuild;
  if not Result then
    Exit;
  ServerSrc := JStr(Project, 'testServer');
  Server := 0;
  if ServerSrc <> '' then
  begin
    ServerSrc := ExpandFileName(ProjectDir + ServerSrc);
    Say('  compile test server ' + ExtractFileName(ServerSrc));
    { built against the platform library like the application (Net.* is in rtl.fpl) }
    { the application's "uses" (and its resources' unit) are not the server's: it is a program of its own }
    var ApplicationUses := ProjectUses;
    ProjectUses := nil;
    var ServerBuilt := Compile(ServerSrc, [], OutDir + 'server\', OutDir + 'server\dcu\', [ExtractFileDir(ServerSrc)], True);
    ProjectUses := ApplicationUses;
    if not ServerBuilt then
      Exit(False);
    ServerExe := OutDir + 'server\' + ChangeFileExt(ExtractFileName(ServerSrc), '.exe');
  end;
  Randomize;
  Port := FreePort;
  try
    if ServerSrc <> '' then
    begin
      Server := StartProcess(ServerExe, [IntToStr(Port)]);
      { the test server must answer GET /health before the application starts }
      if not ServerReady(Port, 15000) then
      begin
        AddDiag(ServerSrc, 0, 0, 'error', 'LUMI0009', Format('the test server did not answer GET /health on port %d within 15 s', [Port]));
        Exit(False);
      end;
    end;
    Report := OutDir + 'selftest.json';
    DeleteFile(Report);
    Say('  self-test');
    RunTool(OutputExe, ['--selftest', Report, '--url', 'http://127.0.0.1:' + IntToStr(Port),
      '--shot', OutDir + 'screenshot.bmp', '--uia', PlatformDir + 'tools\uia\uia.ps1'], OutDir, Output);
  finally
    StopProcess(Server);
  end;
  if not FileExists(Report) then
  begin
    AddDiag(OutputExe, 0, 0, 'error', 'LUMI0004', 'self-test wrote no report: ' + Trim(Output));
    Exit(False);
  end;
  S := TStringList.Create;
  try
    S.LoadFromFile(Report, TEncoding.UTF8);
    Checks := ParseJsonArray(S.Text);
  finally
    S.Free;
  end;
  if Checks = nil then
  begin
    AddDiag(OutputExe, 0, 0, 'error', 'LUMI0004', 'self-test report is not a JSON array: ' + Report);
    Exit(False);
  end;
  for I := 0 to Checks.Count - 1 do
  begin
    O := Checks.O[I];
    if not JBool(O, 'pass') then
    begin
      Result := False;
      AddDiag(OutputExe, 0, 0, 'error', 'LUMI0005', 'self-test check failed: ' +
        JStr(O, 'check') + ' (' + JStr(O, 'detail') + ')');
    end;
    Say(Format('  %s %s %s', [IfThen(JBool(O, 'pass'), '[OK]  ', '[FAIL]'),
      JStr(O, 'check'), JStr(O, 'detail')]));
  end;
end;


{ a message in the form --format asks: MSBuild's (Visual Studio, Azure), GitHub Actions' workflow command (an
  annotation on the line), Delphi's ([dcc64 Error] File.pas(12): ...) or lumi's own }
function DiagText(const D: TDiag): string;
begin
  var Severity := LowerCase(D.Severity);
  if MessageFormat = 'msbuild' then
    Result := Format('%s(%d,%d): %s %s: %s', [D.FileName, D.Line, D.Col, Severity, D.Code, D.Message])
  else if MessageFormat = 'github' then
  begin
    var Kind := if Severity = 'error' then 'error' else if Severity = 'warning' then 'warning' else 'notice';
    { a workflow command's data: %, CR and LF escaped }
    var Text := D.Message.Replace('%', '%25').Replace(#13, '%0D').Replace(#10, '%0A');
    Result := Format('::%s file=%s,line=%d,col=%d,title=%s::%s', [Kind, D.FileName.Replace('\', '/'), if D.Line > 1 then D.Line else 1,
      if D.Col > 1 then D.Col else 1, D.Code, Text]);
  end
  else if MessageFormat = 'delphi' then
  begin
    var Kind := if Severity = 'error' then 'Error' else if Severity = 'warning' then 'Warning' else 'Hint';
    Result := Format('[lumi %s] %s(%d): %s %s', [Kind, D.FileName, D.Line, D.Code, D.Message]);
  end
  else
    Result := Format('%s(%d,%d) %s %s: %s', [D.FileName, D.Line, D.Col, D.Severity, D.Code, D.Message]);
end;

procedure WriteUtf8(const AFile, AText: string);
begin
  var Lines := TStringList.Create;
  try
    Lines.Text := AText;
    Lines.WriteBOM := False;
    Lines.SaveToFile(AFile, TEncoding.UTF8);
  finally
    Lines.Free;
  end;
end;

function XmlText(const AText: string): string;
begin
  Result := AText.Replace('&', '&amp;').Replace('<', '&lt;').Replace('>', '&gt;').Replace('"', '&quot;');
end;

{ ---- lumi tests: the test project's unit tests (LumiTests), for the command line and build servers ----

  lumi tests [folder] [--changed[=commit]] [--failed] [--watch] [--jobs=n]
    several test projects, side by side: LumiTestSet. lumi ci run and the workflow run them all, always
  lumi tests [test project dir] [--only=names] [--shuffle[=seed]] [--hidden] [--coverage] [--junit=file]
    [--cobertura=file] [--format=...] [--json]
  The test project's program (uses LumiTests) built and run; each failed test a message at its line; --coverage runs
  it under lumidbg cover (the project's folder and its search paths measured). A test that says nothing for
  --timeout seconds (else the project's "testTimeout", else 120; 0: no limit) is stopped and an error. Exit code: 0 passed, 1 the build
  failed, 3 a test failed. }

{ the project's source of a unit; '' it is not the project's }
function UnitFileOf(const AUnitName: string): string;
begin
  Result := '';
  if AUnitName = '' then
    Exit;
  Result := SourceFileOf(AUnitName + '.pas');
end;

{ a line of a source, as a message shows it; '' none }
function SourceLine(const AFile: string; ALine: Integer): string;
begin
  Result := '';
  if (ALine <= 0) or not FileExists(AFile) then
    Exit;
  var Source := autofree TStringList.Create;
  Source.LoadFromFile(AFile, TEncoding.UTF8);
  if ALine <= Source.Count then
    Result := Trim(Source[ALine - 1]);
end;

{ the line of a test method's body; 0 not found }
function MethodLine(const AFile, AClass, AMethod: string): Integer;
begin
  Result := 0;
  if not FileExists(AFile) then
    Exit;
  var Source := autofree TStringList.Create;
  Source.LoadFromFile(AFile, TEncoding.UTF8);
  var Wanted := LowerCase('procedure ' + AClass + '.' + AMethod);
  for var Index := 0 to Source.Count - 1 do
  begin
    var Line := LowerCase(Trim(Source[Index]));
    if Line.StartsWith(Wanted) and ((Length(Line) = Length(Wanted)) or not CharInSet(Line[Length(Wanted) + 1],
      ['a'..'z', '0'..'9', '_'])) then
      Exit(Index + 1);
  end;
end;

{ test units in the project's folder that nothing leads to from its program: their tests never run }
procedure CheckForgottenTestUnits;
begin
  var Main := ProjectDir + JStr(Project, 'main');
  var Text := autofree TStringList.Create;
  Text.LoadFromFile(Main, TEncoding.UTF8);
  var MainText := LowerCase(Text.Text);
  var Doubtful: TArray<string> := nil;
  for var FileName in TDirectory.GetFiles(ExcludeTrailingPathDelimiter(ProjectDir), '*.pas') do
  begin
    Text.LoadFromFile(FileName, TEncoding.UTF8);
    if (Pos('registertest', LowerCase(Text.Text)) > 0) and
      (Pos(LowerCase(ChangeFileExt(ExtractFileName(FileName), '')), MainText) = 0) then
      Doubtful := Doubtful + [FileName];
  end;
  if Doubtful = nil then
    Exit;

  { not in the program's own uses: perhaps in those of a unit it uses }
  var Graph := UnitGraphOfFiles(ProjectSources);
  for var FileName in Doubtful do
  begin
    var Name := ChangeFileExt(ExtractFileName(FileName), '');
    if WhyUnit(Graph, Name, []) = nil then
      AddDiag(FileName, 1, 1, 'warning', 'LUMI0099', Format('the tests of %s do not run: the program %s does not use the unit',
        [Name, ExtractFileName(Main)]));
  end;
end;

const
  { beside the program: the tests that failed when it last ran, for --failed }
  FailedTestsFile = 'failed-tests.json';
  { names longer than this together are not put on a command line }
  LongestOnly = 8000;

type
  { AEverything: why every test must run, '' they need not }
  TFailedTests = record
    Names: TArray<string>;
    Everything: string;
  end;

function FailedLastTime: TFailedTests;
begin
  Result := Default(TFailedTests);
  var Known: TJsonObject := nil;
  if FileExists(OutDir + FailedTestsFile) then
  begin
    var Text := autofree TStringList.Create;
    Text.LoadFromFile(OutDir + FailedTestsFile, TEncoding.UTF8);
    Known := ParseJsonObject(Text.Text);
  end;
  if Known = nil then
  begin
    Result.Everything := 'they have not run here yet';
    Exit;
  end;
  try
    Result.Everything := Known.S['everything'];
    for var I := 0 to Known.A['failed'].Count - 1 do
      Result.Names := Result.Names + [Known.A['failed'].S[I]];
  finally
    Known.Free;
  end;
end;

procedure SaveFailedTests(const AFailed: TFailedTests);
begin
  var Known := autofree JsonObjectOf(['everything', AFailed.Everything]);
  Known.A['failed'] := JsonList(AFailed.Names);
  ForceDirectories(OutDir);
  WriteUtf8(OutDir + FailedTestsFile, Known.ToJSON);
end;

{ the test program, built unless nothing it is made of changed since }
function BuildTests: Boolean;
begin
  if not MaySkipBuild('tests') then
    Exit(Build);
  EnterBuild;
  var Main := ProjectDir + JStr(Project, 'main');
  var Inputs := InputsFingerprint(Main);
  if not BuildsAnew and TakeUpToDate(Inputs) then
  begin
    Say('  up to date');
    CopyLanguageFiles;
    BuildSkipped := True;
    Exit(ListTestScripts(Main));
  end;
  DeleteFile(DcuDir + UpToDateFile);
  Result := Build;
  if Result and (ErrorCount = 0) then
    SaveUpToDate(Inputs);
end;

function UnitTests: Boolean;
var
  Output: string;
begin
  var FailedBefore := FailedLastTime;
  if TestsFailedOnly then
  begin
    var Names := string.Join(',', FailedBefore.Names);
    if FailedBefore.Everything <> '' then
      Say('  every test: ' + FailedBefore.Everything)
    else if Names = '' then
    begin
      Say('  no test failed last time: none run');
      TestsOutput := JsonObjectOf(['run', 0, 'failed', 0, 'errors', 0, 'ignored', 0, 'note', 'no test failed last time: none run']);
      Exit(True);
    end
    else if Length(Names) > LongestOnly then
      Say(Format('  every test: %d failed last time', [Length(FailedBefore.Names)]))
    else
    begin
      Say(Format('  the %d that failed last time', [Length(FailedBefore.Names)]));
      TestsOnly := Names;
    end;
  end;
  { until this run has told: it may not come to its end }
  var FailedNow := Default(TFailedTests);
  FailedNow.Everything := 'the last run did not come to its end';
  SaveFailedTests(FailedNow);
  var RanNames: TArray<string> := nil;

  Result := BuildTests;
  { a test may take long, and may build this project itself }
  LeaveBuild;
  if not Result then
    Exit;
  var Timeout := if TestTimeout >= 0 then TestTimeout else TestTimeoutOf(ProjectDir);
  var Stopped := False;
  var ExitedWith := 0;
  var Covered: TArray<TJsonObject> := nil;
  var ProgramOptions: TArray<string> := nil;
  if TestsOnly <> '' then
    ProgramOptions := ['--only=' + TestsOnly];
  if TestsShuffle <> '' then
    ProgramOptions := ProgramOptions + [TestsShuffle];
  if CoverageMode then
  begin
    var Folders: TArray<string> := [ExcludeTrailingPathDelimiter(ProjectDir)];
    for var Path in JStrings(Project, 'paths') do
    begin
      var Folder := ExcludeTrailingPathDelimiter(ProjectPath(Path));
      if DirectoryExists(Folder) and not (#1 + string.Join(#1, Folders).ToLower + #1).Contains(#1 + Folder.ToLower + #1) then
        Folders := Folders + [Folder];
    end;
    Say('  tests under lumidbg cover');
    RunLimited(RuntimeDir + 'lumidbg.exe', ['cover', string.Join(';', Folders), OutputExe] + ProgramOptions, ProjectDir, Timeout,
      Output, Stopped, TestsHidden);
    var Ran := '';
    for var Line in Output.Split([#10]) do
    begin
      var Event := ParseJsonObject(Trim(Line));
      if Event = nil then
        Continue;
      if Event.S['event'] = 'output' then
      begin
        Ran := Ran + Event.S['text'];
        Event.Free;
      end
      else if Event.S['event'] = 'coverage' then
        Covered := Covered + [Event]
      else
      begin
        if Event.S['event'] = 'exited' then
          ExitedWith := Event.I['code'];
        Event.Free;
      end;
    end;
    Output := Ran;
  end
  else
  begin
    Say('  tests');
    ExitedWith := RunLimited(OutputExe, ProgramOptions, ProjectDir, Timeout, Output, Stopped, TestsHidden);
  end;
  var Lines := TestEvents(Output, ExitedWith, Stopped, Timeout);
  var Unfinished := '';
  { the results: a message each failed test, JUnit's XML by class }
  var Run := 0;
  var Failed := 0;
  var Errors := 0;
  var Skipped := 0;
  var Suites := TStringList.Create;
  var Cases := TStringList.Create;
  try
    for var Line in Lines do
    begin
      var Event := ParseJsonObject(Line);
      if Event = nil then
        Continue;
      try
        if Event.S['event'] = 'done' then
          Unfinished := Event.S['message'];
        if Event.S['event'] = 'leak' then
        begin
          var UnitFile := UnitFileOf(Event.S['unit']);
          AddDiag(UnitFile, MethodLine(UnitFile, Event.S['class'], if Event.S['base'] <> '' then Event.S['base'] else Event.S['method']),
            0, 'warning', 'LUMI0098', Format('%s.%s leaves %d blocks of memory each time it runs ([MayLeak] when it is meant to)',
            [Event.S['class'], Event.S['method'], Event.I['blocks']]));
        end;
        if Event.S['event'] = 'shuffled' then
          Say(Format('  shuffled: --shuffle=%d gives this order again', [Event.L['seed']]));
        if Event.S['event'] <> 'test' then
          Continue;
        Inc(Run);
        var Status := Event.S['status'];
        var Suite := Event.S['unit'] + '.' + Event.S['class'];
        if Suites.IndexOf(Suite) < 0 then
          Suites.Add(Suite);
        var Seconds := Event.I['ms'] / 1000;
        var Item := Format('<testcase classname="%s" name="%s" time="%s">', [XmlText(Suite), XmlText(Event.S['method']),
          FloatToStrF(Seconds, ffFixed, 15, 3, TFormatSettings.Invariant)]);
        var Name := Event.S['class'] + '.' + Event.S['method'];
        RanNames := RanNames + [Name];
        if (Status = 'fail') or (Status = 'error') then
          FailedNow.Names := FailedNow.Names + [Name];
        var UnitFile := UnitFileOf(Event.S['unit']);
        var TestLine := 0;
        { a test a script describes }
        if Event.S['file'] <> '' then
        begin
          UnitFile := Event.S['file'];
          TestLine := Event.I['fileLine'];
        end
        else if UnitFile = '' then
          UnitFile := ProjectDir
        else if (Status <> 'pass') or (Event.Contains('asserts') and (Event.I['asserts'] = 0)) or
          Event.Contains('steps') then
          TestLine := MethodLine(UnitFile, Event.S['class'], if Event.S['base'] <> '' then Event.S['base'] else Event.S['method']);
        if (Status = 'fail') or (Status = 'error') then
        begin
          if Status = 'fail' then
            Inc(Failed)
          else
            Inc(Errors);
          Item := Item + Format('<%s message="%s"/>', [if Status = 'fail' then 'failure' else 'error', XmlText(Event.S['message'])]);
          { each of its failures at its line: the one the program gives, else the test method's own }
          var Tell := procedure(const AMessage, AUnit, AFile, ARaisedIn: string; ALine: Integer; AIsError: Boolean)
            begin
              var FileName := if AFile <> '' then AFile else if AUnit <> '' then UnitFileOf(AUnit) else '';
              var IsKnown := (FileName <> '') and (ALine > 0);
              if not IsKnown then
                FileName := UnitFile;
              var Line := if IsKnown then ALine else TestLine;
              var Text := Format('%s %s: %s', [Name, if AIsError then 'raised' else 'failed', AMessage]);
              if ARaisedIn <> '' then
                Text := Text + ' (raised in ' + ARaisedIn + ')';
              if (Event.S['data'] <> '') then
                Text := Text + ' (the row ' + Event.S['data'] + ')';
              if IsKnown and (SourceLine(FileName, Line) <> '') then
                Text := Text + '  <- ' + SourceLine(FileName, Line);
              AddDiag(FileName, Line, 0, 'error', 'LUMI0012', Text);
            end;
          if Event.Types['failures'] = jdtArray then
            for var I := 0 to Event.A['failures'].Count - 1 do
            begin
              var Failure := Event.A['failures'].O[I];
              Tell((if Failure.S['step'] <> '' then Failure.S['step'] + ': ' else '') + Failure.S['message'], Failure.S['unit'], Failure.S['file'],
                Failure.S['raisedIn'], Failure.I['line'], Failure.B['error']);
            end
          else
            Tell(Event.S['message'], if Event.S['lineUnit'] <> '' then Event.S['lineUnit'] else Event.S['unit'], '', '', Event.I['line'],
              Status = 'error');
        end
        else if Status = 'ignored' then
        begin
          Inc(Skipped);
          Item := Item + '<skipped/>';
        end;
        { it passed, and would whatever the code does }
        if (Status = 'pass') and Event.Contains('asserts') and (Event.I['asserts'] = 0) then
          AddDiag(UnitFile, TestLine, 0, 'warning', 'LUMI0097', Name + ' checked nothing')
        else if Event.Types['steps'] = jdtArray then
          for var I := 0 to Event.A['steps'].Count - 1 do
            if (Event.A['steps'].O[I].S['status'] = 'pass') and (Event.A['steps'].O[I].I['asserts'] = 0) then
              AddDiag(UnitFile, TestLine, 0, 'warning', 'LUMI0097', Format('%s: %s checked nothing', [Name, Event.A['steps'].O[I].S['name']]));
        Cases.Add(Suite + #9 + Item + '</testcase>');
      finally
        Event.Free;
      end;
    end;
    Say(Format('  tests: %d run, %d failed, %d errors, %d ignored', [Run, Failed, Errors, Skipped]));
    if Unfinished <> '' then
      AddDiag(OutputExe, 0, 0, 'error', 'LUMI0012', 'the tests did not run to their end: ' + Unfinished)
    else if Run = 0 then
      AddDiag(OutputExe, 0, 0, 'error', 'LUMI0012', 'no tests ran (is this a test project? its program uses LumiTests)');
    CheckForgottenTestUnits;
    for var FileName in UnlistedTestScripts(ProjectDir) do
      AddDiag(FileName, 1, 1, 'warning', 'LUMI0104', Format('the tests of %s do not run: the project does not list it in "testScripts"',
        [ExtractFileName(FileName)]));
    TestsFailed := (Failed + Errors > 0) or (Run = 0) or (Unfinished <> '');
    TestsOutput := JsonObjectOf(['run', Run, 'failed', Failed, 'errors', Errors, 'ignored', Skipped]);
    if Unfinished <> '' then
      TestsOutput.S['message'] := Unfinished;
    if (Unfinished = '') and (Run > 0) then
    begin
      FailedNow.Everything := '';
      { some of them ran: what is known of the others stays }
      if TestsOnly <> '' then
      begin
        FailedNow.Everything := FailedBefore.Everything;
        var JustRan := autofree TDictionary<string, Boolean>.Create;
        for var Name in RanNames do
          JustRan.AddOrSetValue(Name, True);
        for var Name in FailedBefore.Names do
          if not JustRan.ContainsKey(Name) then
            FailedNow.Names := FailedNow.Names + [Name];
      end;
      SaveFailedTests(FailedNow);
    end;
    if JUnitFile <> '' then
    begin
      var Xml := TStringBuilder.Create;
      try
        Xml.Append('<?xml version="1.0" encoding="UTF-8"?>').Append(#10);
        Xml.AppendFormat('<testsuites tests="%d" failures="%d" errors="%d" skipped="%d">', [Run, Failed, Errors, Skipped]).Append(#10);
        for var Suite in Suites do
        begin
          Xml.AppendFormat('  <testsuite name="%s">', [XmlText(Suite)]).Append(#10);
          for var Entry in Cases do
            if Entry.StartsWith(Suite + #9) then
              Xml.Append('    ').Append(Copy(Entry, Length(Suite) + 2, MaxInt)).Append(#10);
          Xml.Append('  </testsuite>').Append(#10);
        end;
        Xml.Append('</testsuites>').Append(#10);
        ForceDirectories(ExtractFilePath(ExpandFileName(JUnitFile)));
        WriteUtf8(ExpandFileName(JUnitFile), Xml.ToString);
      finally
        Xml.Free;
      end;
    end;
    { Cobertura's XML: each measured file a class, its lines with code and how often they ran (0 or 1) }
    if (CoberturaFile <> '') and CoverageMode then
    begin
      var Valid := 0;
      var Hit := 0;
      var Classes := TStringBuilder.Create;
      var Xml := TStringBuilder.Create;
      try
        for var Event in Covered do
        begin
          var RanLines := ',';
          for var Index := 0 to Event.A['hit'].Count - 1 do
            RanLines := RanLines + IntToStr(Event.A['hit'].I[Index]) + ',';
          var FileValid := Event.A['lines'].Count;
          var FileHit := 0;
          var LineXml := TStringBuilder.Create;
          try
            for var Index := 0 to FileValid - 1 do
            begin
              var Number := Event.A['lines'].I[Index];
              var Hits := if RanLines.Contains(',' + IntToStr(Number) + ',') then 1 else 0;
              Inc(FileHit, Hits);
              LineXml.AppendFormat('          <line number="%d" hits="%d"/>', [Number, Hits]).Append(#10);
            end;
            Inc(Valid, FileValid);
            Inc(Hit, FileHit);
            var Rate := if FileValid > 0 then FileHit / FileValid else 1.0;
            var FileName := ExtractRelativePath(ProjectDir, Event.S['file']).Replace('\', '/');
            Classes.AppendFormat('      <class name="%s" filename="%s" line-rate="%s">', [XmlText(ChangeFileExt(ExtractFileName(FileName), '')),
              XmlText(FileName), FloatToStrF(Rate, ffFixed, 15, 4, TFormatSettings.Invariant)]).Append(#10);
            Classes.Append('        <lines>').Append(#10).Append(LineXml.ToString).Append('        </lines>').Append(#10);
            Classes.Append('      </class>').Append(#10);
          finally
            LineXml.Free;
          end;
        end;
        var Total := if Valid > 0 then Hit / Valid else 1.0;
        var RateText := FloatToStrF(Total, ffFixed, 15, 4, TFormatSettings.Invariant);
        Xml.Append('<?xml version="1.0" encoding="UTF-8"?>').Append(#10);
        Xml.AppendFormat('<coverage line-rate="%s" branch-rate="0" lines-covered="%d" lines-valid="%d" version="lumi" timestamp="%d">',
          [RateText, Hit, Valid, Round((Now - UnixDateDelta) * MSecsPerDay)]).Append(#10);
        Xml.AppendFormat('  <sources><source>%s</source></sources>', [XmlText(ExcludeTrailingPathDelimiter(ProjectDir))]).Append(#10);
        Xml.AppendFormat('  <packages><package name="%s" line-rate="%s"><classes>', [XmlText(ExtractFileName(ExcludeTrailingPathDelimiter(ProjectDir))),
          RateText]).Append(#10);
        Xml.Append(Classes.ToString);
        Xml.Append('  </classes></package></packages>').Append(#10).Append('</coverage>').Append(#10);
        ForceDirectories(ExtractFilePath(ExpandFileName(CoberturaFile)));
        WriteUtf8(ExpandFileName(CoberturaFile), Xml.ToString);
        Say(Format('  coverage: %d of %d lines (%s)', [Hit, Valid, FormatFloat('0.0', Total * 100) + '%']));
      finally
        Classes.Free;
        Xml.Free;
      end;
    end;
  finally
    for var Event in Covered do
      Event.Free;
    Suites.Free;
    Cases.Free;
  end;
end;

{ ---- lumi tests with several projects (LumiTestSet) ---- }

{ the tests of several projects are asked for: a folder with test projects below it, or an option that chooses among
  them. AProjects: they }
function IsTestSet(out AProjects: TArray<TTestProject>): Boolean;
begin
  AProjects := nil;
  var Folder := ExcludeTrailingPathDelimiter(ProjectDir);
  Result := TestsChanged or TestsWatch or (TestsJobs > 0);
  if not DirectoryExists(Folder) then
    Exit(False);
  { one project, as it always was }
  if HasProjectFile(Folder) and not Result then
  begin
    var Text := autofree TStringList.Create;
    var Json := autofree ReadJsonFile(ProjectFileOf(Folder));
    var Main := ProjectDir + JStr(Json, 'main');
    if FileExists(Main) then
      Text.LoadFromFile(Main);
    if Pos('lumitests', LowerCase(Text.Text)) > 0 then
      Exit;
  end;
  AProjects := TestProjectsIn(Folder);
  if (AProjects = nil) and Result then
    raise Exception.Create('no test project (a program that uses LumiTests) in ' + Folder + ' or below');
  Result := AProjects <> nil;
  if not Result then
    Exit;
  if CoverageMode then
    raise Exception.Create('--coverage: one test project at a time');
  if (TestsOnly <> '') and (Length(AProjects) > 1) then
    raise Exception.Create('--only names the tests of one project: name its folder');
end;

{ the results of the projects in one JUnit file; the parts go }
procedure JoinJUnit(const AFile: string);
begin
  var Folder := ExcludeTrailingPathDelimiter(ExtractFilePath(AFile));
  var Totals: TArray<Integer> := [0, 0, 0, 0];
  var Suites := autofree TStringBuilder.Create;
  if DirectoryExists(Folder) then
    for var Part in TDirectory.GetFiles(Folder, ExtractFileName(AFile) + '.*.part') do
    begin
      var Text := autofree TStringList.Create;
      Text.LoadFromFile(Part, TEncoding.UTF8);
      for var Line in Text do
        if Line.StartsWith('<testsuites ') then
        begin
          var Pieces := Line.Split(['"']);
          for var I := 0 to 3 do
            Totals[I] := Totals[I] + StrToInt(Pieces[I * 2 + 1]);
        end
        else if Line.StartsWith('  ') then
          Suites.Append(Line).Append(#10);
      DeleteFile(Part);
    end;
  WriteUtf8(AFile, '<?xml version="1.0" encoding="UTF-8"?>'#10 + Format('<testsuites tests="%d" failures="%d" errors="%d" skipped="%d">',
    [Totals[0], Totals[1], Totals[2], Totals[3]]) + #10 + Suites.ToString + '</testsuites>');
end;

{ AProjects' tests, side by side; False: one of them could not run (its build failed) }
function RunTestSet(const AProjects: TArray<TTestProject>): Boolean;
begin
  var Options: TArray<string> := ['--config=' + ConfigName];
  if TestsHidden then
    Options := Options + ['--hidden'];
  if TestsFailedOnly then
    Options := Options + ['--failed'];
  if TestsShuffle <> '' then
    Options := Options + [TestsShuffle];
  if TestsOnly <> '' then
    Options := Options + ['--only=' + TestsOnly];
  if TestTimeout >= 0 then
    Options := Options + ['--timeout=' + IntToStr(TestTimeout)];
  if DebugBuild then
    Options := Options + ['--debug'];
  if JUnitFile <> '' then
  begin
    ForceDirectories(ExtractFilePath(ExpandFileName(JUnitFile)));
    Options := Options + ['--junit=' + ExpandFileName(JUnitFile) + '.<round>-<number>.part'];
  end;

  var AllRan := True;
  var Counts := TestsOutput;
  RunTestProjects(AProjects, ParamStr(0), Options, if TestsJobs > 0 then TestsJobs else DefaultJobs,
    procedure(const AProject: TTestProject; const ARun: TTestSetRun)
    begin
      var Answer: TJsonObject := nil;
      for var Line in ARun.Answer.Split([#10]) do
        if (Answer = nil) and Line.StartsWith('{"') then
          Answer := ParseJsonObject(Trim(Line));
      var Item := JsonObjectOf(['project', AProject.Name, 'folder', AProject.Folder, 'ok', ARun.ExitCode = 0, 'ms', ARun.Milliseconds]);
      if AProject.Why <> '' then
        Item.S['why'] := AProject.Why;
      Counts.A['projects'].Add(Item);
      var Said := '';
      if Answer = nil then
      begin
        AllRan := False;
        AddDiag(AProject.Folder, 0, 0, 'error', 'LUMI0012', Format('lumi tests ended with exit code %d and no answer: %s', [ARun.ExitCode,
          Trim(ARun.Answer)]));
      end
      else
        try
          for var I := 0 to Answer.A['diagnostics'].Count - 1 do
          begin
            var Told := Answer.A['diagnostics'].O[I];
            var Diagnostic := Default(TDiag);
            Diagnostic.FileName := Told.S['file'];
            Diagnostic.Line := Told.I['line'];
            Diagnostic.Col := Told.I['column'];
            Diagnostic.Severity := Told.S['severity'];
            Diagnostic.Code := Told.S['code'];
            Diagnostic.Message := Told.S['message'];
            Diags := Diags + [Diagnostic];
          end;
          if Answer.Types['tests'] = jdtObject then
          begin
            var Its := Answer.O['tests'];
            for var Name in ['run', 'failed', 'errors', 'ignored'] do
            begin
              Item.I[Name] := Its.I[Name];
              Counts.I[Name] := Counts.I[Name] + Its.I[Name];
            end;
            Said := if Its.S['note'] <> '' then Its.S['note'] else Format('%d run', [Its.I['run']]) +
              (if Its.I['failed'] > 0 then Format(', %d failed', [Its.I['failed']]) else '') +
              (if Its.I['errors'] > 0 then Format(', %d errors', [Its.I['errors']]) else '') +
              (if Its.I['ignored'] > 0 then Format(', %d ignored', [Its.I['ignored']]) else '');
          end
          else
            Said := 'not built';
          { 3: a test failed. Whatever else is not 0 is a build }
          if ARun.ExitCode = 3 then
            TestsFailed := True
          else if ARun.ExitCode <> 0 then
            AllRan := False;
        finally
          Answer.Free;
        end;
      Say(Format('  %-6s %s: %s (%.1f s)', [if ARun.ExitCode = 0 then 'ok' else 'FAILED', AProject.Name, Said, ARun.Milliseconds / 1000]));
      Flush(System.Output);
    end);
  if JUnitFile <> '' then
    JoinJUnit(ExpandFileName(JUnitFile));
  Result := AllRan;
end;

{ which of them, told; and their runs }
function RunChosenTests(const AAll, AChosen: TArray<TTestProject>; const AEverything: string): Boolean;
begin
  FreeAndNil(TestsOutput);
  TestsOutput := JsonObjectOf(['run', 0, 'failed', 0, 'errors', 0, 'ignored', 0, 'found', Length(AAll)]);
  if AEverything <> '' then
  begin
    TestsOutput.S['everything'] := AEverything;
    Say(Format('  all %d test projects: %s', [Length(AAll), AEverything]));
  end
  else if Length(AChosen) < Length(AAll) then
    Say(Format('  %d of %d test projects', [Length(AChosen), Length(AAll)]))
  else
    Say(Format('  %d test projects', [Length(AAll)]));
  if AEverything = '' then
    for var Item in AChosen do
      if Item.Why <> '' then
        Say(Format('    %s: %s', [Item.Name, Item.Why]));
  Flush(Output);
  TestsFailed := False;
  Result := (AChosen = nil) or RunTestSet(AChosen);
end;

{ until a file below AFolder changes, and half a second is quiet }
procedure WaitForChange(const AFolder: string);
const
  Quiet = 500;
begin
  var Notice := FindFirstChangeNotificationW(PWideChar(AFolder), True, FILE_NOTIFY_CHANGE_FILE_NAME or FILE_NOTIFY_CHANGE_DIR_NAME or
    FILE_NOTIFY_CHANGE_LAST_WRITE or FILE_NOTIFY_CHANGE_SIZE);
  if Notice = INVALID_HANDLE_VALUE then
  begin
    Sleep(2 * Quiet);
    Exit;
  end;
  try
    { what changed between two waits is not told: looked at anyway now and then }
    if WaitForSingleObject(Notice, 5000) <> WAIT_OBJECT_0 then
      Exit;
    repeat
      FindNextChangeNotification(Notice);
    until WaitForSingleObject(Notice, Quiet) <> WAIT_OBJECT_0;
  finally
    FindCloseChangeNotification(Notice);
  end;
end;

function TestSet(AProjects: TArray<TTestProject>): Boolean;
begin
  var Folder := ExcludeTrailingPathDelimiter(ProjectDir);
  var Repository := GitFolderOf(Folder);
  if Repository = '' then
    Repository := Folder;
  var Stamps: TFileStamps := nil;
  if TestsWatch then
    Stamps := StampsOf(Repository);

  var Chosen := AProjects;
  var Everything := '';
  if TestsChanged then
  begin
    var Changed := ChangedFiles(Repository, TestsSince, Everything);
    if Everything = '' then
      Chosen := ReachedProjects(AProjects, Repository, PlatformDir, Changed, Everything);
    if (Everything = '') and (Chosen = nil) then
      Say(if Changed = nil then '  nothing changed' else '  no test project uses what changed');
  end;
  Result := RunChosenTests(AProjects, Chosen, Everything);
  if not TestsWatch then
    Exit;

  { from now on the projects a saved file reaches, until somebody ends it }
  TestsFailedOnly := False;
  { a file that changes while the tests run, run after run, is written by them }
  var Written := autofree TDictionary<string, Boolean>.Create;
  var Ignored := autofree TDictionary<string, Boolean>.Create;
  repeat
    Report('tests', Result and (ErrorCount = 0));
    Diags := nil;
    var After := StampsOf(Repository);
    var Before := autofree TDictionary<string, Boolean>.Create(Written);
    Written.Clear;
    for var FileName in DifferentFiles(Stamps, After) do
    begin
      if Before.ContainsKey(FileName) and not Ignored.ContainsKey(FileName) then
      begin
        Ignored.Add(FileName, True);
        Say('  not watched, the tests write it: ' + FileName);
      end;
      Written.AddOrSetValue(FileName, True);
    end;
    After.Free;
    Say('  watching ' + Repository + ' (Ctrl+C ends it)');
    Flush(Output);

    var WatchedChanges := function(ABefore, AAfter: TFileStamps): TArray<string>
      begin
        var Names: TArray<string> := nil;
        for var FileName in DifferentFiles(ABefore, AAfter) do
          if not Ignored.ContainsKey(FileName) then
            Names := Names + [FileName];
        Result := Names;
      end;
    var Changed: TArray<string> := nil;
    repeat
      After := StampsOf(Repository);
      Changed := WatchedChanges(Stamps, After);
      { somebody may still be writing: as it is once two looks see the same }
      while Changed <> nil do
      begin
        Sleep(300);
        var Later := StampsOf(Repository);
        var IsStill := WatchedChanges(After, Later) = nil;
        After.Free;
        After := Later;
        Changed := WatchedChanges(Stamps, After);
        if IsStill then
          Break;
      end;
      Stamps.Free;
      Stamps := After;
      if Changed = nil then
        WaitForChange(Repository);
    until Changed <> nil;
    for var FileName in Changed do
      Say('  changed: ' + ExtractRelativePath(Repository + '\', FileName));

    Everything := '';
    try
      AProjects := TestProjectsIn(Folder);
      Chosen := ReachedProjects(AProjects, Repository, PlatformDir, Changed, Everything);
      if (Everything = '') and (Chosen = nil) then
        Say('  no test project uses it');
      Result := RunChosenTests(AProjects, Chosen, Everything);
    except
      { a file that is being written, a project file that is not JSON for now: the next save }
      on E: Exception do
      begin
        AddDiag(Folder, 0, 0, 'error', 'LUMI0000', E.Message);
        Result := False;
      end;
    end;
  until False;
end;

// ---- lumi package: the program and what it runs on in out\dist, signed when the project signs, and its Inno Setup
// installer in out\installer (docs\design\project-lifecycle.md 10) ----
//
// "package": { "name", "id", "publisher", "url", "startMenu" (true), "desktopIcon" (false), "perMachine" (false),
// "languages" (["ko", "en"]), "files" (more files into dist, as the project folder lays them out),
// "exclude" (dist's files left out), "loads" (modules the program loads by name), "script" (the
// project's own .iss; installer.iss when it is there) }
// "sign":    { "certificate": a thumbprint in the user's store, or "auto" (signtool's choice); or "file": a .pfx
// (its password in LUMI_SIGN_PASSWORD); "timestamp" (an RFC 3161 server) }

var
  PackageDist, PackageScript, PackageInstaller: string;
  PackageSigned: Integer;
  { lumi package --eject: the generated script made the project's own; --check: the script compiled, no installer;
    --dist: the dist folder alone (the program with the packages and libraries it runs on), for another packer such as
    the launcher's publish.ps1 }
  PackageEject, PackageCheck, PackageDistOnly: Boolean;
  { lumi ci init --force: over the workflow that is there }
  CiForce: Boolean;
  { lumi ci run's }
  CiOptions: TCiRunOptions;
  { lumi migrate: where to; its report (--json) }
  MigrateOut: string;
  { Delphi's names stay where that takes a unit in the project (DelphiGrid) }
  MigrateAdapters: Boolean;
  { lumi migrate --list: Delphi's components and what becomes of them }
  MigrateList: Boolean;
  MigrateReport: TJsonObject;

{ a file name against a pattern of * and ? (case ignored) }
function NameMatches(const AName, APattern: string): Boolean;

  function MatchesFrom(ANameAt, APatternAt: Integer): Boolean;
  begin
    while APatternAt <= Length(APattern) do
    begin
      if APattern[APatternAt] = '*' then
      begin
        for var From := ANameAt to Length(AName) + 1 do
          if MatchesFrom(From, APatternAt + 1) then
            Exit(True);
        Exit(False);
      end;
      if ANameAt > Length(AName) then
        Exit(False);
      if (APattern[APatternAt] <> '?') and (UpCase(APattern[APatternAt]) <> UpCase(AName[ANameAt])) then
        Exit(False);
      Inc(ANameAt);
      Inc(APatternAt);
    end;
    Result := ANameAt > Length(AName);
  end;

begin
  Result := MatchesFrom(1, 1);
end;

function IsServiceProject: Boolean;
begin
  Result := JStr(Project, 'server') <> '';
end;

function PackageSection: TJsonObject;
begin
  Result := if Project.Types['package'] = jdtObject then Project.O['package'] else nil;
end;

function SignSection: TJsonObject;
begin
  Result := if Project.Types['sign'] = jdtObject then Project.O['sign'] else nil;
end;

function PackageVersion: string;
begin
  Result := '';
  if Project.Types['versionInfo'] = jdtObject then
    Result := JStr(Project.O['versionInfo'], 'version');
  if Result = '' then
    Result := '1.0.0';
end;

function PackageInfo: TInstallerInfo;
begin
  var Section := PackageSection;
  var Strings: TJsonObject := nil;
  if (Project.Types['versionInfo'] = jdtObject) and (Project.O['versionInfo'].Types['strings'] = jdtObject) then
    Strings := Project.O['versionInfo'].O['strings'];
  var Pick := function(const AKey, AString, AFallback: string): string
    begin
      Result := if Assigned(Section) then JStr(Section, AKey) else '';
      if (Result = '') and Assigned(Strings) and (AString <> '') then
        Result := JStr(Strings, AString);
      if Result = '' then
        Result := AFallback;
    end;
  Result := Default(TInstallerInfo);
  var ProjectName := ProjectNameOf(ProjectDir);
  Result.AppName := Pick('name', 'ProductName', if JStr(Project, 'title') <> '' then JStr(Project, 'title') else ProjectName);
  Result.Publisher := Pick('publisher', 'CompanyName', '');
  Result.Url := Pick('url', '', '');
  Result.AppId := Pick('id', '', if Result.Publisher <> '' then Result.Publisher + '.' + ProjectName else 'lumi.' + ProjectName);
  Result.ExeName := ExtractFileName(OutputExe);
  Result.OutputBase := ProjectName;
  var Icon := JStr(Project, 'icon');
  if (Icon <> '') and SameText(ExtractFileExt(Icon), '.ico') then
    Result.IconFile := ExpandFileName(ProjectDir + Icon);
  Result.StartMenu := not Assigned(Section) or JFlag(Section, 'startMenu', True);
  Result.DesktopIcon := Assigned(Section) and JFlag(Section, 'desktopIcon', False);
  Result.PerMachine := Assigned(Section) and JFlag(Section, 'perMachine', False);
  Result.Languages := if Assigned(Section) and (Length(JStrings(Section, 'languages')) > 0) then
    TArray<string>(JStrings(Section, 'languages')) else ['ko', 'en'];
  if FileExists(ProjectDir + CustomScriptName) then
    Result.CustomInclude := ProjectDir + CustomScriptName;
end;

{ the project's own script ('' none: the generated one) }
function OwnPackageScript: string;
begin
  Result := '';
  var Section := PackageSection;
  if Assigned(Section) and (JStr(Section, 'script') <> '') then
    Exit(ExpandFileName(ProjectDir + JStr(Section, 'script')));
  if FileExists(ProjectDir + OwnScriptName) then
    Result := ProjectDir + OwnScriptName;
end;

{ lumi package --eject: installer.iss of the generated script (once: an own script is never overwritten) }
function EjectPackageScript: Boolean;
begin
  var Target := ProjectDir + OwnScriptName;
  if IsServiceProject then
  begin
    AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0040', 'a service project has no installer: its package is a folder');
    Exit(False);
  end;
  if FileExists(Target) then
  begin
    AddDiag(Target, 0, 0, 'error', 'LUMI0040', OwnScriptName + ' is there already: it is the project''s, not made again');
    Exit(False);
  end;
  OutputExe := ChangeFileExt(ExtractFileName(JStr(Project, 'main')), '.exe');
  { the script is the project's source from here on: its files by their place beside it (Inno reads them so), not
    where the project is on this computer }
  var Info := PackageInfo;
  if Info.CustomInclude <> '' then
    Info.CustomInclude := ExtractRelativePath(ProjectDir, Info.CustomInclude);
  if Info.IconFile <> '' then
    Info.IconFile := ExtractRelativePath(ProjectDir, Info.IconFile);
  with TStringList.Create do
  try
    Text := InstallerScript(Info, True);
    WriteBOM := True;
    SaveToFile(Target, TEncoding.UTF8);
  finally
    Free;
  end;
  Say('  ' + Target);
  PackageScript := Target;
  Result := True;
end;

{ a file Authenticode-signed already (someone else's library): not signed again }
function IsSigned(const ASignTool, AFileName: string): Boolean;
begin
  var Output: string;
  Result := RunTool(ASignTool, ['verify', '/pa', '/q', AFileName], '', Output) = 0;
end;

{ signtool's arguments for the project's certificate, before the file; nil and a diagnostic when it cannot sign }
function SignArguments(ASection: TJsonObject): TArray<string>;
begin
  var Stamp := JStr(ASection, 'timestamp');
  if Stamp = '' then
    Stamp := 'http://timestamp.digicert.com';
  Result := ['sign', '/fd', 'sha256', '/tr', Stamp, '/td', 'sha256'];
  var Certificate := JStr(ASection, 'certificate');
  var CertificateFile := JStr(ASection, 'file');
  if SameText(Certificate, 'auto') then
    Result := Result + ['/a']
  else if Certificate <> '' then
    Result := Result + ['/sha1', Certificate.Replace(' ', '', [rfReplaceAll])]
  else if CertificateFile <> '' then
  begin
    Result := Result + ['/f', ExpandFileName(ProjectDir + CertificateFile)];
    if GetEnvironmentVariable('LUMI_SIGN_PASSWORD') <> '' then
      Result := Result + ['/p', GetEnvironmentVariable('LUMI_SIGN_PASSWORD')];
  end
  else
  begin
    AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0041', '"sign" names no certificate ("certificate" or "file")');
    Result := nil;
  end;
end;

function SignDist(const ASignTool: string; const AArguments: TArray<string>): Boolean;
begin
  Result := True;
  for var FileName in FilesUnder(PackageDist) do
  begin
    var Extension := LowerCase(ExtractFileExt(FileName));
    if not ((Extension = '.exe') or (Extension = '.dll') or (Extension = '.ocx') or (Extension = '.fpl')) or IsSigned(ASignTool, FileName) then
      Continue;
    var Output: string;
    if RunTool(ASignTool, AArguments + [FileName], '', Output) <> 0 then
    begin
      AddDiag(FileName, 0, 0, 'error', 'LUMI0041', 'not signed: ' + Trim(Output));
      Exit(False);
    end;
    Inc(PackageSigned);
  end;
end;

{ "files" of the project's "package", by the project folder's layout: "files": ["data\*.json", "README.md"] }
procedure AddPackageFiles(const AFolder: string);
begin
  for var Pattern in JStrings(PackageSection, 'files') do
  begin
    var Folder := ExtractFilePath(ExpandFileName(ProjectDir + Pattern));
    var Mask := ExtractFileName(Pattern);
    var Matched := False;
    for var FileName in FilesUnder(Folder) do
      if (ExtractFilePath(FileName) = Folder) and NameMatches(ExtractFileName(FileName), Mask) then
      begin
        var Target := AFolder + Copy(FileName, Length(ProjectDir) + 1, MaxInt);
        ForceDirectories(ExtractFilePath(Target));
        CopyFile(PChar(FileName), PChar(Target), False);
        Matched := True;
      end;
    if not Matched then
      AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'warning', 'LUMI0040', '"files": nothing matches ' + Pattern);
  end;
end;

{ "exclude": a pattern against the path under AFolder, or the file's name }
procedure DropExcludedFiles(const AFolder: string);
begin
  for var Pattern in JStrings(PackageSection, 'exclude') do
    for var FileName in FilesUnder(AFolder) do
    begin
      var Relative := Copy(FileName, Length(AFolder) + 1, MaxInt);
      if NameMatches(Relative, Pattern.Replace('/', '\', [rfReplaceAll])) or
        NameMatches(ExtractFileName(FileName), Pattern) then
        DeleteFile(FileName);
    end;
end;

{ a file of that name is among AFiles, in whichever folder }
function HoldsFile(const AFiles: TArray<string>; const AName: string): Boolean;
begin
  Result := False;
  for var FileName in AFiles do
    if SameText(ExtractFileName(FileName), AName) then
      Exit(True);
end;

{ what the program imports of Windows that not every Windows has: it runs here, and may not start elsewhere }
procedure WarnOfWindows(const AProgram: string; const AModules: TArray<TRuntimeModule>);
begin
  for var Module in AModules do
  begin
    var Problem := WindowsProblem(Module);
    if Problem <> '' then
      AddDiag(AProgram, 0, 0, 'warning', 'LUMI0044', Problem);
  end;
end;

{ where what is delivered goes: out\, out\linux64 for Linux }
function DeliveryDir: string;
begin
  Result := BuildDir + (if Target = btLinux64 then TargetNames[Target] + '\' else '');
end;

{ the dist folder: the program with what it runs on, the project's more files, its exclusions gone. False: something
  it runs on is not to be found, or was built from other sources }
function GatherDist: Boolean;
begin
  Result := False;
  var Section := PackageSection;
  PackageDist := DeliveryDir + 'dist\';
  var Loads := if Assigned(Section) then TArray<string>(JStrings(Section, 'loads')) else nil;
  var Files := DeploymentFiles(OutputExe, RuntimeDir, Loads);
  if Length(Files) = 0 then
  begin
    AddDiag(OutputExe, 0, 0, 'error', 'LUMI0040', 'no program to package: ' + OutputExe);
    Exit;
  end;
  DeployFiles(OutputExe, Files, PackageDist, True);
  if Assigned(Section) then
    AddPackageFiles(PackageDist);
  { a module that is not found may be one the project adds itself ("files") }
  Result := True;
  var Laid := FilesUnder(PackageDist);
  var Modules := DeploymentModules(OutputExe, RuntimeDir, Loads);
  WarnOfWindows(OutputExe, Modules);
  for var Module in Modules do
  begin
    var Problem := ModuleProblem(Module);
    if (Problem = '') or (not Module.Found and HoldsFile(Laid, Module.Name)) then
      Continue;
    { the installer of the runtime goes with it: the project's script runs that }
    if not Module.Found and IsVisualCppRuntime(Module.Name) and HoldsFile(Laid, 'vc_redist.x64.exe') then
      Continue;
    AddDiag(OutputExe, 0, 0, 'error', 'LUMI0040', Problem);
    Result := False;
  end;
  if Assigned(Section) then
    DropExcludedFiles(PackageDist);
  Say('  dist ' + PackageDist + ' (' + IntToStr(Length(FilesUnder(PackageDist))) + ' files)');
end;

{ the dist's own files signed when the project signs; ASignTool and AArguments for the installer. False: told why }
function SignPackage(out ASignTool: string; out AArguments: TArray<string>): Boolean;
begin
  Result := False;
  ASignTool := '';
  AArguments := nil;
  var Sign := SignSection;
  if Assigned(Sign) and not PackageCheck then
  begin
    ASignTool := FindSignTool;
    if ASignTool = '' then
    begin
      AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0041', 'signtool.exe not found (Windows SDK; or LUMI_SIGNTOOL)');
      Exit;
    end;
    AArguments := SignArguments(Sign);
    if (Length(AArguments) = 0) or not SignDist(ASignTool, AArguments) then
      Exit;
    Say('  signed ' + IntToStr(PackageSigned) + ' files');
  end
  else if not Assigned(Sign) then
    Say('  not signed (no "sign" in the project)');
  Result := True;
end;

{ ---- a service project's package: an installation of lumiserver with this release in it (Server.Releases) ---- }

const
  { what a server is administered with, besides what lumiserver itself runs on }
  ServerTools: array[0..1] of string = ('lumiserverctl.exe', 'serverconsole.fpl');

{ the modules AProgram runs on: those of bin into AFolder, a package built beside it into its services. False: one is
  not to be found, or was built from other sources }
function GatherModules(const AProgram: string; const ALoads: TArray<string>; const AFolder: string): Boolean;
begin
  Result := True;
  var Modules := RuntimeModules(AProgram, RuntimeDir, ALoads);
  WarnOfWindows(AProgram, Modules);
  for var Module in Modules do
  begin
    var Problem := ModuleProblem(Module);
    { a database's own client (OCI.dll) is the machine's: wanted when such a database is used }
    if (Module.Kind = rmWindows) or (not Module.Found and (Problem = '')) then
      Continue;
    if Problem <> '' then
    begin
      AddDiag(AProgram, 0, 0, 'error', 'LUMI0040', Problem);
      Result := False;
      Continue;
    end;
    var IsOfPlatform := SameText(ExtractFilePath(Module.FileName), RuntimeDir);
    var Target := AFolder + (if IsOfPlatform then '' else 'services\') + ExtractFileName(Module.FileName);
    if not CopyFile(PChar(Module.FileName), PChar(Target), False) then
    begin
      AddDiag(Target, 0, 0, 'error', 'LUMI0040', SysErrorMessage(GetLastError));
      Result := False;
    end;
  end;
end;

{ dist, emptied, with what the project says of the installation: the folder of the release, still without files, the
  configuration and current.txt. False when there is no configuration }
function StartServerPackage(out ARelease: string): Boolean;
begin
  ARelease := '';
  var Config := ExpandFileName(ProjectDir + JStr(Project, 'server'));
  if not FileExists(Config) then
  begin
    AddDiag(Config, 0, 0, 'error', 'LUMI0040', 'the server''s configuration ("server" of the project) is not there');
    Exit(False);
  end;

  PackageDist := DeliveryDir + 'dist\';
  if DirectoryExists(PackageDist) then
    TDirectory.Delete(PackageDist, True);
  ARelease := PackageDist + 'releases\' + PackageVersion + '\';
  ForceDirectories(ARelease + 'services');
  ForceDirectories(PackageDist + 'config');
  WriteUtf8(PackageDist + 'current.txt', PackageVersion + (if Target = btLinux64 then #10 else #13#10));
  Result := CopyFile(PChar(Config), PChar(PackageDist + 'config\server.json'), False);
end;

function MakeServerPackage: Boolean;
begin
  Result := False;
  var Release: string;
  if not StartServerPackage(Release) then
    Exit;

  var Loads: TArray<string> := nil;
  for var Tool in ServerTools do
    Loads := Loads + [Tool];
  if PackageSection <> nil then
    Loads := Loads + TArray<string>(JStrings(PackageSection, 'loads'));
  if not GatherModules(RuntimeDir + 'lumiserver.exe', Loads, Release) or not GatherModules(OutputExe, OwnPackageFiles, Release) then
    Exit;
  for var Copied in [RuntimeDir + 'lumiserver.exe', OutputExe] do
  begin
    var Target := Release + (if Copied = OutputExe then 'services\' else '') + ExtractFileName(Copied);
    if not CopyFile(PChar(Copied), PChar(Target), False) then
    begin
      AddDiag(Target, 0, 0, 'error', 'LUMI0040', SysErrorMessage(GetLastError));
      Exit;
    end;
  end;
  if PackageSection <> nil then
  begin
    AddPackageFiles(Release + 'services\');
    DropExcludedFiles(Release);
  end;

  var SignTool: string;
  var SignArgs: TArray<string>;
  if not SignPackage(SignTool, SignArgs) then
    Exit;
  WriteReleaseManifest(Release, PackageVersion, Origin.Commit, Length(Origin.Changed) > 0);
  Say('  release ' + Release + ' (' + IntToStr(Length(FilesUnder(Release))) + ' files)');
  Result := True;
end;

{ the service as an installation of lumiserver for Linux, in dist and as an archive, which keeps what may be executed }
function MakeLinuxServerPackage: Boolean;
begin
  Result := False;
  var Release: string;
  if not StartServerPackage(Release) then
    Exit;

  { what the server and its administration are, the service with the packages of its own, and what these run on }
  var Programs: TArray<string> := [LinuxPrograms + 'lumiserver', LinuxPrograms + 'lumiserverctl', RedistDir + FplName('serverconsole')];
  if PackageSection <> nil then
    for var Load in JStrings(PackageSection, 'loads') do
      Programs := Programs + [RedistDir + (if Load.EndsWith('.so') then Load else FplName(ChangeFileExt(Load, '')))];
  var Services: TArray<string> := [OutputExe];
  for var Package in OwnPackageFiles do
    Services := Services + [OutDir + Package];
  var CopyInto := function(const AFileName, AFolder: string): Boolean
    begin
      Result := CopyFile(PChar(AFileName), PChar(AFolder + ExtractFileName(AFileName)), False);
      if not Result then
        AddDiag(AFileName, 0, 0, 'error', 'LUMI0040', SysErrorMessage(GetLastError));
    end;
  for var FileName in Programs do
    if not CopyInto(FileName, Release) then
      Exit;
  for var FileName in Services do
    if not CopyInto(FileName, Release + 'services\') then
      Exit;
  for var Module in LinuxModules(Programs + Services) do
    if not CopyInto(RedistDir + Module, Release) then
      Exit;
  if PackageSection <> nil then
  begin
    AddPackageFiles(Release + 'services\');
    DropExcludedFiles(Release);
  end;

  WriteReleaseManifest(Release, PackageVersion, Origin.Commit, Length(Origin.Changed) > 0);
  Say('  release ' + Release + ' (' + IntToStr(Length(FilesUnder(Release))) + ' files)');
  if PackageDistOnly then
    Exit(True);
  PackageInstaller := Format('%s%s-%s-%s.tar.gz', [DeliveryDir, ChangeFileExt(ExtractFileName(JStr(Project, 'main')), ''),
    PackageVersion, TargetNames[Target]]);
  WriteTarball(PackageDist, '', PackageInstaller);
  Say('  archive ' + PackageInstaller);
  Result := True;
end;

function MakePackage: Boolean;
begin
  Result := False;
  PackageSigned := 0;
  { what is given to others and cannot be found again in git }
  if Length(Origin.Changed) > 0 then
    AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'warning', 'LUMI0043', Format('packaged with changes that are not committed: %s%s',
      [string.Join(', ', Copy(Origin.Changed, 0, 3)), if Length(Origin.Changed) > 3 then Format(' and %d more', [Length(Origin.Changed) - 3]) else '']));
  if IsServiceProject then
    Exit(if Target = btLinux64 then MakeLinuxServerPackage else MakeServerPackage);
  if not SameText(ExtractFileExt(OutputExe), '.exe') then
  begin
    AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0040', 'a program is packaged, not ' + ExtractFileName(OutputExe));
    Exit;
  end;
  if not GatherDist then
    Exit;
  { signed: the dist's own files first, then the installer and its uninstaller (ISCC's SignTool) }
  var SignTool: string;
  var SignArgs: TArray<string>;
  if not SignPackage(SignTool, SignArgs) then
    Exit;
  if PackageDistOnly then
    Exit(True);
  { the script: the project's own, else made now (out\installer\<project>.iss) }
  var Iscc := FindIscc(ExtractFilePath(ParamStr(0)));
  if Iscc = '' then
  begin
    AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0040',
      'Inno Setup''s ISCC.exe not found (LUMI_ISCC, lumiStudio''s tools\innosetup, or an installed Inno Setup 7)');
    Exit;
  end;
  var OutputFolder := BuildDir + 'installer\';
  ForceDirectories(OutputFolder);
  PackageScript := OwnPackageScript;
  if PackageScript = '' then
  begin
    PackageScript := OutputFolder + ProjectNameOf(ProjectDir) + '.iss';
    with TStringList.Create do
    try
      Text := InstallerScript(PackageInfo, False);
      WriteBOM := True;
      SaveToFile(PackageScript, TEncoding.UTF8);
    finally
      Free;
    end;
  end
  else if not FileExists(PackageScript) then
  begin
    AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0040', 'installer script not found: ' + PackageScript);
    Exit;
  end;
  { even without output ISCC deletes the installer an earlier run made: the check has a folder of its own }
  if PackageCheck then
    OutputFolder := OutputFolder + 'check\';
  var Args: TArray<string> := ['--quiet', '--messages-jsonl', '--define=AppVersion=' + PackageVersion,
    '--define=DistDir=' + ExcludeTrailingPathDelimiter(PackageDist),
    '--define=OutputDir=' + ExcludeTrailingPathDelimiter(OutputFolder)];
  if PackageCheck then
    Args := Args + ['--output=no', '--output-dir=' + ExcludeTrailingPathDelimiter(OutputFolder)]
  else if Length(SignArgs) > 0 then
  begin
    { $q a quote, $f the file (quoted by Inno) }
    var Command := '$q' + SignTool + '$q';
    for var Part in SignArgs do
      Command := Command + ' ' + (if Pos(' ', Part) > 0 then '$q' + Part + '$q' else Part);
    Args := Args + ['--define=SignTool=' + SignToolName, '--signtool=' + SignToolName + '=' + Command + ' $f'];
  end;
  var Started := Now;
  var Output: string;
  var Code := RunTool(Iscc, Args + [PackageScript], ProjectDir, Output);
  for var Message in IsccMessages(Output, PackageScript, ProjectDir) do
    AddDiag(Message.FileName, Message.Line, Message.Column, Message.Severity, 'LUMI0042', Message.Text);
  if PackageCheck then
    RemoveDir(OutputFolder);
  if Code <> 0 then
  begin
    if ErrorCount = 0 then
      AddDiag(PackageScript, 0, 0, 'error', 'LUMI0042', 'Inno Setup failed: ' + Trim(Output));
    Exit;
  end;
  if PackageCheck then
  begin
    Say('  script ' + PackageScript + ': ok');
    Exit(True);
  end;
  { the installer it wrote: the newest .exe there }
  var Newest := 0.0;
  for var FileName in FilesUnder(OutputFolder) do
    if SameText(ExtractFileExt(FileName), '.exe') and (FileDateToDateTime(FileAge(FileName)) >= Newest) and
      (FileDateToDateTime(FileAge(FileName)) >= Started - 1 / 86400) then
    begin
      Newest := FileDateToDateTime(FileAge(FileName));
      PackageInstaller := FileName;
    end;
  Say('  installer ' + PackageInstaller);
  Result := True;
end;

var
  { lumi manual's own part of the answer (--json): what was made, a result for each text of set }
  ManualOutput: TJsonObject;
  { what lumi uses found (--json) }
  UsesOutput: TJsonObject;
  { lumi terms' answer }
  TermsOutput: TJsonObject;
  PhrasesOutput: TJsonObject;
  ManualResults: TJsonArray;

procedure Report(const ACommand: string; AOk: Boolean);
var
  O: TJsonObject;
  A: TJsonArray;
  D: TDiag;
  E: TJsonObject;
  I: Integer;
begin
  if JsonOut then
  begin
    O := JsonObjectOf(['ok', AOk, 'command', ACommand, 'output', OutputExe]);
    try
      if ACommand = 'package' then
        O.O['package'] := JsonObjectOf(['dist', PackageDist, 'script', PackageScript, 'installer', PackageInstaller,
          'signed', PackageSigned]);
      if Assigned(LibOutput) then
        O.O['lib'] := LibOutput.Clone;
      if Assigned(MigrateReport) then
        O.O['migrate'] := MigrateReport.Clone;
      if Assigned(ManualOutput) then
        O.O['manual'] := ManualOutput.Clone;
      if Assigned(UsesOutput) then
        O.O['uses'] := UsesOutput.Clone;
      if Assigned(TermsOutput) then
        O.O['terms'] := TermsOutput.Clone;
      if Assigned(PhrasesOutput) then
        O.O['phrases'] := PhrasesOutput.Clone;
      if Assigned(TestsOutput) then
        O.O['tests'] := TestsOutput.Clone;
      if Assigned(DebugOutput) then
        O.O['debug'] := DebugOutput.Clone;
      if ProgramRan then
        O.O['program'] := JsonObjectOf(['exitCode', Int64(ProgramExitCode), 'output', ProgramSaid]);
      if Assigned(ManualResults) then
        O.A['results'] := ManualResults.Clone;
      A := O.A['diagnostics'];
      for D in Diags do
      begin
        E := JsonObjectOf(['file', D.FileName, 'line', D.Line, 'column', D.Col, 'severity', D.Severity, 'code', D.Code,
          'message', D.Message]);
        if D.FixAddUses <> '' then
          E.O['fix'] := JsonObjectOf(['addUses', D.FixAddUses])
        else if D.FixRemoveUses <> '' then
          E.O['fix'] := JsonObjectOf(['removeUses', D.FixRemoveUses])
        else if D.FixField <> '' then
          E.O['fix'] := JsonObjectOf(['addField', D.FixField, 'type', D.FixType, 'unit', D.FixUnit, 'class', D.FixClass])
        else if D.FixRenameKey <> '' then
          E.O['fix'] := JsonObjectOf(['renameKey', D.FixRenameKey, 'key', D.FixOldKey]);
        if not E.Contains('fix') and (AdviceFor(D.Code) <> '') then
          E.S['advice'] := AdviceFor(D.Code);
        if Length(D.Candidates) > 0 then
          for var Candidate in D.Candidates do
            E.A['candidates'].Add(Candidate);
        A.Add(E);
      end;
      if Applied.Count > 0 then
        for I := 0 to Applied.Count - 1 do
          O.A['applied'].Add(Applied[I]);
      if Assigned(Checks) then
        O.A['checks'] := Checks.Clone;
      for var EventLine in EventOutput do
        O.A['buildEvents'].Add(EventLine);
      if Assigned(PackageResults) then
        O.A['packages'] := PackageResults.Clone;
      if IsPartOfApplication then
        O.B['upToDate'] := BuildSkipped;
      WriteLn(O.ToJSON);
    finally
      O.Free;
    end;
  end
  else
  begin
    for D in Diags do
      WriteLn(DiagText(D));
    WriteLn(IfThen(AOk, ACommand + ': ok', ACommand + ': FAILED'));
  end;
end;

{ ---- lumi ide: a running IDE's commands (Vcl.CommandServer) ----

  lumi ide commands [text] [--kind K]     the commands with text in the id or the title, as JSON
  lumi ide call <command> [name=value ...|JSON] [--kind K]
                                          run one (arguments as name=value -
                                          numbers and true/false as such - or
                                          one JSON object);
                                          its result as JSON, exit 1 on an error

  The instance: the newest %LOCALAPPDATA%\Lumi\<kind>\<pid>.json (kind: ide)
  whose process still runs; its pipe takes one JSON-RPC message a line. }

function InstancePipe(const AKind: string; out APipe: string; APid: Cardinal = 0): Boolean;
var
  Search: TSearchRec;
  Dir: string;
  Newest: LongInt;
  Lines: TStringList;
begin
  Result := False;
  APipe := '';
  Newest := 0;
  Dir := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'Lumi\' + AKind + '\';
  Lines := TStringList.Create;
  try
    if FindFirst(Dir + '*.json', faAnyFile, Search) = 0 then
    try
      repeat
        { a process that is gone left its file: skip it }
        { --pid: that instance only }
        if (APid <> 0) and (StrToIntDef(ChangeFileExt(Search.Name, ''), 0) <> Integer(APid)) then
          Continue;
        var Process := OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, False, StrToIntDef(ChangeFileExt(Search.Name, ''), 0));
        if Process = 0 then
          Continue;
        var ExitCode: DWORD := 0;
        var Running := GetExitCodeProcess(Process, ExitCode) and (ExitCode = STILL_ACTIVE);
        CloseHandle(Process);
        if not Running or (Search.Time < Newest) then
          Continue;
        Lines.LoadFromFile(Dir + Search.Name, TEncoding.UTF8);
        var Info := ParseJsonObject(Lines.Text);
        try
          if Info <> nil then
          begin
            APipe := JStr(Info, 'pipe');
            Newest := Search.Time;
            Result := APipe <> '';
          end;
        finally
          Info.Free;
        end;
      until FindNext(Search) <> 0;
    finally
      FindClose(Search);
    end;
  finally
    Lines.Free;
  end;
end;

function PipeRequest(const APipe: string; const ARequest: RawByteString; out AAnswer: RawByteString): Boolean;
var
  Handle: THandle;
  Written, Count: DWORD;
  Buffer: array[0..65535] of AnsiChar;
  Chunk: RawByteString;
begin
  Result := False;
  AAnswer := '';
  Handle := CreateFileW(PWideChar(UnicodeString(APipe)), GENERIC_READ or GENERIC_WRITE, 0, nil, OPEN_EXISTING, 0, 0);
  if Handle = INVALID_HANDLE_VALUE then
    Exit;
  try
    if not WriteFile(Handle, PAnsiChar(ARequest)^, Length(ARequest), Written, nil) then
      Exit;
    repeat
      if not ReadFile(Handle, Buffer, SizeOf(Buffer), Count, nil) or (Count = 0) then
        Break;
      SetString(Chunk, PAnsiChar(@Buffer[0]), Count);
      AAnswer := AAnswer + Chunk;
    until (AAnswer <> '') and (AAnswer[Length(AAnswer)] = #10);
    Result := AAnswer <> '';
  finally
    CloseHandle(Handle);
  end;
end;

{ name=value arguments as a JSON object }
function ArgsObject(const APairs: TStringList): string;
begin
  var Obj := TJsonObject.Create;
  try
    for var Index := 0 to APairs.Count - 1 do
    begin
      var Name := APairs.Names[Index];
      var Value := APairs.ValueFromIndex[Index];
      var Number: Double;
      var Whole: Int64;
      if TryStrToInt64(Value, Whole) then
        Obj.L[Name] := Whole
      else if SameText(Value, 'true') or SameText(Value, 'false') then
        Obj.B[Name] := SameText(Value, 'true')
      else if TryStrToFloat(Value, Number, DefaultFormatSettings) and (Pos(',', Value) = 0) then
        Obj.F[Name] := Number
      else
        Obj.S[Name] := Value;
    end;
    Result := Obj.ToJSON;
  finally
    Obj.Free;
  end;
end;

{ .lumiproj "sqlMappers": ["sql\\shop", ..]: the 2-way .sql folders of the project made into the mapper XML beside
  them (sql\\shop.mapper.xml) at each build, written only when it changes (System.SqlMapper) }
// the project's documents (.lumiproj "docs", else its *.md and docs\): each link or image whose file is not there,
// a warning at its place (LUMI0050). Read on every build, an up-to-date one too: documents are not the build's input.
// AManualPages: what lumi manual makes beside its texts; the texts are published with them, other documents are not.
procedure CheckDocumentLinks(const AManualPages: TArray<string>);
begin
  var Specs: TArray<string> := nil;
  for var Spec in JStrings(Project, 'docs') do
    Specs := Specs + [Spec];
  for var Document in ProjectDocuments(ExcludeTrailingPathDelimiter(ProjectDir), Specs) do
  begin
    var IsManualText := SameText(Copy(Document, 1, Length(ProjectDir + ManualFolder)), ProjectDir + ManualFolder);
    for var Broken in BrokenLinks(ExcludeTrailingPathDelimiter(ProjectDir), Document, if IsManualText then AManualPages else nil) do
      AddDiag(Broken.FileName, Broken.Line, Broken.Column, 'warning', 'LUMI0050', 'link to a missing file: ' + Broken.Target);
  end;
end;

{ ---- the user's manual (LumiManual, docs\manual) ---- }

function ManualOptions: TManualOptions;
begin
  Result := ManualOptionsOf(Project, ProjectNameOf(ProjectDir));
  Result.MarkdownDir := BuildDir + 'manual\';
  Result.HtmlDir := OutDir + ManualHtmlFolder;
end;

function ManualFacts: TManualFacts;
begin
  Result := LoadProjectFacts(ProjectDir, Project, LatestBuildFile(BuildDir, 'formschema.json'));
end;

procedure AddManualDiagnostics(const ADiagnostics: TManualDiagnostics);
begin
  for var Diagnostic in ADiagnostics do
  begin
    var Count := Length(Diags);
    AddDiag(Diagnostic.FileName, Diagnostic.Line, Diagnostic.Column, Diagnostic.Severity, Diagnostic.Code, Diagnostic.Text);
    { not when the project hides it }
    if Length(Diags) > Count then
    begin
      Diags[Count].FixOldKey := Diagnostic.OldKey;
      Diags[Count].FixRenameKey := Diagnostic.RenameKey;
    end;
  end;
end;

{ a build's look at the documents: their links, and the manual's texts. Only a project that has texts pays for reading its
  forms. Nothing is written }
procedure CheckDocuments;
begin
  if not DirectoryExists(ProjectDir + ManualFolder) then
  begin
    CheckDocumentLinks(nil);
    Exit;
  end;
  var Facts := autofree ManualFacts;
  var Texts := autofree LoadManualTexts(ProjectDir);
  CheckDocumentLinks(ManualPageFiles(Facts, Texts, ManualOptions));
  AddManualDiagnostics(CheckManual(Facts, Texts, ManualOptions));
end;

{ ---- lumi lint: code inspections (Insight.Inspections, .lumiproj "lint") ---- }

procedure LintFile(const AFileName: string; const ARules: TLintRules; AStyle: Boolean);
begin
  var Text := TStringList.Create;
  try
    Text.LoadFromFile(AFileName, TEncoding.UTF8);
    for var Found in CodeInspections(Text.Text) do
      if ARules.Reports(Found.Kind, AStyle) then
        AddDiag(AFileName, Found.Line, Found.Column, if ARules.IsError(Found.Kind) then 'error' else 'warning',
          InspectionCode(Found.Kind), Format('%s (%s)', [Found.Message, Found.Kind]));
    { asked for by name (lumi lint --comments) }
    var Comments := False;
    for var I := 2 to ParamCount do
      Comments := Comments or (ParamStr(I) = '--comments');
    if Comments and SameText(ExtractFileExt(AFileName), '.pas') then
      for var Missing in MissingComments(Text.Text) do
        AddDiag(AFileName, Missing.Line, Missing.Column, 'warning', 'LUMI4029', Missing.Message + ' (comments)');
  finally
    Text.Free;
  end;
end;

{ the Pascal files of AFolder, its subfolders' too with ADeep (not what a build or a tool makes) }
procedure FindSources(const AFolder: string; ADeep: Boolean; AFound: TStringList);
begin
  var Search: TSearchRec;
  if FindFirst(IncludeTrailingPathDelimiter(AFolder) + '*', faAnyFile, Search) <> 0 then
    Exit;
  try
    repeat
      var Name := IncludeTrailingPathDelimiter(AFolder) + Search.Name;
      if (Search.Attr and faDirectory) <> 0 then
      begin
        if ADeep and not Search.Name.StartsWith('.') and not SameText(Search.Name, 'out') then
          FindSources(Name, True, AFound);
      end
      else if ('|.pas|.fpr|.dpr|.lpr|.fpk|.dpk|.pp|').Contains('|' + LowerCase(ExtractFileExt(Name)) + '|') then
        AFound.Add(Name);
    until FindNext(Search) <> 0;
  finally
    FindClose(Search);
  end;
end;

{ the project's own sources: its folder's, its paths' (not the platform's), and the ones its program names (in '...') }
function ProjectSources: TArray<string>;
begin
  var Files := TStringList.Create;
  try
    Files.Sorted := True;
    Files.Duplicates := dupIgnore;
    Files.CaseSensitive := False;
    var PlatformSources := PlatformDir + 'source\';
    for var Folder in ProjectPaths do
      if SameText(Folder, ProjectDir) or
        not SameText(Copy(IncludeTrailingPathDelimiter(Folder), 1, Length(PlatformSources)), PlatformSources) then
        FindSources(ExpandFileName(Folder), False, Files);
    var Main := ProjectDir + JStr(Project, 'main');
    if FileExists(Main) then
      for var Name in NamedFilesOfMain do
        if FileExists(Name) then
          Files.Add(Name);
    Result := Files.ToStringArray;
  finally
    Files.Free;
  end;
end;

procedure LintProject(AStyle: Boolean);
begin
  var Rules := LintRulesOf(Project);
  for var Name in Rules.Unknown do
    AddDiag(ProjectFileOf(ProjectDir), 0, 0, 'warning', 'LUMI0012', Format('"lint": no such inspection: %s', [Name]));
  for var Name in ProjectSources do
    LintFile(Name, Rules, AStyle);
end;

{ lumi lint [project folder | folder | file]: without a project, every Pascal file below the folder }
function LintCommand: Boolean;
begin
  Result := True;
  var Target := ExcludeTrailingPathDelimiter(ProjectDir);
  if FileExists(Target) then
    LintFile(Target, LintRulesIn(ExtractFilePath(Target)), True)
  else if not DirectoryExists(Target) then
    raise Exception.Create('no such file or folder: ' + Target)
  else if HasProjectFile(Target) then
  begin
    LoadProject;
    { asked for by name: shown though the project hides its build's warnings }
    ProjectHideWarnings := False;
    LintProject(True);
  end
  else
  begin
    var Files := TStringList.Create;
    try
      FindSources(Target, True, Files);
      Files.Sort;
      for var Name in Files do
        LintFile(Name, Default(TLintRules), True);
    finally
      Files.Free;
    end;
  end;
end;

{ ---- lumi header: for the callers of a library (LumiLibraryApi) ---- }

{ lumi header [project] [--lang=pascal,c,csharp] [--out=folder] }
function HeaderCommand: Boolean;
const
  Languages: array[TApiLanguage] of string = ('pascal', 'c', 'csharp');
begin
  LoadProject;
  var Main := ExpandFileName(ProjectDir + JStr(Project, 'main'));
  var MainText := TFile.ReadAllText(Main, TEncoding.UTF8);
  if not IsLibrarySource(MainText) then
    raise Exception.Create('not a library: ' + Main);

  var Wanted: TApiLanguages := [Low(TApiLanguage)..High(TApiLanguage)];
  var Folder := ProjectDir + 'out\sdk';
  for var I := 2 to ParamCount do
    if ParamStr(I).StartsWith('--lang=') then
    begin
      Wanted := [];
      for var Name in Copy(ParamStr(I), Length('--lang=') + 1, MaxInt).Split([',']) do
      begin
        var IsKnown := False;
        for var Language := Low(TApiLanguage) to High(TApiLanguage) do
          if SameText(Languages[Language], Trim(Name)) then
          begin
            Include(Wanted, Language);
            IsKnown := True;
          end;
        if not IsKnown then
          raise Exception.Create('--lang: pascal, c or csharp, not ' + Name);
      end;
    end
    else if ParamStr(I).StartsWith('--out=') then
      Folder := ExpandFileName(Copy(ParamStr(I), Length('--out=') + 1, MaxInt));

  var Files := autofree TStringList.Create;
  Files.CaseSensitive := False;
  for var Path in SourcePaths + [ExtractFilePath(Main)] do
    if DirectoryExists(Path) then
      for var FileName in TDirectory.GetFiles(ExcludeTrailingPathDelimiter(ExpandFileName(Path)), '*.pas') do
        if Files.IndexOf(FileName) < 0 then
          Files.Add(FileName);
  var Texts: TArray<string> := nil;
  for var FileName in Files do
    Texts := Texts + [TFile.ReadAllText(FileName, TEncoding.UTF8)];
  var Extension := ExtensionDirective(MainText.Replace(#13, '').Split([#10]));
  var Api := autofree TLibraryApi.Create(Main, MainText, Files.ToStringArray, Texts,
    ChangeFileExt(ExtractFileName(Main), if Extension <> '' then Extension else '.dll'));
  if Length(Api.Routines) = 0 then
    raise Exception.Create('no routine is exported: ' + Main);
  ForceDirectories(Folder);
  for var Item in Api.Files(Wanted) do
  begin
    var Target := IncludeTrailingPathDelimiter(Folder) + Item.Name;
    { dlltool does not read a .def with a byte order mark }
    if Target.EndsWith('.def') then
      TFile.WriteAllBytes(Target, TEncoding.UTF8.GetBytes(Item.Text))
    else
      TFile.WriteAllText(Target, Item.Text, TEncoding.UTF8);
    Say('  ' + Target);
  end;
  for var Problem in Api.Problems do
    AddDiag(Main, 0, 0, 'warning', 'LUMI0045', Problem);
  Result := True;
end;

{ ---- lumi terms: the words of the Korean screens (Insight.Terms, LumiTerms) ---- }

{ the files like AMask below AFolder }
procedure FindFilesBelow(const AFolder, AMask: string; AFound: TStringList);
begin
  for var Name in TDirectory.GetFiles(AFolder, AMask, TSearchOption.soAllDirectories) do
  begin
    { (what is above AFolder does not count: a test's folder is in out) }
    var Below := '\' + LowerCase(Copy(Name, Length(IncludeTrailingPathDelimiter(AFolder)) + 1, MaxInt));
    if not Below.Contains('\out\') and not Below.Contains('\.') then
      AFound.Add(Name);
  end;
end;

{ the platform's glossary, for files with none of their own: in a checkout the source's, else bin\data }
function ShippedGlossary: string;
begin
  Result := PlatformDir + 'source\terms.ko.json';
  if not FileExists(Result) then
    Result := ExtractFilePath(ParamStr(0)) + 'data\terms.ko.json';
  if not FileExists(Result) then
    Result := '';
end;

function JsonList(const AWords: TArray<string>): TJsonArray;
begin
  Result := TJsonArray.Create;
  for var Word in AWords do
    Result.Add(Word);
end;

procedure TermsFind(const AWord: string);
begin
  var Glossary := GlossaryOf(GetCurrentDir);
  if (Glossary = nil) and (ShippedGlossary <> '') then
    Glossary := GlossaryIn(ShippedGlossary);
  TermsOutput := JsonObjectOf(['word', AWord]);
  var Entries := TermsOutput.A['glossary'];
  if Assigned(Glossary) then
    for var Entry in Glossary.Find(AWord) do
    begin
      Entries.Add(JsonObjectOf(['en', JsonList(Entry.English), 'use', Entry.Use, 'also', JsonList(Entry.Also), 'avoid',
        JsonList(Entry.Avoid), 'note', Entry.Note]));
      if not JsonOut then
        WriteLn((if Entry.English <> nil then string.Join(', ', Entry.English) + ': ' else '') + Entry.Use +
          (if Entry.Also <> nil then '  (also ' + string.Join(', ', Entry.Also) + ')' else '') +
          (if Entry.Avoid <> nil then '  not ' + string.Join(', ', Entry.Avoid) else '') +
          (if Entry.Note <> '' then '  - ' + Entry.Note else ''));
    end;
  var References := TermsOutput.A['reference'];
  if FileExists(ReferenceFileName) then
  begin
    var Reference := autofree TTermReference.Create(ReferenceFileName);
    for var Term in Reference.Find(AWord, 12) do
    begin
      References.Add(JsonObjectOf(['en', Term.English, 'ko', Term.Korean, 'definition', Term.Definition, 'kind', Term.Kind,
        'count', Term.Count]));
      if not JsonOut then
        WriteLn('  reference: ' + Term.English + ' = ' + Term.Korean + (if Term.Kind <> '' then Format('  (%s, %d)',
          [Term.Kind, Term.Count]) else ''));
    end;
  end;
  if not JsonOut and (Entries.Count = 0) and (References.Count = 0) then
    WriteLn('nothing for ' + AWord);
end;

{ lumi terms ignore [word] [--in=phrase] [--remove] }
procedure TermsIgnore(const AWord, AWithin: string; ARemove: Boolean);
begin
  var Glossary := GlossaryOf(GetCurrentDir);
  if AWord <> '' then
  begin
    var Name := if Assigned(Glossary) then Glossary.FileName else IncludeTrailingPathDelimiter(GetCurrentDir) + 'terms.ko.json';
    var Changed := ChangeIgnored(Name, AWord, AWithin, ARemove, True);
    TermsOutput := JsonObjectOf(['file', Name, 'changed', Changed]);
    if not JsonOut then
      WriteLn(if not Changed then (if ARemove then 'not ignored: ' else 'ignored already: ') + AWord else Name);
    Exit;
  end;
  TermsOutput := JsonObjectOf(['file', if Assigned(Glossary) then Glossary.FileName else '']);
  var Words := TermsOutput.A['ignore'];
  if Assigned(Glossary) then
    for var Item in Glossary.Ignored do
    begin
      Words.Add(JsonObjectOf(['word', Item.Word, 'in', JsonList(Item.Within), 'use', Item.Use]));
      if not JsonOut then
        WriteLn(Item.Word + (if Item.Within <> nil then '  (in ' + string.Join(', ', Item.Within) + ')' else '') +
          (if Item.Use <> '' then '  (not ' + Item.Use + ')' else ''));
    end;
end;

{ lumi terms set <word> [--en=a,b] [--also=a,b] [--avoid=a,b] [--note=text] [--remove]: the project's own entry; what is not
  given stays as it is }
procedure TermsSet(const AWord: string; ARemove: Boolean);

  function Words(const AText: string): TArray<string>;
  begin
    Result := nil;
    for var Word in AText.Split([',']) do
      if Trim(Word) <> '' then
        Result := Result + [Trim(Word)];
  end;

begin
  if AWord = '' then
    raise ETerms.Create('lumi terms set <word> [--en=a,b] [--also=a,b] [--avoid=a,b] [--note=text] [--remove]');
  var Glossary := GlossaryOf(GetCurrentDir);
  var Name := if Assigned(Glossary) then Glossary.FileName else IncludeTrailingPathDelimiter(GetCurrentDir) + 'terms.ko.json';
  var Before := Default(TTermEntry);
  if Assigned(Glossary) then
    for var Entry in Glossary.Entries do
      if (Entry.Layer = '') and (Entry.Use = AWord) and (Before.Use = '') then
        Before := Entry;
  var After := Before;
  After.Use := if ARemove then '' else AWord;
  for var I := 3 to ParamCount do
    if ParamStr(I).StartsWith('--en=') then
      After.English := Words(Copy(ParamStr(I), 6, MaxInt))
    else if ParamStr(I).StartsWith('--also=') then
      After.Also := Words(Copy(ParamStr(I), 8, MaxInt))
    else if ParamStr(I).StartsWith('--avoid=') then
      After.Avoid := Words(Copy(ParamStr(I), 9, MaxInt))
    else if ParamStr(I).StartsWith('--note=') then
      After.Note := Copy(ParamStr(I), 8, MaxInt);
  var Changed := (not ARemove or (Before.Use <> '')) and ChangeTerm(Name, Before, After);
  TermsOutput := JsonObjectOf(['file', Name, 'changed', Changed]);
  if not JsonOut then
    WriteLn(if Changed then Name else 'not an entry of this project: ' + AWord);
end;

{ lumi phrases [find] [word] [--domain=erp] [--tone=friendly] [--code] | check [file] | tone [name]: the sentences a program's
  screens share (Insight.Terms) }
function PhrasesCommand: Boolean;
begin
  Result := True;
  LumiGlossaryFile := ShippedGlossary;
  var Action := LowerCase(ParamStr(2));
  if (Action <> 'find') and (Action <> 'check') and (Action <> 'tone') then
    raise ETerms.Create('lumi phrases find [word] [--domain=name] [--tone=name] [--code] | check [file] | tone [name]');
  var Target := '';
  var Domain := '';
  var Tone := '';
  var AsCode := False;
  for var I := 3 to ParamCount do
    if ParamStr(I).StartsWith('--domain=') then
      Domain := Copy(ParamStr(I), 10, MaxInt)
    else if ParamStr(I).StartsWith('--tone=') then
      Tone := Copy(ParamStr(I), 8, MaxInt)
    else if ParamStr(I) = '--code' then
      AsCode := True
    else if not ParamStr(I).StartsWith('--') then
      Target := Trim(Target + ' ' + ParamStr(I));
  var Glossary := GlossaryOf(GetCurrentDir);

  if Action = 'tone' then
  begin
    if Target <> '' then
    begin
      if not IsPhraseTone(Target) then
        raise ETerms.CreateFmt('no such tone: %s (formal, friendly, brief)', [Target]);
      SetTone(if Assigned(Glossary) then Glossary.FileName else IncludeTrailingPathDelimiter(GetCurrentDir) + 'terms.ko.json',
        LowerCase(Target));
      Glossary := GlossaryOf(GetCurrentDir);
    end;
    PhrasesOutput := JsonObjectOf(['tone', if Assigned(Glossary) then Glossary.Tone else 'formal']);
    if not JsonOut then
      WriteLn(PhrasesOutput.S['tone']);
    Exit;
  end;

  if Action = 'check' then
  begin
    var Files: TArray<string> := nil;
    if Target <> '' then
      Files := [ExpandFileName(Target)]
    else if Assigned(Glossary) then
      Files := [Glossary.FileName]
    else
      for var Name in PhraseDomains do
        Files := Files + [LayerFile(Name)];
    var Count := 0;
    for var Name in Files do
    begin
      var Judged := GlossaryIn(Name);
      if Judged = nil then
        raise ETerms.CreateFmt('not found: %s', [Name]);
      for var Phrase in Judged.Phrases do
        if Phrase.Domain = '' then
          Inc(Count);
      for var Problem in Judged.PhraseProblems do
        AddDiag(Name, 0, 0, 'error', 'LUMI4103', Problem);
    end;
    PhrasesOutput := JsonObjectOf(['phrases', Count]);
    if not JsonOut then
      WriteLn(Format('%d phrases', [Count]));
    Exit;
  end;

  if (Tone <> '') and not IsPhraseTone(Tone) then
    raise ETerms.CreateFmt('no such tone: %s (formal, friendly, brief)', [Tone]);
  if Tone = '' then
    Tone := if Assigned(Glossary) then Glossary.Tone else 'formal';
  PhrasesOutput := JsonObjectOf(['tone', Tone]);
  var Items := PhrasesOutput.A['phrases'];
  for var Phrase in FindPhrases(PhrasesFor(Glossary), Target) do
  begin
    if (Domain <> '') and not SameText(Phrase.Domain, Domain) then
      Continue;
    var Binds: Boolean;
    var Code := PhraseCode(Phrase.Text(Tone), Binds);
    Items.Add(JsonObjectOf(['id', Phrase.Id, 'text', Phrase.Text(Tone), 'en', Phrase.English, 'kind', Phrase.Kind,
      'when', Phrase.Usage, 'domain', Phrase.Domain, 'code', Code]));
    if not JsonOut then
      WriteLn(Phrase.Id + '  ' + (if AsCode then Code else Phrase.Text(Tone)));
  end;
  if not JsonOut and (Items.Count = 0) then
    WriteLn('nothing for ' + Target);
end;

{ lumi terms fix [folder|file] [--changed] [--dry-run] }
procedure TermsFix(const AFiles: TArray<string>; const AFolder: string; AChangedOnly, ADryRun: Boolean);
begin
  var Done: TArray<Boolean>;
  var Unread: TArray<string>;
  var Fixes := FixTerms(AFiles, AFolder, AChangedOnly, ADryRun, Done, Unread);
  TermsOutput := JsonObjectOf(['dryRun', ADryRun]);
  var Changed := TermsOutput.A['changed'];
  var Left := TermsOutput.A['left'];
  for var I := 0 to High(Fixes) do
  begin
    var Fix := Fixes[I];
    var Item := JsonObjectOf(['file', Fix.FileName, 'line', Fix.Line, 'column', Fix.Column, 'old', Fix.OldText, 'new', Fix.NewText,
      'place', Fix.Place, 'text', Trim(Fix.NewLine)]);
    if Done[I] then
      Changed.Add(Item)
    else
    begin
      Item.A['reasons'] := JsonList(Fix.Reasons);
      Item.S['detail'] := Fix.Detail;
      Left.Add(Item);
    end;
    if not JsonOut then
      WriteLn(Format('%s(%d,%d) %s"%s" -> "%s"%s', [Fix.FileName, Fix.Line, Fix.Column, if Done[I] then '' else 'left: ', Fix.OldText,
        Fix.NewText, if Done[I] then '' else ' (' + string.Join(', ', Fix.Reasons) + (if Fix.Detail <> '' then ': ' + Fix.Detail else '') + ')']));
  end;
  for var Name in Unread do
    AddDiag(Name, 0, 0, 'warning', 'LUMI4100', 'not UTF-8: left as it is');
  if not JsonOut then
    WriteLn(Format(if ADryRun then '%d to change, %d left' else '%d changed, %d left', [Changed.Count, Left.Count]));
end;

{ lumi terms find <word> | check [folder|file] [--changed] [--reference] [--unused] | fix [folder|file] [--changed]
  [--dry-run] | ignore [word] [--in=phrase] [--remove] | set <word> [--en=] [--also=] [--avoid=] [--note=] [--remove] | import <file.tbx> }
function TermsCommand: Boolean;
begin
  Result := True;
  LumiGlossaryFile := ShippedGlossary;
  var WithUnused := False;
  var IsRemoved := False;
  var Within := '';
  var Action := LowerCase(ParamStr(2));
  var Target := '';
  var ChangedOnly := False;
  var WithReference := False;
  var IsDry := False;
  for var I := 3 to ParamCount do
    if ParamStr(I) = '--changed' then
      ChangedOnly := True
    else if ParamStr(I) = '--dry-run' then
      IsDry := True
    else if ParamStr(I) = '--reference' then
      WithReference := True
    else if ParamStr(I) = '--unused' then
      WithUnused := True
    else if ParamStr(I) = '--remove' then
      IsRemoved := True
    else if ParamStr(I).StartsWith('--in=') then
      Within := Copy(ParamStr(I), 6, MaxInt)
    else if not ParamStr(I).StartsWith('--') then
      Target := Trim(Target + ' ' + ParamStr(I));

  if (Action = 'find') and (Target <> '') then
    TermsFind(Target)
  else if (Action = 'import') and (Target <> '') then
  begin
    var Count := ImportReference(ExpandFileName(Target), ReferenceFileName);
    TermsOutput := JsonObjectOf(['terms', Count, 'file', ReferenceFileName]);
    if not JsonOut then
      WriteLn(Format('%d terms in %s', [Count, ReferenceFileName]));
  end
  else if Action = 'ignore' then
    TermsIgnore(Target, Within, IsRemoved)
  else if Action = 'set' then
    TermsSet(Target, IsRemoved)
  else if (Action = 'check') or (Action = 'fix') then
  begin
    Target := ExcludeTrailingPathDelimiter(ExpandFileName(if Target <> '' then Target else GetCurrentDir));
    var Files := autofree TStringList.Create;
    var Folder := Target;
    if FileExists(Target) then
    begin
      Files.Add(Target);
      Folder := ExtractFileDir(Target);
    end
    else if not DirectoryExists(Target) then
      raise Exception.Create('no such file or folder: ' + Target)
    else
    begin
      FindSources(Target, True, Files);
      FindFilesBelow(Target, '*.lang', Files);
      FindFilesBelow(Target, '*.form', Files);
      Files.Sort;
    end;
    if Action = 'fix' then
    begin
      TermsFix(Files.ToStringArray, Folder, ChangedOnly, IsDry);
      Exit;
    end;
    var Reference: TTermReference := nil;
    if WithReference then
    begin
      if not FileExists(ReferenceFileName) then
        raise Exception.Create('no reference list: lumi terms import <file.tbx> makes one');
      Reference := TTermReference.Create(ReferenceFileName);
    end;
    try
      var Texts := 0;
      var Glossaries: TArray<TGlossary>;
      for var Hit in CheckTerms(Files.ToStringArray, Folder, ShippedGlossary,
        ChangedOnly, Reference, Texts, Glossaries) do
        if Hit.IsReference then
          AddDiag(Hit.FileName, Hit.Line, Hit.Column, 'hint', 'LUMI4101', Format('%s is "%s" in the reference list%s',
            [Hit.Finding.English, Hit.Finding.Use, if Hit.Place <> '' then ' [' + Hit.Place + ']' else '']))
        else
          AddDiag(Hit.FileName, Hit.Line, Hit.Column, if Hit.Finding.Sure then 'error' else 'warning', 'LUMI4100',
            Hit.Finding.Message + (if Hit.Place <> '' then ' [' + Hit.Place + ']' else ''));
      if WithUnused then
        for var Glossary in Glossaries do
          for var Item in Glossary.Ignored do
            if not Item.Used then
              AddDiag(Glossary.FileName, 0, 0, 'hint', 'LUMI4102', Format('"%s" is ignored and was not to be found', [Item.Word]));
      TermsOutput := JsonObjectOf(['texts', Texts]);
    finally
      Reference.Free;
    end;
  end
  else
    raise Exception.Create('lumi terms find <word> | check [folder|file] [--changed] [--reference] [--unused] | ' +
      'fix [folder|file] [--changed] [--dry-run] | ' +
      'ignore [word] [--in=phrase] [--remove] | import <file.tbx>');
end;

{ ---- lumi uses: what the units use of each other (Insight.UnitGraph) ---- }

{ lumi uses [project folder | folder] [--why=Unit] [--check] [--dot [--out=file]]: units that use each other in a circle
  are warnings, errors with --check. ASilent: only what is printed is wanted (--dot) }
function UsesCommand(const AWhy: string; AAsDot: Boolean; out ASilent: Boolean): Boolean;
begin
  Result := True;
  ASilent := False;
  if not DirectoryExists(ProjectDir) then
    raise Exception.Create('no such folder: ' + ProjectDir);

  var Files: TStringArray := nil;
  if HasProjectFile(ExcludeTrailingPathDelimiter(ProjectDir)) then
  begin
    LoadProject;
    { asked for by name: shown though the project hides its build's warnings }
    ProjectHideWarnings := False;
    Files := ProjectSources;
  end
  else
  begin
    var Found := autofree TStringList.Create;
    FindSources(ProjectDir, True, Found);
    Found.Sort;
    Files := Found.ToStringArray;
  end;
  var Graph := UnitGraphOfFiles(Files);

  if AWhy <> '' then
  begin
    var Steps := WhyUnit(Graph, AWhy, [LibDir, LibDir + 'rtl\', LibDir + 'base\']);
    if Steps = nil then
    begin
      AddDiag(ProjectDir, 0, 0, 'error', 'LUMI0052', Format('nothing in the project leads to the unit %s', [AWhy]));
      Exit(False);
    end;
    UsesOutput := TJsonObject.Create;
    for var Step in Steps do
    begin
      UsesOutput.A['why'].Add(JsonObjectOf(['name', Step.Name, 'file', Step.FileName, 'line', Step.Line, 'implementation',
        Step.InImplementation]));
      if not JsonOut then
        WriteLn(Step.Name + (if Step.Line > 0 then Format('  %s(%d)%s', [Step.FileName, Step.Line,
          if Step.InImplementation then ' implementation' else '']) else ''));
    end;
    Exit;
  end;

  if AAsDot then
  begin
    if ClientFile <> '' then
      WriteUtf8(ExpandFileName(ClientFile), UnitGraphDot(Graph))
    else
      Write(UnitGraphDot(Graph));
    ASilent := True;
    Exit;
  end;

  UsesOutput := UnitGraphJson(Graph);
  if not JsonOut then
    Write(UnitGraphText(Graph));
  for var I := 0 to High(Graph.Groups) do
  begin
    var Cycle := Graph.ShortestCycle(I);
    var Use: TUnitUse;
    Graph.FindUse(Cycle[0], Cycle[1], Use);
    var Size := Length(Graph.Groups[I]);
    AddDiag(Graph.Units[Cycle[0]].FileName, Use.Line, Use.Column, if PackageCheck then 'error' else 'warning', 'LUMI0051',
      'units use each other in a circle: ' + CycleText(Graph, Cycle) +
      (if Size > Length(Cycle) then Format(' (%d units reach each other here)', [Size]) else ''));
  end;
end;

{ ---- lumi ci: a build server's file ---- }

{ lumi ci init [folder] [--force]: .github\workflows\lumi.yml for the projects in the folder and below, in the
  repository it is in. One there already is the user's: kept, unless --force }
function CiCommand: Boolean;
begin
  Result := False;
  var Folder := ExcludeTrailingPathDelimiter(ProjectDir);
  if not DirectoryExists(Folder) then
    raise Exception.Create('no such folder: ' + Folder);
  var Repository := RepositoryOf(Folder);
  var Workflow := WorkflowFileOf(Repository);
  if FileExists(Workflow) and not CiForce then
  begin
    AddDiag(Workflow, 0, 0, 'error', 'LUMI0090', ExtractFileName(Workflow) + ' is there already (--force writes over it)');
    Exit;
  end;

  var Projects: TArray<TCiProject> := nil;
  for var Found in CiProjectsIn(Folder, Repository) do
  begin
    var ProjectFolder := IncludeTrailingPathDelimiter(Repository) + Found.Folder.Replace('/', '\');
    { the server is not in the release a runner installs }
    if Found.Kind = cpService then
    begin
      AddDiag(ProjectFileFor(ProjectFolder), 0, 0, 'warning', 'LUMI0091',
        'a service is left out: its server is not on the runner');
      Continue;
    end;
    if Found.Signs and (Found.Kind = cpProgram) then
      AddDiag(ProjectFileFor(ProjectFolder), 0, 0, 'warning', 'LUMI0092',
        'built, not packaged: its installer is signed, and the certificate is not on the runner');
    Projects := Projects + [Found];
    Say('  ' + (if Found.Kind = cpTests then 'tests ' else 'build ') + Found.Folder);
  end;
  if Length(Projects) = 0 then
  begin
    AddDiag(Folder, 0, 0, 'error', 'LUMI0090', 'no project to build here (*' + ProjectFileExtension + ')');
    Exit;
  end;

  ForceDirectories(ExtractFilePath(Workflow));
  WriteUtf8(Workflow, WorkflowText(Projects, LumiVersion));
  OutputExe := Workflow;
  Say('  wrote ' + Workflow);
  Result := True;
end;

{ lumi ci run [folder] [--commit=<name>] [--fetch] [--only-new] [--sign] [--out=<folder>] [--keep=n] [--timeout=minutes]:
  a commit built, tested and packaged in a clone of its own (LumiCiRun) }
function CiRunCommand: Boolean;
begin
  CiOptions.Folder := ProjectDir;
  CiOptions.OutFolder := ClientFile;
  if TestTimeout > 0 then
    CiOptions.TimeoutMinutes := TestTimeout;
  CiOptions.LumiFile := ParamStr(0);
  CiOptions.LumiVersion := LumiVersion;
  CiOptions.HasServer := FileExists(RuntimeDir + 'lumiserver.exe');
  CiOptions.OnSay := procedure(AText: string)
    begin
      Say(AText);
    end;

  var Run: TCiRunResult;
  try
    Run := RunCi(CiOptions);
  except
    on E: ECiRun do
    begin
      AddDiag(ExcludeTrailingPathDelimiter(ProjectDir), 0, 0, 'error', 'LUMI0093', E.Message);
      Exit(False);
    end;
  end;
  OutputExe := Run.RunFolder + '\result.json';
  for var Warning in Run.Warnings do
    AddDiag(Run.RunFolder, 0, 0, 'warning', 'LUMI0096', Warning);
  Say('  ' + (if Run.IsOld then 'built before: ' else 'result ') + OutputExe);
  if not Run.IsOld then
    for var Step in Run.Steps do
      if not Step.Ok then
        AddDiag(Run.RunFolder + '\' + Step.Log, 0, 0, 'error', 'LUMI0094', Format('%s of %s: %s', [Step.Kind, Step.Project, Step.Message]));
  Result := Run.Ok;
end;


{ ---- lumi migrate: a Delphi project's forms as the platform's (LumiMigrate; docs\design\delphi-migrate.md) ---- }

{ lumidesign's answer (one JSON object) }
function AskDesignHost(const AArguments: array of string): TJsonObject;
begin
  var Output: string;
  RunTool(ExtractFilePath(ParamStr(0)) + 'lumidesign.exe', AArguments, GetCurrentDir, Output);
  var Start := Pos('{', Output);
  Result := if Start > 0 then ParseJsonObject(Copy(Output, Start, MaxInt)) else nil;
  if Result = nil then
    raise Exception.Create('lumidesign gave no answer: ' + Copy(Trim(Output), 1, 400));
end;

function GradeName(AGrade: TMigrateGrade): string;
begin
  Result := if AGrade = mgTodo then 'todo' else 'check';
end;

{ the names of the components on it, each between line ends }
function ComponentNames(AObject: TDfmObject): string;
begin
  Result := #10;
  for var Child in AObject.Children do
    Result := Result + LowerCase(Child.Name) + ComponentNames(Child);
end;

{ the notes by what they are about, the most frequent first }
function MigrateSummary(ANotes: TList<TMigrateNote>): TStringList;
begin
  Result := TStringList.Create;
  var Counts := autofree TDictionary<string, Integer>.Create;
  for var Item in ANotes do
  begin
    var Key := GradeName(Item.Grade) + #9 + Item.Subject + ': ' + Item.Text;
    var Count := 0;
    Counts.TryGetValue(Key, Count);
    Counts.AddOrSetValue(Key, Count + 1);
  end;
  for var Pair in Counts do
    { todo before check }
    Result.Add(Format('%s%.6d'#9'%s', [if Pair.Key.StartsWith('todo') then '1' else '0', Pair.Value, Pair.Key]));
  Result.Sort;
  for var I := 0 to Result.Count div 2 - 1 do
    Result.Exchange(I, Result.Count - 1 - I);
end;

{ bin\data\migrate, in a checkout the source's }
function MigrateData(const AName: string): string;
begin
  if Assigned(MigrateExtension) then
  begin
    Result := MigrateExtension.DataFile(AName);
    if Result <> '' then
      Exit;
  end;
  Result := PlatformDir + 'source\ide\data\migrate\' + AName;
  if not FileExists(Result) then
    Result := ExtractFilePath(ParamStr(0)) + 'data\migrate\' + AName;
end;

function ReadMigrateRules: TJsonObject;
begin
  Result := ReadJsonFile(MigrateData('vcl.json'));
  if Assigned(MigrateExtension) then
    MigrateExtension.AddRules(Result);
end;

{ the rules and the schema with classes of Delphi's that go into the project as a unit (AOwn: an entry of "own") }
procedure UseOwnUnit(ARules, ASchema, AOwn: TJsonObject);
begin
  var UnitName := AOwn.S['unit'];
  for var I := 0 to AOwn.A['types'].Count - 1 do
  begin
    OwnUnitTypes.AddOrSetValue(LowerCase(AOwn.A['types'].S[I]), UnitName);
    ARules.O['types'].Remove(AOwn.A['types'].S[I]);
  end;
  for var I := 0 to AOwn.A['classes'].Count - 1 do
  begin
    var Name := AOwn.A['classes'].S[I];
    OwnUnitTypes.AddOrSetValue(LowerCase(Name), UnitName);
    { no rule, and no pattern that fits its name }
    ARules.O['classes'].O[Name] := JsonObjectOf(['own', True]);
    ARules.O['props'].O[Name] := AOwn.O['props'].Clone;
    { the properties of the platform's class it is on, all or those of "keep", and its own }
    var Item := ASchema.O['classes'].O[AOwn.S['base']].Clone;
    var Added := AOwn.A['schema'];
    for var J := Item.A['props'].Count - 1 downto 0 do
    begin
      var Property_ := Item.A['props'].O[J].S['name'];
      var Stays := AOwn.A['keep'].Count = 0;
      for var K := 0 to AOwn.A['keep'].Count - 1 do
        Stays := Stays or SameText(AOwn.A['keep'].S[K], Property_);
      for var K := 0 to Added.Count - 1 do
        Stays := Stays and not SameText(Added.O[K].S['name'], Property_);
      if not Stays then
        Item.A['props'].Delete(J);
    end;
    for var K := 0 to Added.Count - 1 do
      Item.A['props'].Add(Added.O[K].Clone);
    ASchema.O['classes'].O[Name] := Item;
  end;
  { members it gives to a class that is not its own (a class helper): 'picture.metafile' }
  for var I := 0 to AOwn.A['helps'].Count - 1 do
    OwnUnitTypes.AddOrSetValue(AOwn.A['helps'].S[I], UnitName);
  var Aliases := AOwn.O['aliases'];
  for var I := 0 to Aliases.Count - 1 do
  begin
    OwnUnitTypes.AddOrSetValue(LowerCase(Aliases.Names[I]), UnitName);
    ARules.O['classes'].O[Aliases.Names[I]] := JsonObjectOf(['to', Aliases.S[Aliases.Names[I]]]);
    { what the platform's class of that name lacks, the unit's has }
    ARules.O['props'].Remove(Aliases.Names[I]);
  end;
  for var I := 0 to AOwn.A['for'].Count - 1 do
    ARules.O['units'].O['instead'].S[AOwn.A['for'].S[I]] := UnitName;
  { units that only stood beside those }
  for var I := 0 to AOwn.A['drop'].Count - 1 do
    ARules.O['units'].O['gone'].S[AOwn.A['drop'].S[I]] := 'drop';
end;

{ the unit in the project, and compiled for the questions that follow }
procedure WriteOwnUnit(const ATarget, AUnit: string);
begin
  var FileName := IncludeTrailingPathDelimiter(ATarget) + AUnit + '.pas';
  ForceDirectories(ExtractFilePath(FileName));
  TFile.Copy(MigrateData(AUnit + '.pas'), FileName);
  if OwnUnitsFolder = '' then
    OwnUnitsFolder := TPath.Combine(TPath.GetTempPath, 'lumi-own-' + IntToStr(GetCurrentProcessId)) + '\';
  ForceDirectories(OwnUnitsFolder);
  var Output: string;
  { -Ur: nobody compiles it again }
  if RunTool(Compiler, ['-n', '@' + LibDir + 'static.cfg', '@' + PlatformDir + 'platform.cfg', '-Ur', '-Cn', '-vq', '-Fu' + LibDir,
    '-FE' + OwnUnitsFolder, '-FU' + OwnUnitsFolder, FileName], OwnUnitsFolder, Output) <> 0 then
    raise Exception.Create(AUnit + '.pas does not compile: ' + Output);
end;

{ what a compiler's command line needs to see them }
function OwnUnitsPath: TArray<string>;
begin
  Result := if OwnUnitsFolder <> '' then ['-Fu' + OwnUnitsFolder] else nil;
end;

{ lumi migrate --list: the whole table as Markdown }
procedure ListCounterparts;
const
  States: array[0..4] of array[0..1] of string = (('same', 'automatic'), ('renamed', 'automatic'), ('by hand', 'by hand'), ('none', 'none'), ('dropped', 'not needed'));
begin
  var Rules := autofree ReadMigrateRules;
  var Schema := autofree AskDesignHost(['schema']);
  var Resolver := autofree TMigrateRules.Create(Rules, Schema, nil);
  var Palette := Rules.O['palette'];
  for var I := 0 to Palette.Count - 1 do
  begin
    WriteLn('## ', Palette.Names[I]);
    WriteLn;
    WriteLn('| Delphi | lumi | | |');
    WriteLn('|---|---|---|---|');
    var Names := Palette.A[Palette.Names[I]];
    for var J := 0 to Names.Count - 1 do
    begin
      var Found := Resolver.Resolve(Names.S[J]);
      var State := Found.State;
      for var K := 0 to High(States) do
        if States[K][0] = State then
          State := States[K][1];
      var Target := if Found.Known and (State = 'automatic') then Found.Name else if Assigned(Found.Rule) then Found.Rule.S['use'] else '';
      var Text := if Assigned(Found.Rule) then Found.Rule.S['report'] + Found.Rule.S['check'] else '';
      WriteLn('| ', Names.S[J], ' | ', Target, ' | ', State, ' | ', Text, ' |');
    end;
    WriteLn;
  end;
end;

{ lumi migrate <.dproj | .dfm | folder> --out=<new folder> [--check] [--adapters] [--codepage=n]: the forms, then the
  units and the programs of a folder. Nothing in the
  source is touched. True: done; ATodo: something is left to a person }
const
  AdaptersUnit = 'Adapters';

{ which of two units with one name an application wants: the lower }
function UnitRank(const AUnit: string): Integer;
begin
  if AUnit.StartsWith('Win32.') then
    Exit(5);
  if AUnit.StartsWith('Vcl.Base.') then
    Exit(3);
  { a name Delphi has too means Delphi's: TListItem is a list view's, TWindowState a form's, TMatch the one of
    RegularExpressions, TBevelKind a control's }
  for var Second in ['System.Settings', 'System.AnsiStrings', 'Vcl.ListBox', 'Vcl.DropDownButton',
    'Vcl.FormContainer', 'Vcl.Bevel', 'Vcl.TabStyleRenderer', 'Vcl.GridDataBinder'] do
    if SameText(AUnit, Second) then
      Exit(2);
  Result := if AUnit.StartsWith('Vcl.') or AUnit.StartsWith('System.') or AUnit.StartsWith('Data.') then 1 else 4;
end;

{ a unit of the platform's, compiled: the RTL's have a folder of their own }
function IsCompiledUnit(const AUnit: string): Boolean;
begin
  Result := FileExists(LibDir + AUnit + '.ppu') or FileExists(LibDir + 'rtl\' + AUnit + '.ppu');
end;

{ the platform's unit that declares AType, without a project's own (they are Delphi's here); '' none }
function PlatformUnitOf(const AType: string): string;
begin
  if Assigned(OwnUnitTypes) and OwnUnitTypes.TryGetValue(LowerCase(AType), Result) then
    Exit;
  if not Assigned(Symbols) then
  begin
    { without it every type would be one nobody knows }
    if not FileExists(LibDir + 'symbols.txt') then
      raise Exception.Create('adapters need the platform''s index, ' + LibDir + 'symbols.txt: run lumi lib');
    Symbols := TStringList.Create;
    Symbols.LoadFromFile(LibDir + 'symbols.txt', TEncoding.UTF8);
    Symbols.Sorted := True;
  end;
  Result := '';
  var Key := UpperCase(AType) + #9;
  var At := 0;
  Symbols.Find(Key, At);
  while (At < Symbols.Count) and Symbols[At].StartsWith(Key) do
  begin
    var Name := Copy(Symbols[At], Length(Key) + 1, MaxInt);
    { the index has a unit by its short name as well }
    if (Pos('.', Name) = 0) and IsCompiledUnit('System.' + Name) then
      Name := 'System.' + Name;
    { what an application uses before what that is made of; the Windows API has many of the names too }
    if (Result = '') or (UnitRank(Name) < UnitRank(Result)) then
      Result := Name;
    Inc(At);
  end;
end;

{ what the compiler says of a program that uses AUnits (in AFolder); its errors are the answers }
function AskCompiler(const AFolder: string; const AUnits: TArray<string>): TArray<string>;
begin
  var Main := AFolder + 'LumiAsk.pas';
  WriteUtf8(Main, 'program LumiAsk;'#10'uses ' + string.Join(', ', AUnits) + ';'#10'begin'#10'end.'#10);
  var Output: string;
  RunTool(Compiler, ['-n', '@' + LibDir + 'static.cfg', '@' + PlatformDir + 'platform.cfg',
    '-Cn', '-vnq', '-Se1000000', '-Fu' + LibDir] + OwnUnitsPath + ['-Fu' + AFolder, '-FE' + AFolder, '-FU' + AFolder, Main], AFolder, Output);
  Result := Output.Split([#10]);
  { a unit that cannot be read answers nothing }
  for var Line in Result do
    if (Pos('Fatal:', Line) > 0) and (Pos('There were', Line) = 0) and (Pos('aborted', Line) = 0) then
      raise Exception.Create('the compiler could not look at the units: ' + Trim(Line));
end;

{ the units of a project after its forms: read, asked about, written. AFacts: the forms by class }
procedure MigrateUnits(const ASource, ATarget: string; ARules: TJsonObject; AResolver: TMigrateRules; AFacts: TDictionary<string, TFormFacts>;
  AUnits, APrograms: TStrings; ALibrary: TStrings; ABrought: TList<TMigrateUnit>; ANotes: TList<TMigrateNote>; const AAdaptersUnit: string; out AWritten: Integer);
begin
  AWritten := 0;
  var Context := autofree TUnitContext.Create;
  Context.Rules := ARules;
  Context.Resolver := AResolver;
  Context.Forms := AFacts;
  Context.AdaptersUnit := AAdaptersUnit;
  Context.IsBrought := Assigned(ABrought);
  var Folders := autofree TStringList.Create;
  for var FileName in AUnits do
    if Folders.IndexOf(ExtractFilePath(FileName)) < 0 then
      Folders.Add(ExtractFilePath(FileName));
  Context.FindFile := function(const AName, AUnitFile: string): string
    begin
      Result := ExpandFileName(ExtractFilePath(AUnitFile) + AName);
      if FileExists(Result) then
        Exit;
      for var Folder in Folders do
        if FileExists(Folder + ExtractFileName(AName)) then
          Exit(Folder + ExtractFileName(AName));
      Result := '';
    end;
  Context.ReadText := function(const AFileName: string): string
    begin
      Result := ReadSourceText(AFileName, MigrateCodePage);
    end;
  Context.IsPlatformUnit := function(const AName: string): Boolean
    begin
      Result := IsCompiledUnit(AName);
    end;
  { the class a form file takes is the registered one: its unit }
  var Registered := autofree TDictionary<string, string>.Create;
  var Palette := autofree AskDesignHost(['palette', '--json']);
  for var I := 0 to Palette.A['components'].Count - 1 do
  begin
    var Component := Palette.A['components'].O[I];
    Registered.AddOrSetValue(LowerCase(Component.S['class']), Component.S['unit']);
    { the types of the enumerations: the palette has the names, the schema the values }
    var Spelled: string;
    var Schema := AResolver.SchemaOf(Component.S['class'], Spelled);
    if Assigned(Schema) then
      for var J := 0 to Component.A['properties'].Count - 1 do
        for var K := 0 to Schema.A['props'].Count - 1 do
          if (Schema.A['props'].O[K].S['kind'] = 'enum') and SameText(Schema.A['props'].O[K].S['name'], Component.A['properties'].O[J].S['name']) and
            (AResolver.Adapters.PlatformEnums.IndexOfName(Component.A['properties'].O[J].S['type']) < 0) then
          begin
            var Values := ',';
            for var L := 0 to Schema.A['props'].O[K].A['values'].Count - 1 do
              Values := Values + LowerCase(Schema.A['props'].O[K].A['values'].S[L]) + ',';
            AResolver.Adapters.PlatformEnums.Add(Component.A['properties'].O[J].S['type'] + '=' + Values);
          end;
  end;
  Context.UnitOf := function(const AType: string): string
    begin
      { what the project has of its own from now on goes before a class of the platform's with that name }
      if (Assigned(OwnUnitTypes) and OwnUnitTypes.ContainsKey(LowerCase(AType))) or not Registered.TryGetValue(LowerCase(AType), Result) then
        Result := PlatformUnitOf(AType);
      { the parts of a unit are its own affair: only what an application uses }
      if (Result <> '') and not (Result.StartsWith('Vcl.') or (Assigned(OwnUnitTypes) and OwnUnitTypes.ContainsKey(LowerCase(AType))) or Result.StartsWith('Data.') or Result.StartsWith('System.') or Registered.ContainsKey(LowerCase(AType))) then
        Result := '';
    end;

  { a type's name and the values of its enumeration }
  for var Kind in AResolver.Adapters.DelphiTypes.Keys do
  begin
    Context.TypeOfName.AddOrSetValue(Kind, Kind);
    for var Part in AResolver.Adapters.DelphiTypes[Kind].Split([#10]) do
      if Pos('= (', Part) > 0 then
        for var Value in Part.Split(['(', ')'])[1].Split([',']) do
          Context.TypeOfName.AddOrSetValue(LowerCase(Trim(Value)), Kind);
  end;
  for var FileName in AUnits do
    Context.ProjectUnits.Add(LowerCase(ChangeFileExt(ExtractFileName(FileName), '')));
  for var FileName in ALibrary do
    Context.LibraryUnits.Add(LowerCase(ChangeFileExt(ExtractFileName(FileName), '')));
  for var FileName in Concat(AUnits.ToStringArray, ALibrary.ToStringArray) do
  begin
    var Declared := autofree TStringList.Create;
    IndexInterface(ReadSourceText(FileName, MigrateCodePage), '', Declared);
    for var Line in Declared do
    begin
      var Name := LowerCase(Line.Split([#9])[0]);
      Context.ProjectNames.Add(Name);
      Context.DeclaredIn.AddOrSetValue(Name + '|' + LowerCase(ChangeFileExt(ExtractFileName(FileName), '')), True);
    end;
  end;

  var Migrations := autofree TObjectList<TUnitMigration>.Create(True);
  var Targets: TArray<string> := nil;
  { the library's units in use go behind the project's }
  var Sources := autofree TStringList.Create;
  Sources.AddStrings(AUnits);
  if Assigned(ABrought) then
    for var Item in ABrought do
    begin
      Sources.Add(Item.Source);
      if Folders.IndexOf(ExtractFilePath(Item.Source)) < 0 then
        Folders.Add(ExtractFilePath(Item.Source));
    end;
  for var Index := 0 to Sources.Count - 1 do
  begin
    var FileName := Sources[Index];
    if Index >= AUnits.Count then
    begin
      Migrations.Add(TUnitMigration.Create(Context, ReadSourceText(FileName, MigrateCodePage), FileName, ABrought[Index - AUnits.Count].Target));
      Targets := Targets + [ABrought[Index - AUnits.Count].Target];
      Continue;
    end;
    var Place := IncludeTrailingPathDelimiter(ATarget) + ExtractRelativePath(IncludeTrailingPathDelimiter(ASource), FileName);
    var IsApart: Boolean;
    if SameText(ExtractFileExt(Place), '.dpr') then
      Place := ProgramPlace(ASource, ATarget, FileName, APrograms, IsApart);
    Migrations.Add(TUnitMigration.Create(Context, ReadSourceText(FileName, MigrateCodePage), FileName, Place));
    Targets := Targets + [Place];
  end;

  { the questions, one program of units: which members a class has, which names a unit's uses show }
  var Folder := TPath.Combine(TPath.GetTempPath, 'lumi-ask-' + IntToStr(GetCurrentProcessId)) + '\';
  ForceDirectories(Folder);
  try
    { the members: a line of a call for each, and the lines with an error }
    var Members: TArray<TMemberQuestion> := nil;
    var Bases := autofree TStringList.Create;
    for var Question in Context.Questions.Values do
      if Bases.IndexOf(Question.Base) < 0 then
        Bases.Add(Question.Base);
    if Bases.Count > 0 then
    begin
      var Homes := autofree TStringList.Create;
      { class helpers in them give the controls much of what Delphi's have, as in the units that use them }
      Homes.AddStrings(['Vcl.Controls', 'Vcl.Forms']);
      var Bodies := '';
      { by the line: the question }
      var Lines := autofree TDictionary<Integer, TMemberQuestion>.Create;
      var Line := 5;
      for var Index := 0 to Bases.Count - 1 do
      begin
        var Home := if SameText(Bases[Index], 'TComponent') then 'System.Classes' else Context.UnitOf(Bases[Index]);
        if (Home <> '') and (Homes.IndexOf(Home) < 0) then
          Homes.Add(Home);
        { with its unit: another of these units may have a class of that name }
        Bodies := Bodies + Format('procedure Ask%d(A: %s; V: Variant); begin'#10, [Index, (if Home <> '' then Home + '.' else '') + Bases[Index]]);
        Inc(Line);
        for var Question in Context.Questions.Values do
          if SameText(Question.Base, Bases[Index]) then
          begin
            Question.Exists := True;
            Lines.Add(Line, Question);
            var Call := '';
            for var I := 1 to Question.Count do
              Call := Call + (if I > 1 then ', ' else '') + 'V';
            Bodies := Bodies + 'A.' + Question.Member + (if Question.Count > 0 then '(' + Call + ')' else '') + ';'#10;
            Inc(Line);
          end;
        Bodies := Bodies + 'end;'#10;
        Inc(Line);
      end;
      WriteUtf8(Folder + 'AskMembers.pas', 'unit AskMembers;'#10'interface'#10'uses ' + string.Join(', ', Homes.ToStringArray) + ';'#10'implementation'#10 + Bodies + 'end.'#10);
      for var Answer in AskCompiler(Folder, ['AskMembers']) do
      begin
        { no such member; the wrong number of parameters }
        var IsAbsent := Pos('(5038)', Answer) > 0;
        if not IsAbsent and (Pos('(3026)', Answer) = 0) then
          Continue;
        var Question: TMemberQuestion;
        if (Pos('AskMembers.pas(', Answer) > 0) and Lines.TryGetValue(StrToIntDef(Answer.Split(['('])[1].Split([','])[0], 0), Question) then
        begin
          { an event that is set, a method that is named: not a call }
          if not IsAbsent and (Question.Count < 0) then
            Continue;
          Question.Exists := False;
          Question.IsOther := not IsAbsent;
        end;
      end;
    end;

    WriteUtf8(Folder + 'AskBases.pas', 'unit AskBases;'#10'interface'#10'uses System.Classes, Vcl.Forms, Vcl.Frame;'#10'type'#10 +
      '  TAskForm = class(TForm) end;'#10'  TAskFrame = class(TFrame) end;'#10'  TAskDataModule = class(TDataModule) end;'#10'implementation'#10'end.'#10);

    { the names: a unit with the uses of each, and a note for each name it sees }
    var Asked: TArray<string> := nil;
    var Number := 0;
    var Firsts: TArray<Integer> := nil;
    for var Index := 0 to Migrations.Count - 1 do
    begin
      Firsts := Firsts + [Number];
      var Item := Migrations[Index];
      { a form's own members are seen in its methods; the unit of its class, only when the unit itself uses it }
      var Used := autofree TStringList.Create;
      Used.Add('System.Classes');
      for var Name in Item.PlatformUses do
        if Used.IndexOf(Name) < 0 then
          Used.Add(Name);
      if Item.FormBase <> '' then
        Used.Add('AskBases');
      var Text := Format('unit AskNames%d;'#10'interface'#10'uses ', [Index]) + string.Join(', ', Used.ToStringArray);
      Text := Text + ';'#10 + (if Item.FormBase <> '' then Format('type TAsk = class(%s) procedure Ask; end;'#10, ['TAsk' + Copy(Item.FormBase, 2, MaxInt)]) else '') + 'implementation'#10 +
        (if Item.FormBase <> '' then 'procedure TAsk.Ask; begin'#10 else '');
      for var Name in Item.Names do
      begin
        Text := Text + Format('{$if declared(%s)}{$message note ''lumi#%d''}{$ifend}'#10, [Name, Number]);
        Inc(Number);
      end;
      WriteUtf8(Folder + Format('AskNames%d.pas', [Index]), Text + (if Item.FormBase <> '' then 'end;'#10 else '') + 'end.'#10);
      Asked := Asked + [Format('AskNames%d', [Index])];
    end;
    if Length(Asked) > 0 then
    begin
      var Seen := autofree TDictionary<Integer, Boolean>.Create;
      for var Answer in AskCompiler(Folder, Asked) do
      begin
        var At := Pos('lumi#', Answer);
        var Which: Integer;
        if (At > 0) and TryStrToInt(Trim(Copy(Answer, At + 5, MaxInt)), Which) then
          Seen.AddOrSetValue(Which, True)
        else if Pos('Error:', Answer) > 0 then
          raise Exception.Create('the compiler could not look at the units: ' + Trim(Answer));
      end;
      for var Index := 0 to Migrations.Count - 1 do
        for var I := 0 to Migrations[Index].Names.Count - 1 do
          if not Seen.ContainsKey(Firsts[Index] + I) then
            Migrations[Index].Missing.Add(Migrations[Index].Names[I]);
    end;
  finally
    TDirectory.Delete(Folder, True);
  end;

  for var Index := 0 to Migrations.Count - 1 do
  begin
    ForceDirectories(ExtractFilePath(Targets[Index]));
    WriteUtf8(Targets[Index], AsDelphi(DropModes(EscapeWords(Migrations[Index].Finish))));
    if Index < AUnits.Count then
    begin
      ANotes.AddRange(Migrations[Index].Notes);
      Inc(AWritten);
    end
    else
    begin
      var Item := ABrought[Index - AUnits.Count];
      Item.NeededBy := Migrations[Index].UsesInterface;
      Item.NeededInside := Migrations[Index].UsesImplementation;
    end;
  end;
  { what the units include and link, at its place; one from outside of the project stays there }
  for var FileName in Context.Files do
  begin
    var Relative := ExtractRelativePath(IncludeTrailingPathDelimiter(ASource), FileName);
    { a library's: beside its units }
    if Assigned(ABrought) and (Relative.StartsWith('..') or (ExtractFileDrive(Relative) <> '')) then
      Relative := 'lib\' + ExtractFileName(FileName);
    if Relative.StartsWith('..') or (ExtractFileDrive(Relative) <> '') then
    begin
      var Outside := Default(TMigrateNote);
      Outside.Source := FileName;
      Outside.Subject := ExtractFileName(FileName);
      Outside.Text := 'a file outside of the project: bring it along';
      ANotes.Add(Outside);
      Continue;
    end;
    var Place := IncludeTrailingPathDelimiter(ATarget) + Relative;
    ForceDirectories(ExtractFilePath(Place));
    if SameText(ExtractFileExt(FileName), '.inc') then
      WriteUtf8(Place, IncludeAsDelphi(ReadSourceText(FileName, MigrateCodePage)))
    { a part of a unit under a unit's name; the units themselves are there }
    else if SameText(ExtractFileExt(FileName), '.pas') then
    begin
      if not FileExists(Place) then
        WriteUtf8(Place, ReadSourceText(FileName, MigrateCodePage));
    end
    else
      TFile.Copy(FileName, Place, True);
  end;
end;

{ the icon Delphi keeps in a program's .res (MAINICON, else the first one) as an .ico file; False: there is none }
function IconOutOfRes(const ARes, AIcon: string): Boolean;
begin
  Result := False;
  if not FileExists(ARes) then
    Exit;
  var Bytes := TFile.ReadAllBytes(ARes);
  var NumberAt := function(AAt, ASize: Integer): Integer
    begin
      Result := 0;
      if (AAt >= 0) and (AAt + ASize <= Length(Bytes)) then
        for var I := ASize - 1 downto 0 do
          Result := (Result shl 8) or Bytes[AAt + I];
    end;
  { the pictures by their number: where and how long; the icon: which of them }
  var Pictures := autofree TDictionary<Integer, Integer>.Create;
  var Sizes := autofree TDictionary<Integer, Integer>.Create;
  var Group := -1;
  var IsMain := False;
  var At := 0;
  while At + 32 <= Length(Bytes) do
  begin
    var Size := NumberAt(At, 4);
    var Head := NumberAt(At + 4, 4);
    if (Size < 0) or (Head < 32) or (Head > Length(Bytes) - At) or (Size > Length(Bytes) - At - Head) then
      Break;
    { a type and a name that are numbers: $FFFF and the number; else a text }
    if NumberAt(At + 8, 2) = $FFFF then
    begin
      var Kind := NumberAt(At + 10, 2);
      var IsNumber := NumberAt(At + 12, 2) = $FFFF;
      if (Kind = 3) and IsNumber then
      begin
        Pictures.AddOrSetValue(NumberAt(At + 14, 2), At + Head);
        Sizes.AddOrSetValue(NumberAt(At + 14, 2), Size);
      end
      else if (Kind = 14) and not IsMain then
      begin
        var Name := '';
        if not IsNumber then
          for var I := 0 to 7 do
            Name := Name + Char(NumberAt(At + 12 + I * 2, 2));
        IsMain := SameText(Name, 'MAINICON');
        if IsMain or (Group < 0) then
          Group := At + Head;
      end;
    end;
    At := (At + Head + Size + 3) and not 3;
  end;
  if Group < 0 then
    Exit;
  var Count := NumberAt(Group + 4, 2);
  var Icon := autofree TMemoryStream.Create;
  var PutNumber := procedure(AValue, ASize: Integer)
    begin
      Icon.WriteBuffer(AValue, ASize);
    end;
  PutNumber(0, 2);
  PutNumber(1, 2);
  PutNumber(Count, 2);
  var Place := 6 + Count * 16;
  for var I := 0 to Count - 1 do
  begin
    var Which := NumberAt(Group + 6 + I * 14 + 12, 2);
    if not Pictures.ContainsKey(Which) then
      Exit;
    Icon.WriteBuffer(Bytes[Group + 6 + I * 14], 8);
    PutNumber(Sizes[Which], 4);
    PutNumber(Place, 4);
    Inc(Place, Sizes[Which]);
  end;
  for var I := 0 to Count - 1 do
  begin
    var Which := NumberAt(Group + 6 + I * 14 + 12, 2);
    Icon.WriteBuffer(Bytes[Pictures[Which]], Sizes[Which]);
  end;
  if Count = 0 then
    Exit;
  Icon.SaveToFile(AIcon);
  Result := True;
end;

{ a program has an icon: the one its settings name, the one in its .res, or the one every new project gets
  (default.ico beside this program). AFolder: where its project file will be. What is there to say: '' nothing }
function GiveIcon(AJson: TJsonObject; const AProgram, AFolder: string): string;
begin
  Result := '';
  var Name := ChangeFileExt(ExtractFileName(AProgram), '.ico');
  var Named := AJson.S['icon'];
  if Named <> '' then
  begin
    var Source := if ExtractFileDrive(Named) <> '' then Named else ExpandFileName(ExtractFilePath(AProgram) + Named);
    if FileExists(Source) then
    begin
      var Place := ExpandFileName(AFolder + ExtractFileName(Named));
      if SameText(ExpandFileName(AFolder + Named), Source) then
        Exit;
      if not FileExists(Place) then
        TFile.Copy(Source, Place);
      AJson.S['icon'] := ExtractFileName(Named);
      Exit;
    end;
  end
  else
  begin
    var Text := if FileExists(AProgram) then ReadSourceText(AProgram, MigrateCodePage) else '';
    if SameText(AJson.S['appType'], 'console') or TRegEx.IsMatch(Text, '\{\$APPTYPE\s+CONSOLE\s*\}', [roIgnoreCase]) or
      TRegEx.IsMatch(Text, '^\s*(library|package)\s+[\w.]+\s*;', [roIgnoreCase, roMultiLine]) or not SameText(ExtractFileExt(AProgram), '.dpr') then
    begin
      AJson.Remove('icon');
      Exit;
    end;
  end;
  AJson.Remove('icon');
  var Place := AFolder + Name;
  var Common := ExtractFilePath(ParamStr(0)) + 'default.ico';
  var From := 'an icon that is there already, ' + Name;
  if not FileExists(Place) then
    if IconOutOfRes(ChangeFileExt(AProgram, '.res'), Place) then
      From := 'the one in its .res'
    else if FileExists(Common) then
    begin
      TFile.Copy(Common, Place);
      From := 'the one a new project gets';
    end;
  if FileExists(Place) then
    AJson.S['icon'] := Name
  else
    From := 'none';
  if Named <> '' then
    Result := Format('its icon %s is not there: %s in its place', [Named, From]);
end;

{ a project file for each program: Delphi's settings, or the folders its uses clause names }
procedure MigrateProjects(const ASource, ATarget: string; APrograms: TStrings; AAdapters, ALibrary: Boolean; ANotes: TList<TMigrateNote>);
begin
  for var FileName in APrograms do
  begin
    var Project := ChangeFileExt(FileName, '.dproj');
    var Json: TJsonObject;
    if FileExists(Project) then
    begin
      var Warnings: TStringArray;
      Json := ParseJsonObject(DprojToLumiJson(Project, Warnings));
      for var Warning in Warnings do
      begin
        var Left := Default(TMigrateNote);
        Left.Source := Project;
        Left.Subject := '.dproj';
        Left.Text := Warning;
        ANotes.Add(Left);
      end;
    end
    else
    begin
      Json := JsonObjectOf(['main', '']);
      Json.A['paths'].Add('.');
      for var Place in UnitFilesIn(ReadSourceText(FileName, MigrateCodePage)) do
      begin
        var Folder := ExcludeTrailingPathDelimiter(ExtractFilePath(Place)).Replace('\', '/');
        var Known := Folder = '';
        for var I := 0 to Json.A['paths'].Count - 1 do
          Known := Known or SameText(Json.A['paths'].S[I], Folder);
        if not Known then
          Json.A['paths'].Add(Folder);
      end;
    end;
    var IsApart: Boolean;
    var Main := ProgramPlace(ASource, ATarget, FileName, APrograms, IsApart);
    var ProjectFile := ChangeFileExt(Main, '.lumiproj');
    Json.S['main'] := ExtractFileName(Main);
    { from the program's own folder }
    if IsApart then
    begin
      for var I := 0 to Json.A['paths'].Count - 1 do
      begin
        var Folder := Json.A['paths'].S[I];
        if ExtractFileDrive(Folder) = '' then
          Json.A['paths'].S[I] := if Folder = '.' then '..' else '../' + Folder;
      end;
      if Json.A['paths'].Count = 0 then
        Json.A['paths'].Add('..');
    end;
    if AAdapters then
    begin
      var Up := ExcludeTrailingPathDelimiter(ExtractRelativePath(ExtractFilePath(ProjectFile), IncludeTrailingPathDelimiter(ATarget))).Replace('\', '/');
      var Known := (Up = '') or (Up = '.');
      for var I := 0 to Json.A['paths'].Count - 1 do
        Known := Known or SameText(Json.A['paths'].S[I], Up);
      if not Known then
        Json.A['paths'].Add(Up);
    end;
    if ALibrary then
      Json.A['paths'].Add(ExtractRelativePath(ExtractFilePath(ProjectFile), IncludeTrailingPathDelimiter(ATarget)).Replace('\', '/') + 'lib');
    ForceDirectories(ExtractFilePath(ProjectFile));
    var Icon := GiveIcon(Json, FileName, ExtractFilePath(ProjectFile));
    if Icon <> '' then
    begin
      var Left := Default(TMigrateNote);
      Left.Source := Project;
      Left.Subject := '.dproj';
      Left.Text := Icon;
      ANotes.Add(Left);
    end;
    WriteUtf8(ProjectFile, Json.ToJSON(False));
    Json.Free;
  end;
end;

{ a package: what it contains and what those use. Its units are written by now, a library's and the stand-ins as well }
procedure MigratePackages(const ASource, ATarget: string; APackages, APrograms, AProjects: TStrings; ANotes: TList<TMigrateNote>; out AShared: Integer);

  procedure Tell(const APackage, APlace, ASubject, AText: string; AGrade: TMigrateGrade);
  begin
    var Left := Default(TMigrateNote);
    Left.Grade := AGrade;
    Left.Source := APackage;
    Left.Target := APlace;
    Left.Subject := ASubject;
    Left.Text := AText;
    ANotes.Add(Left);
  end;

begin
  AShared := 0;
  if APackages.Count = 0 then
    Exit;
  { the units there are, and the platform's: by name, the file and the package }
  var Files := autofree TStringList.Create;
  FindDelphiFiles(ATarget, '.pas', Files);
  Files.Sort;
  { of two with one name the one further up: the other is a copy somebody kept in a folder }
  var Places := autofree TDictionary<string, string>.Create;
  for var FileName in Files do
  begin
    var Name := LowerCase(ChangeFileExt(ExtractFileName(FileName), ''));
    var Other: string;
    if not Places.TryGetValue(Name, Other) or (Length(FileName.Split(['\'])) < Length(Other.Split(['\']))) then
      Places.AddOrSetValue(Name, FileName);
  end;
  var Homes := autofree TDictionary<string, string>.Create;
  for var Folder in ['rtl', 'data', 'net', 'ai', 'report', 'vcl'] do
    for var FileName in TDirectory.GetFiles(PlatformDir + 'source\' + Folder, '*.fpk') do
    begin
      var Name := ChangeFileExt(ExtractFileName(FileName), '');
      if not Name.StartsWith('dcl') then
        for var UnitName in PackageUnits(FileName) do
          Homes.TryAdd(LowerCase(UnitName), Name);
    end;
  if Assigned(MigrateExtension) and MigrateExtension.MakePackages(ASource, ATarget, APackages, APrograms, AProjects, Places, Homes, ANotes, AShared) then
    Exit;
  { by unit: how many of the packages have it }
  var Shared := autofree TDictionary<string, Integer>.Create;
  for var FileName in APackages do
  begin
    var IsApart: Boolean;
    var Place := ProgramPlace(ASource, ATarget, FileName, AProjects, IsApart);
    var Text := ReadSourceText(FileName, MigrateCodePage);
    { a file it names is that one }
    for var Named in UnitFilesIn(Text) do
    begin
      var Written := IncludeTrailingPathDelimiter(ATarget) + ExtractRelativePath(IncludeTrailingPathDelimiter(ASource),
        ExpandFileName(ExtractFilePath(FileName) + Named));
      if FileExists(Written) then
        Places.AddOrSetValue(LowerCase(ChangeFileExt(ExtractFileName(Named), '')), Written);
    end;
    var Contained := autofree TStringList.Create;
    for var UnitName in PackageClauseIn(Text, 'contains') do
      if Places.ContainsKey(LowerCase(UnitName)) then
        Contained.Add(UnitName)
      else
        Tell(FileName, Place, UnitName, 'a unit of the package that is not in the folder: left out of it', mgTodo);
    var OwnCount := Contained.Count;
    var Required := autofree TStringList.Create;
    Required.Add('rtl');
    { grows as it goes }
    var Next := 0;
    while Next < Contained.Count do
    begin
      for var UnitName in UsedUnits(ReadSourceText(Places[LowerCase(Contained[Next])], 65001)) do
      begin
        var Other: string;
        if Places.TryGetValue(UnitName, Other) then
        begin
          if Contained.IndexOf(UnitName) < 0 then
            Contained.Add(ChangeFileExt(ExtractFileName(Other), ''));
        end
        else if Homes.TryGetValue(UnitName, Other) and (Required.IndexOf(Other) < 0) then
          Required.Add(Other);
      end;
      Inc(Next);
    end;
    for var UnitName in Contained do
    begin
      var Count := 0;
      Shared.TryGetValue(LowerCase(UnitName), Count);
      Shared.AddOrSetValue(LowerCase(UnitName), Count + 1);
    end;
    var Source := 'package ' + ChangeFileExt(ExtractFileName(FileName), '') + ';'#10#10;
    for var Kind in ['DESIGNONLY', 'RUNONLY'] do
      if (Pos('{$' + Kind + '}', UpperCase(Text)) > 0) or (Pos('{$' + Kind + ' ON}', UpperCase(Text)) > 0) then
        Source := Source + '{$' + Kind + '}'#10#10;
    Source := Source + 'requires'#10'  ' + string.Join(','#10'  ', Required.ToStringArray) + ';'#10;
    for var I := 0 to Contained.Count - 1 do
      Source := Source + (if I = 0 then #10'contains'#10 else ','#10) + (if I = OwnCount then '  { what those use }'#10 else '') + '  ' + Contained[I];
    Source := Source + (if Contained.Count > 0 then ';'#10 else '') + #10'end.'#10;
    ForceDirectories(ExtractFilePath(Place));
    WriteUtf8(Place, Source);
    if Contained.Count > OwnCount then
      Tell(FileName, Place, 'contains', Format('%d units its own units use are in the package as well. A program has a unit once: ' +
        'those that other packages use too belong in a package of their own, which each requires', [Contained.Count - OwnCount]), mgCheck);
  end;
  var Twice := 0;
  for var Count in Shared.Values do
    if Count > 1 then
      Inc(Twice);
  if Twice > 0 then
    Tell(APackages[0], ATarget, 'contains', Format('%d units are in more than one of the packages: they cannot be loaded together', [Twice]), mgTodo);
end;

{ what an extension of lumi migrate works with }
function MigrateServices: TMigrateTools;
begin
  Result := Default(TMigrateTools);
  Result.Compiler := Compiler;
  Result.LibDir := LibDir;
  Result.PlatformDir := PlatformDir;
  Result.Run := function(const AExe: string; const AArguments: TArray<string>; const AFolder: string; out AOutput: string): Integer
    begin
      Result := RunTool(AExe, AArguments, AFolder, AOutput);
    end;
  Result.Write := procedure(const AFile, AText: string)
    begin
      WriteUtf8(AFile, AText);
    end;
  Result.Read := function(const AFile: string): TJsonObject
    begin
      Result := ReadJsonFile(AFile);
    end;
  Result.Rules := function: TJsonObject
    begin
      Result := ReadMigrateRules;
    end;
  Result.Say := procedure(const AText: string)
    begin
      Say(AText);
    end;
  Result.UnitOf := function(const AType: string): string
    begin
      Result := PlatformUnitOf(AType);
    end;
  Result.OwnUnitsPath := function: TArray<string>
    begin
      Result := OwnUnitsPath;
    end;
end;

{ "PhoneForm in 'Phone\PhoneForm.pas'": Delphi takes that file, whatever another folder holds under the name. The other
  one is no part of a program: it would be compiled in its place, and its form mixed into the one of the same class.
  AShadowed: the files to leave out, told of by the caller }
procedure FindShadowed(APrograms, AUnits, AShadowed: TStrings);
begin
  var Named := autofree TStringList.Create;
  var Placed := autofree TStringList.Create;
  var Bare := autofree TStringList.Create;
  Placed.CaseSensitive := False;
  Bare.CaseSensitive := False;
  for var FileName in APrograms do
  begin
    var Text := ReadSourceText(FileName, MigrateCodePage);
    var Here := autofree TStringList.Create;
    Here.CaseSensitive := False;
    for var Place in UnitFilesIn(Text) do
    begin
      { a place nothing is at (an old program) says nothing about the file there is }
      var Full := ExpandFileName(ExtractFilePath(FileName) + Place);
      if not FileExists(Full) then
        Continue;
      Named.Add(Full);
      Here.Add(ChangeFileExt(ExtractFileName(Place), ''));
    end;
    Placed.AddStrings(Here);
    { a program that uses the name without a place finds it on its search path: any of them may be meant }
    for var Name in UsedUnits(Text) do
      if Here.IndexOf(Name) < 0 then
        Bare.Add(Name);
  end;
  for var FileName in AUnits do
  begin
    var Name := ChangeFileExt(ExtractFileName(FileName), '');
    if (Placed.IndexOf(Name) < 0) or (Bare.IndexOf(Name) >= 0) then
      Continue;
    var IsNamed := False;
    for var Other in Named do
      IsNamed := IsNamed or SameText(Other, FileName);
    if not IsNamed then
      AShadowed.Add(FileName);
  end;
end;

{ the units APrograms name ("in '..\..\Base.pas'") that are not below ASource, without those of ALibrary: to AFound, or
  to AApart when they are on another drive, where no folder holds them and the program }
procedure FindFurtherUp(const ASource: string; APrograms, ALibrary, AFound, AApart: TStrings);
begin
  var Top := IncludeTrailingPathDelimiter(ASource);
  for var FileName in APrograms do
    for var Place in UnitFilesIn(ReadSourceText(FileName, MigrateCodePage)) do
    begin
      var Full := ExpandFileName(if ExtractFileDrive(Place) <> '' then Place else ExtractFilePath(FileName) + Place);
      if SameText(Copy(Full, 1, Length(Top)), Top) or not FileExists(Full) or (ALibrary.IndexOf(Full) >= 0) then
        Continue;
      var List := if SameText(ExtractFileDrive(Full), ExtractFileDrive(Top)) then AFound else AApart;
      if List.IndexOf(Full) < 0 then
        List.Add(Full);
    end;
end;

{ the folder that holds AFolder and all of AFiles }
function FolderOfAll(const AFolder: string; AFiles: TStrings): string;
begin
  Result := ExcludeTrailingPathDelimiter(AFolder);
  for var FileName in AFiles do
    while not SameText(Copy(FileName, 1, Length(IncludeTrailingPathDelimiter(Result))), IncludeTrailingPathDelimiter(Result)) do
    begin
      var Up := ExcludeTrailingPathDelimiter(ExtractFilePath(ExcludeTrailingPathDelimiter(Result)));
      if Up = Result then
        Exit;
      Result := Up;
    end;
end;

function MigrateCommand(out ATodo: Boolean): Boolean;
begin
  ATodo := False;
  var Source := ExcludeTrailingPathDelimiter(ExpandFileName(ProjectDir));
  var Files := autofree TStringList.Create;
  { one form alone: its unit stays where it is }
  var IsProject := not SameText(ExtractFileExt(Source), '.dfm') or DirectoryExists(Source);
  if FileExists(Source) then
  begin
    if SameText(ExtractFileExt(Source), '.dfm') then
      Files.Add(Source);
    Source := ExtractFileDir(Source);
  end
  else if not DirectoryExists(Source) then
    raise Exception.Create('no such file or folder: ' + Source);
  if Files.Count = 0 then
    FindDelphiFiles(Source, '.dfm', Files);
  Files.Sort;
  if (Files.Count = 0) and not IsProject then
    raise Exception.Create('no Delphi form (*.dfm) in ' + Source);

  if Assigned(MigrateExtension) then
  begin
    MigrateExtension.Tools := MigrateServices;
    if MigrateExtension.RunInstead(Source, MigrateReport) then
      Exit(True);
  end;

  var Target := MigrateOut;
  if PackageCheck then
    Target := TPath.Combine(TPath.GetTempPath, 'lumi-migrate-' + IntToStr(GetCurrentProcessId))
  else if Target = '' then
    raise Exception.Create('where to? --out=<new folder>, or --check to look only')
  else
  begin
    Target := NewFolder(Target);
  end;

  var Rules := autofree ReadMigrateRules;
  if Assigned(MigrateExtension) then
    MigrateExtension.AddProjectRules(Rules);
  var Schema := autofree AskDesignHost(['schema']);

  { the units are asked about with it: told before anything is written }
  if IsProject and not FileExists(Compiler) then
    raise Exception.Create('no compiler: ' + Compiler);

  { the classes the project's units declare: a component of its own is what it descends from }
  var Declared := autofree TDictionary<string, string>.Create;
  var Units := autofree TStringList.Create;
  FindDelphiFiles(Source, '.pas', Units);
  Units.Sort;
  var Programs := autofree TStringList.Create;
  FindDelphiFiles(Source, '.dpr', Programs);
  Programs.Sort;
  var Packages := autofree TStringList.Create;
  FindDelphiFiles(Source, '.dpk', Packages);
  Packages.Sort;
  { each has a project file }
  var Projects := autofree TStringList.Create;
  Projects.AddStrings(Programs);
  Projects.AddStrings(Packages);
  if IsProject and (Files.Count = 0) and (Units.Count = 0) and (Programs.Count = 0) then
    raise Exception.Create('no Delphi form, unit or program (*.dfm, *.pas, *.dpr) in ' + Source);
  var Shadowed := autofree TStringList.Create;
  if IsProject then
    FindShadowed(Projects, Units, Shadowed);
  for var FileName in Shadowed do
  begin
    Units.Delete(Units.IndexOf(FileName));
    var Form := Files.IndexOf(ChangeFileExt(FileName, '.dfm'));
    if Form >= 0 then
      Files.Delete(Form);
  end;
  var LibraryUnits := autofree TStringList.Create;
  if Assigned(MigrateExtension) then
    MigrateExtension.FindUnits(LibraryUnits);
  { what its programs name further up is converted too; the result has the folders from the one that holds it all, so
    that the places in the uses clauses stay right }
  var FurtherUp := autofree TStringList.Create;
  var Apart := autofree TStringList.Create;
  var Given := Source;
  if IsProject then
  begin
    FindFurtherUp(Source, Projects, LibraryUnits, FurtherUp, Apart);
    Source := FolderOfAll(Source, FurtherUp);
    for var FileName in FurtherUp do
    begin
      Units.Add(FileName);
      if FileExists(ChangeFileExt(FileName, '.dfm')) then
        Files.Add(ChangeFileExt(FileName, '.dfm'));
    end;
  end;
  { those a table gives another unit for: neither converted nor brought along }
  var Instead := Rules.O['units'].O['instead'];
  for var List in [Units, LibraryUnits] do
    for var I := List.Count - 1 downto 0 do
      for var J := 0 to Instead.Count - 1 do
        if SameText(ChangeFileExt(ExtractFileName(List[I]), ''), Instead.Names[J]) then
        begin
          List.Delete(I);
          Break;
        end;
  { a library folder within the project's: converted with it }
  for var I := LibraryUnits.Count - 1 downto 0 do
    if Units.IndexOf(LibraryUnits[I]) >= 0 then
      LibraryUnits.Delete(I);
  { the forms of the library units that come along: beside their units in lib }
  var Brought := autofree (if IsProject and MigrateAdapters and Assigned(MigrateExtension) then MigrateExtension.UnitsInUse(Units, Programs, LibraryUnits) else TStringList.Create);
  var ProjectForms := Files.Count;
  for var FileName in Brought do
    if FileExists(ChangeFileExt(FileName, '.dfm')) then
      Files.Add(ChangeFileExt(FileName, '.dfm'));

  { every form is read first: a frame on a form is another file's class }
  { their trees are not kept: thousands of forms with their pictures are gigabytes }
  var Names: TArray<string> := nil;
  var Components := autofree TObjectDictionary<string, TComponentCount>.Create([doOwnsValues]);
  var Classes := autofree TStringList.Create;
  Classes.CaseSensitive := False;
  var Read: TArray<string> := nil;
  for var Index := 0 to Files.Count - 1 do
  begin
    var FileName := Files[Index];
    try
      var Root := autofree ReadDfm(FileName, MigrateCodePage);
      Names := Names + [ComponentNames(Root)];
      CountComponents(Root, FileName, Components);
      Classes.Add(Root.TypeName);
      Read := Read + [FileName];
    except
      on E: EDfmError do
        { the unit of a library's says so itself: it does not compile without its form }
        if Index < ProjectForms then
          AddDiag(FileName, 0, 0, 'error', 'LUMI0095', 'not read: ' + E.Message);
    end;
  end;

  { classes of Delphi's that the project has as units of its own from now on: with --adapters, when something names one,
    and neither the project nor a table has its own answer }
  var Own := Rules.A['own'];
  var OwnUnits: TArray<string> := nil;
  var Named: TArray<Boolean>;
  SetLength(Named, Own.Count);
  { who names a unit that a table gives another for means that one }
  var StandWords: TArray<TArray<string>>;
  SetLength(StandWords, Own.Count);
  for var I := 0 to Instead.Count - 1 do
  begin
    var StandsFor := Instead.S[Instead.Names[I]];
    var ShortWord := ' ' + LowerCase(StandsFor.Substring(StandsFor.LastIndexOf('.') + 1));
    for var J := 0 to Own.Count - 1 do
    begin
      var IsFor := SameText(Own.O[J].S['unit'], StandsFor);
      for var K := 0 to Own.O[J].A['words'].Count - 1 do
        IsFor := IsFor or (Own.O[J].A['words'].S[K] = ShortWord);
      if IsFor then
        for var Before in [' ', ',', #9, #10] do
          StandWords[J] := StandWords[J] + [Before + LowerCase(Instead.Names[I])];
    end;
  end;
  { a word that begins with what stands before a name in uses means a unit: not Delphi's when the project has one of that name }
  for var I := 0 to Own.Count - 1 do
    for var J := Own.O[I].A['words'].Count - 1 downto 0 do
    begin
      var Word_ := Own.O[I].A['words'].S[J];
      var UnitWord := Word_.TrimLeft([' ', ',', '.', #9, #10]);
      if UnitWord = Word_ then
        Continue;
      for var FileName in Concat(Units.ToStringArray, LibraryUnits.ToStringArray) do
        if SameText(ExtractFileName(FileName), UnitWord + '.pas') then
        begin
          Own.O[I].A['words'].Delete(J);
          Break;
        end;
    end;
  for var I := 0 to Own.Count - 1 do
    for var Word_ in StandWords[I] do
      Own.O[I].A['words'].Add(Word_);
  { the units that declare a class, each between line ends }
  var DeclaringUnits := autofree TDictionary<string, string>.Create;
  for var FileName in Concat(Units.ToStringArray, LibraryUnits.ToStringArray, Programs.ToStringArray) do
  begin
    var Text := ReadSourceText(FileName, MigrateCodePage);
    if not SameText(ExtractFileExt(FileName), '.dpr') then
    begin
      var OfUnit := autofree TDictionary<string, string>.Create;
      ReadDeclarations(Text, OfUnit);
      var IsNew := autofree TDictionary<string, Boolean>.Create;
      for var Pair in OfUnit do
        if Pos('.', Pair.Key) = 0 then
        begin
          var Before: string;
          if not DeclaringUnits.TryGetValue(Pair.Key, Before) then
            Before := #10;
          DeclaringUnits.AddOrSetValue(Pair.Key, Before + LowerCase(ChangeFileExt(ExtractFileName(FileName), '')) + #10);
          { the first says it }
          IsNew.Add(Pair.Key, not Declared.ContainsKey(Pair.Key));
        end;
      for var Pair in OfUnit do
      begin
        var Adds: Boolean;
        if IsNew.TryGetValue(Pair.Key.Split(['.'])[0], Adds) and Adds then
          Declared.AddOrSetValue(Pair.Key, Pair.Value);
      end;
    end;
    var Small := LowerCase(Text);
    for var I := 0 to Own.Count - 1 do
      for var J := 0 to Own.O[I].A['words'].Count - 1 do
        Named[I] := Named[I] or (Pos(Own.O[I].A['words'].S[J], Small) > 0);
  end;
  if MigrateAdapters and IsProject then
  begin
    { only units of a library's that the entry stands for declare it: the library's class goes with them }
    var IsReplaced := function(AItem: TJsonObject; const AName: string): Boolean
      begin
        var Declaring: string;
        if not DeclaringUnits.TryGetValue(AName, Declaring) then
          Exit(False);
        for var One in Declaring.Trim([#10]).Split([#10]) do
        begin
          var IsOne := False;
          for var List in ['for', 'drop'] do
            for var K := 0 to AItem.A[List].Count - 1 do
              IsOne := IsOne or SameText(AItem.A[List].S[K], One);
          for var FileName in Units do
            IsOne := IsOne and not SameText(ChangeFileExt(ExtractFileName(FileName), ''), One);
          if not IsOne then
            Exit(False);
        end;
        Result := True;
      end;
    OwnUnitTypes := TDictionary<string, string>.Create;
    var IsLibraryLess := False;
    for var I := 0 to Own.Count - 1 do
    begin
      var Item := Own.O[I];
      var IsWanted := Named[I];
      for var Name in Components.Keys do
        for var J := 0 to Item.A['words'].Count - 1 do
          IsWanted := IsWanted or (Pos(Item.A['words'].S[J], LowerCase(Name)) > 0);
      { a class that has its answer goes out of the entry alone, but with one that others stand on the entry goes }
      for var J := Item.A['classes'].Count - 1 downto 0 do
      begin
        var Name := Item.A['classes'].S[J];
        if (not Declared.ContainsKey(LowerCase(Name)) or IsReplaced(Item, LowerCase(Name))) and not (Assigned(MigrateExtension) and MigrateExtension.IsDecided(Name)) then
          Continue;
        var Aliases := Item.O['aliases'];
        for var K := 0 to Aliases.Count - 1 do
          IsWanted := IsWanted and not SameText(Aliases.S[Aliases.Names[K]], Name);
        Item.A['classes'].Delete(J);
        IsWanted := IsWanted and (Item.A['classes'].Count > 0);
      end;
      for var FileName in Units do
        IsWanted := IsWanted and not SameText(ExtractFileName(FileName), Item.S['unit'] + '.pas');
      if not IsWanted then
        Continue;
      for var Name in Declared.Keys.ToArray do
        if IsReplaced(Item, Name.Split(['.'])[0]) then
          Declared.Remove(Name);
      UseOwnUnit(Rules, Schema, Item);
      { more than one entry may have the same unit }
      if Pos(#10 + Item.S['unit'] + #10, #10 + string.Join(#10, OwnUnits) + #10) = 0 then
        OwnUnits := OwnUnits + [Item.S['unit']];
      { a library's unit that this one stands for does not come along, nor what only it used }
      for var J := LibraryUnits.Count - 1 downto 0 do
        for var K := 0 to Item.A['for'].Count - 1 do
          if SameText(ChangeFileExt(ExtractFileName(LibraryUnits[J]), ''), Item.A['for'].S[K]) then
          begin
            LibraryUnits.Delete(J);
            IsLibraryLess := True;
            Break;
          end;
    end;
    if IsLibraryLess and Assigned(MigrateExtension) then
    begin
      var InUse := autofree MigrateExtension.UnitsInUse(Units, Programs, LibraryUnits);
      Brought.Assign(InUse);
    end;
  end;
  var Resolver := autofree TMigrateRules.Create(Rules, Schema, Declared);
  for var Name in OwnUnits do
    ReadDeclarations(ReadSourceText(MigrateData(Name + '.pas'), 0), Resolver.OfOwnUnits);
  var DelphiTypes := Rules.O['types'];
  for var I := 0 to DelphiTypes.Count - 1 do
  begin
    var Declarations: TArray<string> := nil;
    for var J := 0 to DelphiTypes.A[DelphiTypes.Names[I]].Count - 1 do
      Declarations := Declarations + [DelphiTypes.A[DelphiTypes.Names[I]].S[J]];
    Resolver.Adapters.DelphiTypes.Add(LowerCase(DelphiTypes.Names[I]), string.Join(#10, Declarations));
  end;
  { those only the code makes: a library's without a source, or one a person would do by hand }
  if MigrateAdapters then
    for var FileName in Concat(Units.ToStringArray, Programs.ToStringArray) do
      for var Name in ClassesMadeIn(ReadSourceText(FileName, MigrateCodePage)) do
      begin
        if Components.ContainsKey(Name) or Declared.ContainsKey(LowerCase(Name)) or (Classes.IndexOf(Name) >= 0) or Rules.O['names'].Contains(Name) or
          Rules.O['types'].Contains(Name) or (PlatformUnitOf(Name) <> '') then
          Continue;
        var State := Resolver.Resolve(Name).State;
        if (State <> 'unknown') and (State <> 'by hand') and (State <> 'none') then
          Continue;
        var Item := TComponentCount.Create;
        Item.Name := Name;
        Components.Add(Name, Item);
      end;
  if MigrateAdapters and Assigned(MigrateExtension) then
    MigrateExtension.AnswerUnknown(Components, Resolver, Classes, LibraryUnits.Count,
      function(AClass: string): Boolean
      begin
        Result := PlatformUnitOf(AClass) = '';
      end)
  else if Assigned(MigrateExtension) then
    MigrateExtension.AnswerUnknown(Components, Resolver, Classes, LibraryUnits.Count, nil)
  else
    Resolver.TakeOwn(Components, Classes);
  { what the adapters need is asked for before anything is written }
  for var Item in Components.Values do
    if Resolver.Resolve(Item.Name).Adapter <> '' then
      PlatformUnitOf('TComponent');
  var Notes := autofree TList<TMigrateNote>.Create;
  for var FileName in Shadowed do
  begin
    var Left := Default(TMigrateNote);
    Left.Grade := mgCheck;
    Left.Source := FileName;
    Left.Subject := ChangeFileExt(ExtractFileName(FileName), '');
    Left.Text := 'the programs name another file of this unit ("in ..."): this one is left out';
    Notes.Add(Left);
  end;
  if FurtherUp.Count > 0 then
  begin
    var Left := Default(TMigrateNote);
    Left.Grade := mgCheck;
    Left.Source := Given;
    Left.Subject := 'folders';
    Left.Text := Format('the programs name %d units outside of this folder: converted too, with the folders as they are in %s. The project is in %s',
      [FurtherUp.Count, IncludeTrailingPathDelimiter(Source),
      ExcludeTrailingPathDelimiter(ExtractRelativePath(IncludeTrailingPathDelimiter(Source), IncludeTrailingPathDelimiter(Given)))]);
    Notes.Add(Left);
  end;
  for var FileName in Apart do
  begin
    var Left := Default(TMigrateNote);
    Left.Grade := mgTodo;
    Left.Source := FileName;
    Left.Subject := ChangeFileExt(ExtractFileName(FileName), '');
    Left.Text := 'a program names this unit on another drive: bring it along';
    Notes.Add(Left);
  end;
  { what the units have to know of the forms }
  var Facts := autofree TObjectDictionary<string, TFormFacts>.Create([doOwnsValues]);
  var UnitCount := 0;
  { a project may have a unit of that name }
  var Stand := AdaptersUnit;
  for var FileName in Units do
    if SameText(ExtractFileName(FileName), AdaptersUnit + '.pas') then
      Stand := 'MigratedAdapters';
  var Written: TArray<string> := nil;
  { by the unit: what was written for a form of a library's }
  var LibraryFiles := autofree TDictionary<string, TArray<string>>.Create;
  { the class each form comes from }
  var Ancestors: TArray<string> := nil;
  { the properties of its own base form each form keeps }
  var Kept: TArray<TArray<string>> := nil;
  var Carried := 0;
  var Dropped := 0;
  try
    for var I := 0 to High(Read) do
    begin
      var UnitFile := ChangeFileExt(Read[I], '.pas');
      var UnitText := if FileExists(UnitFile) then ReadSourceText(UnitFile, MigrateCodePage) else '';
      var Ancestor := if UnitText <> '' then AncestorIn(UnitText, Classes[I]) else '';
      var Root := autofree ReadDfm(Read[I], MigrateCodePage);
      Ancestors := Ancestors + [Ancestor];
      var IsLibrary := Brought.IndexOf(UnitFile) >= 0;
      var FormFile := IncludeTrailingPathDelimiter(Target) + (if IsLibrary then 'lib\' + ChangeFileExt(ExtractFileName(Read[I]), '.form') else
        ChangeFileExt(ExtractRelativePath(IncludeTrailingPathDelimiter(Source), Read[I]), '.form'));
      ForceDirectories(ExtractFilePath(FormFile));
      var Migration := autofree TFormMigration.Create(Rules, Resolver, Classes);
      Migration.UnitText := UnitText;
      { a form of a library's own: a stand-in on TForm, when the components get theirs }
      if (Ancestor <> '') and (Classes.IndexOf(Ancestor) < 0) and not Declared.ContainsKey(LowerCase(Ancestor)) and
        not SameText(Ancestor, 'TForm') and not SameText(Ancestor, 'TFrame') and not SameText(Ancestor, 'TDataModule') and
        { a resource form over a class of Delphi's that is no form (a set of texts): no stand-in may take that name }
        not SameText(Ancestor, 'TComponent') and not SameText(Ancestor, 'TPersistent') and
        ((MigrateAdapters and Assigned(MigrateExtension)) or SameText(Rules.O['classes'].O[Ancestor].S['adapter'], 'TForm')) then
      begin
        Migration.BaseAdapter := Resolver.Adapters.Find(Ancestor, 'TForm');
        PlatformUnitOf('TComponent');
      end;
      Migration.Facts := TFormFacts.Create(Classes[I], Ancestor);
      Facts.AddOrSetValue(LowerCase(Classes[I]), Migration.Facts);
      { a control of Delphi's, and a unit this one does not use has another of that name }
      var OnForm := autofree TObjectDictionary<string, TComponentCount>.Create([doOwnsValues]);
      CountComponents(Root, Read[I], OnForm);
      var Unseen: TArray<string> := nil;
      for var Name in OnForm.Keys do
      begin
        var Places: string;
        if (UnitText = '') or not Resolver.IsDelphis(Name) or not DeclaringUnits.TryGetValue(LowerCase(Name), Places) then
          Continue;
        var IsSeen := Pos(#10 + LowerCase(ChangeFileExt(ExtractFileName(UnitFile), '')) + #10, Places) > 0;
        for var Used in UsedUnits(UnitText) do
          IsSeen := IsSeen or (Pos(#10 + LowerCase(Used) + #10, Places) > 0);
        if not IsSeen then
          Unseen := Unseen + [Name];
      end;
      Resolver.Hide(Unseen);
      try
        WriteUtf8(FormFile, Migration.Convert(Root, Read[I], FormFile, Ancestor));
      finally
        Resolver.ShowAll;
      end;
      for var Extracted in Migration.Files do
        TFile.WriteAllBytes(ExtractFilePath(FormFile) + Extracted.Name, Extracted.Data);
      if IsLibrary then
      begin
        var Made: TArray<string> := [FormFile];
        for var Extracted in Migration.Files do
          Made := Made + [ExtractFilePath(FormFile) + Extracted.Name];
        LibraryFiles.AddOrSetValue(LowerCase(UnitFile), Made);
      end;
      Kept := Kept + [Migration.RootKept];
      Notes.AddRange(Migration.Notes);
      Written := Written + [FormFile];
      Inc(Carried, Migration.Carried);
      Inc(Dropped, Migration.Dropped);
    end;

    { the designer's own reading of the result: what the rules missed }
    var Clean := Length(Written);
    var At := 0;
    while At < Length(Written) do
    begin
      var Arguments: TArray<string> := ['formcheck', '--json'];
      for var I := At to Min(At + 39, High(Written)) do
        Arguments := Arguments + [Written[I]];
      Inc(At, 40);
      var Answer := autofree AskDesignHost(Arguments);
      var Faulty := autofree TStringList.Create;
      for var I := 0 to Answer.A['diagnostics'].Count - 1 do
      begin
        var Fault := Answer.A['diagnostics'].O[I];
        { a frame of the project: the design host knows the platform's classes alone }
        var Ours := False;
        if Fault.S['code'] = 'LUMI1001' then
          for var Name in Classes do
            Ours := Ours or (Pos('"' + Name + '"', Fault.S['message']) > 0);
        if (Fault.S['code'] = 'LUMI1001') and not Ours then
        begin
          var Name := Fault.S['message'].Split(['"'])[1];
          Ours := Declared.ContainsKey(LowerCase(Name)) or (Resolver.Resolve(Name).Adapter <> '') or
            (Assigned(OwnUnitTypes) and OwnUnitTypes.ContainsKey(LowerCase(Name)));
        end;
        { a class of a library or of a stand-in unit (DelphiDialogs) with the name of one here: the design host knows the
          one here alone }
        if Fault.S['code'] = 'LUMI1002' then
        begin
          var Name := Fault.S['message'].Split([' '])[0];
          Ours := (Declared.ContainsKey(LowerCase(Name)) and Resolver.Resolve(Name).Own) or
            (Assigned(OwnUnitTypes) and OwnUnitTypes.ContainsKey(LowerCase(Name)));
        end;
        { what a base form of the project's own adds, to this form or to one it comes from }
        if (Fault.S['code'] = 'LUMI1002') or (Fault.S['code'] = 'LUMI1003') then
          for var J := 0 to High(Written) do
            if SameText(Written[J], Fault.S['file']) then
            begin
              var Base := J;
              for var Depth := 0 to 20 do
              begin
                if Base < 0 then
                  Break;
                { the design host's classes for a form and a frame }
                for var Name in Kept[Base] do
                  for var Owner in ['TForm', 'TFormSurface', 'TFrameSurface', 'TFramelessSurface'] do
                    Ours := Ours or (Pos(Owner + ' has no published property "' + Name, Fault.S['message']) > 0) or
                      (Pos(Owner + '.' + Name + ' ', Fault.S['message']) > 0);
                Base := Classes.IndexOf(Ancestors[Base]);
              end;
            end;
        { a base form the design host did not find, but one of the project's own (the folder it is in is in no project
          file yet), and what it would have made }
        if (Fault.S['code'] = 'LUMI1014') and (Pos('"', Fault.S['message']) > 0) then
        begin
          var Component := Fault.S['message'].Split(['"'])[1];
          Ours := Ours or (Classes.IndexOf(Component) >= 0);
          var Base := -1;
          for var J := 0 to High(Written) do
            if SameText(Written[J], Fault.S['file']) then
              Base := Classes.IndexOf(Ancestors[J]);
          for var Depth := 1 to 20 do
            if (Base >= 0) and not Ours then
            begin
              Ours := Pos(#10 + LowerCase(Component) + #10, Names[Base]) > 0;
              Base := Classes.IndexOf(Ancestors[Base]);
            end;
        end;
        if Ours then
          Continue;
        var Left := Default(TMigrateNote);
        Left.Grade := mgTodo;
        for var J := 0 to High(Written) do
          if SameText(Written[J], Fault.S['file']) then
            Left.Source := Read[J];
        Left.Target := Fault.S['file'];
        Left.TargetLine := Fault.I['line'];
        Left.Subject := Fault.S['code'];
        Left.Text := Fault.S['message'];
        Notes.Add(Left);
        if Faulty.IndexOf(Left.Target) < 0 then
          Faulty.Add(Left.Target);
      end;
      Dec(Clean, Faulty.Count);
    end;

    var Coming: TList<TMigrateUnit> := nil;
    { the units after the forms, and before the stand-ins: the code shows members no form does }
    if IsProject and (Units.Count + Programs.Count > 0) then
    begin
      if MigrateAdapters and Assigned(MigrateExtension) and (LibraryUnits.Count > 0) then
      begin
        { read before the units are worked on side by side: two of them would read the index at once }
        PlatformUnitOf('TComponent');
        MigrateExtension.Bring(Target, Brought, Resolver, Declared);
        Coming := MigrateExtension.Units;
      end;
      var All := autofree TStringList.Create;
      All.AddStrings(Units);
      All.AddStrings(Programs);
      for var Name in OwnUnits do
        WriteOwnUnit(Target, Name);
      MigrateUnits(Source, Target, Rules, Resolver, Facts, All, Projects, LibraryUnits, Coming, Notes, Stand, UnitCount);
      MigrateProjects(Source, Target, Projects, (Resolver.Adapters.Classes.Count + Resolver.Adapters.Wanted.Count > 0) or (Length(OwnUnits) > 0), Assigned(Coming) and (Coming.Count > 0), Notes);
    end;

    { the stand-ins, in a unit of the project }
    if Resolver.Adapters.Classes.Count + Resolver.Adapters.Wanted.Count > 0 then
    begin
      var Open := autofree TStringList.Create;
      WriteUtf8(IncludeTrailingPathDelimiter(Target) + Stand + '.pas',
        Resolver.Adapters.UnitText(Stand, PlatformUnitOf, Open));
      for var Name in Open do
      begin
        var Left := Default(TMigrateNote);
        Left.Grade := mgTodo;
        Left.Target := IncludeTrailingPathDelimiter(Target) + Stand + '.pas';
        Left.Subject := Name;
        Left.Text := 'a type of a handler''s parameter that no form shows: declared as a number in ' + Stand + '.pas';
        Notes.Add(Left);
      end;
    end;

    { the library after the adapters: its units may use them }
    var StoodIn := 0;
    var BroughtCount := 0;
    if Assigned(Coming) then
    begin
      MigrateExtension.Finish(Notes);
      BroughtCount := Coming.Count;
      for var Item in Coming do
        if MigrateExtension.IsReplaced(Item) then
        begin
          Inc(StoodIn);
          { declarations have no form: neither its files nor what there is to do in it }
          var Made: TArray<string>;
          if not LibraryFiles.TryGetValue(LowerCase(Item.Source), Made) then
            Continue;
          for var FileName in Made do
            TFile.Delete(FileName);
          for var I := Notes.Count - 1 downto 0 do
            if SameText(Notes[I].Source, ChangeFileExt(Item.Source, '.dfm')) then
              Notes.Delete(I);
        end;
    end;
    var SharedPackages := 0;
    if IsProject then
      MigratePackages(Source, Target, Packages, Programs, Projects, Notes, SharedPackages);

    MigrateReport := JsonObjectOf(['packages', if IsProject then Packages.Count else 0, 'libraryPackages', SharedPackages, 'library', BroughtCount, 'standIns', StoodIn, 'adapters', Resolver.Adapters.Classes.Count, 'units', UnitCount, 'forms', Files.Count, 'read', Length(Read), 'loadable', Clean, 'carried', Carried, 'dropped', Dropped]);
    var Todo := 0;
    for var Item in Notes do
    begin
      if Item.Grade = mgTodo then
        Inc(Todo);
      MigrateReport.A['notes'].Add(JsonObjectOf(['grade', GradeName(Item.Grade), 'source', Item.Source, 'line', Item.Line,
        'target', if PackageCheck then '' else Item.Target, 'targetLine', Item.TargetLine, 'component', Item.Component,
        'subject', Item.Subject, 'text', Item.Text]));
    end;
    MigrateReport.I['todo'] := Todo;
    MigrateReport.I['check'] := Notes.Count - Todo;
    ATodo := (Todo > 0) or (Length(Read) < Files.Count);

    var Summary := autofree MigrateSummary(Notes);
    if not PackageCheck then
    begin
      WriteUtf8(IncludeTrailingPathDelimiter(Target) + 'migrate-report.json', MigrateReport.ToJSON(False));
      var Text := '# lumi migrate' + #10#10 + Format('%d forms read of %d, %d load in the designer. %d things to do, %d to check.',
        [Length(Read), Files.Count, Clean, Todo, Notes.Count - Todo]) + #10#10 + '## By kind' + #10#10 + '| | Times | What |' + #10 + '|---|---|---|' + #10;
      for var Line in Summary do
      begin
        var Parts := Line.Split([#9]);
        Text := Text + '| ' + Parts[1] + ' | ' + IntToStr(StrToInt(Copy(Parts[0], 2, 6))) + ' | ' + Parts[2].Replace('|', '\|') + ' |' + #10;
      end;
      var LastTarget := '';
      for var Item in Notes do
      begin
        if Item.Target <> LastTarget then
          Text := Text + #10 + '## ' + ExtractRelativePath(IncludeTrailingPathDelimiter(Target), Item.Target) + #10#10;
        LastTarget := Item.Target;
        Text := Text + Format('- %s, line %d%s: %s%s: %s', [GradeName(Item.Grade), Item.TargetLine,
          if Item.Line > 0 then Format(' (.dfm %d)', [Item.Line]) else '', if Item.Component <> '' then Item.Component + ', ' else '',
          Item.Subject, Item.Text]) + #10;
      end;
      WriteUtf8(IncludeTrailingPathDelimiter(Target) + 'migrate-report.md', Text);
      OutputExe := Target;
    end;
    if not JsonOut then
    begin
      WriteLn(Format('  forms: %d of %d read, %d load in the designer', [Length(Read), Files.Count, Clean]));
      if IsProject then
        WriteLn(Format('  units: %d written', [UnitCount]) + (if BroughtCount > 0 then Format('; %d of the library: %d as they are, %d stand-ins, in lib',
          [BroughtCount, BroughtCount - StoodIn, StoodIn]) else ''));
      if IsProject and (Packages.Count > 0) then
        WriteLn(Format('  packages: %d%s', [Packages.Count, if MigrateReport.I['libraryPackages'] > 0 then Format(', built on %d of the library, in packages', [MigrateReport.I['libraryPackages']]) else '']));
      WriteLn(Format('  properties: %d carried over, %d dropped, %d to do, %d to check', [Carried, Dropped, Todo, Notes.Count - Todo]));
      for var I := 0 to Min(Summary.Count, 15) - 1 do
      begin
        var Parts := Summary[I].Split([#9]);
        WriteLn(Format('  %5d  %-5s  %s', [StrToInt(Copy(Parts[0], 2, 6)), Parts[1], Parts[2]]));
      end;
      if Summary.Count > 15 then
        WriteLn(Format('         ... %d kinds more', [Summary.Count - 15]));
      if Resolver.Adapters.Classes.Count > 0 then
        WriteLn(Format('  adapters: %d%s', [Resolver.Adapters.Classes.Count, if PackageCheck then '' else ', in ' + Stand + '.pas']));
      for var Name in OwnUnits do
        WriteLn('  classes of Delphi''s: ' + Name + '.pas, a unit of the project');
      if not PackageCheck then
        WriteLn('  Report: ' + IncludeTrailingPathDelimiter(Target) + 'migrate-report.md');
    end;
  finally
    if (OwnUnitsFolder <> '') and DirectoryExists(OwnUnitsFolder) then
      TDirectory.Delete(OwnUnitsFolder, True);
    FreeAndNil(OwnUnitTypes);
    if PackageCheck and DirectoryExists(Target) then
      TDirectory.Delete(Target, True);
  end;
  Result := True;
end;

{ ---- lumi format: the sources' white space (Insight.Format, .formatter.json) ---- }

{ the processes whose program is AFile }
function RunningFrom(const AFile: string): TArray<Cardinal>;
begin
  Result := nil;
  for var Found in TProcess.ListByName(ExtractFileName(AFile)) do
  begin
    var Info: TProcInfo;
    if TProcess.Find(Found.Pid, Info) and SameText(Info.Path, ExpandFileName(AFile)) then
      Result := Result + [Found.Pid];
  end;
end;

{ until the process is gone and its file free, ten seconds at most }
procedure WaitForProcess(AId: Cardinal);
begin
  var Started := GetTickCount64;
  var Info: TProcInfo;
  while TProcess.Find(AId, Info) and (GetTickCount64 - Started < 10000) do
    Sleep(50);
end;

{ what the design host says of the files AArguments name, as diagnostics }
procedure DesignHostCheck(const ACommand: string; const AFiles: TStringArray);
begin
  if AFiles = nil then
    Exit;
  var Args: array of string := [ACommand];
  for var Name in AFiles do
    Args := Args + [Name];
  Args := Args + ['--json'];
  var Said: string;
  RunTool(ExtractFilePath(ParamStr(0)) + 'lumidesign.exe', Args, ProjectDir, Said);
  var IsRead := False;
  for var Line in Said.Split([#10]) do
    if Line.TrimLeft.StartsWith('{') then
    begin
      var Doc := autofree ParseJsonObject(Line.Trim);
      if Doc = nil then
        Continue;
      IsRead := True;
      var List := Doc.A['diagnostics'];
      for var I := 0 to List.Count - 1 do
      begin
        var Item := List.O[I];
        AddDiag(ExpandFileName(Item.S['file']), Item.I['line'], Item.I['column'], Item.S['severity'], Item.S['code'],
          Item.S['message']);
      end;
    end;
  if not IsRead then
    AddDiag(ProjectDir, 0, 0, 'warning', 'LUMI0000', 'the ' + ACommand + ' of the design host gave no answer: ' + Said.Trim);
end;

{ lumi check: what lumi format --check (of the Pascal sources), uses --check, terms check, form check and report check
  say of the project, beside the compiler and the inspections. The layout of .form files is not looked at: the designer's
  way depends on measured sizes, and a form written by hand is rarely it. What is a matter of form is a warning here: the check fails for
  what is wrong, not for how it is written }
procedure CheckStatically;
begin
  var Top := ExcludeTrailingPathDelimiter(ProjectDir);
  var Sources := ProjectSources;

  for var Name in Sources do
  begin
    var Options := TFormatOptions.Default;
    var Settings := FormatterFileFor(Name, Top);
    var Line: Integer;
    if ((Settings = '') or FormatOptionsFromFile(Settings, Options)) and
      (FormatSourceFile(Name, Options, False, Line) = foFormatted) then
      AddDiag(Name, Line, 1, 'warning', 'LUMI0070', 'not formatted: lumi format does it');
  end;

  var Graph := UnitGraphOfFiles(Sources);
  for var I := 0 to High(Graph.Groups) do
  begin
    var Cycle := Graph.ShortestCycle(I);
    var Use: TUnitUse;
    Graph.FindUse(Cycle[0], Cycle[1], Use);
    AddDiag(Graph.Units[Cycle[0]].FileName, Use.Line, Use.Column, 'warning', 'LUMI0051',
      'units use each other in a circle: ' + CycleText(Graph, Cycle));
  end;

  var Files := autofree TStringList.Create;
  FindSources(Top, True, Files);
  FindFilesBelow(Top, '*.lang', Files);
  FindFilesBelow(Top, '*.form', Files);
  Files.Sort;
  LumiGlossaryFile := ShippedGlossary;
  var Texts := 0;
  var Glossaries: TArray<TGlossary>;
  for var Hit in CheckTerms(Files.ToStringArray, Top, ShippedGlossary, False, nil, Texts, Glossaries) do
    AddDiag(Hit.FileName, Hit.Line, Hit.Column, 'warning', 'LUMI4100',
      Hit.Finding.Message + (if Hit.Place <> '' then ' [' + Hit.Place + ']' else ''));

  var Forms := autofree TStringList.Create;
  FindFilesBelow(Top, '*.form', Forms);
  if (Forms.Count > 0) and (Target = btWin64) then
  begin
    DesignHostCheck('formcheck', Forms.ToStringArray);
  end;
  var Reports := autofree TStringList.Create;
  FindFilesBelow(Top, '*.lumireport', Reports);
  if Target = btWin64 then
    DesignHostCheck('reportcheck', Reports.ToStringArray);
end;

{ the .form files among AForms that are not in the way the designer writes them; AWrite: written so. A form with errors
  is left as it is (lumi form check says what is wrong) }
function FormsToFormat(const AForms: TStringArray; AWrite: Boolean): TStringArray;
const
  Marker = ': not in the one way';
begin
  Result := nil;
  if AForms = nil then
    Exit;
  var Host := ExtractFilePath(ParamStr(0)) + 'lumidesign.exe';
  var Args: array of string := ['fmt'];
  for var Name in AForms do
    Args := Args + [Name];
  Args := Args + ['--check'];
  var Said: string;
  RunTool(Host, Args, GetCurrentDir, Said);
  for var Line in Said.Split([#10]) do
    if Pos(Marker, Line) > 0 then
      Result := Result + [Copy(Line, 1, Pos(Marker, Line) - 1).Trim];
  if AWrite and (Result <> nil) then
  begin
    Args := ['fmt'];
    for var Name in Result do
      Args := Args + [Name];
    Args := Args + ['--write'];
    RunTool(Host, Args, GetCurrentDir, Said);
  end;
end;

{ lumi format [project folder | folder | file]: the IDE's Format Project Sources; --check writes nothing, a source not
  formatted is an error }
function FormatCommand: Boolean;
begin
  Result := True;
  var Target := ExcludeTrailingPathDelimiter(ProjectDir);
  var Top := Target;
  var Sources: TArray<string>;
  if FileExists(Target) then
  begin
    Sources := [Target];
    { its project's options: the nearest folder above it with a project }
    Top := ExcludeTrailingPathDelimiter(ExtractFilePath(Target));
    var Above := Top;
    while (Above <> '') and not HasProjectFile(Above) and (ExtractFileDir(Above) <> Above) do
      Above := ExtractFileDir(Above);
    if HasProjectFile(Above) then
      Top := Above;
  end
  else if not DirectoryExists(Target) then
    raise Exception.Create('no such file or folder: ' + Target)
  else if HasProjectFile(Target) then
  begin
    LoadProject;
    ProjectHideWarnings := False;
    Sources := ProjectSources;
  end
  else
  begin
    var Files := TStringList.Create;
    try
      FindSources(Target, True, Files);
      Files.Sort;
      Sources := Files.ToStringArray;
    finally
      Files.Free;
    end;
  end;

  var Forms: TStringArray := nil;
  if FileExists(Target) then
  begin
    if SameText(ExtractFileExt(Target), '.form') then
    begin
      Forms := [Target];
      Sources := nil;
    end;
  end
  else
  begin
    var Found := autofree TStringList.Create;
    FindFilesBelow(Target, '*.form', Found);
    Found.Sort;
    Forms := Found.ToStringArray;
  end;

  var Counts: array[TFormatOutcome] of Integer := [0, 0, 0, 0];
  for var Name in FormsToFormat(Forms, not PackageCheck) do
  begin
    Inc(Counts[foFormatted]);
    { a warning: the designer's way depends on measured sizes, and a form written by hand is rarely it - a CI's
      format --check does not fail for it }
    if PackageCheck then
      AddDiag(Name, 1, 1, 'warning', 'LUMI0070', 'not as the designer writes it: lumi format does it')
    else if JsonOut then
      Applied.Add(Name)
    else
      WriteLn('  formatted ', Name);
  end;
  for var Name in Sources do
  begin
    var Options := TFormatOptions.Default;
    var Settings := FormatterFileFor(Name, Top);
    if (Settings <> '') and not FormatOptionsFromFile(Settings, Options) then
      raise Exception.Create(Settings + ' is not a JSON object');
    var Line: Integer;
    var Outcome := FormatSourceFile(Name, Options, not PackageCheck, Line);
    Inc(Counts[Outcome]);
    case Outcome of
      foFormatted:
        if PackageCheck then
          AddDiag(Name, Line, 1, 'error', 'LUMI0070', 'not formatted: lumi format does it')
        else if JsonOut then
          Applied.Add(Name)
        else
          WriteLn('  formatted ', Name);
      foUnsafe:
        AddDiag(Name, 0, 0, 'warning', 'LUMI0071', 'left as it is: the formatter would have changed its code');
      foNotText:
        AddDiag(Name, 0, 0, 'error', 'LUMI0072', 'left as it is: not UTF-8');
    end;
  end;
  if not JsonOut then
    WriteLn(Format('  %d %s, %d already formatted, %d left alone', [Counts[foFormatted],
      if PackageCheck then 'not formatted' else 'formatted', Counts[foSame], Counts[foUnsafe] + Counts[foNotText]]));
end;

{ the manual made, and lumi's answer about it }
procedure MakeManual(const AOptions: TManualOptions; const AFacts: TManualFacts; const ATexts: TManualTexts);
begin
  var Options := AOptions;
  if Options.Screenshots then
  begin
    { what Application.Title is without a "title": the program's name }
    var Title := JStr(Project, 'title');
    if Title = '' then
      Title := ChangeFileExt(ExtractFileName(JStr(Project, 'main')), '');
    var Shots := DrawManualForms(AFacts, Options.OnlyForms, Title, ExtractFilePath(ParamStr(0)) + 'lumidesign.exe',
      BuildDir + ManualShotFolder);
    AddManualDiagnostics(Shots.Diagnostics);
    Options.Pictures := Shots.Pictures;
  end;
  var Made: TManualResult;
  try
    Made := WriteManual(Options, AFacts, ATexts);
  finally
    ClearManualShots(BuildDir + ManualShotFolder);
  end;
  for var FileName in Made.KeptFiles do
    AddDiag(FileName, 0, 0, 'warning', 'LUMI0067', 'not made by lumi manual: left as it is, the page or picture of that name is missing');
  for var Diagnostic in Diags do
    if Diagnostic.Code = 'LUMI0060' then
      Inc(Made.Orphans)
    else if Diagnostic.Code = 'LUMI0061' then
      Inc(Made.Stale);
  ManualOutput := JsonObjectOf(['index', Made.IndexFile, 'markdown', Made.MarkdownDir, 'html', Made.HtmlDir, 'pages', Made.Pages,
    'missing', Made.Missing, 'stale', Made.Stale, 'orphans', Made.Orphans, 'drafts', Made.Drafts]);
  Say(Format('  %s: %d pages, %d items without a text, %d drafts', [if Made.HtmlDir <> '' then Made.HtmlDir else Made.MarkdownDir,
    Made.Pages, Made.Missing, Made.Drafts]));
end;

{ a package has the manual of the forms and texts it is made of. The sources stay as they are: the lock is only read }
procedure MakePackageManual;
begin
  if not DirectoryExists(ProjectDir + ManualFolder) and (Project.Types['manual'] <> jdtObject) then
    Exit;
  var Options := ManualOptions;
  Options.KeepLock := True;
  var Facts := autofree ManualFacts;
  var Texts := autofree LoadManualTexts(ProjectDir);
  MakeManual(Options, Facts, Texts);
end;

var
  { lumi manual's arguments }
  ManualAction, ManualFile: string;
  ManualLanguageNames, ManualForms, ManualKeys: TArray<string>;
  ManualMissingOnly, ManualNoHtml, ManualNoShots: Boolean;

procedure ManualUsage;
begin
  WriteLn('usage: lumi manual [project dir] [--lang=ko] [--form=TForm ...] [--no-html] [--no-shots] [--json] | ' +
    'lumi manual facts [project dir] [--lang=ko] [--form=TForm ...] [--missing] | ' +
    'lumi manual check [project dir] [--lang=ko] [--json] | ' +
    'lumi manual set [project dir] [--lang=ko] [--file=texts.json] [--json] | ' +
    'lumi manual accept [project dir] <TForm.Key ...> [--lang=ko] | ' +
    'lumi manual rename [project dir] <TForm.Old> <TForm.New> | ' +
    'lumi manual page [project dir] <TForm> [--lang=ko]');
  Halt(2);
end;

{ the action, the project's folder, the options; what is left is the keys }
procedure ReadManualArguments;
begin
  var First := 2;
  ManualAction := LowerCase(ParamStr(2));
  if (ManualAction = 'facts') or (ManualAction = 'check') or (ManualAction = 'set') or (ManualAction = 'accept') or
    (ManualAction = 'rename') or (ManualAction = 'page') then
    First := 3
  else
    ManualAction := 'generate';
  for var I := First to ParamCount do
  begin
    var Argument := ParamStr(I);
    if Argument = '--json' then
      JsonOut := True
    else if Argument = '--missing' then
      ManualMissingOnly := True
    else if Argument = '--no-html' then
      ManualNoHtml := True
    else if Argument = '--no-shots' then
      ManualNoShots := True
    else if Argument.StartsWith('--lang=') then
      ManualLanguageNames := ManualLanguageNames + [Copy(Argument, Length('--lang=') + 1, MaxInt)]
    else if Argument.StartsWith('--form=') then
      ManualForms := ManualForms + [Copy(Argument, Length('--form=') + 1, MaxInt)]
    else if Argument.StartsWith('--file=') then
      ManualFile := Copy(Argument, Length('--file=') + 1, MaxInt)
    else if Argument.StartsWith('--format=') then
      MessageFormat := LowerCase(Copy(Argument, Length('--format=') + 1, MaxInt))
    else if Argument.StartsWith('--') then
      ManualUsage
    else if (ProjectDir = '') and (Length(ManualKeys) = 0) and IsProjectFileName(Argument) and FileExists(Argument) then
      ProjectDir := ExtractFilePath(ExpandFileName(Argument))
    else if (ProjectDir = '') and (Length(ManualKeys) = 0) and DirectoryExists(Argument) then
      ProjectDir := Argument
    else
      ManualKeys := ManualKeys + [Argument];
  end;

  var KeyCount := Length(ManualKeys);
  if ManualAction = 'accept' then
  begin
    if KeyCount = 0 then
      ManualUsage;
  end
  else if KeyCount <> (if ManualAction = 'rename' then 2 else if ManualAction = 'page' then 1 else 0) then
  begin
    if (ManualAction <> 'rename') and (ManualAction <> 'page') then
      WriteLn('no folder ' + ManualKeys[0]);
    ManualUsage;
  end;
  if ((ManualAction = 'set') or (ManualAction = 'page')) and (Length(ManualLanguageNames) > 1) then
    ManualUsage;
end;

{ --file, else standard input }
function ReadManualInput: string;
begin
  var Bytes: TBytes := nil;
  if ManualFile <> '' then
  begin
    var Input_ := autofree TFileStream.Create(ManualFile, fmOpenRead or fmShareDenyWrite);
    SetLength(Bytes, Input_.Size);
    if Length(Bytes) > 0 then
      Input_.ReadBuffer(Bytes[0], Length(Bytes));
  end
  else
  begin
    var Input_ := autofree THandleStream.Create(GetStdHandle(STD_INPUT_HANDLE));
    var Buffer: array[0..8191] of Byte;
    repeat
      var Count := Input_.Read(Buffer, SizeOf(Buffer));
      if Count <= 0 then
        Break;
      var Length_ := Length(Bytes);
      SetLength(Bytes, Length_ + Count);
      Move(Buffer[0], Bytes[Length_], Count);
    until False;
  end;
  if (Length(Bytes) >= 3) and (Bytes[0] = $EF) and (Bytes[1] = $BB) and (Bytes[2] = $BF) then
    Delete(Bytes, 0, 3);
  Result := TEncoding.UTF8.GetString(Bytes);
end;

{ an array of objects: key, text, label, base, source }
function ManualTextItems: TArray<TManualTextItem>;
begin
  Result := nil;
  { the reader takes an object: the array in one }
  var Root: TJsonObject := nil;
  try
    try
      Root := ParseJsonObject('{"texts":' + ReadManualInput + '}');
    except
      on EJsonException do
        Root := nil;
    end;
    if (Root = nil) or (Root.Types['texts'] <> jdtArray) then
      raise EManualError.Create('the texts are a JSON array: [{"key":"TForm.Button","text":"..."}]');
    Result := ManualTextItemsOf(Root.A['texts']);
  finally
    Root.Free;
  end;
end;

{ lumi manual: docs\design\manual-generator.md, help\platform-reference.md.
  (none) the pages into out\manual and, as HTML, the program's data\manual; facts what the forms say, as JSON; check what
  is wrong with the texts; set texts from JSON (an AI's); accept texts as right for what their targets are now; rename a
  target's key in the texts; page a form's text file with an empty section for each item without a text }
function ManualCommand: Boolean;
begin
  LoadProject;
  { asked for by name: not hidden with the compiler's }
  ProjectHideWarnings := False;
  ProjectHideHints := False;
  var Options := ManualOptions;
  Options.OnlyLanguages := ManualLanguageNames;
  Options.OnlyForms := ManualForms;
  Options.AllHints := True;
  if ManualNoHtml then
    Options.HtmlDir := '';
  if ManualNoShots then
    Options.Screenshots := False;
  var Facts := autofree ManualFacts;
  var Texts := autofree LoadManualTexts(ProjectDir);
  var Languages := ManualLanguages(Facts, Texts, Options);
  for var FormClass in ManualForms do
    if Facts.FindForm(FormClass) = nil then
      raise EManualError.Create('no form ' + FormClass);

  if ManualAction = 'facts' then
  begin
    { the answer is the JSON alone: what could not be read goes to standard error }
    SetTextCodePage(ErrOutput, CP_UTF8);
    AddManualDiagnostics(Texts.Diagnostics + Facts.Diagnostics);
    for var Diagnostic in Diags do
      WriteLn(ErrOutput, DiagText(Diagnostic));
    WriteLn(ManualFactsJson(ProjectNameOf(ProjectDir), Facts, Texts, Languages, ManualForms, ManualMissingOnly));
    Halt(if ErrorCount = 0 then 0 else 1);
  end;

  if (ManualAction = 'generate') or (ManualAction = 'check') then
  begin
    AddManualDiagnostics(CheckManual(Facts, Texts, Options));
    if ManualAction = 'check' then
      Exit(True);
    { a text or the lock that cannot be read: nothing is made }
    if ErrorCount > 0 then
      Exit(False);
    MakeManual(Options, Facts, Texts);
    Exit(True);
  end;

  AddManualDiagnostics(Texts.Diagnostics);
  if Texts.Broken then
    Exit(False);
  Result := True;
  if ManualAction = 'set' then
  begin
    var Answers := SetManualTexts(Facts, Texts, Languages[0], ManualTextItems);
    ManualResults := ManualResultsJson(Answers);
    for var Answer in Answers do
    begin
      Say('  ' + Answer.Key + ': ' + Answer.Status + (if Answer.Reason <> '' then ' (' + Answer.Reason + ')' else ''));
      Result := Result and (Answer.Status = 'written');
    end;
  end
  else if ManualAction = 'accept' then
  begin
    var Count: Integer;
    for var Key in AcceptManualTexts(Facts, Texts, Languages, ManualKeys, Count) do
      AddDiag(ProjectDir, 0, 0, 'error', 'LUMI0000', 'no text of ' + Key + ' to accept');
    ManualOutput := JsonObjectOf(['accepted', Count]);
    Say('  ' + IntToStr(Count) + ' accepted');
  end
  else if ManualAction = 'rename' then
  begin
    { a typing mistake would leave the text without a target }
    if Facts.FindTarget(ManualKeys[1]) = nil then
      raise EManualError.Create('no ' + ManualKeys[1] + ' in the forms');
    var Count := RenameManualKey(Texts, ManualKeys[0], Facts.FindTarget(ManualKeys[1]).FullKey);
    ManualOutput := JsonObjectOf(['headings', Count]);
    Say('  ' + IntToStr(Count) + ' headings renamed');
  end
  else
  begin
    var FileName := AddManualPage(Facts, Texts, Languages[0], ManualKeys[0]);
    ManualOutput := JsonObjectOf(['file', FileName]);
    Say('  ' + FileName);
  end;
end;

{ ---- service projects (docs\design\server-architecture.md) ---- }

const
  { the document the clients out there were made for; kept with the sources }
  PublishedApi = 'openapi.json';

function ReadJsonFile(const AFileName: string): TJsonObject;
begin
  var Lines := autofree TStringList.Create;
  Lines.LoadFromFile(AFileName, TEncoding.UTF8);
  Result := ParseJsonObject(Lines.Text);
  if Result = nil then
    raise Exception.Create(AFileName + ' is not a JSON object');
end;

{ what the built package's routes say, asked of lumiserver, which runs the package's code to find out; the caller's to
  free. nil: something is wrong with them, told as a diagnostic }
function ServiceApi: TJsonObject;
begin
  Result := nil;
  Say('  look at the service''s routes');
  var ApiFile := ConfigDir + PublishedApi;
  ForceDirectories(ConfigDir);
  DeleteFile(ApiFile);
  var Output := '';
  RunTool(RuntimeDir + 'lumiserver.exe', ['describe', OutputExe, '--json', '--openapi', ApiFile], OutDir, Output);
  if FileExists(ApiFile) then
    Exit(ReadJsonFile(ApiFile));

  { a service may write to the console by itself, before the report }
  var Report_ := ParseJsonObject(Copy(Output, LastDelimiter(#10, TrimRight(Output)) + 1, MaxInt));
  try
    if (Report_ = nil) or (Report_.A['errors'].Count = 0) then
      AddDiag(ProjectDir + JStr(Project, 'main'), 0, 0, 'error', 'LUMI0080', 'lumiserver cannot look at the package: ' +
        Trim(Output))
    else
      for var I := 0 to Report_.A['errors'].Count - 1 do
        AddDiag(ProjectDir + JStr(Project, 'main'), 0, 0, 'error', 'LUMI0080', Report_.A['errors'].S[I]);
  finally
    Report_.Free;
  end;
end;

procedure CheckPublishedApi(AApi: TJsonObject);
begin
  if not FileExists(ProjectDir + PublishedApi) then
    Exit;
  var Published := autofree ReadJsonFile(ProjectDir + PublishedApi);
  for var Change in BreakingChanges(Published, AApi) do
    AddDiag(ProjectDir + PublishedApi, 0, 0, 'error', 'LUMI0081', Change.Place + ' ' + Change.Text +
      ' (lumi client publishes the change)');
end;

{ ADefault: where the unit goes when --out does not say }
function WriteClientUnit(AApi: TJsonObject; const ADefault: string): Boolean;
begin
  Result := False;
  var FileName := ExpandFileName(if ClientFile <> '' then ClientFile else ADefault);
  try
    var Text := ClientUnit(AApi, ChangeFileExt(ExtractFileName(FileName), ''));
    ForceDirectories(ExtractFileDir(FileName));
    WriteUtf8(FileName, Text);
    OutputExe := FileName;
    Say('  ' + FileName);
    Result := True;
  except
    on E: EApiClient do
      AddDiag(FileName, 0, 0, 'error', 'LUMI0082', E.Message);
  end;
end;

{ after a build that succeeded }
function ServiceCommand(const ACommand: string): Boolean;
begin
  var Api := autofree ServiceApi;
  Result := Api <> nil;
  if not Result then
    Exit;
  if ACommand = 'check' then
    CheckPublishedApi(Api);
  if ACommand = 'client' then
  begin
    var Named := JStr(Project, 'client');
    Result := WriteClientUnit(Api, ProjectDir + (if Named <> '' then Named else 'client\' + ApiTitle(Api) + '.Client.pas'));
    if Result then
      WriteUtf8(ProjectDir + PublishedApi, Api.ToJSON(False).TrimRight + #13#10);
  end;
end;

{ the WSL distribution a program for Linux runs in }
function LinuxDistribution: string;
begin
  Result := WslDistribution('');
end;

function RunService: Boolean;
begin
  var Config := ExpandFileName(ProjectDir + JStr(Project, 'server'));
  if not FileExists(Config) then
  begin
    AddDiag(Config, 0, 0, 'error', 'LUMI0083', 'the server''s configuration ("server" of the project) is not there');
    Exit(False);
  end;
  Flush(Output);
  var Server := RuntimeDir + 'lumiserver.exe';
  var Services := ExcludeTrailingPathDelimiter(OutDir);
  var Code: Cardinal := 0;
  if Target = btLinux64 then
  begin
    Server := LinuxPrograms + 'lumiserver';
    if not FileExists(Server) then
    begin
      AddDiag(Server, 0, 0, 'error', 'LUMI0084', 'the server is not in the library for Linux: lumi lib add <the folder of ' +
        'lumiServer> --target=linux64');
      Exit(False);
    end;
    var Distribution := LinuxDistribution;
    Code := RunAttached(WslExe, WslArguments(Distribution, ExtractFileDir(Config), Server, ['run',
      WslPath(Distribution, Config), '--services', WslPath(Distribution, Services), '--developer']), ExtractFileDir(Config));
  end
  else
    Code := RunAttached(Server, ['run', Config, '--services', Services, '--developer'], ExtractFileDir(Config));
  Result := Code = 0;
  if not Result then
    AddDiag(Config, 0, 0, 'error', 'LUMI0083', Format('lumiserver ended with %d', [Code]));
end;

procedure ConvertSqlMappers;
begin
  if Project.Types['sqlMappers'] <> jdtArray then
    Exit;
  for var I := 0 to Project.A['sqlMappers'].Count - 1 do
  begin
    var Folder := ExcludeTrailingPathDelimiter(ProjectDir + Project.A['sqlMappers'].S[I]);
    try
      var Xml := SqlFolderToMapperXml(Folder);
      var Target := Folder + '.mapper.xml';
      var Lines := TStringList.Create;
      try
        var Existing := '';
        if FileExists(Target) then
        begin
          Lines.LoadFromFile(Target, TEncoding.UTF8);
          Existing := Lines.Text;
        end;
        Lines.Text := Xml;
        if Existing <> Lines.Text then
        begin
          Lines.WriteBOM := False;
          Lines.SaveToFile(Target, TEncoding.UTF8);
          Say('  sql mapper ' + ExtractFileName(Target));
        end;
      finally
        Lines.Free;
      end;
    except
      on E: Exception do
        AddDiag(Folder, 0, 0, 'error', 'LUMI0030', 'sqlMappers: ' + E.Message);
    end;
  end;
end;

{ lumi imports <folder>: the files there that a clean Windows does not load (LumiDeploy.FolderProblems); exit code 1 when
  there are any. tools\installer\stage.ps1 checks what goes into the installer with it }
procedure ImportsCommand;
begin
  { how many words is looked at in LumiArguments }
  if not DirectoryExists(ParamStr(2)) then
  begin
    WriteLn('lumi imports: no folder ' + ParamStr(2));
    Halt(2);
  end;
  var Problems := FolderProblems(ExpandFileName(ParamStr(2)));
  for var Problem in Problems do
    WriteLn(Problem);
  Halt(if Length(Problems) > 0 then 1 else 0);
end;

{ lumi new --list [--json]: the kinds and templates a project can be made from }
procedure ListProjectKinds(const ALanguage: string; AJson: Boolean);
const
  About: array[0..High(NewProjectKinds)] of string = ('a Windows program with a form', 'a console program',
    'a LumiTests unit test program', 'a DLL', 'an ActiveX control (.ocx) with one active form', 'a package (.fpk)');
begin
  var Ids: TArray<string> := nil;
  var Titles: TArray<string> := nil;
  var Descriptions: TArray<string> := nil;
  var Sources: TArray<string> := nil;
  for var I := 0 to High(NewProjectKinds) do
  begin
    Ids := Ids + [NewProjectKinds[I]];
    Titles := Titles + [NewProjectKinds[I]];
    Descriptions := Descriptions + [About[I]];
    Sources := Sources + ['kind'];
  end;
  for var Template in ProjectTemplates(ExtractFilePath(ParamStr(0)), ALanguage) do
  begin
    Ids := Ids + [Template.Id];
    Titles := Titles + [Template.Title];
    Descriptions := Descriptions + [Template.Description];
    Sources := Sources + [if SameText(ExtractFileDir(Template.Folder), UserTemplatesFolder) then 'user' else 'template'];
  end;
  if AJson then
  begin
    var Doc := autofree TJsonObject.Create;
    for var I := 0 to High(Ids) do
    begin
      var Item := Doc.A['kinds'].AddObject;
      Item.S['id'] := Ids[I];
      Item.S['source'] := Sources[I];
      Item.S['title'] := Titles[I];
      Item.S['description'] := Descriptions[I];
    end;
    WriteLn(Doc.ToJSON(True));
    Exit;
  end;
  for var I := 0 to High(Ids) do
    WriteLn(Format('%-16s %-9s %s', [Ids[I], Sources[I], Descriptions[I]]));
end;

{ lumi new <Name> [folder] [--kind=app|console|test | --template=id]: the project in folder\Name (folder: the current
  one) }
{ the forms lumi new and add have made, written as the designer writes them: a template's label sizes are of its
  placeholders, not of the texts put in. Left as made where there is no design host }
procedure TidyNewForms(const AForms: TStringArray);
begin
  try
    FormsToFormat(AForms, True);
  except
    on E: Exception do
      ;
  end;
end;

{ lumi new --with=ci: the workflow of the repository the new project is in; one there is the user's and stays }
procedure WriteCiWorkflow(const AFolder: string);
begin
  var Repository := RepositoryOf(AFolder);
  var Workflow := WorkflowFileOf(Repository);
  if FileExists(Workflow) then
  begin
    WriteLn('new: ', Workflow, ' is there already and is kept (lumi ci init --force writes it again)');
    Exit;
  end;
  ForceDirectories(ExtractFilePath(Workflow));
  WriteUtf8(Workflow, WorkflowText(CiProjectsIn(AFolder, Repository), LumiVersion));
  WriteLn('new: ', Workflow);
end;

{ ends a command that could not do what it was asked: exit 1 and why, with --json as a diagnostic }
procedure FailCommand(const ACommand, AProblem: string);
begin
  if JsonOut then
  begin
    AddDiag('', 0, 0, 'error', 'LUMI0014', AProblem);
    Report(ACommand, False);
  end
  else
    WriteLn(ACommand, ': ', AProblem);
  Halt(1);
end;

procedure NewCommand;
begin
  var Name := '';
  var Parent := '';
  var Kind := '';
  var TemplateId := '';
  var StyleId := '';
  var WithParts := '';
  var List := False;
  var Json := False;
  { the language of a template's texts and the version information: Windows' }
  var Language := if (GetUserDefaultUILanguage and $3FF) = $12 then 'ko' else 'en';
  var Details := Default(TNewProjectDetails);
  Details.Version := '';
  for var I := 2 to ParamCount do
  begin
    var Argument := ParamStr(I);
    var Value := Copy(Argument, Pos('=', Argument) + 1, MaxInt);
    if Argument.StartsWith('--kind=') then
      Kind := Value
    else if Argument.StartsWith('--template=') then
      TemplateId := Value
    else if Argument.StartsWith('--style=') then
      StyleId := Value
    else if Argument.StartsWith('--with=') then
      WithParts := WithParts + ',' + LowerCase(Value)
    else if Argument.StartsWith('--title=') then
      Details.Title := Value
    else if Argument.StartsWith('--description=') then
      Details.Description := Value
    else if Argument.StartsWith('--company=') then
      Details.Company := Value
    else if Argument.StartsWith('--version=') then
      Details.Version := Value
    else if Argument.StartsWith('--lang=') then
      Language := LowerCase(Value)
    else if Argument = '--list' then
      List := True
    else if Argument = '--json' then
    begin
      Json := True;
      JsonOut := True;
    end
    else if Name = '' then
      Name := Argument
    else
      Parent := Argument;
  end;
  try
    if List then
    begin
      ListProjectKinds(Language, Json);
      Halt(0);
    end;
    if Name = '' then
      raise Exception.Create('the project needs a name: lumi new <Name> (lumi new --list shows what it can be)');
    if (Kind <> '') and (TemplateId <> '') then
      raise Exception.Create('--kind or --template, not both');
    for var Part in WithParts.Split([','], TStringSplitOptions.ExcludeEmpty) do
      if (Part <> 'tests') and (Part <> 'ci') then
        raise Exception.Create('--with: tests, ci or both, not ' + Part);
    var Folder := ExpandFileName(TPath.Combine(if Parent = '' then GetCurrentDir else Parent, Name));
    var Bin := ExtractFilePath(ParamStr(0));
    var LanguageId := if Language = 'ko' then 1042 else 1033;
    Details.Name := Name;
    { looked up before anything is made }
    var Style := Default(TAppStyle);
    if StyleId <> '' then
      Style := FindAppStyle(Bin, Language, StyleId);
    if (StyleId <> '') and (Kind <> '') and (Kind <> 'app') then
      raise Exception.Create('--style is for a program with forms, not for --kind=' + Kind);
    { a kind's name given as the template's is that kind }
    for var Known in NewProjectKinds do
      if SameText(Known, TemplateId) then
      begin
        Kind := Known;
        TemplateId := '';
      end;
    if TemplateId <> '' then
    begin
      var Found := False;
      for var Template in ProjectTemplates(Bin, Language) do
        if SameText(Template.Id, TemplateId) then
        begin
          Found := True;
          if Details.Title = '' then
            Details.Title := Name;
          if Details.Version = '' then
            Details.Version := '1.0.0';
          CreateFromTemplate(Folder, Template, Details, Bin, LanguageId);
          Break;
        end;
      if not Found then
        raise Exception.Create('no template ' + TemplateId + ' (lumi new --list)');
    end
    else
    begin
      CreateNewProject(Folder, Name, if Kind = '' then 'app' else Kind, Bin, Details.Title, Details.Description);
      if (Details.Title <> '') or (Details.Description <> '') or (Details.Company <> '') or (Details.Version <> '') then
        WriteProjectDetails(Folder, Details, LanguageId);
    end;
    if StyleId <> '' then
      ApplyAppStyle(Folder, Style, False, var Kept);
    var Made := autofree TStringList.Create;
    FindFilesBelow(Folder, '*.form', Made);
    TidyNewForms(Made.ToStringArray);
    WriteLn('new: ', Folder);
    var Parts := WithParts.Split([','], TStringSplitOptions.ExcludeEmpty);
    { a test project has its tests already }
    if MatchStr('tests', Parts) and (TemplateProjectKind(Folder, '') <> 'test') and (Kind <> 'test') then
    begin
      AddTestProject(Folder, '', True);
      WriteLn('new: ', TPath.Combine(Folder, 'tests'));
    end;
    { after the tests: the workflow runs them too }
    if MatchStr('ci', Parts) then
      WriteCiWorkflow(Folder);
    Halt(0);
  except
    on E: Exception do
      FailCommand('new', E.Message);
  end;
end;

{ lumi add form|frame|datamodule|dialog|unit|test|testscript <Name> [project] : into the project that is there }
procedure AddCommand;
begin
  var Kind := '';
  var Name := '';
  var Folder := '';
  var UnitName := '';
  var Tests := '';
  var Template := '';
  var Language := if (GetUserDefaultUILanguage and $3FF) = $12 then 'ko' else 'en';
  var Create := False;
  var Json := False;
  for var I := 2 to ParamCount do
  begin
    var Argument := ParamStr(I);
    var Value := Copy(Argument, Pos('=', Argument) + 1, MaxInt);
    if Argument.StartsWith('--unit=') then
      UnitName := Value
    else if Argument.StartsWith('--tests=') then
      Tests := Value
    else if Argument.StartsWith('--template=') then
      Template := Value
    else if Argument.StartsWith('--lang=') then
      Language := Value
    else if Argument = '--create' then
      Create := True
    else if Argument = '--json' then
    begin
      Json := True;
      JsonOut := True;
    end
    else if Kind = '' then
      Kind := Argument
    else if Name = '' then
      Name := Argument
    else
      Folder := Argument;
  end;
  if IsProjectFileName(Folder) and FileExists(Folder) then
    Folder := ExtractFilePath(ExpandFileName(Folder));
  try
    if Name = '' then
      raise Exception.Create('lumi add form|frame|datamodule|dialog|unit|test|testscript <Name> [project]');
    if Folder = '' then
      Folder := GetCurrentDir;
    { a dialog from the object repository: the user's items, then the shipped ones }
    var Files := if SameText(Kind, 'dialog') then AddDialog(Folder, Name, UnitName, Template, Language,
        [TPath.Combine(ExtractFileDir(UserTemplatesFolder), 'repository'), ExtractFilePath(ParamStr(0)) + 'data\repository'])
      else AddToProject(Folder, Kind, Name, UnitName, Tests, Create);
    var Forms: TStringArray := nil;
    for var FileName in Files do
      if SameText(ExtractFileExt(FileName), '.form') then
        Forms := Forms + [ExpandFileName(TPath.Combine(Folder, FileName))];
    TidyNewForms(Forms);
    if Json then
    begin
      var Doc := autofree TJsonObject.Create;
      Doc.B['ok'] := True;
      for var FileName in Files do
        Doc.A['files'].Add(FileName);
      WriteLn(Doc.ToJSON(True));
    end
    else
      for var FileName in Files do
        WriteLn('add: ', FileName);
    Halt(0);
  except
    on E: Exception do
      FailCommand('add', E.Message);
  end;
end;

{ lumi style list | apply <id> [project]: the looks an application can take (LumiStyles) }
procedure StyleCommand;
begin
  var Language := if (GetUserDefaultUILanguage and $3FF) = $12 then 'ko' else 'en';
  var Words: TArray<string> := nil;
  var Json := False;
  for var I := 2 to ParamCount do
  begin
    var Argument := ParamStr(I);
    if Argument = '--json' then
    begin
      Json := True;
      JsonOut := True;
    end
    else if Argument.StartsWith('--lang=') then
      Language := LowerCase(Copy(Argument, Length('--lang=') + 1, MaxInt))
    else
      Words := Words + [Argument];
  end;
  var Bin := ExtractFilePath(ParamStr(0));
  try
    if SameText(Words[0], 'list') then
    begin
      var Doc := autofree TJsonObject.Create;
      Doc.B['ok'] := True;
      for var Style in AppStyles(Bin, Language) do
        if Json then
          Doc.A['styles'].Add(JsonObjectOf(['id', Style.Id, 'title', Style.Title, 'description', Style.Description,
            'file', Style.FileName]))
        else
          WriteLn(Style.Id.PadRight(12), Style.Title, ' - ', Style.Description);
      if Json then
        WriteLn(Doc.ToJSON(True));
    end
    else
    begin
      var Style := FindAppStyle(Bin, Language, Words[1]);
      var Word := if Length(Words) > 2 then Words[2] else '';
      var Folder := ExpandFileName(if Word = '' then GetCurrentDir else Word);
      if IsProjectFileName(Folder) and FileExists(Folder) then
        Folder := ExtractFileDir(Folder);
      var Kept: string;
      var Sheet := ApplyAppStyle(Folder, Style, True, Kept);
      if Json then
      begin
        var Doc := autofree JsonObjectOf(['ok', True, 'style', Style.Id, 'file', Sheet]);
        WriteLn(Doc.ToJSON(True));
      end
      else
        WriteLn('style: ', Style.Id, ' -> ', Sheet, if Kept <> '' then ' (what was there: app.css.bak)' else '');
    end;
    Halt(0);
  except
    on E: Exception do
      FailCommand('style', E.Message);
  end;
end;

{ the words of a command on a project: its plain words and its options; --json sets JsonOut }
procedure ReadProjectWords(out AWords, AOptions: TArray<string>);
begin
  AWords := nil;
  AOptions := nil;
  for var I := 2 to ParamCount do
    if ParamStr(I) = '--json' then
      JsonOut := True
    else if ParamStr(I).StartsWith('--') then
      AOptions := AOptions + [ParamStr(I)]
    else
      AWords := AWords + [ParamStr(I)];
end;

{ the folder of the project a word names: a folder or its project file; '' the current folder }
function ProjectFolderOf(const AWord: string): string;
begin
  Result := ExpandFileName(if AWord = '' then GetCurrentDir else AWord);
  if IsProjectFileName(Result) and FileExists(Result) then
    Result := ExtractFileDir(Result);
end;

{ lumi remove <Unit|Form> [project] and lumi rename <Old> <New> [project] (LumiProjectEdit) }
procedure ChangeCommand(const ACommand: string);
begin
  var Words, Options: TArray<string>;
  ReadProjectWords(Words, Options);
  var UnitName := '';
  var DeleteFiles := False;
  for var Option in Options do
    if Option = '--delete' then
      DeleteFiles := True
    else if Option.StartsWith('--unit=') then
      UnitName := Copy(Option, Length('--unit=') + 1, MaxInt);
  var Names := if ACommand = 'remove' then 1 else 2;
  try
    var Folder := ProjectFolderOf(if Length(Words) > Names then Words[Names] else '');
    var Change := if ACommand = 'remove' then RemoveFromProject(Folder, Words[0], DeleteFiles)
      else RenameInProject(Folder, Words[0], Words[1], UnitName);
    if JsonOut then
    begin
      var Doc := autofree TJsonObject.Create;
      Doc.B['ok'] := True;
      for var FileName in Change.Changed do
        Doc.A['files'].Add(FileName);
      for var FileName in Change.Deleted do
        Doc.A['deleted'].Add(FileName);
      for var Note in Change.Notes do
        Doc.A['notes'].Add(Note);
      WriteLn(Doc.ToJSON(True));
    end
    else
    begin
      for var FileName in Change.Changed do
        WriteLn(ACommand, ': ', FileName);
      for var FileName in Change.Deleted do
        WriteLn(ACommand, ': deleted ', FileName);
      for var Note in Change.Notes do
        WriteLn(ACommand, ': warning: ', Note);
    end;
    Halt(0);
  except
    on E: Exception do
      FailCommand(ACommand, E.Message);
  end;
end;

{ lumi info [project] [--json] }
procedure InfoCommand;
begin
  var Words, Options: TArray<string>;
  ReadProjectWords(Words, Options);
  try
    var Doc := autofree ProjectInfo(ProjectFolderOf(if Length(Words) > 0 then Words[0] else ''));
    if JsonOut then
      WriteLn(Doc.ToJSON(False))
    else
    begin
      for var Key in ['name', 'kind', 'main', 'projectFile', 'configuration', 'version', 'outputDir'] do
        if Doc.S[Key] <> '' then
          WriteLn(Format('%-15s %s', [Key, Doc.S[Key]]));
      for var Key in ['configurations', 'paths', 'packages', 'loadedPackages', 'requires', 'defines', 'autoCreate'] do
        if Doc.Contains(Key) and (Doc.A[Key].Count > 0) then
        begin
          var Items := '';
          for var I := 0 to Doc.A[Key].Count - 1 do
            Items := Items + (if I = 0 then '' else ', ') + Doc.A[Key].S[I];
          WriteLn(Format('%-15s %s', [Key, Items]));
        end;
      for var I := 0 to Doc.A['units'].Count - 1 do
      begin
        var Item := Doc.A['units'].O[I];
        WriteLn(Format('unit            %-20s %s', [Item.S['name'], Item.S['file']]) +
          (if Item.Contains('form') then '  (' + Item.S['form'] + ': ' + Item.S['class'] + ')' else ''));
      end;
    end;
    Halt(0);
  except
    on E: Exception do
      FailCommand('info', E.Message);
  end;
end;

{ lumi completion [powershell] }
procedure CompletionCommand;
begin
  if (ParamCount >= 2) and not SameText(ParamStr(2), 'powershell') then
  begin
    WriteLn('completion: only powershell');
    Halt(2);
  end;
  WriteLn(CompletionScript);
  Halt(0);
end;

{ lumi doctor [project] [--json]: exit 1 when something stops a build }
procedure DoctorCommand(const APlatform, AToolchain: string);
begin
  var Project := '';
  var Json := False;
  for var I := 2 to ParamCount do
    if ParamStr(I) = '--json' then
      Json := True
    else
      Project := ExpandFileName(ParamStr(I));
  if IsProjectFileName(Project) and FileExists(Project) then
    Project := ExtractFilePath(Project);
  { the current folder, when it holds a project }
  if (Project = '') and HasProjectFile(GetCurrentDir) then
    Project := GetCurrentDir;
  var Checks := DoctorChecks(APlatform, AToolchain, Project);
  var Failed := False;
  for var Check in Checks do
    Failed := Failed or (Check.Level = 'error');
  if Json then
  begin
    var Doc := autofree TJsonObject.Create;
    Doc.B['ok'] := not Failed;
    for var Check in Checks do
    begin
      var Item := Doc.A['checks'].AddObject;
      Item.S['name'] := Check.Name;
      Item.S['level'] := Check.Level;
      Item.S['detail'] := Check.Detail;
    end;
    WriteLn(Doc.ToJSON(True));
  end
  else
    for var Check in Checks do
      WriteLn(Format('%-8s %-17s %s', [Check.Level, Check.Name, Check.Detail]));
  Halt(if Failed then 1 else 0);
end;

{ lumi clean [project] [--all] [--dry-run] [--json]: the build's output and the leftovers beside the sources removed
  (LumiClean) }
procedure CleanCommand;
begin
  var Target := '';
  var All := False;
  var DryRun := False;
  for var I := 2 to ParamCount do
    if ParamStr(I) = '--all' then
      All := True
    else if ParamStr(I) = '--dry-run' then
      DryRun := True
    else if ParamStr(I) = '--json' then
      JsonOut := True
    else if not ParamStr(I).StartsWith('--') then
      Target := ParamStr(I);
  try
    Target := ExpandFileName(if Target = '' then GetCurrentDir else Target);
    var Folder := ExcludeTrailingPathDelimiter(if IsProjectFileName(Target) then ExtractFileDir(Target) else Target);
    var Items := CleanPlan(Folder, All);
    if not DryRun then
      CleanRemove(Items);
    var Failed := 0;
    var Total: Int64 := 0;
    var List := TJsonArray.Create;
    for var Item in Items do
    begin
      var Name := ExtractRelativePath(IncludeTrailingPathDelimiter(Folder), Item.Path) + (if Item.IsFolder then '\' else '');
      if Item.Error <> '' then
        Inc(Failed)
      else
        Inc(Total, Item.Size);
      List.Add(JsonObjectOf(['path', Name, 'size', Item.Size, 'error', Item.Error]));
      if not JsonOut then
        WriteLn(if Item.Error <> '' then 'not removed: ' + Name + ' (' + Item.Error + ')'
          else (if DryRun then 'would remove: ' else 'removed: ') + Name);
    end;
    if JsonOut then
    begin
      var Answer := autofree JsonObjectOf(['ok', Failed = 0, 'dryRun', DryRun, 'bytes', Total]);
      Answer.A['items'] := List;
      WriteLn(Answer.ToJSON);
    end
    else
    begin
      List.Free;
      if Length(Items) = 0 then
        WriteLn('clean: nothing to remove')
      else
        WriteLn(Format('clean: %d item(s), %.1f MB%s', [Length(Items) - Failed, Total / (1024 * 1024),
          if DryRun then ' (nothing was removed: --dry-run)' else '']));
    end;
    Halt(if Failed = 0 then 0 else 1);
  except
    on E: Exception do
    begin
      WriteLn('clean: ', E.Message);
      Halt(1);
    end;
  end;
end;

{ lumi agents [folder] [--force]: AGENTS.md for a project that is there already }
procedure AgentsCommand;
begin
  var Dir := '';
  var Force := False;
  for var I := 2 to ParamCount do
    if ParamStr(I) = '--force' then
      Force := True
    else if not ParamStr(I).StartsWith('--') then
      Dir := ParamStr(I);
  try
    Dir := ExpandFileName(if Dir = '' then GetCurrentDir else Dir);
    WriteLn(AddAgentsFile(Dir, Force));
    Halt(0);
  except
    on E: Exception do
    begin
      WriteLn('agents: ', E.Message);
      Halt(1);
    end;
  end;
end;

{ lumi api <Name> [--examples=n]: a type, a member or a routine, as JSON; the current folder's project is searched too }
procedure ApiCommand;
begin
  var Words: TArray<string> := nil;
  var Examples := 3;
  var Brief := False;
  var Search := False;
  for var I := 2 to ParamCount do
    if ParamStr(I).StartsWith('--examples=') then
      Examples := StrToIntDef(Copy(ParamStr(I), 12, MaxInt), 3)
    else if ParamStr(I) = '--brief' then
      Brief := True
    else if ParamStr(I) = '--search' then
      Search := True
    else if not ParamStr(I).StartsWith('--') then
      Words := Words + [ParamStr(I)];
  try
    var Project := if ProjectFileOf(GetCurrentDir) <> '' then GetCurrentDir else '';
    var Root := ExpandFileName(ExtractFilePath(ParamStr(0)) + '..\');
    if Search then
      WriteLn(SearchApi(Root, Project, Words))
    else
    begin
      if Length(Words) <> 1 then
        raise Exception.Create('one name (several words: --search)');
      WriteLn(LookupApi(Root, Project, Words[0], Examples, Brief));
    end;
    Halt(0);
  except
    on E: Exception do
    begin
      WriteLn('api: ', E.Message);
      Halt(1);
    end;
  end;
end;

{ lumi hierarchy <TType | TType.Member> [--depth=n] [--json]: what comes from a type, in the current folder's project and the
  platform }
procedure HierarchyCommand;
begin
  var Name := '';
  var Depth := 0;
  var AsJson := False;
  for var I := 2 to ParamCount do
    if ParamStr(I) = '--json' then
      AsJson := True
    else if ParamStr(I).StartsWith('--depth=') then
    begin
      if not TryStrToInt(Copy(ParamStr(I), 9, MaxInt), Depth) or (Depth < 1) then
      begin
        WriteLn('hierarchy: --depth needs a number from 1');
        Halt(2);
      end;
    end
    else
      Name := ParamStr(I);
  try
    var Project := if ProjectFileOf(GetCurrentDir) <> '' then GetCurrentDir else '';
    WriteLn(HierarchyOf(ExpandFileName(ExtractFilePath(ParamStr(0)) + '..\'), Project, GetCurrentDir, Name, Depth, AsJson));
    Halt(0);
  except
    on E: Exception do
    begin
      WriteLn('hierarchy: ', E.Message);
      Halt(1);
    end;
  end;
end;

{ lumi form schema [Class ...] | check File.form ... [--json] | fmt File.form ... [--write | --check]:
  the form files without a program built or run - the design host (bin\lumidesign) loads the design packages
  and answers (help/form-syntax.md) }
{ lumi form apply changes.json: what was changed in Figma (the plugin's Export changes) put into the form file,
  which is then checked; --check only says what would change }
procedure ApplyFormChanges;
begin
  var ChangesFile := '';
  var FormFile := '';
  var Check := False;
  for var I := 3 to ParamCount do
    if ParamStr(I).StartsWith('--form=') then
      FormFile := ExpandFileName(Copy(ParamStr(I), Length('--form=') + 1, MaxInt))
    else if ParamStr(I) = '--check' then
      Check := True
    else if not ParamStr(I).StartsWith('--') then
      ChangesFile := ExpandFileName(ParamStr(I));
  if ChangesFile = '' then
  begin
    WriteLn('usage: lumi form apply <changes.lumifigma-changes.json> [--form=File.form] [--check]');
    Halt(2);
  end;
  var Changes := TFile.ReadAllText(ChangesFile, TEncoding.UTF8);
  var Name := FigmaChangesForm(Changes);
  if FormFile = '' then
  begin
    var Found: TArray<string> := nil;
    for var Candidate in TDirectory.GetFiles(GetCurrentDir, '*.form', TSearchOption.soAllDirectories) do
      { what is built, under this folder's own out, is not a source }
      if not (PathDelim + ExtractRelativePath(IncludeTrailingPathDelimiter(GetCurrentDir), Candidate).ToLower)
        .Contains(PathDelim + 'out' + PathDelim) and
        TRegEx.IsMatch(TFile.ReadAllText(Candidate, TEncoding.UTF8), '(?m)^form\s+' + Name + '\s*:') then
        Found := Found + [Candidate];
    if Length(Found) <> 1 then
    begin
      WriteLn(if Found = nil then 'no form file here declares the form ' + Name + ': name it with --form=File.form'
        else 'several form files declare the form ' + Name + ', name one with --form=: ' + string.Join(', ', Found));
      Halt(1);
    end;
    FormFile := Found[0];
  end;
  var Before := TFile.ReadAllText(FormFile, TEncoding.UTF8);
  var Report: TArray<string>;
  var After := ApplyFigmaChanges(Before, Changes, Report);
  WriteLn(FormFile);
  for var Line in Report do
    WriteLn('  ', Line);
  if After = Before then
  begin
    WriteLn('nothing to change');
    Halt(0);
  end;
  if Check then
    Halt(0);
  TFile.WriteAllText(FormFile, After, TEncoding.UTF8);
  var Output: string;
  var Code := RunTool(ExtractFilePath(ParamStr(0)) + 'lumidesign.exe', ['formcheck', FormFile], GetCurrentDir, Output);
  Write(Output);
  Halt(Code);
end;

procedure FormCommand;
var
  Output: string;
begin
  var Sub := LowerCase(ParamStr(2));
  if Sub = 'apply' then
    ApplyFormChanges;
  var HostCommand := if Sub = 'check' then 'formcheck' else if Sub = 'layout' then 'formlayout' else if Sub = 'shot' then 'formshot' else Sub;
  if (HostCommand <> 'schema') and (HostCommand <> 'formcheck') and (HostCommand <> 'formlayout') and
    (HostCommand <> 'formshot') and (HostCommand <> 'fmt') then
  begin
    WriteLn('usage: lumi form schema [Class[.Property] ...] [--brief] | lumi form check File.form ... [--json] | ' +
      'lumi form layout File.form|File.css ... [--json] | lumi form shot File.form ... [--out=folder] | lumi form fmt File.form ... [--write | --check] | ' +
      'lumi form apply <changes.json> [--form=File.form] [--check]');
    Halt(2);
  end;
  var Args: array of string := [HostCommand];
  for var I := 3 to ParamCount do
    Args := Args + [ParamStr(I)];
  var Code := RunTool(ExtractFilePath(ParamStr(0)) + 'lumidesign.exe', Args, GetCurrentDir, Output);
  Write(Output);
  Halt(Code);
end;

{ lumi report check|shot File.lumireport ...: a report template checked, and its pages as pictures, by the design
  host as "lumi form" is }
procedure ReportCommand;
var
  Output: string;
begin
  var Sub := LowerCase(ParamStr(2));
  if (Sub <> 'check') and (Sub <> 'shot') then
  begin
    WriteLn('usage: lumi report check File.lumireport ... [--json] | lumi report shot File.lumireport ... [--out=folder]');
    Halt(2);
  end;
  var Args: array of string := ['report' + Sub];
  for var I := 3 to ParamCount do
    Args := Args + [ParamStr(I)];
  var Code := RunTool(ExtractFilePath(ParamStr(0)) + 'lumidesign.exe', Args, GetCurrentDir, Output);
  Write(Output);
  Halt(Code);
end;

{ The next line of standard input without its end, its bytes as they came: ReadLn converts them to a code page, and a
  character that one does not have is lost. APending keeps what was read past the line. False at the end of the input. }
function ReadInputLine(var APending: RawByteString; out ALine: RawByteString): Boolean;
begin
  var Searched := 1;
  repeat
    for var I := Searched to Length(APending) do
      if APending[I] = #10 then
      begin
        ALine := Copy(APending, 1, I - 1);
        Delete(APending, 1, I);
        Exit(True);
      end;
    Searched := Length(APending) + 1;
    var Buffer: array[0..65535] of AnsiChar;
    var Count: DWORD := 0;
    if not ReadFile(GetStdHandle(STD_INPUT_HANDLE), Buffer, SizeOf(Buffer), Count, nil) or (Count = 0) then
      Break;
    var Chunk: RawByteString;
    SetString(Chunk, PAnsiChar(@Buffer[0]), Count);
    APending := APending + Chunk;
  until False;
  ALine := APending;
  APending := '';
  Result := ALine <> '';
end;

{ A line on standard output as UTF-8. Write goes through the code page of a concatenated AnsiString, and a character that one
  does not have is lost. }
procedure WriteOutputLine(const AText: string);
begin
  var Bytes := TEncoding.UTF8.GetBytes(AText + #10);
  var Done := 0;
  while Done < Length(Bytes) do
  begin
    var Count: DWORD := 0;
    if not WriteFile(GetStdHandle(STD_OUTPUT_HANDLE), Bytes[Done], Length(Bytes) - Done, Count, nil) or (Count = 0) then
      Exit;
    Inc(Done, Count);
  end;
end;

{ lumi mcp [--pid N] [--kind K]: an MCP server on standard input and output (one JSON-RPC message a line) for an
  agent such as the claude CLI (claude mcp add lumi -- lumi mcp). Each request goes to the running IDE's pipe,
  which answers MCP itself (Vcl.CommandServer); a notification goes nowhere. The lumi_ tools (LumiMcpTools) are
  run here, with or without an IDE, and listed beside the IDE's. }
procedure McpCommand;
var
  Kind, Pipe: string;
  Pid: Cardinal;
  Line: RawByteString;
  Answer: RawByteString;
  Message: TJsonObject;
  I: Integer;
begin
  Kind := 'ide';
  Pid := 0;
  I := 2;
  while I <= ParamCount do
  begin
    if (ParamStr(I) = '--kind') and (I < ParamCount) then
    begin
      Kind := ParamStr(I + 1);
      Inc(I);
    end
    else if (ParamStr(I) = '--pid') and (I < ParamCount) then
    begin
      Pid := StrToIntDef(ParamStr(I + 1), 0);
      Inc(I);
    end;
    Inc(I);
  end;
  var Pending: RawByteString := '';
  while ReadInputLine(Pending, Line) do
  begin
    if Trim(Line) = '' then
      Continue;
    Message := ParseJsonObject(UTF8Decode(Line));
    try
      { a notification: no answer }
      if (Message = nil) or not Message.Contains('id') then
        Continue;
      var Id := JText(Message, 'id');
      var Method := JStr(Message, 'method');
      var Params: TJsonObject := if Message.Types['params'] = jdtObject then Message.O['params'] else nil;
      { another kind of program (--kind) offers its own tools alone }
      var Own := Kind = 'ide';
      if Own and (Method = 'tools/call') and IsCliTool(JStr(Params, 'name')) then
      begin
        var Args: TJsonObject := if Params.Types['arguments'] = jdtObject then Params.O['arguments'] else nil;
        var Outcome := autofree CallCliTool(JStr(Params, 'name'), Args, ParamStr(0));
        WriteOutputLine('{"jsonrpc":"2.0","id":' + Id + ',"result":' + Outcome.ToJSON + '}');
      end
      else if InstancePipe(Kind, Pipe, Pid) and PipeRequest(Pipe, Line + #10, Answer) then
      begin
        var Listed: TJsonObject := nil;
        if Own and (Method = 'tools/list') then
          Listed := ParseJsonObject(UTF8Decode(Answer));
        var Holder := autofree Listed;
        if (Holder <> nil) and (Holder.Types['result'] = jdtObject) and (Holder.O['result'].Types['tools'] = jdtArray) then
        begin
          AddCliTools(Holder.O['result'].A['tools']);
          WriteOutputLine(Holder.ToJSON);
        end
        else
          WriteOutputLine(UTF8Decode(Answer).TrimRight);
      end
      else if Method = 'initialize' then
        WriteOutputLine('{"jsonrpc":"2.0","id":' + Id + ',"result":{"protocolVersion":"2025-06-18","capabilities":{"tools":{}},' +
          '"serverInfo":{"name":"lumi","version":"' + LumiVersion + '"}}}')
      else if Method = 'ping' then
        WriteOutputLine('{"jsonrpc":"2.0","id":' + Id + ',"result":{}}')
      else if Method = 'tools/list' then
      begin
        var List := autofree TJsonArray.Create;
        if Own then
          AddCliTools(List);
        WriteOutputLine('{"jsonrpc":"2.0","id":' + Id + ',"result":{"tools":' + List.ToJSON + '}}');
      end
      else if Method = 'tools/call' then
        WriteOutputLine('{"jsonrpc":"2.0","id":' + Id + ',"result":{"content":[{"type":"text","text":"no running ' + Kind +
          '"}],"isError":true}}')
      else
        WriteOutputLine('{"jsonrpc":"2.0","id":' + Id + ',"error":{"code":-32601,"message":"no running ' + Kind + '"}}');
    finally
      Message.Free;
    end;
  end;
  Halt(0);
end;

procedure IdeCommand;
var
  Kind, Action, Target, Args, Pipe: string;
  Pairs: TStringList;
  Request, Answer: RawByteString;
  Data: TJsonObject;
  I: Integer;
begin
  Kind := 'ide';
  { the arguments as Windows splits them (\" a quote): the RTL's ParamStr drops the quotes inside an argument,
    and a JSON argument is all quotes }
  var Count := 0;
  var Parts := CommandLineToArgvW(GetCommandLineW, Count);
  var Words: TArray<string> := nil;
  for var Index := 0 to Count - 1 do
    Words := Words + [string(PPWSTR(PByte(Parts) + Index * SizeOf(Pointer))^)];
  LocalFree(HLOCAL(Parts));
  var ArgCount := High(Words);
  var Arg := function(AIndex: Integer): string
    begin
      Result := if AIndex <= High(Words) then Words[AIndex] else '';
    end;
  Action := LowerCase(Arg(2));
  Target := '';
  Args := '';
  Pairs := TStringList.Create;
  I := 3;
  while I <= ArgCount do
  begin
    if Arg(I) = '--kind' then
    begin
      Kind := Arg(I + 1);
      Inc(I);
    end
    else if Target = '' then
      Target := Arg(I)
    else if Arg(I).StartsWith('{') then
      Args := Arg(I)
    else if Pos('=', Arg(I)) > 1 then
      Pairs.Add(Arg(I));
    Inc(I);
  end;
  if not ((Action = 'commands') or ((Action = 'call') and (Target <> ''))) then
  begin
    WriteLn('usage: lumi ide commands [text] | lumi ide call <command> [args JSON] [--kind K]');
    Halt(2);
  end;
  if not InstancePipe(Kind, Pipe) then
  begin
    WriteLn(ErrOutput, 'no running ', Kind, ' (no live instance in %LOCALAPPDATA%\Lumi\', Kind, ')');
    Halt(1);
  end;
  if Action = 'commands' then
    Request := '{"jsonrpc":"2.0","id":1,"method":"ide/commands"}'
  else
  begin
    if Trim(Args) = '' then
      Args := if Pairs.Count > 0 then ArgsObject(Pairs) else '{}';
    Request := UTF8Encode('{"jsonrpc":"2.0","id":1,"method":"ide/call","params":{"command":"' + Target + '","args":' + Args + '}}');
  end;
  if not PipeRequest(Pipe, Request + #10, Answer) then
  begin
    WriteLn(ErrOutput, 'no answer from ', Pipe);
    Halt(1);
  end;
  Data := ParseJsonObject(UTF8Decode(Answer));
  try
    if (Data <> nil) and (Data.Types['error'] = jdtObject) then
    begin
      WriteLn(ErrOutput, JStr(Data.O['error'], 'message'));
      Halt(1);
    end;
    if (Action = 'commands') and (Target <> '') and (Data <> nil) and (Data.Types['result'] = jdtArray) then
    begin
      var All := Data.A['result'];
      for var Index := All.Count - 1 downto 0 do
        if not ContainsText(All.O[Index].S['id'], Target) and not ContainsText(All.O[Index].S['title'], Target) then
          All.Delete(Index);
    end;
    if Data <> nil then
      WriteLn(JText(Data, 'result'))
    else
      WriteLn('null');
  finally
    Data.Free;
  end;
  Halt(0);
end;
var
  Command, Arg: string;
  I, Round: Integer;
  Ok: Boolean;
  { lumi rebuild: build, everything compiled again }
  Rebuild: Boolean;
  { lumi uses --why=Unit, --dot }
  UsesWhy: string;
  UsesDot: Boolean;
  ToolOutput: string;

{ the IDE's Tools > Options > Environment Variables (its options.json): set here as the IDE sets them, so a build
  event or a path naming one finds it - in the IDE's builds (lumi started by it) and on the command line }
procedure ApplyEnvironmentOverrides;
begin
  var OptionsFile := IncludeTrailingPathDelimiter(GetEnvironmentVariable('LOCALAPPDATA')) + 'Lumi\lumiStudio\options.json';
  if not FileExists(OptionsFile) then
    Exit;
  var Text := TStringList.Create;
  try
    try
      Text.LoadFromFile(OptionsFile, TEncoding.UTF8);
      var Options := ParseJsonObject(Text.Text);
      if Options = nil then
        Exit;
      try
        if not Options.Contains('environmentOverrides') then
          Exit;
        for var Line in Options.S['environmentOverrides'].Split([#13, #10], TStringSplitOptions.ExcludeEmpty) do
        begin
          var At := Pos('=', Line);
          if At < 2 then
            Continue;
          SetEnvironmentVariable(PChar(Trim(Copy(Line, 1, At - 1))), PChar(Copy(Line, At + 1, MaxInt)));
        end;
      finally
        Options.Free;
      end;
    except
      { options the IDE could not have written: none applied }
    end;
  finally
    Text.Free;
  end;
end;

{ before anything is done: the words of the command line, or why not and how it is used }
procedure CheckCommandLine;
begin
  { ParamStr's, as the commands read them; lumi ide reads Windows' words, for the quotes of its JSON }
  var Words: TArray<string> := nil;
  if SameText(ParamStr(1), 'ide') then
    Words := CommandLineWords
  else
    for var I := 1 to ParamCount do
      Words := Words + [ParamStr(I)];

  var Answer := default(TArgumentsAnswer);
  if Assigned(MigrateExtension) then
    Answer := CheckArguments(Words, MigrateExtension.TakeOption, MigrateExtension.Usage)
  else
    Answer := CheckArguments(Words);
  if Answer.Outcome = aoRight then
    Exit;
  { who reads the answer as JSON gets one }
  for var Word in Words do
    JsonOut := JsonOut or (Word = '--json');
  if JsonOut and (Answer.Outcome = aoWrong) then
  begin
    AddDiag('', 0, 0, 'error', 'LUMI0014', Answer.Problem + sLineBreak + Trim(Answer.Usage));
    Report(LowerCase(ParamStr(1)), False);
    Halt(2);
  end;
  if Answer.Problem <> '' then
    WriteLn(Answer.Problem);
  Write(Answer.Usage);
  Halt(if Answer.Outcome = aoHelp then 0 else 2);
end;

{ what is behind "--": the program's that lumi run starts }
function ProgramArguments: TArray<string>; forward;

{ where lumi run starts the program }
function RunDirectory(const AOutput: string): string;
begin
  Result := if ProjectRunFolder <> '' then ProjectPath(ProjectRunFolder) else AOutput;
end;

{ lumi run --shot[=folder] [--shot-delay=ms]: the built program started off the screen, its open forms saved as
  pictures (the runtime's --lumi-shot), and it ends; --figma[=folder] instead: as files for the Figma plugin in
  data\figma. False: not asked for }
function ShotFolderAsked(out AFolder: string; out ADelay: Integer; out AFigma: Boolean): Boolean;
begin
  Result := False;
  AFolder := '';
  ADelay := 1500;
  AFigma := False;
  for var I := 2 to ParamCount do
  begin
    var Arg := ParamStr(I);
    if Arg = '--' then
      Break;
    if (Arg = '--shot') or Arg.StartsWith('--shot=') then
    begin
      Result := True;
      AFolder := Copy(Arg, Length('--shot=') + 1, MaxInt);
    end
    else if (Arg = '--figma') or Arg.StartsWith('--figma=') then
    begin
      Result := True;
      AFigma := True;
      AFolder := Copy(Arg, Length('--figma=') + 1, MaxInt);
    end
    else if Arg.StartsWith('--shot-delay=') then
      ADelay := StrToIntDef(Copy(Arg, Length('--shot-delay=') + 1, MaxInt), ADelay);
  end;
end;

procedure TakeRunShots(const AExe, ADir, AFolder: string; ADelay: Integer; AFigma: Boolean);
begin
  var Folder := ExpandFileName(if AFolder <> '' then AFolder else BuildDir + (if AFigma then 'figma' else 'shots'));
  ForceDirectories(Folder);
  { only the pictures of the run before: the folder may hold the user's own }
  var List := IncludeTrailingPathDelimiter(Folder) + 'shot-list.txt';
  if FileExists(List) then
    for var Old in TFile.ReadAllLines(List) do
      if (Old <> '') and (ExtractFileName(Old) = Old) and
        (SameText(ExtractFileExt(Old), '.png') or Old.ToLower.EndsWith('.lumifigma.json')) then
        DeleteFile(IncludeTrailingPathDelimiter(Folder) + Old);
  DeleteFile(List);
  DeleteFile(IncludeTrailingPathDelimiter(Folder) + 'shot-error.txt');
  var Output: RawByteString;
  var Stopped := False;
  { the program says nothing: the silence allowed is the whole run }
  var Arguments: TArray<string> := ['--lumi-shot=' + Folder, '--lumi-shot-delay=' + IntToStr(ADelay)];
  if AFigma then
    Arguments := Arguments + ['--lumi-figma'];
  RunCapture(AExe, Arguments + ProgramArguments, ADir, True, nil,
    Output, ADelay + 30000, @Stopped);
  if Stopped then
    raise Exception.Create('no picture: the program did not come to its message loop');
  var ErrorFile := IncludeTrailingPathDelimiter(Folder) + 'shot-error.txt';
  if FileExists(ErrorFile) then
    raise Exception.Create('no picture: ' + TFile.ReadAllText(ErrorFile));
  if not FileExists(List) then
    raise Exception.Create('no picture: the program ended without a form shown');
  for var Picture in TFile.ReadAllLines(List) do
    if Picture <> '' then
      Say((if AFigma then '  figma: ' else '  picture: ') + IncludeTrailingPathDelimiter(Folder) + Picture);
  if AFigma then
    Say('  in Figma desktop: Plugins > Development > Import plugin from manifest, ' +
      ExtractFilePath(ParamStr(0)) + 'data\figma\manifest.json');
end;

{ lumi version [--json]: this lumi, where it is, and the compiler it builds with }
procedure VersionCommand;
begin
  var PpcRelease := '';
  var PpcDay := '';
  if FileExists(Compiler) then
  begin
    if RunTool(Compiler, ['-iV'], '', PpcRelease) <> 0 then
      PpcRelease := '';
    if RunTool(Compiler, ['-iD'], '', PpcDay) <> 0 then
      PpcDay := '';
  end;
  if JsonOut then
  begin
    var Said := autofree JsonObjectOf(['ok', True, 'command', 'version', 'version', LumiVersion,
      'folder', ExcludeTrailingPathDelimiter(PlatformDir), 'toolchain', ExcludeTrailingPathDelimiter(ToolchainDir),
      'compiler', PpcRelease.Trim, 'compilerDate', PpcDay.Trim]);
    WriteLn(Said.ToJSON);
  end
  else
  begin
    WriteLn('lumi ', LumiVersion);
    WriteLn('  folder:    ', ExcludeTrailingPathDelimiter(PlatformDir));
    WriteLn('  toolchain: ', ExcludeTrailingPathDelimiter(ToolchainDir));
    WriteLn('  compiler:  ', if PpcRelease <> '' then PpcRelease.Trim + ' (' + PpcDay.Trim + ')'
      else 'not found');
  end;
  Halt(0);
end;

function ProgramArguments: TArray<string>;
begin
  Result := nil;
  var Words := CommandLineWords;
  var IsBehind := False;
  for var Word in Words do
    if IsBehind then
      Result := Result + [Word]
    else
      IsBehind := Word = '--';
end;

begin
  SetConsoleOutputCP(CP_UTF8);
  SetTextCodePage(Output, CP_UTF8);
  Applied := TStringList.Create;
  CheckCommandLine;
  Command := LowerCase(ParamStr(1));
  if Command = '--version' then
    Command := 'version';
  { the name it had }
  if Command = 'selftest' then
    Command := 'test';
  { rebuild: a build of everything again, the units thrown away (Delphi's Build; build is its Compile) }
  Rebuild := Command = 'rebuild';
  if Rebuild then
    Command := 'build';
  SyntaxOnly := Command = 'check';
  DebugOptions.Hits := 1;
  DebugOptions.Timeout := 60;
  if Command = 'ide' then
    IdeCommand;
  if Command = 'mcp' then
    McpCommand;
  if Command = 'dbg' then
    DbgCommand;
  if Command = 'form' then
    FormCommand;
  if Command = 'report' then
    ReportCommand;
  if Command = 'new' then
    NewCommand;
  if Command = 'api' then
    ApiCommand;
  if Command = 'hierarchy' then
    HierarchyCommand;
  if Command = 'add' then
    AddCommand;
  if Command = 'style' then
    StyleCommand;
  if (Command = 'remove') or (Command = 'rename') then
    ChangeCommand(Command);
  if Command = 'info' then
    InfoCommand;
  if Command = 'completion' then
    CompletionCommand;
  if Command = 'agents' then
    AgentsCommand;
  if Command = 'clean' then
    CleanCommand;
  if Command = 'imports' then
    ImportsCommand;
  if Command = 'setup' then
    Halt(SetupCommand);
  ProjectDir := '';
  CiOptions.Keep := 20;
  CiOptions.TimeoutMinutes := 30;
  if Command = 'manual' then
    ReadManualArguments
  else for I := (if Command = 'ci' then 3 else 2) to ParamCount do
  begin
    Arg := ParamStr(I);
    if Arg = '--' then Break;
    if Arg = '--json' then JsonOut := True
    else if Arg = '--fix' then FixMode := True
    else if Arg = '--coverage' then
    begin
      CoverageMode := True;
      DebugBuild := True;
    end
    else if (Command = 'debug') and Arg.StartsWith('--break=') then
      DebugOptions.Breaks := DebugOptions.Breaks + [Copy(Arg, Length('--break=') + 1, MaxInt)]
    else if (Command = 'debug') and Arg.StartsWith('--eval=') then
      DebugOptions.Evals := DebugOptions.Evals + [Copy(Arg, Length('--eval=') + 1, MaxInt)]
    else if (Command = 'debug') and Arg.StartsWith('--hits=') then
    begin
      DebugOptions.Hits := StrToIntDef(Copy(Arg, Length('--hits=') + 1, MaxInt), 0);
      if DebugOptions.Hits < 1 then
      begin
        WriteLn('--hits: how many breakpoint stops, 1 or more');
        Halt(2);
      end;
    end
    else if (Command = 'debug') and Arg.StartsWith('--timeout=') then
    begin
      DebugOptions.Timeout := StrToIntDef(Copy(Arg, Length('--timeout=') + 1, MaxInt), -1);
      if DebugOptions.Timeout < 0 then
      begin
        WriteLn('--timeout: a number of seconds (0: no limit)');
        Halt(2);
      end;
    end
    else if Arg.StartsWith('--timeout=') then
    begin
      TestTimeout := StrToIntDef(Copy(Arg, Length('--timeout=') + 1, MaxInt), -1);
      if TestTimeout < 0 then
      begin
        WriteLn('--timeout: a number of seconds (0: no limit)');
        Halt(2);
      end;
    end
    else if (Command = 'tests') and (Arg = '--hidden') then TestsHidden := True
    else if (Command = 'tests') and (Arg = '--failed') then TestsFailedOnly := True
    else if (Command = 'tests') and (Arg = '--watch') then TestsWatch := True
    else if (Command = 'tests') and ((Arg = '--changed') or Arg.StartsWith('--changed=')) then
    begin
      TestsChanged := True;
      TestsSince := Copy(Arg, Length('--changed=') + 1, MaxInt);
    end
    else if (Command = 'tests') and Arg.StartsWith('--jobs=') then
    begin
      TestsJobs := StrToIntDef(Copy(Arg, Length('--jobs=') + 1, MaxInt), 0);
      if TestsJobs < 1 then
      begin
        WriteLn('--jobs: how many test projects at once, 1 or more');
        Halt(2);
      end;
    end
    else if (Command = 'tests') and Arg.StartsWith('--only=') then TestsOnly := Copy(Arg, Length('--only=') + 1, MaxInt)
    else if (Command = 'tests') and ((Arg = '--shuffle') or Arg.StartsWith('--shuffle=')) then
    begin
      TestsShuffle := Arg;
      var Seed: Int64 := 0;
      if (Arg <> '--shuffle') and not (TryStrToInt64(Copy(Arg, Length('--shuffle=') + 1, MaxInt), Seed) and (Seed >= 0) and
        (Seed <= High(Cardinal))) then
      begin
        WriteLn('--shuffle: the seed is a number from 0 to 4294967295');
        Halt(2);
      end;
    end
    else if (Command <> 'migrate') and Arg.StartsWith('--out=') then ClientFile := Copy(Arg, Length('--out=') + 1, MaxInt)
    else if Arg.StartsWith('--junit=') then JUnitFile := Copy(Arg, Length('--junit=') + 1, MaxInt)
    else if Arg.StartsWith('--cobertura=') then CoberturaFile := Copy(Arg, Length('--cobertura=') + 1, MaxInt)
    else if Arg.StartsWith('--format=') then MessageFormat := LowerCase(Copy(Arg, Length('--format=') + 1, MaxInt))
    else if Arg = '--progress' then ProgressMode := True
    else if Arg = '--debug' then DebugBuild := True
    else if Arg.StartsWith('--target=') then
    begin
      TargetAsked := Copy(Arg, Length('--target=') + 1, MaxInt);
      var Asked: TBuildTarget;
      if not TryTarget(TargetAsked, Asked) then
      begin
        WriteLn('--target: ', string.Join(' or ', [TargetNames[btWin64], TargetNames[btLinux64]]));
        Halt(2);
      end;
      Target := Asked;
    end
    else if Arg.StartsWith('--config=') then ConfigName := Copy(Arg, Length('--config=') + 1, MaxInt)
    else if Arg.StartsWith('--packages=') then
    begin
      PackagesFile := Copy(Arg, Length('--packages=') + 1, MaxInt);
      IsPartOfApplication := True;
    end
    { read by LintFile }
    else if Arg = '--stop-running' then StopRunning := True
    else if (Command = 'lint') and (Arg = '--comments') then
    { read by ShotFolderAsked }
    else if (Command = 'run') and ((Arg = '--shot') or Arg.StartsWith('--shot=') or Arg.StartsWith('--shot-delay=') or
      (Arg = '--figma') or Arg.StartsWith('--figma=')) then
    else if Arg = '--eject' then PackageEject := True
    else if (Command = 'ci') and (Arg = '--force') then CiForce := True
    else if (Command = 'ci') and Arg.StartsWith('--commit=') then CiOptions.Commit := Copy(Arg, Length('--commit=') + 1, MaxInt)
    else if (Command = 'ci') and (Arg = '--fetch') then CiOptions.Fetch := True
    else if (Command = 'ci') and (Arg = '--only-new') then CiOptions.OnlyNew := True
    else if (Command = 'ci') and (Arg = '--sign') then CiOptions.Sign := True
    else if (Command = 'ci') and Arg.StartsWith('--keep=') then
    begin
      CiOptions.Keep := StrToIntDef(Copy(Arg, Length('--keep=') + 1, MaxInt), -1);
      if CiOptions.Keep < 0 then
      begin
        WriteLn('--keep: a number of runs (0: all)');
        Halt(2);
      end;
    end
    else if (Command = 'migrate') and Assigned(MigrateExtension) and MigrateExtension.TakeOption(Arg) then
    else if (Command = 'migrate') and (Arg = '--adapters') then MigrateAdapters := True
    else if (Command = 'migrate') and (Arg = '--list') then MigrateList := True
    else if (Command = 'migrate') and Arg.StartsWith('--codepage=') then
      MigrateCodePage := StrToIntDef(Copy(Arg, Length('--codepage=') + 1, MaxInt), 0)
    else if (Command = 'migrate') and Arg.StartsWith('--out=') then MigrateOut := Copy(Arg, Length('--out=') + 1, MaxInt)
    else if Arg = '--check' then PackageCheck := True
    else if (Command = 'uses') and Arg.StartsWith('--why=') then UsesWhy := Copy(Arg, Length('--why=') + 1, MaxInt)
    else if (Command = 'uses') and (Arg = '--dot') then UsesDot := True
    else if (Command = 'package') and (Arg = '--dist') then PackageDistOnly := True
    { a project file: its folder (Explorer and the IDE hand one over) }
    else if IsProjectFileName(Arg) and FileExists(Arg) then
      ProjectDir := ExtractFilePath(ExpandFileName(Arg))
    else ProjectDir := Arg;
  end;
  { the debugger needs the line information of a debug build }
  if Command = 'debug' then
    DebugBuild := True;
  if ProjectDir = '' then ProjectDir := GetCurrentDir;
  ProjectDir := IncludeTrailingPathDelimiter(ExpandFileName(ProjectDir));
  PlatformDir := IncludeTrailingPathDelimiter(ExpandFileName(ExtractFileDir(ParamStr(0)) + '\..'));
  ToolchainDir := FindToolchain;
  RuntimeDir := PlatformDir + 'bin\';
  if Command = 'version' then
    VersionCommand;
  UseTarget(Target);
  { a program built here runs on bin's packages and native libraries: nothing is copied beside it (that is
    for a distribution). bin first on the path of every program lumi starts }
  SetEnvironmentVariable('PATH', PChar(RuntimeDir + ';' + GetEnvironmentVariable('PATH')));
  ApplyEnvironmentOverrides;
  { what a build makes: out\<configuration> in the project's folder (LoadProject). A project of the platform's own tests builds under the
    platform's out\tests\<its folder> instead, so that tests\ holds sources only; one of an added folder's likewise. An expert of
    the IDE (source\Experts\<name>): out\experts\<name> }
  BuildDir := ProjectDir + 'out\';
  for var Folder in [PlatformDir] + KnownLines(AddedListFile) do
  begin
    var TestsDir := Folder + 'tests\';
    if (Length(ProjectDir) > Length(TestsDir)) and SameText(Copy(ProjectDir, 1, Length(TestsDir)), TestsDir) then
    begin
      BuildDir := Folder + 'out\tests\' + Copy(ProjectDir, Length(TestsDir) + 1, MaxInt);
      IsSingleFolder := True;
    end;
  end;
  var ExpertsDir := PlatformDir + 'source\Experts\';
  if SameText(Copy(ProjectDir, 1, Length(ExpertsDir)), ExpertsDir) then
  begin
    BuildDir := PlatformDir + 'out\experts\' + Copy(ProjectDir, Length(ExpertsDir) + 1, MaxInt);
    IsSingleFolder := True;
  end;
  ConfigDir := BuildDir;
  OutDir := BuildDir;
  DcuDir := OutDir + 'dcu\';
  if Command = 'doctor' then
    DoctorCommand(PlatformDir, ToolchainDir);
  if Command = 'import' then
  begin
    { a Delphi .dproj: X.lumiproj beside it (never over the folder's project file, unless --force: then that one) }
    var Dproj := ExpandFileName(ParamStr(2));
    var Target := ChangeFileExt(Dproj, ProjectFileExtension);
    if HasProjectFile(ExtractFilePath(Dproj)) then
      Target := ProjectFileOf(ExtractFilePath(Dproj));
    var Force := False;
    for I := 3 to ParamCount do
      if ParamStr(I) = '--force' then
        Force := True;
    if not FileExists(Dproj) or not SameText(ExtractFileExt(Dproj), '.dproj') then
    begin
      WriteLn('usage: lumi import <project>.dproj [--force] [--json]');
      Halt(2);
    end;
    if FileExists(Target) and not Force then
    begin
      AddDiag(Target, 0, 0, 'error', 'LUMI0010', ExtractFileName(Target) + ' is there already (--force writes over it)');
      Report(Command, False);
      Halt(1);
    end;
    var Warnings: TStringArray;
    var Json := '';
    try
      Json := DprojToLumiJson(Dproj, Warnings);
      var Settings := autofree ParseJsonObject(Json);
      var Icon := GiveIcon(Settings, ExtractFilePath(Dproj) + Settings.S['main'], ExtractFilePath(Target));
      if Icon <> '' then
        Warnings := Warnings + [Icon];
      Json := Settings.ToJSON(False);
    except
      on E: Exception do
      begin
        AddDiag(Dproj, 0, 0, 'error', 'LUMI0011', 'not a project file: ' + E.Message);
        Report(Command, False);
        Halt(1);
      end;
    end;
    var Lines := TStringList.Create;
    try
      Lines.Text := Json;
      Lines.WriteBOM := False;
      Lines.SaveToFile(Target, TEncoding.UTF8);
    finally
      Lines.Free;
    end;
    for var Warning in Warnings do
      AddDiag(Dproj, 0, 0, 'warning', 'LUMI0012', Warning);
    Report(Command, True);
    Halt(0);
  end;
  if Command = 'sqlmapper' then
  begin
    { lumi sqlmapper <folder> [out.xml]: the 2-way .sql files of a folder (one statement a file, the folder the
      namespace) as the mapper XML the engine runs (System.SqlMapper) }
    if ParamCount < 2 then
    begin
      WriteLn('usage: lumi sqlmapper <folder> [out.xml]');
      Halt(2);
    end;
    try
      var SqlFolder := ExcludeTrailingPathDelimiter(ExpandFileName(ParamStr(2)));
      var OutFile := ChangeFileExt(ExcludeTrailingPathDelimiter(SqlFolder), '') + '.mapper.xml';
      if ParamCount >= 3 then
        OutFile := ExpandFileName(ParamStr(3));
      var Lines := TStringList.Create;
      try
        Lines.Text := SqlFolderToMapperXml(SqlFolder);
        Lines.WriteBOM := False;
        Lines.SaveToFile(OutFile, TEncoding.UTF8);
      finally
        Lines.Free;
      end;
      WriteLn('sqlmapper: ' + OutFile);
      Halt(0);
    except
      on E: Exception do
      begin
        WriteLn('sqlmapper: ' + E.Message);
        Halt(1);
      end;
    end;
  end;
  if Command = 'lib' then
  begin
    Ok := LibCommand;
    Report(Command, Ok and (ErrorCount = 0));
    if Ok and (ErrorCount = 0) then Halt(0) else Halt(1);
  end;
  if Command = 'manual' then
  begin
    try
      Ok := ManualCommand;
    except
      on E: Exception do
      begin
        AddDiag(ProjectDir, 0, 0, 'error', 'LUMI0000', E.Message);
        Ok := False;
      end;
    end;
    Report(Command, Ok and (ErrorCount = 0));
    if Ok and (ErrorCount = 0) then Halt(0) else Halt(1);
  end;
  if Command = 'migrate' then
  begin
    var Todo := False;
    try
      if MigrateList then
      begin
        ListCounterparts;
        Halt(0);
      end;
      Ok := MigrateCommand(Todo);
    except
      on E: Exception do
      begin
        AddDiag(ProjectDir, 0, 0, 'error', 'LUMI0095', E.Message);
        Ok := False;
      end;
    end;
    Report(Command, Ok);
    { converted, and something is left to a person }
    if Ok and Todo then Halt(3) else if Ok then Halt(0) else Halt(1);
  end;
  if Command = 'uses' then
  begin
    var Silent := False;
    try
      Ok := UsesCommand(UsesWhy, UsesDot, Silent);
    except
      on E: Exception do
      begin
        AddDiag(ProjectDir, 0, 0, 'error', 'LUMI0000', E.Message);
        Ok := False;
      end;
    end;
    if not Silent then
      Report(Command, Ok and (ErrorCount = 0));
    if Ok and (ErrorCount = 0) then Halt(0) else Halt(1);
  end;
  if (Command = 'lint') or (Command = 'header') or (Command = 'format') or (Command = 'ci') or (Command = 'terms') or (Command = 'phrases') then
  begin
    try
      Ok := if Command = 'lint' then LintCommand else if Command = 'header' then HeaderCommand else if Command = 'terms' then TermsCommand else if Command = 'phrases' then PhrasesCommand else if Command = 'ci' then (if SameText(ParamStr(2), 'run') then CiRunCommand else CiCommand) else FormatCommand;
    except
      on E: Exception do
      begin
        AddDiag(ProjectDir, 0, 0, 'error', 'LUMI0000', E.Message);
        Ok := False;
      end;
    end;
    Report(Command, Ok and (ErrorCount = 0));
    if Ok and (ErrorCount = 0) then Halt(0) else Halt(1);
  end;
  { a document from elsewhere: no project, nothing is built }
  if (Command = 'client') and SameText(ExtractFileExt(ParamStr(2)), '.json') then
  begin
    try
      var ApiFile := ExpandFileName(ParamStr(2));
      var Api := autofree ReadJsonFile(ApiFile);
      Ok := WriteClientUnit(Api, ExtractFilePath(ApiFile) + ApiTitle(Api) + '.Client.pas');
    except
      on E: Exception do
      begin
        AddDiag(ParamStr(2), 0, 0, 'error', 'LUMI0000', E.Message);
        Ok := False;
      end;
    end;
    Report(Command, Ok and (ErrorCount = 0));
    if Ok and (ErrorCount = 0) then Halt(0) else Halt(1);
  end;
  if (TestsOnly <> '') and TestsFailedOnly then
  begin
    WriteLn('lumi tests: --only or --failed, not both');
    Halt(2);
  end;
  try
    { the tests of several projects: each a lumi of its own }
    if Command = 'tests' then
    begin
      var TestProjects: TArray<TTestProject>;
      if IsTestSet(TestProjects) then
      begin
        Ok := TestSet(TestProjects);
        Report(Command, Ok and (ErrorCount = 0));
        { a build that failed goes before a test that did }
        if not Ok then Halt(1);
        if TestsFailed then Halt(3);
        if ErrorCount = 0 then Halt(0) else Halt(1);
      end;
    end;
    LoadProject;
    if Target = btLinux64 then
    begin
      var ShotFolder: string;
      var ShotDelay: Integer;
      var ShotFigma: Boolean;
      if (Command <> 'build') and (Command <> 'check') and (Command <> 'run') and
        not ((Command = 'package') and IsServiceProject) then
        raise ENotForTarget.Create('a project for Linux is for lumi build, check and run, not for lumi ' + Command);
      if (Command = 'run') and ShotFolderAsked(ShotFolder, ShotDelay, ShotFigma) then
        raise ENotForTarget.Create('a program for Linux has no screen to take a picture of: lumi run without --shot');
      if (Command = 'run') and (WslDistribution('') = '') then
        raise ENotForTarget.Create('a program for Linux runs in WSL here, and there is no Linux distribution: wsl --install');
    end;
    if (Command = 'client') and not IsServiceProject then
      raise Exception.Create('not a service project: its project file names no server ("server": "config/server.json")');
    if (Command = 'run') and IsServiceProject and (Length(ProgramArguments) > 0) then
      raise Exception.Create('a service project has no arguments of its own: lumiserver is started with its configuration');
    { lumi package --eject: the script only, nothing built }
    if (Command = 'package') and PackageEject then
    begin
      Ok := EjectPackageScript;
      Report(Command, Ok and (ErrorCount = 0));
      if Ok and (ErrorCount = 0) then Halt(0) else Halt(1);
    end;
    ConvertSqlMappers;
    { units with line information apart: a debug build (coverage, the debugger) never takes a release build's
      units, which have none. A configuration that has it anyway needs no second folder }
    if (if IsSingleFolder then ProjectDebugInfo or DebugBuild else DebugBuild and not ProjectDebugInfo) then
      DcuDir := ConfigDir + 'dcu-debug\';
    if DebugBuild then
    begin
      ProjectDebugInfo := True;
      ProjectDebugFile := False;
    end;
    { a test program is run here, not given to anyone }
    if DebugBuild or (Command = 'test') or (Command = 'tests') then
      ProjectCompression := '';
    if IsPartOfApplication then
      UseApplicationPackages
    else if not IsSingleFolder then
      RemoveOldLayout;
    if Rebuild then
      ClearDir(DcuDir);

    if IsServiceProject and (Target = btLinux64) and not FileExists(LinuxPrograms + 'lumiserver') then
    begin
      AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0084', 'a service needs its server, which is not in the library ' +
        'for Linux: lumi lib add <the folder of lumiServer> --target=linux64');
      Report(Command, False);
      Halt(1);
    end;
    if IsServiceProject and (Target = btWin64) and not FileExists(RuntimeDir + 'lumiserver.exe') then
    begin
      AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0084', 'a service needs its server (lumiserver.exe), ' +
        'which is not in this platform');
      Report(Command, False);
      Halt(1);
    end;

    if not IsPartOfApplication and not BuildOwnPackages(Rebuild) then
    begin
      Report(Command, False);
      Halt(1);
    end;

    { nothing changed since the last build that succeeded: not built again }
    EnterBuild;
    Phase('');
    FindOrigin(Command);
    Phase('origin');
    BuildsAnew := Rebuild;
    { lumi tests looks at it itself (BuildTests): its tests run all the same }
    var MaySkip := (Command <> 'tests') and MaySkipBuild(Command);
    var Inputs := if MaySkip then InputsFingerprint(ProjectDir + JStr(Project, 'main')) else '';
    Phase('inputs');
    var Skipped := MaySkip and not Rebuild and TakeUpToDate(Inputs);
    if Skipped then
    begin
      Say('  up to date');
      CopyLanguageFiles;
      BuildSkipped := True;
      Ok := ListTestScripts(ProjectDir + JStr(Project, 'main'));
    end
    else
    begin
      { a build that fails, or one of another kind, leaves no record: the next one builds }
      if (Command <> 'tests') or not MaySkipBuild(Command) then
        DeleteFile(DcuDir + UpToDateFile);
      { the symbol index: read again when a diagnostic asks (DeclaringUnits) - the project's files may have changed }
      FreeAndNil(Symbols);

      { "autoIncrement": this build's number, one more than the last's; kept when it succeeds }
      var OldVersion := '';
      var NewVersion := '';
      if CountsBuilds and ((Command = 'build') or (Command = 'run') or (Command = 'package')) then
      begin
        OldVersion := JStr(Project.O['versionInfo'], 'version');
        NewVersion := NextBuildVersion(OldVersion);
        if NewVersion = '' then
          Say('  the build number stays: 65535 is the last one')
        else
          Project.O['versionInfo'].S['version'] := NewVersion;
      end;

      { --fix: apply the reported uses fixes and build again, a few rounds }
      Round := 0;
      repeat
        Inc(Round);
        Diags := nil;
        if Command = 'test' then
          Ok := Test
        else if Command = 'tests' then
          Ok := UnitTests
        else
          Ok := Build;
      until not FixMode or (Round >= 3) or (ApplyFixes = 0);
      if not Ok then
        ExplainMissingPackages;

      if (NewVersion <> '') and Ok and (ErrorCount = 0) then
        try
          if WriteVersion(OldVersion, NewVersion) then
          begin
            Say('  version ' + NewVersion);
            Inputs := Inputs.Replace(CountedVersionLine(OldVersion), CountedVersionLine(NewVersion));
            { the number written is a change since the commit: not one to build again for }
            var Built := Origin;
            FindOrigin(Command);
            if Built.Commit <> '' then
              Inputs := Inputs.Replace('commit=' + Built.Key + sLineBreak, 'commit=' + Origin.Key + sLineBreak);
            Origin := Built;
          end
          else
            Say('  the build number was not kept: "versionInfo" in the project file has another version, or none');
        except
          { the program is built: a project file that is read-only or held by another program does not undo that }
          on E: Exception do
            Say('  the build number was not kept: ' + E.Message);
        end;

      if MaySkip and Ok and (ErrorCount = 0) then
      begin
        EnterBuild;
        SaveUpToDate(Inputs);
      end;
      Phase('done');
    end;
    LeaveBuild;

    { after the build: its rounds start with no diagnostics }
    Diags := PackageDiags + Diags;
    CheckDocuments;
    { code that does not compile is not looked at: half a statement looks like many things }
    { (that its tests fail is no reason to be silent about the ones that do not run) }
    if Ok and ((ErrorCount = 0) or TestsFailed) then
    begin
      LintProject(Command = 'check');
      if Command = 'check' then
        CheckStatically;
    end;
    if Ok and (ErrorCount = 0) and not Skipped and IsServiceProject and (Target = btLinux64) then
      Say('  the service''s routes are looked at when it is built for Windows');
    if Ok and (ErrorCount = 0) and not Skipped and IsServiceProject and (Target = btWin64) then
      Ok := ServiceCommand(Command);
    if Ok and (ErrorCount = 0) and (Command = 'run') then
      if IsServiceProject then
        Ok := RunService
      else
      begin
        var ShotFolder: string;
        var ShotDelay: Integer;
        var ShotFigma: Boolean;
        if ShotFolderAsked(ShotFolder, ShotDelay, ShotFigma) then
          TakeRunShots(OutputExe, OutDir, ShotFolder, ShotDelay, ShotFigma)
        else if Target = btLinux64 then
        begin
          { a console program: what it says is what it was run for }
          var Arguments := WslArguments(LinuxDistribution, RunDirectory(OutDir), OutputExe, ProgramArguments);
          Flush(Output);
          var Code := if JsonOut then Cardinal(RunTool(WslExe, Arguments, OutDir, ProgramSaid))
            else RunAttached(WslExe, Arguments, OutDir);
          ProgramRan := True;
          ProgramExitCode := Code;
        end
        else
        begin
          Flush(Output);
          { a console program has lumi's own input and output; what is read instead (JSON, a windowed program) is
            passed on afterwards }
          if not JsonOut and IsConsoleProgram(OutputExe) then
            ProgramExitCode := RunAttached(OutputExe, ProgramArguments, RunDirectory(OutDir))
          else
          begin
            var Raw: RawByteString;
            ProgramExitCode := RunCapture(OutputExe, ProgramArguments, RunDirectory(OutDir), True, nil, Raw);
            ProgramSaid := ProgramText(Raw);
            if not JsonOut then
              Write(ProgramSaid);
          end;
          ProgramRan := True;
        end;
        if ProgramExitCode <> 0 then
          Say(Format('  the program ended with %d', [ProgramExitCode]));
      end;
    if Ok and (ErrorCount = 0) and (Command = 'debug') then
    begin
      if IsServiceProject or not SameText(ExtractFileExt(OutputExe), '.exe') then
        raise Exception.Create('lumi debug runs a program: not a service, a library or a package');
      DebugOptions.Debugger := RuntimeDir + 'lumidbg.exe';
      DebugOptions.Program_ := OutputExe;
      DebugOptions.Arguments := ProgramArguments;
      DebugOutput := DebugProgram(DebugOptions);
      if not JsonOut then
        WriteLn(DebugText(DebugOutput));
    end;
    if Ok and (ErrorCount = 0) and (Command = 'package') then
    begin
      MakePackageManual;
      Ok := MakePackage;
    end;
  except
    on E: ENotForTarget do
    begin
      AddDiag(ProjectFileFor(ProjectDir), 0, 0, 'error', 'LUMI0102', E.Message);
      Ok := False;
    end;
    on E: Exception do
    begin
      AddDiag(ProjectDir, 0, 0, 'error', 'LUMI0000', E.Message);
      Ok := False;
    end;
  end;
  Report(Command, Ok and (ErrorCount = 0));
  { a build server tells a failed test from a failed build }
  if Ok and TestsFailed then Halt(3);
  { lumi run ends as the program did }
  if Ok and (ErrorCount = 0) and ProgramRan and (ProgramExitCode <> 0) then
    Halt(Integer(ProgramExitCode));
  if Ok and (ErrorCount = 0) then Halt(0) else Halt(1);
end.
