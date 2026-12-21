/// <summary>
///   각 페이지(탭)에 TForm 을 임베드하는 페이지 컨트롤.
///   TPageControl 을 확장하여, AddForm 으로 넘긴 폼 클래스를 인스턴스화하고
///   해당 페이지에 캡션·테두리 없이 alClient 로 임베드합니다.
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
  // 주의: 원문은 'sLineBreak' 로 두 리터럴을 이어붙였으나, sLineBreak 는 컴파일 타임 상수가
  // 아니라(System.SysUtils 의 var) resourcestring 리터럴 안에 쓸 수 없다. 같은 값(Win64=CRLF)
  // 을 내는 #13#10 으로 대체 — 문구 자체는 바뀌지 않았다.
  SClassNotRegistered = '등록되지 않은 클래스입니다: %s'#13#10'해당 유닛의 initialization 에 RegisterClass(%s) 를 추가하세요.';
  SNotDescendantOf = '%s 는 %s 파생이 아닙니다.';
  SNotFormOrFrame = '%s 는 TForm 도 TWinFrame 도 아닙니다.';

type
  /// <summary>폼/프레임 컨테이너 오류(미등록 클래스 등).</summary>
  EFormContainerError = class(Exception);


  /// <summary>임베드할 프레임 클래스 참조(메타클래스). AddFrame 의 인자 타입.</summary>
  TFrameClass = class of TWinFrame;

  /// <summary>
  ///   페이지마다 TForm 을 임베드하는 페이지 컨트롤. 각 탭이 하나의 폼을 순수
  ///   콘텐츠(캡션/테두리 없음)로 담습니다. 폼의 수명은 소속 페이지에 종속되어,
  ///   탭을 닫으면 임베드된 폼도 함께 해제됩니다.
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
    ///   새 페이지(탭)를 만들고 AFormClass 를 인스턴스화하여 그 페이지에
    ///   캡션·테두리 없이 alClient 로 임베드합니다.
    ///   생성된 폼의 Owner 는 페이지가 되어, 탭을 닫으면 폼도 자동 해제됩니다.
    /// </summary>
    /// <param name="AFormClass">
    ///   임베드할 TForm 파생 클래스. DFM 리소스를 가진 폼이어야 합니다(표준 Create 사용).
    ///   nil 이면 아무 동작 없이 nil 을 반환합니다.
    /// </param>
    /// <param name="ACaption">
    ///   탭 제목. 빈 문자열이면 폼의 Caption 을, 그것도 비어 있으면 폼의 ClassName 을 사용합니다.
    /// </param>
    /// <returns>임베드된 폼 인스턴스. AFormClass 가 nil 이면 nil.</returns>
    function AddForm(AFormClass: TFormClass; const ACaption: string = ''): TForm; overload;

    /// <summary>
    ///   <b>클래스 이름만으로</b> 폼을 만들어 새 탭에 임베드합니다.
    ///   클래스는 미리 <c>RegisterClass</c>(또는 <c>RegisterClasses</c>)로 등록돼 있어야 합니다.
    /// </summary>
    /// <param name="AClassName">등록된 폼 클래스 이름(예: <c>'TfrmCustomer'</c>).</param>
    /// <param name="ACaption">탭 제목. 빈 문자열이면 폼 Caption → ClassName 순으로 정합니다.</param>
    /// <returns>임베드된 폼 인스턴스.</returns>
    /// <exception cref="EFormContainerError">
    ///   이름이 등록돼 있지 않거나, 등록된 클래스가 <c>TForm</c> 파생이 아닐 때.
    /// </exception>
    /// <remarks>
    ///   주의: <b>등록은 앱의 몫입니다.</b> 유닛의 <c>initialization</c> 에
    ///   <c>RegisterClass(TfrmCustomer)</c> 를 넣어 두면, 화면 전환 로직이 폼 유닛을
    ///   uses 하지 않고도 이름 문자열만으로 화면을 열 수 있습니다(메뉴·설정·스크립트 연동).
    ///   등록을 잊었을 때는 조용히 실패하지 않고 <b>클래스 이름을 담은 예외</b>를 던집니다.
    /// </remarks>
    function AddForm(const AClassName: string; const ACaption: string = ''): TForm; overload;

    /// <summary>
    ///   프레임을 만들어 새 탭에 임베드합니다. 폼보다 가벼운 화면 단위를 담을 때 씁니다.
    /// </summary>
    /// <param name="AFrameClass">임베드할 <c>TWinFrame</c> 파생 클래스. nil 이면 nil 반환.</param>
    /// <param name="ACaption">탭 제목. 빈 문자열이면 클래스 이름을 씁니다.</param>
    /// <returns>임베드된 프레임 인스턴스.</returns>
    function AddFrame(AFrameClass: TFrameClass; const ACaption: string = ''): TWinFrame; overload;

    /// <summary><b>클래스 이름만으로</b> 프레임을 만들어 새 탭에 임베드합니다.</summary>
    /// <param name="AClassName">등록된 프레임 클래스 이름(예: <c>'TframeOrders'</c>).</param>
    /// <param name="ACaption">탭 제목. 빈 문자열이면 클래스 이름을 씁니다.</param>
    /// <returns>임베드된 프레임 인스턴스.</returns>
    /// <exception cref="EFormContainerError">
    ///   이름이 등록돼 있지 않거나, 등록된 클래스가 <c>TWinFrame</c> 파생이 아닐 때.
    /// </exception>
    function AddFrame(const AClassName: string; const ACaption: string = ''): TWinFrame; overload;

    /// <summary>
    ///   이름으로 화면을 <b>열거나 이미 열려 있으면 그 탭을 활성화</b>합니다.
    ///   폼이든 프레임이든 등록된 것을 알아서 판별합니다.
    /// </summary>
    /// <param name="AClassName">등록된 폼 또는 프레임 클래스 이름.</param>
    /// <param name="ACaption">탭 제목(신규 생성 시에만 사용).</param>
    /// <returns>임베드된 폼 또는 프레임.</returns>
    /// <exception cref="EFormContainerError">이름이 등록돼 있지 않을 때.</exception>
    /// <remarks>
    ///   주의: 같은 화면을 두 번 여는 것을 막는 것이 목적입니다. 메뉴에서 같은 항목을 반복
    ///   클릭했을 때 탭이 계속 늘어나는 것이 흔한 불편입니다.
    /// </remarks>
    function OpenByName(const AClassName: string; const ACaption: string = ''): TWinControl;

    /// <summary>지정 클래스 이름의 콘텐츠가 임베드된 탭 인덱스를 찾습니다.</summary>
    /// <param name="AClassName">찾을 폼/프레임 클래스 이름(대소문자 무시).</param>
    /// <returns>탭 인덱스. 없으면 -1.</returns>
    function IndexOfClass(const AClassName: string): Integer;

    /// <summary>
    ///   현재 활성 탭에 임베드된 폼을 반환합니다. 활성 탭이 없거나 폼이 없으면 nil.
    /// </summary>
    /// <returns>활성 페이지의 임베드 폼, 없으면 nil.</returns>
    function ActiveForm: TForm;

    /// <summary>
    ///   AIndex 번째 페이지에 임베드된 폼을 반환합니다. 범위를 벗어나거나 폼이
    ///   없으면 nil 입니다(예: AddTab 으로 만든 폼 없는 일반 탭).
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
  SCRegisterResStrings('Vcl.FormContainer', FormContainerResStrings);

finalization
  SCUnregisterResStrings(FormContainerResStrings);

end.
