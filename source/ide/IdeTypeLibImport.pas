/// <summary>
///   Component > Import Component (Delphi's Import a Type Library): a COM type library (a .tlb, or the .dll, .ocx or
///   .exe it is in) as a Pascal unit - its interfaces (safecall for the Automation ones), dispinterfaces, enumerations,
///   records, aliases and the creators of its classes (CoX.Create). The type libraries Windows has registered, for the
///   dialog's list.
/// </summary>
/// <remarks>
///   An ActiveX control (a class flagged control) also gets a class of Vcl.OleControl's TOleControl (TX): its default
///   interface as DefaultInterface and the events of its default source interface as On... properties. The
///   control's window is a child window the host puts over the control's place (see Vcl.OleControl). A class's
///   interfaces are also reached through CoX.Create.
///   A type of another library: an interface as IUnknown or IDispatch (an inherited one's methods written into the
///   interface, so its table stays right), an enumeration as TOleEnum.
/// </remarks>
unit IdeTypeLibImport;

interface

{$REGION 'uses'}
uses
  System.SysUtils;
{$ENDREGION}

type
  /// <summary>A type library Windows has registered (HKEY_CLASSES_ROOT\TypeLib).</summary>
  TTypeLibEntry = record
    Name: string;
    Version: string;
    Path: string;
  end;

  /// <summary>A type library that would not load, or whose unit could not be made.</summary>
  ETypeLibImport = class(Exception);

/// <summary>The registered type libraries with a 64-bit file that exists, by name.</summary>
function RegisteredTypeLibraries: TArray<TTypeLibEntry>;

/// <summary>The unit of the type library in APath: its source and its name (the library's name and _TLB).</summary>
function ImportTypeLibrary(const APath: string; out AUnitName: string): string;

implementation

{$REGION 'uses'}
uses
  System.Classes,
  System.Generics.Collections,
  System.Generics.Defaults,
  System.Math,
  System.Variants,
  System.Win.Registry,
  Winapi.Windows,
  Winapi.ActiveX;
{$ENDREGION}

const
  ReservedWords: array[0..109] of string = ('and', 'array', 'as', 'asm', 'begin', 'case', 'class', 'const',
    'constructor', 'destructor', 'dispinterface', 'div', 'do', 'downto', 'else', 'end', 'except', 'exports', 'file',
    'finalization', 'finally', 'for', 'function', 'goto', 'if', 'implementation', 'in', 'inherited', 'initialization',
    'inline', 'interface', 'is', 'label', 'library', 'mod', 'nil', 'not', 'object', 'of', 'or', 'out', 'packed',
    'procedure', 'program', 'property', 'raise', 'record', 'repeat', 'resourcestring', 'set', 'shl', 'shr', 'string',
    'then', 'threadvar', 'to', 'try', 'type', 'unit', 'until', 'uses', 'var', 'while', 'with', 'xor', 'result', 'self',
    'operator', 'absolute', 'specialize', 'generic', 'dispid', 'readonly', 'writeonly',
    { the platform compiler's own }
    'lock', 'trylock', 'defer', 'match', 'yield', 'autofree', 'cppclass',
    { the language's types: a type or member of that name would hide them }
    'byte', 'word', 'integer', 'cardinal', 'int64', 'uint64', 'single', 'double', 'currency', 'boolean', 'char',
    'shortint', 'smallint', 'longint', 'longword', 'pointer', 'widestring', 'olevariant', 'variant', 'tdatetime',
    'hresult', 'wordbool', 'tguid', 'decimal',
    { the units the imported one uses: a name of theirs would hide them }
    'system', 'winapi', 'windows', 'activex', 'comobj');

  { IUnknown's and IDispatch's methods: a dispatch type's list repeats them }
  BaseMethods: array[0..6] of string = ('QueryInterface', 'AddRef', 'Release', 'GetTypeInfoCount', 'GetTypeInfo',
    'GetIDsOfNames', 'Invoke');

{$REGION 'registered libraries'}

function RegisteredTypeLibraries: TArray<TTypeLibEntry>;
begin
  Result := nil;
  var Registry := TRegistry.Create(KEY_READ);
  try
    Registry.RootKey := HKEY_CLASSES_ROOT;
    if not Registry.OpenKeyReadOnly('TypeLib') then
      Exit;
    var Guids := TStringList.Create;
    try
      Registry.GetKeyNames(Guids);
      Registry.CloseKey;
      for var Guid in Guids do
      begin
        if not Registry.OpenKeyReadOnly('TypeLib\' + Guid) then
          Continue;
        var Versions := TStringList.Create;
        try
          Registry.GetKeyNames(Versions);
          Registry.CloseKey;
          for var Version in Versions do
          begin
            if not Registry.OpenKeyReadOnly('TypeLib\' + Guid + '\' + Version) then
              Continue;
            var Name := Registry.ReadString('');
            var Locales := TStringList.Create;
            try
              Registry.GetKeyNames(Locales);
              Registry.CloseKey;
              for var Locale in Locales do
              begin
                if not Registry.OpenKeyReadOnly('TypeLib\' + Guid + '\' + Version + '\' + Locale + '\win64') then
                  Continue;
                var Path := Registry.ReadString('');
                Registry.CloseKey;
                { REG_SZ paths with variables (%SystemRoot%), quoted ones }
                Path := Path.Trim.DeQuotedString('"');
                var Expanded: array[0..MAX_PATH] of WideChar;
                if ExpandEnvironmentStringsW(PWideChar(Path), @Expanded[0], Length(Expanded)) > 0 then
                  Path := Expanded;
                if (Path = '') or not FileExists(Path) then
                  Continue;
                var Entry := Default(TTypeLibEntry);
                Entry.Name := if Name <> '' then Name else ExtractFileName(Path);
                Entry.Version := Version;
                Entry.Path := Path;
                Result := Result + [Entry];
                Break;
              end;
            finally
              Locales.Free;
            end;
          end;
        finally
          Versions.Free;
        end;
      end;
    finally
      Guids.Free;
    end;
  finally
    Registry.Free;
  end;
  TArray.Sort<TTypeLibEntry>(Result, TComparer<TTypeLibEntry>.Construct(
    function(const A, B: TTypeLibEntry): Integer
    begin
      Result := CompareText(A.Name, B.Name);
      if Result = 0 then
        Result := CompareText(A.Version, B.Version);
    end));
end;

{$ENDREGION}

{$REGION 'importer'}

type
  { a type's Pascal name and what it is: Pointers the levels of pointer left (an interface's own one taken off),
    IsInterface, IsManaged (passed as const) }
  TResolved = record
    Name: string;
    Pointers: Integer;
    IsInterface: Boolean;
    IsManaged: Boolean;
  end;

  TImporter = class
  private
    FLib: ITypeLib;
    FLibGuid: TGUID;
    FLibName: string;
    FPath: string;
    FMajor, FMinor: Word;
    FNames: TDictionary<string, Boolean>;  // the unit's type names, lower case: a parameter by one of them is renamed
    FGuids: TStringBuilder;
    FConsts: TStringBuilder;
    FForwards: TStringBuilder;
    FEnums: TStringBuilder;
    FRecords: TStringBuilder;
    FInterfaces: TStringBuilder;
    FLateAliases: TStringBuilder;
    FCoClasses: TStringBuilder;
    FCoBodies: TStringBuilder;
    FControls: TStringBuilder;   // the control classes (a class of TOleControl each), after the creators
    FControlBodies: TStringBuilder;
    FControlNames: TArray<string>;
    FEmitted: TDictionary<string, Boolean>;
    FVisiting: TDictionary<string, Boolean>;
    FAutomatable: TDictionary<string, Boolean>;
    FTypeNames: TDictionary<string, Boolean>;  // the library's own type names, lower case
    FConstNames: TDictionary<string, Boolean>;  // the constants written, lower case: a name in two enumerations once
    FIntfAliases: TStringBuilder;  // this library's enumerations and aliases IDispatch can pass, lower case
    function Doc(const AInfo: ITypeInfo; AMemberId: Integer): string;
    function SafeName(const AName: string): string;
    function IsOwn(const AInfo: ITypeInfo): Boolean;
    function KindOf(const AInfo: ITypeInfo): Integer;
    function FlagsOf(const AInfo: ITypeInfo): Word;
    function GuidOf(const AInfo: ITypeInfo): TGUID;
    function Resolve(const AInfo: ITypeInfo; const ADesc: TYPEDESC): TResolved;
    function UserTypeName(const AInfo: ITypeInfo; AHref: Cardinal; out AIsInterface: Boolean; out AIsManaged: Boolean): string;
    function TypeText(const AResolved: TResolved): string;
    { a parameter's or result's type: TypeText, a pointer or an array (C's, by address) as Pointer }
    function ParamTypeText(const AResolved: TResolved): string;
    { a dispinterface's type: TypeText when IDispatch can pass it, else OleVariant }
    function DispTypeText(const AResolved: TResolved): string;
    function DefaultInterface(const AInfo: ITypeInfo; out AIsDispatch: Boolean): string;
    procedure AddEnum(const AInfo: ITypeInfo);
    procedure AddConstants(const AInfo: ITypeInfo);
    procedure AddRecord(const AInfo: ITypeInfo);
    procedure AddAlias(const AInfo: ITypeInfo);
    procedure AddInterface(const AInfo: ITypeInfo; const AName: string);
    procedure AddDispInterface(const AInfo: ITypeInfo; const AName: string);
    procedure AddCoClass(const AInfo: ITypeInfo);
    { an ActiveX control's class: TOleControl's, its default interface and its events typed }
    procedure AddControl(const AInfo: ITypeInfo; const AName, ADefault: string; AIsDispatch: Boolean);
    procedure WriteMethods(const AInfo: ITypeInfo; ASafecall: Boolean; AOut: TStringBuilder; AMembers: TStrings);
    function ParamsText(const AInfo: ITypeInfo; const AFunc: FUNCDESC; const ANames: TArray<string>;
      ASafecall, ADispatch: Boolean; AMembers: TStrings; out AResult: string; out AIndexParams: string): string;
    procedure Emit(const ATypeInfo: ITypeInfo);
    { a record or alias of this library ADesc holds by value (through arrays): written before the one being written }
    procedure EmitBefore(const AInfo: ITypeInfo; const ADesc: TYPEDESC);
  public
    constructor Create(const APath: string);
    destructor Destroy; override;
    function UnitText(out AUnitName: string): string;
  end;

function TakeBStr(var AValue: BSTR): string;
begin
  Result := string(WideString(PWideChar(AValue)));
  if AValue <> nil then
    SysFreeString(AValue);
  AValue := nil;
end;

function GuidText(const AGuid: TGUID): string;
begin
  Result := GUIDToString(AGuid);
end;

constructor TImporter.Create(const APath: string);
begin
  inherited Create;
  FPath := APath;
  var Lib: ITypeLib;
  var Status := LoadTypeLibEx(PWideChar(APath), REGKIND_NONE, Lib);
  if Failed(Status) or (Lib = nil) then
    raise ETypeLibImport.CreateFmt('%s: %s', [APath, SysErrorMessage(Cardinal(Status))]);
  FLib := Lib;
  var Attr: PTLIBATTR := nil;
  if Succeeded(FLib.GetLibAttr(@Attr)) and (Attr <> nil) then
  begin
    FLibGuid := Attr^.guid;
    FMajor := Attr^.wMajorVerNum;
    FMinor := Attr^.wMinorVerNum;
    FLib.ReleaseTLibAttr(Attr^);
  end;
  var Name: BSTR := nil;
  FLib.GetDocumentation(-1, @Name, nil, nil, nil);
  FLibName := TakeBStr(Name);
  if FLibName = '' then
    FLibName := ChangeFileExt(ExtractFileName(APath), '');
  FNames := TDictionary<string, Boolean>.Create;
  FEmitted := TDictionary<string, Boolean>.Create;
  FVisiting := TDictionary<string, Boolean>.Create;
  FAutomatable := TDictionary<string, Boolean>.Create;
  FTypeNames := TDictionary<string, Boolean>.Create;
  FConstNames := TDictionary<string, Boolean>.Create;
  FIntfAliases := TStringBuilder.Create;
  FGuids := TStringBuilder.Create;
  FConsts := TStringBuilder.Create;
  FForwards := TStringBuilder.Create;
  FEnums := TStringBuilder.Create;
  FRecords := TStringBuilder.Create;
  FInterfaces := TStringBuilder.Create;
  FLateAliases := TStringBuilder.Create;
  FControls := TStringBuilder.Create;
  FControlBodies := TStringBuilder.Create;
  FCoClasses := TStringBuilder.Create;
  FCoBodies := TStringBuilder.Create;
end;

destructor TImporter.Destroy;
begin
  FNames.Free;
  FEmitted.Free;
  FVisiting.Free;
  FAutomatable.Free;
  FTypeNames.Free;
  FConstNames.Free;
  FIntfAliases.Free;
  FGuids.Free;
  FConsts.Free;
  FForwards.Free;
  FEnums.Free;
  FRecords.Free;
  FInterfaces.Free;
  FLateAliases.Free;
  FCoClasses.Free;
  FControls.Free;
  FControlBodies.Free;
  FCoBodies.Free;
  inherited;
end;

function TImporter.Doc(const AInfo: ITypeInfo; AMemberId: Integer): string;
begin
  var Name: BSTR := nil;
  AInfo.GetDocumentation(AMemberId, @Name, nil, nil, nil);
  Result := TakeBStr(Name);
end;

function TImporter.SafeName(const AName: string): string;
begin
  Result := AName;
  if Result = '' then
    Exit('Unnamed');
  for var Word in ReservedWords do
    if SameText(Result, Word) then
      Exit(Result + '_');
end;

function TImporter.IsOwn(const AInfo: ITypeInfo): Boolean;
begin
  var Lib: ITypeLib := nil;
  var Index: Cardinal := 0;
  Result := False;
  if Failed(AInfo.GetContainingTypeLib(Lib, Index)) or (Lib = nil) then
    Exit;
  var Attr: PTLIBATTR := nil;
  if Succeeded(Lib.GetLibAttr(@Attr)) and (Attr <> nil) then
  begin
    Result := IsEqualGUID(Attr^.guid, FLibGuid);
    Lib.ReleaseTLibAttr(Attr^);
  end;
end;

function TImporter.KindOf(const AInfo: ITypeInfo): Integer;
begin
  Result := -1;
  var Attr: PTYPEATTR := nil;
  if Succeeded(AInfo.GetTypeAttr(@Attr)) and (Attr <> nil) then
  begin
    Result := Attr^.typekind;
    AInfo.ReleaseTypeAttr(Attr^);
  end;
end;

function TImporter.FlagsOf(const AInfo: ITypeInfo): Word;
begin
  Result := 0;
  var Attr: PTYPEATTR := nil;
  if Succeeded(AInfo.GetTypeAttr(@Attr)) and (Attr <> nil) then
  begin
    Result := Attr^.wTypeFlags;
    AInfo.ReleaseTypeAttr(Attr^);
  end;
end;

function TImporter.GuidOf(const AInfo: ITypeInfo): TGUID;
begin
  Result := Default(TGUID);
  var Attr: PTYPEATTR := nil;
  if Succeeded(AInfo.GetTypeAttr(@Attr)) and (Attr <> nil) then
  begin
    Result := Attr^.guid;
    AInfo.ReleaseTypeAttr(Attr^);
  end;
end;

function TImporter.UserTypeName(const AInfo: ITypeInfo; AHref: Cardinal; out AIsInterface: Boolean;
  out AIsManaged: Boolean): string;
begin
  AIsInterface := False;
  AIsManaged := False;
  var Ref: ITypeInfo := nil;
  if Failed(AInfo.GetRefTypeInfo(AHref, Ref)) or (Ref = nil) then
    Exit('Pointer');
  var Kind := KindOf(Ref);
  var Own := IsOwn(Ref);
  case Kind of
    TKIND_INTERFACE, TKIND_DISPATCH:
      begin
        AIsInterface := True;
        AIsManaged := True;
        if Own then
          Exit(SafeName(Doc(Ref, MEMBERID_NIL)));
        Exit(if Kind = TKIND_DISPATCH then 'IDispatch' else 'IUnknown');
      end;
    TKIND_COCLASS:
      begin
        AIsInterface := True;
        AIsManaged := True;
        var IsDispatch: Boolean;
        Result := if Own then DefaultInterface(Ref, IsDispatch) else '';
        if Result = '' then
          Result := 'IUnknown';
        Exit;
      end;
    TKIND_ENUM:
      Exit(if Own then SafeName(Doc(Ref, MEMBERID_NIL)) else 'TOleEnum');
    TKIND_ALIAS:
      if not Own then
      begin
        var Attr: PTYPEATTR := nil;
        if Succeeded(Ref.GetTypeAttr(@Attr)) and (Attr <> nil) then
        try
          var Aliased := Resolve(Ref, Attr^.tdescAlias);
          AIsInterface := Aliased.IsInterface;
          AIsManaged := Aliased.IsManaged;
          Exit(TypeText(Aliased));
        finally
          Ref.ReleaseTypeAttr(Attr^);
        end;
      end;
  end;
  Result := if Own then SafeName(Doc(Ref, MEMBERID_NIL)) else 'Pointer';
end;

function TImporter.Resolve(const AInfo: ITypeInfo; const ADesc: TYPEDESC): TResolved;
begin
  Result := Default(TResolved);
  case ADesc.vt of
    VT_PTR:
      begin
        Result := Resolve(AInfo, ADesc.lptdesc^);
        Inc(Result.Pointers);
        Exit;
      end;
    VT_USERDEFINED:
      begin
        var IsInterface, IsManaged: Boolean;
        Result.Name := UserTypeName(AInfo, ADesc.hreftype, IsInterface, IsManaged);
        Result.IsInterface := IsInterface;
        Result.IsManaged := IsManaged;
        { an interface type is a pointer already: IFoo* is IFoo }
        if IsInterface then
          Result.Pointers := -1;
        Exit;
      end;
    VT_CARRAY:
      begin
        var Element := Resolve(AInfo, ADesc.lpadesc^.tdescElem);
        var Count: Cardinal := 1;
        for var Dim := 0 to ADesc.lpadesc^.cDims - 1 do
          Count := Count * PSAFEARRAYBOUND(PByte(@ADesc.lpadesc^.rgbounds[0]) + Dim * SizeOf(SAFEARRAYBOUND))^.cElements;
        Result.Name := Format('array[0..%d] of %s', [Integer(Count) - 1, TypeText(Element)]);
        Exit;
      end;
  end;
  case ADesc.vt of
    VT_I2: Result.Name := 'SmallInt';
    VT_I4, VT_INT: Result.Name := 'Integer';
    VT_R4: Result.Name := 'Single';
    VT_R8: Result.Name := 'Double';
    VT_CY: Result.Name := 'Currency';
    VT_DATE: Result.Name := 'TDateTime';
    VT_BSTR: Result.Name := 'WideString';
    VT_DISPATCH: Result.Name := 'IDispatch';
    VT_ERROR, VT_HRESULT: Result.Name := 'HResult';
    VT_BOOL: Result.Name := 'WordBool';
    VT_VARIANT: Result.Name := 'OleVariant';
    VT_UNKNOWN: Result.Name := 'IUnknown';
    VT_DECIMAL: Result.Name := 'DECIMAL';
    VT_I1: Result.Name := 'ShortInt';
    VT_UI1: Result.Name := 'Byte';
    VT_UI2: Result.Name := 'Word';
    VT_UI4, VT_UINT: Result.Name := 'Cardinal';
    VT_I8: Result.Name := 'Int64';
    VT_UI8: Result.Name := 'UInt64';
    VT_VOID: Result.Name := '';
    VT_SAFEARRAY: Result.Name := 'PSafeArray';
    VT_LPSTR: Result.Name := 'PAnsiChar';
    VT_LPWSTR: Result.Name := 'PWideChar';
    VT_INT_PTR: Result.Name := 'NativeInt';
    VT_UINT_PTR: Result.Name := 'NativeUInt';
    VT_FILETIME: Result.Name := 'TFileTime';
    VT_CLSID: Result.Name := 'TGUID';
  else
    Result.Name := 'Pointer';
  end;
  Result.IsInterface := ADesc.vt in [VT_DISPATCH, VT_UNKNOWN];
  Result.IsManaged := ADesc.vt in [VT_DISPATCH, VT_UNKNOWN, VT_BSTR, VT_VARIANT];
end;

function TImporter.TypeText(const AResolved: TResolved): string;
begin
  if AResolved.Pointers <= 0 then
    Exit(if AResolved.Name = '' then 'Pointer' else AResolved.Name);
  if (AResolved.Pointers = 1) and (AResolved.Name <> '') and not AResolved.Name.StartsWith('array') then
    Exit('^' + AResolved.Name);
  Result := 'Pointer';
end;

function TImporter.ParamTypeText(const AResolved: TResolved): string;
begin
  Result := TypeText(AResolved);
  if (AResolved.Pointers > 0) or Result.StartsWith('array') then
    Result := 'Pointer';
end;

function TImporter.DispTypeText(const AResolved: TResolved): string;
const
  Automatable: array[0..17] of string = ('SmallInt', 'Integer', 'Single', 'Double', 'Currency', 'TDateTime',
    'WideString', 'IDispatch', 'HResult', 'WordBool', 'OleVariant', 'IUnknown', 'ShortInt', 'Byte', 'Word', 'Cardinal',
    'Int64', 'UInt64');
begin
  if AResolved.Pointers <= 0 then
  begin
    if AResolved.IsInterface or FAutomatable.ContainsKey(LowerCase(AResolved.Name)) then
      Exit(AResolved.Name);
    for var Name in Automatable do
      if SameText(Name, AResolved.Name) then
        Exit(AResolved.Name);
  end;
  Result := 'OleVariant';
end;

function TImporter.DefaultInterface(const AInfo: ITypeInfo; out AIsDispatch: Boolean): string;
begin
  Result := '';
  AIsDispatch := False;
  var Attr: PTYPEATTR := nil;
  if Failed(AInfo.GetTypeAttr(@Attr)) or (Attr = nil) then
    Exit;
  var Count := Attr^.cImplTypes;
  AInfo.ReleaseTypeAttr(Attr^);
  var Fallback := '';
  var FallbackDispatch := False;
  for var Index := 0 to Count - 1 do
  begin
    var Flags: IMPLTYPEFLAGS := 0;
    var Href: Cardinal := 0;
    var Ref: ITypeInfo := nil;
    if Failed(AInfo.GetImplTypeFlags(Index, Flags)) or Failed(AInfo.GetRefTypeOfImplType(Index, Href)) or
      Failed(AInfo.GetRefTypeInfo(Href, Ref)) then
      Continue;
    if Flags and IMPLTYPEFLAG_FSOURCE <> 0 then
      Continue;
    var Kind := KindOf(Ref);
    var IsDual := (Kind = TKIND_DISPATCH) and (FlagsOf(Ref) and TYPEFLAG_FDUAL <> 0);
    var Name := if IsOwn(Ref) then SafeName(Doc(Ref, MEMBERID_NIL)) else
      (if Kind = TKIND_DISPATCH then 'IDispatch' else 'IUnknown');
    var IsDispatch := (Kind = TKIND_DISPATCH) and not IsDual and IsOwn(Ref);
    if Flags and IMPLTYPEFLAG_FDEFAULT <> 0 then
    begin
      AIsDispatch := IsDispatch;
      Exit(Name);
    end;
    if Fallback = '' then
    begin
      Fallback := Name;
      FallbackDispatch := IsDispatch;
    end;
  end;
  AIsDispatch := FallbackDispatch;
  Result := Fallback;
end;

procedure TImporter.AddEnum(const AInfo: ITypeInfo);
begin
  var Name := SafeName(Doc(AInfo, MEMBERID_NIL));
  FEnums.AppendLine('  ' + Name + ' = TOleEnum;');
  AddConstants(AInfo);
end;

procedure TImporter.AddConstants(const AInfo: ITypeInfo);
begin
  var Attr: PTYPEATTR := nil;
  if Failed(AInfo.GetTypeAttr(@Attr)) or (Attr = nil) then
    Exit;
  var Count := Attr^.cVars;
  AInfo.ReleaseTypeAttr(Attr^);
  var Header := False;
  for var Index := 0 to Count - 1 do
  begin
    var Desc: PVARDESC := nil;
    if Failed(AInfo.GetVarDesc(Index, @Desc)) or (Desc = nil) then
      Continue;
    try
      if (Desc^.varkind <> VAR_CONST) or (Desc^.lpvarValue = nil) then
        Continue;
      if not Header then
      begin
        FConsts.AppendLine('  { ' + Doc(AInfo, MEMBERID_NIL) + ' }');
        Header := True;
      end;
      var Name := Doc(AInfo, Desc^.memid);
      if FNames.ContainsKey(LowerCase(Name)) then
        Name := Name + '_';
      Name := SafeName(Name);
      var Value: Variant := PVariant(Desc^.lpvarValue)^;
      var Text: string;
      if VarIsStr(Value) then
        Text := QuotedStr(VarToStr(Value))
      else if VarIsOrdinal(Value) then
      begin
        var Number: Int64 := Value;
        Text := if (Number >= 0) and (Number <= High(Cardinal)) then '$' + IntToHex(Number, 8) else IntToStr(Number);
      end
      else if VarIsFloat(Value) then
        Text := FloatToStoredStr(Double(Value), TFormatSettings.Invariant)
      else
        Continue;
      if FConstNames.ContainsKey(LowerCase(Name)) then
        Continue;
      FConstNames.Add(LowerCase(Name), True);
      FConsts.AppendLine('  ' + Name + ' = ' + Text + ';');
    finally
      AInfo.ReleaseVarDesc(Desc^);
    end;
  end;
end;

procedure TImporter.AddRecord(const AInfo: ITypeInfo);
begin
  var Attr: PTYPEATTR := nil;
  if Failed(AInfo.GetTypeAttr(@Attr)) or (Attr = nil) then
    Exit;
  var Count := Attr^.cVars;
  var IsUnion := Attr^.typekind = TKIND_UNION;
  var IsPacked := Attr^.cbAlignment = 1;
  AInfo.ReleaseTypeAttr(Attr^);
  var Name := SafeName(Doc(AInfo, MEMBERID_NIL));
  var Fields := TStringBuilder.Create;
  try
    for var Index := 0 to Count - 1 do
    begin
      var Desc: PVARDESC := nil;
      if Failed(AInfo.GetVarDesc(Index, @Desc)) or (Desc = nil) then
        Continue;
      try
        var Field := Resolve(AInfo, Desc^.elemdescVar.tdesc);
        EmitBefore(AInfo, Desc^.elemdescVar.tdesc);
        var FieldName := SafeName(Doc(AInfo, Desc^.memid));
        var FieldType := TypeText(Field);
        { a variant part holds no managed type: its raw form }
        if IsUnion and (Field.Pointers <= 0) then
          if Field.IsInterface then
            FieldType := 'Pointer'
          else if SameText(FieldType, 'WideString') then
            FieldType := 'PWideChar'
          else if SameText(FieldType, 'OleVariant') then
            FieldType := 'TVarData';
        if IsUnion then
          Fields.AppendLine(Format('      %d: (%s: %s);', [Index, FieldName, FieldType]))
        else
          Fields.AppendLine('    ' + FieldName + ': ' + FieldType + ';');
      finally
        AInfo.ReleaseVarDesc(Desc^);
      end;
    end;
    FRecords.AppendLine('  ' + Name + ' = ' + (if IsPacked then 'packed ' else '') + 'record');
    if IsUnion then
      FRecords.AppendLine('    case Integer of');
    FRecords.Append(Fields.ToString);
    FRecords.AppendLine('  end;');
    FRecords.AppendLine('  P' + Name + ' = ^' + Name + ';');
    FRecords.AppendLine;
  finally
    Fields.Free;
  end;
end;

procedure TImporter.AddAlias(const AInfo: ITypeInfo);
begin
  var Attr: PTYPEATTR := nil;
  if Failed(AInfo.GetTypeAttr(@Attr)) or (Attr = nil) then
    Exit;
  try
    var Target := Resolve(AInfo, Attr^.tdescAlias);
    if Target.Pointers <= 0 then
      EmitBefore(AInfo, Attr^.tdescAlias);
    var Line := '  ' + SafeName(Doc(AInfo, MEMBERID_NIL)) + ' = ' + TypeText(Target) + ';';
    { another name of an interface: after the interfaces are declared ahead (the forward ones) }
    if Target.IsInterface then
      FIntfAliases.AppendLine(Line)
    else
      FRecords.AppendLine(Line);
  finally
    AInfo.ReleaseTypeAttr(Attr^);
  end;
end;

function TImporter.ParamsText(const AInfo: ITypeInfo; const AFunc: FUNCDESC; const ANames: TArray<string>;
  ASafecall, ADispatch: Boolean; AMembers: TStrings; out AResult: string; out AIndexParams: string): string;
begin
  Result := '';
  AResult := '';
  AIndexParams := '';
  var Parts: TArray<string> := nil;
  var IndexParts: TArray<string> := nil;
  for var Index := 0 to AFunc.cParams - 1 do
  begin
    var Elem := PELEMDESC(PByte(AFunc.lprgelemdescParam) + Index * SizeOf(ELEMDESC))^;
    var Flags := Elem.paramdesc.wParamFlags;
    var Param := Resolve(AInfo, Elem.tdesc);
    if (Flags and PARAMFLAG_FRETVAL <> 0) and (ASafecall or ADispatch) and (Param.Pointers >= 1) then
    begin
      Dec(Param.Pointers);
      AResult := if ADispatch then DispTypeText(Param) else ParamTypeText(Param);
      Continue;
    end;
    var Name := if Index + 1 <= High(ANames) then ANames[Index + 1] else '';
    if Name = '' then
      Name := if Index = AFunc.cParams - 1 then 'Value' else 'Param' + IntToStr(Index + 1);
    if FNames.ContainsKey(LowerCase(Name)) or (AMembers.IndexOf(Name) >= 0) then
      Name := Name + '_';
    Name := SafeName(Name);
    var Text: string;
    if Param.Pointers >= 1 then
    begin
      var IsOut := (Flags and PARAMFLAG_FOUT <> 0) and (Flags and PARAMFLAG_FIN = 0);
      Dec(Param.Pointers);
      if (Param.Pointers = 0) and (Param.Name = '') then
        Text := Name + ': ' + (if ADispatch then 'OleVariant' else 'Pointer')
      else
        Text := (if IsOut and not ADispatch then 'out ' else 'var ') + Name + ': ' +
          (if ADispatch then DispTypeText(Param) else ParamTypeText(Param));
    end
    else
      Text := (if Param.IsManaged then 'const ' else '') + Name + ': ' +
        (if ADispatch then DispTypeText(Param) else ParamTypeText(Param));
    Parts := Parts + [Text];
    IndexParts := IndexParts + [Text];
  end;
  if Parts <> nil then
    Result := '(' + string.Join('; ', Parts) + ')';
  { a property's index: its getter's parameters (a setter's without its value) }
  if AFunc.invkind <> INVOKE_PROPERTYGET then
    SetLength(IndexParts, Max(0, Length(IndexParts) - 1));
  if IndexParts <> nil then
    AIndexParams := '[' + string.Join('; ', IndexParts) + ']';
end;

procedure TImporter.WriteMethods(const AInfo: ITypeInfo; ASafecall: Boolean; AOut: TStringBuilder; AMembers: TStrings);
type
  TProp = record
    Name: string;
    TypeName: string;
    Index: string;
    Getter: string;
    Setter: string;
    SetterType: string;
    { the library's value member (dispid 0): list[Index] is list.item[Index] }
    IsDefault: Boolean;
    { its setter takes the value only }
    SetsAlone: Boolean;
  end;
begin
  var Attr: PTYPEATTR := nil;
  if Failed(AInfo.GetTypeAttr(@Attr)) or (Attr = nil) then
    Exit;
  var Count := Attr^.cFuncs;
  AInfo.ReleaseTypeAttr(Attr^);
  var Props: TArray<TProp> := nil;
  for var Index := 0 to Count - 1 do
  begin
    var Func: PFUNCDESC := nil;
    if Failed(AInfo.GetFuncDesc(Index, @Func)) or (Func = nil) then
      Continue;
    try
      var Names: TArray<string>;
      SetLength(Names, Func^.cParams + 1);
      var Raw: array of BSTR;
      SetLength(Raw, Func^.cParams + 1);
      var Got: Cardinal := 0;
      AInfo.GetNames(Func^.memid, @Raw[0], Length(Raw), Got);
      for var At := 0 to Integer(Got) - 1 do
        Names[At] := TakeBStr(Raw[At]);
      var Name := SafeName(Names[0]);
      var ReturnType := Resolve(AInfo, Func^.elemdescFunc.tdesc);
      var IsHResult := (Func^.elemdescFunc.tdesc.vt = VT_HRESULT) and (ReturnType.Pointers = 0);
      var UseSafecall := ASafecall and IsHResult;
      var ResultType, IndexParams: string;
      var Params := ParamsText(AInfo, Func^, Names, UseSafecall, False, AMembers, ResultType, IndexParams);
      if not UseSafecall then
        ResultType := if (Func^.elemdescFunc.tdesc.vt = VT_VOID) and (ReturnType.Pointers = 0) then '' else ParamTypeText(ReturnType);
      var MethodName := Name;
      case Func^.invkind of
        INVOKE_PROPERTYGET: MethodName := 'Get_' + Names[0];
        INVOKE_PROPERTYPUT: MethodName := 'Set_' + Names[0];
        INVOKE_PROPERTYPUTREF: MethodName := '_Set_' + Names[0];
      end;
      AOut.AppendLine('    ' + (if ResultType = '' then 'procedure ' else 'function ') + MethodName + Params +
        (if ResultType = '' then '' else ': ' + ResultType) + '; ' + (if UseSafecall then 'safecall' else 'stdcall') + ';');
      if Func^.invkind <> INVOKE_FUNC then
      begin
        var At := -1;
        for var Look := 0 to High(Props) do
          if SameText(Props[Look].Name, Name) then
            At := Look;
        if At < 0 then
        begin
          Props := Props + [Default(TProp)];
          At := High(Props);
          Props[At].Name := Name;
          Props[At].IsDefault := Func^.memid = DISPID_VALUE;
        end;
        { a property only when its getter's result is its value (safecall) }
        if (Func^.invkind = INVOKE_PROPERTYGET) and UseSafecall and (ResultType <> '') then
        begin
          Props[At].Getter := MethodName;
          Props[At].TypeName := ResultType;
          Props[At].Index := IndexParams;
        end
        else if UseSafecall and (Func^.cParams > 0) and
          ((Func^.invkind = INVOKE_PROPERTYPUT) or
           (Func^.invkind = INVOKE_PROPERTYPUTREF) and (Props[At].Setter = '')) then
        begin
          { its value: the last parameter, passed by value }
          var Value := PELEMDESC(PByte(Func^.lprgelemdescParam) + (Func^.cParams - 1) * SizeOf(ELEMDESC))^;
          Props[At].Setter := MethodName;
          Props[At].SetterType := TypeText(Resolve(AInfo, Value.tdesc));
          Props[At].SetsAlone := Func^.cParams = 1;
        end;
      end;
    finally
      AInfo.ReleaseFuncDesc(Func^);
    end;
  end;
  { an index by reference (var, out) cannot be a property's: its methods are there }
  for var Prop in Props do
    if (Prop.Getter <> '') and not Prop.Index.Contains('var ') and not Prop.Index.Contains('out ') then
      AOut.AppendLine('    property ' + Prop.Name + Prop.Index + ': ' + Prop.TypeName + ' read ' + Prop.Getter +
        (if (Prop.Setter <> '') and SameText(Prop.SetterType, Prop.TypeName) then ' write ' + Prop.Setter else '') + ';' +
        (if Prop.IsDefault and (Prop.Index <> '') then ' default;' else ''))
    { one that is only set (a handler: onreadystatechange) }
    else if (Prop.Getter = '') and (Prop.Setter <> '') and Prop.SetsAlone then
      AOut.AppendLine('    property ' + Prop.Name + ': ' + Prop.SetterType + ' write ' + Prop.Setter + ';');
end;

{ the names of a type's members (its methods and properties): a parameter by one of them is renamed }
function MemberNames(const AImporter: TImporter; const AInfo: ITypeInfo): TStringList;
begin
  Result := TStringList.Create;
  Result.CaseSensitive := False;
  var Attr: PTYPEATTR := nil;
  if Failed(AInfo.GetTypeAttr(@Attr)) or (Attr = nil) then
    Exit;
  var Funcs := Attr^.cFuncs;
  var Vars := Attr^.cVars;
  AInfo.ReleaseTypeAttr(Attr^);
  for var Index := 0 to Funcs - 1 do
  begin
    var Func: PFUNCDESC := nil;
    if Succeeded(AInfo.GetFuncDesc(Index, @Func)) and (Func <> nil) then
    begin
      Result.Add(AImporter.Doc(AInfo, Func^.memid));
      AInfo.ReleaseFuncDesc(Func^);
    end;
  end;
  for var Index := 0 to Vars - 1 do
  begin
    var Desc: PVARDESC := nil;
    if Succeeded(AInfo.GetVarDesc(Index, @Desc)) and (Desc <> nil) then
    begin
      Result.Add(AImporter.Doc(AInfo, Desc^.memid));
      AInfo.ReleaseVarDesc(Desc^);
    end;
  end;
end;

procedure TImporter.AddInterface(const AInfo: ITypeInfo; const AName: string);
begin
  var Flags := FlagsOf(AInfo);
  var Safecall := Flags and (TYPEFLAG_FDUAL or TYPEFLAG_FOLEAUTOMATION) <> 0;
  { its parent: one of this library's, or IUnknown/IDispatch with another library's methods written in }
  var Parent := 'IUnknown';
  var Ancestors: TArray<ITypeInfo> := nil;
  var Href: Cardinal := 0;
  var Ref: ITypeInfo := nil;
  var Current := AInfo;
  while Succeeded(Current.GetRefTypeOfImplType(0, Href)) and Succeeded(Current.GetRefTypeInfo(Href, Ref)) and (Ref <> nil) do
  begin
    var ParentName := Doc(Ref, MEMBERID_NIL);
    if SameText(ParentName, 'IUnknown') or SameText(ParentName, 'IDispatch') then
    begin
      Parent := ParentName;
      Break;
    end;
    if IsOwn(Ref) then
    begin
      { declared before this one: an ancestor must be }
      Emit(Ref);
      Parent := SafeName(ParentName);
      Break;
    end;
    Ancestors := [Ref] + Ancestors;
    Current := Ref;
    Ref := nil;
  end;
  var Guid := GuidOf(AInfo);
  FGuids.AppendLine('  IID_' + AName + ': TGUID = ''' + GuidText(Guid) + ''';');
  FForwards.AppendLine('  ' + AName + ' = interface;');
  FInterfaces.AppendLine('  ' + AName + ' = interface(' + Parent + ')');
  FInterfaces.AppendLine('    [''' + GuidText(Guid) + ''']');
  for var Base in Ancestors do
  begin
    FInterfaces.AppendLine('    { ' + Doc(Base, MEMBERID_NIL) + '''s, of another library }');
    var Members := MemberNames(Self, Base);
    try
      WriteMethods(Base, Safecall, FInterfaces, Members);
    finally
      Members.Free;
    end;
  end;
  var Members := MemberNames(Self, AInfo);
  try
    WriteMethods(AInfo, Safecall, FInterfaces, Members);
  finally
    Members.Free;
  end;
  FInterfaces.AppendLine('  end;');
  FInterfaces.AppendLine;
end;

procedure TImporter.AddDispInterface(const AInfo: ITypeInfo; const AName: string);
type
  TProp = record
    Name: string;
    TypeName: string;
    Index: string;
    Id: Integer;
    CanRead: Boolean;
    CanWrite: Boolean;
  end;
begin
  var Attr: PTYPEATTR := nil;
  if Failed(AInfo.GetTypeAttr(@Attr)) or (Attr = nil) then
    Exit;
  var Funcs := Attr^.cFuncs;
  var Vars := Attr^.cVars;
  var Guid := Attr^.guid;
  AInfo.ReleaseTypeAttr(Attr^);
  FGuids.AppendLine('  DIID_' + AName + ': TGUID = ''' + GuidText(Guid) + ''';');
  FForwards.AppendLine('  ' + AName + ' = dispinterface;');
  FInterfaces.AppendLine('  ' + AName + ' = dispinterface');
  FInterfaces.AppendLine('    [''' + GuidText(Guid) + ''']');
  var Members := MemberNames(Self, AInfo);
  var Props: TArray<TProp> := nil;
  try
    for var Index := 0 to Funcs - 1 do
    begin
      var Func: PFUNCDESC := nil;
      if Failed(AInfo.GetFuncDesc(Index, @Func)) or (Func = nil) then
        Continue;
      try
        var Names: TArray<string>;
        SetLength(Names, Func^.cParams + 1);
        var Raw: array of BSTR;
        SetLength(Raw, Func^.cParams + 1);
        var Got: Cardinal := 0;
        AInfo.GetNames(Func^.memid, @Raw[0], Length(Raw), Got);
        for var At := 0 to Integer(Got) - 1 do
          Names[At] := TakeBStr(Raw[At]);
        var IsBase := False;
        for var Base in BaseMethods do
          IsBase := IsBase or SameText(Base, Names[0]);
        if IsBase then
          Continue;
        var Name := SafeName(Names[0]);
        var ResultType, IndexParams: string;
        var Params := ParamsText(AInfo, Func^, Names, False, True, Members, ResultType, IndexParams);
        if ResultType = '' then
        begin
          var ReturnType := Resolve(AInfo, Func^.elemdescFunc.tdesc);
          if not ((Func^.elemdescFunc.tdesc.vt in [VT_VOID, VT_HRESULT]) and (ReturnType.Pointers = 0)) then
            ResultType := DispTypeText(ReturnType);
        end;
        if Func^.invkind = INVOKE_FUNC then
        begin
          FInterfaces.AppendLine('    ' + (if ResultType = '' then 'procedure ' else 'function ') + Name + Params +
            (if ResultType = '' then '' else ': ' + ResultType) + '; dispid ' + IntToStr(Func^.memid) + ';');
          Continue;
        end;
        var At := -1;
        for var Look := 0 to High(Props) do
          if SameText(Props[Look].Name, Name) then
            At := Look;
        if At < 0 then
        begin
          Props := Props + [Default(TProp)];
          At := High(Props);
          Props[At].Name := Name;
          Props[At].Id := Func^.memid;
        end;
        if Func^.invkind = INVOKE_PROPERTYGET then
        begin
          Props[At].CanRead := True;
          Props[At].TypeName := ResultType;
          Props[At].Index := IndexParams;
        end
        else
        begin
          Props[At].CanWrite := True;
          if Props[At].TypeName = '' then
          begin
            { the setter's value: its last parameter }
            var Elem := PELEMDESC(PByte(Func^.lprgelemdescParam) + (Func^.cParams - 1) * SizeOf(ELEMDESC))^;
            var Value := Resolve(AInfo, Elem.tdesc);
            Props[At].TypeName := DispTypeText(Value);
            Props[At].Index := IndexParams;
          end;
        end;
      finally
        AInfo.ReleaseFuncDesc(Func^);
      end;
    end;
    for var Index := 0 to Vars - 1 do
    begin
      var Desc: PVARDESC := nil;
      if Failed(AInfo.GetVarDesc(Index, @Desc)) or (Desc = nil) then
        Continue;
      try
        var Prop := Default(TProp);
        Prop.Name := SafeName(Doc(AInfo, Desc^.memid));
        Prop.TypeName := DispTypeText(Resolve(AInfo, Desc^.elemdescVar.tdesc));
        Prop.Id := Desc^.memid;
        Prop.CanRead := True;
        Prop.CanWrite := Desc^.wVarFlags and VARFLAG_FREADONLY = 0;
        Props := Props + [Prop];
      finally
        AInfo.ReleaseVarDesc(Desc^);
      end;
    end;
    for var Prop in Props do
      if (Prop.TypeName <> '') and not Prop.Index.Contains('var ') then
        FInterfaces.AppendLine('    property ' + Prop.Name + Prop.Index + ': ' + Prop.TypeName +
          (if not Prop.CanWrite then ' readonly' else if not Prop.CanRead then ' writeonly' else '') + ' dispid ' +
          IntToStr(Prop.Id) + ';' + (if (Prop.Id = DISPID_VALUE) and (Prop.Index <> '') then ' default;' else ''));
  finally
    Members.Free;
  end;
  FInterfaces.AppendLine('  end;');
  FInterfaces.AppendLine;
end;

procedure TImporter.AddCoClass(const AInfo: ITypeInfo);
begin
  var Name := SafeName(Doc(AInfo, MEMBERID_NIL));
  var Guid := GuidOf(AInfo);
  FGuids.AppendLine('  CLASS_' + Name + ': TGUID = ''' + GuidText(Guid) + ''';');
  if FlagsOf(AInfo) and TYPEFLAG_FCANCREATE = 0 then
    Exit;
  var IsDispatch: Boolean;
  var Default_ := DefaultInterface(AInfo, IsDispatch);
  if Default_ = '' then
    Exit;
  FCoClasses.AppendLine('  { ' + Name + ', its default interface }');
  FCoClasses.AppendLine('  Co' + Name + ' = class');
  FCoClasses.AppendLine('    class function Create: ' + Default_ + ';');
  FCoClasses.AppendLine('    class function CreateRemote(const AMachineName: string): ' + Default_ + ';');
  FCoClasses.AppendLine('  end;');
  FCoClasses.AppendLine;
  var Cast := if IsDispatch then Default_ + '(%s as IDispatch)' else '%s as ' + Default_;
  FCoBodies.AppendLine('class function Co' + Name + '.Create: ' + Default_ + ';');
  FCoBodies.AppendLine('begin');
  FCoBodies.AppendLine('  Result := ' + Format(Cast, ['CreateComObject(CLASS_' + Name + ')']) + ';');
  FCoBodies.AppendLine('end;');
  FCoBodies.AppendLine;
  FCoBodies.AppendLine('class function Co' + Name + '.CreateRemote(const AMachineName: string): ' + Default_ + ';');
  FCoBodies.AppendLine('begin');
  FCoBodies.AppendLine('  Result := ' + Format(Cast, ['CreateRemoteComObject(AMachineName, CLASS_' + Name + ')']) + ';');
  FCoBodies.AppendLine('end;');
  FCoBodies.AppendLine;
  if FlagsOf(AInfo) and TYPEFLAG_FCONTROL <> 0 then
    AddControl(AInfo, Name, Default_, IsDispatch);
end;

procedure TImporter.AddControl(const AInfo: ITypeInfo; const AName, ADefault: string; AIsDispatch: Boolean);
type
  TEventArg = record
    Name: string;
    TypeName: string;
    IsVar: Boolean;
  end;
begin
  var Class_ := 'T' + AName;
  { the default source interface: the events }
  var Source: ITypeInfo := nil;
  var Attr: PTYPEATTR := nil;
  if Succeeded(AInfo.GetTypeAttr(@Attr)) and (Attr <> nil) then
  begin
    var Count := Attr^.cImplTypes;
    AInfo.ReleaseTypeAttr(Attr^);
    for var Index := 0 to Count - 1 do
    begin
      var Flags: IMPLTYPEFLAGS := 0;
      var Href: Cardinal := 0;
      var Ref: ITypeInfo := nil;
      if Succeeded(AInfo.GetImplTypeFlags(Index, Flags)) and (Flags and IMPLTYPEFLAG_FSOURCE <> 0) and
        Succeeded(AInfo.GetRefTypeOfImplType(Index, Href)) and Succeeded(AInfo.GetRefTypeInfo(Href, Ref)) then
        if (Source = nil) or (Flags and IMPLTYPEFLAG_FDEFAULT <> 0) then
          Source := Ref;
    end;
  end;

  var Types := TStringBuilder.Create;
  var Fields := TStringBuilder.Create;
  var Properties := TStringBuilder.Create;
  var Cases := TStringBuilder.Create;
  try
    if Source <> nil then
    begin
      var Members := TStringList.Create;
      try
        var SourceAttr: PTYPEATTR := nil;
        if Succeeded(Source.GetTypeAttr(@SourceAttr)) and (SourceAttr <> nil) then
        begin
          var Funcs := SourceAttr^.cFuncs;
          Source.ReleaseTypeAttr(SourceAttr^);
          for var Index := 0 to Funcs - 1 do
          begin
            var Func: PFUNCDESC := nil;
            if Failed(Source.GetFuncDesc(Index, @Func)) or (Func = nil) then
              Continue;
            try
              if Func^.invkind <> INVOKE_FUNC then
                Continue;
              var Names: TArray<string>;
              SetLength(Names, Func^.cParams + 1);
              var Raw: array of BSTR;
              SetLength(Raw, Func^.cParams + 1);
              var Got: Cardinal := 0;
              Source.GetNames(Func^.memid, @Raw[0], Length(Raw), Got);
              for var At := 0 to Integer(Got) - 1 do
                Names[At] := TakeBStr(Raw[At]);
              if Names[0] = '' then
                Continue;
              var EventName := SafeName(Names[0]);
              var ResultType, IndexParams: string;
              var Params := ParamsText(Source, Func^, Names, False, True, Members, ResultType, IndexParams);
              { the arguments: [var] Name: Type }
              var Args: TArray<TEventArg> := nil;
              if Params <> '' then
                for var Part in Copy(Params, 2, Length(Params) - 2).Split([';']) do
                begin
                  var Text := Part.Trim;
                  var Arg := Default(TEventArg);
                  if Text.StartsWith('var ') then
                  begin
                    Arg.IsVar := True;
                    Text := Copy(Text, 5, MaxInt);
                  end
                  else if Text.StartsWith('const ') then
                    Text := Copy(Text, 7, MaxInt);
                  var Colon := Text.IndexOf(':');
                  Arg.Name := Text.Substring(0, Colon).Trim;
                  Arg.TypeName := Text.Substring(Colon + 1).Trim;
                  Args := Args + [Arg];
                end;
              var EventType := Class_ + EventName + 'Event';
              Types.AppendLine('  ' + EventType + ' = procedure(ASender: TObject' +
                (if Params = '' then '' else '; ' + Copy(Params, 2, Length(Params) - 2)) + ') of object;');
              Fields.AppendLine('    FOn' + EventName + ': ' + EventType + ';');
              Properties.AppendLine('    property On' + EventName + ': ' + EventType + ' read FOn' + EventName +
                ' write FOn' + EventName + ';');
              { the call: the arguments in the event's order, from the variants }
              Cases.AppendLine('    ' + IntToStr(Func^.memid) + ':');
              Cases.AppendLine('      if Assigned(FOn' + EventName + ') then');
              Cases.AppendLine('      begin');
              for var At := 0 to High(Args) do
                Cases.AppendLine('        var A' + IntToStr(At) + ': ' + Args[At].TypeName + ' := AArguments[' + IntToStr(At) + '];');
              var Call := 'FOn' + EventName + '(Self';
              for var At := 0 to High(Args) do
                Call := Call + ', A' + IntToStr(At);
              Cases.AppendLine('        ' + Call + ');');
              for var At := 0 to High(Args) do
                if Args[At].IsVar then
                  Cases.AppendLine('        OleSetByRef(AArguments[' + IntToStr(At) + '], A' + IntToStr(At) + ');');
              Cases.AppendLine('      end;');
            finally
              Source.ReleaseFuncDesc(Func^);
            end;
          end;
        end;
      finally
        Members.Free;
      end;
    end;

    var Id := '''' + GuidText(GuidOf(AInfo)) + '''';
    var Interface_ := ADefault;
    FControls.Append(Types.ToString);
    if Types.Length > 0 then
      FControls.AppendLine;
    FControls.AppendLine('  { ' + AName + ', an ActiveX control: its default interface (DefaultInterface), its events }');
    FControls.AppendLine('  ' + Class_ + ' = class(TOleControl)');
    FControls.AppendLine('  private');
    FControls.Append(Fields.ToString);
    FControls.AppendLine('    function GetDefaultInterface: ' + Interface_ + ';');
    FControls.AppendLine('  protected');
    if Cases.Length > 0 then
      FControls.AppendLine('    procedure DoEvent(ADispId: Integer; const AArguments: TArray<OleVariant>; var AResult: OleVariant); override;');
    FControls.AppendLine('  public');
    FControls.AppendLine('    constructor Create(AOwner: TComponent); override;');
    FControls.AppendLine('    property DefaultInterface: ' + Interface_ + ' read GetDefaultInterface;');
    if Properties.Length > 0 then
    begin
      FControls.AppendLine('  published');
      FControls.Append(Properties.ToString);
    end;
    FControls.AppendLine('  end;');
    FControls.AppendLine;

    FControlBodies.AppendLine('constructor ' + Class_ + '.Create(AOwner: TComponent);');
    FControlBodies.AppendLine('begin');
    FControlBodies.AppendLine('  inherited Create(AOwner);');
    FControlBodies.AppendLine('  ClassId := ' + GuidText(GuidOf(AInfo)).QuotedString + ';');
    FControlBodies.AppendLine('end;');
    FControlBodies.AppendLine;
    FControlBodies.AppendLine('function ' + Class_ + '.GetDefaultInterface: ' + Interface_ + ';');
    FControlBodies.AppendLine('begin');
    FControlBodies.AppendLine('  Result := ' + (if AIsDispatch then Interface_ + '(Dispatch)' else 'Unknown as ' + Interface_) + ';');
    FControlBodies.AppendLine('end;');
    FControlBodies.AppendLine;
    if Cases.Length > 0 then
    begin
      FControlBodies.AppendLine('procedure ' + Class_ + '.DoEvent(ADispId: Integer; const AArguments: TArray<OleVariant>; var AResult: OleVariant);');
      FControlBodies.AppendLine('begin');
      FControlBodies.AppendLine('  inherited DoEvent(ADispId, AArguments, AResult);');
      FControlBodies.AppendLine('  case ADispId of');
      FControlBodies.Append(Cases.ToString);
      FControlBodies.AppendLine('  end;');
      FControlBodies.AppendLine('end;');
      FControlBodies.AppendLine;
    end;
    FControlNames := FControlNames + [Class_];
    Id := '';
  finally
    Types.Free;
    Fields.Free;
    Properties.Free;
    Cases.Free;
  end;
end;

procedure TImporter.EmitBefore(const AInfo: ITypeInfo; const ADesc: TYPEDESC);
begin
  case ADesc.vt of
    VT_CARRAY: EmitBefore(AInfo, ADesc.lpadesc^.tdescElem);
    VT_USERDEFINED:
      begin
        var Ref: ITypeInfo := nil;
        if Succeeded(AInfo.GetRefTypeInfo(ADesc.hreftype, Ref)) and (Ref <> nil) and IsOwn(Ref) and
          (KindOf(Ref) in [TKIND_RECORD, TKIND_UNION, TKIND_ALIAS]) then
          Emit(Ref);
      end;
  end;
end;

procedure TImporter.Emit(const ATypeInfo: ITypeInfo);
begin
  var Info := ATypeInfo;
  var Key := GuidText(GuidOf(Info)) + Doc(Info, MEMBERID_NIL);
  if FEmitted.ContainsKey(Key) or FVisiting.ContainsKey(Key) then
    Exit;
  FVisiting.Add(Key, True);
  try
    var Name := SafeName(Doc(Info, MEMBERID_NIL));
    var Kind := KindOf(Info);
    { a dual interface's table, reached first (as a parent): its dispatch side, which writes both }
    if Kind = TKIND_INTERFACE then
    begin
      var Dispatch: ITypeInfo := nil;
      if Succeeded(FLib.GetTypeInfoOfGuid(GuidOf(Info), Dispatch)) and (Dispatch <> nil) and
        (KindOf(Dispatch) = TKIND_DISPATCH) and (FlagsOf(Dispatch) and TYPEFLAG_FDUAL <> 0) then
      begin
        Kind := TKIND_DISPATCH;
        Info := Dispatch;
      end;
    end;
    { stdole's own IUnknown and IDispatch: the language's }
    if (Kind in [TKIND_INTERFACE, TKIND_DISPATCH]) and (SameText(Name, 'IUnknown') or SameText(Name, 'IDispatch')) then
      Exit;
    case Kind of
      TKIND_ENUM: AddEnum(Info);
      TKIND_RECORD, TKIND_UNION: AddRecord(Info);
      TKIND_ALIAS: AddAlias(Info);
      TKIND_MODULE: AddConstants(Info);
      TKIND_INTERFACE: AddInterface(Info, Name);
      TKIND_DISPATCH:
        if FlagsOf(Info) and TYPEFLAG_FDUAL <> 0 then
        begin
          { a dual interface: its table as Name (safecall), its IDispatch side as NameDisp }
          var Href: Cardinal := 0;
          var Vtable: ITypeInfo := nil;
          if Succeeded(Info.GetRefTypeOfImplType($FFFFFFFF, Href)) and Succeeded(Info.GetRefTypeInfo(Href, Vtable)) and
            (Vtable <> nil) then
            AddInterface(Vtable, Name);
          { NameDisp: unless the library has a type of that name }
          AddDispInterface(Info, if FTypeNames.ContainsKey(LowerCase(Name) + 'disp') then Name + 'Disp_' else Name + 'Disp');
        end
        else
          AddDispInterface(Info, Name);
      TKIND_COCLASS: AddCoClass(Info);
    end;
  finally
    FVisiting.Remove(Key);
    FEmitted.AddOrSetValue(Key, True);
  end;
end;

function TImporter.UnitText(out AUnitName: string): string;
begin
  AUnitName := SafeName(FLibName) + '_TLB';
  var Count := FLib.GetTypeInfoCount;
  { the names first: a parameter or a constant by one of them is renamed }
  for var Index := 0 to Integer(Count) - 1 do
  begin
    var Info: ITypeInfo := nil;
    if Succeeded(FLib.GetTypeInfo(Index, Info)) then
    begin
      var Name := LowerCase(Doc(Info, MEMBERID_NIL));
      FNames.AddOrSetValue(Name, True);
      FTypeNames.AddOrSetValue(Name, True);
      var Kind := KindOf(Info);
      if Kind = TKIND_ENUM then
        FAutomatable.AddOrSetValue(SafeName(Name), True)
      else if Kind = TKIND_ALIAS then
      begin
        var Attr: PTYPEATTR := nil;
        if Succeeded(Info.GetTypeAttr(@Attr)) and (Attr <> nil) then
        begin
          var Target := Resolve(Info, Attr^.tdescAlias);
          Info.ReleaseTypeAttr(Attr^);
          if DispTypeText(Target) <> 'OleVariant' then
            FAutomatable.AddOrSetValue(SafeName(Name), True);
        end;
      end;
      FNames.AddOrSetValue(Name + 'disp', True);
      FNames.AddOrSetValue('co' + Name, True);
    end;
  end;
  for var Builtin in ['integer', 'smallint', 'single', 'double', 'currency', 'tdatetime', 'widestring', 'idispatch',
    'hresult', 'wordbool', 'olevariant', 'iunknown', 'shortint', 'byte', 'word', 'cardinal', 'int64', 'uint64',
    'pointer', 'psafearray', 'pansichar', 'pwidechar', 'nativeint', 'nativeuint', 'tguid', 'toleenum', 'decimal'] do
    FNames.AddOrSetValue(Builtin, True);
  for var Index := 0 to Integer(Count) - 1 do
  begin
    var Info: ITypeInfo := nil;
    if Succeeded(FLib.GetTypeInfo(Index, Info)) then
      Emit(Info);
  end;

  var Text := TStringBuilder.Create;
  try
    Text.AppendLine('unit ' + AUnitName + ';');
    Text.AppendLine;
    Text.AppendLine('{ The type library ' + FLibName + ' ' + IntToStr(FMajor) + '.' + IntToStr(FMinor) + ' (' +
      ExtractFileName(FPath) + '), imported by Component > Import Component: its interfaces, dispinterfaces,');
    Text.AppendLine('  enumerations, records, the creators of its classes (CoX.Create) and the classes of its controls. Import it again rather than');
    Text.AppendLine('  changing it. }');
    Text.AppendLine;
    Text.AppendLine('interface');
    Text.AppendLine;
    Text.AppendLine('{$REGION ''uses''}');
    Text.AppendLine('uses');
    Text.AppendLine('  Winapi.Windows,');
    Text.AppendLine('  Winapi.ActiveX,');
    if FControlNames <> nil then
    begin
      Text.AppendLine('  System.Classes,');
      Text.AppendLine('  Vcl.OleControl,');
    end;
    Text.AppendLine('  System.Win.ComObj;');
    Text.AppendLine('{$ENDREGION}');
    Text.AppendLine;
    Text.AppendLine('const');
    Text.AppendLine('  ' + AUnitName + 'MajorVersion = ' + IntToStr(FMajor) + ';');
    Text.AppendLine('  ' + AUnitName + 'MinorVersion = ' + IntToStr(FMinor) + ';');
    Text.AppendLine;
    Text.AppendLine('  LIBID_' + SafeName(FLibName) + ': TGUID = ''' + GuidText(FLibGuid) + ''';');
    Text.AppendLine;
    Text.Append(FGuids.ToString);
    Text.AppendLine;
    if FConsts.Length > 0 then
    begin
      Text.Append(FConsts.ToString);
      Text.AppendLine;
    end;
    if FForwards.Length + FIntfAliases.Length + FEnums.Length + FRecords.Length + FInterfaces.Length +
      FLateAliases.Length + FCoClasses.Length + FControls.Length > 0 then
      Text.AppendLine('type');
    if FForwards.Length > 0 then
    begin
      Text.Append(FForwards.ToString);
      Text.AppendLine;
    end;
    if FIntfAliases.Length > 0 then
    begin
      Text.Append(FIntfAliases.ToString);
      Text.AppendLine;
    end;
    if FEnums.Length > 0 then
    begin
      Text.Append(FEnums.ToString);
      Text.AppendLine;
    end;
    Text.Append(FRecords.ToString);
    Text.Append(FInterfaces.ToString);
    if FLateAliases.Length > 0 then
    begin
      Text.Append(FLateAliases.ToString);
      Text.AppendLine;
    end;
    Text.Append(FCoClasses.ToString);
    Text.Append(FControls.ToString);
    if FControlNames <> nil then
    begin
      Text.AppendLine('procedure Register;');
      Text.AppendLine;
    end;
    Text.AppendLine('implementation');
    Text.AppendLine;
    Text.Append(FCoBodies.ToString);
    Text.Append(FControlBodies.ToString);
    if FControlNames <> nil then
    begin
      Text.AppendLine('procedure Register;');
      Text.AppendLine('begin');
      Text.AppendLine('  RegisterComponents(''ActiveX'', [' + string.Join(', ', FControlNames) + ']);');
      Text.AppendLine('end;');
      Text.AppendLine;
      Text.AppendLine('initialization');
      for var Name in FControlNames do
        Text.AppendLine('  RegisterClass(' + Name + ');');
      Text.AppendLine;
    end;
    Text.AppendLine('end.');
    Result := Text.ToString;
  finally
    Text.Free;
  end;
end;

function ImportTypeLibrary(const APath: string; out AUnitName: string): string;
begin
  var Importer := TImporter.Create(APath);
  try
    Result := Importer.UnitText(AUnitName);
  finally
    Importer.Free;
  end;
end;

{$ENDREGION}

end.
