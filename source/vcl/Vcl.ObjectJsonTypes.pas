unit Vcl.ObjectJsonTypes;

{ The visual library's types for System.ObjectJson (an object's published properties as JSON): a TColor is written
  as a color, not as a number.

    $00C08040 (blue $C0, green $80, red $40)   "#4080C0"
    a system color, clNone, clDefault          "clBtnFace", "clNone", "clDefault" (not a fixed color: its name)
    anything else with the high byte set       "#AARRGGBB", the high byte first

  Read: "#RGB", "#RRGGBB", "#AARRGGBB", an identifier ("clRed", "clBtnFace"), Delphi's "$00BBGGRR", a CSS color
  that is opaque ("red", "rgb(64 128 192)", "oklch(...)", a system color name), or the number itself.

  Vcl.Graphics uses this unit, so whatever has a TColor property has it registered; a program that loads the
  library some other way calls RegisterObjectJsonTypes. (TCustomControl's update scope - BeginUpdate and EndUpdate
  around Apply - is registered by Vcl.Controls.) }

interface

{$REGION 'uses'}
uses
  System.UITypes;
{$ENDREGION}

{ once; calling it again does nothing }
procedure RegisterObjectJsonTypes;

function ColorToJsonText(AColor: TColor): string;
function TryJsonTextToColor(const AText: string; out AColor: TColor): Boolean;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.TypInfo,
  System.Json,
  System.ObjectJson,
  Vcl.Styles,
  Vcl.Graphics;
{$ENDREGION}

type
  TColorJsonConverter = class(TJsonTypeConverter)
  public
    function SchemaKind: string; override;
    function Expected: string; override;
    procedure Save(AObject: TObject; AProp: PPropInfo; AJson: TJsonObject; const AKey: string); override;
    function Apply(AObject: TObject; AProp: PPropInfo; AValue: PJsonDataValue; ACheckOnly: Boolean): Boolean; override;
  end;

var
  ColorConverter: TColorJsonConverter;

function ColorToJsonText(AColor: TColor): string;
begin
  var Bits := Cardinal(AColor);
  if Bits shr 24 = 0 then
    Exit(Format('#%.2X%.2X%.2X', [Bits and $FF, (Bits shr 8) and $FF, (Bits shr 16) and $FF]));
  if not ColorToIdent(Longint(AColor), Result) then
    Result := Format('#%.2X%.2X%.2X%.2X', [Bits shr 24, Bits and $FF, (Bits shr 8) and $FF, (Bits shr 16) and $FF]);
end;

function TryJsonTextToColor(const AText: string; out AColor: TColor): Boolean;
var
  Digits: Cardinal;
  Code: Integer;
  Ident: Longint;
begin
  AColor := 0;
  var Source := Trim(AText);
  if Source = '' then
    Exit(False);
  if Source[1] = '#' then
  begin
    var Hex := Copy(Source, 2, MaxInt);
    { "#RGB": each digit twice }
    if Length(Hex) = 3 then
      Hex := Hex[1] + Hex[1] + Hex[2] + Hex[2] + Hex[3] + Hex[3];
    if (Length(Hex) <> 6) and (Length(Hex) <> 8) then
      Exit(False);
    for var I := 1 to Length(Hex) do
      if not CharInSet(Hex[I], ['0'..'9', 'a'..'f', 'A'..'F']) then
        Exit(False);
    Val('$' + Hex, Digits, Code);
    if Code <> 0 then
      Exit(False);
    { AARRGGBB -> AABBGGRR }
    AColor := TColor((Digits and $FF000000) or ((Digits and $FF) shl 16) or (Digits and $FF00) or
      ((Digits shr 16) and $FF));
    Exit(True);
  end;
  if IdentToColor(Source, Ident) then
  begin
    AColor := TColor(Ident);
    Exit(True);
  end;
  if Source[1] = '$' then
  begin
    Val(Source, Digits, Code);
    if Code = 0 then
      AColor := TColor(Digits);
    Exit(Code = 0);
  end;
  { a CSS color; a TColor has no opacity, so only an opaque one }
  try
    var Css := CssColor(Source);
    Result := Css.A >= 1;
    if Result then
      AColor := TColor(((Css.Rgb and $FF) shl 16) or (Css.Rgb and $FF00) or ((Css.Rgb shr 16) and $FF));
  except
    on EConvertError do
      Result := False;
  end;
end;

function TColorJsonConverter.SchemaKind: string;
begin
  Result := 'color';
end;

function TColorJsonConverter.Expected: string;
begin
  Result := 'a color ("#RRGGBB", "clBtnFace", a CSS color)';
end;

procedure TColorJsonConverter.Save(AObject: TObject; AProp: PPropInfo; AJson: TJsonObject; const AKey: string);
begin
  AJson.S[AKey] := ColorToJsonText(TColor(GetOrdProp(AObject, AProp)));
end;

function TColorJsonConverter.Apply(AObject: TObject; AProp: PPropInfo; AValue: PJsonDataValue;
  ACheckOnly: Boolean): Boolean;
var
  Color: TColor;
begin
  Color := 0;
  if AValue^.IsNull then
    Exit(False);
  case AValue^.Typ of
    jdtString:
      Result := TryJsonTextToColor(AValue^.Value, Color);
    jdtInt, jdtLong:
      begin
        { the number as it is: a TColor's 32 bits, written signed or unsigned }
        var Number := AValue^.LongValue;
        Result := (Number >= Low(Longint)) and (Number <= High(Cardinal));
        if Result then
          Color := TColor(Cardinal(Number and $FFFFFFFF));
      end;
  else
    Result := False;
  end;
  if Result and not ACheckOnly then
    SetOrdProp(AObject, AProp, Color);
end;

procedure RegisterObjectJsonTypes;
begin
  if Assigned(ColorConverter) then
    Exit;
  ColorConverter := TColorJsonConverter.Create;
  TObjectJson.RegisterType(TypeInfo(TColor), ColorConverter);
end;

initialization
  RegisterObjectJsonTypes;

finalization
  { the converter is this package's code: taken back before it goes }
  if Assigned(ColorConverter) then
  begin
    TObjectJson.UnregisterType(TypeInfo(TColor));
    FreeAndNil(ColorConverter);
  end;

end.
