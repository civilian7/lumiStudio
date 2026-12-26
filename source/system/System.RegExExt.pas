unit System.RegExExt;


interface

uses
  SysUtils
  ,Classes
  ,Variants

  ,System.RegularExpressionsCore
  ,System.RegularExpressionsConsts
  ;

resourcestring
  SRegExInvalidIndexType = 'Invalid index type';
  SRegExIndexOutOfBounds = 'Index out of bounds (%d)';
  SRegExInvalidGroupName = 'Invalid group name (%s)';

type
  /// <summary>정규식 결과를 잘못된 인덱스 형식이나 범위 밖 인덱스로 조회할 때 발생한다.</summary>
  ERegEx = class(Exception);
  IRegEx = interface;

  // roNotEmpty 는 Split 에만 사용됨
  /// <summary>패턴의 검색 방식을 지정한다. roNotEmpty는 분할 결과에서 빈 조각을 뺀다.</summary>
  TRegExOption = (roIgnoreCase, roMultiLine, roSingleLine, roExtended, roNotEmpty);
  /// <summary>정규식 검색과 분할에 적용할 옵션을 조합한다.</summary>
  TRegExOptions = set of TRegExOption;

  /// <summary>전체 매치나 캡처 그룹의 위치, 길이와 참여 여부를 보관한다.</summary>
  TGroup = record
  private
    FIndex: Integer;
    FLength: Integer;
    FSuccess: Boolean;
    FValue: string;

    function GetValue: string;
  public
	  constructor Create(const AValue: string; const AIndex, ALength: Integer; const ASuccess: Boolean);

    /// <summary>입력 문자열에서 그룹의 시작 위치를 1부터 센다.</summary>
    property Index: Integer read FIndex;
    /// <summary>그룹이 캡처한 부분의 길이를 나타낸다.</summary>
    property Length: Integer read FLength;
    /// <summary>그룹이 매치에 참여했는지 나타낸다. 빈 문자열을 캡처한 경우도 성공이다.</summary>
    /// <remarks>주의: 엔진의 내부 오프셋을 읽을 수 없으면 입력 첫 위치에서 길이 0으로 참여한 그룹을 미참여로 처리한다.</remarks>
    property Success: Boolean read FSuccess;
    /// <summary>그룹이 캡처한 부분 문자열을 반환한다. 미참여 그룹의 값은 빈 문자열이다.</summary>
    property Value: string read GetValue;
  end;

  TGroupCollectionEnumerator = class;

  /// <summary>성공한 매치의 전체 일치와 캡처 그룹을 번호순으로 보관한다.</summary>
  TGroupCollection = record
  private
    FList: TArray<TGroup>;
    FRegEx: IRegEx;

    function GetCount: Integer;
    function GetItem(const AIndex: Variant): TGroup;
  public
    constructor Create(const ARegEx: IRegEx; const AValue: string;
      const AIndex, ALength: Integer; const ASuccess: Boolean);

  	function GetEnumerator: TGroupCollectionEnumerator;
    /// <summary>전체 매치인 0번 항목을 포함해 저장된 그룹을 센다. 매치에 실패하면 0이다.</summary>
    property Count: Integer read GetCount;
    /// <summary>0부터 세는 그룹 번호 또는 그룹 이름으로 조회한다. 0번은 전체 매치다.</summary>
    property Item[const AIndex: Variant]: TGroup read GetItem; default;
  end;

  /// <summary>그룹 컬렉션을 0번 전체 매치부터 번호순으로 순회한다.</summary>
  TGroupCollectionEnumerator = class
  private
    FCollection: TGroupCollection;
    FIndex: Integer;
  public
    constructor Create(const ACollection: TGroupCollection);

    function GetCurrent: TGroup;
    function MoveNext: Boolean;
    /// <summary>MoveNext가 가리킨 그룹을 반환한다.</summary>
    property Current: TGroup read GetCurrent;
  end;

  /// <summary>한 번의 정규식 검색 결과와 그 검색을 이어 갈 상태를 보관한다.</summary>
  TMatch = record
  private
    FGroup: TGroup;
    FGroups: TGroupCollection;
    FRegEx: IRegEx;

    function GetIndex: Integer;
    function GetGroups: TGroupCollection;
    function GetLength: Integer;
    function GetSuccess: Boolean;
    function GetValue: string;
  public
    constructor Create(const ARegEx: IRegEx; const AValue: string;
	    const AIndex, ALength: Integer; const ASuccess: Boolean);

    /// <summary>검색을 이어서 다음 매치를 반환한다. 더 찾지 못하면 Success가 False인 결과를 반환한다.</summary>
    /// <remarks>주의: 같은 검색에서 만든 결과는 검색 위치를 공유한다. 매치 컬렉션을 만들 때는 검색이 끝까지 진행된다.</remarks>
    function NextMatch: TMatch;
    /// <summary>이 매치의 전체 일치와 캡처 그룹을 반환한다. 실패한 매치의 컬렉션은 비어 있다.</summary>
    property Groups: TGroupCollection read GetGroups;
    /// <summary>입력 문자열에서 전체 매치의 시작 위치를 1부터 센다. 검색에 실패하면 0이다.</summary>
    property Index: Integer read GetIndex;
    /// <summary>전체 매치가 차지한 부분의 길이를 반환한다.</summary>
    property Length: Integer read GetLength;
    /// <summary>패턴에 맞는 부분을 찾았는지 나타낸다. 일치한 부분의 길이는 0일 수 있다.</summary>
    property Success: Boolean read GetSuccess;
    /// <summary>패턴에 일치한 부분 문자열을 반환한다. 실패하면 빈 문자열을 반환한다.</summary>
    property Value: string read GetValue;
  end;

  TMatchCollectionEnumerator = class;

  /// <summary>지정한 시작 위치부터 찾은 모든 매치를 발견 순서대로 보관한다.</summary>
  TMatchCollection = record
  private
    FRegEx: IRegEx;
    FList: TArray<TMatch>;

    function GetCount: Integer;
    function GetItem(const AIndex: Integer): TMatch;
  public
    constructor Create(const ARegEx: IRegEx; const AInput: string;
      const AStartPos: Integer);

  	 function GetEnumerator: TMatchCollectionEnumerator;
    /// <summary>검색에서 찾은 전체 매치 결과를 센다.</summary>
    property Count: Integer read GetCount;
    /// <summary>발견 순서에서 0부터 세는 인덱스로 매치 결과를 조회한다.</summary>
    property Item[const AIndex: Integer]: TMatch read GetItem; default;
  end;

  /// <summary>매치 컬렉션을 패턴에 일치한 순서대로 순회한다.</summary>
  TMatchCollectionEnumerator = class
  private
    FCollection: TMatchCollection;
    FIndex: Integer;
  public
    constructor Create(const ACollection: TMatchCollection);

    function GetCurrent: TMatch;
    function MoveNext: Boolean;
    /// <summary>MoveNext가 가리킨 매치를 반환한다.</summary>
    property Current: TMatch read GetCurrent;
  end;

  TMatchEvaluator = reference to function(const AMatch: TMatch): string;

  /// <summary>입력과 패턴을 설정하고 매치 상태를 유지하며 검색, 치환, 분할을 제공한다.</summary>
  IRegEx = interface
  ['{E0681094-E838-42F5-B64C-33491CD57855}']
    /// <summary>검색에 사용하는 입력 문자열을 반환한다.</summary>
    function GetSubject: string;
    /// <summary>검색에 사용하는 정규식 패턴을 반환한다.</summary>
    function GetPattern: string;
    /// <summary>새 검색의 시작 위치를 반환한다. 입력의 첫 위치는 1이다.</summary>
    function GetStartPos: Integer;
    /// <summary>검색과 분할에 설정된 옵션 조합을 반환한다.</summary>
    function GetOptions: TRegExOptions;
    /// <summary>현재 매치에서 참여한 캡처 그룹 중 가장 큰 번호를 반환한다. 참여한 캡처 그룹이 없으면 0이다.</summary>
    function GetGroupCount: Integer;
    /// <summary>지정한 그룹이 캡처한 부분의 길이를 반환한다. 0번은 전체 매치다.</summary>
    function GetGroupLengths(const AIndex: Integer): Integer;
    /// <summary>지정한 그룹의 시작 위치를 1부터 센다. 0번은 전체 매치다.</summary>
    /// <remarks>주의: 엔진이 반환하는 위치 1은 미참여 그룹을 나타낼 수도 있다.</remarks>
    function GetGroupOffsets(const AIndex: Integer): Integer;
    /// <summary>지정한 그룹이 캡처한 부분 문자열을 반환한다. 0번은 전체 매치다.</summary>
    function GetGroups(const AIndex: Integer): string;

    /// <summary>현재 매치 전체가 차지한 부분의 길이를 반환한다.</summary>
    function GetMatchedLength: Integer;
    /// <summary>현재 매치 전체의 시작 위치를 1부터 센다.</summary>
    function GetMatchedOffset: Integer;
    /// <summary>현재 매치에 일치한 전체 부분 문자열을 반환한다.</summary>
    function GetMatchedText: string;

    /// <summary>검색할 입력 문자열을 설정한다.</summary>
    procedure SetSubject(const AValue: string);
    /// <summary>입력에 적용할 정규식 패턴을 설정한다.</summary>
    procedure SetPattern(const AValue: string);
    /// <summary>새 검색을 시작할 위치를 1부터 세어 지정한다.</summary>
    procedure SetStartPos(const AValue: Integer);
    /// <summary>검색과 분할에 적용할 옵션 조합을 설정한다.</summary>
    procedure SetOptions(const AValue: TRegExOptions);

    /// <summary>이름이 붙은 캡처 그룹의 번호를 조회한다.</summary>
    function GetGroupIndex(const AGroupName: string): Integer;
    /// <summary>StartPos부터 패턴에 맞는 첫 부분을 찾고 성공 여부를 반환한다.</summary>
    function &Match: Boolean;
    /// <summary>엔진의 현재 검색 위치에서 다음 일치를 찾고 성공 여부를 반환한다.</summary>
    function MatchAgain: Boolean;

    /// <summary>StartPos부터 찾은 매치를 지정한 횟수까지 평가기의 반환 문자열 그대로 치환한다.</summary>
    /// <param name="ACount">최대 치환 횟수다. 0 이하이면 모든 매치를 치환한다.</param>
    function Replace(const AEvaluator: TMatchEvaluator; const ACount: Integer): string; overload;
    /// <summary>StartPos부터 찾은 모든 매치를 평가기의 반환 문자열 그대로 치환한다.</summary>
    function Replace(const AEvaluator: TMatchEvaluator): string; overload;

    /// <summary>StartPos부터 찾은 매치를 지정한 횟수까지 치환하며 치환 문자열의 그룹 역참조를 해석한다.</summary>
    /// <param name="ACount">최대 치환 횟수다. 0 이하이면 모든 매치를 치환한다.</param>
    function Replace(const AReplacement: string; const ACount: Integer): string; overload;
    /// <summary>StartPos부터 찾은 모든 매치를 치환하며 치환 문자열의 그룹 역참조를 해석한다.</summary>
    function Replace(const AReplacement: string): string; overload;

    /// <summary>StartPos부터 구분자를 찾아 지정한 개수까지 조각을 수집한 뒤 남은 부분을 덧붙인다.</summary>
    /// <param name="ACount">남은 부분을 덧붙이기 전에 수집할 조각의 최대 개수다. 0 이하이면 제한 없이 분할한다.</param>
    /// <remarks>주의: 남은 부분은 제한에 도달한 뒤에도 추가될 수 있어 배열 길이가 ACount를 넘을 수 있다.</remarks>
    function Split(const ACount: Integer): TArray<string>; overload;
    /// <summary>StartPos부터 찾은 모든 구분자로 입력을 나눈다. roNotEmpty가 설정되면 빈 조각을 뺀다.</summary>
    function Split: TArray<string>; overload;

    /// <summary>패턴을 적용할 입력 문자열을 지정한다.</summary>
    property Subject: string read GetSubject write SetSubject;
    /// <summary>입력에서 찾을 정규식 패턴을 지정한다.</summary>
    property Pattern: string read GetPattern write SetPattern;
    /// <summary>새 검색의 시작 위치를 1부터 세어 지정한다. 기본값은 1이다.</summary>
    property StartPos: Integer read GetStartPos write SetStartPos;
    /// <summary>검색 방식과 분할 시 빈 조각의 포함 여부를 지정한다. 기본 옵션은 roIgnoreCase다.</summary>
    property Options: TRegExOptions read GetOptions write SetOptions;

    /// <summary>현재 매치에서 참여한 캡처 그룹 중 가장 큰 번호를 반환한다. 참여한 캡처 그룹이 없으면 0이다.</summary>
    property GroupCount: Integer read GetGroupCount;
    /// <summary>지정한 그룹이 캡처한 부분 문자열을 반환한다. 0번은 전체 매치다.</summary>
    property Groups[const AIndex: Integer]: string read GetGroups;
    /// <summary>지정한 그룹이 캡처한 부분의 길이를 반환한다. 0번은 전체 매치다.</summary>
    property GroupLengths[const AIndex: Integer]: Integer read GetGroupLengths;
    /// <summary>지정한 그룹의 시작 위치를 1부터 센다. 0번은 전체 매치다.</summary>
    /// <remarks>주의: 엔진이 반환하는 위치 1은 미참여 그룹을 나타낼 수도 있다.</remarks>
    property GroupOffsets[const AIndex: Integer]: Integer read GetGroupOffsets;

    /// <summary>현재 매치에 일치한 전체 부분 문자열을 반환한다.</summary>
    property MatchedText: string read GetMatchedText;
    /// <summary>현재 매치 전체가 차지한 부분의 길이를 반환한다.</summary>
    property MatchedLength: Integer read GetMatchedLength;
    /// <summary>현재 매치 전체의 시작 위치를 1부터 센다.</summary>
    property MatchedOffset: Integer read GetMatchedOffset;
  end;

  { TRegExExt }

  /// <summary>TPerlRegEx로 패턴을 적용하고 검색, 치환, 분할을 수행한다.</summary>
  TRegExExt = class(TInterfacedObject, IRegEx)
  private
    FStartPos: Integer;
    FOptions: TRegExOptions;
    FRegEx: TPerlRegEx;
  private
    function GetSubject: string;
    function GetPattern: string;
    function GetStartPos: Integer;
    function GetOptions: TRegExOptions;
    function GetGroupCount: Integer;
    function GetGroupLengths(const AIndex: Integer): Integer;
    function GetGroupOffsets(const AIndex: Integer): Integer;
    function GetGroups(const AIndex: Integer): string;

    function GetMatchedLength: Integer;
    function GetMatchedOffset: Integer;
    function GetMatchedText: string;

    procedure SetSubject(const AValue: string);
    procedure SetPattern(const AValue: string);
    procedure SetStartPos(const AValue: Integer);
    procedure SetOptions(const AValue: TRegExOptions);

    function  InternalReplace(const AEvaluator: TMatchEvaluator; const ACount: Integer;
      const AComputeReplacement: Boolean): string;
    procedure UpdateOptions;
  public
    constructor Create(const APattern: string); overload;
    constructor Create; overload;
    destructor Destroy; override;

    /// <summary>이름이 붙은 캡처 그룹의 번호를 조회한다.</summary>
    function GetGroupIndex(const AGroupName: string): Integer;
    /// <summary>StartPos부터 패턴에 맞는 첫 부분을 찾고 성공 여부를 반환한다.</summary>
    function &Match: Boolean; overload;
    /// <summary>엔진의 현재 검색 위치에서 다음 일치를 찾고 성공 여부를 반환한다.</summary>
    function MatchAgain: Boolean;

    /// <summary>StartPos부터 찾은 매치를 지정한 횟수까지 평가기의 반환 문자열 그대로 치환한다.</summary>
    /// <param name="ACount">최대 치환 횟수다. 0 이하이면 모든 매치를 치환한다.</param>
    function Replace(const AEvaluator: TMatchEvaluator; const ACount: Integer): string; overload;
    /// <summary>StartPos부터 찾은 모든 매치를 평가기의 반환 문자열 그대로 치환한다.</summary>
    function Replace(const AEvaluator: TMatchEvaluator): string; overload;

    /// <summary>StartPos부터 찾은 매치를 지정한 횟수까지 치환하며 치환 문자열의 그룹 역참조를 해석한다.</summary>
    /// <param name="ACount">최대 치환 횟수다. 0 이하이면 모든 매치를 치환한다.</param>
    function Replace(const AReplacement: string; const ACount: Integer): string; overload;
    /// <summary>StartPos부터 찾은 모든 매치를 치환하며 치환 문자열의 그룹 역참조를 해석한다.</summary>
    function Replace(const AReplacement: string): string; overload;

    /// <summary>StartPos부터 구분자를 찾아 지정한 개수까지 조각을 수집한 뒤 남은 부분을 덧붙인다.</summary>
    /// <param name="ACount">남은 부분을 덧붙이기 전에 수집할 조각의 최대 개수다. 0 이하이면 제한 없이 분할한다.</param>
    /// <remarks>주의: 남은 부분은 제한에 도달한 뒤에도 추가될 수 있어 배열 길이가 ACount를 넘을 수 있다.</remarks>
    function Split(const ACount: Integer): TArray<string>; overload;
    /// <summary>StartPos부터 찾은 모든 구분자로 입력을 나눈다. roNotEmpty가 설정되면 빈 조각을 뺀다.</summary>
    function Split: TArray<string>; overload;

    /// <summary>패턴을 적용할 입력 문자열을 지정한다.</summary>
    property Subject: string read GetSubject write SetSubject;
    /// <summary>입력에서 찾을 정규식 패턴을 지정한다.</summary>
    property Pattern: string read GetPattern write SetPattern;
    /// <summary>새 검색의 시작 위치를 1부터 세어 지정한다. 기본값은 1이다.</summary>
    property StartPos: Integer read GetStartPos write SetStartPos; // 시작값: 1
    /// <summary>검색 방식과 분할 시 빈 조각의 포함 여부를 지정한다. 기본 옵션은 roIgnoreCase다.</summary>
    property Options: TRegExOptions read GetOptions write SetOptions;

    /// <summary>현재 매치에서 참여한 캡처 그룹 중 가장 큰 번호를 반환한다. 참여한 캡처 그룹이 없으면 0이다.</summary>
    property GroupCount: Integer read GetGroupCount;
    /// <summary>지정한 그룹이 캡처한 부분 문자열을 반환한다. 0번은 전체 매치다.</summary>
    property Groups[const AIndex: Integer]: string read GetGroups;
    /// <summary>지정한 그룹이 캡처한 부분의 길이를 반환한다. 0번은 전체 매치다.</summary>
    property GroupLengths[const AIndex: Integer]: Integer read GetGroupLengths;
    /// <summary>지정한 그룹의 시작 위치를 1부터 센다. 0번은 전체 매치다.</summary>
    /// <remarks>주의: 엔진이 반환하는 위치 1은 미참여 그룹을 나타낼 수도 있다.</remarks>
    property GroupOffsets[const AIndex: Integer]: Integer read GetGroupOffsets;

    /// <summary>현재 매치에 일치한 전체 부분 문자열을 반환한다.</summary>
    property MatchedText: string read GetMatchedText;
    /// <summary>현재 매치 전체가 차지한 부분의 길이를 반환한다.</summary>
    property MatchedLength: Integer read GetMatchedLength;
    /// <summary>현재 매치 전체의 시작 위치를 1부터 센다.</summary>
    property MatchedOffset: Integer read GetMatchedOffset;

    /// <summary>지정한 옵션으로 AStartPos부터 패턴에 일치하는 부분이 있는지 확인한다.</summary>
    class function IsMatch(const AInput, APattern: string; const AOptions: TRegExOptions; const AStartPos: Integer): Boolean; overload; static;
    /// <summary>지정한 옵션으로 입력의 처음부터 패턴에 일치하는 부분이 있는지 확인한다.</summary>
    class function IsMatch(const AInput, APattern: string; const AOptions: TRegExOptions): Boolean; overload; static;
    /// <summary>roIgnoreCase 옵션으로 AStartPos부터 패턴에 일치하는 부분이 있는지 확인한다.</summary>
    class function IsMatch(const AInput, APattern: string; const AStartPos: Integer): Boolean; overload; static;
    /// <summary>roIgnoreCase 옵션으로 입력의 처음부터 패턴에 일치하는 부분이 있는지 확인한다.</summary>
    class function IsMatch(const AInput, APattern: string): Boolean; overload; static;

    /// <summary>지정한 옵션으로 AStartPos부터 패턴에 일치하는 첫 부분의 매치 결과를 반환한다.</summary>
    class function &Match(const AInput, APattern: string; const AOptions: TRegExOptions; const AStartPos: Integer): TMatch; overload; static;
    /// <summary>지정한 옵션으로 입력의 처음부터 패턴에 일치하는 첫 부분의 매치 결과를 반환한다.</summary>
    class function &Match(const AInput, APattern: string; const AOptions: TRegExOptions): TMatch; overload; static;
    /// <summary>roIgnoreCase 옵션으로 AStartPos부터 패턴에 일치하는 첫 부분의 매치 결과를 반환한다.</summary>
    class function &Match(const AInput, APattern: string; const AStartPos: Integer): TMatch; overload; static;
    /// <summary>roIgnoreCase 옵션으로 입력의 처음부터 패턴에 일치하는 첫 부분의 매치 결과를 반환한다.</summary>
    class function &Match(const AInput, APattern: string): TMatch; overload; static;

    /// <summary>지정한 옵션으로 AStartPos부터 패턴에 일치하는 모든 부분을 찾아 매치 컬렉션으로 반환한다.</summary>
    class function Matches(const AInput, APattern: string; const AOptions: TRegExOptions; const AStartPos: Integer): TMatchCollection; overload; static;
    /// <summary>지정한 옵션으로 입력의 처음부터 패턴에 일치하는 모든 부분을 찾아 매치 컬렉션으로 반환한다.</summary>
    class function Matches(const AInput, APattern: string; const AOptions: TRegExOptions): TMatchCollection; overload; static;
    /// <summary>roIgnoreCase 옵션으로 AStartPos부터 패턴에 일치하는 모든 부분을 찾아 매치 컬렉션으로 반환한다.</summary>
    class function Matches(const AInput, APattern: string; const AStartPos: Integer): TMatchCollection; overload; static;
    /// <summary>roIgnoreCase 옵션으로 입력의 처음부터 패턴에 일치하는 모든 부분을 찾아 매치 컬렉션으로 반환한다.</summary>
    class function Matches(const AInput, APattern: string): TMatchCollection; overload; static;

    /// <summary>지정한 옵션으로 AStartPos부터 찾은 매치를 지정한 횟수까지 치환하며 치환 문자열의 그룹 역참조를 해석한다.</summary>
    /// <param name="ACount">최대 치환 횟수다. 0 이하이면 모든 매치를 치환한다.</param>
    class function Replace(const AInput, APattern, AReplacement: string; const AOptions: TRegExOptions; const ACount, AStartPos: Integer): string; overload; static;
    /// <summary>지정한 옵션으로 입력의 처음부터 찾은 매치를 지정한 횟수까지 치환하며 치환 문자열의 그룹 역참조를 해석한다.</summary>
    /// <param name="ACount">최대 치환 횟수다. 0 이하이면 모든 매치를 치환한다.</param>
    class function Replace(const AInput, APattern, AReplacement: string; const AOptions: TRegExOptions; const ACount: Integer): string; overload; static;
    /// <summary>지정한 옵션으로 입력의 처음부터 찾은 모든 매치를 치환하며 치환 문자열의 그룹 역참조를 해석한다.</summary>
    class function Replace(const AInput, APattern, AReplacement: string; const AOptions: TRegExOptions): string; overload; static;
    /// <summary>roIgnoreCase 옵션으로 AStartPos부터 찾은 매치를 지정한 횟수까지 치환하며 치환 문자열의 그룹 역참조를 해석한다.</summary>
    /// <param name="ACount">최대 치환 횟수다. 0 이하이면 모든 매치를 치환한다.</param>
    class function Replace(const AInput, APattern, AReplacement: string; const ACount, AStartPos: Integer): string; overload; static;
    /// <summary>roIgnoreCase 옵션으로 입력의 처음부터 찾은 매치를 지정한 횟수까지 치환하며 치환 문자열의 그룹 역참조를 해석한다.</summary>
    /// <param name="ACount">최대 치환 횟수다. 0 이하이면 모든 매치를 치환한다.</param>
    class function Replace(const AInput, APattern, AReplacement: string; const ACount: Integer): string; overload; static;
    /// <summary>roIgnoreCase 옵션으로 입력의 처음부터 찾은 모든 매치를 치환하며 치환 문자열의 그룹 역참조를 해석한다.</summary>
    class function Replace(const AInput, APattern, AReplacement: string): string; overload; static;

    /// <summary>지정한 옵션으로 AStartPos부터 찾은 매치를 지정한 횟수까지 평가기의 반환 문자열 그대로 치환한다.</summary>
    /// <param name="ACount">최대 치환 횟수다. 0 이하이면 모든 매치를 치환한다.</param>
    class function Replace(const AInput, APattern: string; const AEvaluator: TMatchEvaluator; const AOptions: TRegExOptions; const ACount, AStartPos: Integer): string; overload; static;
    /// <summary>지정한 옵션으로 입력의 처음부터 찾은 매치를 지정한 횟수까지 평가기의 반환 문자열 그대로 치환한다.</summary>
    /// <param name="ACount">최대 치환 횟수다. 0 이하이면 모든 매치를 치환한다.</param>
    class function Replace(const AInput, APattern: string; const AEvaluator: TMatchEvaluator; const AOptions: TRegExOptions; const ACount: Integer): string; overload; static;
    /// <summary>지정한 옵션으로 입력의 처음부터 찾은 모든 매치를 평가기의 반환 문자열 그대로 치환한다.</summary>
    class function Replace(const AInput, APattern: string; const AEvaluator: TMatchEvaluator; const AOptions: TRegExOptions): string; overload; static;
    /// <summary>roIgnoreCase 옵션으로 AStartPos부터 찾은 매치를 지정한 횟수까지 평가기의 반환 문자열 그대로 치환한다.</summary>
    /// <param name="ACount">최대 치환 횟수다. 0 이하이면 모든 매치를 치환한다.</param>
    class function Replace(const AInput, APattern: string; const AEvaluator: TMatchEvaluator; const ACount, AStartPos: Integer): string; overload; static;
    /// <summary>roIgnoreCase 옵션으로 입력의 처음부터 찾은 매치를 지정한 횟수까지 평가기의 반환 문자열 그대로 치환한다.</summary>
    /// <param name="ACount">최대 치환 횟수다. 0 이하이면 모든 매치를 치환한다.</param>
    class function Replace(const AInput, APattern: string; const AEvaluator: TMatchEvaluator; const ACount: Integer): string; overload; static;
    /// <summary>roIgnoreCase 옵션으로 입력의 처음부터 찾은 모든 매치를 평가기의 반환 문자열 그대로 치환한다.</summary>
    class function Replace(const AInput, APattern: string; const AEvaluator: TMatchEvaluator): string; overload; static;

    /// <summary>지정한 옵션으로 AStartPos부터 구분자를 찾아 지정한 개수까지 조각을 수집한 뒤 남은 부분을 덧붙인다.</summary>
    /// <param name="ACount">남은 부분을 덧붙이기 전에 수집할 조각의 최대 개수다. 0 이하이면 제한 없이 분할한다.</param>
    /// <remarks>주의: 남은 부분은 제한에 도달한 뒤에도 추가될 수 있어 배열 길이가 ACount를 넘을 수 있다.</remarks>
    class function Split(const AInput, APattern: string; const AOptions: TRegExOptions; const ACount, AStartPos: Integer): TArray<string>; overload; static;
    /// <summary>지정한 옵션으로 입력의 처음부터 구분자를 찾아 지정한 개수까지 조각을 수집한 뒤 남은 부분을 덧붙인다.</summary>
    /// <param name="ACount">남은 부분을 덧붙이기 전에 수집할 조각의 최대 개수다. 0 이하이면 제한 없이 분할한다.</param>
    /// <remarks>주의: 남은 부분은 제한에 도달한 뒤에도 추가될 수 있어 배열 길이가 ACount를 넘을 수 있다.</remarks>
    class function Split(const AInput, APattern: string; const AOptions: TRegExOptions; const ACount: Integer): TArray<string>; overload; static;
    /// <summary>지정한 옵션으로 입력의 처음부터 찾은 모든 구분자로 입력을 나눈다.</summary>
    class function Split(const AInput, APattern: string; const AOptions: TRegExOptions): TArray<string>; overload; static;
    /// <summary>roIgnoreCase 옵션으로 AStartPos부터 구분자를 찾아 지정한 개수까지 조각을 수집한 뒤 남은 부분을 덧붙인다.</summary>
    /// <param name="ACount">남은 부분을 덧붙이기 전에 수집할 조각의 최대 개수다. 0 이하이면 제한 없이 분할한다.</param>
    /// <remarks>주의: 남은 부분은 제한에 도달한 뒤에도 추가될 수 있어 배열 길이가 ACount를 넘을 수 있다.</remarks>
    class function Split(const AInput, APattern: string; const ACount, AStartPos: Integer): TArray<string>; overload; static;
    /// <summary>roIgnoreCase 옵션으로 입력의 처음부터 구분자를 찾아 지정한 개수까지 조각을 수집한 뒤 남은 부분을 덧붙인다.</summary>
    /// <param name="ACount">남은 부분을 덧붙이기 전에 수집할 조각의 최대 개수다. 0 이하이면 제한 없이 분할한다.</param>
    /// <remarks>주의: 남은 부분은 제한에 도달한 뒤에도 추가될 수 있어 배열 길이가 ACount를 넘을 수 있다.</remarks>
    class function Split(const AInput, APattern: string; const ACount: Integer): TArray<string>; overload; static;
    /// <summary>roIgnoreCase 옵션으로 입력의 처음부터 찾은 모든 구분자로 입력을 나눈다.</summary>
    class function Split(const AInput, APattern: string): TArray<string>; overload; static;
  end;

implementation

{$REGION 'uses'}
uses
  System.Character
  ,
  System.Lang;
{$ENDREGION}

var
  // TPerlRegEx 의 private 필드 Offsets 의 바이트 위치. -2 = 아직 안 찾음, -1 = RTTI 없음
  GPerlOffsetsField: Integer = -2;
  // TPerlRegEx 의 private 필드 FPattern(컴파일된 pcre) 의 바이트 위치. 값의 뜻은 위와 같다
  GPerlPatternField: Integer = -2;

// 주의: TPerlRegEx.GroupOffsets 는 PCRE 의 -1(참여 안 함)을 0 으로 깎아(CheckIndex) 1 을 돌려준다 —
//   「참여 안 함」과 「맨 앞에서 길이 0 으로 참여」가 공개 API 로는 구별되지 않는다.
//   그래서 원본 오프셋 배열을 RTTI 로 찾은 자리에서 직접 읽는다(부호만 본다 — 인코딩과 무관).
function PerlGroupParticipated(const ARegEx: TPerlRegEx; const AIndex: Integer): Boolean;
begin
  Exit((ARegEx.GroupOffsets[AIndex] > 1) or (ARegEx.GroupLengths[AIndex] > 0));
end;

// 주의: TPerlRegEx.GroupCount 는 패턴의 그룹 수가 아니라 pcre_exec 의 반환값-1(참여한 가장 높은 그룹)이다 —
//   `(a)(b)?` 가 'a' 에 맞으면 1 이 되어 뒤쪽 미참여 그룹이 목록에서 사라진다.
//   컴파일된 패턴(private FPattern)을 RTTI 로 찾아 PCRE_INFO_CAPTURECOUNT 로 패턴의 그룹 수를 묻는다.
//   매치가 성공한 뒤에만 부른다(그때는 컴파일이 끝나 있다).
function PerlCaptureCount(const ARegEx: TPerlRegEx): Integer;
begin
  Result := ARegEx.GroupCount;
end;

{ TGroup }

constructor TGroup.Create(const AValue: string; const AIndex, ALength: Integer;
  const ASuccess: Boolean);
begin
  FSuccess := ASuccess;
  FValue := AValue;
  FIndex := AIndex;
  FLength := ALength;
end;

function TGroup.GetValue: string;
begin
  if (not FSuccess) or (FIndex < 1) or (FLength <= 0) then
  begin
    Exit('');
  end;

  Result := FValue.Substring(FIndex - 1, FLength);
end;

{ TGroupCollection }

constructor TGroupCollection.Create(const ARegEx: IRegEx; const AValue: string;
  const AIndex, ALength: Integer; const ASuccess: Boolean);
var
  I: Integer;
begin
  FRegEx := ARegEx;

  if ASuccess then
  begin
    var LPerl := (FRegEx as TRegExExt).FRegEx;
    SetLength(FList, PerlCaptureCount(LPerl) + 1);
    FList[0] := TGroup.Create(AValue, AIndex, ALength, ASuccess);
    var LMatchedCount := FRegEx.GroupCount;
    for I := 1 to Length(FList) - 1 do
    begin
      // 주의: 전체 매치의 성공 여부를 그대로 물려주면 건너뛴 선택 그룹(`(b)?`)도 Success=True 가 된다.
      //   그룹마다 참여 여부를 따로 본다. 길이 0 으로 참여한 그룹(`(a*)`)은 성공이다.
      //   GroupCount 너머(뒤쪽 미참여)는 GroupOffsets 가 범위 오류를 내므로 읽지 않고 실패로 채운다.
      if (I > LMatchedCount) then
      begin
        FList[I] := TGroup.Create(AValue, 0, 0, False);
      end
      else
      begin
        FList[I] := TGroup.Create(AValue, FRegEx.GroupOffsets[I], FRegEx.GroupLengths[I],
          PerlGroupParticipated(LPerl, I));
      end;
    end;
  end;
end;

function TGroupCollection.GetCount: Integer;
begin
  Result := Length(FList);
end;

function TGroupCollection.GetEnumerator: TGroupCollectionEnumerator;
begin
  Result := TGroupCollectionEnumerator.Create(Self);
end;

function TGroupCollection.GetItem(const AIndex: Variant): TGroup;
var
  LIndex: Integer;
begin
  case VarType(AIndex) of
    varString, varUString, varOleStr:
      begin
        LIndex := FRegEx.GetGroupIndex(string(AIndex));
        // 없는 이름은 이름으로 알린다 — 「Index out of bounds (-7)」 로는 무엇이 틀렸는지 알 수 없었다.
        if LIndex < 0 then
          raise ERegEx.CreateResFmt(@SRegExInvalidGroupName, [string(AIndex)]);
      end;
    varSmallint, varByte, varShortInt, varWord, varInteger,
    varUInt32, varInt64, varUInt64:
      LIndex := AIndex;
  else
    raise ERegEx.CreateRes(@SRegExInvalidIndexType);
  end;

  if (LIndex >= 0) and (LIndex < Length(FList)) then
    Result := FList[LIndex]
  else
    raise ERegEx.CreateResFmt(@SRegExIndexOutOfBounds, [LIndex]);
end;

{ TGroupCollectionEnumerator }

constructor TGroupCollectionEnumerator.Create(
  const ACollection: TGroupCollection);
begin
  FCollection := ACollection;
  FIndex := -1;
end;

function TGroupCollectionEnumerator.GetCurrent: TGroup;
begin
  Result := FCollection.Item[FIndex];
end;

function TGroupCollectionEnumerator.MoveNext: Boolean;
begin
  Result := FIndex < FCollection.Count - 1;
  if Result then
    Inc(FIndex);
end;

{ TMatch }

constructor TMatch.Create(const ARegEx: IRegEx; const AValue: string;
  const AIndex, ALength: Integer; const ASuccess: Boolean);
begin
  FGroup := TGroup.Create(AValue, AIndex, ALength, ASuccess);
  FGroups := TGroupCollection.Create(ARegEx, AValue, AIndex, ALength, ASuccess);
  FRegEx := ARegEx;
end;

function TMatch.GetGroups: TGroupCollection;
begin
  Result := FGroups;
end;

function TMatch.GetIndex: Integer;
begin
  Result := FGroup.Index;
end;

function TMatch.GetLength: Integer;
begin
  Result := FGroup.Length;
end;

function TMatch.GetSuccess: Boolean;
begin
  Result := FGroup.Success;
end;

function TMatch.GetValue: string;
begin
  Result := FGroup.Value;
end;

function TMatch.NextMatch: TMatch;
var
  LSuccess: Boolean;
begin
  LSuccess := FRegEx.MatchAgain;
  if LSuccess then
    Result := TMatch.Create(FRegEx, FRegEx.Subject,
      FRegEx.MatchedOffset, FRegEx.MatchedLength, LSuccess)
  else
    Result := TMatch.Create(FRegEx, FRegEx.Subject, 0, 0, LSuccess)
end;

{ TMatchCollection }

constructor TMatchCollection.Create(const ARegEx: IRegEx; const AInput: string;
  const AStartPos: Integer);
var
  LCount: Integer;
  LResult: Boolean;
begin
  FRegEx := ARegEx;
  FRegEx.Subject := AInput;
  FRegEx.StartPos := AStartPos;
  LCount := 0;
  SetLength(FList, 0);
  LResult := FRegEx.Match;
  while LResult do
  begin
    if (LCount mod 100 = 0) then
      SetLength(FList, Length(FList) + 100);
    FList[LCount] := TMatch.Create(ARegEx, AInput, FRegEx.MatchedOffset,
      FRegEx.MatchedLength, LResult);
    LResult := FRegEx.MatchAgain;
    Inc(LCount);
  end;
  if (Length(FList) > LCount) then
    SetLength(FList, LCount);
end;

function TMatchCollection.GetCount: Integer;
begin
  Result := Length(FList);
end;

function TMatchCollection.GetEnumerator: TMatchCollectionEnumerator;
begin
  Result := TMatchCollectionEnumerator.Create(Self);
end;

function TMatchCollection.GetItem(const AIndex: Integer): TMatch;
begin
  if (AIndex >= 0) and (AIndex < Length(FList)) then
    Result := FList[AIndex]
  else
    raise ERegEx.CreateResFmt(@SRegExIndexOutOfBounds, [AIndex]);
end;

{ TMatchCollectionEnumerator }

constructor TMatchCollectionEnumerator.Create(
  const ACollection: TMatchCollection);
begin
  FCollection := ACollection;
  FIndex := -1;
end;

function TMatchCollectionEnumerator.GetCurrent: TMatch;
begin
  Result := FCollection.Item[FIndex];
end;

function TMatchCollectionEnumerator.MoveNext: Boolean;
begin
  Result := FIndex < FCollection.Count - 1;
  if Result then
    Inc(FIndex);
end;

{ TRegExExt }

constructor TRegExExt.Create(const APattern: string);
begin
  FRegEx := TPerlRegEx.Create;

  FStartPos := 1;
  FOptions := [roIgnoreCase];
  UpdateOptions;

  SetPattern(APattern);
end;

constructor TRegExExt.Create;
begin
  Create('');
end;

destructor TRegExExt.Destroy;
begin
  FreeAndNil(FRegEx);

  inherited;
end;

function TRegExExt.GetGroupCount: Integer;
begin
  Result := FRegEx.GroupCount;
end;

function TRegExExt.GetGroupIndex(const AGroupName: string): Integer;
begin
  Result := FRegEx.NamedGroup(AGroupName);
end;

function TRegExExt.GetGroupLengths(const AIndex: Integer): Integer;
begin
  Result := FRegEx.GroupLengths[AIndex];
end;

function TRegExExt.GetGroupOffsets(const AIndex: Integer): Integer;
begin
  Result := FRegEx.GroupOffsets[AIndex];
end;

function TRegExExt.GetGroups(const AIndex: Integer): string;
begin
  Result := FRegEx.Groups[AIndex];
end;

function TRegExExt.GetMatchedLength: Integer;
begin
  Result := GetGroupLengths(0);
end;

function TRegExExt.GetMatchedOffset: Integer;
begin
  Result := GetGroupOffsets(0);
end;

function TRegExExt.GetMatchedText: string;
begin
  Result := GetGroups(0);
end;

function TRegExExt.GetOptions: TRegExOptions;
begin
  Result := FOptions;
end;

function TRegExExt.GetPattern: string;
begin
  Result := FRegEx.RegEx;
end;

function TRegExExt.GetStartPos: Integer;
begin
  Result := FStartPos;
end;

function TRegExExt.GetSubject: string;
begin
  Result := FRegEx.Subject;
end;

class function TRegExExt.IsMatch(const AInput, APattern: string;
  const AOptions: TRegExOptions; const AStartPos: Integer): Boolean;
var
  LRegEx: IRegEx;
begin
  LRegEx := TRegExExt.Create(APattern);
  LRegEx.Subject := AInput;
  LRegEx.StartPos := AStartPos;
  LRegEx.Options := AOptions;
  Result := LRegEx.Match;
end;

class function TRegExExt.IsMatch(const AInput, APattern: string;
  const AOptions: TRegExOptions): Boolean;
begin
  Result := IsMatch(AInput, APattern, AOptions, 1);
end;

class function TRegExExt.IsMatch(const AInput, APattern: string; const AStartPos: Integer): Boolean;
begin
  Result := IsMatch(AInput, APattern, [roIgnoreCase], AStartPos);
end;

class function TRegExExt.IsMatch(const AInput, APattern: string): Boolean;
begin
  Result := IsMatch(AInput, APattern, 1);
end;

class function TRegExExt.Match(const AInput, APattern: string;
  const AOptions: TRegExOptions; const AStartPos: Integer): TMatch;
var
  LRegEx: IRegEx;
  LSuccess: Boolean;
begin
  LRegEx := TRegExExt.Create(APattern);
  LRegEx.Subject := AInput;
  LRegEx.StartPos := AStartPos;
  LRegEx.Options := AOptions;
  LSuccess := LRegEx.Match;
  if LSuccess then
    Result := TMatch.Create(LRegEx, LRegEx.Subject,
      LRegEx.MatchedOffset, LRegEx.MatchedLength, LSuccess)
  else
    Result := TMatch.Create(LRegEx, LRegEx.Subject, 0, 0, LSuccess);
end;

class function TRegExExt.Match(const AInput, APattern: string;
  const AOptions: TRegExOptions): TMatch;
begin
  Result := &Match(AInput, APattern, AOptions, 1);
end;

class function TRegExExt.Match(const AInput, APattern: string; const AStartPos: Integer): TMatch;
begin
  Result := &Match(AInput, APattern, [roIgnoreCase], AStartPos);
end;

class function TRegExExt.Match(const AInput, APattern: string): TMatch;
begin
  Result := &Match(AInput, APattern, 1);
end;

function TRegExExt.Match: Boolean;
begin
  // 주의: RTL 의 MatchAgain 은 앞선 일치가 없으면 찾지 않고 False 를 준다 — 새 검색은 Match 로 시작한다.
  //   Match 는 Start 자리부터 찾는다(Subject 를 넣으면 Start 는 처음으로 돌아가므로 여기서 다시 넣는다).
  FRegEx.Start := FStartPos;
  Result := FRegEx.Match;
end;

function TRegExExt.MatchAgain: Boolean;
begin
  { 주의: 빈 일치 뒤에 RTL 은 UTF-16 한 단위만 건너뛴다 — 다음 일치가 서로게이트 쌍의 둘째 반쪽에서 시작하면 Replace·
    Split·Matches 가 이모지를 반으로 갈랐다. 그런 일치는 버리고 한 번 더 찾는다(그러면 쌍 뒤로 넘어간다). }
  Result := FRegEx.MatchAgain;
  while Result do
  begin
    var LAt := FRegEx.MatchedOffset;
    var LSubject := FRegEx.Subject;
    // 주의: LSubject[LAt].IsLowSurrogate 처럼 글자 도우미를 문자열 칸에 바로 부르면 Self 를 넘기려고 문자열을
    //   통째로 복사한다(UniqueString) — 일치마다 O(n) 이라 Split·Replace·Matches 가 O(n^2) 가 된다. 코드값으로 견준다.
    if (LAt > 1) and (LAt <= Length(LSubject)) and (Ord(LSubject[LAt]) >= $DC00) and (Ord(LSubject[LAt]) <= $DFFF) and
       (Ord(LSubject[LAt - 1]) >= $D800) and (Ord(LSubject[LAt - 1]) <= $DBFF) then
    begin
      Result := FRegEx.MatchAgain;
      Continue;
    end;

    Break;
  end;
end;

class function TRegExExt.Matches(const AInput, APattern: string;
  const AOptions: TRegExOptions; const AStartPos: Integer): TMatchCollection;
var
  LRegEx: IRegEx;
begin
  LRegEx := TRegExExt.Create(APattern);
  LRegEx.Subject := AInput;
  LRegEx.StartPos := AStartPos;
  LRegEx.Options := AOptions;

  Result := TMatchCollection.Create(LRegEx, AInput, AStartPos);
end;

class function TRegExExt.Matches(const AInput, APattern: string;
  const AOptions: TRegExOptions): TMatchCollection;
begin
  Result := Matches(AInput, APattern, AOptions, 1);
end;

class function TRegExExt.Matches(const AInput, APattern: string;
  const AStartPos: Integer): TMatchCollection;
begin
  Result := Matches(AInput, APattern, [roIgnoreCase], AStartPos);
end;

class function TRegExExt.Matches(const AInput, APattern: string): TMatchCollection;
begin
  Result := Matches(AInput, APattern, 1);
end;

function TRegExExt.InternalReplace(const AEvaluator: TMatchEvaluator;
  const ACount: Integer; const AComputeReplacement: Boolean): string;
var
  LRegEx: IRegEx;
  LMatch: TMatch;
  LPrevPos: Integer;
  I: Integer;
  LReplaceStr: string;
  LSB: TStringBuilder;
begin
  LPrevPos := 1;
  LSB := TStringBuilder.Create;
  try
    var LSubject := Self.Subject;
    if Assigned(AEvaluator) and &Match then
    begin
      LRegEx := Self;
      I := 0;

      while True do
      begin
        // 주의: 평가기가 넘겨받은 TMatch 로 Groups/NextMatch 를 부르면 FRegEx 의 매치 상태가 바뀐다 —
        //   위치는 평가기를 부르기 <b>전에</b> 잡아 둔다.
        var LMatchOffset := Self.MatchedOffset;
        var LMatchLength := Self.MatchedLength;

        LSB.Append(System.Copy(LSubject, LPrevPos, LMatchOffset - LPrevPos));

        LMatch := TMatch.Create(LRegEx, LSubject, LMatchOffset, LMatchLength, True);
        LReplaceStr := AEvaluator(LMatch);

        // 주의: 평가기가 돌려준 글자는 <b>그대로</b> 넣는다. ComputeReplacement 에 넘기면 그 안의
        //   `\1`·`$1`·`\\` 가 역참조로 다시 해석돼 결과가 바뀐다(치환 문자열 판에서만 해석한다).
        if AComputeReplacement then
        begin
          FRegEx.Replacement := LReplaceStr;
          LSB.Append(FRegEx.ComputeReplacement);
        end
        else
        begin
          LSB.Append(LReplaceStr);
        end;

        LPrevPos := LMatchOffset + LMatchLength;

        Inc(I);

        if ((ACount > 0) and (I >= ACount))
          or (not MatchAgain) then
          Break;
      end;
    end;

    LSB.Append(System.Copy(LSubject, LPrevPos, MaxInt));
    Result := LSB.ToString;
  finally
    LSB.Free;
  end;
end;

function TRegExExt.Replace(const AEvaluator: TMatchEvaluator;
  const ACount: Integer): string;
begin
  Result := InternalReplace(AEvaluator, ACount, False);
end;

function TRegExExt.Replace(const AReplacement: string;
  const ACount: Integer): string;
begin
  Result := InternalReplace(
    function(const AMatch: TMatch): string
    begin
      Result := AReplacement;
    end,
    ACount,
    True);
end;

function TRegExExt.Replace(const AEvaluator: TMatchEvaluator): string;
begin
  Result := Replace(AEvaluator, -1);
end;

function TRegExExt.Replace(const AReplacement: string): string;
begin
  Result := Replace(AReplacement, -1);
end;

class function TRegExExt.Replace(const AInput, APattern, AReplacement: string;
  const AOptions: TRegExOptions; const ACount, AStartPos: Integer): string;
var
  LRegEx: IRegEx;
begin
  LRegEx := TRegExExt.Create(APattern);
  LRegEx.Subject := AInput;
  LRegEx.StartPos := AStartPos;
  LRegEx.Options := AOptions;

  Result := LRegEx.Replace(AReplacement, ACount);
end;

class function TRegExExt.Replace(const AInput, APattern, AReplacement: string;
  const AOptions: TRegExOptions; const ACount: Integer): string;
begin
  Result := Replace(AInput, APattern, AReplacement, AOptions, ACount, 1);
end;

class function TRegExExt.Replace(const AInput, APattern, AReplacement: string;
  const AOptions: TRegExOptions): string;
begin
  Result := Replace(AInput, APattern, AReplacement, AOptions, -1, 1);
end;

class function TRegExExt.Replace(const AInput, APattern, AReplacement: string;
  const ACount, AStartPos: Integer): string;
begin
  Result := Replace(AInput, APattern, AReplacement, [roIgnoreCase], ACount, AStartPos);
end;

class function TRegExExt.Replace(const AInput, APattern, AReplacement: string;
  const ACount: Integer): string;
begin
  Result := Replace(AInput, APattern, AReplacement, ACount, 1);
end;

class function TRegExExt.Replace(const AInput, APattern,
  AReplacement: string): string;
begin
  Result := Replace(AInput, APattern, AReplacement, -1, 1);
end;

class function TRegExExt.Replace(const AInput, APattern: string;
  const AEvaluator: TMatchEvaluator; const AOptions: TRegExOptions;
  const ACount, AStartPos: Integer): string;
var
  LRegEx: IRegEx;
begin
  LRegEx := TRegExExt.Create(APattern);
  LRegEx.Subject := AInput;
  LRegEx.StartPos := AStartPos;
  LRegEx.Options := AOptions;

  Result := LRegEx.Replace(AEvaluator, ACount);
end;

class function TRegExExt.Replace(const AInput, APattern: string;
  const AEvaluator: TMatchEvaluator; const AOptions: TRegExOptions;
  const ACount: Integer): string;
begin
  Result := Replace(AInput, APattern, AEvaluator, AOptions, ACount, 1);
end;

class function TRegExExt.Replace(const AInput, APattern: string;
  const AEvaluator: TMatchEvaluator; const AOptions: TRegExOptions): string;
begin
  Result := Replace(AInput, APattern, AEvaluator, AOptions, -1, 1);
end;

class function TRegExExt.Replace(const AInput, APattern: string;
  const AEvaluator: TMatchEvaluator; const ACount, AStartPos: Integer): string;
begin
  Result := Replace(AInput, APattern, AEvaluator, [roIgnoreCase], ACount, AStartPos);
end;

class function TRegExExt.Replace(const AInput, APattern: string;
  const AEvaluator: TMatchEvaluator; const ACount: Integer): string;
begin
  // TPerlRegEx 는 1-based — 시작 위치는 1 이어야 한다 (-1 은 잘못된 시작 위치)
  Result := Replace(AInput, APattern, AEvaluator, ACount, 1);
end;

class function TRegExExt.Replace(const AInput, APattern: string;
  const AEvaluator: TMatchEvaluator): string;
begin
  Result := Replace(AInput, APattern, AEvaluator, -1, 1);
end;

procedure TRegExExt.SetOptions(const AValue: TRegExOptions);
begin
  if (FOptions = AValue) then
  begin
    Exit;
  end;

  FOptions := AValue;
  UpdateOptions;
end;

procedure TRegExExt.SetPattern(const AValue: string);
begin
  FRegEx.RegEx := AValue;
end;

procedure TRegExExt.SetStartPos(const AValue: Integer);
begin
  FStartPos := AValue;
end;

procedure TRegExExt.SetSubject(const AValue: string);
begin
  FRegEx.Subject := AValue;
end;

function TRegExExt.Split(const ACount: Integer): TArray<string>;
var
  LPrevPos: Integer;
  I: Integer;
  LSplitedStr: string;
begin
  Result := [];
  LPrevPos := 1;

  if &Match then
  begin
    I := 0;

    while True do
    begin
      LSplitedStr := System.Copy(
        Self.Subject,
        LPrevPos,
        Self.MatchedOffset - LPrevPos);

      LPrevPos := Self.MatchedOffset + Self.MatchedLength;

      if (LSplitedStr <> '') or not (roNotEmpty in FOptions) then
      begin
        Result := Result + [LSplitedStr];
        Inc(I);
      end;

      if ((ACount > 0) and (I >= ACount))
        or (not MatchAgain) then
        Break;
    end;
  end;

  LSplitedStr := System.Copy(Self.Subject, LPrevPos, MaxInt);
  if (LSplitedStr <> '') or not (roNotEmpty in FOptions) then
    Result := Result + [LSplitedStr];
end;

function TRegExExt.Split: TArray<string>;
begin
  Result := Split(-1);
end;

class function TRegExExt.Split(const AInput, APattern: string;
  const AOptions: TRegExOptions; const ACount,
  AStartPos: Integer): TArray<string>;
var
  LRegEx: IRegEx;
begin
  LRegEx := TRegExExt.Create(APattern);
  LRegEx.Subject := AInput;
  LRegEx.StartPos := AStartPos;
  LRegEx.Options := AOptions;

  Result := LRegEx.Split(ACount);
end;

class function TRegExExt.Split(const AInput, APattern: string;
  const AOptions: TRegExOptions; const ACount: Integer): TArray<string>;
begin
  Result := Split(AInput, APattern, AOptions, ACount, 1);
end;

class function TRegExExt.Split(const AInput, APattern: string;
  const AOptions: TRegExOptions): TArray<string>;
begin
  Result := Split(AInput, APattern, AOptions, -1, 1);
end;

class function TRegExExt.Split(const AInput, APattern: string; const ACount,
  AStartPos: Integer): TArray<string>;
begin
  Result := Split(AInput, APattern, [roIgnoreCase], ACount, AStartPos);
end;

class function TRegExExt.Split(const AInput, APattern: string;
  const ACount: Integer): TArray<string>;
begin
  Result := Split(AInput, APattern, ACount, 1);
end;

class function TRegExExt.Split(const AInput, APattern: string): TArray<string>;
begin
  Result := Split(AInput, APattern, -1, 1);
end;

procedure TRegExExt.UpdateOptions;
begin
  // 주의: 더하기만 하면 한 번 켠 옵션이 꺼지지 않는다(생성자가 켠 roIgnoreCase 가 영영 남는다).
  //   우리가 관리하는 넷을 걷어낸 뒤 전체를 다시 만들어 한 번에 대입한다.
  var LOptions := FRegEx.Options - [preCaseLess, preMultiLine, preSingleLine, preExtended];
  if (roIgnoreCase in FOptions) then
  begin
    Include(LOptions, preCaseLess);
  end;

  if (roMultiLine in FOptions) then
  begin
    Include(LOptions, preMultiLine);
  end;

  if (roSingleLine in FOptions) then
  begin
    Include(LOptions, preSingleLine);
  end;

  if (roExtended in FOptions) then
  begin
    Include(LOptions, preExtended);
  end;

  FRegEx.Options := LOptions;
end;

{ the messages in the current language (an rtl unit: registered here, not by a package's Consts unit) }
var
  RegExExtResStrings: array[0..2] of TResStringItem;

initialization
  RegExExtResStrings[0].Res := @SRegExInvalidIndexType; RegExExtResStrings[0].Name := 'SRegExInvalidIndexType';
  RegExExtResStrings[1].Res := @SRegExIndexOutOfBounds; RegExExtResStrings[1].Name := 'SRegExIndexOutOfBounds';
  RegExExtResStrings[2].Res := @SRegExInvalidGroupName; RegExExtResStrings[2].Name := 'SRegExInvalidGroupName';
  RegisterLangStrings('System.RegExExt', RegExExtResStrings);

finalization
  UnregisterLangStrings(RegExExtResStrings);

end.
