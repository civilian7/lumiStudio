unit System.CompactStore;

{ Compact DFM storage: stores large collections and data small in the DFM and so that git diff works.

  Warning: leaving a published collection as is writes a long series of "item … end" blocks and property lines per item
    into the DFM, making it large. Editing stays with the published collection (Object Inspector, editors); only the
    saving is changed with this tool:
      - collection property stored False
      - in DefineProperties, TCompactStore.DefineCollection(Filer, 'XxxJson', collection, 'Xxx')
        → a string list "( '…' '…' )": one line per item (a JSON object holding only properties differing from defaults)
      - things like row data also one line per row with TCompactStore.DefineLines
  Warning: no compression or binary: the DFM is managed with git. If one item changes, the diff should change only that
    line. A single-line large JSON does not work either (the DFM breaks every 64 characters, shifting lines).
  Warning: a DFM saved as a collection block is published and read as is: it changes to this format from the next save.
  Warning: component reference properties (pointing at other components) are not stored: they need name fixups and are
    outside the scope of this format. Do not use it for collections that have such properties. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

type
  /// <summary>Stores and restores, in the DFM, a collection as one JSON line per item and a string list as one line per string.</summary>
  TCompactStore = class sealed
  public
    /// <summary>Collection → line list. One line per item (a JSON object holding only published properties differing from defaults).</summary>
    class function CollectionToLines(ACollection: TCollection): TArray<string>; static;
    /// <summary>Line list → collection. Existing items are cleared.</summary>
    class procedure LinesToCollection(const ALines: TArray<string>; ACollection: TCollection); static;
    /// <summary>
    ///   Call inside DefineProperties: stores and restores a collection as AName (string list). APublishedName is the
    ///   collection's published name (used to find the same collection in the ancestor, so as not to write it in an
    ///   inherited form when it equals the ancestor's).
    /// </summary>
    class procedure DefineCollection(AFiler: TFiler; const AName: string; ACollection: TCollection;
      const APublishedName: string); static;
    /// <summary>Call inside DefineProperties: stores and restores a string list as AName, line by line. Not written if empty.</summary>
    class procedure DefineLines(AFiler: TFiler; const AName: string; ALines: TStrings); static;
  end;

implementation

{$REGION 'uses'}
uses
  System.TypInfo,
  System.TypInfoExt,
  System.SysConst,
  System.Json,
  System.Variants;
{$ENDREGION}

function Invariant: TFormatSettings;
begin
  Result := TFormatSettings.Invariant;
end;

function ReadSimple(AObj: TObject; AInfo: PPropInfo): string;
begin
  case AInfo^.PropType.Kind of
    tkFloat:
      begin
        Result := GetFloatText(AObj, AInfo, Invariant);
      end;
    tkInt64:
      begin
        Result := IntToStr(GetInt64Prop(AObj, AInfo));
      end;
  else
    Result := VarToStr(GetPropValue(AObj, AInfo, True));
  end;
end;

procedure WriteSimple(AObj: TObject; AInfo: PPropInfo; const AValue: string);
begin
  case AInfo^.PropType.Kind of
    tkFloat:
      begin
        if not TrySetFloatText(AObj, AInfo, AValue, Invariant) then
        begin
          raise EConvertError.CreateFmt(SInvalidFloat, [AValue]);
        end;
      end;
    tkInt64:
      begin
        SetInt64Prop(AObj, AInfo, StrToInt64(AValue));
      end;
    tkUString, tkLString, tkWString, tkString:
      begin
        SetStrProp(AObj, AInfo, AValue);
      end;
  else
    SetPropValue(AObj, AInfo, AValue);
  end;
end;

function IsSimpleKind(AKind: TTypeKind): Boolean;
begin
  Result := AKind in [tkInteger, tkChar, tkWChar, tkEnumeration, tkSet, tkFloat, tkInt64, tkUString, tkLString,
    tkWString, tkString];
end;

procedure ObjToJson(AObj, ADefault: TPersistent; ATarget: TJsonObject); forward;
procedure JsonToObj(AObj: TPersistent; AJson: TJsonObject); forward;

/// <summary>기본값을 보려고 같은 클래스의 빈 항목 하나. 만들 수 없으면(소유자를 요구하는 항목 등) nil — 전부 쓴다.</summary>
function NewScratch(ACollection: TCollection; out AScratch: TCollection): TCollectionItem;
begin
  AScratch := nil;
  Result := nil;
  try
    AScratch := TCollection.Create(ACollection.ItemClass);
    Result := AScratch.Add;
  except
    Result := nil;
  end;
end;

procedure CollToJson(ACollection: TCollection; ATarget: TJsonArray);
begin
  var LScratch: TCollection;
  var LDefault := NewScratch(ACollection, LScratch);
  try
    for var I := 0 to ACollection.Count - 1 do
    begin
      ObjToJson(ACollection.Items[I], LDefault, ATarget.AddObject);
    end;
  finally
    LScratch.Free;
  end;
end;

procedure ObjToJson(AObj, ADefault: TPersistent; ATarget: TJsonObject);
begin
  var LList: PPropList;
  var N := GetPropList(AObj, LList);
  try
    for var I := 0 to N - 1 do
    begin
      var P := LList^[I];
      var LName := string(P^.Name);
      var LKind := P^.PropType.Kind;
      if IsSimpleKind(LKind) then
      begin
        if not Assigned(P^.SetProc) then
        begin
          Continue;
        end;

        var LValue := ReadSimple(AObj, P);
        if Assigned(ADefault) and (ReadSimple(ADefault, P) = LValue) then
        begin
          Continue;
        end;

        ATarget.S[LName] := LValue;
      end
      else
      if LKind = tkClass then
      begin
        var O := GetObjectProp(AObj, P);
        if (O is TComponent) or not (O is TPersistent) then
        begin
          Continue;   { 컴포넌트 참조는 담지 않는다(머리 주석) }
        end;

        if O is TCollection then
        begin
          if TCollection(O).Count > 0 then
          begin
            CollToJson(TCollection(O), ATarget.A[LName]);
          end;
        end
        else
        begin
          var LDefSub: TPersistent := nil;
          if Assigned(ADefault) and (GetObjectProp(ADefault, LName) is TPersistent) then
          begin
            LDefSub := TPersistent(GetObjectProp(ADefault, LName));
          end;

          { 빈 하위 객체는 남기지 않는다 }
          var LSub := ATarget.O[LName];
          ObjToJson(TPersistent(O), LDefSub, LSub);
          if LSub.Count = 0 then
          begin
            ATarget.Remove(LName);
          end;
        end;
      end;
    end;
  finally
    FreeMem(LList);
  end;
end;

procedure JsonToObj(AObj: TPersistent; AJson: TJsonObject);
begin
  for var I := 0 to AJson.Count - 1 do
  begin
    var LName := AJson.Names[I];
    var P := GetPropInfo(AObj, LName);
    if not Assigned(P) then
    begin
      Continue;   { 그 사이 없어진 속성 — 건너뛴다 }
    end;

    case AJson.Types[LName] of
      jdtArray:
        begin
          var O := GetObjectProp(AObj, P);
          if O is TCollection then
          begin
            var C := TCollection(O);
            var LItems := AJson.A[LName];
            C.BeginUpdate;
            try
              C.Clear;
              for var J := 0 to LItems.Count - 1 do
              begin
                if LItems.Types[J] = jdtObject then
                begin
                  JsonToObj(C.Add, LItems.O[J]);
                end;
              end;
            finally
              C.EndUpdate;
            end;
          end;
        end;
      jdtObject:
        begin
          var O := GetObjectProp(AObj, P);
          if O is TPersistent then
          begin
            JsonToObj(TPersistent(O), AJson.O[LName]);
          end;
        end;
    else
      if IsSimpleKind(P^.PropType.Kind) and Assigned(P^.SetProc) then
      begin
        WriteSimple(AObj, P, AJson.S[LName]);
      end;
    end;
  end;
end;

class function TCompactStore.CollectionToLines(ACollection: TCollection): TArray<string>;
begin
  Result := nil;
  var LScratch: TCollection;
  var LDefault := NewScratch(ACollection, LScratch);
  try
    for var I := 0 to ACollection.Count - 1 do
    begin
      var O := TJsonObject.Create;
      try
        ObjToJson(ACollection.Items[I], LDefault, O);
        Result := Result + [O.ToJSON];
      finally
        O.Free;
      end;
    end;
  finally
    LScratch.Free;
  end;
end;

class procedure TCompactStore.LinesToCollection(const ALines: TArray<string>; ACollection: TCollection);
begin
  ACollection.BeginUpdate;
  try
    ACollection.Clear;
    for var LLine in ALines do
    begin
      var V := ParseJsonObject(LLine);
      try
        if Assigned(V) then
        begin
          JsonToObj(ACollection.Add, V);
        end;
      finally
        V.Free;
      end;
    end;
  finally
    ACollection.EndUpdate;
  end;
end;

function ReadLines(Reader: TReader): TArray<string>;
begin
  Result := nil;
  Reader.ReadListBegin;
  while not Reader.EndOfList do
  begin
    Result := Result + [Reader.ReadString];
  end;

  Reader.ReadListEnd;
end;

procedure WriteLines(Writer: TWriter; const ALines: TArray<string>);
begin
  Writer.WriteListBegin;
  for var S in ALines do
  begin
    Writer.WriteString(S);
  end;

  Writer.WriteListEnd;
end;

type
  { DefineProperty 는 메서드 포인터를 받는다 — 한 번의 DefineProperty 동안만 사는 받는 쪽. 읽기·쓰기는 그 안에서
    바로 불린다(TReader/TWriter.DefineProperty 가 동기로 부른다). }
  TCompactCollectionIO = class
  strict private
    FCollection: TCollection;
  public
    constructor Create(ACollection: TCollection);
    procedure ReadData(Reader: TReader);
    procedure WriteData(Writer: TWriter);
  end;

  TCompactLinesIO = class
  strict private
    FLines: TStrings;
  public
    constructor Create(ALines: TStrings);
    procedure ReadData(Reader: TReader);
    procedure WriteData(Writer: TWriter);
  end;

constructor TCompactCollectionIO.Create(ACollection: TCollection);
begin
  inherited Create;
  FCollection := ACollection;
end;

procedure TCompactCollectionIO.ReadData(Reader: TReader);
begin
  TCompactStore.LinesToCollection(ReadLines(Reader), FCollection);
end;

procedure TCompactCollectionIO.WriteData(Writer: TWriter);
begin
  WriteLines(Writer, TCompactStore.CollectionToLines(FCollection));
end;

constructor TCompactLinesIO.Create(ALines: TStrings);
begin
  inherited Create;
  FLines := ALines;
end;

procedure TCompactLinesIO.ReadData(Reader: TReader);
begin
  FLines.BeginUpdate;
  try
    FLines.Clear;
    for var S in ReadLines(Reader) do
    begin
      FLines.Add(S);
    end;
  finally
    FLines.EndUpdate;
  end;
end;

procedure TCompactLinesIO.WriteData(Writer: TWriter);
begin
  WriteLines(Writer, FLines.ToStringArray);
end;

class procedure TCompactStore.DefineCollection(AFiler: TFiler; const AName: string; ACollection: TCollection;
  const APublishedName: string);
begin
  var LHas := Assigned(ACollection) and (ACollection.Count > 0);
  { 상속 폼 — 조상의 같은 컬렉션과 같으면 쓰지 않고, 다르면 비었어도 쓴다(표준 published 저장과 같은 규칙).
    주의: 비었다고 건너뛰면 조상의 항목을 모두 지운 상속 폼이 저장되지 않아, 다시 열면 조상의 항목이 되살아났다. }
  if Assigned(ACollection) and Assigned(AFiler.Ancestor) and (APublishedName <> '') and
     IsPublishedProp(AFiler.Ancestor, APublishedName) then
  begin
    var A := GetObjectProp(AFiler.Ancestor, APublishedName);
    if A is TCollection then
    begin
      LHas := string.Join(#10, CollectionToLines(TCollection(A))) <> string.Join(#10, CollectionToLines(ACollection));
    end;
  end;

  var IO := TCompactCollectionIO.Create(ACollection);
  try
    AFiler.DefineProperty(AName, IO.ReadData, IO.WriteData, LHas);
  finally
    IO.Free;
  end;
end;

class procedure TCompactStore.DefineLines(AFiler: TFiler; const AName: string; ALines: TStrings);
begin
  var IO := TCompactLinesIO.Create(ALines);
  try
    AFiler.DefineProperty(AName, IO.ReadData, IO.WriteData, Assigned(ALines) and (ALines.Count > 0));
  finally
    IO.Free;
  end;
end;

end.
