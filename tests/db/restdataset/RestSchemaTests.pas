unit RestSchemaTests;

{ The service contract's types (Data.Rest.Schema) on the JSON data set: the twelve types read, written back as the
  contract's literals, a decimal too long for a JSON number refused. }

interface

uses
  fpcunit,
  testregistry,
  TestChk,
  Data.JsonDataSet;

type
  TRestSchemaTests = class(TTestCase)
  strict private
    function OpenContractDataSet: TJsonDataSet;
  published
    procedure ContractTypes_ReadAllTwelve;
    procedure ContractTypes_EditWritesContractLiterals;
    procedure Decimal_Over15Digits_PostRaisesAndDomUntouched;
    procedure Schema_UnknownTypeWarns_NoServiceIdFails;
  end;

implementation

uses
  System.SysUtils,
  System.DateUtils,
  System.JsonHelpers,
  System.Json,
  Data.DB,
  Data.FmtBcd,
  Data.Rest.Schema;

const
  CONTRACT_SCHEMA = '''
    {"serviceId":"T","name":"T","resultKind":"list","rootPath":"data.list","params":[],
     "fields":[
      {"name":"USER_ID","type":"string","size":20,"label":"u","nullable":false},
      {"name":"MEMO","type":"text","label":"m"},
      {"name":"AGE","type":"int32","label":"a"},
      {"name":"TOTAL_CNT","type":"int64","label":"t"},
      {"name":"AMT","type":"decimal","precision":18,"scale":2,"label":"amt"},
      {"name":"SCORE","type":"float","label":"s"},
      {"name":"USE_YN","type":"bool","label":"y"},
      {"name":"BIRTH_DT","type":"date","label":"b"},
      {"name":"WORK_TM","type":"time","label":"w"},
      {"name":"REG_DT","type":"datetime","label":"r"},
      {"name":"ATTACH","type":"bytes","label":"f"},
      {"name":"EXT_ATTR","type":"json","label":"e"}]}
    ''';

  CONTRACT_ROWS = '''
    {"data":{"list":[{"USER_ID":"u1","MEMO":"첫 줄\n둘째 줄","AGE":42,"TOTAL_CNT":9000000000,
      "AMT":1234567890123.45,"SCORE":3.25,"USE_YN":true,"BIRTH_DT":"1990-05-17","WORK_TM":"09:30:00",
      "REG_DT":"2026-09-04T01:00:00Z","ATTACH":"AAEC/w==","EXT_ATTR":"{\"a\":1}"}]}}
    ''';

function ParseObj(const AText: string): TJsonObject;
begin
  Result := TJsonObject.Parse(AText) as TJsonObject;
end;

function TRestSchemaTests.OpenContractDataSet: TJsonDataSet;
begin
  Result := TJsonDataSet.Create(nil);
  try
    var LSchemaObj := ParseObj(CONTRACT_SCHEMA);
    Chk.IsNotNull(LSchemaObj, 'schema JSON');
    try
      var LSchema: TRestServiceSchema;
      var LWarnings: TArray<string>;
      Chk.IsTrue(RestParseSchema(LSchemaObj, LSchema, LWarnings), 'schema read');
      Chk.AreEqual(0, Length(LWarnings), 'no unknown type');
      RestApplyToFieldDefs(LSchema, Result.FieldDefs);
    finally
      LSchemaObj.Free;
    end;
    Result.AttachJson(CONTRACT_ROWS, 'data.list');
    Result.Open;
  except
    Result.Free;
    raise;
  end;
end;

procedure TRestSchemaTests.ContractTypes_ReadAllTwelve;
begin
  var LDs := OpenContractDataSet;
  try
    Chk.AreEqual(ftFMTBcd, LDs.FieldByName('AMT').DataType, 'decimal → FMTBcd');
    Chk.AreEqual('1234567890123.45', BcdToStr(LDs.FieldByName('AMT').AsBCD, TFormatSettings.Invariant),
      '유효 숫자 15자리 십진수가 그대로 읽힌다');
    Chk.AreEqual('u1', LDs.FieldByName('USER_ID').AsString, 'string');
    Chk.AreEqual('첫 줄'#10'둘째 줄', LDs.FieldByName('MEMO').AsString, 'text → WideMemo');
    Chk.AreEqual(42, LDs.FieldByName('AGE').AsInteger, 'int32');
    Chk.AreEqual(9000000000, LDs.FieldByName('TOTAL_CNT').AsLargeInt, 'int64');
    Chk.AreEqual(3.25, LDs.FieldByName('SCORE').AsFloat, 1E-9, 'float');
    Chk.IsTrue(LDs.FieldByName('USE_YN').AsBoolean, 'bool');
    Chk.AreEqual(Double(EncodeDate(1990, 5, 17)), Double(LDs.FieldByName('BIRTH_DT').AsDateTime), 1E-9, 'date');
    Chk.AreEqual(Double(EncodeTime(9, 30, 0, 0)), Double(LDs.FieldByName('WORK_TM').AsDateTime), 1E-9,
      'time — HH:mm:ss 를 읽는다');
    Chk.AreEqual(Double(EncodeDateTime(2026, 9, 4, 1, 0, 0, 0)), Double(LDs.FieldByName('REG_DT').AsDateTime), 1E-9,
      'datetime — UTC 그대로');
    var LBytes := LDs.FieldByName('ATTACH').AsBytes;
    Chk.AreEqual(4, Length(LBytes), 'bytes 길이');
    Chk.AreEqual(255, LBytes[3], 'bytes — base64 를 푼다');
    Chk.AreEqual('{"a":1}', LDs.FieldByName('EXT_ATTR').AsString, 'json → 직렬화 텍스트');
  finally
    LDs.Free;
  end;
end;

procedure TRestSchemaTests.ContractTypes_EditWritesContractLiterals;
begin
  var LDs := OpenContractDataSet;
  try
    LDs.Edit;
    LDs.FieldByName('AMT').AsBCD := StrToBcd('987654321098.76', TFormatSettings.Invariant);
    LDs.FieldByName('MEMO').AsString := '바뀐 글';
    LDs.FieldByName('ATTACH').AsBytes := TBytes.Create(9, 8);
    LDs.FieldByName('BIRTH_DT').AsDateTime := EncodeDate(2000, 1, 2);
    LDs.FieldByName('WORK_TM').AsDateTime := EncodeTime(18, 5, 0, 0);
    LDs.FieldByName('REG_DT').AsDateTime := EncodeDateTime(2026, 9, 25, 3, 4, 5, 678);
    LDs.FieldByName('EXT_ATTR').AsString := '{"b":2}';
    LDs.Post;

    var LChanges := LDs.ChangesToJson;
    try
      var LUpdated := LChanges.PathArr('updated');
      Chk.IsNotNull(LUpdated, 'updated');
      Chk.AreEqual(1, LUpdated.Count, '수정 1행');
      var LRow := LUpdated.O[0];
      Chk.AreEqual(Ord(jdtFloat), Ord(LRow.Types['AMT']), 'decimal 은 JSON 숫자로 간다');
      Chk.IsTrue(Pos('"AMT":987654321098.76', LRow.ToJSON) > 0, '숫자 글자가 그대로: ' + LRow.ToJSON);
      Chk.AreEqual('바뀐 글', LRow.S['MEMO'], 'text');
      Chk.AreEqual('CQg=', LRow.S['ATTACH'], 'bytes → base64');
      Chk.AreEqual('2000-01-02', LRow.S['BIRTH_DT'], 'date 리터럴');
      Chk.AreEqual('18:05:00', LRow.S['WORK_TM'], 'time 리터럴');
      Chk.AreEqual('2026-09-25T03:04:05.678Z', LRow.S['REG_DT'], 'datetime — UTC Z');
      Chk.AreEqual('{"b":2}', LRow.S['EXT_ATTR'], 'json 은 문자열');
      Chk.AreEqual('u1', LRow.S['USER_ID'], '손대지 않은 칸은 그대로');
    finally
      LChanges.Free;
    end;

    // 쓰기와 읽기가 같은 약속을 쓴다 — 다시 읽어도 같은 값.
    Chk.AreEqual('987654321098.76', BcdToStr(LDs.FieldByName('AMT').AsBCD, TFormatSettings.Invariant), '다시 읽은 decimal');
    Chk.AreEqual(Double(EncodeDateTime(2026, 9, 25, 3, 4, 5, 678)), Double(LDs.FieldByName('REG_DT').AsDateTime),
      1 / MSecsPerDay, '다시 읽은 datetime 이 밀리지 않는다');
  finally
    LDs.Free;
  end;
end;

procedure TRestSchemaTests.Decimal_Over15Digits_PostRaisesAndDomUntouched;
var
  // 클로저가 캡처한다 — var 블록.
  LDs: TJsonDataSet;
begin
  LDs := OpenContractDataSet;
  try
    LDs.Edit;
    LDs.FieldByName('MEMO').AsString := '먼저 고친 칸';
    LDs.FieldByName('AMT').AsBCD := StrToBcd('1234567890123456.78', TFormatSettings.Invariant);
    Chk.WillRaise(
      procedure
      begin
        LDs.Post;
      end, EDatabaseError, '유효 숫자 18자리는 JSON 숫자로 정확히 담을 수 없다');
    LDs.Cancel;
    Chk.AreEqual('첫 줄'#10'둘째 줄', LDs.FieldByName('MEMO').AsString, '실패한 Post 는 다른 칸도 쓰지 않는다');
    Chk.AreEqual(0, LDs.ChangeCount, '변경 없음');
  finally
    LDs.Free;
  end;
end;

procedure TRestSchemaTests.Schema_UnknownTypeWarns_NoServiceIdFails;
begin
  var Warned := ParseObj('{"serviceId":"S","fields":[{"name":"A","type":"hologram"}],"params":[7]}');
  try
    var Schema: TRestServiceSchema;
    var Warnings: TArray<string>;
    Chk.IsTrue(RestParseSchema(Warned, Schema, Warnings), 'read');
    Chk.AreEqual(2, Length(Warnings), 'an unknown type and a param that is no object');
    Chk.AreEqual(Ord(ftWideString), Ord(Schema.Fields[0].DataType), 'an unknown type is a string');
  finally
    Warned.Free;
  end;
  var Nameless := ParseObj('{"fields":[]}');
  try
    var Schema: TRestServiceSchema;
    var Warnings: TArray<string>;
    Chk.IsFalse(RestParseSchema(Nameless, Schema, Warnings), 'no serviceId is no contract');
  finally
    Nameless.Free;
  end;
end;

initialization
  RegisterTest(TRestSchemaTests);

end.
