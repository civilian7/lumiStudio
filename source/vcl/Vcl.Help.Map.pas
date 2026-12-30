unit Vcl.Help.Map;

// The context help editor cannot see the app's screens. So when the app exports its control tree as JSON,
// the editor compares it with the help document and points out blanks (cells on screen but not in the document)
// and ghosts (entries only in the document that are gone from the screen). The same dump is also used by an AI as
// context (form structure, adjacent labels, types) when writing help drafts.

interface

{$REGION 'uses'}
uses
  Vcl.WinControls,
  Vcl.WinForms;
{$ENDREGION}

/// <summary>Makes a control's automatic help key.</summary>
/// <param name="AControl">Control to make the key for.</param>
/// <returns><c>FormClass.ControlName</c>, or <c>FormClass.FrameName.ControlName</c> inside a frame.</returns>
/// <remarks>
///   <para>Rule (design §4): FormClass.ControlName, and FormClass.FrameName.ControlName inside a frame.</para>
///   <para>Warning: if <c>Name</c> is empty (runtime created) it returns an empty string — it does not invent
///   a key. An invented one would make the dump and document look consistent while reaching nothing.</para>
/// </remarks>
function HelpAutoKey(AControl: TControl): string;

type
  /// <summary>
  ///   Exports the app's control tree to a JSON file. A separate help editor compares this file with the document to
  ///   point out blanks and ghosts, and it is also used as context for AI help drafting.
  /// </summary>
  /// <remarks>
  ///   See the design document (§6) for the format. The library does not dictate when to export — the app calls it
  ///   from a diagnostic menu or a command line argument.
  ///   <para>Warning: three contracts readers of the dump need to know.</para>
  ///   <para>① On a control that does not implement <c>IAccessibleControl</c>, <c>role</c>, <c>enabled</c> and
  ///   <c>readOnly</c> are left as JSON <c>null</c> without removing the keys. The three are always filled
  ///   together or <c>null</c> together, never partially. "Unknown" differs from "no (false)" —
  ///   filling false would make an AI misjudge it as a "cell that cannot be used".</para>
  ///   <para>② An item whose <c>key</c> is an empty string is a control made at run time with no <c>Name</c>.
  ///   It is an item no document can attach to, so it must be left out of the "cells missing help" count —
  ///   including it inflates "N blanks" and makes the comparison meaningless. Show it to the developer as "no key"
  ///   instead, to prompt giving it a name.</para>
  ///   <para>③ When two or more instances of the same form class are open, the same <c>key</c> appears several
  ///   times (keys are class-based, so duplicates are normal). The reader must merge by key.</para>
  /// </remarks>
  THelpMap = class
  public
    /// <summary>Exports just one form to a JSON file.</summary>
    /// <param name="AForm">Form to export. Does nothing if <c>nil</c>.</param>
    /// <param name="AFileName">Path of the file to save.</param>
    class procedure ExportForm(AForm: TCustomWinForm; const AFileName: string);
    /// <summary>Exports all forms created so far (including invisible ones) to one JSON file.</summary>
    /// <param name="AFileName">Path of the file to save.</param>
    class procedure ExportToFile(const AFileName: string);

    /// <summary>
    ///   Exports a UI dump for writing the user manual to a JSON file.
    ///   A superset of the result of <see cref="ExportToFile"/> with menus, toolbars and actions added.
    /// </summary>
    /// <param name="AFileName">Path of the file to save.</param>
    /// <remarks>
    ///   Warning: <c>ExportToFile</c> holds only the control tree because <c>TMenuItem</c> and <c>TToolItem</c> are
    ///   collection items, not controls, so no recursion catches them (the same cause as VCL's
    ///   <c>UpdateActions</c> being unable to update these items). The skeleton of a manual is "menu path +
    ///   shortcut", so they are walked separately.
    ///   <para><c>menus[].path</c> is a human-readable path with <c>&amp;</c> stripped —
    ///   to compare it literally with the manual's prose ("파일 &gt; 새 문서").</para>
    ///   <para>Warning: values on screen are not included — the whole file is handed to an AI.
    ///   It is the same reason <see cref="HelpMapFillControl"/> leaves out the <c>Text</c> of edit boxes.</para>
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
