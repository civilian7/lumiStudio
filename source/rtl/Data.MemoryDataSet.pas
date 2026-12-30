{*******************************************************************************
  Data.MemoryDataSet — TCustomMemoryDataSet / TMemoryDataSet

  계층:
    TCustomMemoryDataSet (variant 행 기반 양방향 베이스)
      ├─ TMemoryDataSet     (메모리 DataSet, 팔레트 노출 — 자손 클래스 = 베이스)
      └─ TQuery       (Data.Sql.Components, Connection+SQL+ApplyUpdates)

  설계 요점
    - 행 저장: TList<TArray<Variant>> — 가변 길이 자연 지원, NULL=VarIsNull
    - 편집/Insert/Delete/Cancel 정상 동작 (풀 누수 없음)
    - Delta 추적: TList<TRowUpdateStatus> + TDictionary<Int,TMemoryRow> 원본 스냅샷
    - Bookmark = Int64 raw row index
    - Visible 매핑(FVisible) 으로 Sort/Filter/Delete 표현
*******************************************************************************}
unit Data.MemoryDataSet;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.Math,
  System.StrUtils,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.SyncObjs,
  Data.DB,
  Data.CalcRows,
  Data.RowBatch,
  Data.FmtBcd,   // TBcd — TSortCell/TPreparedKey(정렬/Locate 사전추출 캐시) 필드 시그니처에 필요
  System.Json,      // TJsonObject — BuildJsonDatasetBody/ApplyJsonDatasetBody 시그니처에 필요(Phase 3 T2)
  System.Xml.Api;   // HXmlNode — LoadXmlDatasetNode(중첩 XML 재귀 파서) 시그니처에 필요(Phase 3 T2)
{$ENDREGION}

resourcestring
  // 필터식 파서가 알리는 사유 — 바깥 프레임(SFilterExpressionError)이 이미
  // 번역되는데 안쪽 사유만 한글로 고정돼 있었다.
  SFilterExprSurplusToken = '식이 끝난 뒤 잉여 토큰이 있습니다';
  SFilterExprUnterminatedString = '문자열 리터럴이 닫히지 않았습니다';
  SFilterExprUnclosedBracket = '"]" 가 닫히지 않았습니다';
  SFilterExprOperandExpected = '값(필드, 리터럴, 함수, 식)이 와야 합니다';
  SFilterExprCloseParenExpected = '")" 가 필요합니다';
  SFilterExprIsNullFieldOnly = 'IS NULL 은 필드가 든 식에만 적용할 수 있습니다';
  SFilterExprIsNotNullExpected = 'IS 다음에는 [NOT] NULL 이 와야 합니다';
  SFilterExprLikeAfterNot = 'NOT 다음에는 LIKE, IN, BETWEEN 이 와야 합니다';
  SFilterExprLikeLeftField = 'LIKE 좌변은 필드나 문자열 식이어야 합니다';
  SFilterExprLikePatternString = 'LIKE 패턴은 문자열 리터럴이어야 합니다';
  SFilterExprLikeNestedDataSet = '중첩 데이터셋 필드는 LIKE 에 사용할 수 없습니다';
  SFilterExprCompareOpExpected = '비교 연산자(= <> < <= > >=)가 와야 합니다';
  SFilterExprUnexpectedChar = '예상치 못한 문자 "%s"';
  SFilterExprFieldNotFound = '필드 "%s" 없음';
  SFilterExprUnknownFunction = '모르는 함수 "%s"';
  SFilterExprArgumentCount = '%s 의 인수 개수가 맞지 않습니다';
  SFilterExprTypeMismatch = '타입이 다른 값은 함께 계산하거나 비교할 수 없습니다';
  SFilterExprNotNumber = '"%s" 은(는) 숫자가 아닙니다';
  SFilterExprNotDate = '"%s" 은(는) 날짜가 아닙니다';
  SFilterExprNullInList = 'IN 목록에는 NULL 을 넣을 수 없습니다 — IS NULL 을 쓰십시오';
  SFilterExprListExpected = 'IN 다음에는 괄호로 묶은 목록이 와야 합니다';
  SFilterExprBetweenAndExpected = 'BETWEEN 의 두 값 사이에는 AND 가 와야 합니다';
  SFilterExprCompareNeedsField = '비교의 한쪽은 필드여야 합니다';
  SFilterExprCompareNestedDataSet = '중첩 데이터셋 필드는 비교 연산자에 사용할 수 없습니다(IS [NOT] NULL 은 허용)';
  SStringStorageChangeBlockedByRows = 'StringStorage: 행이 있는 상태에서는 변경할 수 없습니다 — Clear 후 변경하세요';
  SFilterExpressionError = '필터 식 오류(위치 %d): %s';
  SAggregateExpressionError = '집계 식 "%s" 오류(위치 %d): %s';
  SFilterExprFieldOutsideTotal = '필드 "%s" 은(는) SUM, AVG, MIN, MAX, COUNT 안에 있어야 합니다';
  SFilterExprTotalInTotal = '집계 함수 안에 집계 함수를 넣을 수 없습니다';
  SFilterExprTotalExpected = 'SUM, AVG, MIN, MAX, COUNT 가운데 하나는 있어야 합니다';
  SDefaultExpressionError = '필드 "%s" 의 DefaultExpression "%s" 오류: %s';
  SConstraintExpressionError = '%s 의 조건 "%s" 오류: %s';
  SConstraintFieldFailed = '필드 "%s" 의 값이 조건에 맞지 않습니다: %s';
  SConstraintRowFailed = '레코드가 조건에 맞지 않습니다: %s';
  SDefaultExprPlace = '%s (위치 %d)';
  SDefaultExprNameUnknown = '모르는 이름 "%s" — 글자는 작은따옴표로 묶습니다. 다른 필드는 쓸 수 없습니다';
  SDefaultExprTooLong = '값 "%s" 이(가) 필드의 크기를 넘습니다';
  SDefaultExprUnsupportedType = '이 타입의 필드에는 쓸 수 없습니다';
  SUnsupportedFieldType = '지원하지 않는 필드 타입: %s (%s)';
  SAppendRowValueCountMismatch = 'AppendRow: %d 개 값 기대, %d 개 받음';
  SCloneStructureChangeNotAllowedClear = '클론에서는 구조 변경(Clear)이 불가합니다 — 원본에서 수행하세요';
  SCloneExistsStructureChangeBlockedClear = '클론이 존재하는 동안에는 구조 변경(Clear)이 불가합니다 — 공유 데이터코어 보호';
  SDeletedRowNotEditable = '삭제된 행은 편집/삭제할 수 없습니다 (StatusFilter 열람 전용)';
  SAggregateFieldNotFound = '집계 대상 필드 없음: %s';
  SNestedDataSetFieldNotAggregatable = '중첩 데이터셋 필드는 집계에 사용할 수 없습니다: %s';
  SAggregatesFieldNotFound = 'Aggregates: 필드 "%s" 없음(항목 "%s")';
  SAggregatesGroupingLevelExceedsSortKeys = 'Aggregates: GroupingLevel(%d) 이 활성 정렬 키 수(%d) 초과(항목 "%s")';
  SAggregateValueItemNotFound = 'AggregateValue: 항목 "%s" 없음';
  SNestedDataSetFieldNotFound = 'NestedDataSet: 필드 "%s" 없음';
  SNestedDataSetFieldNotDataSetType = 'NestedDataSet: 필드 "%s" 은 ftDataSet 타입이 아닙니다';
  SNestedDataSetNoActiveRow = 'NestedDataSet: 현재 활성 행이 없습니다(BOF/EOF)';
  SSetRowValuesRawIndexOutOfRange = 'SetRowValues: raw 인덱스 범위 초과(%d)';
  SSetRowValuesCountMismatch = 'SetRowValues: 값 개수(%d)가 스키마 필드 수(%d)와 다릅니다';
  SSavePointInvalidFuture = '무효한 세이브포인트 %d (현재 %d — 미래 지점)';
  SSavePointInvalidatedByJournal = '무효화된 세이브포인트 %d (저널이 병합/취소로 정리됨)';
  SCloneStructureChangeNotAllowedAddField = '클론에서는 구조 변경(AddField)이 불가합니다 — 원본에서 수행하세요';
  SCloneExistsStructureChangeBlockedAddField = '클론이 존재하는 동안에는 구조 변경(AddField)이 불가합니다 — 공유 데이터코어 보호';
  SSchemaChangeNotAllowedWhileEditing = '편집 중에는 스키마를 변경할 수 없습니다';
  SSchemaChangeBlockedByPendingChanges = '미적용 변경이 있어 스키마 변경 불가 — MergeChangeLog/CancelUpdates 먼저 호출하세요';
  SFieldAlreadyExists = '필드 "%s" 이미 존재';
  SUnsupportedFieldTypeForField = '지원하지 않는 필드 타입 (필드 "%s")';
  SCloneStructureChangeNotAllowedDeleteField = '클론에서는 구조 변경(DeleteField)이 불가합니다 — 원본에서 수행하세요';
  SCloneExistsStructureChangeBlockedDeleteField = '클론이 존재하는 동안에는 구조 변경(DeleteField)이 불가합니다 — 공유 데이터코어 보호';
  SFieldNotFound = '필드 "%s" 없음';
  SCloneOfCloneNotSupported = '클론의 클론은 지원하지 않습니다 — 원본에서 CloneCursor 를 호출하세요';
  SCloneCursorNotSupportedWithNestedFields = '중첩 데이터셋(ftDataSet) 필드가 있는 스키마는 CloneCursor 를 지원하지 않습니다';
  SVisibleCellValueRowIndexOutOfRange = 'VisibleCellValue: 표시 행 인덱스 범위 초과(%d, 표시 행 %d개)';
  SVisibleCellValueFieldIndexOutOfRange = 'VisibleCellValue: 필드 인덱스 범위 초과(%d, 필드 %d개)';
  SNestedDataSetFieldNotSortComparable = '중첩 데이터셋 필드는 정렬/비교에 사용할 수 없습니다: %s';
  SNestedDataSetFieldNotRangeComparable = '중첩 데이터셋 필드는 Range/비교에 사용할 수 없습니다: %s';
  SIndexFieldNamesFieldNotFound = 'IndexFieldNames: 필드 "%s" 없음';
  SIndexFieldNamesNestedFieldNotSortable = 'IndexFieldNames: 중첩 데이터셋 필드는 정렬 키로 사용할 수 없습니다: %s';
  SIndexFieldNamesUnknownDirective = 'IndexFieldNames: 알 수 없는 지시어 "%s"';
  SIndexNameFieldNotFound = 'IndexName "%s": 필드 "%s" 없음';
  SIndexNameNestedFieldNotSortable = 'IndexName "%s": 중첩 데이터셋 필드는 정렬 키로 사용할 수 없습니다: %s';
  SAddIndexNameAlreadyRegistered = 'AddIndex: 인덱스 이름 "%s" 이미 등록됨';
  SCopyRowsSourceInvalid = '행을 가져올 데이터셋이 없거나 자기 자신(또는 그 클론)입니다';
  SCopyRowsFieldNotFound = '행 옮기기: 데이터셋 "%s" 에 필드 "%s" 이(가) 없습니다';
  SCopyRowsNoFields = '행 옮기기: 두 데이터셋에 이름이 같은 필드가 없습니다';
  SCopyRowsKeyNeeded = '행 옮기기: 키 필드를 주십시오';
  SCopyRowsKeyAmbiguous = '행 옮기기: 데이터셋 "%s" 에 키가 같은 행이 둘 이상입니다 (%s)';
  SCopyRowsValueLost = '행 옮기기: 필드 "%s" 에 "%s" 을(를) 그대로 담을 수 없습니다';
  SUniqueIndexDuplicate = '인덱스 "%s": 같은 값의 행이 이미 있습니다 (%s)';
  SAddIndexFieldNotFound = 'AddIndex "%s": 필드 "%s" 없음';
  SDeleteIndexNameNotFound = 'DeleteIndex: 인덱스 이름 "%s" 없음';
  SRangeRequiresIndexFieldNames = 'Range 는 IndexFieldNames 설정이 필요합니다';
  SMasterFieldsFieldNotInDetailSchema = 'MasterFields: 필드 "%s" 가 디테일 스키마에 없습니다';
  SNestedDataSetFieldNotLocateKey = '중첩 데이터셋 필드는 Locate/Lookup 키로 사용할 수 없습니다: %s';
  SFieldNotFoundGeneric = '필드를 찾을 수 없습니다: %s';
  SXmlCellValueExceedsBufferLimit = 'XML 셀 값이 버퍼 한계를 초과했습니다';
  STextToCellUnsupportedFieldType = 'TextToCell: 지원하지 않는 필드 타입의 셀 값';
  SWriteCellFieldNotNestedDataSetHolder = 'WriteCell: 필드 "%s" 의 값이 중첩 데이터셋 홀더가 아닙니다';
  SCellToTextUnsupportedFieldType = 'CellToText: 필드 "%s" 은 지원하지 않는 타입';
  SLoadFromXmlRootElementMismatch = 'LoadFromXML: <dataset> 여야 하는데 <%s> 입니다';
  SLoadFromXmlSchemaMissing = 'LoadFromXML: XML 에 schema 가 없습니다';
  SLoadFromXmlUnknownFieldType = 'LoadFromXML: 필드 "%s" 의 알 수 없는 타입 "%s"';
  SLoadFromXmlUnknownField = 'LoadFromXML: 알 수 없는 필드 "%s"';
  SLoadFromXmlNestedDataSetNodeMissing = 'LoadFromXML: 필드 "%s" 의 중첩 <dataset> 노드가 없습니다';
  SLoadFromXmlDocumentCreateFailed = 'LoadFromXML: XML 문서 생성 실패';
  SLoadFromXmlParseError = 'LoadFromXML: XML 파싱 오류 (%d): %s';
  SLoadFromXmlRootElementMissing = 'LoadFromXML: 루트 엘리먼트가 없습니다';
  SSaveToJsonUnsupportedFieldType = 'SaveToJSON: 필드 "%s" 은 지원하지 않는 타입';
  SLoadFromJsonUnsupportedFieldType = 'LoadFromJSON: 지원하지 않는 필드 타입의 셀 값';
  SLoadFromJsonSchemaMissing = 'LoadFromJSON: JSON 에 schema 가 없습니다';
  SLoadFromJsonRowsMissing = 'LoadFromJSON: JSON 에 rows 가 없습니다';
  SLoadFromJsonUnknownFieldType = 'LoadFromJSON: 필드 "%s" 의 알 수 없는 타입 "%s"';
  SLoadFromJsonRootNotObject = 'LoadFromJSON: 루트가 JSON 객체가 아닙니다';
  SLoadFromCsvInvalidQuoteMidField = 'LoadFromCSV: 필드 중간에 잘못된 인용 부호(")가 있습니다';
  SLoadFromCsvUnterminatedQuotedField = 'LoadFromCSV: 종결되지 않은 인용 필드입니다';
  SSaveToCsvNestedFieldNotExportable = 'SaveToCSV: 중첩 데이터셋 필드는 CSV 로 내보낼 수 없습니다: %s';
  SLoadFromCsvHeaderRowMissing = 'LoadFromCSV: CSV 에 헤더 행이 없습니다';
  SLoadFromCsvNestedFieldNotImportable = 'LoadFromCSV: 중첩 데이터셋 필드는 CSV 로 가져올 수 없습니다: %s';
  SScmd2InvalidFileSignature = 'SCMD2: 잘못된 파일 시그니처';
  SScmd2VersionMismatch = 'SCMD2: 버전 불일치 %d (지원 %d..%d)';
  SLoadFromDataSetSourceNil = 'LoadFromDataSet: 소스가 nil';
  SLoadFromDataSetSourceSelf = 'LoadFromDataSet: 자기 자신을 소스로 지정할 수 없습니다';
  SLoadFromDataSetFieldTypeUnsupported = 'LoadFromDataSet: 필드 "%s" 타입 미지원';
  SLoadFromDataSetAppendSchemaMustMatch = 'LoadFromDataSet: loAppend 시 스키마가 이미 일치해야 합니다';
  SLoadFromDataSetInsertedNeedsLog = 'LoadFromDataSet: loAsInserted 는 loAppend 와 함께, LogChanges 가 켜져 있을 때만 쓸 수 있습니다';
  SLoadOverUnsentChanges = '서버에 보내지 않은 변경이 %d건 있습니다. 먼저 ApplyUpdates 로 보내거나 CancelUpdates 로 버리십시오';
  SUpdateDataSetMissing = '%s 의 변경을 저장할 곳이 없습니다. UpdateDataSet 에 TQuery 나 TTable 을 지정하십시오';
  SUpdateDataSetSelf = '%s 의 UpdateDataSet 에 자기 자신을 지정할 수 없습니다';
  SApplyDeltaNoSource = 'ApplyDelta: 변경을 가진 다른 데이터셋을 주십시오';
  SApplyDeltaNoKey = '%s 에 바뀐 행을 찾을 기본 키가 없습니다. ixPrimary 인덱스를 두십시오. 데이터베이스에 저장하려면 TQuery 나 TTable 을 쓰십시오';
  SApplyDeltaKeyNotInSource = 'ApplyDelta: 변경을 가진 데이터셋에 키 필드 "%s" 가 없습니다';
  SApplyDeltaRowGone = '고치거나 지울 행이 없습니다(%s)';
  SApplyDeltaRowChanged = '먼저 고쳐진 행입니다(%s). %s: 읽을 때 "%s", 지금 "%s"';
  SLoadFromJsonChangeStatus = 'LoadFromJSON: 변경 %d 의 status "%s" 를 알 수 없습니다';
  SDetailFieldsCount = 'DetailFields "%s"의 필드 수가 MasterFields "%s"와 다릅니다';
  SKeyNeedsAnIndex = '키로 찾으려면 IndexFieldNames 나 IndexName 을 먼저 정하십시오';
  SKeyFieldNotInIndex = '필드 "%s"은(는) 지금 인덱스에 없어 찾을 값을 넣을 수 없습니다';
  SKeyValueCount = '찾을 값은 1개에서 %d개까지입니다(받은 수: %d)';
  SSchemaEmpty = 'Schema 가 비어 있습니다';
  SDataNotPacket = '메모리 데이터셋의 Data 가 아닙니다';
  SDataDamaged = '메모리 데이터셋 자료가 깨졌습니다(%s)';
  SCloneSourceNotMemory = '메모리 데이터셋만 CloneCursor 로 함께 볼 수 있습니다';
  SCloneHasClones = '이 데이터셋을 보는 다른 커서가 있어 CloneCursor 를 부를 수 없습니다';
  SGroupLevel = '그룹 단계 %d 이(가) 인덱스 필드 수(%d)에 맞지 않습니다';
  SGotoCurrentOther = 'GotoCurrent 는 같은 데이터를 보는 커서끼리만 됩니다';
  SGotoCurrentHidden = '그 행은 여기서 보이지 않습니다(필터, 범위, 마스터 연결)';

type
  /// <summary>
  ///   행별 변경 상태 (TClientDataSet 의 TUpdateStatus 와 동등).
  /// </summary>
  TRowUpdateStatus = TUpdateStatus;
  /// <summary><see cref="TRowUpdateStatus"/> 의 집합. 델타를 뽑을 때 대상 상태를 고르는 데 씁니다.</summary>
  TRowUpdateStatusSet = TUpdateStatusSet;

const
  susUnmodified = usUnmodified;
  susModified = usModified;
  susInserted = usInserted;
  susDeleted = usDeleted;

type

  /// <summary>
  ///   <see cref="TCustomMemoryDataSet.Aggregate"/> 가 지원하는 스칼라 집계 종류.
  /// </summary>
  TAggregateKind = (
    akSum,
    akCount,
    akCountAll,
    akAvg,
    akMin,
    akMax
  );

  /// <summary>
  ///   변경 저널 엔트리의 종류 — 편집(Insert Post/Edit Post/Delete) 당 1개.
  /// </summary>
  TRowChangeKind = (
    ckInsert,
    ckModify,
    ckDelete
  );

  /// <summary>
  ///   변경 저널 엔트리 — Undo/SavePoint 전용(델타 산출은 행별 상태 경로).
  /// </summary>
  TChangeEntry = record
    Seq: Int64;
    RawRowIdx: Integer;
    Kind: TRowChangeKind;
    PrevStatus: TRowUpdateStatus;
    BeforeValues: TArray<Variant>;
    /// <summary>그때 값을 넣지 않은 필드(<see cref="TDeltaRecord.UnsetFields"/>).</summary>
    BeforeUnset: TArray<Boolean>;
  end;

  /// <summary>
  ///   단일 행 = 컬럼별 Variant 배열(경계/interchange 타입 — 델타·저널·공개 API 전 표면에서 불변).
  /// </summary>
  TMemoryRow = TArray<Variant>;

  /// <summary>
  ///   델타 한 건 — 바뀐 행 하나의 <b>이전 값과 지금 값</b>을 함께 담습니다.
  /// </summary>
  /// <remarks>
  ///   서버로 보낼 <c>UPDATE</c> 문을 만들 때 <c>WHERE</c> 절에 <see cref="OriginalValues"/> 를
  ///   써서 낙관적 잠금을 겁니다.
  /// </remarks>
  TDeltaRecord = record
    /// <summary>원본 저장소 기준 행 인덱스(정렬·필터와 무관).</summary>
    RawRowIdx: Integer;
    /// <summary>이 행이 삽입·수정·삭제 중 무엇인지.</summary>
    Status: TRowUpdateStatus;
    /// <summary>편집 전 값. 삽입 행이면 비어 있습니다.</summary>
    OriginalValues: TArray<Variant>;
    /// <summary>지금 값. 삭제 행이면 비어 있습니다.</summary>
    CurrentValues: TArray<Variant>;
    /// <summary>값 배열과 같은 순서의 필드명.</summary>
    FieldNames: TArray<string>;
    /// <summary>
    ///   삽입 행에서 <b>아무도 값을 넣지 않은</b> 필드. 값 배열과 같은 순서이고, 비어 있으면 모든 필드에 값을 넣은 것입니다.
    ///   <c>INSERT</c> 는 이 필드를 빼서 데이터베이스의 기본값이 들어가게 합니다. 일부러 비운 필드(<c>Clear</c>,
    ///   <c>Value := Null</c>)는 여기 들지 않습니다.
    /// </summary>
    UnsetFields: TArray<Boolean>;
  end;

  /// <summary><see cref="TDeltaRecord"/> 의 배열.</summary>
  TDeltaRecords = TArray<TDeltaRecord>;

  /// <summary>스키마를 이루는 필드 정의 하나.</summary>
  TMemoryFieldDef = record
    /// <summary>필드명. 대소문자를 구분하지 않고 찾습니다.</summary>
    Name: string;
    /// <summary>필드 타입.</summary>
    DataType: TFieldType;
    /// <summary>문자열·바이트 필드의 길이. 그 외 타입에서는 무시됩니다.</summary>
    Size: Integer;
    /// <summary>필드 설명 — <c>FieldDefs</c> 의 <c>Description</c> 으로 갑니다(비어도 됩니다).</summary>
    Description: string;
    /// <summary>십진수 필드(<c>ftBCD</c>, <c>ftFMTBcd</c>)의 유효 숫자 수. 모르면 0.</summary>
    Precision: Integer;
    /// <summary>필드 정의 하나를 만듭니다.</summary>
    /// <param name="AName">필드명.</param>
    /// <param name="ADataType">필드 타입.</param>
    /// <param name="ASize">문자열·바이트 길이(기본 0).</param>
    /// <returns>채워진 필드 정의.</returns>
    class function Make(const AName: string; ADataType: TFieldType; ASize: Integer = 0): TMemoryFieldDef; static;
  end;

  /// <summary>파싱된 정렬 키 1개(IndexFieldNames 파서 결과).</summary>
  TDataSetSortKey = record
    FieldIdx: Integer;
    Descending: Boolean;
    CaseInsensitive: Boolean;
  end;

  /// <summary>
  ///   내부 필드 타입 분류 — GetFieldData/SetFieldData/비교/필터/정렬/Locate/직렬화 전 분기의 단일 원천.
  ///   TSortCell/TPreparedKey(정렬·Locate 사전추출 캐시) 필드 시그니처가 참조하므로 interface 에 둔다.
  /// </summary>
  TTypeClass = (
    tcString,     // ftString/ftWideString/ftFixedChar/ftFixedWideChar/ftGuid — string variant
    tcMemo,       // ftMemo/ftWideMemo — string variant, IO 는 blob 스트림 경로
    tcInteger,    // ftInteger/ftLargeInt/ftSmallint/ftWord/ftByte/ftShortint/ftLongWord/ftAutoInc — Int64
    tcFloat,      // ftFloat/ftSingle — Double
    tcCurrency,   // ftCurrency/ftBCD — Currency(varCurrency). IO 버퍼는 ftCurrency 가 Double, ftBCD 가 Currency
    tcDateTime,   // ftDate/ftTime/ftDateTime/ftTimeStamp — TDateTime
    tcBoolean,    // ftBoolean
    tcBlob,       // ftBlob/ftBytes/ftVarBytes — varByte 배열(스트림 없는 후자 2종은 버퍼 직결)
    tcBcd,        // ftFmtBcd — string variant(BcdToStr Invariant 정규화), IO 버퍼는 TBcd
    tcDataSet,    // ftDataSet(Phase 3 T2) — IInterface(INestedHolder) refcount 홀더 variant(varUnknown).
                  //   Get/SetFieldData 버퍼 경로 대상 아님(TDataSetField 는 버퍼를 거치지 않음) —
                  //   두 함수 모두 이 타입클래스용 arm 이 없어 기존 else 폴백(무시)으로 자연 처리된다.
                  //   비교/필터/정렬/집계/Range/CloneCursor 는 명시적으로 차단(비교 불가) — 직렬화
                  //   (SCMD/XML/JSON) 3형식만 재귀 지원, CSV 는 명시 예외.
    tcUnsupported
  );

  /// <summary>
  ///   <see cref="TColumnStore"/> 의 문자열류 컬럼(tcString/tcMemo/tcBcd) 물리 저장 방식 —
  ///   <see cref="TCustomMemoryDataSet.StringStorage"/> 프로퍼티가 노출한다(메모리 튜닝 T3).
  /// </summary>
  TStringStorage = (
    /// <summary>UnicodeString(UTF-16, 2바이트/문자) 그대로 보관 — 기본값, 완전 무회귀.</summary>
    ssUnicode,
    /// <summary>
    ///   UTF8String(가변 1~4바이트/문자, ASCII 는 1바이트)로 인코딩해 보관한다. 논리 페이로드는
    ///   ASCII 위주 데이터에서 절반 수준(1바이트/문자 vs UTF-16 의 2바이트/문자)이지만, <b>실측
    ///   힙 절감폭은 문자열 길이에 크게 좌우된다</b> — 런타임 메모리 관리자의 소블록 버킷(고정
    ///   크기 단위 반올림) 특성상 10자 안팎의 짧은 문자열은 두 인코딩이 같은 버킷으로 반올림되어
    ///   절감이 거의 없을 수 있고(<c>db/bench/MemBench.dpr</c> 실측 참조 — 짧은 코드성 필드),
    ///   설명/메모류처럼 상대적으로 긴 문자열일수록 절감이 뚜렷해진다. 대신 경계
    ///   (<see cref="TColumnStore.GetStr"/>/<see cref="TColumnStore.SetStr"/>/
    ///   <see cref="TColumnStore.GetCellVariant"/>)에서 매번 UTF8↔UTF16 변환이 발생해 Sort/
    ///   Filter/Locate 등 문자열 핫패스가 그만큼 느려진다. 값 시맨틱은 완전히 동일하다(UTF-8 은
    ///   무손실 인코딩이므로 서로게이트 페어를 포함한 모든 문자가 무손실 왕복한다).
    /// </summary>
    ssUtf8
  );

  /// <summary>
  ///   Variant 행(TMemoryRow) 물리 저장을 대체하는 컬럼 지향 typed 저장소 — 공개 표면 없음(이 유닛
  ///   내부 전용, 필드 타입으로 참조되는 관계상 선언만 interface 에 둔다). 스키마 컬럼마다
  ///   타입클래스별 typed 벡터(<see cref="TTypeClass"/> 매핑: tcInteger→Int64, tcBoolean→Boolean,
  ///   tcFloat/tcDateTime→Double, tcCurrency→Currency, tcString/tcMemo/tcBcd→string, tcBlob→TBytes,
  ///   tcDataSet→IInterface)와 컬럼별 NULL 비트맵(TArray&lt;Boolean&gt;)을 보관한다. 경계(Variant)/
  ///   핫패스(typed) 이중 API 를 제공한다 — 경계 API 는 항상 NULL을 단일 Variant Null 로 정규화
  ///   (입력 VarIsNull/VarIsEmpty 모두 NULL, 출력은 항상 Null). 용량은 기하 성장(×2)하며, 행 삭제는
  ///   전 컬럼 O(n) 시프트(구 TList&lt;TMemoryRow&gt;.Delete 와 동일 계약 — RawRowIdx 시프트 시맨틱
  ///   불변). 관리형 컬럼(문자열/바이트/인터페이스)은 삭제·NULL 대입 시 명시적으로 슬롯을 해제해
  ///   참조를 즉시 반환한다(중첩 tcDataSet 홀더의 refcount 유지). 전체 구현은 implementation
  ///   섹션의 'TColumnStore' region 참조.
  /// </summary>
  TColumnStore = class
  strict private
    FSchema: TArray<TMemoryFieldDef>;    // Rebuild 가 유지하는 스키마 사본(컬럼→타입클래스/슬롯 매핑 원천, 이름 기준 마이그레이션용)
    FTypeClasses: TArray<TTypeClass>;    // 컬럼별 타입클래스(FSchema 와 평행)
    FSlot: TArray<Integer>;                // 컬럼별 해당 타입 그룹 배열(FIntCols 등) 내 인덱스(FSchema 와 평행)
    FNulls: TArray<TArray<Boolean>>;       // 컬럼별 NULL 비트맵(FSchema 와 평행, 각 길이=FCapacity)

    FIntCols: TArray<TArray<Int64>>;       // tcInteger 컬럼들
    FBoolCols: TArray<TArray<Boolean>>;    // tcBoolean 컬럼들
    FFloatCols: TArray<TArray<Double>>;    // tcFloat/tcDateTime 컬럼들(공용 — 경계 Variant 서브타입만 Get 시점에 분기)
    FExactCols: TArray<TArray<Int64>>;     // FFloatCols 와 평행 — Double 에 담기지 않는 금액의 원래 값(Currency 내부
                                           //   표현, 0 = 없음). 그런 금액이 처음 들어올 때만 할당한다.
    FCurrCols: TArray<TArray<Currency>>;   // tcCurrency 컬럼들
    FStrCols: TArray<TArray<string>>;      // tcString/tcMemo/tcBcd 컬럼들 — ssUnicode 모드 전용(ssUtf8 이면 0개 컬럼)
    FStrColsU8: TArray<TArray<UTF8String>>; // tcString/tcMemo/tcBcd 컬럼들 — ssUtf8 모드 전용(ssUnicode 이면 0개 컬럼).
                                            //   FStrCols 와 동시에 채워지지 않는다(이중 보유 금지 — FStringStorage 가
                                            //   가리키는 한쪽만 실제 컬럼을 갖고, 반대쪽은 항상 빈 배열).
    FBlobCols: TArray<TArray<TBytes>>;     // tcBlob 컬럼들
    FIntfCols: TArray<TArray<IInterface>>; // tcDataSet 컬럼들(중첩 홀더 — refcount 유지)

    FRowCount: Integer;                    // 논리 행 수
    FVersion: Int64;                       // 행이 바뀔 때마다 는다 — 유일 인덱스가 다시 읽을 때를 안다
    FCapacity: Integer;                    // 전 컬럼 공용 할당 길이(기하 성장)
    FStringStorage: TStringStorage;      // 문자열류 컬럼 물리 저장 모드(기본 ssUnicode) — SetStringStorage 참조

    procedure EnsureCapacity(ANeeded: Integer);
    function  GetColumnCount: Integer;
    procedure SetStringStorage(AValue: TStringStorage);
  public
    /// <summary>스키마 없이 빈 저장소로 시작한다 — 최초 컬럼 구성은 <see cref="Rebuild"/> 가 담당한다.</summary>
    constructor Create;

    /// <summary>
    ///   저장소의 컬럼 구성을 <c>ASchema</c> 에 맞춰 (재)구성한다. 이름+타입클래스가 일치하는 기존
    ///   컬럼은 typed 벡터를 그대로 이관(셀 재변환 없음)하고, 새 이름은 빈(전부 NULL) 컬럼으로,
    ///   사라진 이름은 폐기한다. InternalAddField/InternalDeleteField 의 행 마이그레이션 및
    ///   SetSchema(Clear 직후 스키마 전환) 가 공유하는 단일 원천이다.
    /// </summary>
    procedure Rebuild(const ASchema: TArray<TMemoryFieldDef>);

    /// <summary>맨 뒤에 행 하나를 붙입니다.</summary>
    /// <remarks>
    ///   주의: <c>Insert</c>/<c>Post</c> 를 거치지 않는 <b>대량 적재용</b> 경로라 변경 이력에 남지
    ///   않습니다. 편집 이력이 필요하면 표준 <c>TDataSet</c> 편집 경로를 쓰십시오.
    /// </remarks>
    procedure AppendRow(const ARow: TMemoryRow);
    /// <summary>
    ///   전 컬럼 NULL 인 빈 행 1개를 말미에 추가하고 새 행의 인덱스를 반환한다 — SCMD Load 의
    ///   typed 직결 경로 전용(경계 Variant 행 조립 없이 이어서 셀별로 typed Set* 를 호출해 채운다).
    /// </summary>
    function  AppendBlankRow: Integer;
    /// <summary>행 1개를 경계 Variant 배열로 추출한다(materialize — 저장소와 독립적인 사본).</summary>
    function  ExtractRow(ARowIdx: Integer): TMemoryRow;
    /// <summary>행 1개를 경계 Variant 배열로 전체 교체한다.</summary>
    procedure SetRow(ARowIdx: Integer; const ARow: TMemoryRow);
    /// <summary>셀 1개를 경계 Variant 로 읽는다 — NULL 은 항상 <c>Null</c>.</summary>
    function  GetCellVariant(ARowIdx, ACol: Integer): Variant;
    /// <summary>셀 1개를 경계 Variant 로 쓴다 — <c>VarIsNull</c>/<c>VarIsEmpty</c> 입력 모두 NULL 로 단일화.</summary>
    procedure SetCellVariant(ARowIdx, ACol: Integer; const AValue: Variant);
    /// <summary>행 1개를 물리 삭제한다 — 전 컬럼 O(n) 시프트(RawRowIdx 시맨틱 불변).</summary>
    procedure DeleteRow(ARowIdx: Integer);
    /// <summary>모든 행을 지웁니다. 스키마는 남습니다.</summary>
    procedure Clear;
    /// <summary>
    ///   전 컬럼(+NULL 비트맵) 벡터의 할당 길이를 <see cref="RowCount"/> 로 정확히 맞춰, 기하 성장
    ///   (×2)이 남긴 초과 용량을 회수한다. 대량 적재(AppendRow 반복) 직후 호출하면 유효하다 —
    ///   이후 다시 AppendRow 를 호출하면 그 시점부터 기하 성장이 재개된다(무해, 트림 효과만 소멸).
    /// </summary>
    procedure TrimExcess;

    { 핫패스(typed) — Variant 를 거치지 않고 컬럼 벡터를 직접 읽고 쓴다.
      주의: 반드시 IsNull 로 먼저 확인한 뒤 타입에 맞는 Get* 를 부른다. }

    /// <summary>셀이 NULL 인지. 다른 <c>Get*</c> 를 부르기 전에 먼저 확인하십시오.</summary>
    /// <param name="ARowIdx">원본 저장소 기준 행 인덱스.</param>
    /// <param name="ACol">컬럼 인덱스.</param>
    /// <returns>NULL 이면 True.</returns>
    function  IsNull(ARowIdx, ACol: Integer): Boolean; inline;
    /// <summary>정수 셀을 읽습니다. NULL 이면 값은 정의되지 않습니다.</summary>
    function  GetInt(ARowIdx, ACol: Integer): Int64;
    /// <summary>실수 셀을 읽습니다. NULL 이면 값은 정의되지 않습니다.</summary>
    function  GetFloat(ARowIdx, ACol: Integer): Double;
    /// <summary>실수 셀에 Double 로는 담기지 않는 금액이 들어 있으면 그 금액을 읽습니다.</summary>
    /// <returns>그런 금액이 없으면 False — <c>GetFloat</c> 의 값이 전부입니다.</returns>
    function  TryGetExactAmount(ARowIdx, ACol: Integer; out AValue: Currency): Boolean;
    /// <summary>통화 셀을 읽습니다. NULL 이면 값은 정의되지 않습니다.</summary>
    function  GetCurrency(ARowIdx, ACol: Integer): Currency;
    /// <summary>문자열 셀을 읽습니다. NULL 이면 빈 문자열입니다.</summary>
    function  GetStr(ARowIdx, ACol: Integer): string;
    /// <summary>불리언 셀을 읽습니다. NULL 이면 값은 정의되지 않습니다.</summary>
    function  GetBool(ARowIdx, ACol: Integer): Boolean;
    /// <summary>바이트 셀을 읽습니다. NULL 이면 빈 배열입니다.</summary>
    function  GetBytes(ARowIdx, ACol: Integer): TBytes;
    /// <summary>인터페이스 셀(중첩 데이터셋 등)을 읽습니다. NULL 이면 nil 입니다.</summary>
    function  GetIntf(ARowIdx, ACol: Integer): IInterface;

    /// <summary>셀을 NULL 로 만듭니다.</summary>
    procedure SetNullCell(ARowIdx, ACol: Integer);
    /// <summary>정수 셀에 값을 씁니다. NULL 표시가 해제됩니다.</summary>
    procedure SetInt(ARowIdx, ACol: Integer; AValue: Int64);
    /// <summary>실수 셀에 값을 씁니다. NULL 표시가 해제됩니다.</summary>
    procedure SetFloat(ARowIdx, ACol: Integer; AValue: Double);
    /// <summary>실수 셀에 금액을 씁니다. Double 로 되돌아오지 않는 금액은 원래 값도 함께 둡니다.</summary>
    procedure SetFloatAmount(ARowIdx, ACol: Integer; const AValue: Currency);
    /// <summary>BCD 셀에 금액을 씁니다. NULL 표시가 해제됩니다.</summary>
    procedure SetBcdAmount(ARowIdx, ACol: Integer; const AValue: Currency);
    /// <summary>통화 셀에 값을 씁니다. NULL 표시가 해제됩니다.</summary>
    procedure SetCurrency(ARowIdx, ACol: Integer; const AValue: Currency);
    /// <summary>문자열 셀에 값을 씁니다. NULL 표시가 해제됩니다.</summary>
    procedure SetStr(ARowIdx, ACol: Integer; const AValue: string);
    /// <summary>불리언 셀에 값을 씁니다. NULL 표시가 해제됩니다.</summary>
    procedure SetBool(ARowIdx, ACol: Integer; AValue: Boolean);
    /// <summary>바이트 셀에 값을 씁니다. NULL 표시가 해제됩니다.</summary>
    procedure SetBytes(ARowIdx, ACol: Integer; const AValue: TBytes);
    /// <summary>인터페이스 셀(중첩 데이터셋 등)에 값을 씁니다. NULL 표시가 해제됩니다.</summary>
    procedure SetIntf(ARowIdx, ACol: Integer; const AValue: IInterface);

    /// <summary>논리 행 수(구 FRows.Count 대응).</summary>
    property RowCount: Integer read FRowCount;
    /// <summary>행을 넣고 고치고 지울 때마다 하나씩 늘어난다.</summary>
    property Version: Int64 read FVersion;
    /// <summary>컬럼 수(구 Length(FSchema) 대응).</summary>
    property ColumnCount: Integer read GetColumnCount;
    /// <summary>
    ///   문자열류 컬럼(tcString/tcMemo/tcBcd) 물리 저장 모드(기본 <see cref="TStringStorage.ssUnicode"/>).
    ///   <see cref="RowCount"/>&gt;0 인 상태에서 대입하면 <see cref="EDatabaseError"/>(재인코딩
    ///   마이그레이션은 지원하지 않는다 — 행을 비운 뒤 변경).
    /// </summary>
    property StringStorage: TStringStorage read FStringStorage write SetStringStorage;
  end;

  /// <summary>
  ///   ApplySort 의 Schwartzian 변환용 사전 추출 셀 1개(행×정렬키 조합 — O(n·k)로 1회 산출한 뒤
  ///   O(n log n) 비교 단계에서는 Variant 변환 없이 이 값만 사용한다). CompareCellToValue 와 동일한
  ///   타입클래스 분기·NULL 최소 규칙·변환 실패 폴백(VariantFallbackCompare)을 유지한다 — 상세는
  ///   TCustomMemoryDataSet.ExtractSortCell/CompareSortCells XML 문서 참조.
  /// </summary>
  TSortCell = record
    IsNull: Boolean;
    Num: Double;         // tcFloat/tcDateTime
    Whole: Int64;        // tcInteger·tcBoolean(Ord) 값, tcCurrency 의 내부 표현, tcFloat 의 금액 — Double 이면 큰 수가 틀어진다
    NumValid: Boolean;   // False 면 RawValue 로 VariantFallbackCompare 폴백(원본 예외 시맨틱과 동형)
    Str: string;          // tcString/tcMemo 원본, tcBcd 파싱 실패 시 폴백 비교용
    Bcd: TBcd;
    BcdValid: Boolean;
    RawValue: Variant;    // 변환 실패 시 원본 Variant 비교(VariantFallbackCompare) 대상
  end;

  /// <summary>
  ///   Locate/Lookup 의 사전 준비된 키 값 1개(MatchKeyAtRowPrepared 전용). 키 값은 후보 행 순회
  ///   내내 불변이므로 대소문자 폴딩·BCD 파싱을 루프 밖에서 1회만 수행해 둔다 — 상세는
  ///   TCustomMemoryDataSet.PrepareLocateKeys/MatchKeyAtRowPrepared XML 문서 참조.
  /// </summary>
  TPreparedKey = record
    TypeClass: TTypeClass;
    RawValue: Variant;    // 기본(비문자열·비BCD) 분기 — VarCompareValue 원본 그대로 사용
    FoldedStr: string;     // loCaseInsensitive 반영(또는 원본) 키 문자열 — tcString/tcMemo/tcBcd 폴백용
    BcdValue: TBcd;
    BcdValid: Boolean;
  end;

  /// <summary>
  ///   <see cref="TCustomMemoryDataSet.LoadFromDataSet"/> 적재 방식을 지정하는 옵션.
  /// </summary>
  TLoadOption = (
    /// <summary>대상 스키마를 소스 필드 구성으로 (재)정의한다. 없으면 대상의 기존 스키마를 그대로 쓴다.</summary>
    loStructure,
    /// <summary>소스 행 데이터를 대상으로 복사한다. 없으면 구조만 처리하고 데이터는 복사하지 않는다.</summary>
    loData,
    /// <summary>대상의 기존 행을 비우지 않고 뒤에 이어 붙인다. 없으면 적재 전 기존 데이터를 비운다.</summary>
    loAppend,
    /// <summary><c>loAppend</c> 로 붙인 행을 새로 넣은 행(<c>susInserted</c>)으로 변경 기록에 남긴다 — 서버로 보낼
    ///   행일 때. 없으면 원래 있던 행으로 붙인다(서버로 보내지 않는다).</summary>
    loAsInserted,
    /// <summary>Data.MemoryDataSet 이 지원하지 않는 소스 필드 타입을 건너뛴다. 없으면 예외가 발생한다.</summary>
    loSkipUnsupported
  );
  /// <summary><see cref="TLoadOption"/> 의 집합.</summary>
  TLoadOptions = set of TLoadOption;

  /// <summary>스냅숏으로 저장할 행.</summary>
  TSaveRows = (
    /// <summary>지워지지 않은 모든 행 — 필터·범위·마스터 연결·상태 필터로 가려진 행도 담는다.</summary>
    srAll,
    /// <summary>지금 보이는 행만.</summary>
    srVisible
  );

  /// <summary>유일 인덱스(<c>ixUnique</c>·<c>ixPrimary</c>)의 값이 겹칠 때 난다. 메시지가 인덱스와 겹친 값을 말한다.</summary>
  EDuplicateKey = class(EDatabaseError);

  { 전방 선언 — TAggregates.DataSet 프로퍼티(소유 데이터셋 역참조)용 }
  TCustomMemoryDataSet = class;

  TAggregateItem = class;
  TAggUpdateEvent = procedure(Agg: TAggregateItem) of object;

  /// <summary>
  ///   <see cref="TCustomMemoryDataSet.Aggregates"/> 컬렉션의 항목 1개 — 유지형(자동 재계산) 집계
  ///   1건을 정의한다. <c>GroupingLevel=0</c> 이면 표시 행 전체 대상 스칼라 값(<see cref="Aggregate"/>
  ///   와 동일 계산), <c>GroupingLevel=N&gt;0</c> 이면 현재 활성 정렬(<c>IndexFieldNames</c>/
  ///   <c>IndexName</c>)의 선두 N개 키 값이 같은 행들끼리 묶은 그룹별 값이다(TClientDataSet
  ///   <c>GroupState</c> 상당). <c>Value</c> 는 <see cref="TCustomMemoryDataSet.AggregatesActive"/> 가
  ///   True 인 동안 편집/뷰 재구성 시점마다 자동 재계산된 캐시를 읽는다.
  /// </summary>
  TAggregateItem = class(TCollectionItem)
  strict private
    FName: string;
    FKind: TAggregateKind;
    FFieldName: string;
    FExpression: string;
    FGroupingLevel: Integer;
    FIndexName: string;
    FActive: Boolean;
    FVisible: Boolean;
    FOnUpdate: TAggUpdateEvent;
    FTotals: TObject;                           // TAggregateTotals — 그룹마다의 합
    FField: TAggregateField;                    // 이 항목을 보이는 필드(TAggregateField 를 위한 항목)
    function  GetDataSize: Integer;
    function  GetDataType: TFieldType;
    function  GetInUse: Boolean;
    function  GetValue: Variant;
    procedure SetExpression(const AValue: string);
    procedure SetFieldName(const AValue: string);
    procedure SetGroupingLevel(AValue: Integer);
    procedure SetIndexName(const AValue: string);
    procedure SetKind(AValue: TAggregateKind);
    procedure SetActive(AValue: Boolean);
    procedure Redefine;
  protected
    function GetDisplayName: string; override;
    { 무엇을 셀지 정해졌는가 — 식이나 필드가 있다 }
    function IsDefined: Boolean;
    property Totals: TObject read FTotals write FTotals;
    property Field: TAggregateField read FField write FField;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    /// <summary>센 것을 버린다. 다음에 다시 셀 때까지 Value 는 Null 이다.</summary>
    procedure ClearCache;
    function  GetDisplayText: string;
    /// <summary>
    ///   지금 값. 셀 것이 없거나(모두 NULL) 쓰이지 않는 동안에는 Null 이다. 그룹 집계는 현재 행이 든 그룹의 값이다.
    /// </summary>
    property Value: Variant read GetValue;
    /// <summary>지금 세고 있는가 — Active 이고, 데이터셋의 AggregatesActive 가 켜져 있고, 인덱스가 맞는다.</summary>
    property InUse: Boolean read GetInUse;
    /// <summary>값의 타입. 식을 읽을 수 없으면 ftUnknown.</summary>
    property DataType: TFieldType read GetDataType;
    property DataSize: Integer read GetDataSize;
  published
    /// <summary>항목 이름 — TAggregates.Find 와 AggregateValue 의 조회 키.</summary>
    property Name: string read FName write FName;
    /// <summary>델파이의 이름. Name 과 같은 값이다.</summary>
    property AggregateName: string read FName write FName stored False;
    /// <summary>
    ///   셀 것 — <c>SUM(Price * Quantity)</c>, <c>COUNT(*)</c>, <c>SUM(Amount) - SUM(Discount)</c>. 있으면 Kind 와
    ///   FieldName 은 보지 않는다. SUM·AVG·MIN·MAX·COUNT 안에는 필터 식의 계산과 함수를 쓸 수 있다. 금액은 정확히
    ///   더하고, NULL 은 셈에서 빠진다.
    /// </summary>
    property Expression: string read FExpression write SetExpression;
    /// <summary>집계 종류. Expression 이 비었을 때 쓴다.</summary>
    property Kind: TAggregateKind read FKind write SetKind;
    /// <summary>집계 대상 필드명. Expression 이 비었을 때 쓴다.</summary>
    property FieldName: string read FFieldName write SetFieldName;
    /// <summary>0=전체 행, N=인덱스의 앞쪽 필드 N 개가 같은 행끼리.</summary>
    property GroupingLevel: Integer read FGroupingLevel write SetGroupingLevel default 0;
    /// <summary>그룹을 나누는 인덱스. 다른 인덱스를 쓰는 동안에는 값이 없다. 비었으면 지금 인덱스를 따른다.</summary>
    property IndexName: string read FIndexName write SetIndexName;
    /// <summary>False 면 세지 않고 Value 는 Null 이다.</summary>
    property Active: Boolean read FActive write SetActive default True;
    /// <summary>화면에 보일지 — 데이터셋은 쓰지 않고, 읽는 쪽을 위해 갖고만 있는다.</summary>
    property Visible: Boolean read FVisible write FVisible default True;
    /// <summary>값을 다시 센 뒤. 데이터셋을 고치지 않는다.</summary>
    property OnUpdate: TAggUpdateEvent read FOnUpdate write FOnUpdate;
  end;

  TAggregate = TAggregateItem;

  /// <summary>
  ///   <see cref="TAggregateItem"/> 컬렉션. <see cref="TCustomMemoryDataSet.Aggregates"/> 프로퍼티 타입.
  /// </summary>
  TAggregates = class(TOwnedCollection)
  strict private
    function  GetItem(AIndex: Integer): TAggregateItem;
    procedure SetItem(AIndex: Integer; AValue: TAggregateItem);
  protected
    // 항목 추가/삭제(구조 변경) 시 호출된다 — AggregatesActive 인 동안이면 즉시 재계산해 새/삭제된
    //   항목이 다음 편집까지 스테일 캐시로 남지 않게 한다(개별 프로퍼티 변경은 커버하지 않음 —
    //   Name/Kind/FieldName/GroupingLevel/Active 는 단순 필드 write 라 Changed 를 호출하지 않으므로,
    //   그 경우는 다음 RebuildView/편집 커밋 또는 AggregatesActive 재토글 시 반영된다).
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>빈 집계 항목을 추가합니다.</summary>
    /// <returns>추가된 항목.</returns>
    function Add: TAggregateItem;
    /// <summary>이름으로 항목을 찾아 반환(대소문자 무시). 없으면 nil.</summary>
    function FindItem(const AName: string): TAggregateItem;
    /// <summary>이름으로 찾는다. 없으면 nil.</summary>
    function Find(const DisplayName: string): TAggregateItem;
    /// <summary>이름의 순번. 없으면 -1.</summary>
    function IndexOf(const DisplayName: string): Integer;
    /// <summary>이 컬렉션을 소유한 데이터셋(Owner) — TAggregateItem.Value 계산이 참조.</summary>
    function DataSet: TCustomMemoryDataSet;

    /// <summary>인덱스로 집계 항목에 접근합니다.</summary>
    property Items[AIndex: Integer]: TAggregateItem read GetItem write SetItem; default;
  end;

  // 전방 선언(Phase 3 T2) — NestedDataSet 의 반환 타입이 TMemoryDataSet(아래에서 완전 선언)을
  //   TCustomMemoryDataSet 선언보다 먼저 참조해야 한다.
  TMemoryDataSet = class;

  { SetKey 와 SetRangeStart·SetRangeEnd 가 받는 값 }
  TKeyBufferKind = (kbFind, kbRangeStart, kbRangeEnd);
  TKeyBuffer = record
    Row: TMemoryRow;                           // 스키마 순서
    Given: TArray<Boolean>;                    // 그 가운데 실제로 준 것
    FieldCount: Integer;
    Exclusive: Boolean;
  end;

  /// <summary>
  ///   메모리에 데이터를 담는 <c>TDataSet</c>. 서버 없이도 정렬·필터·집계·변경 추적이 됩니다.
  /// </summary>
  /// <remarks>
  ///   <para>셀은 <b>컬럼별 typed 벡터 + NULL 비트맵</b>으로 담습니다 — Variant 행 배열보다
  ///   메모리를 훨씬 덜 쓰고 필터가 빠릅니다.</para>
  ///   <para>편집은 <see cref="ChangeCount"/>·<see cref="BuildDelta"/> 로 추적되고,
  ///   서버 반영이 <b>성공한 뒤</b> <see cref="MergeChangeLog"/> 로 기준선을 옮깁니다.</para>
  ///   <para><c>Filter</c> 에 쓸 수 있는 것: 비교(필드끼리도), <c>AND OR NOT</c>, <c>[NOT] IN (…)</c>,
  ///   <c>[NOT] BETWEEN … AND …</c>, <c>[NOT] LIKE</c>, <c>IS [NOT] NULL</c>, 사칙, 괄호, 공백이 든 이름은 <c>[대괄호]</c>.
  ///   함수는 <c>UPPER LOWER TRIM TRIMLEFT TRIMRIGHT SUBSTRING LENGTH YEAR MONTH DAY HOUR MINUTE SECOND DATE TIME
  ///   GETDATE</c>. 예: <c>수량 * 단가 &gt; 한도 AND YEAR(일자) = 2026</c>. 금액과 소수는 실수를 거치지 않고 계산하고,
  ///   NULL 이 든 비교는 맞지 않는 것으로 본다. 타입이 맞지 않는 식은 예외가 난다.</para>
  ///   <para>팔레트에 올라가는 것은 파생 <c>TMemoryDataSet</c> 입니다.</para>
  /// </remarks>
  TCustomMemoryDataSet = class(TCalcRowsDataSet, IRowBatch, IPendingUpdates, IRecordUpdates)
  strict private
    FFieldLabels: TStrings;                    // 필드 이름=한글 이름 — 열 때 DisplayLabel 로 옮긴다
    FSchema: TArray<TMemoryFieldDef>;
    FStore: TColumnStore;                    // 셀 물리 저장(typed 컬럼+NULL 비트맵) — 구 FRows(Variant 행) 대체
    FRowStatus: TList<TRowUpdateStatus>;        // FStore(RowCount) 와 평행 — 모든 행에 대해 항상 존재
    FOriginal: TDictionary<Integer, TMemoryRow>;   // usModified/usDeleted 의 원본 스냅샷
    FVisible: TList<Integer>;                  // FVisible[i] = i 번째 표시 행의 raw 인덱스
    FCurrentRecord: Integer;                   // 0-based (-1 = BOF, Visible.Count = EOF)
    FCursorOpen: Boolean;
    FCanModify: Boolean;
    FEditRow: TMemoryRow;                          // dsEdit/dsInsert 중 활성 편집 버퍼
    FKeys: array[TKeyBufferKind] of TKeyBuffer;
    FKeyBefore: TKeyBuffer;                    // Cancel 로 되돌릴 값
    FKeyNow: TKeyBufferKind;                   // dsSetKey 에서 받고 있는 것
    FEditUnset: TArray<Boolean>;               // FEditRow 에서 아직 아무도 값을 넣지 않은 필드(새 행만, nil = 없음)
    FUnset: TDictionary<Integer, TArray<Boolean>>;   // 넣은 행의 같은 것. FOriginal 처럼 원본과 클론이 함께 본다
    FEditActive: Boolean;                      // FEditRow 가 활성인가
    FEditNew: Boolean;                         // FEditRow 가 넣는 행인가
    FIndexFieldNames: string;
    FSortKeys: TArray<TDataSetSortKey>;
    FIndexDefs: TIndexDefs;                    // 명명 인덱스 정의 컬렉션(뷰 소유, CDS 표준 — AddIndex/DeleteIndex 로 관리)
    FShowAllRows: Boolean;                     // 행을 옮기는 동안 — 필터·범위·마스터 연결·상태 필터를 잠시 보지 않는다
    FUniqueGuards: TList<TObject>;             // 유일 인덱스마다 하나(TUniqueGuard) — 원본만 쓴다
    FUniqueSignature: string;                  // FUniqueGuards 를 지은 정의
    FUniqueVersion: Int64;                     // FUniqueGuards 가 아는 FStore.Version
    FIndexPending: Boolean;                    // 이름만 받아 둔 인덱스 — 열 때 푼다
    FDetailFields: string;
    FIndexName: string;                        // 현재 활성 명명 인덱스 이름('' = IndexFieldNames 경로 또는 미설정, 뷰 상태)
    FAggregates: TAggregates;                // 유지형 집계 항목 컬렉션(뷰 소유 — IndexDefs 와 동일 방침, CloneCursor 참조)
    FAggregatesActive: Boolean;                // True 면 RebuildView/편집 커밋마다 RecalcAggregates 자동 실행
    FFieldTotals: TAggregates;                 // TAggregateField 마다 하나 — Aggregates 에는 나타나지 않는다
    FFieldTotalsStale: Boolean;                // TAggregateField 가 붙거나 바뀌었다
    FInternalCalcCount: Integer;               // FSchema 끝에 선 fkInternalCalc 열의 수 — 저장되지만 서버로 가지 않는다
    FMovedTo: TArray<Integer>;                 // 그 열을 끝으로 옮겼으면 처음 자리 → 지금 자리(nil = 그대로)
    FTotalsStale: Boolean;                     // 세던 중에 예외가 났다 — 읽을 때 다시 센다
    FRowChanging: Boolean;                     // BeginRowChange 와 EndRowChange 사이
    FTotalsCounted: Int64;                     // 처음부터 다시 센 횟수
    FActiveAggs: TObjectList<TList>;           // ActiveAggs 가 돌려주는 목록
    FAppendBatchDepth: Integer;                // BeginAppendBatch 중첩 깊이 — 0 보다 크면 AppendRow 가 뷰를 갱신하지 않는다
    FAppendBatchDirty: Boolean;                // 묶음 중에 행이 붙었는가 — EndAppendBatch 가 뷰를 한 번 다시 짓는다
    FRangeActive: Boolean;                     // Range(SetRange/ApplyRange) 활성 여부 — 뷰 상태(커서별)
    FRangeStart: TArray<Variant>;              // FSortKeys 와 같은 순서의 시작 경계(비었거나 Null=무제한)
    FRangeEnd: TArray<Variant>;                 // FSortKeys 와 같은 순서의 끝 경계(비었거나 Null=무제한)
    FRangeStartExclusive: Boolean;             // 시작 경계와 같은 행은 빼는가(KeyExclusive)
    FRangeEndExclusive: Boolean;
    FFilterRowIdx: Integer;                    // 필터 평가 중인 raw 행 인덱스 (-1 = 평가 아님)
    FUpdateDataSet: TCustomMemoryDataSet;
    FUpdateMode: TUpdateMode;
    FLogChanges: Boolean;                      // False 면 상태/스냅샷/저널 추적 완전 중단
    FJournal: TList<TChangeEntry>;           // 순서 있는 변경 저널 — Undo/SavePoint 전용(Task 5)
    FNextSeq: Int64;                           // FJournal 엔트리 Seq 발급 카운터(단조 증가)
    FInRowBatch: Boolean;                      // IRowBatch 로 여러 행을 고치는 중
    FRowBatchLost: Boolean;                    // 그 사이 행을 비워 되돌아올 곳이 없다
    FRowBatchLogged: Boolean;                  // 시작할 때의 LogChanges
    FRowBatchPoint: Int64;                     // 되돌아올 SavePoint
    FStatusFilter: TRowUpdateStatusSet;         // 표시할 행 상태 집합([]=기본, susDeleted 제외 전체)
    FAutoIncStart: Int64;                      // ftAutoInc 채번 시작값(기본 1)
    FAutoIncStep: Int64;                       // ftAutoInc 채번 증분(기본 1)
    FAutoIncNext: Int64;                       // 다음 채번값(0=미초기화 — 최초 채번 시 FAutoIncStart 로 설정)
    FMasterLink: TMasterDataLink;              // 표준 VCL 마스터-디테일 연결(MasterSource/MasterFields)
    FMasterFieldIdx: TArray<Integer>;          // MasterFields 각 이름을 "디테일" 스키마에서 찾은 인덱스(뷰 상태)
    FMasterValues: TArray<Variant>;            // 마스터 현재 행의 필드값 스냅샷(FMasterFieldIdx 와 같은 순서, 뷰 상태)
    FMasterFilterActive: Boolean;              // 마스터필터 적용 여부(마스터 비활성/필드미해석 시 False=전체표시)

    // CloneCursor(공유 데이터 코어 + 독립 뷰) 소유 모델 — 자세한 내용은 CloneCursor XML 문서 참조.
    FOwnsData: Boolean;                        // True(기본)=데이터 코어(FSchema/FStore/FRowStatus/FOriginal/FJournal/
                                                //   FNextSeq/FAutoInc*) 소유(일반 인스턴스/원본). False=클론(참조만 공유).
    FClones: TList<TCustomMemoryDataSet>;          // 원본만 채움 — 살아있는 클론 목록(비소유 추적). 클론은 항상 빈 채로 유지
                                                //   (클론의 클론은 CloneCursor 에서 차단).
    FMaster: TCustomMemoryDataSet;                 // 클론 → 원본 역참조(nil=원본이거나 무효화된 클론). NotifyClones/Destroy 가 사용.
    FNotifying: Boolean;                       // NotifyClones 재진입 방지 가드(원본↔클론 편집 전파 중 무한루프 차단)

    // ThreadSafe 모드 — 데이터 조작 API 직렬화용 단일 락. 데이터 코어 소유자(원본)가 생성·소유하며,
    //   클론은 AttachSharedData 에서 참조를 공유하고 DetachSharedData 에서 자체 생성으로 복귀한다
    //   (이중 해제 금지 — FOwnsData 분기와 동일 규율). Windows CS 는 동일 스레드 재진입을 허용하므로
    //   RebuildView 가 InternalPost 등 이미 잠긴 API 내부에서 다시 잠가도(중첩) 안전하다.
    FDataLock: TCriticalSection;
    FThreadSafe: Boolean;                      // 로컬 저장값 — 원본만 유효. 클론은 GetThreadSafe/SetThreadSafe 가 FMaster 로 라우팅.

    // raw 행이 지금 보기의 몇 번째인지(-1 = 보기에 없음)
    function  FindVisible(ARawRowIdx: Int64): Integer;
    // 화면이 서 있는 행의 raw 인덱스(-1 = 없음). 주의: 보기가 비면 버퍼에는 앞서 보이던 행이 남아 있다.
    function  ActiveRawRow: Int64;
    // 두 raw 행의 보기 차례 — 정렬 키로, 같으면 넣은 순서로
    function  CompareRowOrder(ALeftRow, ARightRow: Integer): Integer;
    // raw 행이 보기에서 설 자리(이분 탐색) — 보기에 있으면 그 행의 자리
    function  VisiblePlaceOf(ARawRowIdx: Integer): Integer;
    // 넣거나 고친 행 하나를 보기의 제자리에 둔다(AOldPlace 는 있던 자리, 새 행이면 -1)
    procedure PlaceRow(ARawRowIdx, AOldPlace: Integer);
    { fkInternalCalc 필드의 열을 FSchema 끝에 둔다 — 없으면 만들고, 가운데 있으면 옮긴다. 바꾸었으면 True }
    function  PlaceInternalCalcFields: Boolean;
    procedure FieldDefsOfSchema;
    { 고치거나 받은 행 하나 — 닫혀 있으면 비워 두어 열 때 셈하게 한다 }
    procedure RecalcInternalRow(ARawRowIdx: Integer);
    procedure StoreInternalCalc(AFieldIdx: Integer; const AValue: Variant);
    function  SchemaOfField(AField: TField): TMemoryFieldDef;
    { 유일 인덱스 — 정의와 값은 데이터를 가진 원본의 것이다. 클론으로 고쳐도 원본의 인덱스가 막는다 }
    function  UniqueHost: TCustomMemoryDataSet;
    { 정의나 행이 바뀌었으면 다시 읽는다. 유일 인덱스가 없으면 False }
    function  ReadyUniqueGuards: Boolean;
    { 지금 있는 행들이 서로 겹치면 예외 }
    procedure CheckUniqueRows;
    { 이 행을 넣거나(AOldRow = nil) 고쳐도 겹치지 않는지. 겹치면 예외 }
    procedure CheckUnique(const ARow, AOldRow: TMemoryRow);
    { 방금 저장소에 한 번 쓴 것을 알린다 }
    procedure NoteUnique(const ARow, AOldRow: TMemoryRow);
    procedure ReleaseUnique(ARawRowIdx: Integer);
    { 불러오는 행 하나를 붙인다. 겹치면 AFirstRow 부터 붙인 것을 거두고 예외 }
    procedure AppendLoadedRow(const ARow: TMemoryRow; AFirstRow: Integer);
    procedure CheckCopySource(ASource: TDataSet);
    { 모든 행을 보이고 컨트롤을 끈 채로 AWork 를 하고, 보던 자리로 돌아온다. 소스의 자리도 그대로 둔다 }
    procedure CopyRowsWork(ASource: TDataSet; const AWork: TProc);
    // 추적 상태에 맞게 행을 지운 것으로 표시한다 — InternalDelete 와 RevertCurrentRecord 공용
    procedure MarkRowDeleted(ARawRowIdx: Integer);
    // 행에 든 자동 증가 값보다 다음 번호가 커지게 한다 — 준 번호를 다시 주지 않도록
    procedure AdvanceAutoIncPast(const ARow: TMemoryRow);
    procedure AdvanceAutoIncPastValue(AValue: Int64);
    function  FindFieldIndex(const AName: string): Integer;
    // TField → 스키마 인덱스. Field.Index(Fields 컬렉션 위치)는 persistent field 순서/부분추가 시
    //   스키마 순서와 어긋나므로, 물리 레코드 순번(FieldNo-1)을 우선 사용하고 없으면 이름으로 해석한다.
    function  SchemaFieldIndex(AField: TField): Integer;
    // 델타에 반영되는 실제 변경인지 판정. susDeleted 이면서 원본 스냅샷이 없는 행은
    //   insert→delete(한 세션 내 삽입 후 삭제) phantom 이므로 델타/카운트에서 제외한다.
    function  IsCountedChange(ARawRowIdx: Integer): Boolean;
    // 행 셀(ACell) 과 경계값(ABound) 을 비교한다 — 타입클래스 분기·NULL 최소 규칙은 ExtractSortCell/
    //   CompareSortCells 와 동형(Range 경계 판정 전용, 행-행 대신 행-값 비교에 적용).
    function  CompareCellToValue(AFieldIdx: Integer; const ACell, ABound: Variant; ACaseInsensitive: Boolean): Integer;
    // ApplySort 의 Schwartzian 변환 1단계 — 셀 1개(AStore/ARawRowIdx/AFieldIdx)를 O(1)에
    //   TSortCell 로 사전 추출한다(Store typed 게터 직접 사용 — Variant 경유 없음). NULL 최소
    //   규칙은 CompareCellToValue 와 동일하게 유지.
    function  ExtractSortCell(AStore: TColumnStore; ARawRowIdx: Integer; ATypeClass: TTypeClass; AFieldIdx: Integer): TSortCell;
    // ApplySort 의 Schwartzian 변환 2단계 — ExtractSortCell 로 사전 추출된 셀 2개를 비교한다.
    //   Variant 재변환 없이 typed 필드만 사용(정렬 O(n log n) 구간의 비교당 비용 절감).
    function  CompareSortCells(const AL, AR: TSortCell; ATypeClass: TTypeClass; ACaseInsensitive: Boolean): Integer;
    // FSortKeys 순서로 행 튜플과 경계 튜플을 사전식(lexicographic) 비교한다(TClientDataSet 표준).
    //   경계 원소가 Null/Empty 이거나 경계 배열이 그 위치보다 짧으면(prefix 경계) 그 지점에서
    //   비교를 중단하고 0(일치)을 반환한다.
    function  CompareTupleToBoundary(ARawRowIdx: Integer; const ABoundary: TArray<Variant>): Integer;
    function  ParseIndexFieldNames(const AText: string): TArray<TDataSetSortKey>;
    // 명명 인덱스 정의(ADef) → FSortKeys 변환. Fields 를 ';' 분리해 각 필드의 방향/대소문자 옵션을
    //   ADef.Options(전역 ixDescending/ixCaseInsensitive) + DescFields/CaseInsFields(개별, ';' 구분
    //   필드명 목록)로 결정한다 — ParseIndexFieldNames(문법 기반)와 별개(정의 기반) 경로.
    function  BuildSortKeysFromIndexDef(ADef: TIndexDef): TArray<TDataSetSortKey>;
    function  GetSortAscending: Boolean;
    function  GetSortField: string;
    procedure SetIndexFieldNames(const AValue: string);
    // IndexName(명명 인덱스 전환) setter — SetIndexFieldNames 와 상호 배타(서로 반대편을 '' 로 리셋).
    procedure SetIndexName(const AValue: string);
    // FSortKeys 확정 후 공통 후처리(Range 리셋+RebuildView+Active 시 재동기화) —
    //   SetIndexFieldNames/SetIndexName 공용.
    procedure ApplySortKeysChange(const ASortKeys: TArray<TDataSetSortKey>);
    // Locate/Lookup 후보 행 순회 전 키 값을 1회 준비한다(대소문자 폴딩·BCD 파싱을 루프 밖으로 호이스팅).
    function  PrepareLocateKeys(const AKeyFieldIdx: TArray<Integer>; const AKeyValues: TArray<Variant>; AOptions: TLocateOptions): TArray<TPreparedKey>;
    // PrepareLocateKeys 로 준비된 키로 후보 행 1개를 판정한다 — MatchKeyAtRow(구) 와 동일한
    //   타입클래스 분기(문자열 CIS/부분키·BCD 수치 동등·기본 VarCompareValue)를 유지.
    function  MatchKeyAtRowPrepared(ARawRowIdx: Integer; const AKeyFieldIdx: TArray<Integer>; const APrepared: TArray<TPreparedKey>; AOptions: TLocateOptions): Boolean;
    // 필드명 목록 문자열(','/';' 구분)을 스키마 필드 인덱스 배열로 변환한다. Locate/Lookup 공용.
    //   존재하지 않는 필드명이 있으면 즉시 EDatabaseError(무음 실패 대신 명시적 예외).
    function  ResolveFieldIndexList(const AFieldNames: string): TArray<Integer>;
    // KeyValues Variant(배열 또는 단일값)를 Variant 배열로 풀어낸다. Locate/Lookup 공용.
    function  UnpackVariantValues(const AValues: Variant): TArray<Variant>;
    procedure RebuildVisibleAfterAppend(ARawRowIdx: Integer);
    procedure ApplyFilter;
    { a TFilterExpr (the type is the implementation's) }
    function CreateFilterExpr(const AText: string): TObject;
    procedure ApplySort;
    procedure SortRows(ARows: TList<Integer>);
    procedure WriteSnapshot(AStream: TStream; AIncludeDelta: Boolean; ARows: TSaveRows);
    // 값을 넣지 않은 필드(CFlagUnset). APlaces: 쓴 자리와 행
    procedure WriteUnset(AStream: TStream; const APlaces: TArray<TPair<Integer, Integer>>; AFieldCount: Integer);
    procedure ReadUnset(AStream: TStream);
    procedure WriteHeader(AStream: TStream; AFlags: Byte; AFieldCount: Integer);
    procedure WriteDelta(AStream: TStream);
    { 나쁜 크기에 메모리를 다 쓰지 않게 — 스트림에 남은 것보다 크면 예외 }
    function  ReadBytes(AStream: TStream): TBytes;
    class function BytesLeft(AStream: TStream): Int64; static;
    procedure PostponeIndex(const AIndexName, AFieldNames: string);
    procedure ResolvePostponedIndex;
    procedure SetIndexDefs(const AValue: TIndexDefs);
    function  IsIndexDefsStored: Boolean;
    procedure SetDetailFields(const AValue: string);
    // 키로 찾기
    procedure ScrollToVisible(AVisibleIdx: Integer);
    procedure StartKey(AKind: TKeyBufferKind; AClear: Boolean);
    procedure ClearKey(AKind: TKeyBufferKind);
    procedure ForgetKeys;
    { 준 값 — 인덱스 차례로, 마지막에 준 데까지. AllowEmpty 가 아니면 하나는 있어야 한다 }
    function  KeyValuesOf(AKind: TKeyBufferKind; AAllowEmpty: Boolean): TArray<Variant>;
    { 경계 값을 받는 버퍼에도 둔다 — EditRangeStart·EditRangeEnd 가 거기서 시작한다 }
    procedure KeepBoundary(AKind: TKeyBufferKind; const AValues: TArray<Variant>);
    procedure EndKeyState;
    function  GetKeyFieldCount: Integer;
    procedure SetKeyFieldCount(AValue: Integer);
    function  GetKeyExclusive: Boolean;
    procedure SetKeyExclusive(AValue: Boolean);
    procedure CutToRange;
    { 저장소의 행을 그대로 읽어도 되는 때인가 — 편집 버퍼·찾을 값·원래 값을 읽는 때가 아니다 }
    function  ReadsStoredRow: Boolean;
    { 필드가 바뀌기 전의 값 — 변경 기록을 시작한 때의 행 }
    function  OriginalCell(AFieldIdx: Integer): Variant;
    function  GetIndexFieldCount: Integer;
    function  GetIndexField(AIndex: Integer): TField;
    function  GetGroupingLevel: Integer;
    { 필드 이름이 줄 앞쪽 키들이 같은가 }
    function  SameGroup(ALeftRow, ARightRow, ALevel: Integer): Boolean;
    procedure CheckKeyIndex;
    procedure StoreKeyValue(AFieldIdx: Integer; const AValue: Variant);
    procedure TakeKey(const AValues: TArray<Variant>);
    function  CurrentKey: TArray<Variant>;
    function  CompareRowToKey(ARawRowIdx: Integer; const AKey: TArray<Variant>): Integer;
    // 정렬 차례에서 키와 같거나(AAfter 면 키보다) 뒤인 첫 행의 자리. 없으면 보기의 행 수
    function  KeyPlace(const AKey: TArray<Variant>; AAfter: Boolean): Integer;
    // 저장할 raw 행 — 정렬이 걸려 있으면 그 차례로
    function  RowsToSave(ARows: TSaveRows): TArray<Integer>;
    // 서버에 보낼 변경이 남아 있으면 예외 — 통째로 바꾸는 읽기가 그것을 말없이 버리지 않게
    procedure ResetVisible;
    // MasterFields(세미콜론 구분) 각 이름을 디테일 스키마(FSchema)에서 찾아 인덱스 배열로 변환한다.
    //   이름이 디테일 스키마에 없으면 즉시 예외(미존재 필드는 조용히 무시하지 않는다).
    function  ResolveMasterFieldIdx(const AFieldNames: string): TArray<Integer>;
    { DetailFields 가 비었을 때 — 마스터의 필드와 같은 이름들, 없으면 인덱스의 앞쪽 필드들(델파이) }
    function  LinkedDetailFields(const AMasterFields: string): string;
    // 마스터필터가 활성일 때 raw 행 1개가 FMasterValues 와 매칭되는지 판정(AND, NULL 은 비매칭).
    function  RowMatchesMaster(ARawRowIdx: Integer): Boolean;
    // RebuildView 파이프라인의 마스터필터 단계 — ApplyFilter 와 동일 패턴(FVisible 을 매칭 행으로 절단).
    procedure ApplyMasterFilter;
    // FMasterLink.OnMasterChange — 마스터 활성화/이동/필드값 변경 시 호출. 마스터 현재 필드값을
    //   캡처해 마스터필터를 켜고 RebuildView 로 즉시 재적용한다.
    procedure MasterChanged(Sender: TObject);
    // FMasterLink.OnMasterDisable — 마스터 비활성/필드 미해석 시 호출. 마스터필터를 끄고 전체 행을 복원한다.
    procedure MasterDisabled(Sender: TObject);
    function  GetMasterSource: TDataSource;
    procedure SetMasterSource(const AValue: TDataSource);
    function  GetMasterFields: string;
    procedure SetMasterFields(const AValue: string);
    // 행 튜플(FSortKeys 순서)이 FRangeStart/FRangeEnd 경계(포함) 안에 있는지 사전식(lexicographic
    //   tuple) 비교로 판정한다(TClientDataSet SetRange 표준과 동일 시맨틱).
    function  RowInRange(ARawRowIdx: Integer): Boolean;
    // FRangeActive:=True 로 켠 뒤 RebuildView 로 즉시 재적용하고 커서를 First 로 이동한다.
    //   SetRange/EditRangeStart/EditRangeEnd 공용 — FSortKeys 가 없으면 예외.
    procedure ApplyRangeAndRefresh;
    procedure SnapshotOriginalIfFirst(ARawRowIdx: Integer);
    function  MakeDefaultRow: TMemoryRow;
    procedure SetLogChanges(AValue: Boolean);
    procedure SetStatusFilter(AValue: TRowUpdateStatusSet);
    function  GetSavePoint: Int64;
    procedure SetSavePoint(AValue: Int64);
    procedure SetUpdateDataSet(AValue: TCustomMemoryDataSet);
    function  SameCell(AField: Integer; const ALeft, ARight: Variant): Boolean;
    function  KeyTextOf(AGuard: TObject; const ARow: TMemoryRow): string;   // 오류 글에 쓸 키(AGuard 는 TUniqueGuard)
    // 저널 엔트리 1개를 역방향으로 되돌린다(Undo/SavePoint 공용 — Task 5).
    procedure RollbackEntry(const AEntry: TChangeEntry);
    // Insert Post/AppendRow 로 추가되는 행의 ftAutoInc Null 셀에 순번을 채운다(명시값은 존중).
    procedure ApplyAutoInc(var ARow: TMemoryRow);
    // 적재 완료 후 ftAutoInc 컬럼의 로드된 값 중 최댓값을 찾아 다음 채번값을 전진시킨다.
    //   LoadFromDataSet·LoadFromStream(v2/v3) 이 공유 — 소스 값이 채번 카운터를 앞지르지 않게 보정한다.
    procedure AdvanceAutoIncFromLoadedRows;
    // 셀 1개를 SCMD v4 와이어로 기록한다(present 바이트 + 타입클래스별 페이로드).
    //   Save 본문·원본 스냅샷 저장이 공유한다.
    procedure WriteCell(AStream: TStream; AFieldIdx: Integer; const AValue: Variant); overload;
    // Store 직결 오버로드 — 경계 Variant 생성 없이 typed 게터에서 직접 동일 바이트를 기록한다
    //   (와이어 포맷 절대 불변 — Variant 오버로드와 바이트 단위 동일 출력). SaveToStream 본문이 사용.
    procedure WriteCell(AStream: TStream; AStore: TColumnStore; ARowIdx, AFieldIdx: Integer); overload;
    // 셀 1개를 읽어 복원한다. AVer 로 v2/v3(하위호환) 경로를 분기한다
    //   (v2 BLOB=Null, v2/v3 Currency=Double 라벨). Save 대칭 — 로더가 공유한다.
    procedure ReadCell(AStream: TStream; AFieldIdx: Integer; AVer: Integer; out AValue: Variant); overload;
    // Store 직결 오버로드 — 읽은 값을 Variant 경유 없이 typed Set 으로 직접 기록한다(판독 바이트
    //   시퀀스는 Variant 오버로드와 완전히 동일 — 목적지만 다르다). LoadFromStream 본문이 사용.
    procedure ReadCell(AStream: TStream; AStore: TColumnStore; ARowIdx, AFieldIdx: Integer; AVer: Integer); overload;
    // XML 셀 1개를 <f name=".." [null="1"]>text</f> 로 기록한다. SaveToXMLStream 전용.
    //   tcDataSet(중첩) 셀은 <f name="..">&lt;dataset&gt;재귀&lt;/dataset&gt;</f> 형태로 자식을
    //   AppendXmlDatasetBody 로 재귀 기록한다.
    procedure AppendXmlCell(ASb: TStringBuilder; AFieldIdx: Integer; const AValue: Variant);
    // 셀 값(non-null) → 텍스트. AppendXmlCell/AppendCsvCell 공용(값→문자열 변환 단일 원천).
    //   수치류는 로케일 무관 왕복을 위해 TFormatSettings.Invariant 사용.
    function  CellToText(AFieldIdx: Integer; const AValue: Variant): string;
    // CSV 셀 1개를 스트림버퍼에 추가한다(콤마 구분자는 호출측 담당). NULL=빈 필드(비인용),
    //   빈 문자열=""(강제 인용)로 구별해 LoadFromCSV 파서가 되돌릴 수 있게 한다.
    procedure AppendCsvCell(ASb: TStringBuilder; AFieldIdx: Integer; const AValue: Variant);
    // 지정한 raw 행 집합(ARawIndices) 1건에 대한 스칼라 집계 계산 — Aggregate()(전체 FVisible)와
    //   RecalcAggregates(그룹 분할된 부분집합)가 공유하는 단일 원천(로직 중복 금지). tcBcd 규칙은
    //   Aggregate() 와 동형(BcdCompare/Invariant).
    { 집계 — 한 행이 고쳐지기 앞뒤로 그 행만 빼고 더한다 }
    function  CreateTotals(AItem: TAggregateItem): TObject;
    procedure CountRow(ARawRowIdx, ADirection: Integer);
    { 행을 고치기 앞에 부른다. EndRowChange 에 돌려줄 표시 }
    function  BeginRowChange(ARawRowIdx: Integer): Int64;
    { 고친 뒤에 — 그 사이에 처음부터 다시 셌으면(보기를 다시 지었으면) 할 일이 없다 }
    procedure EndRowChange(ARawRowIdx: Integer; AMark: Int64);
    procedure CountAll(AItems: TAggregates; ARaiseOnLevelExceeded: Boolean);
    procedure SyncFieldTotals;
    procedure DoAggregatesUpdated;
    function  GetActiveAggs(AIndex: Integer): TList;
    { 화면이나 처리기가 보고 있는 행 — 계산 중이면 계산 중인 행, 거르는 중이면 그 행. -1 = 없음 }
    function  ShownRow: Integer;
    // AggregatesActive 세터 — True 전환 시 즉시 RecalcAggregates(필드/GroupingLevel 오류 조기 발견),
    //   False 전환 시 모든 항목 캐시를 비워 Value 가 Null 이 되게 한다.
    procedure SetAggregatesActive(AValue: Boolean);
    // Aggregates 컬렉션 세터 — .dfm 스트리밍(TWriter.WriteProperty)을 위해 필수.
    //   TWriter 는 tkClass published 프로퍼티의 스트리밍 시 Setter 의 존재를 게이트로 사용한다
    //   (Setter 없으면 스킵) — Schema 와 동일 패턴.
    procedure SetAggregates(const AValue: TAggregates);
    function  GetThreadSafe: Boolean;
    procedure SetThreadSafe(AValue: Boolean);
    function  GetStringStorage: TStringStorage;
    procedure SetStringStorage(AValue: TStringStorage);
    // 데이터 조작 API 직렬화 가드 — ThreadSafe=False 면 분기 1회로 no-op(오버헤드 거의 0).
    //   try/finally 로 항상 짝을 맞춰 호출한다(호출부 계약 — 예외 시에도 UnlockData 보장).
    procedure LockData; inline;
    procedure UnlockData; inline;
    // F2(클론 카운터 발산) 해결 — 클론(FOwnsData=False & Assigned(FMaster))이면 원본 카운터를
    //   증가·반환해 원본/클론 교차 편집 시 저널 Seq·autoinc 채번이 중복되지 않게 한다.
    function  NextSeqValue: Int64;
    function  NextAutoIncValue: Int64;
    function  IsAggregatesStored: Boolean;
  protected
    /// <summary>필드 표시 이름(한글) 목록을 바꾼다. 열려 있으면 바로 옮긴다.</summary>
    procedure SetFieldLabels(AValue: TStrings);
    /// <summary>표시 이름 목록이 바뀌었을 때 — 열려 있으면 바로 옮긴다.</summary>
    procedure FieldLabelsChanged(ASender: TObject);
    /// <summary>열린 뒤, AfterOpen 처리기보다 먼저 표시 이름을 옮긴다.</summary>
    procedure DoAfterOpen; override;
    /// <summary>
    ///   필드 표시 이름 — 한 줄에 <c>필드이름=한글 이름</c>. 열 때 각 필드의 <c>DisplayLabel</c> 로 옮겨,
    ///   그리드 머리글·라벨·생성 화면이 한글 이름을 쓴다.
    /// </summary>
    /// <remarks>
    ///   주의: 영속 필드가 없어도 살아남게 데이터셋이 들고 있다 — 동적 필드는 열 때마다 새로 만들어져 <c>DisplayLabel</c> 을 잃는다.
    ///   목록에 없는 필드는 건드리지 않는다(영속 필드에 직접 쓴 DisplayLabel 은 그대로).
    /// </remarks>
    property FieldLabels: TStrings read FFieldLabels write SetFieldLabels;
    /// <summary>변경 이력은 그대로 둔 채 추적만 켜거나 끈다.</summary>
    /// <remarks>
    ///   주의: <c>LogChanges := False</c> 는 그 순간의 변경을 <b>새 기준점으로 확정</b>한다(미적용 변경이 사라진다).
    ///   서버에서 행을 더 가져와 붙이는 것처럼 「이 일만 변경으로 세지 않으려는」 자리에는 이것을 쓴다.
    /// </remarks>
    /// <param name="AValue">추적 여부.</param>
    procedure SetLogChangesKeepingLog(AValue: Boolean);
    /// <summary>데이터 저장소를 비워도 되는가 — 저장소를 소유하고, 그것을 함께 보는 클론이 없을 때만 참.</summary>
    /// <remarks><see cref="Clear"/> 는 그렇지 않으면 예외를 낸다. 닫을 때 저장소를 비우는 파생 클래스가 먼저 묻는다.</remarks>
    function  CanClearStore: Boolean;
    // 서버로 보낼 변경이 남아 있는지 — 메모리에만 있는 자료에서는 늘 False
    function  HasUnsentChanges: Boolean; virtual;
    // 인덱스 이름을 지금 필드 구성으로 풀 수 있는지. 아니면 열 때 푼다
    function  CanResolveIndex: Boolean; virtual;
    // 서버로 보내지 않은 변경이 있으면 예외 — 행을 통째로 바꾸기 전에
    procedure CheckNoUnsentChanges;
    { IRowBatch — 변경 기록(저널)으로 되돌린다. 추적을 끈 데이터셋도 그동안만 켠다.
      주의: DoImmediateFlush 를 재정의해 다른 곳에 쓰는 파생 클래스는 이것들도 재정의해 그곳도 함께 되돌려야 한다. }
    function  RowBatchError: string; virtual;
    function  RowBatchStores: Boolean; virtual;
    procedure BeginRowBatch; virtual;
    procedure CheckRowBatch; virtual;
    procedure CommitRowBatch; virtual;
    procedure RollbackRowBatch; virtual;
    // 여러 행을 고치는 중이면 예외 — 행 번호나 변경 기록을 버리는 일 앞에
    procedure CheckNoRowBatch;
    // 그 사이 행을 비워 저널로는 되돌릴 수 없다
    property  RowBatchLost: Boolean read FRowBatchLost;
    // 보이지 않는 행과 지운 것으로 표시된 행까지 센 행 수
    function  StoredRowCount: Integer;
    // 메모리 테이블의 EmptyTable·DeleteTable. 주의: 여기서 공개하지 않는다 — TQuery·TTable 에서 부르면 서버의
    //   행이 지워지는 줄 알기 쉽다.
    procedure InternalEmptyTable;
    procedure InternalDeleteTable;
    { 계산 필드 — TCalcRowsDataSet 이 묻는다 }
    function  FilteredRow: Int64; override;
    function  RowOfRecNo(ARecNo: Integer): Int64; override;
    function  ShowsNoRow: Boolean; override;
    function  EditsRow: Boolean; override;
    function  InternalCalcCount: Integer; override;
    function  InternalCalcField(AIndex: Integer): TField; override;
    function  EditedInternalCalc: TArray<Variant>; override;
    function  SameInternalCalc(AIndex: Integer; const ALeft, ARight: Variant): Boolean; override;
    function  WantsInternalCalc(ARow: Int64; AOnlyBlank: Boolean): Boolean; override;
    { 서버로 갈 수 있는 열의 수 — fkInternalCalc 필드의 열은 그 뒤에 있다. 변경(델타)에는 이만큼만 든다 }
    function  SentFieldCount: Integer;
    { 필드 구성에서 처음 APlace 번째이던 열의 지금 자리 }
    function  LoadedFieldIndex(APlace: Integer): Integer;
    function  GetRecord(Buffer: TRecBuf; GetMode: TGetMode; DoCheck: Boolean): TGetResult; override;
    function  GetRecordSize: Word; override;
    function  GetRecordCount: Integer; override;
    function  IsCursorOpen: Boolean; override;
    procedure InternalOpen; override;
    procedure InternalClose; override;
    procedure InternalInitFieldDefs; override;
    /// <summary>
    ///   주의: AppendRecord·InsertRecord 경로(TDataSet.AddRecord)는 InternalInsert 를 거치지 않아 편집 버퍼가 준비되지
    ///   않고, 기본 InternalAddRecord 는 비어 있다 — 그대로 두면 값이 조용히 버려져 행이 0개다. 새 행 알림
    ///   (두 경로 모두 dsInsert)에서 편집 버퍼를 준비하고, InternalAddRecord 는 InternalPost 로 넣는다.
    /// </summary>
    procedure DoOnNewRecord; override;
    procedure InternalAddRecord(Buffer: TRecBuf; Append: Boolean); override;
    /// <summary>
    ///   스키마의 형·크기를 TFieldDef 에 넣을 모양으로 맞춘다(ftString→ftWideString 등). InternalInitFieldDefs 와
    ///   TMemoryDataSet 의 디자인타임 정의(Schema 컬렉션)가 같이 쓴다.
    /// </summary>
    class procedure NormalizeFieldDefType(var AType: TFieldType; var ASize: Integer); static;
    procedure InternalFirst; override;
    procedure InternalLast; override;
    procedure InternalGotoBookmark(Bookmark: TBookmark); override;
    procedure InternalSetToRecord(Buffer: TRecBuf); override;
    procedure InternalHandleException; override;
    procedure SetRecNo(Value: Integer); override;
    function GetRecNo: Integer; override;
    function GetCanModify: Boolean; override;
    // 중첩 DataSource 표준(TDataSet.GetDataSource) — 마스터 쪽 DataSource 를 반환해 순환
    //   마스터-디테일 연결 감지(TDataSource.IsLinkedTo)가 이 디테일도 체인으로 인식하게 한다.
    function GetDataSource: TDataSource; override;
    function GetBookmarkFlag(Buffer: TRecBuf): TBookmarkFlag; override;
    procedure SetBookmarkFlag(Buffer: TRecBuf; Value: TBookmarkFlag); override;
    procedure GetBookmarkData(Buffer: TRecBuf; Data: TBookmark); override;
    procedure SetBookmarkData(Buffer: TRecBuf; Data: TBookmark); override;

    procedure SetFiltered(Value: Boolean); override;
    procedure SetFilterText(const Value: string); override;
    procedure SetFilterOptions(Value: TFilterOptions); override;
    procedure SetOnFilterRecord(const Value: TFilterRecordEvent); override;

    procedure InternalEdit; override;
    procedure InternalInsert; override;
    procedure InternalPost; override;
    procedure InternalCancel; override;
    procedure InternalDelete; override;
    procedure SetFieldData(Field: TField; Buffer: TValueBuffer); overload; override;

    // 표시 매핑 중앙 재구성: ①ResetVisible ②ApplyFilter ③ApplySort. Active 면 Resync+First 는 호출측.
    procedure RebuildView;

    // 행의 값을 넣지 않은 필드를 적어 둔다. 비어 있는 것이 없으면 지운다
    procedure KeepUnset(ARawRowIdx: Integer; const AUnset: TArray<Boolean>; const ARow: TMemoryRow);

    // 변경 저널에 엔트리 1개 추가(Undo/SavePoint 전용 — Task 5 소비). LogChanges=False 면 no-op.
    procedure JournalAppend(AKind: TRowChangeKind; ARawRowIdx: Integer; APrevStatus: TRowUpdateStatus; const ABefore: TMemoryRow);

    /// <summary>
    ///   엔진이 행을 변형하기 **직전**에 호출하는 write-through 훅(기본 no-op).
    ///   자손(TQuery 즉시 모드)이 override 해 대응하는 SQL(INSERT/UPDATE/DELETE)을 즉시
    ///   발사한다. 예외가 발생하면 그대로 전파되어 InternalPost/InternalDelete 가 중단되고
    ///   엔진 상태는 변형 전 그대로 유지된다(dsEdit/dsInsert 는 FEditRow 가 살아 있어 편집
    ///   상태가 보존된다) — 즉 "DB 성공 후에만 메모리 반영".
    /// </summary>
    /// <param name="AKind">변형 종류. ckInsert / ckModify / ckDelete.</param>
    /// <param name="ARawRowIdx">대상 행의 raw 인덱스. ckInsert 는 아직 행이 없으므로 -1.</param>
    /// <param name="AOldRow">
    ///   변형 전 현재 행값(ckModify/ckDelete). ckInsert 는 원본이 없으므로 nil(빈 배열).
    /// </param>
    /// <param name="ANewRow">
    ///   변형 후 새 행값(ckInsert/ckModify). ckDelete 는 nil(빈 배열). var 로 넘겨
    ///   훅이 서버 생성키(AUTO_INCREMENT 등)를 되채울 수 있게 한다(후속 태스크 소비).
    /// </param>
    procedure DoImmediateFlush(AKind: TRowChangeKind; ARawRowIdx: Integer;
      const AOldRow: TMemoryRow; var ANewRow: TMemoryRow); virtual;
    // 넣고 있는 행에서 아무도 값을 넣지 않은 필드(DoImmediateFlush 가 본다)
    property UnsetInEdit: TArray<Boolean> read FEditUnset;

    /// <summary>
    ///   현재 활성 행의 필드값 — dsEdit/dsInsert 중이면 FEditRow, 그 외 FStore[raw].
    /// </summary>
    function GetActiveFieldValue(AFieldIdx: Integer): Variant; virtual;
    // 편집 행에 값을 넣고 변경을 알린다 — SetFieldData·SetFieldCurrency 공용
    procedure StoreEditValue(AField: TField; AFieldIdx: Integer; const AValue: Variant);
    function GetFieldCurrency(Field: TField; out Value: Currency): Boolean; override;
    function SetFieldCurrency(Field: TField; const Value: Currency): Boolean; override;

    // 바뀐 행을 UpdateDataSet 으로 저장한다 — 자손의 ApplyUpdates 가 부른다.
    function SaveDelta(AMaxErrors: Integer): Integer;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;

    // raw 행으로 커서를 옮긴다. 보기에 없으면 옮기지 않고 False.
    function GotoRawRow(ARawRowIdx: Integer): Boolean;

    // 현재 표시(visible) 커서 위치의 raw 인덱스. BOF/EOF 등 유효한 행이 없으면 -1.
    //   자손(TQuery.RefreshRecord)이 SetRowValues 대상 행을 특정할 때 사용.
    function CurrentRawRowIdx: Integer;

    // N>0 그룹 집계용 — 활성 정렬(FSortKeys) 선두 ALevel 개 키의 값 튜플을 충돌 없는 그룹키 문자열로
    //   결합한다(각 키 CellToText + NULL 전용 마커(#0) + 키 구분자(#1) — 둘 다 CellToText 결과에
    //   나타나지 않는 제어문자라 값 충돌이 없다). RecalcAggregates 와 TAggregateItem.GetValue(같은
    //   유닛의 protected 접근)가 공유한다.
    function BuildGroupKey(ARawRowIdx: Integer; ALevel: Integer): string;

    // 현재 활성 정렬 키(FSortKeys) 개수 — FSortKeys 는 strict private 라 TAggregateItem.GetValue
    //   가 직접 접근할 수 없다. GroupingLevel 레벨가드(BuildGroupKey 호출 전 범위 확인) 전용 노출.
    function ActiveSortKeyCount: Integer;
    { 집계 항목이 읽는 것 }
    function AggregateIsUsed(AItem: TAggregateItem): Boolean;
    function IsFieldTotals(AItems: TAggregates): Boolean;
    function AggregateValueOf(AItem: TAggregateItem): Variant;
    function AggregateTypeOf(AItem: TAggregateItem): TFieldType;
    procedure AggregateRedefined(AItem: TAggregateItem);
    function GetAggregateValue(Field: TField): Variant; override;
    procedure ResetAggField(Field: TField); override;

    // Aggregates(TAggregates)/AggregatesActive 배선 지점 — RebuildView 말미와 편집 커밋 3곳
    //   (AppendRow/InternalPost/InternalDelete, NotifyClones 훅과 같은 위치)에서 FAggregatesActive=True
    //   일 때 호출된다. 항목별로 캐시를 비우고 GroupingLevel=0/N>0 에 따라 전체값 또는 그룹별 값을
    //   재계산해 각 TAggregateItem 의 캐시에 채운다. TAggregates.Update(항목 추가/삭제 시)도 호출.
    //   GroupingLevel 이 활성 정렬 키 수를 넘는 항목은 기본적으로(ARaiseOnLevelExceeded=False) 예외
    //   대신 캐시를 비운 채 스킵한다(Value 읽기 가드와 동일하게 Null 로 수렴) — ClearSort/IndexName
    //   변경/짧은 인덱스 전환 같은 일상 조작이 RebuildView 내부 깊숙이에서 EDatabaseError 로 끊기지
    //   않도록 암묵 재계산 경로는 관용적으로 처리한다. SetAggregatesActive(True) 진입 시의 즉시 1회
    //   계산만 ARaiseOnLevelExceeded=True 로 호출해 설정 오류를 조기 발견한다(문서 계약 유지).
    procedure RecalcAggregates(ARaiseOnLevelExceeded: Boolean = False);

    /// <summary>
    ///   지정한 raw 행을 <c>AValues</c> 로 직접 교체한다. <c>LogChanges</c>/변경 저널과 무관하게
    ///   즉시 대입하며 변경으로 기록되지 않는다 — DB 재조회로 행을 최신화하는 리프레시 전용이다
    ///   (델타가 아니다). <c>Active</c> 상태면 <c>Resync([])</c> 로 화면 표시를 갱신한다.
    /// </summary>
    /// <param name="ARawRowIdx">교체할 행의 raw 인덱스.</param>
    /// <param name="AValues">새 행 값. 길이가 현재 스키마 필드 수나 <see cref="SentFieldCount"/> 와 같아야 한다.</param>
    /// <exception cref="EDatabaseError">
    ///   <c>ARawRowIdx</c> 가 범위를 벗어나거나 <c>AValues</c> 의 길이가 스키마 필드 수와 다르면 발생.
    /// </exception>
    procedure SetRowValues(ARawRowIdx: Integer; const AValues: TMemoryRow);

    // Refresh 시 필드/스키마 바인딩은 유지한 채 행 데이터만 비운다(Close 하지 않음).
    //   자손(TQuery.InternalRefresh)이 활성 상태에서 in-place 재적재할 때 사용.
    procedure ClearDataKeepFields;

    // BLOB 필드 IO — CreateBlobStream 이 사용. 활성 행/FEditRow 의 Variant 를 바이트로 왕복.
    function  GetBlobFieldBytes(AFieldIdx: Integer): TBytes;
    procedure SetBlobFieldBytes(AField: TField; AFieldIdx: Integer; const ABytes: TBytes);

    // 개별 컬럼 추가/삭제 — 미적용 델타가 있으면 금지. Active 면 Close→스키마 변경→재Open
    //   (행 데이터는 Close 에도 유지되므로 보존됨). TMemoryDataSet 이 public 으로 승격해 노출한다.
    //   클론(FOwnsData=False)이거나 살아있는 클론이 있으면(FClones.Count>0) 금지 — 공유 데이터 코어의
    //   스키마·행 형상이 클론과 어긋나는 것을 방지한다(클론은 FSchema/FStore 를 참조 공유하므로).
    procedure InternalAddField(const AName: string; ADataType: TFieldType; ASize: Integer);
    procedure InternalDeleteField(const AName: string);

    // CloneCursor 가 생성한 새 인스턴스(Self)를 AOrigin 의 데이터 코어(FSchema/FStore/FRowStatus/
    //   FOriginal/FJournal/FNextSeq/FAutoInc*)에 참조 공유로 연결한다. Self 의 Create 가 만든
    //   빈 소유 리소스는 해제하고 AOrigin 의 것을 그대로 대입(얕은 공유 — TList/TDictionary 는
    //   같은 객체, FSchema 는 같은 동적배열 참조)한다. 뷰(FVisible 등)는 Self 의 것을 그대로 유지한다
    //   (Create 가 이미 독립적으로 만들어 둠). AReset=False 면 AOrigin 의 정렬/필터/Range 도 값으로
    //   복사한다. 끝에서 RebuildView 로 새 뷰를 최초 구성한다(Open 여부와 무관하게 안전).
    procedure AttachSharedData(AOrigin, AView: TCustomMemoryDataSet; AReset: Boolean);
    { 필드 구성이 정해진 뒤 — 정의를 따로 갖는 데이터셋(TMemTable)이 제 정의를 맞춘다. 구성이 비워질 때는 부르지 않는다 }
    procedure SchemaChanged; virtual;
    { 데이터를 제가 갖는가 — 다른 데이터셋의 것을 함께 보는 커서면 False }
    property OwnsData: Boolean read FOwnsData;
    function  GetData: OleVariant;
    procedure SetData(const AValue: OleVariant);
    function  GetDelta: OleVariant;
    { 영속 필드(TField)들로 필드 구성을 짓는다 — 계산·찾기 필드는 빼고 }
    function  SchemaOfFields: TArray<TMemoryFieldDef>;
    { 새 필드 구성으로 바뀌어도 고른 인덱스를 놓치지 않게 — ALoad 앞뒤로 적어 두었다 되살린다 }
    procedure KeepingIndex(const ALoad: TProc);
    function  HasAllFields(const AIndexFields: string): Boolean;

    // 원본(AOrigin) 소멸 시 각 클론에 대해 호출된다. 공유 참조를 끊고 자체 빈 소유 데이터코어로
    //   전환해(FOwnsData:=True, FMaster:=nil) 이후 모든 접근(RecordCount 등)이 예외/AV 없이
    //   "빈 데이터셋"처럼 안전하게 동작하도록 한다.
    procedure DetachSharedData;

    // AppendRow/InternalPost/InternalDelete 가 데이터 코어를 변형한 직후 호출 — 공유 데이터 코어를
    //   보는 원본+모든 형제 클론의 뷰(FVisible)를 RebuildView 로 재구성해 편집을 전파한다.
    //   FNotifying 가드로 재진입(원본↔클론 상호 통지)에 의한 무한루프를 차단한다.
    procedure NotifyClones;

    // JSON {"schema":[...],"rows":[...]} 본문을 ARoot 에 채운다 — SaveToJSONStream(최상위)과
    //   SetJsonCellValue(전역 함수, tcDataSet arm)의 중첩 재귀가 공유하는 단일 원천. protected(강한
    //   private 아님)인 이유: 같은 유닛의 전역 함수(클래스 메서드 아님)가 호출해야 하기 때문
    //   — Delphi 는 strict private 를 그 클래스의 메서드로만 한정하지만 protected/private 는
    //   같은 유닛 전체에서 접근 가능하다.
    procedure BuildJsonDatasetBody(ARoot: TJsonObject; ARows: TSaveRows = srAll);
    procedure WriteJsonSchema(ARoot: TJsonObject; AFieldCount: Integer);
    // {"schema":[...],"changes":[...]} — 바뀐 행만
    procedure BuildJsonDelta(ARoot: TJsonObject);
    procedure ReadJsonChanges(AChanges: TJsonArray);
    // JSON {"schema":...,"rows":...} 본문을 이 인스턴스(Self)에 적재한다(Close+Clear 로 시작) —
    //   LoadFromJSONStream(최상위)과 ParseJsonCellValue(tcDataSet arm)의 중첩 재귀가 공유하는
    //   단일 원천. 로드 후에도 Open 하지 않는다(최상위 LoadFromJSONStream 관례와 동형).
    procedure ApplyJsonDatasetBody(ARoot: TJsonObject);

    // <dataset>본문(schema+rows)을 ASb 에 추가한다(<?xml?> 프롤로그 제외) — SaveToXMLStream(최상위)
    //   과 AppendXmlCell(같은 클래스 메서드지만 LHolder.DataSet 이 TMemoryDataSet 정적 타입이라 strict
    //   private 로는 E2361 — protected 로 둔다)의 tcDataSet arm(중첩)이 재귀적으로 공유하는 단일 원천.
    procedure AppendXmlDatasetBody(ASb: TStringBuilder; ARows: TSaveRows = srAll);
    // 이미 파싱된 <dataset> 노드에서 schema+rows 를 이 인스턴스(Self)에 적재한다(Close+Clear 로
    //   시작) — LoadFromXMLStream(최상위)과 tcDataSet 셀 파싱(중첩, 재귀)이 공유하는 단일 원천.
    //   로드 후에도 Open 하지 않는다(최상위 LoadFromXMLStream 관례와 동형).
    procedure LoadXmlDatasetNode(ADatasetNode: HXmlNode);

    /// <summary>
    ///   현재 스키마(컬럼 정의 배열, 읽기 전용) — 자손(<c>TQuery.AppendRowsFromQueryResult</c> 등)
    ///   전용 protected 접근자. 이 계층 밖(<see cref="TSCVirtualQuery"/> 등 vtab 브리지)에서 다른
    ///   인스턴스의 스키마를 읽어야 하면 구현부 전용 cracker 클래스(<c>TSCDataSetCracker</c> 패턴)를
    ///   사용한다 — 공개 표면을 넓히지 않는다.
    /// </summary>
    property SchemaDefs: TArray<TMemoryFieldDef> read FSchema;
  public
    /// <summary>북마크 두 개의 앞뒤 순서를 비교합니다(<c>TDataSet</c> 계약).</summary>
    /// <returns>Bookmark1 이 앞이면 음수, 같으면 0, 뒤면 양수.</returns>
    function CompareBookmarks(Bookmark1, Bookmark2: TBookmark): Integer; override;
    /// <summary>북마크의 행으로 갈 수 있는지 — 지워졌거나 필터·범위·마스터에 걸려 보이지 않는 행이면 False.</summary>
    function BookmarkValid(Bookmark: TBookmark): Boolean; override;
    /// <summary>현재 레코드의 필드 값을 버퍼로 읽습니다(<c>TDataSet</c> 계약).</summary>
    /// <returns>값이 NULL 이 아니면 True.</returns>
    function GetFieldData(Field: TField; var Buffer: TValueBuffer): Boolean; override;
    /// <summary>BLOB·메모 필드를 읽고 쓸 스트림을 만듭니다(<c>TDataSet</c> 계약).</summary>
    /// <returns>호출측이 <b>해제할 책임</b>이 있는 스트림.</returns>
    function CreateBlobStream(Field: TField; Mode: TBlobStreamMode): TStream; override;
    /// <summary>조건에 맞는 첫 행을 찾아 <b>커서를 그 행으로 옮깁니다</b>.</summary>
    /// <param name="KeyFields">검색 키 필드명(<c>;</c> 구분, 복수 가능).</param>
    /// <param name="KeyValues">검색 키 값. 필드가 하나면 단일값, 여럿이면 배열 Variant.</param>
    /// <param name="Options">부분 일치·대소문자 무시 옵션.</param>
    /// <returns>찾아서 이동했으면 True. 못 찾으면 커서는 그대로입니다.</returns>
    /// <exception cref="EDatabaseError"><c>KeyFields</c> 에 없는 필드명이 있으면 발생합니다.</exception>
    function Locate(const KeyFields: string; const KeyValues: Variant;
      Options: TLocateOptions): Boolean; override;

    /// <summary>
    ///   커서를 이동하지 않고 <c>KeyFields</c>/<c>KeyValues</c> 로 정확 일치하는 첫 행을 찾아
    ///   <c>ResultFields</c> 값을 반환한다(내부적으로 <see cref="Locate"/> 와 같은 매칭 로직을
    ///   공유하되 <c>RecNo</c>/현재 행은 변경하지 않는다).
    /// </summary>
    /// <param name="KeyFields">검색 키 필드명(','/';' 구분, 복수 가능).</param>
    /// <param name="KeyValues">검색 키 값(필드 1개면 단일값, 복수면 배열 Variant).</param>
    /// <param name="ResultFields">반환할 필드명(','/';' 구분). 1개면 값 자체, 복수면 VarArrayOf.</param>
    /// <returns>일치하는 행이 없으면 Null. 있으면 결과 필드 값(단일) 또는 VarArray(복수).</returns>
    /// <exception cref="EDatabaseError">KeyFields/ResultFields 에 존재하지 않는 필드명이 있으면 발생.</exception>
    function Lookup(const KeyFields: string; const KeyValues: Variant;
      const ResultFields: string): Variant; override;

    /// <summary>
    ///   ASource 가 <c>TDataSet</c>이면 <see cref="LoadFromDataSet"/>(기본 옵션
    ///   <c>[loStructure, loData]</c>)로 위임한다. 그 외 소스 타입은 <c>inherited</c>(TPersistent
    ///   기본 동작)로 처리한다.
    /// </summary>
    /// <param name="ASource">복사할 원본. <c>TDataSet</c> 계열이면 구조+데이터를 통째로 적재한다.</param>
    procedure Assign(ASource: TPersistent); override;

    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   컬럼 구성을 정의합니다. 기존 데이터는 <b>모두 지워집니다</b>.
    /// </summary>
    /// <remarks>주의: 데이터셋이 열려 있으면 먼저 닫힙니다.</remarks>
    procedure SetSchema(const ADefs: array of TMemoryFieldDef);
    /// <summary>값을 나열해 맨 뒤에 행 하나를 붙입니다.</summary>
    /// <param name="AValues">스키마 순서대로의 값. 필드 수보다 적으면 나머지는 NULL 입니다.</param>
    /// <remarks>
    ///   주의: <c>Insert</c>/<c>Post</c> 를 거치지 않는 <b>대량 적재용</b> 경로라 변경 이력에 남지
    ///   않습니다. 편집 이력이 필요하면 표준 <c>TDataSet</c> 편집 경로를 쓰십시오.
    /// </remarks>
    procedure AppendRow(const AValues: array of Variant);
    /// <summary>
    ///   <see cref="AppendRow"/> 여러 번을 한 묶음으로 처리하기 시작합니다. 묶음 동안에는 행을
    ///   저장만 하고, 뷰(필터·정렬·범위)·집계·연결 컨트롤 갱신은 <see cref="EndAppendBatch"/> 에서
    ///   <b>한 번만</b> 합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>정렬이나 필터가 켜진 상태에서 행을 많이 붙일 때는 반드시 묶는다.</b> 묶지 않으면 행
    ///   하나마다 뷰 전체를 다시 정렬해 n 행에 O(n² log n) 이 든다 — 정렬을 켠 채 16,000 행을
    ///   붙이는 데 236 초가 걸린다.
    ///   <para>짝을 반드시 맞춘다 — <c>try..finally</c> 로 감싼다. 중첩해도 되며 가장 바깥
    ///   <see cref="EndAppendBatch"/> 에서만 뷰를 다시 짓는다. 묶음 중에는 새 행이 뷰에 아직 없다.</para>
    /// </remarks>
    procedure BeginAppendBatch;
    /// <summary>
    ///   <see cref="BeginAppendBatch"/> 로 연 묶음을 닫습니다. 가장 바깥 묶음이 닫히고 그 사이에 행이
    ///   붙었으면 뷰를 한 번 다시 짓고 연결된 컨트롤·클론에 알립니다.
    /// </summary>
    procedure EndAppendBatch;
    /// <summary>모든 행을 지웁니다. 스키마는 남습니다.</summary>
    procedure Clear;

    /// <summary>
    ///   현재 행의 <c>ftDataSet</c>(중첩) 필드 셀에 저장된 자식 데이터셋을 반환한다(Phase 3 T2).
    ///   셀이 아직 비어(Null) 있으면 <b>빈 자식을 자동 생성</b>해 셀에 채운 뒤 반환한다 — 반환값은
    ///   결코 nil 이 아니다. 새로 생성된 자식은 스키마가 비어 있으므로 사용측이
    ///   <see cref="SetSchema"/>/<see cref="AddField"/> 로 직접 구성해야 한다(v1 — FieldDef 에
    ///   자식 스키마를 내장하는 것은 비목표).
    /// </summary>
    /// <remarks>
    ///   같은 행에서 반복 호출하면 항상 같은 자식 인스턴스를 반환한다(행별로 격리). 편집 중
    ///   (dsEdit/dsInsert)이면 편집 버퍼(FEditRow)에, 아니면 커밋된 행(FStore)에 직접 채운다 —
    ///   후자는 <see cref="SetRowValues"/>와 동형으로 델타/저널을 남기지 않는 구조적 초기화다
    ///   (자식 데이터셋 자체의 변경은 자식 자신의 LogChanges 가 별도로 추적한다).
    ///   <para>
    ///   주의: RTL 표준 <c>TDataSetField.NestedDataSet</c> 경유 접근은 v1 에서 지원하지 않는다(백로그) —
    ///   RTL 은 첫 접근 시점의 자식을 <c>TField</c> 에 캐시하고 이후 부모 스크롤마다 갱신하지
    ///   않으므로, 매 행마다 최신 자식이 보장되는 이 메서드를 사용해야 한다. 상세 근거는
    ///   task-2-report.md 참조.
    ///   </para>
    ///   중첩 스키마(자신이 <c>ftDataSet</c> 필드를 가진 데이터셋)는 <see cref="CloneCursor"/>,
    ///   정렬/필터/인덱스/Range/Aggregate 의 <c>ftDataSet</c> 필드 지정을 모두 차단한다(비교 불가).
    /// </remarks>
    /// <param name="AFieldName">중첩(<c>ftDataSet</c>) 필드 이름.</param>
    /// <returns>현재 행의 자식 데이터셋(항상 non-nil).</returns>
    /// <exception cref="EDatabaseError">
    ///   필드가 없거나 <c>ftDataSet</c> 타입이 아니거나, 현재 활성 행이 없으면(BOF/EOF) 발생.
    /// </exception>
    function NestedDataSet(const AFieldName: string): TMemoryDataSet;

    /// <summary>
    ///   특정 필드 기준 정렬. AAscending=False 면 내림차순.
    /// </summary>
    procedure SortBy(const AFieldName: string; AAscending: Boolean = True);
    /// <summary>정렬을 해제하고 원래(추가된) 순서로 되돌립니다.</summary>
    procedure ClearSort;

    /// <summary>
    ///   명명 인덱스 정의를 <see cref="IndexDefs"/> 에 등록한다(TClientDataSet <c>AddIndex</c> 상당).
    ///   등록만 할 뿐 즉시 적용하지는 않는다 — 적용은 <see cref="IndexName"/> 에 이름을 대입한다.
    ///   <c>ixUnique</c>·<c>ixPrimary</c> 는 적용하지 않아도 등록한 때부터 겹치는 값을 막는다(<see cref="IndexDefs"/>).
    /// </summary>
    /// <param name="AName">인덱스 이름(고유해야 함).</param>
    /// <param name="AFields">정렬 키 필드 이름 목록(<c>;</c> 구분, 예: <c>'Age;Name'</c>).</param>
    /// <param name="AOptions">
    ///   전역 옵션. <c>ixDescending</c>/<c>ixCaseInsensitive</c> 는 <c>AFields</c> 전체에 적용된다.
    /// </param>
    /// <param name="ADescFields">내림차순을 적용할 개별 필드 목록(<c>;</c> 구분). 기본값 없음(빈 문자열).</param>
    /// <param name="ACaseInsFields">대소문자 무시를 적용할 개별 필드 목록(<c>;</c> 구분). 기본값 없음(빈 문자열).</param>
    /// <exception cref="EDatabaseError"><c>AName</c> 이 이미 등록되어 있거나 <c>AFields</c> 에 존재하지 않는 필드가 있으면 발생.</exception>
    /// <exception cref="EDuplicateKey">유일 인덱스인데 지금 있는 행들이 이미 겹치면 난다. 등록하지 않는다.</exception>
    procedure AddIndex(const AName, AFields: string; AOptions: TIndexOptions; const ADescFields: string = ''; const ACaseInsFields: string = '';
      AGroupingLevel: Integer = 0);

    /// <summary>
    ///   <see cref="IndexDefs"/> 에서 명명 인덱스 정의를 삭제한다. 삭제 대상이 현재 활성
    ///   (<see cref="IndexName"/>)이면 먼저 해제(정렬 리셋)한 뒤 삭제한다.
    /// </summary>
    /// <param name="AName">삭제할 인덱스 이름.</param>
    /// <exception cref="EDatabaseError"><c>AName</c> 이 등록되어 있지 않으면 발생.</exception>
    procedure DeleteIndex(const AName: string);
    /// <summary>이름 있는 인덱스의 이름들을 AList 에 담는다(앞의 것은 지운다).</summary>
    procedure GetIndexNames(AList: TStrings);
    /// <summary>지금 인덱스의 필드 수. 정렬하지 않으면 0.</summary>
    property IndexFieldCount: Integer read GetIndexFieldCount;
    /// <summary>지금 인덱스의 필드. 그 필드가 Fields 에 없으면 nil.</summary>
    property IndexFields[AIndex: Integer]: TField read GetIndexField;
    /// <summary>
    ///   그룹을 나눌 수 있는 단계 수 — 인덱스 정의에 GroupingLevel 이 있으면 그 값, 없으면 인덱스 필드 수.
    /// </summary>
    property GroupingLevel: Integer read GetGroupingLevel;
    /// <summary>
    ///   현재 행이 그룹(인덱스의 앞쪽 필드 ALevel 개가 같은 행들)의 처음인지 끝인지. 혼자면 [gbFirst, gbLast],
    ///   가운데면 [gbMiddle]. ALevel 0 은 보이는 행 전체. 행이 없으면 빈 집합.
    /// </summary>
    function GetGroupState(ALevel: Integer): TGroupPosInds;

    /// <summary>
    ///   시작 경계를 초기화한다(호환용 자리표시자). SC 구현은 TDataSet 표준의 필드별 순차 편집
    ///   (Insert 모드로 각 인덱스 필드에 값 대입) 대신 <see cref="SetRange"/> 배열 지정 방식을
    ///   권장하며, 이 메서드는 시작 경계 배열만 비운다(값 지정은 <see cref="EditRangeStart"/>).
    /// </summary>
    procedure SetRangeStart;

    /// <summary>
    ///   끝 경계를 초기화한다(호환용 자리표시자). <see cref="SetRangeStart"/> 참조.
    /// </summary>
    procedure SetRangeEnd;

    /// <summary>
    ///   시작 경계 값을 지정하고 즉시 Range 를 활성화해 적용한다(끝 경계는 기존 값 유지).
    ///   값 개수는 <see cref="IndexFieldNames"/> 로 지정한 정렬 키 개수 이하여야 하며, 모자란
    ///   뒤쪽 키는 무제한(하한 없음)으로 취급된다.
    /// </summary>
    /// <param name="AValues">시작 경계 값(정렬 키 순서대로).</param>
    /// <exception cref="EDatabaseError"><see cref="IndexFieldNames"/> 가 비어 있으면 발생.</exception>
    procedure EditRangeStart(const AValues: array of const); overload;
    /// <summary>
    ///   지금 시작 경계를 고친다 — SetRangeStart 와 같지만 앞서 준 값에서 시작한다. ApplyRange 로 적용한다.
    /// </summary>
    procedure EditRangeStart; overload;

    /// <summary>
    ///   끝 경계 값을 지정하고 즉시 Range 를 활성화해 적용한다(시작 경계는 기존 값 유지).
    ///   의미는 <see cref="EditRangeStart"/> 와 동일하다.
    /// </summary>
    /// <param name="AValues">끝 경계 값(정렬 키 순서대로).</param>
    /// <exception cref="EDatabaseError"><see cref="IndexFieldNames"/> 가 비어 있으면 발생.</exception>
    procedure EditRangeEnd(const AValues: array of const); overload;
    /// <summary>
    ///   지금 끝 경계를 고친다 — SetRangeEnd 와 같지만 앞서 준 값에서 시작한다. ApplyRange 로 적용한다.
    /// </summary>
    procedure EditRangeEnd; overload;

    /// <summary>
    ///   <see cref="IndexFieldNames"/>(정렬 키)를 인덱스로 삼아 [<c>AStartValues</c>..
    ///   <c>AEndValues</c>] 경계(포함)로 표시 행을 즉시 절단한다(TClientDataSet <c>SetRange</c>
    ///   상당). 여러 정렬 키가 있으면 행 튜플과 경계 튜플을 사전식(lexicographic) 비교한다 —
    ///   첫 키부터 순서대로 비교하다가 첫 불일치 키에서 대소를 결정한다(TClientDataSet 표준과 동일).
    ///   각 배열의 길이가 정렬 키 개수보다 짧으면(prefix 경계) 그 지점까지만 비교하고 그 이후 키는
    ///   무제한으로 취급되며, 경계 배열의 개별 원소가 Null 이어도 동일하게 그 지점에서 비교가
    ///   종료되어 무제한으로 취급된다. 적용 후 첫 행으로 이동한다.
    ///   Descending 인덱스 키에는 방향이 반영되지 않는다(값 자체 기준으로만 경계 비교). NULL 셀은
    ///   항상 최솟값으로 취급된다.
    /// </summary>
    /// <param name="AStartValues">하한 경계 값(정렬 키 순서대로, 경계 포함).</param>
    /// <param name="AEndValues">상한 경계 값(정렬 키 순서대로, 경계 포함).</param>
    /// <exception cref="EDatabaseError">
    ///   <see cref="IndexFieldNames"/> 가 설정되어 있지 않으면(정렬 키 없음) 발생.
    /// </exception>
    procedure SetRange(const AStartValues, AEndValues: array of const);

    /// <summary>
    ///   현재 경계(<see cref="SetRange"/>/<see cref="EditRangeStart"/>/<see cref="EditRangeEnd"/>
    ///   로 지정된 값)를 표시 행에 재적용한다. Range 가 활성 상태가 아니면 아무 동작도 하지
    ///   않는다. <see cref="RebuildView"/> 가 정렬 확정 직후 내부적으로도 호출한다.
    /// </summary>
    /// <exception cref="EDatabaseError">
    ///   Range 가 활성 상태인데 <see cref="IndexFieldNames"/> 가 비어 있으면 발생.
    /// </exception>
    procedure ApplyRange;

    /// <summary>
    ///   Range 를 비활성화하고 경계를 초기화해 전체 표시 행을 복원한다(필터/정렬은 그대로 유지).
    ///   적용 후 첫 행으로 이동한다.
    /// </summary>
    procedure CancelRange;
    /// <summary>범위로 보고 있는가.</summary>
    property Ranged: Boolean read FRangeActive;

    /// <summary>
    ///   지금 인덱스(<see cref="IndexFieldNames"/> 또는 <see cref="IndexName"/>)의 차례로 키가 같은 첫 행을 찾아 간다.
    ///   행 수가 늘어도 빠르다(이분 탐색).
    /// </summary>
    /// <param name="AKeyValues">인덱스 필드 순서의 값. 앞에서부터 일부만 주면 그 필드들만 견준다.</param>
    /// <returns>찾았으면 True. 못 찾으면 제자리에 남는다.</returns>
    /// <remarks>대소문자는 인덱스가 정한 대로 가린다. <c>Null</c> 은 값이 없는 행만 찾는다.</remarks>
    /// <exception cref="EDatabaseError">인덱스가 없거나 값의 수가 인덱스 필드 수를 넘으면 발생.</exception>
    /// <exception cref="EVariantError">필드 타입으로 읽을 수 없는 값이면 변환 예외가 난다.</exception>
    function FindKey(const AKeyValues: array of const): Boolean;
    /// <summary>키가 같은 행, 없으면 인덱스 차례에서 그 뒤에 오는 첫 행으로 간다. 그런 행도 없으면 마지막 행으로 간다.</summary>
    procedure FindNearest(const AKeyValues: array of const);
    /// <summary>찾을 값을 새로 적기 시작한다(<c>dsSetKey</c>). 인덱스 필드에 값을 넣고 <see cref="GotoKey"/> 나
    ///   <see cref="GotoNearest"/> 를 부른다.</summary>
    /// <remarks>
    ///   인덱스에 없는 필드에 넣으면 예외가 난다. <see cref="KeyFieldCount"/> 를 정하지 않으면 값을 준 필드까지만
    ///   견준다 — 델파이와 다르다(델파이는 주지 않은 필드를 NULL 로 찾는다).
    /// </remarks>
    procedure SetKey;
    /// <summary>앞서 적은 찾을 값을 이어서 고친다(<c>dsSetKey</c>).</summary>
    procedure EditKey;
    /// <summary>적어 둔 값과 키가 같은 첫 행으로 간다.</summary>
    /// <returns>찾았으면 True. 못 찾으면 제자리에 남는다.</returns>
    function GotoKey: Boolean;
    /// <summary>적어 둔 값과 키가 같은 행이나 그 뒤의 첫 행으로 간다. <see cref="KeyExclusive"/> 면 같은 행은 건너뛴다.</summary>
    procedure GotoNearest;
    /// <summary>적고 있던 찾을 값도 확정한다.</summary>
    procedure Post; override;
    /// <summary>적고 있던 찾을 값도 되돌린다.</summary>
    procedure Cancel; override;
    /// <summary>견줄 앞쪽 인덱스 필드의 수. 0 이면 값을 준 데까지. <see cref="SetKey"/> 가 0 으로 돌린다.</summary>
    property KeyFieldCount: Integer read GetKeyFieldCount write SetKeyFieldCount;
    /// <summary>True 면 <see cref="GotoNearest"/> 가 키와 같은 행을 건너뛴다. <see cref="SetKey"/> 가 False 로 돌린다.</summary>
    property KeyExclusive: Boolean read GetKeyExclusive write SetKeyExclusive;

    /// <summary>
    ///   현재 스키마와 데이터를 SCMD2 v4 이진 포맷으로 스트림에 직렬화한다(variant 행 기반).
    ///   타입 클래스별 정식 와이어를 사용하며 Currency 는 내부 표현 그대로의 스케일드
    ///   Int64(×10000)로 기록되어 부동소수 오차 없이 왕복한다. 스키마 채번 카운터
    ///   (AutoIncNext)도 함께 저장되어, 로드 후 채번이 이어진다(중복 없음).
    /// </summary>
    /// <param name="AStream">기록 대상 스트림. 현재 위치부터 이어서 쓴다.</param>
    /// <param name="AIncludeDelta">
    ///   True 면 "브리프케이스" 모드로 저장한다 — 표시행뿐 아니라 삭제 표시된 행을 포함한
    ///   전 행을 각 행의 변경 상태(TRowUpdateStatus)와 함께 기록하고, 수정/삭제 행의 원본
    ///   스냅샷(FOriginal) 섹션도 덧붙인다. 로드하면 변경 이력(ChangeCount/BuildDelta 등
    ///   델타 API)이 저장 시점 그대로 복원된다. False(기본값)면 살아 있는 모든 행을(필터·범위로
    ///   가려진 행도) 기록하며 변경 이력은 담기지 않는다(순수 데이터 스냅샷).
    /// </param>
    procedure SaveToStream(AStream: TStream; AIncludeDelta: Boolean = False); overload;
    /// <summary>변경 이력 없이 <c>ARows</c> 가 가리키는 행만 저장한다. 중첩 데이터셋은 늘 모든 행을 담는다.</summary>
    procedure SaveToStream(AStream: TStream; ARows: TSaveRows); overload;

    /// <summary>
    ///   SCMD2 이진 스트림을 읽어 스키마·데이터·(있다면)변경 이력을 복원한다. 로더는
    ///   v2..v4 를 모두 수용한다 — v2 는 BLOB 셀을 Null 로, v2/v3 은 Currency 를 Double
    ///   라벨에서 복원하며, v4 는 타입클래스 와이어·델타 섹션·autoinc 카운터를 정확히 복원한다.
    /// </summary>
    /// <param name="AStream">읽어 들일 스트림. 현재 위치부터 헤더를 파싱한다.</param>
    /// <exception cref="EDatabaseError">시그니처가 틀리거나 지원 범위를 벗어난 버전이면 발생.</exception>
    procedure LoadFromStream(AStream: TStream);

    /// <summary>
    ///   <see cref="SaveToStream"/> 를 파일로 위임한다. AIncludeDelta 의미는 동일하다.
    /// </summary>
    /// <param name="AFile">기록할 파일 경로(기존 파일은 덮어쓴다).</param>
    /// <param name="AIncludeDelta">브리프케이스(델타 포함) 저장 여부. 기본값 False.</param>
    procedure SaveToFile(const AFile: string; AIncludeDelta: Boolean = False); overload;
    /// <summary>변경 이력 없이 <c>ARows</c> 가 가리키는 행만 파일로 저장한다.</summary>
    procedure SaveToFile(const AFile: string; ARows: TSaveRows); overload;
    /// <summary>SCMD 파일을 읽어 스키마·데이터를 되살립니다.</summary>
    /// <param name="AFileName">읽을 파일 경로.</param>
    /// <remarks>기존 내용은 대체됩니다. 저장할 때 델타를 포함했다면 변경 이력도 함께 복원됩니다.</remarks>
    procedure LoadFromFile(const AFile: string);

    /// <summary>
    ///   현재 스키마와 행을 XML 스냅샷으로 직렬화한다. 기본은 필터·범위·마스터 연결로 가려진 행까지
    ///   모두이고, <c>srVisible</c> 이면 보이는 행만이다. 변경 이력(델타)은 포함되지 않는다 — 필요하면
    ///   <see cref="SaveToStream"/>의 SCMD v4 브리프케이스를 사용한다. 표현:
    ///   <c>&lt;dataset&gt;&lt;schema&gt;&lt;field name=".." type=".." size=".."/&gt;..&lt;/schema&gt;
    ///   &lt;rows&gt;&lt;row&gt;&lt;f name="..");&gt;val&lt;/f&gt;..&lt;/row&gt;..&lt;/rows&gt;&lt;/dataset&gt;</c>
    ///   (NULL 셀은 <c>&lt;f name=".." null="1"/&gt;</c>, BLOB 은 Base64 텍스트). 자체
    ///   <c>TStringBuilder</c> writer 로 UTF-8 인코딩해 기록한다.
    /// </summary>
    /// <param name="AStream">기록 대상 스트림. 현재 위치부터 이어서 쓴다.</param>
    /// <exception cref="EDatabaseError">스키마에 지원하지 않는 필드 타입이 섞여 있으면 발생.</exception>
    procedure SaveToXMLStream(AStream: TStream; ARows: TSaveRows = srAll);

    /// <summary>
    ///   <see cref="SaveToXMLStream"/> 를 파일로 위임한다.
    /// </summary>
    /// <param name="AFileName">기록할 파일 경로(기존 파일은 덮어쓴다).</param>
    procedure SaveToXML(const AFileName: string; ARows: TSaveRows = srAll);

    /// <summary>
    ///   <see cref="SaveToXMLStream"/> 이 만든 XML 스냅샷을 <c>System.Xml.Api</c> 로 파싱해
    ///   복원한다. 적재 전 <c>Close</c>/<c>Clear</c> 하며, 적재 후에는 열지 않은 상태로 둔다(호출
    ///   측이 필요 시 <c>Open</c>). 델타(변경 이력)는 포함하지 않으므로 복원된 모든 행은
    ///   <c>susUnmodified</c> 상태다.
    /// </summary>
    /// <param name="AStream">읽어 들일 스트림. 현재 위치부터 UTF-8 텍스트로 읽는다.</param>
    /// <exception cref="EDatabaseError">
    ///   XML 파싱 실패, 루트 엘리먼트가 <c>&lt;dataset&gt;</c> 이 아니거나, 필드 타입/이름이
    ///   알려지지 않은 경우 발생(무음 손실 없이 즉시 예외).
    /// </exception>
    procedure LoadFromXMLStream(AStream: TStream);

    /// <summary>
    ///   <see cref="LoadFromXMLStream"/> 을 파일로 위임한다.
    /// </summary>
    /// <param name="AFileName">읽어 들일 파일 경로.</param>
    procedure LoadFromXML(const AFileName: string);

    /// <summary>
    ///   현재 스키마와 행을 JSON 스냅샷으로 직렬화한다. 기본은 필터·범위·마스터 연결로 가려진 행까지
    ///   모두이고, <c>srVisible</c> 이면 보이는 행만이다. 변경 이력(델타)은 포함되지 않는다 — 필요하면
    ///   <see cref="SaveToStream"/>의 SCMD v4 브리프케이스를 사용한다. 표현:
    ///   <c>{"schema":[{"name","type","size"}...],"rows":[{"field":value,...}...]}</c>
    ///   (NULL 셀은 JSON <c>null</c>, BLOB 은 Base64 문자열). <c>System.Json</c>(vendored
    ///   JsonDataObjects)로 직접 빌드해 UTF-8 로 기록한다.
    /// </summary>
    /// <param name="AStream">기록 대상 스트림. 현재 위치부터 이어서 쓴다.</param>
    /// <exception cref="EDatabaseError">스키마에 지원하지 않는 필드 타입이 섞여 있으면 발생.</exception>
    procedure SaveToJSONStream(AStream: TStream; ARows: TSaveRows = srAll);

    /// <summary>
    ///   <see cref="SaveToJSONStream"/> 를 파일로 위임한다.
    /// </summary>
    /// <param name="AFileName">기록할 파일 경로(기존 파일은 덮어쓴다).</param>
    procedure SaveToJSON(const AFileName: string; ARows: TSaveRows = srAll);

    /// <summary>
    ///   <see cref="SaveToJSONStream"/> 이 만든 JSON 스냅샷을 <c>System.Json</c>으로 파싱해 복원한다.
    ///   적재 전 <c>Close</c>/<c>Clear</c> 하며, 적재 후에는 열지 않은 상태로 둔다(호출 측이
    ///   필요 시 <c>Open</c>). 델타(변경 이력)는 포함하지 않으므로 복원된 모든 행은
    ///   <c>susUnmodified</c> 상태다.
    /// </summary>
    /// <param name="AStream">읽어 들일 스트림. 현재 위치부터 UTF-8 텍스트로 읽는다.</param>
    /// <exception cref="EDatabaseError">
    ///   JSON 파싱 실패, 루트가 객체가 아니거나, 필드 타입/이름이 알려지지 않은 경우 발생
    ///   (무음 손실 없이 즉시 예외).
    /// </exception>
    procedure LoadFromJSONStream(AStream: TStream);

    /// <summary>
    ///   <see cref="LoadFromJSONStream"/> 을 파일로 위임한다.
    /// </summary>
    /// <param name="AFileName">읽어 들일 파일 경로.</param>
    procedure LoadFromJSON(const AFileName: string);

    /// <summary>
    ///   현재 스키마와 행(기본은 모든 행, <c>srVisible</c> 이면 보이는 행만)을 RFC4180 CSV 스냅샷으로 직렬화한다. 첫 행은 헤더
    ///   (필드명), 이후 각 행은 데이터다(CRLF 행 구분, UTF-8, BOM 없음). 쉼표/큰따옴표/개행이
    ///   포함된 필드만 큰따옴표로 인용하고 내부 큰따옴표는 <c>""</c>로 이스케이프한다.
    ///   <c>NULL</c> 셀은 인용하지 않은 빈 필드로, 빈 문자열 셀은 강제로 인용한 <c>""</c>로
    ///   기록해 로드 시 서로 구별할 수 있게 한다. 값 변환은 <see cref="SaveToXMLStream"/>과
    ///   동일 규칙(Invariant Float/Currency·ISO8601 날짜·BLOB Base64·tcBcd 정규화 문자열)을
    ///   공유한다. 변경 이력(델타)은 포함되지 않는다.
    /// </summary>
    /// <param name="AStream">기록 대상 스트림. 현재 위치부터 이어서 쓴다.</param>
    /// <exception cref="EDatabaseError">스키마에 지원하지 않는 필드 타입이 섞여 있으면 발생.</exception>
    procedure SaveToCSVStream(AStream: TStream; ARows: TSaveRows = srAll);

    /// <summary>
    ///   <see cref="SaveToCSVStream"/> 를 파일로 위임한다.
    /// </summary>
    /// <param name="AFileName">기록할 파일 경로(기존 파일은 덮어쓴다).</param>
    procedure SaveToCSV(const AFileName: string; ARows: TSaveRows = srAll);

    /// <summary>
    ///   <see cref="SaveToCSVStream"/> 이 만든(또는 호환되는) RFC4180 CSV 스냅샷을 자체 상태기계
    ///   파서로 읽어 복원한다. 인용 내 개행/CRLF/이스케이프(<c>""</c>→<c>"</c>)를 정확히 처리하며,
    ///   손상 CSV(종결되지 않은 인용 필드 등)는 즉시 예외를 던진다. 첫 행을 헤더(필드명)로 읽고,
    ///   기존 스키마가 있으면(<c>Length(SchemaDefs)&gt;0</c>) 헤더 이름을 현재 필드명에 매핑해 값만
    ///   적재한다(모르는 헤더는 무시, 스키마에는 있으나 헤더에 없는 필드는 <c>NULL</c>) — 이때
    ///   스키마 자체는 그대로 유지하고 기존 행 데이터만 비운다. 기존 스키마가 없으면(빈
    ///   데이터셋) 헤더의 모든 컬럼을 <c>ftWideString(Size=255)</c>로 자동 생성한다. 셀은 인용
    ///   여부 없이 완전히 빈 필드면 <c>NULL</c>, 그 외(인용된 빈 문자열 포함)는
    ///   <see cref="SaveToXMLStream"/>과 동일한 타입클래스별 텍스트 파싱으로 복원한다. 스냅샷
    ///   전용이므로 델타(변경 이력)는 담기지 않는다 — 복원된 모든 행은 <c>susUnmodified</c>다.
    ///   적재 전 <c>Active</c>면 <c>Close</c>하며, 적재 후에는 열지 않은 상태로 둔다(호출측이
    ///   필요 시 <c>Open</c>).
    /// </summary>
    /// <param name="AStream">읽어 들일 스트림. 현재 위치부터 UTF-8 텍스트로 읽는다(BOM 허용·스킵).</param>
    /// <exception cref="EDatabaseError">
    ///   CSV 에 헤더 행이 없거나, 종결되지 않은 인용 필드 등 구조가 손상됐거나, 필드 타입/텍스트가
    ///   파싱 규칙에 맞지 않으면 발생.
    /// </exception>
    procedure LoadFromCSVStream(AStream: TStream);

    /// <summary>
    ///   <see cref="LoadFromCSVStream"/> 을 파일로 위임한다.
    /// </summary>
    /// <param name="AFileName">읽어 들일 파일 경로.</param>
    procedure LoadFromCSV(const AFileName: string);

    /// <summary>
    ///   임의의 <c>TDataSet</c>(다른 TMemoryDataSet/TQuery 는 물론, DB 커넥션에 물린 데이터셋 등
    ///   다형 소스 전체)로부터 구조와 데이터를 대상으로 적재한다. ASource 가 아직
    ///   열려 있지 않으면 먼저 <c>Open</c> 한다.
    ///
    ///   <c>loStructure</c>가 켜져 있으면(기본값) 소스 필드 구성으로 대상 스키마를 새로 만든다
    ///   (<c>loAppend</c>와 함께 쓰면 대상 스키마가 이미 소스와 개수가 같아야 하며, 다르면
    ///   예외 — 이름 기반 부분 매핑은 지원하지 않는다). <c>loStructure</c>가 꺼져 있으면 대상의
    ///   기존 스키마를 그대로 쓰고, 소스 필드는 이름으로 매핑한다(대상 스키마에 없는 이름은
    ///   무시, 대상 스키마에 있으나 소스에 없는 필드는 Null 로 채워진다).
    ///
    ///   <c>loAppend</c>가 꺼져 있으면(기본값) 적재 전 대상의 기존 행을 모두 비운다. 켜져 있으면
    ///   기존 행 뒤에 소스 행을 이어 붙인다.
    ///
    ///   소스 필드 타입 중 Data.MemoryDataSet 이 지원하지 않는 타입을 만나면 기본적으로 예외가
    ///   발생한다 — <c>loSkipUnsupported</c>를 주면 해당 필드를 조용히 건너뛴다.
    ///
    ///   변경 기록: 덧붙이는 읽기는 대기 중인 변경을 그대로 두고, 붙인 행은 원래 있던 행이 된다
    ///   (<c>ChangeCount</c> 불변). 서버로 보낼 행이면 <c>loAsInserted</c> 를 준다. 통째로 바꾸는 읽기는
    ///   새 자료가 기준이 되어 변경 기록을 비운다 — 서버에 보낼 변경이 남아 있는
    ///   데이터셋(<c>CachedUpdates</c> 를 켠 <c>TQuery</c>)이면 비우지 않고 예외가 난다.
    ///
    ///   소스 커서의 북마크는 순회 후 원위치로 복원한다(북마크가 더 이상 유효하지 않으면 복원을
    ///   생략). 대상이 <c>Active</c> 상태이면 적재 후 표시 매핑을 재구성하고 첫 행으로 이동한다.
    /// </summary>
    /// <param name="ASource">구조/데이터를 읽어올 원본 데이터셋. <c>nil</c> 이면 예외.</param>
    /// <param name="AOptions">적재 방식(<see cref="TLoadOption"/> 참조). 기본값 <c>[loStructure, loData]</c>.</param>
    /// <exception cref="EDatabaseError">
    ///   ASource 가 <c>nil</c> 이거나 자기 자신(Self)이거나, <c>loAppend</c>와 <c>loStructure</c>를
    ///   함께 줬는데 스키마 필드 개수가 소스와 다르거나, <c>loSkipUnsupported</c> 없이 미지원
    ///   필드 타입을 만나면 발생.
    /// </exception>
    procedure LoadFromDataSet(ASource: TDataSet; AOptions: TLoadOptions = [loStructure, loData]);

    /// <summary><c>ASource</c> 의 행을 모두 새 행으로 넣는다. 사용자가 입력한 것과 같다.</summary>
    /// <remarks>
    ///   <c>LoadFromDataSet</c> 과 달리 <c>Append</c>·<c>Post</c> 를 거친다 — 이벤트가 나고, 기본값과 자동 증가 번호가
    ///   채워지고, 유일 인덱스가 막고, 변경 기록에 넣은 행으로 남는다. <c>TQuery</c> 면 서버에도 들어간다.
    ///   소스에서 보이는 행만 가져온다(필터·범위를 따른다). 소스와 이 데이터셋 모두 서 있던 레코드로 돌아온다.
    ///   도중에 예외가 나면 그때까지 넣은 행은 남는다.
    ///   값이 그대로 담기지 않으면(긴 글자, 넘치거나 잘리는 수) 예외가 난다.
    /// </remarks>
    /// <param name="ASource">행을 읽을 데이터셋. 닫혀 있으면 연다.</param>
    /// <param name="AFieldNames">
    ///   옮길 필드(<c>;</c> 구분). 이름이 다르면 <c>'받는필드=소스필드'</c>. 비우면 양쪽에 다 있는 데이터 필드
    ///   — 받는 쪽의 읽기 전용·자동 증가 필드와 중첩 데이터셋은 뺀다.
    /// </param>
    /// <returns>넣은 행 수.</returns>
    function AppendRowsFrom(ASource: TDataSet; const AFieldNames: string = ''): Integer;
    /// <summary>키가 같은 행은 <c>ASource</c> 의 값으로 고치고, 없으면 새 행으로 넣는다.</summary>
    /// <remarks>
    ///   <c>Edit</c>·<c>Append</c>·<c>Post</c> 를 거친다(<see cref="AppendRowsFrom"/>). 값이 모두 같은 행은 건드리지 않아
    ///   변경 기록에 남지 않는다. 필터 등으로 보이지 않는 행도 찾아 고친다. 소스에 없는 행은 그대로 둔다.
    ///   한쪽에라도 키가 같은 행이 둘 이상이면 어느 것인지 알 수 없으므로 아무것도 바꾸기 전에 예외가 난다.
    ///   키에 NULL 이 든 소스 행은 맞는 행이 없는 것으로 본다.
    /// </remarks>
    /// <param name="ASource">행을 읽을 데이터셋. 닫혀 있으면 연다.</param>
    /// <param name="AKeyFields">행을 맞춰 볼 필드(<c>;</c> 구분, <c>'받는필드=소스필드'</c> 가능).</param>
    /// <param name="AFieldNames">옮길 필드. <see cref="AppendRowsFrom"/> 과 같다.</param>
    /// <param name="AAppendMissing">키가 같은 행이 없을 때 새 행으로 넣을지. False 면 지나간다.</param>
    /// <returns>고치거나 넣은 행 수.</returns>
    function UpdateRowsFrom(ASource: TDataSet; const AKeyFields: string; const AFieldNames: string = '';
      AAppendMissing: Boolean = True): Integer;

    /// <summary>
    ///   전 컬럼(+NULL 비트맵) 물리 벡터의 할당 길이를 현재 행 수(<c>RecordCount</c> 아닌 물리
    ///   저장소 <c>RowCount</c> — 삭제 표시된 행 포함)에 정확히 맞춰, <see cref="TColumnStore"/>
    ///   의 기하 성장(×2)이 남긴 초과 용량을 회수한다. <see cref="LoadFromStream"/>/
    ///   <see cref="LoadFromXMLStream"/>/<see cref="LoadFromJSONStream"/>/<see cref="LoadFromCSVStream"/>/
    ///   <see cref="LoadFromDataSet"/>는 적재 완료 시점에 이 메서드를 자동으로 호출한다 — <c>Append</c>/
    ///   <see cref="AppendRow"/> 반복으로 대량 적재한 직후(스트림 적재를 거치지 않는 경로)에는
    ///   수동으로 호출하는 것을 권장한다. 이후 다시 행을 추가하면 그 시점부터 기하 성장이
    ///   재개된다(무해 — 트림 효과만 소멸할 뿐 데이터/시맨틱에는 영향 없다).
    /// </summary>
    procedure TrimExcess;

    /// <summary>
    ///   현재 표시(visible) 행 집합을 대상으로 스칼라 집계를 계산한다(필터/Range 반영, TClientDataSet
    ///   <c>Aggregate</c> 계열 상당). <c>akSum</c>/<c>akAvg</c>/<c>akMin</c>/<c>akMax</c> 는 NULL 셀을
    ///   제외한 값만 대상으로 하고, <c>akCount</c> 는 non-null 개수, <c>akCountAll</c> 은 NULL 여부와
    ///   무관하게 표시 행 수를 반환한다. <c>akSum</c> 은 정수 계열 필드면 <c>Int64</c>, Currency 필드면
    ///   <c>Currency</c>(담기지 않으면 십진수), 그 외 숫자 필드면 <c>Double</c> 로 반환한다. 금액·십진 필드의
    ///   <c>akAvg</c> 도 십진수다(테스트가 정수 필드의 정확한
    ///   합계를 기대하므로 부동소수 반올림 오차를 피한다). <c>akMin</c>/<c>akMax</c> 는 원본 Variant
    ///   타입을 그대로 보존한다.
    /// </summary>
    /// <param name="AKind">계산할 집계 종류.</param>
    /// <param name="AFieldName">집계 대상 필드명(대소문자 무시).</param>
    /// <returns>
    ///   집계 결과. non-null 대상 행이 없으면(<c>akCount</c>/<c>akCountAll</c> 제외) <c>Null</c>.
    /// </returns>
    /// <exception cref="EDatabaseError"><c>AFieldName</c> 이 현재 스키마에 없으면 발생.</exception>
    function Aggregate(AKind: TAggregateKind; const AFieldName: string): Variant;

    /// <summary>
    ///   유지형(자동 재계산) 집계 항목 컬렉션 — <see cref="AggregatesActive"/> 가 True 인 동안
    ///   <see cref="RebuildView"/> 말미와 편집 커밋(Insert/Edit Post, Delete) 시점마다 전체 항목이
    ///   자동 재계산된다. 이 컬렉션 자체는 뷰(커서) 소유 — <see cref="CloneCursor"/> 로 만든 클론은
    ///   원본과 독립된 빈 컬렉션으로 시작한다(<see cref="IndexDefs"/> 와 동일 방침).
    /// </summary>
    property Aggregates: TAggregates read FAggregates write SetAggregates stored IsAggregatesStored;

    /// <summary>
    ///   유지형 집계 마스터 스위치(기본 False). True 로 켜면 즉시 <see cref="Aggregates"/> 전 항목을
    ///   재계산하고(필드 미존재·GroupingLevel 초과가 있으면 이 시점에 <c>EDatabaseError</c>), 이후
    ///   편집/뷰 재구성마다 자동 재계산을 유지한다. False 로 끄면 재계산을 멈추고 모든 항목의
    ///   <c>Value</c> 가 <c>Null</c> 이 된다(캐시 무효).
    /// </summary>
    property AggregatesActive: Boolean read FAggregatesActive write SetAggregatesActive default False;

    /// <summary>
    ///   <see cref="Aggregates"/> 에서 이름으로 항목을 찾아 <see cref="TAggregateItem.Value"/> 를
    ///   반환하는 단축 메서드.
    /// </summary>
    /// <param name="AName">찾을 항목의 <see cref="TAggregateItem.Name"/>.</param>
    /// <returns>항목의 현재 캐시 값(<see cref="TAggregateItem.Value"/> 와 동일 규칙).</returns>
    /// <exception cref="EDatabaseError"><c>AName</c> 의 항목이 <see cref="Aggregates"/> 에 없으면 발생.</exception>
    function AggregateValue(const AName: string): Variant;
    /// <summary>GroupingLevel 이 AIndex 인 집계 가운데 지금 쓰이는 것(TAggregate 의 목록). 데이터셋의 것이라 해제하지 않는다.</summary>
    property ActiveAggs[AIndex: Integer]: TList read GetActiveAggs;

    /// <summary>
    ///   편집 허용 여부. True 면 Edit/Post/Insert/Delete 가능.
    /// </summary>
    property CanModify: Boolean read FCanModify write FCanModify default True;
    /// <summary>아직 서버에 반영하지 않은 변경(추가·수정·삭제) 행 수.</summary>
    function ChangeCount: Integer;
    /// <summary>현재 레코드의 변경 상태.</summary>
    function CurrentRowStatus: TRowUpdateStatus;
    /// <summary>현재 행의 변경 상태. 넣는 중인 행은 usInserted, 거르는 중에는 거르는 행의 상태다.</summary>
    function UpdateStatus: TUpdateStatus; override;
    /// <summary>지정한 행의 변경 상태.</summary>
    /// <param name="ARawRowIdx">원본 저장소 기준 행 인덱스(정렬·필터와 무관).</param>
    function GetRowStatus(ARawRowIdx: Integer): TRowUpdateStatus;
    /// <summary>
    ///   모든 미적용 변경을 <b>버리고</b> 마지막 <see cref="MergeChangeLog"/> 시점으로 되돌립니다.
    /// </summary>
    procedure CancelUpdates; virtual;
    /// <summary>변경을 모아서 저장할 곳이 있는가(<c>IPendingUpdates</c>).</summary>
    function CanSaveUpdates: Boolean; virtual;
    /// <summary>UpdatesPending 과 같다(<c>IPendingUpdates</c>).</summary>
    function HasUpdates: Boolean;
    /// <summary>모아 둔 변경을 모두 저장한다. 하나라도 저장하지 못하면 되돌리고 예외를 낸다(<c>IPendingUpdates</c>).</summary>
    procedure SaveUpdates; virtual;
    /// <summary>CancelUpdates 와 같다(<c>IPendingUpdates</c>).</summary>
    procedure DropUpdates;
    /// <summary>현재 행이 편집 중이거나 저장된 값과 다른가(<c>IRecordUpdates</c>).</summary>
    function CanRevertRecord: Boolean;
    /// <summary>편집 중이거나 되돌릴 변경이 있는가(<c>IRecordUpdates</c>).</summary>
    function CanUndoChange: Boolean;
    /// <summary>편집 중이면 치던 것만 버리고, 아니면 마지막 변경을 되돌린다(<c>IRecordUpdates</c>).</summary>
    procedure UndoChange;
    /// <summary>현재 레코드 하나만 편집 전 값으로 되돌립니다.</summary>
    procedure RevertCurrentRecord;
    /// <summary>현재 행을 원래대로 — 델파이의 이름. RevertCurrentRecord 와 같다.</summary>
    procedure RevertRecord;
    /// <summary>
    ///   지금 상태를 <b>새 기준선</b>으로 삼습니다 — 변경 이력이 비워지고
    ///   <see cref="ChangeCount"/> 가 0 이 됩니다.
    /// </summary>
    /// <remarks>주의: 서버 반영이 <b>성공한 뒤에</b> 부르십시오. 먼저 부르면 되돌릴 방법이 없습니다.</remarks>
    procedure MergeChangeLog;
    /// <summary>
    ///   이 행들만 저장된 것으로 합친다. 다른 행의 변경은 그대로 남는다 — 델타의 일부만 저장됐을 때 쓴다.
    /// </summary>
    /// <param name="ARawRows">합칠 행 — <see cref="BuildDelta"/> 가 준 <c>RawRowIdx</c>.</param>
    /// <remarks>
    ///   주의: 지워진 행을 없애므로 그 뒤에는 행 번호가 달라진다. 되돌리기 이력은 비워지고, 그 전에 받은
    ///   <see cref="SavePoint"/> 는 쓸 수 없다.
    /// </remarks>
    procedure MergeRows(const ARawRows: TArray<Integer>);
    /// <summary>행 하나를 편집 전 값으로 되돌린다. 화면에 보이지 않는 행(지운 행)도 된다.</summary>
    /// <param name="ARawRowIdx">되돌릴 행 — <see cref="BuildDelta"/> 가 준 <c>RawRowIdx</c>.</param>
    procedure RevertRow(ARawRowIdx: Integer);
    /// <summary>
    ///   ASource 의 바뀐 행을 이 데이터셋에 적용한다. 행은 기본 키(<c>ixPrimary</c>, 없으면 <c>ixUnique</c> 인덱스)로
    ///   찾고 필드는 이름으로 맞춘다. <c>TQuery</c> 와 <c>TTable</c> 은 데이터베이스의 테이블에 저장한다.
    /// </summary>
    /// <remarks>
    ///   적용한 것은 여기서도 변경으로 남아 이어서 데이터베이스에 저장할 수 있고, ASource 의 변경 기록에서는 빠진다. 여기 값이
    ///   ASource 가 읽은 값과 다르거나(ASource 의 <see cref="UpdateMode"/> 대로) 행이 없거나 새 행의 키가 이미 있으면
    ///   그 행은 오류다. 델타를 받은 데이터셋이면 <c>Received.Data := Sender.Delta</c> 뒤에 부른다.
    /// </remarks>
    /// <param name="AMaxErrors">허용할 오류 수. -1 이면 첫 오류에서 멈추고 예외를 낸다.</param>
    /// <returns>저장하지 못한 행의 수.</returns>
    function ApplyDelta(ASource: TCustomMemoryDataSet; AMaxErrors: Integer = -1): Integer; virtual;
    /// <summary><c>ApplyUpdates</c> 가 바뀐 행을 저장할 곳 — <c>TableName</c> 과 <c>KeyFields</c> 를 정한 TQuery 나 TTable. 열지 않아도 된다.</summary>
    property UpdateDataSet: TCustomMemoryDataSet read FUpdateDataSet write SetUpdateDataSet;
    /// <summary>
    ///   저장할 때 다른 사람이 먼저 고친 행을 어떻게 알아채는가. <c>upWhereChanged</c>(TMemTable 의 기본)는 고친 필드가
    ///   읽을 때와 같은지 본다. <c>upWhereAll</c> 은 BLOB 이 아닌 모든 필드를, 지운 행까지 본다.
    ///   <c>upWhereKeyOnly</c>(TQuery 의 기본)는 값을 보지 않아 나중에 저장한 값이 남는다.
    /// </summary>
    /// <remarks>어느 것이든 저장할 행이 이미 없으면 오류다. 값을 보는 두 방식은 행마다 한 번 더 조회한다.</remarks>
    property UpdateMode: TUpdateMode read FUpdateMode write FUpdateMode;
    /// <summary>
    ///   미적용 변경을 <b>이전 값과 지금 값이 함께 담긴</b> 델타 배열로 뽑습니다.
    /// </summary>
    /// <returns>변경이 없으면 빈 배열.</returns>
    /// <remarks>서버로 보낼 <c>UPDATE</c> 문의 <c>WHERE</c> 절에 원본 값을 써서 낙관적 잠금을 겁니다.</remarks>
    function BuildDelta: TDeltaRecords;

    /// <summary>
    ///   변경 저널(<c>FJournal</c>)의 가장 최근 엔트리 1건을 역순으로 되돌린다 — 마지막으로
    ///   Post/Delete 된 편집 하나를 취소하는 것과 같다. 엔트리 종류별 복원 동작: 수정
    ///   (<c>ckModify</c>)이면 값·상태를 직전으로 되돌리고, 삽입(<c>ckInsert</c>)이면 방금 추가한
    ///   행을 제거하며, 삭제(<c>ckDelete</c>)면 행을 부활시킨다. 저널이 비어 있으면(되돌릴 변경이
    ///   없으면) 아무 동작도 하지 않는다 — 예외를 던지지 않는다. 활성 상태에서 dsEdit/dsInsert 중
    ///   이면 먼저 Cancel 한 뒤 되돌린다.
    /// </summary>
    /// <param name="AFollowChange">
    ///   True(기본값)면 되돌린 행이 여전히 표시 목록(FVisible)에 남아 있을 때 그 행으로 커서를
    ///   이동하고, 없으면(필터로 가려졌거나 물리 제거됐으면) First 로 이동한다. False 면 항상
    ///   First 로 이동한다.
    /// </param>
    function UndoLastChange(AFollowChange: Boolean = True): Boolean;

    /// <summary>
    ///   미적용 변경(추가/수정/삭제)이 하나라도 있는지 여부 — <c>ChangeCount &gt; 0</c> 의 단축
    ///   표현(UniDAC <c>TCustomDADataSet.UpdatesPending</c> 과 동명). Close/재조회 전에 미적용
    ///   델타를 보호해야 하는지 판단하는 용도로 쓴다. 쓰는 예는 <c>TQuery.CachedUpdates</c> 에 있다.
    /// </summary>
    /// <returns>변경 건수가 1건 이상이면 True.</returns>
    function UpdatesPending: Boolean;

    /// <summary>
    ///   UniDAC 식 다중 컬럼 정렬 지정. 문법: `'필드1 [ASC|DESC] [CS|CIS]; 필드2 ...'`
    ///   (구분자는 `;` 또는 `,`). CIS 는 대소문자 무시 비교(문자열 필드), CS 는 구분(기본값).
    ///   존재하지 않는 필드명이 포함되면 EDatabaseError 발생.
    /// </summary>
    property IndexFieldNames: string read FIndexFieldNames write SetIndexFieldNames;
    /// <summary>현재 정렬 기준 필드명. 정렬하지 않았으면 빈 문자열.</summary>
    property SortField: string read GetSortField;
    /// <summary>현재 정렬이 오름차순인지.</summary>
    property SortAscending: Boolean read GetSortAscending;

    /// <summary>
    ///   <see cref="AddIndex"/> 로 등록한 명명 인덱스 정의 컬렉션(표준 <c>TIndexDefs</c>, TClientDataSet
    ///   상당). 이 컬렉션 자체는 뷰(커서) 소유 — <see cref="CloneCursor"/> 로 만든 클론은 원본과
    ///   독립된 빈 컬렉션으로 시작한다(정의는 데이터가 아니라 뷰의 부속물).
    /// </summary>
    /// <remarks>
    ///   <c>ixUnique</c>·<c>ixPrimary</c> 인덱스는 값이 겹치는 행을 받지 않는다(<see cref="EDuplicateKey"/>).
    ///   <c>Post</c> 가 막히면 편집 상태로 남아 고칠 수 있고, <c>AppendRow</c> 와 불러오기도 막는다. 새로 불러오다
    ///   겹치면 행이 하나도 남지 않고, 덧붙이다 겹치면 덧붙인 행만 거둔다. 이미 행이 있으면 열 때 살핀다.
    ///   키 필드 가운데 NULL 이 있는 행은 서로 겹치지 않은 것으로 본다(SQL 과 같다). 보이지 않는 행은 견주고, 지운
    ///   행은 견주지 않는다. 막는 것은 데이터를 가진 원본의 인덱스이고, 클론에 넣은 유일 인덱스는 정렬에만 쓰인다.
    ///   서버에서 다시 읽은 값으로 고치는 것(<c>SetRowValues</c>)은 살피지 않는다.
    /// </remarks>
    property IndexDefs: TIndexDefs read FIndexDefs write SetIndexDefs stored IsIndexDefsStored;

    /// <summary>
    ///   현재 활성 명명 인덱스 이름 — <see cref="IndexDefs"/> 에 등록된 이름을 대입하면 그 정의로
    ///   즉시 정렬을 전환한다(<see cref="IndexFieldNames"/> 와 상호 배타 — 서로 대입하면 반대편이
    ///   <c>''</c> 로 리셋된다). <c>''</c> 대입은 정렬 해제(전체 행, 순서 없음)를 뜻한다.
    /// </summary>
    /// <exception cref="EDatabaseError"><c>IndexDefs</c> 에 등록되지 않은 이름이면 발생.</exception>
    property IndexName: string read FIndexName write SetIndexName;

    /// <summary>
    ///   마스터-디테일 연결의 마스터측 데이터셋을 제공하는 <c>TDataSource</c>(표준 VCL 관례).
    ///   <c>nil</c>(기본값)이면 마스터-디테일이 비활성 — 전체 행이 표시된다.
    /// </summary>
    property MasterSource: TDataSource read GetMasterSource write SetMasterSource;

    /// <summary>
    ///   마스터-디테일 연결 필드 이름(세미콜론 구분, 예: <c>'DeptId'</c> 또는
    ///   <c>'DeptId;RegionId'</c>). 각 이름은 <c>MasterSource</c> 가 가리키는 마스터 데이터셋과
    ///   이 디테일 데이터셋 양쪽 스키마에 <b>동일한 이름</b>으로 존재해야 한다(간이 관례 —
    ///   표준 <c>IndexFieldNames</c> 매핑 대신 이름 일치로 디테일측 연결 필드를 결정). 마스터가
    ///   이동하거나 값이 바뀌면 이 필드들의 마스터 현재 값과 일치하는 디테일 행만 표시된다
    ///   (기존 <c>Filtered</c>/<c>IndexFieldNames</c>/<c>Range</c> 와 AND 로 결합).
    /// </summary>
    /// <exception cref="EDatabaseError">
    ///   이름이 디테일 스키마에 없거나(즉시 검증) 마스터 데이터셋 스키마에 없으면(마스터 활성화
    ///   시점에 <c>TMasterDataLink</c> 가 검증) 발생.
    /// </exception>
    property MasterFields: string read GetMasterFields write SetMasterFields;
    /// <summary>
    ///   <see cref="MasterFields"/> 와 짝이 되는 이 데이터셋의 필드(세미콜론 구분, 같은 순서). 비우면 같은 이름의
    ///   필드로 잇는다. 이름이 다르면(마스터의 <c>Id</c>, 디테일의 <c>CustomerId</c>) 여기에 적는다.
    /// </summary>
    /// <remarks>주의: 델파이의 <c>TClientDataSet</c> 은 IndexFieldNames 의 필드를 순서대로 짝짓는다. 여기서
    ///   IndexFieldNames 는 정렬만 정한다.</remarks>
    property DetailFields: string read FDetailFields write SetDetailFields;

    /// <summary>
    ///   True(기본값)면 행 상태(FRowStatus)·원본 스냅샷(FOriginal)·변경 저널(FJournal)을 추적하여
    ///   ChangeCount/CancelUpdates/UndoLastChange/SavePoint/BuildDelta 등 델타 API 를 사용할 수
    ///   있다. False 로 두면 추적을 완전히 중단(스냅샷·저널 메모리 소비 0)한다 — 대량 적재·조회
    ///   전용 그리드처럼 델타가 필요 없는 시나리오용. False 상태에서는 Edit 이 행 상태를 바꾸지
    ///   않고, Delete 는 즉시 물리적으로 행을 제거한다(추적할 것이 없으므로).
    ///   True → False 전환은 현재 상태를 새 기준점으로 커밋(MergeChangeLog 와 동일 — 삭제 표시된
    ///   행의 물리 정리 포함)한 뒤 추적을 중단한다. False → True 전환은 그 시점 이후의 변경부터
    ///   다시 추적한다(꺼져 있던 동안의 변경은 이미 추적 대상이 아니었으므로 델타에 잡히지 않는다).
    /// </summary>
    property LogChanges: Boolean read FLogChanges write SetLogChanges default True;

    /// <summary>
    ///   문자열류 필드(ftString/ftWideString/ftFixedChar/ftFixedWideChar/ftGuid/ftMemo/ftWideMemo/
    ///   ftFmtBcd)의 물리 저장 방식(기본 <see cref="TStringStorage.ssUnicode"/> — 완전 무회귀).
    ///   <see cref="TStringStorage.ssUtf8"/>로 바꾸면 UTF8String(가변 1~4바이트/문자)로 보관한다 —
    ///   논리 페이로드는 ASCII 위주 데이터에서 절반 수준이지만, 실측 힙 절감폭은 메모리 관리자의
    ///   소블록 버킷 반올림 특성상 문자열 길이에 크게 좌우된다(10자 안팎의 짧은 코드성 필드는
    ///   절감이 미미할 수 있고, 설명/메모류처럼 긴 문자열일수록 절감이 뚜렷해진다 — 실측 수치는
    ///   <c>db/bench/MemBench.dpr</c> 트레이드오프 표 참조). 대신 셀 읽기/쓰기 경계마다 UTF8↔UTF16
    ///   변환이 발생해 Sort/Filter/Locate 등 문자열 비교가 잦은 경로가 느려진다. 값 시맨틱은
    ///   완전히 동일하다(UTF-8 은 무손실 인코딩 — 서로게이트 페어를 포함한 모든 문자가 무손실
    ///   왕복한다).
    /// </summary>
    /// <exception cref="EDatabaseError">
    ///   행이 1개 이상 있는 상태에서 대입하면 발생한다(재인코딩 마이그레이션 미지원 — <c>Clear</c>
    ///   후 변경하거나, <c>Open</c>/<c>SetSchema</c> 이전에 설정한다).
    /// </exception>
    property StringStorage: TStringStorage read GetStringStorage write SetStringStorage;

    /// <summary>
    ///   True 면 데이터 조작 API(<c>AppendRow</c>/<c>Post</c>/<c>Delete</c>/<c>Clear</c>/<c>SetSchema</c>/
    ///   <c>AddField</c>/<c>DeleteField</c>/Save*/Load* 4형식/<c>CancelUpdates</c>/<c>MergeChangeLog</c>/
    ///   <c>UndoLastChange</c>/<c>SavePoint</c> 대입 등)를 데이터 코어 단일 락(<c>TCriticalSection</c>)으로
    ///   직렬화한다(기본값 <b>False</b> — 무회귀·오버헤드 0). 원본과 <see cref="CloneCursor"/> 로 만든
    ///   모든 클론은 같은 락을 공유한다(데이터 코어 속성). <b>UI 바인딩(TDataSource/컨트롤)은 항상
    ///   메인 스레드 전용</b>이다 — ThreadSafe 는 여러 워커 스레드가 데이터 코어를 동시에 편집해도
    ///   메모리 손상 없이 직렬화됨을 보장할 뿐, TDataSet/VCL 컨트롤을 워커 스레드에서 다루는 것을
    ///   허용하지 않는다(그 경우 갱신은 여전히 <c>TThread.Queue</c>/<c>Synchronize</c> 로 메인
    ///   스레드에 위임해야 한다). 클론에서 이 프로퍼티를 대입하면 원본(<see cref="CloneCursor"/> 의
    ///   원본)에 위임된다 — 락은 데이터 코어 전체가 공유하는 단일 자원이므로 원본만이 실제 소유자다.
    /// </summary>
    /// <remarks>
    ///   <b>보장 범위:</b> <b>쓰기-쓰기 직렬화만 보장</b>한다. 데이터 조작 API
    ///   (<see cref="Insert"/>, <see cref="Edit"/>, <see cref="Delete"/>, <see cref="Post"/>,
    ///   <see cref="Cancel"/>, <see cref="UndoLastChange"/>, <see cref="SavePoint"/> 등) 간의 경합을
    ///   방지하여 메모리 손상을 막는다. 그러나 <b>읽기 경로(GetRecord/Locate/Lookup/필드 읽기)는
    ///   보호되지 않으므로</b>, 워커 스레드가 편집 중일 때 메인 스레드의 네비게이션/읽기도 정지시켜야 한다.
    ///   <b>클론 생성/소멸·데이터셋 소멸은 모든 워커를 정지시킨 후에만 안전</b>하다(원본 데이터 코어는
    ///   클론들 간에 공유되는 자원이므로).
    ///   <br/><br/>
    ///   <b>설정 제약:</b> ThreadSafe 는 <b>워커 시작 전에 1회만 설정</b>하고, 동작 중(워커 활성화 후)에
    ///   토글하면 미정의 동작(race condition)이 발생할 수 있으므로 금지한다.
    /// </remarks>
    property ThreadSafe: Boolean read GetThreadSafe write SetThreadSafe;

    /// <summary>
    ///   변경 저널의 "현재 지점" 좌표(저널 마지막 엔트리의 <c>Seq</c>) — 되돌리기용 북마크.
    ///   읽으면 지금 시점의 좌표(저널이 비어 있으면 0 = "모든 변경 이전")를 얻는다. 이 값을
    ///   먼저 읽어 보관해 두고, 이후 여러 건의 Edit/Insert/Delete 를 수행한 뒤 보관해 둔 값을
    ///   다시 쓰면, 그 사이 저널에 기록된 엔트리를 최신 것부터 역순으로 모두 롤백하여(개별 엔트리
    ///   복원 규칙은 <see cref="UndoLastChange"/> 와 동일) 읽었던 시점의 상태로 정확히 되돌린다.
    ///   활성 상태에서 dsEdit/dsInsert 중이면 먼저 Cancel 한 뒤 롤백한다.
    /// </summary>
    /// <exception cref="EDatabaseError">
    ///   쓰려는 값이 현재 저널 상단(<c>GetSavePoint</c>)보다 미래이거나, 그 사이
    ///   MergeChangeLog/CancelUpdates/LogChanges 해제 등으로 저널이 이미 정리되어 더 이상
    ///   유효하지 않은(무효화된) 과거 지점이면 발생.
    /// </exception>
    property SavePoint: Int64 read GetSavePoint write SetSavePoint;

    /// <summary>
    ///   표시할 행 상태 집합 — TClientDataSet <c>StatusFilter</c> 상당(§5.2). 기본값 <c>[]</c>은
    ///   "일반 뷰"를 뜻하며 <c>susDeleted</c> 행을 제외한 모든 행을 보여준다(빈 집합을 "상태 없음"
    ///   이 아니라 기본 뷰의 별칭으로 취급). <c>[susDeleted]</c>처럼 특정 상태를 지정하면 그 집합에
    ///   속한 행만 표시한다 — 예를 들어 삭제 표시된 행을 열람할 때 쓴다. 그 외 값(예:
    ///   <c>[susModified, susInserted]</c>)도 동일한 규칙으로 필터링된다. 값을 바꾸면 표시 매핑을
    ///   즉시 재구성(<see cref="RebuildView"/>)하고, dsEdit/dsInsert 중이면 먼저 Cancel 한다.
    ///   <c>susDeleted</c> 를 포함한 필터로 삭제행을 표시 중일 때는 그 행의 Edit/Delete 가
    ///   금지된다(열람 전용) — 시도하면 <see cref="EDatabaseError"/> 발생.
    /// </summary>
    property StatusFilter: TRowUpdateStatusSet read FStatusFilter write SetStatusFilter;

    /// <summary>
    ///   ftAutoInc 채번 시작값(기본 1). Insert Post/AppendRow 로 추가되는 행 중 ftAutoInc 셀이
    ///   Null(명시값 미지정)인 경우에만 이 값부터 순차 채번한다.
    /// </summary>
    property AutoIncStart: Int64 read FAutoIncStart write FAutoIncStart default 1;

    /// <summary>
    ///   ftAutoInc 채번 증분(기본 1). 다음 채번값 = 이전 채번값 + AutoIncStep.
    /// </summary>
    property AutoIncStep: Int64 read FAutoIncStep write FAutoIncStep default 1;

    /// <summary>
    ///   공유 데이터 코어 + 독립 뷰 방식의 커서 복제(TClientDataSet <c>CloneCursor</c> 상당). 반환된
    ///   인스턴스는 이 데이터셋(원본)과 데이터 코어(<c>FSchema</c>/행/행상태/원본스냅샷/변경저널/채번
    ///   카운터)를 참조로 공유하지만, 정렬(<c>IndexFieldNames</c>)·필터(<c>Filtered</c>/<c>Filter</c>)
    ///   ·Range·현재 커서 위치는 완전히 독립이다 — 즉 같은 행 집합을 서로 다른 순서·부분집합으로
    ///   동시에 열람할 수 있다. 한쪽(원본이든 클론이든)에서 <c>AppendRow</c>/Insert-Post/Edit-Post/
    ///   Delete 로 데이터를 변형하면 원본과 살아있는 모든 클론의 뷰가 즉시 재구성되어 반영된다
    ///   (편집 전파). 반환값은 즉시 <c>Open</c> 상태로 반환된다. 클론을 더 이상 복제할 수는 없다
    ///   (클론의 클론은 지원하지 않음 — <see cref="EDatabaseError"/>).
    ///
    ///   <b>주의</b>: 변경 저널의 Seq 발급 카운터(<c>FNextSeq</c>)와 ftAutoInc 채번 카운터는
    ///   인스턴스별(per-instance) 필드로 공유 데이터 코어에 복제 시점 값만 대입되고 이후에는 서로
    ///   맞물려 갱신되지 않는다 — 원본과 클론이 <b>동시에 편집</b>하면 두 카운터가 발산할 수 있다.
    ///   델타(SavePoint/Undo)·autoinc 채번 정합이 필요한 시나리오는 항상 <b>단일 커서로만
    ///   편집</b>하라(실제 카운터 공유 라우팅은 별도 백로그).
    /// </summary>
    /// <param name="AReset">
    ///   True(기본값)면 클론은 정렬·필터·Range 가 모두 초기화된 전체 행 뷰로 시작한다. False 면
    ///   호출 시점 원본의 <c>IndexFieldNames</c>/<c>Filtered</c>/<c>Filter</c>/<c>FilterOptions</c>/
    ///   Range 경계를 값으로 복사해 동일한 뷰로 시작한다(이후에는 서로 독립적으로 바뀔 수 있다).
    /// </param>
    /// <returns>데이터 코어를 공유하는 새 커서(Open 상태). 사용이 끝나면 호출측이 <c>Free</c> 한다.</returns>
    /// <exception cref="EDatabaseError">Self 가 이미 클론(원본이 아님)이면 발생.</exception>
    function CloneCursor(AReset: Boolean = True): TCustomMemoryDataSet; overload;
    /// <summary>
    ///   이 데이터셋을 ASource 의 데이터를 함께 보는 커서로 만든다(델파이의 CloneCursor). 갖고 있던 데이터는 버린다.
    /// </summary>
    /// <param name="AReset">True 면 인덱스·필터·범위·마스터 연결을 비운다.</param>
    /// <param name="AKeepSettings">True 면 이 데이터셋의 설정을 그대로 둔다. 둘 다 False 면 ASource 의 설정을 따른다.</param>
    /// <remarks>
    ///   한쪽에서 고치면 다른 쪽에도 보인다. 데이터는 처음의 원본(<see cref="CloneSource"/>)이 갖는다: 원본을 해제하면
    ///   커서는 닫히고 비므로, 원본을 더 오래 두거나 <see cref="Data"/> 로 복사한다.
    /// </remarks>
    procedure CloneCursor(ASource: TCustomMemoryDataSet; AReset: Boolean; AKeepSettings: Boolean = False); overload;
    /// <summary>함께 보는 데이터의 원본. 제 데이터를 가졌으면 nil.</summary>
    property CloneSource: TCustomMemoryDataSet read FMaster;
    /// <summary>같은 데이터를 보는 ADataSet 의 현재 행으로 간다. 여기서 보이지 않는 행이면 예외.</summary>
    procedure GotoCurrent(ADataSet: TCustomMemoryDataSet);
    /// <summary>
    ///   데이터 전부 — 필드 구성과 행, 변경 기록까지. 다른 데이터셋의 Data 에 넣으면 복사본이 된다. 넣으면 갖고 있던
    ///   행을 버리고 열린다. Null 을 넣으면 닫고 비운다. 이 데이터셋의 인덱스는 필드가 있으면 그대로다.
    /// </summary>
    property Data: OleVariant read GetData write SetData;
    /// <summary>
    ///   바뀐 행만. 없으면 Null. 다른 데이터셋의 Data 에 넣으면 UpdateStatus 로 무엇이 바뀌었는지, OldValue 로 원래 값을
    ///   볼 수 있다 — 고친 행은 원래 행(usUnmodified)과 고친 행(usModified) 두 줄이고, 지운 행도 보인다.
    /// </summary>
    property Delta: OleVariant read GetDelta;
    /// <summary>바뀐 행만 JSON 으로. 바뀐 것이 없으면 <c>changes</c> 가 빈 배열이다.</summary>
    /// <remarks>
    ///   <c>{"schema":[…],"changes":[{"status":"modified","before":{…},"row":{…}}]}</c>. status 는 <c>inserted</c>(row 만),
    ///   <c>modified</c>, <c>deleted</c>(before 만). <see cref="LoadFromJSONText"/> 와 LoadFromJSON 계열이 읽는다.
    /// </remarks>
    function DeltaToJSON: string;
    /// <summary>바뀐 행만 JSON 파일로 저장한다. <see cref="LoadFromJSON"/> 이 읽는다.</summary>
    procedure SaveDeltaToJSON(const AFileName: string);
    /// <summary>바뀐 행만 이진 파일로 저장한다. <c>LoadFromFile</c> 이 읽는다.</summary>
    procedure SaveDeltaToFile(const AFileName: string);
    /// <summary>JSON 글을 읽는다 — SaveToJSONStream 이나 <see cref="DeltaToJSON"/> 이 만든 것. 열지는 않는다.</summary>
    procedure LoadFromJSONText(const AText: string);
    /// <summary>다른 데이터셋의 Data 를 지금 행 뒤에 붙인다. 필드는 이름으로 맞춘다. 변경으로 기록하지 않는다.</summary>
    /// <param name="AHitEOF">받기만 한다 — 나누어 받는 데이터가 끝났는지를 델파이가 적던 것.</param>
    procedure AppendData(const AData: OleVariant; AHitEOF: Boolean = True);

    /// <summary>
    ///   현재 표시 행(<c>FVisible</c> 기준 — 필터/정렬/Range 반영, XML/JSON 스냅샷과 동일 계약) 개수.
    ///   <c>Active</c> 여부와 무관하게 항상 안전하게 호출할 수 있다(<see cref="TSCVirtualQuery"/> 등
    ///   vtab 브리지가 소스 데이터셋의 행 수를 조회하는 저수준 접근자).
    /// </summary>
    /// <returns>표시 행 개수.</returns>
    function VisibleRowCount: Integer;

    /// <summary>
    ///   표시 행 인덱스(<paramref name="AVisibleIndex"/>, 0-based — <see cref="VisibleRowCount"/>
    ///   기준, 필터/정렬/Range 반영)와 스키마 필드 인덱스(<paramref name="AFieldIndex"/>, 0-based —
    ///   <see cref="SchemaDefs"/> 기준)로 원시 셀 값을 직접 조회한다. XML/JSON 스냅샷과 동일하게
    ///   "표시 행 기준" 계약이며, <c>Active</c>/현재 커서 위치와 무관하다(<see cref="TSCVirtualQuery"/>
    ///   등 vtab 브리지가 소스 데이터셋의 셀을 타입 있는 값으로 공급할 때 쓰는 저수준 접근자다).
    /// </summary>
    /// <param name="AVisibleIndex">표시 행 인덱스(0-based).</param>
    /// <param name="AFieldIndex">스키마 필드 인덱스(0-based).</param>
    /// <returns>셀 값(Null 가능).</returns>
    /// <exception cref="EDatabaseError">인덱스가 범위를 벗어나면 발생.</exception>
    function VisibleCellValue(AVisibleIndex, AFieldIndex: Integer): Variant;
  end;

  /// <summary>
  ///   <see cref="TCustomMemoryDataSet.CloneCursor"/> 가 <c>Self.ClassType</c> 기반으로 클론 인스턴스를
  ///   다형적으로 생성하기 위한 클래스 참조 타입.
  /// </summary>
  TCustomDataSetClass = class of TCustomMemoryDataSet;

  /// <summary>
  ///   <see cref="TMemoryDataSet.Schema"/> 컬렉션의 항목 1개 — 디자인타임(.dfm) 필드 정의 1건(kbmMemTable
  ///   FieldDefs 관례). <c>Name</c> 이 아니라 <c>FieldName</c> 으로 명명한 이유는 <c>TCollectionItem</c>
  ///   과의 혼동을 피하기 위함이며, Object Inspector 표시는 <see cref="GetDisplayName"/> 오버라이드가
  ///   대신한다. 이 항목 자체는 값을 들고 있을 뿐 즉시 실체화하지 않는다 — 실체화는 오직
  ///   <see cref="TMemoryDataSet.CreateTable"/>(런타임)/<see cref="TMemoryDataSet.Loaded"/>(스트리밍 후 자동)
  ///   경로에서만 <see cref="TCustomMemoryDataSet.SetSchema"/> 를 통해 일어난다.
  /// </summary>
  TSchemaItem = class(TCollectionItem)
  strict private
    FDataType: TFieldType;
    FDescription: string;
    FFieldName: string;
    FSize: Integer;
    FKey: Boolean;
  protected
    function GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>필드 이름. <c>TCollectionItem.DisplayName</c> 과의 충돌을 피해 <c>FieldName</c> 으로 명명한다.</summary>
    property FieldName: string read FFieldName write FFieldName;
    /// <summary>필드 데이터 타입(기본 <c>ftWideString</c>).</summary>
    property DataType: TFieldType read FDataType write FDataType default ftWideString;
    /// <summary>필드가 무엇인지에 대한 설명 — <c>FieldDefs</c> 의 <c>Description</c> 으로 간다.</summary>
    property Description: string read FDescription write FDescription;
    /// <summary>문자열류 필드의 길이(기본 0 — 타입에 따라 무시될 수 있음).</summary>
    property Size: Integer read FSize write FSize default 0;
    /// <summary>키 필드 — 「영속 필드 만들기」가 ProviderFlags 에 pfInKey 를 켠다(저장 때 행을 가리킨다).</summary>
    property Key: Boolean read FKey write FKey default False;
  end;

  /// <summary>
  ///   <see cref="TSchemaItem"/> 컬렉션 — <see cref="TMemoryDataSet.Schema"/> 프로퍼티 타입(.dfm 영속).
  /// </summary>
  TSchemaCollection = class(TOwnedCollection)
  strict private
    function  GetItem(AIndex: Integer): TSchemaItem;
    procedure SetItem(AIndex: Integer; AValue: TSchemaItem);
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>빈 필드 정의를 추가합니다.</summary>
    /// <returns>추가된 항목.</returns>
    function Add: TSchemaItem;
    /// <summary>필드 1개를 추가하는 편의 메서드(<see cref="Add"/> + 3개 프로퍼티 설정 단축).</summary>
    function AddDef(const AName: string; ADataType: TFieldType; ASize: Integer = 0): TSchemaItem;

    /// <summary>인덱스로 필드 정의에 접근합니다.</summary>
    property Items[AIndex: Integer]: TSchemaItem read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   메모리 기반 DataSet — TCustomMemoryDataSet 그대로 (팔레트 노출용 이름).
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TMemoryDataSet = class(TCustomMemoryDataSet)
  strict private
    FSchemaCollection: TSchemaCollection;
    /// <summary>
    ///   디자인타임에 넣은 데이터 — 첫 줄은 필드 이름(JSON 배열), 그 뒤 한 행이 한 줄(값 JSON 배열). 비면 없음.
    ///   주의: 글 그대로 DFM 에 — git diff 가 행 단위로 보이게(압축·이진 금지).
    /// </summary>
    FDesignRows: TStringList;
    // TWriter/TReader 는 프로퍼티에 Setter(SetProc)가 있어야 tkClass 프로퍼티를 .dfm 에 기록한다
    // (읽기 전용 프로퍼티는 통째로 스킵 — System.Classes.TWriter.WriteProperty 의 GetProc/SetProc
    //   게이트 참조). Assign 은 TCollection.Assign(클리어 후 항목별 재생성)에 위임한다.
    procedure SetSchemaCollection(const AValue: TSchemaCollection);
    function  SchemaOfDefs: TArray<TMemoryFieldDef>;
  protected
    // .dfm 스트리밍 완료 직후(TComponent 표준 훅) — Active 를 실제로 여는 inherited(TDataSet.Loaded)
    //   보다 반드시 먼저 실행되어야 한다(Active=True 가 저장돼 있으면 TDataSet.Loaded 내부에서
    //   FStreamedActive 로 지연해 둔 Open 을 이 시점 직후에 수행하므로, 그 전에 스키마가 실체화돼
    //   있어야 InternalOpen 이 빈 스키마로 여는 사고를 막는다). 디자인타임(csDesigning)에는 자동
    //   실체화하지 않는다(Object Inspector 에서 Schema 편집만 가능, 프리뷰 없음).
    procedure Loaded; override;
    /// <summary>
    ///   주의: DFM 간결 저장 — Schema 는 「SchemaJson」(필드 하나가 한 줄), 디자인타임 데이터는 「DesignRows」(한 행이 한 줄).
    ///   컬렉션 블록을 그대로 쓰면 DFM 이 커지고, 압축하면 git diff 가 안 된다(System.CompactStore 참고).
    ///   Schema 컬렉션 블록으로 저장된 DFM 도 그대로 읽힌다(published).
    /// </summary>
    procedure DefineProperties(Filer: TFiler); override;
    /// <summary>
    ///   테이블이 아직 없으면(디자인타임 — Schema 를 실체화하지 않는다) Schema 컬렉션으로 FieldDefs 를 만든다.
    ///   주의: 그래야 IDE Fields Editor 의 「Add all fields」, 필드 고르기, 「필드에서 열 만들기」가 디자인타임에 동작한다.
    ///   데이터는 펼치지 않는다(정의만).
    /// </summary>
    procedure InternalInitFieldDefs; override;
    procedure InternalOpen; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   열려 있는 ASource 의 모든 행을 디자인타임 데이터로 담는다(DFM 「DesignRows」 — 한 행이 한 줄). 실행할 때
    ///   Loaded 에서 채워진다. 주의: 디자인타임에는 펼치지 않는다(프리뷰 없음).
    ///   값: null·숫자·true/false·글자 그대로, 날짜·시각은 ISO 8601, 이진은 base64, 통화·BCD 는 글자(정밀도).
    /// </summary>
    procedure CaptureDesignData(ASource: TDataSet);
    /// <summary>담아 둔 행을 ATarget(열려 있는 데이터셋)에 덧붙인다 — 필드는 이름으로 맞춘다. 없는 필드는 건너뛴다.</summary>
    procedure FillFromDesignData(ATarget: TDataSet);
    /// <summary>디자인타임 데이터를 지운다.</summary>
    procedure ClearDesignData;
    /// <summary>디자인타임 데이터가 있는가.</summary>
    function  HasDesignData: Boolean;
    /// <summary>디자인타임 데이터 줄(첫 줄은 필드 이름). 읽기만 — published 가 아니고, DFM 에는 DefineProperties 로 실린다.</summary>
    property DesignRows: TStringList read FDesignRows;

    /// <summary>
    ///   컬럼 1개를 추가한다. 기존 행에는 Null 값으로 백필된다. Active 상태에서 호출하면 내부적으로
    ///   Close 후 스키마를 변경하고 다시 Open 한다 — 행 데이터는 Close 로도 사라지지 않고 보존되지만,
    ///   커서 위치(RecNo)는 Open 이 BOF 로 초기화하므로 호출 후 첫 행부터 다시 탐색해야 한다.
    /// </summary>
    /// <param name="AName">추가할 필드 이름. 이미 존재하면 예외.</param>
    /// <param name="ADataType">필드 타입(SchemaTypeClass 가 지원하는 타입만 허용).</param>
    /// <param name="ASize">문자열류 필드의 길이(기본 0 — 타입에 따라 무시될 수 있음).</param>
    /// <exception cref="EDatabaseError">
    ///   편집 중(dsEdit/dsInsert)이거나, 미적용 변경(UpdatesPending)이 있거나, 동명 필드가 이미
    ///   있거나, 지원하지 않는 타입이면 발생.
    /// </exception>
    procedure AddField(const AName: string; ADataType: TFieldType; ASize: Integer = 0);

    /// <summary>
    ///   <see cref="Schema"/> 컬렉션(디자인타임 정의)을 <see cref="TMemoryFieldDef"/> 배열로 변환해
    ///   <see cref="TCustomMemoryDataSet.SetSchema"/> 를 호출한다 — 검증·<c>Store</c> 재구성은 <c>SetSchema</c>
    ///   가 그대로 담당하므로(단일 원천), 여기서는 컬렉션→배열 변환과 빈 컬렉션 가드만 수행한다.
    ///   런타임 코드에서 <c>SetSchema</c>/<c>AddField</c> 를 직접 호출하는 기존 경로와 완전히
    ///   양립한다(이 메서드는 <c>Schema</c> 컬렉션을 실체화하는 또 하나의 진입점일 뿐이다). 이미 스키마가
    ///   있는 상태(<c>Active</c> 여부와 무관)에서 다시 호출하면 <c>SetSchema</c> 계약대로 스키마를
    ///   교체한다(호출 시점에 <c>Active</c> 면 <c>SetSchema</c> 가 먼저 Close 한다).
    /// </summary>
    /// <exception cref="EDatabaseError"><see cref="Schema"/> 컬렉션이 비어 있으면 발생.</exception>
    procedure CreateTable;
    /// <summary>
    ///   빈 데이터셋을 만들어 연다(델파이의 이름). 필드는 FieldDefs, 없으면 폼에 둔 필드(TField), 없으면 Schema 로 정한다.
    /// </summary>
    procedure CreateDataSet;
    /// <summary>모든 행을 비운다(델파이의 이름). EmptyTable 과 같다.</summary>
    procedure EmptyDataSet;
    /// <summary>모든 행을 비운다 — 필터·범위·마스터 연결로 가려진 행도. 열린 채로 남고 필드·인덱스·정렬·필터는 그대로다.</summary>
    /// <remarks>변경 기록도 비운다: 지운 행이 변경으로 남지 않고 되돌릴 수 없다. 되돌리거나 지운 것으로 기록하려면
    ///   행마다 <c>Delete</c> 한다. 자동 증가 번호는 이어진다.</remarks>
    procedure EmptyTable;
    /// <summary>테이블을 닫고 없앤다 — 행과 필드 구성. 고치던 행은 버린다.</summary>
    /// <remarks>주의: 정의는 남는다 — <see cref="Schema"/> 와 인덱스 정의로, 다시 열거나 <see cref="CreateTable"/> 을
    ///   부르면 빈 테이블이 생긴다. 다른 필드로 만들려면 먼저 <c>Schema.Clear</c>. 자동 증가 번호는 처음부터 다시
    ///   센다.</remarks>
    procedure DeleteTable;

    /// <summary>
    ///   컬럼 1개를 삭제한다. 삭제된 컬럼을 참조하던 정렬(IndexFieldNames)은 리셋된다. Active
    ///   상태에서 호출하면 내부적으로 Close 후 스키마를 변경하고 다시 Open 한다 — 행 데이터는
    ///   보존되지만, 커서 위치(RecNo)는 Open 이 BOF 로 초기화하므로 호출 후 첫 행부터 다시
    ///   탐색해야 한다.
    /// </summary>
    /// <param name="AName">삭제할 필드 이름.</param>
    /// <exception cref="EDatabaseError">편집 중이거나, 미적용 변경이 있거나, 필드가 없으면 발생.</exception>
    procedure DeleteField(const AName: string);

    /// <summary>
    ///   바뀐 행을 <see cref="TCustomMemoryDataSet.UpdateDataSet"/> 의 테이블에 저장한다. 규칙은 <c>TMemTable.ApplyUpdates</c> 와 같다.
    /// </summary>
    function ApplyUpdates: Integer; overload;
    function ApplyUpdates(AMaxErrors: Integer): Integer; overload;

    property AutoIncStart;
    property AutoIncStep;
  published
    /// <summary>필드 표시 이름(한글) — <c>필드이름=한글 이름</c>. 열 때 DisplayLabel 로 옮긴다.</summary>
    property FieldLabels;
    /// <summary>레코드가 지켜야 할 조건. Post 할 때 본다.</summary>
    property Constraints;
    // TDataSet.Active 는 기본이 public(비published) 이라 그대로는 .dfm 에 저장되지 않는다
    //   (TQuery 가 이미 같은 이유로 재선언한 전례와 동일 — SCDb.Components.pas 참조). Schema
    //   컬렉션(.dfm 영속)과 Active=True 조합의 자동 오픈(Loaded)이 이 published 재선언에 의존한다.
    property Active default False;
    property Aggregates;
    property AggregatesActive;

    /// <summary>
    ///   디자인타임(.dfm) 스키마 정의 컬렉션(kbmMemTable <c>FieldDefs</c> 관례) — Object Inspector 의
    ///   컬렉션 에디터로 필드를 구성하면 .dfm 에 영속된다. 이 컬렉션 자체를 편집해도 이미 열려 있는
    ///   데이터셋에는 즉시 반영되지 않는다 — 실체화는 <see cref="CreateTable"/>(명시 호출) 또는
    ///   <see cref="Loaded"/>(스트리밍 직후, 비어 있는 스키마에 한해 자동)에서만 일어난다.
    /// </summary>
    property Schema: TSchemaCollection read FSchemaCollection write SetSchemaCollection stored False;
    property StringStorage default ssUnicode;
    property ThreadSafe default False;
    property UpdateDataSet;
    property UpdateMode default upWhereChanged;
  end;

/// <summary>표시 이름 목록(<c>필드이름=한글 이름</c>)을 데이터셋의 필드 DisplayLabel 로 옮긴다. 어떤 TDataSet 에도 쓸 수 있다.</summary>
/// <remarks>목록에 없는 필드·빈 값은 건드리지 않는다. 필드 이름은 대소문자를 가리지 않는다.</remarks>
/// <param name="ADataSet">대상 데이터셋.</param>
/// <param name="ALabels">표시 이름 목록.</param>
procedure ApplyFieldLabels(ADataSet: TDataSet; ALabels: TStrings);

/// <summary>새 행의 빈 필드에 <c>TField.DefaultExpression</c> 의 값을 넣는다.</summary>
/// <remarks>
///   <c>TQuery</c>·<c>TTable</c>·<c>TMemTable</c>·<c>TRestDataSet</c> 등은 새 행을 만들 때 <c>OnNewRecord</c> 앞에서 스스로 부른다.
///   <c>TDataSet</c> 을 직접 물려받은 데이터셋은 <c>DoOnNewRecord</c> 에서 부른다. 처음 값이므로 <c>OnValidate</c> 와
///   <c>OnChange</c> 는 부르지 않는다. 계산 필드와 룩업 필드는 지나간다.
///   식은 숫자, <c>'글자'</c>, <c>TRUE</c>, <c>FALSE</c>, <c>NULL</c>, <c>NOW</c>, <c>CURRENT_DATE</c>, <c>NEWGUID()</c> 와 필터의 함수와
///   사칙 계산이다. 다른 필드는 쓸 수 없다.
/// </remarks>
/// <exception cref="EDatabaseError">식이 틀렸거나 값이 필드에 맞지 않을 때. 필드 이름이 들어 있다.</exception>
procedure AssignDefaultExpressions(ADataSet: TDataSet);

/// <summary>필드의 값이 <c>CustomConstraint</c> 에 맞는지 본다. 맞지 않으면 예외. 조건이 없으면 아무 일도 하지 않는다.</summary>
/// <remarks>
///   <c>TQuery</c>·<c>TTable</c>·<c>TMemTable</c>·<c>TRestDataSet</c> 등은 편집 중인 필드에 값을 넣을 때와 <c>Post</c> 할 때 스스로 부른다.
///   식은 필터의 조건과 같다(<c>x &gt; 0 AND x &lt; 100</c>). 필드가 아닌 이름은 이 필드의 값이고, 다른 필드의 이름도 쓸 수 있다.
///   SQL 의 CHECK 처럼, 비교하는 값이 NULL 이라 알 수 없으면 맞는 것으로 본다. 비우지 못하게 하려면 <c>Required</c> 를 쓴다.
/// </remarks>
/// <exception cref="EDatabaseError">맞지 않으면 <c>ConstraintErrorMessage</c> 로, 식을 읽지 못하면 필드 이름과 식이 든 글로.</exception>
procedure CheckFieldConstraint(AField: TField);

/// <summary>모든 필드의 <c>CustomConstraint</c> 와 데이터셋의 <c>Constraints</c> 에 지금 레코드가 맞는지 본다.</summary>
/// <remarks>
///   <c>Constraints</c> 의 식에는 필드 이름만 쓸 수 있다. <c>ImportedConstraint</c> 는 서버의 SQL 이라 보지 않는다.
/// </remarks>
/// <exception cref="EDatabaseError">맞지 않거나 식을 읽지 못할 때.</exception>
procedure CheckRowConstraints(ADataSet: TDataSet);

/// <summary>AWork 가 필드에 넣는 값에 <c>OnValidate</c> 를 부르지 않고 조건(<c>CustomConstraint</c>, <c>Constraints</c>)도 보지 않는다. 사용자의 입력이 아니라 저장된 행을 불러올 때 쓴다.</summary>
procedure FillWithoutValidation(ADataSet: TDataSet; const AWork: TProc);

implementation

{$REGION 'uses'}
uses
  System.CompactStore,
  System.NetEncoding,
  System.TypInfo,
  System.Decimals,
  System.DateUtils,
  System.Threading,   // TParallel.&For/TTask — ApplySort 병렬 정렬(키 추출+청크 정렬+k-way 머지) 전용
  Data.SqlTimSt,
  System.Base64,
  System.Lang;
  // Data.FmtBcd 는 interface uses 로 이동(TSortCell/TPreparedKey 필드 시그니처에 TBcd 필요)
  // System.Json/System.Xml.Api 는 interface uses 로 이동(TJsonObject/HXmlNode 가 각각 BuildJsonDatasetBody/
  //   LoadXmlDatasetNode 시그니처에 등장 — Phase 3 T2)
{$ENDREGION}

const
  UpdateStatusAliases: array[0..3] of TEnumAlias = (
    (Name: 'susUnmodified'; Value: Ord(susUnmodified)),
    (Name: 'susModified'; Value: Ord(susModified)),
    (Name: 'susInserted'; Value: Ord(susInserted)),
    (Name: 'susDeleted'; Value: Ord(susDeleted))
  );

procedure ApplyFieldLabels(ADataSet: TDataSet; ALabels: TStrings);
begin
  if (ADataSet = nil) or (ALabels = nil) or (ALabels.Count = 0) then
  begin
    Exit;
  end;

  for var I := 0 to ADataSet.FieldCount - 1 do
  begin
    var LField := ADataSet.Fields[I];
    var LLabel := ALabels.Values[LField.FieldName];
    if LLabel <> '' then
    begin
      LField.DisplayLabel := LLabel;
    end;
  end;
end;

type
  /// <summary>
  ///   메모리 데이터셋의 BLOB 필드용 스트림. 열 때 현재 필드 바이트를 로드(bmRead/bmReadWrite),
  ///   쓰기가 있었으면 닫을 때 편집 버퍼(FEditRow)로 되쓴다. ftBlob 필드 접근 시 base TDataSet 이
  ///   nil 스트림을 돌려 AV 나던 문제를 차단한다.
  /// </summary>
  TMemoryBlobStream = class(TMemoryStream)
  strict private
    FDataSet: TCustomMemoryDataSet;
    FField: TField;
    FRefusal: TObject;            // OnValidate 의 예외 — 스트림을 다 치운 뒤에 낸다
    FFieldIdx: Integer;
    FMode: TBlobStreamMode;
    FModified: Boolean;
    FNarrow: Boolean;             // TMemoField(델파이에서 온 폼) — 저장은 넓은 글자, 스트림은 UTF-8
  public
    constructor Create(ADataSet: TCustomMemoryDataSet; AField: TField; AFieldIdx: Integer; AMode: TBlobStreamMode; ANarrow: Boolean);
    destructor Destroy; override;
    procedure FreeInstance; override;
    // 플랫폼의 TStream 은 Write 가 하나다(TNativeCount = Longint) — 델파이 Win64 의 두 슬롯 중 하나만.
    function Write(const Buffer; Count: TNativeCount): TNativeCount; override;
  end;

  /// <summary>
  ///   ftDataSet 셀 값(Variant)이 실제로 담는 참조카운트 홀더 인터페이스(Phase 3 T2). 셀은
  ///   IInterface 를 varUnknown Variant 로 보관하므로(<c>V := LHolder as IInterface;</c>), 행
  ///   복사(<see cref="TMemoryRow"/> = TArray&lt;Variant&gt; 의 element-wise 대입)가 자동으로 참조를
  ///   공유한다 — 행 인덱스 이동/정렬/스냅샷에도 자식 데이터셋이 안정적으로 유지된다. 실측(스크래치
  ///   프로그램 VarIntfTest)으로 참조카운트·Copy 공유·TList.Delete 해제를 확인했다(리포트 참조).
  /// </summary>
  INestedHolder = interface
    ['{8F5B2E1A-6C3D-4A9E-9B7F-2D4E6A8C1F3B}']
    function GetDataSet: TMemoryDataSet;
    /// <summary>홀더가 소유한 자식 데이터셋(항상 non-nil — 홀더가 존재하면 자식도 존재).</summary>
    property DataSet: TMemoryDataSet read GetDataSet;
  end;

  /// <summary>
  ///   INestedHolder 구현 — 자식 TMemoryDataSet 을 소유(Destroy 에서 Free)한다. 부모 행이 물리
  ///   삭제되면(TColumnStore.DeleteRow 가 tcDataSet 컬럼의 비워진 슬롯을 명시적으로 nil 처리)
  ///   이 홀더의 참조카운트가 0 이 되고 소멸자가 자식을 해제한다 — 별도 정리 코드가 필요 없다. 논리 삭제(델타)는 원본
  ///   스냅샷(FOriginal)이 같은 홀더 참조를 공유하므로 자연 보존된다.
  /// </summary>
  TNestedHolder = class(TInterfacedObject, INestedHolder)
  strict private
    FDataSet: TMemoryDataSet;
    function GetDataSet: TMemoryDataSet;
  public
    constructor Create(ADataSet: TMemoryDataSet);
    destructor Destroy; override;
  end;

  TFilterTokenKind = (
    ftkEnd,
    ftkLParen,
    ftkRParen,
    ftkIdent,
    ftkString,
    ftkNumber,
    ftkEq,
    ftkNe,
    ftkLt,
    ftkLe,
    ftkGt,
    ftkGe,
    ftkAnd,
    ftkOr,
    ftkNot,
    ftkLike,
    ftkIs,
    ftkNull,
    ftkTrue,
    ftkFalse,
    ftkPlus,
    ftkMinus,
    ftkStar,
    ftkSlash,
    ftkComma
  );

  TDataSetFilterNodeKind = (
    fnAnd,
    fnOr,
    fnNot,
    fnCompare,
    fnLike,
    fnIsNull,
    fnCompareValues,   // 조건 — Left 와 Right 는 값
    fnField,           // 여기부터 값
    fnLiteral,
    fnNegate,
    fnAdd,
    fnSubtract,
    fnMultiply,
    fnDivide,
    fnCall,
    fnTotal            // SUM(...) 따위 — 집계 식에만 있다
  );

  { 식을 읽을 때 정해지는 값의 갈래 — 맞지 않는 계산과 비교를 행을 읽기 전에 막는다 }
  TFilterValueClass = (vcCondition, vcNull, vcNumber, vcText, vcTime, vcBool, vcOther);

  TFilterFunction = (ffUpper, ffLower, ffTrim, ffTrimLeft, ffTrimRight, ffSubstring, ffLength,
    ffYear, ffMonth, ffDay, ffHour, ffMinute, ffSecond, ffDate, ffTime, ffGetDate,
    ffNewGuid);

  TFilterValueKind = (fvNull, fvWhole, fvExact, fvFloat, fvText, fvTime, fvBool);

  { 식의 값. 수는 정수 → 십진수(BCD) → 실수 차례로 정확한 쪽을 쓴다. 금액은 실수를 거치지 않는다. }
  TFilterValue = record
    Kind: TFilterValueKind;
    Whole: Int64;      // fvWhole, fvBool(0·1)
    Exact: TBcd;
    Float: Double;     // fvFloat, fvTime
    Text: string;
    class function Empty: TFilterValue; static;
    class function OfWhole(AValue: Int64): TFilterValue; static;
    class function OfExact(const AValue: TBcd): TFilterValue; static;
    class function OfAmount(const AValue: Currency): TFilterValue; static;
    { 금액으로 옮겨도 같은 수면 십진수로 — 0.1 + 0.2 가 0.3 이 되게 }
    class function OfFloat(const AValue: Double): TFilterValue; static;
    class function OfTime(const AValue: TDateTime): TFilterValue; static;
    class function OfText(const AValue: string): TFilterValue; static;
    class function OfBool(AValue: Boolean): TFilterValue; static;
    function ToExact: TBcd;
    function ToFloat: Double;
  end;

  TFilterCompareOp = (
    fcEq,
    fcNe,
    fcLt,
    fcLe,
    fcGt,
    fcGe
  );

  /// <summary>
  ///   필터 노드(AStore, ARowIdx) 를 받아 매치 여부를 반환하는 컴파일된 평가 클로저.
  ///   TFilterExpr.CompileEval 이 파스 완료 직후(행 순회 시작 전) 노드별로 1회 생성한다 —
  ///   비교 노드는 타입클래스·연산자·리터럴이 모두 이 시점에 확정되므로, 반환된 클로저 본문에는
  ///   타입 분기·연산자 분기(가능한 범위)·try/except 가 남지 않는다. AND/OR/NOT 은 자식 클로저를
  ///   그대로 합성한다.
  /// </summary>
  TFilterEvalFn = reference to function(AStore: TColumnStore; ARowIdx: Integer): Boolean;

  /// <summary>
  ///   필터 식 AST 노드. 수명은 TFilterExpr.FNodes(OwnsObjects) 가 일괄 소유한다
  ///   (파스 도중 예외가 나도 부분 트리가 누수되지 않음). Literal/FieldIdx/CompareOp 등은
  ///   TFilterExpr.CompileEval 이 파스 완료 후 1회 읽어 특화 클로저를 만드는 데만 쓰이고,
  ///   행 순회 중에는 이 노드를 전혀 재방문하지 않는다(구 AST 인터프리터의 EvalNode/EvalCompare
  ///   재귀 재진입 제거).
  /// </summary>
  TDataSetFilterNode = class
  public
    Kind: TDataSetFilterNodeKind;
    Left: TDataSetFilterNode;
    Right: TDataSetFilterNode;
    FieldIdx: Integer;
    FieldType: TFieldType;
    CompareOp: TFilterCompareOp;
    Literal: Variant;
    LiteralText: string;             // 수 리터럴의 글자
    Rough: Boolean;                  // Literal 에 그대로 담기지 않은 수 — Value 가 정확하다
    Negate: Boolean;
    ValueClass: TFilterValueClass;
    HasField: Boolean;
    Value: TFilterValue;             // fnLiteral
    Func: TFilterFunction;
    Args: TArray<TDataSetFilterNode>;
    Total: TAggregateKind;           // fnTotal — 셀 값은 Left(COUNT(*) 는 nil)
    TotalPlace: Integer;             // fnTotal — TFilterExpr.Totals 에서의 자리
  end;

  { 집계 식의 값이 갖는 타입 }
  TTotalType = (ttWhole, ttExact, ttFloat, ttText, ttTime, ttBool);

  /// <summary>
  ///   TDataSet.Filter 문자열 평가기 (Data.MemoryDataSet 전용).
  ///   지원 문법: 비교(= &lt;&gt; &lt; &lt;= &gt; &gt;=, 필드끼리도), [NOT] LIKE('%','_' 와일드카드), [NOT] IN (…),
  ///   [NOT] BETWEEN … AND …, IS [NOT] NULL, AND/OR/NOT, 괄호, 사칙(+ - * /), 필드명(bare 또는 [대괄호]),
  ///   리터럴 = '문자열'('' 이스케이프) / 숫자 / TRUE / FALSE / NULL.
  ///   함수: UPPER LOWER TRIM TRIMLEFT TRIMRIGHT SUBSTRING(글자, 1부터 시작, 길이) LENGTH, YEAR MONTH DAY HOUR MINUTE
  ///   SECOND DATE TIME, 지금은 GETDATE NOW CURRENT_TIMESTAMP, 오늘은 DATE CURRENT_DATE CURDATE, 지금 시각은 TIME CURRENT_TIME
  ///   CURTIME(인수와 괄호 없이도 된다 — 같은 이름의 필드가 있으면 필드다).
  ///   FilterOptions 반영: foCaseInsensitive(문자열 비교 대소문자 무시),
  ///   foNoPartialCompare('abc*' 전방일치 비활성 — 기본은 VCL 관례대로 전방일치 허용).
  ///   NULL 이 든 비교·IN·BETWEEN·LIKE 는 NOT 이 붙어도 맞지 않는다. NULL 이 든 계산과 0 으로 나눈 것은 NULL 이다.
  ///   금액과 소수는 십진수로 계산한다. 타입이 맞지 않는 식은 행을 읽기 전에 EDatabaseError.
  /// </summary>
  TFilterExpr = class
  strict private
    FText: string;
    FPos: Integer;                     // 1-based 다음 읽기 위치
    FTokKind: TFilterTokenKind;
    FTokText: string;
    FTokBracketed: Boolean;            // [이름] — 예약어나 함수가 아니라 언제나 필드
    FNow: TDateTime;                   // GETDATE — 한 번 거르는 동안 같은 값
    FTokPos: Integer;                  // 현재 토큰 시작 위치 (오류 메시지용)
    FOptions: TFilterOptions;
    FResolveField: TFunc<string, Integer>;
    FFieldTypeOf: TFunc<Integer, TFieldType>;
    FNodes: TObjectList<TDataSetFilterNode>;
    FRoot: TDataSetFilterNode;
    // 파스 완료 직후 CompileEval(FRoot) 로 1회 생성되는 컴파일된 평가 클로저 — Evaluate 는
    //   행마다 이 클로저 하나만 호출한다(AST 재귀 재진입·타입 case·행당 try/except 제거).
    FEvalFn: TFilterEvalFn;
    FTotaling: Boolean;                // 집계 식을 읽는다
    FIsDefault: Boolean;               // 새 행의 처음 값(DefaultExpression)을 읽는다
    FIsCheck: Boolean;                 // 레코드가 지켜야 할 조건(CustomConstraint)을 읽는다
    FInTotal: Boolean;                 // SUM( ... ) 안
    FTotals: TArray<TDataSetFilterNode>;
    FTotalValues: TArray<TFilterValue>;

    // ANode 이하 서브트리를 클로저로 1회 컴파일한다(파스 완료 직후 재귀 호출). AND/OR/NOT 은
    //   자식 클로저를 합성, fnCompare/fnLike/fnIsNull 은 타입클래스·연산자·리터럴이 이 시점에
    //   전부 확정되므로 특화된 클로저를 만든다 — 반환된 클로저는 이후 행마다 재사용된다.
    function  CompileEval(ANode: TDataSetFilterNode): TFilterEvalFn;
    { 부정을 비교까지 내려보낸 나무 — 알 수 없는 것(NULL)은 부정해도 맞지 않게 된다 }
    function  PushNot(ANode: TDataSetFilterNode; AIsNegated: Boolean): TDataSetFilterNode;
    procedure Fail(const AMsg: string);
    function  MatchLike(const AText, APattern: string): Boolean;
    function  NewNode(AKind: TDataSetFilterNodeKind): TDataSetFilterNode;
    procedure NextToken;
    function  ParseAnd: TDataSetFilterNode;
    function  ParseNot: TDataSetFilterNode;
    function  ParseOr: TDataSetFilterNode;
    { 비교까지 읽는다. 비교가 없으면 값 그대로 돌려준다 }
    function  ParseComparison: TDataSetFilterNode;
    function  ParseSum: TDataSetFilterNode;
    function  ParseProduct: TDataSetFilterNode;
    function  ParseUnary: TDataSetFilterNode;
    function  ParsePrimary: TDataSetFilterNode;
    function  ParseCall(const AName: string): TDataSetFilterNode;
    function  ParseTotal(AKind: TAggregateKind): TDataSetFilterNode;
    function  MakeTotal(AKind: TAggregateKind; AValue: TDataSetFilterNode): TDataSetFilterNode;
    function  MakeField(AFieldIdx: Integer): TDataSetFilterNode;
    function  TypeOfNode(ANode: TDataSetFilterNode): TTotalType;
    function  ParseInList(AValue: TDataSetFilterNode; ANegate: Boolean): TDataSetFilterNode;
    function  IsWord(const AWord: string): Boolean;
    function  NumberLiteral(const AText: string): TDataSetFilterNode;
    function  RequireCondition(ANode: TDataSetFilterNode): TDataSetFilterNode;
    function  RequireValue(ANode: TDataSetFilterNode): TDataSetFilterNode;
    { 글자 리터럴은 상대의 타입으로 읽는다. 그래도 다르면 오류 }
    procedure MatchClass(ANode: TDataSetFilterNode; AClass: TFilterValueClass);
    function  MakeArithmetic(AKind: TDataSetFilterNodeKind; ALeft, ARight: TDataSetFilterNode): TDataSetFilterNode;
    function  MakeCompare(AOp: TFilterCompareOp; ALeft, ARight: TDataSetFilterNode): TDataSetFilterNode;
    function  MakePair(AKind: TDataSetFilterNodeKind; ALeft, ARight: TDataSetFilterNode): TDataSetFilterNode;
    function  EvalValue(ANode: TDataSetFilterNode; AStore: TColumnStore; ARowIdx: Integer): TFilterValue;
    function  EvalArithmetic(AKind: TDataSetFilterNodeKind; const ALeft, ARight: TFilterValue): TFilterValue;
    function  EvalCall(ANode: TDataSetFilterNode; AStore: TColumnStore; ARowIdx: Integer): TFilterValue;
    function  CompileCompareValues(ANode: TDataSetFilterNode): TFilterEvalFn;
  public
    constructor Create(const AText: string; AOptions: TFilterOptions;
      const AResolveField: TFunc<string, Integer>;
      const AFieldTypeOf: TFunc<Integer, TFieldType>);
    { 집계 식 — SUM(Price * Quantity) - SUM(Discount) }
    constructor CreateTotal(const AText: string; const AResolveField: TFunc<string, Integer>;
      const AFieldTypeOf: TFunc<Integer, TFieldType>);
    { 필드 하나를 세는 집계 }
    constructor CreateFieldTotal(AKind: TAggregateKind; AFieldIdx: Integer; const AFieldTypeOf: TFunc<Integer, TFieldType>);
    { DefaultExpression — 필드가 들지 않는 값 하나 }
    constructor CreateDefault(const AText: string);
    { 레코드가 지켜야 할 조건. 주의: Evaluate 는 조건을 어긴 것이 분명할 때 True 다 — NULL 이라 알 수 없으면 False }
    constructor CreateCheck(const AText: string; const AResolveField: TFunc<string, Integer>;
      const AFieldTypeOf: TFunc<Integer, TFieldType>);
    destructor Destroy; override;
    { 새 행의 필드에 값을 넣는다 }
    procedure AssignTo(AField: TField);
    { 한 행에서 셀 값. 셀 것이 아니면 fvNull }
    function  TotalArgument(APlace: Integer; AStore: TColumnStore; ARowIdx: Integer): TFilterValue;
    { 행들을 다 센 값으로 식을 마저 계산한다 }
    function  EvaluateTotal(const ATotals: TArray<TFilterValue>): TFilterValue;
    function  TotalType: TTotalType;
    function  Divide(const ALeft, ARight: TFilterValue): TFilterValue;
    property  Totals: TArray<TDataSetFilterNode> read FTotals;

    // AGetValue 콜백(행당 반복 간접호출)·ExtractRow(전체 행 박싱) 대신 (Store, RawRowIdx) 로 후보
    //   행을 직접 가리켜 typed 게터로 필드값을 읽는다 — ApplyFilter 가 FStore 와 raw 인덱스를 그대로
    //   전달한다(행당 ExtractRow 박싱 완전 제거, 비교에 실제 쓰이는 1~2 컬럼만 typed 로 접근).
    function Evaluate(AStore: TColumnStore; ARawRowIdx: Integer): Boolean;
  end;

const
  // SCMD2: variant 기반 신규 포맷
  CMagic: array[0..3] of AnsiChar = ('S','C','M','2');
  // v6: 중첩 데이터셋(ftDataSet, Phase 3 T2) 지원 — WriteCell/ReadCell 에 tcDataSet arm 추가.
  //   자식은 자기 자신의 SaveToStream(AIncludeDelta=False)/LoadFromStream 을 재귀 호출해 완전한
  //   서브 SCMD2 블록(매직·버전·헤더 포함)을 부모 스트림에 그대로 인라인한다 — 별도 길이 프리픽스나
  //   새 와이어 포맷이 필요 없다(둘 다 순수 순차 스트림 IO 라 재귀가 자연히 안전). 기존 타입클래스
  //   와이어 포맷은 전혀 바뀌지 않았다 — 버전을 올리는 것은 v5 리더에 tcDataSet arm 이 없어
  //   구버전 호환을 명시하기 위함(같은 이유로 v5 를 올렸던 tcBcd 와 동형).
  // v5: 필드 타입 확대(ftBCD/ftFmtBcd/ftTimeStamp/ftBytes/ftVarBytes) — tcBcd 신규 타입클래스
  //   추가(WriteCell/ReadCell 에 UTF8 문자열 arm). ftBCD/ftTimeStamp/ftBytes/ftVarBytes 는 기존
  //   tcCurrency/tcDateTime/tcBlob 저장 표현을 그대로 재사용하므로 와이어 포맷 자체는 불변 —
  //   버전을 올리는 것은 tcBcd arm 이 v4 리더에는 없어 구버전 호환을 명시하기 위함.
  // v4: 타입클래스별 정식 와이어(Currency = ×10000 스케일드 Int64) + 델타(브리프케이스) 옵션
  //   저장 + autoinc 카운터 저장. 헤더에 flags:Byte(bit0=델타)·autoIncNext:Int64 추가.
  // v3: ftBlob 페이로드 직렬화 추가. v2 는 BLOB 값의 존재 마커만 쓰고 페이로드를
  //   누락(무음 데이터 손실 버그)했으므로, v2 파일의 BLOB 셀은 로드 시 Null 처리한다.
  //   v2/v3 는 Currency 를 Double 라벨로 임시 인코딩했다(로더가 하위호환 복원).
  CVersion = 6;
  CMinVersion = 2;
  // 헤더 flags 비트: bit0 = 델타(원본 스냅샷 포함) 직렬화 여부
  CFlagDelta = $01;
  { bit1 = 바뀐 행만(Delta) — 고친 행은 원래 행과 고친 행 두 줄 }
  CFlagChangesOnly = $02;
  { bit2 = 끝에 값을 넣지 않은 필드(UnsetFields)가 붙어 있다. 이것을 모르는 판은 뒤에 남은 것을 읽지 않는다 }
  CFlagUnset = $04;

// 필드 타입 → 내부 분류. GetFieldData/SetFieldData/비교/필터/직렬화 전 분기가 모두 이 함수를 경유한다.
function SchemaTypeClass(AType: TFieldType): TTypeClass;
begin
  case AType of
    ftString, ftWideString, ftFixedChar, ftFixedWideChar, ftGuid:
      Result := tcString;
    ftMemo, ftWideMemo:
      Result := tcMemo;
    ftInteger, ftLargeInt, ftSmallint, ftWord, ftByte, ftShortint, ftLongWord, ftAutoInc:
      Result := tcInteger;
    ftFloat, Data.DB.ftSingle:
      Result := tcFloat;
    ftCurrency, ftBCD:
      Result := tcCurrency;
    ftDate, ftTime, ftDateTime, ftTimeStamp:
      Result := tcDateTime;
    ftBoolean:
      Result := tcBoolean;
    ftBlob, ftBytes, ftVarBytes:
      Result := tcBlob;
    ftFmtBcd:
      Result := tcBcd;
    ftDataSet:
      Result := tcDataSet;
  else
    Result := tcUnsupported;
  end;
end;

// Variant → 바이트. 바이트 배열 Variant 는 원본 그대로, 그 외는 UTF-8 텍스트로 변환한다.
function VariantToBytes(V: Variant): TBytes;
var
  LLo: Integer;
  LHi: Integer;
  LPtr: Pointer;
begin
  if VarIsNull(V) or VarIsEmpty(V) then
  begin
    Exit(nil);
  end;

  if VarIsArray(V) then
  begin
    LLo := VarArrayLowBound(V, 1);
    LHi := VarArrayHighBound(V, 1);
    SetLength(Result, LHi - LLo + 1);
    if Length(Result) > 0 then
    begin
      LPtr := VarArrayLock(V);
      try
        Move(LPtr^, Result[0], Length(Result));
      finally
        VarArrayUnlock(V);
      end;
    end;
  end
  else
  begin
    Result := TEncoding.UTF8.GetBytes(VarToStr(V));
  end;
end;

// 바이트 → varByte 배열 Variant(빈 배열은 Null).
function BytesToVariant(const ABytes: TBytes): Variant;
var
  LPtr: Pointer;
begin
  if Length(ABytes) = 0 then
  begin
    Exit(Null);
  end;

  Result := VarArrayCreate([0, High(ABytes)], varByte);
  LPtr := VarArrayLock(Result);
  try
    Move(ABytes[0], LPtr^, Length(ABytes));
  finally
    VarArrayUnlock(Result);
  end;
end;

// array of const(SetRange/EditRangeStart/EditRangeEnd 인자) → TArray<Variant>.
//   지원하지 않는 TVarRec 종류(vtObject/vtClass/vtPointer/vtInterface 등)는 Null(=무제한 경계)로 처리.
function ConstArrayToVariants(const AValues: array of const): TArray<Variant>;
begin
  SetLength(Result, Length(AValues));
  for var I := 0 to High(AValues) do
  begin
    case AValues[I].VType of
      vtInteger:
        Result[I] := AValues[I].VInteger;
      vtInt64:
        Result[I] := AValues[I].VInt64^;
      vtBoolean:
        Result[I] := AValues[I].VBoolean;
      vtExtended:
        Result[I] := AValues[I].VExtended^;
      vtCurrency:
        Result[I] := AValues[I].VCurrency^;
      vtChar:
        Result[I] := string(AValues[I].VChar);
      vtWideChar:
        Result[I] := string(AValues[I].VWideChar);
      vtString:
        Result[I] := string(AValues[I].VString^);
      vtPChar:
        Result[I] := string(AValues[I].VPChar);
      vtPWideChar:
        Result[I] := string(AValues[I].VPWideChar);
      vtAnsiString:
        Result[I] := string(AnsiString(AValues[I].VAnsiString));
      vtWideString:
        Result[I] := string(WideString(AValues[I].VWideString));
      vtUnicodeString:
        Result[I] := string(UnicodeString(AValues[I].VUnicodeString));
      vtVariant:
        Result[I] := AValues[I].VVariant^;
    else
      Result[I] := Null;
    end;
  end;
end;

// LoadFromDataSet 전용: 소스 TDataSet 필드타입 → Data.MemoryDataSet 지원 타입 축약. 미지원은 ftUnknown.
//   v5 부터 ftFmtBcd/ftBCD/ftTimeStamp/ftBytes/ftVarBytes 는 SchemaTypeClass 가 직접 지원하므로
//   더 이상 축약하지 않고 네이티브 타입 그대로 보존한다.
function MapSourceFieldType(AType: TFieldType): TFieldType;
begin
  case AType of
    Data.DB.ftExtended:   // ftExtended 는 System.TypInfo.TFloatType 과 동명 — 네임스페이스로 명확화
      Result := ftFloat;
    ftDataSet:
      // 외부 TDataSet(예: TClientDataSet)의 중첩 필드를 자동으로 끌어와 홀더로 재구성하는 것은
      //   v1 범위 밖(LoadFromDataSet 은 미지원 취급 — 소스 컬럼을 건너뛴다). 중첩은 SetSchema/
      //   AddField(ftDataSet)+NestedDataSet() 로 사용측이 직접 구성해야 한다.
      Result := ftUnknown;
  else
    if SchemaTypeClass(AType) <> tcUnsupported then
    begin
      Result := AType;
    end
    else
    begin
      Result := ftUnknown;
    end;
  end;
end;

{$REGION 'TNestedHolder'}
constructor TNestedHolder.Create(ADataSet: TMemoryDataSet);
begin
  inherited Create;

  FDataSet := ADataSet;
end;

destructor TNestedHolder.Destroy;
begin
  FreeAndNil(FDataSet);

  inherited;
end;

function TNestedHolder.GetDataSet: TMemoryDataSet;
begin
  Result := FDataSet;
end;

// ADataSet(소유권 이전) 을 INestedHolder 홀더로 감싸 varUnknown Variant 로 반환한다.
//   실패(예외) 시 ADataSet 은 호출측이 해제해야 한다(홀더 생성 자체가 실패하는 경우는 사실상
//   없지만 계약을 명확히 하기 위해 호출측에서 try/except 로 감싸는 것을 권장).
function WrapNestedHolder(ADataSet: TMemoryDataSet): Variant;
var
  LHolder: INestedHolder;
begin
  LHolder := TNestedHolder.Create(ADataSet);
  Result := LHolder as IInterface;
end;

// 셀 Variant 가 INestedHolder 홀더인지 판정하고, 맞으면 AHolder 로 반환한다(참조카운트 +1).
//   Null/Empty 이거나 varUnknown 이 아니거나 다른 인터페이스면 False.
function TryGetNestedHolder(const AValue: Variant; out AHolder: INestedHolder): Boolean;
begin
  AHolder := nil;
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    Exit(False);
  end;

  if VarType(AValue) <> varUnknown then
  begin
    Exit(False);
  end;

  Result := Supports(IInterface(AValue), INestedHolder, AHolder);
end;
{$ENDREGION}

{$REGION 'TColumnStore'}
constructor TColumnStore.Create;
begin
  inherited Create;
  // 스키마 없이 시작 — 최초 컬럼 구성은 Rebuild 가 담당(SetSchema/InternalAddField 경로).
end;

procedure TColumnStore.EnsureCapacity(ANeeded: Integer);
begin
  if ANeeded <= FCapacity then
  begin
    Exit;
  end;

  var LNewCapacity := FCapacity;
  if LNewCapacity < 4 then
  begin
    LNewCapacity := 4;
  end;

  while LNewCapacity < ANeeded do
  begin
    LNewCapacity := LNewCapacity * 2;
  end;

  for var C := 0 to High(FIntCols) do
    SetLength(FIntCols[C], LNewCapacity);
  for var C := 0 to High(FBoolCols) do
    SetLength(FBoolCols[C], LNewCapacity);
  for var C := 0 to High(FFloatCols) do
    SetLength(FFloatCols[C], LNewCapacity);
  for var C := 0 to High(FExactCols) do
    if Assigned(FExactCols[C]) then
      SetLength(FExactCols[C], LNewCapacity);
  for var C := 0 to High(FCurrCols) do
    SetLength(FCurrCols[C], LNewCapacity);
  for var C := 0 to High(FStrCols) do
    SetLength(FStrCols[C], LNewCapacity);
  for var C := 0 to High(FStrColsU8) do
    SetLength(FStrColsU8[C], LNewCapacity);
  for var C := 0 to High(FBlobCols) do
    SetLength(FBlobCols[C], LNewCapacity);
  for var C := 0 to High(FIntfCols) do
    SetLength(FIntfCols[C], LNewCapacity);
  for var C := 0 to High(FNulls) do
    SetLength(FNulls[C], LNewCapacity);

  FCapacity := LNewCapacity;
end;

function TColumnStore.GetColumnCount: Integer;
begin
  Result := Length(FTypeClasses);
end;

procedure TColumnStore.Rebuild(const ASchema: TArray<TMemoryFieldDef>);
var
  LNewTypeClasses: TArray<TTypeClass>;
  LNewSlot: TArray<Integer>;
  LNewNulls: TArray<TArray<Boolean>>;
  LNewIntCols: TArray<TArray<Int64>>;
  LNewBoolCols: TArray<TArray<Boolean>>;
  LNewFloatCols: TArray<TArray<Double>>;
  LNewExactCols: TArray<TArray<Int64>>;
  LNewCurrCols: TArray<TArray<Currency>>;
  LNewStrCols: TArray<TArray<string>>;
  LNewStrColsU8: TArray<TArray<UTF8String>>;
  LNewBlobCols: TArray<TArray<TBytes>>;
  LNewIntfCols: TArray<TArray<IInterface>>;
begin
  Inc(FVersion);
  var LNewCount := Length(ASchema);
  SetLength(LNewTypeClasses, LNewCount);
  SetLength(LNewSlot, LNewCount);
  SetLength(LNewNulls, LNewCount);

  for var I := 0 to LNewCount - 1 do
  begin
    LNewTypeClasses[I] := SchemaTypeClass(ASchema[I].DataType);

    // 이름+타입클래스가 일치하는 기존 컬럼을 찾는다(AddField=새 이름이라 미매치, DeleteField=제거될
    //   이름이 아예 ASchema 에 없으므로 자연히 제외된다).
    var LOldCol := -1;
    for var J := 0 to High(FSchema) do
    begin
      if SameText(FSchema[J].Name, ASchema[I].Name) and (FTypeClasses[J] = LNewTypeClasses[I]) then
      begin
        LOldCol := J;
        Break;
      end;
    end;

    if LOldCol >= 0 then
    begin
      // 기존 컬럼 재사용 — typed 벡터를 그대로 이관(셀 재변환 없음)
      LNewNulls[I] := FNulls[LOldCol];
      case LNewTypeClasses[I] of
        tcInteger:
          begin
            SetLength(LNewIntCols, Length(LNewIntCols) + 1);
            LNewIntCols[High(LNewIntCols)] := FIntCols[FSlot[LOldCol]];
            LNewSlot[I] := High(LNewIntCols);
          end;
        tcBoolean:
          begin
            SetLength(LNewBoolCols, Length(LNewBoolCols) + 1);
            LNewBoolCols[High(LNewBoolCols)] := FBoolCols[FSlot[LOldCol]];
            LNewSlot[I] := High(LNewBoolCols);
          end;
        tcFloat, tcDateTime:
          begin
            SetLength(LNewFloatCols, Length(LNewFloatCols) + 1);
            LNewFloatCols[High(LNewFloatCols)] := FFloatCols[FSlot[LOldCol]];
            SetLength(LNewExactCols, Length(LNewFloatCols));
            LNewExactCols[High(LNewExactCols)] := FExactCols[FSlot[LOldCol]];
            LNewSlot[I] := High(LNewFloatCols);
          end;
        tcCurrency:
          begin
            SetLength(LNewCurrCols, Length(LNewCurrCols) + 1);
            LNewCurrCols[High(LNewCurrCols)] := FCurrCols[FSlot[LOldCol]];
            LNewSlot[I] := High(LNewCurrCols);
          end;
        tcString, tcMemo, tcBcd:
          if FStringStorage = ssUtf8 then
          begin
            SetLength(LNewStrColsU8, Length(LNewStrColsU8) + 1);
            LNewStrColsU8[High(LNewStrColsU8)] := FStrColsU8[FSlot[LOldCol]];
            LNewSlot[I] := High(LNewStrColsU8);
          end
          else
          begin
            SetLength(LNewStrCols, Length(LNewStrCols) + 1);
            LNewStrCols[High(LNewStrCols)] := FStrCols[FSlot[LOldCol]];
            LNewSlot[I] := High(LNewStrCols);
          end;
        tcBlob:
          begin
            SetLength(LNewBlobCols, Length(LNewBlobCols) + 1);
            LNewBlobCols[High(LNewBlobCols)] := FBlobCols[FSlot[LOldCol]];
            LNewSlot[I] := High(LNewBlobCols);
          end;
        tcDataSet:
          begin
            SetLength(LNewIntfCols, Length(LNewIntfCols) + 1);
            LNewIntfCols[High(LNewIntfCols)] := FIntfCols[FSlot[LOldCol]];
            LNewSlot[I] := High(LNewIntfCols);
          end;
      end;
    end
    else
    begin
      // 신규 컬럼 — FCapacity 길이로 새로 생성하고, 기존 행 범위(0..FRowCount-1)는 전부 NULL 로 채운다.
      SetLength(LNewNulls[I], FCapacity);
      for var R := 0 to FRowCount - 1 do
        LNewNulls[I][R] := True;

      case LNewTypeClasses[I] of
        tcInteger:
          begin
            SetLength(LNewIntCols, Length(LNewIntCols) + 1);
            SetLength(LNewIntCols[High(LNewIntCols)], FCapacity);
            LNewSlot[I] := High(LNewIntCols);
          end;
        tcBoolean:
          begin
            SetLength(LNewBoolCols, Length(LNewBoolCols) + 1);
            SetLength(LNewBoolCols[High(LNewBoolCols)], FCapacity);
            LNewSlot[I] := High(LNewBoolCols);
          end;
        tcFloat, tcDateTime:
          begin
            SetLength(LNewFloatCols, Length(LNewFloatCols) + 1);
            SetLength(LNewFloatCols[High(LNewFloatCols)], FCapacity);
            SetLength(LNewExactCols, Length(LNewFloatCols));
            LNewSlot[I] := High(LNewFloatCols);
          end;
        tcCurrency:
          begin
            SetLength(LNewCurrCols, Length(LNewCurrCols) + 1);
            SetLength(LNewCurrCols[High(LNewCurrCols)], FCapacity);
            LNewSlot[I] := High(LNewCurrCols);
          end;
        tcString, tcMemo, tcBcd:
          if FStringStorage = ssUtf8 then
          begin
            SetLength(LNewStrColsU8, Length(LNewStrColsU8) + 1);
            SetLength(LNewStrColsU8[High(LNewStrColsU8)], FCapacity);
            LNewSlot[I] := High(LNewStrColsU8);
          end
          else
          begin
            SetLength(LNewStrCols, Length(LNewStrCols) + 1);
            SetLength(LNewStrCols[High(LNewStrCols)], FCapacity);
            LNewSlot[I] := High(LNewStrCols);
          end;
        tcBlob:
          begin
            SetLength(LNewBlobCols, Length(LNewBlobCols) + 1);
            SetLength(LNewBlobCols[High(LNewBlobCols)], FCapacity);
            LNewSlot[I] := High(LNewBlobCols);
          end;
        tcDataSet:
          begin
            SetLength(LNewIntfCols, Length(LNewIntfCols) + 1);
            SetLength(LNewIntfCols[High(LNewIntfCols)], FCapacity);
            LNewSlot[I] := High(LNewIntfCols);
          end;
      end;
    end;
  end;

  FSchema := Copy(ASchema);
  FTypeClasses := LNewTypeClasses;
  FSlot := LNewSlot;
  FNulls := LNewNulls;
  FIntCols := LNewIntCols;
  FBoolCols := LNewBoolCols;
  FFloatCols := LNewFloatCols;
  FExactCols := LNewExactCols;
  FCurrCols := LNewCurrCols;
  FStrCols := LNewStrCols;
  FStrColsU8 := LNewStrColsU8;
  FBlobCols := LNewBlobCols;
  FIntfCols := LNewIntfCols;
end;

procedure TColumnStore.AppendRow(const ARow: TMemoryRow);
begin
  EnsureCapacity(FRowCount + 1);
  Inc(FRowCount);
  SetRow(FRowCount - 1, ARow);
end;

function TColumnStore.AppendBlankRow: Integer;
begin
  Inc(FVersion);
  EnsureCapacity(FRowCount + 1);
  Result := FRowCount;
  Inc(FRowCount);
  // 새 행은 전 컬럼 NULL 로 시작 — 호출자(ReadCell typed 오버로드)가 이어서 셀별로 채운다.
  for var C := 0 to High(FTypeClasses) do
    FNulls[C][Result] := True;
end;

function TColumnStore.ExtractRow(ARowIdx: Integer): TMemoryRow;
begin
  SetLength(Result, Length(FTypeClasses));
  for var C := 0 to High(FTypeClasses) do
    Result[C] := GetCellVariant(ARowIdx, C);
end;

procedure TColumnStore.SetRow(ARowIdx: Integer; const ARow: TMemoryRow);
begin
  Inc(FVersion);
  for var C := 0 to High(FTypeClasses) do
    SetCellVariant(ARowIdx, C, ARow[C]);
end;

function TColumnStore.GetCellVariant(ARowIdx, ACol: Integer): Variant;
begin
  if FNulls[ACol][ARowIdx] then
  begin
    Exit(Null);
  end;

  case FTypeClasses[ACol] of
    tcString, tcMemo, tcBcd:
      if FStringStorage = ssUtf8 then
        Result := string(FStrColsU8[FSlot[ACol]][ARowIdx])
      else
        Result := FStrCols[FSlot[ACol]][ARowIdx];
    tcInteger:
      Result := FIntCols[FSlot[ACol]][ARowIdx];
    tcFloat:
      begin
        // Double 에 담기지 않는 금액이면 그 금액(varCurrency) 그대로 — SetCellVariant 가 되받는다.
        var LAmount: Currency;
        if TryGetExactAmount(ARowIdx, ACol, LAmount) then
          Result := LAmount
        else
          Result := FFloatCols[FSlot[ACol]][ARowIdx];
      end;
    tcDateTime:
      // 동일 벡터(FFloatCols)를 공유하되, 경계 Variant 서브타입은 varDate 로 정규화(구 ReadCell/
      //   SetFieldData 가 항상 TDateTime 캐스팅 후 대입하던 것과 동치).
      Result := TDateTime(FFloatCols[FSlot[ACol]][ARowIdx]);
    tcCurrency:
      Result := FCurrCols[FSlot[ACol]][ARowIdx];
    tcBoolean:
      Result := FBoolCols[FSlot[ACol]][ARowIdx];
    tcBlob:
      // 빈 바이트 배열은 BytesToVariant 가 Null 로 되돌린다 — SetBytes/SetCellVariant 의 NULL
      //   비트맵 단일화(빈 배열=NULL)와 동치(경계 출력 항상 Null 계약).
      Result := BytesToVariant(FBlobCols[FSlot[ACol]][ARowIdx]);
    tcDataSet:
      // IInterface → Variant(varUnknown) 암시적 대입(WrapNestedHolder 와 동일 메커니즘) — refcount +1.
      Result := FIntfCols[FSlot[ACol]][ARowIdx];
  else
    Result := Null;
  end;
end;

procedure TColumnStore.SetCellVariant(ARowIdx, ACol: Integer; const AValue: Variant);
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    SetNullCell(ARowIdx, ACol);
    Exit;
  end;

  // 핫패스 — Insert/Post(SetRow 경유)의 셀당 최다 호출 지점. 소스 Variant 서브타입이 대상
  //   컬럼 타입클래스가 실제로 만들어 내는 정확한 서브타입(SetFieldData 가 Buffer→Variant 로
  //   대입하는 서브타입과 동일)이면 VarAsType(범용 강제변환·Variant 매니저 디스패치)을 우회하고
  //   TVarData 유니온을 직접 읽어 대입한다. 서브타입이 다르면(교차 타입 대입 등 드문 경로)
  //   아무 것도 하지 않고 아래 범용 폴백으로 떨어진다 — 결과는 항상 폴백 경로와 동치.
  case VarType(AValue) of
    varInteger:
      if FTypeClasses[ACol] = tcInteger then
      begin
        SetInt(ARowIdx, ACol, TVarData(AValue).VInteger);
        Exit;
      end;
    varInt64:
      if FTypeClasses[ACol] = tcInteger then
      begin
        SetInt(ARowIdx, ACol, TVarData(AValue).VInt64);
        Exit;
      end;
    varDouble:
      if FTypeClasses[ACol] in [tcFloat, tcDateTime] then
      begin
        SetFloat(ARowIdx, ACol, TVarData(AValue).VDouble);
        Exit;
      end;
    varDate:
      // tcDateTime 도 동일 벡터(FFloatCols) 공용(경계 서브타입 구분은 Get 시점에서만 필요) —
      //   varDate 유니온 슬롯은 varDouble 과 동일 8바이트 표현이라 VDate 를 그대로 읽어도 된다.
      if FTypeClasses[ACol] in [tcFloat, tcDateTime] then
      begin
        SetFloat(ARowIdx, ACol, TVarData(AValue).VDate);
        Exit;
      end;
    varCurrency:
      if FTypeClasses[ACol] = tcCurrency then
      begin
        SetCurrency(ARowIdx, ACol, TVarData(AValue).VCurrency);
        Exit;
      end
      else
      if FTypeClasses[ACol] = tcFloat then
      begin
        SetFloatAmount(ARowIdx, ACol, TVarData(AValue).VCurrency);
        Exit;
      end
      else
      if FTypeClasses[ACol] = tcBcd then
      begin
        SetBcdAmount(ARowIdx, ACol, TVarData(AValue).VCurrency);
        Exit;
      end;
    varBoolean:
      if FTypeClasses[ACol] = tcBoolean then
      begin
        SetBool(ARowIdx, ACol, TVarData(AValue).VBoolean);
        Exit;
      end;
    varUString:
      if FTypeClasses[ACol] in [tcString, tcMemo, tcBcd] then
      begin
        SetStr(ARowIdx, ACol, string(AValue));
        Exit;
      end;
  end;

  // 폴백 — 기존 범용 경로(서브타입 불일치 포함, VarAsType 강제 변환으로 항상 성공하거나
  //   EVariantTypeCastError 를 던진다 — 기존 계약 그대로 유지).
  case FTypeClasses[ACol] of
    tcString, tcMemo, tcBcd:
      SetStr(ARowIdx, ACol, VarToStr(AValue));
    tcInteger:
      SetInt(ARowIdx, ACol, VarAsType(AValue, varInt64));
    tcFloat, tcDateTime:
      // tcDateTime 도 동일 벡터(FFloatCols) 공용 — VarAsType(varDouble) 은 varDate 원본도 정확히
      //   수용한다(경계 서브타입 구분은 Get 시점에서만 필요).
      SetFloat(ARowIdx, ACol, Double(VarAsType(AValue, varDouble)));
    tcCurrency:
      SetCurrency(ARowIdx, ACol, Currency(VarAsType(AValue, varCurrency)));
    tcBoolean:
      SetBool(ARowIdx, ACol, Boolean(VarAsType(AValue, varBoolean)));
    tcBlob:
      SetBytes(ARowIdx, ACol, VariantToBytes(AValue));
    tcDataSet:
      SetIntf(ARowIdx, ACol, IInterface(AValue));
  end;
end;

procedure TColumnStore.DeleteRow(ARowIdx: Integer);
begin
  Inc(FVersion);
  // 전 컬럼 O(n) 시프트 — 구 TList<TMemoryRow>.Delete 와 동일 계약(RawRowIdx 시프트 시맨틱 불변).
  //   관리형 타입(문자열/바이트/인터페이스)은 시프트 후 마지막(비워진) 슬롯을 명시적으로 해제해
  //   구 FRows.Delete(배열 finalize) 와 동형으로 참조를 즉시 반환한다(중첩 홀더 refcount 포함).
  for var C := 0 to High(FTypeClasses) do
  begin
    case FTypeClasses[C] of
      tcString, tcMemo, tcBcd:
        if FStringStorage = ssUtf8 then
        begin
          var LArrU8 := FStrColsU8[FSlot[C]];
          for var R := ARowIdx to FRowCount - 2 do
            LArrU8[R] := LArrU8[R + 1];
          LArrU8[FRowCount - 1] := '';
        end
        else
        begin
          var LArr := FStrCols[FSlot[C]];
          for var R := ARowIdx to FRowCount - 2 do
            LArr[R] := LArr[R + 1];
          LArr[FRowCount - 1] := '';
        end;
      tcInteger:
        begin
          var LArr := FIntCols[FSlot[C]];
          for var R := ARowIdx to FRowCount - 2 do
            LArr[R] := LArr[R + 1];
        end;
      tcFloat, tcDateTime:
        begin
          var LArr := FFloatCols[FSlot[C]];
          for var R := ARowIdx to FRowCount - 2 do
            LArr[R] := LArr[R + 1];

          var LExact := FExactCols[FSlot[C]];
          if Assigned(LExact) then
            for var R := ARowIdx to FRowCount - 2 do
              LExact[R] := LExact[R + 1];
        end;
      tcCurrency:
        begin
          var LArr := FCurrCols[FSlot[C]];
          for var R := ARowIdx to FRowCount - 2 do
            LArr[R] := LArr[R + 1];
        end;
      tcBoolean:
        begin
          var LArr := FBoolCols[FSlot[C]];
          for var R := ARowIdx to FRowCount - 2 do
            LArr[R] := LArr[R + 1];
        end;
      tcBlob:
        begin
          var LArr := FBlobCols[FSlot[C]];
          for var R := ARowIdx to FRowCount - 2 do
            LArr[R] := LArr[R + 1];
          LArr[FRowCount - 1] := nil;
        end;
      tcDataSet:
        begin
          var LArr := FIntfCols[FSlot[C]];
          for var R := ARowIdx to FRowCount - 2 do
            LArr[R] := LArr[R + 1];
          LArr[FRowCount - 1] := nil;
        end;
    end;

    var LNullArr := FNulls[C];
    for var R := ARowIdx to FRowCount - 2 do
      LNullArr[R] := LNullArr[R + 1];
  end;

  Dec(FRowCount);
end;

procedure TColumnStore.Clear;
begin
  Inc(FVersion);
  // 전 컬럼 typed 벡터를 즉시 0 길이로 되돌려 관리형 컬럼(문자열/바이트/인터페이스)의 참조를
  //   지연 없이 반환한다(구 FRows.Clear/TList<TMemoryRow>.Clear 의 즉시 해제 계약과 동형). 컬럼 구성
  //   (FSchema/FTypeClasses/FSlot 및 그룹 배열 자체의 길이=컬럼 수)은 그대로 유지한다.
  for var C := 0 to High(FIntCols) do
    SetLength(FIntCols[C], 0);
  for var C := 0 to High(FBoolCols) do
    SetLength(FBoolCols[C], 0);
  for var C := 0 to High(FFloatCols) do
    SetLength(FFloatCols[C], 0);
  for var C := 0 to High(FExactCols) do
    FExactCols[C] := nil;
  for var C := 0 to High(FCurrCols) do
    SetLength(FCurrCols[C], 0);
  for var C := 0 to High(FStrCols) do
    SetLength(FStrCols[C], 0);
  for var C := 0 to High(FStrColsU8) do
    SetLength(FStrColsU8[C], 0);
  for var C := 0 to High(FBlobCols) do
    SetLength(FBlobCols[C], 0);
  for var C := 0 to High(FIntfCols) do
    SetLength(FIntfCols[C], 0);
  for var C := 0 to High(FNulls) do
    SetLength(FNulls[C], 0);

  FRowCount := 0;
  FCapacity := 0;
end;

procedure TColumnStore.TrimExcess;
begin
  // FCapacity=FRowCount 면 회수할 초과 용량이 없다(예: Clear 직후이거나 이미 트림된 상태).
  if FCapacity = FRowCount then
  begin
    Exit;
  end;

  // 두 문자열 그룹(FStrCols/FStrColsU8) 중 비활성 쪽은 컬럼 수가 0이므로 루프가 자연히 no-op —
  //   StringStorage 모드와 무관하게 항상 두 루프 모두 안전하게 돌 수 있다(Rebuild/Clear 와 동일 패턴).
  for var C := 0 to High(FIntCols) do
    SetLength(FIntCols[C], FRowCount);
  for var C := 0 to High(FBoolCols) do
    SetLength(FBoolCols[C], FRowCount);
  for var C := 0 to High(FFloatCols) do
    SetLength(FFloatCols[C], FRowCount);
  for var C := 0 to High(FExactCols) do
    if Assigned(FExactCols[C]) then
      SetLength(FExactCols[C], FRowCount);
  for var C := 0 to High(FCurrCols) do
    SetLength(FCurrCols[C], FRowCount);
  for var C := 0 to High(FStrCols) do
    SetLength(FStrCols[C], FRowCount);
  for var C := 0 to High(FStrColsU8) do
    SetLength(FStrColsU8[C], FRowCount);
  for var C := 0 to High(FBlobCols) do
    SetLength(FBlobCols[C], FRowCount);
  for var C := 0 to High(FIntfCols) do
    SetLength(FIntfCols[C], FRowCount);
  for var C := 0 to High(FNulls) do
    SetLength(FNulls[C], FRowCount);

  FCapacity := FRowCount;
end;

function TColumnStore.IsNull(ARowIdx, ACol: Integer): Boolean;
begin
  Result := FNulls[ACol][ARowIdx];
end;

function TColumnStore.GetInt(ARowIdx, ACol: Integer): Int64;
begin
  Result := FIntCols[FSlot[ACol]][ARowIdx];
end;

function TColumnStore.GetFloat(ARowIdx, ACol: Integer): Double;
begin
  Result := FFloatCols[FSlot[ACol]][ARowIdx];
end;

function TColumnStore.TryGetExactAmount(ARowIdx, ACol: Integer; out AValue: Currency): Boolean;
begin
  var LSlot := FSlot[ACol];
  Result := Assigned(FExactCols[LSlot]) and (FExactCols[LSlot][ARowIdx] <> 0);
  if Result then
    PInt64(@AValue)^ := FExactCols[LSlot][ARowIdx]
  else
    AValue := 0;
end;

function TColumnStore.GetCurrency(ARowIdx, ACol: Integer): Currency;
begin
  Result := FCurrCols[FSlot[ACol]][ARowIdx];
end;

function TColumnStore.GetStr(ARowIdx, ACol: Integer): string;
begin
  if FStringStorage = ssUtf8 then
    Result := string(FStrColsU8[FSlot[ACol]][ARowIdx])
  else
    Result := FStrCols[FSlot[ACol]][ARowIdx];
end;

function TColumnStore.GetBool(ARowIdx, ACol: Integer): Boolean;
begin
  Result := FBoolCols[FSlot[ACol]][ARowIdx];
end;

function TColumnStore.GetBytes(ARowIdx, ACol: Integer): TBytes;
begin
  Result := FBlobCols[FSlot[ACol]][ARowIdx];
end;

function TColumnStore.GetIntf(ARowIdx, ACol: Integer): IInterface;
begin
  Result := FIntfCols[FSlot[ACol]][ARowIdx];
end;

procedure TColumnStore.SetNullCell(ARowIdx, ACol: Integer);
begin
  FNulls[ACol][ARowIdx] := True;
  case FTypeClasses[ACol] of
    tcString, tcMemo, tcBcd:
      if FStringStorage = ssUtf8 then
        FStrColsU8[FSlot[ACol]][ARowIdx] := ''
      else
        FStrCols[FSlot[ACol]][ARowIdx] := '';
    tcBlob:
      FBlobCols[FSlot[ACol]][ARowIdx] := nil;
    tcDataSet:
      FIntfCols[FSlot[ACol]][ARowIdx] := nil;
  else
    ;   // 값 타입(Int64/Double/Currency/Boolean)은 참조 해제가 불필요 — 비트맵만으로 NULL 표현
  end;
end;

procedure TColumnStore.SetInt(ARowIdx, ACol: Integer; AValue: Int64);
begin
  FIntCols[FSlot[ACol]][ARowIdx] := AValue;
  FNulls[ACol][ARowIdx] := False;
end;

procedure TColumnStore.SetFloat(ARowIdx, ACol: Integer; AValue: Double);
begin
  var LSlot := FSlot[ACol];
  FFloatCols[LSlot][ARowIdx] := AValue;
  FNulls[ACol][ARowIdx] := False;
  if Assigned(FExactCols[LSlot]) then
    FExactCols[LSlot][ARowIdx] := 0;
end;

procedure TColumnStore.SetFloatAmount(ARowIdx, ACol: Integer; const AValue: Currency);
begin
  SetFloat(ARowIdx, ACol, CurrToFloat(AValue));
  if CurrFitsFloat(AValue) then
  begin
    Exit;
  end;

  var LSlot := FSlot[ACol];
  if not Assigned(FExactCols[LSlot]) then
  begin
    SetLength(FExactCols[LSlot], FCapacity);
  end;

  FExactCols[LSlot][ARowIdx] := PInt64(@AValue)^;
end;

// 셀은 로케일과 무관한 정규화 문자열
procedure TColumnStore.SetBcdAmount(ARowIdx, ACol: Integer; const AValue: Currency);
begin
  SetStr(ARowIdx, ACol, CurrToStr(AValue, TFormatSettings.Invariant));
end;

procedure TColumnStore.SetCurrency(ARowIdx, ACol: Integer; const AValue: Currency);
begin
  FCurrCols[FSlot[ACol]][ARowIdx] := AValue;
  FNulls[ACol][ARowIdx] := False;
end;

procedure TColumnStore.SetStr(ARowIdx, ACol: Integer; const AValue: string);
begin
  if FStringStorage = ssUtf8 then
    FStrColsU8[FSlot[ACol]][ARowIdx] := UTF8String(AValue)
  else
    FStrCols[FSlot[ACol]][ARowIdx] := AValue;
  FNulls[ACol][ARowIdx] := False;
end;

procedure TColumnStore.SetBool(ARowIdx, ACol: Integer; AValue: Boolean);
begin
  FBoolCols[FSlot[ACol]][ARowIdx] := AValue;
  FNulls[ACol][ARowIdx] := False;
end;

procedure TColumnStore.SetBytes(ARowIdx, ACol: Integer; const AValue: TBytes);
begin
  FBlobCols[FSlot[ACol]][ARowIdx] := AValue;
  // 빈 배열=NULL 단일화 — GetCellVariant(BytesToVariant) 경계 출력과 동치(항상 Null 계약).
  FNulls[ACol][ARowIdx] := Length(AValue) = 0;
end;

procedure TColumnStore.SetIntf(ARowIdx, ACol: Integer; const AValue: IInterface);
begin
  FIntfCols[FSlot[ACol]][ARowIdx] := AValue;
  FNulls[ACol][ARowIdx] := not Assigned(AValue);
end;

procedure TColumnStore.SetStringStorage(AValue: TStringStorage);
begin
  if AValue = FStringStorage then
  begin
    Exit;
  end;

  // 재인코딩 마이그레이션(기존 값을 새 모드로 변환)은 지원하지 않는다(YAGNI) — 행이 있으면 예외.
  if FRowCount > 0 then
  begin
    raise EDatabaseError.Create(SRes(@SStringStorageChangeBlockedByRows));
  end;

  FStringStorage := AValue;

  // 문자열류 컬럼 개수를 센 뒤, 두 그룹(FStrCols/FStrColsU8) 중 새 모드가 가리키는 쪽만 FCapacity
  //   길이로 재생성하고 FSlot 을 그 그룹 내 새 위치로 재배치한다 — 반대쪽은 0 길이로 비워 이중
  //   보유를 피한다(RowCount=0 이므로 백필할 값이 없다 — Rebuild 의 "신규 컬럼" 분기와 동형이나
  //   NULL 채움 루프는 불필요).
  var LStrColCount := 0;
  for var C := 0 to High(FTypeClasses) do
  begin
    if FTypeClasses[C] in [tcString, tcMemo, tcBcd] then
    begin
      Inc(LStrColCount);
    end;
  end;

  SetLength(FStrCols, 0);
  SetLength(FStrColsU8, 0);

  if LStrColCount = 0 then
  begin
    Exit;
  end;

  if FStringStorage = ssUtf8 then
    SetLength(FStrColsU8, LStrColCount)
  else
    SetLength(FStrCols, LStrColCount);

  var LSlotIdx := 0;
  for var C := 0 to High(FTypeClasses) do
  begin
    if not (FTypeClasses[C] in [tcString, tcMemo, tcBcd]) then
    begin
      Continue;
    end;

    if FStringStorage = ssUtf8 then
      SetLength(FStrColsU8[LSlotIdx], FCapacity)
    else
      SetLength(FStrCols[LSlotIdx], FCapacity);

    FSlot[C] := LSlotIdx;
    Inc(LSlotIdx);
  end;
end;
{$ENDREGION}

{$REGION 'TMemoryBlobStream'}
constructor TMemoryBlobStream.Create(ADataSet: TCustomMemoryDataSet; AField: TField; AFieldIdx: Integer; AMode: TBlobStreamMode; ANarrow: Boolean);
begin
  inherited Create;
  FField := AField;
  FNarrow := ANarrow;

  FDataSet := ADataSet;
  FFieldIdx := AFieldIdx;
  FMode := AMode;

  if AMode in [bmRead, bmReadWrite] then
  begin
    var LBytes := ADataSet.GetBlobFieldBytes(AFieldIdx);
    if FNarrow then
    begin
      LBytes := TEncoding.Convert(TEncoding.Unicode, TEncoding.UTF8, LBytes);
    end;

    if Length(LBytes) > 0 then
    begin
      WriteBuffer(LBytes[0], Length(LBytes));
    end;

    Position := 0;
    // 프리로드는 변경이 아니므로 Write override 가 세운 FModified 를 리셋한다.
    FModified := False;
  end;
end;

destructor TMemoryBlobStream.Destroy;
begin
  // bmWrite 는 비운 채 시작한다 — TBlobField.Clear 와 빈 글은 아무것도 쓰지 않고 해제한다
  if (FMode = bmWrite) or ((FMode = bmReadWrite) and FModified) then
  begin
    var LBytes: TBytes;
    SetLength(LBytes, Size);
    if Size > 0 then
    begin
      Move(Memory^, LBytes[0], Size);
    end;

    if FNarrow then
    begin
      LBytes := TEncoding.Convert(TEncoding.UTF8, TEncoding.Unicode, LBytes);
    end;

    try
      FDataSet.SetBlobFieldBytes(FField, FFieldIdx, LBytes);
    except
      FRefusal := TObject(AcquireExceptionObject);
    end;
  end;

  inherited;
end;

procedure TMemoryBlobStream.FreeInstance;
begin
  var LRefusal := FRefusal;
  inherited;
  if Assigned(LRefusal) then
  begin
    raise LRefusal;
  end;
end;

function TMemoryBlobStream.Write(const Buffer; Count: TNativeCount): TNativeCount;
begin
  Result := inherited Write(Buffer, Count);
  FModified := True;
end;
{$ENDREGION}

// 두 수를 값 그대로 견준다 — Int64·금액을 Double 로 바꾸면 큰 수가 틀어진다. 글자로 온 수도 받는다.
function CompareNumbers(const ALeft, ARight: Variant): Integer;
type
  TNumberKind = (nkWhole, nkAmount, nkFloat, nkOther);

  function Read(const AValue: Variant; out AWhole: Int64; out AAmount: Currency; out AFloat: Double): TNumberKind;
  begin
    AWhole := 0;
    AAmount := 0;
    AFloat := 0;
    case VarType(AValue) of
      varSmallint, varInteger, varShortInt, varByte, varWord, varLongWord, varInt64, varBoolean:
        begin
          AWhole := if VarType(AValue) = varBoolean then Int64(Ord(Boolean(AValue))) else Int64(AValue);
          Exit(nkWhole);
        end;
      varCurrency:
        begin
          AAmount := TVarData(AValue).VCurrency;
          Exit(nkAmount);
        end;
      varSingle, varDouble, varDate:
        begin
          AFloat := Double(VarAsType(AValue, varDouble));
          Exit(nkFloat);
        end;
    end;

    if VarIsStr(AValue) then
    begin
      var LText := Trim(VarToStr(AValue));
      if TryStrToInt64(LText, AWhole) then
      begin
        Exit(nkWhole);
      end;

      // 금액으로 옮겨도 같은 수일 때만 — 소수 다섯째 자리는 반올림된다.
      if TryStrToCurr(LText, AAmount) and TryStrToFloat(LText, AFloat) and (CurrToFloat(AAmount) = AFloat) then
      begin
        Exit(nkAmount);
      end;

      AFloat := Double(VarAsType(AValue, varDouble));
      Exit(nkFloat);
    end;

    Result := nkOther;   // UInt64·십진수(BCD)
  end;

  function CompareWholeAmount(AWhole: Int64; const AAmount: Currency): Integer;
  begin
    if AWhole > High(Int64) div 10000 then
    begin
      Exit(1);
    end;

    if AWhole < Low(Int64) div 10000 then
    begin
      Exit(-1);
    end;

    Result := CompareValue(AWhole * 10000, PInt64(@AAmount)^);
  end;

  function CompareWholeFloat(AWhole: Int64; const AFloat: Double): Integer;
  begin
    if AFloat >= 9223372036854775808.0 then
    begin
      Exit(-1);
    end;

    if AFloat < -9223372036854775808.0 then
    begin
      Exit(1);
    end;

    var LPart: Int64 := Trunc(AFloat);
    Result := CompareValue(AWhole, LPart);
    if Result = 0 then
    begin
      Result := CompareValue(0, Double(Frac(AFloat)));
    end;
  end;

  // 10.1 같은 실수는 금액 10.1 과 같은 값으로 본다. 큰 금액은 실수가 가리키는 금액 하나하고만 같다.
  function CompareAmountFloat(const AAmount: Currency; const AFloat: Double): Integer;
  begin
    if Abs(AFloat) < 922337203685477.0 then
    begin
      var LNear := FloatToCurr(AFloat);
      Result := CompareValue(PInt64(@AAmount)^, PInt64(@LNear)^);
      if Result <> 0 then
      begin
        Exit;
      end;
    end;

    Result := CompareValue(CurrToFloat(AAmount), AFloat);
  end;

var
  LLeftWhole, LRightWhole: Int64;
  LLeftAmount, LRightAmount: Currency;
  LLeftFloat, LRightFloat: Double;
begin
  var LLeft := Read(ALeft, LLeftWhole, LLeftAmount, LLeftFloat);
  var LRight := Read(ARight, LRightWhole, LRightAmount, LRightFloat);
  if (LLeft = nkOther) or (LRight = nkOther) then
  begin
    Exit(BcdCompare(VarToBcd(ALeft), VarToBcd(ARight)));
  end;

  case LLeft of
    nkWhole:
      case LRight of
        nkWhole:
          Result := CompareValue(LLeftWhole, LRightWhole);
        nkAmount:
          Result := CompareWholeAmount(LLeftWhole, LRightAmount);
      else
        Result := CompareWholeFloat(LLeftWhole, LRightFloat);
      end;
    nkAmount:
      case LRight of
        nkWhole:
          Result := -CompareWholeAmount(LRightWhole, LLeftAmount);
        nkAmount:
          Result := CompareValue(PInt64(@LLeftAmount)^, PInt64(@LRightAmount)^);
      else
        Result := CompareAmountFloat(LLeftAmount, LRightFloat);
      end;
  else
    case LRight of
      nkWhole:
        Result := -CompareWholeFloat(LRightWhole, LLeftFloat);
      nkAmount:
        Result := -CompareAmountFloat(LRightAmount, LLeftFloat);
    else
      Result := CompareValue(LLeftFloat, LRightFloat);
    end;
  end;
end;

// 필터 식 식별자 구성 문자 (bare 필드명·키워드). 한글 등 비ASCII 허용.
function IsFilterIdentChar(ACh: Char): Boolean;
begin
  Result := CharInSet(ACh, ['A'..'Z', 'a'..'z', '0'..'9', '_', '.']) or (Ord(ACh) > 127);
end;

{$REGION 'TFilterValue'}
class function TFilterValue.Empty: TFilterValue;
begin
  Result := Default(TFilterValue);
end;

class function TFilterValue.OfWhole(AValue: Int64): TFilterValue;
begin
  Result := Default(TFilterValue);
  Result.Kind := fvWhole;
  Result.Whole := AValue;
end;

class function TFilterValue.OfExact(const AValue: TBcd): TFilterValue;
begin
  Result := Default(TFilterValue);
  Result.Kind := fvExact;
  Result.Exact := AValue;
end;

class function TFilterValue.OfAmount(const AValue: Currency): TFilterValue;
begin
  Result := Default(TFilterValue);
  Result.Kind := fvExact;
  CurrToBCD(AValue, Result.Exact);
end;

class function TFilterValue.OfFloat(const AValue: Double): TFilterValue;
begin
  if Abs(AValue) < 900000000000000.0 then
  begin
    var LAmount := FloatToCurr(AValue);
    if CurrToFloat(LAmount) = AValue then
    begin
      Exit(OfAmount(LAmount));
    end;
  end;

  Result := Default(TFilterValue);
  Result.Kind := fvFloat;
  Result.Float := AValue;
end;

class function TFilterValue.OfTime(const AValue: TDateTime): TFilterValue;
begin
  Result := Default(TFilterValue);
  Result.Kind := fvTime;
  Result.Float := AValue;
end;

class function TFilterValue.OfText(const AValue: string): TFilterValue;
begin
  Result := Default(TFilterValue);
  Result.Kind := fvText;
  Result.Text := AValue;
end;

class function TFilterValue.OfBool(AValue: Boolean): TFilterValue;
begin
  Result := Default(TFilterValue);
  Result.Kind := fvBool;
  Result.Whole := Ord(AValue);
end;

function TFilterValue.ToExact: TBcd;
begin
  Result := if Kind = fvWhole then StrToBcd(IntToStr(Whole), TFormatSettings.Invariant) else Exact;
end;

function TFilterValue.ToFloat: Double;
begin
  case Kind of
    fvWhole:
      Result := Whole;
    fvExact:
      Result := BcdToDouble(Exact);
  else
    Result := Float;
  end;
end;

{ 갈래가 같은 두 값(NULL 이 아님)을 견준다 }
function CompareFilterValues(const ALeft, ARight: TFilterValue; ACaseInsensitive: Boolean): Integer;
begin
  case ALeft.Kind of
    fvText:
      Result := if ACaseInsensitive then AnsiCompareText(ALeft.Text, ARight.Text) else AnsiCompareStr(ALeft.Text, ARight.Text);
    fvBool:
      Result := CompareValue(ALeft.Whole, ARight.Whole);
    fvTime:
      Result := CompareValue(ALeft.Float, ARight.Float);
  else
    if (ALeft.Kind = fvWhole) and (ARight.Kind = fvWhole) then
    begin
      Result := CompareValue(ALeft.Whole, ARight.Whole);
    end
    else
    if (ALeft.Kind = fvFloat) or (ARight.Kind = fvFloat) then
    begin
      Result := CompareValue(ALeft.ToFloat, ARight.ToFloat);
    end
    else
    begin
      Result := BcdCompare(ALeft.ToExact, ARight.ToExact);
    end;
  end;
end;

function CompareMatches(AOp: TFilterCompareOp; ACompared: Integer): Boolean;
begin
  case AOp of
    fcEq: Result := ACompared = 0;
    fcNe: Result := ACompared <> 0;
    fcLt: Result := ACompared < 0;
    fcLe: Result := ACompared <= 0;
    fcGt: Result := ACompared > 0;
  else
    Result := ACompared >= 0;   // fcGe
  end;
end;

type
  TFilterFunctionInfo = record
    Name: string;
    Func: TFilterFunction;
    MinArgs: Integer;
    MaxArgs: Integer;
    ArgClass: TFilterValueClass;      // 첫 인수. 나머지는 수
    ResultClass: TFilterValueClass;
  end;

const
  CFilterFunctions: array[0..22] of TFilterFunctionInfo = (
    (Name: 'UPPER';     Func: ffUpper;     MinArgs: 1; MaxArgs: 1; ArgClass: vcText; ResultClass: vcText),
    (Name: 'LOWER';     Func: ffLower;     MinArgs: 1; MaxArgs: 1; ArgClass: vcText; ResultClass: vcText),
    (Name: 'TRIM';      Func: ffTrim;      MinArgs: 1; MaxArgs: 1; ArgClass: vcText; ResultClass: vcText),
    (Name: 'TRIMLEFT';  Func: ffTrimLeft;  MinArgs: 1; MaxArgs: 1; ArgClass: vcText; ResultClass: vcText),
    (Name: 'TRIMRIGHT'; Func: ffTrimRight; MinArgs: 1; MaxArgs: 1; ArgClass: vcText; ResultClass: vcText),
    (Name: 'SUBSTRING'; Func: ffSubstring; MinArgs: 2; MaxArgs: 3; ArgClass: vcText; ResultClass: vcText),
    (Name: 'LENGTH';    Func: ffLength;    MinArgs: 1; MaxArgs: 1; ArgClass: vcText; ResultClass: vcNumber),
    (Name: 'YEAR';      Func: ffYear;      MinArgs: 1; MaxArgs: 1; ArgClass: vcTime; ResultClass: vcNumber),
    (Name: 'MONTH';     Func: ffMonth;     MinArgs: 1; MaxArgs: 1; ArgClass: vcTime; ResultClass: vcNumber),
    (Name: 'DAY';       Func: ffDay;       MinArgs: 1; MaxArgs: 1; ArgClass: vcTime; ResultClass: vcNumber),
    (Name: 'HOUR';      Func: ffHour;      MinArgs: 1; MaxArgs: 1; ArgClass: vcTime; ResultClass: vcNumber),
    (Name: 'MINUTE';    Func: ffMinute;    MinArgs: 1; MaxArgs: 1; ArgClass: vcTime; ResultClass: vcNumber),
    (Name: 'SECOND';    Func: ffSecond;    MinArgs: 1; MaxArgs: 1; ArgClass: vcTime; ResultClass: vcNumber),
    (Name: 'DATE';      Func: ffDate;      MinArgs: 0; MaxArgs: 1; ArgClass: vcTime; ResultClass: vcTime),
    (Name: 'TIME';      Func: ffTime;      MinArgs: 0; MaxArgs: 1; ArgClass: vcTime; ResultClass: vcTime),
    (Name: 'GETDATE';   Func: ffGetDate;   MinArgs: 0; MaxArgs: 0; ArgClass: vcTime; ResultClass: vcTime),
    (Name: 'NOW';       Func: ffGetDate;   MinArgs: 0; MaxArgs: 0; ArgClass: vcTime; ResultClass: vcTime),
    (Name: 'CURRENT_TIMESTAMP'; Func: ffGetDate; MinArgs: 0; MaxArgs: 0; ArgClass: vcTime; ResultClass: vcTime),
    (Name: 'CURRENT_DATE'; Func: ffDate;   MinArgs: 0; MaxArgs: 0; ArgClass: vcTime; ResultClass: vcTime),
    (Name: 'CURDATE';   Func: ffDate;      MinArgs: 0; MaxArgs: 0; ArgClass: vcTime; ResultClass: vcTime),
    (Name: 'CURRENT_TIME'; Func: ffTime;   MinArgs: 0; MaxArgs: 0; ArgClass: vcTime; ResultClass: vcTime),
    (Name: 'CURTIME';   Func: ffTime;      MinArgs: 0; MaxArgs: 0; ArgClass: vcTime; ResultClass: vcTime),
    (Name: 'NEWGUID';   Func: ffNewGuid;   MinArgs: 0; MaxArgs: 0; ArgClass: vcText; ResultClass: vcText)
  );
{$ENDREGION}

{$REGION 'TFilterExpr'}
constructor TFilterExpr.Create(const AText: string; AOptions: TFilterOptions;
  const AResolveField: TFunc<string, Integer>;
  const AFieldTypeOf: TFunc<Integer, TFieldType>);
begin
  inherited Create;
  FText := AText;
  FPos := 1;
  FOptions := AOptions;
  FResolveField := AResolveField;
  FFieldTypeOf := AFieldTypeOf;
  FNodes := TObjectList<TDataSetFilterNode>.Create(True);
  FNow := Now;

  NextToken;
  FRoot := RequireCondition(ParseOr);
  if FTokKind <> ftkEnd then
  begin
    Fail(SRes(@SFilterExprSurplusToken));
  end;

  // 파스 완료 직후 AST 전체를 클로저로 1회 컴파일 — Evaluate 는 이후 행마다 FEvalFn 만 호출한다.
  FEvalFn := CompileEval(FRoot);
end;

constructor TFilterExpr.CreateTotal(const AText: string; const AResolveField: TFunc<string, Integer>;
  const AFieldTypeOf: TFunc<Integer, TFieldType>);
begin
  inherited Create;
  FText := AText;
  FPos := 1;
  FResolveField := AResolveField;
  FFieldTypeOf := AFieldTypeOf;
  FNodes := TObjectList<TDataSetFilterNode>.Create(True);
  FNow := Now;
  FTotaling := True;

  NextToken;
  FRoot := RequireValue(ParseSum);
  if FTokKind <> ftkEnd then
  begin
    Fail(SRes(@SFilterExprSurplusToken));
  end;

  if Length(FTotals) = 0 then
  begin
    FTokPos := 1;
    Fail(SRes(@SFilterExprTotalExpected));
  end;
end;

constructor TFilterExpr.CreateFieldTotal(AKind: TAggregateKind; AFieldIdx: Integer;
  const AFieldTypeOf: TFunc<Integer, TFieldType>);
begin
  inherited Create;
  FFieldTypeOf := AFieldTypeOf;
  FNodes := TObjectList<TDataSetFilterNode>.Create(True);
  FTotaling := True;
  FRoot := MakeTotal(AKind, if AKind = akCountAll then nil else MakeField(AFieldIdx));
end;

constructor TFilterExpr.CreateDefault(const AText: string);
begin
  inherited Create;
  FText := AText;
  FPos := 1;
  FNodes := TObjectList<TDataSetFilterNode>.Create(True);
  FNow := Now;
  FIsDefault := True;

  NextToken;
  FRoot := RequireValue(ParseSum);
  if FTokKind <> ftkEnd then
  begin
    Fail(SRes(@SFilterExprSurplusToken));
  end;
end;

constructor TFilterExpr.CreateCheck(const AText: string; const AResolveField: TFunc<string, Integer>;
  const AFieldTypeOf: TFunc<Integer, TFieldType>);
begin
  inherited Create;
  FText := AText;
  FPos := 1;
  FOptions := [foNoPartialCompare];
  FResolveField := AResolveField;
  FFieldTypeOf := AFieldTypeOf;
  FNodes := TObjectList<TDataSetFilterNode>.Create(True);
  FNow := Now;
  FIsCheck := True;

  NextToken;
  FRoot := RequireCondition(ParseOr);
  if FTokKind <> ftkEnd then
  begin
    Fail(SRes(@SFilterExprSurplusToken));
  end;

  FRoot := PushNot(FRoot, True);
  FEvalFn := CompileEval(FRoot);
end;

function TFilterExpr.PushNot(ANode: TDataSetFilterNode; AIsNegated: Boolean): TDataSetFilterNode;
const
  COpposite: array[TFilterCompareOp] of TFilterCompareOp = (fcNe, fcEq, fcGe, fcGt, fcLe, fcLt);
begin
  Result := ANode;
  case ANode.Kind of
    fnNot:
      Result := PushNot(ANode.Left, not AIsNegated);
    fnAnd, fnOr:
      begin
        ANode.Left := PushNot(ANode.Left, AIsNegated);
        ANode.Right := PushNot(ANode.Right, AIsNegated);
        if AIsNegated then
        begin
          ANode.Kind := if ANode.Kind = fnAnd then fnOr else fnAnd;
        end;
      end;
    fnCompare, fnCompareValues:
      if AIsNegated then
      begin
        ANode.CompareOp := COpposite[ANode.CompareOp];
      end;
    fnLike, fnIsNull:
      ANode.Negate := ANode.Negate <> AIsNegated;
  end;
end;

procedure TFilterExpr.AssignTo(AField: TField);

  function TextOf(const AValue: TFilterValue): string;
  begin
    case AValue.Kind of
      fvWhole:
        Result := AValue.Whole.ToString;
      fvExact:
        Result := BcdToStr(AValue.Exact, TFormatSettings.Invariant);
      fvFloat:
        Result := FloatToStoredStr(AValue.Float, TFormatSettings.Invariant);
    else
      Result := AValue.Text;
    end;
  end;

begin
  FTokPos := 1;
  var LClass := SchemaTypeClass(AField.DataType);
  if (LClass in [tcBlob, tcDataSet, tcUnsupported]) and (FRoot.ValueClass <> vcNull) then
  begin
    Fail(SRes(@SDefaultExprUnsupportedType));
  end;

  // 글자 리터럴은 필드의 타입으로 읽는다. 수는 글자 필드에 그대로 적을 수 있고, 0 과 1 은 논리값이 된다.
  var LIsNumber := FRoot.ValueClass = vcNumber;
  if FRoot.ValueClass <> vcNull then
  begin
    case LClass of
      tcInteger, tcCurrency, tcFloat, tcBcd:
        MatchClass(FRoot, vcNumber);
      tcDateTime:
        MatchClass(FRoot, vcTime);
      tcBoolean:
        if (FRoot.Kind = fnLiteral) and MatchText(TextOf(FRoot.Value), ['0', '1', 'true', 'false']) then
          FRoot.Value := TFilterValue.OfBool(MatchText(TextOf(FRoot.Value), ['1', 'true']))
        else
          MatchClass(FRoot, vcBool);
    else
      if not LIsNumber then
      begin
        MatchClass(FRoot, vcText);
      end;
    end;
  end;

  var LValue := EvalValue(FRoot, nil, -1);
  if LValue.Kind = fvNull then
  begin
    AField.Clear;
    Exit;
  end;

  case LClass of
    tcInteger, tcCurrency, tcFloat, tcBcd:
      if LValue.Kind = fvFloat then
        AField.AsFloat := LValue.Float
      else
        // 필드에 다 담기지 않는 수는 반올림하지 않고 예외가 된다
        AField.AsDecimal := TDecimal.Parse(TextOf(LValue));
    tcDateTime:
      case AField.DataType of
        ftDate:
          AField.AsDateTime := DateOf(LValue.Float);
        ftTime:
          AField.AsDateTime := TimeOf(LValue.Float);
      else
        AField.AsDateTime := LValue.Float;
      end;
    tcBoolean:
      AField.AsBoolean := LValue.Whole <> 0;
  else
    begin
      var LText := if (FRoot.Kind = fnLiteral) and LIsNumber then FRoot.LiteralText else TextOf(LValue);
      AField.AsString := LText;
      if Length(AField.AsString.TrimRight) < Length(LText.TrimRight) then
      begin
        Fail(SRes(@SDefaultExprTooLong, [LText]));
      end;
    end;
  end;
end;

destructor TFilterExpr.Destroy;
begin
  FreeAndNil(FNodes);
  inherited;
end;

// ANode 이하 서브트리를 클로저로 1회 컴파일한다(파스 완료 직후 CompileEval(FRoot) 로 재귀 호출).
//   구 AST 인터프리터(EvalNode/EvalCompare)는 행마다 재귀 재진입 + 타입클래스 case 분기 + 비교당
//   try/except 를 반복했다 — 이 함수는 노드 종류·타입클래스·연산자·리터럴이 전부 확정되는 시점
//   (파스 직후)에 "행 1개를 검사하는 전용 코드"를 한 번만 골라 클로저로 굳힌다. 반환된 클로저의
//   본문에는(표현 불가한 타입/연산자 조합의 문자열 폴백을 빼면) 타입 분기·try/except 가 없다.
function TFilterExpr.CompileEval(ANode: TDataSetFilterNode): TFilterEvalFn;

  // ---- AND/OR/NOT: 자식 클로저 합성 ----
  function CompileAndNode: TFilterEvalFn;
  var
    LLeft: TFilterEvalFn;
    LRight: TFilterEvalFn;
  begin
    LLeft := CompileEval(ANode.Left);
    LRight := CompileEval(ANode.Right);
    Result :=
      function(AStore: TColumnStore; ARowIdx: Integer): Boolean
      begin
        Result := LLeft(AStore, ARowIdx) and LRight(AStore, ARowIdx);
      end;
  end;

  function CompileOrNode: TFilterEvalFn;
  var
    LLeft: TFilterEvalFn;
    LRight: TFilterEvalFn;
  begin
    LLeft := CompileEval(ANode.Left);
    LRight := CompileEval(ANode.Right);
    Result :=
      function(AStore: TColumnStore; ARowIdx: Integer): Boolean
      begin
        Result := LLeft(AStore, ARowIdx) or LRight(AStore, ARowIdx);
      end;
  end;

  function CompileNotNode: TFilterEvalFn;
  var
    LChild: TFilterEvalFn;
  begin
    LChild := CompileEval(ANode.Left);
    Result :=
      function(AStore: TColumnStore; ARowIdx: Integer): Boolean
      begin
        Result := not LChild(AStore, ARowIdx);
      end;
  end;

  // ---- LIKE / IS NULL: 셀 1개만 GetCellVariant 로 읽는 드문 노드 종류 — 구 GetVal 과 동형 ----
  function CompileLikeNode: TFilterEvalFn;
  var
    LFieldIdx: Integer;
    LPattern: Variant;
    LNegate: Boolean;
    LValueNode: TDataSetFilterNode;
  begin
    LFieldIdx := ANode.FieldIdx;
    LPattern := ANode.Literal;
    LNegate := ANode.Negate;
    LValueNode := ANode.Left;
    if LValueNode <> nil then
    begin
      Result :=
        function(AStore: TColumnStore; ARowIdx: Integer): Boolean
        begin
          var LValue := EvalValue(LValueNode, AStore, ARowIdx);
          Result := (LValue.Kind = fvText) and (MatchLike(LValue.Text, VarToStr(LPattern)) <> LNegate);
        end;
      Exit;
    end;

    Result :=
      function(AStore: TColumnStore; ARowIdx: Integer): Boolean
      var
        LV: Variant;
      begin
        if (LFieldIdx >= 0) and (LFieldIdx < AStore.ColumnCount) then
        begin
          LV := AStore.GetCellVariant(ARowIdx, LFieldIdx);
        end
        else
        begin
          LV := Null;
        end;

        if VarIsNull(LV) or VarIsEmpty(LV) then
        begin
          // NULL 은 LIKE/NOT LIKE 모두 불일치 (SQL 의미론)
          Result := False;
        end
        else
        begin
          Result := MatchLike(VarToStr(LV), VarToStr(LPattern));
          if LNegate then
          begin
            Result := not Result;
          end;
        end;
      end;
  end;

  function CompileIsNullNode: TFilterEvalFn;
  var
    LFieldIdx: Integer;
    LNegate: Boolean;
    LValueNode: TDataSetFilterNode;
  begin
    LFieldIdx := ANode.FieldIdx;
    LNegate := ANode.Negate;
    LValueNode := ANode.Left;
    if LValueNode <> nil then
    begin
      Result :=
        function(AStore: TColumnStore; ARowIdx: Integer): Boolean
        begin
          Result := (EvalValue(LValueNode, AStore, ARowIdx).Kind = fvNull) <> LNegate;
        end;
      Exit;
    end;

    Result :=
      function(AStore: TColumnStore; ARowIdx: Integer): Boolean
      var
        LV: Variant;
      begin
        if (LFieldIdx >= 0) and (LFieldIdx < AStore.ColumnCount) then
        begin
          LV := AStore.GetCellVariant(ARowIdx, LFieldIdx);
        end
        else
        begin
          LV := Null;
        end;

        Result := VarIsNull(LV) or VarIsEmpty(LV);
        if LNegate then
        begin
          Result := not Result;
        end;
      end;
  end;

  // ---- fnCompare: 타입클래스별 특화 클로저 ----
  function CompileCompareNode: TFilterEvalFn;
  var
    LFieldIdx: Integer;
    LOp: TFilterCompareOp;
    LTypeClass: TTypeClass;
    LCaseInsensitive: Boolean;
    LLitStr: string;
    LLitDouble: Double;
    LLitDoubleValid: Boolean;
    LLitBool: Boolean;
    LLitBoolValid: Boolean;
    LLitBcd: TBcd;
    LLitBcdValid: Boolean;
    LFloatCompare: TFilterEvalFn;
    LLitNumber: Variant;

    // "= NULL"/"<> NULL" 은 IS [NOT] NULL 의미, 그 외 비교연산자는 항상 매치 실패 — 타입 무관
    //   (원본 EvalCompare 의 ANode.LitIsNull 분기와 동형).
    function CompileNullLiteral: TFilterEvalFn;
    var
      LFieldIdx2: Integer;
    begin
      LFieldIdx2 := LFieldIdx;
      case LOp of
        fcEq:
          Result :=
            function(AStore: TColumnStore; ARowIdx: Integer): Boolean
            begin
              Result := (LFieldIdx2 < 0) or (LFieldIdx2 >= AStore.ColumnCount) or
                AStore.IsNull(ARowIdx, LFieldIdx2);
            end;
        fcNe:
          Result :=
            function(AStore: TColumnStore; ARowIdx: Integer): Boolean
            begin
              Result := not ((LFieldIdx2 < 0) or (LFieldIdx2 >= AStore.ColumnCount) or
                AStore.IsNull(ARowIdx, LFieldIdx2));
            end;
      else
        Result :=
          function(AStore: TColumnStore; ARowIdx: Integer): Boolean
          begin
            Result := False;
          end;
      end;
    end;

    // tcFloat/tcDateTime 공용 — CompareValue 수치비교(Double), 원본과 완전히
    //   동일한 반올림 허용치 의미를 재사용한다. AGetCell 은 typed 게터(GetInt/GetFloat/GetCurrency)
    //   1개만 감싸는 얇은 클로저(행당 간접호출 1회 추가, 대신 타입 case·try/except 는 완전히 제거).
    function CompileDoubleFamily(const AGetCell: TFunc<TColumnStore, Integer, Double>;
      ALitValue: Double; ALitValid: Boolean): TFilterEvalFn;
    var
      LFieldIdx2: Integer;
      LGetCell: TFunc<TColumnStore, Integer, Double>;
      LLit: Double;
      LLitValid: Boolean;
    begin
      LFieldIdx2 := LFieldIdx;
      LGetCell := AGetCell;
      LLit := ALitValue;
      LLitValid := ALitValid;

      if not LLitValid then
      begin
        // 리터럴(불변) 측 변환 실패 — 원본도 행마다 예외→매치실패였으므로(리터럴은 행과 무관)
        // 항상 False 로 수렴한다.
        Result :=
          function(AStore: TColumnStore; ARowIdx: Integer): Boolean
          begin
            Result := False;
          end;
        Exit;
      end;

      case LOp of
        fcEq:
          Result :=
            function(AStore: TColumnStore; ARowIdx: Integer): Boolean
            begin
              Result := ((LFieldIdx2 >= 0) and (LFieldIdx2 < AStore.ColumnCount) and
                not AStore.IsNull(ARowIdx, LFieldIdx2)) and
                (CompareValue(LGetCell(AStore, ARowIdx), LLit) = 0);
            end;
        fcNe:
          Result :=
            function(AStore: TColumnStore; ARowIdx: Integer): Boolean
            begin
              Result := ((LFieldIdx2 >= 0) and (LFieldIdx2 < AStore.ColumnCount) and
                not AStore.IsNull(ARowIdx, LFieldIdx2)) and
                (CompareValue(LGetCell(AStore, ARowIdx), LLit) <> 0);
            end;
        fcLt:
          Result :=
            function(AStore: TColumnStore; ARowIdx: Integer): Boolean
            begin
              Result := ((LFieldIdx2 >= 0) and (LFieldIdx2 < AStore.ColumnCount) and
                not AStore.IsNull(ARowIdx, LFieldIdx2)) and
                (CompareValue(LGetCell(AStore, ARowIdx), LLit) < 0);
            end;
        fcLe:
          Result :=
            function(AStore: TColumnStore; ARowIdx: Integer): Boolean
            begin
              Result := ((LFieldIdx2 >= 0) and (LFieldIdx2 < AStore.ColumnCount) and
                not AStore.IsNull(ARowIdx, LFieldIdx2)) and
                (CompareValue(LGetCell(AStore, ARowIdx), LLit) <= 0);
            end;
        fcGt:
          Result :=
            function(AStore: TColumnStore; ARowIdx: Integer): Boolean
            begin
              Result := ((LFieldIdx2 >= 0) and (LFieldIdx2 < AStore.ColumnCount) and
                not AStore.IsNull(ARowIdx, LFieldIdx2)) and
                (CompareValue(LGetCell(AStore, ARowIdx), LLit) > 0);
            end;
      else   // fcGe
        Result :=
          function(AStore: TColumnStore; ARowIdx: Integer): Boolean
          begin
            Result := ((LFieldIdx2 >= 0) and (LFieldIdx2 < AStore.ColumnCount) and
              not AStore.IsNull(ARowIdx, LFieldIdx2)) and
              (CompareValue(LGetCell(AStore, ARowIdx), LLit) >= 0);
          end;
      end;
    end;

    // tcInteger/tcCurrency — 값 그대로(Int64, 금액) 견준다. 리터럴이 같은 단위의 정수로 떨어지면 정수끼리,
    //   아니면(소수·글자) CompareNumbers 로.
    function CompileNumberCompare(const ALiteral: Variant): TFilterEvalFn;
    var
      LFieldIdx2: Integer;
      LOp2: TFilterCompareOp;
      LIsAmount: Boolean;
      LWhole: Boolean;
      LLit: Int64;
      LLitValue: Variant;
    begin
      LFieldIdx2 := LFieldIdx;
      LOp2 := LOp;
      LIsAmount := LTypeClass = tcCurrency;
      LLitValue := ALiteral;
      LLit := 0;
      LWhole := VarType(ALiteral) in [varSmallint, varInteger, varShortInt, varByte, varWord, varLongWord, varInt64];
      if LWhole then
      begin
        LLit := ALiteral;
        if LIsAmount then
        begin
          LWhole := (LLit <= High(Int64) div 10000) and (LLit >= Low(Int64) div 10000);
          if LWhole then
          begin
            LLit := LLit * 10000;
          end;
        end;
      end
      else
      if LIsAmount and (VarType(ALiteral) = varCurrency) then
      begin
        LWhole := True;
        LLit := PInt64(@TVarData(ALiteral).VCurrency)^;
      end
      else
      begin
        // 수로 읽히지 않는 리터럴 — 맞는 행이 없다.
        try
          CompareNumbers(0, ALiteral);
        except
          on E: Exception do
          begin
            if not ((E is EVariantError) or (E is EConvertError)) then
            begin
              raise;
            end;

            Result :=
              function(AStore: TColumnStore; ARowIdx: Integer): Boolean
              begin
                Result := False;
              end;
            Exit;
          end;
        end;
      end;

      Result :=
        function(AStore: TColumnStore; ARowIdx: Integer): Boolean
        var
          LCmp: Integer;
          LCell: Int64;
          LAmount: Currency;
        begin
          if (LFieldIdx2 < 0) or (LFieldIdx2 >= AStore.ColumnCount) or AStore.IsNull(ARowIdx, LFieldIdx2) then
          begin
            Exit(False);
          end;

          if LWhole then
          begin
            if LIsAmount then
            begin
              LAmount := AStore.GetCurrency(ARowIdx, LFieldIdx2);
              LCell := PInt64(@LAmount)^;
            end
            else
            begin
              LCell := AStore.GetInt(ARowIdx, LFieldIdx2);
            end;

            LCmp := CompareValue(LCell, LLit);
          end
          else
          begin
            LCmp := CompareNumbers(AStore.GetCellVariant(ARowIdx, LFieldIdx2), LLitValue);
          end;

          case LOp2 of
            fcEq: Result := LCmp = 0;
            fcNe: Result := LCmp <> 0;
            fcLt: Result := LCmp < 0;
            fcLe: Result := LCmp <= 0;
            fcGt: Result := LCmp > 0;
          else
            Result := LCmp >= 0;   // fcGe
          end;
        end;
    end;

    // tcBoolean — Ord 차분 비교(원본 EvalCompare 와 동형).
    function CompileBoolCompare(ALitValue: Boolean; ALitValid: Boolean): TFilterEvalFn;
    var
      LFieldIdx2: Integer;
      LLit: Boolean;
      LLitValid: Boolean;
    begin
      LFieldIdx2 := LFieldIdx;
      LLit := ALitValue;
      LLitValid := ALitValid;

      if not LLitValid then
      begin
        Result :=
          function(AStore: TColumnStore; ARowIdx: Integer): Boolean
          begin
            Result := False;
          end;
        Exit;
      end;

      case LOp of
        fcEq:
          Result :=
            function(AStore: TColumnStore; ARowIdx: Integer): Boolean
            begin
              Result := ((LFieldIdx2 >= 0) and (LFieldIdx2 < AStore.ColumnCount) and
                not AStore.IsNull(ARowIdx, LFieldIdx2)) and
                (AStore.GetBool(ARowIdx, LFieldIdx2) = LLit);
            end;
        fcNe:
          Result :=
            function(AStore: TColumnStore; ARowIdx: Integer): Boolean
            begin
              Result := ((LFieldIdx2 >= 0) and (LFieldIdx2 < AStore.ColumnCount) and
                not AStore.IsNull(ARowIdx, LFieldIdx2)) and
                (AStore.GetBool(ARowIdx, LFieldIdx2) <> LLit);
            end;
        fcLt:
          Result :=
            function(AStore: TColumnStore; ARowIdx: Integer): Boolean
            begin
              Result := ((LFieldIdx2 >= 0) and (LFieldIdx2 < AStore.ColumnCount) and
                not AStore.IsNull(ARowIdx, LFieldIdx2)) and
                (Ord(AStore.GetBool(ARowIdx, LFieldIdx2)) - Ord(LLit) < 0);
            end;
        fcLe:
          Result :=
            function(AStore: TColumnStore; ARowIdx: Integer): Boolean
            begin
              Result := ((LFieldIdx2 >= 0) and (LFieldIdx2 < AStore.ColumnCount) and
                not AStore.IsNull(ARowIdx, LFieldIdx2)) and
                (Ord(AStore.GetBool(ARowIdx, LFieldIdx2)) - Ord(LLit) <= 0);
            end;
        fcGt:
          Result :=
            function(AStore: TColumnStore; ARowIdx: Integer): Boolean
            begin
              Result := ((LFieldIdx2 >= 0) and (LFieldIdx2 < AStore.ColumnCount) and
                not AStore.IsNull(ARowIdx, LFieldIdx2)) and
                (Ord(AStore.GetBool(ARowIdx, LFieldIdx2)) - Ord(LLit) > 0);
            end;
      else   // fcGe
        Result :=
          function(AStore: TColumnStore; ARowIdx: Integer): Boolean
          begin
            Result := ((LFieldIdx2 >= 0) and (LFieldIdx2 < AStore.ColumnCount) and
              not AStore.IsNull(ARowIdx, LFieldIdx2)) and
              (Ord(AStore.GetBool(ARowIdx, LFieldIdx2)) - Ord(LLit) >= 0);
          end;
      end;
    end;

    // tcFmtBcd — 문자열 사전식 비교('9.5' > '10.25' 역전) 방지를 위해 BcdCompare 수치 비교, 파싱
    //   실패 시(스키마·리터럴 불일치)엔 원본과 동형으로 문자열 비교 폴백. 셀은 매 행 재파싱이
    //   필요하나 TryStrToBcd 는 예외를 던지지 않으므로(Boolean 반환) try/except 가 필요 없다.
    //   연산자는 원본과 동형으로 컴파일된 클로저 내부에 op-case 1회만 남는다(타입 분기는 없음 —
    //   CompileCompareNode 가 이미 이 분기를 확정했다).
    function CompileBcdCompare: TFilterEvalFn;
    var
      LFieldIdx2: Integer;
      LOp2: TFilterCompareOp;
      LLitBcd2: TBcd;
      LLitBcdValid2: Boolean;
      LLitStr2: string;
      LCaseInsensitive2: Boolean;
    begin
      LFieldIdx2 := LFieldIdx;
      LOp2 := LOp;
      LLitBcd2 := LLitBcd;
      LLitBcdValid2 := LLitBcdValid;
      LLitStr2 := LLitStr;
      LCaseInsensitive2 := LCaseInsensitive;

      Result :=
        function(AStore: TColumnStore; ARowIdx: Integer): Boolean
        var
          LCmp: Integer;
          LCellStr: string;
          LBcdValue: TBcd;
        begin
          if (LFieldIdx2 < 0) or (LFieldIdx2 >= AStore.ColumnCount) or AStore.IsNull(ARowIdx, LFieldIdx2) then
          begin
            Result := False;
            Exit;
          end;

          LCellStr := AStore.GetStr(ARowIdx, LFieldIdx2);
          if LLitBcdValid2 and TryStrToBcd(LCellStr, LBcdValue, TFormatSettings.Invariant) then
          begin
            LCmp := BcdCompare(LBcdValue, LLitBcd2);
          end
          else
          if LCaseInsensitive2 then
          begin
            LCmp := AnsiCompareText(LCellStr, LLitStr2);
          end
          else
          begin
            LCmp := AnsiCompareStr(LCellStr, LLitStr2);
          end;

          case LOp2 of
            fcEq: Result := LCmp = 0;
            fcNe: Result := LCmp <> 0;
            fcLt: Result := LCmp < 0;
            fcLe: Result := LCmp <= 0;
            fcGt: Result := LCmp > 0;
          else
            Result := LCmp >= 0;   // fcGe
          end;
        end;
    end;

    // 문자열 기본 폴백(tcString/tcMemo/tcBlob/tcDataSet/tcUnsupported) — tcString/tcMemo 는 Store
    //   typed 직결(GetStr, 예외 없음), 그 외(비교 대상이 드문 타입)만 GetCellVariant→VarToStr 를
    //   거쳐 EVariantError/EConvertError 가능성이 남으므로 그 변환 한 줄만 try/except 로 감싼다
    //   (원본은 비교 전체를 감쌌으나, 실제로 예외를 던질 수 있는 지점은 이 변환뿐이므로 결과는 동치).
    function CompileStringCompare: TFilterEvalFn;
    var
      LFieldIdx2: Integer;
      LOp2: TFilterCompareOp;
      LUseTypedGetStr: Boolean;
      LLitStr2: string;
      LCaseInsensitive2: Boolean;
      LIsStarPattern2: Boolean;
      LLitStem2: string;
    begin
      LFieldIdx2 := LFieldIdx;
      LOp2 := LOp;
      LUseTypedGetStr := LTypeClass in [tcString, tcMemo];
      LLitStr2 := LLitStr;
      LCaseInsensitive2 := LCaseInsensitive;

      // 'abc*' 형태의 =/<> 는 전방일치(VCL 기본 — foNoPartialCompare 로 비활성). CompareOp/
      //   FOptions 모두 파스 시점에 고정이므로 판정 자체를 컴파일 시점에 확정한다.
      LIsStarPattern2 := (LOp2 in [fcEq, fcNe]) and not (foNoPartialCompare in FOptions) and
        (LLitStr2 <> '') and (LLitStr2[Length(LLitStr2)] = '*');
      if LIsStarPattern2 then
      begin
        LLitStem2 := Copy(LLitStr2, 1, Length(LLitStr2) - 1);
      end;

      Result :=
        function(AStore: TColumnStore; ARowIdx: Integer): Boolean
        var
          LS: string;
          LCmp: Integer;
          LHit: Boolean;
        begin
          if (LFieldIdx2 < 0) or (LFieldIdx2 >= AStore.ColumnCount) or AStore.IsNull(ARowIdx, LFieldIdx2) then
          begin
            Result := False;
            Exit;
          end;

          try
            if LUseTypedGetStr then
            begin
              LS := AStore.GetStr(ARowIdx, LFieldIdx2);
            end
            else
            begin
              LS := VarToStr(AStore.GetCellVariant(ARowIdx, LFieldIdx2));
            end;
          except
            // 스키마 타입과 셀 값 불일치 — 매치 실패로 graceful 처리(원본 EvalCompare 와 동형)
            on EVariantError do
            begin
              Result := False;
              Exit;
            end;
            on EConvertError do
            begin
              Result := False;
              Exit;
            end;
          end;

          if LIsStarPattern2 then
          begin
            if LCaseInsensitive2 then
            begin
              LHit := StartsText(LLitStem2, LS);
            end
            else
            begin
              LHit := StartsStr(LLitStem2, LS);
            end;

            if LOp2 = fcEq then
            begin
              Result := LHit;
            end
            else
            begin
              Result := not LHit;
            end;

            Exit;
          end;

          if LCaseInsensitive2 then
          begin
            LCmp := AnsiCompareText(LS, LLitStr2);
          end
          else
          begin
            LCmp := AnsiCompareStr(LS, LLitStr2);
          end;

          case LOp2 of
            fcEq: Result := LCmp = 0;
            fcNe: Result := LCmp <> 0;
            fcLt: Result := LCmp < 0;
            fcLe: Result := LCmp <= 0;
            fcGt: Result := LCmp > 0;
          else
            Result := LCmp >= 0;   // fcGe
          end;
        end;
    end;

  begin
    LFieldIdx := ANode.FieldIdx;
    LOp := ANode.CompareOp;
    LTypeClass := SchemaTypeClass(ANode.FieldType);
    LCaseInsensitive := foCaseInsensitive in FOptions;
    // 변환 실패(LLitXxxValid=False) 시엔 CompileDoubleFamily/CompileBoolCompare 가 값을 읽지 않고
    //   즉시 always-False 클로저로 단락하지만, 컴파일러가 그 흐름을 추적하지 못해 경고(W1036)를
    //   내므로 명시적으로 0 초기화해 둔다(동작에는 영향 없음).
    LLitDouble := 0;
    LLitBool := False;

    // NULL 리터럴과의 =/<> 는 IS NULL 의미로 처리 — 타입 무관(원본 EvalCompare 의 LitIsNull 과 동형).
    if VarIsNull(ANode.Literal) or VarIsEmpty(ANode.Literal) then
    begin
      Result := CompileNullLiteral();
      Exit;
    end;

    case LTypeClass of
      tcInteger, tcCurrency:
        Result := CompileNumberCompare(ANode.Literal);
      tcFloat:
        begin
          try
            LLitDouble := Double(VarAsType(ANode.Literal, varDouble));
            LLitDoubleValid := True;
          except
            on EVariantError do LLitDoubleValid := False;
            on EConvertError do LLitDoubleValid := False;
          end;

          Result := CompileDoubleFamily(
            function(AStore: TColumnStore; ARowIdx: Integer): Double
            begin
              Result := AStore.GetFloat(ARowIdx, LFieldIdx);
            end, LLitDouble, LLitDoubleValid);

          // Double 에 담기지 않는 금액이 든 셀은 그 금액으로 견준다.
          if LLitDoubleValid and (VarType(ANode.Literal) in [varInt64, varCurrency]) then
          begin
            LFloatCompare := Result;
            LLitNumber := ANode.Literal;
            Result :=
              function(AStore: TColumnStore; ARowIdx: Integer): Boolean
              begin
                var LAmount: Currency;
                if (LFieldIdx < AStore.ColumnCount) and not AStore.IsNull(ARowIdx, LFieldIdx) and
                   AStore.TryGetExactAmount(ARowIdx, LFieldIdx, LAmount) then
                begin
                  Result := CompareMatches(LOp, CompareNumbers(LAmount, LLitNumber));
                end
                else
                begin
                  Result := LFloatCompare(AStore, ARowIdx);
                end;
              end;
          end;
        end;
      tcDateTime:
        begin
          try
            LLitDouble := Double(VarToDateTime(ANode.Literal));
            LLitDoubleValid := True;
          except
            on EVariantError do LLitDoubleValid := False;
            on EConvertError do LLitDoubleValid := False;
          end;

          Result := CompileDoubleFamily(
            function(AStore: TColumnStore; ARowIdx: Integer): Double
            begin
              Result := AStore.GetFloat(ARowIdx, LFieldIdx);
            end, LLitDouble, LLitDoubleValid);
        end;
      tcBoolean:
        begin
          try
            LLitBool := Boolean(VarAsType(ANode.Literal, varBoolean));
            LLitBoolValid := True;
          except
            on EVariantError do LLitBoolValid := False;
            on EConvertError do LLitBoolValid := False;
          end;

          Result := CompileBoolCompare(LLitBool, LLitBoolValid);
        end;
      tcBcd:
        begin
          // CompareCellToValue/원본 EvalCompare 동형 — Invariant 로 파싱해 콤마 로케일 오파싱을 방지.
          LLitStr := if ANode.LiteralText <> '' then ANode.LiteralText else VarToStr(ANode.Literal);
          LLitBcdValid := TryStrToBcd(LLitStr, LLitBcd, TFormatSettings.Invariant);
          Result := CompileBcdCompare();
        end;
    else
      begin
        // 문자열(기본 폴백 포함 — tcString/tcMemo/tcBlob/tcDataSet/tcUnsupported)
        LLitStr := VarToStr(ANode.Literal);
        Result := CompileStringCompare();
      end;
    end;
  end;

begin
  case ANode.Kind of
    fnAnd:
      Result := CompileAndNode();
    fnOr:
      Result := CompileOrNode();
    fnNot:
      Result := CompileNotNode();
    fnCompare:
      Result := CompileCompareNode();
    fnLike:
      Result := CompileLikeNode();
    fnIsNull:
      Result := CompileIsNullNode();
    fnCompareValues:
      Result := CompileCompareValues(ANode);
  else
    Result :=
      function(AStore: TColumnStore; ARowIdx: Integer): Boolean
      begin
        Result := False;
      end;
  end;
end;

procedure TFilterExpr.Fail(const AMsg: string);
begin
  if FTotaling then
  begin
    raise EDatabaseError.Create(SRes(@SAggregateExpressionError, [FText, FTokPos, AMsg]));
  end;

  // 필드 이름과 식은 부른 쪽(AssignDefaultExpressions, RunCheck)이 붙인다
  if FIsDefault or FIsCheck then
  begin
    raise EDatabaseError.Create(SRes(@SDefaultExprPlace, [AMsg, FTokPos]));
  end;

  raise EDatabaseError.Create(SRes(@SFilterExpressionError, [FTokPos, AMsg]));
end;

function TFilterExpr.MatchLike(const AText, APattern: string): Boolean;
var
  LS: string;
  LP: string;

  function MatchAt(ASi, API: Integer): Boolean;
  begin
    while API <= Length(LP) do
    begin
      if LP[API] = '%' then
      begin
        // 연속 % 스킵
        while (API <= Length(LP)) and (LP[API] = '%') do
        begin
          Inc(API);
        end;

        if API > Length(LP) then
        begin
          Exit(True);
        end;

        for var K := ASi to Length(LS) + 1 do
        begin
          if MatchAt(K, API) then
          begin
            Exit(True);
          end;
        end;

        Exit(False);
      end;

      if ASi > Length(LS) then
      begin
        Exit(False);
      end;

      if (LP[API] <> '_') and (LP[API] <> LS[ASi]) then
      begin
        Exit(False);
      end;

      Inc(ASi);
      Inc(API);
    end;

    Result := ASi > Length(LS);
  end;

begin
  if foCaseInsensitive in FOptions then
  begin
    LS := AnsiUpperCase(AText);
    LP := AnsiUpperCase(APattern);
  end
  else
  begin
    LS := AText;
    LP := APattern;
  end;

  Result := MatchAt(1, 1);
end;

function TFilterExpr.NewNode(AKind: TDataSetFilterNodeKind): TDataSetFilterNode;
begin
  Result := TDataSetFilterNode.Create;
  Result.Kind := AKind;
  Result.FieldIdx := -1;
  Result.Literal := Null;
  FNodes.Add(Result);
end;

procedure TFilterExpr.NextToken;
var
  LStart: Integer;
begin
  while (FPos <= Length(FText)) and (FText[FPos] <= ' ') do
  begin
    Inc(FPos);
  end;

  FTokPos := FPos;
  FTokText := '';
  FTokBracketed := False;
  if FPos > Length(FText) then
  begin
    FTokKind := ftkEnd;
    Exit;
  end;

  case FText[FPos] of
    '(':
      begin
        FTokKind := ftkLParen;
        Inc(FPos);
      end;
    ')':
      begin
        FTokKind := ftkRParen;
        Inc(FPos);
      end;
    '=':
      begin
        FTokKind := ftkEq;
        Inc(FPos);
      end;
    '<':
      begin
        Inc(FPos);
        if (FPos <= Length(FText)) and (FText[FPos] = '>') then
        begin
          FTokKind := ftkNe;
          Inc(FPos);
        end
        else
        if (FPos <= Length(FText)) and (FText[FPos] = '=') then
        begin
          FTokKind := ftkLe;
          Inc(FPos);
        end
        else
        begin
          FTokKind := ftkLt;
        end;
      end;
    '>':
      begin
        Inc(FPos);
        if (FPos <= Length(FText)) and (FText[FPos] = '=') then
        begin
          FTokKind := ftkGe;
          Inc(FPos);
        end
        else
        begin
          FTokKind := ftkGt;
        end;
      end;
    '''':
      begin
        // 문자열 리터럴 ('' = 이스케이프)
        FTokKind := ftkString;
        Inc(FPos);
        var LSb := TStringBuilder.Create;
        try
          while FPos <= Length(FText) do
          begin
            if FText[FPos] = '''' then
            begin
              if (FPos < Length(FText)) and (FText[FPos + 1] = '''') then
              begin
                LSb.Append('''');
                Inc(FPos, 2);
                Continue;
              end;

              Break;
            end;

            LSb.Append(FText[FPos]);
            Inc(FPos);
          end;

          if FPos > Length(FText) then
          begin
            Fail(SRes(@SFilterExprUnterminatedString));
          end;

          Inc(FPos);   // 닫는 따옴표
          FTokText := LSb.ToString;
        finally
          LSb.Free;
        end;
      end;
    '[':
      begin
        // [필드명] — 공백 포함 필드명 허용
        FTokKind := ftkIdent;
        FTokBracketed := True;
        Inc(FPos);
        LStart := FPos;
        while (FPos <= Length(FText)) and (FText[FPos] <> ']') do
        begin
          Inc(FPos);
        end;

        if FPos > Length(FText) then
        begin
          Fail(SRes(@SFilterExprUnclosedBracket));
        end;

        FTokText := Trim(Copy(FText, LStart, FPos - LStart));
        Inc(FPos);
      end;
    '+':
      begin
        FTokKind := ftkPlus;
        Inc(FPos);
      end;
    '-':
      begin
        FTokKind := ftkMinus;
        Inc(FPos);
      end;
    '*':
      begin
        FTokKind := ftkStar;
        Inc(FPos);
      end;
    '/':
      begin
        FTokKind := ftkSlash;
        Inc(FPos);
      end;
    ',':
      begin
        FTokKind := ftkComma;
        Inc(FPos);
      end;
    '0'..'9':
      begin
        FTokKind := ftkNumber;
        LStart := FPos;
        var LHasDot := False;
        while (FPos <= Length(FText)) and
              (CharInSet(FText[FPos], ['0'..'9']) or ((FText[FPos] = '.') and not LHasDot)) do
        begin
          if FText[FPos] = '.' then
          begin
            LHasDot := True;
          end;

          Inc(FPos);
        end;

        FTokText := Copy(FText, LStart, FPos - LStart);
      end;
  else
    begin
      if not IsFilterIdentChar(FText[FPos]) then
      begin
        Fail(SRes(@SFilterExprUnexpectedChar, [FText[FPos]]));
      end;

      LStart := FPos;
      while (FPos <= Length(FText)) and IsFilterIdentChar(FText[FPos]) do
      begin
        Inc(FPos);
      end;

      FTokText := Copy(FText, LStart, FPos - LStart);
      if SameText(FTokText, 'AND') then
      begin
        FTokKind := ftkAnd;
      end
      else
      if SameText(FTokText, 'OR') then
      begin
        FTokKind := ftkOr;
      end
      else
      if SameText(FTokText, 'NOT') then
      begin
        FTokKind := ftkNot;
      end
      else
      if SameText(FTokText, 'LIKE') then
      begin
        FTokKind := ftkLike;
      end
      else
      if SameText(FTokText, 'IS') then
      begin
        FTokKind := ftkIs;
      end
      else
      if SameText(FTokText, 'NULL') then
      begin
        FTokKind := ftkNull;
      end
      else
      if SameText(FTokText, 'TRUE') then
      begin
        FTokKind := ftkTrue;
      end
      else
      if SameText(FTokText, 'FALSE') then
      begin
        FTokKind := ftkFalse;
      end
      else
      begin
        FTokKind := ftkIdent;
      end;
    end;
  end;
end;

function TFilterExpr.IsWord(const AWord: string): Boolean;
begin
  Result := (FTokKind = ftkIdent) and not FTokBracketed and SameText(FTokText, AWord);
end;

function TFilterExpr.RequireCondition(ANode: TDataSetFilterNode): TDataSetFilterNode;
begin
  if ANode.ValueClass <> vcCondition then
  begin
    Fail(SRes(@SFilterExprCompareOpExpected));
  end;

  Result := ANode;
end;

function TFilterExpr.RequireValue(ANode: TDataSetFilterNode): TDataSetFilterNode;
begin
  if ANode.ValueClass = vcCondition then
  begin
    Fail(SRes(@SFilterExprOperandExpected));
  end;

  Result := ANode;
end;

function TFilterExpr.MakePair(AKind: TDataSetFilterNodeKind; ALeft, ARight: TDataSetFilterNode): TDataSetFilterNode;
begin
  Result := NewNode(AKind);
  Result.Left := ALeft;
  Result.Right := ARight;
  Result.HasField := ALeft.HasField or ARight.HasField;
end;

function TFilterExpr.ParseOr: TDataSetFilterNode;
begin
  Result := ParseAnd;
  while FTokKind = ftkOr do
  begin
    RequireCondition(Result);
    NextToken;
    Result := MakePair(fnOr, Result, RequireCondition(ParseAnd));
  end;
end;

function TFilterExpr.ParseAnd: TDataSetFilterNode;
begin
  Result := ParseNot;
  while FTokKind = ftkAnd do
  begin
    RequireCondition(Result);
    NextToken;
    Result := MakePair(fnAnd, Result, RequireCondition(ParseNot));
  end;
end;

function TFilterExpr.ParseNot: TDataSetFilterNode;
begin
  if FTokKind = ftkNot then
  begin
    NextToken;
    var LChild := RequireCondition(ParseNot);
    Result := NewNode(fnNot);
    Result.Left := LChild;
    Exit;
  end;

  Result := ParseComparison;
end;

function TFilterExpr.ParseComparison: TDataSetFilterNode;
var
  LOp: TFilterCompareOp;
begin
  Result := ParseSum;
  if Result.ValueClass = vcCondition then
  begin
    Exit;
  end;

  var LLeft := Result;

  // IS [NOT] NULL
  if FTokKind = ftkIs then
  begin
    if not LLeft.HasField then
    begin
      Fail(SRes(@SFilterExprIsNullFieldOnly));
    end;

    NextToken;
    var LIsNot := FTokKind = ftkNot;
    if LIsNot then
    begin
      NextToken;
    end;

    if FTokKind <> ftkNull then
    begin
      Fail(SRes(@SFilterExprIsNotNullExpected));
    end;

    NextToken;
    Result := NewNode(fnIsNull);
    Result.FieldIdx := LLeft.FieldIdx;
    if LLeft.Kind <> fnField then
    begin
      Result.Left := LLeft;
    end;

    Result.Negate := LIsNot;
    Exit;
  end;

  // [NOT] LIKE · IN · BETWEEN
  var LNegate := FTokKind = ftkNot;
  if LNegate then
  begin
    NextToken;
    if (FTokKind <> ftkLike) and not IsWord('IN') and not IsWord('BETWEEN') then
    begin
      Fail(SRes(@SFilterExprLikeAfterNot));
    end;
  end;

  if FTokKind = ftkLike then
  begin
    if not LLeft.HasField or ((LLeft.Kind <> fnField) and (LLeft.ValueClass <> vcText)) then
    begin
      Fail(SRes(@SFilterExprLikeLeftField));
    end;

    if (LLeft.Kind = fnField) and (SchemaTypeClass(LLeft.FieldType) = tcDataSet) then
    begin
      Fail(SRes(@SFilterExprLikeNestedDataSet));
    end;

    NextToken;
    if FTokKind <> ftkString then
    begin
      Fail(SRes(@SFilterExprLikePatternString));
    end;

    Result := NewNode(fnLike);
    Result.FieldIdx := LLeft.FieldIdx;
    Result.FieldType := LLeft.FieldType;
    if LLeft.Kind <> fnField then
    begin
      Result.Left := LLeft;
    end;

    Result.Literal := FTokText;
    Result.Negate := LNegate;
    NextToken;
    Exit;
  end;

  if IsWord('IN') then
  begin
    NextToken;
    Exit(ParseInList(LLeft, LNegate));
  end;

  if IsWord('BETWEEN') then
  begin
    NextToken;
    var LLow := RequireValue(ParseSum);
    if FTokKind <> ftkAnd then
    begin
      Fail(SRes(@SFilterExprBetweenAndExpected));
    end;

    NextToken;
    var LHigh := RequireValue(ParseSum);
    Result := if LNegate then
        MakePair(fnOr, MakeCompare(fcLt, LLeft, LLow), MakeCompare(fcGt, LLeft, LHigh))
      else
        MakePair(fnAnd, MakeCompare(fcGe, LLeft, LLow), MakeCompare(fcLe, LLeft, LHigh));
    Exit;
  end;

  // 비교 연산자
  case FTokKind of
    ftkEq:
      LOp := fcEq;
    ftkNe:
      LOp := fcNe;
    ftkLt:
      LOp := fcLt;
    ftkLe:
      LOp := fcLe;
    ftkGt:
      LOp := fcGt;
    ftkGe:
      LOp := fcGe;
  else
    Exit;   // 값 — 조건이 와야 할 자리인지는 부른 쪽이 안다
  end;

  NextToken;
  Result := MakeCompare(LOp, LLeft, RequireValue(ParseSum));
end;

function TFilterExpr.ParseInList(AValue: TDataSetFilterNode; ANegate: Boolean): TDataSetFilterNode;
var
  LMatches: TArray<TDataSetFilterNode>;

  // 긴 목록도 얕은 나무가 되게 반씩 묶는다.
  function Join(AFirst, ALast: Integer): TDataSetFilterNode;
  begin
    if AFirst = ALast then
    begin
      Exit(LMatches[AFirst]);
    end;

    var LMiddle := (AFirst + ALast) div 2;
    Result := MakePair(if ANegate then fnAnd else fnOr, Join(AFirst, LMiddle), Join(LMiddle + 1, ALast));
  end;

begin
  if FTokKind <> ftkLParen then
  begin
    Fail(SRes(@SFilterExprListExpected));
  end;

  repeat
    NextToken;
    var LItem := RequireValue(ParseSum);
    if LItem.ValueClass = vcNull then
    begin
      Fail(SRes(@SFilterExprNullInList));
    end;

    LMatches := LMatches + [MakeCompare(if ANegate then fcNe else fcEq, AValue, LItem)];
  until FTokKind <> ftkComma;

  if FTokKind <> ftkRParen then
  begin
    Fail(SRes(@SFilterExprCloseParenExpected));
  end;

  NextToken;
  Result := Join(0, High(LMatches));
end;

function TFilterExpr.ParseSum: TDataSetFilterNode;
begin
  Result := ParseProduct;
  while FTokKind in [ftkPlus, ftkMinus] do
  begin
    var LKind := if FTokKind = ftkPlus then fnAdd else fnSubtract;
    RequireValue(Result);
    NextToken;
    Result := MakeArithmetic(LKind, Result, RequireValue(ParseProduct));
  end;
end;

function TFilterExpr.ParseProduct: TDataSetFilterNode;
begin
  Result := ParseUnary;
  while FTokKind in [ftkStar, ftkSlash] do
  begin
    var LKind := if FTokKind = ftkStar then fnMultiply else fnDivide;
    RequireValue(Result);
    NextToken;
    Result := MakeArithmetic(LKind, Result, RequireValue(ParseUnary));
  end;
end;

function TFilterExpr.ParseUnary: TDataSetFilterNode;
begin
  if not (FTokKind in [ftkPlus, ftkMinus]) then
  begin
    Exit(ParsePrimary);
  end;

  var LMinus := FTokKind = ftkMinus;
  NextToken;
  if FTokKind = ftkNumber then
  begin
    // 부호까지 한 수로 — 가장 작은 정수는 부호 없이 담기지 않는다.
    Result := NumberLiteral((if LMinus then '-' else '') + FTokText);
    NextToken;
    Exit;
  end;

  var LValue := RequireValue(ParseUnary);
  MatchClass(LValue, vcNumber);
  if not LMinus then
  begin
    Exit(LValue);
  end;

  Result := NewNode(fnNegate);
  Result.Left := LValue;
  Result.ValueClass := vcNumber;
  Result.HasField := LValue.HasField;
end;

function TFilterExpr.ParsePrimary: TDataSetFilterNode;
begin
  Result := nil;
  case FTokKind of
    ftkLParen:
      begin
        NextToken;
        Result := ParseOr;
        if FTokKind <> ftkRParen then
        begin
          Fail(SRes(@SFilterExprCloseParenExpected));
        end;
      end;
    ftkIdent:
      begin
        var LName := FTokText;
        var LBracketed := FTokBracketed;
        var LNamePos := FTokPos;
        NextToken;
        if (FTokKind = ftkLParen) and not LBracketed then
        begin
          Exit(ParseCall(LName));
        end;

        var LFieldIdx := if FIsDefault then -1 else FResolveField(LName);
        if LFieldIdx < 0 then
        begin
          for var LEach in CFilterFunctions do
          begin
            if SameText(LEach.Name, LName) and (LEach.MinArgs = 0) and not LBracketed then
            begin
              Exit(ParseCall(LName));
            end;
          end;

          FTokPos := LNamePos;
          if FIsDefault then
          begin
            Fail(SRes(@SDefaultExprNameUnknown, [LName]));
          end;

          Fail(SRes(@SFilterExprFieldNotFound, [LName]));
        end;

        if FTotaling and not FInTotal then
        begin
          FTokPos := LNamePos;
          Fail(SRes(@SFilterExprFieldOutsideTotal, [LName]));
        end;

        Exit(MakeField(LFieldIdx));
      end;
    ftkNumber:
      Result := NumberLiteral(FTokText);
    ftkString:
      begin
        Result := NewNode(fnLiteral);
        Result.ValueClass := vcText;
        Result.Literal := FTokText;
        Result.Value := TFilterValue.OfText(FTokText);
      end;
    ftkTrue, ftkFalse:
      begin
        Result := NewNode(fnLiteral);
        Result.ValueClass := vcBool;
        Result.Literal := FTokKind = ftkTrue;
        Result.Value := TFilterValue.OfBool(FTokKind = ftkTrue);
      end;
    ftkNull:
      begin
        Result := NewNode(fnLiteral);
        Result.ValueClass := vcNull;
      end;
  else
    Fail(SRes(@SFilterExprOperandExpected));
  end;

  NextToken;
end;

function TFilterExpr.MakeField(AFieldIdx: Integer): TDataSetFilterNode;
begin
  Result := NewNode(fnField);
  Result.FieldIdx := AFieldIdx;
  Result.FieldType := FFieldTypeOf(AFieldIdx);
  Result.HasField := True;
  case SchemaTypeClass(Result.FieldType) of
    tcInteger, tcFloat, tcCurrency, tcBcd:
      Result.ValueClass := vcNumber;
    tcString, tcMemo:
      Result.ValueClass := vcText;
    tcDateTime:
      Result.ValueClass := vcTime;
    tcBoolean:
      Result.ValueClass := vcBool;
  else
    Result.ValueClass := vcOther;
  end;
end;

function TFilterExpr.ParseTotal(AKind: TAggregateKind): TDataSetFilterNode;
begin
  if FInTotal then
  begin
    Fail(SRes(@SFilterExprTotalInTotal));
  end;

  NextToken;   // "("
  var LValue: TDataSetFilterNode := nil;
  if (AKind = akCount) and (FTokKind = ftkStar) then
  begin
    AKind := akCountAll;
    NextToken;
  end
  else
  begin
    FInTotal := True;
    LValue := RequireValue(ParseSum);
    FInTotal := False;
    if AKind in [akSum, akAvg] then
    begin
      MatchClass(LValue, vcNumber);
    end
    else
    if (AKind in [akMin, akMax]) and (LValue.ValueClass in [vcOther, vcNull]) then
    begin
      Fail(SRes(@SFilterExprTypeMismatch));
    end;
  end;

  if FTokKind <> ftkRParen then
  begin
    Fail(SRes(@SFilterExprCloseParenExpected));
  end;

  NextToken;
  Result := MakeTotal(AKind, LValue);
end;

function TFilterExpr.MakeTotal(AKind: TAggregateKind; AValue: TDataSetFilterNode): TDataSetFilterNode;
begin
  Result := NewNode(fnTotal);
  Result.Total := AKind;
  Result.Left := AValue;
  Result.TotalPlace := Length(FTotals);
  Result.HasField := True;
  Result.ValueClass := if AKind in [akMin, akMax] then AValue.ValueClass else vcNumber;
  FTotals := FTotals + [Result];
end;

function TFilterExpr.TotalArgument(APlace: Integer; AStore: TColumnStore; ARowIdx: Integer): TFilterValue;
begin
  var LValue := FTotals[APlace].Left;
  if FTotals[APlace].Total = akCount then
  begin
    // 비었는지만 본다 — BLOB 처럼 값으로 읽지 않는 필드도 센다
    if LValue.Kind = fnField then
    begin
      Exit(if AStore.IsNull(ARowIdx, LValue.FieldIdx) then TFilterValue.Empty else TFilterValue.OfWhole(1));
    end;
  end;

  Result := EvalValue(LValue, AStore, ARowIdx);
end;

function TFilterExpr.EvaluateTotal(const ATotals: TArray<TFilterValue>): TFilterValue;
begin
  FTotalValues := ATotals;
  Result := EvalValue(FRoot, nil, -1);
end;

function TFilterExpr.Divide(const ALeft, ARight: TFilterValue): TFilterValue;
begin
  Result := EvalArithmetic(fnDivide, ALeft, ARight);
end;

function TFilterExpr.TotalType: TTotalType;
begin
  Result := TypeOfNode(FRoot);
end;

{ 실수 필드가 하나라도 들면 실수, 나눗셈이나 금액이 들면 십진수, 그 밖에는 정수 }
function TFilterExpr.TypeOfNode(ANode: TDataSetFilterNode): TTotalType;
begin
  case ANode.ValueClass of
    vcText:
      Exit(ttText);
    vcTime:
      Exit(ttTime);
    vcBool:
      Exit(ttBool);
  end;

  Result := ttWhole;
  case ANode.Kind of
    fnField:
      case SchemaTypeClass(ANode.FieldType) of
        tcInteger:
          Result := ttWhole;
        tcCurrency, tcBcd:
          Result := ttExact;
      else
        Result := ttFloat;
      end;
    fnLiteral:
      case ANode.Value.Kind of
        fvFloat:
          Result := ttFloat;
        fvExact:
          Result := ttExact;
      end;
    fnTotal:
      if ANode.Left <> nil then
      begin
        if not (ANode.Total in [akCount, akCountAll]) then
        begin
          Result := TypeOfNode(ANode.Left);
        end;

        if (ANode.Total = akAvg) and (Result = ttWhole) then
        begin
          Result := ttExact;
        end;
      end;
    fnNegate:
      Result := TypeOfNode(ANode.Left);
    fnAdd, fnSubtract, fnMultiply, fnDivide:
      begin
        if ANode.Left.ValueClass = vcTime then
        begin
          Exit(ttFloat);   // 날짜 - 날짜 = 일수
        end;

        Result := TTotalType(Max(Ord(TypeOfNode(ANode.Left)), Ord(TypeOfNode(ANode.Right))));
        if (ANode.Kind = fnDivide) and (Result = ttWhole) then
        begin
          Result := ttExact;
        end;
      end;
  end;
end;

function TFilterExpr.NumberLiteral(const AText: string): TDataSetFilterNode;
begin
  var LText := AText.TrimRight(['.']);
  Result := NewNode(fnLiteral);
  Result.ValueClass := vcNumber;
  Result.LiteralText := LText;

  var LWhole: Int64;
  if TryStrToInt64(LText, LWhole) then
  begin
    Result.Literal := LWhole;
    Result.Value := TFilterValue.OfWhole(LWhole);
    Exit;
  end;

  // 소수 넷째 자리까지는 금액으로 — Double 로 읽으면 큰 금액이 틀어진다.
  var LDot := Pos('.', LText);
  var LAmount: Currency;
  if (LDot > 0) and (Length(LText) - LDot <= 4) and TryStrToCurr(LText, LAmount, TFormatSettings.Invariant) then
  begin
    Result.Literal := LAmount;
  end
  else
  begin
    Result.Literal := StrToFloat(LText, TFormatSettings.Invariant);
    Result.Rough := True;
  end;

  var LExact: TBcd;
  Result.Value := if TryStrToBcd(LText, LExact, TFormatSettings.Invariant) then
      TFilterValue.OfExact(LExact)
    else
      TFilterValue.OfFloat(Double(Result.Literal));
end;

function TFilterExpr.ParseCall(const AName: string): TDataSetFilterNode;
const
  CTotals: array[akSum..akMax] of string = ('SUM', 'COUNT', '', 'AVG', 'MIN', 'MAX');
begin
  if FTotaling and (FTokKind = ftkLParen) then
  begin
    for var LKind := Low(CTotals) to High(CTotals) do
    begin
      if SameText(CTotals[LKind], AName) then
      begin
        Exit(ParseTotal(LKind));
      end;
    end;
  end;

  var LFound := -1;
  for var I := 0 to High(CFilterFunctions) do
  begin
    // 거를 때마다 바뀌는 값은 필터에 쓸모가 없다
    if SameText(CFilterFunctions[I].Name, AName) and (FIsDefault or (CFilterFunctions[I].Func <> ffNewGuid)) then
    begin
      LFound := I;
    end;
  end;

  if LFound < 0 then
  begin
    Fail(SRes(@SFilterExprUnknownFunction, [AName]));
  end;

  Result := NewNode(fnCall);
  Result.Func := CFilterFunctions[LFound].Func;
  Result.ValueClass := CFilterFunctions[LFound].ResultClass;
  if FTokKind = ftkLParen then
  begin
    NextToken;
    while FTokKind <> ftkRParen do
    begin
      var LArg := RequireValue(ParseSum);
      MatchClass(LArg, if Length(Result.Args) = 0 then CFilterFunctions[LFound].ArgClass else vcNumber);
      Result.Args := Result.Args + [LArg];
      Result.HasField := Result.HasField or LArg.HasField;
      if FTokKind = ftkComma then
      begin
        NextToken;
        if FTokKind = ftkRParen then
        begin
          Fail(SRes(@SFilterExprOperandExpected));
        end;
      end
      else
      if FTokKind <> ftkRParen then
      begin
        Fail(SRes(@SFilterExprCloseParenExpected));
      end;
    end;

    NextToken;
  end;

  if (Length(Result.Args) < CFilterFunctions[LFound].MinArgs) or (Length(Result.Args) > CFilterFunctions[LFound].MaxArgs) then
  begin
    Fail(SRes(@SFilterExprArgumentCount, [CFilterFunctions[LFound].Name]));
  end;
end;

procedure TFilterExpr.MatchClass(ANode: TDataSetFilterNode; AClass: TFilterValueClass);
begin
  if ANode.ValueClass = AClass then
  begin
    Exit;
  end;

  if (ANode.Kind = fnLiteral) and (ANode.ValueClass = vcText) then
  begin
    if AClass = vcNumber then
    begin
      var LExact: TBcd;
      if not TryStrToBcd(Trim(ANode.Value.Text), LExact, TFormatSettings.Invariant) then
      begin
        Fail(SRes(@SFilterExprNotNumber, [ANode.Value.Text]));
      end;

      ANode.Value := TFilterValue.OfExact(LExact);
      ANode.ValueClass := vcNumber;
      Exit;
    end;

    if AClass = vcTime then
    begin
      try
        ANode.Value := TFilterValue.OfTime(VarToDateTime(ANode.Literal));
      except
        on E: Exception do
        begin
          if not ((E is EVariantError) or (E is EConvertError)) then
          begin
            raise;
          end;

          Fail(SRes(@SFilterExprNotDate, [ANode.Value.Text]));
        end;
      end;

      ANode.ValueClass := vcTime;
      Exit;
    end;
  end;

  // SQL 의 논리값 0, 1
  if FIsCheck and (AClass = vcBool) and (ANode.Kind = fnLiteral) and (ANode.Value.Kind = fvWhole) and
     (ANode.Value.Whole in [0, 1]) then
  begin
    ANode.Value := TFilterValue.OfBool(ANode.Value.Whole = 1);
    ANode.ValueClass := vcBool;
    Exit;
  end;

  Fail(SRes(@SFilterExprTypeMismatch));
end;

function TFilterExpr.MakeArithmetic(AKind: TDataSetFilterNodeKind; ALeft, ARight: TDataSetFilterNode): TDataSetFilterNode;
begin
  var LClass := vcNumber;
  if (AKind = fnAdd) and (ALeft.ValueClass = vcText) and (ARight.ValueClass = vcText) then
  begin
    LClass := vcText;   // 잇기
  end
  else
  if (AKind in [fnAdd, fnSubtract]) and (ALeft.ValueClass = vcTime) then
  begin
    // 날짜 ± 일수, 날짜 - 날짜 = 일수
    if (AKind = fnSubtract) and (ARight.ValueClass <> vcNumber) then
    begin
      MatchClass(ARight, vcTime);
    end
    else
    begin
      MatchClass(ARight, vcNumber);
      LClass := vcTime;
    end;
  end
  else
  if (AKind = fnAdd) and (ARight.ValueClass = vcTime) then
  begin
    MatchClass(ALeft, vcNumber);
    LClass := vcTime;
  end
  else
  begin
    MatchClass(ALeft, vcNumber);
    MatchClass(ARight, vcNumber);
  end;

  Result := MakePair(AKind, ALeft, ARight);
  Result.ValueClass := LClass;
end;

function TFilterExpr.MakeCompare(AOp: TFilterCompareOp; ALeft, ARight: TDataSetFilterNode): TDataSetFilterNode;
begin
  if not ALeft.HasField and not ARight.HasField then
  begin
    Fail(SRes(@SFilterExprCompareNeedsField));
  end;

  for var LSide in [ALeft, ARight] do
  begin
    if (LSide.Kind = fnField) and (SchemaTypeClass(LSide.FieldType) = tcDataSet) then
    begin
      Fail(SRes(@SFilterExprCompareNestedDataSet));
    end;
  end;

  // "리터럴 op 식" → "식 op' 리터럴" (부등호 방향 반전)
  if ALeft.Kind = fnLiteral then
  begin
    var LSwap := ALeft;
    ALeft := ARight;
    ARight := LSwap;
    case AOp of
      fcLt:
        AOp := fcGt;
      fcLe:
        AOp := fcGe;
      fcGt:
        AOp := fcLt;
      fcGe:
        AOp := fcLe;
    end;
  end;

  // 필드와 리터럴 — 컬럼을 직접 읽는 빠른 길. 리터럴이 정확히 담기지 않는 수면 아래에서 십진수로 견준다.
  //   주의: 이 길은 타입이 맞지 않는 리터럴을 조용히 "맞지 않음"으로 본다. 지켜야 할 조건에서는 오류여야 한다.
  if not FIsCheck and (ALeft.Kind = fnField) and (ARight.Kind = fnLiteral) and
     not (ARight.Rough and (SchemaTypeClass(ALeft.FieldType) in [tcInteger, tcCurrency, tcBcd])) then
  begin
    Result := NewNode(fnCompare);
    Result.FieldIdx := ALeft.FieldIdx;
    Result.FieldType := ALeft.FieldType;
    Result.CompareOp := AOp;
    Result.Literal := ARight.Literal;
    Result.LiteralText := ARight.LiteralText;
    Exit;
  end;

  // = NULL, <> NULL 은 IS [NOT] NULL
  if (ARight.ValueClass = vcNull) and (AOp in [fcEq, fcNe]) then
  begin
    Result := NewNode(fnIsNull);
    Result.Left := ALeft;
    Result.Negate := AOp = fcNe;
    Exit;
  end;

  if ARight.ValueClass <> ALeft.ValueClass then
  begin
    if ARight.Kind = fnLiteral then
    begin
      MatchClass(ARight, ALeft.ValueClass);
    end
    else
    begin
      MatchClass(ALeft, ARight.ValueClass);
    end;
  end
  else
  if ALeft.ValueClass = vcOther then
  begin
    Fail(SRes(@SFilterExprTypeMismatch));
  end;

  Result := MakePair(fnCompareValues, ALeft, ARight);
  Result.CompareOp := AOp;
end;

function TFilterExpr.CompileCompareValues(ANode: TDataSetFilterNode): TFilterEvalFn;
begin
  var LLeft := ANode.Left;
  var LRight := ANode.Right;
  var LOp := ANode.CompareOp;
  var LCaseInsensitive := foCaseInsensitive in FOptions;

  // 'abc*' 는 앞부분이 같으면 같은 것으로 — 필드와 리터럴의 비교와 같은 규칙
  var LStem := '';
  var LIsPrefix := (LRight.Kind = fnLiteral) and (LRight.ValueClass = vcText) and (LOp in [fcEq, fcNe]) and
    not (foNoPartialCompare in FOptions) and LRight.Value.Text.EndsWith('*');
  if LIsPrefix then
  begin
    LStem := Copy(LRight.Value.Text, 1, Length(LRight.Value.Text) - 1);
  end;

  Result :=
    function(AStore: TColumnStore; ARowIdx: Integer): Boolean
    begin
      var LLeftValue := EvalValue(LLeft, AStore, ARowIdx);
      if LLeftValue.Kind = fvNull then
      begin
        Exit(False);
      end;

      if LIsPrefix then
      begin
        var LHit := if LCaseInsensitive then StartsText(LStem, LLeftValue.Text) else StartsStr(LStem, LLeftValue.Text);
        Exit(LHit = (LOp = fcEq));
      end;

      var LRightValue := EvalValue(LRight, AStore, ARowIdx);
      Result := (LRightValue.Kind <> fvNull) and
        CompareMatches(LOp, CompareFilterValues(LLeftValue, LRightValue, LCaseInsensitive));
    end;
end;

function TFilterExpr.EvalValue(ANode: TDataSetFilterNode; AStore: TColumnStore; ARowIdx: Integer): TFilterValue;
begin
  case ANode.Kind of
    fnLiteral:
      Result := ANode.Value;
    fnField:
      begin
        var LFieldIdx := ANode.FieldIdx;
        Result := TFilterValue.Empty;
        if (LFieldIdx >= AStore.ColumnCount) or AStore.IsNull(ARowIdx, LFieldIdx) then
        begin
          Exit;
        end;

        case SchemaTypeClass(ANode.FieldType) of
          tcInteger:
            Result := TFilterValue.OfWhole(AStore.GetInt(ARowIdx, LFieldIdx));
          tcCurrency:
            Result := TFilterValue.OfAmount(AStore.GetCurrency(ARowIdx, LFieldIdx));
          tcFloat:
            begin
              var LAmount: Currency;
              Result := if AStore.TryGetExactAmount(ARowIdx, LFieldIdx, LAmount) then
                  TFilterValue.OfAmount(LAmount)
                else
                  TFilterValue.OfFloat(AStore.GetFloat(ARowIdx, LFieldIdx));
            end;
          tcBcd:
            begin
              var LExact: TBcd;
              if TryStrToBcd(AStore.GetStr(ARowIdx, LFieldIdx), LExact, TFormatSettings.Invariant) then
              begin
                Result := TFilterValue.OfExact(LExact);
              end;
            end;
          tcDateTime:
            Result := TFilterValue.OfTime(AStore.GetFloat(ARowIdx, LFieldIdx));
          tcBoolean:
            Result := TFilterValue.OfBool(AStore.GetBool(ARowIdx, LFieldIdx));
          tcString, tcMemo:
            Result := TFilterValue.OfText(AStore.GetStr(ARowIdx, LFieldIdx));
        end;
      end;
    fnNegate:
      Result := EvalArithmetic(fnSubtract, TFilterValue.OfWhole(0), EvalValue(ANode.Left, AStore, ARowIdx));
    fnAdd, fnSubtract, fnMultiply, fnDivide:
      Result := EvalArithmetic(ANode.Kind, EvalValue(ANode.Left, AStore, ARowIdx), EvalValue(ANode.Right, AStore, ARowIdx));
    fnCall:
      Result := EvalCall(ANode, AStore, ARowIdx);
    fnTotal:
      Result := FTotalValues[ANode.TotalPlace];
  else
    Result := TFilterValue.Empty;
  end;
end;

function TFilterExpr.EvalArithmetic(AKind: TDataSetFilterNodeKind; const ALeft, ARight: TFilterValue): TFilterValue;

  function Within(AValue, ALimit: Int64): Boolean;
  begin
    Result := (AValue > -ALimit) and (AValue < ALimit);
  end;

begin
  if (ALeft.Kind = fvNull) or (ARight.Kind = fvNull) then
  begin
    Exit(TFilterValue.Empty);
  end;

  if ALeft.Kind = fvText then
  begin
    Exit(TFilterValue.OfText(ALeft.Text + ARight.Text));
  end;

  if (ALeft.Kind = fvTime) or (ARight.Kind = fvTime) then
  begin
    if AKind = fnAdd then
    begin
      Exit(TFilterValue.OfTime(ALeft.ToFloat + ARight.ToFloat));
    end;

    var LDifference := ALeft.ToFloat - ARight.ToFloat;
    Exit(if ARight.Kind = fvTime then TFilterValue.OfFloat(LDifference) else TFilterValue.OfTime(LDifference));
  end;

  if (ALeft.Kind = fvWhole) and (ARight.Kind = fvWhole) then
  begin
    // 넘칠 수 있는 큰 수는 아래에서 십진수로
    case AKind of
      fnAdd:
        if Within(ALeft.Whole, Int64(1) shl 62) and Within(ARight.Whole, Int64(1) shl 62) then
        begin
          Exit(TFilterValue.OfWhole(ALeft.Whole + ARight.Whole));
        end;
      fnSubtract:
        if Within(ALeft.Whole, Int64(1) shl 62) and Within(ARight.Whole, Int64(1) shl 62) then
        begin
          Exit(TFilterValue.OfWhole(ALeft.Whole - ARight.Whole));
        end;
      fnMultiply:
        if Within(ALeft.Whole, Int64(1) shl 31) and Within(ARight.Whole, Int64(1) shl 31) then
        begin
          Exit(TFilterValue.OfWhole(ALeft.Whole * ARight.Whole));
        end;
    end;
  end;

  if (AKind = fnDivide) and (ARight.ToFloat = 0) then
  begin
    Exit(TFilterValue.Empty);
  end;

  if (ALeft.Kind <> fvFloat) and (ARight.Kind <> fvFloat) then
  begin
    var LExact: TBcd;
    try
      case AKind of
        fnAdd:
          BcdAdd(ALeft.ToExact, ARight.ToExact, LExact);
        fnSubtract:
          BcdSubtract(ALeft.ToExact, ARight.ToExact, LExact);
        fnMultiply:
          BcdMultiply(ALeft.ToExact, ARight.ToExact, LExact);
      else
        BcdDivide(ALeft.ToExact, ARight.ToExact, LExact);
      end;

      Exit(TFilterValue.OfExact(LExact));
    except
      on EBcdException do;   // 자릿수가 넘친다 — 실수로
    end;
  end;

  var LFloat: Double;
  case AKind of
    fnAdd:
      LFloat := ALeft.ToFloat + ARight.ToFloat;
    fnSubtract:
      LFloat := ALeft.ToFloat - ARight.ToFloat;
    fnMultiply:
      LFloat := ALeft.ToFloat * ARight.ToFloat;
  else
    LFloat := ALeft.ToFloat / ARight.ToFloat;
  end;

  Result := TFilterValue.OfFloat(LFloat);
end;

function TFilterExpr.EvalCall(ANode: TDataSetFilterNode; AStore: TColumnStore; ARowIdx: Integer): TFilterValue;
begin
  if ANode.Args = nil then
  begin
    case ANode.Func of
      ffDate:
        Result := TFilterValue.OfTime(DateOf(FNow));
      ffTime:
        Result := TFilterValue.OfTime(TimeOf(FNow));
      ffNewGuid:
        Result := TFilterValue.OfText(TGUID.NewGuid.ToString);
    else
      Result := TFilterValue.OfTime(FNow);
    end;

    Exit;
  end;

  var LArg := EvalValue(ANode.Args[0], AStore, ARowIdx);
  if LArg.Kind = fvNull then
  begin
    Exit(LArg);
  end;

  var LTime := TDateTime(LArg.Float);
  case ANode.Func of
    ffUpper:
      Result := TFilterValue.OfText(AnsiUpperCase(LArg.Text));
    ffLower:
      Result := TFilterValue.OfText(AnsiLowerCase(LArg.Text));
    ffTrim:
      Result := TFilterValue.OfText(Trim(LArg.Text));
    ffTrimLeft:
      Result := TFilterValue.OfText(TrimLeft(LArg.Text));
    ffTrimRight:
      Result := TFilterValue.OfText(TrimRight(LArg.Text));
    ffSubstring:
      begin
        var LCount := Length(LArg.Text);
        var LStart := EvalValue(ANode.Args[1], AStore, ARowIdx);
        if LStart.Kind = fvNull then
        begin
          Exit(LStart);
        end;

        if Length(ANode.Args) > 2 then
        begin
          var LWanted := EvalValue(ANode.Args[2], AStore, ARowIdx);
          if LWanted.Kind = fvNull then
          begin
            Exit(LWanted);
          end;

          LCount := Trunc(EnsureRange(LWanted.ToFloat, 0, LCount));
        end;

        Result := TFilterValue.OfText(Copy(LArg.Text, Trunc(EnsureRange(LStart.ToFloat, 1, Length(LArg.Text) + 1.0)), LCount));
      end;
    ffLength:
      Result := TFilterValue.OfWhole(Length(LArg.Text));
    ffYear:
      Result := TFilterValue.OfWhole(YearOf(LTime));
    ffMonth:
      Result := TFilterValue.OfWhole(MonthOf(LTime));
    ffDay:
      Result := TFilterValue.OfWhole(DayOf(LTime));
    ffHour:
      Result := TFilterValue.OfWhole(HourOf(LTime));
    ffMinute:
      Result := TFilterValue.OfWhole(MinuteOf(LTime));
    ffSecond:
      Result := TFilterValue.OfWhole(SecondOf(LTime));
    ffDate:
      Result := TFilterValue.OfTime(DateOf(LTime));
  else
    Result := TFilterValue.OfTime(TimeOf(LTime));   // ffTime
  end;
end;

function TFilterExpr.Evaluate(AStore: TColumnStore; ARawRowIdx: Integer): Boolean;
begin
  if not Assigned(FEvalFn) then
  begin
    Exit(True);
  end;

  Result := FEvalFn(AStore, ARawRowIdx);
end;

type
  TDataSetAccess = class(TDataSet);

procedure FillWithoutValidation(ADataSet: TDataSet; const AWork: TProc);
begin
  var LFields: TArray<TField> := nil;
  var LEvents: TArray<TFieldNotifyEvent> := nil;
  for var I := 0 to ADataSet.FieldCount - 1 do
  begin
    if Assigned(ADataSet.Fields[I].OnValidate) then
    begin
      LFields := LFields + [ADataSet.Fields[I]];
      LEvents := LEvents + [ADataSet.Fields[I].OnValidate];
      ADataSet.Fields[I].OnValidate := nil;
    end;
  end;

  var LTarget := TDataSetAccess(ADataSet);
  LTarget.ConstraintsOff := LTarget.ConstraintsOff + 1;
  try
    AWork();
  finally
    LTarget.ConstraintsOff := LTarget.ConstraintsOff - 1;
    for var I := 0 to High(LFields) do
    begin
      LFields[I].OnValidate := LEvents[I];
    end;
  end;
end;

procedure AssignDefaultExpressions(ADataSet: TDataSet);
begin
  // 주의: 마스터 키처럼 이미 든 값은 두고, 빈 필드에만 넣는다.
  for var I := 0 to ADataSet.FieldCount - 1 do
  begin
    var LField := ADataSet.Fields[I];
    if (LField.FieldKind <> fkData) or (Trim(LField.DefaultExpression) = '') or not LField.IsNull then
    begin
      Continue;
    end;

    var LOnChange := LField.OnChange;
    var LOnValidate := LField.OnValidate;
    LField.OnChange := nil;
    LField.OnValidate := nil;
    var LTarget := TDataSetAccess(ADataSet);
    LTarget.ConstraintsOff := LTarget.ConstraintsOff + 1;
    try
      try
        var LExpr := autofree TFilterExpr.CreateDefault(LField.DefaultExpression);
        LExpr.AssignTo(LField);
      except
        on E: Exception do
        begin
          raise EDatabaseError.Create(SRes(@SDefaultExpressionError, [LField.FieldName, LField.DefaultExpression, E.Message]));
        end;
      end;
    finally
      LTarget.ConstraintsOff := LTarget.ConstraintsOff - 1;
      LField.OnChange := LOnChange;
      LField.OnValidate := LOnValidate;
    end;
  end;
end;

{ 저장소의 셀이 갖는 모양으로 }
function CellOfField(AField: TField): Variant;
begin
  if AField.IsNull then
  begin
    Exit(Null);
  end;

  case SchemaTypeClass(AField.DataType) of
    tcInteger:
      Result := AField.AsLargeInt;
    tcCurrency:
      Result := AField.AsCurrency;
    tcFloat:
      begin
        var LAmount: Currency;
        if TDataSetAccess(AField.DataSet).GetFieldCurrency(AField, LAmount) then
          Result := LAmount
        else
          Result := AField.AsFloat;
      end;
    tcBcd:
      Result := BcdToStr(AField.AsBCD, TFormatSettings.Invariant);
    tcDateTime:
      Result := AField.AsDateTime;
    tcBoolean:
      Result := AField.AsBoolean;
    tcString, tcMemo:
      Result := AField.AsString;
  else
    Result := '?';   // 비었는지만 본다
  end;
end;

{ AField 가 nil 이면 레코드의 조건 }
procedure RunCheck(ADataSet: TDataSet; AField: TField; const AText, AMessage: string);
begin
  var LUsed: TArray<TField> := nil;
  var LAlias := '';
  var LHasOwnName := False;
  var LIsBroken := False;
  try
    var LExpr := autofree TFilterExpr.CreateCheck(AText,
      function(AName: string): Integer
      begin
        var LField := ADataSet.FindField(AName);
        if LField <> nil then
        begin
          LHasOwnName := LHasOwnName or (LField = AField);
        end
        else
        begin
          // 필드의 조건에서 모르는 이름 하나는 그 필드의 값이다. NOW 같은 것은 함수로 남긴다
          for var LEach in CFilterFunctions do
          begin
            if (LEach.MinArgs = 0) and SameText(LEach.Name, AName) then
            begin
              Exit(-1);
            end;
          end;

          if (AField = nil) or (LAlias <> '') and not SameText(LAlias, AName) then
          begin
            Exit(-1);
          end;

          LAlias := AName;
          LField := AField;
        end;

        for var I := 0 to High(LUsed) do
        begin
          if LUsed[I] = LField then
          begin
            Exit(I);
          end;
        end;

        LUsed := LUsed + [LField];
        Result := High(LUsed);
      end,
      function(AIndex: Integer): TFieldType
      begin
        Result := LUsed[AIndex].DataType;
      end);

    // 제 이름을 쓰면서 모르는 이름도 쓴 식은 다른 필드의 이름을 잘못 적은 것이다
    if LHasOwnName and (LAlias <> '') then
    begin
      raise EDatabaseError.Create(SRes(@SFilterExprFieldNotFound, [LAlias]));
    end;

    var LSchema: TArray<TMemoryFieldDef> := nil;
    var LRow: TMemoryRow := nil;
    for var LField in LUsed do
    begin
      var LIsText := not (SchemaTypeClass(LField.DataType) in [tcBlob, tcDataSet, tcUnsupported]);
      LSchema := LSchema + [TMemoryFieldDef.Make('F' + Length(LSchema).ToString, if LIsText then LField.DataType else ftWideString, 0)];
      LRow := LRow + [CellOfField(LField)];
    end;

    var LStore := autofree TColumnStore.Create;
    LStore.Rebuild(LSchema);
    LStore.AppendRow(LRow);
    LIsBroken := LExpr.Evaluate(LStore, 0);
  except
    on E: Exception do
    begin
      var LName := if AField <> nil then AField.FieldName else if ADataSet.Name <> '' then ADataSet.Name else ADataSet.ClassName;
      raise EDatabaseError.Create(SRes(@SConstraintExpressionError, [LName, AText, E.Message]));
    end;
  end;

  if LIsBroken then
  begin
    raise EDatabaseError.Create(if AMessage <> '' then AMessage
      else if AField <> nil then SRes(@SConstraintFieldFailed, [AField.DisplayName, AText])
      else SRes(@SConstraintRowFailed, [AText]));
  end;
end;

procedure CheckFieldConstraint(AField: TField);
begin
  if (AField.CustomConstraint.Trim <> '') and (TDataSetAccess(AField.DataSet).ConstraintsOff = 0) then
  begin
    RunCheck(AField.DataSet, AField, AField.CustomConstraint, AField.ConstraintErrorMessage);
  end;
end;

procedure CheckRowConstraints(ADataSet: TDataSet);
begin
  if TDataSetAccess(ADataSet).ConstraintsOff > 0 then
  begin
    Exit;
  end;

  for var I := 0 to ADataSet.FieldCount - 1 do
  begin
    CheckFieldConstraint(ADataSet.Fields[I]);
  end;

  var LConstraints := TDataSetAccess(ADataSet).Constraints;
  for var I := 0 to LConstraints.Count - 1 do
  begin
    if LConstraints[I].CustomConstraint.Trim <> '' then
    begin
      RunCheck(ADataSet, nil, LConstraints[I].CustomConstraint, LConstraints[I].ErrorMessage);
    end;
  end;
end;
{$ENDREGION}

{$REGION 'TMemoryFieldDef'}
class function TMemoryFieldDef.Make(const AName: string;
  ADataType: TFieldType; ASize: Integer): TMemoryFieldDef;
begin
  Result.Name := AName;
  Result.Description := '';
  Result.Precision := 0;
  Result.DataType := ADataType;
  Result.Size := ASize;
end;
{$ENDREGION}

{$REGION 'TAggregateItem'}

type
  { Int64 의 합 — 위아래 32비트를 따로 더해 넘치지 않고, 더한 것을 빼면 그대로 돌아온다 }
  TWideSum = record
    High: Int64;
    Low: Int64;
    procedure Add(AValue: Int64; ADirection: Integer); inline;
    function  IsZero: Boolean;
    function  ToDecimal: TDecimal;
  end;

  { SUM·COUNT·AVG·MIN·MAX 하나가 한 그룹에서 센 것 }
  TRunningTotal = record
    Rows: Integer;           // 센 값의 수(NULL 은 빠진다)
    Whole: TWideSum;         // 정수의 합
    Amount: TWideSum;        // 소수 넷째 자리까지인 수의 합(1/10000)
    Big: TDecimal;           // 위 둘에 담기지 않는 수의 합
    BigCount: Integer;
    Rough: Double;           // 십진수로도 담기지 않는 실수의 합 — 빼면 틀어지므로 빠질 때 다시 센다
    RoughCount: Integer;
    Extreme: TFilterValue;   // 가장 작거나 큰 값
    ExtremeCount: Integer;   // 그 값을 가진 행 수
    procedure Accumulate(const AValue: TFilterValue; ADirection: Integer);
    { 금액·십진 필드의 평균. 나눗셈은 끝없이 이어지므로 유효 숫자 15자리까지, 합의 소수가 더 길면 그 자리까지 }
    function  ExactAverage: TFilterValue;
    function  Sum: TFilterValue;
  end;

  TGroupTotal = class
    Rows: Integer;                        // NULL 까지 센 행 수
    Totals: TArray<TRunningTotal>;
    Stale: Boolean;                       // 다시 세야 한다 — 가장 큰 값이 빠졌거나, 정확히 뺄 수 없는 실수가 빠졌다
  end;

  { 집계 항목 하나 — 그룹마다의 합을 갖고, 행 하나가 바뀌면 그 행만 빼고 더한다 }
  TAggregateTotals = class
  strict private
    FExpr: TFilterExpr;
    FGroups: TObjectDictionary<string, TGroupTotal>;
    FLastGroup: TGroupTotal;              // 앞 행의 그룹 — 정렬된 행은 대개 같은 그룹이다
    FLastKey: string;
    FFieldClass: TTypeClass;              // 필드 하나를 셀 때 그 필드의 갈래
    FFieldKind: TAggregateKind;
    FOfField: Boolean;
    function  FindGroup(const AKey: string): TGroupTotal;
    function  ToVariant(const AValue: TFilterValue): Variant;
  public
    Level: Integer;
    constructor Create(AExpr: TFilterExpr);
    constructor CreateForField(AExpr: TFilterExpr; AKind: TAggregateKind; AFieldClass: TTypeClass);
    destructor Destroy; override;
    { ADirection — 1 더하기, -1 빼기 }
    procedure Count(AStore: TColumnStore; ARow: Integer; const AKey: string; ADirection: Integer);
    procedure ForgetGroup(const AKey: string);
    function  IsStale(const AKey: string): Boolean;
    function  ValueOf(const AKey: string): Variant;
    function  DataType: TFieldType;
  end;

procedure TWideSum.Add(AValue: Int64; ADirection: Integer);
begin
  var LLow := AValue and Int64($FFFFFFFF);
  Inc(Low, LLow * ADirection);
  Inc(High, ((AValue - LLow) div Int64($100000000)) * ADirection);
end;

function TWideSum.IsZero: Boolean;
begin
  Result := (High = 0) and (Low = 0);
end;

function TWideSum.ToDecimal: TDecimal;
begin
  if (Abs(High) < Int64(1) shl 29) and (Low < Int64(1) shl 61) then
  begin
    Result := High * Int64($100000000) + Low;
  end
  else
  begin
    Result := TDecimal(High) * TDecimal(Int64($100000000)) + TDecimal(Low);
  end;
end;

procedure TRunningTotal.Accumulate(const AValue: TFilterValue; ADirection: Integer);

  procedure AddBig(const ATerm: TDecimal);
  begin
    Big := if ADirection > 0 then Big + ATerm else Big - ATerm;
    Inc(BigCount, ADirection);
    if BigCount = 0 then
    begin
      Big := TDecimal.Zero;
    end;
  end;

  procedure AddRough(const ATerm: Double);
  begin
    if ADirection > 0 then
    begin
      Rough := Rough + ATerm;
    end;

    Inc(RoughCount, ADirection);
  end;

begin
  case AValue.Kind of
    fvWhole, fvBool:
      Whole.Add(AValue.Whole, ADirection);
    fvExact:
      begin
        var LAmount: Currency;
        if BcdToCurr(AValue.Exact, LAmount) and (BcdCompare(CurrToBcd(LAmount), AValue.Exact) = 0) then
        begin
          Amount.Add(PInt64(@LAmount)^, ADirection);
        end
        else
        begin
          AddBig(BcdToDecimal(AValue.Exact));
        end;
      end;
    fvFloat, fvTime:
      if IsNan(AValue.Float) or IsInfinite(AValue.Float) or (Abs(AValue.Float) > 1E30) or
         (Abs(AValue.Float) < 1E-30) and (AValue.Float <> 0) then
      begin
        AddRough(AValue.Float);
      end
      else
      begin
        // 15자리 십진수 — 0.1 을 열 번 더하면 1 이고, 뺀 뒤에도 정확하다
        AddBig(TDecimal.FromDouble(AValue.Float));
      end;
  end;
end;

function TRunningTotal.ExactAverage: TFilterValue;
begin
  var LTotal := Sum;
  if LTotal.Kind = fvFloat then
  begin
    Exit(TFilterValue.OfFloat(LTotal.Float / Rows));
  end;

  var LSum := BcdToDecimal(LTotal.ToExact);
  var LAverage := LSum / TDecimal(Rows);
  Result := TFilterValue.OfExact(DecimalToBcd(LAverage.Round(Max(LSum.Decimals, 15 - LAverage.IntegerDigits))));
end;

function TRunningTotal.Sum: TFilterValue;
begin
  var LSum := Whole.ToDecimal;
  var LWhole: Int64;
  if (BigCount = 0) and (RoughCount = 0) and Amount.IsZero and LSum.TryToInt64(LWhole) then
  begin
    Exit(TFilterValue.OfWhole(LWhole));
  end;

  LSum := LSum + Big + Amount.ToDecimal * TDecimal(Currency(0.0001));
  if RoughCount > 0 then
  begin
    Result := Default(TFilterValue);
    Result.Kind := fvFloat;
    Result.Float := Rough + LSum.ToDouble;
    Exit;
  end;

  try
    Result := TFilterValue.OfExact(DecimalToBcd(LSum));
  except
    on EBcdException do   // 64자리를 넘는다
      Result := TFilterValue.OfFloat(LSum.ToDouble);
  end;
end;

constructor TAggregateTotals.Create(AExpr: TFilterExpr);
begin
  inherited Create;
  FExpr := AExpr;
  FGroups := TObjectDictionary<string, TGroupTotal>.Create([doOwnsValues]);
end;

constructor TAggregateTotals.CreateForField(AExpr: TFilterExpr; AKind: TAggregateKind; AFieldClass: TTypeClass);
begin
  Create(AExpr);
  FOfField := True;
  FFieldKind := AKind;
  FFieldClass := AFieldClass;
end;

destructor TAggregateTotals.Destroy;
begin
  FGroups.Free;
  FExpr.Free;
  inherited;
end;

function TAggregateTotals.FindGroup(const AKey: string): TGroupTotal;
begin
  if (FLastGroup <> nil) and (FLastKey = AKey) then
  begin
    Exit(FLastGroup);
  end;

  if not FGroups.TryGetValue(AKey, Result) then
  begin
    Exit(nil);
  end;

  FLastGroup := Result;
  FLastKey := AKey;
end;

procedure TAggregateTotals.ForgetGroup(const AKey: string);
begin
  FLastGroup := nil;
  FGroups.Remove(AKey);
end;

procedure TAggregateTotals.Count(AStore: TColumnStore; ARow: Integer; const AKey: string; ADirection: Integer);
begin
  var LGroup := FindGroup(AKey);
  if LGroup = nil then
  begin
    if ADirection < 0 then
    begin
      Exit;
    end;

    LGroup := TGroupTotal.Create;
    SetLength(LGroup.Totals, Length(FExpr.Totals));
    FGroups.Add(AKey, LGroup);
    FLastGroup := LGroup;
    FLastKey := AKey;
  end;

  Inc(LGroup.Rows, ADirection);
  if LGroup.Rows <= 0 then
  begin
    ForgetGroup(AKey);
    Exit;
  end;

  if LGroup.Stale then
  begin
    Exit;   // 읽을 때 처음부터 센다
  end;

  for var I := 0 to High(LGroup.Totals) do
  begin
    var LKind := FExpr.Totals[I].Total;
    if LKind = akCountAll then
    begin
      Continue;
    end;

    // 정수나 금액 필드 하나의 합 — 값을 만들지 않고 저장된 수를 그대로 더한다
    if LKind in [akSum, akAvg] then
    begin
      var LArgument := FExpr.Totals[I].Left;
      if LArgument.Kind = fnField then
      begin
        var LClass := SchemaTypeClass(LArgument.FieldType);
        if LClass in [tcInteger, tcCurrency] then
        begin
          if not AStore.IsNull(ARow, LArgument.FieldIdx) then
          begin
            Inc(LGroup.Totals[I].Rows, ADirection);
            if LClass = tcInteger then
            begin
              LGroup.Totals[I].Whole.Add(AStore.GetInt(ARow, LArgument.FieldIdx), ADirection);
            end
            else
            begin
              var LAmount := AStore.GetCurrency(ARow, LArgument.FieldIdx);
              LGroup.Totals[I].Amount.Add(PInt64(@LAmount)^, ADirection);
            end;
          end;

          Continue;
        end;
      end;
    end;

    var LValue := FExpr.TotalArgument(I, AStore, ARow);
    if LValue.Kind = fvNull then
    begin
      Continue;
    end;

    Inc(LGroup.Totals[I].Rows, ADirection);
    case LKind of
      akSum, akAvg:
        begin
          var LRoughBefore := LGroup.Totals[I].RoughCount;
          LGroup.Totals[I].Accumulate(LValue, ADirection);
          if (ADirection < 0) and (LRoughBefore <> LGroup.Totals[I].RoughCount) then
          begin
            LGroup.Stale := True;
          end;
        end;
      akMin, akMax:
        begin
          var LOrder := if (LGroup.Totals[I].ExtremeCount = 0) then -1
            else CompareFilterValues(LValue, LGroup.Totals[I].Extreme, False);
          if (LKind = akMax) and (LGroup.Totals[I].ExtremeCount > 0) then
          begin
            LOrder := -LOrder;
          end;

          if LOrder = 0 then
          begin
            Inc(LGroup.Totals[I].ExtremeCount, ADirection);
            if (LGroup.Totals[I].ExtremeCount = 0) and (LGroup.Totals[I].Rows > 0) then
            begin
              LGroup.Stale := True;
            end;
          end
          else
          if (LOrder < 0) and (ADirection > 0) then
          begin
            LGroup.Totals[I].Extreme := LValue;
            LGroup.Totals[I].ExtremeCount := 1;
          end;
        end;
    end;
  end;
end;

function TAggregateTotals.IsStale(const AKey: string): Boolean;
begin
  var LGroup := FindGroup(AKey);
  Result := (LGroup <> nil) and LGroup.Stale;
end;

function TAggregateTotals.ValueOf(const AKey: string): Variant;
begin
  var LGroup := FindGroup(AKey);
  if LGroup = nil then
  begin
    // 셀 행이 없다 — 개수는 0, 나머지는 값이 없다. 그룹은 행이 있어야 있다
    if (Level > 0) or (FOfField and not (FFieldKind in [akCount, akCountAll])) then
    begin
      Exit(Null);
    end;
  end
  else
  if FOfField and (FFieldKind in [akSum, akAvg]) and (FFieldClass in [tcString, tcMemo, tcBlob]) then
  begin
    Exit(Null);   // 글자는 더할 수 없다
  end;

  var LValues: TArray<TFilterValue> := nil;
  SetLength(LValues, Length(FExpr.Totals));
  for var I := 0 to High(LValues) do
  begin
    LValues[I] := TFilterValue.Empty;
    var LKind := FExpr.Totals[I].Total;
    if LKind in [akCount, akCountAll] then
    begin
      LValues[I] := TFilterValue.OfWhole(if LGroup = nil then 0 else if LKind = akCount then LGroup.Totals[I].Rows else LGroup.Rows);
      Continue;
    end;

    if (LGroup = nil) or (LGroup.Totals[I].Rows = 0) then
    begin
      Continue;
    end;

    case LKind of
      akSum:
        LValues[I] := LGroup.Totals[I].Sum;
      akAvg:
        LValues[I] := if FOfField and (FFieldClass in [tcCurrency, tcBcd]) then
            LGroup.Totals[I].ExactAverage
          else
            FExpr.Divide(LGroup.Totals[I].Sum, TFilterValue.OfWhole(LGroup.Totals[I].Rows));
    else
      LValues[I] := LGroup.Totals[I].Extreme;
    end;
  end;

  Result := ToVariant(FExpr.EvaluateTotal(LValues));
end;

function TAggregateTotals.DataType: TFieldType;
begin
  case FExpr.TotalType of
    ttWhole:
      Result := ftLargeint;
    ttExact:
      Result := ftFMTBcd;
    ttFloat:
      Result := ftFloat;
    ttText:
      Result := ftWideString;
    ttTime:
      Result := ftDateTime;
  else
    Result := ftBoolean;
  end;

  if FOfField then
  begin
    if (FFieldKind = akAvg) and (FFieldClass in [tcCurrency, tcBcd]) then
    begin
      Result := ftFMTBcd;
    end
    else
    if (FFieldKind = akAvg) or ((FFieldKind = akSum) and not (FFieldClass in [tcInteger, tcCurrency, tcBcd])) then
    begin
      Result := ftFloat;
    end
    else
    if (FFieldClass = tcCurrency) and (Result = ftFMTBcd) then
    begin
      Result := ftCurrency;
    end;
  end;
end;

{ 정수는 Int64, 금액에 담기는 십진수는 Currency, 담기지 않으면 십진수(FMTBcd), 실수 필드가 든 것은 Double }
function TAggregateTotals.ToVariant(const AValue: TFilterValue): Variant;
begin
  case AValue.Kind of
    fvNull:
      Exit(Null);
    fvText:
      Exit(AValue.Text);
    fvBool:
      Exit(AValue.Whole <> 0);
    fvTime:
      Exit(TDateTime(AValue.Float));
  end;

  if DataType = ftFloat then
  begin
    Exit(AValue.ToFloat);
  end;

  if AValue.Kind = fvWhole then
  begin
    if FExpr.TotalType = ttWhole then
    begin
      Exit(AValue.Whole);
    end;
  end;

  if AValue.Kind = fvFloat then
  begin
    Exit(AValue.Float);
  end;

  var LExact := AValue.ToExact;
  // 십진수 필드의 MIN·MAX 는 저장된 글자 그대로
  if FOfField and (FFieldClass = tcBcd) and (FFieldKind in [akMin, akMax]) then
  begin
    Exit(BcdToStr(LExact, TFormatSettings.Invariant));
  end;

  var LWhole: Int64;
  if (FExpr.TotalType = ttWhole) and TryStrToInt64(BcdToStr(LExact, TFormatSettings.Invariant), LWhole) then
  begin
    Exit(LWhole);
  end;

  var LAmount: Currency;
  if BcdToCurr(LExact, LAmount) and (BcdCompare(CurrToBcd(LAmount), LExact) = 0) then
  begin
    Result := LAmount;
  end
  else
  begin
    Result := VarFMTBcdCreate(LExact);
  end;
end;

constructor TAggregateItem.Create(ACollection: TCollection);
begin
  // 컬렉션에 붙는 순간 재계산이 돈다 — 그 앞에 정한다
  FActive := True;
  FVisible := True;
  inherited;
end;

destructor TAggregateItem.Destroy;
begin
  FreeAndNil(FTotals);
  inherited;
end;

function TAggregateItem.GetDisplayName: string;
begin
  Result := GetDisplayText;
  if Result = '' then
  begin
    Result := inherited GetDisplayName;
  end;
end;

function TAggregateItem.GetDisplayText: string;
begin
  Result := if FName <> '' then FName else FExpression;
end;

function TAggregateItem.IsDefined: Boolean;
begin
  Result := (Trim(FExpression) <> '') or (FFieldName <> '');
end;

procedure TAggregateItem.Assign(ASource: TPersistent);
begin
  if ASource is TAggregateItem then
  begin
    var LSrc := TAggregateItem(ASource);
    FName := LSrc.FName;
    FKind := LSrc.FKind;
    FFieldName := LSrc.FFieldName;
    FExpression := LSrc.FExpression;
    FGroupingLevel := LSrc.FGroupingLevel;
    FIndexName := LSrc.FIndexName;
    FVisible := LSrc.FVisible;
    FActive := LSrc.FActive;
    Redefine;
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

procedure TAggregateItem.ClearCache;
begin
  FreeAndNil(FTotals);
end;

{ 센 것을 버린다. 읽을 때 새 정의로 다시 센다 — 여러 속성을 차례로 바꾸는 동안 어중간한 식으로 세지 않게 }
procedure TAggregateItem.Redefine;
begin
  ClearCache;
  if Assigned(Collection) and Assigned(TAggregates(Collection).DataSet) then
  begin
    TAggregates(Collection).DataSet.AggregateRedefined(Self);
  end;
end;

procedure TAggregateItem.SetActive(AValue: Boolean);
begin
  if FActive <> AValue then
  begin
    FActive := AValue;
    Redefine;
  end;
end;

procedure TAggregateItem.SetExpression(const AValue: string);
begin
  if FExpression <> AValue then
  begin
    FExpression := AValue;
    Redefine;
  end;
end;

procedure TAggregateItem.SetFieldName(const AValue: string);
begin
  if FFieldName <> AValue then
  begin
    FFieldName := AValue;
    Redefine;
  end;
end;

procedure TAggregateItem.SetGroupingLevel(AValue: Integer);
begin
  if FGroupingLevel <> AValue then
  begin
    FGroupingLevel := AValue;
    Redefine;
  end;
end;

procedure TAggregateItem.SetIndexName(const AValue: string);
begin
  if FIndexName <> AValue then
  begin
    FIndexName := AValue;
    Redefine;
  end;
end;

procedure TAggregateItem.SetKind(AValue: TAggregateKind);
begin
  if FKind <> AValue then
  begin
    FKind := AValue;
    Redefine;
  end;
end;

function TAggregateItem.GetInUse: Boolean;
begin
  Result := Assigned(Collection) and Assigned(TAggregates(Collection).DataSet) and
    TAggregates(Collection).DataSet.AggregateIsUsed(Self);
end;

function TAggregateItem.GetValue: Variant;
begin
  Result := if GetInUse then TAggregates(Collection).DataSet.AggregateValueOf(Self) else Null;
end;

function TAggregateItem.GetDataType: TFieldType;
begin
  Result := if Assigned(Collection) and Assigned(TAggregates(Collection).DataSet) then
      TAggregates(Collection).DataSet.AggregateTypeOf(Self)
    else
      ftUnknown;
end;

function TAggregateItem.GetDataSize: Integer;
begin
  case GetDataType of
    ftLargeint:
      Result := SizeOf(Int64);
    ftFMTBcd:
      Result := SizeOf(TBcd);
    ftFloat, ftDateTime, ftCurrency:
      Result := SizeOf(Double);
    ftBoolean:
      Result := SizeOf(WordBool);
  else
    Result := 0;
  end;
end;
{$ENDREGION}

{$REGION 'TAggregates'}

constructor TAggregates.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TAggregateItem);
end;

function TAggregates.Add: TAggregateItem;
begin
  Result := TAggregateItem(inherited Add);
end;

function TAggregates.FindItem(const AName: string): TAggregateItem;
begin
  for var I := 0 to Count - 1 do
  begin
    if SameText(Items[I].Name, AName) then
    begin
      Exit(Items[I]);
    end;
  end;

  Result := nil;
end;

function TAggregates.Find(const DisplayName: string): TAggregateItem;
begin
  Result := FindItem(DisplayName);
end;

function TAggregates.IndexOf(const DisplayName: string): Integer;
begin
  var LItem := FindItem(DisplayName);
  Result := if LItem = nil then -1 else LItem.Index;
end;

function TAggregates.DataSet: TCustomMemoryDataSet;
begin
  Result := TCustomMemoryDataSet(GetOwner);
end;

function TAggregates.GetItem(AIndex: Integer): TAggregateItem;
begin
  Result := TAggregateItem(inherited Items[AIndex]);
end;

procedure TAggregates.SetItem(AIndex: Integer; AValue: TAggregateItem);
begin
  inherited Items[AIndex] := AValue;
end;

procedure TAggregates.Update(AItem: TCollectionItem);
begin
  var LDs := DataSet;
  if Assigned(LDs) and not LDs.IsFieldTotals(Self) and LDs.AggregatesActive and (not (csDestroying in LDs.ComponentState)) then
  begin
    LDs.RecalcAggregates;
  end;
end;
{$ENDREGION}

{$REGION 'TCustomMemoryDataSet — lifetime'}

function TCustomMemoryDataSet.IsAggregatesStored: Boolean;
begin
  Result := Aggregates.Count > 0;
end;

constructor TCustomMemoryDataSet.Create(AOwner: TComponent);
begin
  inherited;
  FStore := TColumnStore.Create;
  FRowStatus := TList<TRowUpdateStatus>.Create;
  FOriginal := TDictionary<Integer, TMemoryRow>.Create;
  FUnset := TDictionary<Integer, TArray<Boolean>>.Create;
  FVisible := TList<Integer>.Create;
  FCurrentRecord := -1;
  FCursorOpen := False;
  FCanModify := True;
  FEditActive := False;
  FFilterRowIdx := -1;
  FLogChanges := True;
  FUpdateMode := upWhereChanged;
  FJournal := TList<TChangeEntry>.Create;
  FNextSeq := 1;
  FAutoIncStart := 1;
  FAutoIncStep := 1;
  BookmarkSize := SizeOf(Int64);
  FMasterLink := TMasterDataLink.Create(Self);
  FMasterLink.OnMasterChange := MasterChanged;
  FMasterLink.OnMasterDisable := MasterDisabled;
  FIndexDefs := TIndexDefs.Create(Self);   // 뷰 소유 — 클론도 각자 자신의(빈) 컬렉션을 가진다(AttachSharedData 참조)
  FUniqueGuards := TObjectList<TObject>.Create(True);
  FAggregates := TAggregates.Create(Self);   // 뷰 소유 — IndexDefs 와 동일 방침(클론은 자신의 빈 컬렉션)
  FFieldTotals := TAggregates.Create(Self);
  FOwnsData := True;   // 기본=데이터 코어 소유(일반 인스턴스/원본). CloneCursor→AttachSharedData 가 False 로 전환.
  FClones := TList<TCustomMemoryDataSet>.Create;
  FDataLock := TCriticalSection.Create;   // 모든 인스턴스가 자기 소유로 생성 — 클론이 되면 AttachSharedData 가 원본 것으로 교체.
  FFieldLabels := TStringList.Create;
  TStringList(FFieldLabels).OnChange := FieldLabelsChanged;
end;

procedure TCustomMemoryDataSet.SetFieldLabels(AValue: TStrings);
begin
  FFieldLabels.Assign(AValue);
end;

procedure TCustomMemoryDataSet.FieldLabelsChanged(ASender: TObject);
begin
  if Active then
  begin
    ApplyFieldLabels(Self, FFieldLabels);
  end;
end;

procedure TCustomMemoryDataSet.DoAfterOpen;
begin
  ApplyFieldLabels(Self, FFieldLabels);

  inherited;
end;

destructor TCustomMemoryDataSet.Destroy;
begin
  if Active then
    Close;
  FreeAndNil(FFieldLabels);
  FreeAndNil(FMasterLink);
  FreeAndNil(FIndexDefs);
  FreeAndNil(FUniqueGuards);
  FreeAndNil(FAggregates);
  FreeAndNil(FFieldTotals);
  FreeAndNil(FActiveAggs);

  if FOwnsData then
  begin
    // 원본(데이터 코어 소유) — 살아있는 클론을 먼저 무효화(빈 소유 상태로 전환)해 아래에서
    //   데이터 코어를 해제해도 클론이 dangling 참조를 갖지 않도록 한 뒤 실제로 해제한다.
    //   (순서 중요: DetachSharedData 가 클론의 참조를 먼저 끊어야 이어지는 Free 가 안전하다.)
    for var LClone in FClones do
    begin
      LClone.DetachSharedData;   // 클론이 자체 FDataLock 을 먼저 확보한 뒤(순서 중요) 아래에서 원본 락을 해제한다.
    end;
    FreeAndNil(FClones);

    FreeAndNil(FJournal);
    FOriginal.Free;
    FUnset.Free;
    FVisible.Free;
    FRowStatus.Free;
    FStore.Free;
    FreeAndNil(FDataLock);
  end
  else
  begin
    // 클론(데이터 코어 비소유) — FSchema/FStore/FRowStatus/FOriginal/FJournal/FDataLock 은 원본
    //   소유이므로 여기서 Free 하지 않는다(이중 해제 방지). 뷰(FVisible)만 자신의 소유이므로
    //   해제하고, 원본이 아직 살아있으면 원본의 클론 목록에서 자신을 제거한다(Dangling 참조 방지).
    if Assigned(FMaster) then
    begin
      FMaster.FClones.Remove(Self);
    end;
    FreeAndNil(FClones);   // 클론의 클론은 금지되어 항상 비어 있음 — 리스트 자체는 소유하므로 해제.
    FVisible.Free;
  end;

  inherited;
end;

procedure TCustomMemoryDataSet.Assign(ASource: TPersistent);
begin
  if ASource is TDataSet then
  begin
    LoadFromDataSet(TDataSet(ASource));
  end
  else
  begin
    inherited;
  end;
end;

procedure TCustomMemoryDataSet.SetSchema(const ADefs: array of TMemoryFieldDef);
begin
  if Active then
    Close;
  LockData;
  try
    Clear;
    FInternalCalcCount := 0;
    FMovedTo := nil;
    SetLength(FSchema, Length(ADefs));
    for var I := 0 to High(ADefs) do
    begin
      if SchemaTypeClass(ADefs[I].DataType) = tcUnsupported then
      begin
        raise EDatabaseError.Create(SRes(@SUnsupportedFieldType,
          [GetEnumName(TypeInfo(TFieldType), Ord(ADefs[I].DataType)), ADefs[I].Name]));
      end;

      FSchema[I] := ADefs[I];
    end;

    FStore.Rebuild(FSchema);   // Clear 직후(0 행)이므로 단순 컬럼 재구성 — 신규 스키마에 맞춰 typed 벡터 재생성
  finally
    UnlockData;
  end;

  if Length(FSchema) > 0 then
  begin
    SchemaChanged;
  end;
end;

procedure TCustomMemoryDataSet.SchemaChanged;
begin
  // 정의를 따로 갖는 데이터셋의 몫
end;

function TCustomMemoryDataSet.SchemaOfFields: TArray<TMemoryFieldDef>;
begin
  Result := nil;
  for var I := 0 to Fields.Count - 1 do
  begin
    var LField := Fields[I];
    if not (LField.FieldKind in [fkData, fkInternalCalc]) or (LField.FieldName = '') then
    begin
      Continue;
    end;

    Result := Result + [SchemaOfField(LField)];
  end;
end;

function TCustomMemoryDataSet.SchemaOfField(AField: TField): TMemoryFieldDef;
begin
  var LSize := if (AField is TStringField) or (AField is TBinaryField) or (AField is TBCDField) or (AField is TFMTBCDField) then AField.Size else 0;
  Result := TMemoryFieldDef.Make(AField.FieldName, AField.DataType, LSize);
end;

{$REGION '저장하는 계산 필드(fkInternalCalc)'}
function TCustomMemoryDataSet.SentFieldCount: Integer;
begin
  Result := Length(FSchema) - FInternalCalcCount;
end;

function TCustomMemoryDataSet.LoadedFieldIndex(APlace: Integer): Integer;
begin
  Result := if APlace <= High(FMovedTo) then FMovedTo[APlace] else APlace;
end;

function TCustomMemoryDataSet.PlaceInternalCalcFields: Boolean;
begin
  Result := False;
  if not FOwnsData then
  begin
    FInternalCalcCount := if FMaster <> nil then FMaster.FInternalCalcCount else 0;
    Exit;
  end;

  FInternalCalcCount := 0;
  if Length(FSchema) = 0 then
  begin
    Exit;
  end;

  // 있는 열은 지금 차례대로, 없는 열은 그 뒤에
  var LIsCalc: TArray<Boolean> := nil;
  SetLength(LIsCalc, Length(FSchema));
  var LTypes := Copy(FSchema);
  var LStoredCount := 0;
  var LMoved := False;
  var LNew: TArray<TMemoryFieldDef> := nil;
  for var I := 0 to Fields.Count - 1 do
  begin
    var LField := Fields[I];
    if (LField.FieldKind <> fkInternalCalc) or (LField.FieldName = '') then
    begin
      Continue;
    end;

    var LPlace := FindFieldIndex(LField.FieldName);
    if LPlace >= 0 then
    begin
      LIsCalc[LPlace] := True;
      Inc(LStoredCount);

      // 서버가 준 열의 타입이 필드와 다르면 값은 버리고 필드의 타입으로 — 처리기가 다시 셈한다
      if Assigned(OnCalcFields) and (SchemaTypeClass(FSchema[LPlace].DataType) <> SchemaTypeClass(LField.DataType)) then
      begin
        LTypes[LPlace] := SchemaOfField(LField);
        LMoved := True;
      end;
      Continue;
    end;

    if SchemaTypeClass(LField.DataType) = tcUnsupported then
    begin
      raise EDatabaseError.Create(SRes(@SUnsupportedFieldTypeForField, [LField.FieldName]));
    end;

    LNew := LNew + [SchemaOfField(LField)];
  end;

  if (LStoredCount = 0) and (LNew = nil) then
  begin
    Exit;
  end;

  var LFrom: TArray<Integer> := nil;   // 새 자리 → 옛 자리
  for var LCalcTurn in [False, True] do
  begin
    for var I := 0 to High(FSchema) do
    begin
      if LIsCalc[I] = LCalcTurn then
      begin
        LFrom := LFrom + [I];
      end;
    end;
  end;

  for var I := 0 to High(LFrom) do
  begin
    LMoved := LMoved or (LFrom[I] <> I);
  end;

  if not LMoved and (LNew = nil) then
  begin
    FInternalCalcCount := LStoredCount;
    Exit;
  end;

  if FClones.Count > 0 then
  begin
    raise EDatabaseError.Create(SRes(@SCloneExistsStructureChangeBlockedAddField));
  end;

  Result := True;
  var LTo: TArray<Integer> := nil;
  SetLength(LTo, Length(FSchema));
  var LSchema: TArray<TMemoryFieldDef> := nil;
  for var I := 0 to High(LFrom) do
  begin
    LTo[LFrom[I]] := I;
    LSchema := LSchema + [LTypes[LFrom[I]]];
  end;

  var LOldSchema := FSchema;
  FSchema := LSchema + LNew;
  FInternalCalcCount := LStoredCount + Length(LNew);
  if LMoved then
  begin
    FMovedTo := LTo;
  end;

  FStore.Rebuild(FSchema);   // 열은 이름으로 옮겨진다

  // 저장소 밖에 있는 행들 — 원래 행, 저널
  var LRowOf: TFunc<TMemoryRow, TMemoryRow> :=
    function(ARow: TMemoryRow): TMemoryRow
    begin
      Result := nil;
      if ARow = nil then
      begin
        Exit;
      end;

      Result := MakeDefaultRow;
      for var F := 0 to High(LFrom) do
      begin
        if (LFrom[F] <= High(ARow)) and
           (SchemaTypeClass(FSchema[F].DataType) = SchemaTypeClass(LOldSchema[LFrom[F]].DataType)) then
        begin
          Result[F] := ARow[LFrom[F]];
        end;
      end;
    end;

  var LUnsetOf: TFunc<TArray<Boolean>, TArray<Boolean>> :=
    function(AUnset: TArray<Boolean>): TArray<Boolean>
    begin
      Result := nil;
      if AUnset = nil then
      begin
        Exit;
      end;

      SetLength(Result, Length(FSchema));
      for var F := 0 to High(LFrom) do
      begin
        Result[F] := (LFrom[F] <= High(AUnset)) and AUnset[LFrom[F]];
      end;
    end;

  for var LRow in FOriginal.Keys.ToArray do
  begin
    FOriginal[LRow] := LRowOf(FOriginal[LRow]);
  end;

  for var LRow in FUnset.Keys.ToArray do
  begin
    FUnset[LRow] := LUnsetOf(FUnset[LRow]);
  end;

  for var I := 0 to FJournal.Count - 1 do
  begin
    var LEntry := FJournal[I];
    LEntry.BeforeValues := LRowOf(LEntry.BeforeValues);
    LEntry.BeforeUnset := LUnsetOf(LEntry.BeforeUnset);
    FJournal[I] := LEntry;
  end;

  FSortKeys := Copy(FSortKeys);
  for var I := 0 to High(FSortKeys) do
  begin
    FSortKeys[I].FieldIdx := LTo[FSortKeys[I].FieldIdx];
  end;

  for var I := 0 to High(FMasterFieldIdx) do
  begin
    FMasterFieldIdx[I] := LTo[FMasterFieldIdx[I]];
  end;

  FUniqueSignature := '';
  ForgetKeys;
end;

procedure TCustomMemoryDataSet.StoreInternalCalc(AFieldIdx: Integer; const AValue: Variant);
begin
  // 보통 필드에 쓰는 것은 버린다 — OnCalcFields 는 계산 필드만 채운다
  if AFieldIdx < SentFieldCount then
  begin
    Exit;
  end;

  if CalculatesEdit then
  begin
    if AFieldIdx <= High(FEditRow) then
    begin
      FEditRow[AFieldIdx] := AValue;
    end;

    Exit;
  end;

  var LRawIdx := PRowBuffer(Pointer(CalcBuffer)).Row;
  if (LRawIdx >= 0) and (LRawIdx < FStore.RowCount) and
     not SameCell(AFieldIdx, FStore.GetCellVariant(LRawIdx, AFieldIdx), AValue) then
  begin
    FStore.SetCellVariant(LRawIdx, AFieldIdx, AValue);
  end;
end;

function TCustomMemoryDataSet.InternalCalcCount: Integer;
begin
  Result := FInternalCalcCount;
end;

function TCustomMemoryDataSet.InternalCalcField(AIndex: Integer): TField;
begin
  Result := FindField(FSchema[SentFieldCount + AIndex].Name);
end;

function TCustomMemoryDataSet.EditedInternalCalc: TArray<Variant>;
begin
  Result := Copy(FEditRow, SentFieldCount, FInternalCalcCount);
end;

function TCustomMemoryDataSet.SameInternalCalc(AIndex: Integer; const ALeft, ARight: Variant): Boolean;
begin
  Result := SameCell(SentFieldCount + AIndex, ALeft, ARight);
end;

function TCustomMemoryDataSet.WantsInternalCalc(ARow: Int64; AOnlyBlank: Boolean): Boolean;
begin
  Result := FRowStatus[ARow] <> susDeleted;
  if Result and AOnlyBlank then
  begin
    for var F := SentFieldCount to High(FSchema) do
    begin
      Result := Result and FStore.IsNull(ARow, F);
    end;
  end;
end;

function TCustomMemoryDataSet.RowOfRecNo(ARecNo: Integer): Int64;
begin
  Result := if (ARecNo >= 1) and (ARecNo <= FVisible.Count) then FVisible[ARecNo - 1] else -1;
end;

function TCustomMemoryDataSet.FilteredRow: Int64;
begin
  Result := FFilterRowIdx;
end;

function TCustomMemoryDataSet.ShowsNoRow: Boolean;
begin
  Result := FVisible.Count = 0;
end;

function TCustomMemoryDataSet.EditsRow: Boolean;
begin
  Result := FEditActive;
end;

procedure TCustomMemoryDataSet.RecalcInternalRow(ARawRowIdx: Integer);
begin
  if FCursorOpen or not Assigned(OnCalcFields) then
  begin
    CalcInternalRows(ARawRowIdx, ARawRowIdx, False);
    Exit;
  end;

  for var F := SentFieldCount to High(FSchema) do
  begin
    FStore.SetCellVariant(ARawRowIdx, F, Null);
  end;
end;

{$ENDREGION}

procedure TCustomMemoryDataSet.KeepingIndex(const ALoad: TProc);
begin
  var LName := FIndexName;
  var LFieldNames := FIndexFieldNames;
  ALoad();

  if LName <> '' then
  begin
    var LPlace := FIndexDefs.IndexOf(LName);
    if (LPlace >= 0) and HasAllFields(FIndexDefs[LPlace].Fields) then
    begin
      IndexName := LName;
    end;
  end
  else
  if (LFieldNames <> '') and HasAllFields(LFieldNames) then
  begin
    IndexFieldNames := LFieldNames;
  end;
end;

{ 인덱스 식("Dept;Amount DESC")의 필드가 모두 있는가 }
function TCustomMemoryDataSet.HasAllFields(const AIndexFields: string): Boolean;
begin
  for var LPart in AIndexFields.Split([';', ','], TStringSplitOptions.ExcludeEmpty) do
  begin
    var LName := LPart.Trim;
    if FindFieldIndex(LName) < 0 then
    begin
      // 뒤에 붙는 말(ASC, DESC, CIS)을 떼고
      var LSpace := LName.IndexOf(' ');
      if (LSpace < 0) or (FindFieldIndex(LName.Substring(0, LSpace)) < 0) then
      begin
        Exit(False);
      end;
    end;
  end;

  Result := True;
end;

function TCustomMemoryDataSet.MakeDefaultRow: TMemoryRow;
begin
  SetLength(Result, Length(FSchema));
  for var I := 0 to High(FSchema) do
    Result[I] := Null;
end;

procedure TCustomMemoryDataSet.AppendRow(const AValues: array of Variant);
var
  LRow: TMemoryRow;
begin
  LockData;
  try
    if (Length(AValues) <> Length(FSchema)) and (Length(AValues) <> SentFieldCount) then
      raise EDatabaseError.CreateFmt(
        SRes(@SAppendRowValueCountMismatch),
        [SentFieldCount, Length(AValues)]);

    LRow := MakeDefaultRow;
    for var I := 0 to High(AValues) do
      LRow[I] := AValues[I];

    ApplyAutoInc(LRow);
    CheckUnique(LRow, nil);
    FStore.AppendRow(LRow);
    FRowStatus.Add(susUnmodified);
    NoteUnique(LRow, nil);
    if FAppendBatchDepth > 0 then
    begin
      // 뷰·알림·집계는 EndAppendBatch 가 한 번에 한다.
      FAppendBatchDirty := True;

      Exit;
    end;

    CalcInternalRows(FStore.RowCount - 1, FStore.RowCount - 1, True);
    var LMark := BeginRowChange(-1);
    RebuildVisibleAfterAppend(FStore.RowCount - 1);
    EndRowChange(FStore.RowCount - 1, LMark);
    if Active then
    begin
      DataEvent(deDataSetChange, 0);
      Resync([]);
    end;
    NotifyClones;   // 공유 데이터 코어 편집 전파 — 원본/클론이 없으면 no-op
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.BeginAppendBatch;
begin
  Inc(FAppendBatchDepth);
end;

procedure TCustomMemoryDataSet.EndAppendBatch;
begin
  if FAppendBatchDepth <= 0 then
  begin
    Exit;
  end;

  Dec(FAppendBatchDepth);
  if (FAppendBatchDepth > 0) or not FAppendBatchDirty then
  begin
    Exit;
  end;

  FAppendBatchDirty := False;
  LockData;
  try
    // RebuildView 가 필터·정렬·범위와 집계까지 한 번에 다시 짓는다.
    RebuildView;
    if Active then
    begin
      DataEvent(deDataSetChange, 0);
      Resync([]);
    end;

    NotifyClones;
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.Clear;
begin
  // Clear 는 데이터 코어(FStore 등)를 물리적으로 비운다 — 클론과 공유하는 저장소이므로,
  //   클론에서 호출하거나(비소유) 살아있는 클론이 있는 원본에서 호출하면(다른 커서가 보는
  //   행이 통보 없이 사라짐) 금지한다. SetSchema/LoadFrom*(내부적으로 Clear 를 거침)도 동일 보호.
  if not FOwnsData then
  begin
    raise EDatabaseError.Create(SRes(@SCloneStructureChangeNotAllowedClear));
  end;

  if FClones.Count > 0 then
  begin
    raise EDatabaseError.Create(SRes(@SCloneExistsStructureChangeBlockedClear));
  end;

  if Active then
    Close;
  LockData;
  try
    FStore.Clear;
    FRowStatus.Clear;
    FOriginal.Clear;
    FUnset.Clear;
    FVisible.Clear;
    FJournal.Clear;
    FRowBatchLost := FInRowBatch;
    FSortKeys := nil;
    FIndexFieldNames := '';
    FIndexName := '';
    FRangeActive := False;
    FRangeStart := [];
    FRangeEnd := [];
    ForgetKeys;
    FAutoIncNext := 0;
    FStatusFilter := [];   // 재사용 시 이전 필터 잔존 방지(뷰 왜곡 차단)
    // 마스터필터 캐시(뷰 상태)만 리셋 — FMasterLink.DataSource/FieldNames(연결 설정) 자체는 유지한다.
    //   다음 MasterChanged 호출 시 새 스키마 기준으로 재해석된다.
    FMasterFieldIdx := nil;
    FMasterValues := [];
    FMasterFilterActive := False;
  finally
    UnlockData;
  end;
end;

{$ENDREGION}

{$REGION 'TDataSet plumbing'}

function TCustomMemoryDataSet.GetRecord(Buffer: TRecBuf; GetMode: TGetMode;
  DoCheck: Boolean): TGetResult;
var
  LP: PRowBuffer;
  LRawIdx: Integer;
begin
  if FVisible.Count = 0 then
    Exit(grEOF);

  case GetMode of
    gmCurrent:
      if (FCurrentRecord < 0) or (FCurrentRecord >= FVisible.Count) then
        Exit(grError);
    gmNext:
      begin
        Inc(FCurrentRecord);
        if FCurrentRecord >= FVisible.Count then
        begin
          FCurrentRecord := FVisible.Count;
          Exit(grEOF);
        end;
      end;
    gmPrior:
      begin
        Dec(FCurrentRecord);
        if FCurrentRecord < 0 then
        begin
          FCurrentRecord := -1;
          Exit(grBOF);
        end;
      end;
  end;

  LRawIdx := FVisible[FCurrentRecord];
  LP := PRowBuffer(Pointer(Buffer));
  LP.Row := LRawIdx;
  LP.BookmarkFlag := bfCurrent;
  LP.Bookmark := LRawIdx;
  Result := grOK;

  // calc(Calculated/Lookup) 필드 계산 — RTL 표준 패턴(TCustomADODataSet/
  //   TDBXReaderDataSet/TFDDataSet 등 참조). GetCalcFields 내부에서 CalcFieldsSize=0 이고
  //   InternalCalcFields 도 없으면 즉시 반환하므로 calc 필드 없는 데이터셋은 오버헤드가 없다.
  GetCalcFields(Buffer);
end;

function TCustomMemoryDataSet.GetRecordSize: Word;
begin
  Result := SizeOf(Int64);     // payload — RecInfo 는 TDataSet 표준 외에 별도
end;

function TCustomMemoryDataSet.GetRecordCount: Integer;
begin
  Result := FVisible.Count;
end;

function TCustomMemoryDataSet.IsCursorOpen: Boolean;
begin
  Result := FCursorOpen;
end;

procedure TCustomMemoryDataSet.InternalOpen;
begin
  InternalInitFieldDefs;
  if PlaceInternalCalcFields then
  begin
    FieldDefsOfSchema;
  end;

  CheckUniqueRows;
  var LIndexChanged := FIndexPending;
  ResolvePostponedIndex;
  // DefaultFields(deprecated) 대체: 디자인타임 영속(persistent) 필드가 없으면 런타임 자동 생성.
  //   Fields.LifeCycles 는 "현재 Fields 컬렉션에 있는 필드들의" 생명주기 집합이므로,
  //   Open 첫 호출 시점(Fields 비어있음)에는 lcAutomatic 검사가 항상 False 로 CreateFields 가
  //   호출되지 않는 회귀가 있었다(Fields.Count=0 → FieldByName 전부 실패). 영속 필드 부재를
  //   직접 검사하는 것으로 교정.
  if not (lcPersistent in Fields.LifeCycles) then
    CreateFields;
  BindFields(True);
  FCurrentRecord := -1;
  FCursorOpen := True;
  CalcInternalRows(0, FStore.RowCount - 1, True);

  // 마스터-디테일이 Open 이전에 배선된 경우(표준 design-time 관례: MasterSource/MasterFields
  //   먼저 설정 → Active:=True 나중) TMasterDataLink.ActiveChanged 는 FDataSet.Active(디테일)가
  //   아직 False 라 OnMasterChange 콜백을 발화하지 않는다 — 단, FMasterLink.Fields 는 마스터가
  //   활성 상태면 이 시점에도 이미 해석되어 있으므로 재사용해 초기 마스터필터를 강제 동기화한다.
  if Assigned(FMasterLink.DataSource) and (FMasterLink.Fields.Count > 0) then
  begin
    MasterChanged(FMasterLink);
  end
  else
  // Filtered/정렬이 미리 설정된 채 Open 하는 경우 표시 매핑을 재구성한다.
  //   (닫힌 상태의 ApplyFilter 는 보류되므로 여기서 실제 적용)
  if Filtered or (Length(FSortKeys) > 0) or LIndexChanged or FAggregatesActive then
  begin
    RebuildView;
  end;
end;

procedure TCustomMemoryDataSet.InternalClose;
begin
  BindFields(False);
  // DefaultFields(deprecated) 대체: 필드가 런타임 자동 생성(lcAutomatic)되었는지 검사
  if lcAutomatic in Fields.LifeCycles then
    DestroyFields;
  FCursorOpen := False;
end;

class procedure TCustomMemoryDataSet.NormalizeFieldDefType(var AType: TFieldType; var ASize: Integer);
begin
  if AType = ftString then
    AType := ftWideString;
  if AType = ftFixedChar then
    AType := ftFixedWideChar;
  if AType = ftMemo then
    AType := ftWideMemo;
  if (AType = ftGuid) and (ASize <= 0) then
    ASize := 38;
  // TBinaryField.CheckTypeSize 는 Size=0 이면 즉시 EDatabaseError(TFieldDef.Create 생성자가
  //   무조건 호출) — ftGuid 와 동형으로 미지정 시 TBytesField 생성자 기본값(16)을 적용한다.
  if (AType in [ftBytes, ftVarBytes]) and (ASize <= 0) then
    ASize := 16;
end;

procedure TCustomMemoryDataSet.InternalInitFieldDefs;
begin
  FieldDefsOfSchema;
end;

procedure TCustomMemoryDataSet.FieldDefsOfSchema;
var
  LType: TFieldType;
  LSize: Integer;
begin
  FieldDefs.Clear;
  for var I := 0 to High(FSchema) do
  begin
    LType := FSchema[I].DataType;
    LSize := FSchema[I].Size;
    NormalizeFieldDefType(LType, LSize);
    FieldDefs.Add(FSchema[I].Name, LType, LSize);
    FieldDefs[FieldDefs.Count - 1].Description := FSchema[I].Description;
    if FSchema[I].Precision > 0 then
      FieldDefs[FieldDefs.Count - 1].Precision := FSchema[I].Precision;
  end;
end;

procedure TCustomMemoryDataSet.InternalFirst;
begin
  FCurrentRecord := -1;
end;

procedure TCustomMemoryDataSet.InternalLast;
begin
  FCurrentRecord := FVisible.Count;
end;

procedure TCustomMemoryDataSet.InternalGotoBookmark(Bookmark: TBookmark);
var
  LRawIdx: Int64;
begin
  if Length(Bookmark) < SizeOf(Int64) then
  begin
    Exit;
  end;

  LRawIdx := PInt64(@Bookmark[0])^;
  FCurrentRecord := FindVisible(LRawIdx);
end;

function TCustomMemoryDataSet.FindVisible(ARawRowIdx: Int64): Integer;
begin
  if (ARawRowIdx < 0) or (ARawRowIdx >= FStore.RowCount) then
  begin
    Exit(-1);
  end;

  // 대개 지금 행이거나 바로 옆이다 — 차례로 돌 때 행마다 찾지 않게.
  for var Near := FCurrentRecord - 1 to FCurrentRecord + 1 do
  begin
    if (Near >= 0) and (Near < FVisible.Count) and (FVisible[Near] = ARawRowIdx) then
    begin
      Exit(Near);
    end;
  end;

  var LPlace := VisiblePlaceOf(ARawRowIdx);
  if (LPlace < FVisible.Count) and (FVisible[LPlace] = ARawRowIdx) then
  begin
    Exit(LPlace);
  end;

  // 정렬 키를 바꾸고 보기를 아직 다시 짓지 않은 동안에는 차례가 어긋나 있을 수 있다.
  Result := if Length(FSortKeys) > 0 then FVisible.IndexOf(Integer(ARawRowIdx)) else -1;
end;

function TCustomMemoryDataSet.CompareRowOrder(ALeftRow, ARightRow: Integer): Integer;
begin
  for var K := 0 to High(FSortKeys) do
  begin
    var LFieldIdx := FSortKeys[K].FieldIdx;
    var LTypeClass := SchemaTypeClass(FSchema[LFieldIdx].DataType);
    Result := CompareSortCells(ExtractSortCell(FStore, ALeftRow, LTypeClass, LFieldIdx),
      ExtractSortCell(FStore, ARightRow, LTypeClass, LFieldIdx), LTypeClass, FSortKeys[K].CaseInsensitive);
    if Result <> 0 then
    begin
      Exit(if FSortKeys[K].Descending then -Result else Result);
    end;
  end;

  Result := CompareValue(ALeftRow, ARightRow);
end;

function TCustomMemoryDataSet.VisiblePlaceOf(ARawRowIdx: Integer): Integer;
begin
  Result := 0;
  var LEnd := FVisible.Count;
  while Result < LEnd do
  begin
    var LMiddle := (Result + LEnd) div 2;
    if CompareRowOrder(FVisible[LMiddle], ARawRowIdx) < 0 then
    begin
      Result := LMiddle + 1;
    end
    else
    begin
      LEnd := LMiddle;
    end;
  end;
end;

procedure TCustomMemoryDataSet.PlaceRow(ARawRowIdx, AOldPlace: Integer);
begin
  // 사용자 처리기는 다른 행도 달리 볼 수 있고, 상태·범위는 보기 전체에서 정해진다.
  if not FCursorOpen or
     (not FShowAllRows and ((Filtered and Assigned(OnFilterRecord)) or (FStatusFilter <> []) or FRangeActive)) then
  begin
    RebuildView;
    Exit;
  end;

  var LSeen := FShowAllRows or not FMasterFilterActive or RowMatchesMaster(ARawRowIdx);
  if LSeen and not FShowAllRows and Filtered and (Trim(Filter) <> '') then
  begin
    var LFilterExpr := TFilterExpr(CreateFilterExpr(Trim(Filter)));
    try
      LSeen := LFilterExpr.Evaluate(FStore, ARawRowIdx);
    finally
      LFilterExpr.Free;
    end;
  end;

  if AOldPlace >= 0 then
  begin
    if LSeen and ((AOldPlace = 0) or (CompareRowOrder(FVisible[AOldPlace - 1], ARawRowIdx) < 0))
      and ((AOldPlace = FVisible.Count - 1) or (CompareRowOrder(ARawRowIdx, FVisible[AOldPlace + 1]) < 0)) then
    begin
      Exit;
    end;

    FVisible.Delete(AOldPlace);
  end;

  if LSeen then
  begin
    FVisible.Insert(VisiblePlaceOf(ARawRowIdx), ARawRowIdx);
  end;
end;

procedure TCustomMemoryDataSet.InternalSetToRecord(Buffer: TRecBuf);
var
  LP: PRowBuffer;
  LRawIdx: Int64;
begin
  LP := PRowBuffer(Pointer(Buffer));
  LRawIdx := LP.Bookmark;
  FCurrentRecord := FindVisible(LRawIdx);
end;

procedure TCustomMemoryDataSet.InternalHandleException;
begin
  // no-op
end;

procedure TCustomMemoryDataSet.SetRecNo(Value: Integer);
begin
  if (Value < 1) or (Value > FVisible.Count) then
  begin
    Exit;
  end;

  if Value <> RecNo then
  begin
    CheckLeaveRecord;
  end;

  CheckBrowseMode;
  DoBeforeScroll;
  FCurrentRecord := Value - 1;
  Resync([rmCenter]);
  DoAfterScroll;
end;

function TCustomMemoryDataSet.GetRecNo: Integer;
begin
  if LookedRecNo > 0 then
  begin
    Exit(LookedRecNo);
  end;

  // 주의: 버퍼를 채우는 동안 FCurrentRecord 는 앞서 읽은 행에 가 있다. 여러 행을 미리 읽는 연결(그리드)이 있으면
  //   현재 레코드와 다르므로 현재 버퍼의 행으로 답한다.
  if Active and (State in [dsBrowse, dsEdit]) and not IsEmpty then
  begin
    var LRawIdx := PRowBuffer(Pointer(ActiveBuffer)).Row;
    if (FCurrentRecord < 0) or (FCurrentRecord >= FVisible.Count) or (FVisible[FCurrentRecord] <> LRawIdx) then
    begin
      var LPlace := FindVisible(LRawIdx);
      if LPlace >= 0 then
      begin
        Exit(LPlace + 1);
      end;
    end;
  end;

  if (FCurrentRecord < 0) or (FCurrentRecord >= FVisible.Count) then
    Result := 0
  else
    Result := FCurrentRecord + 1;
end;

function TCustomMemoryDataSet.GetCanModify: Boolean;
begin
  Result := FCanModify;
end;

function TCustomMemoryDataSet.GetDataSource: TDataSource;
begin
  Result := FMasterLink.DataSource;
end;

function TCustomMemoryDataSet.GetBookmarkFlag(Buffer: TRecBuf): TBookmarkFlag;
begin
  Result := PRowBuffer(Pointer(Buffer)).BookmarkFlag;
end;

procedure TCustomMemoryDataSet.SetBookmarkFlag(Buffer: TRecBuf; Value: TBookmarkFlag);
begin
  PRowBuffer(Pointer(Buffer)).BookmarkFlag := Value;
end;

procedure TCustomMemoryDataSet.GetBookmarkData(Buffer: TRecBuf; Data: TBookmark);
begin
  if Length(Data) >= SizeOf(Int64) then
    PInt64(@Data[0])^ := PRowBuffer(Pointer(Buffer)).Bookmark;
end;

procedure TCustomMemoryDataSet.SetBookmarkData(Buffer: TRecBuf; Data: TBookmark);
begin
  if Length(Data) >= SizeOf(Int64) then
    PRowBuffer(Pointer(Buffer)).Bookmark := PInt64(@Data[0])^;
end;

function TCustomMemoryDataSet.CompareBookmarks(Bookmark1, Bookmark2: TBookmark): Integer;
var V1, V2: Int64;
begin
  if (Length(Bookmark1) < SizeOf(Int64)) or (Length(Bookmark2) < SizeOf(Int64)) then
    Exit(0);
  V1 := PInt64(@Bookmark1[0])^;
  V2 := PInt64(@Bookmark2[0])^;
  if V1 < V2 then Result := -1
  else if V1 > V2 then Result := 1
  else
  begin
    Result := 0;
  end;

end;

function TCustomMemoryDataSet.BookmarkValid(Bookmark: TBookmark): Boolean;
var V: Int64;
begin
  if Length(Bookmark) < SizeOf(Int64) then
  begin
    Exit(False);
  end;

  V := PInt64(@Bookmark[0])^;
  Result := FCursorOpen and (FindVisible(V) >= 0);
end;

{$ENDREGION}

{$REGION 'Field IO — Variant <-> TValueBuffer'}

function TCustomMemoryDataSet.GetActiveFieldValue(AFieldIdx: Integer): Variant;
var
  LRawIdx: Int64;
begin
  if State = dsOldValue then
  begin
    Exit(OriginalCell(AFieldIdx));
  end;

  // 필터 평가 중 — ApplyFilter 가 지정한 후보 행을 직접 읽는다.
  //   (dsFilter 임시 상태에서 ActiveBuffer 는 유효하지 않을 수 있으므로 최우선 분기)
  if FFilterRowIdx >= 0 then
  begin
    if (FFilterRowIdx < FStore.RowCount) and (AFieldIdx >= 0) and
       (AFieldIdx < FStore.ColumnCount) then
    begin
      Exit(FStore.GetCellVariant(FFilterRowIdx, AFieldIdx));
    end;

    Exit(Null);
  end;

  if State = dsSetKey then
  begin
    if (AFieldIdx >= 0) and (AFieldIdx < Length(FKeys[FKeyNow].Row)) then
    begin
      Exit(FKeys[FKeyNow].Row[AFieldIdx]);
    end;

    Exit(Null);
  end;

  // 편집 중이면 FEditRow 우선
  if FEditActive and (State in [dsEdit, dsInsert, dsNewValue]) then
  begin
    if (AFieldIdx >= 0) and (AFieldIdx < Length(FEditRow)) then
      Exit(FEditRow[AFieldIdx]);
    Exit(Null);
  end;

  if FEditActive and FEditNew and (State = dsCurValue) then
  begin
    Exit(Null);   // 넣는 행은 아직 저장된 값이 없다
  end;

  // calc(Calculated/Lookup) 계산 중(GetCalcFields/CalculateFields) — 이 시점의 "현재 행"은
  //   TDataSet 공식 ActiveBuffer 가 아니라 CalcBuffer(지금 계산 중인 버퍼)다. 룩어헤드
  //   prefetch(GetNextRecord 가 아직 FActiveRecord 로 승격하지 않은 버퍼)에서 계산되는
  //   OnCalcFields 핸들러가 일반 데이터 필드(Amt 등)를 읽으면 ActiveBuffer 는 여전히 이전
  //   행을 가리키므로, 반드시 CalcBuffer 기준으로 읽어야 한다(FireDAC GetActiveRecBuf 참조).
  if State in [dsCalcFields, dsInternalCalc] then
  begin
    // 편집 중인 행의 계산이면 아직 저장하지 않은 값을 읽는다.
    if CalculatesEdit then
    begin
      if (AFieldIdx >= 0) and (AFieldIdx < Length(FEditRow)) then
      begin
        Exit(FEditRow[AFieldIdx]);
      end;

      Exit(Null);
    end;

    LRawIdx := PRowBuffer(Pointer(CalcBuffer)).Row;
    if (LRawIdx < 0) or (LRawIdx >= FStore.RowCount) then
    begin
      Exit(Null);
    end;

    if (AFieldIdx < 0) or (AFieldIdx >= FStore.ColumnCount) then
    begin
      Exit(Null);
    end;

    Exit(FStore.GetCellVariant(LRawIdx, AFieldIdx));
  end;

  // ActiveBuffer 의 raw idx → FStore
  LRawIdx := ActiveRawRow;
  if (LRawIdx < 0) or (LRawIdx >= FStore.RowCount) then
  begin
    Exit(Null);
  end;

  if (AFieldIdx < 0) or (AFieldIdx >= FStore.ColumnCount) then
  begin
    Exit(Null);
  end;

  Result := FStore.GetCellVariant(LRawIdx, AFieldIdx);
end;

function TCustomMemoryDataSet.ReadsStoredRow: Boolean;
begin
  if (FFilterRowIdx >= 0) or (State in [dsCalcFields, dsInternalCalc, dsSetKey, dsOldValue]) then
  begin
    Exit(False);
  end;

  Result := not FEditActive or not (State in [dsEdit, dsInsert, dsNewValue]) and not (FEditNew and (State = dsCurValue));
end;

function TCustomMemoryDataSet.OriginalCell(AFieldIdx: Integer): Variant;
begin
  Result := Null;
  if FEditActive and FEditNew then
  begin
    Exit;   // 넣는 행에는 원래 값이 없다
  end;

  var LRawIdx := if FFilterRowIdx >= 0 then Int64(FFilterRowIdx) else ActiveRawRow;
  if (LRawIdx < 0) or (LRawIdx >= FStore.RowCount) or (AFieldIdx < 0) or (AFieldIdx >= FStore.ColumnCount) or
     (FRowStatus[LRawIdx] = usInserted) then
  begin
    Exit;
  end;

  var LRow: TMemoryRow;
  if FOriginal.TryGetValue(LRawIdx, LRow) and (AFieldIdx < Length(LRow)) then
  begin
    Exit(LRow[AFieldIdx]);
  end;

  Result := FStore.GetCellVariant(LRawIdx, AFieldIdx);
end;

function TCustomMemoryDataSet.ActiveRawRow: Int64;
begin
  if FVisible.Count = 0 then
  begin
    Exit(-1);
  end;

  Result := PRowBuffer(Pointer(ActiveBuffer)).Row;
end;

{ 코드 페이지의 바이트로 — ALimit 를 넘으면 글자 단위로 줄인다 }
function NarrowText(const AText: string; ACodePage: TSystemCodePage; ALimit: Integer): RawByteString;

  function Encode(const APart: string): RawByteString;
  begin
    Result := UTF8Encode(APart);
    if ACodePage <> CP_UTF8 then
    begin
      SetCodePage(Result, ACodePage, True);
    end;
  end;

begin
  Result := Encode(AText);
  var LCount := Length(AText);
  while (Length(Result) > ALimit) and (LCount > 0) do
  begin
    Dec(LCount);
    if (LCount > 0) and (Ord(AText[LCount]) and $FC00 = $D800) then
    begin
      Dec(LCount);
    end;

    Result := Encode(Copy(AText, 1, LCount));
  end;
end;

function TCustomMemoryDataSet.GetFieldData(Field: TField;
  var Buffer: TValueBuffer): Boolean;
var
  LIdx: Integer;
  V: Variant;
  LStr: string;
  LL: Integer;
  LMaxChars: Integer;
begin
  // calc(Calculated/Lookup) 필드는 FSchema 밖 — SchemaFieldIndex 조회 전에
  //   버퍼 calc 영역([널마커 1B][Field.DataSize])을 직접 읽는다. Field.Offset 은 TDataSet.BindFields
  //   가 calc 영역 기준 상대 오프셋으로 부여한다.
  if Field.FieldKind in [fkCalculated, fkLookup] then
  begin
    Exit(ReadCalcField(Field, Buffer));
  end;

  LIdx := SchemaFieldIndex(Field);
  if (LIdx < 0) or (LIdx >= Length(FSchema)) then
  begin
    Exit(False);
  end;

  { TStringField — 델파이에서 온 폼의 영속 필드. 저장은 넓은 글자지만 이 필드의 버퍼는 제 코드 페이지의 바이트다 }
  if (Field is TStringField) and not (Field is TWideStringField) and (FSchema[LIdx].DataType <> ftGuid) and
     (SchemaTypeClass(FSchema[LIdx].DataType) = tcString) then
  begin
    var LText := GetActiveFieldValue(LIdx);
    Result := not (VarIsNull(LText) or VarIsEmpty(LText));
    if Result and (Buffer <> nil) then
    begin
      var LNarrow := NarrowText(VarToStr(LText), TStringField(Field).CodePage, Length(Buffer) - 1);
      FillChar(Buffer[0], Length(Buffer), 0);
      if Length(LNarrow) > 0 then
      begin
        Move(LNarrow[1], Buffer[0], Length(LNarrow));
      end;
    end;

    Exit;
  end;

  // 핫패스 — 편집/필터콜백/calc 중이 아닌 "평범한 커밋 행 읽기"(그리드 스캔·Aggregate 의
  //   FieldByName.AsXxx 등 가장 흔한 경로)는 FStore typed 게터에서 TValueBuffer 로 직접 기록해
  //   GetActiveFieldValue 의 Variant 박싱(GetCellVariant)과 이 함수의 재해석(VarAsType/VarToStr)
  //   왕복을 없앤다. 편집 중(FEditRow)·필터 콜백 중(FFilterRowIdx)·calc 중은 원본이 이미 typed
  //   저장소가 아닌 Variant 버퍼를 참조하므로 대상이 아니다 — 기존 Variant 경로로 폴백한다.
  if ReadsStoredRow then
  begin
    var LRawIdx := ActiveRawRow;
    if (LRawIdx >= 0) and (LRawIdx < FStore.RowCount) then
    begin
      Result := not FStore.IsNull(LRawIdx, LIdx);
      if (not Result) or (Buffer = nil) then
      begin
        Exit;
      end;

      try
        case SchemaTypeClass(FSchema[LIdx].DataType) of
          tcString:
            if FSchema[LIdx].DataType = ftGuid then
            begin
              var LAnsi := AnsiString(FStore.GetStr(LRawIdx, LIdx));
              var LAnsiLen := Length(LAnsi);
              var LMaxAnsiChars := Length(Buffer) - 1;
              if (LMaxAnsiChars >= 0) and (LAnsiLen > LMaxAnsiChars) then
                LAnsiLen := LMaxAnsiChars;

              FillChar(Buffer[0], LAnsiLen + 1, 0);
              if LAnsiLen > 0 then
                Move(PAnsiChar(LAnsi)^, Buffer[0], LAnsiLen);
            end
            else
            begin
              var LStr2 := FStore.GetStr(LRawIdx, LIdx);
              var LL2 := Length(LStr2);
              var LMaxChars2 := (Length(Buffer) div SizeOf(Char)) - 1;
              if (LMaxChars2 >= 0) and (LL2 > LMaxChars2) then
                LL2 := LMaxChars2;

              FillChar(Buffer[0], (LL2 + 1) * SizeOf(Char), 0);
              if LL2 > 0 then
                Move(PChar(LStr2)^, Buffer[0], LL2 * SizeOf(Char));
            end;
          tcMemo:
            begin
              Exit;
            end;
          tcBlob:
            if FSchema[LIdx].DataType in [ftBytes, ftVarBytes] then
            begin
              var LRawBytes2 := FStore.GetBytes(LRawIdx, LIdx);
              if FSchema[LIdx].DataType = ftBytes then
              begin
                var LCap2 := Min(Field.DataSize, Length(Buffer));
                FillChar(Buffer[0], LCap2, 0);
                if Length(LRawBytes2) > 0 then
                  Move(LRawBytes2[0], Buffer[0], Min(Length(LRawBytes2), LCap2));
              end
              else
              begin
                var LLen2: Word := Max(0, Min(Length(LRawBytes2), Length(Buffer) - SizeOf(Word)));
                PWord(@Buffer[0])^ := LLen2;
                if LLen2 > 0 then
                  Move(LRawBytes2[0], Buffer[SizeOf(Word)], LLen2);
              end;
            end
            else
            begin
              Exit;
            end;
          tcBcd:
            begin
              var LBcd2: TBcd;
              if not TryStrToBcd(FStore.GetStr(LRawIdx, LIdx), LBcd2, TFormatSettings.Invariant) then
                LBcd2 := NullBcd;
              PBcd(@Buffer[0])^ := LBcd2;
            end;
          tcInteger:
            begin
              var LI64 := FStore.GetInt(LRawIdx, LIdx);
              case FSchema[LIdx].DataType of
                ftLargeInt:
                  PInt64(@Buffer[0])^ := LI64;
                ftSmallint:
                  if (LI64 >= Low(SmallInt)) and (LI64 <= High(SmallInt)) then
                    PSmallInt(@Buffer[0])^ := SmallInt(LI64)
                  else
                    Exit(False);
                ftWord:
                  if (LI64 >= 0) and (LI64 <= High(Word)) then
                    PWord(@Buffer[0])^ := Word(LI64)
                  else
                    Exit(False);
                ftByte:
                  if (LI64 >= 0) and (LI64 <= High(Byte)) then
                    PByte(@Buffer[0])^ := Byte(LI64)
                  else
                    Exit(False);
                ftShortint:
                  if (LI64 >= Low(ShortInt)) and (LI64 <= High(ShortInt)) then
                    PShortInt(@Buffer[0])^ := ShortInt(LI64)
                  else
                    Exit(False);
                ftLongWord:
                  if (LI64 >= 0) and (LI64 <= High(Cardinal)) then
                    PCardinal(@Buffer[0])^ := Cardinal(LI64)
                  else
                    Exit(False);
              else
                // ftInteger / ftAutoInc — 4바이트
                if (LI64 >= Low(Integer)) and (LI64 <= High(Integer)) then
                  PInteger(@Buffer[0])^ := Integer(LI64)
                else
                  Exit(False);
              end;
            end;
          tcFloat:
            begin
              var LD2 := FStore.GetFloat(LRawIdx, LIdx);
              if FSchema[LIdx].DataType = TFieldType.ftSingle then
              begin
                if (LD2 >= -3.4028234663852886E+38) and (LD2 <= 3.4028234663852886E+38) then
                  PSingle(@Buffer[0])^ := LD2
                else
                  Exit(False);
              end
              else
              begin
                PDouble(@Buffer[0])^ := LD2;
              end;
            end;
          tcCurrency:
            begin
              var LCur2 := FStore.GetCurrency(LRawIdx, LIdx);
              if FSchema[LIdx].DataType = ftBCD then
                PCurrency(@Buffer[0])^ := LCur2   // TBCDField 의 버퍼는 Currency(DataSize 8)
              else
                PDouble(@Buffer[0])^ := CurrToFloat(LCur2);
            end;
          tcDateTime:
            begin
              var LDt2: TDateTime := FStore.GetFloat(LRawIdx, LIdx);
              case FSchema[LIdx].DataType of
                ftDate:
                  PInteger(@Buffer[0])^ := DateTimeToTimeStamp(LDt2).Date;
                ftTime:
                  PInteger(@Buffer[0])^ := DateTimeToTimeStamp(LDt2).Time;
                ftTimeStamp:
                  PSQLTimeStamp(@Buffer[0])^ := DateTimeToSQLTimeStamp(LDt2);
              else
                PDouble(@Buffer[0])^ := TimeStampToMSecs(DateTimeToTimeStamp(LDt2));
              end;
            end;
          tcBoolean:
            PWordBool(@Buffer[0])^ := FStore.GetBool(LRawIdx, LIdx);
        else
          Result := False;
        end;
      except
        on EConvertError do
          Result := False;
      end;

      Exit;
    end;
  end;

  V := GetActiveFieldValue(LIdx);
  Result := not (VarIsNull(V) or VarIsEmpty(V));
  if (not Result) or (Buffer = nil) then
  begin
    Exit;
  end;

  // 비호환 Variant 값(예: ftInteger 컬럼에 문자열)이 들어오면 강제 변환에서
  // EVariantTypeCastError/오버플로우가 발생할 수 있으므로 방어한다.
  // 변환 실패 시 Null 표시(Result:=False)로 graceful 처리.
  try
    case SchemaTypeClass(FSchema[LIdx].DataType) of
      tcString:
        if FSchema[LIdx].DataType = ftGuid then
        begin
          // TGuidField(TStringField 파생)는 AnsiString 기반 1바이트 IO 버퍼를 사용한다
          // (다른 tcString 계열은 ftWideString/ftFixedWideChar 로 정규화되어 2바이트 버퍼).
          var LAnsi := AnsiString(VarToStr(V));
          var LAnsiLen := Length(LAnsi);
          var LMaxAnsiChars := Length(Buffer) - 1;
          if (LMaxAnsiChars >= 0) and (LAnsiLen > LMaxAnsiChars) then
            LAnsiLen := LMaxAnsiChars;

          FillChar(Buffer[0], LAnsiLen + 1, 0);
          if LAnsiLen > 0 then
            Move(PAnsiChar(LAnsi)^, Buffer[0], LAnsiLen);
        end
        else
        begin
          LStr := VarToStr(V);
          LL := Length(LStr);
          // Buffer 는 고정 크기 IO 버퍼이므로 저장 문자열이 더 길면
          // 버퍼 용량(널종단 1자 제외) 으로 클램프해 힙 오버플로우를 막는다.
          LMaxChars := (Length(Buffer) div SizeOf(Char)) - 1;
          if (LMaxChars >= 0) and (LL > LMaxChars) then
            LL := LMaxChars;

          FillChar(Buffer[0], (LL + 1) * SizeOf(Char), 0);
          if LL > 0 then
            Move(PChar(LStr)^, Buffer[0], LL * SizeOf(Char));
        end;
      tcMemo:
        begin
          // 메모는 고정 IO 버퍼에 담지 않고 CreateBlobStream 으로 접근한다.
          //   여기서는 null 여부(Result)만 이미 반영했으므로 버퍼는 건드리지 않는다.
          Exit;
        end;
      tcBlob:
        if FSchema[LIdx].DataType in [ftBytes, ftVarBytes] then
        begin
          // ftBytes/ftVarBytes 는 TBinaryField 파생(TBlobField 아님) — CreateBlobStream 을
          //   거치지 않고 고정 IO 버퍼로 직접 오간다(RTL DataConvert 계약과 동일 포맷).
          var LRawBytes := VariantToBytes(V);
          if FSchema[LIdx].DataType = ftBytes then
          begin
            // NativeFormat=False 경유(AsBytes/AsByteArray)에서는 Buffer 가 데이터셋 공용
            //   FIOTempBuffer(전체 필드 중 최대 크기)라 Length(Buffer) 가 이 필드의 실제
            //   DataSize 보다 클 수 있다 — Field.DataSize 로 명확히 클램프한다.
            var LCap := Min(Field.DataSize, Length(Buffer));
            FillChar(Buffer[0], LCap, 0);
            if Length(LRawBytes) > 0 then
              Move(LRawBytes[0], Buffer[0], Min(Length(LRawBytes), LCap));
          end
          else
          begin
            // ftVarBytes — 버퍼 = Word 길이 프리픽스 + 바이트
            var LLen: Word := Max(0, Min(Length(LRawBytes), Length(Buffer) - SizeOf(Word)));
            PWord(@Buffer[0])^ := LLen;
            if LLen > 0 then
              Move(LRawBytes[0], Buffer[SizeOf(Word)], LLen);
          end;
        end
        else
        begin
          // 진짜 BLOB — 고정 IO 버퍼에 담지 않고 CreateBlobStream 으로 접근한다.
          Exit;
        end;
      tcBcd:
        begin
          // ftFmtBcd — IO 버퍼는 TBcd 그대로(TFMTBCDField.GetValue 가 NativeFormat=True 로 직접 조회)
          var LBcd: TBcd;
          if not TryStrToBcd(VarToStr(V), LBcd, TFormatSettings.Invariant) then
            LBcd := NullBcd;
          PBcd(@Buffer[0])^ := LBcd;
        end;
      tcInteger:
        case FSchema[LIdx].DataType of
          ftLargeInt:
            PInt64(@Buffer[0])^ := VarAsType(V, varInt64);
          ftSmallint:
            PSmallInt(@Buffer[0])^ := VarAsType(V, varSmallInt);
          ftWord:
            PWord(@Buffer[0])^ := VarAsType(V, varWord);
          ftByte:
            PByte(@Buffer[0])^ := VarAsType(V, varByte);
          ftShortint:
            PShortInt(@Buffer[0])^ := VarAsType(V, varShortInt);
          ftLongWord:
            PCardinal(@Buffer[0])^ := VarAsType(V, varLongWord);
        else
          // ftInteger / ftAutoInc — 4바이트
          PInteger(@Buffer[0])^ := VarAsType(V, varInteger);
        end;
      tcFloat:
        if FSchema[LIdx].DataType = TFieldType.ftSingle then
          PSingle(@Buffer[0])^ := VarAsType(V, varSingle)
        else
          PDouble(@Buffer[0])^ := VarAsType(V, varDouble);
      tcCurrency:
        if FSchema[LIdx].DataType = ftBCD then
          // TBCDField 의 버퍼는 Currency 다(DataSize 8) — TBcd 를 쓰면 버퍼를 넘는다.
          PCurrency(@Buffer[0])^ := VarAsType(V, varCurrency)
        else
          // TCurrencyField 는 TFloatField 파생 — IO 버퍼는 Double
          PDouble(@Buffer[0])^ := VarAsType(V, varDouble);
      tcDateTime:
        case FSchema[LIdx].DataType of
          ftDate:
            PInteger(@Buffer[0])^ := DateTimeToTimeStamp(VarToDateTime(V)).Date;
          ftTime:
            PInteger(@Buffer[0])^ := DateTimeToTimeStamp(VarToDateTime(V)).Time;
          ftTimeStamp:
            // TSQLTimeStampField 는 GetValue 가 NativeFormat=True 로 직접 조회 — 버퍼는 TSQLTimeStamp
            PSQLTimeStamp(@Buffer[0])^ := DateTimeToSQLTimeStamp(VarToDateTime(V));
        else
          PDouble(@Buffer[0])^ := TimeStampToMSecs(DateTimeToTimeStamp(VarToDateTime(V)));
        end;
      tcBoolean:
        PWordBool(@Buffer[0])^ := VarAsType(V, varBoolean);
    else
      Result := False;
    end;
  except
    on EVariantError do
      // 스키마 타입과 실제 Variant 타입 불일치 — Null 로 graceful 처리
      Result := False;
    on EConvertError do
      Result := False;
    on EOverflow do
      Result := False;
  end;
end;

procedure TCustomMemoryDataSet.SetFieldData(Field: TField; Buffer: TValueBuffer);
var
  LIdx: Integer;
  V: Variant;
  LTS: TTimeStamp;
begin
  // calc(Calculated/Lookup) 필드 — GetFieldData 와 대칭. OnCalcFields 핸들러
  //   또는 TField.CalcLookupValue(Lookup 필드)가 dsCalcFields 상태에서 호출한다.
  if Field.FieldKind in [fkCalculated, fkLookup] then
  begin
    WriteCalcField(Field, Buffer);
    Exit;
  end;

  LIdx := SchemaFieldIndex(Field);
  if (LIdx < 0) or (LIdx >= Length(FSchema)) then
  begin
    Exit;
  end;

  if Buffer = nil then
    V := Null
  else
  if (Field is TStringField) and not (Field is TWideStringField) and (FSchema[LIdx].DataType <> ftGuid) and
     (SchemaTypeClass(FSchema[LIdx].DataType) = tcString) then
  begin
    var LNarrow := RawByteString(PAnsiChar(@Buffer[0]));
    SetCodePage(LNarrow, TStringField(Field).CodePage, False);
    V := UnicodeString(LNarrow);
  end
  else
    case SchemaTypeClass(FSchema[LIdx].DataType) of
      tcString:
        // TGuidField(TStringField 파생)는 AnsiString 기반 1바이트 IO 버퍼를 사용한다
        // (다른 tcString 계열은 ftWideString/ftFixedWideChar 로 정규화되어 2바이트 버퍼).
        if FSchema[LIdx].DataType = ftGuid then
          V := string(AnsiString(PAnsiChar(@Buffer[0])))
        else
          V := string(PChar(@Buffer[0]));
      tcMemo:
        // 메모는 CreateBlobStream 경로로만 갱신 — 이 고정 IO 버퍼 경로 대상이 아님
        V := Null;
      tcBlob:
        if FSchema[LIdx].DataType in [ftBytes, ftVarBytes] then
        begin
          // ftBytes/ftVarBytes 는 TBinaryField 파생(TBlobField 아님) — 고정 IO 버퍼에서 직접 읽는다.
          var LRawBytes: TBytes;
          if FSchema[LIdx].DataType = ftBytes then
          begin
            // NativeFormat=False 경유(AsBytes:=)에서는 Buffer 가 데이터셋 공용 FIOTempBuffer 라
            //   Length(Buffer) 가 이 필드의 실제 DataSize 보다 클 수 있다(잔여 바이트는 다른
            //   필드의 잔재) — Field.DataSize 로 명확히 클램프해야 한다.
            var LCount := Min(Field.DataSize, Length(Buffer));
            SetLength(LRawBytes, LCount);
            if LCount > 0 then
              Move(Buffer[0], LRawBytes[0], LCount);
          end
          else
          begin
            // ftVarBytes — 버퍼 = Word 길이 프리픽스 + 바이트
            var LLen: Word := PWord(@Buffer[0])^;
            SetLength(LRawBytes, LLen);
            if LLen > 0 then
              Move(Buffer[SizeOf(Word)], LRawBytes[0], LLen);
          end;
          V := BytesToVariant(LRawBytes);
        end
        else
          // 진짜 BLOB — CreateBlobStream 경로로만 갱신, 이 고정 IO 버퍼 경로 대상이 아님
          V := Null;
      tcBcd:
        // 주의: 이 클래스의 메서드에서 Data.DB.… 라고 쓰면 Data 속성으로 읽혀 실행할 때 예외가 난다.
        // ftFmtBcd — IO 버퍼는 TBcd 그대로. 셀은 정규화 문자열(BcdToStr Invariant)로 보존한다.
        V := BcdToStr(PBcd(@Buffer[0])^, TFormatSettings.Invariant);
      tcInteger:
        case FSchema[LIdx].DataType of
          ftLargeInt:
            V := PInt64(@Buffer[0])^;
          ftSmallint:
            V := PSmallInt(@Buffer[0])^;
          ftWord:
            V := PWord(@Buffer[0])^;
          ftByte:
            V := PByte(@Buffer[0])^;
          ftShortint:
            V := PShortInt(@Buffer[0])^;
          ftLongWord:
            V := PCardinal(@Buffer[0])^;
        else
          // ftInteger / ftAutoInc — 4바이트
          V := PInteger(@Buffer[0])^;
        end;
      tcFloat:
        if FSchema[LIdx].DataType = TFieldType.ftSingle then
          V := PSingle(@Buffer[0])^
        else
          V := PDouble(@Buffer[0])^;
      tcCurrency:
        if FSchema[LIdx].DataType = ftBCD then
          // TBCDField 의 버퍼는 Currency 다(DataSize 8).
          V := PCurrency(@Buffer[0])^
        else
          // TCurrencyField 는 TFloatField 파생 — IO 버퍼는 Double. 셀은 varCurrency 로 보존한다.
          V := FloatToCurr(PDouble(@Buffer[0])^);
      tcDateTime:
        case FSchema[LIdx].DataType of
          ftDate:
            begin
              LTS.Date := PInteger(@Buffer[0])^;
              LTS.Time := 0;
              V := TimeStampToDateTime(LTS);
            end;
          ftTime:
            V := PInteger(@Buffer[0])^ / MSecsPerDay;
          ftTimeStamp:
            // TSQLTimeStampField 는 값 갱신이 NativeFormat=True 로 직접 — 버퍼는 TSQLTimeStamp
            V := SQLTimeStampToDateTime(PSQLTimeStamp(@Buffer[0])^);
        else
          V := TimeStampToDateTime(MSecsToTimeStamp(PDouble(@Buffer[0])^));
        end;
      tcBoolean:
        V := PWordBool(@Buffer[0])^;
    else
      V := Null;
    end;

  StoreEditValue(Field, LIdx, V);
end;

procedure TCustomMemoryDataSet.StoreEditValue(AField: TField; AFieldIdx: Integer; const AValue: Variant);
begin
  if State = dsInternalCalc then
  begin
    StoreInternalCalc(AFieldIdx, AValue);
    Exit;
  end;

  // OnCalcFields 가 State 를 가리지 않고 모두 셈할 때 — 저장하는 것은 dsInternalCalc 에서만 받는다
  if (State = dsCalcFields) and (AField.FieldKind = fkInternalCalc) then
  begin
    Exit;
  end;

  if State = dsSetKey then
  begin
    StoreKeyValue(AFieldIdx, AValue);
  end;

  // 편집 중이면 FEditRow 갱신
  if FEditActive and (State in [dsEdit, dsInsert, dsNewValue]) then
  begin
    if Length(FEditRow) <> Length(FSchema) then
      SetLength(FEditRow, Length(FSchema));
    var LBefore := FEditRow[AFieldIdx];
    var LWasUnset := (AFieldIdx <= High(FEditUnset)) and FEditUnset[AFieldIdx];
    FEditRow[AFieldIdx] := AValue;
    if AFieldIdx <= High(FEditUnset) then
    begin
      FEditUnset[AFieldIdx] := False;
    end;

    try
      ValidateNewValue(AField);
      if FEditActive then
      begin
        CheckFieldConstraint(AField);
      end;
    except
      if FEditActive and (AFieldIdx <= High(FEditRow)) then
      begin
        FEditRow[AFieldIdx] := LBefore;
        if AFieldIdx <= High(FEditUnset) then
        begin
          FEditUnset[AFieldIdx] := LWasUnset;
        end;
      end;

      raise;
    end;

    // OnValidate 가 편집을 끝냈으면(Cancel) 알릴 변경이 없다
    if not FEditActive then
    begin
      Exit;
    end;

    // RTL TDataSet 계약: 필드에 값을 쓰면 Modified 를 세워야 한다. 그래야 CheckBrowseMode 가
    //   스크롤 시 Post 로 확정한다(미호출 시 Modified=False → Cancel → 편집 조용히 폐기).
    SetModified(True);
  end;

  if State in [dsEdit, dsInsert, dsCalcFields, dsSetKey] then
    DataEvent(deFieldChange, NativeInt(AField));
end;

// ftCurrency·ftFloat 필드의 IO 버퍼는 Double 이라 큰 금액의 소수가 틀어진다 — 저장소에 있는 금액을 그대로 건넨다.
function TCustomMemoryDataSet.GetFieldCurrency(Field: TField; out Value: Currency): Boolean;
begin
  Value := 0;
  if Field.FieldKind in [fkCalculated, fkLookup] then
  begin
    Exit(False);
  end;

  var LIdx := SchemaFieldIndex(Field);
  if (LIdx < 0) or (LIdx >= Length(FSchema)) then
  begin
    Exit(False);
  end;

  var LTypeClass := SchemaTypeClass(FSchema[LIdx].DataType);
  if not (LTypeClass in [tcFloat, tcCurrency]) then
  begin
    Exit(False);
  end;

  // GetFieldData 의 핫패스와 같은 조건
  if ReadsStoredRow then
  begin
    var LRawIdx := ActiveRawRow;
    if (LRawIdx >= 0) and (LRawIdx < FStore.RowCount) then
    begin
      if FStore.IsNull(LRawIdx, LIdx) then
        Exit(False);

      if LTypeClass = tcCurrency then
      begin
        Value := FStore.GetCurrency(LRawIdx, LIdx);
        Exit(True);
      end;

      Exit(FStore.TryGetExactAmount(LRawIdx, LIdx, Value));
    end;
  end;

  var LCell := GetActiveFieldValue(LIdx);
  Result := VarType(LCell) = varCurrency;
  if Result then
    Value := TVarData(LCell).VCurrency;
end;

function TCustomMemoryDataSet.SetFieldCurrency(Field: TField; const Value: Currency): Boolean;
begin
  Result := False;
  if Field.FieldKind in [fkCalculated, fkLookup] then
  begin
    Exit;
  end;

  var LIdx := SchemaFieldIndex(Field);
  if (LIdx < 0) or (LIdx >= Length(FSchema)) then
  begin
    Exit;
  end;

  // 실수 필드의 셀은 Double 이다 — Double 로 되돌아오는 금액은 하던 대로 쓰게 둔다.
  var LTypeClass := SchemaTypeClass(FSchema[LIdx].DataType);
  if (LTypeClass = tcCurrency) or ((LTypeClass = tcFloat) and not CurrFitsFloat(Value)) then
  begin
    StoreEditValue(Field, LIdx, Value);
    Result := True;
  end;
end;

function TCustomMemoryDataSet.GetBlobFieldBytes(AFieldIdx: Integer): TBytes;
var
  V: Variant;
begin
  V := GetActiveFieldValue(AFieldIdx);

  // ftMemo/ftWideMemo — 셀은 일반 string variant 로 보관되므로 TWideMemoField 가 기대하는
  //   인코딩(UTF-16LE)으로 직접 변환한다(VariantToBytes 의 UTF-8 텍스트 폴백과는 다름).
  if (AFieldIdx >= 0) and (AFieldIdx < Length(FSchema)) and
     (SchemaTypeClass(FSchema[AFieldIdx].DataType) = tcMemo) then
  begin
    Exit(TEncoding.Unicode.GetBytes(VarToStr(V)));
  end;

  Result := VariantToBytes(V);
end;

procedure TCustomMemoryDataSet.SetBlobFieldBytes(AField: TField; AFieldIdx: Integer; const ABytes: TBytes);
begin
  if (AFieldIdx < 0) or (AFieldIdx >= Length(FSchema)) then
  begin
    Exit;
  end;

  if (State = dsInternalCalc) or FEditActive and (State in [dsEdit, dsInsert]) then
  begin
    if ABytes = nil then
      StoreEditValue(AField, AFieldIdx, Null)
    else
    if SchemaTypeClass(FSchema[AFieldIdx].DataType) = tcMemo then
      StoreEditValue(AField, AFieldIdx, TEncoding.Unicode.GetString(ABytes))
    else
      StoreEditValue(AField, AFieldIdx, BytesToVariant(ABytes));
  end;
end;

function TCustomMemoryDataSet.CreateBlobStream(Field: TField; Mode: TBlobStreamMode): TStream;
begin
  if Mode <> bmRead then
  begin
    CheckWriting(Field);
  end;

  var LIdx := SchemaFieldIndex(Field);
  Result := TMemoryBlobStream.Create(Self, Field, LIdx, Mode, (Field is TMemoField) and (LIdx >= 0) and
    (SchemaTypeClass(FSchema[LIdx].DataType) = tcMemo));
end;

{$ENDREGION}

{$REGION 'Edit / Delta'}

procedure TCustomMemoryDataSet.SnapshotOriginalIfFirst(ARawRowIdx: Integer);
var
  LStatus: TRowUpdateStatus;
begin
  if not FLogChanges then
  begin
    Exit;   // 추적 중단 — 스냅샷 불필요(모든 호출처 일괄 게이트)
  end;

  if FOriginal.ContainsKey(ARawRowIdx) then
  begin
    Exit;
  end;

  LStatus := FRowStatus[ARawRowIdx];
  if LStatus = susInserted then
  begin
    Exit;  // 신규 행은 스냅샷 불필요
  end;

  FOriginal.Add(ARawRowIdx, FStore.ExtractRow(ARawRowIdx));
end;

procedure TCustomMemoryDataSet.JournalAppend(AKind: TRowChangeKind; ARawRowIdx: Integer;
  APrevStatus: TRowUpdateStatus; const ABefore: TMemoryRow);
var
  LEntry: TChangeEntry;
begin
  if not FLogChanges then
  begin
    Exit;
  end;

  LEntry.Seq := NextSeqValue;   // F2: 클론이면 원본 카운터 라우팅(원본/클론 교차 편집 시 Seq 중복 방지)
  LEntry.RawRowIdx := ARawRowIdx;
  LEntry.Kind := AKind;
  LEntry.PrevStatus := APrevStatus;
  if Length(ABefore) > 0 then
  begin
    SetLength(LEntry.BeforeValues, Length(ABefore));
    for var I := 0 to High(ABefore) do
    begin
      LEntry.BeforeValues[I] := ABefore[I];
    end;
  end
  else
  begin
    LEntry.BeforeValues := nil;
  end;

  LEntry.BeforeUnset := nil;
  FUnset.TryGetValue(ARawRowIdx, LEntry.BeforeUnset);
  FJournal.Add(LEntry);
end;

procedure TCustomMemoryDataSet.KeepUnset(ARawRowIdx: Integer; const AUnset: TArray<Boolean>; const ARow: TMemoryRow);
begin
  var LKept: TArray<Boolean> := nil;
  for var I := 0 to High(AUnset) do
  begin
    // 번호를 받은 필드는 비어 있지 않다
    if AUnset[I] and VarIsNull(ARow[I]) then
    begin
      SetLength(LKept, Length(AUnset));
      LKept[I] := True;
    end;
  end;

  if LKept = nil then
  begin
    FUnset.Remove(ARawRowIdx);
  end
  else
  begin
    FUnset.AddOrSetValue(ARawRowIdx, LKept);
  end;
end;

procedure TCustomMemoryDataSet.DoImmediateFlush(AKind: TRowChangeKind; ARawRowIdx: Integer;
  const AOldRow: TMemoryRow; var ANewRow: TMemoryRow);
begin
  // 기본은 no-op — write-through 없이 순수 메모리 동작. TQuery 즉시 모드가 override 한다.
end;

procedure TCustomMemoryDataSet.InternalEdit;
var
  LRawIdx: Integer;
begin
  inherited;
  if (FCurrentRecord >= 0) and (FCurrentRecord < FVisible.Count) and
     (FRowStatus[FVisible[FCurrentRecord]] = susDeleted) then
  begin
    raise EDatabaseError.Create(SRes(@SDeletedRowNotEditable));
  end;

  if (FCurrentRecord < 0) or (FCurrentRecord >= FVisible.Count) then
  begin
    Exit;
  end;

  LRawIdx := FVisible[FCurrentRecord];
  SnapshotOriginalIfFirst(LRawIdx);

  // FEditRow 초기화 — 현재 값으로
  FEditRow := FStore.ExtractRow(LRawIdx);
  FEditUnset := nil;
  var LUnset: TArray<Boolean>;
  if FUnset.TryGetValue(LRawIdx, LUnset) then
  begin
    FEditUnset := Copy(LUnset);
  end;

  FEditActive := True;
  FEditNew := False;
end;

procedure TCustomMemoryDataSet.InternalInsert;
begin
  inherited;

  // 핫패스 — MakeDefaultRow(행마다 SetLength 신규 할당) 대신 인스턴스 보유 버퍼(FEditRow)를
  //   재사용한다. InternalPost/InternalCancel 이 더 이상 FEditRow 를 nil 로 비우지 않으므로
  //   (아래 참조) 길이가 이미 스키마와 같으면 재할당 없이 셀만 Null 로 클리어한다. 스키마 변경
  //   직후 등 길이가 다를 때만(최초 1회 포함) 재할당한다. FEditRow 는 FEditActive 가드 없이는
  //   어디서도 읽지 않으므로(전 소비처 확인됨) 이전 편집 잔여값이 남아 있어도 관찰되지 않는다.
  if Length(FEditRow) <> Length(FSchema) then
  begin
    SetLength(FEditRow, Length(FSchema));
  end;

  for var I := 0 to High(FEditRow) do
  begin
    FEditRow[I] := Null;
  end;

  FEditActive := True;
  FEditNew := True;
end;

procedure TCustomMemoryDataSet.DoOnNewRecord;
begin
  { 늘 비운다 — AddRecord 가 예외로 끝나면 Cancel 을 거치지 않아 FEditActive 가 켜진 채 남고 옛 값이 섞인다.
    일반 Insert 는 InternalInsert 가 막 비운 뒤라 같은 결과다. }
  if State = dsInsert then
  begin
    if Length(FEditRow) <> Length(FSchema) then
    begin
      SetLength(FEditRow, Length(FSchema));
    end;

    SetLength(FEditUnset, Length(FEditRow));
    for var I := 0 to High(FEditRow) do
    begin
      FEditRow[I] := Null;
      FEditUnset[I] := True;
    end;

    FEditActive := True;
    FEditNew := True;

    // 디테일의 새 행은 마스터 키를 갖고 시작한다 — 델파이처럼 OnNewRecord 앞이라, 처리기가 준 값이 남는다.
    if FMasterFilterActive then
    begin
      for var K := 0 to High(FMasterFieldIdx) do
      begin
        FEditRow[FMasterFieldIdx[K]] := FMasterValues[K];
        FEditUnset[FMasterFieldIdx[K]] := False;
      end;

      GetCalcFields(TRecBuf(ActiveBuffer));
    end;

    AssignDefaultExpressions(Self);
    CalcInternalOfEdit;
  end;

  inherited;
end;

procedure TCustomMemoryDataSet.InternalAddRecord(Buffer: TRecBuf; Append: Boolean);
begin
  { AddRecord 는 State = dsInsert 로 두고 부른다 — 일반 Post 와 같은 길로 넣는다(이 데이터셋의 Insert 도 끝에 붙인다). }
  InternalPost;
end;

procedure TCustomMemoryDataSet.InternalPost;
var
  LRawIdx: Integer;
  LCopy: TMemoryRow;
  LMark: Int64;
begin
  CalcInternalOfEdit;
  inherited;   // Required 필드가 비었으면 여기서 멈춘다
  CheckRowConstraints(Self);
  var LChangedRow := -1;
  LMark := 0;

  LockData;
  try
    case State of
      dsInsert:
        begin
          SetLength(LCopy, Length(FSchema));
          for var I := 0 to High(LCopy) do
            LCopy[I] := FEditRow[I];
          ApplyAutoInc(LCopy);
          CheckUnique(LCopy, nil);
          // 엔진 반영 직전 write-through 훅 — 실패 시 예외가 전파되어 삽입이 중단된다.
          DoImmediateFlush(ckInsert, -1, nil, LCopy);
          FStore.AppendRow(LCopy);
          if FLogChanges then
          begin
            FRowStatus.Add(susInserted);
            JournalAppend(ckInsert, FStore.RowCount - 1, susUnmodified, nil);
            KeepUnset(FStore.RowCount - 1, FEditUnset, LCopy);
          end
          else
          begin
            FRowStatus.Add(susUnmodified);
          end;
          NoteUnique(LCopy, nil);
          RecalcInternalRow(FStore.RowCount - 1);   // 번호와 서버가 넣은 기본값까지 본 값으로
          LMark := BeginRowChange(-1);
          RebuildVisibleAfterAppend(FStore.RowCount - 1);
          LChangedRow := FStore.RowCount - 1;

          // 넣은 행에 선다 — 필터 등으로 보이지 않으면 있던 자리에 둔다.
          var LNewPlace := FindVisible(FStore.RowCount - 1);
          if LNewPlace >= 0 then
          begin
            FCurrentRecord := LNewPlace;
          end;
        end;
      dsEdit:
        begin
          if (FCurrentRecord < 0) or (FCurrentRecord >= FVisible.Count) then
          begin
            Exit;
          end;

          LRawIdx := FVisible[FCurrentRecord];
          // FEditRow → FStore[idx]
          SetLength(LCopy, Length(FSchema));
          for var I := 0 to High(LCopy) do
            LCopy[I] := FEditRow[I];

          // 엔진 반영 직전 write-through 훅 — 실패 시 예외가 전파되어 수정이 중단된다.
          var LOldRow := FStore.ExtractRow(LRawIdx);
          CheckUnique(LCopy, LOldRow);
          DoImmediateFlush(ckModify, LRawIdx, LOldRow, LCopy);
          AdvanceAutoIncPast(LCopy);
          LMark := BeginRowChange(LRawIdx);
          LChangedRow := LRawIdx;

          if FLogChanges then
          begin
            var LPrevStatus := FRowStatus[LRawIdx];
            FStore.SetRow(LRawIdx, LCopy);
            if LPrevStatus = susUnmodified then
              FRowStatus[LRawIdx] := susModified;
            JournalAppend(ckModify, LRawIdx, LPrevStatus, LOldRow);
            KeepUnset(LRawIdx, FEditUnset, LCopy);
          end
          else
          begin
            FStore.SetRow(LRawIdx, LCopy);
          end;
          // Inserted/Modified 는 유지
          NoteUnique(LCopy, LOldRow);
          RecalcInternalRow(LRawIdx);

          // 고친 행 하나만 제자리로 옮기고 커서가 따라간다. 보기에서 벗어났으면 있던 자리에 둔다.
          PlaceRow(LRawIdx, FCurrentRecord);
          var LPlace := FindVisible(LRawIdx);
          if LPlace >= 0 then
          begin
            FCurrentRecord := LPlace;
          end
          else
          if FCurrentRecord >= FVisible.Count then
          begin
            FCurrentRecord := FVisible.Count - 1;
          end;
        end;
    end;
    NotifyClones;   // 공유 데이터 코어 편집 전파(Insert/Edit) — 원본/클론이 없으면 no-op

    // 편집 상태 정리는 RecalcAggregates 예외 여부와 무관하게 반드시 실행한다 — 데이터(FStore)는
    //   이미 커밋됐으므로, 뒤이은 RecalcAggregates 가 예외를 던져도(예: FieldName 오타) FEditActive/
    //   FEditRow 가 dsEdit/dsInsert 상태로 잔존해 Cancel 도 롤백 못 하는 계약 파손을 막는다.
    //   집계 예외 자체는 아래에서 그대로 전파(사용자가 원인 인지).
    // 주의: FEditRow 는 더 이상 여기서 nil 로 비우지 않는다 — 다음 InternalInsert 가 버퍼 인스턴스를
    //   재사용한다(FEditActive=False 인 동안은 어디서도 FEditRow 를 읽지 않음, 전 소비처 확인됨).
    FEditActive := False;
    if LChangedRow >= 0 then
    begin
      EndRowChange(LChangedRow, LMark);
    end;
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.InternalCancel;
var
  LRawIdx: Integer;
begin
  // 첫 편집(Edit)이 Post 없이 취소된 경우 — InternalEdit 가 선제로 떠둔 스냅샷을 철회한다.
  //   행 상태가 여전히 susUnmodified 라는 것은 이번 Edit 가 그 행의 최초 변경 시도였다는 뜻
  //   (이미 susModified/susDeleted 면 스냅샷은 선행 변경의 원본이므로 유지).
  //   철회하지 않으면 스키마 변경(AddField/DeleteField) 후 stale 스냅샷이 CancelUpdates 에서
  //   구 스키마 모양 배열을 복원해 행 형상 불변식을 깨뜨린다.
  if FEditActive and (State = dsEdit) and
     (FCurrentRecord >= 0) and (FCurrentRecord < FVisible.Count) then
  begin
    LRawIdx := FVisible[FCurrentRecord];
    if FRowStatus[LRawIdx] = susUnmodified then
    begin
      FOriginal.Remove(LRawIdx);
    end;
  end;

  // 주의: FEditRow 는 더 이상 여기서 nil 로 비우지 않는다(InternalPost 와 동일 이유 — 재사용 버퍼).
  FEditActive := False;
  inherited;
end;

procedure TCustomMemoryDataSet.InternalDelete;
var
  LRawIdx: Integer;
begin
  LockData;
  try
    if (FCurrentRecord >= 0) and (FCurrentRecord < FVisible.Count) and
       (FRowStatus[FVisible[FCurrentRecord]] = susDeleted) then
    begin
      raise EDatabaseError.Create(SRes(@SDeletedRowNotEditable));
    end;

    if (FCurrentRecord < 0) or (FCurrentRecord >= FVisible.Count) then
    begin
      Exit;
    end;

    LRawIdx := FVisible[FCurrentRecord];

    // 엔진 반영 직전 write-through 훅 — 실패 시 예외가 전파되어 삭제가 중단된다.
    //   var 파라미터 요구로 nil 행을 지역 변수로 넘긴다(ckDelete 는 새 값 없음).
    var LNilRow: TMemoryRow := nil;
    DoImmediateFlush(ckDelete, LRawIdx, FStore.ExtractRow(LRawIdx), LNilRow);

    if not FLogChanges then
    begin
      // 추적 없음 — 물리 제거. 뒤 행들의 raw index 가 하나씩 당겨진다.
      var LPlainMark := BeginRowChange(LRawIdx);
      FStore.DeleteRow(LRawIdx);
      FRowStatus.Delete(LRawIdx);
      FVisible.Delete(FCurrentRecord);
      if LRawIdx < FStore.RowCount then
      begin
        for var I := 0 to FVisible.Count - 1 do
        begin
          if FVisible[I] > LRawIdx then
          begin
            FVisible[I] := FVisible[I] - 1;
          end;
        end;
      end;

      if FCurrentRecord >= FVisible.Count then
      begin
        FCurrentRecord := FVisible.Count - 1;
      end;

      NotifyClones;   // 공유 데이터 코어 편집 전파(물리 삭제) — 원본/클론이 없으면 no-op
      EndRowChange(-1, LPlainMark);
      Exit;
    end;

    var LMark := BeginRowChange(LRawIdx);
    MarkRowDeleted(LRawIdx);

    if susDeleted in FStatusFilter then
    begin
      RebuildView;   // 삭제행 유지 표시
    end
    else
    begin
      FVisible.Delete(FCurrentRecord);
    end;

    if FCurrentRecord >= FVisible.Count then
      FCurrentRecord := FVisible.Count - 1;

    NotifyClones;   // 공유 데이터 코어 편집 전파(논리 삭제) — 원본/클론이 없으면 no-op
    EndRowChange(-1, LMark);
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.MarkRowDeleted(ARawRowIdx: Integer);
begin
  JournalAppend(ckDelete, ARawRowIdx, FRowStatus[ARawRowIdx], FStore.ExtractRow(ARawRowIdx));

  if FRowStatus[ARawRowIdx] = susInserted then
  begin
    // 갓 삽입한 행을 다시 삭제 = insert→delete phantom. susDeleted 로 마킹하되 원본 스냅샷은
    //   없으므로(FOriginal 미보유) IsCountedChange 가 델타/ChangeCount 에서 완전 제외한다.
    //   (susDeleted 로 두면 MergeChangeLog/CancelUpdates 가 물리 제거로 안전하게 정리한다.)
    FOriginal.Remove(ARawRowIdx);
  end
  else
  begin
    SnapshotOriginalIfFirst(ARawRowIdx);
  end;

  ReleaseUnique(ARawRowIdx);
  FRowStatus[ARawRowIdx] := susDeleted;
end;

function TCustomMemoryDataSet.IsCountedChange(ARawRowIdx: Integer): Boolean;
begin
  case FRowStatus[ARawRowIdx] of
    susUnmodified:
      Result := False;
    susDeleted:
      // 원본 스냅샷이 없는 삭제 = insert→delete phantom(같은 세션 내 삽입 후 삭제).
      //   DB 에 반영할 것이 없으므로(그리고 OriginalValues=nil 이라 델타 조립 시 AV) 제외.
      Result := FOriginal.ContainsKey(ARawRowIdx);
  else
    Result := True;   // susModified / susInserted
  end;
end;

function TCustomMemoryDataSet.Aggregate(AKind: TAggregateKind; const AFieldName: string): Variant;
begin
  var LIdx := FindFieldIndex(AFieldName);
  if LIdx < 0 then
  begin
    raise EDatabaseError.Create(SRes(@SAggregateFieldNotFound, [AFieldName]));
  end;

  var LItem := TAggregateItem.Create(nil);
  try
    LItem.Kind := AKind;
    LItem.FieldName := AFieldName;
    var LTotals := TAggregateTotals(CreateTotals(LItem));
    try
      for var LRawIdx in FVisible do
      begin
        LTotals.Count(FStore, LRawIdx, '', 1);
      end;

      Result := LTotals.ValueOf('');
    finally
      LTotals.Free;
    end;
  finally
    LItem.Free;
  end;
end;

// N>0 그룹 집계용 그룹키 결합 — FSortKeys 선두 ALevel 개 키의 값을 CellToText 로 직렬화해 이어붙인다.
//   NULL 셀은 #0(값에 나타나지 않는 제어문자) 마커로 표시하고, 키 사이는 #1 로 구분한다(둘 다
//   CellToText 결과에 나타나지 않으므로 결합 충돌이 없다).
function TCustomMemoryDataSet.ActiveSortKeyCount: Integer;
begin
  Result := Length(FSortKeys);
end;

function TCustomMemoryDataSet.BuildGroupKey(ARawRowIdx: Integer; ALevel: Integer): string;
begin
  var LSb := TStringBuilder.Create;
  try
    // 이중 방어 — 정상 경로(RecalcAggregates)는 호출 전 범위를 확인하지만, ALevel 이 FSortKeys
    //   길이를 넘는 값으로 들어와도(방어적 클램프) 범위초과 액세스 없이 앞부분만 키로 사용한다.
    var LLevel := ALevel;
    if LLevel > Length(FSortKeys) then
    begin
      LLevel := Length(FSortKeys);
    end;

    for var K := 0 to LLevel - 1 do
    begin
      if K > 0 then
      begin
        LSb.Append(#1);
      end;

      var LVal := FStore.GetCellVariant(ARawRowIdx, FSortKeys[K].FieldIdx);
      if VarIsNull(LVal) or VarIsEmpty(LVal) then
      begin
        LSb.Append(#0);
      end
      else
      begin
        // 대소문자를 가리지 않는 인덱스에서는 'a' 와 'A' 가 한 그룹이다
        var LText := CellToText(FSortKeys[K].FieldIdx, LVal);
        LSb.Append(if FSortKeys[K].CaseInsensitive then AnsiUpperCase(LText) else LText);
      end;
    end;
    Result := LSb.ToString;
  finally
    LSb.Free;
  end;
end;

function TCustomMemoryDataSet.AggregateIsUsed(AItem: TAggregateItem): Boolean;
begin
  Result := FAggregatesActive and AItem.Active and AItem.IsDefined and (FCursorOpen or (Length(FSchema) > 0)) and
    (AItem.GroupingLevel >= 0) and (AItem.GroupingLevel <= Length(FSortKeys)) and
    ((AItem.IndexName = '') or SameText(AItem.IndexName, FIndexName));
end;

function TCustomMemoryDataSet.IsFieldTotals(AItems: TAggregates): Boolean;
begin
  Result := AItems = FFieldTotals;
end;

{ 항목의 식을 읽는다. 읽을 수 없으면 예외 }
function TCustomMemoryDataSet.CreateTotals(AItem: TAggregateItem): TObject;

  function TypeOfField: TFunc<Integer, TFieldType>;
  begin
    Result :=
      function(AIdx: Integer): TFieldType
      begin
        Result := FSchema[AIdx].DataType;
      end;
  end;

begin
  if Trim(AItem.Expression) <> '' then
  begin
    Result := TAggregateTotals.Create(TFilterExpr.CreateTotal(AItem.Expression,
      function(AName: string): Integer
      begin
        Result := FindFieldIndex(AName);
      end, TypeOfField));
    TAggregateTotals(Result).Level := AItem.GroupingLevel;
    Exit;
  end;

  var LFieldIdx := FindFieldIndex(AItem.FieldName);
  if LFieldIdx < 0 then
  begin
    raise EDatabaseError.Create(SRes(@SAggregatesFieldNotFound, [AItem.FieldName, AItem.Name]));
  end;

  var LClass := SchemaTypeClass(FSchema[LFieldIdx].DataType);
  if LClass = tcDataSet then
  begin
    raise EDatabaseError.Create(SRes(@SNestedDataSetFieldNotAggregatable, [FSchema[LFieldIdx].Name]));
  end;

  Result := TAggregateTotals.CreateForField(TFilterExpr.CreateFieldTotal(AItem.Kind, LFieldIdx, TypeOfField), AItem.Kind, LClass);
  TAggregateTotals(Result).Level := AItem.GroupingLevel;
end;

{ 보이는 모든 행을 처음부터 센다 }
procedure TCustomMemoryDataSet.CountAll(AItems: TAggregates; ARaiseOnLevelExceeded: Boolean);
begin
  for var I := 0 to AItems.Count - 1 do
  begin
    AItems.Items[I].ClearCache;
  end;

  for var I := 0 to AItems.Count - 1 do
  begin
    var LItem := AItems.Items[I];

    // 무엇을 셀지 아직 정하지 않은 항목(컬렉션 편집기에서 막 추가한 것)은 값이 없을 뿐이다.
    if not LItem.Active or (not LItem.IsDefined and not ARaiseOnLevelExceeded) then
    begin
      Continue;
    end;

    var LTotals := TAggregateTotals(CreateTotals(LItem));
    LItem.Totals := LTotals;
    if (LItem.IndexName <> '') and not SameText(LItem.IndexName, FIndexName) then
    begin
      Continue;   // 그 인덱스를 쓸 때 센다
    end;

    if LItem.GroupingLevel > Length(FSortKeys) then
    begin
      if ARaiseOnLevelExceeded then
      begin
        raise EDatabaseError.Create(SRes(@SAggregatesGroupingLevelExceedsSortKeys,
          [LItem.GroupingLevel, Length(FSortKeys), LItem.Name]));
      end;

      Continue;   // 정렬이 바뀌어 그룹을 나눌 수 없다 — Value 는 Null
    end;

    for var LRawIdx in FVisible do
    begin
      LTotals.Count(FStore, LRawIdx, if LItem.GroupingLevel = 0 then '' else BuildGroupKey(LRawIdx, LItem.GroupingLevel), 1);
    end;
  end;
end;

{ 처음부터 다시 센다 — 보기를 다시 지었을 때. 한 행의 편집은 BeginRowChange·EndRowChange 가 그 행만 센다 }
procedure TCustomMemoryDataSet.RecalcAggregates(ARaiseOnLevelExceeded: Boolean);
begin
  if not FCursorOpen and (Length(FSchema) = 0) then
  begin
    Exit;
  end;

  LockData;
  try
    Inc(FTotalsCounted);
    FRowChanging := False;
    FTotalsStale := True;
    SyncFieldTotals;
    CountAll(FAggregates, ARaiseOnLevelExceeded);
    CountAll(FFieldTotals, False);
    FTotalsStale := False;
  finally
    UnlockData;
  end;

  DoAggregatesUpdated;
end;

procedure TCustomMemoryDataSet.DoAggregatesUpdated;
begin
  for var I := FAggregates.Count - 1 downto 0 do
  begin
    if I < FAggregates.Count then
    begin
      var LItem := FAggregates.Items[I];
      if Assigned(LItem.OnUpdate) and LItem.InUse then
      begin
        LItem.OnUpdate(LItem);
      end;
    end;
  end;
end;

{ 한 행을 모든 집계에 더하거나(1) 뺀다(-1) }
procedure TCustomMemoryDataSet.CountRow(ARawRowIdx, ADirection: Integer);

  procedure CountIn(AItems: TAggregates);
  begin
    for var I := 0 to AItems.Count - 1 do
    begin
      var LItem := AItems.Items[I];
      if (LItem.Totals = nil) or not AggregateIsUsed(LItem) then
      begin
        Continue;
      end;

      TAggregateTotals(LItem.Totals).Count(FStore, ARawRowIdx,
        if LItem.GroupingLevel = 0 then '' else BuildGroupKey(ARawRowIdx, LItem.GroupingLevel), ADirection);
    end;
  end;

begin
  CountIn(FAggregates);
  CountIn(FFieldTotals);
end;

function TCustomMemoryDataSet.BeginRowChange(ARawRowIdx: Integer): Int64;
begin
  Result := FTotalsCounted;
  if not FAggregatesActive or FTotalsStale then
  begin
    Exit;
  end;

  // EndRowChange 까지 가지 못하면(쓰다가 예외) 읽을 때 처음부터 센다
  FTotalsStale := True;
  FRowChanging := True;
  if (ARawRowIdx >= 0) and (FindVisible(ARawRowIdx) >= 0) then
  begin
    CountRow(ARawRowIdx, -1);
  end;
end;

procedure TCustomMemoryDataSet.EndRowChange(ARawRowIdx: Integer; AMark: Int64);
begin
  if not FAggregatesActive or (FTotalsCounted <> AMark) then
  begin
    Exit;
  end;

  FRowChanging := False;
  if (FAggregates.Count = 0) and (AggFields.Count = 0) then
  begin
    FTotalsStale := False;
    Exit;
  end;

  // 그 사이에 정의가 바뀐 항목이 있으면 모두 다시 센다 — 식이 틀렸으면 여기서 알린다
  for var LItems in [FAggregates, FFieldTotals] do
  begin
    for var I := 0 to LItems.Count - 1 do
    begin
      if (LItems.Items[I].Totals = nil) and AggregateIsUsed(LItems.Items[I]) then
      begin
        RecalcAggregates;
        Exit;
      end;
    end;
  end;

  if (ARawRowIdx >= 0) and (FindVisible(ARawRowIdx) >= 0) then
  begin
    CountRow(ARawRowIdx, 1);
  end;

  FTotalsStale := False;
  DoAggregatesUpdated;
end;

function TCustomMemoryDataSet.ShownRow: Integer;
begin
  Result := -1;
  if FFilterRowIdx >= 0 then
  begin
    Result := FFilterRowIdx;
  end
  else
  if State in [dsCalcFields, dsInternalCalc] then
  begin
    if not (FEditNew and CalculatesEdit) then
    begin
      Result := PRowBuffer(Pointer(CalcBuffer)).Row;
    end;
  end
  else
  if FEditActive and FEditNew and (LookedRecNo = 0) then
  begin
    Exit(-1);
  end
  else
  if FCursorOpen and (State <> dsInactive) and (State <> dsOpening) and (BufferCount > 0) then
  begin
    Result := ActiveRawRow;
  end
  else
  begin
    Result := CurrentRawRowIdx;
  end;

  if Result >= FStore.RowCount then
  begin
    Result := -1;
  end;
end;

function TCustomMemoryDataSet.AggregateValueOf(AItem: TAggregateItem): Variant;
begin
  if FTotalsStale then
  begin
    // 행을 고치는 중에 읽었으면(필터 처리기 따위) 이번 값만 세고, 다 고친 뒤 다시 센다
    var LChanging := FRowChanging;
    RecalcAggregates;
    FRowChanging := LChanging;
    FTotalsStale := LChanging;
  end;

  LockData;
  try
    if AItem.Totals = nil then
    begin
      var LTotals := TAggregateTotals(CreateTotals(AItem));
      AItem.Totals := LTotals;
      for var LRawIdx in FVisible do
      begin
        LTotals.Count(FStore, LRawIdx, if AItem.GroupingLevel = 0 then '' else BuildGroupKey(LRawIdx, AItem.GroupingLevel), 1);
      end;
    end;

    var LKey := '';
    if AItem.GroupingLevel > 0 then
    begin
      var LRawRow := ShownRow;
      if LRawRow < 0 then
      begin
        Exit(Null);
      end;

      LKey := BuildGroupKey(LRawRow, AItem.GroupingLevel);
    end;

    var LTotals := TAggregateTotals(AItem.Totals);
    if LTotals.IsStale(LKey) then
    begin
      // 가장 큰 값이 빠진 그룹 하나만 다시 센다
      LTotals.ForgetGroup(LKey);
      for var LRawIdx in FVisible do
      begin
        if (AItem.GroupingLevel = 0) or (BuildGroupKey(LRawIdx, AItem.GroupingLevel) = LKey) then
        begin
          LTotals.Count(FStore, LRawIdx, LKey, 1);
        end;
      end;
    end;

    Result := LTotals.ValueOf(LKey);
  finally
    UnlockData;
  end;
end;

function TCustomMemoryDataSet.AggregateTypeOf(AItem: TAggregateItem): TFieldType;
begin
  if not AItem.IsDefined or (Length(FSchema) = 0) then
  begin
    Exit(ftUnknown);
  end;

  try
    var LTotals := CreateTotals(AItem);
    try
      Result := TAggregateTotals(LTotals).DataType;
    finally
      LTotals.Free;
    end;
  except
    on EDatabaseError do
      Result := ftUnknown;
  end;
end;

procedure TCustomMemoryDataSet.AggregateRedefined(AItem: TAggregateItem);
begin
  // 센 것은 항목이 이미 버렸다. 새 정의로는 Value 를 읽을 때 센다
end;

function TCustomMemoryDataSet.GetActiveAggs(AIndex: Integer): TList;
begin
  if FActiveAggs = nil then
  begin
    FActiveAggs := TObjectList<TList>.Create(True);
  end;

  if (AIndex < 0) or (AIndex > 255) then
  begin
    raise EDatabaseError.Create(SRes(@SAggregatesGroupingLevelExceedsSortKeys, [AIndex, Length(FSortKeys), '']));
  end;

  while FActiveAggs.Count <= AIndex do
  begin
    FActiveAggs.Add(TList.Create);
  end;

  Result := FActiveAggs[AIndex];
  Result.Clear;
  for var I := 0 to FAggregates.Count - 1 do
  begin
    if (FAggregates.Items[I].GroupingLevel = AIndex) and FAggregates.Items[I].InUse then
    begin
      Result.Add(FAggregates.Items[I]);
    end;
  end;
end;

{ TAggregateField 마다 항목 하나. 필드가 바뀌었을 때만 다시 짓는다 }
procedure TCustomMemoryDataSet.SyncFieldTotals;
begin
  if not FFieldTotalsStale then
  begin
    Exit;
  end;

  FFieldTotals.Clear;
  for var I := 0 to AggFields.Count - 1 do
  begin
    if AggFields[I] is TAggregateField then
    begin
      var LField := TAggregateField(AggFields[I]);
      var LItem := FFieldTotals.Add;
      LItem.Field := LField;
      LItem.Name := LField.FieldName;
      LItem.Expression := LField.Expression;
      LItem.IndexName := LField.IndexName;
      LItem.GroupingLevel := LField.GroupingLevel;
      LItem.Active := LField.Active;
      LField.ResultType := LItem.DataType;
    end;
  end;

  FFieldTotalsStale := False;
end;

procedure TCustomMemoryDataSet.ResetAggField(Field: TField);
begin
  FFieldTotalsStale := True;
end;

function TCustomMemoryDataSet.GetAggregateValue(Field: TField): Variant;
begin
  SyncFieldTotals;
  for var I := 0 to FFieldTotals.Count - 1 do
  begin
    if FFieldTotals.Items[I].Field = Field then
    begin
      Exit(FFieldTotals.Items[I].Value);
    end;
  end;

  Result := Null;
end;

procedure TCustomMemoryDataSet.SetAggregatesActive(AValue: Boolean);
begin
  if FAggregatesActive = AValue then
  begin
    Exit;
  end;

  FAggregatesActive := AValue;
  if FAggregatesActive and not FCursorOpen and ((Length(FSchema) = 0) or (csLoading in ComponentState)) then
  begin
    Exit;   // 필드 구성이 아직 없다 — 열 때 계산한다
  end;

  if FAggregatesActive then
  begin
    RecalcAggregates(True);   // 즉시 1회 계산 — 필드 미존재/GroupingLevel 초과는 여기서 조기 발견(엄격)
  end
  else
  begin
    for var I := 0 to FAggregates.Count - 1 do
    begin
      FAggregates.Items[I].ClearCache;
    end;

    for var I := 0 to FFieldTotals.Count - 1 do
    begin
      FFieldTotals.Items[I].ClearCache;
    end;
  end;
end;

procedure TCustomMemoryDataSet.SetAggregates(const AValue: TAggregates);
begin
  FAggregates.Assign(AValue);
end;

function TCustomMemoryDataSet.GetThreadSafe: Boolean;
begin
  // 클론은 데이터 코어 속성인 ThreadSafe 를 원본에서 읽는다(원본이 유일한 실제 소유자 — FDataLock 참조 공유와 동형).
  if (not FOwnsData) and Assigned(FMaster) then
  begin
    Result := FMaster.FThreadSafe;
  end
  else
  begin
    Result := FThreadSafe;
  end;
end;

procedure TCustomMemoryDataSet.SetThreadSafe(AValue: Boolean);
begin
  // 클론의 대입은 원본에 위임한다 — 락은 데이터 코어 전체가 공유하는 단일 자원이므로
  //   클론이 독자적인 값을 가지면 락 사용 여부가 인스턴스마다 어긋날 수 있다.
  if (not FOwnsData) and Assigned(FMaster) then
  begin
    FMaster.ThreadSafe := AValue;
    Exit;
  end;

  FThreadSafe := AValue;
end;

function TCustomMemoryDataSet.GetStringStorage: TStringStorage;
begin
  Result := FStore.StringStorage;
end;

procedure TCustomMemoryDataSet.SetStringStorage(AValue: TStringStorage);
begin
  LockData;
  try
    FStore.StringStorage := AValue;   // 행이 있으면 EDatabaseError(TColumnStore.SetStringStorage 참조)
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.TrimExcess;
begin
  LockData;
  try
    FStore.TrimExcess;
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.LockData;
begin
  if ThreadSafe then
  begin
    FDataLock.Enter;
  end;
end;

procedure TCustomMemoryDataSet.UnlockData;
begin
  if ThreadSafe then
  begin
    FDataLock.Leave;
  end;
end;

function TCustomMemoryDataSet.AggregateValue(const AName: string): Variant;
begin
  var LItem := FAggregates.FindItem(AName);
  if not Assigned(LItem) then
  begin
    raise EDatabaseError.Create(SRes(@SAggregateValueItemNotFound, [AName]));
  end;

  Result := LItem.Value;
end;

function TCustomMemoryDataSet.ChangeCount: Integer;
begin
  Result := 0;
  for var I := 0 to FRowStatus.Count - 1 do
    if IsCountedChange(I) then
      Inc(Result);
end;

function TCustomMemoryDataSet.CanSaveUpdates: Boolean;
begin
  Result := Assigned(FUpdateDataSet);
end;

function TCustomMemoryDataSet.HasUpdates: Boolean;
begin
  Result := UpdatesPending;
end;

procedure TCustomMemoryDataSet.SaveUpdates;
begin
  SaveDelta(-1);
end;

procedure TCustomMemoryDataSet.DropUpdates;
begin
  CancelUpdates;
end;

function TCustomMemoryDataSet.CanRevertRecord: Boolean;
begin
  Result := Active and ((State in dsEditModes) or (not IsEmpty and (UpdateStatus <> usUnmodified)));
end;

function TCustomMemoryDataSet.CanUndoChange: Boolean;
begin
  Result := Active and ((State in dsEditModes) or (FJournal.Count > 0));
end;

procedure TCustomMemoryDataSet.UndoChange;
begin
  { UndoLastChange would take back the change before the typing too }
  if State in dsEditModes then
    Cancel
  else
    UndoLastChange;
end;

function TCustomMemoryDataSet.UpdatesPending: Boolean;
begin
  Result := ChangeCount > 0;
end;

function TCustomMemoryDataSet.CurrentRowStatus: TRowUpdateStatus;
begin
  Result := UpdateStatus;
end;

function TCustomMemoryDataSet.UpdateStatus: TUpdateStatus;
begin
  if FEditActive and FEditNew and (FFilterRowIdx < 0) and (LookedRecNo = 0) then
  begin
    Exit(usInserted);
  end;

  Result := GetRowStatus(ShownRow);
end;

function TCustomMemoryDataSet.GetRowStatus(ARawRowIdx: Integer): TRowUpdateStatus;
begin
  if (ARawRowIdx < 0) or (ARawRowIdx >= FRowStatus.Count) then
    Exit(susUnmodified);
  Result := FRowStatus[ARawRowIdx];
end;

function TCustomMemoryDataSet.CurrentRawRowIdx: Integer;
begin
  if (FCurrentRecord < 0) or (FCurrentRecord >= FVisible.Count) then
  begin
    Exit(-1);
  end;

  Result := FVisible[FCurrentRecord];
end;

function TCustomMemoryDataSet.GotoRawRow(ARawRowIdx: Integer): Boolean;
begin
  var LPlace := FindVisible(ARawRowIdx);
  Result := LPlace >= 0;
  if Result then
  begin
    RecNo := LPlace + 1;
  end;
end;

function TCustomMemoryDataSet.NestedDataSet(const AFieldName: string): TMemoryDataSet;
var
  LFieldIdx: Integer;
  LHolder: INestedHolder;
begin
  LFieldIdx := FindFieldIndex(AFieldName);
  if LFieldIdx < 0 then
  begin
    raise EDatabaseError.Create(SRes(@SNestedDataSetFieldNotFound, [AFieldName]));
  end;

  if SchemaTypeClass(FSchema[LFieldIdx].DataType) <> tcDataSet then
  begin
    raise EDatabaseError.Create(SRes(@SNestedDataSetFieldNotDataSetType, [AFieldName]));
  end;

  // 편집 중(dsEdit/dsInsert)이면 FEditRow 를 채운다(GetActiveFieldValue 와 동일한 우선순위) —
  //   Post 시 정상적으로 FStore 에 반영되고, Cancel 되면 자동 폐기된다. 주의: dsInsert(Post 전) 는
  //   FCurrentRecord/FVisible 이 아직 새 행을 반영하지 않아 CurrentRawRowIdx 가 -1 일 수 있으므로
  //   (RebuildVisibleAfterAppend 는 Post 시점에만 실행) 이 분기는 CurrentRawRowIdx 를 전혀 쓰지
  //   않는다 — 아래 BOF/EOF 가드보다 먼저 검사해야 한다.
  if FEditActive and (State in [dsEdit, dsInsert]) then
  begin
    if Length(FEditRow) <> Length(FSchema) then
    begin
      SetLength(FEditRow, Length(FSchema));
    end;

    if TryGetNestedHolder(FEditRow[LFieldIdx], LHolder) then
    begin
      Exit(LHolder.DataSet);
    end;

    Result := TMemoryDataSet.Create(nil);
    FEditRow[LFieldIdx] := WrapNestedHolder(Result);
    if LFieldIdx <= High(FEditUnset) then
    begin
      FEditUnset[LFieldIdx] := False;
    end;

    SetModified(True);   // RTL 계약 — 필드 값을 썼으니 Modified 를 세워야 Post 로 확정된다.
    Exit;
  end;

  var LRawIdx := CurrentRawRowIdx;
  if LRawIdx < 0 then
  begin
    raise EDatabaseError.Create(SRes(@SNestedDataSetNoActiveRow));
  end;

  // 비편집 — SetRowValues 와 동형으로 구조적 초기화(델타/저널 미기록, LogChanges 와 무관).
  if TryGetNestedHolder(FStore.GetCellVariant(LRawIdx, LFieldIdx), LHolder) then
  begin
    Exit(LHolder.DataSet);
  end;

  Result := TMemoryDataSet.Create(nil);
  FStore.SetCellVariant(LRawIdx, LFieldIdx, WrapNestedHolder(Result));
end;

procedure TCustomMemoryDataSet.SetRowValues(ARawRowIdx: Integer; const AValues: TMemoryRow);
begin
  if (ARawRowIdx < 0) or (ARawRowIdx >= FStore.RowCount) then
  begin
    raise EDatabaseError.Create(SRes(@SSetRowValuesRawIndexOutOfRange, [ARawRowIdx]));
  end;

  if (Length(AValues) <> Length(FSchema)) and (Length(AValues) <> SentFieldCount) then
  begin
    raise EDatabaseError.Create(SRes(@SSetRowValuesCountMismatch,
      [Length(AValues), Length(FSchema)]));
  end;

  var LRow := AValues;
  if Length(LRow) < Length(FSchema) then
  begin
    LRow := FStore.ExtractRow(ARawRowIdx);
    for var I := 0 to High(AValues) do
    begin
      LRow[I] := AValues[I];
    end;
  end;

  var LPlace := FindVisible(ARawRowIdx);
  var LMark := BeginRowChange(ARawRowIdx);
  FStore.SetRow(ARawRowIdx, LRow);
  RecalcInternalRow(ARawRowIdx);
  FUnset.Remove(ARawRowIdx);

  // 정렬 키나 필터에 걸리는 값이 바뀌었으면 자리도 바뀐다. 서 있던 행에는 그대로 선다.
  if Active and (LPlace >= 0) then
  begin
    var LCurrent := if (FCurrentRecord >= 0) and (FCurrentRecord < FVisible.Count) then FVisible[FCurrentRecord] else -1;
    PlaceRow(ARawRowIdx, LPlace);
    LPlace := FindVisible(LCurrent);
    if LPlace >= 0 then
    begin
      FCurrentRecord := LPlace;
    end
    else
    if FCurrentRecord >= FVisible.Count then
    begin
      FCurrentRecord := FVisible.Count - 1;
    end;
  end;

  EndRowChange(ARawRowIdx, LMark);
  if Active then
  begin
    Resync([]);
  end;
end;

procedure TCustomMemoryDataSet.CancelUpdates;
var
  LOrig: TMemoryRow;
  LToRemoveTail: TList<Integer>;
begin
  CheckNoRowBatch;
  if Active and (State in [dsEdit, dsInsert]) then
    Cancel;

  LockData;
  try
    LToRemoveTail := TList<Integer>.Create;
    try
      for var I := 0 to FRowStatus.Count - 1 do
      begin
        case FRowStatus[I] of
          susModified, susDeleted:
            if FOriginal.TryGetValue(I, LOrig) and (Length(LOrig) > 0) then
            begin
              // 원본 스냅샷이 있으면 복원 (modify / 기존행 delete)
              FStore.SetRow(I, LOrig);
            end
            else
            if FRowStatus[I] = susDeleted then
            begin
              // insert→delete 행: 원본 스냅샷이 없으므로 복원 불가 → 물리 제거
              LToRemoveTail.Add(I);
            end;
          susInserted:
            LToRemoveTail.Add(I);
        end;
      end;

      // Inserted 행들과 insert→delete 행들은 영구 제거
      // 단순화: 인덱스 큰 것부터 트림
      LToRemoveTail.Sort(TComparer<Integer>.Construct(
        function(const L, R: Integer): Integer
        begin
          Result := R - L;
        end));
      for var Idx in LToRemoveTail do
      begin
        FStore.DeleteRow(Idx);
        FRowStatus.Delete(Idx);
      end;
    finally
      LToRemoveTail.Free;
    end;

    // 위 루프에서 insert / insert→delete 행은 모두 물리 제거되었으므로
    // 남은 행들의 status 를 Unmodified 로 리셋
    for var I := 0 to FRowStatus.Count - 1 do
      FRowStatus[I] := susUnmodified;
    FOriginal.Clear;
    FUnset.Clear;
    FJournal.Clear;   // 물리 인덱스 이동 뒤 저널의 raw index 참조는 모두 무효

    RebuildView;

    if Active then
    begin
      DataEvent(deDataSetChange, 0);
      Resync([]);
      First;
    end;

    NotifyClones;
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.RevertCurrentRecord;
begin
  if Active and (State in [dsEdit, dsInsert]) then
  begin
    Cancel;
    Exit;
  end;

  if (FCurrentRecord >= 0) and (FCurrentRecord < FVisible.Count) then
  begin
    RevertRow(FVisible[FCurrentRecord]);
  end;
end;

procedure TCustomMemoryDataSet.RevertRow(ARawRowIdx: Integer);
var
  LRawIdx: Integer;
  LOrig: TMemoryRow;
begin
  if (ARawRowIdx < 0) or (ARawRowIdx >= FRowStatus.Count) then
  begin
    raise EDatabaseError.Create(SRes(@SSetRowValuesRawIndexOutOfRange, [ARawRowIdx]));
  end;

  if Active and (State in dsEditModes) then
  begin
    Cancel;
  end;

  LockData;
  try
    LRawIdx := ARawRowIdx;
    case FRowStatus[LRawIdx] of
      susUnmodified: Exit;
      susModified, susDeleted:
        if FOriginal.TryGetValue(LRawIdx, LOrig) then
        begin
          CheckUnique(LOrig, if FRowStatus[LRawIdx] = susDeleted then nil else FStore.ExtractRow(LRawIdx));
          FStore.SetRow(LRawIdx, LOrig);
        end;
      susInserted:
        ;
    end;

    // 넣은 행의 원래 모습은 '없음'이다 — 지운다. 되돌리기(Undo)로 다시 살릴 수 있다.
    //   주의: '변경 없음'으로 바꾸면 서버에 없는 행이 있는 행처럼 남는다.
    if FRowStatus[LRawIdx] = susInserted then
    begin
      MarkRowDeleted(LRawIdx);
      RebuildView;
      if FCurrentRecord >= FVisible.Count then
      begin
        FCurrentRecord := FVisible.Count - 1;
      end;

      if Active then
      begin
        DataEvent(deDataSetChange, 0);
        Resync([]);
      end;

      NotifyClones;
      Exit;
    end;

    FRowStatus[LRawIdx] := susUnmodified;
    FOriginal.Remove(LRawIdx);

    // Revert 된 행의 저널 엔트리 제거 — 남겨두면 Undo/SavePoint 가 이 행을
    //   스냅샷 없는 susModified 로 재생해 델타 정합이 깨진다.
    //   (ckModify/ckDelete 만 해당 — 물리 인덱스를 건드리지 않으므로 중간 삭제 안전)
    for var I := FJournal.Count - 1 downto 0 do
    begin
      if FJournal[I].RawRowIdx = LRawIdx then
      begin
        FJournal.Delete(I);
      end;
    end;

    RebuildView;
    if Active then
    begin
      DataEvent(deDataSetChange, 0);
      Resync([]);
    end;

    NotifyClones;
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.RevertRecord;
begin
  RevertCurrentRecord;
end;

procedure TCustomMemoryDataSet.MergeChangeLog;
begin
  CheckNoRowBatch;
  LockData;
  try
    // susDeleted 행은 물리적으로 제거 (raw 인덱스가 앞으로 당겨진다).
    for var I := FRowStatus.Count - 1 downto 0 do
      if FRowStatus[I] = susDeleted then
      begin
        FStore.DeleteRow(I);
        FRowStatus.Delete(I);
      end;
    // 남은 행은 모두 Unmodified
    for var I := 0 to FRowStatus.Count - 1 do
      FRowStatus[I] := susUnmodified;
    FOriginal.Clear;
    FUnset.Clear;
    FJournal.Clear;   // 물리 인덱스 이동 뒤 저널의 raw index 참조는 모두 무효
    RebuildView;

    // 물리 삭제로 raw 인덱스가 시프트됐고 record buffer 의 북마크/현재 위치가 스테일해진다.
    //   현재 레코드를 유효 범위로 클램프하고 Resync 로 커서·컨트롤을 재동기화한다(그리드 오점프 방지).
    if FCurrentRecord >= FVisible.Count then
      FCurrentRecord := FVisible.Count - 1;

    if Active then
    begin
      DataEvent(deDataSetChange, 0);
      Resync([]);
    end;

    NotifyClones;
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.SetLogChanges(AValue: Boolean);
begin
  if FLogChanges = AValue then
  begin
    Exit;
  end;

  if not AValue then
  begin
    // 해제 = 현재 상태를 새 기준점으로 커밋(삭제행 물리 정리 포함) 후 추적 중단
    MergeChangeLog;
  end;

  FLogChanges := AValue;
end;

function TCustomMemoryDataSet.RowBatchError: string;
begin
  Result := '';
end;

function TCustomMemoryDataSet.RowBatchStores: Boolean;
begin
  Result := False;
end;

procedure TCustomMemoryDataSet.CheckNoRowBatch;
begin
  if FInRowBatch then
  begin
    raise EDatabaseError.Create(SRes(@SRowBatchLocked));
  end;
end;

procedure TCustomMemoryDataSet.BeginRowBatch;
begin
  CheckNoRowBatch;
  CheckBrowseMode;

  FRowBatchLogged := FLogChanges;
  FRowBatchPoint := GetSavePoint;
  FRowBatchLost := False;
  FLogChanges := True;
  FInRowBatch := True;
end;

procedure TCustomMemoryDataSet.CheckRowBatch;
begin
  if not Active or not FInRowBatch or FRowBatchLost or (GetSavePoint < FRowBatchPoint) then
  begin
    raise EDatabaseError.Create(SRes(@SRowBatchClosed));
  end;
end;

procedure TCustomMemoryDataSet.CommitRowBatch;
begin
  FInRowBatch := False;
  // 추적하지 않던 데이터셋은 지금의 값이 기준이다
  LogChanges := FRowBatchLogged;
end;

procedure TCustomMemoryDataSet.RollbackRowBatch;
begin
  if not FInRowBatch then
  begin
    Exit;
  end;

  FInRowBatch := False;
  try
    if Active and (State in [dsEdit, dsInsert]) then
    begin
      Cancel;
    end;

    if FRowBatchLost then
    begin
      raise EDatabaseError.Create(SRes(@SRowBatchClosed));
    end;

    SetSavePoint(FRowBatchPoint);
  finally
    LogChanges := FRowBatchLogged;
  end;
end;

function TCustomMemoryDataSet.StoredRowCount: Integer;
begin
  Result := FStore.RowCount;
end;

function TCustomMemoryDataSet.CanClearStore: Boolean;
begin
  Result := FOwnsData and (FClones.Count = 0);
end;

procedure TCustomMemoryDataSet.SetLogChangesKeepingLog(AValue: Boolean);
begin
  FLogChanges := AValue;
end;

procedure TCustomMemoryDataSet.SetStatusFilter(AValue: TRowUpdateStatusSet);
begin
  if FStatusFilter = AValue then
  begin
    Exit;
  end;

  if Active and (State in [dsEdit, dsInsert]) then
  begin
    Cancel;
  end;

  FStatusFilter := AValue;
  RebuildView;
  if Active then
  begin
    DataEvent(deDataSetChange, 0);
    Resync([]);
    First;
  end;
end;

procedure TCustomMemoryDataSet.MergeRows(const ARawRows: TArray<Integer>);
begin
  CheckNoRowBatch;
  if Length(ARawRows) = 0 then
  begin
    Exit;
  end;

  LockData;
  try
    var LMerged: TArray<Boolean> := nil;
    SetLength(LMerged, FRowStatus.Count);
    for var LRaw in ARawRows do
    begin
      if (LRaw < 0) or (LRaw > High(LMerged)) then
      begin
        raise EDatabaseError.Create(SRes(@SSetRowValuesRawIndexOutOfRange, [LRaw]));
      end;

      LMerged[LRaw] := True;
    end;

    // 남는 원본은 앞에서 없어지는 행만큼 당겨진 번호로 다시 넣는다. FOriginal 은 커서들이 함께 본다.
    var LKept := autofree TList<TPair<Integer, TMemoryRow>>.Create;
    var LKeptUnset := autofree TList<TPair<Integer, TArray<Boolean>>>.Create;
    var LGone := autofree TList<Integer>.Create;
    for var I := 0 to High(LMerged) do
    begin
      var LOrig: TMemoryRow;
      if not LMerged[I] then
      begin
        if FOriginal.TryGetValue(I, LOrig) then
        begin
          LKept.Add(TPair<Integer, TMemoryRow>.Create(I - LGone.Count, LOrig));
        end;

        var LUnset: TArray<Boolean>;
        if FUnset.TryGetValue(I, LUnset) then
        begin
          LKeptUnset.Add(TPair<Integer, TArray<Boolean>>.Create(I - LGone.Count, LUnset));
        end;
      end
      else
      if FRowStatus[I] = susDeleted then
      begin
        LGone.Add(I);
      end
      else
      begin
        FRowStatus[I] := susUnmodified;
      end;
    end;

    for var I := LGone.Count - 1 downto 0 do
    begin
      FStore.DeleteRow(LGone[I]);
      FRowStatus.Delete(LGone[I]);
    end;

    FOriginal.Clear;
    for var LPair in LKept do
    begin
      FOriginal.Add(LPair.Key, LPair.Value);
    end;

    FUnset.Clear;
    for var LPair in LKeptUnset do
    begin
      FUnset.Add(LPair.Key, LPair.Value);
    end;

    FJournal.Clear;   // 저장된 것은 되돌리지 않는다. 남은 엔트리의 행 번호도 맞지 않는다.
    RebuildView;
    if FCurrentRecord >= FVisible.Count then
    begin
      FCurrentRecord := FVisible.Count - 1;
    end;

    if Active then
    begin
      DataEvent(deDataSetChange, 0);
      Resync([]);
    end;

    NotifyClones;
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.SetUpdateDataSet(AValue: TCustomMemoryDataSet);
begin
  if AValue = FUpdateDataSet then
  begin
    Exit;
  end;

  if AValue = Self then
  begin
    raise EDatabaseError.Create(SRes(@SUpdateDataSetSelf, [if Name <> '' then Name else ClassName]));
  end;

  if FUpdateDataSet <> nil then
  begin
    FUpdateDataSet.RemoveFreeNotification(Self);
  end;

  FUpdateDataSet := AValue;
  if FUpdateDataSet <> nil then
  begin
    FUpdateDataSet.FreeNotification(Self);
  end;
end;

procedure TCustomMemoryDataSet.Notification(AComponent: TComponent; Operation: TOperation);
begin
  inherited;
  if (Operation = opRemove) and (AComponent = FUpdateDataSet) then
  begin
    FUpdateDataSet := nil;
  end;
end;

function TCustomMemoryDataSet.SaveDelta(AMaxErrors: Integer): Integer;
begin
  CheckNoRowBatch;
  if Active then
  begin
    CheckBrowseMode;   // 고치던 행도 저장할 것이다
  end;

  if FUpdateDataSet = nil then
  begin
    raise EDatabaseError.Create(SRes(@SUpdateDataSetMissing, [if Name <> '' then Name else ClassName]));
  end;

  Result := FUpdateDataSet.ApplyDelta(Self, AMaxErrors);
end;

function TCustomMemoryDataSet.BuildDelta: TDeltaRecords;

  function NamesArr: TArray<string>;
  begin
    SetLength(Result, SentFieldCount);
    for var I := 0 to High(Result) do
      Result[I] := FSchema[I].Name;
  end;

  function CopyRow(const ARow: TMemoryRow): TArray<Variant>;
  begin
    SetLength(Result, System.Math.Min(Length(ARow), SentFieldCount));
    for var I := 0 to High(Result) do
      Result[I] := ARow[I];
  end;

var
  LCount: Integer;
  LOut: Integer;
  LOrig: TMemoryRow;
  LNames: TArray<string>;
begin
  LockData;
  try
    LCount := ChangeCount;
    SetLength(Result, LCount);
    LNames := NamesArr;
    LOut := 0;
    for var I := 0 to FRowStatus.Count - 1 do
    begin
      if not IsCountedChange(I) then
      begin
        Continue;   // unmodified + insert→delete phantom 제외
      end;

      Result[LOut].RawRowIdx := I;
      Result[LOut].Status := FRowStatus[I];
      Result[LOut].FieldNames := LNames;
      if FOriginal.TryGetValue(I, LOrig) then
        Result[LOut].OriginalValues := CopyRow(LOrig);
      if FRowStatus[I] <> susDeleted then
        Result[LOut].CurrentValues := CopyRow(FStore.ExtractRow(I));
      var LUnset: TArray<Boolean>;
      if (FRowStatus[I] = susInserted) and FUnset.TryGetValue(I, LUnset) then
      begin
        Result[LOut].UnsetFields := Copy(LUnset, 0, SentFieldCount);
      end;

      Inc(LOut);
    end;
  finally
    UnlockData;
  end;
end;

function TCustomMemoryDataSet.GetSavePoint: Int64;
begin
  // 마지막 저널 Seq (비어 있으면 0 — "모든 변경 이전" 지점)
  Result := 0;
  if FJournal.Count > 0 then
  begin
    Result := FJournal[FJournal.Count - 1].Seq;
  end;
end;

procedure TCustomMemoryDataSet.RollbackEntry(const AEntry: TChangeEntry);
begin
  case AEntry.Kind of
    ckModify:
      begin
        FStore.SetRow(AEntry.RawRowIdx, AEntry.BeforeValues);
        FRowStatus[AEntry.RawRowIdx] := AEntry.PrevStatus;
        KeepUnset(AEntry.RawRowIdx, AEntry.BeforeUnset, AEntry.BeforeValues);
        if AEntry.PrevStatus = susUnmodified then
        begin
          FOriginal.Remove(AEntry.RawRowIdx);   // 첫 변경이었음 — 스냅샷 철회
        end;
      end;
    ckInsert:
      begin
        // 삽입은 항상 말미 append — 역순 undo 에선 반드시 현재 tail (불변식, Assert 로 방어)
        Assert(AEntry.RawRowIdx = FStore.RowCount - 1, '저널 불변식: insert 롤백은 tail 이어야 함');
        FStore.DeleteRow(AEntry.RawRowIdx);
        FRowStatus.Delete(AEntry.RawRowIdx);
        FOriginal.Remove(AEntry.RawRowIdx);
        FUnset.Remove(AEntry.RawRowIdx);
      end;
    ckDelete:
      begin
        // 행 데이터는 삭제 시 보존되어 있음 — 상태만 복원 (BeforeValues 는 방어적 복원)
        FStore.SetRow(AEntry.RawRowIdx, AEntry.BeforeValues);
        FRowStatus[AEntry.RawRowIdx] := AEntry.PrevStatus;
        if AEntry.PrevStatus = susUnmodified then
        begin
          FOriginal.Remove(AEntry.RawRowIdx);
        end;
      end;
  end;
end;

procedure TCustomMemoryDataSet.SetSavePoint(AValue: Int64);
begin
  if Active and (State in [dsEdit, dsInsert]) then
  begin
    Cancel;
  end;

  LockData;
  try
    if AValue > GetSavePoint then
    begin
      raise EDatabaseError.Create(SRes(@SSavePointInvalidFuture, [AValue, GetSavePoint]));
    end;

    if (AValue > 0) and ((FJournal.Count = 0) or (AValue < FJournal[0].Seq - 1)) then
    begin
      // 이 지점의 엔트리들이 Merge/Cancel 로 이미 정리됨
      raise EDatabaseError.Create(SRes(@SSavePointInvalidatedByJournal, [AValue]));
    end;

    for var I := FJournal.Count - 1 downto 0 do
    begin
      if FJournal[I].Seq <= AValue then
      begin
        Break;
      end;

      RollbackEntry(FJournal[I]);
      FJournal.Delete(I);
    end;

    RebuildView;
    if Active then
    begin
      DataEvent(deDataSetChange, 0);
      Resync([]);
      First;
    end;

    NotifyClones;
  finally
    UnlockData;
  end;
end;

function TCustomMemoryDataSet.UndoLastChange(AFollowChange: Boolean): Boolean;
var
  LRawIdx: Integer;
begin
  Result := False;
  if Active and (State in [dsEdit, dsInsert]) then
  begin
    Cancel;
  end;

  LockData;
  try
    if FJournal.Count = 0 then
    begin
      Exit;   // TClientDataSet 관례 — 빈 저널 undo 는 no-op(락 하에서 재확인 — TOCTOU 방지)
    end;

    LRawIdx := FJournal[FJournal.Count - 1].RawRowIdx;
    RollbackEntry(FJournal[FJournal.Count - 1]);
    FJournal.Delete(FJournal.Count - 1);

    RebuildView;
    if Active then
    begin
      DataEvent(deDataSetChange, 0);
      Resync([]);
      if AFollowChange then
      begin
        var LPos := FVisible.IndexOf(LRawIdx);
        if LPos >= 0 then
        begin
          RecNo := LPos + 1;
        end
        else
        begin
          First;
        end;
      end
      else
      begin
        First;
      end;
    end;

    NotifyClones;
    Result := True;
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.ApplyAutoInc(var ARow: TMemoryRow);
begin
  for var I := 0 to High(FSchema) do
  begin
    if FSchema[I].DataType <> ftAutoInc then
    begin
      Continue;
    end;

    if not (VarIsNull(ARow[I]) or VarIsEmpty(ARow[I])) then
    begin
      Continue;   // 명시값 존중
    end;

    ARow[I] := NextAutoIncValue;   // F2: 클론이면 원본 카운터 라우팅(원본/클론 교차 Insert 시 채번 중복 방지)
  end;

  AdvanceAutoIncPast(ARow);
end;

procedure TCustomMemoryDataSet.AdvanceAutoIncPast(const ARow: TMemoryRow);
begin
  for var I := 0 to High(FSchema) do
  begin
    if (FSchema[I].DataType = ftAutoInc) and VarIsOrdinal(ARow[I]) then
    begin
      AdvanceAutoIncPastValue(ARow[I]);
    end;
  end;
end;

procedure TCustomMemoryDataSet.AdvanceAutoIncPastValue(AValue: Int64);
begin
  if (not FOwnsData) and Assigned(FMaster) then
  begin
    FMaster.AdvanceAutoIncPastValue(AValue);
    Exit;
  end;

  var LNext := FAutoIncNext;
  if LNext = 0 then
  begin
    LNext := FAutoIncStart;
  end;

  if (FAutoIncStep > 0) and (AValue >= LNext) or (FAutoIncStep < 0) and (AValue <= LNext) then
  begin
    FAutoIncNext := AValue + FAutoIncStep;
  end;
end;

// F2 헬퍼 — 클론(FOwnsData=False & Assigned(FMaster))이면 원본 저널 Seq 카운터를 증가·반환하고,
//   원본이면 자기 것을 증가·반환한다. AttachSharedData 는 더 이상 FNextSeq 값을 복사하지 않으므로
//   클론의 편집도 항상 이 경로로 원본 카운터에 직접 반영된다(발산 원천 차단).
function TCustomMemoryDataSet.NextSeqValue: Int64;
begin
  if (not FOwnsData) and Assigned(FMaster) then
  begin
    Result := FMaster.NextSeqValue;
    Exit;
  end;

  Result := FNextSeq;
  Inc(FNextSeq);
end;

// F2 헬퍼 — NextSeqValue 와 동일한 라우팅 규율(클론→원본). AttachSharedData 가 더 이상
//   FAutoIncNext 값을 복사하지 않으므로 클론의 Insert 채번도 항상 원본 카운터를 직접 갱신한다.
function TCustomMemoryDataSet.NextAutoIncValue: Int64;
begin
  if (not FOwnsData) and Assigned(FMaster) then
  begin
    Result := FMaster.NextAutoIncValue;
    Exit;
  end;

  if FAutoIncNext = 0 then
  begin
    FAutoIncNext := FAutoIncStart;
  end;

  Result := FAutoIncNext;
  FAutoIncNext := FAutoIncNext + FAutoIncStep;
end;

procedure TCustomMemoryDataSet.AdvanceAutoIncFromLoadedRows;
begin
  for var I := 0 to High(FSchema) do
  begin
    if FSchema[I].DataType <> ftAutoInc then
    begin
      Continue;
    end;

    for var R := 0 to FStore.RowCount - 1 do
    begin
      if FStore.IsNull(R, I) then
      begin
        Continue;
      end;

      AdvanceAutoIncPastValue(FStore.GetInt(R, I));
    end;
  end;
end;

procedure TCustomMemoryDataSet.InternalAddField(const AName: string; ADataType: TFieldType; ASize: Integer);
var
  LWasActive: Boolean;
begin
  LockData;
  try
    if not FOwnsData then
    begin
      raise EDatabaseError.Create(SRes(@SCloneStructureChangeNotAllowedAddField));
    end;

    if FClones.Count > 0 then
    begin
      raise EDatabaseError.Create(SRes(@SCloneExistsStructureChangeBlockedAddField));
    end;

    if State in [dsEdit, dsInsert] then
    begin
      raise EDatabaseError.Create(SRes(@SSchemaChangeNotAllowedWhileEditing));
    end;

    if (ChangeCount > 0) or (FJournal.Count > 0) then
    begin
      raise EDatabaseError.Create(SRes(@SSchemaChangeBlockedByPendingChanges));
    end;

    if FindFieldIndex(AName) >= 0 then
    begin
      raise EDatabaseError.Create(SRes(@SFieldAlreadyExists, [AName]));
    end;

    if SchemaTypeClass(ADataType) = tcUnsupported then
    begin
      raise EDatabaseError.Create(SRes(@SUnsupportedFieldTypeForField, [AName]));
    end;

    LWasActive := Active;
    if LWasActive then
    begin
      Close;   // 행 데이터는 Close 에도 유지됨
    end;

    FInternalCalcCount := 0;   // 열 때 다시 센다
    SetLength(FSchema, Length(FSchema) + 1);
    FSchema[High(FSchema)] := TMemoryFieldDef.Make(AName, ADataType, ASize);
    FStore.Rebuild(FSchema);   // 기존 컬럼은 typed 벡터 그대로 이관, 신규 컬럼은 전 행 NULL 로 추가

    if LWasActive then
    begin
      Open;
    end;
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.InternalDeleteField(const AName: string);
var
  LIdx: Integer;
  LWasActive: Boolean;
begin
  LockData;
  try
    if not FOwnsData then
    begin
      raise EDatabaseError.Create(SRes(@SCloneStructureChangeNotAllowedDeleteField));
    end;

    if FClones.Count > 0 then
    begin
      raise EDatabaseError.Create(SRes(@SCloneExistsStructureChangeBlockedDeleteField));
    end;

    if State in [dsEdit, dsInsert] then
    begin
      raise EDatabaseError.Create(SRes(@SSchemaChangeNotAllowedWhileEditing));
    end;

    if (ChangeCount > 0) or (FJournal.Count > 0) then
    begin
      raise EDatabaseError.Create(SRes(@SSchemaChangeBlockedByPendingChanges));
    end;

    LIdx := FindFieldIndex(AName);
    if LIdx < 0 then
    begin
      raise EDatabaseError.Create(SRes(@SFieldNotFound, [AName]));
    end;

    LWasActive := Active;
    if LWasActive then
    begin
      Close;
    end;

    FInternalCalcCount := 0;   // 열 때 다시 센다
    System.Delete(FSchema, LIdx, 1);   // System.Delete 동적배열 오버로드(D13) — TDataSet.Delete 와 충돌 방지 위해 전체 한정
    FStore.Rebuild(FSchema);   // 삭제된 컬럼은 자연히 제외 — 남은 컬럼은 typed 벡터 그대로 이관

    // 정렬 키가 삭제 컬럼을 참조할 수 있으므로 리셋 — Range 경계도 정렬 키 위치에 종속되므로 함께 리셋.
    //   명명 인덱스(IndexName)가 활성이었어도 삭제된 컬럼을 참조할 수 있으므로 함께 해제한다
    //   (IndexDefs 정의 자체는 남겨둔다 — 재등록 없이 다른 이름의 유효한 정의는 계속 쓸 수 있어야 하므로).
    FSortKeys := nil;
    FIndexFieldNames := '';
    FIndexName := '';
    FRangeActive := False;
    FRangeStart := [];
    FRangeEnd := [];
    if LWasActive then
    begin
      Open;
    end;
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.AttachSharedData(AOrigin, AView: TCustomMemoryDataSet; AReset: Boolean);
begin
  if Active then
  begin
    Close;
  end;

  // Create 가 만든 빈 소유 데이터 코어를 버리고 원본의 것을 참조 공유로 대입한다.
  //   FVisible(뷰)은 Create 가 이미 독립적으로 만들어 뒀으므로 그대로 유지한다.
  FreeAndNil(FJournal);
  FreeAndNil(FOriginal);
  FreeAndNil(FUnset);
  FreeAndNil(FRowStatus);
  FreeAndNil(FStore);
  FreeAndNil(FDataLock);   // Create 가 만든 자기 소유 락을 버리고 원본 락을 참조 공유(F2/ThreadSafe 모두 원본이 유일 소유자).

  FSchema := AOrigin.FSchema;
  FInternalCalcCount := AOrigin.FInternalCalcCount;
  FStore := AOrigin.FStore;
  FRowStatus := AOrigin.FRowStatus;
  FOriginal := AOrigin.FOriginal;
  FUnset := AOrigin.FUnset;
  FJournal := AOrigin.FJournal;
  FDataLock := AOrigin.FDataLock;
  // 주의: F2: FNextSeq/FAutoIncNext 는 여기서 값 복사하지 않는다 — NextSeqValue/NextAutoIncValue 가
  //   클론(FOwnsData=False & Assigned(FMaster))이면 항상 FMaster 의 카운터를 참조·증가시키므로
  //   복사된 스냅샷 값은 쓰이지 않는다(원본/클론 교차 편집 시 카운터 발산 방지 — F2 해결).
  FAutoIncStart := AOrigin.FAutoIncStart;
  FAutoIncStep := AOrigin.FAutoIncStep;
  FLogChanges := AOrigin.FLogChanges;

  if not AReset then
  begin
    // 뷰 상태(정렬/필터/Range/StatusFilter)는 값으로 복사 — 이후 원본과 완전히 독립적으로 바뀔 수 있다.
    //   AReset=True 면 "전체 행 뷰 초기화" 의미이므로 FStatusFilter 도 기본값([])을 유지해야 한다.
    //   주의: FIndexDefs(정의 컬렉션)와 FIndexName 은 여기서 복사하지 않는다 — 정의는 뷰의 부속물이지
    //   데이터가 아니므로 클론은 항상 자신의(Create 가 만든 빈) FIndexDefs 를 유지하고, FIndexName
    //   도 기본값 '' 그대로 둔다. 정렬 자체(FSortKeys)는 바로 아래에서 값으로 복사되므로 IndexName
    //   경유로 만들어진 정렬이었어도 결과 순서는 그대로 승계된다(단, 클론에서는 명명 인덱스로
    //   식별되지 않고 "이름 없는 FSortKeys" 로 나타난다 — IndexDefs 를 다시 쓰려면 클론에서 AddIndex
    //   를 재호출해야 한다).
    FSortKeys := Copy(AView.FSortKeys);
    FIndexFieldNames := AView.FIndexFieldNames;
    Filtered := AView.Filtered;
    Filter := AView.Filter;
    FilterOptions := AView.FilterOptions;
    FRangeActive := AView.FRangeActive;
    FRangeStart := Copy(AView.FRangeStart);
    FRangeEnd := Copy(AView.FRangeEnd);
    FRangeStartExclusive := AView.FRangeStartExclusive;
    FRangeEndExclusive := AView.FRangeEndExclusive;
    FStatusFilter := AView.FStatusFilter;
  end;

  FOwnsData := False;
  FMaster := AOrigin;
  SchemaChanged;

  RebuildView;   // 새 뷰(FVisible) 최초 구성 — Open 이전에도 안전(FCursorOpen 필요한 단계는 Open 시 재적용)
end;

procedure TCustomMemoryDataSet.DetachSharedData;
begin
  // 원본(FMaster)이 소멸되었으므로 공유 참조를 끊고 빈 소유 데이터 코어로 전환한다 — 이후
  //   모든 접근(RecordCount 등)이 예외/AV 없이 "빈 데이터셋"처럼 안전하게 동작한다.
  if Active then
  begin
    Close;
  end;

  var LStringStorage := FStore.StringStorage;   // 원본이 아직 Free 되기 전(호출 순서상 보장) — 마지막 모드를 승계

  FStore := TColumnStore.Create;
  FStore.StringStorage := LStringStorage;   // Rebuild 전에 설정(0 행이므로 항상 허용)
  FStore.Rebuild(FSchema);   // 스키마 형상은 유지(FSchema 는 여기서 리셋하지 않는다) — 컬럼 구성만 재구성, 0 행
  FRowStatus := TList<TRowUpdateStatus>.Create;
  FOriginal := TDictionary<Integer, TMemoryRow>.Create;
  FUnset := TDictionary<Integer, TArray<Boolean>>.Create;
  FJournal := TList<TChangeEntry>.Create;
  FDataLock := TCriticalSection.Create;   // 원본이 곧 자신의 FDataLock 을 해제하므로 반드시 자체 생성으로 복귀(공유 참조 유지 금지).
  FNextSeq := 1;
  FAutoIncNext := 0;   // 자기 카운터로 복귀(빈 데이터라 재시작해도 무해 — F2 계약과 동형).
  FVisible.Clear;
  FCurrentRecord := -1;
  FOwnsData := True;   // 더 이상 아무것도 공유하지 않음 — 독립적인(빈) 소유 상태로 전환
  FMaster := nil;
end;

procedure TCustomMemoryDataSet.NotifyClones;
var
  LRoot: TCustomMemoryDataSet;
begin
  if FNotifying then
  begin
    Exit;   // 재진입 가드 — 원본↔클론 상호 통지 중 무한루프 차단
  end;

  LockData;
  try
    LRoot := Self;
    if not FOwnsData then
    begin
      if not Assigned(FMaster) then
      begin
        Exit;   // 무효화된 클론(원본이 이미 해제됨) — 통지 대상 없음
      end;
      LRoot := FMaster;
    end;

    // 편집 주체가 클론이면 원본의 뷰도 갱신한다(편집 주체 자신은 이미 자체 편집 경로에서 처리됨).
    if LRoot <> Self then
    begin
      LRoot.FNotifying := True;
      try
        if LRoot.Active then
        begin
          LRoot.RebuildView;
          if LRoot.FCurrentRecord >= LRoot.FVisible.Count then
          begin
            LRoot.FCurrentRecord := LRoot.FVisible.Count - 1;
          end;
          LRoot.DataEvent(deDataSetChange, 0);
          LRoot.Resync([]);
        end;
      finally
        LRoot.FNotifying := False;
      end;
    end;

    // 형제 클론(자기 자신 제외) 뷰 갱신 — 편집 주체가 원본이든 클론이든 데이터 코어는 공유이므로
    //   여기 모인 모든 커서가 최신 상태를 반영해야 한다.
    for var LClone in LRoot.FClones do
    begin
      if LClone = Self then
      begin
        Continue;
      end;

      LClone.FNotifying := True;
      try
        if LClone.Active then
        begin
          LClone.RebuildView;
          if LClone.FCurrentRecord >= LClone.FVisible.Count then
          begin
            LClone.FCurrentRecord := LClone.FVisible.Count - 1;
          end;
          LClone.DataEvent(deDataSetChange, 0);
          LClone.Resync([]);
        end;
      finally
        LClone.FNotifying := False;
      end;
    end;
  finally
    UnlockData;
  end;
end;

function TCustomMemoryDataSet.CloneCursor(AReset: Boolean): TCustomMemoryDataSet;
begin
  if not FOwnsData then
  begin
    raise EDatabaseError.Create(SRes(@SCloneOfCloneNotSupported));
  end;

  // 중첩 데이터셋(ftDataSet) 스키마는 CloneCursor 를 차단한다(v1) — 셀 홀더(자식 데이터셋 인스턴스)
  //   가 데이터 코어(FStore)와 함께 클론에 참조 공유되면, 원본/클론 커서가 같은 자식 인스턴스를
  //   동시에 Edit/Post 할 수 있어 자식 자신의 편집 상태(FEditActive/FEditRow)가 충돌한다.
  //   "차단 또는 스냅샷" 중 차단을 선택(브리프 계약) — 스냅샷(자식 deep-copy)은 백로그.
  for var LDef in FSchema do
  begin
    if SchemaTypeClass(LDef.DataType) = tcDataSet then
    begin
      raise EDatabaseError.Create(SRes(@SCloneCursorNotSupportedWithNestedFields));
    end;
  end;

  Result := TCustomDataSetClass(ClassType).Create(nil);
  try
    Result.AttachSharedData(Self, Self, AReset);
    Result.Open;
  except
    // Open 이 실패해도 Result 는 아직 FClones 에 등록되지 않았으므로 여기서 안전하게 해제한다
    //   (등록 후 실패 시 caller 가 참조를 못 받아 orphan 클론이 누수되는 것을 방지).
    Result.Free;
    raise;
  end;

  FClones.Add(Result);
end;

procedure TCustomMemoryDataSet.CloneCursor(ASource: TCustomMemoryDataSet; AReset: Boolean; AKeepSettings: Boolean);
begin
  if ASource = nil then
  begin
    raise EDatabaseError.Create(SRes(@SCloneSourceNotMemory));
  end;

  // 커서의 커서도 처음의 원본을 함께 본다
  var LRoot := if ASource.FOwnsData or (ASource.FMaster = nil) then ASource else ASource.FMaster;
  if (LRoot = Self) or FOwnsData and (FClones.Count > 0) then
  begin
    raise EDatabaseError.Create(SRes(@SCloneHasClones));
  end;

  for var LDef in LRoot.FSchema do
  begin
    if SchemaTypeClass(LDef.DataType) = tcDataSet then
    begin
      raise EDatabaseError.Create(SRes(@SCloneCursorNotSupportedWithNestedFields));
    end;
  end;

  CheckNoUnsentChanges;
  Close;
  var LIndexName := FIndexName;
  var LIndexFields := FIndexFieldNames;
  var LStatusFilter := FStatusFilter;
  if not FOwnsData then
  begin
    if Assigned(FMaster) then
    begin
      FMaster.FClones.Remove(Self);
    end;

    DetachSharedData;
  end;

  // 앞 데이터에 딸린 것은 남기지 않는다
  ForgetKeys;
  FSortKeys := nil;
  FIndexName := '';
  FIndexFieldNames := '';
  FIndexPending := False;
  FRangeActive := False;
  FRangeStart := nil;
  FRangeEnd := nil;
  FStatusFilter := [];
  FMasterFilterActive := False;
  FMasterFieldIdx := nil;

  if AReset then
  begin
    Filtered := False;
    Filter := '';
    FilterOptions := [];
    OnFilterRecord := nil;
    MasterSource := nil;
    MasterFields := '';
    DetailFields := '';
  end
  else
  if not AKeepSettings then
  begin
    FIndexDefs.Assign(ASource.FIndexDefs);
    OnFilterRecord := ASource.OnFilterRecord;
    CanModify := ASource.CanModify;
  end;

  AttachSharedData(LRoot, ASource, AReset or AKeepSettings);
  LRoot.FClones.Add(Self);
  try
    if not AReset and AKeepSettings then
    begin
      FStatusFilter := LStatusFilter;
      if (LIndexName <> '') or (LIndexFields <> '') then
      begin
        PostponeIndex(LIndexName, LIndexFields);
      end;
    end
    else
    if not AReset then
    begin
      FIndexName := ASource.FIndexName;
      MasterFields := '';
      MasterSource := ASource.MasterSource;
      DetailFields := ASource.DetailFields;
      MasterFields := ASource.MasterFields;
    end;

    Open;
  except
    LRoot.FClones.Remove(Self);
    DetachSharedData;
    raise;
  end;
end;

procedure TCustomMemoryDataSet.GotoCurrent(ADataSet: TCustomMemoryDataSet);
begin
  if (ADataSet = nil) or (ADataSet.FStore <> FStore) then
  begin
    raise EDatabaseError.Create(SRes(@SGotoCurrentOther));
  end;

  CheckBrowseMode;
  ADataSet.CheckBrowseMode;
  var LRawRow := ADataSet.ShownRow;
  if (LRawRow < 0) or not GotoRawRow(LRawRow) then
  begin
    raise EDatabaseError.Create(SRes(@SGotoCurrentHidden));
  end;
end;

function TCustomMemoryDataSet.GetData: OleVariant;
begin
  if Length(FSchema) = 0 then
  begin
    Exit(Null);
  end;

  var LStream := TBytesStream.Create;
  try
    WriteSnapshot(LStream, True, srAll);
    Result := BytesToVariant(Copy(LStream.Bytes, 0, LStream.Size));
  finally
    LStream.Free;
  end;
end;

procedure TCustomMemoryDataSet.SetData(const AValue: OleVariant);
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    CheckNoUnsentChanges;
    if not CanClearStore then
    begin
      raise EDatabaseError.Create(SRes(@SCloneHasClones));
    end;

    Close;
    ClearDataKeepFields;
    Exit;
  end;

  if VarType(AValue) <> (varArray or varByte) then
  begin
    raise EDatabaseError.Create(SRes(@SDataNotPacket));
  end;

  var LStream := TBytesStream.Create(VariantToBytes(AValue));
  try
    KeepingIndex(
      procedure
      begin
        LoadFromStream(LStream);
      end);
  finally
    LStream.Free;
  end;

  Open;
end;

function TCustomMemoryDataSet.GetDelta: OleVariant;
begin
  if ChangeCount = 0 then
  begin
    Exit(Null);
  end;

  var LStream := TBytesStream.Create;
  try
    WriteDelta(LStream);
    Result := BytesToVariant(Copy(LStream.Bytes, 0, LStream.Size));
  finally
    LStream.Free;
  end;
end;

procedure TCustomMemoryDataSet.AppendData(const AData: OleVariant; AHitEOF: Boolean);
begin
  if VarIsNull(AData) or VarIsEmpty(AData) then
  begin
    Exit;
  end;

  if Length(FSchema) = 0 then
  begin
    SetData(AData);
    Exit;
  end;

  if Active then
  begin
    CheckBrowseMode;
  end;

  var LMore := TMemoryDataSet.Create(nil);
  try
    LMore.SetData(AData);
    var LFrom: TArray<Integer> := nil;
    SetLength(LFrom, Length(FSchema));
    for var F := 0 to High(FSchema) do
    begin
      LFrom[F] := LMore.FindFieldIndex(FSchema[F].Name);
    end;

    var LFirst := FStore.RowCount;
    BeginAppendBatch;
    try
      for var LRaw in LMore.RowsToSave(srAll) do
      begin
        var LRow := MakeDefaultRow;
        for var F := 0 to High(FSchema) do
        begin
          if LFrom[F] >= 0 then
          begin
            LRow[F] := LMore.FStore.GetCellVariant(LRaw, LFrom[F]);
          end;
        end;

        AppendLoadedRow(LRow, LFirst);
      end;
    finally
      EndAppendBatch;
    end;
  finally
    LMore.Free;
  end;
end;

function TCustomMemoryDataSet.VisibleRowCount: Integer;
begin
  Result := FVisible.Count;
end;

function TCustomMemoryDataSet.VisibleCellValue(AVisibleIndex, AFieldIndex: Integer): Variant;
begin
  if (AVisibleIndex < 0) or (AVisibleIndex >= FVisible.Count) then
  begin
    raise EDatabaseError.Create(SRes(@SVisibleCellValueRowIndexOutOfRange,
      [AVisibleIndex, FVisible.Count]));
  end;

  if (AFieldIndex < 0) or (AFieldIndex > High(FSchema)) then
  begin
    raise EDatabaseError.Create(SRes(@SVisibleCellValueFieldIndexOutOfRange,
      [AFieldIndex, Length(FSchema)]));
  end;

  var LRawIdx := FVisible[AVisibleIndex];
  Result := FStore.GetCellVariant(LRawIdx, AFieldIndex);
end;

{$ENDREGION}

{$REGION 'Visible / Sort / Filter / Locate'}

function TCustomMemoryDataSet.FindFieldIndex(const AName: string): Integer;
begin
  for var I := 0 to High(FSchema) do
    if SameText(FSchema[I].Name, AName) then
      Exit(I);
  Result := -1;
end;

function TCustomMemoryDataSet.SchemaFieldIndex(AField: TField): Integer;
begin
  if AField = nil then
  begin
    Exit(-1);
  end;

  // FieldDefs 는 스키마 순서로 추가되므로 데이터 필드의 FieldNo-1 = 스키마 인덱스.
  //   calc/lookup 필드(FieldNo=0)는 이름으로 해석.
  if AField.FieldNo > 0 then
  begin
    Result := AField.FieldNo - 1;
  end
  else
  begin
    Result := FindFieldIndex(AField.FieldName);
  end;
end;

procedure TCustomMemoryDataSet.ClearDataKeepFields;
begin
  CheckNoRowBatch;
  FStore.Clear;
  FRowStatus.Clear;
  FOriginal.Clear;
  FUnset.Clear;
  FVisible.Clear;
  FJournal.Clear;
  FCurrentRecord := -1;
end;

// ApplySort 의 Schwartzian 변환 1단계. Store 셀 1개(AStore/ARawRowIdx/AFieldIdx)를 O(1)에
//   TSortCell 로 사전 추출한다 — Variant 경유 없이 typed 게터를 바로 사용하므로, O(n log n)
//   비교 단계는 물론 이 추출 단계에서도 VarToStr/VarAsType/TryStrToBcd 재해석이 사라진다.
//   저장소는 이미 스키마 타입으로 typed 저장돼 있어(IsNull 로 확인된 이후) typed 게터가 변환
//   예외를 던질 수 없다 — NumValid 는 항상 True 로 수렴한다(Variant 시절의 "스키마·값 타입 불일치"
//   폴백 경로는 typed 저장소에서는 발생 자체가 불가능해진 구조적 단순화). RawValue 는 tcBcd 파싱
//   실패(값 자체가 숫자로 해석 불가한 문자열) 폴백을 위해서만 채운다 — CompareCellToValue 와 동일한
//   NULL 최소 규칙 유지.
function TCustomMemoryDataSet.ExtractSortCell(AStore: TColumnStore; ARawRowIdx: Integer; ATypeClass: TTypeClass; AFieldIdx: Integer): TSortCell;
begin
  Result := Default(TSortCell);
  if AStore.IsNull(ARawRowIdx, AFieldIdx) then
  begin
    Result.IsNull := True;
    Exit;
  end;

  case ATypeClass of
    tcString, tcMemo:
      Result.Str := AStore.GetStr(ARawRowIdx, AFieldIdx);
    tcInteger:
      begin
        Result.Whole := AStore.GetInt(ARawRowIdx, AFieldIdx);
        Result.NumValid := True;
      end;
    tcFloat, tcDateTime:
      begin
        // 실수 열의 큰 금액은 Double 이 같아도 다를 수 있다 — 금액으로 한 번 더 가른다.
        var LAmount: Currency;
        if (ATypeClass = tcFloat) and AStore.TryGetExactAmount(ARawRowIdx, AFieldIdx, LAmount) then
        begin
          Result.Whole := PInt64(@LAmount)^;
        end;

        // tcDateTime 도 동일 벡터(FFloatCols) 공용 — TDateTime 은 물리적으로 Double 이므로
        //   VarToDateTime(varDate Variant) 과 동일한 수치를 그대로 얻는다.
        Result.Num := AStore.GetFloat(ARawRowIdx, AFieldIdx);
        Result.NumValid := True;
      end;
    tcCurrency:
      begin
        var LCell := AStore.GetCurrency(ARawRowIdx, AFieldIdx);
        Result.Whole := PInt64(@LCell)^;
        Result.NumValid := True;
      end;
    tcBoolean:
      begin
        Result.Whole := Ord(AStore.GetBool(ARawRowIdx, AFieldIdx));
        Result.NumValid := True;
      end;
    tcBlob:
      ;   // BLOB — 정렬 불가, 동순위 처리(CompareSortCells 가 0 반환)
    tcBcd:
      begin
        // 문자열 비교('9.5' < '10.25' 역전 방지)가 아니라 수치 비교 — BcdCompare 사용
        Result.Str := AStore.GetStr(ARawRowIdx, AFieldIdx);
        Result.RawValue := Result.Str;   // BcdValid=False 시 CompareSortCells 의 VariantFallbackCompare 대상
        Result.BcdValid := TryStrToBcd(Result.Str, Result.Bcd, TFormatSettings.Invariant);
      end;
    tcDataSet:
      // 중첩 데이터셋 필드는 비교 불가 — SortBy/AddIndex/IndexFieldNames 진입점(ParseIndexFieldNames/
      //   BuildSortKeysFromIndexDef)에서 이미 선제 차단하지만, 방어적으로 여기서도 명시 예외.
      raise EDatabaseError.Create(SRes(@SNestedDataSetFieldNotSortComparable, [FSchema[AFieldIdx].Name]));
  else
    ;   // tcUnsupported — CompareSortCells 의 else 분기가 0(동순위) 반환
  end;
end;

// ApplySort 의 Schwartzian 변환 2단계. ExtractSortCell 로 사전 추출된 셀 2개를 비교한다 — Variant
//   재변환 없이 typed 필드(Num/Str/Bcd)만 사용한다. NULL 최소 규칙·타입클래스 분기·변환 실패 폴백은
//   원래 CompareRowsByField(구)와 동일하게 유지(값이 아니라 "언제 어떻게 비교하는지"만 이전).
function TCustomMemoryDataSet.CompareSortCells(const AL, AR: TSortCell; ATypeClass: TTypeClass; ACaseInsensitive: Boolean): Integer;

  // 실수 열의 셀을 금액으로 — 금액으로 저장된 셀(Whole)과 Double 셀을 견준다
  function RawAmountOf(const ACell: TSortCell): Int64;
  begin
    Result := ACell.Whole;
    if (Result = 0) and (Abs(ACell.Num) < 922337203685477.0) then
    begin
      var LAmount := FloatToCurr(ACell.Num);
      Result := PInt64(@LAmount)^;
    end;
  end;

  // 타입 강제 변환 실패 시 Variant 자체 비교로 폴백(원본 CompareRowsByField 와 동일 패턴)
  function VariantFallbackCompare(const ALeft, ARight: Variant): Integer;
  begin
    case VarCompareValue(ALeft, ARight) of
      vrLessThan:
        Result := -1;
      vrGreaterThan:
        Result := 1;
    else
      Result := 0;
    end;
  end;

begin
  if AL.IsNull and AR.IsNull then
  begin
    Exit(0);
  end;

  if AL.IsNull then
  begin
    Exit(-1);
  end;

  if AR.IsNull then
  begin
    Exit(1);
  end;

  case ATypeClass of
    tcString, tcMemo:
      if ACaseInsensitive then
        Result := AnsiCompareText(AL.Str, AR.Str)
      else
        Result := AnsiCompareStr(AL.Str, AR.Str);
    tcInteger, tcCurrency, tcBoolean:
      if AL.NumValid and AR.NumValid then
        Result := CompareValue(AL.Whole, AR.Whole)
      else
        Result := VariantFallbackCompare(AL.RawValue, AR.RawValue);
    tcFloat, tcDateTime:
      if AL.NumValid and AR.NumValid then
      begin
        Result := CompareValue(AL.Num, AR.Num);
        if (Result = 0) and ((AL.Whole <> 0) or (AR.Whole <> 0)) then
          Result := CompareValue(RawAmountOf(AL), RawAmountOf(AR));
      end
      else
        Result := VariantFallbackCompare(AL.RawValue, AR.RawValue);
    tcBlob:
      Result := 0;   // BLOB — 정렬 불가, 동순위 처리
    tcBcd:
      if AL.BcdValid and AR.BcdValid then
        Result := BcdCompare(AL.Bcd, AR.Bcd)
      else
        Result := VariantFallbackCompare(AL.RawValue, AR.RawValue);
  else
    Result := 0;   // tcUnsupported/tcDataSet(추출 단계에서 이미 예외) — 도달 시 동순위
  end;
end;

function TCustomMemoryDataSet.CompareCellToValue(AFieldIdx: Integer; const ACell, ABound: Variant; ACaseInsensitive: Boolean): Integer;

  // 타입 강제 변환 실패 시 Variant 자체 비교로 폴백(ExtractSortCell/CompareSortCells 와 동일 패턴)
  function VariantFallbackCompare(const ALeft, ARight: Variant): Integer;
  begin
    case VarCompareValue(ALeft, ARight) of
      vrLessThan:
        Result := -1;
      vrGreaterThan:
        Result := 1;
    else
      Result := 0;
    end;
  end;

begin
  if VarIsNull(ACell) and VarIsNull(ABound) then
  begin
    Exit(0);
  end;

  if VarIsNull(ACell) then
  begin
    Exit(-1);   // NULL 셀은 모든 값보다 작다(CompareSortCells 의 NULL 최소 규칙과 동일)
  end;

  if VarIsNull(ABound) then
  begin
    Exit(1);
  end;

  // CompareSortCells 와 동일한 타입클래스 분기 — 행-행 대신 행-경계값 비교에 적용.
  try
    case SchemaTypeClass(FSchema[AFieldIdx].DataType) of
      tcString, tcMemo:
        if ACaseInsensitive then
          Result := AnsiCompareText(VarToStr(ACell), VarToStr(ABound))
        else
          Result := AnsiCompareStr(VarToStr(ACell), VarToStr(ABound));
      tcInteger, tcFloat, tcCurrency:
        Result := CompareNumbers(ACell, ABound);
      tcDateTime:
        Result := CompareValue(VarToDateTime(ACell), VarToDateTime(ABound));
      tcBoolean:
        begin
          var LBoolCell: Boolean := VarAsType(ACell, varBoolean);
          var LBoolBound: Boolean := VarAsType(ABound, varBoolean);
          Result := CompareValue(Ord(LBoolCell), Ord(LBoolBound));
        end;
      tcBlob:
        Result := 0;   // BLOB — 비교 불가, 동순위 처리
      tcBcd:
        begin
          // 문자열 비교('9.5' < '10.25' 역전 방지)가 아니라 수치 비교 — BcdCompare 사용
          var LBcdCell: TBcd;
          var LBcdBound: TBcd;
          if TryStrToBcd(VarToStr(ACell), LBcdCell, TFormatSettings.Invariant) and
             TryStrToBcd(VarToStr(ABound), LBcdBound, TFormatSettings.Invariant) then
            Result := BcdCompare(LBcdCell, LBcdBound)
          else
            Result := VariantFallbackCompare(ACell, ABound);
        end;
      tcDataSet:
        // 중첩 데이터셋 필드는 비교 불가(Range 경계 등) — ParseIndexFieldNames/BuildSortKeysFromIndexDef
        //   에서 이미 선제 차단하지만, 방어적으로 여기서도 명시 예외.
        raise EDatabaseError.Create(SRes(@SNestedDataSetFieldNotRangeComparable, [FSchema[AFieldIdx].Name]));
    else
      Result := 0;
    end;
  except
    on EVariantError do
      Result := VariantFallbackCompare(ACell, ABound);
    on EConvertError do
      Result := VariantFallbackCompare(ACell, ABound);
  end;
end;

// FSortKeys 순서(k=0..)로 행 튜플과 경계 튜플을 사전식 비교한다. 경계 원소가 Null/Empty 이거나
//   경계 배열이 그 위치보다 짧으면(prefix 경계) 그 지점에서 비교를 중단·0(일치) 반환한다
//   — TClientDataSet 표준의 "부분 키만 지정하면 그 접두어로 범위를 절단" 시맨틱과 동일.
function TCustomMemoryDataSet.CompareTupleToBoundary(ARawRowIdx: Integer; const ABoundary: TArray<Variant>): Integer;
begin
  Result := 0;
  for var K := 0 to High(FSortKeys) do
  begin
    if (K >= Length(ABoundary)) or VarIsNull(ABoundary[K]) or VarIsEmpty(ABoundary[K]) then
    begin
      Exit(0);
    end;

    var LCell := FStore.GetCellVariant(ARawRowIdx, FSortKeys[K].FieldIdx);
    Result := CompareCellToValue(FSortKeys[K].FieldIdx, LCell, ABoundary[K], FSortKeys[K].CaseInsensitive);
    if Result <> 0 then
    begin
      Exit;
    end;
  end;
end;


procedure TCustomMemoryDataSet.ResetVisible;
begin
  FVisible.Clear;
  FVisible.Capacity := FStore.RowCount;
  for var I := 0 to FStore.RowCount - 1 do
  begin
    if (FStatusFilter = []) or FShowAllRows then
    begin
      if FRowStatus[I] <> susDeleted then
      begin
        FVisible.Add(I);
      end;
    end
    else
    begin
      if FRowStatus[I] in FStatusFilter then
      begin
        FVisible.Add(I);
      end;
    end;
  end;
end;

procedure TCustomMemoryDataSet.RebuildVisibleAfterAppend(ARawRowIdx: Integer);
begin
  PlaceRow(ARawRowIdx, -1);
end;

{ Filter 글의 식 — ApplyFilter 와 편집 뒤 한 행만 다시 보는 InternalPost 가 같이 쓴다 }
function TCustomMemoryDataSet.CreateFilterExpr(const AText: string): TObject;
begin
  Result := TFilterExpr.Create(AText, FilterOptions,
    function(AName: string): Integer
    begin
      Result := FindFieldIndex(AName);
    end,
    function(AIdx: Integer): TFieldType
    begin
      if (AIdx >= 0) and (AIdx < Length(FSchema)) then
      begin
        Result := FSchema[AIdx].DataType;
      end
      else
      begin
        Result := ftUnknown;
      end;
    end);
end;

procedure TCustomMemoryDataSet.ApplyFilter;
var
  LRawIdx: Integer;
  LExpr: TFilterExpr;
  LKeep: TList<Integer>;
  LSaved: TDataSetState;
  LAccept: Boolean;
begin
  // 커서가 닫혀 있으면 보류 — InternalOpen 이 Open 시점에 재적용한다.
  //   (닫힌 상태에선 Fields 미바인딩이라 OnFilterRecord 핸들러가 안전하지 않음)
  if not FCursorOpen then
  begin
    Exit;
  end;

  if not Filtered or FShowAllRows then
  begin
    Exit;
  end;

  var LText := Trim(Filter);
  if (LText = '') and not Assigned(OnFilterRecord) then
  begin
    Exit;
  end;

  if FVisible.Count = 0 then
  begin
    Exit;
  end;

  LExpr := nil;
  if LText <> '' then
  begin
    LExpr := TFilterExpr(CreateFilterExpr(LText));
  end;

  try
    LKeep := TList<Integer>.Create;
    try
      LKeep.Capacity := FVisible.Count;
      LSaved := SetTempState(dsFilter);
      try
        for var I := 0 to FVisible.Count - 1 do
        begin
          LRawIdx := FVisible[I];
          LAccept := True;
          if Assigned(OnFilterRecord) then
          begin
            // FFilterRowIdx(→GetActiveFieldValue)는 OnFilterRecord 의 FieldByName 경로 전용 —
            //   LExpr.Evaluate 는 FStore.ExtractRow(LRawIdx) 를 직접 받으므로 핸들러가 없으면 이
            //   셋업 자체가 불필요하다(행당 try/finally + 필드 대입 2회 제거).
            FFilterRowIdx := LRawIdx;
            try
              OnFilterRecord(Self, LAccept);
            finally
              FFilterRowIdx := -1;
            end;
          end;

          if LAccept and Assigned(LExpr) then
          begin
            // (Store, RawRowIdx) 직접 전달 — 콜백(AGetValue) 간접호출도, 행 전체 ExtractRow 박싱도
            // 없이 비교에 실제 쓰이는 컬럼만 typed 게터로 읽는다(핫패스 typed 직결 — Task2).
            LAccept := LExpr.Evaluate(FStore, LRawIdx);
          end;

          if LAccept then
          begin
            LKeep.Add(LRawIdx);
          end;
        end;
      finally
        RestoreState(LSaved);
        ForgetFilterBuffer;
      end;

      FVisible.Clear;
      FVisible.AddRange(LKeep.ToArray);
    finally
      LKeep.Free;
    end;
  finally
    LExpr.Free;
  end;
end;

function TCustomMemoryDataSet.ParseIndexFieldNames(const AText: string): TArray<TDataSetSortKey>;
var
  LKeys: TList<TDataSetSortKey>;
begin
  LKeys := TList<TDataSetSortKey>.Create;
  try
    for var LItem in AText.Split([';', ','], TStringSplitOptions.ExcludeEmpty) do
    begin
      var LTokens := LItem.Trim.Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
      if Length(LTokens) = 0 then
      begin
        Continue;
      end;

      var LKey := Default(TDataSetSortKey);
      LKey.FieldIdx := FindFieldIndex(LTokens[0]);
      if LKey.FieldIdx < 0 then
      begin
        raise EDatabaseError.Create(SRes(@SIndexFieldNamesFieldNotFound, [LTokens[0]]));
      end;

      if SchemaTypeClass(FSchema[LKey.FieldIdx].DataType) = tcDataSet then
      begin
        raise EDatabaseError.Create(SRes(@SIndexFieldNamesNestedFieldNotSortable, [LTokens[0]]));
      end;

      for var I := 1 to High(LTokens) do
      begin
        if SameText(LTokens[I], 'ASC') then
        begin
          LKey.Descending := False;
        end
        else
        if SameText(LTokens[I], 'DESC') then
        begin
          LKey.Descending := True;
        end
        else
        if SameText(LTokens[I], 'CIS') then
        begin
          LKey.CaseInsensitive := True;
        end
        else
        if SameText(LTokens[I], 'CS') then
        begin
          LKey.CaseInsensitive := False;
        end
        else
        begin
          raise EDatabaseError.Create(SRes(@SIndexFieldNamesUnknownDirective, [LTokens[I]]));
        end;
      end;

      LKeys.Add(LKey);
    end;

    Result := LKeys.ToArray;
  finally
    LKeys.Free;
  end;
end;

function TCustomMemoryDataSet.BuildSortKeysFromIndexDef(ADef: TIndexDef): TArray<TDataSetSortKey>;
var
  LFieldNames: TArray<string>;
  LDescNames: TArray<string>;
  LCaseInsNames: TArray<string>;

  // ANames(';'/',' 구분 필드명 목록) 안에 AName 이 대소문자 무시로 존재하는지 판정한다 —
  //   DescFields/CaseInsFields 개별 지정 확인 전용.
  function NameInList(const ANames: TArray<string>; const AName: string): Boolean;
  begin
    for var LName in ANames do
    begin
      if SameText(LName.Trim, AName) then
      begin
        Exit(True);
      end;
    end;

    Result := False;
  end;

begin
  LFieldNames := ADef.Fields.Split([';', ','], TStringSplitOptions.ExcludeEmpty);
  LDescNames := ADef.DescFields.Split([';', ','], TStringSplitOptions.ExcludeEmpty);
  LCaseInsNames := ADef.CaseInsFields.Split([';', ','], TStringSplitOptions.ExcludeEmpty);

  SetLength(Result, Length(LFieldNames));
  for var I := 0 to High(LFieldNames) do
  begin
    var LName := LFieldNames[I].Trim;
    var LKey := Default(TDataSetSortKey);
    LKey.FieldIdx := FindFieldIndex(LName);
    if LKey.FieldIdx < 0 then
    begin
      raise EDatabaseError.Create(SRes(@SIndexNameFieldNotFound, [ADef.Name, LName]));
    end;

    if SchemaTypeClass(FSchema[LKey.FieldIdx].DataType) = tcDataSet then
    begin
      raise EDatabaseError.Create(SRes(@SIndexNameNestedFieldNotSortable, [ADef.Name, LName]));
    end;

    LKey.Descending := (ixDescending in ADef.Options) or NameInList(LDescNames, LName);
    LKey.CaseInsensitive := (ixCaseInsensitive in ADef.Options) or NameInList(LCaseInsNames, LName);
    Result[I] := LKey;
  end;
end;

const
  // 병렬 정렬 임계값 — 행 수가 이 미만이거나 코어가 부족하면 병렬화 오버헤드(태스크 생성·머지)가
  //   이득을 넘어서므로 기존 단일 스레드 경로를 그대로 사용한다(소형 데이터셋 무회귀).
  SORT_PARALLEL_MIN_ROWS = 32000;
  SORT_PARALLEL_MIN_CORES = 3;
  // 정렬 청크 수 상한 — 태스크 생성/k-way 머지 비용이 과도해지지 않도록 코어 수를 이 값으로 clamp.
  SORT_PARALLEL_MAX_CHUNKS = 8;

// ApplySort 병렬 경로 2단계(청크 정렬+머지) — 위치 배열(APositions)을 AChunkCount 개 구간으로 균등
//   분할해(Length(APositions)와 AChunkCount 만으로 경계 결정 — 스레드 스케줄링과 무관) 각 구간을
//   TParallel.&For 로 병렬 TArray.Sort(동일 비교자) 한 뒤, 정렬된 구간들을 k-way 머지로 합친다.
//   구간 자체가 서로소(disjoint)이므로 워커들은 같은 배열(LPos)의 서로 다른 슬라이스만 쓴다 — 공유
//   가변 상태 없음. 동순위(비교 결과 0) 원소가 여러 구간에 걸쳐 있으면 항상 구간 번호가 낮은 쪽을
//   먼저 채택한다(아래 '<' 비교 — 이미 채택된 LBest 를 동순위로는 갱신하지 않음). 구간 경계·채택
//   규칙 모두 입력(Length/AChunkCount)에만 의존하므로, 스레드 스케줄링이 달라져도 최종 순열은
//   항상 동일하다(결정적). 워커 예외는 TParallel.&For 가 호출 스레드로 재전파한다.
//   주의: "결정적" ≠ "순차 경로와 동일한 동순위 순서" — 이 낮은-구간-우선 규칙은 구간(청크) *사이*의
//   동순위만 정한다. 구간 *내부* 정렬은 TArray.Sort(안정 정렬 아님)라 원 순서 보존을 보장하지
//   않으며, 순차 경로(ApplySort 의 비병렬 분기, 전체를 한 번에 TArray.Sort)도 동일하게 안정
//   정렬이 아니다. 따라서 같은 입력이라도 병렬 경로와 순차 경로가 산출하는 동순위 원소의 상대
//   순서는 서로 달라질 수 있다(각 경로 내부적으로는 결정적이지만, 경로 간에는 비교 불가) —
//   Group/Amount 등 정렬 키 자체의 오름/내림차순 계약(비동순위 순서)은 두 경로 모두 항상 지킨다.
//   주의: 청크 번호(C)는 반드시 TParallel.&For 의 클로저 파라미터로 받는다(캡처가 아님) — for 루프
//   밖에서 TTask.Run 을 반복 호출하며 루프 본문에서 새로 선언한 지역 변수(LFrom/LLen)를 캡처하는
//   방식은 실측 결과 여러 태스크가 마지막 반복의 캡처를 공유해 같은 구간을 동시에 정렬하는 레이스로
//   이어졌다(2회 정렬 결과가 달라지는 비결정성 — Sort_Parallel_Deterministic 최초 실패로 발견,
//   상세는 tune-t1-report.md 참조).
procedure ParallelSortPositions(var APositions: TArray<Integer>; const AComparer: IComparer<Integer>; AChunkCount: Integer);
var
  LPos: TArray<Integer>;          // APositions 사본(같은 배열 참조) — var 파라미터는 클로저가
                                   //   직접 캡처할 수 없으므로(E2555) 지역 변수로 경유한다
  LChunkStart: TArray<Integer>;   // 청크 경계(길이=AChunkCount+1, 마지막 원소=Length(APositions))
  LMerged: TArray<Integer>;
  LCursors: TArray<Integer>;      // 청크별 머지 진행 커서(초기값=해당 청크 시작 오프셋)
begin
  LPos := APositions;
  var LCount := Length(LPos);
  if AChunkCount < 2 then
  begin
    TArray.Sort<Integer>(LPos, AComparer);
    APositions := LPos;
    Exit;
  end;

  // 청크 경계 — 나머지를 앞쪽 청크부터 1개씩 분배(균등 분할)
  SetLength(LChunkStart, AChunkCount + 1);
  var LBase := LCount div AChunkCount;
  var LRemainder := LCount mod AChunkCount;
  LChunkStart[0] := 0;
  for var C := 0 to AChunkCount - 1 do
  begin
    var LSize := LBase;
    if C < LRemainder then
    begin
      Inc(LSize);
    end;
    LChunkStart[C + 1] := LChunkStart[C] + LSize;
  end;

  // 청크별 정렬 — 서로소 구간을 각각 병렬로 정렬한다. TParallel.&For 는 청크 번호(C)를 클로저의
  //   파라미터로 넘겨주므로(캡처가 아님) 반복별 값이 항상 정확히 분리된다 — 루프 밖에서 TTask.Run
  //   을 반복 호출하며 지역 변수(LFrom/LLen)를 캡처하는 방식은 실측 결과 여러 태스크가 동일한
  //   (마지막 반복의) 캡처를 공유해 같은 구간을 동시에 정렬하는 레이스로 이어졌다(2회 정렬 결과가
  //   달라지는 비결정성 실증 — Sort_Parallel_Deterministic 최초 실패로 발견). TParallel.&For 의
  //   파라미터 전달 방식은 위 병렬 키 추출과 동일 패턴이며 이 문제가 원천적으로 발생하지 않는다.
  TParallel.For(0, AChunkCount - 1,
    procedure(C: Integer)
    begin
      var LFrom := LChunkStart[C];
      var LLen := LChunkStart[C + 1] - LFrom;
      if LLen > 1 then
      begin
        TArray.Sort<Integer>(LPos, AComparer, LFrom, LLen);
      end;
    end);

  // k-way 머지 — 정렬된 청크들을 병합 버퍼로 합친다.
  SetLength(LMerged, LCount);
  SetLength(LCursors, AChunkCount);
  for var C := 0 to AChunkCount - 1 do
  begin
    LCursors[C] := LChunkStart[C];
  end;

  for var I := 0 to LCount - 1 do
  begin
    var LBest := -1;
    for var C := 0 to AChunkCount - 1 do
    begin
      if LCursors[C] >= LChunkStart[C + 1] then
      begin
        Continue;
      end;

      if (LBest = -1) or (AComparer.Compare(LPos[LCursors[C]], LPos[LCursors[LBest]]) < 0) then
      begin
        LBest := C;
      end;
    end;

    LMerged[I] := LPos[LCursors[LBest]];
    Inc(LCursors[LBest]);
  end;

  APositions := LMerged;
end;

// Schwartzian 변환 — 정렬 키를 O(n·k) 로 1회 사전 추출(ExtractSortCell)한 뒤, O(n log n) 비교
//   단계(TArray.Sort)에서는 typed 캐시(TSortCell)만 사용해 Variant 재해석을 제거한다. 초기
//   배열 순서·비교자 결과가 이전(CompareRowsByKeys 경유, 원본 raw 인덱스 정렬)과 항상 동일하므로
//   TArray.Sort(비안정)의 동순위 처리 순서도 이전과 완전히 동일하다 — LArr 는 이전과 동일한 원본
//   FVisible 순서로 시작하고, 위치(0..N-1) 정렬 후 LArr[] 로 raw 인덱스를 역참조하기 때문에 위치별
//   비교 시퀀스가 이전과 1:1 대응한다.
//   주의: 병렬 경로(행 수 ≥ SORT_PARALLEL_MIN_ROWS 이고 코어 ≥ SORT_PARALLEL_MIN_CORES 일 때만 활성):
//   ①키 추출은 TParallel.&For 로 병렬화한다 — 각 위치(I)는 자기 슬롯(LKeyTable[I*LKeyCount+K])만
//   쓰는 분리 기록(disjoint write)이라 락이 필요 없다. Store(FStore)는 읽기 전용으로만 접근하므로
//   데이터 조작 API 가 아니다(정렬 중 Store 는 절대 변경되지 않는다 — RebuildView 내부 단일 조작
//   흐름). ②정렬은 ParallelSortPositions(청크 분할+TParallel.&For+k-way 머지)로 병렬화한다. 두
//   단계 모두 임계값 미달 시 기존 단일 스레드 경로로 정확히 폴백해 소형 데이터셋은 무회귀다.
procedure TCustomMemoryDataSet.ApplySort;
begin
  SortRows(FVisible);
end;

procedure TCustomMemoryDataSet.SortRows(ARows: TList<Integer>);
var
  LArr: TArray<Integer>;           // ARows 원본 순서의 raw 행 인덱스(위치별)
  LTypeClasses: TArray<TTypeClass>;
  LKeyTable: TArray<TSortCell>;  // flat [pos * LKeyCount + k]
  LPositions: TArray<Integer>;
  LCount: Integer;
  LKeyCount: Integer;
  LUseParallel: Boolean;
begin
  if Length(FSortKeys) = 0 then
  begin
    Exit;
  end;

  LArr := ARows.ToArray;
  LCount := Length(LArr);
  LKeyCount := Length(FSortKeys);
  if LCount = 0 then
  begin
    Exit;
  end;

  SetLength(LTypeClasses, LKeyCount);
  for var K := 0 to LKeyCount - 1 do
  begin
    LTypeClasses[K] := SchemaTypeClass(FSchema[FSortKeys[K].FieldIdx].DataType);
  end;

  LUseParallel := (LCount >= SORT_PARALLEL_MIN_ROWS) and (TThread.ProcessorCount >= SORT_PARALLEL_MIN_CORES);

  SetLength(LKeyTable, LCount * LKeyCount);
  if LUseParallel then
  begin
    TParallel.For(0, LCount - 1,
      procedure(I: Integer)
      begin
        for var K := 0 to LKeyCount - 1 do
        begin
          LKeyTable[I * LKeyCount + K] := ExtractSortCell(FStore, LArr[I], LTypeClasses[K], FSortKeys[K].FieldIdx);
        end;
      end);
  end
  else
  begin
    for var I := 0 to LCount - 1 do
    begin
      for var K := 0 to LKeyCount - 1 do
      begin
        LKeyTable[I * LKeyCount + K] := ExtractSortCell(FStore, LArr[I], LTypeClasses[K], FSortKeys[K].FieldIdx);
      end;
    end;
  end;

  SetLength(LPositions, LCount);
  for var I := 0 to LCount - 1 do
  begin
    LPositions[I] := I;
  end;

  var LComparer := TComparer<Integer>.Construct(
    function(const L, R: Integer): Integer
    begin
      Result := 0;
      for var K := 0 to LKeyCount - 1 do
      begin
        Result := CompareSortCells(LKeyTable[L * LKeyCount + K], LKeyTable[R * LKeyCount + K],
          LTypeClasses[K], FSortKeys[K].CaseInsensitive);
        if FSortKeys[K].Descending then
        begin
          Result := -Result;
        end;

        if Result <> 0 then
        begin
          Exit;
        end;
      end;

      Result := L - R;   // 값이 같은 행은 넣은 순서대로
    end);

  if LUseParallel then
  begin
    ParallelSortPositions(LPositions, LComparer, System.Math.Min(SORT_PARALLEL_MAX_CHUNKS, TThread.ProcessorCount));
  end
  else
  begin
    TArray.Sort<Integer>(LPositions, LComparer);
  end;

  ARows.Clear;
  ARows.Capacity := LCount;
  for var I := 0 to LCount - 1 do
  begin
    ARows.Add(LArr[LPositions[I]]);
  end;
end;

function TCustomMemoryDataSet.RowsToSave(ARows: TSaveRows): TArray<Integer>;
begin
  if ARows = srVisible then
  begin
    Exit(FVisible.ToArray);
  end;

  var LRows := TList<Integer>.Create;
  try
    LRows.Capacity := FStore.RowCount;
    for var I := 0 to FStore.RowCount - 1 do
    begin
      if FRowStatus[I] <> susDeleted then
      begin
        LRows.Add(I);
      end;
    end;

    SortRows(LRows);
    Result := LRows.ToArray;
  finally
    LRows.Free;
  end;
end;

procedure TCustomMemoryDataSet.CheckNoUnsentChanges;
begin
  if HasUnsentChanges then
  begin
    raise EDatabaseError.Create(SRes(@SLoadOverUnsentChanges, [ChangeCount]));
  end;
end;

function TCustomMemoryDataSet.HasUnsentChanges: Boolean;
begin
  Result := False;
end;

procedure TCustomMemoryDataSet.RebuildView;
begin
  LockData;
  try
    CalcInternalRows(0, FStore.RowCount - 1, True);   // 막 불러온 행
    ResetVisible;
    ApplyFilter;
    ApplyMasterFilter;   // 마스터-디테일 마스터필터(뷰 상태) — 기존 필터와 AND 결합
    ApplySort;
    CutToRange;   // 정렬 확정 후 경계로 FVisible 절단

    if FAggregatesActive then
    begin
      RecalcAggregates;   // 뷰(FVisible/FSortKeys) 확정 직후 유지형 집계 재계산
    end;
  finally
    UnlockData;
  end;
end;

// FSortKeys 확정 후 공통 후처리 — Range 는 FSortKeys(정렬 키) 위치에 종속된 경계 값이므로,
//   정렬 키가 바뀌면 스테일 경계(타입 불일치·키 부재)가 남지 않도록 함께 리셋한 뒤 RebuildView 로
//   즉시 재적용한다. SetIndexFieldNames/SetIndexName 공용(둘 다 FSortKeys 확정 → 이 메서드 호출).
procedure TCustomMemoryDataSet.ApplySortKeysChange(const ASortKeys: TArray<TDataSetSortKey>);
begin
  if State = dsSetKey then
  begin
    Cancel;
  end;

  ForgetKeys;   // 찾을 값은 인덱스에 딸린 것이다
  FSortKeys := ASortKeys;
  FRangeActive := False;
  FRangeStart := [];
  FRangeEnd := [];
  RebuildView;
  if Active then
  begin
    DataEvent(deDataSetChange, 0);
    Resync([]);
    First;
  end;
end;

function TCustomMemoryDataSet.CanResolveIndex: Boolean;
begin
  Result := (Length(FSchema) > 0) and not (csLoading in ComponentState);
end;

// 필드 구성이 아직 없을 때 정한 인덱스 — 이름만 적어 두고 열 때 푼다.
procedure TCustomMemoryDataSet.PostponeIndex(const AIndexName, AFieldNames: string);
begin
  FIndexName := AIndexName;
  FIndexFieldNames := AFieldNames;
  FSortKeys := nil;
  ForgetKeys;
  FIndexPending := True;
end;

procedure TCustomMemoryDataSet.ResolvePostponedIndex;
begin
  if not FIndexPending and (FIndexName = '') then
  begin
    Exit;
  end;

  // 이름 있는 인덱스는 닫힌 동안 정의가 바뀌었을 수 있어 열 때마다 다시 푼다.
  if FIndexName <> '' then
  begin
    FSortKeys := BuildSortKeysFromIndexDef(FIndexDefs.Find(FIndexName));
  end
  else
  begin
    FSortKeys := ParseIndexFieldNames(FIndexFieldNames);
  end;

  if FIndexPending then
  begin
    FRangeActive := False;
    FRangeStart := [];
    FRangeEnd := [];
    FIndexPending := False;
  end;
end;

type
  TUniqueGuard = class
  public
    IndexName: string;
    Keys: TArray<TDataSetSortKey>;
    Rows: TDictionary<string, Integer>;   // 키 값 → 그 값을 가진 행 수
    constructor Create;
    destructor Destroy; override;
    procedure Add(const AKeyText: string);
    procedure Release(const AKeyText: string);
  end;

constructor TUniqueGuard.Create;
begin
  inherited;
  Rows := TDictionary<string, Integer>.Create;
end;

destructor TUniqueGuard.Destroy;
begin
  Rows.Free;
  inherited;
end;

procedure TUniqueGuard.Add(const AKeyText: string);
begin
  if AKeyText = '' then
  begin
    Exit;
  end;

  var LCount: Integer;
  if not Rows.TryGetValue(AKeyText, LCount) then
  begin
    LCount := 0;
  end;

  Rows.AddOrSetValue(AKeyText, LCount + 1);
end;

procedure TUniqueGuard.Release(const AKeyText: string);
begin
  var LCount: Integer;
  if (AKeyText = '') or not Rows.TryGetValue(AKeyText, LCount) then
  begin
    Exit;
  end;

  if LCount > 1 then
  begin
    Rows.AddOrSetValue(AKeyText, LCount - 1);
  end
  else
  begin
    Rows.Remove(AKeyText);
  end;
end;

{ 같은 값이면 같은 글자가 되게 — 저장소에 들어갈 타입으로 읽는다 }
function KeyValueText(const AValue: Variant; ATypeClass: TTypeClass; ACaseInsensitive: Boolean): string;

  function AmountText(const AAmount: Currency): string;
  begin
    Result := CurrToStr(AAmount, TFormatSettings.Invariant);
  end;

  function FloatText(const AFloat: Double): string;
  begin
    // 금액으로 옮겨도 같은 수면 금액으로 — 0.1 과 금액 0.1 은 같은 값이다.
    if Abs(AFloat) < 900000000000000.0 then
    begin
      var LAmount := FloatToCurr(AFloat);
      if CurrToFloat(LAmount) = AFloat then
      begin
        Exit(AmountText(LAmount));
      end;
    end;

    Result := '#' + IntToHex(PInt64(@AFloat)^, 16);
  end;

begin
  case ATypeClass of
    tcInteger:
      Result := IntToStr(Int64(VarAsType(AValue, varInt64)));
    tcFloat:
      Result := if VarType(AValue) = varCurrency then AmountText(TVarData(AValue).VCurrency) else FloatText(Double(VarAsType(AValue, varDouble)));
    tcCurrency:
      Result := AmountText(Currency(VarAsType(AValue, varCurrency)));
    tcDateTime:
      Result := FloatText(Double(VarAsType(AValue, varDouble)));
    tcBoolean:
      Result := if Boolean(VarAsType(AValue, varBoolean)) then '1' else '0';
    tcBlob:
      Result := TBase64.Encode(VariantToBytes(AValue));
    tcBcd:
      begin
        Result := if VarType(AValue) = varCurrency then AmountText(TVarData(AValue).VCurrency) else VarToStr(AValue);
        if Pos('.', Result) > 0 then
        begin
          Result := Result.TrimRight(['0']).TrimRight(['.']);
        end;
      end;
  else
    Result := VarToStr(AValue);
    if ACaseInsensitive then
    begin
      Result := AnsiLowerCase(Result);
    end;
  end;
end;

{ 행의 키 — 어느 키 필드라도 NULL 이면 '' }
function UniqueKeyText(AGuard: TUniqueGuard; const ASchema: TArray<TMemoryFieldDef>; const ARow: TMemoryRow): string;
begin
  Result := '';
  for var I := 0 to High(AGuard.Keys) do
  begin
    var LFieldIdx := AGuard.Keys[I].FieldIdx;
    if VarIsNull(ARow[LFieldIdx]) or VarIsEmpty(ARow[LFieldIdx]) then
    begin
      Exit('');
    end;

    var LText := KeyValueText(ARow[LFieldIdx], SchemaTypeClass(ASchema[LFieldIdx].DataType), AGuard.Keys[I].CaseInsensitive);
    Result := Result + IntToStr(Length(LText)) + ':' + LText;
  end;
end;

procedure RaiseDuplicate(AGuard: TUniqueGuard; const ASchema: TArray<TMemoryFieldDef>; const ARow: TMemoryRow);
begin
  var LText := '';
  for var LKey in AGuard.Keys do
  begin
    LText := LText + (if LText = '' then '' else ', ') + ASchema[LKey.FieldIdx].Name + ' = ' + VarToStr(ARow[LKey.FieldIdx]);
  end;

  raise EDuplicateKey.Create(SRes(@SUniqueIndexDuplicate, [AGuard.IndexName, LText]));
end;

{ 오류 글에 쓸 값 }
function CellText(const AValue: Variant): string;
begin
  Result := if VarIsArray(AValue) then '(BLOB)' else VarToStr(AValue);
end;

function TCustomMemoryDataSet.UniqueHost: TCustomMemoryDataSet;
begin
  Result := if FOwnsData or (FMaster = nil) then Self else FMaster;
end;

function TCustomMemoryDataSet.ReadyUniqueGuards: Boolean;
begin
  var LSignature := '';
  for var I := 0 to FIndexDefs.Count - 1 do
  begin
    var LDef := FIndexDefs[I];
    if [ixUnique, ixPrimary] * LDef.Options <> [] then
    begin
      LSignature := LSignature + LDef.Name + #1 + LDef.Fields + #1 + LDef.CaseInsFields +
        (if ixCaseInsensitive in LDef.Options then #2 else #1);
    end;
  end;

  Result := LSignature <> '';
  if Result and (LSignature = FUniqueSignature) and (FUniqueVersion = FStore.Version) then
  begin
    Exit;
  end;

  FUniqueSignature := '';
  FUniqueGuards.Clear;
  if not Result then
  begin
    Exit;
  end;

  for var I := 0 to FIndexDefs.Count - 1 do
  begin
    var LDef := FIndexDefs[I];
    if [ixUnique, ixPrimary] * LDef.Options = [] then
    begin
      Continue;
    end;

    var LGuard := TUniqueGuard.Create;
    FUniqueGuards.Add(LGuard);
    LGuard.IndexName := LDef.Name;
    LGuard.Keys := BuildSortKeysFromIndexDef(LDef);

    var LRow: TMemoryRow;
    SetLength(LRow, Length(FSchema));
    for var R := 0 to FStore.RowCount - 1 do
    begin
      if FRowStatus[R] = susDeleted then
      begin
        Continue;
      end;

      for var LKey in LGuard.Keys do
      begin
        LRow[LKey.FieldIdx] := FStore.GetCellVariant(R, LKey.FieldIdx);
      end;

      LGuard.Add(UniqueKeyText(LGuard, FSchema, LRow));
    end;
  end;

  FUniqueSignature := LSignature;
  FUniqueVersion := FStore.Version;
end;

procedure TCustomMemoryDataSet.CheckUniqueRows;
begin
  if not FOwnsData or not ReadyUniqueGuards then
  begin
    Exit;
  end;

  for var LItem in FUniqueGuards do
  begin
    var LGuard := TUniqueGuard(LItem);
    for var LPair in LGuard.Rows do
    begin
      if LPair.Value < 2 then
      begin
        Continue;
      end;

      // 어느 값인지 말하려고 그 행을 찾는다.
      for var R := 0 to FStore.RowCount - 1 do
      begin
        if FRowStatus[R] <> susDeleted then
        begin
          var LRow := FStore.ExtractRow(R);
          if UniqueKeyText(LGuard, FSchema, LRow) = LPair.Key then
          begin
            RaiseDuplicate(LGuard, FSchema, LRow);
          end;
        end;
      end;
    end;
  end;
end;

procedure TCustomMemoryDataSet.CheckUnique(const ARow, AOldRow: TMemoryRow);
begin
  var LHost := UniqueHost;
  if not LHost.ReadyUniqueGuards then
  begin
    Exit;
  end;

  for var LItem in LHost.FUniqueGuards do
  begin
    var LGuard := TUniqueGuard(LItem);
    var LKeyText := UniqueKeyText(LGuard, FSchema, ARow);
    if (LKeyText <> '') and LGuard.Rows.ContainsKey(LKeyText) and
       ((AOldRow = nil) or (UniqueKeyText(LGuard, FSchema, AOldRow) <> LKeyText)) then
    begin
      RaiseDuplicate(LGuard, FSchema, ARow);
    end;
  end;
end;

procedure TCustomMemoryDataSet.NoteUnique(const ARow, AOldRow: TMemoryRow);
begin
  var LHost := UniqueHost;

  // 한 번 넘게 바뀌었으면(저장 훅이 다른 행을 고쳤으면) 다음에 다시 읽는다.
  if (LHost.FUniqueSignature = '') or (LHost.FUniqueVersion <> FStore.Version - 1) then
  begin
    Exit;
  end;

  for var LItem in LHost.FUniqueGuards do
  begin
    var LGuard := TUniqueGuard(LItem);
    if AOldRow <> nil then
    begin
      LGuard.Release(UniqueKeyText(LGuard, FSchema, AOldRow));
    end;

    LGuard.Add(UniqueKeyText(LGuard, FSchema, ARow));
  end;

  LHost.FUniqueVersion := FStore.Version;
end;

procedure TCustomMemoryDataSet.ReleaseUnique(ARawRowIdx: Integer);
begin
  var LHost := UniqueHost;
  if (LHost.FUniqueSignature = '') or (LHost.FUniqueVersion <> FStore.Version) or (FRowStatus[ARawRowIdx] = susDeleted) then
  begin
    Exit;
  end;

  var LRow := FStore.ExtractRow(ARawRowIdx);
  for var LItem in LHost.FUniqueGuards do
  begin
    TUniqueGuard(LItem).Release(UniqueKeyText(TUniqueGuard(LItem), FSchema, LRow));
  end;
end;

function TCustomMemoryDataSet.ApplyDelta(ASource: TCustomMemoryDataSet; AMaxErrors: Integer): Integer;
type
  TPlan = record
    Delta: Integer;
    Raw: Integer;             // 여기의 행(-1 = 새 행)
    Row: TMemoryRow;          // 넣을 값
  end;
begin
  if (ASource = nil) or (ASource = Self) then
  begin
    raise EDatabaseError.Create(SRes(@SApplyDeltaNoSource));
  end;

  if Active then
  begin
    CheckBrowseMode;
  end;

  var LKeyDef: TIndexDef := nil;
  for var I := 0 to FIndexDefs.Count - 1 do
  begin
    var LDef := FIndexDefs[I];
    if (ixPrimary in LDef.Options) or (LKeyDef = nil) and (ixUnique in LDef.Options) then
    begin
      LKeyDef := LDef;
    end;
  end;

  if LKeyDef = nil then
  begin
    raise EDatabaseError.Create(SRes(@SApplyDeltaNoKey, [if Name <> '' then Name else ClassName]));
  end;

  Result := 0;
  var LDelta := ASource.BuildDelta;
  if Length(LDelta) = 0 then
  begin
    Exit;
  end;

  var LFrom: TArray<Integer> := nil;
  SetLength(LFrom, Length(FSchema));
  for var F := 0 to High(FSchema) do
  begin
    LFrom[F] := ASource.FindFieldIndex(FSchema[F].Name);
    if LFrom[F] >= ASource.SentFieldCount then
    begin
      LFrom[F] := -1;   // 소스가 스스로 셈한 값
    end;
  end;

  LockData;
  try
    var LKey := autofree TUniqueGuard.Create;
    LKey.Keys := BuildSortKeysFromIndexDef(LKeyDef);
    for var LPart in LKey.Keys do
    begin
      if LFrom[LPart.FieldIdx] < 0 then
      begin
        raise EDatabaseError.Create(SRes(@SApplyDeltaKeyNotInSource, [FSchema[LPart.FieldIdx].Name]));
      end;
    end;

    // 여기 필드 순서의 행으로. 소스에 없는 필드는 ABase 의 값이다.
    var LRowOf: TFunc<TArray<Variant>, TMemoryRow, TMemoryRow> :=
      function(AValues: TArray<Variant>; ABase: TMemoryRow): TMemoryRow
      begin
        Result := Copy(ABase, 0, Length(ABase));
        for var F := 0 to High(Result) do
        begin
          if (LFrom[F] >= 0) and (LFrom[F] <= High(AValues)) then
          begin
            Result[F] := AValues[LFrom[F]];
          end;
        end;
      end;

    // 소스에 없는 필드에도 아무도 값을 넣지 않았다
    var LUnsetHere: TFunc<TArray<Boolean>, TArray<Boolean>> :=
      function(ASourceUnset: TArray<Boolean>): TArray<Boolean>
      begin
        Result := nil;
        SetLength(Result, Length(FSchema));
        for var F := 0 to High(Result) do
        begin
          Result[F] := (LFrom[F] < 0) or (LFrom[F] <= High(ASourceUnset)) and ASourceUnset[LFrom[F]];
        end;
      end;

    var LPlaces := autofree TDictionary<string, Integer>.Create;
    for var I := 0 to FStore.RowCount - 1 do
    begin
      if FRowStatus[I] <> susDeleted then
      begin
        var LText := UniqueKeyText(LKey, FSchema, FStore.ExtractRow(I));
        if LText <> '' then
        begin
          LPlaces.AddOrSetValue(LText, I);
        end;
      end;
    end;

    // 먼저 모두 살펴본다 — 오류가 허용한 수를 넘으면 아무것도 바꾸지 않는다.
    var LPlans := autofree TList<TPlan>.Create;
    for var I := 0 to High(LDelta) do
    begin
      var LPlan := Default(TPlan);
      LPlan.Delta := I;
      LPlan.Raw := -1;
      var LError := '';
      var LWas := '';
      if LDelta[I].Status = susInserted then
      begin
        LPlan.Row := LRowOf(LDelta[I].CurrentValues, MakeDefaultRow);
      end
      else
      begin
        var LBefore := LRowOf(LDelta[I].OriginalValues, MakeDefaultRow);
        LWas := UniqueKeyText(LKey, FSchema, LBefore);
        if (LWas = '') or not LPlaces.TryGetValue(LWas, LPlan.Raw) or (LPlan.Raw < 0) then
        begin
          LError := SRes(@SApplyDeltaRowGone, [KeyTextOf(LKey, LBefore)]);
        end
        else
        begin
          var LNow := FStore.ExtractRow(LPlan.Raw);
          LPlan.Row := LNow;
          for var F := 0 to High(FSchema) do
          begin
            if LFrom[F] < 0 then
            begin
              Continue;
            end;

            var LChanged := (LDelta[I].Status = susModified) and
              not SameCell(F, LDelta[I].OriginalValues[LFrom[F]], LDelta[I].CurrentValues[LFrom[F]]);
            var LLook := (ASource.UpdateMode <> upWhereKeyOnly) and
              (LChanged or (ASource.UpdateMode = upWhereAll) and not (FSchema[F].DataType in ftBlobTypes));
            if LLook and not SameCell(F, LBefore[F], LNow[F]) then
            begin
              LError := SRes(@SApplyDeltaRowChanged, [KeyTextOf(LKey, LBefore), FSchema[F].Name, CellText(LBefore[F]), CellText(LNow[F])]);
              Break;
            end;

            if LChanged then
            begin
              LPlan.Row[F] := LDelta[I].CurrentValues[LFrom[F]];
            end;
          end;
        end;
      end;

      if (LError = '') and (LDelta[I].Status <> susDeleted) then
      begin
        var LNew := UniqueKeyText(LKey, FSchema, LPlan.Row);
        if (LNew <> '') and (LNew <> LWas) then
        begin
          if LPlaces.ContainsKey(LNew) then
          begin
            LError := SRes(@SUniqueIndexDuplicate, [LKeyDef.Name, KeyTextOf(LKey, LPlan.Row)]);
          end
          else
          begin
            LPlaces.Add(LNew, LPlan.Raw);
          end;
        end;
      end;

      if LError <> '' then
      begin
        if AMaxErrors < 0 then
        begin
          raise EDatabaseError.Create(LError);
        end;

        Inc(Result);
        if Result > AMaxErrors then
        begin
          Exit;
        end;

        Continue;
      end;

      if (LDelta[I].Status = susDeleted) or
         (LWas <> '') and (UniqueKeyText(LKey, FSchema, LPlan.Row) <> LWas) then
      begin
        LPlaces.Remove(LWas);
      end;

      LPlans.Add(LPlan);
    end;

    // 기록하지 않는 데이터셋도 적용하는 동안은 기록한다 — 도중에 실패하면 모두 되돌린다.
    var LSaved := autofree TList<Integer>.Create;
    var LLogged := FLogChanges;
    var LPoint := GetSavePoint;
    var LDone := False;
    FLogChanges := True;
    try
      for var LPlan in LPlans do
      begin
        LSaved.Add(LDelta[LPlan.Delta].RawRowIdx);
        case LDelta[LPlan.Delta].Status of
          susInserted:
            begin
              var LRow := LPlan.Row;
              ApplyAutoInc(LRow);
              CheckUnique(LRow, nil);
              FStore.AppendRow(LRow);
              FRowStatus.Add(susInserted);
              JournalAppend(ckInsert, FStore.RowCount - 1, susUnmodified, nil);
              KeepUnset(FStore.RowCount - 1, LUnsetHere(LDelta[LPlan.Delta].UnsetFields), LRow);
              NoteUnique(LRow, nil);
              RecalcInternalRow(FStore.RowCount - 1);
            end;
          susModified:
            begin
              var LOld := FStore.ExtractRow(LPlan.Raw);
              CheckUnique(LPlan.Row, LOld);
              AdvanceAutoIncPast(LPlan.Row);
              SnapshotOriginalIfFirst(LPlan.Raw);
              var LStatus := FRowStatus[LPlan.Raw];
              FStore.SetRow(LPlan.Raw, LPlan.Row);
              if LStatus = susUnmodified then
              begin
                FRowStatus[LPlan.Raw] := susModified;
              end;

              JournalAppend(ckModify, LPlan.Raw, LStatus, LOld);
              NoteUnique(LPlan.Row, LOld);
              RecalcInternalRow(LPlan.Raw);
            end;
          susDeleted:
            MarkRowDeleted(LPlan.Raw);
        end;
      end;

      LDone := True;
    finally
      if not LDone and (GetSavePoint <> LPoint) then
      begin
        SetSavePoint(LPoint);
      end;

      if not LLogged then
      begin
        MergeChangeLog;   // 지운 행도 여기서 없어진다
      end;

      FLogChanges := LLogged;
      RebuildView;
      if FCurrentRecord >= FVisible.Count then
      begin
        FCurrentRecord := FVisible.Count - 1;
      end;

      if Active then
      begin
        DataEvent(deDataSetChange, 0);
        Resync([]);
      end;

      NotifyClones;
    end;

    if Result = 0 then
    begin
      ASource.MergeChangeLog;
    end
    else
    begin
      ASource.MergeRows(LSaved.ToArray);
    end;
  finally
    UnlockData;
  end;
end;

{ 필드에 담겼을 때 같은 값인가 }
function TCustomMemoryDataSet.SameCell(AField: Integer; const ALeft, ARight: Variant): Boolean;
begin
  var LNoLeft := VarIsNull(ALeft) or VarIsEmpty(ALeft);
  var LNoRight := VarIsNull(ARight) or VarIsEmpty(ARight);
  if LNoLeft or LNoRight then
  begin
    Exit(LNoLeft and LNoRight);
  end;

  var LClass := SchemaTypeClass(FSchema[AField].DataType);
  Result := KeyValueText(ALeft, LClass, False) = KeyValueText(ARight, LClass, False);
end;

function TCustomMemoryDataSet.KeyTextOf(AGuard: TObject; const ARow: TMemoryRow): string;
begin
  Result := '';
  for var LKey in TUniqueGuard(AGuard).Keys do
  begin
    Result := Result + (if Result <> '' then ', ' else '') + FSchema[LKey.FieldIdx].Name + '=' + CellText(ARow[LKey.FieldIdx]);
  end;
end;

procedure TCustomMemoryDataSet.AppendLoadedRow(const ARow: TMemoryRow; AFirstRow: Integer);
begin
  try
    AppendRow(ARow);
  except
    on EDuplicateKey do
    begin
      for var I := FJournal.Count - 1 downto 0 do
      begin
        if FJournal[I].RawRowIdx >= AFirstRow then
        begin
          FJournal.Delete(I);
        end;
      end;

      for var I := FStore.RowCount - 1 downto AFirstRow do
      begin
        FStore.DeleteRow(I);
        FRowStatus.Delete(I);
        FOriginal.Remove(I);
        FUnset.Remove(I);
      end;

      FAppendBatchDirty := True;   // 묶음이 끝날 때 보기를 다시 짓는다
      if FAppendBatchDepth = 0 then
      begin
        RebuildView;
      end;

      raise;
    end;
  end;
end;

type
  TCopyFieldPair = record
    Target: TField;
    Source: TField;
  end;

{ 'A;B=C' → 필드 쌍. 비면 양쪽에 다 있는 데이터 필드 }
function CopyFieldPairs(ATarget, ASource: TDataSet; const ANames: string): TArray<TCopyFieldPair>;

  function Need(ADataSet: TDataSet; const AName: string): TField;
  begin
    Result := ADataSet.FindField(AName);
    if Result = nil then
    begin
      raise EDatabaseError.Create(SRes(@SCopyRowsFieldNotFound, [ADataSet.Name, AName]));
    end;
  end;

begin
  Result := nil;
  var LPair: TCopyFieldPair;
  if Trim(ANames) <> '' then
  begin
    for var LItem in ANames.Split([';', ','], TStringSplitOptions.ExcludeEmpty) do
    begin
      var LEqual := Pos('=', LItem);
      var LTargetName := if LEqual > 0 then Trim(Copy(LItem, 1, LEqual - 1)) else Trim(LItem);
      LPair.Target := Need(ATarget, LTargetName);
      LPair.Source := Need(ASource, if LEqual > 0 then Trim(Copy(LItem, LEqual + 1, MaxInt)) else LTargetName);
      Result := Result + [LPair];
    end;

    Exit;
  end;

  for var I := 0 to ATarget.FieldCount - 1 do
  begin
    LPair.Target := ATarget.Fields[I];
    if (LPair.Target.FieldKind <> fkData) or LPair.Target.ReadOnly or (LPair.Target.DataType in [ftAutoInc, ftDataSet]) then
    begin
      Continue;
    end;

    LPair.Source := ASource.FindField(LPair.Target.FieldName);
    if LPair.Source <> nil then
    begin
      Result := Result + [LPair];
    end;
  end;

  if Result = nil then
  begin
    raise EDatabaseError.Create(SRes(@SCopyRowsNoFields));
  end;
end;

function IsNumberField(AField: TField): Boolean;
begin
  Result := SchemaTypeClass(AField.DataType) in [tcInteger, tcFloat, tcCurrency, tcBcd];
end;

{ 수 필드의 값(NULL 이 아님)을 정확한 쪽으로 — 정수, 금액, 그 밖에는 필드가 주는 대로.
  주의: 금액과 십진수(BCD) 필드의 Value 는 Double 을 거친다. }
function ExactNumberOf(AField: TField): Variant;
begin
  case SchemaTypeClass(AField.DataType) of
    tcCurrency:
      Result := AField.AsCurrency;
    tcFloat:
      begin
        var LFloat := AField.AsFloat;
        Result := LFloat;
        if Abs(LFloat) < 922337203685477.0 then
        begin
          var LAmount := AField.AsCurrency;
          if CurrToFloat(LAmount) = LFloat then
          begin
            Result := LAmount;
          end;
        end;
      end;
    tcBcd:
      begin
        var LText := BcdToStr(AField.AsBCD, TFormatSettings.Invariant);
        var LWhole: Int64;
        var LAmount: Currency;
        var LDot := Pos('.', LText);
        if TryStrToInt64(LText, LWhole) then
        begin
          Result := LWhole;
        end
        else
        if (LDot > 0) and (Length(LText) - LDot <= 4) and TryStrToCurr(LText, LAmount, TFormatSettings.Invariant) then
        begin
          Result := LAmount;
        end
        else
        begin
          Result := AField.Value;
        end;
      end;
  else
    Result := AField.Value;
  end;
end;

function SameFieldValue(ATarget, ASource: TField): Boolean;
begin
  if ATarget.IsNull or ASource.IsNull then
  begin
    Exit(ATarget.IsNull and ASource.IsNull);
  end;

  if IsNumberField(ATarget) and IsNumberField(ASource) then
  begin
    Exit(CompareNumbers(ExactNumberOf(ATarget), ExactNumberOf(ASource)) = 0);
  end;

  case SchemaTypeClass(ATarget.DataType) of
    tcBlob:
      begin
        var LTarget := ATarget.AsBytes;
        var LSource := ASource.AsBytes;
        Result := (Length(LTarget) = Length(LSource)) and
          ((LTarget = nil) or CompareMem(@LTarget[0], @LSource[0], Length(LTarget)));
      end;
    tcDateTime:
      Result := ATarget.AsDateTime = ASource.AsDateTime;
    tcBoolean:
      Result := ATarget.AsBoolean = ASource.AsBoolean;
  else
    Result := ATarget.AsString = ASource.AsString;
  end;
end;

{ 고친 것이 있으면 True. 값이 그대로 담기지 않으면 예외 }
function CopyFieldValue(ATarget, ASource: TField): Boolean;
begin
  Result := not SameFieldValue(ATarget, ASource);
  if not Result then
  begin
    Exit;
  end;

  if ASource.IsNull then
  begin
    ATarget.Clear;
    Exit;
  end;

  var LClass := SchemaTypeClass(ATarget.DataType);
  if (LClass = tcString) and (ATarget.Size > 0) and (Length(ASource.AsString) > ATarget.Size) then
  begin
    raise EDatabaseError.Create(SRes(@SCopyRowsValueLost, [ATarget.FieldName, ASource.AsString]));
  end;

  case LClass of
    tcBlob:
      ATarget.AsBytes := ASource.AsBytes;
    tcBcd:
      ATarget.AsBCD := ASource.AsBCD;
    tcString, tcMemo:
      ATarget.AsString := ASource.AsString;
  else
    var LValue: Variant := if IsNumberField(ASource) then ExactNumberOf(ASource) else ASource.Value;
    if (LClass in [tcFloat, tcCurrency]) and (VarType(LValue) = varCurrency) then
    begin
      ATarget.AsCurrency := TVarData(LValue).VCurrency;
    end
    else
    begin
      ATarget.Value := LValue;
    end;
  end;

  if IsNumberField(ATarget) and IsNumberField(ASource) and not SameFieldValue(ATarget, ASource) then
  begin
    raise EDatabaseError.Create(SRes(@SCopyRowsValueLost, [ATarget.FieldName, ASource.AsString]));
  end;
end;

{ 소스 행의 키를 받는 쪽 타입으로 — NULL 이 있으면 '' }
function CopyKeyText(const AKeys: TArray<TCopyFieldPair>; AFromSource: Boolean): string;
begin
  Result := '';
  for var LKey in AKeys do
  begin
    var LField := if AFromSource then LKey.Source else LKey.Target;
    if LField.IsNull then
    begin
      Exit('');
    end;

    var LClass := SchemaTypeClass(LKey.Target.DataType);
    var LValue: Variant := if (LClass = tcBcd) and (SchemaTypeClass(LField.DataType) = tcBcd) then
        BcdToStr(LField.AsBCD, TFormatSettings.Invariant)
      else
      if IsNumberField(LField) then
        ExactNumberOf(LField)
      else
        LField.Value;
    if (LClass = tcInteger) and (LField = LKey.Source) and (CompareNumbers(VarAsType(LValue, varInt64), LValue) <> 0) then
    begin
      LClass := tcBcd;   // 1.5 는 1 도 2 도 아니다
    end;

    var LText := KeyValueText(LValue, LClass, False);
    Result := Result + IntToStr(Length(LText)) + ':' + LText;
  end;
end;

procedure TCustomMemoryDataSet.CheckCopySource(ASource: TDataSet);
begin
  // 클론은 같은 행을 본다 — 넣는 대로 소스가 늘어 끝나지 않는다.
  if (ASource = nil) or (ASource = Self) or
     ((ASource is TCustomMemoryDataSet) and (TCustomMemoryDataSet(ASource).UniqueHost = UniqueHost)) then
  begin
    raise EDatabaseError.Create(SRes(@SCopyRowsSourceInvalid));
  end;

  CheckActive;
  CheckBrowseMode;
  if not ASource.Active then
  begin
    ASource.Open;
  end;

  ASource.CheckBrowseMode;
end;

procedure TCustomMemoryDataSet.CopyRowsWork(ASource: TDataSet; const AWork: TProc);
begin
  DisableControls;
  ASource.DisableControls;
  try
    var LSourcePlace := ASource.GetBookmark;
    var LRawIdx := if (RecNo >= 1) and (RecNo <= FVisible.Count) then FVisible[RecNo - 1] else -1;
    FShowAllRows := True;
    try
      RebuildView;
      AWork();
    finally
      if State in dsEditModes then
      begin
        Cancel;
      end;

      FShowAllRows := False;
      RebuildView;
      var LPlace := FindVisible(LRawIdx);
      if LPlace >= 0 then
      begin
        FCurrentRecord := LPlace;
        Resync([]);
      end
      else
      begin
        First;
      end;

      if ASource.BookmarkValid(LSourcePlace) then
      begin
        ASource.GotoBookmark(LSourcePlace);
      end;

      ASource.FreeBookmark(LSourcePlace);
    end;
  finally
    ASource.EnableControls;
    EnableControls;
  end;

  NotifyClones;
end;

function TCustomMemoryDataSet.AppendRowsFrom(ASource: TDataSet; const AFieldNames: string): Integer;
begin
  CheckCopySource(ASource);
  var LFields := CopyFieldPairs(Self, ASource, AFieldNames);
  var LCount := 0;
  CopyRowsWork(ASource,
    procedure
    begin
      ASource.First;
      while not ASource.Eof do
      begin
        Append;
        for var LPair in LFields do
        begin
          CopyFieldValue(LPair.Target, LPair.Source);
        end;

        Post;
        Inc(LCount);
        ASource.Next;
      end;
    end);
  Result := LCount;
end;

function TCustomMemoryDataSet.UpdateRowsFrom(ASource: TDataSet; const AKeyFields, AFieldNames: string; AAppendMissing: Boolean): Integer;
begin
  CheckCopySource(ASource);
  if Trim(AKeyFields) = '' then
  begin
    raise EDatabaseError.Create(SRes(@SCopyRowsKeyNeeded));
  end;

  var LKeys := CopyFieldPairs(Self, ASource, AKeyFields);
  var LFields := CopyFieldPairs(Self, ASource, AFieldNames);
  var LRows := TDictionary<string, Integer>.Create;    // 키 → raw 행, -1 이면 둘 이상
  var LSeen := TDictionary<string, Boolean>.Create;    // 소스에서 본 키
  var LCount := 0;
  try
    CopyRowsWork(ASource,
      procedure
      begin
        First;
        while not Eof do
        begin
          var LKeyText := CopyKeyText(LKeys, False);
          if LKeyText <> '' then
          begin
            LRows.AddOrSetValue(LKeyText, if LRows.ContainsKey(LKeyText) then -1 else FVisible[RecNo - 1]);
          end;

          Next;
        end;

        // 바꾸기 전에 모두 살핀다.
        ASource.First;
        while not ASource.Eof do
        begin
          var LKeyText := CopyKeyText(LKeys, True);
          if LKeyText <> '' then
          begin
            var LRow := 0;
            var LTwice := LRows.TryGetValue(LKeyText, LRow) and (LRow < 0);
            if LTwice or LSeen.ContainsKey(LKeyText) then
            begin
              var LText := '';
              for var LKey in LKeys do
              begin
                LText := LText + (if LText = '' then '' else ', ') + LKey.Target.FieldName + ' = ' + LKey.Source.AsString;
              end;

              raise EDatabaseError.Create(SRes(@SCopyRowsKeyAmbiguous, [if LTwice then Name else ASource.Name, LText]));
            end;

            LSeen.Add(LKeyText, True);
          end;

          ASource.Next;
        end;

        ASource.First;
        while not ASource.Eof do
        begin
          var LRow := -1;
          if LRows.TryGetValue(CopyKeyText(LKeys, True), LRow) then
          begin
            RecNo := FindVisible(LRow) + 1;
            var LDiffers := False;
            for var LPair in LFields do
            begin
              LDiffers := LDiffers or not SameFieldValue(LPair.Target, LPair.Source);
            end;

            if LDiffers then
            begin
              Edit;
              for var LPair in LFields do
              begin
                CopyFieldValue(LPair.Target, LPair.Source);
              end;

              Post;
              Inc(LCount);
            end;
          end
          else
          if AAppendMissing then
          begin
            Append;
            for var LPair in LKeys + LFields do
            begin
              CopyFieldValue(LPair.Target, LPair.Source);
            end;

            Post;
            Inc(LCount);
          end;

          ASource.Next;
        end;
      end);
  finally
    LSeen.Free;
    LRows.Free;
  end;

  Result := LCount;
end;

procedure TCustomMemoryDataSet.SetIndexDefs(const AValue: TIndexDefs);
begin
  var LBefore := TIndexDefs.Create(nil);
  try
    LBefore.Assign(FIndexDefs);
    FIndexDefs.Assign(AValue);
    if FCursorOpen then
    begin
      try
        CheckUniqueRows;
      except
        FIndexDefs.Assign(LBefore);
        raise;
      end;
    end;
  finally
    LBefore.Free;
  end;

  if FCursorOpen and (FIndexName <> '') then
  begin
    ApplySortKeysChange(BuildSortKeysFromIndexDef(FIndexDefs.Find(FIndexName)));
  end;
end;

function TCustomMemoryDataSet.IsIndexDefsStored: Boolean;
begin
  Result := FIndexDefs.Count > 0;
end;

procedure TCustomMemoryDataSet.SetIndexFieldNames(const AValue: string);
begin
  if (FIndexName = '') and (FIndexFieldNames = AValue) then
  begin
    Exit;
  end;

  if not CanResolveIndex then
  begin
    PostponeIndex('', AValue);
    Exit;
  end;

  var LSortKeys := ParseIndexFieldNames(AValue);   // 파스 실패 시 기존 상태 유지(예외 전파)
  if Active then
  begin
    CheckLeaveRecord;
  end;

  FIndexName := '';   // 상호 배타 — 문법 기반 정렬로 전환하므로 명명 인덱스는 항상 해제
  FIndexFieldNames := AValue;
  FIndexPending := False;
  ApplySortKeysChange(LSortKeys);
end;

procedure TCustomMemoryDataSet.SetIndexName(const AValue: string);
begin
  if FIndexName = AValue then
  begin
    Exit;
  end;

  if not CanResolveIndex then
  begin
    PostponeIndex(AValue, '');
    Exit;
  end;

  if Active then
  begin
    CheckLeaveRecord;
  end;

  FIndexPending := False;

  if AValue = '' then
  begin
    // 해제 — IndexFieldNames 경로와 동일하게 빈 정렬 키로 전환
    FIndexName := '';
    FIndexFieldNames := '';
    ApplySortKeysChange(nil);
    Exit;
  end;

  var LDef := FIndexDefs.Find(AValue);   // 미등록 이름이면 EDatabaseError 발생(TIndexDefs 표준 동작)
  var LSortKeys := BuildSortKeysFromIndexDef(LDef);
  FIndexName := AValue;
  FIndexFieldNames := '';   // 상호 배타 — 명명 인덱스로 전환하므로 문법 기반 정렬은 항상 해제
  ApplySortKeysChange(LSortKeys);
end;

procedure TCustomMemoryDataSet.AddIndex(const AName, AFields: string; AOptions: TIndexOptions;
  const ADescFields, ACaseInsFields: string; AGroupingLevel: Integer);
begin
  if FIndexDefs.IndexOf(AName) >= 0 then
  begin
    raise EDatabaseError.Create(SRes(@SAddIndexNameAlreadyRegistered, [AName]));
  end;

  for var LName in AFields.Split([';', ','], TStringSplitOptions.ExcludeEmpty) do
  begin
    if FindFieldIndex(LName.Trim) < 0 then
    begin
      raise EDatabaseError.Create(SRes(@SAddIndexFieldNotFound, [AName, LName.Trim]));
    end;
  end;

  var LDef := FIndexDefs.AddIndexDef;
  LDef.Name := AName;
  LDef.Fields := AFields;
  LDef.Options := AOptions;
  LDef.DescFields := ADescFields;
  LDef.CaseInsFields := ACaseInsFields;
  LDef.GroupingLevel := AGroupingLevel;

  if [ixUnique, ixPrimary] * AOptions <> [] then
  begin
    try
      CheckUniqueRows;
    except
      LDef.Free;
      raise;
    end;
  end;
end;

procedure TCustomMemoryDataSet.GetIndexNames(AList: TStrings);
begin
  AList.BeginUpdate;
  try
    AList.Clear;
    for var I := 0 to FIndexDefs.Count - 1 do
    begin
      AList.Add(FIndexDefs[I].Name);
    end;
  finally
    AList.EndUpdate;
  end;
end;

function TCustomMemoryDataSet.GetIndexFieldCount: Integer;
begin
  Result := Length(FSortKeys);
end;

function TCustomMemoryDataSet.GetIndexField(AIndex: Integer): TField;
begin
  if (AIndex < 0) or (AIndex > High(FSortKeys)) then
  begin
    raise EDatabaseError.Create(SRes(@SGroupLevel, [AIndex, Length(FSortKeys)]));
  end;

  Result := FindField(FSchema[FSortKeys[AIndex].FieldIdx].Name);
end;

function TCustomMemoryDataSet.GetGroupingLevel: Integer;
begin
  Result := Length(FSortKeys);
  if FIndexName <> '' then
  begin
    var LPlace := FIndexDefs.IndexOf(FIndexName);
    if (LPlace >= 0) and (FIndexDefs[LPlace].GroupingLevel > 0) then
    begin
      Result := Min(Result, FIndexDefs[LPlace].GroupingLevel);
    end;
  end;
end;

function TCustomMemoryDataSet.SameGroup(ALeftRow, ARightRow, ALevel: Integer): Boolean;
begin
  for var K := 0 to ALevel - 1 do
  begin
    var LFieldIdx := FSortKeys[K].FieldIdx;
    var LClass := SchemaTypeClass(FSchema[LFieldIdx].DataType);
    if CompareSortCells(ExtractSortCell(FStore, ALeftRow, LClass, LFieldIdx),
      ExtractSortCell(FStore, ARightRow, LClass, LFieldIdx), LClass, FSortKeys[K].CaseInsensitive) <> 0 then
    begin
      Exit(False);
    end;
  end;

  Result := True;
end;

function TCustomMemoryDataSet.GetGroupState(ALevel: Integer): TGroupPosInds;
begin
  if (ALevel < 0) or (ALevel > Length(FSortKeys)) then
  begin
    raise EDatabaseError.Create(SRes(@SGroupLevel, [ALevel, Length(FSortKeys)]));
  end;

  Result := [];
  var LRawRow := ShownRow;
  if LRawRow < 0 then
  begin
    Exit;
  end;

  var LPlace := FindVisible(LRawRow);
  if LPlace < 0 then
  begin
    Exit;
  end;

  if (LPlace = 0) or not SameGroup(FVisible[LPlace - 1], LRawRow, ALevel) then
  begin
    Include(Result, gbFirst);
  end;

  if (LPlace = FVisible.Count - 1) or not SameGroup(FVisible[LPlace + 1], LRawRow, ALevel) then
  begin
    Include(Result, gbLast);
  end;

  if Result = [] then
  begin
    Result := [gbMiddle];
  end;
end;

procedure TCustomMemoryDataSet.DeleteIndex(const AName: string);
begin
  var LIdx := FIndexDefs.IndexOf(AName);
  if LIdx < 0 then
  begin
    raise EDatabaseError.Create(SRes(@SDeleteIndexNameNotFound, [AName]));
  end;

  try
    if SameText(FIndexName, AName) then
    begin
      SetIndexName('');   // 활성 인덱스를 삭제하기 전에 먼저 해제(정렬 리셋)
    end;
  finally
    // 정렬 해제가 예외를 던지더라도(예: RebuildView 경유 재계산 실패) 정의 삭제는 항상 완결시켜
    //   "정렬은 풀렸는데 정의는 남아있는" 부분 상태를 방지한다.
    FIndexDefs.Delete(LIdx);
  end;
end;

procedure TCustomMemoryDataSet.SortBy(const AFieldName: string; AAscending: Boolean);
begin
  if AAscending then
  begin
    SetIndexFieldNames(AFieldName);
  end
  else
  begin
    SetIndexFieldNames(AFieldName + ' DESC');
  end;
end;

procedure TCustomMemoryDataSet.ClearSort;
begin
  SetIndexFieldNames('');
end;

function TCustomMemoryDataSet.RowInRange(ARawRowIdx: Integer): Boolean;
begin
  Result := True;
  if Length(FRangeStart) > 0 then
  begin
    var LOrder := CompareTupleToBoundary(ARawRowIdx, FRangeStart);
    if (LOrder < 0) or (LOrder = 0) and FRangeStartExclusive then
    begin
      Exit(False);
    end;
  end;

  if Length(FRangeEnd) > 0 then
  begin
    var LOrder := CompareTupleToBoundary(ARawRowIdx, FRangeEnd);
    if (LOrder > 0) or (LOrder = 0) and FRangeEndExclusive then
    begin
      Exit(False);
    end;
  end;
end;

procedure TCustomMemoryDataSet.ApplyRange;
begin
  if not Active then
  begin
    Exit;   // 열 때 지금 경계로 자른다
  end;

  CheckBrowseMode;   // 받던 경계를 마친다
  if not FRangeActive and (Length(KeyValuesOf(kbRangeStart, True)) = 0) and (Length(KeyValuesOf(kbRangeEnd, True)) = 0) then
  begin
    Exit;
  end;

  FRangeStart := KeyValuesOf(kbRangeStart, True);
  FRangeStartExclusive := FKeys[kbRangeStart].Exclusive;
  FRangeEnd := KeyValuesOf(kbRangeEnd, True);
  FRangeEndExclusive := FKeys[kbRangeEnd].Exclusive;
  ApplyRangeAndRefresh;
end;

procedure TCustomMemoryDataSet.CutToRange;
begin
  if not FRangeActive or FShowAllRows then
  begin
    Exit;
  end;

  if Length(FSortKeys) = 0 then
  begin
    raise EDatabaseError.Create(SRes(@SRangeRequiresIndexFieldNames));
  end;

  var LKept := TList<Integer>.Create;
  try
    LKept.Capacity := FVisible.Count;
    for var I := 0 to FVisible.Count - 1 do
    begin
      var LRawIdx := FVisible[I];
      if RowInRange(LRawIdx) then
      begin
        LKept.Add(LRawIdx);
      end;
    end;

    FVisible.Clear;
    FVisible.AddRange(LKept.ToArray);
  finally
    LKept.Free;
  end;
end;

procedure TCustomMemoryDataSet.ApplyRangeAndRefresh;
begin
  if Length(FSortKeys) = 0 then
  begin
    raise EDatabaseError.Create(SRes(@SRangeRequiresIndexFieldNames));
  end;

  if Active then
  begin
    CheckLeaveRecord;
  end;

  FRangeActive := True;
  RebuildView;
  if Active then
  begin
    DataEvent(deDataSetChange, 0);
    Resync([]);
    First;
  end;
end;

procedure TCustomMemoryDataSet.SetRangeStart;
begin
  if not Active then
  begin
    FRangeStart := [];
    ClearKey(kbRangeStart);
    Exit;
  end;

  StartKey(kbRangeStart, True);
end;

procedure TCustomMemoryDataSet.SetRangeEnd;
begin
  if not Active then
  begin
    FRangeEnd := [];
    ClearKey(kbRangeEnd);
    Exit;
  end;

  StartKey(kbRangeEnd, True);
end;

procedure TCustomMemoryDataSet.EditRangeStart;
begin
  CheckActive;
  StartKey(kbRangeStart, False);
end;

procedure TCustomMemoryDataSet.EditRangeEnd;
begin
  CheckActive;
  StartKey(kbRangeEnd, False);
end;

procedure TCustomMemoryDataSet.EditRangeStart(const AValues: array of const);
begin
  EndKeyState;
  FRangeStart := ConstArrayToVariants(AValues);
  FRangeStartExclusive := False;
  KeepBoundary(kbRangeStart, FRangeStart);
  ApplyRangeAndRefresh;
end;

procedure TCustomMemoryDataSet.EditRangeEnd(const AValues: array of const);
begin
  EndKeyState;
  FRangeEnd := ConstArrayToVariants(AValues);
  FRangeEndExclusive := False;
  KeepBoundary(kbRangeEnd, FRangeEnd);
  ApplyRangeAndRefresh;
end;

procedure TCustomMemoryDataSet.SetRange(const AStartValues, AEndValues: array of const);
begin
  EndKeyState;
  FRangeStart := ConstArrayToVariants(AStartValues);
  FRangeStartExclusive := False;
  FRangeEnd := ConstArrayToVariants(AEndValues);
  FRangeEndExclusive := False;
  KeepBoundary(kbRangeStart, FRangeStart);
  KeepBoundary(kbRangeEnd, FRangeEnd);
  ApplyRangeAndRefresh;
end;

{ 경계를 받던 중이면 마친다 — 값을 바로 주는 길로 갈아탔다 }
procedure TCustomMemoryDataSet.EndKeyState;
begin
  if State = dsSetKey then
  begin
    Post;
  end;
end;

procedure TCustomMemoryDataSet.KeepBoundary(AKind: TKeyBufferKind; const AValues: TArray<Variant>);
begin
  ClearKey(AKind);
  for var K := 0 to Min(High(AValues), High(FSortKeys)) do
  begin
    FKeys[AKind].Row[FSortKeys[K].FieldIdx] := AValues[K];
    FKeys[AKind].Given[FSortKeys[K].FieldIdx] := not (VarIsNull(AValues[K]) or VarIsEmpty(AValues[K]));
  end;
end;

procedure TCustomMemoryDataSet.CancelRange;
begin
  if Active then
  begin
    CheckLeaveRecord;
  end;

  EndKeyState;
  FRangeActive := False;
  FRangeStart := [];
  FRangeEnd := [];
  ClearKey(kbRangeStart);
  ClearKey(kbRangeEnd);
  RebuildView;
  if Active then
  begin
    DataEvent(deDataSetChange, 0);
    Resync([]);
    First;
  end;
end;

function TCustomMemoryDataSet.ResolveMasterFieldIdx(const AFieldNames: string): TArray<Integer>;
var
  LIdxList: TList<Integer>;
begin
  LIdxList := TList<Integer>.Create;
  try
    for var LName in AFieldNames.Split([';'], TStringSplitOptions.ExcludeEmpty) do
    begin
      var LTrimmed := LName.Trim;
      var LIdx := FindFieldIndex(LTrimmed);
      if LIdx < 0 then
      begin
        raise EDatabaseError.Create(SRes(@SMasterFieldsFieldNotInDetailSchema, [LTrimmed]));
      end;

      LIdxList.Add(LIdx);
    end;

    Result := LIdxList.ToArray;
  finally
    LIdxList.Free;
  end;
end;

function TCustomMemoryDataSet.LinkedDetailFields(const AMasterFields: string): string;
begin
  if FDetailFields <> '' then
  begin
    Exit(FDetailFields);
  end;

  Result := AMasterFields;
  var LNames := AMasterFields.Split([';'], TStringSplitOptions.ExcludeEmpty);
  var LAllHere := True;
  for var LName in LNames do
  begin
    if FindFieldIndex(LName.Trim) < 0 then
    begin
      LAllHere := False;
    end;
  end;

  if LAllHere or (Length(LNames) > Length(FSortKeys)) then
  begin
    Exit;
  end;

  Result := '';
  for var K := 0 to High(LNames) do
  begin
    Result := Result + (if K > 0 then ';' else '') + FSchema[FSortKeys[K].FieldIdx].Name;
  end;
end;

function TCustomMemoryDataSet.RowMatchesMaster(ARawRowIdx: Integer): Boolean;
begin
  Result := True;
  for var K := 0 to High(FMasterFieldIdx) do
  begin
    var LDetailVal := FStore.GetCellVariant(ARawRowIdx, FMasterFieldIdx[K]);
    var LMasterVal := FMasterValues[K];
    if VarIsNull(LDetailVal) or VarIsEmpty(LDetailVal) or VarIsNull(LMasterVal) or VarIsEmpty(LMasterVal) then
    begin
      Exit(False);   // NULL 연결 키는 매칭 대상에서 제외(SQL FK NULL 세만틱과 동일)
    end;

    if VarIsNumeric(LDetailVal) and VarIsNumeric(LMasterVal) then
    begin
      if CompareNumbers(LDetailVal, LMasterVal) <> 0 then
      begin
        Exit(False);
      end;
    end
    else
    if VarCompareValue(LDetailVal, LMasterVal) <> vrEqual then
    begin
      Exit(False);
    end;
  end;
end;

procedure TCustomMemoryDataSet.ApplyMasterFilter;
begin
  if not FMasterFilterActive or (Length(FMasterFieldIdx) = 0) or FShowAllRows then
  begin
    Exit;
  end;

  var LKept := TList<Integer>.Create;
  try
    LKept.Capacity := FVisible.Count;
    for var I := 0 to FVisible.Count - 1 do
    begin
      var LRawIdx := FVisible[I];
      if RowMatchesMaster(LRawIdx) then
      begin
        LKept.Add(LRawIdx);
      end;
    end;

    FVisible.Clear;
    FVisible.AddRange(LKept.ToArray);
  finally
    LKept.Free;
  end;
end;

procedure TCustomMemoryDataSet.MasterChanged(Sender: TObject);
begin
  // 현재 스키마 기준으로 항상 재해석 — SetSchema(Clear) 이후에도 스테일 인덱스가 남지 않는다.
  FMasterFieldIdx := ResolveMasterFieldIdx(LinkedDetailFields(FMasterLink.FieldNames));
  if (FDetailFields <> '') and (Length(FMasterFieldIdx) <> FMasterLink.Fields.Count) then
  begin
    raise EDatabaseError.Create(SRes(@SDetailFieldsCount, [FDetailFields, FMasterLink.FieldNames]));
  end;

  SetLength(FMasterValues, Length(FMasterFieldIdx));
  for var I := 0 to High(FMasterFieldIdx) do
  begin
    if I < FMasterLink.Fields.Count then
    begin
      FMasterValues[I] := TField(FMasterLink.Fields[I]).Value;
    end
    else
    begin
      FMasterValues[I] := Null;
    end;
  end;

  FMasterFilterActive := True;
  RebuildView;
  if Active then
  begin
    DataEvent(deDataSetChange, 0);
    Resync([]);
    First;
  end;
end;

procedure TCustomMemoryDataSet.MasterDisabled(Sender: TObject);
begin
  FMasterFilterActive := False;
  FMasterValues := [];
  RebuildView;
  if Active then
  begin
    DataEvent(deDataSetChange, 0);
    Resync([]);
    First;
  end;
end;

function TCustomMemoryDataSet.GetMasterSource: TDataSource;
begin
  Result := FMasterLink.DataSource;
end;

procedure TCustomMemoryDataSet.SetMasterSource(const AValue: TDataSource);
begin
  FMasterLink.DataSource := AValue;
end;

function TCustomMemoryDataSet.GetMasterFields: string;
begin
  Result := FMasterLink.FieldNames;
end;

procedure TCustomMemoryDataSet.SetMasterFields(const AValue: string);
begin
  if FMasterLink.FieldNames = AValue then
  begin
    Exit;
  end;

  // 디테일 스키마 검증을 마스터 링크 반영 전에 먼저 수행한다(fail-fast, 부분 반영 방지).
  //   필드 구성이 아직 없으면 열 때 한다.
  if CanResolveIndex and (FDetailFields = '') then
  begin
    ResolveMasterFieldIdx(LinkedDetailFields(AValue));
  end;

  // 마스터측 해석(필드 존재 검증·값 캡처)은 TMasterDataLink 가 담당 — 마스터가 활성 상태면
  //   즉시 OnMasterChange/OnMasterDisable 로 위임되어 RebuildView 까지 이어진다.
  FMasterLink.FieldNames := AValue;
end;

procedure TCustomMemoryDataSet.SetDetailFields(const AValue: string);
begin
  if FDetailFields = AValue then
  begin
    Exit;
  end;

  if CanResolveIndex and (AValue <> '') then
  begin
    ResolveMasterFieldIdx(AValue);
  end;

  FDetailFields := AValue;
  if Active and FMasterFilterActive then
  begin
    MasterChanged(FMasterLink);
  end;
end;

function TCustomMemoryDataSet.GetSortField: string;
begin
  Result := '';
  if Length(FSortKeys) > 0 then
  begin
    Result := FSchema[FSortKeys[0].FieldIdx].Name;
  end;
end;

function TCustomMemoryDataSet.GetSortAscending: Boolean;
begin
  Result := (Length(FSortKeys) = 0) or not FSortKeys[0].Descending;
end;

procedure TCustomMemoryDataSet.SetFiltered(Value: Boolean);
begin
  if Filtered = Value then
  begin
    Exit;
  end;

  if Active then
  begin
    CheckLeaveRecord;
  end;

  inherited SetFiltered(Value);
  RebuildView;
  if Active then
  begin
    DataEvent(deDataSetChange, 0);
    Resync([]);
    First;
  end;
end;

procedure TCustomMemoryDataSet.SetFilterText(const Value: string);
begin
  if Active and Filtered then
  begin
    CheckLeaveRecord;
  end;

  inherited SetFilterText(Value);
  if Filtered then
  begin
    RebuildView;
    if Active then
    begin
      DataEvent(deDataSetChange, 0);
      Resync([]);
      First;
    end;
  end;
end;

procedure TCustomMemoryDataSet.SetFilterOptions(Value: TFilterOptions);
begin
  if FilterOptions = Value then
  begin
    Exit;
  end;

  if Active and Filtered then
  begin
    CheckLeaveRecord;
  end;

  inherited SetFilterOptions(Value);
  if Filtered then
  begin
    RebuildView;
    if Active then
    begin
      DataEvent(deDataSetChange, 0);
      Resync([]);
      First;
    end;
  end;
end;

procedure TCustomMemoryDataSet.SetOnFilterRecord(const Value: TFilterRecordEvent);
begin
  if Active and Filtered then
  begin
    CheckLeaveRecord;
  end;

  inherited SetOnFilterRecord(Value);
  if Filtered then
  begin
    RebuildView;
    if Active then
    begin
      DataEvent(deDataSetChange, 0);
      Resync([]);
      First;
    end;
  end;
end;

// Locate/Lookup 후보 행 순회 전 키 값을 1회 준비한다. 키 값(AKeyValues)은 후보 행 순회 내내
//   불변이므로, MatchKeyAtRow(구)가 행마다 반복하던 대소문자 폴딩(AnsiLowerCase)·BCD 파싱
//   (TryStrToBcd)을 여기서 1회만 수행해 둔다. 기본(비문자열·비BCD) 분기는 원본 Variant 로
//   VarCompareValue 를 그대로 사용(의미 변경 없음 — RawValue 보존).
function TCustomMemoryDataSet.PrepareLocateKeys(const AKeyFieldIdx: TArray<Integer>;
  const AKeyValues: TArray<Variant>; AOptions: TLocateOptions): TArray<TPreparedKey>;
begin
  SetLength(Result, Length(AKeyFieldIdx));
  for var I := 0 to High(AKeyFieldIdx) do
  begin
    // 문자열 계열(ftGuid/ftFixedChar/ftFixedWideChar/ftMemo/ftWideMemo 포함)은 SchemaTypeClass 로
    // 분류해야 loCaseInsensitive/loPartialKey 가 일관되게 적용된다.
    Result[I].TypeClass := SchemaTypeClass(FSchema[AKeyFieldIdx[I]].DataType);
    Result[I].RawValue := AKeyValues[I];

    var LKeyStr := VarToStr(AKeyValues[I]);
    if loCaseInsensitive in AOptions then
    begin
      Result[I].FoldedStr := AnsiLowerCase(LKeyStr);
    end
    else
    begin
      Result[I].FoldedStr := LKeyStr;
    end;

    if Result[I].TypeClass = tcBcd then
    begin
      Result[I].BcdValid := TryStrToBcd(LKeyStr, Result[I].BcdValue, TFormatSettings.Invariant);
    end;
  end;
end;

// PrepareLocateKeys 로 준비된 키로 후보 행 1개를 판정한다 — MatchKeyAtRow(구)와 동일한
//   타입클래스 분기(문자열 CIS/부분키·BCD 수치 동등·기본 VarCompareValue)를 유지한다. 행 측
//   값(LRowVal)은 후보마다 달라 매번 새로 읽지만, 키 측 폴딩/BCD 파싱은 재사용한다.
function TCustomMemoryDataSet.MatchKeyAtRowPrepared(ARawRowIdx: Integer;
  const AKeyFieldIdx: TArray<Integer>; const APrepared: TArray<TPreparedKey>;
  AOptions: TLocateOptions): Boolean;

  // 문자열 계열(tcString/tcMemo/tcBcd 폴백)은 Store typed 게터(GetStr)로 얻은 셀 문자열을 직접
  //   받는다 — 구 MatchFolded(Variant)는 FStore.GetCellVariant(박싱)→VarToStr(언박싱) 왕복이었다.
  function MatchFoldedStr(const ARowS: string; const AKeyFolded: string): Boolean;
  var LRowS: string;
  begin
    LRowS := ARowS;
    if loCaseInsensitive in AOptions then
    begin
      LRowS := AnsiLowerCase(LRowS);
    end;
    if loPartialKey in AOptions then
      Result := StartsStr(AKeyFolded, LRowS)
    else
      Result := LRowS = AKeyFolded;
  end;

begin
  Result := True;
  for var I := 0 to High(AKeyFieldIdx) do
  begin
    // NULL 은 NULL 로만 찾는다 — 빈 글자로 찾을 때 값이 없는 행이 잡히지 않게.
    var LKeyIsNull := VarIsNull(APrepared[I].RawValue) or VarIsEmpty(APrepared[I].RawValue);
    if (APrepared[I].TypeClass <> tcDataSet) and (LKeyIsNull or FStore.IsNull(ARawRowIdx, AKeyFieldIdx[I])) then
    begin
      if LKeyIsNull and FStore.IsNull(ARawRowIdx, AKeyFieldIdx[I]) then
      begin
        Continue;
      end;

      Exit(False);
    end;

    case APrepared[I].TypeClass of
      tcString, tcMemo:
        if not MatchFoldedStr(FStore.GetStr(ARawRowIdx, AKeyFieldIdx[I]), APrepared[I].FoldedStr) then
        begin
          Exit(False);
        end;

      tcBcd:
        begin
          // 수치 동등 비교(BcdCompare) — 저장 형식이 정규화 문자열이라도 '9.50'='9.5' 같은
          //   표기 차이를 동일 값으로 취급한다. 파싱 실패 시 문자열 비교로 폴백.
          var LCellStr := FStore.GetStr(ARawRowIdx, AKeyFieldIdx[I]);
          var LBcdRow: TBcd;
          if APrepared[I].BcdValid and TryStrToBcd(LCellStr, LBcdRow, TFormatSettings.Invariant) then
          begin
            if BcdCompare(LBcdRow, APrepared[I].BcdValue) <> 0 then
            begin
              Exit(False);
            end;

          end
          else
          if not MatchFoldedStr(LCellStr, APrepared[I].FoldedStr) then
          begin
            Exit(False);
          end;

        end;
      tcDataSet:
        // 중첩 데이터셋 필드는 Locate/Lookup 키로 사용할 수 없다(비교 불가) — 명시 예외.
        raise EDatabaseError.Create(SRes(@SNestedDataSetFieldNotLocateKey, [FSchema[AKeyFieldIdx[I]].Name]));
    else
      // 기본(비문자열·비BCD) 분기 — 값 타입이 다양하고 APrepared[I].RawValue(사용자 전달 키)와
      //   교차 타입 비교(VarCompareValue 의 자동 강제변환)가 필요해 Variant 를 그대로 사용한다.
      if (APrepared[I].TypeClass in [tcInteger, tcFloat, tcCurrency]) and VarIsNumeric(APrepared[I].RawValue) then
      begin
        if CompareNumbers(FStore.GetCellVariant(ARawRowIdx, AKeyFieldIdx[I]), APrepared[I].RawValue) <> 0 then
        begin
          Exit(False);
        end;
      end
      else
      if VarCompareValue(FStore.GetCellVariant(ARawRowIdx, AKeyFieldIdx[I]), APrepared[I].RawValue) <> vrEqual then
      begin
        Exit(False);
      end;

    end;
  end;
end;

function TCustomMemoryDataSet.ResolveFieldIndexList(const AFieldNames: string): TArray<Integer>;
begin
  var LNames := AFieldNames.Split([',', ';']);
  SetLength(Result, Length(LNames));
  for var I := 0 to High(LNames) do
  begin
    var LName := Trim(LNames[I]);
    Result[I] := FindFieldIndex(LName);
    if Result[I] < 0 then
    begin
      raise EDatabaseError.Create(SRes(@SFieldNotFoundGeneric, [LName]));
    end;
  end;
end;

function TCustomMemoryDataSet.UnpackVariantValues(const AValues: Variant): TArray<Variant>;
begin
  if VarIsArray(AValues) then
  begin
    var LLo := VarArrayLowBound(AValues, 1);
    SetLength(Result, VarArrayHighBound(AValues, 1) - LLo + 1);
    for var I := 0 to High(Result) do
    begin
      Result[I] := AValues[LLo + I];
    end;
  end
  else
  begin
    SetLength(Result, 1);
    Result[0] := AValues;
  end;
end;

procedure TCustomMemoryDataSet.ScrollToVisible(AVisibleIdx: Integer);
begin
  if AVisibleIdx + 1 <> RecNo then
  begin
    CheckLeaveRecord;
  end;

  CheckBrowseMode;
  DoBeforeScroll;
  FCurrentRecord := AVisibleIdx;
  Resync([rmCenter]);
  DoAfterScroll;
end;

procedure TCustomMemoryDataSet.StartKey(AKind: TKeyBufferKind; AClear: Boolean);
begin
  CheckBrowseMode;
  CheckKeyIndex;
  if AClear or (Length(FKeys[AKind].Row) <> Length(FSchema)) then
  begin
    ClearKey(AKind);
  end;

  FKeyNow := AKind;
  FKeyBefore := FKeys[AKind];
  FKeyBefore.Row := Copy(FKeyBefore.Row);
  FKeyBefore.Given := Copy(FKeyBefore.Given);
  SetState(dsSetKey);
  DataEvent(deDataSetChange, 0);
end;

procedure TCustomMemoryDataSet.ClearKey(AKind: TKeyBufferKind);
begin
  FKeys[AKind] := Default(TKeyBuffer);
  FKeys[AKind].Row := MakeDefaultRow;
  SetLength(FKeys[AKind].Given, Length(FSchema));
end;

procedure TCustomMemoryDataSet.ForgetKeys;
begin
  for var LKind := Low(FKeys) to High(FKeys) do
  begin
    FKeys[LKind] := Default(TKeyBuffer);
  end;

  FKeyNow := kbFind;
end;

function TCustomMemoryDataSet.GetKeyFieldCount: Integer;
begin
  Result := FKeys[if State = dsSetKey then FKeyNow else kbFind].FieldCount;
end;

procedure TCustomMemoryDataSet.SetKeyFieldCount(AValue: Integer);
begin
  FKeys[if State = dsSetKey then FKeyNow else kbFind].FieldCount := AValue;
end;

function TCustomMemoryDataSet.GetKeyExclusive: Boolean;
begin
  Result := FKeys[if State = dsSetKey then FKeyNow else kbFind].Exclusive;
end;

procedure TCustomMemoryDataSet.SetKeyExclusive(AValue: Boolean);
begin
  FKeys[if State = dsSetKey then FKeyNow else kbFind].Exclusive := AValue;
end;

procedure TCustomMemoryDataSet.CheckKeyIndex;
begin
  if Length(FSortKeys) = 0 then
  begin
    raise EDatabaseError.Create(SRes(@SKeyNeedsAnIndex));
  end;
end;

procedure TCustomMemoryDataSet.StoreKeyValue(AFieldIdx: Integer; const AValue: Variant);
begin
  for var K := 0 to High(FSortKeys) do
  begin
    if FSortKeys[K].FieldIdx = AFieldIdx then
    begin
      FKeys[FKeyNow].Row[AFieldIdx] := AValue;
      FKeys[FKeyNow].Given[AFieldIdx] := True;
      Exit;
    end;
  end;

  raise EDatabaseError.Create(SRes(@SKeyFieldNotInIndex, [FSchema[AFieldIdx].Name]));
end;

procedure TCustomMemoryDataSet.Post;
begin
  if State <> dsSetKey then
  begin
    inherited;
    Exit;
  end;

  UpdateRecord;
  SetState(dsBrowse);
  Resync([]);
end;

procedure TCustomMemoryDataSet.Cancel;
begin
  if State <> dsSetKey then
  begin
    inherited;
    Exit;
  end;

  FKeys[FKeyNow] := FKeyBefore;
  SetState(dsBrowse);
  Resync([]);
end;

procedure TCustomMemoryDataSet.SetKey;
begin
  StartKey(kbFind, True);
end;

procedure TCustomMemoryDataSet.EditKey;
begin
  StartKey(kbFind, False);
end;

function TCustomMemoryDataSet.CurrentKey: TArray<Variant>;
begin
  Result := KeyValuesOf(kbFind, False);
end;

function TCustomMemoryDataSet.KeyValuesOf(AKind: TKeyBufferKind; AAllowEmpty: Boolean): TArray<Variant>;
begin
  CheckKeyIndex;
  if Length(FKeys[AKind].Row) <> Length(FSchema) then
  begin
    ClearKey(AKind);
  end;

  // KeyFieldCount 를 정하지 않았으면 값을 준 데까지만 견준다. 델파이는 주지 않은 필드를 NULL 로 찾아
  //   앞부분만 준 GotoKey 가 늘 실패한다.
  var LCount := FKeys[AKind].FieldCount;
  if LCount = 0 then
  begin
    for var K := 0 to High(FSortKeys) do
    begin
      if FKeys[AKind].Given[FSortKeys[K].FieldIdx] then
      begin
        LCount := K + 1;
      end;
    end;
  end;

  if (LCount = 0) and AAllowEmpty then
  begin
    Exit(nil);
  end;

  if (LCount < 1) or (LCount > Length(FSortKeys)) then
  begin
    raise EDatabaseError.Create(SRes(@SKeyValueCount, [Length(FSortKeys), LCount]));
  end;

  Result := nil;
  SetLength(Result, LCount);
  for var K := 0 to LCount - 1 do
  begin
    Result[K] := FKeys[AKind].Row[FSortKeys[K].FieldIdx];
  end;
end;

procedure TCustomMemoryDataSet.TakeKey(const AValues: TArray<Variant>);
begin
  CheckBrowseMode;
  CheckKeyIndex;
  if (Length(AValues) < 1) or (Length(AValues) > Length(FSortKeys)) then
  begin
    raise EDatabaseError.Create(SRes(@SKeyValueCount, [Length(FSortKeys), Length(AValues)]));
  end;

  FKeyNow := kbFind;
  ClearKey(kbFind);
  for var K := 0 to High(AValues) do
  begin
    var LFieldIdx := FSortKeys[K].FieldIdx;
    var LValue: Variant := if VarIsEmpty(AValues[K]) then Null else AValues[K];
    if not VarIsNull(LValue) then
    begin
      // 필드 타입으로 읽히지 않는 값은 여기서 변환 예외 — 엉뚱한 자리로 가지 않게.
      case SchemaTypeClass(FSchema[LFieldIdx].DataType) of
        tcInteger, tcFloat, tcCurrency:
          CompareNumbers(0, LValue);
        tcDateTime:
          VarToDateTime(LValue);
        tcBoolean:
          VarAsType(LValue, varBoolean);
        tcBcd:
          VarToBcd(LValue);
      end;
    end;

    StoreKeyValue(LFieldIdx, LValue);
  end;
end;

function TCustomMemoryDataSet.CompareRowToKey(ARawRowIdx: Integer; const AKey: TArray<Variant>): Integer;
begin
  Result := 0;
  for var K := 0 to High(AKey) do
  begin
    var LFieldIdx := FSortKeys[K].FieldIdx;
    Result := CompareCellToValue(LFieldIdx, FStore.GetCellVariant(ARawRowIdx, LFieldIdx), AKey[K], FSortKeys[K].CaseInsensitive);
    if Result <> 0 then
    begin
      Exit(if FSortKeys[K].Descending then -Result else Result);
    end;
  end;
end;

function TCustomMemoryDataSet.KeyPlace(const AKey: TArray<Variant>; AAfter: Boolean): Integer;
begin
  Result := 0;
  var LEnd := FVisible.Count;
  while Result < LEnd do
  begin
    var LMiddle := (Result + LEnd) div 2;
    var LOrder := CompareRowToKey(FVisible[LMiddle], AKey);
    if (LOrder < 0) or (AAfter and (LOrder = 0)) then
    begin
      Result := LMiddle + 1;
    end
    else
    begin
      LEnd := LMiddle;
    end;
  end;
end;

function TCustomMemoryDataSet.GotoKey: Boolean;
begin
  CheckBrowseMode;
  var LKey := CurrentKey;
  var LPlace := KeyPlace(LKey, False);
  Result := (LPlace < FVisible.Count) and (CompareRowToKey(FVisible[LPlace], LKey) = 0);
  if Result then
  begin
    ScrollToVisible(LPlace);
  end;
end;

procedure TCustomMemoryDataSet.GotoNearest;
begin
  CheckBrowseMode;
  var LPlace := KeyPlace(CurrentKey, FKeys[kbFind].Exclusive);
  if FVisible.Count > 0 then
  begin
    ScrollToVisible(System.Math.Min(LPlace, FVisible.Count - 1));
  end;
end;

function TCustomMemoryDataSet.FindKey(const AKeyValues: array of const): Boolean;
begin
  TakeKey(ConstArrayToVariants(AKeyValues));
  Result := GotoKey;
end;

procedure TCustomMemoryDataSet.FindNearest(const AKeyValues: array of const);
begin
  TakeKey(ConstArrayToVariants(AKeyValues));
  GotoNearest;
end;

procedure TCustomMemoryDataSet.InternalEmptyTable;
begin
  if Active and (State in dsEditModes) then
  begin
    Cancel;
  end;

  LockData;
  try
    CheckNoUnsentChanges;
    ClearDataKeepFields;
    if FAggregatesActive then
    begin
      RecalcAggregates;
    end;

    if Active then
    begin
      DataEvent(deDataSetChange, 0);
      Resync([]);
    end;

    NotifyClones;
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.InternalDeleteTable;
begin
  Close;
  CheckNoUnsentChanges;
  SetSchema([]);
end;

function TCustomMemoryDataSet.Locate(const KeyFields: string;
  const KeyValues: Variant; Options: TLocateOptions): Boolean;
begin
  Result := False;
  CheckBrowseMode;   // 고치던 행을 먼저 저장한다 — 찾은 뒤에 저장하면 자리가 바뀔 수 있다
  var LFieldIdx := ResolveFieldIndexList(KeyFields);
  var LValues := UnpackVariantValues(KeyValues);
  if Length(LValues) <> Length(LFieldIdx) then
  begin
    Exit;
  end;

  // 후보 행 순회 전 키 값을 1회 준비(대소문자 폴딩·BCD 파싱 호이스팅) — MatchKeyAtRowPrepared 참조.
  var LPrepared := PrepareLocateKeys(LFieldIdx, LValues, Options);
  for var J := 0 to FVisible.Count - 1 do
  begin
    if MatchKeyAtRowPrepared(FVisible[J], LFieldIdx, LPrepared, Options) then
    begin
      ScrollToVisible(J);
      Exit(True);
    end;
  end;
end;

function TCustomMemoryDataSet.Lookup(const KeyFields: string; const KeyValues: Variant;
  const ResultFields: string): Variant;
begin
  Result := Null;
  CheckActive;

  var LKeyIdx := ResolveFieldIndexList(KeyFields);
  var LKeyVals := UnpackVariantValues(KeyValues);
  if Length(LKeyVals) <> Length(LKeyIdx) then
  begin
    Exit;
  end;

  var LResIdx := ResolveFieldIndexList(ResultFields);

  var LPrepared := PrepareLocateKeys(LKeyIdx, LKeyVals, []);
  for var J := 0 to FVisible.Count - 1 do
  begin
    if MatchKeyAtRowPrepared(FVisible[J], LKeyIdx, LPrepared, []) then
    begin
      var LRaw := FVisible[J];
      if Length(LResIdx) = 1 then
      begin
        Exit(FStore.GetCellVariant(LRaw, LResIdx[0]));
      end;

      var LArr := VarArrayCreate([0, High(LResIdx)], varVariant);
      for var I := 0 to High(LResIdx) do
      begin
        LArr[I] := FStore.GetCellVariant(LRaw, LResIdx[I]);
      end;

      Exit(LArr);
    end;
  end;
end;

{$ENDREGION}

{$REGION 'XML 스냅샷 헬퍼 (SaveToXMLStream/LoadFromXMLStream 전용)'}

// XML 텍스트/속성값 이스케이프(& < > " '). SaveToXMLStream 전용 — & 를 먼저 치환해야
//   뒤이은 &lt;/&quot;/&apos; 안의 & 가 다시 이스케이프되지 않는다.
function XmlEscape(const AText: string): string;
begin
  Result := AText;
  Result := StringReplace(Result, '&', '&amp;', [rfReplaceAll]);
  Result := StringReplace(Result, '<', '&lt;', [rfReplaceAll]);
  Result := StringReplace(Result, '>', '&gt;', [rfReplaceAll]);
  Result := StringReplace(Result, '"', '&quot;', [rfReplaceAll]);
  Result := StringReplace(Result, '''', '&apos;', [rfReplaceAll]);
end;

// 아래 System.Xml.Api 헬퍼(XmlReadBuf/XmlNodeName/XmlNodeText/XmlAttr)는
//   SCMyBatis.ParseMapper 의 동명 헬퍼와 동일 패턴(이 유닛 전용 로컬 사본).

// 버퍼 후크 — 1MB 로 NodeName/NodeText/Attr 읽기(SCMyBatis.ParseMapper 헬퍼와 동일 패턴).
function XmlReadBuf(AReader: TProc<PWideChar, Integer>): string;
const
  // System.Xml.Api 의 NodeName/NodeText/GetAttr 은 필요 크기를 반환하지 않는 out-buffer
  // procedure 라 완전한 성장(retry) 패턴을 쓸 수 없다.
  // 차선책으로 버퍼를 넉넉히 키우고, 꽉 찼으면(=절단 의심) 무음 손실 대신 예외로 전환한다.
  CBufLen = 1024 * 1024;
var
  LBuf: array of WideChar;
begin
  SetLength(LBuf, CBufLen);
  LBuf[0] := #0;
  // 반환값 없는 import 라 truncation/필요크기를 알 수 없다. 버퍼 크기-1 만큼만
  // 넘기고 마지막 원소를 항상 #0 로 강제해 PWideChar 변환 시 over-read 를 차단한다.
  AReader(@LBuf[0], CBufLen - 1);
  LBuf[CBufLen - 1] := #0;
  Result := PWideChar(@LBuf[0]);

  if Length(Result) >= CBufLen - 1 then
  begin
    raise EDatabaseError.Create(SRes(@SXmlCellValueExceedsBufferLimit));
  end;
end;

function XmlNodeName(ANode: HXmlNode): string;
begin
  Result := XmlReadBuf(
    procedure (B: PWideChar; L: Integer)
    begin
      XML_NodeName(ANode, B, L);
    end
  );
end;

function XmlNodeText(ANode: HXmlNode): string;
begin
  Result := XmlReadBuf(
    procedure (B: PWideChar; L: Integer)
    begin
      XML_NodeText(ANode, B, L);
    end
  );
end;

function XmlAttr(ANode: HXmlNode; const AName: string; const ADefault: string = ''): string;
begin
  Result := XmlReadBuf(
    procedure (B: PWideChar; L: Integer)
    begin
      XML_GetAttr(ANode, PWideChar(AName), B, L);
    end
  );

  if Result = '' then
  begin
    Result := ADefault;
  end;
end;

// 텍스트(non-null) → 셀 Variant. ATypeClass 별 파싱 — XML/CSV 로더 공용 단일 원천
//   (CellToText 의 역방향). 수치류는 로케일(콤마 소수점 등) 무관하게 왕복하도록
//   TFormatSettings.Invariant 사용.
function TextToCell(const AText: string; ATypeClass: TTypeClass): Variant;
begin
  case ATypeClass of
    tcString, tcMemo:
      Result := AText;
    tcInteger:
      Result := StrToInt64(AText);
    tcFloat:
      begin
        var LFloat := StrToFloat(AText, TFormatSettings.Invariant);
        var LAmount: Currency;
        if TryCurrBeyondFloat(AText, LFloat, LAmount, TFormatSettings.Invariant) then
          Result := LAmount
        else
          Result := LFloat;
      end;
    tcCurrency:
      Result := StrToCurr(AText, TFormatSettings.Invariant);
    tcDateTime:
      Result := ISO8601ToDate(AText, True);
    tcBoolean:
      Result := SameText(AText, 'true') or (AText = '1');
    tcBlob:
      Result := BytesToVariant(TBase64.Decode(AText));
    tcBcd:
      // 정규화 문자열 그대로 보존(BcdToStr Invariant 왕복)
      Result := AText;
  else
    raise EDatabaseError.Create(SRes(@STextToCellUnsupportedFieldType));
  end;
end;

// XML 노드(<f>) 1개 → 셀 Variant. null="1" 이면 Null, 그 외 TextToCell 로 텍스트 파싱.
function ParseXmlCellValue(ANode: HXmlNode; ATypeClass: TTypeClass): Variant;
begin
  if XmlAttr(ANode, 'null') = '1' then
  begin
    Exit(Null);
  end;

  Result := TextToCell(XmlNodeText(ANode), ATypeClass);
end;

{$ENDREGION}

{$REGION 'Save / Load (SCMD2)'}

procedure TCustomMemoryDataSet.WriteCell(AStream: TStream; AFieldIdx: Integer; const AValue: Variant);
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    var LPresent: Byte := 0;
    AStream.WriteBuffer(LPresent, 1);
    Exit;
  end;

  var LPresent: Byte := 1;
  AStream.WriteBuffer(LPresent, 1);

  case SchemaTypeClass(FSchema[AFieldIdx].DataType) of
    tcString, tcMemo:
      begin
        var LBytes := TEncoding.UTF8.GetBytes(VarToStr(AValue));
        var LSize: Integer := Length(LBytes);
        AStream.WriteBuffer(LSize, SizeOf(LSize));
        if LSize > 0 then
        begin
          AStream.WriteBuffer(LBytes[0], LSize);
        end;
      end;
    tcInteger:
      begin
        // ftInteger/ftLargeInt/ftSmallint/ftWord/ftByte/ftShortint/ftLongWord/ftAutoInc 공용
        var LI: Int64 := VarAsType(AValue, varInt64);
        AStream.WriteBuffer(LI, SizeOf(LI));
      end;
    tcFloat:
      begin
        var LD: Double := VarAsType(AValue, varDouble);
        AStream.WriteBuffer(LD, SizeOf(LD));
      end;
    tcCurrency:
      begin
        // Currency 내부 표현 = ×10000 스케일드 Int64 — 그대로 기록해 부동소수 오차 제거
        var LCur: Currency := VarAsType(AValue, varCurrency);
        var LScaled: Int64 := PInt64(@LCur)^;
        AStream.WriteBuffer(LScaled, SizeOf(LScaled));
      end;
    tcDateTime:
      begin
        var LD: Double := VarAsType(AValue, varDouble);
        AStream.WriteBuffer(LD, SizeOf(LD));
      end;
    tcBoolean:
      begin
        var LB: Byte := Byte(Boolean(AValue));
        AStream.WriteBuffer(LB, 1);
      end;
    tcBlob:
      begin
        var LBytes := VariantToBytes(AValue);
        var LSize: Integer := Length(LBytes);
        AStream.WriteBuffer(LSize, SizeOf(LSize));
        if LSize > 0 then
        begin
          AStream.WriteBuffer(LBytes[0], LSize);
        end;
      end;
    tcBcd:
      begin
        // v5 — 셀은 이미 정규화 문자열(BcdToStr Invariant)이므로 tcString 과 동일한 UTF8 기록
        var LBytes := TEncoding.UTF8.GetBytes(VarToStr(AValue));
        var LSize: Integer := Length(LBytes);
        AStream.WriteBuffer(LSize, SizeOf(LSize));
        if LSize > 0 then
        begin
          AStream.WriteBuffer(LBytes[0], LSize);
        end;
      end;
    tcDataSet:
      begin
        // v6 — 자식은 자기 자신을 완전한 서브 SCMD2 블록으로 재귀 직렬화한다(매직·버전·스키마·행
        //   전부 포함, AIncludeDelta=False — 자식 델타는 부모 저장에 포함하지 않는다, v1 제약).
        //   순수 순차 스트림 IO 라 길이 프리픽스 없이도 ReadCell 이 정확히 같은 바이트 수만큼
        //   읽어 되돌린다(재귀 LoadFromStream 이 자기 블록만 소비하고 멈춘다).
        var LHolder: INestedHolder;
        if not TryGetNestedHolder(AValue, LHolder) then
        begin
          raise EDatabaseError.Create(SRes(@SWriteCellFieldNotNestedDataSetHolder, [FSchema[AFieldIdx].Name]));
        end;

        LHolder.DataSet.SaveToStream(AStream, False);
      end;
  end;
end;

procedure TCustomMemoryDataSet.ReadCell(AStream: TStream; AFieldIdx: Integer; AVer: Integer; out AValue: Variant);
var
  LPresent: Byte;
  LBytes: TBytes;
  LI: Int64;
  LD: Double;
  LB: Byte;
begin
  AStream.ReadBuffer(LPresent, 1);
  if LPresent = 0 then
  begin
    AValue := Null;
    Exit;
  end;

  case SchemaTypeClass(FSchema[AFieldIdx].DataType) of
    tcString, tcMemo:
      begin
        LBytes := ReadBytes(AStream);

        AValue := TEncoding.UTF8.GetString(LBytes);
      end;
    tcInteger:
      begin
        // ftInteger/ftLargeInt/ftSmallint/ftWord/ftByte/ftShortint/ftLongWord/ftAutoInc 공용
        AStream.ReadBuffer(LI, SizeOf(LI));
        AValue := LI;
      end;
    tcFloat:
      begin
        AStream.ReadBuffer(LD, SizeOf(LD));
        AValue := LD;
      end;
    tcCurrency:
      begin
        if AVer >= 4 then
        begin
          // v4: Currency 내부 표현(×10000 스케일드 Int64) 그대로 복원 — 정밀 손실 없음
          AStream.ReadBuffer(LI, SizeOf(LI));
          var LCur: Currency := 0;
          PInt64(@LCur)^ := LI;
          AValue := LCur;
        end
        else
        begin
          // v2/v3: Currency 가 Double 라벨로 임시 인코딩됨 — Double 로 읽어 복원(정밀 손실 가능)
          AStream.ReadBuffer(LD, SizeOf(LD));
          AValue := FloatToCurr(LD);
        end;
      end;
    tcDateTime:
      begin
        AStream.ReadBuffer(LD, SizeOf(LD));
        AValue := TDateTime(LD);
      end;
    tcBoolean:
      begin
        AStream.ReadBuffer(LB, 1);
        AValue := Boolean(LB <> 0);
      end;
    tcBlob:
      begin
        if AVer >= 3 then
        begin
          LBytes := ReadBytes(AStream);

          AValue := BytesToVariant(LBytes);
        end
        else
        begin
          // v2: BLOB 페이로드가 기록되지 않았음(마커만 존재) — Null 처리
          AValue := Null;
        end;
      end;
    tcBcd:
      begin
        // v5 신규 — tcString 과 동일한 UTF8 판독(버전 게이트 불필요, v5 파일에만 존재 가능)
        LBytes := ReadBytes(AStream);

        AValue := TEncoding.UTF8.GetString(LBytes);
      end;
    tcDataSet:
      begin
        // v6 — WriteCell 이 재귀 기록한 완전한 서브 SCMD2 블록을 새 자식 인스턴스로 복원한다.
        var LChild := TMemoryDataSet.Create(nil);
        try
          LChild.LoadFromStream(AStream);
        except
          LChild.Free;
          raise;
        end;

        AValue := WrapNestedHolder(LChild);
      end;
  else
    AValue := Null;
  end;
end;

// Store 직결 오버로드 — AStore.IsNull/typed 게터에서 직접 읽어 기록한다(경계 Variant 오버로드와
//   바이트 단위 완전 동일 출력 — 와이어 포맷 절대 불변). SaveToStream 본문(컬럼 순회)이 사용한다.
procedure TCustomMemoryDataSet.WriteCell(AStream: TStream; AStore: TColumnStore; ARowIdx, AFieldIdx: Integer);
begin
  if AStore.IsNull(ARowIdx, AFieldIdx) then
  begin
    var LPresent: Byte := 0;
    AStream.WriteBuffer(LPresent, 1);
    Exit;
  end;

  var LPresent: Byte := 1;
  AStream.WriteBuffer(LPresent, 1);

  case SchemaTypeClass(FSchema[AFieldIdx].DataType) of
    tcString, tcMemo:
      begin
        var LBytes := TEncoding.UTF8.GetBytes(AStore.GetStr(ARowIdx, AFieldIdx));
        var LSize: Integer := Length(LBytes);
        AStream.WriteBuffer(LSize, SizeOf(LSize));
        if LSize > 0 then
        begin
          AStream.WriteBuffer(LBytes[0], LSize);
        end;
      end;
    tcInteger:
      begin
        var LI: Int64 := AStore.GetInt(ARowIdx, AFieldIdx);
        AStream.WriteBuffer(LI, SizeOf(LI));
      end;
    tcFloat:
      begin
        var LD: Double := AStore.GetFloat(ARowIdx, AFieldIdx);
        AStream.WriteBuffer(LD, SizeOf(LD));
      end;
    tcCurrency:
      begin
        // Currency 내부 표현 = ×10000 스케일드 Int64 — 그대로 기록해 부동소수 오차 제거
        var LCur: Currency := AStore.GetCurrency(ARowIdx, AFieldIdx);
        var LScaled: Int64 := PInt64(@LCur)^;
        AStream.WriteBuffer(LScaled, SizeOf(LScaled));
      end;
    tcDateTime:
      begin
        var LD: Double := AStore.GetFloat(ARowIdx, AFieldIdx);
        AStream.WriteBuffer(LD, SizeOf(LD));
      end;
    tcBoolean:
      begin
        var LB: Byte := Byte(AStore.GetBool(ARowIdx, AFieldIdx));
        AStream.WriteBuffer(LB, 1);
      end;
    tcBlob:
      begin
        var LBytes := AStore.GetBytes(ARowIdx, AFieldIdx);
        var LSize: Integer := Length(LBytes);
        AStream.WriteBuffer(LSize, SizeOf(LSize));
        if LSize > 0 then
        begin
          AStream.WriteBuffer(LBytes[0], LSize);
        end;
      end;
    tcBcd:
      begin
        // v5 — 셀은 이미 정규화 문자열(BcdToStr Invariant)이므로 tcString 과 동일한 UTF8 기록
        var LBytes := TEncoding.UTF8.GetBytes(AStore.GetStr(ARowIdx, AFieldIdx));
        var LSize: Integer := Length(LBytes);
        AStream.WriteBuffer(LSize, SizeOf(LSize));
        if LSize > 0 then
        begin
          AStream.WriteBuffer(LBytes[0], LSize);
        end;
      end;
    tcDataSet:
      begin
        // v6 — 자식은 자기 자신을 완전한 서브 SCMD2 블록으로 재귀 직렬화한다(Variant 오버로드와 동일).
        var LHolder: INestedHolder;
        if not Supports(AStore.GetIntf(ARowIdx, AFieldIdx), INestedHolder, LHolder) then
        begin
          raise EDatabaseError.Create(SRes(@SWriteCellFieldNotNestedDataSetHolder, [FSchema[AFieldIdx].Name]));
        end;

        LHolder.DataSet.SaveToStream(AStream, False);
      end;
  end;
end;

// Store 직결 오버로드 — 판독한 값을 Variant 로 만들지 않고 typed Set 으로 바로 저장소에 기록한다
//   (판독 바이트 시퀀스는 Variant 오버로드와 완전히 동일 — 목적지만 다르다). LoadFromStream 본문이 사용.
procedure TCustomMemoryDataSet.ReadCell(AStream: TStream; AStore: TColumnStore; ARowIdx, AFieldIdx: Integer; AVer: Integer);
var
  LPresent: Byte;
  LBytes: TBytes;
  LI: Int64;
  LD: Double;
  LB: Byte;
begin
  AStream.ReadBuffer(LPresent, 1);
  if LPresent = 0 then
  begin
    AStore.SetNullCell(ARowIdx, AFieldIdx);
    Exit;
  end;

  case SchemaTypeClass(FSchema[AFieldIdx].DataType) of
    tcString, tcMemo:
      begin
        LBytes := ReadBytes(AStream);

        AStore.SetStr(ARowIdx, AFieldIdx, TEncoding.UTF8.GetString(LBytes));
      end;
    tcInteger:
      begin
        AStream.ReadBuffer(LI, SizeOf(LI));
        AStore.SetInt(ARowIdx, AFieldIdx, LI);
      end;
    tcFloat:
      begin
        AStream.ReadBuffer(LD, SizeOf(LD));
        AStore.SetFloat(ARowIdx, AFieldIdx, LD);
      end;
    tcCurrency:
      begin
        if AVer >= 4 then
        begin
          // v4: Currency 내부 표현(×10000 스케일드 Int64) 그대로 복원 — 정밀 손실 없음
          AStream.ReadBuffer(LI, SizeOf(LI));
          var LCur: Currency := 0;
          PInt64(@LCur)^ := LI;
          AStore.SetCurrency(ARowIdx, AFieldIdx, LCur);
        end
        else
        begin
          // v2/v3: Currency 가 Double 라벨로 임시 인코딩됨 — Double 로 읽어 복원(정밀 손실 가능)
          AStream.ReadBuffer(LD, SizeOf(LD));
          AStore.SetCurrency(ARowIdx, AFieldIdx, FloatToCurr(LD));
        end;
      end;
    tcDateTime:
      begin
        // tcDateTime 은 FFloatCols 공유 — SetFloat 로 기록(Get 시점에만 varDate 캐스팅으로 정규화됨)
        AStream.ReadBuffer(LD, SizeOf(LD));
        AStore.SetFloat(ARowIdx, AFieldIdx, LD);
      end;
    tcBoolean:
      begin
        AStream.ReadBuffer(LB, 1);
        AStore.SetBool(ARowIdx, AFieldIdx, LB <> 0);
      end;
    tcBlob:
      begin
        if AVer >= 3 then
        begin
          LBytes := ReadBytes(AStream);

          AStore.SetBytes(ARowIdx, AFieldIdx, LBytes);
        end
        else
        begin
          // v2: BLOB 페이로드가 기록되지 않았음(마커만 존재) — Null 처리
          AStore.SetNullCell(ARowIdx, AFieldIdx);
        end;
      end;
    tcBcd:
      begin
        // v5 신규 — tcString 과 동일한 UTF8 판독(버전 게이트 불필요, v5 파일에만 존재 가능)
        LBytes := ReadBytes(AStream);

        AStore.SetStr(ARowIdx, AFieldIdx, TEncoding.UTF8.GetString(LBytes));
      end;
    tcDataSet:
      begin
        // v6 — WriteCell 이 재귀 기록한 완전한 서브 SCMD2 블록을 새 자식 인스턴스로 복원한다.
        var LChild := TMemoryDataSet.Create(nil);
        var LHolder: INestedHolder;
        try
          LChild.LoadFromStream(AStream);
          LHolder := TNestedHolder.Create(LChild);
        except
          LChild.Free;
          raise;
        end;

        AStore.SetIntf(ARowIdx, AFieldIdx, LHolder);
      end;
  else
    AStore.SetNullCell(ARowIdx, AFieldIdx);
  end;
end;

// 셀 값(non-null) → 텍스트. AppendXmlCell/AppendCsvCell 공용 단일 원천 — 이스케이프/인용은
//   호출측(XmlEscape/CsvQuoteField)이 각자 담당하고 여기서는 순수 값→문자열 변환만 한다.
function TCustomMemoryDataSet.CellToText(AFieldIdx: Integer; const AValue: Variant): string;
begin
  case SchemaTypeClass(FSchema[AFieldIdx].DataType) of
    tcString, tcMemo:
      Result := VarToStr(AValue);
    tcInteger:
      Result := VarToStr(AValue);
    tcFloat:
      // 로케일(콤마 소수점 등) 무관하게 왕복하도록 TFormatSettings.Invariant 로 고정
      if VarType(AValue) = varCurrency then
        Result := CurrToStr(TVarData(AValue).VCurrency, TFormatSettings.Invariant)
      else
        Result := FloatToStoredStr(Double(VarAsType(AValue, varDouble)), TFormatSettings.Invariant);
    tcCurrency:
      Result := CurrToStr(Currency(VarAsType(AValue, varCurrency)), TFormatSettings.Invariant);
    tcDateTime:
      Result := DateToISO8601(VarToDateTime(AValue));
    tcBoolean:
      Result := IfThen(Boolean(VarAsType(AValue, varBoolean)), 'true', 'false');
    tcBlob:
      Result := TBase64.Encode(VariantToBytes(AValue));
    tcBcd:
      // 셀은 이미 정규화 문자열(BcdToStr Invariant) — 그대로 기록
      Result := VarToStr(AValue);
  else
    raise EDatabaseError.Create(SRes(@SCellToTextUnsupportedFieldType, [FSchema[AFieldIdx].Name]));
  end;
end;

procedure TCustomMemoryDataSet.AppendXmlCell(ASb: TStringBuilder; AFieldIdx: Integer; const AValue: Variant);
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    ASb.Append('      <f name="').Append(XmlEscape(FSchema[AFieldIdx].Name)).Append('" null="1"/>'#10);
    Exit;
  end;

  // 중첩(ftDataSet) — <f name="..">&lt;dataset&gt;재귀&lt;/dataset&gt;</f>. CellToText 는 이
  //   타입클래스를 모르므로(호출 전 분기 필요) 여기서 먼저 처리한다.
  if SchemaTypeClass(FSchema[AFieldIdx].DataType) = tcDataSet then
  begin
    var LHolder: INestedHolder;
    if not TryGetNestedHolder(AValue, LHolder) then
    begin
      ASb.Append('      <f name="').Append(XmlEscape(FSchema[AFieldIdx].Name)).Append('" null="1"/>'#10);
      Exit;
    end;

    ASb.Append('      <f name="').Append(XmlEscape(FSchema[AFieldIdx].Name)).Append('">'#10);
    LHolder.DataSet.AppendXmlDatasetBody(ASb);
    ASb.Append('      </f>'#10);
    Exit;
  end;

  // 이스케이프는 아래 공통 Append 에서 1회만 수행(여기서 미리 이스케이프하면 이중 이스케이프됨)
  var LText := CellToText(AFieldIdx, AValue);
  ASb.Append('      <f name="').Append(XmlEscape(FSchema[AFieldIdx].Name)).Append('">')
    .Append(XmlEscape(LText)).Append('</f>'#10);
end;

// <dataset>본문(schema+rows) 을 ASb 에 추가한다(<?xml?> 프롤로그 제외) — SaveToXMLStream(최상위)과
//   AppendXmlCell 의 tcDataSet arm(중첩, 재귀)이 공유하는 단일 원천.
procedure TCustomMemoryDataSet.AppendXmlDatasetBody(ASb: TStringBuilder; ARows: TSaveRows);
begin
  // 자체 락 — 최상위(SaveToXMLStream)는 Self 기준으로 이미 잠겼지만, 중첩 재귀 호출은 자식
  //   인스턴스(자체 FDataLock)를 대상으로 하므로 여기서 다시 잠가야 한다(CS 재진입 안전).
  LockData;
  try
    ASb.Append('<dataset>'#10'  <schema>'#10);
    for var F := 0 to High(FSchema) do
    begin
      ASb.Append('    <field name="').Append(XmlEscape(FSchema[F].Name))
        .Append('" type="').Append(GetEnumName(TypeInfo(TFieldType), Ord(FSchema[F].DataType)))
        .Append('" size="').Append(FSchema[F].Size).Append('"/>'#10);
    end;

    ASb.Append('  </schema>'#10'  <rows>'#10);
    for var LRaw in RowsToSave(ARows) do
    begin
      ASb.Append('    <row>'#10);
      for var F := 0 to High(FSchema) do
      begin
        AppendXmlCell(ASb, F, FStore.GetCellVariant(LRaw, F));
      end;

      ASb.Append('    </row>'#10);
    end;

    ASb.Append('  </rows>'#10'</dataset>'#10);
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.SaveToXMLStream(AStream: TStream; ARows: TSaveRows);
begin
  LockData;
  try
    var LSb := TStringBuilder.Create;
    try
      LSb.Append('<?xml version="1.0" encoding="UTF-8"?>'#10);
      AppendXmlDatasetBody(LSb, ARows);
      var LBytes := TEncoding.UTF8.GetBytes(LSb.ToString);
      AStream.WriteBuffer(LBytes[0], Length(LBytes));
    finally
      LSb.Free;
    end;
  finally
    UnlockData;
  end;
end;

// 이미 파싱된 <dataset> 노드(ADatasetNode)에서 schema+rows 를 이 인스턴스(Self)에 적재한다
//   (Close+Clear 부터 시작). LoadFromXMLStream(최상위, 문서를 직접 파싱)과 tcDataSet 셀 파싱
//   (중첩, 이미 파싱된 문서의 하위 노드를 그대로 재사용)이 공유하는 단일 원천. 로드 후에도
//   Open 하지 않는다(최상위 관례와 동형).
procedure TCustomMemoryDataSet.LoadXmlDatasetNode(ADatasetNode: HXmlNode);
begin
  if not SameText(XmlNodeName(ADatasetNode), 'dataset') then
  begin
    raise EDatabaseError.Create(SRes(@SLoadFromXmlRootElementMismatch, [XmlNodeName(ADatasetNode)]));
  end;

  if Active then
  begin
    Close;
  end;
  Clear;

  // schema — <field name=".." type=".." size=".."/> 순회 → SetSchema
  var LDefs := TList<TMemoryFieldDef>.Create;
  try
    var LSchemaNode := XML_Child(ADatasetNode, 'schema');
    if XML_NodeValid(LSchemaNode) = 0 then
    begin
      // <schema> 노드 부재는 무음 손실(빈 데이터셋)로 이어지므로 예외로 막는다(JSON 로더와 대칭).
      raise EDatabaseError.Create(SRes(@SLoadFromXmlSchemaMissing));
    end;

    var LFieldNode := XML_FirstChild(LSchemaNode);
    while XML_NodeValid(LFieldNode) <> 0 do
    begin
      if (XML_NodeType(LFieldNode) = XML_NODE_ELEMENT) and SameText(XmlNodeName(LFieldNode), 'field') then
      begin
        var LFieldName := XmlAttr(LFieldNode, 'name');
        var LTypeName := XmlAttr(LFieldNode, 'type');
        var LTypeOrd := GetEnumValue(TypeInfo(TFieldType), LTypeName);
        if LTypeOrd < 0 then
        begin
          raise EDatabaseError.Create(SRes(@SLoadFromXmlUnknownFieldType, [LFieldName, LTypeName]));
        end;

        LDefs.Add(TMemoryFieldDef.Make(LFieldName, TFieldType(LTypeOrd), Integer(XML_GetAttrInt(LFieldNode, 'size'))));
      end;

      LFieldNode := XML_NextSibling(LFieldNode);
    end;

    SetSchema(LDefs.ToArray);   // Close+Clear 를 다시 하지만 이미 비어 있으므로 무해
  finally
    LDefs.Free;
  end;

  // rows — <row><f name="..">val</f>..</row>.. 순회 → AppendRow (열지 않은 채로 둠)
  var LRowsNode := XML_Child(ADatasetNode, 'rows');
  if XML_NodeValid(LRowsNode) <> 0 then
  begin
    var LRowNode := XML_FirstChild(LRowsNode);
    { 묶음으로 넣는다 — 필터가 켜진 데이터셋은 행마다 보기를 다시 지어, 읽는 시간이 행 수의 제곱이 된다 }
    BeginAppendBatch;
    try
    while XML_NodeValid(LRowNode) <> 0 do
    begin
      if (XML_NodeType(LRowNode) = XML_NODE_ELEMENT) and SameText(XmlNodeName(LRowNode), 'row') then
      begin
        var LRow := MakeDefaultRow;
        var LFNode := XML_FirstChild(LRowNode);
        while XML_NodeValid(LFNode) <> 0 do
        begin
          if (XML_NodeType(LFNode) = XML_NODE_ELEMENT) and SameText(XmlNodeName(LFNode), 'f') then
          begin
            var LFieldIdx := FindFieldIndex(XmlAttr(LFNode, 'name'));
            if LFieldIdx < 0 then
            begin
              raise EDatabaseError.Create(SRes(@SLoadFromXmlUnknownField, [XmlAttr(LFNode, 'name')]));
            end;

            if SchemaTypeClass(FSchema[LFieldIdx].DataType) = tcDataSet then
            begin
              // 중첩 — null="1" 이면 Null, 아니면 <f> 의 자식 <dataset> 을 재귀 파싱한다.
              if XmlAttr(LFNode, 'null') = '1' then
              begin
                LRow[LFieldIdx] := Null;
              end
              else
              begin
                var LChildDatasetNode := XML_Child(LFNode, 'dataset');
                if XML_NodeValid(LChildDatasetNode) = 0 then
                begin
                  raise EDatabaseError.Create(SRes(@SLoadFromXmlNestedDataSetNodeMissing,
                    [XmlAttr(LFNode, 'name')]));
                end;

                var LChild := TMemoryDataSet.Create(nil);
                try
                  LChild.LoadXmlDatasetNode(LChildDatasetNode);
                except
                  LChild.Free;
                  raise;
                end;

                LRow[LFieldIdx] := WrapNestedHolder(LChild);
              end;
            end
            else
            begin
              LRow[LFieldIdx] := ParseXmlCellValue(LFNode, SchemaTypeClass(FSchema[LFieldIdx].DataType));
            end;
          end;

          LFNode := XML_NextSibling(LFNode);
        end;

        AppendLoadedRow(LRow, 0);
      end;

      LRowNode := XML_NextSibling(LRowNode);
    end;
    finally
      EndAppendBatch;
    end;
  end;
end;

procedure TCustomMemoryDataSet.LoadFromXMLStream(AStream: TStream);
begin
  CheckNoUnsentChanges;
  LockData;
  try
    var LBytes: TBytes;
    SetLength(LBytes, AStream.Size - AStream.Position);
    if Length(LBytes) > 0 then
    begin
      AStream.ReadBuffer(LBytes[0], Length(LBytes));
    end;

    var LXml := TEncoding.UTF8.GetString(LBytes);
    var LDoc := XML_Create;
    if LDoc = nil then
    begin
      raise EDatabaseError.Create(SRes(@SLoadFromXmlDocumentCreateFailed));
    end;

    try
      var LRc := XML_ParseString(LDoc, PWideChar(LXml));
      if LRc <> XML_OK then
      begin
        var LErrBuf: array[0..1023] of WideChar;
        // 버퍼 크기-1 만큼만 채우게 하고 마지막 원소를 #0 로 막아 over-read 차단
        XML_GetLastError(LDoc, @LErrBuf[0], Length(LErrBuf) - 1);
        LErrBuf[High(LErrBuf)] := #0;
        raise EDatabaseError.Create(SRes(@SLoadFromXmlParseError, [LRc, PWideChar(@LErrBuf[0])]));
      end;

      var LRoot := XML_Root(LDoc);
      if XML_NodeValid(LRoot) = 0 then
      begin
        raise EDatabaseError.Create(SRes(@SLoadFromXmlRootElementMissing));
      end;

      LoadXmlDatasetNode(LRoot);
    finally
      XML_Destroy(LDoc);
    end;

    FStore.TrimExcess;   // 적재 완료 — 기하 성장 초과 용량 회수
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.SaveToXML(const AFileName: string; ARows: TSaveRows);
var LFs: TFileStream;
begin
  LFs := TFileStream.Create(AFileName, fmCreate);
  try
    SaveToXMLStream(LFs, ARows);
  finally
    LFs.Free;
  end;
end;

procedure TCustomMemoryDataSet.LoadFromXML(const AFileName: string);
var LFs: TFileStream;
begin
  LFs := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    LoadFromXMLStream(LFs);
  finally
    LFs.Free;
  end;
end;

{$REGION 'JSON 스냅샷 헬퍼 (SaveToJSONStream/LoadFromJSONStream 전용)'}

// JSON 행 오브젝트에 셀 1개를 필드명 키로 기록한다. NULL 은 O[]:=nil 로 명시 기록해 JSON null 로
//   직렬화한다(TJsonObject.IsNull 은 미설정/명시 null 을 동일하게 취급하므로 로더는 구분할 필요가
//   없다). Currency 는 C 로 저장한다 — JSON 숫자이고, Double 로 되돌아오지 않는 금액은 10진 글자 그대로 쓴다.
procedure SetJsonCellValue(ARowObj: TJsonObject; const AName: string; ATypeClass: TTypeClass; const AValue: Variant);
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    ARowObj.O[AName] := nil;
    Exit;
  end;

  case ATypeClass of
    tcString, tcMemo:
      ARowObj.S[AName] := VarToStr(AValue);
    tcInteger:
      ARowObj.L[AName] := VarAsType(AValue, varInt64);
    tcFloat:
      if VarType(AValue) = varCurrency then
        ARowObj.C[AName] := TVarData(AValue).VCurrency
      else
        ARowObj.F[AName] := Double(VarAsType(AValue, varDouble));
    tcCurrency:
      ARowObj.C[AName] := VarAsType(AValue, varCurrency);
    tcDateTime:
      // ISO8601 텍스트 고정 — System.Json 기본 UseUtcTime=True 의 로컬→UTC 변환(타임존 의존)을 피하고
      //   XML 경로(DateToISO8601/ISO8601ToDate)와 동일한 방식으로 왕복시킨다.
      ARowObj.S[AName] := DateToISO8601(VarToDateTime(AValue));
    tcBoolean:
      ARowObj.B[AName] := Boolean(VarAsType(AValue, varBoolean));
    tcBlob:
      ARowObj.S[AName] := TBase64.Encode(VariantToBytes(AValue));
    tcBcd:
      // 셀은 이미 정규화 문자열(BcdToStr Invariant) — 그대로 기록
      ARowObj.S[AName] := VarToStr(AValue);
    tcDataSet:
      begin
        // 중첩 — {"schema":[...],"rows":[...]} 오브젝트로 재귀 기록. O[AName] 이 자동 생성한
        //   객체(참조, 아니라 복제본이 아님)를 그대로 채운다(auto-vivify — TJsonDataValueHelper
        //   의 Implicit(TJsonObject) 연산자가 jdtNone 이면 새 오브젝트를 만들어 그 참조를 반환).
        var LHolder: INestedHolder;
        if not TryGetNestedHolder(AValue, LHolder) then
        begin
          ARowObj.O[AName] := nil;
          Exit;
        end;

        var LChildObj: TJsonObject := ARowObj.O[AName];
        LHolder.DataSet.BuildJsonDatasetBody(LChildObj);
      end;
  else
    raise EDatabaseError.Create(SRes(@SSaveToJsonUnsupportedFieldType, [AName]));
  end;
end;

// JSON 행 오브젝트에서 셀 1개를 읽어 Variant 로 복원한다. ParseXmlCellValue 와 동형(타입클래스별
//   파싱 분기 재사용).
function ParseJsonCellValue(ARowObj: TJsonObject; const AName: string; ATypeClass: TTypeClass): Variant;
begin
  if ARowObj.IsNull(AName) then
  begin
    Exit(Null);
  end;

  case ATypeClass of
    tcString, tcMemo:
      Result := ARowObj.S[AName];
    tcInteger:
      Result := ARowObj.L[AName];
    tcFloat:
      Result := ARowObj.F[AName];
    tcCurrency:
      Result := ARowObj.C[AName];
    tcDateTime:
      Result := ISO8601ToDate(ARowObj.S[AName], True);
    tcBoolean:
      Result := ARowObj.B[AName];
    tcBlob:
      Result := BytesToVariant(TBase64.Decode(ARowObj.S[AName]));
    tcBcd:
      // 정규화 문자열 그대로 보존(BcdToStr Invariant 왕복)
      Result := ARowObj.S[AName];
    tcDataSet:
      begin
        // 중첩 — {"schema":...,"rows":...} 오브젝트를 새 자식 인스턴스로 재귀 복원.
        var LChildObj: TJsonObject := ARowObj.O[AName];
        var LChild := TMemoryDataSet.Create(nil);
        try
          LChild.ApplyJsonDatasetBody(LChildObj);
        except
          LChild.Free;
          raise;
        end;

        Result := WrapNestedHolder(LChild);
      end;
  else
    raise EDatabaseError.Create(SRes(@SLoadFromJsonUnsupportedFieldType));
  end;
end;

{$ENDREGION}

procedure TCustomMemoryDataSet.WriteJsonSchema(ARoot: TJsonObject; AFieldCount: Integer);
begin
  var LSchemaArr := ARoot.A['schema'];
  for var F := 0 to AFieldCount - 1 do
  begin
    var LFieldObj := LSchemaArr.AddObject;
    LFieldObj.S['name'] := FSchema[F].Name;
    LFieldObj.S['type'] := GetEnumName(TypeInfo(TFieldType), Ord(FSchema[F].DataType));
    LFieldObj.I['size'] := FSchema[F].Size;
  end;
end;

// JSON {"schema":[...],"rows":[...]} 본문을 ARoot 에 채운다 — SaveToJSONStream(최상위)과
//   SetJsonCellValue(전역 함수, tcDataSet arm — 중첩, 재귀)가 공유하는 단일 원천.
procedure TCustomMemoryDataSet.BuildJsonDatasetBody(ARoot: TJsonObject; ARows: TSaveRows);
begin
  // 자체 락 — AppendXmlDatasetBody 와 동형(최상위는 Self 기준 이미 잠겼지만, 중첩 재귀는 자식
  //   인스턴스 대상이므로 다시 잠가야 한다. CS 재진입 안전).
  LockData;
  try
    WriteJsonSchema(ARoot, Length(FSchema));

    var LRowsArr := ARoot.A['rows'];
    for var LRaw in RowsToSave(ARows) do
    begin
      var LRowObj := LRowsArr.AddObject;
      for var F := 0 to High(FSchema) do
      begin
        SetJsonCellValue(LRowObj, FSchema[F].Name, SchemaTypeClass(FSchema[F].DataType), FStore.GetCellVariant(LRaw, F));
      end;
    end;
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.BuildJsonDelta(ARoot: TJsonObject);

  procedure WriteRow(ATarget: TJsonObject; const ARow: TMemoryRow);
  begin
    for var F := 0 to SentFieldCount - 1 do
    begin
      SetJsonCellValue(ATarget, FSchema[F].Name, SchemaTypeClass(FSchema[F].DataType), ARow[F]);
    end;
  end;

begin
  LockData;
  try
    WriteJsonSchema(ARoot, SentFieldCount);
    var LChanges := ARoot.A['changes'];
    for var I := 0 to FRowStatus.Count - 1 do
    begin
      if not IsCountedChange(I) then
      begin
        Continue;
      end;

      var LChange := LChanges.AddObject;
      var LBefore: TMemoryRow;
      case FRowStatus[I] of
        susInserted: LChange.S['status'] := 'inserted';
        susModified: LChange.S['status'] := 'modified';
        susDeleted: LChange.S['status'] := 'deleted';
      end;

      if (FRowStatus[I] <> susInserted) and FOriginal.TryGetValue(I, LBefore) then
      begin
        WriteRow(LChange.O['before'], LBefore);
      end;

      if FRowStatus[I] <> susDeleted then
      begin
        WriteRow(LChange.O['row'], FStore.ExtractRow(I));
      end;

      var LUnset: TArray<Boolean>;
      if (FRowStatus[I] = susInserted) and FUnset.TryGetValue(I, LUnset) then
      begin
        for var F := 0 to System.Math.Min(Length(LUnset), SentFieldCount) - 1 do
        begin
          if LUnset[F] then
          begin
            LChange.A['unset'].Add(FSchema[F].Name);
          end;
        end;
      end;
    end;
  finally
    UnlockData;
  end;
end;

{ 이진 델타와 같은 모양으로 — 고친 행은 원래 행과 고친 행 두 줄 }
procedure TCustomMemoryDataSet.ReadJsonChanges(AChanges: TJsonArray);

  function RowFrom(ASource: TJsonObject): TMemoryRow;
  begin
    SetLength(Result, Length(FSchema));
    for var F := 0 to High(FSchema) do
    begin
      Result[F] := ParseJsonCellValue(ASource, FSchema[F].Name, SchemaTypeClass(FSchema[F].DataType));
    end;
  end;

  procedure AddRow(const ARow: TMemoryRow; AStatus: TRowUpdateStatus);
  begin
    FStore.AppendRow(ARow);
    FRowStatus.Add(AStatus);
  end;

begin
  for var I := 0 to AChanges.Count - 1 do
  begin
    var LChange := AChanges.O[I];
    var LStatus := LChange.S['status'];
    var LIndex := IndexText(LStatus, ['inserted', 'modified', 'deleted']);
    if (LIndex < 0) or (LIndex <> 2) and not LChange.Contains('row') or (LIndex <> 0) and not LChange.Contains('before') then
    begin
      raise EDatabaseError.Create(SRes(@SLoadFromJsonChangeStatus, [I + 1, LStatus]));
    end;

    if LIndex <> 0 then
    begin
      AddRow(RowFrom(LChange.O['before']), if LIndex = 2 then susDeleted else susUnmodified);
    end;

    var LBefore := FStore.RowCount - 1;
    if LIndex <> 2 then
    begin
      AddRow(RowFrom(LChange.O['row']), if LIndex = 0 then susInserted else susModified);
      if (LIndex = 0) and LChange.Contains('unset') then
      begin
        var LUnset: TArray<Boolean> := nil;
        SetLength(LUnset, Length(FSchema));
        for var K := 0 to LChange.A['unset'].Count - 1 do
        begin
          var LField := FindFieldIndex(LChange.A['unset'].S[K]);
          if LField >= 0 then
          begin
            LUnset[LField] := True;
          end;
        end;

        KeepUnset(FStore.RowCount - 1, LUnset, FStore.ExtractRow(FStore.RowCount - 1));
      end;
    end;

    if LIndex <> 0 then
    begin
      FOriginal.Add(FStore.RowCount - 1, FStore.ExtractRow(LBefore));
    end;
  end;

  FStatusFilter := [susUnmodified, susModified, susInserted, susDeleted];   // 지운 행도 보인다
  AdvanceAutoIncFromLoadedRows;
  RebuildView;
end;

function TCustomMemoryDataSet.DeltaToJSON: string;
begin
  var LRoot := autofree TJsonObject.Create;
  BuildJsonDelta(LRoot);
  Result := LRoot.ToJSON;
end;

procedure TCustomMemoryDataSet.SaveDeltaToJSON(const AFileName: string);
begin
  var LRoot := autofree TJsonObject.Create;
  BuildJsonDelta(LRoot);
  var LFile := autofree TFileStream.Create(AFileName, fmCreate);
  LRoot.SaveToStream(LFile);
end;

procedure TCustomMemoryDataSet.SaveDeltaToFile(const AFileName: string);
begin
  var LFile := autofree TFileStream.Create(AFileName, fmCreate);
  WriteDelta(LFile);
end;

procedure TCustomMemoryDataSet.LoadFromJSONText(const AText: string);
begin
  var LStream := autofree TBytesStream.Create(TEncoding.UTF8.GetBytes(AText));
  LoadFromJSONStream(LStream);
end;

procedure TCustomMemoryDataSet.SaveToJSONStream(AStream: TStream; ARows: TSaveRows);
begin
  LockData;
  try
    var LRoot := TJsonObject.Create;
    try
      BuildJsonDatasetBody(LRoot, ARows);
      LRoot.SaveToStream(AStream);
    finally
      LRoot.Free;
    end;
  finally
    UnlockData;
  end;
end;

// JSON {"schema":...,"rows":...} 본문을 이 인스턴스(Self)에 적재한다(Close+Clear 로 시작) —
//   LoadFromJSONStream(최상위)과 ParseJsonCellValue(tcDataSet arm — 중첩, 재귀)가 공유하는
//   단일 원천. 로드 후에도 Open 하지 않는다(최상위 관례와 동형).
procedure TCustomMemoryDataSet.ApplyJsonDatasetBody(ARoot: TJsonObject);
begin
  if Active then
  begin
    Close;
  end;
  Clear;

  // schema 키 부재는 무음 손실(빈 데이터셋)로 이어지므로 사전에 예외로 막는다.
  //   TJsonObject.GetArray(A[])는 없는 키를 예외 없이 빈 배열로 자동 생성하기 때문에
  //   Contains 로 먼저 존재를 확인해야 한다.
  if not ARoot.Contains('schema') then
  begin
    raise EDatabaseError.Create(SRes(@SLoadFromJsonSchemaMissing));
  end;

  // rows 는 "rows":[] (명시적 빈 배열)이면 정당한 빈 스냅샷으로 허용하되, 키 자체가
  //   없는 완전 부재는 동일한 무음 손실이므로 예외로 막는다.
  if not ARoot.Contains('rows') and not ARoot.Contains('changes') then
  begin
    raise EDatabaseError.Create(SRes(@SLoadFromJsonRowsMissing));
  end;

  // schema — [{"name","type","size"}...] 순회 → SetSchema
  var LDefs := TList<TMemoryFieldDef>.Create;
  try
    var LSchemaArr := ARoot.A['schema'];
    for var F := 0 to LSchemaArr.Count - 1 do
    begin
      var LFieldObj := LSchemaArr.O[F];
      var LFieldName := LFieldObj.S['name'];
      var LTypeName := LFieldObj.S['type'];
      var LTypeOrd := GetEnumValue(TypeInfo(TFieldType), LTypeName);
      if LTypeOrd < 0 then
      begin
        raise EDatabaseError.Create(SRes(@SLoadFromJsonUnknownFieldType, [LFieldName, LTypeName]));
      end;

      LDefs.Add(TMemoryFieldDef.Make(LFieldName, TFieldType(LTypeOrd), LFieldObj.I['size']));
    end;

    SetSchema(LDefs.ToArray);   // Close+Clear 를 다시 하지만 이미 비어 있으므로 무해
  finally
    LDefs.Free;
  end;

  if ARoot.Contains('changes') then
  begin
    var LRead := False;
    try
      ReadJsonChanges(ARoot.A['changes']);
      LRead := True;
    finally
      if not LRead then
      begin
        Clear;   // 읽다 만 행을 남기지 않는다
      end;
    end;

    Exit;
  end;

  // rows — [{"field":value,...}...] 순회 → AppendRow (열지 않은 채로 둠)
  var LRowsArr := ARoot.A['rows'];
  { 묶음으로 넣는다 — 필터가 켜진 데이터셋은 행마다 보기를 다시 지어, 읽는 시간이 행 수의 제곱이 된다 }
  BeginAppendBatch;
  try
    for var R := 0 to LRowsArr.Count - 1 do
    begin
      var LRowObj := LRowsArr.O[R];
      var LRow := MakeDefaultRow;
      for var F := 0 to High(FSchema) do
      begin
        LRow[F] := ParseJsonCellValue(LRowObj, FSchema[F].Name, SchemaTypeClass(FSchema[F].DataType));
      end;

      AppendLoadedRow(LRow, 0);
    end;
  finally
    EndAppendBatch;
  end;
end;

procedure TCustomMemoryDataSet.LoadFromJSONStream(AStream: TStream);
begin
  CheckNoUnsentChanges;
  LockData;
  try
    var LParsed := TJsonBaseObject.ParseFromStream(AStream);
    try
      if not (LParsed is TJsonObject) then
      begin
        raise EDatabaseError.Create(SRes(@SLoadFromJsonRootNotObject));
      end;

      ApplyJsonDatasetBody(TJsonObject(LParsed));
    finally
      LParsed.Free;
    end;

    FStore.TrimExcess;   // 적재 완료 — 기하 성장 초과 용량 회수
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.SaveToJSON(const AFileName: string; ARows: TSaveRows);
var LFs: TFileStream;
begin
  LFs := TFileStream.Create(AFileName, fmCreate);
  try
    SaveToJSONStream(LFs, ARows);
  finally
    LFs.Free;
  end;
end;

procedure TCustomMemoryDataSet.LoadFromJSON(const AFileName: string);
var LFs: TFileStream;
begin
  LFs := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    LoadFromJSONStream(LFs);
  finally
    LFs.Free;
  end;
end;

{$REGION 'CSV 스냅샷 헬퍼 (SaveToCSVStream/LoadFromCSVStream 전용)'}

type
  // CSV 필드 1개 — 파싱된 텍스트 + 원본 인용 여부. Quoted 로 NULL(비인용 빈 필드)과
  //   빈 문자열(인용된 "")을 구별한다.
  TCsvField = record
    Text: string;
    Quoted: Boolean;
  end;
  TCsvRow = TArray<TCsvField>;

// CSV 필드 값을 RFC4180 규칙으로 인용한다. 쉼표/큰따옴표/CR/LF 를 포함하거나 AForceQuote 면
//   큰따옴표로 감싸고 내부 큰따옴표는 ""로 이스케이프한다. 그 외에는 인용 없이 그대로 반환한다.
function CsvQuoteField(const AText: string; AForceQuote: Boolean = False): string;
begin
  var LNeedQuote := AForceQuote or (Pos(',', AText) > 0) or (Pos('"', AText) > 0)
    or (Pos(#13, AText) > 0) or (Pos(#10, AText) > 0);

  if not LNeedQuote then
  begin
    Result := AText;
    Exit;
  end;

  Result := '"' + StringReplace(AText, '"', '""', [rfReplaceAll]) + '"';
end;

// 현재 버퍼(ABuf)를 필드 1개로 커밋해 ARow 에 추가하고 버퍼/인용플래그를 초기화한다.
//   ParseCsvText 상태기계 전용 헬퍼.
procedure CsvCommitField(ARow: TList<TCsvField>; ABuf: TStringBuilder; var AQuoted: Boolean);
begin
  var LField: TCsvField;
  LField.Text := ABuf.ToString;
  LField.Quoted := AQuoted;
  ARow.Add(LField);
  ABuf.Clear;
  AQuoted := False;
end;

// RFC4180 CSV 텍스트를 상태기계로 파싱해 행 배열(필드별 텍스트+인용 여부)로 반환한다.
//   인용 내 쉼표/CR/LF 는 리터럴로 보존하고 이스케이프된 ""는 리터럴 " 1개로 복원한다
//   (CR/CRLF/LF 모두 행 구분자로 관용). 종결되지 않은 인용 필드나 인용 필드 시작 위치가
//   아닌 곳의 큰따옴표는 손상 CSV 로 간주해 예외를 던진다.
function ParseCsvText(const AText: string): TArray<TCsvRow>;
begin
  var LRows := TList<TCsvRow>.Create;
  try
    var LRow := TList<TCsvField>.Create;
    try
      var LBuf := TStringBuilder.Create;
      try
        var LQuoted := False;
        var LInQuotes := False;
        var LRowDirty := False;
        var LLen := Length(AText);
        var I := 1;
        while I <= LLen do
        begin
          var C := AText[I];
          if LInQuotes then
          begin
            if (C = '"') and (I < LLen) and (AText[I + 1] = '"') then
            begin
              // 이스케이프된 "" → 리터럴 " 1개
              LBuf.Append('"');
              Inc(I, 2);
            end
            else
            if C = '"' then
            begin
              LInQuotes := False;
              Inc(I);
            end
            else
            begin
              LBuf.Append(C);
              Inc(I);
            end;
          end
          else
          if C = '"' then
          begin
            if LBuf.Length > 0 then
            begin
              raise EDatabaseError.Create(SRes(@SLoadFromCsvInvalidQuoteMidField));
            end;

            LInQuotes := True;
            LQuoted := True;
            LRowDirty := True;
            Inc(I);
          end
          else
          if C = ',' then
          begin
            CsvCommitField(LRow, LBuf, LQuoted);
            LRowDirty := True;
            Inc(I);
          end
          else
          if (C = #13) or (C = #10) then
          begin
            if LRowDirty then
            begin
              // 행에 내용(필드 구분자·인용 시작·문자)이 있었을 때만 커밋 — 빈 줄(연속 개행)은 무시
              CsvCommitField(LRow, LBuf, LQuoted);
              LRows.Add(LRow.ToArray);
              LRow.Clear;
              LRowDirty := False;
            end;

            if (C = #13) and (I < LLen) and (AText[I + 1] = #10) then
            begin
              Inc(I);   // CRLF 관용 — CR 다음 LF 를 한 행 구분자로 흡수
            end;

            Inc(I);
          end
          else
          begin
            LBuf.Append(C);
            LRowDirty := True;
            Inc(I);
          end;
        end;

        if LInQuotes then
        begin
          raise EDatabaseError.Create(SRes(@SLoadFromCsvUnterminatedQuotedField));
        end;

        if LRowDirty then
        begin
          // 마지막 줄이 개행 없이 끝난 경우 — 남은 필드/행을 커밋한다.
          CsvCommitField(LRow, LBuf, LQuoted);
          LRows.Add(LRow.ToArray);
        end;

        Result := LRows.ToArray;
      finally
        LBuf.Free;
      end;
    finally
      LRow.Free;
    end;
  finally
    LRows.Free;
  end;
end;

{$ENDREGION}

procedure TCustomMemoryDataSet.AppendCsvCell(ASb: TStringBuilder; AFieldIdx: Integer; const AValue: Variant);
begin
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    Exit;   // NULL = 빈 필드(비인용)
  end;

  var LText := CellToText(AFieldIdx, AValue);
  ASb.Append(CsvQuoteField(LText, LText = ''));   // 빈 문자열은 강제 인용("") 해 NULL 과 구별
end;

procedure TCustomMemoryDataSet.SaveToCSVStream(AStream: TStream; ARows: TSaveRows);
begin
  LockData;
  try
    // 중첩 데이터셋(ftDataSet) 필드는 CSV 로 표현할 수 없다 — 스키마에 존재하기만 해도(값이
    // 전부 Null 이어도) 명시적으로 막는다(브리프 계약: CSV=EDatabaseError).
    for var LDef in FSchema do
    begin
      if SchemaTypeClass(LDef.DataType) = tcDataSet then
      begin
        raise EDatabaseError.Create(SRes(@SSaveToCsvNestedFieldNotExportable, [LDef.Name]));
      end;
    end;

    var LSb := TStringBuilder.Create;
    try
      for var F := 0 to High(FSchema) do
      begin
        if F > 0 then
        begin
          LSb.Append(',');
        end;

        LSb.Append(CsvQuoteField(FSchema[F].Name));
      end;
      LSb.Append(#13#10);

      for var LRaw in RowsToSave(ARows) do
      begin
        for var F := 0 to High(FSchema) do
        begin
          if F > 0 then
          begin
            LSb.Append(',');
          end;

          AppendCsvCell(LSb, F, FStore.GetCellVariant(LRaw, F));
        end;

        LSb.Append(#13#10);
      end;

      var LBytes := TEncoding.UTF8.GetBytes(LSb.ToString);
      AStream.WriteBuffer(LBytes[0], Length(LBytes));
    finally
      LSb.Free;
    end;
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.SaveToCSV(const AFileName: string; ARows: TSaveRows);
var LFs: TFileStream;
begin
  LFs := TFileStream.Create(AFileName, fmCreate);
  try
    SaveToCSVStream(LFs, ARows);
  finally
    LFs.Free;
  end;
end;

procedure TCustomMemoryDataSet.LoadFromCSVStream(AStream: TStream);
begin
  CheckNoUnsentChanges;
  LockData;
  try
    var LBytes: TBytes;
    SetLength(LBytes, AStream.Size - AStream.Position);
    if Length(LBytes) > 0 then
    begin
      AStream.ReadBuffer(LBytes[0], Length(LBytes));
    end;

    // UTF-8 BOM(EF BB BF) 허용 — 있으면 건너뛴다.
    var LStart := 0;
    if (Length(LBytes) >= 3) and (LBytes[0] = $EF) and (LBytes[1] = $BB) and (LBytes[2] = $BF) then
    begin
      LStart := 3;
    end;

    var LText := TEncoding.UTF8.GetString(LBytes, LStart, Length(LBytes) - LStart);
    var LRows := ParseCsvText(LText);
    if Length(LRows) = 0 then
    begin
      raise EDatabaseError.Create(SRes(@SLoadFromCsvHeaderRowMissing));
    end;

    var LHeader := LRows[0];
    var LHeaderNames: TArray<string>;
    SetLength(LHeaderNames, Length(LHeader));
    for var H := 0 to High(LHeader) do
    begin
      LHeaderNames[H] := LHeader[H].Text;
    end;

    if Active then
    begin
      Close;
    end;

    // 헤더 위치 → 스키마 필드 인덱스(-1 = 미지 헤더, 해당 컬럼은 무시).
    var LHeaderFieldIdx: TArray<Integer>;
    SetLength(LHeaderFieldIdx, Length(LHeaderNames));
    if Length(FSchema) > 0 then
    begin
      // 중첩 데이터셋(ftDataSet) 필드는 CSV 로 표현할 수 없다 — 명시적으로 막는다(SaveToCSVStream
      //   과 동형, 브리프 계약: CSV=EDatabaseError). 자동 생성 스키마(아래 else 분기)는 항상
      //   ftWideString 만 만들므로 이 검사가 필요 없다.
      for var LDef in FSchema do
      begin
        if SchemaTypeClass(LDef.DataType) = tcDataSet then
        begin
          raise EDatabaseError.Create(SRes(@SLoadFromCsvNestedFieldNotImportable, [LDef.Name]));
        end;
      end;

      // 기존 스키마 유지 — 행 데이터만 비우고(Clear 는 FSchema 를 건드리지 않는다) 헤더 이름을
      //   현재 필드에 매핑한다.
      Clear;
      for var H := 0 to High(LHeaderNames) do
      begin
        LHeaderFieldIdx[H] := FindFieldIndex(LHeaderNames[H]);
      end;
    end
    else
    begin
      // 스키마 없음 — 헤더의 전 컬럼을 ftWideString(255) 로 자동 생성한다.
      var LDefs := TList<TMemoryFieldDef>.Create;
      try
        for var H := 0 to High(LHeaderNames) do
        begin
          LDefs.Add(TMemoryFieldDef.Make(LHeaderNames[H], ftWideString, 255));
        end;

        SetSchema(LDefs.ToArray);   // Close+Clear 포함
      finally
        LDefs.Free;
      end;

      for var H := 0 to High(LHeaderNames) do
      begin
        LHeaderFieldIdx[H] := H;   // 자동 생성 스키마는 헤더와 1:1 대응
      end;
    end;

    { 묶음으로 넣는다 — 필터가 켜진 데이터셋은 행마다 보기를 다시 지어, 읽는 시간이 행 수의 제곱이 된다 }
    BeginAppendBatch;
    try
    for var R := 1 to High(LRows) do
    begin
      var LDataRow := LRows[R];
      var LRow := MakeDefaultRow;
      for var P := 0 to High(LDataRow) do
      begin
        if P > High(LHeaderFieldIdx) then
        begin
          Break;   // 헤더보다 컬럼이 많은 손상 행 — 초과분 무시
        end;

        var LFieldIdx := LHeaderFieldIdx[P];
        if LFieldIdx < 0 then
        begin
          Continue;   // 미지 헤더 컬럼 — 무시
        end;

        if (not LDataRow[P].Quoted) and (LDataRow[P].Text = '') then
        begin
          LRow[LFieldIdx] := Null;   // 비인용 빈 필드 = NULL
        end
        else
        begin
          LRow[LFieldIdx] := TextToCell(LDataRow[P].Text, SchemaTypeClass(FSchema[LFieldIdx].DataType));
        end;
      end;

      AppendLoadedRow(LRow, 0);
    end;
    finally
      EndAppendBatch;
    end;

    FStore.TrimExcess;   // 적재 완료 — 기하 성장 초과 용량 회수
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.LoadFromCSV(const AFileName: string);
var LFs: TFileStream;
begin
  LFs := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyWrite);
  try
    LoadFromCSVStream(LFs);
  finally
    LFs.Free;
  end;
end;

procedure TCustomMemoryDataSet.SaveToStream(AStream: TStream; AIncludeDelta: Boolean);
begin
  WriteSnapshot(AStream, AIncludeDelta, srAll);
end;

procedure TCustomMemoryDataSet.WriteHeader(AStream: TStream; AFlags: Byte; AFieldCount: Integer);
begin
  AStream.WriteBuffer(CMagic, SizeOf(CMagic));

  var LVer: Integer := CVersion;
  AStream.WriteBuffer(LVer, SizeOf(LVer));
  AStream.WriteBuffer(AFlags, 1);

  // autoinc 채번 카운터 — 클론이면 원본의 것
  var LAutoInc: Int64 := if FOwnsData or (FMaster = nil) then FAutoIncNext else FMaster.FAutoIncNext;
  AStream.WriteBuffer(LAutoInc, SizeOf(LAutoInc));

  AStream.WriteBuffer(AFieldCount, SizeOf(AFieldCount));
  for var I := 0 to AFieldCount - 1 do
  begin
    var LBytes := TEncoding.UTF8.GetBytes(FSchema[I].Name);
    var LSize: Integer := Length(LBytes);
    AStream.WriteBuffer(LSize, SizeOf(LSize));
    if LSize > 0 then
    begin
      AStream.WriteBuffer(LBytes[0], LSize);
    end;

    var LType: Byte := Byte(FSchema[I].DataType);
    AStream.WriteBuffer(LType, 1);

    var LFieldSize: Integer := FSchema[I].Size;
    AStream.WriteBuffer(LFieldSize, SizeOf(LFieldSize));
  end;
end;

{ 바뀐 행만 — 고친 행은 원래 행과 고친 행 두 줄. 스냅숏의 델타 형식 그대로라 읽는 쪽은 하나다 }
procedure TCustomMemoryDataSet.WriteDelta(AStream: TStream);
begin
  LockData;
  try
    WriteHeader(AStream, CFlagDelta or CFlagChangesOnly or (if FUnset.Count > 0 then CFlagUnset else 0), SentFieldCount);
    var LUnsetPlaces: TArray<TPair<Integer, Integer>> := nil;   // 쓴 자리, 원래 행

    var LRows := 0;
    for var I := 0 to FRowStatus.Count - 1 do
    begin
      if IsCountedChange(I) then
      begin
        Inc(LRows, if FRowStatus[I] = usModified then 2 else 1);
      end;
    end;
    AStream.WriteBuffer(LRows, SizeOf(LRows));

    var LOriginals := TList<TPair<Integer, Integer>>.Create;   // 쓴 자리, 원래 행
    try
      var LPlace := 0;
      for var I := 0 to FRowStatus.Count - 1 do
      begin
        if not IsCountedChange(I) then
        begin
          Continue;
        end;

        var LBefore: TMemoryRow := nil;
        var LHasBefore := FOriginal.TryGetValue(I, LBefore);
        if (FRowStatus[I] in [usModified, usDeleted]) and LHasBefore then
        begin
          // 지운 행은 원래 모습으로 — 지우기 전에 고친 값은 서버가 모르는 값이다
          var LStatus: Byte := Ord(if FRowStatus[I] = usModified then usUnmodified else usDeleted);
          AStream.WriteBuffer(LStatus, 1);
          for var F := 0 to SentFieldCount - 1 do
          begin
            WriteCell(AStream, F, LBefore[F]);
          end;

          if FRowStatus[I] = usModified then
          begin
            Inc(LPlace);
          end;
          LOriginals.Add(TPair<Integer, Integer>.Create(LPlace, I));
        end;

        if FRowStatus[I] <> usDeleted then
        begin
          var LStatus: Byte := Ord(FRowStatus[I]);
          AStream.WriteBuffer(LStatus, 1);
          for var F := 0 to SentFieldCount - 1 do
          begin
            WriteCell(AStream, FStore, I, F);
          end;

          if (FRowStatus[I] = usInserted) and FUnset.ContainsKey(I) then
          begin
            LUnsetPlaces := LUnsetPlaces + [TPair<Integer, Integer>.Create(LPlace, I)];
          end;
        end;

        Inc(LPlace);
      end;

      var LCount: Integer := LOriginals.Count;
      AStream.WriteBuffer(LCount, SizeOf(LCount));
      for var LPair in LOriginals do
      begin
        var LRow: Integer := LPair.Key;
        AStream.WriteBuffer(LRow, SizeOf(LRow));
        var LBefore := FOriginal[LPair.Value];
        for var F := 0 to SentFieldCount - 1 do
        begin
          WriteCell(AStream, F, LBefore[F]);
        end;
      end;
    finally
      LOriginals.Free;
    end;

    WriteUnset(AStream, LUnsetPlaces, SentFieldCount);
  finally
    UnlockData;
  end;
end;

class function TCustomMemoryDataSet.BytesLeft(AStream: TStream): Int64;
begin
  try
    Result := AStream.Size - AStream.Position;
  except
    on EStreamError do   // 크기를 모르는 스트림(압축을 푸는 중 따위)
      Result := High(Int64);
  end;
end;

function TCustomMemoryDataSet.ReadBytes(AStream: TStream): TBytes;
begin
  var LSize: Integer;
  AStream.ReadBuffer(LSize, SizeOf(LSize));
  if (LSize < 0) or (LSize > BytesLeft(AStream)) then
  begin
    raise EDatabaseError.Create(SRes(@SDataDamaged, [LSize.ToString]));
  end;

  SetLength(Result, LSize);
  if LSize > 0 then
  begin
    AStream.ReadBuffer(Result[0], LSize);
  end;
end;

{ 행마다 자리와, 필드마다 한 바이트(1 = 값을 넣지 않음). 적을 행이 없는 데이터셋은 헤더에 표시도 없다 }
procedure TCustomMemoryDataSet.WriteUnset(AStream: TStream; const APlaces: TArray<TPair<Integer, Integer>>; AFieldCount: Integer);
begin
  if FUnset.Count = 0 then
  begin
    Exit;
  end;

  var LCount: Integer := Length(APlaces);
  AStream.WriteBuffer(LCount, SizeOf(LCount));
  for var LPlace in APlaces do
  begin
    var LRow: Integer := LPlace.Key;
    AStream.WriteBuffer(LRow, SizeOf(LRow));
    for var LIsUnset in Copy(FUnset[LPlace.Value], 0, AFieldCount) do
    begin
      var LByte: Byte := Ord(LIsUnset);
      AStream.WriteBuffer(LByte, 1);
    end;
  end;
end;

procedure TCustomMemoryDataSet.ReadUnset(AStream: TStream);
begin
  var LCount: Integer;
  AStream.ReadBuffer(LCount, SizeOf(LCount));
  for var K := 0 to LCount - 1 do
  begin
    var LRow: Integer;
    AStream.ReadBuffer(LRow, SizeOf(LRow));
    if (LRow < 0) or (LRow >= FStore.RowCount) then
    begin
      raise EDatabaseError.Create(SRes(@SDataDamaged, [LRow.ToString]));
    end;

    var LUnset: TArray<Boolean> := nil;
    SetLength(LUnset, Length(FSchema));
    for var F := 0 to High(LUnset) do
    begin
      var LByte: Byte;
      AStream.ReadBuffer(LByte, 1);
      LUnset[F] := LByte <> 0;
    end;

    KeepUnset(LRow, LUnset, FStore.ExtractRow(LRow));
  end;
end;

procedure TCustomMemoryDataSet.WriteSnapshot(AStream: TStream; AIncludeDelta: Boolean; ARows: TSaveRows);
begin
  LockData;
  try
    WriteHeader(AStream, if not AIncludeDelta then 0 else if FUnset.Count > 0 then CFlagDelta or CFlagUnset else CFlagDelta, Length(FSchema));

    if AIncludeDelta then
    begin
      // 브리프케이스: FStore 전체(susDeleted 포함) + 행마다 status 바이트 선행
      var LRowCnt: Integer := FStore.RowCount;
      AStream.WriteBuffer(LRowCnt, SizeOf(LRowCnt));
      for var I := 0 to FStore.RowCount - 1 do
      begin
        var LStatus: Byte := Byte(Ord(FRowStatus[I]));
        AStream.WriteBuffer(LStatus, 1);
        for var F := 0 to High(FSchema) do
        begin
          WriteCell(AStream, FStore, I, F);
        end;
      end;

      // 원본 스냅샷 섹션 — 스냅샷 행 길이는 항상 현재 스키마 길이와 동일(스키마 변경은 델타 존재 시 차단)
      var LOrigCnt: Integer := FOriginal.Count;
      AStream.WriteBuffer(LOrigCnt, SizeOf(LOrigCnt));
      for var LPair in FOriginal do
      begin
        var LRowIdx: Integer := LPair.Key;
        AStream.WriteBuffer(LRowIdx, SizeOf(LRowIdx));
        for var F := 0 to High(FSchema) do
        begin
          WriteCell(AStream, F, LPair.Value[F]);
        end;
      end;

      var LUnsetPlaces: TArray<TPair<Integer, Integer>> := nil;
      for var LRaw in FUnset.Keys do
      begin
        LUnsetPlaces := LUnsetPlaces + [TPair<Integer, Integer>.Create(LRaw, LRaw)];
      end;

      WriteUnset(AStream, LUnsetPlaces, Length(FSchema));
    end
    else
    begin
      // 데이터만
      var LSaved := RowsToSave(ARows);
      var LRowCnt: Integer := Length(LSaved);
      AStream.WriteBuffer(LRowCnt, SizeOf(LRowCnt));
      for var LIdx in LSaved do
      begin
        for var F := 0 to High(FSchema) do
        begin
          WriteCell(AStream, FStore, LIdx, F);
        end;
      end;
    end;
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.SaveToStream(AStream: TStream; ARows: TSaveRows);
begin
  WriteSnapshot(AStream, False, ARows);
end;

procedure TCustomMemoryDataSet.LoadFromStream(AStream: TStream);
var
  LMagic: array[0..3] of AnsiChar;
  LVer: Integer;
  LFieldCnt: Integer;
  LRowCnt: Integer;
  LSize: Integer;
  LFlags: Byte;
  LAutoInc: Int64;
  LBytes: TBytes;
  LSchema: TArray<TMemoryFieldDef>;
  LType: Byte;
  LHasDelta: Boolean;
begin
  CheckNoRowBatch;
  CheckNoUnsentChanges;
  if Active then
  begin
    Close;
  end;

  LockData;
  try
    Clear;
    var LDone := False;
    try

    AStream.ReadBuffer(LMagic, SizeOf(LMagic));
    if LMagic <> CMagic then
    begin
      raise EDatabaseError.Create(SRes(@SScmd2InvalidFileSignature));
    end;

    AStream.ReadBuffer(LVer, SizeOf(LVer));
    if (LVer < CMinVersion) or (LVer > CVersion) then
    begin
      raise EDatabaseError.Create(SRes(@SScmd2VersionMismatch, [LVer, CMinVersion, CVersion]));
    end;

    // v4 부터 헤더에 flags·autoIncNext 존재(v2/v3 은 없음 — 델타 없음, autoinc=0 유지)
    LHasDelta := False;
    LFlags := 0;
    LAutoInc := 0;
    if LVer >= 4 then
    begin
      AStream.ReadBuffer(LFlags, 1);
      LHasDelta := (LFlags and CFlagDelta) <> 0;
      AStream.ReadBuffer(LAutoInc, SizeOf(LAutoInc));
    end;

    AStream.ReadBuffer(LFieldCnt, SizeOf(LFieldCnt));
    // 필드 하나는 적어도 9바이트다(이름 길이 4, 타입 1, 크기 4)
    if (LFieldCnt < 0) or (LFieldCnt > BytesLeft(AStream) div 9) then
    begin
      raise EDatabaseError.Create(SRes(@SDataDamaged, [LFieldCnt.ToString]));
    end;

    SetLength(LSchema, LFieldCnt);
    for var I := 0 to LFieldCnt - 1 do
    begin
      LBytes := ReadBytes(AStream);
      LSchema[I].Name := TEncoding.UTF8.GetString(LBytes);
      AStream.ReadBuffer(LType, 1);
      if LType > Ord(High(TFieldType)) then
      begin
        raise EDatabaseError.Create(SRes(@SDataDamaged, [LSchema[I].Name]));
      end;

      LSchema[I].DataType := TFieldType(LType);
      AStream.ReadBuffer(LSize, SizeOf(LSize));
      if LSize < 0 then
      begin
        raise EDatabaseError.Create(SRes(@SDataDamaged, [LSchema[I].Name]));
      end;

      LSchema[I].Size := LSize;
    end;
    SetSchema(LSchema);

    AStream.ReadBuffer(LRowCnt, SizeOf(LRowCnt));
    // 셀 하나는 적어도 1바이트다
    if (LRowCnt < 0) or (LRowCnt > 0) and ((LFieldCnt = 0) or (LRowCnt > BytesLeft(AStream) div LFieldCnt)) then
    begin
      raise EDatabaseError.Create(SRes(@SDataDamaged, [LRowCnt.ToString]));
    end;

    if LHasDelta then
    begin
      // 브리프케이스 로드: AppendRow 우회 — 상태·스냅샷을 직접 재구성. 셀은 typed 직결(Store
      //   AppendBlankRow+ReadCell 오버로드) — 구 ReadCell(Variant)→FStore.AppendRow(SetCellVariant
      //   재해석) 이중 변환을 제거한다(와이어 판독 바이트 시퀀스는 완전히 동일).
      for var R := 0 to LRowCnt - 1 do
      begin
        var LStatusByte: Byte;
        AStream.ReadBuffer(LStatusByte, 1);
        if LStatusByte > Ord(High(TUpdateStatus)) then
        begin
          raise EDatabaseError.Create(SRes(@SDataDamaged, [LStatusByte.ToString]));
        end;

        var LNewRowIdx := FStore.AppendBlankRow;
        for var F := 0 to LFieldCnt - 1 do
        begin
          ReadCell(AStream, FStore, LNewRowIdx, F, LVer);
        end;

        FRowStatus.Add(TRowUpdateStatus(LStatusByte));
      end;

      // 원본 스냅샷 섹션
      var LOrigCnt: Integer;
      AStream.ReadBuffer(LOrigCnt, SizeOf(LOrigCnt));
      for var K := 0 to LOrigCnt - 1 do
      begin
        var LRowIdx: Integer;
        AStream.ReadBuffer(LRowIdx, SizeOf(LRowIdx));
        if (LRowIdx < 0) or (LRowIdx >= LRowCnt) then
        begin
          raise EDatabaseError.Create(SRes(@SDataDamaged, [LRowIdx.ToString]));
        end;

        var LOrig: TMemoryRow;
        SetLength(LOrig, LFieldCnt);
        for var F := 0 to LFieldCnt - 1 do
        begin
          ReadCell(AStream, F, LVer, LOrig[F]);
        end;

        FOriginal.AddOrSetValue(LRowIdx, LOrig);
      end;

      if (LFlags and CFlagUnset) <> 0 then
      begin
        ReadUnset(AStream);
      end;

      if (LFlags and CFlagChangesOnly) <> 0 then
      begin
        FStatusFilter := [usUnmodified, usModified, usInserted, usDeleted];   // 지운 행도 보인다
      end;

      RebuildView;
    end
    else
    begin
      // 데이터만: FStore 직접 채움(typed 직결) — 상태 전부 susUnmodified, 원본 스냅샷 없음.
      //   구 코드는 행마다 공개 AppendRow(Variant 배열)를 호출해 LockData 재진입·ApplyAutoInc·
      //   RebuildVisibleAfterAppend(활성 정렬/필터/StatusFilter/마스터필터/Range 가 있으면 행마다
      //   전체 RebuildView!)까지 거쳤다 — Load 도중에는 Active=False(DataEvent/Resync no-op)이고
      //   클론은 있을 수 없다(위 Clear 가 FClones.Count>0 이면 이미 예외를 던진다 → NotifyClones
      //   는 항상 no-op). ApplyAutoInc 는 "Null 인 autoinc 셀만 채움"이 계약인데 Load 로 복원되는
      //   값은 이미 확정(비-Null, autoinc 카운터는 아래에서 헤더/AdvanceAutoIncFromLoadedRows 로
      //   별도 복원)이라 완전한 pass-through였다. 따라서 FVisible/정렬/집계 재구성을 루프 밖에서
      //   1회만 해도 최종 상태는 완전히 동치이며, 활성 정렬 상태로 Load 할 때 행마다 전체
      //   재정렬되던 기존 함정도 함께 사라진다.
      FRowStatus.Capacity := LRowCnt;
      for var R := 0 to LRowCnt - 1 do
      begin
        var LNewRowIdx := FStore.AppendBlankRow;
        for var F := 0 to LFieldCnt - 1 do
        begin
          ReadCell(AStream, FStore, LNewRowIdx, F, LVer);
        end;

        FRowStatus.Add(susUnmodified);
      end;

      RebuildView;
    end;

    try
      if FStatusFilter = [] then
      begin
        CheckUniqueRows;   // 바뀐 행만 든 자료에는 같은 행이 두 번(고치기 전과 뒤) 있다
      end;
    except
      ClearDataKeepFields;
      raise;
    end;

    // autoinc 카운터 복원. v4+ 는 헤더의 값(지운 행의 번호까지 안다)에서, v2/v3 은 처음부터 —
    //   어느 쪽이든 읽은 행의 번호보다 커야 한다.
    FAutoIncNext := LAutoInc;
    AdvanceAutoIncFromLoadedRows;
    // 저널은 직렬화하지 않는다 — SavePoint 기준점 리셋
    FJournal.Clear;
    FNextSeq := 1;

      LDone := True;
    finally
      if not LDone then
      begin
        Clear;   // 읽다 만 행을 남기지 않는다
      end;
    end;

    FStore.TrimExcess;   // 적재 완료 — 기하 성장 초과 용량 회수
  finally
    UnlockData;
  end;
end;

procedure TCustomMemoryDataSet.SaveToFile(const AFile: string; AIncludeDelta: Boolean);
var LFs: TFileStream;
begin
  LFs := TFileStream.Create(AFile, fmCreate);
  try
    SaveToStream(LFs, AIncludeDelta);
  finally
    LFs.Free;
  end;
end;

procedure TCustomMemoryDataSet.SaveToFile(const AFile: string; ARows: TSaveRows);
begin
  var LFs := TFileStream.Create(AFile, fmCreate);
  try
    SaveToStream(LFs, ARows);
  finally
    LFs.Free;
  end;
end;

procedure TCustomMemoryDataSet.LoadFromFile(const AFile: string);
var LFs: TFileStream;
begin
  LFs := TFileStream.Create(AFile, fmOpenRead or fmShareDenyWrite);
  try
    LoadFromStream(LFs);
  finally
    LFs.Free;
  end;
end;

procedure TCustomMemoryDataSet.LoadFromDataSet(ASource: TDataSet; AOptions: TLoadOptions);
begin
  if ASource = nil then
  begin
    raise EDatabaseError.Create(SRes(@SLoadFromDataSetSourceNil));
  end;

  if ASource = Self then
  begin
    raise EDatabaseError.Create(SRes(@SLoadFromDataSetSourceSelf));
  end;

  if (loAsInserted in AOptions) and not ((loAppend in AOptions) and LogChanges) then
  begin
    raise EDatabaseError.Create(SRes(@SLoadFromDataSetInsertedNeedsLog));
  end;

  if not (loAppend in AOptions) then
  begin
    CheckNoUnsentChanges;
  end;

  if not ASource.Active then
  begin
    ASource.Open;
  end;

  // 구조 구성
  if loStructure in AOptions then
  begin
    var LDefs := TList<TMemoryFieldDef>.Create;
    try
      for var I := 0 to ASource.FieldCount - 1 do
      begin
        var LType := MapSourceFieldType(ASource.Fields[I].DataType);
        if LType = ftUnknown then
        begin
          if loSkipUnsupported in AOptions then
          begin
            Continue;
          end;

          raise EDatabaseError.Create(SRes(@SLoadFromDataSetFieldTypeUnsupported, [ASource.Fields[I].FieldName]));
        end;

        LDefs.Add(TMemoryFieldDef.Make(ASource.Fields[I].FieldName, LType, ASource.Fields[I].Size));
      end;

      if not (loAppend in AOptions) then
      begin
        SetSchema(LDefs.ToArray);   // Close+Clear 포함
      end
      else
      begin
        // append+structure: 스키마 불일치면 오류 (이름 기반 부분 매핑은 비목표)
        if Length(FSchema) <> LDefs.Count then
        begin
          raise EDatabaseError.Create(SRes(@SLoadFromDataSetAppendSchemaMustMatch));
        end;
      end;
    finally
      LDefs.Free;
    end;
  end
  else
  if not (loAppend in AOptions) then
  begin
    ClearDataKeepFields;
  end;

  if not (loData in AOptions) then
  begin
    Exit;
  end;

  var LFirstRow := FStore.RowCount;
  var LNotInSource: TArray<Boolean> := nil;

  // 대상 스키마 → 소스 필드 이름 매핑 (없는 필드는 -1 → Null 로 채움)
  var LMap := TList<Integer>.Create;
  try
    for var I := 0 to High(FSchema) do
    begin
      var LField := ASource.FindField(FSchema[I].Name);
      if LField <> nil then
      begin
        LMap.Add(LField.Index);
      end
      else
      begin
        LMap.Add(-1);
      end;
      LNotInSource := LNotInSource + [LField = nil];
    end;

    ASource.DisableControls;
    try
      var LBookmark := ASource.GetBookmark;
      BeginAppendBatch;
      try
        ASource.First;
        while not ASource.Eof do
        begin
          var LRow: TArray<Variant>;
          SetLength(LRow, Length(FSchema));
          for var I := 0 to High(FSchema) do
          begin
            if (LMap[I] < 0) or ASource.Fields[LMap[I]].IsNull then
            begin
              LRow[I] := Null;
            end
            else
            begin
              case SchemaTypeClass(FSchema[I].DataType) of
                tcBlob:
                  LRow[I] := BytesToVariant(ASource.Fields[LMap[I]].AsBytes);
                tcMemo:
                  LRow[I] := ASource.Fields[LMap[I]].AsString;
                tcBcd:
                  // 소스가 varFMTBcd 특수 Variant 를 돌려주므로(.Value) 그대로 저장하지 않고
                  //   우리 저장 계약(정규화 문자열)으로 변환한다.
                  LRow[I] := BcdToStr(ASource.Fields[LMap[I]].AsBcd, TFormatSettings.Invariant);
              else
                LRow[I] := ASource.Fields[LMap[I]].Value;
              end;
            end;
          end;

          AppendLoadedRow(LRow, LFirstRow);   // 변경 기록에는 남지 않는다
          if loAsInserted in AOptions then
          begin
            FRowStatus[FStore.RowCount - 1] := susInserted;
            JournalAppend(ckInsert, FStore.RowCount - 1, susUnmodified, nil);
            KeepUnset(FStore.RowCount - 1, LNotInSource, FStore.ExtractRow(FStore.RowCount - 1));
          end;

          ASource.Next;
        end;
      finally
        EndAppendBatch;
        if ASource.BookmarkValid(LBookmark) then
        begin
          ASource.GotoBookmark(LBookmark);
        end;

        ASource.FreeBookmark(LBookmark);
      end;
    finally
      ASource.EnableControls;
    end;
  finally
    LMap.Free;
  end;

  // 소스의 ftAutoInc 값이 적재됐다면 다음 채번값을 그 이상으로 전진(적재 후 Append 시 ID 충돌 방지)
  AdvanceAutoIncFromLoadedRows;

  // 적재 완료 — 기하 성장 초과 용량 회수. 이 메서드는 상단 구간에서만 부분적으로 LockData 가
  //   걸려 있고(AppendRow 루프는 각 행마다 자체적으로 잠금) 여기서는 잠금 밖이므로, 공개
  //   TrimExcess(자체 LockData 래핑)를 호출한다(FStore.TrimExcess 직접 호출 시 무잠금이 됨).
  TrimExcess;

  if Active then
  begin
    RebuildView;
    Resync([]);
    First;
  end;
end;

{$ENDREGION}

{$REGION 'TSchemaItem'}

constructor TSchemaItem.Create(ACollection: TCollection);
begin
  inherited;
  FDataType := ftWideString;
  FSize := 0;
end;

function TSchemaItem.GetDisplayName: string;
begin
  if FFieldName <> '' then
  begin
    Result := FFieldName;
  end
  else
  begin
    Result := inherited GetDisplayName;
  end;
end;

procedure TSchemaItem.Assign(ASource: TPersistent);
begin
  if ASource is TSchemaItem then
  begin
    var LSrc := TSchemaItem(ASource);
    FFieldName := LSrc.FFieldName;
    FDataType := LSrc.FDataType;
    FDescription := LSrc.FDescription;
    FSize := LSrc.FSize;
    FKey := LSrc.FKey;
  end
  else
  begin
    inherited Assign(ASource);
  end;
end;

{$ENDREGION}

{$REGION 'TSchemaCollection'}

constructor TSchemaCollection.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TSchemaItem);
end;

function TSchemaCollection.Add: TSchemaItem;
begin
  Result := TSchemaItem(inherited Add);
end;

function TSchemaCollection.AddDef(const AName: string; ADataType: TFieldType; ASize: Integer): TSchemaItem;
begin
  Result := Add;
  Result.FieldName := AName;
  Result.DataType := ADataType;
  Result.Size := ASize;
end;

function TSchemaCollection.GetItem(AIndex: Integer): TSchemaItem;
begin
  Result := TSchemaItem(inherited Items[AIndex]);
end;

procedure TSchemaCollection.SetItem(AIndex: Integer; AValue: TSchemaItem);
begin
  inherited Items[AIndex] := AValue;
end;

{$ENDREGION}

{$REGION 'TMemoryDataSet'}

constructor TMemoryDataSet.Create(AOwner: TComponent);
begin
  inherited;
  FSchemaCollection := TSchemaCollection.Create(Self);
  FDesignRows := TStringList.Create;
end;

destructor TMemoryDataSet.Destroy;
begin
  FreeAndNil(FDesignRows);
  FreeAndNil(FSchemaCollection);
  inherited;
end;

procedure TMemoryDataSet.AddField(const AName: string; ADataType: TFieldType; ASize: Integer);
begin
  InternalAddField(AName, ADataType, ASize);
end;

procedure TMemoryDataSet.CreateTable;
begin
  if FSchemaCollection.Count = 0 then
  begin
    raise EDatabaseError.Create(SRes(@SSchemaEmpty));
  end;

  var LDefs: TArray<TMemoryFieldDef>;
  SetLength(LDefs, FSchemaCollection.Count);
  for var I := 0 to FSchemaCollection.Count - 1 do
  begin
    var LItem := FSchemaCollection.Items[I];
    LDefs[I] := TMemoryFieldDef.Make(LItem.FieldName, LItem.DataType, LItem.Size);
    LDefs[I].Description := LItem.Description;
  end;

  SetSchema(LDefs);
end;

procedure TMemoryDataSet.InternalOpen;
begin
  // 테이블이 없으면 정의로 만든다 — 필드만 있고 담을 곳이 없는 데이터셋이 열리지 않게.
  if not (csDesigning in ComponentState) and (Length(SchemaDefs) = 0) and (FSchemaCollection.Count > 0) then
  begin
    CreateTable;
  end
  else
  if (Length(SchemaDefs) = 0) and (lcPersistent in Fields.LifeCycles) then
  begin
    SetSchema(if FieldDefs.Count > 0 then SchemaOfDefs else SchemaOfFields);
  end;

  inherited;
end;

{ 코드가 FieldDefs 에 더한 정의 }
function TMemoryDataSet.SchemaOfDefs: TArray<TMemoryFieldDef>;
begin
  Result := nil;
  for var I := 0 to FieldDefs.Count - 1 do
  begin
    var LMade := TMemoryFieldDef.Make(FieldDefs[I].Name, FieldDefs[I].DataType, FieldDefs[I].Size);
    LMade.Description := FieldDefs[I].Description;
    Result := Result + [LMade];
  end;
end;

procedure TMemoryDataSet.CreateDataSet;
begin
  CheckInactive;
  if FieldDefs.Count > 0 then
  begin
    SetSchema(SchemaOfDefs);
  end
  else
  if lcPersistent in Fields.LifeCycles then
  begin
    SetSchema(SchemaOfFields);
  end
  else
  begin
    CreateTable;
  end;

  Open;
end;

procedure TMemoryDataSet.EmptyDataSet;
begin
  InternalEmptyTable;
end;

procedure TMemoryDataSet.EmptyTable;
begin
  InternalEmptyTable;
end;

procedure TMemoryDataSet.DeleteTable;
begin
  InternalDeleteTable;
end;

function TMemoryDataSet.ApplyUpdates: Integer;
begin
  Result := SaveDelta(-1);
end;

function TMemoryDataSet.ApplyUpdates(AMaxErrors: Integer): Integer;
begin
  // UpdateDataSet 의 -1 은 "첫 오류에서 멈춤"이다
  Result := SaveDelta(if AMaxErrors < 0 then MaxInt else AMaxErrors);
end;

procedure TMemoryDataSet.DeleteField(const AName: string);
begin
  InternalDeleteField(AName);
end;

procedure TMemoryDataSet.DefineProperties(Filer: TFiler);
begin
  inherited;
  TCompactStore.DefineCollection(Filer, 'SchemaJson', FSchemaCollection, 'Schema');
  TCompactStore.DefineLines(Filer, 'DesignRows', FDesignRows);
end;

procedure TMemoryDataSet.InternalInitFieldDefs;
begin
  if (Length(SchemaDefs) > 0) or (FSchemaCollection.Count = 0) then
  begin
    inherited;
    Exit;
  end;

  FieldDefs.Clear;
  for var I := 0 to FSchemaCollection.Count - 1 do
  begin
    var LItem := FSchemaCollection.Items[I];
    if LItem.FieldName = '' then
    begin
      Continue;
    end;

    var LType := LItem.DataType;
    var LSize := LItem.Size;
    NormalizeFieldDefType(LType, LSize);
    FieldDefs.Add(LItem.FieldName, LType, LSize);
    FieldDefs[FieldDefs.Count - 1].Description := LItem.Description;
  end;
end;

{ 디자인타임 데이터 한 칸 — System.Json 배열에 덧붙인다(주의: System.JSON 은 이 유닛의 SCJson.TJsonObject 와 이름이 겹친다). }
procedure DesignCellAdd(AField: TField; ARow: TJsonArray);
begin
  if AField.IsNull then
  begin
    ARow.AddObject(nil);
    Exit;
  end;

  case AField.DataType of
    ftBoolean:
      begin
        ARow.Add(AField.AsBoolean);
      end;
    ftSmallint, ftInteger, ftWord, ftLargeint, ftAutoInc, ftShortint, ftByte, ftLongWord:
      begin
        ARow.Add(AField.AsLargeInt);
      end;
    ftFloat, Data.DB.ftSingle, Data.DB.ftExtended:
      begin
        ARow.Add(Double(AField.AsFloat));
      end;
    ftCurrency, ftBCD, ftFMTBcd:
      begin
        { 글자로 — 실수로 바꾸면 자릿수가 틀어진다. }
        ARow.Add(BcdToStr(AField.AsBCD, TFormatSettings.Invariant));
      end;
    ftDate, ftTime, ftDateTime, ftTimeStamp, ftOraTimeStamp:
      begin
        { 시간대 없이 — 다른 시간대 PC 에서 읽어도 같은 벽시계 값(디자인 데이터는 고정 값이다). }
        ARow.Add(FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss"."zzz', AField.AsDateTime, TFormatSettings.Invariant));
      end;
    ftBlob, ftGraphic, ftBytes, ftVarBytes, ftTypedBinary, ftOraBlob:
      begin
        ARow.Add(TNetEncoding.Base64String.EncodeBytesToString(AField.AsBytes));
      end;
  else
    ARow.Add(AField.AsString);
  end;
end;

procedure DesignCellRead(AField: TField; ARow: TJsonArray; AIndex: Integer);
begin
  if ARow.IsNull(AIndex) then
  begin
    AField.Clear;
    Exit;
  end;

  case AField.DataType of
    ftBoolean:
      begin
        AField.AsBoolean := ARow.B[AIndex];
      end;
    ftSmallint, ftInteger, ftWord, ftLargeint, ftAutoInc, ftShortint, ftByte, ftLongWord:
      begin
        AField.AsLargeInt := ARow.L[AIndex];
      end;
    ftFloat, Data.DB.ftSingle, Data.DB.ftExtended:
      begin
        AField.AsFloat := ARow.F[AIndex];
      end;
    ftCurrency, ftBCD, ftFMTBcd:
      begin
        AField.AsBCD := StrToBcd(ARow.S[AIndex], TFormatSettings.Invariant);
      end;
    ftDate, ftTime, ftDateTime, ftTimeStamp, ftOraTimeStamp:
      begin
        AField.AsDateTime := ISO8601ToDate(ARow.S[AIndex], True);
      end;
    ftBlob, ftGraphic, ftBytes, ftVarBytes, ftTypedBinary, ftOraBlob:
      begin
        AField.AsBytes := TNetEncoding.Base64String.DecodeStringToBytes(ARow.S[AIndex]);
      end;
  else
    AField.AsString := ARow.S[AIndex];
  end;
end;

function ParseDesignLine(const ALine: string): TJsonArray;
begin
  Result := nil;
  var V := TJsonBaseObject.Parse(ALine);
  if V is TJsonArray then
  begin
    Result := TJsonArray(V);
  end
  else
  begin
    V.Free;
  end;
end;

procedure TMemoryDataSet.CaptureDesignData(ASource: TDataSet);
begin
  FDesignRows.BeginUpdate;
  try
    FDesignRows.Clear;
    var LHead := TJsonArray.Create;
    try
      for var I := 0 to ASource.FieldCount - 1 do
      begin
        if ASource.Fields[I].FieldKind = fkData then
        begin
          LHead.Add(ASource.Fields[I].FieldName);
        end;
      end;

      FDesignRows.Add(LHead.ToJSON);
    finally
      LHead.Free;
    end;

    ASource.DisableControls;
    try
      ASource.First;
      while not ASource.Eof do
      begin
        var LRow := TJsonArray.Create;
        try
          for var I := 0 to ASource.FieldCount - 1 do
          begin
            if ASource.Fields[I].FieldKind = fkData then
            begin
              DesignCellAdd(ASource.Fields[I], LRow);
            end;
          end;

          FDesignRows.Add(LRow.ToJSON);
        finally
          LRow.Free;
        end;

        ASource.Next;
      end;
    finally
      ASource.EnableControls;
    end;
  finally
    FDesignRows.EndUpdate;
  end;
end;

procedure TMemoryDataSet.FillFromDesignData(ATarget: TDataSet);
begin
  if FDesignRows.Count < 2 then
  begin
    Exit;
  end;

  { 첫 줄 — 필드 이름. 대상에 없는 필드는 nil(건너뜀). }
  var LFields: TArray<TField> := nil;
  var LHead := ParseDesignLine(FDesignRows[0]);
  try
    if Assigned(LHead) then
    begin
      for var I := 0 to LHead.Count - 1 do
      begin
        LFields := LFields + [ATarget.FindField(LHead.S[I])];
      end;
    end;
  finally
    LHead.Free;
  end;

  ATarget.DisableControls;
  try
    for var R := 1 to FDesignRows.Count - 1 do
    begin
      var LRow := ParseDesignLine(FDesignRows[R]);
      if not Assigned(LRow) then
      begin
        Continue;
      end;

      try
        FillWithoutValidation(ATarget,
          procedure
          begin
            ATarget.Append;
            for var C := 0 to LRow.Count - 1 do
            begin
              if (C <= High(LFields)) and Assigned(LFields[C]) then
              begin
                DesignCellRead(LFields[C], LRow, C);
              end;
            end;

            ATarget.Post;
          end);
      finally
        LRow.Free;
      end;
    end;
  finally
    ATarget.EnableControls;
  end;
end;

procedure TMemoryDataSet.ClearDesignData;
begin
  FDesignRows.Clear;
end;

function TMemoryDataSet.HasDesignData: Boolean;
begin
  Result := FDesignRows.Count > 1;
end;

procedure TMemoryDataSet.Loaded;
begin
  // 주의: 순서: CreateTable 은 반드시 inherited(TDataSet.Loaded) 호출 전에 완료돼야 한다.
  //   TDataSet.Loaded 는 "inherited Loaded(TComponent — csLoading 해제)" 후 FStreamedActive 가
  //   True 면 그 자리에서 Active:=True(=Open)를 즉시 수행한다 — 즉 .dfm 에 Active=True 가 저장돼
  //   있으면 이 메서드가 반환하는 순간 이미 Open 이 끝나 있어야 한다. 디자인타임(csDesigning)에는
  //   자동 실체화하지 않는다(IDE 에서 Schema 편집만, 프리뷰 없음).
  if not (csDesigning in ComponentState) and (Schema.Count > 0) and (Length(SchemaDefs) = 0) then
  begin
    CreateTable;
  end;

  inherited;

  { 디자인타임에 넣은 데이터 — 열어 채우고 변경 이력은 남기지 않는다. 폼이 닫힌 채 저장했으면 다시 닫는다
    (메모리 데이터셋은 닫아도 행이 남는다). }
  if not (csDesigning in ComponentState) and HasDesignData and (Length(SchemaDefs) > 0) then
  begin
    var LWasActive := Active;
    if not LWasActive then
    begin
      Open;
    end;

    FillFromDesignData(Self);
    MergeChangeLog;
    First;
    if not LWasActive then
    begin
      Close;
    end;
  end;
end;

procedure TMemoryDataSet.SetSchemaCollection(const AValue: TSchemaCollection);
begin
  FSchemaCollection.Assign(AValue);
end;

{$ENDREGION}

initialization
  // TDataSet.GetChildren 은 자동 생성 필드(Owner=데이터셋 자신)도 소유 컴포넌트로 취급해 .dfm 에
  //   함께 기록한다(영속 필드로 명시 추가한 것과 구분하지 않음 — RTL 표준 동작, Data.DB.pas
  //   TDataSet.GetChildren 참조) — 즉 Active=True 로 저장된 TMemoryDataSet(자동 필드 보유)을
  //   TReader.ReadRootComponent 로 복원하려면 그 필드 클래스가 System.Classes.RegisterClass 로
  //   등록돼 있어야 한다(design-time 패키지가 아닌 순수 런타임 실행 파일에는 기본적으로 등록되어
  //   있지 않다 — "Class TIntegerField not found" 류 오류의 원인). SchemaTypeClass 가 지원하는
  //   TFieldType 전체(<see cref="TMemoryFieldDef"/> 로 구성 가능한 모든 타입)에 대응하는 표준
  //   TField 자손 클래스를 여기서 한 번에 등록해 Schema 컬렉션의 .dfm Active=True 왕복이 항상
  //   동작하게 한다(Data.DB.DefaultFieldClasses 매핑과 동일 — 미지원 타입은 제외).
  RegisterClasses([
    TAggregateField, TStringField, TWideStringField, TGuidField,
    TMemoField, TWideMemoField,
    TSmallintField, TIntegerField, TWordField, TByteField, TShortintField, TLongWordField, TAutoIncField, TLargeIntField,
    TFloatField, TSingleField,
    TCurrencyField, TBCDField, TFMTBcdField,
    TDateField, TTimeField, TDateTimeField,
    TBooleanField,
    TBlobField, TBytesField, TVarBytesField,
    TDataSetField
  ]);
  RegisterEnumAliases(TypeInfo(TRowUpdateStatus), UpdateStatusAliases);

finalization
  UnregisterEnumAliases(TypeInfo(TRowUpdateStatus), UpdateStatusAliases);

end.
