/// <summary>
///   상태표시줄 컨트롤. TCustomBar 공통 베이스 위에서 패널(칩) 렌더·서비스·
///   사이즈그립·블링크·키보드 상태를 제공합니다.
/// </summary>
unit Vcl.StatusBar;

interface

{$REGION 'uses'}
uses
  Vcl.ItemAction,
  Vcl.ActnList,
  System.SysUtils,
  System.Classes,
  System.Types,
  System.UITypes,
  System.Generics.Collections,
  Winapi.Windows,
  Winapi.Messages,
  Vcl.WinControls,
  Vcl.ExtCtrls,
  Vcl.Controls,
  Vcl.BarBase,
  Vcl.Blink,
  System.Lang,  { SLangDef — 대기 문구는 번역 대상 }
  Vcl.Buttons,        { TButton — spkZoom 의 「100%」 단추 }
  Vcl.Panel,          { TPanel — spkZoom 이 컨트롤 둘을 담는 판 }
  Vcl.RangeControls,  { TSlider · TProgressBar — spkZoom · spkProgress 가 담는 컨트롤 }
  Vcl.SliderDecor,    { TSliderValuePos — svpDrag(끄는 동안에만 값 말풍선) }
  System.Log,   { TLogEntry/TLogLevels — LogFollow 프로퍼티 타입 }
  System.Async,          { IAliveToken — 예약한 콜백의 UAF 가드 }
  Vcl.Themes,
  Vcl.Direct2D,
  Vcl.UIAProvider,
  Vcl.Svg,
  Vcl.Color;
{$ENDREGION}

type
  TCustomStatusBar = class;

  /// <summary>델파이의 <c>TStatusPanelStyle</c> — <see cref="TStatusPanel.Style"/>.</summary>
  TStatusPanelStyle = (psText, psOwnerDraw);
  /// <summary>델파이의 <c>TStatusPanelBevel</c> — <see cref="TStatusPanel.Bevel"/>.</summary>
  TStatusPanelBevel = (pbNone, pbLowered, pbRaised);

  /// <summary>
  ///   상태표시줄 표준(범용) 서비스 인터페이스. TStatusBar 가 구현하며 전역 접근자(예: SC.Status)로 노출한다.
  ///   메시지 영역과 이름 기반 패널·블링크 표시기의 표준 조작만 정의한다.
  ///   DB 연결·커밋 모드·녹화 등 앱 고유 상태는 포함하지 않는다 — 앱은 TStatusBar 를 상속한 하위
  ///   클래스에서 이 표준 API 위에 자체 로직을 구현한다.
  /// </summary>
  IStatusService = interface
    ['{E5F6A7B8-C9D0-1234-EFAB-555555555555}']
    /// <summary>메시지 패널('message')에 텍스트 설정. AForceFlush: UI 메시지 펌프 강제.</summary>
    procedure SetMessage(const AText: string; AForceFlush: Boolean = False);
    /// <summary>메시지 패널 초기화(블링크 표시기 포함 해제).</summary>
    procedure ClearMessage(AForceFlush: Boolean = True);

    /// <summary>이름으로 패널을 찾아(없으면 생성) 텍스트를 설정한다.</summary>
    procedure SetPanel(const AName, AText: string);
    /// <summary>패널의 글자색을 설정한다. clNone 이면 기본색.</summary>
    procedure SetPanelColor(const AName: string; AColor: TColor);
    /// <summary>패널 표시/숨김.</summary>
    procedure SetPanelVisible(const AName: string; AVisible: Boolean);
    /// <summary>패널을 제거한다(있으면).</summary>
    procedure RemovePanel(const AName: string);

    /// <summary>패널을 블링크 표시기로 켠다(예: 녹화 '● REC'). AText 지정 시 텍스트도 설정.</summary>
    procedure StartBlink(const AName: string; AColor: TColor; const AText: string = '');
    /// <summary>패널 블링크 표시기를 끈다.</summary>
    procedure StopBlink(const AName: string);
  end;

  /// <summary>상태바 패널을 어느 쪽에 붙일지.</summary>
  TStatusPanelAlign = (
    spaLeft,
    spaRight
  );

  /// <summary>
  ///   상태표시줄 패널의 종류(타입). 키보드 상태 종류(Caps/Num/Scroll/Insert)는
  ///   상태바가 타이머로 자동 갱신하며, spkCustom 은 소비자가 Text 를 직접 갱신합니다.
  /// </summary>
  TStatusPanelKind = (
    spkCustom,
    spkCapsLock,
    spkNumLock,
    spkScrollLock,
    spkInsert,
    /// <summary>
    ///   메시지 표시 전용 패널. <see cref="TStatusBar.ShowMessage"/> 가 이 종류의 패널을
    ///   찾아 아이콘·색·텍스트를 채우고, 표시한 내용은 메시지 히스토리에 쌓입니다.
    /// </summary>
    spkMessage,
    /// <summary>
    ///   자식 컨트롤을 담는 패널. <see cref="TStatusPanel.Control"/> 에 지정한 컨트롤이
    ///   패널 영역에 배치되며, 텍스트·아이콘은 그리지 않습니다(진행바·콤보 등).
    /// </summary>
    spkControl,
    /// <summary>
    ///   확대/축소 슬라이더 패널. <c>Kind</c> 를 이것으로 두면 패널이 <see cref="TSlider"/>
    ///   를 <b>스스로 만들어</b> 담고(−/+ 단추 + 백분율 표시), <see cref="TStatusPanel.Zoom"/>
    ///   으로 그 슬라이더를 내어 줍니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>수명은 패널이 진다</b> — <c>Control</c> 로 직접 넣은 컨트롤과 다른 점이다.
    ///   그쪽은 만든 쪽이 해제하지만 이것은 패널이 만들었으므로 패널이 해제한다.
    ///   주의: 값이 바뀌면 <c>Zoom.OnChange</c> 가 알린다 — 패널이 이벤트를 하나 더 만들지
    ///   않는 이유는 슬라이더의 것이 이미 그 일을 하기 때문이다(같은 일을 하는 통로가 둘이면
    ///   언젠가 한쪽만 걸린다). 패널은 그 이벤트를 차지하지 않는다.
    /// </remarks>
    spkZoom,
    /// <summary>
    ///   진행바 패널. <c>Kind</c> 를 이것으로 두면 패널이 <see cref="TProgressBar"/> 를
    ///   스스로 만들어 담고, <see cref="TStatusPanel.Progress"/> 로 내어 줍니다.
    /// </summary>
    /// <remarks>주의: 수명은 <see cref="spkZoom"/> 과 같은 규칙 — 패널이 만들었으므로 패널이 해제한다.</remarks>
    spkProgress
  );
  { 주의: 새 종류는 반드시 <b>끝에</b> 추가한다. 중간에 넣으면 서수가 밀려 기존 .dfm 의
    Kind 값이 다른 종류로 해석된다. }

  /// <summary>메시지의 성격. 아이콘과 색을 결정합니다.</summary>
  TStatusMessageKind = (
    smkInfo,
    smkSuccess,
    smkWarning,
    smkError
  );


  /// <summary>메시지 히스토리 한 건(시각·성격·본문).</summary>
  TStatusMessage = record
    Time: TDateTime;
    Kind: TStatusMessageKind;
    Text: string;
  end;

  /// <summary>
  ///   상태표시줄의 단일 패널(칩). 공통 TBarItem(Caption/IconName/Width/Name 등)을
  ///   상속하고, 상태바 고유 속성(Tab/Active/Dimmed/AutoWidth/ShowSeparator 등)을 추가합니다.
  ///   라벨은 Text 속성으로 다루며 내부적으로 상속 Caption 에 매핑됩니다.
  /// </summary>
  TStatusPanel = class(TBarItem, IBlinkable)
  private
    FActionLink: TItemActionLink;
    FActive: Boolean;
    FAlignment: TAlignment;
    FAutoSizeToText: Boolean;
    FAutoWidth: Boolean;
    FBlinkHidden: Boolean;
    FContentOffsetY: Integer;
    FControl: TControl;
    FDimmed: Boolean;
    FDropDown: Boolean;
    FFontColor: TColor;
    FHotFontColor: TColor;
    FIconColor: TColor;
    FKind: TStatusPanelKind;
    FMinWidth: Integer;
    /// <summary><see cref="Kind"/> 가 만들어 준 컨트롤 — <b>이 패널이 해제한다</b>.</summary>
    /// <remarks>주의: <c>FControl</c> 과 같은 것을 가리키지만 뜻이 다르다: <c>FControl</c> 은
    ///   「무엇을 배치할지」이고 이것은 「무엇을 해제할지」다. 밖에서 넣은 컨트롤은 여기 오지
    ///   않으므로, 남이 만든 것을 우리가 지우는 일이 생기지 않는다.</remarks>
    FOwnedControl: TControl;
    FProgress: TProgressBar;
    FZoom: TSlider;
    /// <summary><c>spkZoom</c> 이 담는 판 — 슬라이더와 「100%」 단추를 함께 앉힌다.</summary>
    FZoomHost: TPanel;
    FZoomReset: TButton;
    /// <summary>「100%」 단추가 되돌릴 값. 기본 100.</summary>
    FZoomDefault: Integer;
    FPanelAlign: TStatusPanelAlign;
    FShowSeparator: Boolean;
    FStyle: TStatusPanelStyle;
    FBevel: TStatusPanelBevel;
    FTab: Boolean;

    /// <summary>키보드 상태 패널이 누를 때 보낼 가상 키(0 이면 없음). <c>SetKeyboardDefaults</c> 가 정한다.</summary>
    FToggleKey: Word;
    FToggleKeyExtended: Boolean;

    FOnClick: TNotifyEvent;
    FOnDblClick: TNotifyEvent;
    FOnRightClick: TNotifyEvent;
    procedure SetDropDown(AValue: Boolean);
    procedure SetFontColor(AValue: TColor);
    procedure SetIconColor(AValue: TColor);
    procedure SetMinWidth(AValue: Integer);
    procedure SetShowSeparator(AValue: Boolean);
    procedure SetStyle(AValue: TStatusPanelStyle);
    procedure SetBevel(AValue: TStatusPanelBevel);
    /// <summary>경계선을 그릴지 — <see cref="Bevel"/> 이 <c>pbLowered</c> 이고 <see cref="ShowSeparator"/> 가 켜졌을 때.</summary>
    function  DrawsSeparator: Boolean;
    procedure SetContentOffsetY(AValue: Integer);

    function  GetBar: TCustomStatusBar;
    function  GetText: string;
    function  ItemPPI: Integer;
    /// <summary>바의 <c>Images</c> 에서 <c>ImageIndex</c> 가 가리키는 그림. 없으면 nil 이고 IconName 을 그린다.</summary>
    function  ListIcon: TSvgIcon;
    procedure SetActive(AValue: Boolean);
    procedure SetAutoSizeToText(AValue: Boolean);
    procedure SetAutoWidth(AValue: Boolean);
    procedure SetControl(AValue: TControl);
    procedure SetDimmed(AValue: Boolean);
    procedure SetKeyboardDefaults(const ALabel: string; AVirtKey: Word; AExtended, AInitialDimmed: Boolean);
    procedure SetKind(AValue: TStatusPanelKind);
    /// <summary>배율 단추 — 확대 비율을 <see cref="ZoomDefault"/> 로 되돌린다.</summary>
    procedure ZoomResetClick(ASender: TObject);
    /// <summary>배율 단추 캡션을 현재 <c>Zoom.Position</c> 으로 맞춘다.</summary>
    procedure UpdateZoomCaption;
    /// <summary><c>spkZoom</c> 이 담는 판의 배경을 상태바 배경색에 맞춘다.</summary>
    procedure SyncZoomHostColor;
    /// <summary><see cref="Kind"/> 가 스스로 만드는 컨트롤(슬라이더·진행바)을 짓는다.</summary>
    procedure BuildKindControl;
    function  GetZoomPercent: Integer;
    procedure SetZoomPercent(AValue: Integer);
    procedure SetText(const AValue: string);
    { IBlinkable }
    procedure BlinkTick(AVisible: Boolean);
    function  GetAction: TBasicAction;
    procedure SetAction(AValue: TBasicAction);
    procedure ActionChanged;
    function ActionShownOn: TControl;
  protected
    function  QueryInterface(const IID: TGUID; out Obj): HResult; stdcall;
    function  _AddRef: Integer; stdcall;
    function  _Release: Integer; stdcall;

    /// <summary>패널 너비를 계산합니다. 명시 Width 가 있으면 그 값을, 없으면 MinWidth 를 반환합니다.</summary>
    function  CalcWidth(AD2D: TD2DCanvas): Integer; override;

    /// <summary>글자·아이콘·패딩을 더한 <b>필요한</b> 폭(디바이스 px).</summary>
    /// <remarks>주의: <see cref="AutoSizeToText"/> 가 켜진 패널에 대해 <c>LayoutPanels</c> 가 쓴다.
    ///   <c>AD2D</c> 가 nil 이면 글자 폭을 뺀 값(아이콘+패딩)만 돌려준다.</remarks>
    function  TextWidthNeeded(AD2D: TD2DCanvas): Integer;

    /// <summary>패널 콘텐츠(탭/활성 칩 배경 + 아이콘 + 텍스트)를 렌더링합니다.</summary>
    procedure PaintTo(AD2D: TD2DCanvas); override;
    /// <summary>
    ///   그릴 글자 — 비어 있는 메시지 패널은 상태바의 <see cref="TStatusBar.IdleText"/> 를 보인다.
    /// </summary>
    /// <remarks>
    ///   주의: 디자이너에 떨어뜨린 메시지 패널은 글자를 갖지 않는다 — 대기 문구를 <c>Text</c> 에
    ///   넣으면 화면 문구가 <c>.dfm</c> 에 실린다. 그래서 그릴 때만 대신 보인다.
    /// </remarks>
    /// <returns>그릴 글자.</returns>
    function  DisplayText: string;
  public
    /// <summary>클릭을 보낸다 — 처리기가 따로 있으면 그것, 아니면 연결된 액션을 실행한다.</summary>
    procedure InvokeClick;
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;

    /// <summary>블링크로 현재 숨김 상태인지 여부(런타임 전용).</summary>
    property BlinkHidden: Boolean read FBlinkHidden;
    /// <summary>
    ///   이 패널에 담을 자식 컨트롤(진행바·콤보 등). 지정하면 <see cref="Kind"/> 가
    ///   자동으로 <c>spkControl</c> 이 되고, 레이아웃이 패널 영역에 컨트롤을 배치합니다.
    ///   텍스트·아이콘은 그리지 않습니다.
    /// </summary>
    /// <remarks>
    ///   주의: <b>수명은 소유하지 않습니다</b> — 컨트롤을 만든 쪽이 해제합니다. 상태바는 배치만 합니다.
    ///   주의: Parent 는 세터가 상태바로 지정합니다. VCL 규칙상 Parent 가 먼저여야 핸들이 생깁니다.
    /// </remarks>
    property Control: TControl read FControl write SetControl;

    /// <summary>「100%」 단추가 되돌릴 값(기본 100). <c>Kind = spkZoom</c> 에서만 뜻이 있다.</summary>
    property ZoomDefault: Integer read FZoomDefault write FZoomDefault default 100;
    /// <summary><c>Kind = spkZoom</c> 일 때 이 패널이 담은 확대/축소 슬라이더. 아니면 <c>nil</c>.</summary>
    /// <remarks>
    ///   주의: <b>값이 바뀌는 것을 알려면 여기에 건다</b> — <c>Panel.Zoom.OnChange := MapEvent(...)</c>.
    ///   배율 단추의 캡션은 패널이 슬라이더의 <c>DoChange</c> 로 따로 받으므로 <c>OnChange</c> 는 앱 것이다.
    ///   주의: 범위·서식도 여기서 바꾼다(<c>Min</c>·<c>Max</c>·<c>ValueFormat</c>). 패널은 상태바에
    ///   어울리는 <b>기본값</b>만 세워 둔다: 50~300%, −/+ 단추, 오른쪽에 백분율.
    /// </remarks>
    property Zoom: TSlider read FZoom;

    /// <summary><c>Kind = spkProgress</c> 일 때 이 패널이 담은 진행바. 아니면 <c>nil</c>.</summary>
    /// <remarks>주의: <c>Position</c>·<c>Indeterminate</c> 를 여기에 준다. 패널은 0~100 · 글자 없음
    ///   으로 세워 둔다 — 상태바 높이에 백분율 글자를 넣으면 읽히지 않는다.</remarks>
    property Progress: TProgressBar read FProgress;

    /// <summary>확대 비율(%) — <c>Kind = spkZoom</c> 일 때만 뜻이 있다. 아니면 100.</summary>
    /// <remarks>주의: <c>Zoom.Position</c> 의 짧은 이름이다. 슬라이더가 없으면 읽어도 100 이고
    ///   써도 아무 일이 없다 — 종류를 바꾸는 것을 잊었을 때 예외 대신 <b>움직이지 않는</b>
    ///   화면으로 드러난다.</remarks>
    property ZoomPercent: Integer read GetZoomPercent write SetZoomPercent;

    /// <summary>패널에 표시할 텍스트. 상속 Caption 에 매핑됩니다.</summary>
    property Text: string read GetText write SetText;

    /// <summary>클릭 처리기가 하나라도 걸려 있으면 True.</summary>
    /// <returns>걸려 있으면 True.</returns>
    function  HasClickHandler: Boolean;
  published
    /// <summary>연결할 액션. 캡션·활성·표시·힌트·아이콘·체크가 액션을 따라가고, 누르면 실행된다.</summary>
    property Action: TBasicAction read GetAction write SetAction;
    /// <summary>좌클릭 시 발생합니다. 디자이너에서 폼의 메서드를 걸 수 있습니다.</summary>
    /// <remarks>
    ///   코드에서 람다를 걸려면 <c>MapEvent</c> 를 쓰되 주인은 상태바로 준다 — 패널은 컴포넌트가 아니다.
    ///   키보드 상태 패널(<c>spkCaps</c> 등)의 키 토글은 이 이벤트와 따로 돈다.
    /// </remarks>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;

    /// <summary>더블클릭 시 발생합니다.</summary>
    property OnDblClick: TNotifyEvent read FOnDblClick write FOnDblClick;

    /// <summary>우클릭 시 발생합니다.</summary>
    property OnRightClick: TNotifyEvent read FOnRightClick write FOnRightClick;

    /// <summary>True이면 활성(선택됨) 강조로 표시합니다(칩 그룹용).</summary>
    property Active: Boolean read FActive write SetActive default False;

    /// <summary>패널 콘텐츠 수평 정렬.</summary>
    property Alignment: TAlignment read FAlignment write FAlignment default taLeftJustify;

    /// <summary>True이면 다른 패널이 차지하고 남은 공간을 전부 사용합니다.</summary>
    property AutoWidth: Boolean read FAutoWidth write SetAutoWidth default False;

    /// <summary>
    ///   True 이면 패널 폭을 <b>글자에 맞춰</b> 잡습니다(<see cref="MinWidth"/> 가 바닥).
    /// </summary>
    /// <remarks>
    ///   주의: <b>기본은 False 다</b> — 켜지 않으면 <see cref="Width"/>(기본 100)
    ///   가 폭을 정한다. 상태줄은 대개 폭이 고정인 짧은 칸(CAPS·NUM·줄:열)이라 글자마다
    ///   칸이 들썩이면 오히려 산만하다.
    ///   주의: <b>길이가 그때그때 다른 글</b>(파일 경로·메시지)에만 켠다. 켜지 않으면 긴 글이
    ///   100px 상자 안에서 잘려 「C:\Users\civili…」처럼 정작 봐야 할 끝이 사라진다.
    ///   주의: <see cref="AutoWidth"/> 와 다르다 — 그쪽은 <b>남은 자리를 전부</b> 먹고, 이쪽은
    ///   <b>제 글에 딱 맞게</b> 잡는다. 둘 다 켜면 AutoWidth 가 이긴다.
    /// </remarks>
    property AutoSizeToText: Boolean read FAutoSizeToText write SetAutoSizeToText default False;

    /// <summary>
    ///   아이콘/텍스트를 수직으로 이동시킬 px(음수=위). 탭(칩) 콘텐츠를
    ///   탭 모양에 맞춰 살짝 올릴 때 사용. 기본 0.
    /// </summary>
    property ContentOffsetY: Integer read FContentOffsetY write SetContentOffsetY default 0;

    /// <summary>True이면 흐린 색(TextDim)으로 표시합니다.</summary>
    property Dimmed: Boolean read FDimmed write SetDimmed default False;
    /// <summary>글자 뒤에 펼침 표시(⌄)를 그린다 — 누르면 메뉴가 나오는 패널.</summary>
    property DropDown: Boolean read FDropDown write SetDropDown default False;

    /// <summary>커스텀 폰트 색상. clNone이면 기본 테마색 사용.</summary>
    property FontColor: TColor read FFontColor write SetFontColor default clNone;
    /// <summary>마우스가 올라와 있는 동안의 글자 색. <c>clNone</c>(기본)이면 평소 색 그대로다 — 누르면 무언가 여는 링크 패널이 쓴다.</summary>
    property HotFontColor: TColor read FHotFontColor write FHotFontColor default clNone;
    /// <summary>아이콘 색. <c>clNone</c> 이면 상태바의 글자 색.</summary>
    property IconColor: TColor read FIconColor write SetIconColor default clNone;

    /// <summary>
    ///   패널 종류. spkCustom(기본)은 소비자가 Text 를 직접 갱신하고, 키보드 상태 종류
    ///   (spkCapsLock/spkNumLock/spkScrollLock/spkInsert)로 지정하면 상태바가 라벨·토글 콜백을
    ///   자동 구성하고 타이머로 상태를 갱신합니다.
    /// </summary>
    property Kind: TStatusPanelKind read FKind write SetKind default spkCustom;

    /// <summary>패널 최소 너비(px). AutoWidth 패널의 바닥값으로도 사용됩니다.</summary>
    property MinWidth: Integer read FMinWidth write SetMinWidth default 40;

    /// <summary>패널 정렬(좌측/우측). 좌측은 LeftPadding 부터, 우측은 그립 안쪽부터 배치됩니다.</summary>
    property PanelAlign: TStatusPanelAlign read FPanelAlign write FPanelAlign default spaLeft;

    /// <summary>
    ///   False이면 패널 우측(좌측 정렬) / 좌측(우측 정렬) 구분선을 그리지 않습니다.
    ///   탭 그룹(칩)처럼 구분선이 불필요한 경우 끕니다.
    /// </summary>
    property ShowSeparator: Boolean read FShowSeparator write SetShowSeparator default True;
    /// <summary>
    ///   칸의 테두리(델파이). <c>pbLowered</c>(기본)는 지금까지의 모양 — 칸 사이의 경계선, <c>pbNone</c> 은 경계선 없음,
    ///   <c>pbRaised</c> 는 칸을 두르는 얇은 테두리.
    /// </summary>
    property Bevel: TStatusPanelBevel read FBevel write SetBevel default pbLowered;
    /// <summary>
    ///   <c>psOwnerDraw</c> 면 글·아이콘 대신 상태바의 <c>OnDrawPanel</c> 이 <c>Canvas</c> 에 그린다. 기본 <c>psText</c>.
    /// </summary>
    property Style: TStatusPanelStyle read FStyle write SetStyle default psText;

    /// <summary>클릭 가능한 탭(칩)이면 True. 비활성일 때도 옅은 탭 배경(tab.inactive)을 그려 탭임을 표시한다.</summary>
    property Tab: Boolean read FTab write FTab default False;
  end;

  /// <summary>
  ///   TStatusPanel 컬렉션. ItemClass=TStatusPanel.
  ///   Add(name)/Find(name) 및 타입드 기본 Items[] 를 제공합니다.
  /// </summary>
  TStatusPanels = class(TBarItems)
  private
    function GetItem(AIndex: Integer): TStatusPanel;
  public
    constructor Create(AOwner: TCustomStatusBar);

    /// <summary>새 패널을 추가하고 Name 을 지정합니다.</summary>
    /// <param name="AName">패널 식별 이름. Find() 검색에 사용됩니다.</param>
    /// <returns>추가된 TStatusPanel</returns>
    function Add(const AName: string = ''): TStatusPanel;

    /// <summary>Name 으로 패널을 찾습니다.</summary>
    /// <param name="AName">찾을 패널의 Name</param>
    /// <returns>일치하는 TStatusPanel. 없으면 nil.</returns>
    function Find(const AName: string): TStatusPanel;

    /// <summary>인덱스로 패널에 접근합니다.</summary>
    property Items[AIndex: Integer]: TStatusPanel read GetItem; default;
  end;

  /// <summary>상태바가 쓰는 색 묶음. 지정하지 않으면 테마에서 채워집니다.</summary>
  TStatusBarColors = record
    Background: TColor;
    Border: TColor;
    Text: TColor;
    TextDim: TColor;
    Separator: TColor;
    ChipBg: TColor;
    ChipBorder: TColor;
    TabChipBg: TColor;
    /// <summary>탭 칩에 커서가 올라갔을 때의 배경.</summary>
    TabChipHot: TColor;
  end;

  TStatusBar = class;
  /// <summary>델파이의 <c>TDrawPanelEvent</c> — <c>psOwnerDraw</c> 인 칸 하나를 그린다.</summary>
  TDrawPanelEvent = procedure(StatusBar: TStatusBar; Panel: TStatusPanel; const Rect: TRect) of object;

  TStatusBarClickEvent = procedure(Sender: TObject; APanelIndex: Integer) of object;

  /// <summary>
  ///   상태표시줄 컨트롤. 좌/우 정렬 패널, AutoWidth 채움, 사이즈그립, 블링크,
  ///   키보드 상태 패널, IStatusService 를 제공합니다.
  /// </summary>
  TCustomStatusBar = class(TCustomBar, IStatusService, IAccessibleControl)
  private
    const TIMER_KEYBOARD = 100;
  private
    { 주의: 큐에 예약한 코드가 이 컨트롤이 파괴된 뒤 실행될 수 있다 — 표식을 함께 넘겨
      (TAsync.PostAlive) 그때는 아무것도 만지지 않게 한다. }
    FAlive: IAliveToken;
    FColors: TStatusBarColors;
    FColorsKnown: Boolean;
    FKeyboardState: Boolean;
    FLeftPadding: Integer;
    FLogMessages: Boolean;
    FLogFollow: Boolean;
    { 로그 따라가기가 아직 화면에 올리지 못한 건들(글자 + Objects 에 종류). 어느 스레드에서든 쓰므로
      FLogPendingLock 으로 지킨다. }
    FLogPending: TStringList;
    FLogPendingLock: TObject;
    FLogPendingPosted: Integer;   { 화면 갱신을 이미 메인 큐에 넣어 두었는가(interlocked 0/1) }
    FLogFollowLevels: TLogLevels;
    FMessageHistory: TList<TStatusMessage>;
    FMessageHistoryMax: Integer;
    FMessageTimer: TTimer;
    FSizeGrip: Boolean;

    FOnMessageClick: TNotifyEvent;
    FAutoHint: Boolean;
    FShowFieldKeys: Boolean;
    FIdleText: string;
    FHintHooked: Boolean;
    FSimplePanel: Boolean;
    FSimpleText: string;
    { SimplePanel 일 때 SimpleText 대신 보이는 롱힌트 }
    FSimpleHint: string;
    { 메시지 칸이 지금 롱힌트를 보이고 있는가 — 빈 힌트가 「힌트를 걷어라」인지 「아무 일 없음」인지 가른다. }
    FHintShowing: Boolean;

    FOnPanelClick: TStatusBarClickEvent;
    FOnPanelDblClick: TStatusBarClickEvent;

    procedure DoMessageTimer(ASender: TObject);
    function  FindMessagePanel: TStatusPanel;
    function  GetMessageCount: Integer;
    /// <summary>디자이너에 떨어뜨린 직후 기본 패널 두 개를 만든다.</summary>
    procedure CreateDefaultPanels;
    function  GetIdleText: string;
    function  IsFontStored: Boolean;
    function  IsIdleTextStored: Boolean;
    /// <summary>롱힌트 두 갈래(VCL·SC 바)를 잡거나 놓는다.</summary>
    procedure HookHints(AHook: Boolean);
    /// <summary>롱힌트 문자열을 메시지 패널에 반영한다. 비면 IdleText 로 되돌린다.</summary>
    procedure ApplyLongHint(const AText: string);
    procedure SetAutoHint(AValue: Boolean);
    procedure SetIdleText(const AValue: string);
    procedure SetSimplePanel(AValue: Boolean);
    procedure SetShowFieldKeys(AValue: Boolean);
    /// <summary>메시지가 없을 때 메시지 패널에 보일 글.</summary>
    function  RestingText: string;
    procedure SetSimpleText(const AValue: string);
    /// <summary><c>SimplePanel</c> 이 지금 보이는 글.</summary>
    function  ShownSimpleText: string;
    function  SimpleTextRect: TRect;
    function  GetPanels: TStatusPanels;
    function  HasKeyboardPanel: Boolean;
    function  IsInGripArea(AX, AY: Integer): Boolean;
    procedure LayoutPanels;
    procedure LayoutPanelControls;
    /// <summary>TLog 구독 핸들러. <b>워커 스레드에서 불릴 수 있다</b>.</summary>
    procedure HandleLogEntry(const AEntry: TLogEntry);
    procedure SetLogFollow(AValue: Boolean);
    procedure SetMessageHistoryMax(AValue: Integer);
    procedure RefreshKeyboardTimer;
    procedure SetColors(const AValue: TStatusBarColors);
    procedure SetLeftPadding(AValue: Integer);
    procedure SetSizeGrip(AValue: Boolean);
    procedure SetKeyboardState(AValue: Boolean);
    /// <summary>DFM 스트리밍용 Panels 세터. Assign으로 컬렉션을 복사합니다.</summary>
    procedure SetPanels(const AValue: TStatusPanels);
    procedure UpdateKeyboardState;
    /// <summary>툴팁 — 마우스 아래 칸의 <c>Hint</c>(짧은 쪽)를 그 칸 사각형에 건다.</summary>
    /// <remarks>주의: 힌트가 없는 칸에서는 처리하지 않고 넘긴다 — 그래야 상태 표시줄 자신의
    ///   <c>Hint</c> 가 <c>ShowHint</c> 규칙대로 뜬다(<c>TCustomTreeView.CMHintShow</c> 와 같다).</remarks>
    procedure CMHintShow(var AMsg: TCMHintShow); message CM_HINTSHOW;
    procedure WMSetCursor(var AMsg: TWMSetCursor); message WM_SETCURSOR;
    procedure WMTimer(var AMsg: TWMTimer); message WM_TIMER;

    function  EnsurePanel(const AName: string): TStatusPanel;

    { IStatusService (표준 범용) }
    procedure ClearMessage(AForceFlush: Boolean = True);
    procedure SetMessage(const AText: string; AForceFlush: Boolean = False);
    procedure SetPanel(const AName, AText: string);
    procedure SetPanelColor(const AName: string; AColor: TColor);
    procedure SetPanelVisible(const AName: string; AVisible: Boolean);
    procedure RemovePanel(const AName: string);
    procedure StartBlink(const AName: string; AColor: TColor; const AText: string = '');
    procedure StopBlink(const AName: string);
  protected
    function  FollowsFormFont: Boolean; override;
    { 이벤트 디스패처 — 메서드 포인터판 먼저, 익명판 나중에 부른다(Vcl.ControlEvents 규약). }
    procedure DoMessageClick; virtual;
    // IAccessibleControl — UIA 상태표시줄(urStatusBar + 패널 urText 항목) 노출.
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

    function  CreateItems: TBarItems; override;
    function  ItemAutoWidth(const AItem: TBarItem): Boolean; override;
    procedure DispatchClick(const AItem: TBarItem); override;
    /// <summary>
    ///   <c>Style = psOwnerDraw</c> 인 칸 하나를 <c>Canvas</c> 에 그린다. 캔버스에는 상태바의 글꼴·글자색·바탕색이 들어 있고
    ///   칸은 바탕색으로 칠해져 있다. <c>TStatusBar</c> 는 <c>OnDrawPanel</c> 을 부른다.
    /// </summary>
    procedure DrawPanel(Panel: TStatusPanel; const Rect: TRect); dynamic;
    procedure CreateWnd; override;
    procedure DblClick; override;
    procedure DestroyWnd; override;
    procedure MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer); override;
    procedure ColorApplied; override;
    procedure FontApplied; override;
    procedure UpdateTextColor;
    procedure DoPaintD2D(ACanvas: TD2DCanvas); override;
    procedure Loaded; override;
    function ColorGoesOverStyle: Boolean; override;
    procedure StyleTextChanged; override;
    procedure ThemeChanged; override;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    /// <summary>언어가 바뀔 때 패널의 <c>LangKey</c> 로 텍스트를 다시 읽습니다.</summary>
    procedure ApplyLanguage; override;


    /// <summary>
    ///   메시지를 <b>표시</b>합니다 — <c>Kind = spkMessage</c> 인 패널(없으면 이름이
    ///   'message' 인 패널)에 성격에 맞는 아이콘·색과 함께 본문을 넣고, 히스토리에 기록합니다.
    /// </summary>
    /// <param name="AText">표시할 본문.</param>
    /// <param name="AKind">메시지 성격(아이콘·색 결정). 기본 <c>smkInfo</c>.</param>
    /// <param name="AAutoHideMs">지정한 밀리초 뒤 자동으로 지웁니다. 0(기본)이면 유지합니다.</param>
    /// <remarks>
    ///   주의: 메시지 패널이 없어도 <b>히스토리에는 남습니다</b>. 화면에 자리가 없다고 기록까지
    ///   잃으면, 나중에 "그때 무슨 메시지가 떴었나"를 볼 수 없습니다.
    ///   주의: <see cref="LogMessages"/> 가 True 면 <c>TLog</c> 로도 보냅니다.
    /// </remarks>
    /// <param name="ABlink">True 면 메시지가 지워질 때까지 <b>깜빡입니다</b>. 기본 False.
    ///   <para>주의: <b>아껴 씁니다.</b> 움직이는 것은 눈을 끌지만 그만큼 읽기를 방해하고, 모든
    ///   메시지가 깜빡이면 아무것도 깜빡이지 않는 것과 같습니다 — 「하려던 일이 일어나지
    ///   않았다」에만 씁니다.</para>
    ///   <para>주의: 멎는 일은 이 메서드가 합니다 — 자동 숨김이나 <b>다음 메시지</b>에서 꺼지므로
    ///   <c>StopBlink</c> 를 따로 부를 필요가 없습니다.</para></param>
    procedure ShowMessage(const AText: string; AKind: TStatusMessageKind = smkInfo;
      AAutoHideMs: Integer = 0; ABlink: Boolean = False);

    /// <summary>메시지 히스토리를 최근 순으로 반환합니다(스냅샷 복사본).</summary>
    /// <returns>최근 항목이 앞에 오는 배열.</returns>
    function  MessageHistory: TArray<TStatusMessage>;

    /// <summary>메시지 히스토리를 비웁니다.</summary>
    procedure ClearMessageHistory;

    /// <summary>보관 중인 메시지 개수.</summary>
    property MessageCount: Integer read GetMessageCount;

  published
    /// <summary>바탕색. 정하지 않으면 테마의 것이고 폼 파일에 적히지 않는다. <c>clDefault</c> 는 되돌린다.</summary>
    /// <remarks><c>Style</c>·CSS 와의 차례는 <see cref="TCustomControl.ChosenBackground"/> 에 있다.</remarks>
    property Color;
    /// <summary>
    ///   메시지 패널을 클릭했을 때 발생합니다. 로그 뷰어를 여는 자리입니다 —
    ///   <see cref="MessageHistory"/> 를 그대로 넘겨 주면 됩니다.
    /// </summary>
    property OnMessageClick: TNotifyEvent read FOnMessageClick write FOnMessageClick;

    /// <summary>
    ///   메뉴·툴바·액션의 <b>롱힌트</b>를 메시지 패널에 자동으로 옮길지. 기본 True.
    /// </summary>
    /// <remarks>
    ///   주의: 두 갈래를 모두 잡는다 — <c>Application.OnHint</c>(VCL 컨트롤·<c>TAction</c>)와
    ///   <c>BarLongHintNotify</c>(SC 메뉴바·툴바·팝업). 둘 다 <b>앞 핸들러를 체인</b>하고
    ///   소멸자에서 되돌린다.
    ///   주의: <b>앱이 이미 자기 방식으로 힌트를 다루고 있으면 끈다</b> — 켜 두면 두 곳이 같은
    ///   패널에 써서 서로 덮어쓴다.
    /// </remarks>
    property AutoHint: Boolean read FAutoHint write SetAutoHint default True;
    /// <summary>
    ///   메시지와 힌트가 없는 동안 메시지 패널에 지금 입력 칸의 키를 보인다(<c>F2 거래처 찾기   F4 목록</c>). 기본은 False.
    /// </summary>
    /// <remarks>글은 <c>Vcl.Forms.FieldKeyHintText</c> 의 것이다. 쓸 키가 없는 칸에서는 <see cref="IdleText"/> 가 보인다.</remarks>
    property ShowFieldKeys: Boolean read FShowFieldKeys write SetShowFieldKeys default False;
    /// <summary>
    ///   가리키는 것이 없을 때 메시지 패널에 되돌릴 문구. 비우면(기본) 언어의 <c>statusbar.idle</c>.
    /// </summary>
    /// <remarks>
    ///   주의: 기본 문구는 읽을 때 언어에서 가져온다 — 생성자에서 채워 두면 디자이너가 그 화면 문구를
    ///   <c>.dfm</c> 에 실어, 언어를 바꿔도 폼에 남은 옛 문구가 이긴다.
    /// </remarks>
    property IdleText: string read GetIdleText write SetIdleText stored IsIdleTextStored;
    /// <summary>
    ///   True 면 칸들 대신 <see cref="SimpleText"/> 하나를 바 전체에 보입니다(델파이와 같음). 기본 False.
    /// </summary>
    /// <remarks>
    ///   칸과 칸에 담긴 컨트롤은 감춰질 뿐 그대로 남아, False 로 되돌리면 다시 보입니다. 켜진 동안 롱힌트
    ///   (<see cref="AutoHint"/>)는 이 자리에 보이고, 걷히면 <c>SimpleText</c> 로 돌아갑니다.
    ///   주의: <see cref="ShowMessage"/> 의 메시지는 칸에 쓰이므로 켜진 동안에는 보이지 않습니다.
    /// </remarks>
    property SimplePanel: Boolean read FSimplePanel write SetSimplePanel default False;
    /// <summary><see cref="SimplePanel"/> 이 True 일 때 보이는 글.</summary>
    property SimpleText: string read FSimpleText write SetSimpleText;
    /// <summary>패널을 눌렀을 때 발생합니다. 패널 인덱스가 인자로 넘어옵니다.</summary>
    property OnPanelClick: TStatusBarClickEvent read FOnPanelClick write FOnPanelClick;
    /// <summary>패널을 더블클릭했을 때 발생합니다. 패널 인덱스가 인자로 넘어옵니다.</summary>
    property OnPanelDblClick: TStatusBarClickEvent read FOnPanelDblClick write FOnPanelDblClick;

    /// <summary>폼 아래에 붙는 것이 기본이다.</summary>
    property Align default alBottom;
    /// <summary>글꼴. 색은 <see cref="Colors"/> 가 정하므로 저장 판정에서 뺀다.</summary>
    property Font stored IsFontStored;

    /// <summary>상태바 색 팔레트. 지정하지 않으면 테마 색을 씁니다.</summary>
    property Colors: TStatusBarColors read FColors write SetColors;
    /// <summary>패널 아이콘을 줄 이미지 리스트 — 패널의 <c>ImageIndex</c> 로 찾고, 없으면 <c>IconName</c>(SVG)으로 물러난다.</summary>
    property Images;

    /// <summary>보관할 최대 메시지 수(기본 100). 1 미만이면 1 로 보정합니다.</summary>
    property MessageHistoryMax: Integer read FMessageHistoryMax write SetMessageHistoryMax default 100;


    /// <summary>
    ///   True 면 <see cref="ShowMessage"/> 가 <c>TLog</c> 로도 기록합니다(태그 'Status').
    ///   성격에 따라 Info/Warn/Error 레벨을 고릅니다. 기본 False.
    /// </summary>
    property LogMessages: Boolean read FLogMessages write FLogMessages default False;

    /// <summary>
    ///   True 면 <c>TLog</c> 를 구독해 <b>들어오는 로그를 메시지 패널에 표시</b>합니다.
    ///   기본 False.
    /// </summary>
    /// <remarks>
    ///   <see cref="LogMessages"/> 와 방향이 반대다 — 그쪽은 상태바 → 로그, 이쪽은 로그 →
    ///   상태바다. 둘 다 켜면 상태바가 자기 메시지를 로그에 쓰고 그게 다시 돌아오므로
    ///   <b>같이 켜지 않는다</b>(태그 'Status' 는 걸러 낸다).
    ///   주의: 로그는 어느 스레드에서든 들어온다. 그래서 표시는 <c>TThread.Queue</c> 로 메인
    ///   스레드에 넘긴다(VCL 은 스레드 안전하지 않다).
    /// </remarks>
    property LogFollow: Boolean read FLogFollow write SetLogFollow default False;
    /// <summary>
    ///   <see cref="LogFollow"/> 가 표시할 레벨. 기본 경고 이상
    ///   (<c>[llWarning, llError, llFatal]</c>) — Debug 까지 흘리면 상태바가 쉴 새 없이 바뀐다.
    /// </summary>
    property LogFollowLevels: TLogLevels read FLogFollowLevels write FLogFollowLevels
      default [llWarning, llError, llFatal];

    /// <summary>CAPS/NUM/SCRL/INS 패널을 자동 생성하고 타이머로 업데이트합니다.</summary>
    property KeyboardState: Boolean read FKeyboardState write SetKeyboardState default False;

    /// <summary>
    ///   좌측 정렬 패널의 시작 X 여백(px). 폼의 둥근 모서리를 피해 첫 칩을
    ///   띄워 그릴 때 사용. 기본 0.
    /// </summary>
    property LeftPadding: Integer read FLeftPadding write SetLeftPadding default 0;

    /// <summary>오른쪽 하단에 리사이즈 그립을 표시합니다.</summary>
    property SizeGrip: Boolean read FSizeGrip write SetSizeGrip default True;

    /// <summary>
    ///   상태바 패널 컬렉션. 디자인타임 DFM 스트리밍·컬렉션 에디터를 지원합니다.
    /// </summary>
    property Panels: TStatusPanels read GetPanels write SetPanels;
  end;

  [ComponentPlatforms(pfidWindows)]
  TStatusBar = class(TCustomStatusBar)
  private
    FOnDrawPanel: TDrawPanelEvent;
  protected
    procedure DrawPanel(Panel: TStatusPanel; const Rect: TRect); override;
  published
    /// <summary><c>Style = psOwnerDraw</c> 인 칸을 그린다 — <c>StatusBar.Canvas</c> 의 <c>Rect</c> 안에.</summary>
    property OnDrawPanel: TDrawPanelEvent read FOnDrawPanel write FOnDrawPanel;
  end;

resourcestring
  SStatusBarZoomResetToFormat = '확대 비율을 %d%% 로 되돌립니다';
  SStatusBarZoomResetTo100 = '확대 비율을 100% 로 되돌립니다';

implementation

{$REGION 'uses'}
uses
  Vcl.Forms,
  System.Math,
  Vcl.WinForms,
  Vcl.OwnerDraw,
  Vcl.ButtonTypes,
  Vcl.ButtonRender,
  Vcl.Style;
{$ENDREGION}

type
  { 상태바 배율 패널의 슬라이더 — 값이 바뀌면 패널의 배율 단추 캡션을 고쳐 쓴다. OnChange 는 앱 몫이다. }
  TStatusZoomSlider = class(TSlider)
  private
    FPanel: TStatusPanel;
  protected
    procedure DoChange; override;
  end;

procedure TStatusZoomSlider.DoChange;
begin
  if Assigned(FPanel) then
  begin
    FPanel.UpdateZoomCaption;
  end;

  inherited;
end;

const
  // 96DPI 기준 논리 메트릭
  ICON_SIZE = 14;          { 아이콘 크기(96DPI 논리 px) }
  TEXT_PAD  = 6;           { 패널 좌우 텍스트 패딩 }
  CHEVRON_SIZE = 10;       { 펼침 표시 크기 }
  ICON_TEXT_GAP = 6;       { 아이콘 ↔ 텍스트 간격 }
  ICON_VALIGN_NUDGE = 1;   { 아이콘 수직 미세보정(텍스트 광학중심 정렬, +면 아래로) }
  GRIP_W = 18;             { 사이즈 그립 예약 폭 — 우측 정렬 패널이 그립과 겹치지 않게 }
  GRIP_HIT = 16;           { 사이즈 그립 히트 영역(우하단) }

  { 값 칸이 없으므로(svpDrag) 이 폭은 −/+ 단추와 <b>트랙</b>에 그대로 쓰인다. }
  { spkZoom 의 기본 범위(%) — 워드·브라우저가 쓰는 폭과 같다. 앱이 Zoom.Min/Max 로 바꾼다. }
  ZOOM_MIN_DEFAULT = 50;
  ZOOM_MAX_DEFAULT = 300;

  { 스스로 컨트롤을 담는 패널의 기본 폭(96DPI 논리 px). 주의: −/+ 단추와 백분율 칸까지 들어갈
    만큼은 되어야 한다 — 좁으면 트랙이 사라지고 단추만 남는다.
    주의: <b>상태 표시줄은 <u>보조 정보</u> 자리다</b> — 넓게 잡지 않는다.
    확대 비율은 눈금을 읽는 것이 아니라 <b>대충 끌어 맞추는</b> 것이라 그만큼 필요 없다. }
  ZOOM_WIDTH_DEFAULT = 168;

  { 배율 단추의 폭(96DPI 논리값) — 「100%」·「300%」 네 글자가 들어갈 만큼만.
    주의: <b>이 단추는 두 가지 일을 한다</b>: 평소에는 <b>현재 배율</b>을
    적어 두고, 누르면 <see cref="TStatusPanel.ZoomDefault"/> 로 <b>되돌린다</b>.
    주의: 그래서 <c>bvGhost</c> 다 — 평소에는 테두리가 없어 <b>표시</b>로 읽히고, 마우스가 닿으면
    상자가 떠올라 <b>단추</b>임이 드러난다. 옆의 −/+ 도 같은 규칙으로 그린다.
    주의: 포커스는 받지 않는다(<c>TabStop := False</c>) — 탭으로 상태 표시줄에 들어가 스페이스로
    배율이 되돌아가는 사고를 막는다. }
  ZOOM_RESET_W = 34;
  PROGRESS_WIDTH_DEFAULT = 140;

{$REGION 'TStatusPanel'}
procedure TStatusPanel.SetDropDown(AValue: Boolean);
begin
  if FDropDown <> AValue then
  begin
    FDropDown := AValue;
    Changed(True);
  end;
end;

procedure TStatusPanel.SetIconColor(AValue: TColor);
begin
  if FIconColor <> AValue then
  begin
    FIconColor := AValue;
    Changed(True);
  end;
end;

procedure TStatusPanel.SetFontColor(AValue: TColor);
begin
  if FFontColor <> AValue then
  begin
    FFontColor := AValue;
    Changed(True);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TStatusPanel.SetMinWidth(AValue: Integer);
begin
  if FMinWidth <> AValue then
  begin
    FMinWidth := AValue;
    Changed(True);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TStatusPanel.SetStyle(AValue: TStatusPanelStyle);
begin
  if FStyle <> AValue then
  begin
    FStyle := AValue;
    Changed(False);
  end;
end;

procedure TStatusPanel.SetBevel(AValue: TStatusPanelBevel);
begin
  if FBevel <> AValue then
  begin
    FBevel := AValue;
    Changed(False);
  end;
end;

function TStatusPanel.DrawsSeparator: Boolean;
begin
  Result := FShowSeparator and (FBevel = pbLowered);
end;

function TCustomStatusBar.FollowsFormFont: Boolean;
begin
  { Windows 의 글꼴이다 — 폼의 Font 를 따르지 않는다(델파이도) }
  Result := False;
end;

procedure TCustomStatusBar.DrawPanel(Panel: TStatusPanel; const Rect: TRect);
begin
end;

procedure TStatusBar.DrawPanel(Panel: TStatusPanel; const Rect: TRect);
begin
  if Assigned(FOnDrawPanel) then
  begin
    FOnDrawPanel(Self, Panel, Rect);
  end;
end;

procedure TStatusPanel.SetShowSeparator(AValue: Boolean);
begin
  if FShowSeparator <> AValue then
  begin
    FShowSeparator := AValue;
    Changed(True);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

procedure TStatusPanel.SetContentOffsetY(AValue: Integer);
begin
  if FContentOffsetY <> AValue then
  begin
    FContentOffsetY := AValue;
    Changed(True);   { 컬렉션의 Update 가 소유 컨트롤을 다시 그린다 }
  end;
end;

constructor TStatusPanel.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FActive := False;
  FAlignment := taLeftJustify;
  FAutoWidth := False;
  FContentOffsetY := 0;
  FFontColor := clNone;
  FHotFontColor := clNone;
  FIconColor := clNone;
  FMinWidth := 40;
  FPanelAlign := spaLeft;
  FZoomDefault := 100;
  FShowSeparator := True;
  FBevel := pbLowered;
  FStyle := psText;

  // 상속 Width 기본값은 0 이므로 상태바 패널 기본 폭(100)으로 초기화
  Width := 100;
end;

destructor TStatusPanel.Destroy;
begin
  FreeAndNil(FActionLink);
  // RemovePanel 외 해제 경로(Panels.Clear/DFM 재스트리밍/항목 Free)에서도 블링크 매니저 등록을
  // 반드시 해제한다 — 안 하면 500ms 틱이 해제된 패널을 접근해 AV. 유닛 finalization 이후에는
  // Instance 가 nil 일 수 있으므로 가드한다
  if (TBlinkManager.Instance <> nil) and TBlinkManager.Instance.IsRegistered(Self) then
  begin
    TBlinkManager.Instance.Unregister(Self);
  end;

  { 주의: <b>우리가 만든 것만 해제한다</b> — <c>Control</c> 로 밖에서 넣은 컨트롤은 만든 쪽이
    해제한다(그 프로퍼티의 설명). 둘을 가르지 않으면 남의 컨트롤을 지우거나 우리 것을 샌다. }
  if Assigned(FOwnedControl) then
  begin
    var LOwned := FOwnedControl;

    FOwnedControl := nil;
    FProgress := nil;
    FZoom := nil;
    FZoomHost := nil;
    FZoomReset := nil;
    FControl := nil;

    LOwned.Free;
  end;

  inherited;
end;

function TStatusPanel.GetBar: TCustomStatusBar;
begin
  if (Collection <> nil) and (Collection.Owner is TCustomStatusBar) then
  begin
    Result := TCustomStatusBar(Collection.Owner);
  end
  else
  begin
    Result := nil;
  end;
end;

function TStatusPanel.GetText: string;
begin
  Result := Caption;
end;

function TStatusPanel.ItemPPI: Integer;
begin
  var LBar := GetBar;

  if LBar <> nil then
  begin
    Result := LBar.CurrentPPI;
  end
  else
  begin
    Result := 96;
  end;
end;

procedure TStatusPanel.SetActive(AValue: Boolean);
begin
  if FActive <> AValue then
  begin
    FActive := AValue;
    Changed(False);
  end;
end;

procedure TStatusPanel.SetAutoSizeToText(AValue: Boolean);
begin
  if FAutoSizeToText <> AValue then
  begin
    FAutoSizeToText := AValue;
    Changed(False);
  end;
end;

procedure TStatusPanel.SetAutoWidth(AValue: Boolean);
begin
  if FAutoWidth <> AValue then
  begin
    FAutoWidth := AValue;
    Changed(False);
  end;
end;

procedure TStatusPanel.SetControl(AValue: TControl);
begin
  if FControl = AValue then
  begin
    Exit;
  end;

  // 떼어 낼 때는 부모만 끊는다 — 수명은 만든 쪽 몫이라 해제하지 않는다.
  if Assigned(FControl) then
  begin
    FControl.Parent := nil;
  end;

  FControl := AValue;

  if Assigned(FControl) then
  begin
    var LBar := GetBar;
    if Assigned(LBar) then
    begin
      // 주의: Parent 를 가장 먼저 지정한다. 윈도우 핸들이 필요한 속성·메서드를 Parent 설정 전에
      //   부르면 "Control has no parent window" 가 난다(프로젝트 공통 함정).
      FControl.Parent := LBar;
    end;

    FKind := spkControl;   // 컨트롤을 담으면 텍스트·아이콘은 그리지 않는다
  end;

  Changed(True);
end;

procedure TStatusPanel.SetDimmed(AValue: Boolean);
begin
  if FDimmed <> AValue then
  begin
    FDimmed := AValue;
    Changed(False);
  end;
end;

{ 키보드 상태 종류로 지정된 패널의 기본 라벨·정렬·토글 콜백을 자동 구성한다.
  라벨은 아직 비어 있을 때만 설정하여 소비자 지정 라벨을 덮어쓰지 않는다. }
procedure TStatusPanel.SetKeyboardDefaults(const ALabel: string; AVirtKey: Word; AExtended, AInitialDimmed: Boolean);
begin
  if GetText = '' then
  begin
    Text := ALabel;
  end;

  // 키보드 상태 배지는 짧은 라벨(CAPS/NUM/INS)이므로 스너그한 고정폭으로 강제한다.
  // (패널 기본 Width 는 100 이라 그대로 두면 너무 넓다. LayoutPanels 는 Width 를 사용.)
  // 텍스트 렌더 패딩을 감안해 4자 라벨(CAPS)이 잘리지 않는 최소 폭으로 설정한다.
  // 더 넓게 원하면 Kind 지정 후 Width 를 다시 설정하면 된다.
  Width := 50;
  FMinWidth := 50;

  FAlignment := taCenter;
  FDimmed := AInitialDimmed;

  // 누르면 그 키를 한 번 보내 상태를 뒤집는다(TStatusBar.DispatchClick).
  FToggleKey := AVirtKey;
  FToggleKeyExtended := AExtended;
end;

procedure TStatusPanel.ZoomResetClick(ASender: TObject);
begin
  if Assigned(FZoom) then
  begin
    { 값을 세우면 슬라이더가 <c>OnChange</c> 로 알린다 — 여기서 따로 알리지 않는다
      (같은 일을 하는 통로가 둘이면 언젠가 한쪽만 걸린다). }
    FZoom.Position := FZoomDefault;
  end;
end;

procedure TStatusPanel.SyncZoomHostColor;
begin
  if not Assigned(FZoomHost) then
  begin
    Exit;
  end;

  var LBar := GetBar;
  if not Assigned(LBar) then
  begin
    Exit;
  end;

  { 주의: <b>판의 배경은 상태바를 따라간다</b> — TPanel 의 기본은 UseThemeColor=True 라
    Theme('bg')(창 <b>본문</b> 배경)를 칠하는데, 상태바는 Theme('statusbar.bg') 로 칠한다.
    두 토큰은 대개 다른 색이라, 그대로 두면 이 판만 밝게 떠 보인다.
    주의: <c>ParentColor</c> 로는 안 된다 — 상태바는 자기 <c>Color</c> 프로퍼티를 갱신하지 않고
    <c>FColors.Background</c> 로 직접 그리므로, 부모의 Color 를 따라가 봐야 엉뚱한 값이다. }
  FZoomHost.UseThemeColor := False;
  FZoomHost.Color := LBar.Colors.Background;
end;

procedure TStatusPanel.UpdateZoomCaption;
begin
  if not Assigned(FZoomReset) or not Assigned(FZoom) then
  begin
    Exit;
  end;

  { 주의: 서식은 슬라이더의 것을 쓴다 — 말풍선과 단추가 <b>다른 모양</b>으로 같은 값을 적으면
    둘이 다른 값처럼 보인다. 앱이 <c>ValueFormat</c> 을 바꾸면 여기도 따라간다. }
  var LFormat := FZoom.ValueFormat;

  if LFormat = '' then
  begin
    LFormat := '%d%%';
  end;

  FZoomReset.Caption := Format(LFormat, [FZoom.Position]);

  { 캡션이 배율을 따라가므로 「무엇이 일어나는가」는 힌트만 말한다. }
  FZoomReset.Hint := SRes(@SStatusBarZoomResetToFormat, [FZoomDefault]);
end;

procedure TStatusPanel.BuildKindControl;
begin
  { 종류를 바꿔 가며 세우면 앞의 것이 남는다 — 새로 짓기 전에 우리 것을 걷는다. }
  if Assigned(FOwnedControl) then
  begin
    var LOld := FOwnedControl;

    FOwnedControl := nil;
    FProgress := nil;
    FZoom := nil;
    FControl := nil;

    LOld.Free;
  end;

  { 주의: <b>폭은 <c>Width</c> 에 준다 — <c>MinWidth</c> 가 아니다.</b> <c>CalcWidth</c> 는
    <c>Width > 0</c> 이면 그 값을, 아니면 <c>MinWidth</c> 를 쓴다.
    주의: <b>「비어 있을 때만 채운다」로 두면 한 번도 걸리지 않는다</b> — 패널은 만들어질 때
    이미 <b>0 이 아닌 폭</b>을 갖고, 그 폭에서는 슬라이더가 −/+ 와 단추에 눌려 트랙이 26px 로
    준다. 그래서 <b>무조건</b> 세운다.
    주의: <b>앱이 다른 폭을 원하면 <c>Kind</c> 를 준 <u>뒤에</u> 적는다</b> — 그 순서가 자연스럽고
    (종류를 정하고 크기를 정한다), 여기서 뒤늦게 덮을 일도 없다. }
  if FKind = spkZoom then
  begin
    Width := ZOOM_WIDTH_DEFAULT;
  end
  else
  begin
    Width := PROGRESS_WIDTH_DEFAULT;
  end;

  var LBar := GetBar;

  { 주의: <b>상태바가 아직 없으면 짓지 않는다</b> — 컨트롤은 Parent 가 있어야 핸들을 얻는다.
    .dfm 스트리밍에서는 Kind 가 컬렉션이 상태바에 붙기 <b>전에</b> 들어올 수 있다. }
  if not Assigned(LBar) then
  begin
    Exit;
  end;

  case FKind of
    spkZoom:
    begin
      { 주의: <b>담는 판을 하나 둔다</b> — 이 종류는 컨트롤을 <b>둘</b> 담는다(슬라이더 + 「100%」).
        상태바의 배치는 패널당 컨트롤 <b>하나</b>만 앉히므로, 둘을 나란히 두려면 그 하나가
        판이어야 한다. }
      FZoomHost := TPanel.Create(LBar);
      FZoomHost.Parent := LBar;
      FZoomHost.Border.Visible := False;
      SyncZoomHostColor;

      { 주의: <b>기본값으로 되돌리는 단추</b>. 슬라이더를 끌어 100% 를
        정확히 맞추는 것은 어렵고, 「원래대로」는 확대/축소에서 가장 자주 하는 일이다.
        주의: <c>alRight</c> 라 슬라이더가 남은 자리를 다 쓴다 — 판이 넓어지면 트랙이 넓어진다. }
      FZoomReset := TButton.Create(FZoomHost);
      FZoomReset.Parent := FZoomHost;
      FZoomReset.Align := alRight;
      FZoomReset.Width := MulDiv(ZOOM_RESET_W, ItemPPI, 96);
      FZoomReset.Caption := '100%';
      FZoomReset.Hint := SRes(@SStatusBarZoomResetTo100);

      { 주의: <b>평소엔 표시, 호버엔 단추</b> — 근거는 ZOOM_RESET_W 주석에 있다. }
      FZoomReset.Variant := bvGhost;
      FZoomReset.TabStop := False;
      FZoomReset.Radius := 3;
      FZoomReset.OnClick := ZoomResetClick;

      FZoom := TStatusZoomSlider.Create(FZoomHost);
      TStatusZoomSlider(FZoom).FPanel := Self;
      FZoom.Parent := FZoomHost;
      FZoom.Align := alClient;

      { 주의: <c>Transparent</c> 는 슬라이더의 <b>기본값</b>이라 여기서 켜지 않는다 — 담는 판
        (<see cref="SyncZoomHostColor"/>)이 상태바 색을 쓰고, 슬라이더가 그 색을 따라간다.
        슬라이더가 <c>Theme('bg')</c> 를 덮어 칠하면 상태바 위에 <b>흰 네모</b>가 뜬다. }

      { 상태바 높이에 맞춘 낮은 키 — 트랙·썸이 줄에 눌리지 않는다. }
      FZoom.CompactMode := True;
      FZoom.Min := ZOOM_MIN_DEFAULT;
      FZoom.Max := ZOOM_MAX_DEFAULT;
      FZoom.Position := 100;

      { −/+ 는 슬라이더가 낸다 — 상태바가 단추 둘을 따로 얹으면 그 배치·DPI 를 또 관리해야 한다. }
      FZoom.ShowSpinButtons := True;

      { 주의: <b>숫자는 <u>끄는 동안에만</u> 띄운다</b>(<c>svpDrag</c>).
        기본값 <c>svpRight</c> 은 트랙 오른쪽에 <b>고정 칸</b>을 떼어 가는데, 상태줄처럼 폭이
        아쉬운 자리에서는 그 칸이 트랙을 거의 다 먹어 <b>끌 자리가 남지 않는다</b>.
        평소에는 한 줄도 쓰지 않고, 정확한 숫자는 정작 필요한 순간(끄는 동안)에만 뜬다.
        주의: <c>ShowValue</c> 는 켜 둔다 — 말풍선도 그 스위치를 함께 본다. }
      FZoom.ShowValue := True;
      FZoom.ValuePos := svpDrag;
      FZoom.ValueFormat := '%d%%';
      FZoom.ShowTicks := False;

      { 주의: <b>단추가 현재 배율을 적는다</b> — 슬라이더를 끌든 단축키로 <c>ZoomPercent</c> 를 쓰든
        <c>SetPosition</c> 을 지나므로 슬라이더의 DoChange(TStatusZoomSlider) 한 곳이면 된다.
        주의: <c>OnChange</c> 에 걸지 않는다 — 앱이 값 변화를 받는 자리가 그것이라, 패널이 차지하면
        앱이 거는 순간 캡션이 조용히 멈춘다. }
      UpdateZoomCaption;

      FOwnedControl := FZoomHost;
    end;

    spkProgress:
    begin
      FProgress := TProgressBar.Create(LBar);
      FProgress.Parent := LBar;
      FProgress.Min := 0;
      FProgress.Max := 100;

      { 주의: 상태바 높이에 백분율 글자를 넣으면 읽히지 않는다 — 숫자가 필요하면 옆 패널에 적는다. }
      FProgress.ShowText := False;

      FOwnedControl := FProgress;
    end;
  end;

  FControl := FOwnedControl;
end;

function TStatusPanel.GetZoomPercent: Integer;
begin
  if Assigned(FZoom) then
  begin
    Exit(Round(FZoom.Position));
  end;

  Result := 100;
end;

procedure TStatusPanel.SetZoomPercent(AValue: Integer);
begin
  if Assigned(FZoom) then
  begin
    FZoom.Position := AValue;
  end;
end;

procedure TStatusPanel.SetKind(AValue: TStatusPanelKind);
begin
  if FKind = AValue then
  begin
    Exit;
  end;

  FKind := AValue;

  case FKind of
    spkCapsLock:
    begin
      SetKeyboardDefaults('CAPS', VK_CAPITAL, False, True);
    end;
    spkNumLock:
    begin
      SetKeyboardDefaults('NUM', VK_NUMLOCK, True, True);
    end;
    spkScrollLock:
    begin
      SetKeyboardDefaults('SCRL', VK_SCROLL, False, True);
    end;
    spkInsert:
    begin
      SetKeyboardDefaults('INS', VK_INSERT, False, False);
    end;
    spkZoom, spkProgress:
    begin
      BuildKindControl;
    end;
  end;

  var LBar := GetBar;
  if Assigned(LBar) then
  begin
    LBar.RefreshKeyboardTimer;
  end;

  Changed(False);
end;

procedure TStatusPanel.SetText(const AValue: string);
begin
  // 상속 Caption 에 매핑 — Caption setter 가 Changed(False) 를 호출한다
  Caption := AValue;
end;

procedure TStatusPanel.BlinkTick(AVisible: Boolean);
begin
  FBlinkHidden := not AVisible;
  Changed(False);
end;

function TStatusPanel.QueryInterface(const IID: TGUID; out Obj): HResult;
begin
  if GetInterface(IID, Obj) then
  begin
    Result := S_OK;
  end
  else
  begin
    Result := E_NOINTERFACE;
  end;
end;

function TStatusPanel._AddRef: Integer;
begin
  Result := -1;
end;

function TStatusPanel._Release: Integer;
begin
  Result := -1;
end;

function TStatusPanel.CalcWidth(AD2D: TD2DCanvas): Integer;
begin
  // 명시 Width(96DPI 논리) 우선 — 베이스 레이아웃은 미사용(상태바가 자체 LayoutPanels 수행)
  if Width > 0 then
  begin
    Result := MulDiv(Width, ItemPPI, 96);
  end
  else
  begin
    Result := MulDiv(FMinWidth, ItemPPI, 96);
  end;
end;

function TStatusPanel.DisplayText: string;
begin
  Result := Text;
  if FKind = spkMessage then
  begin
    { 걷힌 힌트는 대기 문구를 남긴다(ApplyLongHint) — 그것도 비어 있는 것이다 }
    var LBar := GetBar;
    if (LBar <> nil) and ((Result = '') or (Result = LBar.IdleText)) then
    begin
      Result := LBar.RestingText;
    end;
  end;
end;

function TStatusPanel.HasClickHandler: Boolean;
begin
  Result := Assigned(FOnClick) or (FToggleKey <> 0) or (GetAction <> nil);
end;

function TStatusPanel.ListIcon: TSvgIcon;
begin
  var LBar := GetBar;
  Result := if (LBar <> nil) and (LBar.Images <> nil) then LBar.Images.GetIcon(ImageIndex) else nil;
end;

function TStatusPanel.TextWidthNeeded(AD2D: TD2DCanvas): Integer;
begin
  { 아이콘 슬롯 + 좌우 패딩 + 글자 — <c>PaintTo</c> 와 <b>같은 상수</b>를 쓴다. 갈리면 상자가
    글자보다 작아져 결국 잘린다. }
  Result := MulDiv(TEXT_PAD, ItemPPI, 96) * 2;

  if (IconName <> '') or (ListIcon <> nil) then
  begin
    Inc(Result, MulDiv(ICON_SIZE + ICON_TEXT_GAP, ItemPPI, 96));
  end;

  if FDropDown then
  begin
    Inc(Result, MulDiv(CHEVRON_SIZE + ICON_TEXT_GAP, ItemPPI, 96));
  end;

  var LText := DisplayText;
  if (LText <> '') and Assigned(AD2D) then
  begin
    Inc(Result, AD2D.TextWidth(LText));
  end;
end;

procedure TStatusPanel.PaintTo(AD2D: TD2DCanvas);
var
  LBar: TCustomStatusBar;
  LBaseColor: TColor;
  LTextColor: TColor;
  LRect: TRect;
  LPPI: Integer;
  LIconSize: Integer;
  LTextPad: Integer;
  LIconGap: Integer;
  LTextW: Integer;
  LIconW: Integer;
  LIconY: Integer;
  LStart: Integer;
  LText: string;
begin
  LBar := GetBar;

  if LBar = nil then
  begin
    Exit;
  end;

  if FBlinkHidden then
  begin
    Exit;
  end;

  LText := DisplayText;

  // 컨트롤을 담은 패널은 자식 컨트롤이 스스로 그린다 — 텍스트·아이콘을 겹쳐 그리면
  // 컨트롤 뒤로 글자가 비쳐 지저분해진다.
  if Assigned(FControl) then
  begin
    Exit;
  end;

  LRect := Bounds;
  LPPI := ItemPPI;

  if FBevel = pbRaised then
  begin
    AD2D.DrawRect(Rect(LRect.Left + 1, LRect.Top + 2, LRect.Right - 1, LRect.Bottom - 1), LBar.Colors.Separator);
  end;

  { 디자이너에서는 글로 보인다: 그려 줄 코드가 없다 }
  if (FStyle = psOwnerDraw) and not (csDesigning in LBar.ComponentState) then
  begin
    var LInside := Rect(LRect.Left + 2, LRect.Top + 3, LRect.Right - 2, LRect.Bottom - 2);
    var LLook := Default(TOwnerItemLook);
    LLook.Font := LBar.Font;
    LLook.TextColor := if FFontColor <> clNone then FFontColor else LBar.Colors.Text;
    LLook.BackColor := LBar.Colors.Background;
    var LSelf := Self;
    PaintOwnerDrawn(AD2D, LBar.Canvas, LInside, LBar.ClientRect, [], LLook,
      procedure
      begin
        LBar.DrawPanel(LSelf, LInside);
      end);
    Exit;
  end;

  LIconSize := MulDiv(ICON_SIZE, LPPI, 96);
  LTextPad := MulDiv(TEXT_PAD, LPPI, 96);
  LIconGap := MulDiv(ICON_TEXT_GAP, LPPI, 96);

  // 기본 텍스트 색 — Active/Dimmed 에 따라 결정
  if FActive then
  begin
    LBaseColor := LBar.Colors.Text;
  end
  else
  if FDimmed then
  begin
    LBaseColor := LBar.Colors.TextDim;
  end
  else
  begin
    LBaseColor := LBar.Colors.Text;
  end;

  { 활성 칩 — 워크스페이스 탭과 동일한 둥근 모서리. 상태바는 폼 최하단이므로
    탭이 아래쪽인 형태: 위 모서리는 컨텐츠로 클리핑(Top-8), 아래 모서리만 둥글게. }
  if FActive then
  begin
    { LBar.Colors 는 ThemeChanged 에서 이미 캐스케이드로 해석해 둔 캐시 — TStatusPanel
      은 TCustomControl 이 아니라 ResolvedPartStyle 을 직접 부를 수 없다(protected, 이
      유닛 소속도 아님). Vcl.TabStyleRenderer 와 같은 이유로 소유 컨트롤이 미리 해석해 둔
      값을 읽는다. }
    var LChip := Rect(LRect.Left + MulDiv(2, LPPI, 96), LRect.Top - MulDiv(8, LPPI, 96),
      LRect.Right - MulDiv(2, LPPI, 96), LRect.Bottom - MulDiv(2, LPPI, 96));
    AD2D.FillRoundRect(LChip, MulDiv(8, LPPI, 96), LBar.Colors.ChipBg);
    AD2D.DrawRoundRectOutline(LChip, MulDiv(8, LPPI, 96), LBar.Colors.ChipBorder, 0.5, 2);
  end
  else
  if FTab then
  begin
    { 비활성 탭 — 클릭 가능한 탭임을 옅은 배경(tab.inactive)으로 표시(활성 시 'bg' 보다 옅음). }
    var LChip := Rect(LRect.Left + MulDiv(2, LPPI, 96), LRect.Top - MulDiv(8, LPPI, 96),
      LRect.Right - MulDiv(2, LPPI, 96), LRect.Bottom - MulDiv(2, LPPI, 96));

    { 주의: <b>호버·눌림을 그린다.</b> 상태(bisHot/bisPressed)는 베이스 바가 이미 추적하고
      있었는데 여기서 <b>읽지 않아</b>, 누를 수 있는 칩이 아무 반응도 하지 않았다 —
      사용자에게는 "죽은 버튼" 으로 보인다(미리보기 상태표시줄의 −/+).
      주의: 칩 자체는 이미 그리고 있었으므로 새로 만들 것은 <b>색 선택</b>뿐이다. }
    var LChipBg := LBar.Colors.TabChipBg;
    if bisPressed in State then
    begin
      LChipBg := LBar.Colors.ChipBg;
    end
    else
    if bisHot in State then
    begin
      LChipBg := LBar.Colors.TabChipHot;
    end;

    AD2D.FillRoundRect(LChip, MulDiv(8, LPPI, 96), LChipBg);

    { 눌린 동안에는 테두리도 준다 — 색만 바꾸면 옅은 테마에서 차이가 보이지 않는다. }
    if bisPressed in State then
    begin
      AD2D.DrawRoundRectOutline(LChip, MulDiv(8, LPPI, 96),
        LBar.Colors.ChipBorder, 0.5, 2);
    end;
  end;

  { 누를 수 있는 칸 — 마우스 아래에서만 바탕이 생긴다 }
  if not FActive and not FTab and HasClickHandler and ([bisHot, bisPressed] * State <> []) then
  begin
    var LInset := MulDiv(3, LPPI, 96);
    AD2D.FillRoundRect(Rect(LRect.Left + MulDiv(1, LPPI, 96), LRect.Top + LInset, LRect.Right - MulDiv(1, LPPI, 96),
      LRect.Bottom - LInset), MulDiv(4, LPPI, 96),
      if bisPressed in State then LBar.Colors.ChipBorder else LBar.Colors.TabChipHot);
  end;

  { 펼침 표시는 오른쪽 끝 — 글자와 아이콘은 그 앞까지 }
  if FDropDown then
  begin
    var LChevron := MulDiv(CHEVRON_SIZE, LPPI, 96);
    var LChevronX := LRect.Right - LTextPad - LChevron;
    var LChevronY := LRect.Top + (LRect.Height - LChevron) div 2 + MulDiv(ICON_VALIGN_NUDGE, LPPI, 96);
    DrawSegmentContent(AD2D, Rect(LChevronX, LChevronY, LChevronX + LChevron, LChevronY + LChevron),
      '', 'chevron-down', bdIcon, CHEVRON_SIZE, LBar.Colors.TextDim, LPPI, taLeftJustify);
    LRect.Right := LChevronX;
  end;

  LTextColor := LBaseColor;

  if FFontColor <> clNone then
  begin
    LTextColor := FFontColor;
  end;

  if (FHotFontColor <> clNone) and (bisHot in State) then
  begin
    LTextColor := FHotFontColor;
  end;

  var LIconColor := if FIconColor <> clNone then FIconColor else LBaseColor;

  { 아이콘 + 텍스트 배치. ContentOffsetY 로 수직 이동. }
  LTextW := 0;

  if LText <> '' then
  begin
    LTextW := AD2D.TextWidth(LText);
  end;

  LIconW := 0;

  var LListIcon := ListIcon;
  var LHasIcon := (IconName <> '') or (LListIcon <> nil);
  if LHasIcon then
  begin
    LIconW := LIconSize + LIconGap;   { 아이콘 슬롯 = 아이콘 + 간격 }
  end;

  { 아이콘 수직 중앙 + 텍스트 광학 중심 보정(NUDGE). 텍스트는 line-box 중앙정렬이라
    글리프가 약간 위로 보여 아이콘이 상대적으로 높아 보임 → 1px 내려 맞춘다. }
  LIconY := LRect.Top + (LRect.Height - LIconSize) div 2 + FContentOffsetY +
    MulDiv(ICON_VALIGN_NUDGE, LPPI, 96);

  { 우측 정렬 — 텍스트를 전체 폭에서 우측 정렬(측정 오차에 무관·잘림 없음),
    아이콘은 텍스트 왼쪽에 배치. }
  if FAlignment = taRightJustify then
  begin
    if LText <> '' then
    begin
      // APadding=0 — 이미 LTextPad 로 좌우 여백을 확보했으므로 DrawTextRect 내부 패딩(기본 4)을
      // 이중 적용하지 않는다(좁은 패널에서 라벨 잘림 방지).
      AD2D.DrawTextRect(Rect(LRect.Left + LTextPad, LRect.Top + FContentOffsetY,
        LRect.Right - LTextPad, LRect.Bottom + FContentOffsetY),
        LText, taRightJustify, LTextColor, 1.0, 0);
    end;

    if LHasIcon then
    begin
      var LIconX := LRect.Right - LTextPad - LTextW - LIconW;

      if LIconX < LRect.Left + LTextPad then
      begin
        LIconX := LRect.Left + LTextPad;
      end;

      DrawSegmentContent(AD2D, Rect(LIconX, LIconY, LIconX + LIconSize, LIconY + LIconSize),
        '', IconName, bdIcon, ICON_SIZE, LIconColor, LPPI, taLeftJustify, True, LListIcon);
    end;

    Exit;
  end;

  { 좌/중앙 — 아이콘+텍스트 묶음 시작점 계산 후 좌측 기준 렌더. }
  if FAlignment = taCenter then
  begin
    LStart := LRect.Left + (LRect.Width - LIconW - LTextW) div 2;
  end
  else
  begin
    LStart := LRect.Left + LTextPad;
  end;

  if LStart < LRect.Left + LTextPad then
  begin
    LStart := LRect.Left + LTextPad;
  end;

  if LHasIcon then
  begin
    DrawSegmentContent(AD2D, Rect(LStart, LIconY, LStart + LIconSize, LIconY + LIconSize),
      '', IconName, bdIcon, ICON_SIZE, LIconColor, LPPI, taLeftJustify, True, LListIcon);
    Inc(LStart, LIconSize + LIconGap);
  end;

  if LText <> '' then
  begin
    // 우변을 여유있게(패널 우측까지) + APadding=0 — 중앙 정렬된 짧은 라벨이 내부 패딩으로
    // 잘리지 않도록 한다. LStart 가 이미 중앙/좌측 여백을 반영한다.
    AD2D.DrawTextRect(Rect(LStart, LRect.Top + FContentOffsetY,
      LRect.Right, LRect.Bottom + FContentOffsetY),
      LText, taLeftJustify, LTextColor, 1.0, 0);
  end;
end;
{$ENDREGION}

{$REGION 'TStatusPanels'}
constructor TStatusPanels.Create(AOwner: TCustomStatusBar);
begin
  inherited Create(AOwner, TStatusPanel);
end;

function TStatusPanels.Add(const AName: string): TStatusPanel;
begin
  Result := TStatusPanel(inherited Add);
  Result.Name := AName;
end;

function TStatusPanels.Find(const AName: string): TStatusPanel;
begin
  Result := TStatusPanel(inherited Find(AName));
end;

function TStatusPanels.GetItem(AIndex: Integer): TStatusPanel;
begin
  Result := TStatusPanel(inherited Items[AIndex]);
end;
{$ENDREGION}

{$REGION 'TStatusBar'}
const
  // 화면에 올리기를 기다리는 로그의 상한 — 메시지 이력의 기본 길이와 같다.
  LOG_PENDING_MAX = 100;

function TCustomStatusBar.ColorGoesOverStyle: Boolean;
begin
  Result := True;
end;

procedure TCustomStatusBar.HandleLogEntry(const AEntry: TLogEntry);
begin
  if not (AEntry.Level in FLogFollowLevels) then
  begin
    Exit;
  end;

  { 상태바가 스스로 쓴 로그(LogMessages)를 되받지 않는다 — 되받으면 무한 반향이 된다. }
  if SameText(AEntry.Tag, 'Status') then
  begin
    Exit;
  end;

  { 주의: 어느 스레드에서든 들어온다. VCL 접근은 메인 스레드에서만.
    값을 지역으로 복사한 뒤 캡처한다 — 레코드 파라미터를 그대로 캡처하면 호출자가
    스택을 회수한 뒤 읽게 된다. }
  var LText := AEntry.Text;
  var LKind := smkInfo;
  case AEntry.Level of
    llWarning:
      LKind := smkWarning;
    llError, llFatal:
      LKind := smkError;
  end;

  { 주의: <b>건마다 메인 큐에 넣지 않는다.</b> 워커가 로그를 쏟아내면 건수만큼 쌓인 갱신이 메인 스레드를
    붙잡는다. 건은 여기 모아 두고, 갱신은 아직 넣어 둔 것이 없을 때 <b>하나만</b> 넣어 모인 것을 한 번에 올린다.
    주의: 모아 두는 건수에 상한을 둔다 — 메인 스레드가 멈춰 있는 동안에도 끝없이 자라지 않게. 넘치면 오래된
      것부터 버린다(이력도 최근 것만 남기므로 잃는 것이 같다). }
  System.TMonitor.Enter(FLogPendingLock);
  try
    if FLogPending.Count >= LOG_PENDING_MAX then
    begin
      FLogPending.Delete(0);
    end;

    FLogPending.AddObject(LText, TObject(NativeInt(Ord(LKind))));
  finally
    System.TMonitor.Exit(FLogPendingLock);
  end;

  if AtomicExchange(FLogPendingPosted, 1) <> 0 then
  begin
    Exit;
  end;

  { 주의: TThread.Queue 로 넘기고 그 안에서 <b>FLogFollow 를 다시 확인</b>하는 것으로는 막지
    못한다 — 상태바가 사라졌으면 <b>그 필드를 읽는 것 자체가 해제된 객체 접근</b>이다.
    표식은 참조 카운트로 살아 있으므로 안전하게 물어볼 수 있다. }
  TAsync.PostAlive(FAlive,
    procedure
    begin
      // 표시부터 내린다 — 이 뒤에 들어온 건은 새 갱신을 넣는다.
      AtomicExchange(FLogPendingPosted, 0);

      var LBatch := TStringList.Create;
      try
        System.TMonitor.Enter(FLogPendingLock);
        try
          LBatch.Assign(FLogPending);
          FLogPending.Clear;
        finally
          System.TMonitor.Exit(FLogPendingLock);
        end;

        if FLogFollow then
        begin
          for var I := 0 to LBatch.Count - 1 do
          begin
            ShowMessage(LBatch[I], TStatusMessageKind(NativeInt(LBatch.Objects[I])));
          end;
        end;
      finally
        LBatch.Free;
      end;
    end);
end;

procedure TCustomStatusBar.SetLogFollow(AValue: Boolean);
begin
  if FLogFollow = AValue then
  begin
    Exit;
  end;

  FLogFollow := AValue;

  { 주의: 디자인 타임에는 값만 둔다 — 폼 디자이너 안에서 구독하면 IDE·확장의 로그가 상태 표시줄에 흐른다(TLogViewer 와
    같다). 실행할 때 DFM 을 읽으며 다시 이 세터를 지나 구독한다. }
  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  if FLogFollow then
  begin
    TLog.Instance.Subscribe(HandleLogEntry);
  end
  else
  begin
    TLog.Instance.Unsubscribe(HandleLogEntry);
  end;
end;

constructor TCustomStatusBar.Create(AOwner: TComponent);
begin
  FAlive := TAsync.NewAliveToken;
  FLogPendingLock := TObject.Create;
  FLogPending := TStringList.Create;
  inherited Create(AOwner);
  KeepsPlace := True;

  Height := 32;
  Align := alBottom;
  FSizeGrip := True;

  FMessageHistory := TList<TStatusMessage>.Create;
  FMessageHistoryMax := 100;
  FLogMessages := False;
  FLogFollow := False;
  FLogFollowLevels := [llWarning, llError, llFatal];   { Debug 까지 흘리면 상태바가 쉴 새 없이 바뀐다 }

  FAutoHint := True;

  { 주의: <b>디자이너에 <u>떨어뜨릴 때만</u></b> 기본 패널을 만든다. 판별은 「디자인 중이고
    소유 폼이 로드 중이 아니다」 — 폼을 여는 동안에는 자식이 만들어질 때 폼에 csLoading
    이 서 있다. 이 구분이 없으면 <b>패널이 하나도 없던 기존 폼</b>을 열 때마다 패널 둘이
    새로 생겨 저장되고, 앱이 코드로 패널을 만드는 화면은 개수가 두 개씩 늘어난다.
    (빈 컬렉션은 .dfm 에 아예 쓰이지 않으므로 로드가 지워 주지도 못한다.) }
  if (csDesigning in ComponentState) and Assigned(AOwner) and
     not (csLoading in AOwner.ComponentState) then
  begin
    CreateDefaultPanels;
  end;

  ThemeChanged;
end;

procedure TCustomStatusBar.CreateDefaultPanels;
begin
  var LPanels := GetPanels;
  if LPanels.Count > 0 then
  begin
    Exit;
  end;

  { 1번 — 메시지. AutoWidth 가 「나머지를 다 먹는다」이므로 폼 너비에서 다른 패널을
    뺀 만큼 차지한다. 이름 'message' 는 IStatusService 가 찾는 이름이다. }
  { 주의: 글자는 넣지 않는다 — 빈 메시지 패널은 IdleText 를 그려 보이고(DisplayText), 문구를
    넣으면 그 화면 문구가 .dfm 에 실린다. }
  var LMsg := LPanels.Add('message');
  LMsg.Kind := spkMessage;
  LMsg.AutoWidth := True;

  { 2번 — 앱 이름. 디자인 중에는 Application.Title 이 IDE 의 것이므로 비워 두고, 실행할 때
    Loaded 가 비어 있으면 앱 제목으로 채운다. }
  var LApp := LPanels.Add('app');
  LApp.PanelAlign := spaRight;
end;

function TCustomStatusBar.GetIdleText: string;
begin
  Result := FIdleText;
  if Result = '' then
  begin
    Result := SLangDef('statusbar.idle', '준비...');
  end;
end;

function TCustomStatusBar.IsIdleTextStored: Boolean;
begin
  Result := FIdleText <> '';
end;

function TCustomStatusBar.IsFontStored: Boolean;
begin
  if ParentFont then
  begin
    Exit(False);
  end;

  { FontNeedsStoring 와 같은 기준이되 색은 뺀다 — ThemeChanged 가 Colors.Text 로 덮는다. }
  Result := not (SameText(Font.Name, SLang('system.font')) and (Font.Size = 9) and (Font.Style = [])
    and (Font.Charset = DEFAULT_CHARSET) and (Font.Pitch = TFontPitch.fpDefault));
end;

procedure TCustomStatusBar.Loaded;
begin
  inherited;

  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  var LApp := GetPanels.Find('app');
  if (LApp <> nil) and (LApp.Text = '') and (LApp.Control = nil) then
  begin
    LApp.Text := Application.Title;
  end;
end;

{ 롱힌트 길잡이 — Application.OnHint 와 BarLongHintNotify 를 한 번만 잡고, 잡고 있는 상태 표시줄 모두에 나눠 준다.
  주의: 표시줄마다 「앞 처리기를 기억해 두고 내 것을 건다」 사슬로 하지 않는다 — 표시줄은 만들어지고 풀리는 차례가
  뒤섞인다(떠 있는 창마다 표시줄이 있다). 그러면 풀린 표시줄을 가리키는 처리기가 되살아나 AV 가 나거나,
  A→B→A 처럼 서로를 가리키는 고리가 생겨 힌트 하나에 스택이 넘친다. 목록은 차례와 상관이 없다. }
type
  THintRouter = class
  public
    procedure AppHint(ASender: TObject);
  end;

var
  GHintBars: TList<TCustomStatusBar> = nil;
  GHintRouter: THintRouter = nil;
  GOrigAppHint: TNotifyEvent = nil;
  GOrigBarHint: TBarLongHintNotify = nil;
  GBarHook: TBarLongHintNotify = nil;

procedure RouteLongHint(const AText: string);
begin
  if not Assigned(GHintBars) then
  begin
    Exit;
  end;

  for var LBar in GHintBars.ToArray do
  begin
    LBar.ApplyLongHint(AText);
  end;
end;

procedure THintRouter.AppHint(ASender: TObject);
begin
  if Assigned(GOrigAppHint) then
  begin
    GOrigAppHint(ASender);
  end;

  RouteLongHint(LongHintText(Application.Hint));
end;

procedure InstallHintRouter;
begin
  if not Assigned(GHintRouter) then
  begin
    GHintRouter := THintRouter.Create;
  end;

  // 주의: 원래 처리기를 보관하고 건다 — 덮어쓰면 앱이나 다른 컴포넌트가 걸어 둔 힌트 처리가 조용히 끊긴다.
  GOrigAppHint := Application.OnHint;
  Application.OnHint := GHintRouter.AppHint;

  GOrigBarHint := BarLongHintNotify;
  GBarHook :=
    procedure(const AText: string)
    begin
      if Assigned(GOrigBarHint) then
      begin
        GOrigBarHint(AText);
      end;

      RouteLongHint(AText);
    end;
  BarLongHintNotify := GBarHook;
end;

procedure UninstallHintRouter;
begin
  // 되돌린다. 주의: 우리 것이 아직 걸려 있을 때만 — 그 사이 누가 다시 걸었다면 그쪽이 최신이므로 건드리지 않는다.
  if Assigned(GHintRouter) and Assigned(Application) then
  begin
    var LMine: TNotifyEvent := GHintRouter.AppHint;
    var LCur := TMethod(Application.OnHint);
    if (LCur.Code = TMethod(LMine).Code) and (LCur.Data = TMethod(LMine).Data) then
    begin
      Application.OnHint := GOrigAppHint;
    end;
  end;

  if Assigned(GBarHook) and (PPointer(@BarLongHintNotify)^ = PPointer(@GBarHook)^) then
  begin
    BarLongHintNotify := GOrigBarHint;
  end;

  GBarHook := nil;
  GOrigBarHint := nil;
  GOrigAppHint := nil;
end;

procedure TCustomStatusBar.HookHints(AHook: Boolean);
begin
  if AHook = FHintHooked then
  begin
    Exit;
  end;

  if AHook then
  begin
    if not Assigned(GHintBars) then
    begin
      GHintBars := TList<TCustomStatusBar>.Create;
    end;

    if GHintBars.Count = 0 then
    begin
      InstallHintRouter;
    end;

    GHintBars.Add(Self);
  end
  else
  if Assigned(GHintBars) then
  begin
    GHintBars.Remove(Self);
    if GHintBars.Count = 0 then
    begin
      UninstallHintRouter;
    end;
  end;

  FHintHooked := AHook;
end;

procedure TCustomStatusBar.ApplyLongHint(const AText: string);
begin
  if not FAutoHint or (csDestroying in ComponentState) then
  begin
    Exit;
  end;

  { 주의: SimpleText 는 건드리지 않는다 — 앱이 넣은 글이 힌트에 덮여 사라지면 안 된다. }
  if FSimplePanel then
  begin
    if FSimpleHint <> AText then
    begin
      FSimpleHint := AText;
      Invalidate;
    end;

    Exit;
  end;

  var LPanel := GetPanels.Find('message');
  if LPanel = nil then
  begin
    Exit;
  end;

  { 주의: 빈 힌트는 <b>보이던 힌트를 걷으라</b>는 뜻이지 메시지를 지우라는 뜻이 아니다. 메뉴 명령은
    팝업을 숨긴 뒤 실행되고 팝업 창은 <b>그 뒤에</b> 해제되며 빈 힌트를 쏜다 — 그것으로 메시지를
    지우면 명령이 방금 쓴 안내가 대기 문구에 덮여 한 번도 보이지 않는다. 메시지가 힌트를 밀어냈으면(ShowMessage 가 표식을 내린다) 그대로 둔다.
    빈 칸(ClearMessage 뒤)은 대기 문구로 채운다. }
  if (AText = '') and not FHintShowing and (LPanel.Text <> '') then
  begin
    Exit;
  end;

  FHintShowing := AText <> '';

  { 가리키는 것이 없으면 대기 문구로 돌아간다 — 마지막 힌트가 남아 있으면 지금 무엇을
    가리키는지 잘못 알린다. }
  { 주의: 힌트를 쓰는 순간 앞선 <b>메시지의 표식</b>을 걷는다 — 남겨 두면 「✓ 준비...」처럼
    지금 글과 무관한 아이콘·색이 따라다닌다(ClearMessage 의 같은 설명 참조). }
  LPanel.IconName := '';
  LPanel.FontColor := clNone;

  if AText = '' then
  begin
    LPanel.Text := GetIdleText;
  end
  else
  begin
    LPanel.Text := AText;
  end;
end;

procedure TCustomStatusBar.SetAutoHint(AValue: Boolean);
begin
  if FAutoHint = AValue then
  begin
    Exit;
  end;

  FAutoHint := AValue;
  if not (csDesigning in ComponentState) then
  begin
    HookHints(FAutoHint);
  end;
end;

function TCustomStatusBar.RestingText: string;
begin
  Result := '';
  if FShowFieldKeys and not (csDesigning in ComponentState) then
  begin
    var LWindow := WindowControl;
    if Assigned(LWindow) then
    begin
      Result := Vcl.Forms.FieldKeyHintText(LWindow.FocusedControl);
    end;
  end;

  if Result = '' then
  begin
    Result := GetIdleText;
  end;
end;

procedure TCustomStatusBar.SetShowFieldKeys(AValue: Boolean);
begin
  if FShowFieldKeys = AValue then
  begin
    Exit;
  end;

  FShowFieldKeys := AValue;
  Vcl.Forms.RepaintOnFocusMove(Self, AValue);
  Invalidate;
end;

procedure TCustomStatusBar.SetSimplePanel(AValue: Boolean);
begin
  if FSimplePanel = AValue then
  begin
    Exit;
  end;

  FSimplePanel := AValue;
  FSimpleHint := '';
  LayoutPanels;
  Invalidate;
end;

procedure TCustomStatusBar.SetSimpleText(const AValue: string);
begin
  if FSimpleText = AValue then
  begin
    Exit;
  end;

  FSimpleText := AValue;
  if FSimplePanel then
  begin
    Invalidate;
  end;
end;

function TCustomStatusBar.ShownSimpleText: string;
begin
  Result := if FSimpleHint <> '' then FSimpleHint else FSimpleText;
end;

function TCustomStatusBar.SimpleTextRect: TRect;
begin
  Result := Rect(MulDiv(FLeftPadding, CurrentPPI, 96), 1, ClientWidth, ClientHeight);
  if FSizeGrip then
  begin
    Dec(Result.Right, MulDiv(GRIP_W, CurrentPPI, 96));
  end;
end;

procedure TCustomStatusBar.SetIdleText(const AValue: string);
begin
  if FIdleText = AValue then
  begin
    Exit;
  end;

  var LWasIdle := False;
  var LPanel := GetPanels.Find('message');
  if LPanel <> nil then
  begin
    LWasIdle := LPanel.Text = GetIdleText;
  end;

  FIdleText := AValue;

  { 지금 대기 문구를 보이고 있었으면 그 자리에서 바꿔 준다. }
  if LWasIdle and (LPanel <> nil) then
  begin
    LPanel.Text := GetIdleText;
  end;
end;

destructor TCustomStatusBar.Destroy;
begin
  { 주의: 가장 먼저 표식을 내린다 — 워커가 방금 예약한 표시 작업이 이 뒤에 실행되더라도
    PostAlive 가 걸러 준다.
    주의: <c>TThread.RemoveQueuedEvents(nil)</c> 은 <b>아무것도 지우지 않는다</b> — RTL 판정이
    <c>nil</c> 에서 항상 거짓이라 no-op 이다(1인자 판은 조건이 <c>AThread &lt;&gt; nil</c>,
    메서드 판은 <c>(nil, nil)</c> 로 넘어간다. Delphi 13 실측). 게다가 <c>Queue(nil, 익명)</c> 로
    넣은 항목은 지울 열쇠 자체가 없다. 그래서 부르지 않는다 — 실제 보호는 위의 생존 표식이다. }
  FAlive.Alive := False;

  { 주의: 가로챈 힌트를 되돌린다 — 이것이 남아 있으면 상태바가 사라진 뒤 Application 이
    해제된 객체의 메서드를 부른다(AV). }
  HookHints(False);

  { 로그 구독을 끊는다 — 새 항목이 더 들어오지 않게. }
  if FLogFollow then
  begin
    FLogFollow := False;
    TLog.Instance.Unsubscribe(HandleLogEntry);
  end;

  // 파괴 전 블링크 매니저에 등록된 패널을 해제한다 — 안 하면 500ms 블링크 틱이 이미 해제된
  // 패널을 접근해 AV. (inherited 가 FItems→패널을 해제하기 전에 수행)
  // finalization 이후(Vcl.WinForms 가 나중에 폼을 파괴하는 시점)에는 Instance 가 nil 이므로 가드
  if TBlinkManager.Instance <> nil then
  begin
    for var I := 0 to GetPanels.Count - 1 do
    begin
      var LPanel := GetPanels[I] as TStatusPanel;
      if TBlinkManager.Instance.IsRegistered(LPanel) then
      begin
        TBlinkManager.Instance.Unregister(LPanel);
      end;
    end;
  end;

  // 자동 숨김 타이머는 가장 먼저 멈춘다 — 도는 중에 상태바가 사라지면 콜백이 죽은 객체를 만진다.
  if Assigned(FMessageTimer) then
  begin
    FMessageTimer.Enabled := False;
  end;

  FreeAndNil(FMessageHistory);

  { 로그 구독은 위에서 끊었고(진행 중이던 전달이 끝난 뒤에 돌아온다), 넣어 둔 갱신은 생존 표식이 걸러 낸다. }
  FreeAndNil(FLogPending);
  FreeAndNil(FLogPendingLock);

  inherited;
end;

function TCustomStatusBar.CreateItems: TBarItems;
begin
  Result := TStatusPanels.Create(Self);
end;

function TCustomStatusBar.GetPanels: TStatusPanels;
begin
  // 베이스 FItems 는 CreateItems 가 TStatusPanels 를 생성하므로 안전한 다운캐스트
  Result := TStatusPanels(inherited Items);
end;

procedure TCustomStatusBar.SetPanels(const AValue: TStatusPanels);
begin
  // DFM 스트리밍 시 IDE가 세터를 통해 컬렉션을 복사합니다
  GetPanels.Assign(AValue);
end;

function TCustomStatusBar.ItemAutoWidth(const AItem: TBarItem): Boolean;
begin
  Result := (AItem is TStatusPanel) and TStatusPanel(AItem).AutoWidth;
end;

procedure TCustomStatusBar.LayoutPanels;
{ 좌/우 정렬 패널 + AutoWidth 잔여 채움 + 그립 예약을 반영해 각 패널 Bounds 를 계산.
  베이스 DoItemLayout 은 LeftPadding/그립/PanelAlign 을 모르므로 상태바가 자체 수행한다. }
var
  LPanels: TStatusPanels;
  LGripReserve: Integer;
  LAutoIdx: Integer;
  LFixedTotal: Integer;
  LAutoW: Integer;
  LLeftPad: Integer;
  LX: Integer;
  LRightX: Integer;

  { 패널 하나의 폭. 주의: <c>AutoSizeToText</c> 를 켠 패널만 글자를 재고, 나머지는
    <c>Width</c> 를 쓴다 — 상태줄 대부분은 폭이 고정인 짧은 칸이라 글자마다 들썩이면 산만하다.
    주의: 재는 캔버스가 없을 수도 있다(그리기 밖에서 부르는 경로가 여럿이다) — 그때는
    <c>Width</c> 로 물러난다. 다음 그리기에서 제 폭으로 잡힌다. }
  function PanelWidth(APanel: TStatusPanel): Integer;
  begin
    Result := MulDiv(APanel.Width, CurrentPPI, 96);

    if not APanel.AutoSizeToText then
    begin
      Exit;
    end;

    if not Assigned(D2D) then
    begin
      Exit;
    end;

    var LNeeded := APanel.TextWidthNeeded(D2D);
    var LFloor := MulDiv(APanel.MinWidth, CurrentPPI, 96);

    if LNeeded < LFloor then
    begin
      LNeeded := LFloor;
    end;

    Result := LNeeded;
  end;

begin
  LPanels := GetPanels;

  { 칸은 자리가 없다 — 눌림·툴팁이 감춰진 칸을 가리키지 않게 사각을 비운다. }
  if FSimplePanel then
  begin
    for var I := 0 to LPanels.Count - 1 do
    begin
      LPanels[I].Bounds := Rect(0, 0, 0, 0);
      if Assigned(LPanels[I].Control) then
      begin
        LPanels[I].Control.Visible := False;
      end;
    end;

    Exit;
  end;

  LLeftPad := MulDiv(FLeftPadding, CurrentPPI, 96);

  LGripReserve := 0;

  if FSizeGrip then
  begin
    LGripReserve := MulDiv(GRIP_W, CurrentPPI, 96);
  end;

  { AutoWidth 패널 검색 + 고정 너비 합산(DPI 스케일) }
  LAutoIdx := -1;
  LFixedTotal := 0;

  for var I := 0 to LPanels.Count - 1 do
  begin
    { 주의: 감춘 패널(Visible=False)은 자리를 차지하지 않는다 — 배치·그리기가 둘 다 이것을 봐야
      <c>SetPanelVisible(False)</c> 뒤에 칸이 남지 않는다. }
    if not LPanels[I].Visible then
    begin
      Continue;
    end;

    if LPanels[I].AutoWidth then
    begin
      LAutoIdx := I;
    end
    else
    begin
      Inc(LFixedTotal, PanelWidth(LPanels[I]));
    end;
  end;

  LAutoW := ClientWidth - LFixedTotal - LLeftPad - LGripReserve;

  { AutoWidth 패널의 MinWidth 를 바닥값으로 — 좁은 창에서 연결정보가 잘리지 않게 }
  if (LAutoIdx >= 0) and (LAutoW < MulDiv(LPanels[LAutoIdx].MinWidth, CurrentPPI, 96)) then
  begin
    LAutoW := MulDiv(LPanels[LAutoIdx].MinWidth, CurrentPPI, 96);
  end
  else
  if LAutoW < MulDiv(40, CurrentPPI, 96) then
  begin
    LAutoW := MulDiv(40, CurrentPPI, 96);
  end;

  { Left-aligned panels — LeftPadding 부터 }
  LX := LLeftPad;

  for var I := 0 to LPanels.Count - 1 do
  begin
    var LPanel := LPanels[I];

    if not LPanel.Visible then
    begin
      { 자리가 없다 — 옛 사각이 남아 눌림·UIA 가 엉뚱한 곳을 가리키지 않게 비운다. }
      LPanel.Bounds := Rect(0, 0, 0, 0);

      Continue;
    end;

    if LPanel.PanelAlign <> spaLeft then
    begin
      Continue;
    end;

    var LW: Integer;

    if I = LAutoIdx then
    begin
      LW := LAutoW;
    end
    else
    begin
      LW := PanelWidth(LPanel);
    end;

    LPanel.Bounds := Rect(LX, 1, LX + LW, ClientHeight);
    LX := LX + LW;
  end;

  { Right-aligned panels — 그립 폭만큼 안쪽에서 시작 }
  LRightX := ClientWidth - LGripReserve;

  for var I := LPanels.Count - 1 downto 0 do
  begin
    var LPanel := LPanels[I];

    if not LPanel.Visible then
    begin
      LPanel.Bounds := Rect(0, 0, 0, 0);

      Continue;
    end;

    if LPanel.PanelAlign <> spaRight then
    begin
      Continue;
    end;

    var LW: Integer;

    if I = LAutoIdx then
    begin
      LW := LAutoW;
    end
    else
    begin
      LW := PanelWidth(LPanel);
    end;

    Dec(LRightX, LW);
    LPanel.Bounds := Rect(LRightX, 1, LRightX + LW, ClientHeight);
  end;

  LayoutPanelControls;
end;

/// <summary>
///   <c>Control</c> 이 지정된 패널의 자식 컨트롤을 패널 영역에 배치한다.
///   주의: 패널 사각이 정해진 <b>뒤에</b> 불러야 한다 — 그래서 LayoutPanels 끝에 있다.
/// </summary>
procedure TCustomStatusBar.LayoutPanelControls;
begin
  var LPanels := GetPanels;
  var LPad := MulDiv(4, CurrentPPI, 96);

  for var I := 0 to LPanels.Count - 1 do
  begin
    var LPanel := LPanels[I];
    if not Assigned(LPanel.Control) then
    begin
      Continue;
    end;

    { 주의: 감춘 패널의 사각은 비어 있다 — 여기에 맞추면 폭이 음수가 되고, 컨트롤은 그것을 0 으로 고쳐 두므로 그릴 때마다
      크기가 바뀐 것이 되어 다시 그리기가 끝나지 않는다. }
    if not LPanel.Visible then
    begin
      LPanel.Control.Visible := False;
      Continue;
    end;

    var LRect := LPanel.Bounds;
    var LHeight := LPanel.Control.Height;

    // 컨트롤이 패널보다 크면 패널 높이에 맞춘다(넘치면 상태바 밖으로 삐져나온다).
    if LHeight > LRect.Height - LPad then
    begin
      LHeight := LRect.Height - LPad;
    end;

    if LHeight < 1 then
    begin
      LHeight := 1;
    end;

    LPanel.Control.SetBounds(LRect.Left + LPad, LRect.Top + (LRect.Height - LHeight) div 2,
      if LRect.Width > LPad * 2 then LRect.Width - LPad * 2 else 0, LHeight);
    LPanel.Control.Visible := True;
  end;
end;


procedure TCustomStatusBar.CreateWnd;
begin
  inherited;

  { 주의: 디자이너에서는 걸지 않는다 — IDE 의 힌트가 디자인 중인 폼의 상태바에 흘러든다.
    HookHints 는 두 번 불려도 안전하므로 핸들이 다시 만들어져도 문제없다. }
  if not (csDesigning in ComponentState) then
  begin
    HookHints(FAutoHint);
  end;

  RefreshKeyboardTimer;
end;

procedure TCustomStatusBar.DestroyWnd;
begin
  if HandleAllocated then
  begin
    KillTimer(Handle, TIMER_KEYBOARD);
  end;

  inherited;
end;

procedure TCustomStatusBar.SetColors(const AValue: TStatusBarColors);
begin
  FColors := AValue;
  Invalidate;
end;

procedure TCustomStatusBar.ApplyLanguage;
begin
  inherited;
  // 표준 베이스는 앱 패널 텍스트를 알지 못한다 — 하위 클래스가 override 하여 자체 패널을 지역화한다.
  Invalidate;
end;

procedure TCustomStatusBar.ColorApplied;
begin
  inherited;
  ThemeChanged;
end;

procedure TCustomStatusBar.StyleTextChanged;
begin
  inherited;
  if ComponentState * [csLoading, csDestroying] = [] then
  begin
    ThemeChanged;
  end;
end;

{ 앱이 Font.Color 를 바꿨을 때도 부른다. 글꼴에는 보이는 색을 되돌려 넣는다 — 라벨 크기 재기와 앱의 그리기가 읽는다 }
procedure TCustomStatusBar.UpdateTextColor;
begin
  if not ChosenTextColor(ssNormal, FColors.Text, 'bar') then
  begin
    ResolveStyleColor(ResolvedPartStyle('bar', ssNormal).Fg, Theme('statusbar.fg'), FColors.Text);
  end;

  { 앱이 정한 글자색을 테마의 것으로 덮지 않는다 }
  if not HasFontColor then
  begin
    GiveFontColor(FColors.Text);
  end;
end;

procedure TCustomStatusBar.FontApplied;
begin
  inherited;

  { 처음 색을 정한 뒤부터 }
  if FColorsKnown and not (csDestroying in ComponentState) then
  begin
    UpdateTextColor;
  end;
end;

procedure TCustomStatusBar.ThemeChanged;
begin
  { 상태바는 폼 최하단 고정 밴드 — 3~4파에서 세운 ::bar 부분(탭바/도구영역 배경)과
    같은 개념이라 재사용. 3파 Vcl.Grid.InitThemeColors 와 같은 관용구(폴백에 기존
    Theme 값을 그대로 남겨 회귀 0). }
  var LBar := ResolvedPartStyle('bar', ssNormal);
  ResolveStyleColor(LBar.Bg, Theme('statusbar.bg'), FColors.Background);
  { 앱이 정한 Color — ::bar 에 바탕을 준 CSS 보다 먼저다 }
  var LChosen: TColor;
  var LOwn := ResolvedStyle(ssNormal);
  if LOwn.BgOverChosen then
  begin
    { 상태바 자신의 Style 이 정한 바탕 }
    ResolveStyleColor(LOwn.Bg, Theme('statusbar.bg'), FColors.Background);
  end
  else
  if ChosenBackground(ssNormal, LChosen) and ChosenBackground(ssNormal, LChosen, 'bar') then
  begin
    FColors.Background := LChosen;
  end
  else
  if LOwn.BgAuthored and not LBar.BgAuthored then
  begin
    { 앱의 CSS 가 StatusBar 에만 바탕을 주었다 }
    ResolveStyleColor(LOwn.Bg, Theme('statusbar.bg'), FColors.Background);
  end;
  ResolveStyleColor(LBar.BorderColor, Theme('statusbar.border'), FColors.Border);
  ResolveStyleColor(ResolvedPartStyle('accessory', ssNormal).Fg, Theme('statusbar.fg.dim'), FColors.TextDim);
  ResolveStyleColor(ResolvedPartStyle('separator', ssNormal).BorderColor, Theme('statusbar.border'), FColors.Separator);
  ResolveStyleColor(ResolvedPartStyle('chip', ssSelected).Bg, Theme('bg'), FColors.ChipBg);
  ResolveStyleColor(ResolvedPartStyle('chip', ssSelected).BorderColor, Theme('border'), FColors.ChipBorder);
  ResolveStyleColor(ResolvedPartStyle('chip', ssNormal).Bg, Theme('tab.inactive'), FColors.TabChipBg);
  { 호버 — 활성 칩(ssHot)의 배경을 쓴다. 없으면 눌림 칩 색으로 떨어진다. }
  ResolveStyleColor(ResolvedPartStyle('chip', ssHover).Bg, Theme('tab.hover'), FColors.TabChipHot);
  UpdateTextColor;
  FColorsKnown := True;

  { 주의: spkZoom 이 담는 판은 <c>UseThemeColor</c> 를 꺼 두었으므로 테마를 스스로 따라가지
    못한다 — 여기서 손수 맞추지 않으면 다크↔라이트를 전환한 뒤에도 옛 배경이 남는다. }
  for var I := 0 to Panels.Count - 1 do
  begin
    Panels[I].SyncZoomHostColor;
  end;

  inherited;
end;

procedure TCustomStatusBar.DispatchClick(const AItem: TBarItem);
begin
  var LPanel := AItem as TStatusPanel;

  // OnClick 이 패널을 제거/해제할 수 있으므로 이후 쓸 Index 를 미리 캡처한다(UAF 방지)
  var LIndex := LPanel.Index;
  var LIsMessage := LPanel.Kind = spkMessage;

  { 주의: 처리기가 패널을 지울 수 있으므로 토글할 키를 먼저 꺼내 둔다. }
  var LToggleKey := LPanel.FToggleKey;
  var LToggleExtended := LPanel.FToggleKeyExtended;
  LPanel.InvokeClick;

  if LToggleKey <> 0 then
  begin
    if LToggleExtended then
    begin
      keybd_event(LToggleKey, 0, KEYEVENTF_EXTENDEDKEY, 0);
      keybd_event(LToggleKey, 0, KEYEVENTF_EXTENDEDKEY or KEYEVENTF_KEYUP, 0);
    end
    else
    begin
      keybd_event(LToggleKey, 0, 0, 0);
      keybd_event(LToggleKey, 0, KEYEVENTF_KEYUP, 0);
    end;
  end;

  // 메시지 패널 클릭 = "무슨 메시지가 있었나 보여 줘" — 로그 뷰어를 여는 자리.
  if LIsMessage then
  begin
    DoMessageClick;
  end;

  if Assigned(FOnPanelClick) then
  begin
    FOnPanelClick(Self, LIndex);
  end;
end;

procedure TCustomStatusBar.MouseDown(Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
begin
  { 사이즈 그립 → 부모 폼 리사이즈. 베이스 MouseDown 의 press 처리보다 우선 가로챈다. }
  if (Button = mbLeft) and IsInGripArea(X, Y) then
  begin
    var LForm := GetParentForm(Self);

    if (LForm <> nil) and (LForm.WindowState = wsNormal) then
    begin
      ReleaseCapture;
      SendMessage(LForm.Handle, WM_SYSCOMMAND, SC_SIZE or 8{WMSZ_BOTTOMRIGHT}, 0);
      Exit;
    end;
  end;

  { 베이스: 좌클릭 시 press 상태 갱신 → MouseUp 에서 DispatchClick(OnClick + OnPanelClick) }
  inherited;

  { 우클릭 — 패널 OnRightClick (베이스는 좌클릭만 처리하므로 여기서 보강) }
  if Button = mbRight then
  begin
    var LItem := FindItemAt(X, Y);

    if LItem is TStatusPanel then
    begin
      var LEvent := TStatusPanel(LItem).OnRightClick;
      if Assigned(LEvent) then
      begin
        LEvent(LItem);
      end;
    end;
  end;
end;

procedure TCustomStatusBar.DblClick;
begin
  inherited;

  var LPt := DblClickPos;
  var LItem := FindItemAt(LPt.X, LPt.Y);

  if LItem is TStatusPanel then
  begin
    var LPanel := TStatusPanel(LItem);
    var LIndex := LPanel.Index;
    var LEvent := LPanel.OnDblClick;

    if Assigned(LEvent) then
    begin
      LEvent(LPanel);
    end;

    if Assigned(FOnPanelDblClick) then
    begin
      FOnPanelDblClick(Self, LIndex);
    end;
  end;
end;

procedure TCustomStatusBar.DoPaintD2D(ACanvas: TD2DCanvas);
var
  LPanels: TStatusPanels;
begin
  { 런타임에 프리셋/스타일시트를 다시 불러오면(LoadFromText·ApplyPreset) 앱 시트 세대가
    올라간다. FColors 는 지금까지 Create/ThemeChanged 에서만 다시 채워져, 테마(다크/라이트)
    전환에는 반응해도 시트 재로드에는 반응하지 않았다 — Vcl.Grid.InitThemeColors 와 같은
    구멍. StyleCacheStampChanged 는 ResolvedStyle 캐시가 이미 매번 비교하는 판정(테마
    세대·시트 세대·폼 스코프·StyleClass)을 그대로 재사용하므로 새 비교 로직을 만들지 않는다. }
  if StyleCacheStampChanged then
  begin
    ThemeChanged;
  end;


  { 상태바 배경 + 상단 보더 (베이스 'tab.bar' Paint 는 호출하지 않는다) }
  D2D.FillRect(ClientRect, FColors.Background);
  D2D.DrawHLine(0, ClientWidth, 0, FColors.Border);

  { 레이아웃 — LeftPadding/그립/AutoWidth/PanelAlign 반영해 각 패널 Bounds 계산 }
  LayoutPanels;

  LPanels := GetPanels;

  if FSimplePanel then
  begin
    D2D.DrawTextRect(SimpleTextRect, ShownSimpleText, taLeftJustify, FColors.Text);
  end;

  { 보이는 마지막 패널 }
  var LastVisiblePanel := -1;
  for var I := 0 to LPanels.Count - 1 do
    if LPanels[I].Visible then
      LastVisiblePanel := I;

  { Left-aligned panels + 구분선 }
  for var I := 0 to LPanels.Count - 1 do
  begin
    var LPanel := LPanels[I];

    if FSimplePanel or not LPanel.Visible or (LPanel.PanelAlign <> spaLeft) then
    begin
      Continue;
    end;

    LPanel.PaintTo(D2D);

    { 구분선 — 패널 우측 경계. 마지막 패널의 오른쪽에는 그리지 않는다(뒤에 이어지는 것이 없다). }
    if LPanel.DrawsSeparator and (LPanel.Bounds.Right < ClientWidth) and (I < LastVisiblePanel) then
    begin
      D2D.DrawVLine(LPanel.Bounds.Right, MulDiv(4, CurrentPPI, 96), ClientHeight - MulDiv(4, CurrentPPI, 96), FColors.Separator, 0.5);
    end;
  end;

  { Right-aligned panels + 구분선 }
  for var I := LPanels.Count - 1 downto 0 do
  begin
    var LPanel := LPanels[I];

    if FSimplePanel or not LPanel.Visible or (LPanel.PanelAlign <> spaRight) then
    begin
      Continue;
    end;

    LPanel.PaintTo(D2D);

    { 구분선 — 패널 좌측 경계 }
    if LPanel.DrawsSeparator and (LPanel.Bounds.Left > 0) then
    begin
      D2D.DrawVLine(LPanel.Bounds.Left, MulDiv(4, CurrentPPI, 96), ClientHeight - MulDiv(4, CurrentPPI, 96), FColors.Separator, 0.5);
    end;
  end;

  { 사이즈 그립 — 오른쪽 하단 삼각형 점 패턴 }
  if FSizeGrip then
  begin
    var LGripColor := FColors.TextDim;
    var LR := ClientWidth - MulDiv(2, CurrentPPI, 96);
    var LB := ClientHeight - MulDiv(2, CurrentPPI, 96);
    var LD := MulDiv(4, CurrentPPI, 96); { 점 간격 }
    var LDot := MulDiv(1, CurrentPPI, 96);

    if LDot < 1 then
    begin
      LDot := 1;
    end;

    { 3행: 1점, 2점, 3점 (오른쪽 하단에서 좌상으로) }
    for var Row := 0 to 2 do
    begin
      for var Col := 0 to Row do
      begin
        var LDotX := LR - (Row - Col) * LD;
        var LDotY := LB - Col * LD;
        D2D.FillRect(Rect(LDotX - LDot, LDotY - LDot, LDotX + LDot, LDotY + LDot), LGripColor);
      end;
    end;
  end;
end;

function TCustomStatusBar.IsInGripArea(AX, AY: Integer): Boolean;
begin
  var LHit := MulDiv(GRIP_HIT, CurrentPPI, 96);
  Result := FSizeGrip and (AX >= ClientWidth - LHit) and (AY >= ClientHeight - LHit);
end;

procedure TCustomStatusBar.WMSetCursor(var AMsg: TWMSetCursor);
begin
  if FSizeGrip then
  begin
    var LPt := ScreenToClient(Mouse.CursorPos);

    if IsInGripArea(LPt.X, LPt.Y) then
    begin
      Winapi.Windows.SetCursor(LoadCursor(0, IDC_SIZENWSE));
      AMsg.Result := 1;
      Exit;
    end;
  end;

  inherited;
end;

procedure TCustomStatusBar.CMHintShow(var AMsg: TCMHintShow);
begin
  var LItem := FindItemAt(AMsg.HintInfo.CursorPos.X, AMsg.HintInfo.CursorPos.Y);

  var LHint := '';
  if Assigned(LItem) then
  begin
    { 주의: '짧은|긴' 가운데 <b>짧은 쪽</b>이 툴팁이다 — 긴 쪽은 메시지 칸에 가는 글이다(AutoHint). }
    LHint := GetShortHint(LItem.Hint);
  end;

  if LHint = '' then
  begin
    inherited;

    Exit;
  end;

  AnswerPartHint(AMsg, LHint, LItem.Bounds);
end;

procedure TCustomStatusBar.DoMessageClick;
begin
  if Assigned(FOnMessageClick) then
  begin
    FOnMessageClick(Self);
  end;
end;

procedure TCustomStatusBar.SetLeftPadding(AValue: Integer);
begin
  if FLeftPadding <> AValue then
  begin
    FLeftPadding := AValue;
    Invalidate;
  end;
end;

procedure TCustomStatusBar.SetSizeGrip(AValue: Boolean);
begin
  if FSizeGrip <> AValue then
  begin
    FSizeGrip := AValue;
    Invalidate;
  end;
end;

procedure TCustomStatusBar.SetKeyboardState(AValue: Boolean);
begin
  if FKeyboardState = AValue then
  begin
    Exit;
  end;

  FKeyboardState := AValue;

  if AValue then
  begin
    var LCaps := GetPanels.Add('caps');
    LCaps.PanelAlign := spaRight;
    LCaps.Kind := spkCapsLock;

    var LNum := GetPanels.Add('num');
    LNum.PanelAlign := spaRight;
    LNum.Kind := spkNumLock;

    var LScrl := GetPanels.Add('scrl');
    LScrl.PanelAlign := spaRight;
    LScrl.Kind := spkScrollLock;

    var LIns := GetPanels.Add('ins');
    LIns.PanelAlign := spaRight;
    LIns.Kind := spkInsert;
  end
  else
  begin
    RemovePanel('caps');
    RemovePanel('num');
    RemovePanel('scrl');
    RemovePanel('ins');
  end;

  RefreshKeyboardTimer;
  LayoutPanels;
  Invalidate;
end;

{ 키보드 상태 종류(Kind)로 지정된 패널들을 훑어 상태를 갱신한다.
  이름이 아닌 Kind 로 판별하므로 소비자가 임의 이름으로 추가한 패널도 자동 처리된다. }
procedure TCustomStatusBar.UpdateKeyboardState;
begin
  var LPanels := GetPanels;
  for var I := 0 to LPanels.Count - 1 do
  begin
    var LPanel := LPanels[I];
    case LPanel.Kind of
      spkCapsLock:
      begin
        LPanel.Dimmed := GetKeyState(VK_CAPITAL) and 1 = 0;
      end;
      spkNumLock:
      begin
        LPanel.Dimmed := GetKeyState(VK_NUMLOCK) and 1 = 0;
      end;
      spkScrollLock:
      begin
        LPanel.Dimmed := GetKeyState(VK_SCROLL) and 1 = 0;
      end;
      spkInsert:
      begin
        if GetKeyState(VK_INSERT) and 1 <> 0 then
        begin
          LPanel.Text := 'OVR';
        end
        else
        begin
          LPanel.Text := 'INS';
        end;
      end;
    end;
  end;
end;

{ 키보드 상태 종류 패널이 하나라도 있는지 검사. }
function TCustomStatusBar.HasKeyboardPanel: Boolean;
begin
  Result := False;
  var LPanels := GetPanels;
  for var I := 0 to LPanels.Count - 1 do
  begin
    if LPanels[I].Kind in [spkCapsLock, spkNumLock, spkScrollLock, spkInsert] then
    begin
      Result := True;
      Exit;
    end;
  end;
end;

{ 키보드 상태 패널 유무에 따라 갱신 타이머를 켜거나 끈다. }
procedure TCustomStatusBar.RefreshKeyboardTimer;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  if HasKeyboardPanel then
  begin
    SetTimer(Handle, TIMER_KEYBOARD, 500, nil);
    UpdateKeyboardState;
  end
  else
  begin
    KillTimer(Handle, TIMER_KEYBOARD);
  end;
end;

procedure TCustomStatusBar.WMTimer(var AMsg: TWMTimer);
begin
  if AMsg.TimerID = TIMER_KEYBOARD then
  begin
    UpdateKeyboardState;
  end
  else
  begin
    inherited;
  end;
end;

{ ---- IStatusService ---- }

{ 이름으로 패널을 찾거나(없으면) 생성한다 — 범용 SetPanel/SetMessage 의 공통 헬퍼. }
function TCustomStatusBar.EnsurePanel(const AName: string): TStatusPanel;
begin
  Result := GetPanels.Find(AName);
  if Result = nil then
  begin
    Result := GetPanels.Add(AName);
  end;
end;

procedure TCustomStatusBar.SetPanel(const AName, AText: string);
begin
  // 커서 위치·진행 상황처럼 같은 글자를 자주 다시 넣는 호출자가 많다 — 그때마다 다시 그리면
  // 바 전체 페인트(수 ms)를 헛되이 치른다.
  var LPanel := EnsurePanel(AName);
  if LPanel.Text = AText then
  begin
    Exit;
  end;

  LPanel.Text := AText;
  Invalidate;
end;

procedure TCustomStatusBar.SetPanelColor(const AName: string; AColor: TColor);
begin
  var LPanel := GetPanels.Find(AName);
  if LPanel <> nil then
  begin
    LPanel.FontColor := AColor;
    Invalidate;
  end;
end;

procedure TCustomStatusBar.SetPanelVisible(const AName: string; AVisible: Boolean);
begin
  var LPanel := GetPanels.Find(AName);
  if LPanel <> nil then
  begin
    LPanel.Visible := AVisible;
    LayoutPanels;
    Invalidate;
  end;
end;

procedure TCustomStatusBar.RemovePanel(const AName: string);
begin
  var LPanel := GetPanels.Find(AName);
  if LPanel <> nil then
  begin
    StopBlink(AName);
    LPanel.Free;
    LayoutPanels;
    Invalidate;
  end;
end;

procedure TCustomStatusBar.StartBlink(const AName: string; AColor: TColor; const AText: string);
begin
  var LPanel := EnsurePanel(AName);
  if AText <> '' then
  begin
    LPanel.Text := AText;
  end;

  if AColor <> clNone then
  begin
    LPanel.FontColor := AColor;
  end;

  // finalization 이후에는 Instance 가 nil 일 수 있으므로 가드
  if TBlinkManager.Instance <> nil then
  begin
    TBlinkManager.Instance.Register(LPanel);
  end;

  Invalidate;
end;

procedure TCustomStatusBar.StopBlink(const AName: string);
begin
  var LPanel := GetPanels.Find(AName);
  if LPanel = nil then
  begin
    Exit;
  end;

  // finalization 이후에는 Instance 가 nil 일 수 있으므로 가드
  if (TBlinkManager.Instance <> nil) and TBlinkManager.Instance.IsRegistered(LPanel) then
  begin
    TBlinkManager.Instance.Unregister(LPanel);
  end;

  Invalidate;
end;

procedure TCustomStatusBar.SetMessage(const AText: string; AForceFlush: Boolean);
begin
  var LPanel := FindMessagePanel;

  if LPanel = nil then
  begin
    Exit;
  end;

  LPanel.Text := AText;

  if AForceFlush then
  begin
    // 주의: Application.ProcessMessages 를 쓰지 않는다. 재진입으로 예측 불가 버그를 부르는데,
    //   여기서 필요한 것은 "지금 화면에 반영"뿐이다. Repaint 가 그 일을 정확히 한다
    //   (Invalidate + 즉시 WM_PAINT 처리, 다른 메시지는 건드리지 않음).
    Repaint;
  end
  else
  begin
    Invalidate;
  end;
end;

function TCustomStatusBar.FindMessagePanel: TStatusPanel;
begin
  var LPanels := GetPanels;

  // Kind 가 우선이다. 이름 규약('message')은 다국어·리팩터링에 약해 조용히 무동작이 되기 쉽다.
  // 이름 폴백은 호환을 위해 둔다.
  for var I := 0 to LPanels.Count - 1 do
  begin
    if LPanels[I].Kind = spkMessage then
    begin
      Exit(LPanels[I]);
    end;
  end;

  Result := LPanels.Find('message');
end;

function TCustomStatusBar.GetMessageCount: Integer;
begin
  if not Assigned(FMessageHistory) then
  begin
    Exit(0);
  end;

  Result := FMessageHistory.Count;
end;

procedure TCustomStatusBar.SetMessageHistoryMax(AValue: Integer);
begin
  var LValue := AValue;
  if LValue < 1 then
  begin
    LValue := 1;
  end;

  if FMessageHistoryMax = LValue then
  begin
    Exit;
  end;

  FMessageHistoryMax := LValue;

  if Assigned(FMessageHistory) then
  begin
    while FMessageHistory.Count > FMessageHistoryMax do
    begin
      FMessageHistory.Delete(FMessageHistory.Count - 1);
    end;
  end;
end;

function TCustomStatusBar.MessageHistory: TArray<TStatusMessage>;
begin
  if not Assigned(FMessageHistory) then
  begin
    Exit(nil);
  end;

  Result := FMessageHistory.ToArray;
end;

procedure TCustomStatusBar.ClearMessageHistory;
begin
  if Assigned(FMessageHistory) then
  begin
    FMessageHistory.Clear;
  end;
end;

procedure TCustomStatusBar.DoMessageTimer(ASender: TObject);
begin
  FMessageTimer.Enabled := False;
  ClearMessage(False);
end;

/// <summary>메시지 성격에 대응하는 테마 색을 돌려준다. 정보는 기본 글자색을 쓴다.</summary>
function MessageKindColor(AKind: TStatusMessageKind): TColor;
begin
  case AKind of
    smkSuccess:
      Result := Theme('status.success');
    smkWarning:
      Result := Theme('status.warning');
    smkError:
      Result := Theme('status.danger');
  else
    // 정보 메시지는 색을 입히지 않는다 — 매번 강조하면 경고·오류가 묻힌다.
    Result := clNone;
  end;
end;

procedure TCustomStatusBar.ShowMessage(const AText: string; AKind: TStatusMessageKind;
  AAutoHideMs: Integer; ABlink: Boolean);
const
  { 성격별 아이콘 — 전역 SVG 레지스트리 이름. 메뉴/힌트가 쓰는 것과 같은 세트다. }
  MSG_ICONS: array[TStatusMessageKind] of string = (
    'msg-info', 'check', 'msg-warning', 'msg-error');
begin
  { 1) 히스토리 — 패널이 없어도 반드시 남긴다. }
  if Assigned(FMessageHistory) then
  begin
    var LEntry := Default(TStatusMessage);
    LEntry.Time := Now;
    LEntry.Kind := AKind;
    LEntry.Text := AText;

    FMessageHistory.Insert(0, LEntry);   // 최근이 앞

    while FMessageHistory.Count > FMessageHistoryMax do
    begin
      FMessageHistory.Delete(FMessageHistory.Count - 1);
    end;
  end;

  { 2) 공통 로거 연동 — 성격에 맞는 레벨로. }
  if FLogMessages then
  begin
    case AKind of
      smkWarning:
        TLog.Instance.Warn(AText, 'Status');
      smkError:
        TLog.Instance.Error(AText, 'Status');
    else
      TLog.Instance.Info(AText, 'Status');
    end;
  end;

  { 3) 화면 표시. }
  var LPanel := FindMessagePanel;
  if LPanel <> nil then
  begin
    FHintShowing := False;
    LPanel.IconName := MSG_ICONS[AKind];
    LPanel.FontColor := MessageKindColor(AKind);
    LPanel.Text := AText;

    { 주의: <b>깜빡임은 <c>StartBlink</c> 를 거치지 않는다</b> — 그쪽은 <b>이름</b>으로 패널을
      찾고 없으면 <c>EnsurePanel</c> 로 <b>만들어 버린다</b>. 메시지 패널은 이름이 아니라
      <c>Kind = spkMessage</c> 로 찾은 것이라(이름이 'message' 가 아닐 수 있다) 그 길로 가면
      엉뚱한 패널이 하나 더 생긴다. 찾아 둔 패널을 그대로 등록한다.
      주의: <b>다음 메시지에서 반드시 꺼야 한다</b> — 오류 뒤에 온 안내가 깜빡인 채 남으면
      「무엇이 잘못됐다」는 신호가 거짓이 된다. 그래서 끄는 쪽도 여기서 함께 한다. }
    if TBlinkManager.Instance <> nil then
    begin
      if ABlink then
      begin
        TBlinkManager.Instance.Register(LPanel);
      end
      else
      begin
        TBlinkManager.Instance.Unregister(LPanel);
      end;
    end;

    Invalidate;
  end;

  { 4) 자동 숨김. }
  if AAutoHideMs > 0 then
  begin
    if not Assigned(FMessageTimer) then
    begin
      FMessageTimer := TTimer.Create(Self);
      FMessageTimer.OnTimer := DoMessageTimer;
    end;

    FMessageTimer.Enabled := False;   // 재무장 — 연속 메시지가 앞선 타이머를 갱신한다
    FMessageTimer.Interval := AAutoHideMs;
    FMessageTimer.Enabled := True;
  end
  else
  if Assigned(FMessageTimer) then
  begin
    // 유지형 메시지가 오면 이전 자동 숨김을 취소한다 — 안 그러면 남아 있던 타이머가
    // 방금 띄운 메시지를 지운다.
    FMessageTimer.Enabled := False;
  end;
end;

procedure TCustomStatusBar.ClearMessage(AForceFlush: Boolean);
begin
  { 주의: <c>ShowMessage</c> 와 <b>같은 길로</b> 찾는다 — 그쪽은 <c>Kind = spkMessage</c> 로 찾고
    이름은 폴백일 뿐이라, 여기서 이름만 보면 <b>채운 칸과 지우는 칸이 갈린다</b>(이름이
    'message' 가 아닌 메시지 패널을 둔 앱에서 메시지가 영영 안 지워진다). }
  var LPanel := FindMessagePanel;

  if LPanel = nil then
  begin
    Exit;
  end;

  { 주의: <b>아이콘과 색도 함께 지운다.</b> 글자만 지우면 성공 메시지가 사라진 뒤에도
    <b>체크 표시가 남아</b> 대기 문구와 겹쳐 「✓ 준비...」처럼 아무것도 성공하지 않은
    상태에 성공 표식이 붙는다.
    표식은 메시지의 일부이지 패널의 것이 아니다 — 메시지가 가면 함께 가야 한다. }
  LPanel.Text := '';
  LPanel.IconName := '';
  LPanel.FontColor := clNone;

  { 주의: 깜빡임도 함께 멎는다 — 글자가 사라진 자리에서 빈 칸이 깜빡이면 고장으로 읽힌다. }
  if TBlinkManager.Instance <> nil then
  begin
    TBlinkManager.Instance.Unregister(LPanel);
  end;

  Invalidate;

  { 주의: 메시지를 펌프하지 않는다. 이벤트 처리기 안에서 불리면 그 자리에서 클릭·타이머·미뤄 둔 해제가 처리되어
    호출 스택 위의 컨트롤이 해제될 수 있다. 곧바로 다시 그리는 것으로 충분하다(SetMessage 와 같다). }
  if AForceFlush then
  begin
    Repaint;
  end;
end;




{$ENDREGION}

{$REGION 'TStatusBar UIA'}
function TCustomStatusBar.UIARole: TUIARole;
begin
  Result := urStatusBar;
end;

function TCustomStatusBar.UIAName: string;
begin
  Result := Hint;
  if Result = '' then
  begin
    Result := Name;
  end;
end;

function TCustomStatusBar.UIAValue: string;
begin
  // 상태표시줄 자체는 단일 Value 를 갖지 않는다.
  Result := '';
end;

function TCustomStatusBar.UIAPatterns: TUIAPatterns;
begin
  // 패널은 텍스트 표시만 — 상호작용 패턴 없음.
  Result := [];
end;

function TCustomStatusBar.UIAEnabled: Boolean;
begin
  Result := Enabled;
end;

procedure TCustomStatusBar.UIAInvoke;
begin
  // 상태표시줄 루트는 Invoke 대상 아님(no-op).
end;

function TCustomStatusBar.UIAToggleState: TUIAToggle;
begin
  Result := utOff;
end;

procedure TCustomStatusBar.UIAToggle;
begin
  // no-op.
end;

function TCustomStatusBar.UIAReadOnly: Boolean;
begin
  Result := True;
end;

procedure TCustomStatusBar.UIASetValue(const AValue: string);
begin
  // no-op.
end;

function TCustomStatusBar.UIAElements: TUIAElements;
var
  LList: TList<TUIAElement>;
  LPanels: TStatusPanels;
begin
  // 프로바이더가 메인 스레드에서 호출한다(VCL 접근 안전). 각 패널을 urText 항목으로 값복사 스냅샷 반환.
  Result := nil;
  LPanels := GetPanels;

  if FSimplePanel then
  begin
    var LArea := SimpleTextRect;
    var LText := Default(TUIAElement);
    LText.Role := urText;
    LText.Name := ShownSimpleText;
    LText.Bounds := Rect(ClientToScreen(LArea.TopLeft), ClientToScreen(LArea.BottomRight));
    LText.Row := -1;
    LText.Col := -1;
    LText.Enabled := True;
    LText.Level := -1;
    LText.ParentId := -1;
    Exit([LText]);
  end;

  if LPanels.Count = 0 then
  begin
    Exit;
  end;

  // 최신 패널 Bounds 확보(Paint 전 호출 대비) — Bounds 만 재계산하는 부작용 없는 헬퍼.
  LayoutPanels;

  LList := TList<TUIAElement>.Create;
  try
    for var I := 0 to LPanels.Count - 1 do
    begin
      var LPanel := LPanels[I];
      if not LPanel.Visible then
      begin
        Continue;
      end;

      var LTopLeft := ClientToScreen(LPanel.Bounds.TopLeft);
      var LBotRight := ClientToScreen(LPanel.Bounds.BottomRight);

      var LElement := Default(TUIAElement);
      LElement.Id := I;
      LElement.Role := urText;
      LElement.Name := LPanel.Text;
      LElement.Value := '';
      LElement.Bounds := TRect.Create(LTopLeft.X, LTopLeft.Y, LBotRight.X, LBotRight.Y);

      // 클릭에 반응하는 패널은 Invoke 를 광고한다 — 그래야 보조 기술이 "누를 수 있는 것"으로
      // 알리고 실제로 누를 수 있다. 반응이 없는 패널까지 광고하면 죽은 패턴이 된다.
      LElement.Patterns := [];
      if LPanel.HasClickHandler or (LPanel.Kind = spkMessage) or Assigned(FOnPanelClick) then
      begin
        LElement.Patterns := [upInvoke];
      end;

      LElement.Row := -1;
      LElement.Col := -1;
      LElement.Selected := False;
      LElement.Enabled := True;
      LElement.Level := -1;
      LElement.ParentId := -1;

      LList.Add(LElement);
    end;

    Result := LList.ToArray;
  finally
    LList.Free;
  end;
end;

procedure TCustomStatusBar.UIAElementInvoke(const AId: Integer);
begin
  // 마우스 클릭과 <b>같은 경로</b>로 보낸다 — 패널 OnClick·OnPanelClick·OnMessageClick 이
  // 모두 DispatchClick 에서 발생하므로, 따로 부르면 어느 하나가 빠진다.
  var LPanels := GetPanels;
  if FSimplePanel or (AId < 0) or (AId >= LPanels.Count) then
  begin
    Exit;
  end;

  DispatchClick(LPanels[AId]);
end;

procedure TCustomStatusBar.UIAElementSelect(const AId: Integer);
begin
  // 패널은 선택 개념 없음(no-op).
end;

procedure TCustomStatusBar.UIAElementExpand(const AId: Integer; AExpand: Boolean);
begin
  // no-op.
end;

function TCustomStatusBar.UIASelected: Boolean;
begin
  // 상태표시줄 루트는 선택 항목형 컨트롤 아님.
  Result := False;
end;

procedure TCustomStatusBar.UIASelectSelf;
begin
  // no-op.
end;

procedure TCustomStatusBar.UIAElementToggle(const AId: Integer);
begin
  // no-op.
end;

function TCustomStatusBar.UIARange: TUIARange;
begin
  // RangeValue 패턴 미지원 — 기본값 반환.
  Result := Default(TUIARange);
end;

procedure TCustomStatusBar.UIARangeSetValue(const AValue: Double);
begin
  // RangeValue 패턴 미지원 — 무동작.
end;

function TCustomStatusBar.UIAExpanded: Boolean;
begin
  // ExpandCollapse 패턴 미지원.
  Result := False;
end;

procedure TCustomStatusBar.UIAExpandSelf(const AExpand: Boolean);
begin
  // no-op.
end;
{$ENDREGION}

{$REGION 'TStatusPanel (Action)'}
function TStatusPanel.GetAction: TBasicAction;
begin
  Result := ItemGetAction(FActionLink);
end;

procedure TStatusPanel.SetAction(AValue: TBasicAction);
begin
  SetItemAction(FActionLink, Self, AValue, ActionChanged, ActionShownOn);
end;

{ 유휴 갱신이 묻는 자리 — 보이지 않으면 nil }
function TStatusPanel.ActionShownOn: TControl;
begin
  var LBar := GetBar;
  Result := if Assigned(LBar) and not LBar.SimplePanel then LBar else nil;
end;

procedure TStatusPanel.ActionChanged;
begin
  if FActionLink = nil then
  begin
    Exit;
  end;

  { 주의: 액션이 아니라 링크에서 읽는다. 바뀐 값만 옮긴다 — 항목이 따로 정한 캡션이 액션이 꺼질 때 되돌아가지 않게. }
  var LAct := FActionLink;
  if (icCaption in LAct.Changes) and (LAct.Caption <> '') then
  begin
    Text := LAct.Caption;
  end;
end;

procedure TStatusPanel.InvokeClick;
begin
  DispatchItemClick(FActionLink, Self, FOnClick);
end;
{$ENDREGION}

var
  StatusBarResStrings: array[0..1] of TResStringItem;

initialization
  StatusBarResStrings[0].Res := @SStatusBarZoomResetToFormat; StatusBarResStrings[0].Name := 'SStatusBarZoomResetToFormat';
  StatusBarResStrings[1].Res := @SStatusBarZoomResetTo100; StatusBarResStrings[1].Name := 'SStatusBarZoomResetTo100';
  RegisterLangStrings('Vcl.StatusBar', StatusBarResStrings);
  { 폼 파일에서 클래스 이름으로 찾도록(GetClass) 등록한다 - Vcl.Labels 의 주석 참고. }
  RegisterClasses([TStatusBar]);

finalization
  FreeAndNil(GHintBars);
  FreeAndNil(GHintRouter);
  UnregisterLangStrings(StatusBarResStrings);

end.
