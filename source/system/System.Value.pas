unit System.Value;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  System.TypInfo,
  System.Generics.Collections,
  System.DictionaryExt,
  System.Json;
{$ENDREGION}

type
  /// <summary>이름으로 조회한 값이 없을 때 발생하는 예외.</summary>
  EValueNotFound = class(Exception);
  /// <summary>이름으로 조회한 그룹이 없을 때 발생하는 예외.</summary>
  EGroupNotFound = class(Exception);

  /// <summary>대소문자를 구분하지 않는 이름으로 값을 저장하고 형식별로 읽는 인터페이스.</summary>
  /// <remarks>주의: 형식별 설정 메서드와 속성으로 객체가 저장된 이름을 덮어쓰면 기존 객체를 해제하지 않는다.</remarks>
  IValue = interface
    ['{BF5BB787-6517-4FD7-B11B-8C5E6FF8ED5D}']
    {$REGION 'Getter/Setter'}
    /// <summary>지정한 이름의 논리값을 반환하며, 항목이 없으면 EValueNotFound를 발생시킨다.</summary>
    function  GetBoolean(const AName: string): Boolean;
    /// <summary>저장된 이름별 항목 수를 반환한다.</summary>
    function  GetCount: Integer;
    /// <summary>지정한 이름의 고정 소수점 값을 반환하며, 항목이 없으면 EValueNotFound를 발생시킨다.</summary>
    function  GetCurrency(const AName: string): Currency;
    /// <summary>지정한 이름의 날짜와 시간을 반환하며, 항목이 없으면 EValueNotFound를 발생시킨다.</summary>
    function  GetDateTime(const AName: string): TDateTime;
    /// <summary>지정한 이름의 부동 소수점 값을 반환하며, 항목이 없으면 EValueNotFound를 발생시킨다.</summary>
    function  GetExtended(const AName: string): Extended;
    /// <summary>지정한 이름의 부호 있는 64비트 정수를 반환하며, 항목이 없으면 EValueNotFound를 발생시킨다.</summary>
    function  GetInt64(const AName: string): Int64;
    /// <summary>지정한 이름의 32비트 정수를 반환하며, 항목이 없으면 EValueNotFound를 발생시킨다.</summary>
    function  GetInteger(const AName: string): Integer;
    /// <summary>지정한 이름의 객체 참조를 반환하며, 항목이 없으면 EValueNotFound를 발생시킨다.</summary>
    function  GetObject(const AName: string): TObject;
    /// <summary>지정한 이름의 문자열을 반환하며, 항목이 없으면 EValueNotFound를 발생시킨다.</summary>
    function  GetString(const AName: string): string;
    /// <summary>지정한 이름의 부호 없는 64비트 정수를 반환하며, 항목이 없으면 EValueNotFound를 발생시킨다.</summary>
    function  GetUInt64(const AName: string): UInt64;
    /// <summary>지정한 이름에 논리값을 추가하거나 덮어쓴다.</summary>
    procedure SetBoolean(const AName: string; const Value: Boolean);
    /// <summary>지정한 이름에 고정 소수점 값을 추가하거나 덮어쓴다.</summary>
    procedure SetCurrency(const AName: string; const Value: Currency);
    /// <summary>지정한 이름에 날짜와 시간을 추가하거나 덮어쓴다.</summary>
    procedure SetDateTime(const AName: string; const Value: TDateTime);
    /// <summary>지정한 이름에 부동 소수점 값을 추가하거나 덮어쓴다.</summary>
    procedure SetExtended(const AName: string; const Value: Extended);
    /// <summary>지정한 이름에 부호 있는 64비트 정수를 추가하거나 덮어쓴다.</summary>
    procedure SetInt64(const AName: string; const Value: Int64);
    /// <summary>지정한 이름에 32비트 정수를 추가하거나 덮어쓴다.</summary>
    procedure SetInteger(const AName: string; const Value: Integer);
    /// <summary>지정한 이름에 객체 참조를 추가하거나 덮어쓴다.</summary>
    procedure SetObject(const AName: string; const Value: TObject);
    /// <summary>지정한 이름에 문자열을 추가하거나 덮어쓴다.</summary>
    procedure SetString(const AName, Value: string);
    /// <summary>지정한 이름에 부호 없는 64비트 정수를 추가하거나 덮어쓴다.</summary>
    procedure SetUInt64(const AName: string; const Value: UInt64);
    {$ENDREGION}

    /// <summary>지정한 이름에 TValue를 추가하거나 덮어쓰며, 교체되는 객체는 다른 항목에서 참조하지 않으면 해제한다.</summary>
    /// <remarks>주의: 기존 항목과 대소문자만 다른 이름에 다른 값을 쓰면 기존 항목을 별도 참조로 판단해 교체되는 객체를 해제하지 않을 수 있다.</remarks>
    procedure Add(const AName: string; AValue: TValue);
    /// <summary>모든 항목을 비우고, 지정된 콜백을 그 전후에 각각 호출한다.</summary>
    /// <remarks>주의: 항목에 저장된 객체는 해제하지 않는다.</remarks>
    procedure Clear(ABefore: TProc = nil; AAfter: TProc = nil);
    /// <summary>지정한 이름의 항목이 있는지 대소문자를 구분하지 않고 확인한다.</summary>
    function  Exists(const AName: string): Boolean;
    /// <summary>지정한 이름의 항목이 객체 형식이면 True를 반환하며, 항목이 없으면 False를 반환한다.</summary>
    function  IsObject(const AName: string): Boolean;
    /// <summary>지정한 이름의 항목을 제거하며, 항목이 없으면 아무 작업도 하지 않는다.</summary>
    /// <remarks>주의: 제거한 항목에 저장된 객체는 해제하지 않는다.</remarks>
    procedure Remove(const AName: string);
    /// <summary>마지막 저장에 사용한 이름의 대소문자를 유지해 값들을 새 JSON 객체로 변환한다.</summary>
    /// <remarks>주의: 정수, 열거형, 부동 소수점, 문자열 이외의 형식은 생략한다. 반환된 JSON 객체는 호출자가 해제한다.</remarks>
    function  ToJSON: TJsonObject;
    /// <summary>대문자 이름과 값의 문자열 표현을 이름=값 쌍으로 만들고, 각 쌍 뒤에 세미콜론을 붙여 반환한다.</summary>
    function  ToString: string;

    /// <summary>저장된 이름별 항목 수.</summary>
    property Count: Integer read GetCount;
    /// <summary>지정한 이름의 논리값을 읽거나 쓴다.</summary>
    property B[const AName: string]: Boolean read GetBoolean write SetBoolean;
    /// <summary>지정한 이름의 고정 소수점 값을 읽거나 쓴다.</summary>
    property C[const AName: string]: Currency read GetCurrency write SetCurrency;
    /// <summary>지정한 이름의 날짜와 시간을 읽거나 쓴다.</summary>
    property D[const AName: string]: TDateTime read GetDateTime write SetDateTime;
    /// <summary>지정한 이름의 부동 소수점 값을 읽거나 쓴다.</summary>
    property E[const AName: string]: Extended read GetExtended write SetExtended;
    /// <summary>지정한 이름의 32비트 정수를 읽거나 쓴다.</summary>
    property I[const AName: string]: Integer read GetInteger write SetInteger;
    /// <summary>지정한 이름의 부호 있는 64비트 정수를 읽거나 쓴다.</summary>
    property L[const AName: string]: Int64 read GetInt64 write SetInt64;
    /// <summary>지정한 이름의 객체 참조를 읽거나 쓴다.</summary>
    property O[const AName: string]: TObject read GetObject write SetObject;
    /// <summary>지정한 이름의 문자열을 읽거나 쓴다.</summary>
    property S[const AName: string]: string read GetString write SetString;
    /// <summary>지정한 이름의 부호 없는 64비트 정수를 읽거나 쓴다.</summary>
    property U[const AName: string]: UInt64 read GetUInt64 write SetUInt64;
  end;

  /// <summary>대소문자를 구분하지 않는 이름으로 값을 저장하며, 소멸할 때 저장된 객체를 해제한다.</summary>
  /// <remarks>주의: 형식별 설정 메서드와 속성으로 객체가 저장된 이름을 덮어쓰면 기존 객체를 해제하지 않는다.</remarks>
  TValueObject = class(TInterfacedObject, IValue)
  strict private
    FItems: IMap<string, TValue>;
    /// <summary>
    ///   대문자 키 → 마지막으로 쓴 원래 이름. 조회는 대소문자를 무시하지만(FItems), JSON 으로 내보낼 때는 원래 이름을
    ///   살린다 — 대문자로 내보내면({"ID":…}) JSON 쪽(대소문자 구분)에서 키를 못 찾는다.
    /// </summary>
    FNames: TDictionary<string, string>;
    procedure Remember(const AName: string);
  private
    {$REGION 'Getter/Setter'}
    function  GetBoolean(const AName: string): Boolean;
    function  GetCount: Integer;
    function  GetCurrency(const AName: string): Currency;
    function  GetDateTime(const AName: string): TDateTime;
    function  GetExtended(const AName: string): Extended;
    function  GetInt64(const AName: string): Int64;
    function  GetInteger(const AName: string): Integer;
    function  GetObject(const AName: string): TObject;
    function  GetString(const AName: string): string;
    function  GetUInt64(const AName: string): UInt64;
    procedure SetBoolean(const AName: string; const Value: Boolean);
    procedure SetCurrency(const AName: string; const Value: Currency);
    procedure SetDateTime(const AName: string; const Value: TDateTime);
    procedure SetExtended(const AName: string; const Value: Extended);
    procedure SetInt64(const AName: string; const Value: Int64);
    procedure SetInteger(const AName: string; const Value: Integer);
    procedure SetObject(const AName: string; const Value: TObject);
    procedure SetString(const AName, Value: string);
    procedure SetUInt64(const AName: string; const Value: UInt64);
    {$ENDREGION}
  public
    constructor Create; virtual;
    destructor Destroy; override;

    /// <summary>빈 TValue를 생성해 참조 카운트로 관리되는 IValue로 반환한다.</summary>
    class function New: IValue; static;

    /// <summary>지정한 이름에 TValue를 추가하거나 덮어쓰며, 교체되는 객체는 다른 항목에서 참조하지 않으면 해제한다.</summary>
    /// <remarks>주의: 기존 항목과 대소문자만 다른 이름에 다른 값을 쓰면 기존 항목을 별도 참조로 판단해 교체되는 객체를 해제하지 않을 수 있다.</remarks>
    procedure Add(const AName: string; AValue: TValue);
    /// <summary>모든 항목을 비우고, 지정된 콜백을 그 전후에 각각 호출한다.</summary>
    /// <remarks>주의: 항목에 저장된 객체는 해제하지 않는다.</remarks>
    procedure Clear(ABefore: TProc = nil; AAfter: TProc = nil);
    /// <summary>지정한 이름의 항목이 있는지 대소문자를 구분하지 않고 확인한다.</summary>
    function  Exists(const AName: string): Boolean;
    /// <summary>지정한 이름의 항목이 객체 형식이면 True를 반환하며, 항목이 없으면 False를 반환한다.</summary>
    function  IsObject(const AName: string): Boolean;
    /// <summary>지정한 이름의 항목을 제거하며, 항목이 없으면 아무 작업도 하지 않는다.</summary>
    /// <remarks>주의: 제거한 항목에 저장된 객체는 해제하지 않는다.</remarks>
    procedure Remove(const AName: string);
    /// <summary>마지막 저장에 사용한 이름의 대소문자를 유지해 값들을 새 JSON 객체로 변환한다.</summary>
    /// <remarks>주의: 정수, 열거형, 부동 소수점, 문자열 이외의 형식은 생략한다. 반환된 JSON 객체는 호출자가 해제한다.</remarks>
    function  ToJSON: TJsonObject;
    /// <summary>대문자 이름과 값의 문자열 표현을 이름=값 쌍으로 만들고, 각 쌍 뒤에 세미콜론을 붙여 반환한다.</summary>
    function  ToString: string; override;

    /// <summary>저장된 이름별 항목 수.</summary>
    property Count: Integer read GetCount;

    // Data Access Properties
    /// <summary>지정한 이름의 논리값을 읽거나 쓴다.</summary>
    property B[const AName: string]: Boolean read GetBoolean write SetBoolean;
    /// <summary>지정한 이름의 고정 소수점 값을 읽거나 쓴다.</summary>
    property C[const AName: string]: Currency read GetCurrency write SetCurrency;
    /// <summary>지정한 이름의 날짜와 시간을 읽거나 쓴다.</summary>
    property D[const AName: string]: TDateTime read GetDateTime write SetDateTime;
    /// <summary>지정한 이름의 부동 소수점 값을 읽거나 쓴다.</summary>
    property E[const AName: string]: Extended read GetExtended write SetExtended;
    /// <summary>지정한 이름의 32비트 정수를 읽거나 쓴다.</summary>
    property I[const AName: string]: Integer read GetInteger write SetInteger;
    /// <summary>지정한 이름의 부호 있는 64비트 정수를 읽거나 쓴다.</summary>
    property L[const AName: string]: Int64 read GetInt64 write SetInt64;
    /// <summary>지정한 이름의 객체 참조를 읽거나 쓴다.</summary>
    property O[const AName: string]: TObject read GetObject write SetObject;
    /// <summary>지정한 이름의 문자열을 읽거나 쓴다.</summary>
    property S[const AName: string]: string read GetString write SetString;
    /// <summary>지정한 이름의 부호 없는 64비트 정수를 읽거나 쓴다.</summary>
    property U[const AName: string]: UInt64 read GetUInt64 write SetUInt64;
  end;

  /// <summary>
  ///   TValues 딕셔너리(doOwnsValues)가 소유하는 TValueObject 전용 서브클래스.
  ///   TValueObject 는 TInterfacedObject(참조 카운트) 이므로, 소유 딕셔너리가 값을 Free 하는 동시에
  ///   누군가 IValue 인터페이스로 참조하면 조기/이중 해제가 발생한다. 이 서브클래스는
  ///   _AddRef/_Release 를 무력화(-1)하여 딕셔너리를 유일 소유자로 만든다.
  ///   (독립적으로 인터페이스 수명관리가 필요한 곳은 여전히 TValueObject 를 그대로 사용한다.)
  ///   IValue 를 다시 명시(re-list)해야 새 인터페이스 메서드 테이블이 이 클래스의
  ///   _AddRef/_Release 에 바인딩된다.
  /// </summary>
  TOwnedValue = class(TValueObject, IValue)
  protected
    function _AddRef: Integer; {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF};
    function _Release: Integer; {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF};
  end;

  /// <summary>대소문자를 구분하지 않는 그룹 이름으로 값 집합을 관리하는 인터페이스.</summary>
  /// <remarks>주의: 그룹의 형식별 속성이나 설정 메서드로 객체가 저장된 항목을 덮어쓰면 기존 객체를 해제하지 않는다.</remarks>
  IValues = interface
    ['{71F2456C-5B8F-43CF-B200-2D21D5883368}']
    {$REGION 'Getter/Setter'}
    /// <summary>지정한 그룹에서 이름에 해당하는 논리값을 읽는다.</summary>
    function  GetBoolean(const AGroupName, AValueName: string): Boolean;
    /// <summary>등록된 그룹 수를 반환한다.</summary>
    function  GetCount: Integer;
    /// <summary>지정한 그룹에서 이름에 해당하는 날짜와 시간을 읽는다.</summary>
    function  GetDateTime(const AGroupName, AValueName: string): TDateTime;
    /// <summary>지정한 그룹에서 이름에 해당하는 부동 소수점 값을 읽는다.</summary>
    function  GetExtended(const AGroupName, AValueName: string): Extended;
    /// <summary>저장소가 소유한 그룹을 이름으로 반환하며, 그룹이 없으면 EGroupNotFound를 발생시킨다.</summary>
    function  GetGroup(const AName: string): TValueObject;
    /// <summary>지정한 그룹에서 이름에 해당하는 부호 있는 64비트 정수를 읽는다.</summary>
    function  GetInt64(const AGroupName, AValueName: string): Int64;
    /// <summary>지정한 그룹에서 이름에 해당하는 32비트 정수를 읽는다.</summary>
    function  GetInteger(const AGroupName, AValueName: string): Integer;
    /// <summary>지정한 그룹에서 이름에 해당하는 객체 참조를 읽는다.</summary>
    function  GetObject(const AGroupName, AValueName: string): TObject;
    /// <summary>대문자로 저장된 그룹 이름의 배열을 반환한다.</summary>
    function  GetGroupNames: TArray<string>;
    /// <summary>지정한 그룹에서 이름에 해당하는 문자열을 읽는다.</summary>
    function  GetString(const AGroupName, AValueName: string): string;
    /// <summary>이미 등록된 그룹의 지정한 이름에 논리값을 추가하거나 덮어쓴다.</summary>
    procedure SetBoolean(const AGroupName, AValueName: string; const Value: Boolean);
    /// <summary>이미 등록된 그룹의 지정한 이름에 날짜와 시간을 추가하거나 덮어쓴다.</summary>
    procedure SetDateTime(const AGroupName, AValueName: string; const Value: TDateTime);
    /// <summary>이미 등록된 그룹의 지정한 이름에 부동 소수점 값을 추가하거나 덮어쓴다.</summary>
    procedure SetExtended(const AGroupName, AValueName: string; const Value: Extended);
    /// <summary>이미 등록된 그룹의 지정한 이름에 부호 있는 64비트 정수를 추가하거나 덮어쓴다.</summary>
    procedure SetInt64(const AGroupName, AValueName: string; const Value: Int64);
    /// <summary>이미 등록된 그룹의 지정한 이름에 32비트 정수를 추가하거나 덮어쓴다.</summary>
    procedure SetInteger(const AGroupName, AValueName: string; const Value: Integer);
    /// <summary>이미 등록된 그룹의 지정한 이름에 객체 참조를 추가하거나 덮어쓴다.</summary>
    procedure SetObject(const AGroupName, AValueName: string; const Value: TObject);
    /// <summary>이미 등록된 그룹의 지정한 이름에 문자열을 추가하거나 덮어쓴다.</summary>
    procedure SetString(const AGroupName, AValueName, Value: string);
    {$ENDREGION}

    /// <summary>지정한 이름으로 새 빈 그룹을 등록하고 저장소 소유의 그룹을 반환한다.</summary>
    /// <remarks>주의: 같은 이름의 그룹이 있으면 기존 그룹을 해제하고 새 그룹으로 교체한다.</remarks>
    function  Add(const AName: string): TValueObject;
    /// <summary>등록된 모든 그룹을 제거하고 각 그룹을 해제한다.</summary>
    procedure Clear;
    /// <summary>지정한 이름의 그룹이 있는지 대소문자를 구분하지 않고 확인한다.</summary>
    function  Exists(const AName: string): Boolean;
    /// <summary>지정한 이름의 그룹을 제거하고 해제하며, 그룹이 없으면 아무 작업도 하지 않는다.</summary>
    procedure Remove(const AName: string);

    /// <summary>등록된 그룹 수.</summary>
    property Count: Integer read GetCount;
    /// <summary>저장소가 소유한 그룹을 이름으로 반환하며, 그룹이 없으면 EGroupNotFound를 발생시킨다.</summary>
    property Group[const AGroupName: string]: TValueObject read GetGroup;
    /// <summary>대문자로 저장된 그룹 이름의 배열.</summary>
    property GroupNames: TArray<string> read GetGroupNames;

    /// <summary>지정한 그룹에서 이름에 해당하는 논리값을 읽거나 쓴다.</summary>
    property B[const AGroupName, AValueName: string]: Boolean read GetBoolean write SetBoolean;
    /// <summary>지정한 그룹에서 이름에 해당하는 날짜와 시간을 읽거나 쓴다.</summary>
    property D[const AGroupName, AValueName: string]: TDateTime read GetDateTime write SetDateTime;
    /// <summary>지정한 그룹에서 이름에 해당하는 부동 소수점 값을 읽거나 쓴다.</summary>
    property E[const AGroupName, AValueName: string]: Extended read GetExtended write SetExtended;
    /// <summary>지정한 그룹에서 이름에 해당하는 32비트 정수를 읽거나 쓴다.</summary>
    property I[const AGroupName, AValueName: string]: Integer read GetInteger write SetInteger;
    /// <summary>지정한 그룹에서 이름에 해당하는 부호 있는 64비트 정수를 읽거나 쓴다.</summary>
    property L[const AGroupName, AValueName: string]: Int64 read GetInt64 write SetInt64;
    /// <summary>지정한 그룹에서 이름에 해당하는 객체 참조를 읽거나 쓴다.</summary>
    property O[const AGroupName, AValueName: string]: TObject read GetObject write SetObject;
    /// <summary>지정한 그룹에서 이름에 해당하는 문자열을 읽거나 쓴다.</summary>
    property S[const AGroupName, AValueName: string]: string read GetString write SetString;
  end;

  /// <summary>이름별 값 집합을 소유하고 그룹과 항목 이름으로 값에 접근한다.</summary>
  /// <remarks>주의: 그룹의 형식별 속성이나 설정 메서드로 객체가 저장된 항목을 덮어쓰면 기존 객체를 해제하지 않는다.</remarks>
  TValues = class(TInterfacedObject, IValues)
  strict private
    FItems: IMap<string, TValueObject>;
  private
    {$REGION 'Getter/Setter'}
    function  GetBoolean(const AGroupName, AValueName: string): Boolean;
    function  GetCount: Integer;
    function  GetDateTime(const AGroupName, AValueName: string): TDateTime;
    function  GetExtended(const AGroupName, AValueName: string): Extended;
    function  GetGroup(const AName: string): TValueObject;
    function  GetGroupNames: TArray<string>;
    function  GetInt64(const AGroupName, AValueName: string): Int64;
    function  GetInteger(const AGroupName, AValueName: string): Integer;
    function  GetObject(const AGroupName, AValueName: string): TObject;
    function  GetString(const AGroupName, AValueName: string): string;
    procedure SetBoolean(const AGroupName, AValueName: string; const Value: Boolean);
    procedure SetDateTime(const AGroupName, AValueName: string; const Value: TDateTime);
    procedure SetExtended(const AGroupName, AValueName: string; const Value: Extended);
    procedure SetInt64(const AGroupName, AValueName: string; const Value: Int64);
    procedure SetInteger(const AGroupName, AValueName: string; const Value: Integer);
    procedure SetObject(const AGroupName, AValueName: string; const Value: TObject);
    procedure SetString(const AGroupName, AValueName, Value: string);
    {$ENDREGION}
  public
    constructor Create; virtual;
    destructor Destroy; override;

    /// <summary>지정한 이름으로 새 빈 그룹을 등록하고 저장소 소유의 그룹을 반환한다.</summary>
    /// <remarks>주의: 같은 이름의 그룹이 있으면 기존 그룹을 해제하고 새 그룹으로 교체한다.</remarks>
    function  Add(const AName: string): TValueObject;
    /// <summary>등록된 모든 그룹을 제거하고 각 그룹을 해제한다.</summary>
    procedure Clear;
    /// <summary>지정한 이름의 그룹이 있는지 대소문자를 구분하지 않고 확인한다.</summary>
    function  Exists(const AName: string): Boolean;
    /// <summary>지정한 이름의 그룹을 제거하고 해제하며, 그룹이 없으면 아무 작업도 하지 않는다.</summary>
    procedure Remove(const AName: string);

    /// <summary>등록된 그룹 수.</summary>
    property Count: Integer read GetCount;
    /// <summary>저장소가 소유한 그룹을 이름으로 반환하며, 그룹이 없으면 EGroupNotFound를 발생시킨다.</summary>
    property Group[const AGroupName: string]: TValueObject read GetGroup;
    /// <summary>대문자로 저장된 그룹 이름의 배열.</summary>
    property GroupNames: TArray<string> read GetGroupNames;

    /// <summary>지정한 그룹에서 이름에 해당하는 논리값을 읽거나 쓴다.</summary>
    property B[const AGroupName, AValueName: string]: Boolean read GetBoolean write SetBoolean;
    /// <summary>지정한 그룹에서 이름에 해당하는 날짜와 시간을 읽거나 쓴다.</summary>
    property D[const AGroupName, AValueName: string]: TDateTime read GetDateTime write SetDateTime;
    /// <summary>지정한 그룹에서 이름에 해당하는 부동 소수점 값을 읽거나 쓴다.</summary>
    property E[const AGroupName, AValueName: string]: Extended read GetExtended write SetExtended;
    /// <summary>지정한 그룹에서 이름에 해당하는 32비트 정수를 읽거나 쓴다.</summary>
    property I[const AGroupName, AValueName: string]: Integer read GetInteger write SetInteger;
    /// <summary>지정한 그룹에서 이름에 해당하는 부호 있는 64비트 정수를 읽거나 쓴다.</summary>
    property L[const AGroupName, AValueName: string]: Int64 read GetInt64 write SetInt64;
    /// <summary>지정한 그룹에서 이름에 해당하는 객체 참조를 읽거나 쓴다.</summary>
    property O[const AGroupName, AValueName: string]: TObject read GetObject write SetObject;
    /// <summary>지정한 그룹에서 이름에 해당하는 문자열을 읽거나 쓴다.</summary>
    property S[const AGroupName, AValueName: string]: string read GetString write SetString;
  end;

implementation

{$REGION 'TValueObject'}

constructor TValueObject.Create;
begin
  FItems := TStringMap<TValue>.Create;
end;

destructor TValueObject.Destroy;
var
  LFreed: TInterfacedSet<TObject>;
begin
  // 변수가 Object인 경우 메모리에서 해제한다.
  // 동일한 객체 포인터가 여러 키에 저장되어 있을 수 있으므로 중복 해제를 막기 위해 이미 해제한 포인터를 추적한다.
  LFreed := TInterfacedSet<TObject>.Create;
  try
    FItems.ForEach(
      procedure(LPair: TPair<string, TValue>)
      begin
        if LPair.Value.IsObject then
        begin
          var LObj := LPair.Value.AsObject;
          if Assigned(LObj) and LFreed.Add(LObj) then
          begin
            LObj.Free;
          end;
        end;
      end
    );
  finally
    LFreed.Free;
  end;
  FNames.Free;

  inherited;
end;

procedure TValueObject.Add(const AName: string; AValue: TValue);
var
  LOldObj: TObject;
  LAliased: Boolean;
begin
  // 같은 키에 객체가 이미 저장되어 있고 새 값이 그 객체와 다르면, 덮어쓰기 전에 기존 객체를 해제한다 (메모리 누수 방지)
  var LOld: TValue;
  if FItems.Get(AName, LOld) and LOld.IsObject then
  begin
    LOldObj := LOld.AsObject;
    if Assigned(LOldObj) and (not (AValue.IsObject and (AValue.AsObject = LOldObj))) then
    begin
      // 동일 객체가 다른 키에도 저장돼 있으면 해제하지 않는다.
      // (앨리어싱된 객체를 해제하면 다른 키가 dangling → 이후 UAF/이중해제. Destroy 의 LFreed 추적과 대칭)
      LAliased := False;
      FItems.ForEach(
        procedure(LPair: TPair<string, TValue>)
        begin
          if (not LAliased) and (LPair.Key <> AName) and LPair.Value.IsObject
             and (LPair.Value.AsObject = LOldObj) then
          begin
            LAliased := True;
          end;
        end
      );

      if not LAliased then
      begin
        LOldObj.Free;
      end;
    end;
  end;

  Remember(AName);
  FItems.Add(AName, AValue);
end;

procedure TValueObject.Remember(const AName: string);
begin
  if FNames = nil then
    FNames := TDictionary<string, string>.Create;
  FNames.AddOrSetValue(AName.ToUpper, AName);
end;

procedure TValueObject.Clear(ABefore: TProc; AAfter: TProc);
begin
  if Assigned(ABefore) then
    ABefore();

  FItems.Clear;
  if FNames <> nil then
    FNames.Clear;

  if Assigned(AAfter) then
    AAfter();
end;

function TValueObject.Exists(const AName: string): Boolean;
begin
  Result := FItems.Exists(AName);
end;

function TValueObject.GetBoolean(const AName: string): Boolean;
begin
  var LValue: TValue;
  if FItems.Get(AName, LValue) then
    Result := LValue.AsBoolean
  else
    raise EValueNotFound.CreateFmt('Value not found: %s', [AName]);
end;

function TValueObject.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TValueObject.GetCurrency(const AName: string): Currency;
begin
  var LValue: TValue;
  if FItems.Get(AName, LValue) then
    Result := LValue.AsCurrency
  else
    raise EValueNotFound.CreateFmt('Value not found: %s', [AName]);
end;

function TValueObject.GetDateTime(const AName: string): TDateTime;
begin
  var LValue: TValue;
  if FItems.Get(AName, LValue) then
    Result := LValue.AsExtended
  else
    raise EValueNotFound.CreateFmt('Value not found: %s', [AName]);
end;

function TValueObject.GetExtended(const AName: string): Extended;
begin
  var LValue: TValue;
  if FItems.Get(AName, LValue) then
    Result := LValue.AsExtended
  else
    raise EValueNotFound.CreateFmt('Value not found: %s', [AName]);
end;

function TValueObject.GetInt64(const AName: string): Int64;
begin
  var LValue: TValue;
  if FItems.Get(AName, LValue) then
    Result := LValue.AsInt64
  else
    raise EValueNotFound.CreateFmt('Value not found: %s', [AName]);
end;

function TValueObject.GetInteger(const AName: string): Integer;
begin
  var LValue: TValue;
  if FItems.Get(AName, LValue) then
    Result := LValue.AsInteger
  else
    raise EValueNotFound.CreateFmt('Value not found: %s', [AName]);
end;

function TValueObject.GetObject(const AName: string): TObject;
begin
  var LValue: TValue;
  if FItems.Get(AName, LValue) then
    Result := LValue.AsObject
  else
    raise EValueNotFound.CreateFmt('Value not found: %s', [AName]);
end;

function TValueObject.GetString(const AName: string): string;
begin
  var LValue: TValue;
  if FItems.Get(AName, LValue) then
    Result := LValue.AsString
  else
    raise EValueNotFound.CreateFmt('Value not found: %s', [AName]);
end;

function TValueObject.GetUInt64(const AName: string): UInt64;
begin
  var LValue: TValue;
  if FItems.Get(AName, LValue) then
    Result := LValue.AsUInt64
  else
    raise EValueNotFound.CreateFmt('Value not found: %s', [AName]);
end;

function TValueObject.IsObject(const AName: string): Boolean;
begin
  var LValue: TValue;
  Result := False;
  if FItems.Get(AName, LValue) then
    Result := LValue.IsObject;
end;

class function TValueObject.New: IValue;
begin
  Result := TValueObject.Create;
end;

procedure TValueObject.Remove(const AName: string);
begin
  FItems.Remove(AName);
  if FNames <> nil then
    FNames.Remove(AName.ToUpper);
end;

procedure TValueObject.SetBoolean(const AName: string; const Value: Boolean);
begin
  Remember(AName);
  FItems.Add(AName, Value);
end;

procedure TValueObject.SetCurrency(const AName: string; const Value: Currency);
begin
  Remember(AName);
  FItems.Add(AName, Value);
end;

procedure TValueObject.SetDateTime(const AName: string; const Value: TDateTime);
begin
  Remember(AName);
  FItems.Add(AName, Value);
end;

procedure TValueObject.SetExtended(const AName: string; const Value: Extended);
begin
  Remember(AName);
  FItems.Add(AName, Value);
end;

procedure TValueObject.SetInt64(const AName: string; const Value: Int64);
begin
  Remember(AName);
  FItems.Add(AName, Value);
end;

procedure TValueObject.SetInteger(const AName: string; const Value: Integer);
begin
  Remember(AName);
  FItems.Add(AName, Value);
end;

procedure TValueObject.SetObject(const AName: string; const Value: TObject);
begin
  Remember(AName);
  FItems.Add(AName, Value);
end;

procedure TValueObject.SetString(const AName, Value: string);
begin
  Remember(AName);
  FItems.Add(AName, Value);
end;

procedure TValueObject.SetUInt64(const AName: string; const Value: UInt64);
begin
  Remember(AName);
  FItems.Add(AName, Value);
end;

function TValueObject.ToJSON: TJsonObject;
var
  LResult: TJSONObject;
begin
  LResult := TJsonObject.Create;
  FItems.ForEach(
    procedure(LPair: TPair<string, TValue>)
    begin
      var LKey := LPair.Key;
      if (FNames <> nil) and FNames.ContainsKey(LKey.ToUpper) then
        LKey := FNames[LKey.ToUpper];
      case LPair.Value.Kind of
        tkInteger, tkEnumeration:
          if LPair.Value.TypeInfo = TypeInfo(Boolean) then
            LResult.B[LKey] := LPair.Value.AsBoolean
          else
            LResult.I[LKey] := LPair.Value.AsInteger;
        tkInt64:
          LResult.L[LKey] := LPair.Value.AsInt64;
        tkFloat:
          LResult.F[LKey] := LPair.Value.AsExtended;
        tkString, tkLString, tkWString, tkUString:
          LResult.S[LKey] := LPair.Value.AsString;
      end;
    end
  );

  Result := LResult;
end;

function TValueObject.ToString: string;
var
  LBuilder: TStringBuilder;
begin
  LBuilder := TStringBuilder.Create;
  try
    FItems.ForEach(
      procedure(LPair: TPair<string, TValue>)
      begin
        LBuilder.Append(Format('%s=%s;', [LPair.Key, LPair.Value.ToString]));
      end
    );
    Result := LBuilder.ToString;
  finally
    LBuilder.Free;
  end;
end;

{$ENDREGION}

{$REGION 'TOwnedValue'}

function TOwnedValue._AddRef: Integer;
begin
  { 참조 카운트 무력화 — 소유 딕셔너리(doOwnsValues)가 유일 소유자 }
  Result := -1;
end;

function TOwnedValue._Release: Integer;
begin
  { 참조 카운트 무력화 — 인터페이스 참조가 해제해도 객체를 Free 하지 않음 }
  Result := -1;
end;

{$ENDREGION}

{$REGION 'TValues'}

constructor TValues.Create;
begin
  inherited;

  Fitems := TStringMap<TValueObject>.Create([doOwnsValues]);
end;

destructor TValues.Destroy;
begin
  inherited;
end;

function TValues.Add(const AName: string): TValueObject;
begin
  { doOwnsValues 딕셔너리가 소유하므로 참조 카운트 없는 TOwnedValue 로 생성(조기/이중 해제 방지) }
  Result := TOwnedValue.Create;
  FItems.Add(AName, Result);
end;

procedure TValues.Clear;
begin
  FItems.Clear;
end;

function TValues.Exists(const AName: string): Boolean;
begin
  Result := FItems.Exists(AName);
end;

function TValues.GetBoolean(const AGroupName, AValueName: string): Boolean;
begin
  Result := GetGroup(AGroupName).B[AValueName];
end;

function TValues.GetCount: Integer;
begin
  Result := FItems.Count;
end;

function TValues.GetDateTime(const AGroupName, AValueName: string): TDateTime;
begin
  Result := GetGroup(AGroupName).d[AValueName];
end;

function TValues.GetExtended(const AGroupName, AValueName: string): Extended;
begin
  Result := GetGroup(AGroupName).E[AValueName];
end;

function TValues.GetGroup(const AName: string): TValueObject;
begin
  if not FItems.Get(AName, Result) then
    raise EGroupNotFound.CreateFmt('Group not found: %s', [AName]);
end;

function TValues.GetGroupNames: TArray<string>;
begin
  Result := FItems.Keys;
end;

function TValues.GetInt64(const AGroupName, AValueName: string): Int64;
begin
  Result := GetGroup(AGroupName).L[AValueName];
end;

function TValues.GetInteger(const AGroupName, AValueName: string): Integer;
begin
  Result := GetGroup(AGroupName).I[AValueName];
end;

function TValues.GetObject(const AGroupName, AValueName: string): TObject;
begin
  Result := GetGroup(AGroupName).O[AValueName];
end;

function TValues.GetString(const AGroupName, AValueName: string): string;
begin
  Result := GetGroup(AGroupName).S[AValueName];
end;

procedure TValues.Remove(const AName: string);
begin
  FItems.Remove(AName.ToLower());
end;

procedure TValues.SetBoolean(const AGroupName, AValueName: string; const Value: Boolean);
begin
  GetGroup(AGroupName).B[AValueName] := Value;
end;

procedure TValues.SetDateTime(const AGroupName, AValueName: string; const Value: TDateTime);
begin
  GetGroup(AGroupName).d[AValueName] := Value;
end;

procedure TValues.SetExtended(const AGroupName, AValueName: string; const Value: Extended);
begin
  GetGroup(AGroupName).E[AValueName] := Value;
end;

procedure TValues.SetInt64(const AGroupName, AValueName: string; const Value: Int64);
begin
  GetGroup(AGroupName).L[AValueName] := Value;
end;

procedure TValues.SetInteger(const AGroupName, AValueName: string; const Value: Integer);
begin
  GetGroup(AGroupName).I[AValueName] := Value;
end;

procedure TValues.SetObject(const AGroupName, AValueName: string; const Value: TObject);
begin
  GetGroup(AGroupName).O[AValueName] := Value;
end;

procedure TValues.SetString(const AGroupName, AValueName, Value: string);
begin
  GetGroup(AGroupName).S[AValueName] := Value;
end;

{$ENDREGION}

end.
