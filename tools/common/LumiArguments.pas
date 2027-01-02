unit LumiArguments;

{ What each command of lumi takes: its actions, its options and how many names. Looked at before anything is done, so
  that a misspelt word is told and not passed over ("lumi lib lits" built the library for minutes). The usage and
  lumi help are made of the same table: a new command, action or option is written here first. }

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  TOptionTest = function(const AOption: string): Boolean of object;

  TArgumentsOutcome = (
    { what the command takes }
    aoRight,
    { asked for: exit code 0 }
    aoHelp,
    { exit code 2, nothing done }
    aoWrong);

  TArgumentsAnswer = record
    Outcome: TArgumentsOutcome;
    { what is wrong with the words; '' when there is only the usage to show }
    Problem: string;
    { the usage to show, lines }
    Usage: string;
  end;

{ the words a program was started with, itself left out, as Windows splits them (\" a quote). The RTL's ParamStr drops
  the quotes inside of an argument }
function CommandLineWords: TArray<string>;

{ AWords: the arguments, the command first. ATakesOption: an option of lumi migrate that an extension knows; nil: none.
  AExtraUsage is its usage }
function CheckArguments(const AWords: TArray<string>; const ATakesOption: TOptionTest = nil;
  const AExtraUsage: string = ''): TArgumentsAnswer;

{ the script that makes PowerShell complete lumi's commands, actions and options (lumi completion) }
function CompletionScript: string;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Winapi.Windows,
  Win32.UI.Shell;
{$ENDREGION}

type
  TCommandUse = record
    { Action '': the command without one }
    Command, Action: string;
    { without their --. 'name=': a value has to follow; 'name?': one may (--changed, --changed=commit); 'name:': the next word
      is the value; '--': what is behind it is the program's }
    Options: string;
    { how many words that are no options; Most -1: any number }
    Least, Most: Integer;
    Usage: string;
  end;

const
  { of everything that builds: what the IDE adds to its builds among them (--progress, --debug) }
  BuildOptions = 'json fix format= config= target= debug progress ';
  ReportOptions = 'json format= ';

  CommandGroups: array of string = [
    'Projects|new add remove rename style import migrate info agents',
    'Build and run|build rebuild run debug clean lib',
    'Check and test|check selftest tests lint format uses terms phrases form report',
    'Ship|package setup imports client header ci',
    'Look up|api hierarchy manual doctor version completion',
    'IDE and agents|ide mcp',
    'Other|sqlmapper dbg'];

  CommandSummaries: array of string = [
    'lib|build the platform library, and add or remove other package folders',
    'build|compile a project and check its forms',
    'rebuild|build again from nothing',
    'check|look at a project without building it: compile, inspections, source format, unit circles, terms, forms, reports',
    'run|build and start the program',
    'selftest|build an application and its test server, and run its self-test (also: lumi test)',
    'tests|build and run the unit tests, of one project or of a folder of them',
    'package|make the installer or the files to hand out',
    'imports|what the programs in a folder need that a clean Windows does not have',
    'setup|make an installer from a JSON description',
    'client|write the unit that calls a service',
    'header|write the declarations the callers of a DLL need',
    'lint|find code that compiles but is likely wrong',
    'format|format Pascal and .form files',
    'uses|what the units use of each other, and their circles',
    'terms|check and fix the words of screen texts against the glossary',
    'phrases|find and check the fixed sentences of messages',
    'manual|write the manual of a program from its forms',
    'form|look at, check, draw, format and change .form files',
    'report|check a report template and draw its pages',
    'ci|set up and run continuous integration',
    'api|what a type or routine of the platform declares',
    'hierarchy|the types that come from a class or interface, or what they make of a member',
    'new|make a new project',
    'add|add a form, unit, test and so on to a project',
    'remove|take a unit or form out of a project',
    'style|the looks an application can take (app.css), and put one on a project',
    'rename|rename a unit or form with what refers to it',
    'info|what a project is made of',
    'debug|run under the debugger and show where it stops',
    'completion|the script that completes lumi commands in PowerShell',
    'version|the versions of the platform and the compiler',
    'doctor|find what is missing or wrong in the installation and a project',
    'clean|delete what builds and editors left',
    'agents|write AGENTS.md for AI agents',
    'import|make a .lumiproj from a Delphi .dproj',
    'migrate|convert a Delphi project',
    'sqlmapper|the SQL mapper XML of a folder of .sql files',
    'ide|list and call the commands of the running IDE',
    'mcp|an MCP server for an AI agent',
    'dbg|make debug information smaller, find the lines of an exception report'];

  { command|option|what it does; the command * stands for any command that takes the option }
  OptionNotes: array of string = [
    '*|json|the result as one JSON object',
    '*|config|the build configuration (Debug, Release, ...)',
    '*|target|win64 (default) or linux64',
    '*|debug|with line information for the debugger',
    '*|fix|apply the uses fixes the diagnostics offer',
    '*|format|how diagnostics are written: msbuild, github or delphi',
    '*|progress|the compiler''s lines as they come',
    '*|packages|the packages of the application this is part of',
    '*|stop-running|end the program being built when it is running',
    '*|lang|the language',
    '*|out|where to write',
    '*|force|write over what is there',
    '*|changed|only what changed since the last commit (tests: --changed=commit)',
    '*|check|report only, change nothing',
    '*|kind|which kind',
    'run|shot|save the forms the program opens as pictures and end it',
    'run|shot-delay|milliseconds to wait before the pictures',
    'run|figma|save the forms the program opens as files for the Figma plugin and end it',
    'run|--|what follows goes to the program',
    'debug|--|what follows goes to the program',
    'debug|break|stop at File.pas:line',
    'debug|eval|an expression to show where it stops',
    'debug|hits|how many stops',
    'debug|timeout|seconds to wait',
    'lib|all|the design packages too',
    'tests|failed|the tests that failed last time',
    'tests|watch|again when a file changes',
    'tests|jobs|how many projects at once',
    'tests|only|these classes or methods',
    'tests|shuffle|in a random order (a seed to repeat it)',
    'tests|hidden|windows on a desktop that is not shown',
    'tests|timeout|seconds one test may take',
    'tests|coverage|which lines ran',
    'tests|junit|the results as a JUnit file',
    'tests|cobertura|the coverage as a Cobertura file',
    'package|eject|write the installer script only',
    'package|dist|the files to hand out only, no installer',
    'setup|parts|the folder of the installer''s parts',
    'setup|make-parts|make that folder',
    'setup|pack|pack the installer from it',
    'header|lang|pascal, c, csharp',
    'lint|comments|the comments of declarations too',
    'uses|why|what leads the project to this unit',
    'uses|dot|the graph in Graphviz form',
    'terms|reference|compare with the imported reference list',
    'terms|unused|ignored words that are never met',
    'terms|dry-run|show the changes only',
    'terms|in|only within this phrase',
    'terms|remove|take the entry away',
    'terms|en|the English words it stands for',
    'terms|also|other forms of the word',
    'terms|avoid|words not to use for it',
    'terms|note|a note',
    'phrases|domain|of this domain',
    'phrases|tone|of this tone',
    'phrases|code|as Pascal code',
    'manual|form|these forms only',
    'manual|no-html|no HTML pages',
    'manual|no-shots|no pictures of the forms',
    'manual|missing|the texts still to write',
    'manual|file|the texts, as JSON',
    'form|brief|names only',
    'form|size|the size of the picture',
    'form|dark|the dark theme',
    'form|write|write the file back',
    'form|form|the form file the changes go into (without: the one here declaring their form)',
    'ci|commit|this commit',
    'ci|fetch|fetch first',
    'ci|only-new|nothing when it ran already',
    'ci|sign|sign what is made',
    'ci|keep|how many runs to keep',
    'ci|timeout|minutes the run may take',
    'api|examples|how many examples of use',
    'api|brief|names only',
    'api|search|the declarations with these words',
    'hierarchy|depth|how many levels below to show',
    'new|kind|app, console, test, library, activex or package',
    'new|template|a template of the IDE (--list)',
    'new|with|what to add: tests, ci',
    'new|list|the templates',
    'new|style|the look of the program (lumi style list)',
    'new|title|the title',
    'new|description|the description',
    'new|company|the company',
    'new|version|the version',
    'add|unit|the unit''s name',
    'add|create|the form is created at start',
    'add|tests|the test project''s folder',
    'add|template|ok, login, about or duallist',
    'remove|delete|delete the files too',
    'rename|unit|the unit''s new name',
    'clean|all|what the editors left too',
    'clean|dry-run|show what would go',
    'migrate|check|report only, write nothing',
    'migrate|adapters|adapter units for what has none',
    'migrate|codepage|the code page of the old files',
    'migrate|list|what has a counterpart',
    'ide|kind|which kind of IDE',
    'mcp|pid|the IDE with this process id'];

  CommandUses: array of TCommandUse = [
    (Command: 'lib'; Action: ''; Options: ReportOptions + 'all target='; Least: 0; Most: 0;
      Usage: '[--all] [--target=win64|linux64] [--json]'),
    (Command: 'lib'; Action: 'list'; Options: ReportOptions; Least: 0; Most: 0;
      Usage: '[--json]'),
    (Command: 'lib'; Action: 'places'; Options: ReportOptions; Least: 0; Most: 0;
      Usage: ''),
    (Command: 'lib'; Action: 'add'; Options: ReportOptions + 'target='; Least: 1; Most: 1;
      Usage: '<folder with packages.json> [--target=win64|linux64] [--json]'),
    (Command: 'lib'; Action: 'remove'; Options: ReportOptions; Least: 1; Most: 1;
      Usage: '<folder with packages.json> [--json]'),
    (Command: 'build'; Action: ''; Options: BuildOptions + 'packages= stop-running'; Least: 0; Most: 1;
      Usage: '[project dir] [--config=name] [--target=win64|linux64] [--debug] [--fix] [--stop-running] [--json] [--format=msbuild|github|delphi]'),
    (Command: 'rebuild'; Action: ''; Options: BuildOptions + 'packages= stop-running'; Least: 0; Most: 1;
      Usage: '[project dir] [the options of build]'),
    (Command: 'check'; Action: ''; Options: BuildOptions; Least: 0; Most: 1;
      Usage: '[project dir] [--config=name] [--target=win64|linux64] [--json]'),
    (Command: 'run'; Action: ''; Options: BuildOptions + 'stop-running shot? figma? shot-delay= --'; Least: 0; Most: 1;
      Usage: '[project dir] [--shot[=folder]] [--figma[=folder]] [--shot-delay=ms] [the options of build] [-- the program''s own arguments]'),
    (Command: 'selftest'; Action: ''; Options: BuildOptions; Least: 0; Most: 1;
      Usage: '[project dir] [--json]'),
    (Command: 'tests'; Action: ''; Options: BuildOptions + 'changed? failed watch jobs= only= shuffle? hidden timeout= coverage junit= cobertura=';
      Least: 0; Most: 1;
      Usage: '[test project dir|dir] [--changed[=commit]] [--failed] [--watch] [--jobs=n] [--only=TClass,TClass.Method] [--shuffle[=seed]] ' +
        '[--hidden] [--timeout=seconds] [--coverage] [--junit=file] [--cobertura=file] [--json]'),
    (Command: 'package'; Action: ''; Options: BuildOptions + 'check eject dist'; Least: 0; Most: 1;
      Usage: '[project dir] [--config=name] [--check] [--eject] [--dist] [--json]'),
    (Command: 'imports'; Action: ''; Options: ''; Least: 1; Most: 1;
      Usage: '<folder>'),
    (Command: 'setup'; Action: ''; Options: 'parts: make-parts pack'; Least: 1; Most: -1;
      Usage: '<file.json> [key=value ...] [--parts folder] [--make-parts | --pack]'),
    (Command: 'client'; Action: ''; Options: BuildOptions + 'out='; Least: 0; Most: 1;
      Usage: '[service project dir|openapi.json] [--out=file] [--json]'),
    (Command: 'header'; Action: ''; Options: ReportOptions + 'lang= out='; Least: 0; Most: 1;
      Usage: '[library project dir] [--lang=pascal,c,csharp] [--out=folder] [--json]'),
    (Command: 'lint'; Action: ''; Options: ReportOptions + 'comments'; Least: 0; Most: 1;
      Usage: '[project dir|dir|file] [--comments] [--json]'),
    (Command: 'format'; Action: ''; Options: ReportOptions + 'check'; Least: 0; Most: 1;
      Usage: '[project dir|dir|file] [--check] [--json]'),
    (Command: 'uses'; Action: ''; Options: ReportOptions + 'why= check dot out='; Least: 0; Most: 1;
      Usage: '[project dir|dir] [--why=Unit] [--check] [--dot [--out=file]] [--json]'),
    (Command: 'terms'; Action: 'find'; Options: ReportOptions; Least: 1; Most: -1;
      Usage: '<word> [--json]'),
    (Command: 'terms'; Action: 'check'; Options: ReportOptions + 'changed reference unused'; Least: 0; Most: 1;
      Usage: '[dir|file] [--changed] [--reference] [--unused] [--json]'),
    (Command: 'terms'; Action: 'fix'; Options: ReportOptions + 'changed dry-run'; Least: 0; Most: 1;
      Usage: '[dir|file] [--changed] [--dry-run] [--json]'),
    (Command: 'terms'; Action: 'ignore'; Options: ReportOptions + 'in= remove'; Least: 0; Most: -1;
      Usage: '[word] [--in=phrase] [--remove] [--json]'),
    (Command: 'terms'; Action: 'set'; Options: ReportOptions + 'en= also= avoid= note= remove'; Least: 1; Most: -1;
      Usage: '<word> [--en=a,b] [--also=a,b] [--avoid=a,b] [--note=text] [--remove] [--json]'),
    (Command: 'terms'; Action: 'import'; Options: ReportOptions; Least: 1; Most: 1;
      Usage: '<file.tbx> [--json]'),
    (Command: 'phrases'; Action: 'find'; Options: ReportOptions + 'domain= tone= code'; Least: 0; Most: -1;
      Usage: '[word] [--domain=name] [--tone=name] [--code] [--json]'),
    (Command: 'phrases'; Action: 'check'; Options: ReportOptions; Least: 0; Most: 1;
      Usage: '[file] [--json]'),
    (Command: 'phrases'; Action: 'tone'; Options: ReportOptions; Least: 0; Most: 1;
      Usage: '[formal|friendly|brief] [--json]'),
    (Command: 'manual'; Action: ''; Options: ReportOptions + 'lang= form= no-html no-shots'; Least: 0; Most: 1;
      Usage: '[project dir] [--lang=ko] [--form=TForm ...] [--no-html] [--no-shots] [--json]'),
    (Command: 'manual'; Action: 'facts'; Options: ReportOptions + 'lang= form= missing'; Least: 0; Most: 1;
      Usage: '[project dir] [--lang=ko] [--form=TForm ...] [--missing]'),
    (Command: 'manual'; Action: 'check'; Options: ReportOptions + 'lang='; Least: 0; Most: 1;
      Usage: '[project dir] [--lang=ko] [--json]'),
    (Command: 'manual'; Action: 'set'; Options: ReportOptions + 'lang= file='; Least: 0; Most: 1;
      Usage: '[project dir] [--lang=ko] [--file=texts.json] [--json]'),
    (Command: 'manual'; Action: 'accept'; Options: ReportOptions + 'lang='; Least: 1; Most: -1;
      Usage: '[project dir] <TForm.Key ...> [--lang=ko]'),
    (Command: 'manual'; Action: 'rename'; Options: ReportOptions; Least: 2; Most: 3;
      Usage: '[project dir] <TForm.Old> <TForm.New>'),
    (Command: 'manual'; Action: 'page'; Options: ReportOptions + 'lang='; Least: 1; Most: 2;
      Usage: '[project dir] <TForm> [--lang=ko]'),
    (Command: 'form'; Action: 'schema'; Options: 'json brief'; Least: 0; Most: -1;
      Usage: '[Class[.Property] ...] [--brief]'),
    (Command: 'form'; Action: 'check'; Options: 'json'; Least: 1; Most: -1;
      Usage: 'File.form ... [--json]'),
    (Command: 'form'; Action: 'layout'; Options: 'json'; Least: 1; Most: -1;
      Usage: 'File.form|File.css ... [--json]'),
    (Command: 'form'; Action: 'shot'; Options: 'json out= size= dark'; Least: 1; Most: -1;
      Usage: 'File.form ... [--out=folder] [--size=WxH] [--dark] [--json]'),
    (Command: 'form'; Action: 'fmt'; Options: 'json write check'; Least: 1; Most: -1;
      Usage: 'File.form ... [--write | --check]'),
    (Command: 'form'; Action: 'apply'; Options: 'form= check'; Least: 1; Most: 1;
      Usage: '<changes.lumifigma-changes.json> [--form=File.form] [--check]'),
    (Command: 'report'; Action: 'check'; Options: 'json'; Least: 1; Most: -1;
      Usage: 'File.lumireport ... [--json]'),
    (Command: 'report'; Action: 'shot'; Options: 'json out='; Least: 1; Most: -1;
      Usage: 'File.lumireport ... [--out=folder] [--json]'),
    (Command: 'ci'; Action: 'init'; Options: ReportOptions + 'force'; Least: 0; Most: 1;
      Usage: '[folder] [--force] [--json]'),
    (Command: 'ci'; Action: 'run'; Options: ReportOptions + 'commit= fetch only-new sign out= keep= timeout='; Least: 0; Most: 1;
      Usage: '[folder] [--commit=name] [--fetch] [--only-new] [--sign] [--out=folder] [--keep=runs] [--timeout=minutes] [--json]'),
    (Command: 'api'; Action: ''; Options: 'json examples= brief search'; Least: 1; Most: -1;
      Usage: '<TType | TType.Member | Routine> [--examples=n] [--brief] | --search <word> ...'),
    (Command: 'hierarchy'; Action: ''; Options: 'json depth='; Least: 1; Most: 1;
      Usage: '<TType | TType.Member> [--depth=n] [--json]'),
    (Command: 'new'; Action: ''; Options: 'with= kind= template= style= list json title= description= company= version= lang='; Least: 0; Most: 2;
      Usage: '<Name> [folder] [--kind=app|console|test|library|activex|package | --template=id] [--with=tests,ci] [--style=id] [--title=text] [--description=text] [--company=name] [--version=n] [--lang=ko|en] | --list [--json]'),
    (Command: 'add'; Action: ''; Options: 'unit= tests= template= lang= create json'; Least: 2; Most: 3;
      Usage: 'form|frame|datamodule|dialog|unit|test <Name> [project] [--unit=name] [--create] [--tests=folder] [--template=ok|login|about|duallist] [--lang=ko|en] [--json]'),
    (Command: 'style'; Action: 'list'; Options: 'json lang='; Least: 0; Most: 0;
      Usage: '[--lang=ko|en] [--json]'),
    (Command: 'style'; Action: 'apply'; Options: 'json'; Least: 1; Most: 2;
      Usage: '<id> [project] [--json]'),
    (Command: 'remove'; Action: ''; Options: 'delete json'; Least: 1; Most: 2;
      Usage: '<Unit|Form> [project] [--delete] [--json]'),
    (Command: 'rename'; Action: ''; Options: 'unit= json'; Least: 2; Most: 3;
      Usage: '<OldName> <NewName> [project] [--unit=name] [--json]'),
    (Command: 'info'; Action: ''; Options: 'json'; Least: 0; Most: 1;
      Usage: '[project] [--json]'),
    (Command: 'debug'; Action: ''; Options: BuildOptions + 'stop-running break= eval= hits= timeout= --'; Least: 0; Most: 1;
      Usage: '[project dir] [--break=File.pas:line ...] [--eval=expr ...] [--hits=n] [--timeout=seconds] [--json] ' +
        '[-- the program''s own arguments]'),
    (Command: 'completion'; Action: ''; Options: ''; Least: 0; Most: 1;
      Usage: '[powershell]'),
    (Command: 'version'; Action: ''; Options: 'json'; Least: 0; Most: 0;
      Usage: '[--json]'),
    (Command: 'doctor'; Action: ''; Options: 'json'; Least: 0; Most: 1;
      Usage: '[project] [--json]'),
    (Command: 'clean'; Action: ''; Options: 'json all dry-run'; Least: 0; Most: 1;
      Usage: '[project dir|file.lumiproj] [--all] [--dry-run] [--json]'),
    (Command: 'agents'; Action: ''; Options: 'force'; Least: 0; Most: 1;
      Usage: '[folder] [--force]'),
    (Command: 'import'; Action: ''; Options: ReportOptions + 'force'; Least: 1; Most: 1;
      Usage: '<project>.dproj [--force] [--json]'),
    (Command: 'migrate'; Action: ''; Options: ReportOptions + 'out= check adapters codepage= list'; Least: 0; Most: 1;
      Usage: '<.dproj|.dfm|folder> --out=<new folder> [--check] [--adapters] [--codepage=n] [--json] | --list'),
    (Command: 'sqlmapper'; Action: ''; Options: ''; Least: 1; Most: 2;
      Usage: '<folder> [out.xml]'),
    (Command: 'ide'; Action: 'commands'; Options: 'kind:'; Least: 0; Most: 1;
      Usage: '[text] [--kind K]'),
    (Command: 'ide'; Action: 'call'; Options: 'kind:'; Least: 1; Most: -1;
      Usage: '<command> [args JSON | name=value ...] [--kind K]'),
    (Command: 'mcp'; Action: ''; Options: 'pid: kind:'; Least: 0; Most: 0;
      Usage: '[--pid N] [--kind K]'),
    (Command: 'dbg'; Action: 'slim'; Options: ''; Least: 1; Most: -1;
      Usage: '<file.dbg|program> ...'),
    (Command: 'dbg'; Action: 'lines'; Options: ''; Least: 2; Most: -1;
      Usage: '<report.txt> <file.dbg> ...')];

function CommandLineWords: TArray<string>;
begin
  Result := nil;
  var Count := 0;
  var Parts := CommandLineToArgvW(GetCommandLineW, Count);
  for var I := 1 to Count - 1 do
    Result := Result + [string(PPWSTR(PByte(Parts) + I * SizeOf(Pointer))^)];
  LocalFree(HLOCAL(Parts));
end;

function EditDistance(const AFirst, ASecond: string): Integer;
var
  Previous, Current: TArray<Integer>;
begin
  SetLength(Previous, Length(ASecond) + 1);
  for var J := 0 to Length(ASecond) do
    Previous[J] := J;
  for var I := 1 to Length(AFirst) do
  begin
    Current := nil;
    SetLength(Current, Length(ASecond) + 1);
    Current[0] := I;
    for var J := 1 to Length(ASecond) do
      Current[J] := Min(Min(Previous[J] + 1, Current[J - 1] + 1), Previous[J - 1] + (if AFirst[I] = ASecond[J] then 0 else 1));
    Previous := Current;
  end;
  Result := Previous[Length(ASecond)];
end;

{ ' - did you mean ...?' for the nearest of AKnown; '' when none is near }
function Suggestion(const AWord: string; const AKnown: TArray<string>; const APrefix: string = ''): string;
begin
  Result := '';
  var Word := LowerCase(AWord);
  { two letters changed places are two changes: lits, list }
  var Nearest := (if Length(Word) >= 4 then Max(2, Length(Word) div 3) else 1) + 1;
  for var Known in AKnown do
  begin
    var Distance := EditDistance(Word, Known);
    { the beginning of it }
    if (Length(Word) >= 2) and Known.StartsWith(Word) then
      Distance := 1;
    if Distance >= Nearest then
      Continue;
    Nearest := Distance;
    Result := ' - did you mean ' + APrefix + Known + '?';
  end;
end;

function UsageLine(const AUse: TCommandUse; const AExtra: string): string;
begin
  Result := '  lumi ' + AUse.Command + (if AUse.Action <> '' then ' ' + AUse.Action else '') +
    (if AUse.Usage <> '' then ' ' + AUse.Usage else '') + (if AUse.Command = 'migrate' then AExtra else '') + sLineBreak;
end;

function SummaryOf(const ACommand: string): string;
begin
  Result := '';
  for var Line in CommandSummaries do
    if Line.StartsWith(ACommand + '|') then
      Exit(Copy(Line, Length(ACommand) + 2, MaxInt));
end;

{ every command with what it is for, by what one wants to do }
function Overview: string;
begin
  Result := 'usage: lumi <command> [...]' + sLineBreak;
  for var Group in CommandGroups do
  begin
    var Bar := Pos('|', Group);
    Result := Result + sLineBreak + Copy(Group, 1, Bar - 1) + ':' + sLineBreak;
    for var Command in Copy(Group, Bar + 1, MaxInt).Split([' ']) do
      Result := Result + '  ' + Command.PadRight(12) + SummaryOf(Command) + sLineBreak;
  end;
  Result := Result + sLineBreak + 'lumi help <command>: how a command is used and what its options do' + sLineBreak;
end;

{ the options of a command that have a note, one line each }
function NotesOf(const ACommand: string): string;
begin
  var Taken: TArray<string> := nil;
  for var Use in CommandUses do
    if Use.Command = ACommand then
      for var Option in Use.Options.Split([' '], TStringSplitOptions.ExcludeEmpty) do
      begin
        var Name := if Option = '--' then Option else Option.TrimRight(['=', '?', ':']);
        var IsThere := False;
        for var Other in Taken do
          IsThere := IsThere or (Other = Name);
        if not IsThere then
          Taken := Taken + [Name];
      end;
  Result := '';
  for var Name in Taken do
  begin
    var Said := '';
    for var Line in OptionNotes do
    begin
      var Parts := Line.Split(['|']);
      if (Parts[1] = Name) and ((Parts[0] = ACommand) or ((Parts[0] = '*') and (Said = ''))) then
        Said := Parts[2];
    end;
    if Said <> '' then
      Result := Result + '  ' + (if Name = '--' then Name else '--' + Name).PadRight(16) + Said + sLineBreak;
  end;
  if Result <> '' then
    Result := 'options:' + sLineBreak + Result;
end;

{ ACommand '': of all of them. AWithNotes: asked for as help, with what the command and its options do }
function UsageOf(const ACommand, AExtra: string; AWithNotes: Boolean): string;
begin
  if ACommand = '' then
    Exit(Overview);
  Result := 'usage:' + sLineBreak;
  for var Use in CommandUses do
    if Use.Command = ACommand then
      Result := Result + UsageLine(Use, AExtra);
  if AWithNotes then
    Result := 'lumi ' + ACommand + ' - ' + SummaryOf(ACommand) + sLineBreak + sLineBreak + Result + NotesOf(ACommand);
end;

function CommandNames: TArray<string>;
begin
  Result := nil;
  for var Use in CommandUses do
    if (Length(Result) = 0) or (Result[High(Result)] <> Use.Command) then
      Result := Result + [Use.Command];
end;

{ the choices a usage line writes as a|b|c, after AStart ("--name="); '' the first word of the line }
function ChoicesOf(const AUsage, AStart: string): TArray<string>;
begin
  Result := nil;
  var At := 1;
  if AStart <> '' then
  begin
    At := Pos(AStart, AUsage);
    if At = 0 then
      Exit;
    Inc(At, Length(AStart));
  end;
  var Stop := At;
  while (Stop <= Length(AUsage)) and CharInSet(AUsage[Stop], ['a'..'z', '0'..'9', '|', '-']) do
    Inc(Stop);
  var Words := Copy(AUsage, At, Stop - At);
  if Words.Contains('|') then
    Result := Words.Split(['|']);
end;

function CompletionScript: string;

  function Quoted(const AWords: TArray<string>): string;
  begin
    Result := '';
    for var Word in AWords do
      Result := Result + (if Result = '' then '' else ',') + '''' + Word + '''';
    Result := '@(' + Result + ')';
  end;

begin
  var Entries := '';
  var Actions := '';
  for var Command in CommandNames do
  begin
    var Words: TArray<string> := nil;
    for var Use in CommandUses do
      if Use.Command = Command then
      begin
        var Options: TArray<string> := nil;
        for var Option in Use.Options.Split([' '], TStringSplitOptions.ExcludeEmpty) do
          if Option <> '--' then
          begin
            var Name := Option.TrimRight(['=', '?', ':']);
            var Choices := ChoicesOf(Use.Usage, '--' + Name + '=');
            for var Choice in Choices do
              Options := Options + ['--' + Name + '=' + Choice];
            if Choices = nil then
              Options := Options + ['--' + Name + (if Option.EndsWith('=') then '=' else '')];
          end;
        var Key := Command;
        if Use.Action <> '' then
        begin
          Words := Words + [Use.Action];
          Key := Command + ' ' + Use.Action;
        end
        else
          Words := Words + ChoicesOf(Use.Usage, '');
        Entries := Entries + '    ''' + Key + ''' = ' + Quoted(Options) + sLineBreak;
      end;
    if Words <> nil then
      Actions := Actions + '    ''' + Command + ''' = ' + Quoted(Words) + sLineBreak;
  end;
  Result := string.Join(sLineBreak, [
    '# lumi completion powershell | Out-String | Invoke-Expression   (in $PROFILE to keep it)',
    'Register-ArgumentCompleter -Native -CommandName lumi, lumi.exe -ScriptBlock {',
    '  param($wordToComplete, $commandAst, $cursorPosition)',
    '  $commands = ' + Quoted(CommandNames + ['help']),
    '  $actions = @{', Actions.TrimRight, '  }',
    '  $options = @{', Entries.TrimRight, '  }',
    '  $words = @($commandAst.CommandElements | ForEach-Object { $_.ToString() })',
    '  $given = $words.Count - 1',
    '  if ($wordToComplete) { $given-- }',
    '  $list = @()',
    '  if ($given -le 0) { $list = $commands }',
    '  else {',
    '    $command = $words[1]',
    '    $key = $command',
    '    if ($given -ge 2 -and $options.ContainsKey("$command $($words[2])")) { $key = "$command $($words[2])" }',
    '    if ($wordToComplete.StartsWith(''-'')) { $list = $options[$key] }',
    '    elseif ($given -eq 1) { if ($command -eq ''help'') { $list = $commands } else { $list = $actions[$command] } }',
    '  }',
    '  $list | Where-Object { $_ -and $_.StartsWith($wordToComplete) } |',
    '    ForEach-Object { [System.Management.Automation.CompletionResult]::new($_) }',
    '}']);
end;

function IsHelp(const AWord: string): Boolean;
begin
  Result := (AWord = '--help') or (AWord = '-h') or (AWord = '-?') or (AWord = '/?');
end;

{ what is wrong with an option, '' nothing; ATakesNext: the word behind it is its value }
function OptionProblem(const AOption: string; const AUse: TCommandUse; out ATakesNext: Boolean): string;
begin
  ATakesNext := False;
  var Name := AOption.TrimLeft(['-']);
  var HasValue := Name.Contains('=');
  if HasValue then
    Name := Copy(Name, 1, Pos('=', Name) - 1);
  var Known: TArray<string> := nil;
  for var Option in AUse.Options.Split([' '], TStringSplitOptions.ExcludeEmpty) do
  begin
    if Option = '--' then
      Continue;
    var Kind := Option[Length(Option)];
    var KnownName := Option.TrimRight(['=', '?', ':']);
    Known := Known + [KnownName];
    if not AOption.StartsWith('--') or (Name <> KnownName) then
      Continue;
    if Kind = '=' then
      Exit(if HasValue then '' else '--' + Name + ' needs a value: --' + Name + '=...');
    if Kind = '?' then
      Exit('');
    if Kind = ':' then
    begin
      ATakesNext := True;
      Exit(if HasValue then '--' + Name + ' takes its value as the next word' else '');
    end;
    Exit(if HasValue then '--' + Name + ' takes no value' else '');
  end;
  Result := 'no option ' + AOption + Suggestion(Name, Known, '--');
end;

function CheckArguments(const AWords: TArray<string>; const ATakesOption: TOptionTest;
  const AExtraUsage: string): TArgumentsAnswer;

  function Answer(AOutcome: TArgumentsOutcome; const AProblem, ACommand: string): TArgumentsAnswer;
  begin
    Result.Outcome := AOutcome;
    Result.Problem := AProblem;
    Result.Usage := if AOutcome = aoRight then '' else UsageOf(ACommand, AExtraUsage, AOutcome = aoHelp);
  end;

begin
  if Length(AWords) = 0 then
    Exit(Answer(aoWrong, '', ''));

  { the command }
  var Names := CommandNames;
  var Command := LowerCase(AWords[0]);
  if Command = '--version' then
    Command := 'version';
  if Command = 'test' then
    Command := 'selftest';
  var IsAsking := (Command = 'help') or IsHelp(Command);
  if IsAsking then
  begin
    if Length(AWords) = 1 then
      Exit(Answer(aoHelp, '', ''));
    Command := LowerCase(AWords[1]);
    if Command = 'test' then
      Command := 'selftest';
  end;
  var IsCommand := False;
  for var Name in Names do
    IsCommand := IsCommand or (Name = Command);
  if not IsCommand then
  begin
    Result := Answer(aoWrong, 'lumi: no command ' + Command + Suggestion(Command, Names), '');
    { not the long table: the answer would be out of sight above it }
    Result.Usage := 'the commands: ' + string.Join(', ', Names) + sLineBreak + 'lumi help [command] has how they are used' + sLineBreak;
    Exit;
  end;
  if IsAsking then
    Exit(Answer(aoHelp, '', Command));

  { its action, the first word behind it }
  var Actions: TArray<string> := nil;
  var Use := Default(TCommandUse);
  var Word := if Length(AWords) > 1 then AWords[1] else '';
  for var Candidate in CommandUses do
    if Candidate.Command = Command then
    begin
      if Candidate.Action <> '' then
        Actions := Actions + [Candidate.Action];
      if (Candidate.Action = '') or (Candidate.Action = LowerCase(Word)) then
        Use := Candidate;
    end;
  if IsHelp(Word) or ((Length(Actions) > 0) and SameText(Word, 'help')) then
    Exit(Answer(aoHelp, '', Command));
  if Use.Command = '' then
    Exit(Answer(aoWrong, 'lumi ' + Command + ': ' + (if Word = '' then 'what to do is missing' else 'no action ' + Word +
      Suggestion(Word, Actions)) + ' (' + string.Join(', ', Actions) + ')', Command));
  var Title := 'lumi ' + Command + (if Use.Action <> '' then ' ' + Use.Action else '') + ': ';

  { the rest: options and names }
  var Given := 0;
  var I := if Use.Action <> '' then 2 else 1;
  while I <= High(AWords) do
  begin
    Word := AWords[I];
    Inc(I);
    if IsHelp(Word) then
      Exit(Answer(aoHelp, '', Command));
    if Word = '--' then
    begin
      if Use.Options.EndsWith(' --') then
        Break;
      Exit(Answer(aoWrong, Title + 'nothing goes behind --', Command));
    end;
    if Word.StartsWith('-') and (Length(Word) > 1) then
    begin
      var TakesNext: Boolean;
      var Problem := OptionProblem(Word, Use, TakesNext);
      if (Problem <> '') and (Command = 'migrate') and Assigned(ATakesOption) and ATakesOption(Word) then
        Problem := '';
      if (Problem = '') and TakesNext then
      begin
        if I > High(AWords) then
          Problem := Word + ' needs a value'
        else
          Inc(I);
      end;
      if Problem <> '' then
        Exit(Answer(aoWrong, Title + Problem, Command));
      Continue;
    end;

    Inc(Given);
    if (Command = 'ide') and (Given > 1) and not Word.StartsWith('{') and (Pos('=', Word) < 2) then
      Exit(Answer(aoWrong, Title + Word + ' is neither JSON nor name=value', Command));
    { a misspelt action is taken for a name }
    if (Length(Actions) > 0) and (Use.Action = '') and
      ((Use.Most = 0) or not (FileExists(Word) or DirectoryExists(Word))) then
      Exit(Answer(aoWrong, Title + (if Use.Most = 0 then 'no action ' else 'no action and no folder ') + Word +
        Suggestion(Word, Actions), Command));
    if (Use.Most >= 0) and (Given > Use.Most) then
      Exit(Answer(aoWrong, Title + 'too much: ' + Word, Command));
  end;
  if Given < Use.Least then
    Exit(Answer(aoWrong, Title + 'something is missing', Command));
  Result := Answer(aoRight, '', Command);
end;

end.
