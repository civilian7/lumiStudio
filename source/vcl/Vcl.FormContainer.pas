/// <summary>
///   Page control that embeds a TForm on each page (tab).
///   Extends TPageControl: instantiates the form class given to AddForm and embeds it on the page with alClient,
///   without caption or border.
/// </summary>
unit Vcl.FormContainer;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Forms,
  Vcl.PageControl;
{$ENDREGION}

resourcestring
  SClassNameEmpty = '클래스 이름이 비어 있습니다.';
  // Warning: the original joined two literals with 'sLineBreak', but sLineBreak is not a compile time constant (it is a
  // var in System.SysUtils) and cannot be used in a resourcestring literal. Replaced with #13#10, which gives the same
  // value (Win64=CRLF) - the text itself did not change.
  SClassNotRegistered = '등록되지 않은 클래스입니다: %s'#13#10'해당 유닛의 initialization 에 RegisterClass(%s) 를 추가하세요.';
  SNotDescendantOf = '%s 는 %s 파생이 아닙니다.';
  SNotFormOrFrame = '%s 는 TForm 도 TWinFrame 도 아닙니다.';

type
  /// <summary>Form or frame container error (unregistered class and so on).</summary>
  EFormContainerError = class(Exception);


  /// <summary>Frame class reference (metaclass) to embed. Argument type of AddFrame.</summary>
  TFrameClass = class of TWinFrame;

  /// <summary>
  ///   Page control that embeds a TForm per page. Each tab holds one form as pure content (no caption or border).
  ///   The form's lifetime depends on its page, so closing a tab also frees the embedded form.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TFormPageControl = class(TPageControl)
  private
    function  EmbedContent(APage: TPageTabSheet; AControl: TWinControl): TWinControl;
    function  FindEmbeddedForm(APage: TPageTabSheet): TForm;
    function  GetForm(AIndex: Integer): TForm;
    function  NewPage(const ACaption: string): TPageTabSheet;
    function  ResolveClass(const AClassName: string; AExpected: TClass): TPersistentClass;
  public
    /// <summary>
    ///   Creates a new page (tab), instantiates AFormClass and embeds it on that page with alClient, without caption
    ///   or border. The Owner of the created form is the page, so closing the tab frees the form too.
    /// </summary>
    /// <param name="AFormClass">
    ///   TForm descendant class to embed. It must be a form with a DFM resource (the standard Create is used).
    ///   If nil, does nothing and returns nil.
    /// </param>
    /// <param name="ACaption">
    ///   Tab title. If empty, the form's Caption is used, and if that is empty too, the form's ClassName.
    /// </param>
    /// <returns>The embedded form instance. nil if AFormClass is nil.</returns>
    function AddForm(AFormClass: TFormClass; const ACaption: string = ''): TForm; overload;

    /// <summary>
    ///   Creates a form by class name only and embeds it in a new tab.
    ///   The class must be registered beforehand with <c>RegisterClass</c> (or <c>RegisterClasses</c>).
    /// </summary>
    /// <param name="AClassName">Registered form class name (for example <c>'TfrmCustomer'</c>).</param>
    /// <param name="ACaption">Tab title. If empty it is decided in the order form Caption, ClassName.</param>
    /// <returns>The embedded form instance.</returns>
    /// <exception cref="EFormContainerError">
    ///   When the name is not registered or the registered class is not a <c>TForm</c> descendant.
    /// </exception>
    /// <remarks>
    ///   Warning: registration is the app's job. Put <c>RegisterClass(TfrmCustomer)</c> in the unit's
    ///   <c>initialization</c>, and screen switching logic can open screens by name string without using the form unit
    ///   (menu, settings, script integration). Forgetting to register does not fail silently; it raises an exception
    ///   containing the class name.
    /// </remarks>
    function AddForm(const AClassName: string; const ACaption: string = ''): TForm; overload;

    /// <summary>
    ///   Creates a frame and embeds it in a new tab. Use it for screen units lighter than a form.
    /// </summary>
    /// <param name="AFrameClass">A <c>TWinFrame</c> descendant class to embed. Returns nil if nil.</param>
    /// <param name="ACaption">Tab title. If empty the class name is used.</param>
    /// <returns>The embedded frame instance.</returns>
    function AddFrame(AFrameClass: TFrameClass; const ACaption: string = ''): TWinFrame; overload;

    /// <summary>Creates a frame by class name only and embeds it in a new tab.</summary>
    /// <param name="AClassName">Registered frame class name (for example <c>'TframeOrders'</c>).</param>
    /// <param name="ACaption">Tab title. If empty the class name is used.</param>
    /// <returns>The embedded frame instance.</returns>
    /// <exception cref="EFormContainerError">
    ///   When the name is not registered or the registered class is not a <c>TWinFrame</c> descendant.
    /// </exception>
    function AddFrame(const AClassName: string; const ACaption: string = ''): TWinFrame; overload;

    /// <summary>
    ///   Opens a screen by name, or activates its tab if it is already open.
    ///   Works out by itself whether the registered one is a form or a frame.
    /// </summary>
    /// <param name="AClassName">Registered form or frame class name.</param>
    /// <param name="ACaption">Tab title (used only when newly created).</param>
    /// <returns>The embedded form or frame.</returns>
    /// <exception cref="EFormContainerError">When the name is not registered.</exception>
    /// <remarks>
    ///   Warning: the purpose is to prevent opening the same screen twice. Tabs piling up when the same menu item is
    ///   clicked repeatedly is a common annoyance.
    /// </remarks>
    function OpenByName(const AClassName: string; const ACaption: string = ''): TWinControl;

    /// <summary>Finds the tab index where content of the given class name is embedded.</summary>
    /// <param name="AClassName">Form or frame class name to find (case insensitive).</param>
    /// <returns>Tab index. -1 if none.</returns>
    function IndexOfClass(const AClassName: string): Integer;

    /// <summary>
    ///   Returns the form embedded on the currently active tab. nil if there is no active tab or no form.
    /// </summary>
    /// <returns>The embedded form of the active page, or nil.</returns>
    function ActiveForm: TForm;

    /// <summary>
    ///   Returns the form embedded on page AIndex. nil if out of range or there is no form (for example an ordinary
    ///   tab without a form made with AddTab).
    /// </summary>
    property Forms[AIndex: Integer]: TForm read GetForm;
  end;

implementation

{$REGION 'uses'}
uses
  System.Lang;
{$ENDREGION}

{$REGION 'TFormPageControl'}
function TFormPageControl.AddForm(AFormClass: TFormClass; const ACaption: string): TForm;
begin
  if AFormClass = nil then
  begin
    Exit(nil);
  end;

  { 1) 새 페이지 생성(임시 캡션) — 폼 캡션을 읽어 확정하기 전에 자리부터 확보.
       페이지가 폼의 Owner 가 되므로 페이지를 먼저 만든다. }
  var LPage := AddTab('');

  { 2) 폼 인스턴스화 — Owner=페이지: 탭(페이지) 제거 시 폼도 자동 해제(수명 종속)
       주의: 생성자가 예외를 내면(없는 프로퍼티, DB 연결 실패) 방금 만든 빈 탭을 걷어 낸다 — 남기면 캡션 없는 탭이
       시도할 때마다 하나씩 는다. }
  try
    Result := AFormClass.Create(LPage);
  except
    LPage.Free;
    raise;
  end;

  { 3) 탭 캡션 확정: 지정값 우선 → 폼 Caption → ClassName }
  var LCaption := ACaption;
  if LCaption = '' then
  begin
    if Result.Caption <> '' then
    begin
      LCaption := Result.Caption;
    end
    else
    begin
      LCaption := Result.ClassName;
    end;
  end;

  LPage.Caption := LCaption;

  { 4) 캡션/테두리 제거 후 페이지에 alClient 임베드.
       순서: Visible=False → 임베드 스타일 → Parent(먼저) → Align → Visible=True.
       Show/ShowModal 금지 — 임베드 폼은 자식 윈도우이므로 Visible 만 토글한다. }
  Result.Visible := False;
  Result.Embedded := True;       // OS/커스텀 캡션·테두리 억제(핸들 생성 전 설정)
  Result.BorderStyle := bsNone;  // OS 프레임 제거(임베드 모드와 함께 확실히)
  Result.Position := poDesigned; // poScreenCenter/poDefault 면 임베드 위치가 어긋남
  Result.Parent := LPage;        // 주의: Parent 먼저 — 핸들 확보("no parent window" 회피)
  Result.Align := alClient;      // 페이지 전체 채움
  Result.Visible := True;
end;

function TFormPageControl.ResolveClass(const AClassName: string; AExpected: TClass): TPersistentClass;
begin
  if AClassName = '' then
  begin
    raise EFormContainerError.Create(SRes(@SClassNameEmpty));
  end;

  Result := GetClass(AClassName);

  { 주의: 등록을 잊으면 조용히 실패하지 않고 이름을 담아 던진다.
    이 API 의 요점은 "폼 유닛을 uses 하지 않고 이름으로 여는 것"인데, 그 대가로
    컴파일러가 오타·미등록을 잡아 주지 못한다. 런타임 메시지가 유일한 안내판이다. }
  if Result = nil then
  begin
    raise EFormContainerError.Create(SRes(@SClassNotRegistered, [AClassName, AClassName]));
  end;

  if (AExpected <> nil) and not Result.InheritsFrom(AExpected) then
  begin
    raise EFormContainerError.Create(SRes(@SNotDescendantOf,
      [AClassName, AExpected.ClassName]));
  end;
end;

function TFormPageControl.AddForm(const AClassName, ACaption: string): TForm;
begin
  var LClass := ResolveClass(AClassName, TForm);
  Result := AddForm(TFormClass(LClass), ACaption);
end;

function TFormPageControl.NewPage(const ACaption: string): TPageTabSheet;
begin
  Result := AddTab(ACaption);
end;

function TFormPageControl.EmbedContent(APage: TPageTabSheet; AControl: TWinControl): TWinControl;
begin
  Result := AControl;
  if (APage = nil) or (AControl = nil) then
  begin
    Exit;
  end;

  // 주의: Parent 를 가장 먼저 지정한다 — 핸들이 필요한 속성을 그 전에 만지면
  //   "Control has no parent window" 가 난다(프로젝트 공통 함정).
  AControl.Visible := False;
  AControl.Parent := APage;
  AControl.Align := alClient;
  AControl.Visible := True;
end;

function TFormPageControl.AddFrame(AFrameClass: TFrameClass; const ACaption: string): TWinFrame;
begin
  if AFrameClass = nil then
  begin
    Exit(nil);
  end;

  var LCaption := ACaption;
  if LCaption = '' then
  begin
    LCaption := AFrameClass.ClassName;
  end;

  // 페이지가 프레임의 Owner 가 되므로 페이지를 먼저 만든다(탭을 닫으면 프레임도 해제).
  var LPage := NewPage(LCaption);
  try
    Result := AFrameClass.Create(LPage);
  except
    // 생성에 실패했으면 빈 탭을 남기지 않는다.
    LPage.Free;
    raise;
  end;

  EmbedContent(LPage, Result);
end;

function TFormPageControl.AddFrame(const AClassName, ACaption: string): TWinFrame;
begin
  var LClass := ResolveClass(AClassName, TWinFrame);
  Result := AddFrame(TFrameClass(LClass), ACaption);
end;

function TFormPageControl.IndexOfClass(const AClassName: string): Integer;
begin
  Result := -1;
  if AClassName = '' then
  begin
    Exit;
  end;

  for var I := 0 to TabCount - 1 do
  begin
    var LPage := Tabs[I];
    if LPage = nil then
    begin
      Continue;
    end;

    for var J := 0 to LPage.ControlCount - 1 do
    begin
      if SameText(LPage.Controls[J].ClassName, AClassName) then
      begin
        Exit(I);
      end;
    end;
  end;
end;

function TFormPageControl.OpenByName(const AClassName, ACaption: string): TWinControl;
begin
  { 이미 열려 있으면 새로 만들지 않고 그 탭으로 간다 — 메뉴를 반복 클릭했을 때
    같은 화면 탭이 계속 늘어나는 것을 막는다. }
  var LIndex := IndexOfClass(AClassName);
  if LIndex >= 0 then
  begin
    ActiveTabIndex := LIndex;

    var LPage := Tabs[LIndex];
    for var J := 0 to LPage.ControlCount - 1 do
    begin
      if SameText(LPage.Controls[J].ClassName, AClassName) and (LPage.Controls[J] is TWinControl) then
      begin
        Exit(TWinControl(LPage.Controls[J]));
      end;
    end;

    Exit(nil);
  end;

  // 폼인지 프레임인지 등록된 클래스를 보고 판별한다 — 호출측이 구분할 이유가 없다.
  var LClass := ResolveClass(AClassName, nil);

  if LClass.InheritsFrom(TForm) then
  begin
    Exit(AddForm(TFormClass(LClass), ACaption));
  end;

  if LClass.InheritsFrom(TWinFrame) then
  begin
    Exit(AddFrame(TFrameClass(LClass), ACaption));
  end;

  raise EFormContainerError.Create(SRes(@SNotFormOrFrame, [AClassName]));
end;

function TFormPageControl.ActiveForm: TForm;
begin
  Result := GetForm(ActiveTabIndex);
end;

function TFormPageControl.FindEmbeddedForm(APage: TPageTabSheet): TForm;
begin
  Result := nil;
  if APage = nil then
  begin
    Exit;
  end;

  for var I := 0 to APage.ControlCount - 1 do
  begin
    if APage.Controls[I] is TForm then
    begin
      Result := TForm(APage.Controls[I]);
      Exit;
    end;
  end;
end;

function TFormPageControl.GetForm(AIndex: Integer): TForm;
begin
  Result := nil;
  if (AIndex < 0) or (AIndex >= TabCount) then
  begin
    Exit;
  end;

  Result := FindEmbeddedForm(Tabs[AIndex]);
end;
{$ENDREGION}

var
  FormContainerResStrings: array[0..3] of TResStringItem;

initialization
  FormContainerResStrings[0].Res := @SClassNameEmpty; FormContainerResStrings[0].Name := 'SClassNameEmpty';
  FormContainerResStrings[1].Res := @SClassNotRegistered; FormContainerResStrings[1].Name := 'SClassNotRegistered';
  FormContainerResStrings[2].Res := @SNotDescendantOf; FormContainerResStrings[2].Name := 'SNotDescendantOf';
  FormContainerResStrings[3].Res := @SNotFormOrFrame; FormContainerResStrings[3].Name := 'SNotFormOrFrame';
  RegisterLangStrings('Vcl.FormContainer', FormContainerResStrings);

finalization
  UnregisterLangStrings(FormContainerResStrings);

end.
