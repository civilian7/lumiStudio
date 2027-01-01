unit NullableTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Variants,
  System.Rtti,
  System.TypInfo,
  System.Json,
  System.JsonMapper,
  System.Generics.Collections,
  System.Generics.Defaults,
  Net.Validator,
  Testing.Checks,
  fpcunit,
  testregistry;
{$ENDREGION}

type
  TLine = record
    Code: string?;
    Count: Integer?;
  end;

  TPerson = record
    [VRequired]
    Name: string?;
    [VRequired]
    [VMin(0)]
    [VMax(150)]
    Age: Integer?;
    Height: Double?;
    Born: TDateTime?;
    Paid: Currency?;
    Married: Boolean?;
    Home: TLine?;
    Scores: TArray<Integer?>;
  end;

  TNullableTests = class(TTestCase)
  published
    procedure Value_OfNil;
    procedure Lists;
    procedure Dictionaries;
    procedure Strings_ByContent;
    procedure Values_Rtti;
    procedure Json_Nil;
    procedure Json_Filled;
    procedure Json_MissingAndNull;
    procedure Json_EmptyDate;
    procedure Validation;
    procedure Checks;
    procedure Variants;
  end;

implementation

{ AValue with other bytes beside it }
function Rough(const AValue: Integer?): Integer?;
begin
  FillChar(Result, SizeOf(Result), 255);
  Result := AValue;
end;

procedure TNullableTests.Value_OfNil;
begin
  var Empty: Integer?;
  try
    Fail(IntToStr(Empty.Value));
  except
    on E: EInvalidOpException do
      AssertTrue(E.Message, E.Message.Contains('nil'));
  end;
end;

procedure TNullableTests.Lists;
begin
  var List := TList<Integer?>.Create;
  try
    List.AddRange([5, nil, -2]);
    AssertEquals(0, List.IndexOf(Rough(5)));
    AssertEquals(1, List.IndexOf(Rough(nil)));
    AssertFalse(List.Contains(0));
    List.Sort;
    AssertTrue((List[0] = nil) and (List[1] = -2) and (List[2] = 5));
  finally
    List.Free;
  end;
end;

procedure TNullableTests.Dictionaries;
begin
  var Names := TDictionary<Integer?, string>.Create;
  try
    Names.Add(Rough(1), 'one');
    Names.Add(nil, 'none');
    AssertEquals('one', Names[1]);
    AssertEquals('none', Names[Rough(nil)]);
    AssertFalse(Names.ContainsKey(0));
  finally
    Names.Free;
  end;
end;

procedure TNullableTests.Strings_ByContent;
begin
  var Names := TDictionary<string?, Integer>.Create;
  try
    Names.Add('a1', 1);
    Names.Add('', 2);
    Names.Add(nil, 3);
    AssertEquals(1, Names['a' + IntToStr(1)]);
    AssertEquals(2, Names['']);
    AssertEquals(3, Names[nil]);
  finally
    Names.Free;
  end;
end;

procedure TNullableTests.Values_Rtti;
begin
  var Value := TValue.From<Integer?>(7);
  AssertTrue(Value.IsNullable);
  AssertEquals(7, Value.NullableValue.AsInteger);
  AssertEquals('7', Value.ToString);
  AssertTrue(TValue.From<Integer?>(nil).NullableValue.IsEmpty);
  AssertFalse(TValue.From<Integer>(7).IsNullable);
  AssertTrue(TValue.MakeNullable(TypeInfo(Double?), 1.5).AsType<Double?> = 1.5);
  AssertTrue(TValue.MakeNullable(TypeInfo(Double?), TValue.Empty).AsType<Double?> = nil);
end;

procedure TNullableTests.Json_Nil;
begin
  var Person: TPerson;
  AssertEquals('{"Name":null,"Age":null,"Height":null,"Born":null,"Paid":null,"Married":null,"Home":null,"Scores":[]}',
    TJsonMapper.ToJsonString<TPerson>(Person));
end;

procedure TNullableTests.Json_Filled;
begin
  var Person: TPerson;
  Person.Name := '';
  Person.Age := 0;
  Person.Height := 1.5;
  Person.Born := EncodeDate(2001, 2, 3);
  Person.Paid := 2.25;
  Person.Married := False;
  var Line: TLine;
  Line.Count := 3;
  Person.Home := Line;
  Person.Scores := [1, nil, 3];
  var Text := TJsonMapper.ToJsonString<TPerson>(Person);
  AssertTrue(Text, Text.Contains('"Age":0,') and Text.Contains('"Home":{"Code":null,"Count":3}') and Text.Contains('[1,null,3]'));
  var Back := TJsonMapper.FromJson<TPerson>(Text);
  AssertTrue('simple', (Back.Name = '') and (Back.Age = 0) and (Back.Height = 1.5) and (Back.Paid = 2.25) and (Back.Married = False));
  AssertTrue('date', Back.Born = Person.Born);
  AssertTrue('record', (Back.Home <> nil) and (Back.Home.Value.Count = 3) and (Back.Home.Value.Code = nil));
  AssertTrue('array', (Length(Back.Scores) = 3) and (Back.Scores[0] = 1) and (Back.Scores[1] = nil) and (Back.Scores[2] = 3));
end;

procedure TNullableTests.Json_MissingAndNull;
begin
  var Person := TJsonMapper.FromJson<TPerson>('{"Name":null,"Age":5,"Home":null}');
  AssertTrue((Person.Name = nil) and (Person.Age = 5) and (Person.Home = nil) and (Person.Married = nil) and (Person.Born = nil));
end;

procedure TNullableTests.Json_EmptyDate;
begin
  AssertTrue(TJsonMapper.FromJson<TPerson>('{"Born":""}').Born = nil);
end;

procedure TNullableTests.Validation;
begin
  var Person: TPerson;
  AssertEquals(2, Length(TValidator.Validate<TPerson>(Person).Errors));
  Person.Name := 'A';
  Person.Age := 0;
  AssertTrue(TValidator.Validate<TPerson>(Person).Valid);
  Person.Age := 151;
  var Failed := TValidator.Validate<TPerson>(Person);
  AssertEquals(1, Length(Failed.Errors));
  AssertEquals('max', Failed.Errors[0].Rule);
end;

procedure TNullableTests.Checks;
begin
  TCheck.Equal<Integer?>(Rough(5), 5);
  TCheck.Equal<Integer?>(Rough(nil), nil);
end;

procedure TNullableTests.Variants;
begin
  var Number: Integer? := 5;
  var Value: Variant := Number;
  AssertEquals(5, Integer(Value));
  Number := nil;
  Value := Number;
  AssertTrue(VarIsNull(Value));
  Number := Value;
  AssertTrue(Number = nil);
end;

initialization
  RegisterTest(TNullableTests);

end.
