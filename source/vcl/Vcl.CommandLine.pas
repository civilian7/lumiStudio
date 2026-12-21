unit Vcl.CommandLine;

{ The command line, one standard way for every application.

  Splitting: Windows' own rule (CommandLineToArgvW), the one the C runtime
  and .NET use - not ParamStr's. Syntax: GNU getopt_long, as on Linux and in
  most tools:

    --name=value  --name value   long option with a value
    -n value  -nvalue            short option with a value
    --flag  --no-flag  -f        Boolean; short flags combine: -abc
    --flag=true|false
    --                           everything after it is an argument

  The options are an object: its published properties, read by RTTI, with
  attributes for the rest (every published property is an option; its long
  name is the property's name in kebab case, PageSize -> --page-size):

    [Description('Imports customer files.')]
    TImportOptions = class(TPersistent)
    published
      [Option('o', 'output', 'Write the report to FILE', 'FILE')]
      property Output: string;
      [Option('v', '', 'Say what is done')]
      property Verbose: Boolean;
      property PageSize: Integer = 50;           --page-size=N
      [Required, Option('', 'mode', 'How to import')]
      property Mode: TImportMode;                 --mode=append|replace
      [Arguments('FILE', 'Files to import')]
      property Files: TStrings;                   the arguments
    end;

    if not Application.ParseCommandLine(Options) then Exit;

  A string list property that is not [Arguments] collects a repeated option
  (--include a --include b). --help and -h print the help made from the same
  declarations. Errors name the option and what was expected. The platform's
  own options (--set, --selftest, --formcheck, --lumi-elevated) are left to
  the platform. }

interface

uses
  SysUtils, Classes, TypInfo;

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

{ The arguments after the program's name, split by Windows' rule. }
function CommandLineArgs: TStringArray;
{ Split a command line as Windows does (CommandLineToArgvW). }
function SplitCommandLine(const ALine: string): TStringArray;

{ Fill AOptions from AArgs. poHelp: --help was asked for; poErrors: AErrors
  says what is wrong. }
function ParseOptions(AOptions: TObject; const AArgs: TStringArray; AErrors: TStrings): TParseOutcome;
{ The help text for AOptions: usage line, description, options. }
function OptionsHelp(AOptions: TObject; const AProgram: string): string;
{ The platform's own options and how many values each takes; -1 if it is not one. }
function PlatformOptionArity(const AName: string): Integer;

implementation

uses
  Variants, System.TypInfoExt, Win32.Foundation, Win32.UI.Shell, Win32.System.Environment;

var
  { numbers on the command line are written with a dot, whatever the locale }
  Invariant: TFormatSettings;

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

{ ---- splitting ---- }

function SplitCommandLine(const ALine: string): TStringArray;
begin
  Result := nil;
  if Trim(ALine) = '' then
    Exit;
  { CommandLineToArgvW treats the first item as a program path: give it one }
  var Line := UnicodeString('x ' + ALine);
  var Argv := CommandLineToArgvW(PWideChar(Line), var Count);
  if Argv = nil then
    RaiseLastOSError;
  defer LocalFree(HLOCAL(Argv));
  for var Index := 1 to Count - 1 do
    Result += [string(UnicodeString(PPWideChar(Argv)[Index]))];
end;

function CommandLineArgs: TStringArray;
begin
  Result := nil;
  var Argv := CommandLineToArgvW(GetCommandLineW, var Count);
  if Argv = nil then
    Exit;
  defer LocalFree(HLOCAL(Argv));
  for var Index := 1 to Count - 1 do
    Result += [string(UnicodeString(PPWideChar(Argv)[Index]))];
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
        if TryStrToFloat(AText.Replace(',', '.'), Real, Invariant) then
          SetFloatProp(Owner, Prop, Real)
        else
          AError := 'a number was expected';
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

function ParseOptions(AOptions: TObject; const AArgs: TStringArray; AErrors: TStrings): TParseOutcome;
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
