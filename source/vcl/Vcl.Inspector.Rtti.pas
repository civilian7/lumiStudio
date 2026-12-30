/// <summary>
///   RTTI-based inspector source. Collects the target object's properties into an item tree.
///   Children are created lazily at expansion (BuildChildren), and cycles are blocked by comparing instance pointers
///   along the ancestor chain (the original's type name substring matching gave false positives and was dropped).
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
  { Warning: what the value cell shows is text too: left as a literal, it shows Korean even in an app running in English. }
  /// <summary>What the value cell shows when the value could not be read.</summary>
  SInspectorValueUnreadable = '(읽기 불가)';
  /// <summary>What the value cell shows when an object property has no value (nil).</summary>
  SInspectorValueNone = '(없음)';

type
  /// <summary>
  ///   Default source that collects the target object(s)' properties by RTTI and supplies the inspector item tree.
  ///   Supports category classification, set expansion and default value detection.
  /// </summary>
  TRttiInspectorSource = class(TInterfacedObject, IInspectorSource)
  private
    FContext: TRttiContext;
    FDefaults: TDictionary<string, string>;      // QualifiedName -> default value string
    FInspector: TComponent;
    FObjects: TList<TObject>;
    FObjectVisibility: TMemberVisibility;
    FPropCategories: TDictionary<string, string>; // property name (lowercase) -> category name
    FPropMaps: TObjectDictionary<TObject, TDictionary<string, TRttiProperty>>;   // object -> (property name lowercase -> RTTI property)
    FSortByCategory: Boolean;

    function  BuildItemFor(AParent: TInspectorItem; AInstance: TObject; AProp: TRttiProperty): TInspectorItem;
    procedure BuildSetElements(AItem: TInspectorItem);
    /// <summary>Display target properties of AInstance (Declared+Inherited, duplicates removed, visibility filtered).</summary>
    function  CollectProps(AInstance: TObject): TArray<TRttiProperty>;
    /// <summary>Reads AItem's value from AInstance (for multiple objects). TValue.Empty on failure.</summary>
    function  GetValueOn(AItem: TInspectorItem; AInstance: TObject): TValue;
    /// <summary>
    ///   Decides whether all the other objects have a property with the same name and the same PTypeInfo as AProp.
    ///   Also returns in AWritable whether it is writable on all objects (including the reference one) — so that the
    ///   case where the reference object is writable but another is read-only is not left to fail silently after the
    ///   editor opens.
    /// </summary>
    /// <param name="AProp">Property of the reference object (FObjects[0]).</param>
    /// <param name="AWritable">True if this property is writable on all target objects.</param>
    function  IsCommonProp(AProp: TRttiProperty; out AWritable: Boolean): Boolean;
    /// <summary>Whether AItem is an item common to multiple objects (a direct property of the reference object).</summary>
    function  IsMultiItem(AItem: TInspectorItem): Boolean;
    function  IsPropVisible(AInstance: TObject; AProp: TRttiProperty): Boolean;
    /// <summary>Display target property map of AObject (created lazily and cached), so GetType is not called on every lookup.</summary>
    function  PropMapFor(AObject: TObject): TDictionary<string, TRttiProperty>;
    /// <summary>The object AItem's property points to (nil if not class type or nil).</summary>
    function  PropObject(AItem: TInspectorItem): TObject;
    /// <summary>AInstance's RTTI property corresponding to AItem (nil if none).</summary>
    function  PropOn(AItem: TInspectorItem; AInstance: TObject): TRttiProperty;
    /// <summary>Writes AItem's value to AInstance (for multiple objects). On failure only logs and returns False.</summary>
    function  SetValueOn(AItem: TInspectorItem; AInstance: TObject; const AValue: TValue): Boolean;
    /// <summary>Builds AItem's value string based on AInstance.</summary>
    function  ValueTextOn(AItem: TInspectorItem; AInstance: TObject): string;
  public
    /// <summary>Creates the source with a single target object. Starts empty if AObject is nil.</summary>
    constructor Create(AObject: TObject);
    destructor Destroy; override;

    { IInspectorSource }
    /// <summary>Attaches to an inspector. AInspector is a TCustomObjectInspector.</summary>
    procedure Attach(AInspector: TComponent);
    /// <summary>Detaches from the inspector.</summary>
    procedure Detach;
    /// <summary>Fills the top-level items into AItems (categorized or flat depending on SortByCategory).</summary>
    procedure BuildRoot(AItems: TInspectorItemList);
    /// <summary>Creates AItem's children lazily. Does nothing if already created.</summary>
    procedure BuildChildren(AItem: TInspectorItem);
    /// <summary>Reads the item's current value. Returns TValue.Empty on failure.</summary>
    function  GetValue(AItem: TInspectorItem): TValue;
    /// <summary>Writes a value to the item. Returns False without an exception if read-only or on failure.</summary>
    function  SetValue(AItem: TInspectorItem; const AValue: TValue): Boolean;
    /// <summary>Builds the string to show in the value cell.</summary>
    function  GetValueText(AItem: TInspectorItem): string;
    /// <summary>Whether the item is read-only (the value computed in BuildItemFor).</summary>
    function  IsReadOnly(AItem: TInspectorItem): Boolean;
    /// <summary>Whether the item equals its value at first build (default). True if it cannot be compared.</summary>
    function  IsDefaultValue(AItem: TInspectorItem): Boolean;

    /// <summary>Clears all registered category mappings.</summary>
    procedure ClearRegisteredCategories;
    /// <summary>Registers a property to a category. Applied only when SortByCategory is True.</summary>
    procedure RegisterPropertyInCategory(const ACategory, APropertyName: string);
    /// <summary>
    ///   Replaces the target object(s) being edited (an empty array means nothing to show). Two or more make multi-edit
    ///   mode: only properties all objects have with the same name and type (the intersection) are shown, and setting a
    ///   value applies to all. Properties with differing values are shown as an empty string.
    ///   A duplicate of the same object is registered only once.
    /// </summary>
    /// <param name="AObjects">
    ///   Array of target objects. The first is the reference object (basis of the item tree and child expansion).
    /// </param>
    /// <remarks>
    ///   Limitation: child nodes (children of class-type properties) expand only the reference object's (AObjects[0])
    ///   sub-instances, so editing a sub-property (e.g. Font.Size) applies only to the reference object.
    ///   Only top-level (direct) properties and their set elements apply to all objects.
    /// </remarks>
    procedure SetObjects(const AObjects: array of TObject);

    /// <summary>Lower bound of member visibility for plain TObject (non-TPersistent). TPersistent is always mvPublished.</summary>
    property ObjectVisibility: TMemberVisibility read FObjectVisibility write FObjectVisibility;
    /// <summary>If True, grouped by registered category; if False, flat.</summary>
    property SortByCategory: Boolean read FSortByCategory write FSortByCategory;
  end;

/// <summary>Categories applying to all inspectors (global registration like Delphi's RegisterPropertyInCategory): looked at
///   after attributes and per-source registration. For the same name, the later one wins.</summary>
procedure RegisterPropertyCategory(const ACategory, APropertyName: string);
/// <summary>Category for properties in none ('' puts them at the top without a category, as before). Delphi uses Miscellaneous.</summary>
procedure SetDefaultPropertyCategory(const ACategory: string);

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

procedure RegisterPropertyCategory(const ACategory, APropertyName: string);
begin
  if GPropertyCategories = nil then
  begin
    GPropertyCategories := TDictionary<string, string>.Create;
  end;

  GPropertyCategories.AddOrSetValue(LowerCase(APropertyName), ACategory);
end;

procedure SetDefaultPropertyCategory(const ACategory: string);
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
        var LHasCat := InspectorCategoryOf(LProp, LCatName) and (LCatName <> '');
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
  if InspectorCaptionOf(AProp, LCaption) and (LCaption <> '') then
  begin
    Result.Caption := LCaption;
  end
  else if Assigned(AInstance) and RegisteredPropertyCaption(AInstance.ClassType, AProp.Name, LCaption) and (LCaption <> '') then
  begin
    { a class's own registration (RegisterPropertyCaption in its design package's Register) }
    Result.Caption := LCaption;
  end;

  var LLangKey := '';
  if InspectorLangKeyOf(AProp, LLangKey) and (LLangKey <> '') then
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
  Result.ReadOnly := (not AProp.IsWritable) or InspectorIsReadOnly(AProp);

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
          var LHasLeft := InspectorOrderOf(ALeft, LLeftOrder);

          var LRightOrder := 0;
          var LHasRight := InspectorOrderOf(ARight, LRightOrder);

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
  if InspectorIsHidden(AProp) then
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
  RegisterLangStrings('Vcl.Inspector.Rtti', RttiResStrings);

finalization
  GPropertyCategories.Free;
  UnregisterLangStrings(RttiResStrings);

end.
