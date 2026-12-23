/// <summary>
///   컨트롤이 필요한 셸 계약 — 뷰 팩토리, 사이드바 판, 설정 페이지, 웹 화면 서비스.
/// </summary>
/// <remarks>
///   <para>vclshell 패키지에 든다. UI 를 짓지 않는 확장은 이 유닛 없이 appshell 만 requires 한다.</para>
///   <para>뷰 팩토리는 클래스 참조만 들고 있다가 셸이 부를 때 만든다. 그래서 확장은 컨트롤을 미리 만들어 넘기지
///   않고, 셸이 판을 처음 보일 때 만든다(지연).</para>
///   <para>주의: 팩토리 객체는 이 BPL 에 있지만 내리는 기준은 <b>만들 클래스가 든 BPL</b> 이다
///   (<c>IModuleOwned</c>). 그래야 확장 BPL 을 내릴 때 화면 등록이 함께 걷힌다.</para>
///   <para>주의: 판 규칙 — 공개한 GUID·메서드 순서는 바꾸지 않는다. 늘리면 <c>I…2</c>.</para>
/// </remarks>
unit AppShell.Api.Vcl;

interface

{$REGION 'uses'}
uses
  System.SysUtils,
  System.Classes,
  Vcl.WinControls,
  Vcl.WinForms,
  System.Value,
  AppShell.Api.Contrib,
  AppShell.Api.Services,
  AppShell.Api.Screens;
{$ENDREGION}

type
  /// <summary>판·페이지·화면의 뷰를 만든다.</summary>
  IViewFactory = interface
    ['{722C04EA-703A-4B90-BF1E-58877E82CA4A}']
    /// <summary>뷰를 만들어 부모에 얹는다.</summary>
    /// <param name="AOwner">주인(해제 책임). nil 이면 부모를 얹은 쪽이 해제한다.</param>
    /// <param name="AParent">얹을 부모. nil 이면 얹지 않는다.</param>
    /// <returns>만든 뷰(프레임·폼·컨트롤). 폼이면 테두리 없이 부모를 채운다.</returns>
    function  CreateView(AOwner: TComponent; AParent: TWinControl): TWinControl;
    /// <summary>만들 클래스.</summary>
    function  ViewClass: TWinControlClass;
  end;

  /// <summary>
  ///   클래스 참조로 뷰를 만드는 기본 팩토리. 화면 레지스트리의 네이티브 팩토리로도 쓴다.
  /// </summary>
  TViewFactory = class(TInterfacedObject, IViewFactory, INativeScreenFactory, IModuleOwned)
  strict private
    FClass: TWinControlClass;
    class procedure Prepare(AView: TWinControl); static;
  public
    /// <summary>팩토리를 만든다.</summary>
    /// <param name="AClass">만들 클래스(<c>TFrame</c>·<c>TForm</c>·컨트롤 파생).</param>
    constructor Create(AClass: TWinControlClass);
    /// <summary>클래스로 뷰 팩토리를 만든다.</summary>
    class function FromClass(AClass: TWinControlClass): IViewFactory; static;
    /// <summary>클래스로 화면 레지스트리용 네이티브 팩토리를 만든다.</summary>
    class function ScreenFactory(AClass: TWinControlClass): INativeScreenFactory; static;

    /// <summary>뷰를 만들어 부모에 얹는다(<c>IViewFactory</c>).</summary>
    function  CreateView(AOwner: TComponent; AParent: TWinControl): TWinControl;
    /// <summary>만들 클래스.</summary>
    function  ViewClass: TWinControlClass;
    /// <summary>주인·부모 없이 화면을 만든다(<c>INativeScreenFactory</c>). 호스트가 얹는다.</summary>
    function  CreateInstance(const ACode: string; const AParams: IValue): IScreenInstance;
    /// <summary>만들 클래스가 든 모듈.</summary>
    function  OwnerModule: HMODULE;
  end;

  /// <summary>사이드바 판.</summary>
  ISidebarServices = interface
    ['{C1CEB3B8-24B2-4416-82C1-EBF2B2D0407C}']
    /// <summary>판을 더한다. 뷰는 판을 처음 보일 때 만든다.</summary>
    function  AddPage(const APage: TPageDef; const AFactory: IViewFactory): IContribution;
    /// <summary>판을 보인다(접혀 있으면 펼친다).</summary>
    procedure Show(const APageId: string);
    /// <summary>판을 감춘다.</summary>
    procedure Hide(const APageId: string);
    /// <summary>보이면 감추고, 감춰져 있으면 보인다.</summary>
    procedure TogglePage(const APageId: string);
    /// <summary>판이 보이는가.</summary>
    function  IsVisible(const APageId: string): Boolean;
    /// <summary>판 ID 들.</summary>
    function  Pages: TArray<string>;
  end;

  /// <summary>설정 창의 페이지.</summary>
  ISettingsPageServices = interface
    ['{4D9BB061-BA11-4F83-B675-1A8008224FDD}']
    /// <summary>설정 창에 페이지를 더한다(<c>APage.Area</c> 는 쓰지 않는다).</summary>
    function  AddPage(const APage: TPageDef; const AFactory: IViewFactory): IContribution;
  end;

  /// <summary>웹 브리지 op 하나를 처리한다 — 확장이 브리지 기능을 더할 때.</summary>
  /// <remarks>주의: 셸이 출처·권한 검사를 마친 뒤 부른다. 응답에 토큰을 싣지 않는다.</remarks>
  IWebOpHandler = interface
    ['{9E9C6BBA-6975-4DA1-B63F-2B5729E202F9}']
    /// <summary>op 를 처리하고 결과를 돌려준다. 실패면 예외(셸이 오류 응답으로 바꾼다).</summary>
    /// <param name="AOp">op 이름.</param>
    /// <param name="AArgs">인자.</param>
    /// <param name="AScreenCode">부른 웹 화면의 코드.</param>
    /// <param name="AOrigin">메시지를 보낸 문서의 출처(허용 출처 안).</param>
    function  Handle(const AOp: string; const AArgs: IValue; const AScreenCode, AOrigin: string): IValue;
  end;

  /// <summary>웹 화면의 변화를 받는다.</summary>
  IWebScreenNotifier = interface(INotifier)
    ['{D112BC13-D6B4-4654-8428-F0D22A2D7AEC}']
    /// <summary>웹 화면이 문서를 다 읽었다.</summary>
    procedure WebScreenLoaded(AInstanceId: Integer; const AUrl: string);
    /// <summary>웹 화면의 인증이 만료됐다(한 번 갱신을 시도한 뒤).</summary>
    procedure AuthExpired(AInstanceId: Integer);
  end;

  /// <summary>웹 화면.</summary>
  IWebScreenServices = interface
    ['{E32AD11D-2839-4F1F-BD3E-999881D104AB}']
    /// <summary>웹 화면 정의를 화면 레지스트리에 더한다.</summary>
    function  Register(const ADef: TWebScreenDef): IContribution;
    /// <summary>코드 없이 주소로 웹 화면을 열고 인스턴스 ID 를 돌려준다. 열지 못했으면 0.</summary>
    /// <param name="AUrl">주소.</param>
    /// <param name="ATitle">탭 제목.</param>
    /// <param name="AOrigins">허용 출처. 비면 주소의 출처 하나.</param>
    function  OpenUrlScreen(const AUrl, ATitle: string; const AOrigins: TArray<string>): Integer;
    /// <summary>브리지 op 를 더한다. 같은 op 가 있으면 나중 것이 이긴다.</summary>
    function  AddBridgeOp(const AOp: string; const AHandler: IWebOpHandler): IContribution;
    /// <summary>알림을 구독하고 번호를 돌려준다.</summary>
    function  AddNotifier(const ANotifier: IWebScreenNotifier): Integer;
    /// <summary>그 번호의 구독을 푼다.</summary>
    procedure RemoveNotifier(AIndex: Integer);
  end;

/// <summary>화면 표식이 든 컨트롤. 컨트롤이 아니면 nil.</summary>
function ScreenControl(const AInstance: IScreenInstance): TWinControl;

resourcestring
  SShellApiVclText1 = 'Shell: 뷰 클래스가 nil 이다';

implementation

{$REGION 'uses'}
uses
  System.Embeddable,
  System.Lang;
{$ENDREGION}

type
  TFormAccess = class(TCustomWinForm);

function ScreenControl(const AInstance: IScreenInstance): TWinControl;
begin
  Result := nil;
  if (AInstance <> nil) and (AInstance.Instance is TWinControl) then
  begin
    Result := TWinControl(AInstance.Instance);
  end;
end;

{$REGION 'TViewFactory'}

constructor TViewFactory.Create(AClass: TWinControlClass);
begin
  if AClass = nil then
  begin
    raise EArgumentNilException.Create(SRes(@SShellApiVclText1));
  end;

  inherited Create;
  FClass := AClass;
end;

class function TViewFactory.FromClass(AClass: TWinControlClass): IViewFactory;
begin
  Result := TViewFactory.Create(AClass);
end;

class function TViewFactory.ScreenFactory(AClass: TWinControlClass): INativeScreenFactory;
begin
  Result := TViewFactory.Create(AClass);
end;

class procedure TViewFactory.Prepare(AView: TWinControl);
begin
  // 주의: 폼은 얹기 전에 창의 모양을 걷는다 — 얹은 뒤 바꾸면 창 핸들을 다시 만들어 자식(WebView 등)이 흔들린다.
  if AView is TCustomWinForm then
  begin
    TFormAccess(AView).BorderStyle := bsNone;
  end;

  { 주의: BorderStyle 만으로는 부족하다 — SC 폼(TForm)은 CreateParams 에서 캡션·시스템 메뉴를 스스로 붙여,
    얹힌 화면에 제목 줄과 테두리가 그대로 남는다. 얹힌 모드(IEmbeddable)로 바꿔 「창」이 아니라 순수한 그릇으로 둔다. }
  var LEmbeddable: IEmbeddable;
  if Supports(AView, IEmbeddable, LEmbeddable) then
  begin
    LEmbeddable.SetEmbedded(True);
  end;

  AView.Align := alClient;
end;

function TViewFactory.CreateView(AOwner: TComponent; AParent: TWinControl): TWinControl;
begin
  Result := FClass.Create(AOwner);
  try
    Prepare(Result);
    if AParent <> nil then
    begin
      Result.Parent := AParent;
      Result.Visible := True;
    end;
  except
    Result.Free;
    raise;
  end;
end;

function TViewFactory.ViewClass: TWinControlClass;
begin
  Result := FClass;
end;

function TViewFactory.CreateInstance(const ACode: string; const AParams: IValue): IScreenInstance;
begin
  var LView := FClass.Create(nil);
  try
    Prepare(LView);
  except
    LView.Free;
    raise;
  end;

  Result := TScreenInstance.Create(ACode, LView);
end;

function TViewFactory.OwnerModule: HMODULE;
begin
  Result := FindClassHInstance(FClass);
end;

{$ENDREGION}

var
  ApiVclResStrings: array[0..0] of TResStringItem;

initialization
  ApiVclResStrings[0].Res := @SShellApiVclText1; ApiVclResStrings[0].Name := 'SShellApiVclText1';
  RegisterLangStrings('AppShell.Api.Vcl', ApiVclResStrings);

finalization
  UnregisterLangStrings(ApiVclResStrings);

end.
