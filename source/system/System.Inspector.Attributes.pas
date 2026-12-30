/// <summary>
///   Inspector display metadata attributes. Put them next to the property declaration to set category, order,
///   caption, visibility, read-only and description.
/// </summary>
/// <remarks>
///   Warning: why attributes. Categories were registered as strings away from the declaration, like
///   <c>RegisterPropertyInCategory('신원', 'GivenName')</c>. Rename the property and that registration silently goes
///   wrong, and neither compiler nor test catches it. An attribute moves with the declaration. String registration
///   remains for other people's classes that cannot take attributes.
///
///   Warning: editor assignment is not here. There is already a way to register by type:
///   <c>RegisterInspectorEditor(TypeInfo(TMyRec), TMyRecEditor)</c>
///   (<c>Vcl.Inspector.Editors</c>). Do not make two ways for the same job.
///
///   Warning: this unit does not depend on VCL and is in <c>FBCore</c>: the name is the inspector's but the
///   location is core. Attributes are metadata, not UI. If put in the inspector package, a data package wanting
///   to annotate its model would have to reference all of <c>FBInspector</c> (and the <c>FBGraphics</c>,
///   <c>FBControls.Grid</c> and <c>FBDBControls</c> it pulls in). <c>FBGenogram</c> is actually that case.
/// </remarks>
unit System.Inspector.Attributes;

interface

{$REGION 'uses'}
uses
  System.Rtti;
{$ENDREGION}

type
  /// <summary>Name of the category this property belongs to.</summary>
  InspectorCategoryAttribute = class(TCustomAttribute)
  private
    FName: string;
  public
    /// <param name="AName">Category name. Shown as is.</param>
    constructor Create(const AName: string);

    /// <summary>Category name.</summary>
    property Name: string read FName;
  end;

  /// <summary>Sort order within the category. Without it, ascending name order is followed.</summary>
  InspectorOrderAttribute = class(TCustomAttribute)
  private
    FOrder: Integer;
  public
    /// <param name="AOrder">Smaller is higher. Negative is allowed.</param>
    constructor Create(AOrder: Integer);

    /// <summary>Sort order value.</summary>
    property Order: Integer read FOrder;
  end;

  /// <summary>Display caption. Without it the property name is used as is.</summary>
  InspectorCaptionAttribute = class(TCustomAttribute)
  private
    FText: string;
  public
    /// <param name="AText">Caption to show.</param>
    constructor Create(const AText: string);

    /// <summary>Caption to show.</summary>
    property Text: string read FText;
  end;

  /// <summary>
  ///   Key to look up the caption in the translation dictionary. Takes precedence over
  ///   <see cref="InspectorCaptionAttribute"/>.
  /// </summary>
  /// <remarks>
  ///   Warning: without a translation it falls back to <c>InspectorCaption</c> → property name. The key is never shown
  ///   on screen: the user seeing <c>gn.person.givenname</c> is itself a defect.
  /// </remarks>
  InspectorLangKeyAttribute = class(TCustomAttribute)
  private
    FKey: string;
  public
    /// <param name="AKey">Translation key.</param>
    constructor Create(const AKey: string);

    /// <summary>Translation key.</summary>
    property Key: string read FKey;
  end;

  /// <summary>Not shown in the inspector. For what must be exposed but not seen (e.g. an internal Id).</summary>
  InspectorHiddenAttribute = class(TCustomAttribute);

  /// <summary>Read-only in the inspector even if the property is writable (derived values etc.).</summary>
  InspectorReadOnlyAttribute = class(TCustomAttribute);

  /// <summary>Description shown when the row is selected.</summary>
  InspectorHintAttribute = class(TCustomAttribute)
  private
    FText: string;
  public
    /// <param name="AText">Description text.</param>
    constructor Create(const AText: string);

    /// <summary>Description text.</summary>
    property Text: string read FText;
  end;

/// <summary>Reads the category attached to a property.</summary>
/// <param name="AProp">Target property. False if <c>nil</c>.</param>
/// <param name="ACategory">Category name when found. Empty string if not.</param>
/// <returns>True if the attribute is present.</returns>
function InspectorCategoryOf(AProp: TRttiProperty; out ACategory: string): Boolean;
/// <summary>Reads the sort order attached to a property.</summary>
/// <param name="AProp">Target property. False if <c>nil</c>.</param>
/// <param name="AOrder">Order value when found. 0 if not.</param>
/// <returns>True if the attribute is present.</returns>
function InspectorOrderOf(AProp: TRttiProperty; out AOrder: Integer): Boolean;
/// <summary>Reads the caption attached to a property.</summary>
/// <param name="AProp">Target property. False if <c>nil</c>.</param>
/// <param name="ACaption">Caption when found. Empty string if not.</param>
/// <returns>True if the attribute is present.</returns>
function InspectorCaptionOf(AProp: TRttiProperty; out ACaption: string): Boolean;
/// <summary>Reads the translation key attached to a property.</summary>
/// <param name="AProp">Target property. False if <c>nil</c>.</param>
/// <param name="AKey">Translation key when found. Empty string if not.</param>
/// <returns>True if the attribute is present.</returns>
function InspectorLangKeyOf(AProp: TRttiProperty; out AKey: string): Boolean;
/// <summary>Reads the description attached to a property.</summary>
/// <param name="AProp">Target property. False if <c>nil</c>.</param>
/// <param name="AHint">Description when found. Empty string if not.</param>
/// <returns>True if the attribute is present.</returns>
function InspectorHintOf(AProp: TRttiProperty; out AHint: string): Boolean;
/// <summary>Whether the property is to be hidden in the inspector.</summary>
/// <param name="AProp">Target property. False if <c>nil</c>.</param>
/// <returns>True if <c>InspectorHidden</c> is attached.</returns>
function InspectorIsHidden(AProp: TRttiProperty): Boolean;
/// <summary>Whether the property is to be read-only in the inspector.</summary>
/// <param name="AProp">Target property. False if <c>nil</c>.</param>
/// <returns>True if <c>InspectorReadOnly</c> is attached.</returns>
function InspectorIsReadOnly(AProp: TRttiProperty): Boolean;

/// <summary>
///   Gives a category by registration, for classes that cannot take attributes (Delphi's
///   <c>RegisterPropertyInCategory(Category, ComponentClass, PropertyName)</c>). Call it in the Register of a design
///   package together with <c>RegisterComponents</c>.
/// </summary>
/// <param name="ACategory">Category name.</param>
/// <param name="AClass">Applies to the properties of this class and its descendants.</param>
/// <param name="APropertyName">Property name (case-insensitive).</param>
/// <remarks>Warning: if the same property has an attribute, the attribute wins: what is on the declaration comes
///   first.</remarks>
procedure RegisterPropertyInCategory(const ACategory: string; AClass: TClass; const APropertyName: string);
/// <summary>Gives a caption by registration (same meaning as <c>InspectorCaption</c>, for classes that can't take it).</summary>
/// <param name="AClass">Applies to the properties of this class and its descendants.</param>
/// <param name="APropertyName">Property name (case-insensitive).</param>
/// <param name="ACaption">Name shown in the inspector.</param>
procedure RegisterPropertyCaption(AClass: TClass; const APropertyName, ACaption: string);
/// <summary>
///   Hides properties and events in the inspector by registration: when you want to remove what an ancestor
///   <c>published</c> only in this class (e.g. a toolbar button needs no mouse or keyboard events). Same meaning as
///   the <c>InspectorHidden</c> attribute but applied to a descendant class without changing the declaration. No
///   effect on reading and writing form files.
/// </summary>
/// <param name="AClass">Applies to this class and its descendants.</param>
/// <param name="APropertyName">Property or event name (case-insensitive).</param>
procedure RegisterPropertyHidden(AClass: TClass; const APropertyName: string);
/// <summary>Whether the property is registered as hidden by <see cref="RegisterPropertyHidden"/> in AClass (or an
///   ancestor).</summary>
function RegisteredPropertyHidden(AClass: TClass; const APropertyName: string): Boolean;
/// <summary>Category of AProp registered in AClass (or an ancestor). The registration of the nearer class wins.</summary>
function RegisteredPropertyCategory(AClass: TClass; const APropertyName: string; out ACategory: string): Boolean;
/// <summary>Caption of AProp registered in AClass (or an ancestor). The registration of the nearer class wins.</summary>
function RegisteredPropertyCaption(AClass: TClass; const APropertyName: string; out ACaption: string): Boolean;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Generics.Collections;
{$ENDREGION}

var
  { 클래스 주소 + '.' + 속성 이름(소문자) -> 카테고리 / 캡션 }
  GRegisteredCategories: TDictionary<string, string>;
  GRegisteredCaptions: TDictionary<string, string>;
  GRegisteredHidden: TDictionary<string, string>;

function RegistrationKey(AClass: TClass; const APropertyName: string): string;
begin
  Result := IntToHex(NativeUInt(AClass), 16) + '.' + LowerCase(APropertyName);
end;

procedure RegisterPropertyInCategory(const ACategory: string; AClass: TClass; const APropertyName: string);
begin
  if GRegisteredCategories = nil then
  begin
    GRegisteredCategories := TDictionary<string, string>.Create;
  end;

  GRegisteredCategories.AddOrSetValue(RegistrationKey(AClass, APropertyName), ACategory);
end;

procedure RegisterPropertyCaption(AClass: TClass; const APropertyName, ACaption: string);
begin
  if GRegisteredCaptions = nil then
  begin
    GRegisteredCaptions := TDictionary<string, string>.Create;
  end;

  GRegisteredCaptions.AddOrSetValue(RegistrationKey(AClass, APropertyName), ACaption);
end;

procedure RegisterPropertyHidden(AClass: TClass; const APropertyName: string);
begin
  if GRegisteredHidden = nil then
  begin
    GRegisteredHidden := TDictionary<string, string>.Create;
  end;

  GRegisteredHidden.AddOrSetValue(RegistrationKey(AClass, APropertyName), '');
end;

{ the registration on AClass or its nearest ancestor that has one }
function FindRegistered(ATable: TDictionary<string, string>; AClass: TClass; const APropertyName: string;
  out AValue: string): Boolean;
begin
  AValue := '';
  Result := False;
  if ATable = nil then
  begin
    Exit;
  end;

  var LClass := AClass;
  while Assigned(LClass) do
  begin
    if ATable.TryGetValue(RegistrationKey(LClass, APropertyName), AValue) then
    begin
      Exit(True);
    end;

    LClass := LClass.ClassParent;
  end;
end;

function RegisteredPropertyCategory(AClass: TClass; const APropertyName: string; out ACategory: string): Boolean;
begin
  Result := FindRegistered(GRegisteredCategories, AClass, APropertyName, ACategory);
end;

function RegisteredPropertyCaption(AClass: TClass; const APropertyName: string; out ACaption: string): Boolean;
begin
  Result := FindRegistered(GRegisteredCaptions, AClass, APropertyName, ACaption);
end;

function RegisteredPropertyHidden(AClass: TClass; const APropertyName: string): Boolean;
begin
  var LIgnored: string;
  Result := FindRegistered(GRegisteredHidden, AClass, APropertyName, LIgnored);
end;

{$REGION 'attributes'}
constructor InspectorCategoryAttribute.Create(const AName: string);
begin
  inherited Create;

  FName := AName;
end;

constructor InspectorOrderAttribute.Create(AOrder: Integer);
begin
  inherited Create;

  FOrder := AOrder;
end;

constructor InspectorCaptionAttribute.Create(const AText: string);
begin
  inherited Create;

  FText := AText;
end;

constructor InspectorLangKeyAttribute.Create(const AKey: string);
begin
  inherited Create;

  FKey := AKey;
end;

constructor InspectorHintAttribute.Create(const AText: string);
begin
  inherited Create;

  FText := AText;
end;
{$ENDREGION}

{$REGION 'lookup'}
// 프로퍼티에 붙은 어트리뷰트 중 그 클래스인 첫 번째를 돌려준다. 없으면 nil.
function FindAttr(AProp: TRttiProperty; AClass: TClass): TCustomAttribute;
begin
  Result := nil;

  if not Assigned(AProp) then
  begin
    Exit;
  end;

  for var LAttr in AProp.GetAttributes do
  begin
    if LAttr is AClass then
    begin
      Exit(LAttr);
    end;
  end;

  { 주의: 자손이 다시 공개한 속성(published property Y;)에는 조상 선언의 어트리뷰트가 없다 — 조상을 거슬러 같은 이름의
    선언에서 찾는다. 없으면 TCustomX 를 공개하는 이 라이브러리의 거의 모든 컴포넌트에서 분류·순서·숨김이 사라졌다.
    주의: 조상의 protected 속성에 단 어트리뷰트는 기본 RTTI 범위 밖이라 여기서도 못 본다 — 공개하는 선언에 단다. }
  var LType := AProp.Parent;
  while Assigned(LType) do
  begin
    LType := LType.BaseType;
    if not Assigned(LType) then
    begin
      Break;
    end;

    for var LDecl in LType.GetDeclaredProperties do
    begin
      if System.SysUtils.SameText(LDecl.Name, AProp.Name) then
      begin
        for var LAttr in LDecl.GetAttributes do
        begin
          if LAttr is AClass then
          begin
            Exit(LAttr);
          end;
        end;
      end;
    end;
  end;
end;

function InspectorCategoryOf(AProp: TRttiProperty; out ACategory: string): Boolean;
begin
  ACategory := '';

  var LAttr := FindAttr(AProp, InspectorCategoryAttribute);
  Result := Assigned(LAttr);
  if Result then
  begin
    ACategory := InspectorCategoryAttribute(LAttr).Name;
  end;
end;

function InspectorOrderOf(AProp: TRttiProperty; out AOrder: Integer): Boolean;
begin
  AOrder := 0;

  var LAttr := FindAttr(AProp, InspectorOrderAttribute);
  Result := Assigned(LAttr);
  if Result then
  begin
    AOrder := InspectorOrderAttribute(LAttr).Order;
  end;
end;

function InspectorCaptionOf(AProp: TRttiProperty; out ACaption: string): Boolean;
begin
  ACaption := '';

  var LAttr := FindAttr(AProp, InspectorCaptionAttribute);
  Result := Assigned(LAttr);
  if Result then
  begin
    ACaption := InspectorCaptionAttribute(LAttr).Text;
  end;
end;

function InspectorLangKeyOf(AProp: TRttiProperty; out AKey: string): Boolean;
begin
  AKey := '';

  var LAttr := FindAttr(AProp, InspectorLangKeyAttribute);
  Result := Assigned(LAttr);
  if Result then
  begin
    AKey := InspectorLangKeyAttribute(LAttr).Key;
  end;
end;

function InspectorHintOf(AProp: TRttiProperty; out AHint: string): Boolean;
begin
  AHint := '';

  var LAttr := FindAttr(AProp, InspectorHintAttribute);
  Result := Assigned(LAttr);
  if Result then
  begin
    AHint := InspectorHintAttribute(LAttr).Text;
  end;
end;

function InspectorIsHidden(AProp: TRttiProperty): Boolean;
begin
  Result := Assigned(FindAttr(AProp, InspectorHiddenAttribute));
end;

function InspectorIsReadOnly(AProp: TRttiProperty): Boolean;
begin
  Result := Assigned(FindAttr(AProp, InspectorReadOnlyAttribute));
end;
{$ENDREGION}

initialization

finalization
  GRegisteredCategories.Free;
  GRegisteredCaptions.Free;
end.
