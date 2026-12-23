/// <summary>
///   인스펙터 표시 메타데이터 어트리뷰트. 프로퍼티 <b>선언 옆</b>에 붙여 카테고리·순서·
///   캡션·표시 여부·읽기전용·설명을 정한다.
/// </summary>
/// <remarks>
///   주의: <b>왜 어트리뷰트인가.</b> 지금까지 카테고리는 <c>RegisterPropertyInCategory('신원',
///   'GivenName')</c> 처럼 <b>선언과 떨어진 곳에서 문자열로</b> 등록했다 — 프로퍼티 이름을
///   바꾸면 그 등록이 조용히 어긋나고, 컴파일러도 테스트도 잡지 못한다. 어트리뷰트는 선언과
///   함께 움직인다. 문자열 등록은 <b>어트리뷰트를 붙일 수 없는 남의 클래스</b>용으로 남는다.
///
///   주의: <b>편집기 지정은 여기 없다.</b> 이미 타입으로 등록하는 길이 있다 —
///   <c>RegisterInspectorEditor(TypeInfo(TMyRec), TMyRecEditor)</c>
///   (<c>Vcl.Inspector.Editors</c>). 같은 일을 두 갈래로 만들지 않는다.
///
///   주의: 이 유닛은 <b>VCL 에 의존하지 않으며 <c>FBCore</c> 에 있다</b> — 이름은 인스펙터 것이지만
///   위치는 core 다. 어트리뷰트는 <b>메타데이터이지 UI 가 아니다</b>. 인스펙터 패키지에 두면
///   자기 모델에 주석을 붙이려는 데이터 패키지가 <c>FBInspector</c> 를 통째로(그리고 그것이
///   끌어오는 <c>FBGraphics</c>·<c>FBControls.Grid</c>·<c>FBDBControls</c> 까지) 참조해야 한다.
///   <c>FBGenogram</c> 이 실제로 그 경우다.
/// </remarks>
unit System.Inspector.Attributes;

interface

{$REGION 'uses'}
uses
  System.Rtti;
{$ENDREGION}

type
  /// <summary>이 프로퍼티가 속할 카테고리 이름.</summary>
  InspectorCategoryAttribute = class(TCustomAttribute)
  private
    FName: string;
  public
    /// <param name="AName">카테고리 이름. 그대로 표시된다.</param>
    constructor Create(const AName: string);

    /// <summary>카테고리 이름.</summary>
    property Name: string read FName;
  end;

  /// <summary>카테고리 안에서의 정렬 순서. 붙이지 않으면 이름 오름차순을 따른다.</summary>
  InspectorOrderAttribute = class(TCustomAttribute)
  private
    FOrder: Integer;
  public
    /// <param name="AOrder">작을수록 위. 음수도 된다.</param>
    constructor Create(AOrder: Integer);

    /// <summary>정렬 순서 값.</summary>
    property Order: Integer read FOrder;
  end;

  /// <summary>표시 캡션. 붙이지 않으면 프로퍼티 이름을 그대로 쓴다.</summary>
  InspectorCaptionAttribute = class(TCustomAttribute)
  private
    FText: string;
  public
    /// <param name="AText">표시할 캡션.</param>
    constructor Create(const AText: string);

    /// <summary>표시할 캡션.</summary>
    property Text: string read FText;
  end;

  /// <summary>
  ///   캡션을 번역 사전에서 찾을 키. <see cref="InspectorCaptionAttribute"/> 보다 우선한다.
  /// </summary>
  /// <remarks>
  ///   주의: 번역이 없으면 <c>InspectorCaption</c> → 프로퍼티 이름 순으로 물러난다. 키를 그대로
  ///   화면에 내보내지 않는다 — 사용자에게 <c>gn.person.givenname</c> 이 보이면 그것 자체가
  ///   결함이다.
  /// </remarks>
  InspectorLangKeyAttribute = class(TCustomAttribute)
  private
    FKey: string;
  public
    /// <param name="AKey">번역 키.</param>
    constructor Create(const AKey: string);

    /// <summary>번역 키.</summary>
    property Key: string read FKey;
  end;

  /// <summary>인스펙터에 내지 않는다. 노출은 필요하지만 보이면 안 되는 것(예: 내부 Id).</summary>
  InspectorHiddenAttribute = class(TCustomAttribute);

  /// <summary>쓰기 가능한 프로퍼티라도 인스펙터에서는 읽기 전용으로 둔다(파생값 등).</summary>
  InspectorReadOnlyAttribute = class(TCustomAttribute);

  /// <summary>행을 고를 때 보여 줄 설명.</summary>
  InspectorHintAttribute = class(TCustomAttribute)
  private
    FText: string;
  public
    /// <param name="AText">설명 문구.</param>
    constructor Create(const AText: string);

    /// <summary>설명 문구.</summary>
    property Text: string read FText;
  end;

/// <summary>프로퍼티에 붙은 카테고리를 읽는다.</summary>
/// <param name="AProp">대상 프로퍼티. <c>nil</c> 이면 False.</param>
/// <param name="ACategory">찾았을 때 카테고리 이름. 못 찾으면 빈 문자열.</param>
/// <returns>어트리뷰트가 있으면 True.</returns>
function InspectorCategoryOf(AProp: TRttiProperty; out ACategory: string): Boolean;
/// <summary>프로퍼티에 붙은 정렬 순서를 읽는다.</summary>
/// <param name="AProp">대상 프로퍼티. <c>nil</c> 이면 False.</param>
/// <param name="AOrder">찾았을 때 순서 값. 못 찾으면 0.</param>
/// <returns>어트리뷰트가 있으면 True.</returns>
function InspectorOrderOf(AProp: TRttiProperty; out AOrder: Integer): Boolean;
/// <summary>프로퍼티에 붙은 캡션을 읽는다.</summary>
/// <param name="AProp">대상 프로퍼티. <c>nil</c> 이면 False.</param>
/// <param name="ACaption">찾았을 때 캡션. 못 찾으면 빈 문자열.</param>
/// <returns>어트리뷰트가 있으면 True.</returns>
function InspectorCaptionOf(AProp: TRttiProperty; out ACaption: string): Boolean;
/// <summary>프로퍼티에 붙은 번역 키를 읽는다.</summary>
/// <param name="AProp">대상 프로퍼티. <c>nil</c> 이면 False.</param>
/// <param name="AKey">찾았을 때 번역 키. 못 찾으면 빈 문자열.</param>
/// <returns>어트리뷰트가 있으면 True.</returns>
function InspectorLangKeyOf(AProp: TRttiProperty; out AKey: string): Boolean;
/// <summary>프로퍼티에 붙은 설명을 읽는다.</summary>
/// <param name="AProp">대상 프로퍼티. <c>nil</c> 이면 False.</param>
/// <param name="AHint">찾았을 때 설명. 못 찾으면 빈 문자열.</param>
/// <returns>어트리뷰트가 있으면 True.</returns>
function InspectorHintOf(AProp: TRttiProperty; out AHint: string): Boolean;
/// <summary>인스펙터에서 감출 프로퍼티인가.</summary>
/// <param name="AProp">대상 프로퍼티. <c>nil</c> 이면 False.</param>
/// <returns><c>InspectorHidden</c> 이 붙어 있으면 True.</returns>
function InspectorIsHidden(AProp: TRttiProperty): Boolean;
/// <summary>인스펙터에서 읽기 전용으로 둘 프로퍼티인가.</summary>
/// <param name="AProp">대상 프로퍼티. <c>nil</c> 이면 False.</param>
/// <returns><c>InspectorReadOnly</c> 가 붙어 있으면 True.</returns>
function InspectorIsReadOnly(AProp: TRttiProperty): Boolean;

/// <summary>
///   등록으로 카테고리를 준다 — 어트리뷰트를 붙일 수 없는 클래스용(델파이의
///   <c>RegisterPropertyInCategory(Category, ComponentClass, PropertyName)</c>). 디자인 패키지의 Register 에서
///   <c>RegisterComponents</c> 와 함께 부른다.
/// </summary>
/// <param name="ACategory">카테고리 이름.</param>
/// <param name="AClass">이 클래스와 그 자손의 속성에 건다.</param>
/// <param name="APropertyName">속성 이름(대소문자 무관).</param>
/// <remarks>주의: 같은 속성에 어트리뷰트가 있으면 어트리뷰트가 이긴다 — 선언에 붙은 것이 먼저다.</remarks>
procedure RegisterPropertyInCategory(const ACategory: string; AClass: TClass; const APropertyName: string);
/// <summary>등록으로 캡션을 준다(어트리뷰트 <c>InspectorCaption</c> 과 같은 뜻, 붙일 수 없는 클래스용).</summary>
/// <param name="AClass">이 클래스와 그 자손의 속성에 건다.</param>
/// <param name="APropertyName">속성 이름(대소문자 무관).</param>
/// <param name="ACaption">인스펙터에 보일 이름.</param>
procedure RegisterPropertyCaption(AClass: TClass; const APropertyName, ACaption: string);
/// <summary>
///   등록으로 속성·이벤트를 인스펙터에서 감춘다 — 조상이 <c>published</c> 한 것을 이 클래스에서만 빼고 싶을 때
///   (예: 툴바 단추에는 마우스·키보드 이벤트가 필요 없다). 어트리뷰트 <c>InspectorHidden</c> 과 같은 뜻이지만
///   선언을 고치지 않고 자손 클래스에 건다. 폼 파일의 읽기·쓰기에는 영향이 없다.
/// </summary>
/// <param name="AClass">이 클래스와 그 자손에 건다.</param>
/// <param name="APropertyName">속성·이벤트 이름(대소문자 무관).</param>
procedure RegisterPropertyHidden(AClass: TClass; const APropertyName: string);
/// <summary>AClass(또는 조상)에 <see cref="RegisterPropertyHidden"/> 로 감추기로 등록된 속성인가.</summary>
function RegisteredPropertyHidden(AClass: TClass; const APropertyName: string): Boolean;
/// <summary>AClass(또는 조상)에 등록된 AProp 의 카테고리. 가까운 클래스의 등록이 이긴다.</summary>
function RegisteredPropertyCategory(AClass: TClass; const APropertyName: string; out ACategory: string): Boolean;
/// <summary>AClass(또는 조상)에 등록된 AProp 의 캡션. 가까운 클래스의 등록이 이긴다.</summary>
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
