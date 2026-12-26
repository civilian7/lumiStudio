unit System.ArrayUtils;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  System.Rtti,
  System.TypInfo;
{$ENDREGION}

resourcestring
  SSpanCreateRangeExceeded = 'TSpan.Create 범위 초과: start=%d len=%d arr=%d';
  SSpanIndexOutOfRange = 'TSpan 인덱스 범위 초과: %d (len=%d)';
  SSpanSliceRangeExceeded = 'TSpan.Slice 범위 초과: start=%d len=%d span=%d';

type
  /// <summary>
  ///   TSpan 범위/인덱스 오류.
  /// </summary>
  ESpanError = class(Exception);

  /// <summary>
  ///   TArray&lt;T&gt; 위의 무복사 슬라이스 뷰(ArraySegment 패턴).
  ///     backing TArray 참조 + 시작 + 길이를 보유 — backing refcount 로 생존 보장.
  ///     슬라이스끼리 backing 을 공유하므로 원소 쓰기는 backing 에 직접 반영됨.
  /// </summary>
  TSpan<T> = record
  private
    FArray: TArray<T>;
    FLength: Integer;
    FStart: Integer;

    function  GetItem(AIndex: Integer): T;
    procedure SetItem(AIndex: Integer; const AValue: T);
  public
    /// <summary>
    ///   배열 전체를 가리키는 스팬(무복사 — 참조 공유).
    /// </summary>
    class function Create(const AArray: TArray<T>): TSpan<T>; overload; static;
    /// <summary>
    ///   [AStart, AStart+ALength) 구간 스팬.
    /// </summary>
    class function Create(const AArray: TArray<T>; AStart, ALength: Integer): TSpan<T>; overload; static;

    /// <summary>스팬에 원소가 없으면 True.</summary>
    function IsEmpty: Boolean;
    /// <summary>
    ///   AStart 부터 끝까지의 하위 스팬(backing 공유).
    /// </summary>
    function Slice(AStart: Integer): TSpan<T>; overload;
    /// <summary>
    ///   [AStart, AStart+ALength) 하위 스팬.
    /// </summary>
    function Slice(AStart, ALength: Integer): TSpan<T>; overload;
    /// <summary>
    ///   스팬 구간을 새 배열로 복사.
    /// </summary>
    function ToArray: TArray<T>;

    /// <summary>스팬의 0 기준 인덱스로 원본 배열의 원소를 읽거나 씀. 범위를 벗어나면 ESpanError.</summary>
    property Items[AIndex: Integer]: T read GetItem write SetItem; default;
    /// <summary>스팬이 가리키는 구간의 원소 개수.</summary>
    property Length: Integer read FLength;
  end;

  /// <summary>
  ///   동적 배열(TArray&lt;T&gt;) 및 open array 용 범용 헬퍼.
  ///   RTL 의 System.Generics.Collections.TArray(Sort/BinarySearch/Copy) 를 확장하여
  ///   Insert/Remove/Concat/Union/Uniq/Intersection/IndexOf 와
  ///   함수형 연산(Map/Filter/Reduce/ForEach/Find/Count/Any/All/Take/Skip) 을 제공함.
  ///   추가로 무복사 뷰(<c>TSpan&lt;T&gt;</c>) 생성을 위한 <c>Slice</c> 클래스 메서드 제공.
  /// </summary>
  TArrayUtils<T> = class
  public type
    IArrayComparer = IComparer<T>;

    // reference to function(const Left, Right: T): Integer
    TArrayComparison = TComparison<T>;

    // TDelegatedComparer<T> = class(TComparer<T>)
    TArrayComparer = TDelegatedComparer<T>;
  public
    /// <summary>AArray 끝에 AItem 하나를 추가.</summary>
    class procedure Append(var AArray: TArray<T>; const AItem: T); overload; static;
    /// <summary>AItems 의 원소를 순서대로 AArray 끝에 추가.</summary>
    class procedure Append(var AArray: TArray<T>; const AItems: array of T); overload; static;
    /// <summary>AIndex 부터 ACount 개의 정렬 구간을 AComparer 로 이진 검색하여 AItem 의 존재 여부를 반환.</summary>
    /// <param name="AFoundIndex">일치한 원소의 인덱스. 없으면 삽입 위치.</param>
    /// <remarks>주의: 구간이 AComparer 순서로 정렬되어 있지 않으면 검색 결과가 틀릴 수 있음.</remarks>
    class function  BinarySearch(const AArray: array of T; const AItem: T; out AFoundIndex: Integer; const AComparer: IArrayComparer; AIndex, ACount: Integer): Boolean; overload; static;
    /// <summary>AComparer 로 정렬된 배열 전체를 이진 검색하여 AItem 의 존재 여부를 반환.</summary>
    /// <param name="AFoundIndex">일치한 원소의 인덱스. 없으면 삽입 위치.</param>
    /// <remarks>주의: 배열이 AComparer 순서로 정렬되어 있지 않으면 검색 결과가 틀릴 수 있음.</remarks>
    class function  BinarySearch(const AArray: array of T; const AItem: T; out AFoundIndex: Integer; const AComparer: IArrayComparer): Boolean; overload; static;
    /// <summary>기본 비교자로 정렬된 배열 전체를 이진 검색하여 AItem 의 존재 여부를 반환.</summary>
    /// <param name="AFoundIndex">일치한 원소의 인덱스. 없으면 삽입 위치.</param>
    /// <remarks>주의: 배열이 기본 비교 순서로 정렬되어 있지 않으면 검색 결과가 틀릴 수 있음.</remarks>
    class function  BinarySearch(const AArray: array of T; const AItem: T; out AFoundIndex: Integer): Boolean; overload; static;
    /// <summary>배열의 모든 원소를 새 배열로 복사하여 반환.</summary>
    class function  Clone(const AArray: array of T): TArray<T>; static;
    /// <summary>AFromIndex 부터 ACount 개를 AToIndex 부터 덮어쓰되 양쪽 배열에 남은 길이까지만 복사.</summary>
    /// <param name="ACount">복사할 원소 개수. 음수면 두 구간 중 짧은 쪽의 끝까지 복사.</param>
    class procedure Copy(const AFromValues: array of T; var AToValues: array of T; AFromIndex, AToIndex, ACount: Integer); overload; static;
    /// <summary>AArrOfArr 의 배열들을 주어진 순서대로 이어 붙인 새 배열을 반환.</summary>
    class function  Concat(const AArrOfArr: array of TArray<T>): TArray<T>; overload; static;
    /// <summary>AArray1 뒤에 AArray2 의 원소를 이어 붙인 새 배열을 반환.</summary>
    class function  Concat(const AArray1, AArray2: TArray<T>): TArray<T>; overload; static;
    /// <summary>배열을 순차 검색하여 AItem 과 비교 결과가 0 인 원소가 있으면 True. AComparison 이 nil 이면 기본 비교.</summary>
    class function  Contains(const AArray: array of T; const AItem: T; AComparison: TArrayComparison = nil): Boolean; static;
    /// <summary>두 배열의 처음부터 ACount 개를 기존 대상 배열에 덮어쓰되 짧은 배열 길이까지만 복사.</summary>
    /// <param name="ACount">복사할 원소 개수. 음수면 짧은 배열의 끝까지 복사.</param>
    class procedure Copy(const AFromValues: array of T; var AToValues: array of T; ACount: Integer); overload; static;
    /// <summary>AIndex 부터 최대 ACount 개를 새 배열로 복사. ACount 가 음수면 끝까지 복사하며 복사할 원소가 없으면 nil.</summary>
    class function  Copy(const AArray: array of T; AIndex, ACount: Integer): TArray<T>; overload; static;
    /// <summary>정렬 여부와 관계없이 AItem 과 비교 결과가 0 인 원소가 하나라도 있으면 True. AComparison 이 nil 이면 기본 비교.</summary>
    class function  Exists(const AArray: array of T; const AItem: T; AComparison: TArrayComparison = nil): Boolean; static;
    /// <summary>AIndex 부터 ACount 개의 정렬 구간을 이진 검색하여 AItem 의 인덱스를 반환, 없으면 -1.</summary>
    /// <remarks>주의: 검색 구간은 AComparison 순서로 정렬되어 있어야 함. nil 이면 기본 비교 순서를 사용.</remarks>
    class function  IndexOf(const AArray: array of T; const AItem: T; AComparison: TArrayComparison; AIndex, ACount: Integer): Integer; overload; static;
    /// <summary>AComparison 으로 정렬된 배열 전체를 이진 검색하여 AItem 의 인덱스를 반환, 없으면 -1.</summary>
    /// <remarks>주의: 배열은 검색에 사용하는 비교 순서로 정렬되어 있어야 함. AComparison 이 nil 이면 기본 비교 순서를 사용.</remarks>
    class function  IndexOf(const AArray: array of T; const AItem: T; AComparison: TArrayComparison): Integer; overload; static;
    /// <summary>기본 비교자로 정렬된 배열 전체를 이진 검색하여 AItem 의 인덱스를 반환, 없으면 -1.</summary>
    /// <remarks>주의: 배열이 기본 비교 순서로 정렬되어 있지 않으면 검색 결과가 틀릴 수 있음.</remarks>
    class function  IndexOf(const AArray: array of T; const AItem: T): Integer; overload; static;
    /// <summary>AIndex 부터 ACount 개를 순차 검색하여 처음 일치한 인덱스를 반환, 없으면 -1. AComparison 이 nil 이면 기본 비교.</summary>
    /// <remarks>AIndex + ACount 는 배열 길이 이하여야 함.</remarks>
    class function  IndexOfNoSort(const AArray: array of T; const AItem: T; AComparison: TArrayComparison; AIndex, ACount: Integer): Integer; overload; static;
    /// <summary>배열 전체를 AComparison 으로 순차 검색하여 처음 일치한 인덱스를 반환, 없으면 -1. nil 이면 기본 비교.</summary>
    class function  IndexOfNoSort(const AArray: array of T; const AItem: T; AComparison: TArrayComparison): Integer; overload; static;
    /// <summary>기본 비교자로 배열 전체를 순차 검색하여 AItem 과 처음 일치한 인덱스를 반환, 없으면 -1.</summary>
    class function  IndexOfNoSort(const AArray: array of T; const AItem: T): Integer; overload; static;
    /// <summary>AIndex 에 AItem 을 삽입하고 뒤 원소를 한 칸씩 밂. AIndex 가 0..배열 길이 범위를 벗어나면 변경 없음.</summary>
    class procedure Insert(var AArray: TArray<T>; AIndex: Integer; const AItem: T); overload; static;
    /// <summary>AIndex 에 AItems 를 순서대로 삽입하고 뒤 원소를 밂. AIndex 가 0..배열 길이 범위를 벗어나면 변경 없음.</summary>
    class procedure Insert(var AArray: TArray<T>; AIndex: Integer; const AItems: array of T); overload; static;
    /// <summary>AArray2 에도 있는 AArray1 원소를 순서와 중복을 유지하여 반환. AComparison 이 nil 이면 기본 비교.</summary>
    class function  Intersection(const AArray1, AArray2: array of T; AComparison: TArrayComparison = nil): TArray<T>; static;
    /// <summary>두 배열의 길이가 같고 각 위치의 비교 결과가 모두 0 이면 True. AComparison 이 nil 이면 기본 비교.</summary>
    class function  IsEqual(const AArray1, AArray2: array of T; AComparison: TArrayComparison): Boolean; overload; static;
    /// <summary>두 배열의 길이가 같고 같은 위치의 원소가 기본 비교자로 모두 같으면 True.</summary>
    class function  IsEqual(const AArray1, AArray2: array of T): Boolean; overload; static;
    /// <summary>한 배열 안에서 AFromIndex 부터 최대 ACount 개를 AToIndex 위치부터 덮어씀. 두 구간이 겹쳐도 원래 값을 복사.</summary>
    /// <param name="ACount">복사할 원소 개수. 음수면 두 구간 중 짧은 쪽의 끝까지 복사.</param>
    /// <remarks>주의: 복사 후 원본 구간을 따로 비우지 않음.</remarks>
    class procedure Move(var AArray: array of T; AFromIndex, AToIndex, ACount: Integer); static;
    /// <summary>AIndex 부터 최대 ACount 개를 삭제하고 뒤 원소를 당김. 범위를 벗어난 AIndex 또는 0 이하의 ACount 는 무시.</summary>
    class procedure Remove(var AArray: TArray<T>; AIndex, ACount: Integer); overload; static;
    /// <summary>AIndex 의 원소 하나를 삭제하고 뒤 원소를 당김. 범위를 벗어난 AIndex 는 무시.</summary>
    class procedure Remove(var AArray: TArray<T>; AIndex: Integer); overload; static;
    /// <summary>기본 비교자로 AItem 과 같다고 판정되는 원소를 모두 삭제.</summary>
    class procedure RemoveItem(var AArray: TArray<T>; const AItem: T); overload; static;
    /// <summary>기본 비교자로 AItems 의 어느 원소와든 같다고 판정되는 원소를 모두 삭제.</summary>
    class procedure RemoveItem(var AArray: TArray<T>; const AItems: array of T); overload; static;
    /// <summary>AIndex 부터 ACount 개를 AComparer 순서로 제자리 정렬. nil 이면 기본 비교.</summary>
    class procedure Sort(var AArray: array of T; const AComparer: IArrayComparer; AIndex, ACount: Integer); overload; static;
    /// <summary>배열 전체를 AComparer 순서로 제자리 정렬. nil 이면 기본 비교.</summary>
    class procedure Sort(var AArray: array of T; const AComparer: IArrayComparer); overload; static;
    /// <summary>AIndex 부터 ACount 개를 AComparison 순서로 제자리 정렬. nil 이면 기본 비교.</summary>
    class procedure Sort(var AArray: array of T; const AComparison: TArrayComparison; AIndex, ACount: Integer); overload; static;
    /// <summary>배열 전체를 AComparison 순서로 제자리 정렬. nil 이면 기본 비교.</summary>
    class procedure Sort(var AArray: array of T; const AComparison: TArrayComparison); overload; static;
    /// <summary>배열 전체를 기본 비교 순서로 제자리 정렬.</summary>
    class procedure Sort(var AArray: array of T); overload; static;
    /// <summary>배열의 원소를 제자리에서 균등 무작위로 섞음(Fisher-Yates).</summary>
    class procedure SortRandom(var AArray: array of T); static;
    /// <summary>AArray1 을 중복까지 그대로 복사한 뒤, 결과에 없는 AArray2 원소를 순서대로 추가. AComparison 이 nil 이면 기본 비교.</summary>
    class function  Union(const AArray1, AArray2: array of T; AComparison: TArrayComparison = nil): TArray<T>; static;
    /// <summary>서로 같은 원소 중 처음 나온 것만 원래 순서대로 반환. AComparison 이 nil 이면 기본 비교.</summary>
    class function  Uniq(const AArray: array of T; AComparison: TArrayComparison = nil): TArray<T>; static;

    {$REGION '함수형 연산'}
    /// <summary>
    ///   각 요소에 AFunc 를 적용한 결과 배열을 반환
    /// </summary>
    class function Map<R>(const AArray: array of T; const AFunc: TFunc<T, R>): TArray<R>; static;
    /// <summary>
    ///   APredicate 를 만족하는 요소만 반환
    /// </summary>
    class function Filter(const AArray: array of T; const APredicate: TPredicate<T>): TArray<T>; static;
    /// <summary>
    ///   AInitial 부터 시작하여 각 요소로 누적값을 계산
    /// </summary>
    class function Reduce<R>(const AArray: array of T; const AFunc: TFunc<R, T, R>; const AInitial: R): R; static;
    /// <summary>
    ///   각 요소에 AProc 를 실행
    /// </summary>
    class procedure ForEach(const AArray: array of T; const AProc: TProc<T>); static;
    /// <summary>
    ///   역순 배열을 반환
    /// </summary>
    class function Reverse(const AArray: array of T): TArray<T>; static;
    /// <summary>
    ///   APredicate 를 만족하는 첫 요소의 인덱스, 없으면 -1
    /// </summary>
    class function IndexWhere(const AArray: array of T; const APredicate: TPredicate<T>): Integer; static;
    /// <summary>
    ///   APredicate 를 만족하는 첫 요소를 AItem 으로 반환, 존재 여부를 반환
    /// </summary>
    class function Find(const AArray: array of T; const APredicate: TPredicate<T>; out AItem: T): Boolean; static;
    /// <summary>
    ///   APredicate 를 만족하는 요소 개수
    /// </summary>
    class function Count(const AArray: array of T; const APredicate: TPredicate<T>): Integer; static;
    /// <summary>
    ///   하나라도 APredicate 를 만족하면 True
    /// </summary>
    class function Any(const AArray: array of T; const APredicate: TPredicate<T>): Boolean; static;
    /// <summary>
    ///   모든 요소가 APredicate 를 만족하면 True
    /// </summary>
    class function All(const AArray: array of T; const APredicate: TPredicate<T>): Boolean; static;
    /// <summary>
    ///   앞에서 ACount 개를 반환
    /// </summary>
    class function Take(const AArray: array of T; ACount: Integer): TArray<T>; static;
    /// <summary>
    ///   앞에서 ACount 개를 건너뛴 나머지를 반환
    /// </summary>
    class function Skip(const AArray: array of T; ACount: Integer): TArray<T>; static;
    /// <summary>
    ///   술어를 만족하는 동안 앞에서부터 취함(첫 미만족에서 종료).
    /// </summary>
    class function TakeWhile(const AArray: array of T; const APredicate: TPredicate<T>): TArray<T>; static;
    /// <summary>
    ///   술어를 만족하는 동안 앞에서부터 건너뛰고 나머지 반환.
    /// </summary>
    class function SkipWhile(const AArray: array of T; const APredicate: TPredicate<T>): TArray<T>; static;
    {$ENDREGION}

    {$REGION '강화 v2 — 셔플/해시집합/분할/조합/키기반/안정정렬/표본/생성'}
    /// <summary>
    ///   균등 무작위 셔플(Fisher-Yates, System.Random 위임). SortRandom 의 편향 버그 없는 정공법.
    /// </summary>
    class procedure Shuffle(var AArray: array of T); static;
    /// <summary>
    ///   해시 기반 중복 제거(O(n), 기본 평등 비교자). Comparison 버전(<see cref="Uniq"/>)은 O(n²).
    /// </summary>
    class function UniqHashed(const AArray: array of T): TArray<T>; static;
    /// <summary>
    ///   해시 기반 합집합(O(n+m), 순서 보존: AArray1 먼저).
    /// </summary>
    class function UnionHashed(const AArray1, AArray2: array of T): TArray<T>; static;
    /// <summary>
    ///   해시 기반 교집합(O(n+m), 순서는 AArray1 기준).
    /// </summary>
    class function IntersectionHashed(const AArray1, AArray2: array of T): TArray<T>; static;

    /// <summary>
    ///   고정 크기 ASize 블록으로 분할. 마지막 블록은 나머지(ASize 미만 가능).
    /// </summary>
    class function Chunk(const AArray: array of T; ASize: Integer): TArray<TArray<T>>; static;
    /// <summary>
    ///   길이 ASize 슬라이딩 윈도우(연속 부분배열). 길이 부족 시 빈 결과.
    /// </summary>
    class function Window(const AArray: array of T; ASize: Integer): TArray<TArray<T>>; static;
    /// <summary>
    ///   술어로 두 그룹(매치/비매치) 분리. 반환: 매치 개수.
    /// </summary>
    class function Partition(const AArray: array of T; const APredicate: TPredicate<T>; out AMatch: TArray<T>; out ANonMatch: TArray<T>): Integer; static;
    /// <summary>
    ///   중첩 배열을 한 차원으로 평탄화.
    /// </summary>
    class function Flatten(const AArrays: array of TArray<T>): TArray<T>; static;

    /// <summary>
    ///   두 배열을 짝지어 AFunc(a,b) 로 결합(짧은 쪽 길이까지).
    /// </summary>
    class function Zip<U, R>(const A: array of T; const B: array of U; const AFunc: TFunc<T, U, R>): TArray<R>; static;
    /// <summary>
    ///   TPair&lt;T,U&gt; 배열을 두 배열로 분리.
    /// </summary>

    /// <summary>
    ///   키 함수로 그룹화. 결과 Dictionary 는 호출측 소유(Free 필요).
    /// </summary>
    class function GroupBy<K>(const AArray: array of T; const AKey: TFunc<T, K>): TDictionary<K, TArray<T>>; static;
    /// <summary>
    ///   키 투영 최소 항목. 빈 배열이면 False.
    /// </summary>
    class function MinBy<K>(const AArray: array of T; const AKey: TFunc<T, K>; out AItem: T): Boolean; static;
    /// <summary>
    ///   키 투영 최대 항목. 빈 배열이면 False.
    /// </summary>
    class function MaxBy<K>(const AArray: array of T; const AKey: TFunc<T, K>; out AItem: T): Boolean; static;
    /// <summary>
    ///   키 투영 정렬(비교자 작성 불요). ADescending=True 면 내림차순.
    /// </summary>
    class procedure SortBy<K>(var AArray: array of T; const AKey: TFunc<T, K>; ADescending: Boolean = False); static;

    /// <summary>
    ///   정렬 배열에서 AItem 의 하한 인덱스(AItem 이상이 처음 등장하는 위치). 비교자 미지정 시 기본.
    /// </summary>
    class function LowerBound(const AArray: array of T; const AItem: T; const AComparison: TArrayComparison = nil): Integer; static;
    /// <summary>
    ///   정렬 배열에서 AItem 의 상한 인덱스(AItem 초과가 처음 등장하는 위치).
    /// </summary>
    class function UpperBound(const AArray: array of T; const AItem: T; const AComparison: TArrayComparison = nil): Integer; static;

    /// <summary>
    ///   0..ACount-1 인덱스를 AFunc 로 매핑하여 ACount 원소 배열 생성.
    /// </summary>
    class function Tabulate(ACount: Integer; const AFunc: TFunc<Integer, T>): TArray<T>; static;
    /// <summary>
    ///   동일 값 AValue 로 채운 ACount 원소 배열 생성.
    /// </summary>
    class function Fill(ACount: Integer; const AValue: T): TArray<T>; static;
    /// <summary>
    ///   중복 없는 ACount 개 무작위 부분집합(균등). ACount &gt;= Length 면 전체 셔플본.
    /// </summary>
    class function Sample(const AArray: array of T; ACount: Integer): TArray<T>; static;

    /// <summary>
    ///   안정 정렬(merge sort, 동일 키 항목의 상대 순서 보존). 비교자 미지정 시 기본.
    /// </summary>
    class procedure SortStable(var AArray: array of T; const AComparison: TArrayComparison = nil); static;
    {$ENDREGION}

    {$REGION '슬라이스(무복사 뷰)'}
    /// <summary>
    ///   배열 전체에 대한 무복사 뷰.
    /// </summary>
    class function Slice(const AArray: TArray<T>): TSpan<T>; overload; static;
    /// <summary>
    ///   [AStart, AStart+ALength) 구간의 무복사 뷰.
    /// </summary>
    class function Slice(const AArray: TArray<T>; AStart, ALength: Integer): TSpan<T>; overload; static;
    {$ENDREGION}

    {$REGION '문자열 변환'}
    /// <summary>각 원소를 TValue.ToString 으로 변환하고 원소 사이에 ADelimiter 를 넣어 연결.</summary>
    class function Join(const AArray: array of T; const ADelimiter: string = ','): string; static;
    /// <summary>
    ///   문자열을 분할하여 AConverter 로 각 토큰을 T 로 변환
    /// </summary>
    class function Split(const S: string; const AConverter: TFunc<string, T>; const ADelimiter: string = ','): TArray<T>; static;
    {$ENDREGION}
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang,
  System.Random;
{$ENDREGION}

{ TArrayUtils<T> }

class procedure TArrayUtils<T>.Copy(const AFromValues: array of T; var AToValues: array of T; AFromIndex, AToIndex, ACount: Integer);
begin
  if (AFromIndex < 0) or (AToIndex < 0) or
     (AFromIndex > High(AFromValues)) or (AToIndex > High(AToValues)) or (ACount = 0) then
    Exit;

  if (ACount < 0) then
    ACount := Min(Length(AFromValues) - AFromIndex, Length(AToValues) - AToIndex)
  else
  begin
    if (Length(AFromValues) - AFromIndex < ACount) then
      ACount := Length(AFromValues) - AFromIndex;

    if (Length(AToValues) - AToIndex < ACount) then
      ACount := Length(AToValues) - AToIndex;
  end;

  if (ACount <= 0) then
    Exit;

  if IsManagedType(T) then
    System.CopyArray(Pointer(@AToValues[AToIndex]), Pointer(@AFromValues[AFromIndex]), TypeInfo(T), ACount)
  else
    System.Move(Pointer(@AFromValues[AFromIndex])^, Pointer(@AToValues[AToIndex])^, ACount * SizeOf(T));
end;

class function TArrayUtils<T>.Copy(const AArray: array of T; AIndex, ACount: Integer): TArray<T>;
begin
  if (ACount = 0) or (AIndex < 0) then
    Exit(nil);

  if (ACount < 0) then
    ACount := Length(AArray) - AIndex
  else
  begin
    if (Length(AArray) - AIndex < ACount) then
      ACount := Length(AArray) - AIndex;
  end;

  if (ACount <= 0) then
    Exit(nil);

  SetLength(Result, ACount);
  Copy(AArray, Result, AIndex, 0, ACount);
end;

class procedure TArrayUtils<T>.Copy(const AFromValues: array of T; var AToValues: array of T; ACount: Integer);
begin
  Copy(AFromValues, AToValues, 0, 0, ACount);
end;

class function TArrayUtils<T>.Clone(const AArray: array of T): TArray<T>;
begin
  Result := Copy(AArray, 0, Length(AArray));
end;

class function TArrayUtils<T>.Concat(const AArrOfArr: array of TArray<T>): TArray<T>;
begin
  var LLen := 0;
  for var I := 0 to High(AArrOfArr) do
    LLen := LLen + Length(AArrOfArr[I]);

  SetLength(Result, LLen);

  var LOut := 0;
  for var I := 0 to High(AArrOfArr) do
  begin
    LLen := Length(AArrOfArr[I]);
    if (LLen > 0) then
    begin
      Copy(AArrOfArr[I], Result, 0, LOut, LLen);
      Inc(LOut, LLen);
    end;
  end;
end;

class function TArrayUtils<T>.Concat(const AArray1, AArray2: TArray<T>): TArray<T>;
begin
  Result := Concat([AArray1, AArray2]);
end;

class function TArrayUtils<T>.Exists(const AArray: array of T; const AItem: T; AComparison: TArrayComparison): Boolean;
begin
  Result := (IndexOfNoSort(AArray, AItem, AComparison) >= 0);
end;

class function TArrayUtils<T>.Contains(const AArray: array of T; const AItem: T; AComparison: TArrayComparison): Boolean;
begin
  Result := Exists(AArray, AItem, AComparison);
end;

class procedure TArrayUtils<T>.Move(var AArray: array of T; AFromIndex, AToIndex, ACount: Integer);
begin
  if (AFromIndex = AToIndex) or (AFromIndex < 0) or (AToIndex < 0) or (AFromIndex > High(AArray)) or (AToIndex > High(AArray)) or (ACount = 0) then
    Exit;

  if (ACount < 0) then
    ACount := Min(Length(AArray) - AFromIndex, Length(AArray) - AToIndex)
  else
  begin
    if (ACount > Length(AArray) - AFromIndex) then
      ACount := Length(AArray) - AFromIndex;

    if (ACount > Length(AArray) - AToIndex) then
      ACount := Length(AArray) - AToIndex;
  end;

  if (ACount <= 0) then
    Exit;

  if (AFromIndex < AToIndex) then
  begin
    for var I := ACount - 1 downto 0 do
      AArray[AToIndex + I] := AArray[AFromIndex + I]
  end
  else
  begin
    for var I := 0 to ACount - 1 do
      AArray[AToIndex + I] := AArray[AFromIndex + I];
  end;
end;

class procedure TArrayUtils<T>.Insert(var AArray: TArray<T>; AIndex: Integer; const AItem: T);
begin
  if (AIndex > Length(AArray)) or (AIndex < 0) then
    Exit;

  SetLength(AArray, Length(AArray) + 1);
  Move(AArray, AIndex, AIndex + 1, Length(AArray) - AIndex);
  AArray[AIndex] := AItem;
end;

class procedure TArrayUtils<T>.Insert(var AArray: TArray<T>; AIndex: Integer; const AItems: array of T);
begin
  if (AIndex > Length(AArray)) or (AIndex < 0) then
  begin
    Exit;
  end;

  SetLength(AArray, Length(AArray) + Length(AItems));
  Move(AArray, AIndex, AIndex + Length(AItems), Length(AArray) - AIndex);
  for var I := Low(AItems) to High(AItems) do
    AArray[AIndex + I] := AItems[I];
end;

class function TArrayUtils<T>.Intersection(const AArray1, AArray2: array of T; AComparison: TArrayComparison): TArray<T>;
begin
  var I := 0;
  SetLength(Result, Length(AArray1));

  for var LItem in AArray1 do
  begin
    if Exists(AArray2, LItem, AComparison) then
    begin
      Result[I] := LItem;
      Inc(I);
    end;
  end;

  SetLength(Result, I);
end;

class procedure TArrayUtils<T>.Append(var AArray: TArray<T>; const AItem: T);
begin
  Insert(AArray, Length(AArray), AItem);
end;

class procedure TArrayUtils<T>.Append(var AArray: TArray<T>; const AItems: array of T);
begin
  Insert(AArray, Length(AArray), AItems);
end;

class function TArrayUtils<T>.BinarySearch(const AArray: array of T; const AItem: T; out AFoundIndex: Integer; const AComparer: IArrayComparer; AIndex,
  ACount: Integer): Boolean;
begin
  Result := TArray.BinarySearch<T>(AArray, AItem, AFoundIndex, AComparer, AIndex, ACount);
end;

class function TArrayUtils<T>.BinarySearch(const AArray: array of T; const AItem: T; out AFoundIndex: Integer; const AComparer: IArrayComparer): Boolean;
begin
  Result := BinarySearch(AArray, AItem, AFoundIndex, AComparer, 0, Length(AArray));
end;

class function TArrayUtils<T>.BinarySearch(const AArray: array of T; const AItem: T; out AFoundIndex: Integer): Boolean;
begin
  Result := BinarySearch(AArray, AItem, AFoundIndex, TArrayComparer.Default, 0, Length(AArray));
end;

class procedure TArrayUtils<T>.Remove(var AArray: TArray<T>; AIndex, ACount: Integer);
begin
  if (ACount <= 0) or (AIndex < 0) then
    Exit;

  var LSize := Length(AArray);
  if (AIndex >= LSize) then
    Exit;

  var LLeft := LSize - AIndex;
  if (ACount > LLeft) then
    ACount := LLeft;

  Move(AArray, AIndex + ACount, AIndex, Length(AArray) - (AIndex + ACount));
  SetLength(AArray, Length(AArray) - ACount);
end;

class procedure TArrayUtils<T>.Remove(var AArray: TArray<T>; AIndex: Integer);
begin
  Remove(AArray, AIndex, 1);
end;

class procedure TArrayUtils<T>.RemoveItem(var AArray: TArray<T>; const AItems: array of T);
begin
  for var LItem in AItems do
    RemoveItem(AArray, LItem);
end;

class procedure TArrayUtils<T>.RemoveItem(var AArray: TArray<T>; const AItem: T);
begin
  { 한 번 훑으며 남길 것만 앞으로 당긴다 — 찾고 지우기를 되풀이하면 같은 값이 많을 때 O(n^2) 이다. }
  var LComparer: IComparer<T> := TArrayComparer.Default;
  var LKeep := 0;
  for var I := 0 to High(AArray) do
  begin
    if LComparer.Compare(AArray[I], AItem) <> 0 then
    begin
      if LKeep <> I then
      begin
        AArray[LKeep] := AArray[I];
      end;

      Inc(LKeep);
    end;
  end;

  if LKeep <> Length(AArray) then
  begin
    SetLength(AArray, LKeep);
  end;
end;

class function TArrayUtils<T>.IndexOf(const AArray: array of T; const AItem: T;  AComparison: TArrayComparison; AIndex, ACount: Integer): Integer;
var
  LComparer: IComparer<T>;
begin
  Result := -1;

  // 시작과 개수를 함께 본다 — 개수만 보면 IndexOfNoSort([1,2,3], x, nil, 2, 3) 이 배열 끝 너머를 읽었다.
  if (AIndex < 0) or (ACount < 0) or (AIndex > Length(AArray) - ACount) then
    Exit;

  if Assigned(AComparison) then
    LComparer := TArrayComparer.Create(AComparison)
  else
    LComparer := TArrayComparer.Default;

  if not BinarySearch(AArray, AItem, Result, LComparer, AIndex, ACount) then
    Result := -1;
end;

class function TArrayUtils<T>.IndexOf(const AArray: array of T; const AItem: T; AComparison: TArrayComparison): Integer;
begin
  Result := IndexOf(AArray, AItem, AComparison, Low(AArray), Length(AArray));
end;

class function TArrayUtils<T>.IndexOf(const AArray: array of T; const AItem: T): Integer;
begin
  Result := IndexOf(AArray, AItem, nil);
end;

class function TArrayUtils<T>.IndexOfNoSort(const AArray: array of T; const AItem: T; AComparison: TArrayComparison; AIndex, ACount: Integer): Integer;
begin
  Result := -1;

  // 시작과 개수를 함께 본다 — 개수만 보면 IndexOfNoSort([1,2,3], x, nil, 2, 3) 이 배열 끝 너머를 읽었다.
  if (AIndex < 0) or (ACount < 0) or (AIndex > Length(AArray) - ACount) then
    Exit;

  var LComparer: IComparer<T>;

  if Assigned(AComparison) then
    LComparer := TArrayComparer.Create(AComparison)
  else
    LComparer := TArrayComparer.Default;

  for var I := AIndex to AIndex + ACount - 1 do
    if (LComparer.Compare(AArray[I], AItem) = 0) then
      Exit(I);
end;

class function TArrayUtils<T>.IndexOfNoSort(const AArray: array of T; const AItem: T; AComparison: TArrayComparison): Integer;
begin
  Result := IndexOfNoSort(AArray, AItem, AComparison, Low(AArray), Length(AArray));
end;

class function TArrayUtils<T>.IndexOfNoSort(const AArray: array of T; const AItem: T): Integer;
begin
  Result := IndexOfNoSort(AArray, AItem, nil);
end;

class function TArrayUtils<T>.IsEqual(const AArray1, AArray2: array of T; AComparison: TArrayComparison): Boolean;
begin
  if (Length(AArray1) <> Length(AArray2)) then
    Exit(False);

  var LComparer: IComparer<T>;
  if Assigned(AComparison) then
    LComparer := TArrayComparer.Create(AComparison)
  else
    LComparer := TArrayComparer.Default;

  for var I := Low(AArray1) to High(AArray1) do
    if (LComparer.Compare(AArray1[I], AArray2[I]) <> 0) then
      Exit(False);

  Result := True;
end;

class function TArrayUtils<T>.IsEqual(const AArray1, AArray2: array of T): Boolean;
begin
  Result := IsEqual(AArray1, AArray2, nil);
end;

class function TArrayUtils<T>.Join(const AArray: array of T; const ADelimiter: string): string;
begin
  var LSB := TStringBuilder.Create;
  try
    for var I := 0 to High(AArray) do
    begin
      if I > 0 then
        LSB.Append(ADelimiter);

      LSB.Append(TValue.From<T>(AArray[I]).ToString);
    end;

    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

class procedure TArrayUtils<T>.Sort(var AArray: array of T; const AComparer: IArrayComparer; AIndex, ACount: Integer);
begin
  var LComparer: IArrayComparer;

  if Assigned(AComparer) then
    LComparer := AComparer
  else
    LComparer := TArrayComparer.Default;

  TArray.Sort<T>(AArray, LComparer, AIndex, ACount);
end;

class procedure TArrayUtils<T>.Sort(var AArray: array of T; const AComparer: IArrayComparer);
begin
  Sort(AArray, AComparer, 0, Length(AArray));
end;

class procedure TArrayUtils<T>.Sort(var AArray: array of T);
begin
  Sort(AArray, TArrayComparer.Default, 0, Length(AArray));
end;

class procedure TArrayUtils<T>.Sort(var AArray: array of T; const AComparison: TArrayComparison; AIndex, ACount: Integer);
begin
  var LComparer: IArrayComparer;

  if Assigned(AComparison) then
    LComparer := TArrayComparer.Create(AComparison)
  else
    LComparer := TArrayComparer.Default;

  Sort(AArray, LComparer, AIndex, ACount);
end;

class procedure TArrayUtils<T>.Sort(var AArray: array of T; const AComparison: TArrayComparison);
begin
  Sort(AArray, AComparison, 0, Length(AArray));
end;

class procedure TArrayUtils<T>.SortRandom(var AArray: array of T);
begin
  { 무작위 비교자는 비균등 셔플 → Fisher-Yates 로 위임(균등). }
  Shuffle(AArray);
end;

class function TArrayUtils<T>.Split(const S: string; const AConverter: TFunc<string, T>; const ADelimiter: string): TArray<T>;
begin
  if not Assigned(AConverter) then
    Exit(nil);

  var LStrArray := S.Split([ADelimiter], TStringSplitOptions.ExcludeEmpty);
  SetLength(Result, Length(LStrArray));
  for var I := Low(LStrArray) to High(LStrArray) do
    Result[I] := AConverter(LStrArray[I]);
end;

class function TArrayUtils<T>.Union(const AArray1, AArray2: array of T; AComparison: TArrayComparison): TArray<T>;
begin
  var LLen1 := Length(AArray1);
  var LLen2 := Length(AArray2);
  SetLength(Result, LLen1 + LLen2);
  Copy(AArray1, Result, 0, 0, LLen1);

  var I := Length(AArray1);

  for var LItem in AArray2 do
  begin
    // 이미 채운 전체 구간(AArray1 복사분 + AArray2 고유분 = [0, I))과 비교해야
    // AArray2 내부 중복까지 제거된다(기존엔 LLen1 만 검사해 AArray2 내부 중복이 남았음).
    if (IndexOfNoSort(Result, LItem, AComparison, 0, I) < 0) then
    begin
      Result[I] := LItem;
      Inc(I);
    end;
  end;

  SetLength(Result, I);
end;

class function TArrayUtils<T>.Uniq(const AArray: array of T; AComparison: TArrayComparison): TArray<T>;
begin
  var I := 0;
  SetLength(Result, Length(AArray));

  for var LItem in AArray do
  begin
    if (IndexOfNoSort(Result, LItem, AComparison, 0, I) < 0) then
    begin
      Result[I] := LItem;
      Inc(I);
    end;
  end;

  SetLength(Result, I);
end;

class function TArrayUtils<T>.Map<R>(const AArray: array of T; const AFunc: TFunc<T, R>): TArray<R>;
begin
  SetLength(Result, Length(AArray));
  for var I := Low(AArray) to High(AArray) do
    Result[I] := AFunc(AArray[I]);
end;

class function TArrayUtils<T>.Filter(const AArray: array of T; const APredicate: TPredicate<T>): TArray<T>;
begin
  SetLength(Result, Length(AArray));

  var LCount := 0;
  for var I := Low(AArray) to High(AArray) do
  begin
    if APredicate(AArray[I]) then
    begin
      Result[LCount] := AArray[I];
      Inc(LCount);
    end;
  end;
  SetLength(Result, LCount);
end;

class function TArrayUtils<T>.Reduce<R>(const AArray: array of T; const AFunc: TFunc<R, T, R>; const AInitial: R): R;
begin
  Result := AInitial;
  for var LItem in AArray do
    Result := AFunc(Result, LItem);
end;

class procedure TArrayUtils<T>.ForEach(const AArray: array of T; const AProc: TProc<T>);
begin
  for var LItem in AArray do
    AProc(LItem);
end;

class function TArrayUtils<T>.Reverse(const AArray: array of T): TArray<T>;
begin
  var LHigh := High(AArray);
  SetLength(Result, Length(AArray));
  for var I := 0 to LHigh do
    Result[LHigh - I] := AArray[I];
end;

class function TArrayUtils<T>.IndexWhere(const AArray: array of T; const APredicate: TPredicate<T>): Integer;
begin
  for var I := Low(AArray) to High(AArray) do
    if APredicate(AArray[I]) then
      Exit(I);

  Result := -1;
end;

class function TArrayUtils<T>.Find(const AArray: array of T; const APredicate: TPredicate<T>; out AItem: T): Boolean;
begin
  var I := IndexWhere(AArray, APredicate);

  Result := (I >= 0);
  if Result then
    AItem := AArray[I]
  else
    AItem := Default(T);
end;

class function TArrayUtils<T>.Count(const AArray: array of T; const APredicate: TPredicate<T>): Integer;
begin
  Result := 0;
  for var LItem in AArray do
    if APredicate(LItem) then
      Inc(Result);
end;

class function TArrayUtils<T>.Any(const AArray: array of T; const APredicate: TPredicate<T>): Boolean;
begin
  Result := (IndexWhere(AArray, APredicate) >= 0);
end;

class function TArrayUtils<T>.All(const AArray: array of T; const APredicate: TPredicate<T>): Boolean;
begin
  for var LItem in AArray do
    if not APredicate(LItem) then
      Exit(False);

  Result := True;
end;

class function TArrayUtils<T>.Take(const AArray: array of T; ACount: Integer): TArray<T>;
begin
  if (ACount <= 0) then
    Exit(nil);

  if (ACount > Length(AArray)) then
    ACount := Length(AArray);

  Result := Copy(AArray, 0, ACount);
end;

class function TArrayUtils<T>.Skip(const AArray: array of T; ACount: Integer): TArray<T>;
begin
  if (ACount < 0) then
    ACount := 0;

  if (ACount >= Length(AArray)) then
    Exit(nil);

  Result := Copy(AArray, ACount, Length(AArray) - ACount);
end;

{ 섞기·표본·분할 등 추가 연산 }

class procedure TArrayUtils<T>.Shuffle(var AArray: array of T);
begin
  var LN := Length(AArray);
  if LN < 2 then
    Exit;

  var LR := TRandom.CreateAutoSeed;
  var J: Integer;
  var LTmp: T;

  for var I := LN - 1 downto 1 do
  begin
    J := LR.NextInt(I + 1); { 0..I }
    LTmp := AArray[I];
    AArray[I] := AArray[J];
    AArray[J] := LTmp;
  end;
end;

class function TArrayUtils<T>.UniqHashed(const AArray: array of T): TArray<T>;
begin
  var LSeen := TDictionary<T, Byte>.Create;
  try
    SetLength(Result, Length(AArray));

    var LCount := 0;
    for var LItem in AArray do
    begin
      if not LSeen.ContainsKey(LItem) then
      begin
        LSeen.Add(LItem, 0);
        Result[LCount] := LItem;
        Inc(LCount);
      end;
    end;
    SetLength(Result, LCount);
  finally
    LSeen.Free;
  end;
end;

class function TArrayUtils<T>.UnionHashed(const AArray1, AArray2: array of T): TArray<T>;
begin
  var LSeen := TDictionary<T, Byte>.Create;
  try
    SetLength(Result, Length(AArray1) + Length(AArray2));
    var LCount := 0;
    for var LItem in AArray1 do
      if not LSeen.ContainsKey(LItem) then
      begin
        LSeen.Add(LItem, 0);
        Result[LCount] := LItem;
        Inc(LCount);
      end;

    for var LItem in AArray2 do
      if not LSeen.ContainsKey(LItem) then
      begin
        LSeen.Add(LItem, 0);
        Result[LCount] := LItem;
        Inc(LCount);
      end;

    SetLength(Result, LCount);
  finally
    LSeen.Free;
  end;
end;

class function TArrayUtils<T>.IntersectionHashed(const AArray1, AArray2: array of T): TArray<T>;
begin
  var LSet := TDictionary<T, Byte>.Create;
  var LResultSeen := TDictionary<T, Byte>.Create;
  try
    for var LItem in AArray2 do
      if not LSet.ContainsKey(LItem) then
        LSet.Add(LItem, 0);

    SetLength(Result, Length(AArray1));

    var LCount := 0;
    for var LItem in AArray1 do
      if LSet.ContainsKey(LItem) and not LResultSeen.ContainsKey(LItem) then
      begin
        LResultSeen.Add(LItem, 0);
        Result[LCount] := LItem;
        Inc(LCount);
      end;

    SetLength(Result, LCount);
  finally
    LSet.Free;
    LResultSeen.Free;
  end;
end;

class function TArrayUtils<T>.Chunk(const AArray: array of T; ASize: Integer): TArray<TArray<T>>;
begin
  if ASize <= 0 then
    Exit(nil);

  var LN := Length(AArray);
  var LFull := LN div ASize;
  var LRem := LN mod ASize;

  if LRem > 0 then
    SetLength(Result, LFull + 1)
  else
    SetLength(Result, LFull);

  for var I := 0 to LFull - 1 do
  begin
    SetLength(Result[I], ASize);
    for var J := 0 to ASize - 1 do
      Result[I][J] := AArray[I * ASize + J];
  end;

  if LRem > 0 then
  begin
    SetLength(Result[LFull], LRem);
    for var J := 0 to LRem - 1 do
      Result[LFull][J] := AArray[LFull * ASize + J];
  end;
end;

class function TArrayUtils<T>.Window(const AArray: array of T; ASize: Integer): TArray<TArray<T>>;
begin
  if ASize <= 0 then
    Exit(nil);

  var LN := Length(AArray);
  if LN < ASize then
    Exit(nil);

  var LCount := LN - ASize + 1;
  SetLength(Result, LCount);
  for var I := 0 to LCount - 1 do
  begin
    SetLength(Result[I], ASize);
    for var J := 0 to ASize - 1 do
      Result[I][J] := AArray[I + J];
  end;
end;

class function TArrayUtils<T>.Partition(const AArray: array of T; const APredicate: TPredicate<T>; out AMatch: TArray<T>; out ANonMatch: TArray<T>): Integer;
begin
  SetLength(AMatch, Length(AArray));
  SetLength(ANonMatch, Length(AArray));

  var LM := 0;
  var LN := 0;

  for var LItem in AArray do
  begin
    if APredicate(LItem) then
    begin
      AMatch[LM] := LItem;
      Inc(LM);
    end
    else
    begin
      ANonMatch[LN] := LItem;
      Inc(LN);
    end;
  end;

  SetLength(AMatch, LM);
  SetLength(ANonMatch, LN);

  Result := LM;
end;

class function TArrayUtils<T>.Flatten(const AArrays: array of TArray<T>): TArray<T>;
begin
  var LTotal := 0;
  for var I := 0 to High(AArrays) do
    Inc(LTotal, Length(AArrays[I]));

  SetLength(Result, LTotal);

  var LIdx := 0;
  for var I := 0 to High(AArrays) do
    for var J := 0 to High(AArrays[I]) do
    begin
      Result[LIdx] := AArrays[I][J];
      Inc(LIdx);
    end;
end;

class function TArrayUtils<T>.Zip<U, R>(const A: array of T; const B: array of U; const AFunc: TFunc<T, U, R>): TArray<R>;
begin
  var LN := Length(B);
  if Length(A) < Length(B) then
    LN := Length(A);

  SetLength(Result, LN);
  for var I := 0 to LN - 1 do
    Result[I] := AFunc(A[I], B[I]);
end;


class function TArrayUtils<T>.GroupBy<K>(const AArray: array of T; const AKey: TFunc<T, K>): TDictionary<K, TArray<T>>;
var
  LK: K;
  LList: TList<T>;
begin
  var LMap := TObjectDictionary<K, TList<T>>.Create([doOwnsValues]);
  try
    for var LItem in AArray do
    begin
      LK := AKey(LItem);
      if not LMap.TryGetValue(LK, LList) then
      begin
        LList := TList<T>.Create;
        LMap.Add(LK, LList);
      end;

      LList.Add(LItem);
    end;

    Result := TDictionary<K, TArray<T>>.Create;
    for var LPair in LMap do
      Result.Add(LPair.Key, LPair.Value.ToArray);
  finally
    LMap.Free;
  end;
end;

class function TArrayUtils<T>.MinBy<K>(const AArray: array of T; const AKey: TFunc<T, K>; out AItem: T): Boolean;
var
  LC: IComparer<K>;
  LBestKey, LCurKey: K;
begin
  if Length(AArray) = 0 then
    Exit(False);

  LC := TComparer<K>.Default;
  AItem := AArray[0];
  LBestKey := AKey(AItem);
  for var I := 1 to High(AArray) do
  begin
    LCurKey := AKey(AArray[I]);
    if LC.Compare(LCurKey, LBestKey) < 0 then
    begin
      AItem := AArray[I];
      LBestKey := LCurKey;
    end;
  end;

  Result := True;
end;

class function TArrayUtils<T>.MaxBy<K>(const AArray: array of T; const AKey: TFunc<T, K>; out AItem: T): Boolean;
var
  LC: IComparer<K>;
  LBestKey, LCurKey: K;
begin
  if Length(AArray) = 0 then
    Exit(False);

  LC := TComparer<K>.Default;
  AItem := AArray[0];
  LBestKey := AKey(AItem);
  for var I := 1 to High(AArray) do
  begin
    LCurKey := AKey(AArray[I]);
    if LC.Compare(LCurKey, LBestKey) > 0 then
    begin
      AItem := AArray[I];
      LBestKey := LCurKey;
    end;
  end;

  Result := True;
end;

class procedure TArrayUtils<T>.SortBy<K>(var AArray: array of T; const AKey: TFunc<T, K>; ADescending: Boolean);
var
  LC: IComparer<K>;
  LDesc: Boolean;
  LKey: TFunc<T, K>;
begin
  LC := TComparer<K>.Default;
  LDesc := ADescending;
  LKey := AKey;

  Sort(AArray,
    function(const ALeft, ARight: T): Integer
    begin
      Result := LC.Compare(LKey(ALeft), LKey(ARight));
      if LDesc then
        Result := -Result;
    end
  );
end;

class function TArrayUtils<T>.TakeWhile(const AArray: array of T; const APredicate: TPredicate<T>): TArray<T>;
begin
  var LN := 0;
  for var I := 0 to High(AArray) do
  begin
    if not APredicate(AArray[I]) then
      Break;

    Inc(LN);
  end;

  SetLength(Result, LN);
  for var I := 0 to LN - 1 do
    Result[I] := AArray[I];
end;

class function TArrayUtils<T>.SkipWhile(const AArray: array of T; const APredicate: TPredicate<T>): TArray<T>;
begin
  var LStart := 0;
  for var I := 0 to High(AArray) do
  begin
    if not APredicate(AArray[I]) then
      Break;

    Inc(LStart);
  end;

  var LN := Length(AArray) - LStart;
  SetLength(Result, LN);
  for var I := 0 to LN - 1 do
    Result[I] := AArray[LStart + I];
end;

class function TArrayUtils<T>.LowerBound(const AArray: array of T; const AItem: T; const AComparison: TArrayComparison): Integer;
var
  LC: TArrayComparison;
  LCm: IComparer<T>;
  LLo, LHi, LMid: Integer;
begin
  LC := AComparison;
  if not Assigned(LC) then
  begin
    LCm := TComparer<T>.Default;
    LC := function(const L, R: T): Integer begin Result := LCm.Compare(L, R); end;
  end;

  LLo := 0;
  LHi := Length(AArray);
  while LLo < LHi do
  begin
    LMid := (LLo + LHi) shr 1;
    if LC(AArray[LMid], AItem) < 0 then
      LLo := LMid + 1
    else
      LHi := LMid;
  end;
  Result := LLo;
end;

class function TArrayUtils<T>.UpperBound(const AArray: array of T; const AItem: T; const AComparison: TArrayComparison): Integer;
var
  LC: TArrayComparison;
  LCm: IComparer<T>;
  LLo, LHi, LMid: Integer;
begin
  LC := AComparison;
  if not Assigned(LC) then
  begin
    LCm := TComparer<T>.Default;
    LC := function(const L, R: T): Integer
          begin
            Result := LCm.Compare(L, R);
          end;
  end;

  LLo := 0;
  LHi := Length(AArray);
  while LLo < LHi do
  begin
    LMid := (LLo + LHi) shr 1;
    if LC(AArray[LMid], AItem) <= 0 then
      LLo := LMid + 1
    else
      LHi := LMid;
  end;

  Result := LLo;
end;

class function TArrayUtils<T>.Tabulate(ACount: Integer; const AFunc: TFunc<Integer, T>): TArray<T>;
begin
  if ACount <= 0 then
    Exit(nil);

  SetLength(Result, ACount);
  for var I := 0 to ACount - 1 do
    Result[I] := AFunc(I);
end;

class function TArrayUtils<T>.Fill(ACount: Integer; const AValue: T): TArray<T>;
begin
  if ACount <= 0 then
    Exit(nil);

  SetLength(Result, ACount);
  for var I := 0 to ACount - 1 do
    Result[I] := AValue;
end;

class function TArrayUtils<T>.Sample(const AArray: array of T; ACount: Integer): TArray<T>;
var
  LCopy: TArray<T>;
  LTmp: T;
begin
  var LN := Length(AArray);
  if (ACount <= 0) or (LN = 0) then
    Exit(nil);

  if ACount > LN then
    ACount := LN;

  SetLength(LCopy, LN);
  for var I := 0 to LN - 1 do
    LCopy[I] := AArray[I];

  var LR := TRandom.CreateAutoSeed;
  { 부분 Fisher-Yates — 앞쪽 ACount 슬롯만 셔플 }
  for var I := 0 to ACount - 1 do
  begin
    var J := I + LR.NextInt(LN - I); { I..LN-1 }
    LTmp := LCopy[I];
    LCopy[I] := LCopy[J];
    LCopy[J] := LTmp;
  end;

  SetLength(Result, ACount);
  for var I := 0 to ACount - 1 do
    Result[I] := LCopy[I];
end;

class procedure TArrayUtils<T>.SortStable(var AArray: array of T; const AComparison: TArrayComparison);
var
  LC: TArrayComparison;
  LCm: IComparer<T>;
  LTemp: TArray<T>;
  LN, LWidth, LI, LL, LM, LR_, P, Q, K: Integer;
begin
  LN := Length(AArray);
  if LN < 2 then
    Exit;

  LC := AComparison;
  if not Assigned(LC) then
  begin
    LCm := TComparer<T>.Default;
    LC := function(const L, R: T): Integer
          begin
            Result := LCm.Compare(L, R);
          end;
  end;

  SetLength(LTemp, LN);
  LWidth := 1;
  while LWidth < LN do
  begin
    LI := 0;
    while LI < LN do
    begin
      LL := LI;
      if LI + LWidth < LN then
      begin
        LM := LI + LWidth;
      end
      else
      begin
        LM := LN;
      end;

      if LI + 2 * LWidth < LN then
      begin
        LR_ := LI + 2 * LWidth;
      end
      else
      begin
        LR_ := LN;
      end;

      P := LL;
      Q := LM;
      K := LL;

      while (P < LM) and (Q < LR_) do
      begin
        if LC(AArray[P], AArray[Q]) <= 0 then
        begin
          LTemp[K] := AArray[P];
          Inc(P);
        end
        else
        begin
          LTemp[K] := AArray[Q];
          Inc(Q);
        end;
        Inc(K);
      end;

      while P < LM do
      begin
        LTemp[K] := AArray[P];
        Inc(P);
        Inc(K);
      end;

      while Q < LR_ do
      begin
        LTemp[K] := AArray[Q];
        Inc(Q);
        Inc(K);
      end;

      for var i := LL to LR_ - 1 do
        AArray[i] := LTemp[i];

      Inc(LI, 2 * LWidth);
    end;
    LWidth := LWidth * 2;
  end;
end;

{$REGION 'TArrayUtils<T>.Slice'}

class function TArrayUtils<T>.Slice(const AArray: TArray<T>): TSpan<T>;
begin
  Result := TSpan<T>.Create(AArray);
end;

class function TArrayUtils<T>.Slice(const AArray: TArray<T>; AStart, ALength: Integer): TSpan<T>;
begin
  Result := TSpan<T>.Create(AArray, AStart, ALength);
end;

{$ENDREGION}

{$REGION 'TSpan<T>'}

class function TSpan<T>.Create(const AArray: TArray<T>): TSpan<T>;
begin
  Result.FArray := AArray;
  Result.FStart := 0;
  Result.FLength := System.Length(AArray);
end;

class function TSpan<T>.Create(const AArray: TArray<T>; AStart, ALength: Integer): TSpan<T>;
begin
  if (AStart < 0) or (ALength < 0) or (ALength > System.Length(AArray) - AStart) then
    raise ESpanError.Create(SRes(@SSpanCreateRangeExceeded,
      [AStart, ALength, System.Length(AArray)]));

  Result.FArray := AArray;
  Result.FStart := AStart;
  Result.FLength := ALength;
end;

function TSpan<T>.GetItem(AIndex: Integer): T;
begin
  if (AIndex < 0) or (AIndex >= FLength) then
    raise ESpanError.Create(SRes(@SSpanIndexOutOfRange, [AIndex, FLength]));

  Result := FArray[FStart + AIndex];
end;

procedure TSpan<T>.SetItem(AIndex: Integer; const AValue: T);
begin
  if (AIndex < 0) or (AIndex >= FLength) then
    raise ESpanError.Create(SRes(@SSpanIndexOutOfRange, [AIndex, FLength]));

  FArray[FStart + AIndex] := AValue;
end;

function TSpan<T>.Slice(AStart: Integer): TSpan<T>;
begin
  Result := Slice(AStart, FLength - AStart);
end;

function TSpan<T>.Slice(AStart, ALength: Integer): TSpan<T>;
begin
  if (AStart < 0) or (ALength < 0) or (ALength > FLength - AStart) then
    raise ESpanError.Create(SRes(@SSpanSliceRangeExceeded,
      [AStart, ALength, FLength]));

  Result.FArray := FArray;
  Result.FStart := FStart + AStart;
  Result.FLength := ALength;
end;

function TSpan<T>.ToArray: TArray<T>;
begin
  SetLength(Result, FLength);
  for var I := 0 to FLength - 1 do
    Result[I] := FArray[FStart + I];
end;

function TSpan<T>.IsEmpty: Boolean;
begin
  Result := FLength = 0;
end;

{$ENDREGION}

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  ArrayUtilsResStrings: array[0..2] of TResStringItem;

initialization
  ArrayUtilsResStrings[0].Res := @SSpanCreateRangeExceeded; ArrayUtilsResStrings[0].Name := 'SSpanCreateRangeExceeded';
  ArrayUtilsResStrings[1].Res := @SSpanIndexOutOfRange; ArrayUtilsResStrings[1].Name := 'SSpanIndexOutOfRange';
  ArrayUtilsResStrings[2].Res := @SSpanSliceRangeExceeded; ArrayUtilsResStrings[2].Name := 'SSpanSliceRangeExceeded';
  RegisterLangStrings('System.ArrayUtils', ArrayUtilsResStrings);

finalization
  UnregisterLangStrings(ArrayUtilsResStrings);

end.
