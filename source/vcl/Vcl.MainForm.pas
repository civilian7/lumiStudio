unit Vcl.MainForm;

/// <summary>새 SC 앱의 메인 폼 셸 — 프레임리스 캡션바(TFramelessForm 상속으로 자동
/// 제공) + 캡션바 내장 메뉴바 + 툴바 + 상태바 + 좌측 사이드바(리사이즈 그립 포함)를
/// 조립한다. 중앙 콘텐츠는 베이스가 자동 생성하는 ContentPanel 을 재사용한다.
/// DataChat 도메인 요소(DB/커밋 패널 등)는 포함하지 않는다.</summary>
/// <remarks>
///   <b>사용법</b>: 이 클래스를 직접 인스턴스화하지 않는다. 앱의 최종 폼이 이를 상속하고
///   Build* 4개를 오버라이드한 뒤, 자기 생성자에서 반드시 <c>BuildFrame</c>을 명시 호출한다:
///   <code>
///   constructor TFormMain.Create(AOwner: TComponent);
///   begin
///     inherited Create(AOwner);
///     BuildFrame;
///   end;
///   </code>
///   TMainForm.Create 자체는 BuildFrame 을 호출하지 않는다(가상 메서드 조기 디스패치 방지).
///   창 위치는 PositionKey='main' 으로, 사이드바 폭/표시는 DoClose 에서 System.Settings[layout]에
///   저장된다.
/// </remarks>

interface

{$REGION 'uses'}
uses
  System.Classes,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.Forms,
  Vcl.Bar,
  Vcl.TitleBarCtrls,
  Vcl.ShellLogin,
  Vcl.ShellLogin.Caption,
  Vcl.StatusBar,
  Vcl.Panel,
  Vcl.Workbench;
{$ENDREGION}

type
  /// <summary>셸의 판 자리 빌더 — <see cref="TWorkbench.AddPanel"/> 을 얇게 감싼 문법이다.</summary>
  IShellPanels = interface
    ['{6D90F046-4551-4161-82B4-E16B8D1B66FF}']
    /// <summary>판 하나를 만든다. 처음 불릴 때 워크벤치가 서고, 이후는 <c>TWorkbench.AddPanel</c> 을 부를 뿐이다.</summary>
    /// <param name="AId">판 식별자(저장·명령 이름의 근거). 겹치면 <c>EWorkbenchError</c>.</param>
    /// <param name="ACaption">판 제목.</param>
    /// <param name="AIcon">아이콘 이름(<c>SvgIcons</c>). 비워도 된다.</param>
    /// <param name="AArea">기본으로 놓일 영역.</param>
    /// <returns>만든 판. 앱은 여기에 제 컨트롤을 붙인다.</returns>
    function  Add(const AId, ACaption, AIcon: string; AArea: TWorkbenchArea): TWorkbenchPanel;
    /// <summary>배치를 적어 둘 설정 절을 정한다. 기본은 <c>layout</c>, 비우면 저장하지 않는다.</summary>
    /// <param name="AValue">설정 절 이름.</param>
    /// <returns>메서드 체인용으로 자기 자신.</returns>
    function  SettingsSection(const AValue: string): IShellPanels;
  end;

  /// <summary>캡션바 오른쪽 단추 자리 빌더 — 켜기만 하면 셸이 단추를 만들고 동작까지 잇는다.</summary>
  /// <remarks>주의: 설정(톱니) 단추는 켜지 않아도 늘 선다(<see cref="TMainForm.BuildSettingsButton"/>).</remarks>
  IShellCaption = interface
    ['{0C1E5B7A-6F43-4D2B-9E58-3A7C2D41B9E6}']
    /// <summary>도움말 단추(「?」)를 켭니다 — 설정 단추 왼쪽에 서고, 누르면 <c>THelpMode.Enter</c>(Ctrl+F1 과 같은 도움말 모드)에 들어갑니다.</summary>
    /// <returns>메서드 체인용으로 자기 자신.</returns>
    /// <remarks>동작을 바꾸려면 <see cref="TMainForm.OnCaptionHelp"/> 를 겁니다.</remarks>
    function  Help: IShellCaption;
    /// <summary>「로그인」 단추를 켭니다 — <b>기본 로그인 창</b>(아이디·비밀번호)을 쓰고, 확인은 <paramref name="AAuthenticate"/> 에 맡깁니다.</summary>
    /// <param name="AAuthenticate">아이디·비밀번호를 확인할 손. 주의: 필수 — 기본 창은 확인 없이 아무 이름이나 통과시키지 않는다.</param>
    /// <returns>메서드 체인용으로 자기 자신.</returns>
    /// <remarks>단추는 「?」·톱니 왼쪽에 섭니다. 로그인 상태는 <see cref="TMainForm.Login"/> 으로 읽고 알립니다.</remarks>
    function  Login(const AAuthenticate: TLoginAuthenticateFunc): IShellCaption; overload;
    /// <summary>「로그인」 단추를 켭니다 — 누르면 등록한 로그인 창 클래스를 띄웁니다.</summary>
    /// <param name="ADialogClass">띄울 창. 로그인 방식(계정 서버·SSO 등)은 그 창이 정한다.</param>
    /// <returns>메서드 체인용으로 자기 자신.</returns>
    function  Login(ADialogClass: TLoginDialogClass): IShellCaption; overload;
  end;

  /// <summary><see cref="TMainForm.ConfigureShell"/> 이 받는 빌더 — 캡션바 단추 자리와 판 자리.</summary>
  IShellBuilder = interface
    ['{622647D4-CC95-4F3B-A77A-BDAA8B449DE2}']
    /// <summary>캡션바 오른쪽 단추 자리.</summary>
    /// <returns>단추를 켜는 빌더.</returns>
    function  Caption: IShellCaption;
    /// <summary>도구 창(판) 등록 자리. 판을 하나라도 더하면 워크벤치가 서고 종전 사이드바 훅은 불리지 않습니다.</summary>
    /// <returns>판을 더하는 빌더.</returns>
    function  Panels: IShellPanels;
  end;

  /// <summary>메뉴바를 어디에 둘지.</summary>
  TMenuBarPlacement = (
    /// <summary>캡션바 안(기본) — 제목 줄 한 줄에 메뉴를 올려 세로 자리를 아낀다.</summary>
    mbpCaption,
    /// <summary>캡션바 아래 한 줄 — 일반 윈도우 앱처럼 제목 줄과 메뉴 줄을 나눈다.</summary>
    mbpBelowCaption
  );

  /// <summary>프레임리스 메인 폼의 셸이다. 파생 폼이 <see cref="BuildFrame"/> 을 호출해 메뉴·툴바·상태바와 본문 주변의 판을 조립한다.</summary>
  TMainForm = class(TFramelessForm)
  private
    FHelpButton: TCaptionButtonItem;
    FKeyMenuActivatesMenuBar: Boolean;
    FLogin: TLoginCaption;
    FLoginAuthenticate: TLoginAuthenticateFunc;
    FLoginDialogClass: TLoginDialogClass;
    FMenuBarPlacement: TMenuBarPlacement;
    FShowHelpButton: Boolean;
    FShowLogin: Boolean;
    // 주의: 거꾸로 둔다(기본 False = 저장함) — CreateNew 로 만들어 이 클래스의 Create 를 타지 않는 앱도 종전 동작을 얻는다.
    FSkipSidebarLayout: Boolean;
    FWorkbench: TWorkbench;

    FOnCaptionHelp: TNotifyEvent;
    procedure CMShowingChanged(var AMessage: TMessage); message CM_SHOWINGCHANGED;
    function  GetPersistSidebarLayout: Boolean;
    procedure HelpButtonClick(ASender: TObject);
    procedure SetPersistSidebarLayout(AValue: Boolean);
    procedure WMSysCommand(var AMsg: TWMSysCommand); message WM_SYSCOMMAND;
    procedure SetKeyMenuActivatesMenuBar(AValue: Boolean);
    procedure PlaceMenuBarBelowCaption;
  protected
    FMenuBar: TMenuBar;
    FRightSidebarContainer: TPanel;
    FSettingsButton: TCaptionButtonItem;
    FSidebarContainer: TPanel;
    FStatusBar: TStatusBar;
    FToolBar: TToolBar;

    /// <summary>레이아웃 크기 설정값(<b>96dpi 논리값</b>)을 현재 배율의 물리 px 로 읽는다.</summary>
    /// <param name="AKey"><c>layout</c> 절의 키.</param>
    /// <param name="ADefault96">값이 없을 때 쓸 96dpi 논리값.</param>
    /// <returns>현재 배율로 올린 px.</returns>
    /// <remarks>
    ///   주의: 사이드바 폭과 <b>같은 규칙</b>이다 — 앱이 제 패널(출력 창·보조 판)의 크기를 적을 때도
    ///   이 짝을 쓰면 배율이 다른 화면을 오가도 폭이 불어나거나 줄지 않는다.
    /// </remarks>
    function  ReadLayoutSize(const AKey: string; ADefault96: Integer): Integer;
    /// <summary>물리 px 크기를 96dpi 논리값으로 내려 <c>layout</c> 절의 <paramref name="AKey"/> 에 적는다.</summary>
    /// <param name="AKey"><c>layout</c> 절의 키.</param>
    /// <param name="APhysical">현재 배율의 물리 px.</param>
    procedure WriteLayoutSize(const AKey: string; APhysical: Integer);

    /// <summary>사이드바 컨테이너 하나를 만든다 — 폭·표시를 설정에서 되살리고 리사이즈 그립을 단다.</summary>
    /// <param name="AAlign">붙일 쪽. <c>alLeft</c> 또는 <c>alRight</c>.</param>
    /// <param name="AWidthKey">폭을 적어 둘 설정 열쇠(<c>layout</c> 절).</param>
    /// <param name="AVisibleKey">보임을 적어 둘 설정 열쇠.</param>
    /// <param name="ADefaultWidth">설정에 없을 때 쓸 폭 — <b>96dpi 논리값</b>이다.</param>
    /// <param name="ADefaultVisible">설정에 없을 때 보일 것인가.</param>
    /// <returns>만든 컨테이너. 앱은 여기에 제 컨트롤을 붙인다.</returns>
    /// <remarks>
    ///   주의: <b>좌우가 이 한 곳을 함께 쓴다</b> — DPI 셈과 설정 영속화가 두 벌이 되면 한쪽만
    ///   고쳐져 배율이 다른 화면에서 한쪽 사이드바만 폭이 어긋난다.
    ///   주의: 그립의 <b>끄는 방향</b>은 <see cref="TResizeGrip"/> 이 부모의 <c>Align</c> 을 보고
    ///   스스로 정한다 — 여기서 부호를 다루지 않는다.
    /// </remarks>
    function CreateSidebarContainer(AAlign: TAlign; const AWidthKey, AVisibleKey: string;
      ADefaultWidth: Integer; ADefaultVisible: Boolean): TPanel;
    /// <summary>사이드바 하나의 폭·표시를 설정에 적는다(<see cref="DoClose"/> 가 부른다).</summary>
    procedure SaveSidebarState(APanel: TPanel; const AWidthKey, AVisibleKey: string);

    /// <summary>메뉴바를 캡션바 높이의 <b>세로 가운데</b>에 놓는다.</summary>
    /// <remarks>
    ///   주의: <b>메뉴바는 자기 높이를 스스로 정한다</b> — <c>TMenuBar.DoItemLayout</c> 이
    ///   글꼴에서 높이를 끌어내 매 배치마다 다시 넣는다(앱 줌을 따라가야 해서 그렇다).
    ///   그래서 <c>SetBounds</c> 로 캡션바 높이를 주거나 <c>akBottom</c> 으로 늘려 두어도
    ///   곧바로 되돌려지고, <c>Top</c> 만 0 으로 남아 <b>메뉴가 캡션바 위쪽에 달라붙는다</b>
    ///   (캡션 26px 에 메뉴 18px 이면 아래로 8px 이 빈다).
    ///   높이를 되돌려 주는 쪽을 고치면 줌 대응이 깨지므로, <b>놓는 쪽</b>에서 가운데로 민다.
    /// </remarks>
    procedure CenterMenuBar; virtual;
    /// <summary>메뉴바가 스스로 높이를 바꾸면 다시 가운데로 민다.</summary>
    procedure MenuBarResized(ASender: TObject);

    /// <summary>메뉴 구성. 하위 클래스가 오버라이드해 MenuBar.AddMenu(...) 로 채운다.</summary>
    procedure BuildMenus; virtual;
    /// <summary>
    ///   캡션바 오른쪽 끝의 <b>설정 버튼</b>을 만든다. 기본으로 하나 붙는다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>caSettings</c> 는 <c>TCustomForm.DispatchCaptionButton</c> 이 이미 아는
    ///   동작이다 — 누르면 <c>TThemeSelector</c> 가 열려 테마·언어를 그 자리에서 갈아
    ///   끼우고, 맨 아래 「환경설정...」 을 고르면 <c>OnCaptionSettings</c> 가 발화한다.
    ///   무엇을 보일지는 <c>CaptionSettingsSections</c>, 테마 목록은
    ///   <c>CaptionThemeNames</c> 로 앱이 좁힐 수 있다.
    ///   주의: 필요 없으면 이것을 재정의해 비워 두면 된다 — 버튼을 만들지 않는 것이
    ///   나중에 <c>FSettingsButton</c> 을 숨기는 것보다 자국이 적다.
    /// </remarks>
    procedure BuildSettingsButton; virtual;
    /// <summary>캡션바의 <b>도움말 단추</b>(「?」)를 만든다 — 빌더의 <c>Caption.Help</c> 로 켰을 때만 불린다.</summary>
    /// <remarks>
    ///   주의: 설정 단추 <b>뒤에</b> 불린다 — <c>cbaRight</c> 는 올린 차례의 반대로 쌓이므로 「?」 가 톱니 왼쪽에 선다.
    ///   앱이 뒤에 올리는 항목(계정 등)은 다시 그 왼쪽이라 아이콘 단추끼리 붙어 선다.
    ///   주의: 툴팁의 단축키 글자는 <c>THelpMode.ShortCut</c> 에서 읽는다 — 진입 키를 바꾸면 툴팁이 따라온다.
    /// </remarks>
    procedure BuildHelpButton; virtual;
    /// <summary>캡션바의 <b>「로그인」 단추</b>를 만든다 — 빌더의 <c>Caption.Login</c> 으로 켰을 때만 불린다.</summary>
    /// <remarks>주의: 「?」 뒤에 불린다 — 그래서 [로그인] [?] [톱니] 차례로 선다.</remarks>
    procedure BuildLoginButton; virtual;
    /// <summary>도움말 단추가 눌렸다. <see cref="OnCaptionHelp"/> 가 걸려 있으면 그것을, 아니면 <c>THelpMode.Enter</c> 를 부른다.</summary>
    procedure DoCaptionHelp; virtual;
    /// <summary>좌측 사이드바 내용 구성. 하위 클래스가 오버라이드해 SidebarContainer 에
    /// 컨트롤을 부착한다. 기본 구현은 컨테이너(+리사이즈 그립)만 만들고 내용은 비워둔다.</summary>
    procedure BuildSidebar; virtual;
    /// <summary>우측 사이드바 내용 구성 — 좌측과 같은 규칙이되 <b>기본은 감춰져 있다</b>.</summary>
    /// <remarks>
    ///   주의: <b>기본이 감춤인 까닭</b>: 이 셸을 쓰는 앱 대부분은 우측 판이 없다. 좌측처럼
    ///   기본으로 보이면 <b>그 앱들의 본문이 아무 내용도 없는 판에게 자리를 내준다</b>.
    ///   쓰는 앱은 <c>RightSidebarContainer.Visible := True</c> 한 줄이면 된다.
    ///   <para>주의: 컨테이너는 <b>만들어 둔다</b>(감추기만 한다) — 안 만들면 쓰려는 앱이
    ///   <c>Align</c> 순서·DPI 폭·설정 열쇠를 <b>제 손으로 다시 적어야</b> 하고, 그러면
    ///   좌우가 서로 다른 규칙으로 갈린다.</para>
    ///   <para>주의: <b>본문(alClient)보다 먼저</b> 불린다(<see cref="BuildFrame"/>) — 좌우가
    ///   자리를 잡은 뒤라야 본문이 남은 자리를 온전히 먹는다.</para>
    /// </remarks>
    procedure BuildRightSidebar; virtual;
    /// <summary>상태바 패널 구성. 하위 클래스가 오버라이드해 (StatusBar as IStatusService).SetPanel(...) 로 채운다.</summary>
    procedure BuildStatusBar; virtual;
    /// <summary>
    ///   본문 <b>아래쪽 판</b>(출력 창·로그 창 같은 것)을 만드는 자리. 기본은 아무것도 만들지 않는다.
    /// </summary>
    /// <remarks>
    ///   주의: <see cref="BuildStatusBar"/> 뒤, <b>사이드바보다 먼저</b> 불린다 — <c>ContentPanel</c> 에
    ///   <c>alBottom</c> 으로 얹으면 좌우 사이드바 <b>아래로 창 폭 전체</b>를 차지한다. 사이드바
    ///   사이에만 두려면 본문을 지을 때 만든다.
    /// </remarks>
    procedure BuildBottomPanel; virtual;
    /// <summary>상태바를 <b>만든다</b>. 파생 상태바를 쓰려면 재정의한다.</summary>
    /// <returns>폼이 소유하고 <c>Parent = Self</c> 인 상태바. 여백·패널 구성은 <see cref="BuildFrame"/> 이 이어서 한다.</returns>
    /// <remarks>
    ///   주의: 앱 고유 패널(연결 상태 등)을 상속으로 더한 상태바를 쓰는 앱을 위한 자리다 — 재정의하지
    ///   않으면 <c>TStatusBar</c> 를 만든다. 파생 타입으로 다루려면 재정의 안에서 받은 결과를
    ///   제 필드에 따로 보관한다.
    /// </remarks>
    function  CreateStatusBar: TStatusBar; virtual;
    /// <summary>메뉴바를 <b>만든다</b>. 파생 메뉴바를 쓰려면 재정의한다.</summary>
    /// <returns>폼이 소유하고 <c>Parent = CaptionBar</c> 인 메뉴바.</returns>
    /// <remarks>
    ///   키보드 활성화·자리·크기 따라가기와 <see cref="BuildMenus"/> 는 <see cref="BuildFrame"/> 이 이어서 한다 —
    ///   재정의는 만들기만 한다.
    /// </remarks>
    function  CreateMenuBar: TMenuBar; virtual;
    /// <summary>캡션바 아래 툴바 줄을 <b>만든다</b>. 기본은 <c>alTop</c> 툴바 하나다.</summary>
    /// <returns>주 툴바(<see cref="ToolBar"/>, <see cref="BuildToolButtons"/> 가 채운다). <c>nil</c> 이면 툴바 없는 셸이다.</returns>
    /// <remarks>
    ///   여러 줄(밴드 컨테이너 등)을 쓰는 앱이 재정의한다 — 그 안에서 줄을 다 만들고 주 툴바 하나를 돌려준다.
    ///   주의: <c>nil</c> 을 돌려주면 <see cref="BuildToolButtons"/> 를 부르지 않는다.
    /// </remarks>
    function  CreateToolBars: TToolBar; virtual;
    /// <summary>판 자리 워크벤치를 <b>만든다</b> — <see cref="ConfigureShell"/> 에서 판을 처음 더할 때 한 번 불린다.</summary>
    /// <returns>폼이 소유하고 <c>ContentPanel</c> 에 <c>alClient</c> 로 얹힌 워크벤치.</returns>
    /// <remarks>
    ///   주의: <c>Parent</c> 를 걸어 돌려준다 — 판의 명령이 폼 명령 스코프에 들어가려면 판을 더하기 전에 폼에 닿아 있어야 한다.
    ///   <c>SettingsSection</c> 은 부른 쪽(빌더)이 정한다.
    /// </remarks>
    function  CreateWorkbench: TWorkbench; virtual;
    /// <summary>판을 하나도 더하지 않아도 워크벤치를 세울 것인가. 기본은 <c>False</c>.</summary>
    /// <returns><c>True</c> 면 <see cref="BuildFrame"/> 이 <see cref="ConfigureShell"/> 뒤에 <see cref="CreateWorkbench"/> 를 부른다.</returns>
    /// <remarks>
    ///   워크벤치를 늘 쓰는 셸(판을 <c>.dfm</c> 에 두거나 실행 중에 더하는 셸)이 재정의한다. 그런 셸은 판이 없어도
    ///   옛 사이드바 경로(<see cref="BuildSidebar"/> 등)를 타지 않는다.
    /// </remarks>
    function  UsesWorkbench: Boolean; virtual;
    /// <summary>툴바 버튼 구성. 하위 클래스가 오버라이드해 ToolBar.AddButton(...) 로 채운다.</summary>
    procedure BuildToolButtons; virtual;

    /// <summary>셸의 판 자리를 선언한다 — <see cref="BuildFrame"/> 맨 앞에서 불린다. 기본은 빈 구현.</summary>
    /// <param name="AShell">판을 등록하는 빌더. <c>AShell.Panels.Add(...)</c> 로 판을 하나라도 만들면
    /// 워크벤치가 서고, 옛 사이드바·아래 판(<c>BuildSidebar</c> 등)은 만들지 않는다.</param>
    /// <remarks>
    ///   주의: <c>BuildFrame</c> 은 앱 생성자(또는 <c>CreateControls</c>)가 부른다 — 판에 내용을 지을 때
    ///   필요한 앱 필드는 그 전에 채워 둔다.
    ///   주의: 빌더는 이 호출 안에서만 유효하다 — 필드에 보관하지 않는다.
    /// </remarks>
    procedure ConfigureShell(const AShell: IShellBuilder); virtual;

    /// <summary>종료 시 사이드바 폭/표시를 System.Settings[layout]에 저장(리뷰 I4).</summary>
    procedure DoClose(var Action: TCloseAction); override;
    /// <summary>창 테두리 여백을 맞춘다 — 툴바·상태바의 좌·우·아래 여백도 콘텐츠 패널과 같게 둔다.</summary>
    /// <remarks>주의: 툴바·상태바는 폼 직계 자식이라 콘텐츠 패널의 여백을 따라오지 않는다. 따로 1px 를 박아 두면
    ///   운영체제가 테두리를 그리는 창(Win11, 크기를 바꿀 수 있는 창)에서 그 틈으로 폼 배경이 선처럼 비친다.</remarks>
    procedure UpdateFrameMargins; override;
  public
    constructor Create(AOwner: TComponent); override;

    /// <summary>캡션바·메뉴바·툴바·상태바·사이드바를 조립한다. 반드시 앱 최종 폼의
    /// 생성자에서 inherited Create 이후 명시적으로 호출해야 한다(클래스 문서 참조).</summary>
    procedure BuildFrame; virtual;

    /// <summary>
    ///   F10·Alt(<c>SC_KEYMENU</c>)를 누르면 Windows 시스템 메뉴 대신 <b>메뉴바를 키보드로 연다</b>.
    ///   기본은 <c>False</c>(종전 동작 — 시스템 메뉴).
    /// </summary>
    /// <remarks>
    ///   주의: <b>메뉴바가 있는 셸이면 켜는 편이 맞다.</b> 프레임리스 폼에는 표준 메뉴(<c>TMenu</c>)가
    ///   없어, 그대로 두면 F10 이 이동·크기·닫기 시스템 메뉴를 띄워 우리 메뉴 활성화를 가로챈다.
    ///   주의: 옵트인인 까닭: 이 셸을 쓰는 앱들이 지금 F10 의 시스템 메뉴 동작을 받고 있다 — 기본을
    ///   바꾸면 그 앱들의 키 동작이 말없이 달라진다.
    ///   주의: 메뉴바가 아직 없으면(<see cref="BuildFrame"/> 전) 종전대로 흘려보낸다.
    /// </remarks>
    property KeyMenuActivatesMenuBar: Boolean read FKeyMenuActivatesMenuBar write SetKeyMenuActivatesMenuBar;
    /// <summary>캡션바의 도움말 단추 항목. 빌더의 <c>Caption.Help</c> 로 켰을 때만 <c>Assigned</c>.</summary>
    property HelpButton: TCaptionButtonItem read FHelpButton;
    /// <summary>캡션바의 로그인 항목. 빌더의 <c>Caption.Login</c> 으로 켰을 때만 <c>Assigned</c>.</summary>
    /// <remarks>창 밖에서 상태가 바뀌면(저장된 로그인 갱신·만료) <c>Login.SignedIn</c>/<c>SignedOut</c> 으로 알리고,
    ///   바뀐 것은 <c>Login.OnSignedIn</c>/<c>OnSignedOut</c> 으로 받는다. 카드는 <c>Login.PopupFactory</c> 로 갈아 끼운다.</remarks>
    property Login: TLoginCaption read FLogin;
    /// <summary>캡션바 안에 표시할 메뉴를 담는다. <see cref="BuildMenus"/> 에서 항목을 채운다.</summary>
    property MenuBar: TMenuBar read FMenuBar;
    /// <summary>메뉴바 자리 — 캡션바 안(기본) 또는 캡션바 아래 한 줄.</summary>
    /// <remarks>주의: <see cref="BuildFrame"/> 전에 정한다 — 지은 뒤에 바꾸면 반영되지 않는다.</remarks>
    property MenuBarPlacement: TMenuBarPlacement read FMenuBarPlacement write FMenuBarPlacement;
    /// <summary>
    ///   사이드바(워크벤치를 쓰면 도킹 배치 전체)의 폭·보임을 설정에서 되살리고 닫을 때 적을 것인가. 기본은 <c>True</c>.
    /// </summary>
    /// <remarks>
    ///   주의: 사용자가 「종료 시 레이아웃 저장」을 끌 수 있는 앱을 위한 손잡이다. <c>False</c> 면 사이드바는
    ///   <b>기본 폭·기본 보임</b>으로 지어지고 닫을 때 아무것도 적지 않는다.
    ///   주의: <see cref="BuildFrame"/> <b>전에</b> 정해야 읽기에도 반영된다(파생 생성자에서 <c>BuildFrame</c> 을 부르기 전).
    /// </remarks>
    property PersistSidebarLayout: Boolean read GetPersistSidebarLayout write SetPersistSidebarLayout;
    /// <summary>캡션바의 설정 버튼 항목. <see cref="BuildSettingsButton"/> 이 만든다.</summary>
    property SettingsButton: TCaptionButtonItem read FSettingsButton;
    /// <summary>우측 사이드바 컨테이너. <b>기본은 <c>Visible = False</c></b>(<see cref="BuildRightSidebar"/>).</summary>
    property RightSidebarContainer: TPanel read FRightSidebarContainer;
    /// <summary>본문 왼쪽에 앱 컨트롤을 붙이는 패널이다. 워크벤치를 쓰면 <c>nil</c> 이다.</summary>
    property SidebarContainer: TPanel read FSidebarContainer;
    /// <summary>폼 아래쪽에 상태 패널을 표시한다. <see cref="BuildStatusBar"/> 에서 패널을 채운다.</summary>
    property StatusBar: TStatusBar read FStatusBar;
    /// <summary>캡션바 아래에 도구 버튼을 표시한다. <see cref="BuildToolButtons"/> 에서 버튼을 채운다.</summary>
    property ToolBar: TToolBar read FToolBar;
    /// <summary>판 자리 워크벤치. <see cref="ConfigureShell"/> 에서 판을 하나라도 만들었을 때만 <c>Assigned</c>.</summary>
    property Workbench: TWorkbench read FWorkbench;

    /// <summary>캡션바 도움말 단추를 눌렀을 때 기본 동작(<c>THelpMode.Enter</c>) 대신 부를 처리기.</summary>
    /// <remarks>주의: 걸지 않으면 Ctrl+F1 과 <b>같은 진입점</b>으로 들어간다 — 두 길이 갈리면 한쪽만 고쳐진다.</remarks>
    property OnCaptionHelp: TNotifyEvent read FOnCaptionHelp write FOnCaptionHelp;
  end;

resourcestring
  SMainFormSettingsButtonHint = '테마 · 언어 · 환경설정';
  SMainFormHelpButton = '도움말 단추';
  SMainFormHelpButtonDesc = '누른 뒤 화면의 칸을 가리키면 그 칸의 설명을 보여 줍니다.';

implementation

{$REGION 'uses'}
uses
  System.SysUtils,  { EArgumentNilException }
  System.Generics.Collections,
  System.Generics.Defaults,
  Winapi.Windows,   { MulDiv — 사이드바 폭을 96dpi 논리값으로 되돌린다 }
  Vcl.Menus,        { ShortCutToText — 도움말 단추 툴팁 }
  Vcl.Help,
  Vcl.HintWindow,     { HintText }
  Vcl.ResizeGrip,
  System.Settings,
  System.CommonStrings,
  System.Lang;
{$ENDREGION}

type
  TShellPanels = class(TInterfacedObject, IShellPanels)
  private
    // 원시 포인터 — 빌더는 BuildFrame 안에서만 살고 폼이 더 오래 산다. [weak] 은 쓰지 않는다.
    FForm: TMainForm;
    FSection: string;
  public
    constructor Create(AForm: TMainForm);
    function  Add(const AId, ACaption, AIcon: string; AArea: TWorkbenchArea): TWorkbenchPanel;
    function  SettingsSection(const AValue: string): IShellPanels;
  end;

  TShellCaption = class(TInterfacedObject, IShellCaption)
  private
    // 원시 포인터 — TShellPanels 와 같은 까닭.
    FForm: TMainForm;
  public
    constructor Create(AForm: TMainForm);
    function  Help: IShellCaption;
    function  Login(const AAuthenticate: TLoginAuthenticateFunc): IShellCaption; overload;
    function  Login(ADialogClass: TLoginDialogClass): IShellCaption; overload;
  end;

  TShellBuilder = class(TInterfacedObject, IShellBuilder)
  private
    FCaption: IShellCaption;
    FPanels: IShellPanels;
  public
    constructor Create(AForm: TMainForm);
    function  Caption: IShellCaption;
    function  Panels: IShellPanels;
  end;

{$REGION 'TShellPanels'}
constructor TShellPanels.Create(AForm: TMainForm);
begin
  inherited Create;
  FForm := AForm;
  FSection := 'layout';
end;

function TShellPanels.Add(const AId, ACaption, AIcon: string; AArea: TWorkbenchArea): TWorkbenchPanel;
begin
  if not Assigned(FForm.FWorkbench) then
  begin
    FForm.FWorkbench := FForm.CreateWorkbench;
    FForm.FWorkbench.SettingsSection := FSection;
  end;

  Result := FForm.FWorkbench.AddPanel(AId, ACaption, AIcon, AArea);
end;

function TShellPanels.SettingsSection(const AValue: string): IShellPanels;
begin
  FSection := AValue;
  if Assigned(FForm.FWorkbench) then
  begin
    FForm.FWorkbench.SettingsSection := AValue;
  end;

  Result := Self;
end;
{$ENDREGION}

{$REGION 'TShellCaption'}
constructor TShellCaption.Create(AForm: TMainForm);
begin
  inherited Create;
  FForm := AForm;
end;

function TShellCaption.Help: IShellCaption;
begin
  // 주의: 여기서 단추를 만들지 않는다 — 빌더는 BuildFrame 맨 앞이라 설정 단추가 아직 없고,
  //   먼저 올리면 「?」 가 톱니 오른쪽에 선다. 표시만 해 두고 BuildFrame 이 차례대로 짓는다.
  FForm.FShowHelpButton := True;
  Result := Self;
end;

function TShellCaption.Login(const AAuthenticate: TLoginAuthenticateFunc): IShellCaption;
begin
  // 주의: 확인 손이 없는 기본 창은 여기서 막는다 — 단추를 만드는 BuildFrame 까지 가면 원인 자리가 흐려진다.
  if not Assigned(AAuthenticate) then
  begin
    raise EArgumentNilException.Create(SRes(@SLoginAuthenticateMissing));
  end;

  FForm.FShowLogin := True;
  FForm.FLoginDialogClass := TPasswordLoginDialog;
  FForm.FLoginAuthenticate := AAuthenticate;
  Result := Self;
end;

function TShellCaption.Login(ADialogClass: TLoginDialogClass): IShellCaption;
begin
  if not Assigned(ADialogClass) then
  begin
    raise EArgumentNilException.Create(SRes(@SLoginDialogClassMissing));
  end;

  FForm.FShowLogin := True;
  FForm.FLoginDialogClass := ADialogClass;
  FForm.FLoginAuthenticate := nil;
  Result := Self;
end;
{$ENDREGION}

{$REGION 'TShellBuilder'}
constructor TShellBuilder.Create(AForm: TMainForm);
begin
  inherited Create;
  FCaption := TShellCaption.Create(AForm);
  FPanels := TShellPanels.Create(AForm);
end;

function TShellBuilder.Caption: IShellCaption;
begin
  Result := FCaption;
end;

function TShellBuilder.Panels: IShellPanels;
begin
  Result := FPanels;
end;
{$ENDREGION}

{$REGION 'TMainForm'}
constructor TMainForm.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  // 창 위치 영속화 opt-in — TFramelessForm 의 Load/SaveWindowPosition 기구가 켜진다(리뷰 I4).
  // 폼 파일은 inherited 안에서 이미 읽었다 — 거기서 정한 이름은 그대로 둔다.
  if PositionKey = '' then
    PositionKey := 'main';
end;

procedure TMainForm.CMShowingChanged(var AMessage: TMessage);
begin
  inherited;

  // 주의: inherited 뒤라야 한다 — VCL 은 자식에게 먼저 알리고 폼의 Showing 은 그 뒤에 선다.
  //   그 사이 판들이 잰 보임은 「안 보임」으로 굳어 있으므로 여기서 다시 잰다.
  // 파괴 중에는 워크벤치가 먼저 해제됐을 수 있다 — FWorkbench 는 해제를 통지받지 않는다.
  if Assigned(FWorkbench) and not (csDestroying in ComponentState) then
  begin
    FWorkbench.RecheckShown;
  end;
end;

function TMainForm.GetPersistSidebarLayout: Boolean;
begin
  Result := not FSkipSidebarLayout;
end;

procedure TMainForm.HelpButtonClick(ASender: TObject);
begin
  DoCaptionHelp;
end;

procedure TMainForm.SetPersistSidebarLayout(AValue: Boolean);
begin
  FSkipSidebarLayout := not AValue;
end;

procedure TMainForm.UpdateFrameMargins;
begin
  inherited;

  if ContentPanel = nil then
  begin
    Exit;
  end;

  var LMargins := ContentPanel.Margins;

  if Assigned(FToolBar) then
  begin
    FToolBar.Margins.SetBounds(LMargins.Left, 0, LMargins.Right, 0);
  end;

  if Assigned(FStatusBar) then
  begin
    FStatusBar.Margins.SetBounds(LMargins.Left, 0, LMargins.Right, LMargins.Bottom);
  end;
end;

procedure TMainForm.SetKeyMenuActivatesMenuBar(AValue: Boolean);
begin
  FKeyMenuActivatesMenuBar := AValue;

  if Assigned(FMenuBar) then
  begin
    FMenuBar.KeyboardActivation := AValue;
  end;
end;

procedure TMainForm.WMSysCommand(var AMsg: TWMSysCommand);
begin
  { 주의: 하위 4비트는 시스템 내부 플래그라 $FFF0 으로 가린 뒤 비교한다. }
  if FKeyMenuActivatesMenuBar and Assigned(FMenuBar) and ((AMsg.CmdType and $FFF0) = SC_KEYMENU) then
  begin
    FMenuBar.ActivateKeyboard;
    AMsg.Result := 0;

    Exit;
  end;

  inherited;
end;

function TMainForm.ReadLayoutSize(const AKey: string; ADefault96: Integer): Integer;
begin
  Result := Sc(TAppConfig.Default.ReadInteger('layout.' + AKey, ADefault96));
end;

procedure TMainForm.WriteLayoutSize(const AKey: string; APhysical: Integer);
begin
  TAppConfig.Default.WriteInteger('layout.' + AKey, MulDiv(APhysical, 96, CurrentPPI));
end;

function TMainForm.CreateStatusBar: TStatusBar;
begin
  Result := TStatusBar.Create(Self);
  Result.Parent := Self;
end;

function TMainForm.CreateMenuBar: TMenuBar;
begin
  Result := TMenuBar.Create(Self);
  if FMenuBarPlacement = mbpBelowCaption then
  begin
    Result.Parent := Self;
  end
  else
  begin
    Result.Parent := CaptionBar;
  end;
end;

function TMainForm.CreateToolBars: TToolBar;
begin
  // 폼 직계 자식, 캡션바 아래(alTop). alTop 이므로 Top 은 VCL 이 자동 배치.
  Result := TToolBar.Create(Self);
  Result.Parent := Self;
  Result.Align := alTop;
  Result.AlignWithMargins := True;
  Result.Height := Sc(34);
  Result.TopLine := True;
end;

function TMainForm.CreateWorkbench: TWorkbench;
begin
  // 주의: Parent 가 걸린 뒤에 AddPanel 을 불러야 명령이 폼에 등록된다(전역 관리자로 새지 않는다).
  Result := ContentPanel.AddControl<TWorkbench>('wbMain', '', alClient);
end;

function TMainForm.UsesWorkbench: Boolean;
begin
  Result := False;
end;

procedure TMainForm.BuildBottomPanel;
begin
  // 기본 빈 구현 — 하위 클래스가 오버라이드
end;

procedure TMainForm.ConfigureShell(const AShell: IShellBuilder);
begin
  // 기본 빈 구현 — 하위 클래스가 오버라이드
end;

procedure TMainForm.BuildFrame;
begin
  // 맨 앞이다 — 판이 있는지에 따라 아래의 옛 사이드바 경로를 건너뛴다.
  ConfigureShell(TShellBuilder.Create(Self));
  if not Assigned(FWorkbench) and UsesWorkbench then
  begin
    FWorkbench := CreateWorkbench;
  end;

  DisableAlign;
  try
    // 1) 메뉴바 — 캡션바 자식
    FMenuBar := CreateMenuBar;
    { 주의: 메뉴바의 Alt·F10 활성화는 이 셸의 옵트인 값을 따른다 — 기본(꺼짐)이면 F10 은 종전대로 시스템 메뉴다. }
    FMenuBar.KeyboardActivation := FKeyMenuActivatesMenuBar;
    if FMenuBarPlacement = mbpBelowCaption then
    begin
      // 캡션바 아래 한 줄 — 폼 폭을 다 쓰므로 가운데 맞춤·폭 한도가 필요 없다. 자리는 툴바를 지은 뒤 잡는다.
      FMenuBar.Parent := Self;
      FMenuBar.Align := alTop;
      FMenuBar.Top := CaptionBar.BoundsRect.Bottom;
      BuildMenus;
    end
    else
    begin
      FMenuBar.SetBounds(CaptionBar.BtnMenu.Width, 0, Sc(500), CaptionBar.Height);
      //* akBottom 을 걸지 않는다 — 메뉴바가 자기 높이를 다시 넣으므로 늘어나지 않고,
      //   앵커만 남아 「늘어나 있다」는 착각을 준다. 자리는 CenterMenuBar 가 잡는다.
      FMenuBar.Anchors := [akLeft, akTop];
      //* 둘 다 건다 — 글꼴·배율이 바뀌면 <b>메뉴바 높이</b>가 바뀌기도 하고 <b>캡션바 높이</b>가
      //   바뀌기도 한다. 한쪽만 걸면 그쪽만 안 움직인 경우에 다시 위로 붙는다.
      FMenuBar.OnResize := MenuBarResized;
      CaptionBar.OnResize := MenuBarResized;
      BuildMenus;
      CenterMenuBar;
    end;

    // 1-2) 설정 버튼 — 캡션바 오른쪽 끝(시스템 버튼 왼쪽)
    BuildSettingsButton;

    // 1-3) 도움말 버튼 — 설정 버튼 왼쪽
    if FShowHelpButton then
    begin
      BuildHelpButton;
    end;

    // 1-4) 로그인 단추 — 「?」 왼쪽
    if FShowLogin then
    begin
      BuildLoginButton;
    end;

    // 2) 툴바 — CreateToolBars 가 줄을 만들고 주 툴바를 돌려준다.
    FToolBar := CreateToolBars;
    if Assigned(FToolBar) then
    begin
      BuildToolButtons;
    end;

    // 3) 상태바 — 폼 직계 자식, 생성자가 Align:=alBottom 을 자동 설정
    FStatusBar := CreateStatusBar;
    FStatusBar.AlignWithMargins := True;
    // 툴바·상태바의 여백은 창 테두리 방식에 따라 UpdateFrameMargins 가 정한다(콘텐츠 패널과 같게).
    UpdateFrameMargins;
    BuildStatusBar;

    if not Assigned(FWorkbench) then
    begin
      // 3-2) 아래쪽 판 — 사이드바보다 먼저라야 창 폭 전체를 차지한다
      BuildBottomPanel;

      // 4) 사이드바 — ContentPanel(TFramelessForm 이 자동 생성) 의 좌·우측 자식
      //* 주의: 둘 다 <b>본문(alClient)보다 먼저</b>다 — VCL 은 Align 형제를 선언 순서로 세우므로,
      //   본문이 먼저 서면 남은 자리가 없어 사이드바가 그 위를 덮는다.
      BuildSidebar;
      BuildRightSidebar;
    end;

    if FMenuBarPlacement = mbpBelowCaption then
    begin
      PlaceMenuBarBelowCaption;
    end;
  finally
    EnableAlign;
  end;

  { 주의: 배치를 남기지 않기로 했으면 읽지도 않는다 — 저장본을 읽으면 끈 뒤에도 옛 배치가 돌아오고, 첫 기동에는
    LoadLayout 이 기본 배치를 곧바로 저장했다. }
  if Assigned(FWorkbench) then
  begin
    if PersistSidebarLayout then
    begin
      FWorkbench.LoadLayout;
    end
    else
    begin
      FWorkbench.ResetLayout;
    end;
  end;
end;

procedure TMainForm.BuildHelpButton;
begin
  FHelpButton := CaptionButtons.Add('', 'help');
  FHelpButton.Align := cbaRight;
  FHelpButton.Hint := HintText(SRes(@SMainFormHelpButton), SRes(@SMainFormHelpButtonDesc),
    ShortCutToText(THelpMode.ShortCut));
  FHelpButton.AccessibleName := SRes(@SMainFormHelpButton);
  FHelpButton.OnClick := HelpButtonClick;
end;

procedure TMainForm.BuildLoginButton;
begin
  FLogin := TLoginCaption.Create(Self, FLoginDialogClass, FLoginAuthenticate);
end;

procedure TMainForm.BuildMenus;
begin
  // 기본 빈 구현 — 하위 클래스가 오버라이드
end;

procedure TMainForm.DoCaptionHelp;
begin
  if Assigned(FOnCaptionHelp) then
  begin
    FOnCaptionHelp(Self);

    Exit;
  end;

  THelpMode.Enter;
end;

procedure TMainForm.BuildSettingsButton;
begin
  FSettingsButton := CaptionButtons.Add('', 'settings', caSettings);
  FSettingsButton.Align := cbaRight;
  //* 아이콘만 있는 버튼이라 힌트가 <b>필수</b>다 — 없으면 스크린리더가 "버튼"이라고만 읽고,
  //   눈으로 보는 사람도 톱니가 무엇을 여는지 눌러 봐야 안다.
  FSettingsButton.Hint := SRes(@SMainFormSettingsButtonHint);
  FSettingsButton.AccessibleName := SRes(@SCommonSettings);
end;

{ 캡션바 바로 아래에 메뉴바를, 그 아래에 다른 위쪽 줄(툴바 밴드 등)을 원래 차례대로 둔다.
  주의: VCL 은 alTop 형제를 Top 순서로 쌓는다 — .dfm 에 놓인 툴바가 메뉴바보다 작은 Top 을 가지면 메뉴바
  위로 올라간다. 그래서 메뉴바 아래로 하나씩 밀어 순서를 못 박는다. }
procedure TMainForm.PlaceMenuBarBelowCaption;
begin
  var LTop := CaptionBar.BoundsRect.Bottom;
  FMenuBar.Top := LTop;
  LTop := LTop + FMenuBar.Height;
  var LBars := TList<TControl>.Create;
  try
    for var I := 0 to ControlCount - 1 do
    begin
      var LControl := Controls[I];
      if (LControl.Align = alTop) and (LControl <> FMenuBar) and (LControl <> CaptionBar) then
      begin
        LBars.Add(LControl);
      end;
    end;

    LBars.Sort(TComparer<TControl>.Construct(
      function(const A, B: TControl): Integer
      begin
        Result := A.Top - B.Top;
      end));
    for var LControl in LBars do
    begin
      LTop := LTop + 1;
      LControl.Top := LTop;
      LTop := LTop + LControl.Height;
    end;
  finally
    LBars.Free;
  end;
end;

procedure TMainForm.CenterMenuBar;
begin
  if not Assigned(FMenuBar) or not Assigned(CaptionBar) or (FMenuBarPlacement = mbpBelowCaption) then
  begin
    Exit;
  end;

  var LTop := (CaptionBar.Height - FMenuBar.Height) div 2;
  if LTop < 0 then
  begin
    LTop := 0;
  end;

  if FMenuBar.Top <> LTop then
  begin
    FMenuBar.Top := LTop;
  end;
  { 주의: <b>메뉴바가 오른쪽 단추 밑으로 들어가지 않게 폭 한도를 준다</b> — 창이 좁으면 메뉴바가
    뒤쪽 메뉴를 「»」 뒤로 숨긴다(TMenuBar.MaxWidth). 왼쪽 자리(Left)를 바꾸는 앱은 그 뒤에 이것을 불러야 맞는 폭이 나온다.
    주의: 0 이 되면 「제한 없음」이 되므로 1 이상으로 둔다. }
  var LMaxW := CaptionBar.ContentRight - FMenuBar.Left - Sc(8);
  if LMaxW < 1 then
  begin
    LMaxW := 1;
  end;

  FMenuBar.MaxWidth := LMaxW;
end;

procedure TMainForm.MenuBarResized(ASender: TObject);
begin
  CenterMenuBar;

  { 제목은 메뉴바의 뒤에서 시작한다(TCaptionBar.TitleRect) — 메뉴바의 폭이 바뀌면 제목도 다시 그린다. }
  CaptionBar.Invalidate;
end;

function TMainForm.CreateSidebarContainer(AAlign: TAlign;
  const AWidthKey, AVisibleKey: string; ADefaultWidth: Integer;
  ADefaultVisible: Boolean): TPanel;
begin
  Result := TPanel.Create(Self);
  Result.Parent := ContentPanel;
  Result.Align := AAlign;

  { 주의: <b>설정에 적힌 폭은 96dpi 논리값이다</b>(기본값 220 도 논리값). 픽셀을 그대로
    저장·복원하면 200% 에서 사이드바가 <b>절반 폭</b>으로 열리고, 배율이 다른 화면을 오가며
    저장·복원을 되풀이할 때마다 폭이 계속 줄거나 는다.
    주의: 예외는 아래 그립 폭 하나다 — 그것은 크기가 아니라 <b>선 굵기</b>라 물리 1px 로 둔다(그 자리 주석). }
  if not FSkipSidebarLayout then
  begin
    Result.Width := ReadLayoutSize(AWidthKey, ADefaultWidth);
    Result.Visible := TAppConfig.Default.ReadBool('layout.' + AVisibleKey, ADefaultVisible);
  end
  else
  begin
    Result.Width := Sc(ADefaultWidth);
    Result.Visible := ADefaultVisible;
  end;

  var LGrip := TResizeGrip.Create(Self);
  LGrip.Parent := Result;

  { 주의: 그립은 <b>바깥쪽 가장자리</b>에 선다 — 왼쪽 판이면 오른쪽 변, 오른쪽 판이면 왼쪽 변.
    끄는 방향의 부호는 그립이 부모의 <c>Align</c> 을 보고 스스로 정한다. }
  if AAlign = alRight then
  begin
    LGrip.Align := alLeft;
  end
  else
  begin
    LGrip.Align := alRight;
  end;

  // 주의: 폭은 선 하나다 — 잡는 범위는 그립의 HitExtent(양쪽 3px)가 마우스 훅으로 넓힌다.
  //   4px 띠로 두면 줄마다 색이 다른 이웃(회색 제목 줄·흰 목록)과 어긋나 경계가 둘로 갈라져 보였다.
  //   주의: Sc 를 씌우지 않는다 — 이웃 테두리가 모두 물리 1px 이라 배율대로 키우면 이 선만 두꺼워 보인다.
  LGrip.Width := 1;

  { 주의: 한계는 <b>96DPI 논리값 그대로</b> 준다 — 손잡이가 쓰는 자리에서 스스로 <c>Sc()</c> 를
    입힌다(<c>TResizeGrip.MinSize</c> 설명). 여기서 또 <c>Sc()</c> 를 씌우면 배율을 <b>두 번</b>
    입어 200% 에서 최소 폭이 논리 300 이 된다.
    주의: <c>TSplitter.MinSize</c> 는 반대로 <b>물리 픽셀</b>이다 — 두 컨트롤을 헷갈리지 말 것. }
  LGrip.MinSize := 150;
  LGrip.MaxSize := 500;
end;

procedure TMainForm.SaveSidebarState(APanel: TPanel;
  const AWidthKey, AVisibleKey: string);
begin
  if not Assigned(APanel) or FSkipSidebarLayout then
  begin
    Exit;
  end;

  { 주의: <b>96dpi 논리값으로 되돌려 적는다</b> — 읽는 쪽이 <c>Sc</c> 로 올리므로 여기서
    내리지 않으면 배율이 100%가 아닌 화면에서 <b>켤 때마다 폭이 불어난다</b>. }
  WriteLayoutSize(AWidthKey, APanel.Width);
  TAppConfig.Default.WriteBool('layout.' + AVisibleKey, APanel.Visible);
end;

procedure TMainForm.BuildSidebar;
begin
  FSidebarContainer := CreateSidebarContainer(alLeft,
    'sidebarWidth', 'sidebarVisible', 220, True);
end;

procedure TMainForm.BuildRightSidebar;
begin
  FRightSidebarContainer := CreateSidebarContainer(alRight,
    'rightSidebarWidth', 'rightSidebarVisible', 260, False);
end;

procedure TMainForm.BuildStatusBar;
begin
  // 기본 빈 구현 — 하위 클래스가 오버라이드
end;

procedure TMainForm.BuildToolButtons;
begin
  // 기본 빈 구현 — 하위 클래스가 오버라이드
end;

procedure TMainForm.DoClose(var Action: TCloseAction);
begin
  // 사이드바 폭/표시 영속화(리뷰 I4 — 읽기만 하고 안 쓰면 매 실행 리셋되던 문제 해소).
  if Assigned(FWorkbench) then
  begin
    if PersistSidebarLayout then
    begin
      FWorkbench.SaveLayout;
    end;
  end
  else
  begin
    SaveSidebarState(FSidebarContainer, 'sidebarWidth', 'sidebarVisible');
    SaveSidebarState(FRightSidebarContainer, 'rightSidebarWidth', 'rightSidebarVisible');
  end;

  inherited;
end;
{$ENDREGION}

var
  MainFormResStrings: array[0..2] of TResStringItem;

initialization
  MainFormResStrings[0].Res := @SMainFormSettingsButtonHint; MainFormResStrings[0].Name := 'SMainFormSettingsButtonHint';
  MainFormResStrings[1].Res := @SMainFormHelpButton; MainFormResStrings[1].Name := 'SMainFormHelpButton';
  MainFormResStrings[2].Res := @SMainFormHelpButtonDesc; MainFormResStrings[2].Name := 'SMainFormHelpButtonDesc';
  RegisterLangStrings('Vcl.MainForm', MainFormResStrings);

finalization
  UnregisterLangStrings(MainFormResStrings);

end.
