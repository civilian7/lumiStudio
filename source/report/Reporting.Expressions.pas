unit Reporting.Expressions;

{ The expressions of a report's template: what stands between the brackets of a text, the conditions of a band or an
  item. Parsed once into a tree, evaluated against a scope (the engine: fields, parameters, aggregates). No script
  engine and no native library: a template cannot run code. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections;
{$ENDREGION}

type
  EReportExpression = class(Exception);

  TReportAggregate = (raSum, raAvg, raMin, raMax, raCount);

  TReportKnownName = reference to function(const AName: string): Boolean;
  TReportNode = class;

  { What an expression is evaluated in: the engine's rows, or a test's names }
  TReportScope = class
  public
    { the value of a name (Orders.Amount, Page, a parameter); False: there is none }
    function FindValue(const AName: string; out AValue: Variant): Boolean; virtual; abstract;
    { SUM(...) and its like; ARange is the second argument, empty when it was left out }
    function Aggregate(ANode: TReportNode; AKind: TReportAggregate; AArgument: TReportNode; const ARange: string): Variant;
      virtual;
    { a function the expressions do not have: the template's script. False: there is none of that name }
    function CallFunction(const AName: string; const AArguments: TArray<Variant>; out AValue: Variant): Boolean; virtual;
  end;

  TReportNodeKind = (rnLiteral, rnName, rnUnary, rnBinary, rnChoice, rnCall, rnAggregate);

  TReportNode = class
  public
    Kind: TReportNodeKind;
    Literal: Variant;
    { the name, the operator, the function }
    Word: string;
    { a function as it was written: a script's names have their case }
    Written: string;
    Range: string;
    AggregateKind: TReportAggregate;
    Children: TObjectList<TReportNode>;
    constructor Create(AKind: TReportNodeKind; const AWord: string = '');
    destructor Destroy; override;
    function Evaluate(AScope: TReportScope): Variant;
    { every name in the tree, the aggregates' too }
    procedure CollectNames(ANames: TStrings);
    { raises on a function the expressions do not have: a template without a script has nobody to answer it }
    procedure CheckCalls; overload;
    { AIsKnown: the functions there are beside the engine's own - the script's }
    procedure CheckCalls(const AIsKnown: TReportKnownName); overload;
  end;

  TReportExpression = class
  private
    FSource: string;
    FRoot: TReportNode;
  public
    { raises EReportExpression, with the position }
    constructor Create(const ASource: string);
    destructor Destroy; override;
    function Evaluate(AScope: TReportScope): Variant;
    property Source: string read FSource;
    property Root: TReportNode read FRoot;
  end;

  { "합계 [SUM(Amount)|#,##0] 원": the text's pieces }
  TReportTextPart = record
    { empty: Text is literal }
    Expression: TReportExpression;
    Text: string;
    Format: string;
  end;

  TReportTextTemplate = class
  private
    FParts: TArray<TReportTextPart>;
  public
    // [expression], [expression|format] and the same in {{ }}; "[[" is a bracket itself
    constructor Create(const ASource: string);
    destructor Destroy; override;
    { AFormat is for a part without one of its own }
    function Evaluate(AScope: TReportScope; const AFormat: string): string;
    { the text is one expression and nothing else }
    function IsSingleExpression: Boolean;
    property Parts: TArray<TReportTextPart> read FParts;
  end;

  TReportFunction = reference to function(const AArguments: TArray<Variant>): Variant;

  { what a function is for: a designer lists them by it }
  TReportFunctionKind = (fkLogic, fkNumber, fkText, fkDate, fkFormat, fkConvert, fkTotal, fkOther);

  TReportFunctionInfo = record
    Name: string;
    { as it is called: ROUND(number, digits); the name with () when none was given }
    Signature: string;
    Kind: TReportFunctionKind;
    { what it does, in a line, in the application's language; '' when nobody said }
    Description: string;
    { written in the script's language (RegisterReportScriptFunction) }
    IsScript: Boolean;
  end;

  { A function every template has, written as a script's: Body is what stands between its braces }
  TReportScriptFunction = record
    Name: string;
    Parameters: TArray<string>;
    Body: string;
  end;

var
  { Reporting.Script's; nil: the program has no script engine. A function called outside a report, and what is wrong
    with one ('': nothing) }
  ReportScriptFunctionCall: function(const AFunction: TReportScriptFunction; const AArguments: TArray<Variant>): Variant;
  ReportScriptFunctionProblem: function(const AFunction: TReportScriptFunction): string;

{ A function of the application's own; one of the same name is replaced }
procedure RegisterReportFunction(const AName: string; AMinArguments, AMaxArguments: Integer;
  const AFunction: TReportFunction; AKind: TReportFunctionKind = fkOther; const ASignature: string = '';
  const ADescription: string = '');
{ One in the script's language. It runs in the script of the report that calls it }
procedure RegisterReportScriptFunction(const AFunction: TReportScriptFunction; AKind: TReportFunctionKind = fkOther;
  const ASignature: string = ''; const ADescription: string = '');
function ReportScriptFunctions: TArray<TReportScriptFunction>;
{ Takes a registered function away, and what was said of it; False: there was none. The totals stay }
function UnregisterReportFunction(const AName: string): Boolean;
{ What a function does, in a line, said from outside - a library of descriptions (Reporting.FunctionLibrary) says it of
  the engine's own, the totals' too. An empty text leaves what was said; so does an empty signature }
procedure DescribeReportFunction(const AName, ADescription: string; const ASignature: string = '');
{ A function called from outside an expression, as a script does. Raises on a name nobody registered and on the wrong
  number of arguments; the totals (SUM ...) are an expression's alone }
function CallReportFunction(const AName: string; const AArguments: TArray<Variant>): Variant;
function ReportFunctionNames: TArray<string>;
{ all of them with the totals, by kind and then by name }
function ReportFunctions: TArray<TReportFunctionInfo>;
{ a date of a date, or of a text that is one (ISO first) }
function ReportDateOf(const AValue: Variant): TDateTime;

{ "#,##0.00", "yyyy-mm-dd" by the value's type; without a format the value as it is }
function FormatReportValue(const AValue: Variant; const AFormat: string): string;
function ReportValueIsTrue(const AValue: Variant): Boolean;
function ReportValueIsNull(const AValue: Variant): Boolean;
{ what a sum adds: a text's number, whole numbers as Int64; raises on a text that is none }
function ReportNumberOf(const AValue: Variant): Variant;
{ nulls first, numbers and dates by value, the rest as text }
function CompareReportValues(const ALeft, ARight: Variant): Integer;
{ 12345 -> '일만이천삼백사십오' }
function NumberInKorean(AValue: Int64): string;

// the last letter of the [expression] or {{expression}} that begins there, the text's when it stays open; 0: none begins
function ReportFieldEnd(const AText: string; APosition: Integer): Integer;
function ReportTextHasField(const AText: string): Boolean;
// as a text has it: {{amount}}, {{unit price}}
function ReportFieldText(const AExpression: string): string;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.SyncObjs,
  System.Variants,
  System.Generics.Defaults,
  System.Math,
  System.DateUtils,
  System.Character,
  Data.FmtBcd,
  Reporting.Numbers,
  Reporting.Functions;
{$ENDREGION}

resourcestring
  SReportExprUnexpected = '식의 %d번째 글자에서 "%s" 을(를) 읽을 수 없습니다: %s';
  SReportExprEnd = '식이 중간에 끝났습니다: %s';
  SReportExprUnknownName = '알 수 없는 이름: %s';
  SReportExprUnknownFunction = '알 수 없는 함수: %s';
  SReportExprArguments = '%s 함수의 인자 수가 맞지 않습니다';
  SReportExprAggregate = '여기에서는 집계 함수를 쓸 수 없습니다';
  SReportExprNotNumber = '"%s" 은(는) 숫자가 아닙니다';
  SReportExprNoScript = '이 프로그램에는 스크립트 엔진이 없어 %s 함수를 실행할 수 없습니다';
  SReportExprBracket = '"]" 이 없습니다: %s';

type
  TFunctionEntry = record
    MinArguments: Integer;
    MaxArguments: Integer;
    Body: TReportFunction;
    Kind: TReportFunctionKind;
    Signature: string;
    Description: string;
    { its Body is empty: the function is no script's }
    Script: TReportScriptFunction;
  end;

  TTokenKind = (tkEnd, tkNumber, tkText, tkName, tkSymbol);

  TExpressionParser = class
  private
    FSource: string;
    FPosition: Integer;
    FTokenStart: Integer;
    FKind: TTokenKind;
    FWord: string;
    FNumber: Variant;
    procedure Fail;
    procedure NextToken;
    function IsSymbol(const ASymbol: string): Boolean;
    function IsWord(const AWord: string): Boolean;
    function Accept(const ASymbol: string): Boolean;
    procedure Expect(const ASymbol: string);
    function ParseChoice: TReportNode;
    function ParseOr: TReportNode;
    function ParseAnd: TReportNode;
    function ParseNot: TReportNode;
    function ParseComparison: TReportNode;
    function ParseSum: TReportNode;
    function ParseProduct: TReportNode;
    function ParseUnary: TReportNode;
    function ParsePrimary: TReportNode;
    function ParseCall(const AName: string): TReportNode;
    function Join(const AOperator: string; ALeft, ARight: TReportNode): TReportNode;
  public
    constructor Create(const ASource: string);
    function Parse: TReportNode;
  end;

var
  { Reports are made in many threads at once, and a library may be read meanwhile: both dictionaries are touched under
    FunctionsLock alone. Nothing is called while it is held, so it cannot wait for another lock }
  FunctionsLock: TLightweightMREW;
  Functions: TDictionary<string, TFunctionEntry>;
  { what was said of a function from outside, by its name }
  Described: TDictionary<string, string>;
  { the standard functions are registered once, by one thread; the others wait for all of them }
  StandardLock: TLightweightMREW;
  StandardThread: TThreadID;
  HasStandard: Boolean;

function FindFunction(const AName: string; out AEntry: TFunctionEntry): Boolean;
begin
  FunctionsLock.BeginRead;
  try
    Result := (Functions <> nil) and Functions.TryGetValue(AName, AEntry);
  finally
    FunctionsLock.EndRead;
  end;
end;

{$REGION 'values'}
function ReportValueIsNull(const AValue: Variant): Boolean;
begin
  Result := VarIsNull(AValue) or VarIsEmpty(AValue) or VarIsClear(AValue);
end;

function IsDateValue(const AValue: Variant): Boolean;
begin
  Result := VarType(AValue) = varDate;
end;

function IsTextValue(const AValue: Variant): Boolean;
begin
  Result := VarIsStr(AValue);
end;

function IsNumberValue(const AValue: Variant): Boolean;
begin
  Result := VarIsNumeric(AValue) and (VarType(AValue) <> varBoolean);
end;

function ReportValueIsTrue(const AValue: Variant): Boolean;
begin
  if ReportValueIsNull(AValue) then
    Exit(False);

  if VarType(AValue) = varBoolean then
    Exit(Boolean(AValue));

  if IsTextValue(AValue) then
  begin
    var Text := Trim(VarToStr(AValue));
    Exit((Text <> '') and (Text <> '0') and not SameText(Text, 'false') and not SameText(Text, 'n'));
  end;

  Result := Double(AValue) <> 0;
end;

function ReportNumberOf(const AValue: Variant): Variant;
begin
  if ReportValueIsNull(AValue) then
    Exit(Null);

  if IsTextValue(AValue) then
  begin
    var Number: Variant;
    if TryReportNumber(VarToStr(AValue), Number) then
      Exit(Number);
    raise EReportExpression.CreateFmt(SRes(@SReportExprNotNumber), [VarToStr(AValue)]);
  end;

  if VarType(AValue) = varBoolean then
    Exit(Int64(Ord(Boolean(AValue))));

  { whole numbers all the same width: a product of two Integer values does not overflow }
  if VarIsOrdinal(AValue) then
    Exit(Int64(AValue));

  Result := AValue;
end;

function CompareReportValues(const ALeft, ARight: Variant): Integer;
begin
  var LeftNull := ReportValueIsNull(ALeft);
  var RightNull := ReportValueIsNull(ARight);
  if LeftNull or RightNull then
    Exit(Ord(RightNull) - Ord(LeftNull));

  if IsTextValue(ALeft) and IsTextValue(ARight) then
    Exit(CompareStr(VarToStr(ALeft), VarToStr(ARight)));

  if IsTextValue(ALeft) or IsTextValue(ARight) then
  begin
    { '10' = 10; a date against its text }
    var LeftNumber := ALeft;
    var RightNumber := ARight;
    if (IsNumberValue(ALeft) or IsTextValue(ALeft) and TryReportNumber(VarToStr(ALeft), LeftNumber)) and
      (IsNumberValue(ARight) or IsTextValue(ARight) and TryReportNumber(VarToStr(ARight), RightNumber)) then
    begin
      if not ReportValueIsExact(LeftNumber) and not ReportValueIsExact(RightNumber) then
        Exit(CompareValue(Double(LeftNumber), Double(RightNumber)));
      Exit(BcdCompare(ReportDecimalOf(LeftNumber), ReportDecimalOf(RightNumber)));
    end;

    if IsDateValue(ALeft) then
      Exit(CompareStr(FormatReportValue(ALeft, ''), VarToStr(ARight)));
    if IsDateValue(ARight) then
      Exit(CompareStr(VarToStr(ALeft), FormatReportValue(ARight, '')));

    Exit(CompareStr(VarToStr(ALeft), VarToStr(ARight)));
  end;

  if ALeft < ARight then
    Result := -1
  else if ALeft > ARight then
    Result := 1
  else
    Result := 0;
end;

function FormatReportValue(const AValue: Variant; const AFormat: string): string;
begin
  if ReportValueIsNull(AValue) or VarIsArray(AValue) then
    Exit('');

  if VarType(AValue) = varBoolean then
  begin
    { "예;아니오" }
    var Halves := AFormat.Split([';']);
    if Length(Halves) = 2 then
      Exit(if Boolean(AValue) then Halves[0] else Halves[1]);
    Exit(if Boolean(AValue) then 'true' else 'false');
  end;

  if IsDateValue(AValue) then
  begin
    var Moment: TDateTime := VarToDateTime(AValue);
    if AFormat <> '' then
      Exit(FormatDateTime(AFormat, Moment));
    Exit(if Frac(Moment) = 0 then FormatDateTime('yyyy-mm-dd', Moment) else FormatDateTime('yyyy-mm-dd hh:nn:ss', Moment));
  end;

  if IsNumberValue(AValue) then
  begin
    if AFormat <> '' then
      Exit(FormatReportNumber(AValue, AFormat));
    Exit(ReportNumberText(AValue));
  end;

  Result := VarToStr(AValue);
end;

function NumberInKorean(AValue: Int64): string;
const
  Digits: array[0..9] of string = ('영', '일', '이', '삼', '사', '오', '육', '칠', '팔', '구');
  Places: array[0..3] of string = ('', '십', '백', '천');
  Groups: array[0..4] of string = ('', '만', '억', '조', '경');
begin
  if AValue = 0 then
    Exit(Digits[0]);
  if AValue < 0 then
    Exit('마이너스 ' + NumberInKorean(-AValue));

  Result := '';
  var GroupIndex := 0;
  while (AValue > 0) and (GroupIndex <= High(Groups)) do
  begin
    var Part := Integer(AValue mod 10000);
    var PartText := '';
    for var I := 0 to 3 do
    begin
      var Digit := Part mod 10;
      if Digit > 0 then
        PartText := Digits[Digit] + Places[I] + PartText;
      Part := Part div 10;
    end;

    if PartText <> '' then
      Result := PartText + Groups[GroupIndex] + Result;
    AValue := AValue div 10000;
    Inc(GroupIndex);
  end;
end;
{$ENDREGION}

{$REGION 'functions'}
procedure NeedFunctions; forward;

procedure PutFunction(const AKey: string; const AEntry: TFunctionEntry);
begin
  FunctionsLock.BeginWrite;
  try
    if Functions = nil then
      Functions := TDictionary<string, TFunctionEntry>.Create;
    { one that replaces another is not what was said of the other }
    if Described <> nil then
      Described.Remove(AKey);
    Functions.AddOrSetValue(AKey, AEntry);
  finally
    FunctionsLock.EndWrite;
  end;
end;

procedure RegisterReportFunction(const AName: string; AMinArguments, AMaxArguments: Integer;
  const AFunction: TReportFunction; AKind: TReportFunctionKind; const ASignature: string;
  const ADescription: string);
begin
  var Entry := Default(TFunctionEntry);
  Entry.MinArguments := AMinArguments;
  Entry.MaxArguments := AMaxArguments;
  Entry.Body := AFunction;
  Entry.Kind := AKind;
  var Key := UpperCase(AName);
  { a copy: the literal may live in a package that is unloaded before this one }
  UniqueString(Key);
  Entry.Signature := if ASignature = '' then Key + '()' else ASignature;
  UniqueString(Entry.Signature);
  Entry.Description := ADescription;
  UniqueString(Entry.Description);
  PutFunction(Key, Entry);
end;

procedure RegisterReportScriptFunction(const AFunction: TReportScriptFunction; AKind: TReportFunctionKind;
  const ASignature, ADescription: string);
begin
  NeedFunctions;
  { its own text, whoever gave it }
  var Kept: TReportScriptFunction;
  Kept.Name := UpperCase(Trim(AFunction.Name));
  Kept.Parameters := Copy(AFunction.Parameters);
  Kept.Body := AFunction.Body;
  UniqueString(Kept.Name);
  UniqueString(Kept.Body);
  for var I := 0 to High(Kept.Parameters) do
    UniqueString(Kept.Parameters[I]);

  { put in whole: a thread that found it without its script would call it past the report's own }
  var Entry := Default(TFunctionEntry);
  Entry.MaxArguments := Length(Kept.Parameters);
  Entry.Kind := AKind;
  Entry.Script := Kept;
  Entry.Signature := if ASignature <> '' then ASignature else Kept.Name + '(' + string.Join(', ', Kept.Parameters) + ')';
  UniqueString(Entry.Signature);
  Entry.Description := ADescription;
  UniqueString(Entry.Description);
  Entry.Body :=
    function(const AArguments: TArray<Variant>): Variant
    begin
      if not Assigned(ReportScriptFunctionCall) then
        raise EReportExpression.CreateFmt(SRes(@SReportExprNoScript), [Kept.Name]);
      Result := ReportScriptFunctionCall(Kept, AArguments);
    end;
  PutFunction(Kept.Name, Entry);
end;

function ReportScriptFunctions: TArray<TReportScriptFunction>;
begin
  NeedFunctions;
  Result := nil;
  FunctionsLock.BeginRead;
  try
    for var Entry in Functions.Values do
      if Entry.Script.Body <> '' then
        Result := Result + [Entry.Script];
  finally
    FunctionsLock.EndRead;
  end;
end;

procedure RegisterStandardFunctions; forward;
function DateArgument(const AValue: Variant): TDateTime; forward;

procedure NeedFunctions;
begin
  { not from the initialization alone: a package loaded at run time may not have run it }
  if HasStandard or (StandardThread = GetCurrentThreadId) then
    Exit;
  StandardLock.BeginWrite;
  try
    if HasStandard then
      Exit;
    StandardThread := GetCurrentThreadId;
    try
      RegisterStandardFunctions;
    finally
      StandardThread := 0;
    end;
    HasStandard := True;
  finally
    StandardLock.EndWrite;
  end;
end;

function UnregisterReportFunction(const AName: string): Boolean;
begin
  NeedFunctions;
  var Key := UpperCase(Trim(AName));
  FunctionsLock.BeginWrite;
  try
    Result := Functions.ContainsKey(Key);
    if Result then
    begin
      Functions.Remove(Key);
      if Described <> nil then
        Described.Remove(Key);
    end;
  finally
    FunctionsLock.EndWrite;
  end;
end;

procedure DescribeReportFunction(const AName, ADescription, ASignature: string);
begin
  NeedFunctions;
  var Key := UpperCase(AName);
  UniqueString(Key);
  var Text := ADescription;
  UniqueString(Text);
  var Signature := ASignature;
  UniqueString(Signature);

  FunctionsLock.BeginWrite;
  try
    if Text <> '' then
    begin
      if Described = nil then
        Described := TDictionary<string, string>.Create;
      Described.AddOrSetValue(Key, Text);
    end;
    var Entry: TFunctionEntry;
    if (Signature <> '') and Functions.TryGetValue(Key, Entry) then
    begin
      Entry.Signature := Signature;
      Functions.AddOrSetValue(Key, Entry);
    end;
  finally
    FunctionsLock.EndWrite;
  end;
end;

function CallReportFunction(const AName: string; const AArguments: TArray<Variant>): Variant;
begin
  NeedFunctions;
  var Entry: TFunctionEntry;
  if not FindFunction(UpperCase(AName), Entry) then
    raise EReportExpression.CreateFmt(SRes(@SReportExprUnknownFunction), [AName]);
  if (Length(AArguments) < Entry.MinArguments) or (Length(AArguments) > Entry.MaxArguments) then
    raise EReportExpression.CreateFmt(SRes(@SReportExprArguments), [UpperCase(AName)]);
  Result := Entry.Body(AArguments);
end;

function ReportFunctionNames: TArray<string>;
begin
  NeedFunctions;
  FunctionsLock.BeginRead;
  try
    Result := Functions.Keys.ToArray;
  finally
    FunctionsLock.EndRead;
  end;
  TArray.Sort<string>(Result);
  Result := Result + ['SUM', 'AVG', 'MIN', 'MAX', 'COUNT'];
end;

{ under FunctionsLock }
function ListedFunctions: TArray<TReportFunctionInfo>;
const
  Totals: array[0..4] of string = ('SUM(expression)', 'AVG(expression)', 'MIN(expression)', 'MAX(expression)',
    'COUNT()');
begin
  Result := nil;
  var Said: string;
  for var Pair in Functions do
  begin
    var Info: TReportFunctionInfo;
    Info.Name := Pair.Key;
    Info.Signature := Pair.Value.Signature;
    Info.Kind := Pair.Value.Kind;
    Info.Description := Pair.Value.Description;
    Info.IsScript := Pair.Value.Script.Body <> '';
    if (Described <> nil) and Described.TryGetValue(Pair.Key, Said) and (Said <> '') then
      Info.Description := Said;
    Result := Result + [Info];
  end;
  for var Total in Totals do
  begin
    var Info: TReportFunctionInfo;
    Info.Name := Copy(Total, 1, Pos('(', Total) - 1);
    Info.Signature := Total;
    Info.Kind := fkTotal;
    Info.IsScript := False;
    if (Described = nil) or not Described.TryGetValue(Info.Name, Info.Description) then
      Info.Description := '';
    Result := Result + [Info];
  end;
end;

function ReportFunctions: TArray<TReportFunctionInfo>;
begin
  NeedFunctions;
  FunctionsLock.BeginRead;
  try
    Result := ListedFunctions;
  finally
    FunctionsLock.EndRead;
  end;
  TArray.Sort<TReportFunctionInfo>(Result, TComparer<TReportFunctionInfo>.Construct(
    function(const ALeft, ARight: TReportFunctionInfo): Integer
    begin
      Result := Ord(ALeft.Kind) - Ord(ARight.Kind);
      if Result = 0 then
        Result := CompareStr(ALeft.Name, ARight.Name);
    end));
end;

function ReportDateOf(const AValue: Variant): TDateTime;
begin
  Result := DateArgument(AValue);
end;

function DateArgument(const AValue: Variant): TDateTime;
begin
  if IsTextValue(AValue) then
  begin
    { ISO first (JSON's), then the machine's own. A text without a zone is the clock as written: the day stays the day
      (read as UTC it moved by the machine's zone); one with a zone becomes this machine's time }
    var Text := Trim(VarToStr(AValue));
    var TimeAt := Pos('T', UpperCase(Text));
    if TimeAt = 0 then
      TimeAt := Pos(' ', Text);
    var IsZoned := Text.EndsWith('Z', True) or ((TimeAt > 0) and (Text.IndexOfAny(['+', '-'], TimeAt) >= 0));
    if not TryISO8601ToDate(Text, Result, not IsZoned) then
      Result := StrToDateTime(Text);
  end
  else
    Result := VarToDateTime(AValue);
end;

function RoundHalfUp(AValue: Double; ADigits: Integer): Double;
begin
  { commercial rounding: 2.5 is 3 and -2.5 is -3. The scaled value goes through 15 digits, so 1.005 at two places
    (1.00499999999999989...) is 1.01 }
  var Factor: Double := Power(10, ADigits);
  var Scaled: Double := StrToFloat(FloatToStrF(Abs(AValue) * Factor, ffGeneral, 15, 0, TFormatSettings.Invariant),
    TFormatSettings.Invariant);
  Result := Sign(AValue) * Int(Scaled + 0.5) / Factor;
end;

procedure RegisterStandardFunctions;
begin
  RegisterReportFunction('IF', 3, 3,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsTrue(A[0]) then A[1] else A[2];
    end, fkLogic, 'IF(condition, then, else)');
  RegisterReportFunction('IIF', 3, 3,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsTrue(A[0]) then A[1] else A[2];
    end, fkLogic, 'IIF(condition, then, else)');
  RegisterReportFunction('ISNULL', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := ReportValueIsNull(A[0]);
    end, fkLogic, 'ISNULL(value)');
  RegisterReportFunction('NVL', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then A[1] else A[0];
    end, fkLogic, 'NVL(value, default)');
  RegisterReportFunction('FORMAT', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := FormatReportValue(A[0], VarToStr(A[1]));
    end, fkFormat, 'FORMAT(value, format)');

  { numbers }
  RegisterReportFunction('ABS', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      var Number := ReportNumberOf(A[0]);
      Result := if ReportValueIsNull(Number) then Null else (if Number < 0 then -Number else Number);
    end, fkNumber, 'ABS(number)');
  RegisterReportFunction('ROUND', 1, 2,
    function(const A: TArray<Variant>): Variant
    begin
      if ReportValueIsNull(A[0]) then
        Exit(Null);
      var Number := ReportNumberOf(A[0]);
      var Digits := if Length(A) > 1 then Integer(A[1]) else 0;
      Result := if ReportValueIsExact(Number) then ReportRounded(Number, Digits, rrHalfUp) else
        Variant(RoundHalfUp(Double(Number), Digits));
    end, fkNumber, 'ROUND(number, digits)');
  RegisterReportFunction('TRUNC', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then Null else Variant(ReportWholeOf(ReportNumberOf(A[0])));
    end, fkNumber, 'TRUNC(number)');
  RegisterReportFunction('KOREAN', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then '' else NumberInKorean(ReportWholeOf(ReportNumberOf(A[0])));
    end, fkConvert, 'KOREAN(number)');

  { text }
  RegisterReportFunction('UPPER', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := VarToStr(A[0]).ToUpper;
    end, fkText, 'UPPER(text)');
  RegisterReportFunction('LOWER', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := VarToStr(A[0]).ToLower;
    end, fkText, 'LOWER(text)');
  RegisterReportFunction('TRIM', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := Trim(VarToStr(A[0]));
    end, fkText, 'TRIM(text)');
  RegisterReportFunction('LENGTH', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := Int64(Length(VarToStr(A[0])));
    end, fkText, 'LENGTH(text)');
  { SUBSTR(text, first (1-based), count) }
  RegisterReportFunction('SUBSTR', 2, 3,
    function(const A: TArray<Variant>): Variant
    begin
      Result := Copy(VarToStr(A[0]), Integer(A[1]), if Length(A) > 2 then Integer(A[2]) else MaxInt);
    end, fkText, 'SUBSTR(text, first, count)');
  RegisterReportFunction('REPLACE', 3, 3,
    function(const A: TArray<Variant>): Variant
    begin
      Result := StringReplace(VarToStr(A[0]), VarToStr(A[1]), VarToStr(A[2]), [rfReplaceAll]);
    end, fkText, 'REPLACE(text, old, new)');
  RegisterReportFunction('CONTAINS', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := Pos(VarToStr(A[1]), VarToStr(A[0])) > 0;
    end, fkText, 'CONTAINS(text, part)');

  { dates }
  RegisterReportFunction('DATE', 1, 3,
    function(const A: TArray<Variant>): Variant
    begin
      if Length(A) = 3 then
        Exit(VarFromDateTime(EncodeDate(Integer(A[0]), Integer(A[1]), Integer(A[2]))));
      Result := if ReportValueIsNull(A[0]) then Null else VarFromDateTime(DateArgument(A[0]));
    end, fkDate, 'DATE(year, month, day)');
  RegisterReportFunction('YEAR', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then Null else Variant(Int64(YearOf(DateArgument(A[0]))));
    end, fkDate, 'YEAR(date)');
  RegisterReportFunction('MONTH', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then Null else Variant(Int64(MonthOf(DateArgument(A[0]))));
    end, fkDate, 'MONTH(date)');
  RegisterReportFunction('DAY', 1, 1,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then Null else Variant(Int64(DayOf(DateArgument(A[0]))));
    end, fkDate, 'DAY(date)');
  RegisterReportFunction('ADDDAYS', 2, 2,
    function(const A: TArray<Variant>): Variant
    begin
      Result := if ReportValueIsNull(A[0]) then Null else VarFromDateTime(DateArgument(A[0]) + Double(A[1]));
    end, fkDate, 'ADDDAYS(date, days)');
  RegisterMoreReportFunctions;
end;
{$ENDREGION}

{$REGION 'TReportScope'}
function TReportScope.Aggregate(ANode: TReportNode; AKind: TReportAggregate; AArgument: TReportNode;
  const ARange: string): Variant;
begin
  Result := Null;
  raise EReportExpression.Create(SRes(@SReportExprAggregate));
end;
{$ENDREGION}

function TReportScope.CallFunction(const AName: string; const AArguments: TArray<Variant>; out AValue: Variant): Boolean;
begin
  AValue := Null;
  Result := False;
end;

{$REGION 'TReportNode'}
constructor TReportNode.Create(AKind: TReportNodeKind; const AWord: string);
begin
  inherited Create;
  Kind := AKind;
  Word := AWord;
  Children := TObjectList<TReportNode>.Create;
end;

destructor TReportNode.Destroy;
begin
  Children.Free;
  inherited;
end;

procedure TReportNode.CollectNames(ANames: TStrings);
begin
  if Kind = rnName then
    ANames.Add(Word);
  for var Child in Children do
    Child.CollectNames(ANames);
end;

procedure TReportNode.CheckCalls;
begin
  CheckCalls(nil);
end;

procedure TReportNode.CheckCalls(const AIsKnown: TReportKnownName);
begin
  NeedFunctions;
  var Entry: TFunctionEntry;
  if (Kind = rnCall) and not FindFunction(Word, Entry) and not (Assigned(AIsKnown) and (AIsKnown(Written) or AIsKnown(Word))) then
    raise EReportExpression.CreateFmt(SRes(@SReportExprUnknownFunction), [Written]);
  for var Child in Children do
    Child.CheckCalls(AIsKnown);
end;

function Arithmetic(const AOperator: string; const ALeft, ARight: Variant): Variant;
begin
  if (AOperator = '+') and (IsTextValue(ALeft) or IsTextValue(ARight)) then
    Exit(FormatReportValue(ALeft, '') + FormatReportValue(ARight, ''));

  if ReportValueIsNull(ALeft) or ReportValueIsNull(ARight) then
    Exit(Null);

  { a date moves by days; two dates are days apart }
  if IsDateValue(ALeft) or IsDateValue(ARight) then
  begin
    var LeftDay: Double := Double(VarToDateTime(ALeft));
    var RightDay: Double := Double(VarToDateTime(ARight));
    if AOperator = '+' then
      Exit(VarFromDateTime(LeftDay + RightDay));
    if AOperator = '-' then
      Exit(if IsDateValue(ALeft) and IsDateValue(ARight) then Variant(LeftDay - RightDay)
        else VarFromDateTime(LeftDay - RightDay));
  end;

  var Left := ReportNumberOf(ALeft);
  var Right := ReportNumberOf(ARight);
  case AOperator[1] of
    '+': Result := Left + Right;
    '-': Result := Left - Right;
    '*': Result := Left * Right;
  else
    { nothing to divide by: blank in the report, not an exception }
    if Right = 0 then
      Exit(Null);
    if AOperator = '/' then
      Exit(ReportDivided(Left, Right));

    if VarIsOrdinal(Left) and VarIsOrdinal(Right) then
      Result := Int64(Left) mod Int64(Right)
    else if ReportValueIsExact(Left) or ReportValueIsExact(Right) then
      Result := Left - Right * ReportQuotient(Left, Right, rrDown)
    else
      Result := FMod(Double(Left), Double(Right));
  end;
end;

function TReportNode.Evaluate(AScope: TReportScope): Variant;
begin
  case Kind of
    rnLiteral:
      Result := Literal;

    rnName:
      if not AScope.FindValue(Word, Result) then
        raise EReportExpression.CreateFmt(SRes(@SReportExprUnknownName), [Word]);

    rnUnary:
      begin
        var Operand := Children[0].Evaluate(AScope);
        if Word = 'not' then
          Result := not ReportValueIsTrue(Operand)
        else
        begin
          Operand := ReportNumberOf(Operand);
          Result := if ReportValueIsNull(Operand) then Null else -Operand;
        end;
      end;

    rnChoice:
      Result := if ReportValueIsTrue(Children[0].Evaluate(AScope)) then Children[1].Evaluate(AScope)
        else Children[2].Evaluate(AScope);

    rnAggregate:
      Result := AScope.Aggregate(Self, AggregateKind, if Children.Count > 0 then Children[0] else nil, Range);

    rnCall:
      begin
        { only the branch taken: IF(Count = 0, 0, Total / Count) }
        if Word = 'IF' then
          Exit(if ReportValueIsTrue(Children[0].Evaluate(AScope)) then Children[1].Evaluate(AScope)
            else Children[2].Evaluate(AScope));

        var Arguments: TArray<Variant>;
        SetLength(Arguments, Children.Count);
        for var I := 0 to Children.Count - 1 do
          Arguments[I] := Children[I].Evaluate(AScope);
        var Entry: TFunctionEntry;
        if FindFunction(Word, Entry) then
        begin
          { a script's function in the script of the report, which may have its own of that name }
          if (Entry.Script.Body = '') or not AScope.CallFunction(Word, Arguments, Result) then
            Result := Entry.Body(Arguments);
        end
        { as it is written; then as a function of a library that was copied into the script is named }
        else if not AScope.CallFunction(Written, Arguments, Result) and ((Written = Word) or
          not AScope.CallFunction(Word, Arguments, Result)) then
          raise EReportExpression.CreateFmt(SRes(@SReportExprUnknownFunction), [Written]);
      end;

    rnBinary:
      begin
        var Left := Children[0].Evaluate(AScope);
        if Word = 'and' then
          Exit(ReportValueIsTrue(Left) and ReportValueIsTrue(Children[1].Evaluate(AScope)));
        if Word = 'or' then
          Exit(ReportValueIsTrue(Left) or ReportValueIsTrue(Children[1].Evaluate(AScope)));

        var Right := Children[1].Evaluate(AScope);
        if Word = '=' then
          Result := CompareReportValues(Left, Right) = 0
        else if Word = '<>' then
          Result := CompareReportValues(Left, Right) <> 0
        else if Word = '<' then
          Result := CompareReportValues(Left, Right) < 0
        else if Word = '<=' then
          Result := CompareReportValues(Left, Right) <= 0
        else if Word = '>' then
          Result := CompareReportValues(Left, Right) > 0
        else if Word = '>=' then
          Result := CompareReportValues(Left, Right) >= 0
        else
          Result := Arithmetic(Word, Left, Right);
      end;
  end;
end;
{$ENDREGION}

{$REGION 'TExpressionParser'}
constructor TExpressionParser.Create(const ASource: string);
begin
  inherited Create;
  FSource := ASource;
  FPosition := 1;
end;

procedure TExpressionParser.Fail;
begin
  if FKind = tkEnd then
    raise EReportExpression.CreateFmt(SRes(@SReportExprEnd), [FSource]);
  raise EReportExpression.CreateFmt(SRes(@SReportExprUnexpected), [FTokenStart, FWord, FSource]);
end;

procedure TExpressionParser.NextToken;

  function Current: Char;
  begin
    Result := if FPosition <= Length(FSource) then FSource[FPosition] else #0;
  end;

begin
  while (FPosition <= Length(FSource)) and (FSource[FPosition] <= ' ') do
    Inc(FPosition);

  FTokenStart := FPosition;
  FWord := '';
  if FPosition > Length(FSource) then
  begin
    FKind := tkEnd;
    Exit;
  end;

  var First := Current;
  if CharInSet(First, ['0'..'9']) then
  begin
    FKind := tkNumber;
    while CharInSet(Current, ['0'..'9']) do
      Inc(FPosition);
    var Whole := True;
    if (Current = '.') and (FPosition < Length(FSource)) and CharInSet(FSource[FPosition + 1], ['0'..'9']) then
    begin
      Whole := False;
      Inc(FPosition);
      while CharInSet(Current, ['0'..'9']) do
        Inc(FPosition);
    end;

    FWord := Copy(FSource, FTokenStart, FPosition - FTokenStart);
    var WholeValue: Int64;
    if Whole and TryStrToInt64(FWord, WholeValue) then
      FNumber := WholeValue
    else
      FNumber := StrToFloat(FWord, TFormatSettings.Invariant);
    Exit;
  end;

  if (First = '''') or (First = '"') then
  begin
    FKind := tkText;
    Inc(FPosition);
    while True do
    begin
      if FPosition > Length(FSource) then
      begin
        FKind := tkEnd;
        Fail;
      end;

      if Current = First then
      begin
        Inc(FPosition);
        { doubled: the quote itself }
        if Current <> First then
          Break;
      end;
      FWord := FWord + Current;
      Inc(FPosition);
    end;
    Exit;
  end;

  if First = '{' then
  begin
    { a name with spaces or signs in it: (Order Details.Unit Price) in braces }
    var Closing := Pos('}', FSource, FPosition);
    if Closing = 0 then
    begin
      FKind := tkEnd;
      Fail;
    end;
    FKind := tkName;
    FWord := Copy(FSource, FPosition + 1, Closing - FPosition - 1);
    FPosition := Closing + 1;
    Exit;
  end;

  if First.IsLetter or (First = '_') then
  begin
    FKind := tkName;
    while Current.IsLetterOrDigit or (Current = '_') or
      ((Current = '.') and (FPosition < Length(FSource)) and
      (FSource[FPosition + 1].IsLetterOrDigit or (FSource[FPosition + 1] = '_'))) do
      Inc(FPosition);
    FWord := Copy(FSource, FTokenStart, FPosition - FTokenStart);
    Exit;
  end;

  FKind := tkSymbol;
  FWord := Copy(FSource, FPosition, 2);
  if (FWord <> '<=') and (FWord <> '>=') and (FWord <> '<>') and (FWord <> '!=') and (FWord <> '==') and
    (FWord <> '&&') and (FWord <> '||') then
    FWord := First;
  Inc(FPosition, Length(FWord));
end;

function TExpressionParser.IsSymbol(const ASymbol: string): Boolean;
begin
  Result := (FKind = tkSymbol) and (FWord = ASymbol);
end;

function TExpressionParser.IsWord(const AWord: string): Boolean;
begin
  Result := (FKind = tkName) and SameText(FWord, AWord);
end;

function TExpressionParser.Accept(const ASymbol: string): Boolean;
begin
  Result := IsSymbol(ASymbol);
  if Result then
    NextToken;
end;

procedure TExpressionParser.Expect(const ASymbol: string);
begin
  if not Accept(ASymbol) then
    Fail;
end;

function TExpressionParser.Join(const AOperator: string; ALeft, ARight: TReportNode): TReportNode;
begin
  Result := TReportNode.Create(rnBinary, AOperator);
  Result.Children.Add(ALeft);
  Result.Children.Add(ARight);
end;

function TExpressionParser.Parse: TReportNode;
begin
  NextToken;
  Result := ParseChoice;
  if FKind <> tkEnd then
  begin
    Result.Free;
    Fail;
  end;
end;

function TExpressionParser.ParseChoice: TReportNode;
begin
  Result := ParseOr;
  if not Accept('?') then
    Exit;

  var Condition := Result;
  Result := TReportNode.Create(rnChoice);
  Result.Children.Add(Condition);
  try
    Result.Children.Add(ParseChoice);
    Expect(':');
    Result.Children.Add(ParseChoice);
  except
    Result.Free;
    raise;
  end;
end;

function TExpressionParser.ParseOr: TReportNode;
begin
  Result := ParseAnd;
  try
    while IsWord('or') or IsSymbol('||') do
    begin
      NextToken;
      Result := Join('or', Result, ParseAnd);
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TExpressionParser.ParseAnd: TReportNode;
begin
  Result := ParseNot;
  try
    while IsWord('and') or IsSymbol('&&') do
    begin
      NextToken;
      Result := Join('and', Result, ParseNot);
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TExpressionParser.ParseNot: TReportNode;
begin
  if not (IsWord('not') or IsSymbol('!')) then
    Exit(ParseComparison);

  NextToken;
  var Operand := ParseNot;
  Result := TReportNode.Create(rnUnary, 'not');
  Result.Children.Add(Operand);
end;

function TExpressionParser.ParseComparison: TReportNode;
begin
  Result := ParseSum;
  try
    if (FKind = tkSymbol) and ((FWord = '=') or (FWord = '==') or (FWord = '<>') or (FWord = '!=') or (FWord = '<') or
      (FWord = '<=') or (FWord = '>') or (FWord = '>=')) then
    begin
      var Comparison := FWord;
      if Comparison = '==' then
        Comparison := '=';
      if Comparison = '!=' then
        Comparison := '<>';
      NextToken;
      Result := Join(Comparison, Result, ParseSum);
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TExpressionParser.ParseSum: TReportNode;
begin
  Result := ParseProduct;
  try
    while IsSymbol('+') or IsSymbol('-') do
    begin
      var Sign := FWord;
      NextToken;
      Result := Join(Sign, Result, ParseProduct);
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TExpressionParser.ParseProduct: TReportNode;
begin
  Result := ParseUnary;
  try
    while IsSymbol('*') or IsSymbol('/') or IsSymbol('%') or IsWord('mod') do
    begin
      var Sign := if FKind = tkName then '%' else FWord;
      NextToken;
      Result := Join(Sign, Result, ParseUnary);
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TExpressionParser.ParseUnary: TReportNode;
begin
  if Accept('+') then
    Exit(ParseUnary);
  if not Accept('-') then
    Exit(ParsePrimary);

  var Operand := ParseUnary;
  Result := TReportNode.Create(rnUnary, '-');
  Result.Children.Add(Operand);
end;

function TExpressionParser.ParsePrimary: TReportNode;
begin
  case FKind of
    tkNumber:
      begin
        Result := TReportNode.Create(rnLiteral);
        Result.Literal := FNumber;
        NextToken;
      end;
    tkText:
      begin
        Result := TReportNode.Create(rnLiteral);
        Result.Literal := FWord;
        NextToken;
      end;
    tkName:
      begin
        var Braced := FSource[FTokenStart] = '{';
        var NameText := FWord;
        NextToken;
        if not Braced then
        begin
          if IsSymbol('(') then
            Exit(ParseCall(NameText));

          if SameText(NameText, 'true') or SameText(NameText, 'false') or SameText(NameText, 'null') then
          begin
            Result := TReportNode.Create(rnLiteral);
            Result.Literal := if SameText(NameText, 'null') then Null else Variant(SameText(NameText, 'true'));
            Exit;
          end;
        end;
        Result := TReportNode.Create(rnName, NameText);
      end;
  else
    if not Accept('(') then
      Fail;
    Result := ParseChoice;
    try
      Expect(')');
    except
      Result.Free;
      raise;
    end;
  end;
end;

function TExpressionParser.ParseCall(const AName: string): TReportNode;
const
  Aggregates: array[TReportAggregate] of string = ('SUM', 'AVG', 'MIN', 'MAX', 'COUNT');
begin
  Result := TReportNode.Create(rnCall, UpperCase(AName));
  Result.Written := AName;
  try
    for var Aggregate := Low(TReportAggregate) to High(TReportAggregate) do
      if Result.Word = Aggregates[Aggregate] then
      begin
        Result.Kind := rnAggregate;
        Result.AggregateKind := Aggregate;
      end;

    NeedFunctions;
    { one the expressions do not have may be the script's: asked when it is evaluated }
    var Entry: TFunctionEntry;
    var IsOwn := (Result.Kind = rnCall) and FindFunction(Result.Word, Entry);

    Expect('(');
    if not IsSymbol(')') then
      repeat
        if (Result.Kind = rnAggregate) and (Result.Children.Count = 1) then
        begin
          { the range: 'page' or page }
          if not (FKind in [tkText, tkName]) then
            Fail;
          Result.Range := FWord;
          NextToken;
          Break;
        end;
        Result.Children.Add(ParseChoice);
      until not Accept(',');
    Expect(')');

    if Result.Kind = rnAggregate then
    begin
      if (Result.Children.Count = 0) and (Result.AggregateKind <> raCount) then
        raise EReportExpression.CreateFmt(SRes(@SReportExprArguments), [Result.Word]);
    end
    else if IsOwn and ((Result.Children.Count < Entry.MinArguments) or (Result.Children.Count > Entry.MaxArguments)) then
      raise EReportExpression.CreateFmt(SRes(@SReportExprArguments), [Result.Word]);
  except
    Result.Free;
    raise;
  end;
end;
{$ENDREGION}

{$REGION 'TReportExpression'}
constructor TReportExpression.Create(const ASource: string);
begin
  inherited Create;
  FSource := ASource;
  var Parser := TExpressionParser.Create(ASource);
  try
    FRoot := Parser.Parse;
  finally
    Parser.Free;
  end;
end;

destructor TReportExpression.Destroy;
begin
  FRoot.Free;
  inherited;
end;

function TReportExpression.Evaluate(AScope: TReportScope): Variant;
begin
  Result := FRoot.Evaluate(AScope);
end;
{$ENDREGION}

{$REGION 'TReportTextTemplate'}
// the length of what opens an expression there: [ or {{; 0: none does
function OpeningAt(const ASource: string; APosition: Integer): Integer;
begin
  Result := if ASource[APosition] = '[' then 1 else
    if Copy(ASource, APosition, 2) = '{{' then 2 else 0;
end;

// the first letter of what closes the expression opened there, past the texts and the {names} inside; 0: it stays open.
// ABar: the last lone | starts the format; 0: none
function ClosingOf(const ASource: string; APosition: Integer; out ABar: Integer): Integer;
begin
  Result := 0;
  ABar := 0;
  var Opening := OpeningAt(ASource, APosition);
  var Quote := #0;
  var InName := False;
  for var I := APosition + Opening to Length(ASource) do
  begin
    var Mark := ASource[I];
    if Quote <> #0 then
    begin
      if Mark = Quote then
        Quote := #0;
    end
    else if InName then
      InName := Mark <> '}'
    else if (ABar = 0) and ((Mark = '''') or (Mark = '"')) then
      Quote := Mark
    else if (Opening = 2) and (ABar = 0) and (Mark = '{') then
      InName := True
    else if (Mark = '|') and (ABar = 0) and (ASource[I - 1] <> '|') and (Copy(ASource, I + 1, 1) <> '|') then
      ABar := I
    else if (Opening = 1) and (Mark = ']') or (Opening = 2) and (Copy(ASource, I, 2) = '}}') then
      Exit(I);
  end;
end;

{ words beside each other are no expression: the name of a field with spaces }
function IsSpacedName(const AText: string): Boolean;
begin
  Result := False;
  for var Letter in AText do
    if Letter = ' ' then
      Result := True
    else if not Letter.IsLetterOrDigit and (Letter <> '_') and (Letter <> '.') then
      Exit(False);
  if not Result then
    Exit;
  for var Word in AText.Split([' ']) do
    if SameText(Word, 'and') or SameText(Word, 'or') or SameText(Word, 'not') or SameText(Word, 'mod') then
      Exit(False);
end;

function ReportFieldEnd(const AText: string; APosition: Integer): Integer;
begin
  var Opening := OpeningAt(AText, APosition);
  if (Opening = 0) or (Copy(AText, APosition, 2) = '[[') then
    Exit(0);
  var Bar: Integer;
  Result := ClosingOf(AText, APosition, Bar);
  Result := if Result = 0 then Length(AText) else Result + Opening - 1;
end;

function ReportTextHasField(const AText: string): Boolean;
begin
  Result := (Pos('[', AText) > 0) or (Pos('{{', AText) > 0);
end;

function ReportFieldText(const AExpression: string): string;
begin
  Result := AExpression;
  if Result.StartsWith('{') and Result.EndsWith('}') and IsSpacedName(Copy(Result, 2, Length(Result) - 2)) then
    Result := Copy(Result, 2, Length(Result) - 2);
  Result := '{{' + Result + '}}';
end;

constructor TReportTextTemplate.Create(const ASource: string);
begin
  inherited Create;
  var Literal := '';
  var Position := 1;
  while Position <= Length(ASource) do
  begin
    if Copy(ASource, Position, 2) = '[[' then
    begin
      Literal := Literal + '[';
      Inc(Position, 2);
      Continue;
    end;

    var Opening := OpeningAt(ASource, Position);
    if Opening = 0 then
    begin
      Literal := Literal + ASource[Position];
      Inc(Position);
      Continue;
    end;

    var Bar: Integer;
    var Closing := ClosingOf(ASource, Position, Bar);
    if Closing = 0 then
      raise EReportExpression.CreateFmt(SRes(@SReportExprBracket), [ASource]);

    if Literal <> '' then
    begin
      SetLength(FParts, Length(FParts) + 1);
      FParts[High(FParts)].Text := Literal;
      Literal := '';
    end;

    var SourceEnd := if Bar > 0 then Bar else Closing;
    var Source := Copy(ASource, Position + Opening, SourceEnd - Position - Opening);
    if (Opening = 2) and IsSpacedName(Trim(Source)) then
      Source := '{' + Trim(Source) + '}';
    var Expression := TReportExpression.Create(Source);
    SetLength(FParts, Length(FParts) + 1);
    FParts[High(FParts)].Expression := Expression;
    if Bar > 0 then
      FParts[High(FParts)].Format := Copy(ASource, Bar + 1, Closing - Bar - 1);
    // {{ price | #,##0 }}: the blanks are for the eye
    if Opening = 2 then
      FParts[High(FParts)].Format := Trim(FParts[High(FParts)].Format);
    Position := Closing + Opening;
  end;

  if Literal <> '' then
  begin
    SetLength(FParts, Length(FParts) + 1);
    FParts[High(FParts)].Text := Literal;
  end;
end;

destructor TReportTextTemplate.Destroy;
begin
  for var Part in FParts do
    Part.Expression.Free;
  inherited;
end;

function TReportTextTemplate.Evaluate(AScope: TReportScope; const AFormat: string): string;
begin
  Result := '';
  for var Part in FParts do
    if Part.Expression = nil then
      Result := Result + Part.Text
    else
      Result := Result + FormatReportValue(Part.Expression.Evaluate(AScope),
        if Part.Format <> '' then Part.Format else AFormat);
end;

function TReportTextTemplate.IsSingleExpression: Boolean;
begin
  Result := (Length(FParts) = 1) and (FParts[0].Expression <> nil);
end;
{$ENDREGION}

var
  ReportingExpressionsResStrings: array[0..8] of TResStringItem;

initialization
  ReportingExpressionsResStrings[0].Res := @SReportExprUnexpected; ReportingExpressionsResStrings[0].Name := 'SReportExprUnexpected';
  ReportingExpressionsResStrings[1].Res := @SReportExprEnd; ReportingExpressionsResStrings[1].Name := 'SReportExprEnd';
  ReportingExpressionsResStrings[2].Res := @SReportExprUnknownName; ReportingExpressionsResStrings[2].Name := 'SReportExprUnknownName';
  ReportingExpressionsResStrings[3].Res := @SReportExprUnknownFunction; ReportingExpressionsResStrings[3].Name := 'SReportExprUnknownFunction';
  ReportingExpressionsResStrings[4].Res := @SReportExprArguments; ReportingExpressionsResStrings[4].Name := 'SReportExprArguments';
  ReportingExpressionsResStrings[5].Res := @SReportExprAggregate; ReportingExpressionsResStrings[5].Name := 'SReportExprAggregate';
  ReportingExpressionsResStrings[6].Res := @SReportExprNotNumber; ReportingExpressionsResStrings[6].Name := 'SReportExprNotNumber';
  ReportingExpressionsResStrings[7].Res := @SReportExprBracket; ReportingExpressionsResStrings[7].Name := 'SReportExprBracket';
  ReportingExpressionsResStrings[8].Res := @SReportExprNoScript; ReportingExpressionsResStrings[8].Name := 'SReportExprNoScript';
  RegisterLangStrings('Reporting.Expressions', ReportingExpressionsResStrings);

finalization
  UnregisterLangStrings(ReportingExpressionsResStrings);
  FreeAndNil(Functions);
  FreeAndNil(Described);

end.
