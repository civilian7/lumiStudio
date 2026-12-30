unit System.Script.QuickJS.Api;

/// <summary>
///   QuickJS DLL binding: low-level API
/// </summary>
/// <remarks>
///   Written from the quickjs-ng v0.18.0 header (quickjs.h).
///   Handles the 32-bit (NaN boxing) and 64-bit (struct) JSValue with conditional compilation.
///   When raising the upstream version, follow the procedure in dll/quickjs/VENDOR.md and compare all declarations of
///   this unit with quickjs.h.
/// </remarks>

interface

{ delayed is a Windows-only directive, so W1002 (Symbol 'DELAYED' is specific to a platform) appears on every
  declaration. This unit is itself a Windows-only DLL binding, so the warning means nothing: turned off for the
  unit only (not global suppression). }
{$WARN SYMBOL_PLATFORM OFF}


{$REGION 'uses'}
uses
  System.SysUtils,
  System.AnsiStrings;
{$ENDREGION}

// ---------------------------------------------------------------------------
//  DLL name
// ---------------------------------------------------------------------------

const
  QJS_LIB = 'lumiquickjs.dll';

// ---------------------------------------------------------------------------
//  Tag constants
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
//  JSValue: core type (32-bit/64-bit branches)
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
  ///   JSValueConst and JSValue are the same (no need to distinguish in Delphi)
  /// </summary>
  JSValueConst = JSValue;
  PJSValueConst = PJSValue;

  /// <summary>
  ///   Type for accessing the argv array. Always used only by pointing with <c>PJSValueArray</c>: the real length
  ///   is the <c>argc</c> passed by the engine and this type does not know it.
  /// </summary>
  /// <remarks>
  ///   Warning: with range <c>0..0</c>, native functions reading two or more arguments all give
  ///   <c>W1012 Constant expression violates subrange bounds</c>, and in configurations with range checking on
  ///   (<c>{$R+}</c>, as in the Debug of the IDE templates) they blow up at run time. A bigger problem is that
  ///   the warning becomes so common that nobody reads it.
  ///   Widening to <c>MaxInt</c> follows the convention of RTL <c>TByteArray</c> and such: it occupies no real memory,
  ///   and the responsibility not to read past <c>argc</c> stays with the caller.
  /// </remarks>
  TJSValueArray = array[0..(MaxInt div SizeOf(JSValue)) - 1] of JSValue;
  PJSValueArray = ^TJSValueArray;

// ---------------------------------------------------------------------------
//  Callback types
// ---------------------------------------------------------------------------

type
  TJSCFunction = function(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
  TJSCFunctionMagic = function(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst; magic: Integer): JSValue; cdecl;

  /// <summary>
  ///   getter magic callback signature (JS_CFUNC_getter_magic)
  /// </summary>
  TJSGetterMagicFunc = function(ctx: PJSContext; this_val: JSValueConst; magic: Integer): JSValue; cdecl;

  /// <summary>
  ///   setter magic callback signature (JS_CFUNC_setter_magic)
  /// </summary>
  TJSSetterMagicFunc = function(ctx: PJSContext; this_val: JSValueConst; val: JSValueConst; magic: Integer): JSValue; cdecl;

  /// <summary>
  ///   constructor magic callback signature (JS_CFUNC_constructor_magic)
  /// </summary>
  TJSConstructorMagicFunc = function(ctx: PJSContext; new_target: JSValueConst; argc: Integer; argv: PJSValueConst; magic: Integer): JSValue; cdecl;
  TJSCFunctionData = function(ctx: PJSContext; this_val: JSValueConst; argc: Integer; argv: PJSValueConst; magic: Integer; func_data: PJSValueConst): JSValue; cdecl;
  TJSClassFinalizer = procedure(rt: PJSRuntime; val: JSValueConst); cdecl;
  TJSClassGCMark = procedure(rt: PJSRuntime; val: JSValueConst; mark_func: Pointer); cdecl;
  TJSClassCall = function(ctx: PJSContext; func_obj: JSValueConst; this_val: JSValueConst; argc: Integer; argv: PJSValueConst; flags: Integer): JSValue; cdecl;
  TJSModuleInitFunc = function(ctx: PJSContext; m: PJSModuleDef): Integer; cdecl;
  // quickjs-ng 0.18: the first argument is the context, not the runtime (JSInterruptHandler(JSContext*, void*)).
  TJSInterruptHandler = function(ctx: PJSContext; opaque: Pointer): Integer; cdecl;
  { Warning: QuickJS bool is C stdbool (1 byte): receive both returns and arguments as Boolean. Received as LongBool
    (4 bytes), the upper bytes of the return register are garbage, so false was read as true (JS_IsFunction,
    JS_HasException, JS_IsStrictEqual etc.). }
  TJSHostPromiseRejectionTracker = procedure(ctx: PJSContext; promise: JSValueConst; reason: JSValueConst; is_handled: Boolean; opaque: Pointer); cdecl;
  TJSJobFunc = function(ctx: PJSContext; argc: Integer; argv: PJSValueConst): JSValue; cdecl;
  TJSRuntimeFinalizer = procedure(rt: PJSRuntime; arg: Pointer); cdecl;

  /// <summary>
  ///   Callback managing the backing memory of an ArrayBuffer made from external memory
  ///   (replaces JSFreeArrayBufferDataFunc in quickjs-ng v0.15).
  /// </summary>
  /// <param name="size">
  ///   If 0, free ptr and return nil. Otherwise return a new pointer reallocated to size bytes, and nil if impossible
  ///   (ptr must then stay valid and the ArrayBuffer keeps its current size).
  /// </param>
  TJSReallocArrayBufferDataFunc = function(rt: PJSRuntime; opaque: Pointer; ptr: Pointer; size: NativeUInt): Pointer; cdecl;
  TJSModuleNormalizeFunc = function(ctx: PJSContext; module_base_name: PAnsiChar; module_name: PAnsiChar; opaque: Pointer): PAnsiChar; cdecl;
  TJSModuleLoaderFunc = function(ctx: PJSContext; module_name: PAnsiChar; opaque: Pointer): PJSModuleDef; cdecl;
  TJSModuleLoaderFunc2 = function(ctx: PJSContext; module_name: PAnsiChar; opaque: Pointer; attributes: JSValueConst): PJSModuleDef; cdecl;

// ---------------------------------------------------------------------------
//  Structures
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

  // The C prototype is `bool is_enumerable; JSAtom atom;`: bool is 1 byte.
  // atom is aligned on a 4-byte boundary (offset 4), so the record size is 8 bytes like in C.
  // (The stride of the array JS_GetOwnPropertyNames returns depends on this size)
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

// Nails down the size match with the C ABI at compile time: if the stride is off when indexing the array
// JS_GetOwnPropertyNames returns, it breaks silently.
{$IF SizeOf(JSPropertyEnum) <> 8}
  {$MESSAGE Error 'JSPropertyEnum 크기가 C ABI(8바이트)와 다릅니다'}
{$IFEND}

// ---------------------------------------------------------------------------
//  DLL function imports: Runtime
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
// Used to mark held JSValues inside a gc_mark callback. mark_func is the pointer the callback received.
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
//  DLL function imports: Context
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

// Context: intrinsics
// Warning: only JS_AddIntrinsicRegExpCompiler is void; the other intrinsic registration functions all return int
// (0=success, -1=failure). The return value may be ignored, but the declarations are kept matching.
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
//  DLL function imports: Value creation / conversion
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
//  DLL function imports: String
// ---------------------------------------------------------------------------

function  JS_NewStringLen(ctx: PJSContext; str1: PAnsiChar; len1: NativeUInt): JSValue; cdecl; external QJS_LIB delayed;
function  JS_NewAtomString(ctx: PJSContext; str: PAnsiChar): JSValue; cdecl; external QJS_LIB delayed;
function  JS_ToString(ctx: PJSContext; val: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_ToPropertyKey(ctx: PJSContext; val: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_ToCStringLen2(ctx: PJSContext; plen: PNativeUInt; val1: JSValueConst; cesu8: Boolean): PAnsiChar; cdecl; external QJS_LIB delayed;
procedure JS_FreeCString(ctx: PJSContext; ptr: PAnsiChar); cdecl; external QJS_LIB delayed;
procedure JS_FreeCStringRT(rt: PJSRuntime; ptr: PAnsiChar); cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL function imports: Atom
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
//  DLL function imports: Object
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
//  DLL function imports: Property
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
//  DLL function imports: Function / Call
// ---------------------------------------------------------------------------

function  JS_Call(ctx: PJSContext; func_obj, this_obj: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_Invoke(ctx: PJSContext; this_val: JSValueConst; atom: JSAtom; argc: Integer; argv: PJSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_CallConstructor(ctx: PJSContext; func_obj: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_CallConstructor2(ctx: PJSContext; func_obj, new_target: JSValueConst; argc: Integer; argv: PJSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_NewCFunction2(ctx: PJSContext; func: TJSCFunction; name: PAnsiChar; length: Integer; cproto: Integer; magic: Integer): JSValue; cdecl; external QJS_LIB delayed;
function  JS_NewCFunctionData(ctx: PJSContext; func: TJSCFunctionData; length, magic, data_len: Integer; data: PJSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_SetConstructor(ctx: PJSContext; func_obj, proto: JSValueConst): Integer; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL function imports: Eval
// ---------------------------------------------------------------------------

function  JS_Eval(ctx: PJSContext; input: PAnsiChar; input_len: NativeUInt; filename: PAnsiChar; eval_flags: Integer): JSValue; cdecl; external QJS_LIB delayed;
function  JS_Eval2(ctx: PJSContext; input: PAnsiChar; input_len: NativeUInt; options: PJSEvalOptions): JSValue; cdecl; external QJS_LIB delayed;
function  JS_EvalThis(ctx: PJSContext; this_obj: JSValueConst; input: PAnsiChar; input_len: NativeUInt; filename: PAnsiChar; eval_flags: Integer): JSValue; cdecl; external QJS_LIB delayed;
function  JS_EvalFunction(ctx: PJSContext; fun_obj: JSValue): JSValue; cdecl; external QJS_LIB delayed;
function  JS_GetGlobalObject(ctx: PJSContext): JSValue; cdecl; external QJS_LIB delayed;
function  JS_DetectModule(input: PAnsiChar; input_len: NativeUInt): Boolean; cdecl; external QJS_LIB delayed;
function  JS_ResolveModule(ctx: PJSContext; obj: JSValueConst): Integer; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL function imports: JSON
// ---------------------------------------------------------------------------

function  JS_ParseJSON(ctx: PJSContext; buf: PAnsiChar; buf_len: NativeUInt; filename: PAnsiChar): JSValue; cdecl; external QJS_LIB delayed;
function  JS_JSONStringify(ctx: PJSContext; obj, replacer, space0: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL function imports: Error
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
//  DLL function imports: Class
// ---------------------------------------------------------------------------

function  JS_NewClassID(rt: PJSRuntime; pclass_id: PJSClassID): JSClassID; cdecl; external QJS_LIB delayed;
function  JS_GetClassID(v: JSValueConst): JSClassID; cdecl; external QJS_LIB delayed;
function  JS_NewClass(rt: PJSRuntime; class_id: JSClassID; class_def: PJSClassDef): Integer; cdecl; external QJS_LIB delayed;
function  JS_IsRegisteredClass(rt: PJSRuntime; class_id: JSClassID): Boolean; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL function imports: Module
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
//  DLL function imports: quickjs-libc (needs QJS_BUILD_LIBC=ON)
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
//  DLL function imports: Job / Promise
// ---------------------------------------------------------------------------

function  JS_EnqueueJob(ctx: PJSContext; job_func: TJSJobFunc; argc: Integer; argv: PJSValueConst): Integer; cdecl; external QJS_LIB delayed;
function  JS_IsJobPending(rt: PJSRuntime): Boolean; cdecl; external QJS_LIB delayed;
function  JS_ExecutePendingJob(rt: PJSRuntime; pctx: PPJSContext): Integer; cdecl; external QJS_LIB delayed;
function  JS_NewPromiseCapability(ctx: PJSContext; resolving_funcs: PJSValue): JSValue; cdecl; external QJS_LIB delayed;
function  JS_PromiseState(ctx: PJSContext; promise: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function  JS_PromiseResult(ctx: PJSContext; promise: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function  JS_IsPromise(val: JSValueConst): Boolean; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL function imports: runtime extensions (lumiquickjs runtime)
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
  /// <summary>require() and (in QJS_InstallRuntimeEx) the ES module loader</summary>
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
  ///   Intl.NumberFormat, Intl.Collator, Intl.getCanonicalLocales and Number/BigInt.prototype.toLocaleString,
  ///   String.prototype.localeCompare.
  ///   Warning: built on the Windows <c>icu.dll</c>. On a PC without ICU the built-in ko/en fallback answers, but the
  ///   <c>Intl</c> global always exists either way.
  /// </summary>
  QJS_FEATURE_INTL          = $0200;
  /// <summary>All of the above</summary>
  QJS_FEATURE_ALL           = $03FF;

  /// <summary>QJS_RunEventLoopEx: ended because there was nothing more to do</summary>
  QJS_LOOP_IDLE      = 0;
  /// <summary>QJS_RunEventLoopEx: the time limit passed</summary>
  QJS_LOOP_TIMEOUT   = 1;
  /// <summary>QJS_RunEventLoopEx: the cancel flag was raised</summary>
  QJS_LOOP_CANCELLED = 2;

type
  /// <summary>
  ///   console output callback (UTF-16)
  /// </summary>
  TQJSConsoleCallback = procedure(ALevel: PWideChar; AText: PWideChar; AUserData: Pointer); stdcall;

  /// <summary>
  ///   UI message pump callback that QJS_RunEventLoopEx calls while waiting
  /// </summary>
  TQJSPumpCallback = procedure(AUserData: Pointer); stdcall;

  /// <summary>
  ///   QJS_InstallRuntimeEx options. <c>Size</c> must be <c>SizeOf(TQJSOptions)</c>; the DLL uses it to identify the
  ///   version (returns -1 if it differs).
  /// </summary>
  TQJSOptions = record
    /// <summary>SizeOf(TQJSOptions)</summary>
    Size: UInt32;
    /// <summary>Combination of QJS_FEATURE_* bits</summary>
    Features: UInt32;
    /// <summary>Base directory of this context. If nil, the value of QJS_SetScriptDir is used.</summary>
    ScriptDir: PWideChar;
    /// <summary>console callback of this context. If nil, the value of QJS_SetConsoleCallback is used.</summary>
    ConsoleCallback: TQJSConsoleCallback;
    /// <summary>Value passed as is to ConsoleCallback</summary>
    UserData: Pointer;
  end;
  PQJSOptions = ^TQJSOptions;

/// <summary>
///   Installs the general runtime API into the context (console, setTimeout, fetch)
/// </summary>
/// <remarks>
///   Installs all features per the old contract, but does not install the ES module loader: call
///   <c>QJS_InstallModuleLoader</c> separately if needed.
/// </remarks>
procedure QJS_InstallRuntime(ACtx: PJSContext); stdcall; external QJS_LIB delayed;

/// <summary>
///   Installs only the selected features. All features plus defaults if AOptions is nil.
/// </summary>
/// <param name="ACtx">Target context</param>
/// <param name="AOptions">Feature flags, base directory, console callback (may be nil)</param>
/// <returns>0 on success, -1 on failure (-1 if the options' Size does not match)</returns>
/// <remarks>
///   If <c>QJS_FEATURE_MODULES</c> is on, the ES module loader is installed into the runtime too.
/// </remarks>
function QJS_InstallRuntimeEx(ACtx: PJSContext; AOptions: PQJSOptions): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   Process default console output callback. Contexts without their own callback use this value.
///   Outputs to stdout/stderr if nil.
/// </summary>
procedure QJS_SetConsoleCallback(ACallback: TQJSConsoleCallback; AUserData: Pointer); stdcall; external QJS_LIB delayed;

/// <summary>
///   Context-specific console callback. nil returns to the process default.
/// </summary>
procedure QJS_SetContextConsoleCallback(ACtx: PJSContext; ACallback: TQJSConsoleCallback; AUserData: Pointer); stdcall; external QJS_LIB delayed;

/// <summary>
///   Timer tick (legacy, QJS_PollEvents recommended)
/// </summary>
function QJS_TimerTick(ACtx: PJSContext): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   Releases this context's timers, require cache and pending fetches. Call before freeing the JSContext.
/// </summary>
/// <remarks>
///   Warning: does not touch the state of other contexts. Safe to call several times.
/// </remarks>
procedure QJS_Cleanup(ACtx: PJSContext); stdcall; external QJS_LIB delayed;

/// <summary>
///   Processes this context's completed fetches and expired timers (non-blocking).
/// </summary>
/// <returns>
///   Number of active timers plus fetches in progress of this context (0 means nothing to do)
/// </returns>
function QJS_PollEvents(ACtx: PJSContext): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   Unified event loop. Handles PendingJob plus libuv inside the DLL.
/// </summary>
/// <param name="ACtx">
///   JSContext handle
/// </param>
/// <param name="AProcessMessages">
///   UI message pump callback (may be nil)
/// </param>
/// <param name="ACancelFlag">
///   Setting a non-zero value stops the loop (may be nil)
/// </param>
procedure QJS_RunEventLoop(ACtx: PJSContext; AProcessMessages: Pointer; ACancelFlag: PInteger); stdcall; external QJS_LIB delayed;

/// <summary>
///   Event loop taking a time limit and message pump.
/// </summary>
/// <param name="ACtx">JSContext handle</param>
/// <param name="ATimeoutMs">Time limit (ms). Negative means unlimited.</param>
/// <param name="APump">UI pump called while waiting (may be nil). If given, it wakes when a window message arrives.</param>
/// <param name="APumpUserData">Value passed to APump</param>
/// <param name="ACancelFlag">Setting a non-zero value stops the loop (may be nil)</param>
/// <returns>QJS_LOOP_IDLE / QJS_LOOP_TIMEOUT / QJS_LOOP_CANCELLED</returns>
function QJS_RunEventLoopEx(ACtx: PJSContext; ATimeoutMs: Integer; APump: TQJSPumpCallback;
  APumpUserData: Pointer; ACancelFlag: PInteger): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   Process default base directory for module lookup (UTF-16)
/// </summary>
procedure QJS_SetScriptDir(ADir: PWideChar); stdcall; external QJS_LIB delayed;

/// <summary>
///   Context-specific base directory. nil returns to the process default.
/// </summary>
procedure QJS_SetContextScriptDir(ACtx: PJSContext; ADir: PWideChar); stdcall; external QJS_LIB delayed;

/// <summary>
///   Registers the ES module loader in the runtime (normalize + loader + import attributes).
/// </summary>
procedure QJS_InstallModuleLoader(ARuntime: PJSRuntime); stdcall; external QJS_LIB delayed;

/// <summary>
///   Fills <c>import.meta</c> (url, filename, dirname, main, resolve) of a module compiled with
///   <c>JS_EVAL_TYPE_MODULE or JS_EVAL_FLAG_COMPILE_ONLY</c>.
/// </summary>
/// <param name="ACtx">Context</param>
/// <param name="AModuleFunc">Value returned by the COMPILE_ONLY evaluation</param>
/// <param name="AIsMain">1 if the entry module</param>
/// <returns>0 on success, -1 on failure (an exception is set)</returns>
/// <remarks>
///   Warning: call it before evaluation. Filled afterwards, the module body has already read
///   <c>import.meta.url</c> as undefined.
/// </remarks>
function QJS_SetImportMeta(ACtx: PJSContext; AModuleFunc: JSValueConst; AIsMain: Integer): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   1 if the UTF-8 source has ES module syntax (import/export).
/// </summary>
function QJS_DetectModuleSyntax(ASource: PAnsiChar; ALength: NativeUInt): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   Sets the default fetch time limits (ms) of this context.
/// </summary>
/// <param name="ACtx">Target context</param>
/// <param name="AConnectMs">Limit of name resolution and connect. 0 or less means the built-in default (10000)</param>
/// <param name="AReceiveMs">Limit of no progress in sending and receiving. 0 or less means the built-in default
/// (30000)</param>
/// <returns>0. -1 if the runtime is not installed in that context</returns>
/// <remarks>
///   To change only one request, give <c>fetch(url, { connectTimeout, timeout, totalTimeout })</c> in JS: that
///   overrides this default.
///   <para>Warning: <c>AReceiveMs</c> (= <c>timeout</c> in JS) is a no-progress deadline: "cut off if nothing is
///   received for this long". A slow transfer that keeps arriving is not cut however long it takes. To limit total
///   time, use the per-request <c>totalTimeout</c> or the standard <c>AbortSignal.timeout(ms)</c>.</para>
///   <para>Warning: when the deadline passes, the Promise is rejected with an Error named <c>TimeoutError</c> and the
///   transfer is actually cut. It is told apart from a user cancel (<c>AbortError</c>) by name.</para>
///   <para>Warning: WinHTTP receive limits have a floor of a few seconds. So a deadline watchdog thread per context
///   cuts the transfer at expiry. WinHttpSetTimeouts remains as a last resort.</para>
/// </remarks>
function QJS_SetFetchTimeouts(ACtx: PJSContext; AConnectMs, AReceiveMs: Integer): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   Cuts all fetches in progress in this context (actually closes the connections).
/// </summary>
/// <param name="ACtx">Target context</param>
/// <returns>Number of requests cut</returns>
/// <remarks>
///   The Promise of a cut request is rejected with an Error named <c>AbortError</c>.
///   When freeing a context, <c>QJS_Cleanup</c> already does the same, so there is no need to call it separately.
/// </remarks>
function QJS_AbortFetches(ACtx: PJSContext): Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   Asks whether Intl is answering with the system ICU or with the built-in fallback.
/// </summary>
/// <param name="AVersion">Buffer receiving the ICU version (e.g. '72.1.0.4'). May be nil</param>
/// <param name="AVersionCap">Number of characters of AVersion</param>
/// <param name="ADll">Buffer receiving the name of the DLL actually opened (e.g. 'icu.dll'). May be nil</param>
/// <param name="ADllCap">Number of characters of ADll</param>
/// <returns>1 if the system ICU is used, 0 for the built-in ko/en fallback</returns>
/// <remarks>
///   Warning: the fallback is silent: even on PCs without ICU (below Windows 10 1703) <c>Intl</c> does not
///   disappear and built-in tables answer instead. That keeps alive libraries that branch on <c>typeof Intl</c>, but
///   values may come out in ko/en shape rather than the requested locale.
///   <para>So leave this value as one line in the install check or diagnostic log: when a report "numbers and dates come
///   out differently only on that PC" arrives, look here first.</para>
///   <para>To see the same from script, read <c>Intl.__sc</c> (non-enumerable) and
///   <c>resolvedOptions().locale</c>.</para>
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
  /// <summary><c>QJS_GetFeatures</c> bit: honors <c>redirect: 'manual'</c> of fetch.</summary>
  QJS_CAP_FETCH_REDIRECT_MANUAL = $00000001;

/// <summary>
///   Bit set of what this <c>lumiquickjs.dll</c> supports (<c>QJS_CAP_*</c>).
/// </summary>
/// <returns>OR of the supported bits.</returns>
/// <remarks>
///   Warning: an old lumiquickjs.dll silently ignores <c>redirect: 'manual'</c> of fetch: with no error or
///   warning WinHTTP follows the redirect and the attached <c>Authorization</c> leaks to a host not allowed. Code
///   relying on this option for security (FBPlugin.Js) must check the <c>QJS_CAP_FETCH_REDIRECT_MANUAL</c> bit before
///   loading.
///   <para>Warning: an old DLL does not have this function at all: being <c>delayed</c>, an exception arises at the
///   moment of the call. Always wrap with <c>try..except</c> and read the exception too as "not supported".</para>
/// </remarks>
function QJS_GetFeatures: Integer; stdcall; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL function imports: debugger
// ---------------------------------------------------------------------------

type
  /// <summary>
  ///   Debug break callback. 0=continue, 1=stop.
  /// </summary>
  TQJSDebugBreakCallback = function(ALine: Integer; AFileName: PAnsiChar; AUserData: Pointer): Integer; stdcall;

/// <summary>
///   Installs the debugger in the context (registers the __dbg global function).
/// </summary>
procedure QJS_DebugInstall(ACtx: PJSContext); stdcall; external QJS_LIB delayed;

/// <summary>
///   Sets the debug break callback.
/// </summary>
procedure QJS_DebugSetCallback(ACallback: TQJSDebugBreakCallback; AUserData: Pointer); stdcall; external QJS_LIB delayed;

/// <summary>
///   Sets or clears a breakpoint. ALine: 1-based.
/// </summary>
procedure QJS_DebugSetBreakpoint(ALine: Integer; AEnabled: Integer); stdcall; external QJS_LIB delayed;

/// <summary>
///   Clears all breakpoints.
/// </summary>
procedure QJS_DebugClearBreakpoints; stdcall; external QJS_LIB delayed;

/// <summary>
///   Sets the step mode. 0=Run, 1=StepOver, 2=StepInto, 3=StepOut.
/// </summary>
procedure QJS_DebugSetStepMode(AMode: Integer); stdcall; external QJS_LIB delayed;

/// <summary>
///   Returns the current step mode.
/// </summary>
function QJS_DebugGetStepMode: Integer; stdcall; external QJS_LIB delayed;

/// <summary>
///   Inserts __dbg(line) calls into source code.
/// </summary>
/// <returns>
///   A malloc string. Free with QJS_DebugFreeString.
/// </returns>
function QJS_DebugInstrument(ASource, AFileName: PAnsiChar): PAnsiChar; stdcall; external QJS_LIB delayed;

/// <summary>
///   Frees the string returned by QJS_DebugInstrument.
/// </summary>
procedure QJS_DebugFreeString(AStr: PAnsiChar); stdcall; external QJS_LIB delayed;

/// <summary>
///   Returns the variables of the current scope as JSON.
/// </summary>
/// <returns>
///   A malloc string. Free with QJS_DebugFreeString.
/// </returns>
function QJS_DebugGetLocals(ACtx: PJSContext): PAnsiChar; stdcall; external QJS_LIB delayed;

/// <summary>
///   Evaluates an expression in the scope of the frame where execution is stopped.
/// </summary>
/// <param name="ACtx">The stopped context.</param>
/// <param name="AExpr">Expression to evaluate (UTF-8).</param>
/// <returns>
///   A malloc string <c>{"ok":true,"text":"..."}</c> or <c>{"ok":false,"text":"error"}</c>.
///   Free with QJS_DebugFreeString.
/// </returns>
/// <remarks>Warning: it does not evaluate in global scope: then the local variables the user is looking at would
///   show as <c>not defined</c>, which is worse than nothing.</remarks>
function QJS_DebugEval(ACtx: PJSContext; AExpr: PAnsiChar): PAnsiChar; stdcall; external QJS_LIB delayed;

/// <summary>
///   Runs a script in one go (create runtime → run → free).
/// </summary>
/// <returns>
///   0=success, 1=error
/// </returns>
function QJS_ExecScript(ACode: PWideChar; AFileName: PWideChar; AScriptDir: PWideChar; AConsoleCb: TQJSConsoleCallback; AUserData: Pointer): Integer; stdcall; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL function imports: ArrayBuffer / TypedArray
// ---------------------------------------------------------------------------

/// <summary>
///   Creates an ArrayBuffer backed by buf.
/// </summary>
/// <param name="max_len">
///   0 gives a fixed length ArrayBuffer; non-zero makes it resizable and becomes maxByteLength.
/// </param>
/// <param name="realloc_func">
///   If nil, quickjs does not manage the memory at all (no resize or transfer).
///   Required for resizable ArrayBuffers (except SharedArrayBuffer).
/// </param>
function  JS_NewArrayBuffer(ctx: PJSContext; buf: PByte; len: NativeUInt; max_len: NativeUInt; realloc_func: TJSReallocArrayBufferDataFunc; opaque: Pointer; is_shared: Boolean): JSValue; cdecl; external QJS_LIB delayed;
function  JS_NewArrayBufferCopy(ctx: PJSContext; buf: PByte; len: NativeUInt): JSValue; cdecl; external QJS_LIB delayed;
procedure JS_DetachArrayBuffer(ctx: PJSContext; obj: JSValueConst); cdecl; external QJS_LIB delayed;
function  JS_GetArrayBuffer(ctx: PJSContext; psize: PNativeUInt; obj: JSValueConst): PByte; cdecl; external QJS_LIB delayed;
function  JS_IsArrayBuffer(obj: JSValueConst): Boolean; cdecl; external QJS_LIB delayed;
function  JS_GetUint8Array(ctx: PJSContext; psize: PNativeUInt; obj: JSValueConst): PByte; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL function imports: Object serialization
// ---------------------------------------------------------------------------

function JS_WriteObject(ctx: PJSContext; psize: PNativeUInt; obj: JSValueConst; flags: Integer): PByte; cdecl; external QJS_LIB delayed;
function JS_ReadObject(ctx: PJSContext; buf: PByte; buf_len: NativeUInt; flags: Integer): JSValue; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL function imports: Equality
// ---------------------------------------------------------------------------

function JS_IsEqual(ctx: PJSContext; op1, op2: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function JS_IsStrictEqual(ctx: PJSContext; op1, op2: JSValueConst): Boolean; cdecl; external QJS_LIB delayed;
function JS_IsSameValue(ctx: PJSContext; op1, op2: JSValueConst): Boolean; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  DLL function imports: Misc
// ---------------------------------------------------------------------------

function JS_IsInstanceOf(ctx: PJSContext; val, obj: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
procedure JS_SetIsHTMLDDA(ctx: PJSContext; obj: JSValueConst); cdecl; external QJS_LIB delayed;
function JS_GetVersion: PAnsiChar; cdecl; external QJS_LIB delayed;

function JS_GetScriptOrModuleName(ctx: PJSContext; n_stack_levels: Integer): JSAtom; cdecl; external QJS_LIB delayed;
function JS_LoadModule(ctx: PJSContext; basename, filename: PAnsiChar; attributes: JSValueConst): JSValue; cdecl; external QJS_LIB delayed;
function JS_SealObject(ctx: PJSContext; obj: JSValueConst): Integer; cdecl; external QJS_LIB delayed;
function JS_FreezeObject(ctx: PJSContext; obj: JSValueConst): Integer; cdecl; external QJS_LIB delayed;

// ---------------------------------------------------------------------------
//  Inline helpers: JSValue creation and checks
// ---------------------------------------------------------------------------

/// <summary>
///   Creates a JSValue from a tag and an int32 value.
/// </summary>
function JS_MKVAL(tag: Integer; val: Int32): JSValue; inline;

/// <summary>
///   Creates a JSValue from a tag and a pointer.
/// </summary>
function JS_MKPTR(tag: Integer; ptr: Pointer): JSValue; inline;

/// <summary>
///   Extracts the tag from a JSValue.
/// </summary>
function JS_VALUE_GET_TAG(v: JSValue): Integer; inline;

/// <summary>
///   Extracts the int32 value from a JSValue.
/// </summary>
function JS_VALUE_GET_INT(v: JSValue): Int32; inline;

/// <summary>
///   Extracts the bool value from a JSValue.
/// </summary>
function JS_VALUE_GET_BOOL(v: JSValue): Integer; inline;

/// <summary>
///   Extracts the float64 value from a JSValue.
/// </summary>
function JS_VALUE_GET_FLOAT64(v: JSValue): Double; inline;

/// <summary>
///   Extracts the pointer from a JSValue.
/// </summary>
function JS_VALUE_GET_PTR(v: JSValue): Pointer; inline;

/// <summary>
///   Checks whether the tag is FLOAT64.
/// </summary>
function JS_TAG_IS_FLOAT64(tag: Integer): Boolean; inline;

/// <summary>
///   Returns the normalized tag (FLOAT64 unified under NaN boxing).
/// </summary>
function JS_VALUE_GET_NORM_TAG(v: JSValue): Integer; inline;

/// <summary>
///   Checks whether it is reference counted.
/// </summary>
function JS_VALUE_HAS_REF_COUNT(v: JSValue): Boolean; inline;

// Special value creation
function JS_NULL: JSValue; inline;
function JS_UNDEFINED: JSValue; inline;
function JS_FALSE: JSValue; inline;
function JS_TRUE: JSValue; inline;
function JS_EXCEPTION: JSValue; inline;
function JS_UNINITIALIZED: JSValue; inline;

// Value creation helpers
function JS_NewBool(ctx: PJSContext; val: Boolean): JSValue; inline;
function JS_NewInt32(ctx: PJSContext; val: Int32): JSValue; inline;
function JS_NewFloat64_(ctx: PJSContext; val: Double): JSValue; inline;
function JS_NewInt64_(ctx: PJSContext; val: Int64): JSValue; inline;
function JS_NewUint32_(ctx: PJSContext; val: UInt32): JSValue; inline;

// Type check helpers
function JS_IsNumber(v: JSValueConst): Boolean; inline;
function JS_IsBool(v: JSValueConst): Boolean; inline;
function JS_IsNull_(v: JSValueConst): Boolean; inline;
function JS_IsUndefined_(v: JSValueConst): Boolean; inline;
function JS_IsException_(v: JSValueConst): Boolean; inline;
function JS_IsUninitialized_(v: JSValueConst): Boolean; inline;
function JS_IsString(v: JSValueConst): Boolean; inline;
function JS_IsSymbol(v: JSValueConst): Boolean; inline;
function JS_IsObject_(v: JSValueConst): Boolean; inline;

// String helpers
function JS_NewString(ctx: PJSContext; str: PAnsiChar): JSValue; inline;
function JS_ToCStringLen(ctx: PJSContext; plen: PNativeUInt; val1: JSValueConst): PAnsiChar; inline;
function JS_ToCString(ctx: PJSContext; val1: JSValueConst): PAnsiChar; inline;

// CFunction helpers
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
