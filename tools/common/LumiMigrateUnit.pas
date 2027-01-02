unit LumiMigrateUnit;

(* lumi migrate, the units: a Delphi unit or program changed where it has to be and nowhere else - by the places of its
  tokens, so that comments, line ends and indentation stay.

    uses                 names in full, units that are not here out, the units of what the code names in
    the form's class     the fields of components that have another class now, or none
    types                those with another name here
    Field.Property       by the rules of the forms (LumiMigrate)
    {$R *.dfm}           {$R *.form}
    a program            without "in 'file'", {$R *.res} and what Application does not have

  What a name is, is asked of the compiler: Names and Members list the questions, lumi compiles them all at once
  (declared), Finish takes the answers. What stays open is told, not guessed. *)

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.RegularExpressions, System.Classes, System.Generics.Collections, System.Generics.Defaults, System.Json, Insight.Lexer, LumiMigrate, LumiAdapters, Migrate.Sources;
{$ENDREGION}

type
  { a member of a class in the code, and whether the class has it }
  TMemberQuestion = class
  public
    Base, Member: string;
    { how many parameters it is called with; -1: no brackets }
    Count: Integer;
    Exists: Boolean;
    { it is there, but takes other parameters }
    IsOther: Boolean;
  end;

  { what is the same for every unit of a run }
  TUnitContext = class
  private
    FQuestions: TObjectDictionary<string, TMemberQuestion>;
  public
    Rules: TJsonObject;
    Resolver: TMigrateRules;
    { by the form's class, in small letters }
    Forms: TDictionary<string, TFormFacts>;
    { the units of the project and of --lib, in small letters }
    ProjectUnits, LibraryUnits: TStringList;
    { what the project's units declare in their interfaces, in small letters }
    ProjectNames: TStringList;
    { 'name|unit' for each of them }
    DeclaredIn: TDictionary<string, Boolean>;
    { the types of Delphi's that a stand-in unit declares, by the names they bring, in small letters }
    TypeOfName: TDictionary<string, string>;
    AdaptersUnit: string;
    { the units of --lib come along }
    IsBrought: Boolean;
    { a unit of the platform that is there but not in the rules }
    IsPlatformUnit: reference to function(const AName: string): Boolean;
    { the file a unit names ($I, $R), from the unit's folder or another of the project; '' it did not come along }
    FindFile: reference to function(const AName, AUnitFile: string): string;
    { a file's text, whatever its code page }
    ReadText: reference to function(const AFileName: string): string;
    { the files the units name, to go along }
    Files: TStringList;
    { the unit to use for a name; '' none }
    UnitOf: TUnitOfType;
    constructor Create;
    destructor Destroy; override;
    function Ask(const ABase, AMember: string; ACount: Integer): TMemberQuestion;
    { a unit of Delphi's by its short name: StdCtrls }
    function IsDelphiUnit(const AName: string): Boolean;
    property Questions: TObjectDictionary<string, TMemberQuestion> read FQuestions;
  end;

  TUnitMigration = class(TSourceText)
  private type
    { X.Member: where, of which of Delphi's classes }
    TUse = record
      { of the first token of X and of the member }
      First, Member: Integer;
      ClassName: string;
      Question: TMemberQuestion;
      { the name before the member, or that of the "with" it is in; -1 none }
      Owner: Integer;
      { Member alone, in a "with"; IsAlone: in one only }
      InWith, IsAlone: Boolean;
    end;
    { what the innermost "with" around a token is about }
    TScope = record
      ClassName: string;
      Owner, Depth: Integer;
    end;
  private
    FContext: TUnitContext;
    FFileName, FTarget: string;
    FFacts: TFormFacts;
    FUses: TList<TUse>;
    { variables with one class of components wherever they are declared }
    FVariables: TDictionary<string, string>;
    FLocal: TStringList;
    FNeedsAdapters: Boolean;
    { the names this put into statements }
    FPutValues: TArray<string>;
    FUsesInterface, FUsesImplementation: TArray<string>;
    FTold: TStringList;
    { names that turned out to be members of what a "with" is about }
    FMembers: TStringList;
    { units that stand before a name }
    FQualified: TStringList;
    { a unit by the name the source has for it: the one here }
    FRenamed: TDictionary<string, string>;
    { by the token: within a "with" }
    FInWith: TArray<Boolean>;
    { the units as its uses clauses had them, in order, in small letters }
    FUsesBefore: TStringList;
    { the names of the project's that the code uses, in small letters; nil: not looked for yet }
    FProjectWords: TStringList;
    procedure Tell(AGrade: TMigrateGrade; AToken: Integer; const ASubject, AText: string);
    function IsProjects(const AName: string): Boolean;
    function UnitName(const AName: string; AToken: Integer; out AKeep: Boolean): string;
    procedure ReadUses;
    procedure ReadDeclared;
    procedure ReadOverride(AToken: Integer);
    procedure ReadFields;
    function IsNamedAgain(AToken: Integer): Boolean;
    procedure ReadDirective(AToken: Integer);
    procedure ReadTypes;
    function ClassBefore(AToken: Integer; out AFirst: Integer): string;
    procedure AddUse(var AUse: TUse);
    procedure ReadWiths;
    procedure ReadMembers;
    function ClassOf(const AName: string): string;
    function CountOf(AMember: Integer): Integer;
    function TakeValueOut(const AName: string): Boolean;
    procedure Bring(const AName: string);
    procedure PutValue(AToken: Integer; const AValue: string);
    function TakePart(const AUse: TUse; ARule: TJsonObject): Boolean;
    procedure ApplyUse(const AUse: TUse);
    procedure LearnMember(const AUse: TUse; const AFound: TCounterpart);
    function TypeOfTokens(AFirst, ALast: Integer; out AEnum: string): TShapeKind;
    procedure AddUnits(AAdditions: TStrings; AIsInterface: Boolean);
    function IsHiddenBy(const AUsed, AUnit: string): Boolean;
    function HiddenBy(const AUnit: string): string;
    function InOrder(const AUses: TArray<string>): TArray<string>;
    function PlaceBefore(const AUnit, AOther: string): Boolean;
  public
    Notes: TList<TMigrateNote>;
    { the names whose units have to be found out; Missing: those the unit does not see (set by who asks) }
    Names: TStringList;
    Missing: TStringList;
    { the class of its form comes from this one of the platform; '' no form }
    FormBase: string;
    { the units it uses after the change that are the platform's }
    PlatformUses: TArray<string>;
    constructor Create(AContext: TUnitContext; const AText, AFileName, ATarget: string);
    destructor Destroy; override;
    function IsDeclaredByProject(const AName: string): Boolean; override;
    function QueryOf(AToken: Integer): string; override;
    procedure Need(const AName: string); override;
    procedure Check(AToken: Integer; const ASubject, AText: string); override;
    procedure ToDo(AToken: Integer; const ASubject, AText: string); override;
    { the text, with the answers }
    function Finish: string;
    { by the names they have here }
    property UsesInterface: TArray<string> read FUsesInterface;
    property UsesImplementation: TArray<string> read FUsesImplementation;
  end;

{ the names that are words of the language here and were not Delphi's: Match is &Match }
function EscapeWords(const AText: string): string;
{ a text without its $MODE directives: the platform has one mode for every source }
function DropModes(const AText: string): string;
{ a text that asks which Delphi compiles it, or includes one that may, has the answer in front: this compiler says it is
  Free Pascal, and a library then takes what it has for that one, or for the oldest Delphi. On the first line: the lines
  keep their numbers }
function AsDelphi(const AText: string): string;
{ a file that units include, which knows Delphi up to one older than the one we say we are, and nothing for those after
  it: within the file, we are the newest it knows. Without that it takes us for the oldest there is }
function IncludeAsDelphi(const AText: string): string;
{ a text without AUnit in the uses of its implementation; the same text when there are conditions in them }
function WithoutUse(const AText, AUnit: string): string;
{ the classes a text makes an object of: TName.Create }
function ClassesMadeIn(const AText: string): TArray<string>;
{ the units after "in" in a program, as they are written: 'forms\Main.pas' }
function UnitFilesIn(const AText: string): TArray<string>;
{ the units a text uses, as they are written, in small letters }
{ AAsWritten: not in small letters }
function UsedUnits(const AText: string): TArray<string>;
{ the same as they are written there, of a text that is read already }
function UnitsUsedIn(const ATokens: TArray<TToken>): TArray<string>;

{ a unit of Delphi's, or of a library there is a rule for, by its name with or without what stands before }
function IsUnitOfDelphi(ARules: TJsonObject; const AName: string): Boolean;

implementation

const
  Keywords: array of string = ['and', 'array', 'as', 'asm', 'begin', 'case', 'class', 'const', 'constructor', 'destructor',
    'dispinterface', 'div', 'do', 'downto', 'else', 'end', 'except', 'exports', 'file', 'finalization', 'finally', 'for',
    'function', 'goto', 'if', 'implementation', 'in', 'inherited', 'initialization', 'inline', 'interface', 'is', 'label',
    'library', 'mod', 'nil', 'not', 'object', 'of', 'or', 'packed', 'procedure', 'program', 'property', 'raise', 'record',
    'repeat', 'resourcestring', 'set', 'shl', 'shr', 'string', 'then', 'threadvar', 'to', 'try', 'type', 'unit', 'until',
    'uses', 'var', 'while', 'with', 'xor', 'private', 'protected', 'public', 'published', 'strict', 'override', 'virtual',
    'dynamic', 'abstract', 'overload', 'reintroduce', 'message', 'read', 'write', 'default', 'stored', 'cdecl', 'stdcall',
    'forward', 'external', 'result', 'self', 'on', 'out', 'operator', 'helper', 'sealed', 'final', 'static', 'platform',
    'deprecated', 'index', 'name', 'true', 'false', 'exit', 'break', 'continue'];
  Scopes: TArray<string> = ['', 'Winapi.', 'System.Win.', 'System.', 'Vcl.', 'Data.', 'Data.Win.', 'Vcl.Samples.', 'Vcl.Imaging.', 'Vcl.Shell.'];
  TextFunctions: array of string = ['inttostr', 'format', 'trim', 'copy', 'formatdatetime', 'datetostr', 'floattostr', 'formatfloat',
    'uppercase', 'lowercase', 'stringreplace', 'timetostr', 'datetimetostr', 'quotedstr', 'chr', 'currtostr', 'extractfilename',
    'extractfilepath', 'concat', 'inttohex'];
  NumberFunctions: array of string = ['strtoint', 'strtointdef', 'length', 'round', 'trunc', 'ord', 'pos', 'high', 'low', 'max', 'min', 'rgb'];

function IsPlain(const AName: string): Boolean;
begin
  for var Letter in AName do
    if Ord(Letter) > 127 then
      Exit(False);
  Result := True;
end;

{ the names that are words of the language here and were not Delphi's: Match is &Match }
function DropModes(const AText: string): string;
begin
  Result := AText;
  var Small := LowerCase(AText);
  var Start := Pos('{$mode', Small);
  while Start > 0 do
  begin
    var Stop := Pos('}', Small, Start);
    if Stop = 0 then
      Break;
    { $MODESWITCH as well }
    if CharInSet(Small[Start + 6], [' ', #9]) or (Copy(Small, Start + 6, 6) = 'switch') then
      for var I := Start to Stop do
        if not CharInSet(Result[I], [#10, #13]) then
          Result[I] := ' ';
    Start := Pos('{$mode', Small, Stop);
  end;
end;

function AsDelphi(const AText: string): string;
begin
  Result := AText;
  for var Item in Tokenize(AText) do
  begin
    if Item.Kind <> tkDirective then
      Continue;
    var Text := LowerCase(Item.Text);
    Text := Text.Replace('(*$', '').Replace('{$', '');
    var IsAsked := Text.StartsWith('include ') or Text.StartsWith('i ');
    if Text.StartsWith('if') or Text.StartsWith('elseif') then
    begin
      for var Name in ['fpc', 'compilerversion', 'rtlversion', 'conditionalexpressions'] do
        IsAsked := IsAsked or (Pos(Name, Text) > 0);
      var At := Pos('ver', Text);
      while (At > 0) and not IsAsked do
      begin
        IsAsked := (At + 3 <= Length(Text)) and CharInSet(Text[At + 3], ['0'..'9']);
        At := Pos('ver', Text, At + 1);
      end;
    end;
    if IsAsked then
      Exit('{$UNDEF FPC}{$DEFINE VER350}{$DEFINE CONDITIONALEXPRESSIONS}{$MACRO ON}{$DEFINE CompilerVersion:=35.0}{$DEFINE RTLVersion:=35.0} ' + AText);
  end;
end;

function IncludeAsDelphi(const AText: string): string;
begin
  Result := AText;
  var Newest := 0;
  for var Item in Tokenize(AText) do
  begin
    if Item.Kind <> tkDirective then
      Continue;
    var Text := LowerCase(Item.Text);
    if not Text.Replace('(*$', '').Replace('{$', '').StartsWith('if') then
      Continue;
    { it has a way to tell a newer one }
    if (Pos('compilerversion', Text) > 0) or (Pos('rtlversion', Text) > 0) then
      Exit;
    for var Found in TRegEx.Matches(Text, '\bver(\d{3})\b') do
    begin
      var Version := StrToInt(Found.Groups[1].Value);
      if Version > Newest then
        Newest := Version;
    end;
  end;
  { before 2009 the texts were not Unicode: what such a file knows is not what we are like }
  if (Newest >= 200) and (Newest < 350) then
    Result := Format('{$IFDEF VER350}{$DEFINE VER%d}{$ENDIF} ', [Newest]) + AText.TrimRight + sLineBreak + Format('{$IFDEF VER350}{$UNDEF VER%d}{$ENDIF}', [Newest]) + sLineBreak;
end;

function WithoutUse(const AText, AUnit: string): string;
begin
  Result := AText;
  var Tokens := Tokenize(AText);
  var At := 0;
  while (At <= High(Tokens)) and not Tokens[At].IsWord('implementation') do
    Inc(At);
  while (At <= High(Tokens)) and not Tokens[At].IsWord('uses') do
    Inc(At);
  if At > High(Tokens) then
    Exit;
  { the entry, with the comma behind it; the last one with that before it, the only one with the clause }
  var Clause := At;
  var First := -1;
  var Last := -1;
  Inc(At);
  while (At <= High(Tokens)) and not Tokens[At].IsWord(';') do
  begin
    if Tokens[At].Kind = tkDirective then
      Exit;
    var Start := At;
    var Name := '';
    while (At <= High(Tokens)) and not Tokens[At].IsWord(',') and not Tokens[At].IsWord(';') do
    begin
      if Tokens[At].Kind = tkDirective then
        Exit;
      Name := Name + Tokens[At].Text;
      Inc(At);
    end;
    if SameText(Name, AUnit) then
    begin
      First := Start;
      Last := At - 1;
    end;
    if (At <= High(Tokens)) and Tokens[At].IsWord(',') then
      Inc(At);
  end;
  if (First < 0) or (At > High(Tokens)) then
    Exit;
  if Tokens[Last + 1].IsWord(',') then
    Inc(Last)
  else if First - 1 > Clause then
    Dec(First)
  else
  begin
    First := Clause;
    Inc(Last);
  end;
  Result := Copy(AText, 1, Tokens[First].Offset) + Copy(AText, Tokens[Last].Offset + Length(Tokens[Last].Text) + 1, MaxInt);
end;

function EscapeWords(const AText: string): string;
const
  Words: array of string = ['autofree', 'bitpacked', 'constref', 'defer', 'lock', 'match', 'operator', 'otherwise', 'trylock'];
begin
  Result := '';
  var Tokens := Tokenize(AText);
  var At := 0;
  for var I := 0 to High(Tokens) do
  begin
    if (Tokens[I].Kind <> tkIdentifier) or not Among(Tokens[I].Text, Words) then
      Continue;
    { behind a dot it is a name anyway; "class operator" is the word }
    if (I > 0) and (Tokens[I - 1].IsWord('.') or Tokens[I - 1].IsWord('&') or Tokens[I - 1].IsWord('class')) then
      Continue;
    if (Tokens[I].Offset > 0) and (AText[Tokens[I].Offset] = '&') then
      Continue;
    Result := Result + Copy(AText, At + 1, Tokens[I].Offset - At) + '&';
    At := Tokens[I].Offset;
  end;
  Result := Result + Copy(AText, At + 1, MaxInt);
end;

function ClassesMadeIn(const AText: string): TArray<string>;
begin
  Result := nil;
  var Tokens := Tokenize(AText);
  for var I := 0 to High(Tokens) - 2 do
    if (Tokens[I].Kind = tkIdentifier) and (Length(Tokens[I].Text) > 2) and CharInSet(Tokens[I].Text[1], ['T', 't']) and IsPlain(Tokens[I].Text) and
      Tokens[I + 1].IsWord('.') and Tokens[I + 2].IsWord('Create') and ((I = 0) or not Tokens[I - 1].IsWord('.')) and not Among(Tokens[I].Text, Result) then
      Result := Result + [Tokens[I].Text];
end;

function UnitFilesIn(const AText: string): TArray<string>;
begin
  Result := nil;
  var Tokens := Tokenize(AText);
  for var I := 1 to High(Tokens) do
    if (Tokens[I].Kind = tkString) and Tokens[I - 1].IsWord('in') and SameText(ExtractFileExt(Tokens[I].Text.Replace('''', '')), '.pas') then
      Result := Result + [Tokens[I].Text.Replace('''', '')];
end;

const
  { units of Delphi's no rule speaks of: old ones, those of the designer, the BDE, a browser }
  OtherUnits: array of string = ['System', 'SysInit', 'WinTypes', 'WinProcs', 'Bde', 'BdeConst', 'DBTables', 'DbiTypes', 'DbiProcs', 'DbiErrs', 'SMIntf',
    'DBCtrls', 'DBGrids', 'DBCGrids', 'DBActns', 'VDBConsts', 'SHDocVw', 'MSHTML', 'ActiveX', 'HTTPApp', 'HTTPProd', 'DBWeb', 'CGIApp', 'ISAPIApp',
    'WebBroker', 'WebReq', 'DesignIntf', 'DesignEditors', 'DesignMenus', 'DesignWindows', 'DesignConst', 'DsgnIntf', 'DsgnWnds', 'VCLEditors', 'VCLSprigs',
    'ToolsAPI', 'ToolIntf', 'ExptIntf', 'EditIntf', 'ColnEdit', 'StrEdit', 'PicEdit', 'FiltEdit', 'DBReg', 'DSDesign', 'TreeIntf', 'LibHelp', 'LibConst',
    'BindConst', 'DsnDbCst', 'DsnConst', 'Proxies', 'PropertyCategories'];
  OtherScopes: array of string = ['Data.Bind.', 'Vcl.Bind.', 'Vcl.DB', 'Web.', 'REST.', 'FireDAC.', 'IBX.', 'FMX.', 'Posix.', 'Macapi.', 'Androidapi.', 'iOSapi.',
    'DesignIntf.', 'Bde.'];

function IsUnitOfDelphi(ARules: TJsonObject; const AName: string): Boolean;
begin
  if Among(AName, OtherUnits) then
    Exit(True);
  for var Scope in OtherScopes do
    if AName.StartsWith(Scope, True) then
      Exit(True);
  { Indy's, however its first letters are written }
  if (Length(AName) > 2) and SameText(Copy(AName, 1, 2), 'Id') and CharInSet(AName[3], ['A'..'Z']) then
    Exit(True);
  var Known := ARules.O['units'];
  var Names := [AName];
  for var Scope in Scopes + ['Datasnap.', 'Datasnap.Win.', 'Xml.', 'Xml.Win.', 'Bde.', 'Soap.'] do
    for var List in ['here', 'delphi'] do
      for var I := 0 to Known.A[List].Count - 1 do
        if SameText(Known.A[List].S[I], Scope + AName) then
          Exit(True);
  for var I := 0 to Known.O['instead'].Count - 1 do
    if SameText(Known.O['instead'].Names[I], AName) or Known.O['instead'].Names[I].EndsWith('.' + AName, True) then
      Exit(True);
  for var I := 0 to Known.O['gone'].Count - 1 do
  begin
    var Pattern := Known.O['gone'].Names[I];
    { "Id*" is Indy's: IdHTTP, not every name with these letters in small ones }
    if SameText(Pattern, AName) or (Pattern.EndsWith('*') and AName.StartsWith(Copy(Pattern, 1, Length(Pattern) - 1), Pattern.Contains('.'))) then
      Exit(True);
  end;
  Result := False;
end;

function UsedUnits(const AText: string): TArray<string>;
begin
  Result := UnitsUsedIn(Tokenize(AText));
  for var I := 0 to High(Result) do
    Result[I] := LowerCase(Result[I]);
end;

function UnitsUsedIn(const ATokens: TArray<TToken>): TArray<string>;
begin
  Result := nil;
  var Tokens := ATokens;
  var I := 0;
  while I < High(Tokens) do
  begin
    if Tokens[I].IsWord('uses') then
    begin
      var Name := '';
      Inc(I);
      while (I <= High(Tokens)) do
      begin
        if Tokens[I].IsWord(',') or Tokens[I].IsWord(';') or Tokens[I].IsWord('in') then
        begin
          if Name <> '' then
            Result := Result + [Name];
          Name := '';
          if Tokens[I].IsWord(';') then
            Break;
        end
        else if (Tokens[I].Kind = tkIdentifier) or Tokens[I].IsWord('.') then
          Name := Name + Tokens[I].Text;
        Inc(I);
      end;
    end;
    Inc(I);
  end;
end;

{ ---- the run ---- }

constructor TUnitContext.Create;
begin
  inherited;
  FQuestions := TObjectDictionary<string, TMemberQuestion>.Create([doOwnsValues]);
  ProjectUnits := TStringList.Create;
  LibraryUnits := TStringList.Create;
  ProjectNames := TStringList.Create;
  DeclaredIn := TDictionary<string, Boolean>.Create;
  TypeOfName := TDictionary<string, string>.Create;
  Files := TStringList.Create;
  for var List in [ProjectUnits, LibraryUnits, ProjectNames, Files] do
  begin
    List.Sorted := True;
    List.Duplicates := dupIgnore;
  end;
end;

destructor TUnitContext.Destroy;
begin
  FQuestions.Free;
  ProjectUnits.Free;
  LibraryUnits.Free;
  ProjectNames.Free;
  DeclaredIn.Free;
  TypeOfName.Free;
  Files.Free;
  inherited;
end;

function TUnitContext.IsDelphiUnit(const AName: string): Boolean;
begin
  for var List in ['here', 'delphi'] do
    for var I := 0 to Rules.O['units'].A[List].Count - 1 do
      if SameText(Rules.O['units'].A[List].S[I], 'Vcl.' + AName) then
        Exit(True);
  Result := False;
end;

function TUnitContext.Ask(const ABase, AMember: string; ACount: Integer): TMemberQuestion;
begin
  var Key := LowerCase(ABase + '.' + AMember) + IntToStr(ACount);
  if not FQuestions.TryGetValue(Key, Result) then
  begin
    Result := TMemberQuestion.Create;
    Result.Base := ABase;
    Result.Member := AMember;
    Result.Count := ACount;
    FQuestions.Add(Key, Result);
  end;
end;

{ ---- a unit ---- }

constructor TUnitMigration.Create(AContext: TUnitContext; const AText, AFileName, ATarget: string);
begin
  inherited Create(AText);
  FContext := AContext;
  FFileName := AFileName;
  FTarget := ATarget;
  FUses := TList<TUse>.Create;
  FVariables := TDictionary<string, string>.Create;
  FLocal := TStringList.Create;
  FLocal.Sorted := True;
  FLocal.Duplicates := dupIgnore;
  FTold := TStringList.Create;
  FTold.Sorted := True;
  FQualified := TStringList.Create;
  FRenamed := TDictionary<string, string>.Create;
  FUsesBefore := TStringList.Create;
  FMembers := TStringList.Create;
  Notes := TList<TMigrateNote>.Create;
  Names := TStringList.Create;
  Names.Sorted := True;
  Names.Duplicates := dupIgnore;
  Missing := TStringList.Create;

  FImplementation := Length(FTokens);
  for var I := High(FTokens) downto 0 do
    if FTokens[I].IsWord('implementation') then
      FImplementation := I;
  for var I := 0 to High(FTokens) do
    if FTokens[I].Kind = tkIdentifier then
    begin
      FIsProgram := FTokens[I].IsWord('program') or FTokens[I].IsWord('library');
      Break;
    end;
  { the unit's form }
  for var I := 0 to High(FTokens) - 2 do
    if (FFacts = nil) and FTokens[I + 1].IsWord('=') and FTokens[I + 2].IsWord('class') then
      FContext.Forms.TryGetValue(FTokens[I].Lower, FFacts);

  ReadUses;
  ReadDeclared;
  ReadFields;
  ReadTypes;
  ConvertSource(smNames, Self);
  ReadMembers;
  ConvertSource(smEnd, Self);
  { the names it says that nothing in it declares; SysInit.HInstance: SysInit is every module's own, not a name to ask
    the compiler about. Windows.SIZE is changed to TSize already (Migrate.Source.SizeType): the old name is not asked about }
  for var I := 0 to High(FTokens) do
    if (FTokens[I].Kind = tkIdentifier) and ((I = 0) or not FTokens[I - 1].IsWord('.')) and not Among(FTokens[I].Text, Keywords) and
      (FLocal.IndexOf(FTokens[I].Lower) < 0) and not IsProjects(FTokens[I].Text) and
      not (FTokens[I].IsWord('SysInit') and (I < High(FTokens)) and FTokens[I + 1].IsWord('.')) and not (FTokens[I].IsWord('SIZE') and IsEdited(I)) then
      if IsPlain(FTokens[I].Text) then
        Names.Add(FTokens[I].Lower);
  { Delphi takes any letter in a name }
  for var I := 0 to High(FTokens) do
    if (FTokens[I].Kind = tkIdentifier) and not IsPlain(FTokens[I].Text) and (FTold.IndexOf('name ' + FTokens[I].Lower) < 0) then
    begin
      FTold.Add('name ' + FTokens[I].Lower);
      Tell(mgTodo, I, FTokens[I].Text, 'a name has the letters A to Z, digits and _ only: rename it');
    end;
end;

destructor TUnitMigration.Destroy;
begin
  FUses.Free;
  FVariables.Free;
  FLocal.Free;
  FTold.Free;
  FQualified.Free;
  FRenamed.Free;
  FUsesBefore.Free;
  FProjectWords.Free;
  FMembers.Free;
  Notes.Free;
  Names.Free;
  Missing.Free;
  inherited;
end;

procedure TUnitMigration.Tell(AGrade: TMigrateGrade; AToken: Integer; const ASubject, AText: string);
begin
  { once for a line }
  var Key := IntToStr(FTokens[AToken].Line) + ASubject + AText;
  if FTold.IndexOf(Key) >= 0 then
    Exit;
  FTold.Add(Key);
  var Item := Default(TMigrateNote);
  Item.Grade := AGrade;
  Item.Source := FFileName;
  Item.Line := FTokens[AToken].Line;
  Item.Target := FTarget;
  Item.TargetLine := FTokens[AToken].Line;
  Item.Subject := ASubject;
  Item.Text := AText;
  Notes.Add(Item);
end;

{ a unit it uses declares the name: a library may have a TEdit of its own, for those who use that unit }
function TUnitMigration.IsProjects(const AName: string): Boolean;
begin
  Result := False;
  var Name := LowerCase(AName);
  if FContext.ProjectNames.IndexOf(Name) < 0 then
    Exit;
  for var Used in FUsesInterface + FUsesImplementation do
    if FContext.DeclaredIn.ContainsKey(Name + '|' + LowerCase(Used)) then
      Exit(True);
end;

{ ---- uses ---- }

{ the name a unit has here; AKeep: false, it is not here }
function TUnitMigration.UnitName(const AName: string; AToken: Integer; out AKeep: Boolean): string;
begin
  Result := AName;
  AKeep := True;
  if (FContext.ProjectUnits.IndexOf(LowerCase(AName)) >= 0) then
    Exit;
  var Known := FContext.Rules.O['units'];
  { a unit that comes with the converter, whatever else has the name: System.JSON is another one here; '' none is needed }
  if Known.Contains('instead') then
    for var I := 0 to Known.O['instead'].Count - 1 do
    begin
      var Delphi := Known.O['instead'].Names[I];
      if SameText(Delphi, AName) or Delphi.EndsWith('.' + AName, True) then
      begin
        AKeep := Known.O['instead'].S[Delphi] <> '';
        Exit(if AKeep then Known.O['instead'].S[Delphi] else AName);
      end;
    end;
  for var Scope in Scopes do
    for var I := 0 to Known.A['here'].Count - 1 do
      if SameText(Known.A['here'].S[I], Scope + AName) then
      begin
        Result := Known.A['here'].S[I];
        { the unit Delphi makes for an ActiveX control: the platform's own importer makes another one }
        if SameText(Result, 'Vcl.OleCtrls') then
          for var Token in FTokens do
            if Token.Lower = 'initcontroldata' then
            begin
              Tell(mgTodo, AToken, AName, Known.O['gone'].S[Result]);
              Break;
            end;
        Exit;
      end;
  if FContext.LibraryUnits.IndexOf(LowerCase(AName)) >= 0 then
  begin
    if not FContext.IsBrought and FContext.Resolver.First('unit ' + AName) then
      Tell(mgTodo, AToken, AName, 'a unit of --lib: convert it too, on its own');
    Exit;
  end;
  AKeep := False;
  { Delphi's name in full: Grids is Vcl.Grids }
  var Full := '';
  for var Scope in Scopes + ['Datasnap.', 'Xml.', 'Bde.', 'Soap.'] do
    for var I := 0 to Known.A['delphi'].Count - 1 do
      if (Full = '') and SameText(Known.A['delphi'].S[I], Scope + AName) then
        Full := Known.A['delphi'].S[I];
  if Full = '' then
    Full := AName;
  { the longest that fits }
  var Gone := Known.O['gone'];
  var Fitting := '';
  for var I := 0 to Gone.Count - 1 do
  begin
    var Pattern := Gone.Names[I];
    if (SameText(Pattern, Full) or (Pattern.EndsWith('*') and Full.StartsWith(Copy(Pattern, 1, Length(Pattern) - 1)))) and
      (Length(Pattern) > Length(Fitting)) then
      Fitting := Pattern;
  end;
  if (Fitting <> '') and ((Pos('.', Full) > 0) or (Length(Full) > 4)) then
  begin
    if Gone.S[Fitting] <> 'drop' then
      Tell(mgTodo, AToken, AName, Gone.S[Fitting]);
    Exit;
  end;
  if FContext.IsPlatformUnit(AName) then
  begin
    AKeep := True;
    Exit;
  end;
  Tell(mgCheck, AToken, AName, 'a unit of a library that did not come along: out of uses');
end;

procedure TUnitMigration.ReadUses;
begin
  var At := 0;
  while At < High(FTokens) do
  begin
    if not FTokens[At].IsWord('uses') then
    begin
      Inc(At);
      Continue;
    end;
    { the entries: first and last token of each, the name it has here, '' out }
    var Firsts: TArray<Integer> := nil;
    var Lasts: TArray<Integer> := nil;
    var Written: TArray<string> := nil;
    var Changed := False;
    var HasDirective := False;
    var Last := At + 1;
    var Seen := autofree TStringList.Create;
    while (Last <= High(FTokens)) and not FTokens[Last].IsWord(';') and (FTokens[Last].Kind <> tkEnd) do
    begin
      if FTokens[Last].Kind = tkDirective then
      begin
        HasDirective := True;
        Inc(Last);
        Continue;
      end;
      if FTokens[Last].IsWord(',') then
      begin
        Inc(Last);
        Continue;
      end;
      var First := Last;
      var Name := '';
      while (Last <= High(FTokens)) and ((FTokens[Last].Kind = tkIdentifier) or FTokens[Last].IsWord('.')) and not FTokens[Last].IsWord('in') do
      begin
        Name := Name + FTokens[Last].Text;
        { a unit's name is no name of the code's }
        FLocal.Add(FTokens[Last].Lower);
        Inc(Last);
      end;
      if Last = First then
        { no uses clause after all }
        Break;
      var HasPlace := False;
      if FTokens[Last].IsWord('in') then
      begin
        HasPlace := True;
        Inc(Last, 2);
      end;
      var Keep: Boolean;
      FUsesBefore.Add(LowerCase(Name));
      var Full := UnitName(Name, First, Keep);
      { two units may be one here: the code can name either }
      if Keep and not SameText(Full, Name) then
        FRenamed.AddOrSetValue(LowerCase(Name), Full);
      if Keep and (Seen.IndexOf(LowerCase(Full)) >= 0) then
        Keep := False;
      Seen.Add(LowerCase(Full));
      Firsts := Firsts + [First];
      Lasts := Lasts + [Last - 1];
      Written := Written + [if Keep then Full else ''];
      Changed := Changed or not Keep or HasPlace or (Full <> Name);
    end;
    { comments: as with conditions, or they would go. Those of a program name the forms }
    if not FIsProgram then
      for var I := At + 1 to Last do
      begin
        var Behind := FTokens[I - 1].Offset + Length(FTokens[I - 1].Text);
        HasDirective := HasDirective or (Trim(Copy(FText, Behind + 1, FTokens[I].Offset - Behind)) <> '');
      end;
    var Kept: TArray<string> := nil;
    for var Name in Written do
      if Name <> '' then
        Kept := Kept + [Name];
    if not HasDirective then
    begin
      var Ordered := InOrder(Kept);
      Changed := Changed or (string.Join(',', Ordered) <> string.Join(',', Kept));
      Kept := Ordered;
    end;
    if At < FImplementation then
      FUsesInterface := FUsesInterface + Kept
    else
      FUsesImplementation := FUsesImplementation + Kept;
    if Changed and not HasDirective then
    begin
      if Length(Kept) = 0 then
        Edit(At, Last, '')
      else
      begin
        var Text := 'uses' + #13#10 + '  ';
        var Width := 2;
        for var I := 0 to High(Kept) do
        begin
          var Item := Kept[I] + (if I < High(Kept) then ',' else ';');
          if (Width > 2) and (Width + Length(Item) + 1 > 118) then
          begin
            Text := Text + #13#10 + '  ';
            Width := 2;
          end
          else if Width > 2 then
          begin
            Text := Text + ' ';
            Inc(Width);
          end;
          Text := Text + Item;
          Inc(Width, Length(Item));
        end;
        Edit(At, Last, Text);
      end;
    end
    else if Changed then
    begin
      { conditions in it: each entry on its own; one that is out goes with the comma behind it, or with that before it }
      var Taken := -1;
      var Final := High(Firsts);
      while (Final >= 0) and (Written[Final] = '') do
        Dec(Final);
      var IsPlain := (Final >= 0) and (Final < High(Firsts)) and FTokens[Lasts[Final] + 1].IsWord(',');
      if IsPlain then
        for var I := Lasts[Final] + 1 to Last - 1 do
          IsPlain := IsPlain and (FTokens[I].Kind <> tkDirective);
      for var I := 0 to if IsPlain then Final else High(Firsts) do
        if Written[I] <> '' then
          Edit(Firsts[I], Lasts[I], Written[I])
        else if (I < Final) and FTokens[Lasts[I] + 1].IsWord(',') then
        begin
          Taken := Lasts[I] + 1;
          TakeOut(Firsts[I], Taken);
        end
        else if FTokens[Firsts[I] - 1].IsWord(',') and (Firsts[I] - 1 > Taken) then
        begin
          { apart: a comment between them stays }
          Edit(Firsts[I] - 1, Firsts[I] - 1, '');
          Edit(Firsts[I], Lasts[I], '');
        end
        else if FTokens[Lasts[I] + 1].IsWord(',') then
        begin
          Taken := Lasts[I] + 1;
          TakeOut(Firsts[I], Taken);
        end
        else
          Tell(mgTodo, Firsts[I], 'uses', 'a unit that is not here, between conditions: take it out by hand');
      if IsPlain then
      begin
        { the comma ends the clause; what stands between as a comment stays }
        Edit(Lasts[Final] + 1, Lasts[Final] + 1, ';');
        for var I := Final + 1 to High(Firsts) do
          TakeOut(Firsts[I], Lasts[I] + 1);
      end;
    end;
    At := Last + 1;
  end;
  for var Name in FUsesInterface + FUsesImplementation do
    if (FContext.ProjectUnits.IndexOf(LowerCase(Name)) < 0) and (FContext.LibraryUnits.IndexOf(LowerCase(Name)) < 0) then
      PlatformUses := PlatformUses + [Name];
end;

{ ---- what it declares ---- }

procedure TUnitMigration.ReadDeclared;
begin
  for var I := 0 to High(FTokens) - 2 do
  begin
    if FTokens[I].Kind <> tkIdentifier then
      Continue;
    if (I > 0) and FTokens[I - 1].IsWord('.') then
    begin
      { TForm1.Name after "procedure" }
      if (I > 2) and Among(FTokens[I - 3].Text, ['procedure', 'function', 'constructor', 'destructor']) then
        FLocal.Add(FTokens[I].Lower);
      Continue;
    end;
    if (I > 0) and Among(FTokens[I - 1].Text, ['procedure', 'function', 'constructor', 'destructor', 'property', 'var', 'const', 'for', 'type', 'label', 'unit',
      'program', 'library', 'on']) then
      FLocal.Add(FTokens[I].Lower);
    if FTokens[I + 1].IsWord('=') and not FTokens[I].Lower.StartsWith('t') and (I > 0) and (FTokens[I - 1].IsWord(';') or FTokens[I - 1].IsWord('const')) then
      FLocal.Add(FTokens[I].Lower);
    if FTokens[I + 1].IsWord('=') and Among(FTokens[I + 2].Text, ['class', 'record', 'packed', 'interface', 'set', 'array', 'procedure', 'function', '(', '^', 'type',
      'reference', 'dispinterface']) then
      FLocal.Add(FTokens[I].Lower);
    { a type that is another by a second name: "TColorMap = ColorMap;" }
    if (I > 0) and (I + 3 <= High(FTokens)) and (FTokens[I - 1].IsWord(';') or FTokens[I - 1].IsWord('type')) and FTokens[I + 1].IsWord('=') and
      (FTokens[I + 2].Kind = tkIdentifier) and FTokens[I + 3].IsWord(';') and not SameText(FTokens[I].Text, FTokens[I + 2].Text) then
      FLocal.Add(FTokens[I].Lower);
    { "A, B: T" - a label of a case is one too, and harmless }
    if FTokens[I + 1].IsWord(':') then
    begin
      var At := I;
      while At >= 0 do
      begin
        FLocal.Add(FTokens[At].Lower);
        var Kind := FTokens[I + 2].Text;
        if (FTokens[I + 2].Kind = tkIdentifier) and Kind.StartsWith('T') then
        begin
          var Known: string;
          { of two classes in two places: not to be told }
          if not FVariables.TryGetValue(FTokens[At].Lower, Known) then
            FVariables.Add(FTokens[At].Lower, Kind)
          else if not SameText(Known, Kind) then
            FVariables[FTokens[At].Lower] := '';
        end
        else
          FVariables.AddOrSetValue(FTokens[At].Lower, '');
        if (At >= 2) and FTokens[At - 1].IsWord(',') and (FTokens[At - 2].Kind = tkIdentifier) then
          Dec(At, 2)
        else
          Break;
      end;
    end;
  end;
  { the values of enumerations }
  for var I := 1 to High(FTokens) - 2 do
    if FTokens[I].IsWord('(') and FTokens[I - 1].IsWord('=') then
      for var J := I + 1 to Matching(I) do
        if (FTokens[J].Kind = tkIdentifier) and (FTokens[J - 1].IsWord('(') or FTokens[J - 1].IsWord(',')) then
          FLocal.Add(FTokens[J].Lower);
end;

{ ---- the form's fields ---- }

{ a method the form overrides: its base has it, and a stand-in for the base too }
procedure TUnitMigration.ReadOverride(AToken: Integer);
begin
  if not FContext.Resolver.IsAdapter(FFacts.Base) then
    Exit;
  { the head ends at the first ; outside of brackets, the words after it follow }
  var Last := AToken;
  while (Last < High(FTokens)) and not FTokens[Last].IsWord(';') do
    Last := if FTokens[Last].IsWord('(') then Matching(Last) + 1 else Last + 1;
  var IsOverride := False;
  var At := Last + 1;
  while (At < High(FTokens)) and Among(FTokens[At].Text, ['override', 'overload', 'reintroduce', ';', 'final', 'stdcall']) do
  begin
    IsOverride := IsOverride or FTokens[At].IsWord('override');
    Inc(At);
  end;
  { those every form has }
  if not IsOverride or Among(FTokens[AToken + 1].Text, ['createparams', 'createwnd', 'destroywnd', 'wndproc', 'loaded', 'notification', 'resize',
    'paint', 'docreate', 'dodestroy', 'doclose', 'doshow', 'dohide', 'activate', 'deactivate', 'keydown', 'keyup', 'keypress', 'click', 'dblclick',
    'closequery', 'setparent', 'alignControls', 'updateactions', 'getchildren', 'defineproperties', 'readstate', 'visiblechanging', 'defaulthandler',
    'wantchildkey', 'mousedown', 'mouseup', 'mousemove', 'mousewheelhandler', 'dockover', 'dodock', 'isshortcut', 'showmodal']) then
    Exit;
  var Text := '';
  for var I := AToken to Last do
    Text := Text + (if (I > AToken) and (FTokens[I].Offset > FTokens[I - 1].Offset + Length(FTokens[I - 1].Text)) then ' ' else '') + FTokens[I].Text;
  var Base := FContext.Resolver.Adapters.Find(FFacts.Base, 'TForm');
  for var Known in Base.Virtuals do
    if SameText(Known.Split([' ', '(', ';', ':'])[1], FTokens[AToken + 1].Text) then
      Exit;
  Base.Virtuals.Add(Text);
end;

procedure TUnitMigration.ReadFields;
begin
  if FFacts = nil then
    Exit;
  FormBase := if SameText(FFacts.Base, 'TFrame') then 'TFrame' else if SameText(FFacts.Base, 'TDataModule') then 'TDataModule' else 'TForm';
  if FContext.Resolver.IsAdapter(FFacts.Base) then
    FNeedsAdapters := True;
  var Items: TArray<string> := nil;
  var LastField := -1;
  var At := 0;
  while (At < High(FTokens) - 2) and not (SameText(FTokens[At].Text, FFacts.ClassName) and FTokens[At + 1].IsWord('=') and FTokens[At + 2].IsWord('class')) do
    Inc(At);
  if At >= High(FTokens) - 2 then
    Exit;
  Inc(At, 3);
  if FTokens[At].IsWord('(') then
  begin
    At := Matching(At) + 1;
    { the form's file has named what had no name }
    if FFacts.Added.Count > 0 then
      Edit(At - 1, At - 1, ')'#10'    { migrate: components without a name in the form }'#10'    ' + string.Join(#10'    ', FFacts.Added.ToStringArray));
  end;
  while (At < High(FTokens) - 1) and not FTokens[At].IsWord('end') do
  begin
    if Among(FTokens[At].Text, ['private', 'protected', 'public', 'published', 'strict']) then
    begin
      Inc(At);
      Continue;
    end;
    { "A, B: T;" }
    var Last := At;
    var IsField := FTokens[At].Kind = tkIdentifier;
    while IsField and (Last + 2 < High(FTokens)) and FTokens[Last + 1].IsWord(',') do
      Inc(Last, 2);
    if IsField and FTokens[Last + 1].IsWord(':') and (FTokens[Last + 2].Kind = tkIdentifier) and After(Last + 2).IsWord(';') then
    begin
      var Kinds := autofree TStringList.Create;
      var Gone := 0;
      var Count := 0;
      var I := At;
      while I <= Last do
      begin
        Inc(Count);
        var Kind: string;
        if FFacts.Fields.TryGetValue(FTokens[I].Lower, Kind) then
        begin
          if Kind = '' then
            Inc(Gone)
          else if Kinds.IndexOf(Kind) < 0 then
            Kinds.Add(Kind);
        end
        else if Kinds.IndexOf(FTokens[Last + 2].Text) < 0 then
          Kinds.Add(FTokens[Last + 2].Text);
        Inc(I, 2);
      end;
      if Gone = Count then
      begin
        LastField := Last + 3;
        { an item of a menu that code names: a function of that name finds it }
        for var J := 0 to Count - 1 do
          if FFacts.Items.ContainsKey(FTokens[At + J * 2].Lower) and IsNamedAgain(At + J * 2) then
            Items := Items + [FTokens[At + J * 2].Text];
        Edit(At, Last + 3, '{ migrate: ' + Copy(FText, FTokens[At].Offset + 1, FTokens[Last + 3].Offset + 1 - FTokens[At].Offset) + ' }');
        Tell(mgCheck, At, FTokens[Last + 2].Text, 'its field is out: the form has no such component');
      end
      else if (Kinds.Count = 1) and (Gone = 0) then
      begin
        LastField := Last + 3;
        if not SameText(Kinds[0], FTokens[Last + 2].Text) then
          Edit(Last + 2, Last + 2, Kinds[0]);
      end
      else
        Tell(mgTodo, At, FTokens[Last + 2].Text, 'fields in one line that have different classes now');
      At := Last + 4;
      Continue;
    end;
    if Assigned(FFacts) and Among(FTokens[At].Text, ['procedure', 'function']) then
      ReadOverride(At);
    { to the end of the declaration }
    while (At < High(FTokens)) and not FTokens[At].IsWord(';') do
      At := if FTokens[At].IsWord('(') or FTokens[At].IsWord('[') then Matching(At) + 1 else At + 1;
    Inc(At);
  end;
  if (Length(Items) = 0) or (LastField < 0) or (FImplementation >= High(FTokens)) then
    Exit;

  { behind the last field: none may follow a method }
  while After(LastField).Kind = tkIdentifier do
  begin
    var Next := LastField + 1;
    while (Next < High(FTokens)) and After(Next).IsWord(',') do
      Inc(Next, 2);
    if Among(FTokens[Next].Text, Keywords) or not After(Next).IsWord(':') then
      Break;
    while (Next < High(FTokens)) and not FTokens[Next].IsWord(';') do
      Inc(Next);
    LastField := Next;
  end;
  var Declarations := '';
  var Bodies := '';
  for var Name in Items do
  begin
    Declarations := Declarations + #13#10'    function ' + Name + ': TMenuItem;';
    Bodies := Bodies + Format(#13#10'function %s.%s: TMenuItem;'#13#10'begin'#13#10'  Result := %s.FindByName(''%1:s'');'#13#10'end;'#13#10,
      [FFacts.ClassName, Name, FFacts.Items[LowerCase(Name)]]);
  end;
  PutAfter(LastField, Declarations);
  { behind the implementation's uses, which a directive may stand before }
  var Start := FImplementation;
  var Next := Start + 1;
  while (Next < High(FTokens)) and (FTokens[Next].Kind = tkDirective) do
    Inc(Next);
  if FTokens[Next].IsWord('uses') then
    while (Start < High(FTokens)) and not FTokens[Start].IsWord(';') do
      Inc(Start);
  PutAfter(Start, #13#10 + Bodies);
end;

{ whether the unit says the name of this token elsewhere, not behind another's dot }
function TUnitMigration.IsNamedAgain(AToken: Integer): Boolean;
begin
  Result := False;
  for var I := 0 to High(FTokens) do
    if (I <> AToken) and (FTokens[I].Lower = FTokens[AToken].Lower) and ((I < 2) or not FTokens[I - 1].IsWord('.') or FTokens[I - 2].IsWord('Self')) then
      Exit(True);
end;

{ ---- types ---- }

{ a file the unit includes ($I) or links ($R): it goes along, or its line is out }
procedure TUnitMigration.ReadDirective(AToken: Integer);
begin
  var Text := FTokens[AToken].Text;
  Text := Trim(Copy(Text, 3, Length(Text) - 3));
  var Parts := Text.Split([' '], 2);
  if (Length(Parts) < 2) or not Among(Parts[0], ['i', 'include', 'r', 'resource', 'l', 'link']) then
    Exit;
  var Name := Trim(Parts[1]);
  if Name.StartsWith('''') then
    Name := Name.Split([''''])[1]
  else
    Name := Name.Split([' '])[0];
  { *.dfm, *.res; %DATE% }
  if (Name = '') or Name.StartsWith('*') or Name.StartsWith('%') then
    Exit;
  if (ExtractFileExt(Name) = '') and Among(Parts[0], ['i', 'include']) then
    Name := Name + '.pas';
  var Found := FContext.FindFile(Name, FFileName);
  if Found <> '' then
  begin
    FContext.Files.Add(Found);
    if Among(Parts[0], ['i', 'include']) then
    begin
      { a part of this unit: what it names is no name nobody has }
      for var Token in Tokenize(FContext.ReadText(Found)) do
        if Token.Kind = tkIdentifier then
          FLocal.Add(Token.Lower);
      Tell(mgCheck, AToken, '$I ' + Name, 'copied as it is: only units are changed');
    end;
    Exit;
  end;
  if Pos('}', Text) > 0 then
    Exit;
  Edit(AToken, AToken, '{ migrate: $' + Text + ' }');
  Tell(mgTodo, AToken, '$' + Parts[0] + ' ' + Name, 'a file that did not come along: the line is out');
end;

procedure TUnitMigration.Need(const AName: string);
begin
  Names.Add(LowerCase(AName));
end;

procedure TUnitMigration.ReadTypes;
begin
  var Told := autofree TStringList.Create;
  var Classes := FContext.Rules.O['classes'];
  for var I := 0 to High(FTokens) do
  begin
    if (FTokens[I].Kind = tkDirective) then
    begin
      var Text := FTokens[I].Text.Replace(' ', '');
      if SameText(Text, '{$R*.dfm}') then
        Edit(I, I, '{$R *.form}')
      else if SameText(Text, '{$R*.res}') or (FIsProgram and SameText(Text, '{$R*.RES}')) then
        Edit(I, I, '')
      else if Text.StartsWith('{$MODE', True) then
        Tell(mgTodo, I, '$MODE', 'the platform''s dialect is one for all: take it out')
      else
        ReadDirective(I);
      Continue;
    end;
    if FTokens[I].IsWord('asm') and ((I = 0) or not FTokens[I - 1].IsWord('.')) then
      Tell(mgTodo, I, 'asm', 'machine code: 64 bits, or Pascal in its place');
    { a class or a routine that has another name here }
    var Known := FContext.Rules.O['names'];
    if (FTokens[I].Kind = tkIdentifier) and ((I = 0) or not FTokens[I - 1].IsWord('.')) and (FLocal.IndexOf(FTokens[I].Lower) < 0) and not IsProjects(FTokens[I].Text) then
      for var J := 0 to Known.Count - 1 do
        if SameText(Known.Names[J], FTokens[I].Text) then
        begin
          var Rule := Known.O[Known.Names[J]];
          { it stays, and does not do what it did }
          if Rule.S['todo'] <> '' then
          begin
            if Told.IndexOf(Known.Names[J]) < 0 then
              Tell(mgTodo, I, Known.Names[J], Rule.S['todo']);
            Told.Add(Known.Names[J]);
            Continue;
          end;
          Edit(I, I, Rule.S['to']);
          Names.Add(LowerCase(Rule.S['to'].Split(['.'])[0]));
          if Rule.S['check'] <> '' then
            Tell(mgCheck, I, Known.Names[J], Rule.S['to'] + ': ' + Rule.S['check']);
        end;
    if (FTokens[I].Kind <> tkIdentifier) or not FTokens[I].Lower.StartsWith('t') or ((I > 0) and FTokens[I - 1].IsWord('.')) or
      (FLocal.IndexOf(FTokens[I].Lower) >= 0) or IsProjects(FTokens[I].Text) then
      Continue;
    var Spelled := SpelledAs(Classes, FTokens[I].Text);
    { "stays": the platform has a class of this name too, which no form file can have; its counterpart is for those derived from it }
    if (Spelled = '') or (Classes.Types[Spelled] <> jdtObject) or Classes.O[Spelled].B['stays'] then
      Continue;
    var Found := FContext.Resolver.Resolve(FTokens[I].Text);
    if Found.Adapter <> '' then
      FNeedsAdapters := True
    else if Found.Known and not Found.Own and not SameText(Found.Name, FTokens[I].Text) then
    begin
      { a field of the form is changed already }
      var Done := False;
      for var Item in FEdits do
        Done := Done or ((FTokens[I].Offset >= Item.Offset) and (FTokens[I].Offset < Item.Offset + Item.Length));
      if not Done then
        Edit(I, I, Found.Name);
      Names.Add(LowerCase(Found.Name));
    end
    else if Assigned(Found.Rule) and (Found.Rule.S['report'] <> '') and not IsEdited(I) then
      Tell(mgTodo, I, FTokens[I].Text, Found.Rule.S['report'] + (if Found.Rule.S['use'] <> '' then ' (' + Found.Rule.S['use'] + ')' else ''));
  end;
  if Assigned(FFacts) then
    for var Kind in FFacts.Fields.Values do
      if Kind <> '' then
      begin
        if FContext.Resolver.Resolve(Kind).Adapter <> '' then
          FNeedsAdapters := True
        else if not IsProjects(Kind) then
          Names.Add(LowerCase(Kind));
      end;
end;

{ ---- X.Member ---- }

{ Delphi's class of a name in the code; '' not known }
function TUnitMigration.ClassOf(const AName: string): string;
begin
  var Facts := FFacts;
  for var Depth := 0 to 20 do
    if Assigned(Facts) then
    begin
      if Facts.Classes.TryGetValue(LowerCase(AName), Result) then
        Exit;
      var Base: TFormFacts := nil;
      FContext.Forms.TryGetValue(LowerCase(Facts.Base), Base);
      Facts := Base;
    end;
  if FVariables.TryGetValue(LowerCase(AName), Result) then
    Exit;
  { Delphi's one object of a class, by the name every unit knows it }
  Result := if Among(AName, ['Application', 'Screen', 'Mouse', 'Printer', 'Clipboard']) and not IsProjects(AName) then 'T' + AName else '';
end;

{ the parameters of a call: Member(a, b); -1 without brackets }
function TUnitMigration.CountOf(AMember: Integer): Integer;
begin
  if not After(AMember).IsWord('(') then
    Exit(-1);
  var Last := Matching(AMember + 1);
  if Last = AMember + 2 then
    Exit(0);
  Result := 1;
  var At := AMember + 2;
  while At < Last do
  begin
    if FTokens[At].IsWord('(') or FTokens[At].IsWord('[') then
      At := Matching(At)
    else if FTokens[At].IsWord(',') then
      Inc(Result);
    Inc(At);
  end;
end;

procedure TUnitMigration.ReadMembers;
begin
  ConvertSource(smMembers, Self);
  { StdCtrls.TEdit: the unit that has it here }
  for var I := 0 to High(FTokens) - 2 do
    if FTokens[I + 1].IsWord('.') and (FTokens[I].Kind = tkIdentifier) and (FTokens[I + 2].Kind = tkIdentifier) and FTokens[I + 2].Text.StartsWith('T') and
      ((I = 0) or not FTokens[I - 1].IsWord('.') or FTokens[I - 2].IsWord('Vcl')) and FContext.IsDelphiUnit(FTokens[I].Text) then
    begin
      var Home := FContext.UnitOf(FTokens[I + 2].Text);
      if Home = '' then
        Continue;
      Edit(if (I > 1) and FTokens[I - 1].IsWord('.') then I - 2 else I, I, Home);
      if FQualified.IndexOf(Home) < 0 then
        FQualified.Add(Home);
    end;
  { Forms.Screen: the unit by the name it has here, where the word is no variable's }
  var Variables := autofree TStringList.Create;
  for var I := 0 to High(FTokens) - 1 do
    if (FTokens[I].Kind = tkIdentifier) and (FTokens[I + 1].IsWord(':') or FTokens[I + 1].IsWord(',')) and FRenamed.ContainsKey(FTokens[I].Lower) then
    begin
      { an entry of uses is followed by a comma, too }
      var IsUse := False;
      for var J := I downto 0 do
      begin
        if FTokens[J].IsWord(';') or FTokens[J].IsWord('(') or FTokens[J].IsWord('var') then
          Break;
        IsUse := FTokens[J].IsWord('uses');
        if IsUse then
          Break;
      end;
      if not IsUse then
        Variables.Add(FTokens[I].Lower);
    end;
  for var I := 1 to High(FTokens) - 2 do
  begin
    var Full: string;
    if (FTokens[I].Kind <> tkIdentifier) or not FTokens[I + 1].IsWord('.') or (FTokens[I + 2].Kind <> tkIdentifier) or FTokens[I - 1].IsWord('.') or
      not FRenamed.TryGetValue(FTokens[I].Lower, Full) or (Variables.IndexOf(FTokens[I].Lower) >= 0) then
      Continue;
    { the unit of a type is another one here, maybe: that is written already }
    var IsWritten := False;
    for var Item in FEdits do
      IsWritten := IsWritten or (Item.Offset = FTokens[I].Offset);
    if not IsWritten then
      Edit(I, I, Full);
  end;
  for var I := 1 to High(FTokens) - 2 do
  begin
    if not FTokens[I + 1].IsWord('.') or (FTokens[I + 2].Kind <> tkIdentifier) then
      Continue;
    var Item := Default(TUse);
    Item.Member := I + 2;
    Item.Owner := I;
    Item.ClassName := ClassBefore(I, Item.First);
    if Item.ClassName <> '' then
      AddUse(Item);
  end;
  ReadWiths;
end;

{ the class of what ends at AToken: a name, a cast; '' not known. AFirst: its first token }
function TUnitMigration.ClassBefore(AToken: Integer; out AFirst: Integer): string;
begin
  Result := '';
  AFirst := AToken;
  if AToken < 1 then
    Exit;
  if (FTokens[AToken].Kind = tkIdentifier) and (not FTokens[AToken - 1].IsWord('.') or ((AToken > 1) and FTokens[AToken - 2].IsWord('Self'))) then
  begin
    { the name of a method: procedure TForm1.Name }
    if Among(FTokens[AToken - 1].Text, ['procedure', 'function', 'constructor', 'destructor']) then
      Exit;
    AFirst := if FTokens[AToken - 1].IsWord('.') then AToken - 2 else AToken;
    Exit(ClassOf(FTokens[AToken].Text));
  end;
  { MainForm.Edit1: a component of another form, by the variable Delphi makes for it }
  if (FTokens[AToken].Kind = tkIdentifier) and (AToken > 1) and FTokens[AToken - 1].IsWord('.') and (FTokens[AToken - 2].Kind = tkIdentifier) and
    ((AToken = 2) or not FTokens[AToken - 3].IsWord('.')) then
  begin
    var Other: TFormFacts;
    if not FContext.Forms.TryGetValue('t' + FTokens[AToken - 2].Lower, Other) then
    begin
      { Owner.FMenu: the field of a class this unit declares }
      if FTokens[AToken].Text.StartsWith('F') and (FLocal.IndexOf(LowerCase(ClassOf(FTokens[AToken - 2].Text))) >= 0) and
        FVariables.TryGetValue(FTokens[AToken].Lower, Result) then
        AFirst := AToken - 2;
      Exit;
    end;
    AFirst := AToken - 2;
    if not Other.Classes.TryGetValue(FTokens[AToken].Lower, Result) then
      Result := '';
    Exit;
  end;
  if not FTokens[AToken].IsWord(')') or (AToken < 2) then
    Exit;
  { TEdit(Sender).Member and (Sender as TEdit).Member }
  if FTokens[AToken - 2].IsWord('as') and (FTokens[AToken - 1].Kind = tkIdentifier) then
    Result := FTokens[AToken - 1].Text;
  var Depth := 0;
  var At := AToken;
  while At > 0 do
  begin
    if FTokens[At].IsWord(')') then
      Inc(Depth)
    else if FTokens[At].IsWord('(') then
      Dec(Depth);
    if Depth = 0 then
      Break;
    Dec(At);
  end;
  AFirst := At;
  if (Result = '') and (At > 0) and (FTokens[At - 1].Kind = tkIdentifier) and FTokens[At - 1].Text.StartsWith('T') and
    ((At < 2) or not FTokens[At - 2].IsWord('.')) then
  begin
    Result := FTokens[At - 1].Text;
    AFirst := At - 1;
  end;
  { with TLabel.Create(Self) do }
  if (Result = '') and (At > 2) and FTokens[At - 1].IsWord('Create') and FTokens[At - 2].IsWord('.') and (FTokens[At - 3].Kind = tkIdentifier) and
    FTokens[At - 3].Text.StartsWith('T') and ((At < 4) or not FTokens[At - 4].IsWord('.')) then
  begin
    Result := FTokens[At - 3].Text;
    AFirst := At - 3;
  end;
end;

procedure TUnitMigration.AddUse(var AUse: TUse);
begin
  { a form is no component of the schema: of it only what it always is here ("reads") }
  if Among(AUse.ClassName, ['TForm', 'TCustomForm']) then
  begin
    var Rule: TJsonObject;
    var IsDropped: Boolean;
    if FContext.Resolver.RuleOf(['TForm'], FTokens[AUse.Member].Text, Rule, IsDropped) and Assigned(Rule) and (Rule.S['reads'] <> '') and
      not After(AUse.Member).IsWord(':=') then
      Edit(AUse.First, AUse.Member, Rule.S['reads']);
    Exit;
  end;
  var Found := FContext.Resolver.Resolve(AUse.ClassName);
  if not Found.Known and not Found.Listed then
    Exit;
  { Delphi's name, but here it is a class of the project's }
  if not Found.Own and ((FLocal.IndexOf(LowerCase(AUse.ClassName)) >= 0) or IsProjects(AUse.ClassName)) then
    Exit;
  { a class with a source of its own has what its unit says }
  if IsPlain(FTokens[AUse.Member].Text) and ((Found.Adapter <> '') or not Found.Own) then
    AUse.Question := FContext.Ask(Found.Chain[High(Found.Chain)], FTokens[AUse.Member].Text, CountOf(AUse.Member));
  { a case has put something else there }
  if not IsEdited(AUse.Member) then
    FUses.Add(AUse);
end;

{ with X do Member: as X.Member, where X is a name or a cast whose class is known }
procedure TUnitMigration.ReadWiths;
begin
  var Scopes: TArray<TScope>;
  SetLength(Scopes, Length(FTokens));
  for var I := 1 to High(FTokens) - 1 do
  begin
    if not FTokens[I].IsWord('with') or FTokens[I - 1].IsWord('.') then
      Continue;
    var Scope := Default(TScope);
    var At := I + 1;
    { the last one of several is the innermost }
    while (At < High(FTokens)) and not FTokens[At].IsWord('do') do
    begin
      if FTokens[At].IsWord('(') or FTokens[At].IsWord('[') then
        At := Matching(At)
      else if FTokens[At].IsWord(',') then
        Inc(Scope.Depth);
      Inc(At);
    end;
    if At >= High(FTokens) then
      Break;
    Inc(Scope.Depth);
    var First: Integer;
    Scope.ClassName := ClassBefore(At - 1, First);
    if not FTokens[First - 1].IsWord('with') and not FTokens[First - 1].IsWord(',') then
      Scope.ClassName := '';
    Scope.Owner := if FTokens[At - 1].Kind = tkIdentifier then At - 1 else -1;
    var Last := At + 1;
    if FTokens[Last].IsWord('begin') then
    begin
      var Depth := 0;
      while Last < High(FTokens) do
      begin
        if Among(FTokens[Last].Text, ['begin', 'case', 'try', 'asm']) then
          Inc(Depth)
        else if FTokens[Last].IsWord('end') then
          Dec(Depth);
        if Depth = 0 then
          Break;
        Inc(Last);
      end;
    end
    else
      Last := EndOfStatement(Last);
    for var J := At + 1 to Last do
    begin
      var Depth := Scopes[J].Depth + Scope.Depth;
      Scopes[J] := Scope;
      Scopes[J].Depth := Depth;
    end;
  end;
  SetLength(FInWith, Length(FTokens));
  for var I := 0 to High(FTokens) do
    FInWith[I] := Scopes[I].Depth > 0;

  for var I := 1 to High(FTokens) - 1 do
    if (Scopes[I].ClassName <> '') and (FTokens[I].Kind = tkIdentifier) and not FTokens[I - 1].IsWord('.') and not Among(FTokens[I].Text, Keywords) then
    begin
      var Item := Default(TUse);
      Item.First := I;
      Item.Member := I;
      Item.ClassName := Scopes[I].ClassName;
      Item.Owner := Scopes[I].Owner;
      Item.InWith := True;
      Item.IsAlone := Scopes[I].Depth = 1;
      AddUse(Item);
    end;
end;

{ "noValues" of the rules: values Delphi has and lumi has not (alCustom). A line that sets one goes out; False: no rule }
function TUnitMigration.TakeValueOut(const AName: string): Boolean;
begin
  Result := False;
  var Names := FContext.Rules.O['noValues'];
  for var I := 0 to Names.Count - 1 do
    if SameText(Names.Names[I], AName) then
    begin
      Result := True;
      for var J := 2 to High(FTokens) do
      begin
        if (FTokens[J].Lower <> AName) or FTokens[J - 1].IsWord('.') then
          Continue;
        var First := J - 2;
        while (First > 1) and FTokens[First - 1].IsWord('.') and (FTokens[First - 2].Kind = tkIdentifier) do
          Dec(First, 2);
        var IsOut := FTokens[J - 1].IsWord(':=') and (EndOfStatement(J) = J) and IsStatement(First);
        for var Item in FEdits do
          IsOut := IsOut and not ((Item.Offset >= FTokens[First].Offset) and (Item.Offset <= FTokens[J].Offset));
        IsOut := IsOut and CommentOut(First, J);
        Tell(mgTodo, J, FTokens[J].Text, Names.S[Names.Names[I]] + if IsOut then ' (the line is out)' else '');
      end;
    end;
end;

{ a name this writes into a statement: its unit may be one that this unit does not use }
procedure TUnitMigration.Bring(const AName: string);
begin
  if (Missing.IndexOf(LowerCase(AName)) < 0) and (FContext.UnitOf(AName) <> '') then
  begin
    Missing.Add(LowerCase(AName));
    FPutValues := FPutValues + [LowerCase(AName)];
  end;
end;

{ the platform's value for Delphi's }
procedure TUnitMigration.PutValue(AToken: Integer; const AValue: string);
begin
  Edit(AToken, AToken, AValue);
  Bring(AValue);
end;

{ a connection's value by its name: Params.Values['Database'], Params.Add('Database=' + X), Params.Database, DriverName;
  False: nothing is changed }
function TUnitMigration.TakePart(const AUse: TUse; ARule: TJsonObject): Boolean;

  { a literal without its quotes; '' it is none }
  function Plain(AToken: Integer): string;
  begin
    Result := '';
    if AToken <= High(FTokens) then
      Result := FTokens[AToken].Text;
    Result := if (Length(Result) > 2) and (Result[1] = #39) and (Pos(#39, Copy(Result, 2, Length(Result) - 2)) = 0) then Copy(Result, 2, Length(Result) - 2) else '';
  end;

begin
  Result := False;
  var Table := FContext.Resolver.Rules.O['connection'];
  var At := AUse.Member;
  var Name := ARule.S['part'];
  var Value := '';
  var Call := 0;
  if (Name = '') and FTokens[At + 1].IsWord('.') and (At + 2 <= High(FTokens)) then
  begin
    Inc(At, 2);
    Name := FTokens[At].Lower;
    { a list as it is here too }
    if Among(Name, ['clear', 'beginupdate', 'endupdate']) then
      Exit(True);
    if (Name = 'values') and FTokens[At + 1].IsWord('[') and (Matching(At + 1) = At + 3) then
    begin
      Name := Plain(At + 2);
      Inc(At, 3);
    end
    else if (Name = 'add') and FTokens[At + 1].IsWord('(') and IsStatement(AUse.First) and (Pos('=', Plain(At + 2)) > 0) and
      (Matching(At + 1) = EndOfStatement(At)) then
    begin
      Call := Matching(At + 1);
      Value := Plain(At + 2);
      Name := Copy(Value, 1, Pos('=', Value) - 1);
      Value := Copy(Value, Length(Name) + 2, MaxInt);
      Inc(At, 2);
    end;
  end;
  var Target := Table.O['parts'].S[LowerCase(Trim(Name))];
  if (Target = '') or (Target = 'trusted_connection') then
    Exit;
  if Call > 0 then
  begin
    var IsWhole := Call = At + 1;
    if not IsWhole and not FTokens[At + 1].IsWord('+') then
      Exit;
    if Among(Target, ['driver', 'port']) then
    begin
      Value := if not IsWhole then '' else if Target = 'Driver' then Table.O['drivers'].S[LowerCase(Trim(Value))] else Trim(Value);
      var Number: Integer;
      if (Value = '') or (Target = 'Port') and not TryStrToInt(Value, Number) then
        Exit;
      Edit(AUse.Member, Call, Target + ' := ' + Value);
      if Target = 'Driver' then
        Bring(Value);
      Exit(True);
    end;
    if Value <> '' then
      Edit(AUse.Member, At, Target + ' := ' + #39 + Value + #39)
    else if IsWhole then
      Edit(AUse.Member, At, Target + ' := ' + #39#39)
    else
      Edit(AUse.Member, At + 1, Target + ' :=');
    TakeOut(Call, Call);
    Exit(True);
  end;
  if Among(Target, ['driver', 'port']) then
  begin
    { another type: only a value that is written there }
    if not After(At).IsWord(':=') or (EndOfStatement(At) <> At + 2) then
      Exit;
    Value := if Target = 'Driver' then Table.O['drivers'].S[LowerCase(Plain(At + 2))] else Plain(At + 2);
    var Number: Integer;
    if (Value = '') or (Target = 'Port') and not TryStrToInt(Value, Number) then
      Exit;
    Edit(AUse.Member, At + 2, Target + ' := ' + Value);
    if Target = 'Driver' then
      Bring(Value);
    Exit(True);
  end;
  Edit(AUse.Member, At, Target);
  Result := True;
end;

procedure TUnitMigration.ApplyUse(const AUse: TUse);
begin
  var Found := FContext.Resolver.Resolve(AUse.ClassName);
  var Member := FTokens[AUse.Member].Text;
  var Subject := AUse.ClassName + '.' + Member;
  var IsSet := After(AUse.Member).IsWord(':=');
  var Rule: TJsonObject := nil;
  var IsDropped := False;
  { a class that comes with the converter: its rules are for what a form says, or for what it has not }
  var IsThere := Assigned(AUse.Question) and AUse.Question.Exists and Assigned(Found.Rule) and Found.Rule.B['own'];
  { VertScrollBar.Position: a rule for the two together goes first }
  var Final := AUse.Member;
  if After(Final).IsWord('.') and (Final + 2 <= High(FTokens)) and (FTokens[Final + 2].Kind = tkIdentifier) then
    Inc(Final, 2);
  if not IsThere and (Final > AUse.Member) and FContext.Resolver.RuleOf(Found.Chain, Member + '.' + FTokens[Final].Text, Rule, IsDropped) then
  begin
    IsSet := After(Final).IsWord(':=');
    if Assigned(Rule) and (Rule.S['to'] <> '') then
    begin
      Edit(AUse.Member, Final, Rule.S['to']);
      if (Rule.Types['values'] = jdtObject) and (Final + 2 <= High(FTokens)) and (FTokens[Final + 1].IsWord(':=') or FTokens[Final + 1].IsWord('=') or FTokens[Final + 1].IsWord('<>')) then
        if Rule.O['values'].Contains(FTokens[Final + 2].Text) then
          PutValue(Final + 2, Rule.O['values'].S[FTokens[Final + 2].Text])
        else
          Tell(mgTodo, Final + 2, Subject + '.' + FTokens[Final].Text, Rule.S['report']);
      Exit;
    end;
  end;
  if FContext.Resolver.RuleOf(Found.Chain, Member, Rule, IsDropped) and Assigned(Rule) and (Rule.B['parts'] or (Rule.S['part'] <> '')) and
    (AUse.Member < High(FTokens)) and TakePart(AUse, Rule) then
    Exit;
  { "valueAs": the property itself, not a member of it: a menu's Items is an item in Delphi and a list here }
  if (AUse.Member < High(FTokens)) and FContext.Resolver.RuleOf(Found.Chain, Member, Rule, IsDropped) and Assigned(Rule) and
    (Rule.S['valueAs'] <> '') then
  begin
    if not Among(FTokens[AUse.Member + 1].Text, ['.', '[', ':=']) and not Among(FTokens[AUse.First - 1].Text, ['with', 'in']) then
      Edit(AUse.Member, AUse.Member, Rule.S['valueAs']);
    Exit;
  end;
  if not IsThere and FContext.Resolver.RuleOf(Found.Chain, Member, Rule, IsDropped) and
    ((AUse.Question = nil) or not AUse.Question.Exists or Assigned(Rule)) then
  begin
    var Last := EndOfStatement(AUse.Member);
    IsSet := IsSet or After(Final).IsWord(':=');
    { "set": a method in place of the assignment }
    if (Rule <> nil) and (Rule.S['set'] <> '') and After(AUse.Member).IsWord(':=') and (Last > AUse.Member + 1) then
    begin
      Edit(AUse.Member, AUse.Member + 1, Rule.S['set'] + '(');
      { without the blank before the value }
      var Call := FEdits.Last;
      while (Call.Offset + Call.Length < Length(FText)) and (FText[Call.Offset + Call.Length + 1] = ' ') do
        Inc(Call.Length);
      FEdits[FEdits.Count - 1] := Call;
      PutAfter(Last, ')');
      Exit;
    end;
    { "setAs", "readAs": the property has a value of another type here, which these functions make of Delphi's and back }
    if (Rule <> nil) and (Rule.S['setAs'] <> '') then
    begin
      if After(AUse.Member).IsWord(':=') and (Last > AUse.Member + 1) then
      begin
        Edit(AUse.Member + 1, AUse.Member + 1, ':= ' + Rule.S['setAs'] + '(');
        var Before := FEdits.Last;
        while (Before.Offset + Before.Length < Length(FText)) and (FText[Before.Offset + Before.Length + 1] = ' ') do
          Inc(Before.Length);
        FEdits[FEdits.Count - 1] := Before;
        PutAfter(Last, ')');
        Bring(Rule.S['setAs']);
      end
      else if IsEdited(AUse.First) then
        Tell(mgTodo, AUse.Member, Subject, 'through ' + Rule.S['readAs'] + '()')
      else
      begin
        Edit(AUse.First, AUse.First, Rule.S['readAs'] + '(' + FTokens[AUse.First].Text);
        PutAfter(AUse.Member, ')');
        Bring(Rule.S['readAs']);
      end;
      Exit;
    end;
    { "readAs" alone: any value of Delphi's may be written, what is read is made into Delphi's type }
    if (Rule <> nil) and (Rule.S['readAs'] <> '') and (Rule.S['setAs'] = '') then
    begin
      var Name := if Rule.S['to'] <> '' then Rule.S['to'] else Member;
      if IsSet then
      begin
        if Name <> Member then
          Edit(AUse.Member, AUse.Member, Name);
      end
      else if IsEdited(AUse.First) or ((Name <> Member) and IsEdited(AUse.Member)) then
        Tell(mgTodo, AUse.Member, Subject, 'through ' + Rule.S['readAs'] + '()')
      else
      begin
        if AUse.First = AUse.Member then
          Edit(AUse.First, AUse.First, Rule.S['readAs'] + '(' + Name)
        else
        begin
          Edit(AUse.First, AUse.First, Rule.S['readAs'] + '(' + FTokens[AUse.First].Text);
          if Name <> Member then
            Edit(AUse.Member, AUse.Member, Name);
        end;
        PutAfter(AUse.Member, ')');
      end;
      Exit;
    end;
    { "index": Checked[I] is Items[I].Checked }
    if (Rule <> nil) and (Rule.S['index'] <> '') and After(AUse.Member).IsWord('[') then
    begin
      Edit(AUse.Member, AUse.Member, Rule.S['index'].Split(['[]'])[0]);
      PutAfter(Matching(AUse.Member + 1), Rule.S['index'].Split(['[]'])[1]);
      Exit;
    end;
    { the place of a component that is not seen says nothing; a control's does }
    if IsDropped and Among(Member, ['left', 'top']) and Assigned(Found.Schema) then
      for var I := 0 to Found.Schema.A['props'].Count - 1 do
        if SameText(Found.Schema.A['props'].O[I].S['name'], Member) then
          Exit;
    if IsDropped then
    begin
      { it says nothing here: the line may go }
      if IsSet and IsStatement(AUse.First) and CommentOut(AUse.First, Last) then
        Tell(mgCheck, AUse.Member, Subject, 'nothing here: the line is out')
      else
        Tell(mgTodo, AUse.Member, Subject, 'nothing like it here');
      Exit;
    end;
    var Values := if Rule.Types['values'] = jdtObject then Rule.O['values'] else nil;
    var IsValue := IsSet and (Last = AUse.Member + 2) and Assigned(Values) and Values.Contains(FTokens[Last].Text);
    var IsThereToo := Assigned(AUse.Question) and AUse.Question.Exists;
    if IsSet and not IsValue and (Last = AUse.Member + 2) and IsStatement(AUse.First) and (Rule.S['to'] = '') then
    begin
      { a value that says nothing here }
      var IsUsual := False;
      for var I := 0 to Rule.A['dropIf'].Count - 1 do
        IsUsual := IsUsual or SameText(Rule.A['dropIf'].S[I], FTokens[Last].Text);
      if IsUsual and not IsThereToo and CommentOut(AUse.First, Last) then
      begin
        Tell(mgCheck, AUse.Member, Subject, 'nothing here: the line is out');
        Exit;
      end;
    end;
    if IsValue then
      PutValue(Last, Values.S[FTokens[Last].Text]);
    if Rule.S['to'] <> '' then
      Edit(AUse.Member, AUse.Member, Rule.S['to'])
    else if not IsValue and (Rule.S['report'] <> '') then
    begin
      if (AUse.Question = nil) or not AUse.Question.Exists then
        Tell(mgTodo, AUse.Member, Subject, Rule.S['report'])
      else
        Tell(mgCheck, AUse.Member, Subject, Rule.S['report']);
      Exit;
    end;
    if Rule.S['check'] <> '' then
      Tell(mgCheck, AUse.Member, Subject, Rule.S['check']);
    Exit;
  end;
  if (AUse.Question = nil) or AUse.Question.Exists then
  begin
    { a member within "with": no name to look for }
    if AUse.InWith and Assigned(AUse.Question) and (Missing.IndexOf(LowerCase(Member)) >= 0) then
      Missing.Delete(Missing.IndexOf(LowerCase(Member)));
    Exit;
  end;
  if AUse.InWith then
  begin
    { a name of the unit's, a routine, another "with": only what nothing else declares is a member }
    var Name := LowerCase(Member);
    if not AUse.IsAlone or AUse.Question.IsOther or (FLocal.IndexOf(Name) >= 0) or IsProjects(Name) or ((Missing.IndexOf(Name) < 0) and (FMembers.IndexOf(Name) < 0)) or
      (FContext.UnitOf(Name) <> '') then
      Exit;
    if Missing.IndexOf(Name) >= 0 then
      Missing.Delete(Missing.IndexOf(Name));
    if FMembers.IndexOf(Name) < 0 then
      FMembers.Add(Name);
  end;
  if Found.Adapter <> '' then
    LearnMember(AUse, Found)
  else if AUse.Question.IsOther then
    Tell(mgTodo, AUse.Member, Subject, Found.Name + '.' + Member + ' takes other parameters')
  else
    Tell(mgTodo, AUse.Member, Subject, Found.Name + ' has no ' + Member);
end;

{ what a piece of code gives, as far as its tokens say; AEnum: a name that may be an enumeration's }
function TUnitMigration.TypeOfTokens(AFirst, ALast: Integer; out AEnum: string): TShapeKind;
begin
  AEnum := '';
  Result := skVariant;
  if ALast < AFirst then
    Exit;
  var First := FTokens[AFirst];
  for var I := AFirst to ALast do
    if Among(FTokens[I].Text, ['=', '<>', '<', '>', '<=', '>=', 'not', 'and', 'or', 'in', 'is']) then
      Exit(skBoolean);
  for var I := AFirst to ALast do
    if (FTokens[I].Kind = tkString) and ((I = AFirst) or FTokens[I - 1].IsWord('+')) then
      Exit(skText);
  if (First.Kind = tkIdentifier) and After(AFirst).IsWord('(') then
  begin
    if Among(First.Text, TextFunctions) then
      Exit(skText);
    if Among(First.Text, NumberFunctions) then
      Exit(skNumber);
  end;
  if First.IsWord('[') and (Matching(AFirst) = ALast) then
  begin
    { [fsBold] is a set; anything else in brackets, the values of a call }
    var Inner := FTokens[AFirst + 1];
    Exit(if Inner.Text.StartsWith('fs') and (Length(Inner.Text) > 2) and CharInSet(Inner.Text[3], ['A'..'Z']) then skFontStyles else skOpenArray);
  end;
  { signs and brackets about one thing }
  if (ALast = AFirst + 1) and First.IsWord('-') then
    First := FTokens[ALast]
  else if ALast > AFirst then
    Exit;
  case First.Kind of
    tkNumber: Result := if (Pos('.', First.Text) > 0) then skFraction else skNumber;
    tkIdentifier:
      if Among(First.Text, ['true', 'false']) then
        Result := skBoolean
      else if Among(First.Text, ['self', 'sender', 'nil']) or (Assigned(FFacts) and FFacts.Classes.ContainsKey(First.Lower)) then
        Result := skReference
      else if First.Text.StartsWith('cl') and (Length(First.Text) > 2) and CharInSet(First.Text[3], ['A'..'Z']) then
        Result := skColor
      else if First.Text.StartsWith('cr') and (Length(First.Text) > 2) and CharInSet(First.Text[3], ['A'..'Z']) then
        Result := skCursor
      else if (Length(First.Text) > 3) and CharInSet(First.Text[1], ['a'..'z']) and CharInSet(First.Text[2], ['a'..'z']) and
        (CharInSet(First.Text[3], ['A'..'Z']) or CharInSet(First.Text[4], ['A'..'Z'])) and (FLocal.IndexOf(First.Lower) < 0) then
      begin
        AEnum := First.Text;
        Result := skName;
      end;
  end;
end;

{ a member of a library's component that the code uses: the adapter gets it, by the way it is used }
procedure TUnitMigration.LearnMember(const AUse: TUse; const AFound: TCounterpart);
begin
  var Adapter := FContext.Resolver.Adapters.Find(AFound.Adapter, AFound.Chain[High(AFound.Chain)]);
  var Name := FTokens[AUse.Member].Text;
  { a field of its own (FPages), in the code of a library }
  if (Length(Name) > 2) and Name.StartsWith('F') and CharInSet(Name[2], ['A'..'Z']) then
    Exit;
  var Next := After(AUse.Member);
  var Enum: string;
  var AtStatement := IsStatement(AUse.First);

  if Next.IsWord('(') or Next.IsWord('[') then
  begin
    var Last := Matching(AUse.Member + 1);
    var Kinds: TArray<TShapeKind> := nil;
    var Start := AUse.Member + 2;
    var At := Start;
    while At <= Last do
    begin
      if (At = Last) or FTokens[At].IsWord(',') then
      begin
        if At > Start then
          Kinds := Kinds + [TypeOfTokens(Start, At - 1, Enum)];
        Start := At + 1;
      end
      else if FTokens[At].IsWord('(') or FTokens[At].IsWord('[') then
        At := Matching(At);
      Inc(At);
    end;
    var IsSet := After(Last).IsWord(':=');
    var Gives := if IsSet then TypeOfTokens(Last + 2, EndOfStatement(Last + 2), Enum) else skVariant;
    if After(Last).IsWord('.') then
      Tell(mgTodo, AUse.Member, AUse.ClassName + '.' + Name, 'a member that gives an object: what it is, no form or unit shows');
    Adapter.AddMethod(Name, Kinds, Next.IsWord('['), IsSet or not AtStatement, Gives);
    Exit;
  end;
  if Next.IsWord('.') then
  begin
    { an object the forms showed has its members in the forms only }
    if not Adapter.Has(Name) then
      Tell(mgTodo, AUse.Member, AUse.ClassName + '.' + Name, 'an object of the component''s: what it is, no form shows');
    Exit;
  end;
  if Next.IsWord(':=') then
  begin
    var Kind := TypeOfTokens(AUse.Member + 2, EndOfStatement(AUse.Member + 2), Enum);
    if Kind = skOpenArray then
    begin
      Tell(mgTodo, AUse.Member, AUse.ClassName + '.' + Name, 'a set: of what, no form or unit shows');
      Exit;
    end;
    Adapter.AddProperty(Name, Kind, Enum);
    Exit;
  end;
  if AtStatement then
  begin
    Adapter.AddMethod(Name, [], False, False, skVariant);
    Exit;
  end;
  { read: compared with something, or a condition itself }
  var Kind := skVariant;
  if Among(Next.Text, ['=', '<>', '<', '>', '<=', '>=']) then
    Kind := TypeOfTokens(AUse.Member + 2, AUse.Member + 2, Enum)
  else if Among(FTokens[AUse.First - 1].Text, ['if', 'not', 'while', 'and', 'or', 'until']) and Among(Next.Text, ['then', 'do', 'and', 'or', ')', ';']) then
    Kind := skBoolean;
  Adapter.AddProperty(Name, Kind, Enum);
end;

{ ---- what a case of Migrate.Sources asks ---- }

function TUnitMigration.QueryOf(AToken: Integer): string;
begin
  Result := '';
  var Form := FFacts;
  if (AToken > 1) and FTokens[AToken - 1].IsWord('.') then
  begin
    if (AToken > 2) and FTokens[AToken - 3].IsWord('.') then
      Exit;
    if not FTokens[AToken - 2].IsWord('Self') and not FContext.Forms.TryGetValue('t' + FTokens[AToken - 2].Lower, Form) then
      Exit;
  end;
  if (Form = nil) or not Form.Queries.TryGetValue(FTokens[AToken].Lower, Result) then
    Result := '';
end;

function TUnitMigration.IsDeclaredByProject(const AName: string): Boolean;
begin
  Result := FContext.ProjectNames.IndexOf(LowerCase(AName)) >= 0;
end;

procedure TUnitMigration.Check(AToken: Integer; const ASubject, AText: string);
begin
  Tell(mgCheck, AToken, ASubject, AText);
end;

procedure TUnitMigration.ToDo(AToken: Integer; const ASubject, AText: string);
begin
  Tell(mgTodo, AToken, ASubject, AText);
end;

{ ---- the end ---- }

{ AUsed, a unit of the project's in uses, gives this code names that AUnit, a unit of the platform's behind it, would take
  from it. Not so when Delphi's own unit came behind it: that one took them before, too }
function TUnitMigration.IsHiddenBy(const AUsed, AUnit: string): Boolean;
begin
  var Short := LowerCase(Copy(AUnit, LastDelimiter('.', AUnit) + 1, MaxInt));
  var Own := -1;
  for var I := 0 to FUsesBefore.Count - 1 do
    if (FUsesBefore[I] = Short) or FUsesBefore[I].EndsWith('.' + Short) then
      Own := I;
  if FUsesBefore.IndexOf(LowerCase(AUsed)) < Own then
    Exit(False);
  if FProjectWords = nil then
  begin
    FProjectWords := TStringList.Create;
    FProjectWords.Sorted := True;
    FProjectWords.Duplicates := dupIgnore;
    for var I := 1 to High(FTokens) do
      if (FTokens[I].Kind = tkIdentifier) and not FTokens[I - 1].IsWord('.') and (FContext.ProjectNames.IndexOf(FTokens[I].Lower) >= 0) then
        FProjectWords.Add(FTokens[I].Lower);
  end;
  for var Name in FProjectWords do
    if FContext.DeclaredIn.ContainsKey(Name + '|' + LowerCase(AUsed)) and SameText(FContext.UnitOf(Name), AUnit) then
      Exit(True);
  Result := False;
end;

{ the first unit in uses that AUnit would hide names of; '' none }
function TUnitMigration.HiddenBy(const AUnit: string): string;
begin
  for var Used in FUsesInterface + FUsesImplementation do
    if IsHiddenBy(Used, AUnit) then
      Exit(Used);
  Result := '';
end;

{ a unit that gives more here than Delphi's did ("gives": another one's names) before the project's units it would hide }
function TUnitMigration.InOrder(const AUses: TArray<string>): TArray<string>;
begin
  Result := Copy(AUses);
  var Gives := FContext.Rules.O['units'].O['gives'];
  for var I := 1 to High(Result) do
  begin
    if not Gives.Contains(Result[I]) then
      Continue;
    for var J := 0 to I - 1 do
      if IsHiddenBy(Result[J], Gives.S[Result[I]]) then
      begin
        var Moved := Result[I];
        for var K := I downto J + 1 do
          Result[K] := Result[K - 1];
        Result[J] := Moved;
        Break;
      end;
  end;
end;

{ AUnit into the uses clause that has AOther, before it }
function TUnitMigration.PlaceBefore(const AUnit, AOther: string): Boolean;
begin
  Result := False;
  var Clause := -1;
  for var I := 0 to High(FTokens) do
  begin
    if FTokens[I].IsWord('uses') then
    begin
      Clause := I;
      { written anew as a whole }
      for var J := 0 to FEdits.Count - 1 do
        if FEdits[J].Offset = FTokens[I].Offset then
        begin
          var Changed := FEdits[J];
          for var Ending in [',', ';'] do
          begin
            var At := Pos(' ' + LowerCase(AOther) + Ending, LowerCase(Changed.Text));
            if At = 0 then
              Continue;
            Changed.Text := Copy(Changed.Text, 1, At) + AUnit + ', ' + Copy(Changed.Text, At + 1, MaxInt);
            FEdits[J] := Changed;
            Exit(True);
          end;
          Clause := -1;
          Break;
        end;
      Continue;
    end;
    if Clause < 0 then
      Continue;
    if FTokens[I].IsWord(';') then
    begin
      Clause := -1;
      Continue;
    end;
    if (FTokens[I].Kind <> tkIdentifier) or FTokens[I - 1].IsWord('.') then
      Continue;
    var Name := FTokens[I].Text;
    var Last := I;
    while After(Last).IsWord('.') do
    begin
      Name := Name + '.' + FTokens[Last + 2].Text;
      Inc(Last, 2);
    end;
    if not SameText(Name, AOther) then
      Continue;
    for var J := 0 to FEdits.Count - 1 do
      if FEdits[J].Offset = FTokens[I].Offset then
      begin
        var Changed := FEdits[J];
        Changed.Text := AUnit + ', ' + Changed.Text;
        FEdits[J] := Changed;
        Exit(True);
      end;
    Edit(I, I, AUnit + ', ' + FTokens[I].Text);
    Exit(True);
  end;
end;

procedure TUnitMigration.AddUnits(AAdditions: TStrings; AIsInterface: Boolean);
begin
  if AAdditions.Count = 0 then
    Exit;
  var List := string.Join(', ', AAdditions.ToStringArray);
  { into the clause of that part }
  for var I := 0 to High(FTokens) do
    if FTokens[I].IsWord('uses') and (FIsProgram or ((I < FImplementation) = AIsInterface)) then
    begin
      for var J := 0 to FEdits.Count - 1 do
        if FEdits[J].Offset = FTokens[I].Offset then
        begin
          var Changed := FEdits[J];
          Changed.Text := if Changed.Text = '' then 'uses'#13#10'  ' + List + ';' else Copy(Changed.Text, 1, Length(Changed.Text) - 1) + ','#13#10'  ' + List + ';';
          FEdits[J] := Changed;
          Exit;
        end;
      var Last := I;
      while (Last < High(FTokens)) and not FTokens[Last].IsWord(';') do
        Inc(Last);
      { it may end earlier now }
      for var J := 0 to FEdits.Count - 1 do
        if (FEdits[J].Text = ';') and (FEdits[J].Offset > FTokens[I].Offset) and (FEdits[J].Offset < FTokens[Last].Offset) then
        begin
          var Ending := FEdits[J];
          Ending.Text := ', ' + List + ';';
          FEdits[J] := Ending;
          Exit;
        end;
      Edit(Last, Last, ', ' + List + ';');
      Exit;
    end;
  { a new one, after "interface", "implementation" or the program's name }
  for var I := 0 to High(FTokens) - 1 do
    if FTokens[I].IsWord(if FIsProgram then 'program' else if AIsInterface then 'interface' else 'implementation') then
    begin
      var At := if FIsProgram then I + 2 else I;
      Edit(At, At, FTokens[At].Text + #13#10#13#10'uses'#13#10'  ' + List + ';');
      Exit;
    end;
end;

function TUnitMigration.Finish: string;
begin
  for var Item in FUses do
    ApplyUse(Item);

  { the units of what it names and does not see: in the part that names it first }
  var ForInterface := autofree TStringList.Create;
  { first of all: a name of the project's in a later unit goes before theirs }
  for var Name in FQualified do
    if not Among(Name, FUsesInterface) then
      ForInterface.Add(Name);
  var ForImplementation := autofree TStringList.Create;
  var Nowhere: TArray<Integer> := [];
  for var Name in Missing do
  begin
    var Found := FContext.UnitOf(Name);
    { it is in uses, and yet the name is not seen: a word of that unit's text, not a name it gives }
    if Among(Found, FUsesInterface + FUsesImplementation) then
      Found := '';
    var First := -1;
    { an argument's name in a call through OLE, Range(start := 0), is nobody's }
    var IsArgument := False;
    for var I := High(FTokens) downto 0 do
      if (FTokens[I].Lower = Name) and ((I = 0) or not FTokens[I - 1].IsWord('.')) then
        if (I > 0) and (FTokens[I - 1].IsWord('(') or FTokens[I - 1].IsWord(',')) and After(I).IsWord(':=') then
          IsArgument := True
        else if not IsEdited(I) then
          First := I
        else
          { it is out }
          IsArgument := True;
    if IsArgument and (First < 0) then
      Continue;
    var Kind: string;
    if (Found = '') and FContext.TypeOfName.TryGetValue(Name, Kind) then
    begin
      if FContext.Resolver.Adapters.Wanted.IndexOf(Kind) < 0 then
        FContext.Resolver.Adapters.Wanted.Add(Kind);
      FNeedsAdapters := True;
      Continue;
    end;
    if (Found = '') and (FContext.ProjectNames.IndexOf(Name) >= 0) then
      Continue;
    if (Found = '') and (First >= 0) and TakeValueOut(Name) then
      Continue;
    if Found = '' then
    begin
      { nothing here has it: a library's, or a base's. Within a "with" it may be a member of what stands there }
      var IsMember := True;
      for var I := 0 to High(FTokens) do
        if (FTokens[I].Lower = Name) and ((I = 0) or not FTokens[I - 1].IsWord('.')) then
          IsMember := IsMember and (I <= High(FInWith)) and FInWith[I];
      { or a class of this unit has it from one in another unit of the project's }
      for var I := 0 to High(FTokens) - 2 do
        if not IsMember and FTokens[I + 1].IsWord('=') and FTokens[I + 2].IsWord('class') then
          IsMember := FContext.Resolver.HasMember(FTokens[I].Text, Name);
      if (First >= 0) and not IsMember and (FContext.Resolver.Resolve(FTokens[First].Text).State = 'unknown') and not FContext.Resolver.IsAdapter(FTokens[First].Text) and
        FContext.Resolver.First('name ' + Name) then
        Nowhere := Nowhere + [First];
      Continue;
    end;
    var Into := if ((First >= FImplementation) or Among(Name, FPutValues)) and not FIsProgram then ForImplementation else ForInterface;
    if Into.IndexOf(Found) < 0 then
      Into.Add(Found);
  end;
  { many of them in one unit are one thing to do: what gave them is not here }
  if Length(Nowhere) > 8 then
  begin
    var Gone := autofree TStringList.Create;
    var Earliest := Nowhere[0];
    for var I in Nowhere do
    begin
      Gone.Add(FTokens[I].Text);
      if I < Earliest then
        Earliest := I;
    end;
    Gone.Sort;
    Tell(mgTodo, Earliest, ChangeFileExt(ExtractFileName(FFileName), ''), Format('%d names declared nowhere here, of a library that is not here: ', [Gone.Count]) + string.Join(', ', Gone.ToStringArray));
  end
  else
    for var I in Nowhere do
      Tell(mgTodo, I, FTokens[I].Text, 'declared nowhere here');
  { a member that a unit of the project's gives to a class of the platform's }
  for var I := 2 to High(FTokens) do
    if FTokens[I].IsWord('metafile') and FTokens[I - 1].IsWord('.') and FTokens[I - 2].IsWord('picture') then
    begin
      var Found := FContext.UnitOf('picture.metafile');
      if (Found <> '') and not Among(Found, FUsesInterface + FUsesImplementation) and (ForInterface.IndexOf(Found) < 0) and (ForImplementation.IndexOf(Found) < 0) then
        (if (I >= FImplementation) and not FIsProgram then ForImplementation else ForInterface).Add(Found);
    end;
  { one that only the implementation uses, and the interface has its name: Delphi's Controls gave TImageList as well }
  var Raised: TArray<string> := nil;
  { conditions in that clause: it is not taken apart }
  var IsPlainClause := True;
  var Scan := FImplementation;
  while (Scan < High(FTokens)) and not FTokens[Scan].IsWord('uses') do
    Inc(Scan);
  while (Scan < High(FTokens)) and not FTokens[Scan].IsWord(';') do
  begin
    IsPlainClause := IsPlainClause and (FTokens[Scan].Kind <> tkDirective);
    Inc(Scan);
  end;
  for var I := 1 to FImplementation - 1 do
  begin
    if not IsPlainClause then
      Break;
    if (FTokens[I].Kind <> tkIdentifier) or FTokens[I - 1].IsWord('.') or (Names.IndexOf(FTokens[I].Lower) < 0) then
      Continue;
    var Found := FContext.UnitOf(FTokens[I].Text);
    if (Found = '') or Among(Found, FUsesInterface + Raised) or not Among(Found, FUsesImplementation) then
      Continue;
    Raised := Raised + [Found];
    if ForInterface.IndexOf(Found) < 0 then
      ForInterface.Add(Found);
  end;
  for var I := ForImplementation.Count - 1 downto 0 do
    if ForInterface.IndexOf(ForImplementation[I]) >= 0 then
      ForImplementation.Delete(I);
  { the unit is only written when there is something in it }
  var Adapters := FContext.Resolver.Adapters;
  if FNeedsAdapters and (Adapters.Classes.Count + Adapters.Wanted.Count > 0) and (ForInterface.IndexOf(FContext.AdaptersUnit) < 0) then
    ForInterface.Add(FContext.AdaptersUnit);
  { the clause of the implementation stands under a condition, which may well be off: into the interface, but for the
    project's own, which may use this one }
  var Conditions := 0;
  for var I := FImplementation to High(FTokens) do
  begin
    if FTokens[I].Kind = tkDirective then
    begin
      var Directive := UpperCase(FTokens[I].Text.Trim(['{', '(', '*', ' ']));
      if Directive.StartsWith('$IF') and not Directive.StartsWith('$IFEND') then
        Inc(Conditions)
      else if Directive.StartsWith('$ENDIF') or Directive.StartsWith('$IFEND') then
        Dec(Conditions);
      Continue;
    end;
    if not FTokens[I].IsWord('uses') then
      Continue;
    if (Conditions > 0) and not FIsProgram then
      for var J := ForImplementation.Count - 1 downto 0 do
        if (FContext.ProjectUnits.IndexOf(LowerCase(ForImplementation[J])) < 0) and (FContext.LibraryUnits.IndexOf(LowerCase(ForImplementation[J])) < 0) then
        begin
          if ForInterface.IndexOf(ForImplementation[J]) < 0 then
            ForInterface.Add(ForImplementation[J]);
          ForImplementation.Delete(J);
        end;
    Break;
  end;
  { a unit the project's come after stays before them }
  for var List in [ForInterface, ForImplementation] do
    for var I := List.Count - 1 downto 0 do
    begin
      var Other := HiddenBy(List[I]);
      if (Other <> '') and ((List = ForImplementation) or Among(Other, FUsesInterface)) and PlaceBefore(List[I], Other) then
        List.Delete(I);
    end;
  AddUnits(ForInterface, True);
  AddUnits(ForImplementation, False);

  { in order; an edit within another (a line that is out) is part of it }
  FEdits.Sort(TComparer<TEdit>.Construct(
    function(const ALeft, ARight: TEdit): Integer
    begin
      Result := if ALeft.Offset <> ARight.Offset then ALeft.Offset - ARight.Offset else ARight.Length - ALeft.Length;
    end));
  Result := '';
  var At := 0;
  { where the lines after an edit went: the line in the source, how far }
  var Lines: TArray<Integer> := nil;
  var Moves: TArray<Integer> := nil;
  var Moved := 0;
  for var Item in FEdits do
  begin
    if Item.Offset < At then
      Continue;
    Result := Result + Copy(FText, At + 1, Item.Offset - At) + Item.Text;
    At := Item.Offset + Item.Length;
    var Old := Length(Copy(FText, Item.Offset + 1, Item.Length).Split([#10])) - 1;
    var New := Length(Item.Text.Split([#10])) - 1;
    if New = Old then
      Continue;
    Inc(Moved, New - Old);
    var Line := 0;
    for var Token in FTokens do
      if Token.Offset <= At then
        Line := Token.Line;
    Lines := Lines + [Line];
    Moves := Moves + [Moved];
  end;
  Result := Result + Copy(FText, At + 1, MaxInt);
  for var I := 0 to Notes.Count - 1 do
  begin
    var Item := Notes[I];
    for var J := 0 to High(Lines) do
      if Item.Line >= Lines[J] then
        Item.TargetLine := Item.Line + Moves[J];
    Notes[I] := Item;
  end;
  for var Name in Raised do
  begin
    var Less := WithoutUse(Result, Name);
    { the lines behind it move up with what is out }
    var Same := 1;
    while (Same <= Length(Less)) and (Less[Same] = Result[Same]) do
      Inc(Same);
    var Line := Length(Copy(Result, 1, Same - 1).Split([#10]));
    var Fewer := Length(Result.Split([#10])) - Length(Less.Split([#10]));
    if Fewer > 0 then
      for var I := 0 to Notes.Count - 1 do
        if Notes[I].TargetLine > Line then
        begin
          var Item := Notes[I];
          Dec(Item.TargetLine, Fewer);
          Notes[I] := Item;
        end;
    Result := Less;
  end;
end;

end.
