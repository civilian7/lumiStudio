program AskDelphi;

{ Made by lumi migrate --ask-delphi. It writes down what libraries without a source declare: their classes, properties,
  events, methods and types, as Pascal units with nothing behind them.

  1. Open this file in the Delphi that has the libraries installed (XE2 or later).
  2. Run it. The units are written to the folder "interfaces" beside this file.
  3. lumi migrate <project> --adapters --lib=<that folder> --out=<new folder>

  A unit Delphi does not find is not on its library path, or is one of your own project: take its line out below. }

{$APPTYPE CONSOLE}
{$STRONGLINKTYPES ON}
{$IF CompilerVersion < 23}
  {$MESSAGE FATAL 'Delphi XE2 or later: the ones before do not know the parameters of a method'}
{$IFEND}

uses
  { the libraries of the project }
{UNITS}
  System.SysUtils, System.Classes, System.TypInfo, System.Rtti, System.Generics.Collections, System.Generics.Defaults;

const
  { without what stands before the last dot }
  DelphiUnits: string = ',system,sysinit,'
{DELPHI};
  DelphiScopes: array[0..19] of string = ('System.', 'Vcl.', 'Winapi.', 'Data.', 'Xml.', 'Soap.', 'Web.', 'REST.', 'FireDAC.', 'IBX.',
    'Bde.', 'Datasnap.', 'FMX.', 'Posix.', 'IdHTTP', 'IdGlobal', 'IdSSL', 'IdTCP', 'IdStack', 'IdIO');
  Words: string = ',and,array,as,asm,begin,case,class,const,constructor,destructor,dispinterface,div,do,downto,else,end,except,exports,file,' +
    'finalization,finally,for,function,goto,if,implementation,in,inherited,initialization,inline,interface,is,label,library,mod,nil,not,object,' +
    'of,or,packed,procedure,program,property,raise,record,repeat,resourcestring,set,shl,shr,string,then,threadvar,to,try,type,unit,until,uses,' +
    'var,while,with,xor,';

type
  { a unit of a library }
  TAsked = class
    Name: string;
    Types: TList<TRttiType>;
    Needs: TStringList;
    Done: TStringList;
    Lines: TStringList;
    LeftOut: Integer;
  end;

var
  Context: TRttiContext;
  Units: TObjectDictionary<string, TAsked>;
  { properties by name, getter and setter: the classes that have them }
  Shown: TObjectDictionary<string, TList<TRttiInstanceType>>;

function UnitOf(AType: TRttiType): string;
var
  Name: string;
begin
  Result := '';
  if not AType.IsPublicType then
    Exit;
  { a generic class has dots within its brackets }
  Name := AType.QualifiedName;
  if Pos('<', Name) > 0 then
    Name := Copy(Name, 1, Pos('<', Name) - 1);
  Result := Copy(Name, 1, LastDelimiter('.', Name) - 1);
end;

function IsOfDelphi(const AUnit: string): Boolean;
var
  Scope: string;
begin
  Result := (AUnit = '') or (Pos(',' + LowerCase(AUnit) + ',', DelphiUnits) > 0) or SameText(AUnit, 'AskDelphi');
  for Scope in DelphiScopes do
    Result := Result or (Pos(LowerCase(Scope), LowerCase(AUnit)) = 1);
end;

function Safe(const AName: string): string;
begin
  Result := AName;
  if Pos(',' + LowerCase(AName) + ',', Words) > 0 then
    Result := '&' + AName;
end;

{ the type as a declaration names it; '' it has no name to use }
function NameOf(AType: TRttiType; AUnit: TAsked): string;
var
  Home: string;
begin
  Result := '';
  if AType = nil then
    Exit;
  if (AType is TRttiDynamicArrayType) and ((Pos(':', AType.Name) > 0) or (Pos('.', AType.Name) = 1)) then
  begin
    Result := NameOf(TRttiDynamicArrayType(AType).ElementType, AUnit);
    if Result <> '' then
      Result := 'TArray<' + Result + '>';
    Exit;
  end;
  if (Pos(':', AType.Name) > 0) or (Pos('.', AType.Name) = 1) or (Pos('$', AType.Name) > 0) or not AType.IsPublicType then
    Exit;
  Home := UnitOf(AType);
  if (Home <> '') and not SameText(Home, AUnit.Name) and not SameText(Home, 'System') and (AUnit.Needs.IndexOf(Home) < 0) then
    AUnit.Needs.Add(Home);
  Result := AType.Name;
end;

{ '(..)' and what the method gives; False: something in it has no name }
function Heading(const AParameters: TArray<TRttiParameter>; AReturn: TRttiType; AIsFunction: Boolean; AUnit: TAsked; out AText: string): Boolean;
var
  Item: TRttiParameter;
  Kind, Before: string;
begin
  Result := False;
  AText := '';
  for Item in AParameters do
  begin
    Before := '';
    if pfConst in Item.Flags then
      Before := 'const '
    else if pfVar in Item.Flags then
      Before := 'var '
    else if pfOut in Item.Flags then
      Before := 'out ';
    if Item.ParamType = nil then
    begin
      { one without a type }
      if Before = '' then
        Exit;
      Kind := '';
    end
    else
    begin
      Kind := NameOf(Item.ParamType, AUnit);
      if Kind = '' then
        Exit;
      if pfArray in Item.Flags then
        Kind := 'array of ' + Kind;
      Kind := ': ' + Kind;
    end;
    if AText <> '' then
      AText := AText + '; ';
    AText := AText + Before + Safe(Item.Name) + Kind;
  end;
  if AText <> '' then
    AText := '(' + AText + ')';
  if AIsFunction then
  begin
    Kind := NameOf(AReturn, AUnit);
    if Kind = '' then
      Exit;
    AText := AText + ': ' + Kind;
  end;
  Result := True;
end;

function Conventional(AKind: TCallConv): string;
begin
  case AKind of
    ccCdecl: Result := ' cdecl;';
    ccStdCall: Result := ' stdcall;';
    ccSafeCall: Result := ' safecall;';
  else
    Result := '';
  end;
end;

{ a value of an ordinal type, as a declaration has it }
function ValueText(AType: TRttiType; AValue: Integer): string;
begin
  Result := '';
  case AType.TypeKind of
    tkInteger, tkInt64: Result := IntToStr(AValue);
    tkEnumeration: Result := GetEnumName(AType.Handle, AValue);
    tkSet: Result := SetToString(AType.Handle, AValue, True);
  end;
end;

{ ---- classes ---- }

function PropertyKey(AProperty: TRttiInstanceProperty): string;
begin
  Result := LowerCase(AProperty.Name) + '|' + IntToHex(NativeInt(AProperty.PropInfo^.GetProc), 16) + '|' + IntToHex(NativeInt(AProperty.PropInfo^.SetProc), 16);
end;

{ the address is a field that its base has }
function IsFieldOfBase(AAddress: Pointer; AType: TRttiInstanceType): Boolean;
var
  Offset: NativeUInt;
  Base: TClass;
  Field: TRttiField;
begin
  Base := AType.MetaclassType.ClassParent;
  if (NativeUInt(AAddress) shr (SizeOf(Pointer) * 8 - 8) <> $FF) or (Base = nil) then
    Exit(False);
  Offset := NativeUInt(AAddress) and (NativeUInt(-1) shr 8);
  { a class ends with a hidden pointer, and the fields of the next one begin in its place }
  Result := Offset < NativeUInt(Base.InstanceSize - SizeOf(Pointer));
  if Result then
    for Field in AType.GetDeclaredFields do
      if NativeUInt(Field.Offset) = Offset then
        Exit(False);
end;

{ one of the base's, which the class only shows: it reads or writes the base's field, or another class of that base has the same }
function IsOfBase(AProperty: TRttiInstanceProperty; AClass: TRttiInstanceType): Boolean;
var
  Other: TRttiInstanceType;
  Base: TClass;
  List: TList<TRttiInstanceType>;
begin
  Result := IsFieldOfBase(AProperty.PropInfo^.GetProc, AClass) or IsFieldOfBase(AProperty.PropInfo^.SetProc, AClass);
  if Result or not Shown.TryGetValue(PropertyKey(AProperty), List) then
    Exit;
  Base := AClass.MetaclassType.ClassParent;
  { the numbers of virtual methods are the same in classes that have nothing to do with each other }
  for Other in List do
    if (Base <> nil) and (Base <> TObject) and (Base <> TPersistent) and (Base <> TComponent) and (Other <> AClass) and
      Other.MetaclassType.InheritsFrom(Base) and not Other.MetaclassType.InheritsFrom(AClass.MetaclassType) or
      { or the base itself }
      (Other <> AClass) and AClass.MetaclassType.InheritsFrom(Other.MetaclassType) then
      Exit(True);
end;

{ the base has a virtual method in the same place }
function IsOverride(AMethod: TRttiMethod; ABase: TRttiType): Boolean;
var
  Item: TRttiMethod;
begin
  Result := False;
  if not (AMethod.DispatchKind in [dkVtable, dkDynamic]) then
    Exit;
  while ABase <> nil do
  begin
    for Item in ABase.GetDeclaredMethods do
      if SameText(Item.Name, AMethod.Name) and (Item.DispatchKind = AMethod.DispatchKind) and (Item.VirtualIndex = AMethod.VirtualIndex) then
        Exit(True);
    ABase := ABase.BaseType;
  end;
  { TComponent.Create, TObject.Destroy .. of a base that says nothing of its methods }
  if (AMethod.IsDestructor) and SameText(AMethod.Name, 'Destroy') then
    Result := True;
end;

procedure WriteMethods(AType: TRttiType; AUnit: TAsked; AVisibility: TMemberVisibility);
var
  Item, Other: TRttiMethod;
  All: TArray<TRttiMethod>;
  Text, Line, Name: string;
  Same: Integer;
begin
  All := AType.GetDeclaredMethods;
  for Item in All do
  begin
    if (Item.Visibility <> AVisibility) or (Item.DispatchKind = dkMessage) then
      Continue;
    Name := Item.Name;
    { operators, and what the compiler makes for itself }
    if (Name = '') or (Pos('&', Name) > 0) or (Pos('$', Name) > 0) or (Pos('.', Name) > 0) then
      Continue;
    if not Heading(Item.GetParameters, Item.ReturnType, Item.MethodKind in [mkFunction, mkClassFunction], AUnit, Text) then
    begin
      AUnit.Lines.Add('    // ' + Name + ': something in its heading has no name');
      Inc(AUnit.LeftOut);
      Continue;
    end;
    if Item.IsConstructor then
      Line := 'constructor '
    else if Item.IsDestructor then
      Line := 'destructor '
    else if Item.MethodKind in [mkFunction, mkClassFunction] then
      Line := 'function '
    else
      Line := 'procedure ';
    if Item.IsClassMethod then
      Line := 'class ' + Line;
    Line := Line + Safe(Name) + Text + ';';
    Same := 0;
    for Other in All do
      if SameText(Other.Name, Name) then
        Inc(Same);
    if Same > 1 then
      Line := Line + ' overload;';
    if AType is TRttiInstanceType then
    begin
      if IsOverride(Item, AType.BaseType) then
        Line := Line + ' override;'
      else if Item.DispatchKind = dkVtable then
        Line := Line + ' virtual;'
      else if Item.DispatchKind = dkDynamic then
        Line := Line + ' dynamic;';
    end;
    if Item.IsStatic and Item.IsClassMethod then
      Line := Line + ' static;';
    AUnit.Lines.Add('    ' + Line + Conventional(Item.CallingConvention));
  end;
end;

procedure WriteProperties(AType: TRttiInstanceType; AUnit: TAsked; AVisibility: TMemberVisibility);
var
  Item: TRttiProperty;
  Own: TRttiInstanceProperty;
  Indexed: TRttiIndexedProperty;
  Kind, Line, Text: string;
begin
  for Item in AType.GetDeclaredProperties do
  begin
    if (Item.Visibility <> AVisibility) or not (Item is TRttiInstanceProperty) then
      Continue;
    Own := TRttiInstanceProperty(Item);
    Line := '    property ' + Safe(Item.Name);
    if not IsOfBase(Own, AType) then
    begin
      Kind := NameOf(Item.PropertyType, AUnit);
      if Kind = '' then
      begin
        AUnit.Lines.Add('    // ' + Item.Name + ': its type has no name');
        Inc(AUnit.LeftOut);
        Continue;
      end;
      Line := Line + ': ' + Kind;
      if Item.IsReadable then
        Line := Line + ' read F' + Item.Name;
      if Item.IsWritable then
        { by a method or into a field: an object of its own, or one it points at }
        if NativeUInt(Own.PropInfo^.SetProc) shr (SizeOf(Pointer) * 8 - 8) = $FF then
          Line := Line + ' write F' + Item.Name
        else
          Line := Line + ' write Set' + Item.Name;
    end;
    if (Own.Default <> Low(Integer)) and (AVisibility = mvPublished) and (Item.PropertyType <> nil) then
    begin
      Text := ValueText(Item.PropertyType, Own.Default);
      if Text <> '' then
        Line := Line + ' default ' + Text;
    end;
    AUnit.Lines.Add(Line + ';');
  end;
  for Indexed in AType.GetDeclaredIndexedProperties do
  begin
    if Indexed.Visibility <> AVisibility then
      Continue;
    { its parameters are those of the method behind it }
    Kind := NameOf(Indexed.PropertyType, AUnit);
    Text := '';
    if (Kind <> '') and (Indexed.ReadMethod <> nil) and Heading(Indexed.ReadMethod.GetParameters, nil, False, AUnit, Text) and (Text <> '') then
      Line := '    property ' + Safe(Indexed.Name) + '[' + Copy(Text, 2, Length(Text) - 2) + ']: ' + Kind + ' read Get' + Indexed.Name
    else
    begin
      AUnit.Lines.Add('    // ' + Indexed.Name + '[]: something in it has no name');
      Inc(AUnit.LeftOut);
      Continue;
    end;
    if Indexed.IsWritable then
      Line := Line + ' write Set' + Indexed.Name;
    Line := Line + ';';
    if Indexed.IsDefault then
      Line := Line + ' default;';
    AUnit.Lines.Add(Line);
  end;
end;

procedure WriteFields(AType: TRttiType; AUnit: TAsked; AVisibility: TMemberVisibility);
var
  Item: TRttiField;
  Kind: string;
begin
  for Item in AType.GetDeclaredFields do
    if Item.Visibility = AVisibility then
    begin
      Kind := NameOf(Item.FieldType, AUnit);
      if Kind <> '' then
        AUnit.Lines.Add('    ' + Safe(Item.Name) + ': ' + Kind + ';')
      else
      begin
        AUnit.Lines.Add('    // ' + Item.Name + ': its type has no name');
        Inc(AUnit.LeftOut);
      end;
    end;
end;

procedure WriteClass(AType: TRttiInstanceType; AUnit: TAsked);
const
  Names: array[TMemberVisibility] of string = ('private', 'protected', 'public', 'published');
var
  Visibility: TMemberVisibility;
  Line: string;
  Start: Integer;
begin
  Line := '  ' + AType.Name + ' = class';
  if (AType.BaseType <> nil) and (NameOf(AType.BaseType, AUnit) <> '') then
    Line := Line + '(' + NameOf(AType.BaseType, AUnit) + ')';
  AUnit.Lines.Add(Line);
  for Visibility := mvProtected to mvPublished do
  begin
    Start := AUnit.Lines.Add('  ' + Names[Visibility]);
    WriteFields(AType, AUnit, Visibility);
    WriteMethods(AType, AUnit, Visibility);
    WriteProperties(AType, AUnit, Visibility);
    if AUnit.Lines.Count = Start + 1 then
      AUnit.Lines.Delete(Start);
  end;
  AUnit.Lines.Add('  end;');
end;

{ ---- the other types ---- }

procedure WriteType(AType: TRttiType; AUnit: TAsked); forward;

{ a type of the same unit goes first }
procedure Before(AType: TRttiType; AUnit: TAsked);
begin
  if (AType <> nil) and not (AType is TRttiInstanceType) and not (AType is TRttiInterfaceType) and (AUnit.Types.IndexOf(AType) >= 0) then
    WriteType(AType, AUnit);
end;

procedure WriteType(AType: TRttiType; AUnit: TAsked);
var
  Line, Text: string;
  I: Integer;
  Ordinal: TRttiOrdinalType;
  Field: TRttiField;
  Parameter: TRttiParameter;
  Method: TRttiMethod;
begin
  if AUnit.Done.IndexOf(AType.Name) >= 0 then
    Exit;
  AUnit.Done.Add(AType.Name);
  Line := '  ' + AType.Name + ' = ';
  if AType is TRttiInstanceType then
  begin
    if (AType.BaseType <> nil) and (AUnit.Types.IndexOf(AType.BaseType) >= 0) then
      WriteType(AType.BaseType, AUnit);
    WriteClass(TRttiInstanceType(AType), AUnit);
  end
  else if AType is TRttiInterfaceType then
  begin
    if (AType.BaseType <> nil) and (AUnit.Types.IndexOf(AType.BaseType) >= 0) then
      WriteType(AType.BaseType, AUnit);
    Text := '';
    if AType.BaseType <> nil then
      Text := NameOf(AType.BaseType, AUnit);
    if Text <> '' then
      Text := '(' + Text + ')';
    AUnit.Lines.Add(Line + 'interface' + Text);
    if TRttiInterfaceType(AType).GUID <> TGUID.Empty then
      AUnit.Lines.Add('    [''' + GUIDToString(TRttiInterfaceType(AType).GUID) + ''']');
    if Length(AType.GetDeclaredMethods) = 0 then
    begin
      { only of an interface compiled with $M+ }
      AUnit.Lines.Add('    // its methods, if it has any, cannot be asked for');
      Inc(AUnit.LeftOut);
    end;
    for Method in AType.GetDeclaredMethods do
      if Heading(Method.GetParameters, Method.ReturnType, Method.MethodKind = mkFunction, AUnit, Text) then
      begin
        if Method.MethodKind = mkFunction then
          AUnit.Lines.Add('    function ' + Safe(Method.Name) + Text + ';' + Conventional(Method.CallingConvention))
        else
          AUnit.Lines.Add('    procedure ' + Safe(Method.Name) + Text + ';' + Conventional(Method.CallingConvention));
      end;
    AUnit.Lines.Add('  end;');
  end
  else if AType is TRttiSetType then
  begin
    Before(TRttiSetType(AType).ElementType, AUnit);
    Text := NameOf(TRttiSetType(AType).ElementType, AUnit);
    if (Text = '') and (TRttiSetType(AType).ElementType is TRttiEnumerationType) then
      { set of (a, b, c) }
      for I := TRttiOrdinalType(TRttiSetType(AType).ElementType).MinValue to TRttiOrdinalType(TRttiSetType(AType).ElementType).MaxValue do
      begin
        if Text <> '' then
          Text := Text + ', ';
        Text := Text + GetEnumName(TRttiSetType(AType).ElementType.Handle, I);
      end;
    if Pos(',', Text) > 0 then
      Text := '(' + Text + ')';
    if Text <> '' then
      AUnit.Lines.Add(Line + 'set of ' + Text + ';')
    else
      Inc(AUnit.LeftOut);
  end
  else if AType is TRttiOrdinalType then
  begin
    Ordinal := TRttiOrdinalType(AType);
    if (AType is TRttiEnumerationType) and (TRttiEnumerationType(AType).UnderlyingType = AType) then
    begin
      for I := Ordinal.MinValue to Ordinal.MaxValue do
      begin
        if I > Ordinal.MinValue then
          Text := Text + ', ';
        Text := Text + Safe(GetEnumName(AType.Handle, I));
      end;
      AUnit.Lines.Add(Line + '(' + Text + ');');
    end
    else if AType is TRttiEnumerationType then
    begin
      Before(TRttiEnumerationType(AType).UnderlyingType, AUnit);
      if NameOf(TRttiEnumerationType(AType).UnderlyingType, AUnit) <> '' then
        AUnit.Lines.Add(Line + GetEnumName(TRttiEnumerationType(AType).UnderlyingType.Handle, Ordinal.MinValue) + '..' +
          GetEnumName(TRttiEnumerationType(AType).UnderlyingType.Handle, Ordinal.MaxValue) + ';');
    end
    else if (Ordinal.OrdType = otSLong) and (Ordinal.MinValue = Low(Integer)) and (Ordinal.MaxValue = High(Integer)) then
      AUnit.Lines.Add(Line + 'type Integer;')
    else if Ordinal.OrdType = otULong then
      AUnit.Lines.Add(Line + 'type Cardinal;')
    else if AType.TypeKind = tkInteger then
      AUnit.Lines.Add(Line + IntToStr(Ordinal.MinValue) + '..' + IntToStr(Ordinal.MaxValue) + ';')
    else
      AUnit.Lines.Add(Line + 'type Char;');
  end
  else if AType is TRttiInvokableType then
  begin
    for Parameter in TRttiInvokableType(AType).GetParameters do
      Before(Parameter.ParamType, AUnit);
    Before(TRttiInvokableType(AType).ReturnType, AUnit);
    if Heading(TRttiInvokableType(AType).GetParameters, TRttiInvokableType(AType).ReturnType, TRttiInvokableType(AType).ReturnType <> nil, AUnit, Text) then
    begin
      if TRttiInvokableType(AType).ReturnType <> nil then
        Line := Line + 'function' + Text
      else
        Line := Line + 'procedure' + Text;
      if AType is TRttiMethodType then
        Line := Line + ' of object';
      AUnit.Lines.Add(Line + ';' + Conventional(TRttiInvokableType(AType).CallingConvention));
    end
    else
    begin
      AUnit.Lines.Add('  // ' + AType.Name + ': something in its heading has no name');
      Inc(AUnit.LeftOut);
    end;
  end
  else if AType is TRttiClassRefType then
  begin
    Text := NameOf(TRttiClassRefType(AType).InstanceType, AUnit);
    if Text <> '' then
      AUnit.Lines.Add(Line + 'class of ' + Text + ';');
  end
  else if AType is TRttiDynamicArrayType then
  begin
    Before(TRttiDynamicArrayType(AType).ElementType, AUnit);
    Text := NameOf(TRttiDynamicArrayType(AType).ElementType, AUnit);
    if Text <> '' then
      AUnit.Lines.Add(Line + 'array of ' + Text + ';');
  end
  else if AType is TRttiArrayType then
  begin
    Before(TRttiArrayType(AType).ElementType, AUnit);
    Text := NameOf(TRttiArrayType(AType).ElementType, AUnit);
    if Text <> '' then
      AUnit.Lines.Add(Line + 'array[0..' + IntToStr(TRttiArrayType(AType).TotalElementCount - 1) + '] of ' + Text + ';');
  end
  else if AType is TRttiRecordType then
  begin
    for Field in AType.GetDeclaredFields do
      Before(Field.FieldType, AUnit);
    AUnit.Lines.Add(Line + 'record');
    WriteFields(AType, AUnit, mvPublic);
    WriteMethods(AType, AUnit, mvPublic);
    AUnit.Lines.Add('  end;');
  end
  else if AType is TRttiPointerType then
  begin
    Text := NameOf(TRttiPointerType(AType).ReferredType, AUnit);
    if Text <> '' then
      AUnit.Lines.Add(Line + '^' + Text + ';')
    else
      AUnit.Lines.Add(Line + 'type Pointer;');
  end
  else if AType.TypeKind in [tkUString, tkLString, tkWString] then
    AUnit.Lines.Add(Line + 'type string;')
  else if AType.TypeKind = tkFloat then
    AUnit.Lines.Add(Line + 'type Double;')
  else if AType.TypeKind = tkInt64 then
    AUnit.Lines.Add(Line + 'type Int64;')
  else
    Inc(AUnit.LeftOut);
end;

procedure WriteUnit(AUnit: TAsked; const AFolder: string);
var
  Item: TRttiType;
  Text: TStringList;
  I: Integer;
begin
  AUnit.Types.Sort(TComparer<TRttiType>.Construct(
    function(const ALeft, ARight: TRttiType): Integer
    begin
      Result := CompareText(ALeft.Name, ARight.Name);
    end));
  { a class may be named before it is there }
  for Item in AUnit.Types do
    if Item is TRttiInstanceType then
      AUnit.Lines.Add('  ' + Item.Name + ' = class;')
    else if Item is TRttiInterfaceType then
      AUnit.Lines.Add('  ' + Item.Name + ' = interface;');
  for Item in AUnit.Types do
    if not (Item is TRttiInstanceType) and not (Item is TRttiInterfaceType) then
      WriteType(Item, AUnit);
  for Item in AUnit.Types do
    WriteType(Item, AUnit);

  Text := TStringList.Create;
  try
    Text.Add('{ asked of Delphi by lumi migrate: what a library without a source declares. Its functions outside of classes and its');
    Text.Add('  constants cannot be asked for: add those the application uses }');
    Text.Add('unit ' + AUnit.Name + ';');
    Text.Add('');
    Text.Add('interface');
    Text.Add('');
    if AUnit.Needs.Count > 0 then
    begin
      Text.Add('uses');
      for I := 0 to AUnit.Needs.Count - 1 do
        if I < AUnit.Needs.Count - 1 then
          Text.Add('  ' + AUnit.Needs[I] + ',')
        else
          Text.Add('  ' + AUnit.Needs[I] + ';');
      Text.Add('');
    end;
    if AUnit.Lines.Count > 0 then
      Text.Add('type');
    Text.AddStrings(AUnit.Lines);
    Text.Add('');
    Text.Add('implementation');
    Text.Add('');
    Text.Add('end.');
    Text.SaveToFile(AFolder + AUnit.Name + '.pas', TEncoding.UTF8);
  finally
    Text.Free;
  end;
end;

procedure Ask(const AFolder: string);
var
  Item: TRttiType;
  Name, Key: string;
  Asked: TAsked;
  Property_: TRttiProperty;
  List: TList<TRttiInstanceType>;
begin
  for Item in Context.GetTypes do
  begin
    if Item is TRttiInstanceType then
      for Property_ in Item.GetDeclaredProperties do
        if Property_ is TRttiInstanceProperty then
        begin
          Key := PropertyKey(TRttiInstanceProperty(Property_));
          if not Shown.TryGetValue(Key, List) then
          begin
            List := TList<TRttiInstanceType>.Create;
            Shown.Add(Key, List);
          end;
          List.Add(TRttiInstanceType(Item));
        end;
    Name := UnitOf(Item);
    if IsOfDelphi(Name) or (Pos('<', Item.Name) > 0) or (Pos(':', Item.Name) > 0) or (Pos('.', Item.Name) > 0) or
      { a type within a class }
      (Context.FindType(Name) <> nil) then
      Continue;
    if not Units.TryGetValue(LowerCase(Name), Asked) then
    begin
      Asked := TAsked.Create;
      Asked.Name := Name;
      Asked.Types := TList<TRttiType>.Create;
      Asked.Needs := TStringList.Create;
      Asked.Done := TStringList.Create;
      Asked.Lines := TStringList.Create;
      Units.Add(LowerCase(Name), Asked);
    end;
    Asked.Types.Add(Item);
  end;
  for Asked in Units.Values do
  begin
    WriteUnit(Asked, AFolder);
    Writeln(Format('  %s: %d types, %d members left out', [Asked.Name, Asked.Types.Count, Asked.LeftOut]));
  end;
  Writeln(Format('%d units in %s', [Units.Count, AFolder]));
end;

{ beside this file: the program itself is in a folder like Win32\Debug }
function Folder: string;
var
  Place: string;
begin
  if ParamCount > 0 then
    Exit(IncludeTrailingPathDelimiter(ExpandFileName(ParamStr(1))));
  Place := ExtractFilePath(ParamStr(0));
  while (Length(Place) > 3) and not FileExists(Place + 'AskDelphi.dpr') do
    Place := ExtractFilePath(ExcludeTrailingPathDelimiter(Place));
  if not FileExists(Place + 'AskDelphi.dpr') then
    Place := ExtractFilePath(ParamStr(0));
  Result := Place + 'interfaces\';
end;

begin
  Units := TObjectDictionary<string, TAsked>.Create([doOwnsValues]);
  Shown := TObjectDictionary<string, TList<TRttiInstanceType>>.Create([doOwnsValues]);
  try
    Context := TRttiContext.Create;
    ForceDirectories(Folder);
    Ask(Folder);
  except
    on Problem: Exception do
    begin
      Writeln('AskDelphi: ' + Problem.ClassName + ': ' + Problem.Message);
      ExitCode := 1;
    end;
  end;
  { started from Delphi: the window stays }
  if ParamCount = 0 then
    Readln;
end.
