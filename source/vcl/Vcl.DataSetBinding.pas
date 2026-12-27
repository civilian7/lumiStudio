/// <summary>
///   <c>TDataSet</c> 을 <see cref="IFieldBinding"/> 으로 보이게 하는 어댑터.
/// </summary>
/// <remarks>
///   주의: <c>TFieldDataLink</c> 를 <b>버리지 않고 감싼다.</b> 그것이 갖고 있는 통지 배선
///   (레코드 이동·데이터셋 상태 변화·필드 변경)은 오래 검증된 것이고, 여기서 다시 만들면
///   미묘한 시점 차이로 "가끔 값이 안 바뀐다" 류의 버그를 새로 만든다. 인터페이스는
///   <b>값 접근과 편집 상태만</b> 덮어쓴다.
/// </remarks>
unit Vcl.DataSetBinding;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Variants,
  System.DateUtils,
  System.Rtti,
  System.Hash,
  Data.DB,
  Vcl.DBCtrls,
  System.DataBinding,
  System.Decimals,
  System.Math;
{$ENDREGION}

type
  /// <summary>
  ///   <c>TFieldDataLink</c> 하나를 <see cref="IFieldBinding"/> 으로 노출하는 어댑터.
  /// </summary>
  /// <remarks>
  ///   링크의 <b>수명은 소유자(<c>TDBFieldLink</c>)가 관리</b>한다 — 이 어댑터는 참조만
  ///   들고 있고 해제하지 않는다. 인터페이스라 참조 카운팅이 도는데, 링크까지 소유하면
  ///   해제 순서가 두 곳에서 정해져 이중 해제가 난다.
  /// </remarks>
  TDataSetFieldBinding = class(TInterfacedObject, IFieldBinding, IDecimalFieldBinding)
  private
    FDataLink: TFieldDataLink;
    /// <summary>바인딩된 필드. 미바인딩이면 nil.</summary>
    function  Field: TField;
  public
    /// <summary>어댑터를 만든다.</summary>
    /// <param name="ADataLink">감쌀 링크. <b>소유하지 않는다.</b></param>
    constructor Create(ADataLink: TFieldDataLink);

    { IFieldBinding }
    /// <summary>링크에 연결된 필드가 있으면 True 를 돌려준다.</summary>
    function  IsBound: Boolean;
    /// <summary>링크에 설정된 필드 이름을 돌려준다. 링크가 없으면 빈 문자열.</summary>
    function  FieldName: string;
    /// <summary>연결된 필드의 이름·논리 타입·크기·읽기 전용 여부·표시 이름을 돌려준다. 필드가 없으면 기본값.</summary>
    function  FieldInfo: TFieldInfo;
    /// <summary>연결된 필드의 편집용 문자열(<c>Text</c>)을 돌려준다. 필드가 없으면 빈 문자열.</summary>
    function  GetText: string;
    /// <summary>수정할 수 있는 연결 필드에 편집 문자열(<c>Text</c>)을 쓴다.</summary>
    procedure SetText(const AValue: string);
    /// <summary>연결된 필드가 없거나 값이 Null 이면 True 를 돌려준다.</summary>
    function  IsNull: Boolean;
    /// <summary>수정할 수 있는 연결 필드의 값을 Null 로 지운다.</summary>
    procedure Clear;
    /// <summary>연결된 필드의 값을 64비트 정수로 읽는다. 필드가 없거나 Null 이면 0.</summary>
    function  GetAsInteger: Int64;
    /// <summary>수정할 수 있는 연결 필드에 64비트 정수 값을 쓴다.</summary>
    procedure SetAsInteger(const AValue: Int64);
    /// <summary>연결된 필드의 값을 배정밀도 실수로 읽는다. 필드가 없거나 Null 이면 0.</summary>
    function  GetAsFloat: Double;
    /// <summary>수정할 수 있는 연결 필드에 배정밀도 실수 값을 쓴다.</summary>
    procedure SetAsFloat(const AValue: Double);
    /// <summary>수정할 수 있는 필드에 십진수를 자릿수 그대로 쓴다. 필드가 담지 못하는 수는 예외다.</summary>
    procedure SetAsDecimal(const AValue: TDecimal);
    /// <summary>연결된 필드의 값을 불리언으로 읽는다. 필드가 없거나 Null 이면 False.</summary>
    function  GetAsBoolean: Boolean;
    /// <summary>수정할 수 있는 연결 필드에 불리언 값을 쓴다.</summary>
    procedure SetAsBoolean(const AValue: Boolean);
    /// <summary>연결된 필드의 값을 날짜·시각으로 읽는다. 필드가 없거나 Null 이면 0.</summary>
    function  GetAsDateTime: TDateTime;
    /// <summary>수정할 수 있는 연결 필드에 날짜·시각 값을 쓴다.</summary>
    procedure SetAsDateTime(const AValue: TDateTime);
    /// <summary>연결된 필드의 값을 바이트 배열로 읽는다. 필드가 없거나 Null 이면 nil.</summary>
    function  GetAsBytes: TBytes;
    /// <summary>수정할 수 있는 연결 필드에 바이트 배열을 쓴다.</summary>
    procedure SetAsBytes(const AValue: TBytes);
    /// <summary>필드를 수정할 수 있는지 링크에 묻는다. 링크가 없으면 False.</summary>
    function  CanModify: Boolean;
    /// <summary>링크를 통해 편집을 요청한다. 링크가 없으면 False.</summary>
    function  BeginEdit: Boolean;
    /// <summary>링크에 컨트롤의 입력값이 바뀌었음을 표시한다.</summary>
    procedure MarkModified;
    /// <summary>링크가 편집 중이면 True 를 돌려준다.</summary>
    function  IsEditing: Boolean;
    /// <summary>링크의 <c>UpdateRecord</c> 로 컨트롤의 수정값을 반영한다. 검증 예외는 호출측으로 전파한다.</summary>
    procedure CommitRecord;
    /// <summary>이동·편집·삽입·삭제·정렬·필터 기능을 고정 집합으로 돌려준다. 실제 수정 가능 여부는 <see cref="CanModify"/> 로 확인한다.</summary>
    function  Capabilities: TDataCapabilities;
    { 주의: 무동작이다. 데이터셋 경로의 통지는 TFieldDataLink.OnDataChange 가 이미 컨트롤로
      직접 보내고 있어, 여기서 또 보내면 한 번의 변화에 화면이 두 번 갱신된다.
      계약을 채우는 것은 호출측(링크)이 소스 종류를 몰라도 되게 하기 위함이다. }
    /// <summary>관찰자 등록 요청을 무시한다. 변경 통지는 링크의 <c>OnDataChange</c> 가 보낸다.</summary>
    procedure AddObserver(const AObserver: IDataObserver);
    /// <summary>관찰자 해제 요청을 무시한다.</summary>
    procedure RemoveObserver(const AObserver: IDataObserver);
  end;

  /// <summary>
  ///   <c>TDataSet</c> 을 <see cref="IDataCursor"/> 로 보이게 하는 어댑터(그리드용).
  /// </summary>
  /// <remarks>
  ///   주의: <b>커서 이동을 최소화한다.</b> 그리드는 페인트마다 보이는 행을 훑으므로, 요청된
  ///   행이 이미 현재 위치면 움직이지 않는다. 데이터셋의 <c>RecNo</c> 는 1-based 이고
  ///   계약은 0-based 라 여기서 변환한다.
  ///
  ///   <para>주의: <b>이 어댑터만으로 <c>TDBGrid</c> 를 대체할 수 없다.</b> 그리드가 셀을
  ///   훑으려면 여기 없는 세 가지가 더 필요하다 — (1) 훑는 동안 <c>DisableControls</c>
  ///   (안 걸면 같은 <c>DataSource</c> 에 붙은 편집 컨트롤이 스캔 커서를 따라다닌다),
  ///   (2) 훑은 뒤 <c>RecNo</c> <b>복원</b>(안 하면 마지막으로 그린 행이 "현재 레코드"가
  ///   된다), (3) 편집·삽입 중에는 이동 자체를 하지 않기(<c>CheckBrowseMode</c> 가 미완성
  ///   편집을 조기 <c>Post</c> 시킨다 — 스크롤만으로 데이터가 확정되는 손상).
  ///   <c>Vcl.DBGrids.HandleGetCellText</c> 가 이 셋을 모두 갖고 있고, 전부 실제 버그를 고친
  ///   흔적이다. 계약에 편집 상태와 스캔 범위 개념이 생기기 전에는 갈아끼우면 회귀한다.</para>
  ///
  ///   <para>주의: <b>그리드가 갖고 있던 세 규칙이 이제 여기 있다</b> — 스캔 구간의
  ///   <c>DisableControls</c> 와 <c>RecNo</c> 복원은 <see cref="BeginScan"/>/<see cref="EndScan"/>
  ///   이, "편집 중에는 다른 행으로 옮기지 않는다"는 <c>EnsureRow</c> 가 맡는다. 셋 다 실제
  ///   버그를 고친 흔적이라 어느 하나라도 빠지면 회귀한다.</para>
  /// </remarks>
  TDataSetCursor = class(TInterfacedObject, IDataCursor, IDecimalCursor)
  private
    FDataSet: TDataSet;
    /// <summary>스캔 중첩 깊이. 안쪽 <c>EndScan</c> 이 바깥 스캔을 끝내지 않게 한다.</summary>
    FScanDepth: Integer;
    /// <summary>스캔 시작 시 위치(1-based). 유효하지 않으면 -1.</summary>
    FScanSavedRecNo: Integer;
    /// <summary>이 스캔이 <c>DisableControls</c> 를 실제로 걸었는지.</summary>
    FScanDisabled: Boolean;
    { 훑는 동안 떼어 둔 앱의 스크롤 처리기(BeginScan 참조). }
    FScanBeforeScroll: TDataSetNotifyEvent;
    FScanAfterScroll: TDataSetNotifyEvent;
    FOnRowEntered: TProc<Integer>;
    FEnteredRow: Integer;
    /// <summary>요청한 행으로 옮긴다(이미 그 행이면 움직이지 않는다). 성공하면 True.</summary>
    function  EnsureRow(ARecNo: Integer): Boolean;
    /// <summary>인덱스로 필드를 얻는다. 범위를 벗어나면 nil.</summary>
    function  FieldAt(AIndex: Integer): TField;
  public
    /// <summary>훑는 동안 커서가 새 행에 놓일 때마다 부른다(그 행 번호, 0부터). 훑는 쪽이 행마다 덧붙여 읽을 것이 있을 때 쓴다.</summary>
    property OnRowEntered: TProc<Integer> read FOnRowEntered write FOnRowEntered;
    /// <summary>어댑터를 만든다.</summary>
    /// <param name="ADataSet">감쌀 데이터셋. <b>소유하지 않는다.</b></param>
    constructor Create(ADataSet: TDataSet);
    destructor Destroy; override;

    { IDataCursor }
    /// <summary>데이터셋의 필드 개수를 돌려준다. 데이터셋이 없으면 0.</summary>
    function  FieldCount: Integer;
    /// <summary>지정한 필드의 이름·논리 타입·크기·읽기 전용 여부·표시 이름을 돌려준다. 필드가 없으면 기본값.</summary>
    function  FieldInfo(AIndex: Integer): TFieldInfo;
    /// <summary>필드 이름을 대소문자 구분 없이 찾아 0-based 인덱스를 돌려준다. 없으면 -1.</summary>
    function  IndexOfField(const AName: string): Integer;
    /// <summary>활성 데이터셋이 보고하는 레코드 수를 돌려준다. 데이터셋이 없거나 비활성이면 0.</summary>
    function  RecordCount: Integer;
    /// <summary>활성 데이터셋의 <c>RecNo</c> 에서 1을 빼 0-based 위치를 돌려준다. 데이터셋이 없거나 비활성이면 -1.</summary>
    function  RecNo: Integer;
    /// <summary>지정한 0-based 행으로 이동을 시도한다. 편집·삽입 중에는 다른 행으로 이동하지 않는다.</summary>
    /// <remarks>주의: 이동 실패를 반환하지 않는다. 이동 결과는 <see cref="RecNo"/> 로 확인한다.</remarks>
    procedure MoveTo(ARecNo: Integer);
    /// <summary>현재 행에서 지정한 필드가 없거나 값이 Null 이면 True 를 돌려준다.</summary>
    function  IsNull(AField: Integer): Boolean;
    /// <summary>현재 행에서 지정한 필드의 화면 표시용 문자열(<c>DisplayText</c>)을 돌려준다. 필드가 없으면 빈 문자열.</summary>
    function  GetAsString(AField: Integer): string;
    /// <summary>현재 행에서 지정한 필드의 값을 64비트 정수로 읽는다. 필드가 없거나 Null 이면 0.</summary>
    function  GetAsInteger(AField: Integer): Int64;
    /// <summary>현재 행에서 지정한 필드의 값을 배정밀도 실수로 읽는다. 필드가 없거나 Null 이면 0.</summary>
    function  GetAsFloat(AField: Integer): Double;
    /// <summary>현재 행에서 지정한 필드의 <c>Value</c> 를 돌려준다. 필드가 없으면 Null.</summary>
    function  GetValue(AField: Integer): Variant;
    /// <summary>지정한 0-based 행으로 이동해 필드의 표시 문자열을 읽는다. 이동할 수 없거나 필드가 없으면 빈 문자열.</summary>
    function  GetAsStringAt(ARecNo, AField: Integer): string;
    /// <summary>정수, 금액, 십진 필드면 True.</summary>
    function  IsDecimalField(AField: Integer): Boolean;
    /// <summary>실수 필드면 True.</summary>
    function  IsRealField(AField: Integer): Boolean;
    /// <summary>날짜 필드면 True. 시각만 든 필드는 False.</summary>
    function  IsDateField(AField: Integer): Boolean;
    /// <summary>지정한 0-based 행의 값을 십진수로 읽는다. Null 이거나 이동할 수 없으면 False.</summary>
    function  TryGetDecimalAt(ARecNo, AField: Integer; out AValue: TDecimal): Boolean;
    /// <summary>현재 행의 값을 십진수로 읽는다. Null 이면 False.</summary>
    function  TryGetDecimal(AField: Integer; out AValue: TDecimal): Boolean;
    /// <summary>지정한 0-based 행의 실수나 날짜 값을 읽는다. Null 이거나 이동할 수 없으면 False.</summary>
    function  TryGetRealAt(ARecNo, AField: Integer; out AValue: Double): Boolean;
    /// <summary>현재 행의 실수나 날짜 값을 읽는다. Null 이면 False.</summary>
    function  TryGetReal(AField: Integer; out AValue: Double): Boolean;
    /// <summary>지정한 0-based 행으로 이동해 필드가 Null 인지 확인한다. 이동할 수 없거나 필드가 없으면 True.</summary>
    function  IsNullAt(ARecNo, AField: Integer): Boolean;
    /// <summary>데이터셋 상태를 비활성·탐색·편집·삽입으로 구분해 돌려준다.</summary>
    function  State: TDataState;
    /// <summary>첫 스캔을 시작할 때 활성 데이터셋의 위치를 저장하고 연결된 컨트롤의 갱신을 막는다.</summary>
    procedure BeginScan;
    /// <summary>가장 바깥쪽 스캔이 끝나면 가능한 경우 저장한 행으로 돌아가고 컨트롤의 갱신을 다시 허용한다.</summary>
    procedure EndScan;
    /// <summary>지정한 0-based 행과 필드 인덱스에 고정된 새 바인딩을 만든다.</summary>
    function  BindFieldAt(ARecNo, AField: Integer): IFieldBinding;
    /// <summary>이동·편집·삽입·삭제·정렬·필터 기능을 고정 집합으로 돌려준다.</summary>
    /// <remarks>주의: 개별 데이터셋에서 이 기능을 실제로 지원하는지는 검사하지 않는다.</remarks>
    function  Capabilities: TDataCapabilities;
  end;

  /// <summary>
  ///   <c>TDataSet</c> 의 <b>특정 행·특정 필드</b>에 고정된 쓰기용 바인딩(그리드 셀용).
  /// </summary>
  /// <remarks>
  ///   주의: <c>TFieldDataLink</c> 를 쓰는 <see cref="TDataSetFieldBinding"/> 과 다른 물건이다.
  ///   그쪽은 <b>현재 레코드를 따라다니는</b> 단일 값 컨트롤용이고, 이쪽은 <b>지정한 행에
  ///   고정</b>된다 — 그리드는 커서가 어디 있든 사용자가 고른 셀을 고쳐야 한다.
  ///
  ///   <para>값 쓰기는 <b>즉시</b> 필드에 반영한다(<c>TDataSetFieldBinding</c> 과 같다).
  ///   되돌리기는 데이터셋의 <c>Cancel</c> 이 맡으므로 JSON 소스처럼 보류 값을 둘 이유가 없다.
  ///   <see cref="CommitRecord"/> 는 <b><c>Post</c> 하지 않는다</b> — 셀 하나를 확정하는 것이
  ///   레코드를 확정하는 것은 아니고, 행 이탈 시점을 정하는 것은 그리드의 몫이다.</para>
  /// </remarks>
  TDataSetRowBinding = class(TInterfacedObject, IFieldBinding, IDecimalFieldBinding)
  private
    FDataSet: TDataSet;
    /// <summary>고정된 0-based 행 번호.</summary>
    FRecNo: Integer;
    FFieldIndex: Integer;
    /// <summary>
    ///   커서를 <b>움직이지 않고</b> 필드 객체만 얻는다. 범위를 벗어나면 nil.
    /// </summary>
    /// <remarks>
    ///   메타데이터·능력 조회가 행 이동을 유발하면 안 된다 — <c>CanModify</c> 를 묻는 것만으로
    ///   화면 선택이 움직이는 부작용이 생긴다.
    /// </remarks>
    function  FieldObject: TField;
    /// <summary>대상 행으로 옮긴 뒤 필드를 돌려준다. 옮길 수 없으면 nil.</summary>
    function  Field: TField;
    /// <summary>대상 행으로 옮기고 편집 상태에 들어간다. 성공하면 True.</summary>
    function  EnsureEditing: Boolean;
  public
    /// <summary>바인딩을 만든다.</summary>
    /// <param name="ADataSet">대상 데이터셋. <b>소유하지 않는다.</b></param>
    /// <param name="ARecNo">0-based 행 번호.</param>
    /// <param name="AFieldIndex">0-based 필드 인덱스.</param>
    constructor Create(ADataSet: TDataSet; ARecNo, AFieldIndex: Integer);

    { IFieldBinding }
    /// <summary>대상 필드와 행이 유효한지 커서 이동 없이 확인한다. 레코드 수 범위 밖이라도 편집·삽입 중인 현재 행은 포함한다.</summary>
    function  IsBound: Boolean;
    /// <summary>커서 이동 없이 대상 필드의 이름을 돌려준다. 필드가 없으면 빈 문자열.</summary>
    function  FieldName: string;
    /// <summary>커서 이동 없이 대상 필드의 이름·논리 타입·크기·읽기 전용 여부·표시 이름을 돌려준다. 필드가 없으면 기본값.</summary>
    function  FieldInfo: TFieldInfo;
    /// <summary>대상 행으로 이동해 필드의 편집 문자열(<c>Text</c>)을 읽는다. 이동할 수 없거나 필드가 없으면 빈 문자열.</summary>
    function  GetText: string;
    /// <summary>대상 행을 편집할 수 있으면 필드에 편집 문자열(<c>Text</c>)을 바로 쓴다.</summary>
    procedure SetText(const AValue: string);
    /// <summary>대상 행으로 이동할 수 없거나 필드가 없거나 값이 Null 이면 True 를 돌려준다.</summary>
    function  IsNull: Boolean;
    /// <summary>대상 행을 편집할 수 있으면 필드의 값을 Null 로 지운다.</summary>
    procedure Clear;
    /// <summary>대상 행으로 이동해 필드 값을 64비트 정수로 읽는다. 필드를 읽을 수 없거나 Null 이면 0.</summary>
    function  GetAsInteger: Int64;
    /// <summary>대상 행을 편집할 수 있으면 필드에 64비트 정수 값을 바로 쓴다.</summary>
    procedure SetAsInteger(const AValue: Int64);
    /// <summary>대상 행으로 이동해 필드 값을 배정밀도 실수로 읽는다. 필드를 읽을 수 없거나 Null 이면 0.</summary>
    function  GetAsFloat: Double;
    /// <summary>대상 행을 편집할 수 있으면 필드에 배정밀도 실수 값을 바로 쓴다.</summary>
    procedure SetAsFloat(const AValue: Double);
    /// <summary>수정할 수 있는 필드에 십진수를 자릿수 그대로 쓴다. 필드가 담지 못하는 수는 예외다.</summary>
    procedure SetAsDecimal(const AValue: TDecimal);
    /// <summary>대상 행으로 이동해 필드 값을 불리언으로 읽는다. 필드를 읽을 수 없거나 Null 이면 False.</summary>
    function  GetAsBoolean: Boolean;
    /// <summary>대상 행을 편집할 수 있으면 필드에 불리언 값을 바로 쓴다.</summary>
    procedure SetAsBoolean(const AValue: Boolean);
    /// <summary>대상 행으로 이동해 필드 값을 날짜·시각으로 읽는다. 필드를 읽을 수 없거나 Null 이면 0.</summary>
    function  GetAsDateTime: TDateTime;
    /// <summary>대상 행을 편집할 수 있으면 필드에 날짜·시각 값을 바로 쓴다.</summary>
    procedure SetAsDateTime(const AValue: TDateTime);
    /// <summary>대상 행으로 이동해 필드 값을 바이트 배열로 읽는다. 필드를 읽을 수 없거나 Null 이면 nil.</summary>
    function  GetAsBytes: TBytes;
    /// <summary>대상 행을 편집할 수 있으면 필드에 바이트 배열을 바로 쓴다.</summary>
    procedure SetAsBytes(const AValue: TBytes);
    /// <summary>커서 이동 없이 유효한 행과 쓰기 가능한 데이터셋·데이터 필드인지 확인한다.</summary>
    function  CanModify: Boolean;
    /// <summary>수정할 수 있으면 대상 행으로 이동하고 편집을 시작한다. 그 행을 이미 편집·삽입 중이어도 True.</summary>
    function  BeginEdit: Boolean;
    /// <summary>필드에 직접 쓰면 데이터셋이 수정 상태를 표시하므로 별도로 처리하지 않는다.</summary>
    procedure MarkModified;
    /// <summary>대상 행이 현재 행이고 데이터셋이 편집·삽입 중이면 True 를 돌려준다.</summary>
    function  IsEditing: Boolean;
    /// <summary>값은 필드에 이미 반영되어 있으므로 아무 동작도 하지 않는다.</summary>
    /// <remarks>주의: 이 호출은 레코드를 <c>Post</c> 하지 않는다. 레코드 확정은 그리드가 맡는다.</remarks>
    procedure CommitRecord;
    /// <summary>이동·편집·삽입·삭제·정렬·필터 기능을 고정 집합으로 돌려준다. 실제 수정 가능 여부는 <see cref="CanModify"/> 로 확인한다.</summary>
    function  Capabilities: TDataCapabilities;
    { 데이터셋 경로의 통지는 그리드가 자기 TDataLink 로 받는다 — 여기서 또 보내면
      한 번의 변화에 두 번 갱신된다(TDataSetFieldBinding 과 같은 사정). }
    /// <summary>관찰자 등록 요청을 무시한다. 그리드는 자체 데이터 링크에서 통지를 받는다.</summary>
    procedure AddObserver(const AObserver: IDataObserver);
    /// <summary>관찰자 해제 요청을 무시한다.</summary>
    procedure RemoveObserver(const AObserver: IDataObserver);
  end;

/// <summary>
///   <c>TFieldType</c> 을 소스 중립 <see cref="TDataType"/> 으로 옮깁니다.
/// </summary>
/// <param name="AType">VCL 필드 타입.</param>
/// <returns>대응하는 논리 타입. 모르는 타입은 <c>dtUnknown</c>.</returns>
function FieldTypeToDataType(AType: TFieldType): TDataType;

/// <summary>지금 받는 「데이터셋이 바뀌었다」 통지가 그리드의 읽기 스캔이 끝나며 나간 메아리인가.</summary>
/// <param name="ADataSet">통지를 보낸 데이터셋.</param>
/// <returns>메아리면 True — 내용은 그대로이므로 다시 읽거나 그릴 것이 없다.</returns>
/// <remarks>데이터 링크의 <c>DataSetChanged</c> 맨 앞에서 본다. 통지는 보내는 스레드에서 동기로 오므로 그 안에서만 참이다.</remarks>
function IsScanEcho(ADataSet: TDataSet): Boolean;

/// <summary>나눠 가져오는 데이터셋이면 남은 행을 마저 가져온다. 전 레코드를 한 번에 보여야 하는 컨트롤이 읽기 전에 부른다.</summary>
/// <param name="ADataSet">대상 데이터셋. 닫혀 있거나 편집 중이면 아무 일도 하지 않는다.</param>
/// <remarks>주의: 부르지 않으면 FireDAC 의 기본 설정에서 첫 묶음(50행)까지만 목록에 나온다. 행이 아주 많은 질의에서는 이 호출이 오래 걸린다.</remarks>
procedure FetchAllRows(ADataSet: TDataSet);

/// <summary>필드 값을 참·거짓으로 읽는다. 불리언 필드가 아니어도 된다(숫자는 0 이 아니면 참, 글자는 true/y/yes/t/1).</summary>
/// <param name="AField">읽을 필드(nil 이 아니고 NULL 이 아니어야 한다).</param>
/// <returns>참·거짓.</returns>
function FieldAsBoolean(AField: TField): Boolean;
/// <summary>참·거짓을 필드의 형에 맞춰 쓴다(불리언·숫자 0/1·글자는 지금 든 표기를 따른다).</summary>
/// <param name="AField">쓸 필드.</param>
/// <param name="AValue">쓸 값.</param>
procedure FieldSetBoolean(AField: TField; AValue: Boolean);
/// <summary>필드 값을 날짜·시각으로 읽는다. 날짜 필드가 아니어도 된다(숫자는 날짜 값, 글자는 ISO 8601 이나 지역 형식).</summary>
/// <param name="AField">읽을 필드(nil 이 아니고 NULL 이 아니어야 한다).</param>
/// <returns>날짜·시각. 읽지 못한 글자는 0.</returns>
function FieldAsDateTime(AField: TField): TDateTime;
/// <summary>날짜·시각을 필드의 형에 맞춰 쓴다(날짜 필드·숫자·ISO 8601 글자).</summary>
/// <param name="AField">쓸 필드.</param>
/// <param name="AValue">쓸 값.</param>
procedure FieldSetDateTime(AField: TField; const AValue: TDateTime);

/// <summary>지금 놓인 레코드의 지문 — BLOB 이 아닌 필드 값을 이어 낸 해시.</summary>
/// <param name="ADataSet">열려 있는 데이터셋.</param>
/// <returns>지문. 같은 레코드를 다시 읽으면 같은 값이고, 값이 하나라도 달라지면 (거의 언제나) 달라진다.</returns>
/// <remarks>레코드 목록 컨트롤이 「화면의 그 항목이 아직 그 레코드인가」를 커서를 옮기지 않고 확인하는 데 쓴다.</remarks>
function RecordFingerprint(ADataSet: TDataSet): Cardinal;

/// <summary>데이터셋 커서가 놓인 행(0부터). 삽입 중이라 레코드 번호가 없으면 맨 끝 다음 줄.</summary>
function DataSetCurrentRow(ADataSet: TDataSet): Integer;

implementation

threadvar
  GScanEchoDataSet: TDataSet;

{ TFieldType → TDataType 매핑표. else-if 체인 대신 표로 둔다 — 새 타입을 붙일 때
  코드가 아니라 이 표만 늘어난다. }
type
  TFieldTypeMap = record
    Src: TFieldType;
    Dst: TDataType;
  end;

const
  CFieldTypeMap: array[0..19] of TFieldTypeMap = (
    (Src: ftString;       Dst: dtString),
    (Src: ftWideString;   Dst: dtString),
    (Src: ftFixedChar;    Dst: dtString),
    (Src: ftFixedWideChar;Dst: dtString),
    (Src: ftGuid;         Dst: dtString),
    (Src: ftSmallint;     Dst: dtInteger),
    (Src: ftInteger;      Dst: dtInteger),
    (Src: ftWord;         Dst: dtInteger),
    (Src: ftLargeint;     Dst: dtInteger),
    (Src: ftAutoInc;      Dst: dtInteger),
    (Src: ftFloat;        Dst: dtFloat),
    (Src: ftExtended;     Dst: dtFloat),
    (Src: ftSingle;       Dst: dtFloat),
    (Src: ftCurrency;     Dst: dtCurrency),
    (Src: ftBCD;          Dst: dtCurrency),
    (Src: ftFMTBcd;       Dst: dtCurrency),
    (Src: ftBoolean;      Dst: dtBoolean),
    (Src: ftDate;         Dst: dtDate),
    (Src: ftTime;         Dst: dtTime),
    (Src: ftDateTime;     Dst: dtDateTime)
  );

function FieldTypeToDataType(AType: TFieldType): TDataType;
begin
  Result := dtUnknown;

  for var I := Low(CFieldTypeMap) to High(CFieldTypeMap) do
  begin
    if CFieldTypeMap[I].Src = AType then
    begin
      Exit(CFieldTypeMap[I].Dst);
    end;
  end;

  { BLOB 계열은 종류가 많아 표 대신 범위로 본다. }
  if AType in [ftMemo, ftWideMemo, ftFmtMemo] then
  begin
    Exit(dtMemo);
  end;

  if AType in [ftBlob, ftGraphic, ftTypedBinary, ftOraBlob, ftBytes, ftVarBytes] then
  begin
    Result := dtBlob;
  end;
end;

{ 요청 행으로 옮긴다(이미 그 행이면 움직이지 않는다). 커서와 행 바인딩이 같은 규칙을
  쓰도록 유닛 함수로 둔다 — 두 벌이 되면 한쪽만 고쳐지고 미묘하게 갈린다. }
function IsScanEcho(ADataSet: TDataSet): Boolean;
begin
  Result := (ADataSet <> nil) and (GScanEchoDataSet = ADataSet);
end;

function DataSetCurrentRow(ADataSet: TDataSet): Integer;
begin
  Result := -1;
  if (ADataSet = nil) or not ADataSet.Active then
  begin
    Exit;
  end;

  Result := ADataSet.RecNo - 1;

  { 주의: 삽입 중에는 레코드 번호가 없는 데이터셋이 있다(ClientDataSet·FireDAC 은 -1 을 준다). 그 레코드를
    「행 번호를 모른다」로 두면 그리드의 맨 아래 새 행이 첫 칸만 받고 나머지 칸의 입력을 버린다. 맨 끝 다음 줄로 본다. }
  if (Result < 0) and (ADataSet.State = dsInsert) then
  begin
    Result := ADataSet.RecordCount;
  end;
end;

procedure FetchAllRows(ADataSet: TDataSet);
begin
  if (ADataSet = nil) or not ADataSet.Active or (ADataSet.State in [dsEdit, dsInsert]) then
  begin
    Exit;
  end;

  { 데이터셋 종류에 묶이지 않으려고 이름으로 찾는다 — SourceEOF(원본을 다 읽었는가)와 FetchAll 을 가진
    데이터셋(FireDAC)이면 남은 행을 마저 가져온다. 그런 멤버가 없으면 이미 전부 든 데이터셋이다. }
  var LContext := TRttiContext.Create;
  var LType := LContext.GetType(ADataSet.ClassType);
  if LType = nil then
  begin
    Exit;
  end;

  var LEof := LType.GetProperty('SourceEOF');
  var LFetch := LType.GetMethod('FetchAll');
  if (LEof = nil) or (LFetch = nil) or (LEof.PropertyType = nil) or
     (LEof.PropertyType.Handle <> TypeInfo(Boolean)) or (Length(LFetch.GetParameters) <> 0) then
  begin
    Exit;
  end;

  if not LEof.GetValue(ADataSet).AsBoolean then
  begin
    LFetch.Invoke(ADataSet, []);
  end;
end;

{ 주의: 참·거짓을 <b>불리언 필드가 아닌 필드</b>에 두는 DB 가 흔하다 — SQLite 에는 불리언 형이 없어 정수로 오고,
  오래된 스키마는 'Y'/'N' 글자를 쓴다. 그런 필드에 TField.AsBoolean 을 쓰면 변환 예외가 나, 체크박스·스위치·토글을
  묶는 순간 폼이 죽는다. 숫자는 0 이 아니면 참, 글자는 흔한 표기로 읽고, 쓸 때는 그 필드의 형에 맞춰 쓴다. }
function FieldAsBoolean(AField: TField): Boolean;
begin
  if AField.DataType = ftBoolean then
  begin
    Exit(AField.AsBoolean);
  end;

  if AField is TNumericField then
  begin
    Exit(AField.AsFloat <> 0);
  end;

  var LText := Trim(AField.AsString);
  Result := SameText(LText, 'true') or SameText(LText, 'y') or SameText(LText, 'yes') or
    SameText(LText, 't') or (LText = '1');
end;

procedure FieldSetBoolean(AField: TField; AValue: Boolean);
begin
  if AField.DataType = ftBoolean then
  begin
    AField.AsBoolean := AValue;
  end
  else
  if AField is TNumericField then
  begin
    AField.AsInteger := Ord(AValue);
  end
  else
  begin
    { 글자 필드 — 지금 든 값의 표기를 따른다(Y/N 을 쓰던 필드에 True/False 를 넣지 않는다). }
    var LOld := Trim(AField.AsString);
    if SameText(LOld, 'y') or SameText(LOld, 'n') then
    begin
      if AValue then
      begin
        AField.AsString := 'Y';
      end
      else
      begin
        AField.AsString := 'N';
      end;
    end
    else
    if (LOld = '1') or (LOld = '0') then
    begin
      AField.AsString := IntToStr(Ord(AValue));
    end
    else
    begin
      AField.AsString := BoolToStr(AValue, True);
    end;
  end;
end;

const
  { 날짜·시각 필드 — FPC 의 db 에는 델파이의 ftTimeStampOffset 이 없다 }
  DateTimeFieldTypes = [ftDate, ftTime, ftDateTime, ftTimeStamp, ftOraTimeStamp];

{ 주의: 날짜를 <b>날짜 필드가 아닌 필드</b>에 두는 DB 도 흔하다 — SQLite 는 날짜를 글자(ISO 8601)나 숫자로 둔다.
  그런 필드에 TField.AsDateTime 을 쓰면 변환 예외가 나 날짜 컨트롤을 묶는 순간 폼이 죽는다. 숫자는 날짜 값으로,
  글자는 ISO 8601 → 지역 형식 순으로 읽고(읽지 못하면 0), 쓸 때는 그 필드의 형에 맞춰 쓴다. }
function FieldAsDateTime(AField: TField): TDateTime;
begin
  if AField.DataType in DateTimeFieldTypes then
  begin
    Exit(AField.AsDateTime);
  end;

  if AField is TNumericField then
  begin
    Exit(AField.AsFloat);
  end;

  var LText := Trim(AField.AsString);
  if LText = '' then
  begin
    Exit(0);
  end;

  if not TryISO8601ToDate(LText, Result, False) then
  begin
    Result := StrToDateTimeDef(LText, 0);
  end;
end;

procedure FieldSetDecimal(AField: TField; const AValue: TDecimal);
begin
  if AField is TNumericField then
  begin
    AField.AsDecimal := AValue;
  end
  else
  begin
    AField.AsFloat := AValue.ToDouble;
  end;
end;

procedure FieldSetDateTime(AField: TField; const AValue: TDateTime);
begin
  if AField.DataType in DateTimeFieldTypes then
  begin
    AField.AsDateTime := AValue;
  end
  else
  if AField is TNumericField then
  begin
    AField.AsFloat := AValue;
  end
  else
  if Frac(AValue) = 0 then
  begin
    AField.AsString := FormatDateTime('yyyy"-"mm"-"dd', AValue);
  end
  else
  begin
    AField.AsString := FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss', AValue);
  end;
end;

function RecordFingerprint(ADataSet: TDataSet): Cardinal;
begin
  Result := 0;
  if (ADataSet = nil) or not ADataSet.Active then
  begin
    Exit;
  end;

  var LHash := THashBobJenkins.Create;
  for var I := 0 to ADataSet.FieldCount - 1 do
  begin
    var LField := ADataSet.Fields[I];

    // 큰 값(BLOB·메모)은 읽는 값이 비싸다 — 지문에서는 뺀다.
    if LField.IsBlob then
    begin
      Continue;
    end;

    if LField.IsNull then
    begin
      LHash.Update(#1);
    end
    else
    begin
      LHash.Update(LField.AsString);
    end;

    LHash.Update(#0);
  end;

  Result := Cardinal(LHash.HashAsInteger);
end;

function DataSetSeekRow(ADataSet: TDataSet; ARecNo: Integer): Boolean;
begin
  Result := False;
  if (ADataSet = nil) or not ADataSet.Active or (ARecNo < 0) then
  begin
    Exit;
  end;

  { 주의: 이미 그 행이면 움직이지 않는다 — 이 한 줄이 그리드 스크롤 비용을 좌우한다. }
  if DataSetCurrentRow(ADataSet) = ARecNo then
  begin
    Exit(True);
  end;

  { 주의: 편집·삽입 중에는 다른 행으로 옮기지 않는다. 커서 이동이 CheckBrowseMode 를 부르고,
    그것이 미완성 편집을 조기 Post 시킨다 — 스크롤이나 리페인트만으로 입력 중인 값이
    확정되는 데이터 손상이다. 다른 행은 편집이 끝난 뒤 리페인트에서 갱신된다. }
  if ADataSet.State in [dsEdit, dsInsert] then
  begin
    Exit;
  end;

  try
    ADataSet.RecNo := ARecNo + 1;
    Result := ADataSet.RecNo = ARecNo + 1;
  except
    { RecNo 를 지원하지 않는 단방향 데이터셋도 있다 — 그 경우 이 소스는 그리드에
      쓸 수 없다. 예외를 그리기 코드로 올리지 않고 실패로 알린다. }
    Result := False;
  end;
end;

{ TDataSetState → 계약의 상태. 컨트롤이 구분해야 하는 셋 외에는 전부 dstBrowse 다 —
  dsFilter·dsSetKey 등은 "미확정 편집이 있는가" 물음에 영향을 주지 않는다. }
function DataSetStateOf(ADataSet: TDataSet): TDataState;
begin
  if (ADataSet = nil) or not ADataSet.Active then
  begin
    Exit(dstInactive);
  end;

  case ADataSet.State of
    dsEdit:
      Result := dstEdit;

    dsInsert:
      Result := dstInsert;
  else
    Result := dstBrowse;
  end;
end;

{$REGION 'TDataSetCursor'}

constructor TDataSetCursor.Create(ADataSet: TDataSet);
begin
  inherited Create;

  FDataSet := ADataSet;
  FScanSavedRecNo := -1;
end;

destructor TDataSetCursor.Destroy;
begin
  { 주의: 스캔이 열린 채로 해제되면 데이터셋이 영원히 DisableControls 상태로 남는다 —
    화면이 통째로 갱신을 멈추고, 원인이 여기라는 것을 알아내기 어렵다. }
  if FScanDisabled then
  begin
    FScanDepth := 1;
    EndScan;
  end;

  inherited;
end;

function TDataSetCursor.FieldAt(AIndex: Integer): TField;
begin
  if (FDataSet = nil) or (AIndex < 0) or (AIndex >= FDataSet.FieldCount) then
  begin
    Exit(nil);
  end;

  Result := FDataSet.Fields[AIndex];
end;

function TDataSetCursor.EnsureRow(ARecNo: Integer): Boolean;
begin
  Result := DataSetSeekRow(FDataSet, ARecNo);

  if Result and Assigned(FOnRowEntered) and (FScanDepth > 0) and (ARecNo <> FEnteredRow) then
  begin
    FEnteredRow := ARecNo;
    FOnRowEntered(ARecNo);
  end;
end;

function TDataSetCursor.FieldCount: Integer;
begin
  if FDataSet = nil then
  begin
    Exit(0);
  end;

  Result := FDataSet.FieldCount;
end;

function TDataSetCursor.FieldInfo(AIndex: Integer): TFieldInfo;
begin
  Result := Default(TFieldInfo);

  var LField := FieldAt(AIndex);
  if LField = nil then
  begin
    Exit;
  end;

  Result.Name := LField.FieldName;
  Result.DataType := FieldTypeToDataType(LField.DataType);
  Result.Size := LField.Size;
  Result.ReadOnly := LField.ReadOnly;
  Result.DisplayLabel := LField.DisplayLabel;
end;

function TDataSetCursor.IndexOfField(const AName: string): Integer;
begin
  Result := -1;
  if FDataSet = nil then
  begin
    Exit;
  end;

  for var I := 0 to FDataSet.FieldCount - 1 do
  begin
    if SameText(FDataSet.Fields[I].FieldName, AName) then
    begin
      Exit(I);
    end;
  end;
end;

function TDataSetCursor.RecordCount: Integer;
begin
  if (FDataSet = nil) or not FDataSet.Active then
  begin
    Exit(0);
  end;

  Result := FDataSet.RecordCount;
end;

function TDataSetCursor.RecNo: Integer;
begin
  if (FDataSet = nil) or not FDataSet.Active then
  begin
    Exit(-1);
  end;

  { 데이터셋은 1-based, 계약은 0-based. 삽입 중인 레코드는 DataSetCurrentRow 가 자리를 정한다. }
  Result := DataSetCurrentRow(FDataSet);
end;

procedure TDataSetCursor.MoveTo(ARecNo: Integer);
begin
  EnsureRow(ARecNo);
end;

function TDataSetCursor.IsNull(AField: Integer): Boolean;
begin
  var LField := FieldAt(AField);
  Result := (LField = nil) or LField.IsNull;
end;

function TDataSetCursor.GetAsString(AField: Integer): string;
begin
  var LField := FieldAt(AField);
  if LField = nil then
  begin
    Exit('');
  end;

  { 주의: 메모 필드의 DisplayText 는 내용이 아니라 「(MEMO)」 같은 표식이다. 긴 글을 TEXT 로 두는 DB(SQLite·
    PostgreSQL)는 평범한 이름·제목 열도 메모 필드로 오므로, 그대로 쓰면 그리드와 목록의 칸이 전부 표식으로 찬다.
    메모는 내용을 준다(앱이 OnGetText 를 달았으면 그것이 정한 글을 따른다). }
  if (LField.DataType in [ftMemo, ftWideMemo, ftFmtMemo]) and not Assigned(LField.OnGetText) then
  begin
    Exit(LField.AsString);
  end;

  Result := LField.DisplayText;
end;

function TDataSetCursor.GetAsInteger(AField: Integer): Int64;
begin
  var LField := FieldAt(AField);
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := LField.AsLargeInt;
end;

function TDataSetCursor.GetAsFloat(AField: Integer): Double;
begin
  var LField := FieldAt(AField);
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := LField.AsFloat;
end;

function TDataSetCursor.GetValue(AField: Integer): Variant;
begin
  var LField := FieldAt(AField);
  if LField = nil then
  begin
    Exit(Null);
  end;

  Result := LField.Value;
end;

function TDataSetCursor.GetAsStringAt(ARecNo, AField: Integer): string;
begin
  if not EnsureRow(ARecNo) then
  begin
    Exit('');
  end;

  Result := GetAsString(AField);
end;

function TDataSetCursor.IsDecimalField(AField: Integer): Boolean;
begin
  var LField := FieldAt(AField);
  Result := (LField <> nil) and (LField.DataType in [ftShortint, ftByte, ftSmallint, ftWord, ftInteger, ftLongWord,
    ftLargeint, ftAutoInc, ftCurrency, ftBCD, ftFMTBcd]);
end;

function TDataSetCursor.IsRealField(AField: Integer): Boolean;
begin
  var LField := FieldAt(AField);
  Result := (LField <> nil) and (LField.DataType in [ftFloat, ftSingle, ftExtended]);
end;

function TDataSetCursor.TryGetDecimalAt(ARecNo, AField: Integer; out AValue: TDecimal): Boolean;
begin
  AValue := TDecimal.Zero;
  Result := EnsureRow(ARecNo) and TryGetDecimal(AField, AValue);
end;

function TDataSetCursor.TryGetDecimal(AField: Integer; out AValue: TDecimal): Boolean;
begin
  AValue := TDecimal.Zero;
  var LField := FieldAt(AField);
  Result := (LField <> nil) and not LField.IsNull;
  if Result then
  begin
    AValue := LField.AsDecimal;
  end;
end;

function TDataSetCursor.IsDateField(AField: Integer): Boolean;
begin
  var LField := FieldAt(AField);
  Result := (LField <> nil) and (LField.DataType in [ftDate, ftDateTime, ftTimeStamp]);
end;

function TDataSetCursor.TryGetRealAt(ARecNo, AField: Integer; out AValue: Double): Boolean;
begin
  AValue := 0;
  Result := EnsureRow(ARecNo) and TryGetReal(AField, AValue);
end;

function TDataSetCursor.TryGetReal(AField: Integer; out AValue: Double): Boolean;
begin
  AValue := 0;
  var LField := FieldAt(AField);
  Result := (LField <> nil) and not LField.IsNull;
  if not Result then
  begin
    Exit;
  end;

  if IsDateField(AField) then
  begin
    AValue := LField.AsDateTime;
  end
  else
  if LField.DataType = ftSingle then
  begin
    // Single 의 0.1 은 Double 로 0.100000001490116 이다 — 적힌 7자리로 읽는다.
    var LSingle: Single := LField.AsFloat;
    AValue := if IsNan(LSingle) or IsInfinite(LSingle) then LSingle else LSingle.ToDecimal.ToDouble;
  end
  else
  begin
    AValue := LField.AsFloat;
  end;
end;

function TDataSetCursor.IsNullAt(ARecNo, AField: Integer): Boolean;
begin
  if not EnsureRow(ARecNo) then
  begin
    Exit(True);
  end;

  Result := IsNull(AField);
end;

function TDataSetCursor.State: TDataState;
begin
  Result := DataSetStateOf(FDataSet);
end;

procedure TDataSetCursor.BeginScan;
begin
  Inc(FScanDepth);

  { 중첩된 안쪽 호출은 아무것도 하지 않는다 — 위치 저장은 바깥 스캔의 것이어야 한다. }
  if FScanDepth <> 1 then
  begin
    Exit;
  end;

  FScanSavedRecNo := -1;
  FScanDisabled := False;
  FEnteredRow := -1;

  if (FDataSet = nil) or not FDataSet.Active then
  begin
    Exit;
  end;

  { 주의: 훑기 전 위치를 기억하고, 훑는 동안 같은 DataSource 에 붙은 컨트롤이 스캔 커서를
    따라다니지 않게 막는다. 안 막으면 화면은 1행을 고른 채인데 편집기에는 마지막으로
    그린 레코드가 떠 있다. }
  { 주의: 편집·삽입 중에는 컨트롤을 끄지 않는다. 그 상태에서는 커서를 옮기지 않으므로(DataSetSeekRow) 끌 까닭이 없고,
    껐다 켜면 데이터셋이 「전부 바뀌었다」고 알려 같은 데이터 소스의 입력 칸이 치고 있던 글자를 필드 값으로 덮는다. }
  if FDataSet.State in [dsEdit, dsInsert] then
  begin
    Exit;
  end;

  FScanSavedRecNo := FDataSet.RecNo;
  FDataSet.DisableControls;
  FScanDisabled := True;

  { 주의: 훑는 동안은 앱의 BeforeScroll·AfterScroll 을 떼어 둔다. 값을 읽으려고 옮기는 것은 앱이 보는
    「레코드 이동」이 아니다 — 붙여 두면 그리거나 목록을 채울 때마다 처리기가 읽은 행 수만큼 돌아,
    거기서 디테일을 다시 여는 앱은 화면이 그려질 때마다 질의를 쏟아 낸다. 커서는 끝에서 제자리로 돌아온다. }
  FScanBeforeScroll := FDataSet.BeforeScroll;
  FScanAfterScroll := FDataSet.AfterScroll;
  FDataSet.BeforeScroll := nil;
  FDataSet.AfterScroll := nil;
end;

procedure TDataSetCursor.EndScan;
begin
  { 짝이 맞지 않는 호출은 무시한다 — 페인트 경로에서 예외를 던질 이유가 없다. }
  if FScanDepth = 0 then
  begin
    Exit;
  end;

  Dec(FScanDepth);
  if FScanDepth > 0 then
  begin
    Exit;
  end;

  if not FScanDisabled then
  begin
    Exit;
  end;

  FScanDisabled := False;
  try
    { 주의: 읽으려고 옮긴 커서는 반드시 되돌린다. 안 그러면 마지막으로 그린 행이 "현재
      레코드"가 된다. 편집 중이었다면 애초에 움직이지 않았으므로 되돌릴 것도 없다. }
    if (FDataSet <> nil) and FDataSet.Active and (FScanSavedRecNo >= 1) and
       not (FDataSet.State in [dsEdit, dsInsert]) and (FDataSet.RecNo <> FScanSavedRecNo) then
    begin
      try
        FDataSet.RecNo := FScanSavedRecNo;
      except
        { 스캔 중 레코드가 지워졌거나 RecNo 를 못 쓰는 소스면 되돌릴 수 없다. 복원 실패는
          화면 선택이 어긋나는 정도이고, 여기서 예외를 올리면 페인트가 통째로 죽는다. }
      end;
    end;
  finally
    if FDataSet <> nil then
    begin
      // 떼어 둔 앱의 스크롤 처리기를 되돌린다 — 커서를 제자리에 놓은 뒤라 처리기는 이 왕복을 보지 못한다.
      FDataSet.BeforeScroll := FScanBeforeScroll;
      FDataSet.AfterScroll := FScanAfterScroll;
      FScanBeforeScroll := nil;
      FScanAfterScroll := nil;

      { 주의: EnableControls 는 커서가 제자리로 돌아왔어도 「전부 바뀌었다」(deDataSetChange)를 무조건 보낸다.
        그릴 때마다 나가는 이 통지는 메아리다 — 받는 쪽이 그대로 믿으면 같은 데이터셋의 그리드 둘이 서로를
        끝없이 다시 그리고, 목록 콤보는 그릴 때마다 전 레코드를 다시 읽는다. 보내는 동안 표시를 세워
        우리 쪽 링크들이 IsScanEcho 로 걸러 내게 한다. }
      var LPrevEcho := GScanEchoDataSet;
      GScanEchoDataSet := FDataSet;
      try
        FDataSet.EnableControls;
      finally
        GScanEchoDataSet := LPrevEcho;
      end;
    end;
  end;

  FScanSavedRecNo := -1;
end;

function TDataSetCursor.BindFieldAt(ARecNo, AField: Integer): IFieldBinding;
begin
  { 주의: 매번 새로 만든다 — 하나를 캐시해 대상만 갈아 끼우면 호출자가 들고 있던 참조가
    조용히 다른 셀을 가리킨다. 쓰기는 뜨거운 경로가 아니라 이 할당이 문제되지 않는다. }
  Result := TDataSetRowBinding.Create(FDataSet, ARecNo, AField);
end;

function TDataSetCursor.Capabilities: TDataCapabilities;
begin
  Result := [dcNavigate, dcEdit, dcInsert, dcDelete, dcSort, dcFilter];
end;

{$ENDREGION}

{$REGION 'TDataSetFieldBinding'}

constructor TDataSetFieldBinding.Create(ADataLink: TFieldDataLink);
begin
  inherited Create;

  FDataLink := ADataLink;
end;

function TDataSetFieldBinding.Field: TField;
begin
  if FDataLink = nil then
  begin
    Exit(nil);
  end;

  Result := FDataLink.Field;
end;

function TDataSetFieldBinding.IsBound: Boolean;
begin
  Result := Field <> nil;
end;

function TDataSetFieldBinding.FieldName: string;
begin
  if FDataLink = nil then
  begin
    Exit('');
  end;

  Result := FDataLink.FieldName;
end;

function TDataSetFieldBinding.FieldInfo: TFieldInfo;
begin
  Result := Default(TFieldInfo);

  var LField := Field;
  if LField = nil then
  begin
    Exit;
  end;

  Result.Name := LField.FieldName;
  Result.DataType := FieldTypeToDataType(LField.DataType);
  Result.Size := LField.Size;
  Result.ReadOnly := LField.ReadOnly;
  Result.DisplayLabel := LField.DisplayLabel;
end;

function TDataSetFieldBinding.GetText: string;
begin
  var LField := Field;
  if LField = nil then
  begin
    Exit('');
  end;

  { 주의: 메모·BLOB 필드의 Text 는 내용이 아니라 「(MEMO)」 같은 종류 이름이다. 그대로 보이면 그 글자 뒤에
    친 것이 필드에 쓰여 본문을 덮는다. 내용은 AsString 으로 읽고 쓴다. }
  if LField is TBlobField then
  begin
    Exit(LField.AsString);
  end;

  { Text 는 서식이 적용된 편집용 문자열이다(DisplayText 가 아니다) — 기존 컨트롤 동작 유지. }
  Result := LField.Text;
end;

procedure TDataSetFieldBinding.SetText(const AValue: string);
begin
  var LField := Field;
  if (LField = nil) or not CanModify then
  begin
    Exit;
  end;

  if LField is TBlobField then
  begin
    LField.AsString := AValue;
    Exit;
  end;

  LField.Text := AValue;
end;

function TDataSetFieldBinding.IsNull: Boolean;
begin
  var LField := Field;
  Result := (LField = nil) or LField.IsNull;
end;

{ 타입별 접근자 — TField 로 그대로 위임한다. 미바인딩·읽기전용이면 무해한 기본값. }

procedure TDataSetFieldBinding.Clear;
begin
  var LField := Field;
  if (LField <> nil) and CanModify then
  begin
    LField.Clear;
  end;
end;

function TDataSetFieldBinding.GetAsInteger: Int64;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := LField.AsLargeInt;
end;

procedure TDataSetFieldBinding.SetAsInteger(const AValue: Int64);
begin
  var LField := Field;
  if (LField <> nil) and CanModify then
  begin
    LField.AsLargeInt := AValue;
  end;
end;

function TDataSetFieldBinding.GetAsFloat: Double;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := LField.AsFloat;
end;

procedure TDataSetFieldBinding.SetAsFloat(const AValue: Double);
begin
  var LField := Field;
  if (LField <> nil) and CanModify then
  begin
    LField.AsFloat := AValue;
  end;
end;

procedure TDataSetFieldBinding.SetAsDecimal(const AValue: TDecimal);
begin
  var LField := Field;
  if (LField <> nil) and CanModify then
  begin
    FieldSetDecimal(LField, AValue);
  end;
end;

function TDataSetFieldBinding.GetAsBoolean: Boolean;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(False);
  end;

  Result := FieldAsBoolean(LField);
end;

procedure TDataSetFieldBinding.SetAsBoolean(const AValue: Boolean);
begin
  var LField := Field;
  if (LField <> nil) and CanModify then
  begin
    FieldSetBoolean(LField, AValue);
  end;
end;

function TDataSetFieldBinding.GetAsDateTime: TDateTime;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := FieldAsDateTime(LField);
end;

procedure TDataSetFieldBinding.SetAsDateTime(const AValue: TDateTime);
begin
  var LField := Field;
  if (LField <> nil) and CanModify then
  begin
    FieldSetDateTime(LField, AValue);
  end;
end;

function TDataSetFieldBinding.GetAsBytes: TBytes;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(nil);
  end;

  Result := LField.AsBytes;
end;

procedure TDataSetFieldBinding.SetAsBytes(const AValue: TBytes);
begin
  var LField := Field;
  if (LField <> nil) and CanModify then
  begin
    LField.AsBytes := AValue;
  end;
end;

function TDataSetFieldBinding.CanModify: Boolean;
begin
  Result := (FDataLink <> nil) and FDataLink.CanModify;
end;

function TDataSetFieldBinding.BeginEdit: Boolean;
begin
  if FDataLink = nil then
  begin
    Exit(False);
  end;

  if FDataLink.Editing then
  begin
    Exit(True);
  end;

  { 주의: 데이터셋은 편집 상태로 들어가면서 「레코드가 바뀌었다」고 알린다(deRecordChange). 컨트롤은 대개
    값을 <b>바꾼 뒤에</b> 이것을 부르므로, 그 통지를 그대로 넘기면 컨트롤이 방금 받은 입력을 필드의 옛 값으로
    덮는다 — 첫 글자가 사라지고, 스위치의 첫 클릭이 튕겨 돌아온다. 들어가는 동안은 통지를 넘기지 않는다.
    레코드 내용은 그대로이므로 놓치는 것이 없다. }
  var LSaved := FDataLink.OnDataChange;
  FDataLink.OnDataChange := nil;
  try
    Result := FDataLink.Edit;
  finally
    FDataLink.OnDataChange := LSaved;
  end;
end;

procedure TDataSetFieldBinding.MarkModified;
begin
  if FDataLink <> nil then
  begin
    FDataLink.Modified;
  end;
end;

function TDataSetFieldBinding.IsEditing: Boolean;
begin
  Result := (FDataLink <> nil) and FDataLink.Editing;
end;

procedure TDataSetFieldBinding.CommitRecord;
begin
  if FDataLink <> nil then
  begin
    { 검증 실패 예외는 그대로 전파한다 — 호출측(컨트롤)이 포커스를 붙잡아야 한다. }
    FDataLink.UpdateRecord;
  end;
end;

procedure TDataSetFieldBinding.AddObserver(const AObserver: IDataObserver);
begin
  { TFieldDataLink 가 이미 통지한다 — 위 선언부 주석 참조. }
end;

procedure TDataSetFieldBinding.RemoveObserver(const AObserver: IDataObserver);
begin
end;

function TDataSetFieldBinding.Capabilities: TDataCapabilities;
begin
  { TDataSet 은 전부 할 수 있다고 본다 — 개별 데이터셋의 제약(읽기전용 쿼리 등)은
    CanModify 가 런타임에 답한다. }
  Result := [dcNavigate, dcEdit, dcInsert, dcDelete, dcSort, dcFilter];
end;

{$ENDREGION}

{$REGION 'TDataSetRowBinding'}

constructor TDataSetRowBinding.Create(ADataSet: TDataSet; ARecNo, AFieldIndex: Integer);
begin
  inherited Create;

  FDataSet := ADataSet;
  FRecNo := ARecNo;
  FFieldIndex := AFieldIndex;
end;

function TDataSetRowBinding.FieldObject: TField;
begin
  if (FDataSet = nil) or not FDataSet.Active or
     (FFieldIndex < 0) or (FFieldIndex >= FDataSet.FieldCount) then
  begin
    Exit(nil);
  end;

  Result := FDataSet.Fields[FFieldIndex];
end;

function TDataSetRowBinding.Field: TField;
begin
  Result := nil;
  if not DataSetSeekRow(FDataSet, FRecNo) then
  begin
    Exit;
  end;

  Result := FieldObject;
end;

function TDataSetRowBinding.EnsureEditing: Boolean;
begin
  Result := False;
  if not CanModify then
  begin
    Exit;
  end;

  if not DataSetSeekRow(FDataSet, FRecNo) then
  begin
    Exit;
  end;

  if FDataSet.State in [dsEdit, dsInsert] then
  begin
    Exit(True);
  end;

  { 값을 쓰려면 편집 상태여야 한다. 여기서 열지 않으면 호출측이 BeginEdit 을 잊었을 때
    TField 대입이 예외를 던진다 — 조용히 무시하는 것보다 열어 주는 편이 낫고,
    되돌리기는 데이터셋의 Cancel 이 그대로 맡는다. }
  FDataSet.Edit;
  Result := FDataSet.State in [dsEdit, dsInsert];
end;

function TDataSetRowBinding.IsBound: Boolean;
begin
  Result := False;
  if (FieldObject = nil) or (FRecNo < 0) then
  begin
    Exit;
  end;

  if FRecNo < FDataSet.RecordCount then
  begin
    Exit(True);
  end;

  { 주의: 삽입 중인 레코드는 <c>RecordCount</c> 밖일 수 있다(데이터셋마다 다르다). 그리드의
    하단 append 행이 정확히 이 경우다 — 여기서 미바인딩으로 답하면 첫 컬럼을 채운 뒤
    나머지 컬럼 입력이 <b>조용히 사라진다</b>. }
  Result := (FDataSet.State in [dsEdit, dsInsert]) and (DataSetCurrentRow(FDataSet) = FRecNo);
end;

function TDataSetRowBinding.FieldName: string;
begin
  var LField := FieldObject;
  if LField = nil then
  begin
    Exit('');
  end;

  Result := LField.FieldName;
end;

function TDataSetRowBinding.FieldInfo: TFieldInfo;
begin
  Result := Default(TFieldInfo);

  var LField := FieldObject;
  if LField = nil then
  begin
    Exit;
  end;

  Result.Name := LField.FieldName;
  Result.DataType := FieldTypeToDataType(LField.DataType);
  Result.Size := LField.Size;
  Result.ReadOnly := LField.ReadOnly;
  Result.DisplayLabel := LField.DisplayLabel;
end;

function TDataSetRowBinding.GetText: string;
begin
  var LField := Field;
  if LField = nil then
  begin
    Exit('');
  end;

  // 메모·BLOB 은 내용을 읽는다(TDataSetFieldBinding.GetText 의 주의 참조).
  if LField is TBlobField then
  begin
    Exit(LField.AsString);
  end;

  { Text 는 편집용 서식 문자열이다 — 화면 표시용 DisplayText 는 커서의 GetAsStringAt 이 준다. }
  Result := LField.Text;
end;

procedure TDataSetRowBinding.SetText(const AValue: string);
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  if FieldObject is TBlobField then
  begin
    FieldObject.AsString := AValue;
    Exit;
  end;

  FieldObject.Text := AValue;
end;

function TDataSetRowBinding.IsNull: Boolean;
begin
  var LField := Field;
  Result := (LField = nil) or LField.IsNull;
end;

procedure TDataSetRowBinding.Clear;
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  FieldObject.Clear;
end;

function TDataSetRowBinding.GetAsInteger: Int64;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := LField.AsLargeInt;
end;

procedure TDataSetRowBinding.SetAsInteger(const AValue: Int64);
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  FieldObject.AsLargeInt := AValue;
end;

function TDataSetRowBinding.GetAsFloat: Double;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := LField.AsFloat;
end;

procedure TDataSetRowBinding.SetAsFloat(const AValue: Double);
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  FieldObject.AsFloat := AValue;
end;

procedure TDataSetRowBinding.SetAsDecimal(const AValue: TDecimal);
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  FieldSetDecimal(FieldObject, AValue);
end;

function TDataSetRowBinding.GetAsBoolean: Boolean;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(False);
  end;

  Result := FieldAsBoolean(LField);
end;

procedure TDataSetRowBinding.SetAsBoolean(const AValue: Boolean);
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  FieldSetBoolean(FieldObject, AValue);
end;

function TDataSetRowBinding.GetAsDateTime: TDateTime;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(0);
  end;

  Result := FieldAsDateTime(LField);
end;

procedure TDataSetRowBinding.SetAsDateTime(const AValue: TDateTime);
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  FieldSetDateTime(FieldObject, AValue);
end;

function TDataSetRowBinding.GetAsBytes: TBytes;
begin
  var LField := Field;
  if (LField = nil) or LField.IsNull then
  begin
    Exit(nil);
  end;

  Result := LField.AsBytes;
end;

procedure TDataSetRowBinding.SetAsBytes(const AValue: TBytes);
begin
  if not EnsureEditing then
  begin
    Exit;
  end;

  FieldObject.AsBytes := AValue;
end;

function TDataSetRowBinding.CanModify: Boolean;
begin
  var LField := FieldObject;
  if (LField = nil) or not IsBound then
  begin
    Exit(False);
  end;

  { 계산·조회 필드는 쓸 수 없다 — 쓸 수 있다고 답하면 그리드가 편집기를 열어 놓고
    대입에서 예외가 난다. }
  Result := FDataSet.CanModify and not LField.ReadOnly and (LField.FieldKind = fkData);
end;

function TDataSetRowBinding.BeginEdit: Boolean;
begin
  Result := EnsureEditing;
end;

procedure TDataSetRowBinding.MarkModified;
begin
  { 값을 TField 에 직접 쓰므로 데이터셋이 이미 수정됨으로 표시한다 — 따로 알릴 것이 없다. }
end;

function TDataSetRowBinding.IsEditing: Boolean;
begin
  Result := (FDataSet <> nil) and FDataSet.Active and
    (FDataSet.State in [dsEdit, dsInsert]) and (FDataSet.RecNo = FRecNo + 1);
end;

procedure TDataSetRowBinding.CommitRecord;
begin
  { 주의: 값은 SetXxx 시점에 이미 필드에 들어갔으므로 반영할 것이 없고, Post 는 하지 않는다 —
    셀 하나의 확정이 레코드의 확정은 아니다(행을 벗어날 때 확정하는 것은 그리드의 몫).
    여기서 Post 하면 컬럼을 옮길 때마다 레코드가 확정되어, 여러 컬럼을 채우는 삽입 행이
    첫 컬럼 입력만으로 서버에 나간다. }
end;

function TDataSetRowBinding.Capabilities: TDataCapabilities;
begin
  Result := [dcNavigate, dcEdit, dcInsert, dcDelete, dcSort, dcFilter];
end;

procedure TDataSetRowBinding.AddObserver(const AObserver: IDataObserver);
begin
  { 그리드가 자기 TDataLink 로 통지를 받는다 — 위 선언부 주석 참조. }
end;

procedure TDataSetRowBinding.RemoveObserver(const AObserver: IDataObserver);
begin
end;

{$ENDREGION}

end.
