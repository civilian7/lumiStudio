unit ObjectJsonTests;

{ System.ObjectJson, kind by kind and rule by rule. The sample classes are below; the object with 200 properties
  is WideSample's. The timing test writes what it measured to bench.txt beside the program. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Math,
  System.TypInfo,
  System.Json,
  System.JsonHelpers,
  System.JsonMapper,
  System.ObjectJson,
  fpcunit,
  testregistry,
  TestChk,
  MoneySamples,
  WideSample;
{$ENDREGION}

type
  TShapeKind = (skCircle, skSquare, skTriangle);
  TMark = (mkBold, mkItalic, mkUnderline);
  TMarks = set of TMark;

  TPriceRow = record
    Price: Currency;
  end;

  { a nested object }
  TSpot = class(TPersistent)
  private
    FX, FY: Integer;
    FTag: string;
  published
    property X: Integer read FX write FX default 0;
    property Y: Integer read FY write FY default 0;
    property Tag: string read FTag write FTag;
  end;

  { a collection's item }
  TLineItem = class(TCollectionItem)
  private
    FCaption: string;
    FWeight: Double;
    FShape: TShapeKind;
    FSpot: TSpot;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
  published
    property Caption: string read FCaption write FCaption;
    property Weight: Double read FWeight write FWeight;
    property Shape: TShapeKind read FShape write FShape default skCircle;
    property Spot: TSpot read FSpot;
  end;

  TSample = class(TComponent)
  private
    FCount: Integer;
    FBig: Int64;
    FHuge: QWord;
    FSmall: Byte;
    FRatio: Double;
    FThin: Single;
    FPrice: Currency;
    FEnabled: Boolean;
    FTitle: string;
    FLetter: Char;
    FShape: TShapeKind;
    FMarks: TMarks;
    FMoment: TDateTime;
    FDay: TDate;
    FHour: TTime;
    FOrigin: TSpot;
    FLines: TStrings;
    FItems: TCollection;
    FBuddy: TComponent;
    FOnChange: TNotifyEvent;
    FLowest, FHighest, FPosition: Integer;
    FGuarded: Integer;
    FFixed: Integer;
    FScratch: string;
    FToken: string;
    FUrl: string;
    FAnything: Variant;
    FLeft, FTop: Integer;
    FKeptAway: Integer;
    procedure SetPosition(AValue: Integer);
    procedure SetHighest(AValue: Integer);
    procedure SetGuarded(AValue: Integer);
    procedure SetLines(AValue: TStrings);
  public
    { how many times a setter ran }
    PositionWrites: Integer;
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  published
    property Count: Integer read FCount write FCount default 5;
    property Big: Int64 read FBig write FBig;
    property Huge: QWord read FHuge write FHuge;
    property Small: Byte read FSmall write FSmall default 0;
    property Ratio: Double read FRatio write FRatio;
    property Thin: Single read FThin write FThin;
    property Price: Currency read FPrice write FPrice;
    property Enabled: Boolean read FEnabled write FEnabled default True;
    property Title: string read FTitle write FTitle;
    property Letter: Char read FLetter write FLetter;
    property Shape: TShapeKind read FShape write FShape default skCircle;
    property Marks: TMarks read FMarks write FMarks default [];
    property Moment: TDateTime read FMoment write FMoment;
    property Day: TDate read FDay write FDay;
    property Hour: TTime read FHour write FHour;
    property Origin: TSpot read FOrigin;
    property Lines: TStrings read FLines write SetLines;
    property Items: TCollection read FItems;
    property Buddy: TComponent read FBuddy write FBuddy;
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
    { Position stays between Lowest and Highest }
    property Lowest: Integer read FLowest write FLowest default 0;
    property Position: Integer read FPosition write SetPosition default 0;
    property Highest: Integer read FHighest write SetHighest default 100;
    { raises above 10 }
    property Guarded: Integer read FGuarded write SetGuarded default 0;
    property Fixed: Integer read FFixed;
    [Transient]
    property Scratch: string read FScratch write FScratch;
    [Secret]
    property Token: string read FToken write FToken;
    [Persistent('server_url')]
    property Url: string read FUrl write FUrl;
    property Anything: Variant read FAnything write FAnything;
    property Left: Integer read FLeft write FLeft default 0;
    property Top: Integer read FTop write FTop default 0;
    property KeptAway: Integer read FKeptAway write FKeptAway stored False;
  end;

  { keys of its own beside the published ones }
  TTagged = class(TComponent, IJsonExtras)
  private
    FCaption: string;
    FTags: TStringList;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure SaveJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions);
    procedure ApplyJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions; var AProblems: TJsonProblems;
      var AHandledKeys: TArray<string>);
    property Tags: TStringList read FTags;
  published
    property Caption: string read FCaption write FCaption;
  end;

  {$M+}
  { counted by reference and held by none: asking it for its interface must not free it }
  TCounted = class(TInterfacedObject, IJsonExtras)
  private
    FLevel: Integer;
  public
    destructor Destroy; override;
    procedure SaveJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions);
    procedure ApplyJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions; var AProblems: TJsonProblems;
      var AHandledKeys: TArray<string>);
  published
    property Level: Integer read FLevel write FLevel;
  end;
  {$M-}

  { an object in an object in an object }
  TNode = class(TPersistent)
  private
    FChild: TNode;
    FDepth: Integer;
  public
    destructor Destroy; override;
    procedure Grow(ALevels: Integer);
  published
    property Depth: Integer read FDepth write FDepth;
    property Child: TNode read FChild;
  end;

  TObjectJsonTests = class(TTestCase)
  private
    function Filled(AOwner: TComponent): TSample;
    function ProblemCodes(const AProblems: TJsonProblems): string;
    function Applied(AObject: TObject; const AJsonText: string; AOptions: TObjectJsonOptions = []): TJsonProblems;
  published
    procedure Values_ThereAndBack;
    procedure Values_AsTheyAreWritten;
    procedure Numbers_AtTheirLimits;
    procedure Money_ThereAndBack;
    procedure Money_InJson;
    procedure Apply_SetsOnlyWhatIsGiven;
    procedure Problems_EachCode;
    procedure Enum_WithoutItsPrefix;
    procedure Set_BothForms;
    procedure Dates_Iso;
    procedure Strings_ArrayOrText;
    procedure Collection_IsReplaced;
    procedure Reference_ByName;
    procedure Order_TriedAgainAtTheEnd;
    procedure CheckOnly_SetsNothing;
    procedure Defaults_AreLeftOut;
    procedure Layout_IsLeftOut;
    procedure Attributes_AreKept;
    procedure Alias_ReadsAnOldKey;
    procedure Extras_OwnKeys;
    procedure Extras_CountedObjectStays;
    procedure UpdateScope_OnceAroundApply;
    procedure Depth_IsLimited;
    procedure Cache_IsCleared;
    procedure Schema_ListsTheKeys;
    procedure Converter_Registered;
    procedure Property_OneAtATime;
    procedure Threads_ShareTheCache;
    procedure Apply_TimeIsLinear;
  end;

implementation

var
  ScopeBegins, ScopeEnds: Integer;
  CountedFreed: Integer;

procedure SampleBegin(AObject: TObject);
begin
  ScopeBegins += 1;
end;

procedure SampleEnd(AObject: TObject);
begin
  ScopeEnds += 1;
end;

{ ---- the samples ---- }

constructor TLineItem.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);
  FSpot := TSpot.Create;
end;

destructor TLineItem.Destroy;
begin
  FSpot.Free;
  inherited Destroy;
end;

constructor TSample.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FCount := 5;
  FEnabled := True;
  FHighest := 100;
  FOrigin := TSpot.Create;
  FLines := TStringList.Create;
  FItems := TCollection.Create(TLineItem);
end;

destructor TSample.Destroy;
begin
  FItems.Free;
  FLines.Free;
  FOrigin.Free;
  inherited Destroy;
end;

procedure TSample.SetPosition(AValue: Integer);
begin
  PositionWrites += 1;
  FPosition := EnsureRange(AValue, FLowest, FHighest);
end;

procedure TSample.SetHighest(AValue: Integer);
begin
  FHighest := AValue;
  FPosition := EnsureRange(FPosition, FLowest, FHighest);
end;

procedure TSample.SetGuarded(AValue: Integer);
begin
  if AValue > 10 then
    raise EArgumentException.Create('Guarded is at most 10');
  FGuarded := AValue;
end;

procedure TSample.SetLines(AValue: TStrings);
begin
  FLines.Assign(AValue);
end;

constructor TTagged.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  FTags := TStringList.Create;
end;

destructor TTagged.Destroy;
begin
  FTags.Free;
  inherited Destroy;
end;

procedure TTagged.SaveJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions);
begin
  if (FTags.Count = 0) and (ojSkipDefaults in AOptions) then
    Exit;
  var Tags := AJson.A['tags'];
  for var I := 0 to FTags.Count - 1 do
    Tags.Add(FTags[I]);
end;

procedure TTagged.ApplyJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions; var AProblems: TJsonProblems;
  var AHandledKeys: TArray<string>);
var
  Problem: TJsonProblem;
begin
  if not AJson.Contains('tags') then
    Exit;
  AHandledKeys := AHandledKeys + ['tags'];
  if AJson.Types['tags'] <> jdtArray then
  begin
    Problem.Path := 'tags';
    Problem.Code := jpBadValue;
    Problem.Text := 'an array was expected';
    Problem.Expected := 'an array';
    AProblems := AProblems + [Problem];
    Exit;
  end;
  if ojCheckOnly in AOptions then
    Exit;
  FTags.Clear;
  var Tags := AJson.A['tags'];
  for var I := 0 to Tags.Count - 1 do
    FTags.Add(Tags.S[I]);
end;

destructor TCounted.Destroy;
begin
  CountedFreed += 1;
  inherited Destroy;
end;

procedure TCounted.SaveJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions);
begin
  AJson.S['note'] := 'counted';
end;

procedure TCounted.ApplyJsonExtras(AJson: TJsonObject; AOptions: TObjectJsonOptions; var AProblems: TJsonProblems;
  var AHandledKeys: TArray<string>);
begin
  AHandledKeys := AHandledKeys + ['note'];
end;

destructor TNode.Destroy;
begin
  FChild.Free;
  inherited Destroy;
end;

procedure TNode.Grow(ALevels: Integer);
begin
  if ALevels <= 0 then
    Exit;
  FChild := TNode.Create;
  FChild.FDepth := FDepth + 1;
  FChild.Grow(ALevels - 1);
end;

{ ---- helpers ---- }

function TObjectJsonTests.Filled(AOwner: TComponent): TSample;
begin
  Result := TSample.Create(AOwner);
  Result.Count := 42;
  Result.Big := 9007199254740993;
  Result.Huge := 12345678901234567890;
  Result.Small := 200;
  { 0.1 + 0.2 in Doubles: the sum of the constants has 80 bits where Extended has them }
  Result.Ratio := 0.30000000000000004;
  Result.Thin := 0.1;
  Result.Price := 1234.5678;
  Result.Enabled := False;
  Result.Title := '제목 "quoted" \ ' + #9 + 'tab';
  Result.Letter := 'Z';
  Result.Shape := skTriangle;
  Result.Marks := [mkBold, mkUnderline];
  Result.Moment := EncodeDate(2026, 12, 25) + EncodeTime(9, 30, 15, 250);
  Result.Day := EncodeDate(1999, 1, 2);
  Result.Hour := EncodeTime(23, 59, 58, 0);
  Result.Origin.X := 7;
  Result.Origin.Y := -8;
  Result.Origin.Tag := 'spot';
  Result.Lines.Add('first');
  Result.Lines.Add('');
  Result.Lines.Add('third, with a comma');
  var Line := TLineItem(Result.Items.Add);
  Line.Caption := 'one';
  Line.Weight := 1.25;
  Line.Shape := skSquare;
  Line.Spot.X := 3;
  Line := TLineItem(Result.Items.Add);
  Line.Caption := 'two';
  Result.Lowest := 10;
  Result.Highest := 500;
  Result.Position := 250;
  Result.Guarded := 4;
  Result.Url := 'https://example.test';
  Result.Token := 'hidden';
  Result.Scratch := 'never';
end;

function TObjectJsonTests.ProblemCodes(const AProblems: TJsonProblems): string;
begin
  Result := '';
  for var I := 0 to System.High(AProblems) do
  begin
    if Result <> '' then
      Result := Result + ' ';
    Result := Result + AProblems[I].Path + ':' + AProblems[I].Code;
  end;
end;

function TObjectJsonTests.Applied(AObject: TObject; const AJsonText: string; AOptions: TObjectJsonOptions): TJsonProblems;
begin
  var Json := autofree ParseJsonObject(AJsonText);
  Result := TObjectJson.Apply(AObject, Json, AOptions);
end;

{ ---- the tests ---- }

procedure TObjectJsonTests.Values_ThereAndBack;
begin
  var Owner := autofree TComponent.Create(nil);
  var Source := Filled(Owner);
  var First := autofree TObjectJson.Save(Source, []);
  var Target := TSample.Create(Owner);
  { through text, as a file or a tool would pass it }
  var Parsed := autofree ParseJsonObject(First.ToJSON(False));
  var Problems := TObjectJson.Apply(Target, Parsed);
  Chk.AreEqual('', ProblemCodes(Problems), 'no problems');
  var Second := autofree TObjectJson.Save(Target, []);
  Chk.AreEqual(First.ToJSON(True), Second.ToJSON(True), 'the same JSON again');

  Chk.AreEqual(42, Target.Count);
  Chk.AreEqual(Int64(9007199254740993), Target.Big, 'an Int64 a Double cannot hold');
  Chk.IsTrue(Target.Huge = QWord(12345678901234567890), 'a QWord above Int64');
  Chk.AreEqual(200, Target.Small);
  Chk.IsTrue(Target.Ratio = Source.Ratio, 'a Double bit for bit');
  Chk.IsTrue(Target.Thin = Source.Thin, 'a Single bit for bit');
  Chk.IsTrue(Target.Price = Source.Price, 'a Currency');
  Chk.AreEqual(False, Target.Enabled);
  Chk.AreEqual(Source.Title, Target.Title);
  Chk.IsTrue(Target.Letter = 'Z', 'a Char');
  Chk.IsTrue(Target.Shape = skTriangle, 'an enumeration');
  Chk.IsTrue(Target.Marks = [mkBold, mkUnderline], 'a set');
  Chk.IsTrue(Target.Moment = Source.Moment, 'a TDateTime to the millisecond');
  Chk.IsTrue(Target.Day = Source.Day, 'a TDate');
  Chk.IsTrue(Abs(Target.Hour - Source.Hour) < 1 / MSecsPerDay, 'a TTime');
  Chk.AreEqual(7, Target.Origin.X);
  Chk.AreEqual(-8, Target.Origin.Y);
  Chk.AreEqual('spot', Target.Origin.Tag);
  Chk.AreEqual(Source.Lines.Text, Target.Lines.Text);
  Chk.AreEqual(2, Target.Items.Count);
  Chk.AreEqual('one', TLineItem(Target.Items.Items[0]).Caption);
  Chk.IsTrue(TLineItem(Target.Items.Items[0]).Shape = skSquare, 'an item''s enumeration');
  Chk.AreEqual(3, TLineItem(Target.Items.Items[0]).Spot.X, 'an object inside an item');
  Chk.AreEqual(250, Target.Position);
  Chk.AreEqual('https://example.test', Target.Url);
  Chk.AreEqual('', Target.Token, 'a secret is not written');
  Chk.AreEqual('', Target.Scratch, 'a transient property is not written');
end;

procedure TObjectJsonTests.Values_AsTheyAreWritten;
begin
  var Owner := autofree TComponent.Create(nil);
  var Source := Filled(Owner);
  var Json := autofree TObjectJson.Save(Source, []);
  Chk.AreEqual('skTriangle', Json.S['Shape'], 'an enumeration by its identifier');
  Chk.IsTrue(Json.Types['Marks'] = jdtArray, 'a set is an array');
  Chk.AreEqual('["mkBold","mkUnderline"]', Json.A['Marks'].ToJSON(True));
  Chk.AreEqual('2026-12-25T09:30:15.250', Json.S['Moment']);
  Chk.AreEqual('1999-01-02', Json.S['Day']);
  Chk.AreEqual('23:59:58', Json.S['Hour']);
  Chk.AreEqual('Z', Json.S['Letter']);
  Chk.IsTrue(Json.Types['Enabled'] = jdtBool, 'a Boolean');
  Chk.IsTrue(Json.Types['Origin'] = jdtObject, 'a nested object');
  Chk.IsTrue(Json.Types['Lines'] = jdtArray, 'strings are an array');
  Chk.AreEqual(3, Json.A['Lines'].Count);
  Chk.IsTrue(Json.Types['Items'] = jdtArray, 'a collection is an array');
  Chk.IsTrue(Json.Contains('server_url'), 'the key of [Persistent]');
  Chk.IsFalse(Json.Contains('Url'), 'not the property''s name');
  Chk.IsFalse(Json.Contains('OnChange'), 'no events');
  Chk.IsFalse(Json.Contains('Anything'), 'no variants');
  Chk.IsFalse(Json.Contains('Fixed'), 'nothing that cannot be set');
  Chk.IsFalse(Json.Contains('Name'), 'not a component''s name');
  Chk.IsFalse(Json.Contains('Token'), 'no secrets');
  Chk.IsFalse(Json.Contains('Scratch'), 'no transient properties');
  { a Single is written as short as it reads back: 0.1, not 0.100000001490116 }
  Chk.Contains(Json.ToJSON(True), '"Thin":0.1,', 'the shortest number for a Single');
  Chk.Contains(Json.ToJSON(True), '"Ratio":0.30000000000000004', 'every digit of a Double');
  var WithSecrets := autofree TObjectJson.Save(Source, [ojIncludeSecrets]);
  Chk.AreEqual('hidden', WithSecrets.S['Token'], 'secrets when asked');
end;

procedure TObjectJsonTests.Money_ThereAndBack;
begin
  var Source := autofree TSample.Create(nil);
  var Target := autofree TSample.Create(nil);
  for var Text in MoneyTexts do
  begin
    var Raw := RawOf(MoneyOf(Text));
    Source.Price := MoneyOf(Text);
    var Json := autofree TObjectJson.Save(Source, []);
    var Parsed := autofree ParseJsonObject(Json.ToJSON(True));
    Chk.AreEqual('', ProblemCodes(TObjectJson.Apply(Target, Parsed)), Text);
    Chk.AreEqual(Raw, RawOf(Target.Price), 'saved ' + Text);

    { as a server writes it: a number, or a text }
    Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Price":' + Text + '}')), Text);
    Chk.AreEqual(Raw, RawOf(Target.Price), 'a number ' + Text);
    Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Price":"' + Text + '"}')), Text);
    Chk.AreEqual(Raw, RawOf(Target.Price), 'a text ' + Text);

    { the mapper of plain records, and pairs built in code; read back from the text }
    var Row: TPriceRow;
    Row.Price := MoneyOf(Text);
    Row := TJsonMapper.FromJson<TPriceRow>(TJsonMapper.ToJsonString<TPriceRow>(Row));
    Chk.AreEqual(Raw, RawOf(Row.Price), 'mapped ' + Text);
    Row := TJsonMapper.FromJson<TPriceRow>('{"Price":' + Text + '}');
    Chk.AreEqual(Raw, RawOf(Row.Price), 'mapped from a number ' + Text);
    var Built := autofree TJsonHelper.NewObject(['Price', MoneyOf(Text)]);
    Row := TJsonMapper.FromJson<TPriceRow>(Built.ToJSON(True));
    Chk.AreEqual(Raw, RawOf(Row.Price), 'built ' + Text);
  end;

  Chk.AreEqual('Price:badValue', ProblemCodes(Applied(Target, '{"Price":922337203685478}')));
  Chk.AreEqual('Price:badValue', ProblemCodes(Applied(Target, '{"Price":-1e20}')));
end;

procedure TObjectJsonTests.Money_InJson;
begin
  for var Text in MoneyTexts do
  begin
    var Raw := RawOf(MoneyOf(Text));
    var Written := autofree TJsonObject.Create;
    Written.C['Price'] := MoneyOf(Text);
    Written.A['List'].AddCurrency(MoneyOf(Text));
    Chk.AreEqual(Raw, RawOf(Written.C['Price']), 'set ' + Text);
    Chk.IsTrue(Written.Types['Price'] = jdtFloat, 'a number like any other ' + Text);

    var Read := autofree ParseJsonObject(Written.ToJSON(True));
    Chk.AreEqual(Raw, RawOf(Read.C['Price']), 'read ' + Written.ToJSON(True));
    Chk.AreEqual(Raw, RawOf(Read.A['List'].C[0]), 'an item ' + Text);
    Chk.IsTrue(Read.F['Price'] = StrToFloat(Text, TFormatSettings.Invariant), 'as a Double ' + Text);

    { a copy, and the text of an untouched number }
    var Source := '{"Price":' + Text + '}';
    var Plain := autofree ParseJsonObject(Source);
    Chk.AreEqual(Raw, RawOf(Plain.C['Price']), Source);
    Chk.AreEqual(Source, Plain.ToJSON(True), 'the same digits');
    var Copied := autofree TJsonObject.Create;
    Copied.Assign(Plain);
    Chk.AreEqual(Source, Copied.ToJSON(True), 'a copy');
    var Bytes := autofree TJsonBaseObject.Parse(TEncoding.UTF8.GetBytes(Source)) as TJsonObject;
    Chk.AreEqual(Raw, RawOf(Bytes.C['Price']), 'from UTF-8 ' + Source);
  end;

  { what is no amount stays the Double it was }
  var Other := autofree ParseJsonObject('{"a":1500,"b":0.1,"c":123456789012345.123456,"d":1e300,"e":922337203685478}');
  Chk.IsTrue(Other.Types['a'] = jdtInt, 'a whole number');
  Chk.IsTrue(Other.F['c'] = Double(123456789012345.123456), 'more than four decimals');
  Chk.IsTrue(Other.F['d'] = Double(1e300), 'a large number');
  for var Key in ['d', 'e'] do
  begin
    var Raised := False;
    try
      Other.C[Key];
    except
      on EConvertError do
        Raised := True;
    end;
    Chk.IsTrue(Raised, 'out of range is refused: ' + Key);
  end;
end;

procedure TObjectJsonTests.Numbers_AtTheirLimits;
begin
  var Source := autofree TSample.Create(nil);
  var Target := autofree TSample.Create(nil);
  Source.Big := System.Low(Int64);
  Source.Huge := System.High(QWord);
  Source.Ratio := 4.9406564584124654e-324;
  Source.Thin := 3.4028234e38;
  Source.Price := 922337203685477.5807;
  Source.Count := System.Low(Integer);
  var Json := autofree TObjectJson.Save(Source, []);
  var Parsed := autofree ParseJsonObject(Json.ToJSON(True));
  Chk.AreEqual('', ProblemCodes(TObjectJson.Apply(Target, Parsed)), Json.ToJSON(True));
  Chk.IsTrue(Target.Big = System.Low(Int64), 'the lowest Int64');
  Chk.IsTrue(Target.Huge = System.High(QWord), 'the highest QWord');
  Chk.IsTrue(Target.Ratio = Source.Ratio, 'the smallest Double');
  Chk.IsTrue(Target.Thin = Source.Thin, 'the largest Single');
  Chk.IsTrue(Target.Price = Source.Price, 'the largest Currency: ' + CurrToStr(Target.Price));
  Chk.AreEqual(System.Low(Integer), Target.Count);

  Source.Ratio := NaN;
  Source.Thin := Infinity;
  var Odd := autofree TObjectJson.Save(Source, []);
  var OddParsed := autofree ParseJsonObject(Odd.ToJSON(True));
  Chk.AreEqual('', ProblemCodes(TObjectJson.Apply(Target, OddParsed)), 'NaN and Infinity');
  Chk.IsTrue(IsNan(Target.Ratio), 'NaN');
  Chk.IsTrue(IsInfinite(Target.Thin), 'Infinity');

  { what does not fit the type is not cut to fit }
  Chk.AreEqual('Small:badValue', ProblemCodes(Applied(Target, '{"Small":300}')));
  Chk.AreEqual('Count:badValue', ProblemCodes(Applied(Target, '{"Count":3000000000}')));
  Chk.AreEqual('Count:badValue', ProblemCodes(Applied(Target, '{"Count":1.5}')));
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Count":1e3}')), 'a whole number, however written');
  Chk.AreEqual(1000, Target.Count);
end;

procedure TObjectJsonTests.Apply_SetsOnlyWhatIsGiven;
begin
  var Owner := autofree TComponent.Create(nil);
  var Target := Filled(Owner);
  var Problems := Applied(Target, '{"count":7,"TITLE":"new","Origin":{"y":99},"$version":3}');
  Chk.AreEqual('', ProblemCodes(Problems), 'keys in any case; $version passed over');
  Chk.AreEqual(7, Target.Count);
  Chk.AreEqual('new', Target.Title);
  Chk.AreEqual(99, Target.Origin.Y);
  Chk.AreEqual(7, Target.Origin.X, 'the rest of the nested object stays');
  Chk.IsTrue(Target.Shape = skTriangle, 'what was not given stays');
  Chk.AreEqual(2, Target.Items.Count, 'the collection stays');
  Chk.AreEqual(3, Target.Lines.Count, 'the strings stay');
end;

procedure TObjectJsonTests.Problems_EachCode;
begin
  var Owner := autofree TComponent.Create(nil);
  var Target := TSample.Create(Owner);
  var Problems := Applied(Target,
    '{"Cuont":1,"Shape":"hexagon","Fixed":3,"Guarded":50,"Buddy":"Nobody","Enabled":1,"Title":5,"Ratio":"x",' +
    '"Origin":7,"Scratch":"t","Token":"s","OnChange":"x","Anything":1,"Count":9}');
  Chk.AreEqual('Shape:badValue Fixed:readOnly Buddy:noComponent Enabled:badValue Title:badValue Ratio:badValue ' +
    'Origin:badValue OnChange:badValue Anything:badValue Guarded:setterError Cuont:unknownKey Scratch:unknownKey ' +
    'Token:unknownKey', ProblemCodes(Problems));
  Chk.AreEqual(9, Target.Count, 'what came after the failures is set');
  for var I := 0 to System.High(Problems) do
  begin
    var Problem := Problems[I];
    if Problem.Path = 'Shape' then
    begin
      Chk.AreEqual('one of skCircle, skSquare, skTriangle', Problem.Expected);
      Chk.AreEqual('one of skCircle, skSquare, skTriangle was expected, not "hexagon"', Problem.Text);
    end
    else if Problem.Path = 'Cuont' then
      Chk.AreEqual('Count', Problem.Expected, 'the nearest key')
    else if Problem.Path = 'Guarded' then
      Chk.Contains(Problem.Text, 'Guarded is at most 10', 'the setter''s own message')
    else if Problem.Path = 'Enabled' then
      Chk.AreEqual('true or false', Problem.Expected)
    else if Problem.Path = 'Ratio' then
      Chk.AreEqual('a number', Problem.Expected);
  end;
  { a path inside a collection }
  Problems := Applied(Target, '{"Items":[{"Caption":"a"},{"Weight":"heavy","Spot":{"Z":1}},5]}');
  Chk.AreEqual('Items[1].Weight:badValue Items[1].Spot.Z:unknownKey Items[2]:badValue', ProblemCodes(Problems));
  Chk.AreEqual(2, Target.Items.Count, 'the items that are objects are made');
end;

procedure TObjectJsonTests.Enum_WithoutItsPrefix;
begin
  var Target := autofree TSample.Create(nil);
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Shape":"square"}')));
  Chk.IsTrue(Target.Shape = skSquare, 'without the prefix');
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Shape":"TRIANGLE"}')));
  Chk.IsTrue(Target.Shape = skTriangle, 'in any case');
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Shape":"SKCIRCLE"}')));
  Chk.IsTrue(Target.Shape = skCircle, 'the identifier in any case');
  Chk.AreEqual('Shape:badValue', ProblemCodes(Applied(Target, '{"Shape":1}')), 'not by number');
  Chk.AreEqual('Shape:badValue', ProblemCodes(Applied(Target, '{"Shape":"sk"}')), 'not the prefix alone');
  var Json := autofree TObjectJson.Save(Target, []);
  Chk.AreEqual('skCircle', Json.S['Shape'], 'written whole');
end;

procedure TObjectJsonTests.Set_BothForms;
begin
  var Target := autofree TSample.Create(nil);
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Marks":["mkItalic","bold"]}')));
  Chk.IsTrue(Target.Marks = [mkBold, mkItalic], 'an array of names');
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Marks":"[mkUnderline, mkBold]"}')));
  Chk.IsTrue(Target.Marks = [mkBold, mkUnderline], 'the older string');
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Marks":[]}')));
  Chk.IsTrue(Target.Marks = [], 'an empty array');
  Target.Marks := [mkItalic];
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Marks":"[]"}')));
  Chk.IsTrue(Target.Marks = [], 'an empty string set');
  var Problems := Applied(Target, '{"Marks":["mkBold","mkHeavy"]}');
  Chk.AreEqual('Marks:badValue', ProblemCodes(Problems));
  Chk.AreEqual('an array of mkBold, mkItalic, mkUnderline', Problems[0].Expected);
  Chk.IsTrue(Target.Marks = [], 'a set with a wrong member is not set in part');
end;

procedure TObjectJsonTests.Dates_Iso;
begin
  var Target := autofree TSample.Create(nil);
  Chk.AreEqual('', ProblemCodes(Applied(Target,
    '{"Moment":"2024-02-29 13:05","Day":"2024-02-29T23:00:00","Hour":"07:08"}')));
  Chk.IsTrue(Target.Moment = EncodeDate(2024, 2, 29) + EncodeTime(13, 5, 0, 0), 'a space, no seconds');
  Chk.IsTrue(Target.Day = EncodeDate(2024, 2, 29), 'a date takes the day of a date and time');
  Chk.IsTrue(Abs(Target.Hour - EncodeTime(7, 8, 0, 0)) < 1 / MSecsPerDay, 'a time');
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Moment":"2024-03-01T00:00:00Z"}')));
  Chk.IsTrue(Target.Moment = UniversalTimeToLocal(EncodeDate(2024, 3, 1)), 'Z is universal time');
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Moment":45000.5}')), 'the number older files have');
  Chk.IsTrue(Target.Moment = 45000.5, 'a number as it is');
  Chk.AreEqual('Moment:badValue Day:badValue Hour:badValue', ProblemCodes(Applied(Target,
    '{"Moment":"yesterday","Day":"2024-02-30","Hour":"25:00"}')));
end;

procedure TObjectJsonTests.Strings_ArrayOrText;
begin
  var Target := autofree TSample.Create(nil);
  Target.Lines.Add('old');
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Lines":["a","b"]}')));
  Chk.AreEqual(2, Target.Lines.Count, 'the array replaces the lines');
  Chk.AreEqual('b', Target.Lines[1]);
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Lines":"x\ny\nz"}')));
  Chk.AreEqual(3, Target.Lines.Count, 'one string is the text');
  Chk.AreEqual('Lines[1]:badValue', ProblemCodes(Applied(Target, '{"Lines":["a",2]}')));
  Chk.AreEqual(3, Target.Lines.Count, 'a wrong array changes nothing');
  Chk.AreEqual('Lines:badValue', ProblemCodes(Applied(Target, '{"Lines":7}')));
end;

procedure TObjectJsonTests.Collection_IsReplaced;
begin
  var Owner := autofree TComponent.Create(nil);
  var Target := Filled(Owner);
  Chk.AreEqual('', ProblemCodes(Applied(Target,
    '{"Items":[{"Caption":"x","Shape":"triangle"},{"Caption":"y","Spot":{"X":5}},{}]}')));
  Chk.AreEqual(3, Target.Items.Count, 'the array is the whole collection');
  Chk.AreEqual('x', TLineItem(Target.Items.Items[0]).Caption);
  Chk.IsTrue(TLineItem(Target.Items.Items[0]).Shape = skTriangle, 'an item''s value');
  Chk.AreEqual(5, TLineItem(Target.Items.Items[1]).Spot.X);
  Chk.AreEqual('', TLineItem(Target.Items.Items[2]).Caption, 'an empty object is a new item');
  Chk.IsTrue(Target.Items.Items[0] is TLineItem, 'the class is the collection''s');
  { a class named in the JSON makes nothing }
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Items":[{"$class":"TStringList"}]}')), 'a reserved key is passed over');
  Chk.AreEqual('Items[0].class:unknownKey', ProblemCodes(Applied(Target, '{"Items":[{"class":"TForm"}]}')));
  Chk.IsTrue(Target.Items.Items[0].ClassType = TLineItem, 'still the collection''s class');
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Items":[]}')));
  Chk.AreEqual(0, Target.Items.Count, 'an empty array empties it');
  Chk.AreEqual('Items:badValue', ProblemCodes(Applied(Target, '{"Items":{"Caption":"x"}}')));
end;

procedure TObjectJsonTests.Reference_ByName;
begin
  var Owner := autofree TComponent.Create(nil);
  var Target := TSample.Create(Owner);
  Target.Name := 'Target';
  var Friend := TSample.Create(Owner);
  Friend.Name := 'Friend';
  var Stranger := autofree TSample.Create(nil);
  Stranger.Name := 'Stranger';

  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Buddy":"friend"}')));
  Chk.IsTrue(Target.Buddy = Friend, 'found by name under the same owner');
  var Json := autofree TObjectJson.Save(Target, []);
  Chk.AreEqual('Friend', Json.S['Buddy'], 'written as its name');
  Chk.AreEqual('Buddy:noComponent', ProblemCodes(Applied(Target, '{"Buddy":"Stranger"}')));
  Chk.IsTrue(Target.Buddy = Friend, 'one of another owner is not found, and the old one stays');
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Buddy":null}')));
  Chk.IsTrue(Target.Buddy = nil, 'null is nil');
  var Empty := autofree TObjectJson.Save(Target, []);
  Chk.IsTrue(Empty.Contains('Buddy') and Empty.IsNull('Buddy'), 'nil is written as null');
  Chk.AreEqual('Buddy:badValue', ProblemCodes(Applied(Target, '{"Buddy":{"Count":1}}')), 'never made from JSON');
  { a reference to a component of another owner cannot be found again: it is not written }
  Target.Buddy := Stranger;
  var Foreign := autofree TObjectJson.Save(Target, []);
  Chk.IsFalse(Foreign.Contains('Buddy'), 'one of another owner is not written');
  Target.Buddy := nil;
end;

procedure TObjectJsonTests.Order_TriedAgainAtTheEnd;
begin
  var Target := autofree TSample.Create(nil);
  { Position is cut to Highest (100) when it is set, and Highest comes after it }
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Position":250,"Highest":500}')));
  Chk.AreEqual(250, Target.Position, 'set again after Highest');
  Chk.AreEqual(2, Target.PositionWrites, 'tried once more, not more often');
  { what its setter refuses is a problem only after the second try }
  Target.PositionWrites := 0;
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Position":9999}')), 'a setter may keep another value');
  Chk.AreEqual(500, Target.Position);
  Chk.AreEqual(2, Target.PositionWrites);
  var Problems := Applied(Target, '{"Guarded":11,"Count":1}');
  Chk.AreEqual('Guarded:setterError', ProblemCodes(Problems), 'reported once');
end;

procedure TObjectJsonTests.CheckOnly_SetsNothing;
begin
  var Owner := autofree TComponent.Create(nil);
  var Target := Filled(Owner);
  var Before := autofree TObjectJson.Save(Target, [ojIncludeSecrets]);
  ScopeBegins := 0;
  TObjectJson.RegisterUpdateScope(TSample, SampleBegin, SampleEnd);
  try
    var Problems := Applied(Target,
      '{"Count":1,"Title":"changed","Shape":"square","Marks":[],"Lines":["x"],"Items":[{"Caption":"q","Weigth":1}],' +
      '"Origin":{"X":1,"W":2},"Buddy":"Nobody","Nope":1,"Enabled":"yes","Fixed":1,"Guarded":99}', [ojCheckOnly]);
    Chk.AreEqual('Items[0].Weigth:unknownKey Origin.W:unknownKey Buddy:noComponent Enabled:badValue Fixed:readOnly ' +
      'Nope:unknownKey', ProblemCodes(Problems), 'the same problems, but for what only a setter can say');
    Chk.AreEqual(0, ScopeBegins, 'no update is begun');
  finally
    TObjectJson.Unregister(TSample);
  end;
  var After := autofree TObjectJson.Save(Target, [ojIncludeSecrets]);
  Chk.AreEqual(Before.ToJSON(True), After.ToJSON(True), 'nothing changed');
end;

procedure TObjectJsonTests.Defaults_AreLeftOut;
begin
  var Owner := autofree TComponent.Create(nil);
  var Target := TSample.Create(Owner);
  var Json := autofree TObjectJson.Save(Target);
  Chk.AreEqual('{}', Json.ToJSON(True), 'a new object has nothing to say');
  Target.Title := 'only this';
  Target.Origin.Y := 4;
  Target.KeptAway := 3;
  TLineItem(Target.Items.Add).Caption := 'row';
  var Changed := autofree TObjectJson.Save(Target);
  Chk.AreEqual('{"Title":"only this","Origin":{"Y":4},"Items":[{"Caption":"row"}]}', Changed.ToJSON(True),
    'what differs from a new one; an item against a new item; "stored False" not at all');
  { a value put back to what a new object has is left out again, a value that is 0 where a new one is not is kept }
  Target.Title := '';
  Target.Origin.Y := 0;
  Target.Items.Clear;
  Target.Count := 0;
  var Zero := autofree TObjectJson.Save(Target);
  Chk.AreEqual('{"Count":0}', Zero.ToJSON(True));
  { without a new object to compare with (a plain TPersistent is not made): "default" decides }
  var Spot := autofree TSpot.Create;
  Spot.Y := 2;
  var SpotJson := autofree TObjectJson.Save(Spot);
  Chk.AreEqual('{"Y":2,"Tag":""}', SpotJson.ToJSON(True), 'X is its default; a string has none');
  var Whole := autofree TObjectJson.Save(Spot, []);
  Chk.AreEqual('{"X":0,"Y":2,"Tag":""}', Whole.ToJSON(True), 'everything without ojSkipDefaults');
end;

procedure TObjectJsonTests.Layout_IsLeftOut;
begin
  var Target := autofree TSample.Create(nil);
  Target.Left := 10;
  Target.Top := 20;
  Target.Count := 6;
  var Json := autofree TObjectJson.Save(Target, [ojSkipDefaults, ojSkipLayout]);
  Chk.AreEqual('{"Count":6}', Json.ToJSON(True), 'no Left or Top');
  var WithLayout := autofree TObjectJson.Save(Target, [ojSkipDefaults]);
  Chk.AreEqual('{"Count":6,"Left":10,"Top":20}', WithLayout.ToJSON(True));
  TObjectJson.RegisterLayoutProperty('Count');
  try
    var Fewer := autofree TObjectJson.Save(Target, [ojSkipDefaults, ojSkipLayout]);
    Chk.AreEqual('{}', Fewer.ToJSON(True), 'a name added to the layout');
  finally
    TObjectJson.UnregisterLayoutProperty('Count');
  end;
  { a nested object's X is a value, not a place }
  var Line := autofree TLineItem.Create(nil);
  TObjectJson.RegisterLayoutProperty('Caption');
  try
    Line.Caption := 'kept';
    var LineJson := autofree TObjectJson.Save(Line, [ojSkipDefaults, ojSkipLayout]);
    Chk.AreEqual('{"Caption":"kept"}', LineJson.ToJSON(True), 'only a component has a layout');
  finally
    TObjectJson.UnregisterLayoutProperty('Caption');
  end;
end;

procedure TObjectJsonTests.Attributes_AreKept;
begin
  var Target := autofree TSample.Create(nil);
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"SERVER_URL":"https://a"}')));
  Chk.AreEqual('https://a', Target.Url, 'the key of [Persistent], any case');
  Chk.AreEqual('Url:unknownKey', ProblemCodes(Applied(Target, '{"Url":"https://b"}')), 'not the name');
  Chk.AreEqual('Token:unknownKey', ProblemCodes(Applied(Target, '{"Token":"t"}')), 'a secret is not read');
  Chk.AreEqual('', Target.Token);
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Token":"t"}', [ojIncludeSecrets])), 'unless asked');
  Chk.AreEqual('t', Target.Token);
  Chk.AreEqual('Scratch:unknownKey', ProblemCodes(Applied(Target, '{"Scratch":"t"}', [ojIncludeSecrets])),
    'a transient property never');
end;

procedure TObjectJsonTests.Alias_ReadsAnOldKey;
begin
  var Target := autofree TSample.Create(nil);
  Chk.AreEqual('caption:unknownKey', ProblemCodes(Applied(Target, '{"caption":"x"}')));
  TObjectJson.RegisterAlias(TComponent, 'caption', 'Title');
  TObjectJson.RegisterAlias(TSample, 'kind', 'Shape');
  { an old key never hides a real one }
  TObjectJson.RegisterAlias(TSample, 'Count', 'Small');
  try
    Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Caption":"old key","kind":"square","Count":3}')));
    Chk.AreEqual('old key', Target.Title, 'an alias of an ancestor');
    Chk.IsTrue(Target.Shape = skSquare, 'an alias of the class');
    Chk.AreEqual(3, Target.Count, 'the real key');
    Chk.AreEqual(0, Target.Small);
    var Problems := Applied(Target, '{"kind":"round"}');
    Chk.AreEqual('Shape:badValue', ProblemCodes(Problems), 'a problem names the property');
    var Json := autofree TObjectJson.Save(Target, []);
    Chk.IsTrue(Json.Contains('Title') and not Json.Contains('caption') and not Json.Contains('kind'),
      'written under the new key only');
    var Schema := autofree TObjectJson.Schema(TSample);
    Chk.AreEqual('["kind"]', Schema.O['properties'].O['Shape'].A['aliases'].ToJSON(True), 'in the schema');
  finally
    TObjectJson.Unregister(TSample);
    TObjectJson.Unregister(TComponent);
  end;
  Chk.AreEqual('kind:unknownKey', ProblemCodes(Applied(Target, '{"kind":"square"}')), 'taken back');
end;

procedure TObjectJsonTests.Extras_OwnKeys;
begin
  var Source := autofree TTagged.Create(nil);
  Source.Caption := 'c';
  Source.Tags.Add('red');
  Source.Tags.Add('blue');
  var Json := autofree TObjectJson.Save(Source);
  Chk.AreEqual('{"Caption":"c","tags":["red","blue"]}', Json.ToJSON(True), 'its own keys after the properties');
  var Target := autofree TTagged.Create(nil);
  var Problems := TObjectJson.Apply(Target, Json);
  Chk.AreEqual('', ProblemCodes(Problems), 'its key is not unknown');
  Chk.AreEqual('red,blue', Target.Tags.CommaText);
  Problems := Applied(Target, '{"tags":5,"other":1}');
  Chk.AreEqual('tags:badValue other:unknownKey', ProblemCodes(Problems), 'its problems, and the keys it did not take');
  Problems := Applied(Target, '{"tags":["x"],"other":1}', [ojCheckOnly]);
  Chk.AreEqual('other:unknownKey', ProblemCodes(Problems));
  Chk.AreEqual('red,blue', Target.Tags.CommaText, 'checking sets nothing');
  var Schema := autofree TObjectJson.Schema(TTagged);
  Chk.IsTrue(Schema.B['extras'], 'the schema says it has keys of its own');
end;

procedure TObjectJsonTests.Extras_CountedObjectStays;
begin
  CountedFreed := 0;
  var Counted := TCounted.Create;
  try
    Counted.Level := 3;
    var Json := autofree TObjectJson.Save(Counted, []);
    Chk.AreEqual('{"Level":3,"note":"counted"}', Json.ToJSON(True));
    Chk.AreEqual('', ProblemCodes(Applied(Counted, '{"Level":4,"note":"x"}')));
    Chk.AreEqual(0, CountedFreed, 'asked for its interface and not freed');
    Chk.AreEqual(4, Counted.Level);
  finally
    if CountedFreed = 0 then
      Counted.Free;
  end;
end;

procedure TObjectJsonTests.UpdateScope_OnceAroundApply;
begin
  var Owner := autofree TComponent.Create(nil);
  var Target := Filled(Owner);
  ScopeBegins := 0;
  ScopeEnds := 0;
  TObjectJson.RegisterUpdateScope(TComponent, SampleBegin, SampleEnd);
  try
    var Problems := Applied(Target, '{"Count":1,"Title":"t","Origin":{"X":2},"Guarded":99,"Nope":1,"Position":5}');
    Chk.AreEqual('Guarded:setterError Nope:unknownKey', ProblemCodes(Problems));
    Chk.AreEqual(1, ScopeBegins, 'begun once for the object, whatever the keys');
    Chk.AreEqual(1, ScopeEnds, 'ended once, failures or not');
    { a plain object has no scope }
    var Spot := autofree TSpot.Create;
    Applied(Spot, '{"X":1}');
    Chk.AreEqual(1, ScopeBegins, 'only the registered class and its descendants');
  finally
    TObjectJson.Unregister(TComponent);
  end;
  Applied(Target, '{"Count":2}');
  Chk.AreEqual(1, ScopeBegins, 'taken back');
end;

procedure TObjectJsonTests.Depth_IsLimited;
begin
  var Root := autofree TNode.Create;
  Root.Grow(ObjectJsonMaxDepth + 8);
  var Json := autofree TObjectJson.Save(Root, []);
  var Levels := 0;
  var Current := Json;
  while Current.Contains('Child') do
  begin
    Current := Current.O['Child'];
    Levels += 1;
  end;
  Chk.AreEqual(ObjectJsonMaxDepth, Levels, 'Save stops at the limit');

  var Deep := autofree TJsonObject.Create;
  Current := Deep;
  for var I := 1 to ObjectJsonMaxDepth + 3 do
  begin
    Current.I['Depth'] := 100 + I;
    Current := Current.O['Child'];
  end;
  var Problems := TObjectJson.Apply(Root, Deep);
  Chk.AreEqual(1, Length(Problems), 'one problem where it stops');
  Chk.AreEqual(jpTooDeep, Problems[0].Code);
  Chk.AreEqual(101, Root.Depth, 'what is above the limit is set');
end;

procedure TObjectJsonTests.Cache_IsCleared;
begin
  TObjectJson.ClearCache;
  Chk.AreEqual(0, TObjectJson.CachedClassCount);
  var Target := autofree TSample.Create(nil);
  Applied(Target, '{"Origin":{"X":1},"Items":[{"Caption":"a"}]}');
  Chk.AreEqual(3, TObjectJson.CachedClassCount, 'the object''s class, its nested object''s, its item''s');
  Applied(Target, '{"Origin":{"X":2}}');
  Chk.AreEqual(3, TObjectJson.CachedClassCount, 'read once');
  { a list held while the cache is cleared stays whole }
  var Held := TObjectJson.Properties(TSample);
  TObjectJson.ClearCache;
  Chk.AreEqual(0, TObjectJson.CachedClassCount);
  Chk.IsTrue(Length(Held) > 20, 'the caller''s copy');
  Chk.AreEqual('Name', Held[0].PropName, 'the ancestor''s own first');
  Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Count":8}')), 'read again when needed');
  Chk.AreEqual(8, Target.Count);
end;

procedure TObjectJsonTests.Schema_ListsTheKeys;
begin
  var Schema := autofree TObjectJson.Schema(TSample);
  Chk.AreEqual('TSample', Schema.S['class']);
  var Keys := Schema.O['properties'];
  Chk.AreEqual('integer', Keys.O['Count'].S['kind']);
  Chk.AreEqual(5, Keys.O['Count'].I['default'], 'a declared default');
  Chk.AreEqual('number', Keys.O['Ratio'].S['kind']);
  Chk.AreEqual('boolean', Keys.O['Enabled'].S['kind']);
  Chk.IsTrue(Keys.O['Enabled'].B['default'], 'a Boolean''s default');
  Chk.AreEqual('string', Keys.O['Title'].S['kind']);
  Chk.AreEqual('char', Keys.O['Letter'].S['kind']);
  Chk.AreEqual('enum', Keys.O['Shape'].S['kind']);
  Chk.AreEqual('["skCircle","skSquare","skTriangle"]', Keys.O['Shape'].A['values'].ToJSON(True));
  Chk.AreEqual('skCircle', Keys.O['Shape'].S['default']);
  Chk.AreEqual('set', Keys.O['Marks'].S['kind']);
  Chk.AreEqual('["mkBold","mkItalic","mkUnderline"]', Keys.O['Marks'].A['values'].ToJSON(True));
  Chk.AreEqual('dateTime', Keys.O['Moment'].S['kind']);
  Chk.AreEqual('date', Keys.O['Day'].S['kind']);
  Chk.AreEqual('time', Keys.O['Hour'].S['kind']);
  Chk.AreEqual('object', Keys.O['Origin'].S['kind']);
  Chk.AreEqual('TSpot', Keys.O['Origin'].S['class']);
  Chk.AreEqual('integer', Keys.O['Origin'].O['properties'].O['X'].S['kind'], 'the nested class''s keys');
  Chk.AreEqual('strings', Keys.O['Lines'].S['kind']);
  Chk.AreEqual('collection', Keys.O['Items'].S['kind']);
  Chk.AreEqual('component', Keys.O['Buddy'].S['kind']);
  Chk.AreEqual('TComponent', Keys.O['Buddy'].S['class']);
  Chk.AreEqual('other', Keys.O['Anything'].S['kind'], 'a kind that is left out is named');
  Chk.IsTrue(Keys.O['Fixed'].B['readOnly'], 'read-only');
  Chk.IsFalse(Keys.Contains('OnChange'), 'no events');
  Chk.IsFalse(Keys.Contains('Scratch'), 'no transient properties');
  Chk.IsTrue(Keys.O['Token'].B['secret'], 'a secret is marked');
  Chk.IsTrue(Keys.Contains('server_url'), 'by key');
  Chk.IsTrue(Keys.O['Left'].B['layout'], 'a component''s layout is marked');
  Chk.IsFalse(Keys.O['Items'].Contains('itemClass'), 'a class does not say what its collection holds');
  { from an object: the collection's items too }
  var Target := autofree TSample.Create(nil);
  var Live := autofree TObjectJson.Schema(Target);
  var Items := Live.O['properties'].O['Items'];
  Chk.AreEqual('TLineItem', Items.S['itemClass']);
  Chk.AreEqual('string', Items.O['item'].O['properties'].O['Caption'].S['kind']);
  Chk.AreEqual('object', Items.O['item'].O['properties'].O['Spot'].S['kind']);
end;

type
  { a Byte written as a percentage: "40%" }
  TPercent = type Byte;

  TPercentConverter = class(TJsonTypeConverter)
  public
    function SchemaKind: string; override;
    function Expected: string; override;
    procedure Save(AObject: TObject; AProp: PPropInfo; AJson: TJsonObject; const AKey: string); override;
    function Apply(AObject: TObject; AProp: PPropInfo; AValue: PJsonDataValue; ACheckOnly: Boolean): Boolean; override;
  end;

  TDimmer = class(TPersistent)
  private
    FLevel: TPercent;
    FPlain: Byte;
  published
    property Level: TPercent read FLevel write FLevel;
    property Plain: Byte read FPlain write FPlain;
  end;

function TPercentConverter.SchemaKind: string;
begin
  Result := 'percent';
end;

function TPercentConverter.Expected: string;
begin
  Result := 'a percentage "40%"';
end;

procedure TPercentConverter.Save(AObject: TObject; AProp: PPropInfo; AJson: TJsonObject; const AKey: string);
begin
  AJson.S[AKey] := IntToStr(GetOrdProp(AObject, AProp)) + '%';
end;

function TPercentConverter.Apply(AObject: TObject; AProp: PPropInfo; AValue: PJsonDataValue; ACheckOnly: Boolean): Boolean;
begin
  if AValue^.IsNull or (AValue^.Typ <> jdtString) then
    Exit(False);
  var Given := AValue^.Value;
  var Percent := 0;
  Result := Given.EndsWith('%') and TryStrToInt(Copy(Given, 1, Length(Given) - 1), Percent) and (Percent >= 0) and
    (Percent <= 100);
  if Result and not ACheckOnly then
    SetOrdProp(AObject, AProp, Percent);
end;

procedure TObjectJsonTests.Converter_Registered;
begin
  var Converter := autofree TPercentConverter.Create;
  var Target := autofree TDimmer.Create;
  Target.Level := 40;
  Target.Plain := 40;
  TObjectJson.RegisterType(TypeInfo(TPercent), Converter);
  try
    var Json := autofree TObjectJson.Save(Target, []);
    Chk.AreEqual('{"Level":"40%","Plain":40}', Json.ToJSON(True), 'the registered type alone');
    Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Level":"75%"}')));
    Chk.AreEqual(75, Target.Level);
    var Problems := Applied(Target, '{"Level":75}');
    Chk.AreEqual('Level:badValue', ProblemCodes(Problems));
    Chk.AreEqual('a percentage "40%"', Problems[0].Expected);
    Chk.AreEqual('', ProblemCodes(Applied(Target, '{"Level":"10%"}', [ojCheckOnly])));
    Chk.AreEqual(75, Target.Level, 'checked, not set');
    var Schema := autofree TObjectJson.Schema(TDimmer);
    Chk.AreEqual('percent', Schema.O['properties'].O['Level'].S['kind']);
  finally
    TObjectJson.UnregisterType(TypeInfo(TPercent));
  end;
  var Plain := autofree TObjectJson.Save(Target, []);
  Chk.AreEqual('{"Level":75,"Plain":40}', Plain.ToJSON(True), 'taken back: a number again');
end;

procedure TObjectJsonTests.Property_OneAtATime;
var
  Found: TJsonPropertyInfo;
  Problem: TJsonProblem;
begin
  var Target := autofree TSample.Create(nil);
  Chk.IsTrue(TObjectJson.FindProperty(TSample, 'SERVER_url', Found), 'by key, any case');
  Chk.AreEqual('Url', Found.PropName);
  Chk.IsFalse(TObjectJson.FindProperty(TSample, 'Scratch', Found), 'a transient property is not found');
  Chk.IsTrue(TObjectJson.FindProperty(TSample, 'Shape', Found));
  Chk.IsTrue(Found.Kind = jpkEnum);
  var Holder := autofree TJsonObject.Create;
  Chk.IsTrue(TObjectJson.SaveProperty(Target, Found.Info, Holder, 'v'));
  Chk.AreEqual('{"v":"skCircle"}', Holder.ToJSON(True));
  var Values := autofree ParseJsonArray('["triangle", 7]');
  Chk.IsTrue(TObjectJson.ApplyProperty(Target, Found.Info, Values.Items[0], Problem));
  Chk.IsTrue(Target.Shape = skTriangle);
  Chk.IsFalse(TObjectJson.ApplyProperty(Target, Found.Info, Values.Items[1], Problem));
  Chk.AreEqual(jpBadValue, Problem.Code);
  Chk.AreEqual('Shape', Problem.Path);
end;

type
  TWorker = class(TThread)
  public
    Failures: Integer;
    Clears: Boolean;
  protected
    procedure Execute; override;
  end;

procedure TWorker.Execute;
begin
  for var I := 1 to 300 do
    try
      if Clears then
      begin
        TObjectJson.ClearCache;
        Continue;
      end;
      var Target := TSample.Create(nil);
      try
        var Json := ParseJsonObject('{"Count":' + IntToStr(I) + ',"Origin":{"X":3},"Items":[{"Caption":"a"}]}');
        try
          if (Length(TObjectJson.Apply(Target, Json)) <> 0) or (Target.Count <> I) or (Target.Items.Count <> 1) then
            Failures += 1;
        finally
          Json.Free;
        end;
        var Saved := TObjectJson.Save(Target, []);
        try
          if Saved.I['Count'] <> I then
            Failures += 1;
        finally
          Saved.Free;
        end;
      finally
        Target.Free;
      end;
    except
      Failures += 1;
    end;
end;

procedure TObjectJsonTests.Threads_ShareTheCache;
var
  Workers: array[0..4] of TWorker;
begin
  for var I := 0 to System.High(Workers) do
  begin
    Workers[I] := TWorker.Create(True);
    Workers[I].Clears := I = 0;
  end;
  for var I := 0 to System.High(Workers) do
    Workers[I].Start;
  var Failures := 0;
  for var I := 0 to System.High(Workers) do
  begin
    Workers[I].WaitFor;
    Failures += Workers[I].Failures;
    Workers[I].Free;
  end;
  Chk.AreEqual(0, Failures, 'four threads applying and saving while a fifth clears the cache');
end;

procedure TObjectJsonTests.Apply_TimeIsLinear;
const
  Rounds = 1000;

  { milliseconds for Rounds applications of the first AKeys keys }
  function Timed(AKeys: Integer): Double;
  begin
    var Target := autofree TWide.Create;
    var Json := autofree TJsonObject.Create;
    for var I := 0 to AKeys - 1 do
      Json.I[Format('P%.3d', [I])] := I + 1;
    var Started := Now;
    for var I := 1 to Rounds do
      if Length(TObjectJson.Apply(Target, Json)) <> 0 then
        Fail('a problem while timing');
    Result := (Now - Started) * MSecsPerDay;
    if Target.Writes <> AKeys * Rounds then
      Fail(Format('%d writes for %d keys', [Target.Writes, AKeys]));
  end;

begin
  { the first call reads the class }
  Timed(1);
  var Quarter := Timed(50);
  var Whole := Timed(WidePropCount);
  var Target := autofree TWide.Create;
  var Started := Now;
  for var I := 1 to Rounds do
    TObjectJson.Save(Target, []).Free;
  var Saving := (Now - Started) * MSecsPerDay;
  var Report := autofree TStringList.Create;
  Report.Add(Format('apply 50 keys x %d: %.0f ms', [Rounds, Quarter]));
  Report.Add(Format('apply %d keys x %d: %.0f ms (%.2f us a key)', [WidePropCount, Rounds, Whole,
    Whole * 1000 / (WidePropCount * Rounds)]));
  Report.Add(Format('save %d properties x %d: %.0f ms', [WidePropCount, Rounds, Saving]));
  Report.SaveToFile(ExtractFilePath(ParamStr(0)) + 'bench.txt');
  { four times the keys in about four times the time: far from sixteen }
  Chk.IsTrue(Whole < Max(Quarter, 5) * 9, Format('50 keys %.0f ms, 200 keys %.0f ms', [Quarter, Whole]));
  Chk.IsTrue(Whole < 5000, Format('200 keys a thousand times took %.0f ms', [Whole]));
end;

initialization
  RegisterTest(TObjectJsonTests);
end.
