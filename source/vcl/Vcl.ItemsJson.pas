/// <summary>Reads a list of names and values from JSON: shared by <c>LoadFromJson</c> of combo boxes and list boxes.</summary>
/// <remarks>
///   <para>There are two shapes: <c>["가","나"]</c> and <c>[{"name":"가","value":"1","icon":"star"}]</c>. Key names can
///   be chosen and are case-sensitive. Other keys are ignored.</para>
///   <list type="bullet">
///     <item>Name: string or number. An exception if the key is missing or <c>null</c>. An empty string is fine.</item>
///     <item>Value: string, number, true/false. <c>null</c> is an empty string. If the key is missing the name becomes
///       the value. But if the value key was set to other than the default (<c>value</c>), it is an exception — so a
///       mistyped key does not store names as values.</item>
///     <item>Icon: string. No icon if missing or <c>null</c>.</item>
///   </list>
///   <para>Numbers read from text stay as written (<c>1.50</c>, a twenty-digit integer). An already read
///   <c>TJsonArray</c> no longer has the written characters, so the number's value is written, and a large number that
///   cannot be held exactly is an exception.</para>
/// </remarks>
unit Vcl.ItemsJson;

interface

{$REGION 'uses'}
uses
  System.Generics.Collections,
  System.Json;
{$ENDREGION}

const
  DefaultNameKey = 'name';
  DefaultValueKey = 'value';
  DefaultIconKey = 'icon';

type
  TJsonListItem = record
    Caption: string;
    Value: string;
    IconName: string;
  end;
  TJsonListItems = TArray<TJsonListItem>;

  { Where the items chosen before are in a new list. The items are added in the list's order. }
  TReloadedItems = class
  private
    FByValue: TDictionary<string, Integer>;
    FByBoth: TDictionary<string, Integer>;
    FCount: Integer;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Add(const ACaption, AValue: string);
    { the item with the value - of several, the one with the caption too; -1 when there is none }
    function Find(const ACaption, AValue: string): Integer;
    { the same, for an item of a list without values: its caption stands for its value }
    function FindPlain(const ACaption: string): Integer;
  end;

/// <summary>Reads JSON text. <c>EJsonParserException</c> on bad syntax, <c>EJsonException</c> on a wrong shape.</summary>
function ParseListItems(const AJson, ANameKey, AValueKey, AIconKey: string): TJsonListItems; overload;
/// <summary>Builds from an already read array. The array stays the caller's.</summary>
function ParseListItems(AItems: TJsonArray; const ANameKey, AValueKey, AIconKey: string): TJsonListItems; overload;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.ObjectJson;   { JsonValueSummary }
{$ENDREGION}

resourcestring
  SItemsJsonNotArray = '목록은 JSON 배열이어야 합니다';
  SItemsJsonShape = '%d번째 항목은 문자열이나 객체여야 합니다: %s';
  SItemsJsonNoName = '%d번째 항목에 이름이 없습니다(키: %s)';
  SItemsJsonNoValue = '%d번째 항목에 값이 없습니다(키: %s)';
  SItemsJsonBadName = '%d번째 항목의 이름은 문자열이나 숫자여야 합니다: %s';
  SItemsJsonBadValue = '%d번째 항목의 값은 문자열, 숫자, 참/거짓 가운데 하나여야 합니다: %s';
  SItemsJsonBadIcon = '%d번째 항목의 아이콘은 문자열이어야 합니다: %s';
  SItemsJsonBigNumber = '%d번째 항목의 숫자가 너무 커서 정확히 읽을 수 없습니다. 문자열로 적으세요: %s';

const
  NumberTypes = [jdtInt, jdtLong, jdtULong, jdtFloat];

  { from here on a Double no longer holds every whole number }
  DoubleWholeLimit = 9007199254740992.0;

{ ---- TReloadedItems ---- }

constructor TReloadedItems.Create;
begin
  inherited Create;
  FByValue := TDictionary<string, Integer>.Create;
  FByBoth := TDictionary<string, Integer>.Create;
end;

destructor TReloadedItems.Destroy;
begin
  FByBoth.Free;
  FByValue.Free;
  inherited Destroy;
end;

procedure TReloadedItems.Add(const ACaption, AValue: string);
begin
  { the first of several stays }
  FByValue.TryAdd(AValue, FCount);
  FByBoth.TryAdd(AValue + #0 + ACaption, FCount);
  FCount += 1;
end;

function TReloadedItems.Find(const ACaption, AValue: string): Integer;
begin
  if not FByBoth.TryGetValue(AValue + #0 + ACaption, Result) and not FByValue.TryGetValue(AValue, Result) then
    Result := -1;
end;

function TReloadedItems.FindPlain(const ACaption: string): Integer;
begin
  if not FByBoth.TryGetValue(#0 + ACaption, Result) and not FByValue.TryGetValue(ACaption, Result) then
    Result := -1;
end;

{ ---- reading ---- }

{ The JSON text with every number as a string: what was written, which a parsed number no longer says ("1.50", twenty
  digits). The text has been parsed, so outside a string a digit or a minus begins a number. }
function NumbersQuoted(const AJson: string): string;
begin
  var Output := autofree TStringBuilder.Create(Length(AJson) + 64);
  var Position := 1;
  while Position <= Length(AJson) do
  begin
    var Start := Position;
    case AJson[Position] of
      '"':
        begin
          Position += 1;
          while (Position <= Length(AJson)) and (AJson[Position] <> '"') do
            Position += if AJson[Position] = '\' then 2 else 1;
          Position += 1;
          Output.Append(Copy(AJson, Start, Position - Start));
        end;
      '-', '0'..'9':
        begin
          while (Position <= Length(AJson)) and CharInSet(AJson[Position], ['0'..'9', '+', '-', '.', 'e', 'E']) do
            Position += 1;
          Output.Append('"').Append(Copy(AJson, Start, Position - Start)).Append('"');
        end;
    else
      Output.Append(AJson[Position]);
      Position += 1;
    end;
  end;
  Result := Output.ToString;
end;

function HasNumber(AItems: TJsonArray): Boolean;
begin
  for var I := 0 to AItems.Count - 1 do
  begin
    var Element := AItems.Items[I];
    if Element^.IsNull then
      Continue;
    if Element^.Typ in NumberTypes then
      Exit(True);
    if Element^.Typ = jdtObject then
      for var J := 0 to Element^.ObjectValue.Count - 1 do
        if Element^.ObjectValue.Items[J]^.Typ in NumberTypes then
          Exit(True);
  end;
  Result := False;
end;

{ AWritten: the same value with its number as a string; nil when only the value is known }
function ScalarText(AValue, AWritten: PJsonDataValue; ANumber: Integer): string;
begin
  if AValue^.Typ = jdtBool then
    Exit(if AValue^.BoolValue then 'true' else 'false');
  if AValue^.Typ <> jdtFloat then
    Exit(if Assigned(AWritten) then AWritten^.Value else AValue^.Value);
  if Assigned(AWritten) then
    Exit(AWritten^.Value);

  if Abs(AValue^.FloatValue) >= DoubleWholeLimit then
    raise EJsonException.CreateFmt(SItemsJsonBigNumber, [ANumber, JsonValueSummary(AValue)]);
  { as JSON writes it: Value follows the thread's format settings }
  var Holder := autofree TJsonPrimitiveValue.Create;
  Holder.Item^.Assign(AValue);
  Result := Holder.ToJSON;
end;

function BuildListItems(AItems, AWritten: TJsonArray; const ANameKey, AValueKey, AIconKey: string): TJsonListItems;

  function Member(AObject: TJsonObject; const AKey: string): PJsonDataValue;
  begin
    var Place := AObject.IndexOf(AKey);
    Result := if Place >= 0 then AObject.Items[Place] else nil;
  end;

  function CaptionOf(AValue, AWrittenValue: PJsonDataValue; ANumber: Integer): string;
  begin
    if AValue^.IsNull or not ((AValue^.Typ = jdtString) or (AValue^.Typ in NumberTypes)) then
      raise EJsonException.CreateFmt(SItemsJsonBadName, [ANumber, JsonValueSummary(AValue)]);
    Result := ScalarText(AValue, AWrittenValue, ANumber);
  end;

begin
  Result := nil;
  SetLength(Result, AItems.Count);
  for var I := 0 to AItems.Count - 1 do
  begin
    var Element := AItems.Items[I];
    var WrittenElement: PJsonDataValue := if Assigned(AWritten) then AWritten.Items[I] else nil;
    if not Element^.IsNull and ((Element^.Typ = jdtString) or (Element^.Typ in NumberTypes)) then
    begin
      Result[I].Caption := CaptionOf(Element, WrittenElement, I + 1);
      Result[I].Value := Result[I].Caption;
      Continue;
    end;
    if Element^.IsNull or (Element^.Typ <> jdtObject) then
      raise EJsonException.CreateFmt(SItemsJsonShape, [I + 1, JsonValueSummary(Element)]);

    var Source := Element^.ObjectValue;
    var WrittenSource: TJsonObject := if Assigned(WrittenElement) then WrittenElement^.ObjectValue else nil;
    var CaptionValue := Member(Source, ANameKey);
    if (CaptionValue = nil) or CaptionValue^.IsNull then
      raise EJsonException.CreateFmt(SItemsJsonNoName, [I + 1, ANameKey]);
    Result[I].Caption := CaptionOf(CaptionValue,
      if Assigned(WrittenSource) then Member(WrittenSource, ANameKey) else nil, I + 1);

    var CodeValue := Member(Source, AValueKey);
    if CodeValue = nil then
    begin
      if AValueKey <> DefaultValueKey then
        raise EJsonException.CreateFmt(SItemsJsonNoValue, [I + 1, AValueKey]);
      Result[I].Value := Result[I].Caption;
    end
    else if not CodeValue^.IsNull then
    begin
      if CodeValue^.Typ in [jdtArray, jdtObject] then
        raise EJsonException.CreateFmt(SItemsJsonBadValue, [I + 1, JsonValueSummary(CodeValue)]);
      Result[I].Value := ScalarText(CodeValue,
        if Assigned(WrittenSource) then Member(WrittenSource, AValueKey) else nil, I + 1);
    end;

    var IconValue := Member(Source, AIconKey);
    if Assigned(IconValue) and not IconValue^.IsNull then
    begin
      if IconValue^.Typ <> jdtString then
        raise EJsonException.CreateFmt(SItemsJsonBadIcon, [I + 1, JsonValueSummary(IconValue)]);
      Result[I].IconName := IconValue^.Value;
    end;
  end;
end;

function ParseListItems(const AJson, ANameKey, AValueKey, AIconKey: string): TJsonListItems;
begin
  var Root := autofree TJsonBaseObject.Parse(AJson);
  if not (Root is TJsonArray) then
    raise EJsonException.Create(SItemsJsonNotArray);
  if not HasNumber(TJsonArray(Root)) then
    Exit(BuildListItems(TJsonArray(Root), nil, ANameKey, AValueKey, AIconKey));

  var Written := autofree TJsonBaseObject.Parse(NumbersQuoted(AJson));
  Result := BuildListItems(TJsonArray(Root), TJsonArray(Written), ANameKey, AValueKey, AIconKey);
end;

function ParseListItems(AItems: TJsonArray; const ANameKey, AValueKey, AIconKey: string): TJsonListItems;
begin
  if AItems = nil then
    raise EJsonException.Create(SItemsJsonNotArray);
  Result := BuildListItems(AItems, nil, ANameKey, AValueKey, AIconKey);
end;

end.
