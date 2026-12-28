unit System.CompactStore;

{ DFM 간결 저장 — 큰 컬렉션·데이터를 DFM 에 작게, 그리고 git diff 가 되게 담는다.

  주의: published 컬렉션을 그대로 두면 DFM 에 항목마다 「item … end」 블록과 속성 줄이 줄줄이 써져 양이 커진다.
    편집은 published 컬렉션(Object Inspector·편집기)으로 그대로 하고, 저장만 이 도구로 바꾼다:
      - 컬렉션 속성은 stored False
      - DefineProperties 에서 TCompactStore.DefineCollection(Filer, 'XxxJson', 컬렉션, 'Xxx')
        → 문자열 목록 「( '…' '…' )」 — 항목 하나가 한 줄(기본값과 다른 속성만 담은 JSON 객체)
      - 행 데이터 같은 것도 TCompactStore.DefineLines 로 한 행 한 줄
  주의: 압축·이진은 쓰지 않는다 — DFM 은 git 으로 관리한다. 한 항목만 바뀌면 diff 도 그 줄만 바뀌어야 한다.
    한 줄짜리 큰 JSON 도 안 된다(DFM 이 64자마다 끊어 줄이 밀린다).
  주의: 컬렉션 블록으로 저장된 DFM 도 published 라 그대로 읽힌다 — 다음 저장부터 이 형식으로 바뀐다.
  주의: 컴포넌트 참조 속성(다른 컴포넌트를 가리키는 것)은 담지 않는다 — 이름 고침(fixup)이 필요해 이 형식의 범위 밖이다.
    그런 속성이 있는 컬렉션에는 쓰지 않는다. }

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes;
{$ENDREGION}

type
  /// <summary>DFM 에 컬렉션은 항목마다 JSON 한 줄로, 문자열 목록은 문자열마다 한 줄로 저장·복원한다.</summary>
  TCompactStore = class sealed
  public
    /// <summary>컬렉션 → 줄 목록. 항목 하나가 한 줄(기본값과 다른 공개 속성만 담은 JSON 객체).</summary>
    class function CollectionToLines(ACollection: TCollection): TArray<string>; static;
    /// <summary>줄 목록 → 컬렉션. 기존 항목은 지운다.</summary>
    class procedure LinesToCollection(const ALines: TArray<string>; ACollection: TCollection); static;
    /// <summary>
    ///   DefineProperties 안에서 부른다 — 컬렉션을 AName(문자열 목록)으로 저장·복원한다. APublishedName 은 컬렉션의
    ///   published 이름(상속 폼에서 조상과 같으면 쓰지 않으려고 조상의 같은 컬렉션을 찾는 데 쓴다).
    /// </summary>
    class procedure DefineCollection(AFiler: TFiler; const AName: string; ACollection: TCollection;
      const APublishedName: string); static;
    /// <summary>DefineProperties 안에서 부른다 — 문자열 목록을 AName 으로, 한 줄씩 저장·복원한다. 비면 쓰지 않는다.</summary>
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
