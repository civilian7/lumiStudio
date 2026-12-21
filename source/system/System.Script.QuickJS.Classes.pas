unit System.Script.QuickJS.Classes;

/// <summary>
///   QuickJS 고수준 래퍼 클래스
/// </summary>
/// <remarks>
///   TQuickJSRuntime, TQuickJSContext, TQuickJSValue를 제공하여
///   자동 메모리 관리와 Delphi 친화적 API를 구현합니다.
/// </remarks>

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Script.QuickJS.Api;
{$ENDREGION}

resourcestring
  SQuickJSAsFloatConvertFailedPrefix = 'JS 값을 Double로 변환할 수 없습니다: ';
  SQuickJSAsInt64ConvertFailedPrefix = 'JS 값을 Int64로 변환할 수 없습니다: ';
  SQuickJSAsIntegerConvertFailedPrefix = 'JS 값을 Integer로 변환할 수 없습니다: ';
  SQuickJSAsStringConvertFailedPrefix = 'JS 값을 문자열로 변환할 수 없습니다: ';
  SQuickJSNewRuntimeFailed = 'JS_NewRuntime 실패';
  SQuickJSNewContextFailed = 'JS_NewContext 실패';
  SQuickJSJsonStringifyFailed = 'JSON stringify 실패';

type
  IQuickJSRuntime = interface;
  IQuickJSContext = interface;
  TQuickJSRuntime = class;
  TQuickJSContext = class;

  // -------------------------------------------------------------------------
  //  TQuickJSValue — JSValue를 감싸는 record
  // -------------------------------------------------------------------------

  /// <summary>JS 값 하나를 감싸는 record. 값은 만든 컨텍스트에 묶이므로 그 컨텍스트가 살아 있는 동안만 쓴다.</summary>
  TQuickJSValue = record
  private
    FCtx: PJSContext;
    FValue: JSValue;
  public
    /// <summary>
    ///   레코드를 빈 상태(컨텍스트 없음, undefined)로 초기화합니다.
    /// </summary>
    class operator Initialize(out ADest: TQuickJSValue);

    /// <summary>
    ///   소유한 JSValue 참조를 자동으로 해제합니다 (스코프 종료 시).
    /// </summary>
    class operator Finalize(var ADest: TQuickJSValue);

    /// <summary>
    ///   복사 시 대상의 기존 참조를 해제하고 원본을 Dup 하여 안전하게 복제합니다.
    /// </summary>
    class operator Assign(var ADest: TQuickJSValue; const [ref] ASrc: TQuickJSValue);

    /// <summary>
    ///   내부 JSValue를 반환합니다.
    /// </summary>
    property RawValue: JSValue read FValue;

    /// <summary>
    ///   내부 PJSContext를 반환합니다.
    /// </summary>
    property Context: PJSContext read FCtx;

    /// <summary>
    ///   Integer 값을 추출합니다.
    /// </summary>
    function AsInteger: Integer;

    /// <summary>
    ///   Int64 값을 추출합니다.
    /// </summary>
    function AsInt64: Int64;

    /// <summary>
    ///   Double 값을 추출합니다.
    /// </summary>
    function AsFloat: Double;

    /// <summary>
    ///   문자열 값을 추출합니다.
    /// </summary>
    function AsString: string;

    /// <summary>
    ///   Boolean 값을 추출합니다.
    /// </summary>
    function AsBool: Boolean;

    /// <summary>
    ///   null 여부를 확인합니다.
    /// </summary>
    function IsNull: Boolean;

    /// <summary>
    ///   undefined 여부를 확인합니다.
    /// </summary>
    function IsUndefined: Boolean;

    /// <summary>
    ///   exception 여부를 확인합니다.
    /// </summary>
    function IsException: Boolean;

    /// <summary>
    ///   object 여부를 확인합니다.
    /// </summary>
    function IsObject: Boolean;

    /// <summary>
    ///   array 여부를 확인합니다.
    /// </summary>
    function IsArray: Boolean;

    /// <summary>
    ///   string 여부를 확인합니다.
    /// </summary>
    function IsString: Boolean;

    /// <summary>
    ///   number 여부를 확인합니다.
    /// </summary>
    function IsNumber: Boolean;

    /// <summary>
    ///   boolean 여부를 확인합니다.
    /// </summary>
    function IsBool: Boolean;

    /// <summary>
    ///   이름으로 프로퍼티를 가져옵니다.
    /// </summary>
    /// <param name="AName">
    ///   프로퍼티 이름
    /// </param>
    function GetProperty(const AName: string): TQuickJSValue;

    /// <summary>
    ///   이름으로 프로퍼티를 설정합니다.
    /// </summary>
    /// <param name="AName">
    ///   프로퍼티 이름
    /// </param>
    /// <param name="AValue">
    ///   설정할 값
    /// </param>
    procedure SetProperty(const AName: string; const AValue: TQuickJSValue);

    /// <summary>
    ///   인덱스로 프로퍼티를 가져옵니다.
    /// </summary>
    /// <param name="AIndex">
    ///   인덱스
    /// </param>
    function GetPropertyByIndex(AIndex: UInt32): TQuickJSValue;

    /// <summary>
    ///   인덱스로 프로퍼티를 설정합니다.
    /// </summary>
    /// <param name="AIndex">
    ///   인덱스
    /// </param>
    /// <param name="AValue">
    ///   설정할 값
    /// </param>
    procedure SetPropertyByIndex(AIndex: UInt32; const AValue: TQuickJSValue);

    /// <summary>
    ///   소유한 JSValue 참조를 즉시 해제합니다. 호출 후에는 빈 상태가 되며,
    ///   스코프 종료 시 Finalize가 다시 해제하지 않습니다.
    ///   (managed record 이므로 명시적 호출은 선택 사항입니다.)
    /// </summary>
    procedure Free;

    /// <summary>
    ///   JS_DupValue를 호출하여 복제본을 반환합니다.
    /// </summary>
    function Dup: TQuickJSValue;
  end;

  // -------------------------------------------------------------------------
  //  EQuickJSException
  // -------------------------------------------------------------------------

  /// <summary>JS 실행 중 발생한 예외나 QuickJS 호출 실패를 나타낸다.</summary>
  EQuickJSException = class(Exception);

  // -------------------------------------------------------------------------
  //  IQuickJSRuntime
  // -------------------------------------------------------------------------

  /// <summary>QuickJS 런타임 인터페이스. 메모리·스택 한도, 실행 시간 제한, 대기 job 실행, 전역 함수 등록을 맡는다.</summary>
  IQuickJSRuntime = interface
    ['{A1B2C3D4-E5F6-7890-ABCD-EF1234567890}']
    /// <summary>대기 중인 job 하나를 실행한다. job 이 실행되었으면 True, 남은 job 이 없으면 False 를 돌려준다. 주의: job 이 던진 예외는 호출자에게 전달되지 않고 버려진다.</summary>
    function  ExecutePendingJob: Boolean;
    /// <summary>원시 런타임 핸들(PJSRuntime)을 돌려준다.</summary>
    function  GetHandle: PJSRuntime;
    /// <summary>RegisterFunction 으로 등록된 전역 함수를 ACtx 의 글로벌 객체에 설치한다. 컨텍스트 생성 시 자동으로 호출된다.</summary>
    procedure InstallFunctions(ACtx: PJSContext);
    /// <summary>ES 모듈 로더를 런타임에 설치한다.</summary>
    procedure InstallModuleLoader;
    /// <summary>실행을 기다리는 job 이 있으면 True 를 돌려준다.</summary>
    function  IsJobPending: Boolean;
    /// <summary>네이티브 함수를 이후에 만들어질 컨텍스트의 전역 함수로 등록한다. 이미 만들어진 컨텍스트에는 설치되지 않는다.</summary>
    procedure RegisterFunction(const AName: string; AFunc: TJSCFunction; AArgCount: Integer);
    /// <summary>실행 마감 시각을 지금부터 제한 시간만큼 뒤로 다시 잡는다. 제한 시간이 0 이면 마감을 두지 않는다.</summary>
    procedure ResetDeadline;
    /// <summary>가비지 컬렉션을 즉시 실행한다.</summary>
    procedure RunGC;
    /// <summary>스크립트 실행 시간 상한을 밀리초로 설정한다. 0 이면 제한을 끈다. 주의: 마감은 Eval 과 EvalModule 이 시작될 때마다 다시 잡힌다.</summary>
    procedure SetExecutionTimeout(AMilliseconds: Cardinal);
    /// <summary>JS 호출 스택의 최대 크기를 바이트 단위로 설정한다.</summary>
    procedure SetMaxStackSize(ASize: NativeUInt);
    /// <summary>JS 힙의 메모리 상한을 바이트 단위로 설정한다.</summary>
    procedure SetMemoryLimit(ALimit: NativeUInt);

    /// <summary>원시 런타임 핸들(PJSRuntime)이다.</summary>
    property  Handle: PJSRuntime read GetHandle;
  end;

  // -------------------------------------------------------------------------
  //  IQuickJSContext
  // -------------------------------------------------------------------------

  /// <summary>QuickJS 컨텍스트 인터페이스. 스크립트 평가, JS 값 생성·변환, 네이티브 함수 호출을 맡는다. JS 쪽 예외는 EQuickJSException 으로 올라온다.</summary>
  IQuickJSContext = interface
    ['{B2C3D4E5-F6A7-8901-BCDE-F12345678901}']
    /// <summary>원시 컨텍스트 핸들(PJSContext)을 돌려준다.</summary>
    function  GetHandle: PJSContext;
    /// <summary>이 컨텍스트가 속한 런타임을 돌려준다.</summary>
    function  GetRuntime: IQuickJSRuntime;
    /// <summary>스크립트를 평가하고 그 결과를 돌려줍니다.</summary>
    /// <param name="AScript">평가할 스크립트.</param>
    /// <param name="AFileName">오류 메시지·스택에 찍힐 이름.</param>
    /// <returns>평가 결과.</returns>
    /// <remarks>
    ///   주의: <b>결과를 해제할 일이 없다.</b> <see cref="TQuickJSValue"/> 는 managed record 라
    ///   (<c>Initialize</c>/<c>Finalize</c>/<c>Assign</c> 연산자) 스코프를 벗어날 때 자기가
    ///   물고 있던 엔진 참조를 스스로 놓는다. 「클래스처럼 생겼으니 <c>Free</c> 해야 한다」는
    ///   오해는 틀렸다 — 50,000회 평가에 늘어나는 메모리가 36KB(잡음)다.
    /// </remarks>
    function  Eval(const AScript: string; const AFileName: string = '<eval>'): TQuickJSValue;
    /// <summary>AScript 를 메인 ES 모듈로 평가하고 결과 값을 돌려준다.</summary>
    function  EvalModule(const AScript: string; const AFileName: string = '<module>'): TQuickJSValue; overload;
    /// <summary>AScript 를 ES 모듈로 평가하고 결과 값을 돌려준다. AIsMain 은 import.meta 에 메인 모듈 여부로 반영된다.</summary>
    function  EvalModule(const AScript, AFileName: string; AIsMain: Boolean): TQuickJSValue; overload;
    /// <summary>fetch·process.env·console 같은 런타임 기능과 표준 글로벌 폴리필을 설치한다.</summary>
    procedure InstallStandardRuntime;
    /// <summary>console 객체를 설치한다.</summary>
    procedure InstallConsole;
    /// <summary>타이머·fetch·job 이 모두 끝날 때까지 이벤트 루프를 돈다. ACancelFlag 가 nil 이 아니고 가리키는 값이 0 이 아니면 루프를 중단한다.</summary>
    procedure RunEventLoop(ACancelFlag: PInteger = nil);
    /// <summary>완료된 fetch 를 가져오고 기한이 된 타이머를 실행한 뒤, 남은 타이머와 진행 중인 fetch 의 수를 돌려준다.</summary>
    function  PollEvents: Integer;
    /// <summary>글로벌 객체를 돌려준다.</summary>
    function  GetGlobalObject: TQuickJSValue;
    /// <summary>빈 객체를 만든다.</summary>
    function  NewObject: TQuickJSValue;
    /// <summary>빈 배열을 만든다.</summary>
    function  NewArray: TQuickJSValue;
    /// <summary>문자열 값을 만든다. 내부적으로 UTF-8 로 인코딩한다.</summary>
    function  NewString(const AValue: string): TQuickJSValue;
    /// <summary>32비트 정수 값을 만든다.</summary>
    function  NewInt32(AValue: Int32): TQuickJSValue;
    /// <summary>64비트 부동소수점 값을 만든다.</summary>
    function  NewFloat64(AValue: Double): TQuickJSValue;
    /// <summary>불리언 값을 만든다.</summary>
    function  NewBool(AValue: Boolean): TQuickJSValue;
    /// <summary>JSON 문자열을 파싱해 JS 값을 돌려준다. 문법이 잘못되면 EQuickJSException 이 발생한다.</summary>
    function  ParseJSON(const AJSON: string): TQuickJSValue;
    /// <summary>JS 값을 JSON 문자열로 바꾼다. JSON 으로 나타낼 수 없는 값이면 예외가 발생한다.</summary>
    function  JSONStringify(const AValue: TQuickJSValue): string;
    /// <summary>네이티브 함수를 이 컨텍스트의 글로벌 객체에 바로 등록한다. 같은 이름이 있으면 덮어쓴다.</summary>
    procedure RegisterFunction(const AName: string; AFunc: TJSCFunction; AArgCount: Integer);
    /// <summary>AThis 를 this 로 하여 AFunc 를 AArgs 인자로 호출하고 결과를 돌려준다. JS 예외는 EQuickJSException 으로 올라온다.</summary>
    function  Call(const AFunc, AThis: TQuickJSValue; const AArgs: array of TQuickJSValue): TQuickJSValue;
    /// <summary>네이티브 함수 안에서 호출해 AMsg 메시지를 가진 Error 를 JS 쪽으로 던진다.</summary>
    procedure ThrowError(const AMsg: string);
    /// <summary>보류 중인 예외의 메시지를 문자열로 돌려준다.</summary>
    function  GetException: string;
    /// <summary>JS null 값을 만든다.</summary>
    function  JSNull: TQuickJSValue;
    /// <summary>JS undefined 값을 만든다.</summary>
    function  JSUndefined: TQuickJSValue;

    /// <summary>원시 컨텍스트 핸들(PJSContext)이다.</summary>
    property Handle: PJSContext read GetHandle;
    /// <summary>이 컨텍스트가 속한 런타임이다.</summary>
    property Runtime: IQuickJSRuntime read GetRuntime;
  end;

  // -------------------------------------------------------------------------
  //  TQuickJSRuntime
  // -------------------------------------------------------------------------

  /// <summary>RegisterFunction 으로 등록된 전역 함수 한 개의 이름, 네이티브 함수, 인자 개수.</summary>
  TGlobalFunctionEntry = record
    Name: string;
    Func: TJSCFunction;
    ArgCount: Integer;
  end;

  /// <summary>IQuickJSRuntime 구현. 원시 런타임 핸들을 소유하며 소멸 시 JS_FreeRuntime 으로 해제한다.</summary>
  TQuickJSRuntime = class(TInterfacedObject, IQuickJSRuntime)
  private
    FDeadlineTick: UInt64;
    FFunctions: TList<TGlobalFunctionEntry>;
    FHandle: PJSRuntime;
    FTimeoutMs: Cardinal;

    function GetHandle: PJSRuntime;
  public
    constructor Create;
    destructor Destroy; override;

    /// <summary>
    ///   내부 런타임 핸들을 반환합니다.
    /// </summary>
    property Handle: PJSRuntime read FHandle;

    /// <summary>
    ///   pending job 존재 여부를 확인합니다.
    /// </summary>
    function IsJobPending: Boolean;

    /// <summary>
    ///   pending job을 실행합니다.
    /// </summary>
    /// <returns>
    ///   실행된 job이 있으면 True
    /// </returns>
    function ExecutePendingJob: Boolean;

    /// <summary>
    ///   런타임 수준 글로벌 함수를 등록합니다. 이후 생성되는 모든 컨텍스트에 자동 설치됩니다.
    /// </summary>
    /// <param name="AName">
    ///   함수 이름
    /// </param>
    /// <param name="AFunc">
    ///   C 함수 포인터
    /// </param>
    /// <param name="AArgCount">
    ///   인자 수
    /// </param>
    procedure RegisterFunction(const AName: string; AFunc: TJSCFunction; AArgCount: Integer);

    /// <summary>
    ///   GC를 실행합니다.
    /// </summary>
    procedure RunGC;

    /// <summary>
    ///   메모리 제한을 설정합니다 (0이면 무제한).
    /// </summary>
    /// <param name="ALimit">
    ///   바이트 단위 메모리 제한
    /// </param>
    procedure SetMemoryLimit(ALimit: NativeUInt);

    /// <summary>
    ///   최대 스택 크기를 설정합니다 (0이면 검사 안 함).
    /// </summary>
    /// <param name="ASize">
    ///   바이트 단위 스택 크기
    /// </param>
    procedure SetMaxStackSize(ASize: NativeUInt);

    /// <summary>
    ///   스크립트 실행 시간 제한을 설정합니다. 0이면 제한 없음(인터럽트 해제).
    ///   양수면 인터럽트 핸들러를 설치하고, 이후 각 Eval 호출은 시작 시점부터
    ///   AMilliseconds 밀리초가 지나면 InternalError 예외로 중단됩니다.
    ///   이로써 <c>while(true){}</c> 같은 무한 루프가 DLL을 멈추는 것을 막습니다.
    /// </summary>
    /// <param name="AMilliseconds">
    ///   허용 실행 시간(밀리초). 0이면 무제한.
    /// </param>
    procedure SetExecutionTimeout(AMilliseconds: Cardinal);

    /// <summary>
    ///   실행 데드라인을 현재 시각 기준으로 다시 설정합니다.
    ///   Eval 진입 시 자동으로 호출되며, 직접 호출할 필요는 보통 없습니다.
    /// </summary>
    procedure ResetDeadline;

    /// <summary>
    ///   런타임에 ES module 로더를 설치합니다. EvalModule / import 사용 전에 호출.
    /// </summary>
    procedure InstallModuleLoader;

    /// <summary>
    ///   등록된 글로벌 함수들을 지정한 컨텍스트에 설치합니다.
    /// </summary>
    /// <param name="ACtx">
    ///   대상 컨텍스트
    /// </param>
    procedure InstallFunctions(ACtx: PJSContext);
  end;

  // -------------------------------------------------------------------------
  //  TQuickJSContext
  // -------------------------------------------------------------------------

  /// <summary>IQuickJSContext 구현. 원시 컨텍스트 핸들을 소유하며 소멸 시 런타임 확장 상태를 거둔 뒤 컨텍스트를 해제한다.</summary>
  TQuickJSContext = class(TInterfacedObject, IQuickJSContext)
  private
    FHandle: PJSContext;
    FRuntime: IQuickJSRuntime;

    function CheckException(AValue: JSValue): JSValue;
    function ExtractExceptionMessage: string;
    function GetHandle: PJSContext;
    function GetRuntime: IQuickJSRuntime;
  public
    /// <summary>
    ///   지정한 런타임에서 새 컨텍스트를 생성합니다.
    /// </summary>
    /// <param name="ARuntime">
    ///   소유 런타임
    /// </param>
    constructor Create(ARuntime: IQuickJSRuntime);
    destructor Destroy; override;

    /// <summary>
    ///   내부 컨텍스트 핸들을 반환합니다.
    /// </summary>
    property Handle: PJSContext read FHandle;

    /// <summary>
    ///   소유 런타임을 반환합니다.
    /// </summary>
    property Runtime: IQuickJSRuntime read FRuntime;

    /// <summary>
    ///   JavaScript 코드를 평가합니다.
    /// </summary>
    /// <param name="AScript">
    ///   실행할 JS 코드
    /// </param>
    /// <param name="AFileName">
    ///   파일 이름 (디버그용)
    /// </param>
    function Eval(const AScript: string; const AFileName: string = '<eval>'): TQuickJSValue;

    /// <summary>
    ///   모듈로서 JavaScript 코드를 평가합니다.
    /// </summary>
    /// <param name="AScript">
    ///   실행할 JS 모듈 코드
    /// </param>
    /// <param name="AFileName">
    ///   파일 이름 (디버그용)
    /// </param>
    function EvalModule(const AScript: string; const AFileName: string = '<module>'): TQuickJSValue; overload;

    /// <summary>
    ///   모듈로서 평가하되 <c>import.meta.main</c> 값을 지정합니다.
    /// </summary>
    /// <param name="AScript">실행할 JS 모듈 코드</param>
    /// <param name="AFileName">모듈 이름. <b>전체 경로</b>를 주면 상대 import 와 import.meta.dirname 이 그 폴더를 기준으로 섭니다.</param>
    /// <param name="AIsMain">진입 모듈이면 True (<c>import.meta.main</c>)</param>
    function EvalModule(const AScript, AFileName: string; AIsMain: Boolean): TQuickJSValue; overload;

    /// <summary>
    ///   범용 런타임(console, setTimeout, fetch, fs, path, crypto, process, os 등)을
    ///   이 컨텍스트에 설치합니다. lumiquickjs.dll 의 QJS_InstallRuntime 을 호출합니다.
    /// </summary>
    procedure InstallStandardRuntime;

    /// <summary>
    ///   console 객체만 설치합니다(assert/count/clear 등 포함, Pascal 구현).
    ///   InstallStandardRuntime 과 함께 쓰면 console 이 중복 설치되므로 둘 중
    ///   하나만 사용하십시오.
    /// </summary>
    procedure InstallConsole;

    /// <summary>
    ///   통합 이벤트 루프를 실행합니다. Promise microtask + 타이머 + 비동기 fetch
    ///   완료를 모두 처리하며, 더 이상 처리할 작업이 없으면 반환합니다.
    ///   비동기 fetch / setTimeout / Promise 를 사용하는 스크립트 실행 후 호출하십시오.
    /// </summary>
    /// <param name="ACancelFlag">
    ///   0이 아닌 값으로 설정하면 루프를 중단합니다(다른 스레드에서 설정). nil 가능.
    /// </param>
    procedure RunEventLoop(ACancelFlag: PInteger = nil);

    /// <summary>
    ///   이벤트를 한 번 폴링합니다(비차단). 완료된 fetch resolve + 타이머 발화 처리.
    /// </summary>
    /// <returns>
    ///   남아있는 활성 타이머 + 진행 중 fetch 수(0이면 더 이상 대기할 비동기 작업 없음)
    /// </returns>
    function PollEvents: Integer;

    /// <summary>
    ///   전역 객체를 반환합니다.
    /// </summary>
    function GetGlobalObject: TQuickJSValue;

    /// <summary>
    ///   새 빈 객체를 생성합니다.
    /// </summary>
    function NewObject: TQuickJSValue;

    /// <summary>
    ///   새 빈 배열을 생성합니다.
    /// </summary>
    function NewArray: TQuickJSValue;

    /// <summary>
    ///   Delphi 문자열에서 JS 문자열을 생성합니다.
    /// </summary>
    /// <param name="AValue">
    ///   입력 문자열
    /// </param>
    function NewString(const AValue: string): TQuickJSValue;

    /// <summary>
    ///   Int32에서 JS 숫자를 생성합니다.
    /// </summary>
    /// <param name="AValue">
    ///   입력 값
    /// </param>
    function NewInt32(AValue: Int32): TQuickJSValue;

    /// <summary>
    ///   Double에서 JS 숫자를 생성합니다.
    /// </summary>
    /// <param name="AValue">
    ///   입력 값
    /// </param>
    function NewFloat64(AValue: Double): TQuickJSValue;

    /// <summary>
    ///   Boolean에서 JS 불리언을 생성합니다.
    /// </summary>
    /// <param name="AValue">
    ///   입력 값
    /// </param>
    function NewBool(AValue: Boolean): TQuickJSValue;

    /// <summary>
    ///   JSON 문자열을 파싱합니다.
    /// </summary>
    /// <param name="AJSON">
    ///   JSON 문자열
    /// </param>
    function ParseJSON(const AJSON: string): TQuickJSValue;

    /// <summary>
    ///   JS 값을 JSON 문자열로 변환합니다.
    /// </summary>
    /// <param name="AValue">
    ///   변환할 값
    /// </param>
    function JSONStringify(const AValue: TQuickJSValue): string;

    /// <summary>
    ///   글로벌 객체에 C 함수를 등록합니다.
    /// </summary>
    /// <param name="AName">
    ///   함수 이름
    /// </param>
    /// <param name="AFunc">
    ///   C 함수 포인터
    /// </param>
    /// <param name="AArgCount">
    ///   인자 수
    /// </param>
    procedure RegisterFunction(const AName: string; AFunc: TJSCFunction; AArgCount: Integer);

    /// <summary>
    ///   JS 함수를 호출합니다.
    /// </summary>
    /// <param name="AFunc">
    ///   호출할 함수
    /// </param>
    /// <param name="AThis">
    ///   this 객체
    /// </param>
    /// <param name="AArgs">
    ///   인자 배열
    /// </param>
    function Call(const AFunc, AThis: TQuickJSValue; const AArgs: array of TQuickJSValue): TQuickJSValue;

    /// <summary>
    ///   에러를 throw합니다.
    /// </summary>
    /// <param name="AMsg">
    ///   에러 메시지
    /// </param>
    procedure ThrowError(const AMsg: string);

    /// <summary>
    ///   현재 예외 메시지를 가져옵니다.
    /// </summary>
    function GetException: string;

    /// <summary>
    ///   JS_NULL을 TQuickJSValue로 반환합니다.
    /// </summary>
    function JSNull: TQuickJSValue;

    /// <summary>
    ///   JS_UNDEFINED를 TQuickJSValue로 반환합니다.
    /// </summary>
    function JSUndefined: TQuickJSValue;
  end;

implementation

{$REGION 'uses'}
uses
  System.Script.QuickJS.Bridge,
  System.Script.QuickJS.Console,
  System.Script.QuickJS.Polyfills,
  System.Lang;
{$ENDREGION}

// ===========================================================================
//  unit-level 헬퍼
// ===========================================================================

/// <summary>
///   런타임 인터럽트 핸들러. 데드라인을 지나면 1을 반환하여 실행을 중단합니다.
///   opaque 는 TQuickJSRuntime 인스턴스 포인터입니다.
/// </summary>
function RuntimeInterruptHandler(ctx: PJSContext; opaque: Pointer): Integer; cdecl;
var
  LRuntime: TQuickJSRuntime;
begin
  LRuntime := TQuickJSRuntime(opaque);
  if (LRuntime.FDeadlineTick <> 0) and (TThread.GetTickCount64 >= LRuntime.FDeadlineTick) then
    Result := 1
  else
    Result := 0;
end;

/// <summary>
///   컨텍스트에 걸린 예외를 추출하여 문자열로 반환하고 예외 상태를 비웁니다.
///   추출 과정(ToCString/stack 읽기)에서 새로 발생한 예외도 함께 소비하여
///   다음 호출로 예외가 누출되지 않게 합니다.
/// </summary>
function ExtractJSException(ACtx: PJSContext): string;
var
  LExc: JSValue;
  LCStr: PAnsiChar;
  LStack: JSValue;
  LStackStr: PAnsiChar;
begin
  LExc := System.Script.QuickJS.Api.JS_GetException(ACtx);
  try
    LCStr := System.Script.QuickJS.Api.JS_ToCString(ACtx, LExc);
    if LCStr <> nil then
    begin
      try
        Result := string(UTF8String(LCStr));
      finally
        System.Script.QuickJS.Api.JS_FreeCString(ACtx, LCStr);
      end;
    end
    else
    begin
      // ToCString 자체가 새 예외를 걸 수 있으므로 비운다
      System.Script.QuickJS.Api.JS_FreeValue(ACtx, System.Script.QuickJS.Api.JS_GetException(ACtx));
      Result := '(unknown JS error)';
    end;

    if JS_IsObject_(LExc) then
    begin
      LStack := System.Script.QuickJS.Api.JS_GetPropertyStr(ACtx, LExc, 'stack');
      try
        if JS_IsException_(LStack) then
        begin
          // throwing getter — 발생한 예외를 비운다
          System.Script.QuickJS.Api.JS_FreeValue(ACtx, System.Script.QuickJS.Api.JS_GetException(ACtx));
        end
        else
        if not JS_IsUndefined_(LStack) then
        begin
          LStackStr := System.Script.QuickJS.Api.JS_ToCString(ACtx, LStack);
          if LStackStr <> nil then
          begin
            try
              Result := Result + sLineBreak + string(UTF8String(LStackStr));
            finally
              System.Script.QuickJS.Api.JS_FreeCString(ACtx, LStackStr);
            end;
          end
          else
          begin
            System.Script.QuickJS.Api.JS_FreeValue(ACtx, System.Script.QuickJS.Api.JS_GetException(ACtx));
          end;
        end;
      finally
        System.Script.QuickJS.Api.JS_FreeValue(ACtx, LStack);
      end;
    end;
  finally
    System.Script.QuickJS.Api.JS_FreeValue(ACtx, LExc);
  end;
end;

// ===========================================================================
//  TQuickJSValue
// ===========================================================================

class operator TQuickJSValue.Initialize(out ADest: TQuickJSValue);
begin
  ADest.FCtx := nil;
  ADest.FValue := System.Script.QuickJS.Api.JS_UNDEFINED;
end;

class operator TQuickJSValue.Finalize(var ADest: TQuickJSValue);
begin
  if ADest.FCtx <> nil then
  begin
    System.Script.QuickJS.Api.JS_FreeValue(ADest.FCtx, ADest.FValue);
    ADest.FCtx := nil;
  end;
end;

class operator TQuickJSValue.Assign(var ADest: TQuickJSValue; const [ref] ASrc: TQuickJSValue);
begin
  if @ADest = @ASrc then
  begin
    Exit;
  end;

  // 대상이 들고 있던 기존 참조를 먼저 해제
  if ADest.FCtx <> nil then
  begin
    System.Script.QuickJS.Api.JS_FreeValue(ADest.FCtx, ADest.FValue);
  end;

  ADest.FCtx := ASrc.FCtx;
  if ASrc.FCtx <> nil then
  begin
    // 원본과 사본이 같은 JSValue 를 공유하지 않도록 참조 카운트를 올린다
    ADest.FValue := System.Script.QuickJS.Api.JS_DupValue(ASrc.FCtx, ASrc.FValue);
  end
  else
  begin
    ADest.FValue := ASrc.FValue;
  end;
end;

function TQuickJSValue.AsBool: Boolean;
var
  LRet: Integer;
begin
  LRet := System.Script.QuickJS.Api.JS_ToBool(FCtx, FValue);
  if LRet < 0 then
    raise EQuickJSException.Create(ExtractJSException(FCtx));

  Result := LRet > 0;
end;

function TQuickJSValue.AsFloat: Double;
var
  LResult: Double;
begin
  if System.Script.QuickJS.Api.JS_ToFloat64(FCtx, @LResult, FValue) < 0 then
    raise EQuickJSException.Create(SRes(@SQuickJSAsFloatConvertFailedPrefix) + ExtractJSException(FCtx));

  Result := LResult;
end;

function TQuickJSValue.AsInt64: Int64;
var
  LResult: Int64;
begin
  if System.Script.QuickJS.Api.JS_ToInt64(FCtx, @LResult, FValue) < 0 then
    raise EQuickJSException.Create(SRes(@SQuickJSAsInt64ConvertFailedPrefix) + ExtractJSException(FCtx));

  Result := LResult;
end;

function TQuickJSValue.AsInteger: Integer;
var
  LResult: Int32;
begin
  if System.Script.QuickJS.Api.JS_ToInt32(FCtx, @LResult, FValue) < 0 then
    raise EQuickJSException.Create(SRes(@SQuickJSAsIntegerConvertFailedPrefix) + ExtractJSException(FCtx));

  Result := LResult;
end;

function TQuickJSValue.AsString: string;
var
  LCStr: PAnsiChar;
begin
  LCStr := System.Script.QuickJS.Api.JS_ToCString(FCtx, FValue);
  if LCStr = nil then
    raise EQuickJSException.Create(SRes(@SQuickJSAsStringConvertFailedPrefix) + ExtractJSException(FCtx));

  try
    Result := string(UTF8String(LCStr));
  finally
    System.Script.QuickJS.Api.JS_FreeCString(FCtx, LCStr);
  end;
end;

function TQuickJSValue.Dup: TQuickJSValue;
begin
  Result.FCtx := FCtx;
  Result.FValue := System.Script.QuickJS.Api.JS_DupValue(FCtx, FValue);
end;

procedure TQuickJSValue.Free;
begin
  if FCtx <> nil then
  begin
    System.Script.QuickJS.Api.JS_FreeValue(FCtx, FValue);
    FCtx := nil;
  end;
end;

function TQuickJSValue.GetProperty(const AName: string): TQuickJSValue;
var
  LName: UTF8String;
  LRaw: JSValue;
begin
  LName := UTF8String(AName);
  LRaw := System.Script.QuickJS.Api.JS_GetPropertyStr(FCtx, FValue, PAnsiChar(LName));
  if JS_IsException_(LRaw) then
    raise EQuickJSException.Create(ExtractJSException(FCtx));

  Result.FCtx := FCtx;
  Result.FValue := LRaw;
end;

function TQuickJSValue.GetPropertyByIndex(AIndex: UInt32): TQuickJSValue;
var
  LRaw: JSValue;
begin
  LRaw := System.Script.QuickJS.Api.JS_GetPropertyUint32(FCtx, FValue, AIndex);
  if JS_IsException_(LRaw) then
    raise EQuickJSException.Create(ExtractJSException(FCtx));

  Result.FCtx := FCtx;
  Result.FValue := LRaw;
end;

function TQuickJSValue.IsArray: Boolean;
begin
  Result := System.Script.QuickJS.Api.JS_IsArray(FValue);
end;

function TQuickJSValue.IsBool: Boolean;
begin
  Result := System.Script.QuickJS.Api.JS_IsBool(FValue);
end;

function TQuickJSValue.IsException: Boolean;
begin
  Result := System.Script.QuickJS.Api.JS_IsException_(FValue);
end;

function TQuickJSValue.IsNull: Boolean;
begin
  Result := System.Script.QuickJS.Api.JS_IsNull_(FValue);
end;

function TQuickJSValue.IsNumber: Boolean;
begin
  Result := System.Script.QuickJS.Api.JS_IsNumber(FValue);
end;

function TQuickJSValue.IsObject: Boolean;
begin
  Result := System.Script.QuickJS.Api.JS_IsObject_(FValue);
end;

function TQuickJSValue.IsString: Boolean;
begin
  Result := System.Script.QuickJS.Api.JS_IsString(FValue);
end;

function TQuickJSValue.IsUndefined: Boolean;
begin
  Result := System.Script.QuickJS.Api.JS_IsUndefined_(FValue);
end;

procedure TQuickJSValue.SetProperty(const AName: string; const AValue: TQuickJSValue);
var
  LName: UTF8String;
  LDup: JSValue;
begin
  LName := UTF8String(AName);
  LDup := System.Script.QuickJS.Api.JS_DupValue(FCtx, AValue.FValue);
  // JS_SetPropertyStr 은 성공/실패와 무관하게 LDup 참조를 소비한다.
  if System.Script.QuickJS.Api.JS_SetPropertyStr(FCtx, FValue, PAnsiChar(LName), LDup) < 0 then
    raise EQuickJSException.Create(ExtractJSException(FCtx));
end;

procedure TQuickJSValue.SetPropertyByIndex(AIndex: UInt32; const AValue: TQuickJSValue);
var
  LDup: JSValue;
begin
  LDup := System.Script.QuickJS.Api.JS_DupValue(FCtx, AValue.FValue);
  if System.Script.QuickJS.Api.JS_SetPropertyUint32(FCtx, FValue, AIndex, LDup) < 0 then
    raise EQuickJSException.Create(ExtractJSException(FCtx));
end;

// ===========================================================================
//  TQuickJSRuntime
// ===========================================================================

constructor TQuickJSRuntime.Create;
begin
  inherited Create;

  FFunctions := TList<TGlobalFunctionEntry>.Create;
  FHandle := System.Script.QuickJS.Api.JS_NewRuntime;
  if FHandle = nil then
    raise EQuickJSException.Create(SRes(@SQuickJSNewRuntimeFailed));
end;

function TQuickJSRuntime.GetHandle: PJSRuntime;
begin
  Result := FHandle;
end;

destructor TQuickJSRuntime.Destroy;
begin
  if FHandle <> nil then
  begin
    var LHandle := FHandle;
    System.Script.QuickJS.Api.JS_FreeRuntime(FHandle);
    FHandle := nil;
    // 이 런타임에 등록한 브리지 클래스 정보를 버린다 — 같은 주소에 새 런타임이 생기면 옛 ID 가 살아난다.
    TQuickJSBridge.ForgetRuntime(LHandle);
  end;

  FreeAndNil(FFunctions);
  inherited;
end;

function TQuickJSRuntime.ExecutePendingJob: Boolean;
var
  LCtx: PJSContext;
  LRet: Integer;
begin
  LCtx := nil;
  LRet := System.Script.QuickJS.Api.JS_ExecutePendingJob(FHandle, @LCtx);
  if (LRet < 0) and (LCtx <> nil) then
  begin
    // job 이 예외를 던졌다 — 비워서 다음 실행으로 누출되지 않게 한다
    System.Script.QuickJS.Api.JS_FreeValue(LCtx, System.Script.QuickJS.Api.JS_GetException(LCtx));
  end;

  // job 이 실행되었으면(성공 >0 또는 실패 <0) True, 0 이면 남은 job 없음
  Result := LRet <> 0;
end;

procedure TQuickJSRuntime.InstallFunctions(ACtx: PJSContext);
var
  LGlobal: JSValue;
  LFuncVal: JSValue;
  LName: UTF8String;
begin
  if FFunctions.Count = 0 then
    Exit;

  LGlobal := System.Script.QuickJS.Api.JS_GetGlobalObject(ACtx);
  try
    for var LEntry in FFunctions do
    begin
      LName := UTF8String(LEntry.Name);
      LFuncVal := System.Script.QuickJS.Api.JS_NewCFunction(ACtx, LEntry.Func, PAnsiChar(LName), LEntry.ArgCount);
      System.Script.QuickJS.Api.JS_SetPropertyStr(ACtx, LGlobal, PAnsiChar(LName), LFuncVal);
    end;
  finally
    System.Script.QuickJS.Api.JS_FreeValue(ACtx, LGlobal);
  end;
end;

function TQuickJSRuntime.IsJobPending: Boolean;
begin
  Result := System.Script.QuickJS.Api.JS_IsJobPending(FHandle);
end;

procedure TQuickJSRuntime.RegisterFunction(const AName: string; AFunc: TJSCFunction; AArgCount: Integer);
var
  LEntry: TGlobalFunctionEntry;
begin
  LEntry.Name := AName;
  LEntry.Func := AFunc;
  LEntry.ArgCount := AArgCount;
  FFunctions.Add(LEntry);
end;

procedure TQuickJSRuntime.RunGC;
begin
  System.Script.QuickJS.Api.JS_RunGC(FHandle);
end;

procedure TQuickJSRuntime.SetMaxStackSize(ASize: NativeUInt);
begin
  System.Script.QuickJS.Api.JS_SetMaxStackSize(FHandle, ASize);
end;

procedure TQuickJSRuntime.SetMemoryLimit(ALimit: NativeUInt);
begin
  System.Script.QuickJS.Api.JS_SetMemoryLimit(FHandle, ALimit);
end;

procedure TQuickJSRuntime.SetExecutionTimeout(AMilliseconds: Cardinal);
begin
  FTimeoutMs := AMilliseconds;
  if AMilliseconds > 0 then
  begin
    ResetDeadline;
    System.Script.QuickJS.Api.JS_SetInterruptHandler(FHandle, RuntimeInterruptHandler, Self);
  end
  else
  begin
    FDeadlineTick := 0;
    System.Script.QuickJS.Api.JS_SetInterruptHandler(FHandle, nil, nil);
  end;
end;

procedure TQuickJSRuntime.ResetDeadline;
begin
  if FTimeoutMs > 0 then
    FDeadlineTick := TThread.GetTickCount64 + FTimeoutMs
  else
    FDeadlineTick := 0;
end;

procedure TQuickJSRuntime.InstallModuleLoader;
begin
  System.Script.QuickJS.Api.QJS_InstallModuleLoader(FHandle);
end;

// ===========================================================================
//  TQuickJSContext
// ===========================================================================

constructor TQuickJSContext.Create(ARuntime: IQuickJSRuntime);
begin
  inherited Create;

  FRuntime := ARuntime;
  FHandle := System.Script.QuickJS.Api.JS_NewContext(ARuntime.Handle);
  if FHandle = nil then
    raise EQuickJSException.Create(SRes(@SQuickJSNewContextFailed));

  ARuntime.InstallFunctions(FHandle);
end;

function TQuickJSContext.GetHandle: PJSContext;
begin
  Result := FHandle;
end;

function TQuickJSContext.GetRuntime: IQuickJSRuntime;
begin
  Result := FRuntime;
end;

destructor TQuickJSContext.Destroy;
begin
  if FHandle <> nil then
  begin
    // 주의: 컨텍스트를 놓기 전에 런타임 확장 상태(타이머·require 캐시·대기 중 fetch)를 거둔다.
    //   이 호출이 없으면 컨텍스트를 버려도 타이머가 살아 남아 이미 해제된
    //   JSValue 를 붙잡는다. QJS_Cleanup 은 설치하지 않은 컨텍스트에도 안전하다.
    System.Script.QuickJS.Api.QJS_Cleanup(FHandle);
    System.Script.QuickJS.Api.JS_FreeContext(FHandle);
    FHandle := nil;
  end;

  inherited;
end;

function TQuickJSContext.Call(const AFunc, AThis: TQuickJSValue; const AArgs: array of TQuickJSValue): TQuickJSValue;
var
  LArgs: array of JSValue;
  LRaw: JSValue;
begin
  SetLength(LArgs, Length(AArgs));
  for var I := 0 to High(AArgs) do
    LArgs[I] := AArgs[I].FValue;

  if Length(LArgs) > 0 then
    LRaw := System.Script.QuickJS.Api.JS_Call(FHandle, AFunc.FValue, AThis.FValue, Length(LArgs), @LArgs[0])
  else
    LRaw := System.Script.QuickJS.Api.JS_Call(FHandle, AFunc.FValue, AThis.FValue, 0, nil);

  Result.FCtx := FHandle;
  Result.FValue := CheckException(LRaw);
end;

function TQuickJSContext.CheckException(AValue: JSValue): JSValue;
begin
  if JS_IsException_(AValue) then
    raise EQuickJSException.Create(ExtractExceptionMessage);

  Result := AValue;
end;

function TQuickJSContext.Eval(const AScript: string; const AFileName: string): TQuickJSValue;
var
  LScript: UTF8String;
  LFileName: UTF8String;
  LRaw: JSValue;
begin
  FRuntime.ResetDeadline;
  LScript := UTF8String(AScript);
  LFileName := UTF8String(AFileName);
  LRaw := System.Script.QuickJS.Api.JS_Eval(FHandle, PAnsiChar(LScript), NativeUInt(Length(LScript)), PAnsiChar(LFileName), JS_EVAL_TYPE_GLOBAL);
  Result.FCtx := FHandle;
  Result.FValue := CheckException(LRaw);
end;

function TQuickJSContext.EvalModule(const AScript: string; const AFileName: string): TQuickJSValue;
begin
  Result := EvalModule(AScript, AFileName, True);
end;

function TQuickJSContext.EvalModule(const AScript, AFileName: string; AIsMain: Boolean): TQuickJSValue;
var
  LScript: UTF8String;
  LFileName: UTF8String;
  LFunc: JSValue;
  LRaw: JSValue;
begin
  FRuntime.ResetDeadline;
  LScript := UTF8String(AScript);
  LFileName := UTF8String(AFileName);

  // 주의: 두 단계로 나눈다 — import.meta 는 모듈 본문이 돌기 <전>에 채워야 한다.
  //   한 번에 평가하면 모듈 안에서 import.meta.url 이 undefined 로 읽힌다.
  LFunc := System.Script.QuickJS.Api.JS_Eval(FHandle, PAnsiChar(LScript), NativeUInt(Length(LScript)),
    PAnsiChar(LFileName), JS_EVAL_TYPE_MODULE or JS_EVAL_FLAG_COMPILE_ONLY);
  if JS_IsException_(LFunc) then
  begin
    Result.FCtx := FHandle;
    Result.FValue := CheckException(LFunc);
    Exit;
  end;

  System.Script.QuickJS.Api.QJS_SetImportMeta(FHandle, LFunc, Ord(AIsMain));
  LRaw := System.Script.QuickJS.Api.JS_EvalFunction(FHandle, LFunc);
  Result.FCtx := FHandle;
  Result.FValue := CheckException(LRaw);
end;

function TQuickJSContext.ExtractExceptionMessage: string;
begin
  Result := ExtractJSException(FHandle);
end;

function TQuickJSContext.GetException: string;
begin
  Result := ExtractExceptionMessage;
end;

function TQuickJSContext.GetGlobalObject: TQuickJSValue;
begin
  Result.FCtx := FHandle;
  Result.FValue := System.Script.QuickJS.Api.JS_GetGlobalObject(FHandle);
end;

procedure TQuickJSContext.InstallStandardRuntime;
begin
  System.Script.QuickJS.Api.QJS_InstallRuntime(FHandle);
  // 원시 런타임(fetch/process.env/console) 위에 표준 글로벌 폴리필을 덧씌운다
  System.Script.QuickJS.Polyfills.InstallPolyfills(FHandle);
end;

procedure TQuickJSContext.InstallConsole;
begin
  System.Script.QuickJS.Console.InstallConsole(FHandle);
end;

procedure TQuickJSContext.RunEventLoop(ACancelFlag: PInteger);
begin
  System.Script.QuickJS.Api.QJS_RunEventLoop(FHandle, nil, ACancelFlag);
end;

function TQuickJSContext.PollEvents: Integer;
begin
  Result := System.Script.QuickJS.Api.QJS_PollEvents(FHandle);
end;

function TQuickJSContext.JSONStringify(const AValue: TQuickJSValue): string;
var
  LRaw: JSValue;
  LCStr: PAnsiChar;
begin
  LRaw := System.Script.QuickJS.Api.JS_JSONStringify(FHandle, AValue.FValue, System.Script.QuickJS.Api.JS_UNDEFINED, System.Script.QuickJS.Api.JS_UNDEFINED);
  try
    if JS_IsException_(LRaw) then
      raise EQuickJSException.Create(ExtractExceptionMessage);

    LCStr := System.Script.QuickJS.Api.JS_ToCString(FHandle, LRaw);
    if LCStr = nil then
      raise EQuickJSException.Create(SRes(@SQuickJSJsonStringifyFailed));

    try
      Result := string(UTF8String(LCStr));
    finally
      System.Script.QuickJS.Api.JS_FreeCString(FHandle, LCStr);
    end;
  finally
    System.Script.QuickJS.Api.JS_FreeValue(FHandle, LRaw);
  end;
end;

function TQuickJSContext.JSNull: TQuickJSValue;
begin
  Result.FCtx := FHandle;
  Result.FValue := System.Script.QuickJS.Api.JS_NULL;
end;

function TQuickJSContext.JSUndefined: TQuickJSValue;
begin
  Result.FCtx := FHandle;
  Result.FValue := System.Script.QuickJS.Api.JS_UNDEFINED;
end;

function TQuickJSContext.NewArray: TQuickJSValue;
begin
  Result.FCtx := FHandle;
  Result.FValue := System.Script.QuickJS.Api.JS_NewArray(FHandle);
end;

function TQuickJSContext.NewBool(AValue: Boolean): TQuickJSValue;
begin
  Result.FCtx := FHandle;
  Result.FValue := System.Script.QuickJS.Api.JS_NewBool(FHandle, AValue);
end;

function TQuickJSContext.NewFloat64(AValue: Double): TQuickJSValue;
begin
  Result.FCtx := FHandle;
  Result.FValue := System.Script.QuickJS.Api.JS_NewFloat64_(FHandle, AValue);
end;

function TQuickJSContext.NewInt32(AValue: Int32): TQuickJSValue;
begin
  Result.FCtx := FHandle;
  Result.FValue := System.Script.QuickJS.Api.JS_NewInt32(FHandle, AValue);
end;

function TQuickJSContext.NewObject: TQuickJSValue;
begin
  Result.FCtx := FHandle;
  Result.FValue := System.Script.QuickJS.Api.JS_NewObject(FHandle);
end;

function TQuickJSContext.NewString(const AValue: string): TQuickJSValue;
var
  LUtf8: UTF8String;
begin
  LUtf8 := UTF8String(AValue);
  Result.FCtx := FHandle;
  Result.FValue := System.Script.QuickJS.Api.JS_NewStringLen(FHandle, PAnsiChar(LUtf8), NativeUInt(Length(LUtf8)));
end;

function TQuickJSContext.ParseJSON(const AJSON: string): TQuickJSValue;
var
  LUtf8: UTF8String;
  LRaw: JSValue;
begin
  LUtf8 := UTF8String(AJSON);
  LRaw := System.Script.QuickJS.Api.JS_ParseJSON(FHandle, PAnsiChar(LUtf8), NativeUInt(Length(LUtf8)), nil);
  Result.FCtx := FHandle;
  Result.FValue := CheckException(LRaw);
end;

procedure TQuickJSContext.RegisterFunction(const AName: string; AFunc: TJSCFunction; AArgCount: Integer);
var
  LGlobal: JSValue;
  LFuncVal: JSValue;
  LName: UTF8String;
begin
  LName := UTF8String(AName);
  LGlobal := System.Script.QuickJS.Api.JS_GetGlobalObject(FHandle);
  try
    LFuncVal := System.Script.QuickJS.Api.JS_NewCFunction(FHandle, AFunc, PAnsiChar(LName), AArgCount);
    System.Script.QuickJS.Api.JS_SetPropertyStr(FHandle, LGlobal, PAnsiChar(LName), LFuncVal);
  finally
    System.Script.QuickJS.Api.JS_FreeValue(FHandle, LGlobal);
  end;
end;

procedure TQuickJSContext.ThrowError(const AMsg: string);
var
  LErr: JSValue;
  LMsgVal: JSValue;
  LUtf8: UTF8String;
begin
  LErr := System.Script.QuickJS.Api.JS_NewError(FHandle);
  // JS_NewError 가 OOM 으로 예외 값을 반환하면 프로퍼티 설정/재Throw 는 UB
  if JS_IsException_(LErr) then
    Exit;

  LUtf8 := UTF8String(AMsg);
  LMsgVal := System.Script.QuickJS.Api.JS_NewStringLen(FHandle, PAnsiChar(LUtf8), NativeUInt(Length(LUtf8)));

  System.Script.QuickJS.Api.JS_DefinePropertyValueStr(FHandle, LErr, 'message', LMsgVal, JS_PROP_WRITABLE or JS_PROP_CONFIGURABLE);
  System.Script.QuickJS.Api.JS_Throw(FHandle, LErr);
end;

end.
