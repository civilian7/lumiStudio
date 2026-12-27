/// <summary>TJsonDataSet(JSON DOM 직결 읽기 어댑터) 픽스처 — Attach 3종/RootPath/스키마 추론/정렬/Locate/필터/수명.</summary>
unit JsonDataSetTests;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Variants,
  Data.DB,
  fpcunit,
  testregistry,
  TestChk,
  System.Json,
  Data.JsonDataSet;
{$ENDREGION}

type
  TJsonDataSetTests = class(TTestCase)
  private
    FFilterMin: Int64;
    function MakePeopleJson: string;
    procedure FilterByValue(ADataSet: TDataSet; var AAccept: Boolean);
  published
    procedure AttachArray_Owned_OpensAndReads;
    procedure AttachArray_NotOwned_DomSurvivesDetach;
    procedure AttachJson_Root_WithRootPath;
    procedure AttachJson_Text_ParsesAndOpens;
    procedure AttachJson_Text_BadRootPath_Raises;
    procedure Attach_WhileOpen_Raises;
    procedure Infer_Types_IntFloatBoolString;
    procedure Infer_MixedType_FallsBackToString;
    procedure Infer_IsoDate_DetectsDateTime;
    procedure Infer_IsoDate_DisabledStaysString;
    procedure Infer_MissingKey_ReadsNull;
    procedure Infer_KeyOutsideSample_Ignored;
    procedure FieldDefs_Manual_Preserved;
    procedure Sort_MultiKey_Desc;
    procedure Sort_CaseSensitivity;
    procedure Locate_PartialKey_CaseInsensitive;
    procedure Filter_OnFilterRecord_RebuildsView;
    procedure ObjectCell_ReadsSerializedText;
    procedure ReadOnly_EditRaises;
    procedure Default_ReadOnlyFalse_CanModifyTrue;
    procedure Navigation_RecNoAndBookmark;
    procedure Edit_Post_WritesThroughToDom;
    procedure Edit_TypeCoercion_NumericIntoStringField;
    procedure Edit_Post_NullRoundTrip;
    procedure Insert_Append_AddsRowToDom;
    procedure Delete_ShrinksArrayAndReindexesView;
    procedure ChangesToJson_ThreeGroups_And_InsertedStaysAfterEdit;
    procedure ChangesToJson_ClonesAreIndependent;
    procedure ClearChanges_ResetsTracking;
    procedure ObjectCell_EditRaises;
    procedure UnownedAttach_Edit_ReflectsInExternalDom;
    procedure Changes_InsertThenDelete_Phantom;
    procedure Changes_EditThenDelete_MovesToDeleted;
    procedure Sort_Decimal_IsNumeric;
    procedure ReplaceCurrentRowValues_CopiesVerbatim_NoChangeTracked;
    procedure Post_RequiredEmpty_IsRefused;
    procedure Post_RequiredGiven_Goes;
    procedure Post_RequiredUntouchedInAnOldRow_IsRefused;
  end;

implementation

{$REGION 'uses'}
uses
  System.DateUtils,
  Data.FmtBcd;
{$ENDREGION}


function ParseObj(const AText: string): TJsonObject;
begin
  Result := nil;
  try
    var LRoot := TJsonBaseObject.Parse(AText);
    if LRoot is TJsonObject then
      Result := TJsonObject(LRoot)
    else
      LRoot.Free;
  except
    Result := nil;
  end;
end;

type
  // 보호 메서드(ReplaceCurrentRowValues)를 시험에서 부르기 위한 크래커.
  TJsonDataSetAccess = class(TJsonDataSet);

procedure TJsonDataSetTests.Post_RequiredEmpty_IsRefused;
begin
  var LDS := autofree TJsonDataSet.Create(nil);
  LDS.AttachJson('[{"id":1,"name":"Kim"}]');
  LDS.Open;
  LDS.FieldByName('name').Required := True;
  LDS.Append;
  LDS.FieldByName('id').AsInteger := 2;
  try
    LDS.Post;
    Fail('posted without the name');
  except
    on E: EDatabaseError do
      Chk.IsTrue(Pos('name', E.Message) > 0, 'names the field: ' + E.Message);
  end;

  Chk.IsTrue(LDS.State = dsInsert, 'the row is still being edited');
  LDS.FieldByName('name').AsString := 'Lee';
  LDS.Post;
  Chk.AreEqual(2, LDS.RecordCount, 'one new row, not two');
end;

procedure TJsonDataSetTests.Post_RequiredGiven_Goes;
begin
  var LDS := autofree TJsonDataSet.Create(nil);
  LDS.AttachJson('[{"id":1,"name":"Kim"}]');
  LDS.Open;
  LDS.FieldByName('id').Required := True;
  LDS.FieldByName('name').Required := True;
  LDS.AppendRecord([2, 'Lee']);
  LDS.Edit;
  LDS.FieldByName('name').AsString := 'Park';
  LDS.Post;
  Chk.AreEqual('Park', LDS.FieldByName('name').AsString, 'saved');
  Chk.AreEqual(2, LDS.RecordCount, 'rows');
end;

procedure TJsonDataSetTests.Post_RequiredUntouchedInAnOldRow_IsRefused;
begin
  // TQuery 와 같다 — 앱이 필수로 정한 필드는 손대지 않았어도 비어 있으면 막는다
  var LDS := autofree TJsonDataSet.Create(nil);
  LDS.AttachJson('[{"id":1,"name":"Kim"},{"id":2,"name":null}]');
  LDS.Open;
  LDS.FieldByName('name').Required := True;
  LDS.Next;
  LDS.Edit;
  LDS.FieldByName('id').AsInteger := 3;
  Chk.WillRaise(
    procedure
    begin
      LDS.Post;
    end, EDatabaseError, 'the name is empty');
end;

function TJsonDataSetTests.MakePeopleJson: string;
begin
  Result := '''
    [
      {"id":3, "name":"cherry", "price":30.5, "active":true},
      {"id":1, "name":"Apple",  "price":10.5, "active":false},
      {"id":2, "name":"banana", "price":10.5, "active":true}
    ]
    ''';
end;

procedure TJsonDataSetTests.FilterByValue(ADataSet: TDataSet; var AAccept: Boolean);
begin
  AAccept := ADataSet.FieldByName('id').AsLargeInt >= FFilterMin;
end;

procedure TJsonDataSetTests.AttachArray_Owned_OpensAndReads;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    var LArr := TJsonArray.Create;
    var LObj := LArr.AddObject;
    LObj.L['id'] := 7;
    LObj.S['name'] := 'solo';
    LDs.AttachArray(LArr, True);
    Chk.IsTrue(LDs.OwnsJson, '소유 부착');
    LDs.Open;
    Chk.AreEqual(1, LDs.RecordCount, '1행');
    Chk.AreEqual(7, LDs.FieldByName('id').AsLargeInt, 'id 실값');
    Chk.AreEqual('solo', LDs.FieldByName('name').AsString, 'name 실값');
  finally
    LDs.Free;   // 소유 DOM 은 소멸 시 해제(누수 없음)
  end;
end;

procedure TJsonDataSetTests.AttachArray_NotOwned_DomSurvivesDetach;
var
  LDs: TJsonDataSet;
  LArr: TJsonArray;
begin
  LArr := TJsonArray.Create;
  try
    var LObj := LArr.AddObject;
    LObj.L['id'] := 1;
    LDs := TJsonDataSet.Create(nil);
    try
      LDs.AttachArray(LArr, False);
      Chk.IsFalse(LDs.OwnsJson, '비소유 부착');
      LDs.Open;
      Chk.AreEqual(1, LDs.RecordCount, '1행');
      LDs.DetachJson;
      Chk.IsFalse(LDs.Active, 'Detach 는 자동 Close');
    finally
      LDs.Free;
    end;

    // 비소유 DOM 은 Detach/소멸 후에도 생존해야 한다
    Chk.AreEqual(1, LArr.Count, '원본 DOM 생존');
    Chk.AreEqual(1, LArr.O[0].L['id'], '원본 값 무손상');
  finally
    LArr.Free;
  end;
end;

procedure TJsonDataSetTests.AttachJson_Root_WithRootPath;
var
  LDs: TJsonDataSet;
begin
  var LRoot := TJsonBaseObject.Parse('{"data":{"items":[{"a":1},{"a":2}]}}');
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson(LRoot, 'data.items', True);
    Chk.AreEqual('data.items', LDs.RootPath, '사용 경로 반영');
    LDs.Open;
    Chk.AreEqual(2, LDs.RecordCount, '중첩 배열 2행');
    Chk.AreEqual(1, LDs.FieldByName('a').AsLargeInt, '첫 행 값');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.AttachJson_Text_ParsesAndOpens;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson(MakePeopleJson);
    Chk.IsTrue(LDs.OwnsJson, '텍스트 부착은 항상 소유');
    LDs.Open;
    Chk.AreEqual(3, LDs.RecordCount, '3행');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.AttachJson_Text_BadRootPath_Raises;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    Chk.WillRaise(
      procedure
      begin
        LDs.AttachJson('{"data":{"items":[{"a":1}]}}', 'data.missing');
      end, EDatabaseError, '없는 경로는 예외');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Attach_WhileOpen_Raises;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson('[{"a":1}]');
    LDs.Open;
    Chk.WillRaise(
      procedure
      begin
        LDs.AttachJson('[{"b":2}]');
      end, EDatabaseError, '열린 상태 Attach 는 예외');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Infer_Types_IntFloatBoolString;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson(MakePeopleJson);
    LDs.Open;
    Chk.AreEqual(ftLargeint, LDs.FieldByName('id').DataType, 'jdtInt→ftLargeint');
    Chk.AreEqual(ftWideString, LDs.FieldByName('name').DataType, 'jdtString→ftWideString');
    Chk.AreEqual(20, LDs.FieldByName('name').Size, '샘플 최대 길이 6 → 최소 20 적용');
    Chk.AreEqual(ftFloat, LDs.FieldByName('price').DataType, 'jdtFloat→ftFloat');
    Chk.AreEqual(ftBoolean, LDs.FieldByName('active').DataType, 'jdtBool→ftBoolean');

    // 실값 검증(첫 행 = 원 순서)
    Chk.AreEqual(3, LDs.FieldByName('id').AsLargeInt, 'id');
    Chk.AreEqual('cherry', LDs.FieldByName('name').AsString, 'name');
    Chk.AreEqual(30.5, LDs.FieldByName('price').AsFloat, 0.0001, 'price');
    Chk.IsTrue(LDs.FieldByName('active').AsBoolean, 'active');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Infer_MixedType_FallsBackToString;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson('[{"v":1},{"v":"abc"},{"v":true}]');
    LDs.Open;
    Chk.AreEqual(ftWideString, LDs.FieldByName('v').DataType, '혼합 타입 → 문자열 폴백');
    Chk.AreEqual('1', LDs.FieldByName('v').AsString, '정수 값의 문자열 표시');
    LDs.Next;
    Chk.AreEqual('abc', LDs.FieldByName('v').AsString, '문자열 값');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Infer_IsoDate_DetectsDateTime;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson('[{"created":"2024-03-15T10:30:00"},{"created":"2025-01-02T00:00:00"}]');
    LDs.Open;
    Chk.AreEqual(ftDateTime, LDs.FieldByName('created').DataType, 'ISO8601 전량 매치 → ftDateTime');
    Chk.AreEqual(EncodeDate(2024, 3, 15) + EncodeTime(10, 30, 0, 0),
      LDs.FieldByName('created').AsDateTime, 1E-6, 'ISO 실값 파싱');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Infer_IsoDate_DisabledStaysString;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.DetectIso8601Dates := False;
    LDs.AttachJson('[{"created":"2024-03-15T10:30:00"}]');
    LDs.Open;
    Chk.AreEqual(ftWideString, LDs.FieldByName('created').DataType, '감지 비활성 → 문자열 유지');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Infer_MissingKey_ReadsNull;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson('[{"a":1,"b":"x"},{"a":2},{"a":3,"b":null}]');
    LDs.Open;
    Chk.IsFalse(LDs.FieldByName('b').IsNull, '1행 b 존재');
    LDs.Next;
    Chk.IsTrue(LDs.FieldByName('b').IsNull, '부재키 → Null');
    LDs.Next;
    Chk.IsTrue(LDs.FieldByName('b').IsNull, '명시 null → Null');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Infer_KeyOutsideSample_Ignored;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.SchemaSampleCount := 2;
    LDs.AttachJson('[{"a":1},{"a":2},{"a":3,"extra":"hidden"}]');
    LDs.Open;
    Chk.AreEqual(1, LDs.FieldCount, '샘플 밖 신규키는 필드 미생성');
    Chk.IsNull(LDs.FindField('extra'), 'extra 필드 없음');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.FieldDefs_Manual_Preserved;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson('[{"id":1,"name":"a","skip":true}]');
    // 수동 정의 — id 를 ftInteger 로 좁히고 skip 은 제외
    LDs.FieldDefs.Add('id', ftInteger);
    LDs.FieldDefs.Add('name', ftWideString, 10);
    LDs.Open;
    Chk.AreEqual(2, LDs.FieldCount, '수동 FieldDefs 그대로(추론 안 함)');
    Chk.AreEqual(ftInteger, LDs.FieldByName('id').DataType, '수동 타입 유지');
    Chk.AreEqual(1, LDs.FieldByName('id').AsInteger, 'ftInteger 로도 읽힘');
    Chk.IsNull(LDs.FindField('skip'), '정의 안 한 키는 노출 안 됨');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Sort_MultiKey_Desc;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson(MakePeopleJson);
    LDs.Open;
    // price ASC, id DESC — price 10.5 동률 2건은 id 내림차순
    LDs.IndexFieldNames := 'price;id DESC';
    Chk.AreEqual(3, LDs.RecordCount, '행수 불변(인덱스 재배열만)');
    Chk.AreEqual(2, LDs.FieldByName('id').AsLargeInt, '1위: price 10.5, id 2');
    LDs.Next;
    Chk.AreEqual(1, LDs.FieldByName('id').AsLargeInt, '2위: price 10.5, id 1');
    LDs.Next;
    Chk.AreEqual(3, LDs.FieldByName('id').AsLargeInt, '3위: price 30.5');

    // 정렬 해제 → 원 순서 복귀
    LDs.IndexFieldNames := '';
    LDs.First;
    Chk.AreEqual(3, LDs.FieldByName('id').AsLargeInt, '정렬 해제 후 원 순서');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Sort_CaseSensitivity;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson(MakePeopleJson);
    LDs.Open;
    // CS(기본): 서수 비교 — 대문자 'Apple' 이 소문자보다 앞
    LDs.IndexFieldNames := 'name';
    Chk.AreEqual('Apple', LDs.FieldByName('name').AsString, 'CS 1위');

    // CIS: 대소문자 무시 — 알파벳순 Apple, banana, cherry
    LDs.IndexFieldNames := 'name DESC CIS';
    Chk.AreEqual('cherry', LDs.FieldByName('name').AsString, 'CIS DESC 1위');
    LDs.Next;
    Chk.AreEqual('banana', LDs.FieldByName('name').AsString, 'CIS DESC 2위');
    LDs.Next;
    Chk.AreEqual('Apple', LDs.FieldByName('name').AsString, 'CIS DESC 3위');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Locate_PartialKey_CaseInsensitive;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson(MakePeopleJson);
    LDs.Open;
    Chk.IsTrue(LDs.Locate('name', 'BA', [loPartialKey, loCaseInsensitive]), '부분키+CI 검색 성공');
    Chk.AreEqual(2, LDs.FieldByName('id').AsLargeInt, 'banana 행으로 이동');
    Chk.IsFalse(LDs.Locate('name', 'BA', []), '완전일치+CS 는 실패');

    // 다중키 Locate
    Chk.IsTrue(LDs.Locate('price;active', VarArrayOf([10.5, False]), []), '다중키 검색');
    Chk.AreEqual(1, LDs.FieldByName('id').AsLargeInt, 'Apple 행');

    // Lookup — 커서 보존 확인용 값 반환
    var LName := LDs.Lookup('id', 3, 'name');
    Chk.AreEqual('cherry', string(LName), 'Lookup 결과');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Filter_OnFilterRecord_RebuildsView;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson(MakePeopleJson);
    LDs.OnFilterRecord := FilterByValue;
    FFilterMin := 2;
    LDs.Open;
    Chk.AreEqual(3, LDs.RecordCount, 'Filtered=False 면 전체');
    LDs.Filtered := True;
    Chk.AreEqual(2, LDs.RecordCount, 'id>=2 만 2행');
    Chk.AreEqual(3, LDs.FieldByName('id').AsLargeInt, '필터 후 첫 행');
    LDs.Filtered := False;
    Chk.AreEqual(3, LDs.RecordCount, '해제 시 전체 복귀');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.ObjectCell_ReadsSerializedText;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson('[{"id":1,"meta":{"a":1,"b":"x"},"tags":[1,2,3]}]');
    LDs.Open;
    Chk.AreEqual(ftWideString, LDs.FieldByName('meta').DataType, 'jdtObject → 문자열 필드');
    Chk.AreEqual('{"a":1,"b":"x"}', LDs.FieldByName('meta').AsString, '오브젝트 셀 = 직렬화 텍스트');
    Chk.AreEqual('[1,2,3]', LDs.FieldByName('tags').AsString, '배열 셀 = 직렬화 텍스트');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.ReadOnly_EditRaises;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.ReadOnly := True;
    LDs.AttachJson('[{"a":1}]');
    LDs.Open;
    Chk.IsFalse(LDs.CanModify, 'ReadOnly=True 는 편집 불가');
    Chk.WillRaise(
      procedure
      begin
        LDs.Edit;
      end, EDatabaseError, 'Edit 는 예외');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Default_ReadOnlyFalse_CanModifyTrue;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson('[{"a":1}]');
    LDs.Open;
    Chk.IsFalse(LDs.ReadOnly, 'ReadOnly 기본값 False');
    Chk.IsTrue(LDs.CanModify, '기본값에서는 편집 가능(부착 DOM 존재)');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Edit_Post_WritesThroughToDom;
var
  LDs: TJsonDataSet;
  LArr: TJsonArray;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LArr := TJsonArray.Create;
    var LObj := LArr.AddObject;
    LObj.L['id'] := 1;
    LObj.S['name'] := 'old';
    LDs.AttachArray(LArr, True);
    LDs.Open;

    LDs.Edit;
    LDs.FieldByName('name').AsString := 'new';
    LDs.Post;

    Chk.AreEqual('new', LDs.FieldByName('name').AsString, '커서 값 반영');
    Chk.AreEqual('new', LArr.O[0].S['name'], 'DOM 직접 반영(write-through)');
    Chk.AreEqual(1, LArr.O[0].L['id'], '건드리지 않은 필드는 불변');
    Chk.AreEqual(1, LDs.ChangeCount, '수정 1건 추적');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Edit_TypeCoercion_NumericIntoStringField;
var
  LDs: TJsonDataSet;
  LArr: TJsonArray;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LArr := TJsonArray.Create;
    var LObj := LArr.AddObject;
    LObj.L['id'] := 1;
    LObj.S['name'] := 'old';
    LDs.AttachArray(LArr, True);
    LDs.Open;

    // 문자열 필드에 정수 대입 — TField.AsInteger(TStringField)가 IntToStr 경유로 변환한 뒤
    //   SetFieldData 에 문자열 버퍼를 넘긴다(관용 변환, 예외 없음)
    LDs.Edit;
    LDs.FieldByName('name').AsInteger := 42;
    LDs.Post;

    Chk.AreEqual('42', LDs.FieldByName('name').AsString, '문자열로 강제 변환');
    Chk.AreEqual('42', LArr.O[0].S['name'], 'DOM 도 문자열로 기록');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Edit_Post_NullRoundTrip;
var
  LDs: TJsonDataSet;
  LArr: TJsonArray;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LArr := TJsonArray.Create;
    var LObj := LArr.AddObject;
    LObj.L['id'] := 1;
    LObj.S['name'] := 'old';
    LDs.AttachArray(LArr, True);
    LDs.Open;

    LDs.Edit;
    LDs.FieldByName('name').Clear;   // TField.Clear → SetFieldData(nil)
    LDs.Post;

    Chk.IsTrue(LDs.FieldByName('name').IsNull, '커서에서도 Null');
    Chk.IsTrue(LArr.O[0].IsNull('name'), 'DOM 에 명시적 null 기록');

    // 되돌려 쓰기 — null → 실값 왕복
    LDs.Edit;
    LDs.FieldByName('name').AsString := 'restored';
    LDs.Post;
    Chk.AreEqual('restored', LArr.O[0].S['name'], 'null 이후 재기록도 정상 반영');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Insert_Append_AddsRowToDom;
var
  LDs: TJsonDataSet;
  LArr: TJsonArray;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LArr := TJsonArray.Create;
    var LObj := LArr.AddObject;
    LObj.L['id'] := 1;
    LObj.S['name'] := 'first';
    LDs.AttachArray(LArr, True);
    LDs.Open;

    LDs.Append;
    LDs.FieldByName('id').AsLargeInt := 2;
    LDs.FieldByName('name').AsString := 'second';
    LDs.Post;

    Chk.AreEqual(2, LDs.RecordCount, 'Append 후 2행');
    Chk.AreEqual(2, LArr.Count, 'DOM 배열도 증가');
    Chk.AreEqual(2, LArr.O[1].L['id'], '신규 오브젝트가 DOM 말미에 추가');
    Chk.AreEqual(2, LDs.FieldByName('id').AsLargeInt, '커서가 신규 행으로 이동');

    // Insert — v1 은 커서 위치와 무관하게 배열 말미에 추가(TMemDataset 관례 동일)
    LDs.First;
    LDs.Insert;
    LDs.FieldByName('id').AsLargeInt := 3;
    LDs.FieldByName('name').AsString := 'third';
    LDs.Post;

    Chk.AreEqual(3, LDs.RecordCount, 'Insert 후 3행');
    Chk.AreEqual(3, LArr.Count, 'DOM 배열 3');
    Chk.AreEqual(3, LArr.O[2].L['id'], 'Insert 도 DOM 말미에 추가');
    Chk.AreEqual(2, LDs.ChangeCount, '삽입 2건 추적');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Delete_ShrinksArrayAndReindexesView;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson(MakePeopleJson);   // 원 순서: id 3,1,2
    LDs.Open;
    LDs.Next;
    Chk.AreEqual(1, LDs.FieldByName('id').AsLargeInt, '삭제 대상 확인(2번째 행)');
    LDs.Delete;

    Chk.AreEqual(2, LDs.RecordCount, '2행 남음(배열 축소)');
    Chk.AreEqual(2, LDs.FieldByName('id').AsLargeInt, '삭제 후 다음 행으로 커서 이동');

    LDs.First;
    Chk.AreEqual(3, LDs.FieldByName('id').AsLargeInt, '1행: id=3 그대로');
    LDs.Next;
    Chk.AreEqual(2, LDs.FieldByName('id').AsLargeInt, '2행: 인덱스 시프트로 당겨진 id=2');
    Chk.AreEqual(1, LDs.ChangeCount, '삭제 1건 추적');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.ChangesToJson_ThreeGroups_And_InsertedStaysAfterEdit;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson(MakePeopleJson);
    LDs.Open;

    // 수정
    LDs.Locate('id', 1, []);
    LDs.Edit;
    LDs.FieldByName('name').AsString := 'Apple2';
    LDs.Post;

    // 삽입
    LDs.Append;
    LDs.FieldByName('id').AsLargeInt := 99;
    LDs.FieldByName('name').AsString := 'ninety-nine';
    LDs.FieldByName('price').AsFloat := 1.0;
    LDs.FieldByName('active').AsBoolean := True;
    LDs.Post;

    // 삭제
    LDs.Locate('id', 3, []);
    LDs.Delete;

    Chk.AreEqual(3, LDs.ChangeCount, '수정1 + 삽입1 + 삭제1');

    var LChanges := LDs.ChangesToJson;
    try
      Chk.AreEqual(1, LChanges.A['inserted'].Count, 'inserted 1건');
      Chk.AreEqual(1, LChanges.A['updated'].Count, 'updated 1건');
      Chk.AreEqual(1, LChanges.A['deleted'].Count, 'deleted 1건');
      Chk.AreEqual(99, LChanges.A['inserted'].O[0].L['id'], '삽입 페이로드 값');
      Chk.AreEqual('Apple2', LChanges.A['updated'].O[0].S['name'], '수정 페이로드 값');
      Chk.AreEqual(3, LChanges.A['deleted'].O[0].L['id'], '삭제 페이로드 값');
    finally
      LChanges.Free;
    end;

    // 삽입 직후 그 행을 다시 수정해도 inserted 유지(updated 로 이중 집계되지 않음)
    LDs.Locate('id', 99, []);
    LDs.Edit;
    LDs.FieldByName('name').AsString := 'renamed';
    LDs.Post;

    Chk.AreEqual(3, LDs.ChangeCount, '삽입 행 후속 수정은 건수 불변(inserted 유지)');

    var LChanges2 := LDs.ChangesToJson;
    try
      Chk.AreEqual(1, LChanges2.A['inserted'].Count, '여전히 inserted 1건');
      Chk.AreEqual(1, LChanges2.A['updated'].Count, 'updated 여전히 1건(삽입행 미포함)');
      Chk.AreEqual('renamed', LChanges2.A['inserted'].O[0].S['name'], '삽입 그룹에 최신값 반영');
    finally
      LChanges2.Free;
    end;
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.ChangesToJson_ClonesAreIndependent;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson(MakePeopleJson);
    LDs.Open;
    LDs.Locate('id', 1, []);
    LDs.Edit;
    LDs.FieldByName('name').AsString := 'Apple2';
    LDs.Post;

    var LSnapshot := LDs.ChangesToJson;
    try
      Chk.AreEqual('Apple2', LSnapshot.A['updated'].O[0].S['name'], '최초 스냅샷 값');

      // 원본을 추가로 수정
      LDs.Locate('id', 1, []);
      LDs.Edit;
      LDs.FieldByName('name').AsString := 'Apple3';
      LDs.Post;

      // 이미 얻은 스냅샷(복제본)은 이후 수정과 무관하게 불변
      Chk.AreEqual('Apple2', LSnapshot.A['updated'].O[0].S['name'], '스냅샷 불변(복제본 독립성)');

      var LFresh := LDs.ChangesToJson;
      try
        Chk.AreEqual('Apple3', LFresh.A['updated'].O[0].S['name'], '새 스냅샷은 최신값 반영');
      finally
        LFresh.Free;
      end;
    finally
      LSnapshot.Free;
    end;
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.ClearChanges_ResetsTracking;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson(MakePeopleJson);
    LDs.Open;
    LDs.Locate('id', 1, []);
    LDs.Edit;
    LDs.FieldByName('name').AsString := 'X';
    LDs.Post;
    Chk.AreEqual(1, LDs.ChangeCount, '수정 1건');

    LDs.ClearChanges;
    Chk.AreEqual(0, LDs.ChangeCount, 'ClearChanges 후 0');

    var LChanges := LDs.ChangesToJson;
    try
      Chk.AreEqual(0, LChanges.A['inserted'].Count, '빈 inserted');
      Chk.AreEqual(0, LChanges.A['updated'].Count, '빈 updated');
      Chk.AreEqual(0, LChanges.A['deleted'].Count, '빈 deleted');
    finally
      LChanges.Free;
    end;
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.ObjectCell_EditRaises;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson('[{"id":1,"meta":{"a":1}}]');
    LDs.Open;
    LDs.Edit;
    Chk.WillRaise(
      procedure
      begin
        LDs.FieldByName('meta').AsString := 'x';
      end, EDatabaseError, '중첩 오브젝트 셀 편집 시도는 예외');
    LDs.Cancel;
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.UnownedAttach_Edit_ReflectsInExternalDom;
var
  LDs: TJsonDataSet;
  LArr: TJsonArray;
begin
  LArr := TJsonArray.Create;
  try
    var LObj := LArr.AddObject;
    LObj.L['id'] := 1;
    LObj.S['name'] := 'orig';

    LDs := TJsonDataSet.Create(nil);
    try
      LDs.AttachArray(LArr, False);
      LDs.Open;
      LDs.Edit;
      LDs.FieldByName('name').AsString := 'mutated';
      LDs.Post;
      LDs.Close;
    finally
      LDs.Free;
    end;

    // 비소유 DOM 은 write-through 로 원본이 그대로 변형된다(수명 계약 doc 참조)
    Chk.AreEqual('mutated', LArr.O[0].S['name'], '비소유 DOM 도 편집이 반영됨');
  finally
    LArr.Free;
  end;
end;

procedure TJsonDataSetTests.Navigation_RecNoAndBookmark;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson(MakePeopleJson);
    LDs.Open;
    LDs.Next;
    Chk.AreEqual(2, LDs.RecNo, 'RecNo 1-based');
    var LBookmark := LDs.Bookmark;
    LDs.Last;
    Chk.AreEqual(3, LDs.RecNo, 'Last');
    LDs.Bookmark := LBookmark;
    Chk.AreEqual(2, LDs.RecNo, '북마크 복귀');
    Chk.AreEqual(1, LDs.FieldByName('id').AsLargeInt, '복귀 행 값');
    LDs.RecNo := 1;
    Chk.AreEqual(3, LDs.FieldByName('id').AsLargeInt, 'SetRecNo');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Changes_InsertThenDelete_Phantom;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson(MakePeopleJson);
    LDs.Open;

    // 삽입
    LDs.Append;
    LDs.FieldByName('id').AsLargeInt := 99;
    LDs.FieldByName('name').AsString := 'phantom';
    LDs.FieldByName('price').AsFloat := 9.9;
    LDs.FieldByName('active').AsBoolean := True;
    LDs.Post;

    Chk.AreEqual(1, LDs.ChangeCount, '삽입 1건 추적');

    // 갓 삽입한 행을 다시 삭제 = insert→delete phantom. 서버에 전송된 적 없으므로
    //   FInserted 에서만 제거되고 FDeleted 로 추적하지 않는다(조용한 해제).
    LDs.Locate('id', 99, []);
    LDs.Delete;

    Chk.AreEqual(0, LDs.ChangeCount, '팬텀 삭제는 추적 상태 원래대로');

    var LChanges := LDs.ChangesToJson;
    try
      Chk.AreEqual(0, LChanges.A['inserted'].Count, 'inserted 비움');
      Chk.AreEqual(0, LChanges.A['updated'].Count, 'updated 비움');
      Chk.AreEqual(0, LChanges.A['deleted'].Count, 'deleted 비움');
    finally
      LChanges.Free;
    end;
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Changes_EditThenDelete_MovesToDeleted;
var
  LDs: TJsonDataSet;
begin
  LDs := TJsonDataSet.Create(nil);
  try
    LDs.AttachJson(MakePeopleJson);
    LDs.Open;

    // 기존 행 편집
    LDs.Locate('id', 2, []);
    LDs.Edit;
    LDs.FieldByName('name').AsString := 'banana-edited';
    LDs.Post;

    Chk.AreEqual(1, LDs.ChangeCount, '편집 1건 추적(updated)');

    // 편집한 행을 다시 삭제. updated 에서 제거되고 deleted 로 이동
    //   (양쪽 중복 없음, 삭제 그룹에만 남음).
    LDs.Delete;

    Chk.AreEqual(1, LDs.ChangeCount, '삭제로 1건 유지(updated→deleted 전이)');

    var LChanges := LDs.ChangesToJson;
    try
      Chk.AreEqual(0, LChanges.A['inserted'].Count, 'inserted 비움');
      Chk.AreEqual(0, LChanges.A['updated'].Count, 'updated 비움(전이됨)');
      Chk.AreEqual(1, LChanges.A['deleted'].Count, 'deleted 1건만');

      // 삭제 그룹의 페이로드가 정확한지 확인
      var LDeleted := LChanges.A['deleted'].O[0];
      Chk.AreEqual(2, LDeleted.L['id'], '삭제 페이로드 id=2');
      Chk.AreEqual('banana-edited', LDeleted.S['name'], '삭제 페이로드가 편집된 값을 담음');
    finally
      LChanges.Free;
    end;
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.Sort_Decimal_IsNumeric;
begin
  var LDs := TJsonDataSet.Create(nil);
  try
    var LDef := LDs.FieldDefs.AddFieldDef;
    LDef.Name := 'AMT';
    LDef.DataType := ftFMTBcd;
    LDef.Precision := 18;
    LDef.Size := 2;
    LDs.AttachJson('[{"AMT":10},{"AMT":9.5},{"AMT":100}]');
    LDs.IndexFieldNames := 'AMT';
    LDs.Open;
    Chk.AreEqual(9.5, LDs.FieldByName('AMT').AsFloat, 1E-9, '첫 행');
    LDs.Next;
    Chk.AreEqual(10.0, LDs.FieldByName('AMT').AsFloat, 1E-9, '둘째 행 — 글자 순(10, 100, 9.5)이 아니다');
    LDs.Next;
    Chk.AreEqual(100.0, LDs.FieldByName('AMT').AsFloat, 1E-9, '셋째 행');
  finally
    LDs.Free;
  end;
end;

procedure TJsonDataSetTests.ReplaceCurrentRowValues_CopiesVerbatim_NoChangeTracked;
begin
  var LArr := TJsonArray.Create;
  try
    var LRow := LArr.AddObject;
    LRow.L['ID'] := 1;
    LRow.S['UPDATED_AT'] := '2026-09-25T00:00:00.000Z';
    LRow.F['AMT'] := 1;
    var LDs := TJsonDataSet.Create(nil);
    try
      LDs.FieldDefs.Add('ID', ftLargeint);
      LDs.FieldDefs.Add('UPDATED_AT', ftDateTime);
      var LDef := LDs.FieldDefs.AddFieldDef;
      LDef.Name := 'AMT';
      LDef.DataType := ftFMTBcd;
      LDef.Precision := 15;
      LDef.Size := 2;
      LDs.AttachArray(LArr, False);
      LDs.Open;

      var LSrc := ParseObj('{"ID":7,"UPDATED_AT":"2026-09-25T01:02:03.004Z","AMT":12.5,"EXTRA":"x"}');
      try
        TJsonDataSetAccess(LDs).ReplaceCurrentRowValues(LSrc);
      finally
        LSrc.Free;
      end;

      Chk.AreEqual(0, LDs.ChangeCount, '서버 값 반영은 변경이 아니다');
      Chk.AreEqual(7, LDs.FieldByName('ID').AsLargeInt, '커서가 새 값을 본다');
      Chk.AreEqual('2026-09-25T01:02:03.004Z', LArr.O[0].S['UPDATED_AT'], '글자 그대로 — 동시 수정 열쇠가 바뀌지 않는다');
      Chk.IsFalse(LArr.O[0].Contains('EXTRA'), '필드에 없는 키는 싣지 않는다');
    finally
      LDs.Free;
    end;
  finally
    LArr.Free;
  end;
end;

initialization
  RegisterTest(TJsonDataSetTests);

end.
