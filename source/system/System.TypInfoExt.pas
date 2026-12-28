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
{ a string property as Unicode, whatever its string type; an AnsiString's bytes
  are taken and written as UTF-8 (TypInfo's GetStrProp/SetStrProp go by its code page) }
function GetTextProp(AObject: TObject; AProp: PPropInfo): string;
procedure SetTextProp(AObject: TObject; AProp: PPropInfo; const AValue: string);
{ a floating property as the text a file keeps: it reads back as the same value. A Single is written as the Single it is
  (0.1, not 0.100000001490116), a Currency with all its digits }
function GetFloatText(AObject: TObject; AProp: PPropInfo; const ASettings: TFormatSettings): string;
{ False: AText is no number, and the property stays }
function TrySetFloatText(AObject: TObject; AProp: PPropInfo; const AText: string; const ASettings: TFormatSettings): Boolean;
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
    Result := string(UTF8Decode(GetAnsiStrProp(AObject, AProp)));
  end;
end;

procedure SetTextProp(AObject: TObject; AProp: PPropInfo; const AValue: string);
begin
  case AProp^.PropType^.Kind of
    tkUString: SetUnicodeStrProp(AObject, AProp, UnicodeString(AValue));
    tkWString: SetWideStrProp(AObject, AProp, WideString(AValue));
  else
    SetAnsiStrProp(AObject, AProp, UTF8Encode(AValue));
  end;
end;

function GetFloatText(AObject: TObject; AProp: PPropInfo; const ASettings: TFormatSettings): string;
begin
  case GetTypeData(AProp^.PropType)^.FloatType of
    ftCurr:
      Exit(CurrToStr(GetCurrencyProp(AObject, AProp), ASettings));
    ftSingle:
      begin
        var Short: Single := GetFloatProp(AObject, AProp);
        Result := Short.ToString(ASettings);
        { it is read as a Double, which is rounded once more }
        var Back: Double;
        if (Short <> 0) and TryStrToFloat(Result, Back, ASettings) and (Single(Back) = Short) then
          Exit;
      end;
  end;
  Result := FloatToStoredStr(GetFloatProp(AObject, AProp), ASettings);
end;

function TrySetFloatText(AObject: TObject; AProp: PPropInfo; const AText: string; const ASettings: TFormatSettings): Boolean;
begin
  var Amount: Currency;
  if (GetTypeData(AProp^.PropType)^.FloatType = ftCurr) and TryStrToCurr(AText, Amount, ASettings) then
  begin
    SetCurrencyProp(AObject, AProp, Amount);
    Exit(True);
  end;
  var Value: Double;
  Result := TryStrToFloat(AText, Value, ASettings);
  if Result then
    SetFloatProp(AObject, AProp, Value);
end;

function EnumNames(AType: PTypeInfo): TStringArray;
begin
  Result := nil;
  var TypeData := GetTypeData(AType);
  for var Value := TypeData^.MinValue to TypeData^.MaxValue do
    Result += [GetEnumName(AType, Value)];
end;

end.
