/// <summary>
///   커맨드라인 파싱 — GNU long option 스타일.
///   지원 형식:
///     --name=value     : 옵션(값)  예: --run-script=tests/a.js
///     --name           : 플래그    예: --safe
///     --name value     : 옵션(값) — <b>값 옵션으로 선언한 이름만</b>(아래 참조)
///     positional       : 위치 인자 예: MyApp file.db
///   기본 <c>Parse</c> 는 공백 구분(--name value)을 받지 않는다 — name 이 플래그가 되고
///   다음 토큰은 positional 로 처리된다. 공백 구분이 필요하면 값 옵션 이름을 넘기는
///   <c>Parse(AArgs, AValueOptions)</c> 를 쓴다.
///   `--` 를 만나면 그 뒤는 모두 positional.
///
///   <b>규약(표준)</b> — 앱이 받는 인자와 앱끼리 넘기는 인자는 모두 이것을 따른다:
///   <list type="bullet">
///     <item>나누기는 Windows 표준(<c>CommandLineToArgvW</c>) — 큰따옴표·역슬래시 규칙이 C 런타임·.NET·PowerShell 과 같다.
///       주의: 델파이 <c>ParamStr</c> 는 이 규칙을 따르지 않는다(<c>"</c>·<c>a\"b</c> 를 다르게 나눈다) — 쓰지 않는다.</item>
///     <item>옵션은 GNU 꼴 — <c>--name=value</c>·<c>--name value</c>(값 옵션)·<c>--flag</c>·단축 <c>-n value</c>·<c>-abc</c>(플래그 묶음).
///       <c>/x</c> 꼴은 받지 않는다(경로와 헷갈린다).</item>
///     <item>응답 파일 <c>@args.txt</c> — 줄·공백으로 나눈 인자를 그 자리에 편다(명령줄 길이 한도·비밀값을 명령줄에 남기지 않기).</item>
///     <item>넘길 때는 <see cref="BuildCommandLine"/> — 받는 쪽이 같은 규칙으로 되돌린다.</item>
///     <item>받을 것을 <see cref="TCommandLineSpec"/> 로 선언하고 <c>ParseSpec</c> 로 엄격하게 받는다 — 모르는 옵션·빠진 값·
///       빠진 필수 인자는 오류다. <c>--help</c>·<c>-h</c>·<c>-?</c> 는 늘 받고, 도움말은 선언에서 만든다(<c>HelpText</c>).</item>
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
  /// <summary>옵션 종류.</summary>
  TCmdOptionKind = (
    /// 값 없이 있고 없고만.
    cokFlag,
    /// 값 하나.
    cokValue,
    /// 값 여럿 — 같은 옵션을 되풀이한다(<c>--include=a --include=b</c>).
    cokList
  );

  /// <summary>선언한 옵션 하나.</summary>
  TCmdOption = record
    Name: string;
    Short: Char;
    Kind: TCmdOptionKind;
    ValueName: string;
    Description: string;
    Required: Boolean;
  end;

  /// <summary>선언한 위치 인자 하나.</summary>
  TCmdPositional = record
    Name: string;
    Description: string;
    Required: Boolean;
  end;

  /// <summary>앱이 받는 인자의 선언 — 엄격한 파싱(<c>TCommandLine.ParseSpec</c>)과 도움말이 이것을 쓴다.</summary>
  /// <remarks>잇따라 부른다: <c>TCommandLineSpec.Create.Value('out', 'path', '결과 파일').Flag('verbose', '자세히', 'v')</c>.</remarks>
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
    /// <summary>플래그(<c>--name</c>).</summary>
    function Flag(const AName, ADescription: string; AShort: Char = #0): TCommandLineSpec;
    /// <summary>값 하나(<c>--name=v</c>·<c>--name v</c>·<c>-s v</c>).</summary>
    function Value(const AName, AValueName, ADescription: string; AShort: Char = #0;
      ARequired: Boolean = False): TCommandLineSpec;
    /// <summary>값 여럿 — 되풀이해 준다.</summary>
    function List(const AName, AValueName, ADescription: string; AShort: Char = #0): TCommandLineSpec;
    /// <summary>위치 인자(차례대로).</summary>
    function Positional(const AName, ADescription: string; ARequired: Boolean = False): TCommandLineSpec;
    /// <summary>선언한 것보다 많은 위치 인자를 받는다(파일 여러 개 등). 기본은 오류.</summary>
    function ExtraPositionals(AAllow: Boolean = True): TCommandLineSpec;
    /// <summary><c>@파일</c> 을 응답 파일로 편다. 기본은 끔 — 켜지 않으면 <c>@</c> 로 시작하는 인자는 위치 인자다.</summary>
    function ResponseFiles(AAllow: Boolean = True): TCommandLineSpec;
    /// <summary>선언에서 만든 도움말.</summary>
    /// <param name="AProgram">사용법 줄에 쓸 이름. 비우면 실행 파일 이름.</param>
    function HelpText(const AProgram: string = ''): string;
    function TryFind(const AName: string; out AOption: TCmdOption): Boolean;
    function TryFindShort(AShort: Char; out AOption: TCmdOption): Boolean;
    property Options: TList<TCmdOption> read FOptions;
    property Positionals: TList<TCmdPositional> read FPositionals;
    property AllowResponseFiles: Boolean read FResponseFiles;
    property AllowExtraPositionals: Boolean read FExtraPositionals;
  end;

  /// <summary>커맨드라인 인자를 옵션 값, 플래그, 위치 인자로 나누어 조회할 수 있게 한다.</summary>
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
    ///   전체 인자 목록 (디버그 출력용).
    /// </summary>
    function  DumpText: string;
    /// <summary>
    ///   옵션 값. 없으면 ADefault.
    /// </summary>
    /// <param name="AName">옵션 이름(<c>--</c> 없이, 대소문자 무시).</param>
    /// <param name="ADefault">값이 없을 때 돌려줄 문자열.</param>
    /// <returns>
    ///   <c>--name=V</c> 로 받은 V. 값 옵션으로 선언해 파싱했으면(<c>Parse(AArgs, AValueOptions)</c>)
    ///   <c>--name V</c> 의 V 도 여기서 나온다.
    /// </returns>
    /// <remarks>
    ///   주의: <b>기본 <c>Parse</c> 로는 <c>--name V</c> 의 V 가 오지 않는다</b> — name 은 플래그,
    ///   V 는 위치 인자가 된다.
    /// </remarks>
    function  GetValue(const AName: string; const ADefault: string = ''): string;
    /// <summary>옵션 값을 참거짓으로 읽습니다.</summary>
    /// <param name="AName">옵션 이름.</param>
    /// <param name="ADefault">값을 해석할 수 없을 때 돌려줄 값.</param>
    /// <returns>true/1/yes/on 이면 True, false/0/no/off 면 False. 값 없이 플래그만 있으면 True.</returns>
    function  GetValueBool(const AName: string; ADefault: Boolean = False): Boolean;
    /// <summary>옵션 값을 정수로 읽습니다.</summary>
    /// <param name="AName">옵션 이름.</param>
    /// <param name="ADefault">없거나 정수가 아닐 때 돌려줄 값.</param>
    function  GetValueInt(const AName: string; ADefault: Integer = 0): Integer;
    /// <summary>
    ///   플래그 유무. --name 또는 --name=... 이면 True.
    /// </summary>
    function  HasFlag(const AName: string): Boolean;
    /// <summary>
    ///   현재 프로세스의 인자를 파싱하여 싱글톤에 반영.
    ///   `TCommandLine.Parse;` 한 번 호출 후 `Instance` 사용.
    /// </summary>
    class procedure Parse; overload; static;
    /// <summary>
    ///   임의 인자 배열로 파싱 (테스트용).
    /// </summary>
    class procedure Parse(const AArgs: TArray<string>); overload; static;
    /// <summary>
    ///   인자 배열을 파싱하되, 지정한 이름은 <b>공백 구분 값</b>(<c>--name value</c>)도 받습니다.
    /// </summary>
    /// <param name="AArgs">파싱할 인자. 현재 프로세스의 것이면 <see cref="ProcessArgs"/>.</param>
    /// <param name="AValueOptions">
    ///   값을 받는 옵션 이름(<c>--</c> 없이, 대소문자 무시). 이 이름이 <c>=</c> 없이 오고 다음
    ///   토큰이 <c>--</c> 로 시작하지 않으면 그 토큰을 값으로 먹는다.
    /// </param>
    /// <remarks>
    ///   주의: <b>옵트인이다.</b> 선언하지 않은 이름은 종전과 똑같이 플래그 + 위치 인자로 갈린다 —
    ///   무엇이 값을 받는지 모르는 채로 다음 토큰을 먹으면 <c>--safe file.db</c> 의
    ///   <c>file.db</c> 가 사라진다.
    ///   주의: 값 자체가 <c>--</c> 로 시작하면 공백 구분으로는 넘길 수 없다 — <c>--name=--x</c> 로 쓴다.
    ///   주의: <c>--name=value</c> 형식은 선언과 무관하게 그대로 된다. 값이 없으면(<c>--name</c> 이 끝이면)
    ///   플래그로만 남는다.
    /// </remarks>
    class procedure Parse(const AArgs, AValueOptions: TArray<string>); overload; static;
    /// <summary>현재 프로세스의 인자(실행 파일 이름 제외)를 Windows 표준 규칙으로 나눠 돌려줍니다.</summary>
    /// <remarks>주의: <c>ParamStr</c> 를 쓰지 않는다 — 큰따옴표 안의 <c>\"</c>·끝의 역슬래시를 표준과 다르게 나눈다.</remarks>
    class function ProcessArgs: TArray<string>; static;
    /// <summary>명령줄 문자열을 Windows 표준 규칙(<c>CommandLineToArgvW</c>)으로 나눈다. 첫 토큰도 인자로 본다.</summary>
    class function SplitArgs(const ACommandLine: string): TArray<string>; static;
    /// <summary>
    ///   선언대로 엄격하게 파싱해 <see cref="Instance"/> 에 반영한다. 모르는 옵션·빠진 값·플래그에 준 값·빠진 필수 옵션과
    ///   위치 인자·넘치는 위치 인자는 <paramref name="AErrors"/> 로 낸다(사람이 읽는 한 줄씩).
    /// </summary>
    /// <returns>오류가 없으면 True. <c>--help</c> 가 있어도 True — 부르는 쪽이 <c>HasFlag('help')</c> 를 보고 도움말을 낸다.</returns>
    class function ParseSpec(const AArgs: TArray<string>; ASpec: TCommandLineSpec;
      out AErrors: TArray<string>): Boolean; static;
    /// <summary>값 여럿 옵션(<c>cokList</c>)의 값들. 없으면 빈 배열.</summary>
    function GetValues(const AName: string): TArray<string>;
    /// <summary>
    ///   선언 없이 값 하나를 찾는다 — <c>--name=v</c>·<c>-name=v</c>·<c>--name v</c>(다음 인자가 옵션이 아니면). 이름은 여럿 줄 수 있다.
    /// </summary>
    /// <remarks>
    ///   공유 객체(<see cref="Instance"/>)를 건드리지 않는다 — 라이브러리가 자기 옵션 몇 개만 볼 때 쓴다(앱이 <c>ParseSpec</c> 한
    ///   결과를 덮지 않게). 앱이 받는 인자 전체는 선언하고 <c>ParseSpec</c> 으로 받는다.
    /// </remarks>
    class function FindValue(const AArgs: TArray<string>; const ANames: array of string; out AValue: string): Boolean; static;
    /// <summary>
    ///   AIndex 번째 위치 인자. 범위 밖이면 빈 문자열.
    /// </summary>
    function  Positional(AIndex: Integer): string;
    /// <summary>
    ///   위치 인자 개수 (옵션이 아닌 순수 값).
    /// </summary>
    function  PositionalCount: Integer;

    /// <summary>마지막 <c>Parse</c> 호출의 결과를 담는 공유 객체를 돌려준다.</summary>
    class property Instance: TCommandLine read FInstance;
  end;

/// <summary>인자 하나를 Windows 표준 규칙으로 따옴표 친다 — 받는 쪽(<c>CommandLineToArgvW</c>·C 런타임)이 그대로 되돌린다.</summary>
/// <remarks>빈 문자열은 <c>""</c>. 공백·탭·큰따옴표가 없으면 그대로.</remarks>
function QuoteArg(const AArg: string): string;
/// <summary>인자들을 따옴표 쳐 한 줄로 잇는다 — 다른 프로세스에 넘길 때(관리자 도우미·이미 떠 있는 인스턴스).</summary>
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
