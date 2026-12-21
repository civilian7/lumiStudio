unit System.TypInfoExt;

{ What the units that read objects by RTTI share (System.Settings,
  System.CommandLine): attributes, string properties as Unicode. }

interface

uses
  SysUtils, TypInfo;

type
  TAttributeClass = class of TCustomAttribute;

{ the first attribute of AClass in ATable, or nil; the caller frees it }
function FindAttribute(ATable: PAttributeTable; AClass: TAttributeClass): TCustomAttribute;
function HasAttribute(ATable: PAttributeTable; AClass: TAttributeClass): Boolean;
{ a string property as Unicode, whatever its string type (TypInfo's
  GetStrProp/SetStrProp go through AnsiString) }
function GetTextProp(AObject: TObject; AProp: PPropInfo): string;
procedure SetTextProp(AObject: TObject; AProp: PPropInfo; const AValue: string);
{ the names of an enumeration's values }
function EnumNames(AType: PTypeInfo): TStringArray;

implementation

function FindAttribute(ATable: PAttributeTable; AClass: TAttributeClass): TCustomAttribute;
begin
  if ATable <> nil then
    for var Index := 0 to ATable^.AttributeCount - 1 do
    begin
      var Attribute := GetAttribute(ATable, Index);
      if Attribute is AClass then
        Exit(Attribute);
      Attribute.Free;
    end;
  Result := nil;
end;

function HasAttribute(ATable: PAttributeTable; AClass: TAttributeClass): Boolean;
begin
  var Attribute := FindAttribute(ATable, AClass);
  Result := Assigned(Attribute);
  Attribute.Free;
end;

function GetTextProp(AObject: TObject; AProp: PPropInfo): string;
begin
  case AProp^.PropType^.Kind of
    tkUString: Result := string(GetUnicodeStrProp(AObject, AProp));
    tkWString: Result := string(GetWideStrProp(AObject, AProp));
  else
    Result := string(UTF8Decode(GetStrProp(AObject, AProp)));
  end;
end;

procedure SetTextProp(AObject: TObject; AProp: PPropInfo; const AValue: string);
begin
  case AProp^.PropType^.Kind of
    tkUString: SetUnicodeStrProp(AObject, AProp, UnicodeString(AValue));
    tkWString: SetWideStrProp(AObject, AProp, WideString(AValue));
  else
    SetStrProp(AObject, AProp, UTF8Encode(AValue));
  end;
end;

function EnumNames(AType: PTypeInfo): TStringArray;
begin
  Result := nil;
  var TypeData := GetTypeData(AType);
  for var Value := TypeData^.MinValue to TypeData^.MaxValue do
    Result += [GetEnumName(AType, Value)];
end;

end.
