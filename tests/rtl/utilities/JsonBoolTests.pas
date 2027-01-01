unit JsonBoolTests;

{ Booleans between objects and JSON: every Boolean type's kind is tkBool here (Delphi: tkEnumeration), which the mapper
  and TJsonObject's simple objects left out (2026-12-23: true was read as False) }

interface

{$REGION 'uses'}
uses
  System.SysUtils, System.Classes, System.Json, System.JsonMapper, fpcunit, testregistry;
{$ENDREGION}

type
  TJsonBoolTests = class(TTestCase)
  published
    procedure Mapper_ReadsAndWrites;
    procedure SimpleObject_ReadsAndWrites;
    procedure Mapper_NullIsNoValue;
    procedure Mapper_DatesAsTJsonObject;
    procedure Mapper_ArraysOfArrays;
  end;

implementation

type
  TShade = (shLight, shDark);

  TFlags = record
    Plain: Boolean;
    Wide: LongBool;
    Small: ByteBool;
    Off: Boolean;
    Shade: TShade;
    List: TArray<Boolean>;
  end;

  TSwitch = class(TPersistent)
  private
    FPlain: Boolean;
    FWide: LongBool;
    FShade: TShade;
  published
    property Plain: Boolean read FPlain write FPlain default False;
    property Wide: LongBool read FWide write FWide;
    property Shade: TShade read FShade write FShade;
  end;

type
  TInner = record
    Number: Integer;
  end;

  TNulls = record
    Number: Integer;
    Big: Int64;
    Amount: Double;
    Text: string;
    Flag: Boolean;
    At: TDateTime;
    Shade: TShade;
    Inner: TInner;
    Items: TArray<TInner>;
    Numbers: TArray<Integer>;
  end;

  TGrid = record
    Rows: TArray<TArray<Integer>>;
  end;

{ a space for the T changes nothing, and a date alone is that day }
procedure TJsonBoolTests.Mapper_DatesAsTJsonObject;
begin
  for var Text in ['2026-01-02T09:00:00+09:00', '2026-01-02 09:00:00+09:00', '2026-01-02T00:00:00Z', '2026-01-02 00:00:00Z',
    '2026-01-02T10:00:00', '2026-01-02 10:00:00', '2026-01-02'] do
  begin
    var Json := autofree TJsonObject.Parse('{"At":"' + Text + '"}') as TJsonObject;
    CheckEquals(FormatDateTime('yyyy-mm-dd hh:nn:ss', Json.D['At']),
      FormatDateTime('yyyy-mm-dd hh:nn:ss', TJsonMapper.FromJson<TNulls>(Json).At), Text);
  end;
  CheckTrue(TJsonMapper.FromJson<TNulls>('{"At":"2026-01-02"}').At = EncodeDate(2026, 1, 2), 'a date alone');
end;

{ null in any field is the type's empty value; it was a cast exception, in a record field a nil object }
procedure TJsonBoolTests.Mapper_NullIsNoValue;
begin
  var Row := TJsonMapper.FromJson<TNulls>('{"Number":null,"Big":null,"Amount":null,"Text":null,"Flag":null,"At":null,' +
    '"Shade":null,"Inner":null,"Items":[null,{"Number":7}],"Numbers":null}');
  CheckEquals(0, Row.Number);
  CheckEquals(0, Row.Big);
  CheckEquals('', Row.Text);
  CheckFalse(Row.Flag);
  CheckTrue((Row.Amount = 0) and (Row.At = 0));
  CheckEquals(Ord(shLight), Ord(Row.Shade));
  CheckEquals(0, Row.Inner.Number);
  CheckEquals(2, Length(Row.Items));
  CheckEquals(7, Row.Items[1].Number);
  CheckEquals(0, Length(Row.Numbers));
end;

procedure TJsonBoolTests.Mapper_ArraysOfArrays;
begin
  var Grid := TJsonMapper.FromJson<TGrid>('{"Rows":[[1,2],[],[3]]}');
  CheckEquals('{"Rows":[[1,2],[],[3]]}', TJsonMapper.ToJsonString<TGrid>(Grid));
end;

procedure TJsonBoolTests.Mapper_ReadsAndWrites;
begin
  var Flags := TJsonMapper.FromJson<TFlags>(
    '{"Plain":true,"Wide":true,"Small":true,"Off":false,"Shade":"shDark","List":[true,false,true]}');
  CheckTrue(Flags.Plain, 'Boolean');
  CheckTrue(Flags.Wide, 'LongBool');
  CheckTrue(Flags.Small, 'ByteBool');
  CheckFalse(Flags.Off, 'false');
  CheckEquals(Ord(shDark), Ord(Flags.Shade), 'an enumeration');
  CheckEquals(3, Length(Flags.List), 'an array');
  CheckTrue(Flags.List[0] and not Flags.List[1] and Flags.List[2], 'its elements');

  var Doc := autofree TJsonMapper.ToJson<TFlags>(Flags);
  for var Name in ['Plain', 'Wide', 'Small', 'Off'] do
    CheckEquals(Ord(jdtBool), Ord(Doc.Types[Name]), Name + ' written');
  CheckTrue(Doc.B['Wide'] and Doc.B['Small'] and not Doc.B['Off'], 'their values');
  CheckEquals('shDark', Doc.S['Shade'], 'the enumeration written');
end;

procedure TJsonBoolTests.SimpleObject_ReadsAndWrites;
begin
  var Switch := autofree TSwitch.Create;
  var Doc := autofree ParseJsonObject('{"Plain":true,"Wide":true,"Shade":1}');
  Doc.ToSimpleObject(Switch);
  CheckTrue(Switch.Plain, 'Boolean');
  CheckTrue(Switch.Wide, 'LongBool');
  CheckEquals(Ord(shDark), Ord(Switch.Shade), 'an enumeration');

  var Written := autofree TJsonObject.Create;
  Written.FromSimpleObject(Switch);
  CheckEquals(Ord(jdtBool), Ord(Written.Types['Plain']), 'Boolean written');
  CheckTrue(Written.B['Plain'] and Written.B['Wide'], 'their values');
  CheckEquals(1, Written.I['Shade'], 'the enumeration written');
end;

initialization
  RegisterTest(TJsonBoolTests);
end.
