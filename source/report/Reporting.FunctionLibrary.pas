unit Reporting.FunctionLibrary;

{ Functions from a file. A library is an XML document that says of each function what it does - in a line, in as many
  languages as one cares to write - and, for a function of one's own, what it is: an expression over its parameters.

    <functions xmlns="https://lumistudio.dev/schema/report-functions/1" version="1">
      <function name="ROUND">
        <description lang="ko">소수 자릿수에서 반올림</description>
        <description lang="en">Rounds at a number of decimals</description>
      </function>
      <function name="VAT" kind="number" parameters="amount, rate" expression="ROUND(amount * NVL(rate, 0.1), 0)">
        <description lang="ko">부가세</description>
      </function>
    </functions>

  A function without an expression is one the engine (or the application) has: the file adds its description. With
  one, it is registered - VAT(amount, rate) - and replaces any of that name. An argument left out is null. Nothing of
  the engine's is written here in code: a designer loads the library it ships with, and any the reader adds. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  Reporting.Expressions;
{$ENDREGION}

const
  ReportFunctionsNamespace = 'https://lumistudio.dev/schema/report-functions/1';

type
  EReportFunctionLibrary = class(Exception);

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
  System.Classes,
  System.Variants,
  System.IOUtils,
  System.Generics.Collections,
  System.Lang,
  System.Xml;
{$ENDREGION}

resourcestring
  SLibraryNotOne = '함수 라이브러리의 XML 문서가 아닙니다 (루트 요소가 functions 가 아닙니다)';
  SLibraryNoName = '이름이 없는 function 요소가 있습니다';
  SLibraryFunction = '함수 %s: %s';
  SLibraryKind = '모르는 종류입니다: %s';
  SLibraryFile = '%s: %s';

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

function KindOf(const AText: string): TReportFunctionKind;
const
  Names: array[TReportFunctionKind] of string = ('logic', 'number', 'text', 'date', 'format', 'convert', 'total',
    'other');
begin
  if Trim(AText) = '' then
    Exit(fkOther);
  for var Kind := Low(TReportFunctionKind) to High(TReportFunctionKind) do
    if SameText(Names[Kind], Trim(AText)) and (Kind <> fkTotal) then
      Exit(Kind);
  raise EReportFunctionLibrary.CreateFmt(SRes(@SLibraryKind), [AText]);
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

procedure ReadFunction(const ANode: TXmlNode; const ALanguage: string);
begin
  var Name := UpperCase(Trim(ANode.GetAttr('name')));
  if Name = '' then
    raise EReportFunctionLibrary.Create(SRes(@SLibraryNoName));

  { the line in the language asked, else English, else the first there is }
  var Description := '';
  var Rank := 0;
  var Child := ANode.FirstChild;
  while Child.IsAssigned do
  begin
    if (Child.Kind = xnkElement) and (LocalName(Child.Name) = 'description') then
    begin
      var Language := LowerCase(Trim(Child.GetAttr('lang')));
      var Found := if SameText(Language, ALanguage) then 3 else if Language = 'en' then 2 else 1;
      if Found > Rank then
      begin
        Rank := Found;
        Description := Trim(Child.Text);
      end;
    end;
    Child := Child.NextSibling;
  end;

  try
    var Source := Trim(ANode.GetAttr('expression'));
    if Source = '' then
    begin
      DescribeReportFunction(Name, Description, Trim(ANode.GetAttr('signature')));
      Exit;
    end;

    var Names: TArray<string> := nil;
    for var Part in ANode.GetAttr('parameters').Split([','], TStringSplitOptions.ExcludeEmpty) do
      if Trim(Part) <> '' then
        Names := Names + [Trim(Part)];
    var Signature := Trim(ANode.GetAttr('signature'));
    if Signature = '' then
      Signature := Name + '(' + string.Join(', ', Names) + ')';

    var Expression := TReportExpression.Create(Source);
    Bodies.Add(Expression);
    RegisterReportFunction(Name, 0, Length(Names), BodyOf(Names, Expression), KindOf(ANode.GetAttr('kind')), Signature,
      Description);
  except
    on Error: EReportFunctionLibrary do
      raise;
    on Error: Exception do
      raise EReportFunctionLibrary.CreateFmt(SRes(@SLibraryFunction), [Name, Error.Message]);
  end;
end;

function LoadReportFunctionLibrary(const AXml, ALanguage: string): Integer;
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

  var Language := LowerCase(Copy(if ALanguage <> '' then ALanguage else CurrentLangCode, 1, 2));
  Result := 0;
  var Child := Root.FirstChild;
  while Child.IsAssigned do
  begin
    if (Child.Kind = xnkElement) and (LocalName(Child.Name) = 'function') then
    begin
      ReadFunction(Child, Language);
      Inc(Result);
    end;
    Child := Child.NextSibling;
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
  ReportingFunctionLibraryResStrings: array[0..4] of TResStringItem;

initialization
  Bodies := TObjectList<TReportExpression>.Create(True);
  ReportingFunctionLibraryResStrings[0].Res := @SLibraryNotOne; ReportingFunctionLibraryResStrings[0].Name := 'SLibraryNotOne';
  ReportingFunctionLibraryResStrings[1].Res := @SLibraryNoName; ReportingFunctionLibraryResStrings[1].Name := 'SLibraryNoName';
  ReportingFunctionLibraryResStrings[2].Res := @SLibraryFunction; ReportingFunctionLibraryResStrings[2].Name := 'SLibraryFunction';
  ReportingFunctionLibraryResStrings[3].Res := @SLibraryKind; ReportingFunctionLibraryResStrings[3].Name := 'SLibraryKind';
  ReportingFunctionLibraryResStrings[4].Res := @SLibraryFile; ReportingFunctionLibraryResStrings[4].Name := 'SLibraryFile';
  RegisterLangStrings('Reporting.FunctionLibrary', ReportingFunctionLibraryResStrings);

finalization
  UnregisterLangStrings(ReportingFunctionLibraryResStrings);
  Bodies.Free;

end.
