/// <summary>
///   폼 클래스 계층.
///   TCustomForm: 테마/DWM 공통 베이스 (캡션바 없음, 중립).
///   TFramelessForm: frameless 캡션바(TCaptionBar) + DWM frameless 확장.
///   TForm: OS 표준 캡션/테두리 메인 윈도우 (TCustomForm 직접 파생,
///            WMNCCalcSize 로 클라이언트 분리, 디자이너 친화).
///   TDialog: 모달 다이얼로그용 (리사이즈 없음, 모달 z-order).
/// </summary>
unit Vcl.Forms;

interface

{$REGION 'uses'}
uses
  { 맨 앞: 여기의 TColor·TCanvas 가 뒤 유닛의 것을 가리지 않는다 }
  Vcl.Base.Graphics,
  System.UITypes,
  System.Generics.Collections,
  System.SysUtils,
  System.Classes,
  System.Types,
  Vcl.WinControls,
  export Vcl.WinForms,
  Winapi.Messages,
  Winapi.Windows,
  Vcl.Bar,
  Vcl.Controls,
  Vcl.Mdi,
  export Vcl.Mdi.Background,   { MDIBackgroundStyle 의 값(mdbTile …)을 폼을 쓰는 쪽이 본다 }
  Vcl.TitleBarCtrls,
  System.Embeddable,
  Vcl.CommandManager,
  Vcl.Direct2D,
  System.Lang,
  System.Link,
  Vcl.Panel,
  Vcl.ScrollContent,
  Vcl.ScrollBox,
  Vcl.UIAProvider,
  Vcl.Style,
  Vcl.Themes,
  Vcl.Validator,
  Vcl.Base.Dialogs,  { TCountdown — 저절로 닫히는 대화상자의 남은 시간 }
  Vcl.Timers,
  System.Value,
  System.Voice,
  Vcl.FieldKeys,
  Vcl.Color;
{$ENDREGION}

const
  /// <summary>
  ///   DoStartUp 호출을 위한 내부 메시지
  /// </summary>
  { not WM_APP + 1 .. 15: the platform's (Vcl.Base.Controls.WM_UI_PAINT) }
  WM_STARTUP = WM_APP + 41;
  /// <summary>
  ///   모니터 배치가 바뀐 <b>뒤</b> 창이 화면 안에 있는지 다시 보게 하는 내부 메시지
  ///   (<see cref="TCustomForm.EnsureOnScreen"/>).
  /// </summary>
  WM_ENSUREONSCREEN = WM_APP + 40;
  /// <summary>
  ///   <see cref="TDialog.Timeout"/> 이 다 되어 저절로 닫힌 대화상자의 결과값. 어느 단추의 값(<c>mrOk</c>=1 …)과도 다르다.
  /// </summary>
  TD_TIMEOUT = Vcl.Base.Dialogs.TD_TIMEOUT;

type
  /// <summary>설정 팝업에 포함할 섹션 종류.</summary>
  TCaptionSettingsSection = (
    cssThemes,
    cssLanguages,
    cssSettings
  );
  /// <summary>설정 팝업 섹션 집합.</summary>
  TCaptionSettingsSections = set of TCaptionSettingsSection;

  /// <summary>키보드로 자료를 넣는 화면인가. <see cref="TCustomForm.KeyEntry"/> 참조.</summary>
  TKeyEntry = (keApplication, keOff, keOn);

  /// <summary>
  ///   폼이 <b>받아들여지며 닫히기 직전</b>(확인·예)에 묻는 검증 — <see cref="TCustomForm.OnValidate"/>.
  /// </summary>
  /// <param name="Sender">닫히려는 폼.</param>
  /// <param name="AError">어긋난 까닭. 채우면 폼이 닫히지 않고 이 글을 보여 준다.</param>
  /// <param name="AFocus">
  ///   고쳐야 할 칸. 주면 그 칸에 오류 테두리와 말풍선을 세우고 포커스를 준다. <c>nil</c> 이면 경고 상자로 알린다.
  /// </param>
  TFormValidateEvent = procedure(Sender: TObject; var AError: string; var AFocus: TWinControl) of object;

  /// <summary>델파이는 이 유닛에 둔다 — 스크롤 상자와 폼의 한쪽 막대(<c>Vcl.ScrollBox</c> 의 것).</summary>
  TControlScrollBar = Vcl.ScrollBox.TControlScrollBar;

  IDesignerHook = interface;

  /// <summary>폼을 인쇄하는 크기(<c>TCustomForm.PrintScale</c>).</summary>
  TPrintScale = (poNone, poProportional, poPrintToFit);

  /// <summary>
  ///   프레임리스 커스텀 폼 베이스. DWM 통합, 테마를 제공합니다.
  ///   캡션바/frameless 인프라는 TFramelessForm 이 담당합니다.
  ///   직접 인스턴스화하지 말고 TForm 또는 TDialog를 사용하세요.
  /// </summary>
  TCustomForm = class(TWinForm, ILanguage, IThemeObserver, ILinkable, IStyleScope,
    IUIAAutomationId, ICommandScope, IDensityScope, IVoiceTarget)
  strict private
    // UIA 프로바이더: 인터페이스로 수명(RC) 보유 + 오브젝트 포인터로 Invalidate 접근.
    // 폼은 AutomationId 만 노출하고 나머지 속성/패턴은 OS 기본 창 프로바이더에 위임한다.
    // UIA 루트 프로바이더 호스팅(생성·수명·해제) — TUIAHost 가 전담한다.
    FUIAHost: TUIAHost;
    procedure WMGetObject(var AMessage: TMessage); message WM_GETOBJECT;
  private
    { AutoScroll 인 동안 내용을 굴리는 것 }
    FScrollContent: TFormScrollContent;
    { 폼 파일까지 다 읽었다 — 그 전에는 자식의 자리가 아직 정해지지 않아 굴리지 않는다 }
    FFormFileDone: Boolean;
    procedure UpdateScrolling;
  protected
    { a window with Windows' own caption and frame (TForm, TLayoutForm) }
    function UsesNativeFrame: Boolean; virtual;
    procedure ResetGlassMargins;
    procedure WMNCActivate(var AMessage: TWMNCActivate); message WM_NCACTIVATE;
    procedure WMNCCalcSize(var AMessage: TWMNCCalcSize); message WM_NCCALCSIZE;
    procedure WMDpiChanged(var AMessage: TWMDpi); message WM_DPICHANGED;
    procedure SetAutoScroll(AValue: Boolean); override;
    procedure FormFileApplied(ASizeFromFile: Boolean); override;
    procedure DoCreate; override;
    function  DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean; override;
    procedure MouseMove(AShift: TShiftState; AX, AY: Integer); override;
    procedure MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer); override;
  private
    { 델파이 이름의 막대 — 처음 물을 때 만든다. AutoScroll 이 꺼져 있는 동안은 값만 든다. }
    FHorzScrollBar: TControlScrollBar;
    FVertScrollBar: TControlScrollBar;
    function  GetHorzScrollBar: TControlScrollBar;
    function  GetVertScrollBar: TControlScrollBar;
    procedure SetHorzScrollBar(AValue: TControlScrollBar);
    procedure SetVertScrollBar(AValue: TControlScrollBar);
    function  GetDesignerHook: IDesignerHook;
  private
    /// <summary>뜬 직후 포커스를 줄 컨트롤 — 창이 뜨기 전에 지정됐을 때만 들고 있다.</summary>
    FActiveSCControl: TCustomControl;
    FAutomationId: string;
    FBgBrush: HBRUSH;
    FCommandsCreated: Boolean;
    FControlsCreated: Boolean;
    FBgBrushColor: COLORREF;
    { 테두리(1px 마진) 전용 캐시 붓 — 지우기 색이 본문 바탕으로 갈린 뒤에도 테두리는 남긴다. }
    FBorderBrush: HBRUSH;
    FBorderBrushColor: COLORREF;
    { 콘텐츠 판 둘레 1px 의 색(window.border). 폼의 Color 가 아니다 — 그것은 앱이 정하는 바탕이다. }
    FEdgeColor: TColor;
    FCaptionBarHeight: Integer;
    FCaptionLanguage: string;
    FCaptionSettingsSections: TCaptionSettingsSections;
    FCaptionThemeNames: TArray<string>;
    FCommands: TCommandManager;
    FZoomPercent: Integer;   { 앱 레벨 확대/축소(100=기본) }
    FDensity: TDensity;
    FDispatcher: TLinkDispatcher;
    FKeyEntry: TKeyEntry;
    FPrintScale: TPrintScale;
    FAllowsUnreadInput: Boolean;
    FFieldKeys: TFieldKeys;
    FErrorCode: Integer;
    FErrorMessage: string;
    FGroupName: string;
    /// <summary>지정된 링크 이름. 비어 있으면 클래스 이름에서 딴 기본값을 쓴다.</summary>
    FLinkName: string;
    FPanelMain: TPanel;
    FPositionKey: string;
    FRequest: System.Value.IValue;
    FResponse: System.Value.IValue;
    FScopeSheet: TStyleSheet;
    FScopeStyleGen: Integer;
    FStyleClass: string;
    FStyleSheetText: string;
    FUpdateCount: Integer;
    FValidator: TValidator;

    FCaptionButtons: TCaptionButtonItems;

    { MDI — 메인 폼(fsMDIForm)의 작업 영역, 자식 폼(fsMDIChild)을 두른 틀 }
    FMdiClient: TMdiClient;
    FMdiFrame: TMdiChildFrame;
    FTileMode: TTileMode;
    FWindowMenu: TMenuItem;
    FWindowMenuName: string;
    FMdiOptions: TMdiOptions;
    FMdiBackground: TMdiBackground;
    FMdiDeferShow: Boolean;

    FOnCaptionLanguage: TProc<string>;
    FOnCaptionSettings: TNotifyEvent;
    FOnValidate: TFormValidateEvent;

    function  GetFieldKeys: TFieldKeys;
    function  GetActiveMDIChild: TCustomForm;
    function  GetMdiClient: TMdiClient;
    function  GetMDIAreaRect: TRect;
    function  GetMDIAreaScreenRect: TRect;
    function  GetMonitor: TMonitor;
    function  GetMDIChildCount: Integer;
    function  GetMDIChildren(AIndex: Integer): TCustomForm;
    function  GetWindowMenu: TMenuItem;
    function  MdiMainForm: TCustomForm;
    procedure SetWindowMenu(AValue: TMenuItem);
    procedure SetWindowMenuName(const AValue: string);
    procedure WMKeyDown(var AMessage: TWMKey); message WM_KEYDOWN;
    procedure WMSysChar(var AMessage: TWMKey); message WM_SYSCHAR;
    function  TellAccelerator(ACharacter: Word): Boolean;
    { 활성 MDI 자식이 있으면 그 폼 }
    function  KeyForm: Vcl.Base.Controls.TControl; override;
    procedure MdiChanged(ASender: TObject);
    procedure MdiMoreWindows(ASender: TObject);
    procedure SetMdiOptions(AValue: TMdiOptions);
    function  MdiBackgroundOf: TMdiBackground;
    function  GetMdiBackground: Vcl.Base.Graphics.TPicture;
    function  GetMdiBackgroundOpacity: Integer;
    function  GetMdiBackgroundSaturation: Integer;
    function  GetMdiBackgroundStyle: TMdiBackgroundStyle;
    procedure SetMdiBackground(AValue: Vcl.Base.Graphics.TPicture);
    procedure SetMdiBackgroundOpacity(AValue: Integer);
    procedure SetMdiBackgroundSaturation(AValue: Integer);
    procedure SetMdiBackgroundStyle(AValue: TMdiBackgroundStyle);
    procedure MdiBackgroundChanged(ASender: TObject);
    function  GetMdiAutoShow: Boolean;
    procedure SetMdiAutoShow(AValue: Boolean);
    function  GetActiveSCControl: TCustomControl;
    procedure HostButtonClick(Sender: TObject; AItem: TCaptionButtonItem);
    procedure SetActiveSCControl(AValue: TCustomControl);
    procedure SetCaptionButtons(AValue: TCaptionButtonItems);
    procedure SetDensity(const AValue: TDensity);
    function  GetValidator: TValidator;
    procedure SetStyleClass(const AValue: string);
    procedure SetStyleSheet(const AValue: string);
    function  ScopeStyleSheet: TStyleSheet;
    function  ScopeStyleGen: Integer;
    function  GetGroupName: string;
    function  GetLinkName: string;
    procedure SetGroupName(const AValue: string);
    procedure SetLinkName(const AValue: string);
    procedure SetZoomPercent(AValue: Integer);
    procedure SetEnterMovesFocus(AValue: Boolean);
    /// <summary>포커스가 있는 칸의 키를 이 폼이 써도 되는가 — 그 위에 열린 팝업의 것이 아니고, 디자인 중이 아니다.</summary>
    function  OwnsFocusedKeys: Boolean;
    /// <summary>칸 하나의 <c>EnterAction</c>. 안쪽 칸이 정하지 않았으면 그것을 담은 컨트롤의 것.</summary>
    function  FocusedEnterAction: TEnterAction;
    /// <summary>
    ///   <see cref="KeyEntry"/> 의 Enter 와 Esc. True 면 이 폼이 썼다 — 옮기지 못하고 머문 것도 쓴 것이라, Enter 가 저장으로
    ///   흘러가지 않는다.
    /// </summary>
    function  EntryKey(AKey: Word): Boolean;
    function  EnterFromField(AControl: Vcl.Base.Controls.TControl): Boolean;
    /// <summary>지금 누를 수 있고 포커스를 받을 수 있는 기본 단추. 이 폼에 없으면 이 폼을 담은 폼의 것, 없으면 nil.</summary>
    function  FindDefaultButton: TWinControl;
    procedure CMDialogKey(var AMsg: TCMDialogKey); message CM_DIALOGKEY;
    procedure WMEraseBkgnd(var AMessage: TWMEraseBkgnd); message WM_ERASEBKGND;
    { Color 가 바뀌었다: 콘텐츠 판이 폼의 바탕을 덮고 있으면 판이 그 색이 된다 }
    procedure CMColorChanged(var AMessage: TMessage); message CM_COLORCHANGED;
    procedure ColorContentPanel;
    procedure StyleTextChanged; override;
    /// <summary>
    ///   Alt 를 누르면 Windows 가 보내는 UI 상태 변경 — 액셀러레이터 밑줄을 켜고 끈다.
    /// </summary>
    procedure WMUpdateUIState(var AMessage: TMessage); message WM_UPDATEUISTATE;
    /// <summary>모니터가 붙거나 빠졌다 — 창이 사라진 모니터에 남지 않게 <see cref="EnsureOnScreen"/> 을 미뤄 부른다.</summary>
    procedure WMDisplayChange(var AMessage: TMessage); message WM_DISPLAYCHANGE;
    procedure WMEnsureOnScreen(var AMessage: TMessage); message WM_ENSUREONSCREEN;
  protected
    { 포커스가 옮겨졌다: 지금 칸의 키를 보이는 것(TStatusBar.ShowFieldKeys)을 다시 그린다 }
    procedure FocusedInside(ATarget: Vcl.Base.Controls.TControl); override;
    procedure WMStartUp(var AMessage: TMessage); message WM_STARTUP;
  protected
    { MDI 자식: 제 창 없이 메인 폼의 작업 영역에 뜬다 }
    function  ShowHosted: Boolean; override;
    function  HideHosted: Boolean; override;
    function  CloseHosted: Boolean; override;
    function  ShortCutForm: Vcl.Base.Forms.TForm; override;
    function  GetWindowState: TWindowState; override;
    procedure SetWindowState(AValue: TWindowState); override;
    procedure SetBorderIcons(AValue: TBorderIcons); override;
    procedure SizeAsked(var AWidth, AHeight: Single); override;
    procedure CaptionChanged; override;
    procedure FormStyleChanged(AOld: TFormStyle); override;
    /// <summary>창의 제목에 보이는 글이 바뀌었다(<see cref="DisplayTitle"/>) — 캡션을 직접 그리는 폼이 따라간다.</summary>
    procedure TitleChanged; virtual;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    /// <summary>
    ///   VCL 이 아는 포커스(<c>ActiveControl</c>)와 Win32 의 실제 키보드 포커스를 맞춘다.
    ///   <see cref="ActiveSCControl"/> 이 걸려 있으면 그것을 먼저 <c>ActiveControl</c> 로 세운다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>VCL 은 둘이 어긋나도 스스로 되돌리지 않는다.</b> 표시 도중(<c>ShowModal</c> 의
    ///   활성화)에 건 <c>SetFocus</c> 가 실패하면 <c>ActiveControl</c> 만 그 칸으로 남고
    ///   <c>GetFocus</c> 는 0 이다. 그 뒤로는 칸을 눌러도 <c>FocusControl</c> 이 「이미 활성」이라
    ///   아무것도 하지 않는다(Win32 포커스를 다시 맞추는 것은 <b>MDI 자식일 때뿐</b>이다 —
    ///   <c>Vcl.WinForms</c>). 표준 에디트는 창 클래스가 클릭 때 스스로 포커스를 잡아 가려지지만,
    ///   그 경로가 없는 SC 컨트롤은 <b>글자를 칠 수 없는 칸</b>이 된다.
    ///   주의: 창이 활성일 때만 건다 — 비활성 창에 포커스를 걸면 그 창을 활성화해 버린다.
    ///   주의: 포커스가 대상의 <b>자식</b>에 있으면 건드리지 않는다(안쪽 편집기로 넘기는 컨트롤).
    /// </remarks>
    procedure SyncKeyboardFocus;
  protected
    /// <summary>
    ///   포커스를 탭 순서의 다음(이전) 칸으로 옮긴다. <c>GetTabOrderList</c> 의 평탄 목록을 쓴다 —
    ///   표준 <c>SelectNext</c> 는 컨테이너 필터 때문에 <c>TGroupBox</c> 같은 커스텀 컨테이너의
    ///   자식(라디오·체크박스)을 건너뛴다.
    /// </summary>
    /// <param name="AForward">True 면 다음, False 면 이전.</param>
    procedure NavigateFocus(AForward: Boolean);
    function  UnusedKey(AKey: Word): Boolean; override;
    procedure ApplyDwmTheme; virtual;
    /// <summary>
    ///   DWM 창 테두리(DWMWA_BORDER_COLOR)에 쓸 기본 색. StyleClass 의 border-color 가
    ///   지정되면 그쪽이 우선합니다.
    /// </summary>
    function  DwmBorderColor: TColor; virtual;
    procedure ApplyFormTheme; virtual;
    procedure ApplyLanguage; virtual;
    procedure CaptionButtonsChanged; virtual;
    procedure CreateCommands; virtual;
    procedure CreateParams(var Params: TCreateParams); override;
    procedure CreateWnd; override;
    /// <summary>
    ///   폼이 표시된 직후 메시지 큐를 통해 호출됩니다.
    ///   하위 클래스에서 오버라이드하여 연기된 초기화를 수행합니다.
    /// </summary>
    procedure DoStartUp; virtual;
    procedure DoShow; override;
    /// <summary><see cref="OnValidate"/> 를 냅니다. 이벤트 없이 제 규칙을 두는 파생이 재정의합니다.</summary>
    procedure DoValidate(var AError: string; var AFocus: TWinControl); virtual;
    /// <summary>모달 폼이 확인·예로 닫히기 전에 <see cref="ValidateAccept"/> 를 스스로 부를지.</summary>
    /// <remarks>
    ///   기본은 <see cref="OnValidate"/> 가 걸렸을 때만이다 — 걸지 않은 기존 화면은 종전 그대로 닫힌다.
    ///   <see cref="DoValidate"/> 를 재정의한 파생은 이것도 True 로 재정의한다.
    /// </remarks>
    function  ValidatesOnAccept: Boolean; virtual;
    /// <summary>
    ///   ILinkable.LinkExecute — 수신한 링크를 등록된 명령 핸들러로 분배합니다.
    ///   오버라이드 시 inherited 를 호출하세요.
    /// </summary>
    procedure LinkExecute(const ALink: ILink); virtual;
    procedure InitializeNewForm; override;
    /// <summary>
    ///   StyleClass + 상태로 해석된 스타일을 반환합니다. 미설정 필드는 호출부가
    ///   PickColor/PickInt 등으로 기존 Theme 값으로 폴백합니다.
    /// </summary>
    function  ResolvedStyle(AState: TControlStyleState = ssNormal): TResolvedStyle;
    /// <summary>
    ///   폼 프레임 자체가 아니라 그 안의 하위 요소(부분)를 대상으로 캐스케이드를 해석합니다
    ///   (예: <c>TDialog::caption</c> — OS 네이티브 캡션바 색). 컨트롤 쪽
    ///   <c>TCustomControl.ResolvedPartStyle</c> 과 같은 개념이며, 폼은 인스턴스 수가
    ///   적어(Paint 핫패스가 아니다) 별도 캐시 없이 매 호출 해석한다.
    /// </summary>
    /// <param name="APart">부분 이름(예: 'caption').</param>
    /// <param name="AState">대상 상태.</param>
    function  ResolvedPartStyle(const APart: string; AState: TControlStyleState = ssNormal): TResolvedStyle;
    procedure ThemeChanged;
    /// <summary>캡션바 영역을 다시 그리도록 요청합니다. 기본은 no-op.</summary>
    procedure InvalidateCaptionBar; virtual;
    /// <summary>캡션바에 StyleClass 를 전파합니다. 기본은 no-op.</summary>
    procedure SetCaptionStyleClass(const AValue: string); virtual;
    /// <summary>캡션바 높이를 정한다. 캡션바를 가진 파생 폼은 그 높이도 함께 바꾼다.</summary>
    procedure SetCaptionBarHeight(AValue: Integer); virtual;

    /// <summary>
    ///   <b>코드로 화면을 짓는 자리.</b> 파생 폼이 재정의하면 프레임워크가 한 번 불러 줍니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>부르는 시점은 <c>AfterConstruction</c> 입니다</b> — 즉 <b>파생 생성자가
    ///    다 끝난 뒤</b>입니다. 생성자 안에서 부르면 파생이 아직 제 필드를 채우기 전이라
    ///    <c>nil</c> 을 들고 화면을 짓게 되고, <c>DoShow</c> 로 미루면 「만들고 → 값을
    ///    넣고 → 띄운다」 순서에서 <b>값을 넣을 컨트롤이 아직 없습니다</b>.
    ///   주의: <b>딱 한 번만</b> 불립니다. 손으로 또 부를 필요가 없습니다 — 두 번 부르면
    ///    컨트롤이 겹쳐 쌓입니다.
    ///   주의: 기본 구현은 <b>아무 일도 하지 않습니다</b>. 재정의하지 않은 폼에는 이 장치가
    ///    없는 것과 같습니다.
    ///   주의: 이름을 <c>BuildUI</c> 로 하지 않은 까닭: 저장소에 그 이름을 쓰는 폼이 이미
    ///    100개가 넘어, 가상으로 만들면 전부가 <b>가림 경고</b>를 냅니다. 옮기고 싶은
    ///    폼만 이 이름으로 바꾸면 됩니다.
    /// </remarks>
    procedure CreateControls; virtual;
    procedure FormBuilt; override;
  public
    /// <summary>
    ///   이 폼(과 이 폼 안에 앉힌 폼)의 칸을 채우는 동안 앱이 뜻을 정한 키 — 코드 도움, 앞줄 복사 같은 것.
    ///   모든 폼에 두루 쓰는 것은 <c>Application.FieldKeys</c> 에 둔다.
    /// </summary>
    property FieldKeys: TFieldKeys read GetFieldKeys;
    /// <summary>지금 <see cref="KeyEntry"/> 가 켜져 있는가 — 앱이나 바깥 폼을 따르는 것까지.</summary>
    function UsesKeyEntry: Boolean;
    /// <summary>델파이의 <c>TCustomForm.Designer</c> — 이 폼을 디자인하는 디자이너. 디자인 중이 아니면 <c>nil</c>.</summary>
    /// <remarks>
    ///   컴포넌트 코드의 <c>TCustomForm(Owner).Designer.UniqueName('Band')</c>·<c>.Modified</c> 가 그대로 된다.
    ///   주의: <b>읽기 전용이다</b> — 디자이너를 거는 쪽(IDE)은 플랫폼 클래스 <c>TDesigner</c> 를
    ///   <c>Vcl.Base.Controls.TWinControl(Form).Designer</c> 에 건다. 여기서 보이는 것은 그 디자이너의 델파이식 창구다.
    ///   주의: 폼 파일을 <b>읽는 동안</b>(<c>csLoading</c>)에는 IDE 가 아직 디자이너를 걸지 않아 <c>nil</c> 이다.
    /// </remarks>
    property Designer: IDesignerHook read GetDesignerHook;

    constructor Create(AOwner: TComponent); override;

    /// <summary>클라이언트 영역의 그림(<c>ClientWidth</c> x <c>ClientHeight</c>)을 새 비트맵으로. 부르는 쪽이 해제한다.</summary>
    /// <remarks>화면에 보이지 않거나 다른 창에 가려 있어도 된다.</remarks>
    function GetFormImage: Vcl.Graphics.TBitmap;
    /// <summary><see cref="GetFormImage"/> 를 한 쪽에 인쇄한다. 크기는 <see cref="PrintScale"/>.</summary>
    /// <remarks>
    ///   앱이 <c>Vcl.Printers</c> 를 쓰면 <c>Printer</c> 가 고른 프린터로, 아니면 기본 프린터로 간다. 델파이처럼 묻지 않고
    ///   바로 인쇄한다.
    /// </remarks>
    procedure Print;

    /// <summary>생성이 끝난 뒤 <see cref="CreateControls"/> 를 한 번 부릅니다.</summary>
    procedure AfterConstruction; override;
    /// <summary>DFM 없이 폼을 생성하고 현재 DPI 에 맞춘 뒤 폼 전용 명령 매니저를 준비한다.</summary>
    constructor CreateNew(AOwner: TComponent; Dummy: Integer = 0); override;
    destructor Destroy; override;

    /// <summary>그 캡션 단추 아래에 팝업을 띄울 <b>화면 좌표</b>를 구한다.</summary>
    /// <param name="AItem">자리를 물을 단추.</param>
    /// <param name="APos">구한 화면 좌표. 실패하면 <c>(0, 0)</c>.</param>
    /// <returns>자리를 구했으면 <c>True</c>. 캡션 단추를 그리지 않는 폼이면 <c>False</c>.</returns>
    /// <remarks>
    ///   주의: <b>실패를 좌표로 말하지 않는다.</b> <c>(-1, -1)</c> 을 돌려주고 부르는
    ///   쪽이 <c>X &lt; 0</c> 으로 거르면, <b>주 모니터 왼쪽에 놓인 두 번째 모니터에서는
    ///   화면 X 가 음수</b>라 멀쩡한 자리가 「자리 없음」으로 걸려 <b>팝업이 아예 열리지
    ///   않는다</b>. 위쪽에 둔 모니터의 음수 Y 도 같은 함정이다.
    ///   주의: <b>public 이다</b> — 캡션 항목에 메뉴 대신 <b>자기 팝업</b>을 띄우는 쪽
    ///   (예: <c>Vcl.ShellLogin.Caption</c> 의 아바타 카드 팝업)도 폼이 메뉴를 띄우는 <b>바로 그
    ///   자리</b>를 써야 둘이 어긋나지 않는다.
    /// </remarks>
    function  TryCaptionButtonScreenPos(AItem: TCaptionButtonItem; out APos: TPoint): Boolean; virtual;

    /// <summary>자식 컨트롤을 만들어 이 폼에 얹는다.</summary>
    /// <param name="AName">
    ///   컨트롤 이름. <b>UIA AutomationId 로 쓰여</b> 자동화·접근성이 이 컨트롤을 지목할 수
    ///   있게 된다. 빈 문자열이면 무명으로 둔다.
    /// </param>
    /// <param name="AText">표시할 글자. 빈 문자열이면 건드리지 않는다.</param>
    /// <param name="AX">왼쪽. <b>96DPI 기준 논리값</b>.</param>
    /// <param name="AY">위. 96DPI 기준 논리값.</param>
    /// <param name="AW">폭. 96DPI 기준 논리값.</param>
    /// <param name="AH">높이. 96DPI 기준 논리값.</param>
    /// <returns>만들어진 컨트롤.</returns>
    /// <exception cref="Vcl.Controls.EControlError">
    ///   <c>AText</c> 를 넘겼는데 그 컨트롤이 글자를 받지 않는 경우.
    /// </exception>
    /// <remarks>
    ///   주의: <b>이 메서드가 삼키는 것 셋</b> — 생성, <c>Parent</c> 를 <c>SetBounds</c> 보다
    ///   <b>먼저</b> 거는 순서, 그리고 <see cref="Sc"/> 스케일. 아래 <c>Sc</c> 의 설명이
    ///   그 순서가 왜 중요한지를 적고 있다.
    ///   <code>
    ///   FEdit := AddControl&lt;TEdit&gt;('edtSearch', '', 8, 40, 300, 24);
    ///   </code>
    /// </remarks>
    function AddControl<T: TControl>(const AName, AText: string;
      AX, AY, AW, AH: Integer): T; overload;

    /// <summary>자식 컨트롤을 만들어 정렬 방식으로 얹는다.</summary>
    /// <param name="AName">컨트롤 이름(UIA AutomationId). 빈 문자열이면 무명.</param>
    /// <param name="AText">표시할 글자. 빈 문자열이면 건드리지 않는다.</param>
    /// <param name="AAlign">정렬 방식.</param>
    /// <returns>만들어진 컨트롤.</returns>
    function AddControl<T: TControl>(const AName, AText: string;
      AAlign: TAlign): T; overload;

    /// <summary>96DPI 기준 논리값을 이 폼의 현재 배율로 올린다.</summary>
    /// <remarks>
    ///   주의: <b>코드로 자식을 배치할 때 반드시 거친다.</b> <c>TControl.SetParent</c> 는
    ///   <c>ScaleForPPI(GetParentCurrentDpi)</c> 를 불러 <c>FCurrentPPI</c> 를 부모 DPI 로
    ///   <b>갱신</b>한다(Vcl.WinControls.pas). 그래서 <c>Parent</c> 를 설정한 <b>뒤</b>에 준
    ///   <c>SetBounds</c>·<c>Width</c> 값은 더 이상 스케일 대상이 아니라 <b>물리 픽셀</b>로
    ///   굳는다 — 고배율에서 그 컨트롤만 96DPI 크기로 남는다.
    ///   <para>주의: 전역 규칙 "<c>Parent</c> 를 가장 먼저"(윈도우 핸들 확보)는 그대로 옳다.
    ///   순서를 뒤집어 풀지 말고 <b>값을 이 함수로 감싼다</b>.</para>
    ///   <para>주의: <c>.dfm</c> 으로 읽는 폼은 해당 없다 — <c>csLoading</c> 중에는
    ///   <c>SetParent</c> 가 스케일을 건너뛰고, 나중에 폼이 자식까지 한꺼번에 스케일한다.</para>
    /// </remarks>
    /// <param name="AValue">96DPI 기준 논리값.</param>
    /// <returns>현재 DPI 의 픽셀 값.</returns>
    function  Sc(AValue: Integer): Integer; overload;
    /// <summary>96DPI 기준 논리값을 이 폼의 현재 배율로 올린다(실수 — 선 두께·반경용).</summary>
    /// <remarks>주의: <see cref="Sc"/> 의 정수판과 같은 규칙이다. 컨트롤 쪽
    ///   (<c>TCustomControl.Sc</c>)과 짝을 맞춰 두 가지를 모두 둔다.</remarks>
    /// <param name="AValue">96DPI 기준 논리값.</param>
    /// <returns>현재 DPI 의 픽셀 값.</returns>
    function  Sc(AValue: Single): Single; overload;
    /// <summary>IDensityScope — 이 폼이 지정한 밀도.</summary>
    function  ScopeDensity: TDensity;

    /// <summary>
    ///   폼에 포커스를 준다. <b>포커스를 받을 수 없는 상태(숨김·비활성)면 조용히 넘어간다</b> —
    ///   VCL 과 달리 <c>EInvalidOperation</c> 을 던지지 않는다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>파생 폼에서 이 방어를 다시 만들지 않는다.</b> 여기서 이미 하고, 디자이너 폼
    ///   (<c>Visible</c> 이 False 여도 핸들이 있는 상태)까지 갈라 보므로 손으로 적은
    ///   가드보다 정확하다. 다시 적으면 조상이 고쳐져도 그 폼만 옛 판정을 쓴다.
    /// </remarks>
    procedure SetFocus; override;

    { ---- MDI (델파이의 이름 그대로) ---- }
    /// <summary>MDI 자식이면 메인 폼의 활성 자식인지, 아니면 제 창이 활성 창인지.</summary>
    function  Active: Boolean; override;
    /// <summary>닫아도 되는지 묻는다. MDI 메인 폼은 자식마다 먼저 묻는다 — 하나라도 거절하면 닫지 않는다.</summary>
    function  CloseQuery: Boolean; override;
    /// <summary>MDI 자식이면 틀이 그 크기에 맞춘다(폼의 크기는 틀 안쪽의 크기다). 자리는 틀의 것이다.</summary>
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Single); overload; override;
    /// <summary>자리와 크기를 한 번에 정한다. MDI 자식이면 자리는 틀의 자리, 크기는 폼 안쪽의 크기다.</summary>
    procedure SetBounds(ALeft, ATop, AWidth, AHeight: Integer); reintroduce; overload;
    /// <summary>MDI 자식의 Left·Top 은 틀의 자리다.</summary>
    function  PlaceControl: Vcl.Base.Controls.TControl; override;
    /// <summary>자식 창을 계단식으로 늘어놓는다.</summary>
    procedure Cascade;
    /// <summary>자식 창을 겹치지 않게 나누어 놓는다 — 방향은 <see cref="TileMode"/>.</summary>
    procedure Tile;
    /// <summary>최소화한 자식 창을 아래 가장자리에 가지런히 놓는다.</summary>
    procedure ArrangeIcons;
    /// <summary>다음 자식 창을 활성으로 만든다(Ctrl+F6).</summary>
    procedure Next;
    /// <summary>이전 자식 창을 활성으로 만든다(Ctrl+Shift+F6).</summary>
    procedure Previous;
    /// <summary>활성 자식 창. 없으면 nil.</summary>
    property ActiveMDIChild: TCustomForm read GetActiveMDIChild;
    /// <summary>열려 있는 자식 창의 수.</summary>
    property MDIChildCount: Integer read GetMDIChildCount;
    /// <summary>열려 있는 자식 창. [0] 이 활성 창이고 그 뒤로 겹친 순서다.</summary>
    property MDIChildren[AIndex: Integer]: TCustomForm read GetMDIChildren;
    /// <summary><see cref="Tile"/> 의 방향. tbHorizontal 은 위아래로, tbVertical 은 옆으로 나란히.</summary>
    property TileMode: TTileMode read FTileMode write FTileMode default tbHorizontal;
    /// <summary>이 메뉴 항목 아래에 열린 자식 창의 목록이 붙는다(활성 창에 체크).</summary>
    property WindowMenu: TMenuItem read GetWindowMenu write SetWindowMenu;
    /// <summary>
    ///   창의 제목에 보이는 글. MDI 메인 폼에서 자식 창을 최대화하면 Windows 처럼 「제목 - [자식 제목]」이다.
    ///   <c>Caption</c> 자체는 바뀌지 않는다.
    /// </summary>
    function DisplayTitle: string;
    /// <summary>MDI 메인 폼의 작업 영역. 메인 폼이 아니면 nil.</summary>
    property MdiClient: TMdiClient read GetMdiClient;
    /// <summary>
    ///   MDI 메인 폼에서 자식 창이 놓이는 영역 — <b>폼 클라이언트 좌표</b>, 폼의 <c>ClientWidth</c>·<c>Left</c> 와 같은
    ///   단위(96DPI 논리 px). MDI 메인 폼이 아니면 빈 사각형이다.
    /// </summary>
    /// <remarks>
    ///   스크롤 막대가 나와 있으면 그것까지 든 영역 전체다. 자식 창의 <c>Left</c>·<c>Top</c> 은 이 영역의 왼쪽 위가 0 이다.
    ///   작업 영역은 제 창 핸들이 없다 — 델파이의 <c>GetWindowRect(ClientHandle, R)</c> 자리에
    ///   <see cref="MDIAreaScreenRect"/> 를 쓴다. 다시 그리게 하려면 <c>MdiClient.Invalidate</c>.
    /// </remarks>
    property MDIAreaRect: TRect read GetMDIAreaRect;
    /// <summary><see cref="MDIAreaRect"/> 를 <b>화면 좌표</b>(모니터의 실제 화소)로. <c>GetWindowRect</c> 와 같은 단위다.</summary>
    property MDIAreaScreenRect: TRect read GetMDIAreaScreenRect;
    /// <summary>
    ///   폼이 놓인 모니터(델파이의 것). 창이 두 모니터에 걸치면 더 많이 놓인 쪽이고, 최소화한 창은 최소화하기 전 자리의
    ///   모니터다. <c>nil</c> 이 되지 않는다.
    /// </summary>
    /// <remarks>
    ///   제 창이 없는 폼(MDI 자식, 다른 폼 안에 띄운 폼)은 화면에서 제가 놓인 자리로 정한다. 아직 창을 만들지 않은 폼은
    ///   <c>Left</c>·<c>Top</c> 을 정했으면 그 자리, 아니면 메인 폼의 모니터, 그것도 없으면 주 모니터다. 묻는 것만으로
    ///   창을 만들지 않는다. 받은 객체는 <c>Screen</c> 의 것이니 해제하지 않는다.
    /// </remarks>
    property Monitor: TMonitor read GetMonitor;
    /// <summary><paramref name="AControl"/>(안쪽 어디에 있든)이 보이게 꼭 필요한 만큼만 굴린다. <c>AutoScroll</c> 이 꺼져 있으면
    ///   아무 일도 하지 않는다.</summary>
    procedure ScrollInView(AControl: Vcl.Base.Controls.TControl);
    /// <summary>MDI 자식 폼을 두른 틀. 자식으로 떠 있지 않으면 nil.</summary>
    property MdiFrame: TMdiChildFrame read FMdiFrame;

    /// <summary>
    ///   밀도를 3단 해석해 지정된 것이 있으면 자식 컨트롤을 갱신한다.
    ///   지정이 없으면 아무것도 하지 않는다.
    /// </summary>
    procedure UpdateDensity;

    /// <summary>
    ///   <b>앱 레벨 확대/축소</b>(%). 100 이 기본이며 폼과 그 안의 모든 컨트롤이 함께 커지거나
    ///   작아진다(리뷰 43).
    /// </summary>
    /// <remarks>
    ///   VCL <c>ScaleBy</c> 를 써서 폼 전체에 <c>ChangeScale</c> 을 전파한다.
    ///   주의: SC 컨트롤은 이미 High-DPI 를 위해 <c>ChangeScale(M, D, isDpiChange)</c> 에서 내부
    ///   픽셀 필드를 <c>MulDiv(F, M, D)</c> 로 재계산하고 있고 <c>isDpiChange</c> 를 보지 않는다 —
    ///   그래서 DPI 변경이든 줌이든 <b>같은 경로로 정확히 스케일된다</b>. 앱 줌을 위해 컨트롤을
    ///   따로 고칠 필요가 없다는 뜻이다.
    ///   <para>범위는 25~400 으로 제한한다. 폼 크기도 함께 변하므로 화면 밖으로 나가지 않도록
    ///   호출자가 위치를 조정해야 할 수 있다.</para>
    /// </remarks>
    property ZoomPercent: Integer read FZoomPercent write SetZoomPercent default 100;

    /// <summary>
    ///   파일에서 폼-로컬 스타일시트를 로드합니다. 파일이 없으면 무시합니다.
    ///   로드 시 폼과 자식 컨트롤이 다시 그려집니다.
    /// </summary>
    /// <param name="APath">CSS-like 스타일시트 파일 경로.</param>
    procedure LoadStyleSheet(const APath: string);

    /// <summary>
    ///   ContentPanel의 레이아웃 재배치를 일시 정지합니다.
    ///   복수의 Visible/크기 변경을 한 번의 Realign으로 처리하여 깜빡임을 줄입니다.
    ///   중첩 호출 가능.
    /// </summary>
    procedure BeginUpdate;
    /// <summary>
    ///   레이아웃 재배치를 재개합니다.
    /// </summary>
    procedure EndUpdate;
    /// <summary>앱의 라이트·다크 테마를 전환하고 적용된 테마를 <c>app.theme</c> 설정에 기록한다.</summary>
    procedure ToggleTheme;

    /// <summary>
    ///   IUIAAutomationId 구현 — UIA 프로바이더가 AutomationId 속성 값으로 조회한다.
    ///   빈 문자열을 반환하면 프로바이더가 컴포넌트 <c>Name</c> 으로 폴백한다.
    /// </summary>
    /// <returns><see cref="AutomationId"/> 프로퍼티 값(미지정이면 빈 문자열).</returns>
    function UIAAutomationId: string;

    /// <summary>
    ///   창 위치/크기를 설정의 <c>PositionKey</c> 섹션에서 불러옵니다.
    ///   <c>PositionKey</c> 가 빈 문자열이면 아무 동작 없음 — 호출측이 opt-in.
    /// </summary>
    /// <remarks>
    ///   주의: <b>저장은 자동이지만 불러오기는 아니다.</b> 닫힐 때는 이 클래스가 알아서
    ///   <see cref="SaveWindowPosition"/> 을 부르는데, 복원은 <b>앱이 직접</b> 이것을
    ///   불러야 한다. 키만 세워 두면 <b>저장만 되고 복원은 안 되는</b> 상태가 되며,
    ///   그 사실이 화면에 드러나지 않는다.
    /// </remarks>
    procedure LoadWindowPosition;
    /// <summary>
    ///   창 위치/크기를 설정의 <c>PositionKey</c> 섹션에 저장합니다.
    /// </summary>
    procedure SaveWindowPosition;
    /// <summary>
    ///   창의 캡션이 어느 모니터 작업 영역에도 보이지 않으면 가장 가까운 모니터 안으로 데려온다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>노트북에서 외부 모니터를 뺐을 때</b> 그 모니터에 있던 창이 화면 밖에 남는 일을 막는다.
    ///   <c>WM_DISPLAYCHANGE</c> 때 저절로 불린다. 최대화·최소화 상태면 <b>복원했을 때의 자리</b>를 고친다.
    ///   <para>주의: 남의 창에 박힌 폼(<c>Parent</c> 있음)과 보이지 않는 창은 건드리지 않는다.</para>
    /// </remarks>
    procedure EnsureOnScreen;
    /// <summary>
    ///   폼의 모든 입력 컨트롤을 탭 순서로 검증합니다. 규칙은 컨트롤에 선언해 둡니다
    ///   (<c>Required</c>·<c>MinLength</c>·<c>Pattern</c>·<c>OnValidate</c>).
    /// </summary>
    /// <remarks>
    ///   저장 단추의 검증이 한 줄이 됩니다. 실패한 칸 전부에 오류 테두리를 세우고, 첫 칸을
    ///   드러내(숨은 탭 펼치기·스크롤) 포커스와 말풍선을 줍니다. 문구의 항목 이름은 그 칸을
    ///   <c>FocusControl</c> 로 가리키는 <c>TLabel</c> 의 캡션에서 가져옵니다.
    ///   <para><see cref="Validator"/> 에 미리 <c>Add</c> 한 앱 규칙(칸 둘을 견주는 것 등)은 선언 규칙
    ///   뒤에 함께 평가됩니다. 페이지 하나만 보려면 <c>ValidateInputsIn(패널, Validator)</c>.</para>
    ///   <code>
    ///   procedure TfrmEdit.SaveClick(Sender: TObject);
    ///   begin
    ///     if not ValidateInputs then
    ///     begin
    ///       Exit;
    ///     end;
    ///     ...
    ///   </code>
    /// </remarks>
    /// <returns>전부 통과면 True.</returns>
    function  ValidateInputs: Boolean;
    /// <summary>
    ///   치던 칸을 확정하고, 읽지 못한 입력(정수 칸의 1234.5)이 남은 칸이 없는지 봅니다. 저장하기 전의 한 줄입니다.
    /// </summary>
    /// <remarks>
    ///   기본 단추와 확인·예 단추는 스스로 이것을 봅니다(<see cref="AllowsUnreadInput"/>). 도구 막대·메뉴·보통 단추의
    ///   저장에서 부릅니다. 필수와 규칙은 보지 않습니다 — 그것까지는 <see cref="ValidateInputs"/> 입니다.
    ///   패널 하나만 보려면 <c>Vcl.Validator.FinishInputsIn(패널)</c>, MDI 는 자식 폼의 것을 부릅니다.
    /// </remarks>
    /// <returns>저장해도 되면 True. False 면 그 칸에 포커스와 까닭이 가 있습니다.</returns>
    function  FinishInputs: Boolean;
    /// <summary>
    ///   받아들이기 전의 검증 전부 — <see cref="ValidateInputs"/>(칸에 선언한 규칙) 다음에
    ///   <see cref="OnValidate"/>(화면 전체의 규칙)를 묻습니다.
    /// </summary>
    /// <returns>닫아도 되면 True. False 면 까닭을 이미 보여 주고 그 칸에 포커스를 둔 뒤입니다.</returns>
    /// <remarks>
    ///   모달로 뜬 폼은 <b>확인·예로 닫히기 직전에 스스로</b> 이것을 부릅니다(<see cref="ValidatesOnAccept"/>) —
    ///   단추마다 처리기를 달 필요가 없습니다. 닫지 않고 저장만 하는 단추(적용)에서는 직접 부릅니다.
    /// </remarks>
    function  ValidateAccept: Boolean; virtual;
    /// <summary>모달 폼이 끝나기 전에 한 번 묻는 자리 — 확인·예면 <see cref="ValidateAccept"/> 가 먼저입니다.</summary>
    function  ModalCloseQuery: Boolean; override;

    /// <summary>
    ///   <c>IVoiceTarget</c> — 이 화면을 소리로 설명할 글.
    /// </summary>
    /// <returns>캡션과 채울 수 있는 칸들을 이어 붙인 글.</returns>
    /// <remarks>
    ///   기본 구현은 <b>캡션 + <c>AgentField</c> 가 지정된 칸의 이름과 값</b>이다 —
    ///   대부분의 입력 화면은 이것으로 뜻이 통한다.
    ///   주의: <b>읽어도 뜻이 안 통하는 화면은 재정의한다.</b> 표·도표처럼 순서와 묶음이 중요한
    ///   화면을 칸 나열로 읽으면 <b>소리로는 아무것도 전해지지 않는다</b>.
    /// </remarks>
    function  VoiceDescribe: string; virtual;

    /// <summary>
    ///   <c>IVoiceTarget</c> — 받아쓴 글을 이 화면에 반영합니다.
    /// </summary>
    /// <param name="AText">음성에서 온 글.</param>
    /// <returns>반영했으면 True.</returns>
    /// <remarks>
    ///   기본 구현은 이 폼에 얹힌 <b>음성 처리기</b>(<c>IVoiceTarget</c> 를 구현한 자식
    ///   컴포넌트, 예: <c>TFormAgent</c>)를 찾아 넘긴다. 없으면 <c>False</c> 다.
    ///   <para>주의: <b>여기서 <c>TFormAgent</c> 를 직접 부르지 않는다.</b> 그것은 <c>FBAgent</c>
    ///   패키지에 있고 이 유닛은 <c>FBControls</c> 다 — 이름으로 알면 <b>의존이 뒤집힌다</b>
    ///   (컨트롤을 쓰는 모든 앱이 AI 를 끌고 다니게 된다). 인터페이스로만 찾는다.</para>
    /// </remarks>
    function  VoiceApply(const AText: string): Boolean; virtual;

    /// <summary>
    ///   링크 명령 핸들러를 등록합니다. 다른 폼/데이터모듈이
    ///   TLinkManager.Send(LinkName, ACommand, ...) 로 이 폼을 호출할 수 있습니다.
    /// </summary>
    procedure AddCommand(const ACommand: string; const AProc: TLinkProc);
    /// <summary>
    ///   Request 파라미터를 채운 뒤 모달로 표시합니다. 닫힌 후 Response 를 읽으세요.
    /// </summary>
    function ShowModalWithParams(const ARequest: System.Value.IValue): Integer;

    /// <summary>
    ///   폼 캡션바 커스텀 버튼 컬렉션. BuildFramelessUI 이후 캡션바에 자동 주입됩니다.
    /// </summary>
    property CaptionButtons: TCaptionButtonItems read FCaptionButtons write SetCaptionButtons;
    /// <summary>
    ///   caSettings 팝업의 테마 목록에 낼 이름. 비워 두면(기본) 등록된 테마를 전부 냅니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>테마를 몇 개 낼지는 제품이 정할 일이다.</b> 내장은 <c>Light</c>·<c>Dark</c> 뿐이지만
    ///   앱이나 확장이 등록한 테마도 함께 나온다 — 보여 줄 것만 고른다.
    ///   <para>차례는 준 대로 따르고, 등록되지 않은 이름은 건너뛴다. 주의: 모두 걸러져 하나도
    ///   안 남으면 <b>전부를 낸다</b> — 오타 하나로 「고를 것이 없는 목록」이 되는 편이
    ///   거르지 않은 것보다 나쁘다.</para>
    /// </remarks>
    /// <example>
    ///   <code>CaptionThemeNames := ['Light', 'Dark'];</code>
    /// </example>
    property CaptionThemeNames: TArray<string> read FCaptionThemeNames write FCaptionThemeNames;
    /// <summary>폼 명령 매니저. CreateCommands 에서 명령을 등록합니다.</summary>
    /// <remarks>
    ///   두 생성 경로(<c>Create</c>·<c>CreateNew</c>) 모두 만든다. 주의: 한쪽에서만 만들면 코드로 지은
    ///   (<c>CreateNew</c>) 폼에서는 <b>nil</b> 이 되어, 그 폼에 명령을 붙이는 쪽이 AV 로 죽는다.
    /// </remarks>
    property Commands: TCommandManager read FCommands;

    { ICommandScope — 이 폼의 명령 스코프를 노출한다. TCommandAction 이 Owner 사슬을
      거슬러 올라가며 이것을 찾아 <b>폼별 명령을 전역보다 먼저</b> 해석한다. }
    /// <summary>명령 액션이 전역 명령보다 이 폼의 명령을 먼저 찾도록 폼 전용 명령 매니저를 반환한다.</summary>
    function CommandScope: TCommandManager;
    /// <summary>커스텀 캡션바의 높이. 창을 끌 수 있는 영역도 이 높이를 따른다.</summary>
    /// <remarks>캡션바가 이미 있으면 그 높이도 함께 바뀐다. 창의 크기는 그대로라 콘텐츠 영역이 그만큼 줄거나 는다.</remarks>
    property CaptionBarHeight: Integer read FCaptionBarHeight write SetCaptionBarHeight;
    /// <summary>폼의 본문 영역을 채우는 패널. 본문 패널을 따로 만들지 않는 폼에서는 <c>nil</c>.</summary>
    property ContentPanel: TPanel read FPanelMain;
    /// <summary>처리 오류 코드(0=정상).</summary>
    property ErrorCode: Integer read FErrorCode write FErrorCode;
    /// <summary>처리 오류 메시지.</summary>
    property ErrorMessage: string read FErrorMessage write FErrorMessage;
    /// <summary>
    ///   대상 식별 이름. 비워 두면(기본) 클래스명에서 <c>T</c> 접두어를 뗀 것을 씁니다.
    /// </summary>
    /// <remarks>
    ///   주의: 같은 폼을 <b>여러 벌</b> 띄우면 기본 이름이 겹치는데, 레지스트리가 이름 하나에
    ///   여럿을 담으므로 <b>브로드캐스트는 전부에게 갑니다</b>. 다만
    ///   <c>TLinkManager.Send</c> 로 <b>특정 창 하나</b>를 지목하려면 이름이 인스턴스마다
    ///   달라야 하므로, 그때 이 값을 창마다 다르게 줍니다(<c>'QuickOrder#2'</c> 같은).
    ///   <para>바꾸면 <b>등록이 갱신됩니다</b> — 옛 이름에서 빠지고 새 이름으로 다시 듭니다.</para>
    /// </remarks>
    property LinkName: string read GetLinkName write SetLinkName;
    /// <summary>
    ///   windows.json 내 섹션 키. 빈 문자열이면 저장/로드 안 함 (opt-in).
    /// </summary>
    property PositionKey: string read FPositionKey write FPositionKey;
    /// <summary>이 폼의 요청 파라미터 백(ShowModalWithParams 로 채워짐).</summary>
    property Request: System.Value.IValue read FRequest;
    /// <summary>이 폼의 응답 파라미터 백.</summary>
    property Response: System.Value.IValue read FResponse;
    /// <summary>폼 입력 검증기. 최초 접근 시 생성되며 폼과 함께 해제됩니다.</summary>
    property Validator: TValidator read GetValidator;

    /// <summary>
    ///   캡션 커스텀 버튼 클릭 동작을 처리합니다. Action 값에 따라
    ///   caCustom(OnClick)/caDropdown(팝업)/caSettings(OnCaptionSettings)/caStayOnTop(토글)을 분기합니다.
    /// </summary>
    /// <param name="AItem">클릭된 버튼 항목. nil 이면 아무 동작도 하지 않습니다.</param>
    procedure DispatchCaptionButton(AItem: TCaptionButtonItem);

    /// <summary>키보드 포커스를 받을 SC 컨트롤. 창이 뜨기 전에 지정해도 된다.</summary>
    /// <remarks>
    ///   주의: <b><c>ActiveControl</c> 대신 이것을 쓴다.</b> <c>ActiveControl</c> 은 VCL 의 기록만
    ///   바꾸고, 창이 아직 안 떴으면 <c>SetFocus</c> 가 실패해도 그 사실을 남기지 않는다 — 그러면
    ///   칸은 「활성」인데 글자가 들어가지 않는다(<see cref="SyncKeyboardFocus"/> 참고).
    ///   이 프로퍼티는 창이 떠 있으면 <b>즉시</b>, 아니면 <b>뜬 직후</b>(<c>WM_STARTUP</c>)
    ///   Win32 포커스까지 실제로 건다.
    ///   <para>주의: <c>CreateControls</c> 에서 그대로 지정하면 된다. 읽으면 아직 걸지 못한 대상,
    ///   걸었으면 지금 활성인 SC 컨트롤(아니면 <c>nil</c>)을 돌려준다.</para>
    ///   <code>
    ///   FEdtName := AddControl&lt;TEdit&gt;('edtName', '', 8, 8, 200, 24);
    ///   ActiveSCControl := FEdtName;
    ///   </code>
    /// </remarks>
    property ActiveSCControl: TCustomControl read GetActiveSCControl write SetActiveSCControl;

    /// <summary>caSettings 팝업의 언어 행에서 체크 표시할 코드. 비면 지금 적용된 언어.</summary>
    /// <remarks>
    ///   주의: 다시 시작해야 반영하는 앱은 <b>설정에 저장된</b> 언어(아직 다시 시작하지 않은 것 포함)를 준다.
    /// </remarks>
    property CaptionLanguage: string read FCaptionLanguage write FCaptionLanguage;
    /// <summary>caSettings 팝업에서 언어를 골랐다 — 걸면 그 자리에서 바꾸지 않고 고른 코드를 넘긴다.</summary>
    /// <remarks>
    ///   주의: 걸지 않으면 종전대로 곧바로 <c>ChangeLanguage</c> 한다. 언어를 다시 시작해야 반영하는 앱은 여기서
    ///   설정에 저장하고 다시 시작을 묻는다. 팝업이 닫힌 <b>뒤</b>에 불린다(확인 창을 띄워도 된다).
    /// </remarks>
    property OnCaptionLanguage: TProc<string> read FOnCaptionLanguage write FOnCaptionLanguage;
    /// <summary>caSettings 동작 버튼 클릭 시 발화됩니다.</summary>
    property OnCaptionSettings: TNotifyEvent read FOnCaptionSettings write FOnCaptionSettings;
  published
    /// <summary>
    ///   폼보다 내용이 크면 폼이 스스로 스크롤합니다. 기본 False(델파이와 같다).
    /// </summary>
    /// <remarks>
    ///   <para>캡션바, 메뉴 막대, 리본, 상태 표시줄, 대화상자의 단추 줄은 제자리에 있고 그 사이의 내용만 굴러간다(컨트롤의
    ///   <c>KeepsPlace</c>). 그것들은 다른 정렬 컨트롤보다 먼저 가장자리에 놓인다. 다른 막대도 제자리에 두려면
    ///   <c>KeepsPlace := True</c> 를 준다.</para>
    ///   <para>정렬한 컨트롤은 막대의 안쪽에 맞춰지고 내용과 함께 움직인다. 오른쪽·아래에 앵커를 건 것은 폼의 크기와
    ///   막대를 따라가며, 그래도 밖에 있을 때만 범위에 든다. 글쇠나 코드로 포커스가 가려진 칸에 가면 따라가 보이고,
    ///   마우스로 누른 칸은 그 자리에 둔다.</para>
    ///   <para>MDI 메인 폼과 디자이너에서는 굴리지 않는다.</para>
    /// </remarks>
    property AutoScroll default False;
    /// <summary>
    ///   델파이 이름의 폼 스크롤 막대. <c>AutoScroll</c> 일 때 폼을 굴리고, 꺼져 있으면 값만 간직한다.
    /// </summary>
    /// <remarks>
    ///   <c>Position</c> 은 지금 위치, <c>Range</c> 는 내용의 최소 크기, <c>Margin</c> 은 내용 끝의 여백이고, <c>Visible</c> 을 끄면
    ///   그 방향의 막대가 없다(코드로는 굴러간다).
    /// </remarks>
    property HorzScrollBar: TControlScrollBar read GetHorzScrollBar write SetHorzScrollBar;
    property VertScrollBar: TControlScrollBar read GetVertScrollBar write SetVertScrollBar;
    /// <summary>
    ///   폼이 <b>확인·예로 닫히기 직전</b>에 불립니다. <c>AError</c> 를 채우면 닫히지 않고, 그 글을 <c>AFocus</c> 칸의
    ///   말풍선으로(칸이 없으면 경고 상자로) 보여 준 뒤 그 칸에 포커스를 둡니다.
    /// </summary>
    /// <remarks>
    ///   칸 하나의 규칙(<c>Required</c>·<c>Rule</c>·칸의 <c>OnValidate</c>)이 먼저 평가되고, 모두 통과했을 때만
    ///   불립니다 — 여기에는 칸 둘을 견주거나 저장을 시도해 보는 것처럼 <b>화면 전체</b>의 규칙을 둡니다.
    ///   <para>주의: 걸어 두면 <see cref="TDialogFooter"/> 의 확인 단추, 기본 단추의 Enter, 코드의
    ///   <c>ModalResult := mrOk</c> 가 <b>모두</b> 이 검증을 지난다. 취소·닫기(X)·Esc 는 묻지 않는다.</para>
    ///   <para>주의: 모달이 아닌 창은 닫히는 것이 「받아들임」이 아니므로 묻지 않는다 —
    ///   <see cref="ValidateAccept"/> 를 저장 단추에서 직접 부른다.</para>
    /// </remarks>
    property OnValidate: TFormValidateEvent read FOnValidate write FOnValidate;
    /// <summary>
    ///   <see cref="WindowMenu"/> 를 폼 파일에서 이름으로 가리킨다 — 메뉴 항목은 컴포넌트가 아니라서 폼 파일이
    ///   참조로 적지 못한다. 이 폼의 메뉴 막대들에서 그 <c>Name</c> 의 항목을 찾는다.
    /// </summary>
    property WindowMenuName: string read FWindowMenuName write SetWindowMenuName;
    /// <summary>MDI 메인 폼: Windows 의 MDI 와 달리 할 것들. 기본은 <c>[mdoIconsFollowResize]</c>.</summary>
    property MDIOptions: TMdiOptions read FMdiOptions write SetMdiOptions default [mdoIconsFollowResize];
    /// <summary>
    ///   MDI 메인 폼: 작업 영역의 배경 그림. 그림이 덮지 않는 곳과 투명한 곳에는 원래 배경색이 보인다.
    ///   MDI 메인 폼이 아니면 아무 일도 하지 않는다.
    /// </summary>
    property MDIBackground: Vcl.Base.Graphics.TPicture read GetMdiBackground write SetMdiBackground;
    /// <summary>MDI 메인 폼: 배경 그림을 되풀이할지, 늘릴지, 제 크기로 가운데에 둘지.</summary>
    property MDIBackgroundStyle: TMdiBackgroundStyle read GetMdiBackgroundStyle write SetMdiBackgroundStyle default mdbTile;
    /// <summary>
    ///   MDI 메인 폼: 배경 그림의 채도, 퍼센트. 0 은 회색조, 100 은 원래 색이다. 0~100 밖의 값은 <c>ERangeError</c>.
    /// </summary>
    property MDIBackgroundSaturation: Integer read GetMdiBackgroundSaturation write SetMdiBackgroundSaturation default 100;
    /// <summary>
    ///   MDI 메인 폼: 배경 그림의 불투명도, 퍼센트. 작을수록 배경색과 섞여 연해지고 0 이면 보이지 않는다.
    ///   0~100 밖의 값은 <c>ERangeError</c>.
    /// </summary>
    property MDIBackgroundOpacity: Integer read GetMdiBackgroundOpacity write SetMdiBackgroundOpacity default 100;
    /// <summary>
    ///   MDI 자식 폼: 만들어지면 곧 보인다(델파이). False 로 두면 — 폼 파일이나 <c>OnCreate</c> 에서 —
    ///   <c>Show</c> 를 부를 때까지 보이지 않는다: 준비가 끝난 뒤에 띄울 수 있다.
    /// </summary>
    property MDIAutoShow: Boolean read GetMdiAutoShow write SetMdiAutoShow default True;
    /// <summary>
    ///   UI 자동화(UIA)에서 이 창을 지목할 안정적 식별자. UIA AutomationId 속성으로 그대로
    ///   노출되어 <c>findWindow({ automationId: '...' })</c> 셀렉터의 대상이 된다.
    ///   <b>비워 두면 컴포넌트 <c>Name</c>(예: <c>frmLogin</c>)이 자동으로 쓰인다</b> — 따라서 대부분의
    ///   폼은 아무것도 지정하지 않아도 안정적인 셀렉터를 갖는다. 창 캡션(Name)은 문서명·상태에 따라
    ///   바뀌지만 이 값은 고정되므로, 자동화 테스트에서는 캡션 대신 이 값을 쓰는 것이 권장된다.
    ///   창의 그 밖의 속성(캡션·ControlType·Window 패턴)은 OS 기본 창 프로바이더가 그대로 제공한다.
    /// </summary>
    property AutomationId: string read FAutomationId write FAutomationId;
    { 델파이처럼 폼 파일에 적는다 }
    property BorderIcons;
    property KeyPreview;
    property AlphaBlend;
    property AlphaBlendValue;
    property TransparentColor;
    property TransparentColorValue;
    /// <summary>정렬된 자식의 둘레에 비워 두는 폭(DIP). 캡션을 안쪽에 그리는 폼의 캡션 막대는 가장자리에 그대로 붙는다.</summary>
    /// <remarks>
    ///   주의: 델파이는 클라이언트 영역의 바깥에 이 폭을 더한다. 여기서는 폼의 <c>Width</c>·<c>Height</c> 안에서 뺀다.
    ///   정렬하지 않은(<c>alNone</c>) 자식의 자리는 바뀌지 않는다.
    /// </remarks>
    property BorderWidth;
    /// <summary>
    ///   정렬된 자식의 둘레에 변마다 따로 비워 두는 폭(DIP). <c>BorderWidth</c> 에 더해지고, 캡션을 안쪽에 그리는 폼의 캡션
    ///   막대는 가장자리에 그대로 붙는다. 정렬하지 않은(<c>alNone</c>) 자식의 자리는 바뀌지 않는다.
    /// </summary>
    property Padding;
    /// <summary>F1 도움말에서 이 폼을 가리키는 말. 비면 폼의 이름을 쓴다.</summary>
    property HelpKeyword;
    /// <summary>열릴 모니터. 자리를 스스로 정한 폼(<c>Left</c>·<c>Top</c>, 기억한 자리)은 옮기지 않는다.</summary>
    property DefaultMonitor;
    /// <summary>
    ///   폼의 바탕. 정하면 스타일시트와 <c>Style</c> 보다 먼저고, 테마가 바뀌어도 그대로다. <c>clBtnFace</c>·
    ///   <c>clWindow</c> 같은 시스템 색은 테마의 같은 뜻의 색이다. 정하지 않은 폼은 폼 파일에 적히지 않고, 읽으면 지금 칠하는
    ///   색을 준다. <c>clDefault</c> 를 주면 정하지 않은 폼으로 돌아간다.
    /// </summary>
    /// <remarks>MDI 메인 폼의 작업 영역은 제 색이 있다 — 그 둘레만 칠한다.</remarks>
    property Color;
    /// <summary>
    ///   폼의 글꼴. 정하면 글꼴을 정하지 않은 컨트롤이 모두 이 글꼴이 된다 — 보이는 것도, <c>Font</c> 를 읽은 값도. 색은 앱의 CSS
    ///   보다 먼저고 컨트롤의 <c>Style</c> 이 그보다 먼저다. 정하지 않은 폼은 폼 파일에 적히지 않고 컨트롤은 저마다의 글꼴이다.
    /// </summary>
    /// <remarks>
    ///   캡션 막대·메뉴 막대·상태 막대·리본은 Windows 의 글꼴 그대로고, 단추는 글꼴만 받고 색은 받지 않는다. 새 폼과 같은 글꼴을
    ///   적으면 정하지 않은 것과 같다.
    /// </remarks>
    property Font stored IsFontOwn;
    /// <summary><c>ParentShowHint</c> 인 자식들이 따르는 힌트 여부.</summary>
    property ShowHint default False;
    /// <summary>The state the form is shown in. While designed it is only kept, as in Delphi.</summary>
    property WindowState;

    { 폼 자신의 델파이식 이벤트: 올리지 않으면 폼 파일이 바닥의 것(OnClose 는 TNotifyEvent, 마우스는 Single 좌표)을
      찾아 델파이 모양의 처리기를 받지 못한다 }
    property OnClose;
    /// <summary>
    ///   새 크기를 물린다: <c>Resize := False</c> 면 크기가 그대로고, <c>NewWidth</c>·<c>NewHeight</c> 를 고칠 수도 있다.
    ///   크기를 정할 때와 창의 가장자리를 끄는 동안 불린다 — 최대화·최소화할 때는 묻지 않는다.
    /// </summary>
    property OnCanResize;
    /// <summary>폼 크기의 한계를 그때그때 정한다. <c>Constraints</c> 의 값으로 시작하고 0 은 한계가 없다는 뜻이다.</summary>
    property OnConstrainedResize;
    property OnMouseDown;
    property OnMouseUp;
    property OnMouseMove;
    { KeyPreview 가 부르는 것. 바닥의 OnKeyDown 은 이름만 같고 폼이 먼저 보는 글쇠를 듣지 않는다 }
    property OnKeyDown;
    property OnKeyPress;
    property OnKeyUp;

    /// <summary>
    ///   캡션바 설정 단추 팝업에 낼 절 — 테마·언어·환경설정. 기본은 셋 다. 빼면 그 절이 팝업에 나오지 않는다.
    /// </summary>
    property CaptionSettingsSections: TCaptionSettingsSections read FCaptionSettingsSections write FCaptionSettingsSections
      default [cssThemes, cssLanguages, cssSettings];

    /// <summary>
    ///   이 폼(과 자식)의 밀도. <c>cdDefault</c> 면 부모 스코프나 전역을 따른다.
    ///   폼에 지정하면 그 안의 입력 컨트롤이 전부 따라온다.
    /// </summary>
    property Density: TDensity read FDensity write SetDensity default cdDefault;

    /// <summary>
    ///   마우스 없이 자료를 넣는 화면인가. 기본 <c>keApplication</c> 은 <c>Application.KeyEntry</c> 를 따른다(다른 폼
    ///   안에 들어 있으면 그 폼을).
    /// </summary>
    /// <remarks>
    ///   켜져 있으면
    ///   <para>Enter 는 치던 것을 확정하고 다음 칸으로 간다(Shift+Enter 는 이전 칸). 확정되지 않으면 머문다. 단추·탭·링크는
    ///   지나치고 라디오 그룹은 한 칸으로 친다. 마지막 칸에서는 기본 단추로 포커스만 가고, 한 번 더 눌러야 눌린다.
    ///   Ctrl+Enter 는 어느 칸에서나 기본 단추를 누른다.</para>
    ///   <para>위·아래 화살표는 그 키를 쓰지 않는 한 줄 칸과 체크 상자에서 바로 위·아래에 놓인 칸으로 간다.</para>
    ///   <para>Esc 는 이 칸에서 고친 것을 되돌리고, 고친 것이 없을 때 취소 단추를 누른다.</para>
    ///   <para>단축키·툴바·메뉴는 치던 칸을 확정한 뒤에 돈다(<c>Application.FinishBeforeCommands</c>).</para>
    ///   Enter·화살표·Esc 를 스스로 쓰는 칸(메모, 목록, 격자)과 열린 팝업의 것은 건드리지 않는다. 칸 하나만 달리 하려면
    ///   <see cref="TCustomControl.EnterAction"/> 을 쓴다.
    /// </remarks>
    property KeyEntry: TKeyEntry read FKeyEntry write FKeyEntry default keApplication;
    /// <summary><see cref="Print"/> 의 크기: 화면에서와 같은 크기(<c>poProportional</c>), 종이에 맞춤
    ///   (<c>poPrintToFit</c>), 픽셀 그대로(<c>poNone</c>).</summary>
    property PrintScale: TPrintScale read FPrintScale write FPrintScale default poProportional;
    /// <summary>
    ///   읽지 못한 입력(정수 칸의 1234.5)이 남아 있어도 기본 단추와 확인·예 단추를 받는가. 기본 False — 누르면 그 칸으로
    ///   돌아가 까닭을 보입니다.
    /// </summary>
    /// <remarks>앱이 단추의 <c>OnClick</c> 에서 남은 입력을 직접 다룰 때만 켭니다. 켜면 그런 칸의 값은 앞서 맞았던 것입니다.</remarks>
    property AllowsUnreadInput: Boolean read FAllowsUnreadInput write FAllowsUnreadInput default False;

    /// <summary>지금 <see cref="KeyEntry"/> 가 켜져 있는가. 대입하면 이 폼을 켜거나 끈다.</summary>
    property EnterMovesFocus: Boolean read UsesKeyEntry write SetEnterMovesFocus stored False;

    /// <summary>브로드캐스트 그룹 이름.</summary>
    property GroupName: string read GetGroupName write SetGroupName;
    /// <summary>
    ///   CSS-like 스타일 클래스명. 폼 box(배경/테두리/모서리) 와 캐션바에 적용됩니다.
    ///   캐션바로 전파되어 TCaptionBar.&lt;class&gt; 셀렉터로 캐션을 제어합니다.
    ///   빈 문자열이면 기존 Theme 기반 렌더와 동일합니다.
    /// </summary>
    property StyleClass: string read FStyleClass write SetStyleClass;
    /// <summary>
    ///   폼-로컬 CSS-like 스타일시트 텍스트. 설정 시 파싱되어 이 폼 자식 컨트롤의
    ///   Resolve 가 전역 시트 위에 캐스케이드(폼 우선)합니다. 빈 문자열이면 전역만 적용.
    /// </summary>
    property StyleSheet: string read FStyleSheetText write SetStyleSheet;
  end;

  /// <summary>frameless 메인 윈도우 베이스 — 가짜 캡션바(TCaptionBar) + 콘텐츠 패널 +
  ///   DWM frameless 확장을 제공합니다. TForm 및 그 파생(TMainForm 포함)의 공통 베이스.</summary>
  TFramelessForm = class(TCustomForm)
  private
    FCaptionBar: TCaptionBar;
    FResizeBorder: Integer;
    FWindowInactive: Boolean;

    /// <summary>크기를 바꿀 수 있는 창인가 — 그런 창만 좌·우·아래에 보이지 않는 크기 조절 테두리를 둔다(WMNCCalcSize).</summary>
    function  IsSizableFrame: Boolean;
    procedure SetupFrameless; virtual;
    procedure WMActivate(var AMessage: TWMActivate); message WM_ACTIVATE;
    procedure WMNCActivate(var AMessage: TWMNCActivate); message WM_NCACTIVATE;
    procedure WMNCCalcSize(var AMessage: TWMNCCalcSize); message WM_NCCALCSIZE;
  protected
    procedure CaptionChanged; override;
    /// <summary>
    ///   창 테두리 색 — Windows 처럼 입력을 받는 창과 아닌 창이 다르다. 활성: 테마 토큰
    ///   <c>window.border.active</c>(없으면 <c>border.strong</c>), 비활성: <c>window.border.inactive</c>(없으면
    ///   <c>border.subtle</c>). 캡션바는 <c>caption.bg.inactive</c>·<c>caption.fg.inactive</c> 를 쓴다.
    /// </summary>
    function DwmBorderColor: TColor; override;
  private
    procedure WMNCHitTest(var AMessage: TWMNCHitTest); message WM_NCHITTEST;
    procedure WMSize(var AMessage: TWMSize); message WM_SIZE;
    { the window buttons of the caption bar, as Windows shows them for BorderIcons and BorderStyle. Only when one of the
      two changes: what the app set on the buttons itself (CaptionBar.BtnMaximize.Visible) stays }
    procedure ShowWindowButtons;
  protected
    procedure SetBorderIcons(AValue: TBorderIcons); override;
    procedure BorderStyleChanged; override;
    { its caption bar is its own (TCaptionBar): no dialog title bar on top of it }
    function WantsDialogTitleBar: Boolean; override;
    procedure BuildFramelessUI(AResizeBorder: Integer);
    procedure ChangeScale(M, D: Integer; isDpiChange: Boolean); override;
    procedure CreateWnd; override;
    /// <summary>폼 파일이 정한 크기를 <b>콘텐츠 영역의 크기</b>로 읽는다 — 캡션바 높이를 더해 창을 키운다.</summary>
    procedure FormFileApplied(ASizeFromFile: Boolean); override;
    procedure InitializeNewForm; override;
    procedure UpdateFrameMargins; virtual;
    procedure InvalidateCaptionBar; override;
    procedure TitleChanged; override;
    procedure SetCaptionStyleClass(const AValue: string); override;
    procedure SetCaptionBarHeight(AValue: Integer); override;
  public
    /// <summary>팝업을 띄울 캡션 단추의 왼쪽 아래 꼭짓점을 화면 좌표로 구한다.</summary>
    /// <param name="AItem">팝업을 띄울 캡션 단추.</param>
    /// <param name="APos">구한 화면 좌표. 캡션바가 없으면 <c>(0, 0)</c>.</param>
    /// <returns>캡션바가 있으면 <c>True</c>, 없으면 <c>False</c>.</returns>
    function  TryCaptionButtonScreenPos(AItem: TCaptionButtonItem; out APos: TPoint): Boolean; override;
    /// <summary>폼 위쪽에 제목과 창 제어 단추, 커스텀 단추를 표시하는 컨트롤.</summary>
    property CaptionBar: TCaptionBar read FCaptionBar;
  published
    { 기본값은 CAPTION_BAR_H_DEFAULT 와 같아야 한다 }
    property CaptionBarHeight default 34;
  end;

  /// <summary>
  ///   OS 표준 캡션/테두리를 쓰는 폼. TCustomForm 직접 파생 — 캡션·시스템버튼은
  ///   전부 DWM 이 그린다(다크 모드 포함). 클라이언트는 WMNCCalcSize 가 캡션 아래로
  ///   분리한 순수 영역이라 디자이너에서 그대로 배치한다.
  /// </summary>
  /// <remarks>
  ///   주의: 커스텀 캡션 버튼(CaptionButtons)은 <b>표시할 수 없다</b>. NC 영역에 D2D 로
  ///   캡션을 그려도 Win11 DWM immersive 캡션이 그 위를 불투명하게 덮어 아무것도 보이지
  ///   않고, DWMNCRP_DISABLED 로 보이게 하면 그 대가로 모던 프레임(그림자·둥근모서리·
  ///   시스템버튼) 전체가 클래식으로 깨진다. 캡션 버튼·캡션 병합이 필요한 폼은 <see cref="TFramelessForm"/>
  ///   (클라이언트 영역 캡션바) 또는 TMainForm 을 조상으로 잡는다 —
  ///   TRibbonCaptionForm 이 같은 이유로 그렇게 한다.
  /// </remarks>
  TForm = class(TCustomForm, IEmbeddable)
  private
    /// <summary>임베드 모드 — True 면 OS 캡션/테두리를 끄고 순수 자식 콘텐츠가 된다.</summary>
    FEmbedded: Boolean;
    /// <summary>CaptionButtons 미지원 경고를 이미 냈는지 — 폼당 1회만 알린다.</summary>
    FCaptionButtonsWarned: Boolean;

    procedure SetEmbedded(const AValue: Boolean);
    /// <summary>OS 캡션 논리 높이(DPI 스케일). SM_CYCAPTION + 프레임 패딩 합산.</summary>
    function  CaptionHeightPx: Integer;
    /// <summary>리사이즈 테두리 높이(상단). SM_CYSIZEFRAME + SM_CXPADDEDBORDER.</summary>
    function  ResizeBorderTop: Integer;
  protected
    procedure InitializeNewForm; override;
    function UsesNativeFrame: Boolean; override;
    /// <summary>CaptionButtons 가 채워지면 미지원 경고를 낸다(표시 경로가 없다 — remarks 참조).</summary>
    procedure CaptionButtonsChanged; override;
  public
    /// <summary>
    ///   임베드 모드. True 로 설정하면 OS 표준 캡션/두꺼운 테두리(WS_CAPTION/WS_THICKFRAME 등)와
    ///   캡션 높이 예약(WMNCCalcSize)을 끕니다. 자식 윈도우(Parent 지정)로 재부모화하여
    ///   다른 컨트롤 안에 순수 콘텐츠로 임베드할 때 사용합니다. 기본값 False — 일반 최상위 폼
    ///   동작은 변하지 않습니다(opt-in). 핸들 생성 이후 변경 시 윈도우를 재생성하여 스타일을
    ///   다시 적용합니다.
    /// </summary>
    property Embedded: Boolean read FEmbedded write SetEmbedded;
  end;

  /// <summary>폼을 생성할 때 <c>TForm</c> 이나 그 파생 클래스 자체를 전달하는 데 쓰는 클래스 참조 형식.</summary>
  TFormClass = class of TForm;

  /// <summary>
  ///   델파이의 <c>IDesignerHook</c> — 컴포넌트가 폼 디자이너에게 말을 거는 창구. <c>TCustomForm.Designer</c> 가 준다.
  /// </summary>
  /// <remarks>
  ///   IDE 가 거는 디자이너(<c>Vcl.Base.Controls.TDesigner</c>, 클래스)에 이어진다 — <c>Modified</c>·<c>UniqueName</c>·
  ///   <c>GetRoot</c>·<c>ValidateRename</c>·<c>UpdateDesigner</c>·<c>DesignPPI</c> 가 뜻대로 답한다.
  ///   주의: 디자이너가 입력과 격자를 스스로 맡으므로 <c>IsDesignMsg</c> 는 늘 <c>False</c> 이고 <c>PaintGrid</c>·
  ///   <c>PaintMenu</c>·<c>UpdateCaption</c>·<c>Notification</c>, <c>Form</c>·<c>IsControl</c> 대입은 아무 일도 하지 않는다.
  ///   주의: IDE 는 폼을 제 디자인 판 위에 열고 그 판은 <c>TCustomForm</c> 이 아니다 — 그때 <c>Form</c> 은 <c>nil</c> 이다.
  ///   소유자를 얻으려면 <c>GetRoot</c> 를 쓴다.
  /// </remarks>
  IDesignerHook = interface(IDesignerNotify)
    ['{1E431DA5-2BEA-4DE7-A330-CC45FD2FB1EC}']
    function GetCustomForm: TCustomForm;
    procedure SetCustomForm(Value: TCustomForm);
    function GetIsControl: Boolean;
    procedure SetIsControl(Value: Boolean);
    function IsDesignMsg(Sender: TControl; var Message: TMessage): Boolean;
    procedure PaintGrid;
    procedure PaintMenu;
    procedure UpdateCaption(AVisible: Boolean; AUpdateFrame: Boolean);
    procedure ValidateRename(AComponent: TComponent; const CurName, NewName: string);
    procedure UpdateDesigner;
    function UniqueName(const BaseName: string): string;
    function GetRoot: TComponent;
    function DesignPPI(AControl: TWinControl): Integer;
    property IsControl: Boolean read GetIsControl write SetIsControl;
    property Form: TCustomForm read GetCustomForm write SetCustomForm;
  end;

  /// <summary>
  ///   <c>Application.MainForm</c> 의 MDI — 이 유닛을 쓰는 코드에서 <c>Application.MainForm.MDIChildCount</c> 처럼
  ///   델파이 이름 그대로 부른다.
  /// </summary>
  /// <remarks>
  ///   <c>Application.MainForm</c> 의 타입(<c>TWinForm</c>)은 바꾸지 않는다: 이 유닛을 쓰지 않는 앱도 같은 것을 쓰고,
  ///   MDI 를 모르는 폼도 메인 폼일 수 있다. 메인 폼이 <see cref="TCustomForm"/> 이 아니거나 MDI 메인 폼이 아니면
  ///   자식이 없는 폼으로 답하고(0, <c>nil</c>, 빈 사각형) 아무 일도 하지 않는다.
  /// </remarks>
  TMainFormHelper = class helper(Vcl.WinForms.TFormHelper) for TWinForm
  private
    function  MdiForm: TCustomForm;
    function  GetMainActiveMDIChild: TCustomForm;
    function  GetMainMDIChildCount: Integer;
    function  GetMainMDIChildren(AIndex: Integer): TCustomForm;
    function  GetMainMdiClient: TMdiClient;
    function  GetMainMDIAreaRect: TRect;
    function  GetMainMDIAreaScreenRect: TRect;
    function  GetMainTileMode: TTileMode;
    procedure SetMainTileMode(AValue: TTileMode);
  public
    procedure Cascade;
    procedure Tile;
    procedure ArrangeIcons;
    procedure Next;
    procedure Previous;
    property ActiveMDIChild: TCustomForm read GetMainActiveMDIChild;
    property MDIChildCount: Integer read GetMainMDIChildCount;
    property MDIChildren[AIndex: Integer]: TCustomForm read GetMainMDIChildren;
    property MdiClient: TMdiClient read GetMainMdiClient;
    property MDIAreaRect: TRect read GetMainMDIAreaRect;
    property MDIAreaScreenRect: TRect read GetMainMDIAreaScreenRect;
    property TileMode: TTileMode read GetMainTileMode write SetMainTileMode;
  end;

  /// <summary>
  ///   <c>Screen</c> 의 폼 목록을 델파이 타입으로 준다 — 이 유닛을 쓰는 코드에서
  ///   <c>Screen.Forms[I]</c>·<c>Screen.ActiveForm</c> 은 <c>TForm</c>, <c>Screen.CustomForms[I]</c>·
  ///   <c>Screen.ActiveCustomForm</c> 은 <c>TCustomForm</c> 이다.
  /// </summary>
  /// <remarks>
  ///   주의: <b>목록도 그 타입의 폼만이다</b>(델파이와 같다) — <c>Forms</c>·<c>FormCount</c> 에는 <c>TForm</c> 만
  ///   (<c>TDialog</c>·<c>TFramelessForm</c> 은 없다), <c>CustomForms</c>·<c>CustomFormCount</c> 에는 <c>TCustomForm</c> 만
  ///   (<c>TWinForm</c> 을 바로 물려받은 창은 없다) 들어 있다. 활성 폼이 그 타입이 아니면 <c>ActiveForm</c>·
  ///   <c>ActiveCustomForm</c> 은 <c>nil</c> 이다.
  ///   클래스를 가리지 않고 모든 폼을 보려면 <c>Screen.WinForms</c>·<c>WinFormCount</c>·<c>ActiveWinForm</c> 을 쓴다.
  ///   주의: 델파이와 달리 <c>Application</c> 이 소유한 폼만 목록에 있다(<c>Vcl.WinForms.TScreen</c> 의 사양).
  /// </remarks>
  TScreenHelper = class helper for TScreen
  private
    function  GetDelphiFormCount: Integer;
    function  GetDelphiForm(AIndex: Integer): TForm;
    function  GetDelphiCustomFormCount: Integer;
    function  GetDelphiCustomForm(AIndex: Integer): TCustomForm;
    function  GetDelphiActiveForm: TForm;
    function  GetDelphiActiveCustomForm: TCustomForm;
  public
    property FormCount: Integer read GetDelphiFormCount;
    property Forms[AIndex: Integer]: TForm read GetDelphiForm;
    property CustomFormCount: Integer read GetDelphiCustomFormCount;
    property CustomForms[AIndex: Integer]: TCustomForm read GetDelphiCustomForm;
    property ActiveForm: TForm read GetDelphiActiveForm;
    property ActiveCustomForm: TCustomForm read GetDelphiActiveCustomForm;
  end;

  /// <summary>
  ///   OS 표준 캡션바를 쓰는 모달 다이얼로그. 리사이즈 없음, 모달 z-order를 처리합니다.
  /// </summary>
  /// <remarks>
  ///   주의: <b><c>BorderStyle</c> 을 대입해도 소용없다 — 죽은 줄이다.</b>
  ///   <c>CreateParams</c> 가 언제나 <c>WS_THICKFRAME</c>·<c>WS_MINIMIZEBOX</c>·
  ///   <c>WS_MAXIMIZEBOX</c> 를 떼고 <c>WS_EX_DLGMODALFRAME</c> 을 붙인다. <b>크기를 못 바꾸고
  ///   닫기 단추만 있는 것이 이 클래스의 사양</b>이라, <c>bsSizeable</c> 로 크기를 조절하게
  ///   만들 수도 없고 <c>bsDialog</c> 로 고정을 「보장」할 필요도 없다. 어느 쪽이든 컴파일은
  ///   통과하고 아무 일도 일어나지 않으므로, 적어 두면 <b>읽는 사람만 속인다</b>.
  ///   <para>크기가 바뀌어야 하는 창이면 <see cref="TForm"/> 를 쓴다.</para>
  /// </remarks>
  TDialog = class(TCustomForm)
  private
    /// <summary>
    ///   <c>CreateParams</c> 가 스스로 고른 <c>PopupParent</c>. 부른 쪽이 지정한 값과 가르는 데만 쓴다
    ///   (비교 전용 — 역참조하지 않는다).
    /// </summary>
    FAutoPopupParent: TCustomWinForm;
    /// <summary>생성자가 끝났는지. 그 전에만 <c>CreateParams</c> 가 <c>PopupMode</c> 를 앞당겨 세운다.</summary>
    FContentPadding: Integer;
    FHostForm: TCustomWinForm;

    { 저절로 닫힘 — 세고 있는 동안에만 FCountTimer 가 있다. }
    FTimeout: Integer;
    FTimeoutResult: TModalResult;
    FCountdown: TCountdown;
    FCountTimer: TTimer;
    /// <summary>모달로 떠 있다(DoShow 뒤부터 ShowModal 이 끝날 때까지).</summary>
    FShownModal: Boolean;
    /// <summary>시간이 다 되어 닫히는 중 — CloseQuery 가 막으면 거기서 세기를 끝낸다.</summary>
    FTimedOut: Boolean;
    /// <summary>창 안에 뜬 대화상자: 그 창의 ModalScope 가 이 값이면 맨 위의 모달이다.</summary>
    FCountScope: Vcl.Base.Controls.TControl;
    /// <summary>마지막으로 보인 남은 시간 글.</summary>
    FCountShown: string;
    /// <summary>제목에 남은 시간을 붙이기 전의 제목과, 붙인 제목(붙이지 않았으면 빈 글).</summary>
    FTitleBefore: string;
    FTitleShown: string;
    /// <summary>이 스레드에서 이 대화상자보다 먼저 세기 시작한 대화상자.</summary>
    FOuterCounting: TDialog;

    procedure SetTimeout(AValue: Integer);
    procedure BeginCountdown;
    /// <summary>세기를 끝내고 표시를 지운다(제목은 원래대로). 세고 있지 않으면 아무 일도 하지 않는다.</summary>
    procedure EndCountdown;
    procedure CountdownTick(ASender: TObject);
    /// <summary>위에 다른 모달(대화상자·Windows 의 창·폼 안 대화상자)이 떠 있는가.</summary>
    function  CountdownBlocked: Boolean;
    /// <summary>그 창에 온 입력이 이 대화상자의 것인가(자식 창과 펼친 목록을 포함한다).</summary>
    function  InputIsHere(AWindow: HWND): Boolean;
    procedure ShowInTitle(const AText: string);

    procedure CMDialogKey(var AMsg: TCMDialogKey); message CM_DIALOGKEY;
    procedure WMEnable(var AMessage: TMessage); message WM_ENABLE;
    procedure SetContentPadding(AValue: Integer);
    procedure SetHostForm(AValue: TCustomWinForm);
    procedure WMSetCursor(var AMessage: TWMSetCursor); message WM_SETCURSOR;
    procedure WMStartUp(var AMessage: TMessage); message WM_STARTUP;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    function WantsDialogTitleBar: Boolean; override;
    /// <summary>창이 보인 뒤 주인 창을 <b>바로 아래</b>로 끌어올립니다.</summary>
    /// <remarks>
    ///   주의: <c>PopupParent</c> 만으로는 부족하다 — 그것은 「누구 위에 서는가」를 정할 뿐,
    ///   <b>형제 창들이 그 사이에 끼는 것</b>은 막지 못한다. 창을 여럿 띄우고 모두 숨은
    ///   애플리케이션 창에 매어 두는 앱(<c>MainFormOnTaskbar=False</c>)에서는, 대화상자가
    ///   뜨면서 그 소유 그룹 전체가 올라와 <b>런처가 물음 앞으로</b> 나왔다.
    ///   보인 뒤에 주인을 우리 바로 아래로 놓으면 그 사이가 비워진다.
    ///
    ///   주의: 조상 <c>TCustomForm</c> 이 <b>protected</b> 다 — 여기서 public 으로 올려 두어
    ///   파생이 protected 로 되돌릴 때마다 H2269 가 난다. <c>DoShow</c> 는 VCL 의 이벤트
    ///   디스패처이고 밖에서 부를 일이 없으므로 조상과 같은 protected 로 둔다.
    /// </remarks>
    procedure DoShow; override;
    /// <summary>
    ///   이 대화상자의 주인으로 삼을 창을 고릅니다.
    /// </summary>
    /// <returns>주인 창. 고를 것이 없으면 <c>nil</c>.</returns>
    /// <remarks>
    ///   차례는 <see cref="HostForm"/> → 이미 지정된 <c>PopupParent</c> → <see cref="DialogOwner"/>(활성 모달 →
    ///   호스트 창 → <c>Application.MainForm</c>)이다. <c>CreateParams</c> 가 핸들을 만들며 스스로 세운
    ///   <c>PopupParent</c> 는 「지정」으로 치지 않는다.
    ///   주의: 창이 하나뿐인 앱에서는 호스트 창 = 메인 폼이라 <b>메인 폼 가운데</b>에 뜬다. 창이 여럿이면 사용자가 일하던
    ///   창 위에 뜬다 — 종전 동작은 <see cref="DialogOwnerFollowsActiveHost"/> 로 되돌린다.
    /// </remarks>
    function  ResolveHostForm: TCustomWinForm;
    procedure ApplyDwmTheme; override;
    procedure CreateParams(var Params: TCreateParams); override;
    procedure CreateWnd; override;
    procedure InitializeNewForm; override;
    /// <summary>
    ///   저절로 닫힐 때까지 남은 시간을 보인다(<see cref="Timeout"/>). 바닥줄(<c>TDialogFooter</c>)에 자리가 있으면
    ///   거기, 없으면 제목 뒤.
    /// </summary>
    /// <param name="AText">'5초 후 닫힘' 같은 글. 비면 지운다.</param>
    procedure ShowCountdown(const AText: string); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>닫기 직전의 물음. 시간이 다 되어 닫히는 것을 막았으면 세기를 끝내고 창을 그대로 둔다.</summary>
    function ModalCloseQuery: Boolean; override;
    /// <summary>
    ///   DFM 없이 다이얼로그를 생성합니다.
    /// </summary>
    constructor CreateNew(AOwner: TComponent; Dummy: Integer = 0); override;

    /// <summary>
    ///   주인 창(<see cref="ResolveHostForm"/>) 가운데에 놓고, 그 창이 있는 모니터의
    ///   작업 영역 안으로 되돌립니다.
    /// </summary>
    procedure CenterOnHostForm;
    /// <summary>
    ///   대화상자의 배율을 주인 창(<see cref="ResolveHostForm"/>)이 있는 모니터의 배율에 맞춥니다.
    ///   창 크기도 같은 비로 옮깁니다.
    /// </summary>
    /// <remarks>
    ///   주의: 대화상자는 <b>주 모니터 배율</b>로 만들어진다(자리가 정해지기 전이라). 주인 창이 다른
    ///   배율의 모니터에 있으면, 옮겨 갈 때 VCL 이 배율을 맞춰 주는지가 창이 언제 만들어졌느냐에 따라
    ///   갈려 <b>같은 대화상자가 모니터마다 다른 크기</b>로 뜬다. 가운데로 옮기기 <b>전에</b> 우리가 맞춘다.
    ///   <para>주의: VCL 의 <c>ScaleForPPI</c> 는 코드로 <c>Width</c> 를 준 폼(<c>sfWidth</c>)의 창 크기를
    ///   건너뛰므로(<c>CreateNew</c> 의 주석 참조) 클라이언트 크기는 여기서 직접 옮긴다.</para>
    /// </remarks>
    procedure AlignToHostDpi;


    /// <summary>
    ///   <see cref="CenterOnHostForm"/> 과 같습니다.
    /// </summary>
    /// <remarks>
    ///   주의: 부르는 곳이 깨지지 않도록 이름만 남긴 것이다(이름과 달리 메인 폼이 아니라 주인 창
    ///   가운데에 놓는다). 새 코드는 <see cref="CenterOnHostForm"/> 을 쓴다.
    /// </remarks>
    procedure CenterOnMainForm; deprecated 'CenterOnHostForm 을 쓰십시오';
    /// <summary>주인 창의 DPI 에 맞추고 그 창 가운데에 모달 다이얼로그를 표시한다.</summary>
    /// <returns>다이얼로그를 닫을 때의 <c>ModalResult</c>.</returns>
    /// <remarks>주의: 표시할 때 정한 주인 창은 <c>PopupParent</c> 에 남으므로, 다시 표시해도 기본적으로 같은 창을 주인으로 쓴다.</remarks>
    function ShowModal: Integer; override;
    /// <summary>운영체제 제목 표시줄에 표시할 문자열을 <c>Caption</c> 에 설정한다.</summary>
    procedure SetTitle(const ATitle: string);

    /// <summary>
    ///   콘텐츠 영역 내부 여백 (96DPI 논리값, 기본 8). 테두리와 자식 컨트롤 사이의 간격.
    ///   화면에서는 현재 배율만큼 커집니다.
    /// </summary>
    property ContentPadding: Integer read FContentPadding write SetContentPadding;

    /// <summary>
    ///   모달로 띄울 때 주인으로 삼을 창. <c>nil</c>(기본)이면 활성 폼 → 메인 폼 순으로 고릅니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>창을 여럿 띄우는 앱에서 이것이 없으면 대화상자가 부른 창 뒤로 숨는다.</b>
    ///   Windows 는 소유된 창을 <b>주인 위에만</b> 두므로, 메인 폼에 매달린 대화상자는
    ///   메인 폼과 형제인 다른 최상위 창 아래로 갈 수 있다. 모달이라 입력은 막혀 있는데
    ///   물음은 안 보여 <b>앱이 멈춘 것처럼</b> 읽힌다.
    ///   <para>프레임·패널에서 부를 때는 <c>GetParentForm(그 컨트롤)</c> 을 넘긴다.</para>
    /// </remarks>
    property HostForm: TCustomWinForm read FHostForm write SetHostForm;
  published
    /// <summary>
    ///   <c>ShowModal</c> 로 띄운 뒤 이 시간(ms)이 지나면 대화상자가 <b>스스로 닫힙니다</b>. 0(기본)이면 닫히지 않습니다.
    /// </summary>
    /// <remarks>
    ///   <para>남은 시간이 '<c>5초 후 닫힘</c>' 으로 늘 보입니다 — 예고 없이 사라지면 사용자는 자기가 뭘 잘못 눌렀다고
    ///   생각한다. 바닥줄(<c>TDialogFooter</c>)이 있으면 거기, 없으면 제목 뒤입니다.</para>
    ///   <para>결과는 <see cref="TimeoutResult"/>(기본 <c>TD_TIMEOUT</c>)라 사용자가 누른 것과 구별됩니다.</para>
    ///   <para>사용자가 이 대화상자에서 키를 누르거나 클릭하면(휠 포함) <b>세기를 멈추고</b> 표시를 지웁니다 — 읽거나 고치는
    ///   중인 창을 닫지 않는다. 마우스가 지나가는 것으로는 멈추지 않습니다. 위에 다른 모달이 떠 있는 시간은 세지 않습니다.</para>
    ///   <para>주의: <c>OnCloseQuery</c> 가 막으면 닫지 않고 세기를 끝냅니다. 떠 있는 동안 값을 다시 주면 처음부터 다시
    ///   셉니다(0 이면 멈춘다).</para>
    ///   <para>주의: <c>Show</c>(모달 아님)로 띄운 창에는 듣지 않습니다.</para>
    ///   <para>주의: 확인을 <b>받아야만</b> 하는 파괴적 동작에는 쓰지 마십시오.</para>
    /// </remarks>
    property Timeout: Integer read FTimeout write SetTimeout default 0;
    /// <summary>
    ///   시간이 다 되어 닫혔을 때 <c>ShowModal</c> 이 돌려줄 값. 기본 <c>TD_TIMEOUT</c>.
    /// </summary>
    /// <remarks>
    ///   주의: <c>mrOk</c>·<c>mrYes</c> 를 넣으면 아무도 답하지 않은 것이 「확인」이 됩니다. 기본값을 두고 부른 쪽에서 가르는
    ///   편이 안전합니다. <c>mrNone</c>(0)은 창을 닫지 못하는 값이라 <c>TD_TIMEOUT</c> 으로 닫습니다.
    /// </remarks>
    property TimeoutResult: TModalResult read FTimeoutResult write FTimeoutResult default TD_TIMEOUT;
  end;

  /// <summary>
  ///   라이브러리가 만들어 둔 대화상자(글 묻기, 글꼴, 인쇄 …)의 바탕. 앱이 <c>Application.KeyEntry</c> 를 켜도 Enter 는 늘 확인
  ///   단추를 누른다 — 칸 하나를 묻는 창에서 Enter 를 두 번 누르게 하지 않는다.
  /// </summary>
  TReadyDialog = class(TDialog)
  protected
    procedure InitializeNewForm; override;
  end;

/// <summary>탭 이동 순서를 <b>화면에 보이는 순서</b>(위→아래, 같은 줄이면 왼→오른쪽)로
///   다시 매깁니다. 폼을 띄우기 직전에 한 번 부르면 됩니다.</summary>
/// <param name="AParent">기준이 되는 컨테이너. 보통 폼 자신.</param>
/// <param name="ARecursive">자식 컨테이너(탭 페이지·패널) 안까지 훑을지.</param>
/// <remarks>
///   주의: <b>손으로 매긴 번호는 반드시 어긋난다.</b> 컨트롤을 지우거나 자리를 옮길 때마다
///   번호에 구멍이 나고, 디자이너는 그 구멍을 메워 주지 않는다 — Tab 이 엉뚱하게
///   <b>화면 맨 아래</b>로 뛴다. 눈에 보이는 자리가 곧 순서이므로
///   <b>좌표에서 이끌어 내면 잊을 수가 없다</b>.
///   주의: <b><c>TabStop</c> 이 꺼진 것은 건너뛴다</b> — 탭에 서지 않는 컨트롤의 번호는
///     뜻이 없고, 끼워 넣으면 나머지가 한 칸씩 밀린다.
///   주의: <b>같은 자리는 원래 순서를 지킨다</b> — 겹쳐 놓은 컨트롤을 뜻 없이 뒤섞지 않는다.
///   주의: <b>2열 배치에는 맞지 않는다</b> — 「왼쪽 열을 다 내려간 뒤 오른쪽 열」이 자연스러운
///     폼이라면 부르지 말고 손으로 둔다. 한 열짜리 설정 폼이 이 함수의 자리다.
/// </remarks>
procedure ApplyVisualTabOrder(AParent: TWinControl; ARecursive: Boolean = True);

/// <summary>작업 영역 좌표(<c>GetWindowPlacement</c> 의 <c>rcNormalPosition</c>)를 화면 좌표로 바꾼다.</summary>
/// <param name="ARect">작업 영역 좌표의 사각형.</param>
/// <param name="AWork">그 모니터의 작업 영역(<c>rcWork</c>).</param>
/// <param name="AMonitor">그 모니터 전체(<c>rcMonitor</c>).</param>
/// <returns>화면 좌표의 사각형. 작업 표시줄이 위·왼쪽에 있으면 그 두께만큼 옮겨진다.</returns>
/// <remarks>
///   주의: <c>rcNormalPosition</c> 은 화면 좌표가 아니다 — 그대로 <c>Left</c>·<c>Top</c> 에 넣으면 작업 표시줄이 위나
///   왼쪽에 있을 때 창을 열 때마다 그 두께만큼 밀린다.
/// </remarks>
function WorkspaceToScreen(const ARect, AWork, AMonitor: TRect): TRect;

/// <summary>위에 모달 다이얼로그(TDialog)가 떠 있는 동안 True 를 반환합니다.
///   메인 폼의 NC(테두리/캡션) 활성화 깜빡임 가드에서 사용합니다.</summary>
function HasActiveModalDialog: Boolean;

/// <summary>
///   창을 좌우로 잠깐 흔들어 「틀렸다」를 알린다(0.4초, 줄어들며 세 번). 끝나면 제자리다.
/// </summary>
/// <param name="AForm">흔들 창. 보이지 않거나 최대화된 창이면 아무 일도 하지 않는다.</param>
/// <remarks>
///   곧바로 돌아온다 — 흔들리는 동안에도 입력을 받는다. 흔들리는 중에 다시 부르면 처음부터 다시 흔들고, 도중에 창을
///   해제해도 된다. Windows 의 애니메이션 효과를 껐거나 <c>ReduceMotion</c> 이면 흔들지 않는다.
/// </remarks>
procedure ShakeForm(AForm: TCustomWinForm);

type
  /// <summary>대화상자의 주인으로 삼을 「사용자가 지금 일하는 창」을 고르는 손. 고를 것이 없으면 <c>nil</c>.</summary>
  TActiveHostWindowFunc = function: TCustomWinForm;

/// <summary>
///   기본 호스트 창 — 활성 폼을 품은 <b>최상위</b> 폼. 모달 창·팝업·감춰진 창이거나 활성 폼이 없으면 <c>Application.MainForm</c>.
/// </summary>
/// <returns>호스트 창. 메인 폼도 없으면 <c>nil</c>.</returns>
/// <remarks>
///   다른 창 안에 박힌 폼(워크벤치 판·탭 안의 폼)이 활성이면 그것을 품은 창을 돌려준다 — 박힌 폼을 주인으로 삼으면
///   대화상자가 그 조각 가운데에 뜬다.
/// </remarks>
function DefaultActiveHostWindow: TCustomWinForm;

/// <summary>
///   대화상자·바쁨 덮개처럼 <b>주인을 지정받지 않은 창</b>이 기본 주인을 고르는 한 곳.
/// </summary>
/// <param name="AExclude">고르지 않을 창(대개 고르는 대화상자 자신). nil 이면 빼지 않는다.</param>
/// <returns>주인 창. 고를 것이 없으면 <c>nil</c>.</returns>
/// <remarks>
///   차례: 활성 모달 창(그 위에서 연 물음은 그 모달이 주인이다) → <see cref="ActiveHostWindow"/> → <c>Application.MainForm</c>.
///   주의: <b>동작이 바뀐 자리다</b> — 창을 여럿 띄우는 앱에서 대화상자가 메인 폼이 아니라 <b>사용자가 일하던 창과 그
///   모니터</b> 위에 뜬다. 종전대로(<c>Screen.ActiveWinForm</c> → 메인 폼) 두려면 <see cref="DialogOwnerFollowsActiveHost"/> 를 끈다.
/// </remarks>
function DialogOwner(AExclude: TCustomWinForm = nil): TCustomWinForm;

/// <summary>컨트롤이 놓인 폼을 델파이처럼 <c>TCustomForm</c> 으로 준다.</summary>
/// <remarks>
///   <c>Vcl.WinForms.GetParentForm</c> 은 <c>TCustomWinForm</c> 을 준다 — 옮겨 온 코드의
///   <c>var F: TCustomForm := GetParentForm(Self)</c> 가 그대로 되도록 이 유닛을 쓰는 코드는 이것을 본다.
///   주의: 폼이 <c>TCustomForm</c> 이 아니면(플랫폼 폼, <c>TWinForm</c> 을 바로 물려받은 창) <c>nil</c> 이다 — 그런 창까지
///   받으려면 <c>Vcl.WinForms.GetParentForm</c> 을 이름을 다 적어 부른다.
/// </remarks>
function GetParentForm(AControl: TWinControl; ATopForm: Boolean = True): TCustomForm;

/// <summary>AControl 이 <see cref="TCustomForm.KeyEntry"/> 를 켠 폼에 있는가.</summary>
function UsesKeyEntry(AControl: Vcl.Base.Controls.TControl): Boolean;
/// <summary>
///   <paramref name="AControl"/> 에 포커스가 있을 때 사람이 채우고 있는 칸 — 격자의 칸을 고치는 편집기면 그 격자,
///   여러 컨트롤로 된 칸이면 그 바깥 것. 단추처럼 값을 넣지 않는 것이면 <c>nil</c>.
/// </summary>
function EntryFieldOf(AControl: Vcl.Base.Controls.TControl): Vcl.Base.Controls.TControl;
/// <summary>
///   그 컨트롤이 든 입력 칸에서 쓸 수 있는 키 — 폼과 앱의 <c>FieldKeys</c>, 칸 안의 단추, F4 가 펴는 것. 도움이 되는
///   차례대로이고, 같은 키는 실제로 도는 것 하나만 나온다. 입력 칸이 아니면 비어 있다.
/// </summary>
/// <remarks>상태 표시줄에 보이려면 <c>TStatusBar.ShowFieldKeys</c> 를 켜면 된다.</remarks>
function FieldKeyHints(AControl: Vcl.Base.Controls.TControl): TArray<TFieldKeyHint>;
/// <summary><see cref="FieldKeyHints"/> 를 한 줄로: <c>F2 거래처 찾기   F4 목록</c>.</summary>
function FieldKeyHintText(AControl: Vcl.Base.Controls.TControl): string;
/// <summary>폼 안의 포커스가 옮겨질 때마다 <paramref name="AControl"/> 을 다시 그린다. 풀리면 스스로 빠진다.</summary>
procedure RepaintOnFocusMove(AControl: Vcl.Base.Controls.TControl; AOn: Boolean);
/// <summary><see cref="GetParentForm"/> 과 같되 폼이 없으면 예외를 낸다.</summary>
function ValidParentForm(AControl: TWinControl; ATopForm: Boolean = True): TCustomForm;

var
  /// <summary>
  ///   호스트 창을 고르는 손. 기본은 <see cref="DefaultActiveHostWindow"/>. 창을 여럿 거느리는 셸은 제 「지금 창」을 돌려주는
  ///   함수로 갈아 끼운다. <c>nil</c> 이면 메인 폼이다.
  /// </summary>
  ActiveHostWindow: TActiveHostWindowFunc = DefaultActiveHostWindow;
  /// <summary>
  ///   True(기본)면 주인 없는 대화상자가 <see cref="DialogOwner"/> 의 호스트 창을 따른다. False 면 종전대로
  ///   <c>Screen.ActiveWinForm</c> → <c>Application.MainForm</c> 이다.
  /// </summary>
  /// <remarks>주의: 대화상자가 활성 창·그 모니터 위에 뜨는 것이 기본이다 — 늘 메인 폼 위에 떠야 하는 앱만 끈다.</remarks>
  DialogOwnerFollowsActiveHost: Boolean = True;

resourcestring
  SFormAccMoreItemsFormat = ' 외 %d개';
  SFormAccValueNo = '아니요';
  SFormAccValueEmpty = '비어 있음';
  SFormCaptionButtonsUnsupportedFormat = 'TForm(%s) 은 OS 캡션이라 CaptionButtons 를 표시할 수 없습니다 — TFramelessForm/TMainForm 을 조상으로 쓰십시오.';

{ 인쇄할 자리(장치 픽셀): 폼 그림의 크기와 그 PPI, 종이의 크기와 PPI 에서 }
function FormPrintArea(AScale: TPrintScale; AWidth, AHeight, APPI, APageWidth, APageHeight, APagePPIX, APagePPIY: Integer): TRect;

var
  { TCustomForm.Print 의 인쇄: 문서를 열어 그 장치로 한 쪽을 그리게 한다. Vcl.Printers 가 자기 Printer 로 건다 }
  FormPrintHook: procedure(const ATitle: string; const APage: TProc<HDC>) = nil;

implementation

{$REGION 'uses'}
uses
  Winapi.WinSpool,
  Vcl.ActionList,
  Vcl.Buttons,
  Vcl.Commands,
  Vcl.DialogFooter,
  Vcl.FormFile,
  Vcl.MdiWindows,
  Vcl.ShortCuts,
  Vcl.Styles,
  Vcl.StyleBridge,
  Vcl.TopMostGuard,    { 「항상 위」 창 밑에 모달이 깔려 앱이 멈추는 것을 막는다 — SC 폼을 쓰는 앱이면 따로 켜지 않아도 돈다 }
  Winapi.MultiMon,   { MonitorFromRect·GetMonitorInfo — 모니터를 뺀 뒤 창을 데려온다(EnsureOnScreen) }
  System.IOUtils,
  System.Math,
  System.StrUtils,
  System.TypInfo,   { GetTypeData(TypeInfo(T)) — AddControl<T> 가 T 의 클래스를 얻는다 }
  Vcl.Bar.Popup,
  System.CommonStrings,
  System.Json,
  System.Log,
  Vcl.PopupControl,
  System.Settings,
  System.AppInfo,
  Vcl.ThemeSelector,
  System.Utils,
  Vcl.AnimTypes,
  Vcl.AnimEngine;
{$ENDREGION}

{ Load/SaveWindowPosition 은 settings.yaml 의 'windows' 섹션 아래 평탄화된 키 사용.
  예: windows.main.left, windows.main.top, ...
  PositionKey 는 메인폼에만 세팅한다 — 다른 창은 위치를 저장하지 않는다. }

{ 주의: 캡션을 잡을 수 있으려면 최소한 이만큼은 화면에 보여야 한다(96DPI 논리값). }
const
  ONSCREEN_MIN_GRAB_96 = 120;

type
  { Delphi's interface of the platform's designer }
  TFormDesignerHook = class(TDesignerLink, IDesignerNotify, IDesignerHook)
  public
    { IDesignerNotify }
    procedure Modified;
    procedure Notification(AnObject: TPersistent; Operation: TOperation);
    { IDesignerHook }
    function  GetCustomForm: TCustomForm;
    procedure SetCustomForm(Value: TCustomForm);
    function  GetIsControl: Boolean;
    procedure SetIsControl(Value: Boolean);
    function  IsDesignMsg(Sender: TControl; var Message: TMessage): Boolean;
    procedure PaintGrid;
    procedure PaintMenu;
    procedure UpdateCaption(AVisible: Boolean; AUpdateFrame: Boolean);
    procedure ValidateRename(AComponent: TComponent; const CurName, NewName: string);
    procedure UpdateDesigner;
    function  UniqueName(const BaseName: string): string;
    function  GetRoot: TComponent;
    function  DesignPPI(AControl: TWinControl): Integer;
  end;

procedure TFormDesignerHook.Modified;
begin
  if Assigned(Designer) then
  begin
    Designer.Modified;
  end;
end;

procedure TFormDesignerHook.Notification(AnObject: TPersistent; Operation: TOperation);
begin
  { 디자이너는 컴포넌트가 드나드는 것을 폼에서 직접 본다 }
end;

function TFormDesignerHook.GetCustomForm: TCustomForm;
begin
  var LRoot := GetRoot;
  Result := if LRoot is TCustomForm then TCustomForm(LRoot) else nil;
end;

procedure TFormDesignerHook.SetCustomForm(Value: TCustomForm);
begin
  { 디자이너가 맡은 폼은 바뀌지 않는다 }
end;

function TFormDesignerHook.GetIsControl: Boolean;
begin
  Result := False;
end;

procedure TFormDesignerHook.SetIsControl(Value: Boolean);
begin
end;

function TFormDesignerHook.IsDesignMsg(Sender: TControl; var Message: TMessage): Boolean;
begin
  { 디자이너가 받을 입력은 컨트롤에 오기 전에 이미 걸러졌다 — 여기까지 온 메시지는 컨트롤의 것이다 }
  Result := False;
end;

procedure TFormDesignerHook.PaintGrid;
begin
  { 디자이너가 스스로 그린다(TDesigner.PaintBackground) }
end;

procedure TFormDesignerHook.PaintMenu;
begin
end;

procedure TFormDesignerHook.UpdateCaption(AVisible: Boolean; AUpdateFrame: Boolean);
begin
end;

procedure TFormDesignerHook.ValidateRename(AComponent: TComponent; const CurName, NewName: string);
begin
  var LRoot := GetRoot;
  if not Assigned(LRoot) or (NewName = '') or SameText(CurName, NewName) then
  begin
    Exit;
  end;

  var LTaken := LRoot.FindComponent(NewName);
  if Assigned(LTaken) and (LTaken <> AComponent) then
  begin
    raise EComponentError.CreateFmt('A component named %s already exists', [NewName]);
  end;
end;

procedure TFormDesignerHook.UpdateDesigner;
begin
  var LRoot := GetRoot;
  if LRoot is TControl then
  begin
    TControl(LRoot).Invalidate;
  end;
end;

function TFormDesignerHook.UniqueName(const BaseName: string): string;
begin
  { 디자이너가 사라진 뒤에도 쥐고 있을 수 있다 — 그때는 견줄 이름이 없다 }
  Result := if Assigned(Designer) then Designer.UniqueName(BaseName) else BaseName + '1';
end;

function TFormDesignerHook.GetRoot: TComponent;
begin
  Result := if Assigned(Designer) then Designer.GetRoot else nil;
end;

function TFormDesignerHook.DesignPPI(AControl: TWinControl): Integer;
begin
  Result := if Assigned(AControl) then AControl.CurrentPPI else USER_DEFAULT_SCREEN_DPI;
end;

{ 주의: Self 가 TCustomForm 이 아닐 수 있다 — 컴포넌트는 소유자를 확인 없이 TCustomForm 으로 바꿔 부르고, IDE 의 디자인
  판은 TCustomForm 이 아니다(Vcl.FormFile.Surface.TFormSurface). 두 클래스가 함께 물려받은 Designer 말고는 이 폼의 필드나
  가상 메서드를 건드리지 않는다. }
function TCustomForm.GetDesignerHook: IDesignerHook;
begin
  Result := nil;
  if Assigned(inherited Designer) then
  begin
    Result := TFormDesignerHook(inherited Designer.Link(TFormDesignerHook));
  end;
end;

function WorkspaceToScreen(const ARect, AWork, AMonitor: TRect): TRect;
begin
  Result := ARect;
  Result.Offset(AWork.Left - AMonitor.Left, AWork.Top - AMonitor.Top);
end;

{ 창 사각형의 <b>캡션 띠</b>가 어느 모니터 작업 영역 안에서 잡을 만큼 보이는가.
  주의: Screen.Monitors 가 아니라 API 로 묻는다 — VCL 의 모니터 목록은 모니터를 뺀 직후 낡아 있을 수 있다. }
function CaptionReachable(const ARect: TRect; ACaptionH, AMinGrab: Integer): Boolean;
begin
  var LStrip := Rect(ARect.Left, ARect.Top, ARect.Right, ARect.Top + ACaptionH);
  var LMon := MonitorFromRect(@LStrip, MONITOR_DEFAULTTONULL);

  if LMon = 0 then
  begin
    Exit(False);
  end;

  var LInfo: TMonitorInfo;
  LInfo.cbSize := SizeOf(LInfo);

  if not GetMonitorInfo(LMon, @LInfo) then
  begin
    Exit(True);
  end;

  var LSeen: TRect;

  if not IntersectRect(LSeen, LStrip, LInfo.rcWork) then
  begin
    Exit(False);
  end;

  Result := (LSeen.Width >= System.Math.Min(AMinGrab, ARect.Width)) and (LSeen.Height >= ACaptionH div 2);
end;

{ 캡션이 보이지 않는 사각형을 가장 가까운 모니터 작업 영역 안으로 옮긴다(크기는 넘치면 줄인다).
  어느 모니터와도 겹치지 않으면(그 모니터가 빠졌다) 가운데로, 조금 걸쳐 있으면 가장자리로 당긴다.
  주의: 옮겼으면 True. }
function FitRectToScreen(var ARect: TRect; ACaptionH, AMinGrab: Integer): Boolean;
begin
  if CaptionReachable(ARect, ACaptionH, AMinGrab) then
  begin
    Exit(False);
  end;

  var LLost := MonitorFromRect(@ARect, MONITOR_DEFAULTTONULL) = 0;
  var LMon := MonitorFromRect(@ARect, MONITOR_DEFAULTTONEAREST);
  var LInfo: TMonitorInfo;
  LInfo.cbSize := SizeOf(LInfo);

  if (LMon = 0) or not GetMonitorInfo(LMon, @LInfo) then
  begin
    Exit(False);
  end;

  var LWork := LInfo.rcWork;
  var LW := System.Math.Min(ARect.Width, LWork.Width);
  var LH := System.Math.Min(ARect.Height, LWork.Height);
  var LL: Integer;
  var LT: Integer;

  if LLost then
  begin
    LL := LWork.Left + (LWork.Width - LW) div 2;
    LT := LWork.Top + (LWork.Height - LH) div 2;
  end
  else
  begin
    LL := EnsureRange(ARect.Left, LWork.Left, LWork.Right - LW);
    LT := EnsureRange(ARect.Top, LWork.Top, LWork.Bottom - LH);
  end;

  ARect := Bounds(LL, LT, LW, LH);
  Result := True;
end;

const
  CAPTION_BAR_H_DEFAULT  = 34;
  DIALOG_CAPTION_H       = 30;
  DIALOG_BORDER          = 1;
  DIALOG_RESIZE_HIT      = 6;
  RESIZE_BORDER_DEFAULT  = 5;

  DWMWA_USE_IMMERSIVE_DARK_MODE = 20;
  SM_CXPADDEDBORDERWINDOW       = 92;

var
  { ShowModal 진입/종료 시 증감하는 모달 다이얼로그 활성 카운터 (UI 스레드 전용). }
  GModalDialogCount: Integer = 0;

{ 주의: <b>같은 줄인지를 <c>Top</c> 으로 재지 않는다.</b> 한 줄에 높이가 다른 것들이
  나란히 서면(24px 콤보 옆 22px 버튼) 세로 가운데를 맞추느라 <c>Top</c> 이 1~2px
  어긋나는데, 그것을 「윗줄·아랫줄」로 읽으면 <b>왼→오른쪽 규칙이 그 줄에서만 깨진다</b>.
  주의: <b>세로 중심</b>이 서로의 높이 안에 들면 같은 줄로 본다 — 눈이 한 줄로 읽는 기준과 같다. }
function TabOrderComesAfter(A, B: TWinControl): Boolean;
begin
  var LCA := A.Top + A.Height div 2;
  var LCB := B.Top + B.Height div 2;

  var LTol := A.Height;
  if B.Height < LTol then
  begin
    LTol := B.Height;
  end;

  LTol := LTol div 2;

  if Abs(LCA - LCB) <= LTol then
  begin
    Result := A.Left > B.Left;

    Exit;
  end;

  Result := LCA > LCB;
end;

procedure ApplyVisualTabOrder(AParent: TWinControl; ARecursive: Boolean);
begin
  if not Assigned(AParent) then
  begin
    Exit;
  end;

  var LKids: TArray<TWinControl> := nil;

  for var I := 0 to AParent.ControlCount - 1 do
  begin
    if not (AParent.Controls[I] is TWinControl) then
    begin
      Continue;
    end;

    var LWin := TWinControl(AParent.Controls[I]);

    { 자식 컨테이너 안은 <b>따로 매긴다</b> — 탭 순서는 같은 부모 안 형제끼리의 것이라
      탭 페이지를 넘나들며 한 줄로 세우면 안 된다. }
    if ARecursive then
    begin
      ApplyVisualTabOrder(LWin, True);
    end;

    if not LWin.TabStop then
    begin
      Continue;
    end;

    LKids := LKids + [LWin];
  end;

  if Length(LKids) < 2 then
  begin
    Exit;
  end;

  { 삽입 정렬 — 개수가 폼 하나치라 작고, <b>같은 자리의 원래 순서가 보존</b>된다
    (빠른 정렬 계열은 그 보장이 없어 겹친 컨트롤이 매번 다르게 뒤집힌다). }
  for var I := 1 to High(LKids) do
  begin
    var LCur := LKids[I];
    var J := I - 1;

    while (J >= 0) and TabOrderComesAfter(LKids[J], LCur) do
    begin
      LKids[J + 1] := LKids[J];
      Dec(J);
    end;

    LKids[J + 1] := LCur;
  end;

  for var I := 0 to High(LKids) do
  begin
    LKids[I].TabOrder := I;
  end;
end;

function HasActiveModalDialog: Boolean;
begin
  Result := GModalDialogCount > 0;
end;

function DefaultActiveHostWindow: TCustomWinForm;
begin
  var LForm := Screen.ActiveWinForm;
  // 다른 프로그램이 앞에 있으면 활성 창이 없다 — 사용자가 마지막에 있던 창을 고른다.
  if not Assigned(LForm) then
  begin
    var LLast := FormOfWindow(DialogOwnerWindow);
    LForm := if LLast is TCustomWinForm then TCustomWinForm(LLast) else nil;
  end;

  if Assigned(LForm) then
  begin
    LForm := Vcl.WinForms.GetParentForm(LForm, True);
  end;

  // 팝업(드롭다운·테마 고르기)은 일하는 창이 아니다 — 그 위에 대화상자를 세우면 팝업이 닫히며 주인을 잃는다.
  if Assigned(LForm) and LForm.Visible and not (fsModal in LForm.FormState) and not (LForm is TPopupControl) then
  begin
    Exit(LForm);
  end;

  Result := Application.MainForm;
end;

{$REGION 'TMainFormHelper'}

{ Application.MainForm 은 TCustomWinForm 을 바로 물려받은 폼도 TWinForm 으로 준다 — 실제 클래스를 본다 }
function TMainFormHelper.MdiForm: TCustomForm;
begin
  var LForm: TObject := Self;
  Result := if LForm is TCustomForm then TCustomForm(LForm) else nil;
end;

procedure TMainFormHelper.Cascade;
begin
  var LForm := MdiForm;
  if Assigned(LForm) then
  begin
    LForm.Cascade;
  end;
end;

procedure TMainFormHelper.Tile;
begin
  var LForm := MdiForm;
  if Assigned(LForm) then
  begin
    LForm.Tile;
  end;
end;

procedure TMainFormHelper.ArrangeIcons;
begin
  var LForm := MdiForm;
  if Assigned(LForm) then
  begin
    LForm.ArrangeIcons;
  end;
end;

procedure TMainFormHelper.Next;
begin
  var LForm := MdiForm;
  if Assigned(LForm) then
  begin
    LForm.Next;
  end;
end;

procedure TMainFormHelper.Previous;
begin
  var LForm := MdiForm;
  if Assigned(LForm) then
  begin
    LForm.Previous;
  end;
end;

function TMainFormHelper.GetMainActiveMDIChild: TCustomForm;
begin
  var LForm := MdiForm;
  Result := if Assigned(LForm) then LForm.ActiveMDIChild else nil;
end;

function TMainFormHelper.GetMainMDIChildCount: Integer;
begin
  var LForm := MdiForm;
  Result := if Assigned(LForm) then LForm.MDIChildCount else 0;
end;

function TMainFormHelper.GetMainMDIChildren(AIndex: Integer): TCustomForm;
begin
  var LForm := MdiForm;
  if LForm = nil then
  begin
    raise EListError.CreateFmt('List index out of bounds (%d)', [AIndex]);
  end;

  Result := LForm.MDIChildren[AIndex];
end;

function TMainFormHelper.GetMainMdiClient: TMdiClient;
begin
  var LForm := MdiForm;
  Result := if Assigned(LForm) then LForm.MdiClient else nil;
end;

function TMainFormHelper.GetMainMDIAreaRect: TRect;
begin
  var LForm := MdiForm;
  Result := if Assigned(LForm) then LForm.MDIAreaRect else TRect.Empty;
end;

function TMainFormHelper.GetMainMDIAreaScreenRect: TRect;
begin
  var LForm := MdiForm;
  Result := if Assigned(LForm) then LForm.MDIAreaScreenRect else TRect.Empty;
end;

function TMainFormHelper.GetMainTileMode: TTileMode;
begin
  var LForm := MdiForm;
  Result := if Assigned(LForm) then LForm.TileMode else tbHorizontal;
end;

procedure TMainFormHelper.SetMainTileMode(AValue: TTileMode);
begin
  var LForm := MdiForm;
  if Assigned(LForm) then
  begin
    LForm.TileMode := AValue;
  end;
end;

{$ENDREGION}

{$REGION 'TScreenHelper'}
{ Application 이 소유한 폼 가운데 AClass 인 것의 AIndex 번째. AIndex 가 -1 이면 세기만 한다(ACount). }
function ScreenFormOfClass(AClass: TCustomWinFormClass; AIndex: Integer; out ACount: Integer): TCustomWinForm;
begin
  Result := nil;
  ACount := 0;
  if not Assigned(Application) then
  begin
    Exit;
  end;

  for var I := 0 to Application.ComponentCount - 1 do
  begin
    var LComponent := Application.Components[I];
    if LComponent is AClass then
    begin
      if ACount = AIndex then
      begin
        Exit(TCustomWinForm(LComponent));
      end;

      Inc(ACount);
    end;
  end;
end;

function TScreenHelper.GetDelphiFormCount: Integer;
begin
  ScreenFormOfClass(TForm, -1, Result);
end;

function TScreenHelper.GetDelphiForm(AIndex: Integer): TForm;
begin
  var LCount: Integer;
  Result := TForm(ScreenFormOfClass(TForm, AIndex, LCount));
  if (AIndex < 0) or not Assigned(Result) then
  begin
    raise EListError.CreateFmt('Form index %d out of bounds', [AIndex]);
  end;
end;

function TScreenHelper.GetDelphiCustomFormCount: Integer;
begin
  ScreenFormOfClass(TCustomForm, -1, Result);
end;

function TScreenHelper.GetDelphiCustomForm(AIndex: Integer): TCustomForm;
begin
  var LCount: Integer;
  Result := TCustomForm(ScreenFormOfClass(TCustomForm, AIndex, LCount));
  if (AIndex < 0) or not Assigned(Result) then
  begin
    raise EListError.CreateFmt('Form index %d out of bounds', [AIndex]);
  end;
end;

function TScreenHelper.GetDelphiActiveForm: TForm;
begin
  var LActive := ActiveWinForm;
  Result := if LActive is TForm then TForm(LActive) else nil;
end;

function TScreenHelper.GetDelphiActiveCustomForm: TCustomForm;
begin
  var LActive := ActiveWinForm;
  Result := if LActive is TCustomForm then TCustomForm(LActive) else nil;
end;
{$ENDREGION}

function InnermostForm(AControl: Vcl.Base.Controls.TControl): TCustomForm;
begin
  while Assigned(AControl) and not (AControl is TCustomForm) do
  begin
    AControl := AControl.Parent;
  end;

  Result := TCustomForm(AControl);
end;

function UsesKeyEntry(AControl: Vcl.Base.Controls.TControl): Boolean;
begin
  var LForm := InnermostForm(AControl);
  Result := Assigned(LForm) and LForm.UsesKeyEntry;
end;

function EntryFieldOf(AControl: Vcl.Base.Controls.TControl): Vcl.Base.Controls.TControl;
begin
  Result := if Assigned(AControl) and AControl.TakesEntry then AControl else nil;
  while Assigned(AControl) and not (AControl is Vcl.Base.Controls.TWinControl) do
  begin
    if AControl.TabStop and AControl.CanFocus and AControl.TakesEntry then
    begin
      Result := AControl;
    end;

    AControl := AControl.Parent;
  end;
end;

function FieldKeyHints(AControl: Vcl.Base.Controls.TControl): TArray<TFieldKeyHint>;
begin
  var LHints: TArray<TFieldKeyHint> := nil;
  var LField := EntryFieldOf(AControl);
  if not Assigned(LField) then
  begin
    Exit(nil);
  end;

  var LAdd: Vcl.Base.Controls.TKeyHintProc := procedure(AShortCut: Word; const ACaption: string)
    begin
      { 먼저 나온 것이 키를 갖는다 }
      for var LHint in LHints do
      begin
        if LHint.ShortCut = AShortCut then
        begin
          Exit;
        end;
      end;

      var LNew: TFieldKeyHint;
      LNew.ShortCut := AShortCut;
      LNew.Caption := ACaption;
      LHints := LHints + [LNew];
    end;

  var LForm := InnermostForm(LField);
  while Assigned(LForm) do
  begin
    if Assigned(LForm.FFieldKeys) then
    begin
      LForm.FFieldKeys.Tell(LField, LAdd);
    end;

    LForm := InnermostForm(LForm.Parent);
  end;

  Application.FieldKeys.Tell(LField, LAdd);
  LField.KeyHints(LAdd);

  { 이름 없는 키는 자리만 차지했다 }
  Result := nil;
  for var LHint in LHints do
  begin
    if LHint.Caption <> '' then
    begin
      Result := Result + [LHint];
    end;
  end;
end;

function FieldKeyHintText(AControl: Vcl.Base.Controls.TControl): string;
begin
  Result := '';
  for var LHint in FieldKeyHints(AControl) do
  begin
    if Result <> '' then
    begin
      Result := Result + '   ';
    end;

    Result := Result + ShortCutToText(LHint.ShortCut) + ' ' + LHint.Caption;
  end;
end;

type
  { 포커스가 옮겨지면 다시 그릴 컨트롤들 }
  TFocusWatchers = class(TComponent)
  private
    FItems: TList;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  GFocusWatchers: TFocusWatchers;

constructor TFocusWatchers.Create(AOwner: TComponent);
begin
  inherited;
  FItems := TList.Create;
end;

destructor TFocusWatchers.Destroy;
begin
  FreeAndNil(FItems);
  inherited;
end;

procedure TFocusWatchers.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;
  if (AOperation = opRemove) and Assigned(FItems) then
  begin
    FItems.Remove(AComponent);
  end;
end;

procedure RepaintOnFocusMove(AControl: Vcl.Base.Controls.TControl; AOn: Boolean);
begin
  if AOn then
  begin
    if not Assigned(GFocusWatchers) then
    begin
      GFocusWatchers := TFocusWatchers.Create(nil);
    end;

    if GFocusWatchers.FItems.IndexOf(AControl) < 0 then
    begin
      GFocusWatchers.FItems.Add(AControl);
      AControl.FreeNotification(GFocusWatchers);
    end;
  end
  else
  if Assigned(GFocusWatchers) and (GFocusWatchers.FItems.Remove(AControl) >= 0) then
  begin
    AControl.RemoveFreeNotification(GFocusWatchers);
  end;
end;

procedure TCustomForm.FocusedInside(ATarget: Vcl.Base.Controls.TControl);
begin
  inherited;

  if Assigned(GFocusWatchers) then
  begin
    for var I := 0 to GFocusWatchers.FItems.Count - 1 do
    begin
      Vcl.Base.Controls.TControl(GFocusWatchers.FItems[I]).Invalidate;
    end;
  end;
end;

{ Vcl.Base.Forms.FieldKeyPresser }
function PressFieldKey(AForm: Vcl.Base.Forms.TForm; AShortCut: TShortCut; ARepeated: Boolean): Boolean;
begin
  Result := False;
  { 열린 목록이나 메뉴의 키는 그것의 것이다 }
  if HasActivePopupControl or HasActivePopup or (csDesigning in AForm.ComponentState) then
  begin
    Exit;
  end;

  var LField := EntryFieldOf(AForm.FocusedControl);
  if not Assigned(LField) then
  begin
    Exit;
  end;

  { 안쪽 폼의 것부터 }
  var LForm := InnermostForm(LField);
  while Assigned(LForm) do
  begin
    var LOuter := InnermostForm(LForm.Parent);
    if Assigned(LForm.FFieldKeys) and LForm.FFieldKeys.Press(LField, AShortCut, ARepeated) then
    begin
      Exit(True);
    end;

    LForm := LOuter;
  end;

  Result := Application.FieldKeys.Press(LField, AShortCut, ARepeated);
end;

var
  GFinishingEdit: Boolean;

{ 명령이 칸 때문에 돌지 않았다. ERefusal: 필드가 낸 예외, 칸이 스스로 막았으면 nil }
procedure CommandRefused(AForm: TCustomForm; ERefusal: Exception);
begin
  var LField := AForm.ActiveControl;
  RefusedField := LField;
  { 없던 일로 하는 예외는 말없이 끝난다. 접근 위반 같은 것은 칸의 값 탓이 아니다 }
  if not Assigned(LField) or (ERefusal is EAbort) or (ERefusal is EExternal) then
  begin
    Exit;
  end;

  var LHint := SLangDef('input.escape', 'Esc 키를 누르면 입력하기 전 값으로 되돌립니다.');
  if Assigned(ERefusal) then
  begin
    SetRefusalHint(ERefusal, LHint);
  end;

  var LAround := LField;
  while Assigned(LAround) and (LAround <> AForm) and not LAround.TellWayBack(LHint) do
  begin
    LAround := LAround.Parent;
  end;
end;

{ Vcl.Base.Controls.FinishEditBefore 가 부른다 }
function FinishEditBeforeCommand(ACommand: TObject): Boolean;
begin
  Result := True;
  { 확정하는 중에 난 이벤트가 단추를 눌렀거나, 타이머가 눌렀다(사람은 아직 치고 있다) }
  if GFinishingEdit or (Vcl.Base.Controls.DispatchedMessage = WM_TIMER) or not Application.FinishBeforeCommands or
    ((ACommand is TContainedAction) and not TContainedAction(ACommand).FinishesEditFirst) or
    ((ACommand is TCommand) and not TCommand(ACommand).FinishesEdit) then
  begin
    Exit;
  end;

  { 제 창으로 뜬 팝업(접은 리본의 목록)에서 눌렀으면 치던 칸은 그것을 연 창에 있다 }
  var LActive := FormOfWindow(GetActiveWindow);
  while Assigned(LActive) and LActive.KeepsTab do
  begin
    LActive := FormOfWindow(GetWindow(LActive.Handle, GW_OWNER));
  end;

  if not Assigned(LActive) then
  begin
    Exit;
  end;

  { MDI: 툴바는 메인 폼에, 치던 칸은 자식 폼에 있다 }
  var LForm := InnermostForm(LActive.FocusedControl);
  if not Assigned(LForm) or (csDesigning in LForm.ComponentState) then
  begin
    Exit;
  end;

  var LField := LForm.ActiveControl;
  var LEntry := LForm.UsesKeyEntry;
  var LFrom, LTo: Cardinal;
  LFrom := 0;
  LTo := 0;
  if not LEntry and Assigned(LField) then
  begin
    LField.Perform(EM_GETSEL, WPARAM(@LFrom), LPARAM(@LTo));
  end;

  GFinishingEdit := True;
  Vcl.Base.Controls.FinishingInPlace := not LEntry;
  RefusedField := nil;
  try
    try
      Result := LForm.FinishFocusedEdit;
    except
      on E: Exception do
      begin
        CommandRefused(LForm, E);

        raise;
      end;
    end;

    if not Result then
    begin
      CommandRefused(LForm, nil);
    end;
  finally
    Vcl.Base.Controls.FinishingInPlace := False;
    GFinishingEdit := False;
  end;

  if not Result then
  begin
    Exit;
  end;

  if LEntry then
  begin
    LForm.KeepFocusedEdit;
    Exit;
  end;

  { 값이 되며 글이 다듬어진 칸(1234 가 1234.00)도 치던 자리에서 이어 친다 }
  if Assigned(LField) and (LForm.ActiveControl = LField) then
  begin
    var LNowFrom, LNowTo: Cardinal;
    LNowFrom := 0;
    LNowTo := 0;
    LField.Perform(EM_GETSEL, WPARAM(@LNowFrom), LPARAM(@LNowTo));
    if (LNowFrom <> LFrom) or (LNowTo <> LTo) then
    begin
      LField.Perform(EM_SETSEL, LFrom, LTo);
    end;
  end;
end;

function GetParentForm(AControl: TWinControl; ATopForm: Boolean): TCustomForm;
begin
  var LForm := Vcl.WinForms.GetParentForm(AControl, ATopForm);
  Result := if LForm is TCustomForm then TCustomForm(LForm) else nil;
end;

function ValidParentForm(AControl: TWinControl; ATopForm: Boolean): TCustomForm;
begin
  Result := GetParentForm(AControl, ATopForm);
  if not Assigned(Result) then
    raise EInvalidOperation.CreateFmt('Control ''%s'' has no parent window', [AControl.Name]);
end;

function DialogOwner(AExclude: TCustomWinForm): TCustomWinForm;
begin
  if not DialogOwnerFollowsActiveHost then
  begin
    if Assigned(Screen.ActiveWinForm) and (Screen.ActiveWinForm <> AExclude) then
    begin
      Exit(Screen.ActiveWinForm);
    end;

    Exit(Application.MainForm);
  end;

  // 주의: 모달 위에서 연 물음은 그 모달이 주인이다 — 호스트 창을 주인으로 삼으면 모달 뒤로 숨어, 입력은 막혔는데
  //   물음이 안 보인다.
  var LActive := Screen.ActiveWinForm;
  if Assigned(LActive) and (LActive <> AExclude) and (fsModal in LActive.FormState) then
  begin
    Exit(LActive);
  end;

  // 활성 창이 없을 때(다른 프로그램이 앞에 있거나 무인 실행)도 떠 있는 모달이 주인이다.
  if not Assigned(LActive) then
  begin
    var LModal := InnermostModalForm;
    if (LModal is TCustomWinForm) and (LModal <> AExclude) then
    begin
      Exit(TCustomWinForm(LModal));
    end;
  end;

  Result := nil;
  if Assigned(ActiveHostWindow) then
  begin
    Result := ActiveHostWindow();
  end;

  if not Assigned(Result) or (Result = AExclude) then
  begin
    Result := Application.MainForm;
  end;
end;

type
  TDwmMargins = record
    LeftWidth, RightWidth, TopHeight, BottomHeight: Integer;
  end;

function DwmSetWindowAttribute(hwnd: HWND; dwAttribute: DWORD; pvAttribute: Pointer; cbAttribute: DWORD): HRESULT; stdcall; external 'dwmapi.dll';
function DwmExtendFrameIntoClientArea(AWnd: HWND; const AMargins: TDwmMargins): HRESULT; stdcall; external 'dwmapi.dll' name 'DwmExtendFrameIntoClientArea';

function RtlGetVersion(var AInfo: TOSVersionInfoW): LongInt; stdcall; external 'ntdll.dll';

var
  { -1 = 아직 모름. 프로세스가 사는 동안 바뀌지 않으므로 한 번만 묻는다. }
  GDwmBorderColorOk: Integer = -1;

/// <summary>DWM 이 <c>DWMWA_BORDER_COLOR</c> 로 창 테두리를 그려 주는가 — <b>Windows 11
///   (빌드 22000) 이상</b>에서만 참.</summary>
/// <remarks>
///   주의: <b>Windows 10 에서는 이 속성이 조용히 무시된다</b> — 오류도 나지 않는다. 그래서
///   「테두리색을 지정했으니 됐다」고 여기면 <b>Win10 에서는 테두리가 아예 없는 창</b>이
///   된다.
///   주의: <c>GetVersionEx</c>·<c>TOSVersion</c> 을 쓰지 않는 까닭: 그쪽은 <b>매니페스트에 선언한
///   호환성</b>에 따라 낮은 버전을 돌려주도록 OS 가 속인다. <c>RtlGetVersion</c> 은 속지 않는다.
/// </remarks>
function DwmBorderColorSupported: Boolean;
begin
  if GDwmBorderColorOk < 0 then
  begin
    var LInfo: TOSVersionInfoW;

    FillChar(LInfo, SizeOf(LInfo), 0);
    LInfo.dwOSVersionInfoSize := SizeOf(LInfo);

    GDwmBorderColorOk := 0;

    if RtlGetVersion(LInfo) = 0 then
    begin
      if LInfo.dwBuildNumber >= 22000 then
      begin
        GDwmBorderColorOk := 1;
      end;
    end;
  end;

  Result := GDwmBorderColorOk = 1;
end;

{$REGION 'ShakeForm'}
type
  { 창 하나의 흔들림 — 창이 주인이라 함께 해제되고, 엔진은 해제된 대상의 애니메이션을 스스로 지운다. }
  TFormShaker = class(TComponent)
  private
    FOffset: Integer;
    procedure MoveTo(AOffset: Integer);
  public
    procedure Shake;
  end;

procedure TFormShaker.MoveTo(AOffset: Integer);
begin
  { 주의: 처음 자리를 외우지 않고 <b>직전에 옮긴 만큼</b>을 되돌린다 — 흔들리는 중에 창을 끌어도 끈 자리에 선다. }
  if AOffset = FOffset then
    Exit;

  var LForm := TCustomWinForm(Owner);
  var LDelta := AOffset - FOffset;
  FOffset := AOffset;
  LForm.Left := LForm.Left + LDelta;
end;

procedure TFormShaker.Shake;
const
  CDurationMs = 400;
  CSwings = 3;
  CAmplitude = 10;   // 96DPI 논리 px
begin
  TAnimEngine.CancelFor(Self);
  MoveTo(0);

  var LSelf := Self;
  var LAmplitude := MulDiv(CAmplitude, TCustomWinForm(Owner).CurrentPPI, 96);
  TAnimEngine.Start(Self, CDurationMs, ekLinear,
    procedure(AProgress: Single)
    begin
      if AProgress >= 1 then
        LSelf.MoveTo(0)
      else
        LSelf.MoveTo(Round(LAmplitude * (1 - AProgress) * Sin(AProgress * 2 * Pi * CSwings)));
    end, nil, 0, False);
end;

procedure ShakeForm(AForm: TCustomWinForm);
begin
  if (AForm = nil) or not AForm.Visible or (AForm.WindowState <> wsNormal) or TAnimEngine.ReducedMotion then
    Exit;

  var LShaker: TFormShaker := nil;
  for var I := 0 to AForm.ComponentCount - 1 do
    if AForm.Components[I] is TFormShaker then
      LShaker := TFormShaker(AForm.Components[I]);
  if LShaker = nil then
    LShaker := TFormShaker.Create(AForm);
  LShaker.Shake;
end;
{$ENDREGION}

{$REGION 'TCustomForm'}
procedure TCustomForm.CreateControls;
begin
  { 기본은 아무 일도 하지 않는다 — 재정의한 폼만 여기에 화면을 짓는다 }
end;

procedure TCustomForm.AfterConstruction;
begin
  inherited;

  {
    주의: <b>여기가 유일하게 옳은 시점이다.</b> Delphi 는 <b>가장 바깥 생성자가 끝난 뒤</b>
     이것을 부른다 — 그래서 파생이 <c>CreateFor(AConfig)</c> 처럼 인자를 받아 필드를
     채운 <b>다음</b>에 화면이 지어진다. 생성자에서 가상 호출을 하면 그 필드가 아직 비어
     있고, <c>DoShow</c> 로 미루면 호출부가 <c>Show</c> 전에 컨트롤을 만질 수 없다.
    주의: <b>깃발로 한 번만</b> 보장한다. 예외로 생성이 끊기면 이 메서드 자체가 불리지 않으므로
     반쯤 지어진 화면이 남지 않는다.
  }
  { CreateNew 로 지은 폼의 CreateCommands 자리 — 파생 생성자(CreateFor)가 필드를 채운 뒤라야 한다.
    Create 경로는 .dfm 을 읽은 직후 이미 불렀다(깃발). }
  if not FCommandsCreated then
  begin
    FCommandsCreated := True;
    CreateCommands;
  end;

  if not FControlsCreated then
  begin
    FControlsCreated := True;
    CreateControls;
  end;

  { 델파이: MDI 자식은 만들어지면 곧 보인다(MDIAutoShow 를 끄면 Show 를 부를 때까지 기다린다).
    MDI 메인 폼이 없으면 그대로 둔다 — Show 가 제 창으로 띄운다. }
  if (FormStyle = fsMDIChild) and not FMdiDeferShow and not (csDesigning in ComponentState) and
     Assigned(MdiMainForm) then
  begin
    Show;
  end;

  FormBuilt;
end;

procedure TCustomForm.FormBuilt;
begin
  { 바탕 클래스의 AfterConstruction 도 부른다 — 그때는 CreateControls 가 아직이라, 위에서 다 지은 뒤에만 띄운다 }
  if FControlsCreated then
    inherited FormBuilt;
end;

function FormPrintArea(AScale: TPrintScale; AWidth, AHeight, APPI, APageWidth, APageHeight, APagePPIX, APagePPIY: Integer): TRect;
begin
  case AScale of
    poPrintToFit:
      begin
        Result := Rect(0, 0, APageWidth, MulDiv(AHeight, APageWidth, AWidth));
        if Result.Bottom > APageHeight then
          Result := Rect(0, 0, MulDiv(AWidth, APageHeight, AHeight), APageHeight);
      end;
    poProportional:
      Result := Rect(0, 0, MulDiv(AWidth, APagePPIX, APPI), MulDiv(AHeight, APagePPIY, APPI));
  else
    Result := Rect(0, 0, AWidth, AHeight);
  end;
end;

{ 앱이 Vcl.Printers 를 쓰지 않는다 — 프린터를 고른 적이 없으니 기본 프린터다 }
procedure PrintOnDefaultPrinter(const ATitle: string; const APage: TProc<HDC>);
begin
  var LName: array[0..511] of WideChar;
  var LLength: Cardinal := Length(LName);
  if not GetDefaultPrinterW(@LName[0], LLength) then
    RaiseLastOSError;
  var LDevice := CreateDCW(nil, @LName[0], nil, nil);
  if LDevice = 0 then
    RaiseLastOSError;
  try
    var LInfo := Default(TDocInfoW);
    LInfo.cbSize := SizeOf(LInfo);
    LInfo.lpszDocName := PWideChar(ATitle);
    if StartDocW(LDevice, @LInfo) <= 0 then
      RaiseLastOSError;
    try
      StartPage(LDevice);
      APage(LDevice);
      EndPage(LDevice);
      EndDoc(LDevice);
    except
      AbortDoc(LDevice);
      raise;
    end;
  finally
    DeleteDC(LDevice);
  end;
end;

function TCustomForm.GetFormImage: Vcl.Graphics.TBitmap;
begin
  HandleNeeded;
  Result := Vcl.Graphics.TBitmap.Create;
  try
    Result.PixelFormat := pf32bit;
    Result.SetSize(ClientWidth, ClientHeight);
    Result.Canvas.Brush.Color := Color;
    Result.Canvas.FillRect(Rect(0, 0, Result.Width, Result.Height));
    if (Result.Width > 0) and (Result.Height > 0) then
      PaintControlTo(Self, Result.Canvas.Handle, 0, 0);
  except
    Result.Free;
    raise;
  end;
end;

procedure TCustomForm.Print;
begin
  var LImage := GetFormImage;
  try
    if (LImage.Width = 0) or (LImage.Height = 0) then
      Exit;

    var LTitle := Caption;
    if LTitle = '' then
      LTitle := Application.Title;
    if LTitle = '' then
      LTitle := Name;

    var LPage: TProc<HDC> := procedure(ADevice: HDC)
      begin
        var LArea := FormPrintArea(PrintScale, LImage.Width, LImage.Height, USER_DEFAULT_SCREEN_DPI,
          GetDeviceCaps(ADevice, HORZRES), GetDeviceCaps(ADevice, VERTRES),
          GetDeviceCaps(ADevice, LOGPIXELSX), GetDeviceCaps(ADevice, LOGPIXELSY));
        var LInfo := Default(TBitmapInfo);
        LInfo.bmiHeader.biSize := SizeOf(LInfo.bmiHeader);
        LInfo.bmiHeader.biWidth := LImage.Width;
        LInfo.bmiHeader.biHeight := LImage.Height;
        LInfo.bmiHeader.biPlanes := 1;
        LInfo.bmiHeader.biBitCount := 32;
        SetStretchBltMode(ADevice, HALFTONE);
        { 비트맵은 아래에서 위로다 — 마지막 줄이 앞이다 }
        if StretchDIBits(ADevice, 0, 0, LArea.Width, LArea.Height, 0, 0, LImage.Width, LImage.Height,
          LImage.ScanLine[LImage.Height - 1], LInfo, DIB_RGB_COLORS, SRCCOPY) <= 0 then
          RaiseLastOSError;
      end;
    if Assigned(FormPrintHook) then
      FormPrintHook(LTitle, LPage)
    else
      PrintOnDefaultPrinter(LTitle, LPage);
  finally
    LImage.Free;
  end;
end;

constructor TCustomForm.Create(AOwner: TComponent);
begin
  inherited;
  // .dfm 을 읽은 뒤라 재정의가 컴포넌트를 만져도 된다. CreateNew 경로는 AfterConstruction 에서 부른다.
  FCommandsCreated := True;
  CreateCommands;
end;

function TCustomForm.GetValidator: TValidator;
begin
  if FValidator = nil then
  begin
    FValidator := TValidator.Create;
  end;

  Result := FValidator;
end;

function TCustomForm.FinishInputs: Boolean;
begin
  Result := FinishInputsIn(Self);
end;

function TCustomForm.ValidateInputs: Boolean;
begin
  Result := ValidateInputsIn(Self, Validator);
end;

procedure TCustomForm.DoValidate(var AError: string; var AFocus: TWinControl);
begin
  if Assigned(FOnValidate) then
  begin
    FOnValidate(Self, AError, AFocus);
  end;
end;

function TCustomForm.ValidatesOnAccept: Boolean;
begin
  Result := Assigned(FOnValidate);
end;

function TCustomForm.ValidateAccept: Boolean;
begin
  if not ValidateInputs then
  begin
    Exit(False);
  end;

  var LError := '';
  var LFocus: TWinControl := nil;
  DoValidate(LError, LFocus);
  if LError = '' then
  begin
    Exit(True);
  end;

  { 칸의 규칙과 같은 길로 보인다 — 오류 테두리·말풍선·포커스가 한 벌이고, 칸이 없으면 경고 상자다. }
  Validator.AddFront(LError, LFocus);
  Result := Validator.Execute(Self);
end;

function TCustomForm.ModalCloseQuery: Boolean;
begin
  { 주의: 받아들이는 결과로 끝날 때만 묻는다 — 취소·닫기(X)·Esc 는 검증에 걸려 창에 갇히면 안 된다.
    주의: 검증이 먼저다 — OnCloseQuery 는 「닫아도 되는가」를 묻는 자리라, 고칠 것이 남은 화면에서 물으면
    (저장할까요?) 답하고 나서 닫히지 않는다. }
  if AcceptsInput(ModalResult) and not FAllowsUnreadInput and not CheckInputsRead(Self) then
  begin
    Exit(False);
  end;

  if (ModalResult in [mrOk, mrYes]) and ValidatesOnAccept and not ValidateAccept then
  begin
    Exit(False);
  end;

  Result := inherited ModalCloseQuery;
end;

constructor TCustomForm.CreateNew(AOwner: TComponent; Dummy: Integer);
begin
  { 주의: 테마 옵저버 등록을 여기서 하지 않는다 — InitializeNewForm 에서 한다.
    Delphi 의 TCustomWinForm.Create 는 <b>CreateNew 를 호출하지 않고</b>
    InitializeNewForm 을 직접 부른다(Vcl.WinForms.pas). CreateNew 는 .dfm 없는 폼을
    코드로만 만들 때 쓰는 경로다. 그래서 여기에 등록을 두면 <b>.dfm 을 가진 모든 폼</b>
    (=사실상 전부)이 테마 변경 통지를 못 받는다. }
  inherited;

  { 주의: <b>여기서 DPI 를 맞춘다.</b> VCL 의 <c>TCustomWinForm.CreateNew</c> 는
    <c>ScaleForCurrentDPI</c> 를 <b>부르지 않는다</b> — 그것을 부르는 것은
    <c>CreateScaledNew</c> 뿐이다. 그래서 코드로 만든 폼은 <c>CurrentPPI</c> 가
    <b>96 에 머문다</b>.

    주의: 그런데 <b>글꼴은 96 이 아니다</b>. <c>Font.PixelsPerInch</c> 는
    화면 DPI(150%면 144)라, <c>MulDiv(AValue, CurrentPPI, 96)</c> 로 잡은 칸은
    <b>1배</b>인데 그 안에 그려지는 글자만 <b>1.5배</b>가 된다 — 글자가 칸을 넘치고
    목록은 아래쪽이 잘린다(150% 에서 6항목 중 3개만 보인다).

    주의: <c>.dfm</c> 을 가진 폼은 이 경로로 오지 않는다(스트리밍이 <c>PixelsPerInch</c>
    로 이미 맞춘다). 여기 두어도 그쪽에는 영향이 없다.

    주의: <b>창 크기도 함께 올라가게 <c>sfWidth</c>/<c>sfHeight</c> 를 뺀다.</b> 코드로 <c>Width</c>·
    <c>Height</c>·<c>Left</c> 를 한 번이라도 대입하면 VCL 이 이 플래그를 세우는데, 그 상태의
    <c>ScaleForPPIRect</c> 는 <b>.dfm 전용 필드 <c>FClientWidth</c>(코드 폼에서는 0)</b> 로 창 크기를
    계산하려다 <b>건너뛴다</b> — 자식만 커지고 창은 96 크기로 남아 오른쪽·아래가 잘린다.
    플래그를 빼면
    VCL 이 <b>지금의 <c>ClientWidth</c>/<c>ClientHeight</c></b> 를 올리는 분기로 간다. }
  ScalingFlags := ScalingFlags - [sfWidth, sfHeight];
  ScaleForCurrentDPI;

  { CreateCommands(가상)는 여기서 부르지 않는다 — 파생 생성자가 필드를 채우기 <앞>이다. AfterConstruction 이 부른다. }
end;

function TCustomForm.UIAAutomationId: string;
begin
  // 미지정이면 빈 문자열 — 프로바이더가 컴포넌트 Name 으로 폴백한다.
  Result := FAutomationId;
end;

/// <summary>
///   UIA 가 창의 루트 프로바이더를 요청하면 <see cref="TUIAFormProvider"/> 를 돌려준다.
///   그 프로바이더는 AutomationId 만 노출하고 나머지 속성·패턴은 OS 기본 창 프로바이더에
///   위임하므로, 캡션·ControlType(Window)·자식 트리는 그대로 유지된다.
/// </summary>
procedure TCustomForm.WMGetObject(var AMessage: TMessage);
begin
  // 소멸 중 가드·루트 판별·프로바이더 생성은 전부 TUIAHost 안에 있다.
  // 폼은 컨트롤 루트가 아니라 TUIAFormProvider 를 쓰므로 클래스를 명시한다.
  { 창 없는 컨트롤을 올린 폼(찾기·바꾸기 같은 대화상자)은 플랫폼의 UIA 트리(Vcl.Automation)가 먼저 답한다 — 이 폼의
    창에는 자식 창이 없어, OS 기본 프로바이더에 맡기면 창 하나만 보인다. }
  var LResult: NativeInt := 0;
  if Assigned(AutomationGetObject) and AutomationGetObject(Self, AMessage.WParam, AMessage.LParam, LResult) then
  begin
    AMessage.Result := LResult;
  end
  else
  if not FUIAHost.HandleGetObject(Self, AMessage, TUIAFormProvider) then
  begin
    inherited;
  end;
end;

destructor TCustomForm.Destroy;
begin
  FreeAndNil(FScrollContent);
  FreeAndNil(FFieldKeys);

  { MDI 자식: 틀이 먼저 간다 — 작업 영역이 다음 창을 활성으로 만든다 }
  if Assigned(FMdiFrame) then
  begin
    var LFrame := FMdiFrame;
    FMdiFrame := nil;
    LFrame.Free;
  end;

  { UIA 프로바이더 무효화 — 폼이 사라진 뒤 UIA 클라이언트가 죽은 폼을 통해 접근하는 것을 막는다.
    프로바이더 객체는 UIA 가 참조를 놓을 때 RC 로 해제된다(여기서 Free 하지 않는다).
    주의: TUIAHost.Release 가 UiaDisconnectProvider(SendMessage 컨텍스트 가드 포함)까지 부른다 —
    다른 유닛들과 같은 길이다. }
  FUIAHost.Release;

  { 링크 레지스트리에서 해제. 디자인 상태인지는 묻지 않는다 — 만든 뒤에 디자인 상태가 된 폼(폼 디자이너의 폼)은
    생성자에서 이미 등록되어 있어, 여기서 빼지 않으면 사라진 폼의 주소가 남는다 }
  TLinkManager.Unregister(Self);

  FreeAndNil(FDispatcher);

  { PositionKey 가 설정돼 있으면 닫힐 때 자동 저장 }
  if FPositionKey <> '' then
  try
    SaveWindowPosition;
  except
    // 창 닫힘 중 위치 저장 실패(레지스트리/설정 접근 오류 등)는 무시 — 닫기를 막지 않는다(비필수).
  end;
  UnregisterThemeObserver(Self);
  if FBgBrush <> 0 then
  begin
    DeleteObject(FBgBrush);
    FBgBrush := 0;
  end;

  if FBorderBrush <> 0 then
  begin
    DeleteObject(FBorderBrush);
    FBorderBrush := 0;
  end;

  { 작업 영역은 컴포넌트와 함께 뒤에 풀린다 — 그때까지 풀린 그림을 가리키지 않게 }
  if Assigned(FMdiClient) then
    FMdiClient.Background := nil;

  inherited;

  FreeAndNil(FMdiBackground);
  FreeAndNil(FCaptionButtons);
  FreeAndNil(FCommands);
  FreeAndNil(FValidator);
  FreeAndNil(FScopeSheet);
  FreeAndNil(FHorzScrollBar);
  FreeAndNil(FVertScrollBar);
end;

procedure TCustomForm.UpdateScrolling;
begin
  { MDI 메인 폼의 내용은 자식 창들의 작업 영역이고, 그것은 스스로 굴러간다 }
  var LScrolls := AutoScroll and FFormFileDone and (FormStyle <> fsMDIForm) and
    (ComponentState * [csDesigning, csDestroying] = []) and not FormDesignActive;

  if LScrolls and not Assigned(FScrollContent) then
  begin
    FScrollContent := TFormScrollContent.Create(Self, FPanelMain);
    FScrollContent.Start(GetHorzScrollBar, GetVertScrollBar);
  end
  else
  if not LScrolls then
  begin
    FreeAndNil(FScrollContent);
  end;
end;

procedure TCustomForm.SetAutoScroll(AValue: Boolean);
begin
  inherited;

  UpdateScrolling;
end;

procedure TCustomForm.FormFileApplied(ASizeFromFile: Boolean);
begin
  inherited;

  FFormFileDone := True;
  UpdateScrolling;
end;

procedure TCustomForm.DoCreate;
begin
  { CreateNew 로 지은 폼에는 읽을 폼 파일이 없다 — 여기서, OnCreate 보다 먼저 스크롤을 시작한다 }
  if not FFormFileDone then
  begin
    FFormFileDone := True;
    UpdateScrolling;
  end;

  inherited;
end;

function TCustomForm.DoMouseWheel(AShift: TShiftState; AWheelDelta: Integer; AMousePos: TPoint): Boolean;
begin
  Result := inherited DoMouseWheel(AShift, AWheelDelta, AMousePos);
  if not Result and Assigned(FScrollContent) then
  begin
    Result := FScrollContent.Wheel(AShift, AWheelDelta);
  end;
end;

procedure TCustomForm.MouseMove(AShift: TShiftState; AX, AY: Integer);
begin
  { 막대를 끄는 동안의 마우스는 폼의 것이 아니다 }
  if not Assigned(FScrollContent) or not FScrollContent.DragMove(AShift, AX, AY) then
  begin
    inherited;
  end;
end;

procedure TCustomForm.MouseUp(AButton: TMouseButton; AShift: TShiftState; AX, AY: Integer);
begin
  if not Assigned(FScrollContent) or not FScrollContent.DragEnd(AButton, AShift, AX, AY) then
  begin
    inherited;
  end;
end;

procedure TCustomForm.ScrollInView(AControl: Vcl.Base.Controls.TControl);
begin
  if Assigned(FScrollContent) then
  begin
    FScrollContent.ScrollInView(AControl);
  end;
end;

function TCustomForm.GetHorzScrollBar: TControlScrollBar;
begin
  if not Assigned(FHorzScrollBar) then
  begin
    FHorzScrollBar := TControlScrollBar.Create(nil, False);
  end;

  Result := FHorzScrollBar;
end;

function TCustomForm.GetVertScrollBar: TControlScrollBar;
begin
  if not Assigned(FVertScrollBar) then
  begin
    FVertScrollBar := TControlScrollBar.Create(nil, True);
  end;

  Result := FVertScrollBar;
end;

procedure TCustomForm.SetHorzScrollBar(AValue: TControlScrollBar);
begin
  GetHorzScrollBar.Assign(AValue);
end;

procedure TCustomForm.SetVertScrollBar(AValue: TControlScrollBar);
begin
  GetVertScrollBar.Assign(AValue);
end;

function TCustomForm.AddControl<T>(const AName, AText: string;
  AX, AY, AW, AH: Integer): T;
begin
  var LCtl := TControlClass(GetTypeData(TypeInfo(T))^.ClassType).Create(Self);
  Result := T(LCtl);

  if AName <> '' then
  begin
    { 이름 충돌은 화면에 붙기 전에 드러나는 편이 낫다 — Parent 보다 먼저 건다. }
    LCtl.Name := AName;
  end;

  LCtl.Parent := Self;   { 주의: Parent 를 가장 먼저 — 핸들이 필요한 호출이 그 뒤에 온다 }
  LCtl.SetBounds(Sc(AX), Sc(AY), Sc(AW), Sc(AH));

  ApplyDisplayText(LCtl, AText);
end;

function TCustomForm.AddControl<T>(const AName, AText: string;
  AAlign: TAlign): T;
begin
  var LCtl := TControlClass(GetTypeData(TypeInfo(T))^.ClassType).Create(Self);
  Result := T(LCtl);

  if AName <> '' then
  begin
    LCtl.Name := AName;
  end;

  LCtl.Parent := Self;
  LCtl.Align := AAlign;

  ApplyDisplayText(LCtl, AText);
end;

function TCustomForm.Sc(AValue: Integer): Integer;
begin
  Result := ScaleToPPI(AValue, FCurrentPPI);
end;

function TCustomForm.Sc(AValue: Single): Single;
begin
  Result := ScaleToPPI(AValue, FCurrentPPI);
end;

function TCustomForm.ScopeDensity: TDensity;
begin
  Result := FDensity;
end;

procedure TCustomForm.SetFocus;
begin
  { VCL 은 숨김·비활성 폼에 SetFocus 하면 EInvalidOperation 을 던진다.
    포커스는 편의 동작이라 실패가 예외일 이유가 없다 — 못 주면 안 준다.
    (디자이너 폼은 Visible 이 False 여도 핸들이 있어 VCL 도 예외로 두지 않는다.) }
  if not (Visible and Enabled) and
     not ((csDesigning in ComponentState) and HandleAllocated) then
  begin
    Exit;
  end;

  inherited SetFocus;
end;

procedure TCustomForm.SetDensity(const AValue: TDensity);
begin
  if FDensity = AValue then
  begin
    Exit;
  end;

  FDensity := AValue;
  UpdateDensity;
  Invalidate;
end;

procedure TCustomForm.UpdateDensity;
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  var LExplicit := False;
  ResolveDensity(Self, LExplicit);

  { 주의: 아무도 지정하지 않았으면 아무것도 하지 않는다. 기존 폼 무회귀의 핵심. }
  if not LExplicit then
  begin
    Exit;
  end;

  { 자식에게 전파 — 자신이 cdDefault 인 자식만 갱신한다. 자기 밀도를 명시한
    자식은 부모가 바뀌어도 그대로 둔다.
    주의: 자식의 Density 를 대입하지 않고 UpdateDensity 를 부른다. 대입하면 자식이
    '스스로 지정한' 상태가 되어 나중에 폼 밀도를 바꿔도 따라오지 않는다.
    주의: 손자 이하까지 닿아야 하므로 PropagateDensity 를 이어서 부른다(F1) — 폼은
    TCustomControl 이 아니라 이 루프 자체를 재귀할 수 없어, 직계 자식부터는
    TCustomControl.PropagateDensity 에 위임한다. }
  for var I := 0 to ControlCount - 1 do
  begin
    if Controls[I] is TCustomControl then
    begin
      var LChild := TCustomControl(Controls[I]);
      if LChild.Density = cdDefault then
      begin
        LChild.UpdateDensity;
        LChild.PropagateDensity;
      end;
    end;
  end;
end;

procedure TCustomForm.LoadWindowPosition;

  { 저장된 자리의 <b>캡션</b>이 지금 모니터 배치에서 잡히는지 확인한다. 아니면 가장 가까운 모니터 안으로 —
    그 모니터가 빠졌으면 가운데로. 주의: 1px 만 걸쳐도 「있다」고 보면 캡션이 화면 밖인 창이 그대로 뜬다. }
  procedure ClampToMonitor(var ALeft, ATop: Integer; AWidth, AHeight: Integer);
  begin
    var LRect := Bounds(ALeft, ATop, AWidth, AHeight);
    FitRectToScreen(LRect, GetSystemMetrics(SM_CYCAPTION), ONSCREEN_MIN_GRAB_96);
    ALeft := LRect.Left;
    ATop := LRect.Top;
  end;

  { 설계한 크기가 이 모니터의 작업 영역보다 크면 줄인다 — 가운데로 놓을 때 캡션이 화면 위로 나간다. }
  procedure ShrinkToWorkArea;
  begin
    var LWindow: TRect;
    GetWindowRect(FHandle, LWindow);
    var LArea := Screen.MonitorFromWindow(FHandle).WorkareaRect;
    if (LWindow.Width <= LArea.Width) and (LWindow.Height <= LArea.Height) or Application.Unattended then
    begin
      Exit;
    end;

    var LWidth := Min(LWindow.Width, LArea.Width);
    var LHeight := Min(LWindow.Height, LArea.Height);
    SetWindowPos(FHandle, 0, EnsureRange(LWindow.Left, LArea.Left, LArea.Right - LWidth),
      EnsureRange(LWindow.Top, LArea.Top, LArea.Bottom - LHeight), LWidth, LHeight, SWP_NOZORDER or SWP_NOACTIVATE);
  end;

var
  LState: TWindowState;
  LL, LT, LW, LH: Integer;
begin
  if FPositionKey = '' then
  begin
    Exit;
  end;

  { 창 자리는 설정 파일이 아니라 창 상태(TAppInfo.Paths.Data\state.json, TForm.RememberState 와 같은 곳)에 둔다. }
  if not ReadWindowState(TAppInfo.Paths, FPositionKey, LState) then
  begin
    { 저장된 것이 없다 — 폼 파일의 크기와 StartPosition 대로 연다. 크기를 한 번도 정하지 않은 폼(코드로만 지은 창)은
      TForm 의 처음 크기라 업무 창으로는 작다. }
    if (Width = 640) and (Height = 420) then
    begin
      SetBounds(Left, Top, 1200, 800);
    end;

    if not Assigned(Parent) then
    begin
      { 창을 만들면 시스템 캡션 높이가 더해진다 — 이 폼은 캡션을 안쪽에 그리므로 정한 크기로 되돌린다. }
      var LFormWidth := Width;
      var LFormHeight := Height;
      HandleNeeded;
      SetBounds(Left, Top, LFormWidth, LFormHeight);
      ShrinkToWorkArea;
    end;

    Exit;
  end;

  LL := LState.Left;
  LT := LState.Top;
  LW := LState.Width;
  LH := LState.Height;
  if LW < 200 then
  begin
    LW := 200;
  end;

  if LH < 150 then
  begin
    LH := 150;
  end;

  ClampToMonitor(LL, LT, LW, LH);
  Position := poDesigned;
  if Assigned(Parent) then
    Exit;

  { 주의: 저장한 폭·높이는 <b>창 전체</b>의 픽셀이고 폼의 Width·Height 는 배율 없는 클라이언트 크기다. 그대로 넣으면 여닫을
    때마다 창이 테두리·캡션만큼 커진다 — 창에 바로 준다. 먼저 옮겨야 배율이 그 모니터의 것이 된다. }
  HandleNeeded;
  SetWindowPos(FHandle, 0, LL, LT, 0, 0, SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  var LDpi := Integer(GetDpiForWindow(FHandle));
  if (LState.Dpi > 0) and (LDpi > 0) and (LDpi <> LState.Dpi) then
  begin
    LW := MulDiv(LW, LDpi, LState.Dpi);
    LH := MulDiv(LH, LDpi, LState.Dpi);
  end;
  SetWindowPos(FHandle, 0, LL, LT, LW, LH, SWP_NOZORDER or SWP_NOACTIVATE);
  if LState.Maximized then
    WindowState := wsMaximized;
end;

procedure TCustomForm.SaveWindowPosition;
var
  LPlacement: TWindowPlacement;
  LNormalLeft, LNormalTop, LNormalWidth, LNormalHeight: Integer;
begin
  if FPositionKey = '' then
  begin
    Exit;
  end;

  if WindowState = wsMinimized then
  begin
    Exit;
  end;

  LNormalLeft := Left;
  LNormalTop := Top;
  LNormalWidth := Width;
  LNormalHeight := Height;
  if HandleAllocated then
  begin
    LPlacement.length := SizeOf(TWindowPlacement);
    if GetWindowPlacement(Handle, @LPlacement) then
    begin
      { 주의: rcNormalPosition 은 작업 영역 좌표다(도구 창 제외) — 화면 좌표로 바꿔 둬야 읽을 때 Left·Top 에 그대로
        넣을 수 있다(WorkspaceToScreen 참조). }
      if (GetWindowLong(Handle, GWL_EXSTYLE) and WS_EX_TOOLWINDOW) = 0 then
      begin
        var LMonInfo: TMonitorInfo;
        LMonInfo.cbSize := SizeOf(LMonInfo);
        if GetMonitorInfo(MonitorFromWindow(Handle, MONITOR_DEFAULTTONEAREST), @LMonInfo) then
        begin
          LPlacement.rcNormalPosition := WorkspaceToScreen(LPlacement.rcNormalPosition, LMonInfo.rcWork,
            LMonInfo.rcMonitor);
        end;
      end;

      LNormalLeft := LPlacement.rcNormalPosition.Left;
      LNormalTop := LPlacement.rcNormalPosition.Top;
      LNormalWidth := LPlacement.rcNormalPosition.Right - LPlacement.rcNormalPosition.Left;
      LNormalHeight := LPlacement.rcNormalPosition.Bottom - LPlacement.rcNormalPosition.Top;
    end;
  end;

  var LState := Default(TWindowState);
  LState.Left := LNormalLeft;
  LState.Top := LNormalTop;
  LState.Width := LNormalWidth;
  LState.Height := LNormalHeight;
  LState.Dpi := if HandleAllocated then Integer(GetDpiForWindow(Handle)) else 96;
  LState.Maximized := WindowState = wsMaximized;
  WriteWindowState(TAppInfo.Paths, FPositionKey, LState);
end;

procedure TCustomForm.InitializeNewForm;
begin
  inherited;

  { 테마 변경 옵저버 등록 — <b>양쪽 생성 경로가 모두 지나는 유일한 지점</b>이다.
    (Create → InitializeNewForm, CreateNew → inherited → InitializeNewForm) }
  RegisterThemeObserver(Self);

  { 폼 파일을 읽기 전에 있어야 한다. 두 생성 경로가 모두 여기를 지난다 }
  FCommands := TCommandManager.Create(Self);

  FPrintScale := poProportional;
  GiveFont(SLang('system.font'), 9);
  Position := poDesigned;
  { 켜야 스크롤한다. 막대는 스스로 그린다 — 시스템 스크롤바의 번쩍임이 없다(CreateParams 의 WS_SCROLL 제거와 함께). }
  AutoScroll := False;
  FCaptionBarHeight := CAPTION_BAR_H_DEFAULT;
  FMdiOptions := [mdoIconsFollowResize];
  FZoomPercent := 100;

  { 첫 페인트 전에 폼 배경을 현재 테마 색으로 미리 지정 — 흰색 플래시 방지.
    ApplyFormTheme 은 Handle 생성 이후에야 호출된다. }
  DoubleBuffered := True;
  FEdgeColor := Theme('window.border');

  { 설정 팝업 섹션 기본값 — 모두 표시 }
  FCaptionSettingsSections := [cssThemes, cssLanguages, cssSettings];

  { 커스텀 버튼 컬렉션 — frameless BuildFramelessUI 또는 OS NC 렌더가 주입/렌더 }
  if FCaptionButtons = nil then
  begin
    FCaptionButtons := TCaptionButtonItems.Create(Self);
  end;

  { 링크 통신 초기화 — 명령 디스패처/요청·응답 백 + 전역 레지스트리 등록 }
  FDispatcher := TLinkDispatcher.Create;
  FErrorCode := 0;
  FRequest := TValueObject.Create;
  FResponse := TValueObject.Create;

  if not (csDesigning in ComponentState) then
    TLinkManager.Register(Self);
end;

procedure TCustomForm.AddCommand(const ACommand: string; const AProc: TLinkProc);
begin
  FDispatcher.Add(ACommand, AProc);
end;

procedure TCustomForm.DispatchCaptionButton(AItem: TCaptionButtonItem);
begin
  if AItem = nil then
  begin
    Exit;
  end;

  // DropdownMenu 가 연결되면 Action 무관하게 자동으로 드롭다운으로 동작한다.
  if Assigned(AItem.DropdownMenu) then
  begin
    var LPt: TPoint;

    if not TryCaptionButtonScreenPos(AItem, LPt) then
    begin
      Exit;
    end;

    AItem.DropdownMenu.Popup(LPt.X, LPt.Y);
    Exit;
  end;

  case AItem.Action of
    caCustom:
      begin
        AItem.InvokeClick;
      end;

    caSettings:
      begin
        var LPt: TPoint;

        if not TryCaptionButtonScreenPos(AItem, LPt) then
        begin
          Exit;
        end;

        { 절마다 CaptionSettingsSections 를 따른다. cssLanguages 를 빼는 것은 언어를 다시 시작해야
          반영하는 앱에서 그 자리 즉시 전환 행이 흐름과 어긋나지 않게 할 때다.
          cssSettings 는 액션 캡션 표시 여부에 영향.

          주의: <b>핸들러가 없으면 그 줄을 내지 않는다</b>. 이 줄이 하는 일은
          FOnCaptionSettings 를 부르는 것 하나뿐이라, 앱이 그것을 걸지 않았으면 눌러도
          <b>아무 일도 일어나지 않는다</b> — 그런데 화면에는 멀쩡한 명령으로 보인다.
          기본값이 [cssThemes, cssLanguages, cssSettings] 라, 거르지 않으면 캡션에 설정 버튼을 다는
          모든 앱이 자동으로 이 죽은 줄을 얻는다. }
        var LActionCaption := '';
        if (cssSettings in FCaptionSettingsSections) and Assigned(FOnCaptionSettings) then
        begin
          LActionCaption := SLangDef('settings.title', '환경설정') + '...';
        end;

        var LActionClicked: Boolean;
        TThemeSelector.Execute(LPt.X, LPt.Y, LActionClicked, LActionCaption, FCaptionThemeNames,
          cssLanguages in FCaptionSettingsSections, FOnCaptionLanguage, FCaptionLanguage,
          cssThemes in FCaptionSettingsSections);

        if LActionClicked and Assigned(FOnCaptionSettings) then
        begin
          FOnCaptionSettings(Self);
        end;
      end;

    caStayOnTop:
      begin
        if FormStyle = fsStayOnTop then
        begin
          FormStyle := fsNormal;
        end
        else
        begin
          FormStyle := fsStayOnTop;
        end;

        AItem.FPressed := FormStyle = fsStayOnTop;
        InvalidateCaptionBar;
      end;
  end;
end;

function TCustomForm.TryCaptionButtonScreenPos(AItem: TCaptionButtonItem; out APos: TPoint): Boolean;
begin
  { 기본: 캡션 버튼 미지원(파생이 override). }
  APos := Point(0, 0);
  Result := False;
end;

procedure TCustomForm.InvalidateCaptionBar;
begin
  { 기본: no-op(파생이 override). }
end;

procedure TCustomForm.SetCaptionBarHeight(AValue: Integer);
begin
  FCaptionBarHeight := Max(0, AValue);
end;

procedure TCustomForm.SetCaptionStyleClass(const AValue: string);
begin
  { 기본: no-op(파생이 override). }
end;

procedure TCustomForm.LinkExecute(const ALink: ILink);
begin
  FDispatcher.Execute(ALink);
end;

function TCustomForm.GetGroupName: string;
begin
  Result := FGroupName;
end;

function TCustomForm.VoiceDescribe: string;
const
  { 주의: 소리로 들을 수 있는 한계다. 화면에 스무 줄이 보여도 그것을 다 읽으면 사람은
    앞부분을 잊는다 — 몇 개만 읽고 「외 N개」로 맺는 편이 실제로 전달된다. }
  VOICE_MAX_ITEMS = 5;

  { 목록·표·트리에서 <b>지금 눈에 보이는</b> 항목만 모은다. }
  function VisibleItems(const AAcc: IAccessibleControl; ACtl: TControl): string;
  begin
    Result := '';

    { 컨트롤의 화면 사각형 — 항목 Bounds 가 스크린 좌표라 같은 자로 잰다. }
    var LOrigin := ACtl.ClientToScreen(Point(0, 0));
    var LArea := TRect.Create(LOrigin.X, LOrigin.Y,
      LOrigin.X + ACtl.Width, LOrigin.Y + ACtl.Height);

    var LShown := 0;
    var LTotal := 0;

    for var LEl in AAcc.UIAElements do
    begin
      if UIARoleIsDecorative(LEl.Role) or (LEl.Name = '') then
      begin
        Continue;
      end;

      { 주의: <b>보이는 것만</b> 센다. UIAElements 는 항목이 적으면 전부 내놓는데(접근성 쪽에는
        그것이 옳다 — 스크롤 밖 항목도 골라야 하므로), 소리로는 <b>지금 화면에 있는 것</b>만
        말해야 사람이 눈으로 대조할 수 있다. 위치를 못 내는 항목(닫힌 콤보 등)은 뺀다. }
      if LEl.Bounds.IsEmpty or not LArea.IntersectsWith(LEl.Bounds) then
      begin
        Continue;
      end;

      Inc(LTotal);
      if LShown >= VOICE_MAX_ITEMS then
      begin
        Continue;
      end;

      if Result <> '' then
      begin
        Result := Result + ', ';
      end;

      Result := Result + LEl.Name;
      Inc(LShown);
    end;

    if LTotal > LShown then
    begin
      Result := Result + SRes(@SFormAccMoreItemsFormat, [LTotal - LShown]);
    end;
  end;

  { 자식을 훑어 「이름: 값」을 모은다. 컨테이너 안쪽까지 내려간다. }
  procedure Walk(AParent: TWinControl; ABuilder: TStringBuilder);
  var
    LAcc: IAccessibleControl;
  begin
    for var I := 0 to AParent.ControlCount - 1 do
    begin
      var LChild := AParent.Controls[I];

      if LChild is TWinControl then
      begin
        Walk(TWinControl(LChild), ABuilder);
      end;

      if not (LChild is TCustomControl) then
      begin
        Continue;
      end;

      var LCtl := TCustomControl(LChild);
      if not LCtl.Visible then
      begin
        Continue;
      end;

      { 주의: 목록·표·트리는 <b>내용이 곧 화면</b>이다 — 이름만 읽으면 무엇이 들어 있는지
        전해지지 않는다. AgentField 를 지정하지 않았어도 읽는다(지정했으면 아래에서
        「고른 값」으로 읽으므로 그쪽이 우선이다).

        주의: <b>격자(urDataGrid)는 일부러 뺐다.</b> 그쪽 UIAElements 는 <b>셀</b> 단위라
        하나씩 읽으면 「홍길동, 30, 서울, 김철수, 25, 부산…」처럼 <b>어느 값이 어느 열인지
        알 수 없는 나열</b>이 된다. 격자를 소리로 읽으려면 행을 「이름 홍길동, 나이 30」
        처럼 <b>열 이름과 짝지어 조립</b>해야 하고, 그것은 이 자리가 아니라 격자가 할 일이다. }
      if (LCtl.AgentField = '') and Supports(LCtl, IAccessibleControl, LAcc) and
         (LAcc.UIARole in [urList, urTable, urTree]) then
      begin
        var LItems := VisibleItems(LAcc, LCtl);
        if LItems <> '' then
        begin
          var LTitle := LAcc.UIAName;
          if LTitle = '' then
          begin
            LTitle := LCtl.Name;
          end;

          ABuilder.Append(LTitle).Append(': ').Append(LItems).Append('. ');
        end;

        Continue;
      end;

      { 주의: AgentField 가 있는 칸만 읽는다 — 화면의 모든 컨트롤을 읽으면 단추·구분선까지
        나열되어 <b>소리로는 아무것도 전해지지 않는다</b>. }
      if LCtl.AgentField = '' then
      begin
        Continue;
      end;

      var LValue := '';
      if Supports(LCtl, IAccessibleControl, LAcc) then
      begin
        { 주의: UIAValue 를 직접 읽으면 안 된다 — 값(Value) 패턴은 글상자 계열만 쓴다.
          체크상자·목록·라디오는 그것이 <b>언제나 빈 문자열</b>이라 「흡연: 비어 있음」
          으로 읽힌다. 갈래에 맞게 읽는 것은 UIAReadValue 가 안다. }
        LValue := UIAReadValue(LAcc);
      end;

      { 참·거짓은 그대로 읽으면 「true」가 된다 — 소리로 들을 말로 바꾼다. }
      if SameText(LValue, 'true') then
      begin
        LValue := SRes(@SCommonYes);
      end
      else
      if SameText(LValue, 'false') then
      begin
        LValue := SRes(@SFormAccValueNo);
      end;

      if LValue = '' then
      begin
        LValue := SRes(@SFormAccValueEmpty);
      end;

      ABuilder.Append(LCtl.AgentField).Append(': ').Append(LValue).Append('. ');
    end;
  end;

begin
  var LBuilder := TStringBuilder.Create;
  try
    if Caption <> '' then
    begin
      LBuilder.Append(Caption).Append('. ');
    end;

    Walk(Self, LBuilder);
    Result := LBuilder.ToString.Trim;
  finally
    LBuilder.Free;
  end;
end;

function TCustomForm.VoiceApply(const AText: string): Boolean;
var
  LTarget: IVoiceTarget;
begin
  Result := False;

  { 주의: 이름이 아니라 <b>인터페이스로</b> 찾는다. TFormAgent 는 FBAgent 에 있고 이 유닛은
    FBControls 다 — 이름으로 알면 컨트롤을 쓰는 모든 앱이 AI 를 끌고 다니게 된다.

    주의: <b>TFormAgent 는 여기 걸리지 않는다</b>. 이 자리가 받는 것은
    <b>받아쓴 글</b>이고 그쪽이 받는 것은 <b>JSON</b> 이다 — 글을 JSON 으로 바꾸는 것은
    AI 의 일이라 FBAgent 가 하지 않는다(그 계층은 AI 를 모른다).
    폼 채우기 연동인지는 <c>TFormAgent.Find(폼)</c> 으로 판정한다.
    여기서 False 가 나오는 것은 「이 화면은 받아쓴 글을 그대로 다룰 수 없다」는 뜻이고,
    그것이 정직한 답이다 — 부르는 쪽이 사용자에게 되물을 수 있다. }
  for var I := 0 to ComponentCount - 1 do
  begin
    if not Supports(Components[I], IVoiceTarget, LTarget) then
    begin
      Continue;
    end;

    { 자기 자신은 건너뛴다 — 폼도 이 인터페이스를 구현하므로 그냥 두면 무한재귀다. }
    if Components[I] = Self then
    begin
      Continue;
    end;

    if LTarget.VoiceApply(AText) then
    begin
      Exit(True);
    end;
  end;
end;

function TCustomForm.GetLinkName: string;
begin
  { 지정하지 않았으면 클래스 이름에서 'T' 를 뗀 것. 주의: 같은 폼을 여러 벌 띄우면 이름이
    겹치는데, 레지스트리가 이름 하나에 여럿을 담으므로 브로드캐스트는 전부에게 간다.
    <b>특정 창 하나</b>를 Send 로 지목하려면 LinkName 을 창마다 다르게 준다. }
  if FLinkName <> '' then
  begin
    Exit(FLinkName);
  end;

  Result := ClassName.Substring(1);
end;

procedure TCustomForm.SetLinkName(const AValue: string);
begin
  if FLinkName = AValue then
  begin
    Exit;
  end;

  { 주의: <b>옛 이름으로 등록을 먼저 뺀다.</b> 이름을 바꾼 뒤에 빼면 레지스트리가 새 키를 찾아
    엉뚱한 곳을 뒤지고, 옛 키에는 죽은 참조가 남는다. }
  TLinkManager.Unregister(Self);

  FLinkName := AValue;

  { 디자인 중인 폼은 등록하지 않는다(생성자와 같다) }
  if not (csDesigning in ComponentState) then
  begin
    TLinkManager.Register(Self);
  end;
end;

procedure TCustomForm.SetZoomPercent(AValue: Integer);
begin
  { 극단값은 레이아웃이 무너지므로 제한한다. }
  if AValue < 25 then
  begin
    AValue := 25;
  end;

  if AValue > 400 then
  begin
    AValue := 400;
  end;

  if FZoomPercent = AValue then
  begin
    Exit;
  end;

  var LOld := FZoomPercent;
  FZoomPercent := AValue;

  if not HandleAllocated then
  begin
    Exit;   // 핸들 생성 전이면 값만 보관 — 생성 후 첫 스케일은 VCL 이 처리한다
  end;

  { ScaleBy 가 자식 전체에 ChangeScale 을 전파한다. 정수비(신/구)로 넘겨야
    반복 호출에서 오차가 누적되지 않는다. }
  DisableAlign;
  try
    ScaleBy(AValue, LOld);
  finally
    EnableAlign;
  end;

  Invalidate;
end;

procedure TCustomForm.SetGroupName(const AValue: string);
begin
  FGroupName := AValue;
end;

function TCustomForm.ResolvedStyle(AState: TControlStyleState): TResolvedStyle;
begin
  // 디자인 시점이면 전역 디자인 스타일시트를 1회 로드(디자이너 WYSIWYG).
  // 런타임에는 호출되지 않아 회귀가 없다.
  if csDesigning in ComponentState then
  begin
    TStyleManager.Instance.EnsureDesignLoaded;
  end;

  // 폼 자신의 box 도 폼-로컬 시트를 전역 위에 캐스케이드(is-a — 서브 다이얼로그에도 적용)
  Result := TStyleManager.Instance.Resolve(ClassType, FStyleClass, AState,
    FScopeSheet, FScopeStyleGen);
end;

function TCustomForm.ResolvedPartStyle(const APart: string; AState: TControlStyleState): TResolvedStyle;
begin
  // 디자인 시점 1회 로드 — ResolvedStyle 과 동일 이유(위 참조).
  if csDesigning in ComponentState then
  begin
    TStyleManager.Instance.EnsureDesignLoaded;
  end;

  Result := TStyleManager.Instance.Resolve(ClassType, FStyleClass, AState,
    FScopeSheet, FScopeStyleGen, APart);
end;

function TCustomForm.ScopeStyleGen: Integer;
begin
  Result := FScopeStyleGen;
end;

function TCustomForm.ScopeStyleSheet: TStyleSheet;
begin
  Result := FScopeSheet;
end;

procedure TCustomForm.LoadStyleSheet(const APath: string);
begin
  if not TFile.Exists(APath) then
  begin
    Exit;
  end;

  SetStyleSheet(TFile.ReadAllText(APath));
end;

procedure TCustomForm.SetStyleSheet(const AValue: string);
begin
  if FStyleSheetText = AValue then
  begin
    Exit;
  end;

  FStyleSheetText := AValue;

  { 폼-로컬 시트 교체 — 빈 문자열이면 시트 해제 }
  if AValue = '' then
  begin
    FreeAndNil(FScopeSheet);
  end
  else
  begin
    if FScopeSheet = nil then
    begin
      FScopeSheet := TStyleSheet.Create;
    end;

    FScopeSheet.Parse(AValue);
  end;

  { 세대 증가 → Resolve 캐시 키 분리. 전역 시퀀스에서 받아 폼 간 충돌도 방지 }
  FScopeStyleGen := NextScopeStyleGen;

  { 소멸 중에는 재적용/재그리기 생략 — 디자인 시점(핸들 미생성)에도 안전하게 }
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  { 폼 + 자식 컨트롤 재적용/재그리기 }
  InvalidateCaptionBar;

  if FPanelMain <> nil then
  begin
    ApplyFormTheme;
  end;

  Invalidate;
end;

procedure TCustomForm.SetStyleClass(const AValue: string);
begin
  if FStyleClass = AValue then
  begin
    Exit;
  end;

  FStyleClass := AValue;

  { 캐션바로 전파 → TCaptionBar.<class> 셀렉터로 캐션 제어 }
  SetCaptionStyleClass(AValue);

  { 콘텐츠 패널이 준비된 뒤에만 테마 재적용 — 빌드 전이면 ApplyFormTheme 에서 스킵 }
  if FPanelMain <> nil then
  begin
    ApplyFormTheme;
  end;
end;

function TCustomForm.ShowModalWithParams(const ARequest: System.Value.IValue): Integer;
begin
  if ARequest <> nil then
    FRequest := ARequest;

  Result := ShowModal;
end;

function TCustomForm.UsesNativeFrame: Boolean;
begin
  Result := False;
end;

{ DWM glass 를 클라이언트로 확장하지 않는다 — 확장하면 클라이언트 상단에 캡션 높이의 glass 띠가 비친다. 그림자는
  WS_THICKFRAME 의 DWM 표준 그림자가 준다 }
procedure TCustomForm.ResetGlassMargins;
var
  LMargins: TDwmMargins;
begin
  LMargins.LeftWidth := 0;
  LMargins.RightWidth := 0;
  LMargins.TopHeight := 0;
  LMargins.BottomHeight := 0;
  DwmExtendFrameIntoClientArea(Handle, LMargins);
end;

procedure TCustomForm.WMNCActivate(var AMessage: TWMNCActivate);
begin
  { 소유 팝업/메뉴가 포그라운드를 가져가면 Windows 가 캡션을 흐리게 그려 메뉴 여닫이마다 깜빡인다 — 팝업이 사는 동안
    active 를 유지한다(형제 TFramelessForm 과 같은 가드) }
  if UsesNativeFrame and not AMessage.Active and (HasActivePopup or HasActivePopupControl or HasActiveModalDialog) then
  begin
    AMessage.Active := True;
    AMessage.Result := DefWindowProc(Handle, WM_NCACTIVATE, 1, 0);
    Exit;
  end;

  inherited;
end;

procedure TCustomForm.WMNCCalcSize(var AMessage: TWMNCCalcSize);
begin
  { 제 제목 줄이 있는 창(bsDialog — EnsureDialogTitleBar)은 위쪽이 클라이언트다. OS 캡션까지 예약하면 두 겹이 된다 }
  if UsesNativeFrame and not Assigned(TitleBar) and AMessage.CalcValidRects then
  begin
    { OS 표준 NC 계산. 일반·최대화 모두 더 예약하지 않는다 — DefWindowProc 가 이미 프레임 + 캡션을 잡는다 }
    DefWindowProc(Handle, WM_NCCALCSIZE, WPARAM(AMessage.CalcValidRects), LPARAM(AMessage.CalcSize_Params));
    AMessage.Result := 0;
  end
  else
    inherited;
end;

procedure TCustomForm.WMDpiChanged(var AMessage: TWMDpi);
begin
  { VCL 가 FCurrentPPI 갱신 + 자식 스케일링 처리 }
  inherited;

  if not UsesNativeFrame or not HandleAllocated then
    Exit;

  { 프레임을 다시 짓는 동안 리셋된다; 캡션 높이도 새 DPI 로 다시 잡는다 }
  ResetGlassMargins;
  SetWindowPos(Handle, 0, 0, 0, 0, 0, SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
end;

procedure TCustomForm.CreateParams(var Params: TCreateParams);
begin
  inherited;
  { 리사이즈 시 자식 영역을 부모가 다시 칠하지 않도록 — 흰색 깜빡임 방지.
    자식 컨트롤이 자기 영역을 책임지고 그리므로 부모(폼)는 가려진 영역 스킵. }
  { 시스템 스크롤바 차단 — AutoScroll 도 막대를 스스로 그린다. WS_HSCROLL/WS_VSCROLL 을 제거해
    리사이즈 중 Realign 이 토글하는 두꺼운 시스템 스크롤바 번쩍임을 원천 제거한다. }
  Params.Style := (Params.Style or WS_CLIPCHILDREN) and not (WS_HSCROLL or WS_VSCROLL);
  {$IFDEF USE_COMPOSITED}
  { 자식 컨트롤 paint 를 메모리에서 합성 후 한 번에 화면 commit —
    다중 자식 영역의 마이크로 플리킹 제거. 입력 지연 가능성 있어 옵트인. }
  Params.ExStyle := Params.ExStyle or WS_EX_COMPOSITED;
  {$ENDIF}

  { a window with Windows' own caption }
  if not UsesNativeFrame or (BorderStyle = bsNone) then
    Exit;
  { 크기 조절과 최소·최대는 폼이 정한 대로(BorderStyle, BorderIcons) 바탕이 준다 }
  Params.Style := Params.Style or WS_CAPTION or WS_SYSMENU;
end;

procedure TCustomForm.WMUpdateUIState(var AMessage: TMessage);
begin
  inherited;

  { wParam 하위 = 동작(UIS_SET/CLEAR/INITIALIZE), 상위 = 대상 플래그.
    UISF_HIDEACCEL 을 <b>지우면</b> 밑줄을 보이라는 뜻이다(Alt 를 누른 순간). }
  if (HiWord(AMessage.WParam) and UISF_HIDEACCEL) = 0 then
  begin
    Exit;
  end;

  var LShow := ShowAccelerators;
  case LoWord(AMessage.WParam) of
    UIS_CLEAR:
      begin
        LShow := True;
      end;

    UIS_SET:
      begin
        LShow := False;
      end;
  end;

  if LShow = ShowAccelerators then
  begin
    Exit;
  end;

  ShowAccelerators := LShow;

  { 우리 컨트롤은 D2D 자체 렌더라 OS 가 대신 다시 그려 주지 않는다 — 자식까지 무효화한다. }
  if HandleAllocated then
  begin
    RedrawWindow(Handle, nil, 0, RDW_INVALIDATE or RDW_ALLCHILDREN);
  end;
end;

procedure TCustomForm.WMEraseBkgnd(var AMessage: TWMEraseBkgnd);
var
  LRect: TRect;
  LRGB: COLORREF;
begin
  { 리사이즈/이동 시 초당 수십~수백 회 호출 → CreateSolidBrush 매 호출은 GDI 핸들 풀 압박.
    색이 바뀐 경우에만 brush 를 재생성하고 캐시. Destroy 에서 정리. }
  if HandleAllocated then
  begin
    LRect := ClientRect;

    { 주의: <b>테두리 색이 아니라 <u>본문 바탕</u>으로 지운다</b>.
      <c>FEdgeColor</c> 는 <c>window.border</c> 다 — 콘텐츠 판 둘레 1px 을 테두리로 보이게 하려고
      쓰는 색이라 <b>라이트 테마에서도 짙은 회색</b>(#6F6F6F)이다. 창을 늘리면 새로 드러난
      자리가 그 색으로 한 번 칠해졌다가 곧 흰 본문이 덮으므로, 테두리 색으로 지우면 크기를 바꾸는 내내
      <b>짙은 띠가 번쩍인다</b>.
      주의: 본문 바탕(#FFFFFF)으로 지우면 그 띠가 <b>보이지 않는다</b> — 어차피 곧 그 색이 온다.
      주의: 1px 테두리는 그대로다: 그것은 콘텐츠 판이 <b>덜 차지한 자리</b>에 폼이 비쳐 보이는
      것인데, <c>Paint</c> 가 그 자리를 다시 그린다. 지우기 색은 <b>덮이기 전 한 순간</b>만
      보이는 값이다. }
    if Assigned(FPanelMain) then
    begin
      LRGB := ColorToRGB(FPanelMain.Color);
    end
    else
    begin
      LRGB := ColorToRGB(ColorForChildren);
    end;

    if (FBgBrush = 0) or (LRGB <> FBgBrushColor) then
    begin
      if FBgBrush <> 0 then
        DeleteObject(FBgBrush);
      FBgBrush := CreateSolidBrush(LRGB);
      FBgBrushColor := LRGB;
    end;
    FillRect(AMessage.DC, LRect, FBgBrush);

    { 주의: 테두리는 <b>다시 그린다</b> — 지우기 색을 본문 바탕으로 바꾼 탓에 1px 마진이 함께
      희어졌다. 프레임리스 폼의 좌·우·하 1px 이 그 자리다(Margins.SetBounds(1,0,1,1)). }
    if Assigned(FPanelMain) and (ColorToRGB(FEdgeColor) <> LRGB) then
    begin
      var LEdge := ColorToRGB(FEdgeColor);

      if (FBorderBrush = 0) or (LEdge <> FBorderBrushColor) then
      begin
        if FBorderBrush <> 0 then
        begin
          DeleteObject(FBorderBrush);
        end;

        FBorderBrush := CreateSolidBrush(LEdge);
        FBorderBrushColor := LEdge;
      end;

      Winapi.Windows.FrameRect(AMessage.DC, LRect, FBorderBrush);
    end;
  end;
  AMessage.Result := 1;  { 처리됨 — VCL 기본 동작 스킵 }
end;

procedure TCustomForm.CreateWnd;
begin
  inherited;

  { 주의: <b>창이 <u>처음부터</u> 배율이 다른 모니터에 만들어지면 <c>WM_DPICHANGED</c> 가 오지 않는다</b>
    (125% 모니터에서 켠 뒤 100% 모니터로 옮겨도 글꼴이 줄지 않는다). 폼은 핸들이 없을 때 주 모니터 배율로 지어지고(<c>CreateNew</c> 의
    <c>ScaleForCurrentDPI</c>), 저장된 창 위치(<c>PositionKey</c>)는 그 뒤 핸들보다 먼저 들어가
    창이 다른 배율의 모니터에 곧바로 생긴다. 그러면 VCL 이 쥔 배율은 옛 값에 남는데 창은 새
    배율이다 — 그 상태로 원래 배율의 모니터로 옮기면 메시지의 값이 VCL 이 아는 값과 같아
    <b>스케일을 통째로 건너뛴다</b>.
    주의: Windows 가 보냈어야 할 통지를 <b>지금 창 사각형 그대로</b> 보낸다 — 창 크기는 건드리지 않고
      배율만 맞춘다. 이미 맞으면 VCL 이 아무것도 하지 않는다.
    주의: <c>CurrentPPI</c> 와 견주어 거르지 않는다 — 핸들이 있으면 그것은 VCL 의 값이 아니라 창의
      실제 DPI(<c>GetDpiForWindow</c>)라 늘 같아 보인다. 그 비교가 바로 이 결함의 모양이다.
    주의: 남의 창에 박힌 폼(<c>Parent</c> 있음)은 부모가 배율을 준다 — 손대지 않는다. }
  if Scaled and not (csDesigning in ComponentState) and not Assigned(Parent) then
  begin
    var LDpi := GetDpiForWindow(Handle);
    var LRect: TRect;

    if (LDpi > 0) and GetWindowRect(Handle, LRect) then
    begin
      Perform(WM_DPICHANGED, MakeWParam(LDpi, LDpi), LPARAM(@LRect));
    end;
  end;

  ApplyDwmTheme;

  if UsesNativeFrame and HandleAllocated then
  begin
    ResetGlassMargins;
    SetWindowPos(Handle, 0, 0, 0, 0, 0, SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
  end;
end;

procedure TCustomForm.ThemeChanged;
begin
  ODS('[Theme] TCustomForm.ThemeChanged -> ' + ClassName);
  ApplyFormTheme;
end;

function TCustomForm.CommandScope: TCommandManager;
begin
  Result := FCommands;
end;

function TCustomForm.DwmBorderColor: TColor;
begin
  { 은은한 border.subtle 을 쓴다 — 'border'(#3C3C3C)나 'window.border'(#555555)는
    다크 모드에서 창 테두리로 쓰기엔 밝게 도드라져, 옆에 놓인 Windows 표준 창보다 눈에 띈다. }
  Result := Theme('border.subtle');
end;

procedure TCustomForm.ApplyDwmTheme;
var
  LDarkMode: BOOL;
  LBorderColor: COLORREF;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  LDarkMode := IsDarkTheme;
  DwmSetWindowAttribute(Handle, DWMWA_USE_IMMERSIVE_DARK_MODE, @LDarkMode, SizeOf(LDarkMode));

  { CSS 스타일 해석 — StyleClass 미지정이면 기존 Theme/기본값으로 폴백. }
  var LStyle := ResolvedStyle;

  { Windows 11: DWM 테두리 색상 — border-color 우선, 아니면 파생이 정한 기본색. }
  LBorderColor := ColorToRGB(PickColor(LStyle.BorderColor, DwmBorderColor));

  DwmSetWindowAttribute(Handle, 34 {DWMWA_BORDER_COLOR}, @LBorderColor, SizeOf(LBorderColor));

  { Windows 11 22000+ : 모서리 둥글게.
    DWMWA_WINDOW_CORNER_PREFERENCE(33): 0=기본, 1=각짐, 2=둥글게, 3=약간 둥글게.
    Windows 10/Server 는 silently ignored → 호환 안전.
    radius: 미설정(<0)=기존 둥글게(2), 0=각짐(1), >0=둥글게(2).
    DWM corner 는 4단계뿐이라 radius 픽셀값은 round/sharp 만 반영. }
  var LRadiusVal := PickInt(LStyle.Radius, -1);
  var LCornerPref: DWORD := 2 {DWMWCP_ROUND};
  if LRadiusVal = 0 then
  begin
    LCornerPref := 1 {DWMWCP_DONOTROUND};
  end;

  DwmSetWindowAttribute(Handle, 33 {DWMWA_WINDOW_CORNER_PREFERENCE},
    @LCornerPref, SizeOf(LCornerPref));

  SetWindowPos(Handle, 0, 0, 0, 0, 0,
    SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);
end;

procedure TCustomForm.ApplyFormTheme;

  procedure ApplyToChildren(AParent: TWinControl);
  var
    I: Integer;
    LThemeable: IThemeable;
  begin
    for I := 0 to AParent.ControlCount - 1 do
    begin
      if Supports(AParent.Controls[I], IThemeable, LThemeable) then
        LThemeable.ApplyTheme;
      if AParent.Controls[I] is TWinControl then
        ApplyToChildren(TWinControl(AParent.Controls[I]));
    end;
  end;

begin
  { CSS 스타일 해석 — StyleClass 미지정이면 전 필드 미설정이라 Theme 값으로 폴백. }
  var LStyle := ResolvedStyle;

  { 주의: <b>콘텐츠 판이 없으면 여기서 나간다.</b> 프레임리스가 아닌 폼(OS 캡션 대화상자)의
    배경은 스타일시트가 칠한다. 앱이 <c>Color</c> 를 정했으면 그 색이고, 테마가 바뀌어도 그대로다. }
  if FPanelMain = nil then
  begin
    { 폼의 배경은 스타일시트가 칠한다 — 시트가 바뀌었으니 ParentColor 를 정한 자식이 새 색을 받는다 }
    TellChildrenColor;
    Exit;
  end;

  { 폼 배경(1px 마진이 테두리로 보임) = border-color 우선, 아니면 window.border.
    폼은 투명 무의미하므로 PickColor 로 단순 폴백. }
  FEdgeColor := PickColor(LStyle.BorderColor, Theme('window.border'));
  if not IsFontOwn then
  begin
    GiveFontColor(Theme('text'));
  end;

  ApplyDwmTheme;

  { 콘텐츠 배경 = background 우선, 아니면 bg. }
  ColorContentPanel;

  { 자식 컨트롤 IThemeable 모두 ApplyTheme 호출 — TEdit 상속 컨트롤 (TEdit 등)은
    자동 옵저버 등록이 안 되어 있어 폼 측에서 일괄 처리 필요. }
  ApplyToChildren(Self);
end;

procedure TCustomForm.ColorContentPanel;
begin
  var LOwn: Vcl.Styles.TStyleColor;
  if OwnBackground(LOwn) then
  begin
    FPanelMain.Color := ColorForChildren;
  end
  else
  begin
    { 앱의 CSS 와 폼 자신의 Style 이 준 바탕이 먼저다 }
    var LStyle := ResolvedStyle;
    OverlayAuthoredStyle(Self, '', ssNormal, LStyle);
    FPanelMain.Color := PickColor(LStyle.Bg, Theme('bg'));
  end;
end;

procedure TCustomForm.StyleTextChanged;
begin
  inherited;
  if Assigned(FPanelMain) and (ComponentState * [csLoading, csDestroying] = []) then
  begin
    ColorContentPanel;
  end;
end;

procedure TCustomForm.CMColorChanged(var AMessage: TMessage);
begin
  inherited;
  if Assigned(FPanelMain) then
  begin
    ColorContentPanel;
  end;
end;

procedure TCustomForm.ApplyLanguage;
begin
  { 서브클래스에서 오버라이드 }
end;

procedure TCustomForm.DoShow;
begin
  inherited;

  { MDI 메인 폼: 자식이 없어도 작업 영역은 보인다 }
  if FormStyle = fsMDIForm then
  begin
    GetMdiClient;
  end;

  { 창 안에 뜬 작은 대화상자(제 창 없음)는 메시지 전용 창으로 받는다 — 첫 포커스(DoStartUp)가 거기서 정해진다 }
  { 주의: <c>HandleAllocated</c>·<c>Handle</c> 로 가르지 않는다 — 창 안에 뜬 폼에는 호환 도우미(TControlHelper)가
    <b>주인 창</b>의 핸들을 돌려주어, 시작 메시지가 주인 창으로 가고 이 폼의 DoStartUp 은 불리지 않았다(구성 관리자에서
    연 이름 물음의 입력칸에 포커스가 없던 원인). MessageHandle 은 제 창이 있으면 그 창, 없으면 제 메시지 전용 창이다. }
  PostMessage(MessageHandle, WM_STARTUP, 0, 0);
end;

procedure TCustomForm.DoStartUp;
begin
  { 서브클래스에서 오버라이드하여 연기된 초기화 수행 }
end;

procedure TCustomForm.WMDisplayChange(var AMessage: TMessage);
begin
  inherited;

  { 주의: 바로 보지 않고 미룬다 — Windows 가 창들을 남은 모니터로 옮기는 일이 이 통지 <b>뒤</b>에 이어진다.
    그것이 끝난 자리를 보고, 그래도 밖에 있을 때만 손댄다. }
  if HandleAllocated then
  begin
    PostMessage(Handle, WM_ENSUREONSCREEN, 0, 0);
  end;
end;

procedure TCustomForm.WMEnsureOnScreen(var AMessage: TMessage);
begin
  EnsureOnScreen;
end;

procedure TCustomForm.EnsureOnScreen;
begin
  if not HandleAllocated or Assigned(Parent) or not IsWindowVisible(Handle) then
  begin
    Exit;
  end;

  var LDpi := GetDpiForWindow(Handle);
  if LDpi = 0 then
  begin
    LDpi := USER_DEFAULT_SCREEN_DPI;
  end;

  var LCaptionH := MulDiv(FCaptionBarHeight, LDpi, USER_DEFAULT_SCREEN_DPI);
  var LMinGrab := MulDiv(ONSCREEN_MIN_GRAB_96, LDpi, USER_DEFAULT_SCREEN_DPI);

  if not IsIconic(Handle) and not IsZoomed(Handle) then
  begin
    var LRect: TRect;

    if GetWindowRect(Handle, LRect) and FitRectToScreen(LRect, LCaptionH, LMinGrab) then
    begin
      TLog.Instance.Info(Format('Moved window back on screen: %s -> %d,%d', [ClassName, LRect.Left, LRect.Top]), 'FORM');
      SetBounds(LRect.Left, LRect.Top, LRect.Width, LRect.Height);
    end;

    Exit;
  end;

  { 주의: 최대화·최소화 — 지금 보이는 사각형이 아니라 <b>복원했을 때의 자리</b>를 고친다. 그대로 두면 최대화를
    풀거나 작업 표시줄에서 되살리는 순간 사라진 모니터로 돌아간다.
    주의: rcNormalPosition 은 작업 영역 좌표다 — 작업 표시줄이 위·왼쪽에 있으면 그만큼 어긋나지만, 판정은 캡션을
    잡을 수 있느냐라 그 오차로 결과가 갈리지 않는다. }
  var LPlace: TWindowPlacement;
  LPlace.length := SizeOf(LPlace);

  if not GetWindowPlacement(Handle, @LPlace) then
  begin
    Exit;
  end;

  var LNormal := LPlace.rcNormalPosition;

  if not FitRectToScreen(LNormal, LCaptionH, LMinGrab) then
  begin
    Exit;
  end;

  LPlace.rcNormalPosition := LNormal;

  { 주의: 최대화 창은 SetWindowPlacement 가 고친 자리의 모니터에서 다시 최대화한다 — 사라진 모니터 크기 그대로 남지 않는다.
    주의: 포커스를 뺏지 않는다. }
  if IsZoomed(Handle) then
  begin
    LPlace.showCmd := SW_SHOWMAXIMIZED;
  end
  else
  begin
    LPlace.showCmd := SW_SHOWMINNOACTIVE;
  end;

  TLog.Instance.Info(Format('Moved restore position back on screen: %s', [ClassName]), 'FORM');
  SetWindowPlacement(Handle, @LPlace);
end;

procedure TCustomForm.WMStartUp(var AMessage: TMessage);
begin
  DoStartUp;

  // 주의: 뜬 <b>뒤</b>라야 SetFocus 가 먹는다 — 표시 도중의 시도는 실패할 수 있다.
  SyncKeyboardFocus;
end;

function TCustomForm.GetActiveSCControl: TCustomControl;
begin
  if Assigned(FActiveSCControl) then
  begin
    Exit(FActiveSCControl);
  end;

  Result := nil;

  if ActiveControl is TCustomControl then
  begin
    Result := TCustomControl(ActiveControl);
  end;
end;

procedure TCustomForm.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if (AOperation = opRemove) and (AComponent = FActiveSCControl) then
  begin
    FActiveSCControl := nil;
  end;

  if (AOperation = opRemove) and (AComponent = FMdiClient) then
  begin
    FMdiClient := nil;
  end;

  if (AOperation = opRemove) and (AComponent = FMdiFrame) then
  begin
    FMdiFrame := nil;
  end;
end;

{ ---- MDI ---- }

function TCustomForm.MdiMainForm: TCustomForm;
begin
  Result := nil;

  if not Assigned(Application) or not (Application.MainForm is TCustomForm) or (Application.MainForm = Self) then
  begin
    Exit;
  end;

  var LMain := TCustomForm(Application.MainForm);
  if (LMain.FormStyle = fsMDIForm) and not (csDestroying in LMain.ComponentState) then
  begin
    Result := LMain;
  end;
end;

function TCustomForm.GetMdiClient: TMdiClient;
begin
  if (FMdiClient = nil) and (FormStyle = fsMDIForm) and
     (ComponentState * [csDesigning, csDestroying] = []) then
  begin
    FMdiClient := TMdiClient.Create(Self);

    { 본문 패널이 있는 폼(캡션을 직접 그리는 폼)은 그 안이 작업 영역이다 }
    if Assigned(FPanelMain) then
      FMdiClient.Parent := FPanelMain
    else
      FMdiClient.Parent := Self;

    FMdiClient.Options := FMdiOptions;
    FMdiClient.Background := FMdiBackground;
    FMdiClient.OnActiveChanged := MdiChanged;
    FMdiClient.OnMoreWindows := MdiMoreWindows;
    FMdiClient.WindowMenu := GetWindowMenu;
  end;

  Result := FMdiClient;
end;

function TCustomForm.GetMDIAreaRect: TRect;
begin
  Result := TRect.Empty;
  var LArea := GetMdiClient;
  if LArea = nil then
  begin
    Exit;
  end;

  Result := LArea.ClientRect;
  { 본문 패널 안에 있을 수 있다 — 폼까지 거슬러 올라간다 }
  var LAround: Vcl.Base.Controls.TControl := LArea;
  while Assigned(LAround) and (LAround <> Vcl.Base.Controls.TControl(Self)) do
  begin
    Result.Offset(LAround.Left, LAround.Top);
    LAround := LAround.Parent;
  end;
end;

function TCustomForm.GetMDIAreaScreenRect: TRect;
begin
  Result := TRect.Empty;
  var LArea := GetMdiClient;
  if Assigned(LArea) then
  begin
    Result := TRect.Create(LArea.ClientToScreen(Point(0, 0)),
      LArea.ClientToScreen(Point(LArea.Width, LArea.Height)));
  end;
end;

function TCustomForm.GetMonitor: TMonitor;
begin
  if FHandle <> 0 then
  begin
    Exit(Screen.MonitorFromWindow(FHandle));
  end;

  { 다른 창 안에 있는 폼 }
  var LHost := WindowControl;
  if Assigned(LHost) and (LHost <> Self) and (LHost is Vcl.Base.Forms.TForm) then
  begin
    var LWindow := TCustomForm(LHost).FHandle;
    if (LWindow <> 0) and IsIconic(LWindow) then
    begin
      Exit(Screen.MonitorFromWindow(LWindow));
    end;

    if LWindow <> 0 then
    begin
      Exit(Screen.MonitorFromRect(TRect.Create(ClientToScreen(Point(0, 0)), ClientToScreen(Point(Width, Height)))));
    end;
  end
  else if (Left <> 0) or (Top <> 0) then
  begin
    Exit(Screen.MonitorFromRect(Bounds(Left, Top, Width, Height)));
  end;

  var LMain := Application.MainForm;
  if Assigned(LMain) and (LMain <> Self) and LMain.HandleAllocated then
  begin
    Exit(Screen.MonitorFromWindow(LMain.Handle));
  end;

  Result := Screen.PrimaryMonitor;
end;

function TCustomForm.ShowHosted: Boolean;
begin
  Result := False;

  if (FormStyle <> fsMDIChild) or (csDesigning in ComponentState) then
  begin
    Exit;
  end;

  if Assigned(FMdiFrame) then
  begin
    FMdiFrame.Client.ShowChild(FMdiFrame);
    Exit(True);
  end;

  { 이미 제 창으로 떠 있는 폼은 그대로 둔다 }
  if Vcl.Base.Controls.TWinControl(Self).Handle <> 0 then
  begin
    Exit;
  end;

  { 주의: 델파이는 MDI 메인 폼이 없으면 예외를 낸다. 여기서는 제 창으로 띄운다 — 폼 하나만 따로 띄워 보는
    도구(미리 보기·검사)가 MDI 자식 폼에서 멈추지 않게. }
  var LMain := MdiMainForm;
  if LMain = nil then
  begin
    Exit;
  end;

  var LClient := LMain.MdiClient;
  if LClient = nil then
  begin
    Exit;
  end;

  FMdiFrame := LClient.Adopt(Self);
  FMdiFrame.FreeNotification(Self);
  LClient.ShowChild(FMdiFrame);
  Result := True;
end;

function TCustomForm.HideHosted: Boolean;
begin
  Result := Assigned(FMdiFrame);

  if Result then
  begin
    FMdiFrame.Client.HideChild(FMdiFrame);
  end;
end;

function TCustomForm.CloseHosted: Boolean;
begin
  Result := Assigned(FMdiFrame);

  if Result then
  begin
    FMdiFrame.CloseChild;
  end;
end;

function TCustomForm.PlaceControl: Vcl.Base.Controls.TControl;
begin
  { 틀이 폼을 제 안에 놓는 동안에는 폼 자신의 자리다 }
  if Assigned(FMdiFrame) and not FMdiFrame.PlacingForm then
    Result := FMdiFrame
  else
    Result := Self;
end;

function TCustomForm.ShortCutForm: Vcl.Base.Forms.TForm;
begin
  { MDI 메인 폼: 활성 자식의 액션 단축키도 먹는다 }
  Result := GetActiveMDIChild;

  if Result = nil then
  begin
    Result := inherited ShortCutForm;
  end;
end;

function TCustomForm.GetWindowState: System.UITypes.TWindowState;
begin
  if Assigned(FMdiFrame) then
    Result := FMdiFrame.State
  else
    Result := inherited GetWindowState;
end;

procedure TCustomForm.SetWindowState(AValue: System.UITypes.TWindowState);
begin
  if Assigned(FMdiFrame) then
    FMdiFrame.State := AValue
  else
    inherited SetWindowState(AValue);
end;

procedure TCustomForm.CaptionChanged;
begin
  inherited;

  if Assigned(FMdiFrame) then
  begin
    FMdiFrame.FormChanged;
  end;

  { 자식 창을 최대화한 메인 폼: Caption 을 바꿔도 제목에는 자식의 제목이 붙어 있다 }
  if Assigned(FMdiClient) then
  begin
    MdiChanged(Self);
  end;
end;

function TCustomForm.DisplayTitle: string;
begin
  Result := Caption;

  if Assigned(FMdiClient) then
  begin
    var LZoomed := FMdiClient.ZoomedFrame;
    if Assigned(LZoomed) and Assigned(LZoomed.Form) then
    begin
      Result := Format('%s - [%s]', [Caption, LZoomed.Form.Caption]);
    end;
  end;
end;

procedure TCustomForm.TitleChanged;
begin
end;

procedure TCustomForm.MdiChanged(ASender: TObject);
begin
  if csDestroying in ComponentState then
  begin
    Exit;
  end;

  var LWindow := Vcl.Base.Controls.TWinControl(Self).Handle;
  if LWindow <> 0 then
  begin
    SetWindowTextW(LWindow, PWideChar(DisplayTitle));
  end;

  TitleChanged;
end;

procedure TCustomForm.MdiMoreWindows(ASender: TObject);
begin
  if Assigned(FMdiClient) then
  begin
    var LChosen := SelectMdiWindow(FMdiClient);
    if Assigned(LChosen) then
    begin
      FMdiClient.Activate(LChosen);
    end;
  end;
end;

procedure TCustomForm.SetMdiOptions(AValue: TMdiOptions);
begin
  FMdiOptions := AValue;

  if Assigned(FMdiClient) then
  begin
    FMdiClient.Options := AValue;
  end;
end;

function TCustomForm.MdiBackgroundOf: TMdiBackground;
begin
  { 대부분의 폼은 쓰지 않는다 — 처음 찾을 때 만든다 }
  if FMdiBackground = nil then
  begin
    FMdiBackground := TMdiBackground.Create;
    FMdiBackground.OnChange := MdiBackgroundChanged;

    if Assigned(FMdiClient) then
    begin
      FMdiClient.Background := FMdiBackground;
    end;
  end;

  Result := FMdiBackground;
end;

function TCustomForm.GetMdiBackground: Vcl.Base.Graphics.TPicture;
begin
  Result := MdiBackgroundOf.Picture;
end;

procedure TCustomForm.SetMdiBackground(AValue: Vcl.Base.Graphics.TPicture);
begin
  MdiBackgroundOf.Picture := AValue;
end;

function TCustomForm.GetMdiBackgroundStyle: TMdiBackgroundStyle;
begin
  Result := MdiBackgroundOf.Style;
end;

procedure TCustomForm.SetMdiBackgroundStyle(AValue: TMdiBackgroundStyle);
begin
  MdiBackgroundOf.Style := AValue;
end;

function TCustomForm.GetMdiBackgroundSaturation: Integer;
begin
  Result := MdiBackgroundOf.Saturation;
end;

procedure TCustomForm.SetMdiBackgroundSaturation(AValue: Integer);
begin
  MdiBackgroundOf.Saturation := AValue;
end;

function TCustomForm.GetMdiBackgroundOpacity: Integer;
begin
  Result := MdiBackgroundOf.Opacity;
end;

procedure TCustomForm.SetMdiBackgroundOpacity(AValue: Integer);
begin
  MdiBackgroundOf.Opacity := AValue;
end;

procedure TCustomForm.MdiBackgroundChanged(ASender: TObject);
begin
  if Assigned(FMdiClient) then
  begin
    FMdiClient.Invalidate;
  end;
end;

function TCustomForm.GetMdiAutoShow: Boolean;
begin
  Result := not FMdiDeferShow;
end;

procedure TCustomForm.SetMdiAutoShow(AValue: Boolean);
begin
  FMdiDeferShow := not AValue;
end;

procedure TCustomForm.FormStyleChanged(AOld: TFormStyle);
begin
  inherited;
  UpdateScrolling;

  { 델파이는 FormStyle 이 바뀌면 창을 다시 만든다: MDI 자식이던 폼은 영역을 떠나 제 창이 된다 }
  if (AOld = fsMDIChild) and Assigned(FMdiFrame) and (ComponentState * [csDestroying, csLoading] = []) then
  begin
    var LFrame := FMdiFrame;
    var LWasShown := LFrame.Visible;
    FMdiFrame := nil;
    LFrame.Free;

    if LWasShown then
    begin
      Show;
    end;
  end;

  { 폼 파일이 정한 것(csLoading)도 마찬가지다 }
  if (FormStyle = fsMDIChild) and (ComponentState * [csDestroying, csDesigning] = []) then
  begin
    { TForm 은 화면 가운데에 뜨는 것이 기본이다. MDI 자식에게는 그것이 기본일 수 없다 — 여는 창마다 한자리에
      겹친다. 델파이의 기본(poDefaultPosOnly: 자리는 계단식, 크기는 디자인한 대로)으로 돌린다. 가운데에 띄우려면
      FormStyle 다음에 Position 을 정하거나 폼 파일에 StartPosition = spScreenCenter 를 둔다 }
    if Position = poScreenCenter then
    begin
      Position := poDefaultPosOnly;
    end;

    { 델파이: FormStyle 을 fsMDIChild 로 바꾸면 곧 보인다. 생성자 안이면 AfterConstruction 이 띄운다.
      이미 제 창으로 떠 있는 폼은 그대로 둔다 }
    if FControlsCreated and not FMdiDeferShow and Assigned(MdiMainForm) and
       (Vcl.Base.Controls.TWinControl(Self).Handle = 0) then
    begin
      Show;
    end;
  end;
end;

function TCustomForm.Active: Boolean;
begin
  if Assigned(FMdiFrame) then
    Result := FMdiFrame.Client.ActiveFrame = FMdiFrame
  else
    Result := inherited Active;
end;

function TCustomForm.CloseQuery: Boolean;
begin
  { 델파이: MDI 메인 폼은 자식들에게 먼저 묻는다 }
  if Assigned(FMdiClient) then
  begin
    for var I := 0 to FMdiClient.ChildCount - 1 do
    begin
      var LChild := FMdiClient.Children[I].Form;
      if Assigned(LChild) and not LChild.CloseQuery then
      begin
        Exit(False);
      end;
    end;
  end;

  Result := inherited CloseQuery;
end;

procedure TCustomForm.SizeAsked(var AWidth, AHeight: Single);
begin
  { 틀이 폼에게 이미 물었다(TMdiChildFrame.Constrain) — 여기서 또 줄이면 틀과 폼의 크기가 어긋난다 }
  if not Assigned(FMdiFrame) then
    inherited;
end;

procedure TCustomForm.SetBorderIcons(AValue: TBorderIcons);
begin
  inherited;
  if Assigned(FMdiFrame) then
    FMdiFrame.FormChanged;
end;

procedure TCustomForm.SetBounds(ALeft, ATop, AWidth, AHeight: Single);
begin
  if Assigned(FMdiFrame) and not FMdiFrame.PlacingForm and not (csDestroying in ComponentState) then
    { 주의: 여기로 오는 자리는 폼이 틀 안에서 놓인 자리다(Width 만 바꾸는 호출이 들고 온다) — 크기만 본다.
      자리를 바꾸는 길(Left·Top·정수 SetBounds)은 PlaceControl 을 거쳐 틀로 간다. }
    FMdiFrame.FormSizeAsked(Round(AWidth), Round(AHeight))
  else
    inherited SetBounds(ALeft, ATop, AWidth, AHeight);
end;

procedure TCustomForm.SetBounds(ALeft, ATop, AWidth, AHeight: Integer);
begin
  if Assigned(FMdiFrame) and not FMdiFrame.PlacingForm and not (csDestroying in ComponentState) then
    FMdiFrame.FormBoundsAsked(ALeft, ATop, AWidth, AHeight)
  else
    inherited SetBounds(Single(ALeft), Single(ATop), Single(AWidth), Single(AHeight));
end;

procedure TCustomForm.Cascade;
begin
  if Assigned(MdiClient) then
  begin
    FMdiClient.Cascade;
  end;
end;

procedure TCustomForm.Tile;
begin
  if Assigned(MdiClient) then
  begin
    FMdiClient.Tile(FTileMode);
  end;
end;

procedure TCustomForm.ArrangeIcons;
begin
  if Assigned(MdiClient) then
  begin
    FMdiClient.ArrangeIcons;
  end;
end;

procedure TCustomForm.Next;
begin
  if Assigned(MdiClient) then
  begin
    FMdiClient.ActivateNext;
  end;
end;

procedure TCustomForm.Previous;
begin
  if Assigned(MdiClient) then
  begin
    FMdiClient.ActivatePrevious;
  end;
end;

function TCustomForm.GetActiveMDIChild: TCustomForm;
begin
  Result := nil;

  if Assigned(FMdiClient) and Assigned(FMdiClient.ActiveFrame) and
     (FMdiClient.ActiveFrame.Form is TCustomForm) then
  begin
    Result := TCustomForm(FMdiClient.ActiveFrame.Form);
  end;
end;

function TCustomForm.GetMDIChildCount: Integer;
begin
  if Assigned(FMdiClient) then
    Result := FMdiClient.ChildCount
  else
    Result := 0;
end;

function TCustomForm.GetMDIChildren(AIndex: Integer): TCustomForm;
begin
  if not Assigned(FMdiClient) then
  begin
    raise EListError.CreateFmt('List index out of bounds (%d)', [AIndex]);
  end;

  Result := FMdiClient.Children[AIndex].Form as TCustomForm;
end;

function TCustomForm.GetWindowMenu: TMenuItem;
begin
  { 폼 파일이 이름으로 가리킨 항목: 메뉴가 다 읽힌 뒤인 처음 쓸 때 찾는다 }
  if (FWindowMenu = nil) and (FWindowMenuName <> '') then
  begin
    for var I := 0 to ComponentCount - 1 do
    begin
      if Components[I] is TMenuBar then
      begin
        FWindowMenu := TMenuBar(Components[I]).Items.FindByName(FWindowMenuName);
        if Assigned(FWindowMenu) then
        begin
          Break;
        end;
      end;
    end;
  end;

  Result := FWindowMenu;
end;

procedure TCustomForm.SetWindowMenu(AValue: TMenuItem);
begin
  FWindowMenu := AValue;

  if Assigned(FMdiClient) then
  begin
    FMdiClient.WindowMenu := AValue;
  end;
end;

procedure TCustomForm.SetWindowMenuName(const AValue: string);
begin
  if FWindowMenuName = AValue then
  begin
    Exit;
  end;

  FWindowMenuName := AValue;
  FWindowMenu := nil;

  if Assigned(FMdiClient) then
  begin
    FMdiClient.WindowMenu := GetWindowMenu;
  end;
end;

procedure TCustomForm.WMKeyDown(var AMessage: TWMKey);
begin
  { Windows 의 MDI 글쇠: Ctrl+F6·Ctrl+Tab 다음 창, Shift 를 더하면 이전 창, Ctrl+F4 활성 창 닫기 }
  if Assigned(FMdiClient) and (FMdiClient.ChildCount > 0) and not Assigned(ModalScope) and
     (GetKeyState(VK_CONTROL) < 0) and (GetKeyState(VK_MENU) >= 0) then
  begin
    case AMessage.CharCode of
      VK_F6, VK_TAB:
        begin
          if GetKeyState(VK_SHIFT) < 0 then
            Previous
          else
            Next;
          AMessage.Result := 0;
          Exit;
        end;
      VK_F4:
        if Assigned(FMdiClient.ActiveFrame) then
        begin
          FMdiClient.ActiveFrame.CloseChild;
          AMessage.Result := 0;
          Exit;
        end;
    end;
  end;

  inherited;
end;

function TCustomForm.KeyForm: Vcl.Base.Controls.TControl;
begin
  Result := inherited KeyForm;
  if Assigned(FMdiClient) and Assigned(FMdiClient.ActiveFrame) and Assigned(FMdiClient.ActiveFrame.Form) then
  begin
    Result := FMdiClient.ActiveFrame.Form;
  end;
end;

procedure TCustomForm.WMSysChar(var AMessage: TWMKey);
begin
  { Windows 의 MDI 글쇠: Alt+- 는 활성 자식 창의 시스템 메뉴 }
  if (AMessage.CharCode = Ord('-')) and Assigned(FMdiClient) and Assigned(FMdiClient.ActiveFrame) and
     not Assigned(ModalScope) then
  begin
    var LFrame := FMdiClient.ActiveFrame;
    if Assigned(LFrame.Form) and (biSystemMenu in LFrame.Form.BorderIcons) then
    begin
      FMdiClient.PopupSystemMenu(LFrame, LFrame.ClientToScreen(Point(0, MDI_CAPTION_HEIGHT)));
      AMessage.Result := 0;
      Exit;
    end;
  end;

  { 라벨·단추의 글쇠(&S) }
  if (AMessage.CharCode > Ord(' ')) and (not LeaveFocusByKey or TellAccelerator(AMessage.CharCode)) then
  begin
    AMessage.Result := 0;
    Exit;
  end;

  inherited;
end;

{ VCL 처럼 Alt+글자를 보이는 컨트롤들에게 차례로 묻는다(CM_DIALOGCHAR): 처음 받는 것이 갖는다. 숨은 것과 꺼진 것 안은 묻지
  않는다. 폼 안 대화상자가 떠 있으면 그 안에서만. }
function TCustomForm.TellAccelerator(ACharacter: Word): Boolean;

  function Tell(AControl: Vcl.Base.Controls.TControl): Boolean;
  begin
    Result := False;
    for var I := 0 to AControl.ChildCount - 1 do
    begin
      if I >= AControl.ChildCount then
        Exit;
      var LChild := AControl.Children[I];
      if LChild.OwnVisible and LChild.Enabled and
        ((LChild.Perform(CM_DIALOGCHAR, ACharacter, 0) <> 0) or Tell(LChild)) then
        Exit(True);
    end;
  end;

begin
  var LScope: Vcl.Base.Controls.TControl := ModalScope;
  Result := Tell(if Assigned(LScope) then LScope else Self);
end;

{ 빌려 쓰는 창: 해제되면 놓는다 — 놓지 않으면 다음 ShowModal 이 해제된 창을 주인으로 삼는다 }
procedure TDialog.SetHostForm(AValue: TCustomWinForm);
begin
  FHostForm := AValue;
  if Assigned(AValue) then
  begin
    AValue.FreeNotification(Self);
  end;
end;

procedure TDialog.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if AOperation = opRemove then
  begin
    if AComponent = FHostForm then
    begin
      FHostForm := nil;
    end;

    if AComponent = FAutoPopupParent then
    begin
      FAutoPopupParent := nil;
    end;
  end;
end;

procedure TCustomForm.SetActiveSCControl(AValue: TCustomControl);
begin
  if Assigned(FActiveSCControl) then
  begin
    FActiveSCControl.RemoveFreeNotification(Self);
  end;

  FActiveSCControl := AValue;

  if not Assigned(FActiveSCControl) then
  begin
    Exit;
  end;

  // 주의: 뜨기 전에 지정됐다가 걸기 전에 해제되면 매달린 포인터가 된다.
  FActiveSCControl.FreeNotification(Self);

  if HandleAllocated and Showing then
  begin
    SyncKeyboardFocus;
  end;
end;

procedure TCustomForm.SyncKeyboardFocus;
begin
  if not (HandleAllocated and Showing) then
  begin
    Exit;
  end;

  var LTarget: TWinControl := FActiveSCControl;

  if Assigned(LTarget) then
  begin
    if not LTarget.CanFocus then
    begin
      Exit;
    end;

    FActiveSCControl.RemoveFreeNotification(Self);
    FActiveSCControl := nil;
    ActiveControl := LTarget;
  end
  else
  begin
    LTarget := ActiveControl;
  end;

  // 주의: 비활성 창에 걸면 그 창을 활성화해 버린다 — 사용자가 다른 창을 보고 있을 수 있다.
  if not Active then
  begin
    Exit;
  end;

  if not (Assigned(LTarget) and LTarget.HandleAllocated and LTarget.CanFocus) then
  begin
    Exit;
  end;

  var LFocus := Winapi.Windows.GetFocus;

  // 주의: VCL 은 ActiveControl 이 같으면 다시 걸지 않는다(선언부 설명) — 실제 포커스를 보고 건다.
  if (LFocus <> LTarget.Handle) and not IsChild(LTarget.Handle, LFocus) then
  begin
    Winapi.Windows.SetFocus(LTarget.Handle);
  end;
end;

procedure TCustomForm.BeginUpdate;
begin
  Inc(FUpdateCount);
  if (FUpdateCount = 1) and (FPanelMain <> nil) then
    FPanelMain.DisableAlign;
end;

procedure TCustomForm.EndUpdate;
begin
  if FUpdateCount <= 0 then
  begin
    Exit;
  end;

  Dec(FUpdateCount);
  if (FUpdateCount = 0) and (FPanelMain <> nil) then
    FPanelMain.EnableAlign;
end;

procedure TCustomForm.ToggleTheme;
begin
  ODS('[Theme] ToggleTheme: IsDark=%s', [BoolToStr(IsDarkTheme, True)]);
  if IsDarkTheme then
    SetTheme(ttLight)
  else
    SetTheme(ttDark);
  ODS('[Theme] After SetTheme: IsDark=%s', [BoolToStr(IsDarkTheme, True)]);

  TAppConfig.Default.WriteString('app.theme', System.StrUtils.IfThen(IsDarkTheme, 'dark', 'light'));
end;

procedure TCustomForm.HostButtonClick(Sender: TObject; AItem: TCaptionButtonItem);
begin
  DispatchCaptionButton(AItem);
end;

procedure TCustomForm.CreateCommands;
begin
  { 서브클래스에서 override }
end;

procedure TCustomForm.SetCaptionButtons(AValue: TCaptionButtonItems);
begin
  // Assign 은 기존 아이템을 해제·재생성한다. 그 아이템을 가리키던 파생 클래스의 NC 캐시를
  // 먼저 무효화하도록 훅을 호출한다(안 하면 다음 NC 마우스 이벤트가 freed 아이템 역참조 → UAF).
  CaptionButtonsChanged;
  FCaptionButtons.Assign(AValue);
end;

procedure TCustomForm.CaptionButtonsChanged;
begin
  // 베이스 기본: 무동작. 파생(TForm)이 NC 캐시 리셋을 위해 오버라이드.
end;

{$ENDREGION}

{$REGION 'TFramelessForm'}
procedure TFramelessForm.InitializeNewForm;
begin
  inherited;
  Position := poScreenCenter;
  FResizeBorder := RESIZE_BORDER_DEFAULT;
  BuildFramelessUI(FResizeBorder);

  { 메인 폼 전용 버튼 }
  CaptionBar.BtnMaximize.OnAction :=
    procedure
    begin
      if WindowState = wsMaximized then
        WindowState := wsNormal
      else
        WindowState := wsMaximized;
    end;

  CaptionBar.BtnMinimize.OnAction :=
    procedure
    begin
      Application.Minimize;
    end;
end;

procedure TFramelessForm.SetCaptionBarHeight(AValue: Integer);
begin
  inherited;

  { 폼 파일은 캡션바가 만들어진 뒤에 읽힌다 — 표시 높이를 함께 바꾸지 않으면 드래그 띠(WMNCHitTest)와 어긋난다.
    단추 자리는 캡션바가 Resize 에서 다시 잡는다. }
  if FCaptionBar <> nil then
    FCaptionBar.Height := CaptionBarHeight;
end;

procedure TFramelessForm.FormFileApplied(ASizeFromFile: Boolean);
begin
  inherited;
  { 주의: 디자이너의 폼 표면에는 캡션바가 없다 — 거기서 정한 Height 는 <b>콘텐츠</b>가 쓸 높이다.
    그런데 이 폼의 클라이언트는 창 전체라 캡션바(alTop)가 그 안에서 자리를 차지한다 — 그대로 두면 실행한 화면의
    콘텐츠가 디자인보다 캡션바 높이만큼 작다. 폼 파일이 크기를 정했을 때만 한 번 더한다.
    코드에서 정한 크기(생성자·OnCreate)는 건드리지 않는다 — 그쪽은 이미 ContentPanel 을 기준으로 맞춰 쓴다.
    논리 높이(96 DPI)를 더한다: 첫 창을 만들 때 ChangeScale 이 Height 와 함께 배율을 올린다. }
  if ASizeFromFile and (FCaptionBar <> nil) then
    Height := Height + FCaptionBarHeight;
end;

procedure TFramelessForm.ChangeScale(M, D: Integer; isDpiChange: Boolean);
begin
  { frameless 자체 메트릭(리사이즈 밴드·캡션바 높이 논리값)을 DPI 배율로 재계산한 뒤
    inherited 가 자식 컨트롤(캡션바 Height 포함)을 스케일한다. WMNCHitTest 의 리사이즈/
    드래그(HTCAPTION) 밴드는 FResizeBorder·FCaptionBarHeight 필드를 읽으므로, 함께
    스케일하지 않으면 고DPI 에서 밴드가 실제 캡션바 높이와 어긋난다. 첫 생성 시 비-96DPI
    모니터와 모니터 간 이동(WM_DPICHANGED) 양쪽에서 호출된다. }
  FResizeBorder := MulDiv(FResizeBorder, M, D);
  FCaptionBarHeight := MulDiv(FCaptionBarHeight, M, D);
  inherited;
end;

procedure TFramelessForm.CreateWnd;
begin
  inherited;
  SetupFrameless;
end;

procedure TFramelessForm.SetupFrameless;
var
  LMargins: TDwmMargins;
begin
  if not HandleAllocated then
    Exit;

  { 주의: 확장 폭은 <b>위쪽 1px</b> 만이다. 커스텀 캡션 창의 표준 레시피(MS 샘플)로,
    그림자와 DWM 합성을 그대로 얻으면서 시스템 프레임 렌더는 유지한다.

    -1(=전체 유리, 구형 Aero 방식)을 쓰면 창 전체가 유리가 되어 DWM 이
    <b>DWMWA_BORDER_COLOR 를 무시</b>하고 시스템 기본 테두리를 그린다 — 다크 테마인데
    Windows 가 라이트 모드면 테두리만 밝게(#D6D6D6) 남는다. }
  LMargins.LeftWidth := 0;
  LMargins.RightWidth := 0;
  LMargins.TopHeight := 1;
  LMargins.BottomHeight := 0;
  DwmExtendFrameIntoClientArea(Handle, LMargins);

  SetWindowPos(Handle, 0, 0, 0, 0, 0,
    SWP_FRAMECHANGED or SWP_NOMOVE or SWP_NOSIZE or SWP_NOZORDER or SWP_NOACTIVATE);

  { 주의: DWM 속성을 여기서 <b>다시</b> 건다. CreateWnd 는 inherited(=ApplyDwmTheme) 를 먼저 부르고
    그 다음 이 메서드를 부르는데, DwmExtendFrameIntoClientArea + SWP_FRAMECHANGED 로 프레임을
    다시 만들면 앞서 지정한 테두리색이 시스템 기본값으로 돌아간다. 그래서 Windows 가 라이트
    모드일 때 다크 테마 폼에 <b>흰색 테두리</b>가 남았다(리뷰 463).
    테마를 바꾸면 ThemeChanged → ApplyDwmTheme 로 고쳐졌기 때문에, 시작부터 다크로 뜬
    경우에만 증상이 보여 재현 조건이 헷갈렸다. }
  ApplyDwmTheme;
end;

function TFramelessForm.WantsDialogTitleBar: Boolean;
begin
  Result := False;
end;

function TDialog.WantsDialogTitleBar: Boolean;
begin
  { 언제나 대화상자다 — 테두리 값과 상관없이(창 안에 띄우면 이 길을 타지 않는다) }
  Result := ParentWindow = 0;
end;

procedure TFramelessForm.BuildFramelessUI(AResizeBorder: Integer);
begin
  if FPanelMain <> nil then
    Exit;

  { 캡션바 — 1px 마진으로 폼 배경(=테두리색) 노출 }
  FCaptionBar := TCaptionBar.Create(Self);
  FCaptionBar.Parent := Self;
  FCaptionBar.Align := alTop;
  FCaptionBar.AlignWithMargins := True;
  FCaptionBar.Margins.SetBounds(1, 1, 1, 0);
  FCaptionBar.Height := FCaptionBarHeight;

  FCaptionBar.BtnClose.OnAction :=
    procedure
    begin
      Close;
    end;

  { 커스텀 버튼 컬렉션 주입 }
  FCaptionBar.HostButtons := CaptionButtons;
  FCaptionBar.OnHostButtonClick := HostButtonClick;

  { 초기 Caption 동기 — 디자인/생성 시점에 이미 설정된 Caption 반영 }
  FCaptionBar.Title := DisplayTitle;

  { 콘텐츠 패널 }
  FPanelMain := TPanel.Create(Self);
  FPanelMain.Parent := Self;
  { 폼의 글꼴이 판을 지나 ParentFont 인 자식에게 간다 }
  FPanelMain.ParentFont := True;
  FPanelMain.Align := alClient;
  FPanelMain.AlignWithMargins := True;
  FPanelMain.Margins.SetBounds(1, 0, 1, 1);
end;

procedure TFramelessForm.UpdateFrameMargins;
begin
  if ContentPanel = nil then
    Exit;

  { 주의: 안쪽 1px 여백(=폼 배경색이 비쳐 보이던 테두리)을 두지 않는다.
    창 테두리는 DWM 이 그리는 1px 하나뿐이어야 한다(ApplyDwmTheme 가 테마색으로 지정).

    그 안쪽에 사각형 1px 을 하나 더 그리면,
      - DWM 테두리는 <b>둥근 모서리</b>(DWMWA_WINDOW_CORNER_PREFERENCE)인데
        안쪽 여백은 <b>직각</b>이라 모서리에서 두 테두리가 어긋나 보이고,
      - 두 테두리가 서로 다른 토큰을 써 색까지 다르다.
    Windows 11 표준 창은 테두리가 하나다 — 그쪽에 맞춘다.

    주의: <b>단, 그 하나는 Windows 11 에서만 그려진다.</b> <c>DWMWA_BORDER_COLOR</c> 는
    빌드 22000 미만에서 <b>조용히 무시</b>되므로, Win10 에서는 이 여백까지 없애면
    <b>테두리가 하나도 없는 창</b>이 된다 — 밝은 바탕화면 위에서 창의 경계가 사라진다
    그래서 <b>DWM 이 못 그리는 곳에서만</b> 1px 여백을 둔다.
    주의: 위의 두 가지 반대 이유는 Win10 에 해당하지 않는다: 그쪽 창은 <b>모서리가 직각</b>이라
    어긋날 것이 없고, 그려지는 테두리가 이 하나뿐이라 색이 갈릴 일도 없다. }
  if DwmBorderColorSupported then
  begin
    CaptionBar.Margins.SetBounds(0, 0, 0, 0);
    ContentPanel.Margins.SetBounds(0, 0, 0, 0);

    Exit;
  end;

  { 주의: 크기를 바꿀 수 있는 창은 좌·우·아래가 운영체제 프레임이라(WMNCCalcSize) Win10 에서도 그 세 변의 테두리를
    운영체제가 그린다 — 안쪽 1px 를 또 두면 두 줄이 된다. 프레임이 없는 위쪽만 남긴다. }
  if IsSizableFrame then
  begin
    CaptionBar.Margins.SetBounds(0, 1, 0, 0);
    ContentPanel.Margins.SetBounds(0, 0, 0, 0);

    Exit;
  end;

  CaptionBar.Margins.SetBounds(1, 1, 1, 0);
  ContentPanel.Margins.SetBounds(1, 0, 1, 1);
end;

function TFramelessForm.TryCaptionButtonScreenPos(AItem: TCaptionButtonItem; out APos: TPoint): Boolean;
begin
  APos := Point(0, 0);
  Result := FCaptionBar <> nil;

  if Result then
  begin
    APos := FCaptionBar.ClientToScreen(Point(AItem.FRect.Left, AItem.FRect.Bottom));
  end;
end;

procedure TFramelessForm.SetBorderIcons(AValue: TBorderIcons);
begin
  var Changes := AValue <> BorderIcons;
  inherited;
  if Changes then
    ShowWindowButtons;
end;

procedure TFramelessForm.BorderStyleChanged;
begin
  inherited;
  ShowWindowButtons;
end;

procedure TFramelessForm.ShowWindowButtons;
begin
  if FCaptionBar = nil then
    Exit;

  { 대화상자·도구 창 테두리에는 닫기 단추뿐이고, 시스템 메뉴가 없으면 단추가 하나도 없다 }
  var Any := biSystemMenu in BorderIcons;
  var More := Any and not (BorderStyle in [bsDialog, bsToolWindow, bsSizeToolWin]);
  FCaptionBar.ShowWindowButtons(Any, More and (biMinimize in BorderIcons), More and (biMaximize in BorderIcons));
end;

procedure TFramelessForm.InvalidateCaptionBar;
begin
  if FCaptionBar <> nil then
  begin
    FCaptionBar.Invalidate;
  end;
end;

procedure TFramelessForm.SetCaptionStyleClass(const AValue: string);
begin
  if FCaptionBar <> nil then
  begin
    FCaptionBar.StyleClass := AValue;
  end;
end;

procedure TFramelessForm.WMNCCalcSize(var AMessage: TWMNCCalcSize);
var
  LBorder: Integer;
begin
  if AMessage.CalcValidRects then
  begin
    if IsZoomed(Handle) then
    begin
      // 최대화 창이 넘치는 폭은 그 모니터의 DPI 기준이다 — 시스템 DPI 값을 쓰면 다른 배율 모니터에서 어긋난다.
      LBorder := GetSystemMetricsForDpi(SM_CXFRAME, CurrentPPI) + GetSystemMetricsForDpi(SM_CXPADDEDBORDERWINDOW, CurrentPPI);
      Inc(AMessage.CalcSize_Params.rgrc[0].Left, LBorder);
      Inc(AMessage.CalcSize_Params.rgrc[0].Top, LBorder);
      Dec(AMessage.CalcSize_Params.rgrc[0].Right, LBorder);
      Dec(AMessage.CalcSize_Params.rgrc[0].Bottom, LBorder);
    end
    else
    if IsSizableFrame then
    begin
      { 주의: <b>좌·우·아래는 운영체제 프레임을 그대로 둔다</b> — Windows 10/11 의 그 세 변은
        <b>보이지 않는 크기 조절 테두리</b>라, 창 <b>바깥</b> 몇 픽셀에서 운영체제가 직접 크기 조절을 맡는다.
        위쪽만 클라이언트로 되돌려 캡션바를 앱이 그린다(Windows Terminal 의 커스텀 캡션과 같은 방식).
        클라이언트가 창 전체면 크기 조절 띠가 클라이언트 <b>안쪽</b>에 온다 — SC 컨트롤은 그 띠에서
        판정을 폼에 넘기지만(TCustomControl.WMNCHitTest) WebView2 같은 <b>비-SC 자식 창</b>은 넘기지 않아,
        앱이 가장자리에 빈 여백을 두어야 한다.
        주의: 위쪽 크기 조절은 지금처럼 캡션바 띠(WMNCHitTest)가 맡는다 — 캡션바는 SC 컨트롤이다. }
      var LTop := AMessage.CalcSize_Params.rgrc[0].Top;

      DefWindowProc(Handle, WM_NCCALCSIZE, WPARAM(True), LPARAM(AMessage.CalcSize_Params));
      AMessage.CalcSize_Params.rgrc[0].Top := LTop;
    end;

    AMessage.Result := 0;
  end
  else
    inherited;
end;

function TFramelessForm.IsSizableFrame: Boolean;
begin
  { 고정 크기 창(bsSingle·bsDialog 따위)은 운영체제가 <b>보이는</b> 얇은 테두리를 그릴 수 있어
    클라이언트가 창 전체다 — 보이지 않는 크기 조절 테두리는 크기를 바꿀 수 있는 창에만 뜻이 있다. }
  Result := BorderStyle in [bsSizeable, bsSizeToolWin];
end;

procedure TFramelessForm.CaptionChanged;
begin
  inherited;
  if FCaptionBar <> nil then
  begin
    FCaptionBar.Title := DisplayTitle;
  end;
end;

procedure TFramelessForm.TitleChanged;
begin
  inherited;

  if FCaptionBar <> nil then
  begin
    FCaptionBar.Title := DisplayTitle;
  end;
end;

procedure TFramelessForm.WMActivate(var AMessage: TWMActivate);
begin
  inherited;
  var LPopupOpen := HasActivePopup or HasActivePopupControl or HasActiveModalDialog;
  { 포커스를 이 창에 둔 채 뜬 목록은 활성화가 다른 창으로 가면 닫는다 }
  if (AMessage.Active = WA_INACTIVE) and ClosePopupsOnDeactivate(AMessage.ActiveWindow) then
    LPopupOpen := False;
  if FCaptionBar <> nil then
  begin
    if (AMessage.Active = WA_INACTIVE) and LPopupOpen then
      Exit;
    FCaptionBar.Active := AMessage.Active <> WA_INACTIVE;
  end;

  { 테두리도 따라간다 — 캡션만 바뀌면 캡션이 가려진 창은 어느 쪽이 활성인지 알 수 없다 }
  var LInactive := (AMessage.Active = WA_INACTIVE) and not LPopupOpen;
  if LInactive <> FWindowInactive then
  begin
    FWindowInactive := LInactive;
    ApplyDwmTheme;
  end;
end;

function TFramelessForm.DwmBorderColor: TColor;
begin
  if FWindowInactive then
    Result := ThemeColorOr('window.border.inactive', Theme('border.subtle'))
  else
    Result := ThemeColorOr('window.border.active', Theme('border.strong'));
end;

procedure TFramelessForm.WMNCActivate(var AMessage: TWMNCActivate);
begin
  { 메뉴/팝업이 열린 동안 DWM 이 메인 폼을 inactive 로 다시 그리는 것을 차단.
    팝업이 SetForegroundWindow 로 포커스를 가져갈 때 메인 폼은 WM_NCACTIVATE(FALSE)
    를 받아 그림자/캡션이 dim 처리되어 메뉴 간 이동 시 깜빡임으로 보임. 팝업이
    살아 있는 동안에는 강제로 active 상태로 유지. }
  if (not AMessage.Active) and (HasActivePopup or HasActivePopupControl or HasActiveModalDialog) then
  begin
    AMessage.Active := True;
    AMessage.Result := DefWindowProc(Handle, WM_NCACTIVATE, 1, 0);
    Exit;
  end;
  inherited;
end;

procedure TFramelessForm.WMNCHitTest(var AMessage: TWMNCHitTest);
var
  LDefResult: LRESULT;
  LWinRect: TRect;
  LX, LY, LW, LH: Integer;
begin
  LDefResult := DefWindowProc(Handle, WM_NCHITTEST, 0,
    MakeLParam(Word(AMessage.XPos), Word(AMessage.YPos)));

  if (LDefResult >= HTLEFT) and (LDefResult <= HTBOTTOMRIGHT) then
  begin
    AMessage.Result := LDefResult;
    Exit;
  end;

  if not IsZoomed(Handle) then
  begin
    GetWindowRect(Handle, LWinRect);
    LX := AMessage.XPos - LWinRect.Left;
    LY := AMessage.YPos - LWinRect.Top;
    LW := LWinRect.Right - LWinRect.Left;
    LH := LWinRect.Bottom - LWinRect.Top;

    if LY < FResizeBorder then
    begin
      if LX < FResizeBorder * 2 then AMessage.Result := HTTOPLEFT
      else if LX >= LW - FResizeBorder * 2 then AMessage.Result := HTTOPRIGHT
      else
      begin
        AMessage.Result := HTTOP;
      end;

      Exit;
    end;

    if LY >= LH - FResizeBorder then
    begin
      if LX < FResizeBorder * 2 then AMessage.Result := HTBOTTOMLEFT
      else if LX >= LW - FResizeBorder * 2 then AMessage.Result := HTBOTTOMRIGHT
      else
      begin
        AMessage.Result := HTBOTTOM;
      end;

      Exit;
    end;

    if LX < FResizeBorder then begin AMessage.Result := HTLEFT; Exit; end;
    if LX >= LW - FResizeBorder then begin AMessage.Result := HTRIGHT; Exit; end;
  end;

  if CaptionBar <> nil then
  begin
    GetWindowRect(Handle, LWinRect);
    LY := AMessage.YPos - LWinRect.Top;
    if LY < FResizeBorder + CaptionBarHeight then
    begin
      { 주의: <b>캡션바가 보이면 그 띠는 클라이언트다.</b> 캡션바는 창 없는 컨트롤이라 여기서 HTCAPTION 을 내면
        마우스가 캡션바에 가지 않는다 — 최소화·최대화·닫기와 앱이 더한 단추가 눌리지 않고 어디를 눌러도 창이 끌렸다.
        끌기와 두 번 누르기는 캡션바가 직접 한다(TCaptionBar.MouseDown). 제 창을 가진 컨트롤이던 때에는
        그 창이 판정을 가져가 이 줄에 오지 않았다. }
      if CaptionBar.Visible then
        AMessage.Result := HTCLIENT
      else
        AMessage.Result := HTCAPTION;
      Exit;
    end;
  end;

  AMessage.Result := HTCLIENT;
end;

procedure TFramelessForm.WMSize(var AMessage: TWMSize);
begin
  inherited;
  UpdateFrameMargins;
  if CaptionBar <> nil then
  begin
    { 리사이즈로 넓어진 캡션 영역이 다시 그려지지 않아 뒤가 비치는 것을 막는다 —
      WS_EX_COMPOSITED/DoubleBuffered 는 깜빡임만 줄일 뿐 redraw 누락은 못 메운다.
      캡션바 전체를 무효화해 새 영역을 다시 그린다. }
    CaptionBar.Invalidate;
    CaptionBar.BtnMaximize.Invalidate;   // 최대화/복원 아이콘 상태 갱신
  end;
end;

{$ENDREGION}

{$REGION 'TForm'}
function TForm.CaptionHeightPx: Integer;
begin
  { OS 캡션 논리 높이 — DPI 스케일.
    SM_CYCAPTION 은 비-프레임 캡션 높이. 프레임 두께(SM_CYSIZEFRAME + SM_CXPADDEDBORDER) 포함. }
  // 주의: GetSystemMetrics 는 이미 <b>시스템 DPI</b> 로 올린 값이다 — 거기에 PPI/96 을 또 곱하면 주 모니터가
  //   150% 인 PC 에서 캡션 예약이 2.25배가 된다. 이 창의 DPI 로 직접 묻는다(DefWindowProc 와 같은 기준).
  Result := GetSystemMetricsForDpi(SM_CYCAPTION, FCurrentPPI)
    + GetSystemMetricsForDpi(SM_CYSIZEFRAME, FCurrentPPI) + GetSystemMetricsForDpi(SM_CXPADDEDBORDER, FCurrentPPI);
end;

function TForm.ResizeBorderTop: Integer;
begin
  { 상단 리사이즈 테두리 높이(DPI 스케일) — SM_CYSIZEFRAME + SM_CXPADDEDBORDER }
  Result := GetSystemMetricsForDpi(SM_CYSIZEFRAME, FCurrentPPI) + GetSystemMetricsForDpi(SM_CXPADDEDBORDER, FCurrentPPI);
end;

procedure TForm.SetEmbedded(const AValue: Boolean);
begin
  if FEmbedded = AValue then
  begin
    Exit;
  end;

  FEmbedded := AValue;

  { 스타일이 바뀌었으므로 핸들이 이미 있으면 재생성해 CreateParams 를 다시 적용한다.
    (핸들 생성 전이면 다음 생성 때 반영되므로 아무 동작 없음.) }
  if HandleAllocated then
  begin
    RecreateWnd;
  end;
end;

function TForm.UsesNativeFrame: Boolean;
begin
  { 임베드 모드: OS 캡션·테두리 없는 순수 자식 콘텐츠 }
  Result := not FEmbedded;
end;

procedure TForm.InitializeNewForm;
begin
  inherited;
  Position := poScreenCenter;
  { OS 캡션/테두리 사용 — ContentPanel(FPanelMain)/가짜 캡션바 미생성.
    클라이언트는 WMNCCalcSize 로 캡션 아래로 분리된 순수 영역(디자이너에서 직접 배치). }
end;

procedure TForm.CaptionButtonsChanged;
begin
  { TForm 은 OS 네이티브 캡션이라 커스텀 캡션 버튼을 표시할 경로가 없다(클래스 remarks
    참조). 조용히 사라지게 두면 "버튼을 넣었는데 안 보인다"가 재발한다 — 한 번은 알린다. }
  if (not FCaptionButtonsWarned) and (CaptionButtons <> nil) and (CaptionButtons.Count > 0) then
  begin
    FCaptionButtonsWarned := True;
    TLog.Instance.Warn(SRes(@SFormCaptionButtonsUnsupportedFormat, [Name]), 'Form');
  end;
end;

{$ENDREGION}

{$REGION 'TDialog'}
constructor TDialog.Create(AOwner: TComponent);
begin
  inherited;

  { 주의: <c>CreateNew</c> 는 여기서 <c>ApplyFormTheme</c> 을 부르지만 이쪽(<c>.dfm</c> 경로)에서는
    부르지 않는다 — 이 시점에는 <b>폼이 자기 자식을 아직 만들지 않았다</b>. 자식을 다 만든 뒤에
    파생 클래스가 직접 부른다(그렇게 하지 않으면 배경만 바뀌고 자식은 옛 색을 캐시한 채
    남는다 — 그래픽 라벨이 통째로 안 보일 수 있다). }
end;

constructor TDialog.CreateNew(AOwner: TComponent; Dummy: Integer);
begin
  inherited;

  ApplyFormTheme;
end;

procedure TReadyDialog.InitializeNewForm;
begin
  inherited;
  KeyEntry := keOff;
end;

procedure TDialog.InitializeNewForm;
begin
  inherited;
  { 창을 만들기 전에, 폼 파일을 읽기 전에 — 뒤에 정하면 창을 다시 만들고 폼 파일의 값을 덮는다 }
  PopupMode := pmExplicit;
  Visible := False;
  Position := poDesigned;
  Left := -10000;
  Top := -10000;
  FContentPadding := 8;
  FTimeoutResult := TD_TIMEOUT;

  { 표준 OS 캡션바 사용 — 가짜 캡션바(FCaptionBar)는 생성하지 않는다(nil 유지).
    BuildFramelessUI 대신 콘텐츠 패널(FPanelMain)만 생성. }
  FPanelMain := TPanel.Create(Self);
  FPanelMain.Parent := Self;
  { 폼의 글꼴이 판을 지나 ParentFont 인 자식에게 간다 }
  FPanelMain.ParentFont := True;
  FPanelMain.Align := alClient;

  SetContentPadding(FContentPadding);
end;

procedure TDialog.SetContentPadding(AValue: Integer);
begin
  FContentPadding := AValue;
  if ContentPanel <> nil then
  begin
    { Margins = 1px 테두리만, Padding = 내부 여백 (bg 색 유지) }
    var LB := DIALOG_BORDER;
    ContentPanel.Margins.SetBounds(LB, 0, LB, LB);
    // 주의: ContentPadding 은 96DPI 논리값이다(푸터도 그렇게 읽는다). 이미 배율에 올라간 창에서 바꾸면
    //   그대로 넣은 값이 1배로 남는다. 생성 중에는 CurrentPPI 가 96 이라 뒤따르는 스케일과 겹치지 않는다.
    var LPad := MulDiv(AValue, CurrentPPI, 96);
    ContentPanel.Padding.SetBounds(LPad, LPad, LPad, LPad);
  end;

  { 주의: <b>푸터에게 알려 준다.</b> 단추 줄은 이 값에 맞춰 좌우 여백을 잡는데
    (<c>TDialogFooter.SideMargin</c>), 푸터는 <c>ContentPanel</c> 의 형제라
    <b>패딩이 바뀐 것을 알 길이 없다</b>. 안 알리면 나중에 값을 바꾼 대화상자에서만
    <b>단추가 본문과 어긋난 채로 남는다</b> — 만들 때 정한 것은 맞는데 바꾼 것만
    안 맞으니 원인을 찾기 어렵다. }
  for var I := 0 to ControlCount - 1 do
  begin
    if Controls[I] is TDialogFooter then
    begin
      TDialogFooter(Controls[I]).Relayout;
    end;
  end;
end;

procedure TDialog.SetTitle(const ATitle: string);
begin
  { TDialog 는 OS 표준 캡션바를 사용 — Caption 에 반영. }
  Caption := ATitle;
end;

procedure TDialog.CreateParams(var Params: TCreateParams);
begin
  { 주의: <c>PopupParent</c> 는 <b>핸들이 없을 때</b>, 여기서 세운다. 대개 핸들은 생성 중(
    <c>CreateControls</c> 의 자식 배치)에 이미 만들어지므로, <c>ShowModal</c> 에서 처음 대입하면
    VCL 세터가 <c>RecreateWnd</c> 로 창을 <b>부수고 다시 만든다</b>(띄울 때마다 1회).
    여기는 핸들을 만들기 직전이라 세터가 다시 만들지 않는다.
    부른 쪽이 지정한 값과 구분하려고 <c>FAutoPopupParent</c> 에 적어 둔다 — 생성 뒤 다른 창에서
    띄우면 <c>ResolveHostForm</c> 이 이 값을 건너뛰고 <b>그때의</b> 주인을 고른다. }
  if (not HandleAllocated) and (not (csDesigning in ComponentState)) and (Parent = nil)
    and (ParentWindow = 0) then
  begin
    var LAutoHost := ResolveHostForm;
    if Assigned(LAutoHost) and (LAutoHost <> Self) and LAutoHost.HandleAllocated
      and (PopupParent <> LAutoHost) then
    begin
      PopupParent := LAutoHost;
      FAutoPopupParent := LAutoHost;
    end;
  end;

  inherited;

  { 다이얼로그는 항상 고정 크기 — 최소/최대화 버튼 없이 닫기만 활성. 리사이즈
    스타일(WS_THICKFRAME)과 최소/최대 버튼 스타일(WS_MINIMIZEBOX/WS_MAXIMIZEBOX)을
    제거하고 WS_EX_DLGMODALFRAME 로 표준 다이얼로그 프레임을 부여한다.
    (다이얼로그는 언제나 고정 크기.) }
  Params.Style := (Params.Style or WS_CAPTION or WS_SYSMENU)
    and not (WS_THICKFRAME or WS_MINIMIZEBOX or WS_MAXIMIZEBOX);
  Params.ExStyle := Params.ExStyle or WS_EX_DLGMODALFRAME;

  { 주의: <b>주인 창은 <u>부른 창</u>이다.</b> 여기서 <c>Application.MainForm</c> 으로
    못박으면 어느 창에서 물어도 대화상자의 주인은 메인 폼이 되고, 대화상자가 뜨는
    순간 Windows 가 그 주인을 z-순서 위로 끌어올려 <b>메인 창이 앞으로 튀어나온다</b>.
    주의: <c>ShowModal</c> 에서 <c>PopupParent</c> 를 대입해도 늦다 — 그때는 창이 이미 만들어져
      있어 VCL 이 <c>RecreateWnd</c> 로 <b>부수고 다시 만들고</b>, 그 사이에 z-순서가 또
      흐트러진다. 주인은 <b>여기</b>, 창을 만들 때 정해야 한다. }
  var LHost := ResolveHostForm;
  if Assigned(LHost) and LHost.HandleAllocated then
  begin
    Params.WndParent := LHost.Handle;
  end;

  if not (Assigned(LHost) and LHost.HandleAllocated) and not Assigned(Application.MainForm) then
  begin
    // 주인 창이 없으면(메인 폼 전 로그인) 작업 표시줄에 선다 — 없으면 다른 창 뒤에 가려 찾을 길이 없다.
    Params.ExStyle := Params.ExStyle or WS_EX_APPWINDOW;
  end;
end;

procedure TDialog.CreateWnd;
begin
  inherited;
  { HWND_TOP으로 z-order 보정 (SWP_SHOWWINDOW 사용하지 않음 — 위치 설정 전 표시 방지) }
  if HandleAllocated then
  begin
    SetWindowPos(Handle, HWND_TOP, 0, 0, 0, 0,
      SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
  end;
end;

{ 포커스 가능한 직계 자식을 가진 컨테이너 여부. 복합 컨트롤(TButtonEdit/
  TFileEdit 처럼 내부 FEdit 를 자식으로 두는 컨테이너)은 컨테이너 자신이
  TabStop 이어도 실제 입력은 내부 자식이 받는다. TAB 순회에서 컨테이너 자체에
  멈추면 "보이지 않는 정류장"이 생기므로, 자식이 순회되는 컨테이너는 제외한다. }
function HasFocusableChild(const AParent: TWinControl): Boolean;
begin
  Result := False;
  for var I := 0 to AParent.ControlCount - 1 do
  begin
    if AParent.Controls[I] is TWinControl then
    begin
      var LChild := TWinControl(AParent.Controls[I]);
      if LChild.TabStop and LChild.Visible and LChild.Enabled then
      begin
        Result := True;
        Exit;
      end;
    end;
  end;
end;

procedure TCustomForm.NavigateFocus(AForward: Boolean);
begin
  { Tab/Shift+Tab 이동을 GetTabOrderList(재귀 평탄 리스트) 기반으로 직접 처리.
    표준 SelectNext 는 내부적으로 GetTabControlList 의 컨테이너 필터를 거치는데,
    TGroupBox 같은 커스텀 컨테이너의 자식(라디오/체크박스)이 이 필터에서
    누락되어 TAB 순회에 잡히지 않는다. GetTabOrderList 는 모든 TWinControl
    후손을 평탄하게 모으므로 컨테이너 종류와 무관하게 전부 순회된다.
    주의: LAll 은 TList 로 남는다 — VCL 의 TWinControl.GetTabOrderList(List: TList) 가 받는다. }
  var LAll := TList.Create;
  var LTabs := TList<TWinControl>.Create;
  try
    GetTabOrderList(LAll);
    for var I := 0 to LAll.Count - 1 do
    begin
      var LCtrl := TWinControl(LAll[I]);
      { 포커스 가능한 자식을 가진 컨테이너는 제외 — 자식이 대신 순회된다 }
      if LCtrl.TabStop and LCtrl.CanFocus and not HasFocusableChild(LCtrl) then
      begin
        LTabs.Add(LCtrl);
      end;
    end;

    if LTabs.Count = 0 then
    begin
      Exit;
    end;

    var LIdx := LTabs.IndexOf(ActiveControl);
    if AForward then
    begin
      Inc(LIdx);
    end
    else
    begin
      Dec(LIdx);
    end;

    if LIdx < 0 then
    begin
      LIdx := LTabs.Count - 1;
    end;

    if LIdx >= LTabs.Count then
    begin
      LIdx := 0;
    end;

    LTabs[LIdx].SetFocus;
  finally
    LTabs.Free;
    LAll.Free;
  end;
end;

function TCustomForm.GetFieldKeys: TFieldKeys;
begin
  if not Assigned(FFieldKeys) then
  begin
    FFieldKeys := TFieldKeys.Create;
  end;

  Result := FFieldKeys;
end;

function TCustomForm.UsesKeyEntry: Boolean;
begin
  if FKeyEntry <> keApplication then
  begin
    Exit(FKeyEntry = keOn);
  end;

  var LOuter := InnermostForm(Parent);
  Result := if Assigned(LOuter) then LOuter.UsesKeyEntry else Application.KeyEntry;
end;

procedure TCustomForm.SetEnterMovesFocus(AValue: Boolean);
begin
  FKeyEntry := if AValue then keOn else keOff;
end;

function TCustomForm.OwnsFocusedKeys: Boolean;
begin
  var LAround := ActiveControl;
  Result := Assigned(LAround) and not (csDesigning in ComponentState);
  while Result and (LAround <> Self) do
  begin
    Result := not LAround.KeepsTab;
    LAround := LAround.Parent;
    if not Assigned(LAround) then
    begin
      Exit(False);
    end;
  end;
end;

function TCustomForm.FocusedEnterAction: TEnterAction;
begin
  Result := eaForm;
  var LAround := ActiveControl;
  while Assigned(LAround) and (LAround <> Self) and (Result = eaForm) do
  begin
    if LAround is TCustomControl then
    begin
      Result := TCustomControl(LAround).EnterAction;
    end;

    LAround := LAround.Parent;
  end;
end;

function TCustomForm.FindDefaultButton: TWinControl;

  function Find(AControl: Vcl.Base.Controls.TControl): TCustomButton;
  begin
    Result := nil;
    for var I := 0 to AControl.ChildCount - 1 do
    begin
      var LChild := AControl.Children[I];
      if (LChild is TCustomButton) and TCustomButton(LChild).IsEnterTarget then
      begin
        Exit(TCustomButton(LChild));
      end;

      Result := Find(LChild);
      if Assigned(Result) then
      begin
        Exit;
      end;
    end;
  end;

begin
  Result := Find(Self);
  if Assigned(Result) then
  begin
    Exit;
  end;

  { 폼 안에 앉힌 폼은 바깥 폼의 단추를 쓴다. MDI 자식은 아니다 — Tab 처럼 Enter 도 자식 밖으로 나가지 않는다 }
  var LAround := Parent;
  while Assigned(LAround) and not LAround.KeepsTab do
  begin
    if LAround is TCustomForm then
    begin
      Exit(TCustomForm(LAround).FindDefaultButton);
    end;

    LAround := LAround.Parent;
  end;
end;

function TCustomForm.EnterFromField(AControl: Vcl.Base.Controls.TControl): Boolean;
begin
  var LCode := AControl.Perform(WM_GETDLGCODE, 0, 0);
  if LCode and DLGC_WANTALLKEYS <> 0 then
  begin
    Exit(False);
  end;

  var LBack := GetKeyState(VK_SHIFT) < 0;
  if not LBack and not AControl.TakesEntry and
    (LCode and (DLGC_BUTTON or DLGC_DEFPUSHBUTTON or DLGC_UNDEFPUSHBUTTON) <> 0) then
  begin
    Exit(False);
  end;

  { 누르고 있는 Enter 로 칸들을 휩쓸고 지나가지 않는다 }
  Result := True;
  if Vcl.Base.Controls.KeyIsRepeated or not FinishFocusedEdit then
  begin
    Exit;
  end;

  { 확정하며 부른 OnChange 가 포커스를 옮겼으면 그 자리다 }
  if ActiveControl <> AControl then
  begin
    Exit;
  end;

  if not WindowControl.FocusNextEntry(LBack) and not LBack then
  begin
    { 포커스만 옮긴다 — 저장은 한 번 더 눌러야 한다. 누를 단추가 없으면 그대로 있는다 }
    var LButton := FindDefaultButton;
    if Assigned(LButton) then
    begin
      LButton.SetFocus;
      TCustomButton(LButton).HoldOff(TCustomButton.FOLLOWING_ENTER_MS);
    end;
  end;
end;

function TCustomForm.EntryKey(AKey: Word): Boolean;
begin
  Result := False;
  if ((AKey <> VK_RETURN) and (AKey <> VK_ESCAPE)) or not OwnsFocusedKeys then
  begin
    Exit;
  end;

  if AKey = VK_ESCAPE then
  begin
    { 이 칸이 명령을 막았으면 되돌리는 것이 먼저다. 취소 단추로 가면 화면을 버리지 않고는 빠져나갈 길이 없다 }
    var LAround := ActiveControl;
    var LRefused := Assigned(LAround) and (LAround = RefusedField);
    RefusedField := nil;
    if not UsesKeyEntry and not LRefused then
    begin
      Exit;
    end;

    while Assigned(LAround) and (LAround <> Self) do
    begin
      var LOuter := LAround.Parent;
      { 검색 상자처럼 글칸을 안에 둔 데이터 칸: 안쪽 글만 되돌리면 필드에는 고친 것으로 남아 다시 거절된다 }
      if (not Result or Assigned(LAround.ValueRestorer)) and LAround.TakeBackEdit then
      begin
        Result := True;
      end;

      LAround := LOuter;
    end;

    { 거절되며 셀 편집기가 이미 닫혔으면 되돌릴 글이 없다. 그래도 거절 다음의 첫 Esc 는 화면을 버리지 않는다 }
    Result := Result or LRefused;

    Exit;
  end;

  var LAction := FocusedEnterAction;
  if (LAction = eaButton) or ((LAction = eaForm) and not UsesKeyEntry) then
  begin
    Exit;
  end;

  { Ctrl+Enter 는 기본 단추의 것이다 — 다른 단추에 포커스가 있어도 }
  if GetKeyState(VK_CONTROL) < 0 then
  begin
    var LButton := FindDefaultButton;
    Result := Assigned(LButton);
    if Result then
    begin
      LButton.Perform(CM_DIALOGKEY, VK_RETURN, 0);
    end;

    Exit;
  end;

  Result := EnterFromField(ActiveControl);
end;

function TCustomForm.UnusedKey(AKey: Word): Boolean;
begin
  Result := False;
  if not UsesKeyEntry or not OwnsFocusedKeys or (InnermostForm(ActiveControl) <> Self) then
  begin
    Exit;
  end;

  { 격자의 칸을 고치는 편집기처럼 다른 컨트롤 안에서 일하는 칸은 그 컨트롤의 것이다 }
  var LFrom := ActiveControl;
  var LAround := LFrom.Parent;
  while Assigned(LAround) and (LAround <> Self) do
  begin
    if LAround.TabStop and LAround.CanFocus and not LAround.ArrowsLeave then
    begin
      Exit;
    end;

    LAround := LAround.Parent;
  end;

  { OnKeyDown 이 먼저 보고 쓰지 않은 Enter·Esc — 여느 칸에서 친 것과 같다 }
  if (AKey = VK_RETURN) or (AKey = VK_ESCAPE) then
  begin
    Exit(DialogKey(AKey));
  end;

  if FinishFocusedEdit and (ActiveControl = LFrom) then
  begin
    Result := WindowControl.FocusEntryBeside(AKey = VK_DOWN);
  end;
end;

procedure TCustomForm.CMDialogKey(var AMsg: TCMDialogKey);
begin
  if EntryKey(AMsg.CharCode) then
  begin
    AMsg.Result := 1;
    Exit;
  end;

  inherited;
end;

function HasCancelButton(AControl: Vcl.Base.Controls.TControl): Boolean;
begin
  Result := False;
  for var I := 0 to AControl.ChildCount - 1 do
  begin
    var LChild := AControl.Children[I];
    if ((LChild is TCustomButton) and TCustomButton(LChild).Cancel and LChild.CanFocus) or HasCancelButton(LChild) then
    begin
      Exit(True);
    end;
  end;
end;

procedure TDialog.CMDialogKey(var AMsg: TCMDialogKey);
begin
  if EntryKey(AMsg.CharCode) then
  begin
    AMsg.Result := 1;
  end
  else
  { KeyPreview 면 폼의 OnKeyDown·OnKeyPress 가 먼저 본다 — 아무도 쓰지 않으면 그때 닫힌다(UnusedEscape) }
  { Show 로 띄운 대화상자는 ModalResult 로 끝나지 않는다 — 취소·닫기 단추가 받는다(inherited) }
  if (AMsg.CharCode = VK_ESCAPE) and (fsModal in FormState) and not LooksAtEscape then
  begin
    ModalResult := mrCancel;
    AMsg.Result := 1;
  end
  else
  if AMsg.CharCode = VK_TAB then
  begin
    NavigateFocus(GetKeyState(VK_SHIFT) >= 0);
    AMsg.Result := 1;
  end
  else
  { Show 로 띄웠고 취소 단추도 없다: 띄운 쪽이 결과를 본다 }
  if (AMsg.CharCode = VK_ESCAPE) and not LooksAtEscape and not HasCancelButton(Self) then
  begin
    ModalResult := mrCancel;
    AMsg.Result := 1;
  end
  else
    inherited;
end;

procedure TDialog.WMStartUp(var AMessage: TMessage);
begin
  inherited;  { DoStartUp 실행 }

  { 키보드 우선 — 표시 시 포커스가 지정되지 않았으면 첫 TabStop 컨트롤을 선택.
    DoStartUp/생성자에서 ActiveControl 을 명시한 다이얼로그는 그대로 둔다(무영향). }
  if HandleAllocated and (ActiveControl = nil) then
  begin
    try
      SelectFirst;
    except
      { fail-safe: 포커스 가능한 컨트롤이 없거나 표시 타이밍 경합 — 무시 }
    end;

    // 주의: SelectFirst 도 VCL 기록만 바꾸고 끝날 수 있다 — 실제 포커스를 한 번 더 맞춘다.
    SyncKeyboardFocus;
  end;
end;

function TDialog.ResolveHostForm: TCustomWinForm;
begin
  { 주의: 고르는 차례: 명시된 HostForm → 이미 지정된 PopupParent → DialogOwner(활성 모달 → 호스트 창 → 메인 폼).
    창이 하나뿐인 앱에서는 호스트 창 = 메인 폼이라 메인 폼 가운데에 뜬다. }
  if Assigned(FHostForm) then
  begin
    Exit(FHostForm);
  end;

  // 우리가 CreateParams 에서 스스로 세운 값은 「지정」이 아니다 — 띄우는 시점의 활성 폼을 다시 본다.
  if Assigned(PopupParent) and (PopupParent <> FAutoPopupParent) then
  begin
    Exit(PopupParent);
  end;

  Result := DialogOwner(Self);
end;

function TDialog.ShowModal: Integer;
begin
  { ModalInside = miInside 로 청한 대화상자만 지금 활성 창 <b>안에</b> 띄운다(Vcl.Base.Forms.TForm.ModalHost —
    기본은 제 창). 그때는 제 창이 없으니 주인 창·배율·가운데 맞추기(아래)를 하지 않는다 — 그것들은 창을 먼저
    만들어 버린다. }
  if Assigned(ModalHost) then
  begin
    ReleaseCapture;
    Inc(GModalDialogCount);
    try
      Result := inherited ShowModal;
    finally
      Dec(GModalDialogCount);
      FShownModal := False;
      EndCountdown;
    end;
    Exit;
  end;

  { 주의: <b>PopupParent 를 메인 폼으로 <u>덮어쓰지</u> 않는다.</b> 창을 여럿 띄우고
    각 창을 바탕화면 소속으로 두는 앱(MainFormOnTaskBar=False)에서는, 소유된 창이
    <b>주인 위에만</b> 있으면 되므로 대화상자가 <b>부른 창 뒤로 숨는다</b> — 모달이라
    입력은 막혀 있는데 물음은 안 보여, 사용자에게는 앱이 멈춘 것으로 읽힌다.
    자리도 엉뚱해진다(두 번째 모니터에서 물었는데 답은 첫 모니터에 뜬다). }
  PopupParent := ResolveHostForm;
  // 이제부터는 지정된 값이다 — 다음 ShowModal 은 같은 주인을 쓴다.
  FAutoPopupParent := nil;
  // 제 제목 줄을 먼저 — 가운데 자리는 그것까지 더한 크기로 잰다.
  EnsureDialogTitleBar;
  AlignToHostDpi;
  CenterOnHostForm;

  { ※주인 창은 대개 <c>CreateParams</c> 가 핸들을 만들 때 이미 <c>PopupParent</c> 로 세워 두어
    여기 대입은 같은 값이라 아무 일도 하지 않는다. 주의: 값이 <b>다르면</b>(만든 뒤 다른 창에서
    띄웠거나 <c>HostForm</c> 을 나중에 정했으면) VCL 세터가 <c>RecreateWnd</c> 로 창을 다시
    만든다 — 주인을 바꾸는 길이 그것뿐이라 그때는 감수한다.
    주의: <c>Application.NormalizeTopMosts</c> 를 부르지 않는다 — 그것은 「항상 위」 창을
      <c>HWND_NOTOPMOST</c> 로 내리는데, 그 호출은 창을 <b>일반 창 가운데 맨 앞</b>으로
      끌어올린다. 가리려던 창을 되레 앞으로 내보내는 셈이다. }

  { 모달이 떠 있는 동안 메인 폼 NC 가드(WMActivate/WMNCActivate)가 active 를
    유지하도록 카운터 증가 — 다이얼로그가 닫힐 때 테두리 재도색 깜빡임 방지. }
  { 주의: <b>웹뷰(Chromium) 입력칸에서 글을 치다 뜬 모달은 포인터가 사라진다.</b> 웹뷰는 입력 중 포인터를 감추고
    마우스 캡처를 쥐고 있어, 그대로 모달 창이 뜨면 창 위에서도 포인터가 안 보인다(AI 채팅의 「도구 서버를 켤까요?」
    따위). 대화상자마다 고칠 일이 아니라 <b>모달이 뜨는 길목</b>에서 캡처를 풀고 화살표를 세운다. }
  ReleaseCapture;
  Winapi.Windows.SetCursor(LoadCursor(0, IDC_ARROW));

  Inc(GModalDialogCount);
  try
    Result := inherited ShowModal;
  finally
    Dec(GModalDialogCount);
    FShownModal := False;
    EndCountdown;
  end;
end;

threadvar
  { 이 스레드에서 세고 있는 대화상자 — 나중에 시작한 것부터(FOuterCounting 으로 잇는다) }
  GCounting: TDialog;

{ 사용자가 AWindow 에서 키나 단추를 눌렀다(Vcl.Base.Forms.UserInputHook): 그 대화상자는 더 세지 않는다. }
procedure StopCountdownsAt(AWindow: HWND);
begin
  var LDialog := GCounting;
  while Assigned(LDialog) do
  begin
    var LOuter := LDialog.FOuterCounting;
    if LDialog.InputIsHere(AWindow) then
    begin
      LDialog.EndCountdown;
    end;
    LDialog := LOuter;
  end;
end;

{ AParent 아래의 보이는 컨트롤 가운데 AWanted 가 고른 첫째. }
function FindShown(AParent: Vcl.Base.Controls.TControl;
  const AWanted: TFunc<Vcl.Base.Controls.TControl, Boolean>): Vcl.Base.Controls.TControl;
begin
  for var I := 0 to AParent.ChildCount - 1 do
  begin
    var LChild := AParent.Children[I];
    if not LChild.OwnVisible then
    begin
      Continue;
    end;

    if AWanted(LChild) then
    begin
      Exit(LChild);
    end;

    Result := FindShown(LChild, AWanted);
    if Assigned(Result) then
    begin
      Exit;
    end;
  end;

  Result := nil;
end;

destructor TDialog.Destroy;
begin
  { 이벤트 안에서 해제돼도 타이머와 목록에 이 창이 남지 않는다 }
  EndCountdown;
  inherited;
end;

procedure TDialog.SetTimeout(AValue: Integer);
begin
  FTimeout := AValue;
  if FShownModal then
  begin
    EndCountdown;
    BeginCountdown;
  end;
end;

procedure TDialog.BeginCountdown;
begin
  if (FTimeout <= 0) or (csDesigning in ComponentState) or Assigned(FCountTimer) then
  begin
    Exit;
  end;

  FTimedOut := False;
  var LWindow := WindowControl;
  FCountScope := if Assigned(LWindow) then LWindow.ModalScope else nil;
  FOuterCounting := GCounting;
  GCounting := Self;
  FCountTimer := TTimer.Create(nil);
  FCountTimer.Interval := CountdownFirstInterval;
  FCountTimer.OnTimer := CountdownTick;
  FCountdown.Start(FTimeout);
  FCountShown := FCountdown.Text;
  ShowCountdown(FCountShown);
end;

procedure TDialog.EndCountdown;
begin
  if not Assigned(FCountTimer) then
  begin
    Exit;
  end;

  FreeAndNil(FCountTimer);
  FTimedOut := False;

  if GCounting = Self then
  begin
    GCounting := FOuterCounting;
  end
  else
  begin
    var LInner := GCounting;
    while Assigned(LInner) do
    begin
      if LInner.FOuterCounting = Self then
      begin
        LInner.FOuterCounting := FOuterCounting;
        Break;
      end;
      LInner := LInner.FOuterCounting;
    end;
  end;
  FOuterCounting := nil;

  if not (csDestroying in ComponentState) then
  begin
    ShowCountdown('');
  end;
end;

function TDialog.CountdownBlocked: Boolean;
begin
  var LWindow := WindowControl;
  if not Assigned(LWindow) or (LWindow.Handle = 0) then
  begin
    Exit(True);
  end;

  { 모달 창은 다른 창을 못 쓰게 한다(우리 것도 Windows 의 것도). 창 안에 뜨는 것은 그 창의 ModalScope 를 가져간다. }
  if not IsWindowEnabled(GetAncestor(LWindow.Handle, GA_ROOT)) or (LWindow.ModalScope <> FCountScope) then
  begin
    Exit(True);
  end;

  { 폼 안 대화상자(TInlineDialog) }
  Result := Assigned(FindShown(Self,
    function(AControl: Vcl.Base.Controls.TControl): Boolean
    begin
      Result := Supports(AControl, IModalScope);
    end));
end;

procedure TDialog.CountdownTick(ASender: TObject);
begin
  FCountdown.Poll(CountdownBlocked);

  { 주의: 이미 닫히기로 정해졌으면(사용자가 눌렀다) 손대지 않는다 — 고른 값이 시간 초과 값으로 바뀐다. }
  if FCountdown.Paused or FTimedOut or (ModalResult <> mrNone) then
  begin
    Exit;
  end;

  var LRemaining := FCountdown.Remaining;
  if LRemaining = 0 then
  begin
    FTimedOut := True;
    { 코드가 펼쳐 둔 목록·메뉴는 제 루프로 돈다 — 그것이 끝나야 이 창의 루프가 결과를 본다 }
    CloseUnrelatedPopups(nil);
    CloseAllBarPopups;
    ModalResult := if FTimeoutResult = mrNone then TD_TIMEOUT else FTimeoutResult;
    Exit;
  end;

  FCountTimer.Interval := Min(CountdownInterval, LRemaining);

  var LText := FCountdown.Text;
  if LText <> FCountShown then
  begin
    FCountShown := LText;
    ShowCountdown(LText);
  end;
end;

function TDialog.ModalCloseQuery: Boolean;
begin
  Result := False;
  try
    Result := inherited ModalCloseQuery;
  finally
    if FTimedOut and not Result then
    begin
      EndCountdown;
    end;
  end;
end;

procedure TDialog.WMEnable(var AMessage: TMessage);
begin
  inherited;

  { 모달이 위에 뜨는 때와 닫히는 때를 바로 안다 — 틱 사이에 뜨고 닫혀도 그 시간은 세지 않는다 }
  if not Assigned(FCountTimer) then
  begin
    Exit;
  end;

  if AMessage.WParam = 0 then
  begin
    FCountdown.Pause;
  end
  else
  begin
    FCountdown.Resume;
  end;
end;

function TDialog.InputIsHere(AWindow: HWND): Boolean;
begin
  if CountdownBlocked then
  begin
    Exit(False);
  end;

  { 이 대화상자가 맨 위의 모달이면 열려 있는 목록·메뉴는 여기서 연 것이다(제 창으로 뜨고, 주인 창이 없을 수 있다) }
  var LRoot := GetAncestor(AWindow, GA_ROOT);
  var LForm := Vcl.Base.Forms.FormOfWindow(LRoot);
  if (LForm is TPopupControl) or IsBarPopup(LForm) then
  begin
    Exit(True);
  end;

  var LMine := GetAncestor(WindowControl.Handle, GA_ROOT);
  while LRoot <> 0 do
  begin
    if LRoot = LMine then
    begin
      Exit(True);
    end;
    LRoot := GetWindow(LRoot, GW_OWNER);
  end;

  Result := False;
end;

procedure TDialog.ShowCountdown(const AText: string);
begin
  var LFooter := TDialogFooter(FindShown(Self,
    function(AControl: Vcl.Base.Controls.TControl): Boolean
    begin
      Result := AControl is TDialogFooter;
    end));

  if Assigned(LFooter) and LFooter.ShowCountdown(AText) then
  begin
    ShowInTitle('');
  end
  else
  begin
    ShowInTitle(AText);
  end;
end;

procedure TDialog.ShowInTitle(const AText: string);
begin
  { 그사이 앱이 제목을 바꿨으면 그것이 새 제목이다 }
  if (FTitleShown <> '') and (Caption <> FTitleShown) then
  begin
    FTitleShown := '';
  end;

  if AText = '' then
  begin
    if FTitleShown <> '' then
    begin
      Caption := FTitleBefore;
    end;
    FTitleShown := '';
  end
  else
  begin
    if FTitleShown = '' then
    begin
      FTitleBefore := Caption;
    end;
    FTitleShown := if FTitleBefore = '' then AText else FTitleBefore + ' - ' + AText;
    Caption := FTitleShown;
  end;

  { 창 안에 뜬 대화상자의 제목은 그것을 담은 틀이 그린다 }
  if Assigned(Parent) then
  begin
    Parent.Invalidate;
  end;
end;

procedure TDialog.CenterOnMainForm;
begin
  // 이름만 남긴다 — 부르는 곳이 깨지지 않도록. 동작은 CenterOnHostForm 하나다.
  CenterOnHostForm;
end;

{ 주의: 대화상자 위의 포인터가 <b>숨겨져 있거나 비어 있으면</b> 되살린다 — 웹뷰 입력칸에서 글을 치다 뜬 모달에서는
  포인터가 사라진다. 숨김에는 두 갈래가 있다. ① 타자 중 숨김(Windows 「입력 중 포인터 숨기기」)은
  <b>마우스가 움직여야</b> 풀리는데 모달이 뜬 직후엔 움직임이 이 창으로 안 온다 → 보이는 상태가 아니면 1픽셀 흔들고 되돌려 푼다.
  ② 웹뷰가 남긴 <c>SetCursor(0)</c> → 대화상자 위에서 커서가 비어 있으면 화살표로 채운다(<c>WMSetCursor</c>). }
procedure RestorePointer;
begin
  var LInfo := Default(TCursorInfo);
  LInfo.cbSize := SizeOf(LInfo);

  if (not GetCursorInfo(LInfo)) or ((LInfo.flags and CURSOR_SHOWING) <> 0) then
  begin
    Exit;
  end;

  var LInputs: array[0..1] of TInput;
  FillChar(LInputs, SizeOf(LInputs), 0);
  LInputs[0].Itype := INPUT_MOUSE;
  LInputs[0].mi.dx := 1;
  LInputs[0].mi.dwFlags := MOUSEEVENTF_MOVE;
  LInputs[1].Itype := INPUT_MOUSE;
  LInputs[1].mi.dx := -1;
  LInputs[1].mi.dwFlags := MOUSEEVENTF_MOVE;
  SendInput(2, LInputs[0], SizeOf(TInput));
end;

procedure TDialog.WMSetCursor(var AMessage: TWMSetCursor);
begin
  inherited;

  if (AMessage.HitTest = HTCLIENT) and (Winapi.Windows.GetCursor = 0) then
  begin
    Winapi.Windows.SetCursor(LoadCursor(0, IDC_ARROW));
  end;
end;

procedure TDialog.DoShow;
begin
  inherited;

  RestorePointer;

  var LHost := PopupParent;
  if Assigned(LHost) and LHost.HandleAllocated and HandleAllocated then
  begin
    { 주인 창을 <b>이 창 바로 아래</b>에 놓는다 — 활성은 건드리지 않는다(모달의 것이다). }
    SetWindowPos(LHost.Handle, Handle, 0, 0, 0, 0,
      SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
  end;

  { OnShow 뒤, 창이 그려진 때부터 센다(TCountdown) — 거기서 자료를 읽거나 그리는 시간에 창이 닫히지 않게 }
  if Modal and not FShownModal then
  begin
    FShownModal := True;
    BeginCountdown;
  end;
end;

procedure TDialog.AlignToHostDpi;
begin
  var LHost := ResolveHostForm;
  if not Assigned(LHost) then
  begin
    Exit;
  end;

  var LTargetPPI := LHost.CurrentPPI;
  if LHost.HandleAllocated then
  begin
    var LMon := Screen.MonitorFromWindow(LHost.Handle);
    if Assigned(LMon) and (LMon.PixelsPerInch > 0) then
    begin
      LTargetPPI := LMon.PixelsPerInch;
    end;
  end;

  var LOldPPI := CurrentPPI;
  if (LTargetPPI <= 0) or (LOldPPI <= 0) or (LTargetPPI = LOldPPI) then
  begin
    Exit;
  end;

  var LClientW := ClientWidth;
  var LClientH := ClientHeight;

  ScalingFlags := ScalingFlags - [sfWidth, sfHeight];
  ScaleForPPI(LTargetPPI);

  { VCL 이 창 크기를 옮겼으면 그대로 두고, 건너뛰었으면 우리가 옮긴다. }
  if ClientWidth = LClientW then
  begin
    ClientWidth := MulDiv(LClientW, LTargetPPI, LOldPPI);
  end;

  if ClientHeight = LClientH then
  begin
    ClientHeight := MulDiv(LClientH, LTargetPPI, LOldPPI);
  end;
end;
procedure TDialog.CenterOnHostForm;
begin
  { 창끼리 잰다 - Left/Top 은 화면 픽셀이지만 Width/Height 는 배율 전의 클라이언트 크기라 섞으면 어긋난다. }
  HandleNeeded;
  var LWindow: TRect;
  GetWindowRect(Handle, LWindow);
  var LHost := ResolveHostForm;
  if (not Assigned(LHost)) or (not LHost.HandleAllocated) then
  begin
    { 주의: 주인 창이 없으면(메인 폼 전 로그인 따위) 생성자가 둔 화면 밖 자리(-10000)에 그대로 뜬다 —
      마우스가 있는 모니터의 작업 영역 가운데에 놓는다. }
    var LMon := Screen.MonitorFromPoint(Mouse.CursorPos);
    if not Assigned(LMon) then
    begin
      LMon := Screen.PrimaryMonitor;
    end;

    if Assigned(LMon) then
    begin
      var LWork := LMon.WorkareaRect;
      Left := LWork.Left + System.Math.Max(0, (LWork.Width - LWindow.Width) div 2);
      Top := LWork.Top + System.Math.Max(0, (LWork.Height - LWindow.Height) div 2);
    end;

    Exit;
  end;

  var LHostWindow: TRect;
  GetWindowRect(LHost.Handle, LHostWindow);
  var LLeft := LHostWindow.Left + (LHostWindow.Width - LWindow.Width) div 2;
  var LTop := LHostWindow.Top + (LHostWindow.Height - LWindow.Height) div 2;

  { 주의: 주인 창이 화면 가장자리에 걸쳐 있으면 대화상자가 화면 밖으로 나간다 —
    <b>그 창이 놓인</b> 모니터의 작업 영역 안으로 되돌린다. }
  var LMon := Screen.MonitorFromWindow(LHost.Handle);
  if Assigned(LMon) then
  begin
    var LWork := LMon.WorkareaRect;
    Left := EnsureRange(LLeft, LWork.Left, System.Math.Max(LWork.Left, LWork.Right - LWindow.Width));
    Top := EnsureRange(LTop, LWork.Top, System.Math.Max(LWork.Top, LWork.Bottom - LWindow.Height));
    Exit;
  end;

  Left := LLeft;
  Top := LTop;
end;

procedure TDialog.ApplyDwmTheme;
var
  LDarkMode: BOOL;
  LBorderColor: COLORREF;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  LDarkMode := IsDarkTheme;
  DwmSetWindowAttribute(Handle, DWMWA_USE_IMMERSIVE_DARK_MODE, @LDarkMode, SizeOf(LDarkMode));

  { CSS 스타일 해석 — StyleClass 미지정이면 다이얼로그 기존 기본값으로 폴백. }
  var LStyle := ResolvedStyle;

  { 다이얼로그: DWM 테두리 — border-color 우선, 아니면 DialogBorder(border.strong) 통일 }
  LBorderColor := ColorToRGB(PickColor(LStyle.BorderColor, Theme('border.strong')));
  DwmSetWindowAttribute(Handle, 34 {DWMWA_BORDER_COLOR}, @LBorderColor, SizeOf(LBorderColor));

  { Windows 11: 다이얼로그는 살짝만 둥글게 (3=RoundSmall) — 메인 폼과 톤 구분.
    radius: 미설정(<0)=기존 RoundSmall(3), 0=각짐(1), >0=RoundSmall(3) 유지.
    DWM corner 는 4단계뿐이라 radius 픽셀값은 sharp 여부만 반영. }
  var LRadiusVal := PickInt(LStyle.Radius, -1);
  var LCornerPref: DWORD := 3 {DWMWCP_ROUNDSMALL};
  if LRadiusVal = 0 then
  begin
    LCornerPref := 1 {DWMWCP_DONOTROUND};
  end;

  DwmSetWindowAttribute(Handle, 33 {DWMWA_WINDOW_CORNER_PREFERENCE},
    @LCornerPref, SizeOf(LCornerPref));

  { OS 캡션바 색을 테마와 동기화 (Win11 22000+; Win10 미지원 시 실패 무해).
    ::caption 파트 — 폼 프레임 자체가 아니라 OS 네이티브 캡션바라는 하위 요소를 가리킨다.
    미지정 시 기존 리터럴 = 회귀 0. }
  var LCaptionStyle := ResolvedPartStyle('caption');
  var LCapColorVal: TColor;
  ResolveStyleColor(LCaptionStyle.Bg, Theme('caption.bg'), LCapColorVal);
  var LCapColor := ColorToRGB(LCapColorVal);
  DwmSetWindowAttribute(Handle, 35 {DWMWA_CAPTION_COLOR}, @LCapColor, SizeOf(LCapColor));

  var LTxtColorVal: TColor;
  ResolveStyleColor(LCaptionStyle.Fg, Theme('text'), LTxtColorVal);
  var LTxtColor := ColorToRGB(LTxtColorVal);
  DwmSetWindowAttribute(Handle, 36 {DWMWA_TEXT_COLOR}, @LTxtColor, SizeOf(LTxtColor));
end;
{$ENDREGION}

{ 창 가장자리에서 마우스 리사이즈를 받을 밴드 폭. SC 컨트롤이 이 폭 안에서 히트 테스트를
  폼에게 넘긴다(TCustomControl.WMNCHitTest 참조).

  주의: 최대화 상태에서는 0 을 돌려준다 — 리사이즈할 것이 없는데 가장자리를 통과시키면
  최대화된 창의 캡션 버튼·콘텐츠 가장자리가 먹통이 된다. }
function FramelessResizeBand(AForm: TCustomWinForm): Integer;
begin
  Result := 0;

  if not (AForm is TFramelessForm) then
  begin
    Exit;
  end;

  if IsZoomed(AForm.Handle) then
  begin
    Exit;
  end;

  if TFramelessForm(AForm).BorderStyle in [bsNone, bsSingle, bsDialog, bsToolWindow] then
  begin
    Exit;   // 크기를 바꿀 수 없는 창이면 밴드도 없다
  end;

  Result := TFramelessForm(AForm).FResizeBorder;
end;

var
  FormsResStrings: array[0..3] of TResStringItem;

initialization
  FormsResStrings[0].Res := @SFormAccMoreItemsFormat; FormsResStrings[0].Name := 'SFormAccMoreItemsFormat';
  FormsResStrings[1].Res := @SFormAccValueNo; FormsResStrings[1].Name := 'SFormAccValueNo';
  FormsResStrings[2].Res := @SFormAccValueEmpty; FormsResStrings[2].Name := 'SFormAccValueEmpty';
  FormsResStrings[3].Res := @SFormCaptionButtonsUnsupportedFormat; FormsResStrings[3].Name := 'SFormCaptionButtonsUnsupportedFormat';
  RegisterLangStrings('Vcl.Forms', FormsResStrings);
  { 주의: Vcl.Controls 는 Vcl.Forms 을 알 수 없다(반대 방향 의존). 프레임리스 폼 쪽에서 자기 밴드 폭을
    등록해 준다 — UIASetPlainTextFunc 와 같은 방식이다. }
  SetFramelessBandFunc(FramelessResizeBand);
  UserInputHook := StopCountdownsAt;
  EditFinisher := FinishEditBeforeCommand;
  FieldKeyPresser := PressFieldKey;

finalization
  EditFinisher := nil;
  FieldKeyPresser := nil;
  FreeAndNil(GFocusWatchers);
  UserInputHook := nil;
  SetFramelessBandFunc(nil);
  UnregisterLangStrings(FormsResStrings);

end.
