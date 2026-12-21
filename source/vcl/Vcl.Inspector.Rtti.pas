/// <summary>
///   RTTI 기반 인스펙터 소스. 대상 객체의 프로퍼티를 수집해 항목 트리를 만든다.
///   자식은 확장 시점에 지연 생성(BuildChildren)하며, 순환 참조는 조상 체인의 인스턴스
///   포인터 비교로 차단한다(원본의 타입명 부분문자열 매칭은 오탐이 있어 폐기).
/// </summary>
unit Vcl.Inspector.Rtti;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.Rtti,
  System.TypInfo,
  System.Generics.Collections,
  Vcl.Inspector.Types;
{$ENDREGION}

resourcestring
  { 주의: <b>값 칸의 표시도 글자다</b> — 리터럴로 두면 영어로 도는 앱에서도 한국어로 나온다. }
  /// <summary>값을 읽지 못했을 때 값 칸의 표시.</summary>
  SInspectorValueUnreadable = '(읽기 불가)';
  /// <summary>객체 속성에 값이 없을 때(nil) 값 칸의 표시.</summary>
  SInspectorValueNone = '(없음)';

type
  /// <summary>
  ///   대상 객체(들)의 프로퍼티를 RTTI 로 수집해 인스펙터 항목 트리를 공급하는 기본 소스.
  ///   카테고리 분류·집합(set) 전개·기본값 판정을 지원한다.
  /// </summary>
  TRttiInspectorSource = class(TInterfacedObject, IInspectorSource)
  private
    FContext: TRttiContext;
    FDefaults: TDictionary<string, string>;      // QualifiedName -> 기본값 문자열
    FInspector: TComponent;
    FObjects: TList<TObject>;
    FObjectVisibility: TMemberVisibility;
    FPropCategories: TDictionary<string, string>; // 프로퍼티명(소문자) -> 카테고리명
    FPropMaps: TObjectDictionary<TObject, TDictionary<string, TRttiProperty>>;   // 객체 -> (프로퍼티명 소문자 -> RTTI 프로퍼티)
    FSortByCategory: Boolean;

    function  BuildItemFor(AParent: TInspectorItem; AInstance: TObject; AProp: TRttiProperty): TInspectorItem;
    procedure BuildSetElements(AItem: TInspectorItem);
    /// <summary>AInstance 의 표시 대상 프로퍼티(Declared+Inherited, 중복 제거, 가시성 필터).</summary>
    function  CollectProps(AInstance: TObject): TArray<TRttiProperty>;
    /// <summary>AItem 의 값을 AInstance 에서 읽는다(다중 객체용). 실패하면 TValue.Empty.</summary>
    function  GetValueOn(AItem: TInspectorItem; AInstance: TObject): TValue;
    /// <summary>
    ///   AProp 과 같은 이름·같은 PTypeInfo 의 프로퍼티를 나머지 모든 객체가 갖는지 판정합니다.
    ///   동시에 AWritable 에 모든 객체(기준 포함)에서 쓰기 가능한지도 함께 반환합니다 —
    ///   기준 객체는 writable 인데 다른 객체는 read-only 인 경우를 편집기가 열린 뒤 조용히
    ///   실패하도록 방치하지 않기 위함입니다(리뷰 Minor 2).
    /// </summary>
    /// <param name="AProp">기준 객체(FObjects[0])의 프로퍼티.</param>
    /// <param name="AWritable">모든 대상 객체에서 이 프로퍼티가 쓰기 가능하면 True.</param>
    function  IsCommonProp(AProp: TRttiProperty; out AWritable: Boolean): Boolean;
    /// <summary>AItem 이 다중 객체 공통 항목(기준 객체 직계 프로퍼티)인지.</summary>
    function  IsMultiItem(AItem: TInspectorItem): Boolean;
    function  IsPropVisible(AInstance: TObject; AProp: TRttiProperty): Boolean;
    /// <summary>AObject 의 표시 대상 프로퍼티 맵(지연 생성·캐시). 매 조회마다 GetType 하지 않기 위함.</summary>
    function  PropMapFor(AObject: TObject): TDictionary<string, TRttiProperty>;
    /// <summary>AItem 의 프로퍼티가 가리키는 객체(클래스형이 아니거나 nil 이면 nil).</summary>
    function  PropObject(AItem: TInspectorItem): TObject;
    /// <summary>AItem 에 대응하는 AInstance 의 RTTI 프로퍼티(없으면 nil).</summary>
    function  PropOn(AItem: TInspectorItem; AInstance: TObject): TRttiProperty;
    /// <summary>AItem 의 값을 AInstance 에 쓴다(다중 객체용). 실패는 로그만 남기고 False.</summary>
    function  SetValueOn(AItem: TInspectorItem; AInstance: TObject; const AValue: TValue): Boolean;
    /// <summary>AItem 의 값 문자열을 AInstance 기준으로 만든다.</summary>
    function  ValueTextOn(AItem: TInspectorItem; AInstance: TObject): string;
  public
    /// <summary>단일 대상 객체로 소스를 생성합니다. AObject 가 nil 이면 빈 소스로 시작합니다.</summary>
    constructor Create(AObject: TObject);
    destructor Destroy; override;

    { IInspectorSource }
    /// <summary>인스펙터에 부착합니다. AInspector 는 TCustomObjectInspector 입니다.</summary>
    procedure Attach(AInspector: TComponent);
    /// <summary>인스펙터에서 분리합니다.</summary>
    procedure Detach;
    /// <summary>최상위 항목을 AItems 에 채웁니다(카테고리 분류/평면 표시는 SortByCategory 에 따름).</summary>
    procedure BuildRoot(AItems: TInspectorItemList);
    /// <summary>AItem 의 자식을 지연 생성합니다. 이미 생성됐으면 아무 일도 하지 않습니다.</summary>
    procedure BuildChildren(AItem: TInspectorItem);
    /// <summary>항목의 현재 값을 읽습니다. 실패하면 TValue.Empty 를 반환합니다.</summary>
    function  GetValue(AItem: TInspectorItem): TValue;
    /// <summary>항목에 값을 씁니다. 읽기전용이거나 실패하면 예외 없이 False 를 반환합니다.</summary>
    function  SetValue(AItem: TInspectorItem; const AValue: TValue): Boolean;
    /// <summary>값 셀에 표시할 문자열을 만듭니다.</summary>
    function  GetValueText(AItem: TInspectorItem): string;
    /// <summary>항목이 읽기전용인지(BuildItemFor 에서 계산해 둔 값).</summary>
    function  IsReadOnly(AItem: TInspectorItem): Boolean;
    /// <summary>항목이 최초 빌드 시점 값(기본값)과 같은지. 비교 불가면 True.</summary>
    function  IsDefaultValue(AItem: TInspectorItem): Boolean;

    /// <summary>등록된 카테고리 매핑을 모두 지웁니다.</summary>
    procedure ClearRegisteredCategories;
    /// <summary>프로퍼티를 카테고리에 등록합니다. SortByCategory 가 True 일 때만 반영됩니다.</summary>
    procedure RegisterPropertyInCategory(const ACategory, APropertyName: string);
    /// <summary>
    ///   편집 대상 객체를 교체합니다(빈 배열이면 표시할 항목 없음). 두 개 이상이면 다중 편집
    ///   모드가 되어, 모든 객체가 같은 이름·같은 타입으로 갖는 프로퍼티(교집합)만 표시하고
    ///   값 설정은 모든 객체에 적용합니다. 값이 서로 다른 프로퍼티는 빈 문자열로 표시됩니다.
    ///   같은 객체가 중복으로 들어오면 한 번만 등록됩니다.
    /// </summary>
    /// <param name="AObjects">
    ///   대상 객체 배열. 첫 번째 객체가 기준 객체입니다(항목 트리·하위 확장의 기준).
    /// </param>
    /// <remarks>
    ///   한계: 하위 노드(클래스형 프로퍼티의 자식)는 기준 객체(AObjects[0])의 하위 인스턴스만
    ///   전개하므로, 하위 프로퍼티(예: Font.Size)의 편집은 기준 객체에만 적용됩니다.
    ///   모든 객체에 반영되는 것은 최상위(직계) 프로퍼티와 그 집합 원소뿐입니다.
    /// </remarks>
    procedure SetObjects(const AObjects: array of TObject);

    /// <summary>순수 TObject(비-TPersistent)의 멤버 가시성 하한. TPersistent 는 항상 mvPublished.</summary>
    property ObjectVisibility: TMemberVisibility read FObjectVisibility write FObjectVisibility;
    /// <summary>True 면 등록된 카테고리로 묶어 표시, False 면 평면 표시.</summary>
    property SortByCategory: Boolean read FSortByCategory write FSortByCategory;
  end;

/// <summary>모든 인스펙터에 걸리는 분류(델파이의 RegisterPropertyInCategory 와 같은 전역 등록) — 어트리뷰트와 소스별
///   등록 다음에 본다. 같은 이름은 나중 것이 이긴다.</summary>
procedure SCRegisterPropertyCategory(const ACategory, APropertyName: string);
/// <summary>어느 분류에도 없는 속성이 들어갈 분류('' 면 분류 없이 맨 위 — 지금까지와 같음). 델파이는 Miscellaneous.</summary>
procedure SCSetDefaultPropertyCategory(const ACategory: string);

implementation

{$REGION 'uses'}
uses
  System.Generics.Defaults,
  System.StrUtils,
  System.Lang,
  System.Log,
  System.Inspector.Attributes;
{$ENDREGION}

var
  GPropertyCategories: TDictionary<string, string>;
  GDefaultPropertyCategory: string;

procedure SCRegisterPropertyCategory(const ACategory, APropertyName: string);
begin
  if GPropertyCategories = nil then
  begin
    GPropertyCategories := TDictionary<string, string>.Create;
  end;

  GPropertyCategories.AddOrSetValue(LowerCase(APropertyName), ACategory);
end;

procedure SCSetDefaultPropertyCategory(const ACategory: string);
begin
  GDefaultPropertyCategory := ACategory;
end;

{$REGION 'TRttiInspectorSource'}
constructor TRttiInspectorSource.Create(AObject: TObject);
begin
  inherited Create;
  FContext := TRttiContext.Create;
  FDefaults := TDictionary<string, string>.Create;
  FObjects := TList<TObject>.Create;
  FPropCategories := TDictionary<string, string>.Create;
  FPropMaps := TObjectDictionary<TObject, TDictionary<string, TRttiProperty>>.Create([doOwnsValues]);
  FObjectVisibility := mvPublic;
  if Assigned(AObject) then
  begin
    FObjects.Add(AObject);
  end;
end;

destructor TRttiInspectorSource.Destroy;
begin
  FreeAndNil(FPropMaps);
  FreeAndNil(FPropCategories);
  FreeAndNil(FObjects);
  FreeAndNil(FDefaults);
  FContext.Free;
  inherited;
end;

procedure TRttiInspectorSource.Attach(AInspector: TComponent);
begin
  FInspector := AInspector;
end;

procedure TRttiInspectorSource.Detach;
begin
  FInspector := nil;
end;

procedure TRttiInspectorSource.BuildRoot(AItems: TInspectorItemList);
begin
  if FObjects.Count = 0 then
  begin
    Exit;
  end;

  var LInstance := FObjects[0];   // 기준 객체 — 다중이면 나머지는 교집합 검사에만 쓴다
  var LCats := TDictionary<string, TInspectorItem>.Create;
  try
    for var LProp in CollectProps(LInstance) do
    begin
      // 다중 객체: 나머지 객체가 같은 이름·같은 타입으로 갖지 않는 프로퍼티는 표시하지 않는다.
      var LAllWritable := True;
      if (FObjects.Count > 1) and not IsCommonProp(LProp, LAllWritable) then
      begin
        Continue;
      end;

      var LParent: TInspectorItem := nil;
      if FSortByCategory then
      begin
        // 주의: 어트리뷰트가 먼저다 — 선언과 함께 움직이므로 문자열 등록보다 어긋날 여지가 없다.
        // 등록(RegisterPropertyInCategory)은 어트리뷰트를 붙일 수 없는 남의 클래스용으로 남는다.
        var LCatName := '';
        var LHasCat := SCInspectorCategoryOf(LProp, LCatName) and (LCatName <> '');
        { a class's own registration (its design package's Register) }
        if not LHasCat then
        begin
          LHasCat := RegisteredPropertyCategory(LInstance.ClassType, LProp.Name, LCatName) and (LCatName <> '');
        end;

        if not LHasCat then
        begin
          LHasCat := FPropCategories.TryGetValue(LowerCase(LProp.Name), LCatName);
        end;

        if not LHasCat and (GPropertyCategories <> nil) then
        begin
          LHasCat := GPropertyCategories.TryGetValue(LowerCase(LProp.Name), LCatName);
        end;

        if not LHasCat and (GDefaultPropertyCategory <> '') then
        begin
          LCatName := GDefaultPropertyCategory;
          LHasCat := True;
        end;

        if LHasCat then
        begin
          if not LCats.TryGetValue(LCatName, LParent) then
          begin
            LParent := TInspectorItem.Create(nil);
            LParent.Kind := iikCategory;
            LParent.Name := LCatName;
            LParent.Caption := LCatName;
            LParent.QualifiedName := LCatName + '.';
            LParent.Expanded := True;
            LParent.Expandable := True;
            LParent.ChildrenBuilt := True;
            LParent.ReadOnly := True;
            AItems.Add(LParent);
            LCats.Add(LCatName, LParent);
          end;
        end;
      end;

      var LItem := BuildItemFor(LParent, LInstance, LProp);

      // Minor 2: 기준 객체는 writable 이어도 다른 객체에서 read-only 면 항목 자체를 읽기전용으로
      // 만든다 — 편집기가 열리고 적용 시 그 객체만 조용히 실패하는 것을 막는다(항목을 아예
      // 감추기보다, 값은 보여주되 편집만 막는 쪽이 정보 손실이 없다).
      if (FObjects.Count > 1) and not LAllWritable then
      begin
        LItem.ReadOnly := True;
      end;

      if not Assigned(LParent) then
      begin
        AItems.Add(LItem);   // 미등록 프로퍼티는 카테고리 없이 평면 표시(원본의 Miscellaneous catch-all 폐기)
      end;
    end;
  finally
    LCats.Free;
  end;
end;

procedure TRttiInspectorSource.BuildChildren(AItem: TInspectorItem);
begin
  if AItem.ChildrenBuilt then
  begin
    Exit;
  end;

  AItem.ChildrenBuilt := True;
  if not Assigned(AItem.PropTypeInfo) then
  begin
    Exit;
  end;

  if AItem.PropTypeInfo.Kind = tkSet then
  begin
    BuildSetElements(AItem);
    Exit;
  end;

  if AItem.PropTypeInfo.Kind <> tkClass then
  begin
    Exit;
  end;

  var LObj := PropObject(AItem);
  if not Assigned(LObj) then
  begin
    Exit;
  end;

  if AItem.HasAncestorInstance(LObj) then
  begin
    Exit;   // 순환 참조 — 자식 생성 중단
  end;

  for var LProp in CollectProps(LObj) do
  begin
    BuildItemFor(AItem, LObj, LProp);
  end;
end;

function TRttiInspectorSource.BuildItemFor(AParent: TInspectorItem; AInstance: TObject;
  AProp: TRttiProperty): TInspectorItem;
begin
  if Assigned(AParent) then
  begin
    Result := AParent.AddChild;
  end
  else
  begin
    Result := TInspectorItem.Create(nil);   // 호출자(BuildRoot)가 AItems 에 넣어 소유
  end;

  Result.Name := AProp.Name;

  // 캡션 우선순위: 번역 키 → 명시 캡션 → 프로퍼티 이름.
  // 주의: 번역이 없으면 키를 그대로 내보내지 않고 다음 후보로 물러난다 — 화면에
  // 'gn.person.givenname' 이 보이면 그 자체가 결함이다.
  Result.Caption := AProp.Name;

  var LCaption := '';
  if SCInspectorCaptionOf(AProp, LCaption) and (LCaption <> '') then
  begin
    Result.Caption := LCaption;
  end
  else if Assigned(AInstance) and RegisteredPropertyCaption(AInstance.ClassType, AProp.Name, LCaption) and (LCaption <> '') then
  begin
    { a class's own registration (RegisterPropertyCaption in its design package's Register) }
    Result.Caption := LCaption;
  end;

  var LLangKey := '';
  if SCInspectorLangKeyOf(AProp, LLangKey) and (LLangKey <> '') then
  begin
    var LTranslated := SLangDef(LLangKey, '');
    if LTranslated <> '' then
    begin
      Result.Caption := LTranslated;
    end;
  end;

  Result.Instance := AInstance;
  Result.RttiProp := AProp;
  Result.PropTypeInfo := AProp.PropertyType.Handle;

  if Assigned(AParent) then
  begin
    if System.StrUtils.EndsText('.', AParent.QualifiedName) then
    begin
      Result.QualifiedName := AParent.QualifiedName + AProp.Name;   // 부모가 이미 '.' 로 끝남(카테고리 노드) — 중복 방지
    end
    else
    begin
      Result.QualifiedName := AParent.QualifiedName + '.' + AProp.Name;
    end;
  end
  else
  begin
    Result.QualifiedName := AInstance.ClassName + '.' + AProp.Name;
  end;

  if AProp.PropertyType.TypeKind = tkMethod then
  begin
    Result.Kind := iikEvent;
  end
  else
  begin
    Result.Kind := iikProperty;
  end;

  // ReadOnly 의 의미는 "값을 바꿀 수 없다" 뿐이다. 클래스/집합 컨테이너 행이라는 이유로
  // ReadOnly 를 켜면 '...' 버튼(다이얼로그) 경로까지 함께 막힌다(Font/Lines/Picture).
  // 컨테이너 행에 인플레이스 편집기가 열리지 않는 것은 에디터의 GetEditKind = iekNone 이
  // 이미 보장한다(TClassInspectorEditor·TFont/Strings/GraphicInspectorEditor).
  // 쓰기 가능해도 어트리뷰트로 읽기 전용을 강제할 수 있다(파생값, 편집 경로가 없는 값 등).
  Result.ReadOnly := (not AProp.IsWritable) or SCInspectorIsReadOnly(AProp);

  if AProp.PropertyType.TypeKind = tkClass then
  begin
    var LChildObj := PropObject(Result);
    Result.Expandable := Assigned(LChildObj) and not Result.HasAncestorInstance(LChildObj);
  end
  else
  begin
    Result.Expandable := AProp.PropertyType.TypeKind = tkSet;
  end;

  if not FDefaults.ContainsKey(Result.QualifiedName) then
  begin
    FDefaults.Add(Result.QualifiedName, GetValueText(Result));
  end;
end;

{ 집합 요소의 바이트·비트 자리. 주의: 델파이 집합은 0 번 비트가 아니라 <b>(Low div 8) * 8</b> 번 원소부터
  담는다 — set of 8..15 는 1 바이트이고 원소 8 이 0 번 바이트의 0 번 비트다. 서수를 그대로 8 로 나누면 버퍼 밖을
  읽고 쓴다. }
function SetBitPos(ASetItem: TInspectorItem; AOrdinal, ASize: Integer; out AByte, ABit: Integer): Boolean;
begin
  var LBase := 0;
  var LTypeData := GetTypeData(ASetItem.PropTypeInfo);
  if Assigned(LTypeData) and Assigned(LTypeData.CompType) and Assigned(LTypeData.CompType) then
  begin
    LBase := GetTypeData(LTypeData.CompType).MinValue div 8;
  end;

  AByte := AOrdinal div 8 - LBase;
  ABit := AOrdinal mod 8;
  Result := (AByte >= 0) and (AByte < ASize);
end;

procedure TRttiInspectorSource.BuildSetElements(AItem: TInspectorItem);
begin
  var LTypeData := GetTypeData(AItem.PropTypeInfo);
  if not Assigned(LTypeData) then
  begin
    Exit;
  end;

  var LEnumType := LTypeData.CompType;
  if not Assigned(LEnumType) then
  begin
    Exit;
  end;

  var LEnumData := GetTypeData(LEnumType);
  { 주의: 부모 행의 ReadOnly 를 그대로 물려받는다 — 쓰기 가능 여부만 보면 어트리뷰트로 막은 것과 여러 객체 중
    하나가 읽기 전용인 것이 빠져, 요소 하나를 켜는 것으로 막힌 집합 전체가 다시 써진다. }
  var LReadOnly := AItem.ReadOnly;
  for var I := LEnumData.MinValue to LEnumData.MaxValue do
  begin
    var LChild := AItem.AddChild;
    LChild.Kind := iikSetElement;
    LChild.SetOrdinal := I;
    LChild.Name := GetEnumName(LEnumType, I);
    LChild.Caption := LChild.Name;
    LChild.Instance := AItem.Instance;
    LChild.QualifiedName := AItem.QualifiedName + '.' + LChild.Name;
    LChild.ReadOnly := LReadOnly;
    LChild.Expandable := False;
    LChild.ChildrenBuilt := True;

    if not FDefaults.ContainsKey(LChild.QualifiedName) then
    begin
      FDefaults.Add(LChild.QualifiedName, GetValueText(LChild));
    end;
  end;
end;

function TRttiInspectorSource.CollectProps(AInstance: TObject): TArray<TRttiProperty>;
begin
  Result := [];
  if not Assigned(AInstance) then
  begin
    Exit;
  end;

  var LType := FContext.GetType(AInstance.ClassInfo);
  if not Assigned(LType) then
  begin
    Exit;
  end;

  var LSeen := TDictionary<string, Boolean>.Create;
  try
    var LList := TList<TRttiProperty>.Create;
    try
      for var LProp in LType.GetProperties do
      begin
        if LSeen.ContainsKey(LProp.Name) then
        begin
          Continue;
        end;

        LSeen.Add(LProp.Name, True);
        if not IsPropVisible(AInstance, LProp) then
        begin
          Continue;
        end;

        LList.Add(LProp);
      end;

      LList.Sort(TComparer<TRttiProperty>.Construct(
        function(const ALeft, ARight: TRttiProperty): Integer
        begin
          // 주의: 순서 어트리뷰트가 있으면 그것이 우선. 없는 것은 뒤로 보내고 이름순으로 둔다 —
          // 일부에만 순서를 붙였을 때 붙인 것들이 위에 모이는 편이 예측 가능하다.
          var LLeftOrder := 0;
          var LHasLeft := SCInspectorOrderOf(ALeft, LLeftOrder);

          var LRightOrder := 0;
          var LHasRight := SCInspectorOrderOf(ARight, LRightOrder);

          if LHasLeft and LHasRight then
          begin
            Result := LLeftOrder - LRightOrder;
            if Result = 0 then
            begin
              Result := CompareText(ALeft.Name, ARight.Name);
            end;

            Exit;
          end;

          if LHasLeft then
          begin
            Exit(-1);
          end;

          if LHasRight then
          begin
            Exit(1);
          end;

          Result := CompareText(ALeft.Name, ARight.Name);
        end));
      Result := LList.ToArray;
    finally
      LList.Free;
    end;
  finally
    LSeen.Free;
  end;
end;

function TRttiInspectorSource.GetValue(AItem: TInspectorItem): TValue;
begin
  Result := GetValueOn(AItem, AItem.Instance);
end;

function TRttiInspectorSource.GetValueOn(AItem: TInspectorItem; AInstance: TObject): TValue;
begin
  Result := TValue.Empty;
  if not Assigned(AInstance) then
  begin
    Exit;
  end;

  try
    if AItem.Kind = iikSetElement then
    begin
      var LParent := AItem.Parent;
      if not Assigned(LParent) then
      begin
        Exit;
      end;

      var LSetProp := PropOn(LParent, AInstance);
      if not Assigned(LSetProp) then
      begin
        Exit;
      end;

      var LSetVal := LSetProp.GetValue(AInstance);
      var LBytes: TBytes;
      SetLength(LBytes, LSetVal.DataSize);
      LSetVal.ExtractRawData(Pointer(LBytes));
      var LByteIdx, LBitIdx: Integer;
      if not SetBitPos(LParent, AItem.SetOrdinal, Length(LBytes), LByteIdx, LBitIdx) then
      begin
        Exit;
      end;
      var LOn := (LBytes[LByteIdx] and (1 shl LBitIdx)) <> 0;
      Result := TValue.From<Boolean>(LOn);
      Exit;
    end;

    var LProp := PropOn(AItem, AInstance);
    if not Assigned(LProp) then
    begin
      Exit;
    end;

    Result := LProp.GetValue(AInstance);
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(Format('값 읽기 실패: %s (%s: %s)',
        [AItem.QualifiedName, E.ClassName, E.Message]), 'Inspector');
      Result := TValue.Empty;
    end;
  end;
end;

function TRttiInspectorSource.SetValue(AItem: TInspectorItem; const AValue: TValue): Boolean;
begin
  Result := False;
  if IsReadOnly(AItem) then
  begin
    Exit;
  end;

  Result := SetValueOn(AItem, AItem.Instance, AValue);
  if not IsMultiItem(AItem) then
  begin
    Exit;   // 단일 객체(또는 하위 노드) — 기준 인스턴스에만 적용한다.
  end;

  // 다중 객체: 나머지 객체에도 같은 값을 쓴다. 하나가 실패해도 나머지는 계속 진행한다.
  for var I := 1 to FObjects.Count - 1 do
  begin
    if SetValueOn(AItem, FObjects[I], AValue) then
    begin
      Result := True;
    end;
  end;
end;

function TRttiInspectorSource.SetValueOn(AItem: TInspectorItem; AInstance: TObject;
  const AValue: TValue): Boolean;
begin
  Result := False;
  if not Assigned(AInstance) then
  begin
    Exit;
  end;

  try
    if AItem.Kind = iikSetElement then
    begin
      // 부모 집합 값을 읽어 비트를 갱신한 뒤 부모 프로퍼티에 되쓴다.
      var LParent := AItem.Parent;
      if not Assigned(LParent) then
      begin
        Exit;
      end;

      var LSetProp := PropOn(LParent, AInstance);
      if not Assigned(LSetProp) then
      begin
        Exit;
      end;

      var LSetVal := LSetProp.GetValue(AInstance);
      var LBytes: TBytes;
      SetLength(LBytes, LSetVal.DataSize);
      LSetVal.ExtractRawData(Pointer(LBytes));
      var LOn := AValue.AsBoolean;
      var LByteIdx, LBitIdx: Integer;
      if not SetBitPos(LParent, AItem.SetOrdinal, Length(LBytes), LByteIdx, LBitIdx) then
      begin
        Exit;
      end;
      if LOn then
      begin
        LBytes[LByteIdx] := LBytes[LByteIdx] or (1 shl LBitIdx);
      end
      else
      begin
        LBytes[LByteIdx] := LBytes[LByteIdx] and not (1 shl LBitIdx);
      end;

      var LNew: TValue;
      TValue.Make(Pointer(LBytes), LSetProp.PropertyType.Handle, LNew);
      LSetProp.SetValue(AInstance, LNew);
      Result := True;
      Exit;
    end;

    var LProp := PropOn(AItem, AInstance);
    if not Assigned(LProp) then
    begin
      Exit;
    end;

    LProp.SetValue(AInstance, AValue);
    Result := True;
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(Format('값 설정 실패: %s.%s (%s: %s)',
        [AInstance.ClassName, AItem.QualifiedName, E.ClassName, E.Message]), 'Inspector');
      Result := False;   // 예외를 밖으로 던지지 않는다(포커스 전환 중 상태 꼬임 방지)
    end;
  end;
end;

function TRttiInspectorSource.GetValueText(AItem: TInspectorItem): string;
begin
  Result := ValueTextOn(AItem, AItem.Instance);
  if not IsMultiItem(AItem) then
  begin
    Exit;
  end;

  // 다중 객체: 값이 하나라도 다르면 빈 문자열(값 없음)로 표시한다.
  for var I := 1 to FObjects.Count - 1 do
  begin
    if not SameStr(Result, ValueTextOn(AItem, FObjects[I])) then
    begin
      Result := '';
      Exit;
    end;
  end;
end;

function TRttiInspectorSource.ValueTextOn(AItem: TInspectorItem; AInstance: TObject): string;
begin
  var LValue := GetValueOn(AItem, AInstance);
  { 주의: <b>IsEmpty 로 가르지 않는다</b> — nil 객체·인터페이스·포인터도 IsEmpty 가 True 라, 값을 안 정한
    Action·PopupMenu 가 「(없음)」이 아니라 「(읽기 불가)」로 보였다. 읽지 못한 것은 GetValueOn 이 돌려주는
    TValue.Empty(형 정보 없음)뿐이다. }
  if LValue.TypeInfo = nil then
  begin
    Result := SRes(@SInspectorValueUnreadable);
    Exit;
  end;

  if AItem.Kind = iikSetElement then
  begin
    Result := BoolToStr(LValue.AsBoolean, True);
    Exit;
  end;

  try
    case LValue.Kind of
      tkClass:
        begin
          var LObj := LValue.AsObject;
          if Assigned(LObj) then
          begin
            { 가리키는 컴포넌트는 그 이름(델파이) — 자기 몸의 일부와 이름 없는 것은 클래스 }
            Result := if (LObj is TComponent) and (TComponent(LObj).Name <> '') and
              not (csSubComponent in TComponent(LObj).ComponentStyle) then TComponent(LObj).Name else '(' + LObj.ClassName + ')';
          end
          else
          begin
            Result := SRes(@SInspectorValueNone);
          end;
        end;
      tkSet:
        begin
          Result := SetToString(LValue.TypeInfo, LValue.GetReferenceToRawData, True);
        end;
      tkEnumeration:
        begin
          Result := GetEnumName(LValue.TypeInfo, LValue.AsOrdinal);
        end;
    else
      Result := LValue.ToString;
    end;
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(Format('값 문자열 변환 실패: %s (%s: %s)',
        [AItem.QualifiedName, E.ClassName, E.Message]), 'Inspector');
      Result := SRes(@SInspectorValueUnreadable);
    end;
  end;
end;

function TRttiInspectorSource.IsReadOnly(AItem: TInspectorItem): Boolean;
begin
  Result := AItem.ReadOnly;
end;

function TRttiInspectorSource.IsDefaultValue(AItem: TInspectorItem): Boolean;
begin
  var LDefaultText := '';
  if not FDefaults.TryGetValue(AItem.QualifiedName, LDefaultText) then
  begin
    Result := True;   // 비교 불가 — 기본값 취급
    Exit;
  end;

  Result := SameStr(LDefaultText, GetValueText(AItem));
end;

procedure TRttiInspectorSource.ClearRegisteredCategories;
begin
  FPropCategories.Clear;
end;

procedure TRttiInspectorSource.RegisterPropertyInCategory(const ACategory, APropertyName: string);
begin
  FPropCategories.AddOrSetValue(LowerCase(APropertyName), ACategory);
end;

procedure TRttiInspectorSource.SetObjects(const AObjects: array of TObject);
begin
  FObjects.Clear;
  FDefaults.Clear;
  FPropMaps.Clear;   // 대상이 바뀌면 프로퍼티 맵 캐시도 버린다(해제된 객체 키 잔존 방지)

  for var I := 0 to High(AObjects) do
  begin
    if not Assigned(AObjects[I]) then
    begin
      Continue;
    end;

    if FObjects.Contains(AObjects[I]) then
    begin
      Continue;   // 같은 객체 중복 — 한 번만 등록(프로퍼티 맵 키 충돌 방지)
    end;

    FObjects.Add(AObjects[I]);
  end;
end;

function TRttiInspectorSource.IsCommonProp(AProp: TRttiProperty; out AWritable: Boolean): Boolean;
begin
  Result := True;
  AWritable := AProp.IsWritable;
  for var I := 1 to FObjects.Count - 1 do
  begin
    var LOther: TRttiProperty := nil;
    if not PropMapFor(FObjects[I]).TryGetValue(LowerCase(AProp.Name), LOther) then
    begin
      Result := False;
      Exit;
    end;

    if LOther.PropertyType.Handle <> AProp.PropertyType.Handle then
    begin
      Result := False;   // 이름은 같지만 타입이 다르다 — 공통 프로퍼티가 아니다.
      Exit;
    end;

    // Minor 2: 이름·타입이 같아도 다른 객체에서 read-only 면 전체를 쓰기 가능으로 보지 않는다.
    // (그대로 두면 편집기가 열리고 적용 시 그 객체만 SetValueOn 에서 조용히 실패한다.)
    if not LOther.IsWritable then
    begin
      AWritable := False;
    end;
  end;
end;

function TRttiInspectorSource.IsMultiItem(AItem: TInspectorItem): Boolean;
begin
  Result := False;
  if FObjects.Count < 2 then
  begin
    Exit;
  end;

  // 기준 객체의 직계 프로퍼티(집합 원소 포함)만 다중 적용 대상이다.
  // 하위 노드는 기준 객체의 하위 인스턴스를 가리키므로 다른 객체와 공유되지 않는다.
  Result := AItem.Instance = FObjects[0];
end;

function TRttiInspectorSource.IsPropVisible(AInstance: TObject; AProp: TRttiProperty): Boolean;
begin
  Result := False;
  if not AProp.IsReadable then
  begin
    Exit;
  end;

  // 인스펙터에 내지 않기로 표시된 프로퍼티 — 노출 수준과 무관하게 감춘다.
  if SCInspectorIsHidden(AProp) then
  begin
    Exit;
  end;

  // 클래스에 거는 등록 — 조상이 내놓은 것을 이 클래스에서만 뺀다(RegisterPropertyHidden)
  if Assigned(AInstance) and RegisteredPropertyHidden(AInstance.ClassType, AProp.Name) then
  begin
    Exit;
  end;

  if AInstance is TPersistent then
  begin
    Result := AProp.Visibility = mvPublished;
    Exit;
  end;

  Result := AProp.Visibility >= FObjectVisibility;
end;

function TRttiInspectorSource.PropMapFor(AObject: TObject): TDictionary<string, TRttiProperty>;
begin
  if FPropMaps.TryGetValue(AObject, Result) then
  begin
    Exit;
  end;

  Result := TDictionary<string, TRttiProperty>.Create;
  try
    for var LProp in CollectProps(AObject) do
    begin
      Result.AddOrSetValue(LowerCase(LProp.Name), LProp);
    end;

    FPropMaps.Add(AObject, Result);   // 소유권 이전(doOwnsValues)
  except
    Result.Free;
    raise;
  end;
end;

function TRttiInspectorSource.PropObject(AItem: TInspectorItem): TObject;
begin
  Result := nil;
  if not Assigned(AItem.RttiProp) then
  begin
    Exit;
  end;

  if not Assigned(AItem.PropTypeInfo) then
  begin
    Exit;
  end;

  if AItem.PropTypeInfo.Kind <> tkClass then
  begin
    Exit;
  end;

  try
    var LValue := AItem.RttiProp.GetValue(AItem.Instance);
    if LValue.IsObject then
    begin
      Result := LValue.AsObject;
    end;
  except
    on E: Exception do
    begin
      TLog.Instance.Warn(Format('프로퍼티 값 읽기 실패: %s (%s: %s)',
        [AItem.QualifiedName, E.ClassName, E.Message]), 'Inspector');
    end;
  end;
end;

function TRttiInspectorSource.PropOn(AItem: TInspectorItem; AInstance: TObject): TRttiProperty;
begin
  Result := nil;
  if not Assigned(AInstance) then
  begin
    Exit;
  end;

  if AInstance = AItem.Instance then
  begin
    Result := AItem.RttiProp;   // 항목이 만들어질 때 잡아 둔 프로퍼티(하위 노드 포함)
    Exit;
  end;

  // 다른 객체 — 클래스가 다를 수 있으므로 그 객체의 RTTI 프로퍼티를 이름으로 찾아 쓴다.
  // (기준 객체의 TRttiProperty 를 다른 클래스 인스턴스에 그대로 쓰면 안 된다)
  PropMapFor(AInstance).TryGetValue(LowerCase(AItem.Name), Result);
end;
{$ENDREGION}

var
  RttiResStrings: array[0..1] of TResStringItem;

initialization
  RttiResStrings[0].Res := @SInspectorValueUnreadable; RttiResStrings[0].Name := 'SInspectorValueUnreadable';
  RttiResStrings[1].Res := @SInspectorValueNone; RttiResStrings[1].Name := 'SInspectorValueNone';
  SCRegisterResStrings('Vcl.Inspector.Rtti', RttiResStrings);

finalization
  GPropertyCategories.Free;
  SCUnregisterResStrings(RttiResStrings);

end.
