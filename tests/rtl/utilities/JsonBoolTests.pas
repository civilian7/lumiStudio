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
