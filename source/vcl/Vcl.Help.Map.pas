unit Vcl.Help.Map;

// 컨텍스트 도움말 편집기는 앱 화면을 볼 수 없다. 그래서 앱이 자기 컨트롤 트리를 JSON 으로
// 내보내면 편집기가 도움말 문서와 대조해 공백(화면에는 있는데 문서에 없는 칸)과
// 유령(문서에만 있고 화면에서 사라진 항목)을 짚어 준다. 같은 덤프는 AI 가 도움말 초안을
// 쓸 때 맥락(폼 구조·옆 라벨·타입)으로도 쓰인다.

interface

{$REGION 'uses'}
uses
  Vcl.WinControls,
  Vcl.WinForms;
{$ENDREGION}

/// <summary>컨트롤의 자동 도움말 키를 만듭니다.</summary>
/// <param name="AControl">키를 만들 대상 컨트롤.</param>
/// <returns><c>폼클래스.컨트롤이름</c>, 프레임 안이면 <c>폼클래스.프레임이름.컨트롤이름</c>.</returns>
/// <remarks>
///   <para>규칙(설계 §4): 폼클래스.컨트롤이름, 프레임 안이면 폼클래스.프레임이름.컨트롤이름.</para>
///   <para>주의: <c>Name</c> 이 비어 있으면(런타임 생성) <b>빈 문자열</b>을 돌려준다 — 키를 지어내지
///   않는다. 지어내면 덤프와 문서가 맞아 보이는데 실제로는 아무 데도 안 닿는다.</para>
/// </remarks>
function HelpAutoKey(AControl: TControl): string;

type
  /// <summary>
  ///   앱의 컨트롤 트리를 JSON 파일로 내보냅니다. 별도 도움말 편집기가 이 파일과 문서를
  ///   대조해 공백·유령을 짚고, AI 도움말 초안 작성의 맥락으로도 씁니다.
  /// </summary>
  /// <remarks>
  ///   포맷은 설계서(§6) 참조. 라이브러리는 내보낼 시점을 강제하지 않는다 — 앱이 진단
  ///   메뉴나 명령행 인자에서 부른다.
  ///   <para>주의: <b>덤프를 읽는 쪽이 알아야 할 계약 셋.</b></para>
  ///   <para>① <c>role</c>·<c>enabled</c>·<c>readOnly</c> 는 <c>IAccessibleControl</c> 을 구현하지
  ///   않은 컨트롤에서 <b>키를 지우지 않고 JSON <c>null</c></b> 로 남긴다. 셋은 언제나 함께
  ///   채워지거나 함께 <c>null</c> 이며 부분 채움이 없다. 「모른다」와 「아니다(false)」는 다르다 —
  ///   false 로 채우면 AI 가 「사용할 수 없는 칸」으로 오판한다.</para>
  ///   <para>② <c>key</c> 가 <b>빈 문자열</b>인 항목은 런타임에 만들어져 <c>Name</c> 이 없는
  ///   컨트롤이다. <b>문서를 붙일 수 없는 항목</b>이므로 「도움말이 빠진 칸」 집계에서 빼야 한다 —
  ///   넣으면 「공백 N」이 부풀어 대조 기능 자체가 무의미해진다. 대신 개발자에게 「키 없음」으로
  ///   보여 이름을 붙이도록 유도한다.</para>
  ///   <para>③ 같은 폼 <b>클래스</b>의 인스턴스가 둘 이상 열려 있으면 같은 <c>key</c> 가 여러 번
  ///   실린다(키는 클래스 기준이므로 중복이 정상이다). 읽는 쪽이 키로 합쳐야 한다.</para>
  /// </remarks>
  THelpMap = class
  public
    /// <summary>폼 하나만 JSON 파일로 내보냅니다.</summary>
    /// <param name="AForm">내보낼 폼. <c>nil</c> 이면 아무 일도 하지 않습니다.</param>
    /// <param name="AFileName">저장할 파일 경로.</param>
    class procedure ExportForm(AForm: TCustomWinForm; const AFileName: string);
    /// <summary>지금 만들어진(보이지 않는 것도 포함) 모든 폼을 하나의 JSON 파일로 내보냅니다.</summary>
    /// <param name="AFileName">저장할 파일 경로.</param>
    class procedure ExportToFile(const AFileName: string);

    /// <summary>
    ///   사용자 설명서 작성용 UI 덤프를 JSON 파일로 내보냅니다.
    ///   <see cref="ExportToFile"/> 의 결과에 <b>메뉴·툴바·액션</b>을 더한 상위집합입니다.
    /// </summary>
    /// <param name="AFileName">저장할 파일 경로.</param>
    /// <remarks>
    ///   주의: <c>ExportToFile</c> 이 컨트롤 트리만 담는 까닭은 <c>TMenuItem</c>·<c>TToolItem</c>
    ///   이 컨트롤이 아니라 <b>컬렉션 항목</b>이라 어느 재귀에도 걸리지 않기 때문이다
    ///   (VCL 의 <c>UpdateActions</c> 가 이 항목들을 갱신하지 못하는 것과 같은 원인).
    ///   설명서의 뼈대는 「메뉴 경로 + 단축키」이므로 그것을 따로 훑는다.
    ///   <para><c>menus[].path</c> 는 <c>&amp;</c> 를 걷어낸 <b>사람이 읽는 경로</b>다 —
    ///   설명서 산문과 글자 그대로 대조하기 위해서다(«파일 &gt; 새 문서»).</para>
    ///   <para>주의: <b>화면에 있는 값은 담지 않는다</b> — 이 파일은 통째로 AI 에게 넘어간다.
    ///   <see cref="HelpMapFillControl"/> 이 편집칸의 <c>Text</c> 를 빼는 것과 같은 이유다.</para>
    /// </remarks>
    class procedure ExportUI(const AFileName: string);
  end;

implementation

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  System.DateUtils,
  System.TypInfo,
  System.Variants,
  System.IOUtils,
  System.Generics.Collections,
  System.Actions,
  Vcl.ActionList,
  Vcl.ActnList,
  Vcl.Menus,
  System.Json,
  System.JsonHelpers,
  Vcl.Bar,
  Vcl.UIAProvider;
{$ENDREGION}

function HelpAutoKey(AControl: TControl): string;
begin
  Result := '';

  if not Assigned(AControl) then
  begin
    Exit;
  end;

  if AControl.Name = '' then
  begin
    Exit;
  end;

  { 주의: 두 번째 인자가 False 여야 한다 — 기본값 True 는 <b>최상위</b> 폼을 돌려준다.
    이 저장소에는 폼을 컨트롤로 끼워 넣는 자리가 실제로 있고(리포트 디자이너), 그때 키는
    바깥 폼 이름으로 나는데 같은 JSON 노드의 형제 필드 class 는 안쪽 폼이라
    <b>한 파일 안에서 자기모순</b>이 난다. 설계 §4 의 「폼클래스」는 소유 폼이다. }
  var LForm := GetParentForm(AControl, False);
  if not Assigned(LForm) then
  begin
    Exit;
  end;

  var LFrameName := '';
  { 주의: 소유 폼에서 멈춘다 — 끼워 넣은 폼이면 그 위로 바깥 폼의 프레임이 있는데, 그 이름이 안쪽 폼의 키에 섞였다. }
  var LParent := AControl.Parent;
  while Assigned(LParent) and (LParent <> LForm) do
  begin
    if LParent is TWinFrame then
    begin
      if LParent.Name = '' then
      begin
        Exit;
      end;

      LFrameName := LParent.Name;
      Break;
    end;

    LParent := LParent.Parent;
  end;

  if LFrameName <> '' then
  begin
    Result := Format('%s.%s.%s', [LForm.ClassName, LFrameName, AControl.Name]);
  end
  else
  begin
    Result := Format('%s.%s', [LForm.ClassName, AControl.Name]);
  end;
end;

// 앱이 Application.Title 을 안 정했을 때의 폴백 — 덤프의 app 필드가 비지 않게 실행파일명을 쓴다.
function HelpMapAppName: string;
begin
  Result := Application.Title;
  if Result = '' then
  begin
    Result := TPath.GetFileNameWithoutExtension(ParamStr(0));
  end;
end;

// 폼 바로 아래부터 컨트롤 바로 위까지의 부모 이름을 순서대로 이어 붙인다(폼·컨트롤 자신 제외).
function HelpMapControlPath(AControl: TControl; AForm: TCustomWinForm): string;
begin
  var LNames := TList<string>.Create;
  try
    var LParent := AControl.Parent;
    while Assigned(LParent) and (LParent <> AForm) do
    begin
      LNames.Insert(0, LParent.Name);
      LParent := LParent.Parent;
    end;

    Result := string.Join('/', LNames.ToArray);
  finally
    LNames.Free;
  end;
end;

{ TControl 에는 Caption 이 없어 RTTI 로 있는지부터 확인한다 — 없는 갈래(예: 편집칸)는 빈 문자열.
  주의: 편집칸의 Text 를 대신 담지 <b>않는다</b>. 그 자리에는 화면에 들어 있던 실제 값(환자 이름 등)이
  담기는데, 이 파일은 AI 에게 통째로 넘어간다. 편집칸의 뜻은 옆 라벨(label)이 담는다. }
function HelpMapControlCaption(AControl: TControl): string;
begin
  Result := '';

  if IsPublishedProp(AControl, 'Caption') then
  begin
    Result := VarToStr(GetPropValue(AControl, 'Caption'));
  end;
end;

// TUIARole 이름의 "ur" 접두어를 뗀 값을 role 필드로 쓴다(urEdit → Edit).
function HelpMapRoleName(ARole: TUIARole): string;
begin
  Result := GetEnumName(TypeInfo(TUIARole), Ord(ARole));
  if Copy(Result, 1, 2) = 'ur' then
  begin
    Result := Copy(Result, 3, MaxInt);
  end;
end;

procedure HelpMapFillControl(ANode: TJsonObject; AControl: TControl; AForm: TCustomWinForm);
begin
  var LKey := AControl.HelpKeyword;
  if LKey = '' then
  begin
    LKey := HelpAutoKey(AControl);
  end;

  ANode.S['key'] := LKey;
  ANode.S['name'] := AControl.Name;
  ANode.S['type'] := AControl.ClassName;
  ANode.S['path'] := HelpMapControlPath(AControl, AForm);
  ANode.S['caption'] := HelpMapControlCaption(AControl);
  { 주의: 긴 힌트를 담는다 — 「짧은|긴」 형식이면 Hint 원문은 두 쪽이 붙은 문자열이다.
    도움말 표시 경로도 GetLongHint 를 쓰므로, 원문을 담으면 덤프의 값과 사용자가 실제로
    보는 값이 달라져 편집기가 엉뚱한 것을 참고하게 된다. }
  ANode.S['hint'] := GetLongHint(AControl.Hint);
  ANode.S['label'] := UIALabelNameOf(AControl);

  var LAcc: IAccessibleControl;
  if Supports(AControl, IAccessibleControl, LAcc) then
  begin
    ANode.S['role'] := HelpMapRoleName(LAcc.UIARole);
    ANode.B['enabled'] := LAcc.UIAEnabled;
    ANode.B['readOnly'] := LAcc.UIAReadOnly;
  end
  else
  begin
    // 미구현 컨트롤 — "모른다" 를 명시적 null 로 남긴다. "없다"(false)로 채우면 AI 가 오판한다.
    ANode.Values['role'] := Null;
    ANode.Values['enabled'] := Null;
    ANode.Values['readOnly'] := Null;
  end;
end;

procedure HelpMapAddControls(AControls: TJsonArray; AParent: TWinControl; AForm: TCustomWinForm);
begin
  for var I := 0 to AParent.ControlCount - 1 do
  begin
    var LControl := AParent.Controls[I];
    HelpMapFillControl(AControls.AddObject, LControl, AForm);

    if LControl is TWinControl then
    begin
      HelpMapAddControls(AControls, TWinControl(LControl), AForm);
    end;
  end;
end;

procedure HelpMapFillForm(ANode: TJsonObject; AForm: TCustomWinForm);
begin
  ANode.S['class'] := AForm.ClassName;
  ANode.S['caption'] := AForm.Caption;

  HelpMapAddControls(ANode.A['controls'], AForm, AForm);
end;

{ 캡션에서 가속키 표시를 걷어내 '사람이 부르는 이름'만 남긴다.

  주의: <b>'&' 만 떼면 모자란다.</b> 한국어 UI 의 관례는 «파일(&F)» 라 '&' 만 떼면 «파일(F)» 가
  남는데, 설명서 산문은 «파일» 이라고 쓴다. 그대로 두면 게이트가 <b>모든 메뉴에서</b>
  「앱에 없는 메뉴」라고 실패한다.
  그래서 «(&X)» 꼴은 앞의 공백까지 통째로 뗀다. 영문 «&File» 은 '&' 만 떼면 된다. }
function HelpMapPlainCaption(const ACaption: string): string;
begin
  Result := ACaption;

  var LPos := Pos('(&', Result);
  while LPos > 0 do
  begin
    { '(&X)' — X 는 한 글자. 닫는 괄호가 바로 뒤가 아니면 가속키 표시가 아니다. }
    if (Length(Result) >= LPos + 3) and (Result[LPos + 3] = ')') then
    begin
      var LFrom := LPos;

      { 앞에 공백이 있으면 함께 뗀다 — «저장 (&S)» 가 «저장 » 으로 남지 않게. }
      if (LFrom > 1) and (Result[LFrom - 1] = ' ') then
      begin
        Dec(LFrom);
      end;

      Delete(Result, LFrom, LPos + 3 - LFrom + 1);
    end
    else
    begin
      Break;
    end;

    LPos := Pos('(&', Result);
  end;

  { 주의: 「&&」 는 글자 & 다 — 통째로 지우면 「R&&D 보고서」 가 「RD 보고서」 로 나가 원고의 「R&D 보고서」 가 없는 메뉴로
    걸렸다. 먼저 자리표로 바꿔 두고 가속키 & 만 지운다. }
  Result := StringReplace(Result, '&&', #0, [rfReplaceAll]);
  Result := StringReplace(Result, '&', '', [rfReplaceAll]);
  Result := StringReplace(Result, #0, '&', [rfReplaceAll]);
end;

{ 메뉴 항목을 경로와 함께 평평하게 편다.
  설명서는 트리가 아니라 「파일 > 새 문서」라는 한 줄을 쓰므로, 읽는 쪽이 다시 이어붙이지
  않게 여기서 완성해 준다. }
procedure HelpMapAddMenuItems(AArr: TJsonArray; AItems: TMenuItems; const APrefix: string);
begin
  if not Assigned(AItems) then
  begin
    Exit;
  end;

  for var I := 0 to AItems.Count - 1 do
  begin
    var LItem := AItems[I];

    if LItem.IsSeparator then
    begin
      Continue;
    end;

    var LCaption := HelpMapPlainCaption(LItem.Caption);

    if LCaption = '' then
    begin
      Continue;   // 컨트롤 자리(글꼴 콤보 등) — 설명서가 경로로 가리킬 대상이 아니다
    end;

    var LPath := LCaption;
    if APrefix <> '' then
    begin
      LPath := APrefix + ' > ' + LCaption;
    end;

    var LNode := AArr.AddObject;
    LNode.S['path'] := LPath;
    LNode.S['name'] := LItem.Name;
    LNode.S['caption'] := LCaption;
    LNode.S['shortcut'] := LItem.Shortcut;
    LNode.S['hint'] := LItem.Hint;
    LNode.S['icon'] := LItem.IconName;
    LNode.B['enabled'] := LItem.Enabled;
    LNode.B['visible'] := LItem.Visible;

    if Assigned(LItem.Action) then
    begin
      LNode.S['action'] := LItem.Action.Name;
    end
    else
    begin
      LNode.Values['action'] := Null;
    end;

    var LHasChildren := Assigned(LItem.Items) and (LItem.Items.Count > 0);
    LNode.B['submenu'] := LHasChildren;

    if LHasChildren then
    begin
      HelpMapAddMenuItems(AArr, LItem.Items, LPath);
    end;
  end;
end;

procedure HelpMapAddToolItems(AArr: TJsonArray; ABar: TToolBar);
begin
  if not Assigned(ABar) or not Assigned(ABar.Items) then
  begin
    Exit;
  end;

  for var I := 0 to ABar.Items.Count - 1 do
  begin
    var LItem := ABar.Items[I];

    var LNode := AArr.AddObject;
    LNode.S['bar'] := ABar.Name;
    LNode.S['name'] := LItem.Name;
    LNode.S['caption'] := HelpMapPlainCaption(LItem.Caption);
    { 아이콘만 있는 단추는 캡션이 비고 Hint 가 유일한 설명이다 — 설명서가 그것을 쓴다. }
    LNode.S['hint'] := GetLongHint(LItem.Hint);
    LNode.S['icon'] := LItem.IconName;
    LNode.B['enabled'] := LItem.Enabled;
    LNode.B['visible'] := LItem.Visible;

    if Assigned(LItem.Action) then
    begin
      LNode.S['action'] := LItem.Action.Name;
    end
    else
    begin
      LNode.Values['action'] := Null;
    end;
  end;
end;

procedure HelpMapAddActions(AArr: TJsonArray; AOwner: TComponent);
begin
  var LLists: TArray<TCustomActionList> := nil;
  { 폼의 명령 — 폼이 소유하지 않는 목록이다 }
  if Assigned(CommandActionList) and Assigned(CommandActionList(AOwner)) then
  begin
    LLists := [CommandActionList(AOwner)];
  end;

  for var I := 0 to AOwner.ComponentCount - 1 do
  begin
    if AOwner.Components[I] is TActionList then
    begin
      LLists := LLists + [TCustomActionList(AOwner.Components[I])];
    end;
  end;

  for var LList in LLists do
  begin
    for var J := 0 to LList.ActionCount - 1 do
    begin
      var LAct := LList.Actions[J];

      var LNode := AArr.AddObject;
      LNode.S['name'] := LAct.Name;
      LNode.S['category'] := LAct.Category;

      if LAct is TCustomAction then
      begin
        var LCustom := TCustomAction(LAct);
        LNode.S['caption'] := HelpMapPlainCaption(LCustom.Caption);
        LNode.S['hint'] := GetLongHint(LCustom.Hint);
        LNode.S['shortcut'] := ShortCutToText(LCustom.ShortCut);
        LNode.B['enabled'] := LCustom.Enabled;
      end
      else
      begin
        LNode.Values['caption'] := Null;
        LNode.Values['hint'] := Null;
        LNode.Values['shortcut'] := Null;
        LNode.Values['enabled'] := Null;
      end;
    end;
  end;
end;

{ 컨트롤 트리를 내려가며 메뉴바·툴바를 찾는다.
  주의: 바 자체는 컨트롤이라 트리에 있지만 그 '항목'은 컬렉션이라 없다 — 그래서 여기서 판다. }
procedure HelpMapCollectBars(AParent: TWinControl; AMenus, ATools: TJsonArray);
begin
  for var I := 0 to AParent.ControlCount - 1 do
  begin
    var LControl := AParent.Controls[I];

    if LControl is TMenuBar then
    begin
      HelpMapAddMenuItems(AMenus, TMenuBar(LControl).Items, '');
    end
    else
    if LControl is TToolBar then
    begin
      HelpMapAddToolItems(ATools, TToolBar(LControl));
    end;

    if LControl is TWinControl then
    begin
      HelpMapCollectBars(TWinControl(LControl), AMenus, ATools);
    end;
  end;
end;

{$REGION 'THelpMap'}
class procedure THelpMap.ExportForm(AForm: TCustomWinForm; const AFileName: string);
begin
  if not Assigned(AForm) then
  begin
    Exit;
  end;

  var LRoot := TJsonObject.Create;
  try
    LRoot.S['app'] := HelpMapAppName;
    LRoot.S['generated'] := DateToISO8601(Now, False);

    HelpMapFillForm(LRoot.A['forms'].AddObject, AForm);

    TJsonHelper.SaveObjectToFile(LRoot, AFileName, True);
  finally
    LRoot.Free;
  end;
end;

class procedure THelpMap.ExportToFile(const AFileName: string);
begin
  var LRoot := TJsonObject.Create;
  try
    LRoot.S['app'] := HelpMapAppName;
    LRoot.S['generated'] := DateToISO8601(Now, False);

    var LForms := LRoot.A['forms'];
    for var I := 0 to Screen.WinFormCount - 1 do
    begin
      HelpMapFillForm(LForms.AddObject, Screen.WinForms[I]);
    end;

    TJsonHelper.SaveObjectToFile(LRoot, AFileName, True);
  finally
    LRoot.Free;
  end;
end;

class procedure THelpMap.ExportUI(const AFileName: string);
begin
  var LRoot := TJsonObject.Create;
  try
    LRoot.S['app'] := HelpMapAppName;
    LRoot.S['generated'] := DateToISO8601(Now, False);

    var LForms := LRoot.A['forms'];
    var LMenus := LRoot.A['menus'];
    var LTools := LRoot.A['toolbars'];
    var LActions := LRoot.A['actions'];

    for var I := 0 to Screen.WinFormCount - 1 do
    begin
      var LForm := Screen.WinForms[I];

      HelpMapFillForm(LForms.AddObject, LForm);
      HelpMapAddActions(LActions, LForm);
      HelpMapCollectBars(LForm, LMenus, LTools);
    end;

    { 주의: 액션 목록은 데이터 모듈에 두는 일이 흔하다 — 폼만 보면 메뉴 노드의 action 이 actions[] 에 없어 설명서 검사가
      단축키·분류를 찾지 못한다. }
    for var I := 0 to Screen.DataModuleCount - 1 do
    begin
      HelpMapAddActions(LActions, Screen.DataModules[I]);
    end;

    TJsonHelper.SaveObjectToFile(LRoot, AFileName, True);
  finally
    LRoot.Free;
  end;
end;
{$ENDREGION}

end.
