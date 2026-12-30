unit Reporting.FunctionLibrary;

{ Functions from a file. A library is an XML document that says of each function what it does - in a line, in as many
  languages as one cares to write - and, for a function of one's own, what it is: an expression over its parameters.

    <functions xmlns="https://lumistudio.dev/schema/report-functions/1" version="1">
      <function name="ROUND">
        <description lang="ko">"소수 자릿수에서 반올림"</description>
        <description lang="en">Rounds at a number of decimals</description>
      </function>
      <function name="VAT" kind="number" parameters="amount, rate" expression="ROUND(amount * NVL(rate, 0.1), 0)">
        <description lang="ko">"부가세"</description>
      </function>
      <function name="GRADE" kind="text" parameters="amount">
        <script>return amount >= 1000 ? "A" : "B";</script>
      </function>
    </functions>

  A function without an expression and without a script is one the engine (or the application) has: the file adds its description. With
  one, it is registered - VAT(amount, rate) - and replaces any of that name. An argument left out is null. Nothing of
  the engine's is written here in code: a designer loads the library it ships with, and any the reader adds. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  Reporting.Expressions;
{$ENDREGION}

const
  ReportFunctionsNamespace = 'https://lumistudio.dev/schema/report-functions/1';

type
  EReportFunctionLibrary = class(Exception);

  { One function of a library, as the file has it }
  TReportLibraryFunction = class
  private
    FDescriptions: TStringList;
  public
    Name: string;
    Kind: TReportFunctionKind;
    { "amount, rate" }
    Parameters: string;
    { empty: the function is one the engine has, and the entry describes it }
    Expression: string;
    { in place of an expression: what stands between the braces of a function of a template's script }
    Script: string;
    { as it is called, when the name and the parameters do not say it }
    Signature: string;
    constructor Create;
    destructor Destroy; override;
    { it has an expression or a script: the function is the file's own }
    function IsDefined: Boolean;
    function ParameterNames: TArray<string>;
    { VAT(amount, rate) }
    function Heading: string;
    { the line in a language ('ko'); AOrAnother: English, else the first there is, when there is none in it }
    function Description(const ALanguage: string; AOrAnother: Boolean = False): string;
    { an empty text takes the language's line away }
    procedure Describe(const ALanguage, AText: string);
    function Languages: TArray<string>;
    { what is wrong with it, in a line; '' when nothing is: the name, the parameters, an expression that cannot be
      read }
    function Problem: string;
    { the expression over these arguments; raises as an expression does }
    function Evaluate(const AArguments: TArray<Variant>): Variant;
    { the same, the arguments written as in an expression: "1000, 0.2", "'abc', TODAY()" }
    function EvaluateText(const AArguments: string): Variant;
  end;

  { A library read, changed and written: what an editor of functions works on }
  TReportFunctionLibrary = class
  private
    FFunctions: TObjectList<TReportLibraryFunction>;
  public
    constructor Create;
    destructor Destroy; override;
    { raises on what is no library and on a kind nobody knows }
    procedure LoadFromXml(const AXml: string);
    procedure LoadFromFile(const AFileName: string);
    function ToXml: string;
    procedure SaveToFile(const AFileName: string);
    function Add(const AName: string): TReportLibraryFunction;
    function Find(const AName: string): TReportLibraryFunction;
    { the functions with an expression are registered, the others described; raises on the first that is wrong, with
      its name. The result: how many there are }
    function Register(const ALanguage: string = ''): Integer;
    { takes away the functions it registered: those with an expression }
    procedure Unregister;
    property Functions: TObjectList<TReportLibraryFunction> read FFunctions;
  end;

{ logic, number, text, date, format, convert, total, other: a kind as a library writes it }
function ReportFunctionKindName(AKind: TReportFunctionKind): string;

{ Reads a library; the result: how many functions it named. ALanguage: 'ko', 'en' ...; empty: the application's.
  A description in another language is taken when there is none in that one (English first). Raises on what is no
  library and on an expression that cannot be read, with the function's name }
function LoadReportFunctionLibrary(const AXml: string; const ALanguage: string = ''): Integer;
function LoadReportFunctionLibraryFile(const AFileName: string; const ALanguage: string = ''): Integer;
{ every *.xml of a folder, by name; a folder that is not there is none. AProblems: what could not be read, a line each }
function LoadReportFunctionLibraries(const AFolder: string; out AProblems: string; const ALanguage: string = ''): Integer;

implementation

{$REGION 'uses'}
uses
  System.Variants,
  System.SyncObjs,
  System.IOUtils,
  System.Character,
  System.Lang,
  System.Xml;
{$ENDREGION}

resourcestring
  SLibraryNotOne = '함수 라이브러리의 XML 문서가 아닙니다 (루트 요소가 functions 가 아닙니다)';
  SLibraryNoName = '이름이 없는 function 요소가 있습니다';
  SLibraryFunction = '함수 %s: %s';
  SLibraryKind = '모르는 종류입니다: %s';
  SLibraryFile = '%s: %s';
  SLibraryNoScript = '이 프로그램에는 스크립트 엔진이 없습니다';
  SLibraryBadName = '함수 이름은 글자로 시작하고 글자, 숫자, 밑줄만 씁니다: %s';
  SLibraryBadParameter = '매개변수 이름은 글자로 시작하고 글자, 숫자, 밑줄만 씁니다: %s';
  SLibraryBoth = '식과 스크립트 가운데 하나만 적습니다';
  SLibraryTotalName = '집계 함수의 이름은 쓸 수 없습니다: %s';

type
  { the arguments by the parameters' names; any other name is nobody's }
  TParameterScope = class(TReportScope)
  private
    FNames: TArray<string>;
    FValues: TArray<Variant>;
  public
    constructor Create(const ANames: TArray<string>; const AValues: TArray<Variant>);
    function FindValue(const AName: string; out AValue: Variant): Boolean; override;
  end;

var
  { the expressions of the functions read: theirs to the end }
  Bodies: TObjectList<TReportExpression>;
  BodiesLock: TLightweightMREW;

constructor TParameterScope.Create(const ANames: TArray<string>; const AValues: TArray<Variant>);
begin
  inherited Create;
  FNames := ANames;
  FValues := AValues;
end;

function TParameterScope.FindValue(const AName: string; out AValue: Variant): Boolean;
begin
  for var I := 0 to High(FNames) do
    if SameText(FNames[I], AName) then
    begin
      AValue := if I <= High(FValues) then FValues[I] else Null;
      Exit(True);
    end;
  Result := False;
end;

function LocalName(const AName: string): string;
begin
  Result := Copy(AName, Pos(':', AName) + 1, MaxInt);
end;

const
  KindNames: array[TReportFunctionKind] of string = ('logic', 'number', 'text', 'date', 'format', 'convert', 'total',
    'other');
  TotalNames: array[0..4] of string = ('SUM', 'AVG', 'MIN', 'MAX', 'COUNT');

function ReportFunctionKindName(AKind: TReportFunctionKind): string;
begin
  Result := KindNames[AKind];
end;

function KindOf(const AText: string): TReportFunctionKind;
begin
  if Trim(AText) = '' then
    Exit(fkOther);
  for var Kind := Low(TReportFunctionKind) to High(TReportFunctionKind) do
    if SameText(KindNames[Kind], Trim(AText)) and (Kind <> fkTotal) then
      Exit(Kind);
  raise EReportFunctionLibrary.CreateFmt(SRes(@SLibraryKind), [AText]);
end;

function IsName(const AText: string): Boolean;
begin
  Result := (AText <> '') and (AText[1].IsLetter or (AText[1] = '_'));
  for var Letter in AText do
    Result := Result and (Letter.IsLetterOrDigit or (Letter = '_'));
end;

function BodyOf(const ANames: TArray<string>; AExpression: TReportExpression): TReportFunction;
begin
  Result :=
    function(const AArguments: TArray<Variant>): Variant
    begin
      var Scope := TParameterScope.Create(ANames, AArguments);
      try
        Result := AExpression.Evaluate(Scope);
      finally
        Scope.Free;
      end;
    end;
end;

{$REGION 'TReportLibraryFunction'}
type
  { __CALL(1000, 0.2): the arguments as an expression reads them, handed to the function tried }
  TTrialScope = class(TReportScope)
  private
    FTried: TReportLibraryFunction;
  public
    function FindValue(const AName: string; out AValue: Variant): Boolean; override;
    function CallFunction(const AName: string; const AArguments: TArray<Variant>; out AValue: Variant): Boolean;
      override;
  end;

function TTrialScope.FindValue(const AName: string; out AValue: Variant): Boolean;
begin
  Result := False;
end;

function TTrialScope.CallFunction(const AName: string; const AArguments: TArray<Variant>; out AValue: Variant): Boolean;
begin
  Result := AName = '__CALL';
  if Result then
    AValue := FTried.Evaluate(AArguments);
end;

constructor TReportLibraryFunction.Create;
begin
  inherited;
  FDescriptions := TStringList.Create;
  Kind := fkOther;
end;

destructor TReportLibraryFunction.Destroy;
begin
  FDescriptions.Free;
  inherited;
end;

function TReportLibraryFunction.IsDefined: Boolean;
begin
  Result := (Trim(Expression) <> '') or (Trim(Script) <> '');
end;

{ as the expressions register it }
function ScriptOf(AFunction: TReportLibraryFunction): TReportScriptFunction;
begin
  Result.Name := UpperCase(Trim(AFunction.Name));
  Result.Parameters := AFunction.ParameterNames;
  Result.Body := AFunction.Script;
end;

function TReportLibraryFunction.ParameterNames: TArray<string>;
begin
  Result := nil;
  for var Part in Parameters.Split([','], TStringSplitOptions.ExcludeEmpty) do
    if Trim(Part) <> '' then
      Result := Result + [Trim(Part)];
end;

function TReportLibraryFunction.Heading: string;
begin
  Result := if Trim(Signature) <> '' then Trim(Signature) else
    UpperCase(Trim(Name)) + '(' + string.Join(', ', ParameterNames) + ')';
end;

function TReportLibraryFunction.Description(const ALanguage: string; AOrAnother: Boolean): string;
begin
  Result := FDescriptions.Values[LowerCase(ALanguage)];
  if (Result <> '') or not AOrAnother then
    Exit;
  Result := FDescriptions.Values['en'];
  if (Result = '') and (FDescriptions.Count > 0) then
    Result := FDescriptions.ValueFromIndex[0];
end;

procedure TReportLibraryFunction.Describe(const ALanguage, AText: string);
begin
  var Language := LowerCase(Trim(ALanguage));
  var Place := FDescriptions.IndexOfName(Language);
  if Trim(AText) = '' then
  begin
    if Place >= 0 then
      FDescriptions.Delete(Place);
  end
  else if Place >= 0 then
    FDescriptions.ValueFromIndex[Place] := Trim(AText)
  else
    FDescriptions.Add(Language + '=' + Trim(AText));
end;

function TReportLibraryFunction.Languages: TArray<string>;
begin
  Result := nil;
  for var I := 0 to FDescriptions.Count - 1 do
    Result := Result + [FDescriptions.Names[I]];
end;

function TReportLibraryFunction.Problem: string;
begin
  Result := '';
  var Written := Trim(Name);
  if Written = '' then
    Exit(SRes(@SLibraryNoName));
  if not IsName(Written) then
    Exit(SRes(@SLibraryBadName, [Written]));
  if not IsDefined then
    Exit;
  if (Trim(Expression) <> '') and (Trim(Script) <> '') then
    Exit(SRes(@SLibraryBoth));

  for var Total in TotalNames do
    if SameText(Total, Written) then
      Exit(SRes(@SLibraryTotalName, [UpperCase(Written)]));
  for var Parameter in ParameterNames do
    if not IsName(Parameter) then
      Exit(SRes(@SLibraryBadParameter, [Parameter]));
  if Trim(Script) <> '' then
    Exit(if Assigned(ReportScriptFunctionProblem) then ReportScriptFunctionProblem(ScriptOf(Self)) else '');
  try
    TReportExpression.Create(Expression).Free;
  except
    on Error: Exception do
      Result := Error.Message;
  end;
end;

function TReportLibraryFunction.Evaluate(const AArguments: TArray<Variant>): Variant;
begin
  { one that only describes a function: the function itself }
  if not IsDefined then
    Exit(CallReportFunction(Name, AArguments));
  if Trim(Script) <> '' then
  begin
    if not Assigned(ReportScriptFunctionCall) then
      raise EReportFunctionLibrary.Create(SRes(@SLibraryNoScript));
    Exit(ReportScriptFunctionCall(ScriptOf(Self), AArguments));
  end;
  var Body := TReportExpression.Create(Expression);
  var Scope := TParameterScope.Create(ParameterNames, AArguments);
  try
    Result := Body.Evaluate(Scope);
  finally
    Scope.Free;
    Body.Free;
  end;
end;

function TReportLibraryFunction.EvaluateText(const AArguments: string): Variant;
begin
  var Call := TReportExpression.Create('__CALL(' + AArguments + ')');
  var Scope := TTrialScope.Create;
  try
    Scope.FTried := Self;
    Result := Call.Evaluate(Scope);
  finally
    Scope.Free;
    Call.Free;
  end;
end;
{$ENDREGION}

{$REGION 'TReportFunctionLibrary'}
constructor TReportFunctionLibrary.Create;
begin
  inherited;
  FFunctions := TObjectList<TReportLibraryFunction>.Create(True);
end;

destructor TReportFunctionLibrary.Destroy;
begin
  FFunctions.Free;
  inherited;
end;

function TReportFunctionLibrary.Add(const AName: string): TReportLibraryFunction;
begin
  Result := TReportLibraryFunction.Create;
  Result.Name := AName;
  FFunctions.Add(Result);
end;

function TReportFunctionLibrary.Find(const AName: string): TReportLibraryFunction;
begin
  for var One in FFunctions do
    if SameText(Trim(One.Name), Trim(AName)) then
      Exit(One);
  Result := nil;
end;

procedure TReportFunctionLibrary.LoadFromXml(const AXml: string);
begin
  var Document := TXMLDocument.New;
  try
    Document.LoadFromString(AXml);
  except
    on Error: Exception do
      raise EReportFunctionLibrary.Create(Error.Message);
  end;
  var Root := Document.Root;
  if not Root.IsAssigned or (LocalName(Root.Name) <> 'functions') then
    raise EReportFunctionLibrary.Create(SRes(@SLibraryNotOne));

  FFunctions.Clear;
  var Child := Root.FirstChild;
  while Child.IsAssigned do
  begin
    if (Child.Kind = xnkElement) and (LocalName(Child.Name) = 'function') then
    begin
      var One := Add(UpperCase(Trim(Child.GetAttr('name'))));
      if One.Name = '' then
        raise EReportFunctionLibrary.Create(SRes(@SLibraryNoName));
      try
        One.Kind := KindOf(Child.GetAttr('kind'));
      except
        on Error: Exception do
          raise EReportFunctionLibrary.CreateFmt(SRes(@SLibraryFunction), [One.Name, Error.Message]);
      end;
      One.Parameters := Trim(Child.GetAttr('parameters'));
      One.Expression := Trim(Child.GetAttr('expression'));
      One.Signature := Trim(Child.GetAttr('signature'));

      var Line := Child.FirstChild;
      while Line.IsAssigned do
      begin
        if (Line.Kind = xnkElement) and (LocalName(Line.Name) = 'description') then
          One.Describe(Line.GetAttr('lang'), Line.Text)
        else if (Line.Kind = xnkElement) and (LocalName(Line.Name) = 'script') then
          One.Script := Line.Text.Trim([#13, #10]);
        Line := Line.NextSibling;
      end;
    end;
    Child := Child.NextSibling;
  end;
end;

procedure TReportFunctionLibrary.LoadFromFile(const AFileName: string);
begin
  LoadFromXml(TFile.ReadAllText(AFileName, TEncoding.UTF8));
end;

function TReportFunctionLibrary.ToXml: string;
begin
  var Document := TXMLDocument.New;
  var Root := Document.DocumentNode.AppendChild('functions');
  Root.SetAttr('xmlns', ReportFunctionsNamespace);
  Root.SetAttr('version', '1');
  for var One in FFunctions do
  begin
    var Node := Root.AppendChild('function');
    Node.SetAttr('name', UpperCase(Trim(One.Name)));
    if One.IsDefined then
    begin
      Node.SetAttr('kind', KindNames[One.Kind]);
      Node.SetAttr('parameters', string.Join(', ', One.ParameterNames));
      if Trim(One.Expression) <> '' then
        Node.SetAttr('expression', Trim(One.Expression))
      else
        Node.AppendChild('script').Text := One.Script.Replace(#13#10, #10);
    end;
    if Trim(One.Signature) <> '' then
      Node.SetAttr('signature', Trim(One.Signature));
    for var Language in One.Languages do
    begin
      var Line := Node.AppendChild('description');
      Line.SetAttr('lang', Language);
      Line.Text := One.Description(Language);
    end;
  end;
  Result := '<?xml version="1.0" encoding="UTF-8"?>' + #10 + Document.SaveToString([xsoIndent, xsoNoDecl]);
end;

procedure TReportFunctionLibrary.SaveToFile(const AFileName: string);
begin
  TFile.WriteAllText(AFileName, ToXml, TUTF8Encoding.Create(False));
end;

function TReportFunctionLibrary.Register(const ALanguage: string): Integer;
begin
  var Language := LowerCase(Copy(if ALanguage <> '' then ALanguage else CurrentLangCode, 1, 2));
  for var One in FFunctions do
  begin
    var Said := One.Problem;
    if Said <> '' then
      raise EReportFunctionLibrary.CreateFmt(SRes(@SLibraryFunction), [UpperCase(Trim(One.Name)), Said]);

    var Name := UpperCase(Trim(One.Name));
    var Line := One.Description(Language, True);
    if not One.IsDefined then
      DescribeReportFunction(Name, Line, Trim(One.Signature))
    else if Trim(One.Script) <> '' then
      RegisterReportScriptFunction(ScriptOf(One), One.Kind, One.Heading, Line)
    else
    begin
      var Names := One.ParameterNames;
      var Body := TReportExpression.Create(One.Expression);
      BodiesLock.BeginWrite;
      try
        Bodies.Add(Body);
      finally
        BodiesLock.EndWrite;
      end;
      RegisterReportFunction(Name, 0, Length(Names), BodyOf(Names, Body), One.Kind, One.Heading, Line);
    end;
  end;
  Result := FFunctions.Count;
end;

procedure TReportFunctionLibrary.Unregister;
begin
  for var One in FFunctions do
    if One.IsDefined then
      UnregisterReportFunction(Trim(One.Name));
end;
{$ENDREGION}

function LoadReportFunctionLibrary(const AXml, ALanguage: string): Integer;
begin
  var Read := TReportFunctionLibrary.Create;
  try
    Read.LoadFromXml(AXml);
    Result := Read.Register(ALanguage);
  finally
    Read.Free;
  end;
end;

function LoadReportFunctionLibraryFile(const AFileName, ALanguage: string): Integer;
begin
  Result := LoadReportFunctionLibrary(TFile.ReadAllText(AFileName, TEncoding.UTF8), ALanguage);
end;

function LoadReportFunctionLibraries(const AFolder: string; out AProblems: string; const ALanguage: string): Integer;
begin
  Result := 0;
  AProblems := '';
  if not TDirectory.Exists(AFolder) then
    Exit;
  var Files := TDirectory.GetFiles(AFolder, '*.xml');
  TArray.Sort<string>(Files);
  for var FileName in Files do
    try
      Inc(Result, LoadReportFunctionLibraryFile(FileName, ALanguage));
    except
      on Error: Exception do
        AProblems := AProblems + SRes(@SLibraryFile, [ExtractFileName(FileName), Error.Message]) + sLineBreak;
    end;
end;

var
  ReportingFunctionLibraryResStrings: array[0..9] of TResStringItem;

initialization
  Bodies := TObjectList<TReportExpression>.Create(True);
  ReportingFunctionLibraryResStrings[0].Res := @SLibraryNotOne; ReportingFunctionLibraryResStrings[0].Name := 'SLibraryNotOne';
  ReportingFunctionLibraryResStrings[1].Res := @SLibraryNoName; ReportingFunctionLibraryResStrings[1].Name := 'SLibraryNoName';
  ReportingFunctionLibraryResStrings[2].Res := @SLibraryFunction; ReportingFunctionLibraryResStrings[2].Name := 'SLibraryFunction';
  ReportingFunctionLibraryResStrings[3].Res := @SLibraryKind; ReportingFunctionLibraryResStrings[3].Name := 'SLibraryKind';
  ReportingFunctionLibraryResStrings[4].Res := @SLibraryFile; ReportingFunctionLibraryResStrings[4].Name := 'SLibraryFile';
  ReportingFunctionLibraryResStrings[5].Res := @SLibraryBadName; ReportingFunctionLibraryResStrings[5].Name := 'SLibraryBadName';
  ReportingFunctionLibraryResStrings[6].Res := @SLibraryBadParameter; ReportingFunctionLibraryResStrings[6].Name := 'SLibraryBadParameter';
  ReportingFunctionLibraryResStrings[7].Res := @SLibraryTotalName; ReportingFunctionLibraryResStrings[7].Name := 'SLibraryTotalName';
  ReportingFunctionLibraryResStrings[8].Res := @SLibraryBoth; ReportingFunctionLibraryResStrings[8].Name := 'SLibraryBoth';
  ReportingFunctionLibraryResStrings[9].Res := @SLibraryNoScript; ReportingFunctionLibraryResStrings[9].Name := 'SLibraryNoScript';
  RegisterLangStrings('Reporting.FunctionLibrary', ReportingFunctionLibraryResStrings);

finalization
  UnregisterLangStrings(ReportingFunctionLibraryResStrings);
  Bodies.Free;

end.
