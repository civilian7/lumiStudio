unit System.Script.QuickJS.Classes;

/// <summary>
///   QuickJS high-level wrapper classes
/// </summary>
/// <remarks>
///   Provides TQuickJSRuntime, TQuickJSContext and TQuickJSValue, implementing automatic memory management and a
///   Delphi-friendly API.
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
  //  TQuickJSValue: record wrapping a JSValue
  // -------------------------------------------------------------------------

  /// <summary>Record wrapping one JS value. The value is bound to the context that made it, so use it only while that context lives.</summary>
  TQuickJSValue = record
  private
    FCtx: PJSContext;
    FValue: JSValue;
  public
    /// <summary>
    ///   Initializes the record to empty (no context, undefined).
    /// </summary>
    class operator Initialize(out ADest: TQuickJSValue);

    /// <summary>
    ///   Releases the owned JSValue reference automatically (at scope end).
    /// </summary>
    class operator Finalize(var ADest: TQuickJSValue);

    /// <summary>
    ///   On copy, releases the target's existing reference and Dups the source to copy safely.
    /// </summary>
    class operator Assign(var ADest: TQuickJSValue; const [ref] ASrc: TQuickJSValue);

    /// <summary>
    ///   Returns the internal JSValue.
    /// </summary>
    property RawValue: JSValue read FValue;

    /// <summary>
    ///   Returns the internal PJSContext.
    /// </summary>
    property Context: PJSContext read FCtx;

    /// <summary>
    ///   Extracts an Integer value.
    /// </summary>
    function AsInteger: Integer;

    /// <summary>
    ///   Extracts an Int64 value.
    /// </summary>
    function AsInt64: Int64;

    /// <summary>
    ///   Extracts a Double value.
    /// </summary>
    function AsFloat: Double;

    /// <summary>
    ///   Extracts a string value.
    /// </summary>
    function AsString: string;

    /// <summary>
    ///   Extracts a Boolean value.
    /// </summary>
    function AsBool: Boolean;

    /// <summary>
    ///   Checks whether it is null.
    /// </summary>
    function IsNull: Boolean;

    /// <summary>
    ///   Checks whether it is undefined.
    /// </summary>
    function IsUndefined: Boolean;

    /// <summary>
    ///   Checks whether it is an exception.
    /// </summary>
    function IsException: Boolean;

    /// <summary>
    ///   Checks whether it is an object.
    /// </summary>
    function IsObject: Boolean;

    /// <summary>
    ///   Checks whether it is an array.
    /// </summary>
    function IsArray: Boolean;

    /// <summary>
    ///   Checks whether it is a string.
    /// </summary>
    function IsString: Boolean;

    /// <summary>
    ///   Checks whether it is a number.
    /// </summary>
    function IsNumber: Boolean;

    /// <summary>
    ///   Checks whether it is a boolean.
    /// </summary>
    function IsBool: Boolean;

    /// <summary>
    ///   Gets a property by name.
    /// </summary>
    /// <param name="AName">
    ///   Property name
    /// </param>
    function GetProperty(const AName: string): TQuickJSValue;

    /// <summary>
    ///   Sets a property by name.
    /// </summary>
    /// <param name="AName">
    ///   Property name
    /// </param>
    /// <param name="AValue">
    ///   Value to set
    /// </param>
    procedure SetProperty(const AName: string; const AValue: TQuickJSValue);

    /// <summary>
    ///   Gets a property by index.
    /// </summary>
    /// <param name="AIndex">
    ///   Index
    /// </param>
    function GetPropertyByIndex(AIndex: UInt32): TQuickJSValue;

    /// <summary>
    ///   Sets a property by index.
    /// </summary>
    /// <param name="AIndex">
    ///   Index
    /// </param>
    /// <param name="AValue">
    ///   Value to set
    /// </param>
    procedure SetPropertyByIndex(AIndex: UInt32; const AValue: TQuickJSValue);

    /// <summary>
    ///   Releases the owned JSValue reference at once. Afterwards it is empty, and Finalize does not release it again at
    ///   scope end. (It is a managed record, so calling explicitly is optional.)
    /// </summary>
    procedure Free;

    /// <summary>
    ///   Returns a copy by calling JS_DupValue.
    /// </summary>
    function Dup: TQuickJSValue;
  end;

  // -------------------------------------------------------------------------
  //  EQuickJSException
  // -------------------------------------------------------------------------

  /// <summary>Represents an exception raised while running JS or a failed QuickJS call.</summary>
  EQuickJSException = class(Exception);

  // -------------------------------------------------------------------------
  //  IQuickJSRuntime
  // -------------------------------------------------------------------------

  /// <summary>QuickJS runtime interface: memory and stack limits, execution time limit, running pending jobs, registering global functions.</summary>
  IQuickJSRuntime = interface
    ['{A1B2C3D4-E5F6-7890-ABCD-EF1234567890}']
    /// <summary>Runs one pending job. True if a job ran, False if none is left. Warning: an exception thrown by the job is not delivered to the caller and is discarded.</summary>
    function  ExecutePendingJob: Boolean;
    /// <summary>Returns the raw runtime handle (PJSRuntime).</summary>
    function  GetHandle: PJSRuntime;
    /// <summary>Installs the global functions registered with RegisterFunction into the global object of ACtx. Called automatically at context creation.</summary>
    procedure InstallFunctions(ACtx: PJSContext);
    /// <summary>Installs the ES module loader in the runtime.</summary>
    procedure InstallModuleLoader;
    /// <summary>Returns True if a job is waiting to run.</summary>
    function  IsJobPending: Boolean;
    /// <summary>Registers a native function as a global of contexts created later. Not installed in already created contexts.</summary>
    procedure RegisterFunction(const AName: string; AFunc: TJSCFunction; AArgCount: Integer);
    /// <summary>Resets the execution deadline to the time limit from now. A limit of 0 sets no deadline.</summary>
    procedure ResetDeadline;
    /// <summary>Runs garbage collection at once.</summary>
    procedure RunGC;
    /// <summary>Sets the script execution time limit in ms. 0 turns it off. Warning: the deadline is reset each time Eval and EvalModule start.</summary>
    procedure SetExecutionTimeout(AMilliseconds: Cardinal);
    /// <summary>Sets the maximum size of the JS call stack in bytes.</summary>
    procedure SetMaxStackSize(ASize: NativeUInt);
    /// <summary>Sets the memory limit of the JS heap in bytes.</summary>
    procedure SetMemoryLimit(ALimit: NativeUInt);

    /// <summary>The raw runtime handle (PJSRuntime).</summary>
    property  Handle: PJSRuntime read GetHandle;
  end;

  // -------------------------------------------------------------------------
  //  IQuickJSContext
  // -------------------------------------------------------------------------

  /// <summary>QuickJS context interface: script evaluation, JS value creation and conversion, native function calls. JS exceptions come up as EQuickJSException.</summary>
  IQuickJSContext = interface
    ['{B2C3D4E5-F6A7-8901-BCDE-F12345678901}']
    /// <summary>Returns the raw context handle (PJSContext).</summary>
    function  GetHandle: PJSContext;
    /// <summary>Returns the runtime this context belongs to.</summary>
    function  GetRuntime: IQuickJSRuntime;
    /// <summary>Evaluates a script and returns the result.</summary>
    /// <param name="AScript">Script to evaluate.</param>
    /// <param name="AFileName">Name shown in error messages and stacks.</param>
    /// <returns>Evaluation result.</returns>
    /// <remarks>
    ///   Warning: you never need to free the result. <see cref="TQuickJSValue"/> is a managed record
    ///   (<c>Initialize</c>/<c>Finalize</c>/<c>Assign</c> operators), so on leaving scope it releases the engine
    ///   reference it holds itself. The idea that "it looks like a class so it must be <c>Free</c>d" is wrong.
    /// </remarks>
    function  Eval(const AScript: string; const AFileName: string = '<eval>'): TQuickJSValue;
    /// <summary>Evaluates AScript as the main ES module and returns the result value.</summary>
    function  EvalModule(const AScript: string; const AFileName: string = '<module>'): TQuickJSValue; overload;
    /// <summary>Evaluates AScript as an ES module and returns the result value. AIsMain is reflected in import.meta as whether it is the main module.</summary>
    function  EvalModule(const AScript, AFileName: string; AIsMain: Boolean): TQuickJSValue; overload;
    /// <summary>Installs runtime features such as fetch, process.env and console, and standard global polyfills.</summary>
    procedure InstallStandardRuntime;
    /// <summary>Installs the console object.</summary>
    procedure InstallConsole;
    /// <summary>Runs the event loop until all timers, fetches and jobs are done. Stops if ACancelFlag is not nil and the value it points to is not 0.</summary>
    procedure RunEventLoop(ACancelFlag: PInteger = nil);
    /// <summary>Takes completed fetches and runs due timers, then returns the number of remaining timers and fetches in progress.</summary>
    function  PollEvents: Integer;
    /// <summary>Returns the global object.</summary>
    function  GetGlobalObject: TQuickJSValue;
    /// <summary>Creates an empty object.</summary>
    function  NewObject: TQuickJSValue;
    /// <summary>Creates an empty array.</summary>
    function  NewArray: TQuickJSValue;
    /// <summary>Creates a string value. Encodes as UTF-8 internally.</summary>
    function  NewString(const AValue: string): TQuickJSValue;
    /// <summary>Creates a 32-bit integer value.</summary>
    function  NewInt32(AValue: Int32): TQuickJSValue;
    /// <summary>Creates a 64-bit floating point value.</summary>
    function  NewFloat64(AValue: Double): TQuickJSValue;
    /// <summary>Creates a boolean value.</summary>
    function  NewBool(AValue: Boolean): TQuickJSValue;
    /// <summary>Parses a JSON string and returns a JS value. EQuickJSException on a syntax error.</summary>
    function  ParseJSON(const AJSON: string): TQuickJSValue;
    /// <summary>Turns a JS value into a JSON string. Raises an exception for a value JSON cannot represent.</summary>
    function  JSONStringify(const AValue: TQuickJSValue): string;
    /// <summary>Registers a native function directly in the global object of this context. Overwrites the same name.</summary>
    procedure RegisterFunction(const AName: string; AFunc: TJSCFunction; AArgCount: Integer);
    /// <summary>Calls AFunc with AThis as this and AArgs, and returns the result. JS exceptions come up as EQuickJSException.</summary>
    function  Call(const AFunc, AThis: TQuickJSValue; const AArgs: array of TQuickJSValue): TQuickJSValue;
    /// <summary>Called inside a native function to throw an Error with message AMsg to the JS side.</summary>
    procedure ThrowError(const AMsg: string);
    /// <summary>Returns the message of the pending exception as a string.</summary>
    function  GetException: string;
    /// <summary>Creates a JS null value.</summary>
    function  JSNull: TQuickJSValue;
    /// <summary>Creates a JS undefined value.</summary>
    function  JSUndefined: TQuickJSValue;

    /// <summary>The raw context handle (PJSContext).</summary>
    property Handle: PJSContext read GetHandle;
    /// <summary>The runtime this context belongs to.</summary>
    property Runtime: IQuickJSRuntime read GetRuntime;
  end;

  // -------------------------------------------------------------------------
  //  TQuickJSRuntime
  // -------------------------------------------------------------------------

  /// <summary>Name, native function and argument count of one global function registered with RegisterFunction.</summary>
  TGlobalFunctionEntry = record
    Name: string;
    Func: TJSCFunction;
    ArgCount: Integer;
  end;

  /// <summary>IQuickJSRuntime implementation. Owns the raw runtime handle and frees it with JS_FreeRuntime on destruction.</summary>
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
    ///   Returns the internal runtime handle.
    /// </summary>
    property Handle: PJSRuntime read FHandle;

    /// <summary>
    ///   Checks whether there is a pending job.
    /// </summary>
    function IsJobPending: Boolean;

    /// <summary>
    ///   Runs a pending job.
    /// </summary>
    /// <returns>
    ///   True if a job was run
    /// </returns>
    function ExecutePendingJob: Boolean;

    /// <summary>
    ///   Registers a runtime-level global function. Installed automatically in all contexts created afterwards.
    /// </summary>
    /// <param name="AName">
    ///   Function name
    /// </param>
    /// <param name="AFunc">
    ///   C function pointer
    /// </param>
    /// <param name="AArgCount">
    ///   Number of arguments
    /// </param>
    procedure RegisterFunction(const AName: string; AFunc: TJSCFunction; AArgCount: Integer);

    /// <summary>
    ///   Runs GC.
    /// </summary>
    procedure RunGC;

    /// <summary>
    ///   Sets the memory limit (0 = unlimited).
    /// </summary>
    /// <param name="ALimit">
    ///   Memory limit in bytes
    /// </param>
    procedure SetMemoryLimit(ALimit: NativeUInt);

    /// <summary>
    ///   Sets the maximum stack size (0 = no check).
    /// </summary>
    /// <param name="ASize">
    ///   Stack size in bytes
    /// </param>
    procedure SetMaxStackSize(ASize: NativeUInt);

    /// <summary>
    ///   Sets the script execution time limit. 0 means no limit (removes the interrupt). A positive value installs an
    ///   interrupt handler, and each later Eval call is stopped with an InternalError exception once AMilliseconds ms
    ///   have passed since it started. This keeps infinite loops such as <c>while(true){}</c> from hanging the DLL.
    /// </summary>
    /// <param name="AMilliseconds">
    ///   Allowed execution time (ms). Unlimited if 0.
    /// </param>
    procedure SetExecutionTimeout(AMilliseconds: Cardinal);

    /// <summary>
    ///   Resets the execution deadline relative to now. Called automatically on entering Eval; normally no need to call
    ///   it directly.
    /// </summary>
    procedure ResetDeadline;

    /// <summary>
    ///   Installs the ES module loader in the runtime. Call before using EvalModule / import.
    /// </summary>
    procedure InstallModuleLoader;

    /// <summary>
    ///   Installs the registered global functions into the given context.
    /// </summary>
    /// <param name="ACtx">
    ///   Target context
    /// </param>
    procedure InstallFunctions(ACtx: PJSContext);
  end;

  // -------------------------------------------------------------------------
  //  TQuickJSContext
  // -------------------------------------------------------------------------

  /// <summary>IQuickJSContext implementation. Owns the raw context handle; on destruction cleans up runtime extension state, then frees the context.</summary>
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
    ///   Creates a new context in the given runtime.
    /// </summary>
    /// <param name="ARuntime">
    ///   Owning runtime
    /// </param>
    constructor Create(ARuntime: IQuickJSRuntime);
    destructor Destroy; override;

    /// <summary>
    ///   Returns the internal context handle.
    /// </summary>
    property Handle: PJSContext read FHandle;

    /// <summary>
    ///   Returns the owning runtime.
    /// </summary>
    property Runtime: IQuickJSRuntime read FRuntime;

    /// <summary>
    ///   Evaluates JavaScript code.
    /// </summary>
    /// <param name="AScript">
    ///   JS code to run
    /// </param>
    /// <param name="AFileName">
    ///   File name (for debugging)
    /// </param>
    function Eval(const AScript: string; const AFileName: string = '<eval>'): TQuickJSValue;

    /// <summary>
    ///   Evaluates JavaScript code as a module.
    /// </summary>
    /// <param name="AScript">
    ///   JS module code to run
    /// </param>
    /// <param name="AFileName">
    ///   File name (for debugging)
    /// </param>
    function EvalModule(const AScript: string; const AFileName: string = '<module>'): TQuickJSValue; overload;

    /// <summary>
    ///   Evaluates as a module, specifying the <c>import.meta.main</c> value.
    /// </summary>
    /// <param name="AScript">JS module code to run</param>
    /// <param name="AFileName">Module name. Given a full path, relative imports and import.meta.dirname are based
    /// on that folder.</param>
    /// <param name="AIsMain">True for the entry module (<c>import.meta.main</c>)</param>
    function EvalModule(const AScript, AFileName: string; AIsMain: Boolean): TQuickJSValue; overload;

    /// <summary>
    ///   Installs the general runtime (console, setTimeout, fetch, fs, path, crypto, process, os etc.) into this context.
    ///   Calls QJS_InstallRuntime of lumiquickjs.dll.
    /// </summary>
    procedure InstallStandardRuntime;

    /// <summary>
    ///   Installs only the console object (including assert/count/clear etc., Pascal implementation). Using it together
    ///   with InstallStandardRuntime installs console twice, so use only one of the two.
    /// </summary>
    procedure InstallConsole;

    /// <summary>
    ///   Runs the unified event loop. Handles Promise microtasks, timers and async fetch completions, and returns when
    ///   there is nothing more to do. Call after running scripts that use async fetch / setTimeout / Promise.
    /// </summary>
    /// <param name="ACancelFlag">
    ///   Setting a non-zero value stops the loop (set from another thread). May be nil.
    /// </param>
    procedure RunEventLoop(ACancelFlag: PInteger = nil);

    /// <summary>
    ///   Polls events once (non-blocking). Resolves completed fetches and fires timers.
    /// </summary>
    /// <returns>
    ///   Number of remaining active timers plus fetches in progress (0 means no more async work to wait for)
    /// </returns>
    function PollEvents: Integer;

    /// <summary>
    ///   Returns the global object.
    /// </summary>
    function GetGlobalObject: TQuickJSValue;

    /// <summary>
    ///   Creates a new empty object.
    /// </summary>
    function NewObject: TQuickJSValue;

    /// <summary>
    ///   Creates a new empty array.
    /// </summary>
    function NewArray: TQuickJSValue;

    /// <summary>
    ///   Creates a JS string from a Delphi string.
    /// </summary>
    /// <param name="AValue">
    ///   Input string
    /// </param>
    function NewString(const AValue: string): TQuickJSValue;

    /// <summary>
    ///   Creates a JS number from an Int32.
    /// </summary>
    /// <param name="AValue">
    ///   Input value
    /// </param>
    function NewInt32(AValue: Int32): TQuickJSValue;

    /// <summary>
    ///   Creates a JS number from a Double.
    /// </summary>
    /// <param name="AValue">
    ///   Input value
    /// </param>
    function NewFloat64(AValue: Double): TQuickJSValue;

    /// <summary>
    ///   Creates a JS boolean from a Boolean.
    /// </summary>
    /// <param name="AValue">
    ///   Input value
    /// </param>
    function NewBool(AValue: Boolean): TQuickJSValue;

    /// <summary>
    ///   Parses a JSON string.
    /// </summary>
    /// <param name="AJSON">
    ///   JSON string
    /// </param>
    function ParseJSON(const AJSON: string): TQuickJSValue;

    /// <summary>
    ///   Converts a JS value to a JSON string.
    /// </summary>
    /// <param name="AValue">
    ///   Value to convert
    /// </param>
    function JSONStringify(const AValue: TQuickJSValue): string;

    /// <summary>
    ///   Registers a C function on the global object.
    /// </summary>
    /// <param name="AName">
    ///   Function name
    /// </param>
    /// <param name="AFunc">
    ///   C function pointer
    /// </param>
    /// <param name="AArgCount">
    ///   Number of arguments
    /// </param>
    procedure RegisterFunction(const AName: string; AFunc: TJSCFunction; AArgCount: Integer);

    /// <summary>
    ///   Calls a JS function.
    /// </summary>
    /// <param name="AFunc">
    ///   Function to call
    /// </param>
    /// <param name="AThis">
    ///   this object
    /// </param>
    /// <param name="AArgs">
    ///   Argument array
    /// </param>
    function Call(const AFunc, AThis: TQuickJSValue; const AArgs: array of TQuickJSValue): TQuickJSValue;

    /// <summary>
    ///   Throws an error.
    /// </summary>
    /// <param name="AMsg">
    ///   Error message
    /// </param>
    procedure ThrowError(const AMsg: string);

    /// <summary>
    ///   Gets the current exception message.
    /// </summary>
    function GetException: string;

    /// <summary>
    ///   Returns JS_NULL as a TQuickJSValue.
    /// </summary>
    function JSNull: TQuickJSValue;

    /// <summary>
    ///   Returns JS_UNDEFINED as a TQuickJSValue.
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
