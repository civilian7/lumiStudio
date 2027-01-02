{*******************************************************************************
  Data.MemoryDataSet — TCustomMemoryDataSet / TMemoryDataSet

  Hierarchy:
    TCustomMemoryDataSet (bidirectional base on variant rows)
      ├─ TMemoryDataSet     (in-memory DataSet, on the palette: descendant class = base)
      └─ TQuery       (Data.Sql.Components, Connection+SQL+ApplyUpdates)

  Design points
    - Row storage: TList<TArray<Variant>>: variable length naturally supported, NULL=VarIsNull
    - Edit/Insert/Delete/Cancel work correctly (no pool leaks)
    - Delta tracking: TList<TRowUpdateStatus> + TDictionary<Int,TMemoryRow> original snapshots
    - Bookmark = Int64 raw row index
    - Sort/Filter/Delete expressed with a Visible mapping (FVisible)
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
  Data.FmtBcd,   // TBcd: needed for field signatures of TSortCell/TPreparedKey (pre-extraction caches for sort/Locate)
  System.Json,      // TJsonObject: needed for the signatures of BuildJsonDatasetBody/ApplyJsonDatasetBody (Phase 3 T2)
  System.Xml.Api;   // HXmlNode: needed for the signature of LoadXmlDatasetNode (nested XML recursive parser) (Phase 3 T2)
{$ENDREGION}

resourcestring
  // Reason reported by the filter expression parser. The outer frame (SFilterExpressionError) was already
  // translated, but only the inner reason was fixed in Korean.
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
  SCalcExpressionError = '필드 "%s" 의 CalcExpression "%s" 오류: %s';
  SCalcExprFieldKind = 'FieldKind 가 fkCalculated 나 fkInternalCalc 인 필드에만 쓸 수 있습니다';
  SCalcExprCircle = '필드 "%s" 은(는) 이 필드의 값으로 계산됩니다';
  SCalcExprNotStored = '필드 "%s" 은(는) 행에 저장되지 않아 fkInternalCalc 필드의 식에 쓸 수 없습니다';
  SCalcExprNoValueYet = '필드 "%s" 은(는) CalcExpression 이 없어 식을 계산할 때 아직 값이 없습니다';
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
  ///   Change status per row (equivalent to TClientDataSet's TUpdateStatus).
  /// </summary>
  TRowUpdateStatus = TUpdateStatus;
  /// <summary>A set of <see cref="TRowUpdateStatus"/>. Used to choose target statuses when extracting the delta.</summary>
  TRowUpdateStatusSet = TUpdateStatusSet;

const
  susUnmodified = usUnmodified;
  susModified = usModified;
  susInserted = usInserted;
  susDeleted = usDeleted;

type

  /// <summary>
  ///   Kinds of scalar aggregates that <see cref="TCustomMemoryDataSet.Aggregate"/> supports.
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
  ///   Kind of change journal entry: one per edit (Insert Post/Edit Post/Delete).
  /// </summary>
  TRowChangeKind = (
    ckInsert,
    ckModify,
    ckDelete
  );

  /// <summary>
  ///   Change journal entry: for Undo/SavePoint only (the delta is produced via per-row status).
  /// </summary>
  TChangeEntry = record
    Seq: Int64;
    RawRowIdx: Integer;
    Kind: TRowChangeKind;
    PrevStatus: TRowUpdateStatus;
    BeforeValues: TArray<Variant>;
    /// <summary>Fields no value had been put in at that time (<see cref="TDeltaRecord.UnsetFields"/>).</summary>
    BeforeUnset: TArray<Boolean>;
  end;

  /// <summary>
  ///   A single row = a Variant array per column (boundary/interchange type: unchanged across the whole surface of delta,
  ///   journal and public API).
  /// </summary>
  TMemoryRow = TArray<Variant>;

  /// <summary>
  ///   One delta: holds both the previous values and current values of one changed row.
  /// </summary>
  /// <remarks>
  ///   When building the <c>UPDATE</c> statement to send to a server, use <see cref="OriginalValues"/> in the
  ///   <c>WHERE</c> clause for optimistic locking.
  /// </remarks>
  TDeltaRecord = record
    /// <summary>Row index in the original storage (unrelated to sorting and filtering).</summary>
    RawRowIdx: Integer;
    /// <summary>Whether this row was inserted, modified or deleted.</summary>
    Status: TRowUpdateStatus;
    /// <summary>Values before editing. Empty for an inserted row.</summary>
    OriginalValues: TArray<Variant>;
    /// <summary>Current values. Empty for a deleted row.</summary>
    CurrentValues: TArray<Variant>;
    /// <summary>Field names in the same order as the value arrays.</summary>
    FieldNames: TArray<string>;
    /// <summary>
    ///   Fields of an inserted row that nobody put a value in. Same order as the value arrays; empty means every
    ///   field was given a value. <c>INSERT</c> leaves these fields out so the database defaults apply. Fields
    ///   deliberately emptied (<c>Clear</c>, <c>Value := Null</c>) are not here.
    /// </summary>
    UnsetFields: TArray<Boolean>;
  end;

  /// <summary>An array of <see cref="TDeltaRecord"/>.</summary>
  TDeltaRecords = TArray<TDeltaRecord>;

  /// <summary>One field definition that makes up a schema.</summary>
  TMemoryFieldDef = record
    /// <summary>Field name. Found case-insensitively.</summary>
    Name: string;
    /// <summary>Field type.</summary>
    DataType: TFieldType;
    /// <summary>Length of a string or byte field. Ignored for other types.</summary>
    Size: Integer;
    /// <summary>Field description: goes to the <c>Description</c> of <c>FieldDefs</c> (may be empty).</summary>
    Description: string;
    /// <summary>Number of significant digits of a decimal field (<c>ftBCD</c>, <c>ftFMTBcd</c>). 0 if unknown.</summary>
    Precision: Integer;
    /// <summary>Creates one field definition.</summary>
    /// <param name="AName">Field name.</param>
    /// <param name="ADataType">Field type.</param>
    /// <param name="ASize">String/byte length (default 0).</param>
    /// <returns>The filled field definition.</returns>
    class function Make(const AName: string; ADataType: TFieldType; ASize: Integer = 0): TMemoryFieldDef; static;
  end;

  /// <summary>One parsed sort key (result of the IndexFieldNames parser).</summary>
  TDataSetSortKey = record
    FieldIdx: Integer;
    Descending: Boolean;
    CaseInsensitive: Boolean;
  end;

  /// <summary>
  ///   Internal field type classification: the single source of all branches of GetFieldData/SetFieldData/compare/filter/
  ///   sort/Locate/serialization. In interface because field signatures of TSortCell/TPreparedKey (pre-extraction caches
  ///   for sort and Locate) refer to it.
  /// </summary>
  TTypeClass = (
    tcString,     // ftString/ftWideString/ftFixedChar/ftFixedWideChar/ftGuid — string variant
    tcMemo,       // ftMemo/ftWideMemo: string variant, IO goes through the blob stream path
    tcInteger,    // ftInteger/ftLargeInt/ftSmallint/ftWord/ftByte/ftShortint/ftLongWord/ftAutoInc — Int64
    tcFloat,      // ftFloat/ftSingle — Double
    tcCurrency,   // ftCurrency/ftBCD: Currency (varCurrency). The IO buffer is Double for ftCurrency and Currency for ftBCD
    tcDateTime,   // ftDate/ftTime/ftDateTime/ftTimeStamp — TDateTime
    tcBoolean,    // ftBoolean
    tcBlob,       // ftBlob/ftBytes/ftVarBytes: varByte array (the latter two without a stream go straight to the buffer)
    tcBcd,        // ftFmtBcd: string variant (normalized by BcdToStr Invariant), the IO buffer is TBcd
    tcDataSet,    // ftDataSet (Phase 3 T2): IInterface (INestedHolder) refcounted holder variant (varUnknown).
                  //   Not a target of the Get/SetFieldData buffer path (TDataSetField does not go through the buffer):
                  //   neither function has an arm for this type class, so the existing else fallback (ignore) handles it.
                  //   Compare/filter/sort/aggregate/Range/CloneCursor are explicitly blocked (not comparable): only the
                  //   3 serialization formats (SCMD/XML/JSON) support recursion; CSV raises explicitly.
    tcUnsupported
  );

  /// <summary>
  ///   Physical storage of the string-like columns (tcString/tcMemo/tcBcd) of <see cref="TColumnStore"/>, exposed by the
  ///   <see cref="TCustomMemoryDataSet.StringStorage"/> property (memory tuning T3).
  /// </summary>
  TStringStorage = (
    /// <summary>Kept as UnicodeString (UTF-16, 2 bytes/character): default, no regression at all.</summary>
    ssUnicode,
    /// <summary>
    ///   Encoded and kept as UTF8String (variable 1 to 4 bytes/character, 1 byte for ASCII). The logical payload is about
    ///   half for mostly-ASCII data (1 byte/character vs 2 bytes/character in UTF-16), but the actual heap saving
    ///   depends heavily on string length: because of the small-block buckets of the runtime memory manager (rounding
    ///   to fixed size units), short strings of around 10 characters may round to the same bucket in both encodings and
    ///   save almost nothing (see the measurements in <c>db/bench/MemBench.dpr</c>: short code-like fields), while the
    ///   saving grows clear for relatively long strings such as descriptions and memos. In exchange, UTF8↔UTF16
    ///   conversion happens every time at the boundary (<see cref="TColumnStore.GetStr"/>/
    ///   <see cref="TColumnStore.SetStr"/>/<see cref="TColumnStore.GetCellVariant"/>), slowing string hot paths such as
    ///   Sort/Filter/Locate accordingly. Value semantics are exactly the same (UTF-8 is a lossless encoding, so every
    ///   character including surrogate pairs round-trips without loss).
    /// </summary>
    ssUtf8
  );

  /// <summary>
  ///   Column-oriented typed storage replacing the Variant row (TMemoryRow) physical storage: no public surface (internal
  ///   to this unit; only declared in interface because field types refer to it). For each schema column it keeps a typed
  ///   vector per type class (<see cref="TTypeClass"/> mapping: tcInteger→Int64, tcBoolean→Boolean,
  ///   tcFloat/tcDateTime→Double, tcCurrency→Currency, tcString/tcMemo/tcBcd→string, tcBlob→TBytes,
  ///   tcDataSet→IInterface) and a NULL bitmap per column (TArray&lt;Boolean&gt;). It provides a dual API, boundary
  ///   (Variant) and hot path (typed): the boundary API always normalizes NULL to a single Variant Null (input
  ///   VarIsNull/VarIsEmpty are both NULL, output is always Null). Capacity grows geometrically (×2); deleting a row is
  ///   an O(n) shift of every column (same contract as the old TList&lt;TMemoryRow&gt;.Delete: RawRowIdx shift semantics
  ///   unchanged). Managed columns (string/bytes/interface) explicitly release slots on delete and NULL assignment so
  ///   references are returned at once (keeps the refcount of nested tcDataSet holders). The whole implementation is in
  ///   the 'TColumnStore' region of the implementation section.
  /// </summary>
  TColumnStore = class
  strict private
    FSchema: TArray<TMemoryFieldDef>;    // Copy of the schema Rebuild maintains (source of the column→type class/slot mapping, for migration by name)
    FTypeClasses: TArray<TTypeClass>;    // Type class per column (parallel to FSchema)
    FSlot: TArray<Integer>;                // Per column, the index within the array of its type group (FIntCols etc.) (parallel to FSchema)
    FNulls: TArray<TArray<Boolean>>;       // NULL bitmap per column (parallel to FSchema, each of length FCapacity)

    FIntCols: TArray<TArray<Int64>>;       // tcInteger columns
    FBoolCols: TArray<TArray<Boolean>>;    // tcBoolean columns
    FFloatCols: TArray<TArray<Double>>;    // tcFloat/tcDateTime columns (shared: only the boundary Variant subtype branches at Get time)
    FExactCols: TArray<TArray<Int64>>;     // Parallel to FFloatCols: original value of amounts that do not fit in a Double (Currency internal
                                           //   representation, 0 = none). Allocated only when such an amount first comes.
    FCurrCols: TArray<TArray<Currency>>;   // tcCurrency columns
    FStrCols: TArray<TArray<string>>;      // tcString/tcMemo/tcBcd columns: ssUnicode mode only (0 columns if ssUtf8)
    FStrColsU8: TArray<TArray<UTF8String>>; // tcString/tcMemo/tcBcd columns: ssUtf8 mode only (0 columns if ssUnicode).
                                            //   Never filled at the same time as FStrCols (no double holding: only the
                                            //   one FStringStorage points to has real columns, the other is always empty).
    FBlobCols: TArray<TArray<TBytes>>;     // tcBlob columns
    FIntfCols: TArray<TArray<IInterface>>; // tcDataSet columns (nested holders: refcount kept)

    FRowCount: Integer;                    // Logical row count
    FVersion: Int64;                       // Goes up each time a row changes: tells the unique index when to read again
    FCapacity: Integer;                    // Allocated length shared by all columns (geometric growth)
    FStringStorage: TStringStorage;      // Physical storage mode of string-like columns (default ssUnicode): see SetStringStorage

    procedure EnsureCapacity(ANeeded: Integer);
    function  GetColumnCount: Integer;
    procedure SetStringStorage(AValue: TStringStorage);
  public
    /// <summary>Starts as an empty storage without a schema: <see cref="Rebuild"/> does the first column setup.</summary>
    constructor Create;

    /// <summary>
    ///   (Re)builds the column setup of the storage to match <c>ASchema</c>. Existing columns whose name and type class
    ///   match move their typed vector as is (no cell reconversion), new names become empty (all NULL) columns, and names
    ///   that disappeared are discarded. The single source shared by the row migration of
    ///   InternalAddField/InternalDeleteField and by SetSchema (schema switch right after Clear).
    /// </summary>
    procedure Rebuild(const ASchema: TArray<TMemoryFieldDef>);

    /// <summary>Appends one row at the end.</summary>
    /// <remarks>
    ///   Warning: this is a bulk loading path that does not go through <c>Insert</c>/<c>Post</c>, so it is not
    ///   recorded in the change history. If you need edit history, use the standard <c>TDataSet</c> edit path.
    /// </remarks>
    procedure AppendRow(const ARow: TMemoryRow);
    /// <summary>
    ///   Adds one empty row with every column NULL at the end and returns the new row's index: only for the typed direct
    ///   path of SCMD Load (fill it by calling typed Set* per cell, without assembling a boundary Variant row).
    /// </summary>
    function  AppendBlankRow: Integer;
    /// <summary>Extracts one row as a boundary Variant array (materialize: a copy independent of the storage).</summary>
    function  ExtractRow(ARowIdx: Integer): TMemoryRow;
    /// <summary>Replaces one row entirely with a boundary Variant array.</summary>
    procedure SetRow(ARowIdx: Integer; const ARow: TMemoryRow);
    /// <summary>Reads one cell as a boundary Variant: NULL is always <c>Null</c>.</summary>
    function  GetCellVariant(ARowIdx, ACol: Integer): Variant;
    /// <summary>Writes one cell as a boundary Variant: <c>VarIsNull</c>/<c>VarIsEmpty</c> inputs are both unified to NULL.</summary>
    procedure SetCellVariant(ARowIdx, ACol: Integer; const AValue: Variant);
    /// <summary>Physically deletes one row: O(n) shift of every column (RawRowIdx semantics unchanged).</summary>
    procedure DeleteRow(ARowIdx: Integer);
    /// <summary>Deletes all rows. The schema remains.</summary>
    procedure Clear;
    /// <summary>
    ///   Sets the allocated length of every column vector (+NULL bitmaps) exactly to <see cref="RowCount"/>, reclaiming
    ///   the excess capacity left by geometric growth (×2). Useful when called right after bulk loading (repeated
    ///   AppendRow): calling AppendRow again later resumes geometric growth from that point (harmless, only the trim
    ///   effect is lost).
    /// </summary>
    procedure TrimExcess;

    { Hot path (typed): reads and writes the column vectors directly without going through Variant.
      Warning: check with IsNull first, then call the Get* that matches the type. }

    /// <summary>Whether a cell is NULL. Check this before calling other <c>Get*</c>.</summary>
    /// <param name="ARowIdx">Row index in the original storage.</param>
    /// <param name="ACol">Column index.</param>
    /// <returns>True if NULL.</returns>
    function  IsNull(ARowIdx, ACol: Integer): Boolean; inline;
    /// <summary>Reads an integer cell. The value is undefined if NULL.</summary>
    function  GetInt(ARowIdx, ACol: Integer): Int64;
    /// <summary>Reads a real cell. The value is undefined if NULL.</summary>
    function  GetFloat(ARowIdx, ACol: Integer): Double;
    /// <summary>If a real cell holds an amount that does not fit in a Double, reads that amount.</summary>
    /// <returns>False if there is no such amount: the value of <c>GetFloat</c> is all there is.</returns>
    function  TryGetExactAmount(ARowIdx, ACol: Integer; out AValue: Currency): Boolean;
    /// <summary>Reads a currency cell. The value is undefined if NULL.</summary>
    function  GetCurrency(ARowIdx, ACol: Integer): Currency;
    /// <summary>Reads a string cell. Empty string if NULL.</summary>
    function  GetStr(ARowIdx, ACol: Integer): string;
    /// <summary>Reads a boolean cell. The value is undefined if NULL.</summary>
    function  GetBool(ARowIdx, ACol: Integer): Boolean;
    /// <summary>Reads a bytes cell. Empty array if NULL.</summary>
    function  GetBytes(ARowIdx, ACol: Integer): TBytes;
    /// <summary>Reads an interface cell (nested dataset etc.). nil if NULL.</summary>
    function  GetIntf(ARowIdx, ACol: Integer): IInterface;

    /// <summary>Makes a cell NULL.</summary>
    procedure SetNullCell(ARowIdx, ACol: Integer);
    /// <summary>Writes a value to an integer cell. The NULL mark is cleared.</summary>
    procedure SetInt(ARowIdx, ACol: Integer; AValue: Int64);
    /// <summary>Writes a value to a real cell. The NULL mark is cleared.</summary>
    procedure SetFloat(ARowIdx, ACol: Integer; AValue: Double);
    /// <summary>Writes an amount to a real cell. An amount that does not come back from Double keeps its original value too.</summary>
    procedure SetFloatAmount(ARowIdx, ACol: Integer; const AValue: Currency);
    /// <summary>Writes an amount to a BCD cell. The NULL mark is cleared.</summary>
    procedure SetBcdAmount(ARowIdx, ACol: Integer; const AValue: Currency);
    /// <summary>Writes a value to a currency cell. The NULL mark is cleared.</summary>
    procedure SetCurrency(ARowIdx, ACol: Integer; const AValue: Currency);
    /// <summary>Writes a value to a string cell. The NULL mark is cleared.</summary>
    procedure SetStr(ARowIdx, ACol: Integer; const AValue: string);
    /// <summary>Writes a value to a boolean cell. The NULL mark is cleared.</summary>
    procedure SetBool(ARowIdx, ACol: Integer; AValue: Boolean);
    /// <summary>Writes a value to a bytes cell. The NULL mark is cleared.</summary>
    procedure SetBytes(ARowIdx, ACol: Integer; const AValue: TBytes);
    /// <summary>Writes a value to an interface cell (nested dataset etc.). The NULL mark is cleared.</summary>
    procedure SetIntf(ARowIdx, ACol: Integer; const AValue: IInterface);

    /// <summary>Logical row count (corresponds to the old FRows.Count).</summary>
    property RowCount: Integer read FRowCount;
    /// <summary>Goes up by one each time a row is inserted, modified or deleted.</summary>
    property Version: Int64 read FVersion;
    /// <summary>Number of columns (corresponds to the old Length(FSchema)).</summary>
    property ColumnCount: Integer read GetColumnCount;
    /// <summary>
    ///   Physical storage mode of string-like columns (tcString/tcMemo/tcBcd) (default
    ///   <see cref="TStringStorage.ssUnicode"/>). Assigning while <see cref="RowCount"/>&gt;0 raises
    ///   <see cref="EDatabaseError"/> (re-encoding migration is not supported: empty the rows, then change).
    /// </summary>
    property StringStorage: TStringStorage read FStringStorage write SetStringStorage;
  end;

  /// <summary>
  ///   One pre-extracted cell for the Schwartzian transform of ApplySort (row×sort key combination: computed once in
  ///   O(n·k), then the O(n log n) comparison stage uses only this value without Variant conversion). Keeps the same type
  ///   class branches, NULL-lowest rule and conversion failure fallback (VariantFallbackCompare) as CompareCellToValue:
  ///   see the XML docs of TCustomMemoryDataSet.ExtractSortCell/CompareSortCells for details.
  /// </summary>
  TSortCell = record
    IsNull: Boolean;
    Num: Double;         // tcFloat/tcDateTime
    Whole: Int64;        // tcInteger/tcBoolean (Ord) value, tcCurrency internal representation, tcFloat amount: Double would distort large numbers
    NumValid: Boolean;   // If False, falls back to VariantFallbackCompare with RawValue (same as the original exception semantics)
    Str: string;          // tcString/tcMemo original, for fallback comparison when tcBcd parsing fails
    Bcd: TBcd;
    BcdValid: Boolean;
    RawValue: Variant;    // Target of the original Variant comparison (VariantFallbackCompare) on conversion failure
  end;

  /// <summary>
  ///   One pre-prepared key value of Locate/Lookup (only for MatchKeyAtRowPrepared). The key value does not change during
  ///   the traversal of candidate rows, so case folding and BCD parsing are done once outside the loop: see the XML docs
  ///   of TCustomMemoryDataSet.PrepareLocateKeys/MatchKeyAtRowPrepared for details.
  /// </summary>
  TPreparedKey = record
    TypeClass: TTypeClass;
    RawValue: Variant;    // Default (non-string, non-BCD) branch: VarCompareValue used on the original as is
    FoldedStr: string;     // Key string with loCaseInsensitive applied (or the original): for tcString/tcMemo/tcBcd fallback
    BcdValue: TBcd;
    BcdValid: Boolean;
  end;

  /// <summary>
  ///   Option specifying how <see cref="TCustomMemoryDataSet.LoadFromDataSet"/> loads.
  /// </summary>
  TLoadOption = (
    /// <summary>(Re)defines the target schema from the source field setup. Without it the target's existing schema is used as is.</summary>
    loStructure,
    /// <summary>Copies source row data to the target. Without it only the structure is handled and no data is copied.</summary>
    loData,
    /// <summary>Appends after the target's existing rows without emptying them. Without it existing data is emptied before loading.</summary>
    loAppend,
    /// <summary>Records rows appended with <c>loAppend</c> in the change log as newly inserted rows (<c>susInserted</c>), for
    ///   rows to be sent to the server. Without it they are appended as rows that already existed (not sent to the
    ///   server).</summary>
    loAsInserted,
    /// <summary>Skips source field types Data.MemoryDataSet does not support. Without it an exception is raised.</summary>
    loSkipUnsupported
  );
  /// <summary>A set of <see cref="TLoadOption"/>.</summary>
  TLoadOptions = set of TLoadOption;

  /// <summary>Rows to save as a snapshot.</summary>
  TSaveRows = (
    /// <summary>All rows not deleted: includes rows hidden by filter, range, master link and status filter.</summary>
    srAll,
    /// <summary>Only the rows visible now.</summary>
    srVisible
  );

  /// <summary>Raised when values of a unique index (<c>ixUnique</c>, <c>ixPrimary</c>) collide. The message names the index and the colliding value.</summary>
  EDuplicateKey = class(EDatabaseError);

  { Forward declaration: for the TAggregates.DataSet property (back reference to the owning dataset) }
  TCustomMemoryDataSet = class;

  TAggregateItem = class;
  TAggUpdateEvent = procedure(Agg: TAggregateItem) of object;

  /// <summary>
  ///   One item of the <see cref="TCustomMemoryDataSet.Aggregates"/> collection: defines one maintained (automatically
  ///   recalculated) aggregate. With <c>GroupingLevel=0</c> it is a scalar over all displayed rows (same computation as
  ///   <see cref="Aggregate"/>); with <c>GroupingLevel=N&gt;0</c> it is a value per group of rows having the same values
  ///   in the first N keys of the currently active sort (<c>IndexFieldNames</c>/<c>IndexName</c>) (equivalent to
  ///   TClientDataSet <c>GroupState</c>). <c>Value</c> reads the cache recalculated automatically at each edit/view
  ///   rebuild while <see cref="TCustomMemoryDataSet.AggregatesActive"/> is True.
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
    FTotals: TObject;                           // TAggregateTotals: sums per group
    FField: TAggregateField;                    // The field that shows this item (an item for a TAggregateField)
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
    { Whether what to count is decided: there is an expression or a field }
    function IsDefined: Boolean;
    property Totals: TObject read FTotals write FTotals;
    property Field: TAggregateField read FField write FField;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    /// <summary>Discards what was counted. Value is Null until counted again.</summary>
    procedure ClearCache;
    function  GetDisplayText: string;
    /// <summary>
    ///   The current value. Null when there is nothing to count (all NULL) or while not in use. A group aggregate is the
    ///   value of the group containing the current row.
    /// </summary>
    property Value: Variant read GetValue;
    /// <summary>Whether it is counting now: Active, the dataset's AggregatesActive is on, and the index matches.</summary>
    property InUse: Boolean read GetInUse;
    /// <summary>Type of the value. ftUnknown if the expression cannot be read.</summary>
    property DataType: TFieldType read GetDataType;
    property DataSize: Integer read GetDataSize;
  published
    /// <summary>Item name: lookup key of TAggregates.Find and AggregateValue.</summary>
    property Name: string read FName write FName;
    /// <summary>Delphi's name. Same value as Name.</summary>
    property AggregateName: string read FName write FName stored False;
    /// <summary>
    ///   What to count: <c>SUM(Price * Quantity)</c>, <c>COUNT(*)</c>, <c>SUM(Amount) - SUM(Discount)</c>. If present,
    ///   Kind and FieldName are ignored. Inside SUM, AVG, MIN, MAX and COUNT the calculations and functions of filter
    ///   expressions can be used. Amounts are added exactly, and NULL is left out of the calculation.
    /// </summary>
    property Expression: string read FExpression write SetExpression;
    /// <summary>Kind of aggregate. Used when Expression is empty.</summary>
    property Kind: TAggregateKind read FKind write SetKind;
    /// <summary>Name of the field to aggregate. Used when Expression is empty.</summary>
    property FieldName: string read FFieldName write SetFieldName;
    /// <summary>0=all rows, N=rows whose first N index fields are the same.</summary>
    property GroupingLevel: Integer read FGroupingLevel write SetGroupingLevel default 0;
    /// <summary>Index that divides the groups. No value while another index is used. If empty, follows the current index.</summary>
    property IndexName: string read FIndexName write SetIndexName;
    /// <summary>If False it does not count and Value is Null.</summary>
    property Active: Boolean read FActive write SetActive default True;
    /// <summary>Whether to show on screen: the dataset does not use it and only holds it for the reader.</summary>
    property Visible: Boolean read FVisible write FVisible default True;
    /// <summary>After the value has been recounted. Does not modify the dataset.</summary>
    property OnUpdate: TAggUpdateEvent read FOnUpdate write FOnUpdate;
  end;

  TAggregate = TAggregateItem;

  /// <summary>
  ///   Collection of <see cref="TAggregateItem"/>. Type of the <see cref="TCustomMemoryDataSet.Aggregates"/> property.
  /// </summary>
  TAggregates = class(TOwnedCollection)
  strict private
    function  GetItem(AIndex: Integer): TAggregateItem;
    procedure SetItem(AIndex: Integer; AValue: TAggregateItem);
  protected
    // Called when items are added or removed (structure change): while AggregatesActive it recalculates at once so
    //   new or removed items do not remain as a stale cache until the next edit (individual property changes are not
    //   covered: Name/Kind/FieldName/GroupingLevel/Active are plain field writes that do not call Changed, so those
    //   take effect at the next RebuildView/edit commit or when AggregatesActive is toggled again).
    procedure Update(AItem: TCollectionItem); override;
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>Adds an empty aggregate item.</summary>
    /// <returns>The added item.</returns>
    function Add: TAggregateItem;
    /// <summary>Finds and returns an item by name (case-insensitive). nil if none.</summary>
    function FindItem(const AName: string): TAggregateItem;
    /// <summary>Finds by name. nil if none.</summary>
    function Find(const DisplayName: string): TAggregateItem;
    /// <summary>Index of a name. -1 if none.</summary>
    function IndexOf(const DisplayName: string): Integer;
    /// <summary>The dataset owning this collection (Owner): referred to by TAggregateItem.Value computation.</summary>
    function DataSet: TCustomMemoryDataSet;

    /// <summary>Accesses an aggregate item by index.</summary>
    property Items[AIndex: Integer]: TAggregateItem read GetItem write SetItem; default;
  end;

  // Forward declaration (Phase 3 T2): the return type TMemoryDataSet of NestedDataSet (fully declared below) must be
  //   referred to before the TCustomMemoryDataSet declaration.
  TMemoryDataSet = class;

  { Values received by SetKey and SetRangeStart/SetRangeEnd }
  TKeyBufferKind = (kbFind, kbRangeStart, kbRangeEnd);
  TKeyBuffer = record
    Row: TMemoryRow;                           // Schema order
    Given: TArray<Boolean>;                    // Those actually given among them
    FieldCount: Integer;
    Exclusive: Boolean;
  end;

  /// <summary>
  ///   A <c>TDataSet</c> that holds data in memory. Sorting, filtering, aggregation and change tracking work without a
  ///   server.
  /// </summary>
  /// <remarks>
  ///   <para>Cells are held as typed vectors per column + NULL bitmaps: it uses much less memory than an array of
  ///   Variant rows and filters fast.</para>
  ///   <para>Edits are tracked by <see cref="ChangeCount"/> and <see cref="BuildDelta"/>, and after applying to
  ///   the server succeeds, move the baseline with <see cref="MergeChangeLog"/>.</para>
  ///   <para>What <c>Filter</c> can use: comparisons (also between fields), <c>AND OR NOT</c>, <c>[NOT] IN (…)</c>,
  ///   <c>[NOT] BETWEEN … AND …</c>, <c>[NOT] LIKE</c>, <c>IS [NOT] NULL</c>, arithmetic, parentheses, and names with
  ///   spaces as <c>[brackets]</c>. Functions are <c>UPPER LOWER TRIM TRIMLEFT TRIMRIGHT SUBSTRING LENGTH YEAR MONTH
  ///   DAY HOUR MINUTE SECOND DATE TIME GETDATE</c>. E.g. <c>Qty * UnitPrice &gt; CreditLimit AND YEAR(OrderDate) =
  ///   2026</c>. Amounts and decimals are computed without going through real numbers, and a comparison containing NULL
  ///   does not match. An expression with mismatched types raises.</para>
  ///   <para>What goes on the palette is the derived <c>TMemoryDataSet</c>.</para>
  /// </remarks>
  TCustomMemoryDataSet = class(TCalcRowsDataSet, IRowBatch, IPendingUpdates, IRecordUpdates)
  strict private
    FFieldLabels: TStrings;                    // Field name=Korean name: moved to DisplayLabel on open
    FSchema: TArray<TMemoryFieldDef>;
    FStore: TColumnStore;                    // Physical cell storage (typed columns+NULL bitmaps): replaces the old FRows (Variant rows)
    FRowStatus: TList<TRowUpdateStatus>;        // Parallel to FStore(RowCount): always present for every row
    FOriginal: TDictionary<Integer, TMemoryRow>;   // Original snapshots of usModified/usDeleted
    FVisible: TList<Integer>;                  // FVisible[i] = raw index of the i-th displayed row
    FCurrentRecord: Integer;                   // 0-based (-1 = BOF, Visible.Count = EOF)
    FCursorOpen: Boolean;
    FCanModify: Boolean;
    FEditRow: TMemoryRow;                          // Active edit buffer during dsEdit/dsInsert
    FKeys: array[TKeyBufferKind] of TKeyBuffer;
    FKeyBefore: TKeyBuffer;                    // Values to revert to on Cancel
    FKeyNow: TKeyBufferKind;                   // What is being received in dsSetKey
    FEditUnset: TArray<Boolean>;               // Fields of FEditRow that nobody has put a value in yet (new rows only, nil = none)
    FUnset: TDictionary<Integer, TArray<Boolean>>;   // The same for inserted rows. Seen together by the original and clones, like FOriginal
    FEditActive: Boolean;                      // Whether FEditRow is active
    FEditNew: Boolean;                         // Whether FEditRow is a row being inserted
    FIndexFieldNames: string;
    FSortKeys: TArray<TDataSetSortKey>;
    FIndexDefs: TIndexDefs;                    // Collection of named index definitions (owned by the view, CDS standard: managed by AddIndex/DeleteIndex)
    FShowAllRows: Boolean;                     // While moving rows: filter, range, master link and status filter are briefly ignored
    FUniqueGuards: TList<TObject>;             // One per unique index (TUniqueGuard): only the original uses it
    FUniqueSignature: string;                  // The definitions FUniqueGuards were built from
    FUniqueVersion: Int64;                     // The FStore.Version FUniqueGuards know
    FIndexPending: Boolean;                    // Index received by name only: resolved on open
    FDetailFields: string;
    FIndexName: string;                        // Name of the currently active named index ('' = IndexFieldNames path or unset, view state)
    FAggregates: TAggregates;                // Collection of maintained aggregate items (owned by the view: same policy as IndexDefs, see CloneCursor)
    FAggregatesActive: Boolean;                // If True, RecalcAggregates runs automatically at every RebuildView/edit commit
    FFieldTotals: TAggregates;                 // One per TAggregateField: does not appear in Aggregates
    FFieldTotalsStale: Boolean;                // A TAggregateField was attached or changed
    FInternalCalcCount: Integer;               // Number of fkInternalCalc columns at the end of FSchema: stored but not sent to the server
    FMovedTo: TArray<Integer>;                 // If those columns were moved to the end, original position → current position (nil = unchanged)
    FTotalsStale: Boolean;                     // An exception happened while counting: count again on read
    FRowChanging: Boolean;                     // Between BeginRowChange and EndRowChange
    FTotalsCounted: Int64;                     // Number of times counted again from the beginning
    FActiveAggs: TObjectList<TList>;           // The list ActiveAggs returns
    FAppendBatchDepth: Integer;                // Nesting depth of BeginAppendBatch: if greater than 0, AppendRow does not update the view
    FAppendBatchDirty: Boolean;                // Whether rows were appended during the batch: EndAppendBatch rebuilds the view once
    FRangeActive: Boolean;                     // Whether Range (SetRange/ApplyRange) is active: view state (per cursor)
    FRangeStart: TArray<Variant>;              // Start bound in the same order as FSortKeys (empty or Null=unlimited)
    FRangeEnd: TArray<Variant>;                 // End bound in the same order as FSortKeys (empty or Null=unlimited)
    FRangeStartExclusive: Boolean;             // Whether rows equal to the start bound are excluded (KeyExclusive)
    FRangeEndExclusive: Boolean;
    FFilterRowIdx: Integer;                    // Raw row index during filter evaluation (-1 = not evaluating)
    FUpdateDataSet: TCustomMemoryDataSet;
    FUpdateMode: TUpdateMode;
    FLogChanges: Boolean;                      // If False, status/snapshot/journal tracking stops completely
    FJournal: TList<TChangeEntry>;           // Ordered change journal: for Undo/SavePoint only (Task 5)
    FNextSeq: Int64;                           // Counter issuing Seq of FJournal entries (monotonically increasing)
    FInRowBatch: Boolean;                      // Several rows are being modified with IRowBatch
    FRowBatchLost: Boolean;                    // Rows were emptied meanwhile so there is nowhere to return to
    FRowBatchLogged: Boolean;                  // LogChanges at the start
    FRowBatchPoint: Int64;                     // SavePoint to return to
    FStatusFilter: TRowUpdateStatusSet;         // Set of row statuses to display ([]=default, all except susDeleted)
    FAutoIncStart: Int64;                      // Start value of ftAutoInc numbering (default 1)
    FAutoIncStep: Int64;                       // Increment of ftAutoInc numbering (default 1)
    FAutoIncNext: Int64;                       // Next number (0=not initialized: set to FAutoIncStart at the first numbering)
    FMasterLink: TMasterDataLink;              // Standard VCL master-detail link (MasterSource/MasterFields)
    FMasterFieldIdx: TArray<Integer>;          // Indexes of each MasterFields name found in the "detail" schema (view state)
    FMasterValues: TArray<Variant>;            // Snapshot of the field values of the master's current row (same order as FMasterFieldIdx, view state)
    FMasterFilterActive: Boolean;              // Whether the master filter is applied (False=show all when the master is inactive or fields are unresolved)

    // Ownership model of CloneCursor (shared data core + independent views): see the CloneCursor XML docs for details.
    FOwnsData: Boolean;                        // True (default)=owns the data core (FSchema/FStore/FRowStatus/FOriginal/FJournal/
                                                //   FNextSeq/FAutoInc*) (normal instance/original). False=clone (shares by reference).
    FClones: TList<TCustomMemoryDataSet>;          // Filled only by the original: list of live clones (non-owning tracking). A clone always keeps it empty
                                                //   (a clone of a clone is blocked in CloneCursor).
    FMaster: TCustomMemoryDataSet;                 // Clone → original back reference (nil=original or an invalidated clone). Used by NotifyClones/Destroy.
    FNotifying: Boolean;                       // Guard against NotifyClones reentry (blocks infinite loops while propagating edits between original and clones)

    // ThreadSafe mode: a single lock serializing the data manipulation API. Created and owned by the data core owner
    //   (original); a clone shares the reference in AttachSharedData and returns to its own creation in DetachSharedData
    //   (no double free: same discipline as the FOwnsData branch). A Windows CS allows reentry on the same thread, so it
    //   is safe (nested) when RebuildView locks again inside an already locked API such as InternalPost.
    FDataLock: TCriticalSection;
    FThreadSafe: Boolean;                      // Locally stored value: valid only for the original. Clones route through FMaster in GetThreadSafe/SetThreadSafe.

    // Position of a raw row in the current view (-1 = not in the view)
    function  FindVisible(ARawRowIdx: Int64): Integer;
    // Raw index of the row the screen stands on (-1 = none). Warning: when the view empties, the buffer still holds the previously shown row.
    function  ActiveRawRow: Int64;
    // View order of two raw rows: by sort key, then by insertion order
    function  CompareRowOrder(ALeftRow, ARightRow: Integer): Integer;
    // Where a raw row would stand in the view (binary search): its position if it is in the view
    function  VisiblePlaceOf(ARawRowIdx: Integer): Integer;
    // Puts one inserted or modified row in its proper place in the view (AOldPlace is where it was, -1 for a new row)
    procedure PlaceRow(ARawRowIdx, AOldPlace: Integer);
    { Puts the columns of fkInternalCalc fields at the end of FSchema: creates them if missing, moves them if in the middle. True if changed }
    function  PlaceInternalCalcFields: Boolean;
    procedure FieldDefsOfSchema;
    { One row modified or received: if closed, leave it empty so it is computed on open }
    procedure RecalcInternalRow(ARawRowIdx: Integer);
    procedure StoreInternalCalc(AFieldIdx: Integer; const AValue: Variant);
    function  SchemaOfField(AField: TField): TMemoryFieldDef;
    { Unique index: definitions and values belong to the original holding the data. Modifying through a clone is still blocked by the original's index }
    function  UniqueHost: TCustomMemoryDataSet;
    { Reads again if the definitions or rows changed. False if there is no unique index }
    function  ReadyUniqueGuards: Boolean;
    { Raises if the rows that exist now collide with each other }
    procedure CheckUniqueRows;
    { Checks that inserting (AOldRow = nil) or modifying this row does not collide. Raises if it does }
    procedure CheckUnique(const ARow, AOldRow: TMemoryRow);
    { Reports one write just made to the storage }
    procedure NoteUnique(const ARow, AOldRow: TMemoryRow);
    procedure ReleaseUnique(ARawRowIdx: Integer);
    { Appends one row being loaded. On collision, withdraws those appended from AFirstRow and raises }
    procedure AppendLoadedRow(const ARow: TMemoryRow; AFirstRow: Integer);
    procedure CheckCopySource(ASource: TDataSet);
    { Shows all rows, does AWork with controls disabled, and returns to the position viewed. The source position is left as is too }
    procedure CopyRowsWork(ASource: TDataSet; const AWork: TProc);
    // Marks a row deleted according to the tracking state: shared by InternalDelete and RevertCurrentRecord
    procedure MarkRowDeleted(ARawRowIdx: Integer);
    // Makes the next number larger than the auto-increment value in the row, so a number given is not given again
    procedure AdvanceAutoIncPast(const ARow: TMemoryRow);
    procedure AdvanceAutoIncPastValue(AValue: Int64);
    function  FindFieldIndex(const AName: string): Integer;
    // TField → schema index. Field.Index (position in the Fields collection) disagrees with schema order for persistent
    //   field order or partial additions, so the physical record number (FieldNo-1) is used first, else by name.
    function  SchemaFieldIndex(AField: TField): Integer;
    // Decides whether it is a real change to reflect in the delta. A row that is susDeleted with no original snapshot is an
    //   insert→delete (inserted and deleted within one session) phantom, so it is excluded from delta and counts.
    function  IsCountedChange(ARawRowIdx: Integer): Boolean;
    // Compares a row cell (ACell) with a bound value (ABound): type class branches and the NULL-lowest rule are the same as
    //   ExtractSortCell/CompareSortCells (only for Range bound tests, applied to row-value instead of row-row).
    function  CompareCellToValue(AFieldIdx: Integer; const ACell, ABound: Variant; ACaseInsensitive: Boolean): Integer;
    // Stage 1 of the Schwartzian transform of ApplySort: pre-extracts one cell (AStore/ARawRowIdx/AFieldIdx) into a
    //   TSortCell in O(1) (uses the typed Store getters directly, no Variant). The NULL-lowest rule is kept the same as
    //   CompareCellToValue.
    function  ExtractSortCell(AStore: TColumnStore; ARawRowIdx: Integer; ATypeClass: TTypeClass; AFieldIdx: Integer): TSortCell;
    // Stage 2 of the Schwartzian transform of ApplySort: compares two cells pre-extracted by ExtractSortCell.
    //   Uses only typed fields without Variant reconversion (reduces cost per comparison in the O(n log n) phase).
    function  CompareSortCells(const AL, AR: TSortCell; ATypeClass: TTypeClass; ACaseInsensitive: Boolean): Integer;
    // Compares the row tuple and the bound tuple lexicographically in FSortKeys order (TClientDataSet standard).
    //   If a bound element is Null/Empty or the bound array is shorter than that position (prefix bound), the comparison
    //   stops there and returns 0 (match).
    function  CompareTupleToBoundary(ARawRowIdx: Integer; const ABoundary: TArray<Variant>): Integer;
    function  ParseIndexFieldNames(const AText: string): TArray<TDataSetSortKey>;
    // Converts a named index definition (ADef) → FSortKeys. Fields is split by ';' and the direction and case options of
    //   each field are decided by ADef.Options (global ixDescending/ixCaseInsensitive) + DescFields/CaseInsFields
    //   (individual ';'-separated field name lists): a (definition-based) path separate from ParseIndexFieldNames
    //   (syntax-based).
    function  BuildSortKeysFromIndexDef(ADef: TIndexDef): TArray<TDataSetSortKey>;
    function  GetSortAscending: Boolean;
    function  GetSortField: string;
    procedure SetIndexFieldNames(const AValue: string);
    // IndexName (switching the named index) setter: mutually exclusive with SetIndexFieldNames (each resets the other to '').
    procedure SetIndexName(const AValue: string);
    // Common post-processing after FSortKeys is settled (Range reset+RebuildView+resync if Active), shared by
    //   SetIndexFieldNames/SetIndexName.
    procedure ApplySortKeysChange(const ASortKeys: TArray<TDataSetSortKey>);
    // Prepares the key values once before traversing Locate/Lookup candidate rows (hoists case folding and BCD parsing
    //   out of the loop).
    function  PrepareLocateKeys(const AKeyFieldIdx: TArray<Integer>; const AKeyValues: TArray<Variant>; AOptions: TLocateOptions): TArray<TPreparedKey>;
    // Judges one candidate row with keys prepared by PrepareLocateKeys: keeps the same type class branches as MatchKeyAtRow
    //   (old) (string CIS/partial key, BCD numeric equality, default VarCompareValue).
    function  MatchKeyAtRowPrepared(ARawRowIdx: Integer; const AKeyFieldIdx: TArray<Integer>; const APrepared: TArray<TPreparedKey>; AOptions: TLocateOptions): Boolean;
    // Converts a field name list string (separated by ','/';') into an array of schema field indexes. Shared by
    //   Locate/Lookup. A nonexistent field name raises EDatabaseError at once (an explicit exception instead of silent
    //   failure).
    function  ResolveFieldIndexList(const AFieldNames: string): TArray<Integer>;
    // Unpacks a KeyValues Variant (array or single value) into a Variant array. Shared by Locate/Lookup.
    function  UnpackVariantValues(const AValues: Variant): TArray<Variant>;
    procedure RebuildVisibleAfterAppend(ARawRowIdx: Integer);
    procedure ApplyFilter;
    { a TFilterExpr (the type is the implementation's) }
    function CreateFilterExpr(const AText: string): TObject;
    procedure ApplySort;
    procedure SortRows(ARows: TList<Integer>);
    procedure WriteSnapshot(AStream: TStream; AIncludeDelta: Boolean; ARows: TSaveRows);
    // Fields with no value put in (CFlagUnset). APlaces: where written and the row
    procedure WriteUnset(AStream: TStream; const APlaces: TArray<TPair<Integer, Integer>>; AFieldCount: Integer);
    procedure ReadUnset(AStream: TStream);
    procedure WriteHeader(AStream: TStream; AFlags: Byte; AFieldCount: Integer);
    procedure WriteDelta(AStream: TStream);
    { So a bad size does not use up all memory: raises if larger than what is left in the stream }
    function  ReadBytes(AStream: TStream): TBytes;
    class function BytesLeft(AStream: TStream): Int64; static;
    procedure PostponeIndex(const AIndexName, AFieldNames: string);
    procedure ResolvePostponedIndex;
    procedure SetIndexDefs(const AValue: TIndexDefs);
    function  IsIndexDefsStored: Boolean;
    procedure SetDetailFields(const AValue: string);
    // Search by key
    procedure ScrollToVisible(AVisibleIdx: Integer);
    procedure StartKey(AKind: TKeyBufferKind; AClear: Boolean);
    procedure ClearKey(AKind: TKeyBufferKind);
    procedure ForgetKeys;
    { Values given: in index order, up to the last one given. Unless AllowEmpty, there must be at least one }
    function  KeyValuesOf(AKind: TKeyBufferKind; AAllowEmpty: Boolean): TArray<Variant>;
    { Also put in the buffer that receives bound values: EditRangeStart/EditRangeEnd start there }
    procedure KeepBoundary(AKind: TKeyBufferKind; const AValues: TArray<Variant>);
    procedure EndKeyState;
    function  GetKeyFieldCount: Integer;
    procedure SetKeyFieldCount(AValue: Integer);
    function  GetKeyExclusive: Boolean;
    procedure SetKeyExclusive(AValue: Boolean);
    procedure CutToRange;
    { Whether it is a time the storage row may be read as is: not when reading the edit buffer, search values or original values }
    function  ReadsStoredRow: Boolean;
    { Value of a field before it changed: the row at the time change logging started }
    function  OriginalCell(AFieldIdx: Integer): Variant;
    function  GetIndexFieldCount: Integer;
    function  GetIndexField(AIndex: Integer): TField;
    function  GetGroupingLevel: Integer;
    { Whether the leading keys of the field name list are the same }
    function  SameGroup(ALeftRow, ARightRow, ALevel: Integer): Boolean;
    procedure CheckKeyIndex;
    procedure StoreKeyValue(AFieldIdx: Integer; const AValue: Variant);
    procedure TakeKey(const AValues: TArray<Variant>);
    function  CurrentKey: TArray<Variant>;
    function  CompareRowToKey(ARawRowIdx: Integer; const AKey: TArray<Variant>): Integer;
    // Position of the first row in sort order equal to the key or after it (after the key if AAfter). The view's row count if none
    function  KeyPlace(const AKey: TArray<Variant>; AAfter: Boolean): Integer;
    // Raw rows to save: in sort order if sorting is on
    function  RowsToSave(ARows: TSaveRows): TArray<Integer>;
    // Raises if changes to send to the server remain, so that a read that replaces everything does not silently discard them
    procedure ResetVisible;
    // Looks up each MasterFields name (semicolon separated) in the detail schema (FSchema) and converts to an index array.
    //   Raises at once if a name is not in the detail schema (nonexistent fields are not silently ignored).
    function  ResolveMasterFieldIdx(const AFieldNames: string): TArray<Integer>;
    { When DetailFields is empty: the names matching the master's fields, otherwise the leading fields of the index (Delphi) }
    function  LinkedDetailFields(const AMasterFields: string): string;
    // Decides whether one raw row matches FMasterValues while the master filter is active (AND; NULL does not match).
    function  RowMatchesMaster(ARawRowIdx: Integer): Boolean;
    // Master filter stage of the RebuildView pipeline: same pattern as ApplyFilter (cuts FVisible to matching rows).
    procedure ApplyMasterFilter;
    // FMasterLink.OnMasterChange: called when the master is activated, moved or a field value changes. Captures the
    //   master's current field values, turns the master filter on and reapplies at once with RebuildView.
    procedure MasterChanged(Sender: TObject);
    // FMasterLink.OnMasterDisable: called when the master is inactive or fields are unresolved. Turns the master filter off and restores all rows.
    procedure MasterDisabled(Sender: TObject);
    function  GetMasterSource: TDataSource;
    procedure SetMasterSource(const AValue: TDataSource);
    function  GetMasterFields: string;
    procedure SetMasterFields(const AValue: string);
    // Decides whether the row tuple (in FSortKeys order) is within the FRangeStart/FRangeEnd bounds (inclusive) by
    //   lexicographic tuple comparison (same semantics as the TClientDataSet SetRange standard).
    function  RowInRange(ARawRowIdx: Integer): Boolean;
    // Turns FRangeActive:=True, reapplies at once with RebuildView and moves the cursor to First.
    //   Shared by SetRange/EditRangeStart/EditRangeEnd: raises if there are no FSortKeys.
    procedure ApplyRangeAndRefresh;
    procedure SnapshotOriginalIfFirst(ARawRowIdx: Integer);
    function  MakeDefaultRow: TMemoryRow;
    procedure SetLogChanges(AValue: Boolean);
    procedure SetStatusFilter(AValue: TRowUpdateStatusSet);
    function  GetSavePoint: Int64;
    procedure SetSavePoint(AValue: Int64);
    procedure SetUpdateDataSet(AValue: TCustomMemoryDataSet);
    function  SameCell(AField: Integer; const ALeft, ARight: Variant): Boolean;
    function  KeyTextOf(AGuard: TObject; const ARow: TMemoryRow): string;   // Key used in error text (AGuard is TUniqueGuard)
    // Reverts one journal entry (shared by Undo/SavePoint: Task 5).
    procedure RollbackEntry(const AEntry: TChangeEntry);
    // Fills sequence numbers into ftAutoInc Null cells of rows added by Insert Post/AppendRow (explicit values are kept).
    procedure ApplyAutoInc(var ARow: TMemoryRow);
    // After loading, finds the maximum loaded value of the ftAutoInc columns and advances the next number.
    //   Shared by LoadFromDataSet and LoadFromStream (v2/v3): corrects so source values do not get ahead of the counter.
    procedure AdvanceAutoIncFromLoadedRows;
    // Records one cell to the SCMD v4 wire (present byte + payload per type class).
    //   Shared by the Save body and the original snapshot save.
    procedure WriteCell(AStream: TStream; AFieldIdx: Integer; const AValue: Variant); overload;
    // Store-direct overload: records the same bytes straight from typed getters without creating a boundary Variant
    //   (wire format never changes: byte-for-byte the same output as the Variant overload). Used by the SaveToStream body.
    procedure WriteCell(AStream: TStream; AStore: TColumnStore; ARowIdx, AFieldIdx: Integer); overload;
    // Reads and restores one cell. AVer branches between v2/v3 (backward compatibility) paths
    //   (v2 BLOB=Null, v2/v3 Currency=Double label). Symmetric to Save: shared by the loader.
    procedure ReadCell(AStream: TStream; AFieldIdx: Integer; AVer: Integer; out AValue: Variant); overload;
    // Store-direct overload: writes the read value with a typed Set without going through Variant (the sequence of bytes
    //   read is exactly the same as the Variant overload, only the destination differs). Used by the LoadFromStream body.
    procedure ReadCell(AStream: TStream; AStore: TColumnStore; ARowIdx, AFieldIdx: Integer; AVer: Integer); overload;
    // Records one XML cell as <f name=".." [null="1"]>text</f>. Only for SaveToXMLStream.
    //   A tcDataSet (nested) cell records the child recursively with AppendXmlDatasetBody in the form
    //   <f name="..">&lt;dataset&gt;recursion&lt;/dataset&gt;</f>.
    procedure AppendXmlCell(ASb: TStringBuilder; AFieldIdx: Integer; const AValue: Variant);
    // Cell value (non-null) → text. Shared by AppendXmlCell/AppendCsvCell (single source of value→string conversion).
    //   Numbers use TFormatSettings.Invariant for locale-independent round trips.
    function  CellToText(AFieldIdx: Integer; const AValue: Variant): string;
    // Appends one CSV cell to the stream buffer (the caller handles the comma separator). NULL=empty field (unquoted),
    //   an empty string="" (forced quoting), so the LoadFromCSV parser can restore it.
    procedure AppendCsvCell(ASb: TStringBuilder; AFieldIdx: Integer; const AValue: Variant);
    // Scalar aggregate computation over one given set of raw rows (ARawIndices): the single source shared by Aggregate()
    //   (all of FVisible) and RecalcAggregates (group-split subsets) (no duplicated logic). The tcBcd rule is the same
    //   as Aggregate() (BcdCompare/Invariant).
    { Aggregation: before and after one row is modified, subtract and add only that row }
    function  CreateTotals(AItem: TAggregateItem): TObject;
    procedure CountRow(ARawRowIdx, ADirection: Integer);
    { Called before modifying a row. The mark to return to EndRowChange }
    function  BeginRowChange(ARawRowIdx: Integer): Int64;
    { After modification: if counted again from the beginning meanwhile (the view was rebuilt), there is nothing to do }
    procedure EndRowChange(ARawRowIdx: Integer; AMark: Int64);
    procedure CountAll(AItems: TAggregates; ARaiseOnLevelExceeded: Boolean);
    procedure SyncFieldTotals;
    procedure DoAggregatesUpdated;
    function  GetActiveAggs(AIndex: Integer): TList;
    { The row the screen or handler is looking at: the row being computed while computing, the row being filtered while filtering. -1 = none }
    function  ShownRow: Integer;
    // AggregatesActive setter: on switching to True, RecalcAggregates at once (finds field/GroupingLevel errors early);
    //   on switching to False, empties all item caches so Value becomes Null.
    procedure SetAggregatesActive(AValue: Boolean);
    // Aggregates collection setter: required for the form file streaming (TWriter.WriteProperty).
    //   TWriter uses the presence of a setter as the gate for streaming tkClass published properties
    //   (skipped without a setter): same pattern as Schema.
    procedure SetAggregates(const AValue: TAggregates);
    function  GetThreadSafe: Boolean;
    procedure SetThreadSafe(AValue: Boolean);
    function  GetStringStorage: TStringStorage;
    procedure SetStringStorage(AValue: TStringStorage);
    // Serialization guard of the data manipulation API: a no-op with one branch if ThreadSafe=False (almost no overhead).
    //   Always call in pairs with try/finally (caller contract: guarantees UnlockData on exceptions).
    procedure LockData; inline;
    procedure UnlockData; inline;
    // Solves F2 (diverging clone counters): a clone (FOwnsData=False & Assigned(FMaster)) increments and returns the
    //   original's counters, so journal Seq and autoinc numbering do not collide in cross edits of original and clones.
    function  NextSeqValue: Int64;
    function  NextAutoIncValue: Int64;
    function  IsAggregatesStored: Boolean;
  protected
    /// <summary>Changes the list of field display names (Korean). Applied at once if open.</summary>
    procedure SetFieldLabels(AValue: TStrings);
    /// <summary>When the display name list changed: applied at once if open.</summary>
    procedure FieldLabelsChanged(ASender: TObject);
    /// <summary>Applies the display names after opening, before the AfterOpen handler.</summary>
    procedure DoAfterOpen; override;
    /// <summary>
    ///   Field display names: <c>field name=Korean name</c> per line. On open they are moved to each field's
    ///   <c>DisplayLabel</c>, so grid headers, labels and generated screens use the Korean names.
    /// </summary>
    /// <remarks>
    ///   Warning: the dataset holds it so it survives without persistent fields: dynamic fields are recreated at every
    ///   open and lose <c>DisplayLabel</c>. Fields not in the list are not touched (a DisplayLabel written directly on a
    ///   persistent field stays).
    /// </remarks>
    property FieldLabels: TStrings read FFieldLabels write SetFieldLabels;
    /// <summary>Turns tracking on or off only, leaving the change history as is.</summary>
    /// <remarks>
    ///   Warning: <c>LogChanges := False</c> commits the changes at that moment as the new baseline (unapplied
    ///   changes disappear). Where "only this work should not count as a change", such as fetching more rows from a server
    ///   and appending them, use this.
    /// </remarks>
    /// <param name="AValue">Whether to track.</param>
    procedure SetLogChangesKeepingLog(AValue: Boolean);
    /// <summary>Whether the data storage may be emptied: true only if it owns the storage and no clone shares it.</summary>
    /// <remarks><see cref="Clear"/> raises otherwise. Derived classes that empty the storage on close ask first.</remarks>
    function  CanClearStore: Boolean;
    // Whether changes to send to the server remain: always False for data that is only in memory
    function  HasUnsentChanges: Boolean; virtual;
    // Whether the index name can be resolved with the current field setup. If not, it is resolved on open
    function  CanResolveIndex: Boolean; virtual;
    // Raises if there are changes not sent to the server: before replacing all rows
    procedure CheckNoUnsentChanges;
    { IRowBatch: reverts with the change log (journal). A dataset with tracking off turns it on for that time only.
      Warning: a derived class that overrides DoImmediateFlush to write elsewhere must override these too, so that place is reverted with it. }
    function  RowBatchError: string; virtual;
    function  RowBatchStores: Boolean; virtual;
    procedure BeginRowBatch; virtual;
    procedure CheckRowBatch; virtual;
    procedure CommitRowBatch; virtual;
    procedure RollbackRowBatch; virtual;
    // Raises if several rows are being modified: before anything that discards row numbers or the change log
    procedure CheckNoRowBatch;
    // Rows were emptied meanwhile, so it cannot be reverted by the journal
    property  RowBatchLost: Boolean read FRowBatchLost;
    // Row count including hidden rows and rows marked deleted
    function  StoredRowCount: Integer;
    // EmptyTable and DeleteTable of a memory table. Warning: not published here: calling them on TQuery or TTable
    //   easily looks like it deletes the server's rows.
    procedure InternalEmptyTable;
    procedure InternalDeleteTable;
    { Calculated fields: asked by TCalcRowsDataSet }
    function  FilteredRow: Int64; override;
    function  RowOfRecNo(ARecNo: Integer): Int64; override;
    function  ShowsNoRow: Boolean; override;
    function  EditsRow: Boolean; override;
    function  MakeCalcExpressions: TCalcExpressions; override;
    function  InternalCalcCount: Integer; override;
    function  InternalCalcField(AIndex: Integer): TField; override;
    function  EditedInternalCalc: TArray<Variant>; override;
    function  SameInternalCalc(AIndex: Integer; const ALeft, ARight: Variant): Boolean; override;
    function  WantsInternalCalc(ARow: Int64; AOnlyBlank: Boolean): Boolean; override;
    { Number of columns that can go to the server: the columns of fkInternalCalc fields are after them. Only this many go into changes (delta) }
    function  SentFieldCount: Integer;
    { Current position of the column that was at position APlace first in the field setup }
    function  LoadedFieldIndex(APlace: Integer): Integer;
    function  GetRecord(Buffer: TRecBuf; GetMode: TGetMode; DoCheck: Boolean): TGetResult; override;
    function  GetRecordSize: Word; override;
    function  GetRecordCount: Integer; override;
    function  IsCursorOpen: Boolean; override;
    procedure InternalOpen; override;
    procedure InternalClose; override;
    procedure InternalInitFieldDefs; override;
    /// <summary>
    ///   Warning: the AppendRecord/InsertRecord path (TDataSet.AddRecord) does not go through InternalInsert, so the edit
    ///   buffer is not prepared, and the default InternalAddRecord is empty: left as is, the values are silently discarded
    ///   and there are 0 rows. The edit buffer is prepared at the new row notification (dsInsert on both paths), and
    ///   InternalAddRecord inserts with InternalPost.
    /// </summary>
    procedure DoOnNewRecord; override;
    procedure InternalAddRecord(Buffer: TRecBuf; Append: Boolean); override;
    /// <summary>
    ///   Fits the schema type and size into the shape to put in TFieldDef (ftString→ftWideString etc.). Used by both
    ///   InternalInitFieldDefs and the design-time definition (Schema collection) of TMemoryDataSet.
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
    // Nested DataSource standard (TDataSet.GetDataSource): returns the master side DataSource so that circular
    //   master-detail link detection (TDataSource.IsLinkedTo) recognizes this detail as part of the chain.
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

    // Central rebuild of the display mapping: (1) ResetVisible (2) ApplyFilter (3) ApplySort. Resync+First if Active is up to the caller.
    procedure RebuildView;

    // Records the fields of the row where no value was put in. Removes the record if none is empty
    procedure KeepUnset(ARawRowIdx: Integer; const AUnset: TArray<Boolean>; const ARow: TMemoryRow);

    // Adds one entry to the change journal (only for Undo/SavePoint, consumed by Task 5). No-op if LogChanges=False.
    procedure JournalAppend(AKind: TRowChangeKind; ARawRowIdx: Integer; APrevStatus: TRowUpdateStatus; const ABefore: TMemoryRow);

    /// <summary>
    ///   Write-through hook the engine calls **right before** changing a row (no-op by default).
    ///   A descendant (TQuery immediate mode) overrides it to fire the corresponding SQL (INSERT/UPDATE/DELETE)
    ///   at once. An exception propagates as is, stopping InternalPost/InternalDelete, and the engine state stays
    ///   as before the change (in dsEdit/dsInsert FEditRow stays alive, so the editing state is preserved):
    ///   i.e. "applied to memory only after the DB succeeds".
    /// </summary>
    /// <param name="AKind">Kind of change. ckInsert / ckModify / ckDelete.</param>
    /// <param name="ARawRowIdx">Raw index of the target row. -1 for ckInsert since there is no row yet.</param>
    /// <param name="AOldRow">
    ///   Current row values before the change (ckModify/ckDelete). nil (empty array) for ckInsert, which has no original.
    /// </param>
    /// <param name="ANewRow">
    ///   New row values after the change (ckInsert/ckModify). nil (empty array) for ckDelete. Passed as var so the
    ///   hook can fill back server-generated keys (AUTO_INCREMENT etc.) (consumed by a later task).
    /// </param>
    procedure DoImmediateFlush(AKind: TRowChangeKind; ARawRowIdx: Integer;
      const AOldRow: TMemoryRow; var ANewRow: TMemoryRow); virtual;
    // Fields of the row being inserted that nobody put a value in (DoImmediateFlush looks at it)
    property UnsetInEdit: TArray<Boolean> read FEditUnset;

    /// <summary>
    ///   Field value of the current active row: FEditRow during dsEdit/dsInsert, otherwise FStore[raw].
    /// </summary>
    function GetActiveFieldValue(AFieldIdx: Integer): Variant; virtual;
    // Puts a value in the edit row and notifies the change: shared by SetFieldData and SetFieldCurrency
    procedure StoreEditValue(AField: TField; AFieldIdx: Integer; const AValue: Variant);
    function GetFieldCurrency(Field: TField; out Value: Currency): Boolean; override;
    function SetFieldCurrency(Field: TField; const Value: Currency): Boolean; override;

    // Saves the changed rows with UpdateDataSet: called by the descendant's ApplyUpdates.
    function SaveDelta(AMaxErrors: Integer): Integer;
    procedure Notification(AComponent: TComponent; Operation: TOperation); override;

    // Moves the cursor to a raw row. If it is not in the view, does not move and returns False.
    function GotoRawRow(ARawRowIdx: Integer): Boolean;

    // Raw index at the current displayed (visible) cursor position. -1 if there is no valid row, such as BOF/EOF.
    //   A descendant (TQuery.RefreshRecord) uses it to identify the target row of SetRowValues.
    function CurrentRawRowIdx: Integer;

    // For N>0 group aggregates: combines the value tuple of the first ALevel keys of the active sort (FSortKeys) into a
    //   collision-free group key string (each key's CellToText + a NULL-only marker (#0) + a key separator (#1): both
    //   are control characters that do not appear in CellToText results, so values do not collide). Shared by
    //   RecalcAggregates and TAggregateItem.GetValue (protected access from the same unit).
    function BuildGroupKey(ARawRowIdx: Integer; ALevel: Integer): string;

    // Number of current active sort keys (FSortKeys): FSortKeys is strict private, so TAggregateItem.GetValue cannot
    //   access it directly. Exposed only for the GroupingLevel level guard (range check before calling BuildGroupKey).
    function ActiveSortKeyCount: Integer;
    { What aggregate items read }
    function AggregateIsUsed(AItem: TAggregateItem): Boolean;
    function IsFieldTotals(AItems: TAggregates): Boolean;
    function AggregateValueOf(AItem: TAggregateItem): Variant;
    function AggregateTypeOf(AItem: TAggregateItem): TFieldType;
    procedure AggregateRedefined(AItem: TAggregateItem);
    function GetAggregateValue(Field: TField): Variant; override;
    procedure ResetAggField(Field: TField); override;

    // Wiring point of Aggregates (TAggregates)/AggregatesActive: called at the end of RebuildView and the 3 edit commit
    //   places (AppendRow/InternalPost/InternalDelete, the same places as the NotifyClones hook) when
    //   FAggregatesActive=True. For each item it empties the cache and recalculates the whole value or per-group values
    //   according to GroupingLevel=0/N>0, filling each TAggregateItem's cache. Also called by TAggregates.Update (when
    //   items are added or removed).
    //   For items whose GroupingLevel exceeds the number of active sort keys, by default (ARaiseOnLevelExceeded=False)
    //   it skips them with an empty cache instead of raising (converging to Null like the Value read guard): the implicit
    //   recalculation path is lenient so that everyday operations such as ClearSort, changing IndexName or switching to a
    //   shorter index are not broken by an EDatabaseError deep inside RebuildView. Only the immediate single calculation
    //   on entering SetAggregatesActive(True) calls with ARaiseOnLevelExceeded=True, to find configuration errors early
    //   (keeping the documented contract).
    procedure RecalcAggregates(ARaiseOnLevelExceeded: Boolean = False);

    /// <summary>
    ///   Replaces the given raw row directly with <c>AValues</c>. Assigns at once regardless of <c>LogChanges</c>/the
    ///   change journal and is not recorded as a change: only for refresh that updates a row by re-querying the DB (not a
    ///   delta). If <c>Active</c>, updates the display with <c>Resync([])</c>.
    /// </summary>
    /// <param name="ARawRowIdx">Raw index of the row to replace.</param>
    /// <param name="AValues">New row values. The length must equal the current schema field count or <see cref="SentFieldCount"/>.</param>
    /// <exception cref="EDatabaseError">
    ///   Raised if <c>ARawRowIdx</c> is out of range or the length of <c>AValues</c> differs from the schema field count.
    /// </exception>
    procedure SetRowValues(ARawRowIdx: Integer; const AValues: TMemoryRow);

    // Empties only the row data on Refresh, keeping field/schema bindings (does not Close).
    //   Used by a descendant (TQuery.InternalRefresh) to reload in place while active.
    procedure ClearDataKeepFields;

    // BLOB field IO: used by CreateBlobStream. Round-trips the Variant of the active row/FEditRow as bytes.
    function  GetBlobFieldBytes(AFieldIdx: Integer): TBytes;
    procedure SetBlobFieldBytes(AField: TField; AFieldIdx: Integer; const ABytes: TBytes);

    // Adding/removing individual columns: forbidden with an unapplied delta. If Active: Close→schema change→reopen
    //   (row data is kept on Close too, so it is preserved). TMemoryDataSet promotes it to public to expose it.
    //   Forbidden for a clone (FOwnsData=False) or with live clones (FClones.Count>0): prevents the schema and row shape
    //   of the shared data core from disagreeing with clones (clones share FSchema/FStore by reference).
    procedure InternalAddField(const AName: string; ADataType: TFieldType; ASize: Integer);
    procedure InternalDeleteField(const AName: string);

    // Connects the new instance (Self) created by CloneCursor to AOrigin's data core (FSchema/FStore/FRowStatus/
    //   FOriginal/FJournal/FNextSeq/FAutoInc*) by reference sharing. Releases the empty owned resources Self's Create
    //   made and assigns AOrigin's as is (shallow sharing: TList/TDictionary are the same objects, FSchema the same
    //   dynamic array reference). The view (FVisible etc.) keeps Self's own (Create already made it independently).
    //   If AReset=False, AOrigin's sort/filter/Range are also copied by value. At the end RebuildView builds the new
    //   view for the first time (safe whether open or not).
    procedure AttachSharedData(AOrigin, AView: TCustomMemoryDataSet; AReset: Boolean);
    { After the field setup is decided: a dataset that keeps its own definitions (TMemTable) aligns them. Not called when the setup is emptied }
    procedure SchemaChanged; virtual;
    { Whether it owns the data: False for a cursor that shares another dataset's }
    property OwnsData: Boolean read FOwnsData;
    function  GetData: OleVariant;
    procedure SetData(const AValue: OleVariant);
    function  GetDelta: OleVariant;
    { Builds the field setup from persistent fields (TField): excluding calculated and lookup fields }
    function  SchemaOfFields: TArray<TMemoryFieldDef>;
    { So the chosen index is not lost when changing to a new field setup: recorded before and restored after ALoad }
    procedure KeepingIndex(const ALoad: TProc);
    function  HasAllFields(const AIndexFields: string): Boolean;

    // Called for each clone when the original (AOrigin) is destroyed. Cuts the shared references and switches to its own
    //   empty owned data core (FOwnsData:=True, FMaster:=nil) so that all later access (RecordCount etc.) behaves safely
    //   like an "empty dataset" without exceptions/AVs.
    procedure DetachSharedData;

    // Called right after AppendRow/InternalPost/InternalDelete changes the data core: rebuilds the views (FVisible) of the
    //   original and all sibling clones seeing the shared data core with RebuildView to propagate the edit.
    //   The FNotifying guard blocks infinite loops from reentry (mutual notification of original↔clones).
    procedure NotifyClones;

    // Fills the JSON {"schema":[...],"rows":[...]} body into ARoot: single source shared by the nested recursion of
    //   SaveToJSONStream (top level) and SetJsonCellValue (global function, tcDataSet arm). The reason it is protected
    //   (not strict private): a global function (not a class method) of the same unit has to call it
    //   (Delphi limits strict private to the methods of that class, but protected/private are accessible throughout the
    //   same unit).
    procedure BuildJsonDatasetBody(ARoot: TJsonObject; ARows: TSaveRows = srAll);
    procedure WriteJsonSchema(ARoot: TJsonObject; AFieldCount: Integer);
    // {"schema":[...],"changes":[...]}: changed rows only
    procedure BuildJsonDelta(ARoot: TJsonObject);
    procedure ReadJsonChanges(AChanges: TJsonArray);
    // Loads a JSON {"schema":...,"rows":...} body into this instance (Self) (starting with Close+Clear): single source
    //   shared by the nested recursion of LoadFromJSONStream (top level) and ParseJsonCellValue (tcDataSet arm).
    //   Does not Open after loading (same convention as the top-level LoadFromJSONStream).
    procedure ApplyJsonDatasetBody(ARoot: TJsonObject);

    // Appends the <dataset> body (schema+rows) to ASb (without the <?xml?> prologue): single source recursively shared by
    //   SaveToXMLStream (top level) and the (nested) tcDataSet arm of AppendXmlCell (a method of the same class, but
    //   LHolder.DataSet has the static type TMemoryDataSet, so strict private gives E2361: kept protected).
    procedure AppendXmlDatasetBody(ASb: TStringBuilder; ARows: TSaveRows = srAll);
    // Loads schema+rows from an already parsed <dataset> node into this instance (Self) (starting with Close+Clear):
    //   single source shared by LoadFromXMLStream (top level) and tcDataSet cell parsing (nested, recursive).
    //   Does not Open after loading (same convention as the top-level LoadFromXMLStream).
    procedure LoadXmlDatasetNode(ADatasetNode: HXmlNode);

    /// <summary>
    ///   Current schema (array of column definitions, read-only): protected accessor only for descendants
    ///   (<c>TQuery.AppendRowsFromQueryResult</c> etc.). To read another instance's schema from outside this hierarchy
    ///   (vtab bridges such as <see cref="TSCVirtualQuery"/>), use a cracker class only in the implementation
    ///   section (the <c>TSCDataSetCracker</c> pattern): do not widen the public surface.
    /// </summary>
    property SchemaDefs: TArray<TMemoryFieldDef> read FSchema;
  public
    /// <summary>Compares the order of two bookmarks (<c>TDataSet</c> contract).</summary>
    /// <returns>Negative if Bookmark1 is first, 0 if equal, positive if it is later.</returns>
    function CompareBookmarks(Bookmark1, Bookmark2: TBookmark): Integer; override;
    /// <summary>Whether it is possible to go to the bookmark's row: False for a row deleted or hidden by filter, range or master.</summary>
    function BookmarkValid(Bookmark: TBookmark): Boolean; override;
    /// <summary>Reads the current record's field value into a buffer (<c>TDataSet</c> contract).</summary>
    /// <returns>True if the value is not NULL.</returns>
    function GetFieldData(Field: TField; var Buffer: TValueBuffer): Boolean; override;
    /// <summary>Creates a stream to read and write a BLOB/memo field (<c>TDataSet</c> contract).</summary>
    /// <returns>A stream the caller is responsible for freeing.</returns>
    function CreateBlobStream(Field: TField; Mode: TBlobStreamMode): TStream; override;
    /// <summary>Finds the first row matching the condition and moves the cursor to it.</summary>
    /// <param name="KeyFields">Search key field names (separated by <c>;</c>, several allowed).</param>
    /// <param name="KeyValues">Search key values. A single value for one field, a Variant array for several.</param>
    /// <param name="Options">Partial match and case-insensitive options.</param>
    /// <returns>True if found and moved. If not found the cursor stays.</returns>
    /// <exception cref="EDatabaseError">Raised if <c>KeyFields</c> has a field name that does not exist.</exception>
    function Locate(const KeyFields: string; const KeyValues: Variant;
      Options: TLocateOptions): Boolean; override;

    /// <summary>
    ///   Finds the first row exactly matching <c>KeyFields</c>/<c>KeyValues</c> without moving the cursor and returns the
    ///   <c>ResultFields</c> values (shares the matching logic of <see cref="Locate"/> internally but does not change
    ///   <c>RecNo</c>/the current row).
    /// </summary>
    /// <param name="KeyFields">Search key field names (separated by ','/';', several allowed).</param>
    /// <param name="KeyValues">Search key values (a single value for 1 field, a Variant array for several).</param>
    /// <param name="ResultFields">Field names to return (separated by ','/';'). The value itself for 1, VarArrayOf for several.</param>
    /// <returns>Null if no row matches. Otherwise the result field value (single) or a VarArray (several).</returns>
    /// <exception cref="EDatabaseError">Raised if KeyFields/ResultFields has a field name that does not exist.</exception>
    function Lookup(const KeyFields: string; const KeyValues: Variant;
      const ResultFields: string): Variant; override;

    /// <summary>
    ///   If ASource is a <c>TDataSet</c>, delegates to <see cref="LoadFromDataSet"/> (default options
    ///   <c>[loStructure, loData]</c>). Other source types are handled by <c>inherited</c> (TPersistent default behavior).
    /// </summary>
    /// <param name="ASource">Original to copy. A <c>TDataSet</c> descendant has its structure+data loaded as a whole.</param>
    procedure Assign(ASource: TPersistent); override;

    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Defines the column setup. All existing data is cleared.
    /// </summary>
    /// <remarks>Warning: if the dataset is open it is closed first.</remarks>
    procedure SetSchema(const ADefs: array of TMemoryFieldDef);
    /// <summary>Appends one row at the end by listing values.</summary>
    /// <param name="AValues">Values in schema order. If fewer than the field count, the rest are NULL.</param>
    /// <remarks>
    ///   Warning: this is a bulk loading path that does not go through <c>Insert</c>/<c>Post</c>, so it is not
    ///   recorded in the change history. If you need edit history, use the standard <c>TDataSet</c> edit path.
    /// </remarks>
    procedure AppendRow(const AValues: array of Variant);
    /// <summary>
    ///   Starts handling several <see cref="AppendRow"/> calls as one batch. During the batch rows are only stored, and
    ///   the view (filter, sort, range), aggregates and linked controls are updated only once at
    ///   <see cref="EndAppendBatch"/>.
    /// </summary>
    /// <remarks>
    ///   Warning: always batch when appending many rows with sorting or filtering on. Without a batch the whole
    ///   view is sorted again for every row, costing O(n² log n) for n rows.
    ///   <para>Always pair them: wrap with <c>try..finally</c>. Nesting is allowed and the view is rebuilt only at the
    ///   outermost <see cref="EndAppendBatch"/>. During the batch new rows are not yet in the view.</para>
    /// </remarks>
    procedure BeginAppendBatch;
    /// <summary>
    ///   Closes the batch opened with <see cref="BeginAppendBatch"/>. When the outermost batch closes and rows were
    ///   appended meanwhile, rebuilds the view once and notifies linked controls and clones.
    /// </summary>
    procedure EndAppendBatch;
    /// <summary>Deletes all rows. The schema remains.</summary>
    procedure Clear;

    /// <summary>
    ///   Returns the child dataset stored in the <c>ftDataSet</c> (nested) field cell of the current row (Phase 3 T2).
    ///   If the cell is still empty (Null), creates an empty child automatically, fills the cell and returns it:
    ///   the return value is never nil. A newly created child has an empty schema, so the user has to set it up with
    ///   <see cref="SetSchema"/>/<see cref="AddField"/> (v1: embedding the child schema in FieldDef is a non-goal).
    /// </summary>
    /// <remarks>
    ///   Repeated calls on the same row always return the same child instance (isolated per row). While editing
    ///   (dsEdit/dsInsert) it is filled directly into the edit buffer (FEditRow), otherwise into the committed row
    ///   (FStore): the latter, like <see cref="SetRowValues"/>, is a structural initialization that leaves no
    ///   delta/journal (changes of the child dataset itself are tracked separately by the child's own LogChanges).
    ///   <para>
    ///   Warning: access via the RTL standard <c>TDataSetField.NestedDataSet</c> is not supported in v1 (backlog):
    ///   the RTL caches the child of the first access in the <c>TField</c> and does not refresh it on later parent
    ///   scrolls, so use this method, which guarantees the up-to-date child on every row. See task-2-report.md for the
    ///   detailed grounds.
    ///   </para>
    ///   Nested schemas (datasets that have an <c>ftDataSet</c> field) block <see cref="CloneCursor"/> and naming
    ///   <c>ftDataSet</c> fields in sort/filter/index/Range/Aggregate (not comparable).
    /// </remarks>
    /// <param name="AFieldName">Name of the nested (<c>ftDataSet</c>) field.</param>
    /// <returns>Child dataset of the current row (always non-nil).</returns>
    /// <exception cref="EDatabaseError">
    ///   Raised if the field does not exist or is not of type <c>ftDataSet</c>, or there is no current active row (BOF/EOF).
    /// </exception>
    function NestedDataSet(const AFieldName: string): TMemoryDataSet;

    /// <summary>
    ///   Sorts by a specific field. Descending if AAscending=False.
    /// </summary>
    procedure SortBy(const AFieldName: string; AAscending: Boolean = True);
    /// <summary>Removes the sort and returns to the original (appended) order.</summary>
    procedure ClearSort;

    /// <summary>
    ///   Registers a named index definition in <see cref="IndexDefs"/> (equivalent to TClientDataSet <c>AddIndex</c>).
    ///   It only registers and does not apply at once: to apply, assign the name to <see cref="IndexName"/>.
    ///   <c>ixUnique</c> and <c>ixPrimary</c> block colliding values from the time of registration even without applying
    ///   (<see cref="IndexDefs"/>).
    /// </summary>
    /// <param name="AName">Index name (must be unique).</param>
    /// <param name="AFields">Sort key field name list (separated by <c>;</c>, e.g. <c>'Age;Name'</c>).</param>
    /// <param name="AOptions">
    ///   Global options. <c>ixDescending</c>/<c>ixCaseInsensitive</c> apply to all of <c>AFields</c>.
    /// </param>
    /// <param name="ADescFields">Individual field list to sort descending (separated by <c>;</c>). No default (empty string).</param>
    /// <param name="ACaseInsFields">Individual field list to ignore case (separated by <c>;</c>). No default (empty string).</param>
    /// <exception cref="EDatabaseError">Raised if <c>AName</c> is already registered or <c>AFields</c> has a field that does not exist.</exception>
    /// <exception cref="EDuplicateKey">Raised for a unique index if the existing rows already collide. It is not registered.</exception>
    procedure AddIndex(const AName, AFields: string; AOptions: TIndexOptions; const ADescFields: string = ''; const ACaseInsFields: string = '';
      AGroupingLevel: Integer = 0);

    /// <summary>
    ///   Deletes a named index definition from <see cref="IndexDefs"/>. If the one to delete is currently active
    ///   (<see cref="IndexName"/>), it is released first (sort reset) and then deleted.
    /// </summary>
    /// <param name="AName">Name of the index to delete.</param>
    /// <exception cref="EDatabaseError">Raised if <c>AName</c> is not registered.</exception>
    procedure DeleteIndex(const AName: string);
    /// <summary>Puts the names of the named indexes into AList (the previous content is cleared).</summary>
    procedure GetIndexNames(AList: TStrings);
    /// <summary>Number of fields of the current index. 0 if not sorting.</summary>
    property IndexFieldCount: Integer read GetIndexFieldCount;
    /// <summary>Field of the current index. nil if that field is not in Fields.</summary>
    property IndexFields[AIndex: Integer]: TField read GetIndexField;
    /// <summary>
    ///   Number of levels groups can be divided into: GroupingLevel of the index definition if present, otherwise the
    ///   number of index fields.
    /// </summary>
    property GroupingLevel: Integer read GetGroupingLevel;
    /// <summary>
    ///   Whether the current row is the first or last of its group (rows with the same first ALevel index fields).
    ///   [gbFirst, gbLast] if alone, [gbMiddle] in the middle. ALevel 0 is all visible rows. Empty set if there are no rows.
    /// </summary>
    function GetGroupState(ALevel: Integer): TGroupPosInds;

    /// <summary>
    ///   Initializes the start bound (compatibility placeholder). Instead of the TDataSet standard's sequential per-field
    ///   editing (assigning values to each index field in Insert mode), the platform implementation recommends specifying arrays
    ///   with <see cref="SetRange"/>, and this method only empties the start bound array (to give values, use
    ///   <see cref="EditRangeStart"/>).
    /// </summary>
    procedure SetRangeStart;

    /// <summary>
    ///   Initializes the end bound (compatibility placeholder). See <see cref="SetRangeStart"/>.
    /// </summary>
    procedure SetRangeEnd;

    /// <summary>
    ///   Sets the start bound values and activates and applies Range at once (the end bound keeps its value).
    ///   The number of values must be at most the number of sort keys set by <see cref="IndexFieldNames"/>, and missing
    ///   trailing keys are treated as unlimited (no lower bound).
    /// </summary>
    /// <param name="AValues">Start bound values (in sort key order).</param>
    /// <exception cref="EDatabaseError">Raised if <see cref="IndexFieldNames"/> is empty.</exception>
    procedure EditRangeStart(const AValues: array of const); overload;
    /// <summary>
    ///   Edits the current start bound: like SetRangeStart but starts from the values given before. Apply with ApplyRange.
    /// </summary>
    procedure EditRangeStart; overload;

    /// <summary>
    ///   Sets the end bound values and activates and applies Range at once (the start bound keeps its value).
    ///   Meaning is the same as <see cref="EditRangeStart"/>.
    /// </summary>
    /// <param name="AValues">End bound values (in sort key order).</param>
    /// <exception cref="EDatabaseError">Raised if <see cref="IndexFieldNames"/> is empty.</exception>
    procedure EditRangeEnd(const AValues: array of const); overload;
    /// <summary>
    ///   Edits the current end bound: like SetRangeEnd but starts from the values given before. Apply with ApplyRange.
    /// </summary>
    procedure EditRangeEnd; overload;

    /// <summary>
    ///   Using <see cref="IndexFieldNames"/> (sort keys) as the index, cuts the displayed rows at once by the bounds
    ///   [<c>AStartValues</c>..<c>AEndValues</c>] (inclusive) (equivalent to TClientDataSet <c>SetRange</c>). With several
    ///   sort keys the row tuple and the bound tuple are compared lexicographically: compared in order from the first key,
    ///   and the first differing key decides the order (same as the TClientDataSet standard).
    ///   If an array is shorter than the number of sort keys (prefix bound), comparison goes only up to that point and
    ///   later keys are treated as unlimited, and a Null individual element of a bound array likewise ends the comparison
    ///   there and is treated as unlimited. Moves to the first row after applying.
    ///   The direction of Descending index keys is not reflected (bounds are compared by the values themselves only). NULL
    ///   cells are always treated as the lowest value.
    /// </summary>
    /// <param name="AStartValues">Lower bound values (in sort key order, inclusive).</param>
    /// <param name="AEndValues">Upper bound values (in sort key order, inclusive).</param>
    /// <exception cref="EDatabaseError">
    ///   Raised if <see cref="IndexFieldNames"/> is not set (no sort key).
    /// </exception>
    procedure SetRange(const AStartValues, AEndValues: array of const);

    /// <summary>
    ///   Reapplies the current bounds (values set by <see cref="SetRange"/>/<see cref="EditRangeStart"/>/
    ///   <see cref="EditRangeEnd"/>) to the displayed rows. Does nothing if Range is not active. <see cref="RebuildView"/>
    ///   also calls it internally right after the sort is settled.
    /// </summary>
    /// <exception cref="EDatabaseError">
    ///   Raised if Range is active but <see cref="IndexFieldNames"/> is empty.
    /// </exception>
    procedure ApplyRange;

    /// <summary>
    ///   Deactivates Range, initializes the bounds and restores all displayed rows (filter/sort are kept).
    ///   Moves to the first row after applying.
    /// </summary>
    procedure CancelRange;
    /// <summary>Whether it is viewed as a range.</summary>
    property Ranged: Boolean read FRangeActive;

    /// <summary>
    ///   Finds and goes to the first row with the same key in the order of the current index (<see cref="IndexFieldNames"/>
    ///   or <see cref="IndexName"/>). Fast even as the row count grows (binary search).
    /// </summary>
    /// <param name="AKeyValues">Values in index field order. If only the leading part is given, only those fields are compared.</param>
    /// <returns>True if found. If not found it stays where it is.</returns>
    /// <remarks>Case is distinguished as the index specifies. <c>Null</c> finds only rows with no value.</remarks>
    /// <exception cref="EDatabaseError">Raised if there is no index or the number of values exceeds the number of index fields.</exception>
    /// <exception cref="EVariantError">A conversion exception is raised for a value that cannot be read as the field type.</exception>
    function FindKey(const AKeyValues: array of const): Boolean;
    /// <summary>Goes to the row with the same key, or if none, the first row after it in index order. If there is no such row either, goes to the last row.</summary>
    procedure FindNearest(const AKeyValues: array of const);
    /// <summary>Starts writing a new search value (<c>dsSetKey</c>). Put values in the index fields and call <see cref="GotoKey"/> or
    ///   <see cref="GotoNearest"/>.</summary>
    /// <remarks>
    ///   Putting a value in a field that is not in the index raises. If <see cref="KeyFieldCount"/> is not set, only the
    ///   fields up to those given values are compared. Unlike Delphi: Delphi searches fields not given as NULL.
    /// </remarks>
    procedure SetKey;
    /// <summary>Continues editing the search value written earlier (<c>dsSetKey</c>).</summary>
    procedure EditKey;
    /// <summary>Goes to the first row whose key equals the written value.</summary>
    /// <returns>True if found. If not found it stays where it is.</returns>
    function GotoKey: Boolean;
    /// <summary>Goes to the row whose key equals the written value, or the first row after it. With <see cref="KeyExclusive"/>, equal rows are skipped.</summary>
    procedure GotoNearest;
    /// <summary>Also commits the search value being written.</summary>
    procedure Post; override;
    /// <summary>Also reverts the search value being written.</summary>
    procedure Cancel; override;
    /// <summary>Number of leading index fields to compare. 0 means as far as values are given. <see cref="SetKey"/> resets it to 0.</summary>
    property KeyFieldCount: Integer read GetKeyFieldCount write SetKeyFieldCount;
    /// <summary>If True, <see cref="GotoNearest"/> skips rows equal to the key. <see cref="SetKey"/> resets it to False.</summary>
    property KeyExclusive: Boolean read GetKeyExclusive write SetKeyExclusive;

    /// <summary>
    ///   Serializes the current schema and data to a stream in the SCMD2 v4 binary format (based on variant rows).
    ///   Uses a formal wire format per type class; Currency is recorded as the scaled Int64 (×10000) of its internal
    ///   representation and round-trips without floating-point error. The schema numbering counter (AutoIncNext) is saved
    ///   too, so numbering continues after loading (no duplicates).
    /// </summary>
    /// <param name="AStream">Stream to write to. Writes on from the current position.</param>
    /// <param name="AIncludeDelta">
    ///   If True, saves in "briefcase" mode: records all rows, including displayed rows and rows marked deleted, with each
    ///   row's change status (TRowUpdateStatus), and appends a section of original snapshots (FOriginal) of
    ///   modified/deleted rows. Loading restores the change history (delta APIs such as ChangeCount/BuildDelta) as at save
    ///   time. If False (default), records all live rows (also rows hidden by filter or range) without the change history
    ///   (a pure data snapshot).
    /// </param>
    procedure SaveToStream(AStream: TStream; AIncludeDelta: Boolean = False); overload;
    /// <summary>Saves only the rows <c>ARows</c> designates, without change history. Nested datasets always contain all rows.</summary>
    procedure SaveToStream(AStream: TStream; ARows: TSaveRows); overload;

    /// <summary>
    ///   Reads an SCMD2 binary stream and restores schema, data and (if any) change history. The loader accepts all of
    ///   v2..v4: v2 restores BLOB cells as Null, v2/v3 restore Currency from a Double label, and v4 restores the type
    ///   class wire, delta section and autoinc counter exactly.
    /// </summary>
    /// <param name="AStream">Stream to read. Parses the header from the current position.</param>
    /// <exception cref="EDatabaseError">Raised if the signature is wrong or the version is outside the supported range.</exception>
    procedure LoadFromStream(AStream: TStream);

    /// <summary>
    ///   Delegates <see cref="SaveToStream"/> to a file. The meaning of AIncludeDelta is the same.
    /// </summary>
    /// <param name="AFile">File path to write (an existing file is overwritten).</param>
    /// <param name="AIncludeDelta">Whether to save as a briefcase (with delta). Default False.</param>
    procedure SaveToFile(const AFile: string; AIncludeDelta: Boolean = False); overload;
    /// <summary>Saves only the rows <c>ARows</c> designates to a file, without change history.</summary>
    procedure SaveToFile(const AFile: string; ARows: TSaveRows); overload;
    /// <summary>Reads an SCMD file and restores schema and data.</summary>
    /// <param name="AFileName">File path to read.</param>
    /// <remarks>The existing content is replaced. If the delta was included on save, the change history is restored too.</remarks>
    procedure LoadFromFile(const AFile: string);

    /// <summary>
    ///   Serializes the current schema and rows to an XML snapshot. By default it is all rows, including those hidden by
    ///   filter, range and master link; with <c>srVisible</c> only the visible rows. The change history (delta) is not
    ///   included: if needed, use the SCMD v4 briefcase of <see cref="SaveToStream"/>. Representation:
    ///   <c>&lt;dataset&gt;&lt;schema&gt;&lt;field name=".." type=".." size=".."/&gt;..&lt;/schema&gt;
    ///   &lt;rows&gt;&lt;row&gt;&lt;f name="..");&gt;val&lt;/f&gt;..&lt;/row&gt;..&lt;/rows&gt;&lt;/dataset&gt;</c>
    ///   (NULL cells are <c>&lt;f name=".." null="1"/&gt;</c>, BLOBs are Base64 text). Encoded as UTF-8 and written with
    ///   its own <c>TStringBuilder</c> writer.
    /// </summary>
    /// <param name="AStream">Stream to write to. Writes on from the current position.</param>
    /// <exception cref="EDatabaseError">Raised if the schema contains an unsupported field type.</exception>
    procedure SaveToXMLStream(AStream: TStream; ARows: TSaveRows = srAll);

    /// <summary>
    ///   Delegates <see cref="SaveToXMLStream"/> to a file.
    /// </summary>
    /// <param name="AFileName">File path to write (an existing file is overwritten).</param>
    procedure SaveToXML(const AFileName: string; ARows: TSaveRows = srAll);

    /// <summary>
    ///   Restores an XML snapshot made by <see cref="SaveToXMLStream"/> by parsing it with <c>System.Xml.Api</c>. It does
    ///   <c>Close</c>/<c>Clear</c> before loading and leaves it unopened after (the caller does <c>Open</c> if needed). The
    ///   delta (change history) is not included, so all restored rows are in the <c>susUnmodified</c> state.
    /// </summary>
    /// <param name="AStream">Stream to read. Reads UTF-8 text from the current position.</param>
    /// <exception cref="EDatabaseError">
    ///   Raised on XML parse failure, a root element that is not <c>&lt;dataset&gt;</c>, or an unknown field type/name
    ///   (raised at once without silent loss).
    /// </exception>
    procedure LoadFromXMLStream(AStream: TStream);

    /// <summary>
    ///   Delegates <see cref="LoadFromXMLStream"/> to a file.
    /// </summary>
    /// <param name="AFileName">File path to read.</param>
    procedure LoadFromXML(const AFileName: string);

    /// <summary>
    ///   Serializes the current schema and rows to a JSON snapshot. By default it is all rows, including those hidden by
    ///   filter, range and master link; with <c>srVisible</c> only the visible rows. The change history (delta) is not
    ///   included: if needed, use the SCMD v4 briefcase of <see cref="SaveToStream"/>. Representation:
    ///   <c>{"schema":[{"name","type","size"}...],"rows":[{"field":value,...}...]}</c>
    ///   (NULL cells are JSON <c>null</c>, BLOBs are Base64 strings). Built directly with <c>System.Json</c> (vendored
    ///   JsonDataObjects) and written as UTF-8.
    /// </summary>
    /// <param name="AStream">Stream to write to. Writes on from the current position.</param>
    /// <exception cref="EDatabaseError">Raised if the schema contains an unsupported field type.</exception>
    procedure SaveToJSONStream(AStream: TStream; ARows: TSaveRows = srAll);

    /// <summary>
    ///   Delegates <see cref="SaveToJSONStream"/> to a file.
    /// </summary>
    /// <param name="AFileName">File path to write (an existing file is overwritten).</param>
    procedure SaveToJSON(const AFileName: string; ARows: TSaveRows = srAll);

    /// <summary>
    ///   Restores a JSON snapshot made by <see cref="SaveToJSONStream"/> by parsing it with <c>System.Json</c>.
    ///   It does <c>Close</c>/<c>Clear</c> before loading and leaves it unopened after (the caller does <c>Open</c> if
    ///   needed). The delta (change history) is not included, so all restored rows are in the <c>susUnmodified</c> state.
    /// </summary>
    /// <param name="AStream">Stream to read. Reads UTF-8 text from the current position.</param>
    /// <exception cref="EDatabaseError">
    ///   Raised on JSON parse failure, a root that is not an object, or an unknown field type/name
    ///   (raised at once without silent loss).
    /// </exception>
    procedure LoadFromJSONStream(AStream: TStream);

    /// <summary>
    ///   Delegates <see cref="LoadFromJSONStream"/> to a file.
    /// </summary>
    /// <param name="AFileName">File path to read.</param>
    procedure LoadFromJSON(const AFileName: string);

    /// <summary>
    ///   Serializes the current schema and rows (all rows by default, only visible rows with <c>srVisible</c>) to an
    ///   RFC4180 CSV snapshot. The first row is the header (field names) and each later row is data (CRLF row separator,
    ///   UTF-8, no BOM). Only fields containing a comma, double quote or newline are quoted, and inner double quotes are
    ///   escaped as <c>""</c>.
    ///   <c>NULL</c> cells are written as unquoted empty fields and empty string cells as a forced quoted <c>""</c>, so
    ///   they can be told apart on load. Value conversion shares the same rules as <see cref="SaveToXMLStream"/>
    ///   (Invariant Float/Currency, ISO8601 dates, BLOB Base64, tcBcd normalized string). The change history (delta) is
    ///   not included.
    /// </summary>
    /// <param name="AStream">Stream to write to. Writes on from the current position.</param>
    /// <exception cref="EDatabaseError">Raised if the schema contains an unsupported field type.</exception>
    procedure SaveToCSVStream(AStream: TStream; ARows: TSaveRows = srAll);

    /// <summary>
    ///   Delegates <see cref="SaveToCSVStream"/> to a file.
    /// </summary>
    /// <param name="AFileName">File path to write (an existing file is overwritten).</param>
    procedure SaveToCSV(const AFileName: string; ARows: TSaveRows = srAll);

    /// <summary>
    ///   Restores an RFC4180 CSV snapshot made by (or compatible with) <see cref="SaveToCSVStream"/> by reading it with
    ///   its own state machine parser. Newlines/CRLF/escapes (<c>""</c>→<c>"</c>) inside quotes are handled exactly, and
    ///   corrupt CSV (an unterminated quoted field etc.) raises at once. The first row is read as the header (field
    ///   names); if a schema exists (<c>Length(SchemaDefs)&gt;0</c>), header names are mapped to the current field names
    ///   and only values are loaded (unknown headers are ignored, fields in the schema but not in the header are
    ///   <c>NULL</c>): the schema itself is kept and only the existing row data is emptied. Without an existing schema (an
    ///   empty dataset), every header column is created automatically as <c>ftWideString(Size=255)</c>. A cell that is a
    ///   completely empty field (not quoted) is <c>NULL</c>; others (including a quoted empty string) are restored by
    ///   per-type-class text parsing the same as <see cref="SaveToXMLStream"/>. Being snapshot only, no delta (change
    ///   history) is carried: all restored rows are <c>susUnmodified</c>. If <c>Active</c> before loading it does
    ///   <c>Close</c>, and leaves it unopened after loading (the caller does <c>Open</c> if needed).
    /// </summary>
    /// <param name="AStream">Stream to read. Reads UTF-8 text from the current position (BOM allowed and skipped).</param>
    /// <exception cref="EDatabaseError">
    ///   Raised if the CSV has no header row, the structure is corrupt such as an unterminated quoted field, or a field
    ///   type/text does not fit the parsing rules.
    /// </exception>
    procedure LoadFromCSVStream(AStream: TStream);

    /// <summary>
    ///   Delegates <see cref="LoadFromCSVStream"/> to a file.
    /// </summary>
    /// <param name="AFileName">File path to read.</param>
    procedure LoadFromCSV(const AFileName: string);

    /// <summary>
    ///   Loads structure and data into the target from any <c>TDataSet</c> (other TMemoryDataSet/TQuery, datasets on a
    ///   DB connection, any polymorphic source). If ASource is not open yet it is <c>Open</c>ed first.
    ///
    ///   With <c>loStructure</c> on (default) the target schema is created anew from the source field setup
    ///   (when used with <c>loAppend</c> the target schema must already have the same count as the source, otherwise
    ///   it raises: name-based partial mapping is not supported). With <c>loStructure</c> off the target's existing
    ///   schema is used as is and source fields are mapped by name (names not in the target schema are ignored, fields
    ///   in the target schema but not in the source are filled with Null).
    ///
    ///   With <c>loAppend</c> off (default) all existing rows of the target are emptied before loading. With it on,
    ///   source rows are appended after the existing rows.
    ///
    ///   A source field type that Data.MemoryDataSet does not support raises by default: with <c>loSkipUnsupported</c>
    ///   that field is silently skipped.
    ///
    ///   Change tracking: an appending read leaves pending changes as they are and the appended rows become rows that
    ///   already existed (<c>ChangeCount</c> unchanged). For rows to be sent to the server give <c>loAsInserted</c>.
    ///   A read that replaces everything makes the new data the baseline and empties the change log: for a dataset with
    ///   changes still to be sent to the server (a <c>TQuery</c> with <c>CachedUpdates</c> on) it raises instead of
    ///   emptying.
    ///
    ///   The source cursor's bookmark is restored to its original position after traversal (skipped if the bookmark is
    ///   no longer valid). If the target is <c>Active</c>, the display mapping is rebuilt after loading and it moves to
    ///   the first row.
    /// </summary>
    /// <param name="ASource">Source dataset to read structure/data from. <c>nil</c> raises.</param>
    /// <param name="AOptions">How to load (see <see cref="TLoadOption"/>). Default <c>[loStructure, loData]</c>.</param>
    /// <exception cref="EDatabaseError">
    ///   Raised if ASource is <c>nil</c> or itself (Self), if <c>loAppend</c> and <c>loStructure</c> are given together
    ///   but the schema field count differs from the source, or if an unsupported field type is met without
    ///   <c>loSkipUnsupported</c>.
    /// </exception>
    procedure LoadFromDataSet(ASource: TDataSet; AOptions: TLoadOptions = [loStructure, loData]);

    /// <summary>Inserts all rows of <c>ASource</c> as new rows. Same as if a user had typed them in.</summary>
    /// <remarks>
    ///   Unlike <c>LoadFromDataSet</c> it goes through <c>Append</c> and <c>Post</c>: events fire, default values and
    ///   auto-increment numbers are filled, unique indexes block, and they are left in the change log as inserted rows.
    ///   With a <c>TQuery</c> they also go into the server.
    ///   Only rows visible in the source are fetched (follows filter and range). Both the source and this dataset return
    ///   to the record they stood on. If an exception happens midway, the rows inserted so far remain.
    ///   It raises if a value does not fit as is (long text, numbers that overflow or get truncated).
    /// </remarks>
    /// <param name="ASource">Dataset to read rows from. Opened if closed.</param>
    /// <param name="AFieldNames">
    ///   Fields to carry over (separated by <c>;</c>). If names differ, <c>'TargetField=SourceField'</c>. If empty, the
    ///   data fields present on both sides: excluding the receiving side's read-only and auto-increment fields and nested
    ///   datasets.
    /// </param>
    /// <returns>Number of rows inserted.</returns>
    function AppendRowsFrom(ASource: TDataSet; const AFieldNames: string = ''): Integer;
    /// <summary>Updates rows with the same key with the values of <c>ASource</c>, and inserts as a new row if there is none.</summary>
    /// <remarks>
    ///   Goes through <c>Edit</c>, <c>Append</c> and <c>Post</c> (<see cref="AppendRowsFrom"/>). Rows whose values are all
    ///   the same are not touched and are not left in the change log. Rows hidden by a filter etc. are also found and
    ///   updated. Rows not in the source are left as is.
    ///   If either side has two or more rows with the same key, it cannot tell which, so it raises before changing
    ///   anything. A source row with NULL in the key is regarded as having no matching row.
    /// </remarks>
    /// <param name="ASource">Dataset to read rows from. Opened if closed.</param>
    /// <param name="AKeyFields">Fields to match rows by (separated by <c>;</c>, <c>'TargetField=SourceField'</c> allowed).</param>
    /// <param name="AFieldNames">Fields to carry over. Same as <see cref="AppendRowsFrom"/>.</param>
    /// <param name="AAppendMissing">Whether to insert as a new row when there is no row with the same key. If False it is passed over.</param>
    /// <returns>Number of rows updated or inserted.</returns>
    function UpdateRowsFrom(ASource: TDataSet; const AKeyFields: string; const AFieldNames: string = '';
      AAppendMissing: Boolean = True): Integer;

    /// <summary>
    ///   Fits the allocated length of the physical vectors of all columns (+NULL bitmaps) exactly to the current row count
    ///   (the physical storage <c>RowCount</c>, not <c>RecordCount</c>: including rows marked deleted), reclaiming the
    ///   excess capacity left by the geometric growth (×2) of <see cref="TColumnStore"/>.
    ///   <see cref="LoadFromStream"/>/<see cref="LoadFromXMLStream"/>/<see cref="LoadFromJSONStream"/>/
    ///   <see cref="LoadFromCSVStream"/>/<see cref="LoadFromDataSet"/> call this method automatically when loading
    ///   completes: right after bulk loading by repeating <c>Append</c>/<see cref="AppendRow"/> (a path that does not go
    ///   through stream loading), calling it manually is recommended. Adding rows later resumes geometric growth from that
    ///   point (harmless: only the trim effect disappears, data and semantics are not affected).
    /// </summary>
    procedure TrimExcess;

    /// <summary>
    ///   Computes a scalar aggregate over the current displayed (visible) row set (reflects filter/Range, equivalent to
    ///   the TClientDataSet <c>Aggregate</c> family). <c>akSum</c>/<c>akAvg</c>/<c>akMin</c>/<c>akMax</c> use only values
    ///   excluding NULL cells, <c>akCount</c> returns the non-null count and <c>akCountAll</c> the number of displayed
    ///   rows regardless of NULL. <c>akSum</c> returns <c>Int64</c> for integer fields, <c>Currency</c> for Currency
    ///   fields (decimal if it does not fit), and <c>Double</c> for other numeric fields. <c>akAvg</c> of amount and
    ///   decimal fields is also decimal (tests expect exact sums for integer fields, so floating-point rounding errors are
    ///   avoided). <c>akMin</c>/<c>akMax</c> preserve the original Variant type.
    /// </summary>
    /// <param name="AKind">Kind of aggregate to compute.</param>
    /// <param name="AFieldName">Name of the field to aggregate (case-insensitive).</param>
    /// <returns>
    ///   Aggregate result. <c>Null</c> if there is no non-null target row (except <c>akCount</c>/<c>akCountAll</c>).
    /// </returns>
    /// <exception cref="EDatabaseError">Raised if <c>AFieldName</c> is not in the current schema.</exception>
    function Aggregate(AKind: TAggregateKind; const AFieldName: string): Variant;

    /// <summary>
    ///   Collection of maintained (automatically recalculated) aggregate items: while <see cref="AggregatesActive"/> is
    ///   True, all items are recalculated automatically at the end of <see cref="RebuildView"/> and at every edit commit
    ///   (Insert/Edit Post, Delete). The collection itself is owned by the view (cursor): a clone made with
    ///   <see cref="CloneCursor"/> starts with an empty collection independent of the original (same policy as
    ///   <see cref="IndexDefs"/>).
    /// </summary>
    property Aggregates: TAggregates read FAggregates write SetAggregates stored IsAggregatesStored;

    /// <summary>
    ///   Master switch for maintained aggregates (default False). Turning it True recalculates all
    ///   <see cref="Aggregates"/> items at once (<c>EDatabaseError</c> at this point for a missing field or an exceeded
    ///   GroupingLevel), then keeps recalculating at every edit/view rebuild. Turning it False stops recalculation and all
    ///   items' <c>Value</c> becomes <c>Null</c> (cache invalidated).
    /// </summary>
    property AggregatesActive: Boolean read FAggregatesActive write SetAggregatesActive default False;

    /// <summary>
    ///   Shortcut that finds an item by name in <see cref="Aggregates"/> and returns
    ///   <see cref="TAggregateItem.Value"/>.
    /// </summary>
    /// <param name="AName"><see cref="TAggregateItem.Name"/> of the item to find.</param>
    /// <returns>The item's current cached value (same rules as <see cref="TAggregateItem.Value"/>).</returns>
    /// <exception cref="EDatabaseError">Raised if <see cref="Aggregates"/> has no item named <c>AName</c>.</exception>
    function AggregateValue(const AName: string): Variant;
    /// <summary>Those aggregates with GroupingLevel AIndex that are in use now (a list of TAggregate). Owned by the dataset: do not free.</summary>
    property ActiveAggs[AIndex: Integer]: TList read GetActiveAggs;

    /// <summary>
    ///   Whether editing is allowed. If True, Edit/Post/Insert/Delete are possible.
    /// </summary>
    property CanModify: Boolean read FCanModify write FCanModify default True;
    /// <summary>Number of rows with changes (insert, modify, delete) not yet applied to the server.</summary>
    function ChangeCount: Integer;
    /// <summary>Change status of the current record.</summary>
    function CurrentRowStatus: TRowUpdateStatus;
    /// <summary>Change status of the current row. usInserted for a row being inserted; during filtering, the status of the row being filtered.</summary>
    function UpdateStatus: TUpdateStatus; override;
    /// <summary>Change status of the given row.</summary>
    /// <param name="ARawRowIdx">Row index in the original storage (unrelated to sorting and filtering).</param>
    function GetRowStatus(ARawRowIdx: Integer): TRowUpdateStatus;
    /// <summary>
    ///   Discards all unapplied changes and reverts to the time of the last <see cref="MergeChangeLog"/>.
    /// </summary>
    procedure CancelUpdates; virtual;
    /// <summary>Whether there is somewhere to save collected changes (<c>IPendingUpdates</c>).</summary>
    function CanSaveUpdates: Boolean; virtual;
    /// <summary>Same as UpdatesPending (<c>IPendingUpdates</c>).</summary>
    function HasUpdates: Boolean;
    /// <summary>Saves all collected changes. If any cannot be saved, reverts and raises (<c>IPendingUpdates</c>).</summary>
    procedure SaveUpdates; virtual;
    /// <summary>Same as CancelUpdates (<c>IPendingUpdates</c>).</summary>
    procedure DropUpdates;
    /// <summary>Whether the current row is being edited or differs from the saved values (<c>IRecordUpdates</c>).</summary>
    function CanRevertRecord: Boolean;
    /// <summary>Whether it is being edited or has changes to revert (<c>IRecordUpdates</c>).</summary>
    function CanUndoChange: Boolean;
    /// <summary>If editing, discards only what was typed; otherwise reverts the last change (<c>IRecordUpdates</c>).</summary>
    procedure UndoChange;
    /// <summary>Reverts only the current record to its values before editing.</summary>
    procedure RevertCurrentRecord;
    /// <summary>The current row back to the original: Delphi's name. Same as RevertCurrentRecord.</summary>
    procedure RevertRecord;
    /// <summary>
    ///   Makes the current state the new baseline: the change history is emptied and
    ///   <see cref="ChangeCount"/> becomes 0.
    /// </summary>
    /// <remarks>Warning: call it after applying to the server succeeds. If called first there is no way to revert.</remarks>
    procedure MergeChangeLog;
    /// <summary>
    ///   Merges only these rows as saved. Changes of other rows remain: used when only part of the delta was saved.
    /// </summary>
    /// <param name="ARawRows">Rows to merge: the <c>RawRowIdx</c> given by <see cref="BuildDelta"/>.</param>
    /// <remarks>
    ///   Warning: deleted rows are removed, so row numbers differ afterwards. The undo history is emptied, and a
    ///   <see cref="SavePoint"/> obtained before that cannot be used.
    /// </remarks>
    procedure MergeRows(const ARawRows: TArray<Integer>);
    /// <summary>Reverts one row to its values before editing. Works for rows not visible on screen (deleted rows) too.</summary>
    /// <param name="ARawRowIdx">Row to revert: the <c>RawRowIdx</c> given by <see cref="BuildDelta"/>.</param>
    procedure RevertRow(ARawRowIdx: Integer);
    /// <summary>
    ///   Applies the changed rows of ASource to this dataset. Rows are found by the primary key (<c>ixPrimary</c>, else
    ///   the <c>ixUnique</c> index) and fields are matched by name. <c>TQuery</c> and <c>TTable</c> save to the database
    ///   table.
    /// </summary>
    /// <remarks>
    ///   What is applied remains as a change here too, so it can then be saved to the database, and it is removed from
    ///   ASource's change log. A row is an error if the value here differs from what ASource read (per ASource's
    ///   <see cref="UpdateMode"/>), the row is missing, or the key of a new row already exists. For a dataset that received
    ///   a delta, call it after <c>Received.Data := Sender.Delta</c>.
    /// </remarks>
    /// <param name="AMaxErrors">Number of errors allowed. -1 stops at the first error and raises.</param>
    /// <returns>Number of rows that could not be saved.</returns>
    function ApplyDelta(ASource: TCustomMemoryDataSet; AMaxErrors: Integer = -1): Integer; virtual;
    /// <summary>Where <c>ApplyUpdates</c> saves changed rows: a TQuery or TTable with <c>TableName</c> and <c>KeyFields</c> set. It need not be open.</summary>
    property UpdateDataSet: TCustomMemoryDataSet read FUpdateDataSet write SetUpdateDataSet;
    /// <summary>
    ///   How to detect a row someone else modified first when saving. <c>upWhereChanged</c> (default of TMemTable) checks
    ///   that the modified fields are as when read. <c>upWhereAll</c> checks all non-BLOB fields, deleted rows too.
    ///   <c>upWhereKeyOnly</c> (default of TQuery) does not look at values, so the value saved later remains.
    /// </summary>
    /// <remarks>With any of them it is an error if the row to save no longer exists. The two ways that check values query once more per row.</remarks>
    property UpdateMode: TUpdateMode read FUpdateMode write FUpdateMode;
    /// <summary>
    ///   Extracts unapplied changes as a delta array holding both the previous and current values.
    /// </summary>
    /// <returns>Empty array if there are no changes.</returns>
    /// <remarks>Use the original values in the <c>WHERE</c> clause of the <c>UPDATE</c> statement sent to the server, for optimistic locking.</remarks>
    function BuildDelta: TDeltaRecords;

    /// <summary>
    ///   Reverts the single most recent entry of the change journal (<c>FJournal</c>) in reverse order: the same as
    ///   cancelling the one last Posted/Deleted edit. Restore behavior per entry kind: modify (<c>ckModify</c>) returns
    ///   values and status to just before, insert (<c>ckInsert</c>) removes the just-added row, and delete
    ///   (<c>ckDelete</c>) revives the row. If the journal is empty (nothing to revert) it does nothing: no exception. In
    ///   dsEdit/dsInsert while active it Cancels first and then reverts.
    /// </summary>
    /// <param name="AFollowChange">
    ///   If True (default), moves the cursor to the reverted row if it is still in the displayed list (FVisible), and to
    ///   First if not (hidden by a filter or physically removed). If False, always moves to First.
    /// </param>
    function UndoLastChange(AFollowChange: Boolean = True): Boolean;

    /// <summary>
    ///   Whether there is any unapplied change (insert/modify/delete): shorthand for <c>ChangeCount &gt; 0</c> (same name
    ///   as UniDAC <c>TCustomDADataSet.UpdatesPending</c>). Used to decide whether an unapplied delta must be protected
    ///   before Close/re-query. An example of use is in <c>TQuery.CachedUpdates</c>.
    /// </summary>
    /// <returns>True if there is at least 1 change.</returns>
    function UpdatesPending: Boolean;

    /// <summary>
    ///   UniDAC-style multi-column sort specification. Syntax: `'Field1 [ASC|DESC] [CS|CIS]; Field2 ...'`
    ///   (separator `;` or `,`). CIS is case-insensitive comparison (string fields), CS is case-sensitive (default).
    ///   EDatabaseError is raised if a nonexistent field name is included.
    /// </summary>
    property IndexFieldNames: string read FIndexFieldNames write SetIndexFieldNames;
    /// <summary>Field name of the current sort. Empty string if not sorted.</summary>
    property SortField: string read GetSortField;
    /// <summary>Whether the current sort is ascending.</summary>
    property SortAscending: Boolean read GetSortAscending;

    /// <summary>
    ///   Collection of named index definitions registered with <see cref="AddIndex"/> (standard <c>TIndexDefs</c>,
    ///   equivalent to TClientDataSet). The collection itself is owned by the view (cursor): a clone made with
    ///   <see cref="CloneCursor"/> starts with an empty collection independent of the original (definitions are
    ///   accessories of the view, not data).
    /// </summary>
    /// <remarks>
    ///   <c>ixUnique</c> and <c>ixPrimary</c> indexes do not accept rows with colliding values (<see cref="EDuplicateKey"/>).
    ///   If <c>Post</c> is blocked the dataset stays in edit state and can be corrected, and <c>AppendRow</c> and loading
    ///   are blocked too. If a new load collides, no row remains; if appending collides, only the appended rows are
    ///   withdrawn. If there are already rows, they are checked when opened.
    ///   Rows with NULL in a key field are regarded as not colliding with each other (same as SQL). Hidden rows are
    ///   compared, deleted rows are not. What blocks is the index of the original holding the data; a unique index put on a
    ///   clone is used only for sorting. Updating with values read again from the server (<c>SetRowValues</c>) is not
    ///   checked.
    /// </remarks>
    property IndexDefs: TIndexDefs read FIndexDefs write SetIndexDefs stored IsIndexDefsStored;

    /// <summary>
    ///   Name of the currently active named index: assigning a name registered in <see cref="IndexDefs"/> switches the sort
    ///   to that definition at once (mutually exclusive with <see cref="IndexFieldNames"/>: assigning one resets the other
    ///   to <c>''</c>). Assigning <c>''</c> removes the sort (all rows, no order).
    /// </summary>
    /// <exception cref="EDatabaseError">Raised for a name not registered in <c>IndexDefs</c>.</exception>
    property IndexName: string read FIndexName write SetIndexName;

    /// <summary>
    ///   <c>TDataSource</c> providing the master side dataset of a master-detail link (standard VCL convention).
    ///   If <c>nil</c> (default), master-detail is inactive: all rows are shown.
    /// </summary>
    property MasterSource: TDataSource read GetMasterSource write SetMasterSource;

    /// <summary>
    ///   Master-detail link field names (semicolon separated, e.g. <c>'DeptId'</c> or <c>'DeptId;RegionId'</c>). Each name
    ///   must exist with the same name in the schemas of both the master dataset pointed to by <c>MasterSource</c>
    ///   and this detail dataset (simple convention: the detail side link field is decided by matching names instead of the
    ///   standard <c>IndexFieldNames</c> mapping). When the master moves or a value changes, only detail rows matching the
    ///   master's current values of these fields are shown (combined by AND with the existing
    ///   <c>Filtered</c>/<c>IndexFieldNames</c>/<c>Range</c>).
    /// </summary>
    /// <exception cref="EDatabaseError">
    ///   Raised if a name is not in the detail schema (checked at once) or not in the master dataset schema (checked by
    ///   <c>TMasterDataLink</c> when the master is activated).
    /// </exception>
    property MasterFields: string read GetMasterFields write SetMasterFields;
    /// <summary>
    ///   Fields of this dataset that pair with <see cref="MasterFields"/> (semicolon separated, same order). If empty,
    ///   linked by fields of the same names. If names differ (the master's <c>Id</c>, the detail's <c>CustomerId</c>), write
    ///   them here.
    /// </summary>
    /// <remarks>Warning: Delphi's <c>TClientDataSet</c> pairs the fields of IndexFieldNames in order. Here
    ///   IndexFieldNames decides only the sort.</remarks>
    property DetailFields: string read FDetailFields write SetDetailFields;

    /// <summary>
    ///   If True (default), tracks row status (FRowStatus), original snapshots (FOriginal) and the change journal
    ///   (FJournal), so delta APIs such as ChangeCount/CancelUpdates/UndoLastChange/SavePoint/BuildDelta can be used. If
    ///   False, tracking stops completely (snapshot and journal memory use 0): for scenarios that need no delta, such as
    ///   bulk loading or read-only grids. While False, Edit does not change row status and Delete removes the row
    ///   physically at once (there is nothing to track).
    ///   Switching True → False commits the current state as the new baseline (same as MergeChangeLog, including physical
    ///   cleanup of rows marked deleted) and then stops tracking. Switching False → True tracks changes again from that
    ///   point on (changes made while off were not tracked, so they do not appear in the delta).
    /// </summary>
    property LogChanges: Boolean read FLogChanges write SetLogChanges default True;

    /// <summary>
    ///   Physical storage mode of string-like fields (ftString/ftWideString/ftFixedChar/ftFixedWideChar/ftGuid/ftMemo/
    ///   ftWideMemo/ftFmtBcd) (default <see cref="TStringStorage.ssUnicode"/>: no regression at all). Changing to
    ///   <see cref="TStringStorage.ssUtf8"/> keeps them as UTF8String (variable 1 to 4 bytes/character): the logical
    ///   payload is about half for mostly-ASCII data, but the actual heap saving depends heavily on string length because
    ///   of the small-block bucket rounding of the memory manager (short code-like fields of around 10 characters may save
    ///   little; the longer the string, such as descriptions and memos, the clearer the saving: see the trade-off table in
    ///   <c>db/bench/MemBench.dpr</c> for measurements). In exchange, UTF8↔UTF16 conversion happens at every cell
    ///   read/write boundary, slowing paths with frequent string comparison such as Sort/Filter/Locate. Value semantics are
    ///   exactly the same (UTF-8 is a lossless encoding: every character including surrogate pairs round-trips without
    ///   loss).
    /// </summary>
    /// <exception cref="EDatabaseError">
    ///   Raised if assigned while there are 1 or more rows (re-encoding migration is not supported: change after
    ///   <c>Clear</c>, or set it before <c>Open</c>/<c>SetSchema</c>).
    /// </exception>
    property StringStorage: TStringStorage read GetStringStorage write SetStringStorage;

    /// <summary>
    ///   If True, serializes the data manipulation APIs (<c>AppendRow</c>/<c>Post</c>/<c>Delete</c>/<c>Clear</c>/
    ///   <c>SetSchema</c>/<c>AddField</c>/<c>DeleteField</c>/the 4 formats of Save*/Load*/<c>CancelUpdates</c>/
    ///   <c>MergeChangeLog</c>/<c>UndoLastChange</c>/assigning <c>SavePoint</c> etc.) with a single data core lock
    ///   (<c>TCriticalSection</c>) (default False: no regression, zero overhead). The original and all clones made
    ///   with <see cref="CloneCursor"/> share the same lock (a data core attribute). UI binding (TDataSource/controls)
    ///   is always main thread only: ThreadSafe only guarantees that several worker threads editing the data core at
    ///   once are serialized without memory corruption, and does not allow handling TDataSet/VCL controls on worker
    ///   threads (updates must still be delegated to the main thread with <c>TThread.Queue</c>/<c>Synchronize</c>).
    ///   Assigning this property on a clone delegates to the original (the original of <see cref="CloneCursor"/>): the lock
    ///   is a single resource shared by the whole data core, so only the original is the real owner.
    /// </summary>
    /// <remarks>
    ///   Scope of guarantee: only write-write serialization is guaranteed. It prevents contention between
    ///   the data manipulation APIs (<see cref="Insert"/>, <see cref="Edit"/>, <see cref="Delete"/>, <see cref="Post"/>,
    ///   <see cref="Cancel"/>, <see cref="UndoLastChange"/>, <see cref="SavePoint"/> etc.), preventing memory corruption.
    ///   But read paths (GetRecord/Locate/Lookup/field reads) are not protected, so while a worker thread is
    ///   editing, navigation/reads on the main thread must be stopped too.
    ///   Creating/destroying clones and destroying the dataset are safe only after all workers have stopped (the
    ///   original data core is a resource shared between clones).
    ///   <br/><br/>
    ///   Setting restriction: set ThreadSafe only once before starting workers; toggling it during operation
    ///   (after workers are active) is forbidden because it can cause undefined behavior (race condition).
    /// </remarks>
    property ThreadSafe: Boolean read GetThreadSafe write SetThreadSafe;

    /// <summary>
    ///   Coordinate of the "current point" of the change journal (the <c>Seq</c> of the last journal entry): a bookmark
    ///   for reverting. Reading gives the coordinate of this moment (0 if the journal is empty = "before all changes").
    ///   Read and keep this value first, then do several Edit/Insert/Delete operations, then write the kept value back:
    ///   all journal entries recorded in between are rolled back newest first (the per-entry restore rules are the same as
    ///   <see cref="UndoLastChange"/>), returning exactly to the state at the time of reading.
    ///   In dsEdit/dsInsert while active it Cancels first and then rolls back.
    /// </summary>
    /// <exception cref="EDatabaseError">
    ///   Raised if the value to write is later than the current journal top (<c>GetSavePoint</c>), or is a past point no
    ///   longer valid (invalidated) because the journal was cleared meanwhile by MergeChangeLog/CancelUpdates/turning off
    ///   LogChanges etc.
    /// </exception>
    property SavePoint: Int64 read GetSavePoint write SetSavePoint;

    /// <summary>
    ///   Set of row statuses to display: equivalent to TClientDataSet <c>StatusFilter</c> (§5.2). The default <c>[]</c>
    ///   means the "normal view" and shows all rows except <c>susDeleted</c> rows (the empty set is treated as an alias of
    ///   the default view, not "no status"). Specifying particular statuses like <c>[susDeleted]</c> shows only rows in
    ///   that set: for example to view rows marked deleted. Other values (e.g. <c>[susModified, susInserted]</c>) filter
    ///   by the same rule. Changing the value rebuilds the display mapping at once (<see cref="RebuildView"/>), and Cancels
    ///   first if in dsEdit/dsInsert. While deleted rows are shown by a filter including <c>susDeleted</c>, Edit/Delete of
    ///   such a row is forbidden (view only): trying raises <see cref="EDatabaseError"/>.
    /// </summary>
    property StatusFilter: TRowUpdateStatusSet read FStatusFilter write SetStatusFilter;

    /// <summary>
    ///   Start value of ftAutoInc numbering (default 1). Numbers are assigned sequentially from this value only when the
    ///   ftAutoInc cell of a row added by Insert Post/AppendRow is Null (no explicit value given).
    /// </summary>
    property AutoIncStart: Int64 read FAutoIncStart write FAutoIncStart default 1;

    /// <summary>
    ///   Increment of ftAutoInc numbering (default 1). Next number = previous number + AutoIncStep.
    /// </summary>
    property AutoIncStep: Int64 read FAutoIncStep write FAutoIncStep default 1;

    /// <summary>
    ///   Cursor cloning with a shared data core + independent views (equivalent to TClientDataSet <c>CloneCursor</c>). The
    ///   returned instance shares the data core with this dataset (the original) by reference (<c>FSchema</c>/rows/row
    ///   status/original snapshots/change journal/numbering counters), but sort (<c>IndexFieldNames</c>), filter
    ///   (<c>Filtered</c>/<c>Filter</c>), Range and current cursor position are completely independent: the same row set
    ///   can be viewed at once in different orders and subsets. Changing the data on either side (original or clone) with
    ///   <c>AppendRow</c>/Insert-Post/Edit-Post/Delete immediately rebuilds and reflects the views of the original and all
    ///   live clones (edit propagation). The return value is returned already <c>Open</c>. A clone cannot be cloned again
    ///   (a clone of a clone is not supported: <see cref="EDatabaseError"/>).
    ///
    ///   Warning: the Seq issuing counter of the change journal (<c>FNextSeq</c>) and the ftAutoInc numbering
    ///   counter are per-instance fields; only their values at clone time are assigned to the shared data core and they are
    ///   not updated together afterwards: if the original and a clone edit at the same time, the two counters can
    ///   diverge. In scenarios that need consistency of delta (SavePoint/Undo) and autoinc numbering, always edit with a
    ///   single cursor only (routing to actually share the counters is a separate backlog item).
    /// </summary>
    /// <param name="AReset">
    ///   If True (default), the clone starts with a view of all rows with sort, filter and Range reset. If False, it copies
    ///   the original's <c>IndexFieldNames</c>/<c>Filtered</c>/<c>Filter</c>/<c>FilterOptions</c>/Range bounds at call
    ///   time by value and starts with the same view (afterwards they can change independently).
    /// </param>
    /// <returns>A new cursor sharing the data core (Open). The caller <c>Free</c>s it when done.</returns>
    /// <exception cref="EDatabaseError">Raised if Self is already a clone (not the original).</exception>
    function CloneCursor(AReset: Boolean = True): TCustomMemoryDataSet; overload;
    /// <summary>
    ///   Makes this dataset a cursor that shares ASource's data (Delphi's CloneCursor). The data it had is discarded.
    /// </summary>
    /// <param name="AReset">If True, clears index, filter, range and master link.</param>
    /// <param name="AKeepSettings">If True, this dataset's settings are left as is. If both are False, ASource's settings are followed.</param>
    /// <remarks>
    ///   Modifications on one side are visible on the other. The data is held by the first original
    ///   (<see cref="CloneSource"/>): freeing the original closes and empties the cursor, so keep the original longer or
    ///   copy with <see cref="Data"/>.
    /// </remarks>
    procedure CloneCursor(ASource: TCustomMemoryDataSet; AReset: Boolean; AKeepSettings: Boolean = False); overload;
    /// <summary>The original of the shared data. nil if it has its own data.</summary>
    property CloneSource: TCustomMemoryDataSet read FMaster;
    /// <summary>Goes to the current row of ADataSet, which sees the same data. Raises if the row is not visible here.</summary>
    procedure GotoCurrent(ADataSet: TCustomMemoryDataSet);
    /// <summary>
    ///   All the data: field setup, rows and even the change log. Putting it into another dataset's Data makes a copy.
    ///   Putting it in discards the rows it had and opens. Putting Null closes and empties. The indexes of this dataset stay
    ///   if the fields exist.
    /// </summary>
    property Data: OleVariant read GetData write SetData;
    /// <summary>
    ///   Changed rows only. Null if none. Putting it into another dataset's Data lets you see what changed with
    ///   UpdateStatus and the original value with OldValue: a modified row is two lines, the original row (usUnmodified)
    ///   and the modified row (usModified), and deleted rows are visible too.
    /// </summary>
    property Delta: OleVariant read GetDelta;
    /// <summary>Changed rows only, as JSON. If nothing changed, <c>changes</c> is an empty array.</summary>
    /// <remarks>
    ///   <c>{"schema":[…],"changes":[{"status":"modified","before":{…},"row":{…}}]}</c>. status is <c>inserted</c> (row
    ///   only), <c>modified</c>, or <c>deleted</c> (before only). <see cref="LoadFromJSONText"/> and the LoadFromJSON
    ///   family read it.
    /// </remarks>
    function DeltaToJSON: string;
    /// <summary>Saves only the changed rows to a JSON file. <see cref="LoadFromJSON"/> reads it.</summary>
    procedure SaveDeltaToJSON(const AFileName: string);
    /// <summary>Saves only the changed rows to a binary file. <c>LoadFromFile</c> reads it.</summary>
    procedure SaveDeltaToFile(const AFileName: string);
    /// <summary>Reads JSON text: what SaveToJSONStream or <see cref="DeltaToJSON"/> made. Does not open.</summary>
    procedure LoadFromJSONText(const AText: string);
    /// <summary>Appends another dataset's Data after the current rows. Fields are matched by name. Not recorded as a change.</summary>
    /// <param name="AHitEOF">Only accepted: Delphi used it to note whether data received in parts had ended.</param>
    procedure AppendData(const AData: OleVariant; AHitEOF: Boolean = True);

    /// <summary>
    ///   Number of currently displayed rows (per <c>FVisible</c>: reflects filter/sort/Range, same contract as the XML/JSON
    ///   snapshots). Can always be called safely whether <c>Active</c> or not (low-level accessor that vtab bridges such as
    ///   <see cref="TSCVirtualQuery"/> use to query the source dataset's row count).
    /// </summary>
    /// <returns>Number of displayed rows.</returns>
    function VisibleRowCount: Integer;

    /// <summary>
    ///   Looks up a raw cell value directly by displayed row index (<paramref name="AVisibleIndex"/>, 0-based, per
    ///   <see cref="VisibleRowCount"/>, reflecting filter/sort/Range) and schema field index
    ///   (<paramref name="AFieldIndex"/>, 0-based, per <see cref="SchemaDefs"/>). Like the XML/JSON snapshots it is a
    ///   "per displayed row" contract and is unrelated to <c>Active</c>/the current cursor position (low-level accessor
    ///   that vtab bridges such as <see cref="TSCVirtualQuery"/> use to supply source dataset cells as typed values).
    /// </summary>
    /// <param name="AVisibleIndex">Displayed row index (0-based).</param>
    /// <param name="AFieldIndex">Schema field index (0-based).</param>
    /// <returns>Cell value (may be Null).</returns>
    /// <exception cref="EDatabaseError">Raised if an index is out of range.</exception>
    function VisibleCellValue(AVisibleIndex, AFieldIndex: Integer): Variant;
  end;

  /// <summary>
  ///   Class reference type by which <see cref="TCustomMemoryDataSet.CloneCursor"/> polymorphically creates the clone
  ///   instance based on <c>Self.ClassType</c>.
  /// </summary>
  TCustomDataSetClass = class of TCustomMemoryDataSet;

  /// <summary>
  ///   One item of the <see cref="TMemoryDataSet.Schema"/> collection: one design-time (.dfm) field definition
  ///   (kbmMemTable FieldDefs convention). It is named <c>FieldName</c> rather than <c>Name</c> to avoid confusion with
  ///   <c>TCollectionItem</c>, and the Object Inspector display is handled by the <see cref="GetDisplayName"/> override.
  ///   The item itself only holds values and does not materialize at once: materialization happens only on the
  ///   <see cref="TMemoryDataSet.CreateTable"/> (run time)/<see cref="TMemoryDataSet.Loaded"/> (automatic after
  ///   streaming) paths, via <see cref="TCustomMemoryDataSet.SetSchema"/>.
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
    /// <summary>Field name. Named <c>FieldName</c> to avoid a clash with <c>TCollectionItem.DisplayName</c>.</summary>
    property FieldName: string read FFieldName write FFieldName;
    /// <summary>Field data type (default <c>ftWideString</c>).</summary>
    property DataType: TFieldType read FDataType write FDataType default ftWideString;
    /// <summary>Description of what the field is: goes to the <c>Description</c> of <c>FieldDefs</c>.</summary>
    property Description: string read FDescription write FDescription;
    /// <summary>Length of string-like fields (default 0: may be ignored depending on type).</summary>
    property Size: Integer read FSize write FSize default 0;
    /// <summary>Key field: 'Create persistent fields' turns on pfInKey in ProviderFlags (identifies the row when saving).</summary>
    property Key: Boolean read FKey write FKey default False;
  end;

  /// <summary>
  ///   Collection of <see cref="TSchemaItem"/>: type of the <see cref="TMemoryDataSet.Schema"/> property (.dfm persistent).
  /// </summary>
  TSchemaCollection = class(TOwnedCollection)
  strict private
    function  GetItem(AIndex: Integer): TSchemaItem;
    procedure SetItem(AIndex: Integer; AValue: TSchemaItem);
  public
    constructor Create(AOwner: TPersistent);

    /// <summary>Adds an empty field definition.</summary>
    /// <returns>The added item.</returns>
    function Add: TSchemaItem;
    /// <summary>Convenience method adding one field (shorthand for <see cref="Add"/> + setting 3 properties).</summary>
    function AddDef(const AName: string; ADataType: TFieldType; ASize: Integer = 0): TSchemaItem;

    /// <summary>Accesses a field definition by index.</summary>
    property Items[AIndex: Integer]: TSchemaItem read GetItem write SetItem; default;
  end;

  /// <summary>
  ///   Memory-based DataSet: TCustomMemoryDataSet as is (the name for the palette).
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TMemoryDataSet = class(TCustomMemoryDataSet)
  strict private
    FSchemaCollection: TSchemaCollection;
    /// <summary>
    ///   Data put in at design time: the first line is the field names (JSON array), then one line per row (JSON array of
    ///   values). None if empty.
    ///   Warning: kept in the DFM as text, so that git diff shows it row by row (no compression or binary).
    /// </summary>
    FDesignRows: TStringList;
    // TWriter/TReader write a tkClass property into the form file only if the property has a setter (SetProc)
    // (a read-only property is skipped as a whole: see the GetProc/SetProc gate of
    //   System.Classes.TWriter.WriteProperty). Assign delegates to TCollection.Assign (clear, then recreate per item).
    procedure SetSchemaCollection(const AValue: TSchemaCollection);
    function  SchemaOfDefs: TArray<TMemoryFieldDef>;
  protected
    // Right after the form file streaming completes (standard TComponent hook): must run before the inherited (TDataSet.Loaded)
    //   that actually opens Active (if Active=True was saved, TDataSet.Loaded performs the Open deferred in
    //   FStreamedActive right after this point, so the schema must be materialized before it to prevent InternalOpen
    //   from opening with an empty schema). At design time (csDesigning) it is not materialized automatically
    //   (only editing Schema in the Object Inspector is possible, no preview).
    procedure Loaded; override;
    /// <summary>
    ///   Warning: compact DFM saving: Schema as 'SchemaJson' (one field per line), design-time data as 'DesignRows' (one
    ///   row per line). Using the collection block as is makes the DFM large, and compressing it breaks git diff (see
    ///   System.CompactStore). A DFM saved with a Schema collection block is still read as is (published).
    /// </summary>
    procedure DefineProperties(Filer: TFiler); override;
    /// <summary>
    ///   If there is no table yet (design time: Schema is not materialized), builds FieldDefs from the Schema collection.
    ///   Warning: this is what lets the IDE Fields Editor's 'Add all fields', field picking and 'Create columns from
    ///   fields' work at design time. Data is not expanded (definitions only).
    /// </summary>
    procedure InternalInitFieldDefs; override;
    procedure InternalOpen; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   Takes all rows of the open ASource as design-time data (DFM 'DesignRows', one row per line). Filled at Loaded at
    ///   run time. Warning: not expanded at design time (no preview).
    ///   Values: null, numbers, true/false and text as is, date and time in ISO 8601, binary in base64, currency and BCD
    ///   as text (precision).
    /// </summary>
    procedure CaptureDesignData(ASource: TDataSet);
    /// <summary>Appends the stored rows to ATarget (an open dataset): fields are matched by name. Missing fields are skipped.</summary>
    procedure FillFromDesignData(ATarget: TDataSet);
    /// <summary>Deletes the design-time data.</summary>
    procedure ClearDesignData;
    /// <summary>Whether there is design-time data.</summary>
    function  HasDesignData: Boolean;
    /// <summary>Design-time data lines (the first is the field names). Read only: not published, stored in the DFM via DefineProperties.</summary>
    property DesignRows: TStringList read FDesignRows;

    /// <summary>
    ///   Adds one column. Existing rows are backfilled with Null. Called while Active, it internally Closes, changes the
    ///   schema and Opens again: row data is preserved across Close, but Open resets the cursor position (RecNo) to BOF, so
    ///   after the call you must navigate again from the first row.
    /// </summary>
    /// <param name="AName">Name of the field to add. Raises if it already exists.</param>
    /// <param name="ADataType">Field type (only types SchemaTypeClass supports).</param>
    /// <param name="ASize">Length of string-like fields (default 0: may be ignored depending on type).</param>
    /// <exception cref="EDatabaseError">
    ///   Raised while editing (dsEdit/dsInsert), with unapplied changes (UpdatesPending), if a field of the same name
    ///   exists, or for an unsupported type.
    /// </exception>
    procedure AddField(const AName: string; ADataType: TFieldType; ASize: Integer = 0);

    /// <summary>
    ///   Converts the <see cref="Schema"/> collection (design-time definition) to a <see cref="TMemoryFieldDef"/> array
    ///   and calls <see cref="TCustomMemoryDataSet.SetSchema"/>: validation and <c>Store</c> rebuild stay with
    ///   <c>SetSchema</c> (single source), so here only the collection→array conversion and the empty collection guard are
    ///   done. Fully compatible with the existing path of calling <c>SetSchema</c>/<c>AddField</c> directly from run-time
    ///   code (this method is just another entry point that materializes the <c>Schema</c> collection). Calling it again
    ///   with a schema already present (<c>Active</c> or not) replaces the schema per the <c>SetSchema</c> contract (if
    ///   <c>Active</c> at call time, <c>SetSchema</c> Closes first).
    /// </summary>
    /// <exception cref="EDatabaseError">Raised if the <see cref="Schema"/> collection is empty.</exception>
    procedure CreateTable;
    /// <summary>
    ///   Creates and opens an empty dataset (Delphi's name). Fields are decided by FieldDefs, else the fields placed on the
    ///   form (TField), else Schema.
    /// </summary>
    procedure CreateDataSet;
    /// <summary>Empties all rows (Delphi's name). Same as EmptyTable.</summary>
    procedure EmptyDataSet;
    /// <summary>Empties all rows, including those hidden by filter, range or master link. Stays open; fields, indexes, sort and filter are unchanged.</summary>
    /// <remarks>The change log is emptied too: deleted rows are not left as changes and cannot be reverted. To revert, or to
    ///   record them as deleted, <c>Delete</c> row by row. Auto-increment numbers continue.</remarks>
    procedure EmptyTable;
    /// <summary>Closes and removes the table: rows and field setup. The row being edited is discarded.</summary>
    /// <remarks>Warning: the definitions remain: with <see cref="Schema"/> and index definitions, reopening or calling
    ///   <see cref="CreateTable"/> makes an empty table. To make it with other fields, do <c>Schema.Clear</c> first.
    ///   Auto-increment numbers are counted from the start again.</remarks>
    procedure DeleteTable;

    /// <summary>
    ///   Deletes one column. A sort (IndexFieldNames) referring to the deleted column is reset. Called while Active, it
    ///   internally Closes, changes the schema and Opens again: row data is preserved, but Open resets the cursor position
    ///   (RecNo) to BOF, so after the call you must navigate again from the first row.
    /// </summary>
    /// <param name="AName">Name of the field to delete.</param>
    /// <exception cref="EDatabaseError">Raised while editing, with unapplied changes, or if the field does not exist.</exception>
    procedure DeleteField(const AName: string);

    /// <summary>
    ///   Saves changed rows to the table of <see cref="TCustomMemoryDataSet.UpdateDataSet"/>. The rules are the same as <c>TMemTable.ApplyUpdates</c>.
    /// </summary>
    function ApplyUpdates: Integer; overload;
    function ApplyUpdates(AMaxErrors: Integer): Integer; overload;

    property AutoIncStart;
    property AutoIncStep;
  published
    /// <summary>Field display names (in Korean) — <c>field name=Korean name</c>. Moved to DisplayLabel on
/// open.</summary>
    property FieldLabels;
    /// <summary>Conditions a record must satisfy. Checked at Post.</summary>
    property Constraints;
    // TDataSet.Active is public (not published) by default, so it is not saved in the form file as is
    //   (same precedent as TQuery redeclaring it for the same reason: see SCDb.Components.pas). The automatic open
    //   (Loaded) with the combination of the Schema collection (.dfm persistent) and Active=True relies on this published
    //   redeclaration.
    property Active default False;
    property Aggregates;
    property AggregatesActive;

    /// <summary>
    ///   Design-time (.dfm) schema definition collection (kbmMemTable <c>FieldDefs</c> convention): configuring fields
    ///   in the Object Inspector's collection editor persists them in the form file. Editing the collection does not take
    ///   effect at once on an already open dataset: materialization happens only at <see cref="CreateTable"/> (explicit
    ///   call) or <see cref="Loaded"/> (right after streaming, automatically only for an empty schema).
    /// </summary>
    property Schema: TSchemaCollection read FSchemaCollection write SetSchemaCollection stored False;
    property StringStorage default ssUnicode;
    property ThreadSafe default False;
    property UpdateDataSet;
    property UpdateMode default upWhereChanged;
  end;

/// <summary>Moves the display name list (<c>field name=Korean name</c>) to the dataset's field DisplayLabel. Usable on any TDataSet.</summary>
/// <remarks>Fields not in the list and empty values are not touched. Field names are not case sensitive.</remarks>
/// <param name="ADataSet">Target dataset.</param>
/// <param name="ALabels">Display name list.</param>
procedure ApplyFieldLabels(ADataSet: TDataSet; ALabels: TStrings);

/// <summary>Puts the value of <c>TField.DefaultExpression</c> into the empty fields of a new row.</summary>
/// <remarks>
///   <c>TQuery</c>, <c>TTable</c>, <c>TMemTable</c>, <c>TRestDataSet</c> etc. call it themselves before <c>OnNewRecord</c>
///   when creating a new row. A dataset that inherits directly from <c>TDataSet</c> calls it in <c>DoOnNewRecord</c>.
///   Being an initial value, <c>OnValidate</c> and <c>OnChange</c> are not called. Calculated and lookup fields are passed over.
///   The expression is numbers, <c>'text'</c>, <c>TRUE</c>, <c>FALSE</c>, <c>NULL</c>, <c>NOW</c>, <c>CURRENT_DATE</c>,
///   <c>NEWGUID()</c>, the filter functions and arithmetic. Other fields cannot be used.
/// </remarks>
/// <exception cref="EDatabaseError">When the expression is wrong or the value does not fit the field. It includes the field name.</exception>
procedure AssignDefaultExpressions(ADataSet: TDataSet);

/// <summary>Reads <c>TField.CalcExpression</c> of the fields and returns what works them out, or nil when no field has one. The caller frees it.</summary>
/// <remarks>For a data set over <c>TCalcRowsDataSet</c>, which calls it when it opens: <c>MakeCalcExpressions</c>.</remarks>
/// <exception cref="EDatabaseError">When an expression is wrong, refers to itself or uses a field that has no value yet. It includes the field name.</exception>
function CalcExpressionsOf(ADataSet: TDataSet): TCalcExpressions;

/// <summary>Checks that the field value satisfies <c>CustomConstraint</c>. Raises if not. Does nothing if there is no condition.</summary>
/// <remarks>
///   <c>TQuery</c>, <c>TTable</c>, <c>TMemTable</c>, <c>TRestDataSet</c> etc. call it themselves when a value is put into
///   the field being edited and at <c>Post</c>. The expression is like a filter condition (<c>x &gt; 0 AND x &lt; 100</c>).
///   A name that is not a field is this field's value, and names of other fields can also be used.
///   Like SQL CHECK, if a compared value is NULL so it cannot be known, it counts as satisfied. To forbid emptying, use <c>Required</c>.
/// </remarks>
/// <exception cref="EDatabaseError">With <c>ConstraintErrorMessage</c> if not satisfied, or with a text containing the field name and expression if the expression cannot be read.</exception>
procedure CheckFieldConstraint(AField: TField);

/// <summary>Checks that the current record satisfies the <c>CustomConstraint</c> of all fields and the dataset's <c>Constraints</c>.</summary>
/// <remarks>
///   Only field names can be used in <c>Constraints</c> expressions. <c>ImportedConstraint</c> is server SQL and is not checked.
/// </remarks>
/// <exception cref="EDatabaseError">When not satisfied or the expression cannot be read.</exception>
procedure CheckRowConstraints(ADataSet: TDataSet);

/// <summary>Neither calls <c>OnValidate</c> nor checks conditions (<c>CustomConstraint</c>, <c>Constraints</c>) for values AWork puts into fields. Used when loading saved rows rather than user input.</summary>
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
    { CalcExpression: a value made from the fields of a record. For a Boolean field it may be a condition (IsCondition),
      which AssignTo does not take }
    constructor CreateValue(const AText: string; const AResolveField: TFunc<string, Integer>;
      const AFieldTypeOf: TFunc<Integer, TFieldType>);
    destructor Destroy; override;
    function  IsCondition: Boolean;
    { Raises when the value is of a type the field cannot take; a text literal is read as one of the field's type }
    procedure FitTo(AField: TField);
    { Puts the value into the field. ARounds: to the decimals the field keeps, and a text is cut; else what does not fit
      raises }
    procedure AssignTo(AField: TField; AStore: TColumnStore = nil; ARowIdx: Integer = -1; ARounds: Boolean = False);
    { what NOW is from here on }
    procedure SetMoment(const AMoment: TDateTime);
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
      var LNear := FloatToAmount(AFloat);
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
    var LAmount := FloatToAmount(AValue);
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

constructor TFilterExpr.CreateValue(const AText: string; const AResolveField: TFunc<string, Integer>;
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
  FRoot := ParseOr;
  if FTokKind <> ftkEnd then
  begin
    Fail(SRes(@SFilterExprSurplusToken));
  end;
end;

function TFilterExpr.IsCondition: Boolean;
begin
  Result := FRoot.ValueClass = vcCondition;
end;

procedure TFilterExpr.SetMoment(const AMoment: TDateTime);
begin
  FNow := AMoment;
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

function TextOfValue(const AValue: TFilterValue): string;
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

procedure TFilterExpr.FitTo(AField: TField);
begin
  FTokPos := 1;
  var LClass := SchemaTypeClass(AField.DataType);
  if (LClass in [tcBlob, tcDataSet, tcUnsupported]) and (FRoot.ValueClass <> vcNull) then
  begin
    Fail(SRes(@SDefaultExprUnsupportedType));
  end;

  // 글자 리터럴은 필드의 타입으로 읽는다. 수는 글자 필드에 그대로 적을 수 있고, 0 과 1 은 논리값이 된다.
  if FRoot.ValueClass <> vcNull then
  begin
    case LClass of
      tcInteger, tcCurrency, tcFloat, tcBcd:
        MatchClass(FRoot, vcNumber);
      tcDateTime:
        MatchClass(FRoot, vcTime);
      tcBoolean:
        if (FRoot.Kind = fnLiteral) and (FRoot.ValueClass <> vcBool) and
           MatchText(TextOfValue(FRoot.Value), ['0', '1', 'true', 'false']) then
        begin
          FRoot.Value := TFilterValue.OfBool(MatchText(TextOfValue(FRoot.Value), ['1', 'true']));
          FRoot.ValueClass := vcBool;
        end
        else
          MatchClass(FRoot, vcBool);
    else
      if FRoot.ValueClass <> vcNumber then
      begin
        MatchClass(FRoot, vcText);
      end;
    end;
  end;
end;

procedure TFilterExpr.AssignTo(AField: TField; AStore: TColumnStore; ARowIdx: Integer; ARounds: Boolean);
begin
  FitTo(AField);
  var LClass := SchemaTypeClass(AField.DataType);
  var LValue := EvalValue(FRoot, AStore, ARowIdx);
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
      if ARounds and (LClass = tcFloat) then
        AField.AsFloat := TDecimal.Parse(TextOfValue(LValue)).ToDouble
      else
      if ARounds then
        AField.AsDecimal := TDecimal.Parse(TextOfValue(LValue)).Round(
          if LClass = tcInteger then 0 else if AField.DataType = ftCurrency then 4 else AField.Size)
      else
        // 필드에 다 담기지 않는 수는 반올림하지 않고 예외가 된다
        AField.AsDecimal := TDecimal.Parse(TextOfValue(LValue));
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
      var LText := if (FRoot.Kind = fnLiteral) and (FRoot.ValueClass = vcNumber) then FRoot.LiteralText else TextOfValue(LValue);
      AField.AsString := LText;
      if not ARounds and (Length(AField.AsString.TrimRight) < Length(LText.TrimRight)) then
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

type
  { One field with a CalcExpression. The values it is made from go into the one row of Store }
  TCalcStep = class
  public
    Field: TField;
    Used: TArray<TField>;
    Expr: TFilterExpr;
    { a condition: what is surely true, and what is surely not. Neither: a value in it is NULL }
    Holds: TFilterExpr;
    Fails: TFilterExpr;
    Store: TColumnStore;
    destructor Destroy; override;
    procedure Calculate(const AMoment: TDateTime);
  end;

  TFieldExpressions = class(TCalcExpressions)
  private
    FSteps: TObjectList<TCalcStep>;    // in the order they are worked out
    FOpen: TArray<TField>;             // being read: a field met again here goes in a circle
    procedure Read(AField: TField);
    function  IsRead(AField: TField): Boolean;
    procedure CheckUse(AField, AUsed: TField);
  public
    constructor Create(ADataSet: TDataSet);
    destructor Destroy; override;
    procedure Calculate(AStored: Boolean); override;
  end;

destructor TCalcStep.Destroy;
begin
  Store.Free;
  Fails.Free;
  Holds.Free;
  Expr.Free;
  inherited;
end;

procedure TCalcStep.Calculate(const AMoment: TDateTime);
begin
  for var I := 0 to High(Used) do
  begin
    Store.SetCellVariant(0, I, CellOfField(Used[I]));
  end;

  if Holds = nil then
  begin
    Expr.SetMoment(AMoment);
    Expr.AssignTo(Field, Store, 0, True);
    Exit;
  end;

  Holds.SetMoment(AMoment);
  Fails.SetMoment(AMoment);
  if Holds.Evaluate(Store, 0) then
    Field.AsBoolean := True
  else
  if Fails.Evaluate(Store, 0) then
    Field.AsBoolean := False
  else
    Field.Clear;
end;

constructor TFieldExpressions.Create(ADataSet: TDataSet);
begin
  inherited Create;
  FSteps := TObjectList<TCalcStep>.Create(True);
  for var I := 0 to ADataSet.FieldCount - 1 do
  begin
    if ADataSet.Fields[I].CalcExpression.Trim <> '' then
    begin
      Read(ADataSet.Fields[I]);
    end;
  end;
end;

destructor TFieldExpressions.Destroy;
begin
  FreeAndNil(FSteps);
  inherited;
end;

function TFieldExpressions.IsRead(AField: TField): Boolean;
begin
  Result := False;
  for var LStep in FSteps do
  begin
    Result := Result or (LStep.Field = AField);
  end;
end;

procedure TFieldExpressions.CheckUse(AField, AUsed: TField);
begin
  // the stored ones are worked out first, when those that are not stored have nothing yet
  if (AField.FieldKind = fkInternalCalc) and (AUsed.FieldKind in [fkCalculated, fkLookup]) then
  begin
    raise EDatabaseError.Create(SRes(@SCalcExprNotStored, [AUsed.FieldName]));
  end;

  // what only OnCalcFields fills comes after the expressions. A fkInternalCalc field without either is an ordinary one
  if (AUsed.FieldKind = AField.FieldKind) and (AUsed.CalcExpression.Trim = '') and
     ((AUsed.FieldKind = fkCalculated) or Assigned(TDataSetAccess(AField.DataSet).OnCalcFields)) then
  begin
    raise EDatabaseError.Create(SRes(@SCalcExprNoValueYet, [AUsed.FieldName]));
  end;
end;

procedure TFieldExpressions.Read(AField: TField);
begin
  if IsRead(AField) then
  begin
    Exit;
  end;

  var LStep := TCalcStep.Create;
  try
    try
      if not (AField.FieldKind in [fkCalculated, fkInternalCalc]) then
      begin
        raise EDatabaseError.Create(SRes(@SCalcExprFieldKind));
      end;

      LStep.Field := AField;
      var LFieldOf: TFunc<string, Integer> :=
        function(AName: string): Integer
        begin
          var LUsed := AField.DataSet.FindField(AName);
          if LUsed = nil then
          begin
            Exit(-1);
          end;

          for var I := 0 to High(LStep.Used) do
          begin
            if LStep.Used[I] = LUsed then
            begin
              Exit(I);
            end;
          end;

          CheckUse(AField, LUsed);
          LStep.Used := LStep.Used + [LUsed];
          Result := High(LStep.Used);
        end;
      var LTypeOf: TFunc<Integer, TFieldType> :=
        function(AIndex: Integer): TFieldType
        begin
          Result := LStep.Used[AIndex].DataType;
        end;

      LStep.Expr := TFilterExpr.CreateValue(AField.CalcExpression, LFieldOf, LTypeOf);
      if LStep.Expr.IsCondition and (AField.DataType = ftBoolean) then
      begin
        // CreateCheck answers True for what is surely not so
        LStep.Fails := TFilterExpr.CreateCheck(AField.CalcExpression, LFieldOf, LTypeOf);
        LStep.Holds := TFilterExpr.CreateCheck('NOT (' + AField.CalcExpression + ')', LFieldOf, LTypeOf);
      end
      else
      begin
        LStep.Expr.FitTo(AField);
      end;
    except
      on E: Exception do
      begin
        raise EDatabaseError.Create(SRes(@SCalcExpressionError, [AField.FieldName, AField.CalcExpression, E.Message]));
      end;
    end;

    var LSchema: TArray<TMemoryFieldDef> := nil;
    for var LUsed in LStep.Used do
    begin
      var LIsText := not (SchemaTypeClass(LUsed.DataType) in [tcBlob, tcDataSet, tcUnsupported]);
      LSchema := LSchema + [TMemoryFieldDef.Make('F' + Length(LSchema).ToString, if LIsText then LUsed.DataType else ftWideString, 0)];
    end;
    LStep.Store := TColumnStore.Create;
    LStep.Store.Rebuild(LSchema);
    LStep.Store.AppendBlankRow;

    // those it is made from come first
    FOpen := FOpen + [AField];
    for var LUsed in LStep.Used do
    begin
      for var LEach in FOpen do
      begin
        if LEach = LUsed then
        begin
          raise EDatabaseError.Create(SRes(@SCalcExpressionError, [AField.FieldName, AField.CalcExpression,
            SRes(@SCalcExprCircle, [LUsed.FieldName])]));
        end;
      end;

      if LUsed.CalcExpression.Trim <> '' then
      begin
        Read(LUsed);
      end;
    end;
    SetLength(FOpen, Length(FOpen) - 1);
  except
    LStep.Free;
    raise;
  end;

  FSteps.Add(LStep);
end;

procedure TFieldExpressions.Calculate(AStored: Boolean);
begin
  var LMoment := Now;
  for var LStep in FSteps do
  begin
    if (LStep.Field.FieldKind = fkInternalCalc) = AStored then
    begin
      LStep.Calculate(LMoment);
    end;
  end;
end;

function CalcExpressionsOf(ADataSet: TDataSet): TCalcExpressions;
begin
  for var I := 0 to ADataSet.FieldCount - 1 do
  begin
    if ADataSet.Fields[I].CalcExpression.Trim <> '' then
    begin
      Exit(TFieldExpressions.Create(ADataSet));
    end;
  end;

  Result := nil;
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
      if IsWorkedOut(LField) and (SchemaTypeClass(FSchema[LPlace].DataType) <> SchemaTypeClass(LField.DataType)) then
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

function TCustomMemoryDataSet.MakeCalcExpressions: TCalcExpressions;
begin
  Result := CalcExpressionsOf(Self);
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
    for var I := 0 to FInternalCalcCount - 1 do
    begin
      Result := Result and (FStore.IsNull(ARow, SentFieldCount + I) or not IsWorkedOut(InternalCalcField(I)));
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
  if FCursorOpen then
  begin
    CalcInternalRows(ARawRowIdx, ARawRowIdx, False);
    Exit;
  end;

  for var I := 0 to FInternalCalcCount - 1 do
  begin
    if IsWorkedOut(InternalCalcField(I)) then
    begin
      FStore.SetCellVariant(ARawRowIdx, SentFieldCount + I, Null);
    end;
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
  ReadyCalcExpressions;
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
  DropCalcExpressions;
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
          V := FloatToAmount(PDouble(@Buffer[0])^);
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
      var LAmount := FloatToAmount(ACell.Num);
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
      var LAmount := FloatToAmount(AFloat);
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
          AValue := FloatToAmount(LD);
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
          AStore.SetCurrency(ARowIdx, AFieldIdx, FloatToAmount(LD));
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
