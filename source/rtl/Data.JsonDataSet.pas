/// <summary>
///   TJsonDataSet — System.Json DOM(TJsonArray)을 값 복사 없이 TDataSet 커서로 노출하는 어댑터.
///   저장소는 부착된 TJsonArray 자체(각 항목 TJsonObject)이며, 셀 읽기는 GetFieldData 시점에
///   JSON typed 접근자로 직결된다(추가 메모리 = FView 인덱스 + 스키마뿐).
///   편집은 DOM write-through(Edit/Insert/Append/Delete) — Post 시점에 대상 TJsonObject 에
///   스키마 타입별 typed 값을 직접 기록한다. 변경분은 ChangesToJson 으로 REST 재전송용 페이로드를
///   얻을 수 있다.
///
///   수명 계약: OwnsJson=False 로 부착한 DOM 은 데이터셋이 열려 있는 동안 외부에서 해제하면
///   안 된다(참조만 보유 — 먼저 해제 시 UB). OwnsJson=True 면 Detach/소멸 시 이 데이터셋이 해제.
///   비소유 DOM 에 편집을 허용하지만, 그 경우 원본 DOM 이 그대로 변형된다(write-through 이므로
///   복사본이 아님) — 비소유 부착 시 이 점을 호출자가 인지해야 한다.
///   단일 스레드 전제(TMemDataset 기본과 동일).
///
///   주의: 삭제 후 북마크 계약: 북마크 = FArray 항목 인덱스(ItemIdx) 자체다. Delete 는 배열에서 항목을
///   물리 제거하므로 삭제된 항목보다 뒤에 있던 항목들의 인덱스가 전부 1씩 당겨진다. 삭제 이전에
///   캡처한 북마크는 삭제 이후 범위 내([0, FArray.Count))에 있어도 더 이상 같은 논리 행을 가리키지
///   않을 수 있다(BookmarkValid 는 범위만 검사하고 논리적 동일성은 보장하지 않음) — 편집(삭제)이
///   개입한 뒤에는 이전에 보관한 북마크를 재검증(재획득) 없이 재사용하지 않아야 한다.
///
///   주의: 계약 타입(REST 서비스 계약 §3): decimal=ftFMTBCD/ftBCD(JSON 숫자, <b>금액(Currency 범위, 소수 4자리까지)이거나
///   유효 숫자 15자리까지</b> 정확. 넘으면 Post 가 EDatabaseError), text·json=ftWideMemo(문자열),
///   bytes=ftBlob(base64 문자열), date='yyyy-mm-dd', time='hh:nn:ss', datetime='yyyy-mm-ddThh:nn:ss.zzzZ'.
///   주의: datetime 필드의 값은 <b>UTC</b> 다 — 읽을 때 'Z' 문자열을 그대로 두고, 쓸 때도 변환 없이 'Z' 를 붙인다.
///   (쓰기만 로컬로 간주해 바꿔 쓰면 편집할 때마다 시차만큼 밀린다.)
/// </summary>
unit Data.JsonDataSet;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  Data.DB,
  Data.CalcRows,
  System.Json;
{$ENDREGION}

resourcestring
  SSaveNoKeyFields = '저장: 키 필드가 없습니다 — KeyFields 를 정하거나 필드의 ProviderFlags 에 pfInKey 를 켜십시오';
  SSaveNoServiceId = '저장: %s API(%sServiceId)가 없습니다';
  SSaveKindInsert = '추가';
  SSaveKindUpdate = '수정';
  SSaveKindDelete = '삭제';
  SAttachArrayNil = 'AttachArray: 배열이 nil 입니다';
  SAttachJsonRootNil = 'AttachJson: JSON 루트가 nil 입니다';
  SAttachJsonEmptyText = 'AttachJson: 빈 JSON 텍스트는 부착할 수 없습니다';
  SAttachNotAllowedWhileOpen = 'Attach: 데이터셋이 열려 있는 동안에는 부착할 수 없습니다. 먼저 Close 하십시오';
  SAttachJsonRootNotArray = 'AttachJson: 루트가 배열이 아닙니다 — RootPath 로 배열 위치를 지정하십시오';
  SAttachJsonRootPathNotObject = 'AttachJson: RootPath "%s" 해석 불가 — 루트가 오브젝트가 아닙니다';
  SAttachJsonRootPathEmptySegment = 'AttachJson: RootPath "%s" 에 빈 구간이 있습니다';
  SAttachJsonRootPathSegmentNotFound = 'AttachJson: RootPath 구간 "%s" 이(가) 없습니다 (경로: %s)';
  SAttachJsonRootPathMiddleSegmentIsArray = 'AttachJson: RootPath 중간 구간 "%s" 이(가) 배열입니다 — 경로는 오브젝트를 거쳐 배열로 끝나야 합니다';
  SAttachJsonRootPathLastSegmentNotArray = 'AttachJson: RootPath 마지막 구간 "%s" 이(가) 배열이 아닙니다';
  SAttachJsonRootPathSegmentNull = 'AttachJson: RootPath 구간 "%s" 이(가) null 입니다';
  SAttachJsonRootPathSegmentNotObjectOrArray = 'AttachJson: RootPath 구간 "%s" 이(가) 오브젝트/배열이 아닙니다';
  SOpenNoAttachedJson = 'Open: 부착된 JSON 이 없습니다 — AttachArray/AttachJson 을 먼저 호출하십시오';
  SPostTargetNotObject = 'Post: 대상 항목이 오브젝트가 아니라 편집할 수 없습니다';
  SPostFieldTypeEditNotSupported = 'Post: 필드 "%s" 타입은 편집을 지원하지 않습니다';
  SSetFieldDataNestedCellNotEditable = 'SetFieldData: 필드 "%s" 은(는) 중첩 오브젝트/배열(직렬화 텍스트) 셀이라 편집할 수 없습니다';
  SIndexFieldNamesFieldNotFound = 'IndexFieldNames: 필드 "%s" 없음';
  SIndexFieldNamesUnknownDirective = 'IndexFieldNames: 알 수 없는 지시어 "%s"';
  SPostDecimalTooPrecise = 'Post: 필드 "%s" 의 값 %s 는 유효 숫자가 15자리를 넘어 JSON 숫자로 정확히 담을 수 없습니다';
  SPostDecimalNotNumber = 'Post: 필드 "%s" 의 값을 십진수로 바꿀 수 없습니다';
  SReplaceRowWhileEditing = 'ReplaceCurrentRowValues: 편집 중에는 값을 반영할 수 없습니다 — 먼저 Post 또는 Cancel 하십시오';

type
  /// <summary>종류별 저장 API 를 부르는 단위 — 여러 건을 배열로 한 번에, 또는 한 건씩.</summary>
  TSaveCallMode = (smArray, smEachRow);

  /// <summary>저장의 종류 — 보내는 차례(삭제 → 수정 → 추가)와 같다.</summary>
  TSaveKind = (skDelete, skUpdate, skInsert);

  /// <summary>
  ///   저장 호출 하나 — 서브클래스(서비스·REST)가 실제로 보낸다. APayload 는 부르는 쪽 소유. 성공이면 True 와
  ///   AResponse(받는 쪽이 해제, 없으면 nil), 실패면 False 와 AError.
  /// </summary>
  TSaveCallFunc = reference to function(const AServiceId: string; APayload: TJsonObject;
    out AResponse: TJsonObject; out AError: string): Boolean;

  /// <summary>
  ///   JSON DOM 직결 데이터셋. AttachArray/AttachJson 으로 DOM 을 부착한 뒤 Open.
  ///   스키마는 사용자 FieldDefs 우선, 비었으면 선두 SchemaSampleCount 개 항목에서 자동 추론.
  ///   편집(Edit/Insert/Append/Delete)은 ReadOnly=False(기본값)일 때 DOM write-through 로 동작한다.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TJsonDataSet = class(TCalcRowsDataSet)
  private type
    /// <summary>정렬 키 1개 — IndexFieldNames 파싱 결과.</summary>
    TSortKey = record
      FieldName: string;
      DataType: TFieldType;
      Descending: Boolean;
      CaseInsensitive: Boolean;
    end;

    /// <summary>Schwartzian 사전추출 정렬 셀 — 비교 루프에서 JSON 재접근을 피한다.</summary>
    TSortCell = record
      IsNull: Boolean;
      I: Int64;    // 정수/불린 클래스
      N: Double;   // 실수/날짜 클래스
      S: string;   // 문자열 클래스
    end;

    /// <summary>Locate/Lookup 키 사전 준비 — 대소문자 접기 등 루프 밖 1회 계산.</summary>
    TPreparedKey = record
      RawValue: Variant;
      FoldedStr: string;
      IsStringClass: Boolean;
    end;

    /// <summary>
    ///   넣은 순서를 지키는 오브젝트 집합 — 포함·삭제가 해시라 O(1)이다.
    /// </summary>
    /// <remarks>
    ///   주의: 변경 추적 목록이 TList 의 Contains/Remove 라 행을 k 개 고치면 O(k²) 이었다.
    ///   순서는 ChangesToJson 이 내보내는 순서라 지켜야 한다 — 넣을 때 번호를 매겨 두고 꺼낼 때 정렬한다.
    /// </remarks>
    TOrderedObjectSet = class
    private
      FItems: TDictionary<TJsonObject, Int64>;
      FNextSeq: Int64;
      function  GetCount: Integer;
    public
      constructor Create;
      destructor Destroy; override;
      /// <summary>끝 순번으로 넣는다. 이미 있으면 순서를 바꾸지 않고 False.</summary>
      function  Add(AObj: TJsonObject): Boolean;
      /// <summary>모두 비우고 순번을 0 부터 다시 매긴다. 오브젝트는 해제하지 않는다(참조만 든다).</summary>
      procedure Clear;
      /// <summary>들어 있는가 — 해시 조회라 O(1).</summary>
      function  Contains(AObj: TJsonObject): Boolean;
      /// <summary>집합에서 뺀다(해제하지 않는다). 없었으면 False.</summary>
      function  Remove(AObj: TJsonObject): Boolean;
      /// <summary>넣은 순서대로 꺼냅니다.</summary>
      function  ToArray: TArray<TJsonObject>;
      /// <summary>들어 있는 오브젝트 수.</summary>
      property Count: Integer read GetCount;
    end;

    /// <summary>Post 가 DOM 에 쓸 값 하나 — 전부 바꿔 본 뒤에만 쓰기 위해 먼저 모은다.</summary>
    TPendingKind = (
      pwkNull,
      pwkString,
      pwkInt,
      pwkCurrency,
      pwkFloat,
      pwkBool
    );

    TPendingWrite = record
      B: Boolean;
      C: Currency;
      F: Double;
      I: Int64;
      Kind: TPendingKind;
      Name: string;
      S: string;
    end;
  private
    FAppendBatchDepth: Integer;      // BeginAppendBatch 중첩 깊이 — 0 보다 크면 삽입 Post 가 뷰를 다시 짓지 않는다
    FAppendBatchDirty: Boolean;      // 묶음 중 정렬·필터 상태로 행이 붙었는가 — EndAppendBatch 가 뷰를 한 번 다시 짓는다
    FAppendBatchLastItem: Integer;   // 묶음 중 마지막으로 붙은 항목 인덱스 — 끝나면 커서가 그 행을 따라간다
    FArray: TJsonArray;              // 부착된 배열(비소유면 참조만)
    FCurrentRecord: Integer;         // FView 기준 0-based. -1=BOF, FView.Count=EOF
    FCursorOpen: Boolean;
    FDeleted: TList<TJsonObject>;    // 삭제되어 배열에서 Extract 된 오브젝트(어댑터 소유 — ChangesToJson/해제 대상)
    FCalcRows: TObjectDictionary<TJsonObject, TJsonObject>;   // 행 → 그 행의 fkInternalCalc 값(값 소유)
    FInternalCalc: TArray<TField>;   // fkInternalCalc 필드(열려 있는 동안)
    FInternalCalcDefs: TArray<string>;   // 그 필드를 위해 FieldDefs 에 더한 것 — 닫을 때 뺀다
    FDecimalAsString: Boolean;      // decimal 을 JSON 문자열로 정확히 쓴다(15자리 한도 없음)
    FDetectIso8601Dates: Boolean;
    FEditActive: Boolean;            // FEditRow 가 활성인가(dsEdit/dsInsert)
    FEditNew: Boolean;               // 넣는 행 — 원본 항목이 없다
    FEditRow: TDictionary<string, Variant>;  // dsEdit/dsInsert 중 편집 버퍼(필드명 → 값, 손댄 필드만 보유)
    FFieldDefsInferred: Boolean;     // FieldDefs 가 자동 추론 산물인지(Close 시 재추론 위해 Clear)
    FFilterItemIdx: Integer;         // OnFilterRecord 콜백 중 활성 항목 인덱스(-1=비활성)
    FIndexFieldNames: string;
    FInserted: TOrderedObjectSet;    // 삽입된 오브젝트 참조(배열이 소유 — 목록은 참조만 보유)
    FOwnsJson: Boolean;
    FReadOnly: Boolean;
    FRoot: TJsonBaseObject;          // 소유 시 해제 대상 루트(RootPath 사용 시 FArray 의 상위)
    FRootPath: string;
    FSchemaSampleCount: Integer;
    FSortKeys: TArray<TSortKey>;
    FUpdated: TOrderedObjectSet;     // 수정된 오브젝트 참조(배열이 소유 — 목록은 참조만 보유, Inserted 제외)
    FView: TList<Integer>;           // 표시 순서 → FArray 항목 인덱스
    FOriginals: TObjectDictionary<TJsonObject, TJsonObject>;  // 처음 고치기 전 값(수정·수정 후 삭제한 행) — 값 소유
    FKeyFields: string;
    FInsertServiceId: string;
    FUpdateServiceId: string;
    FDeleteServiceId: string;
    FInsertCallMode: TSaveCallMode;
    FUpdateCallMode: TSaveCallMode;
    FDeleteCallMode: TSaveCallMode;
    FSendOriginalValues: Boolean;
    function  KeyObjectOf(AObj: TJsonObject; const AKeys: TArray<string>): TJsonObject;
    { fkInternalCalc 필드 — 값은 행마다 따로 둔 오브젝트에 있다. 행의 JSON 에 넣으면 서버로 간다 }
    procedure ReadyInternalCalcFields;
    procedure DropInternalCalcDefs;
    function  IsInternalCalc(const AName: string): Boolean;
    function  CalcRowOf(AObj: TJsonObject): TJsonObject;
    { 받은 값으로 바뀐 행 — 다시 셈하게 한다 }
    procedure ForgetCalc(AObj: TJsonObject);
    procedure StoreInternalCalc(AField: TField; const AValue: Variant);
    { 칸 — 없으면 nil. null 로 적힌 칸은 그대로 준다 }
    function  FindCell(AObj: TJsonObject; const AName: string): PJsonDataValue;
    { 읽는 행의 자리. 넣는 행의 옛 값처럼 볼 행이 없으면 -1 }
    function  ReadItemIdx: Int64;
    { 편집 중인 행을 읽는가. 그러면 AFound 는 편집 버퍼에 값이 있는지, 없으면 원본 항목에서 읽는다 }
    function  ReadsEdit(AField: TField; out AValue: Variant; out AFound: Boolean): Boolean;
    { 서버가 준 행의 값을 옮긴다 }
    procedure TakeValues(AObj, ASrc: TJsonObject);
    procedure WritePending(AObj: TJsonObject; const AWrite: TPendingWrite);
    procedure MergeReturned(AObj, ASrc: TJsonObject);
    procedure CommitChange(AKind: TSaveKind; AObj: TJsonObject);
    procedure RefreshAfterChanges;
    procedure ApplyEditRowToObject(AObj: TJsonObject);
    procedure ApplyFilterToView;
    procedure ApplySortToView;
    function  BufferToVariant(AField: TField; const ABuffer: TValueBuffer): Variant;
    function  CompareSortCells(const ALeft, ARight: TSortCell; ADataType: TFieldType; ACaseInsensitive: Boolean): Integer;
    function  ExtractSortCell(AItemIdx: Integer; const AFieldName: string; ADataType: TFieldType): TSortCell;
    function  GetCellText(AField: TField; out AText: string): Boolean;
    function  GetCellVariant(AItemIdx: Integer; const AFieldName: string; ADataType: TFieldType): Variant;
    function  GetChangeCount: Integer;
    function  GetItemObject(AItemIdx: Integer): TJsonObject;
    function  IsJsonFieldDefsStored: Boolean;
    procedure InferFieldDefs;
    procedure InternalAttach(ARoot: TJsonBaseObject; AArray: TJsonArray; AOwnsJson: Boolean);
    function  ParseIndexFieldNames(const AText: string): TArray<TSortKey>;
    procedure RebuildView;
    procedure RebuildViewAfterAppend(AItemIdx: Integer);
    function  ResolveRootArray(ARoot: TJsonBaseObject; const APath: string): TJsonArray;
    { AForServer: 수를 JSON 수로 정확히 담을 수 없으면 예외 }
    function  ToPendingWrite(AField: TField; const AValue: Variant; AForServer: Boolean = True): TPendingWrite;
    procedure ViewChanged;
    function  WriteVariantToBuffer(const AValue: Variant; AField: TField; var ABuffer: TValueBuffer): Boolean;
    procedure CheckCellEditable(AField: TField);
    procedure CheckRequiredFields;
    function  CurrentItem(AField: TField): PJsonDataValue;   // 현재 행의 칸 — 없거나 null 이면 nil
    procedure StoreEditValue(AField: TField; const AValue: Variant);
    procedure SetIndexFieldNames(const AValue: string);
    procedure SetSchemaSampleCount(const AValue: Integer);
  protected
    /// <summary>What a changed row sends (caller's). A descendant that sends otherwise overrides it.</summary>
    function  PayloadOf(AKind: TSaveKind; AObj: TJsonObject; const AKeys: TArray<string>): TJsonObject; virtual;
    /// <summary>Where a kind of change goes (its service id) and how it is called; empty: no place is set.</summary>
    function  SaveTargetOf(AKind: TSaveKind; out AMode: TSaveCallMode): string; virtual;
    { 계산 필드 — TCalcRowsDataSet 이 묻는다 }
    function  FilteredRow: Int64; override;
    function  RowOfRecNo(ARecNo: Integer): Int64; override;
    function  ShowsNoRow: Boolean; override;
    function  EditsRow: Boolean; override;
    function  InternalCalcCount: Integer; override;
    function  InternalCalcField(AIndex: Integer): TField; override;
    function  EditedInternalCalc: TArray<Variant>; override;
    function  WantsInternalCalc(ARow: Int64; AOnlyBlank: Boolean): Boolean; override;
    { 보낼 행의 사본 — 계산 필드와 룩업 필드의 이름은 뺀다 }
    function  SentCopy(AObj: TJsonObject): TJsonObject;
    function  GetBookmarkFlag(Buffer: TRecBuf): TBookmarkFlag; override;
    procedure GetBookmarkData(Buffer: TRecBuf; Data: TBookmark); override;
    function  GetCanModify: Boolean; override;
    function  GetRecNo: Integer; override;
    function  GetRecord(Buffer: TRecBuf; GetMode: TGetMode; DoCheck: Boolean): TGetResult; override;
    function  GetRecordCount: Integer; override;
    function  GetRecordSize: Word; override;
    procedure InternalCancel; override;
    procedure InternalClose; override;
    procedure InternalDelete; override;
    procedure InternalEdit; override;
    procedure InternalFirst; override;
    procedure InternalGotoBookmark(Bookmark: TBookmark); override;
    procedure InternalHandleException; override;
    procedure InternalInitFieldDefs; override;
    procedure InternalInsert; override;
    procedure DoOnNewRecord; override;
    procedure InternalLast; override;
    procedure InternalOpen; override;
    procedure InternalPost; override;
    procedure InternalSetToRecord(Buffer: TRecBuf); override;
    function  IsCursorOpen: Boolean; override;
    procedure SetBookmarkFlag(Buffer: TRecBuf; Value: TBookmarkFlag); override;
    procedure SetBookmarkData(Buffer: TRecBuf; Data: TBookmark); override;
    procedure SetFieldData(Field: TField; Buffer: TValueBuffer); override;
    function  GetFieldCurrency(Field: TField; out Value: Currency): Boolean; override;
    function  SetFieldCurrency(Field: TField; const Value: Currency): Boolean; override;
    procedure SetFiltered(Value: Boolean); override;
    procedure SetOnFilterRecord(const Value: TFilterRecordEvent); override;
    procedure SetRecNo(Value: Integer); override;

    /// <summary>
    ///   빈 Required 필드를 서버가 채우는가 — True 면 Post 가 빈 채로 넘긴다. 이번 편집에서 값을 건드리지 않은
    ///   필드만 묻는다(값을 지운 필드는 늘 막힌다). 기본은 False.
    /// </summary>
    function  LeavesToServer(AField: TField): Boolean; virtual;

    /// <summary>
    ///   현재 행의 DOM 값을 <paramref name="ASrc"/> 의 값으로 <b>글자 그대로</b> 바꿉니다.
    ///   필드 목록에 없는 키는 건너뜁니다. 변경 추적(ChangesToJson)에는 남지 않습니다.
    /// </summary>
    /// <param name="ASrc">서버가 돌려준 행(호출자 소유 — 값만 복제합니다).</param>
    /// <exception cref="EDatabaseError">편집 중이거나, 현재 항목이 오브젝트가 아닐 때.</exception>
    /// <remarks>
    ///   주의: 필드 대입(Edit/Post)으로 반영하면 값이 필드 타입을 거쳐 다시 쓰이며 표현이 바뀐다 — 서버가 준
    ///   동시 수정 열쇠(예: 수정 시각 문자열)가 달라져 다음 저장이 충돌로 거절된다. 그래서 DOM 에 바로 쓴다.
    /// </remarks>
    procedure ReplaceCurrentRowValues(ASrc: TJsonObject);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   TJsonArray 를 직접 부착합니다. 데이터셋이 열려 있으면 예외.
    ///   AOwnsJson=True 면 Detach/Close 없이 소멸 시에도 배열을 이 데이터셋이 해제합니다.
    /// </summary>
    /// <param name="AArray">부착할 배열(각 항목은 TJsonObject 여야 필드 값이 노출됨)</param>
    /// <param name="AOwnsJson">소유권 이관 여부</param>
    /// <exception cref="EDatabaseError">열려 있는 상태에서 호출하거나 AArray 가 nil 인 경우</exception>
    procedure AttachArray(AArray: TJsonArray; AOwnsJson: Boolean);

    /// <summary>
    ///   파싱된 JSON 루트를 부착합니다. ARootPath('data.items' 점 경로, ''=RootPath 프로퍼티 사용)를
    ///   따라 내려가 TJsonArray 를 찾습니다. 해석 실패 시 예외 — 이때 소유권은 이관되지 않습니다
    ///   (호출자가 계속 소유).
    /// </summary>
    /// <param name="AJson">파싱된 JSON 루트(TJsonObject 또는 TJsonArray)</param>
    /// <param name="ARootPath">배열까지의 점 경로. 빈 문자열이면 RootPath 프로퍼티 값 사용</param>
    /// <param name="AOwnsJson">소유권 이관 여부(기본 True)</param>
    /// <exception cref="EDatabaseError">열려 있는 상태·nil 루트·경로 해석 실패</exception>
    procedure AttachJson(AJson: TJsonBaseObject; const ARootPath: string = ''; AOwnsJson: Boolean = True); overload;

    /// <summary>
    ///   JSON 텍스트를 파싱해 부착합니다(소유는 항상 이 데이터셋). 파싱 실패 시 예외.
    /// </summary>
    /// <param name="AJsonText">JSON 텍스트('['로 시작하면 배열, 아니면 RootPath 필요)</param>
    /// <param name="ARootPath">배열까지의 점 경로. 빈 문자열이면 RootPath 프로퍼티 값 사용</param>
    /// <exception cref="EDatabaseError">열려 있는 상태·빈 텍스트·경로 해석 실패</exception>
    procedure AttachJson(const AJsonText: string; const ARootPath: string = ''); overload;

    /// <summary>부착 해제. 열려 있으면 먼저 Close 하고, 소유 DOM 이면 해제합니다.</summary>
    procedure DetachJson;

    /// <summary>
    ///   키 필드 값으로 현재 뷰를 선형 검색해 커서를 이동합니다.
    ///   loPartialKey(문자열 전방일치)/loCaseInsensitive 지원 — TMemDataset 시맨틱 동일.
    /// </summary>
    function Locate(const KeyFields: string; const KeyValues: Variant; Options: TLocateOptions): Boolean; override;

    /// <summary>Locate 와 동일 검색을 수행하되 커서 이동 없이 결과 필드 값을 반환합니다.</summary>
    function Lookup(const KeyFields: string; const KeyValues: Variant; const ResultFields: string): Variant; override;

    /// <summary>북마크가 아직 유효한지(그 행이 지워지지 않았는지).</summary>
    function BookmarkValid(Bookmark: TBookmark): Boolean; override;
    /// <summary>북마크 두 개의 앞뒤 순서를 비교합니다(<c>TDataSet</c> 계약).</summary>
    function CompareBookmarks(Bookmark1, Bookmark2: TBookmark): Integer; override;
    /// <summary>현재 레코드의 필드 값을 버퍼로 읽습니다(<c>TDataSet</c> 계약).</summary>
    function GetFieldData(Field: TField; var Buffer: TValueBuffer): Boolean; override;

    /// <summary>
    ///   블롭 필드(text·json=ftWideMemo, bytes=ftBlob, ftMemo)의 값을 읽고 쓰는 스트림을 만듭니다.
    ///   쓰기 모드 스트림은 해제될 때 편집 버퍼에 값을 되돌립니다(0바이트면 Null).
    /// </summary>
    /// <param name="Field">대상 블롭 필드.</param>
    /// <param name="Mode">읽기·쓰기 모드.</param>
    /// <returns>호출자가 해제하는 스트림.</returns>
    /// <exception cref="EDatabaseError">편집 중이 아닌데 쓰기 모드를 청하면.</exception>
    function CreateBlobStream(Field: TField; Mode: TBlobStreamMode): TStream; override;

    /// <summary>
    ///   여러 번의 Append/Insert → Post 를 한 묶음으로 처리하기 시작합니다. 묶음 동안에는 새 행을
    ///   뷰 끝에 붙이기만 하고, 정렬(<see cref="IndexFieldNames"/>)·필터 재계산과 연결 컨트롤 갱신은
    ///   <see cref="EndAppendBatch"/> 에서 <b>한 번만</b> 합니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>정렬이나 필터가 켜진 상태에서 행을 많이 붙일 때는 반드시 묶는다.</b> 묶지 않으면 Post
    ///   하나마다 뷰 전체를 다시 정렬해 n 행에 O(n² log n) 이 든다 — 2만 행에 4천 행을 붙이는 데
    ///   81초가 걸린다.
    ///   <para>짝을 반드시 맞춘다 — <c>try..finally</c> 로 감싼다. 중첩해도 되며 가장 바깥
    ///   <see cref="EndAppendBatch"/> 에서만 뷰를 다시 짓는다. 묶음 중에는 새 행이 정렬 위치가 아니라
    ///   뷰 <b>끝</b>에 있고 필터도 아직 적용되지 않는다. 묶음 중의 수정·삭제는 평소처럼 뷰를 다시
    ///   지으므로 그때 붙은 행도 제자리로 간다.</para>
    /// </remarks>
    procedure BeginAppendBatch;

    /// <summary>
    ///   <see cref="BeginAppendBatch"/> 로 연 묶음을 닫습니다. 가장 바깥 묶음이 닫히면 정렬·필터를
    ///   한 번 다시 적용하고, 커서를 마지막으로 붙은 행으로 옮긴 뒤(필터로 빠졌으면 마지막 행)
    ///   연결 컨트롤에 알립니다 — 묶지 않고 하나씩 붙인 것과 같은 최종 상태입니다.
    /// </summary>
    procedure EndAppendBatch;

    /// <summary>
    ///   현재까지 추적된 변경분을 REST PATCH/PUT 페이로드용 JSON 오브젝트로 반환합니다.
    ///   {"inserted":[...],"updated":[...],"deleted":[...]} 형태이며, 각 배열의 항목은 원본과
    ///   무관한 독립 복제본(Clone)입니다 — 호출자가 반환 오브젝트를 소유하며 사용 후 Free 해야
    ///   합니다. inserted/updated/deleted 그룹이 비어 있어도 해당 키는 빈 배열로 존재합니다.
    /// </summary>
    /// <returns>변경분 3그룹을 담은 새 TJsonObject(호출자 소유)</returns>
    function ChangesToJson: TJsonObject;

    /// <summary>
    ///   변경 추적을 리셋합니다(전송 성공 후 호출). 삭제 추적 중 보관하던 오브젝트(FDeleted)를
    ///   해제하고 inserted/updated/deleted 목록을 모두 비웁니다. Attach/Detach 시에도 자동 호출됩니다.
    /// </summary>
    procedure ClearChanges;

    /// <summary>부착 DOM 소유 여부. AttachXxx 시점에 결정됩니다.</summary>
    property OwnsJson: Boolean read FOwnsJson;

    /// <summary>추적 중인 변경 건수(inserted+updated+deleted 합계).</summary>
    property ChangeCount: Integer read GetChangeCount;

    /// <summary>
    ///   키 필드 이름 — KeyFields(; 또는 , 로 구분)가 있으면 그것, 없으면 ProviderFlags 에 pfInKey 가 켜진 필드.
    ///   수정·삭제를 보낼 때 「어느 행인가」를 서버에 알리는 값이다.
    /// </summary>
    function  KeyFieldNames: TArray<string>;
    /// <summary>종류별 저장 API(Insert/Update/DeleteServiceId) 가 하나라도 정해져 있는가.</summary>
    function  HasPerKindSave: Boolean; virtual;
    /// <summary>
    ///   종류별 API 로 저장한다 — 삭제 → 수정 → 추가 차례. 종류마다 배열로 한 번(smArray: {"rows":[…]}) 또는 한 건씩
    ///   (smEachRow). 추가는 행 전체, 수정은 {"key":{…},"values":{바뀐 필드}}(+ SendOriginalValues 면 "original"),
    ///   삭제는 {"key":{…}}. 응답의 값(서버가 만든 키 등)은 행에 반영한다 — 배열이면 응답 "rows" 를 차례로,
    ///   한 건씩이면 응답의 "row"(없으면 응답 자체). 성공한 것만 변경 목록에서 지운다.
    ///   주의: 종류별 호출은 하나의 거래가 아니다 — 실패하면 거기서 멈추고 남은 변경은 그대로 둔다(AError).
    /// </summary>
    /// <returns>보낸(성공한) 변경 건수.</returns>
    function  ApplyChangesPerKind(const ACall: TSaveCallFunc; out AError: string): Integer;
    /// <summary>보낼 내용 — 시험·미리보기용(호출자 소유).</summary>
    function  ChangePayload(AKind: TSaveKind; AObj: TJsonObject): TJsonObject;
    /// <summary>
    ///   마지막 저장 뒤의 변경을 모두 되돌린다 — 수정은 원래 값으로, 삭제한 행은 되살리고(끝에 붙는다), 추가한 행은 뺀다.
    /// </summary>
    procedure CancelUpdates;
    /// <summary>이 종류의 변경 대상(행 객체 — 참조만).</summary>
    function  ChangedObjects(AKind: TSaveKind): TArray<TJsonObject>;

    /// <summary>수정·삭제를 보낼 때 행을 가리킬 키 필드(; 또는 , 로 구분). 비면 ProviderFlags 에 pfInKey 가 켜진 필드.</summary>
    property KeyFields: string read FKeyFields write FKeyFields;
    /// <summary>추가 행을 보낼 서비스 ID. 세 종류 ID 중 하나라도 있으면 저장이 종류별(ApplyChangesPerKind)로 나뉜다.</summary>
    property InsertServiceId: string read FInsertServiceId write FInsertServiceId;
    /// <summary>수정 행을 보낼 서비스 ID — {"key":{…},"values":{바뀐 필드}}.</summary>
    property UpdateServiceId: string read FUpdateServiceId write FUpdateServiceId;
    /// <summary>삭제 행을 보낼 서비스 ID — {"key":{…}}.</summary>
    property DeleteServiceId: string read FDeleteServiceId write FDeleteServiceId;
    /// <summary>추가 호출 단위 — smArray: {"rows":[…]} 로 한 번, smEachRow: 한 건씩.</summary>
    property InsertCallMode: TSaveCallMode read FInsertCallMode write FInsertCallMode default smArray;
    /// <summary>수정 호출 단위 — smArray: {"rows":[…]} 로 한 번, smEachRow: 한 건씩.</summary>
    property UpdateCallMode: TSaveCallMode read FUpdateCallMode write FUpdateCallMode default smArray;
    /// <summary>삭제 호출 단위 — smArray: {"rows":[…]} 로 한 번, smEachRow: 한 건씩.</summary>
    property DeleteCallMode: TSaveCallMode read FDeleteCallMode write FDeleteCallMode default smArray;
    /// <summary>수정을 보낼 때 바뀐 필드의 원래 값도 "original" 로 함께 보낸다(동시 수정 검사용).</summary>
    property SendOriginalValues: Boolean read FSendOriginalValues write FSendOriginalValues default False;
  published
    property Active;
    /// <summary>레코드가 지켜야 할 조건. Post 할 때 본다.</summary>
    property Constraints;
    property FieldDefs stored IsJsonFieldDefsStored;
    property Filtered;

    /// <summary>
    ///   decimal(ftFMTBCD/ftBCD) 필드를 쓸 때 JSON <b>문자열</b>로 정확히 쓴다(기본 False = JSON 숫자, 15자리 한도).
    /// </summary>
    /// <remarks>
    ///   주의: 금액·수량은 서버 계약이 decimal 을 문자열로 주고받는다. 읽기는 늘
    ///   문자열을 BCD 로 정확히 읽지만, 끈 채로 쓰면 Double 로 바꿔 15자리를 넘을 때 Post 가 거부한다. 이 속성을 켜면
    ///   BCD 를 그대로 문자열로 써서 자릿수 손실·한도가 없다. 서버 계약이 숫자형 decimal 이면 끈 채로 둔다.
    /// </remarks>
    property DecimalAsString: Boolean read FDecimalAsString write FDecimalAsString default False;

    /// <summary>문자열 값이 전부 ISO8601 형식이면 ftDateTime 으로 추론(기본 True).</summary>
    property DetectIso8601Dates: Boolean read FDetectIso8601Dates write FDetectIso8601Dates default True;

    /// <summary>
    ///   True 면 편집 API(Edit/Insert/Append/Delete)가 모두 예외를 던집니다(표준 TDataSet
    ///   CheckCanModify 계약). 기본 False — GetCanModify = (not ReadOnly) and (부착 DOM 존재).
    /// </summary>
    property ReadOnly: Boolean read FReadOnly write FReadOnly default False;

    /// <summary>
    ///   다중 정렬 키 — 'Field [ASC|DESC] [CS|CIS]' 를 ';' 로 연결(TMemDataset 문법 동일).
    ///   빈 문자열이면 부착 배열의 원 순서.
    /// </summary>
    property IndexFieldNames: string read FIndexFieldNames write SetIndexFieldNames;

    /// <summary>AttachJson 이 배열을 찾을 점 경로(예: 'data.items'). Attach 시점에 해석됩니다.</summary>
    property RootPath: string read FRootPath write FRootPath;

    /// <summary>스키마 자동 추론에 사용할 선두 항목 수(기본 50, 0 이하=전체).</summary>
    property SchemaSampleCount: Integer read FSchemaSampleCount write SetSchemaSampleCount default 50;

    property BeforeOpen;
    property AfterOpen;
    property BeforeClose;
    property AfterClose;
    property BeforeScroll;
    property AfterScroll;
    property OnFilterRecord;
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Variants,
  System.Math,
  System.DateUtils,
  System.Generics.Defaults,
  System.StrUtils,
  System.NetEncoding,
  Data.SqlTimSt,
  Data.FmtBcd,
  Data.DBConsts,
  Data.MemoryDataSet,
  System.Lang;
{$ENDREGION}

const
  CInferMinStrSize = 20;    // 추론 문자열 필드 최소 Size
  CInferMaxStrSize = 1000;  // 추론 문자열 필드 상한 Size
  // 주의: System.Json 은 실수를 유효 숫자 15자리로 쓴다(DoubleToText) — 그 안이면 Double 을 거쳐도 글자가 그대로 돌아온다.
  CMaxExactDecimalDigits = 15;

// 필드 타입 → 비교/추출 클래스 판별 헬퍼(정수 계열 여부)
function IsIntegerType(AType: TFieldType): Boolean;
begin
  Result := AType in [ftInteger, ftLargeInt, ftSmallint, ftWord, ftByte, ftShortint, ftLongWord, ftAutoInc];
end;

function IsStringType(AType: TFieldType): Boolean;
begin
  Result := AType in [ftString, ftWideString, ftFixedChar, ftFixedWideChar];
end;

function IsFloatType(AType: TFieldType): Boolean;
begin
  Result := AType in [ftFloat, Data.DB.ftSingle, ftCurrency];
end;

function IsDateTimeType(AType: TFieldType): Boolean;
begin
  Result := AType in [ftDate, ftTime, ftDateTime, ftTimeStamp];
end;

function IsDecimalType(AType: TFieldType): Boolean;
begin
  Result := AType in [ftBCD, ftFMTBcd];
end;

function IsJsonBlobType(AType: TFieldType): Boolean;
begin
  Result := AType in [ftMemo, ftWideMemo, ftBlob];
end;

function SignificantDigits(const AText: string): Integer;
begin
  Result := 0;
  var LStarted := False;
  for var LCh in AText do
  begin
    if not CharInSet(LCh, ['0'..'9']) then
    begin
      Continue;
    end;

    if (LCh = '0') and not LStarted then
    begin
      Continue;
    end;

    LStarted := True;
    Inc(Result);
  end;
end;

function TryJsonItemToBcd(AItem: PJsonDataValue; out ABcd: TBcd): Boolean;
begin
  var LText := '';
  case AItem.Typ of
    jdtInt, jdtLong:
      begin
        LText := IntToStr(AItem.LongValue);
      end;
    jdtULong:
      begin
        LText := UIntToStr(AItem.ULongValue);
      end;
    jdtFloat:
      begin
        // 금액(소수 4자리까지)이면 15자리에서 자르지 않는다 — 100000000000.1234 는 유효 숫자가 16자리다.
        var LFloat := AItem.FloatValue;
        if (VarType(AItem.VariantValue) = varCurrency) or
          (Abs(LFloat) < 922337203685477.0) and (CurrToFloat(AItem.CurrencyValue) = LFloat) then
          LText := CurrToStr(AItem.CurrencyValue, TFormatSettings.Invariant)
        else
          LText := FloatToStrF(LFloat, ffGeneral, CMaxExactDecimalDigits, 0, TFormatSettings.Invariant);
      end;
    jdtString:
      begin
        LText := AItem.Value;
      end;
  else
    Exit(False);
  end;

  Result := TryStrToBcd(LText, ABcd, TFormatSettings.Invariant);
end;

function TryParseClockTime(const AText: string; out AValue: TDateTime): Boolean;
begin
  AValue := 0;
  var LParts := AText.Split([':']);
  if Length(LParts) <> 3 then
  begin
    Exit(False);
  end;

  var LSecParts := LParts[2].Split(['.']);
  var LHour := 0;
  var LMinute := 0;
  var LSecond := 0;
  var LMSec := 0;
  Result := TryStrToInt(LParts[0], LHour) and TryStrToInt(LParts[1], LMinute) and TryStrToInt(LSecParts[0], LSecond);
  if Result and (Length(LSecParts) > 1) then
  begin
    Result := TryStrToInt(Copy(LSecParts[1] + '00', 1, 3), LMSec);
  end;

  Result := Result and InRange(LHour, 0, 23) and InRange(LMinute, 0, 59) and InRange(LSecond, 0, 59)
    and TryEncodeTime(LHour, LMinute, LSecond, LMSec, AValue);
end;

function TryJsonItemToDateTime(AItem: PJsonDataValue; ADataType: TFieldType; out AValue: TDateTime): Boolean;
begin
  if AItem.Typ in [jdtDateTime, jdtUtcDateTime] then
  begin
    AValue := AItem.DateTimeValue;
    Exit(True);
  end;

  AValue := 0;
  if AItem.Typ <> jdtString then
  begin
    Exit(False);
  end;

  // time 은 계약 리터럴 'hh:nn:ss' 가 먼저다 — 전체 ISO 문자열을 담은 기존 ftTime 셀은 아래 경로로 읽는다.
  if (ADataType = ftTime) and TryParseClockTime(AItem.Value, AValue) then
  begin
    Exit(True);
  end;

  // 추론 정책과 같은 약속 — 'Z' 가 붙은 값은 UTC 그대로 둔다.
  Result := TryISO8601ToDate(AItem.Value, AValue, True);
end;

function DateTimeToContractText(ADataType: TFieldType; const AValue: TDateTime): string;
begin
  case ADataType of
    ftDate:
      begin
        Result := FormatDateTime('yyyy"-"mm"-"dd', AValue, TFormatSettings.Invariant);
      end;
    ftTime:
      begin
        Result := FormatDateTime('hh":"nn":"ss', AValue, TFormatSettings.Invariant);
      end;
  else
    Result := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss"."zzz"Z"', AValue, TFormatSettings.Invariant);
  end;
end;

function BlobTextToBytes(ADataType: TFieldType; const AText: string): TBytes;
begin
  case ADataType of
    ftBlob:
      begin
        Result := TNetEncoding.Base64.DecodeStringToBytes(AText);
      end;
    ftMemo:
      begin
        Result := TEncoding.ANSI.GetBytes(AText);
      end;
  else
    Result := TEncoding.Unicode.GetBytes(AText);
  end;
end;

function BlobBytesToText(ADataType: TFieldType; const ABytes: TBytes): string;
begin
  case ADataType of
    ftBlob:
      begin
        // 주의: TNetEncoding.Base64 는 76자마다 줄을 바꾼다 — JSON 값에 줄바꿈을 섞지 않도록 줄 길이 0 으로 만든다.
        var LEncoding := TBase64Encoding.Create(0);
        try
          Result := LEncoding.EncodeBytesToString(ABytes);
        finally
          LEncoding.Free;
        end;
      end;
    ftMemo:
      begin
        Result := TEncoding.ANSI.GetString(ABytes);
      end;
  else
    Result := TEncoding.Unicode.GetString(ABytes);
  end;
end;

type
  /// <summary>블롭 필드 스트림 — 읽을 때 셀 값을 바이트로 펼치고, 쓰기 모드면 해제될 때 편집 버퍼에 되돌린다.</summary>
  TJsonBlobStream = class(TMemoryStream)
  private
    FDataSet: TJsonDataSet;
    FField: TField;
    FMode: TBlobStreamMode;
    FWritten: Boolean;
    FRefusal: TObject;   // OnValidate 의 예외 — 스트림을 다 치운 뒤에 낸다
  public
    constructor Create(ADataSet: TJsonDataSet; AField: TField; AMode: TBlobStreamMode);
    destructor Destroy; override;
    procedure FreeInstance; override;
    function  Write(const Buffer; Count: Longint): Longint; override;
  end;

{$REGION 'TJsonBlobStream'}

constructor TJsonBlobStream.Create(ADataSet: TJsonDataSet; AField: TField; AMode: TBlobStreamMode);
begin
  inherited Create;
  FDataSet := ADataSet;
  FField := AField;
  FMode := AMode;
  // bmWrite 는 비운 채 시작한다 — TBlobField.Clear 는 아무것도 쓰지 않고 해제해 Null 을 만든다.
  if AMode = bmWrite then
  begin
    Exit;
  end;

  var LText := '';
  if not FDataSet.GetCellText(FField, LText) then
  begin
    Exit;
  end;

  var LBytes := BlobTextToBytes(FField.DataType, LText);
  if Length(LBytes) > 0 then
  begin
    WriteBuffer(LBytes[0], Length(LBytes));
  end;

  // WriteBuffer 가 Write 를 거쳐 FWritten 을 세웠다 — 읽기만 한 bmReadWrite 스트림이 해제 때 쓰지 않게 되돌린다.
  FWritten := False;
  Position := 0;
end;

destructor TJsonBlobStream.Destroy;
begin
  if (FMode = bmWrite) or ((FMode = bmReadWrite) and FWritten) then
  begin
    var LValue: Variant := Null;
    if Size > 0 then
    begin
      var LBytes: TBytes;
      SetLength(LBytes, Size);
      Move(Memory^, LBytes[0], Size);
      LValue := BlobBytesToText(FField.DataType, LBytes);
    end;

    try
      FDataSet.StoreEditValue(FField, LValue);
    except
      FRefusal := TObject(AcquireExceptionObject);
    end;
  end;

  inherited;
end;

procedure TJsonBlobStream.FreeInstance;
begin
  var LRefusal := FRefusal;
  inherited;
  if Assigned(LRefusal) then
  begin
    raise LRefusal;
  end;
end;

function TJsonBlobStream.Write(const Buffer; Count: Longint): Longint;
begin
  FWritten := True;
  Result := inherited Write(Buffer, Count);
end;

{$ENDREGION}

{$REGION 'TJsonDataSet.TOrderedObjectSet'}

constructor TJsonDataSet.TOrderedObjectSet.Create;
begin
  inherited Create;
  FItems := TDictionary<TJsonObject, Int64>.Create;
end;

destructor TJsonDataSet.TOrderedObjectSet.Destroy;
begin
  FreeAndNil(FItems);
  inherited Destroy;
end;

function TJsonDataSet.TOrderedObjectSet.Add(AObj: TJsonObject): Boolean;
begin
  Result := not FItems.ContainsKey(AObj);
  if Result then
  begin
    FItems.Add(AObj, FNextSeq);
    Inc(FNextSeq);
  end;
end;

procedure TJsonDataSet.TOrderedObjectSet.Clear;
begin
  FItems.Clear;
  FNextSeq := 0;
end;

function TJsonDataSet.TOrderedObjectSet.Contains(AObj: TJsonObject): Boolean;
begin
  Result := FItems.ContainsKey(AObj);
end;

function TJsonDataSet.TOrderedObjectSet.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TJsonDataSet.TOrderedObjectSet.Remove(AObj: TJsonObject): Boolean;
begin
  Result := FItems.ContainsKey(AObj);
  if Result then
  begin
    FItems.Remove(AObj);
  end;
end;

function TJsonDataSet.TOrderedObjectSet.ToArray: TArray<TJsonObject>;
begin
  var LPairs := FItems.ToArray;
  TArray.Sort<TPair<TJsonObject, Int64>>(LPairs, TComparer<TPair<TJsonObject, Int64>>.Construct(
    function(const ALeft, ARight: TPair<TJsonObject, Int64>): Integer
    begin
      Result := CompareValue(ALeft.Value, ARight.Value);
    end));

  SetLength(Result, Length(LPairs));
  for var I := 0 to High(LPairs) do
  begin
    Result[I] := LPairs[I].Key;
  end;
end;

{$ENDREGION}

{$REGION 'TJsonDataSet'}

function TJsonDataSet.IsJsonFieldDefsStored: Boolean;
begin
  Result := FieldDefs.Count > 0;
end;

constructor TJsonDataSet.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  BookmarkSize := SizeOf(Int64);
  FView := TList<Integer>.Create;
  FEditRow := TDictionary<string, Variant>.Create;
  FCalcRows := TObjectDictionary<TJsonObject, TJsonObject>.Create([doOwnsValues]);
  FInserted := TOrderedObjectSet.Create;
  FUpdated := TOrderedObjectSet.Create;
  FDeleted := TList<TJsonObject>.Create;
  FOriginals := TObjectDictionary<TJsonObject, TJsonObject>.Create([doOwnsValues]);
  FCurrentRecord := -1;
  FFilterItemIdx := -1;
  FSchemaSampleCount := 50;
  FDetectIso8601Dates := True;
end;

destructor TJsonDataSet.Destroy;
begin
  if Active then
  begin
    Close;
  end;

  ClearChanges;   // FDeleted 보관분 해제

  if FOwnsJson then
  begin
    FreeAndNil(FRoot);
  end;

  FArray := nil;
  FreeAndNil(FView);
  FreeAndNil(FEditRow);
  FreeAndNil(FCalcRows);
  FreeAndNil(FInserted);
  FreeAndNil(FUpdated);
  FreeAndNil(FDeleted);
  FreeAndNil(FOriginals);
  inherited Destroy;
end;

procedure TJsonDataSet.AttachArray(AArray: TJsonArray; AOwnsJson: Boolean);
begin
  if not Assigned(AArray) then
  begin
    raise EDatabaseError.Create(SRes(@SAttachArrayNil));
  end;

  InternalAttach(AArray, AArray, AOwnsJson);
end;

procedure TJsonDataSet.AttachJson(AJson: TJsonBaseObject; const ARootPath: string; AOwnsJson: Boolean);
begin
  if not Assigned(AJson) then
  begin
    raise EDatabaseError.Create(SRes(@SAttachJsonRootNil));
  end;

  // 경로 해석을 먼저 시도 — 실패(예외) 시 소유권 이관 없음(호출자가 계속 소유)
  var LEffectivePath := ARootPath;
  if LEffectivePath = '' then
  begin
    LEffectivePath := FRootPath;
  end;

  var LArray := ResolveRootArray(AJson, LEffectivePath);
  InternalAttach(AJson, LArray, AOwnsJson);
  FRootPath := LEffectivePath;
end;

procedure TJsonDataSet.AttachJson(const AJsonText: string; const ARootPath: string);
begin
  var LRoot := TJsonBaseObject.Parse(AJsonText);
  if not Assigned(LRoot) then
  begin
    raise EDatabaseError.Create(SRes(@SAttachJsonEmptyText));
  end;

  try
    AttachJson(LRoot, ARootPath, True);
  except
    // 파싱본은 이 메서드가 만든 소유물 — 부착 실패 시 여기서 해제
    LRoot.Free;
    raise;
  end;
end;

procedure TJsonDataSet.DetachJson;
begin
  if Active then
  begin
    Close;
  end;

  if FOwnsJson then
  begin
    FreeAndNil(FRoot);
  end
  else
  begin
    FRoot := nil;
  end;

  FArray := nil;
  FOwnsJson := False;
  ClearChanges;   // 변경 추적 리셋(부착 DOM 이 바뀌므로 이전 DOM 기준 변경분은 무의미)
end;

procedure TJsonDataSet.InternalAttach(ARoot: TJsonBaseObject; AArray: TJsonArray; AOwnsJson: Boolean);
begin
  if Active then
  begin
    raise EDatabaseError.Create(SRes(@SAttachNotAllowedWhileOpen));
  end;

  DetachJson;
  FRoot := ARoot;
  FArray := AArray;
  FOwnsJson := AOwnsJson;
end;

function TJsonDataSet.ResolveRootArray(ARoot: TJsonBaseObject; const APath: string): TJsonArray;
begin
  if APath = '' then
  begin
    if not (ARoot is TJsonArray) then
    begin
      raise EDatabaseError.Create(SRes(@SAttachJsonRootNotArray));
    end;

    Exit(TJsonArray(ARoot));
  end;

  if not (ARoot is TJsonObject) then
  begin
    raise EDatabaseError.Create(SRes(@SAttachJsonRootPathNotObject, [APath]));
  end;

  var LCur := TJsonObject(ARoot);
  var LSegments := APath.Split(['.']);
  for var I := 0 to High(LSegments) do
  begin
    var LSeg := LSegments[I].Trim;
    if LSeg = '' then
    begin
      raise EDatabaseError.Create(SRes(@SAttachJsonRootPathEmptySegment, [APath]));
    end;

    if not LCur.Contains(LSeg) then
    begin
      raise EDatabaseError.Create(SRes(@SAttachJsonRootPathSegmentNotFound, [LSeg, APath]));
    end;

    case LCur.Types[LSeg] of
      jdtArray:
        begin
          if I <> High(LSegments) then
          begin
            raise EDatabaseError.Create(SRes(@SAttachJsonRootPathMiddleSegmentIsArray, [LSeg]));
          end;

          Exit(LCur.A[LSeg]);
        end;
      jdtObject:
        begin
          if I = High(LSegments) then
          begin
            raise EDatabaseError.Create(SRes(@SAttachJsonRootPathLastSegmentNotArray, [LSeg]));
          end;

          LCur := LCur.O[LSeg];
          if not Assigned(LCur) then
          begin
            raise EDatabaseError.Create(SRes(@SAttachJsonRootPathSegmentNull, [LSeg]));
          end;
        end;
    else
      raise EDatabaseError.Create(SRes(@SAttachJsonRootPathSegmentNotObjectOrArray, [LSeg]));
    end;
  end;

  // 도달 불가(위 루프에서 배열 반환 또는 예외) — 컴파일러 경고 억제용
  Result := nil;
end;

{ ---- 스키마 ---- }

procedure TJsonDataSet.InferFieldDefs;
type
  TInferClass = (
    icNone,
    icInt,
    icFloat,
    icBool,
    icDate,
    icStr,
    icText,   // jdtObject/jdtArray 직렬화 텍스트
    icMixed
  );
  TColInfo = record
    Name: string;
    Cls: TInferClass;
    MaxLen: Integer;
    AllIso: Boolean;   // 문자열 값 전부 ISO8601 인지(icStr 전용)
    HasValue: Boolean;
  end;
var
  LCols: TList<TColInfo>;
  LByName: TDictionary<string, Integer>;
begin
  LCols := TList<TColInfo>.Create;
  LByName := TDictionary<string, Integer>.Create;
  try
    var LSample := FArray.Count;
    if (FSchemaSampleCount > 0) and (FSchemaSampleCount < LSample) then
    begin
      LSample := FSchemaSampleCount;
    end;

    for var I := 0 to LSample - 1 do
    begin
      // 항목이 오브젝트가 아니면(스칼라/null) 추론에서 제외
      if FArray.Types[I] <> jdtObject then
      begin
        Continue;
      end;

      var LObj := FArray.O[I];
      if not Assigned(LObj) then
      begin
        Continue;
      end;

      for var K := 0 to LObj.Count - 1 do
      begin
        var LColIdx: Integer;
        if not LByName.TryGetValue(LObj.Names[K], LColIdx) then
        begin
          var LNew := Default(TColInfo);
          LNew.Name := LObj.Names[K];
          LNew.Cls := icNone;
          LNew.AllIso := True;
          LColIdx := LCols.Add(LNew);
          LByName.Add(LNew.Name, LColIdx);
        end;

        var LItem := LObj.Items[K];
        if LItem.IsNull then
        begin
          Continue;
        end;

        var LCol := LCols[LColIdx];
        LCol.HasValue := True;

        // 값의 타입 클래스 판정 + 텍스트 길이 추적(혼합/문자열 폴백 사이징용)
        var LCls: TInferClass;
        var LLen: Integer;
        case LItem.Typ of
          jdtInt, jdtLong, jdtULong:
            begin
              LCls := icInt;
              LLen := Length(LItem.Value);
            end;
          jdtFloat:
            begin
              LCls := icFloat;
              LLen := Length(LItem.Value);
            end;
          jdtBool:
            begin
              LCls := icBool;
              LLen := 5;
            end;
          jdtDateTime, jdtUtcDateTime:
            begin
              LCls := icDate;
              LLen := 24;
            end;
          jdtString:
            begin
              LCls := icStr;
              var LStr := LItem.Value;
              LLen := Length(LStr);
              if LCol.AllIso then
              begin
                var LDummy: TDateTime;
                LCol.AllIso := TryISO8601ToDate(LStr, LDummy, True);
              end;
            end;
          jdtArray:
            begin
              LCls := icText;
              LLen := Length(LItem.ArrayValue.ToJSON);
            end;
          jdtObject:
            begin
              LCls := icText;
              LLen := Length(LItem.ObjectValue.ToJSON);
            end;
        else
          Continue;
        end;

        if LLen > LCol.MaxLen then
        begin
          LCol.MaxLen := LLen;
        end;

        if LCol.Cls = icNone then
        begin
          LCol.Cls := LCls;
        end
        else
        if LCol.Cls <> LCls then
        begin
          LCol.Cls := icMixed;   // 서로 다른 타입 클래스 혼합 → 문자열 폴백
        end;

        LCols[LColIdx] := LCol;
      end;
    end;

    // FieldDefs 생성 — 최초 등장 순서 유지
    FieldDefs.Clear;
    for var C := 0 to LCols.Count - 1 do
    begin
      var LCol := LCols[C];
      var LType := ftWideString;
      var LSize := EnsureRange(LCol.MaxLen, CInferMinStrSize, CInferMaxStrSize);
      case LCol.Cls of
        icInt:
          begin
            LType := ftLargeint;
            LSize := 0;
          end;
        icFloat:
          begin
            LType := ftFloat;
            LSize := 0;
          end;
        icBool:
          begin
            LType := ftBoolean;
            LSize := 0;
          end;
        icDate:
          begin
            LType := ftDateTime;
            LSize := 0;
          end;
        icStr:
          begin
            if FDetectIso8601Dates and LCol.HasValue and LCol.AllIso then
            begin
              LType := ftDateTime;
              LSize := 0;
            end;
          end;
      end;

      FieldDefs.Add(LCol.Name, LType, LSize);
    end;
  finally
    LByName.Free;
    LCols.Free;
  end;
end;

procedure TJsonDataSet.InternalInitFieldDefs;
begin
  // 사용자 FieldDefs 우선 — Open 전 정의돼 있으면 그대로 사용(추론 산물이면 재추론)
  if (FieldDefs.Count > 0) and not FFieldDefsInferred then
  begin
    Exit;
  end;

  // 부착 전 FieldDefs.Update 등 RTL 경유 호출 방어 — 추론 원본이 없으면 아무것도 하지 않음
  if not Assigned(FArray) then
  begin
    Exit;
  end;

  InferFieldDefs;
  FFieldDefsInferred := True;
end;

{ ---- 커서 골격 (TMemDataset 이식) ---- }

function TJsonDataSet.GetRecordSize: Word;
begin
  Result := SizeOf(Int64);   // payload — RecInfo 는 TDataSet 표준 외에 별도
end;

function TJsonDataSet.GetRecordCount: Integer;
begin
  Result := FView.Count;
end;

function TJsonDataSet.GetRecord(Buffer: TRecBuf; GetMode: TGetMode; DoCheck: Boolean): TGetResult;
begin
  if FView.Count = 0 then
  begin
    Exit(grEOF);
  end;

  case GetMode of
    gmCurrent:
      if (FCurrentRecord < 0) or (FCurrentRecord >= FView.Count) then
      begin
        Exit(grError);
      end;
    gmNext:
      begin
        Inc(FCurrentRecord);
        if FCurrentRecord >= FView.Count then
        begin
          FCurrentRecord := FView.Count;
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

  var LItemIdx := FView[FCurrentRecord];
  var LP := PRowBuffer(Pointer(Buffer));
  LP.Row := LItemIdx;
  LP.BookmarkFlag := bfCurrent;
  LP.Bookmark := LItemIdx;
  Result := grOK;

  GetCalcFields(Buffer);   // 계산 필드가 없으면 바로 돌아온다
end;

procedure TJsonDataSet.InternalFirst;
begin
  FCurrentRecord := -1;
end;

procedure TJsonDataSet.InternalLast;
begin
  FCurrentRecord := FView.Count;
end;

procedure TJsonDataSet.InternalGotoBookmark(Bookmark: TBookmark);
begin
  if Length(Bookmark) < SizeOf(Int64) then
  begin
    Exit;
  end;

  var LItemIdx := PInt64(@Bookmark[0])^;
  for var I := 0 to FView.Count - 1 do
  begin
    if FView[I] = LItemIdx then
    begin
      FCurrentRecord := I;
      Exit;
    end;
  end;

  FCurrentRecord := -1;
end;

procedure TJsonDataSet.InternalSetToRecord(Buffer: TRecBuf);
begin
  var LItemIdx := PRowBuffer(Pointer(Buffer)).Bookmark;
  for var I := 0 to FView.Count - 1 do
  begin
    if FView[I] = LItemIdx then
    begin
      FCurrentRecord := I;
      Exit;
    end;
  end;

  FCurrentRecord := -1;
end;

function TJsonDataSet.GetBookmarkFlag(Buffer: TRecBuf): TBookmarkFlag;
begin
  Result := PRowBuffer(Pointer(Buffer)).BookmarkFlag;
end;

procedure TJsonDataSet.SetBookmarkFlag(Buffer: TRecBuf; Value: TBookmarkFlag);
begin
  PRowBuffer(Pointer(Buffer)).BookmarkFlag := Value;
end;

procedure TJsonDataSet.GetBookmarkData(Buffer: TRecBuf; Data: TBookmark);
begin
  if Length(Data) >= SizeOf(Int64) then
  begin
    PInt64(@Data[0])^ := PRowBuffer(Pointer(Buffer)).Bookmark;
  end;
end;

procedure TJsonDataSet.SetBookmarkData(Buffer: TRecBuf; Data: TBookmark);
begin
  if Length(Data) >= SizeOf(Int64) then
  begin
    PRowBuffer(Pointer(Buffer)).Bookmark := PInt64(@Data[0])^;
  end;
end;

function TJsonDataSet.CompareBookmarks(Bookmark1, Bookmark2: TBookmark): Integer;
begin
  if (Length(Bookmark1) < SizeOf(Int64)) or (Length(Bookmark2) < SizeOf(Int64)) then
  begin
    Exit(0);
  end;

  var LV1 := PInt64(@Bookmark1[0])^;
  var LV2 := PInt64(@Bookmark2[0])^;
  Result := System.Math.CompareValue(LV1, LV2);
end;

function TJsonDataSet.BookmarkValid(Bookmark: TBookmark): Boolean;
begin
  if (Length(Bookmark) < SizeOf(Int64)) or not Assigned(FArray) then
  begin
    Exit(False);
  end;

  var LV := PInt64(@Bookmark[0])^;
  Result := (LV >= 0) and (LV < FArray.Count);
end;

procedure TJsonDataSet.SetRecNo(Value: Integer);
begin
  if (Value < 1) or (Value > FView.Count) then
  begin
    Exit;
  end;

  CheckBrowseMode;
  DoBeforeScroll;
  FCurrentRecord := Value - 1;
  Resync([rmCenter]);
  DoAfterScroll;
end;

function TJsonDataSet.GetRecNo: Integer;
begin
  if LookedRecNo > 0 then
  begin
    Exit(LookedRecNo);
  end;

  if (FCurrentRecord < 0) or (FCurrentRecord >= FView.Count) then
  begin
    Result := 0;
  end
  else
  begin
    Result := FCurrentRecord + 1;
  end;
end;

function TJsonDataSet.GetCanModify: Boolean;
begin
  Result := (not FReadOnly) and Assigned(FArray);
end;

function TJsonDataSet.IsCursorOpen: Boolean;
begin
  Result := FCursorOpen;
end;

procedure TJsonDataSet.InternalHandleException;
begin
  // RTL 기본 팝업 억제 — 예외는 호출자 흐름으로 전파
end;

procedure TJsonDataSet.InternalOpen;
begin
  if not Assigned(FArray) then
  begin
    raise EDatabaseError.Create(SRes(@SOpenNoAttachedJson));
  end;

  InternalInitFieldDefs;
  // DefaultFields(deprecated) 대체: 디자인타임 영속 필드가 없으면 런타임 자동 생성
  if not (lcPersistent in Fields.LifeCycles) then
  begin
    CreateFields;
  end;

  ReadyInternalCalcFields;
  BindFields(True);
  FCurrentRecord := -1;
  FCursorOpen := True;
  FCalcRows.Clear;
  CalcInternalRows(0, FArray.Count - 1, True);   // 정렬·필터가 읽기 전에

  // Open 전에 설정된 IndexFieldNames 를 이 시점(FieldDefs 확정 후)에 해석
  FSortKeys := ParseIndexFieldNames(FIndexFieldNames);
  RebuildView;
end;

procedure TJsonDataSet.InternalClose;
begin
  BindFields(False);
  if lcAutomatic in Fields.LifeCycles then
  begin
    DestroyFields;
  end;

  FCursorOpen := False;
  FView.Clear;
  FSortKeys := nil;
  FCalcRows.Clear;
  FInternalCalc := nil;
  DropInternalCalcDefs;

  // 추론 산물 FieldDefs 는 비움 — 다음 Open 에서 (새 DOM 기준) 재추론
  if FFieldDefsInferred then
  begin
    FieldDefs.Clear;
    FFieldDefsInferred := False;
  end;
end;

function TJsonDataSet.CreateBlobStream(Field: TField; Mode: TBlobStreamMode): TStream;
begin
  if (Mode <> bmRead) and not (State in dsEditModes + [dsInternalCalc]) then
  begin
    DatabaseError(SNotEditing, Self);
  end;

  Result := TJsonBlobStream.Create(Self, Field, Mode);
end;

function TJsonDataSet.GetCellText(AField: TField; out AText: string): Boolean;
begin
  AText := '';
  Result := False;
  if not FCursorOpen then
  begin
    Exit;
  end;

  var LEditValue: Variant;
  var LEdited: Boolean;
  if ReadsEdit(AField, LEditValue, LEdited) then
  begin
    if LEdited and not (VarIsNull(LEditValue) or VarIsEmpty(LEditValue)) then
    begin
      AText := VarToStr(LEditValue);
      Exit(True);
    end;

    if LEdited or FEditNew then
    begin
      Exit;
    end;
  end;

  var LItem := CurrentItem(AField);
  if not Assigned(LItem) then
  begin
    Exit;
  end;

  case LItem.Typ of
    jdtArray:
      begin
        AText := LItem.ArrayValue.ToJSON;
      end;
    jdtObject:
      begin
        AText := LItem.ObjectValue.ToJSON;
      end;
  else
    AText := LItem.Value;
  end;

  Result := True;
end;

procedure TJsonDataSet.StoreEditValue(AField: TField; const AValue: Variant);
begin
  if State = dsInternalCalc then
  begin
    StoreInternalCalc(AField, AValue);
    Exit;
  end;

  var LBefore: Variant;
  var LHadValue := FEditRow.TryGetValue(AField.FieldName, LBefore);
  FEditRow.AddOrSetValue(AField.FieldName, AValue);
  try
    ValidateNewValue(AField);
    if FEditActive then
    begin
      CheckFieldConstraint(AField);
    end;
  except
    if FEditActive then
    begin
      if LHadValue then
        FEditRow.AddOrSetValue(AField.FieldName, LBefore)
      else
        FEditRow.Remove(AField.FieldName);
    end;

    raise;
  end;

  // OnValidate 가 편집을 끝냈으면(Cancel) 알릴 변경이 없다
  if not FEditActive then
  begin
    Exit;
  end;

  SetModified(True);
  DataEvent(deFieldChange, NativeInt(AField));
end;

procedure TJsonDataSet.ReplaceCurrentRowValues(ASrc: TJsonObject);
begin
  CheckActive;
  // 주의: CheckBrowseMode 를 쓰지 않는다 — 그것은 편집 중인 행을 조용히 Post 해 버려, 사용자의 미확정 값과
  //   서버 값이 한 행에서 섞인다. 편집 중이면 부르는 쪽의 순서 오류이므로 예외로 알린다.
  if State in dsEditModes then
  begin
    raise EDatabaseError.Create(SRes(@SReplaceRowWhileEditing));
  end;

  if not Assigned(ASrc) or IsEmpty then
  begin
    Exit;
  end;

  // 주의: FCurrentRecord 가 아니라 활성 버퍼에서 읽는다 — Resync 뒤 내부 커서는 활성 행이 아닐 수 있다.
  var LItemIdx := Integer(PRowBuffer(Pointer(ActiveBuffer)).Row);
  var LObj := GetItemObject(LItemIdx);
  if not Assigned(LObj) then
  begin
    raise EDatabaseError.Create(SRes(@SPostTargetNotObject));
  end;

  TakeValues(LObj, ASrc);
  CalcInternalRows(LItemIdx, LItemIdx, False);

  if (Length(FSortKeys) > 0) or Filtered or Assigned(OnFilterRecord) then
  begin
    RebuildView;
  end;

  var LPos := FView.IndexOf(LItemIdx);
  if LPos >= 0 then
  begin
    FCurrentRecord := LPos;
  end
  else
  if FCurrentRecord >= FView.Count then
  begin
    FCurrentRecord := FView.Count - 1;   // 필터로 빠졌으면 마지막 행에 선다(InternalPost 와 같은 규칙)
  end;

  Resync([]);
end;

{ ---- 편집 (write-through) ---- }

procedure TJsonDataSet.InternalEdit;
begin
  if (FCurrentRecord < 0) or (FCurrentRecord >= FView.Count) then
  begin
    Exit;
  end;

  FEditRow.Clear;
  FEditActive := True;
  FEditNew := False;
end;

procedure TJsonDataSet.InternalInsert;
begin
  FEditRow.Clear;
  FEditActive := True;
  FEditNew := True;
end;

procedure TJsonDataSet.DoOnNewRecord;
begin
  AssignDefaultExpressions(Self);
  CalcInternalOfEdit;
  inherited;
end;

procedure TJsonDataSet.InternalCancel;
begin
  // Post 이전에는 DOM 을 전혀 건드리지 않는다(편집 버퍼 FEditRow 에만 누적) — 롤백할 것이 없다
  FEditRow.Clear;
  FEditActive := False;
end;

function TJsonDataSet.LeavesToServer(AField: TField): Boolean;
begin
  Result := False;
end;

procedure TJsonDataSet.CheckRequiredFields;
begin
  for var I := 0 to FieldCount - 1 do
  begin
    var LField := Fields[I];
    if not LField.Required or LField.ReadOnly or (LField.FieldKind <> fkData) or (LField.DataType = ftAutoInc) or
       not LField.IsNull then
    begin
      Continue;
    end;

    if FEditRow.ContainsKey(LField.FieldName) or not LeavesToServer(LField) then
    begin
      DatabaseErrorFmt(SNeedField, [LField.DisplayName], Self);
    end;
  end;
end;

procedure TJsonDataSet.InternalPost;
begin
  CalcInternalOfEdit;
  CheckRequiredFields;
  CheckRowConstraints(Self);
  case State of
    dsInsert:
      begin
        var LObj := FArray.AddObject;   // 배열 말미에 새 빈 오브젝트 추가(Insert/Append 모두 v1 은 말미 추가)
        try
          ApplyEditRowToObject(LObj);
        except
          // 실패 시 방금 추가한 빈 오브젝트를 되돌려 엔진 일관성을 유지한다
          FArray.Delete(FArray.Count - 1);
          raise;
        end;

        var LNewItemIdx := FArray.Count - 1;
        FInserted.Add(LObj);

        if FAppendBatchDepth > 0 then
        begin
          // 정렬·필터 재적용은 EndAppendBatch 가 한 번에 한다 — 그때까지는 뷰 끝에 둔다.
          FView.Add(LNewItemIdx);
          FCurrentRecord := FView.Count - 1;
          FAppendBatchLastItem := LNewItemIdx;
          if (Length(FSortKeys) > 0) or Filtered or Assigned(OnFilterRecord) then
          begin
            FAppendBatchDirty := True;
          end;
        end
        else
        begin
          RebuildViewAfterAppend(LNewItemIdx);
        end;
      end;
    dsEdit:
      begin
        if (FCurrentRecord < 0) or (FCurrentRecord >= FView.Count) then
        begin
          Exit;
        end;

        var LItemIdx := FView[FCurrentRecord];
        var LObj := GetItemObject(LItemIdx);
        if not Assigned(LObj) then
        begin
          raise EDatabaseError.Create(SRes(@SPostTargetNotObject));
        end;

        { 서버로 가지 않는 필드만 고쳤으면 변경이 아니다 }
        var LChanges := FEditRow.Count = 0;
        for var LName in FEditRow.Keys do
        begin
          LChanges := LChanges or not IsInternalCalc(LName);
        end;

        { 처음 고치기 전 값을 남긴다 — 수정을 보낼 때 「바뀐 필드」와 키(키가 바뀐 경우)를 알려고. 갓 추가한 행은 원래가 없다. }
        if LChanges and not FInserted.Contains(LObj) and not FOriginals.ContainsKey(LObj) then
        begin
          FOriginals.Add(LObj, LObj.Clone);
        end;

        ApplyEditRowToObject(LObj);

        if LChanges and not FInserted.Contains(LObj) and not FUpdated.Contains(LObj) then
        begin
          FUpdated.Add(LObj);   // 삽입 직후 수정(inserted 유지)은 제외 — 이미 FInserted 에 있음
        end;

        // 정렬/필터 활성 시 편집으로 위치가 바뀔 수 있음 — 뷰 재계산 + 커서가 행을 따라감
        if (Length(FSortKeys) > 0) or Filtered or Assigned(OnFilterRecord) then
        begin
          RebuildView;
          var LPos := FView.IndexOf(LItemIdx);
          if LPos >= 0 then
          begin
            FCurrentRecord := LPos;
          end
          else
          if FCurrentRecord >= FView.Count then
          begin
            FCurrentRecord := FView.Count - 1;
          end;
        end;
      end;
  end;

  FEditRow.Clear;
  FEditActive := False;
end;

procedure TJsonDataSet.InternalDelete;
begin
  if (FCurrentRecord < 0) or (FCurrentRecord >= FView.Count) then
  begin
    Exit;
  end;

  var LItemIdx := FView[FCurrentRecord];

  // 묶음 중이면 커서가 따라갈 마지막 추가 항목의 인덱스도 함께 당긴다.
  if FAppendBatchDepth > 0 then
  begin
    if LItemIdx = FAppendBatchLastItem then
    begin
      FAppendBatchLastItem := -1;
    end
    else
    if LItemIdx < FAppendBatchLastItem then
    begin
      Dec(FAppendBatchLastItem);
    end;
  end;

  // 배열에서 물리 제거 + 소유권 이관 — 오브젝트/배열 항목이면 Extract, 스칼라/null 이면 nil 반환.
  //   어느 쪽이든 Extract 내부에서 Delete(Index) 가 수행되어 배열이 물리적으로 줄어든다.
  var LExtracted := FArray.Extract(LItemIdx);
  if Assigned(LExtracted) then
  begin
    if LExtracted is TJsonObject then
    begin
      var LObj := TJsonObject(LExtracted);
      if FInserted.Contains(LObj) then
      begin
        // 갓 삽입한 행을 다시 삭제 = insert→delete phantom. 서버에 전송된 적 없으므로 deleted 로
        //   추적하지 않고 조용히 해제한다(FInserted 에서도 제외).
        FInserted.Remove(LObj);
        FCalcRows.Remove(LObj);
        LObj.Free;
      end
      else
      begin
        FUpdated.Remove(LObj);   // 존재하지 않으면 no-op — 삭제되므로 수정 추적은 무의미
        FDeleted.Add(LObj);      // ChangesToJson 계약을 위해 어댑터가 보관(소유권 이관받음)
      end;
    end
    else
    begin
      LExtracted.Free;   // 배열 항목 등 — 변경 추적 대상 아님, 소유권만 이관받아 즉시 해제(누수 방지)
    end;
  end;

  // 주의: 배열 인덱스 시프트: 삭제된 항목보다 뒤에 있던 항목들의 ItemIdx 가 전부 1씩 당겨진다 —
  //   증분 보정 대신 뷰 전체를 재구성한다(유닛 상단 doc 의 "삭제 후 북마크 재검증" 계약 참조).
  RebuildView;

  if FCurrentRecord >= FView.Count then
  begin
    FCurrentRecord := FView.Count - 1;
  end;
end;

procedure TJsonDataSet.BeginAppendBatch;
begin
  if FAppendBatchDepth = 0 then
  begin
    FAppendBatchLastItem := -1;
  end;

  Inc(FAppendBatchDepth);
end;

procedure TJsonDataSet.EndAppendBatch;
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
  if not FCursorOpen then
  begin
    Exit;
  end;

  // 하나씩 붙였을 때와 같은 최종 상태 — 뷰 전체를 다시 짓고 커서는 마지막 추가 행을 따라간다.
  RebuildView;
  var LPos := -1;
  if FAppendBatchLastItem >= 0 then
  begin
    LPos := FView.IndexOf(FAppendBatchLastItem);
  end;

  if LPos >= 0 then
  begin
    FCurrentRecord := LPos;
  end
  else
  begin
    FCurrentRecord := FView.Count - 1;
  end;

  if Active and (State = dsBrowse) then
  begin
    Resync([]);
  end;
end;

procedure TJsonDataSet.RebuildViewAfterAppend(AItemIdx: Integer);
begin
  if (Length(FSortKeys) > 0) or Filtered or Assigned(OnFilterRecord) then
  begin
    RebuildView;
    var LPos := FView.IndexOf(AItemIdx);
    if LPos >= 0 then
    begin
      FCurrentRecord := LPos;
    end
    else
    begin
      FCurrentRecord := FView.Count - 1;
    end;
  end
  else
  begin
    FView.Add(AItemIdx);
    FCurrentRecord := FView.Count - 1;
  end;
end;

procedure TJsonDataSet.ApplyEditRowToObject(AObj: TJsonObject);
begin
  // 주의: 먼저 전부 바꿔 보고 그다음 쓴다 — 한 칸이 실패해 예외가 나도 DOM 은 그대로다.
  //   (바로 쓰면 앞 칸이 이미 기록된 채 예외가 나서 반쯤 고친 행이 남는다.)
  var LWrites: TArray<TPendingWrite> := [];
  for var LPair in FEditRow do
  begin
    var LField := FindField(LPair.Key);
    if not Assigned(LField) then
    begin
      Continue;   // 필드 목록에 없는 키(방어적) — 무시
    end;

    LWrites := LWrites + [ToPendingWrite(LField, LPair.Value, LField.FieldKind = fkData)];
  end;

  for var LWrite in LWrites do
  begin
    WritePending(if IsInternalCalc(LWrite.Name) then CalcRowOf(AObj) else AObj, LWrite);
  end;
end;

procedure TJsonDataSet.WritePending(AObj: TJsonObject; const AWrite: TPendingWrite);
begin
  case AWrite.Kind of
    pwkNull:
      begin
        AObj.Values[AWrite.Name] := Null;   // 명시적 null 기록(JDO 표현 = jdtObject + FObj=nil)
      end;
    pwkString:
      begin
        AObj.S[AWrite.Name] := AWrite.S;
      end;
    pwkInt:
      begin
        AObj.L[AWrite.Name] := AWrite.I;
      end;
    pwkCurrency:
      begin
        AObj.C[AWrite.Name] := AWrite.C;
      end;
    pwkFloat:
      begin
        AObj.F[AWrite.Name] := AWrite.F;
      end;
    pwkBool:
      begin
        AObj.B[AWrite.Name] := AWrite.B;
      end;
  end;
end;

function TJsonDataSet.ToPendingWrite(AField: TField; const AValue: Variant; AForServer: Boolean): TPendingWrite;
begin
  Result := Default(TPendingWrite);
  Result.Name := AField.FieldName;
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    Result.Kind := pwkNull;
    Exit;
  end;

  var LType := AField.DataType;
  // 블롭 값은 편집 버퍼에 이미 글(text·json) 또는 base64 글(bytes)로 들어 있다.
  if IsStringType(LType) or IsJsonBlobType(LType) then
  begin
    Result.Kind := pwkString;
    Result.S := VarToStr(AValue);
    Exit;
  end;

  if IsIntegerType(LType) then
  begin
    Result.Kind := pwkInt;
    Result.I := AValue;
    Exit;
  end;

  if IsFloatType(LType) and (VarType(AValue) = varCurrency) then
  begin
    Result.Kind := pwkCurrency;
    Result.C := AValue;
    Exit;
  end;

  if IsFloatType(LType) then
  begin
    Result.Kind := pwkFloat;
    Result.F := AValue;
    Exit;
  end;

  if IsDecimalType(LType) then
  begin
    var LText := '';
    var LBcd: TBcd;
    try
      LBcd := VarToBcd(AValue);
      if VarType(AValue) = varCurrency then
        LText := CurrToStr(AValue, TFormatSettings.Invariant)   // 소수 끝의 0 을 붙이지 않는다
      else
        LText := BcdToStr(LBcd, TFormatSettings.Invariant);
    except
      // 변환 실패는 셋 중 어느 것으로도 온다 — 값의 Variant 종류에 따라 VarToBcd 가 던지는 예외가 다르다.
      on E: EVariantError do
      begin
        raise EDatabaseError.Create(SRes(@SPostDecimalNotNumber, [AField.FieldName]));
      end;
      on E: EConvertError do
      begin
        raise EDatabaseError.Create(SRes(@SPostDecimalNotNumber, [AField.FieldName]));
      end;
      on E: EBcdException do
      begin
        raise EDatabaseError.Create(SRes(@SPostDecimalNotNumber, [AField.FieldName]));
      end;
    end;

    if FDecimalAsString or not AForServer then
    begin
      Result.Kind := pwkString;   // 정확한 10진 문자열 — 자릿수 한도 없음
      Result.S := LText;
      Exit;
    end;

    if SignificantDigits(LText) > CMaxExactDecimalDigits then
    begin
      // 금액이면 JSON 숫자로 정확히 나간다(TJsonObject.C)
      var LAmount: Currency;
      if BCDToCurr(LBcd, LAmount) and (BcdCompare(CurrToBCD(LAmount), LBcd) = 0) then
      begin
        Result.Kind := pwkCurrency;
        Result.C := LAmount;
        Exit;
      end;

      raise EDatabaseError.Create(SRes(@SPostDecimalTooPrecise, [AField.FieldName, LText]));
    end;

    Result.Kind := pwkFloat;
    Result.F := StrToFloat(LText, TFormatSettings.Invariant);
    Exit;
  end;

  if IsDateTimeType(LType) then
  begin
    Result.Kind := pwkString;
    Result.S := DateTimeToContractText(LType, VarToDateTime(AValue));
    Exit;
  end;

  if LType = ftBoolean then
  begin
    Result.Kind := pwkBool;
    Result.B := AValue;
    Exit;
  end;

  raise EDatabaseError.Create(SRes(@SPostFieldTypeEditNotSupported, [AField.FieldName]));
end;

function TJsonDataSet.BufferToVariant(AField: TField; const ABuffer: TValueBuffer): Variant;
begin
  if IsStringType(AField.DataType) then
  begin
    Result := string(PChar(@ABuffer[0]));
  end
  else
  if IsIntegerType(AField.DataType) then
  begin
    case AField.DataType of
      ftLargeInt:
        Result := PInt64(@ABuffer[0])^;
      ftSmallint:
        Result := PSmallInt(@ABuffer[0])^;
      ftWord:
        Result := PWord(@ABuffer[0])^;
      ftByte:
        Result := PByte(@ABuffer[0])^;
      ftShortint:
        Result := PShortInt(@ABuffer[0])^;
      ftLongWord:
        Result := PCardinal(@ABuffer[0])^;
    else
      // ftInteger / ftAutoInc — 4바이트
      Result := PInteger(@ABuffer[0])^;
    end;
  end
  else
  if IsFloatType(AField.DataType) then
  begin
    if AField.DataType = Data.DB.ftSingle then
    begin
      Result := PSingle(@ABuffer[0])^;
    end
    else
    begin
      Result := PDouble(@ABuffer[0])^;
    end;
  end
  else
  if IsDateTimeType(AField.DataType) then
  begin
    case AField.DataType of
      ftDate:
        begin
          var LTS: TTimeStamp;
          LTS.Date := PInteger(@ABuffer[0])^;
          LTS.Time := 0;
          Result := TimeStampToDateTime(LTS);
        end;
      ftTime:
        Result := PInteger(@ABuffer[0])^ / MSecsPerDay;
      ftTimeStamp:
        Result := SQLTimeStampToDateTime(PSQLTimeStamp(@ABuffer[0])^);
    else
      Result := TimeStampToDateTime(MSecsToTimeStamp(PDouble(@ABuffer[0])^));
    end;
  end
  else
  if IsDecimalType(AField.DataType) then
  begin
    if AField.DataType = ftBCD then
      Result := PCurrency(@ABuffer[0])^   // TBCDField 의 버퍼는 Currency(DataSize 8)
    else
      Result := VarFMTBcdCreate(PBcd(@ABuffer[0])^);
  end
  else
  if AField.DataType = ftBoolean then
  begin
    Result := PWordBool(@ABuffer[0])^;
  end
  else
  begin
    Result := Null;   // 블롭은 CreateBlobStream 이 다룬다 — 여기는 그 밖의 미지원 타입
  end;
end;

function TJsonDataSet.WriteVariantToBuffer(const AValue: Variant; AField: TField; var ABuffer: TValueBuffer): Boolean;
begin
  Result := False;
  if VarIsNull(AValue) or VarIsEmpty(AValue) then
  begin
    Exit;
  end;

  Result := True;
  if ABuffer = nil then
  begin
    Exit;   // null 여부 프로브
  end;

  try
    if IsStringType(AField.DataType) then
    begin
      var LStr := VarToStr(AValue);
      var LLen := Length(LStr);
      var LMaxChars := (Length(ABuffer) div SizeOf(Char)) - 1;
      if (LMaxChars >= 0) and (LLen > LMaxChars) then
      begin
        LLen := LMaxChars;
      end;

      FillChar(ABuffer[0], (LLen + 1) * SizeOf(Char), 0);
      if LLen > 0 then
      begin
        Move(PChar(LStr)^, ABuffer[0], LLen * SizeOf(Char));
      end;
    end
    else
    if IsIntegerType(AField.DataType) then
    begin
      var LI64: Int64 := AValue;
      case AField.DataType of
        ftLargeInt:
          PInt64(@ABuffer[0])^ := LI64;
        ftSmallint:
          if (LI64 >= Low(SmallInt)) and (LI64 <= High(SmallInt)) then
          begin
            PSmallInt(@ABuffer[0])^ := SmallInt(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftWord:
          if (LI64 >= 0) and (LI64 <= High(Word)) then
          begin
            PWord(@ABuffer[0])^ := Word(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftByte:
          if (LI64 >= 0) and (LI64 <= High(Byte)) then
          begin
            PByte(@ABuffer[0])^ := Byte(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftShortint:
          if (LI64 >= Low(ShortInt)) and (LI64 <= High(ShortInt)) then
          begin
            PShortInt(@ABuffer[0])^ := ShortInt(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftLongWord:
          if (LI64 >= 0) and (LI64 <= High(Cardinal)) then
          begin
            PCardinal(@ABuffer[0])^ := Cardinal(LI64);
          end
          else
          begin
            Exit(False);
          end;
      else
        // ftInteger / ftAutoInc — 4바이트
        if (LI64 >= Low(Integer)) and (LI64 <= High(Integer)) then
        begin
          PInteger(@ABuffer[0])^ := Integer(LI64);
        end
        else
        begin
          Exit(False);
        end;
      end;
    end
    else
    if IsFloatType(AField.DataType) then
    begin
      var LD: Double := AValue;
      if AField.DataType = Data.DB.ftSingle then
      begin
        if (LD >= -3.4028234663852886E+38) and (LD <= 3.4028234663852886E+38) then
        begin
          PSingle(@ABuffer[0])^ := LD;
        end
        else
        begin
          Exit(False);
        end;
      end
      else
      begin
        PDouble(@ABuffer[0])^ := LD;
      end;
    end
    else
    if IsDateTimeType(AField.DataType) then
    begin
      var LDt: TDateTime := VarToDateTime(AValue);
      case AField.DataType of
        ftDate:
          PInteger(@ABuffer[0])^ := DateTimeToTimeStamp(LDt).Date;
        ftTime:
          PInteger(@ABuffer[0])^ := DateTimeToTimeStamp(LDt).Time;
        ftTimeStamp:
          PSQLTimeStamp(@ABuffer[0])^ := DateTimeToSQLTimeStamp(LDt);
      else
        PDouble(@ABuffer[0])^ := TimeStampToMSecs(DateTimeToTimeStamp(LDt));
      end;
    end
    else
    if IsDecimalType(AField.DataType) then
    begin
      if AField.DataType = ftBCD then
        PCurrency(@ABuffer[0])^ := VarAsType(AValue, varCurrency)   // TBCDField 의 버퍼는 Currency(DataSize 8)
      else
        PBcd(@ABuffer[0])^ := VarToBcd(AValue);
    end
    else
    if AField.DataType = ftBoolean then
    begin
      PWordBool(@ABuffer[0])^ := Boolean(AValue);
    end
    else
    begin
      Result := False;   // 미지원 필드 타입(v1) — Null 표시
    end;
  except
    on EVariantError do
    begin
      Result := False;
    end;
    on EConvertError do
    begin
      Result := False;
    end;
  end;
end;

function TJsonDataSet.GetChangeCount: Integer;
begin
  Result := FInserted.Count + FUpdated.Count + FDeleted.Count;
end;

function TJsonDataSet.ChangesToJson: TJsonObject;
begin
  Result := TJsonObject.Create;
  try
    var LIns := Result.A['inserted'];
    for var LObj in FInserted.ToArray do
    begin
      LIns.Add(SentCopy(LObj));
    end;

    var LUpd := Result.A['updated'];
    for var LObj in FUpdated.ToArray do
    begin
      LUpd.Add(SentCopy(LObj));
    end;

    var LDel := Result.A['deleted'];
    for var LObj in FDeleted do
    begin
      LDel.Add(SentCopy(LObj));
    end;
  except
    Result.Free;
    raise;
  end;
end;

procedure TJsonDataSet.ClearChanges;
begin
  for var LObj in FDeleted do
  begin
    FCalcRows.Remove(LObj);
    LObj.Free;
  end;

  FDeleted.Clear;
  FInserted.Clear;
  FUpdated.Clear;
  FOriginals.Clear;
end;

{ ---- 종류별 저장 ---- }

function TJsonDataSet.KeyFieldNames: TArray<string>;
begin
  Result := nil;
  for var S in FKeyFields.Split([';', ','], TStringSplitOptions.ExcludeEmpty) do
  begin
    Result := Result + [Trim(S)];
  end;

  if Length(Result) > 0 then
  begin
    Exit;
  end;

  for var I := 0 to FieldCount - 1 do
  begin
    if pfInKey in Fields[I].ProviderFlags then
    begin
      Result := Result + [Fields[I].FieldName];
    end;
  end;
end;

function TJsonDataSet.HasPerKindSave: Boolean;
begin
  Result := (FInsertServiceId <> '') or (FUpdateServiceId <> '') or (FDeleteServiceId <> '');
end;

function TJsonDataSet.ChangedObjects(AKind: TSaveKind): TArray<TJsonObject>;
begin
  case AKind of
    skInsert:
      begin
        Result := FInserted.ToArray;
      end;
    skUpdate:
      begin
        Result := FUpdated.ToArray;
      end;
  else
    Result := FDeleted.ToArray;
  end;
end;

function TJsonDataSet.KeyObjectOf(AObj: TJsonObject; const AKeys: TArray<string>): TJsonObject;
begin
  { 원래 값이 있으면 그것으로 — 키를 고친 행도 서버는 옛 키로 찾는다. }
  var LSrc := AObj;
  var LOrig: TJsonObject;
  if FOriginals.TryGetValue(AObj, LOrig) then
  begin
    LSrc := LOrig;
  end;

  Result := TJsonObject.Create;
  for var K in AKeys do
  begin
    if LSrc.Contains(K) then
    begin
      Result.Values[K] := LSrc.Values[K];
    end;
  end;
end;

function TJsonDataSet.PayloadOf(AKind: TSaveKind; AObj: TJsonObject; const AKeys: TArray<string>): TJsonObject;
begin
  case AKind of
    skInsert:
      begin
        Result := SentCopy(AObj);
      end;
    skDelete:
      begin
        Result := TJsonObject.Create;
        Result.O['key'] := KeyObjectOf(AObj, AKeys);
      end;
  else
    begin
      Result := TJsonObject.Create;
      Result.O['key'] := KeyObjectOf(AObj, AKeys);
      var LValues := Result.O['values'];
      var LOrig: TJsonObject;
      if not FOriginals.TryGetValue(AObj, LOrig) then
      begin
        LOrig := nil;
      end;

      { 바뀐 필드 — 지금 값과 원래 값의 이름을 모두 본다(지운 필드도 바뀐 것). }
      var LNames := TList<string>.Create;
      try
        for var I := 0 to AObj.Count - 1 do
        begin
          LNames.Add(AObj.Names[I]);
        end;

        if Assigned(LOrig) then
        begin
          for var I := 0 to LOrig.Count - 1 do
          begin
            if not LNames.Contains(LOrig.Names[I]) then
            begin
              LNames.Add(LOrig.Names[I]);
            end;
          end;
        end;

        for var N in LNames do
        begin
          var LChanged := not Assigned(LOrig) or (AObj.Contains(N) <> LOrig.Contains(N)) or
            (AObj.Contains(N) and ((AObj.Types[N] <> LOrig.Types[N]) or (AObj.S[N] <> LOrig.S[N])));
          if not LChanged then
          begin
            Continue;
          end;

          if AObj.Contains(N) then
          begin
            LValues.Values[N] := AObj.Values[N];
          end
          else
          begin
            LValues.O[N] := nil;   { 없어진 필드 — null 로 }
          end;

          if FSendOriginalValues and Assigned(LOrig) then
          begin
            if LOrig.Contains(N) then
            begin
              Result.O['original'].Values[N] := LOrig.Values[N];
            end
            else
            begin
              Result.O['original'].O[N] := nil;
            end;
          end;
        end;
      finally
        LNames.Free;
      end;
    end;
  end;
end;

function TJsonDataSet.SaveTargetOf(AKind: TSaveKind; out AMode: TSaveCallMode): string;
begin
  case AKind of
    skInsert:
      begin
        AMode := FInsertCallMode;
        Result := FInsertServiceId;
      end;
    skUpdate:
      begin
        AMode := FUpdateCallMode;
        Result := FUpdateServiceId;
      end;
  else
    begin
      AMode := FDeleteCallMode;
      Result := FDeleteServiceId;
    end;
  end;
end;

function TJsonDataSet.ChangePayload(AKind: TSaveKind; AObj: TJsonObject): TJsonObject;
begin
  Result := PayloadOf(AKind, AObj, KeyFieldNames);
end;

procedure TJsonDataSet.MergeReturned(AObj, ASrc: TJsonObject);
begin
  if not Assigned(AObj) or not Assigned(ASrc) then
  begin
    Exit;
  end;

  TakeValues(AObj, ASrc);
  ForgetCalc(AObj);
end;

procedure TJsonDataSet.CommitChange(AKind: TSaveKind; AObj: TJsonObject);
begin
  case AKind of
    skInsert:
      begin
        FInserted.Remove(AObj);
      end;
    skUpdate:
      begin
        FUpdated.Remove(AObj);
        FOriginals.Remove(AObj);
      end;
    skDelete:
      begin
        FDeleted.Remove(AObj);
        FOriginals.Remove(AObj);
        FCalcRows.Remove(AObj);
        AObj.Free;
      end;
  end;
end;

procedure TJsonDataSet.RefreshAfterChanges;
begin
  if not Active then
  begin
    Exit;
  end;

  CalcInternalRows(0, FArray.Count - 1, True);
  RebuildView;
  if FCurrentRecord >= FView.Count then
  begin
    FCurrentRecord := FView.Count - 1;
  end;

  Resync([]);
end;

function TJsonDataSet.ApplyChangesPerKind(const ACall: TSaveCallFunc; out AError: string): Integer;
const
  KIND_ORDER: array[0..2] of TSaveKind = (skDelete, skUpdate, skInsert);
begin
  Result := 0;
  AError := '';
  if State in dsEditModes then
  begin
    Post;
  end;

  var LKeys := KeyFieldNames;
  if ((FUpdated.Count > 0) or (FDeleted.Count > 0)) and (Length(LKeys) = 0) then
  begin
    AError := SRes(@SSaveNoKeyFields);
    Exit;
  end;

  try
    for var LKind in KIND_ORDER do
    begin
      var LObjs := ChangedObjects(LKind);
      if Length(LObjs) = 0 then
      begin
        Continue;
      end;

      var LId: string;
      var LMode: TSaveCallMode;
      var LKindName: string;
      var LPropName: string;
      case LKind of
        skInsert:
          begin
            LId := SaveTargetOf(LKind, LMode);
            LKindName := SRes(@SSaveKindInsert);
            LPropName := 'Insert';
          end;
        skUpdate:
          begin
            LId := SaveTargetOf(LKind, LMode);
            LKindName := SRes(@SSaveKindUpdate);
            LPropName := 'Update';
          end;
      else
        begin
          LId := SaveTargetOf(LKind, LMode);
          LKindName := SRes(@SSaveKindDelete);
          LPropName := 'Delete';
        end;
      end;

      if LId = '' then
      begin
        AError := Format(SRes(@SSaveNoServiceId), [LKindName, LPropName]);
        Exit;
      end;

      if LMode = smArray then
      begin
        var LPayload := TJsonObject.Create;
        var LResp: TJsonObject := nil;
        try
          var LRows := LPayload.A['rows'];
          for var O in LObjs do
          begin
            LRows.Add(PayloadOf(LKind, O, LKeys));
          end;

          var LErr: string;
          if not ACall(LId, LPayload, LResp, LErr) then
          begin
            AError := LErr;
            Exit;
          end;

          { 응답 rows — 보낸 차례대로 서버 값(새 키 등)을 반영한다. }
          if (LKind <> skDelete) and Assigned(LResp) and LResp.Contains('rows') and (LResp.Types['rows'] = jdtArray) then
          begin
            var LBack := LResp.A['rows'];
            for var I := 0 to System.Math.Min(LBack.Count, Length(LObjs)) - 1 do
            begin
              if LBack.Types[I] = jdtObject then
              begin
                MergeReturned(LObjs[I], LBack.O[I]);
              end;
            end;
          end;

          for var O in LObjs do
          begin
            CommitChange(LKind, O);
            Inc(Result);
          end;
        finally
          LPayload.Free;
          LResp.Free;
        end;
      end
      else
      begin
        for var O in LObjs do
        begin
          var LPayload := PayloadOf(LKind, O, LKeys);
          var LResp: TJsonObject := nil;
          try
            var LErr: string;
            if not ACall(LId, LPayload, LResp, LErr) then
            begin
              AError := LErr;
              Exit;
            end;

            if (LKind <> skDelete) and Assigned(LResp) then
            begin
              if LResp.Contains('row') and (LResp.Types['row'] = jdtObject) then
              begin
                MergeReturned(O, LResp.O['row']);
              end
              else
              begin
                MergeReturned(O, LResp);
              end;
            end;

            CommitChange(LKind, O);
            Inc(Result);
          finally
            LPayload.Free;
            LResp.Free;
          end;
        end;
      end;
    end;
  finally
    { 서버 값을 반영했거나 삭제를 확정했으면 화면을 다시 — 실패로 멈춘 경우에도 이미 성공한 것은 반영돼 있다. }
    if Result > 0 then
    begin
      RefreshAfterChanges;
    end;
  end;
end;

procedure TJsonDataSet.CancelUpdates;
begin
  if State in dsEditModes then
  begin
    Cancel;
  end;

  { 수정 — 원래 값으로 }
  for var O in FUpdated.ToArray do
  begin
    var LOrig: TJsonObject;
    if FOriginals.TryGetValue(O, LOrig) then
    begin
      O.Assign(LOrig);
      ForgetCalc(O);
    end;
  end;

  { 추가 — 배열에서 뺀다(배열이 소유하므로 Delete 가 해제한다) }
  for var O in FInserted.ToArray do
  begin
    for var I := FArray.Count - 1 downto 0 do
    begin
      if GetItemObject(I) = O then
      begin
        FCalcRows.Remove(O);
        FArray.Delete(I);
        Break;
      end;
    end;
  end;

  { 삭제 — 되살린다(배열 끝에. 고친 뒤 지운 행은 원래 값으로) }
  for var O in FDeleted.ToArray do
  begin
    var LOrig: TJsonObject;
    if FOriginals.TryGetValue(O, LOrig) then
    begin
      O.Assign(LOrig);
      ForgetCalc(O);
    end;

    FArray.Add(O);   { 소유권이 배열로 돌아간다 }
  end;

  FDeleted.Clear;   { 해제하지 않는다 — 배열이 가졌다 }
  FInserted.Clear;
  FUpdated.Clear;
  FOriginals.Clear;
  RefreshAfterChanges;
end;

{ ---- 셀 읽기 (DOM 직결) ---- }

function TJsonDataSet.GetItemObject(AItemIdx: Integer): TJsonObject;
begin
  if (AItemIdx < 0) or (AItemIdx >= FArray.Count) then
  begin
    Exit(nil);
  end;

  if FArray.Types[AItemIdx] <> jdtObject then
  begin
    Exit(nil);   // 스칼라/null 항목 — 모든 필드 Null 취급
  end;

  Result := FArray.O[AItemIdx];
end;

{$REGION '계산 필드'}
function TJsonDataSet.RowOfRecNo(ARecNo: Integer): Int64;
begin
  Result := if (ARecNo >= 1) and (ARecNo <= FView.Count) then FView[ARecNo - 1] else -1;
end;

function TJsonDataSet.FilteredRow: Int64;
begin
  Result := FFilterItemIdx;
end;

function TJsonDataSet.ShowsNoRow: Boolean;
begin
  Result := FView.Count = 0;
end;

function TJsonDataSet.EditsRow: Boolean;
begin
  Result := FEditActive;
end;

function TJsonDataSet.InternalCalcCount: Integer;
begin
  Result := Length(FInternalCalc);
end;

function TJsonDataSet.InternalCalcField(AIndex: Integer): TField;
begin
  Result := FInternalCalc[AIndex];
end;

function TJsonDataSet.EditedInternalCalc: TArray<Variant>;
begin
  Result := nil;
  if not FEditActive then
  begin
    Exit;
  end;

  for var LField in FInternalCalc do
  begin
    var LValue: Variant := Null;
    if not FEditRow.TryGetValue(LField.FieldName, LValue) and not FEditNew then
    begin
      LValue := GetCellVariant(PRowBuffer(Pointer(ActiveBuffer)).Row, LField.FieldName, LField.DataType);
    end;

    Result := Result + [LValue];
  end;
end;

function TJsonDataSet.WantsInternalCalc(ARow: Int64; AOnlyBlank: Boolean): Boolean;
begin
  var LObj := GetItemObject(ARow);
  Result := Assigned(LObj) and not (AOnlyBlank and FCalcRows.ContainsKey(LObj));
  if Result then
  begin
    { 처리기가 아무것도 넣지 않은 행도 셈한 행이다. 서버가 같은 이름의 열을 보냈어도 처리기의 값이 먼저다 }
    var LCalc := CalcRowOf(LObj);
    for var LField in FInternalCalc do
    begin
      if not LCalc.Contains(LField.FieldName) then
      begin
        LCalc.Values[LField.FieldName] := Null;
      end;
    end;
  end;
end;

procedure TJsonDataSet.ReadyInternalCalcFields;
begin
  FInternalCalc := nil;
  for var I := 0 to FieldCount - 1 do
  begin
    var LField := Fields[I];
    if (LField.FieldKind <> fkInternalCalc) or (LField.FieldName = '') then
    begin
      Continue;
    end;

    FInternalCalc := FInternalCalc + [LField];
    if FieldDefs.IndexOf(LField.FieldName) < 0 then
    begin
      FieldDefs.Add(LField.FieldName, LField.DataType, LField.Size);
      FInternalCalcDefs := FInternalCalcDefs + [LField.FieldName];
    end;

    FieldDefs[FieldDefs.IndexOf(LField.FieldName)].InternalCalcField := True;
  end;
end;

procedure TJsonDataSet.DropInternalCalcDefs;
begin
  for var LName in FInternalCalcDefs do
  begin
    var LPlace := FieldDefs.IndexOf(LName);
    if LPlace >= 0 then
    begin
      FieldDefs[LPlace].Free;
    end;
  end;

  FInternalCalcDefs := nil;
end;

function TJsonDataSet.IsInternalCalc(const AName: string): Boolean;
begin
  Result := False;
  for var LField in FInternalCalc do
  begin
    Result := Result or SameText(LField.FieldName, AName);
  end;
end;

function TJsonDataSet.CalcRowOf(AObj: TJsonObject): TJsonObject;
begin
  if not FCalcRows.TryGetValue(AObj, Result) then
  begin
    Result := TJsonObject.Create;
    FCalcRows.Add(AObj, Result);
  end;
end;

procedure TJsonDataSet.ForgetCalc(AObj: TJsonObject);
begin
  { 셈하는 처리기가 없으면 프로그램이 넣은 값이다 }
  if CalculatesInternal then
  begin
    FCalcRows.Remove(AObj);
  end;
end;

procedure TJsonDataSet.StoreInternalCalc(AField: TField; const AValue: Variant);
begin
  { 보통 필드에 쓰는 것은 버린다 — OnCalcFields 는 계산 필드만 채운다 }
  if AField.FieldKind <> fkInternalCalc then
  begin
    Exit;
  end;

  if CalculatesEdit then
  begin
    FEditRow.AddOrSetValue(AField.FieldName, AValue);
    Exit;
  end;

  var LObj := GetItemObject(PRowBuffer(Pointer(CalcBuffer)).Row);
  if Assigned(LObj) then
  begin
    WritePending(CalcRowOf(LObj), ToPendingWrite(AField, AValue, False));
  end;
end;

function TJsonDataSet.SentCopy(AObj: TJsonObject): TJsonObject;
begin
  Result := AObj.Clone;
  for var I := 0 to FieldCount - 1 do
  begin
    if (Fields[I].FieldKind <> fkData) and Result.Contains(Fields[I].FieldName) then
    begin
      Result.Remove(Fields[I].FieldName);
    end;
  end;
end;

procedure TJsonDataSet.TakeValues(AObj, ASrc: TJsonObject);
begin
  for var I := 0 to ASrc.Count - 1 do
  begin
    var LName := ASrc.Names[I];
    if not Assigned(FindField(LName)) then
    begin
      Continue;
    end;

    // Values[] 대입은 타입을 그대로 옮기고 배열·오브젝트는 복제한다(System.Json Assign).
    var LTarget := if IsInternalCalc(LName) then CalcRowOf(AObj) else AObj;
    LTarget.Values[LName] := ASrc.Values[LName];
  end;
end;

function TJsonDataSet.FindCell(AObj: TJsonObject; const AName: string): PJsonDataValue;
begin
  Result := nil;
  if not Assigned(AObj) then
  begin
    Exit;
  end;

  if (Length(FInternalCalc) > 0) and IsInternalCalc(AName) then
  begin
    var LCalc: TJsonObject;
    if FCalcRows.TryGetValue(AObj, LCalc) then
    begin
      var LPlace := LCalc.IndexOf(AName);
      if LPlace >= 0 then
      begin
        Exit(LCalc.Items[LPlace]);
      end;
    end;
  end;

  var LKeyIdx := AObj.IndexOf(AName);
  if LKeyIdx >= 0 then
  begin
    Result := AObj.Items[LKeyIdx];
  end;
end;

function TJsonDataSet.ReadItemIdx: Int64;
begin
  if FFilterItemIdx >= 0 then
  begin
    Exit(FFilterItemIdx);
  end;

  if FEditActive and FEditNew and (State in [dsOldValue, dsCurValue]) then
  begin
    Exit(-1);
  end;

  { 계산 중이면 현재 행이 아니라 계산하는 행이다 — 뒤에 올 행을 미리 읽으며 셈한다 }
  var LBuffer := Pointer(if State in [dsCalcFields, dsInternalCalc] then CalcBuffer else ActiveBuffer);
  Result := if LBuffer = nil then -1 else PRowBuffer(LBuffer).Row;
end;

function TJsonDataSet.ReadsEdit(AField: TField; out AValue: Variant; out AFound: Boolean): Boolean;
begin
  AFound := False;
  AValue := Null;
  Result := FEditActive and ((State in [dsEdit, dsInsert, dsNewValue]) or CalculatesEdit);
  if Result then
  begin
    AFound := FEditRow.TryGetValue(AField.FieldName, AValue);
  end;
end;
{$ENDREGION}

function TJsonDataSet.CurrentItem(AField: TField): PJsonDataValue;
begin
  Result := nil;
  Result := FindCell(GetItemObject(ReadItemIdx), AField.FieldName);
  if Assigned(Result) and Result.IsNull then
  begin
    Result := nil;
  end;
end;

function TJsonDataSet.GetFieldData(Field: TField; var Buffer: TValueBuffer): Boolean;
begin
  Result := False;
  if not FCursorOpen then
  begin
    Exit;
  end;

  if Field.FieldKind in [fkCalculated, fkLookup] then
  begin
    Exit(ReadCalcField(Field, Buffer));
  end;

  // 편집 중이면 편집 버퍼가 우선 — dsEdit 이고 아직 손대지 않은 필드는 원본 DOM 값으로 폴백(아래 계속).
  //   dsInsert 는 원본 항목이 없으므로 편집 버퍼에 없는 필드는 곧바로 Null.
  var LEditValue: Variant;
  var LEdited: Boolean;
  if ReadsEdit(Field, LEditValue, LEdited) then
  begin
    if LEdited then
    begin
      Exit(WriteVariantToBuffer(LEditValue, Field, Buffer));
    end;

    if FEditNew then
    begin
      Exit(False);
    end;
  end;

  var LItem := CurrentItem(Field);
  if not Assigned(LItem) then
  begin
    Exit;
  end;

  Result := True;
  if Buffer = nil then
  begin
    Exit;   // null 여부 프로브
  end;

  // typed 접근자 직결 — JDO 관용 변환 실패는 Null 로 표시(무예외 표시 우선)
  try
    if IsStringType(Field.DataType) then
    begin
      var LStr: string;
      case LItem.Typ of
        jdtArray:
          LStr := LItem.ArrayValue.ToJSON;   // 중첩 셀 = 직렬화 텍스트(읽기 전용)
        jdtObject:
          LStr := LItem.ObjectValue.ToJSON;
      else
        LStr := LItem.Value;
      end;

      var LLen := Length(LStr);
      var LMaxChars := (Length(Buffer) div SizeOf(Char)) - 1;
      if (LMaxChars >= 0) and (LLen > LMaxChars) then
      begin
        LLen := LMaxChars;
      end;

      FillChar(Buffer[0], (LLen + 1) * SizeOf(Char), 0);
      if LLen > 0 then
      begin
        Move(PChar(LStr)^, Buffer[0], LLen * SizeOf(Char));
      end;
    end
    else
    if IsIntegerType(Field.DataType) then
    begin
      var LI64 := LItem.LongValue;
      case Field.DataType of
        ftLargeInt:
          PInt64(@Buffer[0])^ := LI64;
        ftSmallint:
          if (LI64 >= Low(SmallInt)) and (LI64 <= High(SmallInt)) then
          begin
            PSmallInt(@Buffer[0])^ := SmallInt(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftWord:
          if (LI64 >= 0) and (LI64 <= High(Word)) then
          begin
            PWord(@Buffer[0])^ := Word(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftByte:
          if (LI64 >= 0) and (LI64 <= High(Byte)) then
          begin
            PByte(@Buffer[0])^ := Byte(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftShortint:
          if (LI64 >= Low(ShortInt)) and (LI64 <= High(ShortInt)) then
          begin
            PShortInt(@Buffer[0])^ := ShortInt(LI64);
          end
          else
          begin
            Exit(False);
          end;
        ftLongWord:
          if (LI64 >= 0) and (LI64 <= High(Cardinal)) then
          begin
            PCardinal(@Buffer[0])^ := Cardinal(LI64);
          end
          else
          begin
            Exit(False);
          end;
      else
        // ftInteger / ftAutoInc — 4바이트
        if (LI64 >= Low(Integer)) and (LI64 <= High(Integer)) then
        begin
          PInteger(@Buffer[0])^ := Integer(LI64);
        end
        else
        begin
          Exit(False);
        end;
      end;
    end
    else
    if IsFloatType(Field.DataType) then
    begin
      var LD := LItem.FloatValue;
      if Field.DataType = Data.DB.ftSingle then
      begin
        if (LD >= -3.4028234663852886E+38) and (LD <= 3.4028234663852886E+38) then
        begin
          PSingle(@Buffer[0])^ := LD;
        end
        else
        begin
          Exit(False);
        end;
      end
      else
      begin
        // ftFloat / ftCurrency(TCurrencyField 는 TFloatField 파생 — Double 버퍼)
        PDouble(@Buffer[0])^ := LD;
      end;
    end
    else
    if IsDateTimeType(Field.DataType) then
    begin
      var LDt: TDateTime;
      if not TryJsonItemToDateTime(LItem, Field.DataType, LDt) then
      begin
        Exit(False);
      end;

      case Field.DataType of
        ftDate:
          PInteger(@Buffer[0])^ := DateTimeToTimeStamp(LDt).Date;
        ftTime:
          PInteger(@Buffer[0])^ := DateTimeToTimeStamp(LDt).Time;
        ftTimeStamp:
          PSQLTimeStamp(@Buffer[0])^ := DateTimeToSQLTimeStamp(LDt);
      else
        PDouble(@Buffer[0])^ := TimeStampToMSecs(DateTimeToTimeStamp(LDt));
      end;
    end
    else
    if IsDecimalType(Field.DataType) then
    begin
      var LBcd: TBcd;
      if not TryJsonItemToBcd(LItem, LBcd) then
      begin
        Exit(False);
      end;

      if Field.DataType = ftBCD then
      begin
        // TBCDField 의 버퍼는 Currency(DataSize 8). 범위를 넘는 값은 담을 수 없다.
        var LAmount: Currency;
        if not BCDToCurr(LBcd, LAmount) then
          raise EDatabaseError.Create(SRes(@SPostDecimalNotNumber, [Field.FieldName]));

        PCurrency(@Buffer[0])^ := LAmount;
      end
      else
        PBcd(@Buffer[0])^ := LBcd;
    end
    else
    if Field.DataType = ftBoolean then
    begin
      PWordBool(@Buffer[0])^ := LItem.BoolValue;
    end
    else
    begin
      Result := False;   // 블롭(text·json·bytes)은 CreateBlobStream 이 읽는다 — 여기 오는 것은 그 밖의 미지원 타입
    end;
  except
    on EJsonCastException do
    begin
      Result := False;
    end;
    on EConvertError do
    begin
      Result := False;
    end;
  end;
end;

procedure TJsonDataSet.CheckCellEditable(AField: TField);
begin
  // 중첩 오브젝트/배열(직렬화 텍스트) 셀 편집 차단 — dsEdit 이고 원본 DOM 값이 실제 배열/오브젝트인
  //   경우만(명시적 null 로 기록된 jdtObject+FObj=nil 셀은 스칼라 취급 — 덮어쓰기 허용).
  //   dsInsert 는 아직 원본 항목이 없으므로 이 검사 대상이 아니다(신규 필드는 항상 스칼라 편집 가능).
  if State = dsEdit then
  begin
    var LItemIdx := PRowBuffer(Pointer(ActiveBuffer)).Row;
    var LObj := GetItemObject(LItemIdx);
    if Assigned(LObj) then
    begin
      var LKeyIdx := LObj.IndexOf(AField.FieldName);
      if LKeyIdx >= 0 then
      begin
        var LCurItem := LObj.Items[LKeyIdx];
        if (LCurItem.Typ in [jdtArray, jdtObject]) and not LCurItem.IsNull then
        begin
          raise EDatabaseError.CreateFmt(
            SRes(@SSetFieldDataNestedCellNotEditable), [AField.FieldName]);
        end;
      end;
    end;
  end;
end;

procedure TJsonDataSet.SetFieldData(Field: TField; Buffer: TValueBuffer);
begin
  if Field.FieldKind in [fkCalculated, fkLookup] then
  begin
    WriteCalcField(Field, Buffer);
    Exit;
  end;

  if not (State in [dsEdit, dsInsert, dsInternalCalc]) then
  begin
    Exit;
  end;

  CheckCellEditable(Field);

  var LValue: Variant;
  if Buffer = nil then
  begin
    LValue := Null;
  end
  else
  begin
    LValue := BufferToVariant(Field, Buffer);
  end;

  StoreEditValue(Field, LValue);
end;

// ftCurrency·ftFloat 필드의 버퍼는 Double 이라 큰 금액의 소수가 틀어진다 — JSON 에 적힌 금액을 그대로 건넨다.
function TJsonDataSet.GetFieldCurrency(Field: TField; out Value: Currency): Boolean;
begin
  Value := 0;
  Result := False;
  if not FCursorOpen or not (Field.DataType in [ftCurrency, ftFloat]) or (Field.FieldKind in [fkCalculated, fkLookup]) then
  begin
    Exit;
  end;

  var LEditValue: Variant;
  var LEdited: Boolean;
  if ReadsEdit(Field, LEditValue, LEdited) and (LEdited or FEditNew) then
  begin
    Result := LEdited and (VarType(LEditValue) = varCurrency);
    if Result then
      Value := TVarData(LEditValue).VCurrency;
    Exit;
  end;

  var LItem := CurrentItem(Field);
  if not Assigned(LItem) or not (LItem.Typ in [jdtInt, jdtLong, jdtULong, jdtFloat, jdtString]) then
  begin
    Exit;
  end;

  try
    var LAmount := LItem.CurrencyValue;
    // 소수가 넷을 넘는 실수 필드는 Double 이 원래 값이다
    Result := (Field.DataType = ftCurrency) or (CurrToFloat(LAmount) = LItem.FloatValue);
    if Result then
      Value := LAmount;
  except
    on EConvertError do
    begin
      Result := False;   // Double 쪽이 하던 대로 Null 로 다룬다
    end;
  end;
end;

function TJsonDataSet.SetFieldCurrency(Field: TField; const Value: Currency): Boolean;
begin
  Result := (State in [dsEdit, dsInsert, dsInternalCalc]) and not (Field.FieldKind in [fkCalculated, fkLookup]) and
    ((Field.DataType = ftCurrency) or ((Field.DataType = ftFloat) and not CurrFitsFloat(Value)));
  if not Result then
  begin
    Exit;
  end;

  CheckCellEditable(Field);
  StoreEditValue(Field, Value);
end;

function TJsonDataSet.GetCellVariant(AItemIdx: Integer; const AFieldName: string; ADataType: TFieldType): Variant;
begin
  Result := Null;
  var LObj := GetItemObject(AItemIdx);
  if not Assigned(LObj) then
  begin
    Exit;
  end;

  var LItem := FindCell(LObj, AFieldName);
  if not Assigned(LItem) or LItem.IsNull then
  begin
    Exit;
  end;

  try
    if IsIntegerType(ADataType) then
    begin
      Result := LItem.LongValue;
    end
    else
    if IsFloatType(ADataType) then
    begin
      Result := LItem.VariantValue;
      if VarType(Result) <> varCurrency then   // Double 이 담지 못하는 금액만 Currency 로 온다
        Result := LItem.FloatValue;
    end
    else
    if IsDateTimeType(ADataType) then
    begin
      var LDt: TDateTime;
      if TryJsonItemToDateTime(LItem, ADataType, LDt) then
      begin
        Result := LDt;
      end;
    end
    else
    if IsDecimalType(ADataType) then
    begin
      var LBcd: TBcd;
      if TryJsonItemToBcd(LItem, LBcd) then
      begin
        Result := VarFMTBcdCreate(LBcd);
      end;
    end
    else
    if ADataType = ftBoolean then
    begin
      Result := LItem.BoolValue;
    end
    else
    begin
      case LItem.Typ of
        jdtArray:
          Result := LItem.ArrayValue.ToJSON;
        jdtObject:
          Result := LItem.ObjectValue.ToJSON;
      else
        Result := LItem.Value;
      end;
    end;
  except
    on EJsonCastException do
    begin
      Result := Null;
    end;
    on EConvertError do
    begin
      Result := Null;
    end;
  end;
end;

{ ---- 뷰 파이프라인 (Reset → Filter → Sort) ---- }

procedure TJsonDataSet.RebuildView;
begin
  FView.Clear;
  if Assigned(FArray) then
  begin
    FView.Capacity := FArray.Count;
    for var I := 0 to FArray.Count - 1 do
    begin
      FView.Add(I);
    end;
  end;

  ApplyFilterToView;
  ApplySortToView;
end;

procedure TJsonDataSet.ApplyFilterToView;
var
  LKeep: TList<Integer>;
begin
  if not FCursorOpen then
  begin
    Exit;
  end;

  if not Filtered then
  begin
    Exit;
  end;

  if not Assigned(OnFilterRecord) then
  begin
    Exit;
  end;

  if FView.Count = 0 then
  begin
    Exit;
  end;

  LKeep := TList<Integer>.Create;
  try
    LKeep.Capacity := FView.Count;
    var LSaved := SetTempState(dsFilter);
    try
      for var I := 0 to FView.Count - 1 do
      begin
        var LAccept := True;
        FFilterItemIdx := FView[I];   // 콜백 내 필드 읽기를 평가 대상 항목으로 라우팅
        try
          OnFilterRecord(Self, LAccept);
        finally
          FFilterItemIdx := -1;
        end;

        if LAccept then
        begin
          LKeep.Add(FView[I]);
        end;
      end;
    finally
      RestoreState(LSaved);
      ForgetFilterBuffer;
    end;

    FView.Clear;
    FView.AddRange(LKeep.ToArray);
  finally
    LKeep.Free;
  end;
end;

procedure TJsonDataSet.SetFiltered(Value: Boolean);
begin
  if Filtered = Value then
  begin
    Exit;
  end;

  inherited SetFiltered(Value);
  if FCursorOpen then
  begin
    RebuildView;
    ViewChanged;
  end;
end;

procedure TJsonDataSet.SetOnFilterRecord(const Value: TFilterRecordEvent);
begin
  inherited SetOnFilterRecord(Value);
  if FCursorOpen and Filtered then
  begin
    RebuildView;
    ViewChanged;
  end;
end;

procedure TJsonDataSet.ViewChanged;
begin
  if Active then
  begin
    DataEvent(deDataSetChange, 0);
    Resync([]);
    First;
  end;
end;

{ ---- 정렬 ---- }

function TJsonDataSet.ParseIndexFieldNames(const AText: string): TArray<TSortKey>;
var
  LKeys: TList<TSortKey>;
begin
  LKeys := TList<TSortKey>.Create;
  try
    for var LPart in AText.Split([';', ','], TStringSplitOptions.ExcludeEmpty) do
    begin
      var LTokens := LPart.Trim.Split([' ', #9], TStringSplitOptions.ExcludeEmpty);
      if Length(LTokens) = 0 then
      begin
        Continue;
      end;

      var LKey := Default(TSortKey);
      var LDef := FieldDefs.Find(LTokens[0]);
      if not Assigned(LDef) then
      begin
        raise EDatabaseError.Create(SRes(@SIndexFieldNamesFieldNotFound, [LTokens[0]]));
      end;

      LKey.FieldName := LDef.Name;
      LKey.DataType := LDef.DataType;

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

procedure TJsonDataSet.SetIndexFieldNames(const AValue: string);
begin
  if FIndexFieldNames = AValue then
  begin
    Exit;
  end;

  if FCursorOpen then
  begin
    // 파싱 실패(예외) 시 기존 정렬 상태 보존
    var LSortKeys := ParseIndexFieldNames(AValue);
    FIndexFieldNames := AValue;
    FSortKeys := LSortKeys;
    RebuildView;
    ViewChanged;
  end
  else
  begin
    FIndexFieldNames := AValue;   // Open 시점에 해석
  end;
end;

function TJsonDataSet.ExtractSortCell(AItemIdx: Integer; const AFieldName: string; ADataType: TFieldType): TSortCell;
begin
  Result := Default(TSortCell);
  Result.IsNull := True;

  var LObj := GetItemObject(AItemIdx);
  if not Assigned(LObj) then
  begin
    Exit;
  end;

  var LItem := FindCell(LObj, AFieldName);
  if not Assigned(LItem) or LItem.IsNull then
  begin
    Exit;
  end;

  try
    if IsIntegerType(ADataType) then
    begin
      Result.I := LItem.LongValue;   // Int64 원본 유지 — Double 경유 정밀도 손실 회피
    end
    else
    if IsFloatType(ADataType) then
    begin
      Result.N := LItem.FloatValue;
    end
    else
    if IsDateTimeType(ADataType) then
    begin
      var LDt: TDateTime;
      if not TryJsonItemToDateTime(LItem, ADataType, LDt) then
      begin
        Exit;   // 변환 실패 셀은 Null 취급 정렬
      end;

      Result.N := LDt;
    end
    else
    if IsDecimalType(ADataType) then
    begin
      var LBcd: TBcd;
      if not TryJsonItemToBcd(LItem, LBcd) then
      begin
        Exit;
      end;

      // 정렬 비교만 한다 — 값 보존과 달리 15자리 너머의 차이까지 가를 필요는 없다.
      Result.N := BcdToDouble(LBcd);
    end
    else
    if ADataType = ftBoolean then
    begin
      Result.I := Ord(LItem.BoolValue);
    end
    else
    begin
      case LItem.Typ of
        jdtArray:
          Result.S := LItem.ArrayValue.ToJSON;
        jdtObject:
          Result.S := LItem.ObjectValue.ToJSON;
      else
        Result.S := LItem.Value;
      end;
    end;

    Result.IsNull := False;
  except
    on EJsonCastException do
    begin
      Result.IsNull := True;
    end;
    on EConvertError do
    begin
      Result.IsNull := True;
    end;
  end;
end;

function TJsonDataSet.CompareSortCells(const ALeft, ARight: TSortCell; ADataType: TFieldType; ACaseInsensitive: Boolean): Integer;
begin
  // Null 은 오름차순 기준 맨 앞
  if ALeft.IsNull and ARight.IsNull then
  begin
    Exit(0);
  end;

  if ALeft.IsNull then
  begin
    Exit(-1);
  end;

  if ARight.IsNull then
  begin
    Exit(1);
  end;

  if IsIntegerType(ADataType) or (ADataType = ftBoolean) then
  begin
    Result := System.Math.CompareValue(ALeft.I, ARight.I);
  end
  else
  if IsFloatType(ADataType) or IsDecimalType(ADataType) or IsDateTimeType(ADataType) then
  begin
    Result := System.Math.CompareValue(ALeft.N, ARight.N);
  end
  else
  begin
    if ACaseInsensitive then
    begin
      Result := CompareText(ALeft.S, ARight.S);
    end
    else
    begin
      Result := CompareStr(ALeft.S, ARight.S);
    end;
  end;
end;

procedure TJsonDataSet.ApplySortToView;
var
  LKeyTable: TArray<TSortCell>;
begin
  if Length(FSortKeys) = 0 then
  begin
    Exit;
  end;

  var LArr := FView.ToArray;
  var LCount := Length(LArr);
  var LKeyCount := Length(FSortKeys);
  if LCount = 0 then
  begin
    Exit;
  end;

  // Schwartzian 사전추출 — flat [pos * LKeyCount + k], 비교 루프에서 JSON 재접근 없음
  SetLength(LKeyTable, LCount * LKeyCount);
  for var I := 0 to LCount - 1 do
  begin
    for var K := 0 to LKeyCount - 1 do
    begin
      LKeyTable[I * LKeyCount + K] := ExtractSortCell(LArr[I], FSortKeys[K].FieldName, FSortKeys[K].DataType);
    end;
  end;

  var LPositions: TArray<Integer>;
  SetLength(LPositions, LCount);
  for var I := 0 to LCount - 1 do
  begin
    LPositions[I] := I;
  end;

  var LComparer := TComparer<Integer>.Construct(
    function(const ALeft, ARight: Integer): Integer
    begin
      Result := 0;
      for var K := 0 to LKeyCount - 1 do
      begin
        Result := CompareSortCells(LKeyTable[ALeft * LKeyCount + K], LKeyTable[ARight * LKeyCount + K],
          FSortKeys[K].DataType, FSortKeys[K].CaseInsensitive);
        if FSortKeys[K].Descending then
        begin
          Result := -Result;
        end;

        if Result <> 0 then
        begin
          Exit;
        end;
      end;
    end);

  TArray.Sort<Integer>(LPositions, LComparer);

  FView.Clear;
  FView.Capacity := LCount;
  for var I := 0 to LCount - 1 do
  begin
    FView.Add(LArr[LPositions[I]]);
  end;
end;

{ ---- Locate / Lookup ---- }

function TJsonDataSet.Locate(const KeyFields: string; const KeyValues: Variant; Options: TLocateOptions): Boolean;

  procedure ScrollToVisible(AVisibleIdx: Integer);
  begin
    CheckBrowseMode;
    DoBeforeScroll;
    FCurrentRecord := AVisibleIdx;
    Resync([rmCenter]);
    DoAfterScroll;
  end;

var
  LFieldNames: TArray<string>;
  LDataTypes: TArray<TFieldType>;
  LValues: TArray<Variant>;
  LPrepared: TArray<TPreparedKey>;
begin
  Result := False;
  CheckActive;

  // 키 필드 해석
  var LParts := KeyFields.Split([';', ','], TStringSplitOptions.ExcludeEmpty);
  SetLength(LFieldNames, Length(LParts));
  SetLength(LDataTypes, Length(LParts));
  for var I := 0 to High(LParts) do
  begin
    var LField := FieldByName(LParts[I].Trim);
    LFieldNames[I] := LField.FieldName;
    LDataTypes[I] := LField.DataType;
  end;

  // 키 값 언팩(스칼라 → 1원소 배열)
  if VarIsArray(KeyValues) then
  begin
    SetLength(LValues, VarArrayHighBound(KeyValues, 1) - VarArrayLowBound(KeyValues, 1) + 1);
    for var I := 0 to High(LValues) do
    begin
      LValues[I] := KeyValues[VarArrayLowBound(KeyValues, 1) + I];
    end;
  end
  else
  begin
    SetLength(LValues, 1);
    LValues[0] := KeyValues;
  end;

  if Length(LValues) <> Length(LFieldNames) then
  begin
    Exit;
  end;

  // 키 사전 준비 — 대소문자 접기 1회
  SetLength(LPrepared, Length(LFieldNames));
  for var I := 0 to High(LFieldNames) do
  begin
    LPrepared[I].RawValue := LValues[I];
    LPrepared[I].IsStringClass := IsStringType(LDataTypes[I]);
    if LPrepared[I].IsStringClass then
    begin
      var LKeyStr := VarToStr(LValues[I]);
      if loCaseInsensitive in Options then
      begin
        LPrepared[I].FoldedStr := AnsiLowerCase(LKeyStr);
      end
      else
      begin
        LPrepared[I].FoldedStr := LKeyStr;
      end;
    end;
  end;

  for var J := 0 to FView.Count - 1 do
  begin
    var LMatch := True;
    for var I := 0 to High(LFieldNames) do
    begin
      if LPrepared[I].IsStringClass then
      begin
        var LCellStr := VarToStr(GetCellVariant(FView[J], LFieldNames[I], LDataTypes[I]));
        if loCaseInsensitive in Options then
        begin
          LCellStr := AnsiLowerCase(LCellStr);
        end;

        if loPartialKey in Options then
        begin
          LMatch := StartsStr(LPrepared[I].FoldedStr, LCellStr);
        end
        else
        begin
          LMatch := LCellStr = LPrepared[I].FoldedStr;
        end;
      end
      else
      begin
        LMatch := VarCompareValue(GetCellVariant(FView[J], LFieldNames[I], LDataTypes[I]), LPrepared[I].RawValue) = vrEqual;
      end;

      if not LMatch then
      begin
        Break;
      end;
    end;

    if LMatch then
    begin
      ScrollToVisible(J);
      Exit(True);
    end;
  end;
end;

function TJsonDataSet.Lookup(const KeyFields: string; const KeyValues: Variant; const ResultFields: string): Variant;
begin
  Result := Null;
  CheckActive;

  // 검색은 Locate 와 동일하되 커서 이동 없이 결과 필드만 반환 — 북마크 보존 재사용
  var LBookmark := Bookmark;
  DisableControls;
  try
    if not Locate(KeyFields, KeyValues, []) then
    begin
      Exit;
    end;

    var LResParts := ResultFields.Split([';', ','], TStringSplitOptions.ExcludeEmpty);
    if Length(LResParts) = 1 then
    begin
      Result := FieldByName(LResParts[0].Trim).Value;
    end
    else
    if Length(LResParts) > 1 then
    begin
      Result := VarArrayCreate([0, High(LResParts)], varVariant);
      for var I := 0 to High(LResParts) do
      begin
        Result[I] := FieldByName(LResParts[I].Trim).Value;
      end;
    end;

    if BookmarkValid(LBookmark) then
    begin
      Bookmark := LBookmark;
    end
    else
    begin
      First;
    end;
  finally
    EnableControls;
  end;
end;

procedure TJsonDataSet.SetSchemaSampleCount(const AValue: Integer);
begin
  FSchemaSampleCount := AValue;
end;

{$ENDREGION}

end.
