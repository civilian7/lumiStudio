/// <summary>
///   알림 영역(트레이) 아이콘 컴포넌트. 창을 트레이로 감추고 되살리는 일까지 맡습니다.
/// </summary>
unit Vcl.TrayIcon;

interface

{$REGION 'uses'}
uses
  System.UITypes,
  System.SysUtils,
  System.Classes,
  System.Generics.Collections,
  System.Types,
  Winapi.Windows,
  Winapi.Messages,
  Winapi.ShellAPI,
  Vcl.WinControls,
  Vcl.WinForms,
  Vcl.ExtCtrls,
  Vcl.Bar,
  Vcl.Direct2D,
  Vcl.Svg,
  Vcl.Themes,
  Vcl.Color;
{$ENDREGION}

type
  /// <summary>풍선 알림에 붙는 아이콘 종류.</summary>
  TBalloonKind = (
    bkNone,
    bkInfo,
    bkWarning,
    bkError
  );

  /// <summary>풍선 알림 클릭·사라짐을 알리는 이벤트.</summary>
  TBalloonEvent = procedure(ASender: TObject; AClicked: Boolean) of object;

  /// <summary>트레이 아이콘이 나타내는 상태.</summary>
  TTrayState = (
    /// <summary>평소.</summary>
    tsNormal,
    /// <summary>쉬는 중·쓸 수 없음.</summary>
    tsInactive,
    /// <summary>일하는 중. <see cref="TTrayIcon.BusyFrames"/> 가 있으면 차례로 바뀐다.</summary>
    tsBusy
  );

  /// <summary>한 장의 그림 — SVG 와 색.</summary>
  /// <remarks>
  ///   주의: <b>그림은 SVG 로 담는다.</b> <c>.ico</c> 를 상태마다 만들면 파일이 늘고
  ///   <b>배율마다 흐려진다</b> — SVG 는 트레이가 요구하는 크기로 <b>그때 렌더</b>하므로
  ///   100%·150%·200% 에서 모두 또렷하다.
  ///   주의: <b>앱마다 다른 그림을 넣을 수 있다</b> — 공용 레지스트리 이름이 아니라 그림
  ///   자체를 담으므로, 알림 영역에서 <b>어느 프로그램인지</b>가 흐려지지 않는다.
  ///   주의: <c>Svg</c> 가 비면 <b>그 상태는 없는 것</b>으로 보고 기본 그림을 쓴다.
  /// </remarks>
  TTrayGlyph = class(TPersistent)
  private
    FColor: TColor;
    FIcon: TSvgIcon;
    FOnChange: TNotifyEvent;
    FSvg: string;
    procedure SetColor(const AValue: TColor);
    procedure SetSvg(const AValue: string);
  protected
    procedure Changed;
  public
    /// <summary>색은 <c>clNone</c>(컴포넌트의 <c>IconColor</c> 를 따름)에서 시작한다.</summary>
    constructor Create;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
    /// <summary>비어 있는가(그릴 것이 없는가).</summary>
    function  IsEmpty: Boolean;
    /// <summary>렌더에 쓸 아이콘. 비어 있으면 <c>nil</c>.</summary>
    function  SvgIcon: TSvgIcon;
    /// <summary><c>Svg</c>·<c>Color</c> 가 바뀌거나 <c>Assign</c> 되면 불린다.</summary>
    /// <remarks>
    ///   주의: 주인(<c>TTrayIcon</c>·<c>TTrayFrame</c>)이 만들 때 자기 처리기를 걸어 둔다 —
    ///   덮어쓰면 그림이 바뀌어도 트레이에 반영되지 않는다.
    /// </remarks>
    property OnChange: TNotifyEvent read FOnChange write FOnChange;
  published
    /// <summary>그림. <b>전체 SVG 문서</b>(<c>&lt;svg&gt;…&lt;/svg&gt;</c>)를 그대로 넣는다.</summary>
    property Svg: string read FSvg write SetSvg;
    /// <summary>채우기 색. <c>clNone</c> 이면 컴포넌트의 <c>IconColor</c> 를 따른다.</summary>
    property Color: TColor read FColor write SetColor default clNone;
  end;

  /// <summary>동작 중 애니메이션의 한 컷.</summary>
  TTrayFrame = class(TCollectionItem)
  private
    FGlyph: TTrayGlyph;
    procedure GlyphChanged(ASender: TObject);
    procedure SetGlyph(const AValue: TTrayGlyph);
  protected
    function  GetDisplayName: string; override;
  public
    constructor Create(ACollection: TCollection); override;
    destructor Destroy; override;
    procedure Assign(ASource: TPersistent); override;
  published
    /// <summary>이 컷의 그림. 대입하면 참조가 아니라 내용을 복사한다(<c>Assign</c>).</summary>
    property Glyph: TTrayGlyph read FGlyph write SetGlyph;
  end;

  /// <summary>동작 중에 차례로 보여 줄 그림들.</summary>
  /// <remarks>
  ///   주의: <b>비워 두어도 된다</b> — 그러면 <see cref="TTrayIcon.BusyIcon"/> 한 장이
  ///   가만히 보인다. 애니메이션이 필요할 때만 채운다.
  ///   주의: <b>한 장만 넣는 것은 뜻이 없다</b> — 그럴 바에는 <c>BusyIcon</c> 을 쓴다.
  /// </remarks>
  TTrayFrames = class(TOwnedCollection)
  private
    function  GetItem(AIndex: Integer): TTrayFrame;
    procedure SetItem(AIndex: Integer; const AValue: TTrayFrame);
  public
    constructor Create(AOwner: TPersistent);
    /// <summary>빈 컷을 끝에 더하고 돌려준다.</summary>
    function Add: TTrayFrame;
    /// <summary>그 자리의 컷. 대입하면 내용을 복사한다(<c>Assign</c>).</summary>
    property Items[AIndex: Integer]: TTrayFrame read GetItem write SetItem; default;
  end;

  /// <summary>알림 팝업을 <b>앱이 직접 그릴</b> 때 받는 이벤트.</summary>
  /// <param name="AD2D">그릴 캔버스. 좌표는 팝업의 클라이언트 기준입니다.</param>
  /// <param name="ARect">그릴 자리(클라이언트 전체).</param>
  /// <remarks>
  ///   주의: <b>걸지 않으면 기본 모양</b>으로 그린다 — 제목 굵게, 본문 여러 줄.
  ///   손볼 것이 없으면 걸 필요가 없다.
  /// </remarks>
  TTrayToastPaintEvent = procedure(ASender: TObject; AD2D: TD2DCanvas;
    const ARect: TRect) of object;

  /// <summary>알림 팝업의 <b>크기를 앱이 정할</b> 때 받는 이벤트.</summary>
  /// <param name="AWidth">기본값이 들어오고, 바꾸면 그 값을 쓴다(96DPI 논리 px).</param>
  /// <param name="AHeight">같다.</param>
  /// <remarks>주의: <b>논리값이다</b> — DPI 는 컴포넌트가 곱한다. 여기서 곱하면 두 번 곱해진다.</remarks>
  TTrayToastMeasureEvent = procedure(ASender: TObject;
    var AWidth, AHeight: Integer) of object;

  /// <summary>
  ///   트레이 아이콘 위에 뜨는 <b>알림 팝업</b>. 포커스를 뺏지 않는다.
  /// </summary>
  /// <remarks>
  ///   주의: <b>직접 만들지 않는다</b> — <see cref="TTrayIcon.ShowToast"/> 가 만든다.
  /// </remarks>
  TTrayToastWindow = class(TCustomWinForm)
  private
    FD2D: TD2DCanvas;
    FOwnerIcon: TObject;
    FTitle: string;
    FText: string;
    /// <summary>창 영역을 둥근 사각으로 잘라 모서리 밖이 남지 않게 한다.</summary>
    procedure ApplyRoundRegion;
  protected
    procedure Resize; override;
    /// <summary>
    ///   활성화되지 않는 창으로 만든다.
    /// </summary>
    /// <remarks>
    ///   주의: <c>WS_EX_NOACTIVATE</c> 가 핵심이다 — 없으면 알림이 뜨는 순간
    ///   <b>사용자가 치고 있던 창에서 포커스를 빼앗는다</b>. 글을 쓰던 중이면
    ///   그다음 글자가 엉뚱한 데로 간다.
    ///   주의: <c>WS_EX_TOOLWINDOW</c> — 작업 표시줄에 항목을 만들지 않는다.
    ///   주의: <c>WS_EX_TOPMOST</c> — 알림이니 위에 있어야 한다.
    /// </remarks>
    procedure CreateParams(var AParams: TCreateParams); override;
    procedure Paint; override;
  public
    destructor Destroy; override;

    /// <summary>포커스를 줄 수 있을 때만 준다 — 받을 수 없는 상태면 조용히 넘어갑니다.</summary>
    /// <remarks>
    ///   주의: VCL <c>SetFocus</c> 는 숨김·비활성 상태에서 <c>EInvalidOperation</c> 을 던진다.
    ///   포커스는 편의 동작이라 실패가 예외일 이유가 없다.
    /// </remarks>
    procedure SetFocus; override;
  end;

  /// <summary>
  ///   알림 영역(트레이)에 아이콘 하나를 올리고, 창을 그리로 감췄다 되살립니다.
  /// </summary>
  /// <remarks>
  ///   주의: <c>Owner</c> 로 받은 폼(없으면 <c>Application.MainForm</c>)의 <c>WindowProc</c> 을
  ///   <b>체인해서</b> 최소화·닫기를 가로챕니다. 기존 핸들러는 보관했다가 그대로 부르고
  ///   소멸자에서 되돌립니다.
  ///
  ///   주의: <b>고스트</b>는 이 컴포넌트가 푸는 문제 중 하나다 —
  ///   <see cref="UseGuid"/> · <see cref="PurgeGhosts"/> 참고.
  /// </remarks>
  [ComponentPlatforms(pfidWindows)]
  TTrayIcon = class(TComponent)
  private
    FAdded: Boolean;
    FBalloonTimeout: Integer;
    FCloseToTray: Boolean;
    FGuid: TGUID;
    FHandle: HWND;
    FHint: string;
    FHostForm: TCustomWinForm;
    FHostHooked: Boolean;
    FIcon: HICON;
    FIconColor: TColor;
    FIconName: string;
    FMinimizeToTray: Boolean;
    FPopupMenu: TPopupMenu;
    FOwnMenu: TPopupMenu;
    FToast: TTrayToastWindow;
    FToastDuration: Integer;
    FToastTimer: TTimer;

    FOnToastClick: TNotifyEvent;
    FOnToastMeasure: TTrayToastMeasureEvent;
    FOnToastPaint: TTrayToastPaintEvent;
    FPrevHostProc: TWndMethod;
    FPurgeGhostsOnStart: Boolean;
    FRestoreOnDblClick: Boolean;
    FStarted: Boolean;
    FTaskbarCreated: UINT;
    FAnimateMs: Integer;
    FAnimating: Boolean;
    FAnimateInterval: Cardinal;
    FBusyFrame: Integer;
    FBusyFrames: TTrayFrames;
    FBusyIcon: TTrayGlyph;
    FFrameTimer: TTimer;
    FInactiveIcon: TTrayGlyph;
    FNormalIcon: TTrayGlyph;
    FState: TTrayState;
    FUseGuid: Boolean;
    FVersion4: Boolean;
    FVisible: Boolean;

    FOnBalloon: TBalloonEvent;
    FOnClick: TNotifyEvent;
    FOnDblClick: TNotifyEvent;
    function  BuildIcon: HICON;
    procedure FrameTick(ASender: TObject);
    procedure GlyphChanged(ASender: TObject);
    procedure SetAnimateInterval(const AValue: Cardinal);
    procedure SetBusyFrames(const AValue: TTrayFrames);
    procedure SetBusyIcon(const AValue: TTrayGlyph);
    procedure SetInactiveIcon(const AValue: TTrayGlyph);
    procedure SetNormalIcon(const AValue: TTrayGlyph);
    procedure SetState(const AValue: TTrayState);
    procedure StartFrameTimer;
    procedure StopFrameTimer;
    /// <summary>지금 상태에서 그릴 그림. 없으면 <c>nil</c>(기존 방식으로 떨어진다).</summary>
    function  ActiveGlyph: TTrayGlyph;
    procedure EnsureStarted;
    function  FillData(out AData: TNotifyIconDataW; AFlags: UINT): Boolean;
    procedure HookHost;
    procedure HostWndProc(var AMessage: TMessage);
    function  ResolveHostForm: TCustomWinForm;
    procedure SetHint(const AValue: string);
    procedure SetIconColor(const AValue: TColor);
    procedure SetIconName(const AValue: string);
    /// <summary>띄울 메뉴 — 밖에서 붙인 것이 있으면 그것, 없으면 제 것.</summary>
    function  ActiveMenu: TPopupMenu;
    /// <summary>제 메뉴를 <b>필요할 때</b> 만든다.</summary>
    function  OwnMenu: TPopupMenu;
    /// <summary>팝업을 놓을 자리 — 트레이 아이콘 <b>위</b>.</summary>
    function  ToastRect(AWidth, AHeight: Integer): TRect;
    procedure ToastMouseUp(ASender: TObject; AButton: TMouseButton;
      AShift: TShiftState; AX, AY: Integer);
    procedure ToastTick(ASender: TObject);
    procedure SetPopupMenu(const AValue: TPopupMenu);
    procedure SetVisible(const AValue: Boolean);
    procedure TrayWndProc(var AMessage: TMessage);
    procedure UnhookHost;
    function  UpdateIcon: Boolean;
    function  IsBusyFramesStored: Boolean;
  protected
    procedure Notification(AComponent: TComponent; AOperation: TOperation); override;
    procedure Loaded; override;
    /// <summary>왼쪽 클릭.</summary>
    procedure DoClick; virtual;
    /// <summary>왼쪽 더블클릭.</summary>
    procedure DoDblClick; virtual;
    /// <summary>풍선 알림이 클릭되거나 사라졌을 때.</summary>
    procedure DoBalloon(AClicked: Boolean); virtual;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;

    /// <summary>
    ///   알림 영역에서 <b>주인이 죽은</b> 아이콘(고스트)을 걷어냅니다.
    /// </summary>
    /// <remarks>
    ///   주의: 탐색기는 고스트를 <b>즉시</b> 지우지 않는다 — 사용자가 그 위에 마우스를
    ///   올려야 주인 창의 생사를 확인하고 없앤다. 그래서 강제 종료된 앱의 아이콘이
    ///   한참 남아 보인다. 여기서는 알림 영역 도구모음에 <c>WM_MOUSEMOVE</c> 를
    ///   훑어 넣어 그 확인을 <b>지금</b> 하게 만든다.
    ///   주의: <b>남의 앱이 남긴 것까지</b> 지운다 — 알림 영역 전체를 훑기 때문이다.
    ///   주의: 숨김 영역(오버플로)도 함께 훑는다. 고스트는 대개 그쪽에 있다.
    ///   주의: 탐색기가 이 창들을 갖고 있으므로, 못 찾으면 조용히 아무 일도 하지 않는다
    ///   (셸이 교체된 환경·잠금화면 등).
    /// </remarks>
    class procedure PurgeGhosts; static;

    /// <summary>창이 트레이로 빨려 들어가는 애니메이션을 그립니다.</summary>
    /// <remarks>
    ///   주의: 보통은 <b>직접 부를 일이 없습니다</b> — 창이 감춰질 때 이 컴포넌트가
    ///   <c>WM_SHOWWINDOW</c> 를 받아 알아서 그립니다. 공개해 둔 것은 <b>진단</b>을 위해서입니다.
    ///   주의: <c>AReverse</c> 가 참이면 반대로(트레이에서 창으로) 펌쳐집니다.
    /// </remarks>
    procedure AnimateToTray(AWnd: HWND; AReverse: Boolean);
    /// <summary>이 아이콘이 알림 영역에서 차지한 사각형. 못 얻으면 <c>False</c>.</summary>
    /// <remarks>
    ///   주의: 아이콘이 <b>숨김 영역</b>에 있거나 탐색기가 막 뜼 직후면 <b>못 얻는다</b>.
    ///   애니메이션이 안 보이면 <b>여기부터</b> 확인하십시오.
    /// </remarks>
    function  GetIconRect(out ARect: TRect): Boolean;
    /// <summary>창을 감추고 트레이에만 남깁니다.</summary>
    /// <param name="AAnimate">
    ///   트레이 쪽으로 사라지는 그림을 그릴지. <b>기본은 그린다</b>입니다.
    ///   주의: 기동 중 자동으로 숨기는 자리처럼 <b>사용자가 시킨 것이 아닌</b> 감추기에는
    ///   꺼 두십시오 — 아무도 안 보는 그림에 시간을 쓸 이유가 없습니다.
    /// </param>
    /// <remarks>
    ///   주의: <c>Visible</c> 을 <b>먼저</b> 켠다 — 아이콘 없이 창만 감추면 되살릴 길이
    ///   사라져 작업관리자로 죽여야 한다.
    /// </remarks>
    procedure HideApp(AAnimate: Boolean = True);
    /// <summary>감춰 둔 창을 다시 보입니다.</summary>
    /// <param name="AAnimate">트레이에서 펼쳐지는 그림을 그릴지.</param>
    procedure RestoreApp(AAnimate: Boolean = True);
    /// <summary>트레이 아이콘 위에 <b>우리가 그리는</b> 알림을 띄웁니다.</summary>
    /// <param name="ATitle">굵게 나올 첫 줄. 비우면 본문만 나옵니다.</param>
    /// <param name="AText">본문. 폭에 맞춰 접힙니다.</param>
    /// <returns>띄웠으면 <c>True</c>.</returns>
    /// <remarks>
    ///   주의: <b><see cref="ShowBalloon"/> 과 다르다.</b> 그쪽은 <b>시스템이</b> 그리는
    ///   풍선이라 알림을 껐거나 집중 지원이면 <b>조용히 버려진다</b> — 사용자는
    ///   아무것도 못 본다. 이쪽은 우리 창이라 <b>반드시 보인다</b>.
    ///   <para>주의: <b>포커스를 뺏지 않는다</b>(<c>WS_EX_NOACTIVATE</c>) — 글을 쓰던
    ///   중에 떠도 다음 글자가 엉뚱한 데로 가지 않는다.</para>
    ///   <para>주의: 크기와 내용은 <see cref="OnToastMeasure"/>·<see cref="OnToastPaint"/>
    ///   로 앱이 정한다. 안 걸면 기본 모양으로 그린다.</para>
    ///   <para>주의: <see cref="ToastDuration"/> 이 지나면 스스로 사라진다. 누르면 그
    ///   자리에서 닫히고 <see cref="OnToastClick"/> 이 온다.</para>
    /// </remarks>
    function  ShowToast(const ATitle, AText: string): Boolean;

    /// <summary>떠 있는 알림 팝업을 지금 닫습니다.</summary>
    procedure HideToast;

    /// <summary>풍선 알림을 띄웁니다.</summary>
    /// <param name="ATitle">굵은 제목 줄. 비우면 제목 없이 본문만 나옵니다.</param>
    /// <param name="AText">본문. 빈 문자열이면 아무것도 하지 않습니다.</param>
    /// <param name="AKind">왼쪽에 붙는 아이콘 종류.</param>
    /// <remarks>
    ///   주의: <b>안 뜰 수 있다.</b> 사용자가 알림을 껐거나 집중 지원 모드면 시스템이
    ///   조용히 버린다 — 성공 여부를 반환값으로 믿지 말 것.
    /// </remarks>
    procedure ShowBalloon(const ATitle, AText: string; AKind: TBalloonKind = bkInfo);

    /// <summary>이 아이콘을 식별하는 GUID. <see cref="UseGuid"/> 가 참일 때 쓰입니다.</summary>
    /// <remarks>
    ///   주의: 비워 두면 <b>실행 파일 경로 + 컴포넌트 이름</b>으로 만든 값을 쓴다 —
    ///   다시 실행해도 같은 값이라야 지난 판이 남긴 아이콘을 지울 수 있다.
    /// </remarks>
    property Guid: TGUID read FGuid write FGuid;

    /// <summary>
    ///   셸이 <b>버전 4 규약</b>으로 알려 오는지. <c>NIM_SETVERSION</c> 이 먹었을 때만 참.
    /// </summary>
    /// <remarks>
    ///   주의: 거짓이면 <c>wParam</c> 에 좌표가 아니라 <b>아이콘 ID</b> 가 온다 — 그걸 좌표로
    ///   쓰면 메뉴가 <b>화면 왼쪽 위 구석</b>에 뜬다(<c>TrayWndProc</c> 이 커서 자리로
    ///   물러나 막는다). 「메뉴가 엉뚱한 데 뜬다」를 진단할 때 <b>가장 먼저 볼 값</b>이라
    ///   앱이 읽어 기록에 남길 수 있게 열어 둔다.
    /// </remarks>
    property Version4: Boolean read FVersion4;
  published
    /// <summary>풍선 알림을 띄울 때 제안할 표시 시간(ms). 시스템이 상·하한으로 자릅니다.</summary>
    property BalloonTimeout: Integer read FBalloonTimeout write FBalloonTimeout default 10000;
    /// <summary>창을 닫으면 종료하지 않고 트레이로 감출지.</summary>
    /// <remarks>
    ///   주의: <b>종료할 길을 반드시 남긴다</b> — 트레이 메뉴에 "종료" 를 두지 않으면
    ///   사용자가 앱을 끝낼 방법이 없다. 이 스위치만 켜고 메뉴를 안 만드는 것이
    ///   가장 흔한 실수다.
    /// </remarks>
    property CloseToTray: Boolean read FCloseToTray write FCloseToTray default False;
    /// <summary>마우스를 올렸을 때 나오는 글. 127자에서 잘립니다.</summary>
    property Hint: string read FHint write SetHint;
    /// <summary>아이콘을 그릴 색. <c>clNone</c> 이면 테마의 <c>text</c> 색을 따릅니다.</summary>
    property IconColor: TColor read FIconColor write SetIconColor default clNone;
    /// <summary>
    ///   <c>SvgIcons</c> 레지스트리의 아이콘 이름. 비우면 <c>Application.Icon</c> 을 씁니다.
    /// </summary>
    /// <remarks>
    ///   주의: SVG 라 트레이가 요구하는 크기로 <b>그때 그때 그린다</b> — 고배율에서
    ///   16px 비트맵을 늘려 쓰는 흐릿함이 없다.
    /// </remarks>
    property IconName: string read FIconName write SetIconName;
    /// <summary>최소화를 가로채 창을 트레이로 감출지.</summary>
    property MinimizeToTray: Boolean read FMinimizeToTray write FMinimizeToTray default False;
    /// <summary>알림 팝업이 저절로 사라지기까지의 시간(ms). <c>0</c> 이면 안 사라진다.</summary>
    property ToastDuration: Integer read FToastDuration write FToastDuration default 4000;
    /// <summary>알림 팝업을 눌렀을 때. 팝업은 그 전에 닫힌다.</summary>
    property OnToastClick: TNotifyEvent read FOnToastClick write FOnToastClick;
    /// <summary>알림 팝업의 크기를 정할 때. 논리값(96DPI)으로 주고받는다.</summary>
    property OnToastMeasure: TTrayToastMeasureEvent read FOnToastMeasure write FOnToastMeasure;
    /// <summary>알림 팝업의 내용을 직접 그릴 때. 걸지 않으면 기본 모양.</summary>
    property OnToastPaint: TTrayToastPaintEvent read FOnToastPaint write FOnToastPaint;
    /// <summary>오른쪽 클릭에서 띄울 <b>제 메뉴</b>. 물으면 만들어진다.</summary>
    /// <remarks>
    ///   주의: <b>따로 <c>TPopupMenu</c> 를 만들 필요가 없다.</b> 여기에 넣으면 트레이가
    ///   제 안에 메뉴를 만들어 띄운다 — 트레이에 딸린 메뉴를 <b>딴 컴포넌트로</b> 두면
    ///   폼에 이름이 하나 늘고, 그 둘을 이어 주는 줄을 잊으면 <b>오른쪽 클릭이 조용히
    ///   아무 일도 안 한다</b>.
    ///   <para>주의: <b>새 항목 종류를 만들지 않았다</b> — <c>TMenuItem</c> 그대로다.
    ///   아이콘·단축키·서브메뉴·<c>Action</c>·<c>OnUpdate</c> 가 다 따라온다.</para>
    ///   <para>주의: <c>PopupMenu</c> 를 지정하면 <b>그쪽이 이긴다</b> — 이미 만들어 둔 메뉴를
    ///   쓰던 코드가 그대로 돈다.</para>
    ///   <para>주의: 코드에서는 <c>Menu.AddItem('설정…', proc)</c> 로 붙인다.
    ///   익명 메서드는 <c>.dfm</c> 에 실리지 않으므로 그런 항목은
    ///   코드로 만든다.</para>
    /// </remarks>
    property Menu: TPopupMenu read OwnMenu;
    /// <summary>오른쪽 클릭에서 띄울 메뉴. 지정하면 <see cref="MenuItems"/> 대신 이것을 띄운다.</summary>
    property PopupMenu: TPopupMenu read FPopupMenu write SetPopupMenu;
    /// <summary>시작할 때 알림 영역의 고스트를 한 번 걷어낼지.</summary>
    /// <remarks>주의: <see cref="PurgeGhosts"/> 를 부른다 — 비용은 메시지 몇 개다.</remarks>
    property PurgeGhostsOnStart: Boolean read FPurgeGhostsOnStart write FPurgeGhostsOnStart default True;
    /// <summary>트레이 아이콘 더블클릭으로 창을 되살릴지.</summary>
    property RestoreOnDblClick: Boolean read FRestoreOnDblClick write FRestoreOnDblClick default True;
    /// <summary>지금 상태. 바꾸면 아이콘이 따라갑니다.</summary>
    /// <remarks>
    ///   주의: <c>tsBusy</c> 이고 <see cref="BusyFrames"/> 가 <b>둘 이상</b>이면 그것들을
    ///   <see cref="AnimateInterval"/> 간격으로 돌립니다. 비어 있으면 <see cref="BusyIcon"/>
    ///   한 장이 가만히 보입니다.
    ///   주의: 그 상태의 그림이 <b>비어 있으면</b> <c>IconName</c> ·
    ///   <c>Application.Icon</c> 으로 떨어집니다 — <b>기능이 멎지 않습니다</b>.
    /// </remarks>
    property State: TTrayState read FState write SetState default tsNormal;
    /// <summary>평소 그림.</summary>
    property NormalIcon: TTrayGlyph read FNormalIcon write SetNormalIcon;
    /// <summary>쉬는 중·쓸 수 없을 때의 그림.</summary>
    property InactiveIcon: TTrayGlyph read FInactiveIcon write SetInactiveIcon;
    /// <summary>일하는 중의 그림. <see cref="BusyFrames"/> 가 비었을 때 쓰입니다.</summary>
    property BusyIcon: TTrayGlyph read FBusyIcon write SetBusyIcon;
    /// <summary>일하는 중 차례로 보여 줄 그림들.</summary>
    property BusyFrames: TTrayFrames read FBusyFrames write SetBusyFrames stored IsBusyFramesStored;
    /// <summary>애니메이션 한 컷의 길이(밀리초).</summary>
    /// <remarks>
    ///   주의: <b>알림 영역에서 빠르게 깜빡이는 것은 「봐 달라」는 뜻</b>이라 오류로 읽힙니다.
    ///   일하는 중은 정상 동작이므로 <b>천천히</b> 두십시오.
    /// </remarks>
    property AnimateInterval: Cardinal read FAnimateInterval write SetAnimateInterval default 400;
    /// <summary>트레이로 사라지는 그림의 길이(밀리초). <c>0</c> 이면 그리지 않습니다.</summary>
    /// <remarks>
    ///   주의: <b>짧으면 안 보인다</b>. 180 이면 <c>AnimateWindow</c> 가 <c>True</c> 를
    ///   돌려주고 그 시간을 실제로 쓰는데도 사람 눈에는 <b>아무 일도 안 일어난 것처럼</b> 보입니다.
    ///   주의: 너무 길면 닫는 데 걸리는 시간으로 느껴집니다 — 기본값은 그 사이입니다.
    /// </remarks>
    property AnimateMs: Integer read FAnimateMs write FAnimateMs default 600;
    /// <summary>
    ///   아이콘을 GUID 로 식별할지. 켜면 <b>지난 실행이 남긴 고스트를 지우고</b> 시작합니다.
    /// </summary>
    /// <remarks>
    ///   주의: 고스트가 남는 진짜 이유는 죽은 프로세스가 <c>NIM_DELETE</c> 를 못 부른
    ///   것인데, (창 핸들, ID) 로 식별하면 <b>창이 사라진 뒤에는 지울 수가 없다</b> —
    ///   핸들이 이미 없기 때문이다. GUID 로 식별하면 다음 실행에서 같은 GUID 로
    ///   <c>NIM_DELETE</c> 를 불러 <b>확실히</b> 지운다.
    ///   주의: <b>실행 파일 경로에 묶인다</b> — 윈도가 GUID 를 exe 경로와 함께 기억하므로
    ///   exe 를 옮기면 <c>NIM_ADD</c> 가 실패한다. 그때는 (창 핸들, ID) 방식으로
    ///   자동으로 물러난다(개발 중 다시 빌드할 때 이 경로를 자주 탄다).
    /// </remarks>
    property UseGuid: Boolean read FUseGuid write FUseGuid default True;
    /// <summary>트레이에 아이콘을 올릴지.</summary>
    property Visible: Boolean read FVisible write SetVisible default False;

    /// <summary>풍선 알림이 클릭되었거나(<c>True</c>) 그냥 사라졌을 때(<c>False</c>).</summary>
    property OnBalloon: TBalloonEvent read FOnBalloon write FOnBalloon;
    /// <summary>트레이 아이콘을 왼쪽 클릭했을 때.</summary>
    property OnClick: TNotifyEvent read FOnClick write FOnClick;
    /// <summary>트레이 아이콘을 왼쪽 더블클릭했을 때.</summary>
    property OnDblClick: TNotifyEvent read FOnDblClick write FOnDblClick;
  end;

implementation

{$REGION 'uses'}
uses
  System.Hash,
  System.Math,
  System.Win.Registry,
  Vcl.UIAProvider;
{$ENDREGION}

type
  /// <summary>최상위 예외 필터. RTL 의 <c>TFNTopLevelExceptionFilter</c> 는 <c>TFarProc</c>
  ///   (형 없는 포인터)라 호출하려면 이렇게 형을 붙여야 한다.</summary>
  TTopLevelFilter = function(AInfo: Pointer): LongInt; stdcall;

var
  { 주의: 살아 있는 인스턴스 목록. 무너지는 순간 이 목록을 훑어 아이콘을 걷어낸다.
    유닛 변수인 이유: 아래 TrayLastResort 가 <b>평범한 함수</b>여야 하는데
    (SetUnhandledExceptionFilter 가 stdcall 함수 포인터를 받는다) strict private
    class var 는 같은 유닛에서도 보이지 않는다. }
  GTrayInstances: TList<TTrayIcon> = nil;
  { 주의: <c>TTopLevelFilter</c> 가 아니라 <b>Pointer</b> 다 — 프로시저형 변수는
    형변환 문맥에서 "호출" 로 파싱돼(E2035) 넘길 수가 없다. 부를 때만 형을 씌운다. }
  GPrevFilter: Pointer = nil;
  GFilterInstalled: Boolean = False;

/// <summary>마지막 방어선 필터를 건다(한 번만). 첫 인스턴스가 부른다.</summary>
procedure InstallTrayLastResort; forward;

const
  { Winapi.Windows 에 없다(SDK 매크로다) }
  CONTINUE_SEARCH = LongInt(0);

  { 트레이 아이콘이 우리 메시지 창으로 보내는 콜백 메시지 }
  WM_SC_TRAY = WM_APP + $137;
  { 아이콘이 하나뿐이라 ID 는 고정이면 된다(GUID 를 못 쓸 때만 의미가 있다) }
  TRAY_UID = 1;
  MAX_TIP = 127;
  MAX_INFO = 255;
  { 기본 알림 창의 모서리 반지름(96DPI 논리값). 그리기와 창 영역이 <같은 값>을 써야
    모서리가 어긋나지 않는다. }
  TOAST_CORNER_RADIUS = 8;
  MAX_INFO_TITLE = 63;

{ 주의: <b>앱 테마가 아니라 <u>작업표시줄</u> 테마를 본다.</b> 둘은 따로 논다 — 앱을 밝은
  테마로 쓰면서 윈도 작업표시줄은 어둡게 두는 조합이 흔하다. 앱 테마의 <c>text</c> 색을
  그대로 쓰면 그때 <b>어두운 글리프가 어두운 작업표시줄에 얹혀 보이지 않는다</b>.
  주의: 값이 없으면(구형 OS 등) 어두운 작업표시줄로 본다 — 윈도 기본값이 그쪽이다. }
function SystemUsesLightTaskbar: Boolean;
begin
  Result := False;

  var LReg := TRegistry.Create(KEY_READ);
  try
    try
      LReg.RootKey := HKEY_CURRENT_USER;
      if LReg.OpenKeyReadOnly('Software\Microsoft\Windows\CurrentVersion\Themes\Personalize') then
      begin
        try
          if LReg.ValueExists('SystemUsesLightTheme') then
          begin
            Result := LReg.ReadInteger('SystemUsesLightTheme') <> 0;
          end;
        finally
          LReg.CloseKey;
        end;
      end;
    except
      { 레지스트리를 못 읽어도 아이콘은 떠야 한다 — 기본값(어두운 작업표시줄)으로 간다. }
    end;
  finally
    LReg.Free;
  end;
end;

function DefaultIconColor: TColor;
begin
  if SystemUsesLightTaskbar then
  begin
    Result := TColor($00202020);
  end
  else
  begin
    Result := TColor($00F0F0F0);
  end;
end;

{$REGION 'ghost / 고스트 청소'}

{ 주의: <b>죽은 프로세스는 자기 아이콘을 지울 수 없다.</b> 그래서 청소는 두 갈래다 —
  ① 우리 것: GUID 로 식별해 다음 실행에서 NIM_DELETE (TTrayIcon.FillData 참고)
  ② 남의 것 포함 전부: 알림 영역을 마우스로 훑어 탐색기가 스스로 걷어내게 한다(아래)

  ③ 세 번째 갈래는 <b>지금 죽는 중</b>인 우리다 — 처리되지 않은 예외로 프로세스가
  무너질 때 마지막 필터에서 아이콘을 지운다. TerminateProcess(작업관리자 "작업 끝내기")
  는 <b>어떤 코드도 실행되지 않으므로</b> 여기서 막을 수 없다 — 그건 ①이 다음 실행에서 푼다. }

var
  { 주의: <b>지연 조회다</b>(<c>external</c> 가 아니라). 없는 판에서 <b>프로세스가 아예 뜨지
    못하는</b> 일을 막는다 — 이 저장소가 <c>lumiuia</c> 에서 겪은 그 함정이다. }
  Shell_NotifyIconGetRect: function(const AIdentifier: TNotifyIconIdentifier;
    out AIconLocation: TRect): HRESULT; stdcall = nil;

  { 주의: <c>GetSystemMetrics</c> 는 <b>시스템 DPI</b>만 안다 — PerMonitorV2 앱에서도
    그렇다. 그것으로 재면 150%·200% 화면에서 <b>16px 아이콘</b>을 만들어 트레이에 주고,
    셸이 그것을 늘려 <b>작고 흐리게</b> 보인다. 그래서 DPI 를 받는 쪽을 쓴다.
    주의: <c>GetSystemMetricsForDpi</c> 는 Windows 10 1607+ 다. 없으면 옛 방식으로 돌아간다. }
  GetSystemMetricsForDpi: function(AIndex: Integer; ADpi: UINT): Integer;
    stdcall = nil;
  GetDpiForWindow: function(AWnd: HWND): UINT; stdcall = nil;

{ 트레이가 실제로 요구하는 아이콘 크기.

  주의: <b>작업표시줄의 DPI 로 묻는다</b> — 트레이는 거기 살고, 여러 모니터의 배율이
    다르면 <b>우리 창의 DPI 와 다를 수 있다</b>.
  주의: 못 물으면 <c>GetSystemMetrics</c> 로 돌아간다(옛 판·API 없음). }
function TraySmallIconSize: Integer;
begin
  Result := 0;

  if Assigned(GetSystemMetricsForDpi) and Assigned(GetDpiForWindow) then
  begin
    var LTray := FindWindow('Shell_TrayWnd', nil);

    if LTray <> 0 then
    begin
      var LDpi := GetDpiForWindow(LTray);

      if LDpi > 0 then
      begin
        Result := GetSystemMetricsForDpi(SM_CXSMICON, LDpi);
      end;
    end;
  end;

  if Result <= 0 then
  begin
    Result := GetSystemMetrics(SM_CXSMICON);
  end;

  if Result <= 0 then
  begin
    Result := 16;
  end;
end;

procedure SweepNotifyToolbar(AToolbar: HWND);
begin
  if AToolbar = 0 then
  begin
    Exit;
  end;

  var LRect: TRect;
  if not GetClientRect(AToolbar, LRect) then
  begin
    Exit;
  end;

  { 아이콘 한 칸보다 촘촘히 훑는다 — 칸을 건너뛰면 그 아이콘은 확인되지 않는다. }
  var LStep := 8;
  var LY := LRect.Top + 2;
  while LY < LRect.Bottom do
  begin
    var LX := LRect.Left + 2;
    while LX < LRect.Right do
    begin
      SendMessage(AToolbar, WM_MOUSEMOVE, 0, MakeLParam(LX, LY));
      Inc(LX, LStep);
    end;

    Inc(LY, LStep);
  end;
end;

function FindNotifyToolbar(const ATopClass, AMidClass: string): HWND;
begin
  Result := 0;
  var LTop := FindWindow(PChar(ATopClass), nil);
  if LTop = 0 then
  begin
    Exit;
  end;

  var LWnd := LTop;
  if AMidClass <> '' then
  begin
    for var LPart in AMidClass.Split([';']) do
    begin
      LWnd := FindWindowEx(LWnd, 0, PChar(LPart), nil);
      if LWnd = 0 then
      begin
        Exit;
      end;
    end;
  end;

  Result := FindWindowEx(LWnd, 0, 'ToolbarWindow32', nil);
end;

{$ENDREGION}

{$REGION 'TTrayGlyph'}

constructor TTrayGlyph.Create;
begin
  inherited Create;

  FColor := clNone;
end;

destructor TTrayGlyph.Destroy;
begin
  FreeAndNil(FIcon);

  inherited Destroy;
end;

procedure TTrayGlyph.Assign(ASource: TPersistent);
begin
  if ASource is TTrayGlyph then
  begin
    FSvg := TTrayGlyph(ASource).FSvg;
    FColor := TTrayGlyph(ASource).FColor;
    FreeAndNil(FIcon);
    Changed;

    Exit;
  end;

  inherited Assign(ASource);
end;

procedure TTrayGlyph.Changed;
begin
  if Assigned(FOnChange) then
  begin
    FOnChange(Self);
  end;
end;

function TTrayGlyph.IsEmpty: Boolean;
begin
  Result := Trim(FSvg) = '';
end;

{ 주의: <b>한 번 만들어 두고 다시 쓴다</b> — 아이콘은 배율이 바뀔 때마다 <b>다시 렌더</b>
  하지만 SVG 파싱까지 되풀이할 이유는 없다. <c>Svg</c> 가 바뀌면 버린다. }
function TTrayGlyph.SvgIcon: TSvgIcon;
begin
  Result := nil;

  if IsEmpty then
  begin
    Exit;
  end;

  if not Assigned(FIcon) then
  begin
    try
      FIcon := TSvgIcon.CreateFromSvg(FSvg);
    except
      { 주의: <b>못 읽어도 멎지 않는다</b> — 그 상태만 기본 그림으로 떨어진다. }
      FreeAndNil(FIcon);
    end;
  end;

  Result := FIcon;
end;

procedure TTrayGlyph.SetColor(const AValue: TColor);
begin
  if FColor = AValue then
  begin
    Exit;
  end;

  FColor := AValue;
  Changed;
end;

procedure TTrayGlyph.SetSvg(const AValue: string);
begin
  if FSvg = AValue then
  begin
    Exit;
  end;

  FSvg := AValue;
  FreeAndNil(FIcon);
  Changed;
end;
{$ENDREGION}

{$REGION 'TTrayFrame'}

constructor TTrayFrame.Create(ACollection: TCollection);
begin
  inherited Create(ACollection);

  FGlyph := TTrayGlyph.Create;
  FGlyph.OnChange := GlyphChanged;
end;

destructor TTrayFrame.Destroy;
begin
  FreeAndNil(FGlyph);

  inherited Destroy;
end;

procedure TTrayFrame.Assign(ASource: TPersistent);
begin
  if ASource is TTrayFrame then
  begin
    FGlyph.Assign(TTrayFrame(ASource).FGlyph);

    Exit;
  end;

  inherited Assign(ASource);
end;

function TTrayFrame.GetDisplayName: string;
begin
  Result := Format('%d', [Index]);
end;

procedure TTrayFrame.GlyphChanged(ASender: TObject);
begin
  Changed(False);
end;

procedure TTrayFrame.SetGlyph(const AValue: TTrayGlyph);
begin
  FGlyph.Assign(AValue);
end;
{$ENDREGION}

{$REGION 'TTrayFrames'}

constructor TTrayFrames.Create(AOwner: TPersistent);
begin
  inherited Create(AOwner, TTrayFrame);
end;

function TTrayFrames.Add: TTrayFrame;
begin
  Result := TTrayFrame(inherited Add);
end;

function TTrayFrames.GetItem(AIndex: Integer): TTrayFrame;
begin
  Result := TTrayFrame(inherited Items[AIndex]);
end;

procedure TTrayFrames.SetItem(AIndex: Integer; const AValue: TTrayFrame);
begin
  inherited Items[AIndex] := AValue;
end;
{$ENDREGION}

{$REGION 'TTrayToastWindow'}

destructor TTrayToastWindow.Destroy;
begin
  FreeAndNil(FD2D);

  inherited Destroy;
end;

procedure TTrayToastWindow.SetFocus;
begin
  if not CanTakeFocus(Self) then
  begin
    Exit;
  end;

  inherited SetFocus;
end;

{ 주의: <b>최상위 창은 <u>그리기로</u> 모서리를 둥글게 만들 수 없다.</b> 배경을 둥글게 칠해도
  모서리 밖 네 삼각형은 창이 여전히 차지하고 있어 바탕이 그대로 보인다 — 창 영역 자체를
  잘라야 한다. 자식 컨트롤에는 이 수단이 없어 부모색으로 덮지만(ParentBgColor), 최상위는
  이쪽이 맞다(TToastWindow 가 같은 길을 쓴다).
  주의: <c>+1</c> 은 <c>CreateRoundRectRgn</c> 이 우/하 경계를 배타적으로 보기 때문이다. }
procedure TTrayToastWindow.ApplyRoundRegion;
begin
  if not HandleAllocated then
  begin
    Exit;
  end;

  var LRadius := MulDiv(TOAST_CORNER_RADIUS, CurrentPPI, 96);
  if (LRadius <= 0) or (Width <= 0) or (Height <= 0) then
  begin
    SetWindowRgn(Handle, 0, True);
    Exit;
  end;

  { 영역 소유권은 OS 로 넘어간다 — DeleteObject 금지. }
  SetWindowRgn(Handle,
    CreateRoundRectRgn(0, 0, Width + 1, Height + 1, LRadius * 2, LRadius * 2), True);
end;

procedure TTrayToastWindow.Resize;
begin
  inherited Resize;
  ApplyRoundRegion;
end;

procedure TTrayToastWindow.CreateParams(var AParams: TCreateParams);
begin
  inherited CreateParams(AParams);

  { 주의: <c>WS_EX_NOACTIVATE</c> 가 이 창의 존재 이유다 — 알림이 뜨면서 사용자가
    치고 있던 창의 포커스를 빼앗으면 <b>그다음 글자가 엉뚱한 데로 간다</b>.
    주의: <c>WS_EX_TOOLWINDOW</c> 는 작업 표시줄 항목을 만들지 않게 한다(알림이 목록에
      끼면 Alt+Tab 이 지저분해진다).
    주의: <c>WS_POPUP</c> — 테두리도 캡션도 없다. }
  AParams.Style := WS_POPUP;
  AParams.ExStyle := AParams.ExStyle or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW or
    WS_EX_TOPMOST;
end;

{ 기본 모양 — 배경 + 제목(굵게) + 본문(접힘).

  주의: <c>OnToastPaint</c> 가 걸려 있으면 <b>그쪽에 통째로 맡긴다</b>. 배경까지 앱이
    그린다 — 반만 맡기면 「내가 그린 것 뒤에 뭐가 깔리지」를 앱이 알아야 한다. }
procedure TTrayToastWindow.Paint;
begin
  if not Assigned(FD2D) then
  begin
    FD2D := TD2DCanvas.Create;
    FD2D.PPI := CurrentPPI;
  end;

  if not FD2D.BeginDraw(Canvas, ClientRect) then
  begin
    Exit;
  end;

  try
    var LIcon := TTrayIcon(FOwnerIcon);

    if Assigned(LIcon) and Assigned(LIcon.OnToastPaint) then
    begin
      LIcon.OnToastPaint(LIcon, FD2D, ClientRect);

      Exit;
    end;

    var LPad := MulDiv(12, CurrentPPI, 96);
    { 주의: 창 영역(ApplyRoundRegion)과 <b>같은 상수</b>를 써야 한다 — 갈리면 잘린 자리와
      칠한 자리가 어긋나 모서리에 실선이 남는다. }
    var LRadius := MulDiv(TOAST_CORNER_RADIUS, CurrentPPI, 96);

    FD2D.FillRoundRect(ClientRect, LRadius, Theme('bg.elevated'));
    FD2D.DrawRoundRectOutline(ClientRect, LRadius, Theme('border'), 1.0, 1.0);

    var LY := LPad;

    if FTitle <> '' then
    begin
      FD2D.SetFont(Font.Name, Font.Size, True);
      FD2D.DrawText(FTitle, LPad, LY, Theme('text'));
      LY := LY + FD2D.TextHeight('Ag') + MulDiv(6, CurrentPPI, 96);
    end;

    if FText <> '' then
    begin
      FD2D.SetFont(Font.Name, Font.Size);
      { 주의: <c>ATrimming = False</c> 라야 낱말 단위로 접힌다 — True 면 한 줄로 두고
        넘치는 것을 <c>…</c> 로 줄인다. }
      FD2D.DrawTextRect(Rect(LPad, LY, ClientWidth - LPad, ClientHeight - LPad),
        FText, taLeftJustify, Theme('text.secondary'), 1.0, 0, False);
    end;
  finally
    FD2D.EndDraw;
  end;
end;
{$ENDREGION}

{$REGION 'TTrayIcon'}

function TTrayIcon.IsBusyFramesStored: Boolean;
begin
  Result := BusyFrames.Count > 0;
end;

constructor TTrayIcon.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);

  FBalloonTimeout := 10000;
  FToastDuration := 4000;
  FIconColor := clNone;
  FPurgeGhostsOnStart := True;
  FRestoreOnDblClick := True;
  FAnimateMs := 600;
  FAnimateInterval := 400;
  FBusyFrame := 0;
  FBusyFrames := TTrayFrames.Create(Self);
  FBusyIcon := TTrayGlyph.Create;
  FBusyIcon.OnChange := GlyphChanged;
  FInactiveIcon := TTrayGlyph.Create;
  FInactiveIcon.OnChange := GlyphChanged;
  FNormalIcon := TTrayGlyph.Create;
  FNormalIcon.OnChange := GlyphChanged;
  FUseGuid := True;

  FTaskbarCreated := RegisterWindowMessage('TaskbarCreated');
  FHandle := AllocateHWnd(TrayWndProc);

  GTrayInstances.Add(Self);

  // 디자이너(IDE 프로세스)에는 걸지 않는다 — 그 필터는 IDE 의 것이다.
  if not (csDesigning in ComponentState) then
  begin
    InstallTrayLastResort;
  end;
end;

destructor TTrayIcon.Destroy;
begin
  { 주의: 프레임 타이머는 주인 없이 만든 것이라 여기서 지우지 않으면 남는다 — 「작업 중」 애니메이션이 도는 채로
    해제되면 다음 틱이 해제된 Self 를 쓴다. 맨 먼저 지운다. }
  FreeAndNil(FFrameTimer);

  UnhookHost;
  Visible := False;

  { 주의: 알림 팝업은 폼 리스트에 없는 창이라 아무도 대신 지워 주지 않는다. }
  HideToast;
  FreeAndNil(FToastTimer);

  if FIcon <> 0 then
  begin
    DestroyIcon(FIcon);
    FIcon := 0;
  end;

  if FHandle <> 0 then
  begin
    DeallocateHWnd(FHandle);
    FHandle := 0;
  end;

  if Assigned(GTrayInstances) then
  begin
    GTrayInstances.Remove(Self);
  end;

  FreeAndNil(FBusyFrames);
  FreeAndNil(FBusyIcon);
  FreeAndNil(FInactiveIcon);
  FreeAndNil(FNormalIcon);

  inherited;
end;

{ ARGB 버퍼를 트레이가 받는 <c>HICON</c> 으로.

  주의: <b>마스크는 전부 0(=불투명)으로 둔다</b> — 32비트 아이콘의 투명도는 알파 채널이
    정하고 마스크는 쓰이지 않는다. 그래도 <b>없으면 CreateIconIndirect 가 실패</b>한다.
  주의: 실패하면 <c>0</c> 이다 — 부르는 쪽이 다음 방법으로 떨어진다. }
function BufferToIcon(const ABuffer: TArray<Cardinal>; ASize: Integer): HICON;
begin
  Result := 0;

  if (ASize <= 0) or (Length(ABuffer) < ASize * ASize) then
  begin
    Exit;
  end;

  var LInfo: TBitmapInfo;
  FillChar(LInfo, SizeOf(LInfo), 0);
  LInfo.bmiHeader.biSize := SizeOf(TBitmapInfoHeader);
  LInfo.bmiHeader.biWidth := ASize;
  LInfo.bmiHeader.biHeight := -ASize;   { RenderBuffer 는 top-down }
  LInfo.bmiHeader.biPlanes := 1;
  LInfo.bmiHeader.biBitCount := 32;
  LInfo.bmiHeader.biCompression := BI_RGB;

  var LDC := CreateCompatibleDC(0);
  if LDC = 0 then
  begin
    Exit;
  end;

  try
    var LBits: Pointer;
    var LColorBmp := CreateDIBSection(LDC, LInfo, DIB_RGB_COLORS, LBits, 0, 0);

    if (LColorBmp = 0) or (LBits = nil) then
    begin
      Exit;
    end;

    try
      Move(ABuffer[0], LBits^, ASize * ASize * SizeOf(Cardinal));

      var LMaskBmp := CreateBitmap(ASize, ASize, 1, 1, nil);
      if LMaskBmp = 0 then
      begin
        Exit;
      end;

      try
        var LIconInfo: TIconInfo;
        FillChar(LIconInfo, SizeOf(LIconInfo), 0);
        LIconInfo.fIcon := True;
        LIconInfo.hbmColor := LColorBmp;
        LIconInfo.hbmMask := LMaskBmp;
        Result := CreateIconIndirect(LIconInfo);
      finally
        DeleteObject(LMaskBmp);
      end;
    finally
      DeleteObject(LColorBmp);
    end;
  finally
    DeleteDC(LDC);
  end;
end;

function TTrayIcon.BuildIcon: HICON;
begin
  Result := 0;

  { 트레이가 요구하는 크기. 배율이 바뀌면 이 값도 바뀌므로 매번 다시 묻는다.
    주의: <c>TraySmallIconSize</c> 주석 참조 — <b>작업표시줄의 DPI</b>로 묻는다. }
  var LSize := TraySmallIconSize;

  { 주의: <b>상태 그림이 있으면 그것이 먼저다</b>.
    비어 있으면 <c>IconName</c> · <c>Application.Icon</c> 으로 떨어진다 —
    상태 그림을 넣지 않은 앱은 그대로 돈다. }
  var LGlyph := ActiveGlyph;

  { 주의: <c>Assigned</c> 는 <b>변수만</b> 받는다 — 함수 결과를 넣으면 <c>E2036</c> 다. }
  var LSvg: TSvgIcon := nil;
  if Assigned(LGlyph) then
  begin
    LSvg := LGlyph.SvgIcon;
  end;

  if Assigned(LSvg) then
  begin
    var LGColor := LGlyph.Color;
    if LGColor = clNone then
    begin
      LGColor := FIconColor;
    end;

    if LGColor = clNone then
    begin
      LGColor := DefaultIconColor;
    end;

    var LGBuf: TArray<Cardinal>;
    if LSvg.RenderBuffer(LSize, LGColor, LGBuf) then
    begin
      Result := BufferToIcon(LGBuf, LSize);

      if Result <> 0 then
      begin
        Exit;
      end;
    end;
  end;

  if FIconName = '' then
  begin
    { SVG 이름이 없으면 앱 아이콘을 그대로 쓴다 — 트레이용으로 줄여서 복사한다. }
    if not Application.Icon.Empty then
    begin
      Result := CopyImage(Application.Icon.Handle, IMAGE_ICON, LSize, LSize, 0);
      if Result = 0 then
      begin
        Result := CopyIcon(Application.Icon.Handle);
      end;
    end;

    Exit;
  end;

  var LIcon := SvgIcons.Get(FIconName);
  if LIcon = nil then
  begin
    Exit;
  end;

  var LColor := FIconColor;
  if LColor = clNone then
  begin
    LColor := DefaultIconColor;
  end;

  var LBuf: TArray<Cardinal>;
  if not LIcon.RenderBuffer(LSize, LColor, LBuf) then
  begin
    Exit;
  end;

  var LInfo: TBitmapInfo;
  FillChar(LInfo, SizeOf(LInfo), 0);
  LInfo.bmiHeader.biSize := SizeOf(TBitmapInfoHeader);
  LInfo.bmiHeader.biWidth := LSize;
  LInfo.bmiHeader.biHeight := -LSize;   { RenderBuffer 는 top-down }
  LInfo.bmiHeader.biPlanes := 1;
  LInfo.bmiHeader.biBitCount := 32;
  LInfo.bmiHeader.biCompression := BI_RGB;

  var LDC := CreateCompatibleDC(0);
  if LDC = 0 then
  begin
    Exit;
  end;

  try
    var LBits: Pointer;
    var LColorBmp := CreateDIBSection(LDC, LInfo, DIB_RGB_COLORS, LBits, 0, 0);
    if LColorBmp = 0 then
    begin
      Exit;
    end;

    try
      Move(LBuf[0], LBits^, LSize * LSize * SizeOf(Cardinal));

      { 주의: 마스크는 전부 0(=불투명)으로 둔다 — 32비트 아이콘의 투명도는 알파 채널이
        정하고 마스크는 쓰이지 않는다. 그래도 <b>없으면 CreateIconIndirect 가 실패</b>한다. }
      var LMaskBmp := CreateBitmap(LSize, LSize, 1, 1, nil);
      if LMaskBmp = 0 then
      begin
        Exit;
      end;

      try
        var LIconInfo: TIconInfo;
        FillChar(LIconInfo, SizeOf(LIconInfo), 0);
        LIconInfo.fIcon := True;
        LIconInfo.hbmColor := LColorBmp;
        LIconInfo.hbmMask := LMaskBmp;
        Result := CreateIconIndirect(LIconInfo);
      finally
        DeleteObject(LMaskBmp);
      end;
    finally
      DeleteObject(LColorBmp);
    end;
  finally
    DeleteDC(LDC);
  end;
end;

procedure TTrayIcon.DoBalloon(AClicked: Boolean);
begin
  if Assigned(FOnBalloon) then
  begin
    FOnBalloon(Self, AClicked);
  end;
end;

procedure TTrayIcon.DoClick;
begin
  if Assigned(FOnClick) then
  begin
    FOnClick(Self);
  end;
end;

{ 주의: <b>이미 떠 있으면 <u>앞으로만</u> 가져오고 이벤트를 쏘지 않는다</b>.
    트레이 아이콘은 <b>여러 길</b>로 같은 창을 부른다(더블클릭 · 메뉴 「설정…」 ·
    둘째 실행이 보낸 신호). 그때마다 앱의 핸들러가 <b>창을 다시 꾸리면</b> 사용자가
    방금 고른 값이 원래대로 돌아간다.
    주의: <b>그 방어를 여기서 한다</b> — 쓰는 쪽이 아무것도 안 해도 중복해서 뜨지 않는다.
    주의: <b>최소화는 「떠 있음」이 아니다</b>. <c>Visible</c> 은 참인데 화면에 없으므로
      되살려야 한다 — <c>IsIconic</c> 으로 가른다. 이 갈래를 빠뜨리면 <b>작업표시줄로
      내린 창을 다시 부를 수 없다</b>.
    주의: 전경 전환은 트레이를 누른 <b>직후</b>라 허용된다(<c>RestoreApp</c> 주석 참조). }
procedure TTrayIcon.DoDblClick;
begin
  var LForm := ResolveHostForm;

  if Assigned(LForm) and LForm.HandleAllocated and LForm.Showing and
     not IsIconic(LForm.Handle) then
  begin
    SetForegroundWindow(LForm.Handle);

    Exit;
  end;

  if Assigned(FOnDblClick) then
  begin
    FOnDblClick(Self);
  end;

  if FRestoreOnDblClick then
  begin
    RestoreApp;
  end;
end;

function TTrayIcon.FillData(out AData: TNotifyIconDataW; AFlags: UINT): Boolean;
begin
  FillChar(AData, SizeOf(AData), 0);
  AData.cbSize := SizeOf(TNotifyIconDataW);
  AData.Wnd := FHandle;
  AData.uID := TRAY_UID;
  AData.uFlags := AFlags;
  AData.uCallbackMessage := WM_SC_TRAY;

  if FUseGuid then
  begin
    if IsEqualGUID(FGuid, TGUID.Empty) then
    begin
      { 주의: 실행 파일 경로 + 컴포넌트 이름으로 만든다 — 다시 실행해도 같은 값이라야
        지난 판이 남긴 아이콘을 지울 수 있다. 앱이 여럿이어도 서로 부딪히지 않는다. }
      var LSeed := LowerCase(ParamStr(0)) + '|' + Name;
      var LDigest := THashMD5.GetHashBytes(LSeed);
      Move(LDigest[0], FGuid, SizeOf(TGUID));
    end;

    AData.guidItem := FGuid;
    AData.uFlags := AData.uFlags or NIF_GUID;
  end;

  Result := True;
end;

{ 주의: <b>알림 영역에서 이 아이콘이 차지한 자리.</b> <c>Shell_NotifyIconGetRect</c> 는
  Windows 7 부터 있고 <b>지연 임포트</b>라 그 아래 판에서도 프로세스가 뜬다.
  주의: <b>GUID 로 등록했으면 GUID 로 물어야 한다</b> — (창 핸들, ID) 로 물으면 못 찾는다.
    등록 방식과 <b>같은 열쇠</b>를 써야 한다(<c>FillData</c> 참조).
  주의: 못 얻는 경우가 흔하다(아이콘이 <b>숨김 영역</b>에 있거나 탐색기가 막 뜬 직후).
    그때는 애니메이션을 <b>생략</b>한다 — 엉뚱한 자리로 빨려 들어가는 것보다 낫다. }
function TTrayIcon.GetIconRect(out ARect: TRect): Boolean;
begin
  Result := False;
  ARect := TRect.Empty;

  if not Assigned(Shell_NotifyIconGetRect) then
  begin
    Exit;
  end;

  var LId: TNotifyIconIdentifier;
  FillChar(LId, SizeOf(LId), 0);
  LId.cbSize := SizeOf(LId);

  if FUseGuid and not IsEqualGUID(FGuid, TGUID.Empty) then
  begin
    LId.guidItem := FGuid;
  end
  else
  begin
    LId.hWnd := FHandle;
    LId.uID := TRAY_UID;
  end;

  try
    Result := Shell_NotifyIconGetRect(LId, ARect) = S_OK;
  except
    { 지연 임포트가 터져도 애니메이션은 없어도 되는 것이다. }
    Result := False;
  end;

  if Result then
  begin
    Result := not ARect.IsEmpty;
  end;
end;

{ 주의: <b>창이 트레이 쪽으로 사라지는 그림.</b>
  주의: <b><c>DrawAnimatedRects</c> 는 쓰지 않는다</b>. 그쪽이
    「창 최소화」에 쓰이는 옛 API 라 자연스러운 선택으로 보이지만, <b>DWM 이 켜진
    Vista 이후에는 사실상 아무것도 그리지 않는다</b> — 그런데 <c>True</c> 를 돌려준다.
    로그에는 「그림=True」가 찍히고 화면에는 아무 일도 없어서, <b>성공했다고 믿고
    다른 데를 뒤지게</b> 된다.
  주의: <c>AnimateWindow</c> 는 <b>감추기까지 함께</b> 한다 — 그래서 이 뒤에 <c>Hide</c> 를
    부르면 두 번 감추는 셈이지만, VCL 의 <c>Visible</c> 상태를 맞춰야 하므로 그대로 둔다.
  주의: 방향은 <b>트레이 쪽</b>으로 잡는다. 알림 영역은 대개 오른쪽 아래지만 작업표시줄을
    위나 왼쪽에 둔 사람이 있어 <b>아이콘 자리를 재서</b> 정한다.
  주의: <b>실패해도 그만이다</b> — 창은 부르는 쪽이 어차피 감춘다. }
procedure TTrayIcon.AnimateToTray(AWnd: HWND; AReverse: Boolean);
begin
  { the animation hides the window itself, which tells the hook again (WM_SHOWWINDOW) }
  if (FAnimateMs <= 0) or FAnimating then
  begin
    Exit;
  end;

  if (AWnd = 0) or not IsWindow(AWnd) then
  begin
    Exit;
  end;

  var LIcon: TRect;
  var LWin: TRect;

  if not GetIconRect(LIcon) or not GetWindowRect(AWnd, LWin) then
  begin
    Exit;
  end;

  { 창 복판에서 아이콘 복판으로 가는 방향. }
  var LFlags: DWORD := AW_SLIDE or AW_BLEND;

  if LIcon.CenterPoint.X > LWin.CenterPoint.X then
  begin
    LFlags := LFlags or AW_HOR_POSITIVE;
  end
  else
  if LIcon.CenterPoint.X < LWin.CenterPoint.X then
  begin
    LFlags := LFlags or AW_HOR_NEGATIVE;
  end;

  if LIcon.CenterPoint.Y > LWin.CenterPoint.Y then
  begin
    LFlags := LFlags or AW_VER_POSITIVE;
  end
  else
  if LIcon.CenterPoint.Y < LWin.CenterPoint.Y then
  begin
    LFlags := LFlags or AW_VER_NEGATIVE;
  end;

  if AReverse then
  begin
    { 주의: 되살릴 때는 반대 방향에서 들어온다 — 같은 축을 뒤집는다. }
    if (LFlags and AW_HOR_POSITIVE) <> 0 then
    begin
      LFlags := (LFlags and not AW_HOR_POSITIVE) or AW_HOR_NEGATIVE;
    end
    else
    if (LFlags and AW_HOR_NEGATIVE) <> 0 then
    begin
      LFlags := (LFlags and not AW_HOR_NEGATIVE) or AW_HOR_POSITIVE;
    end;

    if (LFlags and AW_VER_POSITIVE) <> 0 then
    begin
      LFlags := (LFlags and not AW_VER_POSITIVE) or AW_VER_NEGATIVE;
    end
    else
    if (LFlags and AW_VER_NEGATIVE) <> 0 then
    begin
      LFlags := (LFlags and not AW_VER_NEGATIVE) or AW_VER_POSITIVE;
    end;
  end
  else
  begin
    LFlags := LFlags or AW_HIDE;
  end;

  FAnimating := True;
  try
    AnimateWindow(AWnd, FAnimateMs, LFlags);
  finally
    FAnimating := False;
  end;
end;

procedure TTrayIcon.HideApp(AAnimate: Boolean);
begin
  { 주의: 아이콘 <b>먼저</b> — 창만 감추면 되살릴 길이 없어진다.
    주의: <b>애니메이션보다도 먼저다</b> — 아이콘이 없으면 빨려 들어갈 자리가 없다. }
  Visible := True;

  var LForm := ResolveHostForm;
  if Assigned(LForm) then
  begin
    { 주의: <b>감추기 <u>직전</u></b>에 그린다 — <c>AnimateWindow</c> 는 감추기까지 함께 하지만
      VCL 의 <c>Visible</c> 상태를 맞추려면 <c>Hide</c> 도 불러야 한다. }
    if AAnimate and LForm.Showing then
    begin
      AnimateToTray(LForm.Handle, False);
    end;

    LForm.Hide;
  end;

  { MainFormOnTaskBar 가 꺼진 앱은 작업표시줄 단추가 Application.Handle 에 달려 있어
    폼만 감춰서는 단추가 남는다. }
  if not Application.MainFormOnTaskBar then
  begin
    ShowWindow(Application.Handle, SW_HIDE);
  end;
end;

procedure TTrayIcon.HookHost;
begin
  if FHostHooked or (csDesigning in ComponentState) then
  begin
    Exit;
  end;

  FHostForm := ResolveHostForm;
  if not Assigned(FHostForm) then
  begin
    Exit;
  end;

  { 주의: 기존 핸들러를 보관해 <b>반드시 체인</b>한다. 덮어쓰면 폼·VCL 의 내부 처리가
    조용히 끊긴다. 소멸자에서 되돌린다. }
  FPrevHostProc := FHostForm.WindowProc;
  FHostForm.WindowProc := HostWndProc;
  FHostForm.FreeNotification(Self);
  FHostHooked := True;
end;

procedure TTrayIcon.HostWndProc(var AMessage: TMessage);
begin
  case AMessage.Msg of
    WM_SYSCOMMAND:
      { 주의: 하위 4비트는 시스템이 쓰므로 마스크한다(문서화된 요구사항) —
        안 하면 최대화·이동 같은 다른 명령까지 최소화로 오인한다. }
      if FMinimizeToTray and ((AMessage.WParam and $FFF0) = SC_MINIMIZE) then
      begin
        HideApp;
        AMessage.Result := 0;

        Exit;
      end;

    WM_CLOSE:
      if FCloseToTray and not Application.Terminated then
      begin
        HideApp;
        AMessage.Result := 0;

        Exit;
      end;

    WM_SHOWWINDOW:
      { 주의: <b>창이 감춰지는 순간을 <u>여기서</u> 잡는다</b>.
        앱마다 <c>HideApp</c> 을 불러 주기를 기대할 수 없다 — <c>caNone</c> 으로 VCL 의
        종료 분기를 건너뛰려고 <c>DoClose</c> 에서 <c>Hide</c> 를 <b>직접</b> 부르는 앱이 있다.
        주의: <c>WM_SHOWWINDOW</c> 는 <c>ShowWindow</c> 직후에 오며 <b>아직 화면에 남아 있다</b> —
          그래서 시작 사각형을 얻을 수 있다.
        주의: <c>LParam</c> 이 0 이어야 한다 — 부모가 감춰져 따라가는 경우(다른 값)는
          사용자가 트레이로 보낸 것이 아니다.
        주의: <b>아이콘이 보일 때만</b> 그린다 — 트레이로 간다는 뜻이다.
        주의: 종료 중에는 안 그린다 — 끝나는 창이 빨려 들어갈 이유가 없다. }
      if (AMessage.WParam = 0) and (AMessage.LParam = 0) and
         FVisible and not Application.Terminated then
      begin
        var LForm := ResolveHostForm;

        if Assigned(LForm) and LForm.HandleAllocated then
        begin
          AnimateToTray(LForm.Handle, False);
        end;
      end;

    WM_ENDSESSION:
      { 주의: 로그오프·종료에서는 감추지 않는다 — 시스템이 기다려 주지 않아 아이콘이
        고스트로 남는다. 여기서 먼저 걷어낸다. }
      if AMessage.WParam <> 0 then
      begin
        Visible := False;
      end;
  end;

  if Assigned(FPrevHostProc) then
  begin
    FPrevHostProc(AMessage);
  end;
end;

procedure TTrayIcon.Loaded;
begin
  inherited;

  if csDesigning in ComponentState then
  begin
    Exit;
  end;

  EnsureStarted;

  if FVisible then
  begin
    { .dfm 이 Visible=True 로 실었으면 여기서 실제로 올린다 — 세터는 로딩 중에
      아무것도 하지 않는다(핸들·아이콘이 아직 없다). }
    FVisible := False;
    Visible := True;
  end;
end;

procedure TTrayIcon.Notification(AComponent: TComponent; AOperation: TOperation);
begin
  inherited;

  if AOperation <> opRemove then
  begin
    Exit;
  end;

  if AComponent = FPopupMenu then
  begin
    FPopupMenu := nil;
  end;

  { 주의: 폼이 먼저 사라지면 훅을 되돌릴 대상이 없다 — 표시만 지우고 만지지 않는다. }
  if AComponent = FHostForm then
  begin
    FHostForm := nil;
    FHostHooked := False;
    FPrevHostProc := nil;
  end;
end;

class procedure TTrayIcon.PurgeGhosts;
begin
  SweepNotifyToolbar(FindNotifyToolbar('Shell_TrayWnd', 'TrayNotifyWnd;SysPager'));
  SweepNotifyToolbar(FindNotifyToolbar('NotifyIconOverflowWindow', ''));
end;

function TTrayIcon.ResolveHostForm: TCustomWinForm;
begin
  if Assigned(FHostForm) then
  begin
    Exit(FHostForm);
  end;

  var LOwner := Owner;
  while Assigned(LOwner) do
  begin
    if LOwner is TCustomWinForm then
    begin
      Exit(TCustomWinForm(LOwner));
    end;

    LOwner := LOwner.Owner;
  end;

  Result := Application.MainForm;
end;

procedure TTrayIcon.RestoreApp(AAnimate: Boolean);
begin
  var LForm := ResolveHostForm;
  if not Assigned(LForm) then
  begin
    Exit;
  end;

  if not Application.MainFormOnTaskBar then
  begin
    ShowWindow(Application.Handle, SW_SHOW);
  end;

  { 주의: <b>펼쳐지는 그림은 <u>보이기 전</u>에 그린다</b> — 창이 이미 떠 있으면
    애니메이션이 그 위에 겹쳌 깜박거리기만 한다.
    주의: 끝 사각형이 필요해 <c>Handle</c> 을 쓰는데, 감춰져 있어도 크기는 남아 있다. }
  if AAnimate then
  begin
    AnimateToTray(LForm.Handle, True);
  end;

  LForm.Show;
  if LForm.WindowState = wsMinimized then
  begin
    LForm.WindowState := wsNormal;
  end;

  Application.Restore;

  { 주의: 트레이를 누른 <b>직후</b>라 전경 전환이 허용된다 — 다른 계기로 부르면
    윈도가 막아 작업표시줄 단추만 깜빡인다. }
  SetForegroundWindow(LForm.Handle);
end;

procedure TTrayIcon.SetHint(const AValue: string);
begin
  if FHint = AValue then
  begin
    Exit;
  end;

  FHint := AValue;
  UpdateIcon;
end;

procedure TTrayIcon.SetIconColor(const AValue: TColor);
begin
  if FIconColor = AValue then
  begin
    Exit;
  end;

  FIconColor := AValue;
  UpdateIcon;
end;

procedure TTrayIcon.SetIconName(const AValue: string);
begin
  if FIconName = AValue then
  begin
    Exit;
  end;

  FIconName := AValue;
  UpdateIcon;
end;

{ 제 메뉴 — 처음 물을 때 만든다.

  주의: <c>SetSubComponent(True)</c> 가 있어야 <b>폼 스트리밍이 이것을 제 것으로</b> 본다.
    안 하면 <c>.dfm</c> 에 이름 없는 컴포넌트로 따로 나가거나, 이름이 겹쳐 죽는다.
  주의: <c>Owner</c> 는 트레이 자신이다 — 트레이가 사라질 때 함께 사라진다. }
{ 팝업을 놓을 자리 — 트레이 아이콘 <b>위</b>.

  주의: <c>Shell_NotifyIconGetRect</c> 가 아이콘의 화면 사각형을 준다(윈도 7+).
    실패하면(숨김 영역에 있거나 옛 윈도) <b>작업 표시줄이 있는 모니터의 작업
    영역 오른쪽 아래</b>로 물러난다 — 시스템 알림이 뜨는 그 자리다.
  주의: <b>화면 밖으로 나가지 않게</b> 작업 영역 안으로 되돌린다. }
function TTrayIcon.ToastRect(AWidth, AHeight: Integer): TRect;
begin
  var LGap := MulDiv(8, TraySmallIconSize * 96 div 16, 96);
  var LIconRect := TRect.Empty;
  { 주의: 이미 있는 <c>GetIconRect</c> 를 쓴다 — GUID/핸들 열쇠를 가리는 규칙이
    거기 한 군데 있어야 한다(등록 방식과 같은 열쇠로 물어야 찾는다). }
  var LHasIcon := GetIconRect(LIconRect);

  var LMon: TMonitor;
  if LHasIcon then
  begin
    LMon := Screen.MonitorFromPoint(LIconRect.CenterPoint, mdNearest);
  end
  else
  begin
    LMon := Screen.MonitorFromPoint(Mouse.CursorPos, mdNearest);
  end;

  var LWork := LMon.WorkareaRect;

  if LHasIcon then
  begin
    Result := TRect.Create(LIconRect.CenterPoint.X - AWidth div 2,
      LIconRect.Top - LGap - AHeight, 0, 0);
  end
  else
  begin
    { 주의: 아이콘 자리를 모르면(숨김 영역에 있거나 탐색기가 막 뜼 직후)
      <b>작업 영역 오른쪽 아래</b>로 물러난다 — 시스템 알림이 뜼는 그 자리다. }
    Result := TRect.Create(LWork.Right - LGap - AWidth,
      LWork.Bottom - LGap - AHeight, 0, 0);
  end;

  Result.Width := AWidth;
  Result.Height := AHeight;

  { 주의: 작업 영역 안으로 되돌린다 — 아이콘이 화면 가장자리에 있으면 넘친다. }
  if Result.Right > LWork.Right - LGap then
  begin
    Result.Offset(LWork.Right - LGap - Result.Right, 0);
  end;

  if Result.Left < LWork.Left + LGap then
  begin
    Result.Offset(LWork.Left + LGap - Result.Left, 0);
  end;

  if Result.Top < LWork.Top + LGap then
  begin
    Result.Offset(0, LWork.Top + LGap - Result.Top);
  end;
end;

procedure TTrayIcon.ToastMouseUp(ASender: TObject; AButton: TMouseButton;
  AShift: TShiftState; AX, AY: Integer);
begin
  { 주의: <b>먼저 닫고</b> 알린다 — 앱이 그 안에서 창을 띄우면 알림이 그 뒤에 남는다. }
  HideToast;

  if Assigned(FOnToastClick) then
  begin
    FOnToastClick(Self);
  end;
end;

function TTrayIcon.ShowToast(const ATitle, AText: string): Boolean;
begin
  Result := False;

  if (csDesigning in ComponentState) or (ATitle + AText = '') then
  begin
    Exit;
  end;

  HideToast;

  { 주의: <b>기본 크기</b>는 논리값이다 — 앱이 <c>OnToastMeasure</c> 로 바꿀 수 있고,
    DPI 는 그 <b>뒤에</b> 곱한다(앱이 곱하면 두 번 곱해진다). }
  var LW := 300;
  var LH := 96;

  if Assigned(FOnToastMeasure) then
  begin
    FOnToastMeasure(Self, LW, LH);
  end;

  if (LW <= 0) or (LH <= 0) then
  begin
    Exit;
  end;

  FToast := TTrayToastWindow.CreateNew(nil);
  FToast.FOwnerIcon := Self;
  FToast.FTitle := ATitle;
  FToast.FText := AText;
  FToast.BorderStyle := bsNone;
  FToast.Position := poDesigned;
  FToast.OnMouseUp := ToastMouseUp;

  // 주의: TCustomWinForm.CreateNew 는 DPI 를 맞추지 않아 CurrentPPI 가 96 에 머문다 — 그대로 곱하면
  //   150% 화면에서 알림이 96DPI 크기로 뜬다. ToastRect 와 같은 기준으로 뜰 모니터를 골라 먼저 올린다.
  var LIconRect := TRect.Empty;
  var LMonPt := Mouse.CursorPos;
  if GetIconRect(LIconRect) then
  begin
    LMonPt := LIconRect.CenterPoint;
  end;

  var LMon := Screen.MonitorFromPoint(LMonPt, mdNearest);
  if Assigned(LMon) and (LMon.PixelsPerInch > 0) and (LMon.PixelsPerInch <> FToast.CurrentPPI) then
  begin
    FToast.ScaleForPPI(LMon.PixelsPerInch);
  end;

  var LPPI := FToast.CurrentPPI;
  FToast.BoundsRect := ToastRect(MulDiv(LW, LPPI, 96), MulDiv(LH, LPPI, 96));

  { 주의: <c>SW_SHOWNOACTIVATE</c> — <c>Show</c> 를 쓰면 VCL 이 활성화한다.
    <c>WS_EX_NOACTIVATE</c> 만으로는 모자라다(그쪽은 클릭에 의한 활성화를 막는다). }
  ShowWindow(FToast.Handle, SW_SHOWNOACTIVATE);
  FToast.Visible := True;

  if FToastDuration > 0 then
  begin
    { 주의: <c>TTimer</c> 다 — <c>SetTimer</c> 콜백은 인스턴스를 전역 목록에서
      되짚어야 하고, 이 컴포넌트는 이미 <c>FFrameTimer</c> 를 그렇게 쓴다. }
    if not Assigned(FToastTimer) then
    begin
      FToastTimer := TTimer.Create(nil);
      FToastTimer.OnTimer := ToastTick;
    end;

    FToastTimer.Interval := FToastDuration;
    FToastTimer.Enabled := True;
  end;

  Result := True;
end;

procedure TTrayIcon.ToastTick(ASender: TObject);
begin
  HideToast;
end;

procedure TTrayIcon.HideToast;
begin
  if Assigned(FToastTimer) then
  begin
    FToastTimer.Enabled := False;
  end;

  { 주의: <c>Release</c> 가 아니라 <c>FreeAndNil</c> 이다 — 이 창은 폼 리스트에 없고
    (<c>CreateNew(nil)</c>) 메시지 루프가 <c>Release</c> 를 받아 줄 보장이 없다. }
  FreeAndNil(FToast);
end;

function TTrayIcon.OwnMenu: TPopupMenu;
begin
  if not Assigned(FOwnMenu) then
  begin
    FOwnMenu := TPopupMenu.Create(Self);
    FOwnMenu.SetSubComponent(True);
    FOwnMenu.Name := 'Menu';
  end;

  Result := FOwnMenu;
end;

{ 주의: <b>밖에서 붙인 것이 이긴다</b> — 이미 <c>PopupMenu</c> 로 쓰던 코드가 그대로 돌아야
  한다. 제 메뉴는 <b>항목이 있을 때만</b> 쓴다(빈 메뉴를 띄우면 빈 상자가 뜬다). }
function TTrayIcon.ActiveMenu: TPopupMenu;
begin
  Result := nil;

  if Assigned(FPopupMenu) then
  begin
    Exit(FPopupMenu);
  end;

  if Assigned(FOwnMenu) and (FOwnMenu.Items.Count > 0) then
  begin
    Result := FOwnMenu;
  end;
end;

procedure TTrayIcon.SetPopupMenu(const AValue: TPopupMenu);
begin
  if FPopupMenu = AValue then
  begin
    Exit;
  end;

  FPopupMenu := AValue;
  if Assigned(FPopupMenu) then
  begin
    FPopupMenu.FreeNotification(Self);
  end;
end;

procedure TTrayIcon.EnsureStarted;
begin
  if FStarted or (csDesigning in ComponentState) then
  begin
    Exit;
  end;

  FStarted := True;

  if FPurgeGhostsOnStart then
  begin
    PurgeGhosts;
  end;

  HookHost;
end;

procedure TTrayIcon.SetVisible(const AValue: Boolean);
begin
  if FVisible = AValue then
  begin
    Exit;
  end;

  FVisible := AValue;

  if (csDesigning in ComponentState) or (csLoading in ComponentState) then
  begin
    Exit;
  end;

  { 주의: <b><c>Loaded</c> 는 <u>.dfm 으로 스트리밍된</u> 컴포넌트에만 불린다.</b> 코드로
    <c>Create</c> 해서 쓰면 한 번도 안 불려 <c>PurgeGhostsOnStart</c> 와 <c>HookHost</c> 가
    <b>통째로 건너뛰어진다</b> — 트레이 앱은 대개 코드로 만들므로 이쪽이 오히려 흔한 길이다.
    고스트가 걷히지 않으면 알림 영역에 <b>죽은 아이콘이 여러 개</b> 쌓이고,
    그중 하나를 오른쪽 클릭하면 <b>「메뉴가 안 뜬다」</b>로 겪는다. 죽은 아이콘은 주인 프로세스가 없어 아무 반응이 없는데, 살아 있는 아이콘과 <b>똑같이
    보인다</b> — 그래서 앱 쪽을 아무리 뒤져도 원인이 안 나온다.
    주의: <c>Loaded</c> 와 여기 중 <b>먼저 오는 쪽</b>에서 한 번만 한다. }
  EnsureStarted;

  if FVisible then
  begin
    if FIcon = 0 then
    begin
      FIcon := BuildIcon;
    end;

    var LData: TNotifyIconDataW;
    FillData(LData, NIF_ICON or NIF_MESSAGE or NIF_TIP or NIF_SHOWTIP);
    LData.hIcon := FIcon;
    StrLCopy(LData.szTip, PChar(FHint), MAX_TIP);

    if not Shell_NotifyIconW(NIM_ADD, @LData) then
    begin
      { 주의: 지난 실행이 <b>같은 GUID 로</b> 남긴 고스트가 있으면 NIM_ADD 가 실패한다.
        그 고스트를 지우고 한 번 더 시도하는 것이 바로 고스트 자동 회수다. }
      if FUseGuid then
      begin
        Shell_NotifyIconW(NIM_DELETE, @LData);
      end;

      if not Shell_NotifyIconW(NIM_ADD, @LData) then
      begin
        { 주의: exe 를 옮기거나 다시 빌드하면 GUID 등록이 막힌다(윈도가 GUID 를 경로와
          함께 기억한다). 그때는 (창 핸들, ID) 방식으로 물러난다 — 고스트 자동
          회수는 못 하지만 아이콘은 뜬다. }
        FUseGuid := False;
        FillData(LData, NIF_ICON or NIF_MESSAGE or NIF_TIP or NIF_SHOWTIP);
        LData.hIcon := FIcon;
        StrLCopy(LData.szTip, PChar(FHint), MAX_TIP);
        if not Shell_NotifyIconW(NIM_ADD, @LData) then
        begin
          FVisible := False;

          Exit;
        end;
      end;
    end;

    FAdded := True;

    { 버전 4 — 좌표가 실려 오고 WM_CONTEXTMENU 로 메뉴 시점을 정확히 알 수 있다.
      주의: <b>성공 여부를 반드시 기억한다.</b> 실패하면 옆 규약이라 <c>wParam</c> 이
      좌표가 아니라 <b>아이콘 ID</b>다 — 그걸 모르고 좌표로 쓰면 메뉴가 화면
      구석에 뜼고 사용자는 「안 뜨는다」고 느낀다(<c>TrayWndProc</c> 주석 참조). }
    LData.uVersion := NOTIFYICON_VERSION_4;
    FVersion4 := Shell_NotifyIconW(NIM_SETVERSION, @LData);
  end
  else
  begin
    if FAdded then
    begin
      var LData: TNotifyIconDataW;
      FillData(LData, 0);
      Shell_NotifyIconW(NIM_DELETE, @LData);
      FAdded := False;
      FVersion4 := False;
    end;
  end;
end;

procedure TTrayIcon.ShowBalloon(const ATitle, AText: string; AKind: TBalloonKind);
begin
  if (AText = '') or not FAdded then
  begin
    Exit;
  end;

  var LData: TNotifyIconDataW;
  FillData(LData, NIF_INFO);
  StrLCopy(LData.szInfo, PChar(AText), MAX_INFO);
  StrLCopy(LData.szInfoTitle, PChar(ATitle), MAX_INFO_TITLE);
  LData.uTimeout := FBalloonTimeout;

  case AKind of
    bkInfo:
      LData.dwInfoFlags := NIIF_INFO;
    bkWarning:
      LData.dwInfoFlags := NIIF_WARNING;
    bkError:
      LData.dwInfoFlags := NIIF_ERROR;
  else
    LData.dwInfoFlags := NIIF_NONE;
  end;

  Shell_NotifyIconW(NIM_MODIFY, @LData);
end;

procedure TTrayIcon.TrayWndProc(var AMessage: TMessage);
begin
  { 주의: 탐색기가 다시 뜨면 <b>모든 트레이 아이콘이 사라진다</b>. 이 메시지를 받아
    다시 올리지 않으면 앱은 살아 있는데 트레이에서만 없어진다. }
  if (FTaskbarCreated <> 0) and (AMessage.Msg = FTaskbarCreated) then
  begin
    if FVisible then
    begin
      FAdded := False;
      FVisible := False;
      Visible := True;
    end;

    Exit;
  end;

  { 주의: <b>여기가 아이콘을 다시 그리는 자리다.</b> 트레이 아이콘의 크기와 색은 <b>앱이 아니라
    시스템</b>이 정한다 — 화면 배율이 바뀌면 요구 크기가(16→20→24) 달라지고, 밝은/어두운
    작업표시줄이 바뀌면 색을 뒤집어야 한다. 둘 다 이 브로드캐스트로 온다.
    주의: <c>AllocateHWnd</c> 가 만든 창은 부모가 없는 <b>최상위 창</b>이라 브로드캐스트가 닿는다
    (메시지 전용 창 HWND_MESSAGE 였다면 오지 않는다). }
  if (AMessage.Msg = WM_SETTINGCHANGE) or (AMessage.Msg = WM_THEMECHANGED) or
     (AMessage.Msg = WM_DPICHANGED) then
  begin
    UpdateIcon;
  end;

  if AMessage.Msg <> WM_SC_TRAY then
  begin
    AMessage.Result := DefWindowProc(FHandle, AMessage.Msg, AMessage.WParam, AMessage.LParam);

    Exit;
  end;

  { 버전 4: wParam = 화면 좌표, LOWORD(lParam) = 사건 }
  var LEvent := LoWord(AMessage.LParam);

  { 주의: <b>좌표가 <c>wParam</c> 에 실리는 것은 버전 4 일 때뿐이다.</b> <c>NIM_SETVERSION</c>
    이 먹지 않으면 옛 규약이라 <c>wParam</c> 은 <b>아이콘 ID</b>다 — 그 값을 좌표로 읽으면
    메뉴가 <b>화면 왼쪽 위 구석</b>(1, 0)에 뜬다. 사용자는 트레이 옆을 보고 있으므로
    <b>「메뉴가 안 뜬다」로 겪는다</b> — 실제로는 떠 있고 엉뚱한 데 있다.
    합성 메시지에 <b>진짜 좌표</b>를 실어 보내는 시험으로는 이 결함이 드러나지 않는다.
    주의: 버전 4 라도 좌표가 <b>어느 모니터에도 없으면</b> 커서 자리로 물러난다 — 모니터를
    떼거나 배율이 바뀌는 사이에 낡은 좌표가 올 수 있다. }
  var LPos := Point(0, 0);
  if FVersion4 then
  begin
    LPos := Point(SmallInt(LoWord(AMessage.WParam)), SmallInt(HiWord(AMessage.WParam)));
  end;

  if (not FVersion4) or (Screen.MonitorFromPoint(LPos, mdNull) = nil) then
  begin
    GetCursorPos(LPos);
  end;

  case LEvent of
    NIN_SELECT, WM_LBUTTONUP:
      DoClick;

    WM_LBUTTONDBLCLK:
      DoDblClick;

    WM_CONTEXTMENU, WM_RBUTTONUP:
      begin
        var LMenu := ActiveMenu;
        if Assigned(LMenu) then
        begin
        { 주의: <b>메뉴를 띄우기 <u>전에</u> 이 창을 전경으로 올린다.</b> VCL <c>TTrayIcon</c>
          과 KB135788 이 하는 그대로다 — 트레이 아이콘을 누른 <b>직후에는</b> 셸이 그 아이콘의
          주인에게 전경 전환 권한을 주므로 이 호출이 <b>성공한다</b>.

          주의: 안 부르면 우리 프로세스가 전경이 아닌 채로 팝업이 뜨고, 팝업이 자기
          <c>ShowAt</c> 안에서 부르는 <c>SetForegroundWindow</c> 가 <b>거부된다</b>.
          거부되면 윈도는 대신 <b>작업 표시줄 단추를 깜빡인다</b> —
          <b>「팝업은 안 뜨고 다른 창이 깜빡거린다」</b>로 보인다.
          <b>깜빡임은 이 거부의 신호다</b>. 팝업 창 자체는 만들어지므로(합성 메시지로
          보내면 정상으로 뜬다) 코드를 읽어서는 찾기 어렵다.

          주의: 뒤의 <c>WM_NULL</c> 도 KB135788 의 것이다 — 메뉴가 뜬 뒤 큐에 아무 메시지도
          없으면 바깥 클릭이 곧바로 처리되지 않아 <b>메뉴가 남아 있는</b> 경우가 있다. }
          SetForegroundWindow(FHandle);
          LMenu.Popup(LPos.X, LPos.Y);
          PostMessage(FHandle, WM_NULL, 0, 0);
        end;
      end;

    NIN_BALLOONUSERCLICK:
      DoBalloon(True);

    NIN_BALLOONTIMEOUT:
      DoBalloon(False);
  end;
end;

procedure TTrayIcon.UnhookHost;
begin
  if not FHostHooked then
  begin
    Exit;
  end;

  if Assigned(FHostForm) and Assigned(FPrevHostProc) then
  begin
    FHostForm.WindowProc := FPrevHostProc;
  end;

  FPrevHostProc := nil;
  FHostHooked := False;
end;

{ 지금 상태에서 그릴 그림.

  주의: <b>비어 있으면 <c>nil</c></b> — 부르는 쪽이 <c>IconName</c> ·
    <c>Application.Icon</c> 으로 떨어진다. <b>기능이 멎지 않는다</b>.
  주의: <c>tsBusy</c> 는 프레임이 <b>둘 이상</b>일 때만 돌린다 — 한 장은 <c>BusyIcon</c> 과
    다를 바가 없고, 타이머만 헛돈다. }
function TTrayIcon.ActiveGlyph: TTrayGlyph;
begin
  Result := nil;

  case FState of
    tsInactive:
      if not FInactiveIcon.IsEmpty then
      begin
        Result := FInactiveIcon;
      end;

    tsBusy:
      begin
        if FBusyFrames.Count > 1 then
        begin
          var LIdx := FBusyFrame mod FBusyFrames.Count;

          if not FBusyFrames[LIdx].Glyph.IsEmpty then
          begin
            Result := FBusyFrames[LIdx].Glyph;
          end;
        end;

        if (Result = nil) and not FBusyIcon.IsEmpty then
        begin
          Result := FBusyIcon;
        end;
      end;
  end;

  { 주의: <b>어느 상태든 제 그림이 없으면 평소 그림</b>으로 떨어진다 — 상태를 켰는데
    아무것도 안 보이는 것보다 낫다. }
  if (Result = nil) and not FNormalIcon.IsEmpty then
  begin
    Result := FNormalIcon;
  end;
end;

procedure TTrayIcon.GlyphChanged(ASender: TObject);
begin
  UpdateIcon;
end;

{ 주의: <c>TTimer</c> 를 쓴다 — VCL 이 창을 만들어 주므로 메서드를 그대로 연결할 수 있고,
  <c>SetTimer</c> 콜백처럼 <b>인스턴스를 전역 목록에서 되짚을</b> 일이 없다. }
procedure TTrayIcon.FrameTick(ASender: TObject);
begin
  Inc(FBusyFrame);
  UpdateIcon;
end;

procedure TTrayIcon.SetState(const AValue: TTrayState);
begin
  if FState = AValue then
  begin
    Exit;
  end;

  FState := AValue;
  FBusyFrame := 0;

  if FState = tsBusy then
  begin
    StartFrameTimer;
  end
  else
  begin
    StopFrameTimer;
  end;

  UpdateIcon;
end;

procedure TTrayIcon.SetNormalIcon(const AValue: TTrayGlyph);
begin
  FNormalIcon.Assign(AValue);
end;

procedure TTrayIcon.SetInactiveIcon(const AValue: TTrayGlyph);
begin
  FInactiveIcon.Assign(AValue);
end;

procedure TTrayIcon.SetBusyIcon(const AValue: TTrayGlyph);
begin
  FBusyIcon.Assign(AValue);
end;

procedure TTrayIcon.SetBusyFrames(const AValue: TTrayFrames);
begin
  FBusyFrames.Assign(AValue);
end;

procedure TTrayIcon.SetAnimateInterval(const AValue: Cardinal);
begin
  if FAnimateInterval = AValue then
  begin
    Exit;
  end;

  FAnimateInterval := AValue;

  if FState = tsBusy then
  begin
    StartFrameTimer;   { 간격이 바뀌면 다시 건다 }
  end;
end;

procedure TTrayIcon.StartFrameTimer;
begin
  StopFrameTimer;

  if (csDesigning in ComponentState) or (FBusyFrames.Count < 2) or
     (FAnimateInterval = 0) then
  begin
    Exit;
  end;

  if not Assigned(FFrameTimer) then
  begin
    FFrameTimer := TTimer.Create(nil);
    FFrameTimer.OnTimer := FrameTick;
  end;

  FFrameTimer.Interval := FAnimateInterval;
  FFrameTimer.Enabled := True;
end;

procedure TTrayIcon.StopFrameTimer;
begin
  if Assigned(FFrameTimer) then
  begin
    FFrameTimer.Enabled := False;
  end;
end;

function TTrayIcon.UpdateIcon: Boolean;
begin
  Result := False;
  if (csDesigning in ComponentState) or (csLoading in ComponentState) then
  begin
    Exit;
  end;

  var LNew := BuildIcon;
  if LNew = 0 then
  begin
    Exit;
  end;

  var LOld := FIcon;
  FIcon := LNew;

  if FAdded then
  begin
    var LData: TNotifyIconDataW;
    FillData(LData, NIF_ICON or NIF_TIP or NIF_SHOWTIP);
    LData.hIcon := FIcon;
    StrLCopy(LData.szTip, PChar(FHint), MAX_TIP);
    Result := Shell_NotifyIconW(NIM_MODIFY, @LData);
  end
  else
  begin
    Result := True;
  end;

  { 주의: 새 아이콘을 셸에 넘긴 <b>뒤에</b> 옛것을 지운다 — 먼저 지우면 셸이 그리는
    도중 사라진 핸들을 읽는다. }
  if LOld <> 0 then
  begin
    DestroyIcon(LOld);
  end;
end;

{$ENDREGION}

{$REGION '마지막 방어선'}

{ 주의: 처리되지 않은 예외로 프로세스가 무너질 때 아이콘을 걷어낸다. 여기까지 왔으면
  finalization 은 돌지 않는다 — 그래서 이 자리가 필요하다.
  주의: 작업관리자의 "작업 끝내기"(TerminateProcess)는 <b>어떤 코드도 실행하지 않으므로</b>
  여기서도 못 막는다. 그건 다음 실행이 GUID 로 지운다(UseGuid 설명 참고). }
function TrayLastResort(AInfo: Pointer): LongInt; stdcall;
begin
  if Assigned(GTrayInstances) then
  begin
    for var LTray in GTrayInstances do
    begin
      try
        LTray.Visible := False;
      except
        { 무너지는 중이다 — 여기서 난 예외를 다시 던지면 원래 오류가 가려진다. }
      end;
    end;
  end;

  if Assigned(GPrevFilter) then
  begin
    Result := TTopLevelFilter(GPrevFilter)(AInfo);
  end
  else
  begin
    Result := CONTINUE_SEARCH;
  end;
end;

procedure InstallTrayLastResort;
begin
  { 주의: 링크만 한 앱의 전역 예외 필터를 갈아 끼우지 않는다 — initialization 에서 걸면
    트레이 아이콘을 한 번도 만들지 않는 앱(이 유닛을 물고 있기만 한 앱)의 크래시
    보고 필터까지 우리 것이 가로챈다. 걸어야 할 것(보이는 아이콘)이 생길 때 건다. }
  if GFilterInstalled then
  begin
    Exit;
  end;

  GPrevFilter := Pointer(SetUnhandledExceptionFilter(@TrayLastResort));
  GFilterInstalled := True;
end;

{$ENDREGION}

procedure LoadShellNotifyIconGetRect;
begin
  var LDll := GetModuleHandle('shell32.dll');
  if LDll = 0 then
  begin
    LDll := LoadLibrary('shell32.dll');
  end;

  if LDll <> 0 then
  begin
    @Shell_NotifyIconGetRect := GetProcAddress(LDll, 'Shell_NotifyIconGetRect');
  end;

  var LUser := GetModuleHandle('user32.dll');
  if LUser <> 0 then
  begin
    @GetSystemMetricsForDpi := GetProcAddress(LUser, 'GetSystemMetricsForDpi');
    @GetDpiForWindow := GetProcAddress(LUser, 'GetDpiForWindow');
  end;
end;


initialization
  LoadShellNotifyIconGetRect;
  GTrayInstances := TList<TTrayIcon>.Create;

finalization
  if GFilterInstalled then
  begin
    { 주의: 우리 뒤에 누가 필터를 걸었으면 되돌리지 않는다 — 옛 필터로 덮으면 그쪽 필터가 사라진다. }
    var LCurrent := SetUnhandledExceptionFilter(TFNTopLevelExceptionFilter(GPrevFilter));
    if Pointer(LCurrent) <> @TrayLastResort then
    begin
      SetUnhandledExceptionFilter(LCurrent);
    end;
  end;

  FreeAndNil(GTrayInstances);

end.
