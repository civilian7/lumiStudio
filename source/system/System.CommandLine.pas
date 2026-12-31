/// <summary>
///   Command line parsing: GNU long option style.
///   Supported forms:
///     --name=value     : option (value)  e.g. --run-script=tests/a.js
///     --name           : flag            e.g. --safe
///     --name value     : option (value): only for names declared as value options (see below)
///     positional       : positional argument e.g. MyApp file.db
///   The basic <c>Parse</c> does not take space separation (--name value): name becomes a flag and the next token is
///   treated as positional. If space separation is needed, use <c>Parse(AArgs, AValueOptions)</c>, which takes the
///   value option names.
///   After `--` everything is positional.
///
///   Convention (standard): all arguments an app receives and passes between apps follow this:
///   <list type="bullet">
///     <item>Splitting follows the Windows standard (<c>CommandLineToArgvW</c>): the double quote and backslash rules are
///       the same as the C runtime, .NET and PowerShell. Warning: Delphi's <c>ParamStr</c> does not follow these rules
///       (it splits <c>"</c> and <c>a\"b</c> differently): do not use it.</item>
///     <item>Options are GNU style: <c>--name=value</c>, <c>--name value</c> (value option), <c>--flag</c>, short
///       <c>-n value</c>, <c>-abc</c> (flag bundle). The <c>/x</c> form is not accepted (confused with paths).</item>
///     <item>Response file <c>@args.txt</c>: the arguments split by lines and spaces are expanded in place (command line
///       length limit, keeping secrets off the command line).</item>
///     <item>When passing on, use <see cref="BuildCommandLine"/>: the receiver restores it by the same rules.</item>
///     <item>Declare what is accepted with <see cref="TCommandLineSpec"/> and accept strictly with <c>ParseSpec</c>: unknown
///       options, missing values and missing required arguments are errors. <c>--help</c>, <c>-h</c>, <c>-?</c> are always
///       accepted, and help is made from the declarations (<c>HelpText</c>).</item>
///   </list>
/// </summary>
unit System.CommandLine;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections;
{$ENDREGION}

type
  /// <summary>Option kind.</summary>
  TCmdOptionKind = (
    /// Only presence, without a value.
    cokFlag,
    /// One value.
    cokValue,
    /// Several values: the same option is repeated (<c>--include=a --include=b</c>).
    cokList
  );

  /// <summary>One declared option.</summary>
  TCmdOption = record
    Name: string;
    Short: Char;
    Kind: TCmdOptionKind;
    ValueName: string;
    Description: string;
    Required: Boolean;
  end;

  /// <summary>One declared positional argument.</summary>
  TCmdPositional = record
    Name: string;
    Description: string;
    Required: Boolean;
  end;

  /// <summary>Declaration of the arguments an app accepts: strict parsing (<c>TCommandLine.ParseSpec</c>) and help use this.</summary>
  /// <remarks>Call in a chain: <c>TCommandLineSpec.Create.Value('out', 'path', '결과 파일').Flag('verbose', '자세히', 'v')</c>.</remarks>
  TCommandLineSpec = class
  strict private
    FOptions: TList<TCmdOption>;
    FPositionals: TList<TCmdPositional>;
    FResponseFiles: Boolean;
    FExtraPositionals: Boolean;
    function Add(const AName, AValueName, ADescription: string; AShort: Char; AKind: TCmdOptionKind;
      ARequired: Boolean): TCommandLineSpec;
  public
    constructor Create;
    destructor Destroy; override;
    /// <summary>Flag (<c>--name</c>).</summary>
    function Flag(const AName, ADescription: string; AShort: Char = #0): TCommandLineSpec;
    /// <summary>One value (<c>--name=v</c>, <c>--name v</c>, <c>-s v</c>).</summary>
    function Value(const AName, AValueName, ADescription: string; AShort: Char = #0;
      ARequired: Boolean = False): TCommandLineSpec;
    /// <summary>Several values: given by repetition.</summary>
    function List(const AName, AValueName, ADescription: string; AShort: Char = #0): TCommandLineSpec;
    /// <summary>Positional arguments (in order).</summary>
    function Positional(const AName, ADescription: string; ARequired: Boolean = False): TCommandLineSpec;
    /// <summary>Accepts more positional arguments than declared (several files etc.). An error by default.</summary>
    function ExtraPositionals(AAllow: Boolean = True): TCommandLineSpec;
    /// <summary>Expands <c>@file</c> as a response file. Off by default: when off, arguments starting with <c>@</c> are positional.</summary>
    function ResponseFiles(AAllow: Boolean = True): TCommandLineSpec;
    /// <summary>Help made from the declarations.</summary>
    /// <param name="AProgram">Name used in the usage line. If empty, the executable name.</param>
    function HelpText(const AProgram: string = ''): string;
    function TryFind(const AName: string; out AOption: TCmdOption): Boolean;
    function TryFindShort(AShort: Char; out AOption: TCmdOption): Boolean;
    property Options: TList<TCmdOption> read FOptions;
    property Positionals: TList<TCmdPositional> read FPositionals;
    property AllowResponseFiles: Boolean read FResponseFiles;
    property AllowExtraPositionals: Boolean read FExtraPositionals;
  end;

  /// <summary>Splits command line arguments into option values, flags and positional arguments for lookup.</summary>
  TCommandLine = class
  strict private
    class var FInstance: TCommandLine;

    class constructor Create;
    class destructor Destroy;
  private
    FFlags: TDictionary<string, Boolean>;
    FPositional: TArray<string>;
    FValues: TDictionary<string, string>;

    FLists: TDictionary<string, TArray<string>>;
    procedure ParseInternal(const AArgs, AValueOptions: TArray<string>);
    function ParseSpecInternal(const AArgs: TArray<string>; ASpec: TCommandLineSpec): TArray<string>;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   Full argument list (for debug output).
    /// </summary>
    function  DumpText: string;
    /// <summary>
    ///   Option value. ADefault if absent.
    /// </summary>
    /// <param name="AName">Option name (without <c>--</c>, case-insensitive).</param>
    /// <param name="ADefault">String to return when there is no value.</param>
    /// <returns>
    ///   V received as <c>--name=V</c>. If parsed with the name declared as a value option
    ///   (<c>Parse(AArgs, AValueOptions)</c>), the V of <c>--name V</c> also comes out here.
    /// </returns>
    /// <remarks>
    ///   Warning: with the basic <c>Parse</c> the V of <c>--name V</c> does not come: name becomes a flag and V a
    ///   positional argument.
    /// </remarks>
    function  GetValue(const AName: string; const ADefault: string = ''): string;
    /// <summary>Reads an option value as a boolean.</summary>
    /// <param name="AName">Option name.</param>
    /// <param name="ADefault">Value to return when the value cannot be interpreted.</param>
    /// <returns>True for true/1/yes/on, False for false/0/no/off. True if there is only the flag without a value.</returns>
    function  GetValueBool(const AName: string; ADefault: Boolean = False): Boolean;
    /// <summary>Reads an option value as an integer.</summary>
    /// <param name="AName">Option name.</param>
    /// <param name="ADefault">Value to return if absent or not an integer.</param>
    function  GetValueInt(const AName: string; ADefault: Integer = 0): Integer;
    /// <summary>
    ///   Whether the flag exists. True for --name or --name=....
    /// </summary>
    function  HasFlag(const AName: string): Boolean;
    /// <summary>
    ///   Parses the current process's arguments into the singleton.
    ///   Call `TCommandLine.Parse;` once, then use `Instance`.
    /// </summary>
    class procedure Parse; overload; static;
    /// <summary>
    ///   Parses an arbitrary argument array (for tests).
    /// </summary>
    class procedure Parse(const AArgs: TArray<string>); overload; static;
    /// <summary>
    ///   Parses an argument array, but also accepts space-separated values (<c>--name value</c>) for the given names.
    /// </summary>
    /// <param name="AArgs">Arguments to parse. For the current process's, <see cref="ProcessArgs"/>.</param>
    /// <param name="AValueOptions">
    ///   Option names that take a value (without <c>--</c>, case-insensitive). When such a name comes without <c>=</c> and
    ///   the next token does not start with <c>--</c>, that token is consumed as the value.
    /// </param>
    /// <remarks>
    ///   Warning: this is opt-in. Undeclared names are split into flag + positional argument as before: consuming
    ///   the next token without knowing what takes a value would make the <c>file.db</c> of <c>--safe file.db</c> disappear.
    ///   Warning: a value that itself starts with <c>--</c> cannot be passed space-separated: write <c>--name=--x</c>.
    ///   Warning: the <c>--name=value</c> form works regardless of declaration. If there is no value (<c>--name</c> at the
    ///   end) it remains only as a flag.
    /// </remarks>
    class procedure Parse(const AArgs, AValueOptions: TArray<string>); overload; static;
    /// <summary>Returns the current process's arguments (without the executable name) split by the Windows standard rules.</summary>
    /// <remarks>Warning: does not use <c>ParamStr</c>: it splits <c>\"</c> inside double quotes and trailing backslashes differently from the standard.</remarks>
    class function ProcessArgs: TArray<string>; static;
    /// <summary>Splits a command line string by the Windows standard rules (<c>CommandLineToArgvW</c>). The first token is also treated as an argument.</summary>
    class function SplitArgs(const ACommandLine: string): TArray<string>; static;
    /// <summary>
    ///   Parses strictly as declared and applies to <see cref="Instance"/>. Unknown options, missing values, values given to
    ///   flags, missing required options and positional arguments, and surplus positional arguments are reported in
    ///   <paramref name="AErrors"/> (one human-readable line each).
    /// </summary>
    /// <returns>True if there are no errors. True even with <c>--help</c>: the caller checks <c>HasFlag('help')</c> and prints the help.</returns>
    class function ParseSpec(const AArgs: TArray<string>; ASpec: TCommandLineSpec;
      out AErrors: TArray<string>): Boolean; static;
    /// <summary>Values of a multi-value option (<c>cokList</c>). Empty array if none.</summary>
    function GetValues(const AName: string): TArray<string>;
    /// <summary>
    ///   Looks for one value without a declaration: <c>--name=v</c>, <c>-name=v</c>, <c>--name v</c> (if the next argument is
    ///   not an option). Several names can be given.
    /// </summary>
    /// <remarks>
    ///   Does not touch the shared object (<see cref="Instance"/>): use it when a library looks at just a few of its own
    ///   options (so as not to overwrite the app's <c>ParseSpec</c> result). The arguments an app accepts as a whole are
    ///   declared and received with <c>ParseSpec</c>.
    /// </remarks>
    class function FindValue(const AArgs: TArray<string>; const ANames: array of string; out AValue: string): Boolean; static;
    /// <summary>
    ///   The AIndex-th positional argument. Empty string if out of range.
    /// </summary>
    function  Positional(AIndex: Integer): string;
    /// <summary>
    ///   Number of positional arguments (pure values that are not options).
    /// </summary>
    function  PositionalCount: Integer;

    /// <summary>Returns the shared object holding the result of the last <c>Parse</c> call.</summary>
    class property Instance: TCommandLine read FInstance;
  end;

/// <summary>Quotes one argument by the Windows standard rules: the receiver (<c>CommandLineToArgvW</c>, C runtime) restores it as is.</summary>
/// <remarks>An empty string becomes <c>""</c>. Left as is if there is no space, tab or double quote.</remarks>
function QuoteArg(const AArg: string): string;
/// <summary>Quotes the arguments and joins them into one line: for passing to another process (admin helper, already running instance).</summary>
function BuildCommandLine(const AArgs: TArray<string>): string;

{ ---- options read from an object (RTTI) ----

  The options are an object: its published properties, read by RTTI, with attributes for the rest (every
  published property is an option; its long name is the property's name in kebab case, PageSize ->
  --page-size). [Option] names it, [Required] makes it needed, [Arguments] on a TStrings property takes the
  arguments, [Description] on the class is the help's first line. A string list property that is not
  [Arguments] collects a repeated option. --help and -h ask for the help made from the same declarations.
  The platform's own options (--set, --selftest, --formcheck, --lumi-elevated ...) are left to the
  platform. Application.ParseCommandLine(Options) is the usual way in. }

type
  { [Option('o', 'output', 'Write the report to FILE', 'FILE')]: short name
    ('' for none), long name ('' for the property's name in kebab case),
    help text, the value's name in the help }
  OptionAttribute = class(TCustomAttribute)
  private
    FShort, FLong, FHelp, FValueName: string;
  public
    constructor Create(const AShort, ALong: string; const AHelp: string = ''; const AValueName: string = '');
    property Short: string read FShort;
    property Long: string read FLong;
    property Help: string read FHelp;
    property ValueName: string read FValueName;
  end;

  { [Required]: the option must be given }
  RequiredAttribute = class(TCustomAttribute);

  { [Arguments('FILE', 'Files to open')] on a TStrings property: the
    arguments that are not options }
  ArgumentsAttribute = class(TCustomAttribute)
  private
    FValueName, FHelp: string;
  public
    constructor Create(const AValueName: string; const AHelp: string = '');
    property ValueName: string read FValueName;
    property Help: string read FHelp;
  end;

  { [Description('...')] on the options class: the help's first line }
  DescriptionAttribute = class(TCustomAttribute)
  private
    FText: string;
  public
    constructor Create(const AText: string);
    property Text: string read FText;
  end;

  TParseOutcome = (poOk, poHelp, poErrors);

/// <summary>Fills AOptions from AArgs. poHelp: --help was asked for; poErrors: AErrors says what is wrong.</summary>
function ParseOptions(AOptions: TObject; const AArgs: TArray<string>; AErrors: TStrings): TParseOutcome;
/// <summary>The help text for AOptions: usage line, description, options.</summary>
function OptionsHelp(AOptions: TObject; const AProgram: string): string;
/// <summary>The platform's own options and how many values each takes; -1 if it is not one.</summary>
function PlatformOptionArity(const AName: string): Integer;

implementation

{$REGION 'uses'}
uses
  System.StrUtils,
  System.IOUtils,
{$IFDEF MSWINDOWS}
  Winapi.Windows,
  Winapi.ShellAPI,
{$ENDIF}
  System.Variants,
  System.TypInfo,
  System.TypInfoExt,
  System.Lang;
{$ENDREGION}

var
  { numbers on the command line are written with a dot, whatever the locale }
  Invariant: TFormatSettings;

resourcestring
  SCmdUnknownOption = '알 수 없는 옵션: %s';
  SCmdMissingValue = '%s 에 값이 없습니다';
  SCmdFlagWithValue = '%s 는 값을 받지 않습니다';
  SCmdRequiredOption = '%s 가 필요합니다';
  SCmdRequiredPositional = '%s 가 필요합니다';
  SCmdTooManyPositionals = '남는 인자: %s';
  SCmdResponseFile = '응답 파일을 읽지 못했습니다: %s';
  SCmdResponseDepth = '응답 파일이 너무 깊게 이어집니다: %s';
  SCmdUsage = '사용법: %s';
  SCmdOptionsHeader = '옵션:';
  SCmdOptionsUsage = '[옵션]';
  SCmdHelp = '이 도움말';
  SCmdRequired = '(필수)';

const
  { 응답 파일 안의 응답 파일 — 고리를 막는다. }
  RESPONSE_FILE_DEPTH = 8;

function QuoteArg(const AArg: string): string;
begin
  if (AArg <> '') and (AArg.IndexOfAny([' ', #9, #10, #11, '"']) < 0) then
  begin
    Exit(AArg);
  end;

  { 역슬래시는 큰따옴표 앞에서만 특별하다 — 그 앞의 역슬래시는 두 배로, 큰따옴표는 \" 로. 끝의 역슬래시도 닫는 따옴표 앞이라 두 배. }
  var LSB := TStringBuilder.Create;
  try
    LSB.Append('"');
    var LSlashes := 0;
    for var C in AArg do
    begin
      if C = '\' then
      begin
        Inc(LSlashes);
        Continue;
      end;

      if C = '"' then
      begin
        LSB.Append('\', LSlashes * 2 + 1);
        LSB.Append('"');
      end
      else
      begin
        LSB.Append('\', LSlashes);
        LSB.Append(C);
      end;

      LSlashes := 0;
    end;

    LSB.Append('\', LSlashes * 2);
    LSB.Append('"');
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function BuildCommandLine(const AArgs: TArray<string>): string;
begin
  var LParts: TArray<string> := nil;
  for var A in AArgs do
  begin
    LParts := LParts + [QuoteArg(A)];
  end;

  Result := string.Join(' ', LParts);
end;

{$REGION 'TCommandLineSpec'}
constructor TCommandLineSpec.Create;
begin
  inherited;
  FOptions := TList<TCmdOption>.Create;
  FPositionals := TList<TCmdPositional>.Create;
end;

destructor TCommandLineSpec.Destroy;
begin
  FPositionals.Free;
  FOptions.Free;
  inherited;
end;

function TCommandLineSpec.Add(const AName, AValueName, ADescription: string; AShort: Char; AKind: TCmdOptionKind;
  ARequired: Boolean): TCommandLineSpec;
begin
  var O: TCmdOption;
  O.Name := AName.ToLower;
  O.Short := AShort;
  O.Kind := AKind;
  O.ValueName := AValueName;
  O.Description := ADescription;
  O.Required := ARequired;
  FOptions.Add(O);
  Result := Self;
end;

function TCommandLineSpec.Flag(const AName, ADescription: string; AShort: Char): TCommandLineSpec;
begin
  Result := Add(AName, '', ADescription, AShort, cokFlag, False);
end;

function TCommandLineSpec.Value(const AName, AValueName, ADescription: string; AShort: Char;
  ARequired: Boolean): TCommandLineSpec;
begin
  Result := Add(AName, AValueName, ADescription, AShort, cokValue, ARequired);
end;

function TCommandLineSpec.List(const AName, AValueName, ADescription: string; AShort: Char): TCommandLineSpec;
begin
  Result := Add(AName, AValueName, ADescription, AShort, cokList, False);
end;

function TCommandLineSpec.Positional(const AName, ADescription: string; ARequired: Boolean): TCommandLineSpec;
begin
  var P: TCmdPositional;
  P.Name := AName;
  P.Description := ADescription;
  P.Required := ARequired;
  FPositionals.Add(P);
  Result := Self;
end;

function TCommandLineSpec.ExtraPositionals(AAllow: Boolean): TCommandLineSpec;
begin
  FExtraPositionals := AAllow;
  Result := Self;
end;

function TCommandLineSpec.ResponseFiles(AAllow: Boolean): TCommandLineSpec;
begin
  FResponseFiles := AAllow;
  Result := Self;
end;

function TCommandLineSpec.TryFind(const AName: string; out AOption: TCmdOption): Boolean;
begin
  for var O in FOptions do
  begin
    if SameText(O.Name, AName) then
    begin
      AOption := O;
      Exit(True);
    end;
  end;

  Result := False;
end;

function TCommandLineSpec.TryFindShort(AShort: Char; out AOption: TCmdOption): Boolean;
begin
  for var O in FOptions do
  begin
    if (O.Short <> #0) and (O.Short = AShort) then
    begin
      AOption := O;
      Exit(True);
    end;
  end;

  Result := False;
end;

function TCommandLineSpec.HelpText(const AProgram: string): string;
begin
  var LProgram := AProgram;
  if LProgram = '' then
  begin
    LProgram := TPath.GetFileNameWithoutExtension(ParamStr(0));
  end;

  var LUsage := LProgram + ' ' + SRes(@SCmdOptionsUsage);
  for var P in FPositionals do
  begin
    if P.Required then
    begin
      LUsage := LUsage + ' <' + P.Name + '>';
    end
    else
    begin
      LUsage := LUsage + ' [' + P.Name + ']';
    end;
  end;

  if FExtraPositionals then
  begin
    LUsage := LUsage + ' ...';
  end;

  var LSB := TStringBuilder.Create;
  try
    LSB.AppendLine(Format(SRes(@SCmdUsage), [LUsage]));
    LSB.AppendLine;
    LSB.AppendLine(SRes(@SCmdOptionsHeader));
    var LRows: TArray<TArray<string>> := [['-h, --help', SRes(@SCmdHelp)]];
    for var O in FOptions do
    begin
      var LLeft := '    ';
      if O.Short <> #0 then
      begin
        LLeft := '-' + O.Short + ', ';
      end;

      LLeft := LLeft + '--' + O.Name;
      if O.Kind <> cokFlag then
      begin
        LLeft := LLeft + '=<' + O.ValueName + '>';
      end;

      var LRight := O.Description;
      if O.Required then
      begin
        LRight := LRight + ' ' + SRes(@SCmdRequired);
      end;

      { a row first: FPC types a nested [[...]] literal as an open array }
      var LRow: TArray<string> := [LLeft, LRight];
      LRows := LRows + [LRow];
    end;

    for var P in FPositionals do
    begin
      var LRow: TArray<string> := ['<' + P.Name + '>', P.Description];
      LRows := LRows + [LRow];
    end;

    var LWidth := 0;
    for var R in LRows do
    begin
      if R[0].Length > LWidth then
      begin
        LWidth := R[0].Length;
      end;
    end;

    for var R in LRows do
    begin
      LSB.AppendLine('  ' + R[0].PadRight(LWidth + 2) + R[1]);
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TCommandLine'}

class constructor TCommandLine.Create;
begin
  FInstance := TCommandLine.Create;
end;

class destructor TCommandLine.Destroy;
begin
  FreeAndNil(FInstance);
end;

constructor TCommandLine.Create;
begin
  inherited;

  FFlags := TDictionary<string, Boolean>.Create;
  FValues := TDictionary<string, string>.Create;
  FLists := TDictionary<string, TArray<string>>.Create;
  FPositional := nil;
end;

destructor TCommandLine.Destroy;
begin
  FFlags.Free;
  FValues.Free;
  FLists.Free;

  inherited;
end;

{$IFNDEF MSWINDOWS}
{ CommandLineToArgvW's rules. The first text is a program's path: up to the next quote when it begins with one, else up
  to a blank, and a backslash is a backslash. In the others blanks separate outside quotes; before a quote two
  backslashes are one, and an odd one makes the quote a character; the third quote in a row (the one that opened
  counts) is a character and ends the quoting. }
function SplitAsWindows(const ACommandLine: string): TArray<string>;

  function IsBlank(ACharacter: Char): Boolean;
  begin
    Result := (ACharacter = ' ') or (ACharacter = #9);
  end;

begin
  Result := nil;
  var Text := ACommandLine + #0;
  var Last := Length(ACommandLine);
  var At := 1;
  if Text[1] = '"' then
  begin
    At := 2;
    while (At <= Last) and (Text[At] <> '"') do
      Inc(At);
    Result := [Copy(Text, 2, At - 2)];
    Inc(At);
  end
  else
  begin
    while (At <= Last) and not IsBlank(Text[At]) do
      Inc(At);
    Result := [Copy(Text, 1, At - 1)];
  end;

  while True do
  begin
    while (At <= Last) and IsBlank(Text[At]) do
      Inc(At);
    if At > Last then
      Exit;
    var Piece := '';
    var Quotes := 0;
    while (At <= Last) and ((Quotes > 0) or not IsBlank(Text[At])) do
    begin
      var Slashes := 0;
      while (At <= Last) and (Text[At] = '\') do
      begin
        Inc(Slashes);
        Inc(At);
      end;
      if (At > Last) or (Text[At] <> '"') then
      begin
        Piece := Piece + StringOfChar('\', Slashes);
        if (At <= Last) and (Slashes = 0) then
        begin
          Piece := Piece + Text[At];
          Inc(At);
        end;
        Continue;
      end;
      Piece := Piece + StringOfChar('\', Slashes div 2);
      if Odd(Slashes) then
        Piece := Piece + '"'
      else
        Inc(Quotes);
      Inc(At);
      while (At <= Last) and (Text[At] = '"') do
      begin
        Inc(Quotes);
        if Quotes = 3 then
        begin
          Piece := Piece + '"';
          Quotes := 0;
        end;
        Inc(At);
      end;
      if Quotes = 2 then
        Quotes := 0;
    end;
    Result := Result + [Piece];
  end;
end;
{$ENDIF}

class function TCommandLine.SplitArgs(const ACommandLine: string): TArray<string>;
begin
  Result := nil;
  { 주의: 빈 문자열을 주면 CommandLineToArgvW 는 실행 파일 경로를 돌려준다 — 그 전에 끊는다. }
  if Trim(ACommandLine) = '' then
  begin
    Exit;
  end;

{$IFNDEF MSWINDOWS}
  Result := SplitAsWindows(ACommandLine);
{$ELSE}
  var LCount := 0;
  var LArgv := CommandLineToArgvW(PChar(ACommandLine), LCount);
  if LArgv = nil then
  begin
    RaiseLastOSError;
  end;

  try
    SetLength(Result, LCount);
    var P := LArgv;
    for var I := 0 to LCount - 1 do
    begin
      Result[I] := P^;
      Inc(P);
    end;
  finally
    LocalFree(HLOCAL(LArgv));
  end;
{$ENDIF}
end;

class function TCommandLine.ProcessArgs: TArray<string>;
begin
  { 첫 토큰은 실행 파일 — 첫 토큰만 따로 규칙(역슬래시를 특별히 보지 않음)이 있으므로 OS 가 나눈 그대로 버린다. }
{$IFDEF MSWINDOWS}
  Result := Copy(SplitArgs(GetCommandLine), 1, MaxInt);
{$ELSE}
  { they came as separate texts: nothing to split }
  Result := nil;
  for var I := 1 to ParamCount do
  begin
    Result := Result + [ParamStr(I)];
  end;
{$ENDIF}
end;

{ @파일 을 편다. 파일 안은 명령줄과 같은 규칙(줄바꿈도 구분자)이다. }
function ExpandResponseFiles(const AArgs: TArray<string>; ADepth: Integer; var AErrors: TArray<string>): TArray<string>;
begin
  Result := nil;
  for var A in AArgs do
  begin
    if (A.Length < 2) or (A[1] <> '@') then
    begin
      Result := Result + [A];
      Continue;
    end;

    var LFile := A.Substring(1);
    if ADepth >= RESPONSE_FILE_DEPTH then
    begin
      AErrors := AErrors + [Format(SRes(@SCmdResponseDepth), [LFile])];
      Continue;
    end;

    var LText := '';
    try
      LText := TFile.ReadAllText(LFile);
    except
      AErrors := AErrors + [Format(SRes(@SCmdResponseFile), [LFile])];
      Continue;
    end;

    { 첫 토큰 규칙을 피하려고 앞에 자리 하나를 두고 나눈 뒤 버린다. }
    var LTokens := TCommandLine.SplitArgs('x ' + LText.Replace(#13, ' ').Replace(#10, ' '));
    Result := Result + ExpandResponseFiles(Copy(LTokens, 1, MaxInt), ADepth + 1, AErrors);
  end;
end;

class function TCommandLine.ParseSpec(const AArgs: TArray<string>; ASpec: TCommandLineSpec;
  out AErrors: TArray<string>): Boolean;
begin
  AErrors := FInstance.ParseSpecInternal(AArgs, ASpec);
  Result := Length(AErrors) = 0;
end;

function TCommandLine.ParseSpecInternal(const AArgs: TArray<string>; ASpec: TCommandLineSpec): TArray<string>;
var
  LErrors: TArray<string>;

  procedure Put(const AOption: TCmdOption; const AValue: string);
  begin
    FFlags.AddOrSetValue(AOption.Name, True);
    if AOption.Kind = cokFlag then
    begin
      Exit;
    end;

    FValues.AddOrSetValue(AOption.Name, AValue);
    if AOption.Kind = cokList then
    begin
      var LList: TArray<string>;
      if not FLists.TryGetValue(AOption.Name, LList) then
      begin
        LList := nil;
      end;

      FLists.AddOrSetValue(AOption.Name, LList + [AValue]);
    end;
  end;

begin
  FFlags.Clear;
  FValues.Clear;
  FLists.Clear;
  FPositional := nil;
  LErrors := nil;

  var LArgs := AArgs;
  if ASpec.AllowResponseFiles then
  begin
    LArgs := ExpandResponseFiles(AArgs, 0, LErrors);
  end;

  var LHelp := Default(TCmdOption);
  LHelp.Name := 'help';
  LHelp.Short := 'h';
  LHelp.Kind := cokFlag;

  var LPositionalOnly := False;
  var I := 0;
  while I < Length(LArgs) do
  begin
    var A := LArgs[I];
    Inc(I);

    if LPositionalOnly or (A = '-') or not A.StartsWith('-') then
    begin
      FPositional := FPositional + [A];
      Continue;
    end;

    if A = '--' then
    begin
      LPositionalOnly := True;
      Continue;
    end;

    var O: TCmdOption;
    if A.StartsWith('--') then
    begin
      var LName := A.Substring(2);
      var LValue := '';
      var LHasValue := False;
      var LEq := LName.IndexOf('=');
      if LEq >= 0 then
      begin
        LValue := LName.Substring(LEq + 1);
        LName := LName.Substring(0, LEq);
        LHasValue := True;
      end;

      if SameText(LName, 'help') then
      begin
        Put(LHelp, '');
        Continue;
      end;

      if not ASpec.TryFind(LName, O) then
      begin
        LErrors := LErrors + [Format(SRes(@SCmdUnknownOption), ['--' + LName])];
        Continue;
      end;

      if O.Kind = cokFlag then
      begin
        if LHasValue then
        begin
          LErrors := LErrors + [Format(SRes(@SCmdFlagWithValue), ['--' + O.Name])];
          Continue;
        end;

        Put(O, '');
        Continue;
      end;

      if not LHasValue then
      begin
        { 다음 토큰이 값 — 단 옵션처럼 생겼으면 값이 빠진 것이다(값이 - 로 시작하면 --name=-x 로). }
        if (I < Length(LArgs)) and not (LArgs[I].StartsWith('-') and (LArgs[I] <> '-')) then
        begin
          LValue := LArgs[I];
          Inc(I);
        end
        else
        begin
          LErrors := LErrors + [Format(SRes(@SCmdMissingValue), ['--' + O.Name])];
          Continue;
        end;
      end;

      Put(O, LValue);
      Continue;
    end;

    { 단축: -h, -? , -abc(플래그 묶음), -o value, -ovalue }
    var J := 2;
    while J <= A.Length do
    begin
      var C := A[J];
      if (C = '?') or (C = 'h') and not ASpec.TryFindShort('h', O) then
      begin
        Put(LHelp, '');
        Inc(J);
        Continue;
      end;

      if not ASpec.TryFindShort(C, O) then
      begin
        LErrors := LErrors + [Format(SRes(@SCmdUnknownOption), ['-' + C])];
        Break;
      end;

      if O.Kind = cokFlag then
      begin
        Put(O, '');
        Inc(J);
        Continue;
      end;

      { 값 옵션 — 같은 토큰의 나머지가 값, 없으면 다음 토큰. }
      var LRest := A.Substring(J);
      if LRest <> '' then
      begin
        Put(O, LRest);
      end
      else
      if (I < Length(LArgs)) and not (LArgs[I].StartsWith('-') and (LArgs[I] <> '-')) then
      begin
        Put(O, LArgs[I]);
        Inc(I);
      end
      else
      begin
        LErrors := LErrors + [Format(SRes(@SCmdMissingValue), ['-' + C])];
      end;

      Break;
    end;
  end;

  { 도움말을 달라면 나머지 검사는 하지 않는다 — 필수 옵션이 빠졌다고 도움말을 막지 않는다. }
  if not FFlags.ContainsKey('help') then
  begin
    for var O in ASpec.Options do
    begin
      if O.Required and not FFlags.ContainsKey(O.Name) then
      begin
        LErrors := LErrors + [Format(SRes(@SCmdRequiredOption), ['--' + O.Name])];
      end;
    end;

    for var K := 0 to ASpec.Positionals.Count - 1 do
    begin
      if ASpec.Positionals[K].Required and (K >= Length(FPositional)) then
      begin
        LErrors := LErrors + [Format(SRes(@SCmdRequiredPositional), ['<' + ASpec.Positionals[K].Name + '>'])];
      end;
    end;

    if not ASpec.AllowExtraPositionals and (Length(FPositional) > ASpec.Positionals.Count) then
    begin
      LErrors := LErrors + [Format(SRes(@SCmdTooManyPositionals),
        [string.Join(' ', Copy(FPositional, ASpec.Positionals.Count, MaxInt))])];
    end;
  end;

  Result := LErrors;
end;

class function TCommandLine.FindValue(const AArgs: TArray<string>; const ANames: array of string;
  out AValue: string): Boolean;
begin
  AValue := '';
  for var LName in ANames do
  begin
    for var I := 0 to High(AArgs) do
    begin
      var A := AArgs[I];
      if A = '--' then
      begin
        Break;
      end;

      if not A.StartsWith('-') then
      begin
        Continue;
      end;

      A := A.TrimLeft(['-']);
      if A.StartsWith(LName + '=', True) then
      begin
        AValue := A.Substring(Length(LName) + 1);
        Exit(True);
      end;

      if SameText(A, LName) and (I < High(AArgs)) and not AArgs[I + 1].StartsWith('-') then
      begin
        AValue := AArgs[I + 1];
        Exit(True);
      end;
    end;
  end;

  Result := False;
end;

function TCommandLine.GetValues(const AName: string): TArray<string>;
begin
  if not FLists.TryGetValue(AName.ToLower, Result) then
  begin
    Result := nil;
  end;
end;

class procedure TCommandLine.Parse;
begin
  Parse(ProcessArgs);
end;

class procedure TCommandLine.Parse(const AArgs: TArray<string>);
begin
  FInstance.ParseInternal(AArgs, nil);
end;

class procedure TCommandLine.Parse(const AArgs, AValueOptions: TArray<string>);
begin
  FInstance.ParseInternal(AArgs, AValueOptions);
end;

procedure TCommandLine.ParseInternal(const AArgs, AValueOptions: TArray<string>);
var
  LPosList: TList<string>;
  LI: Integer;
  LArg, LName, LVal: string;
  LEq: Integer;
  FPositionalOnly: Boolean;
begin
  FFlags.Clear;
  FValues.Clear;
  FLists.Clear;
  FPositional := nil;

  var LValueNames := TDictionary<string, Boolean>.Create;
  LPosList := TList<string>.Create;
  try
    for var LOption in AValueOptions do
    begin
      LValueNames.AddOrSetValue(LOption.ToLower, True);
    end;

    FPositionalOnly := False;
    LI := 0;

    while LI < Length(AArgs) do
    begin
      LArg := AArgs[LI];

      if FPositionalOnly then
      begin
        LPosList.Add(LArg);
        Inc(LI);
        Continue;
      end;

      if LArg = '--' then
      begin
        FPositionalOnly := True;
        Inc(LI);
        Continue;
      end;

      if LArg.StartsWith('--') then
      begin
        LName := Copy(LArg, 3, MaxInt);

        { --name=value 형식 }
        LEq := Pos('=', LName);
        if LEq > 0 then
        begin
          { 주의: <b>이름만 소문자로 만든다 — 값은 온 그대로 둔다.</b>
            토큰 전체를 자르기 <b>전에</b> ToLower 하면 값까지 뭉개진다 —
            `--display=DupName` 이 `dupname` 으로 등록되고, 경로·토큰·URL 쿼리처럼
            대소문자가 뜻을 갖는 값이 조용히 망가진다(`--args` 는 그 값이 그대로
            바이너리 경로에 실려 <b>동작까지</b> 바뀐다).
            비교는 GetValue/HasFlag 가 이름을 ToLower 해서 하므로 여기서 이름만
            내려도 충분하다. }
          LVal := Copy(LName, LEq + 1, MaxInt);
          LName := Copy(LName, 1, LEq - 1).ToLower;
          FValues.AddOrSetValue(LName, LVal);
          FFlags.AddOrSetValue(LName, True);
        end
        else
        begin
          { 주의: 이름은 여기서도 소문자로 내린다 — HasFlag 가 ToLower 로 찾으므로
            여기서 빠뜨리면 `--Service` 가 영영 안 잡힌다. }
          LName := LName.ToLower;
          FFlags.AddOrSetValue(LName, True);

          { 주의: <b>값 옵션으로 선언한 이름만</b> 다음 토큰을 값으로 먹는다. 선언이 없으면
            종전대로 순수 플래그 — 다음 토큰은 위치 인자로 남는다. }
          if LValueNames.ContainsKey(LName) and (LI + 1 < Length(AArgs)) and
             not AArgs[LI + 1].StartsWith('--') then
          begin
            FValues.AddOrSetValue(LName, AArgs[LI + 1]);
            Inc(LI);
          end;
        end;
      end
      else
      begin
        { positional }
        LPosList.Add(LArg);
      end;

      Inc(LI);
    end;

    FPositional := LPosList.ToArray;
  finally
    LPosList.Free;
    LValueNames.Free;
  end;
end;

function TCommandLine.HasFlag(const AName: string): Boolean;
begin
  Result := FFlags.ContainsKey(AName.ToLower);
end;

function TCommandLine.GetValue(const AName: string; const ADefault: string): string;
begin
  if not FValues.TryGetValue(AName.ToLower, Result) then
    Result := ADefault;
end;

function TCommandLine.GetValueInt(const AName: string; ADefault: Integer): Integer;
begin
  Result := StrToIntDef(GetValue(AName), ADefault);
end;

function TCommandLine.GetValueBool(const AName: string; ADefault: Boolean): Boolean;
begin
  var LVal := GetValue(AName).ToLower;
  if LVal = '' then
    Result := HasFlag(AName) or ADefault
  else
  if (LVal = 'true') or (LVal = '1') or (LVal = 'yes') or (LVal = 'on') then
    Result := True
  else
  if (LVal = 'false') or (LVal = '0') or (LVal = 'no') or (LVal = 'off') then
    Result := False
  else
    Result := ADefault;
end;

function TCommandLine.PositionalCount: Integer;
begin
  Result := Length(FPositional);
end;

function TCommandLine.Positional(AIndex: Integer): string;
begin
  if (AIndex < 0) or (AIndex >= Length(FPositional)) then
    Result := ''
  else
    Result := FPositional[AIndex];
end;

function TCommandLine.DumpText: string;
begin
  var LSB := TStringBuilder.Create;
  try
    LSB.AppendLine('--- Flags ---');
    for var LFlag in FFlags do
      LSB.AppendLine('  --' + LFlag.Key);

    LSB.AppendLine('--- Values ---');
    for var LPair in FValues do
      LSB.AppendLine('  --' + LPair.Key + ' = ' + LPair.Value);

    LSB.AppendLine('--- Positional ---');
    for var I := 0 to High(FPositional) do
      LSB.AppendLine('  [' + I.ToString + '] ' + FPositional[I]);

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

{$ENDREGION}

constructor OptionAttribute.Create(const AShort, ALong, AHelp, AValueName: string);
begin
  inherited Create;
  FShort := AShort;
  FLong := ALong;
  FHelp := AHelp;
  FValueName := AValueName;
end;

constructor ArgumentsAttribute.Create(const AValueName, AHelp: string);
begin
  inherited Create;
  FValueName := AValueName;
  FHelp := AHelp;
end;

constructor DescriptionAttribute.Create(const AText: string);
begin
  inherited Create;
  FText := AText;
end;

function PlatformOptionArity(const AName: string): Integer;
begin
  Result := match AName of
    '--set', '--selftest', '--lumi-elevated', '--url', '--shot', '--uia': 1;
    '--formcheck': 1;
  else
    -1;
end;

{ ---- the declared options ---- }

type
  TOptionKind = (okFlag, okValue, okList, okArguments);

  TOptionInfo = record
    Owner: TObject;
    Prop: PPropInfo;
    Short, Long, Help, ValueName: string;
    Kind: TOptionKind;
    Required, Given: Boolean;
  end;
  TOptionInfos = array of TOptionInfo;

{ PageSize -> page-size }
function KebabCase(const AName: string): string;
begin
  Result := '';
  for var Index := 1 to Length(AName) do
  begin
    var Ch := AName[Index];
    if CharInSet(Ch, ['A'..'Z']) and (Index > 1) and not CharInSet(AName[Index - 1], ['A'..'Z']) then
      Result += '-';
    Result += LowerCase(Ch);
  end;
end;

function ValueKindName(AProp: PPropInfo): string;
begin
  case AProp^.PropType^.Kind of
    tkInteger, tkInt64, tkQWord: Result := 'N';
    tkFloat: Result := 'NUMBER';
    tkEnumeration: Result := '';
  else
    Result := 'TEXT';
  end;
end;

function EnumChoices(AType: PTypeInfo): string;
begin
  Result := string.Join('|', EnumNames(AType));
end;

function CollectOptions(AOptions: TObject): TOptionInfos;
var
  PropList: PPropList;
begin
  Result := nil;
  var PropCount := GetPropList(AOptions, PropList);
  defer FreeMem(PropList);
  for var Index := 0 to PropCount - 1 do
  begin
    var Prop := PropList^[Index];
    var Info := Default(TOptionInfo);
    Info.Owner := AOptions;
    Info.Prop := Prop;
    Info.Long := KebabCase(string(Prop^.Name));
    var IsList := (Prop^.PropType^.Kind = tkClass) and (GetObjectProp(AOptions, Prop) is TStrings);
    if (Prop^.PropType^.Kind = tkClass) and not IsList then
      Continue;
    var Arguments := FindAttribute(Prop^.AttributeTable, ArgumentsAttribute);
    if Assigned(Arguments) then
    begin
      defer Arguments.Free;
      if not IsList then
        Continue;
      Info.Kind := okArguments;
      Info.ValueName := ArgumentsAttribute(Arguments).ValueName;
      Info.Help := ArgumentsAttribute(Arguments).Help;
    end
    else
    begin
      if not IsList and (Prop^.SetProc = nil) then
        Continue;
      Info.Kind := if IsList then okList else if Prop^.PropType^.Kind = tkBool then okFlag else okValue;
      var Option := FindAttribute(Prop^.AttributeTable, OptionAttribute);
      if Assigned(Option) then
      begin
        defer Option.Free;
        with OptionAttribute(Option) do
        begin
          Info.Short := Short;
          if Long <> '' then Info.Long := Long;
          Info.Help := Help;
          Info.ValueName := ValueName;
        end;
      end;
      if Info.ValueName = '' then
        Info.ValueName := if IsList then 'TEXT' else ValueKindName(Prop);
    end;
    var Required := FindAttribute(Prop^.AttributeTable, RequiredAttribute);
    Info.Required := Assigned(Required);
    Required.Free;
    Result += [Info];
  end;
end;

{ ---- values ---- }

function SetOptionValue(var AInfo: TOptionInfo; const AText: string; out AError: string): Boolean;
var
  Real: Double;  { TryStrToFloat is overloaded: an out var cannot pick one }
begin
  AError := '';
  var Owner := AInfo.Owner;
  var Prop := AInfo.Prop;
  case AInfo.Kind of
    okList, okArguments:
      TStrings(GetObjectProp(Owner, Prop)).Add(AText);
    okFlag:
      match LowerCase(AText) of
        'true', 'yes', 'on', '1': SetOrdProp(Owner, Prop, 1);
        'false', 'no', 'off', '0': SetOrdProp(Owner, Prop, 0);
        _: AError := 'true or false was expected';
      end;
  else
    case Prop^.PropType^.Kind of
      tkInteger, tkInt64, tkQWord:
        if TryStrToInt64(AText, var Number) then
          SetInt64Prop(Owner, Prop, Number)
        else
          AError := 'an integer was expected';
      tkFloat:
        { a point is the decimal point on every PC, and there are no separators: "1,234" is refused, not read as 1.234 }
        if TryStrToFloat(AText, Real, Invariant) then
          SetFloatProp(Owner, Prop, Real)
        else
          AError := if AText.Contains(',') then 'a number without commas was expected (the decimal point is a point)' else
            'a number was expected';
      tkEnumeration:
        begin
          var Ordinal := GetEnumValue(Prop^.PropType, AText);
          if Ordinal >= 0 then
            SetOrdProp(Owner, Prop, Ordinal)
          else
            AError := 'one of ' + EnumChoices(Prop^.PropType) + ' was expected';
        end;
      tkUString, tkAString, tkSString, tkLString, tkWString:
        SetTextProp(Owner, Prop, AText);
    else
      AError := 'this kind of property cannot be an option';
    end;
  end;
  AInfo.Given := AError = '';
  Result := AInfo.Given;
end;

function ParseOptions(AOptions: TObject; const AArgs: TArray<string>; AErrors: TStrings): TParseOutcome;
var
  Options: TOptionInfos;

  procedure Error(const AText: string);
  begin
    AErrors.Add(AText);
  end;

  function FindLong(const AName: string): Integer;
  begin
    for var Index := 0 to High(Options) do
      if (Options[Index].Kind <> okArguments) and SameText(Options[Index].Long, AName) then
        Exit(Index);
    Result := -1;
  end;

  function FindShort(const AName: string): Integer;
  begin
    for var Index := 0 to High(Options) do
      if (Options[Index].Short <> '') and (Options[Index].Short = AName) then
        Exit(Index);
    Result := -1;
  end;

  function ArgumentsIndex: Integer;
  begin
    for var Index := 0 to High(Options) do
      if Options[Index].Kind = okArguments then
        Exit(Index);
    Result := -1;
  end;

  procedure Assign(AIndex: Integer; const AShown, AText: string);
  begin
    if not SetOptionValue(Options[AIndex], AText, var Problem) then
      Error($'{AShown}: "{AText}": {Problem}');
  end;

begin
  Options := CollectOptions(AOptions);
  var Help := False;
  var OnlyArguments := False;
  var Index := 0;
  while Index <= High(AArgs) do
  begin
    var Arg := AArgs[Index];
    Index += 1;
    if OnlyArguments or (Arg = '-') or not Arg.StartsWith('-') then
    begin
      var Target := ArgumentsIndex;
      if Target >= 0 then
        Assign(Target, Options[Target].ValueName, Arg)
      else
        Error($'unexpected argument "{Arg}"');
      Continue;
    end;
    if Arg = '--' then
    begin
      OnlyArguments := True;
      Continue;
    end;
    if (Arg = '--help') or (Arg = '-h') or (Arg = '-?') then
    begin
      Help := True;
      Continue;
    end;
    if Arg.StartsWith('--') then
    begin
      { --name, --name=value, --no-name }
      var Name := Arg;
      var Value := '';
      var Equals := Pos('=', Arg);
      var HasValue := Equals > 0;
      if HasValue then
      begin
        Name := Copy(Arg, 1, Equals - 1);
        Value := Copy(Arg, Equals + 1, MaxInt);
      end;
      var Arity := PlatformOptionArity(Name);
      if Arity >= 0 then
      begin
        if not HasValue then
          Index += Arity;
        Continue;
      end;
      var Found := FindLong(Copy(Name, 3, MaxInt));
      if (Found < 0) and Name.StartsWith('--no-') then
      begin
        Found := FindLong(Copy(Name, 6, MaxInt));
        if (Found >= 0) and (Options[Found].Kind = okFlag) and not HasValue then
        begin
          Assign(Found, Name, 'false');
          Continue;
        end;
        Found := -1;
      end;
      if Found < 0 then
      begin
        Error($'unknown option {Name}');
        Continue;
      end;
      if Options[Found].Kind = okFlag then
        Assign(Found, Name, if HasValue then Value else 'true')
      else if HasValue then
        Assign(Found, Name, Value)
      else if Index <= High(AArgs) then
      begin
        Assign(Found, Name, AArgs[Index]);
        Index += 1;
      end
      else
        Error($'{Name} needs a value ({Options[Found].ValueName})');
      Continue;
    end;
    { -abc (flags), -ovalue, -o value }
    var Position := 2;
    while Position <= Length(Arg) do
    begin
      var Short := Arg[Position];
      var Found := FindShort(Short);
      Position += 1;
      if Found < 0 then
      begin
        Error($'unknown option -{Short}');
        Break;
      end;
      if Options[Found].Kind = okFlag then
      begin
        Assign(Found, '-' + Short, 'true');
        Continue;
      end;
      if Position <= Length(Arg) then
        Assign(Found, '-' + Short, Copy(Arg, Position, MaxInt))
      else if Index <= High(AArgs) then
      begin
        Assign(Found, '-' + Short, AArgs[Index]);
        Index += 1;
      end
      else
        Error($'-{Short} needs a value ({Options[Found].ValueName})');
      Break;
    end;
  end;
  if Help then
    Exit(poHelp);
  for var Option in Options do
    if Option.Required and not Option.Given then
      Error(if Option.Kind = okArguments then $'{Option.ValueName} is required' else $'--{Option.Long} is required');
  Result := if AErrors.Count > 0 then poErrors else poOk;
end;

function OptionsHelp(AOptions: TObject; const AProgram: string): string;
begin
  var Options := CollectOptions(AOptions);
  var Lines := autofree TStringList.Create;
  var Usage := $'Usage: {AProgram} [options]';
  for var Option in Options do
    if Option.Kind = okArguments then
      Usage += if Option.Required then $' {Option.ValueName}...' else $' [{Option.ValueName}...]';
  Lines.Add(Usage);
  var Description := FindAttribute(GetAttributeTable(AOptions.ClassInfo), DescriptionAttribute);
  if Assigned(Description) then
  begin
    defer Description.Free;
    Lines.Add('');
    Lines.Add(DescriptionAttribute(Description).Text);
  end;
  for var Option in Options do
    if Option.Kind = okArguments then
    begin
      Lines.Add('');
      Lines.Add('Arguments:');
      Lines.Add($'  {Option.ValueName.PadRight(26)}{Option.Help}');
    end;
  Lines.Add('');
  Lines.Add('Options:');
  for var Option in Options do
  begin
    if Option.Kind = okArguments then
      Continue;
    var Names := if Option.Short <> '' then $'-{Option.Short}, --{Option.Long}' else $'    --{Option.Long}';
    if Option.Kind <> okFlag then
    begin
      var ValueName := Option.ValueName;
      if (ValueName = '') and (Option.Prop^.PropType^.Kind = tkEnumeration) then
        ValueName := EnumChoices(Option.Prop^.PropType);
      Names += '=' + ValueName;
    end;
    var Notes := Option.Help;
    if Option.Required then
      Notes += ' (required)'
    else if Option.Kind = okValue then
    begin
      var Current := GetPropValue(Option.Owner, Option.Prop, True);
      var Shown := VarToStr(Current);
      if Shown <> '' then
        Notes += $' (default: {Shown})';
    end
    else if Option.Kind = okList then
      Notes += ' (may be repeated)';
    Lines.Add($'  {Names.PadRight(26)} {Notes.Trim}');
  end;
  var HelpNames := '-h, --help';
  Lines.Add($'  {HelpNames.PadRight(26)} Show this help');
  Result := Lines.Text;
end;

initialization
  Invariant := DefaultFormatSettings;
  Invariant.DecimalSeparator := '.';

end.
