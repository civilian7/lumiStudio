unit System.Script.QuickJS.Api;

/// <summary>
///   QuickJS DLL 바인딩 — low-level API
/// </summary>
/// <remarks>
///   quickjs-ng v0.18.0 헤더(quickjs.h)를 기반으로 작성.
///   32비트(NAN boxing)와 64비트(구조체) JSValue를 조건부 컴파일로 처리.
///   업스트림 버전을 올릴 때는 dll/quickjs/VENDOR.md 의 절차를 따르고
///   이 유닛의 선언을 quickjs.h 와 전수 대조할 것.
/// </remarks>

interface

{ delayed 는 Windows 전용 지시어라 W1002(Symbol 'DELAYED' is specific to a platform)가
  선언마다 뜬다. 이 유닛은 <b>Windows 전용 DLL 바인딩</b> 자체이므로 경고에 뜻이 없다 —
  유닛 범위로만 끈다(전역 억제 아님). }
{$WARN SYMBOL_PLATFORM OFF}


{$REGION 'uses'}
uses
  System.SysUtils,
  System.AnsiStrings;
{$ENDREGION}

// ---------------------------------------------------------------------------
//  DLL 이름
// ---------------------------------------------------------------------------

const
  QJS_LIB = 'lumiquickjs.dll';

// ---------------------------------------------------------------------------
//  Tag 상수
// ---------------------------------------------------------------------------

const
  JS_TAG_FIRST             = -9;
  JS_TAG_BIG_INT           = -9;
  JS_TAG_SYMBOL            = -8;
  JS_TAG_STRING            = -7;
  JS_TAG_STRING_ROPE       = -6;
  JS_TAG_MODULE            = -3;
  JS_TAG_FUNCTION_BYTECODE = -2;
  JS_TAG_OBJECT            = -1;

  JS_TAG_INT               = 0;
  JS_TAG_BOOL              = 1;
  JS_TAG_NULL              = 2;
  JS_TAG_UNDEFINED         = 3;
  JS_TAG_UNINITIALIZED     = 4;
  JS_TAG_CATCH_OFFSET      = 5;
  JS_TAG_EXCEPTION         = 6;
  JS_TAG_SHORT_BIG_INT     = 7;
  JS_TAG_FLOAT64           = 8;

// ---------------------------------------------------------------------------
//  Property flags
// ---------------------------------------------------------------------------

const
  JS_PROP_CONFIGURABLE  = 1 shl 0;
  JS_PROP_WRITABLE      = 1 shl 1;
  JS_PROP_ENUMERABLE    = 1 shl 2;
  JS_PROP_C_W_E         = JS_PROP_CONFIGURABLE or JS_PROP_WRITABLE or JS_PROP_ENUMERABLE;
  JS_PROP_LENGTH        = 1 shl 3;
  JS_PROP_TMASK         = 3 shl 4;
  JS_PROP_NORMAL        = 0 shl 4;
  JS_PROP_GETSET        = 1 shl 4;
  JS_PROP_VARREF        = 2 shl 4;
  JS_PROP_AUTOINIT      = 3 shl 4;

  JS_PROP_HAS_SHIFT        = 8;
  JS_PROP_HAS_CONFIGURABLE = 1 shl 8;
  JS_PROP_HAS_WRITABLE     = 1 shl 9;
  JS_PROP_HAS_ENUMERABLE   = 1 shl 10;
  JS_PROP_HAS_GET          = 1 shl 11;
  JS_PROP_HAS_SET          = 1 shl 12;
  JS_PROP_HAS_VALUE        = 1 shl 13;
  JS_PROP_THROW            = 1 shl 14;
  JS_PROP_THROW_STRICT     = 1 shl 15;

// ---------------------------------------------------------------------------
//  Eval flags
// ---------------------------------------------------------------------------

const
  JS_EVAL_TYPE_GLOBAL   = 0 shl 0;
  JS_EVAL_TYPE_MODULE   = 1 shl 0;
  JS_EVAL_TYPE_DIRECT   = 2 shl 0;
  JS_EVAL_TYPE_INDIRECT = 3 shl 0;
  JS_EVAL_TYPE_MASK     = 3 shl 0;

  JS_EVAL_FLAG_STRICT            = 1 shl 3;
  JS_EVAL_FLAG_COMPILE_ONLY      = 1 shl 5;
  JS_EVAL_FLAG_BACKTRACE_BARRIER = 1 shl 6;
  JS_EVAL_FLAG_ASYNC             = 1 shl 7;

// ---------------------------------------------------------------------------
//  GetOwnPropertyNames flags
// ---------------------------------------------------------------------------

const
  JS_GPN_STRING_MASK  = 1 shl 0;
  JS_GPN_SYMBOL_MASK  = 1 shl 1;
  JS_GPN_PRIVATE_MASK = 1 shl 2;
  JS_GPN_ENUM_ONLY    = 1 shl 4;
  JS_GPN_SET_ENUM     = 1 shl 5;

// ---------------------------------------------------------------------------
//  WriteObject / ReadObject flags
// ---------------------------------------------------------------------------

const
  JS_WRITE_OBJ_BYTECODE     = 1 shl 0;
  JS_WRITE_OBJ_SAB          = 1 shl 2;
  JS_WRITE_OBJ_REFERENCE    = 1 shl 3;
  JS_WRITE_OBJ_STRIP_SOURCE = 1 shl 4;
  JS_WRITE_OBJ_STRIP_DEBUG  = 1 shl 5;

  JS_READ_OBJ_BYTECODE  = 1 shl 0;
  JS_READ_OBJ_SAB       = 1 shl 2;
  JS_READ_OBJ_REFERENCE = 1 shl 3;

// ---------------------------------------------------------------------------
//  ClassID
// ---------------------------------------------------------------------------

const
  JS_INVALID_CLASS_ID = 0;

// ---------------------------------------------------------------------------
//  CFunction enum
// ---------------------------------------------------------------------------

const
  JS_CFUNC_generic                    = 0;
  JS_CFUNC_generic_magic              = 1;
  JS_CFUNC_constructor                = 2;
  JS_CFUNC_constructor_magic          = 3;
  JS_CFUNC_constructor_or_func        = 4;
  JS_CFUNC_constructor_or_func_magic  = 5;
  JS_CFUNC_f_f                        = 6;
  JS_CFUNC_f_f_f                      = 7;
  JS_CFUNC_getter                     = 8;
  JS_CFUNC_setter                     = 9;
  JS_CFUNC_getter_magic               = 10;
  JS_CFUNC_setter_magic               = 11;
  JS_CFUNC_iterator_next              = 12;

// ---------------------------------------------------------------------------
//  Call flags
// ---------------------------------------------------------------------------

const
  JS_CALL_FLAG_CONSTRUCTOR = 1 shl 0;

// ---------------------------------------------------------------------------
//  Default stack size
// ---------------------------------------------------------------------------

const
  JS_DEFAULT_STACK_SIZE = 1024 * 1024;

// ---------------------------------------------------------------------------
//  Atom
// ---------------------------------------------------------------------------

const
  JS_ATOM_NULL = 0;

// ---------------------------------------------------------------------------
//  JSEvalOptions version
// ---------------------------------------------------------------------------

const
  JS_EVAL_OPTIONS_VERSION = 1;

// ---------------------------------------------------------------------------
//  Opaque pointer types
// ---------------------------------------------------------------------------

type
  PInt32      = ^Int32;
  PUInt64     = ^UInt64;
  PJSRuntime  = Pointer;
  PJSContext  = Pointer;
  PPJSContext = ^PJSContext;
  PJSObject   = Pointer;
  JSAtom      = UInt32;
  PJSAtom     = ^JSAtom;
  JSClassID   = UInt32;
  PJSClassID  = ^JSClassID;
  PJSModuleDef = Pointer;

// ---------------------------------------------------------------------------
//  JSValue — 핵심 타입 (32비트/64비트 분기)
// ---------------------------------------------------------------------------

type
{$IFDEF CPUX64}
  JSValueUnion = record
    case Integer of
      0: (int32: Int32);
      1: (float64: Double);
      2: (ptr: Pointer);
      3: (short_big_int: Int32);
  end;

  JSValue = record
    u: JSValueUnion;
    tag: Int64;
  end;
{$ENDIF}

{$IFDEF CPUX86}
  JSValue = UInt64;
{$ENDIF}

  PJSValue = ^JSValue;

  /// <summary>
  ///   JSValueConst와 JSValue는 동일 (Delphi에서는 구분 불필요)
  /// </summary>
  JSValueConst = JSValue;
  PJSValueConst = PJSValue;

  /// <summary>
  ///   argv 배열 접근용 타입. 언제나 <c>PJSValueArray</c> 로 <b>가리켜서만</b> 쓴다 —
  ///   실제 길이는 엔진이 넘긴 <c>argc</c> 이고 이 타입은 그것을 모른다.
  /// </summary>
  /// <remarks>
  ///   주의: 범위를 <c>0..0</c> 으로 두면 인자 <b>두 개 이상</b>을 읽는 네이티브 함수가
  ///   전부 <c>W1012 Constant expression violates subrange bounds</c> 를 내고, 범위 검사를
  ///   켠 구성(<c>{$R+}</c> — IDE 템플릿의 Debug 가 그렇다)에서는 <b>런타임에 터진다</b>.
  ///   경고가 워낙 흔해져 아무도 읽지 않게 되는 것이 더 큰 문제다.
  ///   <c>MaxInt</c> 로 넓히는 것은 RTL 의 <c>TByteArray</c> 류와 같은 관례다 — 실제 메모리를
  ///   차지하지 않고, <c>argc</c> 를 넘겨 읽지 않을 책임은 그대로 부르는 쪽에 있다.
  /// </remarks>
  TJSValueArray = array[0..(MaxInt div SizeOf(JSValue)) - 1] of JSValue;
  PJSValueArray = ^TJSValueArray;

// ---------------------------------------------------------------------------
//  콜백 타입
// ---------------------------------------------------------------------------

type
  TJSCFunction = function(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
  TJSCFunctionMagic = function(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst; magic: Integer): JSValue; cdecl;

  /// <summary>
  ///   getter magic 콜백 시그니처 (JS_CFUNC_getter_magic)
  /// </summary>
  TJSGetterMagicFunc = function(ctx: PJSContext; this_val: JSValueConst; magic: Integer): JSValue; cdecl;

  /// <summary>
  ///   setter magic 콜백 시그니처 (JS_CFUNC_setter_magic)
  /// </summary>
  TJSSetterMagicFunc = function(ctx: PJSContext; this_val: JSValueConst; val: JSValueConst; magic: Integer): JSValue; cdecl;

  /// <summary>
  ///   constructor magic 콜백 시그니처 (JS_CFUNC_constructor_magic)
  /// </summary>
  TJSConstructorMagicFunc = function(ctx: PJSContext; new_target: JSValueConst; argc: Integer; argv: PJSValueConst; magic: Integer): JSValue; cdecl;
  TJSCFunctionData = function(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst; magic: Integer; func_data: PJSValueConst): JSValue; cdecl;
  TJSClassFinalizer = procedure(rt: PJSRuntime; val: JSValueConst); cdecl;
  TJSClassGCMark = procedure(rt: PJSRuntime; val: JSValueConst; mark_func: Pointer); cdecl;
  TJSClassCall = function(ctx: PJSContext; func_obj: JSValueConst; this_val: JSValueConst; argc: Integer; argv: PJSValueConst; flags: Integer): JSValue; cdecl;
  TJSModuleInitFunc = function(ctx: PJSContext; m: PJSModuleDef): Integer; cdecl;
  // quickjs-ng 0.18: 첫 인자가 런타임이 아니라 컨텍스트다(JSInterruptHandler(JSContext*, void*)).
  TJSInterruptHandler = function(ctx: PJSContext; opaque: Pointer): Integer; cdecl;
  { 주의: QuickJS 의 bool 은 C 의 stdbool(1바이트)이다 — 반환·인자 모두 Boolean 으로 받는다. LongBool(4바이트)로 받으면
    반환 레지스터의 위 바이트가 쓰레기라 거짓이 참으로 읽혔다(JS_IsFunction·JS_HasException·JS_IsStrictEqual 등). }
  TJSHostPromiseRejectionTracker = procedure(ctx: PJSContext; promise: JSValueConst; reason: JSValueConst; is_handled: Boolean; opaque: Pointer); cdecl;
  TJSJobFunc = function(ctx: PJSContext; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
  TJSRuntimeFinalizer = procedure(rt: PJSRuntime; arg: Pointer); cdecl;

  /// <summary>
  ///   외부 메모리로 만든 ArrayBuffer 의 백킹 메모리를 관리하는 콜백
  ///   (quickjs-ng v0.15 에서 JSFreeArrayBufferDataFunc 를 대체).
  /// </summary>
  /// <param name="size">
  ///   0 이면 ptr 을 해제하고 nil 을 반환해야 합니다. 그 외에는 size 바이트로
  ///   재할당한 새 포인터를 반환하고, 불가능하면 nil 을 반환합니다
  ///   (이때 ptr 은 계속 유효해야 하며 ArrayBuffer 는 현재 크기를 유지합니다).
  /// </param>
  TJSReallocArrayBufferDataFunc = function(rt: PJSRuntime; opaque: Pointer; ptr: Pointer; size: NativeUInt): Pointer; cdecl;
  TJSModuleNormalizeFunc = function(ctx: PJSContext; module_base_name: PAnsiChar; module_name: PAnsiChar; opaque: Pointer): PAnsiChar; cdecl;
  TJSModuleLoaderFunc = function(ctx: PJSContext; module_name: PAnsiChar; opaque: Pointer): PJSModuleDef; cdecl;
  TJSModuleLoaderFunc2 = function(ctx: PJSContext; module_name: PAnsiChar; opaque: Pointer; attributes: JSValueConst): PJSModuleDef; cdecl;

// ---------------------------------------------------------------------------
//  구조체
// ---------------------------------------------------------------------------

type
  JSMemoryUsage = record
    malloc_size: Int64;
    malloc_limit: Int64;
    memory_used_size: Int64;
    malloc_count: Int64;
    memory_used_count: Int64;
    atom_count: Int64;
    atom_size: Int64;
    str_count: Int64;
    str_size: Int64;
    obj_count: Int64;
    obj_size: Int64;
    prop_count: Int64;
    prop_size: Int64;
    shape_count: Int64;
    shape_size: Int64;
    js_func_count: Int64;
    js_func_size: Int64;
    js_func_code_size: Int64;
    js_func_pc2line_count: Int64;
    js_func_pc2line_size: Int64;
    c_func_count: Int64;
    array_count: Int64;
    fast_array_count: Int64;
    fast_array_elements: Int64;
    binary_object_count: Int64;
    binary_object_size: Int64;
  end;
  PJSMemoryUsage = ^JSMemoryUsage;

  // C 원형은 `bool is_enumerable; JSAtom atom;` — bool 은 1바이트다.
  // atom 이 4바이트 경계(오프셋 4)로 정렬되어 레코드 크기는 C 와 같은 8바이트가 된다.
  // (JS_GetOwnPropertyNames 가 돌려주는 배열의 stride 가 이 크기에 의존한다)
  JSPropertyEnum = record
    is_enumerable: Boolean;
    atom: JSAtom;
  end;
  PJSPropertyEnum = ^JSPropertyEnum;
  PPJSPropertyEnum = ^PJSPropertyEnum;

  JSPropertyDescriptor = record
    flags: Integer;
    value: JSValue;
    getter: JSValue;
    setter: JSValue;
  end;
  PJSPropertyDescriptor = ^JSPropertyDescriptor;

  JSClassExoticMethods = record
    get_own_property: Pointer;
    get_own_property_names: Pointer;
    delete_property: Pointer;
    define_own_property: Pointer;
    has_property: Pointer;
    get_property: Pointer;
    set_property: Pointer;
  end;
  PJSClassExoticMethods = ^JSClassExoticMethods;

  JSClassDef = record
    class_name: PAnsiChar;
    finalizer: TJSClassFinalizer;
    gc_mark: TJSClassGCMark;
    call: TJSClassCall;
    exotic: PJSClassExoticMethods;
  end;
  PJSClassDef = ^JSClassDef;

  JSEvalOptions = record
    version: Integer;
    eval_flags: Integer;
    filename: PAnsiChar;
    line_num: Integer;
  end;
  PJSEvalOptions = ^JSEvalOptions;

// C ABI 와의 크기 일치를 컴파일 타임에 못 박는다 — JS_GetOwnPropertyNames 가
// 돌려주는 배열을 인덱싱할 때 stride 가 어긋나면 조용히 깨지기 때문이다.
{$IF SizeOf(JSPropertyEnum) <> 8}
  {$MESSAGE Error 'JSPropertyEnum 크기가 C ABI(8바이트)와 다릅니다'}
{$IFEND}

// ---------------------------------------------------------------------------
//  DLL 함수 import — Runtime
// ---------------------------------------------------------------------------

function  JS_NewRuntime: PJSRuntime; cdecl; external QJS_LIB delayed;
procedure JS_FreeRuntime(rt: PJSRuntime); cdecl; external QJS_LIB delayed;
procedure JS_SetRuntimeInfo(rt: PJSRuntime; info: PAnsiChar); cdecl; external QJS_LIB delayed;
procedure JS_SetMemoryLimit(rt: PJSRuntime; limit: NativeUInt); cdecl; external QJS_LIB delayed;
procedure JS_SetMaxStackSize(rt: PJSRuntime; stack_size: NativeUInt); cdecl; external QJS_LIB delayed;
procedure JS_SetDumpFlags(rt: PJSRuntime; flags: UInt64); cdecl; external QJS_LIB delayed;
function  JS_GetDumpFlags(rt: PJSRuntime): UInt64; cdecl; external QJS_LIB delayed;
function  JS_GetGCThreshold(rt: PJSRuntime): NativeUInt; cdecl; external QJS_LIB delayed;
procedure JS_SetGCThreshold(rt: PJSRuntime; gc_threshold: NativeUInt); cdecl; external QJS_LIB delayed;
procedure JS_UpdateStackTop(rt: PJSRuntime); cdecl; external QJS_LIB delayed;
procedure JS_RunGC(rt: PJSRuntime); cdecl; external QJS_LIB delayed;
// gc_mark 콜백 안에서 보유 중인 JSValue 를 마킹할 때 사용. mark_func 는 콜백이 받은 포인터.
procedure JS_MarkValue(rt: PJSRuntime; val: JSValueConst; mark_func: Pointer); cdecl; external QJS_LIB delayed;
function  JS_IsLiveObject(rt: PJSRuntime; obj: JSValueConst): Boolean; cdecl; external QJS_LIB delayed;
function  JS_GetRuntimeOpaque(rt: PJSRuntime): Pointer; cdecl; external QJS_LIB delayed;
procedure JS_SetRuntimeOpaque(rt: PJSRuntime; opaque: Pointer); cdecl; external QJS_LIB delayed;
function  JS_AddRuntimeFinalizer(rt: PJSRuntime; finalizer: TJSRuntimeFinalizer; arg: Pointer): Integer; cdecl; external QJS_LIB delayed;
procedure JS_SetInterruptHandler(rt: PJSRuntime; cb: TJSInterruptHandler; opaque: Pointer); cdecl; external QJS_LIB delayed;
procedure JS_SetCanBlock(rt: PJSRuntime; can_block: Boolean); cdecl; external QJS_LIB delayed;
procedure JS_SetHostPromiseRejectionTracker(rt: PJSRuntime; cb: TJSHostPromiseRejectionTracker; opaque: Pointer); cdecl; external QJS_LIB delayed;
procedure JS_ComputeMemoryUsage(rt: PJSRuntime; s: PJSMemoryUsage); cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — Context
// ---------------------------------------------------------------------------

function  JS_NewContext(rt: PJSRuntime): PJSContext; cdecl; external QJS_LIB delayed;
procedure JS_FreeContext(ctx: PJSContext); cdecl; external QJS_LIB delayed;
function  JS_DupContext(ctx: PJSContext): PJSContext; cdecl; external QJS_LIB delayed;
function  JS_GetContextOpaque(ctx: PJSContext): Pointer; cdecl; external QJS_LIB delayed;
procedure JS_SetContextOpaque(ctx: PJSContext; opaque: Pointer); cdecl; external QJS_LIB delayed;
function  JS_GetRuntime(ctx: PJSContext): PJSRuntime; cdecl; external QJS_LIB delayed;
procedure JS_SetClassProto(ctx: PJSContext; class_id: JSClassID; obj: JSValue); cdecl; external QJS_LIB delayed;
function  JS_GetClassProto(ctx: PJSContext; class_id: JSClassID): JSValue; cdecl; external QJS_LIB delayed;
function  JS_GetFunctionProto(ctx: PJSContext): JSValue; cdecl; external QJS_LIB delayed;

// Context — intrinsics
// 주의: JS_AddIntrinsicRegExpCompiler 만 void 이고 나머지 intrinsic 등록 함수는
// 모두 int 를 반환한다(0=성공, -1=실패). 반환값을 무시해도 되지만 선언은 맞춰 둔다.
function  JS_NewContextRaw(rt: PJSRuntime): PJSContext; cdecl; external QJS_LIB delayed;
function  JS_AddIntrinsicBaseObjects(ctx: PJSContext): Integer; cdecl; external QJS_LIB delayed;
function  JS_AddIntrinsicDate(ctx: PJSContext): Integer; cdecl; external QJS_LIB delayed;
function  JS_AddIntrinsicEval(ctx: PJSContext): Integer; cdecl; external QJS_LIB delayed;
procedure JS_AddIntrinsicRegExpCompiler(ctx: PJSContext); cdecl; external QJS_LIB delayed;
function  JS_AddIntrinsicRegExp(ctx: PJSContext): Integer; cdecl; external QJS_LIB delayed;
function  JS_AddIntrinsicJSON(ctx: PJSContext): Integer; cdecl; external QJS_LIB delayed;
function  JS_AddIntrinsicProxy(ctx: PJSContext): Integer; cdecl; external QJS_LIB delayed;
function  JS_AddIntrinsicMapSet(ctx: PJSContext): Integer; cdecl; external QJS_LIB delayed;
function  JS_AddIntrinsicTypedArrays(ctx: PJSContext): Integer; cdecl; external QJS_LIB delayed;
function  JS_AddIntrinsicPromise(ctx: PJSContext): Integer; cdecl; external QJS_LIB delayed;
function  JS_AddIntrinsicBigInt(ctx: PJSContext): Integer; cdecl; external QJS_LIB delayed;
function  JS_AddIntrinsicWeakRef(ctx: PJSContext): Integer; cdecl; external QJS_LIB delayed;
function  JS_AddPerformance(ctx: PJSContext): Integer; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — Value creation / conversion
// ---------------------------------------------------------------------------

procedure JS_FreeValue(ctx: PJSContext; v: JSValue); cdecl; external QJS_LIB delayed;
procedure JS_FreeValueRT(rt: PJSRuntime; v: JSValue); cdecl; external QJS_LIB delayed;
function  JS_DupValue(ctx: PJSContext; v: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_DupValueRT(rt: PJSRuntime; v: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_ToBool(ctx: PJSContext; val: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function  JS_ToNumber(ctx: PJSContext; val: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_ToInt32(ctx: PJSContext; pres: PInt32; val: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function  JS_ToInt64(ctx: PJSContext; pres: PInt64; val: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function  JS_ToIndex(ctx: PJSContext; plen: PUInt64; val: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function  JS_ToFloat64(ctx: PJSContext; pres: PDouble; val: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function  JS_ToBigInt64(ctx: PJSContext; pres: PInt64; val: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function  JS_ToBigUint64(ctx: PJSContext; pres: PUInt64; val: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function  JS_ToInt64Ext(ctx: PJSContext; pres: PInt64; val: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function  JS_NewNumber(ctx: PJSContext; d: Double): JSValue; cdecl; external QJS_LIB delayed;
function  JS_NewBigInt64(ctx: PJSContext; v: Int64): JSValue; cdecl; external QJS_LIB delayed;
function  JS_NewBigUint64(ctx: PJSContext; v: UInt64): JSValue; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — String
// ---------------------------------------------------------------------------

function  JS_NewStringLen(ctx: PJSContext; str1: PAnsiChar; len1: NativeUInt): JSValue; cdecl; external QJS_LIB delayed;
function  JS_NewAtomString(ctx: PJSContext; str: PAnsiChar): JSValue; cdecl; external QJS_LIB delayed;
function  JS_ToString(ctx: PJSContext; val: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_ToPropertyKey(ctx: PJSContext; val: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_ToCStringLen2(ctx: PJSContext; plen: PNativeUInt; val1: JSValueConst; cesu8: Boolean): PAnsiChar; cdecl; external QJS_LIB delayed;
procedure JS_FreeCString(ctx: PJSContext; ptr: PAnsiChar); cdecl; external QJS_LIB delayed;
procedure JS_FreeCStringRT(rt: PJSRuntime; ptr: PAnsiChar); cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — Atom
// ---------------------------------------------------------------------------

function  JS_NewAtomLen(ctx: PJSContext; str: PAnsiChar; len: NativeUInt): JSAtom; cdecl; external QJS_LIB delayed;
function  JS_NewAtom(ctx: PJSContext; str: PAnsiChar): JSAtom; cdecl; external QJS_LIB delayed;
function  JS_NewAtomUInt32(ctx: PJSContext; n: UInt32): JSAtom; cdecl; external QJS_LIB delayed;
function  JS_DupAtom(ctx: PJSContext; v: JSAtom): JSAtom; cdecl; external QJS_LIB delayed;
procedure JS_FreeAtom(ctx: PJSContext; v: JSAtom); cdecl; external QJS_LIB delayed;
function  JS_AtomToValue(ctx: PJSContext; atom: JSAtom): JSValue; cdecl; external QJS_LIB delayed;
function  JS_AtomToString(ctx: PJSContext; atom: JSAtom): JSValue; cdecl; external QJS_LIB delayed;
function  JS_ValueToAtom(ctx: PJSContext; val: JSValueConst): JSAtom; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — Object
// ---------------------------------------------------------------------------

function  JS_NewObject(ctx: PJSContext): JSValue; cdecl; external QJS_LIB delayed;
function  JS_NewObjectProtoClass(ctx: PJSContext; proto: JSValueConst; class_id: JSClassID): JSValue; cdecl; external QJS_LIB delayed;
function  JS_NewObjectClass(ctx: PJSContext; class_id: JSClassID): JSValue; cdecl; external QJS_LIB delayed;
function  JS_NewObjectProto(ctx: PJSContext; proto: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_NewArray(ctx: PJSContext): JSValue; cdecl; external QJS_LIB delayed;
function  JS_IsArray(val: JSValueConst): Boolean; cdecl; external QJS_LIB delayed;
function  JS_IsFunction(ctx: PJSContext; val: JSValueConst): Boolean; cdecl; external QJS_LIB delayed;
function  JS_IsConstructor(ctx: PJSContext; val: JSValueConst): Boolean; cdecl; external QJS_LIB delayed;
function  JS_SetConstructorBit(ctx: PJSContext; func_obj: JSValueConst; val: Boolean): Boolean; cdecl; external QJS_LIB delayed;
function  JS_IsError(val: JSValueConst): Boolean; cdecl; external QJS_LIB delayed;
function  JS_ToObject(ctx: PJSContext; val: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — Property
// ---------------------------------------------------------------------------

function  JS_GetProperty(ctx: PJSContext; this_obj: JSValueConst; prop: JSAtom): JSValue; cdecl; external QJS_LIB delayed;
function  JS_GetPropertyUint32(ctx: PJSContext; this_obj: JSValueConst; idx: UInt32): JSValue; cdecl; external QJS_LIB delayed;
function  JS_GetPropertyInt64(ctx: PJSContext; this_obj: JSValueConst; idx: Int64): JSValue; cdecl; external QJS_LIB delayed;
function  JS_GetPropertyStr(ctx: PJSContext; this_obj: JSValueConst; prop: PAnsiChar): JSValue; cdecl; external QJS_LIB delayed;
function  JS_SetProperty(ctx: PJSContext; this_obj: JSValueConst; prop: JSAtom; val: JSValue): Integer; cdecl; external QJS_LIB delayed;
function  JS_SetPropertyUint32(ctx: PJSContext; this_obj: JSValueConst; idx: UInt32; val: JSValue): Integer; cdecl; external QJS_LIB delayed;
function  JS_SetPropertyInt64(ctx: PJSContext; this_obj: JSValueConst; idx: Int64; val: JSValue): Integer; cdecl; external QJS_LIB delayed;
function  JS_SetPropertyStr(ctx: PJSContext; this_obj: JSValueConst; prop: PAnsiChar; val: JSValue): Integer; cdecl; external QJS_LIB delayed;
function  JS_HasProperty(ctx: PJSContext; this_obj: JSValueConst; prop: JSAtom): Integer; cdecl; external QJS_LIB delayed;
function  JS_DeleteProperty(ctx: PJSContext; obj: JSValueConst; prop: JSAtom; flags: Integer): Integer; cdecl; external QJS_LIB delayed;
function  JS_IsExtensible(ctx: PJSContext; obj: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function  JS_PreventExtensions(ctx: PJSContext; obj: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function  JS_SetPrototype(ctx: PJSContext; obj: JSValueConst; proto_val: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function  JS_GetPrototype(ctx: PJSContext; val: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_GetLength(ctx: PJSContext; obj: JSValueConst; pres: PInt64): Integer; cdecl; external QJS_LIB delayed;
function  JS_SetLength(ctx: PJSContext; obj: JSValueConst; len: Int64): Integer; cdecl; external QJS_LIB delayed;
function  JS_DefineProperty(ctx: PJSContext; this_obj: JSValueConst; prop: JSAtom; val, getter, setter: JSValueConst; flags: Integer): Integer; cdecl; external QJS_LIB delayed;
function  JS_DefinePropertyValue(ctx: PJSContext; this_obj: JSValueConst; prop: JSAtom; val: JSValue; flags: Integer): Integer; cdecl; external QJS_LIB delayed;
function  JS_DefinePropertyValueUint32(ctx: PJSContext; this_obj: JSValueConst; idx: UInt32; val: JSValue; flags: Integer): Integer; cdecl; external QJS_LIB delayed;
function  JS_DefinePropertyValueStr(ctx: PJSContext; this_obj: JSValueConst; prop: PAnsiChar; val: JSValue; flags: Integer): Integer; cdecl; external QJS_LIB delayed;
function  JS_DefinePropertyGetSet(ctx: PJSContext; this_obj: JSValueConst; prop: JSAtom; getter, setter: JSValue; flags: Integer): Integer; cdecl; external QJS_LIB delayed;
function  JS_GetOwnPropertyNames(ctx: PJSContext; ptab: PPJSPropertyEnum; plen: PUInt32; obj: JSValueConst; flags: Integer): Integer; cdecl; external QJS_LIB delayed;
function  JS_GetOwnProperty(ctx: PJSContext; desc: PJSPropertyDescriptor; obj: JSValueConst; prop: JSAtom): Integer; cdecl; external QJS_LIB delayed;
procedure JS_FreePropertyEnum(ctx: PJSContext; tab: PJSPropertyEnum; len: UInt32); cdecl; external QJS_LIB delayed;
function  JS_SetOpaque(obj: JSValueConst; opaque: Pointer): Integer; cdecl; external QJS_LIB delayed;
function  JS_GetOpaque(obj: JSValueConst; class_id: JSClassID): Pointer; cdecl; external QJS_LIB delayed;
function  JS_GetOpaque2(ctx: PJSContext; obj: JSValueConst; class_id: JSClassID): Pointer; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — Function / Call
// ---------------------------------------------------------------------------

function  JS_Call(ctx: PJSContext; func_obj, this_obj: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_Invoke(ctx: PJSContext; this_val: JSValueConst; atom: JSAtom; argc: Integer; argv: PJSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_CallConstructor(ctx: PJSContext; func_obj: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_CallConstructor2(ctx: PJSContext; func_obj, new_target: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_NewCFunction2(ctx: PJSContext; func: TJSCFunction; name: PAnsiChar; length: Integer; cproto: Integer; magic: Integer): JSValue; cdecl; external QJS_LIB delayed;
function  JS_NewCFunctionData(ctx: PJSContext; func: TJSCFunctionData; length, magic, data_len: Integer; data: PJSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_SetConstructor(ctx: PJSContext; func_obj, proto: JSValueConst): Integer; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — Eval
// ---------------------------------------------------------------------------

function  JS_Eval(ctx: PJSContext; input: PAnsiChar; input_len: NativeUInt; filename: PAnsiChar; eval_flags: Integer): JSValue; cdecl; external QJS_LIB delayed;
function  JS_Eval2(ctx: PJSContext; input: PAnsiChar; input_len: NativeUInt; options: PJSEvalOptions): JSValue; cdecl; external QJS_LIB delayed;
function  JS_EvalThis(ctx: PJSContext; this_obj: JSValueConst; input: PAnsiChar; input_len: NativeUInt; filename: PAnsiChar; eval_flags: Integer): JSValue; cdecl; external QJS_LIB delayed;
function  JS_EvalFunction(ctx: PJSContext; fun_obj: JSValue): JSValue; cdecl; external QJS_LIB delayed;
function  JS_GetGlobalObject(ctx: PJSContext): JSValue; cdecl; external QJS_LIB delayed;
function  JS_DetectModule(input: PAnsiChar; input_len: NativeUInt): Boolean; cdecl; external QJS_LIB delayed;
function  JS_ResolveModule(ctx: PJSContext; obj: JSValueConst): Integer; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — JSON
// ---------------------------------------------------------------------------

function  JS_ParseJSON(ctx: PJSContext; buf: PAnsiChar; buf_len: NativeUInt; filename: PAnsiChar): JSValue; cdecl; external QJS_LIB delayed;
function  JS_JSONStringify(ctx: PJSContext; obj, replacer, space0: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — Error
// ---------------------------------------------------------------------------

function  JS_Throw(ctx: PJSContext; obj: JSValue): JSValue; cdecl; external QJS_LIB delayed;
function  JS_GetException(ctx: PJSContext): JSValue; cdecl; external QJS_LIB delayed;
function  JS_HasException(ctx: PJSContext): Boolean; cdecl; external QJS_LIB delayed;
function  JS_NewError(ctx: PJSContext): JSValue; cdecl; external QJS_LIB delayed;
function  JS_ThrowOutOfMemory(ctx: PJSContext): JSValue; cdecl; external QJS_LIB delayed;
procedure JS_SetUncatchableError(ctx: PJSContext; val: JSValueConst); cdecl; external QJS_LIB delayed;
procedure JS_ClearUncatchableError(ctx: PJSContext; val: JSValueConst); cdecl; external QJS_LIB delayed;
procedure JS_ResetUncatchableError(ctx: PJSContext); cdecl; external QJS_LIB delayed;
function  JS_IsUncatchableError(val: JSValueConst): Boolean; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — Class
// ---------------------------------------------------------------------------

function  JS_NewClassID(rt: PJSRuntime; pclass_id: PJSClassID): JSClassID; cdecl; external QJS_LIB delayed;
function  JS_GetClassID(v: JSValueConst): JSClassID; cdecl; external QJS_LIB delayed;
function  JS_NewClass(rt: PJSRuntime; class_id: JSClassID; class_def: PJSClassDef): Integer; cdecl; external QJS_LIB delayed;
function  JS_IsRegisteredClass(rt: PJSRuntime; class_id: JSClassID): Boolean; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — Module
// ---------------------------------------------------------------------------

function  JS_NewCModule(ctx: PJSContext; name_str: PAnsiChar; func: TJSModuleInitFunc): PJSModuleDef; cdecl; external QJS_LIB delayed;
function  JS_AddModuleExport(ctx: PJSContext; m: PJSModuleDef; name_str: PAnsiChar): Integer; cdecl; external QJS_LIB delayed;
function  JS_SetModuleExport(ctx: PJSContext; m: PJSModuleDef; export_name: PAnsiChar; val: JSValue): Integer; cdecl; external QJS_LIB delayed;
function  JS_GetImportMeta(ctx: PJSContext; m: PJSModuleDef): JSValue; cdecl; external QJS_LIB delayed;
function  JS_GetModuleName(ctx: PJSContext; m: PJSModuleDef): JSAtom; cdecl; external QJS_LIB delayed;
function  JS_GetModuleNamespace(ctx: PJSContext; m: PJSModuleDef): JSValue; cdecl; external QJS_LIB delayed;
procedure JS_SetModuleLoaderFunc(rt: PJSRuntime; module_normalize: TJSModuleNormalizeFunc; module_loader: TJSModuleLoaderFunc; opaque: Pointer); cdecl; external QJS_LIB delayed;

type
  TJSModuleCheckSupportedImportAttributes = function(ctx: PJSContext; opaque: Pointer; attributes: JSValueConst): Integer; cdecl;

procedure JS_SetModuleLoaderFunc2(rt: PJSRuntime; module_normalize: TJSModuleNormalizeFunc; module_loader: TJSModuleLoaderFunc2; module_check_attrs: TJSModuleCheckSupportedImportAttributes; opaque: Pointer); cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — quickjs-libc (QJS_BUILD_LIBC=ON 필요)
// ---------------------------------------------------------------------------

procedure js_std_init_handlers(rt: PJSRuntime); cdecl; external QJS_LIB delayed;
procedure js_std_free_handlers(rt: PJSRuntime); cdecl; external QJS_LIB delayed;
procedure js_std_add_helpers(ctx: PJSContext; argc: Integer; argv: PPAnsiChar); cdecl; external QJS_LIB delayed;
procedure js_std_dump_error(ctx: PJSContext); cdecl; external QJS_LIB delayed;
function  js_std_loop(ctx: PJSContext): Integer; cdecl; external QJS_LIB delayed;
function  js_std_loop_once(ctx: PJSContext): Integer; cdecl; external QJS_LIB delayed;
function  js_std_await(ctx: PJSContext; obj: JSValue): JSValue; cdecl; external QJS_LIB delayed;
function  js_init_module_std(ctx: PJSContext; module_name: PAnsiChar): PJSModuleDef; cdecl; external QJS_LIB delayed;
function  js_init_module_os(ctx: PJSContext; module_name: PAnsiChar): PJSModuleDef; cdecl; external QJS_LIB delayed;
function  js_init_module_bjson(ctx: PJSContext; module_name: PAnsiChar): PJSModuleDef; cdecl; external QJS_LIB delayed;
function  js_module_loader(ctx: PJSContext; module_name: PAnsiChar; opaque: Pointer; attributes: JSValueConst): PJSModuleDef; cdecl; external QJS_LIB delayed;
function  js_module_set_import_meta(ctx: PJSContext; func_val: JSValueConst; use_realpath: Boolean; is_main: Boolean): Integer; cdecl; external QJS_LIB delayed;
function  js_module_check_attributes(ctx: PJSContext; opaque: Pointer; attributes: JSValueConst): Integer; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — Job / Promise
// ---------------------------------------------------------------------------

function  JS_EnqueueJob(ctx: PJSContext; job_func: TJSJobFunc; argc: Integer; argv: PJSValueConst): Integer; cdecl; external QJS_LIB delayed;
function  JS_IsJobPending(rt: PJSRuntime): Boolean; cdecl; external QJS_LIB delayed;
function  JS_ExecutePendingJob(rt: PJSRuntime; pctx: PPJSContext): Integer; cdecl; external QJS_LIB delayed;
function  JS_NewPromiseCapability(ctx: PJSContext; resolving_funcs: PJSValue): JSValue; cdecl; external QJS_LIB delayed;
function  JS_PromiseState(ctx: PJSContext; promise: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function  JS_PromiseResult(ctx: PJSContext; promise: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_IsPromise(val: JSValueConst): Boolean; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — 런타임 확장 (lumiquickjs runtime)
// ---------------------------------------------------------------------------

const
  /// <summary>TextEncoder/TextDecoder · crypto · structuredClone</summary>
  QJS_FEATURE_WEB           = $0001;
  /// <summary>setTimeout / setInterval / clearTimeout / clearInterval / sleep</summary>
  QJS_FEATURE_TIMERS        = $0002;
  /// <summary>fetch()</summary>
  QJS_FEATURE_FETCH         = $0004;
  /// <summary>console.*</summary>
  QJS_FEATURE_CONSOLE       = $0008;
  /// <summary>require() 와 (QJS_InstallRuntimeEx 에서는) ES 모듈 로더</summary>
  QJS_FEATURE_MODULES       = $0010;
  /// <summary>path · os</summary>
  QJS_FEATURE_NODE_COMPAT   = $0020;
  /// <summary>fs</summary>
  QJS_FEATURE_FS            = $0040;
  /// <summary>process</summary>
  QJS_FEATURE_PROCESS       = $0080;
  /// <summary>child_process</summary>
  QJS_FEATURE_CHILD_PROCESS = $0100;
  /// <summary>
  ///   Intl.NumberFormat · Intl.Collator · Intl.getCanonicalLocales 와
  ///   Number/BigInt.prototype.toLocaleString · String.prototype.localeCompare.
  ///   주의: 윈도우의 <c>icu.dll</c> 위에 얹습니다. ICU 가 없는 PC 에서는 내장 ko/en 폴백이
  ///   답하지만 <c>Intl</c> 전역은 <b>어느 쪽이든 반드시 존재</b>합니다.
  /// </summary>
  QJS_FEATURE_INTL          = $0200;
  /// <summary>위의 전부</summary>
  QJS_FEATURE_ALL           = $03FF;

  /// <summary>QJS_RunEventLoopEx: 더 할 일이 없어 끝났다</summary>
  QJS_LOOP_IDLE      = 0;
  /// <summary>QJS_RunEventLoopEx: 제한 시간이 지났다</summary>
  QJS_LOOP_TIMEOUT   = 1;
  /// <summary>QJS_RunEventLoopEx: 취소 플래그가 섰다</summary>
  QJS_LOOP_CANCELLED = 2;

type
  /// <summary>
  ///   console 출력 콜백 (UTF-16)
  /// </summary>
  TQJSConsoleCallback = procedure(ALevel: PWideChar; AText: PWideChar; AUserData: Pointer); stdcall;

  /// <summary>
  ///   QJS_RunEventLoopEx 가 대기 중에 부르는 UI 메시지 펌프 콜백
  /// </summary>
  TQJSPumpCallback = procedure(AUserData: Pointer); stdcall;

  /// <summary>
  ///   QJS_InstallRuntimeEx 옵션. <c>Size</c> 는 반드시 <c>SizeOf(TQJSOptions)</c> 여야 하며
  ///   DLL 이 이 값으로 버전을 판별합니다(다르면 -1 을 돌려줍니다).
  /// </summary>
  TQJSOptions = record
    /// <summary>SizeOf(TQJSOptions)</summary>
    Size: UInt32;
    /// <summary>QJS_FEATURE_* 비트 조합</summary>
    Features: UInt32;
    /// <summary>이 컨텍스트의 기준 디렉터리. nil 이면 QJS_SetScriptDir 의 값을 씁니다.</summary>
    ScriptDir: PWideChar;
    /// <summary>이 컨텍스트의 console 콜백. nil 이면 QJS_SetConsoleCallback 의 값을 씁니다.</summary>
    ConsoleCallback: TQJSConsoleCallback;
    /// <summary>ConsoleCallback 에 그대로 전달되는 값</summary>
    UserData: Pointer;
  end;
  PQJSOptions = ^TQJSOptions;

/// <summary>
///   범용 런타임 API를 컨텍스트에 설치 (console, setTimeout, fetch)
/// </summary>
/// <remarks>
///   구버전 계약 그대로 전 기능을 설치하되 <b>ES 모듈 로더는 설치하지 않습니다</b> —
///   필요하면 <c>QJS_InstallModuleLoader</c> 를 따로 부릅니다.
/// </remarks>
procedure QJS_InstallRuntime(ACtx: PJSContext); stdcall; external QJS_LIB delayed;

/// <summary>
///   선택한 기능만 설치합니다. AOptions 가 nil 이면 전 기능 + 기본값입니다.
/// </summary>
/// <param name="ACtx">대상 컨텍스트</param>
/// <param name="AOptions">기능 플래그·기준 디렉터리·console 콜백 (nil 가능)</param>
/// <returns>성공 0, 실패 -1 (옵션의 Size 가 맞지 않으면 -1)</returns>
/// <remarks>
///   <c>QJS_FEATURE_MODULES</c> 가 켜져 있으면 런타임에 ES 모듈 로더까지 함께 설치합니다.
/// </remarks>
function QJS_InstallRuntimeEx(ACtx: PJSContext; AOptions: PQJSOptions): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   프로세스 <b>기본</b> console 출력 콜백. 자기 콜백이 없는 컨텍스트가 이 값을 씁니다.
///   nil이면 stdout/stderr 출력.
/// </summary>
procedure QJS_SetConsoleCallback(ACallback: TQJSConsoleCallback; AUserData: Pointer); stdcall; external QJS_LIB delayed;

/// <summary>
///   컨텍스트 전용 console 콜백. nil 이면 프로세스 기본값으로 되돌아갑니다.
/// </summary>
procedure QJS_SetContextConsoleCallback(ACtx: PJSContext; ACallback: TQJSConsoleCallback; AUserData: Pointer); stdcall; external QJS_LIB delayed;

/// <summary>
///   타이머 틱 (레거시, QJS_PollEvents 사용 권장)
/// </summary>
function QJS_TimerTick(ACtx: PJSContext): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   이 컨텍스트의 타이머·require 캐시·대기 중 fetch 를 해제합니다. JSContext 해제 전 호출.
/// </summary>
/// <remarks>
///   주의: 다른 컨텍스트의 상태는 건드리지 않습니다. 여러 번 불러도 안전합니다.
/// </remarks>
procedure QJS_Cleanup(ACtx: PJSContext); stdcall; external QJS_LIB delayed;

/// <summary>
///   이 컨텍스트의 완료된 fetch 와 기한이 지난 타이머를 처리합니다(비차단).
/// </summary>
/// <returns>
///   이 컨텍스트의 활성 타이머 수 + 진행 중 fetch 수 (0이면 할 일 없음)
/// </returns>
function QJS_PollEvents(ACtx: PJSContext): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   통합 이벤트 루프. PendingJob + libuv를 DLL 내부에서 처리.
/// </summary>
/// <param name="ACtx">
///   JSContext 핸들
/// </param>
/// <param name="AProcessMessages">
///   UI 메시지 펌프 콜백 (nil 가능)
/// </param>
/// <param name="ACancelFlag">
///   0이 아닌 값으로 설정하면 루프 중단 (nil 가능)
/// </param>
procedure QJS_RunEventLoop(ACtx: PJSContext; AProcessMessages: Pointer; ACancelFlag: PInteger); stdcall; external QJS_LIB delayed;

/// <summary>
///   제한 시간과 메시지 펌프를 받는 이벤트 루프.
/// </summary>
/// <param name="ACtx">JSContext 핸들</param>
/// <param name="ATimeoutMs">제한 시간(밀리초). 음수면 무제한.</param>
/// <param name="APump">대기 중에 부를 UI 펌프 (nil 가능). 지정하면 창 메시지가 도착할 때 깨어납니다.</param>
/// <param name="APumpUserData">APump 에 전달할 값</param>
/// <param name="ACancelFlag">0이 아닌 값으로 설정하면 루프 중단 (nil 가능)</param>
/// <returns>QJS_LOOP_IDLE / QJS_LOOP_TIMEOUT / QJS_LOOP_CANCELLED</returns>
function QJS_RunEventLoopEx(ACtx: PJSContext; ATimeoutMs: Integer; APump: TQJSPumpCallback;
  APumpUserData: Pointer; ACancelFlag: PInteger): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   프로세스 <b>기본</b> 모듈 검색 기준 디렉터리 (UTF-16)
/// </summary>
procedure QJS_SetScriptDir(ADir: PWideChar); stdcall; external QJS_LIB delayed;

/// <summary>
///   컨텍스트 전용 기준 디렉터리. nil 이면 프로세스 기본값으로 되돌아갑니다.
/// </summary>
procedure QJS_SetContextScriptDir(ACtx: PJSContext; ADir: PWideChar); stdcall; external QJS_LIB delayed;

/// <summary>
///   런타임에 ES module 로더를 등록합니다(normalize + loader + import attributes).
/// </summary>
procedure QJS_InstallModuleLoader(ARuntime: PJSRuntime); stdcall; external QJS_LIB delayed;

/// <summary>
///   <c>JS_EVAL_TYPE_MODULE or JS_EVAL_FLAG_COMPILE_ONLY</c> 로 컴파일한 모듈의
///   <c>import.meta</c>(url · filename · dirname · main · resolve)를 채웁니다.
/// </summary>
/// <param name="ACtx">컨텍스트</param>
/// <param name="AModuleFunc">COMPILE_ONLY 평가가 돌려준 값</param>
/// <param name="AIsMain">진입 모듈이면 1</param>
/// <returns>성공 0, 실패 -1(예외가 설정됨)</returns>
/// <remarks>
///   주의: 반드시 <b>평가 전</b>에 부릅니다. 평가한 뒤에 채우면 모듈 본문이 이미
///   <c>import.meta.url</c> 을 undefined 로 읽은 뒤입니다.
/// </remarks>
function QJS_SetImportMeta(ACtx: PJSContext; AModuleFunc: JSValueConst; AIsMain: Integer): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   UTF-8 소스에 ES 모듈 구문(import/export)이 있으면 1.
/// </summary>
function QJS_DetectModuleSyntax(ASource: PAnsiChar; ALength: NativeUInt): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   이 컨텍스트의 fetch 기본 시간 제한(밀리초)을 정합니다.
/// </summary>
/// <param name="ACtx">대상 컨텍스트</param>
/// <param name="AConnectMs">주소 해석·연결 제한. 0 이하면 내장 기본값(10000)</param>
/// <param name="AReceiveMs">송신·수신의 <b>무진척</b> 제한. 0 이하면 내장 기본값(30000)</param>
/// <returns>0. 그 컨텍스트에 런타임이 설치돼 있지 않으면 -1</returns>
/// <remarks>
///   요청 하나만 다르게 하려면 JS 에서 <c>fetch(url, { connectTimeout, timeout, totalTimeout })</c>
///   를 준다 — 그쪽이 이 기본값을 덮는다.
///   <para>주의: <c>AReceiveMs</c>(=JS 의 <c>timeout</c>)는 <b>무진척 기한</b>이다 — 「이만큼 아무것도
///   못 받으면 끊는다」. 느리지만 계속 오고 있는 전송은 아무리 오래 걸려도 끊기지 않는다.
///   총 시간을 자르려면 요청별 <c>totalTimeout</c> 이나 표준 <c>AbortSignal.timeout(ms)</c> 을 쓴다.</para>
///   <para>주의: 기한이 지나면 Promise 는 이름이 <c>TimeoutError</c> 인 Error 로 거절되고 전송이
///   실제로 끊긴다. 사람이 끊은 것(<c>AbortError</c>)과 이름으로 구분된다.</para>
///   <para>주의: WinHTTP 수신 제한에는 3~4초의 바닥이 있다(300ms 요청이 1.99초, 1000ms 가 4.0초에
///   깨어난다). 그래서 컨텍스트마다 도는 기한 감시 스레드가 만료 시점에 전송을 끊는다 —
///   300ms → 322ms, 1000ms → 1014ms, 3000ms → 3004ms. WinHttpSetTimeouts 는 최후 보루로 남는다.</para>
/// </remarks>
function QJS_SetFetchTimeouts(ACtx: PJSContext; AConnectMs, AReceiveMs: Integer): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   이 컨텍스트에서 진행 중인 fetch 를 모두 끊습니다(연결을 실제로 닫습니다).
/// </summary>
/// <param name="ACtx">대상 컨텍스트</param>
/// <returns>끊긴 요청 수</returns>
/// <remarks>
///   끊긴 요청의 Promise 는 이름이 <c>AbortError</c> 인 Error 로 거절된다.
///   컨텍스트를 해제할 때는 <c>QJS_Cleanup</c> 이 이미 같은 일을 하므로 따로 부를 필요가 없다.
/// </remarks>
function QJS_AbortFetches(ACtx: PJSContext): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   Intl 이 시스템 ICU 로 답하고 있는지, 아니면 내장 폴백으로 답하고 있는지 묻습니다.
/// </summary>
/// <param name="AVersion">ICU 버전을 받을 버퍼(예: '72.1.0.4'). nil 이어도 됩니다</param>
/// <param name="AVersionCap">AVersion 의 문자 수</param>
/// <param name="ADll">실제로 연 DLL 이름을 받을 버퍼(예: 'icu.dll'). nil 이어도 됩니다</param>
/// <param name="ADllCap">ADll 의 문자 수</param>
/// <returns>시스템 ICU 를 쓰고 있으면 1, 내장 ko/en 폴백이면 0</returns>
/// <remarks>
///   주의: <b>폴백은 조용하다</b> — ICU 가 없는 PC(윈도우 10 1703 미만)에서도 <c>Intl</c> 은
///   사라지지 않고 내장 표가 대신 답한다. 그래야 <c>typeof Intl</c> 로 갈래를 타는
///   라이브러리들이 살지만, 대신 요청한 로케일이 아닌 ko/en 모양의 값이 나올 수 있다.
///   <para>그래서 설치 검사나 진단 로그에 이 값을 한 줄 남겨 둔다 — 나중에 「그 PC 에서만
///   숫자·날짜가 다르게 나온다」는 신고를 받았을 때 여기부터 본다.</para>
///   <para>스크립트 쪽에서 같은 것을 보려면 <c>Intl.__sc</c>(비열거) 와
///   <c>resolvedOptions().locale</c> 을 읽는다.</para>
/// </remarks>
/// <example>
///   <code>
///   var LVer, LDll: array[0..63] of Char;
///   if QJS_GetIntlStatus(@LVer[0], Length(LVer), @LDll[0], Length(LDll)) = 0 then
///     TLog.Instance.Warn('ICU 가 없어 Intl 이 내장 폴백으로 돕니다', 'QuickJS')
///   else
///     TLog.Instance.Info(Format('Intl: ICU %s (%s)', [LVer, LDll]), 'QuickJS');
///   </code>
/// </example>
function QJS_GetIntlStatus(AVersion: PWideChar; AVersionCap: Integer;
  ADll: PWideChar; ADllCap: Integer): Integer; stdcall; external QJS_LIB delayed;

const
  /// <summary><c>QJS_GetFeatures</c> 비트 — fetch 의 <c>redirect: 'manual'</c> 을 지킨다.</summary>
  QJS_CAP_FETCH_REDIRECT_MANUAL = $00000001;

/// <summary>
///   이 <c>lumiquickjs.dll</c> 이 지원하는 것의 비트 모음(<c>QJS_CAP_*</c>).
/// </summary>
/// <returns>지원 비트의 OR.</returns>
/// <remarks>
///   주의: <b>옛 lumiquickjs.dll 은 fetch 의 <c>redirect: 'manual'</c> 을 조용히 무시한다</b> — 오류도 경고도 없이
///   WinHTTP 가 리디렉션을 따라가, 붙인 <c>Authorization</c> 이 허용하지 않은 호스트로 샌다. 이 옵션에 보안을
///   기대는 쪽(FBPlugin.Js)은 싣기 전에 <c>QJS_CAP_FETCH_REDIRECT_MANUAL</c> 비트를 확인해야 한다.
///   <para>주의: 옛 DLL 에는 이 함수 자체가 없다 — <c>delayed</c> 라 <b>부르는 순간</b> 예외가 난다. 반드시
///   <c>try..except</c> 로 감싸고, 예외도 「지원 안 함」으로 읽는다.</para>
/// </remarks>
function QJS_GetFeatures: Integer; stdcall; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — 디버거
// ---------------------------------------------------------------------------

type
  /// <summary>
  ///   디버그 브레이크 콜백. 0=계속, 1=중단.
  /// </summary>
  TQJSDebugBreakCallback = function(ALine: Integer; AFileName: PAnsiChar; AUserData: Pointer): Integer; stdcall;

/// <summary>
///   디버거를 컨텍스트에 설치합니다 (__dbg 전역 함수 등록).
/// </summary>
procedure QJS_DebugInstall(ACtx: PJSContext); stdcall; external QJS_LIB delayed;

/// <summary>
///   디버그 브레이크 콜백 설정.
/// </summary>
procedure QJS_DebugSetCallback(ACallback: TQJSDebugBreakCallback; AUserData: Pointer); stdcall; external QJS_LIB delayed;

/// <summary>
///   브레이크포인트 설정/해제. ALine: 1-based.
/// </summary>
procedure QJS_DebugSetBreakpoint(ALine: Integer; AEnabled: Integer); stdcall; external QJS_LIB delayed;

/// <summary>
///   모든 브레이크포인트 해제.
/// </summary>
procedure QJS_DebugClearBreakpoints; stdcall; external QJS_LIB delayed;

/// <summary>
///   스텝 모드 설정. 0=Run, 1=StepOver, 2=StepInto, 3=StepOut.
/// </summary>
procedure QJS_DebugSetStepMode(AMode: Integer); stdcall; external QJS_LIB delayed;

/// <summary>
///   현재 스텝 모드 반환.
/// </summary>
function QJS_DebugGetStepMode: Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   소스 코드에 __dbg(line) 호출을 삽입합니다.
/// </summary>
/// <returns>
///   malloc 문자열. QJS_DebugFreeString으로 해제.
/// </returns>
function QJS_DebugInstrument(ASource, AFileName: PAnsiChar): PAnsiChar; stdcall; external QJS_LIB delayed;

/// <summary>
///   QJS_DebugInstrument가 반환한 문자열을 해제합니다.
/// </summary>
procedure QJS_DebugFreeString(AStr: PAnsiChar); stdcall; external QJS_LIB delayed;

/// <summary>
///   현재 스코프의 변수를 JSON으로 반환합니다.
/// </summary>
/// <returns>
///   malloc 문자열. QJS_DebugFreeString으로 해제.
/// </returns>
function QJS_DebugGetLocals(ACtx: PJSContext): PAnsiChar; stdcall; external QJS_LIB delayed;

/// <summary>
///   정지 지점 프레임의 <b>스코프에서</b> 식을 평가합니다.
/// </summary>
/// <param name="ACtx">정지 중인 컨텍스트.</param>
/// <param name="AExpr">평가할 식(UTF-8).</param>
/// <returns>
///   malloc 문자열 <c>{"ok":true,"text":"..."}</c> 또는 <c>{"ok":false,"text":"오류"}</c>.
///   QJS_DebugFreeString 으로 해제.
/// </returns>
/// <remarks>주의: 전역 스코프로 평가하지 <b>않는다</b> — 그러면 사용자가 지금 보고 있는
///   지역 변수가 <c>not defined</c> 로 나와 없느니만 못하다.</remarks>
function QJS_DebugEval(ACtx: PJSContext; AExpr: PAnsiChar): PAnsiChar; stdcall; external QJS_LIB delayed;

/// <summary>
///   스크립트를 한번에 실행합니다 (런타임 생성→실행→해제).
/// </summary>
/// <returns>
///   0=성공, 1=에러
/// </returns>
function QJS_ExecScript(ACode: PWideChar; AFileName: PWideChar; AScriptDir: PWideChar; AConsoleCb: TQJSConsoleCallback; AUserData: Pointer): Integer; stdcall; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — ArrayBuffer / TypedArray
// ---------------------------------------------------------------------------

/// <summary>
///   buf 가 백킹하는 ArrayBuffer 를 만듭니다.
/// </summary>
/// <param name="max_len">
///   0 이면 고정 길이 ArrayBuffer, 0 이 아니면 resizable 이며 maxByteLength 가 됩니다.
/// </param>
/// <param name="realloc_func">
///   nil 이면 quickjs 가 메모리를 전혀 관리하지 않습니다(resize·transfer 불가).
///   resizable ArrayBuffer 에는 필수입니다(SharedArrayBuffer 제외).
/// </param>
function  JS_NewArrayBuffer(ctx: PJSContext; buf: PByte; len: NativeUInt; max_len: NativeUInt; realloc_func: TJSReallocArrayBufferDataFunc; opaque: Pointer; is_shared: Boolean): JSValue; cdecl; external QJS_LIB delayed;
function  JS_NewArrayBufferCopy(ctx: PJSContext; buf: PByte; len: NativeUInt): JSValue; cdecl; external QJS_LIB delayed;
procedure JS_DetachArrayBuffer(ctx: PJSContext; obj: JSValueConst); cdecl; external QJS_LIB delayed;
function  JS_GetArrayBuffer(ctx: PJSContext; psize: PNativeUInt; obj: JSValueConst): PByte; cdecl; external QJS_LIB delayed;
function  JS_IsArrayBuffer(obj: JSValueConst): Boolean; cdecl; external QJS_LIB delayed;
function  JS_GetUint8Array(ctx: PJSContext; psize: PNativeUInt; obj: JSValueConst): PByte; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — Object serialization
// ---------------------------------------------------------------------------

function JS_WriteObject(ctx: PJSContext; psize: PNativeUInt; obj: JSValueConst; flags: Integer): PByte; cdecl; external QJS_LIB delayed;
function JS_ReadObject(ctx: PJSContext; buf: PByte; buf_len: NativeUInt; flags: Integer): JSValue; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — Equality
// ---------------------------------------------------------------------------

function JS_IsEqual(ctx: PJSContext; op1, op2: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function JS_IsStrictEqual(ctx: PJSContext; op1, op2: JSValueConst): Boolean; cdecl; external QJS_LIB delayed;
function JS_IsSameValue(ctx: PJSContext; op1, op2: JSValueConst): Boolean; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL 함수 import — Misc
// ---------------------------------------------------------------------------

function JS_IsInstanceOf(ctx: PJSContext; val, obj: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
procedure JS_SetIsHTMLDDA(ctx: PJSContext; obj: JSValueConst); cdecl; external QJS_LIB delayed;
function JS_GetVersion: PAnsiChar; cdecl; external QJS_LIB delayed;

function JS_GetScriptOrModuleName(ctx: PJSContext; n_stack_levels: Integer): JSAtom; cdecl; external QJS_LIB delayed;
function JS_LoadModule(ctx: PJSContext; basename, filename: PAnsiChar; attributes: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function JS_SealObject(ctx: PJSContext; obj: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function JS_FreezeObject(ctx: PJSContext; obj: JSValueConst): Integer; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  인라인 헬퍼 — JSValue 생성/검사
// ---------------------------------------------------------------------------

/// <summary>
///   tag와 int32 값으로 JSValue를 생성합니다.
/// </summary>
function JS_MKVAL(tag: Integer; val: Int32): JSValue; inline;

/// <summary>
///   tag와 포인터로 JSValue를 생성합니다.
/// </summary>
function JS_MKPTR(tag: Integer; ptr: Pointer): JSValue; inline;

/// <summary>
///   JSValue에서 tag를 추출합니다.
/// </summary>
function JS_VALUE_GET_TAG(v: JSValue): Integer; inline;

/// <summary>
///   JSValue에서 int32 값을 추출합니다.
/// </summary>
function JS_VALUE_GET_INT(v: JSValue): Int32; inline;

/// <summary>
///   JSValue에서 bool 값을 추출합니다.
/// </summary>
function JS_VALUE_GET_BOOL(v: JSValue): Integer; inline;

/// <summary>
///   JSValue에서 float64 값을 추출합니다.
/// </summary>
function JS_VALUE_GET_FLOAT64(v: JSValue): Double; inline;

/// <summary>
///   JSValue에서 포인터를 추출합니다.
/// </summary>
function JS_VALUE_GET_PTR(v: JSValue): Pointer; inline;

/// <summary>
///   tag가 FLOAT64인지 확인합니다.
/// </summary>
function JS_TAG_IS_FLOAT64(tag: Integer): Boolean; inline;

/// <summary>
///   정규화된 tag를 반환합니다 (NAN boxing 시 FLOAT64 통합).
/// </summary>
function JS_VALUE_GET_NORM_TAG(v: JSValue): Integer; inline;

/// <summary>
///   참조 카운트 대상 여부를 확인합니다.
/// </summary>
function JS_VALUE_HAS_REF_COUNT(v: JSValue): Boolean; inline;

// 특수값 생성
function JS_NULL: JSValue; inline;
function JS_UNDEFINED: JSValue; inline;
function JS_FALSE: JSValue; inline;
function JS_TRUE: JSValue; inline;
function JS_EXCEPTION: JSValue; inline;
function JS_UNINITIALIZED: JSValue; inline;

// 값 생성 헬퍼
function JS_NewBool(ctx: PJSContext; val: Boolean): JSValue; inline;
function JS_NewInt32(ctx: PJSContext; val: Int32): JSValue; inline;
function JS_NewFloat64_(ctx: PJSContext; val: Double): JSValue; inline;
function JS_NewInt64_(ctx: PJSContext; val: Int64): JSValue; inline;
function JS_NewUint32_(ctx: PJSContext; val: UInt32): JSValue; inline;

// 타입 검사 헬퍼
function JS_IsNumber(v: JSValueConst): Boolean; inline;
function JS_IsBool(v: JSValueConst): Boolean; inline;
function JS_IsNull_(v: JSValueConst): Boolean; inline;
function JS_IsUndefined_(v: JSValueConst): Boolean; inline;
function JS_IsException_(v: JSValueConst): Boolean; inline;
function JS_IsUninitialized_(v: JSValueConst): Boolean; inline;
function JS_IsString(v: JSValueConst): Boolean; inline;
function JS_IsSymbol(v: JSValueConst): Boolean; inline;
function JS_IsObject_(v: JSValueConst): Boolean; inline;

// String 헬퍼
function JS_NewString(ctx: PJSContext; str: PAnsiChar): JSValue; inline;
function JS_ToCStringLen(ctx: PJSContext; plen: PNativeUInt; val1: JSValueConst): PAnsiChar; inline;
function JS_ToCString(ctx: PJSContext; val1: JSValueConst): PAnsiChar; inline;

// CFunction 헬퍼
function JS_NewCFunction(ctx: PJSContext; func: TJSCFunction; name: PAnsiChar; length: Integer): JSValue; inline;

implementation

uses
  System.DllLoader;

// C 코드 포팅: unsigned 정수 연산의 의도적 wrapping이 필요하므로 overflow 검사 비활성화
{$OVERFLOWCHECKS OFF}

// ===========================================================================
//  인라인 헬퍼 구현
// ===========================================================================

{$IFDEF CPUX64}

function JS_MKVAL(tag: Integer; val: Int32): JSValue;
begin
  Result.u.int32 := val;
  Result.tag := tag;
end;

function JS_MKPTR(tag: Integer; ptr: Pointer): JSValue;
begin
  Result.u.ptr := ptr;
  Result.tag := tag;
end;

function JS_VALUE_GET_TAG(v: JSValue): Integer;
begin
  Result := Int32(v.tag);
end;

function JS_VALUE_GET_INT(v: JSValue): Int32;
begin
  Result := v.u.int32;
end;

function JS_VALUE_GET_BOOL(v: JSValue): Integer;
begin
  Result := v.u.int32;
end;

function JS_VALUE_GET_FLOAT64(v: JSValue): Double;
begin
  Result := v.u.float64;
end;

function JS_VALUE_GET_PTR(v: JSValue): Pointer;
begin
  Result := v.u.ptr;
end;

function JS_TAG_IS_FLOAT64(tag: Integer): Boolean;
begin
  Result := Cardinal(tag) = Cardinal(JS_TAG_FLOAT64);
end;

function JS_VALUE_GET_NORM_TAG(v: JSValue): Integer;
begin
  Result := JS_VALUE_GET_TAG(v);
end;

{$ENDIF}

{$IFDEF CPUX86}

const
  JS_FLOAT64_TAG_ADDEND = $7FF80000 - JS_TAG_FIRST + 1;

function JS_MKVAL(tag: Integer; val: Int32): JSValue;
begin
  Result := (UInt64(Cardinal(tag)) shl 32) or UInt64(Cardinal(val));
end;

function JS_MKPTR(tag: Integer; ptr: Pointer): JSValue;
begin
  Result := (UInt64(Cardinal(tag)) shl 32) or NativeUInt(ptr);
end;

function JS_VALUE_GET_TAG(v: JSValue): Integer;
begin
  Result := Integer(v shr 32);
end;

function JS_VALUE_GET_INT(v: JSValue): Int32;
begin
  Result := Int32(v);
end;

function JS_VALUE_GET_BOOL(v: JSValue): Integer;
begin
  Result := Integer(v and $FFFFFFFF);
end;

function JS_VALUE_GET_FLOAT64(v: JSValue): Double;
var
  LU: record
    case Integer of
      0: (v: UInt64);
      1: (d: Double);
  end;
begin
  LU.v := v;
  LU.v := LU.v + (UInt64(JS_FLOAT64_TAG_ADDEND) shl 32);
  Result := LU.d;
end;

function JS_VALUE_GET_PTR(v: JSValue): Pointer;
begin
  Result := Pointer(NativeUInt(v and $FFFFFFFF));
end;

function JS_TAG_IS_FLOAT64(tag: Integer): Boolean;
begin
  Result := Cardinal(tag - JS_TAG_FIRST) >= Cardinal(JS_TAG_FLOAT64 - JS_TAG_FIRST);
end;

function JS_VALUE_GET_NORM_TAG(v: JSValue): Integer;
var
  LTag: Integer;
begin
  LTag := JS_VALUE_GET_TAG(v);
  if JS_TAG_IS_FLOAT64(LTag) then
    Result := JS_TAG_FLOAT64
  else
    Result := LTag;
end;

{$ENDIF}

function JS_VALUE_HAS_REF_COUNT(v: JSValue): Boolean;
begin
  Result := Cardinal(JS_VALUE_GET_TAG(v)) >= Cardinal(JS_TAG_FIRST);
end;

// ---------------------------------------------------------------------------
//  특수값
// ---------------------------------------------------------------------------

function JS_NULL: JSValue;
begin
  Result := JS_MKVAL(JS_TAG_NULL, 0);
end;

function JS_UNDEFINED: JSValue;
begin
  Result := JS_MKVAL(JS_TAG_UNDEFINED, 0);
end;

function JS_FALSE: JSValue;
begin
  Result := JS_MKVAL(JS_TAG_BOOL, 0);
end;

function JS_TRUE: JSValue;
begin
  Result := JS_MKVAL(JS_TAG_BOOL, 1);
end;

function JS_EXCEPTION: JSValue;
begin
  Result := JS_MKVAL(JS_TAG_EXCEPTION, 0);
end;

function JS_UNINITIALIZED: JSValue;
begin
  Result := JS_MKVAL(JS_TAG_UNINITIALIZED, 0);
end;

// ---------------------------------------------------------------------------
//  값 생성
// ---------------------------------------------------------------------------

function JS_NewBool(ctx: PJSContext; val: Boolean): JSValue;
begin
  Result := JS_MKVAL(JS_TAG_BOOL, Ord(val));
end;

function JS_NewInt32(ctx: PJSContext; val: Int32): JSValue;
begin
  Result := JS_MKVAL(JS_TAG_INT, val);
end;

function JS_NewFloat64_(ctx: PJSContext; val: Double): JSValue;
{$IFDEF CPUX64}
begin
  Result.tag := JS_TAG_FLOAT64;
  Result.u.float64 := val;
end;
{$ENDIF}
{$IFDEF CPUX86}
var
  LU: record
    case Integer of
      0: (d: Double);
      1: (u64: UInt64);
  end;
  LAddend: UInt64;
begin
  LU.d := val;
  LAddend := UInt64(JS_FLOAT64_TAG_ADDEND) shl 32;
  if (LU.u64 and $7FFFFFFFFFFFFFFF) > $7FF0000000000000 then
    Result := UInt64($7FF8000000000000) - LAddend
  else
    Result := LU.u64 - LAddend;
end;
{$ENDIF}

function JS_NewInt64_(ctx: PJSContext; val: Int64): JSValue;
begin
  if (val >= Int32.MinValue) and (val <= Int32.MaxValue) then
    Result := JS_NewInt32(ctx, Int32(val))
  else
    Result := JS_NewFloat64_(ctx, Double(val));
end;

function JS_NewUint32_(ctx: PJSContext; val: UInt32): JSValue;
begin
  if val <= UInt32(Int32.MaxValue) then
    Result := JS_NewInt32(ctx, Int32(val))
  else
    Result := JS_NewFloat64_(ctx, Double(val));
end;

// ---------------------------------------------------------------------------
//  타입 검사
// ---------------------------------------------------------------------------

function JS_IsNumber(v: JSValueConst): Boolean;
var
  LTag: Integer;
begin
  LTag := JS_VALUE_GET_TAG(v);
  Result := (LTag = JS_TAG_INT) or JS_TAG_IS_FLOAT64(LTag);
end;

function JS_IsBool(v: JSValueConst): Boolean;
begin
  Result := JS_VALUE_GET_TAG(v) = JS_TAG_BOOL;
end;

function JS_IsNull_(v: JSValueConst): Boolean;
begin
  Result := JS_VALUE_GET_TAG(v) = JS_TAG_NULL;
end;

function JS_IsUndefined_(v: JSValueConst): Boolean;
begin
  Result := JS_VALUE_GET_TAG(v) = JS_TAG_UNDEFINED;
end;

function JS_IsException_(v: JSValueConst): Boolean;
begin
  Result := JS_VALUE_GET_TAG(v) = JS_TAG_EXCEPTION;
end;

function JS_IsUninitialized_(v: JSValueConst): Boolean;
begin
  Result := JS_VALUE_GET_TAG(v) = JS_TAG_UNINITIALIZED;
end;

function JS_IsString(v: JSValueConst): Boolean;
var
  LTag: Integer;
begin
  LTag := JS_VALUE_GET_TAG(v);
  Result := (LTag = JS_TAG_STRING) or (LTag = JS_TAG_STRING_ROPE);
end;

function JS_IsSymbol(v: JSValueConst): Boolean;
begin
  Result := JS_VALUE_GET_TAG(v) = JS_TAG_SYMBOL;
end;

function JS_IsObject_(v: JSValueConst): Boolean;
begin
  Result := JS_VALUE_GET_TAG(v) = JS_TAG_OBJECT;
end;

// ---------------------------------------------------------------------------
//  String 헬퍼
// ---------------------------------------------------------------------------

function JS_NewString(ctx: PJSContext; str: PAnsiChar): JSValue;
begin
  Result := JS_NewStringLen(ctx, str, NativeUInt(System.AnsiStrings.StrLen(str)));
end;

function JS_ToCStringLen(ctx: PJSContext; plen: PNativeUInt; val1: JSValueConst): PAnsiChar;
begin
  Result := JS_ToCStringLen2(ctx, plen, val1, False);
end;

function JS_ToCString(ctx: PJSContext; val1: JSValueConst): PAnsiChar;
begin
  Result := JS_ToCStringLen2(ctx, nil, val1, False);
end;

// ---------------------------------------------------------------------------
//  CFunction 헬퍼
// ---------------------------------------------------------------------------

function JS_NewCFunction(ctx: PJSContext; func: TJSCFunction; name: PAnsiChar; length: Integer): JSValue;
begin
  Result := JS_NewCFunction2(ctx, func, name, length, JS_CFUNC_generic, 0);
end;

initialization
  // 이 모듈(BPL)의 지연 임포트도 DLL 폴백을 받게 한다 — 훅 자리는 모듈마다 따로다(System.DllLoader.InstallFallbackAt).
  TDllLoader.InstallFallbackAt(pfnDliFailureHook);

finalization
  TDllLoader.UninstallFallbackAt(pfnDliFailureHook);

end.
