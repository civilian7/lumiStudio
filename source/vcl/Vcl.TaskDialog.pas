/// <summary>
///   Windows TaskDialog 의 <b>모양</b>을 우리 스택으로 옮긴 다이얼로그.
///   주 지시문(Instruction) + 본문(Content) + 커맨드 링크 + 라디오 + 확장 영역 +
///   확인 체크박스 + 푸터 노트를 지원합니다.
/// </summary>
/// <remarks>
///   <para>주의: 네이티브 <c>TaskDialogIndirect</c> 를 쓰지 않는 이유 — <c>TASKDIALOGCONFIG</c> 에는
///   색 필드가 없고, 본문 텍스트가 실제 STATIC 컨트롤이 아니라 다이얼로그가 <c>DrawThemeText</c> 로
///   직접 그리기 때문에 <c>WM_CTLCOLOR*</c> 서브클래싱 우회도 통하지 않는다. 다크 모드 대응도
///   비공식 API에 기대야 하고 Windows 빌드마다 다르며, 잘 돼야 밝게/어둡게 둘 중 하나다.
///   우리 테마는 팔레트 프리셋 + accent 파생 토큰이라 네이티브로는 원리적으로 맞출 수 없다.</para>
///
///   <para>색은 전부 테마 토큰에서 온다 — 본문 <c>bg</c> / 버튼 밴드 <c>bg.secondary</c> /
///   푸터 <c>bg.tertiary</c> / 주 지시문 <c>accent</c>(대비 부족 시 <c>text</c> 폴백) /
///   아이콘 <c>accent</c>·<c>status.warning</c>·<c>status.danger</c>·<c>status.success</c>.
///   <c>Vcl.Style</c> 캐스케이드에 <c>taskdialog.*</c> 파트를 열어 두어 프리셋이 개별로 덮을 수 있다.</para>
/// </remarks>
unit Vcl.TaskDialog;

interface

{$REGION 'uses'}
uses
  System.Classes,
  System.UITypes,
  Vcl.WinControls,
  Vcl.ExtCtrls,   // TTimer — 자동 닫힘 카운트다운
  Vcl.WinForms,
  Vcl.Controls,
  Vcl.Direct2D,
  Vcl.Buttons,
  Vcl.CheckControls,
  Vcl.Forms,
  Vcl.Labels,
  Vcl.Panel,
  Vcl.UIAProvider;   { IAccessibleControl — 접근성 계약 }
{$ENDREGION}

type
  /// <summary>다이얼로그 아이콘 종류. 색은 테마 토큰에서 정해진다.</summary>
  TTaskDialogIcon = (
    tdiNone,
    tdiInfo,
    tdiWarning,
    tdiError,
    tdiQuestion,
    tdiSuccess,
    tdiShield,

    /// <summary>
    ///   앱이 정한 아이콘. <c>IconName</c>·<c>IconColor</c> 를 함께 채웁니다.
    /// </summary>
    tdiCustom
  );

  /// <summary>공용 버튼 종류.</summary>
  TTaskDialogButton = (
    tdbOK,
    tdbYes,
    tdbNo,
    tdbCancel,
    tdbRetry,
    tdbClose
  );

  /// <summary>다이얼로그에 표시할 공용 버튼이나 기본 버튼 후보를 지정하는 집합.</summary>
  TTaskDialogButtons = set of TTaskDialogButton;

  /// <summary>
  ///   커맨드 링크 — 큰 제목 한 줄 + 작은 설명 여러 줄을 가진 선택 버튼.
  /// </summary>
  /// <remarks>
  ///   TaskDialog 의 command link 대응. 눌리면 <see cref="TTaskDialog"/> 가 곧바로 닫히고
  ///   해당 링크 인덱스를 결과로 돌려준다.
  /// </remarks>
  TCommandLink = class(TButtonControl, IAccessibleControl)
  private
    FNote: string;
    FTitle: string;

    procedure SetNote(const AValue: string);
    procedure SetTitle(const AValue: string);
  protected
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;

    { IAccessibleControl — 이름은 <b>제목</b>, 값은 <b>설명</b>이다. }
    /// <remarks>
    ///   주의: <c>Caption</c> 을 쓰지 않는다 — 커맨드 링크는 제목·설명 두 줄을 <b>직접</b>
    ///   그리므로 Caption 이 비어 있다. 베이스의 구현을 그대로 물려받으면 낭독기가
    ///   <b>이름 없는 버튼</b>을 읽는다.
    /// </remarks>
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
    /// <summary>제목·설명을 담는 데 필요한 높이를 잰다(폭이 정해져야 한다).</summary>
    /// <param name="ATitle">제목 줄.</param>
    /// <param name="ANote">설명. 비어 있으면 제목 높이만 센다.</param>
    /// <param name="AWidth">배치될 폭(픽셀).</param>
    /// <param name="APPI">현재 DPI. 96 이면 논리 크기 그대로.</param>
    /// <returns>필요한 높이(픽셀).</returns>
    class function MeasureHeight(const ATitle, ANote: string; AWidth, APPI: Integer): Integer;

    /// <summary>큰 글씨 제목.</summary>
    property Title: string read FTitle write SetTitle;
    /// <summary>제목 아래 작은 설명. 비어 있으면 제목만 그린다.</summary>
    property Note: string read FNote write SetNote;
  end;

  /// <summary>
  ///   테마를 따르는 TaskDialog. 설정한 뒤 <see cref="Execute"/> 로 띄운다.
  /// </summary>
  /// <remarks>
  ///   <para>결과 값 — 공용 버튼은 <c>mrOk</c>/<c>mrYes</c>/<c>mrNo</c>/<c>mrCancel</c>/
  ///   <c>mrRetry</c>/<c>mrClose</c>, 커스텀 버튼은 <c>TD_CUSTOM_BASE + 인덱스</c>,
  ///   커맨드 링크는 <c>TD_LINK_BASE + 인덱스</c> 다.</para>
  /// </remarks>
  TCustomTaskDialog = class(TDialog)
  private
    FButtons: TTaskDialogButtons;
    FCommandLinkNotes: TStringList;
    FCommandLinks: TStringList;
    FContent: string;
    FCustomButtons: TStringList;
    FDefaultButton: TTaskDialogButton;
    FExpandControlText: string;
    FExpanded: Boolean;
    FExpandedText: string;
    FFooterIcon: TTaskDialogIcon;
    FFooterText: string;
    FIcon: TTaskDialogIcon;
    FInstruction: string;
    FRadioButtons: TStringList;
    FRadioIndex: Integer;
    FDialogWidth: Integer;
    FTimeout: Integer;
    FTimeoutResult: Integer;
    FVerificationChecked: Boolean;
    FVerificationText: string;

    FBandButtons: TArray<TButton>;

    /// <summary>기본 단추 — 창이 뜰 때 여기에 포커스를 준다.</summary>
    FBtnDefault: TButton;
    FBtnExpander: TButton;
    FChkVerify: TCheckBox;
    FIconColor: TColor;
    FIconName: string;
    FLblContent: TLabel;
    FLblExpanded: TLabel;
    FLblFooter: TLabel;
    FLblInstruction: TLabel;
    FLinks: TArray<TCommandLink>;
    FPanelBand: TPanel;
    FPanelBody: TPanel;
    FPanelNote: TPanel;
    FRadios: TArray<TRadioButton>;

    { 자동 닫힘 — 남은 시간을 세는 타이머와 그것을 보여 주는 라벨. Timeout=0 이면 둘 다 nil. }
    FLblCountdown: TLabel;
    FRemainMs: Integer;
    FTimer: TTimer;

    /// <summary>본문·밴드·푸터 패널과 자식들을 만든다(높이는 Relayout 이 정한다).</summary>
    procedure Build;
    /// <summary>공용/커스텀 버튼을 만든다(위치는 LayoutButtons 가 정한다).</summary>
    procedure BuildButtons;
    /// <summary>버튼을 밴드 오른쪽부터 채운다.</summary>
    procedure LayoutButtons;
    /// <summary>버튼과 확인 체크박스가 한 줄에 들어가도록 필요하면 폭을 넓힌다.</summary>
    procedure EnsureWidth;
    /// <summary>아이콘 이름·색을 종류에서 정한다.</summary>
    procedure ResolveIcon;

    procedure DoButtonClick(ASender: TObject);
    procedure DoExpanderClick(ASender: TObject);
    procedure DoLinkClick(ASender: TObject);
    procedure DoRadioClick(ASender: TObject);
    procedure DoVerifyClick(ASender: TObject);
    /// <summary>남은 시간을 1초 단위로 갱신하고, 다 되면 다이얼로그를 닫는다.</summary>
    procedure DoTimerTick(ASender: TObject);
    /// <summary>남은 시간을 사람이 읽는 문구로. 초 단위로 올림한다(0.2초 남았는데 '0초'는 이상하다).</summary>
    function  CountdownText: string;

    function  BodyTextLeft: Integer;
    /// <summary>
    ///   콘텐츠 패널이 이미 두고 있는 사방 여백(px). 본문 <b>위</b>와 맨 아래 밴드
    ///   <b>아래</b>에만 이 여백이 더해져, 같은 값을 넣어도 눈에는 한쪽만 넓어 보인다.
    /// </summary>
    /// <returns>콘텐츠 패널의 여백. 패널이 없으면 0.</returns>
    function  BodyOuterPad: Integer;
    function  BodyTextWidth: Integer;
    /// <summary>DPI 스케일(96 기준 논리값 → 현재 픽셀).</summary>
    function  Sc(AValue: Integer): Integer;

    /// <summary>단추 크기·밴드 높이(96DPI 논리값을 현재 DPI 로 환산).</summary>
    /// <remarks>
    ///   주의: <b>단추 줄은 <c>Density</c> 와 무관하게 늘 고밀도다</b> — 까닭은 구현부 주석.
    ///   <c>Density</c> 는 본문(여백·글자)에만 쓰인다.
    /// </remarks>
    function  BtnW: Integer;
    function  BtnH: Integer;
    function  BandH: Integer;
  protected
    procedure DoStartUp; override;
    /// <summary>본문을 세로로 흘려 배치하고 다이얼로그 높이를 확정한다.</summary>
    procedure Relayout;
    procedure Resize; override;
  public
    /// <summary>커맨드 링크·커스텀 버튼·라디오 항목 목록을 만들고 확인 버튼과 정보 아이콘을 기본으로 설정한다.</summary>
    constructor CreateNew(AOwner: TComponent; Dummy: Integer = 0); override;
    destructor Destroy; override;

    /// <summary>커맨드 링크를 하나 붙입니다.</summary>
    /// <param name="ATitle">큰 글씨 제목.</param>
    /// <param name="ANote">제목 아래 설명. 생략하면 제목만 나옵니다.</param>
    procedure AddCommandLink(const ATitle: string; const ANote: string = '');

    /// <summary>커스텀 버튼을 하나 붙입니다(공용 버튼 왼쪽에 놓입니다).</summary>
    /// <param name="ACaption">버튼 캡션.</param>
    procedure AddCustomButton(const ACaption: string);

    /// <summary>라디오 항목을 하나 붙입니다.</summary>
    /// <param name="ACaption">항목 캡션.</param>
    procedure AddRadioButton(const ACaption: string);

    /// <summary>다이얼로그를 모달로 띄웁니다.</summary>
    /// <returns>
    ///   선택 결과. 공용 버튼은 <c>mrOk</c> 등, 커스텀 버튼은 <c>TD_CUSTOM_BASE + 인덱스</c>,
    ///   커맨드 링크는 <c>TD_LINK_BASE + 인덱스</c>.
    /// </returns>
    function Execute: Integer;

    /// <summary>메시지 한 건을 바로 띄우는 지름길.</summary>
    /// <param name="AInstruction">주 지시문(큰 글씨).</param>
    /// <param name="AContent">본문. 비워도 됩니다.</param>
    /// <param name="AIcon">아이콘 종류.</param>
    /// <param name="AButtons">표시할 공용 버튼.</param>
    /// <param name="ATimeout">
    ///   자동으로 닫힐 시간(ms). 0(기본)이면 닫히지 않습니다. 시간이 다 되면
    ///   <c>TD_TIMEOUT</c> 을 돌려줍니다(자세한 것은 <see cref="Timeout"/>).
    /// </param>
    /// <param name="ACaption">
    ///   창 제목(캡션바). 비우면(기본) <c>Application.Title</c> 을 씁니다 — Windows TaskDialog
    ///   규약대로 캡션에는 프로그램 이름을 두고, 알림의 성격은 아이콘과 주 지시문이 전달합니다.
    ///   레거시 <c>MessageBox</c> 를 옮겨 올 때처럼 제목을 따로 지정해야 할 때만 채웁니다.
    /// </param>
    /// <returns><see cref="Execute"/> 와 같은 결과 값.</returns>
    /// <param name="ADefaultButtons">
    ///   <b>기본 단추</b>(Enter 로 눌리는 것). 비우면(기본) 부정 단추(아니오 → 취소 → 닫기 차례)가
    ///   기본이고, 셋 다 없으면 확인입니다.
    /// </param>
    /// <remarks>
    ///   주의: <b>되돌릴 수 없는 동작에는 <c>[tdbNo]</c> 를 준다.</b> 확인 창은 습관적으로
    ///   Enter 를 치는 자리라, 기본이 「예」면 그 습관 하나로 지워진다.
    ///   주의: <b>집합으로 받는다</b> — 열거형에는 「지정 안 함」을 뜻하는 값이 없어, 빈 집합이
    ///     그 자리를 대신한다. 둘 이상 주면 첫 번째만 쓴다.
    /// </remarks>
    class function Show(const AInstruction, AContent: string;
      AIcon: TTaskDialogIcon = tdiInfo;
      AButtons: TTaskDialogButtons = [tdbOK];
      ATimeout: Integer = 0;
      const ACaption: string = '';
      AHost: TControl = nil;
      ADefaultButtons: TTaskDialogButtons = []): Integer;

    /// <summary>표시할 공용 버튼 집합. 기본 <c>[tdbOK]</c>.</summary>
    property Buttons: TTaskDialogButtons read FButtons write FButtons;
    /// <summary>본문 텍스트(주 지시문 아래 작은 글씨). 비워도 됩니다.</summary>
    property Content: string read FContent write FContent;
    /// <summary>Enter 로 눌리는 기본 버튼. <c>Buttons</c> 에 없으면 무시됩니다.</summary>
    property DefaultButton: TTaskDialogButton read FDefaultButton write FDefaultButton;
    /// <summary>확장 영역 토글 버튼의 캡션. 비우면 '자세히'.</summary>
    property ExpandControlText: string read FExpandControlText write FExpandControlText;
    /// <summary>확장 영역이 처음부터 펼쳐져 있는지.</summary>
    property Expanded: Boolean read FExpanded write FExpanded;
    /// <summary>확장 영역 텍스트. 비어 있으면 토글 자체가 나오지 않습니다.</summary>
    property ExpandedText: string read FExpandedText write FExpandedText;
    /// <summary>푸터 노트 아이콘.</summary>
    property FooterIcon: TTaskDialogIcon read FFooterIcon write FFooterIcon;
    /// <summary>맨 아래 푸터 노트. 비어 있으면 그 띠가 통째로 빠집니다.</summary>
    property FooterText: string read FFooterText write FFooterText;
    /// <summary>주 아이콘 종류.</summary>
    property Icon: TTaskDialogIcon read FIcon write FIcon;

    /// <summary>
    ///   주 아이콘의 SVG 이름. <c>Icon = tdiCustom</c> 일 때만 쓰입니다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>SvgIcons</c> 에 <b>실재하는 이름</b>이어야 합니다 — 없는 이름은 오류 없이
    ///    <b>빈 자리</b>로 남습니다.
    ///   주의: 종류를 늘리는 대신 이 길을 둔 까닭: 앱마다 「백업 중」·「라이선스」처럼 제 사정에
    ///    맞는 그림이 필요한데, 그것을 전부 열거형에 넣으면 <b>라이브러리가 앱의 사정을
    ///    알게 된다</b>.
    /// </remarks>
    property IconName: string read FIconName write FIconName;

    /// <summary>주 아이콘 색. <c>clDefault</c>(기본)면 테마 <c>accent</c>.</summary>
    property IconColor: TColor read FIconColor write FIconColor;

    /// <summary>
    ///   지정한 시간(ms)이 지나면 다이얼로그가 <b>스스로 닫힙니다</b>. 0(기본)이면 닫히지 않습니다.
    /// </summary>
    /// <remarks>
    ///   <para>남은 시간은 버튼 왼쪽에 '<c>5초 후 닫힘</c>' 으로 표시됩니다 — 예고 없이 사라지면
    ///   사용자는 자기가 뭘 잘못 눌렀다고 생각한다.</para>
    ///   <para>시간이 다 되어 닫히면 <see cref="Execute"/> 는 <see cref="TimeoutResult"/> 를
    ///   돌려줍니다(기본 <c>TD_TIMEOUT</c>) — 사용자가 직접 누른 것과 구별됩니다.</para>
    ///   <para>주의: 확인을 <b>받아야만</b> 하는 파괴적 동작에는 쓰지 마십시오. 자리를 비운 사이에
    ///   기본값으로 진행되는 것과 같습니다.</para>
    /// </remarks>
    property Timeout: Integer read FTimeout write FTimeout;

    /// <summary>
    ///   창 너비(96DPI 논리 px). 0(기본)이면 표준 폭(440)이고, <b>표준보다 좁게는 만들지 않으며</b> 최대 660 까지다.
    /// </summary>
    /// <remarks>
    ///   주의: 본문이 짧은 안내인데 표준 폭에서 여러 줄로 접히면 읽기 어렵다 — 그럴 때 넓혀 준다. 본문 줄바꿈은 폭에 따라 다시 잡힌다.
    ///   주의: 버튼 밴드가 더 넓게 필요하면 지금처럼 스스로 늘어난다(이 값은 <b>바닥</b>이다).
    /// </remarks>
    property DialogWidth: Integer read FDialogWidth write FDialogWidth;

    /// <summary>
    ///   시간이 다 되어 닫혔을 때 <see cref="Execute"/> 가 돌려줄 값. 기본 <c>TD_TIMEOUT</c>.
    /// </summary>
    /// <remarks>
    ///   "기다리다 지치면 기본 버튼을 누른 것으로" 하려면 <c>mrOk</c> 처럼 원하는 값을 넣으십시오.
    /// </remarks>
    property TimeoutResult: Integer read FTimeoutResult write FTimeoutResult;
    /// <summary>주 지시문(큰 글씨). 비어 있으면 본문만 나옵니다.</summary>
    property Instruction: string read FInstruction write FInstruction;
    /// <summary>선택된 라디오 인덱스. 라디오가 없으면 -1.</summary>
    property RadioIndex: Integer read FRadioIndex write FRadioIndex;
    /// <summary>확인 체크박스의 상태. 닫힌 뒤 읽어 씁니다.</summary>
    property VerificationChecked: Boolean read FVerificationChecked write FVerificationChecked;
    /// <summary>확인 체크박스 캡션(예: '다시 묻지 않음'). 비어 있으면 나오지 않습니다.</summary>
    property VerificationText: string read FVerificationText write FVerificationText;
  end;

  TTaskDialog = class(TCustomTaskDialog)
  end;

const
  /// <summary>커스텀 버튼 결과의 시작값 — 결과 = 이 값 + 버튼 인덱스.</summary>
  TD_CUSTOM_BASE = 100;
  /// <summary>커맨드 링크 결과의 시작값 — 결과 = 이 값 + 링크 인덱스.</summary>
  TD_LINK_BASE = 200;
  /// <summary>
  ///   <see cref="TTaskDialog.Timeout"/> 이 다 되어 저절로 닫혔을 때의 결과값.
  /// </summary>
  /// <remarks>
  ///   주의: 공용 버튼(<c>mrOk</c>=1..<c>mrYesToAll</c>=13)보다 크고 커스텀/링크 시작값(100/200)보다
  ///   작은 자리를 골랐다 — 어느 쪽과도 겹치지 않는다.
  /// </remarks>
  TD_TIMEOUT = 99;

/// <summary>정보 메시지를 띄웁니다(<c>ShowMessage</c> 대체).</summary>
/// <param name="AText">메시지 본문.</param>
procedure ShowInfoMessage(const AText: string; AHost: TControl = nil); overload;

/// <summary>서식 문자열로 정보 메시지를 띄웁니다(<c>ShowMessageFmt</c> 대체).</summary>
/// <param name="AText">서식 문자열(<c>Format</c> 규칙).</param>
/// <param name="AArgs">서식 인자.</param>
procedure ShowInfoMessage(const AText: string; const AArgs: array of const; AHost: TControl = nil); overload;

/// <summary>창 제목을 지정해 정보 메시지를 띄웁니다.</summary>
/// <param name="AText">메시지 본문.</param>
/// <param name="ACaption">
///   창 제목. 비우면 <c>Application.Title</c>. 자세한 것은
///   <see cref="TTaskDialog.Show"/> 의 같은 이름 인자를 참고합니다.
/// </param>
/// <remarks>
///   주의: 서식 오버로드와 헷갈리지 않습니다 — <c>array of const</c> 는 대괄호가 필수라
///   <c>ShowInfoMessage('a', ['b'])</c>(서식)와 <c>ShowInfoMessage('a', 'b')</c>(제목)가
///   컴파일 단계에서 갈립니다.
/// </remarks>
procedure ShowInfoMessage(const AText, ACaption: string; AHost: TControl = nil); overload;

/// <summary>경고 메시지를 띄웁니다.</summary>
/// <param name="AText">메시지 본문.</param>
/// <param name="ACaption">창 제목. 비우면(기본) <c>Application.Title</c>.</param>
procedure ShowWarningMessage(const AText: string; const ACaption: string = ''; AHost: TControl = nil);

/// <summary>오류 메시지를 띄웁니다.</summary>
/// <param name="AText">메시지 본문.</param>
/// <param name="ACaption">창 제목. 비우면(기본) <c>Application.Title</c>.</param>
procedure ShowErrorMessage(const AText: string; const ACaption: string = ''; AHost: TControl = nil);

/// <summary>예/아니오를 묻습니다.</summary>
/// <param name="AText">질문. 생략 인자만 쓰면 이것이 <b>주 지시문(큰 글씨)</b>이 됩니다.</param>
/// <param name="AInstruction">
///   주 지시문을 따로 두고 싶을 때만 채웁니다. 채우면 이것이 큰 글씨가 되고
///   <c>AText</c> 는 그 아래 본문으로 내려갑니다.
/// </param>
/// <param name="ACaption">창 제목(캡션바). 비우면(기본) <c>Application.Title</c>.</param>
/// <returns>예를 골랐으면 True.</returns>
/// <remarks>
///   주의: <b>질문 자체가 주 지시문이다.</b> TaskDialog 에서 큰 글씨는 "무엇을 물었는가" 를
///   담는 자리다. 지시문 자리에 '확인' 같은 낱말을 박으면 정보가 없는 낱말이 크게 뜨고
///   정작 읽어야 할 질문이 작은 본문으로 밀린다.
///
///   주의: 캡션바에는 <b>프로그램 이름</b>을 둔다 — Windows TaskDialog 규약이며, 캡션은 좁아
///   잘리기 쉽고 스크린리더도 주 지시문을 먼저 읽는다. 레거시 <c>MessageBox</c> 를 옮겨
///   오느라 제목이 필요하면 <c>ACaption</c> 을 채운다.
/// </remarks>
/// <summary>
///   아이콘 종류를 <b>앱이 가로채</b> 다른 그림·색으로 바꾸는 자리.
/// </summary>
/// <param name="AIcon">바꿔 달라고 들어온 종류.</param>
/// <param name="AName">쓸 SVG 이름을 채웁니다.</param>
/// <param name="AColor">쓸 색을 채웁니다.</param>
/// <returns>
///   <c>True</c> 면 채운 값을 씁니다. <c>False</c> 면 라이브러리 기본 그림으로 갑니다 —
///   <b>일부만</b> 바꾸고 나머지는 기본에 맡길 수 있습니다.
/// </returns>
type
  TTaskDialogIconResolver = reference to function(AIcon: TTaskDialogIcon;
    var AName: string; var AColor: TColor): Boolean;

/// <summary>
///   모든 태스크 다이얼로그의 아이콘 매핑을 <b>앱이 정하게</b> 합니다. <c>nil</c> 이면
///   기본으로 되돌립니다.
/// </summary>
/// <remarks>
///   주의: <b>창마다 지정하는 것과 다르다.</b> <c>tdiCustom</c> + <c>IconName</c> 은 <b>그
///    한 창</b>의 그림을 정하는 길이고, 이것은 <b>앱 전체</b>의 그림 집합을 갈아 끼우는
///    길이다 — 앱 고유의 아이콘 세트를 쓰는데 확인 창만 라이브러리 그림이면 그것만 튄다.
///   주의: <c>.fpr</c> 의 <c>InitTheme</c> 옆에서 한 번 걸어 두면 된다.
///   주의: 해석기 안에서 대화상자를 띄우지 말 것 — 그리는 도중에 불린다.
/// </remarks>
procedure SetTaskDialogIconResolver(const AResolver: TTaskDialogIconResolver);

/// <summary>예/아니오를 묻는다. 기본 버튼은 「아니오」이다.</summary>
/// <param name="AText">본문에 표시할 질문.</param>
/// <param name="AInstruction">본문 위에 큰 글씨로 표시할 주 지시문. 비우면 본문만 나온다.</param>
/// <param name="ACaption">창 제목. 비우면 <c>Application.Title</c> 을 쓴다.</param>
/// <returns>결과가 <c>mrYes</c> 이면 <c>True</c>.</returns>
function ConfirmYesNo(const AText: string; const AInstruction: string = '';
  const ACaption: string = ''; AHost: TControl = nil): Boolean;

/// <summary>
///   <b>되돌릴 수 없는</b> 동작을 묻습니다 — 기본 버튼이 <b>「아니오」</b>입니다.
/// </summary>
/// <remarks>
///   주의: <b>확인 창은 습관적으로 Enter 를 치는 자리다.</b> 기본이 「예」면 그 습관 하나로
///   지워지고 되돌릴 방법이 없다. 기본을 「아니오」로 두면 최악의 경우가 <b>아무 일도
///   안 일어나는 것</b>이 된다 — 한 번 더 눌러야 하는 비용은 그것과 비교가 안 된다.
///   주의: <b>가르는 기준은 「잘못 눌렀을 때 되돌릴 수 있는가」</b>다. 지우기·덮어쓰기·
///   초기화는 이쪽, 저장·적용·계속은 <see cref="ConfirmYesNo"/> 쪽이다.
///   주의: <b>아이콘도 다르다</b> — 물음표가 아니라 경고다. 「고를 수 있는 일」이 아니라
///   「조심할 일」이라는 뜻을 그림이 먼저 전한다.
/// </remarks>
function ConfirmDanger(const AText: string; const AInstruction: string = '';
  const ACaption: string = ''; AHost: TControl = nil): Boolean;

/// <summary>예/아니오/취소를 묻습니다 — 취소를 따로 구분해야 할 때.</summary>
/// <param name="AText">질문. 생략 인자만 쓰면 이것이 <b>주 지시문(큰 글씨)</b>이 됩니다.</param>
/// <param name="AInstruction">
///   주 지시문을 따로 두고 싶을 때만 채웁니다. 채우면 <c>AText</c> 가 본문으로 내려갑니다.
/// </param>
/// <param name="ACaption">창 제목(캡션바). 비우면(기본) <c>Application.Title</c>.</param>
/// <returns><c>mrYes</c> / <c>mrNo</c> / <c>mrCancel</c>.</returns>
/// <remarks><see cref="ConfirmYesNo"/> 과 같은 규칙입니다.</remarks>
function ConfirmCancel(const AText: string; const AInstruction: string = '';
  const ACaption: string = ''; AHost: TControl = nil): Integer;

implementation

{$REGION 'uses'}
uses
  System.Math,
  System.SysUtils,
  Winapi.Windows,
  Vcl.Base.Dialogs,
  Vcl.ButtonTypes,
  Vcl.Canvas,
  System.AppInfo,
  System.Lang,
  Vcl.Style,
  Vcl.Svg,
  Vcl.Themes,
  Vcl.Color,
  Vcl.ControlEvents;
{$ENDREGION}

const
  { 96DPI 기준 논리값 — 쓸 때 Sc() 로 현재 DPI 에 맞춘다. }
  CDLG_W        = 440;
  { 버튼·체크박스가 한 줄에 안 들어가면 이 폭까지 늘린다(네이티브 TaskDialog 도 넓어진다). }
  CDLG_MAX_W    = 660;
  CCHK_GLYPH    = 26;
  CPAD          = 20;
  CICON         = 32;
  CICON_GAP     = 16;
  CGAP          = 8;
  { 버튼 밴드 높이 — 버튼(CBTN_H=30) 위아래로 CGAP(8) 만큼만 남긴다(30 + 8*2).
    그보다 크면 버튼 아래와 테두리 사이 여백이 너무 커 보인다. 주의: 이 파일은 TDialogFooter(공용
    버튼 패널, Vcl.DialogFooter.pas)를 쓰지 않고 자체 밴드를 그리므로 이 상수는
    Vcl.TaskDialog 에만 영향을 주고 다른 다이얼로그(Vcl.InputBox 등)에는 번지지 않는다.
    FPanelNote(푸터 텍스트 밴드, 617행)는 이 값을 초기 배치용으로만 쓰고 실제 높이는
    측정된 텍스트 높이로 다시 계산되므로(1082행) 함께 영향받지 않는다. }
  CBAND_H       = 46;
  CBTN_W        = 92;
  CBTN_H        = 30;
  CBTN_GAP      = 8;
  { 주의: 버튼 줄의 좌우 여백은 본문(CPAD)보다 좁다. ContentPanel 이 이미 8 을 더하므로
    CPAD 를 그대로 쓰면 창 가장자리에서 28px 이나 떨어져 버튼이 안쪽으로 들어와 보인다.
    Windows TaskDialog 는 11px 안팎이라 그에 맞춘다(4 + 콘텐츠 패딩 8 = 12). }
  CBAND_PAD     = 4;
  CLINK_PAD     = 12;
  CLINK_ICON    = 16;
  CRADIO_H      = 24;
  CEXPANDER_H   = 30;
  { 확장 단추 사각의 왼쪽 가장자리에서 화살표까지의 거리(96DPI) — 단추 안쪽 여백 12 + 가운데 맞춤 여유 12. }
  CEXPANDER_ICON_INSET = 24;

  CFONT_INSTRUCTION = 12;
  CFONT_CONTENT     = 9;

  { 남은 시간 갱신 주기(ms). 초 단위 표시라 250ms 면 눈에는 매끄럽고 부담도 없다. }
  CTICK_MS          = 250;
  CFONT_LINK_TITLE  = 10;
  CFONT_LINK_NOTE   = 9;

  { 주 지시문에 accent 를 쓸지 정하는 최소 대비(WCGA AA 큰 글씨 기준 3:1). }
  CMIN_CONTRAST = 3.0;

  { TLabel 이 글자에 내주지 <b>않는</b> 폭. DrawTextRect 의 기본 패딩 4 가 좌우 양쪽에
    먹고 반올림 여유 2 가 더 붙는다 — TLabel.AutoSizePadWidth 가 쓰는 값과 같아야 한다.
    주의: 이 값이 실제보다 작으면 워드랩이 어긋나 글자가 잘린다(MeasureText 주석 참조). }
  CTEXT_PAD_TOTAL = 2 * 4 + 2;

{$REGION 'Standalone'}

/// <summary>TLabel 과 같은 엔진(DirectWrite)으로 텍스트 높이를 잰다.</summary>
function MeasureText(const AText: string; AWidth, AFontSize: Integer; ABold: Boolean; APPI: Integer): Integer;
begin
  if AText = '' then
  begin
    Exit(0);
  end;

  var LD2D := TD2DCanvas.Create;
  try
    { 주의: <b>그리는 라벨과 같은 배율로 잰다</b>(TLabel.AdjustBounds 도 CurrentPPI 를 준다).
      캔버스 기본값(주 모니터 배율)으로 재면 창이 더 높은 배율의 모니터에 뜰 때 적게
      재어, 두 줄 본문이 한 줄 높이에 눌려 위아래가 잘린다. }
    if APPI > 0 then
    begin
      LD2D.PPI := APPI;
    end;

    LD2D.SetFont(SLang('system.font'), AFontSize, ABold);

    { 주의: <b>DrawTextRect 의 패딩은 좌우 <u>양쪽</u>에 먹는다</b>(Vcl.Labels.pas 의
      CLabelTextPad 주석·TLabel.AutoSizePadWidth 참조 — 거기서도 `2 * LPad + 2` 로 센다).
      한쪽분만 빼면 <b>잴 때는 한 줄에 들어가는데 그릴 때는 두 줄로
      감기는</b> 폭 구간이 생기고, 라벨은 한 줄분 높이만 받아 세로 가운데 정렬로 그리므로
      글자가 위아래로 <b>동시에</b> 잘린다. }
    Result := LD2D.TextHeightForWidth(AText, AWidth - CTEXT_PAD_TOTAL);
  finally
    LD2D.Free;
  end;
end;

/// <summary>한 줄 텍스트의 폭을 잰다(줄바꿈 없음).</summary>
function MeasureTextWidth(const AText: string; AFontSize, APPI: Integer): Integer;
begin
  if AText = '' then
  begin
    Exit(0);
  end;

  var LD2D := TD2DCanvas.Create;
  try
    // MeasureText 와 같은 까닭으로 창의 배율을 받는다.
    if APPI > 0 then
    begin
      LD2D.PPI := APPI;
    end;

    LD2D.SetFont(SLang('system.font'), AFontSize);
    Result := LD2D.TextWidth(AText);
  finally
    LD2D.Free;
  end;
end;

var
  { 앱이 걸어 둔 아이콘 해석기. nil 이면 라이브러리 기본. }
  GIconResolver: TTaskDialogIconResolver = nil;

procedure SetTaskDialogIconResolver(const AResolver: TTaskDialogIconResolver);
begin
  GIconResolver := AResolver;
end;

/// <summary>아이콘 종류를 SVG 이름과 테마 토큰 색으로 옮긴다.</summary>
procedure IconToNameAndColor(AIcon: TTaskDialogIcon; out AName: string; out AColor: TColor);
begin
  AName := '';
  AColor := Theme('accent');

  case AIcon of
    tdiInfo:
      begin
        AName := 'msg-info';
        AColor := Theme('accent');
      end;

    tdiWarning:
      begin
        AName := 'msg-warning';
        AColor := Theme('status.warning');
      end;

    tdiError:
      begin
        AName := 'msg-error';
        AColor := Theme('status.danger');
      end;

    tdiQuestion:
      begin
        AName := 'msg-confirm';
        AColor := Theme('accent');
      end;

    tdiSuccess:
      begin
        AName := 'check';
        AColor := Theme('status.success');
      end;

    tdiCustom:
      begin
        { 이름·색은 호출부가 채운다 — 여기서는 손대지 않는다 }
        AName := '';
      end;

    tdiShield:
      begin
        AName := 'shield';
        AColor := Theme('accent');
      end;
  end;
end;

{ 주의: <b>알림 문구는 본문(보통 크기)이다.</b> 주 지시문(12pt)은 "무엇을 결정해야 하는가" 를
  한 줄로 못박는 자리이고, 그 자리에는 <b>짧은 단정문</b>만 온다(Windows 지침도 같다).
  그런데 이 세 헬퍼(ShowInfoMessage·ShowWarningMessage·ShowErrorMessage)에 넘어오는 것은 오류 사유·
  실패 이유 같은 <b>임의의 문장</b>이라, 그것을 지시문 자리에 넣으면 여러 줄이 통째로 큰
  글씨가 되어 대화상자가 소리치는 것처럼 보인다("글꼴이 큼. 일반 크기여야
  하지 않나?").
  주의: 큰 글씨를 원하는 호출부는 <c>TTaskDialog.Show(지시문, 본문, …)</c> 를 직접 부르면
  된다 — 지시문 자리를 없앤 것이 아니라, <b>아무 문장이나 그 자리에 넣지 않는</b> 것이다.
  주의: 질문(ConfirmYesNo·ConfirmCancel)은 그대로 둔다. 그쪽은 질문 <b>자체가</b> 결정 사항이라
  주 지시문이 맞고, 대개 한 줄로 짧다(ConfirmTexts 의 설명 참고). }
procedure ShowInfoMessage(const AText: string; AHost: TControl);
begin
  TTaskDialog.Show('', AText, tdiInfo, [tdbOK], 0, '', AHost);
end;

procedure ShowInfoMessage(const AText: string; const AArgs: array of const; AHost: TControl);
begin
  ShowInfoMessage(Format(AText, AArgs), AHost);
end;

procedure ShowInfoMessage(const AText, ACaption: string; AHost: TControl);
begin
  TTaskDialog.Show('', AText, tdiInfo, [tdbOK], 0, ACaption, AHost);
end;

procedure ShowWarningMessage(const AText: string; const ACaption: string; AHost: TControl);
begin
  TTaskDialog.Show('', AText, tdiWarning, [tdbOK], 0, ACaption, AHost);
end;

procedure ShowErrorMessage(const AText: string; const ACaption: string; AHost: TControl);
begin
  TTaskDialog.Show('', AText, tdiError, [tdbOK], 0, ACaption, AHost);
end;

{ 주 지시문과 본문을 정한다.

  주의: <b>질문 자체가 주 지시문이다.</b> TaskDialog 에서 큰 글씨는 "무엇을 물었는가" 를
  담는 자리이고, 본문은 그것을 보충하는 자리다. 지시문 자리에 '확인' 같은 낱말을 박으면
  <b>정보가 없는 낱말이 크게 뜨고 정작 읽어야 할 질문이 작은 본문으로 밀린다</b>.
  호출부는 거의 전부 질문 하나만 넘기므로 그 모양이 기본이다.

  지시문을 명시한 호출은 그대로다 — 그때는 지시문이 요약, AText 가 상세다. }
procedure ConfirmTexts(const AText, AInstruction: string;
  out AMainText, ABodyText: string);
begin
  if AInstruction = '' then
  begin
    { 주의: <b>질문도 본문(보통 크기)으로 낸다.</b> 주 지시문(12pt)은 짧은 단정문 자리인데
      실제 호출부가 넘기는 것은 "바뀐 내용을 저장할까요?" 같은 <b>문장</b>이라, 그 자리에
      넣으면 대화상자가 소리치는 것처럼 보인다. 알림 헬퍼
      (ShowInfoMessage·ShowWarningMessage·ShowErrorMessage)를 본문으로 옮긴 것과 같은 이유다.
      주의: 큰 글씨가 필요한 호출부는 AInstruction 을 <b>명시</b>하면 된다 — 그때는 지시문이
      요약, AText 가 상세로 갈린다(아래 경로). }
    AMainText := '';
    ABodyText := AText;

    Exit;
  end;

  AMainText := AInstruction;
  ABodyText := AText;
end;

function ConfirmYesNo(const AText: string; const AInstruction: string;
  const ACaption: string; AHost: TControl): Boolean;
begin
  var LMain := '';
  var LBody := '';
  ConfirmTexts(AText, AInstruction, LMain, LBody);

  Result := TTaskDialog.Show(LMain, LBody, tdiQuestion, [tdbYes, tdbNo],
    0, ACaption, AHost) = mrYes;
end;

function ConfirmDanger(const AText: string; const AInstruction: string;
  const ACaption: string; AHost: TControl): Boolean;
begin
  var LMain := '';
  var LBody := '';
  ConfirmTexts(AText, AInstruction, LMain, LBody);

  { 주의: <b>다섯째 인자는 <u>자동 닫힘 시간(ms)</u>이다.</b> 「기본 단추 index」로 잘못 알고
    <c>1</c> 을 넘기면 대화상자가 <b>1밀리초 만에 스스로 닫힌다</b> — 사용자에게는
    「눌러 보기도 전에 사라진다」로 보인다. 자동 닫힘 없음은 <b>0</b> 이다.
    주의: 기본 단추는 마지막 인자로 준다 — <b>「아니오」</b>. }
  Result := TTaskDialog.Show(LMain, LBody, tdiWarning, [tdbYes, tdbNo],
    0, ACaption, AHost, [tdbNo]) = mrYes;
end;

function ConfirmCancel(const AText: string; const AInstruction: string;
  const ACaption: string; AHost: TControl): Integer;
begin
  var LMain := '';
  var LBody := '';
  ConfirmTexts(AText, AInstruction, LMain, LBody);

  Result := TTaskDialog.Show(LMain, LBody, tdiQuestion, [tdbYes, tdbNo, tdbCancel],
    0, ACaption, AHost);
end;

{$ENDREGION}

{$REGION 'TCommandLink'}

class function TCommandLink.MeasureHeight(const ATitle, ANote: string; AWidth, APPI: Integer): Integer;
begin
  var LPad := MulDiv(CLINK_PAD, APPI, 96);
  var LTextLeft := MulDiv(CLINK_ICON + CGAP, APPI, 96) + LPad;
  var LTextW := AWidth - LTextLeft - LPad;

  Result := LPad * 2 + MeasureText(ATitle, LTextW, CFONT_LINK_TITLE, False, APPI);
  if ANote <> '' then
  begin
    Result := Result + MulDiv(4, APPI, 96) + MeasureText(ANote, LTextW, CFONT_LINK_NOTE, False, APPI);
  end;
end;

procedure TCommandLink.DoPaintD2D(ACanvas: TD2DCanvas);
begin
  { 둥근 모서리 바깥을 부모색으로 먼저 덮는다 — 안 덮으면 네 귀퉁이에 직전 내용이 남는다. }
  D2D.Clear(ParentBgColor);

  var LRect := ClientRect;
  var LState := ButtonState;
  var LStyle := ResolvedPartStyle('taskdialog.commandlink', LState);

  { 배경 — 평소엔 본문과 같은 색, 올리면 button.hover, 누르면 button.pressed. }
  var LBgDefault := Theme('bg');
  case LState of
    ssHover:
      begin
        LBgDefault := Theme('button.hover');
      end;

    ssPressed:
      begin
        LBgDefault := Theme('button.pressed');
      end;
  end;

  var LRadius := MulDiv(4, FCurrentPPI, 96);

  var LBg: TColor;
  if ResolveStyleColor(LStyle.Bg, LBgDefault, LBg) then
  begin
    D2D.FillRoundRect(LRect, LRadius, LBg);
  end;

  { 테두리는 마우스가 올라갔을 때만 — 평소엔 링크처럼 배경에 묻힌다. }
  if LState in [ssHover, ssPressed, ssFocus] then
  begin
    var LBorderDefault := Theme('border');
    if LState = ssFocus then
    begin
      LBorderDefault := Theme('border.focus');
    end;

    var LBorder: TColor;
    if ResolveStyleColor(LStyle.BorderColor, LBorderDefault, LBorder) then
    begin
      D2D.DrawRoundRectOutline(LRect, LRadius, LBorder);
    end;
  end;

  var LPad := MulDiv(CLINK_PAD, FCurrentPPI, 96);
  var LIcon := MulDiv(CLINK_ICON, FCurrentPPI, 96);
  var LTextLeft := LPad + LIcon + MulDiv(CGAP, FCurrentPPI, 96);
  var LTextW := LRect.Width - LTextLeft - LPad;

  { 꺾쇠 — 방향(다음 단계)을 뜻하므로 삼각형이 아니라 chevron 이다. }
  var LFg: TColor;
  if not ResolveStyleColor(LStyle.Fg, Theme('text'), LFg) then
  begin
    LFg := Theme('text');
  end;

  SvgIcons.Draw('chevron-right', D2D, LPad, LPad, LIcon, Theme('accent'));

  D2D.SetFont(Font.Name, CFONT_LINK_TITLE);
  var LTitleH := D2D.TextHeightForWidth(FTitle, LTextW - MulDiv(4, FCurrentPPI, 96));
  D2D.DrawTextRect(Rect(LTextLeft, LPad, LTextLeft + LTextW, LPad + LTitleH),
    FTitle, taLeftJustify, LFg, 1.0, 0, False);

  if FNote <> '' then
  begin
    var LNoteTop := LPad + LTitleH + MulDiv(4, FCurrentPPI, 96);
    D2D.SetFont(Font.Name, CFONT_LINK_NOTE);
    var LNoteH := D2D.TextHeightForWidth(FNote, LTextW - MulDiv(4, FCurrentPPI, 96));
    D2D.DrawTextRect(Rect(LTextLeft, LNoteTop, LTextLeft + LTextW, LNoteTop + LNoteH),
      FNote, taLeftJustify, Theme('text.secondary'), 1.0, 0, False);
  end;

  { 주의: BeginD2DPaint 로 연 배치는 반드시 EndDraw 로 닫는다 — 안 닫으면 그린 내용이
    화면에 나오지 않는다(커맨드 링크가 통째로 빈 자리로 보였던 원인). }
end;

procedure TCommandLink.SetNote(const AValue: string);
begin
  if FNote <> AValue then
  begin
    FNote := AValue;
    Invalidate;
  end;
end;

procedure TCommandLink.SetTitle(const AValue: string);
begin
  if FTitle <> AValue then
  begin
    FTitle := AValue;
    Invalidate;
  end;
end;


{ IAccessibleControl — 이름은 제목, 값은 설명. }

function TCommandLink.UIARole: TUIARole;
begin
  Result := urButton;
end;

function TCommandLink.UIAName: string;
begin
  { 주의: Caption 이 아니라 Title 이다 — 이 컨트롤은 제목·설명을 직접 그리므로 Caption 이
    비어 있고, 베이스 구현을 물려받으면 낭독기가 <b>이름 없는 버튼</b>을 읽는다. }
  Result := FTitle;
end;

function TCommandLink.UIAValue: string;
begin
  { 설명 줄 — 화면에서 제목 아래 작게 보이는 것과 같다. }
  Result := FNote;
end;

function TCommandLink.UIAPatterns: TUIAPatterns;
begin
  Result := [upInvoke];
end;

function TCommandLink.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCommandLink.UIAInvoke;
begin
  if Enabled then
  begin
    DoClick;
  end;
end;

function TCommandLink.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCommandLink.UIAToggle;
begin
  // no-op.
end;

function TCommandLink.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCommandLink.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TCommandLink.UIAElements: TUIAElements;
begin
  // 버튼은 내부 요소가 없다.
  Result := nil;
end;

procedure TCommandLink.UIAElementInvoke(const AId: Integer);
begin
  // no-op.
end;

procedure TCommandLink.UIAElementSelect(const AId: Integer);
begin
  // no-op.
end;

procedure TCommandLink.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // no-op.
end;

function TCommandLink.UIASelected: Boolean;
begin
  Result := False;
end;

procedure TCommandLink.UIASelectSelf;
begin
  // no-op.
end;

procedure TCommandLink.UIAElementToggle(const AId: Integer);
begin
  // no-op.
end;

function TCommandLink.UIARange: TUIARange;
begin
  Result := Default(TUIARange);
end;

procedure TCommandLink.UIARangeSetValue(const AValue: Double);
begin
  // no-op.
end;

function TCommandLink.UIAExpanded: Boolean;
begin
  Result := False;
end;

procedure TCommandLink.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;

{$ENDREGION}

{$REGION 'TTaskDialog'}

constructor TCustomTaskDialog.CreateNew(AOwner: TComponent; Dummy: Integer);
begin
  inherited;

  FCommandLinkNotes := TStringList.Create;
  FCommandLinks := TStringList.Create;
  FCustomButtons := TStringList.Create;
  FRadioButtons := TStringList.Create;

  FButtons := [tdbOK];
  FDefaultButton := tdbOK;
  FIcon := tdiInfo;
  FFooterIcon := tdiNone;
  FRadioIndex := -1;
  FTimeout := 0;
  FTimeoutResult := TD_TIMEOUT;
end;

destructor TCustomTaskDialog.Destroy;
begin
  FCommandLinkNotes.Free;
  FCommandLinks.Free;
  FCustomButtons.Free;
  FRadioButtons.Free;

  inherited;
end;

procedure TCustomTaskDialog.AddCommandLink(const ATitle, ANote: string);
begin
  FCommandLinks.Add(ATitle);
  FCommandLinkNotes.Add(ANote);
end;

procedure TCustomTaskDialog.AddCustomButton(const ACaption: string);
begin
  FCustomButtons.Add(ACaption);
end;

procedure TCustomTaskDialog.AddRadioButton(const ACaption: string);
begin
  FRadioButtons.Add(ACaption);
end;

function TCustomTaskDialog.BodyTextLeft: Integer;
begin
  Result := Sc(CPAD);
  if FIconName <> '' then
  begin
    Result := Result + Sc(CICON) + Sc(CICON_GAP);
  end;
end;

function TCustomTaskDialog.BodyOuterPad: Integer;
begin
  Result := 0;
  if Assigned(ContentPanel) then
  begin
    Result := ContentPanel.Padding.Top;
  end;
end;

function TCustomTaskDialog.BodyTextWidth: Integer;
begin
  { 본문 패널의 실제 폭에서 잰다 — 폼 ClientWidth 는 콘텐츠 패딩만큼 넓어 글자가 잘린다. }
  var LAvail := ClientWidth;
  if Assigned(FPanelBody) then
  begin
    LAvail := FPanelBody.ClientWidth;
  end;

  Result := LAvail - BodyTextLeft - Sc(CPAD);
  if Result < Sc(80) then
  begin
    Result := Sc(80);
  end;
end;

procedure TCustomTaskDialog.Build;
begin
  ResolveIcon;

  var LContent := ContentPanel;

  { 주의: alBottom 형제는 z-order 가 아니라 Top 순으로 쌓인다 — 큰 Top 을 먼저 줘서 순서를 못박는다.
    (푸터 노트가 맨 아래, 그 위가 버튼 밴드.) }
  if FFooterText <> '' then
  begin
    FPanelNote := TPanel.Create(Self);
    FPanelNote.Parent := LContent;
    FPanelNote.Top := 10000;
    FPanelNote.Align := alBottom;
    FPanelNote.Height := BandH;
    FPanelNote.BorderEdges := [beTop];
    FPanelNote.OnPaint := MapEvent(FPanelNote,
      procedure(ASender: TObject; AD2D: TD2DCanvas)
      begin
        if AD2D = nil then
        begin
          Exit;
        end;

        var LName: string;
        var LColor: TColor;
        IconToNameAndColor(FFooterIcon, LName, LColor);
        if LName <> '' then
        begin
          SvgIcons.Draw(LName, AD2D, Sc(CPAD),
            (FPanelNote.ClientHeight - Sc(16) + BodyOuterPad) div 2, Sc(16), LColor);
        end;
      end);

    FLblFooter := TLabel.Create(Self);
    FLblFooter.Parent := FPanelNote;
    FLblFooter.WordWrap := True;
    FLblFooter.AutoSize := False;
    FLblFooter.Font.Name := SLang('system.font');
    FLblFooter.Font.Size := CFONT_CONTENT;
    FLblFooter.Caption := FFooterText;
  end;

  FPanelBand := TPanel.Create(Self);
  FPanelBand.Parent := LContent;
  FPanelBand.Top := 9000;
  FPanelBand.Align := alBottom;
  FPanelBand.Height := BandH;
  FPanelBand.BorderEdges := [beTop];

  { 남은 시간 — 버튼 왼쪽에 조용히 놓는다. 버튼 캡션에 넣지 않는 이유는 폭이 1초마다
    달라져 버튼이 흔들리기 때문이다(글자가 길면 넓히는 규칙과 부딪힌다). }
  if FTimeout > 0 then
  begin
    FRemainMs := FTimeout;

    FLblCountdown := TLabel.Create(Self);
    FLblCountdown.Parent := FPanelBand;
    FLblCountdown.AutoSize := False;
    FLblCountdown.Font.Name := SLang('system.font');
    FLblCountdown.Font.Size := CFONT_CONTENT;
    FLblCountdown.Caption := CountdownText;
  end;

  FPanelBody := TPanel.Create(Self);
  FPanelBody.Parent := LContent;
  FPanelBody.Align := alClient;
  FPanelBody.OnPaint := MapEvent(FPanelBody,
    procedure(ASender: TObject; AD2D: TD2DCanvas)
    begin
      if (FIconName = '') or (AD2D = nil) then
      begin
        Exit;
      end;

      SvgIcons.Draw(FIconName, AD2D, Sc(CPAD), Sc(CPAD) - BodyOuterPad, Sc(CICON), FIconColor);
    end);

  { 주 지시문 — 네이티브의 파란 큰 글씨 자리. accent 가 배경과 대비가 모자라면 text 로 물러선다. }
  if FInstruction <> '' then
  begin
    var LColor := Theme('accent');
    if TColorArgb.FromColor(LColor).ContrastRatio(TColorArgb.FromColor(Theme('bg'))) < CMIN_CONTRAST then
    begin
      LColor := Theme('text');
    end;

    var LStyle := ResolvedPartStyle('taskdialog.instruction');
    ResolveStyleColor(LStyle.Fg, LColor, LColor);

    FLblInstruction := TLabel.Create(Self);
    FLblInstruction.Parent := FPanelBody;
    FLblInstruction.WordWrap := True;
    FLblInstruction.AutoSize := False;
    FLblInstruction.Font.Name := SLang('system.font');
    FLblInstruction.Font.Size := CFONT_INSTRUCTION;
    FLblInstruction.Font.Color := LColor;
    FLblInstruction.Caption := FInstruction;
  end;

  if FContent <> '' then
  begin
    FLblContent := TLabel.Create(Self);
    FLblContent.Parent := FPanelBody;
    FLblContent.WordWrap := True;
    FLblContent.AutoSize := False;
    FLblContent.Font.Name := SLang('system.font');
    FLblContent.Font.Size := CFONT_CONTENT;
    FLblContent.Caption := FContent;
  end;

  SetLength(FLinks, FCommandLinks.Count);
  for var I := 0 to FCommandLinks.Count - 1 do
  begin
    var LLink := TCommandLink.Create(Self);
    LLink.Parent := FPanelBody;
    LLink.Title := FCommandLinks[I];
    LLink.Note := FCommandLinkNotes[I];
    LLink.Tag := TD_LINK_BASE + I;
    LLink.OnClick := DoLinkClick;
    FLinks[I] := LLink;
  end;

  SetLength(FRadios, FRadioButtons.Count);
  for var I := 0 to FRadioButtons.Count - 1 do
  begin
    var LRadio := TRadioButton.Create(Self);
    LRadio.Parent := FPanelBody;
    LRadio.Caption := FRadioButtons[I];
    LRadio.Tag := I;
    LRadio.Checked := I = FRadioIndex;
    LRadio.OnClick := DoRadioClick;
    FRadios[I] := LRadio;
  end;

  if FExpandedText <> '' then
  begin
    FBtnExpander := TButton.Create(Self);
    FBtnExpander.Parent := FPanelBody;
    FBtnExpander.Variant := bvSubtle;
    FBtnExpander.OnClick := DoExpanderClick;

    FLblExpanded := TLabel.Create(Self);
    FLblExpanded.Parent := FPanelBody;
    FLblExpanded.WordWrap := True;
    FLblExpanded.AutoSize := False;
    FLblExpanded.Font.Name := SLang('system.font');
    FLblExpanded.Font.Size := CFONT_CONTENT;
    FLblExpanded.Caption := FExpandedText;
    FLblExpanded.Visible := FExpanded;
  end;

  if FVerificationText <> '' then
  begin
    FChkVerify := TCheckBox.Create(Self);
    FChkVerify.Parent := FPanelBand;
    FChkVerify.Caption := FVerificationText;
    FChkVerify.Checked := FVerificationChecked;
    FChkVerify.OnClick := DoVerifyClick;
  end;

  BuildButtons;
end;

{ 주의: 창이 뜨기 전에는 포커스를 받을 수 없다 — 여기서 주지 않으면 첫 컨트롤(맨 먼저 만든 단추 = 취소)이 받고, Enter 는
  포커스가 있는 단추를 눌러 <c>DefaultButton</c> 이 무시된다. }
procedure TCustomTaskDialog.DoStartUp;
begin
  inherited;

  if Assigned(FBtnDefault) and FBtnDefault.CanFocus then
  begin
    ActiveControl := FBtnDefault;
  end;
end;

procedure TCustomTaskDialog.BuildButtons;

  function MakeButton(const ACaption: string; AResult: Integer; ADefault: Boolean): TButton;
  begin
    Result := TButton.Create(Self);
    Result.Parent := FPanelBand;   // Parent 를 가장 먼저(핸들 확보)
    Result.Caption := ACaption;
    Result.ModalResult := AResult;
    Result.Default := ADefault;
    Result.Tag := AResult;
    Result.OnClick := DoButtonClick;
  end;

begin
  { 오른쪽부터 놓는다 — 취소·닫기가 가장 오른쪽에 오도록 역순으로 만든다. }
  var LOrder: TArray<TTaskDialogButton> :=
    [tdbClose, tdbCancel, tdbNo, tdbRetry, tdbYes, tdbOK];

  { 주의: 기본 캡션에 액셀러레이터(&O 등)를 넣지 않는다 — 라이브러리의 다른 버튼
    (BUTTON_KIND_INFO: '확인'/'취소'/'예')과 관례를 맞춘다.
    .lang 에는 common.ok/cancel/close 는 있고 common.retry/yes/no 는 없으므로, 기본
    캡션에 액셀러레이터를 넣으면 <b>키가 있는 것만</b> 벗겨져 "취소" 옆에 "다시 시도(R)" 이
    서는 들쭉날쭉한 모양이 된다. }

  for var LKind in LOrder do
  begin
    if not (LKind in FButtons) then
    begin
      Continue;
    end;

    var LCaption := '';
    var LResult := mrNone;
    case LKind of
      tdbOK:
        begin
          LCaption := SLangDef('common.ok', '확인(&O)');
          LResult := mrOk;
        end;

      tdbYes:
        begin
          LCaption := SLangDef('common.yes', '예(&Y)');
          LResult := mrYes;
        end;

      tdbNo:
        begin
          LCaption := SLangDef('common.no', '아니요(&N)');
          LResult := mrNo;
        end;

      tdbCancel:
        begin
          LCaption := SLangDef('common.cancel', '취소(&C)');
          LResult := mrCancel;
        end;

      tdbRetry:
        begin
          LCaption := SLangDef('common.retry', '다시 시도(&R)');
          LResult := mrRetry;
        end;

      tdbClose:
        begin
          { 주의: 한국어 Windows 관례는 닫기(C) 다 — Vcl.DialogFooter 와 같은 이유 }
          LCaption := SLangDef('common.close', '닫기(&C)');
          LResult := mrClose;
        end;
    end;

    var LBtn := MakeButton(LCaption, LResult, LKind = FDefaultButton);
    if LKind = tdbCancel then
    begin
      LBtn.Cancel := True;
    end;

    if LKind = FDefaultButton then
    begin
      FBtnDefault := LBtn;
    end;

    FBandButtons := FBandButtons + [LBtn];
  end;

  { 커스텀 버튼은 공용 버튼 왼쪽에, 등록 역순으로 넣어 화면에서는 등록 순서가 된다. }
  for var I := FCustomButtons.Count - 1 downto 0 do
  begin
    FBandButtons := FBandButtons + [MakeButton(FCustomButtons[I], TD_CUSTOM_BASE + I, False)];
  end;
end;

procedure TCustomTaskDialog.EnsureWidth;
begin
  if not Assigned(FPanelBand) then
  begin
    Exit;
  end;

  { 버튼 줄에 필요한 폭 — 버튼 N개 + (있다면) 확인 체크박스.
    주의: 버튼마다 실제 폭을 물어 더한다. 고정폭(CBTN_W)으로만 세면, 글자가 긴 버튼이
      제 폭으로 넓어졌을 때 그 몫이 빠져 창이 모자라고 버튼이 서로 밀린다
      (LayoutButtons 와 같은 값을 써야 한다). }
  var LNeed := Sc(CBAND_PAD) * 2;
  for var LBtn in FBandButtons do
  begin
    LNeed := LNeed + Max(BtnW, LBtn.PreferredWidth) + Sc(CBTN_GAP);
  end;
  if FVerificationText <> '' then
  begin
    LNeed := LNeed + MeasureTextWidth(FVerificationText, CFONT_CONTENT, FCurrentPPI)
      + Sc(CCHK_GLYPH) + Sc(CBTN_GAP);
  end;

  if FTimeout > 0 then
  begin
    LNeed := LNeed + MeasureTextWidth(CountdownText, CFONT_CONTENT, FCurrentPPI) + Sc(8) + Sc(CBTN_GAP);
  end;

  { 밴드는 콘텐츠 패딩만큼 폼보다 좁다 — 그 차이를 되더해 폼 기준으로 바꾼다. }
  var LInset := ClientWidth - FPanelBand.ClientWidth;
  if LInset < 0 then
  begin
    LInset := 0;
  end;

  var LWant := LNeed + LInset;
  if LWant > Sc(CDLG_MAX_W) then
  begin
    LWant := Sc(CDLG_MAX_W);
  end;

  if LWant > ClientWidth then
  begin
    ClientWidth := LWant;
  end;
end;

procedure TCustomTaskDialog.LayoutButtons;
begin
  if not Assigned(FPanelBand) then
  begin
    Exit;
  end;

  { 주의: 밴드의 실제 폭에서 잰다 — 폼의 ClientWidth 가 아니다(콘텐츠 패딩만큼 다르다).
    그리고 Anchors 는 쓰지 않는다: 핸들이 없는 동안 Anchors 를 걸면 앵커 기준 폭이
    TPanel 기본값(185)으로 잡혀, 창을 띄우는 순간 버튼이 그 차이만큼 오른쪽으로
    밀려 밴드 밖으로 사라졌다. 크기가 바뀌면 Resize 가 이 함수를 다시 부른다. }
  var LRight := FPanelBand.ClientWidth - Sc(CBAND_PAD);

  { 주의: 단순히 밴드 안에서 가운데로 두면 <b>눈에는</b> 아래가 더 넓다 — 밴드가 맨 아래면
    그 밑에 콘텐츠 패널 여백이 한 겹 더 있기 때문이다. 그 몫을 셈에 넣어 구분선까지의
    거리와 창 가장자리까지의 거리를 같게 만든다(푸터 노트가 있으면 밴드가 맨 아래가
    아니므로 그대로 가운데). }
  var LExtra := 0;
  if not Assigned(FPanelNote) then
  begin
    LExtra := BodyOuterPad;
  end;

  var LTop := (FPanelBand.ClientHeight - BtnH + LExtra) div 2;

  for var LBtn in FBandButtons do
  begin
    { 기본 폭을 쓰되, 글자가 길면 그만큼 넓힌다 — 고정 폭에 맞춰 잘라 버리면 무슨
      버튼인지 읽을 수 없다(한글 4자만 넘어도 말줄임이 붙었다). }
    var LW := Max(BtnW, LBtn.PreferredWidth);

    LRight := LRight - LW;
    LBtn.SetBounds(LRight, LTop, LW, BtnH);
    LRight := LRight - Sc(CBTN_GAP);
  end;

  { 남은 시간은 <b>다이얼로그 왼쪽 끝</b>에 붙인다 — 버튼은 오른쪽에 모여 있으니
    시선이 부딪히지 않는다.
    주의: 폭은 <b>처음 문구</b>로 한 번 재고 고정한다 — 매 초 다시 재면 라벨이 좌우로
    들썩이고, 그걸 맞추려 LayoutButtons 를 매 초 부르면 버튼 폭 측정(PreferredWidth,
    스크래치 캔버스를 만든다)까지 초당 한 번씩 돈다. }
  if Assigned(FLblCountdown) then
  begin
    var LCdW := MeasureTextWidth(FLblCountdown.Caption, CFONT_CONTENT, FCurrentPPI) + Sc(8);
    FLblCountdown.SetBounds(Sc(CBAND_PAD), LTop, LCdW, BtnH);
  end;
end;

procedure TCustomTaskDialog.DoButtonClick(ASender: TObject);
begin
  ModalResult := TButton(ASender).Tag;
end;

procedure TCustomTaskDialog.DoExpanderClick(ASender: TObject);
begin
  FExpanded := not FExpanded;
  FLblExpanded.Visible := FExpanded;

  Relayout;
end;

procedure TCustomTaskDialog.DoLinkClick(ASender: TObject);
begin
  ModalResult := TCommandLink(ASender).Tag;
end;

procedure TCustomTaskDialog.DoRadioClick(ASender: TObject);
begin
  FRadioIndex := TRadioButton(ASender).Tag;
end;

procedure TCustomTaskDialog.DoVerifyClick(ASender: TObject);
begin
  FVerificationChecked := FChkVerify.Checked;
end;

function TCustomTaskDialog.Execute: Integer;
begin
  { 주의: 요청한 너비가 표준보다 크면 그것을(최대 CDLG_MAX_W) — 좁게는 하지 않는다. }
  var LDlgW := CDLG_W;

  if FDialogWidth > LDlgW then
  begin
    LDlgW := Min(FDialogWidth, CDLG_MAX_W);
  end;

  Width := Sc(LDlgW);
  Build;
  Relayout;

  {
    주의: <b>기본 단추에 포커스를 준다.</b> <c>Default</c> 만 세우면 Enter 는 그리로 가지만
      <b>스페이스</b>는 포커스가 있는 단추를 누른다 — 그것이 첫 번째(대개 「예」)라
      「기본은 아니오」라고 정해 두고도 스페이스 한 번에 예가 눌렸다. 둘을 같은 단추로
      모아야 규칙이 하나가 된다.
  }
  if Assigned(FBtnDefault) and FBtnDefault.CanFocus then
  begin
    ActiveControl := FBtnDefault;
  end;

  if FTimeout > 0 then
  begin
    FTimer := TTimer.Create(Self);
    FTimer.Interval := CTICK_MS;
    FTimer.OnTimer := DoTimerTick;
    FTimer.Enabled := True;
  end;

  ShowModal;

  { 주의: 확인란의 값은 <b>닫히는 지금 직접 읽는다</b> — OnClick 만 믿으면 키보드·클릭 경로에 따라 이벤트가 오지 않는 때가 있어
    「다시 표시하지 않음」을 체크하고 닫아도 값이 False 로 남을 수 있다. }
  if Assigned(FChkVerify) then
  begin
    FVerificationChecked := FChkVerify.Checked;
  end;

  Result := ModalResult;
end;

function TCustomTaskDialog.CountdownText: string;
begin
  { 올림 — 900ms 남았는데 '0초 후'라고 적어 두면 이미 지난 것처럼 읽힌다. }
  var LSec := (FRemainMs + 999) div 1000;
  if LSec < 0 then
  begin
    LSec := 0;
  end;

  Result := Format(SLangDef('taskdialog.timeout', '%d초 후 닫힘'), [LSec]);
end;

procedure TCustomTaskDialog.DoTimerTick(ASender: TObject);
begin
  { 이미 닫히기로 정해졌으면(사용자가 눌렀다) 더 손대지 않는다 — 결과를 덮어쓰면
    사용자가 고른 값이 타임아웃 값으로 바뀐다. }
  if ModalResult <> mrNone then
  begin
    Exit;
  end;

  Dec(FRemainMs, CTICK_MS);

  if FRemainMs <= 0 then
  begin
    FRemainMs := 0;
    FTimer.Enabled := False;
    ModalResult := FTimeoutResult;

    Exit;
  end;

  if Assigned(FLblCountdown) then
  begin
    var LText := CountdownText;
    if FLblCountdown.Caption <> LText then
    begin
      FLblCountdown.Caption := LText;   { 초가 바뀔 때만 다시 그린다 }
    end;
  end;
end;

procedure TCustomTaskDialog.Relayout;
begin
  if not Assigned(FPanelBody) then
  begin
    Exit;
  end;

  EnsureWidth;

  { 폭이 확정된 뒤에 재고 배치해야 한다 — 정렬 전이면 패널이 아직 기본 폭이다. }
  Realign;
  ContentPanel.Realign;

  var LLeft := BodyTextLeft;
  var LWidth := BodyTextWidth;
  { 주의: 위쪽은 콘텐츠 패널 여백이 이미 붙어 있으므로 그만큼 뺀다 — 빼지 않으면 위가
    아래(CPAD)보다 그 여백만큼 넓어 본문이 아래로 처져 보인다. }
  var LY := Sc(CPAD) - BodyOuterPad;

  { 주의: <b>아이콘과 글자의 세로 <u>가운데</u>를 맞춘다</b> — 위(top)를 맞추면 안 된다.
    아이콘은 32px 인데 한 줄짜리 지시문은 20px 남짓이라, 위를 맞추면 글자가 아이콘
    중심보다 6px 쯤 <b>떠 보인다</b>. 한 줄짜리 확인 대화상자가 가장 흔한 모양이라
    이 어긋남이 늘 보인다.
    <para>글자 덩어리가 아이콘보다 <b>높을 때는 건드리지 않는다</b> — 여러 줄 본문까지
    가운데로 밀면 첫 줄이 아이콘 아래로 내려가 읽는 시작점이 흐려진다.</para> }
  if FIconName <> '' then
  begin
    var LTextH := 0;
    if Assigned(FLblInstruction) then
    begin
      LTextH := MeasureText(FInstruction, LWidth, CFONT_INSTRUCTION, False, FCurrentPPI);
    end;

    if Assigned(FLblContent) then
    begin
      if LTextH > 0 then
      begin
        Inc(LTextH, Sc(CGAP));
      end;

      Inc(LTextH, MeasureText(FContent, LWidth, CFONT_CONTENT, False, FCurrentPPI));
    end;

    if (LTextH > 0) and (LTextH < Sc(CICON)) then
    begin
      Inc(LY, (Sc(CICON) - LTextH) div 2);
    end;
  end;

  { 내용의 실제 아래끝 — 마지막 항목 뒤에 붙는 여백을 본문 높이에 세지 않기 위해 따로 센다. }
  var LBottom := LY;

  if Assigned(FLblInstruction) then
  begin
    var LH := MeasureText(FInstruction, LWidth, CFONT_INSTRUCTION, False, FCurrentPPI);
    FLblInstruction.SetBounds(LLeft, LY, LWidth, LH);
    LY := LY + LH + Sc(CGAP);
    LBottom := LY - Sc(CGAP);
  end;

  if Assigned(FLblContent) then
  begin
    var LH := MeasureText(FContent, LWidth, CFONT_CONTENT, False, FCurrentPPI);
    { alone and lower than the icon beside it: at the icon's middle }
    if (FIconName <> '') and not Assigned(FLblInstruction) then
      LY := Max(LY, Sc(CPAD) - BodyOuterPad + (Sc(CICON) - LH) div 2);
    FLblContent.SetBounds(LLeft, LY, LWidth, LH);
    LY := LY + LH + Sc(CGAP);
    LBottom := LY - Sc(CGAP);
  end;

  { 아이콘이 텍스트보다 크면 그만큼 아래로 밀어 아이콘이 잘리지 않게 한다. }
  if (FIconName <> '') and (LY < Sc(CPAD) - BodyOuterPad + Sc(CICON)) then
  begin
    LY := Sc(CPAD) - BodyOuterPad + Sc(CICON);
    LBottom := LY;
  end;

  { 주의: <b>아래끝은 아이콘도 함께 센다</b> — 아니면 본문 아래 여백이 위보다 작다.
    <c>LBottom</c> 은 글자·컨트롤만 따라가는데, 한 줄짜리 확인 대화상자에서는
    <b>아이콘(32)이 글자(17)보다 아래로 내려온다</b> — 그 몫이 아래 여백을 먹어 위는
    <c>CPAD</c>, 아래는 그보다 좁아진다(실측 96DPI: 위 20 · 아래 12).
    주의: 바로 위의 가드로는 못 잡는다 — 그것은 <c>LY</c>(= 글자 아래끝 + <c>CGAP</c>)를 보므로
    아이콘이 <b><c>CGAP</c> 보다 적게</b> 튀어나온 경우 조건이 거짓이 된다. 정확히 이
    사례다(45 &lt; 44 = False). 여백을 정하는 값은 <c>LY</c> 가 아니라 <c>LBottom</c> 이다. }
  if FIconName <> '' then
  begin
    LBottom := Max(LBottom, Sc(CPAD) - BodyOuterPad + Sc(CICON));
  end;

  for var LLink in FLinks do
  begin
    var LH := TCommandLink.MeasureHeight(LLink.Title, LLink.Note, LWidth, FCurrentPPI);
    LLink.SetBounds(LLeft, LY, LWidth, LH);
    LY := LY + LH + Sc(4);
    LBottom := LY - Sc(4);
  end;

  if Length(FLinks) > 0 then
  begin
    LY := LY + Sc(CGAP);
  end;

  for var LRadio in FRadios do
  begin
    LRadio.SetBounds(LLeft, LY, LWidth, Sc(CRADIO_H));
    LY := LY + Sc(CRADIO_H);
    LBottom := LY;
  end;

  if Length(FRadios) > 0 then
  begin
    LY := LY + Sc(CGAP);
  end;

  if Assigned(FBtnExpander) then
  begin
    var LCaption := FExpandControlText;
    if LCaption = '' then
    begin
      LCaption := SLangDef('common.details', '자세히');
    end;

    FBtnExpander.Caption := LCaption;
    if FExpanded then
    begin
      FBtnExpander.IconName := 'chevron-up';
    end
    else
    begin
      FBtnExpander.IconName := 'chevron-down';
    end;

    { 주의: 폭은 버튼에게 묻는다 — 여기서 여백·아이콘 몫을 어림하면 버튼의 실제 규칙(여백
      12*2 + 아이콘 16 + 간격 6)과 어긋나 글자가 말줄임으로 잘린다("자세한 내용" → "자세한...").
      같은 값을 두 곳에서 계산하면 언젠가 어긋난다. }
    { 눌러야 하는 단추인데 글자만큼만 잡으면 작아 보인다 — 글자 크기는 그대로 두고 높이(30)와 좌우 여유만 조금 더한다(큰 프리셋은 너무 크다). }
    { 주의: <b>화살표가 위 글의 왼쪽 선에 오도록</b> 단추를 그만큼 왼쪽으로 당긴다.
      단추 안에서 아이콘은 왼쪽 여백(12) + 가운데 맞춤 여유((12 여분 + 12 여백)/2 = 12)만큼 들어가 있다 — 24. 단추 사각을 글의
      왼쪽에 그대로 두면 화살표가 24px 안쪽으로 밀려 보인다. 옅은 채움은 호버 때만 보이므로 사각이 글 왼쪽으로 조금 나와도 어색하지 않다. }
    FBtnExpander.SetBounds(LLeft - Sc(CEXPANDER_ICON_INSET), LY, FBtnExpander.PreferredWidth + Sc(12), Sc(CEXPANDER_H));
    LY := LY + Sc(CEXPANDER_H) + Sc(4);
    LBottom := LY - Sc(4);

    if FExpanded then
    begin
      var LH := MeasureText(FExpandedText, LWidth, CFONT_CONTENT, False, FCurrentPPI);
      FLblExpanded.SetBounds(LLeft, LY, LWidth, LH);
      LY := LY + LH + Sc(CGAP);
      LBottom := LY - Sc(CGAP);
    end;
  end;

  var LBodyH := LBottom + Sc(CPAD);

  { 밴드 안 배치 — 확인 체크박스는 왼쪽, 버튼은 오른쪽. }
  LayoutButtons;

  if Assigned(FChkVerify) then
  begin
    { 주의: 버튼이 실제로 어디서 시작하는지 보고 그 왼쪽까지만 차지한다 —
      고정 계산으로는 버튼과 겹쳤다(체크박스 20..100 vs 버튼 96..188). }
    var LLimit := FPanelBand.ClientWidth - Sc(CBAND_PAD);
    if Length(FBandButtons) > 0 then
    begin
      LLimit := FBandButtons[High(FBandButtons)].Left - Sc(CBTN_GAP);
    end;

    { 남은 시간 라벨이 왼쪽 끝을 차지했으면 체크박스는 그 오른쪽부터 시작한다. }
    var LChkLeft := Sc(CBAND_PAD);
    if Assigned(FLblCountdown) then
    begin
      LChkLeft := FLblCountdown.Left + FLblCountdown.Width + Sc(CBTN_GAP);
    end;

    var LChkW := LLimit - LChkLeft;
    if LChkW < Sc(40) then
    begin
      LChkW := Sc(40);
    end;

    var LChkTop := (FPanelBand.ClientHeight - Sc(CRADIO_H)) div 2;
    if not Assigned(FPanelNote) then
    begin
      LChkTop := (FPanelBand.ClientHeight - Sc(CRADIO_H) + BodyOuterPad) div 2;
    end;

    FChkVerify.SetBounds(LChkLeft, LChkTop, LChkW, Sc(CRADIO_H));
  end;

  { 푸터 노트 높이 — 텍스트에 맞춰 늘린다. }
  var LNoteH := 0;
  if Assigned(FPanelNote) then
  begin
    var LNoteLeft := Sc(CPAD);
    if FFooterIcon <> tdiNone then
    begin
      LNoteLeft := LNoteLeft + Sc(16) + Sc(CGAP);
    end;

    var LNoteTextW := FPanelNote.ClientWidth - LNoteLeft - Sc(CPAD);
    var LTextH := MeasureText(FFooterText, LNoteTextW, CFONT_CONTENT, False, FCurrentPPI);
    LNoteH := Max(Sc(36), LTextH + Sc(CGAP) * 2);
    FPanelNote.Height := LNoteH;
    FLblFooter.SetBounds(LNoteLeft, (LNoteH - LTextH + BodyOuterPad) div 2, LNoteTextW, LTextH);
  end;

  { 다이얼로그 높이 확정 — 실제 본문 높이와 어긋나면 그 차이만큼 보정한다
    (캡션바·테두리 계산은 폼이 하므로 결과를 보고 맞추는 편이 정확하다). }
  ClientHeight := CaptionBarHeight + LBodyH + BandH + LNoteH;
  Realign;

  var LActual := FPanelBody.ClientHeight;
  if LActual <> LBodyH then
  begin
    ClientHeight := ClientHeight + (LBodyH - LActual);
  end;
end;

procedure TCustomTaskDialog.Resize;
begin
  inherited;

  { 폭이 바뀌면(DPI 변경 등) 버튼을 오른쪽에 다시 붙인다 — 앵커를 쓰지 않는 대신. }
  LayoutButtons;
end;

procedure TCustomTaskDialog.ResolveIcon;
begin
  {
    주의: <b>앱이 채운 것을 덮지 않는다.</b> <c>tdiCustom</c> 은 호출부가 <c>IconName</c> 을
     이미 넣어 둔 상태다 — 여기서 매핑을 돌리면 그것이 지워진다.
  }
  if FIcon = tdiCustom then
  begin
    if FIconColor = clDefault then
    begin
      FIconColor := Theme('accent');
    end;

    Exit;
  end;

  { 앱이 해석기를 걸어 두었으면 그쪽이 먼저다 — 돌려주지 않은 종류만 기본으로 간다 }
  if Assigned(GIconResolver) then
  begin
    var LName := '';

    { 주의: 타입을 적는다 — 추론하면 clDefault 때문에 Integer 가 되어 var 파라미터와 안 맞는다 }
    var LColor: TColor := clDefault;

    if GIconResolver(FIcon, LName, LColor) then
    begin
      FIconName := LName;
      FIconColor := LColor;
      Exit;
    end;
  end;

  IconToNameAndColor(FIcon, FIconName, FIconColor);

  { accent 를 쓰는 종류만 캐스케이드를 거친다 — status.* 는 의미색이라 손대지 않는다. }
  if FIcon in [tdiInfo, tdiQuestion, tdiShield] then
  begin
    var LStyle := ResolvedPartStyle('taskdialog.icon');
    ResolveStyleColor(LStyle.Fg, FIconColor, FIconColor);
  end;
end;

{
  주의: <b>단추 줄은 늘 고밀도다</b>. <c>Density</c> 는 <b>부르는 창</b>에서 내려오므로, 그것을
   따르면 밀도를 지정하지 않은 폼에서 띄운 확인 창만 단추가 커져 <b>같은 앱 안에서 창마다
   다르게</b> 보인다.
  주의: <c>TDialogFooter</c> 도 같다(생성자에서 <c>cdCompact</c> 고정).
   단추 줄은 내용이 아니라 <b>테두리</b>이므로 어느 창에서든 같은 두께여야 한다.
  주의: <c>Density</c> 는 <b>본문</b>(여백·글자)에 쓰인다 — 여기서만 보지 않는 것이다.
}
function TCustomTaskDialog.BtnW: Integer;
begin
  Result := Sc(78);
end;

function TCustomTaskDialog.BtnH: Integer;
begin
  Result := Sc(24);
end;

function TCustomTaskDialog.BandH: Integer;
begin
  { 주의: 밴드는 <b>단추 + 위아래 여백</b>이다 — 단추가 줄면 밴드도 같이 줄어야 아래 여백이
    남지 않는다(<c>CBAND_H</c> 주석 참조: 30 + 8*2 = 46). }
  Result := BtnH + Sc(CGAP) * 2;
end;

function TCustomTaskDialog.Sc(AValue: Integer): Integer;
begin
  Result := MulDiv(AValue, FCurrentPPI, 96);
end;

class function TCustomTaskDialog.Show(const AInstruction, AContent: string;
  AIcon: TTaskDialogIcon; AButtons: TTaskDialogButtons; ATimeout: Integer;
  const ACaption: string; AHost: TControl; ADefaultButtons: TTaskDialogButtons): Integer;
begin
  var LDlg := TTaskDialog.CreateNew(Application);
  try
    { 주의: 주인 창을 넘겨받았으면 그것을 세운다. 프레임·패널을 줘도 되도록 폼을 찾아 올린다.
      비워 두면 TDialog 가 활성 폼 → 메인 폼 순으로 고른다. }
    if Assigned(AHost) then
    begin
      LDlg.HostForm := Vcl.WinForms.GetParentForm(AHost);
    end;

    { 캡션은 지정한 것이 있으면 그것을, 없으면 프로그램 이름을 쓴다. }
    var LCaption := ACaption;
    if LCaption = '' then
    begin
      LCaption := Application.Title;
    end;

    LDlg.SetTitle(LCaption);
    LDlg.Instruction := AInstruction;
    LDlg.Content := AContent;
    LDlg.Icon := AIcon;
    LDlg.Buttons := AButtons;
    LDlg.Timeout := ATimeout;

    { 주의: <b>부르는 창의 밀도를 물려받는다</b>(본문에 쓰인다) — 앱은 촘촘한데 확인 창만
      헐렁하면 그 창만 딴 프로그램처럼 보인다. }
    if Assigned(AHost) then
    begin
      var LOwner := Vcl.WinForms.GetParentForm(AHost);
      if (LOwner is TCustomForm) then
      begin
        LDlg.Density := TCustomForm(LOwner).Density;
      end;
    end
    else
    if (Screen.ActiveCustomForm is TCustomForm) then
    begin
      LDlg.Density := TCustomForm(Screen.ActiveCustomForm).Density;
    end;

    { 주의: <b>부르는 쪽이 정한 기본 단추가 이긴다.</b> 되돌릴 수 없는 동작에서 「아니오」를
      기본으로 두려는 뜻이 여기서 덮이면 안 된다. }
    var LSet := False;
    for var LBtn := Low(TTaskDialogButton) to High(TTaskDialogButton) do
    begin
      if (LBtn in ADefaultButtons) and (LBtn in AButtons) then
      begin
        LDlg.DefaultButton := LBtn;
        LSet := True;

        Break;
      end;
    end;

    {
      주의: <b>부르는 쪽이 말이 없으면 <u>부정</u> 단추가 기본이다.</b> 물음창은 대개
        「해도 되겠습니까」이고 Enter·스페이스는 <b>창이 뜬 줄도 모르고</b> 눌리는 일이
        흔하다 — 긍정이 기본이면 그 한 번이 지우기나 덮어쓰기를 실행한다. 기본은 <b>아무 일도 일어나지 않는 쪽</b>이어야 하고,
        긍정을 기본으로 두려면 <c>ADefaultButtons</c> 로 <b>명시</b>한다.
      주의: 차례는 아니오 → 취소 → 닫기다. 셋 다 없으면(확인만 있는 알림창) 유일한 단추가
        곧 기본이다.
    }
    if not LSet then
    begin
      for var LNeg in [tdbNo, tdbCancel, tdbClose] do
      begin
        if LNeg in AButtons then
        begin
          LDlg.DefaultButton := LNeg;
          LSet := True;

          Break;
        end;
      end;
    end;

    if (not LSet) and (tdbOK in AButtons) then
    begin
      LDlg.DefaultButton := tdbOK;
    end;

    Result := LDlg.Execute;
  finally
    LDlg.Free;
  end;
end;

{$ENDREGION}

{ ShowMessageBox(Vcl.Base.Dialogs — MessageDlg·ShowMessage 도 그리로 간다)의 상자를 이 창으로. 테마·다크 모드를
  따르지 않던 마지막 창이 Windows 의 MessageBoxW 였다. 결과는 그쪽 약속대로 IDxxx(값이 mrXxx 와 같다).
  주의: <b>기본 단추는 첫 단추</b>(예·확인) — MessageBoxW 가 그랬고, 부르는 쪽이 그것을 믿고 썼다(「저장할까요?」에
    Enter 는 저장). 이 창의 「말 없으면 부정 쪽」 규칙을 여기서 적용하면 그 자리들이 말없이 뒤집힌다.
  주의: 중단·무시 단추와 메인 스레드 밖의 호출은 이 창이 받지 못한다 — -1 로 MessageBoxW 에 돌려준다. }
function ThemedMessageBox(const AText: string; AKind: TMessageKind; AButtons: TMessageButtons;
  const ACaption: string; ADefault: TMessageButtons): Integer;
begin
  Result := -1;
  if ([mbnAbort, mbnIgnore] * AButtons <> []) or (GetCurrentThreadId <> MainThreadID) or not Assigned(Application) or
    Application.Terminated then
    Exit;
  var LButtons: TTaskDialogButtons := [];
  if mbnOk in AButtons then
    Include(LButtons, tdbOK);
  if mbnYes in AButtons then
    Include(LButtons, tdbYes);
  if mbnNo in AButtons then
    Include(LButtons, tdbNo);
  if mbnRetry in AButtons then
    Include(LButtons, tdbRetry);
  if mbnCancel in AButtons then
    Include(LButtons, tdbCancel);
  if LButtons = [] then
    LButtons := [tdbOK];
  var LIcon := case AKind of
    mkInformation: tdiInfo;
    mkWarning: tdiWarning;
    mkError: tdiError;
    mkConfirmation: tdiQuestion;
    else tdiNone;
  var LDefault: TTaskDialogButtons := [];
  if mbnNo in ADefault * AButtons then
    LDefault := [tdbNo]
  else if mbnCancel in ADefault * AButtons then
    LDefault := [tdbCancel]
  else if mbnRetry in ADefault * AButtons then
    LDefault := [tdbRetry]
  else if mbnOk in ADefault * AButtons then
    LDefault := [tdbOK]
  else if tdbYes in LButtons then
    LDefault := [tdbYes]
  else if tdbOK in LButtons then
    LDefault := [tdbOK]
  else if tdbRetry in LButtons then
    LDefault := [tdbRetry];
  { the text is the content, in the interface's size: a message box has no headline (the instruction's large one) }
  var LResult := TCustomTaskDialog.Show('', AText, LIcon, LButtons, 0, ACaption, nil, LDefault);
  Result := case LResult of
    mrOk: IDOK;
    mrYes: IDYES;
    mrNo: IDNO;
    mrRetry: IDRETRY;
    mrCancel: IDCANCEL;
    { closed (x, Esc): a box with only OK answers OK, as Windows' }
    else if LButtons = [tdbOK] then IDOK else IDCANCEL;
end;

initialization
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TTaskDialog]);
  MessageBoxHandler := ThemedMessageBox;

finalization
  if @MessageBoxHandler = @ThemedMessageBox then
    MessageBoxHandler := nil;

end.
