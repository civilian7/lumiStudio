/// <summary>
///   data-aware 컨트롤이 데이터에 닿는 <b>유일한 통로</b>. 소스가 <c>TDataSet</c> 이든
///   JSON DOM 이든 XML 이든, 컨트롤은 여기 선언된 인터페이스만 봅니다.
/// </summary>
/// <remarks>
///   주의: <b>왜 표현식이 아니라 커서인가</b> — 델파이 LiveBinding 은 "어떤 값이 어디로 가는가"
///   (표현식)를 추상화하다가 <b>레코드라는 개념 자체를 잃었다</b>. 이동·편집 상태·필드
///   메타데이터가 사라졌고, 그것들이 바로 <c>TDataSet</c> 이 공짜로 주던 것이었다. 여기서는
///   반대로 간다 — 표현식은 건드리지 않고 <b>소스만</b> 좁은 인터페이스로 바꾼다.
///
///   <para>주의: <b>두 벌을 만들지 않는다.</b> 컨트롤에 "TDataSource 경로"와 "인터페이스 경로"를
///   나란히 주면 두 경로가 반드시 표류한다. <c>TDataSet</c> 은 어댑터를 거쳐 이 인터페이스로
///   들어오고, 컨트롤은 인터페이스만 안다.</para>
///
///   <para>주의: <b>능력은 선언한다.</b> 소스마다 할 수 있는 일이 다르다(XML 은 읽기전용일 수
///   있고, JSON PATCH 는 데이터셋의 상태 머신과 다르다). 컨트롤은
///   <see cref="IFieldBinding.Capabilities"/> 를 보고 <b>없는 기능의 UI 를 비활성</b>시킨다 —
///   런타임에 실패하는 것이 아니라. LiveBinding 이 하지 않아 문제가 됐던 부분이다.</para>
/// </remarks>
unit System.DataBinding;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Decimals;
{$ENDREGION}

type
  /// <summary>데이터 소스가 지원하는 기능 하나.</summary>
  TDataCapability = (
    /// <summary>레코드 이동(다음/이전/처음/끝).</summary>
    dcNavigate,
    /// <summary>기존 레코드 값 수정.</summary>
    dcEdit,
    /// <summary>레코드 추가.</summary>
    dcInsert,
    /// <summary>레코드 삭제.</summary>
    dcDelete,
    /// <summary>정렬.</summary>
    dcSort,
    /// <summary>필터.</summary>
    dcFilter
  );

  /// <summary>데이터 소스가 지원하는 기능 집합.</summary>
  TDataCapabilities = set of TDataCapability;

  /// <summary>
  ///   소스의 편집 상태 — 컨트롤이 실제로 구분해야 하는 것만.
  /// </summary>
  /// <remarks>
  ///   주의: <c>TDataSetState</c> 를 흉내 내지 않는다. 그리드가 알아야 하는 것은
  ///   "<b>지금 미확정 편집이 있는가</b>" 하나뿐이다 — 있으면 다른 행을 그리려고 커서를
  ///   옮기는 순간 <c>CheckBrowseMode</c> 가 그것을 조기 확정시켜 <b>스크롤만으로 데이터가
  ///   커밋되는</b> 손상이 난다. 필터·검색 같은 상태는 컨트롤이 구분할 이유가 없어 뺐다.
  /// </remarks>
  TDataState = (
    /// <summary>소스가 없거나 닫혀 있다 — 값을 읽을 수 없다.</summary>
    dstInactive,
    /// <summary>탐색 중(미확정 편집 없음).</summary>
    dstBrowse,
    /// <summary>기존 레코드를 편집 중.</summary>
    dstEdit,
    /// <summary>새 레코드를 삽입 중.</summary>
    dstInsert
  );

  /// <summary>필드의 논리 타입 — 소스 중립. <c>TFieldType</c> 전체를 흉내 내지 않는다.</summary>
  TDataType = (
    dtUnknown,
    dtString,
    dtInteger,
    dtFloat,
    dtCurrency,
    dtBoolean,
    dtDate,
    dtTime,
    dtDateTime,
    dtBlob,
    dtMemo
  );

  /// <summary>필드 하나의 메타데이터.</summary>
  TFieldInfo = record
    Name: string;
    DataType: TDataType;
    Size: Integer;
    ReadOnly: Boolean;
    /// <summary>화면에 쓸 이름. 비어 있으면 <c>Name</c> 을 쓴다.</summary>
    DisplayLabel: string;
  end;

  /// <summary>
  ///   소스가 값·위치 변화를 알릴 대상.
  /// </summary>
  /// <remarks>
  ///   주의: <b>계약의 비대칭을 없애기 위한 것이다.</b> 데이터셋 경로는 <c>TFieldDataLink</c> 가
  ///   알아서 통지하는데 JSON 경로는 호출측이 직접 갱신해야 했다. 그 상태로 컨트롤을 더
  ///   옮기면 소스에 따라 "값이 안 바뀌는" 컨트롤이 생긴다.
  /// </remarks>
  IDataObserver = interface
    ['{9E2A5C71-3B48-4D9A-A6E2-7C1F8B4D3E52}']
    /// <summary>현재 레코드나 값이 바뀌었다 — 화면을 다시 읽어야 한다.</summary>
    procedure BindingDataChanged;
  end;

  /// <summary>
  ///   <b>필드 하나</b>에 대한 바인딩 — <c>TDBEdit</c> 같은 단일 값 컨트롤이 쓰는 계약.
  /// </summary>
  /// <remarks>
  ///   주의: 전체 커서가 아니라 필드 단위인 것이 요점이다. 실제 data-aware 컨트롤이 쓰는 것은
  ///   "현재 레코드의 이 필드 값 읽기/쓰기 + 편집 상태" 뿐이라, 계약을 그만큼만 좁혔다.
  ///   넓게 잡으면 구현체마다 쓰지도 않는 메서드를 채워야 한다.
  /// </remarks>
  IFieldBinding = interface
    ['{4C4C1E4A-9C4D-4C2B-9B4A-2F1D6B8E5A31}']
    /// <summary>바인딩이 실제로 걸렸는지(소스·필드명이 모두 유효한지).</summary>
    function  IsBound: Boolean;
    /// <summary>바인딩된 필드명. 미바인딩이면 빈 문자열.</summary>
    function  FieldName: string;
    /// <summary>필드 메타데이터. 미바인딩이면 기본값.</summary>
    function  FieldInfo: TFieldInfo;

    /// <summary>화면에 표시할 문자열(서식 적용된 값). 미바인딩이면 빈 문자열.</summary>
    function  GetText: string;
    /// <summary>문자열로 값을 쓴다. <see cref="CanModify"/> 가 False 면 무시한다.</summary>
    /// <param name="AValue">쓸 값.</param>
    procedure SetText(const AValue: string);
    /// <summary>현재 값이 NULL 인지.</summary>
    function  IsNull: Boolean;
    /// <summary>값을 NULL 로 지운다. <see cref="CanModify"/> 가 False 면 무시한다.</summary>
    procedure Clear;

    { 주의: 타입별 접근자 — 실제 컨트롤이 쓰는 것만 뒀다(정수 5·날짜 4·불리언 4·실수 2·바이트 2).
      GetText 로만 다루면 컨트롤마다 문자열 파싱을 다시 써야 하고, 로케일에 따라
      숫자·날짜가 왕복에서 깨진다. }
    /// <summary>정수 값. 값이 없거나 변환할 수 없으면 0.</summary>
    function  GetAsInteger: Int64;
    /// <summary>정수 값을 쓴다.</summary>
    /// <param name="AValue">쓸 값.</param>
    procedure SetAsInteger(const AValue: Int64);
    /// <summary>실수 값. 값이 없거나 변환할 수 없으면 0.</summary>
    function  GetAsFloat: Double;
    /// <summary>실수 값을 쓴다.</summary>
    /// <param name="AValue">쓸 값.</param>
    procedure SetAsFloat(const AValue: Double);
    /// <summary>불리언 값. 값이 없으면 False.</summary>
    function  GetAsBoolean: Boolean;
    /// <summary>불리언 값을 쓴다.</summary>
    /// <param name="AValue">쓸 값.</param>
    procedure SetAsBoolean(const AValue: Boolean);
    /// <summary>날짜·시각 값. 값이 없으면 0.</summary>
    function  GetAsDateTime: TDateTime;
    /// <summary>날짜·시각 값을 쓴다.</summary>
    /// <param name="AValue">쓸 값.</param>
    procedure SetAsDateTime(const AValue: TDateTime);
    /// <summary>이진 값(BLOB). 값이 없으면 빈 배열.</summary>
    function  GetAsBytes: TBytes;
    /// <summary>이진 값을 쓴다.</summary>
    /// <param name="AValue">쓸 값.</param>
    procedure SetAsBytes(const AValue: TBytes);
    /// <summary>지금 이 필드를 고칠 수 있는지(읽기전용·소스 상태 포함).</summary>
    function  CanModify: Boolean;

    /// <summary>
    ///   편집을 시작한다. 이미 편집 중이면 True 를 그대로 돌려준다.
    /// </summary>
    /// <returns>편집 상태에 들어갔으면 True.</returns>
    function  BeginEdit: Boolean;
    /// <summary>사용자가 값을 바꿨음을 소스에 알린다(아직 확정은 아니다).</summary>
    procedure MarkModified;
    /// <summary>지금 편집 중인지.</summary>
    function  IsEditing: Boolean;
    /// <summary>
    ///   편집 중인 값을 레코드에 반영한다(포커스 이탈 시점 등).
    /// </summary>
    /// <exception cref="Exception">필드 검증에 실패하면 소스가 예외를 던진다 — 삼키지 않는다.</exception>
    procedure CommitRecord;

    /// <summary>이 바인딩이 속한 소스가 지원하는 기능.</summary>
    function  Capabilities: TDataCapabilities;

    /// <summary>값·위치 변화를 받을 관측자를 등록한다.</summary>
    /// <param name="AObserver">등록할 관측자. 같은 것을 두 번 넣어도 한 번만 불린다.</param>
    procedure AddObserver(const AObserver: IDataObserver);
    /// <summary>관측자를 뗀다. 없는 것을 떼도 무해하다.</summary>
    /// <param name="AObserver">뗄 관측자.</param>
    procedure RemoveObserver(const AObserver: IDataObserver);
  end;

  /// <summary>
  ///   십진수를 자릿수 그대로 받는 <see cref="IFieldBinding"/> 이 함께 구현하는 것. 없으면 <c>SetAsFloat</c> 로 쓰며,
  ///   그때는 유효 숫자 15자리까지만 남는다.
  /// </summary>
  IDecimalFieldBinding = interface
    ['{7D0A6B52-3E0F-4B1B-8C55-0E3B7A4C91D6}']
    /// <summary>십진수 값을 쓴다. 필드가 담지 못하는 수는 예외다.</summary>
    /// <param name="AValue">쓸 값.</param>
    procedure SetAsDecimal(const AValue: TDecimal);
  end;

  /// <summary>
  ///   필드의 값을 보이는 글이 아니라 수로 주는 <see cref="IDataCursor"/> 가 함께 구현하는 것. 없으면 그리드가 보이는 글을
  ///   수로 읽는다.
  /// </summary>
  IDecimalCursor = interface
    ['{5C1E8D94-7B23-4F6A-9A0D-61D2C7E3B805}']
    /// <summary>필드의 값이 십진수인지: 정수, 금액, 십진 필드. 실수 필드는 False.</summary>
    /// <param name="AField">0-based 필드 인덱스.</param>
    function IsDecimalField(AField: Integer): Boolean;
    /// <summary>필드의 값이 실수(<c>Double</c>, <c>Single</c>)인지.</summary>
    /// <param name="AField">0-based 필드 인덱스.</param>
    function IsRealField(AField: Integer): Boolean;
    /// <summary>필드의 값이 날짜(시각이 붙은 것 포함)인지. 시각만 든 필드는 False.</summary>
    /// <param name="AField">0-based 필드 인덱스.</param>
    function IsDateField(AField: Integer): Boolean;
    /// <summary>지정 행의 값. Null 이거나 읽을 수 없으면 False.</summary>
    /// <remarks>주의: <c>GetAsStringAt</c> 처럼 현재 레코드 위치를 바꿀 수 있다.</remarks>
    /// <param name="ARecNo">0-based 레코드 번호.</param>
    /// <param name="AField">0-based 필드 인덱스.</param>
    /// <param name="AValue">읽은 값.</param>
    function TryGetDecimalAt(ARecNo, AField: Integer; out AValue: TDecimal): Boolean;
    /// <summary>현재 레코드의 값. 편집 중인 값도 읽는다.</summary>
    /// <param name="AField">0-based 필드 인덱스.</param>
    /// <param name="AValue">읽은 값.</param>
    function TryGetDecimal(AField: Integer; out AValue: TDecimal): Boolean;
    /// <summary>실수나 날짜 필드의 지정 행의 값. Null 이거나 읽을 수 없으면 False.</summary>
    /// <remarks>주의: <c>GetAsStringAt</c> 처럼 현재 레코드 위치를 바꿀 수 있다.</remarks>
    /// <param name="ARecNo">0-based 레코드 번호.</param>
    /// <param name="AField">0-based 필드 인덱스.</param>
    /// <param name="AValue">읽은 값. 날짜는 <c>TDateTime</c> 의 수.</param>
    function TryGetRealAt(ARecNo, AField: Integer; out AValue: Double): Boolean;
    /// <summary>실수나 날짜 필드의 현재 레코드의 값. 편집 중인 값도 읽는다.</summary>
    /// <param name="AField">0-based 필드 인덱스.</param>
    /// <param name="AValue">읽은 값. 날짜는 <c>TDateTime</c> 의 수.</param>
    function TryGetReal(AField: Integer; out AValue: Double): Boolean;
  end;

  /// <summary>
  ///   <b>레코드 집합</b>에 대한 커서 — 그리드처럼 여러 레코드를 다루는 컨트롤이 쓴다.
  /// </summary>
  /// <remarks>
  ///   주의: 값 접근에 <c>Variant</c> 와 <b>타입별 빠른 경로</b>를 함께 둔다. 그리드 스크롤은 값
  ///   접근이 수천 번이라 <c>Variant</c> 만 두면 문자열마다 할당이 생긴다(ColumnStore 전환에서
  ///   이미 겪은 비용). 범용 코드는 <c>GetValue</c>, 그리드는 타입별을 쓴다.
  /// </remarks>
  IDataCursor = interface
    ['{7A1B9F3E-2D64-4E8C-8B71-5C9E4A2D6F80}']
    { 메타데이터 }
    /// <summary>이 커서가 인덱스로 제공하는 필드 수.</summary>
    /// <remarks>주의: JSON 소스는 첫 레코드의 키로 필드를 정하므로 뒤 레코드에만 있는 키는 포함되지 않는다.</remarks>
    function  FieldCount: Integer;
    /// <summary>인덱스로 필드 메타데이터를 얻는다.</summary>
    /// <param name="AIndex">0-based 필드 인덱스.</param>
    function  FieldInfo(AIndex: Integer): TFieldInfo;
    /// <summary>이름으로 필드 인덱스를 찾는다(대소문자 무시). 없으면 -1.</summary>
    /// <param name="AName">찾을 필드명.</param>
    function  IndexOfField(const AName: string): Integer;

    { 커서 }
    /// <summary>레코드 수. <b>-1 이면 모름</b>(스트리밍 소스) — 호출측이 반드시 다뤄야 한다.</summary>
    function  RecordCount: Integer;
    /// <summary>현재 레코드 번호(0-based). 유효한 레코드가 없으면 -1.</summary>
    function  RecNo: Integer;
    /// <summary>지정 레코드로 이동한다. 범위를 벗어나면 무시한다.</summary>
    /// <param name="ARecNo">0-based 레코드 번호.</param>
    procedure MoveTo(ARecNo: Integer);

    { 값 — 현재 레코드 기준 }
    /// <summary>현재 레코드의 지정 필드가 NULL 이거나 필드가 없으면 True.</summary>
    /// <param name="AField">0-based 필드 인덱스.</param>
    function  IsNull(AField: Integer): Boolean;
    /// <summary>현재 레코드의 지정 필드를 화면에 표시할 문자열. 필드가 없으면 빈 문자열.</summary>
    /// <param name="AField">0-based 필드 인덱스.</param>
    function  GetAsString(AField: Integer): string;
    /// <summary>현재 레코드의 지정 필드를 64비트 정수로 읽는다. 필드가 없거나 NULL 이면 0.</summary>
    /// <param name="AField">0-based 필드 인덱스.</param>
    function  GetAsInteger(AField: Integer): Int64;
    /// <summary>현재 레코드의 지정 필드를 배정밀도 실수로 읽는다. 필드가 없거나 NULL 이면 0.</summary>
    /// <param name="AField">0-based 필드 인덱스.</param>
    function  GetAsFloat(AField: Integer): Double;
    /// <summary>범용 값 접근. 잦은 호출 경로에서는 타입별 메서드를 쓸 것.</summary>
    function  GetValue(AField: Integer): Variant;

    { 주의: 임의 행 접근 — 그리드 전용이다.

      그리드는 화면에 보이는 20~50행을 페인트마다 훑는다. MoveTo 로 한 행씩 옮기면
      데이터셋 어댑터가 매번 진짜 커서를 움직여(버퍼 재적재) 스크롤이 눈에 띄게 느려진다.
      행 번호를 함께 받으면 어댑터가 "필요할 때만" 움직이도록 스스로 최적화할 수 있고,
      배열형 소스(JSON)는 그냥 인덱싱한다.

      주의: 부작용: 이 호출은 현재 레코드 위치를 바꿀 수 있다(데이터셋 어댑터가 실제로
      움직이므로). 편집 중에 부르지 말 것. }

    /// <summary>지정 행·필드의 문자열 값. 범위를 벗어나면 빈 문자열.</summary>
    /// <param name="ARecNo">0-based 레코드 번호.</param>
    /// <param name="AField">0-based 필드 인덱스.</param>
    function  GetAsStringAt(ARecNo, AField: Integer): string;
    /// <summary>지정 행·필드가 NULL 인지. 범위를 벗어나면 True.</summary>
    /// <param name="ARecNo">0-based 레코드 번호.</param>
    /// <param name="AField">0-based 필드 인덱스.</param>
    function  IsNullAt(ARecNo, AField: Integer): Boolean;

    /// <summary>
    ///   지금 미확정 편집이 있는지.
    /// </summary>
    /// <remarks>
    ///   그리기 경로가 <b>현재 행은 라이브 값에서 읽어야 하는지</b>(편집 중인 사용자 입력이
    ///   아직 레코드에 없다) 판단하는 데 쓴다. 다른 행으로 옮겨도 되는지는 묻지 않아도 된다 —
    ///   위험한 이동은 <see cref="GetAsStringAt"/> 이 소스별로 알아서 거부한다.
    /// </remarks>
    /// <returns>소스의 현재 편집 상태.</returns>
    function  State: TDataState;

    /// <summary>
    ///   임의 행 접근이 이어질 구간의 시작을 알린다. <see cref="EndScan"/> 과 반드시 짝을 이룬다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>그리드의 페인트 진입/이탈에 건다</b> — 셀마다 걸면 의미가 없다. 소스가 할 일은
    ///   두 가지다: 훑는 동안 <b>다른 컨트롤이 스캔 커서를 따라다니지 않게 막고</b>(데이터셋의
    ///   <c>DisableControls</c>), 훑기 전 위치를 기억했다가 <see cref="EndScan"/> 에서
    ///   <b>되돌린다</b>(안 하면 마지막으로 그린 행이 "현재 레코드"가 된다).
    ///
    ///   <para>배열형 소스(JSON)에는 할 일이 없다 — <b>무동작인 것이 정상</b>이고, 그것이
    ///   추상화가 제대로 잡혔다는 신호다.</para>
    ///
    ///   <para>중첩 호출은 카운트로 다룬다 — 안쪽 <c>EndScan</c> 이 바깥 스캔을 끝내지 않는다.</para>
    /// </remarks>
    procedure BeginScan;
    /// <summary>스캔 구간을 끝낸다. 짝이 맞지 않는 호출은 무시한다.</summary>
    procedure EndScan;

    /// <summary>
    ///   지정 행·필드에 대한 <b>쓰기용</b> 바인딩을 만든다.
    /// </summary>
    /// <remarks>
    ///   주의: 읽기는 <see cref="GetAsStringAt"/>(할당 없음), 쓰기는 이쪽 — 경로를 하나씩 둔다.
    ///   쓰기를 커서에 직접 넣지 않는 이유는 "값을 쓴다"는 의미론이 두 곳에 생기기 때문이다.
    ///   여기서는 <see cref="IFieldBinding"/> 의 <b>이미 검증된 편집 의미론</b>(편집 시작·
    ///   능력 확인·커밋)을 그대로 쓴다. 셀마다 객체가 생기지만 <b>쓰기는 뜨거운 경로가 아니다</b>
    ///   — 읽기는 스크롤 한 번에 수천 번, 쓰기는 사용자가 셀 편집을 확정할 때 한 번이다.
    ///
    ///   <para>주의: <b>반환된 바인딩을 캐시해 대상만 갈아 끼우지 말 것.</b> 호출자가 들고 있던
    ///   참조가 조용히 다른 셀을 가리키게 된다. 매번 새로 만든다.</para>
    /// </remarks>
    /// <param name="ARecNo">0-based 레코드 번호.</param>
    /// <param name="AField">0-based 필드 인덱스.</param>
    /// <returns>필드 바인딩. 범위를 벗어나도 객체는 만들어지고 <c>IsBound</c> 가 False 다.</returns>
    function  BindFieldAt(ARecNo, AField: Integer): IFieldBinding;

    /// <summary>이 소스가 지원하는 기능.</summary>
    function  Capabilities: TDataCapabilities;
  end;

  /// <summary>
  ///   <c>TNotifyEvent</c> 를 <see cref="IDataObserver"/> 로 감싸는 어댑터.
  /// </summary>
  /// <remarks>
  ///   managed record 는 인터페이스를 구현할 수 없어서, 링크가 관측자로 등록되려면
  ///   이런 작은 객체가 필요하다. 핸들러는 메서드 포인터라 대상 객체의 참조 카운트를
  ///   올리지 않는다 — 순환 참조가 생기지 않는다.
  /// </remarks>
  TNotifyObserver = class(TInterfacedObject, IDataObserver)
  private
    FSender: TObject;
    FHandler: TNotifyEvent;
  public
    /// <summary>어댑터를 만든다.</summary>
    /// <param name="ASender">핸들러에 넘길 Sender.</param>
    /// <param name="AHandler">통지를 받을 핸들러.</param>
    constructor Create(ASender: TObject; AHandler: TNotifyEvent);
    /// <summary>변경 통지를 받으면 생성 시 지정한 Sender 로 핸들러를 호출한다. 핸들러가 없으면 아무 동작도 하지 않는다.</summary>
    procedure BindingDataChanged;
  end;

implementation

{$REGION 'TNotifyObserver'}

constructor TNotifyObserver.Create(ASender: TObject; AHandler: TNotifyEvent);
begin
  inherited Create;

  FSender := ASender;
  FHandler := AHandler;
end;

procedure TNotifyObserver.BindingDataChanged;
begin
  if Assigned(FHandler) then
  begin
    FHandler(FSender);
  end;
end;

{$ENDREGION}

end.
