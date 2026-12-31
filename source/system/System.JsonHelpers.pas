/// <summary>
///   Helpers for using System.Json. Reduce repeated patterns to one line.
///     - Parse + try/finally Free → TryParseObj / TryParseArr (string, bytes), HoldObj / HoldArr
///     - JSON file I/O → LoadObjectFromFile / SaveObjectToFile (atomic)
///     - Deep paths → PathS / PathI / PathI64 / PathF / PathB / PathDate / PathObj / PathArr / PathExists
///       (array indexes can be used in dot notation: 'items[0].sku')
///     - Null-safe single key → SafeStr / SafeInt / SafeInt64 / SafeFloat / SafeBool / SafeDate / SafeEnum / SafeObj /
///       SafeArr
///     - Whole arrays → Strings / Ints / Objects
///     - Building → NewObject / NewArray / SetEnum / SetDate / Merge / ToBytes
///     - The same as methods → TJsonObjectHelper, TJsonArrayHelper (<c>LObj.Str('name')</c>)
/// </summary>
unit System.JsonHelpers;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.TypInfo,
  System.Json;
{$ENDREGION}

type
  /// <summary>
  ///   RAII pattern: automatically freed when the scope ends.
  ///   Example:
  ///     var H := JsonObj(TJsonObject.Parse(LText) as TJsonObject);
  ///     if H.Obj &lt;&gt; nil then ...
  ///     { freed automatically at scope end: no finally Free needed }
  /// </summary>
  IJsonObjectHolder = interface
    ['{0F5E4A11-9C7C-4D11-8A1E-1B8C7B5E9F23}']
    /// <summary>Returns the JSON object owned by the holder. nil allowed.</summary>
    function GetObj: TJsonObject;
    /// <summary>Access to the JSON object owned by the holder. The holder is responsible for Free.</summary>
    property Obj: TJsonObject read GetObj;
  end;

  /// <summary>Owns a JSON array and frees it when the last interface reference is released.</summary>
  IJsonArrayHolder = interface
    ['{0F5E4A12-9C7C-4D11-8A1E-1B8C7B5E9F23}']
    /// <summary>Returns the JSON array owned by the holder. nil allowed.</summary>
    function GetArr: TJsonArray;
    /// <summary>Access to the JSON array owned by the holder. The holder is responsible for Free.</summary>
    property Arr: TJsonArray read GetArr;
  end;

  /// <summary>
  ///   Helper class helpers for using System.Json.
  /// </summary>
  TJsonHelper = class
  private
    /// <summary>Converts an enum value to the name to write in JSON.</summary>
    class function EnumName(ATypeInfo: PTypeInfo; AOrdinal: Integer; AStripPrefix: Boolean): string; static;
    /// <summary>Reads the value of a key as an enum ordinal. ADefault if it cannot be read.</summary>
    class function EnumOrdinal(ATypeInfo: PTypeInfo; AObj: TJsonObject; const AKey: string;
      ADefault: Integer): Integer; static;
  public
    { -------- Safe parsing -------- }

    /// <summary>
    ///   Parses a JSON object without raising. Returns nil on failure: the caller must check for nil.
    ///   The caller is responsible for Free. Use HoldObj if RAII is needed.
    /// </summary>
    class function TryParseObj(const AJson: string): TJsonObject; overload; static;

    /// <summary>
    ///   Parses a JSON array without raising.
    /// </summary>
    class function TryParseArr(const AJson: string): TJsonArray; overload; static;

    /// <summary>Parses a JSON object from UTF-8 bytes without raising. nil on failure. No conversion to string.</summary>
    /// <param name="ABytes">JSON in UTF-8 (as received from a socket or file).</param>
    /// <returns>Parsed object (owned by the caller) or nil.</returns>
    class function TryParseObj(const ABytes: TBytes): TJsonObject; overload; static;

    /// <summary>Parses a JSON array from UTF-8 bytes without raising. nil on failure.</summary>
    /// <param name="ABytes">JSON in UTF-8.</param>
    /// <returns>Parsed array (owned by the caller) or nil.</returns>
    class function TryParseArr(const ABytes: TBytes): TJsonArray; overload; static;

    /// <summary>Serializes JSON to UTF-8 bytes, usable as is for a socket or file.</summary>
    /// <param name="AJson">Object or array. Returns an empty array if nil.</param>
    /// <param name="ACompact">One line if True, indented if False.</param>
    /// <returns>UTF-8 bytes (no BOM).</returns>
    class function ToBytes(AJson: TJsonBaseObject; ACompact: Boolean = True): TBytes; static;

    /// <summary>
    ///   Loads a JSON object from a file. nil if the file is missing or parsing fails.
    /// </summary>
    class function LoadObjectFromFile(const APath: string): TJsonObject; static;

    /// <summary>
    ///   Loads a JSON array from a file. nil if the file is missing or parsing fails.
    /// </summary>
    class function LoadArrayFromFile(const APath: string): TJsonArray; static;

    /// <summary>
    ///   Saves a JSON object atomically (write to temp, then swap in at once).
    ///   Based on System.AtomicFile: a crash while writing keeps the existing file.
    /// </summary>
    class procedure SaveObjectToFile(AObj: TJsonObject; const APath: string; AIndent: Boolean = True); static;

    /// <summary>
    ///   Saves a JSON array atomically.
    /// </summary>
    class procedure SaveArrayToFile(AArr: TJsonArray; const APath: string; AIndent: Boolean = True); static;

    { -------- Deep paths (dot notation) -------- }

    /// <summary>
    ///   Safe extraction by dot-notation path. Empty string if an intermediate object is missing.
    ///   E.g. PathS(root, 'user.address.city')
    /// </summary>
    class function PathS(AObj: TJsonObject; const APath: string; const ADefault: string = ''): string; static;

    /// <summary>
    ///   Safe extraction by dot-notation path (integer).
    /// </summary>
    class function PathI(AObj: TJsonObject; const APath: string; ADefault: Integer = 0): Integer; static;

    /// <summary>
    ///   Safe extraction by dot-notation path (Boolean).
    /// </summary>
    class function PathB(AObj: TJsonObject; const APath: string; ADefault: Boolean = False): Boolean; static;

    /// <summary>Safe extraction by dot-notation path (64-bit integer).</summary>
    class function PathI64(AObj: TJsonObject; const APath: string; ADefault: Int64 = 0): Int64; static;

    /// <summary>Safe extraction by dot-notation path (float).</summary>
    class function PathF(AObj: TJsonObject; const APath: string; ADefault: Double = 0): Double; static;

    /// <summary>Safe extraction by dot-notation path (date and time). Reading rules are the same as <see cref="SafeDate"/>.</summary>
    class function PathDate(AObj: TJsonObject; const APath: string; ADefault: TDateTime = 0): TDateTime; static;

    /// <summary>
    ///   Whether the key at the end of a dot-notation path exists.
    /// </summary>
    class function PathExists(AObj: TJsonObject; const APath: string): Boolean; static;

    /// <summary>
    ///   Gets the object at the end of a dot-notation path. nil if missing. Do not Free (owned by the parent).
    /// </summary>
    class function PathObj(AObj: TJsonObject; const APath: string): TJsonObject; static;

    /// <summary>
    ///   Gets the array at the end of a dot-notation path. nil if missing.
    /// </summary>
    class function PathArr(AObj: TJsonObject; const APath: string): TJsonArray; static;

    { -------- Null-safe single key (nil object allowed) -------- }

    { -------- Copying between arrays -------- }

    /// <summary>
    ///   Moves one array element to another array preserving its type.
    /// </summary>
    /// <remarks>
    ///   Warning: use it where RTL <c>Items[I].Clone</c> would be: System.Json does not hold scalar values as objects,
    ///   so there is nothing to Clone. It looks at the kind and calls the matching <c>Add</c> overload.
    ///   Only objects and arrays are cloned; the rest are moved as values.
    /// </remarks>
    class procedure CopyItem(const ASrc: TJsonArray; const AIndex: Integer;
      const ADst: TJsonArray); static;

    { -------- Null-safe single key (nil object allowed) -------- }

    /// <summary>Reads a key's value as a string. ADefault if the object is nil, key missing or conversion unsupported.</summary>
    class function SafeStr(AObj: TJsonObject; const AKey: string; const ADefault: string = ''): string; static;
    /// <summary>Reads a key's value as a 32-bit integer. ADefault if nil object, missing key or unsupported conversion.</summary>
    class function SafeInt(AObj: TJsonObject; const AKey: string; ADefault: Integer = 0): Integer; static;
    /// <summary>Reads a key's value as a 64-bit integer. ADefault if nil object, missing key or unsupported conversion.</summary>
    class function SafeInt64(AObj: TJsonObject; const AKey: string; ADefault: Int64 = 0): Int64; static;
    /// <summary>Reads a key's value as a Boolean. ADefault if nil object, missing key or unsupported conversion.</summary>
    /// <remarks>Warning: a string is True only when it matches <c>true</c> including case. Other strings are False.</remarks>
    class function SafeBool(AObj: TJsonObject; const AKey: string; ADefault: Boolean = False): Boolean; static;
    /// <summary>Reads a key's value as a double. ADefault if nil object, missing key or unsupported conversion.</summary>
    class function SafeFloat(AObj: TJsonObject; const AKey: string; ADefault: Double = 0): Double; static;

    /// <summary>Reads a key's ISO-8601 string as local time. ADefault if missing or not readable as a date.</summary>
    /// <remarks>Values with a time zone (<c>Z</c>, <c>+09:00</c>) are converted to local time. Values without a time zone and date-only values (<c>yyyy-mm-dd</c>) are read as local time as written.</remarks>
    class function SafeDate(AObj: TJsonObject; const AKey: string; ADefault: TDateTime = 0): TDateTime; static;
    /// <summary>Object of a key. nil if the object is nil, key missing or value not an object (null too). Do not Free.</summary>
    class function SafeObj(AObj: TJsonObject; const AKey: string): TJsonObject; static;
    /// <summary>Array of a key. nil if the object is nil, key missing or value not an array. Do not Free (parent owns).</summary>
    class function SafeArr(AObj: TJsonObject; const AKey: string): TJsonArray; static;
    /// <summary>Whether the key exists with a non-null value. False if the object is nil.</summary>
    class function HasValue(AObj: TJsonObject; const AKey: string): Boolean; static;

    /// <summary>Reads a key's value as an enum. Accepts a name (case-insensitive) or an ordinal.</summary>
    /// <remarks>
    ///   Names are accepted without prefix too: <c>llWarning</c> reads from <c>"llWarning"</c>, <c>"warning"</c> or
    ///   <c>3</c>. ADefault for an unknown name, an out-of-range ordinal or another type.
    /// </remarks>
    class function SafeEnum<T>(AObj: TJsonObject; const AKey: string; ADefault: T): T; static;

    { -------- Whole arrays -------- }

    /// <summary>Elements as a string array. Unreadable elements (object, array, null) are skipped. Empty if nil.</summary>
    class function Strings(AArr: TJsonArray): TArray<string>; overload; static;
    /// <summary>The array of a key as a string array. Empty if the key is missing or not an array.</summary>
    class function Strings(AObj: TJsonObject; const AKey: string): TArray<string>; overload; static;
    /// <summary>Elements as an integer array. Elements not readable as integers are skipped. Empty array if nil.</summary>
    class function Ints(AArr: TJsonArray): TArray<Integer>; overload; static;
    /// <summary>The array of a key as an integer array. Empty if the key is missing or not an array.</summary>
    class function Ints(AObj: TJsonObject; const AKey: string): TArray<Integer>; overload; static;
    /// <summary>Objects in the array; non-objects (null too) are skipped. Empty if nil. Do not Free (array owns).</summary>
    /// <remarks>Use <c>for var LItem in TJsonHelper.Objects(LArr) do</c> to loop without index or type checks.</remarks>
    class function Objects(AArr: TJsonArray): TArray<TJsonObject>; overload; static;
    /// <summary>Objects in the array of a key. Empty if the key is missing or not an array.</summary>
    class function Objects(AObj: TJsonObject; const AKey: string): TArray<TJsonObject>; overload; static;

    { -------- Building -------- }

    /// <summary>Object from alternating keys and values: <c>NewObject(['name', '홍길동', 'age', 30, 'tags', NewArray(['a', 'b'])])</c>.</summary>
    /// <param name="APairs">Pairs of key (string) and value. Values: string, integer, float, Boolean, nil (null), TJsonObject, TJsonArray.</param>
    /// <returns>New object (owned by the caller).</returns>
    /// <remarks>
    ///   Warning: a TJsonObject or TJsonArray passed as a value is owned by the new object: do not Free it
    ///   separately. A non-string key or a last key with a missing value is skipped.
    /// </remarks>
    class function NewObject(const APairs: array of const): TJsonObject; static;
    /// <summary>Array from listed values: <c>NewArray(['a', 1, True])</c>.</summary>
    /// <param name="AValues">String, integer, float, Boolean, nil (null), TJsonObject, TJsonArray.</param>
    /// <returns>New array (owned by the caller).</returns>
    /// <remarks>Warning: a TJsonObject or TJsonArray passed as a value is owned by the new array.</remarks>
    class function NewArray(const AValues: array of const): TJsonArray; static;
    /// <summary>Writes an enum value by name. Read it with <see cref="SafeEnum"/>.</summary>
    /// <param name="AStripPrefix">If True, strips the lowercase prefix and lowercases the first letter (<c>llWarning</c> → <c>"warning"</c>).</param>
    class procedure SetEnum<T>(AObj: TJsonObject; const AKey: string; AValue: T; AStripPrefix: Boolean = True); static;
    /// <summary>Writes a local time as an ISO-8601 string with time zone. Read it with <see cref="SafeDate"/>.</summary>
    class procedure SetDate(AObj: TJsonObject; const AKey: string; AValue: TDateTime); static;
    /// <summary>Puts the keys of ASrc on top of ADst: used to override default settings with user settings.</summary>
    /// <param name="ADst">Receiver. The same key is replaced by the value of ASrc.</param>
    /// <param name="ASrc">Side to put on. Not changed (values are copied).</param>
    /// <param name="ADeep">If True, a key that is an object on both sides is merged inside instead of replaced.</param>
    /// <remarks>Arrays are not merged but replaced. A null in ASrc counts as a value and overwrites.</remarks>
    class procedure Merge(ADst, ASrc: TJsonObject; ADeep: Boolean = True); static;
  end;

  /// <summary>Uses the reading functions of <c>TJsonHelper</c> as methods of the object: <c>LObj.Str('name')</c>.</summary>
  /// <remarks>
  ///   <para>All return the default without raising. Callable even when the object is nil:
  ///   <c>LObj.Obj('user').Str('name')</c> is an empty string even without <c>user</c>.</para>
  ///   <para>Warning: visible only in units that use this unit.</para>
  /// </remarks>
  TJsonObjectHelper = class helper for TJsonObject
  public
    /// <summary>Array of a key. nil if missing or not an array.</summary>
    function Arr(const AKey: string): TJsonArray;
    /// <summary>Boolean of a key. ADefault if missing or unreadable.</summary>
    function Bool(const AKey: string; ADefault: Boolean = False): Boolean;
    /// <summary>ISO-8601 date and time (local) of a key. ADefault if missing or unreadable.</summary>
    function Date(const AKey: string; ADefault: TDateTime = 0): TDateTime;
    /// <summary>Float of a key. ADefault if missing or unreadable.</summary>
    function Float(const AKey: string; ADefault: Double = 0): Double;
    /// <summary>Whether the key exists with a non-null value.</summary>
    function Has(const AKey: string): Boolean;
    /// <summary>Integer of a key. ADefault if missing or unreadable.</summary>
    function Int(const AKey: string; ADefault: Integer = 0): Integer;
    /// <summary>The array of a key as an integer array.</summary>
    function Ints(const AKey: string): TArray<Integer>;
    /// <summary>64-bit integer of a key. ADefault if missing or unreadable.</summary>
    function Long(const AKey: string; ADefault: Int64 = 0): Int64;
    /// <summary>Object of a key. nil if missing or not an object.</summary>
    function Obj(const AKey: string): TJsonObject;
    /// <summary>Objects in the array of a key.</summary>
    function Objects(const AKey: string): TArray<TJsonObject>;
    /// <summary>Array at a dot-notation path. nil if missing.</summary>
    function PathArr(const APath: string): TJsonArray;
    /// <summary>Boolean at a dot-notation path.</summary>
    function PathBool(const APath: string; ADefault: Boolean = False): Boolean;
    /// <summary>Float at a dot-notation path.</summary>
    function PathFloat(const APath: string; ADefault: Double = 0): Double;
    /// <summary>Whether there is a value at the end of a dot-notation path.</summary>
    function PathHas(const APath: string): Boolean;
    /// <summary>Integer at a dot-notation path.</summary>
    function PathInt(const APath: string; ADefault: Integer = 0): Integer;
    /// <summary>Object at a dot-notation path. nil if missing.</summary>
    function PathObj(const APath: string): TJsonObject;
    /// <summary>String at a dot-notation path.</summary>
    function PathStr(const APath: string; const ADefault: string = ''): string;
    /// <summary>String of a key. ADefault if missing or unreadable.</summary>
    function Str(const AKey: string; const ADefault: string = ''): string;
    /// <summary>The array of a key as a string array.</summary>
    function Strings(const AKey: string): TArray<string>;
  end;

  /// <summary>Uses the array functions of <c>TJsonHelper</c> as methods of the array. Callable even when nil.</summary>
  TJsonArrayHelper = class helper for TJsonArray
  public
    /// <summary>Elements as an integer array. Elements not readable as integers are skipped.</summary>
    function Ints: TArray<Integer>;
    /// <summary>Objects in the array. Elements that are not objects are skipped.</summary>
    function Objects: TArray<TJsonObject>;
    /// <summary>Elements as a string array. Elements not readable as strings are skipped.</summary>
    function Strings: TArray<string>;
  end;

  /// <summary>
  ///   Wrapper that frees at scope end. Exception safe.
  /// </summary>
  function HoldObj(AObj: TJsonObject): IJsonObjectHolder;
  /// <summary>Takes ownership of an array and returns a holder that frees it when the last reference is released.</summary>
  function HoldArr(AArr: TJsonArray): IJsonArrayHolder;

/// <summary>
///   Converts one value to a JSON literal string (escape and encoding safe).
///     Supports scalars, strings, TJsonObject and TJsonArray. For building JS function arguments.
/// </summary>
function JsonArgLiteral(const V: TVarRec): string;
/// <summary>
///   Converts an array of const to a comma-joined JSON argument list (injection safe).
///     E.g. [42, '홍길동', True, LObj] → '42,"홍길동",true,{...}'.
/// </summary>
function BuildJsArgs(const AArgs: array of const): string;

/// <summary>
///   Creates or parses a JSON object concisely.
///     If AData is empty, returns a new empty TJsonObject (for building);
///     otherwise parses it and returns a TJsonObject.
///     Raises EJsonCastException if the parse result is not an object (array or primitive).
///     The caller owns the result and is responsible for Free.
///   If you want nil on failure, use TJsonHelper.TryParseObj.
/// </summary>
/// <param name="AData">JSON string to parse. Omitted or blank creates an empty object</param>
/// <returns>A new or parsed TJsonObject (owned by the caller)</returns>
/// <exception cref="EJsonCastException">Raised if the parse result is not an object</exception>
function JO(const AData: string = ''): TJsonObject;

/// <summary>
///   Creates or parses a JSON array concisely.
///     If AData is empty, returns a new empty TJsonArray (for building);
///     otherwise parses it and returns a TJsonArray.
///     Raises EJsonCastException if the parse result is not an array (object or primitive).
///     The caller owns the result and is responsible for Free.
///   If you want nil on failure, use TJsonHelper.TryParseArr.
/// </summary>
/// <param name="AData">JSON string to parse. Omitted or blank creates an empty array</param>
/// <returns>A new or parsed TJsonArray (owned by the caller)</returns>
/// <exception cref="EJsonCastException">Raised if the parse result is not an array</exception>
function JA(const AData: string = ''): TJsonArray;

implementation

{$REGION 'uses'}
uses
  System.IOUtils,
  System.DateUtils,
  System.Math,
  System.Internal.OsApi;
{$ENDREGION}

// 주의: ExtractFilePath 는 '/' 를 구분자로 보지 않아 'docs/ui.json' 에서 '' 를 주고, ForceDirectories('') 는
//   「Unable to create directory []」 EInOutError 를 낸다. 파일 이름만 받은 경우(현재 폴더)도 같다.
procedure JsonEnsureParentDir(const APath: string);
begin
  var LDir := TPath.GetDirectoryName(APath.Replace('/', PathDelim));

  if LDir <> '' then
  begin
    TDirectory.CreateDirectory(LDir);
  end;
end;

function JsonArgLiteral(const V: TVarRec): string;
var
  LStr: string;
  LArr: TJsonArray;
begin
  case V.VType of
    vtInteger:
      Exit(IntToStr(V.VInteger));
    vtInt64:
      Exit(IntToStr(V.VInt64^));
    vtBoolean:
      if V.VBoolean then
        Exit('true')
      else
        Exit('false');
    vtExtended:
      begin
        // 주의: FloatToStr 는 NaN·무한대를 「NAN」「INF」로 써 JS 에서 정의되지 않은 이름이 된다 — JSON 처럼 null 로 낸다.
        if IsNan(V.VExtended^) or IsInfinite(V.VExtended^) then
          Exit('null');
        Exit(FloatToStr(V.VExtended^, TFormatSettings.Invariant));
      end;
    vtCurrency:
      Exit(CurrToStr(V.VCurrency^, TFormatSettings.Invariant));
    vtObject:
      begin
        if (V.VObject <> nil) and (TObject(V.VObject) is TJsonObject) then
          Exit(TJsonObject(V.VObject).ToJSON(True));

        if (V.VObject <> nil) and (TObject(V.VObject) is TJsonArray) then
          Exit(TJsonArray(V.VObject).ToJSON(True));

        Exit('null');
      end;
    vtPointer:
      Exit('null');
    vtUnicodeString:
      LStr := string(V.VUnicodeString);
    vtWideString:
      LStr := WideString(V.VWideString);
    vtString:
      LStr := string(V.VString^);
    vtAnsiString:
      LStr := string(AnsiString(V.VAnsiString));
    vtChar:
      LStr := string(V.VChar);
    vtWideChar:
      LStr := V.VWideChar;
    vtPChar:
      LStr := string(AnsiString(V.VPChar));
    vtPWideChar:
      LStr := string(V.VPWideChar);
  else
    Exit('null');
  end;

  { 문자열: 1-요소 배열로 안전 이스케이프 후 대괄호 제거 → "..." 리터럴 }
  LArr := TJsonArray.Create;
  try
    LArr.Add(LStr);
    Result := LArr.ToJSON(True);
  finally
    LArr.Free;
  end;

  Result := Copy(Result, 2, Length(Result) - 2);
end;

function BuildJsArgs(const AArgs: array of const): string;
begin
  Result := '';

  for var I := 0 to High(AArgs) do
  begin
    if I > 0 then
      Result := Result + ',';
    Result := Result + JsonArgLiteral(AArgs[I]);
  end;
end;

resourcestring
  // 상류 System.Json 의 RsTypeCastError 와 동일 메시지(해당 resourcestring 은 구현부 private).
  RsTypeCastError = 'Cannot cast %s into %s';

function JO(const AData: string): TJsonObject;
begin
  if AData = '' then
  begin
    Exit(TJsonObject.Create);
  end;

  var LBase := TJsonObject.Parse(AData);
  if LBase = nil then
  begin
    Exit(TJsonObject.Create);
  end;

  if LBase is TJsonObject then
  begin
    Result := TJsonObject(LBase);
  end
  else
  begin
    var LName := LBase.ClassName;
    LBase.Free;
    raise EJsonCastException.CreateResFmt(@RsTypeCastError, [LName, 'TJsonObject']);
  end;
end;

function JA(const AData: string): TJsonArray;
begin
  if AData = '' then
  begin
    Exit(TJsonArray.Create);
  end;

  var LBase := TJsonArray.Parse(AData);
  if LBase = nil then
  begin
    Exit(TJsonArray.Create);
  end;

  if LBase is TJsonArray then
  begin
    Result := TJsonArray(LBase);
  end
  else
  begin
    var LName := LBase.ClassName;
    LBase.Free;
    raise EJsonCastException.CreateResFmt(@RsTypeCastError, [LName, 'TJsonArray']);
  end;
end;

type
  TJsonObjectHolder = class(TInterfacedObject, IJsonObjectHolder)
  private
    FObj: TJsonObject;

    function GetObj: TJsonObject;
  public
    constructor Create(AObj: TJsonObject);
    destructor Destroy; override;
  end;

  TJsonArrayHolder = class(TInterfacedObject, IJsonArrayHolder)
  private
    FArr: TJsonArray;
    function GetArr: TJsonArray;
  public
    constructor Create(AArr: TJsonArray);
    destructor Destroy; override;
  end;

{$REGION 'TJsonObjectHolder'}
constructor TJsonObjectHolder.Create(AObj: TJsonObject);
begin
  inherited Create;

  FObj := AObj;
end;

destructor TJsonObjectHolder.Destroy;
begin
  FObj.Free;

  inherited;
end;

function TJsonObjectHolder.GetObj: TJsonObject;
begin
  Result := FObj;
end;

{$ENDREGION}

{$REGION 'TJsonArrayHolder'}
constructor TJsonArrayHolder.Create(AArr: TJsonArray);
begin
  inherited Create;

  FArr := AArr;
end;

destructor TJsonArrayHolder.Destroy;
begin
  FArr.Free;

  inherited;
end;

function TJsonArrayHolder.GetArr: TJsonArray;
begin
  Result := FArr;
end;

function HoldObj(AObj: TJsonObject): IJsonObjectHolder;
begin
  Result := TJsonObjectHolder.Create(AObj);
end;

function HoldArr(AArr: TJsonArray): IJsonArrayHolder;
begin
  Result := TJsonArrayHolder.Create(AArr);
end;

{$ENDREGION}

{$REGION 'TJsonHelper'}
class function TJsonHelper.TryParseObj(const AJson: string): TJsonObject;
var
  LValue: TJsonBaseObject;
begin
  Result := nil;
  if AJson = '' then
    Exit;

  try
    LValue := TJsonObject.Parse(AJson);
    if LValue is TJsonObject then
      Result := TJsonObject(LValue)
    else
      LValue.Free;
  except
    Result := nil;
  end;
end;

class function TJsonHelper.TryParseArr(const AJson: string): TJsonArray;
var
  LValue: TJsonBaseObject;
begin
  Result := nil;
  if AJson = '' then
    Exit;

  try
    LValue := TJsonObject.Parse(AJson);
    if LValue is TJsonArray then
      Result := TJsonArray(LValue)
    else
      LValue.Free;
  except
    Result := nil;
  end;
end;

class function TJsonHelper.TryParseObj(const ABytes: TBytes): TJsonObject;
var
  LValue: TJsonBaseObject;
begin
  Result := nil;
  if Length(ABytes) = 0 then
    Exit;

  try
    LValue := TJsonBaseObject.ParseUtf8Bytes(@ABytes[0], Length(ABytes));
    if LValue is TJsonObject then
      Result := TJsonObject(LValue)
    else
      LValue.Free;
  except
    Result := nil;
  end;
end;

class function TJsonHelper.TryParseArr(const ABytes: TBytes): TJsonArray;
var
  LValue: TJsonBaseObject;
begin
  Result := nil;
  if Length(ABytes) = 0 then
    Exit;

  try
    LValue := TJsonBaseObject.ParseUtf8Bytes(@ABytes[0], Length(ABytes));
    if LValue is TJsonArray then
      Result := TJsonArray(LValue)
    else
      LValue.Free;
  except
    Result := nil;
  end;
end;

class function TJsonHelper.ToBytes(AJson: TJsonBaseObject; ACompact: Boolean): TBytes;
begin
  Result := nil;
  if AJson = nil then
    Exit;

  var LUtf8 := AJson.ToUtf8JSON(ACompact);
  SetLength(Result, Length(LUtf8));
  if Length(Result) > 0 then
    Move(Pointer(LUtf8)^, Result[0], Length(Result));
end;

class function TJsonHelper.LoadObjectFromFile(const APath: string): TJsonObject;
var
  LValue: TJsonBaseObject;
begin
  Result := nil;
  if (APath = '') or not TFile.Exists(APath) then
    Exit;

  { JsonDataObjects 의 ParseFromFile 직접 사용 — TFile.ReadAllText 의 중간
    string 생성 회피. 큰 파일에서 메모리 사용 ½로 감소. }
  try
    LValue := TJsonBaseObject.ParseFromFile(APath);
    if LValue is TJsonObject then
      Result := TJsonObject(LValue)
    else
      LValue.Free;
  except
    Result := nil;
  end;
end;

class function TJsonHelper.LoadArrayFromFile(const APath: string): TJsonArray;
var
  LValue: TJsonBaseObject;
begin
  Result := nil;
  if (APath = '') or not TFile.Exists(APath) then
    Exit;

  try
    LValue := TJsonBaseObject.ParseFromFile(APath);
    if LValue is TJsonArray then
      Result := TJsonArray(LValue)
    else
      LValue.Free;
  except
    Result := nil;
  end;
end;

class procedure TJsonHelper.SaveObjectToFile(AObj: TJsonObject; const APath: string; AIndent: Boolean);
var
  LTmp: string;
begin
  if (AObj = nil) or (APath = '') then
    Exit;

  JsonEnsureParentDir(APath);

  { JsonDataObjects 의 SaveToFile 을 직접 사용 — 중간 string 생성 회피.
    대용량 JSON 시 2x 메모리 사용 회피 + 문자열 복사 1회 절약.
    Compact=True 가 compact, False 가 pretty-print (JsonDataObjects 관례). }
  LTmp := APath + '.tmp';
  try
    AObj.SaveToFile(LTmp, not AIndent);  { AIndent → Compact=False }
    var LErr: Cardinal;
    if not OsReplaceFile(LTmp, APath, LErr) then
    begin
      try
        TFile.Delete(LTmp);
      except
        { 의도적 무시 — 임시파일 청소일 뿐이다. 바로 아래에서 진짜 원인(LErr)을 던지므로
          여기서 예외가 새면 원인이 <b>바뀌어</b> 보고된다. }
      end;

      RaiseLastOSError(LErr);
    end;
  except
    try
      TFile.Delete(LTmp);
    except
      { 의도적 무시 — 위와 같다. 아래 bare raise 로 원본 예외를 그대로 올린다. }
    end;

    raise;
  end;
end;

class procedure TJsonHelper.SaveArrayToFile(AArr: TJsonArray; const APath: string; AIndent: Boolean);
begin
  if (AArr = nil) or (APath = '') then
    Exit;

  JsonEnsureParentDir(APath);

  var LTmp := APath + '.tmp';
  try
    AArr.SaveToFile(LTmp, not AIndent);
    var LErr: Cardinal;
    if not OsReplaceFile(LTmp, APath, LErr) then
    begin
      try
        TFile.Delete(LTmp);
      except
      end;

      RaiseLastOSError(LErr);
    end;
  except
    try
      TFile.Delete(LTmp);
    except
    end;

    raise;
  end;
end;

{ ---- 항목 찾기 ---- }

/// 키의 항목을 <b>한 번만</b> 찾는다. 객체가 nil 이거나 키가 없으면 nil.
function FindValue(AObj: TJsonObject; const AKey: string): PJsonDataValue; inline;
begin
  Result := nil;
  if AObj <> nil then
  begin
    var LIndex := AObj.IndexOf(AKey);
    if LIndex >= 0 then
      Result := AObj.Items[LIndex];
  end;
end;

/// 경로 한 마디를 푼다. 마디 전체가 키면 그 값, 아니면 「이름[n][m]」으로 보고 배열 안으로 들어간다.
function ResolveSegment(AObj: TJsonObject; const ASegment: string): PJsonDataValue;
begin
  // 키 이름에 대괄호가 든 문서도 있다 — 글자 그대로의 키가 먼저다.
  Result := FindValue(AObj, ASegment);
  if (Result <> nil) or (AObj = nil) or (ASegment = '') or (ASegment[Length(ASegment)] <> ']') then
    Exit;

  var LOpen := Pos('[', ASegment);
  if LOpen <= 1 then
    Exit;

  Result := FindValue(AObj, Copy(ASegment, 1, LOpen - 1));

  var LPos := LOpen;
  var LLen := Length(ASegment);
  while (Result <> nil) and (LPos <= LLen) do
  begin
    // 「[」 숫자들 「]」
    if ASegment[LPos] <> '[' then
      Exit(nil);
    Inc(LPos);

    var LIndex := 0;
    var LDigits := 0;
    while (LPos <= LLen) and (ASegment[LPos] >= '0') and (ASegment[LPos] <= '9') and (LDigits < 9) do
    begin
      LIndex := LIndex * 10 + (Ord(ASegment[LPos]) - Ord('0'));
      Inc(LPos);
      Inc(LDigits);
    end;

    if (LDigits = 0) or (LPos > LLen) or (ASegment[LPos] <> ']') then
      Exit(nil);
    Inc(LPos);

    if Result.Typ <> jdtArray then
      Exit(nil);

    var LArr := Result.ArrayValue;
    if (LArr = nil) or (LIndex >= LArr.Count) then
      Exit(nil);

    Result := LArr.Items[LIndex];
  end;
end;

/// <summary>점 표기 경로 끝의 항목을 찾는다. 중간이 없거나 객체가 아니면 nil.</summary>
/// <remarks>
///   주의: 호출마다 오는 길이라 경로를 배열로 쪼개지 않는다 — 점이 없으면 경로 문자열이 곧 키이고(할당 없음),
///   있으면 마디만 하나씩 떼어 본다. 마디의 경계는 <c>string.Split(['.'])</c> 과 같다 — 빈 마디도 「이름이 빈 키」로 찾는다.
/// </remarks>
function ResolveItem(AObj: TJsonObject; const APath: string): PJsonDataValue;
begin
  Result := nil;
  if (AObj = nil) or (APath = '') then
    Exit;

  var LLen := Length(APath);
  var LCur := AObj;
  var LStart := 1;
  while True do
  begin
    var LDot := LStart;
    while (LDot <= LLen) and (APath[LDot] <> '.') do
      Inc(LDot);

    if LDot > LLen then
    begin
      // 마지막 마디
      if LStart = 1 then
        Exit(ResolveSegment(LCur, APath));
      Exit(ResolveSegment(LCur, Copy(APath, LStart, LLen - LStart + 1)));
    end;

    // 중간 마디는 객체라야 한다 — 예외를 잡지 않고 형을 먼저 본다(PathObj 참조).
    var LItem := ResolveSegment(LCur, Copy(APath, LStart, LDot - LStart));
    if (LItem = nil) or (LItem.Typ <> jdtObject) then
      Exit;

    LCur := LItem.ObjectValue;
    if LCur = nil then
      Exit;

    LStart := LDot + 1;
  end;
end;

type
  TJsonReadKind = (
    jrkString,
    jrkInt,
    jrkInt64,
    jrkFloat,
    jrkBool
  );

/// 실수를 Trunc 로 정수에 담을 수 있는지 본다. 범위 밖·NaN 이면 Trunc 가 EInvalidOp 를 낸다.
function FitsTrunc(const AValue: Double): Boolean; inline;
begin
  // NaN 은 어느 비교도 거짓이라 여기서 함께 걸러진다.
  Result := (AValue > -9.2E18) and (AValue < 9.2E18);
end;

/// <summary>
///   System.Json 의 형변환 게터(<c>Value</c>·<c>IntValue</c>·<c>LongValue</c>·<c>FloatValue</c>·<c>BoolValue</c>)가 이 항목을
///   <c>EJsonCastException</c>·<c>EConvertError</c> 없이 읽어 내는지 미리 판정한다. 항목이 nil 이면 False.
/// </summary>
/// <remarks>
///   주의: 홑값 헬퍼는 게터의 두 예외를 잡아 기본값으로 바꾸지 않고 형을 먼저 본다. 예외를 잡는 방식이면
///   형이 갈리는 설정을 읽는 쪽에서 정상 경로마다 첫 기회 예외가 나 디버거를 멈춰 세운다(PathObj 와 같은 까닭).
///   판정은 게터의 분기를 그대로 따른다 — 여기서 True 면 게터를 그대로 부르므로 변환 결과는 같고,
///   False 면 게터가 예외를 낼 자리라 기본값을 쓴다. 정수로 읽을 때는 실수가 Int64 범위 안인지도 본다 —
///   「1e300」 을 Trunc 하면 EInvalidOp 다.
/// </remarks>
function CanRead(AItem: PJsonDataValue; AKind: TJsonReadKind): Boolean;
begin
  if AItem = nil then
  begin
    Exit(False);
  end;

  case AItem.Typ of
    jdtArray:
      begin
        Result := False;
      end;
    jdtObject:
      begin
        // null 은 jdtObject(nil) 이다. 게터는 설정이 켜졌을 때만 null 을 ''/0/False 로 바꾸고 아니면 형변환 예외를 낸다.
        Result := JsonSerializationConfig.NullConvertsToValueTypes and AItem.IsNull;
      end;
    jdtFloat:
      begin
        Result := not (AKind in [jrkInt, jrkInt64]) or FitsTrunc(AItem.FloatValue);
      end;
    jdtString:
      begin
        var LFloat: Double;
        case AKind of
          jrkInt:
            begin
              var LInt: Integer;
              var LText := AItem.Value;
              Result := TryStrToInt(LText, LInt) or (JsonTryConvertStrToFloat(LText, LFloat) and FitsTrunc(LFloat));
            end;
          jrkInt64:
            begin
              var LInt64: Int64;
              var LText := AItem.Value;
              Result := TryStrToInt64(LText, LInt64) or (JsonTryConvertStrToFloat(LText, LFloat) and FitsTrunc(LFloat));
            end;
          jrkFloat:
            begin
              Result := JsonTryConvertStrToFloat(AItem.Value, LFloat);
            end;
        else
          Result := True;
        end;
      end;
  else
    Result := True;
  end;
end;

/// 항목을 ISO-8601 날짜로 읽는다. 읽지 못하면 False.
function ReadDate(AItem: PJsonDataValue; out AValue: TDateTime): Boolean;
begin
  Result := False;
  if AItem = nil then
    Exit;

  case AItem.Typ of
    jdtDateTime, jdtUtcDateTime:
      begin
        AValue := AItem.DateTimeValue;
        Result := True;
      end;
    jdtString:
      begin
        // 주의: RTL 은 시간대가 없는 값을 UTC 로 보고 로컬로 옮긴다 — 「04:05」라고 적은 것이 「13:05」로 읽힌다.
        //   시간대가 없으면 적힌 그대로가 로컬 시각이다. 시간대 표기는 시각 부분(T 뒤)에만 온다.
        var LText := AItem.Value;
        var LHasZone := False;
        var LTime := Pos('T', LText);
        if LTime > 0 then
        begin
          for var I := LTime + 1 to Length(LText) do
          begin
            if CharInSet(LText[I], ['Z', 'z', '+', '-']) then
            begin
              LHasZone := True;
              Break;
            end;
          end;
        end;

        Result := TryISO8601ToDate(LText, AValue, not LHasZone);
      end;
  end;
end;

{ ---- 점 표기 경로 ---- }

class function TJsonHelper.PathS(AObj: TJsonObject; const APath: string; const ADefault: string): string;
begin
  var LItem := ResolveItem(AObj, APath);
  if CanRead(LItem, jrkString) then
    Result := LItem.Value
  else
    Result := ADefault;
end;

class function TJsonHelper.PathI(AObj: TJsonObject; const APath: string; ADefault: Integer): Integer;
begin
  var LItem := ResolveItem(AObj, APath);
  if CanRead(LItem, jrkInt) then
    Result := LItem.IntValue
  else
    Result := ADefault;
end;

class function TJsonHelper.PathI64(AObj: TJsonObject; const APath: string; ADefault: Int64): Int64;
begin
  var LItem := ResolveItem(AObj, APath);
  if CanRead(LItem, jrkInt64) then
    Result := LItem.LongValue
  else
    Result := ADefault;
end;

class function TJsonHelper.PathF(AObj: TJsonObject; const APath: string; ADefault: Double): Double;
begin
  var LItem := ResolveItem(AObj, APath);
  if CanRead(LItem, jrkFloat) then
    Result := LItem.FloatValue
  else
    Result := ADefault;
end;

class function TJsonHelper.PathB(AObj: TJsonObject; const APath: string; ADefault: Boolean): Boolean;
begin
  var LItem := ResolveItem(AObj, APath);
  if CanRead(LItem, jrkBool) then
    Result := LItem.BoolValue
  else
    Result := ADefault;
end;

class function TJsonHelper.PathDate(AObj: TJsonObject; const APath: string; ADefault: TDateTime): TDateTime;
begin
  if not ReadDate(ResolveItem(AObj, APath), Result) then
    Result := ADefault;
end;

class function TJsonHelper.PathExists(AObj: TJsonObject; const APath: string): Boolean;
begin
  Result := ResolveItem(AObj, APath) <> nil;
end;

class function TJsonHelper.PathObj(AObj: TJsonObject; const APath: string): TJsonObject;
begin
  Result := nil;
  // 주의: 형을 먼저 본다 — 형변환 예외를 잡아 nil 로 바꾸면 「문자열 또는 배열」처럼 형이 갈리는 값을
  //   읽는 쪽(키맵의 keys)에서 정상 경로마다 첫 기회 예외가 나 디버거를 멈춰 세운다. 결과는 같다 — 객체면 그 객체,
  //   null·없음·다른 형이면 nil.
  var LItem := ResolveItem(AObj, APath);
  if (LItem <> nil) and (LItem.Typ = jdtObject) then
    Result := LItem.ObjectValue;
end;

class function TJsonHelper.PathArr(AObj: TJsonObject; const APath: string): TJsonArray;
begin
  Result := nil;
  // 주의: 형을 먼저 본다 — 까닭은 PathObj 와 같다(키맵의 "keys": "Ctrl+S" 가 기동마다 55번 예외를 냈다).
  var LItem := ResolveItem(AObj, APath);
  if (LItem <> nil) and (LItem.Typ = jdtArray) then
    Result := LItem.ArrayValue;
end;

{ ---- null-safe 단일 키 ---- }

class procedure TJsonHelper.CopyItem(const ASrc: TJsonArray; const AIndex: Integer;
  const ADst: TJsonArray);
begin
  if (ASrc = nil) or (ADst = nil) or (AIndex < 0) or (AIndex >= ASrc.Count) then
  begin
    Exit;
  end;

  case ASrc.Types[AIndex] of
    jdtObject:
      ADst.Add(ASrc.O[AIndex].Clone);
    jdtArray:
      ADst.Add(ASrc.A[AIndex].Clone);
    jdtInt:
      ADst.Add(ASrc.I[AIndex]);
    jdtLong, jdtULong:
      ADst.Add(ASrc.L[AIndex]);
    jdtFloat:
      ADst.Add(ASrc.F[AIndex]);
    jdtBool:
      ADst.Add(ASrc.B[AIndex]);
  else
    ADst.Add(ASrc.S[AIndex]);
  end;
end;

class function TJsonHelper.SafeStr(AObj: TJsonObject; const AKey: string; const ADefault: string): string;
begin
  var LItem := FindValue(AObj, AKey);
  if CanRead(LItem, jrkString) then
    Result := LItem.Value
  else
    Result := ADefault;
end;

class function TJsonHelper.SafeInt(AObj: TJsonObject; const AKey: string; ADefault: Integer): Integer;
begin
  var LItem := FindValue(AObj, AKey);
  if CanRead(LItem, jrkInt) then
    Result := LItem.IntValue
  else
    Result := ADefault;
end;

class function TJsonHelper.SafeInt64(AObj: TJsonObject; const AKey: string; ADefault: Int64): Int64;
begin
  var LItem := FindValue(AObj, AKey);
  if CanRead(LItem, jrkInt64) then
    Result := LItem.LongValue
  else
    Result := ADefault;
end;

class function TJsonHelper.SafeBool(AObj: TJsonObject; const AKey: string; ADefault: Boolean): Boolean;
begin
  var LItem := FindValue(AObj, AKey);
  if CanRead(LItem, jrkBool) then
    Result := LItem.BoolValue
  else
    Result := ADefault;
end;

class function TJsonHelper.SafeFloat(AObj: TJsonObject; const AKey: string; ADefault: Double): Double;
begin
  var LItem := FindValue(AObj, AKey);
  if CanRead(LItem, jrkFloat) then
    Result := LItem.FloatValue
  else
    Result := ADefault;
end;

class function TJsonHelper.SafeDate(AObj: TJsonObject; const AKey: string; ADefault: TDateTime): TDateTime;
begin
  if not ReadDate(FindValue(AObj, AKey), Result) then
    Result := ADefault;
end;

class function TJsonHelper.SafeObj(AObj: TJsonObject; const AKey: string): TJsonObject;
begin
  Result := nil;
  var LItem := FindValue(AObj, AKey);
  if (LItem <> nil) and (LItem.Typ = jdtObject) then
    Result := LItem.ObjectValue;
end;

class function TJsonHelper.SafeArr(AObj: TJsonObject; const AKey: string): TJsonArray;
begin
  Result := nil;
  var LItem := FindValue(AObj, AKey);
  if (LItem <> nil) and (LItem.Typ = jdtArray) then
    Result := LItem.ArrayValue;
end;

class function TJsonHelper.HasValue(AObj: TJsonObject; const AKey: string): Boolean;
begin
  var LItem := FindValue(AObj, AKey);
  Result := (LItem <> nil) and not LItem.IsNull;
end;

{ ---- 열거형 ---- }

/// 열거형 이름에서 소문자 접두어를 뗀다(llWarning → Warning). 전부 소문자면 그대로 둔다.
function StripEnumPrefix(const AName: string): string;
begin
  var LPos := 1;
  while (LPos <= Length(AName)) and (AName[LPos] >= 'a') and (AName[LPos] <= 'z') do
    Inc(LPos);

  if (LPos = 1) or (LPos > Length(AName)) then
    Result := AName
  else
    Result := Copy(AName, LPos, MaxInt);
end;

class function TJsonHelper.EnumName(ATypeInfo: PTypeInfo; AOrdinal: Integer; AStripPrefix: Boolean): string;
begin
  Result := GetEnumName(ATypeInfo, AOrdinal);
  if AStripPrefix then
  begin
    var LBare := StripEnumPrefix(Result);
    // 접두어를 뗐을 때만 첫 글자를 소문자로 — JSON 에서 흔한 꼴(warning)에 맞춘다.
    if Length(LBare) < Length(Result) then
      Result := LowerCase(LBare[1]) + Copy(LBare, 2, MaxInt);
  end;
end;

class function TJsonHelper.EnumOrdinal(ATypeInfo: PTypeInfo; AObj: TJsonObject; const AKey: string;
  ADefault: Integer): Integer;
begin
  Result := ADefault;
  if (ATypeInfo = nil) or (ATypeInfo.Kind <> tkEnumeration) then
    Exit;

  var LItem := FindValue(AObj, AKey);
  if LItem = nil then
    Exit;

  var LData := GetTypeData(ATypeInfo);
  case LItem.Typ of
    jdtInt:
      begin
        var LOrdinal := LItem.IntValue;
        if (LOrdinal >= LData.MinValue) and (LOrdinal <= LData.MaxValue) then
          Result := LOrdinal;
      end;
    jdtString:
      begin
        var LText := LItem.Value;
        if LText = '' then
          Exit;

        var LOrdinal := GetEnumValue(ATypeInfo, LText);
        if (LOrdinal >= LData.MinValue) and (LOrdinal <= LData.MaxValue) then
          Exit(LOrdinal);

        for var I := LData.MinValue to LData.MaxValue do
        begin
          if SameText(StripEnumPrefix(GetEnumName(ATypeInfo, I)), LText) then
            Exit(I);
        end;
      end;
  end;
end;

class function TJsonHelper.SafeEnum<T>(AObj: TJsonObject; const AKey: string; ADefault: T): T;
begin
  Result := ADefault;
  if SizeOf(T) > SizeOf(Integer) then
    Exit;

  var LOrdinal: Integer := 0;
  Move(ADefault, LOrdinal, SizeOf(T));
  LOrdinal := EnumOrdinal(TypeInfo(T), AObj, AKey, LOrdinal);
  Move(LOrdinal, Result, SizeOf(T));
end;

class procedure TJsonHelper.SetEnum<T>(AObj: TJsonObject; const AKey: string; AValue: T; AStripPrefix: Boolean);
begin
  var LInfo: PTypeInfo := TypeInfo(T);
  if (AObj = nil) or (LInfo = nil) or (LInfo.Kind <> tkEnumeration) or (SizeOf(T) > SizeOf(Integer)) then
    Exit;

  var LOrdinal: Integer := 0;
  Move(AValue, LOrdinal, SizeOf(T));
  AObj.S[AKey] := EnumName(LInfo, LOrdinal, AStripPrefix);
end;

{ ---- 배열을 통째로 ---- }

class function TJsonHelper.Strings(AArr: TJsonArray): TArray<string>;
begin
  Result := nil;
  if AArr = nil then
    Exit;

  SetLength(Result, AArr.Count);
  var LCount := 0;
  for var I := 0 to AArr.Count - 1 do
  begin
    var LItem := AArr.Items[I];
    if CanRead(LItem, jrkString) then
    begin
      Result[LCount] := LItem.Value;
      Inc(LCount);
    end;
  end;
  SetLength(Result, LCount);
end;

class function TJsonHelper.Strings(AObj: TJsonObject; const AKey: string): TArray<string>;
begin
  Result := Strings(SafeArr(AObj, AKey));
end;

class function TJsonHelper.Ints(AArr: TJsonArray): TArray<Integer>;
begin
  Result := nil;
  if AArr = nil then
    Exit;

  SetLength(Result, AArr.Count);
  var LCount := 0;
  for var I := 0 to AArr.Count - 1 do
  begin
    var LItem := AArr.Items[I];
    if CanRead(LItem, jrkInt) then
    begin
      Result[LCount] := LItem.IntValue;
      Inc(LCount);
    end;
  end;
  SetLength(Result, LCount);
end;

class function TJsonHelper.Ints(AObj: TJsonObject; const AKey: string): TArray<Integer>;
begin
  Result := Ints(SafeArr(AObj, AKey));
end;

class function TJsonHelper.Objects(AArr: TJsonArray): TArray<TJsonObject>;
begin
  Result := nil;
  if AArr = nil then
    Exit;

  SetLength(Result, AArr.Count);
  var LCount := 0;
  for var I := 0 to AArr.Count - 1 do
  begin
    var LItem := AArr.Items[I];
    if (LItem.Typ = jdtObject) and not LItem.IsNull then
    begin
      Result[LCount] := LItem.ObjectValue;
      Inc(LCount);
    end;
  end;
  SetLength(Result, LCount);
end;

class function TJsonHelper.Objects(AObj: TJsonObject; const AKey: string): TArray<TJsonObject>;
begin
  Result := Objects(SafeArr(AObj, AKey));
end;

{ ---- 짓기 ---- }

/// array of const 의 한 칸이 문자열이면 꺼낸다.
function VarRecToStr(const V: TVarRec; out AText: string): Boolean;
begin
  Result := True;
  case V.VType of
    vtUnicodeString:
      AText := string(V.VUnicodeString);
    vtWideString:
      AText := WideString(V.VWideString);
    vtString:
      AText := string(V.VString^);
    vtAnsiString:
      AText := string(AnsiString(V.VAnsiString));
    vtChar:
      AText := string(V.VChar);
    vtWideChar:
      AText := V.VWideChar;
    vtPChar:
      AText := string(AnsiString(V.VPChar));
    vtPWideChar:
      AText := string(V.VPWideChar);
  else
    Result := False;
  end;
end;

/// array of const 의 한 칸을 배열 끝에 붙인다. 모르는 갈래는 null.
procedure AddVarRec(AArr: TJsonArray; const V: TVarRec);
begin
  var LText: string;
  if VarRecToStr(V, LText) then
  begin
    AArr.Add(LText);
    Exit;
  end;

  case V.VType of
    vtInteger:
      AArr.Add(V.VInteger);
    vtInt64:
      AArr.Add(V.VInt64^);
    vtBoolean:
      AArr.Add(V.VBoolean);
    vtExtended:
      AArr.Add(Double(V.VExtended^));
    vtCurrency:
      AArr.AddCurrency(V.VCurrency^);
    vtObject:
      if TObject(V.VObject) is TJsonObject then
        AArr.Add(TJsonObject(V.VObject))
      else
      if TObject(V.VObject) is TJsonArray then
        AArr.Add(TJsonArray(V.VObject))
      else
        AArr.Add(TJsonObject(nil));
  else
    AArr.Add(TJsonObject(nil));
  end;
end;

class function TJsonHelper.NewArray(const AValues: array of const): TJsonArray;
begin
  Result := TJsonArray.Create;
  try
    for var I := 0 to High(AValues) do
      AddVarRec(Result, AValues[I]);
  except
    Result.Free;
    raise;
  end;
end;

class function TJsonHelper.NewObject(const APairs: array of const): TJsonObject;
begin
  Result := TJsonObject.Create;
  try
    var I := 0;
    while I < High(APairs) do
    begin
      var LKey: string;
      if VarRecToStr(APairs[I], LKey) then
      begin
        var LText: string;
        var LValue := APairs[I + 1];
        if VarRecToStr(LValue, LText) then
          Result.S[LKey] := LText
        else
        begin
          case LValue.VType of
            vtInteger:
              Result.I[LKey] := LValue.VInteger;
            vtInt64:
              Result.L[LKey] := LValue.VInt64^;
            vtBoolean:
              Result.B[LKey] := LValue.VBoolean;
            vtExtended:
              Result.F[LKey] := LValue.VExtended^;
            vtCurrency:
              Result.C[LKey] := LValue.VCurrency^;
            vtObject:
              if TObject(LValue.VObject) is TJsonArray then
                Result.A[LKey] := TJsonArray(LValue.VObject)
              else
              if TObject(LValue.VObject) is TJsonObject then
                Result.O[LKey] := TJsonObject(LValue.VObject)
              else
                Result.O[LKey] := nil;
          else
            Result.O[LKey] := nil;
          end;
        end;
      end;

      Inc(I, 2);
    end;
  except
    Result.Free;
    raise;
  end;
end;

class procedure TJsonHelper.SetDate(AObj: TJsonObject; const AKey: string; AValue: TDateTime);
begin
  if AObj <> nil then
    AObj.S[AKey] := DateToISO8601(AValue, False);
end;

class procedure TJsonHelper.Merge(ADst, ASrc: TJsonObject; ADeep: Boolean);
begin
  if (ADst = nil) or (ASrc = nil) or (ADst = ASrc) then
    Exit;

  for var I := 0 to ASrc.Count - 1 do
  begin
    var LName := ASrc.Names[I];
    var LSrcItem := ASrc.Items[I];
    var LDstItem := FindValue(ADst, LName);

    if ADeep and (LDstItem <> nil) and (LDstItem.Typ = jdtObject) and not LDstItem.IsNull and
      (LSrcItem.Typ = jdtObject) and not LSrcItem.IsNull then
    begin
      Merge(LDstItem.ObjectValue, LSrcItem.ObjectValue, True);
      Continue;
    end;

    if LDstItem = nil then
    begin
      // 자리를 먼저 만든다 — 항목을 더하면 블록이 옮겨질 수 있어 포인터는 그 뒤에 다시 찾는다.
      ADst.O[LName] := nil;
      LDstItem := FindValue(ADst, LName);
    end;

    // Assign 은 객체·배열을 깊게 복사한다 — ASrc 와 ADst 는 서로의 것을 쥐지 않는다.
    LDstItem.Assign(LSrcItem);
  end;
end;

{$ENDREGION}

{$REGION 'TJsonObjectHelper'}
function TJsonObjectHelper.Arr(const AKey: string): TJsonArray;
begin
  Result := TJsonHelper.SafeArr(Self, AKey);
end;

function TJsonObjectHelper.Bool(const AKey: string; ADefault: Boolean): Boolean;
begin
  Result := TJsonHelper.SafeBool(Self, AKey, ADefault);
end;

function TJsonObjectHelper.Date(const AKey: string; ADefault: TDateTime): TDateTime;
begin
  Result := TJsonHelper.SafeDate(Self, AKey, ADefault);
end;

function TJsonObjectHelper.Float(const AKey: string; ADefault: Double): Double;
begin
  Result := TJsonHelper.SafeFloat(Self, AKey, ADefault);
end;

function TJsonObjectHelper.Has(const AKey: string): Boolean;
begin
  Result := TJsonHelper.HasValue(Self, AKey);
end;

function TJsonObjectHelper.Int(const AKey: string; ADefault: Integer): Integer;
begin
  Result := TJsonHelper.SafeInt(Self, AKey, ADefault);
end;

function TJsonObjectHelper.Ints(const AKey: string): TArray<Integer>;
begin
  Result := TJsonHelper.Ints(Self, AKey);
end;

function TJsonObjectHelper.Long(const AKey: string; ADefault: Int64): Int64;
begin
  Result := TJsonHelper.SafeInt64(Self, AKey, ADefault);
end;

function TJsonObjectHelper.Obj(const AKey: string): TJsonObject;
begin
  Result := TJsonHelper.SafeObj(Self, AKey);
end;

function TJsonObjectHelper.Objects(const AKey: string): TArray<TJsonObject>;
begin
  Result := TJsonHelper.Objects(Self, AKey);
end;

function TJsonObjectHelper.PathArr(const APath: string): TJsonArray;
begin
  Result := TJsonHelper.PathArr(Self, APath);
end;

function TJsonObjectHelper.PathBool(const APath: string; ADefault: Boolean): Boolean;
begin
  Result := TJsonHelper.PathB(Self, APath, ADefault);
end;

function TJsonObjectHelper.PathFloat(const APath: string; ADefault: Double): Double;
begin
  Result := TJsonHelper.PathF(Self, APath, ADefault);
end;

function TJsonObjectHelper.PathHas(const APath: string): Boolean;
begin
  Result := TJsonHelper.PathExists(Self, APath);
end;

function TJsonObjectHelper.PathInt(const APath: string; ADefault: Integer): Integer;
begin
  Result := TJsonHelper.PathI(Self, APath, ADefault);
end;

function TJsonObjectHelper.PathObj(const APath: string): TJsonObject;
begin
  Result := TJsonHelper.PathObj(Self, APath);
end;

function TJsonObjectHelper.PathStr(const APath: string; const ADefault: string): string;
begin
  Result := TJsonHelper.PathS(Self, APath, ADefault);
end;

function TJsonObjectHelper.Str(const AKey: string; const ADefault: string): string;
begin
  Result := TJsonHelper.SafeStr(Self, AKey, ADefault);
end;

function TJsonObjectHelper.Strings(const AKey: string): TArray<string>;
begin
  Result := TJsonHelper.Strings(Self, AKey);
end;
{$ENDREGION}

{$REGION 'TJsonArrayHelper'}
function TJsonArrayHelper.Ints: TArray<Integer>;
begin
  Result := TJsonHelper.Ints(Self);
end;

function TJsonArrayHelper.Objects: TArray<TJsonObject>;
begin
  Result := TJsonHelper.Objects(Self);
end;

function TJsonArrayHelper.Strings: TArray<string>;
begin
  Result := TJsonHelper.Strings(Self);
end;
{$ENDREGION}

end.
