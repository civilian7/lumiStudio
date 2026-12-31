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
  /// <summary>Exception raised when there is no value for a name looked up.</summary>
  EValueNotFound = class(Exception);
  /// <summary>Exception raised when there is no group for a name looked up.</summary>
  EGroupNotFound = class(Exception);

  /// <summary>Interface that stores values under case-insensitive names and reads them by type.</summary>
  /// <remarks>Warning: overwriting a name that holds an object through the type-specific setters and properties does
  /// not free the existing object.</remarks>
  IValue = interface
    ['{BF5BB787-6517-4FD7-B11B-8C5E6FF8ED5D}']
    {$REGION 'Getter/Setter'}
    /// <summary>Returns the Boolean value of the given name, raising EValueNotFound if there is no item.</summary>
    function  GetBoolean(const AName: string): Boolean;
    /// <summary>Returns the number of items stored by name.</summary>
    function  GetCount: Integer;
    /// <summary>Returns the fixed-point value of the given name, raising EValueNotFound if there is no item.</summary>
    function  GetCurrency(const AName: string): Currency;
    /// <summary>Returns the date and time of the given name, raising EValueNotFound if there is no item.</summary>
    function  GetDateTime(const AName: string): TDateTime;
    /// <summary>Returns the floating-point value of the given name, raising EValueNotFound if there is no item.</summary>
    function  GetExtended(const AName: string): Extended;
    /// <summary>Returns the signed 64-bit integer of the given name, raising EValueNotFound if there is no
/// item.</summary>
    function  GetInt64(const AName: string): Int64;
    /// <summary>Returns the 32-bit integer of the given name, raising EValueNotFound if there is no item.</summary>
    function  GetInteger(const AName: string): Integer;
    /// <summary>Returns the object reference of the given name, raising EValueNotFound if there is no item.</summary>
    function  GetObject(const AName: string): TObject;
    /// <summary>Returns the string of the given name, raising EValueNotFound if there is no item.</summary>
    function  GetString(const AName: string): string;
    /// <summary>Returns the unsigned 64-bit integer of the given name, raising EValueNotFound if there is no
/// item.</summary>
    function  GetUInt64(const AName: string): UInt64;
    /// <summary>Adds or overwrites a Boolean value under the given name.</summary>
    procedure SetBoolean(const AName: string; const Value: Boolean);
    /// <summary>Adds or overwrites a fixed-point value under the given name.</summary>
    procedure SetCurrency(const AName: string; const Value: Currency);
    /// <summary>Adds or overwrites a date and time under the given name.</summary>
    procedure SetDateTime(const AName: string; const Value: TDateTime);
    /// <summary>Adds or overwrites a floating-point value under the given name.</summary>
    procedure SetExtended(const AName: string; const Value: Extended);
    /// <summary>Adds or overwrites a signed 64-bit integer under the given name.</summary>
    procedure SetInt64(const AName: string; const Value: Int64);
    /// <summary>Adds or overwrites a 32-bit integer under the given name.</summary>
    procedure SetInteger(const AName: string; const Value: Integer);
    /// <summary>Adds or overwrites an object reference under the given name.</summary>
    procedure SetObject(const AName: string; const Value: TObject);
    /// <summary>Adds or overwrites a string under the given name.</summary>
    procedure SetString(const AName, Value: string);
    /// <summary>Adds or overwrites an unsigned 64-bit integer under the given name.</summary>
    procedure SetUInt64(const AName: string; const Value: UInt64);
    {$ENDREGION}

    /// <summary>Adds or overwrites a TValue under the given name, and frees the replaced object if no other item
/// references it.</summary>
    /// <remarks>Warning: writing a different value under a name that differs from an existing item only in case may
    /// treat the existing item as a separate reference and not free the replaced object.</remarks>
    procedure Add(const AName: string; AValue: TValue);
    /// <summary>Clears all items, calling the given callbacks before and after.</summary>
    /// <remarks>Warning: objects stored in the items are not freed.</remarks>
    procedure Clear(ABefore: TProc = nil; AAfter: TProc = nil);
    /// <summary>Checks, case-insensitively, whether an item of the given name exists.</summary>
    function  Exists(const AName: string): Boolean;
    /// <summary>Returns True if the item of the given name is of object type, False if there is no item.</summary>
    function  IsObject(const AName: string): Boolean;
    /// <summary>Removes the item of the given name, and does nothing if there is no item.</summary>
    /// <remarks>Warning: an object stored in the removed item is not freed.</remarks>
    procedure Remove(const AName: string);
    /// <summary>Converts the values to a new JSON object, keeping the case of the name used in the last store.</summary>
    /// <remarks>Warning: types other than integer, enumeration, floating point and string are omitted. The caller frees
    /// the returned JSON object.</remarks>
    function  ToJSON: TJsonObject;
    /// <summary>Makes name=value pairs from the upper-case names and the string representation of the values, appends a
/// semicolon after each pair and returns them.</summary>
    function  ToString: string;

    /// <summary>Number of items stored by name.</summary>
    property Count: Integer read GetCount;
    /// <summary>Reads or writes the Boolean value of the given name.</summary>
    property B[const AName: string]: Boolean read GetBoolean write SetBoolean;
    /// <summary>Reads or writes the fixed-point value of the given name.</summary>
    property C[const AName: string]: Currency read GetCurrency write SetCurrency;
    /// <summary>Reads or writes the date and time of the given name.</summary>
    property D[const AName: string]: TDateTime read GetDateTime write SetDateTime;
    /// <summary>Reads or writes the floating-point value of the given name.</summary>
    property E[const AName: string]: Extended read GetExtended write SetExtended;
    /// <summary>Reads or writes the 32-bit integer of the given name.</summary>
    property I[const AName: string]: Integer read GetInteger write SetInteger;
    /// <summary>Reads or writes the signed 64-bit integer of the given name.</summary>
    property L[const AName: string]: Int64 read GetInt64 write SetInt64;
    /// <summary>Reads or writes the object reference of the given name.</summary>
    property O[const AName: string]: TObject read GetObject write SetObject;
    /// <summary>Reads or writes the string of the given name.</summary>
    property S[const AName: string]: string read GetString write SetString;
    /// <summary>Reads or writes the unsigned 64-bit integer of the given name.</summary>
    property U[const AName: string]: UInt64 read GetUInt64 write SetUInt64;
  end;

  /// <summary>Stores values under case-insensitive names, and frees the stored objects when destroyed.</summary>
  /// <remarks>Warning: overwriting a name that holds an object through the type-specific setters and properties does
  /// not free the existing object.</remarks>
  TValueObject = class(TInterfacedObject, IValue)
  strict private
    FItems: IMap<string, TValue>;
    /// <summary>
    ///   Upper-case key → the original name last written. Lookup ignores case (FItems), but when exporting to JSON the
    ///   original name is preserved: exported in upper case ({"ID":…}), the JSON side (case-sensitive) does not find
    ///   the key.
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

    /// <summary>Creates an empty TValue and returns it as a reference-counted IValue.</summary>
    class function New: IValue; static;

    /// <summary>Adds or overwrites a TValue under the given name, and frees the replaced object if no other item
/// references it.</summary>
    /// <remarks>Warning: writing a different value under a name that differs from an existing item only in case may
    /// treat the existing item as a separate reference and not free the replaced object.</remarks>
    procedure Add(const AName: string; AValue: TValue);
    /// <summary>Clears all items, calling the given callbacks before and after.</summary>
    /// <remarks>Warning: objects stored in the items are not freed.</remarks>
    procedure Clear(ABefore: TProc = nil; AAfter: TProc = nil);
    /// <summary>Checks, case-insensitively, whether an item of the given name exists.</summary>
    function  Exists(const AName: string): Boolean;
    /// <summary>Returns True if the item of the given name is of object type, False if there is no item.</summary>
    function  IsObject(const AName: string): Boolean;
    /// <summary>Removes the item of the given name, and does nothing if there is no item.</summary>
    /// <remarks>Warning: an object stored in the removed item is not freed.</remarks>
    procedure Remove(const AName: string);
    /// <summary>Converts the values to a new JSON object, keeping the case of the name used in the last store.</summary>
    /// <remarks>Warning: types other than integer, enumeration, floating point and string are omitted. The caller frees
    /// the returned JSON object.</remarks>
    function  ToJSON: TJsonObject;
    /// <summary>Makes name=value pairs from the upper-case names and the string representation of the values, appends a
/// semicolon after each pair and returns them.</summary>
    function  ToString: string; override;

    /// <summary>Number of items stored by name.</summary>
    property Count: Integer read GetCount;

    // Data Access Properties
    /// <summary>Reads or writes the Boolean value of the given name.</summary>
    property B[const AName: string]: Boolean read GetBoolean write SetBoolean;
    /// <summary>Reads or writes the fixed-point value of the given name.</summary>
    property C[const AName: string]: Currency read GetCurrency write SetCurrency;
    /// <summary>Reads or writes the date and time of the given name.</summary>
    property D[const AName: string]: TDateTime read GetDateTime write SetDateTime;
    /// <summary>Reads or writes the floating-point value of the given name.</summary>
    property E[const AName: string]: Extended read GetExtended write SetExtended;
    /// <summary>Reads or writes the 32-bit integer of the given name.</summary>
    property I[const AName: string]: Integer read GetInteger write SetInteger;
    /// <summary>Reads or writes the signed 64-bit integer of the given name.</summary>
    property L[const AName: string]: Int64 read GetInt64 write SetInt64;
    /// <summary>Reads or writes the object reference of the given name.</summary>
    property O[const AName: string]: TObject read GetObject write SetObject;
    /// <summary>Reads or writes the string of the given name.</summary>
    property S[const AName: string]: string read GetString write SetString;
    /// <summary>Reads or writes the unsigned 64-bit integer of the given name.</summary>
    property U[const AName: string]: UInt64 read GetUInt64 write SetUInt64;
  end;

  /// <summary>
  ///   Subclass used only for the TValueObject owned by the TValues dictionary (doOwnsValues).
  ///   TValueObject is a TInterfacedObject (reference counted), so if the owning dictionary frees a value while someone
  ///   references it through the IValue interface, a premature or double free happens. This subclass neutralizes
  ///   _AddRef/_Release (-1) to make the dictionary the sole owner.
  ///   (Where independent interface lifetime management is needed, TValueObject is still used as it is.)
  ///   IValue must be listed again (re-list) so that the new interface method table binds to this class's
  ///   _AddRef/_Release.
  /// </summary>
  TOwnedValue = class(TValueObject, IValue)
  protected
    function _AddRef: Integer; {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF};
    function _Release: Integer; {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF};
  end;

  /// <summary>Interface that manages sets of values under case-insensitive group names.</summary>
  /// <remarks>Warning: overwriting an item that holds an object through the group's type-specific properties or
  /// setters does not free the existing object.</remarks>
  IValues = interface
    ['{71F2456C-5B8F-43CF-B200-2D21D5883368}']
    {$REGION 'Getter/Setter'}
    /// <summary>Reads the Boolean value of the name in the given group.</summary>
    function  GetBoolean(const AGroupName, AValueName: string): Boolean;
    /// <summary>Returns the number of registered groups.</summary>
    function  GetCount: Integer;
    /// <summary>Reads the date and time of the name in the given group.</summary>
    function  GetDateTime(const AGroupName, AValueName: string): TDateTime;
    /// <summary>Reads the floating-point value of the name in the given group.</summary>
    function  GetExtended(const AGroupName, AValueName: string): Extended;
    /// <summary>Returns by name the group owned by the store, raising EGroupNotFound if there is no group.</summary>
    function  GetGroup(const AName: string): TValueObject;
    /// <summary>Reads the signed 64-bit integer of the name in the given group.</summary>
    function  GetInt64(const AGroupName, AValueName: string): Int64;
    /// <summary>Reads the 32-bit integer of the name in the given group.</summary>
    function  GetInteger(const AGroupName, AValueName: string): Integer;
    /// <summary>Reads the object reference of the name in the given group.</summary>
    function  GetObject(const AGroupName, AValueName: string): TObject;
    /// <summary>Returns an array of the group names stored in upper case.</summary>
    function  GetGroupNames: TArray<string>;
    /// <summary>Reads the string of the name in the given group.</summary>
    function  GetString(const AGroupName, AValueName: string): string;
    /// <summary>Adds or overwrites a Boolean value under the given name of an already registered group.</summary>
    procedure SetBoolean(const AGroupName, AValueName: string; const Value: Boolean);
    /// <summary>Adds or overwrites a date and time under the given name of an already registered group.</summary>
    procedure SetDateTime(const AGroupName, AValueName: string; const Value: TDateTime);
    /// <summary>Adds or overwrites a floating-point value under the given name of an already registered group.</summary>
    procedure SetExtended(const AGroupName, AValueName: string; const Value: Extended);
    /// <summary>Adds or overwrites a signed 64-bit integer under the given name of an already registered group.</summary>
    procedure SetInt64(const AGroupName, AValueName: string; const Value: Int64);
    /// <summary>Adds or overwrites a 32-bit integer under the given name of an already registered group.</summary>
    procedure SetInteger(const AGroupName, AValueName: string; const Value: Integer);
    /// <summary>Adds or overwrites an object reference under the given name of an already registered group.</summary>
    procedure SetObject(const AGroupName, AValueName: string; const Value: TObject);
    /// <summary>Adds or overwrites a string under the given name of an already registered group.</summary>
    procedure SetString(const AGroupName, AValueName, Value: string);
    {$ENDREGION}

    /// <summary>Registers a new empty group under the given name and returns the group owned by the store.</summary>
    /// <remarks>Warning: if a group of the same name exists, it is freed and replaced with the new one.</remarks>
    function  Add(const AName: string): TValueObject;
    /// <summary>Removes and frees all registered groups.</summary>
    procedure Clear;
    /// <summary>Checks, case-insensitively, whether a group of the given name exists.</summary>
    function  Exists(const AName: string): Boolean;
    /// <summary>Removes and frees the group of the given name, and does nothing if there is no such group.</summary>
    procedure Remove(const AName: string);

    /// <summary>Number of registered groups.</summary>
    property Count: Integer read GetCount;
    /// <summary>Returns by name the group owned by the store, raising EGroupNotFound if there is no group.</summary>
    property Group[const AGroupName: string]: TValueObject read GetGroup;
    /// <summary>Array of the group names stored in upper case.</summary>
    property GroupNames: TArray<string> read GetGroupNames;

    /// <summary>Reads or writes the Boolean value of the name in the given group.</summary>
    property B[const AGroupName, AValueName: string]: Boolean read GetBoolean write SetBoolean;
    /// <summary>Reads or writes the date and time of the name in the given group.</summary>
    property D[const AGroupName, AValueName: string]: TDateTime read GetDateTime write SetDateTime;
    /// <summary>Reads or writes the floating-point value of the name in the given group.</summary>
    property E[const AGroupName, AValueName: string]: Extended read GetExtended write SetExtended;
    /// <summary>Reads or writes the 32-bit integer of the name in the given group.</summary>
    property I[const AGroupName, AValueName: string]: Integer read GetInteger write SetInteger;
    /// <summary>Reads or writes the signed 64-bit integer of the name in the given group.</summary>
    property L[const AGroupName, AValueName: string]: Int64 read GetInt64 write SetInt64;
    /// <summary>Reads or writes the object reference of the name in the given group.</summary>
    property O[const AGroupName, AValueName: string]: TObject read GetObject write SetObject;
    /// <summary>Reads or writes the string of the name in the given group.</summary>
    property S[const AGroupName, AValueName: string]: string read GetString write SetString;
  end;

  /// <summary>Owns sets of values by name and accesses values by group and item name.</summary>
  /// <remarks>Warning: overwriting an item that holds an object through the group's type-specific properties or
  /// setters does not free the existing object.</remarks>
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

    /// <summary>Registers a new empty group under the given name and returns the group owned by the store.</summary>
    /// <remarks>Warning: if a group of the same name exists, it is freed and replaced with the new one.</remarks>
    function  Add(const AName: string): TValueObject;
    /// <summary>Removes and frees all registered groups.</summary>
    procedure Clear;
    /// <summary>Checks, case-insensitively, whether a group of the given name exists.</summary>
    function  Exists(const AName: string): Boolean;
    /// <summary>Removes and frees the group of the given name, and does nothing if there is no such group.</summary>
    procedure Remove(const AName: string);

    /// <summary>Number of registered groups.</summary>
    property Count: Integer read GetCount;
    /// <summary>Returns by name the group owned by the store, raising EGroupNotFound if there is no group.</summary>
    property Group[const AGroupName: string]: TValueObject read GetGroup;
    /// <summary>Array of the group names stored in upper case.</summary>
    property GroupNames: TArray<string> read GetGroupNames;

    /// <summary>Reads or writes the Boolean value of the name in the given group.</summary>
    property B[const AGroupName, AValueName: string]: Boolean read GetBoolean write SetBoolean;
    /// <summary>Reads or writes the date and time of the name in the given group.</summary>
    property D[const AGroupName, AValueName: string]: TDateTime read GetDateTime write SetDateTime;
    /// <summary>Reads or writes the floating-point value of the name in the given group.</summary>
    property E[const AGroupName, AValueName: string]: Extended read GetExtended write SetExtended;
    /// <summary>Reads or writes the 32-bit integer of the name in the given group.</summary>
    property I[const AGroupName, AValueName: string]: Integer read GetInteger write SetInteger;
    /// <summary>Reads or writes the signed 64-bit integer of the name in the given group.</summary>
    property L[const AGroupName, AValueName: string]: Int64 read GetInt64 write SetInt64;
    /// <summary>Reads or writes the object reference of the name in the given group.</summary>
    property O[const AGroupName, AValueName: string]: TObject read GetObject write SetObject;
    /// <summary>Reads or writes the string of the name in the given group.</summary>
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
