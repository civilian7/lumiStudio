/// <summary>
///   여러 단계를 거쳐 입력을 받는 <b>마법사</b> 컨트롤 <c>TWizard</c> 와 그 페이지
///   <c>TWizardPage</c>.
/// </summary>
/// <remarks>
///   <para>페이지를 마법사 위에 올려 두면 자동으로 등록된다 — 디자이너에서 끌어다 놓거나
///   코드에서 <see cref="TWizard.AddPage"/> 를 부른다. 활성 페이지 하나만 보이고,
///   나머지는 숨은 채 대기한다.</para>
///
///   <code>
///   var LPage := Wizard1.AddPage('약관 동의');
///   LPage.Title := '이용 약관';
///   LPage.Description := '계속하려면 약관에 동의해야 합니다.';
///   </code>
///
///   <para>주의: <b>단계 이동은 컨트롤이 판단하지 않는다</b> — 다음으로 갈 수 있는지는 앱이
///   안다(입력이 유효한가, 서버 확인이 끝났는가). <see cref="TWizard.OnPageChanging"/>
///   에서 <c>AAllow := False</c> 로 막는다.</para>
///
///   <para>주의: <b>탭이 없는 것이 마법사의 요점이다.</b> 사용자가 임의의 단계로 뛰지 못하고
///   정해진 순서를 따라가게 한다 — 그래서 <c>TPageControl</c> 을 상속하지 않고 따로 만들었다.
///   단계 표시(<see cref="TWizard.ShowSteps"/>)는 위치를 알려줄 뿐 클릭 대상이 아니다.</para>
/// </remarks>
unit Vcl.Wizard;

interface

{$REGION 'uses'}
uses
  Vcl.ActionTargets,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.AnimTypes,
  Vcl.Controls,
  Vcl.Buttons,
  Vcl.Direct2D,
  Vcl.Themes,
  Vcl.UIAProvider,
  Vcl.Color;
{$ENDREGION}

type
  TWizard = class;

  /// <summary>마법사의 한 단계. 자식 컨트롤을 올려 화면을 구성합니다.</summary>
  TWizardPage = class(TCustomControl)
  private
    { 주의: <c>Caption</c> 의 캐시 — 주인은 <c>TControl.Caption</c>, 갱신은 <c>CMTextChanged</c> 뿐. }
    FCaption: string;
    FDescription: string;
    FIconName: string;
    FPageVisible: Boolean;
    FTitle: string;
    FWizard: TWizard;
    procedure SetIconName(const AValue: string);

    procedure CMTextChanged(var AMsg: TMessage); message CM_TEXTCHANGED;
    procedure SetDescription(const AValue: string);
    procedure SetPageVisible(AValue: Boolean);
    procedure SetTitle(const AValue: string);
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    function  PaintedBgColor: TColor; override;
    procedure SetParent(AParent: TWinControl); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>이 페이지를 담고 있는 마법사. 아직 붙지 않았으면 nil.</summary>
    property Wizard: TWizard read FWizard;
  published
    /// <summary>단계 표시에 쓸 짧은 이름. 비우면 <see cref="Title"/> 을 씁니다.</summary>
    property Caption;
    /// <summary>머리말 아래 설명 한 줄.</summary>
    property Description: string read FDescription write SetDescription;
    /// <summary>머리말 왼쪽 SVG 아이콘 이름. 비우면 아이콘을 그리지 않습니다.</summary>
    property IconName: string read FIconName write SetIconName;
    /// <summary>
    ///   False 면 이 단계를 <b>건너뜁니다</b>(앞뒤 이동에서 빠집니다). 기본 True.
    /// </summary>
    /// <remarks>
    ///   선택에 따라 단계가 달라지는 흐름에 쓴다 — 예를 들어 "고급 설정"을 고르지 않으면
    ///   해당 페이지를 꺼 둔다. 주의: <c>Visible</c> 과 다르다: 이쪽은 <b>흐름</b>에서 빠지는 것이고
    ///   <c>Visible</c> 은 지금 화면에 보이는지다(활성 페이지만 True).
    /// </remarks>
    property PageVisible: Boolean read FPageVisible write SetPageVisible default True;
    /// <summary>머리말에 굵게 표시할 제목.</summary>
    property Title: string read FTitle write SetTitle;

  public
    function AutomationKind: TAutomationKind; override;
  end;

  /// <summary>마법사가 표시할 버튼.</summary>
  TWizardButton = (
    wbBack,
    wbNext,
    wbFinish,
    wbCancel,
    wbHelp
  );
  /// <summary><see cref="TWizardButton"/> 의 집합. 아래쪽에 표시할 버튼을 고릅니다.</summary>
  TWizardButtons = set of TWizardButton;

  /// <summary>단계 표시 위치.</summary>
  TWizardSteps = (
    /// <summary>표시하지 않음.</summary>
    wsNone,
    /// <summary>머리말 아래 가로 점·번호.</summary>
    wsTop,
    /// <summary>왼쪽 세로 목록.</summary>
    wsLeft
  );

  /// <summary>페이지가 바뀔 때의 움직임.</summary>
  TWizardTransition = (
    /// <summary>즉시 교체.</summary>
    wtNone,
    /// <summary>진행 방향으로 밀어 넣기.</summary>
    wtSlide
  );

  /// <summary>페이지가 바뀌려 할 때. <paramref name="AAllow"/> 를 False 로 두면 막힙니다.</summary>
  TWizardChangingEvent = procedure(ASender: TObject; AFromIndex, AToIndex: Integer;
    var AAllow: Boolean) of object;

  /// <summary>
  ///   여러 단계를 차례로 거치는 마법사 컨트롤.
  /// </summary>
  [ComponentPlatforms(pfidWindows)]
  TWizard = class(TCustomControl, IAccessibleControl, INavigateTarget)
  private
    { 96DPI 기준 논리값 — 쓰는 자리에서 Sc() 로 스케일한다. }
    const CHEADER_H = 64;
    const CFOOTER_H = 52;
    const CSTEPS_TOP_H = 40;
    const CSTEPS_LEFT_W = 180;
    const CPAD = 16;
    const CBTN_W = 88;
    const CBTN_H = 30;
    const CBTN_GAP = 8;
    const CICON = 32;
  private
    FActiveIndex: Integer;
    { 폼 파일을 읽는 동안 받은 ActiveIndex — 페이지가 아직 없으므로 Loaded 에서 적용한다. }
    FLoadedIndex: Integer;
    FBtnBack: TButton;
    FBtnCancel: TButton;
    FBtnFinish: TButton;
    FBtnHelp: TButton;
    FBtnNext: TButton;
    FButtons: TWizardButtons;
    FPages: TList<TWizardPage>;
    FShowHeader: Boolean;
    FShowSteps: TWizardSteps;
    FSliding: Boolean;
    FTransition: TWizardTransition;
    FTransitionMs: Integer;

    FOnCancel: TNotifyEvent;
    FOnFinish: TNotifyEvent;
    FOnHelp: TNotifyEvent;
    FOnPageChanged: TNotifyEvent;
    FOnPageChanging: TWizardChangingEvent;

    procedure DoButtonClick(ASender: TObject);
    function  GetActivePage: TWizardPage;
    function  GetPage(AIndex: Integer): TWizardPage;
    function  GetPageCount: Integer;
    /// <summary>버튼 4종을 만든다(캡션은 언어 자원에서).</summary>
    procedure CreateButtons;
    procedure SetActiveIndex(AValue: Integer);
    procedure SetButtons(AValue: TWizardButtons);
    procedure SetShowHeader(AValue: Boolean);
    procedure SetShowSteps(AValue: TWizardSteps);
    /// <summary>새 페이지를 보이고 이전 페이지를 감춘다(전환 포함).</summary>
    procedure SwitchPage(AFrom, ATo: TWizardPage; AForward: Boolean);
    /// <summary>버튼 표시·활성 상태를 지금 단계에 맞춘다.</summary>
    procedure UpdateButtons;
    /// <summary>버튼·페이지 영역을 다시 배치한다.</summary>
    procedure UpdateLayout;
    /// <summary>떠나는(해제되는) 페이지를 목록에서 빼고 활성 단계를 맞춘다.</summary>
    procedure RemovePage(APage: TWizardPage);
    /// <summary>활성 페이지만 보이게 한다.</summary>
    procedure ShowActiveOnly;
    /// <summary>단계 표시에 나오는 페이지 번호들(건너뛰는 단계는 뺀다. 지금 단계는 늘 있다).</summary>
    function  ShownSteps: TArray<Integer>;
  protected
    /// <summary>머리말(제목·설명·아이콘)을 그린다.</summary>
    procedure DrawHeader(const ARect: TRect); virtual;
    /// <summary>단계 표시를 그린다.</summary>
    procedure DrawSteps(const ARect: TRect); virtual;
    procedure CreateWnd; override;
    procedure Loaded; override;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    function  PaintedBgColor: TColor; override;
    procedure Resize; override;

    // IAccessibleControl — 마법사 자체는 컨테이너(역할만). 안의 컨트롤이 각자 노출된다.
    function  UIARole: TUIARole;
    function  UIAName: string;
    function  UIAValue: string;
    function  UIAPatterns: TUIAPatterns;
    function  UIAEnabled: Boolean;
    procedure UIAInvoke;
    function  UIAToggleState: TUIAToggle;
    procedure UIAToggle;
    function  UIAReadOnly: Boolean;
    procedure UIASetValue(const AValue: string);
    function  UIAElements: TUIAElements;
    procedure UIAElementInvoke(const AId: Integer);
    procedure UIAElementSelect(const AId: Integer);
    procedure UIAElementExpand(const AId: Integer; AExpand: Boolean);
    function  UIASelected: Boolean;
    procedure UIASelectSelf;
    procedure UIAElementToggle(const AId: Integer);
    function  UIARange: TUIARange;
    procedure UIARangeSetValue(const AValue: Double);
    function  UIAExpanded: Boolean;
    procedure UIAExpandSelf(const AExpand: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>페이지를 만들어 끝에 붙입니다.</summary>
    /// <param name="ATitle">머리말 제목. 단계 이름으로도 쓰입니다.</param>
    function  AddPage(const ATitle: string = ''): TWizardPage;

    /// <summary>
    ///   <b>다음</b> 단계로 갑니다. 마지막이면 완료로 처리합니다.
    /// </summary>
    /// <remarks>
    ///   <see cref="OnPageChanging"/> 이 막으면 이동하지 않는다.
    ///   <see cref="TWizardPage.PageVisible"/> 이 False 인 단계는 건너뛴다.
    /// </remarks>
    procedure GoNext;

    /// <summary>이전 단계로 돌아갑니다. 첫 단계면 아무 일도 하지 않습니다.</summary>
    procedure GoBack;
    /// <summary>이동 명령을 할 수 있는가(INavigateTarget).</summary>
    function  CanNavigate(ACommand: TNavigateCommand): Boolean;
    /// <summary>이동 명령을 수행한다(INavigateTarget).</summary>
    procedure ExecuteNavigate(ACommand: TNavigateCommand);

    /// <summary>지정한 단계로 바로 갑니다(검증 이벤트는 그대로 발생합니다).</summary>
    /// <param name="AIndex">갈 단계 인덱스.</param>
    /// <returns>이동했으면 True.</returns>
    function  GoToPage(AIndex: Integer): Boolean;

    /// <summary>지금 단계 다음으로 갈 수 있는(건너뛰지 않는) 단계 인덱스. 없으면 -1.</summary>
    function  NextPageIndex: Integer;
    /// <summary>지금 단계 이전으로 갈 수 있는 단계 인덱스. 없으면 -1.</summary>
    function  PrevPageIndex: Integer;

    /// <summary>지금 보이는 페이지. 없으면 nil.</summary>
    property ActivePage: TWizardPage read GetActivePage;
    /// <summary>인덱스로 페이지를 얻습니다.</summary>
    property Pages[AIndex: Integer]: TWizardPage read GetPage;
    /// <summary>페이지 수.</summary>
    property PageCount: Integer read GetPageCount;

    /// <summary>이전 버튼입니다.</summary>
    property BtnBack: TButton read FBtnBack;
    /// <summary>다음 버튼입니다. 보이는 동안 기본 단추라 Enter 로 눌립니다.</summary>
    property BtnNext: TButton read FBtnNext;
    /// <summary>완료 버튼(마지막 단계의 다음)입니다. 보이는 동안 기본 단추입니다.</summary>
    property BtnFinish: TButton read FBtnFinish;
    /// <summary>취소 버튼입니다.</summary>
    property BtnCancel: TButton read FBtnCancel;
  published
    /// <summary>지금 단계 인덱스. 설정하면 <see cref="GoToPage"/> 와 같습니다.</summary>
    property ActiveIndex: Integer read FActiveIndex write SetActiveIndex default -1;
    /// <summary>표시할 버튼들.</summary>
    property Buttons: TWizardButtons read FButtons write SetButtons
      default [wbBack, wbNext, wbFinish, wbCancel];
    /// <summary>머리말(제목·설명)을 표시할지.</summary>
    property ShowHeader: Boolean read FShowHeader write SetShowHeader default True;
    /// <summary>단계 표시 위치.</summary>
    property ShowSteps: TWizardSteps read FShowSteps write SetShowSteps default wsTop;
    /// <summary>페이지가 바뀔 때의 움직임.</summary>
    property Transition: TWizardTransition read FTransition write FTransition default wtSlide;
    /// <summary>전환 시간(밀리초).</summary>
    property TransitionMs: Integer read FTransitionMs write FTransitionMs default 220;

    /// <summary>취소를 눌렀을 때.</summary>
    property OnCancel: TNotifyEvent read FOnCancel write FOnCancel;
    /// <summary>마지막 단계에서 완료를 눌렀을 때.</summary>
    property OnFinish: TNotifyEvent read FOnFinish write FOnFinish;
    /// <summary>도움말을 눌렀을 때.</summary>
    property OnHelp: TNotifyEvent read FOnHelp write FOnHelp;
    /// <summary>단계가 바뀐 뒤.</summary>
    property OnPageChanged: TNotifyEvent read FOnPageChanged write FOnPageChanged;
    /// <summary>
    ///   단계가 바뀌려 할 때 — 여기서 입력을 검증하고 <c>AAllow := False</c> 로 막습니다.
    /// </summary>
    property OnPageChanging: TWizardChangingEvent read FOnPageChanging write FOnPageChanging;
  end;

implementation

{$REGION 'uses'}
uses
  System.Math,
  Vcl.Animate,
  System.Lang,
  Vcl.Style,
  Vcl.Svg;
{$ENDREGION}

{$REGION 'TWizardPage'}

procedure TWizardPage.SetIconName(const AValue: string);
begin
  if FIconName <> AValue then
  begin
    FIconName := AValue;
    Invalidate;   { 값만 바꾸고 끝내지 않는다 — 코드로 바꿔도 화면이 그대로이던 자리 }
  end;
end;

constructor TWizardPage.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: 자식 컨트롤을 받아야 한다 — TCustomControl 은 이 스타일을 넣지 않는다. }
  { 디자인 화면은 csNoDesignVisible 이 없으면 숨은 컨트롤도 보인다 — 단계가 모두 겹쳐 보인다. }
  ControlStyle := ControlStyle + [csAcceptsControls, csOpaque, csNoDesignVisible];

  FPageVisible := True;

  { 활성 페이지만 보인다 — 붙는 순간 마법사가 정한다. }
  Visible := False;
end;

destructor TWizardPage.Destroy;
begin
  if Assigned(FWizard) then
  begin
    FWizard.RemovePage(Self);
  end;

  inherited;
end;

procedure TWizardPage.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(PaintedBgColor);
end;

{ 위에 놓인 라디오·체크의 글자 바탕과 둥근 컨트롤의 모서리가 이 색을 쓴다. }
function TWizardPage.PaintedBgColor: TColor;
begin
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), Result);
end;

procedure TWizardPage.SetParent(AParent: TWinControl);
begin
  { 마법사에서 떠나면 등록을 지운다. }
  if Assigned(FWizard) and (AParent <> FWizard) then
  begin
    FWizard.RemovePage(Self);
  end;

  inherited;

  { 마법사 위에 놓이면 스스로 등록한다 — 디자이너에서 끌어다 놓아도 목록에 들어온다. }
  if (AParent is TWizard) and (FWizard = nil) then
  begin
    FWizard := TWizard(AParent);
    if FWizard.FPages.IndexOf(Self) < 0 then
    begin
      FWizard.FPages.Add(Self);
    end;

    { 첫 페이지면 그것이 곧 시작 단계다. }
    if (FWizard.FActiveIndex < 0) and not (csLoading in FWizard.ComponentState) then
    begin
      FWizard.SetActiveIndex(FWizard.FPages.IndexOf(Self));
    end
    else
    begin
      FWizard.UpdateButtons;
      FWizard.UpdateLayout;
    end;
  end;
end;

procedure TWizardPage.CMTextChanged(var AMsg: TMessage);
begin
  inherited;

  FCaption := Caption;

  if Assigned(FWizard) then
  begin
    FWizard.Invalidate;
  end;
end;

procedure TWizardPage.SetDescription(const AValue: string);
begin
  if FDescription = AValue then
  begin
    Exit;
  end;

  FDescription := AValue;

  if Assigned(FWizard) then
  begin
    FWizard.Invalidate;
  end;
end;

procedure TWizardPage.SetTitle(const AValue: string);
begin
  if FTitle = AValue then
  begin
    Exit;
  end;

  FTitle := AValue;

  if Assigned(FWizard) then
  begin
    FWizard.Invalidate;
  end;
end;

procedure TWizardPage.SetPageVisible(AValue: Boolean);
begin
  if FPageVisible = AValue then
  begin
    Exit;
  end;

  FPageVisible := AValue;

  if Assigned(FWizard) then
  begin
    FWizard.UpdateButtons;
    FWizard.Invalidate;
  end;
end;

{$ENDREGION}

{$REGION 'TWizard'}

constructor TWizard.Create(AOwner: TComponent);
begin
  inherited;

  ControlStyle := ControlStyle + [csAcceptsControls, csOpaque];

  FPages := TList<TWizardPage>.Create;
  FActiveIndex := -1;
  FLoadedIndex := -1;
  FButtons := [wbBack, wbNext, wbFinish, wbCancel];
  FShowHeader := True;
  FShowSteps := wsTop;
  FTransition := wtSlide;
  FTransitionMs := 220;

  Width := 560;
  Height := 400;

  CreateButtons;
  UpdateButtons;
end;

destructor TWizard.Destroy;
begin
  { 페이지가 소멸자에서 우리를 건드리지 않도록 먼저 끊는다. }
  for var LPage in FPages do
  begin
    LPage.FWizard := nil;
  end;

  FreeAndNil(FPages);

  inherited;
end;

procedure TWizard.CreateButtons;

  function MakeButton(const ACaption: string): TButton;
  begin
    Result := TButton.Create(Self);
    Result.Parent := Self;            // Parent 를 가장 먼저(핸들 확보)
    Result.Caption := ACaption;
    Result.OnClick := DoButtonClick;
    Result.Visible := False;          // UpdateButtons 가 정한다
  end;

begin
  FBtnHelp := MakeButton(SLangDef('wizard.help', '도움말(&H)'));
  FBtnBack := MakeButton(SLangDef('wizard.back', '< 이전(&B)'));
  FBtnNext := MakeButton(SLangDef('wizard.next', '다음(&N) >'));
  FBtnFinish := MakeButton(SLangDef('wizard.finish', '완료(&F)'));
  FBtnCancel := MakeButton(SLangDef('wizard.cancel', '취소(&C)'));
end;

procedure TWizard.CreateWnd;
begin
  inherited;

  { 핸들이 생겨야 ClientWidth/ClientHeight 를 읽을 수 있다 — 생성자에서 미뤄 둔 배치를 여기서 한다. }
  UpdateButtons;
  UpdateLayout;
end;

procedure TWizard.Loaded;
begin
  inherited;

  { 폼 파일의 페이지는 이제 모두 붙었다. 지목한 단계가 없으면 첫 단계에서 시작한다. }
  if FPages.Count > 0 then
  begin
    FActiveIndex := EnsureRange(FLoadedIndex, 0, FPages.Count - 1);
  end;

  ShowActiveOnly;
  UpdateButtons;
  Invalidate;
end;

procedure TWizard.ShowActiveOnly;
begin
  for var I := 0 to FPages.Count - 1 do
  begin
    FPages[I].Visible := I = FActiveIndex;
  end;
end;

procedure TWizard.RemovePage(APage: TWizardPage);
begin
  APage.FWizard := nil;

  var LIndex := FPages.IndexOf(APage);
  if LIndex < 0 then
  begin
    Exit;
  end;

  FPages.Delete(LIndex);
  var LWasActive := LIndex = FActiveIndex;

  { 앞 단계가 빠지면 지금 단계의 번호가 하나 당겨진다. }
  if LIndex < FActiveIndex then
  begin
    Dec(FActiveIndex);
  end;

  if LWasActive then
  begin
    { 지금 단계가 빠졌다 — 그 자리에 온 다음 단계로, 없으면 앞 단계로 간다. }
    FActiveIndex := LIndex - 1;
    var LNear := NextPageIndex;
    if LNear < 0 then
    begin
      FActiveIndex := LIndex;
      LNear := PrevPageIndex;
    end;

    { 남은 단계가 모두 건너뛰는 단계면 가까운 것을 그대로 쓴다(하나도 없으면 -1). }
    FActiveIndex := if LNear >= 0 then LNear else Min(LIndex, FPages.Count - 1);
  end;

  { 폼이 해제되는 중에는 페이지가 하나씩 떠난다 — 목록만 맞추고 화면은 건드리지 않는다. }
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  if LWasActive then
  begin
    { 밀어 넣던 페이지가 사라지면 끝났다는 알림이 오지 않는다. }
    FSliding := False;
    ShowActiveOnly;
  end;

  UpdateButtons;
  Invalidate;
end;

function TWizard.ShownSteps: TArray<Integer>;
begin
  Result := nil;

  for var I := 0 to FPages.Count - 1 do
  begin
    if FPages[I].PageVisible or (I = FActiveIndex) then
    begin
      Result := Result + [I];
    end;
  end;
end;

function TWizard.GetPageCount: Integer;
begin
  Result := FPages.Count;
end;

function TWizard.GetPage(AIndex: Integer): TWizardPage;
begin
  Result := nil;
  if (AIndex >= 0) and (AIndex < FPages.Count) then
  begin
    Result := FPages[AIndex];
  end;
end;

function TWizard.GetActivePage: TWizardPage;
begin
  Result := GetPage(FActiveIndex);
end;

function TWizard.AddPage(const ATitle: string): TWizardPage;
begin
  Result := TWizardPage.Create(Owner);
  Result.Parent := Self;    // SetParent 가 목록에 등록한다
  Result.Title := ATitle;
  Result.Caption := ATitle;
end;

function TWizard.NextPageIndex: Integer;
begin
  for var I := FActiveIndex + 1 to FPages.Count - 1 do
  begin
    if FPages[I].PageVisible then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TWizard.PrevPageIndex: Integer;
begin
  for var I := FActiveIndex - 1 downto 0 do
  begin
    if FPages[I].PageVisible then
    begin
      Exit(I);
    end;
  end;

  Result := -1;
end;

function TWizard.GoToPage(AIndex: Integer): Boolean;
begin
  Result := False;

  if (AIndex < 0) or (AIndex >= FPages.Count) or (AIndex = FActiveIndex) then
  begin
    Exit;
  end;

  { 주의: 갈 수 있는지는 앱이 안다 — 입력이 유효한가, 확인이 끝났는가. }
  var LAllow := True;
  if Assigned(FOnPageChanging) then
  begin
    FOnPageChanging(Self, FActiveIndex, AIndex, LAllow);
  end;

  if not LAllow then
  begin
    Exit;
  end;

  var LOld := GetActivePage;
  var LForward := AIndex > FActiveIndex;
  FActiveIndex := AIndex;

  SwitchPage(LOld, GetActivePage, LForward);
  UpdateButtons;
  Invalidate;

  if Assigned(FOnPageChanged) then
  begin
    FOnPageChanged(Self);
  end;

  Result := True;
end;

procedure TWizard.GoNext;
begin
  var LNext := NextPageIndex;

  { 다음이 없으면 여기가 끝이다 — 완료로 본다. }
  if LNext < 0 then
  begin
    if Assigned(FOnFinish) then
    begin
      FOnFinish(Self);
    end;

    Exit;
  end;

  GoToPage(LNext);
end;

procedure TWizard.GoBack;
begin
  var LPrev := PrevPageIndex;
  if LPrev < 0 then
  begin
    Exit;
  end;

  GoToPage(LPrev);
end;

procedure TWizard.SetActiveIndex(AValue: Integer);
begin
  if csLoading in ComponentState then
  begin
    FLoadedIndex := AValue;
    Exit;
  end;

  { 처음 붙는 페이지는 검증 없이 그대로 활성이 된다(아직 이동이 아니다). }
  if FActiveIndex < 0 then
  begin
    if (AValue < 0) or (AValue >= FPages.Count) then
    begin
      Exit;
    end;

    FActiveIndex := AValue;

    var LPage := GetActivePage;
    if Assigned(LPage) then
    begin
      LPage.Visible := True;
    end;

    UpdateButtons;
    UpdateLayout;
    Invalidate;

    Exit;
  end;

  GoToPage(AValue);
end;

procedure TWizard.SwitchPage(AFrom, ATo: TWizardPage; AForward: Boolean);
begin
  if not Assigned(ATo) then
  begin
    Exit;
  end;

  UpdateLayout;

  { 전환하지 않기로 했거나 이전 페이지가 없으면 그대로 교체한다. }
  if (FTransition = wtNone) or (FTransitionMs <= 0) or not Assigned(AFrom) or
     (csDesigning in ComponentState) then
  begin
    if Assigned(AFrom) then
    begin
      AFrom.Visible := False;
    end;

    ATo.Visible := True;

    Exit;
  end;

  { 밀어 넣기 — 새 페이지를 진행 방향 바깥에 두고 제자리로 당긴다.
    주의: 페이지는 윈도우 컨트롤이라 알파로 겹칠 수 없다. 위치를 옮기는 편이 자연스럽다. }
  var LArea := ATo.BoundsRect;
  var LStartX := LArea.Left + LArea.Width;
  if not AForward then
  begin
    LStartX := LArea.Left - LArea.Width;
  end;

  ATo.SetBounds(LStartX, LArea.Top, LArea.Width, LArea.Height);
  ATo.Visible := True;

  FSliding := True;

  TAnimate.Int(ATo, 'Left', LArea.Left, FTransitionMs, ekOutCubic,
    procedure
    begin
      { 떠난 페이지를 기억해 두지 않는다 — 그새 해제되었거나, 되돌아와 다시 지금 단계일 수 있다. }
      FSliding := False;
      ShowActiveOnly;
    end);
end;

procedure TWizard.UpdateButtons;
begin
  if not Assigned(FBtnNext) then
  begin
    Exit;
  end;

  var LLast := NextPageIndex < 0;

  FBtnHelp.Visible := wbHelp in FButtons;
  FBtnCancel.Visible := wbCancel in FButtons;

  { 주의: 마지막 단계에서는 "다음" 자리에 "완료"가 온다 — 둘을 동시에 보이지 않는다. }
  FBtnNext.Visible := (wbNext in FButtons) and not LLast;
  FBtnFinish.Visible := (wbFinish in FButtons) and LLast;

  { Enter 는 둘 중 보이는 단추의 것이다. }
  FBtnNext.Default := FBtnNext.Visible;
  FBtnFinish.Default := FBtnFinish.Visible;

  FBtnBack.Visible := wbBack in FButtons;
  FBtnBack.Enabled := PrevPageIndex >= 0;

  UpdateLayout;
end;

procedure TWizard.UpdateLayout;
begin
  if not Assigned(FBtnNext) or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  { 주의: 핸들이 없을 때 ClientWidth/ClientHeight 를 읽으면 핸들 생성이 강제된다 — 아직 Parent 가
    없으면 "Control has no parent window"(EInvalidOperation) 로 터진다. 생성자에서
    UpdateButtons → UpdateLayout 을 부르는 경로가 정확히 그 상황이었다.
    Parent 가 붙으면 CreateWnd 가, 크기가 바뀌면 Resize 가 다시 부른다. }
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LFooterH := Sc(CFOOTER_H);
  var LPad := Sc(CPAD);
  var LBtnW := Sc(CBTN_W);
  var LBtnH := Sc(CBTN_H);
  var LGap := Sc(CBTN_GAP);
  var LBtnY := ClientHeight - LFooterH + (LFooterH - LBtnH) div 2;

  { 오른쪽부터 취소 · 완료(또는 다음) · 이전 순으로 채운다. }
  var LRight := ClientWidth - LPad;

  if FBtnCancel.Visible then
  begin
    FBtnCancel.SetBounds(LRight - LBtnW, LBtnY, LBtnW, LBtnH);
    Dec(LRight, LBtnW + LGap);
  end;

  if FBtnFinish.Visible then
  begin
    FBtnFinish.SetBounds(LRight - LBtnW, LBtnY, LBtnW, LBtnH);
    Dec(LRight, LBtnW + LGap);
  end;

  if FBtnNext.Visible then
  begin
    FBtnNext.SetBounds(LRight - LBtnW, LBtnY, LBtnW, LBtnH);
    Dec(LRight, LBtnW + LGap);
  end;

  if FBtnBack.Visible then
  begin
    FBtnBack.SetBounds(LRight - LBtnW, LBtnY, LBtnW, LBtnH);
  end;

  { 도움말만 왼쪽 끝에 둔다 — 나머지와 성격이 다르다. }
  if FBtnHelp.Visible then
  begin
    FBtnHelp.SetBounds(LPad, LBtnY, LBtnW, LBtnH);
  end;

  { 페이지 영역 — 머리말·단계 표시·버튼 바를 뺀 나머지. }
  var LTop := 0;
  if FShowHeader then
  begin
    Inc(LTop, Sc(CHEADER_H));
  end;

  if FShowSteps = wsTop then
  begin
    Inc(LTop, Sc(CSTEPS_TOP_H));
  end;

  var LLeft := 0;
  if FShowSteps = wsLeft then
  begin
    LLeft := Sc(CSTEPS_LEFT_W);
  end;

  var LPageH := ClientHeight - LTop - LFooterH;
  if LPageH < 0 then
  begin
    LPageH := 0;
  end;

  { 주의: 밀어 넣는 중에는 위치를 건드리지 않는다 — 애니메이션과 싸운다. }
  if FSliding then
  begin
    Exit;
  end;

  for var LPage in FPages do
  begin
    LPage.SetBounds(LLeft, LTop, ClientWidth - LLeft, LPageH);
  end;
end;

procedure TWizard.Resize;
begin
  inherited;

  UpdateLayout;
end;

procedure TWizard.DoButtonClick(ASender: TObject);
begin
  if ASender = FBtnNext then
  begin
    GoNext;
  end
  else
  if ASender = FBtnBack then
  begin
    GoBack;
  end
  else
  if ASender = FBtnFinish then
  begin
    if Assigned(FOnFinish) then
    begin
      FOnFinish(Self);
    end;
  end
  else
  if ASender = FBtnCancel then
  begin
    if Assigned(FOnCancel) then
    begin
      FOnCancel(Self);
    end;
  end
  else
  if ASender = FBtnHelp then
  begin
    if Assigned(FOnHelp) then
    begin
      FOnHelp(Self);
    end;
  end;
end;

procedure TWizard.DrawHeader(const ARect: TRect);
begin
  var LPage := GetActivePage;
  if not Assigned(LPage) then
  begin
    Exit;
  end;

  var LBg: TColor;
  ResolveStyleColor(ResolvedPartStyle('header', ssNormal).Bg, Theme('bg.card'), LBg);
  D2D.FillRect(ARect, LBg);

  var LPad := Sc(CPAD);
  var LTextLeft := ARect.Left + LPad;

  { 아이콘이 있으면 왼쪽에 두고 글자를 밀어 준다. }
  if LPage.IconName <> '' then
  begin
    var LIcon := SvgIcons.Get(LPage.IconName);
    if LIcon <> nil then
    begin
      var LSize := Sc(CICON);
      LIcon.Draw(D2D, LTextLeft, ARect.Top + (ARect.Height - LSize) div 2, LSize, Theme('accent'));
      Inc(LTextLeft, LSize + LPad);
    end;
  end;

  var LTitle := LPage.Title;
  if LTitle = '' then
  begin
    LTitle := LPage.Caption;
  end;

  var LHasDesc := LPage.Description <> '';

  { 제목만 있으면 세로 가운데, 설명이 있으면 둘을 위아래로 나눈다. }
  var LTitleY := ARect.Top + (ARect.Height - D2D.TextHeight('Ag')) div 2;
  if LHasDesc then
  begin
    LTitleY := ARect.Top + Sc(12);
  end;

  D2D.SetFont(Font.Name, Font.Size, True);
  D2D.DrawText(LTitle, LTextLeft, LTitleY, Theme('text'));
  D2D.SetFont(Font.Name, Font.Size);

  if LHasDesc then
  begin
    D2D.DrawText(LPage.Description, LTextLeft, LTitleY + D2D.TextHeight('Ag') + Sc(4),
      Theme('text.secondary'));
  end;

  { 아래 구분선 }
  D2D.DrawHLine(ARect.Left, ARect.Right, ARect.Bottom - 1, Theme('border'), 0.6);
end;

procedure TWizard.DrawSteps(const ARect: TRect);
begin
  if FPages.Count = 0 then
  begin
    Exit;
  end;

  var LAccent := Theme('accent');
  var LDim := Theme('text.secondary');
  var LDotR := Sc(5);
  var LPad := Sc(CPAD);
  var LSteps := ShownSteps;

  if FShowSteps = wsTop then
  begin
    { 가로 — 점을 균등 배치하고 사이를 선으로 잇는다. }
    var LCount := Integer(Length(LSteps));
    var LStep := (ARect.Width - LPad * 2) div Max(1, LCount);
    var LY := ARect.Top + ARect.Height div 2;

    for var I := 0 to LCount - 1 do
    begin
      var LCX := ARect.Left + LPad + LStep div 2 + I * LStep;

      if I > 0 then
      begin
        var LPrevCX := ARect.Left + LPad + LStep div 2 + (I - 1) * LStep;
        D2D.DrawLine(LPrevCX + LDotR * 2, LY, LCX - LDotR * 2, LY, Theme('border'), 1.0, 1.0);
      end;

      { 지나온 단계와 지금 단계는 강조색, 앞으로 갈 단계는 흐리게. }
      var LColor := LDim;
      if LSteps[I] <= FActiveIndex then
      begin
        LColor := LAccent;
      end;

      D2D.FillCircle(LCX, LY, LDotR, LColor);
    end;

    Exit;
  end;

  { 세로 목록 — 이름까지 보여줄 자리가 있다. }
  var LRowH := Sc(28);
  var LY := ARect.Top + LPad;

  for var I in LSteps do
  begin
    var LColor := LDim;
    if I = FActiveIndex then
    begin
      LColor := LAccent;
    end
    else
    if I < FActiveIndex then
    begin
      LColor := Theme('text');
    end;

    D2D.FillCircle(ARect.Left + LPad + LDotR, LY + LRowH div 2, LDotR, LColor);

    var LText := FPages[I].Caption;
    if LText = '' then
    begin
      LText := FPages[I].Title;
    end;

    D2D.DrawText(LText, ARect.Left + LPad + LDotR * 2 + Sc(10),
      LY + (LRowH - D2D.TextHeight('Ag')) div 2, LColor);

    Inc(LY, LRowH);
  end;
end;

function TWizard.PaintedBgColor: TColor;
begin
  ResolveStyleColor(ResolvedStyle(ssNormal).Bg, Theme('bg'), Result);
end;

procedure TWizard.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  D2D.Clear(PaintedBgColor);

  var LTop := 0;

  if FShowHeader then
  begin
    var LH := Sc(CHEADER_H);
    DrawHeader(Rect(0, 0, ClientWidth, LH));
    Inc(LTop, LH);
  end;

  if FShowSteps = wsTop then
  begin
    var LH := Sc(CSTEPS_TOP_H);
    DrawSteps(Rect(0, LTop, ClientWidth, LTop + LH));
  end
  else
  if FShowSteps = wsLeft then
  begin
    var LW := Sc(CSTEPS_LEFT_W);
    var LBottom := ClientHeight - Sc(CFOOTER_H);

    var LSideBg: TColor;
    ResolveStyleColor(ResolvedPartStyle('steps', ssNormal).Bg, Theme('bg.card'), LSideBg);
    D2D.FillRect(Rect(0, LTop, LW, LBottom), LSideBg);

    DrawSteps(Rect(0, LTop, LW, LBottom));
    D2D.DrawVLine(LW - 1, LTop, LBottom, Theme('border'), 0.6);
  end;

  { 버튼 바 — 위쪽 구분선만 긋는다(배경은 컨트롤 배경 그대로). }
  var LFooterTop := ClientHeight - Sc(CFOOTER_H);
  D2D.DrawHLine(0, ClientWidth, LFooterTop, Theme('border'), 0.6);
end;

procedure TWizard.SetButtons(AValue: TWizardButtons);
begin
  if FButtons = AValue then
  begin
    Exit;
  end;

  FButtons := AValue;
  UpdateButtons;
  Invalidate;
end;

procedure TWizard.SetShowHeader(AValue: Boolean);
begin
  if FShowHeader = AValue then
  begin
    Exit;
  end;

  FShowHeader := AValue;
  UpdateLayout;
  Invalidate;
end;

procedure TWizard.SetShowSteps(AValue: TWizardSteps);
begin
  if FShowSteps = AValue then
  begin
    Exit;
  end;

  FShowSteps := AValue;
  UpdateLayout;
  Invalidate;
end;

{$REGION 'IAccessibleControl'}

function TWizard.UIARole: TUIARole;
begin
  Result := urGroup;
end;

function TWizard.UIAName: string;
begin
  var LPage := GetActivePage;
  if Assigned(LPage) then
  begin
    Result := LPage.Title;
  end
  else
  begin
    Result := Name;
  end;
end;

function TWizard.UIAValue: string;
begin
  { 지금 몇 번째 단계인지 읽어 준다 — 화면만 보고는 알 수 없는 정보다. }
  var LSteps := ShownSteps;
  var LPosition := 0;
  for var LStep in LSteps do
  begin
    if LStep <= FActiveIndex then
    begin
      Inc(LPosition);
    end;
  end;

  Result := Format('%d / %d', [LPosition, Length(LSteps)]);
end;

function TWizard.UIAPatterns: TUIAPatterns;
begin
  Result := [];
end;

function TWizard.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TWizard.UIAInvoke;
begin
  { 컨테이너라 실행할 것이 없다. }
end;

function TWizard.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TWizard.UIAToggle;
begin
  { 토글 대상이 아니다. }
end;

function TWizard.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TWizard.UIASetValue(const AValue: string);
begin
  { 읽기 전용이다. }
end;

function TWizard.UIAElements: TUIAElements;
begin
  Result := nil;
end;

procedure TWizard.UIAElementInvoke(const AId: Integer);
begin
  { 하위 요소를 따로 노출하지 않는다 — 버튼·페이지 내용이 각자 컨트롤이라 스스로 나온다. }
end;

procedure TWizard.UIAElementSelect(const AId: Integer);
begin
end;

procedure TWizard.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
end;

function TWizard.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TWizard.UIASelectSelf;
begin
end;

procedure TWizard.UIAElementToggle(const AId: Integer);
begin
end;

function TWizard.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TWizard.UIARangeSetValue(const AValue: Double);
begin
end;

function TWizard.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TWizard.UIAExpandSelf(const AExpand: Boolean);
begin
end;

{$ENDREGION}

{$ENDREGION}

{$REGION 'TWizard (INavigateTarget)'}
function TWizard.CanNavigate(ACommand: TNavigateCommand): Boolean;
begin
  case ACommand of
    nvPrior:
      Result := PrevPageIndex >= 0;
    nvNext:
      { 마지막 단계의 「다음」은 완료(OnFinish)다 — 그래서 페이지가 있으면 늘 살아 있다. }
      Result := PageCount > 0;
  else
    Result := False;
  end;
end;

procedure TWizard.ExecuteNavigate(ACommand: TNavigateCommand);
begin
  case ACommand of
    nvPrior:
      GoBack;
    nvNext:
      GoNext;
  end;
end;
{$ENDREGION}

function TWizardPage.AutomationKind: TAutomationKind;
begin
  Result := akPane;
end;

end.
